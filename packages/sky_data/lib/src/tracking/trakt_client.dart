import 'package:dio/dio.dart';

import '../metadata/metadata_support.dart';
import 'tracker_failure.dart';
import 'tracker_models.dart';
import 'tracker_requests.dart';
import 'trakt_models.dart';

/// Trakt, on sky_net's client: signing in with a code, whose account that is,
/// what is told of a play, and the list of what a person paused (plans 3H and
/// 6E; D8).
///
/// It holds no session. A signed call is given the access token by its caller,
/// for that call alone; the app's id and secret are read once a call, trimmed.
/// Without a token a signed call is [TrackerRefused], and without an id every
/// call is [TrackerWrongApp], with no request and no log line.
///
/// ## What goes out
///
/// - Signing in (`<auth>/oauth/...`) sends the app's id and secret in a JSON
///   body, and no token in a header.
/// - Everything else (`<api>/...`) sends Trakt's four headers:
///   `Content-Type: application/json`, `trakt-api-version: 2`, `trakt-api-key`
///   and `Authorization: Bearer`.
///
/// Those are the only places the four go to: no address, cache key, log line,
/// item or failure holds one (Rulings 3H-9 and 6E-R17). How a call is sent, and
/// what an answer means, is [TrackerRequests]'. What isn't a read goes out once,
/// but for a remove: the second one changes nothing.
///
/// ## Reading the list
///
/// Private to this library. Forgiving (Ruling 3A-18's manner): only an answer
/// that is no list is [TrackerUnreadable]. Its first [kTraktPlaybackMaxEntries]
/// entries are read, in its order, and an entry is kept when its `id` is an
/// int of 1 or more, its `type` `movie` or `episode`, its `paused_at` a time
/// that parses, held in UTC (one with no zone read as UTC), and its title, a
/// film's own or an episode's series', isn't blank. Every other field of the
/// wrong type or form is none, the entry kept: `progress` held to 0 to 100, a
/// TMDB id from 1 to 999,999,999, an IMDb id `tt` and digits, an episode's
/// season and number ints of 0 or more. The title is cut to
/// [kTraktTitleMaxUnits] units on a code-point boundary.
final class TraktClient {
  /// A client that reads its HTTP client from [dio], and the app's id and secret
  /// from [clientId] and [clientSecret], at each call: the app's are
  /// `skyDioProvider`'s client and its two defines (Ruling 3H-3). Without a
  /// secret nobody can sign in, and the rest works.
  ///
  /// [log] is bound to the zone the client is made in, and one that throws is
  /// ignored.
  TraktClient({
    required Dio Function() dio,
    required this._clientId,
    this._clientSecret = _none,
    this._endpoints = const TraktEndpoints(),
    MetadataLog? log,
  }) : _requests = TrackerRequests(service: 'trakt', dio: dio, log: log);

  final String Function() _clientId;
  final String Function() _clientSecret;
  final TraktEndpoints _endpoints;
  final TrackerRequests _requests;

  // -- Signing in ------------------------------------------------------------

  /// Asks for a code to sign in with: `POST /oauth/device/code`.
  ///
  /// It lives for sixty questions when Trakt names no time.
  Future<DeviceCode> deviceCode({CancelToken? cancelToken}) => _signIn(
    'code',
    '/oauth/device/code',
    const {},
    withSecret: false,
    means: trackerAppFault,
    read: (data) => deviceCodeOf(
      data,
      pageName: 'verification_url',
      site: _endpoints.site,
      lives: (interval) => interval * 60,
      filledIn: _endpoints.pageWithCode,
    ),
    cancelToken: cancelToken,
  );

  /// Asks once whether [code] has been allowed: `POST /oauth/device/token`.
  /// [interval] is the wait that was kept before this question.
  ///
  /// Trakt answers by status: 400 for not yet, 404 for a code it doesn't know,
  /// 409 for one that was used, 410 for one that is too old, 418 for no, and 429
  /// for asking too fast. An answer of RFC 8628's own is read as that.
  Future<DeviceCodeAnswer> codeAnswer(
    DeviceCode code, {
    required Duration interval,
    CancelToken? cancelToken,
  }) => _signIn(
    'answer',
    '/oauth/device/token',
    {'code': deviceSecretOf(code)},
    means: (answer) => switch (trackerErrorOf(answer.data)) {
      'authorization_pending' => DeviceCodeWaiting(interval),
      'slow_down' => slowerThan(interval, answer.retryAfter),
      'expired_token' || 'invalid_grant' => const DeviceCodeExpired(),
      'access_denied' => const DeviceCodeDeclined(),
      _ => switch (answer.status) {
        404 || 409 || 410 => const DeviceCodeExpired(),
        418 => const DeviceCodeDeclined(),
        429 => slowerThan(interval, answer.retryAfter),
        _ =>
          trackerAppFault(answer) ??
              (answer.status == 400 ? DeviceCodeWaiting(interval) : null),
      },
    },
    read: (data) => DeviceCodeGranted(trackerTokensOf(data)),
    cancelToken: cancelToken,
  );

  /// New tokens for [refresh], which is spent by it: `POST /oauth/token`.
  /// [TrackerEnded] when Trakt says that it is worth nothing any more.
  Future<TrackerTokens> renew(String refresh, {CancelToken? cancelToken}) =>
      _signIn(
        'renew',
        '/oauth/token',
        {
          'refresh_token': refresh,
          'redirect_uri': 'urn:ietf:wg:oauth:2.0:oob',
          'grant_type': 'refresh_token',
        },
        means: (answer) => trackerErrorOf(answer.data) == 'invalid_grant'
            ? throw const TrackerEnded()
            : trackerAppFault(answer),
        read: trackerTokensOf,
        cancelToken: cancelToken,
      );

  /// Has Trakt forget [token]: `POST /oauth/revoke`. It is asked once, for five
  /// seconds at the most.
  Future<void> revoke(String token) => _signIn(
    'revoke',
    '/oauth/revoke',
    {'token': token},
    means: trackerAppFault,
    read: _nothing,
    limit: kTrackerRevokeLimit,
  );

  Future<T> _signIn<T extends Object?>(
    String call,
    String path,
    Map<String, Object?> body, {
    required T Function(Object? data) read,
    required T? Function(TrackerAnswer answer) means,
    bool withSecret = true,
    Duration? limit,
    CancelToken? cancelToken,
  }) async {
    final id = _clientId().trim();
    final secret = _clientSecret().trim();
    if (id.isEmpty || (withSecret && secret.isEmpty)) {
      throw const TrackerWrongApp();
    }
    return _requests.send(
      call,
      'POST',
      Uri.parse('${_endpoints.auth}$path'),
      headers: const {'Content-Type': 'application/json'},
      body: {...body, 'client_id': id, if (withSecret) 'client_secret': secret},
      once: true,
      means: means,
      read: read,
      limit: limit,
      cancelToken: cancelToken,
    );
  }

  // -- A play ----------------------------------------------------------------

  /// Whether Trakt can be told of [title]: it needs one of its ids, and the
  /// episode of a series.
  static bool canName(TrackerTitle title) =>
      title.isPlayable && (title.imdbId != null || title.tmdbId != null);

  /// Tells Trakt what became of the play of [title], which stands at [progress],
  /// from 0 to 1: `POST /scrobble/<start|pause|stop>`.
  ///
  /// A stop at 80 % or more counts as watched there, and one below it as a
  /// pause. [TrackerNotFound] when Trakt doesn't know the title, or can't be
  /// told which it is ([canName]), and then nothing is sent.
  /// [TrackerAlreadyThere] when it has counted the same play already.
  Future<void> scrobble(
    TraktPlay play,
    TrackerTitle title, {
    required double progress,
    required String token,
    CancelToken? cancelToken,
  }) async {
    if (!canName(title)) throw const TrackerNotFound();
    final ids = <String, Object>{'tmdb': ?title.tmdbId, 'imdb': ?title.imdbId};
    await _signed(
      play.name,
      'POST',
      '/scrobble/${play.name}',
      token: token,
      body: {
        'progress': progress.isFinite ? progress.clamp(0.0, 1.0) * 100 : 0.0,
        'app_version': '1.0',
        'app_date': '2024-05-26',
        if (title.isFilm)
          'movie': {'ids': ids}
        else ...{
          'show': {'ids': ids},
          'episode': {'season': title.season, 'number': title.episode},
        },
      },
      once: true,
      means: (answer) =>
          answer.status == 409 ? throw const TrackerAlreadyThere() : null,
      read: _nothing,
      cancelToken: cancelToken,
    );
  }

  // -- Whose it is -----------------------------------------------------------

  /// The id of the account whose [token] this is: `GET /users/settings`, its
  /// `user.ids.uuid`, which Trakt gives an app to tell people apart by. The
  /// `slug` beside it isn't used: it is the user name in Trakt's own examples.
  ///
  /// An answer without that id is [TrackerUnreadable]. Trakt's contract is at
  /// `github.com/trakt/trakt-api`, under `projects/api/src/contracts/users`, read
  /// on 2026-12-23.
  Future<String> accountId({required String token}) => _signed(
    'account',
    'GET',
    '/users/settings',
    token: token,
    read: (data) => switch (data) {
      {'user': {'ids': {'uuid': final String id}}} when id.trim().isNotEmpty =>
        id.trim(),
      _ => throw const TrackerUnreadable(),
    },
  );

  // -- What is paused --------------------------------------------------------

  /// The paused films and episodes Trakt holds for the person whose [token]
  /// this is: `GET /sync/playback`, read as the class says, in Trakt's order.
  /// Never stored.
  Future<List<TraktPlaybackItem>> playback({
    required String token,
    CancelToken? cancelToken,
  }) => _signed(
    'playback',
    'GET',
    _listPath,
    token: token,
    cancelToken: cancelToken,
    read: _playbackOf,
  );

  /// Removes the entry [playbackId] from the person's list:
  /// `DELETE /sync/playback/<id>`. Any 2xx is done; an entry gone already,
  /// from another device, is [TrackerNotFound].
  Future<void> removePlayback(
    int playbackId, {
    required String token,
    CancelToken? cancelToken,
  }) => _signed(
    'remove',
    'DELETE',
    '$_listPath/$playbackId',
    token: token,
    cancelToken: cancelToken,
    read: _nothing,
  );

  /// Sends [method] to [path] for the person whose [token] this is.
  Future<T> _signed<T extends Object?>(
    String call,
    String method,
    String path, {
    required String token,
    required T Function(Object? data) read,
    T? Function(TrackerAnswer answer)? means,
    Object? body,
    bool once = false,
    CancelToken? cancelToken,
  }) async {
    final id = _clientId().trim();
    final bearer = token.trim();
    if (id.isEmpty) throw const TrackerWrongApp();
    if (bearer.isEmpty) throw const TrackerRefused();
    return _requests.send(
      call,
      method,
      Uri.parse('${_endpoints.api}$path'),
      headers: {
        'Content-Type': 'application/json',
        'trakt-api-version': '2',
        'trakt-api-key': id,
        'Authorization': 'Bearer $bearer',
      },
      body: body,
      once: once,
      means: means,
      read: read,
      cancelToken: cancelToken,
    );
  }
}

/// Where the list is, under [TraktEndpoints.api].
const String _listPath = '/sync/playback';

/// What is read of an answer that says nothing.
void _nothing(Object? data) {}

/// The secret of a build that has none.
String _none() => '';

// The list's answer, read forgivingly (Ruling 3H-2; Review Focus 1): an entry
// keeps what it can, a field of the wrong type or form is none, an entry that
// can't be one is skipped, and only an answer that is no list throws, as a
// FormatException the request core maps to `TrackerUnreadable`, its log line
// naming the type.

/// [data] as the list's entries: the first [kTraktPlaybackMaxEntries], each
/// kept as the class says, in the answer's order.
List<TraktPlaybackItem> _playbackOf(Object? data) {
  if (data is! List<Object?>) {
    throw const FormatException('The answer is no list.');
  }
  return List.unmodifiable([
    for (final entry in data.take(kTraktPlaybackMaxEntries)) ?_itemOf(entry),
  ]);
}

/// [entry] as an item, or null when it is no object or lacks what an item
/// must have: an int `id` of 1 or more, a `type` of `movie` or `episode`, a
/// `paused_at` that parses, and a title that isn't blank.
///
/// A film's title and ids are its `movie`'s. An episode's are its `show`'s,
/// with its own IMDb id, its season and its number from its `episode`.
TraktPlaybackItem? _itemOf(Object? entry) {
  if (entry is! Map<String, Object?>) return null;
  final id = entry['id'];
  if (id is! int || id < 1) return null;
  final kind = switch (entry['type']) {
    'movie' => TraktPlaybackKind.movie,
    'episode' => TraktPlaybackKind.episode,
    _ => null,
  };
  if (kind == null) return null;
  final pausedAt = _timeOf(entry['paused_at']);
  if (pausedAt == null) return null;
  final film = kind == TraktPlaybackKind.movie;
  final titled = _objectOf(entry[film ? 'movie' : 'show']);
  final title = _textOf(titled?['title']);
  if (title == null) return null;
  final ids = _objectOf(titled?['ids']);
  final episode = film ? null : _objectOf(entry['episode']);
  return TraktPlaybackItem(
    playbackId: id,
    kind: kind,
    title: _cut(title),
    tmdbId: _tmdbIdOf(ids?['tmdb']),
    imdbId: _imdbIdOf(ids?['imdb']),
    season: _countOf(episode?['season']),
    episode: _countOf(episode?['number']),
    episodeImdbId: _imdbIdOf(_objectOf(episode?['ids'])?['imdb']),
    progress: _progressOf(entry['progress']),
    pausedAt: pausedAt,
  );
}

/// [value] when it is an object.
Map<String, Object?>? _objectOf(Object? value) =>
    value is Map<String, Object?> ? value : null;

/// [value] as it is when it is text with more than white space in it.
String? _textOf(Object? value) =>
    value is String && value.trim().isNotEmpty ? value : null;

/// [value] as a time when it is text that parses, held in UTC.
///
/// A time with a zone is read in it. One with none, which Trakt doesn't
/// send, is read as UTC, Trakt's own zone, never the device's (Ruling 3H-25,
/// M4): so one text is one time on every device. Its text is read again with
/// `Z`, which keeps a time a local clock skips, as Dart's local reading would
/// not; a date alone is that day's start.
DateTime? _timeOf(Object? value) {
  if (value is! String) return null;
  final parsed = DateTime.tryParse(value);
  if (parsed == null || parsed.isUtc) return parsed;
  return DateTime.tryParse('${value}Z') ??
      DateTime.utc(parsed.year, parsed.month, parsed.day);
}

/// [value] as a percentage when it is a finite number, held to 0 to 100, and
/// 0 otherwise: a string, NaN or an infinity among them.
double _progressOf(Object? value) =>
    value is num && value.isFinite ? value.toDouble().clamp(0.0, 100.0) : 0.0;

/// The highest TMDB id a title may have, as `TmdbTitle` holds them.
const int _maxTmdbId = 999999999;

/// [value] as a TMDB id when it is an int from 1 to [_maxTmdbId].
int? _tmdbIdOf(Object? value) =>
    value is int && value >= 1 && value <= _maxTmdbId ? value : null;

/// An IMDb id: `tt` and digits, nothing before or after.
final RegExp _imdbId = RegExp(r'^tt\d+$');

/// [value] as an IMDb id when it is one.
String? _imdbIdOf(Object? value) =>
    value is String && _imdbId.hasMatch(value) ? value : null;

/// [value] as a season or an episode's number when it is an int of 0 or
/// more.
int? _countOf(Object? value) => value is int && value >= 0 ? value : null;

/// [title] as the client keeps it: whole when it holds at most
/// [kTraktTitleMaxUnits] UTF-16 units, else cut to that many, one fewer when
/// the last kept would be the first half of a surrogate pair, so a pair is
/// never split.
///
/// The reader's own copy of the cut Home's feed makes (Ruling 3D-42(c);
/// sky_extensions' `homeFeedTitleOf`), since sky_data may not import
/// sky_extensions (M18).
String _cut(String title) {
  if (title.length <= kTraktTitleMaxUnits) return title;
  final high = (title.codeUnitAt(kTraktTitleMaxUnits - 1) & 0xFC00) == 0xD800;
  return title.substring(
    0,
    high ? kTraktTitleMaxUnits - 1 : kTraktTitleMaxUnits,
  );
}
