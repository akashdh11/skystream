import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kPrecisePointerPanSlop;
import 'package:flutter/painting.dart';
import 'package:sky_player_mpv/osd.dart';

import '../../../../common/desktop/window_strip.dart';
import '../../../../l10n/generated/app_localizations.dart';
import 'osd_look.dart';
import 'osd_motion.dart';
import 'osd_news.dart';
import 'osd_parts.dart';
import 'panel/panel_sheet.dart' show PanelSheet;
import 'tip_scene.dart';
import 'window_band.dart';

/// What the window's own buttons lie on while they are up.
enum CornerGround {
  /// A shade that is there already: the title's, or the last picture's. A window
  /// that has no room for a title has none.
  shade,

  /// A panel, where that stands at the side. From below it leaves them to the
  /// film's picture, which can be white.
  panel,
}

/// The window's own buttons in the upper corner of the film's window, and the
/// strip that they stand in: at the place that they have in the app's window, and
/// drawn as there ([WindowStrip]), so that nothing jumps when a film opens or ends.
///
/// They come and go with the player's controls, and an open panel keeps them up:
/// [ground] says so, and what they lie on. They lie over everything else, also
/// where a menu holds back what is under it. A window too small for the player's
/// controls has them all the same.
///
/// The free part of the strip moves the window, and a double click there maximises
/// it. Pin and full screen come beside the three while the mouse is in the strip.
/// The keys don't go here, as in the app's window.
final class WindowCorner implements OsdMoves {
  WindowCorner(
    this._window, {
    required this._ground,
    required this._look,
    required this._l10n,
  });

  final WindowBand _window;
  final ValueListenable<CornerGround?> _ground;

  /// How all of the screen is drawn now, or null before there is anything on it.
  final OsdLook? Function() _look;
  final AppLocalizations Function() _l10n;

  static const _ids = 'window.';

  /// The free part of the strip.
  static const groundId = '${_ids}strip';

  static String idOf(WindowButton button) => '$_ids${button.name}';
  static final _byId = {
    for (final button in WindowButton.values) idOf(button): button,
  };

  /// What the mouse is at there.
  final _touch = ValueNotifier(const OsdTouch());

  /// Whether the mouse is in the strip. The controls stay for as long.
  ValueListenable<bool> get hasMouse => _hasMouse;
  final _hasMouse = ValueNotifier(false);

  /// The name comes when the mouse has rested on a button for this long.
  static const _namesAfter = Duration(milliseconds: 500);
  Timer? _nameSoon;

  /// Where the button went down, until the window moves or it comes up again.
  Offset? _down;

  /// Whether [event] was meant for this, whose places are those of the whole
  /// screen.
  bool takes(OsdEvent event) {
    final id = switch (event) {
      OsdEnter(:final id) || OsdLeave(:final id) => id,
      OsdPointerEvent(:final id) => id,
      _ => null,
    };
    if (id == null || !id.startsWith(_ids)) return false;
    switch (event) {
      case OsdEnter():
        _at(id);
      case OsdLeave():
        _at(null);
      // That button is a step back in the player, wherever the mouse is.
      case OsdButtonEvent(button: OsdButton.back):
        return false;
      case OsdPress(:final at, button: OsdButton.left):
        _down = at;
        _nameSoon?.cancel();
        _touch.value = OsdTouch(hovered: id, pressed: id);
      case OsdDrag(id: groundId, :final at, button: OsdButton.left):
        final from = _down;
        final far = kPrecisePointerPanSlop * (_look()?.scale ?? 1);
        if (from == null || (at - from).distance <= far) break;
        _down = null;
        _window.drag();
      case OsdRelease() || OsdPressCancel():
        _touch.value = OsdTouch(hovered: _touch.value.hovered);
      case OsdClick():
        if (_byId[id] case final button?) _window.press(button);
      case OsdDoubleClick(id: groundId):
        _window.toggleMaximized();
      case OsdDoubleClick():
        if (_byId[id] case final button?) _window.press(button);
      case _:
        break;
    }
    return true;
  }

  /// The mouse is at the part [id] now, or at none.
  void _at(String? id) {
    _nameSoon?.cancel();
    _touch.value = OsdTouch(hovered: id, pressed: _touch.value.pressed);
    if (id != null) _hasMouse.value = true;
    // It may only be on its way to the next button.
    scheduleMicrotask(() {
      if (!_isDisposed) _hasMouse.value = _touch.value.hovered != null;
    });
    if (_byId.containsKey(id)) {
      _nameSoon = Timer(_namesAfter, () {
        _touch.value = OsdTouch(hovered: id, named: id);
      });
    }
  }

  bool _isDisposed = false;

  void dispose() {
    _isDisposed = true;
    _nameSoon?.cancel();
    _touch.dispose();
    _hasMouse.dispose();
  }

  // What shows.

  @override
  late final Listenable news = OsdNews(
    always: [_ground],
    whileUp: [_window, _touch, _hasMouse],
    isUp: () => _ground.value != null,
  );

  @override
  Duration? get beat => null;

  @override
  String? get barrier => null;

  @override
  OsdMotion get motion => OsdMotion.fade;

  @override
  OsdScene moved(OsdScene scene, double there) =>
      OsdScene([OsdGroup(scene.children, opacity: there)]);

  /// The buttons that are up now, each with where it is pressed and drawn in dp of
  /// the window.
  Map<WindowButton, WindowButtonPlace> _places(OsdLook look) {
    final (:strip, :isMaximized, :isOnTop) = _window.value;
    return strip!.placesIn(
      look.metrics.window.width,
      mirrored: look.mirrored,
      shown: {
        if (_hasMouse.value) ...{
          // A window that fills the screen stands above none.
          if (isOnTop != null && !isMaximized) WindowButton.pin,
          WindowButton.fullScreen,
        },
        ...WindowButton.always,
      },
    );
  }

  @override
  OsdScene? scene(OsdLook screen) {
    final ground = _ground.value;
    final strip = _window.value.strip;
    if (ground == null || strip == null) return null;
    final look = screen.inWindow;
    final places = _places(look);
    final named = _byId[_touch.value.named];
    return OsdScene([
      if (!screen.hasBars ||
          ground == CornerGround.panel && PanelSheet.isFromBelow(screen))
        ...screen.scrim(screen.metrics.stripScrim, fromTop: true),
      look.target(
        groundId,
        Rect.fromLTWH(0, 0, look.metrics.window.width, strip.height),
      ),
      for (final MapEntry(key: button, value: place) in places.entries)
        ..._button(look, strip, button, place),
      if (places[named] case final place?)
        ...tipScene(look, _labelOf(named!), place.face).children,
    ]);
  }

  bool _isOn(WindowButton button) => switch (button) {
    WindowButton.pin => _window.value.isOnTop ?? false,
    WindowButton.maximize => _window.value.isMaximized,
    _ => false,
  };

  String _labelOf(WindowButton button) {
    final l10n = _l10n();
    return switch (button) {
      WindowButton.pin => l10n.windowStayOnTop,
      WindowButton.fullScreen => l10n.fullscreen,
      WindowButton.minimize => l10n.windowMinimize,
      WindowButton.maximize =>
        _window.value.isMaximized ? l10n.windowRestore : l10n.windowMaximize,
      WindowButton.close => l10n.close,
    };
  }

  /// As [WindowStrip.paint] draws it.
  List<OsdPart> _button(
    OsdLook look,
    WindowStrip strip,
    WindowButton button,
    WindowButtonPlace place,
  ) {
    final id = idOf(button);
    final (:target, :face) = place;
    final (:lines, :isFilled) = WindowStrip.signOf(button, isOn: _isOn(button));
    final ground = strip.groundOf(
      button,
      isHovered: _touch.value.hovered == id,
      isPressed: _touch.value.pressed == id,
    );
    // On whole pixels, where a thin line is sharp.
    final corner = look.at(face.center - const Offset(5, 5));
    return [
      look.target(id, target),
      if (ground != null)
        switch (strip) {
          WindowStrip.windows => look.box(face, fill: ground),
          WindowStrip.linux => look.disc(face.center, face.width, ground),
        },
      OsdLines(
        [
          for (final line in lines)
            [for (final point in line) corner + point * look.scale],
        ],
        width: math.max(1, look.scale),
        color: const Color(0xFFFFFFFF),
        isFilled: isFilled,
      ),
    ];
  }
}
