/// A jump in a film without an index: the engine reads all that lies before the
/// place, and nothing of it is loaded. Its source is not taken for a dead one
/// while it brings the film, and is as soon as it doesn't.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _place = Duration(minutes: 30);

void main() {
  late FakePlayerEngine engine;

  /// What the engine says of the line at each look, by how often it was asked.
  late int? Function(int look) line;
  late String? rests;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    rests = null;
    var looks = 0;
    engine.onStats = () async {
      final bytes = line(looks++);
      engine.statsNow = PlaybackStats(
        extra: {
          'networkBytesPerSecond': ?bytes?.toString(),
          'networkRests': ?rests,
          'filmBitsPerSecond': '8000000',
        },
      );
    };
  });
  tearDown(removeEngineMocks);

  Future<void> play(WidgetTester tester, {LaunchStart? start}) async {
    final answer = await answeringCheck(_film.first);
    await pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: _film,
      start: start,
      overrides: [sourceCheckProvider.overrideWithValue((_) async => answer)],
    );
    await settle(tester);
    if (start != null) return engine.calls.clear();
    await firstFrame(tester, engine);
    await report(tester, engine, position: const Duration(minutes: 2));
  }

  /// The viewer jumps to [_place], where the engine stands from then on.
  Future<void> jump(WidgetTester tester) async {
    await playerHooks(tester).debugPlayback.seekTo(_place);
    await tester.pump();
    engine.calls.clear();
  }

  /// How many seconds go by until it opens anew, [most] at most.
  Future<int> opensAfter(WidgetTester tester, {required int most}) async {
    for (var s = 0; s < most; s++) {
      if (opens(engine).isNotEmpty) return s;
      await passSecond(tester);
    }
    return most;
  }

  testWidgets(
    'it is waited for while the film comes in',
    variant: texturePlatform,
    (tester) async {
      line = (look) => 2000000 + look;
      await play(tester);
      await jump(tester);
      expect(await opensAfter(tester, most: 240), 240);
    },
  );

  testWidgets('but not for ever', variant: texturePlatform, (tester) async {
    line = (look) => 2000000 + look;
    await play(tester);
    await jump(tester);
    expect(await opensAfter(tester, most: 330), inInclusiveRange(298, 310));
  });

  testWidgets(
    'once nothing comes any more it is given up as after any jump',
    variant: texturePlatform,
    (tester) async {
      var comes = true;
      line = (look) => comes ? 2000000 + look : 0;
      await play(tester);
      await jump(tester);
      expect(await opensAfter(tester, most: 100), 100);
      comes = false;
      expect(await opensAfter(tester, most: 60), inInclusiveRange(36, 46));
    },
  );

  testWidgets(
    'a pause on the way takes nothing from it',
    variant: texturePlatform,
    (tester) async {
      line = (look) => 2000000 + look;
      await play(tester);
      await jump(tester);
      expect(await opensAfter(tester, most: 50), 50);
      final playback = playerHooks(tester).debugPlayback;
      await playback.pause();
      expect(await opensAfter(tester, most: 20), 20);
      await playback.play();
      expect(await opensAfter(tester, most: 200), 200);
    },
  );

  testWidgets(
    'a picture that stands though the film is loaded there is stuck',
    variant: texturePlatform,
    (tester) async {
      line = (look) => 2000000 + look;
      await play(tester);
      await jump(tester);
      expect(await opensAfter(tester, most: 100), 100);
      var s = 0;
      for (; s < 120 && opens(engine).isEmpty; s++) {
        await report(
          tester,
          engine,
          state: PlaybackState.buffering,
          position: _place,
          buffered: _place + Duration(seconds: 2 + s),
        );
        await passSecond(tester);
      }
      // As long as any that is still being loaded, from when it was there.
      expect(s, inInclusiveRange(55, 68));
    },
  );

  testWidgets(
    'a film that opens at a place has a minute while it comes in',
    variant: texturePlatform,
    (tester) async {
      line = (look) => 2000000 + look;
      await play(tester, start: const LaunchStart(_place));
      expect(await opensAfter(tester, most: 50), 50);
      expect(_isGivenUp(tester), isFalse);
      await opensAfter(tester, most: 15);
      expect(opens(engine).isNotEmpty || _isGivenUp(tester), isTrue);
    },
  );

  testWidgets('and half of one where it does not', variant: texturePlatform, (
    tester,
  ) async {
    line = (_) => 0;
    await play(tester, start: const LaunchStart(_place));
    await opensAfter(tester, most: 36);
    expect(opens(engine).isNotEmpty || _isGivenUp(tester), isTrue);
  });

  for (final (what, says) in <(String, int? Function(int))>[
    ('a server that sends a few bytes now and then', (look) => 900 + look),
    ('an engine whose figure stands still', (_) => 2000000),
    ('an engine that cannot say it', (_) => null),
  ]) {
    testWidgets(
      '$what has the time that it has always had',
      variant: texturePlatform,
      (tester) async {
        line = says;
        await play(tester);
        await jump(tester);
        expect(await opensAfter(tester, most: 60), inInclusiveRange(38, 46));
      },
    );
  }

  testWidgets(
    'an engine that reads its way back after a break has more time as well',
    variant: texturePlatform,
    (tester) async {
      var comes = true;
      line = (look) => comes ? 2000000 + look : 0;
      await play(tester);
      await report(
        tester,
        engine,
        state: PlaybackState.buffering,
        position: _place,
      );
      engine.fail(FailureKind.network, recoverable: true);
      engine.calls.clear();
      expect(await opensAfter(tester, most: 200), 200);
      comes = false;
      expect(await opensAfter(tester, most: 120), inInclusiveRange(84, 100));
    },
  );

  testWidgets(
    'but not where its server lets a little through now and then',
    variant: texturePlatform,
    (tester) async {
      line = (look) => 900 + look;
      await play(tester);
      engine.fail(FailureKind.network, recoverable: true);
      engine.calls.clear();
      var s = 0;
      for (; s < 200 && opens(engine).isEmpty; s++) {
        if (s % 4 == 0) {
          await report(
            tester,
            engine,
            state: PlaybackState.buffering,
            position: const Duration(minutes: 2),
            buffered: Duration(minutes: 2, milliseconds: 5 * s),
          );
        }
        await passSecond(tester);
      }
      expect(s, inInclusiveRange(84, 100));
    },
  );

  testWidgets(
    'the engine is asked every two seconds at most, and not for this while the '
    'film plays',
    variant: texturePlatform,
    (tester) async {
      line = (look) => 2000000 + look;
      await play(tester);
      // Whether the decoder keeps up is asked as well, every five seconds.
      var before = engine.statsAsked;
      await playFor(tester, const Duration(seconds: 20));
      expect(engine.statsAsked - before, lessThanOrEqualTo(4));
      await jump(tester);
      before = engine.statsAsked;
      await opensAfter(tester, most: 30);
      // From ten seconds on.
      expect(engine.statsAsked - before, inInclusiveRange(7, 10 + 6));
    },
  );
}

/// Whether the page says that nothing plays.
bool _isGivenUp(WidgetTester tester) =>
    find.text(AppLocalizationsEn().playerStartupTryAgain).evaluate().isNotEmpty;

const _film = [StreamResult(url: 'https://a.test/film.mkv', source: 'A 1080p')];
