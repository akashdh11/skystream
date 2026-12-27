// Plan 3F, Task 3F-3 (Rulings 3F-9, 3F-17 and 3F-20): Explore's titles as
// BrowseItems, the words of a TMDB card's hover line, and the rows' titles.
// - **A TMDB item:** its title, a TmdbTitle named by it, its poster and
//   backdrop, a film's or a series' type, the year of its release, and its
//   score only above 0. No headers.
// - **An AniList item:** its title in the title language with v2's
//   fallbacks, an AniListTitle named by it, its cover and banner, a film's
//   type or anime's, the year of its season or its start, none while it is
//   not yet released (SRCH-27), and its score ÷ 10. No headers.
// - **The hover line** joins the type word, the year and "★ <score>" with
//   " · ", leaving out a part that is null or 0 (SRCH-28).
// - **The rows' titles** in en, hi and kn, through the generated
//   lookupAppLocalizations: each row its own, and hi's and kn's their own.
//
// Every title, id and address is made up, and nothing is fetched.
library;

import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show AniListTitle, MultimediaContentType, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show AniListMedia, AniListTitleLanguage, TmdbList, TmdbListItem;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/metadata/explore_items.dart';
import 'package:skystream/common/metadata/explore_row_titles.dart';
import 'package:skystream/common/metadata/explore_words.dart'
    show kExploreAnimeRows, kExploreTmdbRows;
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

final _l10n = AppLocalizationsEn();

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  test('tmdbBrowseItemOf gives the title, a TmdbTitle, the poster and '
      'backdrop, the type, the release year, the score above 0, and no '
      'headers', () {
    final film = tmdbBrowseItemOf(
      TmdbListItem(
        kind: TmdbKind.movie,
        id: 101,
        title: 'A Made-up Film',
        posterUrl: 'http://127.0.0.1:9/w500/film.jpg',
        backdropUrl: 'http://127.0.0.1:9/w1280/film.jpg',
        releaseDate: DateTime.utc(2025, 3, 14),
        voteAverage: 7.4,
        originalLanguage: 'kn',
      ),
    );
    expect(
      film,
      const BrowseItem(
        title: 'A Made-up Film',
        target: TmdbTitle(TmdbKind.movie, 101, name: 'A Made-up Film'),
        posterUrl: 'http://127.0.0.1:9/w500/film.jpg',
        backdropUrl: 'http://127.0.0.1:9/w1280/film.jpg',
        type: MultimediaContentType.movie,
        year: 2025,
        score: 7.4,
      ),
    );
    expect((film.logoUrl, film.artHeaders), (null, null));

    final series = tmdbBrowseItemOf(
      TmdbListItem(
        kind: TmdbKind.tv,
        id: 202,
        title: 'A Made-up Series',
        releaseDate: DateTime.utc(2019, 9),
        voteAverage: 8.25,
      ),
    );
    expect(
      series,
      const BrowseItem(
        title: 'A Made-up Series',
        target: TmdbTitle(TmdbKind.tv, 202, name: 'A Made-up Series'),
        type: MultimediaContentType.series,
        year: 2019,
        score: 8.25,
      ),
    );
    expect((series.posterUrl, series.backdropUrl), (null, null));
    expect(series.artHeaders, isNull);
  });

  test('a TMDB item with no release date has no year, and one scored 0 no '
      'score', () {
    final undated = tmdbBrowseItemOf(
      const TmdbListItem(
        kind: TmdbKind.movie,
        id: 103,
        title: 'Undated',
        voteAverage: 6.1,
      ),
    );
    expect((undated.year, undated.score), (null, 6.1));

    final unscored = tmdbBrowseItemOf(
      TmdbListItem(
        kind: TmdbKind.tv,
        id: 203,
        title: 'Unscored',
        releaseDate: DateTime.utc(2024),
        voteAverage: 0,
      ),
    );
    expect((unscored.year, unscored.score), (2024, null));

    final unrated = tmdbBrowseItemOf(
      const TmdbListItem(kind: TmdbKind.tv, id: 204, title: 'No votes'),
    );
    expect((unrated.year, unrated.score), (null, null));

    // Above 0 is kept, however low.
    final low = tmdbBrowseItemOf(
      const TmdbListItem(
        kind: TmdbKind.movie,
        id: 104,
        title: 'Low',
        voteAverage: 0.5,
      ),
    );
    expect(low.score, 0.5);
  });

  test('aniListBrowseItemOf gives the title in the language with its '
      'fallbacks, an AniListTitle with its name, the cover and banner, film '
      'or anime, the year and the score ÷ 10', () {
    const media = AniListMedia(
      id: 301,
      titleEnglish: 'A Made-up Anime',
      titleRomaji: 'Tsukurareta Anime',
      titleNative: 'ツクラレタ',
      coverUrl: 'http://127.0.0.1:9/cover/301.jpg',
      bannerUrl: 'http://127.0.0.1:9/banner/301.jpg',
      format: 'TV',
      status: 'FINISHED',
      seasonYear: 2024,
      startYear: 2023,
      averageScore: 86,
    );
    expect(
      aniListBrowseItemOf(media, AniListTitleLanguage.english),
      const BrowseItem(
        title: 'A Made-up Anime',
        target: AniListTitle(301, name: 'A Made-up Anime'),
        posterUrl: 'http://127.0.0.1:9/cover/301.jpg',
        backdropUrl: 'http://127.0.0.1:9/banner/301.jpg',
        type: MultimediaContentType.anime,
        year: 2024,
        score: 8.6,
      ),
    );

    // Each language names it, and its target with it.
    final romaji = aniListBrowseItemOf(media, AniListTitleLanguage.romaji);
    expect(
      (romaji.title, romaji.target),
      ('Tsukurareta Anime', const AniListTitle(301, name: 'Tsukurareta Anime')),
    );
    final native = aniListBrowseItemOf(media, AniListTitleLanguage.native);
    expect(
      (native.title, native.target),
      ('ツクラレタ', const AniListTitle(301, name: 'ツクラレタ')),
    );

    // v2's fallbacks: English falls to romaji, native to English.
    const noEnglish = AniListMedia(
      id: 302,
      titleRomaji: 'Romaji Dake',
      titleNative: 'ロマジダケ',
    );
    final fellBack = aniListBrowseItemOf(
      noEnglish,
      AniListTitleLanguage.english,
    );
    expect(
      (fellBack.title, fellBack.target),
      ('Romaji Dake', const AniListTitle(302, name: 'Romaji Dake')),
    );
    const englishOnly = AniListMedia(id: 303, titleEnglish: 'English Only');
    final plain = aniListBrowseItemOf(englishOnly, AniListTitleLanguage.native);
    expect(
      (plain.title, plain.target),
      ('English Only', const AniListTitle(303, name: 'English Only')),
    );

    // A film's format is a film; any other, or none, is anime.
    expect(plain.type, MultimediaContentType.anime);
    const film = AniListMedia(
      id: 304,
      titleEnglish: 'A Made-up Anime Film',
      format: 'MOVIE',
      startYear: 2021,
      averageScore: 70,
    );
    final filmItem = aniListBrowseItemOf(film, AniListTitleLanguage.english);
    expect(filmItem.type, MultimediaContentType.movie);
    // With no season, the year it started.
    expect(filmItem.year, 2021);
    expect(filmItem.score, 7.0);

    // With nothing more given, none of the rest; never headers.
    expect(
      (plain.posterUrl, plain.backdropUrl, plain.year, plain.score),
      (null, null, null, null),
    );
    expect((plain.logoUrl, plain.artHeaders), (null, null));
  });

  test('an AniList title not yet released has no year (SRCH-27)', () {
    const upcoming = AniListMedia(
      id: 305,
      titleEnglish: 'Upcoming',
      status: 'NOT_YET_RELEASED',
      seasonYear: 2027,
      startYear: 2027,
    );
    expect(
      aniListBrowseItemOf(upcoming, AniListTitleLanguage.english).year,
      isNull,
    );
    // Any other status, or none, keeps it.
    for (final status in [
      'RELEASING',
      'FINISHED',
      'HIATUS',
      'CANCELLED',
      null,
    ]) {
      final media = AniListMedia(
        id: 306,
        titleEnglish: 'Out',
        status: status,
        seasonYear: 2025,
        startYear: 2024,
      );
      expect(
        aniListBrowseItemOf(media, AniListTitleLanguage.english).year,
        2025,
        reason: '$status',
      );
    }
  });

  test("exploreHoverLineOf reads 'Series · 2025 · ★ 7.4', leaving out a part "
      'it lacks', () {
    BrowseItem item({MultimediaContentType? type, int? year, double? score}) =>
        BrowseItem(
          title: 'A Made-up Title',
          target: const TmdbTitle(TmdbKind.tv, 1),
          type: type,
          year: year,
          score: score,
        );
    const movie = MultimediaContentType.movie;
    const series = MultimediaContentType.series;

    expect(
      exploreHoverLineOf(item(type: series, year: 2025, score: 7.4), en),
      'Series · 2025 · ★ 7.4',
    );
    // The score with one decimal.
    expect(
      exploreHoverLineOf(item(type: movie, year: 2024, score: 7), en),
      'Movie · 2024 · ★ 7.0',
    );
    expect(
      exploreHoverLineOf(item(type: movie, year: 2024, score: 6.666), en),
      'Movie · 2024 · ★ 6.7',
    );
    expect(
      exploreHoverLineOf(
        item(type: MultimediaContentType.anime, year: 2024, score: 8.6),
        en,
      ),
      'Anime · 2024 · ★ 8.6',
    );

    // A part that is null or 0 is left out.
    expect(
      exploreHoverLineOf(item(type: movie, year: 2024), en),
      'Movie · 2024',
    );
    expect(
      exploreHoverLineOf(item(type: movie, year: 2024, score: 0), en),
      'Movie · 2024',
    );
    expect(
      exploreHoverLineOf(item(type: series, score: 7.4), en),
      'Series · ★ 7.4',
    );
    expect(
      exploreHoverLineOf(item(type: series, year: 0, score: 7.4), en),
      'Series · ★ 7.4',
    );
    expect(
      exploreHoverLineOf(item(year: 2025, score: 7.4), en),
      '2025 · ★ 7.4',
    );
    expect(
      exploreHoverLineOf(
        item(type: MultimediaContentType.livestream, year: 2025),
        en,
      ),
      '2025',
    );
    expect(exploreHoverLineOf(item(type: series), en), 'Series');
    expect(exploreHoverLineOf(item(score: 7.4), en), '★ 7.4');
    // With none, no line.
    expect(exploreHoverLineOf(item(), en), isNull);
    expect(
      exploreHoverLineOf(
        item(type: MultimediaContentType.other, year: 0, score: 0),
        en,
      ),
      isNull,
    );

    // The type words: movie, series and anime, and none for any other.
    expect(
      [
        for (final type in [...MultimediaContentType.values, null])
          exploreTypeWordOf(type, en),
      ],
      ['Movie', 'Series', 'Anime', null, null, null],
    );

    // Composed from each language's keys.
    final hi = lookupAppLocalizations(const Locale('hi'));
    expect(
      exploreHoverLineOf(item(type: series, year: 2025, score: 7.4), hi),
      '${hi.series} · 2025 · ★ 7.4',
    );
    expect(hi.series, isNot(en.series));
  });

  test('each TMDB row and each Anime section has its own title, in en, hi '
      'and kn', () {
    // The rows in kExploreTmdbRows' and kExploreAnimeRows' order, each
    // language's words (Rulings 3F-17 and 3F-20).
    const titles = <String, (List<String>, List<String>)>{
      'en': (
        [
          'Popular movies',
          'Trending TV shows',
          'Popular TV shows',
          'New movies',
          'New TV shows',
          'Featured movies',
          'Featured TV shows',
          'Airing today',
        ],
        [
          'Trending right now',
          'Recently started',
          'Top of the season',
          'Best of last season',
          'Movies',
          'Coming soon',
        ],
      ),
      'hi': (
        [
          'लोकप्रिय फ़िल्में',
          'ट्रेंडिंग टीवी शो',
          'लोकप्रिय टीवी शो',
          'नई फ़िल्में',
          'नए टीवी शो',
          'विशेष फ़िल्में',
          'विशेष टीवी शो',
          'आज प्रसारित',
        ],
        [
          'अभी ट्रेंडिंग',
          'हाल ही में शुरू हुए',
          'इस सीजन के टॉप',
          'पिछले सीजन के सर्वश्रेष्ठ',
          'फिल्में',
          'जल्द आ रहा है',
        ],
      ),
      'kn': (
        [
          'ಜನಪ್ರಿಯ ಸಿನಿಮಾಗಳು',
          'ಟ್ರೆಂಡಿಂಗ್ ಟಿವಿ ಶೋಗಳು',
          'ಜನಪ್ರಿಯ ಟಿವಿ ಶೋಗಳು',
          'ಹೊಸ ಸಿನಿಮಾಗಳು',
          'ಹೊಸ ಟಿವಿ ಶೋಗಳು',
          'ವಿಶೇಷ ಸಿನಿಮಾಗಳು',
          'ವಿಶೇಷ ಟಿವಿ ಶೋಗಳು',
          'ಇಂದು ಪ್ರಸಾರವಾಗುತ್ತಿರುವವು',
        ],
        [
          'ಈಗ ಟ್ರೆಂಡಿಂಗ್',
          'ಇತ್ತೀಚೆಗೆ ಶುರುವಾದವು',
          'ಈ ಸೀಸನ್‌ನ ಟಾಪ್ ಅನಿಮೆ',
          'ಕಳೆದ ಸೀಸನ್‌ನ ಅತ್ಯುತ್ತಮ ಅನಿಮೆ',
          'ಸಿನಿಮಾಗಳು',
          'ಶೀಘ್ರದಲ್ಲೇ ಬರಲಿದೆ',
        ],
      ),
    };
    final shown = <String, (List<String>, List<String>)>{};
    for (final MapEntry(key: code, value: (tmdb, anime)) in titles.entries) {
      final l10n = lookupAppLocalizations(Locale(code));
      final tmdbTitles = [
        for (final list in kExploreTmdbRows) exploreTmdbRowTitleOf(list, l10n),
      ];
      final animeTitles = [
        for (final section in kExploreAnimeRows)
          exploreAnimeRowTitleOf(section, l10n),
      ];
      expect(tmdbTitles, tmdb, reason: '$code TMDB');
      expect(animeTitles, anime, reason: '$code Anime');
      // Its own: no two rows of a mode share a title.
      expect(tmdbTitles.toSet(), hasLength(8), reason: '$code TMDB');
      expect(animeTitles.toSet(), hasLength(6), reason: '$code Anime');
      shown[code] = (tmdbTitles, animeTitles);
    }

    // hi's and kn's are their own: none is left in English.
    final (enTmdb, enAnime) = shown['en']!;
    for (final code in ['hi', 'kn']) {
      final (tmdb, anime) = shown[code]!;
      for (var row = 0; row < enTmdb.length; row++) {
        expect(tmdb[row], isNot(enTmdb[row]), reason: '$code TMDB row $row');
      }
      for (var row = 0; row < enAnime.length; row++) {
        expect(anime[row], isNot(enAnime[row]), reason: '$code Anime $row');
      }
    }

    // The day's trending, the hero's list and no row, still has a title, the
    // words of Anime's trending row, for a grid a link opens on it.
    expect(
      exploreTmdbRowTitleOf(TmdbList.trendingAll, en),
      'Trending right now',
    );
  });

  test('narrowed, the row of the series airing today is "New TV Shows", and '
      'every other row keeps its title (plan 3S, decision 18)', () {
    expect(
      exploreTmdbRowTitleOf(TmdbList.airingTodayTv, en, narrowed: true),
      _l10n.newTVShows,
    );
    for (final list in TmdbList.values) {
      if (list == TmdbList.airingTodayTv) continue;
      expect(
        exploreTmdbRowTitleOf(list, en, narrowed: true),
        exploreTmdbRowTitleOf(list, en),
        reason: list.name,
      );
    }
  });
}
