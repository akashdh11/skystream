import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);
const _mib = 1 << 20;

/// How long the channel plays.
const _minutes = int.fromEnvironment('ENDURE_MINUTES', defaultValue: 20);

/// About what a TV with little memory gets from the app. The one second of
/// `BufferBudget.test` would make every hitch of the network a stall.
const _budget = BufferBudget(
  maxBytes: 48 * _mib,
  minBuffer: Duration(seconds: 15),
  maxBuffer: Duration(seconds: 50),
  startBuffer: Duration(milliseconds: 1500),
  afterRebuffer: Duration(seconds: 3),
  backBuffer: Duration(seconds: 10),
  diskCacheBytes: 0,
);

/// What wears out with time: memory, threads, decoders. No part of the suite,
/// for it takes half an hour. Like `timing.dart` it can be built before and run
/// when nobody works; its figures are in the `TIMING` lines of the log.
void main() {
  useDevice();

  testWidgets('fifty sources of all kinds, each after one that was overtaken', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    final held = <int>[];
    final took = <int>[];
    for (var round = 1; round <= 5; round++) {
      for (final (index, (path, type)) in _sources.indexed) {
        final (before, beforeType) = _sources[(index + 5) % _sources.length];
        unawaited(player.open(_source('over$round', before, beforeType)));
        await Future<void>.delayed(_second * 0.2);
        final watch = Stopwatch()..start();
        await player.open(_source('round$round', path, type), budget: _budget);
        await player.until('playing $path', (it) => it.clock.playing);
        took.add(watch.elapsedMilliseconds);
        await Future<void>.delayed(_second * 3);
        expect(player.engine.current.clock.now, greaterThan(_second));
      }
      await player.open(_source('gone', 'nothing.mp4', MediaType.progressive));
      await player.event<Failed>(where: (it) => !it.recoverable);
      await nothingRuns();
      final now = await memory();
      held.add(now.pss);
      debugPrint(
        'TIMING after ${round * _sources.length} opens: '
        '${now.pss ~/ _mib} MiB, of it Java ${now.javaHeap ~/ _mib}',
      );
    }
    took.sort();
    debugPrint(
      'TIMING opens: ${took[took.length ~/ 2]} ms in the middle, '
      '${took.last} at most',
    );
    // The first round loads libraries and decoders.
    expect(held.last, lessThan(held[1] * 1.2));
  }, timeout: const Timeout(Duration(minutes: 20)));

  testWidgets('a channel for $_minutes minutes, with a pause', (tester) async {
    await resetOrigin();
    await tellOrigin('live', {'kind': 'hls', 'secs': '${(_minutes + 5) * 60}'});
    final player = await Harness.start(tester);
    final playlist = mediaUri('endure', 'live/index.m3u8');
    await waitUntil(
      () async =>
          '#EXTINF'.allMatches(await fetchText(playlist) ?? '').length > 3,
      orSay: () => 'no live playlist',
      limit: _second * 90,
    );
    await player.open(
      RemoteSource(uri: playlist, mediaType: MediaType.hls, isLiveHint: true),
      budget: _budget,
    );
    await player.until('playing', (it) => it.clock.playing);
    final held = <int>[];
    var rendered = 0;
    for (var minute = 1; minute <= _minutes; minute++) {
      if (minute == _minutes ~/ 2) {
        // Longer than the 24 s that the channel keeps.
        await player.engine.pause();
        await Future<void>.delayed(_second * 60);
        await player.engine.play();
        await player.until('on again', (it) => it.clock.playing);
      }
      await Future<void>.delayed(_second * 60);
      final now = await memory();
      final stats = await player.engine.stats();
      held.add(now.pss);
      debugPrint(
        'TIMING minute $minute: ${now.pss ~/ _mib} MiB, '
        'of it Java ${now.javaHeap ~/ _mib}, '
        'pictures ${(stats.renderedFrames ?? 0) - rendered}, '
        'dropped so far ${stats.droppedFrames}, '
        'waits so far ${_waits(player)}, '
        '${player.engine.current.liveOffset?.inSeconds} s behind the edge',
      );
      rendered = stats.renderedFrames ?? 0;
      expect(player.said.whereType<Failed>(), isEmpty);
      await player.until('playing still', (it) => it.clock.playing);
    }
    await player.engine.stop();
    await nothingRuns();
    await resetOrigin();
    expect(held.last, lessThan(held[1] * 1.2));
    // One for the start and one for the way back from the pause.
    expect(_waits(player), lessThanOrEqualTo(2));
  }, timeout: const Timeout(Duration(minutes: _minutes + 10)));
}

const _sources = <(String, MediaType)>[
  ('prog.mp4', MediaType.progressive),
  ('hls/master.m3u8', MediaType.hls),
  ('accept/hevc_ac3.mkv', MediaType.progressive),
  ('dash/manifest.mpd', MediaType.dash),
  ('accept/tv_1080i.ts', MediaType.progressive),
  ('accept/ass_heavy.mkv', MediaType.progressive),
  ('accept/hls_aes/index.m3u8', MediaType.hls),
  ('accept/hevc_eac3.mkv', MediaType.progressive),
  ('accept/sound.m4a', MediaType.progressive),
  ('accept/pgs.mkv', MediaType.progressive),
];

RemoteSource _source(String tag, String path, MediaType type) =>
    RemoteSource(uri: mediaUri(tag, path), mediaType: type);

/// How often it has waited for data so far, the start included.
int _waits(Harness player) {
  var waits = 0;
  PlaybackState? last;
  for (final it in player.said.whereType<PlayerSnapshot>()) {
    if (it.state == PlaybackState.buffering && last != it.state) waits++;
    last = it.state;
  }
  return waits;
}
