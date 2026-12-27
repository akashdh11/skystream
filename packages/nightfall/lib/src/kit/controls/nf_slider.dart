import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind, lerpDouble;

import 'package:flutter/foundation.dart' show ValueChanged, clampDouble;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart'
    show KeyEvent, KeyUpEvent, LogicalKeyboardKey, SystemMouseCursors;
import 'package:flutter/widgets.dart';

import '../../focus/focus_stop.dart' show FocusStop;
import '../../focus/reader_focus.dart' show readerFocusOf;
import '../../input/input_modality.dart' show InputModality;
import '../../input/own_presses.dart' show OwnPresses;
import '../../input/shortcut_modifiers.dart' show shortcutModifierHeld;
import '../../tokens/nf_colors.dart' show NfColors;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_sizes.dart' show NfSizes;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../interaction/nf_focus_ring.dart' show NfFocusRing;

/// The most steps that a slider draws a dot for each of (plan 6B §5): with more
/// they would run into a line.
const int _mostDots = 12;

/// What moves the thumb: everything that touches or holds the slider. Two
/// fingers on a trackpad scroll the page, and are not among them.
final Set<PointerDeviceKind> _hands = {
  for (final kind in PointerDeviceKind.values)
    if (kind != PointerDeviceKind.trackpad) kind,
};

/// The slider of Nightfall (KC-SLIDERS; plan 6B §5, Rulings 6B-R3 and R4): a
/// whole number between two ends, moved by whole steps.
///
/// It draws a track, filled up to its thumb, and nothing else: the value in
/// large figures, what stands at the ends and the buttons − and + beside it are
/// its page's. A slider is never the only way to a value (WCAG 2.2, 2.5.7). It
/// is as wide as the room it is given, which has an end.
///
/// ## What it tells
///
/// [onChanged] hears each step as it is reached, once: not each pixel of a
/// drag, and nothing more when the finger goes up. The slider shows what its
/// owner says, so it moves once the owner gives it the new [value].
///
/// - **A tap** on the track goes to the step nearest to it, as the finger goes
///   up. One on the thumb changes nothing.
/// - **A drag** starts anywhere on the slider. The thumb goes under the finger,
///   and one that is taken by its edge stays where it was in the hand. Up and
///   down is the list's: a finger that scrolls changes nothing, wherever it
///   went down and however long it rested there.
/// - **Keys:** ← and → go one step, Page Up and Page Down a tenth of the range,
///   Home and End to its ends. The arrows are used at the ends too, so a held
///   one never throws the focus on to a neighbour. ↑, ↓ and Tab leave it.
///
/// A [value] that lies between two steps, stored by an earlier version say,
/// is shown where it lies. The next step goes to the nearest one that way: from
/// 35, by tens, to 40 or to 30.
///
/// Right to left everything is mirrored: the lowest value is at the right, and
/// ← raises it.
///
/// ## How it looks
///
/// The thumb grows and has a halo while a pointer is over the slider or drags
/// it. While the focus is shown, by keys and never by a pointer, the thumb
/// wears the kit's ring. With twelve steps or fewer there is a dot at each. A
/// tap and a key slide the thumb there in 240 ms; under a finger, and under
/// Reduce Motion, it is there at once.
///
/// A TV has steppers in place of sliders (`NfStepperRow`). One that is drawn
/// there works, and shows its focus by the ring.
///
/// ## A screen reader
///
/// It is a slider and no button, named by [label]. It says the value in words,
/// with those one step on and one step back, all of them by [describe], and is
/// raised and lowered by a step. At an end there is nothing further to offer.
///
/// With a [stopId] the thumb's box has the key `'$stopId.thumb'`, for a test.
class NfSlider extends StatefulWidget {
  /// A slider at [value], from [min] to [max] by [step].
  const NfSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    this.step = 1,
    required this.onChanged,
    required this.label,
    required this.describe,
    this.autofocus = false,
    this.stopId,
    this.order,
  }) : assert(step > 0, 'a step goes somewhere'),
       assert(min < max, 'a range has two ends'),
       assert((max - min) % step == 0, 'a range is a number of whole steps');

  /// The value in force.
  final int value;

  /// The lowest value, at the slider's start.
  final int min;

  /// The highest value, a number of whole steps from [min].
  final int max;

  /// How far apart two values are that the slider can be set to.
  final int step;

  /// Called with the value to set, once for each step.
  final ValueChanged<int> onChanged;

  /// What is set, for a screen reader: the title that the page shows over the
  /// slider. It is a parameter because the kit holds no strings.
  final String label;

  /// Says a value in words, for a screen reader: "150%", say.
  final String Function(int value) describe;

  /// Whether it takes the focus when it is first built, if nothing has it.
  final bool autofocus;

  /// The id of the slider's `FocusStop`, or null to register none.
  final String? stopId;

  /// The stop's place in its group, for a list that builds its rows lazily: its
  /// index.
  final int? order;

  @override
  State<NfSlider> createState() => _NfSliderState();
}

class _NfSliderState extends State<NfSlider> {
  final FocusNode _node = FocusNode(debugLabel: 'NfSlider');

  bool _focused = false;
  bool _hovered = false;
  bool _dragging = false;

  /// How far from the thumb's middle the pointer went down on it, or null when
  /// it went down beside it.
  double? _grip;

  /// What the owner was told last, until it has had a frame to answer, or for
  /// as long as a drag goes on. What comes next counts from there, so that two
  /// presses in one frame are two steps, and an owner that is slow to take a
  /// value is not told it at each pixel.
  int? _told;

  final OwnPresses _presses = OwnPresses();

  int get _now => _told ?? widget.value;

  bool get _ltr => Directionality.of(context) == TextDirection.ltr;

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  void _tell(int value) {
    if (value == _now) return;
    _told = value;
    if (!_dragging) _forget();
    widget.onChanged(value);
  }

  /// Goes by what the owner says again, once it has had a frame.
  void _forget() => SchedulerBinding.instance
    ..addPostFrameCallback((_) {
      if (!_dragging) _told = null;
    })
    ..ensureVisualUpdate();

  /// The value [steps] whole steps from [value], down when they are negative,
  /// and no further than the end. From between two, the first step is the way
  /// to the nearest one. A value past an end never goes the wrong way.
  int _moved(int value, int steps) {
    final NfSlider(:min, :max, :step) = widget;
    final at = (value - min) / step;
    final to = min + ((steps > 0 ? at.floor() : at.ceil()) + steps) * step;
    final held = math.max(min, math.min(to, max));
    return steps > 0 ? math.max(value, held) : math.min(value, held);
  }

  /// How far along its way the thumb of [value] stands, from 0 to 1.
  double _part(int value) =>
      clampDouble((value - widget.min) / (widget.max - widget.min), 0, 1);

  /// The way of the thumb's middle, from the left: it starts and ends as far
  /// from the slider's edges as half of a thumb.
  ({double from, double length}) get _way {
    final thumb = context.nf.sizes.sliderThumb;
    return (from: thumb / 2, length: context.size!.width - thumb);
  }

  /// The value of the step that lies nearest to [x].
  int _valueAt(double x) {
    final (:from, :length) = _way;
    final part = length > 0 ? clampDouble((x - from) / length, 0, 1) : 0.0;
    final steps = (widget.max - widget.min) ~/ widget.step;
    final at = ((_ltr ? part : 1 - part) * steps).round();
    return widget.min + at * widget.step;
  }

  void _down(double x) {
    final (:from, :length) = _way;
    final part = _part(widget.value);
    final beside = x - from - (_ltr ? part : 1 - part) * length;
    final reach = context.nf.sizes.sliderThumbActive / 2;
    _grip = beside.abs() <= reach ? beside : null;
  }

  // On the way up, and not down: until then the finger may still scroll the
  // list that the slider is in.
  void _tapped(TapUpDetails details) {
    if (_grip == null) _tell(_valueAt(details.localPosition.dx));
  }

  void _dragged(double x) => _tell(_valueAt(x - (_grip ?? 0)));

  void _dragStarted(DragStartDetails details) {
    setState(() => _dragging = true);
    _dragged(details.localPosition.dx);
  }

  void _dragEnded() {
    if (!_dragging) return;
    setState(() => _dragging = false);
    _forget();
  }

  KeyEventResult _keyed(FocusNode node, KeyEvent event) {
    final carried = _presses.isCarried(event);
    if (event is KeyUpEvent || shortcutModifierHeld()) {
      return KeyEventResult.ignored;
    }
    final all = (widget.max - widget.min) ~/ widget.step;
    final tenth = math.max(1, (all / 10).round());
    final on = _ltr ? 1 : -1;
    final to = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight => _moved(_now, on),
      LogicalKeyboardKey.arrowLeft => _moved(_now, -on),
      LogicalKeyboardKey.pageUp => _moved(_now, tenth),
      LogicalKeyboardKey.pageDown => _moved(_now, -tenth),
      LogicalKeyboardKey.end => math.max(_now, widget.max),
      LogicalKeyboardKey.home => math.min(_now, widget.min),
      _ => null,
    };
    if (to == null) return KeyEventResult.ignored;
    // The arrow that brought the focus here, still held, has done its work.
    if (!carried) _tell(to);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final NfSlider(:value, :min, :max, :step, :describe, :stopId) = widget;
    final motion = tokens.motion;
    final still = NfMotion.reduced(context);
    final steps = (max - min) ~/ step;
    final focusShown = _focused && InputModality.of(context).focusVisible;
    final face = TweenAnimationBuilder<double>(
      // With no start of its own a tween starts at its end: only a change of
      // the value moves the thumb.
      tween: Tween<double>(end: _part(value)),
      duration: still || _dragging ? Duration.zero : motion.standard,
      curve: motion.standardCurve,
      builder: (context, part, _) => TweenAnimationBuilder<double>(
        tween: Tween<double>(end: _hovered || _dragging ? 1 : 0),
        duration: still ? Duration.zero : motion.focusRing,
        curve: motion.standardCurve,
        builder: (context, grown, _) => CustomPaint(
          painter: _SliderPainter(
            part: part,
            grown: grown,
            dots: steps <= _mostDots ? steps + 1 : 0,
            colors: tokens.colors,
            sizes: tokens.sizes,
            halo: tokens.states.hover,
            textDirection: Directionality.of(context),
          ),
          // The ring needs a box to go round: the thumb's, at rest.
          child: Align(
            alignment: AlignmentDirectional(2 * part - 1, 0),
            child: SizedBox.square(
              key: stopId == null ? null : ValueKey<String>('$stopId.thumb'),
              dimension: tokens.sizes.sliderThumb,
              child: NfFocusRing(
                visible: focusShown,
                shape: const CircleBorder(),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
    Widget result = Focus(
      focusNode: _node,
      autofocus: widget.autofocus,
      onKeyEvent: _keyed,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // It would offer a screen reader a tap and a scroll: the slider's
          // steps are the reader's.
          excludeFromSemantics: true,
          supportedDevices: _hands,
          onTapUp: _tapped,
          onHorizontalDragDown: (details) => _down(details.localPosition.dx),
          onHorizontalDragStart: _dragStarted,
          onHorizontalDragUpdate: (details) =>
              _dragged(details.localPosition.dx),
          onHorizontalDragEnd: (_) => _dragEnded(),
          onHorizontalDragCancel: _dragEnded,
          child: SizedBox(
            width: double.infinity,
            height: tokens.sizes.slider,
            child: face,
          ),
        ),
      ),
    );
    if (stopId != null) {
      result = FocusStop(
        id: stopId,
        focusNode: _node,
        order: widget.order,
        child: result,
      );
    }
    final on = _moved(value, 1);
    final back = _moved(value, -1);
    return Semantics(
      container: true,
      slider: true,
      label: widget.label,
      value: describe(value),
      increasedValue: describe(on),
      decreasedValue: describe(back),
      onIncrease: on == value ? null : () => _tell(_moved(_now, 1)),
      onDecrease: back == value ? null : () => _tell(_moved(_now, -1)),
      onDidGainAccessibilityFocus: readerFocusOf(context, _node),
      child: result,
    );
  }
}

/// Draws the track, its filled part, the dots, the halo and the thumb.
class _SliderPainter extends CustomPainter {
  const _SliderPainter({
    required this.part,
    required this.grown,
    required this.dots,
    required this.colors,
    required this.sizes,
    required this.halo,
    required this.textDirection,
  });

  /// How far along its way the thumb is, from 0 to 1.
  final double part;

  /// How far the thumb has grown for a pointer, from 0 to 1.
  final double grown;

  /// How many dots there are, one at each step, or 0 for none.
  final int dots;

  final NfColors colors;
  final NfSizes sizes;

  /// How strong the halo is once the thumb has grown.
  final double halo;

  final TextDirection textDirection;

  /// The dots, on the filled part of the track and on the rest: black at 45 %
  /// and white at 40 % (KC-SLIDERS).
  static const double _dotFilled = 0.45;
  static const double _dotEmpty = 0.40;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = sizes.sliderThumb / 2;
    final middle = size.height / 2;
    // From the left, for a point [along] the way of the thumb.
    double across(double along) {
      final fromStart = inset + along * (size.width - 2 * inset);
      return switch (textDirection) {
        TextDirection.ltr => fromStart,
        TextDirection.rtl => size.width - fromStart,
      };
    }

    final thumb = Offset(across(part), middle);
    final half = sizes.sliderTrack / 2;
    void track(double left, double right, Color color) => canvas.drawRRect(
      RRect.fromLTRBR(
        left,
        middle - half,
        right,
        middle + half,
        Radius.circular(half),
      ),
      Paint()..color = color,
    );
    track(0, size.width, colors.barTrack);
    switch (textDirection) {
      case TextDirection.ltr:
        track(0, thumb.dx, colors.accent);
      case TextDirection.rtl:
        track(thumb.dx, size.width, colors.accent);
    }
    for (var i = 0; i < dots; i++) {
      final along = i / (dots - 1);
      canvas.drawCircle(
        Offset(across(along), middle),
        sizes.sliderDot / 2,
        Paint()
          ..color = along <= part
              ? colors.base.withValues(alpha: _dotFilled)
              : colors.text1.withValues(alpha: _dotEmpty),
      );
    }
    final radius =
        lerpDouble(sizes.sliderThumb, sizes.sliderThumbActive, grown)! / 2;
    if (grown > 0) {
      canvas.drawCircle(
        thumb,
        radius + sizes.sliderHalo * grown,
        Paint()..color = colors.text1.withValues(alpha: halo * grown),
      );
    }
    canvas.drawCircle(thumb, radius, Paint()..color = colors.text1);
  }

  @override
  bool shouldRepaint(_SliderPainter oldDelegate) =>
      oldDelegate.part != part ||
      oldDelegate.grown != grown ||
      oldDelegate.dots != dots ||
      oldDelegate.colors != colors ||
      oldDelegate.sizes != sizes ||
      oldDelegate.halo != halo ||
      oldDelegate.textDirection != textDirection;

  // It says nothing to a screen reader, so a change of it is none for one.
  @override
  bool shouldRebuildSemantics(_SliderPainter oldDelegate) => false;
}
