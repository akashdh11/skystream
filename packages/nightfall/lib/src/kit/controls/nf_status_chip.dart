import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter/painting.dart'
    show
        BorderRadius,
        BoxDecoration,
        EdgeInsetsDirectional,
        FontWeight,
        StadiumBorder,
        TextOverflow;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        DecoratedBox,
        ExcludeSemantics,
        Flexible,
        MainAxisAlignment,
        MainAxisSize,
        MediaQuery,
        Padding,
        Row,
        Semantics,
        SizedBox,
        StatelessWidget,
        Text,
        ValueKey,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../../tokens/nf_units.dart' show tvPx;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../interaction/nf_touch_target.dart' show NfTouchTarget;
import '../text/nf_letters_feet.dart' show NfLettersFeet;
import 'nf_count_badge.dart' show NfCountBadge;

/// The key of the box that paints the chip's fill: the part that the kit's
/// test probes read (`surfaceColor`, `surfaceBorder`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// How far a count's badge lies from the chip's end: 10 dp, and on a TV the
/// board's 15 px, less than the padding a label keeps, as the badge is round
/// itself (plan 3I, SR2).
const double _badgeEnd = 10;

/// Where a source stands in a search (SRCH-07 to SRCH-10), which picks how an
/// [NfStatusChip] draws its value.
enum NfStatusChipKind {
  /// Still searching: the value, "…", is in text-3 (SRCH-08).
  pending,

  /// Answered with results: the value, the count, "8", is in a quiet round
  /// badge (SRCH-07; plan 3I, SR2).
  answered,

  /// Answered with nothing: the value, "· none", is in text-3 (SRCH-09).
  empty,

  /// Failed: the value, "failed · Retry", is in danger text (SRCH-10). Its
  /// [NfStatusChip.onPressed], if it has one, searches again.
  failed,
}

/// The status chip of Nightfall (Ruling 3C-19; SRCH-07 to SRCH-10): one source
/// of a search and where it stands, "Nimbus 8", "Lumen …", "Orbit · none" or
/// "Kestrel failed · Retry".
///
/// It is a pill as high as a filter chip's (`NfChip`): `NfSizes.chip`, 32 dp and
/// 28 on a TV, or as its label's line where large text needs more, with
/// `NfSizes.chipPadding` at each end, 14 dp and 12 on a TV. It is filled with
/// `surface2` (`#141414`) and has no outline: it says something, where a filter
/// chip asks for a choice. In it are [label] in `#F5F5F5`, one line of the type
/// ramp's `label` at 600, then `NfSizes.chipGap`, 8 dp and 6 on a TV, then
/// [value], drawn as [kind] has it: the count of an answered source in a quiet
/// round badge ([NfCountBadge.quiet]), 10 dp from the chip's end and 7.5 on a
/// TV; the rest in the label's line at 500, text-3 when pending or empty, danger
/// text (`#FF8A8A`) when failed. A long label is cut with an ellipsis, never the
/// value, so "Retry" always shows. The value sits at the end in right-to-left
/// too.
///
/// ## Pressed
///
/// A chip with [onPressed] is a control: one focus stop, [stopId], and one
/// button to a screen reader, whose tap, click or OK calls [onPressed]. A failed
/// source is searched again, and an answered one may lead to its results. A chip
/// without it is text, with no stop, whatever [stopId] says, and looks the same:
/// what a press would do is in its words, or in what the page shows below.
///
/// - Off a TV [NfInteractive] paints the hover, focus and pressed layers above
///   it and rings it on keyboard focus.
/// - On a TV it is a control: focused, it fills white and grows ×1.1, with no
///   ring. Its label turns black, its badge black with text-1 in it, and a
///   failure's value `#B3261E`, the kit's danger on the white
///   (`NfColors.dangerOnWhite`), so the failure still reads; OK held settles it
///   to ×1.0 and `#DDDDDD` (IX-09, IX-12). Reduce Motion makes the ×1.1 instant.
///
/// ## Tap target
///
/// On a phone and a tablet the pill lies in a 48 dp box, as a filter chip's
/// does (`NfTouchTarget`; 1C Rulings 73 and 76), with the ink and the ring on
/// the pill. Every status chip keeps that box, a stop or not, so a row of them
/// keeps its height when a source fails. A desktop and a TV have no target.
///
/// A screen reader hears one node, its label and value, or [semanticLabel]
/// alone when it has one: "Nimbus, 8 results", from the screen's own strings.
class NfStatusChip extends StatelessWidget {
  /// [value] is the text after the label: "8", "…", "· none", "failed · Retry".
  const NfStatusChip({
    super.key,
    required this.label,
    required this.kind,
    this.value,
    this.onPressed,
    this.stopId,
    this.order,
    this.semanticLabel,
  });

  /// The source's name: a provider, an add-on. It is a parameter because the
  /// kit holds no strings.
  final String label;

  /// Where the source stands, which picks how [value] is drawn.
  final NfStatusChipKind kind;

  /// The text after the label, or null for none: "8", "…", "· none",
  /// "failed · Retry". It is the caller's, as every string is.
  final String? value;

  /// Called when the chip is tapped, clicked or activated by a key: the screen
  /// searches a failed source again, or goes to an answered one's results. Null,
  /// the default, keeps the chip text.
  final VoidCallback? onPressed;

  /// The id of the chip's `FocusStop` while it can be pressed, or null to
  /// register none. A chip that is text registers none either way.
  final String? stopId;

  /// The stop's place in its group, for a row that builds its chips lazily:
  /// its index, so a chip built again keeps its place among the stops (1C
  /// Ruling 152).
  final int? order;

  /// What a screen reader calls the chip, in place of its label and value, or
  /// null for those: "Nimbus, 8 results". The drawn text is then for the eye
  /// alone, so the chip is read once.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final onPressed = this.onPressed;
    if (onPressed == null) {
      // Text: one node, read as its label and value or its own name.
      return Semantics(
        container: true,
        label: semanticLabel,
        child: _chip(context, null),
      );
    }
    final tokens = context.nf;
    return NfInteractive(
      kind: NfInteractionKind.control,
      onTap: onPressed,
      stopId: stopId,
      order: order,
      semanticLabel: semanticLabel,
      // The ink and the ring follow the pill inside the tap target.
      shape: NfTouchTarget.shape(
        tokens,
        const StadiumBorder(),
        _height(context),
      ),
      builder: _chip,
    );
  }

  /// The board's height, or the label's line where large text needs more, as
  /// a filter chip's.
  double _height(BuildContext context) {
    final tokens = context.nf;
    final line = scaledLineHeight(
      MediaQuery.textScalerOf(context),
      tokens.typography.label,
    );
    return math.max(tokens.sizes.chip, line);
  }

  /// The fill and the colours of the label and of a value that is text, in
  /// [state], or at rest for a chip that is text, whose [state] is null.
  ({Color fill, Color label, Color value}) _look(
    BuildContext context,
    NfInteractionState? state,
  ) {
    final c = context.nf.colors;
    final failed = kind == NfStatusChipKind.failed;
    if (state != null && state.tvFocus) {
      return (
        fill: state.tvFill(c),
        label: state.tvContent(c),
        // A failure's danger stays danger on white.
        value: state.tvContent(c, danger: failed),
      );
    }
    return (
      fill: c.surface2,
      label: c.text1,
      value: failed ? c.dangerText : state?.quietInk(c) ?? c.text3,
    );
  }

  Widget _chip(BuildContext context, NfInteractionState? state) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final height = _height(context);
    final look = _look(context, state);
    final style = tokens.typography.label;
    final value = this.value;
    final counts = value != null && kind == NfStatusChipKind.answered;
    final badgeEnd = tokens.device == DeviceClass.tv ? tvPx(15) : _badgeEnd;
    final surface = DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: look.fill,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.only(
          start: sizes.chipPadding,
          end: counts ? badgeEnd : sizes.chipPadding,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // The label gives way: the value, Retry among it, never does.
            Flexible(
              child: NfLettersFeet(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: style.copyWith(
                    fontWeight: FontWeight.w600,
                    color: look.label,
                  ),
                  strutStyle: lineStrut(style),
                ),
              ),
            ),
            if (value != null) ...[
              SizedBox(width: sizes.chipGap),
              if (counts)
                NfCountBadge.quiet(
                  label: value,
                  onWhite: state?.tvFocus ?? false,
                )
              else
                Text(
                  value,
                  maxLines: 1,
                  softWrap: false,
                  style: style.copyWith(
                    fontWeight: FontWeight.w500,
                    color: look.value,
                  ),
                  strutStyle: lineStrut(style),
                ),
            ],
          ],
        ),
      ),
    );
    // With a name of its own the chip is read by it, and the drawn text would
    // say a second one. On a phone and a tablet the pill lies in a 48 dp box.
    return ExcludeSemantics(
      excluding: semanticLabel != null,
      child: NfTouchTarget.wrap(tokens, height: height, surface: surface),
    );
  }
}
