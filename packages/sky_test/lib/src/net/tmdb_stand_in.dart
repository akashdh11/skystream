import 'dart:convert';
import 'dart:io';

import 'stand_in_reply.dart';
import 'stand_in_request.dart';
import 'test_http_server.dart';

part 'tmdb_stand_in_pages.dart';

/// TMDB's API on the loopback interface, serving a synthetic catalogue, for
/// the tests of TMDB's client and for device suites.
///
/// It is a [TestHttpServer] with an exact route for each address of the
/// catalogue, made at [start]. A client reaches it through two base addresses:
/// [api], which it puts its paths after as it does `TmdbConfig.baseUrl`, and
/// [images], which its art addresses are built on. A suite passes both to the
/// client's endpoints with `toString()`.
///
/// ## The catalogue
///
/// Everything in it is made up: no title, art or answer comes from TMDB.
/// - **Films** 1 to `movies`, `Stand-in Film <id>`; **series** from 1001,
///   `Stand-in Series <id>`, each with two seasons of three episodes. Every
///   third film and every third series is in Hindi (`original_language: hi`),
///   the rest in English.
/// - **IMDb ids** are `tt90` and `tt91` and the title's id in seven digits:
///   `tt900000001` is film 1, `tt910001001` series 1001.
/// - **One person,** "Stand-in Person", known for films 1 and 2.
/// - **Genres:** four for films and four for series, each title in two,
///   named in English, or in a language [nameGenres] has named them in.
/// - **Logos:** every title has an English PNG, a Kannada PNG, a textless PNG
///   and a Hindi SVG, in that order. Film 1 has 600 more English ones after
///   them, so its details with their logos come to over 64 KiB, an answer
///   sky_net's JSON worker parses.
/// - **Art paths** are `/poster/<m|t><id>.png`, `/backdrop/…`, `/logo/…` and
///   `/still/…`, to put under [images]. Nothing serves them here.
/// - Every title and name starts "Stand-in": a film's, a series', a season's,
///   an episode's, a genre's and the person's.
///
/// ## With `titlePages`
///
/// Off unless [start] is told. A title and its seasons then say all a title's
/// page shows (plan 4D, Task 4D-1), each append only when
/// `append_to_response` names it. The lists stay as they are.
/// - **Each title** has a tagline, a country, `US` or a Hindi one's `IN`, and
///   two companies, the first with a logo. Its cast is 40 people, more than a
///   page keeps: every tenth has no part, and every seventh no photo.
/// - **A film** has a budget, a revenue, `credits` with a director who wrote
///   too, and `release_dates` whose certificates are `PG-13` in cinemas in
///   the US, `UA 13+` in India and an empty text in Great Britain.
/// - **A series** has two creators, `aggregate_credits`, where each person's
///   smaller part comes first, and `content_ratings`: `TV-14`, `UA 16+` and an
///   empty text. It has no `episode_run_time`, and its last episode's
///   `runtime`. Every other one, 1001 first, is a `Returning Series` with a
///   next episode, 4 of season 2, on `2099-12-31`, a day still to come
///   whenever a suite runs; the rest are `Ended`.
/// - **[bareFilm]** has nothing but its name. No list, search or find holds
///   it.
/// - **Videos,** also at `/movie/<id>/videos` and `/tv/<id>/videos`: in
///   English a clip, a teaser, a trailer, one on another site and an official
///   trailer, and in Hindi every odd title's official trailer.
/// - **`recommendations`:** the three titles of its kind after it, in English.
/// - **Languages:** English has every text, Hindi half of them, and any other
///   language none. In Hindi every odd title has its name and overview, every
///   even one its tagline, and every odd episode its name and overview. What
///   is missing is answered as TMDB answers it: an empty text, the title a
///   film or series has at home, a season or an episode by its number
///   (`एपिसोड 2`, `Episode 2`), its name not starting "Stand-in". The genres
///   are named as [nameGenres] names them.
///
/// ## The routes, each under `/3`
///
/// - **Seven lists,** in pages of 20 with `page`, `total_pages` and
///   `total_results`:
///   - the five direct ones: `/trending/all/day`, films and series by turns
///     with the person third; `/trending/tv/week`; `/movie/now_playing`;
///     `/tv/on_the_air`; `/tv/airing_today`. Each holds every title of its
///     kind, the most popular first. Only the two trending lists give each
///     result's `media_type`, as TMDB does.
///   - `/discover/movie` and `/discover/tv`, filtered by `with_genres` (one
///     id), `primary_release_year` or `first_air_date_year`,
///     `vote_average.gte` and `with_original_language`, and sorted by
///     `sort_by`: `popularity`, `vote_average`, `release_date` or
///     `first_air_date`, descending unless `.asc`, by popularity when it names
///     no other.
/// - **Genres:** `/genre/movie/list` and `/genre/tv/list`, in the request's
///   `language` when [nameGenres] has named the genres in it.
/// - **Search:** `/search/multi`, the titles and the person whose name holds
///   `query`, whatever its case, in trending's order. Started with
///   [searchFindsAll], it finds every title and the person, trending's whole
///   list, for any query that asks something, as a real search for a common
///   word finds a page (plan 3G, Ruling 3G-110). `/search/movie` and `/search/tv`
///   find the films and the series alone, by name, filtered as discover is
///   (plan 4G).
/// - **A title:** `/movie/<id>` and `/tv/<id>`, which append `external_ids`
///   and `images` when `append_to_response` names them. The logos are only
///   those `include_image_language` names when it is given, `null` naming the
///   textless one, as TMDB does. A film also gives its `imdb_id` itself.
/// - **A season:** `/tv/<id>/season/1` and `/tv/<id>/season/2`.
/// - **`/find/<imdb id>`** for each title, and `/find/tt0000000`, an id it
///   knows nothing of, which answers empty lists, as TMDB does.
///
/// ## How a request is answered
///
/// 1. A failure armed with [failNext] answers it, whatever it is.
/// 2. An address whose query is not UTF-8 is answered 400, in TMDB's error
///    shape, with `status_code` 47 and a message of the stand-in's own. Its
///    key can't be read either.
/// 3. Without [key] as its `api_key`, given once, it is refused: 401, with
///    TMDB's `status_code` 7. The key given twice is refused too, even when
///    both are the key.
/// 4. With an `If-None-Match` that is the answer's ETag, it is answered 304,
///    with the ETag and no body.
/// 5. Otherwise it is answered 200, with the answer as JSON and its ETag.
///
/// A fault in the stand-in itself, or a failure armed with a header dart:io
/// refuses to send, is answered 500, in TMDB's error shape with `status_code`
/// 11, so that no request is left waiting.
///
/// Each request to a route is recorded in [requests] before its answer goes,
/// with the status it was answered with. A request whose client goes away
/// before its body has arrived is neither answered nor recorded. A path with
/// no route is answered 404, with no body, by the server underneath. It is not
/// recorded, and it takes no armed failure.
///
/// ## Where it differs from TMDB
///
/// - **The method is not read:** a POST or a DELETE is answered as a GET is.
/// - **Pages:** a `page` past 500 is answered, where TMDB refuses it with
///   `status_code` 22 (the pre-flight's knowledge, not the repository's). A
///   `page` that is no number from 1 up is read as page 1, where TMDB refuses
///   it.
/// - **`/find`:** an IMDb id that is neither the catalogue's nor
///   `tt0000000` is a 404, the server's, where TMDB answers any well-formed id
///   with empty lists.
/// - **`language` changes nothing** but the genres' names [nameGenres]
///   gives, and with `titlePages` a title and its seasons: every other answer
///   is in English.
/// - **Discover** reads none of `vote_count.gte`, `release_date.lte`,
///   `first_air_date.lte` and `include_null_first_air_dates`, which every
///   title passes: each has at least 100 votes, and a date from 2000 to 2019.
/// - **`append_to_response`** serves `external_ids` and `images` alone, and
///   with `titlePages` those named above too, and leaves out any other
///   append.
/// - **`include_video_language`** adds to a series' videos alone, as TMDB
///   documents it. What TMDB does with it for a film is written nowhere, so
///   here it does nothing, and a client that relies on it shows.
/// - **Search** matches a substring, in trending's order, where TMDB ranks
///   its own way; or, with [searchFindsAll], matches everything.
/// - **The orders and figures** of the lists, popularity and trending among
///   them, are the stand-in's own.
/// - **`If-None-Match`** matches one ETag exactly, as sky_net sends it back,
///   and not a list of them, `*` or a weak tag.
/// - **A repeated `api_key`** is refused, where what TMDB does with one is not
///   recorded here.
/// - **Its own 400 and 500** carry status codes and messages of its own, in
///   TMDB's shape.
/// - **No rate limit:** a 429 comes only from [failNext].
///
/// It never prints.
final class TmdbStandIn {
  TmdbStandIn._(
    this._server,
    this.key,
    int movies,
    int series, {
    required this.searchFindsAll,
    required this.titlePages,
  }) : _films = [for (var id = 1; id <= movies; id++) _Title.film(id)],
       _series = [for (var n = 1; n <= series; n++) _Title.series(1000 + n)] {
    _routeCatalogue();
  }

  /// Starts the stand-in on the IPv4 loopback address, on a port the system
  /// picks, with [movies] films and [series] series.
  ///
  /// [key] is the only `api_key` it accepts: a made-up value the test sets,
  /// never a real key. There are at least two films, for the person to be
  /// known for, and at least one series. With [searchFindsAll], off unless
  /// given, every search that asks something finds the whole catalogue. With
  /// [titlePages], off unless given, a title says all its page shows.
  static Future<TmdbStandIn> start({
    String key = 'stand-in-key',
    int movies = 60,
    int series = 30,
    bool searchFindsAll = false,
    bool titlePages = false,
  }) async {
    if (key.isEmpty) {
      throw ArgumentError.value(key, 'key', 'must not be empty');
    }
    if (movies < 2) throw RangeError.range(movies, 2, null, 'movies');
    if (series < 1) throw RangeError.range(series, 1, null, 'series');
    return TmdbStandIn._(
      await TestHttpServer.start(),
      key,
      movies,
      series,
      searchFindsAll: searchFindsAll,
      titlePages: titlePages,
    );
  }

  final TestHttpServer _server;
  final List<_Title> _films;
  final List<_Title> _series;
  final List<StandInRequest> _requests = [];
  final List<StandInReply> _failures = [];

  /// The genres' names in each language [nameGenres] has named, by id.
  final Map<String, Map<int, String>> _genreNames = {};

  /// The `api_key` a request must give to be answered.
  final String key;

  /// Whether `/search/multi` finds every title and the person, trending's
  /// whole list in its order, 20 a page, for any query that asks something:
  /// what a real search for a common word, such as "game", finds, where the
  /// stand-in's titles, which all start "Stand-in", hold none (plan 3G,
  /// Ruling 3G-110). Off unless [start] is told: a search then finds what
  /// holds its query. An empty query finds nothing either way.
  final bool searchFindsAll;

  /// Whether a title and its seasons say all a title's page shows, in the
  /// language asked (plan 4D, Task 4D-1): "With `titlePages`" above. Off
  /// unless [start] is told.
  final bool titlePages;

  /// The film with nothing but its name, `Stand-in Film 9100`, which a
  /// stand-in started with [titlePages] answers.
  static const int bareFilm = 9100;

  /// Where the API is: `http://127.0.0.1:<port>/3`, with no trailing slash, as
  /// `TmdbConfig.baseUrl` has none.
  Uri get api => _server.base.resolve('3');

  /// Where the art would be: `http://127.0.0.1:<port>/t/p`. An art address is
  /// this, a size and an art path, as on TMDB's image host.
  Uri get images => _server.base.resolve('t/p');

  /// Every request the catalogue's routes answered so far, in the order they
  /// were answered, each with the status it was answered with.
  ///
  /// A request's [StandInRequest.query] holds the `api_key` it was sent with.
  /// A request for a path with no route is answered 404 by the
  /// [TestHttpServer] underneath, and is not here.
  List<StandInRequest> get requests => List.unmodifiable(_requests);

  /// Answers the next [times] requests with [status], [headers] and [body],
  /// whatever they ask, ahead of the key and the ETag. After them the
  /// catalogue answers again.
  ///
  /// [status] is an HTTP status, from 100 to 599. [body] goes as it is
  /// written when it is a `String`, as JSON when it is anything else, and not
  /// at all when it is null. JSON is labelled `application/json` unless
  /// [headers] give a content type of their own. A failure with a header
  /// dart:io refuses to send is answered 500 instead, in TMDB's error shape,
  /// and recorded so. [headers] with an empty name, or with `content-length`
  /// or `transfer-encoding` in any case, which the stand-in sets itself, are
  /// an [ArgumentError], and arm nothing. Failures armed by several calls
  /// answer in the order they were armed. Only a request to a routed path
  /// takes one.
  void failNext(
    int status, {
    int times = 1,
    Map<String, String> headers = const {},
    Object? body,
  }) => armStandInFailures(
    _failures,
    status,
    times: times,
    headers: headers,
    body: body,
  );

  /// Names the genres in [language] from now on, as `/genre/movie/list` and
  /// `/genre/tv/list` answer a request whose `language` is it: each genre
  /// [names] holds, by its id, takes that name there, and every other keeps
  /// its English one. A blank name is answered as it is, as TMDB answers a
  /// genre that has no name in a language. A second call for [language]
  /// replaces the first; every other language stays English.
  void nameGenres(String language, Map<int, String> names) =>
      _genreNames[language] = Map.unmodifiable(names);

  /// Stops listening and drops the connections still open.
  Future<void> close() => _server.close();

  void _routeCatalogue() {
    _route('/trending/all/day', (query) => _page(_everyone(), query));
    _route(
      '/trending/tv/week',
      (query) =>
          _page([for (final s in _series) s.item(withKind: true)], query),
    );
    _route('/movie/now_playing', (query) => _page(_items(_films), query));
    _route('/tv/on_the_air', (query) => _page(_items(_series), query));
    _route('/tv/airing_today', (query) => _page(_items(_series), query));
    _route(
      '/discover/movie',
      (query) => _page(_items(_discover(_films, query, films: true)), query),
    );
    _route(
      '/discover/tv',
      (query) => _page(_items(_discover(_series, query, films: false)), query),
    );
    _route(
      '/genre/movie/list',
      (query) => _genreList(_named(_filmGenres, query['language'])),
    );
    _route(
      '/genre/tv/list',
      (query) => _genreList(_named(_seriesGenres, query['language'])),
    );
    _route('/search/multi', (query) => _page(_search(query['query']), query));
    _route(
      '/search/movie',
      (query) => _page(_items(_searchKind(_films, query)), query),
    );
    _route(
      '/search/tv',
      (query) => _page(_items(_searchKind(_series, query)), query),
    );
    for (final title in [..._films, ..._series]) {
      final path = '/${title.kind}/${title.id}';
      _route(
        path,
        titlePages ? (query) => _titlePageOf(title, query) : title.details,
      );
      if (titlePages) _route('$path/videos', title.videos);
      _route('/find/${title.imdbId}', (_) => _found(title));
      if (!title.isFilm) {
        for (var season = 1; season <= _seasons; season++) {
          _route(
            '$path/season/$season',
            (query) => titlePages
                ? title.seasonPage(season, query)
                : title.season(season),
          );
        }
      }
    }
    if (titlePages) {
      _route('/movie/$bareFilm', _bareFilm);
      _route(
        '/movie/$bareFilm/videos',
        (_) => const {'id': bareFilm, 'results': <Object?>[]},
      );
    }
    _route('/find/tt0000000', (_) => _found(null));
  }

  /// [genres] named in [language]: by the names [nameGenres] gave it, and
  /// in English where it gave none.
  Map<int, String> _named(Map<int, String> genres, String? language) {
    final names = _genreNames[language];
    if (names == null) return genres;
    return {for (final id in genres.keys) id: names[id] ?? genres[id]!};
  }

  /// [title]'s page for [query], its genres named as the genre lists name them.
  Map<String, Object?> _titlePageOf(_Title title, Map<String, String> query) =>
      title.page(
        query,
        _named(title.isFilm ? _filmGenres : _seriesGenres, query['language']),
      );

  /// Routes `/3[path]` to [answer], which gives the body of a 200 for a
  /// request's query.
  void _route(
    String path,
    Object? Function(Map<String, String> query) answer,
  ) => _server.route(
    '/3$path',
    (request) => serveStandIn(
      request,
      failures: _failures,
      log: _requests,
      answer: (asked, query, _) => _answer(asked, query, answer),
      error: _error,
    ),
  );

  /// The answer to a request no armed failure took, from its query: each name
  /// with every value it was given.
  StandInReply _answer(
    HttpRequest request,
    Map<String, List<String>> query,
    Object? Function(Map<String, String> query) answer,
  ) {
    // The key, given once: a request that gives it twice is refused, even
    // when both are the key.
    final keys = query['api_key'];
    if (keys == null || keys.length != 1 || keys.single != key) return _refused;
    final body = utf8.encode(
      jsonEncode(
        answer({
          // A name given more than once reads its last value, as
          // `Uri.queryParameters` does.
          for (final entry in query.entries) entry.key: entry.value.last,
        }),
      ),
    );
    final etag = _etagOf(body);
    final validators = request.headers[HttpHeaders.ifNoneMatchHeader];
    if (validators != null && validators.contains(etag)) {
      return StandInReply(HttpStatus.notModified, {
        HttpHeaders.etagHeader: etag,
      });
    }
    return StandInReply(HttpStatus.ok, {
      HttpHeaders.contentTypeHeader: standInJsonType,
      HttpHeaders.etagHeader: etag,
    }, body);
  }

  /// Every title and the person, films and series by turns and the person
  /// third: trending's order, and the order search finds them in.
  List<Map<String, Object?>> _everyone() {
    final everyone = <Map<String, Object?>>[];
    for (var n = 0; n < _films.length || n < _series.length; n++) {
      if (n < _films.length) everyone.add(_films[n].item(withKind: true));
      if (n < _series.length) everyone.add(_series[n].item(withKind: true));
    }
    return everyone..insert(2, _person());
  }

  /// The person, with the two films they are known for: the first says what
  /// it is, the second does not, as TMDB's `known_for` sometimes leaves out.
  Map<String, Object?> _person() => {
    'adult': false,
    'gender': 0,
    'id': _personId,
    'known_for': [_films[0].item(withKind: true), _films[1].item()],
    'known_for_department': 'Acting',
    'media_type': 'person',
    'name': 'Stand-in Person',
    'original_name': 'Stand-in Person',
    'popularity': 50.0,
    'profile_path': null,
  };

  List<Map<String, Object?>> _search(String? query) {
    final wanted = (query ?? '').toLowerCase();
    if (wanted.isEmpty) return const [];
    if (searchFindsAll) return _everyone();
    return [
      for (final result in _everyone())
        if ((result['title'] ?? result['name'])
            .toString()
            .toLowerCase()
            .contains(wanted))
          result,
    ];
  }
}

/// How many results a page holds.
const _pageSize = 20;

/// How many seasons a series has, and how many episodes a season.
const _seasons = 2;
const _episodes = 3;

/// The person's id.
const _personId = 9001;

/// How many more English logos film 1 has than every other title.
const _moreLogos = 600;

/// The genres, by id: four for films, four for series.
const _filmGenres = {
  101: 'Stand-in Action',
  102: 'Stand-in Comedy',
  103: 'Stand-in Drama',
  104: 'Stand-in Mystery',
};
const _seriesGenres = {
  201: 'Stand-in Animation',
  202: 'Stand-in Crime',
  203: 'Stand-in Documentary',
  204: 'Stand-in Family',
};

/// The answer to a request without the key, with another, or with it twice:
/// TMDB's `status_code` 7, with a message of the stand-in's own.
final _refused = StandInReply.json(HttpStatus.unauthorized, {
  'status_code': 7,
  'status_message': 'Invalid API key: the stand-in was started with another.',
  'success': false,
});

/// An error the stand-in answers itself, in TMDB's shape, with a message of
/// its own: `status_code` 47 for a malformed request, 11 for a fault of its
/// own.
StandInReply _error(int status, String message) => StandInReply.json(status, {
  'status_code': status == HttpStatus.badRequest ? 47 : 11,
  'status_message': message,
  'success': false,
});

/// Page `page` of [results], as TMDB answers a list: the first page when the
/// query asks none or a page that is no number from 1 on, and no results past
/// the last page.
Map<String, Object?> _page(
  List<Map<String, Object?>> results,
  Map<String, String> query,
) {
  final asked = int.tryParse(query['page'] ?? '');
  final page = asked == null || asked < 1 ? 1 : asked;
  final pages = results.isEmpty
      ? 1
      : (results.length + _pageSize - 1) ~/ _pageSize;
  return {
    'page': page,
    'results': page > pages
        ? const <Object?>[]
        : results.skip((page - 1) * _pageSize).take(_pageSize).toList(),
    'total_pages': pages,
    'total_results': results.length,
  };
}

/// [titles] as a list's results, without their `media_type`.
List<Map<String, Object?>> _items(List<_Title> titles) => [
  for (final title in titles) title.item(),
];

/// Those of [titles], a kind's, whose name holds the `query` of [query], and that
/// discover keeps for it.
List<_Title> _searchKind(List<_Title> titles, Map<String, String> query) {
  final wanted = (query['query'] ?? '').toLowerCase();
  if (wanted.isEmpty) return const [];
  return [
    for (final title in _discover(titles, query, films: titles.first.isFilm))
      if (title.name.toLowerCase().contains(wanted)) title,
  ];
}

/// The [titles] discover keeps for [query], in its `sort_by` order.
List<_Title> _discover(
  List<_Title> titles,
  Map<String, String> query, {
  required bool films,
}) {
  Iterable<_Title> kept = titles;
  if (query['with_genres'] case final genre?) {
    final id = int.tryParse(genre);
    kept = kept.where((title) => title.genreIds.contains(id));
  }
  if (query[films ? 'primary_release_year' : 'first_air_date_year']
      case final year?) {
    final wanted = int.tryParse(year);
    kept = kept.where((title) => title.date.year == wanted);
  }
  if (query['vote_average.gte'] case final rating?) {
    final least = double.tryParse(rating);
    kept = kept.where((title) => least != null && title.voteAverage >= least);
  }
  if (query['with_original_language'] case final language?) {
    kept = kept.where((title) => title.originalLanguage == language);
  }
  return kept.toList()..sort(_orderOf(query['sort_by']));
}

/// The order `sort_by` names: its field, descending unless it ends `.asc`,
/// and by popularity when it names no other field. Titles that tie keep their
/// ids' order.
Comparator<_Title> _orderOf(String? sortBy) {
  final parts = (sortBy ?? '').split('.');
  final Comparator<_Title> ascending = switch (parts.first) {
    'vote_average' => (a, b) => a.voteAverage.compareTo(b.voteAverage),
    'release_date' ||
    'primary_release_date' ||
    'first_air_date' => (a, b) => a.date.compareTo(b.date),
    _ => (a, b) => a.popularity.compareTo(b.popularity),
  };
  final up = parts.length == 2 && parts.last == 'asc';
  return (a, b) {
    final order = up ? ascending(a, b) : ascending(b, a);
    return order != 0 ? order : a.id.compareTo(b.id);
  };
}

Map<String, Object?> _genreList(Map<int, String> genres) => {
  'genres': [
    for (final MapEntry(:key, :value) in genres.entries)
      {'id': key, 'name': value},
  ],
};

/// `/find`'s answer: [title] in its kind's list, or every list empty.
Map<String, Object?> _found(_Title? title) => {
  'movie_results': [
    if (title != null && title.isFilm) title.item(withKind: true),
  ],
  'person_results': const <Object?>[],
  'tv_results': [
    if (title != null && !title.isFilm) title.item(withKind: true),
  ],
  'tv_episode_results': const <Object?>[],
  'tv_season_results': const <Object?>[],
};

/// A strong ETag for [body]: its 32-bit FNV-1a hash and its length, quoted.
String _etagOf(List<int> body) {
  var hash = 0x811c9dc5;
  for (final byte in body) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  final hex = hash.toRadixString(16).padLeft(8, '0');
  return '"$hex-${body.length.toRadixString(16)}"';
}

/// A date as TMDB writes one: `YYYY-MM-DD`.
String _dayOf(DateTime date) =>
    '${date.year}-${'${date.month}'.padLeft(2, '0')}-'
    '${'${date.day}'.padLeft(2, '0')}';

/// One title of the catalogue: a film or a series.
///
/// Its figures follow from its place in its kind, `n`: 1 for film 1 and for
/// series 1001. They are spread so that a filter keeps some titles and drops
/// others, and so that each order differs from the others.
final class _Title {
  _Title.film(this.id) : isFilm = true, _n = id;
  _Title.series(this.id) : isFilm = false, _n = id - 1000;

  final bool isFilm;
  final int id;
  final int _n;

  /// `movie` or `tv`: its path and its `media_type`.
  String get kind => isFilm ? 'movie' : 'tv';

  String get name => isFilm ? 'Stand-in Film $id' : 'Stand-in Series $id';

  String get originalLanguage => _n % 3 == 0 ? 'hi' : 'en';

  String get imdbId => '${isFilm ? 'tt90' : 'tt91'}${'$id'.padLeft(7, '0')}';

  /// Released, or first aired: a day from 2000 to 2019, three titles a year
  /// for each 60 of a kind.
  DateTime get date =>
      DateTime.utc(2000 + _n * 7 % 20, 1 + _n * 5 % 12, 1 + _n * 11 % 28);

  List<int> get genreIds {
    final first = isFilm ? 101 : 201;
    return [first + _n % 4, first + (_n + 1) % 4];
  }

  /// Highest for the first of a kind, then lower with each.
  double get popularity => (100000 - _n * 37) / 100;

  /// From 5.0 to 9.9, in no order.
  double get voteAverage => (50 + _n * 37 % 50) / 10;

  int get voteCount => 100 + _n * 53 % 900;

  String get _overview =>
      '$name is a made-up ${isFilm ? 'film' : 'series'}, served to tests.';

  /// `m` for a film, `t` for a series: the letter of its art paths.
  String get _letter => isFilm ? 'm' : 't';

  /// The title as a list gives it, with its `media_type` when [withKind] is
  /// true.
  Map<String, Object?> item({bool withKind = false}) => {
    'adult': false,
    'backdrop_path': '/backdrop/$_letter$id.png',
    if (!isFilm) 'first_air_date': _dayOf(date),
    'genre_ids': genreIds,
    'id': id,
    if (withKind) 'media_type': kind,
    if (!isFilm) 'name': name,
    'original_language': originalLanguage,
    if (isFilm) 'original_title': name else 'original_name': name,
    'overview': _overview,
    'popularity': popularity,
    'poster_path': '/poster/$_letter$id.png',
    if (isFilm) 'release_date': _dayOf(date),
    if (isFilm) 'title': name,
    if (isFilm) 'video': false,
    'vote_average': voteAverage,
    'vote_count': voteCount,
  };

  /// The title's details, with what [query] appends.
  Map<String, Object?> details(Map<String, String> query) => {
    'adult': false,
    'backdrop_path': '/backdrop/$_letter$id.png',
    if (!isFilm) 'first_air_date': _dayOf(date),
    'genres': [
      for (final genre in genreIds)
        {'id': genre, 'name': (isFilm ? _filmGenres : _seriesGenres)[genre]},
    ],
    'id': id,
    if (isFilm) 'imdb_id': imdbId,
    if (!isFilm) 'last_air_date': _dayOf(_airDate(_seasons, _episodes)),
    if (!isFilm) 'name': name,
    if (!isFilm) 'number_of_episodes': _seasons * _episodes,
    if (!isFilm) 'number_of_seasons': _seasons,
    'original_language': originalLanguage,
    if (isFilm) 'original_title': name else 'original_name': name,
    'overview': _overview,
    'popularity': popularity,
    'poster_path': '/poster/$_letter$id.png',
    if (isFilm) 'release_date': _dayOf(date),
    if (isFilm) 'runtime': 80 + _n % 60,
    if (!isFilm)
      'seasons': [
        for (var season = 1; season <= _seasons; season++) _summary(season),
      ],
    'status': isFilm ? 'Released' : 'Ended',
    if (isFilm) 'title': name,
    'vote_average': voteAverage,
    'vote_count': voteCount,
    ..._appended(query),
  };

  /// What `append_to_response` asks of the two appends served.
  Map<String, Object?> _appended(Map<String, String> query) {
    final asked = {
      for (final part in (query['append_to_response'] ?? '').split(','))
        part.trim(),
    };
    return {
      if (asked.contains('external_ids'))
        'external_ids': {'id': id, 'imdb_id': imdbId},
      if (asked.contains('images'))
        'images': {
          'backdrops': const <Object?>[],
          'logos': _logos(query['include_image_language']),
          'posters': const <Object?>[],
        },
    };
  }

  /// The logos, only those of [languages] when it names any: ISO 639-1 codes
  /// and `null` for the textless one, joined with commas.
  List<Map<String, Object?>> _logos(String? languages) {
    final logos = [
      _logo('en', '/logo/$_letter$id-en.png'),
      _logo('kn', '/logo/$_letter$id-kn.png'),
      _logo(null, '/logo/$_letter$id-textless.png'),
      _logo('hi', '/logo/$_letter$id-hi.svg'),
      if (isFilm && id == 1)
        for (var n = 1; n <= _moreLogos; n++) _logo('en', '/logo/m1-en-$n.png'),
    ];
    if (languages == null) return logos;
    final wanted = {for (final part in languages.split(',')) part.trim()};
    return [
      for (final logo in logos)
        if (wanted.contains(logo['iso_639_1'] ?? 'null')) logo,
    ];
  }

  /// A season as the series' details list it.
  Map<String, Object?> _summary(int season) => {
    'air_date': _dayOf(_airDate(season, 1)),
    'episode_count': _episodes,
    'id': id * 10 + season,
    'name': 'Stand-in Season $season',
    'overview': '',
    'poster_path': '/poster/t${id}s$season.png',
    'season_number': season,
    'vote_average': voteAverage,
  };

  /// A season of the series: what the series' details say of it, but for the
  /// count, and its episodes.
  Map<String, Object?> season(int season) => {
    for (final MapEntry(:key, :value) in _summary(season).entries)
      if (key != 'episode_count') key: value,
    'episodes': [
      for (var episode = 1; episode <= _episodes; episode++)
        _episode(season, episode),
    ],
  };

  /// An episode, as its season lists it.
  Map<String, Object?> _episode(int season, int episode) => {
    'air_date': _dayOf(_airDate(season, episode)),
    'episode_number': episode,
    'id': id * 100 + season * 10 + episode,
    'name': 'Stand-in Episode $episode',
    'overview': 'Episode $episode of $name, made up.',
    'runtime': 42,
    'season_number': season,
    'show_id': id,
    'still_path': '/still/t${id}s${season}e$episode.png',
    'vote_average': voteAverage,
    'vote_count': voteCount,
  };

  /// When an episode first aired: its season a year after the one before,
  /// its episodes a week apart.
  DateTime _airDate(int season, int episode) => DateTime.utc(
    date.year + season - 1,
    date.month,
    date.day + 7 * (episode - 1),
  );
}

/// A logo, as `images.logos` lists one.
Map<String, Object?> _logo(String? language, String path) => {
  'aspect_ratio': 4.0,
  'file_path': path,
  'height': 150,
  'iso_639_1': language,
  'vote_average': 5.0,
  'vote_count': 1,
  'width': 600,
};
