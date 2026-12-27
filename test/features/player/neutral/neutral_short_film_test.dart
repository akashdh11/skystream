/// A film whose file ends before the length it says: it is opened there once
/// more, and a second end in the same place is taken for one.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaItem, StreamResult;
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';

import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

const _a = StreamResult(url: 'https://a.test/film.mp4', source: 'A');
const _b = StreamResult(url: 'https://b.test/film.mp4', source: 'B');

/// What is stored of the film: that it was left at [place], if anywhere.
class _Stored extends NoHistory {
  Duration? place;

  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => switch (place) {
    final place? => (
      positionMs: place.inMilliseconds,
      durationMs: filmLength.inMilliseconds,
      updatedAtMs: 0,
    ),
    null => null,
  };
}

void main() {
  late FakePlayerEngine engine;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
  });
  tearDown(removeEngineMocks);

  Future<void> play(
    WidgetTester tester, {
    List<StreamResult> sources = const [_a, _b],
  }) async {
    await pumpPlayerOn(tester, engine, preloadedStreams: sources);
    await firstFrame(tester, engine);
  }

  /// What is open comes to its end at [at], and recovery has time for what it
  /// does about it.
  Future<void> ends(WidgetTester tester, Duration at) async {
    await report(tester, engine, position: at - const Duration(seconds: 1));
    engine.end();
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 1500));
    await settle(tester);
  }

  final card = find.byKey(PlayerKeys.endedCard);

  testWidgets(
    'an end in the last minute is the end',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await ends(tester, filmLength - const Duration(seconds: 50));
      expect(card, findsOneWidget);
      expect(opens(engine), hasLength(1));
    },
  );

  testWidgets('one up to 5 % before it is, once it has come a second time', (
    tester,
  ) async {
    await play(tester);
    await ends(tester, const Duration(minutes: 86));
    expect(card, findsNothing);
    expect(opens(engine).skip(1), ['open:${_a.url}@5159000']);
    expect(find.byKey(PlayerKeys.startupView), findsNothing);
    await report(tester, engine, position: const Duration(minutes: 86));
    await ends(tester, const Duration(minutes: 86));
    expect(card, findsOneWidget);
    expect(opens(engine), hasLength(2));
  }, variant: texturePlatform);

  testWidgets('where more is missing, another source goes on from there', (
    tester,
  ) async {
    await play(tester);
    await ends(tester, const Duration(minutes: 60));
    expect(opens(engine).skip(1), ['open:${_a.url}@3599000']);
    await ends(tester, const Duration(minutes: 60));
    expect(card, findsNothing);
    expect(opens(engine).skip(2), ['open:${_b.url}@3599000']);
  }, variant: texturePlatform);

  testWidgets(
    'and without one that is the end, also when it has nothing left to '
    'show there',
    variant: texturePlatform,
    (tester) async {
      await play(tester, sources: const [_a]);
      await ends(tester, const Duration(minutes: 60));
      expect(opens(engine), hasLength(2));
      engine.end();
      await settle(tester);
      expect(card, findsOneWidget);
      await tester.pump(const Duration(minutes: 2));
      expect(opens(engine), hasLength(2));
      expect(card, findsOneWidget);
    },
  );

  testWidgets(
    'also where the other source is as short, and Play again begins at '
    'the start',
    (tester) async {
      final history = _Stored();
      await pumpPlayerOn(
        tester,
        engine,
        preloadedStreams: const [_a, _b],
        overrides: [historyRepositoryProvider.overrideWithValue(history)],
      );
      await firstFrame(tester, engine);
      await ends(tester, const Duration(minutes: 60));
      await ends(tester, const Duration(minutes: 60));
      expect(opens(engine).last, 'open:${_b.url}@3599000');
      // There is nothing to show there.
      engine.end();
      await settle(tester);
      expect(card, findsOneWidget);
      expect(find.byKey(PlayerKeys.startupView), findsNothing);

      history.place = const Duration(minutes: 60);
      playerHooks(tester).debugSession.startOver();
      await settle(tester);
      expect(card, findsNothing);
      expect(opens(engine).last, 'open:${_a.url}@0');
    },
    variant: texturePlatform,
  );

  testWidgets(
    'one that has grown meanwhile plays on',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      for (final minutes in [30, 40, 50]) {
        await ends(tester, Duration(minutes: minutes));
        expect(card, findsNothing);
        expect(opens(engine).last, startsWith('open:${_a.url}@'));
        await firstFrame(tester, engine);
        await playFor(tester, const Duration(seconds: 35));
      }
    },
  );
}
