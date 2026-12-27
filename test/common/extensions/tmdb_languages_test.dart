// Plan 4D (4D-R2; Task 4D-2a): TMDB's texts in the app's language, with English
// where it has none, a field at a time; and the names it makes of an episode's
// number where it doesn't have one.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;
import 'package:sky_data/sky_data.dart'
    show
        TmdbCompany,
        TmdbEpisode,
        TmdbSeasonDetails,
        TmdbSeasonSummary,
        TmdbTitleDetails,
        TmdbTitlePage,
        TmdbVideo;
import 'package:skystream/common/extensions/tmdb_languages.dart';

const _english = TmdbTitleDetails(
  kind: TmdbKind.tv,
  id: 1,
  title: 'The House',
  overview: 'In English.',
  tagline: 'A line.',
  posterUrl: 'https://i/en.png',
  backdropUrl: 'https://i/en-back.png',
  logoUrl: 'https://i/en-logo.png',
  genres: ['Drama'],
  voteAverage: 7,
  imdbId: 'tt1',
  seasons: [
    TmdbSeasonSummary(number: 1, name: 'Season 1', episodeCount: 9),
    TmdbSeasonSummary(number: 2, name: 'The Return', episodeCount: 9),
  ],
);

/// Each of [names] as an episode's, from number 1 on.
TmdbSeasonDetails _season(List<String?> names, {String? overview}) =>
    TmdbSeasonDetails(
      tvId: 1,
      number: 1,
      episodes: [
        for (final (index, name) in names.indexed)
          TmdbEpisode(
            season: 1,
            number: index + 1,
            name: name,
            overview: overview,
          ),
      ],
    );

/// The names shown of a season named [own] in the app's language.
List<String?> _shown(List<String?> own, List<String?> english) => [
  for (final episode in tmdbSeasonWithEnglish(
    _season(own),
    _season(english),
  ).episodes)
    episode.name,
];

void main() {
  test("a page: the English title and art, and the language's own texts", () {
    final page = tmdbPageWithEnglish(
      const TmdbTitlePage(
        details: TmdbTitleDetails(
          kind: TmdbKind.tv,
          id: 1,
          title: 'La casa',
          overview: 'En español.',
          tagline: 'Una línea.',
          posterUrl: 'https://i/es.png',
          backdropUrl: 'https://i/es-back.png',
          logoUrl: 'https://i/es-logo.png',
          genres: ['Drama en español'],
          voteAverage: 8,
          imdbId: 'tt1',
          seasons: [
            TmdbSeasonSummary(number: 1, name: 'Temporada 1', episodeCount: 9),
            TmdbSeasonSummary(number: 2, episodeCount: 10),
            TmdbSeasonSummary(number: 3, episodeCount: 1),
          ],
        ),
        status: 'Ended',
        companies: [TmdbCompany(name: 'Co')],
        videos: [TmdbVideo(key: 'a')],
      ),
      _english,
    );
    expect(
      page.details,
      const TmdbTitleDetails(
        kind: TmdbKind.tv,
        id: 1,
        title: 'The House',
        overview: 'En español.',
        tagline: 'Una línea.',
        posterUrl: 'https://i/en.png',
        backdropUrl: 'https://i/en-back.png',
        logoUrl: 'https://i/es-logo.png',
        genres: ['Drama en español'],
        voteAverage: 8,
        imdbId: 'tt1',
        seasons: [
          TmdbSeasonSummary(number: 1, name: 'Temporada 1', episodeCount: 9),
          TmdbSeasonSummary(number: 2, name: 'The Return', episodeCount: 10),
          TmdbSeasonSummary(number: 3, episodeCount: 1),
        ],
      ),
    );
    expect(page.status, 'Ended');
    expect(page.companies, const [TmdbCompany(name: 'Co')]);
    expect(page.videos, const [TmdbVideo(key: 'a')]);
  });

  test('a page is one for adults where either of the two says so', () {
    TmdbTitleDetails details({required bool isAdult}) => TmdbTitleDetails(
      kind: TmdbKind.movie,
      id: 2,
      title: 'Film',
      isAdult: isAdult,
    );
    for (final (own, english) in [(true, false), (false, true), (true, true)]) {
      final page = tmdbPageWithEnglish(
        TmdbTitlePage(details: details(isAdult: own)),
        details(isAdult: english),
      );
      expect(page.details.isAdult, isTrue, reason: '$own $english');
    }
  });

  test('a page that says nothing in the language is the English one', () {
    final page = tmdbPageWithEnglish(
      const TmdbTitlePage(
        details: TmdbTitleDetails(kind: TmdbKind.tv, id: 1, title: 'La casa'),
      ),
      _english,
    );
    expect(page.details, _english);
  });

  test(
    'an episode takes its name and its text from English, each by itself',
    () {
      final season = tmdbSeasonWithEnglish(
        const TmdbSeasonDetails(
          tvId: 1,
          number: 1,
          episodes: [
            TmdbEpisode(season: 1, number: 1, name: 'El comienzo'),
            TmdbEpisode(season: 1, number: 2, overview: 'En español.'),
            TmdbEpisode(season: 1, number: 3, name: 'Solo aquí'),
          ],
        ),
        TmdbSeasonDetails(
          tvId: 1,
          number: 1,
          name: 'Season 1',
          episodes: [
            TmdbEpisode(
              season: 1,
              number: 1,
              name: 'The Beginning',
              overview: 'In English.',
              stillUrl: 'https://i/1.png',
              airDate: DateTime.utc(2024),
            ),
            const TmdbEpisode(
              season: 1,
              number: 2,
              name: 'The Next',
              overview: 'In English too.',
            ),
          ],
        ),
      );
      expect(season.name, 'Season 1');
      expect(season.episodes, [
        TmdbEpisode(
          season: 1,
          number: 1,
          name: 'El comienzo',
          overview: 'In English.',
          stillUrl: 'https://i/1.png',
          airDate: DateTime.utc(2024),
        ),
        const TmdbEpisode(
          season: 1,
          number: 2,
          name: 'The Next',
          overview: 'En español.',
        ),
        const TmdbEpisode(season: 1, number: 3, name: 'Solo aquí'),
      ]);
      final english = _season(['One', 'Two']);
      expect(tmdbSeasonWithEnglish(_season(const []), english), english);
    },
  );

  group('a name that is only the number', () {
    const real = ['Arrival', 'The Door', 'Home'];

    test('gives way to a real English one, in any script', () {
      for (final numbered in const [
        ['Episodio 1', 'Episodio 2', 'Episodio 3'],
        ['第1話', '第2話', '第3話'],
        ['第１話', '第２話', '第３話'],
        ['الحلقة ١', 'الحلقة ٢', 'الحلقة ٣'],
        ['एपिसोड १', 'एपिसोड २', 'एपिसोड ३'],
        ['एपिसोड 1', 'एपिसोड 2', 'एपिसोड 3'],
        ['ಸಂಚಿಕೆ ೧', 'ಸಂಚಿಕೆ ೨', 'ಸಂಚಿಕೆ ೩'],
        ['1. epizoda', '2. epizoda', '3.  Epizoda'],
      ]) {
        expect(_shown(numbered, real), real, reason: numbered.first);
      }
    });

    test('stays where English has none either', () {
      const own = ['Episodio 1', 'Episodio 2', 'Episodio 3'];
      expect(_shown(own, ['Episode 1', 'Episode 2', 'Episode 3']), own);
      expect(_shown(own, [null, null, null]), own);
      expect(_shown(own, const []), own);
      // English names two, and has a number for the third.
      expect(_shown(own, ['Arrival', 'Episode 2', 'Episode 3']), [
        'Arrival',
        'Episodio 2',
        'Episodio 3',
      ]);
    });

    test('parts stay in the language: they are numbered in both', () {
      const own = ['Parte 1', 'Parte 2'];
      expect(_shown(own, ['Part 1', 'Part 2']), own);
    });

    test('a season half translated keeps what is', () {
      expect(_shown(['La llegada', 'Episodio 2', 'Episodio 3'], real), [
        'La llegada',
        'The Door',
        'Home',
      ]);
    });

    test('a real name is never taken for one', () {
      // A number that isn't the episode's own, and two names that are the same.
      expect(_shown(['Apolo 13', 'Apolo 11', 'Boda'], real), [
        'Apolo 13',
        'Apolo 11',
        'Boda',
      ]);
      expect(_shown(['Boda', 'Boda', '1984'], real), ['Boda', 'Boda', '1984']);
    });

    test("a season's only episode keeps its name: there is nothing to compare "
        'it with', () {
      expect(_shown(['Episodio 1'], ['Arrival']), ['Episodio 1']);
    });
  });
}
