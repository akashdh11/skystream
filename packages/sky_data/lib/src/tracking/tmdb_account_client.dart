import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show TmdbKind;

import '../metadata/metadata_support.dart';
import '../metadata/tmdb/tmdb_client.dart' show tmdbTitlesOf;
import '../metadata/tmdb/tmdb_models.dart';
import 'tracker_failure.dart';
import 'tracker_models.dart';
import 'tracker_requests.dart';

/// What somebody's account at TMDB says of one title.
@immutable
final class TmdbTitleState {
  const TmdbTitleState({required this.isListed, this.rating});

  /// Whether it is on their watchlist.
  final bool isListed;

  /// What they gave it, from 0.5 to 10 by halves, or null where they gave
  /// nothing.
  final double? rating;

  @override
  bool operator ==(Object other) =>
      other is TmdbTitleState &&
      other.isListed == isListed &&
      other.rating == rating;

  @override
  int get hashCode => Object.hash(isListed, rating);

  /// Nothing of what somebody thinks of a title.
  @override
  String toString() => 'TmdbTitleState()';
}

/// TMDB in somebody's name, on sky_net's client: signing in on its own page, whose
/// account that is, their watchlist and their ratings (batch 2, part B). What TMDB
/// tells everybody is `TmdbClient`'s.
///
/// It holds no session. A call is given its session by its caller, for that call
/// alone. TMDB takes the app's key and the session in the address and nowhere else, so
/// no address of this client's may be kept: [TrackerRequests] stores no answer,
/// shares no request, gives the caller's cancel token nothing and drops a failure's
/// request, and no text, log line, answer or failure of this client holds either.
///
/// ## What TMDB says in its own way
///
/// Its errors have a `status_code` of its own, and a 401 has many. Only those
/// about the session end it ([TrackerRefused]): 3, 14 and 17, and 37, a 404. 7 and
/// 10 are about the app's key ([TrackerWrongApp]); the others are about what was
/// asked ([TrackerUnreadable]), and a 401 without such a code isn't TMDB's word at
/// all ([TrackerOffline]).
///
/// Its documentation is at `developer.themoviedb.org`, read on 2026-12-28, and what
/// it leaves open was asked of TMDB itself on that day: until somebody has allowed
/// the app, the question for the session is refused with 17, whether nobody has said
/// anything yet, somebody has said no, or the token isn't known, as one isn't that has
/// given its session. So a no there looks like a wait, and so does a yes whose answer
/// got lost.
final class TmdbAccountClient {
  /// A client that reads its HTTP client from [dio] and the app's key from
  /// [apiKey], at each call.
  ///
  /// [log] is bound to the zone the client is made in, and one that throws is
  /// ignored.
  TmdbAccountClient({
    required Dio Function() dio,
    required this._apiKey,
    this._endpoints = const TmdbEndpoints(),
    this._site = 'https://www.themoviedb.org',
    MetadataLog? log,
  }) : _requests = TrackerRequests(service: 'tmdb account', dio: dio, log: log);

  final String Function() _apiKey;
  final TmdbEndpoints _endpoints;
  final String _site;
  final TrackerRequests _requests;

  /// How long a request token lives. TMDB names the end by its own clock, which
  /// this device's needn't agree with.
  static const Duration _lives = Duration(minutes: 60);

  /// The wait between two questions whether somebody has allowed the app.
  static const Duration _interval = Duration(seconds: 5);

  // -- Signing in --------------------------------------------------------------

  /// The page on which somebody allows the app. It asks for no code.
  Future<DeviceCode> signInPage({CancelToken? cancelToken}) => _ask(
    'sign-in',
    'GET',
    '/authentication/token/new',
    read: (data) {
      final token = trackerObjectOf(data)['request_token'];
      if (token is! String || !_token.hasMatch(token)) {
        throw const TrackerUnreadable();
      }
      return DeviceCode.toAllow(
        secret: token,
        page: Uri.parse('$_site/authenticate/$token'),
        interval: _interval,
        expiresAt: clock.now().add(_lives),
      );
    },
    cancelToken: cancelToken,
  );

  /// Whether somebody has allowed the app on [code]'s page, and the session then.
  /// It is sent once: the token is spent by the answer that has the session.
  Future<DeviceCodeAnswer> signInAnswer(
    DeviceCode code, {
    CancelToken? cancelToken,
  }) => _ask(
    'session',
    'POST',
    '/authentication/session/new',
    body: {'request_token': deviceSecretOf(code)},
    once: true,
    means: (answer) => switch (_codeOf(answer.data)) {
      17 || 41 => const DeviceCodeWaiting(_interval, maybeUsed: true),
      33 || 35 => const DeviceCodeExpired(),
      _ => null,
    },
    read: (data) {
      final session = trackerObjectOf(data)['session_id'];
      if (session is! String || session.trim().isEmpty) {
        throw const TrackerUnreadable();
      }
      return DeviceCodeGranted(TrackerTokens(access: session));
    },
    cancelToken: cancelToken,
  );

  /// Has TMDB forget [session]. One that it doesn't know any more is forgotten.
  Future<void> revoke(String session) => _ask<bool>(
    'sign-out',
    'DELETE',
    '/authentication/session',
    body: {'session_id': _given(session)},
    limit: kTrackerRevokeLimit,
    means: (answer) => switch (_codeOf(answer.data)) {
      34 || 37 => true,
      _ => null,
    },
    read: (_) => true,
  );

  /// The id of the account whose [session] this is. The name beside it can be
  /// changed.
  Future<String> accountId({
    required String session,
    CancelToken? cancelToken,
  }) => _ask(
    'account',
    'GET',
    '/account',
    session: session,
    read: (data) => switch (trackerObjectOf(data)['id']) {
      final int id when id > 0 => '$id',
      _ => throw const TrackerUnreadable(),
    },
    cancelToken: cancelToken,
  );

  // -- The watchlist -----------------------------------------------------------

  /// Page [page] of the films or the series on the watchlist of [account], what was
  /// added last first. TMDB keeps the two apart, and doesn't say when one was
  /// added. Titles for adults are left out.
  Future<TmdbPage<TmdbListItem>> watchlist(
    TmdbKind kind, {
    required String session,
    required String account,
    int page = 1,
    CancelToken? cancelToken,
  }) => _ask(
    'watchlist',
    'GET',
    '/account/${Uri.encodeComponent(account)}/watchlist/'
        '${kind == TmdbKind.movie ? 'movies' : 'tv'}',
    query: {
      'page': '$page',
      // As Explore asks for its rows.
      'language': 'en-US',
      'sort_by': 'created_at.desc',
    },
    session: session,
    read: (data) =>
        tmdbTitlesOf(data, kind: kind, asked: page, images: _endpoints.images),
    cancelToken: cancelToken,
  );

  /// Puts [title] on the watchlist of [account], or takes it off.
  Future<void> setListed(
    TmdbRef title, {
    required bool isListed,
    required String session,
    required String account,
    CancelToken? cancelToken,
  }) => _ask<bool>(
    'watchlist change',
    'POST',
    '/account/${Uri.encodeComponent(account)}/watchlist',
    session: session,
    body: {
      'media_type': title.kind.name,
      'media_id': title.id,
      'watchlist': isListed,
    },
    once: true,
    read: _done,
    cancelToken: cancelToken,
  );

  // -- A title -----------------------------------------------------------------

  /// What the account whose [session] this is says of [title].
  Future<TmdbTitleState> stateOf(
    TmdbRef title, {
    required String session,
    CancelToken? cancelToken,
  }) => _ask(
    'title',
    'GET',
    '/${title.kind.name}/${title.id}/account_states',
    session: session,
    read: (data) => switch (trackerObjectOf(data)) {
      {'watchlist': final bool isListed, 'rated': false || null} =>
        TmdbTitleState(isListed: isListed),
      {'watchlist': final bool isListed, 'rated': {'value': final num value}} =>
        TmdbTitleState(isListed: isListed, rating: value.toDouble()),
      _ => throw const TrackerUnreadable(),
    },
    cancelToken: cancelToken,
  );

  /// Rates [title] with [stars], from 1 to 10. TMDB takes a rated title off the
  /// watchlist, unless the account's settings there say otherwise.
  Future<void> rate(
    TmdbRef title,
    int stars, {
    required String session,
    CancelToken? cancelToken,
  }) {
    RangeError.checkValueInInterval(stars, 1, 10, 'stars');
    return _ask<bool>(
      'rating',
      'POST',
      '/${title.kind.name}/${title.id}/rating',
      session: session,
      body: {'value': stars},
      once: true,
      read: _done,
      cancelToken: cancelToken,
    );
  }

  /// Takes the rating of [title] back. Where there is none, all is well.
  Future<void> removeRating(
    TmdbRef title, {
    required String session,
    CancelToken? cancelToken,
  }) => _ask<bool>(
    'rating removal',
    'DELETE',
    '/${title.kind.name}/${title.id}/rating',
    session: session,
    read: (_) => true,
    cancelToken: cancelToken,
  );

  /// Asks [path], with the app's key and, where it is given, [session]. Without a key
  /// it is [TrackerWrongApp], and with a blank session [TrackerRefused]; nothing is
  /// sent then.
  Future<T> _ask<T extends Object?>(
    String call,
    String method,
    String path, {
    Map<String, String> query = const {},
    String? session,
    Object? body,
    bool once = false,
    Duration? limit,
    T? Function(TrackerAnswer answer)? means,
    required T Function(Object? data) read,
    CancelToken? cancelToken,
  }) async {
    final key = _apiKey().trim();
    if (key.isEmpty) throw const TrackerWrongApp();
    final address = Uri.parse('${_endpoints.api}$path').replace(
      queryParameters: {
        ...query,
        'api_key': key,
        if (session != null) 'session_id': _given(session),
      },
    );
    return _requests.send(
      call,
      method,
      address,
      headers: {
        'Accept': 'application/json',
        if (body != null) 'Content-Type': 'application/json',
      },
      body: body,
      once: once,
      limit: limit,
      means: (answer) => means?.call(answer) ?? _refusalIn(answer),
      read: read,
      cancelToken: cancelToken,
    );
  }

  static String _given(String session) {
    final word = session.trim();
    if (word.isEmpty) throw const TrackerRefused();
    return word;
  }

  static bool _done(Object? data) =>
      trackerObjectOf(data)['success'] != false ||
      (throw const TrackerUnreadable());

  /// A request token as TMDB makes them. It goes into an address that a browser
  /// opens, so nothing else gets there.
  static final RegExp _token = RegExp(r'^[A-Za-z0-9_-]{8,128}$');
}

/// TMDB's own number for what is wrong, or null where [data] has none.
int? _codeOf(Object? data) => switch (data) {
  {'status_code': final int code} => code,
  _ => null,
};

/// What [answer] says of the session or of the app, by throwing it, or null when it
/// says nothing of them.
Never? _refusalIn(TrackerAnswer answer) => switch (_codeOf(answer.data)) {
  3 || 14 || 17 || 37 => throw const TrackerRefused(),
  7 || 10 => throw const TrackerWrongApp(),
  null when answer.status == 401 => throw const TrackerOffline(),
  // A network or a region that keeps TMDB away, as `TmdbClient` reads it.
  null when answer.status == 403 => throw const TrackerBlocked(),
  _ when answer.status == 401 || answer.status == 403 =>
    throw const TrackerUnreadable(),
  _ => null,
};
