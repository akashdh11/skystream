import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);

/// The keyframes of the MP4, the MKV and the 4K film are so far apart.
const _keyframes = 10;

/// How long it takes from a jump, or a start in the middle, until the film
/// plays, and what its decoder had to do for it. Like `timing.dart` it is no
/// part of the suite, and no figure fails a run. It is for a real phone that is
/// cool and has nothing else to do, and for release apps: build one without a
/// change and one with it, and give both to `tool/accept.sh --apk`.
void main() {
  useDevice();

  testWidgets('jumps inside and outside of what is loaded', (tester) async {
    final player = await Harness.start(tester);
    await _open(player, 'prog.mp4');
    await _loaded(player);
    for (final (what, places) in [
      ('inside', [31, 55, 79, 91, 115, 139]),
      ('outside', [301, 205, 509, 101, 305, 209]),
    ]) {
      for (final place in places) {
        await _jump(player, what, place);
        await Future<void>.delayed(_second);
      }
    }
    await player.dispose();
  });

  testWidgets('back over what has just played', _back);
  testWidgets('starts in the middle', (tester) async {
    await _start(tester, 'prog.mp4', 185);
    // Neither names its rate. Media3 finds it out from the first pictures.
    await _start(tester, 'prog.mkv', 185);
    await _start(tester, 'hls/master.m3u8', 185);
    await _start(tester, 'accept/hevc_ac3.mkv', 63);
    await _start(tester, 'big4k.mp4', 125);
  });
  testWidgets('two jumps, one after the other', _twoQuick);
  testWidgets('one press of a key for ten seconds, and two', _presses);
  testWidgets('seventeen jumps in a row', _storm);
}

/// Back over what has just played.
Future<void> _back(WidgetTester tester) async {
  final player = await Harness.start(tester);
  await _open(player, 'prog.mp4', start: _second * 180);
  await player.until(
    '27 s on',
    (it) => it.clock.playing && it.clock.now >= _second * 207,
    limit: _second * 60,
  );
  final at = player.engine.current.clock.now.inSeconds;
  await _jump(player, '25 s back', at - 25);
  await player.dispose();
}

/// Starts [path] at [place], in seconds, three times.
Future<void> _start(WidgetTester tester, String path, int place) async {
  for (var time = 0; time < 3; time++) {
    final player = await Harness.start(tester);
    final watch = Stopwatch()..start();
    await _open(player, path, start: _second * place);
    await player.until('playing', (it) => it.clock.playing);
    final took = watch.elapsedMilliseconds;
    await Future<void>.delayed(_second);
    _tell('$path, start at $place s', took, await _decoder(player));
    await player.dispose();
  }
}

/// Two jumps as the app makes them: the second waits until the first is there.
/// The first is exact, as it is today, or to a keyframe.
Future<void> _twoQuick(WidgetTester tester) async {
  final player = await Harness.start(tester);
  await _open(player, 'prog.mp4');
  await _loaded(player);
  for (final (mode, from) in [
    (SeekMode.exact, 30),
    (SeekMode.keyframe, 60),
    (SeekMode.exact, 80),
    (SeekMode.keyframe, 110),
  ]) {
    final watch = Stopwatch()..start();
    await player.engine.seekTo(_second * (from + 8), mode: mode);
    await player.until('there', (it) => it.state == PlaybackState.ready);
    final first = watch.elapsedMilliseconds;
    await player.engine.seekTo(_second * (from + 18));
    await player.until('playing', (it) => it.clock.playing);
    final all = watch.elapsedMilliseconds;
    _tell(
      'two to ${from + 18} s, ${mode.name} first',
      all,
      'the first in $first ms',
    );
    await Future<void>.delayed(_second);
  }
  await player.dispose();
}

/// What an app may send for one press of +10 s and for two that come 200 ms
/// apart: after how many milliseconds, to how many seconds on, and how.
const _ways = {
  'one press: exact': [(0, 10, SeekMode.exact)],
  'one press: keyframe, exact': [
    (0, 10, SeekMode.keyframe),
    (300, 10, SeekMode.exact),
  ],
  'two presses: exact, exact': [
    (0, 10, SeekMode.exact),
    (200, 20, SeekMode.exact),
  ],
  'two presses: exact, keyframe, exact': [
    (0, 10, SeekMode.exact),
    (200, 20, SeekMode.keyframe),
    (500, 20, SeekMode.exact),
  ],
  'two presses: keyframe, keyframe, exact': [
    (0, 10, SeekMode.keyframe),
    (200, 20, SeekMode.keyframe),
    (500, 20, SeekMode.exact),
  ],
};

/// The [_ways], each from two places 5 s behind a keyframe and two 9 s behind.
Future<void> _presses(WidgetTester tester) async {
  final player = await Harness.start(tester);
  await _open(player, 'prog.mp4');
  await _loaded(player);
  for (final MapEntry(key: what, value: steps) in _ways.entries) {
    for (final from in [35, 65, 39, 69]) {
      await player.engine.seekTo(_second * from);
      await player.until('playing', (it) => it.clock.playing);
      await Future<void>.delayed(_second ~/ 2);
      final watch = Stopwatch()..start();
      Future<int>? first;
      for (final (atMs, on, mode) in steps) {
        final wait = atMs - watch.elapsedMilliseconds;
        await Future<void>.delayed(Duration(milliseconds: wait < 0 ? 0 : wait));
        await player.engine.seekTo(_second * (from + on), mode: mode);
        first ??= player
            .until('a picture', (it) => it.state == PlaybackState.ready)
            .then((_) => watch.elapsedMilliseconds);
      }
      await player.until('playing', (it) => it.clock.playing);
      final plays = watch.elapsedMilliseconds;
      final behind = from % _keyframes;
      _tell(
        '$what, $behind s behind a keyframe',
        plays,
        'a picture after ${await first} ms',
      );
      await Future<void>.delayed(_second);
    }
  }
  await player.dispose();
}

/// Seventeen jumps, one right after the other. The app makes none like that.
Future<void> _storm(WidgetTester tester) async {
  final player = await Harness.start(tester);
  await _open(player, 'prog.mp4');
  await _loaded(player);
  final watch = Stopwatch()..start();
  for (var time = 1; time <= 17; time++) {
    await player.engine.seekTo(_second * (time * 8));
    await Future<void>.delayed(const Duration(milliseconds: 150));
  }
  final sent = watch.elapsedMilliseconds;
  await player.until('playing', (it) => it.clock.playing);
  final all = watch.elapsedMilliseconds;
  _tell('17 jumps, after the last', all - sent, '$all ms in all');
  await player.dispose();
}

Future<void> _open(Harness player, String path, {Duration? start}) {
  final uri = mediaUri('jumps', path);
  return player.open(
    RemoteSource(
      uri: uri,
      mediaType: inferMediaType(uri: uri),
    ),
    start: start,
    // As in the app, but for the disk: that would answer the second run.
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
}

Future<void> _loaded(Harness player) =>
    player.until('loaded', (it) => it.buffered >= _second * 145);

Future<String> _decoder(Harness player) async =>
    '${(await player.engine.stats()).videoDecoder}';

/// Jumps to [place], in seconds, and tells how that went.
Future<void> _jump(Harness player, String name, int place) async {
  final target = _second * place;
  final loaded = player.engine.current.buffered;
  final from = await pictures();
  final watch = Stopwatch()..start();
  await player.engine.seekTo(target);
  await player.until('there', (it) => it.state == PlaybackState.ready);
  final there = watch.elapsedMilliseconds;
  await player.until('playing', (it) => it.clock.playing);
  final plays = watch.elapsedMilliseconds;
  final to = await pictures();
  expect((player.engine.current.clock.now - target).abs(), lessThan(_second));
  _tell(
    '$name, to $place s (${place % _keyframes} s on)',
    plays,
    'there $there ms; ${to.taken - from.taken} decoded, '
        '${to.leftOut - from.leftOut} left out, ${to.unseen - from.unseen} came '
        'unseen, ${to.shown - from.shown} shown; ${loaded.inSeconds} s loaded; '
        '${await _decoder(player)}',
  );
}

void _tell(String what, int took, String more) =>
    debugPrint('TIMING $what: $took ms; $more');
