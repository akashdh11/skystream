import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart'
    show KeyEvent, KeyRepeatEvent, KeyUpEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

import '../../input/own_presses.dart' show OwnPresses;
import '../../input/shortcut_modifiers.dart' show shortcutModifierHeld;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import '../controls/nf_swatch.dart' show NfSwatch;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart' show NfInteractionState;
import '../text/nf_label_width.dart' show nfLabelWidthOf, nfTextHeightOf;
import 'nf_row.dart' show NfRow, NfRowDress;

/// A letter of a script that is written from right to left.
final RegExp _rightToLeft = RegExp('[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]');

/// A settings row whose value ← and → change where it stands (plan 6B §5,
/// Ruling 6B-R5): a TV's form of a slider, and of a short choice.
///
/// It is an [NfRow] with its [value] at the end, between two chevrons that show
/// while the row has the focus. It stands in a page's list, and in the panel
/// that OK opens. It is made for a TV. Elsewhere it works too: a tap calls
/// [onOpen], and the arrows change the value while it has the focus.
///
/// ## Its arrows
///
/// ← and → are the row's own and never leave it, at its ends neither. [onStep]
/// gets +1 for more and -1 for less: right to left it is ← that means more, as
/// a slider's thumb goes that way. A held arrow calls it with `held: true` for
/// each repeat, once a frame at the most, so that a slow TV doesn't run on
/// after the arrow has come up. ↑, ↓ and Back go where they go in any row.
///
/// The row knows no values. What a step is worth, what a held one is, and
/// whether the values go round, is its owner's. At [atStart] and [atEnd] there
/// is no more that way: the chevron there is dimmed, and [onStep] is not
/// called. A list that goes round has neither.
///
/// OK calls [onOpen], once for as long as it is held. The row does nothing with
/// OK when that is null, and keeps its focus.
///
/// ## The value's slot
///
/// The value stands in the middle of a slot as wide as the widest text of
/// [expected], and `NfSizes.stepperSlot` at the least, so that neither the
/// title nor the chevrons move while the value changes. Give it every text that
/// the value can take, or the longest ones where they are numbers, whose
/// figures are all as wide. A row either has a [swatch] for each of its values,
/// or for none.
///
/// The slot and its chevrons take half of the row at the most. A longer value
/// wraps, and the row is then as high as the highest of [expected] makes it.
/// Neither the value nor the title is ever cut.
///
/// ## A screen reader
///
/// The row is one thing that is adjusted, and no button: it is named by its
/// title and its [line], and says its [value], and what that would be one step
/// on ([increased]) and one step back ([decreased]). It offers a tap for
/// [onOpen]. A swatch is for the eye.
///
/// With a [stopId] its parts have an [NfRow]'s keys, and `'$stopId.value'`,
/// `.swatch`, `.less` and `.more`, the chevrons.
class NfStepperRow extends StatefulWidget {
  /// A row that shows [value], and says by [onStep] which way to change it.
  const NfStepperRow({
    super.key,
    required this.title,
    this.line,
    this.icon,
    required this.value,
    this.swatch,
    this.expected = const [],
    this.increased,
    this.decreased,
    required this.onStep,
    required this.onOpen,
    this.atStart = false,
    this.atEnd = false,
    this.open = false,
    this.dress,
    this.stopId,
    this.order,
  }) : assert(atEnd || increased != null, 'there is more: say what it is'),
       assert(atStart || decreased != null, 'there is less: say what it is');

  /// What the row sets.
  final String title;

  /// The line under the title, or null for none.
  final String? line;

  /// The glyph on the row's tile, or null for a row without a tile.
  final IconData? icon;

  /// The value in force, in words.
  final String value;

  /// The colour that the value is, or null for a value that is none.
  final Color? swatch;

  /// The texts that [value] can take: the slot is as wide as the widest.
  final List<String> expected;

  /// What [value] would be one step on, for a screen reader. Null is for a row
  /// [atEnd] alone.
  final String? increased;

  /// What [value] would be one step back, for a screen reader. Null is for a
  /// row [atStart] alone.
  final String? decreased;

  /// Called with +1 for more and -1 for less, and whether the arrow is held.
  final void Function(int direction, {required bool held}) onStep;

  /// What OK does: it opens the row's panel, or closes the panel that the row
  /// is in. Null does nothing.
  final VoidCallback? onOpen;

  /// Whether nothing is less than the value.
  final bool atStart;

  /// Whether nothing is more than the value.
  final bool atEnd;

  /// Whether the panel that the row opened is open now. The row is tinted for
  /// as long, as an [NfRow] is.
  final bool open;

  /// The look of the row's place, or null for the kit's own.
  final NfRowDress? dress;

  /// The id of the row's `FocusStop`, or null to register none.
  final String? stopId;

  /// The stop's place in its group, for a list that builds its rows lazily: its
  /// index.
  final int? order;

  @override
  State<NfStepperRow> createState() => _NfStepperRowState();
}

class _NfStepperRowState extends State<NfStepperRow> {
  /// How high the value's line is, times its size: 16 for a TV's 12.
  static const double _lineHeight = 4 / 3;

  /// How wide each text is that has been a value or expected as one. They are
  /// measured once: a held arrow on a slow TV has no time for more.
  final Map<String, double> _widths = {};

  /// Whether a held arrow has stepped since the last frame.
  bool _stepped = false;

  final OwnPresses _presses = OwnPresses();

  // What the texts are measured by has changed: the text size, bold text, the
  // theme or the language.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _widths.clear();
  }

  void _step(int direction, {required bool held}) {
    if (direction > 0 ? widget.atEnd : widget.atStart) return;
    widget.onStep(direction, held: held);
  }

  KeyEventResult _keyed(FocusNode node, KeyEvent event) {
    final carried = _presses.isCarried(event);
    if (event is KeyUpEvent || shortcutModifierHeld()) {
      return KeyEventResult.ignored;
    }
    final on = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight => on,
      LogicalKeyboardKey.arrowLeft => -on,
      _ => null,
    };
    if (direction == null) return KeyEventResult.ignored;
    // The arrow that brought the focus here, still held, has done its work.
    if (carried) return KeyEventResult.handled;
    final held = event is KeyRepeatEvent;
    if (held) {
      if (_stepped) return KeyEventResult.handled;
      _stepped = true;
      SchedulerBinding.instance
        ..addPostFrameCallback((_) => _stepped = false)
        ..ensureVisualUpdate();
    }
    _step(direction, held: held);
    // Used, also when there is nothing more: an arrow never leaves the row.
    return KeyEventResult.handled;
  }

  TextStyle _style(NfTokens tokens) =>
      (widget.dress?.title ??
              tokens.typography.body.copyWith(height: _lineHeight))
          .copyWith(
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          );

  /// The room for the value's text in a row [width] wide, beside its swatch.
  /// The height is that of the highest text it is for, when they have to wrap.
  Size _roomIn(double width) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final style = _style(tokens);
    final beside = widget.swatch == null
        ? 0.0
        : sizes.swatch + sizes.stepperGap;
    final texts = {widget.value, ...widget.expected};
    var widest = sizes.stepperSlot - beside;
    for (final text in texts) {
      widest = math.max(
        widest,
        _widths[text] ??= nfLabelWidthOf(context, text, style).ceilToDouble(),
      );
    }
    final most = math.max(
      sizes.stepperSlot - beside,
      width / 2 - 2 * (sizes.stepperChevron + sizes.stepperGap) - beside,
    );
    if (widest <= most) return Size(widest, 0);
    var highest = 0.0;
    for (final text in texts) {
      highest = math.max(
        highest,
        nfTextHeightOf(context, text, style, width: most),
      );
    }
    return Size(most, highest);
  }

  /// The value between its chevrons, the value's text in [room].
  Widget _end(NfTokens tokens, NfInteractionState state, Size room) {
    final sizes = tokens.sizes;
    final onWhite = state.tvFocus;
    final color = onWhite ? tokens.colors.onWhite1 : tokens.colors.text1;
    final stopId = widget.stopId;
    Key? key(String part) =>
        stopId == null ? null : ValueKey<String>('$stopId.$part');
    final gap = SizedBox(width: sizes.stepperGap);
    // Its room is there without it, so that nothing moves with the focus.
    Widget chevron(String part, IconData icon, {required bool dimmed}) =>
        SizedBox.square(
          dimension: sizes.stepperChevron,
          child: onWhite || state.keyboardFocus
              ? Icon(
                  icon,
                  key: key(part),
                  size: sizes.stepperChevron,
                  color: dimmed
                      ? color.withValues(alpha: tokens.states.disabledContent)
                      : color,
                )
              : null,
        );
    final swatch = widget.swatch;
    final beside = swatch == null ? 0.0 : sizes.swatch + sizes.stepperGap;
    // The value is told to a screen reader as the row's own.
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          chevron('less', NfIcons.chevronBack, dimmed: widget.atStart),
          gap,
          SizedBox(
            width: beside + room.width,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: room.height),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (swatch != null) ...[
                    NfSwatch(swatch, key: key('swatch'), onWhite: onWhite),
                    gap,
                  ],
                  Flexible(
                    child: Text(
                      widget.value,
                      key: key('value'),
                      textAlign: TextAlign.center,
                      // Its own, not the page's: "-0.3 s" has its sign in front
                      // in a right-to-left page too.
                      textDirection: _rightToLeft.hasMatch(widget.value)
                          ? TextDirection.rtl
                          : TextDirection.ltr,
                      style: _style(tokens).copyWith(color: color),
                    ),
                  ),
                ],
              ),
            ),
          ),
          gap,
          chevron('more', NfIcons.chevronForward, dimmed: widget.atEnd),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Focus(
    // It only hears the row's keys: it takes no focus, and a screen reader
    // hears nothing of it.
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onKeyEvent: _keyed,
    child: LayoutBuilder(
      builder: (context, box) {
        final room = _roomIn(box.maxWidth);
        return NfRow.adjustable(
          title: widget.title,
          line: widget.line,
          icon: widget.icon,
          onTap: widget.onOpen,
          open: widget.open,
          dress: widget.dress,
          stopId: widget.stopId,
          order: widget.order,
          adjustable: (
            value: widget.value,
            increased: widget.increased,
            decreased: widget.decreased,
            onIncrease: widget.atEnd ? null : () => _step(1, held: false),
            onDecrease: widget.atStart ? null : () => _step(-1, held: false),
          ),
          endOf: (tokens, state) => _end(tokens, state, room),
        );
      },
    ),
  );
}
