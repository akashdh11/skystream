/// Explore's words (plan 3F, Rulings 3F-2 and 3F-9): its two modes, a mode's
/// filters and their choices, the languages, the rows in their order and
/// their bounds, and the conversions to 3A's [TmdbFilters] and
/// [AniListFilters].
///
/// They live in `lib/common/`, which imports no feature, so that the shell
/// and the grid page read them as Explore's screen does. v2's tables are
/// copied from the commits that hold them, since plan 3F deleted v2's
/// Explore: each is cited at its commit (Ruling 3F-33, M13).
library;

import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show immutable;
import 'package:sky_data/sky_data.dart'
    show
        AniListFilters,
        AniListSection,
        AniListTitleLanguage,
        TmdbFilters,
        TmdbList;

/// Explore's modes, chosen in the source's picker (R3-44) and kept across
/// launches by name in `PrefKeys.exploreMode` (Ruling 3F-8; R3-40).
enum ExploreMode {
  /// Films and series, from TMDB.
  tmdb,

  /// Anime, from AniList.
  anime,

  /// The catalogs of the person's Stremio add-ons (plan 3S). Its rows and its
  /// hero are `ExploreCatalogs`', and `ExploreFeed` keeps the choice alone.
  stremio,
}

/// The mode stored by its name as [stored], or [ExploreMode.tmdb], the
/// default, for a value it doesn't know (Ruling 3F-8).
ExploreMode exploreModeOf(String stored) =>
    ExploreMode.values.asNameMap()[stored] ?? ExploreMode.tmdb;

/// The language AniList's titles are shown in, stored by its name as
/// [stored] in `PrefKeys.exploreAnimeTitleLanguage`, or
/// [AniListTitleLanguage.english], the default, for a value it doesn't know
/// (Ruling 3F-8).
AniListTitleLanguage aniListTitleLanguageOf(String stored) =>
    AniListTitleLanguage.values.asNameMap()[stored] ??
    AniListTitleLanguage.english;

/// The Explore language stored as [stored] in `PrefKeys.exploreLanguage`: a
/// code [kExploreLanguages] lists reads as itself, and any other as
/// [kExploreDefaultLanguage], the default (Rulings 3F-8 and 3F-46).
String exploreLanguageOf(String stored) =>
    _isListed(stored) ? stored : kExploreDefaultLanguage;

/// A genre a mode's titles are filtered by (Ruling 3F-9): TMDB's, its id in
/// decimal with its name in the app's language, or AniList's, its own name
/// as both, since AniList's queries name a genre by it (E7).
///
/// Equal by its id and its name.
@immutable
final class ExploreGenre {
  const ExploreGenre(this.id, this.name);

  /// TMDB's id in decimal, or AniList's name.
  final String id;

  /// What a person reads: TMDB's name, or AniList's.
  final String name;

  @override
  bool operator ==(Object other) =>
      other is ExploreGenre && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);

  @override
  String toString() => 'ExploreGenre($id: $name)';
}

/// What a mode's titles are filtered by, each filter off while null (Ruling
/// 3F-9; R3-39). Each mode keeps its own, for the session.
///
/// The Explore language and the title language are none of them: they are
/// preferences, neither counted nor cleared (SRCH-19, SRCH-20).
///
/// Equal by every field. Its [toString] names the count and the values,
/// none of which is a secret.
@immutable
final class ExploreFilters {
  const ExploreFilters({this.genre, this.year, this.rating});

  /// The genre, or null for any.
  final ExploreGenre? genre;

  /// The year of release or of first airing, or null for any.
  final int? year;

  /// The least rating in whole stars out of 10, one of [kExploreRatings], or
  /// null for any.
  final int? rating;

  /// How many of the genre, the year and the rating are set: the count
  /// Filters shows (SRCH-20).
  int get count =>
      (genre == null ? 0 : 1) +
      (year == null ? 0 : 1) +
      (rating == null ? 0 : 1);

  /// Whether none is set.
  bool get isEmpty => count == 0;

  /// These filters with [genre], null clearing it.
  ExploreFilters withGenre(ExploreGenre? genre) =>
      ExploreFilters(genre: genre, year: year, rating: rating);

  /// These filters with [year], null clearing it.
  ExploreFilters withYear(int? year) =>
      ExploreFilters(genre: genre, year: year, rating: rating);

  /// These filters with [rating], null clearing it.
  ExploreFilters withRating(int? rating) =>
      ExploreFilters(genre: genre, year: year, rating: rating);

  @override
  bool operator ==(Object other) =>
      other is ExploreFilters &&
      other.genre == genre &&
      other.year == year &&
      other.rating == rating;

  @override
  int get hashCode => Object.hash(genre, year, rating);

  @override
  String toString() =>
      'ExploreFilters($count set; genre: $genre, year: $year, rating: $rating)';
}

/// A language TMDB's titles can be filtered by, as titles first made in it
/// (Ruling 3F-9; R3-41): one of [kExploreLanguages].
@immutable
final class ExploreLanguage {
  const ExploreLanguage(this.code, this.name, this.nativeName);

  /// Its tag, as `kn-IN`: what `PrefKeys.exploreLanguage` stores.
  final String code;

  /// Its name in English, as "Kannada", never translated.
  final String name;

  /// Its name in its own script, as "ಕನ್ನಡ".
  final String nativeName;
}

/// The languages a person can pick for TMDB mode (Ruling 3F-9): v2's 43 in
/// v2's order, en-US first, each with its English name and its own
/// (`a59437fb:lib/features/explore/data/explore_language_provider.dart:30-76`).
const List<ExploreLanguage> kExploreLanguages = [
  ExploreLanguage('en-US', 'English', 'English'),
  ExploreLanguage('ar-SA', 'Arabic', 'عربي'),
  ExploreLanguage('ar-AE', 'Levantine Arabic', 'عربي (الشام)'),
  ExploreLanguage('as-IN', 'Assamese', 'অসমীয়া'),
  ExploreLanguage('az-AZ', 'Azerbaijani', 'Azərbaycan dili'),
  ExploreLanguage('be-BY', 'Belarusian', 'беларуская'),
  ExploreLanguage('bg-BG', 'Bulgarian', 'български'),
  ExploreLanguage('bn-IN', 'Bengali', 'বাংলা'),
  ExploreLanguage('cs-CZ', 'Czech', 'čeština'),
  ExploreLanguage('de-DE', 'German', 'Deutsch'),
  ExploreLanguage('el-GR', 'Greek', 'Ελληνικά'),
  ExploreLanguage('es-ES', 'Spanish', 'Español'),
  ExploreLanguage('fr-FR', 'French', 'Français'),
  ExploreLanguage('gu-IN', 'Gujarati', 'ગુજરાતી'),
  ExploreLanguage('he-IL', 'Hebrew', 'עברית'),
  ExploreLanguage('hi-IN', 'Hindi', 'हिन्दी'),
  ExploreLanguage('hr-HR', 'Croatian', 'Hrvatski'),
  ExploreLanguage('hu-HU', 'Hungarian', 'Magyar'),
  ExploreLanguage('id-ID', 'Indonesian', 'Bahasa Indonesia'),
  ExploreLanguage('it-IT', 'Italian', 'Italiano'),
  ExploreLanguage('ja-JP', 'Japanese', '日本語'),
  ExploreLanguage('kn-IN', 'Kannada', 'ಕನ್ನಡ'),
  ExploreLanguage('ko-KR', 'Korean', '한국어'),
  ExploreLanguage('lv-LV', 'Latvian', 'latviešu'),
  ExploreLanguage('mk-MK', 'Macedonian', 'македонски'),
  ExploreLanguage('ml-IN', 'Malayalam', 'മലയാളം'),
  ExploreLanguage('mr-IN', 'Marathi', 'मराठी'),
  ExploreLanguage('nl-NL', 'Dutch', 'Nederlands'),
  ExploreLanguage('pa-IN', 'Punjabi', 'ਪੰਜਾਬੀ'),
  ExploreLanguage('pl-PL', 'Polish', 'Polski'),
  ExploreLanguage('pt-PT', 'Portuguese', 'Português'),
  ExploreLanguage('pt-BR', 'Portuguese (Brazil)', 'Português (Brasil)'),
  ExploreLanguage('ro-RO', 'Romanian', 'Română'),
  ExploreLanguage('ru-RU', 'Russian', 'Русский'),
  ExploreLanguage('sv-SE', 'Swedish', 'Svenska'),
  ExploreLanguage('ta-IN', 'Tamil', 'தமிழ்'),
  ExploreLanguage('te-IN', 'Telugu', 'తెలుగు'),
  ExploreLanguage('tr-TR', 'Turkish', 'Türkçe'),
  ExploreLanguage('uk-UA', 'Ukrainian', 'Українська'),
  ExploreLanguage('ur-PK', 'Urdu', 'اردو'),
  ExploreLanguage('vi-VN', 'Vietnamese', 'Tiếng Việt'),
  ExploreLanguage('zh-CN', 'Chinese', '中文'),
  ExploreLanguage('zh-TW', 'Chinese (Traditional)', '繁體中文'),
];

/// The Explore language of a fresh install, which filters TMDB's titles by
/// none: `PrefKeys.exploreLanguage`'s default.
const String kExploreDefaultLanguage = 'en-US';

/// AniList's genres a person can pick for Anime mode (Ruling 3F-9): v2's 18,
/// by AniList's own names, each its own id
/// (`a59437fb:lib/features/explore/data/explore_tmdb_provider.dart:19-80`).
const List<ExploreGenre> kExploreAniListGenres = [
  ExploreGenre('Action', 'Action'),
  ExploreGenre('Adventure', 'Adventure'),
  ExploreGenre('Comedy', 'Comedy'),
  ExploreGenre('Drama', 'Drama'),
  ExploreGenre('Ecchi', 'Ecchi'),
  ExploreGenre('Fantasy', 'Fantasy'),
  ExploreGenre('Horror', 'Horror'),
  ExploreGenre('Mahou Shoujo', 'Mahou Shoujo'),
  ExploreGenre('Mecha', 'Mecha'),
  ExploreGenre('Music', 'Music'),
  ExploreGenre('Mystery', 'Mystery'),
  ExploreGenre('Psychological', 'Psychological'),
  ExploreGenre('Romance', 'Romance'),
  ExploreGenre('Sci-Fi', 'Sci-Fi'),
  ExploreGenre('Slice of Life', 'Slice of Life'),
  ExploreGenre('Sports', 'Sports'),
  ExploreGenre('Supernatural', 'Supernatural'),
  ExploreGenre('Thriller', 'Thriller'),
];

/// The least ratings a person can pick, in whole stars out of 10 (Ruling
/// 3F-9): v2's, 5 to 9.
const List<int> kExploreRatings = [5, 6, 7, 8, 9];

/// How many years a person can pick from: [exploreYearsOf]'s.
const int _yearCount = 50;

/// The years a person can pick from on [now]: its year and the 49 before it,
/// newest first (Ruling 3F-9), as v2's filter dialog had them
/// (`e931eff8^:lib/features/explore/presentation/widgets/unified_filter_dialog.dart:575-576`).
List<int> exploreYearsOf(DateTime now) => List.unmodifiable([
  for (var back = 0; back < _yearCount; back++) now.year - back,
]);

/// TMDB mode's rows, each one of TMDB's lists, in v2's order (Ruling 3F-9;
/// EF§1.1). The day's trending, [TmdbList.trendingAll], is the hero's.
const List<TmdbList> kExploreTmdbRows = [
  TmdbList.popularMovies,
  TmdbList.trendingTv,
  TmdbList.popularTv,
  TmdbList.nowPlayingMovies,
  TmdbList.onTheAirTv,
  TmdbList.topRatedMovies,
  TmdbList.topRatedTv,
  TmdbList.airingTodayTv,
];

/// Whether a filter or the Explore language [language] narrows Movies & Shows
/// (plan 3S, decisions 16 and 18): TMDB is then asked with one filter at
/// least, and each of its lists comes from discover.
bool exploreIsNarrowed(ExploreFilters filters, {required String language}) =>
    !tmdbFiltersOf(filters, language: language).isEmpty;

/// Whether TMDB mode has a row [index]: one of [kExploreTmdbRows], and while
/// it is [narrowed] neither the trending series' nor that of those on the air
/// (plan 3S, decision 18). Discover can tell neither from the popular ones, so
/// each would be [TmdbList.popularTv]'s request once more, and its titles.
///
/// A row that is gone keeps its index, so that no other row's changes.
bool exploreHasTmdbRow(int index, {required bool narrowed}) =>
    index >= 0 &&
    index < kExploreTmdbRows.length &&
    !(narrowed &&
        const {
          TmdbList.trendingTv,
          TmdbList.onTheAirTv,
        }.contains(kExploreTmdbRows[index]));

/// Anime mode's rows: AniList's six sections, in their order (Ruling 3F-9).
const List<AniListSection> kExploreAnimeRows = AniListSection.values;

/// The most titles a row holds: one page of TMDB's or of AniList's (Ruling
/// 3F-9). The feed's bound (Ruling 3F-12).
const int kExploreRowItems = 20;

/// The most slides the hero shows (Ruling 3F-9).
const int kExploreHeroSlides = 5;

/// The fewest titles the TMDB hero shows of the popular films and series in
/// the Explore language alone, before it shows the day's trending in every
/// language instead (Ruling 3F-9; v2's rule, EF§1.2; plan 3S, decision 16). A
/// genre, a year or a rating shows what matches, one title too.
const int kExploreHeroLeast = 3;

/// The ISO 639-1 code TMDB filters titles by for the Explore language [code]
/// (Rulings 3F-9 and 3F-46; R3-41): the part before `-` of a code
/// [kExploreLanguages] lists, so `kn-IN` gives `kn` and `zh-TW` gives `zh`,
/// as v2 had it (`a59437fb:lib/core/services/tmdb_service.dart:610`).
///
/// None for en-US, the default, and none for a code the table doesn't list,
/// which v2 sent as it was. An unknown value reads the default, as an unknown
/// mode or title language does ([exploreModeOf], [aniListTitleLanguageOf];
/// Ruling 3F-8), since:
/// - a grid link's `language` arrives unchecked (Ruling 3F-4);
/// - an unlisted code would turn a direct list into discover's, with a filter
///   nobody chose.
String? exploreOriginalLanguageOf(String code) =>
    code == kExploreDefaultLanguage || !_isListed(code)
    ? null
    : code.split('-').first;

/// Whether [kExploreLanguages] lists [code], as `kn-IN`.
bool _isListed(String code) =>
    kExploreLanguages.any((language) => language.code == code);

/// [filters] as TMDB's, in the Explore language [language] (Ruling 3F-9): the
/// genre's id parsed, none when it doesn't parse, the year, the rating as the
/// least vote average, and the language's part ([exploreOriginalLanguageOf]).
TmdbFilters tmdbFiltersOf(ExploreFilters filters, {required String language}) {
  final genre = filters.genre;
  return TmdbFilters(
    genreId: genre == null ? null : int.tryParse(genre.id),
    year: filters.year,
    minRating: filters.rating?.toDouble(),
    originalLanguage: exploreOriginalLanguageOf(language),
  );
}

/// [filters] as AniList's (Ruling 3F-9): the genre by its name, the year, and
/// the rating × 10 as the score a title's average must be above, AniList's
/// `averageScore_greater`, as v2 converted it
/// (`a59437fb:lib/features/explore/data/anilist_repository.dart:301`).
AniListFilters aniListFiltersOf(ExploreFilters filters) {
  final rating = filters.rating;
  return AniListFilters(
    genre: filters.genre?.name,
    year: filters.year,
    minScore: rating == null ? null : rating * 10,
  );
}

/// The language TMDB's genre names are asked in for the app's [locale]
/// (Rulings 3F-9 and 3F-46), the locale's own variety first:
/// 1. Chinese in the Hant script gives zh-TW;
/// 2. else the locale's language and country, when [kExploreLanguages] lists
///    them, so pt_BR gives pt-BR;
/// 3. else the first of [kExploreLanguages] whose part before `-` is the
///    locale's language, so en gives en-US, hi hi-IN, kn kn-IN, zh zh-CN and
///    pt pt-PT;
/// 4. else en-US.
///
/// A genre's name is for the person to read, so it follows the app's
/// language, not the Explore language, in the app's own variety: the app
/// ships zh_Hant and pt_BR, whose readers would otherwise get zh-CN's
/// Simplified names and pt-PT's.
String exploreGenreLanguageOf(Locale locale) {
  final language = locale.languageCode;
  if (language == 'zh' && locale.scriptCode == 'Hant') return 'zh-TW';
  final country = locale.countryCode;
  if (country != null) {
    final code = '$language-$country';
    if (_isListed(code)) return code;
  }
  for (final listed in kExploreLanguages) {
    if (listed.code.split('-').first == language) return listed.code;
  }
  return kExploreDefaultLanguage;
}
