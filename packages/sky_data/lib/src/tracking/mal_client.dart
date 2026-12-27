import 'dart:convert' show base64UrlEncode;
import 'dart:math' show Random;

import 'package:dio/dio.dart';

import '../metadata/metadata_support.dart';
import 'anime_list_entry.dart';
import 'mal_models.dart';
import 'tracker_failure.dart';
import 'tracker_models.dart';
import 'tracker_requests.dart';

/// MyAnimeList, on sky_net's client: signing in on its own page, whose account
/// that is, and one entry of its list, read and written (plan 6E).
///
/// It holds no session. A signed call is given its token by its caller, for that
/// call alone.
///
/// ## What goes out
///
/// The app's id, and its secret in a build that has one, go to the sign-in
/// address alone, as a form (RFC 6749). A signed call adds `Authorization:
/// Bearer`, and no text, log line, answer or failure holds the token (Ruling
/// 6E-R17). How a call is sent, and what an answer means, is
/// [TrackerRequests]'. What isn't a read goes out once.
///
/// ## What MyAnimeList says in its own way
///
/// - A **403** is its guard against too many requests ("DoS detected etc."), and
///   never says anything of a session: [TrackerBlocked].
/// - A session that has ended is a **401 `invalid_token`** ([TrackerRefused]).
/// - A renewal's **401** ends a session only by its words. Any other is the
///   app's, as `invalid_client` is: [TrackerWrongApp].
///   Its sign-in answers in the words of a common server for OAuth 2, whose
///   older versions say 401 `invalid_request` of a refresh token that is worth
///   nothing any more, and the newer ones 400 `invalid_grant`. Both are
///   [TrackerEnded].
///
/// It has no address that forgets a session: whoever signs out does that on this
/// device, and in MyAnimeList's own settings.
///
/// Its reference is at `myanimelist.net/apiconfig/references/`, `api/v2` and
/// `authorization`, read on 2026-12-22, and `api/v2` for the account once more on
/// 2026-12-23.
final class MalClient {
  /// A client that reads its HTTP client from [dio], and the app's id and secret
  /// from [clientId] and [clientSecret], at each call.
  ///
  /// [log] is bound to the zone the client is made in, and one that throws is
  /// ignored.
  MalClient({
    required Dio Function() dio,
    required this._clientId,
    this._clientSecret = _none,
    this._endpoints = const MalEndpoints(),
    MetadataLog? log,
  }) : _requests = TrackerRequests(service: 'mal', dio: dio, log: log);

  final String Function() _clientId;
  final String Function() _clientSecret;
  final MalEndpoints _endpoints;
  final TrackerRequests _requests;

  // -- Signing in --------------------------------------------------------------

  /// A new sign-in, whose page answers at [redirect], the address the app is
  /// registered with there. Nothing is asked for it.
  ///
  /// It is the authorization code grant with PKCE. MyAnimeList supports the
  /// `plain` method alone (RFC 7636, 4.2): the page's address carries the word
  /// that the session is asked with.
  MalSignIn signIn({required Uri redirect, Random? random}) {
    final id = _clientId().trim();
    if (id.isEmpty) throw const TrackerWrongApp();
    final by = random ?? Random.secure();
    // 48 bytes are 64 letters; it takes 43 to 128.
    final verifier = _word(by, 48);
    final state = _word(by, 24);
    return malSignIn(
      Uri.parse('${_endpoints.site}/v1/oauth2/authorize').replace(
        queryParameters: {
          'response_type': 'code',
          'client_id': id,
          'code_challenge': verifier,
          'code_challenge_method': 'plain',
          'redirect_uri': '$redirect',
          'state': state,
        },
      ),
      redirect: '$redirect',
      verifier: verifier,
      state: state,
    );
  }

  /// What came of [signIn], whose page has gone on to [answer]: the session, or
  /// null when somebody said no there.
  ///
  /// An answer that doesn't carry this sign-in's own word belongs to another one,
  /// and is [TrackerUnreadable]. So is one with no code in it.
  Future<TrackerTokens?> finish(
    MalSignIn signIn,
    Uri answer, {
    CancelToken? cancelToken,
  }) async {
    final (:redirect, :verifier, :state) = malSignInParts(signIn);
    final said = queryOf(answer.query);
    if (said['error'] == 'access_denied') return null;
    if (said['state'] != state) throw const TrackerUnreadable();
    final code = said['code'];
    if (code == null || code.isEmpty) throw const TrackerUnreadable();
    return _session(
      'sign-in',
      {
        'grant_type': 'authorization_code',
        'code': code,
        'code_verifier': verifier,
        'redirect_uri': redirect,
      },
      // The code is worth nothing: too old, or used.
      worthless: const TrackerRefused(),
      cancelToken: cancelToken,
    );
  }

  /// New tokens for [refresh]. [TrackerEnded] says that it is worth nothing any
  /// more.
  Future<TrackerTokens> renew(String refresh, {CancelToken? cancelToken}) =>
      _session(
        'renew',
        {'grant_type': 'refresh_token', 'refresh_token': refresh},
        worthless: const TrackerEnded(),
        cancelToken: cancelToken,
      );

  /// Asks for a session by [grant]. What was handed in for it is [worthless]
  /// when MyAnimeList says no to that, and not to the app.
  Future<TrackerTokens> _session(
    String call,
    Map<String, Object?> grant, {
    required TrackerFailure worthless,
    CancelToken? cancelToken,
  }) async {
    final id = _clientId().trim();
    if (id.isEmpty) throw const TrackerWrongApp();
    final secret = _clientSecret().trim();
    return _requests.send(
      call,
      'POST',
      Uri.parse('${_endpoints.site}/v1/oauth2/token'),
      body: {
        ...grant,
        'client_id': id,
        if (secret.isNotEmpty) 'client_secret': secret,
      },
      form: true,
      once: true,
      means: (answer) => switch (trackerErrorOf(answer.data)) {
        'invalid_client' ||
        'unauthorized_client' => throw const TrackerWrongApp(),
        'invalid_grant' => throw worthless,
        'invalid_request' when answer.status == 401 => throw worthless,
        // Without such a word it says nothing of what was handed in.
        _ when answer.status == 401 => throw const TrackerWrongApp(),
        _ => _means(answer),
      },
      read: trackerTokensOf,
      cancelToken: cancelToken,
    );
  }

  // -- An entry of the account's list -------------------------------------------

  /// The account's entry for the anime [id], and how many episodes it has:
  /// `GET /v2/anime/<id>`.
  ///
  /// MyAnimeList leaves the status out for an anime that isn't on the list, and
  /// says 0 episodes for a count it doesn't know. A status that this app doesn't
  /// know, or an answer without the count, is [TrackerUnreadable]: nobody writes
  /// over what they can't read.
  Future<AnimeListEntry> entry(
    int id, {
    required String token,
    CancelToken? cancelToken,
  }) async => _requests.send(
    'entry',
    'GET',
    Uri.parse(
      '${_endpoints.api}/v2/anime/$id',
    ).replace(queryParameters: const {'fields': 'num_episodes,my_list_status'}),
    headers: _signedBy(token),
    means: _means,
    read: _entryOf,
    cancelToken: cancelToken,
  );

  /// Writes [change] over the account's entry for the anime [id], and puts it on
  /// the list when it wasn't there: `PATCH /v2/anime/<id>/my_list_status`.
  Future<void> write(
    int id,
    ListChange change, {
    required String token,
    CancelToken? cancelToken,
  }) async {
    await _requests.send(
      'write',
      'PATCH',
      Uri.parse('${_endpoints.api}/v2/anime/$id/my_list_status'),
      headers: _signedBy(token),
      body: {
        'status': ?change.state?.mal,
        'num_watched_episodes': ?change.watched,
      },
      form: true,
      once: true,
      means: _means,
      read: (_) => null,
      cancelToken: cancelToken,
    );
  }

  // -- Whose it is --------------------------------------------------------------

  /// The id of the account whose [token] this is: `GET /v2/users/@me`, its `id`.
  /// An answer without that number is [TrackerUnreadable].
  Future<String> accountId({required String token}) async => _requests.send(
    'account',
    'GET',
    Uri.parse('${_endpoints.api}/v2/users/@me'),
    headers: _signedBy(token),
    means: _means,
    read: (data) => switch (data) {
      {'id': final int id} when id > 0 => '$id',
      _ => throw const TrackerUnreadable(),
    },
  );

  /// The header that signs a call with [token]. Without one nothing goes out.
  static Map<String, String> _signedBy(String token) {
    final word = token.trim();
    if (word.isEmpty) throw const TrackerRefused();
    return {'Authorization': 'Bearer $word'};
  }
}

/// The secret of an app that has none.
String _none() => '';

/// [bytes] random bytes as letters that need no escape in an address.
String _word(Random random, int bytes) =>
    base64UrlEncode([for (var i = 0; i < bytes; i++) random.nextInt(256)])
        .replaceAll('=', '');

/// What MyAnimeList says in its own way, by throwing it, or null.
Never? _means(TrackerAnswer answer) =>
    answer.status == 403 ? throw const TrackerBlocked() : null;

AnimeListEntry _entryOf(Object? data) {
  final anime = trackerObjectOf(data);
  final count = anime['num_episodes'];
  if (count is! int) throw const TrackerUnreadable();
  // Its 0 is a count it doesn't know.
  final episodes = count > 0 ? count : null;
  switch (anime['my_list_status']) {
    case null:
      return AnimeListEntry(episodes: episodes);
    case {
      'status': final String word,
      'num_episodes_watched': final int watched,
      'is_rewatching': final bool rewatching,
    }:
      final state = ListState.ofMal(word, rewatching: rewatching);
      if (state == null) throw const TrackerUnreadable();
      return AnimeListEntry(episodes: episodes, state: state, watched: watched);
    default:
      throw const TrackerUnreadable();
  }
}
