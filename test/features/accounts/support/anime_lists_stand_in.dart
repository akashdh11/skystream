/// AniList and MyAnimeList with one account's list, in the network's place, for
/// the tests of the two services that write to it (plan 3F-19).
///
/// Both sites overwrite, and the app can't undo a write. So what counts isn't
/// what was sent but what the account shows afterwards: this keeps both lists,
/// answers a read from them and applies a write to them.
///
/// It answers as the sites did when asked on 2026-12-22, without an account:
/// - **AniList** answers a read without a token too, with a null entry, as for
///   an anime that isn't on the list. A token that is none is a 400, an anime
///   it doesn't have a 404 and a query it can't read a 400, each with `errors`.
/// - **MyAnimeList** refuses a request without a token, 403, and one with a
///   token that is none, 401. By its reference it answers only the `fields`
///   that were asked, and no `my_list_status` for an anime that isn't on the
///   list; so one that wasn't asked for looks the same.
/// - **Neither** says what a number alone makes of an anime that isn't on the
///   list, so this refuses it.
///
/// The sites' words are written out here, not taken from the app, so that a
/// wrong one in the app is refused.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Where the account has an anime.
enum Standing { watching, planned, onHold, dropped, finished, watchingAgain }

/// The account's entry for an anime: where it stands, and how many episodes
/// count as watched.
typedef Entry = (Standing standing, int watched);

/// An anime's id on each site.
typedef AnimeIds = ({int aniList, int mal});

/// What a service can ask of the sites.
enum Call { aniListRead, aniListWrite, malRead, malWrite, malRenewal }

/// The word of a session, as a token storage gives it and both sites take it,
/// and the one that renewing MyAnimeList's gives.
const String signedIn = 'signed in';
const String signedInAgain = 'signed in again';

const Map<Standing, String> _aniListWords = {
  Standing.watching: 'CURRENT',
  Standing.planned: 'PLANNING',
  Standing.onHold: 'PAUSED',
  Standing.dropped: 'DROPPED',
  Standing.finished: 'COMPLETED',
  Standing.watchingAgain: 'REPEATING',
};

/// One that is watched again is `completed` here, with `is_rewatching`.
const Map<Standing, String> _malWords = {
  Standing.watching: 'watching',
  Standing.planned: 'plan_to_watch',
  Standing.onHold: 'on_hold',
  Standing.dropped: 'dropped',
  Standing.finished: 'completed',
};

/// The one read AniList was asked, and answered, whitespace aside. This knows
/// no schema, so it refuses any other.
const String _aniListRead =
    r'query ($id: Int) { Media(id: $id, type: ANIME) '
    '{ episodes mediaListEntry { status progress } } }';

/// A status and a body to answer with.
typedef _Answer = (int status, Object? body);

class _Anime {
  _Anime(this.episodes, this.entry);

  final int? episodes;
  Entry? entry;

  /// Sets what is given, or nothing and false for a new entry that isn't told
  /// where it stands.
  bool write(Standing? standing, int? watched) {
    final stands = standing ?? entry?.$1;
    if (stands == null) return false;
    entry = (stands, watched ?? entry?.$2 ?? 0);
    return true;
  }
}

/// A call that has arrived, and waits for [release] to be answered.
class HeldCall {
  final Completer<void> _arrived = Completer<void>();
  final Completer<void> _released = Completer<void>();

  Future<void> get arrived => _arrived.future;

  void release() => _released.complete();
}

class AnimeListsStandIn implements HttpClientAdapter {
  final Map<int, _Anime> _onAniList = {};
  final Map<int, _Anime> _onMal = {};
  final Map<Call, List<_Answer>> _refusals = {};
  final Map<Call, HeldCall> _holds = {};

  /// The word MyAnimeList takes, or null when its session has ended.
  String? _malWord = signedIn;

  /// Every call that arrived, in turn.
  final List<Call> calls = [];

  /// Gives both sites an anime of [episodes] episodes, null where they don't
  /// know, and the account [entry] for it.
  void add(AnimeIds ids, {required int? episodes, Entry? entry}) {
    _onAniList[ids.aniList] = _Anime(episodes, entry);
    _onMal[ids.mal] = _Anime(episodes, entry);
  }

  /// The account's entries for an anime: AniList's, then MyAnimeList's.
  List<Entry?> entriesOf(AnimeIds ids) => [
    _onAniList[ids.aniList]!.entry,
    _onMal[ids.mal]!.entry,
  ];

  /// Answers the next [times] of [call] with [status] and [body] instead.
  void refuse(Call call, {int status = 500, Object? body, int times = 1}) =>
      _refusals[call] = [for (var i = 0; i < times; i++) (status, body)];

  /// Holds the next [call] until it is released, once.
  HeldCall hold(Call call) => _holds[call] = HeldCall();

  /// Ends MyAnimeList's session, which it then takes only once renewed.
  void endMalSession() => _malWord = null;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final sent = utf8.decode([
      if (requestStream != null)
        await for (final chunk in requestStream) ...chunk,
    ]);
    final call = switch ((options.uri.host, options.method)) {
      ('graphql.anilist.co', 'POST') =>
        sent.contains('SaveMediaListEntry')
            ? Call.aniListWrite
            : Call.aniListRead,
      ('api.myanimelist.net', 'GET') => Call.malRead,
      ('api.myanimelist.net', 'PATCH') => Call.malWrite,
      ('myanimelist.net', 'POST') => Call.malRenewal,
      (final host, final method) => throw StateError('$method to $host'),
    };
    calls.add(call);
    if (_holds.remove(call) case final held?) {
      held._arrived.complete();
      await held._released.future;
    }
    final bearer = options.headers['Authorization'] as String?;
    final refusals = _refusals[call] ?? [];
    final (status, body) = refusals.isNotEmpty
        ? refusals.removeAt(0)
        : switch (call) {
            Call.aniListRead || Call.aniListWrite => _aniList(
              jsonDecode(sent) as Map<String, dynamic>,
              bearer,
              writes: call == Call.aniListWrite,
            ),
            Call.malRead || Call.malWrite => _mal(options.uri, bearer, sent),
            Call.malRenewal => _renewal(Uri.splitQueryString(sent)),
          };
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  _Answer _aniList(
    Map<String, dynamic> asked,
    String? bearer, {
    required bool writes,
  }) {
    _Answer refused(int status, String message) => (
      status,
      {
        'data': null,
        'errors': [
          {'message': message, 'status': status},
        ],
      },
    );
    if (bearer != null && bearer != 'Bearer $signedIn') {
      return refused(400, 'Invalid token');
    }
    final variables = asked['variables'] as Map<String, dynamic>;
    final anime = _onAniList[variables[writes ? 'mediaId' : 'id']];
    if (writes) {
      if (bearer == null) return refused(401, 'Unauthorized.');
      final word = variables['status'] as String?;
      final standing = _standingBy(_aniListWords, word);
      if (word != null && standing == null) return refused(400, 'validation');
      if (anime == null) return refused(404, 'Not Found.');
      if (!anime.write(standing, variables['progress'] as int?)) {
        return refused(400, 'validation');
      }
      return (
        200,
        {
          'data': {
            'SaveMediaListEntry': {'id': 7},
          },
        },
      );
    }
    final query = (asked['query'] as String).split(RegExp(r'\s+')).join(' ');
    if (query.trim() != _aniListRead) return refused(400, 'Cannot query');
    if (anime == null) return refused(404, 'Not Found.');
    final entry = bearer == null ? null : anime.entry;
    return (
      200,
      {
        'data': {
          'Media': {
            'episodes': anime.episodes,
            'mediaListEntry': entry == null
                ? null
                : {'status': _aniListWords[entry.$1], 'progress': entry.$2},
          },
        },
      },
    );
  }

  _Answer _mal(Uri uri, String? bearer, String sent) {
    if (bearer == null) return (403, {'message': '', 'error': 'forbidden'});
    if (bearer != 'Bearer $_malWord') return (401, {'error': 'invalid_token'});
    final [version, kind, id, ...rest] = uri.pathSegments;
    final anime = _onMal[int.parse(id)];
    if (version != 'v2' || kind != 'anime' || anime == null) {
      return (404, {'message': '', 'error': 'not_found'});
    }
    if (rest.isNotEmpty) {
      final form = Uri.splitQueryString(sent);
      final word = form['status'];
      final standing = _standingBy(_malWords, word);
      final watched = int.tryParse(form['num_watched_episodes'] ?? '');
      if (rest.single != 'my_list_status' ||
          (standing == null && (word != null || watched == null)) ||
          !anime.write(standing, watched)) {
        return (400, {'message': 'invalid', 'error': 'bad_request'});
      }
      return (200, _malEntry(anime.entry!));
    }
    final fields = (uri.queryParameters['fields'] ?? '').split(',');
    final entry = anime.entry;
    return (
      200,
      {
        'id': int.parse(id),
        'title': 'Anime $id',
        if (fields.contains('num_episodes'))
          'num_episodes': anime.episodes ?? 0,
        if (fields.contains('my_list_status') && entry != null)
          'my_list_status': _malEntry(entry),
      },
    );
  }

  Map<String, Object?> _malEntry(Entry entry) => {
    'status': _malWords[entry.$1] ?? 'completed',
    'score': 0,
    'num_episodes_watched': entry.$2,
    'is_rewatching': entry.$1 == Standing.watchingAgain,
    'updated_at': '2026-12-22T00:00:00+00:00',
  };

  _Answer _renewal(Map<String, String> form) {
    if (form['grant_type'] != 'refresh_token' ||
        form['refresh_token'] != signedIn) {
      return (400, {'error': 'invalid_grant'});
    }
    _malWord = signedInAgain;
    return (
      200,
      {
        'token_type': 'Bearer',
        'access_token': signedInAgain,
        'refresh_token': signedIn,
      },
    );
  }

  static Standing? _standingBy(Map<Standing, String> words, String? word) {
    for (final MapEntry(:key, :value) in words.entries) {
      if (value == word) return key;
    }
    return null;
  }

  @override
  void close({bool force = false}) {}
}
