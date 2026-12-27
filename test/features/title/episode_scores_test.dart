// Batch 2, part C: TMDB's scores for an extension's episodes. In doubt there is
// none: most of these are seasons that look alike and are not the same.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:sky_data/sky_data.dart' show TmdbEpisode, TmdbSeasonDetails;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/common/extensions/tmdb_addition.dart';
import 'package:skystream/features/title/domain/episode_scores.dart';

import 'support/title_fakes.dart';

final _now = DateTime.utc(2026, 12, 28, 12);

/// Episodes [first] to [last] of a season as TMDB has them, a week apart, the last
/// one aired at [until]. Episode n has the score n / 10.
TmdbSeasonDetails _theirs(
  int first,
  int last, {
  DateTime? until,
  int votes = 40,
}) => TmdbSeasonDetails(
  tvId: 7,
  number: 1,
  episodes: [
    for (var n = first; n <= last; n++)
      TmdbEpisode(
        season: 1,
        number: n,
        rating: n / 10,
        votes: votes,
        airDate: (until ?? DateTime.utc(2020)).subtract(
          Duration(days: 7 * (last - n)),
        ),
      ),
  ],
);

/// Episodes [first] to [last] as an extension sends them.
List<Episode> _own(int first, int last, {int season = 1, double? rating}) => [
  for (var n = first; n <= last; n++)
    Episode(
      name: 'Episode $n',
      url: 'https://site.test/s${season}e$n',
      season: season,
      episode: n,
      rating: rating,
    ),
];

void main() {
  group('the scores of one season', () {
    EpisodeScores of(Iterable<Episode> own, TmdbSeasonDetails theirs) =>
        scoresIn(own, theirs, now: _now);

    test('go by the number, where both have the same episodes', () {
      expect(of(_own(1, 3), _theirs(1, 3)), {1: 0.1, 2: 0.2, 3: 0.3});
      // A Sub and a Dub of each.
      expect(of([..._own(1, 3), ..._own(1, 3)], _theirs(1, 3)), hasLength(3));
      // One that the site left out.
      expect(of([..._own(1, 2), ..._own(4, 5)], _theirs(1, 5)).keys, [
        1,
        2,
        4,
        5,
      ]);
    });

    test('go by the order, where one counts through all seasons', () {
      expect(of(_own(13, 15), _theirs(1, 3)), {13: 0.1, 14: 0.2, 15: 0.3});
      expect(of(_own(1, 3), _theirs(13, 15)), {1: 1.3, 2: 1.4, 3: 1.5});
    });

    test('may lack what aired in the last two weeks or is still to come', () {
      final airing = _theirs(1, 12, until: DateTime.utc(2027, 1, 31));
      expect(of(_own(1, 7), airing).keys, [1, 2, 3, 4, 5, 6, 7]);
      // Episode 5 aired on 13 December.
      expect(of(_own(1, 4), airing), isEmpty);
    });

    test('are none where the numbers do not fit', () {
      for (final (own, theirs, what) in [
        (_own(1, 12), _theirs(1, 24), 'the first half as a season of its own'),
        (_own(1, 24), _theirs(1, 12), 'two seasons as one'),
        (_own(13, 24), _theirs(1, 13), 'counted through, and one apart'),
        (_own(0, 12), _theirs(1, 12), 'an episode 0 that TMDB has not'),
        (
          [..._own(13, 14), ..._own(16, 17)],
          _theirs(1, 4),
          'counted through, with one left out',
        ),
        (_own(1, 0), _theirs(1, 12), 'none of ours'),
        (_own(1, 12), _theirs(1, 0), 'none of theirs'),
        (
          [..._own(1, 2), Episode(name: 'What', url: 'https://site.test/what')],
          _theirs(1, 3),
          'one without a number',
        ),
      ]) {
        expect(of(own, theirs), isEmpty, reason: what);
      }
    });

    test('are only those that enough people gave', () {
      expect(of(_own(1, 2), _theirs(1, 2, votes: 4)), isEmpty);
      expect(of(_own(1, 2), _theirs(1, 2, votes: 5)), hasLength(2));
      const unrated = TmdbSeasonDetails(
        tvId: 7,
        number: 1,
        episodes: [TmdbEpisode(season: 1, number: 1, votes: 9)],
      );
      expect(of(_own(1, 1), unrated), isEmpty);
    });
  });

  group("which of TMDB's seasons it is", () {
    /// What TMDB has of a show with [counts] episodes in its seasons from 1 on, a
    /// year each from 2020 on.
    TmdbAddition known(List<int> counts, {({int? season})? entry}) =>
        TmdbAddition(
          facts: TitleFacts(
            source: const TmdbSource(),
            seasons: [
              const SeasonFacts(0, episodeCount: 12),
              for (final (at, count) in counts.indexed)
                SeasonFacts(
                  at + 1,
                  episodeCount: count,
                  airDate: DateTime.utc(2020 + at),
                ),
            ],
          ),
          entry: entry,
        );

    int? of(
      List<List<Episode>> seasons,
      TmdbAddition known, {
      int? open,
      String name = 'Hollow Peak',
      int? year = 2020,
    }) {
      final own = {
        for (final episodes in seasons) episodes.first.season: episodes,
      };
      final LoadedTitle title = loadedTitle(
        title: name,
        year: year,
        episodes: [...own.values.expand((of) => of)],
      );
      return scoredSeasonOf(title, open ?? own.keys.last, own, known);
    }

    test('is the one with its number, where those before it are as long', () {
      final show = [_own(1, 10), _own(1, 12, season: 2)];
      expect(of(show, known([10, 12, 8])), 2);
      expect(of(show, known([10, 12, 8]), open: 1), 1);
      expect(of(show, known([22, 12])), null, reason: 'cut otherwise');
      expect(of(show, known([10, 11])), null, reason: 'TMDB has fewer');
      expect(of(show, known([10])), null, reason: 'TMDB has no second');
      // The site has no first season, and says so: its second is the second.
      expect(of([_own(1, 12, season: 2)], known([10, 12])), 2);
    });

    test('is none for the Specials, and where each has a score', () {
      expect(of([_own(1, 12, season: 0)], known([10])), null);
      expect(of([_own(1, 10, rating: 7.1)], known([10])), null);
      expect(of([_own(1, 10, rating: 0)], known([10])), 1);
      expect(
        of([
          [..._own(1, 9, rating: 7.1), ..._own(10, 10)],
        ], known([10])),
        1,
        reason: 'one is without',
      );
    });

    test('is the first only for a title that began when the show did: a later '
        'season sent as a title of its own has as many episodes', () {
      final show = known([12, 12, 12]);
      expect(of([_own(1, 12)], show), 1);
      expect(of([_own(1, 12)], show, year: 2021), 1, reason: 'aired abroad');
      expect(of([_own(1, 12)], show, year: 2022), null);
      expect(of([_own(1, 12)], show, year: null), null);
    });

    test("is not the first where the title's name says another", () {
      final show = known([12, 12]);
      for (final name in ['Hollow Peak Season 2', 'Hollow Peak 2nd Season']) {
        expect(of([_own(1, 12)], show, name: name), null, reason: name);
        expect(
          of([_own(1, 12, season: 2)], show, name: name),
          2,
          reason: '$name, and its episodes say it too',
        );
      }
      expect(of([_own(1, 12)], show, name: 'Hollow Peak Part 2'), null);
      expect(
        of([_own(1, 6, season: 2)], show, name: 'Hollow Peak Season 2 Part 2'),
        null,
      );
      expect(of([_own(1, 12)], show, name: 'Hollow Peak Season 1'), 1);
    });

    test("is, for an anime's own entry, the one that the entry stands for", () {
      final counts = [12, 12, 24];
      expect(of([_own(1, 12)], known(counts, entry: (season: 2))), 2);
      expect(of([_own(1, 12)], known(counts, entry: (season: null))), null);
      expect(
        of([
          _own(1, 12),
          _own(1, 12, season: 2),
        ], known(counts, entry: (season: 2))),
        null,
        reason: 'the site has the whole show under it',
      );
    });
  });
}
