import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show AppDatabase, DriftHttpCacheStore;
import 'package:sky_net/sky_net.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/net/app_clearance_hook.dart';
import 'package:skystream/common/net/net_providers.dart';
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_checks.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';

import '../../core/network/clearance/fakes.dart';

/// The Public Suffix List, which the clearance code reads site names with.
final _keys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

// `.test` is reserved (RFC 6761): no real site is named in these tests.
const _site = 'example.test';
const _url = 'https://w1.example.test/search?q=a';

/// A request waits no longer than this for anything these tests start, so a
/// request that waits for itself fails the test instead of hanging it.
const _limit = Duration(seconds: 10);

/// The page Cloudflare answers a request that carries no clearance with.
const _checkPage =
    '<html><title>Just a moment...</title>'
    '<script>window._cf_chl_opt={}</script></html>';

/// The page Anubis answers a request that carries no clearance with. Its
/// status is 200: only the body gives it away as a check.
const _anubisPage =
    '<!doctype html><html><head><title>Making sure you&#39;re not a bot!'
    '</title><link rel="stylesheet" '
    'href="/.within.website/x/xess/xess.min.css">';

/// What a site that let the request through answers with.
const _realPage = 'results';

/// A request that opts in to the HTTP cache.
final _cached = Options(
  extra: {SkyNetExtra.cache: const HttpCachePolicy(ttl: Duration(hours: 1))},
);

/// A site's answer: [text] as an HTML page.
ScriptedAnswer _page(String text) => ScriptedAnswer.bytes(
  utf8.encode(text),
  headers: {
    'content-type': ['text/html; charset=utf-8'],
  },
);

/// Cloudflare's answer to a request that carries no clearance: a 403.
ScriptedAnswer _check() => ScriptedAnswer.bytes(
  utf8.encode(_checkPage),
  status: 403,
  headers: {
    'content-type': ['text/html; charset=utf-8'],
    'server': ['cloudflare'],
    'cf-mitigated': ['challenge'],
  },
);

/// Anubis' answer to a request that carries no clearance: a 200.
ScriptedAnswer _anubisCheck() => ScriptedAnswer.bytes(
  utf8.encode(_anubisPage),
  headers: {
    'content-type': ['text/html; charset=utf-8'],
    'server': ['nginx'],
  },
);

/// The check, then the site with a fresh clearance.
List<Step> _clears() => [
  const Step.check(),
  const Step.check(),
  const Step('Example', clearance: 'good'),
];

/// The error [request] ends in.
Future<DioException> _failureOf(Future<Response<dynamic>> request) async {
  try {
    await request.timeout(_limit);
  } on DioException catch (e) {
    return e;
  }
  fail('the request was expected to fail');
}

/// A clearance hook that is ready at once and has no interceptor, so that a
/// test of the providers stays off the real `Clearance`. It notes each client
/// it was asked about.
class _IdleHook implements ClearanceHook {
  final List<Dio> asked = [];

  @override
  Future<void> ready() async {}

  @override
  Interceptor? interceptorFor(Dio dio) {
    asked.add(dio);
    return null;
  }
}

/// An adapter that notes each time it is closed, and whether by force.
class _ClosingAdapter extends ScriptedAdapter {
  final List<bool> closed = [];

  @override
  void close({bool force = false}) {
    closed.add(force);
    super.close(force: force);
  }
}

/// A store that notes every write, to tell a page stored once from one that
/// was stored and replaced.
class _RecordingStore extends MemoryHttpCacheStore {
  final List<({String key, CachedResponse value})> writes = [];

  @override
  Future<void> write(String key, CachedResponse value) {
    writes.add((key: key, value: value));
    return super.write(key, value);
  }
}

/// A container for the test, with [overrides], disposed when the test ends.
ProviderContainer _container([List<Override> overrides = const []]) {
  final container = ProviderContainer(overrides: overrides);
  addTearDown(container.dispose);
  return container;
}

/// Sends [dio]'s requests straight to loopback whatever proxy the environment
/// names (dart:io has no loopback exemption), and leaves everything else the
/// client was set up with as it is.
void _goDirect(Dio dio) {
  final adapter = dio.httpClientAdapter as IOHttpClientAdapter;
  final create = adapter.createHttpClient!;
  adapter.createHttpClient = () => create()..findProxy = (_) => 'DIRECT';
}

/// A client for the lookups a test makes itself, straight to loopback.
Dio _directDio() => Dio()
  ..httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () => HttpClient()..findProxy = (_) => 'DIRECT',
  );

void main() {
  // No test here gives the containers preferences, so the DoH resolver that
  // skyDioProvider watches finds DoH off, and sends no lookup to a public
  // endpoint.

  group('httpCacheStoreProvider', () {
    test(
      'gives a DriftHttpCacheStore, and keeps it when nobody listens',
      () async {
        final db = AppDatabase.memory();
        addTearDown(db.close);
        final c = _container([appDatabaseProvider.overrideWithValue(db)]);

        expect(c.read(httpCacheStoreProvider), isA<DriftHttpCacheStore>());

        c.listen(httpCacheStoreProvider, (_, _) {}).close();
        await c.pump();
        expect(c.read(httpCacheStoreProvider.exists), isTrue);
      },
    );
  });

  // These cases are about the client, not about the cache: they take the store
  // away with a null override, so none of them reaches the app's database.
  group('skyDioProvider', () {
    test('skyDio is one keep-alive client with the full stack and no cache '
        'while there is no store', () async {
      final c = _container([
        clearanceHookProvider.overrideWithValue(_IdleHook()),
        httpCacheStoreProvider.overrideWithValue(null),
      ]);

      final dio = c.read(skyDioProvider);

      expect(identical(dio, c.read(skyDioProvider)), isTrue);
      expect(dio.interceptors.whereType<CoalescingInterceptor>(), hasLength(1));
      expect(dio.interceptors.whereType<ClearanceGate>(), hasLength(1));
      expect(dio.interceptors.whereType<RetryInterceptor>(), hasLength(1));
      expect(dio.interceptors.whereType<HttpCacheInterceptor>(), isEmpty);
      expect(dio.interceptors.whereType<HttpCacheWriteInterceptor>(), isEmpty);
      expect(dio.interceptors.whereType<StaleIfErrorInterceptor>(), isEmpty);
      expect(dio.transformer, isA<BackgroundJsonTransformer>());

      // Nobody listens, and the client is still the same one: it is not
      // rebuilt, with a cold connection pool, between two reads.
      c.listen(skyDioProvider, (_, _) {}).close();
      await c.pump();
      expect(c.read(skyDioProvider.exists), isTrue);
      expect(identical(c.read(skyDioProvider), dio), isTrue);
    });

    test('skyDio is built from the default config, not the v2 one', () {
      final c = _container([
        clearanceHookProvider.overrideWithValue(_IdleHook()),
        httpCacheStoreProvider.overrideWithValue(null),
      ]);

      final dio = c.read(skyDioProvider);

      expect(dio.options.connectTimeout, const Duration(seconds: 15));
      expect(
        dio.options.receiveTimeout,
        const Duration(seconds: 30),
        reason: 'the v2 client waits 15 seconds',
      );
      expect(dio.options.headers['User-Agent'], kDefaultBrowserUserAgent);
    });

    test('skyDio gives the clearance hook the client itself', () async {
      final hook = _IdleHook();
      final c = _container([
        clearanceHookProvider.overrideWithValue(hook),
        httpCacheStoreProvider.overrideWithValue(null),
      ]);
      final dio = c.read(skyDioProvider);
      dio.httpClientAdapter = ScriptedAdapter()
        ..enqueue(ScriptedAnswer.json({'ok': true}));

      await dio.get<dynamic>('http://hook.test/a');

      expect(hook.asked, isNotEmpty, reason: 'the gate asked for its hook');
      expect(
        hook.asked,
        everyElement(same(dio)),
        reason: 'what the hook sends again goes through the whole chain',
      );
    });

    test('skyDio takes its cache from httpCacheStoreProvider', () async {
      final c = _container([
        clearanceHookProvider.overrideWithValue(_IdleHook()),
        httpCacheStoreProvider.overrideWithValue(MemoryHttpCacheStore()),
      ]);
      final dio = c.read(skyDioProvider);
      final site = ScriptedAdapter()
        ..enqueue(ScriptedAnswer.json({'title': 'Heat'}));
      dio.httpClientAdapter = site;

      final first = await dio.get<dynamic>(
        'http://cache.test/movie',
        options: _cached,
      );
      final second = await dio.get<dynamic>(
        'http://cache.test/movie',
        options: _cached,
      );

      expect(first.extra[SkyNetExtra.cacheResult], 'stored');
      expect(second.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(second.data, {'title': 'Heat'});
      expect(
        site.calls,
        hasLength(1),
        reason: 'the second came from the store',
      );
    });

    test('a cache store that arrives later gives a new client, and the old '
        'one is closed', () {
      HttpCacheStore? available;
      final source = Provider<HttpCacheStore?>((ref) => available);
      final c = _container([
        clearanceHookProvider.overrideWithValue(_IdleHook()),
        httpCacheStoreProvider.overrideWith((ref) => ref.watch(source)),
      ]);
      final before = c.read(skyDioProvider);
      final closing = _ClosingAdapter();
      before.httpClientAdapter = closing;
      expect(before.interceptors.whereType<HttpCacheInterceptor>(), isEmpty);

      available = MemoryHttpCacheStore();
      c.invalidate(source);
      final after = c.read(skyDioProvider);

      expect(after, isNot(same(before)));
      expect(
        after.interceptors.whereType<HttpCacheInterceptor>(),
        hasLength(1),
      );
      expect(closing.closed, [true], reason: 'the old client was closed');
    });

    test('skyDio connects through the DoH resolver of the app', () async {
      final server = await TestHttpServer.start();
      addTearDown(server.close);
      server.route('/ok', (request) async {
        request.response.write('ok');
        await request.response.close();
      });
      final dns = await TestDohServer.start(
        zone: {'skystream.test': '127.0.0.1'},
      );
      addTearDown(dns.close);
      final resolver = DohResolver(transport: _directDio())
        ..apply(
          DohSettings(
            enabled: true,
            provider: DohProvider.custom,
            customUrl: '${dns.endpoint}',
          ),
        );
      addTearDown(resolver.close);
      final c = _container([
        clearanceHookProvider.overrideWithValue(_IdleHook()),
        dohResolverProvider.overrideWithValue(resolver),
        httpCacheStoreProvider.overrideWithValue(null),
      ]);
      final dio = c.read(skyDioProvider);
      _goDirect(dio);

      final res = await dio.get<dynamic>(
        'http://skystream.test:${server.base.port}/ok',
      );

      expect(res.data, 'ok');
      expect(
        dns.questions.single.name,
        'skystream.test',
        reason: 'the name was resolved by the app\'s resolver',
      );
      expect(dns.questions.single.type, 1);
    });

    test('disposing the container closes the client, ending its '
        'connections', () async {
      final c = ProviderContainer(
        overrides: [
          clearanceHookProvider.overrideWithValue(_IdleHook()),
          httpCacheStoreProvider.overrideWithValue(null),
        ],
      );
      final dio = c.read(skyDioProvider);
      final closing = _ClosingAdapter();
      dio.httpClientAdapter = closing;
      expect(closing.closed, isEmpty);

      c.dispose();

      expect(closing.closed, [true], reason: 'once, and by force');
      await expectLater(
        dio.get<dynamic>('http://closed.test/a'),
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.connectionError,
          ),
        ),
      );
    });
  });

  // The stack skyDioProvider builds once httpCacheStoreProvider gives a store
  // (plan 1I, task 1I-17), over the app's real clearance: v2's
  // ClearanceInterceptor, store and solver, on sites of `example.test`. The
  // sky_net tests run the cache against a stand-in for the gate; these run it
  // against the real one.
  group('the stack over the app clearance', () {
    late ClearanceStore store;
    late ScriptedAdapter scripted;
    late _RecordingStore cache;

    setUp(() {
      store = ClearanceStore();
      scripted = ScriptedAdapter();
      cache = _RecordingStore();
      // Every test sets Clearance up for itself, so none depends on the order
      // they run in or on what an earlier one left.
      final solver = ClearanceSolver(store: store, siteKeys: _keys);
      addTearDown(solver.dispose);
      Clearance.instance.debugUse(
        store: store,
        siteKeys: _keys,
        solver: solver,
      );
    });

    /// The client the app has once a cache is plugged in: the default config,
    /// the cache and the app's clearance, over [scripted] and without DoH.
    Dio client() {
      final dio = createSkyDio(
        const SkyHttpConfig(),
        cache: cache,
        clearance: const AppClearanceHook(),
      )..httpClientAdapter = scripted;
      addTearDown(() => dio.close(force: true));
      return dio;
    }

    /// Makes Clearance use a solver that opens [pages] to solve checks. A
    /// check that is on the page for [needsPersonAfter] wants a person, and the
    /// solve ends without a clearance. The default is far off: a check that is
    /// meant to clear must not run out of time on a busy machine.
    void solveWith(
      PageFactory pages, {
      Duration needsPersonAfter = const Duration(seconds: 30),
    }) {
      final solver = ClearanceSolver(
        store: store,
        siteKeys: _keys,
        openPage: pages.call,
        parallel: 3,
        pollEvery: const Duration(milliseconds: 2),
        needsPersonAfter: needsPersonAfter,
        idlePages: const Duration(milliseconds: 300),
      );
      addTearDown(solver.dispose);
      Clearance.instance.debugUse(
        store: store,
        siteKeys: _keys,
        solver: solver,
      );
    }

    /// The key the cache used for the request that went out first.
    String keyOfFirstCall() => httpCacheKey(scripted.calls.first);

    test('with the real clearance, a solved 200 check page stores only the '
        'real page', () async {
      solveWith(
        PageFactory([FakePage(_clears(), cookieDomain: '.example.test')]),
      );
      scripted
        ..enqueue(_anubisCheck())
        ..enqueue(_page(_realPage));
      final dio = client();

      final response = await dio
          .get<String>(_url, options: _cached)
          .timeout(_limit);

      expect(response.data, _realPage, reason: 'not the check page');
      expect(scripted.calls, hasLength(2), reason: 'the check, then the page');
      expect(scripted.calls.last.headers['Cookie'], contains('cf_clearance='));
      expect(Clearance.instance.checks[_site]?.state, CheckState.cleared);
      await pumpEventQueue();
      expect(cache.writes, hasLength(1), reason: 'stored once, not replaced');
      final stored = cache.writes.single;
      expect(stored.key, keyOfFirstCall());
      expect(utf8.decode(stored.value.body), _realPage);
      expect(stored.value.statusCode, 200);

      // And the real page is what a later request is answered with, without
      // a trip to the site.
      final again = await dio.get<String>(_url, options: _cached);
      expect(again.data, _realPage);
      expect(again.extra[SkyNetExtra.cacheResult], 'fresh');
      expect(scripted.calls, hasLength(2));
      expect(cache.writes, hasLength(1));
    });

    test('with the real clearance, a solved 403 check page stores only the '
        'real page', () async {
      // Cloudflare's check is a 403, which dio refuses: the gate settles it
      // from an error handler, not from a response handler.
      solveWith(
        PageFactory([FakePage(_clears(), cookieDomain: '.example.test')]),
      );
      scripted
        ..enqueue(_check())
        ..enqueue(_page(_realPage));
      final dio = client();

      final response = await dio
          .get<String>(_url, options: _cached)
          .timeout(_limit);

      expect(response.statusCode, 200);
      expect(response.data, _realPage, reason: 'not the check page');
      expect(scripted.calls, hasLength(2), reason: 'the check, then the page');
      expect(scripted.calls.last.headers['Cookie'], contains('cf_clearance='));
      expect(Clearance.instance.checks[_site]?.state, CheckState.cleared);
      await pumpEventQueue();
      expect(cache.writes, hasLength(1), reason: 'stored once, not replaced');
      expect(cache.writes.single.key, keyOfFirstCall());
      expect(utf8.decode(cache.writes.single.value.body), _realPage);
    });

    group('with the real clearance, an unsolved check page is never '
        'stored', () {
      /// The solver holds the site as one it cannot clear: no page opens.
      void holdSite() => Clearance.instance.solver.markIneffective(_site);

      test('a 403 check reaches a default caller as a bad response', () async {
        holdSite();
        scripted.enqueue(_check());

        final failure = await _failureOf(
          client().get<String>(_url, options: _cached),
        );

        // Ruling 17: coalescing is on, so the caller's own validateStatus
        // judges the 403 that the gate answered with.
        expect(failure.type, DioExceptionType.badResponse);
        expect(failure.response?.statusCode, 403);
        expect(failure.response?.data, _checkPage);
        expect(scripted.calls, hasLength(1), reason: 'sent once, not again');
        expect(
          Clearance.instance.checks[_site]?.state,
          CheckState.ineffective,
          reason: 'the clearance met the check',
        );
        await pumpEventQueue();
        expect(cache.writes, isEmpty);
        expect(await cache.read(keyOfFirstCall()), isNull);
      });

      test('a 200 check reaches the caller as a response', () async {
        holdSite();
        scripted.enqueue(_anubisCheck());

        final response = await client()
            .get<String>(_url, options: _cached)
            .timeout(_limit);

        expect(response.statusCode, 200);
        expect(response.data, _anubisPage);
        expect(scripted.calls, hasLength(1), reason: 'sent once, not again');
        expect(
          Clearance.instance.checks[_site]?.state,
          CheckState.ineffective,
          reason: 'the clearance met the check',
        );
        await pumpEventQueue();
        expect(cache.writes, isEmpty);
        expect(await cache.read(keyOfFirstCall()), isNull);
      });

      test('a 200 check that does not clear in time reaches the caller as a '
          'response', () async {
        // The solver opens a page and the check stays on it: after 100 ms the
        // check wants a person, and the solve ends without a clearance.
        final pages = PageFactory([
          FakePage(const [Step.check()], cookieDomain: '.example.test'),
        ]);
        solveWith(pages, needsPersonAfter: const Duration(milliseconds: 100));
        scripted.enqueue(_anubisCheck());

        final response = await client()
            .get<String>(_url, options: _cached)
            .timeout(_limit);

        expect(pages.opened, 1, reason: 'the solver tried');
        expect(Clearance.instance.checks[_site]?.state, CheckState.needsYou);
        expect(response.statusCode, 200);
        expect(response.data, _anubisPage);
        expect(scripted.calls, hasLength(1), reason: 'sent once, not again');
        await pumpEventQueue();
        expect(cache.writes, isEmpty);
        expect(await cache.read(keyOfFirstCall()), isNull);
      });
    });
  });
}
