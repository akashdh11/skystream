// Plan 3A, Task 3A-9 (Ruling 3A-30 (2); M2, M10, M13; N5): D1 end to end, at
// the app's level. A planted key goes through the app's own clearance, drift
// and talker, and reaches no log line, no file under the test's support
// folder and no clearance store.
//
// The providers are the app's: TMDB's and AniList's clients, and
// skyDioProvider's client with the app's real clearance (v2's interceptor,
// store and solver, the store's file in a support folder of the test's own,
// as debrid's end-to-end case has it), the app's database in that folder, and
// talker. Only the network is scripted: skyDioProvider's adapter is a
// ScriptedAdapter that answers TMDB's, AniList's and ani.zip's real hosts,
// none of them loopback, which the clearance would judge. Extension HTTP is
// the app's too, AppExtensionHttp over skyDioProvider's client, read at each
// request, as the app's providers build it.
//
// The calls run once, before the cases, which each read what they left. Each
// failing TMDB call asks for a list page drift doesn't hold, so its request
// goes out and meets the answer scripted for it: a stored answer, fresh or
// stale, would stand in for the failure (N5). talker's history is checked
// after each call, before any line could drop out of it.
//
// They run under test(), with a binding for the memory-pressure bus the client
// providers read. flutter_test's mocked HttpClient is lifted, and a socket may
// open to the loopback alone: nothing here should open one at all.
//
// The key is made up (Ruling 3A-30), and no case prints it: each compares it
// as a truth value, or counts the texts that hold it.
import 'dart:convert' show utf8;
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show TmdbConfig;
import 'package:sky_data/sky_data.dart'
    show
        AniListClient,
        AniListOffline,
        AniListSection,
        TmdbClient,
        TmdbList,
        TmdbOffline,
        TmdbRateLimited,
        TmdbRefused,
        kDatabaseFileName;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionHttpRequest, ExtensionHttpResponse;
import 'package:sky_net/sky_net.dart' show DohResolver;
import 'package:sky_test/sky_test.dart'
    show ScriptedAdapter, ScriptedAnswer, filesHolding;
import 'package:skystream/common/data/data_providers.dart'
    show appDatabaseProvider, appSupportDirectoryProvider;
import 'package:skystream/common/extensions/app_extension_http.dart';
import 'package:skystream/common/metadata/metadata_providers.dart';
import 'package:skystream/common/net/net_providers.dart'
    show dohResolverProvider, httpCacheStoreProvider, skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/network/clearance/clearance.dart' show Clearance;
import 'package:skystream/core/network/clearance/clearance_interceptor.dart'
    show ClearanceExtra;
import 'package:skystream/core/network/clearance/clearance_solver.dart'
    show ClearanceSolver;
import 'package:skystream/core/network/clearance/clearance_store.dart'
    show ClearanceStore;
import 'package:skystream/core/network/clearance/site_keys.dart' show SiteKeys;
import 'package:talker/talker.dart' as talker_api show LogLevel;

import '../../support/loopback_only.dart';
import '../../support/test_logging.dart';

/// The planted key, the person's: a made-up value, never a real key (Ruling
/// 3A-30). Of characters a query leaves as they are, so its encoded form is
/// itself.
const _planted = 'planted-3a-key-0042';

/// What no line talker logged may hold (M13): the key, `api_key`, and each
/// request's path. AniList's request asks its host's root, so its host stands
/// for its path.
const _needles = [
  _planted,
  'api_key',
  '/3/movie/now_playing',
  '/3/find/tt1234567',
  '/mappings',
  'graphql.anilist.co',
];

/// The key drift keeps the answered list page under: its address without
/// `api_key`, its query sorted (`tmdbCacheKey`). drift's keys hold paths by
/// design (M13).
const _storedKey =
    'GET ${TmdbConfig.baseUrl}/movie/now_playing?language=en-US&page=1';

/// The Public Suffix List, which the clearance names sites by.
final _siteKeys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

/// Cloudflare's check, as a site behind it answers a request it challenges: a
/// 403 with `cf-mitigated: challenge` and its HTML page.
ScriptedAnswer _cloudflareCheck() => ScriptedAnswer.bytes(
  utf8.encode(
    '<html><title>Just a moment...</title>'
    '<script>window._cf_chl_opt={}</script></html>',
  ),
  status: 403,
  headers: {
    'content-type': ['text/html; charset=utf-8'],
    'server': ['cloudflare'],
    'cf-mitigated': ['challenge'],
  },
);

/// Page 1 of a TMDB list, TMDB's shape, with one made-up film.
ScriptedAnswer _listPage() => ScriptedAnswer.json({
  'page': 1,
  'results': [
    {
      'id': 1,
      'title': 'Made-up Film 1',
      'original_language': 'en',
      'poster_path': '/poster/m1.png',
      'backdrop_path': '/backdrop/m1.png',
      'vote_average': 7.5,
      'release_date': '2026-01-01',
    },
  ],
  'total_pages': 5,
  'total_results': 100,
});

/// TMDB's error answer of [status], with its JSON body.
ScriptedAnswer _tmdbError(
  int status, {
  Map<String, List<String>> headers = const {},
}) => ScriptedAnswer.json(
  {'success': false, 'status_code': status, 'status_message': 'made up'},
  status: status,
  headers: headers,
);

/// Nuvio's `/find` as a scraper sends it on [host], the planted key in its
/// address (MF§1.3).
Uri _find(String host) => Uri.https(host, '/3/find/tt1234567', {
  'api_key': _planted,
  'external_source': 'imdb_id',
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory support;
  late ClearanceStore store;
  late ScriptedAdapter scripted;
  var pagesOpened = 0;

  // What each step's call gave, or threw and where, by the step.
  final answers = <String, Object?>{};
  final failures = <String, (Object, StackTrace)>{};

  // talker's history, checked after each step: the steps checked, in order,
  // and the words of each check that failed, which quote no needle.
  final checked = <String>[];
  final logFindings = <String, String>{};

  // What the calls left: whether drift stored the answered page, and drift's
  // keys. The support folder's files are read, by sky_test's filesHolding,
  // once the clearance store has written and the database has closed.
  var stored = false;
  late List<String> driftKeys;

  setUpAll(() async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
    holdSocketsToLoopback();
    void forgetKeys() {
      TmdbConfig.setUserApiKey(null);
      TmdbConfig.setNuvioApiKey(null);
    }

    forgetKeys();
    addTearDown(forgetKeys);

    // The app's clearance, v2's interceptor, store and solver, with the
    // store's file where the app keeps it, under a support folder of the
    // test's own. Its solver opens no page: one asked is counted.
    support = Directory.systemTemp.createTempSync('metadata_secrets_');
    addTearDown(() => support.deleteSync(recursive: true));
    store = ClearanceStore(
      file: File(p.join(support.path, 'clearance', 'clearances.json')),
    );
    final solver = ClearanceSolver(
      store: store,
      siteKeys: _siteKeys,
      openPage: () async {
        pagesOpened++;
        throw StateError('no page opens in a test');
      },
    );
    addTearDown(solver.dispose);
    Clearance.instance.debugUse(
      store: store,
      siteKeys: _siteKeys,
      solver: solver,
    );

    // The app's providers: its database in the support folder, the HTTP
    // cache on it, and the clearance hook over the app's clearance, as they
    // are. DoH is off. Only the network is scripted.
    final container = ProviderContainer(
      overrides: [
        appSupportDirectoryProvider.overrideWithValue(support),
        dohResolverProvider.overrideWith((ref) {
          final resolver = DohResolver();
          ref.onDispose(resolver.close);
          return resolver;
        }),
      ],
    );
    addTearDown(container.dispose);
    scripted = ScriptedAdapter();
    container.read(skyDioProvider).httpClientAdapter = scripted;
    // Each client read at each use, as the providers' header asks: none kept.
    TmdbClient tmdb() => container.read(tmdbClientProvider);
    AniListClient aniList() => container.read(aniListClientProvider);
    final http = AppExtensionHttp(() => container.read(skyDioProvider));
    TmdbConfig.setUserApiKey(_planted);

    /// Queues [script], makes [call], keeps what it gave or threw, and checks
    /// talker's history at once.
    Future<void> step(
      String name,
      List<ScriptedAnswer> script,
      Future<Object?> Function() call,
    ) async {
      script.forEach(scripted.enqueue);
      try {
        answers[name] = await call();
      } catch (error, stackTrace) {
        failures[name] = (error, stackTrace);
      }
      try {
        expectLogHoldsNone(_needles);
      } on TestFailure catch (failure) {
        logFindings[name] = failure.message ?? '';
      }
      checked.add(name);
    }

    await step('a list page answered', [
      _listPage(),
    ], () => tmdb().list(TmdbList.nowPlayingMovies));
    // Four list pages drift doesn't hold, each failing (N5).
    await step('a list page met by the check', [
      _cloudflareCheck(),
    ], () => tmdb().list(TmdbList.nowPlayingMovies, page: 2));
    await step('a list page refused', [
      _tmdbError(401),
    ], () => tmdb().list(TmdbList.nowPlayingMovies, page: 3));
    // sky_net sends a 500 twice more.
    await step(
      'a list page answered 500 three times',
      List.filled(3, _tmdbError(500)),
      () => tmdb().list(TmdbList.nowPlayingMovies, page: 4),
    );
    // A wait past sky_net's 10 s gets no retry.
    await step('a list page answered 429 for 30 s', [
      _tmdbError(
        429,
        headers: {
          'retry-after': ['30'],
        },
      ),
    ], () => tmdb().list(TmdbList.nowPlayingMovies, page: 5));
    await step('an AniList section met by the check', [
      _cloudflareCheck(),
    ], () => aniList().section(AniListSection.trending));
    await step('an ani.zip mapping met by the check', [
      _cloudflareCheck(),
    ], () => aniList().mapping(1));
    // An extension's own TMDB requests, Nuvio's `/find` on either API host.
    for (final host in ['api.themoviedb.org', 'api.tmdb.org']) {
      await step(
        'extension HTTP on $host met by the check',
        [_cloudflareCheck()],
        () => http.send(
          ExtensionHttpRequest(
            method: 'GET',
            url: _find(host),
            headers: const {},
          ),
          scope: CallScope(),
        ),
      );
    }

    // drift's row for the answered page: the cache writes it without waiting,
    // so it is awaited, for 5 s at most, before the database closes.
    final cache = container.read(httpCacheStoreProvider)!;
    final database = container.read(appDatabaseProvider);
    final giveUp = DateTime.now().add(const Duration(seconds: 5));
    while (true) {
      stored = await cache.read(_storedKey) != null;
      if (stored || DateTime.now().isAfter(giveUp)) break;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    driftKeys = [
      for (final row
          in await database
              .customSelect('SELECT key FROM http_cache_entries')
              .get())
        row.read<String>('key'),
    ];
    await store.flush();
    await database.close();
  });

  test("every request went out with the clearance's opt-out", () {
    // The calls' requests as the network got them: the list page, the four
    // failing pages, the 500's two retries among them, AniList's and
    // ani.zip's, then the extension's two.
    expect(
      [
        for (final call in scripted.calls)
          '${call.method} ${call.uri.host}${call.uri.path}',
      ],
      [
        ...List.filled(7, 'GET api.themoviedb.org/3/movie/now_playing'),
        'POST graphql.anilist.co',
        'GET api.ani.zip/mappings',
        'GET api.themoviedb.org/3/find/tt1234567',
        'GET api.tmdb.org/3/find/tt1234567',
      ],
    );
    expect(
      [
        for (final call in scripted.calls.take(7))
          call.uri.queryParameters['page'],
      ],
      ['1', '2', '3', '4', '4', '4', '5'],
    );
    // The key was in play: every TMDB request carried it as its api_key.
    expect([
      for (final call in scripted.calls)
        if (call.uri.host != 'graphql.anilist.co' &&
            call.uri.host != 'api.ani.zip')
          call.uri.queryParameters['api_key'] == _planted,
    ], List.filled(9, true));
    expect([
      for (final call in scripted.calls) call.extra[ClearanceExtra.enabled],
    ], List.filled(11, false));
  });

  test('each check page is offline: TmdbOffline, AniListOffline', () {
    // With the clearance skipped, a check page reaches the client as its own
    // 403, and is no answer: offline, not a refused key (M2).
    expect(
      [
        for (final step in [
          'a list page met by the check',
          'an AniList section met by the check',
          'an ani.zip mapping met by the check',
        ])
          failures[step]?.$1.runtimeType,
      ],
      [TmdbOffline, AniListOffline, AniListOffline],
    );
    // An extension's own TMDB request gets the check page as its answer, the
    // 403 the site gave, which the clearance never took up.
    for (final host in ['api.themoviedb.org', 'api.tmdb.org']) {
      final answer = answers['extension HTTP on $host met by the check'];
      expect(answer, isA<ExtensionHttpResponse>(), reason: host);
      answer as ExtensionHttpResponse;
      expect(answer.statusCode, 403, reason: host);
      expect(answer.headers['cf-mitigated'], ['challenge'], reason: host);
    }
  });

  test('no check was filed and no page opened', () {
    // Counted, never printed: a filed check holds its whole address. A check
    // noted this run is one met since the epoch.
    expect(
      (
        store.all.length,
        Clearance.instance.checks
            .since(DateTime.fromMillisecondsSinceEpoch(0))
            .length,
        pagesOpened,
      ),
      (0, 0, 0),
      reason: 'checks filed, sites with a check noted, pages opened',
    );
  });

  test("no line talker logged holds the key, api_key or a request's path", () {
    // Each step's check, made before any of its lines could drop out of the
    // history, and the whole history, which holds every line still.
    expect(checked, hasLength(9));
    expect(logFindings, isEmpty);
    expectLogHoldsNone(_needles);
    // The log was in play: each failed call logged one line, by its kind
    // alone.
    expect(loggedMessages(talker_api.LogLevel.warning), [
      'tmdb: list failed (offline)',
      'tmdb: list failed (refused)',
      'tmdb: list failed (offline)',
      'tmdb: list failed (rateLimited)',
      'anilist: section failed (offline)',
      'ani.zip: mapping failed (offline)',
    ]);
  });

  test('no file under the folder holds the key or api_key', () {
    // drift kept the answered page, under a key that holds its path, by
    // design (M13), and nothing else: no failure, and no extension request.
    expect(stored, isTrue, reason: "drift stored the answered list page");
    expect(driftKeys.length, 1);
    expect(driftKeys.contains(_storedKey), isTrue);
    // The scan reads the database, the row's key among its bytes, and the
    // clearance store's file, which it wrote at its flush.
    for (final name in [
      kDatabaseFileName,
      p.join('clearance', 'clearances.json'),
    ]) {
      expect(
        File(p.join(support.path, name)).existsSync(),
        isTrue,
        reason: name,
      );
    }
    expect(
      filesHolding(support, _storedKey),
      isNotEmpty,
      reason: "the files hold drift's row",
    );
    expect(filesHolding(support, _planted), isEmpty);
    expect(filesHolding(support, 'api_key'), isEmpty);
  });

  test("each failure's text holds the key nowhere", () {
    // Each failure is the kind its answer makes, and nothing else failed.
    expect(
      {
        for (final MapEntry(key: step, value: (failure, _)) in failures.entries)
          step: failure.runtimeType,
      },
      {
        'a list page met by the check': TmdbOffline,
        'a list page refused': TmdbRefused,
        'a list page answered 500 three times': TmdbOffline,
        'a list page answered 429 for 30 s': TmdbRateLimited,
        'an AniList section met by the check': AniListOffline,
        'an ani.zip mapping met by the check': AniListOffline,
      },
    );
    expect(
      (failures['a list page answered 429 for 30 s']?.$1 as TmdbRateLimited?)
          ?.retryAfter,
      const Duration(seconds: 30),
    );
    // Neither its text nor its stack.
    for (final MapEntry(key: step, value: (failure, stackTrace))
        in failures.entries) {
      for (final text in ['$failure', '$stackTrace']) {
        expect(text.contains(_planted), isFalse, reason: step);
        expect(text.contains('api_key'), isFalse, reason: step);
      }
    }
  });
}
