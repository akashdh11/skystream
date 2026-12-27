/// The device's network changes while a source opens or its film stands still:
/// only a connection that went with the old network is given up, and then the
/// same source opens again.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';

import '../support/neutral_player_harness.dart';
import '../vlc_screen_harness.dart';

const _two = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mp4', source: 'A 1080p'),
  StreamResult(url: 'https://b.test/film.mp4', source: 'B 720p'),
];
const _a = 'open:https://a.test/film.mp4';

void main() {
  late FakePlayerEngine engine;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
  });
  tearDown(removeEngineMocks);

  Future<void> open(WidgetTester tester, List<StreamResult> sources) async {
    await pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: sources,
      overrides: [sourceCheckProvider.overrideWithValue(answeringCheck)],
    );
    await settle(tester);
    await sendConnectivity(tester, const ['wifi']);
  }

  /// [seconds] of a source that has yet to show its film: it loads a little
  /// more in each of them, or nothing at all when it [isSilent].
  Future<void> load(
    WidgetTester tester,
    int seconds, {
    bool isSilent = false,
  }) async {
    for (var s = 1; s <= seconds; s++) {
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: Duration.zero,
        buffered: isSilent ? Duration.zero : Duration(milliseconds: 100 * s),
      );
      await tester.pump(const Duration(seconds: 1));
    }
    engine.calls.clear();
  }

  /// What was opened since, and whether the engine was stopped for it.
  List<String> since() => [
    for (final call in told(engine))
      if (call == 'stop' || call.startsWith('open:')) call,
  ];

  testWidgets(
    'a slow start that loads is left alone',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _two);
      await load(tester, 12);
      await sendConnectivity(tester, const ['mobile']);
      await settle(tester);
      expect(since(), isEmpty);
    },
  );

  testWidgets(
    'so is one that has fallen silent while its network is still there',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _two);
      await load(tester, 12, isSilent: true);
      await sendConnectivity(tester, const ['wifi', 'vpn']);
      await settle(tester);
      expect(since(), isEmpty);
    },
  );

  for (final (what, sources) in [
    ('the only source', [_two.first]),
    ('a source with another behind it', _two),
  ]) {
    testWidgets(
      '$what whose start fell silent opens again on the new network',
      variant: texturePlatform,
      (tester) async {
        await open(tester, sources);
        await load(tester, 12, isSilent: true);
        await sendConnectivity(tester, const ['mobile']);
        await settle(tester);
        expect(since().where((call) => call != 'stop'), [startsWith(_a)]);
      },
    );
  }

  testWidgets(
    'a film that stands still goes on at its place on the new network',
    variant: texturePlatform,
    (tester) async {
      const at = Duration(minutes: 2);
      await open(tester, _two);
      await firstFrame(tester, engine);
      await report(tester, engine, position: at);
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: at,
      );
      for (var s = 0; s < 12; s++) {
        await tester.pump(const Duration(seconds: 1));
      }
      engine.calls.clear();
      await sendConnectivity(tester, const ['mobile']);
      await settle(tester);
      expect(since().where((call) => call != 'stop'), ['$_a@120000']);
    },
  );
}
