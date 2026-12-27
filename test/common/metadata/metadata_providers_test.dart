// Plan 3A, Task 3A-8 (Rulings 3A-8, 3A-25; M14, M15): TMDB's and AniList's
// clients as the app wires them. The providers are the app's own, over the two
// stand-ins on the loopback, a cache in memory, the root's recording clearance
// hook and DoH off, so each client reaches its stand-in through skyDioProvider's
// client, read at each request.
//
// The cases over the stand-ins run under test(), with a binding for the
// memory-pressure bus: a testWidgets zone would hold the stand-ins' sockets,
// sky_net's back-offs and AniList's queue. talker's history is emptied before
// and after each, and debugPrint is silenced. flutter_test's binding answers
// every HttpClient with a 400, so each case lifts that, and lets a socket open
// to the loopback alone: one to any other host is refused, and fails the case.
//
// Every key is made up (Ruling 3A-30): none is a real key.
import 'package:dio/dio.dart' show Dio, InterceptorsWrapper;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show LogLevel, MemoryPressureLevel, TmdbConfig;
import 'package:sky_data/sky_data.dart'
    show
        AniListEndpoints,
        AniListNotFound,
        AniListRefused,
        AniListSection,
        TmdbEndpoints,
        TmdbList,
        TmdbNoKey,
        TmdbRefused,
        skipClearanceExtra;
import 'package:sky_net/sky_net.dart' show DohResolver, MemoryHttpCacheStore;
import 'package:sky_test/sky_test.dart' show AniListStandIn, TmdbStandIn;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/metadata/metadata_providers.dart';
import 'package:skystream/common/net/net_providers.dart'
    show
        clearanceHookProvider,
        dohResolverProvider,
        httpCacheStoreProvider,
        skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/network/clearance/clearance_interceptor.dart'
    show ClearanceExtra;
import 'package:talker/talker.dart' as talker_api show LogLevel;

import '../../support/loopback_only.dart';
import '../../support/recording_clearance_hook.dart';
import '../../support/test_logging.dart';

/// The person's key, which the TMDB stand-in takes, and Nuvio's: made-up
/// values, never a real key.
const _personKey = 'person-key-3a8';
const _nuvioKey = 'nuvio-key-3a8';

/// The key the log's case plants and looks for (Ruling 3A-30): made up too.
const _planted = 'planted-3a-key-0042';

/// `TmdbConfig` with neither the person's key nor Nuvio's.
void _forgetKeys() {
  TmdbConfig.setUserApiKey(null);
  TmdbConfig.setNuvioApiKey(null);
}

/// The app's providers over [tmdb] and [aniList], with a cache in memory,
/// [hook] as the clearance and DoH off, disposed when the test ends.
ProviderContainer _app(
  TmdbStandIn tmdb,
  AniListStandIn aniList,
  RecordingClearanceHook hook,
) {
  final container = ProviderContainer(
    overrides: [
      tmdbEndpointsProvider.overrideWithValue(
        TmdbEndpoints(api: '${tmdb.api}', images: '${tmdb.images}'),
      ),
      aniListEndpointsProvider.overrideWithValue(
        AniListEndpoints(
          graphQl: '${aniList.graphQl}',
          aniZip: '${aniList.aniZip}',
        ),
      ),
      // skyDioProvider builds the client itself: with a cache in memory, a
      // clearance that only notes each request, and a resolver with DoH off,
      // which an address that is an IP never asks.
      httpCacheStoreProvider.overrideWithValue(MemoryHttpCacheStore()),
      clearanceHookProvider.overrideWithValue(hook),
      dohResolverProvider.overrideWith((ref) {
        final resolver = DohResolver();
        ref.onDispose(resolver.close);
        return resolver;
      }),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// The path of each request [dio] sends from now on, as it leaves for the
/// network: [dio]'s last interceptor sees a GET once, as the call that
/// coalescing shares, and no answer the cache gave.
List<String> _sentOn(Dio dio) {
  final paths = <String>[];
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        paths.add(options.uri.path);
        handler.next(options);
      },
    ),
  );
  return paths;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test("skipClearanceExtra is v2's ClearanceExtra.enabled, set to false", () {
    expect(skipClearanceExtra, {ClearanceExtra.enabled: false});
  });

  test("the endpoints are TMDB's and AniList's own until overridden", () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      container.read(tmdbEndpointsProvider),
      const TmdbEndpoints(
        api: 'https://api.themoviedb.org/3',
        images: 'https://image.tmdb.org/t/p',
      ),
    );
    expect(
      container.read(aniListEndpointsProvider),
      const AniListEndpoints(
        graphQl: 'https://graphql.anilist.co',
        aniZip: 'https://api.ani.zip',
      ),
    );
  });

  testLogging("logMetadata logs each line at talker's level of the same name", (
    tester,
  ) async {
    for (final level in LogLevel.values) {
      logMetadata(level, 'a line at ${level.name}');
    }
    expect(
      [for (final data in talker.history) (data.logLevel, data.message)],
      [
        (talker_api.LogLevel.debug, 'a line at debug'),
        (talker_api.LogLevel.info, 'a line at info'),
        (talker_api.LogLevel.warning, 'a line at warning'),
        (talker_api.LogLevel.error, 'a line at error'),
      ],
    );
  });

  group('the providers', () {
    late TmdbStandIn tmdb;
    late AniListStandIn aniList;
    late RecordingClearanceHook hook;
    late ProviderContainer container;

    setUp(() async {
      final printing = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      addTearDown(() => debugPrint = printing);
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);
      // flutter_test answers every HttpClient's request with a 400 once its
      // binding is up: the clients get real sockets, the loopback's alone.
      holdSocketsToLoopback();
      _forgetKeys();
      addTearDown(_forgetKeys);
      tmdb = await TmdbStandIn.start(key: _personKey);
      addTearDown(tmdb.close);
      aniList = await AniListStandIn.start();
      addTearDown(aniList.close);
      hook = RecordingClearanceHook();
      container = _app(tmdb, aniList, hook);
    });

    test(
      "the TMDB client reaches its stand-in through skyDioProvider's client, "
      'with the key TmdbConfig gives',
      () async {
        final client = container.read(tmdbClientProvider);
        TmdbConfig.setUserApiKey(_personKey);

        final page = await client.list(TmdbList.nowPlayingMovies);
        expect(page.items.first.title, 'Stand-in Film 1');
        expect(
          [for (final r in tmdb.requests) '${r.method} ${r.path} ${r.status}'],
          ['GET /3/movie/now_playing 200'],
        );
        expect(tmdb.requests.single.query['api_key'], _personKey);
        // It went on skyDioProvider's client: the clearance hook that client
        // was built with saw it, off the clearance.
        expect(hook.extras, [containsPair(ClearanceExtra.enabled, false)]);
        // And that client's cache, httpCacheStoreProvider's, answers the page
        // again, asking nobody.
        final again = await client.list(TmdbList.nowPlayingMovies);
        expect(again.items.first.title, 'Stand-in Film 1');
        expect(tmdb.requests, hasLength(1));
      },
    );

    test("the key order reaches the request: the person's, then Nuvio's, then "
        "the build's", () async {
      // Read before any key is set: the key is the call's, never the
      // provider's.
      final client = container.read(tmdbClientProvider);
      // A search is never stored, so each reaches the stand-in with the key
      // its own call read. Nuvio's is not the stand-in's, which refuses it.
      Future<String?> keySent() async {
        final asked = tmdb.requests.length;
        try {
          await client.search('Stand-in');
        } on TmdbRefused {
          // Answered 401: the key it carried is what counts here.
        }
        expect(tmdb.requests, hasLength(asked + 1));
        return tmdb.requests.last.query['api_key'];
      }

      TmdbConfig.setNuvioApiKey(_nuvioKey);
      TmdbConfig.setUserApiKey(_personKey);
      expect(await keySent(), _personKey);
      TmdbConfig.setUserApiKey(null);
      expect(await keySent(), _nuvioKey);
      TmdbConfig.setNuvioApiKey(null);
      // The build's key comes only from the TMDB_API_KEY define, which a test
      // run is never given (tool/check.sh): empty here, so the call is
      // TmdbNoKey, asked of nobody. It is compared as a truth value, so a run
      // given a real key fails here without printing it or sending it.
      expect(
        TmdbConfig.buildTimeApiKey.isEmpty,
        isTrue,
        reason: 'a test run is given no TMDB_API_KEY',
      );
      final asked = tmdb.requests.length;
      await expectLater(client.search('Stand-in'), throwsA(isA<TmdbNoKey>()));
      expect(tmdb.requests, hasLength(asked));
      // Nuvio's refused key is logged by its kind alone; no key logs nothing.
      expect(loggedMessages(talker_api.LogLevel.warning), [
        'tmdb: search failed (refused)',
      ]);
    });

    test(
      'skyDioProvider built again leaves the clients and their memos in place, '
      'and the next request goes on the new client',
      () async {
        TmdbConfig.setUserApiKey(_personKey);
        final tmdbClient = container.read(tmdbClientProvider);
        final aniListClient = container.read(aniListClientProvider);
        // One answer in each memo: a suggestion, a section and a mapping.
        final suggested = await tmdbClient.suggestions('Stand-in Film');
        final section = await aniListClient.section(AniListSection.trending);
        final mapping = await aniListClient.mapping(1);
        expect((tmdbClient.cachedEntries, aniListClient.cachedEntries), (1, 2));

        final before = container.read(skyDioProvider);
        final sentBefore = _sentOn(before);
        container.invalidate(skyDioProvider);
        final after = container.read(skyDioProvider);
        final sentAfter = _sentOn(after);
        expect(after, isNot(same(before)));

        expect(container.read(tmdbClientProvider), same(tmdbClient));
        expect(container.read(aniListClientProvider), same(aniListClient));
        expect((tmdbClient.cachedEntries, aniListClient.cachedEntries), (1, 2));
        // What the memos hold is answered from them, asking nobody.
        final asked = (tmdb.requests.length, aniList.requests.length);
        expect(await tmdbClient.suggestions('Stand-in Film'), suggested);
        expect(
          await aniListClient.section(AniListSection.trending),
          same(section),
        );
        expect(await aniListClient.mapping(1), same(mapping));
        expect((tmdb.requests.length, aniList.requests.length), asked);

        // The next request of each client goes on the new one, and none on
        // the old, which was closed.
        await tmdbClient.search('Stand-in');
        await aniListClient.mapping(2);
        expect(sentAfter, ['/3/search/multi', '/mappings']);
        expect(sentBefore, isEmpty);
      },
    );

    test("the AniList client reaches its stand-in, and ani.zip's", () async {
      final client = container.read(aniListClientProvider);

      final page = await client.section(AniListSection.trending);
      final mapping = await client.mapping(1);
      expect(page.items, isNotEmpty);
      expect(
        page.items.map((media) => media.titleRomaji),
        everyElement(startsWith('Sutandoin ')),
      );
      expect(
        (mapping.anilistId, mapping.tmdbId, mapping.imdbId),
        (1, 5001, 'tt920000001'),
      );
      expect(
        [for (final r in aniList.requests) '${r.method} ${r.path} ${r.status}'],
        ['POST / 200', 'GET /mappings 200'],
      );
      // Both went on skyDioProvider's client, off the clearance.
      expect(hook.extras, [
        containsPair(ClearanceExtra.enabled, false),
        containsPair(ClearanceExtra.enabled, false),
      ]);
    });

    test('a failure is logged through talker by its kind alone', () async {
      // A key TMDB refuses: the planted one, sent and refused.
      TmdbConfig.setUserApiKey(_planted);
      final tmdbClient = container.read(tmdbClientProvider);
      final aniListClient = container.read(aniListClientProvider);

      await expectLater(
        tmdbClient.list(TmdbList.nowPlayingMovies),
        throwsA(isA<TmdbRefused>()),
      );
      // A title past the stand-in's catalogue, and a mapping refused.
      await expectLater(
        aniListClient.details(100000),
        throwsA(isA<AniListNotFound>()),
      );
      aniList.failNext(403);
      await expectLater(
        aniListClient.mapping(1),
        throwsA(isA<AniListRefused>()),
      );

      expect(tmdb.requests.single.query['api_key'], _planted);
      expect(loggedMessages(talker_api.LogLevel.warning), [
        'tmdb: list failed (refused)',
        'anilist: details failed (notFound)',
        'ani.zip: mapping failed (refused)',
      ]);
      expectLogHoldsNone([
        _planted,
        'api_key',
        '/3/',
        '${tmdb.api.port}',
        '${aniList.graphQl.port}',
        '127.0.0.1',
      ]);
    });

    test(
      "critical memory pressure empties the clients' memos; background keeps "
      'them',
      () async {
        TmdbConfig.setUserApiKey(_personKey);
        final tmdbClient = container.read(tmdbClientProvider);
        final aniListClient = container.read(aniListClientProvider);
        await tmdbClient.suggestions('Stand-in Film');
        await aniListClient.section(AniListSection.trending);
        await aniListClient.mapping(1);
        final bus = container.read(memoryPressureBusProvider);

        bus.emit(MemoryPressureLevel.background);
        expect((tmdbClient.cachedEntries, aniListClient.cachedEntries), (1, 2));

        bus.emit(MemoryPressureLevel.critical);
        expect(
          (
            tmdbClient.cachedEntries,
            tmdbClient.cachedBytes,
            aniListClient.cachedEntries,
            aniListClient.cachedBytes,
          ),
          (0, 0, 0, 0),
        );
        // Emptied, the memo asks again.
        final asked = tmdb.requests.length;
        await tmdbClient.suggestions('Stand-in Film');
        expect(tmdb.requests, hasLength(asked + 1));
      },
    );

    test('a client provider built again takes its old client off the bus: only '
        'the new one is told', () async {
      TmdbConfig.setUserApiKey(_personKey);
      final bus = container.read(memoryPressureBusProvider);
      final oldTmdb = container.read(tmdbClientProvider);
      final oldAniList = container.read(aniListClientProvider);
      await oldTmdb.suggestions('Stand-in Film');
      await oldAniList.mapping(1);

      container
        ..invalidate(tmdbClientProvider)
        ..invalidate(aniListClientProvider);
      final newTmdb = container.read(tmdbClientProvider);
      final newAniList = container.read(aniListClientProvider);
      expect(newTmdb, isNot(same(oldTmdb)));
      expect(newAniList, isNot(same(oldAniList)));
      await newTmdb.suggestions('Stand-in Film');
      await newAniList.mapping(1);

      bus.emit(MemoryPressureLevel.critical);
      expect((newTmdb.cachedEntries, newAniList.cachedEntries), (0, 0));
      expect(
        (oldTmdb.cachedEntries, oldAniList.cachedEntries),
        (1, 1),
        reason: 'an old client is told nothing: it left the bus',
      );
    });

    test('a memory-pressure bus built again is heard by the clients: each '
        'registers on the new bus', () async {
      TmdbConfig.setUserApiKey(_personKey);
      container
        ..read(tmdbClientProvider)
        ..read(aniListClientProvider)
        // A bus built again drops every handler the old one had.
        ..invalidate(memoryPressureBusProvider);
      final bus = container.read(memoryPressureBusProvider);
      final tmdbClient = container.read(tmdbClientProvider);
      final aniListClient = container.read(aniListClientProvider);
      await tmdbClient.suggestions('Stand-in Film');
      await aniListClient.mapping(1);

      bus.emit(MemoryPressureLevel.critical);
      expect((tmdbClient.cachedEntries, aniListClient.cachedEntries), (0, 0));
    });
  });
}
