import 'dart:io';

import 'stand_in_reply.dart';
import 'stand_in_request.dart';
import 'test_http_server.dart';

/// Trakt's API on the loopback interface, serving a synthetic playback list,
/// for the tests of Trakt's client and for device suites.
///
/// It is a [TestHttpServer] with an exact route for the list and one for each
/// entry it has served. A client reaches it through [api], which it puts its
/// paths after as it does Trakt's `https://api.trakt.tv`. It accepts one
/// client id, [clientId], and one token, [token]: made-up values the test
/// sets.
///
/// ## The list
///
/// [start] serves the first entries and [serve] replaces them, each made with
/// [TraktStandInEntry]'s constructors or by [traktStandInEntries]. Everything
/// in them is made up: no title, id or answer comes from Trakt. Each is
/// answered as its [TraktStandInEntry.toJson] gives it, in Trakt's shape.
///
/// ## The routes
///
/// - **`GET /sync/playback`** answers the list as a JSON array, newest paused
///   first. Entries paused at the same time come in the order they were
///   served.
/// - **`DELETE /sync/playback/<id>`** removes the entry with playback id
///   `<id>` and answers 204, with no body, noting the id in [removed]. An id
///   the list no longer holds is answered 404. Every id the stand-in has
///   served keeps its route, so one already deleted, or replaced by [serve],
///   is that 404.
///
/// ## How a request is answered
///
/// 1. A failure armed with [failNext] answers it, whatever it is.
/// 2. A `trakt-api-version` other than `2` is answered 400; then a
///    `trakt-api-key` other than [clientId] 403; then an `Authorization` other
///    than `Bearer <token>`, with [token], 401. Each header is read as one
///    value and compared exactly, in this order, so a request wrong in several
///    ways is answered by the first. An address whose query is not UTF-8 is a
///    400 ahead of them.
/// 3. Its route answers it, as above. Any other method on a route is answered
///    405, with an `Allow` header naming the one it takes.
///
/// The stand-in's own 400, 401, 403, 404 and 405 are JSON, `{"error": <why>}`,
/// in words of its own, never a value from the request. A fault in the
/// stand-in itself, or a failure armed with a header dart:io refuses to send,
/// is answered 500 in that shape, so that no request is left waiting.
///
/// Each request to a route is recorded in [requests] before its answer goes,
/// with the status it was answered with. A request whose client goes away
/// before its body has arrived is neither answered nor recorded. A path with
/// no route is answered 404, with no body, by the server underneath, ahead of
/// every check: it is not recorded, and it takes no armed failure. The DELETE
/// of an id the stand-in has never served is one.
///
/// ## Where it differs from Trakt
///
/// - **No paging:** the whole list in one answer, with no `X-Pagination-*`
///   headers. It reads no query.
/// - **No rate limit:** a 429 comes only from [failNext].
/// - **One order,** the list's: newest paused first.
/// - **Its own 400** for a `trakt-api-version` other than `2`, and its own
///   words in each error it answers: Trakt's error bodies are not recorded
///   here.
/// - **Nothing of Trakt's sign-in:** no OAuth route, no refresh and no
///   expiry. [clientId] and [token] are fixed when it starts.
/// - **Ids:** an entry's `ids` hold the TMDB and IMDb ids it was given and no
///   others, never Trakt's own `trakt`, `slug` or `tvdb`.
/// - **An id it never served** has no route: the server's 404, ahead of every
///   check.
/// - **Its 405** for another method is its own: what Trakt answers one is not
///   recorded here.
/// - It reads no header but the three it checks: no `Content-Type`, no
///   `Accept`.
/// - **`paused_at` keeps microseconds** when the time it is given has them:
///   `toIso8601String` writes six digits after the second then, as for a time
///   from `DateTime.now()`, where Trakt's documented times have milliseconds.
/// - **`progress` always has a fraction,** `50.0` for 50, since it is a
///   `double`: whether Trakt writes a whole percentage as `50` is not recorded
///   here.
///
/// It never prints.
final class TraktStandIn {
  TraktStandIn._(this._server, this.clientId, this.token) {
    _server.route(_listPath, (request) => _serve(request, _list));
  }

  /// Starts the stand-in on the IPv4 loopback address, on a port the system
  /// picks, serving [entries].
  ///
  /// [clientId] is the only `trakt-api-key` it accepts and [token] the only
  /// bearer token: made-up values the test sets, never a real client id or
  /// token. Neither may be empty: an empty one is an [ArgumentError], which
  /// names the argument and not its value.
  static Future<TraktStandIn> start({
    String clientId = 'stand-in-trakt-client',
    String token = 'stand-in-trakt-token',
    List<TraktStandInEntry> entries = const [],
  }) async {
    if (clientId.isEmpty) {
      throw ArgumentError('must not be empty', 'clientId');
    }
    if (token.isEmpty) throw ArgumentError('must not be empty', 'token');
    return TraktStandIn._(await TestHttpServer.start(), clientId, token)
      ..serve(entries);
  }

  final TestHttpServer _server;
  final List<StandInRequest> _requests = [];
  final List<StandInReply> _failures = [];
  final List<int> _removed = [];

  /// The list, newest paused first.
  var _entries = <TraktStandInEntry>[];

  /// The `trakt-api-key` a request must give to be answered.
  final String clientId;

  /// The token a request's `Authorization` must bear, as `Bearer <token>`.
  final String token;

  /// Where the API is: `http://127.0.0.1:<port>`, with no trailing slash, as
  /// Trakt's `https://api.trakt.tv` has none. The list is at
  /// `<api>/sync/playback`.
  Uri get api => _server.base.replace(path: '');

  /// Every request the routes answered so far, in the order they were
  /// answered, each with the status it was answered with.
  ///
  /// A request's [StandInRequest.headers] hold the client id and the token it
  /// was sent with, by their lower-case names: a test may compare them, as
  /// truth values, but must never log or write them. Its text names neither.
  /// A request for a path with no route is answered 404 by the
  /// [TestHttpServer] underneath, and is not here.
  List<StandInRequest> get requests => List.unmodifiable(_requests);

  /// The playback ids the routes deleted, in the order they went: each one a
  /// DELETE answered 204.
  List<int> get removed => List.unmodifiable(_removed);

  /// Replaces the list with [entries], and routes each one's DELETE.
  ///
  /// It serves a copy, so a test that changes its list later changes nothing
  /// served. [requests] and [removed] are kept.
  void serve(List<TraktStandInEntry> entries) {
    _entries = _newestFirst(entries);
    for (final entry in _entries) {
      final id = entry._id;
      _server.route(
        '$_listPath/$id',
        (request) => _serve(request, (asked, _, _) => _remove(asked, id)),
      );
    }
  }

  /// Answers the next [times] requests with [status], [headers] and [body],
  /// whatever they ask, ahead of every check. After them the list answers
  /// again.
  ///
  /// [status] is an HTTP status, from 100 to 599. [body] goes as it is
  /// written when it is a `String`, as JSON when it is anything else, and not
  /// at all when it is null. JSON is labelled `application/json` unless
  /// [headers] give a content type of their own. A failure with a header
  /// dart:io refuses to send is answered 500 instead, and recorded so.
  /// [headers] with an empty name, or with `content-length` or
  /// `transfer-encoding` in any case, which the stand-in sets itself, are an
  /// [ArgumentError], and arm nothing. Failures armed by several calls answer
  /// in the order they were armed. Only a request to a routed path takes one.
  ///
  /// So a test scripts an answer the list can't give, an entry with no id or
  /// a captive portal's page, as a failure with status 200.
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

  /// Answers [request] by [answer] once its headers pass the checks, or by an
  /// armed failure ahead of them, and records it.
  Future<void> _serve(HttpRequest request, StandInAnswer answer) =>
      serveStandIn(
        request,
        failures: _failures,
        log: _requests,
        answer: (asked, query, body) =>
            _refusal(asked) ?? answer(asked, query, body),
        error: _error,
      );

  /// The answer to a request whose headers aren't Trakt's as the stand-in
  /// wants them, checked in order: the version, the client id, the token.
  /// Null when all three hold.
  StandInReply? _refusal(HttpRequest request) {
    final headers = request.headers;
    if (!_isOnly(headers[_versionHeader], '2')) {
      return _error(HttpStatus.badRequest, 'trakt-api-version is not 2.');
    }
    if (!_isOnly(headers[_keyHeader], clientId)) {
      return _error(
        HttpStatus.forbidden,
        'trakt-api-key is not the client id the stand-in was started with.',
      );
    }
    if (!_isOnly(headers[HttpHeaders.authorizationHeader], 'Bearer $token')) {
      return _error(
        HttpStatus.unauthorized,
        'Authorization does not bear the token the stand-in was started with.',
      );
    }
    return null;
  }

  /// The list's route: a GET answers it.
  StandInReply _list(
    HttpRequest request,
    Map<String, List<String>> query,
    List<int> body,
  ) {
    if (request.method != 'GET') return _notAllowed('GET');
    return StandInReply.json(HttpStatus.ok, [
      for (final entry in _entries) entry.toJson(),
    ]);
  }

  /// The route of the entry with playback id [id]: a DELETE removes it.
  StandInReply _remove(HttpRequest request, int id) {
    if (request.method != 'DELETE') return _notAllowed('DELETE');
    final held = _entries.length;
    _entries.removeWhere((entry) => entry._id == id);
    if (_entries.length == held) {
      return _error(
        HttpStatus.notFound,
        'The list holds no entry with this playback id.',
      );
    }
    _removed.add(id);
    return const StandInReply(HttpStatus.noContent, {});
  }
}

/// Where the list is, under [TraktStandIn.api].
const _listPath = '/sync/playback';

/// The headers the stand-in checks, by their lower-case names, besides
/// `Authorization`.
const _versionHeader = 'trakt-api-version';
const _keyHeader = 'trakt-api-key';

/// Whether [values], a header's, are one value, [wanted].
bool _isOnly(List<String>? values, String wanted) =>
    values != null && values.length == 1 && values.single == wanted;

/// An error the stand-in answers itself: `{"error": <message>}`, with a
/// message of its own.
StandInReply _error(int status, String message) =>
    StandInReply.json(status, {'error': message});

/// The answer to another method on a route that takes [allowed] alone.
StandInReply _notAllowed(String allowed) {
  final refused = _error(
    HttpStatus.methodNotAllowed,
    'This route takes $allowed alone.',
  );
  return StandInReply(refused.status, {
    ...refused.headers,
    HttpHeaders.allowHeader: allowed,
  }, refused.body);
}

/// [entries], newest paused first: those paused at the same time in the order
/// given. A new list, so the caller's can change after.
List<TraktStandInEntry> _newestFirst(List<TraktStandInEntry> entries) {
  final order = [for (var i = 0; i < entries.length; i++) i]
    ..sort((a, b) {
      final newer = entries[b]._pausedAt.compareTo(entries[a]._pausedAt);
      return newer != 0 ? newer : a.compareTo(b);
    });
  return [for (final i in order) entries[i]];
}

/// One entry of the playback list: a film or an episode paused part way, as
/// Trakt's `/sync/playback` lists it.
///
/// Everything in it is made up by the test. `id` is its playback id, the one
/// a DELETE names; `progress` the percentage watched; `pausedAt` when it was
/// paused. An id it isn't given is left out of the answer's `ids`
/// ([toJson]).
///
/// Each named parameter sets the private field of its name, `id` `_id`:
/// Dart's private named parameters.
final class TraktStandInEntry {
  /// A film: its [title], its [year], its TMDB id [tmdb] and its IMDb id
  /// [imdb].
  const TraktStandInEntry.movie({
    required this._id,
    required String this._title,
    this._year,
    this._tmdb,
    this._imdb,
    required this._progress,
    required this._pausedAt,
  }) : _type = 'movie',
       _show = null,
       _showTmdb = null,
       _showImdb = null,
       _season = null,
       _number = null;

  /// An episode of the series [show], whose [year], TMDB id [showTmdb] and
  /// IMDb id [showImdb] these are: episode [number] of [season], with its own
  /// [title] and its own IMDb id [imdb].
  const TraktStandInEntry.episode({
    required this._id,
    required String this._show,
    this._year,
    this._showTmdb,
    this._showImdb,
    required int this._season,
    required int this._number,
    this._title,
    this._imdb,
    required this._progress,
    required this._pausedAt,
  }) : _type = 'episode',
       _tmdb = null;

  final int _id;

  /// `movie` or `episode`.
  final String _type;

  /// The film's title, or the episode's own.
  final String? _title;

  /// The film's year, or the series'.
  final int? _year;

  /// The film's TMDB id.
  final int? _tmdb;

  /// The film's IMDb id, or the episode's own.
  final String? _imdb;

  /// The series' title, TMDB id and IMDb id.
  final String? _show;
  final int? _showTmdb;
  final String? _showImdb;

  /// The episode's season and number.
  final int? _season;
  final int? _number;

  final double _progress;
  final DateTime _pausedAt;

  /// The entry as Trakt's `/sync/playback` lists it:
  ///
  /// - `id`, the playback id; `progress`; `paused_at`, in UTC as ISO 8601;
  ///   and `type`, `movie` or `episode`;
  /// - a film's `movie`: `title`, `year` and `ids`;
  /// - an episode's `episode`: `season`, `number`, `title` and `ids`, beside
  ///   its series' `show`: `title`, `year` and `ids`.
  ///
  /// `ids` holds `imdb` and `tmdb`, each only when the entry was given it. A
  /// `year`, or an episode's `title`, the entry wasn't given is null.
  Map<String, Object?> toJson() => {
    'id': _id,
    'progress': _progress,
    'paused_at': _pausedAt.toUtc().toIso8601String(),
    'type': _type,
    if (_type == 'movie')
      'movie': {'title': _title, 'year': _year, 'ids': _ids(_imdb, _tmdb)}
    else ...{
      'episode': {
        'season': _season,
        'number': _number,
        'title': _title,
        'ids': _ids(_imdb, null),
      },
      'show': {
        'title': _show,
        'year': _year,
        'ids': _ids(_showImdb, _showTmdb),
      },
    },
  };
}

/// An entry's `ids`: those of [imdb] and [tmdb] it was given.
Map<String, Object?> _ids(String? imdb, int? tmdb) => {
  'imdb': ?imdb,
  'tmdb': ?tmdb,
};

/// A made-up playback list keyed to `TmdbStandIn`'s catalogue, so that a
/// client's `details` and `/find` resolve each title against it, newest paused
/// first: [movies] films, then [episodes] episodes of as many series, then one
/// more episode of the last series.
///
/// - **The n-th film** (n from 1) is `Stand-in Film <n>`, with TMDB id n and
///   IMDb id `tt90` and n in seven digits, as `TmdbStandIn` gives film n.
///   Every fifth has its IMDb id alone, and the last has no id at all.
/// - **The k-th episode** (k from 1) is of `Stand-in Series <1000 + k>`, with
///   the series' TMDB id 1000 + k and its IMDb id `tt91` and that id in seven
///   digits, at season `1 + k % 2`, number `1 + k % 3`: an episode
///   `TmdbStandIn`'s two seasons of three hold. Every fifth series has its
///   IMDb id alone.
/// - **The last series** is paused at one more episode, an hour older, the
///   list's last entry: the episode before in its season, or the season's
///   third when it is the first.
/// - **Each entry,** i from 0 in the list's order, has playback id 100 + i, is
///   paused i hours before [now], and has a progress from 5 to 83: none is
///   finished, which is from 85 on, so Home's synced row shows each. None has a
///   year, nor an episode its own title or ids.
///
/// So with at least one film, [movies] films and [episodes] episodes make
/// `movies - 1 + episodes` titles with a TMDB title, the defaults 19:
/// `TmdbStandIn`'s 60 films and 30 series hold them all. [movies] and
/// [episodes] are at least 0: a negative one is a [RangeError].
List<TraktStandInEntry> traktStandInEntries({
  required DateTime now,
  int movies = 10,
  int episodes = 10,
}) {
  if (movies < 0) throw RangeError.range(movies, 0, null, 'movies');
  if (episodes < 0) throw RangeError.range(episodes, 0, null, 'episodes');
  final entries = <TraktStandInEntry>[];

  /// The playback id, progress and pause of the entry added next.
  ({int id, double progress, DateTime pausedAt}) next() {
    final i = entries.length;
    return (
      id: 100 + i,
      progress: (5 + i * 37 % 79).toDouble(),
      pausedAt: now.subtract(Duration(hours: i)),
    );
  }

  for (var n = 1; n <= movies; n++) {
    final last = n == movies;
    final at = next();
    entries.add(
      TraktStandInEntry.movie(
        id: at.id,
        title: 'Stand-in Film $n',
        tmdb: last || n % 5 == 0 ? null : n,
        imdb: last ? null : _imdbId('tt90', n),
        progress: at.progress,
        pausedAt: at.pausedAt,
      ),
    );
  }

  /// Episode [number] of the k-th series, in its season.
  TraktStandInEntry episode(int k, int number) {
    final series = 1000 + k;
    final at = next();
    return TraktStandInEntry.episode(
      id: at.id,
      show: 'Stand-in Series $series',
      showTmdb: k % 5 == 0 ? null : series,
      showImdb: _imdbId('tt91', series),
      season: 1 + k % 2,
      number: number,
      progress: at.progress,
      pausedAt: at.pausedAt,
    );
  }

  for (var k = 1; k <= episodes; k++) {
    entries.add(episode(k, 1 + k % 3));
  }
  if (episodes > 0) {
    entries.add(episode(episodes, 1 + (episodes + 2) % 3));
  }
  return entries;
}

/// An IMDb id as `TmdbStandIn` makes one: [prefix] and [id] in seven digits.
String _imdbId(String prefix, int id) => '$prefix${'$id'.padLeft(7, '0')}';
