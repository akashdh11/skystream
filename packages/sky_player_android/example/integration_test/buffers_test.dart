import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_android/sky_player_android.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/origin.dart';

const _second = Duration(seconds: 1);
const _mib = 1 << 20;

/// How much the buffer may go over its budget (A12).
const _over = 16 * _mib;

/// That the engine keeps to its budget, and has enough ahead with it.
void main() {
  useDevice();

  testWidgets('A11: 30 s back ask for nothing', (tester) async {
    final player = await Harness.start(tester);
    final since = await resetOrigin();
    await player.open(_film('a11', 'prog.mp4'), budget: _budget(128 * _mib));
    await player.until('playing', (it) => it.clock.playing);
    final mayHold = await player.mayHold();
    if (mayHold < 64 * _mib) {
      return markTestSkipped(
        'An app gets so little memory here that the buffer may hold '
        '${mayHold ~/ _mib} MiB. A third of that is less than 30 s.',
      );
    }
    await player.until(
      '45 s in',
      (it) => it.clock.playing && it.clock.now >= _second * 45,
      limit: const Duration(seconds: 90),
    );
    final before = await requestsSince(since);
    final target = player.engine.current.clock.now - _second * 30;
    final from = player.engine.current.bufferedFrom;
    expect(from, isNotNull);
    expect(from! - target, lessThan(_second * 2));
    expect(target - from, lessThan(_second * 10));
    await player.engine.seekTo(target);
    final landed = await player.until('on again', (it) => it.clock.playing);
    expect(landed.clock.anchor, lessThan(target + _second * 2));
    await player.until('3 s on', (it) => it.clock.now >= target + _second * 3);
    final after = await requestsSince(since);
    expect([
      for (final it in after.skip(before.length)) '${it.path} ${it.range}',
    ], isEmpty);
  });

  testWidgets('A12: the buffer stays within its budget', (tester) async {
    final player = await Harness.start(tester);
    await player.open(
      _film('a12', 'accept/prog_20m.mp4'),
      budget: _budget(48 * _mib),
    );
    await player.until('playing', (it) => it.clock.playing);
    final budget = await player.mayHold();
    expect(budget, lessThanOrEqualTo(48 * _mib));
    final held = await _watch(player);
    debugPrint('A12: at most ${held.bytes ~/ _mib} MiB of ${budget ~/ _mib}');
    expect(held.bytes, lessThanOrEqualTo(budget + _over));
    expect(held.bytes, greaterThan(budget ~/ 2));
  });

  testWidgets('25 Mbit/s with 48 MiB never run short', (tester) async {
    if (!await isTv()) return markTestSkipped('This is about TV boxes.');
    final player = await Harness.start(tester);
    const budget = 48 * _mib;
    await player.open(_film('big', 'big4k.mp4'), budget: _budget(budget));
    // The first fill is over when it has been this far ahead.
    await player.until(
      '8 s ahead',
      (it) => it.clock.playing && it.buffered - it.clock.now >= _second * 8,
      limit: const Duration(seconds: 60),
    );
    final held = await _watch(player);
    debugPrint(
      'BIG: at least ${held.ahead.inMilliseconds} ms ahead in a minute, '
      'at most ${held.bytes ~/ _mib} MiB. The app: ${await memory()}',
    );
    expect(held.bytes, lessThanOrEqualTo(budget + _over));
    expect(held.ahead, greaterThan(_second * 5));
    expect(player.said.whereType<Failed>(), isEmpty);
  });

  testWidgets('the settings can empty the disk cache beside a film', (
    tester,
  ) async {
    final player = await Harness.start(tester);
    await player.open(
      _film('settings', 'prog.mp4'),
      budget: _budget(16 * _mib).copyWith(diskCacheBytes: 256 * _mib),
    );
    await player.until('5 s in', (it) => it.clock.now >= _second * 5);
    expect(await SkyPlayerAndroid.diskCacheBytes(), greaterThan(_mib));
    await SkyPlayerAndroid.clearDiskCache();
    expect(await SkyPlayerAndroid.diskCacheBytes(), lessThan(_mib));
    // It goes on, also where the picture came from the disk before.
    await player.engine.seekTo(_second * 2);
    await player.until(
      '3 s on',
      (it) => it.clock.playing && it.clock.now >= _second * 5,
    );
    expect(player.said.whereType<Failed>(), isEmpty);
  });
}

/// The most that is held and the least that lies ahead during a minute.
Future<({int bytes, Duration ahead})> _watch(Harness player) async {
  var bytes = 0;
  var ahead = const Duration(days: 1);
  final watched = Stopwatch()..start();
  while (watched.elapsed < const Duration(minutes: 1)) {
    final held = (await player.engine.stats()).bufferedBytes!;
    final now = player.engine.current;
    if (held > bytes) bytes = held;
    final left = now.buffered - now.clock.now;
    if (left < ahead) ahead = left;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  return (bytes: bytes, ahead: ahead);
}

/// What the app gives a player, but for its size.
BufferBudget _budget(int maxBytes) => BufferBudget(
  maxBytes: maxBytes,
  minBuffer: _second * 15,
  maxBuffer: _second * 180,
  startBuffer: _second * 1.5,
  afterRebuffer: _second * 3,
  backBuffer: _second * 30,
  diskCacheBytes: 0,
);

RemoteSource _film(String tag, String path) =>
    RemoteSource(uri: mediaUri(tag, path), mediaType: MediaType.progressive);
