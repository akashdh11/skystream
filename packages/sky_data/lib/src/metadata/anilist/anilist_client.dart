import 'dart:async';
import 'dart:convert' show jsonEncode;

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:meta/meta.dart' show visibleForTesting;
import 'package:sky_core/sky_core.dart' show MemoryPressureLevel;
import 'package:sky_net/sky_net.dart' show SkyNetExtra;

import '../bounded_memo.dart';
import '../metadata_support.dart';
import '../request_gate.dart';
import 'anilist_failure.dart';
import 'anilist_models.dart';
import 'anilist_queries.dart';

/// The least time between two of AniList's requests: a send starts no earlier
/// than this after the last one ended (plan 3A, Rulings 3A-19 and 3A-54; D1).
///
/// 2 s keeps a busy queue under 30 requests a minute. The live check read
/// `X-RateLimit-Limit` 30, below the 90 a minute AniList had long published,
/// so the rate rule set it to ⌈60,000 ÷ 30⌉ ms (Ruling 3A-54). The rule: a
/// reading below 86 makes this ⌈60,000 ÷ limit⌉ ms, at most the gate's 10 s
/// `maxWait`. It is that one line: the client's tests read this name, never
/// its value.
const Duration kAniListMinGap = Duration(milliseconds: 2000);

/// AniList's GraphQL API and ani.zip's mappings, on sky_net's client (plan 3A;
/// D1, D2): Explore's Anime sections, a search, a title's details, what
/// ani.zip maps a title to, and the episodes it names (plan 4D, 4D-R12).
///
/// ## The queues
///
/// Each service has a queue of its own, a [RequestGate] the client keeps
/// (Rulings 3A-10, 3A-19): one request at a time, in the order they are asked.
/// AniList's sends go at least `minGap` apart, [kAniListMinGap] by default,
/// and ani.zip's `aniZipGap`, 250 ms, so a hero's five mappings take about a
/// second and never wait on AniList's queue. The gap is between turns: sky_net
/// retries an outage, a 5xx and a 429 of up to 10 s inside a turn, with its own
/// back-off. A 429 that leaves sky_net holds its queue for its `Retry-After`,
/// at most 5 minutes, or for 2 s when it names none, and a turn that would
/// wait more than 10 s fails at once as [AniListRateLimited], sending nothing.
///
/// ## The memos
///
/// Nothing of either service is kept on disk: the answers live in memory, in
/// two [BoundedMemo]s (Rulings 3A-9, 3A-11):
/// - **AniList's answers,** 32 at most and 384 KiB at most, for 15 minutes,
///   each under its operation and its variables as JSON, their names sorted.
///   One of more than 64 KiB, as an anime with hundreds of episodes to stream
///   has it, isn't kept (plan 4D, Task 4D-1): it would push out every other
///   one, and the page that shows it holds it;
/// - **ani.zip's mappings,** 128 at most and 64 KiB at most, for a day, each
///   under its AniList id. A title ani.zip has no mapping for is an answer, an
///   empty mapping, kept like any other.
///
/// ani.zip's episodes are kept nowhere: a long title's weigh more than every
/// mapping together, and the page that asked for them holds them.
///
/// A call the memo answers sends nothing. A call queued behind its twin reads
/// the memo again when its turn comes, before any wait, so it sends nothing
/// and spends no gap: Explore's Anime hero asks what its first row asks (M9).
/// [onMemoryPressure] empties both at [MemoryPressureLevel.critical].
///
/// ## The request core
///
/// Every call that asks either service goes through one private method,
/// which, in order:
/// 1. **refuses a cancelled token,** as [MetadataCancelled], before anything
///    else, so a call's outcome never turns on what the memo holds;
/// 2. **reads the memo,** and answers from it when it can;
/// 3. **makes a cancel token of the call's own,** which the caller's cancels
///    while the call runs. The queue and dio each hang a listener on the token
///    they are given, which lives as long as the token: a token a caller kept
///    for many calls would keep every one of them reachable (3A-2's
///    re-review). The caller's token reaches the call only through
///    `linkCancel`'s link, which the call's end empties. That link is itself
///    one listener a call on the caller's token, kept until the token is
///    cancelled: so a caller passes a token per request, or one per provider
///    that it cancels when the request is no longer wanted, and a cancel is
///    what takes a request it gave up out of the queue;
/// 4. **waits its turn and sends,** off the clearance ([skipClearanceExtra]),
///    so a check page met on it files nothing: AniList's request a POST of
///    `{query, variables}` marked safe to send twice
///    ([SkyNetExtra.idempotent]), ani.zip's a GET (Ruling 3A-19);
/// 5. **maps a failure** by `metadataOutcomeOf` to one of [AniListFailure]'s
///    kinds, or to [MetadataCancelled] for a cancel, logs it once by its kind
///    alone, as `anilist: <call> failed (<kind>)` or
///    `ani.zip: <call> failed (<kind>)`, and throws it with the failed call's
///    stack, dropping the error, which may hold the address (Rulings 3A-6,
///    3A-7). A cancel logs nothing.
///
/// ## Reading an answer
///
/// Forgiving (Ruling 3A-22; Review Focus 1): `data.Page.media` as a list, or
/// `data.Media` as an object, is read, with or without GraphQL's `errors`
/// beside it. A null `data.Media`, or a 404, is [AniListNotFound]; any other
/// shape is [AniListUnreadable], logged with its parse error's type. In a list,
/// an item with no int `id` or no title at all is skipped. ani.zip's 404 is an
/// empty mapping (Ruling 3A-23), or no episodes.
final class AniListClient {
  /// A client that reads its HTTP client from [dio] at each request: the app's
  /// is `skyDioProvider`'s client.
  ///
  /// [log] is bound to the zone the client is made in, and one that throws is
  /// ignored. `minGap` spaces AniList's sends and `aniZipGap` ani.zip's; a
  /// test of what the memos keep gives both zero, so as not to wait them out.
  AniListClient({
    required this._dio,
    this._endpoints = const AniListEndpoints(),
    MetadataLog? log,
    Duration minGap = kAniListMinGap,
    Duration aniZipGap = const Duration(milliseconds: 250),
  }) : _log = log == null ? null : Zone.current.bindBinaryCallback(log),
       _aniListGate = RequestGate(minGap: minGap),
       _aniZipGate = RequestGate(minGap: aniZipGap);

  final Dio Function() _dio;
  final AniListEndpoints _endpoints;
  final MetadataLog? _log;

  /// AniList's queue: one request at a time, `minGap` apart.
  final RequestGate _aniListGate;

  /// ani.zip's queue, apart from AniList's: ani.zip's limit is unknown
  /// (MF§4.4).
  final RequestGate _aniZipGate;

  /// AniList's answers of the last 15 minutes, a page or details, under
  /// `'<operation>\n<variables as JSON, names sorted>'`: 32 at most, 384 KiB at
  /// most, 64 KiB each at most (Ruling 3A-11; Task 4D-1).
  final BoundedMemo<Object> _answers = BoundedMemo(
    maxEntries: 32,
    maxBytes: 384 * 1024,
    maxEntryBytes: 64 * 1024,
    maxAge: const Duration(minutes: 15),
    weigh: _weighAnswer,
  );

  /// ani.zip's mappings of the last day, under the AniList id: 128 at most,
  /// 64 KiB at most (Ruling 3A-11).
  final BoundedMemo<AniZipMapping> _mappings = BoundedMemo(
    maxEntries: 128,
    maxBytes: 64 * 1024,
    maxAge: const Duration(hours: 24),
    weigh: _weighMapping,
  );

  /// Page [page] of [section], filtered by [filters]: a `Section` query with
  /// `aniListSectionVariables`'s variables, the season sections' quarters read
  /// from `clock.now()` at the call, so a session that crosses a quarter asks
  /// the new one (Rulings 3A-20, 3A-21).
  Future<AniListPage> section(
    AniListSection section, {
    AniListFilters filters = const AniListFilters(),
    int page = 1,
    CancelToken? cancelToken,
  }) async => _askAniList(
    'section',
    'Section',
    kAniListSectionQuery,
    aniListSectionVariables(section, filters, page: page, now: clock.now()),
    read: (data) => readAniListPage(data, page: page),
    cancelToken: cancelToken,
  );

  /// Page [page] of the titles that match [query], best match first: a
  /// `Search` query with `aniListSearchVariables`'s variables (Ruling 3A-22;
  /// N4).
  ///
  /// The query is trimmed, as TMDB's search trims one, and its case is kept:
  /// so a query with spaces about it is the same search, one request and one
  /// memo entry (Ruling 3A-49). Once trimmed, an empty query is an empty page,
  /// asked of nobody.
  Future<AniListPage> search(
    String query, {
    int page = 1,
    CancelToken? cancelToken,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return AniListPage(items: const [], page: page, hasNextPage: false);
    }
    return _askAniList(
      'search',
      'Search',
      kAniListSearchQuery,
      aniListSearchVariables(trimmed, page: page),
      read: (data) => readAniListPage(data, page: page),
      cancelToken: cancelToken,
    );
  }

  /// The title [id]'s details: a `Details` query of it (Ruling 3A-22). A title
  /// AniList doesn't hold, a null `Media` or a 404, is [AniListNotFound], and
  /// is not kept.
  Future<AniListDetails> details(int id, {CancelToken? cancelToken}) async =>
      _askAniList(
        'details',
        'Details',
        kAniListDetailsQuery,
        {'id': id},
        read: readAniListDetails,
        cancelToken: cancelToken,
      );

  /// What ani.zip maps the AniList title [anilistId] to, from the memo when it
  /// holds it, else from `GET <aniZip>/mappings?anilist_id=<id>` (Ruling
  /// 3A-23).
  ///
  /// A title ani.zip has no mapping for, its 404, is an empty mapping, every
  /// field but the id null: an answer, not a failure, kept for its day like
  /// any other (D2). Any other failure is an [AniListFailure], logged as
  /// `ani.zip: mapping failed (<kind>)`.
  Future<AniZipMapping> mapping(
    int anilistId, {
    CancelToken? cancelToken,
  }) async {
    final key = '$anilistId';
    return _ask(
      'ani.zip',
      'mapping',
      _aniZipGate,
      remembered: () => _mappings[key],
      cancelToken: cancelToken,
      send: (token) async {
        final mapping = await _getAniZip(
          _aniListId(anilistId),
          read: (body) => readAniZipMapping(anilistId, body),
          unknown: AniZipMapping(anilistId: anilistId),
          cancelToken: token,
        );
        _mappings[key] = mapping;
        return mapping;
      },
    );
  }

  /// What [mapping] gives, and with it a reading of the episodes that the same
  /// answer names ([episodes]), for a page that finds out only later whether it
  /// wants them. They are read when that is called, and kept nowhere.
  ///
  /// The reading is null when the mapping comes from the memo, which doesn't
  /// hold them.
  Future<(AniZipMapping, List<AniZipEpisode> Function()?)> mappingAndEpisodes(
    int anilistId, {
    CancelToken? cancelToken,
  }) async {
    final key = '$anilistId';
    return _ask(
      'ani.zip',
      'mapping',
      _aniZipGate,
      remembered: () => switch (_mappings[key]) {
        final known? => (known, null),
        null => null,
      },
      cancelToken: cancelToken,
      send: (token) async {
        final answer =
            await _getAniZip<(AniZipMapping, List<AniZipEpisode> Function())>(
              _aniListId(anilistId),
              read: (body) => (
                readAniZipMapping(anilistId, body),
                () => readAniZipEpisodes(body),
              ),
              unknown: (AniZipMapping(anilistId: anilistId), () => const []),
              cancelToken: token,
            );
        _mappings[key] = answer.$1;
        return answer;
      },
    );
  }

  /// The episodes ani.zip names of the AniList title [anilistId], then its
  /// specials (plan 4D, 4D-R12): from the address [mapping] asks, in the same
  /// queue. They are kept nowhere, so each call asks: its caller holds them.
  ///
  /// A title ani.zip doesn't know, its 404, has none: an answer, not a
  /// failure, as it is an empty mapping. Any other failure is an
  /// [AniListFailure], logged as `ani.zip: episodes failed (<kind>)`.
  Future<List<AniZipEpisode>> episodes(
    int anilistId, {
    CancelToken? cancelToken,
  }) => _episodes(_aniListId(anilistId), cancelToken);

  /// The same of the title that MyAnimeList has as [malId], for one that nobody gave
  /// AniList's id of.
  Future<List<AniZipEpisode>> episodesOfMyAnimeList(
    int malId, {
    CancelToken? cancelToken,
  }) => _episodes({'mal_id': '$malId'}, cancelToken);

  Future<List<AniZipEpisode>> _episodes(
    Map<String, String> id,
    CancelToken? cancelToken,
  ) => _ask(
    'ani.zip',
    'episodes',
    _aniZipGate,
    remembered: () => null,
    cancelToken: cancelToken,
    send: (token) => _getAniZip(
      id,
      read: readAniZipEpisodes,
      unknown: const [],
      cancelToken: token,
    ),
  );

  /// Empties both memos at [MemoryPressureLevel.critical], and keeps them at
  /// [MemoryPressureLevel.background] (Ruling 3A-11).
  void onMemoryPressure(MemoryPressureLevel level) {
    switch (level) {
      case MemoryPressureLevel.critical:
        _answers.clear();
        _mappings.clear();
      case MemoryPressureLevel.background:
        // A quick return to Explore finds its rows and its hero still there.
        break;
    }
  }

  /// How many answers the client keeps in memory: AniList's and ani.zip's.
  int get cachedEntries => _answers.length + _mappings.length;

  /// What the answers the client keeps in memory weigh, both memos together,
  /// by the memos' rule: one figure for the device suite (N2).
  int get cachedBytes => _answers.bytes + _mappings.bytes;

  /// For tests: the client's two queues, AniList's and ani.zip's, whose
  /// waiting turns a test reads by [RequestGate.debugWakeListeners].
  @visibleForTesting
  ({RequestGate aniList, RequestGate aniZip}) get debugGates =>
      (aniList: _aniListGate, aniZip: _aniZipGate);

  /// Asks AniList [operation], whose text is [query], with [variables], and
  /// gives [read]'s reading of its answer, which keeps it for 15 minutes. A
  /// null reading is [AniListNotFound]. [call] is the log's word for the call.
  Future<T> _askAniList<T extends Object>(
    String call,
    String operation,
    String query,
    Map<String, Object> variables, {
    required T? Function(Object? data) read,
    CancelToken? cancelToken,
  }) {
    final key = '$operation\n${_jsonSorted(variables)}';
    return _ask(
      'anilist',
      call,
      _aniListGate,
      remembered: () => switch (_answers[key]) {
        final T answer => answer,
        _ => null,
      },
      cancelToken: cancelToken,
      send: (token) async {
        final response = await _dio().postUri<Object?>(
          Uri.parse(_endpoints.graphQl),
          data: {'query': query, 'variables': variables},
          options: Options(
            headers: {Headers.acceptHeader: Headers.jsonContentType},
            extra: {...skipClearanceExtra, SkyNetExtra.idempotent: true},
          ),
          cancelToken: token,
        );
        final answer = read(response.data) ?? (throw const AniListNotFound());
        _answers[key] = answer;
        return answer;
      },
    );
  }

  static Map<String, String> _aniListId(int id) => {'anilist_id': '$id'};

  /// Asks ani.zip after the title that a service has as [id],
  /// `GET <aniZip>/mappings?anilist_id=<id>`, and gives [read]'s reading of
  /// its answer, or [unknown] when it knows no such title, its 404.
  Future<T> _getAniZip<T>(
    Map<String, String> id, {
    required T Function(Object? body) read,
    required T unknown,
    required CancelToken cancelToken,
  }) async {
    try {
      final response = await _dio().getUri<Object?>(
        Uri.parse('${_endpoints.aniZip}/mappings').replace(queryParameters: id),
        options: Options(extra: skipClearanceExtra),
        cancelToken: cancelToken,
      );
      return read(response.data);
    } on DioException catch (error) {
      if (error.response?.statusCode != 404) rethrow;
      return unknown;
    }
  }

  /// The request core: refuses a cancelled [cancelToken], then gives
  /// [remembered]'s answer, or sends [send] at its turn in [gate], with a
  /// cancel token of the call's own, and gives its answer, which [send] keeps.
  /// [source] and [call] are the log's words.
  ///
  /// A cancelled token is refused before the memo is read, as the queue
  /// refuses one at a turn, so a call comes to one outcome whatever the memo
  /// holds (Ruling 3A-49). It logs nothing and hangs nothing on the token.
  Future<T> _ask<T extends Object>(
    String source,
    String call,
    RequestGate gate, {
    required T? Function() remembered,
    required Future<T> Function(CancelToken token) send,
    CancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) throw const MetadataCancelled();
    final known = remembered();
    if (known != null) return known;
    final token = CancelToken();
    final unlink = linkCancel(cancelToken, token);
    try {
      return await gate.run(
        () => _holdingOn429(gate, () => send(token)),
        cached: remembered,
        cancelToken: token,
      );
    } catch (error, stackTrace) {
      final outcome = error is AniListNotFound
          ? const MetadataOutcome(MetadataOutcomeKind.notFound)
          : metadataOutcomeOf(error);
      logFailure(_log, source, call, outcome);
      Error.throwWithStackTrace(_failureOf(outcome), stackTrace);
    } finally {
      unlink();
    }
  }
}

/// How long a 429 that names no wait holds its queue: v2's 2 s (MF§1.2).
const Duration _holdWithoutRetryAfter = Duration(seconds: 2);

/// The longest a 429 holds its queue: 5 minutes, five times the 60 s AniList's
/// own 429s ask (plan 3A's final fix wave; the final review's M3).
///
/// A CDN or a proxy in front of AniList can answer 429 with an hour's or a
/// day's `Retry-After`, and the client lives as long as the app: held for
/// that, every Anime row would read "rate limited" until a restart. Capped, a
/// request after 5 minutes is sent, and a 429 then holds again.
const Duration _longestHold = Duration(minutes: 5);

/// Sends [send] and, when its answer is a 429 that sky_net's retries did not
/// see through, holds [gate] for its `Retry-After`, at most 5 minutes
/// ([_longestHold]), or for 2 s when it names none, before the failure goes
/// on (Ruling 3A-19). The hold is set inside the turn, so the turn behind it
/// reads it. The failure keeps the wait the 429 asked for.
Future<T> _holdingOn429<T>(RequestGate gate, Future<T> Function() send) async {
  try {
    return await send();
  } on DioException catch (error) {
    final outcome = metadataOutcomeOf(error);
    if (outcome.kind == MetadataOutcomeKind.rateLimited) {
      final asked = outcome.retryAfter ?? _holdWithoutRetryAfter;
      gate.holdFor(asked > _longestHold ? _longestHold : asked);
    }
    rethrow;
  }
}

/// [variables] as JSON, their names sorted: a memo key's second half (Ruling
/// 3A-11). The variables' values are numbers, text and lists, never a map, so
/// the top level is all there is to sort.
String _jsonSorted(Map<String, Object> variables) => jsonEncode({
  for (final name in variables.keys.toList()..sort()) name: variables[name],
});

/// What an answer weighs in the memo: a page's or details' own weight (Ruling
/// 3A-9).
int _weighAnswer(Object answer) => switch (answer) {
  AniListPage(:final weight) => weight,
  AniListMedia(:final weight) => weight,
  _ => objectWeight,
};

/// What a mapping weighs in the memo: its own weight (Ruling 3A-9).
int _weighMapping(AniZipMapping mapping) => mapping.weight;

/// The failure the client throws for [outcome]: one of [AniListFailure]'s
/// kinds, or [MetadataCancelled] for a cancel.
Exception _failureOf(MetadataOutcome outcome) => switch (outcome.kind) {
  MetadataOutcomeKind.cancelled => const MetadataCancelled(),
  MetadataOutcomeKind.refused => const AniListRefused(),
  MetadataOutcomeKind.rateLimited => AniListRateLimited(
    retryAfter: outcome.retryAfter,
  ),
  MetadataOutcomeKind.offline => const AniListOffline(),
  MetadataOutcomeKind.notFound => const AniListNotFound(),
  MetadataOutcomeKind.unreadable => const AniListUnreadable(),
};
