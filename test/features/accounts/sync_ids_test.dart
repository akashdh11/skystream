/// Which entry on a tracker's list an episode is written to: a title's own ids
/// against a lookup's (CloudStream details, Part 1's review; plan 3F-19; Ruling
/// 6E-R14).
///
/// An extension's MyAnimeList and AniList ids name the season it is, where
/// Simkl's lookup by IMDb or TMDB id names the series, and so its first season's
/// entry. So a lookup's ids only fill the gaps, or a multi-season anime has the
/// first season's entry written to; and only for an episode they name, or season
/// 2's episodes count as season 1's.
///
/// What the two sites' lists show afterwards is in `anime_lists_test.dart`.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show Episode, MultimediaContentType, MultimediaItem, kTmdbItemSource;
import 'package:skystream/features/accounts/domain/sync_ids.dart';

void main() {
  test("a title's own ids win; a lookup's fill the gaps", () {
    expect(
      withLookedUpIds(
        {'mal': '52991', 'anilist': '154587'},
        {'mal': '1', 'anilist': '2', 'simkl': '9'},
        lookedUpFit: true,
      ),
      {'mal': '52991', 'anilist': '154587', 'simkl': '9'},
    );
    expect(withLookedUpIds(null, {'simkl': '9'}, lookedUpFit: true), {
      'simkl': '9',
    });
  });

  test("a lookup's ids that don't fit the episode leave out MAL's and "
      "AniList's, and no other", () {
    const lookedUp = {'simkl': '9', 'imdb': 'tt9', 'mal': '1', 'anilist': '2'};
    expect(withLookedUpIds(null, lookedUp, lookedUpFit: false), {
      'simkl': '9',
      'imdb': 'tt9',
    });
    // The title's own name its season whatever the lookup's do.
    expect(
      withLookedUpIds({'anilist': '182255'}, lookedUp, lookedUpFit: false),
      {'simkl': '9', 'imdb': 'tt9', 'anilist': '182255'},
    );
  });

  group("a lookup's ids fit", () {
    Episode at(int season, int number, {int? seasonStart}) => Episode(
      name: 'E$number',
      url: 's${season}e$number',
      season: season,
      episode: number,
      seasonStart: seasonStart,
    );

    /// Season [season] as a list has it, numbered [from] to [to].
    List<Episode> run(int season, int from, int to) => [
      for (var number = from; number <= to; number++) at(season, number),
    ];

    bool fit(Episode? episode, {List<Episode>? list, String? source}) =>
        lookedUpIdsFit(
          MultimediaItem(
            title: 'Show',
            url: 'show',
            posterUrl: '',
            contentType: MultimediaContentType.anime,
            source: source,
            episodes: list,
          ),
          episode,
        );

    test('a film, and season 1', () {
      expect(fit(null), isTrue);
      expect(fit(at(1, 4), source: kTmdbItemSource), isTrue);
      expect(fit(at(1, 4), list: [...run(1, 1, 25), ...run(2, 1, 12)]), isTrue);
    });

    test('no special: season 0 where the source numbers its seasons', () {
      expect(fit(at(0, 4), source: kTmdbItemSource), isFalse);
      expect(fit(at(0, 4), list: [...run(0, 1, 6), ...run(1, 1, 25)]), isFalse);
    });

    test('season 0 where it only says that no season was given', () {
      expect(fit(at(0, 4)), isTrue);
      expect(fit(at(0, 4), list: run(0, 1, 12)), isTrue);
    });

    test('a later season of a list that numbers it straight on', () {
      final onePiece = [...run(1, 1, 61), ...run(2, 62, 77), ...run(3, 78, 91)];
      expect(fit(at(2, 62), list: onePiece), isTrue);
      expect(fit(at(3, 91), list: onePiece), isTrue);
      // The newest first, as many sources list them.
      expect(fit(at(2, 77), list: onePiece.reversed.toList()), isTrue);
      // No earlier season in the list: above 1 is enough.
      expect(fit(at(2, 62), list: run(2, 62, 77)), isTrue);
      // The specials are numbered on their own, before no season.
      expect(fit(at(2, 62), list: [...run(0, 1, 90), ...onePiece]), isTrue);
    });

    test('no later season that starts over', () {
      final titan = [...run(1, 1, 25), ...run(2, 1, 12), ...run(3, 13, 34)];
      expect(fit(at(2, 4), list: titan), isFalse);
      expect(fit(at(2, 4), list: run(2, 1, 12)), isFalse);
      // It is judged by where the season starts, not by the episode's number;
      expect(
        fit(at(2, 26), list: [...run(1, 1, 25), ...run(2, 1, 40)]),
        isFalse,
      );
      // by every earlier season, not by the one before;
      expect(fit(at(3, 30), list: titan), isFalse);
      // and one number that both hold is one too many, 0 for "no number" too.
      expect(
        fit(at(2, 30), list: [...run(1, 1, 25), ...run(2, 25, 40)]),
        isFalse,
      );
      expect(
        fit(at(2, 30), list: [...run(1, 1, 25), at(2, 0), ...run(2, 26, 40)]),
        isFalse,
      );
    });

    test('a later season without a list, by where the season starts', () {
      for (final none in [null, const <Episode>[]]) {
        expect(fit(at(2, 63, seasonStart: 62), list: none), isTrue);
        expect(fit(at(2, 4, seasonStart: 1), list: none), isFalse);
        expect(fit(at(2, 63), list: none), isFalse, reason: 'not known');
      }
    });

    test('a list judges alone, whatever the episode says of its season', () {
      final list = [...run(1, 1, 25), ...run(2, 1, 12)];
      expect(fit(at(2, 4, seasonStart: 26), list: list), isFalse);
      // Its season isn't in the list, so nothing says where it starts.
      expect(fit(at(3, 38, seasonStart: 38), list: list), isFalse);
    });
  });

  group('the number over all seasons', () {
    Episode at(int season, int number, {bool isPlace = false}) => Episode(
      name: 'E$number',
      url: 's${season}e$number',
      season: season,
      episode: number,
      numberIsPlace: isPlace,
    );
    List<Episode> run(int season, int from, int to) => [
      for (var number = from; number <= to; number++) at(season, number),
    ];
    int? overall(Episode? episode, [List<Episode>? list]) => overallNumberOf(
      MultimediaItem(title: 'Show', url: 'show', posterUrl: '', episodes: list),
      episode,
    );

    test('counts the seasons before, without the specials, and each number '
        'once', () {
      final list = [
        ...run(0, 1, 27),
        ...run(1, 1, 28),
        ...run(1, 1, 28),
        ...run(2, 1, 10),
        ...run(3, 1, 4),
      ];
      expect(overall(at(2, 1), list), 29);
      expect(overall(at(3, 4), list.reversed.toList()), 42);
    });

    test("is the episode's own where the seasons are numbered straight on", () {
      expect(overall(at(2, 62), [...run(1, 1, 61), ...run(2, 62, 77)]), 62);
    });

    test(
      'is none for a film, the first season, a special, and a mere place',
      () {
        final list = [...run(1, 1, 28), ...run(2, 1, 10)];
        for (final none in [
          null,
          at(1, 3),
          at(0, 3),
          at(2, 3, isPlace: true),
        ]) {
          expect(overall(none, list), isNull);
        }
      },
    );

    test('is none where the list leaves a doubt', () {
      for (final list in [
        null,
        run(2, 1, 10),
        // The first season, a number of it, or the start of the episode's own
        // isn't there.
        [...run(1, 1, 28), ...run(3, 1, 10)],
        [...run(1, 1, 12), ...run(1, 14, 28), ...run(3, 1, 10)],
        [...run(1, 2, 28), ...run(2, 1, 10), ...run(3, 1, 10)],
        [...run(1, 1, 28), ...run(2, 1, 10), ...run(3, 2, 10)],
        [...run(1, 1, 28), at(1, 0), ...run(2, 1, 10), ...run(3, 1, 10)],
        [...run(1, 1, 28), at(2, 1, isPlace: true), ...run(3, 1, 10)],
      ]) {
        expect(overall(at(3, 3), list), isNull);
      }
    });
  });
}
