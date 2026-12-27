// Plan 3F, Task 3F-3 (Rulings 3F-2, 3F-8, 3F-9 and 3F-46): Explore's words.
// - **The modes** are read by name, anything else as TMDB, and the title
//   language likewise, anything else as English (Ruling 3F-8).
// - **The Explore language** reads a code the table lists as itself, and
//   any other as en-US, the default (Rulings 3F-46 and 3F-53, M2).
// - **A mode's filters:** a genre, a year and a rating, counted, each cleared
//   by null, equal by value; a genre is equal by its id and its name.
// - **v2's tables,** read with `git show` at the commits that hold them,
//   since Task 3F-2 deleted them (Ruling 3F-33, M13): the 43 languages,
//   AniList's 18 genres, the 50 years and the eight TMDB rows, each in v2's
//   order.
// - **The conversions** to 3A's TmdbFilters and AniListFilters, the part of
//   the Explore language TMDB filters by, none for a code the table doesn't
//   list, and the language TMDB's genre names are asked in for the app's
//   locale, its own variety first.
// - **Narrowed** (plan 3S, decision 18): by whatever TMDB filters by, and the
//   six rows that are left then.
library;

import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show
        AniListFilters,
        AniListSection,
        AniListTitleLanguage,
        TmdbFilters,
        TmdbList;
import 'package:skystream/common/metadata/explore_words.dart';

void main() {
  test('exploreModeOf reads tmdb, anime and stremio by name, and anything else '
      'as tmdb', () {
    // Stored by name (Ruling 3F-8), so each name reads back its mode.
    expect(ExploreMode.values.map((mode) => mode.name), [
      'tmdb',
      'anime',
      'stremio',
    ]);
    for (final mode in ExploreMode.values) {
      expect(exploreModeOf(mode.name), mode);
    }
    // v2's `movies` among them: its mode key is not carried.
    for (final stored in ['', 'movies', 'Anime', 'TMDB', ' anime', 'anime ']) {
      expect(exploreModeOf(stored), ExploreMode.tmdb, reason: '"$stored"');
    }
  });

  test('ExploreFilters counts its genre, year and rating, is empty with none, '
      'and clears each by null', () {
    const action = ExploreGenre('28', 'Action');
    const none = ExploreFilters();
    expect(none.count, 0);
    expect(none.isEmpty, isTrue);

    expect(const ExploreFilters(genre: action).count, 1);
    expect(const ExploreFilters(year: 2024).count, 1);
    expect(const ExploreFilters(rating: 7).count, 1);
    expect(const ExploreFilters(year: 2024, rating: 7).count, 2);

    final all = none.withGenre(action).withYear(2024).withRating(7);
    expect((all.genre, all.year, all.rating), (action, 2024, 7));
    expect(all.count, 3);
    expect(all.isEmpty, isFalse);

    final noGenre = all.withGenre(null);
    expect((noGenre.genre, noGenre.year, noGenre.rating), (null, 2024, 7));
    expect(noGenre.count, 2);
    final noYear = all.withYear(null);
    expect((noYear.genre, noYear.year, noYear.rating), (action, null, 7));
    expect(noYear.count, 2);
    final noRating = all.withRating(null);
    expect(
      (noRating.genre, noRating.year, noRating.rating),
      (action, 2024, null),
    );
    expect(noRating.count, 2);
    expect(noRating.withGenre(null).withYear(null).isEmpty, isTrue);

    // A rating is whole stars, one of v2's five (Ruling 3F-9).
    expect(kExploreRatings, [5, 6, 7, 8, 9]);

    // Its toString names the count and the values.
    expect(
      all.toString(),
      'ExploreFilters(3 set; genre: ExploreGenre(28: Action), year: 2024, '
      'rating: 7)',
    );
    expect(
      none.toString(),
      'ExploreFilters(0 set; genre: null, year: null, rating: null)',
    );
  });

  test('two ExploreFilters are equal when every field is, and an ExploreGenre '
      'by its id and name', () {
    const action = ExploreGenre('28', 'Action');
    const filters = ExploreFilters(genre: action, year: 2024, rating: 7);

    // New objects, not the canonical const ones, so that == alone makes each
    // equal to its own, with equal hashes.
    final madeGenre = ExploreGenre(['2', '8'].join(), 'Action');
    final made = ExploreFilters(genre: madeGenre, year: 2024, rating: 7);
    expect(identical(madeGenre, action), isFalse);
    expect(identical(made, filters), isFalse);
    expect(madeGenre, action);
    expect(madeGenre.hashCode, action.hashCode);
    expect(made, filters);
    expect(made.hashCode, filters.hashCode);
    expect({filters, made}, hasLength(1));

    // A genre is its id and its name together.
    expect(ExploreGenre(['2', '8'].join(), 'Acción'), isNot(action));
    expect(ExploreGenre(['1', '2'].join(), 'Action'), isNot(action));
    expect(madeGenre.toString(), 'ExploreGenre(28: Action)');

    // One field apart is another value.
    expect(made.withGenre(const ExploreGenre('12', 'Adventure')), isNot(made));
    expect(made.withGenre(null), isNot(made));
    expect(made.withYear(2023), isNot(made));
    expect(made.withYear(null), isNot(made));
    expect(made.withRating(8), isNot(made));
    expect(made.withRating(null), isNot(made));
    expect(
      ExploreFilters(year: [2024].single),
      const ExploreFilters(year: 2024),
    );
  });

  test("kExploreLanguages holds v2's 43 in v2's order, en-US first, each with "
      'its own name', () {
    // v2's table, its English name then its own
    // (a59437fb:lib/features/explore/data/explore_language_provider.dart:32-74).
    const v2 = [
      ('en-US', 'English', 'English'),
      ('ar-SA', 'Arabic', 'عربي'),
      ('ar-AE', 'Levantine Arabic', 'عربي (الشام)'),
      ('as-IN', 'Assamese', 'অসমীয়া'),
      ('az-AZ', 'Azerbaijani', 'Azərbaycan dili'),
      ('be-BY', 'Belarusian', 'беларуская'),
      ('bg-BG', 'Bulgarian', 'български'),
      ('bn-IN', 'Bengali', 'বাংলা'),
      ('cs-CZ', 'Czech', 'čeština'),
      ('de-DE', 'German', 'Deutsch'),
      ('el-GR', 'Greek', 'Ελληνικά'),
      ('es-ES', 'Spanish', 'Español'),
      ('fr-FR', 'French', 'Français'),
      ('gu-IN', 'Gujarati', 'ગુજરાતી'),
      ('he-IL', 'Hebrew', 'עברית'),
      ('hi-IN', 'Hindi', 'हिन्दी'),
      ('hr-HR', 'Croatian', 'Hrvatski'),
      ('hu-HU', 'Hungarian', 'Magyar'),
      ('id-ID', 'Indonesian', 'Bahasa Indonesia'),
      ('it-IT', 'Italian', 'Italiano'),
      ('ja-JP', 'Japanese', '日本語'),
      ('kn-IN', 'Kannada', 'ಕನ್ನಡ'),
      ('ko-KR', 'Korean', '한국어'),
      ('lv-LV', 'Latvian', 'latviešu'),
      ('mk-MK', 'Macedonian', 'македонски'),
      ('ml-IN', 'Malayalam', 'മലയാളം'),
      ('mr-IN', 'Marathi', 'मराठी'),
      ('nl-NL', 'Dutch', 'Nederlands'),
      ('pa-IN', 'Punjabi', 'ਪੰਜਾਬੀ'),
      ('pl-PL', 'Polish', 'Polski'),
      ('pt-PT', 'Portuguese', 'Português'),
      ('pt-BR', 'Portuguese (Brazil)', 'Português (Brasil)'),
      ('ro-RO', 'Romanian', 'Română'),
      ('ru-RU', 'Russian', 'Русский'),
      ('sv-SE', 'Swedish', 'Svenska'),
      ('ta-IN', 'Tamil', 'தமிழ்'),
      ('te-IN', 'Telugu', 'తెలుగు'),
      ('tr-TR', 'Turkish', 'Türkçe'),
      ('uk-UA', 'Ukrainian', 'Українська'),
      ('ur-PK', 'Urdu', 'اردو'),
      ('vi-VN', 'Vietnamese', 'Tiếng Việt'),
      ('zh-CN', 'Chinese', '中文'),
      ('zh-TW', 'Chinese (Traditional)', '繁體中文'),
    ];
    expect(v2, hasLength(43));
    expect([
      for (final language in kExploreLanguages)
        (language.code, language.name, language.nativeName),
    ], v2);
    expect(kExploreLanguages.first.code, 'en-US');
    expect(kExploreDefaultLanguage, 'en-US');
    expect(
      kExploreLanguages.map((language) => language.code).toSet(),
      hasLength(43),
    );
  });

  test("kExploreAniListGenres holds v2's 18 by AniList's own names", () {
    // v2's list (a59437fb:lib/features/explore/data/explore_tmdb_provider.dart:24-41).
    const v2 = [
      'Action',
      'Adventure',
      'Comedy',
      'Drama',
      'Ecchi',
      'Fantasy',
      'Horror',
      'Mahou Shoujo',
      'Mecha',
      'Music',
      'Mystery',
      'Psychological',
      'Romance',
      'Sci-Fi',
      'Slice of Life',
      'Sports',
      'Supernatural',
      'Thriller',
    ];
    expect(v2, hasLength(18));
    expect(kExploreAniListGenres.map((genre) => genre.name), v2);
    // AniList's queries name a genre by its name, so the name is its id too,
    // never v2's index (E7).
    for (final genre in kExploreAniListGenres) {
      expect(genre.id, genre.name);
    }
  });

  test('exploreYearsOf gives the year and the 49 before it, newest first', () {
    final years = exploreYearsOf(DateTime(2026, 12, 10));
    expect(years, hasLength(50));
    expect(years, [for (var year = 2026; year >= 1977; year--) year]);
    // A new year's first day starts at it.
    final next = exploreYearsOf(DateTime(2027));
    expect((next.first, next.last, next.length), (2027, 1978, 50));
  });

  test("kExploreTmdbRows holds v2's eight in v2's order, and kExploreAnimeRows "
      "AniList's six", () {
    expect(kExploreTmdbRows, [
      TmdbList.popularMovies,
      TmdbList.trendingTv,
      TmdbList.popularTv,
      TmdbList.nowPlayingMovies,
      TmdbList.onTheAirTv,
      TmdbList.topRatedMovies,
      TmdbList.topRatedTv,
      TmdbList.airingTodayTv,
    ]);
    expect(kExploreAnimeRows, [
      AniListSection.trending,
      AniListSection.airedRecently,
      AniListSection.topSeason,
      AniListSection.bestLastSeason,
      AniListSection.movies,
      AniListSection.comingSoon,
    ]);
    // A row holds one page, the hero five slides, and the TMDB hero asks the
    // day's trending again when it gets fewer than three.
    expect(
      (kExploreRowItems, kExploreHeroSlides, kExploreHeroLeast),
      (20, 5, 3),
    );
  });

  test('exploreOriginalLanguageOf is null for en-US and the language\'s part '
      'otherwise: kn-IN gives kn, zh-TW zh', () {
    expect(exploreOriginalLanguageOf('en-US'), isNull);
    expect(exploreOriginalLanguageOf('kn-IN'), 'kn');
    expect(exploreOriginalLanguageOf('zh-TW'), 'zh');
    expect(exploreOriginalLanguageOf('hi-IN'), 'hi');
    expect(exploreOriginalLanguageOf('pt-BR'), 'pt');
    expect(exploreOriginalLanguageOf('ar-AE'), 'ar');
  });

  test("exploreOriginalLanguageOf is null for a code the table doesn't "
      "list: '', 'en', '-' and 'xx-YY'", () {
    // A grid link's language arrives unchecked (Ruling 3F-4): each reads
    // the default, which filters by none, where v2 sent it as it was
    // (Ruling 3F-46).
    for (final code in ['', 'en', '-', 'xx-YY']) {
      expect(exploreOriginalLanguageOf(code), isNull, reason: '"$code"');
    }
    // So a direct list stays direct: no filter nobody chose.
    expect(
      tmdbFiltersOf(const ExploreFilters(), language: 'en'),
      const TmdbFilters(),
    );
    // Every listed code but the default keeps its part.
    for (final language in kExploreLanguages) {
      if (language.code == kExploreDefaultLanguage) continue;
      expect(
        exploreOriginalLanguageOf(language.code),
        language.code.split('-').first,
        reason: language.code,
      );
    }
  });

  test("tmdbFiltersOf parses the genre's id, keeps the year, gives the rating "
      "as a double and the language's part", () {
    final filters = tmdbFiltersOf(
      const ExploreFilters(
        genre: ExploreGenre('28', 'Action'),
        year: 2024,
        rating: 7,
      ),
      language: 'kn-IN',
    );
    expect(
      filters,
      const TmdbFilters(
        genreId: 28,
        year: 2024,
        minRating: 7.0,
        originalLanguage: 'kn',
      ),
    );
    expect(filters.minRating, isA<double>());

    // None set, in en-US, filters by nothing; the language alone still
    // filters (R3-41).
    final none = tmdbFiltersOf(const ExploreFilters(), language: 'en-US');
    expect(none, const TmdbFilters());
    expect(none.isEmpty, isTrue);
    expect(
      tmdbFiltersOf(const ExploreFilters(), language: 'zh-TW'),
      const TmdbFilters(originalLanguage: 'zh'),
    );
    expect(
      tmdbFiltersOf(const ExploreFilters(rating: 9), language: 'en-US'),
      const TmdbFilters(minRating: 9.0),
    );
    // A genre's id that doesn't parse, as an AniList genre's, filters by no
    // genre rather than throwing.
    expect(
      tmdbFiltersOf(
        const ExploreFilters(genre: ExploreGenre('Action', 'Action')),
        language: 'en-US',
      ),
      const TmdbFilters(),
    );
  });

  test("Movies & Shows is narrowed by a genre, a year, a rating or a language "
      "the table lists, and not by what TMDB can't filter by", () {
    const genre = ExploreFilters(genre: ExploreGenre('28', 'Action'));
    for (final (filters, language) in [
      (genre, 'en-US'),
      (const ExploreFilters(year: 2024), 'en-US'),
      (const ExploreFilters(rating: 7), 'en-US'),
      (const ExploreFilters(), 'kn-IN'),
      (genre, 'kn-IN'),
    ]) {
      expect(
        exploreIsNarrowed(filters, language: language),
        isTrue,
        reason: '$filters $language',
      );
    }
    for (final (filters, language) in [
      (const ExploreFilters(), 'en-US'),
      (const ExploreFilters(), 'xx-YY'),
      (const ExploreFilters(genre: ExploreGenre('Mecha', 'Mecha')), 'en-US'),
    ]) {
      expect(
        exploreIsNarrowed(filters, language: language),
        isFalse,
        reason: '$filters $language',
      );
    }
  });

  test('narrowed, the trending series and those on the air go, and six rows '
      'are left', () {
    List<int> rows({required bool narrowed}) => [
      for (var row = 0; row < kExploreTmdbRows.length; row++)
        if (exploreHasTmdbRow(row, narrowed: narrowed)) row,
    ];
    expect(rows(narrowed: false), [0, 1, 2, 3, 4, 5, 6, 7]);
    expect(
      [for (final row in rows(narrowed: true)) kExploreTmdbRows[row]],
      [
        TmdbList.popularMovies,
        TmdbList.popularTv,
        TmdbList.nowPlayingMovies,
        TmdbList.topRatedMovies,
        TmdbList.topRatedTv,
        TmdbList.airingTodayTv,
      ],
    );
    expect(exploreHasTmdbRow(-1, narrowed: false), isFalse);
    expect(
      exploreHasTmdbRow(kExploreTmdbRows.length, narrowed: false),
      isFalse,
    );
  });

  test('aniListFiltersOf sends the genre by its name, the year, and the '
      'rating × 10 as minScore', () {
    expect(
      aniListFiltersOf(
        const ExploreFilters(
          genre: ExploreGenre('Slice of Life', 'Slice of Life'),
          year: 2024,
          rating: 7,
        ),
      ),
      const AniListFilters(genre: 'Slice of Life', year: 2024, minScore: 70),
    );
    // By its name, never its id (E7).
    expect(
      aniListFiltersOf(const ExploreFilters(genre: ExploreGenre('7', 'Mecha')))
          .genre,
      'Mecha',
    );
    for (final rating in kExploreRatings) {
      expect(
        aniListFiltersOf(ExploreFilters(rating: rating)).minScore,
        rating * 10,
      );
    }
    expect(aniListFiltersOf(const ExploreFilters()), const AniListFilters());
  });

  test('exploreGenreLanguageOf gives en-US for en, hi-IN for hi, kn-IN for '
      'kn, and en-US for a language not listed', () {
    expect(exploreGenreLanguageOf(const Locale('en')), 'en-US');
    expect(exploreGenreLanguageOf(const Locale('hi')), 'hi-IN');
    expect(exploreGenreLanguageOf(const Locale('kn')), 'kn-IN');
    expect(exploreGenreLanguageOf(const Locale('fi')), 'en-US');
    expect(exploreGenreLanguageOf(const Locale('sw')), 'en-US');
    // A country the table lists picks that variety (Ruling 3F-46), while one
    // it doesn't falls back to the language's first listed.
    expect(exploreGenreLanguageOf(const Locale('en', 'GB')), 'en-US');
    expect(exploreGenreLanguageOf(const Locale('pt', 'BR')), 'pt-BR');
  });

  test("exploreGenreLanguageOf takes the locale's own variety first: pt_BR "
      'gives pt-BR, zh_Hant zh-TW, zh zh-CN and pt pt-PT', () {
    // The app's own varieties, each built as its supported locales build it
    // (`AppLocalizations.supportedLocales`).
    expect(exploreGenreLanguageOf(const Locale('pt', 'BR')), 'pt-BR');
    expect(
      exploreGenreLanguageOf(
        const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      ),
      'zh-TW',
    );
    // The language alone takes its first listed.
    expect(exploreGenreLanguageOf(const Locale('zh')), 'zh-CN');
    expect(exploreGenreLanguageOf(const Locale('pt')), 'pt-PT');
    // The app's ar_apc names no listed code, so Arabic's first.
    expect(exploreGenreLanguageOf(const Locale('ar', 'apc')), 'ar-SA');
  });

  test('aniListTitleLanguageOf reads english, romaji and native, and anything '
      'else as english', () {
    expect(aniListTitleLanguageOf('english'), AniListTitleLanguage.english);
    expect(aniListTitleLanguageOf('romaji'), AniListTitleLanguage.romaji);
    expect(aniListTitleLanguageOf('native'), AniListTitleLanguage.native);
    // v2's `japanese` among them: v2 held its title language in memory alone.
    for (final stored in ['', 'japanese', 'English', 'ROMAJI', ' native']) {
      expect(
        aniListTitleLanguageOf(stored),
        AniListTitleLanguage.english,
        reason: '"$stored"',
      );
    }
  });

  test('exploreLanguageOf reads a listed code as itself, and any other as '
      'en-US', () {
    for (final language in kExploreLanguages) {
      expect(
        exploreLanguageOf(language.code),
        language.code,
        reason: language.code,
      );
    }
    // A code the table doesn't list, its case or its form changed among
    // them, reads the default, as an unknown mode or title language does.
    for (final stored in [
      '',
      'xx-YY',
      'kn',
      'kn_IN',
      'KN-IN',
      'en-us',
      ' kn-IN',
      'kn-IN ',
    ]) {
      expect(
        exploreLanguageOf(stored),
        kExploreDefaultLanguage,
        reason: '"$stored"',
      );
    }
    expect(kExploreDefaultLanguage, 'en-US');
  });
}
