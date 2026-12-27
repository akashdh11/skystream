/// The metadata clients on a device (plan 3A, Task 3A-10; Rulings 3A-30 (3)
/// and 3A-32): TMDB's and AniList's clients against their stand-ins, which run
/// in the suite's own process on the device's loopback, through the app's real
/// `skyDioProvider`: dart:io's sockets, drift's database on the device's file
/// system, and sky_net's JSON worker for an answer over 64 KiB. It proves D1
/// on the device: the planted key reaches the TMDB stand-in as its `api_key`,
/// and no file, row or log line.
///
/// The app's providers are built in a container of the suite's own, as the
/// compatibility suite builds one (`integration_test/compat/compat_rig.dart`),
/// with five overrides:
/// - the support folder: a temporary folder, deleted at the end, where the
///   database lives, and the log's file, attached as start-up attaches it
///   (`diagnostics/app.log`);
/// - DoH settings that are the defaults ([DefaultDohSettings]): DoH off;
/// - a clearance hook of the suite's own, which notes each request's extras and
///   adds nothing, since integration_test/ imports nothing from test/;
/// - TMDB's and AniList's endpoints: the stand-ins'.
///
/// The suite's own TMDB client is built over the container's `skyDioProvider`
/// with 3 s ages and `logMetadata`, and reads `TmdbConfig`'s key, the
/// person's, which is the planted one. The app's own clients
/// (`tmdbClientProvider`, `aniListClientProvider`) take the key order and
/// AniList's spacing. A second AniList client, with no gaps, fills AniList's
/// memos.
///
/// What runs, in order, in `setUpAll`; the cases then read what it left:
/// 0. **The key order** (3A-8's review, M3): a search on the app's TMDB client
///    carries the person's key, then Nuvio's, then the build's. The build's
///    key is the commands' made-up `TMDB_API_KEY`. A run without the define,
///    as CI's desktop smoke step is, ends on no key, `TmdbNoKey`, asked of
///    nobody; a run given any other build key withholds it and fails.
/// 1. **TMDB:** a list page stored (answered 200, its row awaited in drift, 5 s
///    at most); the same again, fresh (nothing reaches the stand-in); past its
///    3 s age, revalidated (`If-None-Match`, answered 304); a discover list,
///    its key without discover's date bound, and the films' genres (Ruling
///    3A-30 (3)); film 1's details, over 64 KiB, through the JSON worker; a
///    season; a `/find`; and 70 suggestions, which fill the memo while the
///    stand-in is up and add no row.
/// 2. **A 500 three times** on a list page not yet asked, so that neither a
///    fresh nor a stale answer stands in (N5): offline, logged by its kind.
/// 3. **Stale:** the stand-in closed, the list past its age is answered from
///    drift's row.
/// 4. **AniList:** three sections at once, which reach the stand-in at least
///    `kAniListMinGap` apart by its clock; a 429 with `Retry-After: 2`, which
///    sky_net waits out inside the turn; a search, a details and a mapping.
/// 5. **The memos at their bounds:** AniList's two, filled past their entry
///    bounds by the second client, beside TMDB's, filled in step 1. RSS is
///    read before and after the filling, each a median of 5 reads 200 ms
///    apart.
/// 6. **The scan:** drift's keys read, the database closed and the log
///    flushed; then no file under the support folder, and no line talker
///    logged, holds a key.
///
/// talker keeps only its newest 300 entries (`kAppLogHistoryLimit`), so each
/// step starts with the history empty, and reads it at its end, failing a
/// step that filled it. The scan of the log's file backs those reads with
/// every line. No step asks a season section, so nothing turns on the AniList
/// stand-in's quarters, which it fixes from the day it starts.
///
/// **Sockets** are held to the loopback ([LoopbackOnly]), so a wrong address
/// fails the suite rather than reach a host. Loopback hosts go DIRECT,
/// whatever proxy the environment names ([LoopbackDirect]): on macOS the app
/// keeps the shell's environment, and this suite, not its command, keeps an
/// exported `http_proxy` off the stand-ins. No proxy variable needs clearing.
///
/// It prints one line after the last case, `METADATA-ROUND {json}`, every
/// figure null that its step did not reach:
/// - `stored`, `fresh`, `revalidated` and `stale`: TMDB's cache counts, from
///   the stand-in's log and drift's rows (Ruling 3A-32): a 200 that wrote a
///   row, a call that sent nothing, a request with `If-None-Match` answered
///   304, a call answered after the stand-in closed. 6, 1, 1 and 1: the six
///   stored calls are the list page, the discover list, genres, details, a
///   season and a `/find`.
/// - `suggestion_rows`: drift's rows of `/search/multi`. 0.
/// - `anilist_min_gap_ms`, the gap in force; `anilist_gaps_ms`, between
///   AniList's turns at the stand-in, each at least the gap; and
///   `retry_after_wait_ms`, from the 429 to its retry, at least 2,000.
/// - `memo_bytes`: `tmdb`, at most 65,536; `anilist`, its two memos, at most
///   458,752; and `all`, at most 524,288 (N2).
/// - `rss_before_mb` and `rss_after_mb`: informational.
/// - `files_holding_key` and `log_lines_holding_key`: 0 each.
/// - `clearance_skipped`: `all`.
/// - `key_order`: `person`, `nuvio`, then `build`, or `none` without the
///   define.
///
/// The commands, the plan's exit's steps 2 and 4, each with a made-up build
/// key. On the TV emulator, the preview app uninstalled first:
///
/// ```
/// flutter test integration_test/metadata/metadata_clients_test.dart \
///   -d SERIAL --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview \
///   --dart-define=TMDB_API_KEY=made-up-build-key-3a10 --no-uninstall
/// adb -s SERIAL shell am force-stop dev.akash.skystream.preview
/// ```
///
/// On macOS, under the preview-data guard, then `build/macos` removed (N3):
///
/// ```
/// flutter test integration_test/metadata/metadata_clients_test.dart -d macos \
///   --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview \
///   --dart-define=TMDB_API_KEY=made-up-build-key-3a10
/// rm -rf build/macos
/// ```
// The printed line is the round's record.
// ignore_for_file: avoid_print
library;

import 'dart:convert' show jsonDecode;
import 'dart:io';

import 'package:dio/dio.dart' show Dio, Interceptor, InterceptorsWrapper;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show LogFileSink, TmdbConfig, TmdbKind;
import 'package:sky_data/sky_data.dart'
    show
        AniListClient,
        AniListDetails,
        AniListEndpoints,
        AniListPage,
        AniListSection,
        AniZipMapping,
        TmdbCacheTimes,
        TmdbClient,
        TmdbEndpoints,
        TmdbGenreItem,
        TmdbList,
        TmdbListItem,
        TmdbNoKey,
        TmdbOffline,
        TmdbPage,
        TmdbRef,
        TmdbSeasonDetails,
        TmdbTitleDetails,
        kAniListMinGap,
        kDatabaseFileName,
        skipClearanceExtra,
        tmdbCacheKey;
import 'package:sky_net/sky_net.dart'
    show CachedResponse, ClearanceHook, HttpCacheStore, SkyHttpConfig;
import 'package:sky_test/sky_test.dart'
    show
        AniListStandIn,
        LoopbackDirect,
        LoopbackOnly,
        StandInRequest,
        TmdbStandIn,
        filesHolding;
import 'package:skystream/app/diagnostics/diagnostics_directory.dart'
    show diagnosticsDirectory;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        appSupportDirectoryProvider,
        databaseClosesProvider;
import 'package:skystream/common/metadata/metadata_providers.dart'
    show
        aniListClientProvider,
        aniListEndpointsProvider,
        logMetadata,
        tmdbClientProvider,
        tmdbEndpointsProvider;
import 'package:skystream/common/net/net_providers.dart'
    show
        clearanceHookProvider,
        dohSettingsStoreProvider,
        httpCacheStoreProvider,
        skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart'
    show attachLogFileSink, flushAppLog, kAppLogHistoryLimit, talker;
import 'package:talker/talker.dart' as talker_api show LogLevel;

import '../support/bare_container.dart' show DefaultDohSettings;
import 'metadata_round.dart';

/// The planted key, the person's: a made-up value, never a real key (Ruling
/// 3A-30). The TMDB stand-in takes it alone.
const _planted = 'planted-3a-key-0042';

/// Nuvio's key: made up too. The stand-in refuses it.
const _nuvioKey = 'made-up-nuvio-key-3a10';

/// The build's key the commands give as `TMDB_API_KEY`: made up, so the third
/// rung of the key order carries a key the stand-in refuses. A run given any
/// other build key withholds it.
const _madeUpBuildKey = 'made-up-build-key-3a10';

/// The suite's TMDB ages: 3 s each, so a stored answer goes stale within the
/// run, and a slow device's first write still lands with time left to show the
/// fresh answer (3A-10's review, M1). The waits read each row's own expiry, so
/// they follow this.
const _age = Duration(seconds: 3);
const _ages = TmdbCacheTimes(
  list: _age,
  genres: _age,
  details: _age,
  season: _age,
  find: _age,
);

/// How long the suite waits for drift's row: the cache writes without waiting
/// (`packages/sky_net/lib/src/cache/http_cache_interceptor.dart`).
const _rowWait = Duration(seconds: 5);

/// TMDB's search path, which nothing stores.
const _searchPath = '/3/search/multi';

/// The 70 suggestion queries, which fill the memo past its 64 entries, each
/// with the 10 titles a suggestion keeps at most: of the stand-in's 700 films,
/// `Film 1` to `Film 69` each match at least 10, and `Series 10` its 30
/// series. 64 such answers weigh about 42 KB, so the entry bound binds before
/// the byte bound.
final _suggestionQueries = [
  for (var film = 1; film <= 69; film++) 'Film $film',
  'Series 10',
];

/// The line the 500's failure logs, by its kind alone.
const _offlineLine = 'tmdb: list failed (offline)';

/// The figures of the line, in its order, each null until its step has run.
Map<String, Object?> _noFigures() => {
  'stored': null,
  'fresh': null,
  'revalidated': null,
  'stale': null,
  'suggestion_rows': null,
  'anilist_min_gap_ms': kAniListMinGap.inMilliseconds,
  'anilist_gaps_ms': null,
  'retry_after_wait_ms': null,
  'memo_bytes': null,
  'rss_before_mb': null,
  'rss_after_mb': null,
  'files_holding_key': null,
  'log_lines_holding_key': null,
  'clearance_skipped': null,
  'key_order': null,
};

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  _Round? opened;
  final figures = _noFigures();
  // Each part the set-up made, undone in reverse after the last case, however
  // far the set-up got.
  final undo = <Future<void> Function()>[];

  _Round round() => opened ?? fail('the round did not open');

  setUpAll(() async {
    final round = opened = await _Round.open(undo);
    await round.run();
    figures.addAll(round.figures());
  });

  tearDownAll(() async {
    print(metadataRoundLine(figures));
    // Every step runs, whatever an earlier one threw; the first error is
    // thrown after them.
    (Object, StackTrace)? failed;
    for (final step in undo.reversed) {
      try {
        await step();
      } on Object catch (error, stack) {
        failed ??= (error, stack);
      }
    }
    if (failed != null) Error.throwWithStackTrace(failed.$1, failed.$2);
  });

  testWidgets('each step of the round ran to its end', (_) async {
    // A step that threw is named with its error's type and stack, never its
    // message.
    expect(round().stepErrors, isEmpty);
  });

  testWidgets("the key order reaches the request: the person's key, then "
      "Nuvio's, then the build's", (_) async {
    const build = TmdbConfig.buildTimeApiKey;
    // Compared as a truth value: a run given a real key fails here without
    // printing it, and the round withheld it.
    expect(
      build.isEmpty || build == _madeUpBuildKey,
      isTrue,
      reason: "the build's key is the commands' made-up one, or none",
    );
    expect(round().keyOrder, [
      'person',
      'nuvio',
      if (build.isEmpty) 'none' else 'build',
    ]);
    // Nuvio's key, and the build's, are refused, each logged by its kind
    // alone; no key logs nothing.
    expect(round().warnings['the key order'], [
      'tmdb: search failed (refused)',
      if (build.isNotEmpty) 'tmdb: search failed (refused)',
    ]);
    expect(figures['key_order'], round().keyOrder);
  });

  testWidgets("TMDB's list is stored, fresh, then revalidated with a 304, in "
      'drift under a key without the key', (_) async {
    final r = round();
    final stored = r.listStored!;
    expect(stored.failureKind, isNull);
    expect(stored.answer, isA<TmdbPage<Object?>>());
    expect(
      [for (final s in stored.sent) '${s.path} ${s.status}'],
      ['/3/movie/now_playing 200'],
    );
    // The planted key went as the request's api_key, compared as a truth
    // value: the stand-in answers no other key 200.
    expect(
      stored.sent.single.query['api_key'] == _planted,
      isTrue,
      reason: "the planted key went as the request's api_key",
    );
    expect(r.listRowSeen, isNotNull, reason: 'drift kept the row within 5 s');
    // The fresh call is fresh only while the row is: a row that took longer
    // than its age to land, or a call made after it, can't show it. So the
    // cause is named before the call is judged.
    final expiry = r.listRowSeen!.expiresAt;
    expect(
      r.listRowSeenAt!.isBefore(expiry),
      isTrue,
      reason: "drift's row landed within its 3 s age",
    );
    expect(
      r.listFreshAt!.isBefore(expiry),
      isTrue,
      reason: "the fresh call came within the row's 3 s age",
    );

    final fresh = r.listFresh!;
    expect(fresh.failureKind, isNull);
    expect(fresh.sent, isEmpty, reason: 'drift answered, asking nobody');
    expect(fresh.answer == stored.answer, isTrue);

    final revalidated = r.listRevalidated!;
    expect(revalidated.failureKind, isNull);
    expect(revalidated.answer == stored.answer, isTrue);
    expect(revalidated.sent, hasLength(1));
    expect(
      revalidated.sent.single.headers.containsKey('if-none-match'),
      isTrue,
    );
    expect(revalidated.sent.single.status, 304);
    expect(
      r.listRowRefreshed,
      isTrue,
      reason: 'the 304 kept the row for another age',
    );

    expect(
      (figures['stored'], figures['fresh'], figures['revalidated']),
      (6, 1, 1),
    );
  });

  testWidgets("a discover list and genres are stored, under keys without the "
      "key or discover's date bound", (_) async {
    final r = round();
    final discover = r.discover!;
    final genres = r.genres!;
    for (final call in [discover, genres]) {
      expect(call.failureKind, isNull);
      expect([for (final s in call.sent) s.status], [200]);
    }
    final page = discover.answer! as TmdbPage<TmdbListItem>;
    expect(page.items, isNotEmpty);
    expect(page.items.every((item) => item.kind == TmdbKind.movie), isTrue);
    expect(genres.answer! as List<TmdbGenreItem>, isNotEmpty);
    expect(
      (r.landed['discover'], r.landed['genres']),
      (true, true),
      reason: 'drift kept each row within 5 s',
    );
    // Discover's request carried its date bound, and drift's key holds none,
    // so a stored answer stands in across midnight (Ruling 3A-14; I1).
    expect(discover.sent.single.path, '/3/discover/movie');
    expect(discover.sent.single.query.containsKey('release_date.lte'), isTrue);
    final key = r.discoverKey!;
    expect(key.contains('/3/discover/movie'), isTrue);
    expect(key.contains('release_date.lte'), isFalse);
  });

  testWidgets("film 1's details, over 64 KiB, a season and a /find are "
      'stored; 70 suggestions add no row', (_) async {
    final r = round();
    final details = r.details!;
    expect(details.failureKind, isNull);
    final title = details.answer! as TmdbTitleDetails;
    expect((title.kind, title.id), (TmdbKind.movie, 1));
    expect(title.logoUrl, isNotNull, reason: 'a logo was picked');
    // Over the client's threshold for sky_net's JSON worker, which parsed it.
    expect(
      r.detailsBytes,
      greaterThan(const SkyHttpConfig().jsonIsolateThreshold),
    );

    final season = r.season!;
    expect(season.failureKind, isNull);
    final episodes = season.answer! as TmdbSeasonDetails;
    expect((episodes.tvId, episodes.number), (1001, 1));
    expect(episodes.episodes, hasLength(3));

    final find = r.find!;
    expect(find.failureKind, isNull);
    expect(find.answer, const TmdbRef(TmdbKind.movie, 2));

    // Each of the three was a 200 whose row drift kept.
    for (final call in [details, season, find]) {
      expect([for (final s in call.sent) s.status], [200]);
    }
    expect(
      [r.landed['details'], r.landed['season'], r.landed['find']],
      [true, true, true],
      reason: 'drift kept each row within 5 s',
    );

    // The suggestions: every one answered, each its own request, and drift's
    // rows as they were, the six stored calls'.
    expect(r.suggestions.map((call) => call.failureKind).nonNulls, isEmpty);
    expect(
      r.suggestions.every(
        (call) => (call.answer! as List<String>).length == 10,
      ),
      isTrue,
      reason: 'each suggestion kept 10 titles',
    );
    expect([
      for (final call in r.suggestions)
        for (final s in call.sent) s.path,
    ], List.filled(_suggestionQueries.length, _searchPath));
    expect((r.rowsBeforeSuggestions, r.rowsAfterSuggestions), (6, 6));
    expect(figures['suggestion_rows'], 0);
  });

  testWidgets('a 500 three times on a list page not yet asked is offline, '
      'logged by its kind alone', (_) async {
    final r = round();
    final offline = r.offline!;
    // By its type: a failure's text is never printed.
    expect(
      offline.failure is TmdbOffline,
      isTrue,
      reason: 'it threw ${offline.failureKind}',
    );
    // The send and sky_net's two retries, each taking a 500 armed for it.
    expect([
      for (final s in offline.sent) '${s.path} ${s.query['page']} ${s.status}',
    ], List.filled(3, '/3/movie/now_playing 2 500'));
    expect(r.warnings['a 500 three times'], [_offlineLine]);
  });

  testWidgets('with the stand-in closed, the list past its age is answered '
      "from drift's stale row", (_) async {
    final r = round();
    final stale = r.stale!;
    expect(r.staleRowExpired, isTrue, reason: 'the row was past its age');
    expect(stale.failureKind, isNull);
    expect(stale.sent, isEmpty, reason: 'the stand-in was closed');
    expect(stale.answer == r.listStored!.answer, isTrue);
    expect(r.warnings['stale'], isEmpty);
    expect(figures['stale'], 1);
  });

  testWidgets("AniList's turns reach the stand-in at least kAniListMinGap "
      'apart, and a 429 of 2 s is waited out', (_) async {
    final r = round();
    final posts = [
      for (final s in r.aniListSent)
        if (s.path == '/') s,
    ];
    // The three sections, the search's 429 and its retry, then the details.
    expect(
      [for (final s in posts) '${_operationOf(s)} ${s.status}'],
      [
        'Section 200',
        'Section 200',
        'Section 200',
        'Search 429',
        'Search 200',
        'Details 200',
      ],
    );
    final gaps = r.aniListGaps!;
    expect(gaps, hasLength(4));
    for (final (turn, gap) in gaps.indexed) {
      expect(
        gap >= kAniListMinGap,
        isTrue,
        reason: 'gap $turn, ${gap.inMilliseconds} ms',
      );
    }
    expect(r.retryAfterWait! >= const Duration(seconds: 2), isTrue);
    // sky_net saw the 429 through inside the turn: nothing failed, and
    // nothing was logged.
    expect(r.warnings['AniList'], isEmpty);
  });

  testWidgets("AniList's three sections, search, details and mapping answer "
      "through the app's client", (_) async {
    final r = round();
    for (final call in [...r.burst, r.search!, r.aniListDetails!, r.mapping!]) {
      expect(call.failureKind, isNull);
    }
    for (final call in r.burst) {
      final page = call.answer! as AniListPage;
      expect(page.page, 1);
      expect(page.items, isNotEmpty);
    }
    final found = r.search!.answer! as AniListPage;
    expect(found.items, isNotEmpty);
    expect(
      found.items.every(
        (media) => media.titleRomaji?.contains('Sutandoin 7') ?? false,
      ),
      isTrue,
      reason: 'the search answered only matching titles',
    );
    expect((r.aniListDetails!.answer! as AniListDetails).id, 2);
    final mapping = r.mapping!.answer! as AniZipMapping;
    expect((mapping.anilistId, mapping.tmdbId), (2, 5002));
    expect(
      [
        for (final s in r.aniListSent)
          if (s.path == '/mappings') '${s.query['anilist_id']} ${s.status}',
      ],
      ['2 200'],
    );
  });

  testWidgets('the memos at their bounds account for at most 512 KiB: '
      "TMDB's at most 64 KiB, AniList's two at most 448 KiB", (_) async {
    final r = round();
    expect(r.fills.map((call) => call.failureKind).nonNulls, isEmpty);
    // The stand-ins' answers are small enough that each memo's entry bound
    // binds before its byte bound: TMDB's 64 suggestions, AniList's 32 pages
    // and 128 mappings.
    expect(r.tmdbMemo!.entries, 64);
    expect(r.aniListMemo!.entries, 32 + 128);
    final bytes = figures['memo_bytes']! as Map<String, int>;
    expect(bytes['tmdb'], lessThanOrEqualTo(64 * 1024));
    expect(bytes['anilist'], lessThanOrEqualTo(448 * 1024));
    expect(bytes['all'], lessThanOrEqualTo(512 * 1024));
    expect(bytes['all'], bytes['tmdb']! + bytes['anilist']!);
    expect(figures['rss_before_mb'], isA<double>());
    expect(figures['rss_after_mb'], isA<double>());
  });

  testWidgets("every request went out with the clearance's opt-out", (_) async {
    final r = round();
    expect(figures['clearance_skipped'], 'all');
    // Every request the stand-ins answered went through the hook, and so did
    // the stale call's tries at the closed stand-in: the send and sky_net's
    // retries.
    expect(
      r.hook.extras.length,
      r.tmdbStandIn.requests.length +
          r.aniListStandIn.requests.length +
          const SkyHttpConfig().retry.maxRetries +
          1,
    );
  });

  testWidgets('no file under the support folder, and no line talker logged, '
      'holds a key', (_) async {
    final r = round();
    // Counted, never printed: each step's reading of talker's history, made
    // before it could fill, and the scan of every file, the log's among them.
    expect(r.logFindings, isEmpty);
    expect(figures['log_lines_holding_key'], 0);
    expect(r.filesHoldingKey, isEmpty);
    expect(figures['files_holding_key'], 0);
    // The scan read what the round wrote: drift's rows in the database, and
    // the 500's line in the log's file.
    expect(r.databaseHoldsRows, isTrue, reason: "the files hold drift's rows");
    expect(
      r.logFileHoldsLines,
      isTrue,
      reason: "the log's file holds the round's lines",
    );
    // drift's keys: the six stored calls', each without api_key or a key.
    final keys = r.driftKeys!;
    expect(keys, hasLength(6));
    expect(r.storedKeys.every(keys.contains), isTrue);
    expect(keys.any((key) => key.contains('api_key')), isFalse);
    expect(keys.any((key) => r.keys.any(key.contains)), isFalse);
  });

  testWidgets('no socket was asked off the loopback', (_) async {
    expect(round().guard.refused, isEmpty);
  });
}

/// The operation an AniList request named: the first `query <Name>` in its
/// body's `query`.
String? _operationOf(StandInRequest request) {
  final body = request.body;
  if (body == null) return null;
  final decoded = jsonDecode(body);
  if (decoded is! Map<String, Object?>) return null;
  final query = decoded['query'];
  if (query is! String) return null;
  return RegExp(r'query (\w+)').firstMatch(query)?.group(1);
}

/// What one call came to: the requests its stand-in received while it ran, in
/// order, and its answer or what it threw.
final class _Call {
  const _Call(this.sent, this.answer, this.failure);

  final List<StandInRequest> sent;
  final Object? answer;
  final Object? failure;

  /// What it threw, by its type alone, or null when it answered: a failure's
  /// text is never read.
  String? get failureKind => failure == null ? null : '${failure.runtimeType}';
}

/// A memo's reading: its entries and what they weigh.
typedef _Memo = ({int entries, int bytes});

/// A clearance hook that is ready at once, and whose interceptor notes each
/// request's extras and adds nothing: the suite's own, as integration_test/
/// imports nothing from test/ (`test/support/recording_clearance_hook.dart`).
/// It sees each request that reaches the network, a retry among them, and no
/// answer the cache gave.
final class _RecordingHook implements ClearanceHook {
  final List<Map<String, Object?>> _extras = [];

  /// Each request's extras, in the order they were sent.
  List<Map<String, Object?>> get extras => List.unmodifiable(_extras);

  late final Interceptor _interceptor = InterceptorsWrapper(
    onRequest: (options, handler) {
      _extras.add(Map.of(options.extra));
      handler.next(options);
    },
  );

  @override
  Future<void> ready() async {}

  @override
  Interceptor? interceptorFor(Dio dio) => _interceptor;
}

/// The round: the rig the set-up opens, the steps it runs, and what each left
/// for the cases.
final class _Round {
  _Round._({
    required this.support,
    required this.guard,
    required this.tmdbStandIn,
    required this.aniListStandIn,
    required this.hook,
    required this.container,
    required this.cache,
  }) : _tmdbApi = tmdbStandIn.api,
       _standInOrigins = [
         tmdbStandIn.api.authority,
         aniListStandIn.graphQl.authority,
       ];

  /// Opens the rig, and adds to [undo] what undoes each part, as it is made.
  static Future<_Round> open(List<Future<void> Function()> undo) async {
    // The sockets first: held to the loopback, and loopback hosts DIRECT,
    // whatever proxy the environment names.
    final guard = LoopbackOnly();
    final http = HttpOverrides.current;
    final io = IOOverrides.current;
    HttpOverrides.global = LoopbackDirect();
    IOOverrides.global = guard;
    undo.add(() async {
      HttpOverrides.global = http;
      IOOverrides.global = io;
    });

    // TmdbConfig's keys are the process's: none but the round's while it
    // runs, and none after it.
    void forgetKeys() {
      TmdbConfig.setUserApiKey(null);
      TmdbConfig.setNuvioApiKey(null);
    }

    forgetKeys();
    undo.add(() async => forgetKeys());

    final support = await Directory.systemTemp.createTemp('metadata_clients_');
    undo.add(() async {
      try {
        await support.delete(recursive: true);
      } on FileSystemException {
        // Left for the system's own sweep of its temporary folder.
      }
    });

    // The log's file, where start-up attaches it, under the support folder:
    // so the scan reads every line the round logged, past talker's newest
    // 300. Closed before the folder goes, after which it writes nothing.
    final sink = LogFileSink(
      dir: await diagnosticsDirectory(supportDirectory: () async => support),
    );
    attachLogFileSink(sink);
    undo.add(sink.close);

    // 700 films, so each suggestion query matches 10 titles or more.
    final tmdbStandIn = await TmdbStandIn.start(key: _planted, movies: 700);
    undo.add(tmdbStandIn.close);
    // 700 titles: 35 full pages of trending, for the memo of pages.
    final aniListStandIn = await AniListStandIn.start(anime: 700);
    undo.add(aniListStandIn.close);

    final hook = _RecordingHook();
    final container = ProviderContainer(
      overrides: [
        appSupportDirectoryProvider.overrideWithValue(support),
        dohSettingsStoreProvider.overrideWithValue(const DefaultDohSettings()),
        clearanceHookProvider.overrideWithValue(hook),
        tmdbEndpointsProvider.overrideWithValue(
          TmdbEndpoints(
            api: '${tmdbStandIn.api}',
            images: '${tmdbStandIn.images}',
          ),
        ),
        aniListEndpointsProvider.overrideWithValue(
          AniListEndpoints(
            graphQl: '${aniListStandIn.graphQl}',
            aniZip: '${aniListStandIn.aniZip}',
          ),
        ),
      ],
    );
    undo.add(() async {
      final closes = container.read(databaseClosesProvider);
      container.dispose();
      await closes.settle(const Duration(seconds: 10));
    });

    // The database opens at its first statement: opened here, so the first
    // row's write meets an open database, well inside its 3 s age.
    final cache = container.read(httpCacheStoreProvider)!;
    await cache.read('GET the round opens the database');
    return _Round._(
      support: support,
      guard: guard,
      tmdbStandIn: tmdbStandIn,
      aniListStandIn: aniListStandIn,
      hook: hook,
      container: container,
      cache: cache,
    );
  }

  final Directory support;
  final LoopbackOnly guard;
  final TmdbStandIn tmdbStandIn;
  final AniListStandIn aniListStandIn;
  final _RecordingHook hook;
  final ProviderContainer container;
  final HttpCacheStore cache;

  /// TMDB's stand-in's API root, read while it is open: a closed stand-in has
  /// no address to give.
  final Uri _tmdbApi;

  /// Each stand-in's `host:port`, read while it is open.
  final List<String> _standInOrigins;

  /// The suite's own TMDB client: 3 s ages, the person's key from
  /// `TmdbConfig`, and the app's log.
  late final TmdbClient tmdb = TmdbClient(
    dio: () => container.read(skyDioProvider),
    apiKey: () => TmdbConfig.apiKey,
    endpoints: container.read(tmdbEndpointsProvider),
    cacheTimes: _ages,
    log: logMetadata,
  );

  /// Each step that threw: its error's type and its stack.
  final Map<String, String> stepErrors = {};

  /// The warnings talker logged in each step, by the step.
  final Map<String, List<String>> warnings = {};

  /// Each step that filled talker's history, so that an entry it dropped
  /// could not be read.
  final List<String> logFindings = [];

  /// The entries of talker's history that held a key, `api_key` or a
  /// stand-in's address, over every step.
  int logLinesHoldingKey = 0;

  /// The key each rung of the key order carried.
  final List<String> keyOrder = [];

  _Call? listStored;
  _Call? listFresh;
  _Call? listRevalidated;
  _Call? discover;
  _Call? genres;
  _Call? details;
  _Call? season;
  _Call? find;
  final List<_Call> suggestions = [];
  _Call? offline;
  _Call? stale;
  List<_Call> burst = const [];
  _Call? search;
  _Call? aniListDetails;
  _Call? mapping;
  final List<_Call> fills = [];

  /// The list page's key in drift, and its row as it landed, and when.
  String? listKey;
  CachedResponse? listRowSeen;
  DateTime? listRowSeenAt;

  /// When the fresh call was made, just before it.
  DateTime? listFreshAt;

  /// Whether the 304 moved the row's stored time on.
  bool listRowRefreshed = false;

  /// The keys of the six stored calls, as each landed in drift within 5 s.
  final List<String> storedKeys = [];

  /// Whether each stored call's row landed within 5 s, by the call: discover,
  /// genres, details, season and find.
  final Map<String, bool> landed = {};

  /// The discover list's key in drift.
  String? discoverKey;

  /// The size of film 1's details as drift kept them: the answer's bytes.
  int? detailsBytes;

  int? rowsBeforeSuggestions;
  int? rowsAfterSuggestions;
  bool staleRowExpired = false;

  /// Every request AniList's stand-in received in the AniList step.
  List<StandInRequest> aniListSent = const [];

  double? rssBeforeMb;
  double? rssAfterMb;
  _Memo? tmdbMemo;
  _Memo? aniListMemo;

  /// drift's keys, read before the database closed.
  List<String>? driftKeys;

  /// The files under the support folder that hold a key or `api_key`.
  List<String>? filesHoldingKey;

  bool databaseHoldsRows = false;
  bool logFileHoldsLines = false;

  /// Every key the round put in play: the person's, Nuvio's, and the build's
  /// when there is one.
  List<String> get keys => [
    _planted,
    _nuvioKey,
    if (TmdbConfig.buildTimeApiKey.isNotEmpty) TmdbConfig.buildTimeApiKey,
  ];

  /// What no file may hold: a key, and `api_key`.
  List<String> get _fileNeedles => [...keys, 'api_key'];

  /// What no log line may hold: a key, `api_key`, and a stand-in's address,
  /// which no line logs (Review Focus 2).
  List<String> get _logNeedles => [..._fileNeedles, ..._standInOrigins];

  /// Runs the steps in order. Each starts with talker's history empty and
  /// reads it at its end; a step that throws is noted, and the next runs.
  Future<void> run() async {
    await _step('the key order', _keyOrder);
    await _step('TMDB', _tmdbStep);
    await _step('a 500 three times', _offlineStep);
    await _step('stale', _staleStep);
    await _step('AniList', _aniListStep);
    await _step('the memos', _memosStep);
    await _step('the scan', _scanStep);
  }

  Future<void> _step(String name, Future<void> Function() step) async {
    talker.cleanHistory();
    try {
      await step();
    } on Object catch (error, stack) {
      stepErrors[name] = '${error.runtimeType}\n$stack';
    }
    _readLog(name);
  }

  /// Reads talker's history at the end of [step]: the entries that hold a
  /// needle, counted, never quoted, and the warnings, which hold none.
  void _readLog(String step) {
    final history = talker.history;
    if (history.length >= kAppLogHistoryLimit) {
      logFindings.add("$step: talker's history is full");
    }
    final needles = _logNeedles;
    for (final data in history) {
      final texts = [
        data.message,
        data.exception?.toString(),
        data.error?.toString(),
        data.stackTrace?.toString(),
      ];
      if (texts.any((text) => text != null && needles.any(text.contains))) {
        logLinesHoldingKey++;
      }
    }
    warnings[step] = [
      for (final data in history)
        if (data.logLevel == talker_api.LogLevel.warning) data.message ?? '',
    ];
  }

  /// The key order: a search on the app's TMDB client, never stored, with
  /// each rung's key, and the person's key left in place after.
  Future<void> _keyOrder() async {
    TmdbConfig.setNuvioApiKey(_nuvioKey);
    TmdbConfig.setUserApiKey(_planted);
    keyOrder.add(await _keySent());
    TmdbConfig.setUserApiKey(null);
    keyOrder.add(await _keySent());
    TmdbConfig.setNuvioApiKey(null);
    const build = TmdbConfig.buildTimeApiKey;
    keyOrder.add(
      build.isEmpty || build == _madeUpBuildKey ? await _keySent() : 'withheld',
    );
    TmdbConfig.setUserApiKey(_planted);
  }

  /// Which of the round's keys a search on the app's TMDB client carried to
  /// the stand-in, compared as truth values: `person`, `nuvio` or `build`;
  /// `none` when it was `TmdbNoKey`, asked of nobody.
  Future<String> _keySent() async {
    final call = await _tmdbCall(
      () => container.read(tmdbClientProvider).search('Stand-in'),
    );
    if (call.sent.isEmpty) {
      return call.failure is TmdbNoKey ? 'none' : 'nothing sent';
    }
    if (call.sent.length > 1) return 'sent ${call.sent.length} times';
    final sent = call.sent.single.query['api_key'];
    const build = TmdbConfig.buildTimeApiKey;
    if (sent == _planted) return 'person';
    if (sent == _nuvioKey) return 'nuvio';
    if (build.isNotEmpty && sent == build) return 'build';
    return 'another key';
  }

  Future<void> _tmdbStep() async {
    // A list page, stored: answered 200, and its row awaited, since the cache
    // writes without waiting.
    final stored = listStored = await _tmdbCall(
      () => tmdb.list(TmdbList.nowPlayingMovies),
    );
    final key = listKey = _storedKeyOf(stored);
    final row = listRowSeen = await _rowOf(key);
    listRowSeenAt = DateTime.now();
    if (key != null && row != null) storedKeys.add(key);
    // The same again, fresh: drift answers, and nothing reaches the stand-in.
    listFreshAt = DateTime.now();
    listFresh = await _tmdbCall(() => tmdb.list(TmdbList.nowPlayingMovies));
    // Past its age, revalidated: asked with If-None-Match and answered 304,
    // which keeps the row another age, a write the cache doesn't wait for
    // either.
    if (row != null) await _past(row.expiresAt);
    listRevalidated = await _tmdbCall(
      () => tmdb.list(TmdbList.nowPlayingMovies),
    );
    if (row != null) {
      final refreshed = await _rowOf(key, after: row.storedAt);
      listRowRefreshed = refreshed?.storedAt.isAfter(row.storedAt) ?? false;
    }

    // A discover list, its key without discover's date bound, and the films'
    // genres, the two calls Ruling 3A-30 (3) adds. Each row is awaited.
    discover = await _tmdbCall(() => tmdb.list(TmdbList.popularMovies));
    discoverKey = _storedKeyOf(discover!);
    await _stored('discover', discover!);
    genres = await _tmdbCall(() => tmdb.genres(TmdbKind.movie));
    await _stored('genres', genres!);

    // Film 1's details, over 64 KiB with its 600 more logos, which sky_net's
    // JSON worker parses; a season; a /find. Each row is awaited.
    details = await _tmdbCall(() => tmdb.details(TmdbKind.movie, 1));
    detailsBytes = (await _stored('details', details!))?.body.length;
    season = await _tmdbCall(() => tmdb.season(1001, 1));
    await _stored('season', season!);
    find = await _tmdbCall(() => tmdb.find('tt900000002'));
    await _stored('find', find!);

    // Suggestions, never stored: they fill the memo while the stand-in is
    // up, and leave drift's rows as they were.
    rowsBeforeSuggestions = (await _driftKeys()).length;
    for (final query in _suggestionQueries) {
      suggestions.add(await _tmdbCall(() => tmdb.suggestions(query)));
    }
    rowsAfterSuggestions = (await _driftKeys()).length;
  }

  Future<void> _offlineStep() async {
    // A page drift doesn't hold, so neither a fresh nor a stale answer stands
    // in (N5): the send and sky_net's two retries each take a 500.
    tmdbStandIn.failNext(500, times: 3);
    offline = await _tmdbCall(
      () => tmdb.list(TmdbList.nowPlayingMovies, page: 2),
    );
  }

  Future<void> _staleStep() async {
    await tmdbStandIn.close();
    final key = listKey;
    final row = key == null ? null : await cache.read(key);
    if (row != null) await _past(row.expiresAt);
    staleRowExpired = row != null && DateTime.now().isAfter(row.expiresAt);
    stale = await _tmdbCall(() => tmdb.list(TmdbList.nowPlayingMovies));
  }

  Future<void> _aniListStep() async {
    final from = aniListStandIn.requests.length;
    // The app's client, read at each use.
    AniListClient app() => container.read(aniListClientProvider);
    burst = await Future.wait([
      _outcomeOf(() => app().section(AniListSection.trending)),
      _outcomeOf(() => app().section(AniListSection.airedRecently)),
      _outcomeOf(() => app().section(AniListSection.movies)),
    ]);
    aniListStandIn.failNext(429, headers: const {'retry-after': '2'});
    search = await _outcomeOf(() => app().search('Sutandoin 7'));
    aniListDetails = await _outcomeOf(() => app().details(2));
    mapping = await _outcomeOf(() => app().mapping(2));
    aniListSent = aniListStandIn.requests.sublist(from);
  }

  Future<void> _memosStep() async {
    // A second AniList client with no gaps, so as not to wait them out (N5):
    // 34 pages of 20 titles, past the 32 its answers keep, and 140 mappings,
    // past the 128.
    final filler = AniListClient(
      dio: () => container.read(skyDioProvider),
      endpoints: container.read(aniListEndpointsProvider),
      log: logMetadata,
      minGap: Duration.zero,
      aniZipGap: Duration.zero,
    );
    rssBeforeMb = _mb(await _rss());
    for (var page = 1; page <= 34; page++) {
      fills.add(
        await _outcomeOf(
          () => filler.section(AniListSection.trending, page: page),
        ),
      );
    }
    for (var id = 1; id <= 140; id++) {
      fills.add(await _outcomeOf(() => filler.mapping(id)));
    }
    rssAfterMb = _mb(await _rss());
    tmdbMemo = (entries: tmdb.cachedEntries, bytes: tmdb.cachedBytes);
    aniListMemo = (entries: filler.cachedEntries, bytes: filler.cachedBytes);
  }

  Future<void> _scanStep() async {
    driftKeys = await _driftKeys();
    await container.read(appDatabaseProvider).close();
    await flushAppLog();
    filesHoldingKey = {
      for (final needle in _fileNeedles) ...filesHolding(support, needle),
    }.toList()..sort();
    final key = listKey;
    databaseHoldsRows =
        key != null &&
        filesHolding(
          support,
          key,
        ).any((path) => p.basename(path).startsWith(kDatabaseFileName));
    logFileHoldsLines = filesHolding(
      support,
      _offlineLine,
    ).contains(p.join('diagnostics', 'app.log'));
  }

  /// The line's figures, from what the steps left (Ruling 3A-32).
  Map<String, Object?> figures() {
    final requests = tmdbStandIn.requests;
    final keys = driftKeys;
    final tmdbMemo = this.tmdbMemo;
    final aniListMemo = this.aniListMemo;
    final gaps = aniListGaps;
    // The stored calls the stand-in was up for, the list's three among them.
    final storedCalls = [
      listStored,
      listFresh,
      listRevalidated,
      discover,
      genres,
      details,
      season,
      find,
    ].nonNulls;
    return {
      // A 200 that wrote a row: drift holds its key.
      'stored': keys == null
          ? null
          : requests
                .where(
                  (s) =>
                      s.status == 200 &&
                      s.path != _searchPath &&
                      keys.contains(tmdbCacheKey(_addressOf(s))),
                )
                .length,
      // A stored call that sent nothing while the stand-in was up.
      'fresh': storedCalls
          .where((call) => call.failure == null && call.sent.isEmpty)
          .length,
      // A request with If-None-Match answered 304.
      'revalidated': requests
          .where(
            (s) => s.status == 304 && s.headers.containsKey('if-none-match'),
          )
          .length,
      // A call answered after the stand-in closed.
      'stale': switch (stale) {
        null => null,
        final call => call.failure == null ? 1 : 0,
      },
      'suggestion_rows': keys?.where((key) => key.contains(_searchPath)).length,
      'anilist_gaps_ms': gaps?.map((gap) => gap.inMilliseconds).toList(),
      'retry_after_wait_ms': retryAfterWait?.inMilliseconds,
      'memo_bytes': tmdbMemo == null || aniListMemo == null
          ? null
          : {
              'tmdb': tmdbMemo.bytes,
              'anilist': aniListMemo.bytes,
              'all': tmdbMemo.bytes + aniListMemo.bytes,
            },
      'rss_before_mb': rssBeforeMb,
      'rss_after_mb': rssAfterMb,
      'files_holding_key': filesHoldingKey?.length,
      'log_lines_holding_key': logLinesHoldingKey,
      'clearance_skipped': _clearanceSkipped(),
      'key_order': keyOrder.isEmpty ? null : List.of(keyOrder),
    };
  }

  /// AniList's requests in the AniList step, by the stand-in's clock: the
  /// 429 and its retry, which sky_net makes inside one turn.
  List<StandInRequest> get _posts => [
    for (final s in aniListSent)
      if (s.path == '/') s,
  ];

  int get _tooMany => _posts.indexWhere((s) => s.status == 429);

  /// The gaps between AniList's turns at the stand-in: between each request
  /// and the one before it, but for the 429's retry, which is sky_net's.
  List<Duration>? get aniListGaps {
    final posts = _posts;
    if (posts.length < 2) return null;
    return [
      for (var n = 1; n < posts.length; n++)
        if (n != _tooMany + 1 || _tooMany < 0)
          posts[n].at.difference(posts[n - 1].at),
    ];
  }

  /// From the 429 to its retry, by the stand-in's clock.
  Duration? get retryAfterWait {
    final posts = _posts;
    final tooMany = _tooMany;
    if (tooMany < 0 || tooMany + 1 >= posts.length) return null;
    return posts[tooMany + 1].at.difference(posts[tooMany].at);
  }

  /// `all` when every request the hook saw skipped the clearance.
  String _clearanceSkipped() {
    final extras = hook.extras;
    if (extras.isEmpty) return 'none seen';
    final skipped = extras
        .where(
          (extra) => skipClearanceExtra.entries.every(
            (entry) => extra[entry.key] == entry.value,
          ),
        )
        .length;
    return skipped == extras.length ? 'all' : '$skipped of ${extras.length}';
  }

  /// [call] made, with the requests TMDB's stand-in received while it ran.
  Future<_Call> _tmdbCall(Future<Object?> Function() call) async {
    final before = tmdbStandIn.requests.length;
    final (answer, failure) = await _settle(call);
    return _Call(tmdbStandIn.requests.sublist(before), answer, failure);
  }

  /// [call] made, its requests not told apart: AniList's run in a queue.
  Future<_Call> _outcomeOf(Future<Object?> Function() call) async {
    final (answer, failure) = await _settle(call);
    return _Call(const [], answer, failure);
  }

  /// The key drift keeps the answer of [call]'s one request under, when it was
  /// one request answered 200.
  String? _storedKeyOf(_Call call) {
    if (call.sent.length != 1 || call.sent.single.status != 200) return null;
    return tmdbCacheKey(_addressOf(call.sent.single));
  }

  /// [call]'s row in drift, awaited, its key kept and whether it landed noted
  /// under [name]; null when it did not land within 5 s.
  Future<CachedResponse?> _stored(String name, _Call call) async {
    final key = _storedKeyOf(call);
    final row = await _rowOf(key);
    landed[name] = key != null && row != null;
    if (key != null && row != null) storedKeys.add(key);
    return row;
  }

  /// The row drift keeps under [key], once there is one stored after [after]
  /// when it is given: read until then, for 5 s at most, then the last read.
  Future<CachedResponse?> _rowOf(String? key, {DateTime? after}) async {
    if (key == null) return null;
    final giveUp = DateTime.now().add(_rowWait);
    while (true) {
      final row = await cache.read(key);
      final landed =
          row != null && (after == null || row.storedAt.isAfter(after));
      if (landed || DateTime.now().isAfter(giveUp)) return row;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  /// drift's keys, as its table holds them.
  Future<List<String>> _driftKeys() async => [
    for (final row
        in await container
            .read(appDatabaseProvider)
            .customSelect('SELECT key FROM http_cache_entries')
            .get())
      row.read<String>('key'),
  ];

  /// The address TMDB's stand-in received for [request], on its origin, as
  /// the client asked it.
  Uri _addressOf(StandInRequest request) =>
      _tmdbApi.replace(path: request.path, queryParameters: request.query);
}

/// What [call] gave, or what it threw: never thrown on.
Future<(Object?, Object?)> _settle(Future<Object?> Function() call) async {
  try {
    return (await call(), null);
  } on Object catch (error) {
    return (null, error);
  }
}

/// Waits until a moment past [time]: 50 ms past, as drift keeps its times to
/// the millisecond.
Future<void> _past(DateTime time) async {
  final wait =
      time.difference(DateTime.now()) + const Duration(milliseconds: 50);
  if (wait > Duration.zero) await Future<void>.delayed(wait);
}

/// The process's resident memory: the median of 5 reads, 200 ms apart.
Future<int> _rss() async {
  final reads = <int>[];
  for (var read = 0; read < 5; read++) {
    if (read > 0) await Future<void>.delayed(const Duration(milliseconds: 200));
    reads.add(ProcessInfo.currentRss);
  }
  return (reads..sort())[2];
}

/// [bytes] in MiB, to one decimal place, as the device suites give memory.
double _mb(int bytes) => (bytes / (1 << 20) * 10).round() / 10;
