import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';

/// A JSON object, as dio parses one.
typedef _Json = Map<String, dynamic>;

/// The objects under [name] in [answer].
List<_Json> _listOf(_Json answer, String name) =>
    (answer[name] as List<dynamic>).cast<_Json>();

/// The `results` of a page.
List<_Json> _resultsOf(_Json page) => _listOf(page, 'results');

/// The ids of [items], in order.
List<Object?> _idsOf(Iterable<_Json> items) => [
  for (final item in items) item['id'],
];

/// The logos a details answer appended.
List<_Json> _logosOf(_Json details) =>
    _listOf(details['images'] as _Json, 'logos');

/// A logo's language: null for a textless one.
String? _languageOf(_Json logo) => logo['iso_639_1'] as String?;

/// Matches a list whose values never rise from one to the next.
final Matcher _neverRising = predicate<List<Object?>>(
  (values) => [
    for (var i = 1; i < values.length; i++)
      (values[i - 1] as Comparable<Object?>).compareTo(values[i]),
  ].every((step) => step >= 0),
  'never rising from one value to the next',
);

void main() {
  late TmdbStandIn standIn;
  late Dio dio;

  setUp(() async {
    standIn = await TmdbStandIn.start();
    addTearDown(standIn.close);
    // A plain client that goes straight to the loopback server, whatever
    // http_proxy says, and hands back every status rather than throw on one.
    dio = Dio(BaseOptions(validateStatus: (_) => true))
      ..httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () => HttpClient()..findProxy = (_) => 'DIRECT',
      );
    // Registered second, so it runs first: the stand-in outlives its client.
    addTearDown(() => dio.close(force: true));
  });

  /// GETs [path] under the stand-in's API with [query] and [headers], and with
  /// the stand-in's key unless [keyed] is false. A key in [query] takes the
  /// place of the stand-in's.
  Future<Response<dynamic>> get(
    String path, {
    Map<String, String> query = const {},
    Map<String, String> headers = const {},
    bool keyed = true,
    ResponseType? responseType,
  }) => dio.get<dynamic>(
    '${standIn.api}$path',
    queryParameters: {if (keyed) 'api_key': standIn.key, ...query},
    options: Options(headers: headers, responseType: responseType),
  );

  /// The JSON object a keyed GET of [path] is answered with, once it is seen
  /// to be a 200.
  Future<_Json> fetch(
    String path, {
    Map<String, String> query = const {},
  }) async {
    final answer = await get(path, query: query);
    expect(answer.statusCode, HttpStatus.ok, reason: 'GET $path $query');
    return answer.data as _Json;
  }

  /// Every result of the list at [path] with [query], page after page.
  Future<List<_Json>> everyResult(
    String path, {
    Map<String, String> query = const {},
  }) async {
    final results = <_Json>[];
    for (var page = 1; ; page++) {
      final answer = await fetch(path, query: {...query, 'page': '$page'});
      results.addAll(_resultsOf(answer));
      if (page >= (answer['total_pages'] as int)) return results;
    }
  }

  test('a list answers pages of 20 with page, total_pages and total_results, '
      'and its last page is short', () async {
    final first = await fetch('/trending/tv/week', query: {'page': '1'});
    final last = await fetch('/trending/tv/week', query: {'page': '2'});
    for (final (answer, page, size) in [(first, 1, 20), (last, 2, 10)]) {
      expect(answer['page'], page);
      expect(answer['total_pages'], 2);
      expect(answer['total_results'], 30);
      expect(_resultsOf(answer), hasLength(size));
    }
    // The two pages hold every series once, in the list's order.
    expect(
      [..._idsOf(_resultsOf(first)), ..._idsOf(_resultsOf(last))],
      [for (var id = 1001; id <= 1030; id++) id],
    );
    // A page past the last holds nothing, and no page asked is the first.
    final past = await fetch('/trending/tv/week', query: {'page': '3'});
    expect(past['page'], 3);
    expect(past['total_pages'], 2);
    expect(_resultsOf(past), isEmpty);
    expect((await fetch('/trending/tv/week'))['page'], 1);
    // The films are 60 by default: three full pages.
    final films = await fetch('/movie/now_playing', query: {'page': '3'});
    expect(films['total_results'], 60);
    expect(films['total_pages'], 3);
    expect(_resultsOf(films), hasLength(20));

    // A stand-in holds the films and series start is given, from two films
    // and one series.
    final small = await TmdbStandIn.start(movies: 41, series: 1);
    addTearDown(small.close);
    Future<_Json> pageOf(String path, int page) async {
      final answer = await dio.get<dynamic>(
        '${small.api}$path',
        queryParameters: {'api_key': small.key, 'page': '$page'},
      );
      expect(answer.statusCode, HttpStatus.ok, reason: path);
      return answer.data as _Json;
    }

    final lastFilms = await pageOf('/movie/now_playing', 3);
    expect(lastFilms['total_results'], 41);
    expect(lastFilms['total_pages'], 3);
    expect(_idsOf(_resultsOf(lastFilms)), [41]);
    expect(_idsOf(_resultsOf(await pageOf('/tv/on_the_air', 1))), [1001]);
    expect((await pageOf('/trending/all/day', 1))['total_results'], 41 + 1 + 1);
    await expectLater(TmdbStandIn.start(movies: 1), throwsRangeError);
    await expectLater(TmdbStandIn.start(series: 0), throwsRangeError);
  });

  test('its seven list routes answer: the five direct paths and the two '
      'discover paths', () async {
    final films = [for (var id = 1; id <= 60; id++) id];
    final series = [for (var id = 1001; id <= 1030; id++) id];
    for (final path in ['/movie/now_playing', '/discover/movie']) {
      final results = await everyResult(path);
      expect(_idsOf(results), unorderedEquals(films), reason: path);
      expect(results, everyElement(contains('title')), reason: path);
    }
    for (final path in [
      '/trending/tv/week',
      '/tv/on_the_air',
      '/tv/airing_today',
      '/discover/tv',
    ]) {
      final results = await everyResult(path);
      expect(_idsOf(results), unorderedEquals(series), reason: path);
      expect(results, everyElement(contains('name')), reason: path);
    }
    // Trending, all, holds every film, every series and the person.
    expect(await everyResult('/trending/all/day'), hasLength(60 + 30 + 1));
    // Only trending says what each result is, as TMDB does.
    expect(
      await everyResult('/trending/tv/week'),
      everyElement(containsPair('media_type', 'tv')),
    );
    for (final path in [
      '/movie/now_playing',
      '/tv/on_the_air',
      '/tv/airing_today',
      '/discover/movie',
      '/discover/tv',
    ]) {
      expect(
        await everyResult(path),
        everyElement(isNot(contains('media_type'))),
        reason: path,
      );
    }
  });

  test("nameGenres names a language's genre lists: a name replaces the "
      'English one, a blank one is answered blank, and every other language '
      'keeps English', () async {
    List<Object?> namesOf(_Json answer) => [
      for (final genre in _listOf(answer, 'genres')) genre['name'],
    ];
    const films = [
      'Stand-in Action',
      'Stand-in Comedy',
      'Stand-in Drama',
      'Stand-in Mystery',
    ];
    const series = [
      'Stand-in Animation',
      'Stand-in Crime',
      'Stand-in Documentary',
      'Stand-in Family',
    ];
    // Made up, as every name here is: films' 101 named in Hindi, series' 202
    // blank there, as TMDB answers a genre that has no Hindi name.
    standIn.nameGenres('hi-IN', {101: 'स्टैंड-इन ऐक्शन', 202: ''});
    final hindiFilms = await fetch(
      '/genre/movie/list',
      query: {'language': 'hi-IN'},
    );
    expect(_idsOf(_listOf(hindiFilms, 'genres')), [101, 102, 103, 104]);
    expect(namesOf(hindiFilms), ['स्टैंड-इन ऐक्शन', ...films.skip(1)]);
    final hindiSeries = await fetch(
      '/genre/tv/list',
      query: {'language': 'hi-IN'},
    );
    expect(_idsOf(_listOf(hindiSeries, 'genres')), [201, 202, 203, 204]);
    expect(namesOf(hindiSeries), [series.first, '', ...series.skip(2)]);
    // en-US, a language it has not named, and none: English.
    for (final query in [
      {'language': 'en-US'},
      {'language': 'kn-IN'},
      <String, String>{},
    ]) {
      expect(
        namesOf(await fetch('/genre/movie/list', query: query)),
        films,
        reason: '$query',
      );
      expect(
        namesOf(await fetch('/genre/tv/list', query: query)),
        series,
        reason: '$query',
      );
    }
    // A second call for a language replaces the first.
    standIn.nameGenres('hi-IN', const {});
    expect(
      namesOf(await fetch('/genre/tv/list', query: {'language': 'hi-IN'})),
      series,
    );
  });

  test('trending, all, mixes films and series and holds one person', () async {
    final all = await everyResult('/trending/all/day');
    final kinds = [for (final result in all) result['media_type']];
    expect(kinds.where((kind) => kind == 'movie'), hasLength(60));
    expect(kinds.where((kind) => kind == 'tv'), hasLength(30));
    expect(kinds.where((kind) => kind == 'person'), hasLength(1));
    expect(kinds.toSet(), {'movie', 'tv', 'person'});
    // Mixed from the first page on, the person among them.
    final first = _resultsOf(await fetch('/trending/all/day'));
    expect(first.map((result) => result['media_type']).toSet(), {
      'movie',
      'tv',
      'person',
    });
    expect(
      all.singleWhere((result) => result['media_type'] == 'person')['name'],
      'Stand-in Person',
    );
    // A film has a title, a series a name.
    for (final result in all) {
      switch (result['media_type']) {
        case 'movie':
          expect(result, contains('title'));
        case 'tv':
          expect(result, contains('name'));
      }
    }
  });

  test('discover filters by genre, year, rating and original language, and '
      'sorts by sort_by', () async {
    // Unfiltered, each discover path answers its whole kind: the reference.
    final films = await everyResult('/discover/movie');
    final series = await everyResult('/discover/tv');

    /// Checks that discover at [path] with [query] answers exactly the titles
    /// of [every] that [keeps], and that the filter keeps some and drops some.
    Future<void> expectFilter(
      String path,
      List<_Json> every,
      Map<String, String> query,
      bool Function(_Json title) keeps,
    ) async {
      final kept = _idsOf(every.where(keeps));
      expect(kept, isNotEmpty, reason: '$query keeps some of $path');
      expect(kept.length, lessThan(every.length), reason: '$query drops some');
      expect(
        _idsOf(await everyResult(path, query: query)),
        unorderedEquals(kept),
        reason: '$path $query',
      );
    }

    final genre = (films.first['genre_ids'] as List<dynamic>).first as int;
    await expectFilter('/discover/movie', films, {
      'with_genres': '$genre',
    }, (title) => (title['genre_ids'] as List<dynamic>).contains(genre));
    final year = (films.first['release_date'] as String).substring(0, 4);
    await expectFilter('/discover/movie', films, {
      'primary_release_year': year,
    }, (title) => (title['release_date'] as String).startsWith(year));
    await expectFilter('/discover/movie', films, {
      'vote_average.gte': '8',
    }, (title) => (title['vote_average'] as num) >= 8);
    await expectFilter('/discover/movie', films, {
      'with_original_language': 'hi',
    }, (title) => title['original_language'] == 'hi');
    // A third of the films are Hindi.
    expect(
      await everyResult(
        '/discover/movie',
        query: {'with_original_language': 'hi'},
      ),
      hasLength(20),
    );
    // Every third film and every third series is Hindi, as the class doc
    // says: films 3, 6, … 60 and series 1003, 1006, … 1030.
    List<Object?> hindiOf(List<_Json> titles) =>
        _idsOf(titles.where((title) => title['original_language'] == 'hi'));
    expect(hindiOf(films), [for (var id = 3; id <= 60; id += 3) id]);
    expect(hindiOf(series), [for (var id = 1003; id <= 1030; id += 3) id]);
    // A series is filtered by its own genres, the year it first aired and its
    // original language.
    final tvGenre = (series.first['genre_ids'] as List<dynamic>).first as int;
    await expectFilter('/discover/tv', series, {
      'with_genres': '$tvGenre',
    }, (title) => (title['genre_ids'] as List<dynamic>).contains(tvGenre));
    final tvYear = (series.first['first_air_date'] as String).substring(0, 4);
    await expectFilter('/discover/tv', series, {
      'first_air_date_year': tvYear,
    }, (title) => (title['first_air_date'] as String).startsWith(tvYear));
    await expectFilter('/discover/tv', series, {
      'with_original_language': 'hi',
    }, (title) => title['original_language'] == 'hi');
    // The filters together keep what each keeps.
    final together = await everyResult(
      '/discover/movie',
      query: {
        'with_genres': '$genre',
        'vote_average.gte': '6',
        'with_original_language': 'en',
      },
    );
    expect(together, isNotEmpty);
    for (final title in together) {
      expect(title['genre_ids'], contains(genre));
      expect(title['vote_average'] as num, greaterThanOrEqualTo(6));
      expect(title['original_language'], 'en');
    }
    // A filter nothing passes answers an empty page.
    final none = await fetch(
      '/discover/movie',
      query: {'primary_release_year': '1900'},
    );
    expect(none['total_results'], 0);
    expect(_resultsOf(none), isEmpty);

    // sort_by orders the whole list, popularity.desc when none is given.
    List<Object?> valuesOf(List<_Json> titles, String field) => [
      for (final title in titles) title[field],
    ];
    final byPopularity = await everyResult(
      '/discover/movie',
      query: {'sort_by': 'popularity.desc'},
    );
    expect(valuesOf(byPopularity, 'popularity'), _neverRising);
    expect(_idsOf(films), _idsOf(byPopularity));
    final byRating = await everyResult(
      '/discover/movie',
      query: {'sort_by': 'vote_average.desc'},
    );
    expect(valuesOf(byRating, 'vote_average'), _neverRising);
    expect(_idsOf(byRating), isNot(_idsOf(byPopularity)));
    final byDate = await everyResult(
      '/discover/movie',
      query: {'sort_by': 'release_date.desc'},
    );
    expect(valuesOf(byDate, 'release_date'), _neverRising);
    expect(_idsOf(byDate), isNot(_idsOf(byPopularity)));
    final byPrimaryDate = await everyResult(
      '/discover/movie',
      query: {'sort_by': 'primary_release_date.desc'},
    );
    expect(_idsOf(byPrimaryDate), _idsOf(byDate));
    final risingRating = await everyResult(
      '/discover/movie',
      query: {'sort_by': 'vote_average.asc'},
    );
    expect(
      valuesOf(risingRating, 'vote_average').reversed.toList(),
      _neverRising,
    );
    final tvByDate = await everyResult(
      '/discover/tv',
      query: {'sort_by': 'first_air_date.desc'},
    );
    expect(valuesOf(tvByDate, 'first_air_date'), _neverRising);
    expect(_idsOf(tvByDate), isNot(_idsOf(series)));
  });

  test(
    "a film's details append external ids and logos only when asked",
    () async {
      final plain = await fetch('/movie/1');
      expect(plain['id'], 1);
      expect(plain['title'], 'Stand-in Film 1');
      // A film's own IMDb id, which TMDB gives whatever is appended.
      expect(plain['imdb_id'], 'tt900000001');
      expect(plain, isNot(contains('external_ids')));
      expect(plain, isNot(contains('images')));

      final ids = await fetch(
        '/movie/1',
        query: {'append_to_response': 'external_ids'},
      );
      expect(ids['external_ids'], containsPair('imdb_id', 'tt900000001'));
      expect(ids, isNot(contains('images')));

      final images = await fetch(
        '/movie/2',
        query: {'append_to_response': 'images'},
      );
      expect(images, isNot(contains('external_ids')));
      expect(_logosOf(images), hasLength(4));

      final both = await fetch(
        '/movie/2',
        query: {'append_to_response': 'external_ids,images'},
      );
      expect(both['external_ids'], containsPair('imdb_id', 'tt900000002'));
      expect(_logosOf(both), hasLength(4));
    },
  );

  test('logos are filtered by include_image_language: kn,null,en gives the '
      'Kannada, textless and English ones; en,null drops the Kannada and '
      'Hindi ones', () async {
    Future<List<_Json>> logos(String path, [String? languages]) async =>
        _logosOf(
          await fetch(
            path,
            query: {
              'append_to_response': 'images',
              'include_image_language': ?languages,
            },
          ),
        );

    // Unfiltered: an English PNG, a Kannada PNG, a textless PNG and a Hindi
    // SVG.
    final all = await logos('/movie/2');
    expect(all.map(_languageOf), ['en', 'kn', null, 'hi']);
    expect(all.map((logo) => (logo['file_path'] as String).split('.').last), [
      'png',
      'png',
      'png',
      'svg',
    ]);
    // Filtered, in the catalogue's order and not the request's.
    expect((await logos('/movie/2', 'kn,null,en')).map(_languageOf), [
      'en',
      'kn',
      null,
    ]);
    expect((await logos('/movie/2', 'en,null')).map(_languageOf), ['en', null]);
    expect((await logos('/movie/2', 'null')).map(_languageOf), [null]);
    // A series' logos too.
    expect((await logos('/tv/1001', 'kn,null,en')).map(_languageOf), [
      'en',
      'kn',
      null,
    ]);
  });

  test('a series has two seasons of three episodes', () async {
    for (final id in [1001, 1030]) {
      final details = await fetch('/tv/$id');
      expect(details['name'], 'Stand-in Series $id');
      expect(details['number_of_seasons'], 2);
      expect(details['number_of_episodes'], 6);
      final seasons = _listOf(details, 'seasons');
      expect(seasons.map((season) => season['season_number']), [1, 2]);
      expect(seasons.map((season) => season['episode_count']), [3, 3]);
      // A series has no IMDb id of its own: only its external ids hold one.
      expect(details, isNot(contains('imdb_id')));
      for (final number in [1, 2]) {
        final season = await fetch('/tv/$id/season/$number');
        expect(season['season_number'], number);
        final episodes = _listOf(season, 'episodes');
        expect(episodes.map((episode) => episode['episode_number']), [1, 2, 3]);
        expect(episodes.map((episode) => episode['season_number']), [
          number,
          number,
          number,
        ]);
        expect(episodes, everyElement(contains('still_path')));
      }
    }
    expect((await get('/tv/1001/season/3')).statusCode, HttpStatus.notFound);
    expect((await get('/tv/1001/season/0')).statusCode, HttpStatus.notFound);
  });

  test("find maps a film's and a series' IMDb ids, and answers empty lists for "
      'tt0000000, an id it does not know', () async {
    const lists = [
      'movie_results',
      'person_results',
      'tv_results',
      'tv_episode_results',
      'tv_season_results',
    ];
    Future<_Json> find(String imdbId) =>
        fetch('/find/$imdbId', query: {'external_source': 'imdb_id'});

    final film = await find('tt900000007');
    expect(film.keys, unorderedEquals(lists));
    expect(_idsOf(_listOf(film, 'movie_results')), [7]);
    expect(_listOf(film, 'movie_results').single['media_type'], 'movie');
    for (final list in lists.where((list) => list != 'movie_results')) {
      expect(film[list], isEmpty, reason: list);
    }

    final series = await find('tt910001007');
    expect(series.keys, unorderedEquals(lists));
    expect(_idsOf(_listOf(series, 'tv_results')), [1007]);
    expect(_listOf(series, 'tv_results').single['media_type'], 'tv');
    for (final list in lists.where((list) => list != 'tv_results')) {
      expect(series[list], isEmpty, reason: list);
    }

    final unknown = await find('tt0000000');
    expect(unknown.keys, unorderedEquals(lists));
    for (final list in lists) {
      expect(unknown[list], isEmpty, reason: list);
    }

    // The IMDb id a title's details append is the one find maps to it.
    for (final (kind, id, list) in [
      ('movie', 60, 'movie_results'),
      ('tv', 1030, 'tv_results'),
    ]) {
      final details = await fetch(
        '/$kind/$id',
        query: {'append_to_response': 'external_ids'},
      );
      final imdbId = (details['external_ids'] as _Json)['imdb_id'] as String;
      expect(_idsOf(_listOf(await find(imdbId), list)), [id]);
    }
  });

  test("film 1's details, with their logos, are over 64 KiB", () async {
    Future<int> sizeOf(int id, [String? languages]) async {
      final answer = await get(
        '/movie/$id',
        query: {
          'append_to_response': 'external_ids,images',
          'include_image_language': ?languages,
        },
        responseType: ResponseType.bytes,
      );
      expect(answer.statusCode, HttpStatus.ok);
      return (answer.data as List<int>).length;
    }

    expect(await sizeOf(1), greaterThan(64 * 1024));
    // Still over when only English and textless logos are asked for.
    expect(await sizeOf(1, 'en,null'), greaterThan(64 * 1024));
    // Another film's are small.
    expect(await sizeOf(2), lessThan(64 * 1024));
    // Its 600 more logos are English, after the four every title has.
    final logos = _logosOf(
      await fetch('/movie/1', query: {'append_to_response': 'images'}),
    );
    expect(logos, hasLength(604));
    expect(logos.take(4).map(_languageOf), ['en', 'kn', null, 'hi']);
    expect(logos.skip(4).map(_languageOf), everyElement('en'));
  });

  test('search matches titles whatever their case, and the '
      "person's known_for holds two films, one without media_type", () async {
    Future<List<_Json>> search(String query) =>
        everyResult('/search/multi', query: {'query': query});

    final upper = await search('STAND-IN FILM 1');
    expect(_idsOf(upper), [1, for (var id = 10; id <= 19; id++) id]);
    expect(upper, everyElement(containsPair('media_type', 'movie')));
    expect(_idsOf(await search('stand-in film 1')), _idsOf(upper));
    expect(_idsOf(await search('sEriEs 1030')), [1030]);
    // Every title and the person, in pages of 20.
    final everything = await fetch(
      '/search/multi',
      query: {'query': 'Stand-in'},
    );
    expect(everything['total_results'], 60 + 30 + 1);
    expect(everything['total_pages'], 5);
    // A query nothing matches, in any script, answers an empty page.
    for (final query in ['no such title', 'ಕನ್ನಡ', '']) {
      final none = await fetch('/search/multi', query: {'query': query});
      expect(none['total_results'], 0, reason: query);
      expect(_resultsOf(none), isEmpty, reason: query);
    }

    final person = (await search('person')).single;
    expect(person['media_type'], 'person');
    expect(person['name'], 'Stand-in Person');
    final knownFor = _listOf(person, 'known_for');
    expect(knownFor, hasLength(2));
    expect(
      knownFor.map((film) => film['title']),
      everyElement(startsWith('Stand-in Film')),
    );
    expect(
      knownFor.where((film) => film.containsKey('media_type')).single,
      containsPair('media_type', 'movie'),
    );
    expect(
      knownFor.where((film) => !film.containsKey('media_type')),
      hasLength(1),
    );
  });

  test(
    'a search of one kind finds its titles alone, by name and year',
    () async {
      Future<_Json> search(String kind, Map<String, String> query) =>
          fetch('/search/$kind', query: query);

      final films = await search('movie', {'query': 'STAND-IN FILM 1'});
      expect(_idsOf(_resultsOf(films)), [
        1,
        for (var id = 10; id <= 19; id++) id,
      ]);
      // As TMDB's own, which know their kind, they don't say it.
      expect(_resultsOf(films).first, isNot(contains('media_type')));
      final first = await search('movie', {
        'query': 'film 1',
        'primary_release_year': '2007',
      });
      expect(_idsOf(_resultsOf(first)), [1]);
      final series = await search('tv', {
        'query': 'series 1001',
        'first_air_date_year': '2007',
      });
      expect(_idsOf(_resultsOf(series)), [1001]);
      for (final (kind, query) in [
        ('movie', {'query': 'series 1001'}),
        ('tv', {'query': 'film 1'}),
        ('tv', {'query': 'series 1001', 'first_air_date_year': '2008'}),
        ('movie', {'query': ''}),
      ]) {
        final none = await search(kind, query);
        expect(none['total_results'], 0, reason: '$kind $query');
      }
    },
  );

  test('with searchFindsAll, every search that asks something finds the '
      "whole catalogue, in trending's order, 20 a page; off, as a stand-in "
      'starts, a search finds what holds its query', () async {
    // Off, as the stand-in starts: no title holds "game", so it finds none,
    // and a query some titles hold finds them alone.
    expect(standIn.searchFindsAll, isFalse);
    final none = await fetch('/search/multi', query: {'query': 'game'});
    expect(none['total_results'], 0);
    expect(_resultsOf(none), isEmpty);
    expect(
      _idsOf(await everyResult('/search/multi', query: {'query': 'film 1'})),
      [1, for (var id = 10; id <= 19; id++) id],
    );

    // On: any query that asks something finds trending's whole list.
    final all = await TmdbStandIn.start(searchFindsAll: true);
    addTearDown(all.close);
    expect(all.searchFindsAll, isTrue);
    Future<_Json> pageOf(String path, int page, [String? query]) async {
      final answer = await dio.get<dynamic>(
        '${all.api}$path',
        queryParameters: {'api_key': all.key, 'page': '$page', 'query': ?query},
      );
      expect(answer.statusCode, HttpStatus.ok, reason: '$path $query');
      return answer.data as _Json;
    }

    final first = await pageOf('/search/multi', 1, 'game');
    expect(first['page'], 1);
    expect(_resultsOf(first), hasLength(20), reason: 'a page of 20');
    expect(first['total_results'], 60 + 30 + 1);
    expect(first['total_pages'], 5);
    final found = [
      for (var page = 1; page <= 5; page++)
        ..._resultsOf(await pageOf('/search/multi', page, 'game')),
    ];
    final trending = [
      for (var page = 1; page <= 5; page++)
        ..._resultsOf(await pageOf('/trending/all/day', page)),
    ];
    expect(_idsOf(found), _idsOf(trending), reason: "trending's order");
    expect(
      _idsOf(_resultsOf(await pageOf('/search/multi', 1, 'no such title'))),
      _idsOf(_resultsOf(first)),
      reason: 'whatever it asks',
    );
    // A query that asks nothing still finds nothing.
    final empty = await pageOf('/search/multi', 1, '');
    expect(empty['total_results'], 0);
    expect(_resultsOf(empty), isEmpty);
  });

  test('a request without the key, or with another, is refused with '
      'status_code 7', () async {
    final etag = (await get('/movie/1')).headers.value('etag');
    expect(etag, isNotNull);
    for (final (refused, what) in [
      (await get('/movie/1', keyed: false), 'no key'),
      (await get('/movie/1', query: {'api_key': 'another-key'}), 'another'),
      (await get('/movie/1', query: {'api_key': ''}), 'an empty key'),
      (await get('/trending/all/day', keyed: false), 'a list'),
      (await get('/find/tt0000000', keyed: false), 'find'),
      (
        await get('/movie/1', keyed: false, headers: {'If-None-Match': etag!}),
        'a matching ETag',
      ),
    ]) {
      expect(refused.statusCode, HttpStatus.unauthorized, reason: what);
      expect(refused.data, containsPair('status_code', 7), reason: what);
      expect(refused.data, containsPair('success', false), reason: what);
      expect(refused.data, contains('status_message'), reason: what);
      expect(refused.headers.value('etag'), isNull, reason: what);
    }
    // The key given twice is refused, whichever comes first, and even when
    // both are the key: a request carries it once.
    for (final (keys, what) in [
      (['another-key', standIn.key], 'another, then the key'),
      ([standIn.key, 'another-key'], 'the key, then another'),
      ([standIn.key, standIn.key], 'the key twice'),
    ]) {
      final twice = await dio.getUri<dynamic>(
        Uri.parse('${standIn.api}/movie/1')
            .replace(queryParameters: {'api_key': keys}),
      );
      expect(twice.statusCode, HttpStatus.unauthorized, reason: what);
      expect(twice.data, containsPair('status_code', 7), reason: what);
    }

    // The key is the one the stand-in was started with.
    expect(standIn.key, 'stand-in-key');
    final other = await TmdbStandIn.start(key: 'another-made-up-key');
    addTearDown(other.close);
    expect(other.key, 'another-made-up-key');
    Future<int?> statusAt(TmdbStandIn server, String key) async =>
        (await dio.get<dynamic>(
          '${server.api}/movie/1',
          queryParameters: {'api_key': key},
        )).statusCode;
    expect(await statusAt(other, standIn.key), HttpStatus.unauthorized);
    expect(await statusAt(other, other.key), HttpStatus.ok);
    // A stand-in always has a key to ask for.
    await expectLater(TmdbStandIn.start(key: ''), throwsArgumentError);
  });

  test("a query that is not UTF-8 is answered 400 in TMDB's shape, and "
      'recorded, and the stand-in answers on', () async {
    for (final path in ['/movie/1', '/trending/all/day', '/search/multi']) {
      final answer = await dio.getUri<dynamic>(
        Uri.parse('${standIn.api}$path?api_key=${standIn.key}&x=%FF'),
      );
      expect(answer.statusCode, HttpStatus.badRequest, reason: path);
      expect(answer.data, {
        'status_code': 47,
        'status_message': isA<String>(),
        'success': false,
      }, reason: path);
    }
    // Ahead of the key, which can't be read from such a query either.
    final unkeyed = await dio.getUri<dynamic>(
      Uri.parse('${standIn.api}/movie/1?x=%C3%28'),
    );
    expect(unkeyed.statusCode, HttpStatus.badRequest);
    // Each is recorded with its status, and with no query, since none could
    // be read.
    final requests = standIn.requests;
    expect(requests.map((request) => request.path), [
      '/3/movie/1',
      '/3/trending/all/day',
      '/3/search/multi',
      '/3/movie/1',
    ]);
    expect(requests.map((request) => request.status), everyElement(400));
    expect(requests.map((request) => request.query), everyElement(isEmpty));
    // The stand-in answers on.
    expect((await get('/movie/1')).statusCode, HttpStatus.ok);
  });

  test('an unknown path is a 404', () async {
    for (final path in [
      '/movie/61',
      '/movie/0',
      '/tv/1031',
      '/tv/1000',
      '/tv/1001/season/3',
      '/genre/list',
      '/nothing',
    ]) {
      expect((await get(path)).statusCode, HttpStatus.notFound, reason: path);
    }
    // Art is not served here.
    final poster = await dio.get<dynamic>(
      '${standIn.images}/w500/poster/m1.png',
    );
    expect(poster.statusCode, HttpStatus.notFound);
  });

  test('a 200 carries an ETag, and a matching If-None-Match gets a 304 with no '
      'body', () async {
    final first = await get('/movie/2');
    expect(first.statusCode, HttpStatus.ok);
    final etag = first.headers.value('etag');
    expect(etag, matches(RegExp(r'^"[^"]+"$')), reason: 'a quoted ETag');
    // The JSON label both stand-ins share.
    expect(
      first.headers.value('content-type'),
      'application/json; charset=utf-8',
    );
    // The same answer keeps its ETag; another answer has another.
    expect((await get('/movie/2')).headers.value('etag'), etag);
    expect((await get('/movie/3')).headers.value('etag'), isNot(etag));
    final pageOne = await get('/trending/tv/week', query: {'page': '1'});
    final pageTwo = await get('/trending/tv/week', query: {'page': '2'});
    expect(pageOne.headers.value('etag'), isNot(pageTwo.headers.value('etag')));

    final again = await get(
      '/movie/2',
      headers: {'If-None-Match': etag!},
      responseType: ResponseType.bytes,
    );
    expect(again.statusCode, HttpStatus.notModified);
    expect(again.data, isEmpty);
    expect(again.headers.value('etag'), etag);
    expect(again.headers.value('content-type'), isNull);

    final stale = await get('/movie/2', headers: {'If-None-Match': '"other"'});
    expect(stale.statusCode, HttpStatus.ok);
    expect(stale.data, containsPair('id', 2));

    // Every kind of answer has one.
    for (final (path, query) in [
      ('/genre/movie/list', const <String, String>{}),
      ('/search/multi', const {'query': 'stand-in'}),
      ('/find/tt0000000', const {'external_source': 'imdb_id'}),
      ('/tv/1001/season/1', const <String, String>{}),
      ('/discover/tv', const {'sort_by': 'first_air_date.desc'}),
      ('/trending/all/day', const <String, String>{}),
    ]) {
      final answer = await get(path, query: query);
      final tag = answer.headers.value('etag');
      expect(tag, isNotNull, reason: path);
      final revalidated = await get(
        path,
        query: query,
        headers: {'If-None-Match': tag!},
        responseType: ResponseType.bytes,
      );
      expect(revalidated.statusCode, HttpStatus.notModified, reason: path);
      expect(revalidated.data, isEmpty, reason: path);
    }
  });

  test('failNext answers the next requests with its status and headers, then '
      'the catalogue again', () async {
    standIn.failNext(
      HttpStatus.serviceUnavailable,
      times: 2,
      headers: {'retry-after': '7'},
      body: {'status_code': 25},
    );
    for (final path in ['/movie/1', '/genre/movie/list']) {
      final failed = await get(path);
      expect(failed.statusCode, HttpStatus.serviceUnavailable, reason: path);
      expect(failed.headers.value('retry-after'), '7', reason: path);
      expect(failed.data, {'status_code': 25}, reason: path);
    }
    final after = await get('/movie/1');
    expect(after.statusCode, HttpStatus.ok);
    expect(after.data, containsPair('id', 1));

    // Once by default, with no body, ahead of the key check.
    standIn.failNext(HttpStatus.internalServerError);
    final bare = await get(
      '/movie/1',
      keyed: false,
      responseType: ResponseType.bytes,
    );
    expect(bare.statusCode, HttpStatus.internalServerError);
    expect(bare.data, isEmpty);
    expect((await get('/movie/1', keyed: false)).statusCode, 401);

    // A text body goes as it is written, and failures queue in the order
    // they were armed.
    standIn
      ..failNext(
        HttpStatus.internalServerError,
        headers: {'content-type': 'text/html'},
        body: '<html>busy</html>',
      )
      ..failNext(HttpStatus.unauthorized);
    final page = await get('/movie/1', responseType: ResponseType.plain);
    expect(page.statusCode, HttpStatus.internalServerError);
    expect(page.headers.value('content-type'), startsWith('text/html'));
    expect(page.data, '<html>busy</html>');
    expect((await get('/movie/1')).statusCode, HttpStatus.unauthorized);
    expect((await get('/movie/1')).statusCode, HttpStatus.ok);

    expect(
      () => standIn.failNext(HttpStatus.internalServerError, times: 0),
      throwsRangeError,
    );
    // A failure's status is an HTTP status.
    expect(() => standIn.failNext(99), throwsRangeError);
    expect(() => standIn.failNext(600), throwsRangeError);
  });

  test("a failure with a header dart:io refuses is answered 500 in TMDB's "
      'shape, and recorded', () async {
    // A name it can't take, a value it can't take: each answered 500 and
    // logged so, and the catalogue answers on. A sound header armed before
    // the refused one goes with it: the 500 carries neither. A length that
    // is no number is refused at arming (failNext's case below).
    for (final headers in [
      {'bad name': 'x'},
      {'x-probe': 'a\nb'},
    ]) {
      standIn.failNext(
        HttpStatus.serviceUnavailable,
        headers: {'retry-after': '2', ...headers},
      );
      final refused = await get('/movie/1');
      expect(refused.statusCode, HttpStatus.internalServerError);
      expect(refused.data, {
        'status_code': 11,
        'status_message': isA<String>(),
        'success': false,
      }, reason: '$headers');
      expect(refused.headers.value('retry-after'), isNull, reason: '$headers');
      expect(standIn.requests.last.status, HttpStatus.internalServerError);
    }
    expect((await get('/movie/1')).statusCode, HttpStatus.ok);
  });

  // Plan 3K (Task 3K-3; Ruling 3K-20, N1): a header that would break an
  // answer dart:io sends is refused when it is armed.
  test('failNext refuses an empty header name and the framing headers, in '
      'any case', () async {
    for (final headers in [
      {'': 'x'},
      {'Content-Length': '5'},
      {'transfer-encoding': 'gzip'},
      // One refused header refuses the whole failure, a sound one beside it.
      {'retry-after': '2', 'content-length': '5'},
    ]) {
      expect(
        () => standIn.failNext(HttpStatus.serviceUnavailable, headers: headers),
        throwsArgumentError,
        reason: '$headers',
      );
    }
    // Refused at arming, so nothing was armed: the catalogue answers.
    expect((await get('/movie/1')).statusCode, HttpStatus.ok);
    expect(standIn.requests.map((request) => request.status), [200]);
  });

  test('every request is recorded with its method, path, query, headers, time '
      'and the status it was answered with', () async {
    final before = DateTime.now();
    final fresh = await get(
      '/movie/1',
      query: {'language': 'en-US'},
      headers: {'X-Probe': 'one'},
    );
    final etag = fresh.headers.value('etag')!;
    await get(
      '/movie/1',
      query: {'language': 'en-US'},
      headers: {'If-None-Match': etag},
    );
    await get('/movie/1', keyed: false);
    standIn.failNext(HttpStatus.internalServerError);
    await get('/genre/tv/list');
    final posted = await dio.post<dynamic>(
      '${standIn.api}/search/multi',
      queryParameters: {'api_key': standIn.key, 'query': 'film'},
      data: 'a body',
    );
    final after = DateTime.now();

    final requests = standIn.requests;
    expect(requests.map((request) => request.status), [
      200,
      304,
      401,
      500,
      posted.statusCode,
    ]);
    expect(requests.map((request) => request.method), [
      'GET',
      'GET',
      'GET',
      'GET',
      'POST',
    ]);
    expect(requests.map((request) => request.path), [
      '/3/movie/1',
      '/3/movie/1',
      '/3/movie/1',
      '/3/genre/tv/list',
      '/3/search/multi',
    ]);
    expect(requests[0].query, {'api_key': 'stand-in-key', 'language': 'en-US'});
    expect(requests[2].query, isEmpty);
    expect(requests[4].query, {'api_key': 'stand-in-key', 'query': 'film'});
    expect(requests[0].headers['x-probe'], 'one');
    expect(requests[1].headers['if-none-match'], etag);
    expect(
      requests[0].headers.keys,
      everyElement(predicate<String>((name) => name == name.toLowerCase())),
    );
    expect(requests.map((request) => request.body), [
      null,
      null,
      null,
      null,
      'a body',
    ]);
    for (final request in requests) {
      expect(request.at.isBefore(before), isFalse);
      expect(request.at.isAfter(after), isFalse);
    }
    for (var i = 1; i < requests.length; i++) {
      expect(requests[i].at.isBefore(requests[i - 1].at), isFalse);
    }

    // A test cannot change the log.
    expect(() => standIn.requests.add(requests.first), throwsUnsupportedError);
    expect(() => requests.first.query['x'] = 'y', throwsUnsupportedError);
    expect(() => requests.first.headers['x'] = 'y', throwsUnsupportedError);

    // Each is a StandInRequest, whose text names the query's parameters and
    // gives none of their values, the key's among them.
    expect(requests, everyElement(isA<StandInRequest>()));
    expect('${requests[0]}', 'GET /3/movie/1 (api_key, language): 200');
    expect(
      requests.map((request) => '$request'),
      everyElement(isNot(contains(standIn.key))),
    );
    // A record keeps copies: what it was built from can change after.
    final source = {'name': 'before'};
    final record = StandInRequest(
      method: 'GET',
      path: '/3/movie/1',
      query: source,
      headers: source,
      at: before,
      status: HttpStatus.ok,
    );
    source['name'] = 'after';
    expect(record.query, {'name': 'before'});
    expect(record.headers, {'name': 'before'});
    expect(record.body, isNull);
  });

  test('every title is a made-up one', () async {
    final genres = [
      ..._listOf(await fetch('/genre/movie/list'), 'genres'),
      ..._listOf(await fetch('/genre/tv/list'), 'genres'),
    ];
    final answers = <Object?>[
      ...genres,
      for (final path in [
        '/trending/all/day',
        '/trending/tv/week',
        '/movie/now_playing',
        '/tv/on_the_air',
        '/tv/airing_today',
        '/discover/movie',
        '/discover/tv',
      ])
        ...await everyResult(path),
      ...await everyResult('/search/multi', query: {'query': 'stand-in'}),
    ];
    const appended = {'append_to_response': 'external_ids,images'};
    for (final (kind, first, last) in [('movie', 1, 60), ('tv', 1001, 1030)]) {
      for (var id = first; id <= last; id++) {
        final details = await fetch('/$kind/$id', query: appended);
        final imdbId = (details['external_ids'] as _Json)['imdb_id'];
        answers
          ..add(details)
          ..add(
            await fetch('/find/$imdbId', query: {'external_source': 'imdb_id'}),
          );
        if (kind == 'tv') {
          answers
            ..add(await fetch('/tv/$id/season/1'))
            ..add(await fetch('/tv/$id/season/2'));
        }
      }
    }

    final titles = <String>[];
    void walk(Object? node) {
      if (node is Map<String, dynamic>) {
        for (final MapEntry(:key, :value) in node.entries) {
          if (const {
                'title',
                'name',
                'original_title',
                'original_name',
              }.contains(key) &&
              value is String) {
            titles.add(value);
          }
          walk(value);
        }
      } else if (node is List<dynamic>) {
        node.forEach(walk);
      }
    }

    answers.forEach(walk);
    expect(titles, everyElement(startsWith('Stand-in')));
    // Films, series, the person, genres, seasons and episodes among them.
    expect(genres, isNotEmpty);
    expect(
      titles,
      containsAll([
        'Stand-in Film 1',
        'Stand-in Series 1001',
        'Stand-in Person',
        'Stand-in Season 1',
        'Stand-in Episode 1',
        for (final genre in genres) genre['name'],
      ]),
    );
  });

  test('api and images are on the loopback address, and every art path is a '
      'made-up one to put under images', () async {
    expect('${standIn.api}', matches(RegExp(r'^http://127\.0\.0\.1:\d+/3$')));
    expect(
      '${standIn.images}',
      matches(RegExp(r'^http://127\.0\.0\.1:\d+/t/p$')),
    );
    expect(standIn.images.port, standIn.api.port);

    final film = await fetch(
      '/movie/1',
      query: {'append_to_response': 'images'},
    );
    expect(film['poster_path'], '/poster/m1.png');
    expect(film['backdrop_path'], '/backdrop/m1.png');
    expect(
      _logosOf(film).map((logo) => logo['file_path']),
      everyElement(startsWith('/logo/m1')),
    );
    final series = await fetch('/tv/1001');
    expect(series['poster_path'], '/poster/t1001.png');
    expect(series['backdrop_path'], '/backdrop/t1001.png');
    expect(
      _listOf(series, 'seasons').map((season) => season['poster_path']),
      everyElement(startsWith('/poster/t1001')),
    );
    final season = await fetch('/tv/1001/season/1');
    expect(
      _listOf(season, 'episodes').map((episode) => episode['still_path']),
      everyElement(startsWith('/still/t1001')),
    );
  });

  // Plan 4D (Task 4D-1): what a title's page asks, for the page's own tests and
  // for the device suites.

  /// All a page may append to a title, a film's and a series' alike.
  const appends =
      'external_ids,images,credits,aggregate_credits,videos,release_dates,'
      'content_ratings';

  /// GETs a 200's JSON object from [server], with its key.
  Future<_Json> fetchFrom(
    TmdbStandIn server,
    String path, {
    Map<String, String> query = const {},
  }) async {
    final answer = await dio.get<dynamic>(
      '${server.api}$path',
      queryParameters: {'api_key': server.key, ...query},
    );
    expect(answer.statusCode, HttpStatus.ok, reason: 'GET $path $query');
    return answer.data as _Json;
  }

  /// A stand-in that serves title pages, closed when the case ends.
  Future<TmdbStandIn> startPages() async {
    final pages = await TmdbStandIn.start(titlePages: true);
    addTearDown(pages.close);
    return pages;
  }

  test('without titlePages a title says no more than its details, in English, '
      'whatever is asked', () async {
    expect(standIn.titlePages, isFalse);
    for (final (path, name) in [
      ('/movie/1', 'Stand-in Film 1'),
      ('/tv/1001', 'Stand-in Series 1001'),
    ]) {
      final details = await fetch(
        path,
        query: {'append_to_response': appends, 'language': 'hi-IN'},
      );
      expect(details['title'] ?? details['name'], name);
      for (final more in [
        'tagline',
        'budget',
        'origin_country',
        'production_companies',
        'created_by',
        'next_episode_to_air',
        'credits',
        'aggregate_credits',
        'videos',
        'release_dates',
        'content_ratings',
      ]) {
        expect(details, isNot(contains(more)), reason: path);
      }
      expect(
        (await get('$path/videos')).statusCode,
        HttpStatus.notFound,
        reason: path,
      );
    }
    expect(
      (await get('/movie/${TmdbStandIn.bareFilm}')).statusCode,
      HttpStatus.notFound,
    );
  });

  test('titlePages changes a title and its seasons alone: every list, search, '
      'genre and find answers as without it', () async {
    final pages = await startPages();
    for (final (path, query) in [
      ('/trending/all/day', <String, String>{}),
      ('/movie/now_playing', {'page': '3', 'language': 'hi-IN'}),
      ('/discover/tv', {'with_original_language': 'hi'}),
      ('/search/multi', {'query': 'series 10'}),
      ('/genre/tv/list', {'language': 'hi-IN'}),
      ('/find/tt910001001', {'external_source': 'imdb_id'}),
    ]) {
      expect(
        await fetchFrom(pages, path, query: query),
        await fetch(path, query: query),
        reason: path,
      );
    }
    // And a title still says all its details say.
    for (final path in ['/movie/2', '/tv/1002']) {
      final details = await fetch(path);
      final page = await fetchFrom(pages, path);
      for (final MapEntry(key: field, :value) in details.entries) {
        if (field == 'seasons') continue;
        expect(page[field], value, reason: '$path $field');
      }
    }
  });

  test('with titlePages a film says all its page asks: 40 people, its makers '
      'by their jobs, certificates and videos, each append only when it is '
      'named', () async {
    final pages = await startPages();
    for (final path in ['/movie/1', '/tv/1001']) {
      final bare = await fetchFrom(pages, path);
      for (final append in appends.split(',')) {
        expect(bare, isNot(contains(append)), reason: path);
      }
    }
    final film = await fetchFrom(
      pages,
      '/movie/1',
      query: {'append_to_response': appends},
    );
    // The two a film doesn't have, as TMDB leaves them out.
    expect(film, isNot(contains('aggregate_credits')));
    expect(film, isNot(contains('content_ratings')));
    expect(film['tagline'], 'The line of Stand-in Film 1.');
    expect(film['status'], 'Released');
    expect(film['budget'], 2000000);
    expect(film['revenue'], 6000000);
    expect(film['origin_country'], ['US']);
    expect(_listOf(film, 'production_countries').single['iso_3166_1'], 'US');
    expect(
      [
        for (final company in _listOf(film, 'production_companies'))
          (company['name'], company['logo_path']),
      ],
      [('Stand-in Pictures', '/company/1.png'), ('Stand-in Films', null)],
    );

    final credits = film['credits'] as _Json;
    final cast = _listOf(credits, 'cast');
    expect(cast, hasLength(40));
    expect(cast.first['name'], 'Stand-in Actor 1');
    expect(cast.first['character'], 'Stand-in Role 1');
    expect(cast.first['profile_path'], '/profile/1.png');
    // Some with no part, which TMDB writes as an empty text, and some with no
    // photo.
    expect(cast.where((person) => person['character'] == ''), hasLength(4));
    expect(
      cast.where((person) => person['profile_path'] == null),
      hasLength(5),
    );
    expect(
      [
        for (final hand in _listOf(credits, 'crew'))
          (hand['job'], hand['name']),
      ],
      [
        ('Director', 'Stand-in Director'),
        ('Producer', 'Stand-in Producer'),
        ('Story', 'Stand-in Writer 2'),
        ('Screenplay', 'Stand-in Writer 1'),
        ('Writer', 'Stand-in Director'),
      ],
    );

    expect(
      [
        for (final country in _listOf(
          film['release_dates'] as _Json,
          'results',
        ))
          (
            country['iso_3166_1'],
            [
              for (final release in _listOf(country, 'release_dates'))
                (release['certification'], release['type']),
            ].join(' '),
          ),
      ],
      [
        ('GB', '(, 3)'),
        ('US', '(, 1) (NR, 4) (PG-13, 3)'),
        ('IN', '(UA 13+, 3)'),
      ],
    );

    // Small enough that its answer needs no JSON worker.
    final second = await dio.get<List<int>>(
      '${pages.api}/movie/2',
      queryParameters: {'api_key': pages.key, 'append_to_response': appends},
      options: Options(responseType: ResponseType.bytes),
    );
    expect(second.data!.length, lessThan(64 * 1024));
  });

  test('with titlePages a series says all its page asks, and what comes next '
      'while it runs', () async {
    final pages = await startPages();
    const query = {'append_to_response': appends};
    final series = await fetchFrom(pages, '/tv/1001', query: query);
    expect(series, isNot(contains('credits')));
    expect(series, isNot(contains('release_dates')));
    expect(series, isNot(contains('budget')));
    expect(series['status'], 'Returning Series');
    expect(series['episode_run_time'], isEmpty);
    expect(series['last_episode_to_air'], containsPair('episode_number', 3));
    expect(series['last_episode_to_air'], containsPair('runtime', 42));
    expect(series['last_air_date'], '2008-06-26');
    // The next, with what TMDB has of one that hasn't aired.
    expect(
      series['next_episode_to_air'],
      allOf([
        containsPair('season_number', 2),
        containsPair('episode_number', 4),
        containsPair('name', 'Stand-in Episode 4'),
        // A day still to come, whenever the suite runs.
        containsPair('air_date', '2099-12-31'),
        containsPair('overview', ''),
        containsPair('runtime', null),
        containsPair('still_path', null),
        containsPair('vote_average', 0),
      ]),
    );
    expect(
      [for (final maker in _listOf(series, 'created_by')) maker['name']],
      ['Stand-in Creator 1', 'Stand-in Creator 2'],
    );
    final cast = _listOf(series['aggregate_credits'] as _Json, 'cast');
    expect(cast, hasLength(40));
    // Its smaller part first, so a reader has to count the episodes.
    expect(
      [
        for (final role in _listOf(cast.first, 'roles'))
          (role['character'], role['episode_count']),
      ],
      [('Stand-in Guest 1', 1), ('Stand-in Role 1', 5)],
    );
    expect(
      [
        for (final country in _listOf(
          series['content_ratings'] as _Json,
          'results',
        ))
          (country['iso_3166_1'], country['rating']),
      ],
      [('GB', ''), ('US', 'TV-14'), ('IN', 'UA 16+')],
    );

    final ended = await fetchFrom(pages, '/tv/1002', query: query);
    expect(ended['status'], 'Ended');
    expect(ended['next_episode_to_air'], isNull);
    final season = await fetchFrom(pages, '/tv/1002/season/2');
    expect(season['overview'], 'Season 2 of Stand-in Series 1002, made up.');
    expect(_listOf(ended, 'seasons').last['overview'], season['overview']);
  });

  test('with titlePages a title names three others that people like', () async {
    final pages = await startPages();
    for (final (path, kind, ids) in [
      ('/movie/1', 'movie', [2, 3, 4]),
      ('/tv/1001', 'tv', [1002, 1003, 1004]),
    ]) {
      final title = await fetchFrom(
        pages,
        path,
        query: {'append_to_response': 'recommendations'},
      );
      final others = _resultsOf(title['recommendations'] as _Json);
      expect(_idsOf(others), ids);
      expect(others, everyElement(containsPair('media_type', kind)));
      expect(await fetchFrom(pages, path), isNot(contains('recommendations')));
    }
  });

  test('with titlePages, bareFilm has nothing but its name, as TMDB answers '
      'one: empty texts, 0, null and empty lists', () async {
    final pages = await startPages();
    const id = TmdbStandIn.bareFilm;
    final film = await fetchFrom(
      pages,
      '/movie/$id',
      query: {'append_to_response': appends},
    );
    expect(film['id'], id);
    expect(film['title'], 'Stand-in Film $id');
    expect(film['original_title'], 'Stand-in Film $id');
    for (final text in ['overview', 'tagline', 'release_date']) {
      expect(film[text], '', reason: text);
    }
    for (final figure in ['budget', 'revenue', 'runtime', 'vote_average']) {
      expect(film[figure], 0, reason: figure);
    }
    for (final path in ['poster_path', 'backdrop_path', 'imdb_id']) {
      expect(film, containsPair(path, null));
    }
    for (final list in [
      'genres',
      'origin_country',
      'production_companies',
      'production_countries',
    ]) {
      expect(film[list], isEmpty, reason: list);
    }
    expect((film['credits'] as _Json)['cast'], isEmpty);
    expect((film['credits'] as _Json)['crew'], isEmpty);
    expect((film['videos'] as _Json)['results'], isEmpty);
    expect((film['release_dates'] as _Json)['results'], isEmpty);
    expect(_logosOf(film), isEmpty);
    expect(film['external_ids'], containsPair('imdb_id', null));
    expect((await fetchFrom(pages, '/movie/$id/videos'))['results'], isEmpty);
    // No list and no search holds it.
    expect(
      _resultsOf(
        await fetchFrom(pages, '/search/multi', query: {'query': '$id'}),
      ),
      isEmpty,
    );
  });

  test('with titlePages a title has half its texts in Hindi and none in '
      'another language: an empty text, the title it has at home, a numbered '
      'episode', () async {
    final pages = await startPages();
    Future<(Object?, Object?, Object?)> textsOf(
      String path,
      String language,
    ) async {
      final title = await fetchFrom(pages, path, query: {'language': language});
      return (
        title['title'] ?? title['name'],
        title['overview'],
        title['tagline'],
      );
    }

    expect(await textsOf('/movie/1', 'hi-IN'), (
      'Stand-in फ़िल्म 1',
      'Stand-in फ़िल्म 1 एक बनाई हुई फ़िल्म है।',
      '',
    ));
    expect(await textsOf('/movie/2', 'hi'), (
      'Stand-in Film 2',
      '',
      'Stand-in फ़िल्म 2 की पंक्ति।',
    ));
    expect(await textsOf('/tv/1001', 'hi-IN'), (
      'Stand-in सीरीज़ 1001',
      'Stand-in सीरीज़ 1001 एक बनाई हुई सीरीज़ है।',
      '',
    ));
    // One made in Hindi has its Hindi title, with or without its other texts,
    // and its English one in English.
    expect(await textsOf('/movie/6', 'hi-IN'), (
      'Stand-in फ़िल्म 6',
      '',
      'Stand-in फ़िल्म 6 की पंक्ति।',
    ));
    final sixth = await fetchFrom(pages, '/movie/6');
    expect(sixth['title'], 'Stand-in Film 6');
    expect(sixth['original_title'], 'Stand-in फ़िल्म 6');
    expect(sixth['original_language'], 'hi');
    expect(sixth['origin_country'], ['IN']);
    // A language nobody has written in: the title it has at home.
    expect(await textsOf('/movie/1', 'kn-IN'), ('Stand-in Film 1', '', ''));
    expect(await textsOf('/movie/6', 'kn-IN'), ('Stand-in फ़िल्म 6', '', ''));

    Future<List<(Object?, Object?)>> episodesOf(String language) async => [
      for (final episode in _listOf(
        await fetchFrom(
          pages,
          '/tv/1001/season/1',
          query: {'language': language},
        ),
        'episodes',
      ))
        (episode['name'], episode['overview']),
    ];
    expect(await episodesOf('en-US'), [
      for (var n = 1; n <= 3; n++)
        ('Stand-in Episode $n', 'Episode $n of Stand-in Series 1001, made up.'),
    ]);
    expect(await episodesOf('hi-IN'), [
      ('Stand-in एपिसोड 1', 'Stand-in सीरीज़ 1001 का एपिसोड 1।'),
      ('एपिसोड 2', ''),
      ('Stand-in एपिसोड 3', 'Stand-in सीरीज़ 1001 का एपिसोड 3।'),
    ]);
    expect(await episodesOf('kn-IN'), [
      for (var n = 1; n <= 3; n++) ('Episode $n', ''),
    ]);
    final season = await fetchFrom(
      pages,
      '/tv/1001/season/1',
      query: {'language': 'hi-IN'},
    );
    expect((season['name'], season['overview']), ('सीज़न 1', ''));

    // The genres are named as the genre lists name them.
    pages.nameGenres('hi-IN', {102: 'स्टैंड-इन कॉमेडी', 103: ''});
    expect(
      [
        for (final genre in _listOf(
          await fetchFrom(pages, '/movie/1', query: {'language': 'hi-IN'}),
          'genres',
        ))
          genre['name'],
      ],
      ['स्टैंड-इन कॉमेडी', ''],
    );
  });

  test("with titlePages the videos are those of the language asked: a series' "
      "details add include_video_language's, a film's do not", () async {
    final pages = await startPages();
    Future<List<String>> videosOf(
      String path, {
      Map<String, String> query = const {},
    }) async {
      final answer = await fetchFrom(
        pages,
        path,
        query: {'append_to_response': 'videos', ...query},
      );
      final videos = path.endsWith('/videos')
          ? answer
          : answer['videos'] as _Json;
      return [
        for (final video in _resultsOf(videos))
          '${video['iso_639_1']} ${video['site']} ${video['type']} '
              '${video['official']}',
      ];
    }

    const english = [
      'en YouTube Clip true',
      'en YouTube Teaser true',
      'en YouTube Trailer false',
      'en Vimeo Trailer true',
      'en YouTube Trailer true',
    ];
    const hindi = ['hi YouTube Trailer true'];
    const both = {'language': 'hi-IN', 'include_video_language': 'hi,en'};
    for (final (path, own) in [
      ('/movie/1', hindi),
      ('/tv/1001', hindi),
      ('/movie/2', <String>[]),
    ]) {
      expect(await videosOf(path), english, reason: path);
      expect(await videosOf('$path/videos'), english, reason: path);
      expect(
        await videosOf('$path/videos', query: {'language': 'hi-IN'}),
        own,
        reason: path,
      );
      expect(
        await videosOf(path, query: both),
        path.startsWith('/tv') ? [...english, ...hindi] : own,
        reason: path,
      );
    }
    // Each video of a title has a key of its own.
    final keys = [
      for (final video in _resultsOf(await fetchFrom(pages, '/tv/1001/videos')))
        video['key'],
    ];
    expect(keys.toSet(), hasLength(5));
  });

  test(
    'with titlePages every name is a made-up one, or a numbered one',
    () async {
      final pages = await startPages();
      final answers = <Object?>[
        for (final language in ['en-US', 'hi-IN', 'kn-IN'])
          for (final path in [
            for (final id in [1, 2, 3, 6, TmdbStandIn.bareFilm]) '/movie/$id',
            for (final id in [1001, 1002, 1003]) ...[
              '/tv/$id',
              '/tv/$id/season/1',
            ],
          ])
            await fetchFrom(
              pages,
              path,
              query: {'append_to_response': appends, 'language': language},
            ),
      ];
      final names = <String>{};
      void walk(Object? node) {
        if (node is Map<String, dynamic>) {
          for (final MapEntry(key: field, :value) in node.entries) {
            if (const {
                  'title',
                  'name',
                  'original_title',
                  'original_name',
                  'character',
                }.contains(field) &&
                value is String) {
              names.add(value);
            }
            walk(value);
          }
        } else if (node is List<dynamic>) {
          node.forEach(walk);
        }
      }

      answers.forEach(walk);
      expect(names, contains('Stand-in Actor 40'));
      expect(
        names,
        everyElement(
          anyOf(
            isEmpty,
            startsWith('Stand-in'),
            matches(RegExp(r'^(सीज़न|एपिसोड|Season|Episode) \d$')),
          ),
        ),
      );
    },
  );
}
