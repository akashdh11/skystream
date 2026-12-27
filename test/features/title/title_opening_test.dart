// Where a title page opens, and what Play plays there (plan 4B, Task 4B-2; R9
// and R10 of the phase's overview; 4B-R8). The title and the season its Play is
// in come together: nothing is shown and then taken back. A TMDB series' season
// is asked for when Play goes on in it, before any other; the one asked for with
// the title is title_first_season_test.dart's. What Play plays is
// play_plan.dart's to say, and play_plan_test.dart's to test.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show HistoryEntry, TmdbNoKey, TmdbOffline, TmdbUnreadable, episodeMarkKey;
import 'package:sky_extensions/sky_extensions.dart' show StremioVideo;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/application/title_shelf.dart';
import 'package:skystream/features/title/application/title_view_state.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

/// The first [count] episodes of season [season] of [tmdbSeries].
List<Episode> _of(int season, [int count = 3]) =>
    tmdbEpisodesAt(1001, season, count);

/// The shelf of a series of [seasons] with [season] open.
Matcher _open(
  List<int> seasons,
  int season,
  List<Episode> episodes, {
  bool loading = false,
  FailureReason? failed,
}) => isShelf(
  episodes,
  seasons: seasons,
  season: season,
  loading: loading,
  failed: failed,
);

void main() {
  /// A page of [loaded] whose title has loaded.
  Future<HeldPage> open(
    LoadedTitle loaded, {
    FakeTitleService? service,
    FakeHistory? history,
    FakeMarks? marks,
  }) => openTmdb(
    service ?? FakeTitleService(),
    loaded,
    history: history,
    marks: marks,
  );

  group('a TMDB series', () {
    test('with nothing watched asks for its first season, and shows it '
        'loading meanwhile', () async {
      final service = FakeTitleService();
      final series = tmdbSeries();
      final page = await open(series, service: service);
      expect(page.load, TitleLoaded(series));
      final first = service.episodeLoads.single;
      expect(first.season, 1);

      first.answer(_of(1));
      await pumpEventQueue();
      expect(page.shelfStates, [
        null,
        _open(const [1, 2], 1, const [], loading: true),
        _open(const [1, 2], 1, _of(1)),
      ]);
      expect(page.shelf!.episodes.map((episode) => episode.url), [
        'tmdb:tv:1001:1:1',
        'tmdb:tv:1001:1:2',
        'tmdb:tv:1001:1:3',
      ]);
      expect(page.plan, PlayThis(_of(1).first));
      expect(service.episodeLoads, hasLength(1));
    });

    test('opens where the person is, asking for that season alone', () async {
      final service = FakeTitleService();
      final series = tmdbSeries(seasons: const [1, 2, 3]);
      final at = _of(3)[1];
      final page = await open(
        series,
        service: service,
        history: FakeHistory(row: rowOf(series.item.url, at)),
      );
      expect(service.episodeLoads.single.season, 3);
      service.episodeLoads.single.answer(_of(3));
      await pumpEventQueue();
      expect(page.shelfStates, [
        null,
        _open(const [1, 2, 3], 3, const [], loading: true),
        _open(const [1, 2, 3], 3, _of(3)),
      ]);
      final plan = page.plan! as PlayThis;
      expect(plan.episode, at);
      expect(plan.resume!.fraction, 0.4);
      expect(service.episodeLoads, hasLength(1));
    });

    test('whose last season watched is over opens at the next, and never '
        'shows the one before', () async {
      final service = FakeTitleService();
      final series = tmdbSeries();
      final page = await open(
        series,
        service: service,
        history: FakeHistory(row: rowOf(series.item.url, _of(1).last, at: 1)),
      );
      service.episodeLoads.single.answer(_of(1));
      await pumpEventQueue();
      expect(page.shelf, isNull);
      expect(service.episodeLoads.last.season, 2);
      service.episodeLoads.last.answer(_of(2));
      await pumpEventQueue();
      expect(page.shelfStates, [
        null,
        _open(const [1, 2], 2, _of(2)),
      ]);
      expect(page.plan, PlayThis(_of(2).first));

      // The season before is here already.
      page.seasons.selectSeason(1);
      expect(page.shelf, _open(const [1, 2], 1, _of(1)));
      expect(service.episodeLoads, hasLength(2));
    });

    // Its own failure, not the title's: before plan 4B the whole page failed.
    test('whose first season fails shows, with why and a Retry of that '
        'season', () async {
      for (final (failure, reason) in const [
        (TmdbOffline(), FailureReason.offline),
        (TmdbUnreadable(), FailureReason.other),
        (TmdbNoKey(), FailureReason.other),
      ]) {
        final service = FakeTitleService();
        final series = tmdbSeries();
        final page = await open(series, service: service);
        service.episodeLoads.single.fail(failure);
        await pumpEventQueue();
        expect(page.load, TitleLoaded(series), reason: '$failure');
        expect(page.shelf, _open(const [1, 2], 1, const [], failed: reason));
        expect(page.plan, const PlayNeedsSeason(1));
        expect(service.episodeLoads, hasLength(1), reason: 'not by itself');

        page.seasons.retrySeason();
        expect(page.shelf, _open(const [1, 2], 1, const [], loading: true));
        expect(service.loads, hasLength(1), reason: 'the title is there');
        service.episodeLoads.last.answer(_of(1));
        await pumpEventQueue();
        expect(page.shelf, _open(const [1, 2], 1, _of(1)));
        expect(page.plan, PlayThis(_of(1).first));
        page.container.dispose();
      }
    });

    test('opens at the season Play goes on in when that one fails', () async {
      final service = FakeTitleService();
      final series = tmdbSeries();
      final page = await open(
        series,
        service: service,
        history: FakeHistory(row: rowOf(series.item.url, _of(1).last, at: 1)),
      );
      service.episodeLoads.last.answer(_of(1));
      await pumpEventQueue();
      service.episodeLoads.last.fail(const TmdbOffline());
      await pumpEventQueue();
      expect(page.shelfStates, [
        null,
        _open(const [1, 2], 2, const [], failed: FailureReason.offline),
      ]);
    });

    test('that was seen to its end opens at the last season, and starts again '
        'at the very first episode', () async {
      final service = FakeTitleService();
      final series = tmdbSeries(seasons: const [1, 2, 3]);
      final url = series.item.url;
      final page = await open(
        series,
        service: service,
        history: FakeHistory(row: rowOf(url, _of(3).last, at: 1)),
        marks: FakeMarks({
          for (final season in [1, 2, 3])
            for (final episode in _of(season))
              episodeMarkKey(url, episode): (watched: true, atMs: 1000),
        }),
      );
      service.episodeLoads.single.answer(_of(3));
      await pumpEventQueue();
      final atItsEnd = _open(const [1, 2, 3], 3, _of(3));
      expect(page.shelf, atItsEnd, reason: 'nobody waits for the first season');
      expect(service.episodeLoads.last.season, 1);
      service.episodeLoads.last.answer(_of(1));
      await pumpEventQueue();
      final plan = PlayThis(_of(1).first, opensAt: _of(3).last);
      expect(page.plan, plan);
      expect(page.shelfStates, [null, atItsEnd]);

      // Another season changes nothing of it.
      page.seasons.selectSeason(2);
      service.episodeLoads.last.answer(_of(2));
      await pumpEventQueue();
      expect(page.plan, plan);
      expect(service.episodeLoads.map((load) => load.season), [3, 1, 2]);
    });

    test('with seasons that have nothing in them comes to an end', () async {
      final service = FakeTitleService();
      final series = tmdbSeries(seasons: const [1, 2, 3]);
      final page = await open(
        series,
        service: service,
        history: FakeHistory(row: rowOf(series.item.url, _of(1).last, at: 1)),
      );
      // Bounded: a plan and a shelf that ask each other would go on for ever.
      for (var round = 0; round < 10; round++) {
        final last = service.episodeLoads.last;
        if (last.answered) break;
        last.answer(last.season == 1 ? _of(1) : const []);
        await pumpEventQueue();
      }
      expect(service.episodeLoads.map((load) => load.season), [1, 2, 3]);
      expect(page.plan, PlayThis(_of(1).first, opensAt: _of(1).last));
      expect(page.shelf, _open(const [1, 2, 3], 1, _of(1)));
    });
  });

  group('once it is open', () {
    /// A page open at season 1, the person in the middle of its last episode.
    Future<(HeldPage, FakeTitleService, FakeHistory)> openAtOne() async {
      final service = FakeTitleService();
      final series = tmdbSeries(seasons: const [1, 2, 3]);
      final history = FakeHistory(row: rowOf(series.item.url, _of(1).last));
      final page = await open(series, service: service, history: history);
      service.episodeLoads.single.answer(_of(1));
      await pumpEventQueue();
      page.shelfStates.clear();
      return (page, service, history);
    }

    HistoryEntry goneOn(HeldPage page) => rowOf(
      (page.load as TitleLoaded).title.item.url,
      _of(2).first,
      time: 2000,
      movedOn: true,
      at: 0,
    );

    test('the season stays when Play goes on in another, which comes beside '
        'it', () async {
      final (page, service, history) = await openAtOne();
      final shown = page.shelf;
      history.row.say(goneOn(page));
      await pumpEventQueue();
      expect(page.plan, const PlayNeedsSeason(2));
      expect(page.shelf, shown);
      expect(service.episodeLoads.last.season, 2);

      service.episodeLoads.last.answer(_of(2));
      await pumpEventQueue();
      expect(page.plan, PlayThis(_of(2).first));
      expect(page.shelfStates, isEmpty, reason: 'nothing moved');

      page.seasons.selectSeason(2);
      expect(page.shelf, _open(const [1, 2, 3], 2, _of(2)));
      expect(service.episodeLoads, hasLength(2), reason: 'it was here');
    });

    test('a failure of the season beside it is said nowhere, and asked again '
        'only by the person', () async {
      final (page, service, history) = await openAtOne();
      final shown = page.shelf;
      history.row.say(goneOn(page));
      await pumpEventQueue();
      service.episodeLoads.last.fail(const TmdbOffline());
      await pumpEventQueue();
      expect(page.plan, const PlayNeedsSeason(2));
      expect(page.shelfStates, isEmpty);
      expect(page.shelf, shown);
      // The place moves on: the same season is needed still.
      history.places.say([
        leftIn((page.load as TitleLoaded).title.item.url, _of(1).last),
      ]);
      await pumpEventQueue();
      expect(service.episodeLoads, hasLength(2));

      page.seasons.selectSeason(2);
      expect(page.shelf, _open(const [1, 2, 3], 2, const [], loading: true));
      expect(service.episodeLoads, hasLength(3));
      service.episodeLoads.last.answer(_of(2));
      await pumpEventQueue();
      expect(page.shelf, _open(const [1, 2, 3], 2, _of(2)));
      expect(page.plan, PlayThis(_of(2).first));
    });

    test('the season Play needs goes on coming while the person looks at '
        'others', () async {
      final (page, service, history) = await openAtOne();
      history.row.say(goneOn(page));
      await pumpEventQueue();
      final second = service.episodeLoads.last;
      page.seasons.selectSeason(3);
      final third = service.episodeLoads.last;
      page.seasons.selectSeason(1);
      expect(third.scope.isCancelled, isTrue);
      expect(second.scope.isCancelled, isFalse);
      second.answer(_of(2));
      await pumpEventQueue();
      expect(page.plan, PlayThis(_of(2).first));
      expect(page.shelf!.season, 1);
    });
  });

  // Most larger series of Stremio's own catalogue have a season 0.
  group('a Stremio series with Specials', () {
    StremioVideo video(int? season, int episode) => StremioVideo(
      id: 'tt1:$season:$episode',
      title: 'S$season E$episode',
      season: season,
      episode: episode,
    );
    final series = stremioLoaded(
      type: 'series',
      videos: [video(0, 1), video(0, 2), video(1, 1), video(1, 2), video(2, 1)],
    );
    final url = series.item.url;
    List<Episode> of(int season) => [
      for (final episode in series.item.episodes!)
        if (episode.season == season) episode,
    ];

    test('has them last, and starts at its first episode', () async {
      final page = await open(series);
      expect(page.plan, PlayThis(of(1).first));
      expect(page.shelf, _open(const [1, 2, 0], 1, of(1)));
      page.seasons.selectSeason(0);
      expect(page.shelf, _open(const [1, 2, 0], 0, of(0)));
    });

    test(
      'goes on in one of them that the history names, and past the last',
      () async {
        final [first, second] = of(0);
        final page = await open(
          series,
          history: FakeHistory(row: rowOf(url, first, at: 1)),
          marks: FakeMarks({
            episodeMarkKey(url, first): (watched: true, atMs: 1000),
          }),
        );
        expect(page.plan, PlayThis(second));
        expect(page.shelf, _open(const [1, 2, 0], 0, of(0)));
        expect(
          page.container.read(page.key.watch)!.markOf(first)!.watched,
          isTrue,
        );
      },
    );

    test('that has nothing else is one season', () async {
      final only = stremioLoaded(
        type: 'series',
        videos: [video(null, 1), video(null, 2)],
      );
      final page = await open(only);
      expect(page.shelf!.seasons, const [1]);
      expect(page.plan, PlayThis(only.item.episodes!.first));
    });
  });

  group('a title whose episodes came with it', () {
    final loaded = loadedTitle(
      episodes: [...episodesOf(3), ...episodesOf(3, season: 2)],
    );
    final url = loaded.item.url;

    test('opens at the season Play is in, in one step', () async {
      final at = episodesOf(3, season: 2)[1];
      final page = await open(
        loaded,
        history: FakeHistory(row: rowOf(url, at)),
      );
      expect(page.shelfStates, [
        null,
        _open(const [1, 2], 2, episodesOf(3, season: 2)),
      ]);
      expect((page.plan! as PlayThis).episode, at);
    });

    // R10, case 4: all of it has been seen. Play starts over, and a new
    // episode will show where the page opens.
    test('opens at its last season when all of it was watched', () async {
      final all = loaded.item.episodes!;
      final page = await open(
        loaded,
        marks: FakeMarks({
          for (final episode in all)
            episodeMarkKey(url, episode): (watched: true, atMs: 1000),
        }),
      );
      expect(page.plan, PlayThis(all.first, opensAt: all.last));
      expect(page.shelf!.season, 2);
    });

    test('shows nothing until every store has answered', () async {
      final at = episodesOf(3, season: 2)[1];
      for (final late in ['row', 'places', 'marks']) {
        final history = FakeHistory(row: rowOf(url, at));
        final marks = FakeMarks();
        final held = {
          'row': history.row,
          'places': history.places,
          'marks': marks.said,
        }[late]!..hold();
        final page = await open(loaded, history: history, marks: marks);
        expect(page.load, isA<TitleLoaded>(), reason: late);
        expect(page.plan, isNull, reason: late);
        expect(page.shelf, isNull, reason: late);
        held.letGo();
        await pumpEventQueue();
        expect(page.shelf!.season, 2, reason: late);
        expect(page.shelfStates, hasLength(2), reason: late);
        page.container.dispose();
      }
    });
  });

  test('a film resumes at its place, a live channel never does, and an '
      'AniList title has nothing to play', () async {
    final film = skyLoaded();
    var page = await open(
      film,
      history: FakeHistory(row: rowOf(film.item.url, null)),
    );
    expect((page.plan! as PlayThis).resume!.fraction, 0.4);
    expect(page.shelf, const TitleShelfState(TitleKind.film));

    final channel = skyLoaded(
      type: MultimediaContentType.livestream,
      episodes: episodesAt('https://site.test', 2),
    );
    page = await open(
      channel,
      history: FakeHistory(row: rowOf(channel.item.url, null)),
    );
    // Its own first entry, by the request (`SourcesRequest.videoUrl`).
    expect(page.plan, const PlayThis(null));

    page = await open(aniListLoaded());
    expect(page.plan, const PlayNothing());
    expect(page.shelf!.seasons, isEmpty);
  });
}
