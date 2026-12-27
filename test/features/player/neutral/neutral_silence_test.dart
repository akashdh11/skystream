/// A film that stands on a connection that has died without a word, which no
/// engine says anything of: its server is asked, and where it is there, the film
/// is loaded anew at its place.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/domain/source_check.dart';

import '../support/neutral_player_harness.dart';
import '../vlc_screen_harness.dart';

const _at = Duration(minutes: 2);

void main() {
  late FakePlayerEngine engine;

  /// What the server says to the checks, and how many there were.
  late CheckResult answer;
  late int checks;

  /// What happens while the server is asked.
  late void Function() meanwhile;

  setUp(() async {
    installEngineMocks();
    engine = FakePlayerEngine();
    answer = await answeringCheck(_film.first);
    checks = 0;
    meanwhile = () {};
  });
  tearDown(removeEngineMocks);

  /// The film plays at [_at], and stands there from then on, with [line] bytes a
  /// second coming in.
  Future<void> stand(WidgetTester tester, {String? line = '0'}) async {
    await pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: _film,
      overrides: [
        sourceCheckProvider.overrideWithValue((_) async {
          checks++;
          meanwhile();
          return answer;
        }),
      ],
    );
    await settle(tester);
    await firstFrame(tester, engine);
    engine.statsNow = PlaybackStats(
      extra: {'networkBytesPerSecond': ?line, 'filmBitsPerSecond': '8000000'},
    );
    await report(tester, engine, position: _at);
    await report(tester, engine, state: PlaybackState.buffering, position: _at);
    engine.calls.clear();
    checks = 0;
  }

  /// How many seconds go by until it opens anew, [most] at most.
  Future<int> opensAfter(WidgetTester tester, {int most = 24}) async {
    for (var s = 0; s < most; s++) {
      if (opens(engine).isNotEmpty) return s;
      await passSecond(tester);
    }
    return most;
  }

  testWidgets(
    'it is loaded anew once the engine has had its own time for that',
    variant: texturePlatform,
    (tester) async {
      await stand(tester);
      expect(await opensAfter(tester), inInclusiveRange(16, 22));
      expect(opens(engine), ['open:https://a.test/film.m3u8@120000']);
    },
  );

  for (final (what, line, change) in <(String, String?, void Function())>[
    ('something still comes', '40000', () {}),
    ('the engine cannot tell', null, () {}),
    ('its server is silent too', '0', () => answer = noAnswer),
  ]) {
    testWidgets(
      'it is left to the engine as before where $what',
      variant: texturePlatform,
      (tester) async {
        change();
        await stand(tester, line: line);
        expect(await opensAfter(tester), 24);
        expect(checks, line == '0' ? 1 : 0);
      },
    );
  }

  testWidgets(
    'an engine that says that it is at it is not disturbed',
    variant: texturePlatform,
    (tester) async {
      await stand(tester);
      engine.fail(FailureKind.network, recoverable: true);
      expect(await opensAfter(tester), 24);
      expect(checks, 0);
    },
  );

  for (final (what, change) in <(String, void Function(FakePlayerEngine))>[
    (
      'the film begins to come',
      (engine) => engine.statsNow = const PlaybackStats(
        extra: {'networkBytesPerSecond': '40000'},
      ),
    ),
    (
      'the viewer pauses it',
      (engine) => engine.emit(
        PlayerSnapshot(
          state: PlaybackState.buffering,
          paused: true,
          clock: PlaybackClock(
            anchor: _at,
            anchorMicros: skyMonotonicMicros(),
            playing: false,
          ),
          duration: filmLength,
          volume: engine.current.volume,
          isSeekable: true,
        ),
      ),
    ),
  ]) {
    testWidgets(
      'it goes on as it is where $what while the server is asked',
      variant: texturePlatform,
      (tester) async {
        meanwhile = () => change(engine);
        await stand(tester);
        expect(await opensAfter(tester), 24);
        expect(checks, 1);
      },
    );
  }

  testWidgets(
    'a few bytes of a new try do not use up the look',
    variant: texturePlatform,
    (tester) async {
      await stand(tester, line: '900');
      expect(await opensAfter(tester, most: 20), 20);
      expect(checks, 0);
      engine.statsNow = const PlaybackStats(
        extra: {'networkBytesPerSecond': '0'},
      );
      expect(await opensAfter(tester, most: 4), lessThan(4));
      // Recovery asks by itself too before it loads anew.
      expect(checks, 2);
    },
  );
}

const _film = [
  StreamResult(url: 'https://a.test/film.m3u8', source: 'A 1080p'),
];
