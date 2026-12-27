// The tools of the other tests: do they notice what they are there for?
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/harness_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';

import 'support/harness.dart';
import 'support/memory.dart';

Future<int> _get(Uri uri, [Map<String, String> headers = const {}]) async {
  final client = HttpClient()..userAgent = 'harness';
  try {
    final request = await client.getUrl(uri);
    headers.forEach(request.headers.set);
    final response = await request.close();
    await response.drain<void>();
    return response.statusCode;
  } finally {
    client.close(force: true);
  }
}

/// In MB. In an app for Intel, malloc still counts a dozen of the blocks of 1 MB
/// that it was given back.
final _blur = Abi.current() == Abi.macosX64 ? 15 : 5;

void main() {
  startDeviceTests();

  testWidgets('the origin does what it is told, and says what was asked', (
    tester,
  ) async {
    final before = await Origin.start('before');
    await _get(before.media('subs_eng.srt'));

    final origin = await Origin.start('harness');
    final file = origin.media('subs_eng.srt');
    expect(file.path, '/r/harness/subs_eng.srt');
    await origin.tell('require', {'header': 'X-Name', 'value': 'me'});
    expect(await _get(file), 403);
    final cookie = {'X-Name': 'me', 'Cookie': 'a=1; b=2'};
    expect(await _get(file, {...cookie, 'Range': 'bytes=0-9'}), 206);
    expect(await origin.requests(), [
      isA<OriginRequest>()
          .having((it) => it.status, 'status', 403)
          .having((it) => it.why, 'why', 'require:X-Name'),
      isA<OriginRequest>()
          .having((it) => it.method, 'method', 'GET')
          .having((it) => it.path, 'path', '/subs_eng.srt')
          .having((it) => it.status, 'status', 206)
          .having((it) => it.range, 'range', 'bytes=0-9')
          .having((it) => it.userAgent, 'user agent', 'harness')
          .having((it) => it.cookieNames, 'cookies', ['a', 'b']),
    ]);

    // The next test begins without it.
    expect(
      await _get((await Origin.start('after')).media('subs_eng.srt')),
      200,
    );
    for (final slip in [
      () => origin.tell('no-such-control'),
      () => origin.tell('rate'),
      () => origin.tell('drop', {'seconds': 6}),
      () => origin.tell('host', {'ttbf': 60}),
    ]) {
      await expectLater(slip(), throwsA(isA<TestFailure>()));
    }
  });

  testWidgets('a seek has landed when it plays near its target', (
    tester,
  ) async {
    final engine = FakePlayerEngine();
    final rig = Rig(engine);
    await rig.open(TorrentSource(Uri.http('media.test', 'a.mkv')));
    await rig.until('it opens', () => rig.now.state == PlaybackState.opening);
    engine.becomeReady(duration: const Duration(hours: 1));

    var hasLanded = false;
    const target = Duration(minutes: 5);
    final landing = rig.seekAndLand(target).then((_) => hasLanded = true);
    // It shows the target, but doesn't play there yet.
    await rig.until('it seeks', () => rig.now.state == PlaybackState.buffering);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(rig.now.clock.now, target);
    expect(hasLanded, isFalse);
    engine.becomeReady();
    await landing;
  });

  testWidgets('a wait ends at its limit, and says how the engine stands', (
    tester,
  ) async {
    final rig = Rig(FakePlayerEngine());
    await expectLater(
      rig.until('it plays', () => false, limit: const Duration(seconds: 1)),
      throwsA(
        isA<TestFailure>().having(
          (it) => it.message,
          'message',
          allOf(contains('until it plays'), contains('idle at')),
        ),
      ),
    );
  });

  testWidgets('the memory that is held is read without what malloc keeps', (
    tester,
  ) async {
    const all = 200 << 20;
    var before = await Memory.now();
    for (final (size, mapped) in [
      (all, false),
      (all ~/ 200, false),
      (all ~/ 6400, false),
      (all, true),
    ]) {
      final taken = <int>[], left = <int>[];
      // The app takes and gives back memory of its own now and then.
      for (var i = 0; i < 3; i++) {
        final blocks = [
          for (var i = 0; i < all ~/ size; i++) take(size, mapped: mapped),
        ];
        final between = await Memory.now();
        for (final block in blocks) {
          giveBack(block, size, mapped: mapped);
        }
        final after = await Memory.now();
        debugPrint(
          'READING $size $mapped: $before, $between, $after, beside pictures '
          '${before.beside}, ${between.beside}, ${after.beside}',
        );
        taken.add(between.beside - before.beside);
        left.add(after.beside - before.beside);
        before = after;
      }
      expect(middle(taken), closeTo(200, _blur));
      expect(middle(left), closeTo(0, _blur));
    }
  }, timeout: const Timeout(Duration(minutes: 1)));
}
