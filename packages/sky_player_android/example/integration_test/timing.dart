import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);

/// How long things take. No part of the suite, and no figure here fails a run:
/// on a busy Mac they say nothing. `lanes/quiet` runs it as an app that was
/// built before, when nobody works, and reads the `TIMING` lines in the log.
void main() {
  useDevice();

  for (final (name, path, type, times) in [
    ('mp4', 'prog.mp4', MediaType.progressive, 5),
    ('mp4 of 20 Mbit/s', 'accept/prog_20m.mp4', MediaType.progressive, 3),
    ('mkv, HEVC', 'accept/hevc_ac3.mkv', MediaType.progressive, 3),
    ('HLS', 'hls/master.m3u8', MediaType.hls, 5),
    ('DASH', 'dash/manifest.mpd', MediaType.dash, 3),
  ]) {
    testWidgets('start: $name', (tester) async {
      final player = await Harness.start(tester);
      final took = <int>[];
      for (var time = 0; time < times; time++) {
        final watch = Stopwatch()..start();
        await player.open(
          RemoteSource(uri: mediaUri('start$time', path), mediaType: type),
        );
        await player.until('playing', (it) => it.clock.playing);
        took.add(watch.elapsedMilliseconds);
        await Future<void>.delayed(_second * 2);
      }
      _tell('start $name', took);
    });
  }

  testWidgets('start: live', (tester) async {
    await resetOrigin();
    await tellOrigin('live', {'kind': 'hls', 'secs': '300'});
    final player = await Harness.start(tester);
    final playlist = mediaUri('live', 'live/index.m3u8');
    await waitUntil(
      () async =>
          '#EXTINF'.allMatches(await fetchText(playlist) ?? '').length > 3,
      orSay: () => 'no live playlist',
      limit: _second * 90,
    );
    final took = <int>[];
    for (var time = 0; time < 3; time++) {
      final watch = Stopwatch()..start();
      await player.open(
        RemoteSource(
          uri: mediaUri('live$time', 'live/index.m3u8'),
          mediaType: MediaType.hls,
          isLiveHint: true,
        ),
      );
      await player.until('playing', (it) => it.clock.playing);
      took.add(watch.elapsedMilliseconds);
      await Future<void>.delayed(_second * 2);
    }
    await resetOrigin();
    _tell('start live', took);
  });

  for (final (name, path) in [
    ('mp4', 'prog.mp4'),
    ('mp4 of 20 Mbit/s', 'accept/prog_20m.mp4'),
  ]) {
    testWidgets('seeks: $name', (tester) async {
      final player = await Harness.start(tester);
      await player.open(
        RemoteSource(
          uri: mediaUri('seeks', path),
          mediaType: MediaType.progressive,
        ),
        budget: const BufferBudget(
          maxBytes: 192 << 20,
          minBuffer: Duration(seconds: 15),
          maxBuffer: Duration(seconds: 180),
          startBuffer: Duration(milliseconds: 1500),
          afterRebuffer: Duration(seconds: 3),
          backBuffer: Duration(seconds: 30),
          diskCacheBytes: 0,
        ),
      );
      await player.until(
        '40 s in',
        (it) => it.clock.playing && it.clock.now >= _second * 40,
        limit: _second * 90,
      );
      final back = <int>[];
      final forward = <int>[];
      for (var time = 0; time < 5; time++) {
        final at = player.engine.current.clock.now;
        back.add(await _seek(player, at - _second * 25));
        await Future<void>.delayed(_second * 2);
        forward.add(await _seek(player, at));
        await Future<void>.delayed(_second * 2);
      }
      _tell('25 s back, $name', back);
      _tell('25 s on again, $name', forward);

      final far = <int>[];
      for (final place in [0.8, 0.3, 0.6, 0.1, 0.9]) {
        far.add(await _seek(player, player.engine.current.duration * place));
        await Future<void>.delayed(_second * 2);
      }
      _tell('far away, $name', far);
    });
  }

  testWidgets('a drag', (tester) async {
    final player = await Harness.start(tester);
    await player.open(_film('drag'), start: _second * 30);
    await player.until('playing', (it) => it.clock.playing);
    await player.engine.setScrubbing(true);
    final took = <int>[];
    for (var step = 1; step <= 20; step++) {
      final watch = Stopwatch()..start();
      await player.engine.seekTo(
        _second * (30 + step * 7),
        mode: SeekMode.keyframe,
      );
      await player.until('there', (it) => it.state == PlaybackState.ready);
      took.add(watch.elapsedMilliseconds);
    }
    await player.engine.setScrubbing(false);
    _tell('step of a drag', took);
    _tell('exact seek after it', [await _seek(player, _second * 171)]);
  });

  testWidgets('the clock at other speeds', (tester) async {
    final player = await Harness.start(tester);
    await player.open(_film('speed'));
    await player.until('playing', (it) => it.clock.playing);
    for (final rate in [1.0, 1.5, 2.0]) {
      await player.engine.setRate(rate);
      await player.until('at $rate', (it) => it.clock.rate == rate);
      await Future<void>.delayed(_second * 2);
      final before = await player.engine.stats();
      final from = player.engine.current.clock;
      await Future<void>.delayed(_second * 30);
      final to = player.engine.current.clock;
      final after = await player.engine.stats();
      final ran = (to.anchor - from.anchor).inMicroseconds;
      debugPrint(
        'TIMING speed $rate: ${(ran / (to.anchorMicros - from.anchorMicros)).toStringAsFixed(3)}, '
        '${(after.renderedFrames ?? 0) - (before.renderedFrames ?? 0)} pictures in 30 s, '
        '${after.droppedFrames - before.droppedFrames} dropped',
      );
    }
  });
}

RemoteSource _film(String tag) => RemoteSource(
  uri: mediaUri(tag, 'prog.mp4'),
  mediaType: MediaType.progressive,
);

/// How many milliseconds the film takes until it plays on at [target].
Future<int> _seek(Harness player, Duration target) async {
  final watch = Stopwatch()..start();
  await player.engine.seekTo(target);
  await player.until('on again', (it) => it.clock.playing);
  final took = watch.elapsedMilliseconds;
  // Not on the way there.
  expect((player.engine.current.clock.now - target).abs(), lessThan(_second));
  return took;
}

void _tell(String what, List<int> took) {
  final sorted = [...took]..sort();
  debugPrint(
    'TIMING $what: ${sorted[sorted.length ~/ 2]} ms in the middle, $took',
  );
}
