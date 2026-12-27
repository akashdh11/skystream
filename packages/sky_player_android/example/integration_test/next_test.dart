import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_android/sky_player_android.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/host.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);

/// What a film needs of the link, `prog.mkv` as well as `prog.mp4`.
const _kbps = 4460;

/// The next episode, got ready beside the film that plays.
void main() {
  useDevice();

  for (final (name, path, type, isHad) in [
    ('a file', 'prog.mp4', MediaType.progressive, _isInTheFirstPart),
    ('a playlist', 'hls/master.m3u8', MediaType.hls, _isASegmentOf),
  ]) {
    testWidgets('$name is got ready, and the film beside it never waits', (
      tester,
    ) async {
      if (await isTv()) return markTestSkipped('A TV has no disk cache.');
      await SkyPlayerAndroid.clearDiskCache();
      final readied = await _readied();
      final player = await Harness.start(tester);
      final since = await resetOrigin();
      await player.open(
        _source('beside', 'prog.mkv', MediaType.progressive),
        budget: _budget,
      );
      await player.until('playing', (it) => it.clock.playing);

      // Hardly enough for the film alone.
      await _link(1.3);
      final from = player.said.length;
      final next = _source('next', path, type);
      await player.engine.preload(next, budget: _budget);
      Future<Iterable<OriginRequest>> asked() async => [
        for (final it in await requestsSince(since))
          if (!it.path.endsWith('prog.mkv')) it,
      ];
      await waitUntil(
        () async => (await asked()).isNotEmpty,
        orSay: () => 'nothing was asked of the next film',
        limit: _second * 90,
      );
      final at = player.engine.current.clock.now;
      await player.until(
        '30 s on',
        (it) => it.clock.now > at + _second * 30,
        limit: _second * 60,
      );
      await _link(2);
      await waitUntil(
        () async => await _readied() > readied,
        orSay: () => 'the next film never got ready',
        limit: _second * 90,
      );
      expect(
        player.said.skip(from).whereType<PlayerSnapshot>().where(_isWaiting),
        isEmpty,
      );

      // From here on each answer takes its time, as from abroad.
      await tellOrigin('host', {'ttfb': '300'});
      final had = [...await asked()];
      final ready = await _timeToOpen(player, next);
      await player.until('8 s in', (it) => it.clock.now > _second * 8);
      final again = [
        for (final it in (await asked()).skip(had.length))
          if (isHad(it, had)) '${it.path} ${it.range}',
      ];
      final cold = await _timeToOpen(player, _source('cold', path, type));
      debugPrint(
        'TIMING $name: plays after ${ready.inMilliseconds} ms, and after '
        '${cold.inMilliseconds} ms where nobody got it ready',
      );
      expect(again, isEmpty);
      expect(ready, lessThan(cold));
      expect(player.said.whereType<Failed>(), isEmpty);
    });
  }
}

/// How often the engine has said so far that a next film is ready.
Future<int> _readied() async =>
    'The next film is ready'.allMatches(await ownLog()).length;

/// Whether it stands because the link is too slow. On a busy computer the
/// emulator's decoder falls behind too, with seconds of the film at hand.
bool _isWaiting(PlayerSnapshot it) =>
    it.state == PlaybackState.buffering && it.buffered - it.clock.now < _second;

/// Has the link carry so many times what the film needs.
Future<void> _link(double times) =>
    tellOrigin('rate', {'kbps': '${_kbps * times ~/ 1}'});

Future<Duration> _timeToOpen(Harness player, PlaybackSource source) async {
  final passed = Stopwatch()..start();
  await player.open(source, budget: _budget);
  await player.until('playing', (it) => it.clock.playing);
  return passed.elapsed;
}

/// Whether it asks for something of the first 20 s. Of these a file has 11 MB.
bool _isInTheFirstPart(OriginRequest request, List<OriginRequest> had) {
  final from = RegExp(r'^bytes=(\d+)-').firstMatch(request.range)?[1];
  return int.parse(from ?? '0') < 11_000_000;
}

/// Whether it asks for a segment that was [had]. The playlists are asked for
/// anew each time, and a link that has become faster gives a better picture.
bool _isASegmentOf(OriginRequest request, List<OriginRequest> had) =>
    request.path.endsWith('.ts') && had.any((it) => it.path == request.path);

final _budget = BufferBudget(
  maxBytes: 48 << 20,
  minBuffer: _second * 5,
  // Soon full, or the next film would wait for a minute.
  maxBuffer: _second * 8,
  startBuffer: _second * 1.5,
  afterRebuffer: _second * 3,
  backBuffer: _second * 10,
  diskCacheBytes: 256 << 20,
);

RemoteSource _source(String tag, String path, MediaType type) =>
    RemoteSource(uri: mediaUri(tag, path), mediaType: type);
