// Batch 2, part C: when a page asks TMDB for the scores of an extension's episodes.
// Which season it is and which scores fit is episode_scores_test.dart's; how a card
// takes one is episode_late_score_test.dart's.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:sky_data/sky_data.dart' show TmdbEpisode, TmdbOffline;
import 'package:skystream/common/extensions/adult_plugins.dart' show AdultCheck;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart';
import 'package:skystream/common/extensions/tmdb_addition.dart';
import 'package:skystream/common/metadata/title_ids.dart';
import 'package:skystream/features/title/domain/episode_scores.dart';

import '../../app/support/test_preferences.dart';
import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

/// What TMDB has of a show of two seasons, three episodes each.
final _added = TmdbAddition(
  facts: TitleFacts(
    source: const TmdbSource(),
    seasons: [
      SeasonFacts(1, episodeCount: 3, airDate: DateTime.utc(2021)),
      SeasonFacts(2, episodeCount: 3, airDate: DateTime.utc(2022)),
    ],
  ),
  ids: const TitleIds(tmdbId: 7),
);

LoadedTitle _show({double? rating}) => loadedTitle(
  episodes: [
    for (final season in [1, 2])
      for (final episode in episodesOf(3, season: season))
        Episode(
          name: episode.name,
          url: episode.url,
          season: season,
          episode: episode.episode,
          rating: rating,
        ),
  ],
);

/// Three of TMDB's, scored [first] and the next two tenths.
List<TmdbEpisode> _scored(int season, double first) => [
  for (var n = 1; n <= 3; n++)
    TmdbEpisode(
      season: season,
      number: n,
      rating: first + (n - 1) / 10,
      votes: 40,
      airDate: DateTime.utc(2021),
    ),
];

void main() {
  late FakeTitleService service;

  Future<HeldPage> open(LoadedTitle title, {AdultCheck? adultCheck}) async {
    service = FakeTitleService();
    final views = viewStream();
    final page = openPageOf(
      targetOf(title).target,
      service,
      views,
      adultCheck: adultCheck,
      more: [
        ...sourcesOverrides(FakeSourcesCalls(nuvioActive: false)),
        preferencesProvider.overrideWithValue(await testPreferences({})),
      ],
    );
    await give(views, viewOf([skyEntry('com.example.plugin')]));
    service.loads.single.answer(title);
    await pumpEventQueue();
    return page;
  }

  /// A page of [_show] of which TMDB is known to have it.
  Future<HeldPage> openKnown() async {
    final page = await open(_show());
    service.additions.single.answer(_added);
    await pumpEventQueue();
    return page;
  }

  EpisodeScores of(HeldPage page) => page.container.read(page.key.scores);

  Future<void> toSeason(HeldPage page, int season) async {
    page.container.read(page.key.shelf.notifier).selectSeason(season);
    await pumpEventQueue();
  }

  List<(int, int)> asked() => [
    for (final load in service.scoreLoads) (load.tmdbId, load.season),
  ];

  test('one request goes out for the season that is open, once TMDB is known '
      'to have the title', () async {
    final page = await open(_show());
    expect(asked(), isEmpty);
    service.additions.single.answer(_added);
    await pumpEventQueue();
    expect(asked(), [(7, 1)]);
    expect(of(page), isEmpty);
    service.scoreLoads.single.answer(_scored(1, 8));
    await pumpEventQueue();
    expect(of(page), {1: 8.0, 2: 8.1, 3: 8.2});
    expect(asked(), hasLength(1));
  });

  test(
    'another season is asked for when it is opened, and neither again',
    () async {
      final page = await openKnown();
      service.scoreLoads.single.answer(_scored(1, 8));
      await pumpEventQueue();
      await toSeason(page, 2);
      expect(asked(), [(7, 1), (7, 2)]);
      expect(
        of(page),
        isEmpty,
        reason: "the first season's are not the second's",
      );
      service.scoreLoads.last.answer(_scored(2, 6));
      await pumpEventQueue();
      expect(of(page), {1: 6.0, 2: 6.1, 3: 6.2});
      await toSeason(page, 1);
      expect(of(page), {1: 8.0, 2: 8.1, 3: 8.2});
      await toSeason(page, 2);
      expect(of(page), {1: 6.0, 2: 6.1, 3: 6.2});
      expect(asked(), hasLength(2));
    },
  );

  test(
    'a season left before its answer came gives nothing to the next',
    () async {
      final page = await openKnown();
      await toSeason(page, 2);
      expect(service.scoreLoads.first.scope.isCancelled, isTrue);
      service.scoreLoads.first.answer(_scored(1, 8));
      await pumpEventQueue();
      expect(of(page), isEmpty);
    },
  );

  test('nothing is asked for a title for adults, one that TMDB has not, one '
      "of TMDB's own, or one that came with its scores", () async {
    await open(_show(), adultCheck: (_) async => true);
    expect(service.additions, isEmpty);
    expect(asked(), isEmpty, reason: 'for adults');

    final page = await open(_show());
    service.additions.single.answer(null);
    await pumpEventQueue();
    expect(asked(), isEmpty, reason: 'not found');
    expect(of(page), isEmpty);

    await open(_show(rating: 7.4));
    service.additions.single.answer(_added);
    await pumpEventQueue();
    expect(asked(), isEmpty, reason: 'it has them');

    final own = FakeTitleService();
    await openTmdb(
      own,
      tmdbSeries(),
      firstSeason: [Episode(name: 'One', url: '', season: 1, episode: 1)],
    );
    await pumpEventQueue();
    expect(own.scoreLoads, isEmpty, reason: "TMDB's own");
  });

  test('what fails says nothing, and is not asked for again', () async {
    final page = await openKnown();
    service.scoreLoads.single.fail(const TmdbOffline());
    // Longer than Riverpod waits before it tries a failed provider again.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(of(page), isEmpty);
    await toSeason(page, 2);
    await toSeason(page, 1);
    page.cover();
    await pumpEventQueue();
    page.uncover();
    await pumpEventQueue();
    expect(asked(), [(7, 1), (7, 2)]);
  });

  test(
    'an ask ends when the page is covered, and goes out again after',
    () async {
      final page = await openKnown();
      page.cover();
      await pumpEventQueue();
      expect(service.scoreLoads.single.scope.isCancelled, isTrue);
      page.uncover();
      await pumpEventQueue();
      expect(asked(), [(7, 1), (7, 1)]);
      service.scoreLoads.last.answer(_scored(1, 8));
      await pumpEventQueue();
      expect(of(page), hasLength(3));
      page.cover();
      await pumpEventQueue();
      page.uncover();
      await pumpEventQueue();
      expect(of(page), hasLength(3), reason: 'what came stays');
      expect(asked(), hasLength(2));
    },
  );
}
