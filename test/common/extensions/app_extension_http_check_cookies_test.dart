// A Nuvio run's requests take a site's check cookies only (plan 2E-5, Ruling
// 2E-40): an ExtensionHttpRequest's checkCookiesOnly, which AppExtensionHttp
// hands the clearance interceptor as the `clearance.checkCookiesOnly` extra,
// keeps every other cookie of the site's clearance off the request, a
// person's sign-in among them, as v2's Nuvio runs kept them off on purpose
// (`nuvio_runtime.dart:64-88`). A request that doesn't ask takes them all, as
// today.
//
// The client is `createSkyDio` against sky_test's TestHttpServer, with v2's
// own ClearanceInterceptor over a real ClearanceStore and a solver whose
// browser is faked, as in app_extension_http_check_wait_test.dart. A
// connection factory sends a site's name to the server: the interceptor lets
// the loopback's own addresses pass untouched.
import 'dart:io';

import 'package:challenge_browser/challenge_browser.dart'
    show InPageRequest, InPageResponse;
import 'package:dio/dio.dart';
import 'package:dio/io.dart' show IOHttpClientAdapter;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionHttpRequest;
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
import 'package:skystream/core/network/clearance/site_keys.dart' show SiteKeys;

/// The Public Suffix List, which the clearance reads site names with.
final _keys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

/// The agent a solve earned its cookies under.
const _agent = 'ClearedAgent/1.0';

void main() {
  late TestHttpServer server;
  late ClearanceStore store;
  late Dio dio;
  late AppExtensionHttp http;

  setUp(() async {
    // v2's interceptor logs through the app's logger, which prints outside a
    // release build. No test here reads the log, so it is off while one runs.
    final logging = talker.settings.enabled;
    talker.settings.enabled = false;
    addTearDown(() => talker.settings.enabled = logging);
    server = await TestHttpServer.start();
    store = ClearanceStore();
    dio = createSkyDio(
      const SkyHttpConfig(),
      clearance: _ClearanceOf(store, _Solver(store: store, siteKeys: _keys)),
    );
    _sendTo(dio, server);
    http = AppExtensionHttp(() => dio);
    server
      ..route('/echo', (request) async {
        request.response
          ..headers.contentType = ContentType.text
          ..write('ok');
        await request.response.close();
      })
      // A site behind Cloudflare's check: refused until a request carries the
      // clearance a solve gives.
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
      });
  });

  tearDown(() async {
    dio.close(force: true);
    await server.close();
  });

  /// A request for [path] on the site, with the scraper's own [headers].
  ExtensionHttpRequest to(
    String path, {
    required bool checkCookiesOnly,
    Map<String, String> headers = const {},
  }) => ExtensionHttpRequest(
    method: 'GET',
    url: Uri.parse('http://site.test$path'),
    headers: headers,
    checkCookiesOnly: checkCookiesOnly,
  );

  /// The cookies the server got with each request for [path], in order: each
  /// request's names and values, sorted.
  List<List<String>> cookiesAt(String path) => [
    for (final sent in server.requests)
      if (sent.path == path)
        (sent.headers['cookie'] ?? '')
            .split(';')
            .map((pair) => pair.trim())
            .where((pair) => pair.isNotEmpty)
            .toList()
          ..sort(),
  ];

  test("with a site's clearance holding a check cookie and a sign-in, a "
      'request that asks for check cookies only carries the check cookie, '
      "beside its own; a request that doesn't carries both", () async {
    store.recordSolve(
      'site.test',
      cookies: const [
        StoredCookie(name: 'cf_clearance', value: 'held', domain: '.site.test'),
        StoredCookie(
          name: 'sessionid',
          value: 'signed-in',
          domain: '.site.test',
        ),
      ],
      agent: _agent,
      url: 'http://site.test/',
    );
    await http.send(to('/echo', checkCookiesOnly: true), scope: CallScope());
    await http.send(
      to('/echo', checkCookiesOnly: true, headers: const {'Cookie': 'own=1'}),
      scope: CallScope(),
    );
    await http.send(to('/echo', checkCookiesOnly: false), scope: CallScope());
    expect(cookiesAt('/echo'), [
      ['cf_clearance=held'],
      ['cf_clearance=held', 'own=1'],
      ['cf_clearance=held', 'sessionid=signed-in'],
    ]);
    // The agent the check cookie holds under goes either way.
    expect(
      {
        for (final sent in server.requests)
          if (sent.path == '/echo') sent.headers['user-agent'],
      },
      {_agent},
    );
  });

  test('a request whose check is solved during the run comes back with the '
      'check cookie only, and a later request that asks the same carries '
      "only it; one that doesn't carries the sign-in the solve left", () async {
    final answer = await http.send(
      to('/checked', checkCookiesOnly: true),
      scope: CallScope(),
    );
    expect(answer.statusCode, 200);
    await http.send(to('/echo', checkCookiesOnly: true), scope: CallScope());
    await http.send(to('/echo', checkCookiesOnly: false), scope: CallScope());
    expect(cookiesAt('/checked'), [
      <String>[],
      ['cf_clearance=solved'],
    ]);
    expect(cookiesAt('/echo'), [
      ['cf_clearance=solved'],
      ['cf_clearance=solved', 'sessionid=from-the-solve'],
    ]);
  });
}

/// Sends [dio]'s requests, whatever their host, to [server]: so a request
/// goes to a site's name, which the clearance interceptor looks at, where it
/// lets the loopback's own pass. A proxy the environment names is ignored.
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
/// would, and keeps every cookie of its page, as v2's solver keeps them
/// (`clearance_solver.dart:1041-1044`): the check's `cf_clearance`, and a
/// session the site set during the check.
final class _Solver extends ClearanceSolver {
  _Solver({required super.store, required super.siteKeys});

  @override
  Future<SolveOutcome> solve(
    Uri url, {
    Uri? filedAs,
    bool personWaiting = false,
    bool Function()? stillWaiting,
  }) async {
    final site = siteKeys.siteOf(url.host);
    store.recordSolve(
      site,
      cookies: [
        StoredCookie(name: 'cf_clearance', value: 'solved', domain: '.$site'),
        StoredCookie(
          name: 'sessionid',
          value: 'from-the-solve',
          domain: '.$site',
        ),
      ],
      agent: _agent,
      url: '$url',
    );
    return const SolveOutcome(SolveResult.cleared);
  }

  @override
  Future<InPageResponse?> sendFromPage(Uri url, InPageRequest request) async =>
      null;
}
