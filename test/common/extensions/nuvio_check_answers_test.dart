// What the app answers a Nuvio run's bot checks (plan 2E-7, facts-v2 §7.4):
// v2's `test/core/nuvio/nuvio_check_answers_test.dart`, mapped onto the new
// path. v2's `NuvioRuntime.answerCheck` and `runGrants` answered a worker's
// asks from the broker; now a scraper's `Cloudflare.solve` is
// `AppClearanceAccess.solveSite`, and a request's challenge is the app
// client's own interceptor's, so each case runs a real scraper through the
// whole stack: `createSkyDio` with v2's `ClearanceInterceptor`, as the app's
// hook gives it (`Clearance.instance.interceptorFor`), over the
// real `ClearanceStore` and `ClearanceSolver` with scripted pages
// (test/core/network/clearance/fakes.dart, as v2's test used them),
// `AppExtensionHttp`, a real `JsPool` on the host QuickJS library, and
// `NuvioRuntime`. Sites are names (`site.test`) that a connection factory
// sends to sky_test's loopback server, since the interceptor passes the
// loopback's own addresses untouched.
//
// QuickJS is the library tool/check.sh points LIBQUICKJSC_TEST_PATH at.
// `Clearance.instance` is the process's: the group that needs it before it is
// set up runs first, and each later test sets it up afresh.
@Timeout(Duration(seconds: 120))
library;

import 'dart:io';

import 'package:dio/dio.dart' show Dio, Interceptor;
import 'package:dio/io.dart' show IOHttpClientAdapter;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        ExtensionDataStore,
        ExtensionFailureStore,
        NuvioSettingsStore;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_net/sky_net.dart'
    show ClearanceHook, SkyHttpConfig, createSkyDio;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/app_extension_http.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';

import '../../core/network/clearance/fakes.dart';
import '../../support/memory_secure_store.dart';

final _keys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

const _repo = 'http://repo.test/manifest.json';

/// The cookie a site's check is solved with, and the sign-in the solve left.
const _session = StoredCookie(
  name: 'sessionid',
  value: 'signed-in',
  domain: '.site.test',
);

/// The real stack of a Nuvio run, over a site behind a check.
final class _Stack {
  _Stack(this.server, this.dio, this.pool, this.runtime, this._close);

  final TestHttpServer server;
  final Dio dio;
  final JsPool pool;
  final NuvioRuntime runtime;
  final Future<void> Function() _close;

  int _scrapers = 0;

  /// Runs [code] as a scraper, through a fan-out, and gives the name of the
  /// stream it answers, and the scraper's id.
  Future<(String, ExtensionId)> run(String code) async {
    final id = 'check${_scrapers++}';
    server.route('/$id.js', (request) async {
      request.response
        ..headers.contentType = ContentType.text
        ..write(code);
      await request.response.close();
    });
    runtime.setRepositories([
      NuvioRepository(
        manifestUrl: _repo,
        manifest: NuvioManifest.parse({
          'name': 'Check',
          'version': '1.0.0',
          'scrapers': [
            {
              'id': id,
              'name': 'Check',
              'version': '1.0.0',
              'filename': '$id.js',
            },
          ],
        }, repositoryUrl: _repo),
      ),
    ]);
    // Background: nobody waits, so a check is solved in a hidden page.
    final snapshots = await runtime
        .streams(
          const NuvioStreamRequest(tmdbId: '1', mediaType: 'movie'),
          scope: CallScope(),
          priority: CallPriority.background,
        )
        .toList();
    final last = snapshots.last;
    expect(
      last.streams,
      hasLength(1),
      reason:
          'statuses: ${[for (final s in last.statuses) '${s.outcome}'
                ' ${s.failure}']}',
    );
    return (last.streams.single.name!, last.streams.single.scraper!);
  }
}

/// A stack over a fresh client, with [hook] as its clearance (none: none).
Future<_Stack> _stack({ClearanceHook? hook}) async {
  final server = await TestHttpServer.start();
  final dio = createSkyDio(const SkyHttpConfig(), clearance: hook);
  final adapter = dio.httpClientAdapter as IOHttpClientAdapter;
  final create = adapter.createHttpClient!;
  adapter.createHttpClient = () => create()
    ..findProxy = ((_) => 'DIRECT')
    ..connectionFactory = (url, proxyHost, proxyPort) =>
        Socket.startConnect(InternetAddress.loopbackIPv4, server.base.port);
  final http = AppExtensionHttp(() => dio);
  final db = AppDatabase.memory();
  final scheduler = LaneScheduler(
    limits: const LaneLimits(js: 2, cloudstream: 1, http: 4),
  );
  final pool = JsPool(
    scheduler: scheduler,
    limits: const RuntimeLimits(
      jsConcurrency: 2,
      cs3Concurrency: 1,
      jsHeapStartMb: 64,
      jsHeapSafeMaxMb: 256,
      botCheckPages: 1,
      imageMemoryCacheMb: 32,
    ),
    bridge: MainBridge(
      http: http,
      clearance: const AppClearanceAccess(),
      data: ExtensionDataStore(db),
    ),
    failures: ExtensionFailureStore(db),
    reportError: (worker, error, stack) {},
  );
  final folder = Directory.systemTemp.createTempSync('nuvio_check');
  final runtime = NuvioRuntime(
    pool: pool,
    scheduler: scheduler,
    http: http,
    vault: NuvioSettingsVault(
      secrets: MemorySecureStore(),
      rows: NuvioSettingsStore(db),
    ),
    code: NuvioCodeStore(
      Directory('${folder.path}/nuvio_plugins'),
      http: http,
      scheduler: scheduler,
    ),
    tmdbKey: () => '',
    platform: 'android',
    ramClass: RamClass.high,
  );
  final stack = _Stack(server, dio, pool, runtime, () async {
    await runtime.close();
    await pool.close();
    await scheduler.close();
    await server.close();
    dio.close(force: true);
    await db.close();
    if (folder.existsSync()) folder.deleteSync(recursive: true);
  });
  addTearDown(stack._close);
  // The manifest's code lives on `repo.test`, which the factory sends to the
  // server too: a scraper's file is served at its path.
  server
    // A site behind Cloudflare's check: refused until a request carries the
    // clearance a solve gives.
    ..route('/movie', (request) async {
      final cleared = (request.headers.value('cookie') ?? '').contains(
        'cf_clearance=fresh',
      );
      request.response
        ..statusCode = cleared ? 200 : 403
        ..headers.contentType = ContentType.html;
      if (!cleared) request.response.headers.set('cf-mitigated', 'challenge');
      request.response.write(
        cleared ? 'the page' : '<title>Just a moment...</title>',
      );
      await request.response.close();
    })
    // A site that refuses without a check page: a request's refusal that
    // lets a scraper ask for `Cloudflare.solve`.
    ..route('/refused', (request) async {
      request.response.statusCode = 403;
      await request.response.close();
    })
    // What a request carried.
    ..route('/echo', (request) async {
      request.response
        ..headers.contentType = ContentType.text
        ..write(
          '${request.headers.value('cookie') ?? ''}'
          '|${request.headers.value('user-agent') ?? ''}',
        );
      await request.response.close();
    });
  return stack;
}

/// The clearance as the app's client meets it: `AppClearanceHook`'s
/// interceptor, `Clearance.instance.interceptorFor`, over the store and
/// solver a test sets up there. Its `ready` does nothing: the app's runs
/// `Clearance.init`, which loads the saved clearances, and the test's
/// `Clearance.instance.debugUse` stands in for that.
final class _ClearanceOf implements ClearanceHook {
  const _ClearanceOf();

  @override
  Future<void> ready() async {}

  @override
  Interceptor? interceptorFor(Dio dio) =>
      Clearance.instance.interceptorFor(dio);
}

/// A scraper that fetches [path] of the site and answers `status:body`.
String _fetching(String path) =>
    '''
function getStreams() {
  return fetch('http://site.test$path').then(function (r) {
    return r.text().then(function (text) {
      return [{ url: 'https://x/', name: r.status + ':' + text }];
    });
  });
}
module.exports = { getStreams: getStreams };
''';

/// A scraper that is refused, then asks `Cloudflare.solve` for its site's
/// headers, and answers what it got or `rejected`.
const _solving = '''
function getStreams() {
  return fetch('http://site.test/refused').then(function () {
    return Cloudflare.solve('http://site.test/');
  }).then(function (headers) {
    return [{ url: 'https://x/', name: headers.Cookie + '|' + headers['User-Agent'] }];
  }, function (error) {
    return [{ url: 'https://x/', name: 'rejected' }];
  });
}
module.exports = { getStreams: getStreams };
''';

void main() {
  setUp(() {
    // v2's interceptor logs through the app's logger, which prints outside a
    // release build. No test here reads the log, so it is off while one runs.
    final logging = talker.settings.enabled;
    talker.settings.enabled = false;
    addTearDown(() => talker.settings.enabled = logging);
  });

  // v2: "without the app's clearances nothing is answered" (`answerCheck`
  // with no broker answered `{}`).
  group('before the clearance is ready', () {
    test('no clearance gives no grant: Cloudflare.solve is refused and the '
        'site is not solved', () async {
      expect(Clearance.instance.isReady, isFalse);
      final stack = await _stack();
      expect((await stack.run(_solving)).$1, 'rejected');
      expect(
        await const AppClearanceAccess().solveSite(
          Uri.parse('http://site.test/'),
          personWaiting: false,
          checkSource: 'nuvio:a',
        ),
        isNull,
      );
    });
  });

  group('once it is ready', () {
    late ClearanceStore store;

    /// Sets the process's clearance up over [pages] and gives the hook the
    /// client meets it by.
    ClearanceHook clearance(List<FakePage> pages) {
      final solver = ClearanceSolver(
        store: store,
        siteKeys: _keys,
        openPage: PageFactory(pages).call,
        needsPersonAfter: const Duration(milliseconds: 100),
        giveUpAfter: const Duration(milliseconds: 150),
        pollEvery: const Duration(milliseconds: 2),
        callLimit: const Duration(milliseconds: 200),
      );
      Clearance.instance.debugUse(
        store: store,
        siteKeys: _keys,
        solver: solver,
      );
      addTearDown(solver.dispose);
      return const _ClearanceOf();
    }

    setUp(() => store = ClearanceStore());

    FakePage solvedAs(
      String value, {
      List<StoredCookie> alsoHolds = const [],
    }) => FakePage(
      [const Step.check(), Step('Site', clearance: value)],
      cookieDomain: '.site.test',
      alsoHolds: alsoHolds,
    );

    // v2: "a challenged request is solved under its scraper and answered with
    // the grant". The grant is the retry carrying the clearance.
    test('a challenged request is solved under its scraper\'s label, and '
        'goes again with the clearance', () async {
      final stack = await _stack(hook: clearance([solvedAs('fresh')]));
      final (answer, scraper) = await stack.run(_fetching('/movie'));
      expect(answer, '200:the page');
      expect(Clearance.instance.checks['site.test']!.sources, {scraper.label});
      expect(
        stack.server.requests.where((r) => r.path == '/movie'),
        hasLength(2),
        reason: 'refused once, then sent again with the clearance',
      );
    });

    // v2: "Cloudflare.solve is answered with the site's clearance, or
    // nothing".
    test(
      'solve with a grant gives the site\'s check cookies and its agent',
      () async {
        store.recordSolve(
          'site.test',
          cookies: const [
            StoredCookie(
              name: 'cf_clearance',
              value: 'ok',
              domain: '.site.test',
            ),
          ],
          agent: 'Browser/1.0',
          url: 'http://site.test/',
        );
        final stack = await _stack(hook: clearance([solvedAs('unused')]));
        final (answer, _) = await stack.run(_solving);
        expect(answer, 'cf_clearance=ok|Browser/1.0');
      },
    );

    test('solve without a grant is refused', () async {
      final stack = await _stack(
        hook: clearance([
          FakePage(const [Step.check()]),
        ]),
      );
      final (answer, scraper) = await stack.run(_solving);
      expect(answer, 'rejected');
      // The check was noted, and filed under the scraper, before it failed.
      expect(Clearance.instance.checks['site.test']!.sources, {scraper.label});
    });

    group('a scraper gets a clearance\'s check cookies, never the site\'s '
        'others', () {
      // v2: "from Cloudflare.solve".
      test('from Cloudflare.solve', () async {
        store.recordSolve(
          'site.test',
          cookies: const [
            StoredCookie(
              name: 'cf_clearance',
              value: 'ok',
              domain: '.site.test',
            ),
            StoredCookie(name: '__cf_bm', value: 'bm', domain: '.site.test'),
            StoredCookie(name: '__ddg1_', value: 'ddg', domain: '.site.test'),
            _session,
          ],
          agent: 'Browser/1.0',
          url: 'http://site.test/',
        );
        final stack = await _stack(hook: clearance([solvedAs('unused')]));
        final (answer, _) = await stack.run(_solving);
        final [cookie, agent] = answer.split('|');
        expect(cookie.split('; ').toSet(), {
          'cf_clearance=ok',
          '__cf_bm=bm',
          '__ddg1_=ddg',
        });
        expect(agent, 'Browser/1.0');
      });

      // v2: "from a challenged request's solve".
      test('from a challenged request\'s solve', () async {
        final stack = await _stack(
          hook: clearance([
            solvedAs('fresh', alsoHolds: const [_session]),
          ]),
        );
        final (answer, _) = await stack.run('''
function getStreams() {
  return fetch('http://site.test/movie').then(function () {
    return fetch('http://site.test/echo');
  }).then(function (r) { return r.text(); }).then(function (text) {
    return [{ url: 'https://x/', name: text }];
  });
}
module.exports = { getStreams: getStreams };
''');
        expect(answer.split('|').first, 'cf_clearance=fresh');
        expect(
          answer,
          isNot(contains('sessionid')),
          reason: 'the solve left a sign-in, which no scraper carries',
        );
      });

      // v2: "in the clearances a run starts with" (`runGrants`).
      test('in the clearances a run starts with', () async {
        store.recordSolve(
          'site.test',
          cookies: const [
            StoredCookie(
              name: 'cf_clearance',
              value: 'ok',
              domain: '.site.test',
            ),
            _session,
          ],
          agent: 'Browser/1.0',
          url: 'http://site.test/',
        );
        final stack = await _stack(hook: clearance([solvedAs('unused')]));
        final (answer, _) = await stack.run(_fetching('/echo'));
        expect(answer, '200:cf_clearance=ok|Browser/1.0');
      });
    });
  });
}
