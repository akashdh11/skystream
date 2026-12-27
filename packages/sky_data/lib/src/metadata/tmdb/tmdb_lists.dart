import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;

/// TMDB's lists, Explore's rows as v2 asked them (plan 3A, Ruling 3A-15;
/// `lib/core/services/tmdb_service.dart:143-365` at `a59437fb`).
///
/// A list with a direct path asks it while no filter is set; every other ask
/// is discover's, with the list's sort ([tmdbListRequest]).
enum TmdbList {
  /// `/trending/all/day`: films and series of the day, a person skipped.
  trendingAll,

  /// `/trending/tv/week`.
  trendingTv,

  /// Discover's films by popularity.
  popularMovies,

  /// Discover's series by popularity.
  popularTv,

  /// `/movie/now_playing`; discover's films by release date when filtered.
  nowPlayingMovies,

  /// `/tv/on_the_air`.
  onTheAirTv,

  /// Discover's films by vote average.
  topRatedMovies,

  /// Discover's series by vote average.
  topRatedTv,

  /// `/tv/airing_today`; discover's series by first air date when filtered.
  airingTodayTv,
}

/// What a list is filtered by, each filter off while null (Ruling 3A-15).
///
/// It has value equality over its four fields, since 3F keys its providers on
/// it.
@immutable
final class TmdbFilters {
  const TmdbFilters({
    this.genreId,
    this.year,
    this.minRating,
    this.originalLanguage,
  });

  /// A TMDB genre's id: `with_genres`.
  final int? genreId;

  /// A year of release or of first airing: `primary_release_year` or
  /// `first_air_date_year`.
  final int? year;

  /// The least vote average: `vote_average.gte`.
  final double? minRating;

  /// The ISO 639-1 code of the titles' own language, as `kn`:
  /// `with_original_language`. Null for any language. It is v2's switch to
  /// discover for a language other than en-US: 3F passes the Explore
  /// language's code, and null for en-US (R3-41).
  final String? originalLanguage;

  /// Whether no filter is set.
  bool get isEmpty =>
      genreId == null &&
      year == null &&
      minRating == null &&
      originalLanguage == null;

  @override
  bool operator ==(Object other) =>
      other is TmdbFilters &&
      other.genreId == genreId &&
      other.year == year &&
      other.minRating == minRating &&
      other.originalLanguage == originalLanguage;

  @override
  int get hashCode => Object.hash(genreId, year, minRating, originalLanguage);
}

/// The least vote count discover asks of titles in the language whose ISO
/// 639-1 code is [iso], so that a regional language with few votes still
/// fills a row: v2's table (`lib/core/services/tmdb_service.dart:113-139`
/// at `a59437fb`).
///
/// 100 for English; 25 for the 17 major languages; 10 for the 8 regional ones;
/// 25 for any other.
int tmdbMinVoteCount(String iso) {
  if (iso == 'en') return 100;
  if (_majorLanguages.contains(iso)) return 25;
  if (_regionalLanguages.contains(iso)) return 10;
  return 25;
}

const Set<String> _majorLanguages = {
  'hi',
  'ta',
  'te',
  'es',
  'fr',
  'de',
  'it',
  'ja',
  'ko',
  'ru',
  'pt',
  'zh',
  'tr',
  'ar',
  'pl',
  'nl',
  'sv',
};

const Set<String> _regionalLanguages = {
  'kn',
  'ml',
  'bn',
  'mr',
  'pa',
  'gu',
  'or',
  'as',
};

/// A request to TMDB's API: a path under the API's root and its query, the
/// key not yet in it.
@immutable
final class TmdbRequest {
  const TmdbRequest(this.path, this.query);

  /// The path, such as `/discover/movie`.
  final String path;

  /// The query's parameters by name.
  final Map<String, String> query;
}

/// The request for page [page] of [list] in [language] with [filters], on
/// [today], a local date (Ruling 3A-15). The client gives it `clock.now()`.
///
/// - **A direct list:** with no filter, a list with a direct path asks that
///   path with `language` and `page`.
/// - **Discover,** otherwise: `/discover/<kind>` with `language`, `page`, the
///   list's `sort_by`, `include_adult=false`,
///   `include_null_first_air_dates=false`, and the upper bound of release,
///   `release_date.lte` for films or `first_air_date.lte` for series, at
///   [today] as `YYYY-MM-DD`. Then `vote_count.gte`, [tmdbMinVoteCount] of the
///   language filtered for or of English, unless the list sorts by date. Then
///   each filter that is set.
///
/// The date bound changes at local midnight, so the client's cache key leaves
/// it out (Ruling 3A-14).
TmdbRequest tmdbListRequest(
  TmdbList list,
  TmdbFilters filters, {
  required int page,
  required String language,
  required DateTime today,
}) {
  final row = _rowOf(list);
  final direct = row.direct;
  if (filters.isEmpty && direct != null) {
    return TmdbRequest(
      direct,
      Map.unmodifiable({'language': language, 'page': '$page'}),
    );
  }
  final films = row.kind == TmdbKind.movie;
  final byDate =
      row.sortBy.startsWith('release_date') ||
      row.sortBy.startsWith('first_air_date');
  return TmdbRequest(
    '/discover/${row.kind.name}',
    Map.unmodifiable({
      'language': language,
      'page': '$page',
      'sort_by': row.sortBy,
      'include_adult': 'false',
      'include_null_first_air_dates': 'false',
      films ? 'release_date.lte' : 'first_air_date.lte': _dayOf(today),
      if (!byDate)
        'vote_count.gte':
            '${tmdbMinVoteCount(filters.originalLanguage ?? 'en')}',
      if (filters.genreId case final genreId?) 'with_genres': '$genreId',
      if (filters.year case final year?)
        films ? 'primary_release_year' : 'first_air_date_year': '$year',
      if (filters.minRating case final minRating?)
        'vote_average.gte': '$minRating',
      'with_original_language': ?filters.originalLanguage,
    }),
  );
}

/// The kind of the items [list] answers with [filters]: its kind on discover,
/// or null for `/trending/all/day`, asked with no filter, whose items each
/// name their own (`media_type`), a person among them.
TmdbKind? tmdbListKind(TmdbList list, TmdbFilters filters) =>
    list == TmdbList.trendingAll && filters.isEmpty ? null : _rowOf(list).kind;

/// v2's table (Ruling 3A-15): a list's direct path, null for a list that is
/// always discover's, its kind on discover, and discover's `sort_by`.
({String? direct, TmdbKind kind, String sortBy}) _rowOf(TmdbList list) =>
    switch (list) {
      TmdbList.trendingAll => (
        direct: '/trending/all/day',
        kind: TmdbKind.movie,
        sortBy: 'popularity.desc',
      ),
      TmdbList.trendingTv => (
        direct: '/trending/tv/week',
        kind: TmdbKind.tv,
        sortBy: 'popularity.desc',
      ),
      TmdbList.popularMovies => (
        direct: null,
        kind: TmdbKind.movie,
        sortBy: 'popularity.desc',
      ),
      TmdbList.popularTv => (
        direct: null,
        kind: TmdbKind.tv,
        sortBy: 'popularity.desc',
      ),
      TmdbList.nowPlayingMovies => (
        direct: '/movie/now_playing',
        kind: TmdbKind.movie,
        sortBy: 'release_date.desc',
      ),
      TmdbList.onTheAirTv => (
        direct: '/tv/on_the_air',
        kind: TmdbKind.tv,
        sortBy: 'popularity.desc',
      ),
      TmdbList.topRatedMovies => (
        direct: null,
        kind: TmdbKind.movie,
        sortBy: 'vote_average.desc',
      ),
      TmdbList.topRatedTv => (
        direct: null,
        kind: TmdbKind.tv,
        sortBy: 'vote_average.desc',
      ),
      TmdbList.airingTodayTv => (
        direct: '/tv/airing_today',
        kind: TmdbKind.tv,
        sortBy: 'first_air_date.desc',
      ),
    };

/// [date]'s day as TMDB writes one: `YYYY-MM-DD`.
String _dayOf(DateTime date) =>
    '${'${date.year}'.padLeft(4, '0')}-${'${date.month}'.padLeft(2, '0')}-'
    '${'${date.day}'.padLeft(2, '0')}';
