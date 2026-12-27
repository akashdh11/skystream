// What the player is handed of a TMDB series besides the episode it plays
// (plan 4D, Task 4D-10; 4D-R15): the season being played and the next one, aired
// episodes only, and whether the series goes on after them. With that, Next, the
// end of an episode and the player's own list work as in a provider's series;
// the links come from `EpisodeLinks`.
//
// The last tests go from the page to the launch, with the player faked at the
// navigator and TMDB at the title service. Every address is synthetic.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadedCopy;
import 'package:skystream/common/extensions/sources_request.dart'
    show SourcesRequest;
import 'package:skystream/common/extensions/title_kind.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/sources/episode_links.dart'
    show episodeLinksProvider;
import 'package:skystream/features/player/domain/episode_navigator.dart';
import 'package:skystream/features/title/application/title_handover.dart';
import 'package:skystream/features/title/application/title_seasons.dart';

import '../../support/fake_episode_links.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/page_support.dart';
import 'support/play_fakes.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

final _now = DateTime(2026, 6, 15, 12);

/// [count] episodes of [season], of which those from [unairedFrom] on air next
/// year.
List<Episode> _season(int season, int count, {int? unairedFrom}) => [
  for (final episode in tmdbEpisodesAt(1001, season, count))
    if (unairedFrom != null && episode.episode >= unairedFrom)
      Episode(
        name: episode.name,
        url: episode.url,
        season: season,
        episode: episode.episode,
        airDate: '2027-01-01',
      )
    else
      episode,
];

/// The series of [numbers], with the seasons of [here] on its page.
TitleSeasonsState _seasons(List<int> numbers, Map<int, List<Episode>> here) =>
    TitleSeasonsState(
      tmdbSeries(seasons: numbers),
      TitleKind.series,
      numbers: numbers,
      here: here,
    );

/// The addresses of [handed]'s episodes, as `S1E2`.
List<String> _names(HandedEpisodes? handed) => [
  for (final episode in handed!.episodes)
    'S${episode.season}E${episode.episode}',
];

void main() {
  HandedEpisodes? of(TitleSeasonsState seasons, Episode played) =>
      handedEpisodesOf(seasons, played, now: _now);

  test(
    'the season being played and the next one, at the addresses the page has '
    'them by, and not those after',
    () {
      final one = _season(1, 2);
      final two = _season(2, 2);
      final handed = of(
        _seasons([1, 2, 3], {1: one, 2: two, 3: _season(3, 1)}),
        one.first,
      )!;
      expect(handed.episodes, [...one, ...two]);
      expect(handed.episodes.last.url, 'tmdb:tv:1001:2:2');
      expect(handed.moreEpisodes, isTrue, reason: 'season 3 has aired');
    },
  );

  test('what has not aired is left out, but for the one that is played', () {
    final one = _season(1, 4, unairedFrom: 3);
    final seasons = _seasons([1], {1: one});
    expect(_names(of(seasons, one.first)), ['S1E1', 'S1E2']);
    expect(_names(of(seasons, one.last)), ['S1E1', 'S1E2', 'S1E4']);
  });

  test('the series goes on when something has aired after what is handed over, '
      'or when nobody knows', () {
    final one = _season(1, 2);
    for (final (numbers, here, goesOn, why) in [
      ([1], {1: one}, false, 'its only season'),
      ([1, 2], {1: one, 2: _season(2, 2)}, false, 'both are handed over'),
      ([1, 2], {1: one}, true, 'the next one is not here'),
      ([1, 2], {1: one, 2: _season(2, 2, unairedFrom: 1)}, false, 'announced'),
      ([1, 2, 3], {1: one, 2: _season(2, 2)}, true, 'the third is not here'),
      (
        [1, 2, 3],
        {1: one, 2: _season(2, 2), 3: _season(3, 1, unairedFrom: 1)},
        false,
        'the third is announced',
      ),
      ([1, 0], {1: one}, false, 'the Specials are no next season'),
    ]) {
      final handed = of(_seasons(numbers, here), one.first)!;
      expect(handed.moreEpisodes, goesOn, reason: why);
    }
  });

  test('the next season is the next that there is, and never the Specials', () {
    final four = _season(4, 1);
    final here = {1: _season(1, 1), 4: four, 0: _season(0, 2)};
    final seasons = _seasons([1, 4, 0], here);
    expect(_names(of(seasons, here[1]!.first)), ['S1E1', 'S4E1']);
    expect(_names(of(seasons, four.first)), ['S4E1']);
  });

  test('a Special has no next season, and the series is not over with the '
      'last one', () {
    final specials = _season(0, 2);
    final handed = of(
      _seasons([1, 0], {0: specials, 1: _season(1, 1)}),
      specials.last,
    )!;
    expect(_names(handed), ['S0E1', 'S0E2']);
    expect(handed.moreEpisodes, isTrue);
  });

  test('nothing while the season being played is not here, and for a title '
      "that isn't TMDB's", () {
    final one = _season(1, 2);
    expect(of(_seasons([1, 2], {2: _season(2, 2)}), one.first), isNull);
    final provider = TitleSeasonsState(
      skyLoaded(episodes: one, type: MultimediaContentType.series),
      TitleKind.series,
      numbers: const [1],
      here: {1: one},
    );
    expect(of(provider, one.first), isNull);
    expect(seasonToHaveReady(provider, one.first), isNull);
  });

  test('the season after the one that Play is in is to be ready, then the one '
      'after the open one', () {
    final one = _season(1, 5);
    TitleSeasonsState at(Map<int, List<Episode>> here) =>
        _seasons([1, 2, 3, 4, 0], here);
    final first = one.first;
    expect(seasonToHaveReady(at({1: one}), first, open: 1), 2);
    expect(seasonToHaveReady(at({1: one}), one.last, open: 1), 2);
    final two = _season(2, 1);
    expect(seasonToHaveReady(at({1: one, 2: two}), first, open: 1), isNull);
    // Season 3 was opened, and its episodes can be pressed.
    final three = _season(3, 1);
    expect(seasonToHaveReady(at({1: one, 3: three}), first, open: 3), 2);
    expect(
      seasonToHaveReady(at({1: one, 2: two, 3: three}), first, open: 3),
      4,
    );
    // It is still on its way.
    expect(seasonToHaveReady(at({1: one, 2: two}), first, open: 3), isNull);
    // Nothing comes after the Specials, nor after the last season.
    final special = _season(0, 1);
    expect(seasonToHaveReady(at({0: special}), special.first, open: 0), isNull);
    final four = _season(4, 1);
    expect(seasonToHaveReady(at({4: four}), four.first, open: 4), isNull);
  });

  group('from the page', () {
    /// The page of a series of [numbers] whose player is [navigator], its first
    /// season here with [first] episodes, and its TMDB.
    Future<(HeldPage, FakeTitleService)> open(
      FakeNavigator navigator, {
      List<int> numbers = const [1, 2],
      int first = 3,
      bool findsLinks = true,
    }) async {
      final page = await loadedPage(
        tmdbSeries(seasons: numbers),
        config: debridOff,
        service: FakeDebridService(),
        navigator: navigator,
        more: [
          if (findsLinks)
            episodeLinksProvider.overrideWithValue(FakeEpisodeLinks()),
        ],
      );
      final service =
          page.container.read(titleServiceProvider) as FakeTitleService;
      service.episodeLoads.single.answer(_season(1, first));
      await pumpEventQueue();
      return (page, service);
    }

    /// Plays [episode] by a source picked in the panel.
    Future<PlayerLaunch> play(
      HeldPage page,
      FakeNavigator navigator,
      Episode episode,
    ) async {
      final shown = linksOf([firstStream]);
      await page.launch.play(
        SourcesRequest(title: tmdbSeries(), episode: episode),
        pickOf(shown.single, shown),
        prompts: const NoPrompts(),
      );
      return navigator.launches.last;
    }

    test('the next season is asked for, and goes to the player, whose Next '
        'goes on into it', () async {
      final navigator = FakeNavigator();
      final (page, service) = await open(navigator);
      expect(service.episodeLoads.map((load) => load.season), [1, 2]);
      service.episodeLoads.last.answer(_season(2, 2));
      await pumpEventQueue();
      final last = _season(1, 3).last;
      final launch = await play(page, navigator, last);
      expect(launch.item.episodes, [..._season(1, 3), ..._season(2, 2)]);
      expect(launch.moreEpisodes, isFalse);
      expect((launch.videoUrl, launch.episode), (last.url, last));
      expect(launch.preloadedStreams, hasLength(1));
      final next = nextEpisodeFor(
        item: launch.item,
        current: launch.episode,
        videoUrl: launch.videoUrl,
        moreEpisodes: launch.moreEpisodes,
      );
      expect(next.next?.url, 'tmdb:tv:1001:2:1');
    });

    test('a saved episode has the same list: its Next is there too', () async {
      final navigator = FakeNavigator();
      final (page, service) = await open(navigator);
      service.episodeLoads.last.answer(_season(2, 2));
      await pumpEventQueue();
      final played = _season(1, 3).first;
      await page.launch.playCopy(
        SourcesRequest(title: tmdbSeries(), episode: played),
        const DownloadedCopy(path: '/films/one.mkv'),
        sourceName: 'Downloaded',
        prompts: const NoPrompts(),
      );
      final launch = navigator.launches.single;
      expect(launch.preloadedStreams!.single.url, '/films/one.mkv');
      expect(launch.item.episodes, [..._season(1, 3), ..._season(2, 2)]);
      expect((launch.videoUrl, launch.episode), (played.url, played));
      final next = nextEpisodeFor(
        item: launch.item,
        current: launch.episode,
        videoUrl: launch.videoUrl,
        moreEpisodes: launch.moreEpisodes,
      );
      expect(next.next?.url, 'tmdb:tv:1001:1:2');
    });

    test('a saved episode at the end of what is here says that the series goes '
        'on', () async {
      final navigator = FakeNavigator();
      final (page, _) = await open(navigator);
      await page.launch.playCopy(
        SourcesRequest(title: tmdbSeries(), episode: _season(1, 3).last),
        const DownloadedCopy(path: '/films/three.mkv'),
        sourceName: 'Downloaded',
        prompts: const NoPrompts(),
      );
      expect(navigator.launches.single.moreEpisodes, isTrue);
    });

    test('a press waits for nothing: without the next season the player is '
        'told that the series goes on', () async {
      final navigator = FakeNavigator();
      final (page, service) = await open(navigator);
      final launch = await play(page, navigator, _season(1, 3).last);
      expect(service.episodeLoads.last.answered, isFalse);
      expect(launch.item.episodes, _season(1, 3));
      expect(launch.moreEpisodes, isTrue);
    });

    test(
      'a next season that failed is not asked for by itself again',
      () async {
        final (_, service) = await open(FakeNavigator());
        service.episodeLoads.last.fail(StateError('no season'));
        await pumpEventQueue();
        expect(service.episodeLoads, hasLength(2));
      },
    );

    test('it is asked for at the first episode of a long season too: the '
        "player's list is made once", () async {
      final (_, service) = await open(FakeNavigator(), first: 8);
      expect(service.episodeLoads.map((load) => load.season), [1, 2]);
    });

    test('where nobody finds other links, it is as before: no list, and no '
        'other season', () async {
      final navigator = FakeNavigator();
      final (page, service) = await open(navigator, findsLinks: false);
      expect(service.episodeLoads, hasLength(1));
      final launch = await play(page, navigator, _season(1, 3).first);
      expect(launch.item.episodes, isNull);
      expect(launch.moreEpisodes, isFalse);
    });
  });
}
