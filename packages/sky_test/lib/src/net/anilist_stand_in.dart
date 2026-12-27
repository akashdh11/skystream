import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'stand_in_reply.dart';
import 'stand_in_request.dart';
import 'test_http_server.dart';

part 'anilist_stand_in_pages.dart';

/// AniList's GraphQL API and ani.zip's mappings on the loopback interface,
/// serving a synthetic catalogue of anime, for the tests of AniList's client
/// and for device suites.
///
/// It is a [TestHttpServer] with two routes, made at [start]: AniList's
/// endpoint, `/`, which is [graphQl], and ani.zip's `/mappings`, under
/// [aniZip]. A suite passes both to the client's endpoints with `toString()`.
///
/// ## The catalogue
///
/// Everything in it is made up: no title, cover, description or id comes from
/// AniList or ani.zip. Its titles are ids 1 to `anime`, and each figure follows
/// from the id:
/// - **Titles:** English `Stand-in Anime <id>`, but none for every seventh id;
///   romaji `Sutandoin <id>`; native `テスト作品<id>`, a made-up stem in
///   Japanese script, then the id.
/// - **Status,** by `id % 3`: 1 `RELEASING`, 2 `FINISHED`, 0
///   `NOT_YET_RELEASED`. **Format,** by `id % 4`: 1 `TV`, 2 `ONA`, 3 `OVA`,
///   0 `MOVIE`.
/// - **Season:** the eight quarters of the two years up to the date [start]
///   is given, else up to the day it starts, by `DateTime.now()`. Ids 1 to 4
///   are that quarter's, 5 to 8 the one before's, and so on, four to a
///   quarter, back to 29 to 32, seven quarters back; then 33 to 36 are its
///   quarter's again. A quarter is the calendar's, as AniList's client asks
///   it: January to March is `WINTER`, April to June `SPRING`, July to
///   September `SUMMER` and October to December `FALL`, each of its own year.
/// - **Start date:** the first month of its quarter, on day `1 + id % 28`.
/// - **Score:** `averageScore` is `40 + id * 37 % 56`, from 40 to 95.
/// - **Genres:** two of `Action`, `Comedy`, `Drama`, `Fantasy` and `Romance`,
///   names from AniList's genre list: the one at `id % 5` in that order, and
///   the next. Id 1 is `Comedy` and `Drama`; id 4 `Romance` and `Action`.
/// - **Art,** each address under the `art` [start] is given, else under
///   [graphQl]: the cover's `extraLarge` at `cover/<id>.png` and its `large`
///   at `cover/<id>-large.png`; the banner at `banner/<id>.jpg`; ani.zip's
///   fanart at `fanart/<id>.jpg` and its clear logo at `clearlogo/<id>.png`.
///   The stand-in serves none of them. A device suite gives it a poster
///   server's AniList root (plan 3F, Ruling 3F-26), which serves each at
///   these paths.
/// - **Details** add:
///   - the description below, HTML as AniList's are;
///   - `episodes`, and `duration` in minutes, by format: `TV` 12 of 24, `ONA`
///     10 of 15, `OVA` 6 of 30, `MOVIE` 1 of 100;
///   - `nextAiringEpisode`: `{episode: episodes ~/ 2 + 1}` while `RELEASING`,
///     `{episode: 1}` while `NOT_YET_RELEASED`, and null once `FINISHED`.
/// - **Mappings:** `anilist_id`; `themoviedb_id` `5000 + id`, but none for
///   every fifth id; and `imdb_id`, `tt92` and the id in seven digits. Then
///   two images: the `Fanart`, then the `Clearlogo`. A test that links the
///   catalogue to TMDB's stand-in gives [start] `tmdbIdOf` or `imdbIdOf`,
///   which then set those ids instead, for every title.
///
/// A title's description, `<title>` being its English title, else its romaji:
///
/// ```html
/// <i><title></i> is a made-up anime, served to tests &amp; nothing else.<br><br>It&#039;s テスト作品<id> in Japanese.
/// ```
///
/// ## With `titlePages`
///
/// Off unless [start] is told. `Details` and ani.zip then say all that the
/// page of an anime not linked to TMDB shows (plan 4D, Task 4D-1). The lists
/// stay as they are.
/// - **`Details`** add `characters`, 30 in AniList's order, two of them
///   `MAIN`: every fifth has no picture, and every seventh no Japanese voice;
///   `studios`, one; `trailer`, on YouTube; `countryOfOrigin`, by `id % 4`:
///   1 `JP`, 2 `KR`, 3 `CN`, 0 `TW`; and `endDate`, once `FINISHED`.
///   `nextAiringEpisode` has its `airingAt`: a title airs weekly at 15:00
///   UTC, on its start date's weekday, and the next airing is always after the
///   date [start] is given, whatever the start date. Half of one `RELEASING`
///   has aired. `streamingEpisodes` are those that have aired, the last first,
///   as `Episode 5 - Stand-in Episode 5`.
/// - **ani.zip** adds `episodes`: those that have aired, `1` and on, and a
///   special, `S1`, once one has. Every third has no English name, and its
///   text under `summary`.
/// - **Their pictures** are at `character/<n>.png`, `voice/<n>.png`,
///   `streaming/<id>-<n>.png` and `episode/<id>-<n>.jpg`, beside the art.
///
/// ## AniList: `POST /`
///
/// The body is JSON, `{query, variables}`. The first `query (\w+)` in `query`
/// names the operation, and `variables` give its arguments:
/// - **`Section`** keeps the titles that pass each of `status`, `statusIn`,
///   `format`, `season`, `seasonYear`, `genre` (a genre's name) and `minScore`
///   (a score strictly above it), orders them by `sort`, and answers
///   `data.Page`: page `page` (from 1) of `perPage` titles, with
///   `pageInfo.hasNextPage`.
/// - **`Search`** answers the same page of the titles whose English, romaji or
///   native title holds `search`, whatever its case.
/// - **`Details`** answers `data.Media`, the title `id`. For an id the
///   catalogue doesn't hold, it answers 404 with AniList's
///   `{"errors":[{"message":"Not Found.","status":404}],"data":{"Media":null}}`.
///
/// A variable that is absent, or null, filters nothing: Search without
/// `search` finds every title, and Details without `id` answers title 1. A
/// variable that the operation doesn't have is ignored, as GraphQL ignores it.
/// `page` is 1 when absent.
/// `perPage` is 50 when it is above 50, as AniList caps it, and when it is
/// absent.
///
/// A list comes in id order unless `sort` names another:
/// - `TRENDING_DESC`: the newest quarter first, then the highest score;
/// - `POPULARITY_DESC`: the oldest quarter first, then the highest score;
/// - `SCORE_DESC`: the highest score first;
/// - `START_DATE_DESC`: the latest start date first;
/// - `SEARCH_MATCH`: id order.
///
/// Several sorts order by each in turn, and titles that tie come by id. One
/// sort alone, not in a list, is a list of one, as GraphQL coerces it.
///
/// A title in a list holds `id`, `title { romaji english native }`,
/// `coverImage { extraLarge large }`, `bannerImage`, `format`, `status`,
/// `season`, `seasonYear`, `startDate { year }`, `averageScore` and `genres`:
/// the fields AniList's client asks. Details add `description`, `episodes`,
/// `duration`, `startDate { year month day }` and `nextAiringEpisode
/// { episode }`.
///
/// ## ani.zip: `GET /mappings?anilist_id=<id>`
///
/// It answers the title's mappings, or 404 for an id the catalogue doesn't
/// hold.
///
/// ## How a request is answered
///
/// 1. A failure armed with [failNext] answers it, whatever it is.
/// 2. A malformed request is answered 400, AniList's with its `errors` shape
///    and ani.zip's with `{"error": <why>}`. A request is malformed when:
///    - its address's query is not UTF-8;
///    - it asks AniList, and is not a POST; or its body is not JSON in UTF-8,
///      or no JSON object; or its `query` is not text, or names no operation
///      of the three; or its `variables` are no object;
///    - a variable is of the wrong type: `page`, `perPage`, `seasonYear`,
///      `minScore` and `id` are 32-bit Ints; `genre` and `search` are text;
///      `status`, `statusIn`, `format` and `season` hold AniList's values, and
///      `sort` the five above;
///    - its `page` or its `perPage` is below 1;
///    - it asks ani.zip, and is not a GET, or does not give `anilist_id` once,
///      as digits.
/// 3. Otherwise it is answered as above, as JSON.
///
/// A fault in the stand-in itself, or a failure armed with a header dart:io
/// refuses to send, is answered 500, in its route's error shape, so that no
/// request is left waiting.
///
/// Each request to a route is recorded in [requests] before its answer goes:
/// a failure's, a 400 and a 404 among them. A request whose client goes away
/// before its body has arrived is neither answered nor recorded. A path with
/// no route is answered 404, with no body, by the server underneath. It is not
/// recorded, and it takes no armed failure.
///
/// ## Where it differs from AniList and ani.zip
///
/// - It reads only the operation's name from `query`, never its fields or its
///   arguments. Every answer has the fields above, whatever the text asks; and
///   every title is an `ANIME` and not adult, as the client's text asks.
///   `pageInfo` holds `hasNextPage` alone.
/// - It answers only `Section`, `Search` and `Details`, named exactly, and
///   refuses every other query with a 400, where AniList answers a query of
///   any name or of none: an anonymous query, such as the live check's own
///   `{ Page(perPage: 1) { pageInfo { hasNextPage } } }`, or a renamed one, is
///   a 400 here and a 200 at AniList.
/// - `Details` without an `id` answers title 1, a reading of its own: what
///   AniList's `Media` answers with no argument is not recorded here. So a
///   `Details` of title 1 can't show a client that drops or misspells `id`.
/// - `minScore` keeps a score strictly above it, as the name of the argument
///   it stands for, `averageScore_greater`, says: AniList's own reading is not
///   recorded here.
/// - Search matches a substring, where AniList's search is fuzzy, and in id
///   order, where AniList's `SEARCH_MATCH` ranks by relevance. It reads only
///   `search`, `page` and `perPage`.
/// - It serves five sorts, and refuses any other with a 400, where AniList
///   knows many more. A list with no sort, and titles that tie, come in id
///   order. The trending and popularity orders are the stand-in's own.
/// - A title not yet released has a score, a start date and a season like any
///   other, so `minScore` can keep it, where AniList gives such a title no
///   score.
/// - `genre` matches a genre's name exactly, case and all.
/// - It refuses a `page` or a `perPage` below 1, and a null among `sort`'s or
///   `statusIn`'s values, and it takes an absent `perPage` as 50, where what
///   AniList does is not recorded here. An empty `statusIn` keeps no title.
/// - Its 400s carry messages of its own and no `locations`. ani.zip's 400 and
///   404 bodies are made up.
/// - It reads no request's content type or other headers.
/// - It has no rate limit and sends no rate headers (`X-RateLimit-*`): a 429
///   comes only from [failNext].
/// - ani.zip's answer holds the three ids and the two images, and with
///   `titlePages` its episodes: none of its titles or other ids.
/// - Its quarters are fixed when it starts, from the date [start] is given or
///   from today's: a test that runs across the turn of a quarter keeps the
///   quarters of its start.
///
/// It never prints.
final class AniListStandIn {
  AniListStandIn._(
    this._server,
    int anime,
    List<(String, int)> quarters,
    this._tmdbIdOf,
    this._imdbIdOf,
    this._art, {
    required this._now,
    required this.titlePages,
  }) : _catalogue = [
         for (var id = 1; id <= anime; id++)
           _Anime(id, quarters[(id - 1) ~/ 4 % quarters.length]),
       ] {
    _server
      ..route('/', (request) => _serve(request, _graphQl, _graphQlError))
      ..route(
        '/mappings',
        (request) => _serve(request, _mapping, _aniZipError),
      );
  }

  /// Starts the stand-in on the IPv4 loopback address, on a port the system
  /// picks, with [anime] titles: at least one.
  ///
  /// [now] is the date its eight quarters count back from: today's, by
  /// `DateTime.now()`, when it is null. A test that fakes the clock gives the
  /// date it fakes, so the seasons it asks stay the stand-in's, whatever the
  /// real date.
  ///
  /// [tmdbIdOf] and [imdbIdOf] link the catalogue to TMDB's stand-in (plan
  /// 3K, Ruling 3K-20): each, when it is given, sets ani.zip's
  /// `themoviedb_id` or `imdb_id` of every title to what it gives for the
  /// title's AniList id, sent as it is, and leaves the id out of the title's
  /// mappings when it gives null. Without them the catalogue's own rule
  /// stands: `5000 + id`, but none for every fifth id, and `tt92` and the id
  /// in seven digits. So a test names the TMDB stand-in's films and series,
  /// and can give a title a TMDB id and an IMDb id that name two different
  /// titles.
  ///
  /// [art] is where its art addresses start (plan 3F, Ruling 3F-26): given,
  /// each sits under it, at the stand-in's own paths, with one slash between,
  /// whether [art] ends in one or not; absent, each sits under [graphQl], as
  /// before. A device suite gives a poster server's AniList root, which
  /// serves the art, so a card's cover and a hero's banner show.
  ///
  /// With [titlePages], off unless given, `Details` and ani.zip say all that
  /// the page of an anime not linked to TMDB shows.
  static Future<AniListStandIn> start({
    int anime = 120,
    DateTime? now,
    int? Function(int anilistId)? tmdbIdOf,
    String? Function(int anilistId)? imdbIdOf,
    Uri? art,
    bool titlePages = false,
  }) async {
    if (anime < 1) throw RangeError.range(anime, 1, null, 'anime');
    final today = now ?? DateTime.now();
    return AniListStandIn._(
      await TestHttpServer.start(),
      anime,
      _quartersFrom(today),
      tmdbIdOf,
      imdbIdOf,
      art,
      now: today,
      titlePages: titlePages,
    );
  }

  final TestHttpServer _server;
  final List<_Anime> _catalogue;

  /// The date [start] was given, or the one it started on.
  final DateTime _now;

  /// Whether `Details` and ani.zip say all that the page of an anime not
  /// linked to TMDB shows (plan 4D, Task 4D-1): "With `titlePages`" above. Off
  /// unless [start] is told.
  final bool titlePages;

  /// The TMDB id and the IMDb id ani.zip gives each title, from its AniList
  /// id, when [start] was given them: null for the catalogue's own.
  final int? Function(int anilistId)? _tmdbIdOf;
  final String? Function(int anilistId)? _imdbIdOf;
  final List<StandInRequest> _requests = [];
  final List<StandInReply> _failures = [];

  /// AniList's endpoint: `http://127.0.0.1:<port>/`. A GraphQL request is a
  /// POST to it.
  Uri get graphQl => _server.base;

  /// ani.zip's base: `http://127.0.0.1:<port>`, with no trailing slash, as
  /// ani.zip's own has none. The mappings are at `<aniZip>/mappings`.
  Uri get aniZip => _server.base.replace(path: '');

  /// Every request the two routes answered so far, in the order they were
  /// answered, each with the status it was answered with.
  ///
  /// A GraphQL request's [StandInRequest.body] is its JSON, which names its
  /// operation and holds its variables. A request for a path with no route is
  /// answered 404 by the [TestHttpServer] underneath, and is not here.
  List<StandInRequest> get requests => List.unmodifiable(_requests);

  /// Answers the next [times] requests with [status], [headers] and [body],
  /// whatever they ask, ahead of every check. After them the catalogue
  /// answers again.
  ///
  /// [status] is an HTTP status, from 100 to 599. [body] goes as it is
  /// written when it is a `String`, as JSON when it is anything else, and not
  /// at all when it is null. JSON is labelled `application/json` unless
  /// [headers] give a content type of their own. A failure with a header
  /// dart:io refuses to send is answered 500 instead, in its route's error
  /// shape, and recorded so. [headers] with an empty name, or with
  /// `content-length` or `transfer-encoding` in any case, which the stand-in
  /// sets itself, are an [ArgumentError], and arm nothing.
  ///
  /// Failures armed by several calls answer in the order they were armed.
  /// AniList's and ani.zip's routes take them from one queue: the next request
  /// to either takes the next failure. Only a request to a routed path takes
  /// one.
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

  /// Stops listening and drops the connections still open.
  Future<void> close() => _server.close();

  /// Where the art [start] was given to put its addresses under, or null to
  /// put them under [graphQl].
  final Uri? _art;

  /// Where the art addresses start, as text ending in a slash: the art
  /// [start] was given, else [graphQl].
  String get _base => switch (_art) {
    null => '${_server.base}',
    final art when art.path.endsWith('/') => '$art',
    final art => '$art/',
  };

  /// Answers [request] by [answer], or by an armed failure, and logs it.
  Future<void> _serve(
    HttpRequest request,
    StandInAnswer answer,
    StandInError error,
  ) => serveStandIn(
    request,
    failures: _failures,
    log: _requests,
    answer: answer,
    error: error,
  );

  /// AniList's endpoint: a GraphQL request, answered by its operation's name.
  StandInReply _graphQl(
    HttpRequest request,
    Map<String, List<String>> query,
    List<int> body,
  ) {
    if (request.method != 'POST') {
      throw const StandInMalformed(
        'AniList takes a GraphQL request as a POST.',
      );
    }
    final Object? asked;
    try {
      asked = jsonDecode(utf8.decode(body));
    } on FormatException {
      throw const StandInMalformed('The body is not JSON in UTF-8.');
    }
    if (asked is! Map<String, Object?>) {
      throw const StandInMalformed('The body is no JSON object.');
    }
    final text = asked['query'];
    if (text is! String) {
      throw const StandInMalformed('The body holds no query.');
    }
    final variables = _Variables(switch (asked['variables']) {
      null => const <String, Object?>{},
      final Map<String, Object?> given => given,
      _ => throw const StandInMalformed('The variables are no JSON object.'),
    });
    return switch (_operation.firstMatch(text)?.group(1)) {
      'Section' => _section(variables),
      'Search' => _search(variables),
      'Details' => _details(variables),
      _ => throw const StandInMalformed(
        'The stand-in answers only Section, Search and Details.',
      ),
    };
  }

  StandInReply _section(_Variables variables) {
    final status = variables.value('status', _statuses);
    final statusIn = variables.values('statusIn', _statuses);
    final format = variables.value('format', _formats);
    final season = variables.value('season', _seasonNames);
    final seasonYear = variables.int32('seasonYear');
    final genre = variables.text('genre');
    final minScore = variables.int32('minScore');
    final sorts = variables.values('sort', _sorts) ?? const [];
    final kept = [
      for (final anime in _catalogue)
        if ((status == null || anime.status == status) &&
            (statusIn == null || statusIn.contains(anime.status)) &&
            (format == null || anime.format == format) &&
            (season == null || anime.season == season) &&
            (seasonYear == null || anime.seasonYear == seasonYear) &&
            (genre == null || anime.genres.contains(genre)) &&
            (minScore == null || anime.averageScore > minScore))
          anime,
    ]..sort(_orderOf(sorts));
    return _page(kept, variables);
  }

  StandInReply _search(_Variables variables) {
    final wanted = variables.text('search')?.toLowerCase();
    return _page([
      for (final anime in _catalogue)
        if (wanted == null ||
            anime.titles.any((title) => title.toLowerCase().contains(wanted)))
          anime,
    ], variables);
  }

  StandInReply _details(_Variables variables) {
    final id = variables.int32('id');
    final anime = id == null ? _catalogue.first : _byId(id);
    if (anime == null) return _mediaNotFound;
    return StandInReply.json(HttpStatus.ok, {
      'data': {
        'Media': titlePages ? anime.page(_base, _now) : anime.details(_base),
      },
    });
  }

  /// Page `page` of `perPage` of [titles], as `data.Page`.
  StandInReply _page(List<_Anime> titles, _Variables variables) {
    final page = variables.int32('page') ?? 1;
    final perPage = variables.int32('perPage') ?? _maxPerPage;
    if (page < 1) throw const StandInMalformed('page is 1 or more.');
    if (perPage < 1) throw const StandInMalformed('perPage is 1 or more.');
    final size = perPage > _maxPerPage ? _maxPerPage : perPage;
    // A 32-bit page of at most 50: no overflow.
    final skipped = (page - 1) * size;
    return StandInReply.json(HttpStatus.ok, {
      'data': {
        'Page': {
          'pageInfo': {'hasNextPage': skipped + size < titles.length},
          'media': [
            for (final anime in titles.skip(skipped).take(size))
              anime.item(_base),
          ],
        },
      },
    });
  }

  /// ani.zip's mappings of one title.
  StandInReply _mapping(
    HttpRequest request,
    Map<String, List<String>> query,
    List<int> body,
  ) {
    if (request.method != 'GET') {
      throw const StandInMalformed('ani.zip answers its mappings to a GET.');
    }
    final ids = query['anilist_id'] ?? const [];
    if (ids.length != 1 || !_digits.hasMatch(ids.single)) {
      throw const StandInMalformed('anilist_id is given once, as digits.');
    }
    final id = int.tryParse(ids.single);
    final anime = id == null ? null : _byId(id);
    if (anime == null) {
      return _aniZipError(
        HttpStatus.notFound,
        'The stand-in maps no anime with this id.',
      );
    }
    final tmdbIdOf = _tmdbIdOf;
    final imdbIdOf = _imdbIdOf;
    return StandInReply.json(HttpStatus.ok, {
      ...anime.mapping(
        _base,
        tmdbId: tmdbIdOf == null ? anime.tmdbId : tmdbIdOf(anime.id),
        imdbId: imdbIdOf == null ? anime.imdbId : imdbIdOf(anime.id),
      ),
      if (titlePages) 'episodes': anime.episodes(_base, _now),
    });
  }

  _Anime? _byId(int id) =>
      id >= 1 && id <= _catalogue.length ? _catalogue[id - 1] : null;
}

/// The quarters the catalogue spreads its titles over, as AniList names them:
/// [now]'s first, then each quarter before it, eight in all.
///
/// A quarter is the calendar's: January to March is `WINTER`, April to June
/// `SPRING`, July to September `SUMMER`, October to December `FALL`, of the
/// date's year. The quarter before `WINTER` is `FALL` of the year before.
List<(String, int)> _quartersFrom(DateTime now) {
  final current = now.year * 4 + (now.month - 1) ~/ 3;
  return [
    for (var back = 0; back < _quarters; back++)
      (_seasonOrder[(current - back) % 4], (current - back) ~/ 4),
  ];
}

/// How many quarters the catalogue spans: two years.
const _quarters = 8;

/// AniList's seasons, in a year's order.
const _seasonOrder = ['WINTER', 'SPRING', 'SUMMER', 'FALL'];

/// The values of AniList's `MediaSeason`, `MediaStatus` and `MediaFormat`.
const _seasonNames = {'WINTER', 'SPRING', 'SUMMER', 'FALL'};
const _statuses = {
  'FINISHED',
  'RELEASING',
  'NOT_YET_RELEASED',
  'CANCELLED',
  'HIATUS',
};
const _formats = {
  'TV',
  'TV_SHORT',
  'MOVIE',
  'SPECIAL',
  'OVA',
  'ONA',
  'MUSIC',
  'MANGA',
  'NOVEL',
  'ONE_SHOT',
};

/// The sorts the stand-in serves: those of AniList's `MediaSort` that the
/// client's sections and search ask.
const _sorts = {
  'TRENDING_DESC',
  'POPULARITY_DESC',
  'SCORE_DESC',
  'START_DATE_DESC',
  'SEARCH_MATCH',
};

/// The genres, from AniList's genre list.
const _genres = ['Action', 'Comedy', 'Drama', 'Fantasy', 'Romance'];

/// The most titles a page holds, and how many when `perPage` is absent.
const _maxPerPage = 50;

/// What names a GraphQL request's operation (Ruling 3A-29).
final _operation = RegExp(r'query (\w+)');

/// An `anilist_id` as ani.zip takes one.
final _digits = RegExp(r'^\d+$');

/// An error in AniList's shape.
StandInReply _graphQlError(int status, String message) =>
    StandInReply.json(status, {
      'errors': [
        {'message': message, 'status': status},
      ],
      'data': null,
    });

/// An error in the stand-in's own shape for ani.zip.
StandInReply _aniZipError(int status, String message) =>
    StandInReply.json(status, {'error': message});

/// AniList's answer to `Details` of an id it doesn't hold, exactly (Ruling
/// 3A-29).
final _mediaNotFound = StandInReply.json(HttpStatus.notFound, {
  'errors': [
    {'message': 'Not Found.', 'status': 404},
  ],
  'data': {'Media': null},
});

/// The order [sorts] give: by each in turn, ties by id.
Comparator<_Anime> _orderOf(List<String> sorts) => (a, b) {
  for (final sort in sorts) {
    final first = a.keyFor(sort);
    final second = b.keyFor(sort);
    for (var i = 0; i < first.length; i++) {
      final order = first[i].compareTo(second[i]);
      if (order != 0) return order;
    }
  }
  return a.id.compareTo(b.id);
};

/// A GraphQL request's variables, read by type: one of the wrong type is
/// [StandInMalformed], and one that is absent or null is null.
final class _Variables {
  const _Variables(this._values);

  final Map<String, Object?> _values;

  int? int32(String name) => switch (_values[name]) {
    null => null,
    final int value when value >= -0x80000000 && value <= 0x7fffffff => value,
    _ => throw StandInMalformed('$name is a 32-bit Int.'),
  };

  String? text(String name) => switch (_values[name]) {
    null => null,
    final String value => value,
    _ => throw StandInMalformed('$name is a String.'),
  };

  /// One of [values].
  String? value(String name, Set<String> values) => switch (_values[name]) {
    null => null,
    final String value when values.contains(value) => value,
    _ => throw StandInMalformed('$name holds no value the stand-in takes.'),
  };

  /// A list of [values], or one alone, which GraphQL takes as a list of one.
  List<String>? values(String name, Set<String> values) =>
      switch (_values[name]) {
        null => null,
        final String one when values.contains(one) => [one],
        final List<Object?> many when many.every(values.contains) =>
          many.cast<String>(),
        _ => throw StandInMalformed(
          '$name holds a value the stand-in does not take.',
        ),
      };
}

/// One title of the catalogue. Every figure follows from its id, and its
/// quarter from the day the stand-in started.
final class _Anime {
  _Anime(this.id, (String, int) quarter)
    : season = quarter.$1,
      seasonYear = quarter.$2;

  final int id;
  final String season;
  final int seasonYear;

  String? get english => id % 7 == 0 ? null : 'Stand-in Anime $id';

  String get romaji => 'Sutandoin $id';

  String get native => 'テスト作品$id';

  /// The titles it has, which search looks in.
  List<String> get titles => [?english, romaji, native];

  String get status =>
      const ['NOT_YET_RELEASED', 'RELEASING', 'FINISHED'][id % 3];

  String get format => const ['MOVIE', 'TV', 'ONA', 'OVA'][id % 4];

  /// From 40 to 95, in no order.
  int get averageScore => 40 + id * 37 % 56;

  List<String> get genres => [_genres[id % 5], _genres[(id + 1) % 5]];

  /// Its quarter as a number, rising by one from each quarter to the next.
  int get _rank => seasonYear * 4 + _seasonOrder.indexOf(season);

  /// The first month of its quarter, and the day it started on.
  int get _month => 1 + 3 * _seasonOrder.indexOf(season);
  int get _day => 1 + id % 28;

  int get _episodes =>
      const {'TV': 12, 'ONA': 10, 'OVA': 6, 'MOVIE': 1}[format]!;

  int get _duration =>
      const {'TV': 24, 'ONA': 15, 'OVA': 30, 'MOVIE': 100}[format]!;

  /// What [sort] orders it by, each rising: a sort that wants the highest
  /// first takes the figure's negative.
  List<int> keyFor(String sort) => switch (sort) {
    'TRENDING_DESC' => [-_rank, -averageScore],
    'POPULARITY_DESC' => [_rank, -averageScore],
    'SCORE_DESC' => [-averageScore],
    'START_DATE_DESC' => [-(seasonYear * 10000 + _month * 100 + _day)],
    _ => const [],
  };

  /// The title as a list gives it, its art under [base].
  Map<String, Object?> item(String base) => {
    'id': id,
    'title': {'romaji': romaji, 'english': english, 'native': native},
    'coverImage': {
      'extraLarge': '${base}cover/$id.png',
      'large': '${base}cover/$id-large.png',
    },
    'bannerImage': '${base}banner/$id.jpg',
    'format': format,
    'status': status,
    'season': season,
    'seasonYear': seasonYear,
    'startDate': {'year': seasonYear},
    'averageScore': averageScore,
    'genres': genres,
  };

  /// The title as `Details` gives it: the list's fields, the start date
  /// whole, and four more.
  Map<String, Object?> details(String base) => {
    ...item(base),
    'description':
        '<i>${english ?? romaji}</i> is a made-up anime, served to tests '
        '&amp; nothing else.<br><br>It&#039;s $native in Japanese.',
    'episodes': _episodes,
    'duration': _duration,
    'startDate': {'year': seasonYear, 'month': _month, 'day': _day},
    'nextAiringEpisode': switch (status) {
      'RELEASING' => {'episode': _episodes ~/ 2 + 1},
      'NOT_YET_RELEASED' => {'episode': 1},
      _ => null,
    },
  };

  /// Its TMDB id, by the catalogue's own rule: `5000 + id`, but none for
  /// every fifth id.
  int? get tmdbId => id % 5 == 0 ? null : 5000 + id;

  /// Its IMDb id, by the catalogue's own rule: `tt92` and the id in seven
  /// digits.
  String get imdbId => 'tt92${'$id'.padLeft(7, '0')}';

  /// ani.zip's answer for the title, with [tmdbId] and [imdbId], each left
  /// out when it is null, and its art under [base].
  Map<String, Object?> mapping(
    String base, {
    required int? tmdbId,
    required String? imdbId,
  }) => {
    'mappings': {
      'anilist_id': id,
      'themoviedb_id': ?tmdbId,
      'imdb_id': ?imdbId,
    },
    'images': [
      {'coverType': 'Fanart', 'url': '${base}fanart/$id.jpg'},
      {'coverType': 'Clearlogo', 'url': '${base}clearlogo/$id.png'},
    ],
  };
}
