import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_android/sky_player_android.dart';
import 'package:sky_player_platform_interface/pigeon.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);

/// The size and the length of `prog.mp4`: ten minutes, a keyframe every ten
/// seconds, its index at the front.
const _filmBytes = 334760175;
const _filmLength = Duration(minutes: 10);

/// That the engine plays: a film, an HLS and a DASH stream of the origin, over
/// the network stack that this device has.
void main() {
  useDevice();

  testWidgets('A01: a film plays, seeks both ways and ends', (tester) async {
    final player = await Harness.start(tester);
    await player.open(_film('a01'));
    await player.until(
      '30 s in',
      (it) => it.clock.playing && it.clock.now >= _second * 30,
      limit: const Duration(seconds: 90),
    );
    expect(player.engine.current.duration, _near(_filmLength));

    for (final target in [_second * 300, _second * 45, _second * 421.5]) {
      final asked = Stopwatch()..start();
      await player.engine.seekTo(target);
      final landed = await player.until('on again', (it) => it.clock.playing);
      debugPrint(
        'SEEK to $target: at ${landed.clock.anchor} '
        'after ${asked.elapsedMilliseconds} ms',
      );
      expect(landed.clock.anchor, _near(target));
    }

    await player.engine.seekTo(player.engine.current.duration - _second * 4);
    await player.event<Ended>();
    expect(player.engine.current.state, PlaybackState.ended);
    expect(player.said.whereType<Failed>(), isEmpty);
  });

  testWidgets('A14: the clock runs at the rate, and a pause freezes it', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    await player.open(_film('a14'));
    await player.until('playing', (it) => it.clock.playing);

    await player.engine.setRate(1.5);
    await player.until(
      'at 1.5',
      (it) => it.clock.playing && it.clock.rate == 1.5,
    );
    final from = player.engine.current.clock;
    await player.until(
      '9 s on',
      (it) => it.clock.anchor > from.anchor + _second * 9,
    );
    final to = player.engine.current.clock;
    final ran = (to.anchor - from.anchor).inMicroseconds;
    expect(ran / (to.anchorMicros - from.anchorMicros), closeTo(1.5, 0.1));

    await player.engine.setVolume(0.3);
    await player.until('quieter', (it) => it.volume == 0.3);

    await player.engine.pause();
    final paused = await player.until(
      'paused',
      (it) => it.paused && !it.clock.playing,
    );
    // At first Media3 tells an estimate, and then where the sound has really
    // stopped. From there on nothing moves.
    await Future<void>.delayed(_second);
    final stopped = player.engine.current.clock.now;
    expect(
      (stopped - paused.clock.anchor).abs(),
      lessThan(const Duration(milliseconds: 300)),
    );
    await Future<void>.delayed(_second * 3);
    expect(player.engine.current.clock.now, stopped);

    await player.engine.play();
    final resumed = await player.until('on again', (it) => it.clock.playing);
    expect(resumed.paused, isFalse);
    expect(resumed.clock.rate, 1.5);
    expect(resumed.clock.anchor, _near(paused.clock.anchor));
  });

  testWidgets('A15: open and stop, ten times, leaves nothing behind', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    final held = <({int javaHeap, int pss})>[];
    for (var round = 1; round <= 10; round++) {
      await player.open(_film('a15'));
      await player.until('playing', (it) => it.clock.playing);
      await player.engine.stop();
      await player.until('stopped', (it) => it.state == PlaybackState.idle);
      await nothingRuns();
      held.add(await memory());
      debugPrint('MEMORY after $round: ${held.last}');
    }
    expect(player.said.whereType<Failed>(), isEmpty);
    expect(held.last.pss, lessThan(held.first.pss * 1.2));
    expect(held.last.javaHeap, lessThan(held.first.javaHeap * 1.2));
  });

  testWidgets('fifty opens in a row: the last one plays', (tester) async {
    final player = await Harness.start(tester);
    for (var turn = 1; turn <= 50; turn++) {
      final source = turn.isEven ? _film('fifty') : _hls('fifty');
      unawaited(player.open(source));
    }
    final last = await player.until('playing', (it) => it.clock.playing);
    expect(last.duration, _near(_filmLength));
    expect(player.said.whereType<Failed>(), isEmpty);
    await player.engine.stop();
    await nothingRuns();
  });

  for (final (name, source) in [('an HLS', _hls), ('a DASH', _dash)]) {
    testWidgets('$name stream plays', (tester) async {
      final player = await Harness.start(tester);
      await player.open(source('plays'));
      final playing = await player.until(
        '5 s in',
        (it) => it.clock.playing && it.clock.now > _second * 5,
      );
      expect(playing.isSeekable, isTrue);
      expect(playing.isLive, isFalse);
      expect(playing.videoWidth, isNotNull);

      await player.engine.seekTo(_second * 60);
      final landed = await player.until('on again', (it) => it.clock.playing);
      expect(landed.clock.anchor, _near(_second * 60));
    });
  }

  testWidgets('Cronet carries it where Android has one, OkHttp elsewhere', (
    tester,
  ) async {
    final since = await resetOrigin();
    final player = await Harness.start(tester);
    await player.open(_film('stack'));
    await player.until('playing', (it) => it.clock.playing);
    final network = (await player.engine.stats()).extra['network'];
    debugPrint('NETWORK $network');
    expect(network, await hasCronet() ? 'cronet' : 'okhttp');
    final [first, ...] = await requestsSince(since);
    debugPrint('NETWORK says it is ${first.userAgent}');
  });

  testWidgets('a seek asks for the part of the film that it needs', (
    tester,
  ) async {
    final since = await resetOrigin();
    final player = await Harness.start(tester);
    await player.open(_film('ranges'));
    await player.until('playing', (it) => it.clock.playing);
    var known = await _asked(since);
    expect(known.map((it) => (it.range, it.status)), [('', 200)]);

    for (final target in [_second * 300, _second * 60, _second * 540]) {
      await player.engine.seekTo(target);
      await player.until('on again', (it) => it.clock.playing);
      final all = await _asked(since);
      final [asked, ...others] = all.sublist(known.length);
      known = all;
      debugPrint(
        'RANGE for $target: ${asked.range}, and ${others.length} more',
      );
      expect(asked.status, 206);
      final from = int.parse(
        RegExp(r'^bytes=(\d+)-$').firstMatch(asked.range)![1]!,
      );
      // The picture hardly changes, so its bytes are spread evenly. The seek
      // goes to the keyframe before the target, ten seconds back at most.
      final share = target.inSeconds / _filmLength.inSeconds;
      expect(from / _filmBytes, closeTo(share, 0.03));
      expect(others, isEmpty);
    }
  });

  for (final (name, source) in [('an HLS', _hls), ('a DASH', _dash)]) {
    for (final redirects in [false, true]) {
      final setBy = redirects ? 'a redirect' : 'a playlist';
      testWidgets('$name stream sends back the cookie that $setBy sets', (
        tester,
      ) async {
        final since = await resetOrigin();
        addTearDown(resetOrigin);
        await tellOrigin('cookie', {'name': 'seen', 'value': 'yes'});
        if (redirects) await tellOrigin('host', {'redirect': '1'});
        final player = await Harness.start(tester);
        await player.open(source('cookie-$redirects'));
        await player.until(
          '10 s in',
          (it) => it.clock.playing && it.clock.now > _second * 10,
        );

        final all = await _asked(since);
        final playlists = all.where((it) => it.isPlaylist);
        final segments = all.where((it) => !it.isPlaylist);
        debugPrint(
          'COOKIE ${playlists.length} playlists, ${segments.length} segments',
        );
        expect(segments, isNotEmpty);
        expect(segments.map((it) => it.cookies), everyElement(['seen']));
        expect(all.map((it) => it.status), everyElement(lessThan(400)));
        if (!redirects) return;
        // The first answer of all was a redirect with the cookie. Whatever came
        // after it, the place it led to for one, had it.
        expect(playlists.first.status, 302);
        expect(playlists.first.cookies, isEmpty);
        expect(all.skip(1).map((it) => it.cookies), everyElement(['seen']));
        expect(segments.map((it) => it.status), contains(302));
      });
    }
  }

  testWidgets('Android tells the app how far a thread of its has got', (
    tester,
  ) async {
    // By this the engine tells a playback thread that is slow from one that
    // hangs.
    final status = await File('/proc/self/task/$pid/status').readAsLines();
    final steps = status.where((it) => it.contains('ctxt_switches:'));
    debugPrint('STEPS $steps');
    expect(steps, hasLength(2));
    expect(int.parse(steps.first.split(':').last), greaterThan(0));
  });

  testWidgets('no call waits for a decoder', (tester) async {
    final spent = <String, List<Duration>>{};
    for (var round = 0; round < 20; round++) {
      final player = await Harness.start(
        tester,
        engine: PigeonPlayerEngine(
          initialCapabilities: kAndroidInitialCapabilities,
          surfaceBuilder: (_, playerId) => SkyPlayerSurface(playerId: playerId),
          api: SkyPlayerHostApi(messageChannelSuffix: 'timed'),
        ),
      );
      Future<void> play() async {
        unawaited(player.open(_film('times')));
        await player.until('playing', (it) => it.clock.playing);
      }

      await play();
      await times();
      await play();
      await player.engine.stop();
      await play();
      await player.dispose();
      for (final MapEntry(key: call, value: took) in (await times()).entries) {
        // The second `open` was made while nothing played.
        spent.putIfAbsent(call, () => []).add(took.first);
      }
    }
    expect(spent.keys, unorderedEquals(['open', 'stop', 'dispose']));
    for (final MapEntry(key: call, value: all) in spent.entries) {
      all.sort();
      debugPrint(
        'TIMES $call while a film plays: median ${all[10]}, worst ${all.last}',
      );
      // To wait for a decoder takes ten times as long.
      expect(all[10], lessThan(const Duration(milliseconds: 50)), reason: call);
    }
  });
}

/// At most a second off [target].
Matcher _near(Duration target) => predicate<Duration>(
  (it) => (it - target).abs() <= _second,
  'within a second of $target',
);

/// Every request for media since [epochMs].
Future<List<OriginRequest>> _asked(int epochMs) async => [
  for (final it in await requestsSince(epochMs))
    if (!it.path.startsWith('/_control')) it,
];

extension on OriginRequest {
  bool get isPlaylist => RegExp(r'\.(m3u8|mpd)(\?|$)').hasMatch(path);
}

RemoteSource _film(String tag) => RemoteSource(
  uri: mediaUri(tag, 'prog.mp4'),
  mediaType: MediaType.progressive,
);

RemoteSource _hls(String tag) => RemoteSource(
  uri: mediaUri(tag, 'hls/master.m3u8'),
  mediaType: MediaType.hls,
);

RemoteSource _dash(String tag) => RemoteSource(
  uri: mediaUri(tag, 'dash/manifest.mpd'),
  mediaType: MediaType.dash,
);
