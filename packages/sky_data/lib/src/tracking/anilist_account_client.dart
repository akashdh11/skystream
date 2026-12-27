import 'package:dio/dio.dart';

import '../metadata/anilist/anilist_models.dart' show AniListEndpoints;
import '../metadata/metadata_support.dart';
import 'anime_list_entry.dart';
import 'tracker_failure.dart';
import 'tracker_models.dart';
import 'tracker_requests.dart';

/// AniList in somebody's name, on sky_net's client: signing in on its own page,
/// whose account that is, and one entry of its list, read and written (plan 6E).
/// What it tells everybody, its catalogue, is `AniListClient`'s.
///
/// It holds no session. A signed call is given its token by its caller, for that
/// call alone; no text, log line, answer or failure holds it (Ruling 6E-R17).
/// How a call is sent, and what an answer means, is [TrackerRequests]'. Every
/// call is a POST and goes out once, a read too: whoever needs it comes back to
/// it anyway.
///
/// ## What AniList says in its own way
///
/// It answers with `errors`, each with a status of its own, and a **200** can
/// hold some. Of what counts here:
///
/// - **400 "Invalid token"**, and a 401 in `errors`: the session has
///   ended ([TrackerRefused]). It lasts a year, and there is nothing to renew it
///   with.
/// - **403**: AniList has turned its API off for a while. That says nothing of a
///   session, and neither does a 401 without `errors`: [TrackerOffline]. A bot
///   check's 403 is a web page, and [TrackerBlocked].
/// - **400 "validation"** and any other: a call it doesn't understand,
///   [TrackerUnreadable].
///
/// It has no address that forgets a session either; its own settings do.
///
/// Its guide is at `docs.anilist.co/guide/`, `graphql/errors`, `rate-limiting`
/// and `auth/implicit`, read on 2026-12-22, and `auth/authenticated-requests` for
/// the account on 2026-12-23.
final class AniListAccountClient {
  /// A client that reads its HTTP client from [dio] and the app's id from
  /// [clientId], at each call.
  ///
  /// [log] is bound to the zone the client is made in, and one that throws is
  /// ignored.
  AniListAccountClient({
    required Dio Function() dio,
    required this._clientId,
    this._endpoints = const AniListEndpoints(),
    this._site = 'https://anilist.co',
    MetadataLog? log,
  }) : _requests = TrackerRequests(service: 'anilist', dio: dio, log: log);

  final String Function() _clientId;
  final AniListEndpoints _endpoints;
  final String _site;
  final TrackerRequests _requests;

  // -- Signing in --------------------------------------------------------------

  /// Where somebody signs in and says yes or no to the app. AniList sends them
  /// back to the one address the app is registered with there.
  ///
  /// It is the implicit grant (RFC 6749, 4.2): the answer holds the session.
  Uri signInPage() {
    final id = _clientId().trim();
    if (id.isEmpty) throw const TrackerWrongApp();
    return Uri.parse('$_site/api/v2/oauth/authorize')
        .replace(queryParameters: {'client_id': id, 'response_type': 'token'});
  }

  /// The session in [answer], the address the sign-in's page has gone on to, or
  /// null when somebody said no there. One without either is
  /// [TrackerUnreadable].
  ///
  /// It stands behind the `#`, where no server sees it, or after the `?` where a
  /// browser's engine has turned the one into the other.
  TrackerTokens? tokensIn(Uri answer) {
    final said = {...queryOf(answer.query), ...queryOf(answer.fragment)};
    if (said['error'] == 'access_denied') return null;
    return trackerTokensOf({
      'access_token': said['access_token'],
      'expires_in': num.tryParse(said['expires_in'] ?? ''),
    });
  }

  // -- An entry of the account's list -------------------------------------------

  /// The account's entry for the anime [id], and how many episodes it has.
  ///
  /// A null entry is an anime that isn't on the list, and a null number there is
  /// 0. A status that this app doesn't know, or an answer in which one of these
  /// is missing, is [TrackerUnreadable]: nobody writes over what they can't
  /// read.
  Future<AnimeListEntry> entry(
    int id, {
    required String token,
    CancelToken? cancelToken,
  }) => _ask(
    'entry',
    _entryQuery,
    {'id': id},
    token: token,
    read: _entryOf,
    cancelToken: cancelToken,
  );

  /// Writes [change] over the account's entry for the anime [id], and puts it on
  /// the list when it wasn't there.
  Future<void> write(
    int id,
    ListChange change, {
    required String token,
    CancelToken? cancelToken,
  }) => _ask(
    'write',
    _saveMutation,
    {
      'mediaId': id,
      'status': ?change.state?.aniList,
      'progress': ?change.watched,
    },
    token: token,
    read: (data) {
      if (data case {'SaveMediaListEntry': Map<String, Object?>()}) return;
      throw const TrackerUnreadable();
    },
    cancelToken: cancelToken,
  );

  // -- Whose it is --------------------------------------------------------------

  /// The id of the account whose [token] this is, its `Viewer`'s. The name beside
  /// it can be changed. An answer without that number is [TrackerUnreadable].
  Future<String> accountId({required String token}) => _ask(
    'account',
    'query { Viewer { id } }',
    const {},
    token: token,
    read: (data) => switch (data) {
      {'Viewer': {'id': final int id}} when id > 0 => '$id',
      _ => throw const TrackerUnreadable(),
    },
  );

  /// Asks [query] with [variables], signed with [token], and gives [read]'s
  /// reading of the answer's `data`.
  Future<T> _ask<T extends Object?>(
    String call,
    String query,
    Map<String, Object> variables, {
    required String token,
    required T Function(Object? data) read,
    CancelToken? cancelToken,
  }) async {
    final word = token.trim();
    if (word.isEmpty) throw const TrackerRefused();
    return _requests.send(
      call,
      'POST',
      Uri.parse(_endpoints.graphQl),
      headers: {
        'Authorization': 'Bearer $word',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
      body: {'query': query, 'variables': variables},
      once: true,
      means: (answer) => _refusalIn(answer.data, answer.status),
      read: (data) {
        _refusalIn(data, null);
        return read(trackerObjectOf(data)['data']);
      },
      cancelToken: cancelToken,
    );
  }

  static const String _entryQuery = r'''
query ($id: Int) {
  Media(id: $id, type: ANIME) {
    episodes
    mediaListEntry { status progress }
  }
}''';

  static const String _saveMutation = r'''
mutation ($mediaId: Int, $status: MediaListStatus, $progress: Int) {
  SaveMediaListEntry(mediaId: $mediaId, status: $status, progress: $progress) {
    id
  }
}''';
}

/// What the first of [data]'s `errors` says, by throwing it, or null when there
/// is none, or when [status], the whole answer's, says as much. A 200 has a null
/// one here: what counts is the error's own then.
Never? _refusalIn(Object? data, int? status) {
  final errors = data is Map<String, Object?> ? data['errors'] : null;
  final first = errors is List<Object?> ? errors.firstOrNull : null;
  final (Object? message, Object? own) = switch (first) {
    final Map<String, Object?> error => (error['message'], error['status']),
    _ => (null, null),
  };
  final counts = status ?? (own is int ? own : null);
  if (message is String && message.toLowerCase().contains('invalid token')) {
    throw const TrackerRefused();
  }
  // Off for a while, by its own word. A bot check's page never comes here.
  if (counts == 403) throw const TrackerOffline();
  // A status alone, without AniList's own word, says nothing of the sign-in, nor
  // of what was asked.
  if (first == null && status == 401) throw const TrackerOffline();
  // The rest of a status is read like every service's.
  if (first == null || status != null) return null;
  throw switch (counts) {
    401 => const TrackerRefused(),
    404 => const TrackerNotFound(),
    429 => const TrackerRateLimited(),
    final int code when code >= 500 => const TrackerOffline(),
    _ => const TrackerUnreadable(),
  };
}

AnimeListEntry _entryOf(Object? data) {
  switch (data) {
    case {'Media': null}:
      throw const TrackerNotFound();
    case {'Media': {'episodes': final int? episodes, 'mediaListEntry': null}}:
      return AnimeListEntry(episodes: episodes);
    case {
      'Media': {
        'episodes': final int? episodes,
        'mediaListEntry': {
          'status': final String word,
          'progress': final int? progress,
        },
      },
    }:
      final state = ListState.ofAniList(word);
      if (state == null) throw const TrackerUnreadable();
      return AnimeListEntry(
        episodes: episodes,
        state: state,
        watched: progress ?? 0,
      );
    default:
      throw const TrackerUnreadable();
  }
}
