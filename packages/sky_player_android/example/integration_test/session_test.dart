import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/host.dart';
import 'support/origin.dart';

/// What the system has of the player: the buttons of a headset, a remote and the
/// lock screen, the notification, and playback with the screen off.
void main() {
  useDevice();

  testWidgets('the system reads what plays, and its keys reach it', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    final engine = player.engine;
    final reads = <String>[];

    Future<void> systemReads(String state) async {
      SystemSession? session;
      await waitUntil(
        () async => (session = await systemSession())?.state == state,
        orSay: () => 'the system does not read $state but:\n${session?.text}',
      );
      reads.add(state);
      expect(session!.text, isNot(contains('10.0.2.2')));
    }

    /// Presses [key], and waits until the engine tells of [action].
    Future<void> press(
      String key,
      RemoteAction action, {
      bool handled = true,
      Future<void> Function(String key) by = pressMediaKey,
    }) async {
      final after = player.said.length;
      await by(key);
      final told = await player.event<RemoteCommand>(after: after);
      expect((told.action, told.handled), (action, handled), reason: key);
    }

    // The server says nothing for a while.
    await resetOrigin();
    await tellOrigin('stall', {'secs': '60'});
    await player.open(
      RemoteSource(
        uri: mediaUri('session', 'prog.mp4'),
        mediaType: MediaType.progressive,
      ),
      metadata: const MediaMetadata(
        title: 'A film',
        subtitle: 'Its second line',
        hasNext: true,
      ),
    );
    await systemReads('BUFFERING');
    await resetOrigin();
    await player.until('playing', (it) => it.clock.playing);
    await systemReads('PLAYING');
    final session = (await systemSession())!;
    expect(session.text, contains('A film'));
    expect(session.text, contains('Its second line'));
    // Android's ACTION_SKIP_TO_NEXT, and ACTION_SKIP_TO_PREVIOUS.
    expect(session.actions & 0x20, isNot(0));
    expect(session.actions & 0x10, 0);

    await press('pause', RemoteAction.pause);
    await player.until('paused', (it) => it.paused);
    await systemReads('PAUSED');
    await press('play', RemoteAction.play);
    await player.until('playing', (it) => it.clock.playing);
    await press('next', RemoteAction.next, handled: false);
    await press('fast-forward', RemoteAction.seekForward);
    await player.until('ten seconds on', (it) => it.clock.playing);
    expect(engine.current.clock.now, greaterThan(const Duration(seconds: 10)));
    await press('rewind', RemoteAction.seekBackward);
    await player.until('playing', (it) => it.clock.playing);

    // The app says that a jump would never arrive. Android's ACTION_SEEK_TO.
    expect((await systemSession())!.actions & 0x100, isNot(0));
    await engine.setMediaMetadata(
      const MediaMetadata(title: 'A film', hasNext: true, canSeek: false),
    );
    await waitUntil(
      () async => (await systemSession())!.actions & 0x100 == 0,
      orSay: () => 'the system still offers a seek',
    );
    final asked = player.said.length;
    await pressMediaKey('fast-forward');
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(player.said.skip(asked).whereType<RemoteCommand>(), isEmpty);

    // A remote's keys, which reach the app on the screen first.
    await press('input keyevent 127', RemoteAction.pause, by: shell);
    await player.until('paused', (it) => it.paused);
    await press('input keyevent 126', RemoteAction.play, by: shell);
    await player.until('playing', (it) => it.clock.playing);
    await press('input keyevent 85', RemoteAction.pause, by: shell);
    await player.until('paused', (it) => it.paused);
    await press('input keyevent 85', RemoteAction.play, by: shell);
    await player.until('playing', (it) => it.clock.playing);

    // The connection stands still in the middle of the film, until the system
    // has read it. On a real phone the cable to this computer still holds more
    // than twelve seconds of the film.
    await tellOrigin('stall', {'secs': '60'});
    await player.until(
      'buffering',
      (it) => it.state == PlaybackState.buffering,
      limit: const Duration(seconds: 60),
    );
    await systemReads('BUFFERING');
    await resetOrigin();
    await player.until('playing', (it) => it.clock.playing);
    await systemReads('PLAYING');

    await player.dispose();
    await waitUntil(
      () async => await systemSession() == null,
      orSay: () => 'the system still has a session',
    );
    debugPrint('The system read ${reads.join(', ')}');
  });

  testWidgets('after a failure Play is for the app to answer', (tester) async {
    final player = await Harness.start(tester);
    await resetOrigin();
    await player.open(
      RemoteSource(
        uri: mediaUri('gone', 'not-there.mp4'),
        mediaType: MediaType.progressive,
      ),
      metadata: const MediaMetadata(title: 'A film'),
    );
    await player.event<Failed>();
    await waitUntil(
      // Android's ACTION_PLAY and ACTION_PLAY_PAUSE.
      () async => ((await systemSession())?.actions ?? 0) & 0x204 != 0,
      orSay: () => 'the system offers no Play',
    );
    await pressMediaKey('play');
    final told = await player.event<RemoteCommand>();
    expect((told.action, told.handled), (RemoteAction.play, false));
    expect(player.engine.current.state, PlaybackState.failed);
  });

  testWidgets('a film that waits for the viewer leaves the keys to others', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    await resetOrigin();
    await player.open(
      RemoteSource(
        uri: mediaUri('waits', 'prog.mp4'),
        mediaType: MediaType.progressive,
      ),
      metadata: const MediaMetadata(title: 'A film'),
    );
    await player.until('playing', (it) => it.clock.playing);
    Future<void> stateIs(String? state) => waitUntil(
      () async => (await systemSession())?.state == state,
      orSay: () => 'the system does not read $state',
    );
    await stateIs('PLAYING');
    await leaveApp(
      'home',
      const Duration(seconds: 10),
      whileAway: () => stateIs(null),
    );
    await player.until('playing', (it) => it.clock.playing);
    await stateIs('PLAYING');
  });

  testWidgets("a remote's keys reach a film that plays on behind other apps", (
    tester,
  ) async {
    // There the other app is somebody's own.
    if (isRealPhone) return markTestSkipped('no keys for other apps');
    final player = await Harness.start(tester);
    await resetOrigin();
    await player.engine.setBackgroundPlayback(true);
    await player.open(
      RemoteSource(
        uri: mediaUri('behind', 'prog.mp4'),
        mediaType: MediaType.progressive,
      ),
      metadata: const MediaMetadata(title: 'A film', hasNext: true),
    );
    await player.until('playing', (it) => it.clock.playing);
    await leaveApp(
      'home',
      const Duration(seconds: 25),
      whileAway: () async {
        await waitUntil(
          () async => (await serviceInForeground()) ?? false,
          orSay: () => 'the service is not in the foreground',
        );
        expect(player.engine.current.paused, isFalse);
        // Pause, Play, and twice the one key that is both. The system hands
        // them on, as those of a real remote.
        for (final (code, action) in const [
          (127, RemoteAction.pause),
          (126, RemoteAction.play),
          (85, RemoteAction.pause),
          (85, RemoteAction.play),
        ]) {
          final after = player.said.length;
          await shell('input keyevent $code');
          final told = await player.event<RemoteCommand>(after: after);
          expect((told.action, told.handled), (action, true), reason: '$code');
          await player.until(
            '$action behind other apps',
            (it) => action == RemoteAction.pause ? it.paused : it.clock.playing,
          );
        }
        expect(hasLeft, isTrue);
      },
    );
    await player.until('playing', (it) => it.clock.playing);
  });

  testWidgets('three minutes with the screen off, and a TV that is off', (
    tester,
  ) async {
    if (isRealPhone) return markTestSkipped('it locks');
    final poster = await _Poster.serve();
    addTearDown(poster.close);
    addTearDown(() => shell('input keyevent 224; wm dismiss-keyguard'));
    final player = await Harness.start(tester);
    final engine = player.engine;
    await resetOrigin();
    await engine.setBackgroundPlayback(true);
    await player.open(
      RemoteSource(
        uri: mediaUri('dark', 'accept/dash_20m/manifest.mpd'),
        mediaType: MediaType.dash,
      ),
      metadata: MediaMetadata(
        title: 'A concert',
        subtitle: 'With the screen off',
        artwork: poster.uri,
        hasNext: true,
        hasPrevious: true,
      ),
    );
    await player.until('playing', (it) => it.clock.playing);
    await waitUntil(
      () async => (await serviceInForeground()) ?? false,
      orSay: () => 'the service is not in the foreground',
    );
    await waitUntil(
      () async => (await notification())?.contains('largeIcon=Icon') ?? false,
      orSay: () => 'there is no notification with a picture',
    );
    expect(await notification(), isNot(contains('127.0.0.1')));
    if (!await isTv()) {
      await shell('cmd statusbar expand-notifications; sleep 2');
      await takeShot('session_notification');
      await shell('cmd statusbar collapse');
    }

    expect(await isKeptAwake(), isFalse);

    await shell('input keyevent 223; sleep 2');
    if (await isTv()) {
      // A TV that is switched off plays for nobody, and lets the box sleep.
      await player.until('held back', (it) => it.paused);
      expect(await isKeptAwake(), isFalse);
      await Future<void>.delayed(const Duration(seconds: 40));
      expect(await isKeptAwake(), isFalse);
      await shell('input keyevent 224; sleep 2');
      // Google's assistant has every session pause when a TV goes dark. Where it runs, the viewer finds the film paused.
      final wasPaused = player.said.whereType<RemoteCommand>().any(
        (it) => it.action == RemoteAction.pause,
      );
      debugPrint(
        'Dark: ${wasPaused ? 'the system paused it' : 'nobody paused it'}',
      );
      if (wasPaused) {
        await player.until(
          'back',
          (it) => it.paused && it.state == PlaybackState.ready,
        );
        await engine.play();
      }
      await player.until('on again', (it) => it.clock.playing);
      return;
    }
    final dark = Stopwatch()..start();
    var asked = 0;
    for (var minute = 1; minute <= 3; minute++) {
      if (minute == 3) {
        // The film has three minutes, and some of them are gone.
        await engine.seekTo(Duration.zero);
        await player.until('playing', (it) => it.clock.playing);
      }
      final before = engine.current.clock.now;
      final since = DateTime.now().millisecondsSinceEpoch;
      await Future<void>.delayed(const Duration(minutes: 1));
      final moved = engine.current.clock.now - before;
      final requests = await requestsSince(since);
      asked += requests.length;
      debugPrint('Dark, minute $minute: $moved on, ${requests.length} asked');
      expect(moved, greaterThan(const Duration(seconds: 55)));
      expect(requests, isNotEmpty);
    }
    debugPrint('Dark for ${dark.elapsed}, $asked asked');
    expect(await isKeptAwake(), isTrue);
    await shell('input keyevent 224; sleep 2');
    await takeShot('session_lock_screen');

    // The lock screen's button.
    await pressMediaKey('pause');
    await player.until('paused', (it) => it.paused);
    expect(await isKeptAwake(), isFalse);
    await pressMediaKey('play');
    await player.until('playing', (it) => it.clock.playing);
    expect(await serviceInForeground(), isTrue);

    await player.dispose();
    await waitUntil(
      () async =>
          await serviceInForeground() == null && await notification() == null,
      orSay: () => 'something is left of the service or its notification',
    );
    expect(await systemSession(), isNull);
    expect(await isKeptAwake(), isFalse);
  }, timeout: const Timeout(Duration(minutes: 9)));

  testWidgets('a paused film whose small window was closed has its buttons '
      'again once the app is back', (tester) async {
    addTearDown(() => shell('am start -n $app/.MainActivity; sleep 2'));
    final player = await Harness.start(tester);
    await resetOrigin();
    await player.engine.setBackgroundPlayback(true);
    await player.open(
      RemoteSource(
        uri: mediaUri('closed', 'prog.mp4'),
        mediaType: MediaType.progressive,
      ),
      metadata: const MediaMetadata(title: 'A film'),
    );
    await player.until('playing', (it) => it.clock.playing);
    if (!await goSmall()) return markTestSkipped('no small window here');
    await player.engine.pause();
    await player.until('paused', (it) => it.paused);
    await shell('sleep 2');

    // Down to the circle with the X, as with a finger.
    final stacks = await shell('am stack list');
    final window = RegExp(
      r'bounds=\[(\d+),(\d+)\]\[(\d+),(\d+)\][^\n]*\n[^\n]*pinned',
    ).firstMatch(stacks)!;
    final [left, top, right, bottom] = [
      for (var i = 1; i <= 4; i++) int.parse(window[i]!),
    ];
    final size = RegExp(r'(\d+)x(\d+)').allMatches(await shell('wm size')).last;
    final (width, height) = (int.parse(size[1]!), int.parse(size[2]!));
    await shell(
      'input swipe ${(left + right) ~/ 2} ${(top + bottom) ~/ 2} '
      '${width ~/ 2} ${height * 92 ~/ 100} 1200; sleep 3',
    );
    expect(await shell('am stack list'), isNot(contains('pinned')));
    await waitUntil(
      () async =>
          await serviceInForeground() == null && await notification() == null,
      orSay: () => 'its buttons are still there after the X',
    );

    await shell('am start -n $app/.MainActivity; sleep 2');
    expect(player.engine.current.paused, isTrue);
    await shell('input keyevent 3; sleep 3');
    await waitUntil(
      () async => await notification() != null,
      orSay: () => 'it has no buttons behind the launcher',
    );
    expect(player.engine.current.paused, isTrue);
    await pressMediaKey('play');
    await player.until('playing', (it) => it.clock.playing);
  });

  testWidgets('an app that is swiped away falls silent', (tester) async {
    // There the shell knows no task without its stack, and one stack has both
    // tasks: this very test would go with the other one, and nothing would end.
    if (await androidLevel() < 28) return markTestSkipped('it takes the test');
    addTearDown(() => shell('am start -n $app/.MainActivity'));
    final player = await Harness.start(tester);
    await resetOrigin();
    await player.engine.setBackgroundPlayback(true);
    await player.open(
      RemoteSource(
        uri: mediaUri('swipe', 'prog.mp4'),
        mediaType: MediaType.progressive,
      ),
      metadata: const MediaMetadata(title: 'A film'),
    );
    await player.until('playing', (it) => it.clock.playing);
    await waitUntil(
      () async => (await serviceInForeground()) ?? false,
      orSay: () => 'the service is not in the foreground',
    );
    await shell('am start -n $app/.SecondTask; sleep 2');
    expect(player.engine.current.paused, isFalse);
    final tasks = await shell('am stack list');
    final task = RegExp(r'taskId=(\d+): \S*SecondTask').firstMatch(tasks)!;
    // Up to Android 11 or so a stack has a number of its own.
    final stacks = RegExp(
      r'^Stack id=(\d+)',
      multiLine: true,
    ).allMatches(tasks.substring(0, task.start));
    await shell('am stack remove ${(stacks.lastOrNull ?? task)[1]}');
    final told = await player.event<RemoteCommand>();
    expect((told.action, told.handled), (RemoteAction.stop, true));
    await player.until('paused', (it) => it.paused);
    await waitUntil(
      () async =>
          await serviceInForeground() == null && await notification() == null,
      orSay: () => 'something is left of the service or its notification',
    );
  });
}

/// A server on the device with one picture.
final class _Poster {
  _Poster._(this._server);

  static Future<_Poster> serve() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawColor(const Color(0xFF009688), BlendMode.src)
      ..drawCircle(
        const Offset(400, 500),
        300,
        Paint()..color = const Color(0xFFFFC107),
      );
    canvas.drawCircle(const Offset(400, 500), 100, Paint());
    final image = await recorder.endRecording().toImage(800, 1200);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      request.response.add(bytes!.buffer.asUint8List());
      unawaited(request.response.close());
    });
    return _Poster._(server);
  }

  final HttpServer _server;

  Uri get uri => Uri.parse('http://127.0.0.1:${_server.port}/poster.png');

  Future<void> close() => _server.close(force: true);
}
