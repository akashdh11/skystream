import 'dart:async';
import 'dart:io';
import 'dart:ui' show Rect;

import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv_example/flutter_window.dart';
import 'package:sky_player_mpv_example/two_windows.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:window_manager/window_manager.dart';

import 'trial.dart';

/// What only a machine with a screen shows: this app's window goes behind the
/// player's, and comes back.
final twoWindows = [
  Check('the player takes the place of the app, and gives it back', (it) async {
    final pair = await _Pair.of(it);
    final before = await windowManager.getBounds();
    await pair.play();
    final frame = await it.player.window!.frame();
    // Linux doesn't say where a window is.
    if (frame != null) expect(frame, (await pair.app.stand()).frame);
    final alive = await _livesOn();
    final back = await pair.leave();
    expect(await windowManager.getBounds(), before);
    return {...alive, 'back': back};
  }),
  Check('a moved player leaves the app where it was moved to', (it) async {
    final pair = await _Pair.of(it);
    final before = await windowManager.getBounds();
    await pair.play();
    final window = it.player.window!;
    final from = (await pair.app.stand()).frame!;
    final to = WindowFrame(
      x: from.x + 40,
      y: from.y + 30,
      width: from.width - 200,
      height: from.height - 100,
    );
    await window.place(frame: to);
    await _settle();
    await pair.leave();
    final after = (await pair.app.stand()).frame!;
    expect(after.width, closeTo(to.width, 2));
    expect(after.height, closeTo(to.height, 2));
    if (Platform.isWindows) expect((after.x, after.y), (to.x, to.y));
    await windowManager.setBounds(before);
    return {'width': after.width, 'height': after.height};
  }),
  Check('maximized goes over and comes back', (it) async {
    final pair = await _Pair.of(it);
    final before = await windowManager.getBounds();
    await windowManager.maximize();
    await _until(windowManager.isMaximized);
    await pair.play();
    expect(it.player.window!.isMaximized, isTrue);
    await _settle();
    final size = it.player.osd!.size.value;
    await it.player.window!.setMaximized(false);
    await it.until(
      'it is no longer maximized',
      () => !it.player.window!.isMaximized,
    );
    await _settle();
    await pair.leave();
    await _until(() async => !await windowManager.isMaximized());
    await _settle();
    expect(await windowManager.getBounds(), before);
    return {'width': size.width, 'height': size.height};
  }),
  Check('full screen goes over, and ends in both', (it) async {
    final pair = await _Pair.of(it);
    final before = await windowManager.getBounds();
    await windowManager.setFullScreen(true);
    await _until(windowManager.isFullScreen);
    await pair.play();
    expect(it.player.window!.isFullscreen, isTrue);
    await _settle();
    final size = it.player.osd!.size.value;
    await it.player.window!.setFullscreen(false);
    await _settle();
    await pair.leave();
    await _until(() async => !await windowManager.isFullScreen());
    await _settle();
    expect(await windowManager.getBounds(), before);
    return {'width': size.width, 'height': size.height};
  }),
  Check('a player that dies gives the place back', (it) async {
    final pair = await _Pair.of(it);
    final before = await windowManager.getBounds();
    await pair.play();
    final time = Stopwatch()..start();
    it.mpv.command(['quit']).ignore();
    await _until(pair.app.isVisible);
    final back = time.elapsedMicroseconds / 1e6;
    await _settle();
    expect(it.failures, hasLength(1));
    expect(await windowManager.getBounds(), before);
    // The next film takes it again.
    await pair.play();
    return {'back': back, 'again': await pair.leave()};
  }),
  Check('hidden twice, it still comes back as it was', (it) async {
    final pair = await _Pair.of(it);
    final before = await windowManager.getBounds();
    final stand = await pair.app.stand();
    await windowManager.maximize();
    await _until(windowManager.isMaximized);
    await _settle();
    await pair.app.hide();
    await _settle();
    await pair.app.hide();
    await _settle();
    await pair.app.show(stand);
    await _settle();
    expect(await windowManager.isMaximized(), isFalse);
    expect(await windowManager.getBounds(), before);
    return const {};
  }),
  Check('hidden while it is minimized, it comes back in its place', (it) async {
    final pair = await _Pair.of(it);
    final before = await windowManager.getBounds();
    await windowManager.minimize();
    await _settle();
    // Wayland tells nobody that a window is minimized.
    final isMinimized = await windowManager.isMinimized();
    if (Platform.isWindows) expect(isMinimized, isTrue);
    final stand = await pair.app.stand();
    await pair.app.hide();
    await _settle();
    await pair.app.show(stand);
    await _settle();
    expect(await windowManager.isMinimized(), isFalse);
    expect(await pair.app.isVisible(), isTrue);
    expect(await windowManager.getBounds(), before);
    return {'told': isMinimized ? 1 : 0};
  }),
];

/// The two windows of a trial.
final class _Pair {
  _Pair._(this.it, this.app, this.windows);

  static Future<_Pair> of(Trial it) async {
    final app = await FlutterWindow.follow();
    await _until(app.isVisible);
    // On a small screen the desktop maximizes it, and then nobody knows its
    // place.
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
      await _until(() async => !await windowManager.isMaximized());
    }
    await windowManager.setBounds(const Rect.fromLTWH(60, 60, 800, 500));
    await _settle();
    final windows = TwoWindows(
      app,
      it.player,
      system: Platform.isWindows
          ? WindowSystem.windows
          : (Platform.environment['WAYLAND_DISPLAY'] ?? '').isEmpty
          ? WindowSystem.x11
          : WindowSystem.wayland,
      onError: (error) => fail("The app's window: $error"),
    );
    addTearDown(windows.leave);
    return _Pair._(it, app, windows);
  }

  final Trial it;
  final FlutterWindow app;
  final TwoWindows windows;

  Future<void> play() async {
    await windows.begin(title: 'A film in the place of the app');
    expect(await app.isVisible(), isTrue, reason: 'nothing plays yet');
    await it.open('prog.mp4', start: 60);
    await it.untilAt(60);
    await _until(() async => !await app.isVisible());
    await _settle();
  }

  /// Answers how many seconds it took until the app was back.
  Future<double> leave() async {
    final time = Stopwatch()..start();
    final left = windows.leave();
    await _until(app.isVisible);
    final back = time.elapsedMicroseconds / 1e6;
    await left;
    expect(it.player.window!.isVisible, isFalse);
    await _settle();
    return back;
  }
}

/// What goes on in the app while its window is hidden: NP-07's Task 14 builds
/// on it.
Future<Map<String, num>> _livesOn() async {
  const long = Duration(seconds: 3);
  var ticks = 0;
  final timer = Timer.periodic(
    const Duration(milliseconds: 100),
    (_) => ticks++,
  );
  var frames = 0;
  final time = Stopwatch()..start();
  while (time.elapsed < long) {
    SchedulerBinding.instance.scheduleFrame();
    try {
      await SchedulerBinding.instance.endOfFrame.timeout(
        const Duration(milliseconds: 500),
      );
      frames++;
    } on TimeoutException {
      // None came.
    }
  }
  timer.cancel();
  return {
    'ticks': ticks,
    'frames': frames,
    // 0 detached, 1 resumed, 2 inactive, 3 hidden, 4 paused.
    'state': SchedulerBinding.instance.lifecycleState?.index ?? -1,
  };
}

/// Lets the window manager do what it was asked for.
Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 700));

Future<void> _until(Future<bool> Function() holds) async {
  final time = Stopwatch()..start();
  while (!await holds()) {
    if (time.elapsed.inSeconds >= 5) fail('Still not after 5 s');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}
