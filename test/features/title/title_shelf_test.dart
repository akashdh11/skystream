// A title page's seasons and episodes (plan 2J, Task 2J-8; Ruling 2J-7), and
// what kind of title it is.
//
// Plan 4B (Task 4B-1; 4B-R1 and 4B-R2): each page has a season of its own open,
// also when two pages show one title. Episodes with equal numbers, or none,
// keep the order they were sent in. A live channel has no episodes, whatever
// its provider sent.
//
// Plan 3K (Task 3K-4b; Rulings 3K-13 and 3K-15; Review Focus 2 and 3): a TMDB
// title is a film or a series by its kind alone. A season after the first is
// asked when it is picked, one at a time under a scope of its own, kept for the
// page's life, and an answer lands only while its ask is the page's latest, not
// merely while its season is shown. A season that fails says why, and
// retrySeason asks it again; a kept season picked after it shows its rows, not
// the failure (Ruling 3K-33: the 3K-4b review's m1 to m3). The fake service
// answers each season's ask as the test says (FakeEpisodesLoad).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show
        MetadataCancelled,
        TmdbNoKey,
        TmdbNotFound,
        TmdbOffline,
        TmdbRateLimited,
        TmdbRefused,
        TmdbUnreadable;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/features/title/application/title_page_key.dart';
import 'package:skystream/features/title/application/title_shelf.dart';
import 'package:skystream/features/title/application/title_view_state.dart';

import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

/// A ready SkyStream base provider, and its title.
final _entry = skyEntry('com.example.plugin');
final _title = titleOf(_entry);

/// The shelf of a series of [seasons] with [season] open.
Matcher _series(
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
  test('two or more episodes are a series; one or none a film', () async {
    for (final (count, kind) in [
      (0, TitleKind.film),
      (1, TitleKind.film),
      (2, TitleKind.series),
      (3, TitleKind.series),
    ]) {
      final service = FakeTitleService();
      final views = viewStream();
      final page = openPageOf(_title, service, views);
      await give(views, viewOf([_entry]));
      service.loads.single.answer(loadedTitle(episodes: episodesOf(count)));
      await pumpEventQueue();
      final shelf = page.shelf!;
      expect(shelf.kind, kind, reason: '$count episodes');
      expect(shelf.episodes, hasLength(count), reason: '$count episodes');
      page.container.dispose();
    }
  });

  test('chips only with two or more seasons; season 0 counts as 1', () async {
    Future<HeldPage> loadedWith(List<Episode> episodes) async {
      final service = FakeTitleService();
      final views = viewStream();
      final page = openPageOf(_title, service, views);
      await give(views, viewOf([_entry]));
      service.loads.single.answer(loadedTitle(episodes: episodes));
      await pumpEventQueue();
      return page;
    }

    Episode episode(int season, int number) => Episode(
      name: 'S$season E$number',
      url: 'https://site.test/s${season}e$number',
      season: season,
      episode: number,
    );

    // Seasons 0, -1 and 1 are one season: no chips, and every episode
    // listed, in the title's order (the item keeps its episodes by season,
    // then number).
    final loaded = await loadedWith([
      episode(1, 3),
      episode(0, 1),
      episode(-1, 2),
    ]);
    final one = loaded.shelf!;
    expect(one.seasons, [1]);
    expect(one.season, 1);
    expect(one.episodes, (loaded.load as TitleLoaded).title.item.episodes);
    expect(one.episodes.map((e) => (e.season, e.episode)), [
      (-1, 2),
      (0, 1),
      (1, 3),
    ]);
    expect(one.kind, TitleKind.series);

    // Seasons 1 and 2: two chips, the first shown.
    final page = await loadedWith([
      ...episodesOf(1),
      ...episodesOf(2, season: 2),
    ]);
    final two = page.shelf!;
    expect(two.seasons, [1, 2]);
    expect(two.season, 1);
    expect(two.episodes, episodesOf(1));

    page.seasons.selectSeason(2);
    final second = page.shelf!;
    expect(second.season, 2);
    expect(second.episodes, episodesOf(2, season: 2));
    expect(second.seasons, [1, 2]);

    // A season it hasn't changes nothing.
    page.seasons.selectSeason(3);
    expect(page.shelf, second);
  });

  // -- The order of episodes, and live channels (plan 4B, 4B-R2) ------------

  test('40 episodes sent without numbers are listed in the order they were '
      'sent, though the title was copied on its way', () async {
    final sent = [for (var i = 1; i <= 40; i++) 'Part $i'];
    final service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(_title, service, views);
    await give(views, viewOf([_entry]));
    var item = loadedTitle(
      episodes: [for (final name in sent) Episode(name: name, url: name)],
    ).item;
    for (var copy = 0; copy < 5; copy++) {
      item = item.copyWith(description: 'Copy $copy');
    }
    service.loads.single.answer(
      LoadedTitle(item, ProviderOrigin(plugin: _entry.plugin)),
    );
    await pumpEventQueue();
    final shelf = page.shelf!;
    expect(shelf.kind, TitleKind.series);
    expect(shelf.seasons, [1]);
    expect([for (final episode in shelf.episodes) episode.name], sent.take(20));
    page.seasons.openNext();
    expect([
      for (final episode in page.shelf!.episodes) episode.name,
    ], sent.skip(20));
  });

  test('a live channel has no seasons; it lists what its provider sent when '
      'there is a choice', () async {
    for (final count in [0, 1, 3]) {
      final service = FakeTitleService();
      final channel = skyLoaded(
        type: MultimediaContentType.livestream,
        episodes: episodesAt('https://site.test', count),
      );
      final (:target, :view) = targetOf(channel);
      final views = viewStream();
      final page = openPageOf(target, service, views);
      await give(views, view);
      service.loads.single.answer(channel);
      await pumpEventQueue();
      expect(
        page.shelf,
        isShelf(
          kind: TitleKind.live,
          count < 2 ? const [] : channel.item.episodes!,
        ),
        reason: '$count entries',
      );
      page.container.dispose();
    }
  });

  // -- One page's own (plan 4B, 4B-R1) --------------------------------------

  test('two pages of one title each have their own season open', () async {
    final service = FakeTitleService();
    final views = viewStream();
    final under = openPageOf(_title, service, views, route: 'route 1');
    final over = HeldPage(under.container, TitlePageKey(_title, 'route 2'));
    await give(views, viewOf([_entry]));
    expect(service.loads, hasLength(2), reason: 'a load each');
    final title = loadedTitle(
      episodes: [...episodesOf(3), ...episodesOf(2, season: 2)],
    );
    for (final load in service.loads) {
      load.answer(title);
    }
    await pumpEventQueue();
    under.seasons.selectSeason(2);
    expect(under.shelf, _series(const [1, 2], 2, episodesOf(2, season: 2)));
    expect(over.shelf, _series(const [1, 2], 1, episodesOf(3)));

    // The page over it goes: the one under it keeps its season.
    over.close();
    await pumpEventQueue();
    expect(under.shelf!.season, 2);
  });

  test('a title loaded anew starts over at its first season: the seasons kept '
      'go, and so does the ask in flight', () async {
    final service = FakeTitleService();
    final series = tmdbSeries(seasons: const [1, 2, 3]);
    final page = await openTmdb(
      service,
      series,
      firstSeason: tmdbEpisodesAt(1001, 1, 3),
    );
    page.seasons.selectSeason(2);
    service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 2, 3));
    await pumpEventQueue();
    page.seasons.selectSeason(3);
    final asked = service.episodeLoads.last;

    page.container.invalidate(page.key.load);
    await pumpEventQueue();
    expect(page.shelf, isNull, reason: 'nothing until the title is there');
    expect(asked.scope.isCancelled, isTrue);
    asked.answer(tmdbEpisodesAt(1001, 3, 3));
    service.loads.last.answer(series);
    await pumpEventQueue();
    service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 1, 2));
    await pumpEventQueue();
    expect(page.shelf, _series(const [1, 2, 3], 1, tmdbEpisodesAt(1001, 1, 2)));
    final asks = service.episodeLoads.length;
    page.seasons.selectSeason(2);
    expect(page.shelf, _series(const [1, 2, 3], 2, const [], loading: true));
    expect(service.episodeLoads, hasLength(asks + 1), reason: 'asked again');
  });

  // -- A TMDB series' seasons (plan 3K, Task 3K-4b) -------------------------

  // Ruling 3K-13: a TMDB title is a film by its kind, never by how many
  // episodes it has, which its item never holds.
  test('a TMDB film loads as a film, with no seasons, and asks for no '
      'episode', () async {
    final service = FakeTitleService();
    final film = tmdbLoaded();
    final page = await openTmdb(service, film);
    expect(page.shelf, const TitleShelfState(TitleKind.film));
    expect(service.episodeLoads, isEmpty);
    // Nothing it is asked asks a season either.
    page.seasons
      ..selectSeason(1)
      ..retrySeason();
    expect(service.episodeLoads, isEmpty);
    expect(page.shelf, const TitleShelfState(TitleKind.film));
  });

  // The dispatch's rule (the 3K-2 review's risk 7): no TMDB series is a
  // film, one whose seasons all drop included. It has no Play.
  test('a TMDB series with no season to list loads with none, and asks for '
      'none', () async {
    final service = FakeTitleService();
    final series = tmdbSeries(seasons: const []);
    final page = await openTmdb(service, series);
    expect(
      page.shelf,
      _series(const [], 1, const []),
      reason: 'a series, with no season, no episode, and so no Play',
    );
    // The one asked for with the title (plan 4D, 4D-R3), which isn't one of its.
    final first = service.episodeLoads.single;
    expect(first.scope.isCancelled, isTrue);
    page.seasons
      ..selectSeason(1)
      ..retrySeason();
    expect(service.episodeLoads, [first]);
    expect(page.shelfStates.nonNulls, hasLength(1));
  });

  // Ruling 3K-15: kept for the page's life, by season.
  test('another season loads when picked, and one picked before shows at '
      'once', () async {
    final service = FakeTitleService();
    final series = tmdbSeries();
    final page = await openTmdb(
      service,
      series,
      firstSeason: tmdbEpisodesAt(1001, 1, 3),
    );
    page.seasons.selectSeason(2);
    expect(page.shelf, _series(const [1, 2], 2, const [], loading: true));
    expect(service.episodeLoads, hasLength(2));
    final second = service.episodeLoads.last;
    expect(second.season, 2);
    expect(second.title, series);
    expect(
      second.scope,
      isNot(same(service.loads.single.scope)),
      reason: 'a scope of its own',
    );
    expect(second.scope.isCancelled, isFalse);

    second.answer(tmdbEpisodesAt(1001, 2, 3));
    await pumpEventQueue();
    expect(page.shelf, _series(const [1, 2], 2, tmdbEpisodesAt(1001, 2, 3)));

    // Each again at once, asking nothing.
    page.seasons.selectSeason(1);
    expect(page.shelf, _series(const [1, 2], 1, tmdbEpisodesAt(1001, 1, 3)));
    page.seasons.selectSeason(2);
    expect(page.shelf, _series(const [1, 2], 2, tmdbEpisodesAt(1001, 2, 3)));
    expect(service.episodeLoads, hasLength(2));

    // A season it hasn't changes nothing.
    page.seasons.selectSeason(3);
    expect(page.shelf!.season, 2);
    expect(service.episodeLoads, hasLength(2));
  });

  // Review Focus 3: one season's ask at a time.
  test('a season picked while another loads cancels it, and its answer '
      'never lands', () async {
    final service = FakeTitleService();
    final series = tmdbSeries(seasons: const [1, 2, 3]);
    final page = await openTmdb(
      service,
      series,
      firstSeason: tmdbEpisodesAt(1001, 1, 3),
    );
    TitleShelfState shown() => page.shelf!;
    Matcher showing(int season, List<Episode> episodes) =>
        _series(const [1, 2, 3], season, episodes);
    page.seasons.selectSeason(2);
    final second = service.episodeLoads.last;
    page.seasons.selectSeason(3);
    expect(second.scope.isCancelled, isTrue, reason: 'season 2 is no longer');
    final third = service.episodeLoads.last;
    expect(third.season, 3);
    expect(third.scope.isCancelled, isFalse);
    final loading3 = _series(const [1, 2, 3], 3, const [], loading: true);
    expect(shown(), loading3);

    // Season 2's late answer leaves season 3 loading, and season 3's shows.
    second.answer(tmdbEpisodesAt(1001, 2, 3));
    await pumpEventQueue();
    expect(shown(), loading3);
    third.answer(tmdbEpisodesAt(1001, 3, 2));
    await pumpEventQueue();
    expect(shown(), showing(3, tmdbEpisodesAt(1001, 3, 2)));

    // Out of order: season 2 again, asked again since its answer never
    // landed, then season 1, kept, at once; season 2's answer comes late.
    page.seasons.selectSeason(2);
    final again = service.episodeLoads.last;
    expect(again.season, 2);
    page.seasons.selectSeason(1);
    expect(again.scope.isCancelled, isTrue);
    expect(shown(), showing(1, tmdbEpisodesAt(1001, 1, 3)));
    again.answer(tmdbEpisodesAt(1001, 2, 3));
    await pumpEventQueue();
    expect(shown(), showing(1, tmdbEpisodesAt(1001, 1, 3)));

    // A cancelled ask's own end, as the client throws it, lands nowhere
    // either: no failure shows.
    page.seasons.selectSeason(2);
    final last = service.episodeLoads.last;
    page.seasons.selectSeason(3);
    expect(last.scope.isCancelled, isTrue);
    last.fail(const MetadataCancelled());
    await pumpEventQueue();
    expect(shown(), showing(3, tmdbEpisodesAt(1001, 3, 2)));
    expect(service.episodeLoads, hasLength(5));

    // Season 2, then 1, kept, then 2 again, on a page of its own each time
    // (the 3K-4b review's m2): the first ask of 2 ends late, in its cancel
    // while the second still loads, or in a failure once the second has
    // landed. Its season is the one shown either way, and its end lands
    // nowhere: an answer lands only while its ask is the page's latest.
    for (final secondLandsFirst in [false, true]) {
      final round = FakeTitleService();
      final twoSeasons = tmdbSeries();
      final other = await openTmdb(
        round,
        twoSeasons,
        firstSeason: tmdbEpisodesAt(1001, 1, 3),
      );
      TitleShelfState roundShown() => other.shelf!;
      final roundPage = other.seasons..selectSeason(2);
      final firstAsk = round.episodeLoads.last;
      roundPage
        ..selectSeason(1)
        ..selectSeason(2);
      final secondAsk = round.episodeLoads.last;
      expect(secondAsk, isNot(same(firstAsk)));
      expect(firstAsk.scope.isCancelled, isTrue);
      final loading2 = _series(const [1, 2], 2, const [], loading: true);
      final landed2 = _series(const [1, 2], 2, tmdbEpisodesAt(1001, 2, 3));
      expect(roundShown(), loading2);
      if (secondLandsFirst) {
        secondAsk.answer(tmdbEpisodesAt(1001, 2, 3));
        await pumpEventQueue();
        expect(roundShown(), landed2);
        firstAsk.fail(const TmdbOffline());
        await pumpEventQueue();
        expect(roundShown(), landed2, reason: 'the first ask failed late');
      } else {
        firstAsk.fail(const MetadataCancelled());
        await pumpEventQueue();
        expect(
          roundShown(),
          loading2,
          reason: "the first ask's cancel ended late",
        );
        secondAsk.answer(tmdbEpisodesAt(1001, 2, 3));
        await pumpEventQueue();
        expect(roundShown(), landed2);
      }
      expect(round.episodeLoads, hasLength(3), reason: '$secondLandsFirst');
      other.container.dispose();
    }
  });

  // Ruling 3K-15: TmdbOffline says it couldn't connect; Retry asks the
  // season shown, and nothing in any other state.
  test('a season that fails says why, and retrySeason asks it again', () async {
    final service = FakeTitleService();
    final series = tmdbSeries();
    final (:target, :view) = targetOf(series);
    final views = viewStream();
    final page = openPageOf(target, service, views);
    page.seasons.retrySeason();
    await give(views, view);
    page.seasons.retrySeason();
    expect(page.load, const TitleLoading(name: 'Stand-in Series 1001'));
    expect(page.shelf, isNull);
    service.loads.single.answer(series);
    await pumpEventQueue();
    page.seasons.retrySeason();
    expect(service.episodeLoads, hasLength(1), reason: 'loading asks no more');
    service.episodeLoads.single.answer(tmdbEpisodesAt(1001, 1, 3));
    await pumpEventQueue();
    final loaded = page.shelf;
    page.seasons.retrySeason();
    expect(page.shelf, loaded, reason: 'nothing failed');
    expect(service.episodeLoads, hasLength(1));

    page.seasons.selectSeason(2);
    page.seasons.retrySeason();
    expect(service.episodeLoads, hasLength(2), reason: 'it still loads');
    final failing = service.episodeLoads.last..fail(const TmdbOffline());
    await pumpEventQueue();
    expect(
      page.shelf,
      _series(const [1, 2], 2, const [], failed: FailureReason.offline),
    );

    page.seasons.retrySeason();
    expect(page.shelf, _series(const [1, 2], 2, const [], loading: true));
    expect(service.episodeLoads, hasLength(3));
    final retried = service.episodeLoads.last;
    expect(retried.season, 2);
    expect(retried.scope, isNot(same(failing.scope)));
    retried.answer(tmdbEpisodesAt(1001, 2, 3));
    await pumpEventQueue();
    expect(page.shelf, _series(const [1, 2], 2, tmdbEpisodesAt(1001, 2, 3)));
  });

  test('any other failure of a season is said as other', () async {
    final service = FakeTitleService();
    final series = tmdbSeries();
    final page = await openTmdb(
      service,
      series,
      firstSeason: tmdbEpisodesAt(1001, 1, 3),
    );
    page.seasons.selectSeason(2);
    for (final failure in <Object>[
      const TmdbNoKey(),
      const TmdbRefused(),
      const TmdbNotFound(),
      const TmdbRateLimited(retryAfter: Duration(seconds: 2)),
      const TmdbUnreadable(),
      // A cancel the page did not ask for. None is known, since only the
      // page's own scopes cancel its calls; one would be said as other.
      const MetadataCancelled(),
      StateError('the client threw'),
    ]) {
      service.episodeLoads.last.fail(failure);
      await pumpEventQueue();
      expect(
        page.shelf,
        _series(const [1, 2], 2, const [], failed: FailureReason.other),
        reason: '$failure',
      );
      page.seasons.retrySeason();
    }
  });

  // Ruling 3K-15 (the 3K-4b review's m3): a season's failure is that
  // season's alone. A kept season picked after it shows its rows, with no
  // failure, so no Retry stands in their place to ask it again for nothing.
  test('a kept season picked after another failed shows its episodes, not '
      'the failure', () async {
    final service = FakeTitleService();
    final series = tmdbSeries();
    final page = await openTmdb(
      service,
      series,
      firstSeason: tmdbEpisodesAt(1001, 1, 3),
    );
    page.seasons.selectSeason(2);
    service.episodeLoads.last.fail(const TmdbOffline());
    await pumpEventQueue();
    expect(
      page.shelf,
      _series(const [1, 2], 2, const [], failed: FailureReason.offline),
    );

    page.seasons.selectSeason(1);
    expect(page.shelf, _series(const [1, 2], 1, tmdbEpisodesAt(1001, 1, 3)));
    expect(service.episodeLoads, hasLength(2), reason: 'season 1 is kept');
  });

  // Ruling 3K-13 (the 3K-4b review's m1): equal, hashed and said by whether
  // its season loads, or failed and why, by hand (Ruling 2J-11). The screen
  // hears a state only when it is unequal to the last, so a season that
  // lands with no episode must differ from the same season loading.
  test('a loaded title is equal, hashed and said by its season loading or '
      'failed', () {
    TitleShelfState at({bool loading = false, FailureReason? failed}) =>
        TitleShelfState(
          TitleKind.series,
          seasons: const [1, 2],
          season: 2,
          loading: loading,
          failed: failed,
        );
    const offline = FailureReason.offline;
    expect(at(loading: true), at(loading: true));
    expect(at(loading: true).hashCode, at(loading: true).hashCode);
    expect(at(failed: offline), at(failed: offline));
    expect(at(failed: offline).hashCode, at(failed: offline).hashCode);

    expect(at(loading: true), isNot(at()));
    expect(at(failed: offline), isNot(at()));
    expect(at(failed: offline), isNot(at(failed: FailureReason.other)));
    expect(at(loading: true), isNot(at(failed: FailureReason.other)));
    expect(at(loading: true).hashCode, isNot(at().hashCode));
    expect(at(failed: offline).hashCode, isNot(at().hashCode));

    const none = ', 0 of 0 episodes, range 0';
    expect('${at(loading: true)}', endsWith('$none, loading)'));
    expect('${at(failed: offline)}', endsWith('$none, failed: offline)'));
    expect('${at()}', endsWith('$none)'));
  });

  // Review Focus 3: a page popped while a season loads.
  test("a page that goes cancels its season's ask", () async {
    // Its first season's, under the load's scope.
    final series = tmdbSeries();
    final (:target, :view) = targetOf(series);
    final service = FakeTitleService();
    final container = ProviderContainer.test(
      overrides: titleOverrides(service: service, views: Stream.value(view)),
    );
    HeldPage open() => HeldPage(container, TitlePageKey(target, 'the route'));
    var page = open();
    await pumpEventQueue();
    service.loads.single.answer(series);
    await pumpEventQueue();
    final first = service.episodeLoads.single;
    expect(first.scope.isCancelled, isFalse);
    page.close();
    await pumpEventQueue();
    expect(first.scope.isCancelled, isTrue);
    // A late answer lands nowhere, and throws nothing.
    first.answer(tmdbEpisodesAt(1001, 1, 3));
    await pumpEventQueue();

    // A season picked, under its own scope.
    page = open();
    await pumpEventQueue();
    service.loads.last.answer(series);
    await pumpEventQueue();
    service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 1, 3));
    await pumpEventQueue();
    page.seasons.selectSeason(2);
    final picked = service.episodeLoads.last;
    expect(picked.season, 2);
    expect(picked.scope.isCancelled, isFalse);
    page.close();
    await pumpEventQueue();
    expect(picked.scope.isCancelled, isTrue);
    picked.answer(tmdbEpisodesAt(1001, 2, 3));
    await pumpEventQueue();

    // A page that goes while its title loads asks for no season when the
    // late answer comes.
    page = open();
    await pumpEventQueue();
    final loads = service.episodeLoads.length;
    page.close();
    await pumpEventQueue();
    service.loads.last.answer(series);
    await pumpEventQueue();
    expect(service.episodeLoads, hasLength(loads));
    container.dispose();
  });
}
