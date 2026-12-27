// The season a TMDB series' page asks for together with its title (plan 4D,
// 4D-R3 and R12; Task 4D-2b): which one, what the page shows when it comes
// before the title, long after it, or never, and which season a page goes on in
// that has no history. From the first state on nothing is shown and then taken
// back: each test has every state the page took.
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderSubscription;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show EpisodeMark, TmdbNoKey, TmdbOffline, episodeMarkKey;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/title_seeds.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

const _tmdb = TmdbTitle(TmdbKind.tv, 1001);
const _url = 'tmdb:tv:1001';

/// The episodes [from] to [to] of season [season].
List<Episode> _of(int season, [int to = 3, int from = 1]) =>
    tmdbEpisodesAt(1001, season, to).sublist(from - 1);

/// The series, of [counts] episodes a season, by the season's number. TMDB
/// lists the Specials first, and the title's own list has them last.
LoadedTitle _series(Map<int, int?> counts, {int? opensAt}) {
  final seasons = [
    ...counts.keys.where((it) => it > 0),
    if (counts.containsKey(0)) 0,
  ];
  final bare = tmdbSeries(seasons: seasons);
  return LoadedTitle(
    bare.item,
    bare.origin,
    facts: TitleFacts(
      source: const TmdbSource(),
      seasons: [
        for (final season in seasons)
          SeasonFacts(season, episodeCount: counts[season]),
      ],
      opensAt: opensAt,
    ),
  );
}

Map<String, EpisodeMark> _marked(Map<int, Iterable<Episode>> byTime) => {
  for (final MapEntry(key: time, value: episodes) in byTime.entries)
    for (final episode in episodes)
      episodeMarkKey(_url, episode): (watched: true, atMs: time),
};

void main() {
  late FakeTitleService service;
  late ProviderSubscription<PlayPlan?> planned;
  setUp(() => service = FakeTitleService());

  /// The page of the series, whose title and season the test answers. Its plans
  /// and shelves are written down as they come.
  Future<(HeldPage, List<PlayPlan?>)> open({
    TitleTarget target = _tmdb,
    TitleSeed? seed,
    FakeHistory? history,
    FakeMarks? marks,
  }) async {
    final views = viewStream();
    final page = openPageOf(
      target,
      service,
      views,
      seed: seed,
      history: history,
      marks: marks,
    );
    final plans = <PlayPlan?>[];
    planned = page.container.listen(
      page.key.plan,
      (_, next) => plans.add(next),
    );
    await give(views, viewOf(const []));
    return (page, plans);
  }

  Future<void> answerTitle(LoadedTitle title) async {
    service.loads.last.answer(title);
    await pumpEventQueue();
  }

  /// Answers the ask that runs for [season].
  Future<void> answerSeason(int season, [List<Episode>? episodes]) async {
    service.episodeLoads
        .singleWhere(
          (ask) =>
              ask.season == season && !ask.answered && !ask.scope.isCancelled,
        )
        .answer(episodes ?? _of(season));
    await pumpEventQueue();
  }

  List<int> asked() => [for (final ask in service.episodeLoads) ask.season];

  Matcher shows(
    List<int> seasons,
    int season, {
    List<Episode> episodes = const [],
    FailureReason? failed,
  }) => isShelf(
    episodes,
    seasons: seasons,
    season: season,
    loading: episodes.isEmpty && failed == null,
    failed: failed,
  );

  group('asked for with the title', () {
    test('and here before it, the two show together', () async {
      final (page, plans) = await open();
      expect(service.loads, hasLength(1));
      expect(asked(), [1]);
      await answerSeason(1);
      expect(page.load, isA<TitleLoading>());
      expect(page.shelf, isNull);

      await answerTitle(_series({1: 3, 2: 3}));
      expect(page.shelfStates, [
        null,
        shows([1, 2], 1, episodes: _of(1)),
      ]);
      expect(plans.last, PlayThis(_of(1).first));
      expect(asked(), [1]);
    });

    test('and long after it, the title shows with the season loading, whose '
        'episodes come in its place', () async {
      final (page, plans) = await open();
      await answerTitle(_series({1: 3, 2: 3}));
      expect(page.load, isA<TitleLoaded>());
      expect(page.shelfStates, [
        null,
        shows([1, 2], 1),
      ]);
      await answerSeason(1);
      expect(page.shelfStates, [
        null,
        shows([1, 2], 1),
        shows([1, 2], 1, episodes: _of(1)),
      ]);
      expect(plans.sublist(plans.indexWhere((plan) => plan != null)), [
        const PlayNeedsSeason(1),
        PlayThis(_of(1).first),
      ], reason: 'Play is never without a plan again');
      expect(asked(), [1]);
    });

    test('and never here, the title shows with why, and a Retry of the season '
        'alone', () async {
      for (final isFirst in [true, false]) {
        service = FakeTitleService();
        final (page, _) = await open();
        void fails() => service.episodeLoads.single.fail(const TmdbOffline());
        if (isFirst) fails();
        await answerTitle(_series({1: 3, 2: 3}));
        if (!isFirst) fails();
        await pumpEventQueue();
        final failed = shows([1, 2], 1, failed: FailureReason.offline);
        expect(page.shelfStates, [
          null,
          if (!isFirst) shows([1, 2], 1),
          failed,
        ]);
        expect(asked(), [1], reason: 'not again by itself');

        page.seasons.retrySeason();
        await answerSeason(1);
        expect(page.shelf, shows([1, 2], 1, episodes: _of(1)));
        expect(service.loads, hasLength(1));
        page.container.dispose();
      }
    });

    test('a press on Play waits for it', () async {
      final (page, _) = await open();
      final played = <Episode?>[];
      page.container
          .read(page.key.press.notifier)
          .press((plan) => played.add(plan.episode));
      await answerTitle(_series({1: 3}));
      expect(played, isEmpty);
      await answerSeason(1);
      expect(played, [_of(1).first]);
      expect(asked(), [1]);
    });

    test('runs on when Play and the person want others', () async {
      final (page, _) = await open();
      await answerTitle(_series({1: 3, 2: 3, 3: 3}));
      page.seasons.selectSeason(2);
      page.seasons.selectSeason(3);
      page.asks.bring(2);
      final [first, ...] = service.episodeLoads;
      expect(first.scope.isCancelled, isFalse);
      await answerSeason(1);
      expect(page.container.read(page.key.seasons)!.here.keys, [1]);
    });
  });

  group('which one', () {
    test('that of the history', () async {
      final (page, _) = await open(
        history: FakeHistory(row: rowOf(_url, _of(3)[1])),
        seed: _seedAt(season: 2, episode: 1),
      );
      expect(asked(), [3]);
      await answerTitle(_series({1: 3, 2: 3, 3: 3}));
      await answerSeason(3);
      expect(page.shelfStates, [
        null,
        shows([1, 2, 3], 3),
        shows([1, 2, 3], 3, episodes: _of(3)),
      ]);
      expect((page.plan! as PlayThis).episode, _of(3)[1]);
      expect(asked(), [3]);
    });

    test('without one that of the episode its card stood for, which Play '
        'plays', () async {
      final (page, _) = await open(seed: _seedAt(season: 2, episode: 2));
      expect(asked(), [2]);
      await answerSeason(2);
      await answerTitle(_series({1: 3, 2: 3}));
      expect(page.plan, PlayThis(_of(2)[1]));
      expect(page.shelfStates, [
        null,
        shows([1, 2], 2, episodes: _of(2)),
      ]);
      expect(asked(), [2]);
    });

    // The add-on's list and TMDB's differ, or TMDB has merged two seasons.
    test(
      'one the title hasn\'t is dropped, and its first is asked for',
      () async {
        final (page, _) = await open(
          history: FakeHistory(row: rowOf(_url, _of(3)[1])),
        );
        expect(asked(), [3]);
        final dropped = service.episodeLoads.single;
        await answerTitle(_series({1: 3, 2: 3}));
        expect(dropped.scope.isCancelled, isTrue);
        expect(asked(), [3, 1]);
        dropped.answer(_of(3));
        await answerSeason(1);
        expect(page.shelfStates, [
          null,
          shows([1, 2], 1),
          shows([1, 2], 1, episodes: _of(1)),
        ]);
        expect(page.plan, PlayThis(_of(1).first));
      },
    );

    test('a history that is slow holds up nothing', () async {
      final history = FakeHistory(row: rowOf(_url, _of(2)[1]));
      history.row.hold();
      final (page, _) = await open(history: history);
      expect(service.loads, hasLength(1));
      expect(asked(), isEmpty);
      await answerTitle(_series({1: 3, 2: 3}));
      history.row.letGo();
      await pumpEventQueue();
      expect(asked(), [2], reason: 'Play asks for it');
      await answerSeason(2);
      expect(page.shelf, shows([1, 2], 2, episodes: _of(2)));
    });

    test('a broken history is none', () async {
      final history = FakeHistory()..row.fail();
      final (page, _) = await open(history: history);
      expect(asked(), [1]);
      await answerTitle(_series({1: 3}));
      await answerSeason(1);
      expect(page.shelf, shows([1], 1, episodes: _of(1)));
    });

    test('none for a film', () async {
      await open(target: const TmdbTitle(TmdbKind.movie, 1));
      expect(service.loads, hasLength(1));
      expect(asked(), isEmpty);
    });
  });

  group('it ends', () {
    test(
      'with a page that goes, and what it still gives lands nowhere',
      () async {
        for (final isTitleHere in [false, true]) {
          service = FakeTitleService();
          final (page, _) = await open();
          if (isTitleHere) await answerTitle(_series({1: 3}));
          planned.close();
          page.close();
          await pumpEventQueue();
          final ask = service.episodeLoads.single;
          expect(ask.scope.isCancelled, isTrue, reason: '$isTitleHere');
          ask.fail(const TmdbOffline());
          await pumpEventQueue();
        }
      },
    );

    test('with a load that fails, and Retry asks for both again', () async {
      final (page, _) = await open();
      service.loads.single.fail(const TmdbNoKey());
      service.episodeLoads.single.fail(const TmdbNoKey());
      await pumpEventQueue();
      expect(page.load, isA<TitleNeedsTmdbKey>());
      page.container.dispose();

      service = FakeTitleService();
      final (again, _) = await open();
      service.loads.single.fail(const TmdbOffline());
      await pumpEventQueue();
      expect(service.episodeLoads.single.scope.isCancelled, isTrue);
      again.loader.retry();
      await pumpEventQueue();
      expect(service.loads, hasLength(2));
      expect(asked(), [1, 1]);
      await answerSeason(1);
      await answerTitle(_series({1: 3}));
      expect(again.shelf, shows([1], 1, episodes: _of(1)));
    });
  });

  // No row is left after a series' last episode, and next week there is a new
  // one (plan 4D, 4D-R3).
  group('a series seen to its end', () {
    test(
      'two seasons are asked for, and Play offers the new episode',
      () async {
        final (page, _) = await open(
          marks: FakeMarks(
            _marked({1: _of(1), 2: _of(2), 3: _of(3), 4: _of(4)}),
          ),
        );
        await answerSeason(1);
        await answerTitle(_series({1: 3, 2: 3, 3: 3, 4: 4}));
        expect(asked(), [1, 4]);
        await answerSeason(4, _of(4, 4));
        expect(page.plan, PlayThis(_of(4, 4).last));
        expect(page.shelfStates, [
          null,
          shows([1, 2, 3, 4], 4),
          shows([1, 2, 3, 4], 4, episodes: _of(4, 4)),
        ]);
        expect(asked(), [1, 4]);
      },
    );

    test('with nothing new it starts again at the first, and is asked no '
        'more', () async {
      final (page, _) = await open(
        marks: FakeMarks(_marked({1: _of(1), 2: _of(2)})),
      );
      // The first is slow: Play asks for the other meanwhile.
      await answerTitle(_series({1: 3, 2: 3}));
      expect(asked(), [1, 2]);
      await answerSeason(2);
      final atItsEnd = shows([1, 2], 2, episodes: _of(2));
      expect(page.shelf, atItsEnd);
      await answerSeason(1);
      expect(page.plan, PlayThis(_of(1).first, opensAt: _of(2).last));
      expect(page.shelfStates, [
        null,
        shows([1, 2], 2),
        atItsEnd,
      ]);
      expect(asked(), [1, 2]);
    });

    test('one that is numbered straight through is found too', () async {
      final second = _of(2, 5, 4);
      final (page, _) = await open(
        marks: FakeMarks(_marked({1: second.take(1)})),
      );
      await answerSeason(1);
      await answerTitle(_series({1: 3, 2: 2, 3: 4}));
      expect(asked(), [1, 2]);
      expect(page.shelf, isNull, reason: 'Play may go on in the third');
      await answerSeason(2, second);
      expect(page.plan, PlayThis(second.last));
      expect(page.shelfStates, [
        null,
        shows([1, 2, 3], 2, episodes: second),
      ]);
    });

    test('nothing shows before the marks of every season are known', () async {
      final marks = FakeMarks(_marked({4: _of(2)}))..said.hold();
      final (page, _) = await open(marks: marks);
      await answerSeason(1);
      await answerTitle(_series({1: 3, 2: 4}));
      expect(page.shelfStates, [null]);
      marks.said.letGo();
      await pumpEventQueue();
      expect(page.shelfStates, [
        null,
        shows([1, 2], 2),
      ]);
    });
  });

  group('Specials', () {
    test('are last, and the page starts in season 1', () async {
      final (page, _) = await open();
      await answerTitle(_series({0: 2, 1: 3, 2: 3}));
      await answerSeason(1);
      expect(page.shelf, shows([1, 2, 0], 1, episodes: _of(1)));
      page.seasons.selectSeason(0);
      await answerSeason(0, _of(0, 2));
      expect(page.shelf, shows([1, 2, 0], 0, episodes: _of(0, 2)));
      expect(page.plan, PlayThis(_of(1).first));
    });

    test('are gone on in by a history that names one', () async {
      final at = _of(0, 2).first;
      final (page, _) = await open(history: FakeHistory(row: rowOf(_url, at)));
      expect(asked(), [0]);
      await answerTitle(_series({0: 2, 1: 3}));
      await answerSeason(0, _of(0, 2));
      expect((page.plan! as PlayThis).episode, at);
      expect(page.shelf, shows([1, 0], 0, episodes: _of(0, 2)));
      expect(asked(), [0]);
    });

    test('alone are what there is', () async {
      final (page, _) = await open();
      await answerTitle(_series({0: 2}));
      expect(asked(), [1, 0]);
      expect(service.episodeLoads.first.scope.isCancelled, isTrue);
      await answerSeason(0, _of(0, 2));
      expect(page.plan, PlayThis(_of(0, 2).first));
      expect(page.shelfStates, [
        null,
        shows([0], 0),
        shows([0], 0, episodes: _of(0, 2)),
      ]);
    });

    test('seen last, Play goes on after the last regular one', () async {
      final (page, _) = await open(
        marks: FakeMarks(_marked({5: _of(1).take(1), 9: _of(0, 2)})),
      );
      await answerSeason(1);
      await answerTitle(_series({0: 2, 1: 3}));
      expect(page.plan, PlayThis(_of(1)[1]));
      expect(asked(), [1]);
    });
  });

  // 4D-R12: which season that is, is known from the details.
  group('an anime opened at its own season', () {
    const target = AniListTitle(1);

    test('asks for it once the title is here, and for no other', () async {
      final (page, _) = await open(target: target);
      expect(asked(), isEmpty);
      await answerTitle(_series({1: 3, 2: 3, 3: 3}, opensAt: 3));
      expect(asked(), [3]);
      await answerSeason(3);
      expect(page.plan, PlayThis(_of(3).first));
      expect(page.shelfStates, [
        null,
        shows([1, 2, 3], 3),
        shows([1, 2, 3], 3, episodes: _of(3)),
      ]);
      expect(asked(), [3]);
    });

    test('unless the history names another', () async {
      final (page, _) = await open(
        target: target,
        history: FakeHistory(row: rowOf(_url, _of(2)[1])),
      );
      await answerTitle(_series({1: 3, 2: 3, 3: 3}, opensAt: 3));
      await answerSeason(2);
      expect((page.plan! as PlayThis).episode, _of(2)[1]);
      expect(page.shelf!.season, 2);
      expect(asked(), [2]);
    });

    test('starts at the first when no rule names one', () async {
      final (page, _) = await open(target: target);
      await answerTitle(_series({1: 3, 2: 3}));
      expect(asked(), [1]);
      await answerSeason(1);
      expect(page.shelf!.season, 1);
    });
  });
}

/// A card of the synced row, which stands for one episode.
TitleSeed _seedAt({required int season, required int episode}) => TitleSeed(
  const BrowseItem(title: 'Stand-in Series 1001', target: _tmdb),
  episode: (season: season, episode: episode),
);
