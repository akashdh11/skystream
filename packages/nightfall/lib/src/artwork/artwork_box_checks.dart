import 'package:flutter/foundation.dart'
    show
        DiagnosticsNode,
        ErrorDescription,
        ErrorHint,
        ErrorSummary,
        FlutterError,
        FlutterErrorDetails,
        protected;
import 'package:flutter/painting.dart' show BoxFit, Size;
import 'package:flutter/rendering.dart' show BoxConstraints, RenderBox;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart' show State, StatefulWidget;

import 'artwork_kind.dart' show ArtworkKind;
import 'artwork_provider.dart' show scaledDecodeTarget;
import 'decode_target.dart' show ArtworkDecodeTarget;

/// What the check of a fixed artwork's laid-out size compares that size with:
/// the box the artwork decided for, the fraction of the drawn width it
/// decodes at, and what it decodes for it.
typedef DecidedBox = ({
  Size box,
  double devicePixelRatio,
  ArtworkKind kind,
  BoxFit fit,
  double decodeScale,
  ArtworkDecodeTarget target,
});

/// The debug checks that `NfArtwork` makes of the box it is given: a box that has
/// no end, and a size that its parent forces on a fixed artwork (1F Rulings 11
/// and 15). They report through `FlutterError.reportError` and change nothing of
/// what the artwork does, and in a release build they are no code at all: every
/// report is made inside an `assert`.
///
/// It is the kit's own: the barrel does not export it (1F Ruling 39).
///
/// A report is made once for each state, whatever the box does after: an
/// unbounded box that is laid out again, or a size that is forced again by the
/// next decision, says nothing more.
///
/// The state gives the mixin the one thing it cannot read for itself, the box it
/// decided for ([fixedDecision]), and asks for each check where it has the
/// facts: `reportNotFiniteBox` in the decision of a fixed box, `reportUnboundedBox`
/// in the layout of an expanding one, and `scheduleLaidOutSizeCheck` after a
/// fixed artwork has decided.
mixin ArtworkBoxChecks<T extends StatefulWidget> on State<T> {
  /// Whether a mistake with the box was reported, which is once for each state.
  bool _reported = false;

  /// The box that a fixed artwork decided for and what it decodes for it, as it
  /// stands when the check runs, or null when there is nothing to check: the
  /// artwork expands (and its box is what its parent gives it), or it fetches
  /// nothing.
  @protected
  DecidedBox? get fixedDecision;

  /// Debug only, for an `assert`: reports a fixed box with a side that has no
  /// end, and says it did.
  @protected
  bool reportNotFiniteBox(Size box) => _report(() => _notFiniteParts(box));

  /// Debug only, for an `assert`: reports an expanding artwork that was laid out
  /// with a side that has no end, and says it did.
  @protected
  bool reportUnboundedBox(BoxConstraints constraints) =>
      _report(() => _unboundedParts(constraints));

  /// Debug only, for an `assert`: has the size that the fixed artwork is laid out
  /// at checked after this frame. A fixed artwork is laid out by its parent, which
  /// may give it another size than it decided for, and the layout is not known
  /// before the frame is built.
  @protected
  bool scheduleLaidOutSizeCheck() {
    SchedulerBinding.instance.addPostFrameCallback((_) => _checkLaidOutSize());
    return true;
  }

  /// What the report of a fixed box with a side that has no end says.
  List<DiagnosticsNode> _notFiniteParts(Size box) {
    final sides = [
      if (!box.width.isFinite) 'width',
      if (!box.height.isFinite) 'height',
    ].join(' and ');
    return <DiagnosticsNode>[
      ErrorSummary('NfArtwork was given no finite $sides: $box.'),
      ErrorDescription(
        'A box that has no end cannot be decoded for, so the artwork shows its '
        'placeholder and fetches nothing.',
      ),
      ErrorHint(
        'Give it the size it is drawn at, or use NfArtwork.expand in a box that '
        'has one.',
      ),
    ];
  }

  /// What the report of an expanding artwork that was laid out with a side that
  /// has no end says.
  List<DiagnosticsNode> _unboundedParts(BoxConstraints constraints) {
    final sides = [
      if (!constraints.hasBoundedWidth) 'width',
      if (!constraints.hasBoundedHeight) 'height',
    ].join(' and ');
    return <DiagnosticsNode>[
      ErrorSummary('NfArtwork.expand was laid out with an unbounded $sides.'),
      ErrorDescription(
        'It takes the box its parent gives it, and a Row does not bound its '
        'children along its main axis, nor does a Column, nor a scrollable '
        'along its scroll direction. The artwork takes no size along the '
        'unbounded side, shows its placeholder and fetches nothing.',
      ),
      ErrorDescription('The constraints were: $constraints.'),
      ErrorHint(
        'Give it a box: wrap it in a SizedBox or an AspectRatio, or in an '
        'Expanded or a Flexible, or use NfArtwork with the size it is drawn '
        'at.',
      ),
    ];
  }

  /// Debug only, for an `assert`: reports a box that has no end, or a size that
  /// was forced on a fixed artwork, once for each state. [parts] says what the
  /// report says, in the kit's diagnostic idiom, and is called when a report is
  /// made, and not on each pass of a box that is refused. In release a refused
  /// box is no pass of this at all.
  bool _report(List<DiagnosticsNode> Function() parts) {
    if (_reported) return true;
    _reported = true;
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: FlutterError.fromParts(<DiagnosticsNode>[
          ...parts(),
          context.describeElement('The affected widget is'),
        ]),
        library: 'nightfall',
        context: ErrorDescription('while laying out an NfArtwork'),
      ),
    );
    return true;
  }

  /// Debug only: reports a fixed artwork that its parent laid out at a size that
  /// decodes differently from the size it decided for (1F Ruling 15). It reads
  /// the box that was laid out, after the frame.
  void _checkLaidOutSize() {
    final decided = fixedDecision;
    if (!mounted || _reported || decided == null) return;
    final render = context.findRenderObject();
    if (render is! RenderBox || !render.hasSize) return;
    final drawn = render.size;
    // At the decision's own decode scale, which a laid-out size decodes at
    // too.
    final seen = scaledDecodeTarget(
      box: drawn,
      devicePixelRatio: decided.devicePixelRatio,
      kind: decided.kind,
      fit: decided.fit,
      decodeScale: decided.decodeScale,
    );
    final target = decided.target;
    // The width that the resolver is asked for is left out: it follows the
    // pixel and not the rung.
    if (seen.width == target.width &&
        seen.height == target.height &&
        seen.policy == target.policy) {
      return;
    }
    assert(
      _report(
        () => <DiagnosticsNode>[
          ErrorSummary(
            'NfArtwork was laid out at $drawn, and decodes for ${decided.box}.',
          ),
          ErrorDescription(
            'A fixed-size NfArtwork decides what to decode from the width and '
            'height it is given. A parent that forces another size on it, as '
            'tight constraints do, draws the picture at that size from a '
            'decode made for the declared one: soft if the size is larger, and '
            'from more pixels than it needs if it is smaller. The decode audit '
            'records the size it was given.',
          ),
          ErrorHint(
            'Use NfArtwork.expand where the slot sizes the artwork, or give the '
            'artwork the size of its slot.',
          ),
        ],
      ),
    );
  }
}
