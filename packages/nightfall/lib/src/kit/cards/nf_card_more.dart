import 'dart:math' as math;

import 'package:flutter/gestures.dart'
    show PointerDownEvent, PointerEnterEvent, PointerEvent, PointerExitEvent;
import 'package:flutter/widgets.dart';

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../adaptive/form_factor.dart' show FormFactor;
import '../../input/input_modality.dart' show InputModality;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show scaledLineHeight;
import '../controls/nf_button.dart' show NfButtonSize;
import '../controls/nf_icon_button.dart' show NfIconButton, NfIconButtonStyle;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractive;
import 'nf_card.dart' show NfArtInkBorder;

/// The key of the ⋯'s place at the art's top end.
const ValueKey<String> _moreKey = ValueKey<String>('nf.more');

/// The gap between a title and the glyph of a ⋯ beside it. Internal to the kit.
const double kMoreBesideGap = 4;

/// How far in from the art's top and its end the disc of the ⋯ on it lies, as
/// the art is drawn at that moment.
const double _discInset = 6;

/// A card with its ⋯ (Ruling 3C-17): the card's control, [card], and over it at
/// the art's top end the ⋯, on a device with a pointer, while a pointer is over
/// the card, the card has keyboard focus, or a press that began on the ⋯ lasts;
/// or, [beside] the title, the ⋯ there, on a phone and a tablet always.
///
/// Every card of the kit's that has one is this, and an app's own card with art
/// at its start can be too (an episode's). On a TV a card builds none.
///
/// It is this, not the card, that asks whether the device has a pointer
/// (`FormFactor.hasPointer`). So a pointer that comes or goes, a stylus's first
/// touch among them, builds no card anew, and swallows no tap (Ruling 3C-46).
/// It keeps the card's control across its own rebuilds, building it again only when [card] does
/// or [card]'s `pointer` changes: a window that changes size rebuilds this
/// and never the card or its control.
///
/// It follows the pointer with a region of its own round the card, which still
/// sees the pointer on the ⋯, whose box takes it from the card's control, and
/// it tells the control so ([card]'s `pointer`), so that the art stays grown
/// there. It follows focus with a node of its own, which hears focus come into
/// the card and leave it. It asks the input whether focus shows once the card
/// has focus, and Flutter keeps an aspect read for the element's life, so from
/// then on a flip rebuilds this, for every card that has had focus. A flip
/// never rebuilds a card's own build (c19), and this rebuild builds no control:
/// the control rebuilds for a flip by its own reading of the input (1C-8).
class NfCardMore extends StatefulWidget {
  /// [card] with a ⋯ called [label] over its art.
  const NfCardMore({
    super.key,
    required this.label,
    required this.onOptions,
    required this.artWidth,
    this.artInset = 0,
    this.artGrowth = Offset.zero,
    this.beside,
    required this.card,
  }) : assert(
         beside == null || artInset == 0,
         "a card with its ⋯ beside the title has its art at its corner",
       );

  /// The ⋯'s name: its tooltip, and what a screen reader calls it.
  final String label;

  /// The card's options, which a click on the ⋯ asks for.
  final void Function(Offset? at) onOptions;

  /// How wide the card's art is, at whose end the ⋯ sits.
  final double artWidth;

  /// How far the art lies in from the card's top and start.
  final double artInset;

  /// How far the art reaches past its end (`dx`) and its top (`dy`) while it is
  /// grown under a pointer, or zero for a card whose art doesn't grow.
  final Offset artGrowth;

  /// The card's title, how many caption lines it draws under it and how high
  /// its art over it is, where the ⋯ stands beside the title of a kit card
  /// (`NfPosterCard.moreBesideTitle`); null where it lies on the art.
  final ({String title, int lines, double artHeight})? beside;

  /// The card's control, told whether a pointer is over the card.
  final Widget Function({required bool pointer}) card;

  @override
  State<NfCardMore> createState() => _NfCardMoreState();
}

class _NfCardMoreState extends State<NfCardMore> {
  /// Whether a pointer is over the card, on the ⋯ included.
  bool _pointer = false;

  /// Whether focus is in the card: its control's node has it.
  bool _focused = false;

  /// Whether a press that began on the ⋯ is still down. A finger's press hides
  /// the focus that may have shown the ⋯, which would go before the press
  /// came up and swallow the tap: the press keeps it while it lasts.
  bool _pressing = false;

  /// Whether the ⋯ lies at the corner of the art as it is under a pointer,
  /// grown, and not as it is at rest.
  bool _atGrown = false;

  /// The card's control as last built, and the [_pointer] it was built for.
  Widget? _control;
  bool? _controlPointer;

  /// The card's control for [pointer]: the one last built, kept across this
  /// wrapper's rebuilds while [pointer] and the card stay the same.
  Widget _controlFor(bool pointer) {
    if (_control == null || _controlPointer != pointer) {
      _controlPointer = pointer;
      _control = widget.card(pointer: pointer);
    }
    return _control!;
  }

  @override
  void didUpdateWidget(NfCardMore oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The card was built again: its control is the new build's.
    _control = null;
  }

  void _enter(PointerEnterEvent event) {
    if (!_pointer) setState(() => _pointer = true);
  }

  void _exit(PointerExitEvent event) {
    if (_pointer) setState(() => _pointer = false);
  }

  void _focusChanged(bool focused) {
    if (_focused != focused) setState(() => _focused = focused);
  }

  void _pressDown(PointerDownEvent event) {
    if (!_pressing) setState(() => _pressing = true);
  }

  // A press's lift goes to what its going down hit, so it can come after the
  // card has left the tree, a lazy row having let it go mid-press.
  void _pressOver(PointerEvent event) {
    if (mounted && _pressing) setState(() => _pressing = false);
  }

  @override
  Widget build(BuildContext context) {
    // Only a device with a pointer shows the ⋯, but for the one beside the
    // title on a phone and a tablet, which is always there. Keyboard focus is
    // focus in the card while focus shows, which is first read once the card
    // has focus.
    final shown =
        (widget.beside != null && context.nf.device != DeviceClass.desktop) ||
        FormFactor.of(context).hasPointer &&
            (_pointer ||
                _pressing ||
                (_focused && InputModality.focusVisibleOf(context)));
    // A press keeps it where it began, also when the pointer leaves meanwhile.
    if (shown && !_pressing) {
      _atGrown = _pointer && !NfMotion.reduced(context);
    }
    return MouseRegion(
      onEnter: _enter,
      onExit: _exit,
      child: Focus(
        // It hears focus come and go below it, and is never a stop itself.
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onFocusChange: _focusChanged,
        child: Stack(
          // The card is laid out as it is without a ⋯, which changes no size.
          fit: StackFit.passthrough,
          clipBehavior: Clip.none,
          // The ⋯ after the control, so it paints above the art, which grows
          // under it and never covers it.
          children: [
            _controlFor(_pointer),
            if (shown)
              switch (widget.beside) {
                null => _more(context),
                (:final title, :final lines, :final artHeight) => _beside(
                  context,
                  title: title,
                  lines: lines,
                  artHeight: artHeight,
                ),
              },
          ],
        ),
      ),
    );
  }

  /// The ⋯ at the art's top end, its disc [_discInset] in from both, as the art
  /// stands under the pointer: it lies there from its first frame, and the art
  /// grows out to it. By keyboard focus alone, or under Reduce Motion, the art
  /// doesn't grow, and the disc is as far in from the art at rest.
  ///
  /// Its touch target reaches past the art, and is cut at the card's box, since
  /// a row takes no tap outside it.
  Widget _more(BuildContext context) {
    final sizes = context.nf.sizes;
    final disc = sizes.buttonS;
    // The icon button's box off a TV: its 48 dp touch target round its disc.
    final box = math.max(sizes.touchTarget, disc);
    final inset = _discInset - (box - disc) / 2;
    final growth = _atGrown ? widget.artGrowth : Offset.zero;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return PositionedDirectional(
      key: _moreKey,
      top: widget.artInset + inset - growth.dy,
      start: widget.artInset + widget.artWidth - inset - box + growth.dx,
      child: _watched(
        // A right click asks for the card's options where the pointer is, as
        // it does anywhere on the card (IX-20). Only the secondary button has
        // a callback, so the ⋯'s own tap keeps the primary.
        GestureDetector(
          onSecondaryTapUp: (details) =>
              widget.onOptions(details.globalPosition),
          excludeFromSemantics: true,
          // A pointer's way to the options, which keys reach by Shift+F10 and
          // the Menu key: never a stop, and never in the Tab order.
          child: ExcludeFocus(
            child: Builder(
              builder: (button) => NfIconButton(
                icon: NfIcons.more,
                tooltip: widget.label,
                style: NfIconButtonStyle.floating,
                size: NfButtonSize.s,
                onPressed: () =>
                    widget.onOptions(_cornerOf(button, disc, rtl: rtl)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The ⋯ beside the [title] of a card with [lines] caption lines: a glyph in
  /// the middle of the title's first line, its end on the art's, in a target
  /// 48 dp each way that lies in the card's box, since a row takes no tap outside
  /// it.
  Widget _beside(
    BuildContext context, {
    required String title,
    required int lines,
    required double artHeight,
  }) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final type = tokens.typography;
    final scaler = MediaQuery.textScalerOf(context);
    final target = sizes.touchTarget;
    final disc = sizes.buttonS;
    final glyph = sizes.iconGlyphS;
    final line = scaledLineHeight(scaler, type.label);
    final captions = artHeight + sizes.captionGap;
    final middle = captions + line / 2;
    // The foot of a card whose title has one line, which it may be cut to.
    final foot =
        captions +
        line +
        (lines == 2 ? scaledLineHeight(scaler, type.caption) : 0);
    // The glyph in the middle of the target, off the art where the captions are
    // high enough, and never past the card's foot.
    final top = math.min(
      math.max(middle - target / 2, artHeight),
      foot - target,
    );
    // The disc that a pointer and a press draw lies round the glyph, so it
    // reaches past the art's end.
    final past = (disc - glyph) / 2;
    final discTop = middle - disc / 2 - top;
    final discStart = target + past - disc;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return PositionedDirectional(
      key: _moreKey,
      top: top,
      start: widget.artWidth - target,
      width: target,
      height: target,
      child: _watched(
        ExcludeFocus(
          child: Builder(
            builder: (button) => NfInteractive(
              kind: NfInteractionKind.control,
              tooltip: widget.label,
              semanticLabel: '${widget.label}\n$title',
              inkOutset: EdgeInsetsDirectional.only(end: past),
              // The disc in the ink's box, which the outset has made wider.
              inkShape: NfArtInkBorder(
                artHeight: disc,
                artWidth: disc,
                radius: disc / 2,
                outset: EdgeInsetsDirectional.only(
                  start: discStart,
                  top: discTop,
                ),
              ),
              onTap: () => widget.onOptions(
                _globalOf(
                  button,
                  Offset(rtl ? target - discStart : discStart, discTop + disc),
                ),
              ),
              onOptions: widget.onOptions,
              builder: (context, _) => Padding(
                padding: EdgeInsetsDirectional.only(
                  start: target - glyph,
                  top: discTop + (disc - glyph) / 2,
                  bottom: target - discTop - (disc + glyph) / 2,
                ),
                child: Icon(
                  NfIcons.more,
                  size: glyph,
                  color: tokens.colors.text2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// [child], the ⋯, with its press watched, whatever takes it.
  Widget _watched(Widget child) => Listener(
    onPointerDown: _pressDown,
    onPointerUp: _pressOver,
    onPointerCancel: _pressOver,
    child: child,
  );

  /// The bottom-start corner of the ⋯'s disc, [disc] across in the middle of
  /// the button's box, which [button] holds, in global coordinates: where a
  /// menu opens under it.
  static Offset _cornerOf(
    BuildContext button,
    double disc, {
    required bool rtl,
  }) {
    final box = button.findRenderObject()! as RenderBox;
    final centre = box.size.center(Offset.zero);
    return _globalOf(
      button,
      centre + Offset(rtl ? disc / 2 : -disc / 2, disc / 2),
    );
  }

  /// [at] of the box that [button] holds, in global coordinates.
  static Offset _globalOf(BuildContext button, Offset at) =>
      (button.findRenderObject()! as RenderBox).localToGlobal(at);
}
