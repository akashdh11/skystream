import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../../../settings/settings.dart' show PlayerGesture;
import '../../application/player_ui_controller.dart';
import '../view_models/player_seek_bar.dart';
import '../view_models/player_shortcuts.dart';
import 'level_swipe.dart';
import 'player_input.dart';
import 'player_readout.dart';

/// Which of the gestures the viewer has left on, and what the two halves of the
/// picture change.
typedef GestureSwitches = ({
  PlayerGesture left,
  PlayerGesture right,
  bool doubleTap,
  bool swipeSeek,
});

/// What a finger, a pen, a mouse and a trackpad do on the picture, under the
/// controls ([child]). It goes by what points and not by the device: a mouse on
/// a tablet is a mouse, and a finger on a laptop's screen a finger.
///
/// - A finger: a tap shows or hides the controls, two on one half seek a step
///   and each one after that another. Up and down changes the volume or the
///   brightness, sideways seeks once it lifts. What begins at the edge is the
///   system's.
/// - Two fingers: apart they fill the window with the picture, together they show
///   all of it. What one of them was about ends there.
/// - A mouse: a click plays or pauses at once, a second one takes that back and
///   goes full screen. The wheel changes the volume; with Shift, or sideways, it
///   seeks. A drag does nothing.
/// - Either, held: double speed.
class PlayerGestures extends StatefulWidget {
  const PlayerGestures({
    super.key,
    required this.input,
    required this.levels,
    required this.switches,
    required this.child,
  });

  final PlayerInput input;
  final LevelSwipe levels;
  final GestureSwitches switches;

  /// The controls. Where they take a touch, none arrives here.
  final Widget child;

  @override
  State<PlayerGestures> createState() => _PlayerGesturesState();
}

const _fingers = {
  PointerDeviceKind.touch,
  PointerDeviceKind.stylus,
  PointerDeviceKind.invertedStylus,
  PointerDeviceKind.unknown,
};
const _mice = {PointerDeviceKind.mouse, PointerDeviceKind.trackpad};

class _PlayerGesturesState extends State<PlayerGestures>
    with WidgetsBindingObserver {
  /// How near the upper and the lower edge a drag is the system's: there it
  /// pulls out its panels, whatever insets it names.
  static const _edge = 24.0;

  /// How far a wheel's turn on a trackpad is one step.
  static const _notch = 40.0;

  /// How far two fingers go apart, or together, before that means something.
  static const _pinch = 40.0;

  /// The width of the picture in a finger's way sideways.
  static const _acrossIs = Duration(seconds: 90);

  // The first of what may be two taps or two clicks.
  Timer? _second;
  Offset _first = Offset.zero;

  /// The half that a double tap has sought on, while that is told.
  bool? _seeksForward;

  /// Where the drag that is under way began, or null for one that isn't ours.
  Offset? _from;

  /// The bar's place as a swipe began. Null: none is under way.
  double? _swipeFrom;

  Offset _scrolled = Offset.zero;
  Offset? _hoverAt;

  /// The fingers on the picture that keep the controls up.
  final _held = <int>{};

  /// Where the fingers on the picture are.
  final _touches = <int, Offset>{};

  /// How far apart two of them were as the second one came. From then on until
  /// all have lifted, none of them is a tap, a swipe or a hold.
  double? _apart;

  /// Whether those two have done what they can: once for every second finger.
  bool _pinched = false;

  PlayerInput get _input => widget.input;
  PlayerUiController get _ui => _input.ui;
  Size get _size => context.size ?? Size.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _second?.cancel();
    // Nobody will tell that the fingers have lifted.
    _letGoOfControls();
    // What is told of a gesture ends with it. After the frame: nobody can be told
    // anything while this goes.
    WidgetsBinding.instance.addPostFrameCallback((_) => _endGesture());
    super.dispose();
  }

  /// The finger's gesture is over, and what it hasn't done yet isn't done.
  void _endGesture() {
    _onSwipeCancel();
    widget.levels.end();
  }

  @override
  void didChangeAccessibilityFeatures() => _ui.chrome.readerChanged();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _input.letGo();
  }

  // A tap, a click.

  /// Whether the one before is still waiting for this one.
  bool _takeFirst() {
    final waiting = _second?.isActive ?? false;
    _second?.cancel();
    _second = null;
    return waiting;
  }

  void _awaitSecond(Offset at, [VoidCallback? otherwise]) {
    _first = at;
    _second = Timer(kDoubleTapTimeout, () => otherwise?.call());
  }

  void _onTap(TapUpDetails details) {
    if (_apart != null) return;
    final at = details.localPosition;
    bool forward(Offset at) => at.dx >= _size.width / 2;
    final way = forward(at);
    if (_input.steps.readout.value is! SaidSeek) _seeksForward = null;
    if (_seeksForward == way) return _stepBy(forward: way);
    if (!widget.switches.doubleTap) return _ui.chrome.toggle();
    // Anywhere on the same half: nobody aims at a spot on a film.
    if (_takeFirst() && forward(_first) == way) {
      _seeksForward = way;
      return _stepBy(forward: way);
    }
    _awaitSecond(at, _ui.chrome.toggle);
  }

  void _stepBy({required bool forward}) {
    _input.steps.steps(forward ? 1 : -1);
    _ui.chrome.keepAlive();
  }

  void _onClick(TapUpDetails details) {
    final at = details.localPosition;
    _input.commands.togglePlay();
    _ui.chrome.poke();
    if (_takeFirst() && (at - _first).distance < kDoubleTapSlop) {
      return _input.commands.toggleFullscreen();
    }
    _awaitSecond(at);
  }

  void _onHold(LongPressStartDetails _) {
    if (_apart == null) _input.hold.start();
  }

  // A drag.

  /// Whether a drag that begins [at] is ours: not at the edges, where the system
  /// has gestures of its own.
  bool _isOurs(Offset at) {
    final insets = MediaQuery.systemGestureInsetsOf(context);
    final size = _size;
    return at.dx >= insets.left &&
        at.dx <= size.width - insets.right &&
        at.dy >= (insets.top > _edge ? insets.top : _edge) &&
        at.dy <= size.height - (insets.bottom > _edge ? insets.bottom : _edge);
  }

  void _onDown(DragDownDetails details) {
    // This comes before [_onPointerDown] hears of the finger.
    final alone = _touches.isEmpty;
    _from = alone && _isOurs(details.localPosition)
        ? details.localPosition
        : null;
  }

  void _onLevelStart(DragStartDetails _) {
    final from = _from;
    if (from == null) return;
    final gesture = from.dx < _size.width / 2
        ? widget.switches.left
        : widget.switches.right;
    unawaited(widget.levels.start(gesture));
  }

  void _onLevelMove(DragUpdateDetails details) {
    final height = _size.height;
    if (_from == null || height <= 0) return;
    widget.levels.move(-details.primaryDelta! / height);
  }

  void _onSwipeStart(DragStartDetails _) {
    final bar = _input.steps.bar;
    final place = bar.value.place;
    if (_from == null ||
        !widget.switches.swipeSeek ||
        place == null ||
        !bar.value.seekable) {
      return;
    }
    bar.scrubStart(place);
    _swipeFrom = place;
    _swiped = 0;
  }

  /// How far the finger has gone sideways, in widths of the picture.
  double _swiped = 0;

  void _onSwipeMove(DragUpdateDetails details) {
    final from = _swipeFrom;
    final bar = _input.steps.bar;
    final width = _size.width;
    if (from == null || width <= 0) return;
    final SeekBarModel(:length, :scrub) = bar.value;
    // Another film has come from under the finger.
    if (!scrub.on || length <= Duration.zero) return _endSwipe();
    _swiped += details.primaryDelta! / width;
    final way = _acrossIs * _swiped;
    bar.scrubTo(from + way.inMilliseconds / length.inMilliseconds);
    final place = bar.value.scrub.place!;
    _input.steps.readout.say(
      SaidSwipe(length * (place - from), place),
      going: true,
    );
  }

  void _onSwipeEnd(DragEndDetails _) {
    if (_swipeFrom == null) return;
    _input.steps.bar.scrubEnd();
    _endSwipe();
  }

  void _onSwipeCancel() {
    if (_swipeFrom == null) return;
    _input.steps.bar.scrubCancel();
    _endSwipe();
  }

  void _endSwipe() {
    _swipeFrom = null;
    if (_input.steps.readout.value is SaidSwipe) _input.steps.readout.clear();
  }

  // The wheel, and what only rests or moves.

  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    // The seek bar has a use of its own for it, and is asked first.
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final delta = (event as PointerScrollEvent).scrollDelta;
      final sideways = delta.dx.abs() > delta.dy.abs();
      // How much a notch is differs from one system to the next.
      final way = sideways ? delta.dx.sign : -delta.dy.sign;
      if (way != 0) _turn(way.toInt(), sideways: sideways);
    });
  }

  /// Two fingers on a trackpad, which many a laptop tells as a movement of its
  /// own and not as a wheel.
  void _onPan(PointerPanZoomUpdateEvent event) {
    _scrolled += event.panDelta;
    final sideways = _scrolled.dx.abs() > _scrolled.dy.abs();
    final far = sideways ? _scrolled.dx : -_scrolled.dy;
    if (far.abs() < _notch) return;
    _scrolled = Offset.zero;
    _turn(far.sign.toInt(), sideways: sideways);
  }

  void _turn(int way, {required bool sideways}) {
    if (sideways || HardwareKeyboard.instance.isShiftPressed) {
      _input.steps.steps(way);
      _ui.chrome.poke();
    } else {
      final level = _input.volume.step(way * PlayerShortcuts.volumeStep);
      _input.steps.readout.say(SaidVolume(level));
    }
  }

  void _onHover(PointerHoverEvent event) {
    // Flutter tells a finger's way to where it comes down as a hover. Its tap
    // would find the controls up and hide them.
    if (!_mice.contains(event.kind)) return;
    // Something that moves under a mouse that rests isn't a movement of it.
    if (event.position == _hoverAt) return;
    _hoverAt = event.position;
    _ui.chrome.poke();
  }

  // A finger that is down keeps the controls up, but brings none.

  void _onPointerDown(PointerDownEvent event) {
    if (_ui.chrome.value && _held.add(event.pointer)) {
      _ui.chrome.poke(hold: true);
    }
    if (!_fingers.contains(event.kind)) return;
    if (_touches.isEmpty) _apart = null;
    _touches[event.pointer] = event.localPosition;
    // Double speed goes on for as long as the first one is down.
    if (_touches.length != 2 || _input.hold.on) return;
    _from = null;
    _endGesture();
    _apart = _spread;
    _pinched = false;
  }

  double get _spread => (_touches.values.first - _touches.values.last).distance;

  void _onPointerMove(PointerMoveEvent event) {
    if (!_touches.containsKey(event.pointer)) return;
    _touches[event.pointer] = event.localPosition;
    final apart = _apart;
    if (apart == null || _pinched || _touches.length != 2) return;
    final by = _spread - apart;
    if (by.abs() < _pinch) return;
    _pinched = true;
    if (_input.commands.fill(all: by < 0) case final said?) {
      _input.steps.readout.say(said);
    }
  }

  void _onPointerGone(PointerEvent event) {
    _touches.remove(event.pointer);
    if (_held.remove(event.pointer)) _ui.chrome.release();
  }

  /// The system has a use of its own for the finger. This comes before the
  /// recognizer hears of it, which calls the end of a drag what is none.
  void _onPointerTaken(PointerEvent event) {
    _onSwipeCancel();
    _onPointerGone(event);
  }

  void _letGoOfControls() {
    for (var i = _held.length; i > 0; i--) {
      _ui.chrome.release();
    }
    _held.clear();
  }

  static GestureRecognizerFactory<T> _of<T extends GestureRecognizer>(
    T Function() make,
    void Function(T) set,
  ) => GestureRecognizerFactoryWithHandlers<T>(make, set);

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: _onSignal,
    onPointerPanZoomStart: (_) => _scrolled = Offset.zero,
    onPointerPanZoomUpdate: _onPan,
    child: ValueListenableBuilder(
      valueListenable: _ui.chromeMode,
      builder: (context, mode, child) => MouseRegion(
        cursor: mode == ChromeMode.hidden
            ? SystemMouseCursors.none
            : MouseCursor.defer,
        onHover: _onHover,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // With the controls hidden there would be nothing at all for a
            // screen reader.
            if (mode == ChromeMode.full)
              Semantics(child: _picture)
            else
              Semantics(
                button: true,
                label: AppLocalizations.of(context)!.playerShowControls,
                onTap: _ui.chrome.poke,
                child: _picture,
              ),
            child!,
          ],
        ),
      ),
      child: widget.child,
    ),
  );

  Widget get _picture => Listener(
    onPointerDown: _onPointerDown,
    onPointerMove: _onPointerMove,
    onPointerUp: _onPointerGone,
    onPointerCancel: _onPointerTaken,
    child: RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      gestures: {
        _Tap: _of<_Tap>(
          () => _Tap(debugOwner: this, supportedDevices: _fingers),
          (tap) => tap.onTapUp = _onTap,
        ),
        _Click: _of<_Click>(
          () => _Click(debugOwner: this, supportedDevices: _mice),
          (click) => click.onTapUp = _onClick,
        ),
        LongPressGestureRecognizer: _of<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(debugOwner: this),
          (hold) => hold
            ..onLongPressStart = _onHold
            ..onLongPressEnd = ((_) => _input.hold.end())
            ..onLongPressCancel = _input.hold.end,
        ),
        VerticalDragGestureRecognizer: _of<VerticalDragGestureRecognizer>(
          () => VerticalDragGestureRecognizer(
            debugOwner: this,
            supportedDevices: _fingers,
          ),
          (drag) => drag
            ..onDown = _onDown
            ..onStart = _onLevelStart
            ..onUpdate = _onLevelMove
            ..onEnd = ((_) => widget.levels.end())
            ..onCancel = widget.levels.end,
        ),
        HorizontalDragGestureRecognizer: _of<HorizontalDragGestureRecognizer>(
          () => HorizontalDragGestureRecognizer(
            debugOwner: this,
            supportedDevices: _fingers,
          ),
          (drag) => drag
            ..onDown = _onDown
            ..onStart = _onSwipeStart
            ..onUpdate = _onSwipeMove
            ..onEnd = _onSwipeEnd
            ..onCancel = _onSwipeCancel,
        ),
      },
    ),
  );
}

/// One recognizer for fingers and one for mice: a detector has one of a kind.
final class _Tap extends TapGestureRecognizer {
  _Tap({super.debugOwner, super.supportedDevices});
}

final class _Click extends TapGestureRecognizer {
  _Click({super.debugOwner, super.supportedDevices});
}
