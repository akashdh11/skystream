import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/endless.dart';
import 'support/harness.dart';
import 'support/live.dart';

const _second = Duration(seconds: 1);

/// About what the app allows a small TV box. With the few seconds of the other
/// tests the buffer is always full, and a channel is found out by how its data
/// comes.
const _budget = BufferBudget(
  maxBytes: 48 << 20,
  minBuffer: Duration(seconds: 60),
  maxBuffer: Duration(seconds: 180),
  startBuffer: Duration(milliseconds: 1500),
  afterRebuffer: Duration(seconds: 3),
  backBuffer: Duration(seconds: 10),
  diskCacheBytes: 0,
);

/// Nothing is called live before it has kept pace with the clock for a minute.
const _longEnough = 75;

/// "Live" is said of a stream that is known to have no end, and of nothing else:
/// not of a film whose length nobody knows, and not of a file that is no film.
void main() {
  useDevice();

  testWidgets('a file that is no film fails at once, and is never live', (
    tester,
  ) async {
    final endless = await Endless.open();
    final player = await Harness.start(tester);
    final waited = Stopwatch()..start();
    await _open(player, endless.pack);
    final failure = await player.event<Failed>();
    debugPrint(
      'ENDLESS the pack failed after ${waited.elapsedMilliseconds} ms',
    );
    expect(failure.kind, FailureKind.source);
    expect(failure.recoverable, isFalse);
    expect(endless.asked, ['pack']);
    _expectNeverLive(player);
    expect(
      _snapshots(player).map((it) => it.state),
      isNot(contains(PlaybackState.ready)),
    );
  });

  testWidgets('an MKV without a length is never live', (tester) async {
    final endless = await Endless.open();
    for (final hasRanges in [true, false]) {
      final player = await Harness.start(tester);
      await _open(player, endless.film(hasRanges: hasRanges));
      final first = await player.until('playing', (it) => it.clock.playing);
      expect(first.duration, Duration.zero, reason: 'with ranges: $hasRanges');
      await _playsOn(player, seconds: hasRanges ? 20 : _longEnough);
      expect(player.said.whereType<Failed>(), isEmpty);
      _expectNeverLive(player);
      await player.dispose();
    }
  });

  testWidgets('a transport stream without a size is never live, and ends with '
      'its length', (tester) async {
    final endless = await Endless.open();
    final player = await Harness.start(tester);
    await _open(player, endless.recording);
    // An emulator's decoder may give nothing at first, and then another one
    // begins anew.
    await player.until(
      '20 s in',
      (it) => it.clock.now >= _second * 20,
      limit: _second * 60,
    );
    final asked = endless.asked.length;
    await _untilOver(player, 'recording');
    expect(endless.asked, hasLength(asked), reason: 'its end is its own');
  });

  testWidgets('a film whose playlist has no last line begins at its beginning '
      'and ends', (tester) async {
    final endless = await Endless.open();
    final player = await Harness.start(tester);
    await _open(player, endless.listed, type: MediaType.hls);
    final first = await player.until('playing', (it) => it.clock.playing);
    expect(first.clock.anchor, lessThan(_second * 2));
    final known = await player.until(
      'of a known length',
      (it) => it.duration > Duration.zero,
    );
    debugPrint('ENDLESS its length is known at ${known.clock.now}');
    expect(known.isSeekable, isTrue);
    await _untilOver(player, 'listed');
  });

  testWidgets('one that is still being made is never live', (tester) async {
    final endless = await Endless.open();
    final player = await Harness.start(tester);
    await _open(player, endless.growing, type: MediaType.hls);
    await _playsOn(player, seconds: _longEnough);
    expect(player.said.whereType<Failed>(), isEmpty);
    _expectNeverLive(player);
  });

  testWidgets('one that is still being made goes back and forward in what is '
      'there', (tester) async {
    final endless = await Endless.open();
    final player = await Harness.start(tester);
    // More than there is of it by now.
    await player.open(
      RemoteSource(uri: endless.growing, mediaType: MediaType.hls),
      start: _second * 1800,
      budget: _budget,
    );
    final first = await player.until('playing', (it) => it.clock.playing);
    debugPrint(
      'ENDLESS plays at ${first.clock.anchor}, '
      '${first.seekableStart} to ${first.seekableEnd}',
    );
    expect(first.clock.anchor, greaterThan(_second * 30));
    expect(first.isSeekable, isTrue);
    expect(first.duration, Duration.zero);
    expect(first.seekableStart, Duration.zero);
    expect(first.seekableEnd, greaterThanOrEqualTo(_second * 53));
    await player.engine.seekTo(_second * 10);
    await player.until(
      'back',
      (it) =>
          it.clock.playing &&
          it.clock.now > _second * 11 &&
          it.clock.now < _second * 25,
    );
    final end = player.engine.current.seekableEnd!;
    await player.engine.seekTo(_second * 3600);
    final last = await player.until(
      'at the last part',
      (it) => it.clock.playing && it.clock.now > end,
    );
    expect(last.clock.now, lessThan(end + _second * 25));
    await _playsOn(player, seconds: 5);
    expect(player.said.whereType<Failed>(), isEmpty);
    expect(player.said.whereType<Ended>(), isEmpty);
    _expectNeverLive(player);
  });

  testWidgets('a channel that nobody has called one is found out', (
    tester,
  ) async {
    final endless = await Endless.open();
    for (final (what, uri, type) in [
      ('transport stream', endless.channel, MediaType.progressive),
      ('playlist', endless.young, MediaType.hls),
    ]) {
      final player = await Harness.start(tester);
      // Not by the clock of the first snapshot that plays: that one runs on.
      final sinceOpen = Stopwatch()..start();
      await player.open(
        RemoteSource(uri: uri, mediaType: type),
        budget: _budget,
      );
      await player.until('playing', (it) => it.clock.playing);
      // A minute, and ten segments of a playlist. A film that comes a little faster
      // than it is played looks like a channel until then.
      final live = await player.until(
        'live',
        (it) => it.isLive,
        limit: _second * 120,
      );
      final after = sinceOpen.elapsed;
      debugPrint('ENDLESS $what: live after $after');
      expect(after, greaterThan(_second * 50), reason: what);
      expect(live.liveOffset, isNotNull, reason: what);
      expect(live.isSeekable, type == MediaType.hls, reason: what);
      await _playsOn(player, seconds: 20);
      expect(player.engine.current.isLive, isTrue, reason: what);
      expect(player.said.whereType<Ended>(), isEmpty, reason: what);
      expectSteady(player, what);
      await player.dispose();
    }
  });
}

/// From its beginning, as the app opens a film that it knows. Nobody says that it
/// isn't live.
Future<void> _open(
  Harness player,
  Uri uri, {
  MediaType type = MediaType.progressive,
}) => player.open(
  RemoteSource(uri: uri, mediaType: type),
  start: Duration.zero,
  budget: _budget,
);

Iterable<PlayerSnapshot> _snapshots(Harness player) =>
    player.said.whereType<PlayerSnapshot>();

void _expectNeverLive(Harness player) =>
    expect(_snapshots(player).where((it) => it.isLive), isEmpty);

/// Waits until it has played for so many [seconds] more.
Future<void> _playsOn(Harness player, {required int seconds}) async {
  final start = await player.until('playing', (it) => it.clock.playing);
  final from = start.clock.now;
  await player.until(
    '$seconds s on',
    (it) => it.clock.playing && it.clock.now >= from + _second * seconds,
    limit: _second * (seconds * 2 + 20),
  );
}

/// It plays to its end, a minute from its beginning, once, and without a word of
/// a failure. The end has its length.
Future<void> _untilOver(Harness player, String what) async {
  await player.event<Ended>(limit: _second * 120);
  final end = player.engine.current;
  debugPrint('ENDLESS $what: over at ${end.clock.anchor} of ${end.duration}');
  expect(end.state, PlaybackState.ended);
  expect(end.duration, _closeTo(_second * 60));
  expect(end.clock.anchor, _closeTo(_second * 60));
  expect(player.said.whereType<Ended>(), hasLength(1));
  expect(player.said.whereType<Failed>(), isEmpty);
  _expectNeverLive(player);
}

Matcher _closeTo(Duration place) =>
    allOf(greaterThan(place - _second), lessThan(place + _second));
