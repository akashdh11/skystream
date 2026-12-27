/// Who leaves once the closing credits have begun has seen it: where they start
/// is looked up while the film plays, and counts by the time the viewer leaves.
library;

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/skip/data/intro_db_service.dart';
import 'package:skystream/features/skip/data/skip_service.dart';

import '../support/film_session.dart' show SkipsOn, firstEpisode, series;
import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

/// The credits of the first episode alone, after [knownAfter].
class _Credits extends IntroDbService {
  _Credits(this.knownAfter) : super(Dio());

  final Duration knownAfter;

  /// At 81 % of the film.
  static const start = Duration(minutes: 73);

  @override
  Future<List<SkipSegment>> getSkipSegments({
    int? tmdbId,
    String? imdbId,
    int? anilistId,
    required int season,
    required int episode,
    int? duration,
  }) async {
    if (episode != 1) return const [];
    await Future<void>.delayed(knownAfter);
    return [
      SkipSegment(
        startTime: start.inSeconds.toDouble(),
        endTime: start.inSeconds + 60.0,
        type: SkipType.outro,
      ),
    ];
  }
}

/// Where each is left: past the first one's credits, and short of 85 %.
const _left = 75 / 90;

void main() {
  late FakePlayerEngine engine;
  late RecordingWatchHistory history;
  late RecordingTrackers trackers;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
    history = RecordingWatchHistory(engine.calls);
    trackers = RecordingTrackers();
  });
  tearDown(removeEngineMocks);

  /// The last place written of a whole.
  double stored() =>
      history.writes.last.position / history.writes.last.duration;

  /// What plays comes to two minutes after the first one's credits have begun.
  Future<void> playOn(WidgetTester tester) async {
    // Its length counts once it has been told a few times.
    for (final minutes in [40, 41, 42, 75]) {
      await report(tester, engine, position: Duration(minutes: minutes));
    }
    await settle(tester);
    expect(stored(), closeTo(_left, 0.01));
  }

  Future<void> begin(
    WidgetTester tester, {
    Duration known = Duration.zero,
    Episode? episode,
  }) async {
    await pumpPlayerOn(
      tester,
      engine,
      // TMDB's, with an IMDb id: IntroDB is asked about it.
      item: series.copyWith(
        url: 'tmdb:tv:209867',
        source: kTmdbItemSource,
        imdbId: 'tt1234567',
      ),
      episode: episode ?? firstEpisode,
      videoUrl: firstEpisode.url,
      isTv: false,
      pushed: true,
      overrides: [
        preferencesProvider.overrideWithValue(SkipsOn()),
        introDbServiceProvider.overrideWithValue(_Credits(known)),
        watchHistoryProvider.overrideWith(() => history),
        historyRepositoryProvider.overrideWithValue(WrittenHistory(history)),
        watchTrackerProvider.overrideWithValue(trackers),
      ],
    );
    await firstFrame(tester, engine);
  }

  Future<void> leave(WidgetTester tester) async {
    playerHooks(tester).debugSession.handBack();
    await settle(tester);
  }

  /// Left, and to be gone on with.
  void isNotSeen() {
    expect(trackers.calls, isNot(contains('watched')));
    expect(trackers.calls.last, 'stop:83');
    expect(stored(), closeTo(_left, 0.01));
  }

  void isSeen() {
    expect(trackers.calls.last, 'watched');
    expect([
      for (final write in history.writes) write.position / write.duration,
    ], contains(greaterThanOrEqualTo(kCompletedFraction)));
  }

  testWidgets(
    'Back out of the credits: it is watched, though they were known late',
    variant: texturePlatform,
    (tester) async {
      await begin(tester, known: const Duration(seconds: 5));
      await playOn(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(trackers.calls, isNot(contains('watched')));
      await leave(tester);
      isSeen();
    },
  );

  testWidgets(
    'Back while its source is waited for in the credits: it is watched too',
    variant: texturePlatform,
    (tester) async {
      await begin(tester);
      await playOn(tester);
      engine.fail(FailureKind.network);
      final session = playerHooks(tester).debugSession;
      for (var i = 0; session.history.sample != null; i++) {
        expect(i, lessThan(40), reason: 'it is never opened again');
        await tester.pump(const Duration(seconds: 1));
      }
      await leave(tester);
      isSeen();
    },
  );

  testWidgets(
    'back to the very start out of the credits: it is not watched',
    variant: texturePlatform,
    (tester) async {
      await begin(tester);
      await playOn(tester);
      await report(
        tester,
        engine,
        position: const Duration(minutes: 75),
        paused: true,
      );
      unawaited(playerHooks(tester).debugPlayback.seekTo(Duration.zero));
      await settle(tester);
      await leave(tester);
      isNotSeen();
    },
  );

  testWidgets(
    'the next episode out of the credits: the one before is watched, and its '
    'credits say nothing of this one',
    variant: texturePlatform,
    (tester) async {
      await begin(tester);
      await playOn(tester);
      playerHooks(tester).debugSession.next();
      await settle(tester);
      expect(trackers.calls.where((call) => call == 'watched'), hasLength(1));

      trackers.calls.clear();
      await firstFrame(tester, engine);
      await playOn(tester);
      await leave(tester);
      isNotSeen();
    },
  );

  testWidgets(
    'nor do they where they are known only once the next one plays',
    variant: texturePlatform,
    (tester) async {
      await begin(tester, known: const Duration(seconds: 5));
      playerHooks(tester).debugSession.next();
      await tester.pump(const Duration(seconds: 6));
      trackers.calls.clear();
      await firstFrame(tester, engine);
      await playOn(tester);
      expect(playerHooks(tester).debugSession.skipSegments, isEmpty);
      await leave(tester);
      isNotSeen();
    },
  );

  testWidgets(
    'the credits of an episode that has no number of its own count for nothing',
    variant: texturePlatform,
    (tester) async {
      await begin(
        tester,
        episode: Episode(
          name: firstEpisode.name,
          url: firstEpisode.url,
          season: 1,
          episode: 1,
          numberIsPlace: true,
        ),
      );
      await playOn(tester);
      await leave(tester);
      isNotSeen();
    },
  );

  testWidgets(
    'the app in the background keeps the place: nobody has left yet',
    variant: texturePlatform,
    (tester) async {
      await begin(tester);
      await playOn(tester);
      final binding = tester.binding;
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(stored(), closeTo(_left, 0.01));
      expect(trackers.calls, isNot(contains('watched')));
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
    },
  );
}
