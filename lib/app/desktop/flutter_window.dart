import 'dart:async';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, visibleForTesting;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/app/desktop/desktop_window.dart'
    show kInitialWindowSize;
import 'package:skystream/app/desktop/two_windows.dart';
import 'package:skystream/common/desktop/full_screen_window.dart'
    show fullScreenWindow;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:window_manager/window_manager.dart'
    show WindowListener, windowManager;

/// The window this app is drawn in, as `window_manager` knows it. That counts in
/// logical pixels, and the player in those of the screen.
///
/// Taken over from `packages/sky_player_mpv/example/lib/flutter_window.dart`,
/// where it was tried on Windows, Wayland and X11. Every wait and every second
/// call here answers something that was seen there. Stay on Top is the app's
/// setting and not asked of the window: see `player_window_guard.dart`.
final class FlutterWindow with WindowListener {
  /// Follows the window from now on: once it fills the screen, nobody says any
  /// more where it goes back to.
  ///
  /// The scale is what `window_manager` itself counts with. That reads it from
  /// the engine, past the test's own window, so a test brings [scaleOf].
  FlutterWindow({@visibleForTesting double Function()? scaleOf})
    : _scaleOf = scaleOf ?? windowManager.getDevicePixelRatio {
    windowManager.addListener(this);
  }

  final double Function() _scaleOf;

  void dispose() {
    _calm?.cancel();
    windowManager.removeListener(this);
  }

  WindowFrame? _frame;
  Timer? _calm;

  /// A window that is dragged says so hundreds of times, and one that is being
  /// maximized has its new size before it says that it is maximized.
  @override
  void onWindowEvent(String eventName) {
    _calm?.cancel();
    _calm = Timer(
      const Duration(milliseconds: 250),
      () => unawaited(_ifItCan(_learn)),
    );
  }

  Future<void> _learn() async {
    if (!await windowManager.isVisible() ||
        await windowManager.isMinimized() ||
        await windowManager.isMaximized() ||
        await windowManager.isFullScreen()) {
      return;
    }
    _frame = await _bounds();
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

  double get scale => _scaleOf();

  Future<WindowStand> stand() async {
    await _learn();
    final fullscreen = await windowManager.isFullScreen();
    final maximized = await windowManager.isMaximized();
    return (
      frame: fullscreen || maximized ? _onScreen(await _bounds()) : _frame,
      fullscreen: fullscreen,
      maximized: maximized,
    );
  }

  /// Where it goes back to from filling this [screen]. When that is on another
  /// one, or nobody knows it, the middle of the screen: the player has to come up
  /// here. An app that starts in Full screen mode has never stood anywhere else.
  WindowFrame _onScreen(WindowFrame screen) {
    final frame = _frame;
    if (frame != null) {
      final x = frame.x + frame.width / 2 - screen.x;
      final y = frame.y + frame.height / 2 - screen.y;
      if (x >= 0 && x < screen.width && y >= 0 && y < screen.height) {
        return frame;
      }
    }
    // One as large as the screen would be no way back.
    int fit(int size, int room) => size < room ? size : room * 2 ~/ 3;
    final first = kInitialWindowSize * scale;
    final width = fit(frame?.width ?? first.width.round(), screen.width);
    final height = fit(frame?.height ?? first.height.round(), screen.height);
    return WindowFrame(
      x: screen.x + (screen.width - width) ~/ 2,
      y: screen.y + (screen.height - height) ~/ 2,
      width: width,
      height: height,
    );
  }

  /// What it was when it was hidden. A hidden window of GTK's says that it is
  /// none of these, and is it again as soon as it shows.
  var _was = _plain;
  static const _plain = (fullscreen: false, maximized: false, minimized: false);

  Future<void> hide() async {
    // One that is hidden already no longer says what it was.
    if (!await windowManager.isVisible()) return;
    _was = (
      fullscreen: await windowManager.isFullScreen(),
      maximized: await windowManager.isMaximized(),
      minimized: await windowManager.isMinimized(),
    );
    await windowManager.hide();
  }

  /// One that [isNew] has never shown. It is maximised before it does, or it
  /// would be seen to grow. A system that does nothing to a hidden window is
  /// told again afterwards, as for any other.
  Future<void> show(WindowStand stand, {bool isNew = false}) async {
    await _ifItCan(_restore);
    final was = _was;
    _was = _plain;
    final (:frame, :fullscreen, :maximized) = stand;
    final place = fullscreen || (maximized && was.maximized) ? null : frame;
    final scaleBefore = scale;
    await _ifItCan(() async {
      if (!fullscreen && was.fullscreen) {
        await fullScreenWindow.put(fullScreen: false);
      }
      if (!maximized && was.maximized) {
        await windowManager.unmaximize();
        await _until(() async => !await windowManager.isMaximized());
      }
      if (place != null) await _setPlace(place);
      if (isNew && maximized) {
        await windowManager.maximize();
        await _until(windowManager.isMaximized);
      }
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
          (defaultTargetPlatform == TargetPlatform.linux &&
              (was.fullscreen || was.maximized))) {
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
      talker.warning(
        'Player window: the app\'s does not stand as it should '
        '(${error.runtimeType})',
      );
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
