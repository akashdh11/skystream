import 'package:dio/dio.dart';

import '../metadata/metadata_support.dart';
import 'simkl_models.dart';
import 'tracker_failure.dart';
import 'tracker_models.dart';
import 'tracker_requests.dart';

/// Simkl, on sky_net's client: signing in with a code, whose account that is, a
/// title put on a list, one marked as watched, and what a title is called at
/// other services (plan 6E).
///
/// It holds no session. A signed call is given what signs it by its caller
/// ([SimklAccess]), for that call alone.
///
/// ## What goes out
///
/// Every call names the app as Simkl's rules ask: `client_id`, `app-name` and
/// `app-version` in the address, and a `User-Agent` with SkyStream's name and
/// version. A signed one adds `Authorization: Bearer` and `simkl-api-key`, the
/// app's id once more. The token goes nowhere else: no address, log line, answer
/// or failure holds it (Ruling 6E-R17). Signing in goes as a form (RFC 6749),
/// everything else as JSON. How a call is sent, and what an answer means, is
/// [TrackerRequests]'. What isn't a read goes out once.
///
/// ## What Simkl says in its own way
///
/// - A **412** is an app it doesn't know: [TrackerWrongApp].
/// - A **400 `RATE_LIMIT`** is another write for the same person that still runs:
///   [TrackerRateLimited], with no wait named.
/// - A **201** can be a no. What it didn't know stands in `not_found`, and a
///   call here is about one title: [TrackerNotFound].
///
/// Its reference is at `api.simkl.org`, read on 2026-12-22: `/api-reference/simkl/`
/// with `oauth2-device`, `oauth2-token`, `oauth2-revoke`, `add-to-list`,
/// `add-to-history` and `search-by-id`; `get-user-settings` on 2026-12-23.
final class SimklClient {
  /// A client that reads its HTTP client from [dio], the ids of SkyStream's two
  /// apps from [clientId] and [oldClientId], and the app's version from
  /// [appVersion], at each call. Without an old id nothing goes out in the old
  /// app's name.
  ///
  /// [log] is bound to the zone the client is made in, and one that throws is
  /// ignored.
  SimklClient({
    required Dio Function() dio,
    required this._clientId,
    this._oldClientId = _none,
    required this._appVersion,
    this._endpoints = const SimklEndpoints(),
    MetadataLog? log,
  }) : _requests = TrackerRequests(service: 'simkl', dio: dio, log: log);

  final String Function() _clientId;
  final String Function() _oldClientId;
  final Future<String> Function() _appVersion;
  final SimklEndpoints _endpoints;
  final TrackerRequests _requests;

  /// Whether Simkl has refused a lookup in the old app's name. It ends that app
  /// one day, and from then on a lookup needs somebody's session.
  bool _oldIsOver = false;

  // -- Signing in, for the new app alone (Ruling 6E-R18) ----------------------

  /// Asks for a code to sign in with, to read and to write: `POST
  /// /oauth2/device`. It lives for a quarter of an hour when Simkl names no time.
  Future<DeviceCode> deviceCode({CancelToken? cancelToken}) => _signIn(
    'code',
    '/oauth2/device',
    const {'scope': 'media:read $_writes'},
    means: _signInMeans,
    read: (data) => deviceCodeOf(
      data,
      pageName: 'verification_uri',
      site: _endpoints.site,
      lives: (_) => const Duration(minutes: 15),
    ),
    cancelToken: cancelToken,
  );

  /// Asks once whether [code] has been allowed: `POST /oauth2/token`. [interval]
  /// is the wait that was kept before this question.
  ///
  /// Somebody who declines stays [DeviceCodeWaiting] until the code runs out:
  /// Simkl doesn't tell. Somebody who allows reading alone is
  /// [DeviceCodeReadOnly].
  Future<DeviceCodeAnswer> codeAnswer(
    DeviceCode code, {
    required Duration interval,
    CancelToken? cancelToken,
  }) => _signIn(
    'answer',
    '/oauth2/token',
    {
      'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
      'device_code': deviceSecretOf(code),
    },
    means: (answer) => switch (trackerErrorOf(answer.data)) {
      'authorization_pending' => DeviceCodeWaiting(interval),
      'slow_down' => slowerThan(interval, answer.retryAfter),
      'expired_token' || 'invalid_grant' => const DeviceCodeExpired(),
      'access_denied' => const DeviceCodeDeclined(),
      // A limit for the day is one that no slower pace keeps.
      'user_limit_exceeded' || 'app_limit_exceeded' => null,
      _ when answer.status == 429 => slowerThan(interval, answer.retryAfter),
      _ => _signInMeans(answer),
    },
    read: (data) {
      final tokens = trackerTokensOf(data);
      // RFC 6749, 5.1: a scope that isn't named is the one asked for.
      final scope = trackerObjectOf(data)['scope'];
      if (scope is! String || scope.split(' ').contains(_writes)) {
        return DeviceCodeGranted(tokens);
      }
      // Nobody will use it, so it needn't stand in their list of apps.
      revoke(tokens.refresh ?? tokens.access).ignore();
      return const DeviceCodeReadOnly();
    },
    cancelToken: cancelToken,
  );

  /// New tokens for [refresh]: `POST /oauth2/token`. [TrackerEnded] when Simkl
  /// says that it is worth nothing any more.
  Future<TrackerTokens> renew(String refresh, {CancelToken? cancelToken}) =>
      _signIn(
        'renew',
        '/oauth2/token',
        {'grant_type': 'refresh_token', 'refresh_token': refresh},
        means: (answer) => trackerErrorOf(answer.data) == 'invalid_grant'
            ? throw const TrackerEnded()
            : _signInMeans(answer),
        read: trackerTokensOf,
        cancelToken: cancelToken,
      );

  /// Has Simkl forget the sign-in that [token] is of, either of the two tokens:
  /// `POST /oauth2/revoke`. It is asked once, for five seconds at the most, and
  /// says yes to a token it doesn't know too. The old app's have no such address.
  Future<void> revoke(String token) => _signIn(
    'revoke',
    '/oauth2/revoke',
    {'token': token},
    means: _signInMeans,
    read: _nothing,
    limit: kTrackerRevokeLimit,
  );

  Future<T> _signIn<T extends Object?>(
    String call,
    String path,
    Map<String, Object?> body, {
    required T Function(Object? data) read,
    required T? Function(TrackerAnswer answer) means,
    Duration? limit,
    CancelToken? cancelToken,
  }) async {
    final id = _clientId().trim();
    if (id.isEmpty) throw const TrackerWrongApp();
    final named = await _named(id);
    return _requests.send(
      call,
      'POST',
      _address(path, named.query),
      headers: named.headers,
      body: {...body, 'client_id': id},
      form: true,
      once: true,
      means: means,
      read: read,
      limit: limit,
      cancelToken: cancelToken,
    );
  }

  // -- A title ---------------------------------------------------------------

  /// Whether Simkl can be told of [title]: it needs one of the ids it goes by.
  static bool canName(TrackerTitle title) =>
      title.simklId != null || title.imdbId != null || title.tmdbId != null;

  /// Puts the series [title] as a whole on the list of what the person is
  /// watching: `POST /sync/add-to-list`.
  ///
  /// Nothing is sent of a film. Simkl has no such list for films, and would take
  /// it for one that was watched.
  Future<void> startWatching(
    TrackerTitle title, {
    required SimklAccess access,
    CancelToken? cancelToken,
  }) async {
    if (title.isFilm) throw const TrackerNotFound();
    return _write(
      'watching',
      '/sync/add-to-list',
      title,
      const {'to': 'watching'},
      access: access,
      cancelToken: cancelToken,
    );
  }

  /// Marks [title], a film or an episode, as watched now: `POST /sync/history`.
  /// The season and the number of an episode are [numbers]'.
  Future<void> markWatched(
    TrackerTitle title, {
    required SimklAccess access,
    SimklNumbers numbers = SimklNumbers.own,
    CancelToken? cancelToken,
  }) async {
    if (!title.isPlayable) throw const TrackerNotFound();
    return _write(
      'watched',
      '/sync/history',
      title,
      {
        // A plain list of episodes would be the first season's, whatever season
        // stands beside them.
        if (!title.isFilm) ...{
          ?numbers.flag: true,
          'seasons': [
            {
              'number': title.season,
              'episodes': [
                {'number': title.episode},
              ],
            },
          ],
        },
      },
      access: access,
      cancelToken: cancelToken,
    );
  }

  /// Tells Simkl [what] of [title]. Nothing is sent of one it can't be told of.
  Future<void> _write(
    String call,
    String path,
    TrackerTitle title,
    Map<String, Object?> what, {
    required SimklAccess access,
    CancelToken? cancelToken,
  }) async {
    if (!canName(title)) throw const TrackerNotFound();
    final named = await _namedBy(access);
    // Its own id says it all. Beside another one Simkl may find two titles.
    final ids = <String, Object>{
      if (title.simklId case final own?)
        'simkl': own
      else ...{
        'tmdb': ?title.tmdbId,
        'imdb': ?title.imdbId,
      },
    };
    await _requests.send(
      call,
      'POST',
      _address(path, named.query),
      headers: {...named.headers, 'Content-Type': 'application/json'},
      body: {
        title.isFilm ? 'movies' : 'shows': [
          {...what, 'ids': ids},
        ],
      },
      once: true,
      means: (answer) => answer.status == 409
          ? throw const TrackerAlreadyThere()
          : _means(answer),
      read: _known,
      cancelToken: cancelToken,
    );
  }

  /// Looks up what [title] is called at Simkl and elsewhere, by its IMDb id or
  /// else its TMDB id: `GET /search/id`, then the page of what that found. Null
  /// when Simkl doesn't know it: only a title of [title]'s own kind counts, since
  /// an id of a film can lead to a series and the other way round. A film that
  /// leads to several counts as unknown, for nothing says which it is; a series'
  /// first is its first season.
  ///
  /// It is asked in [access]' name, which has to be of the new app. Without one
  /// it is asked in the old app's, which needs nobody's session, while Simkl
  /// takes that: a [TrackerRefused] says that this is over, and a
  /// [TrackerWrongApp] that Simkl doesn't take it now, which it also says when it
  /// was asked too much. After both, somebody's session may still ask.
  ///
  /// A failure of either call is the lookup's: half an answer would be kept as a
  /// whole one.
  Future<SimklIds?> lookUp(
    TrackerTitle title, {
    SimklAccess? access,
    CancelToken? cancelToken,
  }) async {
    final by = switch (title) {
      TrackerTitle(:final imdbId?) => {'imdb': imdbId},
      // TMDB numbers films and series apart.
      TrackerTitle(:final tmdbId?, :final isFilm) => {
        'tmdb': '$tmdbId',
        'type': isFilm ? 'movie' : 'tv',
      },
      _ => throw const TrackerNotFound(),
    };
    final found = await _lookedUp(
      'lookup',
      '/search/id',
      by,
      access: access,
      cancelToken: cancelToken,
      read: (data) => _matchIn(data, film: title.isFilm),
    );
    if (found == null) return null;
    return _lookedUp(
      'details',
      '/${found.shelf}/${found.id}',
      const {},
      access: access,
      cancelToken: cancelToken,
      read: (data) => _idsOf(data, found.id),
    );
  }

  Future<T> _lookedUp<T extends Object?>(
    String call,
    String path,
    Map<String, String> query, {
    required T Function(Object? data) read,
    required SimklAccess? access,
    required CancelToken? cancelToken,
  }) async {
    Future<T> ask(String id, {String? token}) async {
      final named = await _named(id, token: token);
      return _requests.send(
        call,
        'GET',
        _address(path, {...named.query, ...query}),
        headers: named.headers,
        means: _means,
        read: read,
        cancelToken: cancelToken,
      );
    }

    if (access != null) {
      final id = _clientId().trim();
      if (id.isEmpty) throw const TrackerWrongApp();
      if (access.old || access.token.trim().isEmpty) {
        throw const TrackerRefused();
      }
      return ask(id, token: access.token);
    }
    final old = _oldClientId().trim();
    if (old.isEmpty || _oldIsOver) throw const TrackerRefused();
    try {
      return await ask(old);
    } on TrackerRefused {
      _oldIsOver = true;
      rethrow;
    }
  }

  // -- Whose it is -----------------------------------------------------------

  /// The id of the account that [access] is a sign-in of, also of the old app's:
  /// `GET /users/settings`, its `account.id`. An answer without that number is
  /// [TrackerUnreadable].
  Future<String> accountId({required SimklAccess access}) async {
    final named = await _namedBy(access);
    return _requests.send(
      'account',
      'GET',
      _address('/users/settings', named.query),
      headers: named.headers,
      means: _means,
      read: (data) => switch (data) {
        {'account': {'id': final int id}} when id > 0 => '$id',
        _ => throw const TrackerUnreadable(),
      },
    );
  }

  // -- How every call names the app ------------------------------------------

  /// What a call that [access] signs says of the app that made it.
  Future<({Map<String, String> query, Map<String, String> headers})> _namedBy(
    SimklAccess access,
  ) async {
    final id = (access.old ? _oldClientId : _clientId)().trim();
    if (id.isEmpty) throw const TrackerWrongApp();
    if (access.token.trim().isEmpty) throw const TrackerRefused();
    return _named(id, token: access.token);
  }

  Future<({Map<String, String> query, Map<String, String> headers})> _named(
    String id, {
    String? token,
  }) async {
    var version = 'unknown';
    try {
      version = await _appVersion();
    } catch (_) {
      // Simkl wants a word there, and any will do.
    }
    return (
      query: {'client_id': id, 'app-name': 'skystream', 'app-version': version},
      headers: {
        'User-Agent': 'SkyStream/$version',
        if (token != null) ...{
          'Authorization': 'Bearer ${token.trim()}',
          'simkl-api-key': id,
        },
      },
    );
  }

  Uri _address(String path, Map<String, String> query) =>
      Uri.parse('${_endpoints.api}$path').replace(queryParameters: query);
}

/// The part of a sign-in that lets the app write.
const String _writes = 'media:write';

/// The id of an app that a build doesn't have.
String _none() => '';

/// What is read of an answer that says nothing.
void _nothing(Object? data) {}

/// What Simkl says in its own way, by throwing it, or null.
Never? _means(TrackerAnswer answer) {
  if (answer.status == 412) throw const TrackerWrongApp();
  if (answer.status == 400 &&
      trackerErrorOf(answer.data)?.toLowerCase() == 'rate_limit') {
    throw const TrackerRateLimited();
  }
  return null;
}

/// [_means], or what a sign-in address says of the app.
Never? _signInMeans(TrackerAnswer answer) =>
    _means(answer) ?? trackerAppFault(answer);

/// Reads a write's answer: [TrackerNotFound] when anything stands under its
/// `not_found`. Any other 2xx is a yes.
void _known(Object? data) {
  if (data case {'not_found': final Map<String, Object?> missed}
      when missed.values.any((list) => list is List && list.isNotEmpty)) {
    throw const TrackerNotFound();
  }
}

/// Where Simkl keeps the page of a title.
typedef _Match = ({String shelf, String id});

/// The first title in [data], a search's answer, that is a [film] or isn't, as
/// was asked; null when there is none, and when there are several films.
_Match? _matchIn(Object? data, {required bool film}) {
  // Nothing found is an empty list, or a word in a 200.
  if (data == null || trackerErrorOf(data) == 'not_found') return null;
  if (data is! List<Object?>) throw const TrackerUnreadable();
  _Match? match;
  for (final entry in data) {
    if (entry is! Map<String, Object?>) continue;
    final type = entry['type'];
    final isFilm = switch (type) {
      'movie' => true,
      // A film among the anime is one, though it stands on their shelf.
      'anime' => entry['anime_type'] == 'movie',
      'tv' || 'show' => false,
      // One that says nothing is what was asked for.
      _ => film,
    };
    final ids = entry['ids'];
    final id = ids is Map<String, Object?> ? _idOf(ids['simkl']) : null;
    // Digits: it becomes part of an address.
    if (isFilm != film || id == null || !_digits.hasMatch(id)) continue;
    if (match != null && match.id != id) return null;
    match = (
      shelf: switch (type) {
        'anime' => 'anime',
        _ => film ? 'movies' : 'tv',
      },
      id: id,
    );
    if (!film) break;
  }
  return match;
}

/// The ids in [data], a title's page, which was asked for as [asked].
SimklIds _idsOf(Object? data, String asked) {
  final ids = trackerObjectOf(data)['ids'];
  if (ids is! Map<String, Object?>) return SimklIds(simkl: asked);
  return SimklIds(
    simkl: _idOf(ids['simkl']) ?? asked,
    mal: _idOf(ids['mal']),
    anilist: _idOf(ids['anilist']),
  );
}

final RegExp _digits = RegExp(r'^\d+$');

/// [value] as an id: a number, or text with more than white space in it. Simkl
/// writes some of its ids as one and some as the other.
String? _idOf(Object? value) => switch (value) {
  final int number => '$number',
  final String text when text.trim().isNotEmpty => text.trim(),
  _ => null,
};
