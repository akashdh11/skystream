// TMDB's lists as requests (plan 3A, Ruling 3A-15): v2's table, a direct path
// while no filter is set, discover with v2's parameters otherwise, the vote
// count by language, and the filters' value equality, which 3F keys its
// providers on. Pure: `today` is fixed at 2026-11-25.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show TmdbFilters, TmdbList, tmdbMinVoteCount;
// The package's inside names: the request a list makes.
import 'package:sky_data/src/metadata/tmdb/tmdb_lists.dart'
    show TmdbRequest, tmdbListRequest;

final DateTime _today = DateTime(2026, 11, 25);

TmdbRequest _ask(
  TmdbList list, {
  TmdbFilters filters = const TmdbFilters(),
  int page = 1,
  String language = 'en-US',
}) => tmdbListRequest(
  list,
  filters,
  page: page,
  language: language,
  today: _today,
);

/// Filters built at run time, so that two with the same fields are two
/// objects, not one canonical constant.
TmdbFilters _filters({
  int? genreId,
  int? year,
  double? minRating,
  String? originalLanguage,
}) => TmdbFilters(
  genreId: genreId,
  year: year,
  minRating: minRating,
  originalLanguage: originalLanguage,
);

/// Each single filter, set alone, with its name.
final List<(String, TmdbFilters)> _eachFilter = [
  ('a genre', _filters(genreId: 28)),
  ('a year', _filters(year: 2024)),
  ('a rating', _filters(minRating: 7.5)),
  ('a language', _filters(originalLanguage: 'kn')),
];

/// The lists with a direct path, and that path.
const Map<TmdbList, String> _direct = {
  TmdbList.trendingAll: '/trending/all/day',
  TmdbList.trendingTv: '/trending/tv/week',
  TmdbList.nowPlayingMovies: '/movie/now_playing',
  TmdbList.onTheAirTv: '/tv/on_the_air',
  TmdbList.airingTodayTv: '/tv/airing_today',
};

/// Each list's discover path and `sort_by`: v2's table.
const Map<TmdbList, (String, String)> _discover = {
  TmdbList.trendingAll: ('/discover/movie', 'popularity.desc'),
  TmdbList.trendingTv: ('/discover/tv', 'popularity.desc'),
  TmdbList.popularMovies: ('/discover/movie', 'popularity.desc'),
  TmdbList.popularTv: ('/discover/tv', 'popularity.desc'),
  TmdbList.nowPlayingMovies: ('/discover/movie', 'release_date.desc'),
  TmdbList.onTheAirTv: ('/discover/tv', 'popularity.desc'),
  TmdbList.topRatedMovies: ('/discover/movie', 'vote_average.desc'),
  TmdbList.topRatedTv: ('/discover/tv', 'vote_average.desc'),
  TmdbList.airingTodayTv: ('/discover/tv', 'first_air_date.desc'),
};

void main() {
  test(
    'with no filter, a list with a direct path asks it with language and page',
    () {
      for (final MapEntry(key: list, value: path) in _direct.entries) {
        final request = _ask(list, page: 3, language: 'hi-IN');
        expect(request.path, path, reason: '$list');
        expect(request.query, {
          'language': 'hi-IN',
          'page': '3',
        }, reason: '$list');
      }
    },
  );

  test('popular and top rated always ask discover, by popularity or by vote '
      'average', () {
    const always = {
      TmdbList.popularMovies: (
        '/discover/movie',
        'popularity.desc',
        'release_date.lte',
      ),
      TmdbList.popularTv: (
        '/discover/tv',
        'popularity.desc',
        'first_air_date.lte',
      ),
      TmdbList.topRatedMovies: (
        '/discover/movie',
        'vote_average.desc',
        'release_date.lte',
      ),
      TmdbList.topRatedTv: (
        '/discover/tv',
        'vote_average.desc',
        'first_air_date.lte',
      ),
    };
    for (final MapEntry(key: list, value: (path, sortBy, bound))
        in always.entries) {
      final request = _ask(list);
      expect(request.path, path, reason: '$list');
      expect(request.query, {
        'language': 'en-US',
        'page': '1',
        'sort_by': sortBy,
        'include_adult': 'false',
        'include_null_first_air_dates': 'false',
        bound: '2026-11-25',
        'vote_count.gte': '100',
      }, reason: '$list');
    }
  });

  test("any filter turns a list into discover, with v2's parameters", () {
    final every = _filters(
      genreId: 28,
      year: 2024,
      minRating: 7.5,
      originalLanguage: 'kn',
    );
    final movies = _ask(TmdbList.popularMovies, filters: every, page: 2);
    expect(movies.path, '/discover/movie');
    expect(movies.query, {
      'language': 'en-US',
      'page': '2',
      'sort_by': 'popularity.desc',
      'include_adult': 'false',
      'include_null_first_air_dates': 'false',
      'release_date.lte': '2026-11-25',
      'vote_count.gte': '10',
      'with_genres': '28',
      'primary_release_year': '2024',
      'vote_average.gte': '7.5',
      'with_original_language': 'kn',
    });

    final series = _ask(TmdbList.popularTv, filters: every, page: 2);
    expect(series.path, '/discover/tv');
    expect(series.query, {
      'language': 'en-US',
      'page': '2',
      'sort_by': 'popularity.desc',
      'include_adult': 'false',
      'include_null_first_air_dates': 'false',
      'first_air_date.lte': '2026-11-25',
      'vote_count.gte': '10',
      'with_genres': '28',
      'first_air_date_year': '2024',
      'vote_average.gte': '7.5',
      'with_original_language': 'kn',
    });

    // Every list, a direct one too, asks discover with any one filter set, by
    // its own sort, and sends only the filter that is set.
    for (final MapEntry(key: list, value: (path, sortBy))
        in _discover.entries) {
      for (final (name, filters) in _eachFilter) {
        final request = _ask(list, filters: filters);
        final what = '$list with $name';
        expect(request.path, path, reason: what);
        expect(request.query['sort_by'], sortBy, reason: what);
        expect(request.query.keys.where(_isFilter), hasLength(1), reason: what);
      }
    }
    // A filter's value, as v2 sent it: a whole rating keeps its point.
    expect(
      _ask(
        TmdbList.topRatedTv,
        filters: _filters(minRating: 7),
      ).query['vote_average.gte'],
      '7.0',
    );
  });

  test('a sort by date sends no vote count', () {
    for (final (list, sortBy, bound) in const [
      (TmdbList.nowPlayingMovies, 'release_date.desc', 'release_date.lte'),
      (TmdbList.airingTodayTv, 'first_air_date.desc', 'first_air_date.lte'),
    ]) {
      final request = _ask(
        list,
        filters: _filters(genreId: 16, originalLanguage: 'hi'),
      );
      expect(request.query['sort_by'], sortBy, reason: '$list');
      expect(request.query[bound], '2026-11-25', reason: '$list');
      expect(request.query, isNot(contains('vote_count.gte')), reason: '$list');
    }
    // Any other sort sends one, by the language filtered for.
    final popular = _ask(
      TmdbList.onTheAirTv,
      filters: _filters(originalLanguage: 'hi'),
    );
    expect(popular.query['vote_count.gte'], '25');
  });

  test("the minimum vote count is v2's table", () {
    expect(tmdbMinVoteCount('en'), 100);
    expect(tmdbMinVoteCount('hi'), 25);
    expect(tmdbMinVoteCount('kn'), 10);
    expect(tmdbMinVoteCount('xx'), 25);
    // The whole table: 17 major languages at 25, 8 regional ones at 10.
    for (final iso
        in 'hi ta te es fr de it ja ko ru pt zh tr ar pl nl sv'.split(' ')) {
      expect(tmdbMinVoteCount(iso), 25, reason: iso);
    }
    for (final iso in 'kn ml bn mr pa gu or as'.split(' ')) {
      expect(tmdbMinVoteCount(iso), 10, reason: iso);
    }
  });

  test("TmdbFilters' equality covers its four fields, and isEmpty is true only "
      'with none set', () {
    final every = _filters(
      genreId: 28,
      year: 2024,
      minRating: 7.5,
      originalLanguage: 'kn',
    );
    final same = _filters(
      genreId: 28,
      year: 2024,
      minRating: 7.5,
      originalLanguage: 'kn',
    );
    expect(identical(every, same), isFalse);
    expect(every, same);
    expect(every.hashCode, same.hashCode);
    for (final other in [
      _filters(year: 2024, minRating: 7.5, originalLanguage: 'kn'),
      _filters(genreId: 12, year: 2024, minRating: 7.5, originalLanguage: 'kn'),
      _filters(genreId: 28, minRating: 7.5, originalLanguage: 'kn'),
      _filters(genreId: 28, year: 2023, minRating: 7.5, originalLanguage: 'kn'),
      _filters(genreId: 28, year: 2024, originalLanguage: 'kn'),
      _filters(genreId: 28, year: 2024, minRating: 8, originalLanguage: 'kn'),
      _filters(genreId: 28, year: 2024, minRating: 7.5),
      _filters(genreId: 28, year: 2024, minRating: 7.5, originalLanguage: 'ml'),
    ]) {
      expect(every, isNot(other));
    }
    expect(_filters(), const TmdbFilters());
    expect(const TmdbFilters().isEmpty, isTrue);
    expect(every.isEmpty, isFalse);
    for (final (name, one) in _eachFilter) {
      expect(one.isEmpty, isFalse, reason: '$name set');
    }
  });
}

/// Whether [name] is one of the four filters' parameters.
bool _isFilter(String name) => const {
  'with_genres',
  'primary_release_year',
  'first_air_date_year',
  'vote_average.gte',
  'with_original_language',
}.contains(name);
