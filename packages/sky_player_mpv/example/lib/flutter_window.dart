import 'dart:async';
import 'dart:io';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:window_manager/window_manager.dart';

import 'two_windows.dart';

/// The window this app is drawn in, as `window_manager` knows it. That counts in
/// logical pixels, and the player in those of the screen.
final class FlutterWindow with WindowListener implements AppWindow {
  FlutterWindow._();

  /// Follows the window from now on: once it fills the screen, nobody says any
  /// more where it goes back to.
  static Future<FlutterWindow> follow() async {
    await windowManager.ensureInitialized();
    final window = FlutterWindow._();
    windowManager.addListener(window);
    await window._ask();
    return window;
  }

  WindowFrame? _frame;
  Timer? _calm;

  /// A window that is dragged says so hundreds of times, and one that is being
  /// maximized has its new size before it says that it is maximized.
  @override
  void onWindowEvent(String eventName) {
    _calm?.cancel();
    _calm = Timer(const Duration(milliseconds: 250), () => unawaited(_ask()));
  }

  /// All that is to know of it, asked for at once. On X11 under a Wayland
  /// desktop a window behind the player's gets one frame a second, and an answer
  /// can wait for one: a dozen after each other would take as many seconds.
  Future<_Now> _ask() async {
    final (visible, minimized, maximized, fullscreen, bounds) = await (
      windowManager.isVisible(),
      windowManager.isMinimized(),
      windowManager.isMaximized(),
      windowManager.isFullScreen(),
      _bounds(),
    ).wait;
    final now = (
      isVisible: visible,
      how: (fullscreen: fullscreen, maximized: maximized, minimized: minimized),
      bounds: bounds,
    );
    if (visible && now.how == _plain) _frame = bounds;
    return now;
  }

  Future<WindowFrame> _bounds() async {
    final it = await windowManager.getBounds();
    return WindowFrame(
      x: (it.left * scale).round(),
      y: (it.top * scale).round(),
      width: (it.width * scale).round(),
      height: (it.height * scale).round(),
    );
  }

  @override
  double get scale => windowManager.getDevicePixelRatio();

  @override
  Future<WindowStand> stand() async {
    final (isVisible: _, :how, :bounds) = await _ask();
    final (:fullscreen, :maximized, minimized: _) = how;
    return (
      frame: fullscreen || maximized ? _onScreen(bounds) : _frame,
      fullscreen: fullscreen,
      maximized: maximized,
    );
  }

  /// Where it goes back to from filling this [screen]. When that is on another
  /// one, or nobody knows it, the screen itself: the player has to come up here.
  WindowFrame _onScreen(WindowFrame screen) {
    final frame = _frame;
    if (frame == null) return screen;
    final x = frame.x + frame.width / 2 - screen.x;
    final y = frame.y + frame.height / 2 - screen.y;
    final isHere = x >= 0 && x < screen.width && y >= 0 && y < screen.height;
    return isHere ? frame : screen;
  }

  @override
  Future<bool> staysOnTop() => windowManager.isAlwaysOnTop();

  Future<bool> isVisible() => windowManager.isVisible();

  /// What it was when it was hidden. A hidden window of GTK's says that it is
  /// none of these, and is it again as soon as it shows.
  _How _was = _plain;
  static const _How _plain = (
    fullscreen: false,
    maximized: false,
    minimized: false,
  );

  @override
  Future<void> hide() async {
    // They are heard in this order, so the answers are from before it hides.
    final (now, _) = await (_ask(), windowManager.hide()).wait;
    // One that was hidden already no longer says what it was.
    if (now.isVisible) _was = now.how;
  }

  @override
  Future<void> show(WindowStand stand) async {
    await _ifItCan(_restore);
    final was = _was;
    _was = _plain;
    final (:frame, :fullscreen, :maximized) = stand;
    final place = fullscreen || (maximized && was.maximized) ? null : frame;
    final scaleBefore = scale;
    await _ifItCan(() async {
      if (!fullscreen && was.fullscreen) {
        await windowManager.setFullScreen(false);
      }
      if (!maximized && was.maximized) {
        await windowManager.unmaximize();
        await _until(() async => !await windowManager.isMaximized());
      }
      if (place != null) await _setPlace(place);
    });
    await windowManager.show();
    await _ifItCan(() async {
      if (maximized && !was.maximized) await windowManager.maximize();
      await windowManager.focus();
      if (place == null || maximized) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      // One that filled the screen comes back 40 pixels too large on Wayland
      // and at the screen's corner on X11. Windows makes one larger or smaller
      // that comes to a screen with another scale. Once it is there, it can be
      // told again.
      if (scale != scaleBefore ||
          (Platform.isLinux && (was.fullscreen || was.maximized))) {
        await _setPlace(place);
      }
    });
  }

  Future<void> _setPlace(WindowFrame place) => windowManager.setBounds(
    Rect.fromLTWH(
      _logical(place.x),
      _logical(place.y),
      _logical(place.width),
      _logical(place.height),
    ),
  );

  /// Nothing can be told to one that is minimized, and on Windows it doesn't
  /// say either what it will be when it is up again.
  Future<void> _restore() async {
    if (!_was.minimized) return;
    await windowManager.restore();
    await _until(() async => !await windowManager.isMinimized());
    _was = (
      fullscreen: _was.fullscreen || await windowManager.isFullScreen(),
      maximized: _was.maximized || await windowManager.isMaximized(),
      minimized: false,
    );
  }

  /// The plugin cuts off what stands behind the point: at 125 % a window of 801
  /// pixels would come back with 800.
  double _logical(int pixels) => (pixels + 0.01 * pixels.sign) / scale;

  /// A viewer without a window is worse off than one with it in a wrong place.
  static Future<void> _ifItCan(Future<void> Function() change) async {
    try {
      await change();
    } on Object catch (error) {
      debugPrint("The app's window can't be made to stand as it was: $error");
    }
  }

  /// Windows only hears such a wish, and a place given before it is fulfilled
  /// would be lost. It gives up after half a second.
  static Future<void> _until(Future<bool> Function() isSo) async {
    for (var i = 0; i < 50 && !await isSo(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }
}

typedef _How = ({bool fullscreen, bool maximized, bool minimized});
typedef _Now = ({bool isVisible, _How how, WindowFrame bounds});
