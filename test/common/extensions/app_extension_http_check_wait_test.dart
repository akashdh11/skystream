// The check-wait signal (plan 2E, Ruling 2E-3): an ExtensionHttpRequest's
// onCheckWait, which AppExtensionHttp hands the clearance interceptor as the
// `clearance.onWait` extra, hears each wait on the solver or on a page of the
// site, so a Nuvio run's clock can stop meanwhile.
//
// Two more ways a Nuvio run's request meets the interceptor's page path run
// here too (plan 2E-5): a text body the port sends as bytes goes through a
// page as its text (Ruling 2E-44), and an address that is no web address
// never reaches the interceptor (Ruling 2E-45).
//
// And a request whose call runs into its time limit while its check is tried
// opens no check sheet, under the real scheduler and solver (plan 4A, Ruling
// 4A-R7).
//
// The client is `createSkyDio` against sky_test's TestHttpServer, as in
// app_extension_http_test.dart, with v2's own ClearanceInterceptor over a
// store of the test's and a solver whose browser is faked. A connection
// factory sends a site's name to the server: the interceptor lets the
// loopback's own addresses pass untouched.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:challenge_browser/challenge_browser.dart'
    show InPageRequest, InPageResponse;
import 'package:dio/dio.dart';
import 'package:dio/io.dart' show IOHttpClientAdapter;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId, ExtensionSystem;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallPriority,
        CallScope,
        ExtensionCall,
        ExtensionHttpException,
        ExtensionHttpRequest,
        ExtensionHttpResponse,
        ExtensionLane,
        ExtensionTimedOut,
        LaneLimits,
        LaneScheduler;
import 'package:sky_net/sky_net.dart'
    show ClearanceHook, SkyHttpConfig, createSkyDio;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/common/extensions/app_extension_http.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/network/clearance/clearance_interceptor.dart'
    show ClearanceInterceptor;
import 'package:skystream/core/network/clearance/clearance_solver.dart'
    show ClearanceSolver, SolveOutcome, SolveResult;
import 'package:skystream/core/network/clearance/clearance_store.dart'
    show ClearanceStore, StoredCookie;
import 'package:skystream/core/network/clearance/site_checks.dart'
    show CheckState;
import 'package:skystream/core/network/clearance/site_keys.dart' show SiteKeys;

import '../../core/network/clearance/fakes.dart'
    show FakePage, FakeSheets, PageFactory, Step, until;

/// The Public Suffix List, which the clearance reads site names with.
final _keys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

/// The agent a solve earned its cookies under.
const _agent = 'ClearedAgent/1.0';

void main() {
  late TestHttpServer server;
  late ClearanceStore store;
  late _Solver solver;
  late Dio checked;
  late AppExtensionHttp over;

  /// What the request's onCheckWait heard, in order.
  late List<bool> heard;

  setUp(() async {
    // v2's interceptor logs a site that lets only the browser through,
    // through the app's logger, which prints outside a release build. No test
    // here reads the log, so it is off while one runs.
    final logging = talker.settings.enabled;
    talker.settings.enabled = false;
    addTearDown(() => talker.settings.enabled = logging);
    server = await TestHttpServer.start();
    heard = [];
    store = ClearanceStore();
    solver = _Solver(
      store: store,
      siteKeys: _keys,
      heard: () => List.of(heard),
    );
    checked = createSkyDio(
      const SkyHttpConfig(),
      clearance: _ClearanceOf(store, solver),
    );
    _sendTo(checked, server);
    over = AppExtensionHttp(() => checked);
    // A site behind Cloudflare's check: refused until a request carries the
    // clearance.
    server
      ..route('/checked', (request) async {
        final cleared = (request.headers.value('cookie') ?? '').contains(
          'cf_clearance=solved',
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
      ..route('/plain', (request) async {
        request.response
          ..headers.contentType = ContentType.html
          ..write('no check here');
        await request.response.close();
      });
  });

  tearDown(() async {
    checked.close(force: true);
    await server.close();
  });

  /// A request for [path] on the site, whose onCheckWait notes what it hears.
  ExtensionHttpRequest to(String path, {bool retried = false}) =>
      ExtensionHttpRequest(
        method: 'GET',
        url: Uri.parse('http://site.test$path'),
        headers: const {},
        retried: retried,
        onCheckWait: ({required waiting}) => heard.add(waiting),
      );

  test('a request that meets no check hears nothing; one whose check the '
      'interceptor solves hears true before the solve and false after it, '
      "and gets the site's page", () async {
    await over.send(to('/plain'), scope: CallScope());
    expect(heard, isEmpty);
    final response = await over.send(to('/checked'), scope: CallScope());
    expect(response.statusCode, 200);
    expect(utf8.decode(response.head), 'the page');
    expect(heard, [true, false]);
    expect(solver.solves, [
      [true],
    ]);
  });

  // A run's clock stopped by a wait must start again however the wait ends:
  // ClearanceSolver.solve has no catch of its own.
  test('a solve that fails still ends the wait: false is told from a '
      'finally, and the request fails', () async {
    solver.failure = StateError('the browser went away');
    await expectLater(
      over.send(to('/checked'), scope: CallScope()),
      throwsA(
        isA<ExtensionHttpException>().having(
          (e) => e.message,
          'message',
          'DioException [unknown]: StateError',
        ),
      ),
    );
    expect(heard, [true, false]);
    expect(solver.solves, [
      [true],
    ]);
  });

  test('a site whose solve would not help yet is waited on all the same, '
      'and heard', () async {
    solver.markIneffective('site.test');
    final response = await over.send(to('/checked'), scope: CallScope());
    expect(response.statusCode, 403);
    expect(heard, [true, false]);
    expect(solver.solves, [
      [true],
    ]);
  });

  test('a check met again after a solve sends the request through a page of '
      'the site, heard as a wait', () async {
    final response = await over.send(
      to('/checked', retried: true),
      scope: CallScope(),
    );
    expect(utf8.decode(response.head), 'from the page');
    expect(heard, [true, false]);
    expect(solver.fromPages, [
      [true],
    ]);
    expect(solver.solves, isEmpty);
  });

  test('a site that lets only the browser through gets the request through '
      'its page before anything is sent, heard as a wait', () async {
    store
      ..recordSolve(
        'site.test',
        cookies: const [
          StoredCookie(
            name: 'cf_clearance',
            value: 'solved',
            domain: '.site.test',
          ),
        ],
        agent: _agent,
        url: 'http://site.test/',
      )
      ..markBrowserOnly('site.test');
    final response = await over.send(to('/checked'), scope: CallScope());
    expect(utf8.decode(response.head), 'from the page');
    expect(heard, [true, false]);
    expect(solver.fromPages, [
      [true],
    ]);
    expect(server.requests.where((sent) => sent.path == '/checked'), isEmpty);
  });

  test('an onCheckWait that throws changes nothing: the check is solved and '
      'the request answered', () async {
    var told = 0;
    final response = await over.send(
      ExtensionHttpRequest(
        method: 'GET',
        url: Uri.parse('http://site.test/checked'),
        headers: const {},
        onCheckWait: ({required waiting}) {
          told++;
          throw StateError('the run is gone');
        },
      ),
      scope: CallScope(),
    );
    expect(utf8.decode(response.head), 'the page');
    expect(told, 2);
    expect(solver.solves, hasLength(1));
  });

  // Plan 4A, Ruling 4A-R7: a check opens by itself only while the request that
  // met it still waits. The scheduler cancels a call's scope at its time limit,
  // and the port the request's token with it.
  test('a request whose call runs into its time limit while its check is '
      'tried opens no check sheet; one that still waits does', () async {
    final sheets = FakeSheets();
    final pages = PageFactory([
      for (var i = 0; i < 2; i++) FakePage(const [Step.check()]),
    ])..gate = Completer<void>();
    final unfaked = ClearanceSolver(
      store: store,
      siteKeys: _keys,
      openPage: pages.call,
      pollEvery: const Duration(milliseconds: 2),
      needsPersonAfter: const Duration(milliseconds: 20),
    )..presenter = sheets.present;
    addTearDown(unfaked.dispose);
    final client = createSkyDio(
      const SkyHttpConfig(),
      clearance: _ClearanceOf(store, unfaked),
    );
    addTearDown(() => client.close(force: true));
    _sendTo(client, server);
    final port = AppExtensionHttp(() => client);
    final scheduler = LaneScheduler(
      limits: const LaneLimits(js: 1, cloudstream: 1, http: 1),
    );
    addTearDown(scheduler.close);

    const limit = Duration(seconds: 12);
    // Runs the call out of its time, whatever the clock says.
    late void Function() runOut;
    Future<ExtensionHttpResponse> call() => runZoned(
      () => scheduler.run(
        ExtensionCall(
          extension: const ExtensionId(ExtensionSystem.stremio, 'a'),
          lane: ExtensionLane.http,
          priority: CallPriority.onScreen,
          timeout: limit,
          scope: CallScope(),
          run: (context) => port.send(
            ExtensionHttpRequest(
              method: 'GET',
              url: Uri.parse('http://site.test/checked'),
              headers: const {},
              personWaiting: true,
            ),
            scope: context.scope,
          ),
        ),
      ),
      zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, duration, callback) {
          if (duration == limit) runOut = callback;
          return parent.createTimer(zone, duration, callback);
        },
      ),
    );

    final timedOut = call();
    await until(() => pages.opened == 1);
    runOut();
    await expectLater(timedOut, throwsA(isA<ExtensionTimedOut>()));
    pages.gate!.complete();
    await until(
      () => unfaked.checks['site.test']?.state == CheckState.needsYou,
    );
    // First in, first out: a sheet that still came would be there before it.
    await unfaked.verify('last.test');
    expect(sheets.sites, ['last.test']);

    expect((await call()).statusCode, 403);
    expect(sheets.sites, ['last.test', 'site.test']);
  });

  /// [site] cleared, and marked as one that lets only the browser through:
  /// its requests go through a page of the site.
  void browserOnly(String site) => store
    ..recordSolve(
      site,
      cookies: [
        StoredCookie(name: 'cf_clearance', value: 'solved', domain: '.$site'),
      ],
      agent: _agent,
      url: 'http://$site/',
    )
    ..markBrowserOnly(site);

  // A Nuvio request sends its text body as bytes, so dio implies no type
  // (Ruling 2E-37). The page takes its text (Ruling 2E-44).
  test('a request that implies no type goes through the page of a site that '
      'lets only the browser through, with its text; a body that is no '
      'UTF-8 cannot go from a page, and goes on to the site', () async {
    browserOnly('site.test');
    final response = await over.send(
      ExtensionHttpRequest(
        method: 'POST',
        url: Uri.parse('http://site.test/plain'),
        headers: const {},
        body: 'q=é',
        checkCookiesOnly: true,
        impliedContentType: false,
      ),
      scope: CallScope(),
    );
    expect(utf8.decode(response.head), 'from the page');
    expect(solver.pageBodies, ['q=é']);
    expect(server.requests.where((sent) => sent.path == '/plain'), isEmpty);

    // The port sends text alone, so bytes that are no UTF-8 come from dio.
    final binary = await checked.post<String>(
      'http://site.test/plain',
      data: Uint8List.fromList([0x71, 0x3d, 0xff, 0xfe]),
      options: Options(responseType: ResponseType.plain),
    );
    expect(binary.data, 'no check here');
    expect(solver.pageBodies, ['q=é']);
    expect(
      server.requests.where((sent) => sent.path == '/plain'),
      hasLength(1),
    );
  });

  // A page can't send a request to another scheme: v2's solver reads the
  // address's origin first, and marks the site whose page fails as one to ask
  // nothing for a while (`clearance_solver.dart`, `sendFromPage`). The port
  // keeps every such address from the client (Ruling 2E-45).
  test('an address that is no web address fails at the port with a fixed '
      'label: the clearance is asked nothing, and no site is marked', () async {
    final unfaked = ClearanceSolver(store: store, siteKeys: _keys);
    addTearDown(unfaked.dispose);
    final client = createSkyDio(
      const SkyHttpConfig(),
      clearance: _ClearanceOf(store, unfaked),
    );
    addTearDown(() => client.close(force: true));
    _sendTo(client, server);
    final port = AppExtensionHttp(() => client);
    browserOnly('site.test');
    for (final url in [
      'ftp://site.test/x',
      'file://site.test/x',
      'http:///x',
    ]) {
      await expectLater(
        port.send(
          ExtensionHttpRequest(
            method: 'GET',
            url: Uri.parse(url),
            headers: const {},
            onCheckWait: ({required waiting}) => heard.add(waiting),
          ),
          scope: CallScope(),
        ),
        throwsA(
          isA<ExtensionHttpException>()
              .having(
                (e) => e.message,
                'message',
                'the address is no web address',
              )
              .having((e) => e.connectionFailed, 'connectionFailed', isFalse),
        ),
        reason: url,
      );
    }
    expect(heard, isEmpty);
    expect(unfaked.isIneffective('site.test'), isFalse);
    expect(unfaked.checks.since(DateTime(2000)), isEmpty);
    expect(store['site.test']!.browserOnly, isTrue);
    expect(server.requests, isEmpty);
  });
}

/// Sends [dio]'s requests, whatever their host, to [server]: so a request
/// goes to a site's name, which the clearance interceptor looks at, where it
/// lets the loopback's own pass. A proxy the environment names is ignored, as
/// app_extension_http_test.dart's `_goDirect` ignores it.
void _sendTo(Dio dio, TestHttpServer server) {
  final adapter = dio.httpClientAdapter as IOHttpClientAdapter;
  final create = adapter.createHttpClient!;
  adapter.createHttpClient = () => create()
    ..findProxy = ((_) => 'DIRECT')
    ..connectionFactory = (url, proxyHost, proxyPort) =>
        Socket.startConnect(InternetAddress.loopbackIPv4, server.base.port);
}

/// The clearance as the app's client meets it: v2's interceptor, over the
/// test's [store] and [solver].
final class _ClearanceOf implements ClearanceHook {
  _ClearanceOf(this.store, this.solver);

  final ClearanceStore store;
  final ClearanceSolver solver;

  @override
  Future<void> ready() async {}

  @override
  Interceptor? interceptorFor(Dio dio) => ClearanceInterceptor(
    dio: dio,
    store: store,
    solver: solver,
    siteKeys: _keys,
    checks: solver.checks,
  );
}

/// v2's solver, its browser faked: a solve clears the site as a browser
/// would, with a `cf_clearance` cookie under [_agent], unless [failure] is
/// set, when it throws that; a page of the site answers a request with
/// `from the page`. Each keeps what the request's onCheckWait had heard by
/// the time it was asked.
final class _Solver extends ClearanceSolver {
  _Solver({required super.store, required super.siteKeys, required this.heard});

  /// What the request's onCheckWait has heard so far.
  final List<bool> Function() heard;

  /// What a solve throws, when a test sets it.
  Object? failure;

  /// What had been heard at each solve.
  final solves = <List<bool>>[];

  /// What had been heard at each request sent from a page.
  final fromPages = <List<bool>>[];

  /// The body of each request sent from a page.
  final pageBodies = <String?>[];

  @override
  Future<SolveOutcome> solve(
    Uri url, {
    Uri? filedAs,
    bool personWaiting = false,
    bool Function()? stillWaiting,
  }) async {
    solves.add(heard());
    if (failure case final failure?) throw failure;
    final site = siteKeys.siteOf(url.host);
    store.recordSolve(
      site,
      cookies: [
        StoredCookie(name: 'cf_clearance', value: 'solved', domain: '.$site'),
      ],
      agent: _agent,
      url: '$url',
    );
    return const SolveOutcome(SolveResult.cleared);
  }

  @override
  Future<InPageResponse?> sendFromPage(Uri url, InPageRequest request) async {
    fromPages.add(heard());
    pageBodies.add(request.body);
    return InPageResponse(
      status: 200,
      url: url,
      headers: const {'content-type': 'text/html'},
      body: 'from the page',
    );
  }
}
