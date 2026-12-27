/// Live by the engine's word: what the app took for a film turns out to be a
/// channel, and the other way round.
library;

import 'dart:async';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart' show MaterialUiFinders;
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/library/presentation/history_provider.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_view_state.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/common/data/known_channels.dart';
import 'package:skystream/features/player/data/known_channels.dart';
import 'package:skystream/features/player/domain/source_check.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ProbeOutcome;
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/memory_preferences.dart';
import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../vlc_screen_harness.dart';

MultimediaItem _title(
  String url, {
  MultimediaContentType type = MultimediaContentType.movie,
  List<Episode>? episodes,
  int? tmdbId,
}) => MultimediaItem(
  title: 'Title',
  url: url,
  posterUrl: '',
  provider: 'Remote',
  contentType: type,
  episodes: episodes,
  tmdbId: tmdbId,
  year: tmdbId == null ? null : 2026,
);

/// A channel that its source calls a film, and a film whose address looks like
/// a channel's.
const _plainUrl = 'https://a.test/watch/7';
const _liveLookingUrl = 'https://a.test/live/film/stream.m3u8';

final _episodes = [
  for (final number in const [1, 2])
    Episode(
      name: 'Ep $number',
      url: 'https://a.test/watch/e$number',
      season: 1,
      episode: number,
    ),
];

/// The stretch of a channel that can be sought in.
const _window = (Duration(seconds: 1000), Duration(seconds: 1120));
const _inWindow = Duration(seconds: 1060);

typedef _Row = ({int position, String? link, String? episode, int? number});

/// A history that keeps what each row says beside its place.
class _Rows extends RecordingWatchHistory {
  _Rows(super.engineCalls) : super();

  final List<_Row> rows = [];

  @override
  Future<void> saveProgress(
    MultimediaItem item,
    int position,
    int duration, {
    String? lastStreamUrl,
    String? lastEpisodeUrl,
    int? season,
    int? episode,
    String? episodeTitle,
    String? episodePosterUrl,
    bool moves = true,
  }) {
    rows.add((
      position: position ~/ 1000,
      link: lastStreamUrl,
      episode: lastEpisodeUrl,
      number: episode,
    ));
    return super.saveProgress(item, position, duration);
  }
}

/// A store in which every title was left at 40:00.
class _LeftAtForty extends NoHistory {
  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => (
    positionMs: const Duration(minutes: 40).inMilliseconds,
    durationMs: filmLength.inMilliseconds,
    updatedAtMs: 0,
  );
}

void main() {
  late FakePlayerEngine engine;
  late _Rows history;
  late RecordingTrackers trackers;
  late AppLocalizations l10n;

  setUp(() async {
    installEngineMocks();
    engine = FakePlayerEngine();
    history = _Rows(engine.calls);
    trackers = RecordingTrackers();
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });
  tearDown(removeEngineMocks);

  Future<void> open(
    WidgetTester tester,
    MultimediaItem item, {
    Episode? episode,
    List<StreamResult>? sources,
    HistoryRepository? store,
    Future<CheckResult> Function(StreamResult) check = answeringCheck,
    List<Override> overrides = const [],
  }) => pumpPlayerOn(
    tester,
    engine,
    item: item,
    episode: episode,
    videoUrl: episode?.url ?? item.url,
    preloadedStreams: sources,
    isTv: false,
    overrides: [
      watchHistoryProvider.overrideWith(() => history),
      if (store != null) historyRepositoryProvider.overrideWithValue(store),
      watchTrackerProvider.overrideWithValue(trackers),
      sourceCheckProvider.overrideWithValue(check),
      ...overrides,
    ],
  );

  Future<void> playsLive(WidgetTester tester, {int seconds = 3}) async {
    for (var s = 0; s < seconds; s++) {
      await report(
        tester,
        engine,
        position: _inWindow + Duration(seconds: s),
        window: (_window.$1, _window.$2 + Duration(seconds: s)),
      );
    }
    await settle(tester);
  }

  Future<void> playsFilm(WidgetTester tester, List<int> minutes) async {
    for (final at in minutes) {
      await report(tester, engine, position: Duration(minutes: at));
    }
    await settle(tester);
  }

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  bool? hint() => (engine.lastSource! as RemoteSource).isLiveHint;

  /// Whether the bars say LIVE, rather than how long there is to go.
  Future<bool> saysLive(WidgetTester tester) async {
    await revealPlayerControls(tester);
    await tester.pump();
    final live = find.byMaterialTooltip(l10n.playerGoLive).evaluate();
    expect(
      playerHooks(tester).debugSession.viewState.value.isLive,
      live.isNotEmpty,
    );
    return live.isNotEmpty;
  }

  for (final (what, item, told) in [
    (
      'a channel',
      _title(_plainUrl, type: MultimediaContentType.livestream),
      true,
    ),
    ('a film at an address like a channel', _title(_liveLookingUrl), null),
    ('a film', _title(_plainUrl), null),
  ]) {
    testWidgets(
      '$what: the engine is told only what is certain',
      variant: texturePlatform,
      (tester) async {
        await open(tester, item);
        expect(hint(), told);
      },
    );
  }

  for (final tmdbId in [null, 7]) {
    testWidgets(
      'the engine is told of a film with ${tmdbId == null ? 'no' : 'an'} entry',
      variant: texturePlatform,
      (tester) async {
        await open(tester, _title(_plainUrl, tmdbId: tmdbId));
        final source = engine.lastSource! as RemoteSource;
        expect(source.isKnownFilm, tmdbId != null);
        expect(source.isLiveHint, isNull, reason: 'an entry can be wrong');
      },
    );
  }

  for (final (type, at) in const [
    (MultimediaContentType.movie, '0'),
    (MultimediaContentType.series, '0'),
    (MultimediaContentType.anime, '0'),
    (MultimediaContentType.livestream, 'default'),
    // What nobody calls a film may be a channel.
    (MultimediaContentType.other, 'default'),
  ]) {
    testWidgets(
      'without a kept place the engine is told to begin a film at its start, '
      'and chooses by itself for the rest: ${type.name}',
      variant: texturePlatform,
      (tester) async {
        final episodes =
            type == MultimediaContentType.series ||
                type == MultimediaContentType.anime
            ? _episodes
            : null;
        await open(
          tester,
          _title(_liveLookingUrl, type: type, episodes: episodes),
          episode: episodes?.first,
        );
        expect(opens(engine).single, endsWith('@$at'));
      },
    );
  }

  for (final address in const [
    _liveLookingUrl,
    'https://a.test/film/stream.m3u8',
    'https://a.test/film/chunklist_b1.m3u8',
  ]) {
    testWidgets(
      'a film is at no moment called live because of its address: $address',
      variant: texturePlatform,
      (tester) async {
        await open(tester, _title(address));
        final view = playerHooks(tester).debugSession.viewState;
        final said = [view.value.isLive];
        view.addListener(() => said.add(view.value.isLive));
        for (final (state, length) in const [
          (PlaybackState.opening, Duration.zero),
          (PlaybackState.buffering, Duration.zero),
          // The length comes a moment after the picture.
          (PlaybackState.ready, Duration.zero),
          (PlaybackState.ready, filmLength),
        ]) {
          await report(tester, engine, state: state, duration: length);
          expect(find.text(l10n.live), findsNothing);
        }
        await settle(tester);
        expect(await saysLive(tester), isFalse);
        expect(said, everyElement(isFalse));
      },
    );
  }

  testWidgets(
    'a channel is one from the start, before the engine says anything',
    variant: texturePlatform,
    (tester) async {
      await open(
        tester,
        _title(_plainUrl, type: MultimediaContentType.livestream),
      );
      expect(playerHooks(tester).debugSession.viewState.value.isLive, isTrue);
      await playsLive(tester, seconds: 1);
      expect(await saysLive(tester), isTrue);
    },
  );

  /// [item] stands still under its picture, and opens again while that stays up.
  /// Gives what the engine answers the open with.
  Future<Completer<void>> opensAgain(
    WidgetTester tester,
    MultimediaItem item, {
    required Future<void> Function() after,
  }) async {
    await open(tester, item);
    await after();
    final taken = Completer<void>();
    engine
      ..onOpen = (() => taken.future)
      ..emit(engine.current.copyWith(state: PlaybackState.buffering));
    for (var s = 0; s < 60 && opens(engine).length < 2; s++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(opens(engine), hasLength(2));
    await revealPlayerControls(tester);
    return taken;
  }

  testWidgets(
    'what an engine says before its picture calls no film live',
    variant: texturePlatform,
    (tester) async {
      final taken = await opensAgain(
        tester,
        _title(_plainUrl),
        after: () => firstFrame(tester, engine),
      );
      for (final state in const [
        PlaybackState.opening,
        PlaybackState.buffering,
      ]) {
        engine.emit(engine.current.copyWith(state: state, isLive: true));
        await tester.pump();
        expect(find.byKey(PlayerKeys.controls), findsOneWidget);
        expect(find.text(l10n.live), findsNothing, reason: state.name);
      }
      taken.complete();
      await firstFrame(tester, engine);
      expect(await saysLive(tester), isFalse);
    },
  );

  testWidgets(
    'a channel under its picture stays one while it opens again',
    variant: texturePlatform,
    (tester) async {
      final taken = await opensAgain(
        tester,
        _title(_plainUrl),
        after: () => playsLive(tester),
      );
      expect(find.text(l10n.live), findsOneWidget);
      taken.complete();
      await playsLive(tester);
      expect(await saysLive(tester), isTrue);
    },
  );

  for (final (how, breaks) in <(String, void Function(FakePlayerEngine))>[
    (
      'stands still',
      (engine) {
        engine.emit(engine.current.copyWith(state: PlaybackState.buffering));
      },
    ),
    ('breaks off', (engine) => engine.fail(FailureKind.network)),
  ]) {
    testWidgets(
      'a channel that $how and opens again by itself brings no controls up',
      variant: texturePlatform,
      (tester) async {
        await open(
          tester,
          _title(_plainUrl, type: MultimediaContentType.livestream),
        );
        await playsLive(tester);
        expect(chromeShown(tester), isTrue);
        await playsLive(tester, seconds: 8);
        await tester.pump(const Duration(seconds: 5));
        await playsLive(tester);
        expect(chromeShown(tester), isFalse);

        breaks(engine);
        for (var s = 0; s < 60 && opens(engine).length < 2; s++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(opens(engine), hasLength(2));
        // The last picture stays until there is a new one.
        final session = playerHooks(tester).debugSession;
        expect((engine.lastKeepPicture, session.pictureUp), (true, true));
        await playsLive(tester);
        expect(session.stage, PlayerStage.playing);
        expect(chromeShown(tester), isFalse);
      },
    );
  }

  group('the last picture of a channel that opens again', () {
    PlayerSession session(WidgetTester tester) =>
        playerHooks(tester).debugSession;

    /// Waits until the engine is told to open for the [nth] time.
    Future<void> untilOpen(WidgetTester tester, int nth) async {
      for (var s = 0; s < 60 && opens(engine).length < nth; s++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(opens(engine), hasLength(nth));
    }

    void standsStill() =>
        engine.emit(engine.current.copyWith(state: PlaybackState.buffering));

    Future<void> plays(
      WidgetTester tester, {
      MultimediaContentType type = MultimediaContentType.livestream,
    }) async {
      await open(tester, _title(_plainUrl, type: type));
      expect(engine.lastKeepPicture, isFalse);
      type == MultimediaContentType.livestream
          ? await playsLive(tester, seconds: 8)
          : await playsFilm(tester, [1, 2, 3]);
      expect(session(tester).pictureUp, isTrue);
    }

    testWidgets(
      'goes where the engine can keep none, and the bars stay',
      variant: texturePlatform,
      (tester) async {
        engine.changeCapabilities(
          engine.capabilities.copyWith(keepsPicture: false),
        );
        await plays(tester);
        standsStill();
        await untilOpen(tester, 2);
        await settle(tester);
        expect(engine.lastKeepPicture, isFalse);
        expect(session(tester).pictureUp, isTrue);
        expect(find.text(l10n.playerReconnecting), findsOneWidget);
        await playsLive(tester);
        expect(session(tester).pictureUp, isTrue);
      },
    );

    testWidgets('stays from the break on', variant: texturePlatform, (
      tester,
    ) async {
      await plays(tester);
      engine.fail(FailureKind.network);
      await tester.pump(const Duration(milliseconds: 100));
      expect(session(tester).pictureUp, isTrue);
      expect(find.text(l10n.playerReconnecting), findsOneWidget);
      await untilOpen(tester, 2);
      expect(engine.calls, isNot(contains('stop')));
      expect(session(tester).pictureUp, isTrue);
    });

    testWidgets(
      "is no other than a film's, which stays longer",
      variant: texturePlatform,
      (tester) async {
        await plays(tester, type: MultimediaContentType.movie);
        standsStill();
        await untilOpen(tester, 2);
        await settle(tester);
        expect(engine.lastKeepPicture, isTrue);
        await tester.pump(const Duration(seconds: 20));
        expect(session(tester).pictureUp, isTrue);
      },
    );

    testWidgets(
      'goes at once when the new open fails',
      variant: texturePlatform,
      (tester) async {
        await plays(tester);
        engine.fail(FailureKind.network);
        await untilOpen(tester, 2);
        expect(session(tester).pictureUp, isTrue);
        engine.fail(FailureKind.network);
        await tester.pump(const Duration(milliseconds: 100));
        expect(session(tester).pictureUp, isFalse);
      },
    );

    testWidgets(
      'goes when nothing comes for ten seconds',
      variant: texturePlatform,
      (tester) async {
        await plays(tester);
        standsStill();
        await untilOpen(tester, 2);
        await tester.pump(const Duration(seconds: 8));
        expect(session(tester).pictureUp, isTrue);
        await tester.pump(const Duration(seconds: 3));
        expect(session(tester).pictureUp, isFalse);
        await playsLive(tester);
        expect(session(tester).pictureUp, isTrue);
      },
    );

    testWidgets('goes when the server says no', variant: texturePlatform, (
      tester,
    ) async {
      final answer = Completer<CheckResult>();
      var asked = false;
      await open(
        tester,
        _title(_plainUrl, type: MultimediaContentType.livestream),
        check: (source) {
          if (!asked) return answeringCheck(source);
          return answer.future;
        },
      );
      await playsLive(tester, seconds: 8);
      asked = true;
      engine.fail(FailureKind.network);
      await tester.pump(const Duration(seconds: 1));
      expect(session(tester).pictureUp, isTrue);
      answer.complete(
        const CheckResult(
          kind: CheckClass.network,
          outcome: ProbeOutcome.unhealthy,
          fault: NetworkFault.other,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(session(tester).pictureUp, isFalse);
      expect(engine.calls, contains('stop'));
      await leave(tester);
    });

    testWidgets(
      'goes with the app, which finds none when it is back',
      variant: texturePlatform,
      (tester) async {
        await plays(tester);
        standsStill();
        await untilOpen(tester, 2);
        expect(session(tester).pictureUp, isTrue);
        session(tester).onAppLifecycle(AppLifecycleState.hidden);
        expect(session(tester).pictureUp, isFalse);
        session(tester).onAppLifecycle(AppLifecycleState.resumed);
        await settle(tester);
      },
    );

    testWidgets(
      'is paused by a press, and so its button says',
      variant: texturePlatform,
      (tester) async {
        await plays(tester);
        standsStill();
        await untilOpen(tester, 2);
        await settle(tester);
        // By touch the sign that it waits stands there instead.
        expect(filmControls(tester).bar.value.$1.playing, isTrue);
        session(tester).togglePlay();
        expect(engine.calls.last, 'pause');
      },
    );
  });

  testWidgets(
    'a channel that shows late what it is becomes one in the middle, once, and '
    'stays one while it opens again',
    variant: texturePlatform,
    (tester) async {
      // No length, and nobody says why.
      Future<void> plays(int seconds, {bool live = false}) async {
        await report(
          tester,
          engine,
          position: Duration(seconds: seconds),
          duration: Duration.zero,
        );
        if (live) engine.emit(engine.current.copyWith(isLive: true));
        await settle(tester);
      }

      await open(
        tester,
        _title(
          'https://a.test/show',
          type: MultimediaContentType.series,
          episodes: _episodes,
        ),
        episode: _episodes.first,
      );
      final view = playerHooks(tester).debugSession.viewState;
      final said = <bool>[];
      view.addListener(() {
        if (said.lastOrNull != view.value.isLive) said.add(view.value.isLive);
      });
      await plays(1);
      await plays(20);
      await revealPlayerControls(tester);
      expect(find.text(l10n.live), findsNothing);
      engine.calls.clear();

      await plays(21, live: true);
      await revealPlayerControls(tester);
      expect(find.text(l10n.live), findsOneWidget);
      expect(engine.calls, isEmpty);
      expect(find.byKey(PlayerKeys.upNextCard), findsNothing);

      // It stands still, and opens again.
      engine.emit(engine.current.copyWith(state: PlaybackState.buffering));
      for (var s = 0; s < 60 && opens(engine).isEmpty; s++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(opens(engine), ['open:${_episodes[0].url}@default']);
      expect(hint(), isTrue);
      await plays(1);
      await plays(10);
      await revealPlayerControls(tester);
      expect(find.text(l10n.live), findsOneWidget);

      // Nor is it over where it breaks off meanwhile.
      engine.end();
      await settle(tester);
      expect(view.value.ended, isNull);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(opens(engine).last, 'open:${_episodes[0].url}@default');
      expect(opens(engine), hasLength(2));
      await plays(1);
      await plays(15, live: true);
      expect(said, [false, true]);

      await leave(tester);
      expect([for (final row in history.rows) row.position], [0]);
      expect(trackers.calls, isEmpty);
    },
  );

  testWidgets(
    'a film that plays faster and turns out to be a channel goes on at its own '
    'speed',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _title(_plainUrl));
      await firstFrame(tester, engine);
      final fast = engine.current.clock.copyWith(rate: 1.5);
      engine.emit(engine.current.copyWith(clock: fast));
      await settle(tester);
      engine.calls.clear();
      engine.emit(engine.current.copyWith(clock: fast, isLive: true));
      await settle(tester);
      expect(engine.calls, ['rate:1.0']);
    },
  );

  testWidgets(
    'the engine is asked to play a channel 8 s behind its edge',
    variant: texturePlatform,
    (tester) async {
      await open(
        tester,
        _title(_plainUrl, type: MultimediaContentType.livestream),
      );
      expect(engine.lastLiveTargetOffset, const Duration(seconds: 8));
    },
  );

  testWidgets(
    'a film that turns out to be a channel becomes one at once, and nothing '
    'of the time before is kept or told',
    variant: texturePlatform,
    (tester) async {
      await open(
        tester,
        _title(
          'https://a.test/show',
          type: MultimediaContentType.series,
          episodes: _episodes,
        ),
        episode: _episodes.first,
      );
      await firstFrame(tester, engine);
      expect(await saysLive(tester), isFalse);
      // The last seconds of what still looks like an episode.
      await report(
        tester,
        engine,
        position: filmLength - const Duration(seconds: 10),
      );
      await settle(tester);
      expect(find.byKey(PlayerKeys.upNextCard), findsOneWidget);
      history.rows.clear();
      trackers.calls.clear();

      await playsLive(tester);
      expect(find.byKey(PlayerKeys.upNextCard), findsNothing);
      expect(await saysLive(tester), isTrue);
      expect(history.rows, [
        (
          position: 0,
          link: _episodes[0].url,
          episode: _episodes[0].url,
          number: 1,
        ),
      ]);

      // The feed breaks off, which is no end.
      engine.end();
      await settle(tester);
      expect(find.byKey(PlayerKeys.endedCard), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(opens(engine).last, 'open:${_episodes[0].url}@default');

      await leave(tester);
      expect(history.rows, hasLength(1));
      expect(trackers.calls, isEmpty);
    },
  );

  testWidgets(
    'a place a film had is not taken into the channel it is now',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _title(_plainUrl), store: _LeftAtForty());
      expect(opens(engine), ['open:$_plainUrl@2400000']);
      await playsLive(tester);
      expect(find.byKey(PlayerKeys.resumeHint), findsNothing);
      engine.fail(FailureKind.network);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(opens(engine).last, 'open:$_plainUrl@default');
      // What it is stays known while it opens again, to the engine too: some
      // begin such a list at its start otherwise.
      expect(playerHooks(tester).debugSession.viewState.value.isLive, isTrue);
      expect(hint(), isTrue);
    },
  );

  testWidgets(
    'a channel whose server sends only whole files is asked anew at each '
    'break',
    variant: texturePlatform,
    (tester) async {
      await open(
        tester,
        _title(_plainUrl, type: MultimediaContentType.livestream),
      );
      for (var opened = 2; opened < 5; opened++) {
        await playsLive(tester);
        engine.fail(FailureKind.wholeFileOnly);
        await tester.pump(const Duration(seconds: 3));
        await settle(tester);
        expect(opens(engine), List.filled(opened, 'open:$_plainUrl@default'));
      }
    },
  );

  testWidgets(
    "one link that calls itself live costs the film's place neither in the "
    'store nor for its other links',
    variant: texturePlatform,
    (tester) async {
      const b = 'https://b.test/film.m3u8';
      const c = 'https://c.test/film.mp4';
      await open(
        tester,
        _title(_plainUrl),
        store: _LeftAtForty(),
        sources: const [
          StreamResult(url: 'https://a.test/film.mp4', source: 'A'),
          StreamResult(url: b, source: 'B'),
          StreamResult(url: c, source: 'C'),
        ],
      );
      engine.fail(FailureKind.decoder);
      await settle(tester);
      expect(opens(engine).last, 'open:$b@2400000');
      await playsLive(tester);
      expect(history.rows, [
        (position: 40 * 60, link: b, episode: null, number: null),
      ]);
      expect(history.writes.single.duration, filmLength.inMilliseconds);

      playerHooks(tester).debugSession.pickSource(2, onTrial: false);
      await settle(tester);
      expect(opens(engine).last, 'open:$c@2400000');
      expect(hint(), isNull);
      await playsFilm(tester, [40, 50]);
      playerHooks(tester).debugSession.pickSource(1, onTrial: false);
      await settle(tester);
      // Known to be live by now, it goes on at its edge.
      expect(opens(engine).last, 'open:$b@default');
      expect(hint(), isTrue);
      await playsLive(tester);
      await leave(tester);
      expect(history.rows.last.position, 50 * 60);
    },
  );

  testWidgets(
    'each link that was live goes on at its edge, not only the last one',
    variant: texturePlatform,
    (tester) async {
      const b = 'https://b.test/film.m3u8';
      await open(
        tester,
        _title(_plainUrl),
        sources: const [
          StreamResult(url: _plainUrl, source: 'A'),
          StreamResult(url: b, source: 'B'),
        ],
      );
      await playsLive(tester);
      playerHooks(tester).debugSession.pickSource(1, onTrial: false);
      await settle(tester);
      expect(opens(engine).last, 'open:$b@0');
      expect(hint(), isNull);
      await playsLive(tester);
      playerHooks(tester).debugSession.pickSource(0, onTrial: false);
      await settle(tester);
      expect(opens(engine).last, 'open:$_plainUrl@default');
      expect(hint(), isTrue);
    },
  );

  testWidgets(
    "nor does Retry on a title's only link",
    variant: texturePlatform,
    (tester) async {
      await open(
        tester,
        _title(_plainUrl),
        store: _LeftAtForty(),
        check: goneCheck,
      );
      await playsLive(tester);
      engine.fail(FailureKind.source);
      await settle(tester);
      history
        ..rows.clear()
        ..writes.clear();

      await tester.tap(find.text(l10n.playerStartupTryAgain));
      await settle(tester);
      expect(opens(engine), [
        'open:$_plainUrl@2400000',
        'open:$_plainUrl@default',
      ]);
      await playsLive(tester);
      expect(history.rows, [
        (position: 40 * 60, link: _plainUrl, episode: null, number: null),
      ]);
      expect(history.writes.single.duration, filmLength.inMilliseconds);
    },
  );

  testWidgets(
    'an event that becomes a recording is a film from then on',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _title(_plainUrl));
      await playsLive(tester);
      expect(history.rows, [
        (position: 0, link: _plainUrl, episode: null, number: null),
      ]);
      expect(await saysLive(tester), isTrue);
      expect(trackers.calls, isEmpty);
      history.rows.clear();

      await playsFilm(tester, [20, 21]);
      expect(await saysLive(tester), isFalse);
      expect(history.rows.first.position, 20 * 60);
      expect(trackers.calls.first, startsWith('start:'));
      await leave(tester);
      expect(history.rows.last.position, 21 * 60);
    },
  );

  testWidgets(
    'an event that is over ends, also after it was opened again while it was '
    'live',
    variant: texturePlatform,
    (tester) async {
      Future<void> opensAgain() async {
        await settle(tester);
        await tester.pump(const Duration(seconds: 3));
        await settle(tester);
      }

      await open(tester, _title(_plainUrl));
      await playsLive(tester);
      engine.fail(FailureKind.network);
      await opensAgain();
      expect(opens(engine), hasLength(2));
      expect(hint(), isTrue);

      // Its list has a last line by now. An engine that was told that it is live
      // says so to the end.
      await playsLive(tester);
      engine.end();
      await opensAgain();
      expect(opens(engine), hasLength(3));
      expect(opens(engine).last, 'open:$_plainUrl@default');
      expect(hint(), isNull);
      expect(playerHooks(tester).debugSession.viewState.value.isLive, isTrue);

      await playsFilm(tester, [1, 2]);
      expect(await saysLive(tester), isFalse);
      await report(tester, engine, position: filmLength);
      engine.end();
      await opensAgain();
      expect(find.byKey(PlayerKeys.endedCard), findsOneWidget);
      expect(opens(engine), hasLength(3));
    },
  );

  testWidgets(
    'a film whose address looks live keeps its place, says so, and ends',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _title(_liveLookingUrl), store: _LeftAtForty());
      expect(opens(engine), ['open:$_liveLookingUrl@2400000']);
      await playsFilm(tester, [40]);
      expect(find.byKey(PlayerKeys.resumeHint), findsOneWidget);
      expect(await saysLive(tester), isFalse);
      await playsFilm(tester, [50]);
      expect(history.rows.last.position, 50 * 60);

      await report(tester, engine, position: filmLength);
      engine.end();
      await settle(tester);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(find.byKey(PlayerKeys.endedCard), findsOneWidget);
      expect(opens(engine), hasLength(1));
    },
  );

  testWidgets(
    'a film whose address looks live goes on at its place when its first '
    'source shows nothing',
    variant: texturePlatform,
    (tester) async {
      await open(
        tester,
        _title(_liveLookingUrl),
        store: _LeftAtForty(),
        sources: const [
          StreamResult(url: _liveLookingUrl, source: 'A'),
          StreamResult(url: 'https://b.test/film.mp4', source: 'B'),
        ],
      );
      engine.fail(FailureKind.network);
      await settle(tester);
      expect(opens(engine), [
        'open:$_liveLookingUrl@2400000',
        'open:https://b.test/film.mp4@2400000',
      ]);
    },
  );

  testWidgets(
    'a step back on the media controls stays in the window',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _title(_plainUrl));
      await playsLive(tester, seconds: 1);
      engine
        ..calls.clear()
        ..send(const RemoteCommand(RemoteAction.seekBackward, handled: false));
      await tester.pump();
      expect(engine.calls, ['seek:1050000']);
    },
  );

  testWidgets(
    'a channel that lists half a minute can be gone back in as far as it goes, '
    'and forward no farther than live',
    variant: texturePlatform,
    (tester) async {
      Future<void> press(RemoteAction action) async {
        engine
          ..calls.clear()
          ..send(RemoteCommand(action, handled: false));
        await tester.pump();
      }

      Future<void> plays({required int at, required int behind}) => report(
        tester,
        engine,
        position: Duration(seconds: at),
        window: const (Duration(seconds: 1000), Duration(seconds: 1030)),
        behindLive: Duration(seconds: behind),
      );

      await open(tester, _title(_plainUrl));
      // The engine plays live eight seconds before the last one listed.
      await plays(at: 1022, behind: 0);
      await press(RemoteAction.seekForward);
      expect(engine.calls, isEmpty);
      await press(RemoteAction.seekBackward);
      expect(engine.calls, ['seek:1012000']);

      await plays(at: 1007, behind: 15);
      await press(RemoteAction.seekBackward);
      expect(engine.calls, ['seek:1000000']);
      await plays(at: 1016, behind: 6);
      await press(RemoteAction.seekForward);
      expect(engine.calls, ['seek:1022000']);
    },
  );

  testWidgets(
    'LIVE is where the engine goes back to, though the server lists more, and '
    'it stays a button',
    variant: texturePlatform,
    (tester) async {
      Future<void> plays({required int at, required int behind}) => report(
        tester,
        engine,
        position: Duration(seconds: at),
        window: _window,
        behindLive: Duration(seconds: behind),
      );
      final behind = find.textContaining('\u2212');

      await open(tester, _title(_plainUrl));
      await plays(at: 1100, behind: 5);
      await revealPlayerControls(tester);
      await tester.pump();
      expect(behind, findsNothing);
      expect(find.text(l10n.live), findsOneWidget);
      engine.calls.clear();
      await tester.tap(find.byMaterialTooltip(l10n.playerGoLive));
      await tester.pump(const Duration(seconds: 1));
      expect(engine.calls, ['live-edge']);

      await plays(at: 1080, behind: 25);
      await tester.pump();
      expect(tester.widget<Text>(behind).data, '\u22120:25');
    },
  );

  testWidgets(
    'while a seek is on its way live stays where it is, so steps back and '
    'forward add up',
    variant: texturePlatform,
    (tester) async {
      Future<void> press(RemoteAction action) async {
        engine.send(RemoteCommand(action, handled: false));
        await tester.pump();
      }

      await open(tester, _title(_plainUrl));
      await report(
        tester,
        engine,
        position: const Duration(seconds: 1100),
        window: _window,
        behindLive: Duration.zero,
      );
      engine.calls.clear();
      await press(RemoteAction.seekBackward);
      await press(RemoteAction.seekBackward);
      await press(RemoteAction.seekForward);
      // None of them has landed.
      expect(engine.calls, ['seek:1090000', 'seek:1080000', 'seek:1090000']);
      final value = playerHooks(tester).debugPlayback.value;
      expect(value.duration.inSeconds, 100);
      expect(value.windowFraction, closeTo(0.9, 0.001));
    },
  );

  testWidgets(
    'after a pause longer than the window a drag goes where it points',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _title(_plainUrl));
      await report(
        tester,
        engine,
        paused: true,
        position: const Duration(seconds: 900),
        window: _window,
        behindLive: const Duration(seconds: 220),
      );
      engine.calls.clear();
      playerHooks(tester).debugSession.seekInLiveWindow(0.5);
      await tester.pump();
      expect(engine.calls, ['seek:1060000']);
    },
  );

  testWidgets(
    'a film in the making goes back and forward in what is there, and is not '
    'live',
    variant: texturePlatform,
    (tester) async {
      await open(tester, _title(_plainUrl));
      Future<void> at(int seconds, {int to = 1200}) => report(
        tester,
        engine,
        position: Duration(seconds: seconds),
        duration: Duration.zero,
        stretch: (Duration.zero, Duration(seconds: to)),
      );
      List<String> seeks() => [
        for (final call in engine.calls)
          if (call.startsWith('seek:')) call,
      ];
      Future<void> press(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pump(const Duration(seconds: 1));
      }

      await at(5, to: 20);
      await settle(tester);
      await press(LogicalKeyboardKey.arrowRight);
      expect(seeks(), isEmpty, reason: 'too little is there');

      await at(600);
      await press(LogicalKeyboardKey.arrowLeft);
      expect(seeks(), ['seek:590000']);
      await at(590);
      await press(LogicalKeyboardKey.arrowRight);
      expect(seeks().last, 'seek:600000');
      // The small window's buttons.
      final session = playerHooks(tester).debugSession;
      await at(1195);
      session.seekRelative(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 1));
      expect(seeks().last, 'seek:1200000');
      final sent = seeks().length;
      await at(1203);
      session.seekRelative(const Duration(seconds: 10));
      await tester.pump(const Duration(seconds: 1));
      expect(seeks(), hasLength(sent));
      await at(4);
      session.seekRelative(const Duration(seconds: -10));
      await tester.pump(const Duration(seconds: 1));
      expect(seeks().last, 'seek:0');

      expect(session.viewState.value.isLive, isFalse);
      expect(await saysLive(tester), isFalse);
      expect(session.playback.value.duration, Duration.zero);
    },
  );

  group('a title that was live another day', () {
    late KnownChannels known;

    setUp(() => known = KnownChannels(MemoryPreferences()));

    bool isKnown() => known.has(_plainUrl, _plainUrl);

    Future<void> openKnown(
      WidgetTester tester,
      MultimediaItem item, {
      List<StreamResult>? sources,
    }) => open(
      tester,
      item,
      sources: sources,
      overrides: [knownChannelsProvider.overrideWithValue(known)],
    );

    /// So many seconds of a picture of which its engine doesn't know what it is.
    Future<void> playsUnsure(
      WidgetTester tester, {
      required int seconds,
    }) async {
      for (var s = 0; s <= seconds; s++) {
        if (s > 0) await tester.pump(const Duration(seconds: 1));
        await report(
          tester,
          engine,
          position: Duration(seconds: 100 + s),
          duration: Duration.zero,
        );
      }
    }

    bool isLive(WidgetTester tester) =>
        playerHooks(tester).debugSession.viewState.value.isLive;

    testWidgets(
      'is remembered once its engine is sure',
      variant: texturePlatform,
      (tester) async {
        await openKnown(tester, _title(_plainUrl));
        await playsUnsure(tester, seconds: 10);
        expect(isLive(tester), isFalse);
        expect(isKnown(), isFalse);
        await playsLive(tester);
        expect(isKnown(), isTrue);
      },
    );

    testWidgets(
      'is not remembered where its source says that it is a channel',
      variant: texturePlatform,
      (tester) async {
        await openKnown(
          tester,
          _title(_plainUrl, type: MultimediaContentType.livestream),
        );
        await playsLive(tester);
        expect(isKnown(), isFalse);
      },
    );

    testWidgets(
      'begins where its engine chooses, and says LIVE as soon as a film would '
      'have had a length',
      variant: texturePlatform,
      (tester) async {
        known.keep(_plainUrl, _plainUrl);
        await openKnown(tester, _title(_plainUrl));
        // The engine isn't told: it may be a recording by now.
        expect(opens(engine).single, endsWith('@default'));
        expect(hint(), isNull);
        await playsUnsure(tester, seconds: 2);
        expect(isLive(tester), isFalse);
        await playsUnsure(tester, seconds: 2);
        expect(isLive(tester), isTrue);
        await revealPlayerControls(tester);
        await tester.pump();
        expect(find.text(l10n.live), findsOneWidget);
        // It has its row in the history from then on, and no place.
        expect(history.rows.single.position, 0);

        // Its engine is sure, and nothing changes.
        await playsLive(tester);
        expect(isLive(tester), isTrue);
        expect(history.rows, hasLength(1));
        expect(isKnown(), isTrue);
      },
    );

    testWidgets(
      'is a film all the same once its entry is known',
      variant: texturePlatform,
      (tester) async {
        known.keep(_plainUrl, _plainUrl);
        await openKnown(tester, _title(_plainUrl, tmdbId: 7));
        expect(opens(engine).single, endsWith('@0'));
        await playsUnsure(tester, seconds: 6);
        expect(isLive(tester), isFalse);
      },
    );

    testWidgets(
      'is not remembered where it has an entry',
      variant: texturePlatform,
      (tester) async {
        await openKnown(tester, _title(_plainUrl, tmdbId: 7));
        await playsLive(tester);
        expect(isLive(tester), isTrue);
        expect(isKnown(), isFalse);
      },
    );

    testWidgets(
      'opens again without a word to its engine while that isn\'t sure',
      variant: texturePlatform,
      (tester) async {
        known.keep(_plainUrl, _plainUrl);
        await openKnown(tester, _title(_plainUrl));
        await playsUnsure(tester, seconds: 4);
        expect(isLive(tester), isTrue);
        engine.emit(engine.current.copyWith(state: PlaybackState.buffering));
        for (var s = 0; s < 60 && opens(engine).length < 2; s++) {
          await tester.pump(const Duration(seconds: 1));
        }
        expect(opens(engine), hasLength(2));
        expect(hint(), isNull);
        expect(isLive(tester), isTrue);
      },
    );

    const another = 'https://b.test/channel';
    const two = [
      StreamResult(url: _plainUrl, source: 'A'),
      StreamResult(url: another, source: 'B'),
    ];
    Future<void> pick(WidgetTester tester, int row) async {
      playerHooks(tester).debugSession.pickSource(row, onTrial: false);
      await settle(tester);
    }

    testWidgets(
      'and so it does after another of its links',
      variant: texturePlatform,
      (tester) async {
        known.keep(_plainUrl, _plainUrl);
        await openKnown(tester, _title(_plainUrl), sources: two);
        await playsUnsure(tester, seconds: 4);
        expect(isLive(tester), isTrue);
        await pick(tester, 1);
        expect(hint(), isNull);
        await playsUnsure(tester, seconds: 1);
        expect(isLive(tester), isFalse);
        await pick(tester, 0);
        expect(hint(), isNull);
        // It has a length this time, and is a film.
        await playsFilm(tester, [1, 2]);
        expect(isLive(tester), isFalse);
        expect(isKnown(), isFalse);
      },
    );

    testWidgets(
      'is so with each of its links, also once one of them is sure',
      variant: texturePlatform,
      (tester) async {
        known.keep(_plainUrl, _plainUrl);
        await openKnown(tester, _title(_plainUrl), sources: two);
        await playsLive(tester);
        await pick(tester, 1);
        await playsUnsure(tester, seconds: 4);
        expect(isLive(tester), isTrue);
      },
    );

    testWidgets(
      'is found out today of one link, and says nothing of the others',
      variant: texturePlatform,
      (tester) async {
        await openKnown(tester, _title(_plainUrl), sources: two);
        await playsLive(tester);
        expect(isKnown(), isTrue);
        await pick(tester, 1);
        await playsUnsure(tester, seconds: 6);
        expect(isLive(tester), isFalse);
      },
    );

    for (final wasKnown in [true, false]) {
      testWidgets(
        '${wasKnown ? 'stays' : 'gets'} known where a clip stands in for one of '
        'its links',
        variant: texturePlatform,
        (tester) async {
          if (wasKnown) known.keep(_plainUrl, _plainUrl);
          await openKnown(tester, _title(_plainUrl), sources: two);
          await playsLive(tester);
          await pick(tester, 1);
          await playsFilm(tester, [1]);
          await tester.pump(const Duration(seconds: 5));
          await playsFilm(tester, [2]);
          expect(isLive(tester), isFalse);
          expect(isKnown(), isTrue);
        },
      );
    }

    testWidgets(
      'stays known when its line breaks, and is taken for live by its engine '
      'alone after that',
      variant: texturePlatform,
      (tester) async {
        known.keep(_plainUrl, _plainUrl);
        await openKnown(tester, _title(_plainUrl));
        await playsUnsure(tester, seconds: 4);
        expect(isLive(tester), isTrue);
        engine.end();
        await settle(tester);
        await tester.pump(const Duration(seconds: 2));
        await settle(tester);
        expect(opens(engine), List.filled(2, 'open:$_plainUrl@default'));
        expect(hint(), isNull);
        expect(isKnown(), isTrue);
        await playsUnsure(tester, seconds: 6);
        expect(isLive(tester), isFalse);
        // A recording that has no length goes on where it broke off, as any film
        // does. It doesn't begin anew.
        engine.end();
        await settle(tester);
        await tester.pump(const Duration(seconds: 5));
        expect(opens(engine).skip(2), ['open:$_plainUrl@106000']);
        expect(isKnown(), isTrue);
      },
    );

    testWidgets(
      'is a film at no moment live when it is a recording by now, and is forgotten',
      variant: texturePlatform,
      (tester) async {
        known.keep(_plainUrl, _plainUrl);
        await openKnown(tester, _title(_plainUrl));
        final said = <bool>[];
        final view = playerHooks(tester).debugSession.viewState;
        view.addListener(() => said.add(view.value.isLive));
        await playsUnsure(tester, seconds: 1);
        await playsFilm(tester, [1, 2]);
        await tester.pump(const Duration(seconds: 5));
        await playsFilm(tester, [3]);
        expect(said, everyElement(isFalse));
        expect(await saysLive(tester), isFalse);
        expect(isKnown(), isFalse);
      },
    );
  });
}
