import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/live.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);

/// With the second that tests have elsewhere, a ladder never goes up: Media3 wants
/// ten seconds ahead for that.
const _weakTv = BufferBudget(
  maxBytes: 48 << 20,
  minBuffer: Duration(seconds: 15),
  maxBuffer: Duration(seconds: 50),
  startBuffer: Duration(milliseconds: 1500),
  afterRebuffer: Duration(seconds: 3),
  backBuffer: Duration(seconds: 10),
  diskCacheBytes: 0,
);

const _cookie = {'Cookie': 'qoe=1', 'Referer': 'http://films.example/watch'};

/// Live streams, automatic quality, and the headers and cookies of streams that
/// come in parts.
void main() {
  useDevice();

  testWidgets('a live ladder goes down within two segments on a link that '
      'became too slow, and never fails', (tester) async {
    final uri = await startFeed('hls-ladder', 'throttle');
    final quick = await tellOrigin('rate', {'kbps': '30000'});
    final player = await Harness.start(tester);
    await player.open(
      RemoteSource(uri: uri, mediaType: MediaType.hls),
      budget: _weakTv,
    );
    final start = await player.until('playing', (it) => it.clock.playing);
    await player.until(
      '20 s in',
      (it) => it.clock.now > start.clock.anchor + _second * 20,
      limit: _second * 60,
    );
    _logSize(player, 'before the link got slow');
    final from = player.said.length;
    final slow = await tellOrigin('rate', {'kbps': '2000'});
    final since = slow['epochMs']! as int;
    await Future<void>.delayed(_second * 60);

    Future<List<int>> heights(int sinceMs) async => [
      for (final it in await requestsSince(sinceMs))
        if (RegExp(r'/live/(\d+)/seg').firstMatch(it.path) case final found?)
          int.parse(found[1]!),
    ];
    // In this order: one that is asked for between the two is no one of before.
    final all = await heights(quick['epochMs']! as int);
    final asked = await heights(since);
    // What was asked last on the quick link. It may be under way still, and then
    // the first one after it goes down already.
    final high = all[all.length - asked.length - 1];
    final waited = _waits(player, from);
    debugPrint(
      'LADDER asked for $asked after the link got slow, and for $high before; '
      'waited $waited',
    );
    _logSize(player, 'a minute after that');
    await takeShot('live_ladder_down');
    expect(player.said.whereType<Failed>(), isEmpty);
    // The first may have been under way, on a link that was still quick.
    expect(asked.skip(2), isNotEmpty);
    expect(asked.skip(2), everyElement(lessThan(high)));
    expect(player.engine.current.clock.playing, isTrue);
    expectSteady(player, 'live ladder', from: from);
  });

  testWidgets(
    'A03: a ladder on demand goes down when the origin gets slow, and '
    'up again',
    (tester) async {
      addTearDown(resetOrigin);
      final since = await resetOrigin();
      final player = await Harness.start(tester);
      await player.open(
        _onDemand('a03', 'hls/master.m3u8', MediaType.hls),
        budget: _weakTv,
      );
      await player.until('5 s in', (it) => it.clock.now > _second * 5);
      final best = (await _loaded(since)).reduce(max);
      expect(best, greaterThan(480));

      var from = await tellOrigin('rate', {'kbps': '2000'});
      await waitUntil(
        () async => (await _loaded(from['epochMs']! as int)).contains(480),
        orSay: () => 'it never went down',
        limit: _second * 120,
      );
      from = await tellOrigin('rate', {'kbps': '0'});
      await waitUntil(
        () async =>
            (await _loaded(from['epochMs']! as int)).any((it) => it > 480),
        orSay: () => 'it never went up again',
        limit: _second * 120,
      );
      expect(player.said.whereType<Failed>(), isEmpty);
    },
  );

  testWidgets('the size that is told follows an automatic change of quality', (
    tester,
  ) async {
    addTearDown(resetOrigin);
    await resetOrigin();
    // Too slow for anything but the lowest.
    await tellOrigin('rate', {'kbps': '2200'});
    final player = await Harness.start(tester);
    await player.open(
      _onDemand('size', 'hls/master.m3u8', MediaType.hls),
      budget: _weakTv,
    );
    await player.until(
      'playing the lowest',
      (it) => it.clock.playing && _given(player) == 480,
      limit: _second * 90,
    );
    await player.until('its size', (it) => it.videoHeight == 480);
    await Future<void>.delayed(_second * 3);
    _logSize(player, 'at first');
    await takeShot('size_low');

    await tellOrigin('rate', {'kbps': '0'});
    await player.until(
      'playing a better one',
      (it) => it.clock.playing && (_given(player) ?? 0) > 480,
      limit: _second * 120,
    );
    // What the decoder was given has yet to be shown.
    await Future<void>.delayed(_second * 5);
    _logSize(player, 'after it went up by itself');
    await takeShot('size_high');
    final stats = await player.engine.stats();
    debugPrint('SIZE ${stats.videoDecoder} was given ${_given(player)} lines');
    expect(player.engine.current.videoHeight, _given(player));
    expect(
      player.said.whereType<VideoSizeChanged>().last.height,
      _given(player),
    );
  });

  testWidgets('A04: live HLS keeps its headers and refreshes its playlist from '
      'the origin', (tester) async {
    final uri = await startFeed('hls', 'a04');
    for (final MapEntry(:key, :value) in _cookie.entries) {
      await tellOrigin('require', {
        'header': key,
        'value': value,
        'exact': '1',
      });
    }
    final since = (await tellOrigin('rate', {'kbps': '0'}))['epochMs']! as int;
    final player = await Harness.start(tester);
    await player.open(
      RemoteSource(uri: uri, mediaType: MediaType.hls, headers: _cookie),
      budget: _weakTv,
    );
    final start = await player.until('playing', (it) => it.clock.playing);
    final from = player.said.length;
    // Five times as long as a segment.
    await player.until(
      '20 s on',
      (it) => it.clock.now > start.clock.anchor + _second * 20,
      limit: _second * 60,
    );
    expect(_waits(player, from), isEmpty);
    expectSteady(player, 'live HLS', from: from);
    final asked = await requestsSince(since);
    expect(asked.where((it) => it.why != null).map((it) => it.path), isEmpty);
    expect(
      asked.where((it) => it.path.endsWith('.m3u8')).length,
      greaterThanOrEqualTo(4),
    );
    expect(player.said.whereType<Failed>(), isEmpty);
  });

  testWidgets('A05: AES-128, and the key is asked for with the headers', (
    tester,
  ) async {
    addTearDown(resetOrigin);
    await resetOrigin();
    for (final MapEntry(:key, :value) in _cookie.entries) {
      await tellOrigin('require', {
        'header': key,
        'value': value,
        'exact': '1',
      });
    }
    final since = (await tellOrigin('rate', {'kbps': '0'}))['epochMs']! as int;
    final player = await Harness.start(tester);
    await player.open(
      _onDemand('a05', 'hls_aes/index.m3u8', MediaType.hls, accept: true),
      budget: _weakTv,
    );
    await player.until('5 s in', (it) => it.clock.now > _second * 5);
    final asked = await requestsSince(since);
    expect(asked.where((it) => it.why != null).map((it) => it.path), isEmpty);
    expect(asked.where((it) => it.path.endsWith('key.bin')), isNotEmpty);
  });

  testWidgets('A07: live DASH plays for a minute', (tester) async {
    final uri = await startFeed('dash-ladder', 'a07');
    final player = await Harness.start(tester);
    await player.open(
      RemoteSource(uri: uri, mediaType: MediaType.dash),
      budget: _weakTv,
    );
    final start = await player.until(
      'playing',
      (it) => it.clock.playing,
      limit: _second * 60,
    );
    expect(start.isLive, isTrue);
    final from = player.said.length;
    await player.until(
      'a minute on',
      (it) => it.clock.now > start.clock.anchor + _second * 60,
      limit: _second * 100,
    );
    debugPrint('DASH waited ${_waits(player, from)}');
    expect(_waits(player, from), isEmpty);
    expectSteady(player, 'live DASH', from: from);
    expect(player.said.whereType<Failed>(), isEmpty);
  });

  for (final (path, type) in [
    ('hls/master.m3u8', MediaType.hls),
    ('dash/manifest.mpd', MediaType.dash),
  ]) {
    testWidgets(
      '$path: the cookie that it sets comes back with every segment',
      (tester) async {
        addTearDown(resetOrigin);
        await resetOrigin();
        final set = await tellOrigin('cookie', {'name': 'pass', 'value': '7'});
        final player = await Harness.start(tester);
        await player.open(_onDemand('cookie', path, type), budget: _weakTv);
        await player.until('5 s in', (it) => it.clock.now > _second * 5);
        final segments = [
          for (final it in await requestsSince(set['epochMs']! as int))
            if (RegExp(r'\.(ts|m4s|mp4|vtt)$').hasMatch(it.path)) it,
        ];
        expect(segments, isNotEmpty);
        expect(
          segments.map((it) => it.cookies),
          everyElement(contains('pass')),
        );
        expect(segments.map((it) => it.why), everyElement(isNull));
      },
    );
  }

  // This and the next need the way back from an error: Task 9b, `Recovering`.
  for (final hasLength in [true, false]) {
    testWidgets('a playlist that is declared as a file plays, '
        '${hasLength ? 'with' : 'without'} a length', (tester) async {
      addTearDown(resetOrigin);
      await resetOrigin();
      if (!hasLength) await tellOrigin('host', {'chunked': '1'});
      final player = await Harness.start(tester);
      await player.open(
        _onDemand('php$hasLength', 'hls/master.php', MediaType.progressive),
        budget: _weakTv,
      );
      await player.until('5 s in', (it) => it.clock.now > _second * 5);
      expect(player.said.whereType<Failed>(), isEmpty);
    });
  }

  testWidgets(
    'a live stream that is paused for longer than its window goes on at the '
    'live edge',
    (tester) async {
      final uri = await startFeed('hls', 'paused');
      final player = await Harness.start(tester);
      // With the small buffer of the other tests: what it has it plays first, and a
      // bigger one is never overtaken by a window of 24 seconds.
      await player.open(RemoteSource(uri: uri, mediaType: MediaType.hls));
      await player.until('playing', (it) => it.clock.playing);
      await player.engine.pause();
      final paused = await player.until(
        'its window has gone past all that it has',
        // It has no window until it has dropped its first segments.
        (it) => (it.seekableStart ?? Duration.zero) > it.buffered,
        limit: _second * 120,
      );
      await player.engine.play();
      final again = await player.until(
        'playing at the live edge',
        (it) => it.clock.playing && it.atLiveEdge,
      );
      expect(again.clock.now, greaterThan(paused.seekableStart!));
      expect(
        player.said.whereType<Failed>().where((it) => !it.recoverable),
        isEmpty,
      );
    },
  );
}

RemoteSource _onDemand(
  String tag,
  String path,
  MediaType type, {
  bool accept = false,
}) => RemoteSource(
  uri: mediaUri(tag, accept ? 'accept/$path' : path),
  mediaType: type,
  headers: accept ? _cookie : const {},
);

/// The lines of the pictures that were loaded since [epochMs], in order.
Future<List<int>> _loaded(int epochMs) async => [
  for (final it in await requestsSince(epochMs))
    if (RegExp(r'/v(\d+)/seg').firstMatch(it.path) case final found?)
      int.parse(found[1]!),
];

/// The lines of what the picture's decoder is given.
int? _given(Harness player) => player.said
    .whereType<TracksChanged>()
    .lastOrNull
    ?.tracks
    .where((it) => it.ref.type == TrackType.video && it.selected)
    .firstOrNull
    ?.height;

void _logSize(Harness player, String when) {
  final now = player.engine.current;
  debugPrint(
    'SIZE $when: told ${now.videoWidth} x ${now.videoHeight}, '
    'the decoder is given ${_given(player)} lines',
  );
}

/// How often and how long it stood still for data since [from].
List<Duration> _waits(Harness player, int from) {
  final waits = <Duration>[];
  int? since;
  for (final it in player.said.skip(from).whereType<PlayerSnapshot>()) {
    if (it.state == PlaybackState.buffering) {
      since ??= it.clock.anchorMicros;
    } else if (since != null) {
      waits.add(Duration(microseconds: it.clock.anchorMicros - since));
      since = null;
    }
  }
  return waits;
}
