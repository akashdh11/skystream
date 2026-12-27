import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfSizes;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineOsd, EngineWindow, OsdKeyPhase;

import '../view_models/player_bar.dart' show PlayerHeading;
import '../view_models/player_shortcuts.dart' show PlayerKey;
import '../view_models/player_stops.dart';
import '../view_models/startup_model.dart';
import '../../../../common/desktop/window_strip.dart' show WindowStrip;
import 'bars_scene.dart';
import 'osd_host.dart';
import 'osd_look.dart';
import 'osd_news.dart';
import 'osd_parts.dart';
import 'osd_party_room.dart';
import 'osd_player.dart' show OsdWords;
import 'spinner_scene.dart';
import 'window_band.dart';
import 'window_corner.dart';

/// What the viewer can do between two videos.
abstract interface class BetweenActions implements WindowActions {
  /// A step back: out of full screen, or out of the player.
  void back();
  void leave();
}

/// What mpv's window shows between two videos, while the film's controls are
/// gone: what is being tried, on one line. A mouse that moves brings the title
/// with its Back button, and the window's own buttons where the system draws none.
final class OsdBetween {
  OsdBetween(
    this._osd, {
    required EngineWindow? window,
    required OsdWords words,
    required DeviceClass device,
    required ValueListenable<StartupModel> model,
    required ValueListenable<PlayerHeading> heading,
    required this._actions,
    this._room,
  }) : _words = words,
       _window = WindowBand(window, _actions, up: _osd.size) {
    _host = OsdHost(
      _osd,
      onEvent: _onEvent,
      beside: () => _room?.taken ?? 0,
      look: (screen, scale, measure) => OsdLook.onScreen(
        screen,
        device: device,
        scale: scale,
        measure: measure,
        scaler: _words.scaler,
        direction: _words.direction,
        top: _window.value.strip?.height ?? 0,
      ),
      views: {
        OsdLayer.title: _Title(heading, _touch, isUp: _titled),
        OsdLayer.spinner: _Turn(model),
        OsdLayer.notice: _Line(model),
        if (_room case final room?) ...{
          OsdLayer.partyRoom: room,
          OsdLayer.partyRoomWaits: room.waits,
        },
        OsdLayer.corner: _corner,
      },
    );
    _room?.addListener(_onRoom);
    _taken = _room?.taken ?? 0;
    _titled.addListener(_mindPointer);
    _strip = _window.value.strip;
    _window.addListener(_onWindow);
    _corner.hasMouse.addListener(_mindTitle);
    _mindPointer();
  }

  final EngineOsd _osd;
  final WindowBand _window;
  final BetweenActions _actions;

  /// People who watch together stay beside what comes next.
  final OsdPartyRoom? _room;

  /// How much of the screen it had to leave the last time.
  late double _taken;

  void _onRoom() {
    if (_room!.taken != _taken) {
      _taken = _room.taken;
      _host.reshape();
    }
    _mindPointer();
  }

  late final OsdHost _host;

  /// The window's own buttons come with the title, and stay beside people who
  /// watch together.
  late final _corner = WindowCorner(
    _window,
    ground: Selection(
      Listenable.merge([_titled, _room]),
      () => _titled.value || (_room?.isUp ?? false) ? CornerGround.shade : null,
    ),
    look: () => _host.screenLook,
    l10n: () => _words.l10n,
  );

  /// What was kept clear for them the last time.
  late WindowStrip? _strip;

  void _onWindow() {
    final strip = _window.value.strip;
    if (strip == _strip) return;
    _strip = strip;
    _host.reshape();
  }

  /// What is drawn now, for the tests of the view.
  Map<OsdLayer, OsdScene> get scenes => _host.scenes;

  OsdWords _words;
  set words(OsdWords words) {
    if (words == _words) return;
    _words = words;
    _host.drawAll();
  }

  /// Whether the title is up, and for how long after the mouse has moved.
  final _titled = ValueNotifier(false);
  static const _stays = Duration(seconds: 3);
  Timer? _titleEnds;

  final _touch = ValueNotifier(const OsdTouch());
  String? _hovered;
  Offset? _seen;

  void _onEvent(OsdEvent event) {
    if (_corner.takes(event) || (_room?.takes(event) ?? false)) return;
    switch (event) {
      case OsdKeyEvent(:final key) when key.phase == OsdKeyPhase.down:
        switch (PlayerKey.mpv(key.name)?.key) {
          case PlayerKey.escape:
            _actions.back();
          case PlayerKey.stop:
            _actions.leave();
          case PlayerKey.f || PlayerKey.f11:
            _actions.toggleFullscreen();
          case _:
            break;
        }
      case OsdMove(:final at):
        // Something that comes up under a mouse that rests is no movement of it.
        if (at == _seen) break;
        _seen = at;
        _showTitle();
      case OsdEnter(:final id):
        _touched(hovered: id);
      case OsdLeave():
        _touched();
      case OsdPress(button: OsdButton.back):
        _actions.back();
      case OsdPress(:final id, button: OsdButton.left):
        _touched(hovered: _hovered, pressed: id);
      case OsdRelease(button: OsdButton.left) ||
          OsdPressCancel(button: OsdButton.left):
        _touched(hovered: _hovered);
      case OsdClick(:final id):
        _press(id);
      case OsdDoubleClick(id: null):
        _actions.toggleFullscreen();
      case OsdDoubleClick(:final id):
        _press(id);
      case _:
        break;
    }
  }

  void _press(String? id) {
    if (id == PlayerStop.back.name) _actions.leave();
  }

  void _touched({String? hovered, String? pressed}) {
    _hovered = hovered;
    if (_isDisposed) return;
    _touch.value = OsdTouch(hovered: hovered, pressed: pressed);
    _mindTitle();
  }

  /// What the mouse rests on stays.
  bool get _isRestedOn => _hovered != null || _corner.hasMouse.value;

  void _mindTitle() => _isRestedOn ? _keepTitle() : _titleEnds ??= _endTitle();

  void _showTitle() {
    _titled.value = true;
    _titleEnds?.cancel();
    _titleEnds = _isRestedOn ? null : _endTitle();
  }

  void _keepTitle() {
    _titleEnds?.cancel();
    _titleEnds = null;
  }

  Timer _endTitle() => Timer(_stays, () => _titled.value = false);

  void _mindPointer() {
    final isWanted = _titled.value || (_room?.hasMouse ?? false);
    if (isWanted == _isPointerUp) return;
    _isPointerUp = isWanted;
    unawaited(_osd.setPointerAutoHide(isWanted ? null : Duration.zero));
  }

  bool? _isPointerUp;

  bool _isDisposed = false;

  void dispose() {
    _isDisposed = true;
    _room?.removeListener(_onRoom);
    _titleEnds?.cancel();
    _window.removeListener(_onWindow);
    _corner.hasMouse.removeListener(_mindTitle);
    _host.dispose();
    _corner.dispose();
    _titled.dispose();
    _touch.dispose();
    _window.dispose();
  }
}

final class _Title implements OsdView {
  _Title(this._heading, this._touch, {required this._isUp});

  final ValueListenable<PlayerHeading> _heading;
  final ValueListenable<OsdTouch> _touch;
  final ValueListenable<bool> _isUp;

  @override
  late final Listenable news = OsdNews(
    always: [_isUp],
    whileUp: [_heading, _touch],
    isUp: () => _isUp.value,
  );

  @override
  Duration? get beat => null;

  @override
  String? get barrier => null;

  @override
  OsdScene? scene(OsdLook look) => !_isUp.value
      ? null
      : OsdScene([
          ...titleGround(look),
          ...titleScene(look, _heading.value, touch: _touch.value).children,
        ]);
}

/// The line, without what turns beside it.
final class _Line implements OsdView {
  _Line(this._model);

  final ValueListenable<StartupModel> _model;

  @override
  Listenable get news => _model;

  @override
  Duration? get beat => null;

  @override
  String? get barrier => null;

  @override
  OsdScene? scene(OsdLook look) =>
      BetweenLayout(look, _model.value.line).scene();
}

final class _Turn implements OsdView {
  _Turn(this._model);

  final ValueListenable<StartupModel> _model;

  @override
  Listenable get news => _model;

  /// As often as a layer is drawn at all.
  @override
  Duration? get beat => const Duration(milliseconds: 40);

  @override
  String? get barrier => null;

  @override
  OsdScene? scene(OsdLook look) {
    final turn = spinnerTurn.inMilliseconds;
    return BetweenLayout(
      look,
      _model.value.line,
    ).spinner(clock.now().millisecondsSinceEpoch % turn / turn);
  }
}

/// Where the line between two videos stands: in a pill in the middle of the
/// screen, with a small spinner before it.
final class BetweenLayout {
  factory BetweenLayout(OsdLook look, String line) {
    final metrics = look.metrics;
    final inset = metrics.pillInset;
    final side = NfSizes.forDevice(metrics.device).spinnerS;
    final before = side + inset * 0.75;
    final style = metrics.name.copyWith(color: metrics.icon);
    final room = metrics.window.width - 2 * (metrics.side + inset) - before;
    final fit = look.fit(line, style, room: room, maxLines: 2);
    // As in the app's window, a line that wraps takes all the room.
    final width = fit.lines > 1 ? room : fit.width;
    final textHeight = fit.lines * look.lineHeight(style);
    return BetweenLayout._(
      look,
      line,
      style,
      textHeight,
      width,
      side,
      Rect.fromCenter(
        center: metrics.window.center(Offset.zero),
        width: 2 * inset + before + width,
        height: math.max(metrics.pill, math.max(textHeight, side) + inset),
      ),
    );
  }

  const BetweenLayout._(
    this._look,
    this._line,
    this._style,
    this._textHeight,
    this._textWidth,
    this._spinner,
    this.pill,
  );

  final OsdLook _look;
  final String _line;
  final TextStyle _style;
  final double _textHeight;
  final double _textWidth;
  final double _spinner;
  final Rect pill;

  /// So far from the start of the pill, which is on the right in Arabic.
  double _x(double from) =>
      _look.mirrored ? pill.right - from : pill.left + from;

  OsdScene scene() {
    final metrics = _look.metrics;
    return OsdScene([
      _look.box(pill, fill: metrics.sayFill, radius: metrics.pill / 2),
      _look.text(
        _line,
        _style,
        at: Offset(
          _x(pill.width - metrics.pillInset - _textWidth),
          pill.center.dy - _textHeight / 2,
        ),
        align: _look.mirrored ? OsdAlign.right : OsdAlign.left,
        width: _textWidth,
        maxLines: 2,
      ),
    ]);
  }

  OsdScene spinner(double turned) {
    final metrics = _look.metrics;
    return OsdScene([
      spinnerPart(
        _look,
        center: Offset(_x(metrics.pillInset + _spinner / 2), pill.center.dy),
        side: _spinner,
        stroke: NfSizes.forDevice(metrics.device).spinnerStrokeS,
        color: metrics.icon,
        turned: turned,
      ),
    ]);
  }
}
