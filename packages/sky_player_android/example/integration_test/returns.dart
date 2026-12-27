import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/host.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);
const _minute = Duration(minutes: 1);
const _limit = Timeout(Duration(minutes: 18));

/// So little that the loader soon rests, and enough to play on for a while.
const _budget = BufferBudget(
  maxBytes: 32 << 20,
  minBuffer: Duration(seconds: 15),
  maxBuffer: Duration(seconds: 30),
  startBuffer: Duration(milliseconds: 1500),
  afterRebuffer: Duration(seconds: 3),
  backBuffer: Duration(seconds: 10),
  diskCacheBytes: 0,
);

/// Somebody comes back to a film after a long time, or has another network under
/// it. No part of the suite, for it takes about 25 minutes. Emulators only: it has
/// them go into Doze, and turns their Wi-Fi off. From the root of the repository,
/// with the emulator up:
///
///     QOE_PORT=18081 bash packages/sky_player_android/tool/accept.sh \
///         emulator-5554 --file returns.dart
///
/// Once on a phone's and once on a TV's. One of them needs Android 14 or later, or
/// the test about Cronet is left out. `--name eleven`, `Doze`, `okhttp` or `cronet`
/// takes one test alone. Nobody has to do anything by hand meanwhile: `accept.sh` runs
/// what the tests ask for in the device's shell. What they measured is in the lines
/// with RETURN in `example/build/accept/SERIAL/tests.log`, and the pictures
/// `returns_*` are in `shots/` beside it.
///
/// After a run that was stopped the emulator may still be in Doze, or without its
/// Wi-Fi. This brings it back:
///
///     adb -s emulator-5554 shell "dumpsys deviceidle unforce;
///         dumpsys battery reset; svc wifi enable; input keyevent WAKEUP"
void main() {
  useDevice();
  setUp(() async => _since = await resetOrigin());

  testWidgets('back after eleven minutes it stands at its place, with its '
      'picture, until somebody presses play', (tester) async {
    if (isRealPhone) return markTestSkipped('This is for emulators.');
    final player = await _playing(tester, 'long');
    var from = 0;
    var left = Duration.zero;
    await leaveApp(
      await isTv() ? 'sleep' : 'home',
      _minute * 11,
      whileAway: () async {
        left = (await player.until('paused', (it) => it.paused)).clock.anchor;
        from = player.said.length;
      },
    );
    await player.until(
      'there again',
      (it) => it.state == PlaybackState.ready && !it.isDormant,
    );
    // Whatever would start by itself has done so by then.
    await Future<void>.delayed(_second * 5);
    await takeShot('returns_paused');
    final told = player.said.skip(from).whereType<PlayerSnapshot>();
    expect(told.where((it) => it.clock.playing || !it.paused), isEmpty);
    final place = player.engine.current.clock.anchor;
    expect((place - left).abs(), lessThan(_second * 2));

    await player.engine.play();
    await player.until(
      'on from there',
      (it) => it.clock.playing && it.clock.now > place + _second,
    );
    await takeShot('returns_playing');
    _expectNoFailure(player);
  }, timeout: _limit);

  testWidgets('back after three minutes of Doze, or of a TV\'s standby, it '
      'plays by itself, over a new connection', (tester) async {
    if (isRealPhone) return markTestSkipped('This is for emulators.');
    // Over OkHttp also where there is Cronet, and in parts: nothing but the engine
    // gives up a connection that waits for the next part. The origin wouldn't.
    final player = await _playing(
      tester,
      'doze',
      path: 'hls/master.m3u8',
      type: MediaType.hls,
      headers: _overOkHttp,
    );
    var before = <int>{};
    if (!await isTv()) addTearDown(() => shell(_outOfDoze));
    var left = Duration.zero;
    await leaveApp(
      'sleep',
      _minute * 3,
      whileAway: () async {
        left = (await player.until('paused', (it) => it.paused)).clock.anchor;
        before = await _connections();
        if (await isTv()) return;
        // Android would let go of a forced Doze only when it is told to, also with
        // the screen on. So that is told before, and not by this app: it sleeps.
        final said = await shell(
          'dumpsys battery unplug; dumpsys deviceidle force-idle; '
          "nohup sh -c 'sleep 150; $_outOfDoze' > /dev/null 2>&1 &",
        );
        debugPrint('RETURN doze: ${said.trim().replaceAll('\n', ' ')}');
        expect(said, contains('forced in to deep idle'));
      },
    );
    final back = Stopwatch()..start();
    final now = await player.until('playing', (it) => it.clock.playing);
    debugPrint(
      'RETURN plays ${back.elapsedMilliseconds} ms after Dart is back',
    );
    // A dead connection would be waited for that long.
    expect(back.elapsed, lessThan(_second * 15));
    expect((now.clock.anchor - left).abs(), lessThan(_second * 3));
    await _asksAnew('back', before);
    _expectNoFailure(player);
  }, timeout: _limit);

  for (final stack in ['okhttp', 'cronet']) {
    testWidgets('after a minute\'s pause, and as Wi-Fi goes and comes, the '
        'loaded film plays while the rest is asked for anew: $stack', (
      tester,
    ) async {
      if (isRealPhone) return markTestSkipped('This is for emulators.');
      final isOurs = stack == 'okhttp';
      if (!isOurs && !await hasCronet()) {
        return markTestSkipped('This Android has no Cronet.');
      }
      final player = await _playing(
        tester,
        stack,
        headers: isOurs ? _overOkHttp : const {},
      );
      final extra = (await player.engine.stats()).extra;
      expect(extra['network'], stack);
      final from = player.said.length;

      /// The engine hangs up over OkHttp alone. What Cronet does is only told.
      Future<void> look(String what, Future<void> Function() change) async {
        await waitUntil(
          () async =>
              (await player.engine.stats()).extra['networkRests'] != null,
          orSay: () => 'it still loads before: $what',
          limit: _minute,
        );
        final before = await _connections();
        await change();
        if (isOurs) return _asksAnew(what, before);
        await Future<void>.delayed(_second * 10);
        final since = (await _connections()).difference(before);
        debugPrint('RETURN $stack, $what: ${since.length} new connections');
      }

      await look('pause', () async {
        await player.engine.pause();
        await player.until('paused', (it) => it.paused);
        await Future<void>.delayed(_second * 70);
        await player.engine.play();
        await player.until('playing', (it) => it.clock.playing);
      });
      if (await _hasWifi()) {
        addTearDown(() => shell('svc wifi enable'));
        await look('Wi-Fi goes', () async {
          await shell('svc wifi disable');
          await waitUntil(
            () async => !await _hasWifi(),
            orSay: () => 'Wi-Fi is still there',
          );
        });
        await look('Wi-Fi comes', () async {
          await shell('svc wifi enable');
          await waitUntil(
            _hasWifi,
            orSay: () => 'Wi-Fi is still away',
            limit: _minute,
          );
        });
      } else {
        debugPrint('RETURN $stack: no Wi-Fi here, so nothing is said of it');
      }
      await player.until('playing on', (it) => it.clock.playing);
      final states = {
        for (final it in player.said.skip(from).whereType<PlayerSnapshot>())
          it.state.name,
      };
      debugPrint('RETURN $stack: $states');
      if (!isOurs) return;
      expect(states, {PlaybackState.ready.name});
      _expectNoFailure(player);
    }, timeout: _limit);
  }
}

const _outOfDoze = 'dumpsys deviceidle unforce; dumpsys battery reset';

/// Cronet can't send one that is no address, so OkHttp takes the film.
const _overOkHttp = {'Referer': 'sky'};

/// The origin's time when the test began.
var _since = 0;

/// Those over which the film was asked for.
Future<Set<int>> _connections() async => {
  for (final it in await requestsSince(_since)) it.connection,
};

/// Waits until the film is asked for over a connection that isn't one of [before].
/// It has half a minute ahead, and wouldn't have to ask by then.
Future<void> _asksAnew(String what, Set<int> before) async {
  final waited = Stopwatch()..start();
  await waitUntil(
    () async {
      try {
        return (await _connections()).difference(before).isNotEmpty;
      } on SocketException {
        // This app is on its way from one network to the other, too.
        return false;
      }
    },
    orSay: () => 'no new connection: $what',
    // Android needs a while until it takes a Wi-Fi that has just come.
    limit: _second * 25,
  );
  debugPrint('RETURN $what: asked anew after ${waited.elapsedMilliseconds} ms');
}

Future<bool> _hasWifi() async =>
    (await NetworkInterface.list()).any((it) => it.name.startsWith('wlan'));

Future<Harness> _playing(
  WidgetTester tester,
  String tag, {
  String path = 'prog.mp4',
  MediaType type = MediaType.progressive,
  Map<String, String> headers = const {},
}) async {
  final player = await Harness.start(tester);
  await player.open(
    RemoteSource(
      uri: mediaUri('returns-$tag', path),
      mediaType: type,
      headers: headers,
    ),
    start: _second * 30,
    budget: _budget,
  );
  await player.until('playing', (it) => it.clock.playing);
  await Future<void>.delayed(_second * 3);
  return player;
}

void _expectNoFailure(Harness player) =>
    expect(player.said.whereType<Failed>(), isEmpty);
