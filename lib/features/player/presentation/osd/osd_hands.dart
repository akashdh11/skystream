import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart'
    show kLongPressTimeout, kPrecisePointerPanSlop;
import 'package:flutter/painting.dart' show Offset;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show OsdKey;

import '../../application/chrome_visibility_controller.dart';
import '../../application/player_ui_controller.dart' show ChromeMode;
import '../../data/player_platform_service.dart' show PlayerFormFactor;
import '../film_controls.dart';
import '../input/film_focus.dart' show FocusOnBars;
import '../input/player_readout.dart' show SaidVolume;
import '../view_models/player_seek_bar.dart';
import '../view_models/player_shortcuts.dart';
import '../view_models/player_stops.dart';
import '../view_models/startup_model.dart' show StartupModel;
import 'bars_scene.dart' show osdBarGround, osdTitleGround;
import 'osd_focus.dart';
import 'osd_keys.dart';
import 'osd_look.dart';
import 'osd_parts.dart';
import 'prompts_scene.dart' show isOfPrompts;

/// What a mouse and the keys do on mpv's screen, as long as nothing lies over
/// the player's controls. It all comes down to what the app's own window does
/// with them.
///
/// - A click on the picture plays or pauses at once. A second one takes that
///   back and goes full screen. Held down, it plays at double speed.
/// - The wheel changes the volume; with Shift, sideways or over the seek bar it
///   seeks.
/// - A mouse that moves brings the controls. One that rests on them keeps them.
/// - The window's own buttons are not among it (`WindowCorner`).
final class OsdHands {
  OsdHands(
    this._film,
    this._focus, {
    required this._look,
    required this._onMore,
  }) {
    _focus.addListener(_onFocus);
    if (_film.session.form == PlayerFormFactor.tv) {
      _settles = Timer(StartupModel.settles, () {});
    }
  }

  final FilmControls _film;
  final OsdFocus _focus;

  /// How the screen is drawn now, or null before there is anything on it.
  final OsdLook? Function() _look;

  /// The button "More" was pressed, whose menu is the screen's own, by a key or
  /// not.
  final void Function({required bool byKey}) _onMore;

  /// What the mouse and the keys are at.
  ValueListenable<OsdTouch> get touch => _touch;
  final _touch = ValueNotifier(const OsdTouch());

  /// The part under the mouse, the one it has gone down on or OK has, and the
  /// one whose name is told.
  String? _hovered;
  String? _pressed;
  String? _named;

  /// The name comes when the mouse has rested on a part for this long.
  static const namesAfter = Duration(milliseconds: 500);
  Timer? _nameSoon;

  /// Whether the focus shows: from a key that steers it until the mouse is used
  /// to press something.
  bool get focusShows => _focusShows;
  bool _focusShows = false;

  /// Whether the keys are somebody else's, who stands beside the film: nothing here
  /// shows the focus then.
  bool get areAway => _areAway;
  bool _areAway = false;
  set areAway(bool away) {
    if (away == _areAway) return;
    _areAway = away;
    away ? letGo() : _tell();
  }

  void _tell() {
    if (_isDisposed) return;
    _film.prompts.hovered = _hovered == PlayerStop.skip.name;
    _touch.value = OsdTouch(
      hovered: _hovered,
      pressed: _pressed,
      focused: _focusShows && !_areAway ? _focus.at?.name : null,
      named: _named,
    );
  }

  static bool _isOffer(String? id) => _stops[id] == PlayerStop.startOver;

  /// Which offer the button went down on. A press on one that had only just come
  /// was meant for none.
  Type? _pressedOffer;
  Type? get _offer => _film.prompts.hint?.runtimeType;

  void _name(String? id, {bool atOnce = false}) {
    _nameSoon?.cancel();
    _named = atOnce ? id : null;
    if (id == null || atOnce) return;
    _nameSoon = Timer(namesAfter, () {
      _named = id;
      _tell();
    });
  }

  /// The name of the button with the focus is told at once.
  void _onFocus() {
    if (_focusShows && !_areAway) _name(_focus.at?.name, atOnce: true);
    _tell();
  }

  /// Where the mouse is on the seek bar, in dp from the left of the window.
  ValueListenable<double?> get overBar => _overBar;
  final _overBar = ValueNotifier<double?>(null);

  late final _holds = _Holds(_film.ui.chrome);

  /// Where the mouse was last seen.
  Offset? _seen;

  /// Where the left button went down, while it is down.
  Offset? _down;

  /// Runs until a press on the picture is one that is held.
  Timer? _holdSoon;

  /// Whether the press that is under way, or has just ended, was more than a
  /// click: a hold, or a drag of the thumb.
  bool _isMore = false;

  void on(OsdEvent event) {
    switch (event) {
      case OsdKeyEvent(:final key):
        _onKey(key);
      case OsdEnter(:final id):
        _hovered = id;
        _name(id);
        _isOfBars(id) ? _holds.add(_mouse) : _holds.remove(_mouse);
        _tell();
      case OsdLeave():
        _hovered = null;
        _name(null);
        _overBar.value = null;
        _holds.remove(_mouse);
        _tell();
      case OsdMove():
        _onMove(event);
      case OsdWheel():
        _onWheel(event);
      case OsdButtonEvent(button: OsdButton.left):
        _onLeft(event);
      case OsdPress(button: OsdButton.back):
        _film.commands.back();
      case OsdClick(:final id):
        if (!_isMore) _onClick(id, event);
      case OsdDoubleClick(:final id):
        _holdSoon?.cancel();
        _onClick(id, event);
        if (id == null) _film.commands.toggleFullscreen();
      case OsdButtonEvent() ||
          OsdTextChange() ||
          OsdTextSubmit() ||
          OsdTextCancel() ||
          OsdScreenChange():
        break;
    }
  }

  /// Whether the mouse keeps the controls up there. What the player asks stands
  /// apart from them, and comes and goes for itself.
  static bool _isOfBars(String id) =>
      id == osdTitleGround ||
      id == osdBarGround ||
      (_stops[id] != null && !isOfPrompts(id));

  /// The mouse is somewhere else that keeps the controls up, for as long as [isThere]
  /// says.
  void keepFor(Object place, {required bool isThere}) =>
      isThere ? _holds.add(place) : _holds.remove(place);

  /// Lets go of all that is held: the screen goes, or something comes over it.
  void letGo() {
    _holdSoon?.cancel();
    _down = null;
    _hovered = null;
    _pressed = null;
    _name(null);
    _overBar.value = null;
    _film.input.letGo();
    _film.seekBar.scrubCancel();
    _holds.clear();
    _tell();
  }

  // The keys.

  /// While it runs, an OK or an arrow of a remote was meant for the start-up
  /// view, which was up until the picture came.
  Timer? _settles;

  static bool _isForTheList(PlayerKey key) => switch (key) {
    PlayerKey.ok ||
    PlayerKey.space ||
    PlayerKey.up ||
    PlayerKey.down ||
    PlayerKey.left ||
    PlayerKey.right => true,
    _ => false,
  };

  void _onKey(OsdKey key) {
    final known = PlayerKey.mpv(key.name);
    if (known == null) return;
    if ((_settles?.isActive ?? false) && _isForTheList(known.key)) return;
    final phase = phaseOf(key);
    // One that is down on a button keeps the controls up until it comes up,
    // wherever the focus is by then. It doesn't bring them: the chip that skips
    // can have the focus without them.
    if (phase == KeyPhase.up) {
      _holds.remove(known.key);
      if (_pressed != null && _down == null) {
        _pressed = null;
        _tell();
      }
    } else if (_film.mode.value == ChromeMode.full && _focus.onBars != null) {
      _holds.add(known.key);
    }
    if (phase == KeyPhase.down) _focusShows = true;
    final answer = _film.input.press(known.key, phase, mods: known.mods);
    // What presses the button with the focus. Flutter's buttons do that by
    // themselves.
    if (answer.does != KeyDoes.press) return;
    if (_focus.at case final at?) {
      _pressed = at.name;
      _tell();
      press(at, byKey: true);
    }
  }

  // The mouse.

  static const _mouse = 'mouse';
  static const _button = 'button';

  void _onMove(OsdMove event) {
    // Something that moves under a mouse that rests isn't a movement of it.
    if (event.at == _seen) return;
    _seen = event.at;
    _overBar.value = _isBar(event.id) ? _dp(event.at)?.dx : null;
    // They would push what the player asks away from under the pointer. A finger
    // moves there with the very tap that is to press it.
    if (!_film.ui.chrome.value && isOfPrompts(event.id)) return;
    _film.ui.chrome.poke();
  }

  void _onLeft(OsdButtonEvent event) {
    switch (event) {
      case OsdPress(:final id, :final at):
        _down = at;
        _isMore = false;
        _pressed = id;
        _pressedOffer = _film.prompts.hintSettles ? null : _offer;
        _focusShows = false;
        _name(null);
        _tell();
        if (id == null) _holdSoon = Timer(kLongPressTimeout, _onHeld);
        // It keeps the controls that are up, and brings none.
        if (_film.ui.chrome.value) _holds.add(_button);
      case OsdDrag(:final id, :final at):
        if (_isBar(id)) return _drag(at);
        final far = kPrecisePointerPanSlop * (_look()?.scale ?? 1);
        if ((at - (_down ?? at)).distance <= far) return;
        _holdSoon?.cancel();
      case OsdRelease():
        _film.seekBar.scrubEnd();
        _up();
      case OsdPressCancel():
        _film.seekBar.scrubCancel();
        _up();
    }
  }

  void _up() {
    _holdSoon?.cancel();
    _down = null;
    _pressed = null;
    _tell();
    _film.input.hold.end();
    _holds.remove(_button);
  }

  void _onHeld() {
    _isMore = true;
    _film.input.hold.start();
  }

  void _onClick(String? id, OsdPointerEvent event) {
    if (id == null) {
      _film.commands.togglePlay();
      return _film.ui.chrome.poke();
    }
    // Another one has come under the button meanwhile.
    if (_isOffer(id) && _pressedOffer != _offer) return;
    if (_isBar(id)) {
      if (_film.prompts.answerSettles) return;
      if (_place(event.at) case final place?) _film.seekBar.seekTo(place);
      return _film.ui.chrome.poke();
    }
    if (_stops[id] case final stop?) press(stop);
  }

  /// Presses the button that is [stop], or the clock.
  void press(PlayerStop stop, {bool byKey = false}) =>
      stop == PlayerStop.more ? _onMore(byKey: byKey) : _film.press(stop);

  static final _stops = PlayerStop.values.asNameMap();

  // The seek bar.

  bool _isBar(String? id) => id == PlayerStop.seekBar.name;

  void _drag(Offset at) {
    final place = _place(at);
    if (place == null || _film.prompts.answerSettles) return;
    _isMore = true;
    _overBar.value = _dp(at)?.dx;
    _film.seekBar.value.scrub.on
        ? _film.seekBar.scrubTo(place)
        : _film.seekBar.scrubStart(place);
  }

  Offset? _dp(Offset at) {
    final look = _look();
    return look == null ? null : at / look.scale;
  }

  double? _place(Offset at) {
    final look = _look();
    return look == null
        ? null
        : SeekBarShapes.placeAt(at.dx / look.scale, look.metrics);
  }

  // The wheel.

  void _onWheel(OsdWheel event) {
    const shift = 'Shift+';
    final isShifted = event.name.startsWith(shift);
    final (way, isSideways) = switch (event.name.split('+').last) {
      'WHEEL_UP' => (1, false),
      'WHEEL_DOWN' => (-1, false),
      'WHEEL_RIGHT' => (1, true),
      'WHEEL_LEFT' => (-1, true),
      _ => (0, false),
    };
    if (way == 0) return;
    final input = _film.input;
    if (isShifted || isSideways || _isBar(event.id)) {
      input.steps.steps(way);
      _film.ui.chrome.poke();
    } else {
      final level = input.volume.step(way * PlayerShortcuts.volumeStep);
      input.steps.readout.say(SaidVolume(level));
    }
  }

  bool _isDisposed = false;

  void dispose() {
    letGo();
    _settles?.cancel();
    _isDisposed = true;
    _focus.removeListener(_onFocus);
    _touch.dispose();
    _overBar.dispose();
  }
}

/// Why the controls have to stay. Each reason counts once.
final class _Holds {
  _Holds(this._chrome);

  final ChromeVisibilityController _chrome;
  final _reasons = <Object>{};

  void add(Object reason) {
    if (_reasons.add(reason)) _chrome.poke(hold: true);
  }

  void remove(Object reason) {
    if (_reasons.remove(reason)) _chrome.release();
  }

  void clear() => _reasons.toList().forEach(remove);
}
