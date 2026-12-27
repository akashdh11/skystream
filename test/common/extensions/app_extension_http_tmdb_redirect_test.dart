// The redirect residual (plan 3A's final fix wave; Ruling 3A-57): an
// extension's request to a server of its own, sent on from there to TMDB's
// API. The request carries no clearance opt-out, since its own host is no
// TMDB host, and the address it ends on holds the key. A check page met there
// must file nothing in the clearance store, whose file is plain text, and ask
// for no page of the solver's; a check met on any other site still is judged,
// filed and solved.
//
// The client is `createSkyDio` against sky_test's TestHttpServer, with v2's
// own ClearanceInterceptor over a ClearanceStore whose file is in a folder of
// the test's own, and a solver whose browser is faked and counted, as in
// app_extension_http_check_cookies_test.dart. A connection factory sends every
// host's name to the server, which answers it in plain HTTP. The key is made
// up, and no case prints it.
import 'dart:io';

import 'package:challenge_browser/challenge_browser.dart'
    show InPageRequest, InPageResponse;
import 'package:dio/dio.dart';
import 'package:dio/io.dart' show IOHttpClientAdapter;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionHttpRequest;
import 'package:sky_net/sky_net.dart'
    show ClearanceHook, SkyHttpConfig, createSkyDio;
import 'package:sky_test/sky_test.dart' show TestHttpServer, filesHolding;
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

/// TMDB's key in the address a request is sent on to: made up.
const _key = 'made-up-wave-key-a3';

/// The control's page, so its filing shows in the file, and a value in its query,
/// which is never filed.
const _page = 'made-up-control-page-a3';
const _control = 'made-up-control-value-a3';

/// Where each of the extension server's routes sends its request on: TMDB's
/// API by each of its hosts, a fully qualified name among them, and a site
/// behind a check that is no TMDB host.
const _sentOnTo = {
  'tmdb':
      'https://api.themoviedb.org/3/find/tt1234567'
      '?api_key=$_key&external_source=imdb_id',
  'tmdb-alt':
      'https://api.tmdb.org/3/find/tt1234567'
      '?api_key=$_key&external_source=imdb_id',
  'tmdb-dot':
      'https://api.themoviedb.org./3/find/tt1234567'
      '?api_key=$_key&external_source=imdb_id',
  'tmdb-dots':
      'https://API.TheMovieDB.org../3/find/tt1234567'
      '?api_key=$_key&external_source=imdb_id',
  'site': 'http://checked.test/$_page?token=$_control',
};

void main() {
  late TestHttpServer server;
  late Directory support;
  late File clearances;
  late ClearanceStore store;
  late _Solver solver;
  late Dio dio;
  late AppExtensionHttp http;

  setUp(() async {
    // v2's interceptor logs through the app's logger, which prints outside a
    // release build: off while a case runs, so no address reaches the console.
    final logging = talker.settings.enabled;
    talker.settings.enabled = false;
    addTearDown(() => talker.settings.enabled = logging);
    support = Directory.systemTemp.createTempSync('tmdb_redirect_support_');
    addTearDown(() => support.deleteSync(recursive: true));
    clearances = File(p.join(support.path, 'clearance', 'clearances.json'));
    store = ClearanceStore(file: clearances);
    solver = _Solver(store: store, siteKeys: _keys);
    addTearDown(solver.dispose);
    server = await TestHttpServer.start();
    addTearDown(server.close);
    dio = createSkyDio(
      const SkyHttpConfig(),
      clearance: _ClearanceOf(store, solver),
    );
    addTearDown(() => dio.close(force: true));
    _sendTo(dio, server);
    http = AppExtensionHttp(() => dio);
    for (final MapEntry(key: name, value: target) in _sentOnTo.entries) {
      server.route('/go/$name', (request) async {
        request.response
          ..statusCode = HttpStatus.found
          ..headers.set('location', target);
        await request.response.close();
      });
    }
    server
      // Cloudflare's check, met on TMDB's address.
      ..route('/3/find/tt1234567', (request) async {
        request.response
          ..statusCode = HttpStatus.forbidden
          ..headers.contentType = ContentType.html
          ..headers.set('cf-mitigated', 'challenge')
          ..write('<title>Just a moment...</title>');
        await request.response.close();
      })
      // A site behind Cloudflare's check: refused until a request carries the
      // clearance a solve gives.
      ..route('/$_page', (request) async {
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

  /// The extension's GET of its own server's route [name].
  Future<int> send(String name) async {
    final answer = await http.send(
      ExtensionHttpRequest(
        method: 'GET',
        url: Uri.parse('https://ext.test/go/$name'),
        headers: const {},
      ),
      scope: CallScope(),
    );
    return answer.statusCode;
  }

  /// The files under the support folder whose bytes hold [needle], once the
  /// store has written its file: their paths alone, never their text.
  Future<List<String>> filesWith(String needle) async {
    await store.flush();
    expect(clearances.existsSync(), isTrue, reason: 'the store wrote its file');
    return filesHolding(support, needle);
  }

  test("a request sent on to TMDB's API, by either host and with its name "
      'fully qualified, answered with a check page: nothing is filed, no '
      "page of the solver's is asked for, and the check page is the "
      "extension's answer", () async {
    const names = ['tmdb', 'tmdb-alt', 'tmdb-dot', 'tmdb-dots'];
    for (final name in names) {
      expect(await send(name), 403, reason: name);
    }
    expect(await filesWith(_key), isEmpty, reason: 'files holding the key');
    expect(
      await filesWith('api_key'),
      isEmpty,
      reason: 'files holding api_key',
    );
    expect(store.all.length, 0, reason: 'records in the store');
    for (final site in ['themoviedb.org', 'tmdb.org']) {
      expect(store[site] == null, isTrue, reason: 'a record for $site');
      expect(solver.checks[site] == null, isTrue, reason: 'a check at $site');
    }
    expect(solver.solves, 0, reason: 'solves asked for');
    expect(solver.pagesAsked, 0, reason: 'pages asked to send a request');
    // Each request went to the extension's server and on to TMDB's API, once:
    // nothing was sent again with a clearance.
    expect(server.requests.map((request) => request.path), [
      for (final name in names) ...['/go/$name', '/3/find/tt1234567'],
    ]);
  });

  test('a request sent on to a site behind a check that is no TMDB host is '
      'judged, filed and solved, as before', () async {
    expect(await send('site'), 200);
    expect(solver.solves, 1);
    expect(store['checked.test'] == null, isFalse, reason: 'the site filed');
    expect(solver.checks['checked.test'] == null, isFalse);
    // The file holds the page the check was met on, as it would TMDB's, without
    // its query.
    expect(await filesWith(_page), [p.join('clearance', 'clearances.json')]);
    expect(await filesWith(_control), isEmpty, reason: 'files with its query');
  });
}

/// Sends [dio]'s requests, whatever their host, to [server]: so a request
/// keeps its site's name, which the clearance interceptor looks at, where it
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

/// v2's solver, its browser faked and counted: a solve clears the site as a
/// browser would, with the check's `cf_clearance`, and a page asked to send a
/// request sends none.
final class _Solver extends ClearanceSolver {
  _Solver({required super.store, required super.siteKeys});

  /// How many solves were asked for.
  int solves = 0;

  /// How many requests a page was asked to send.
  int pagesAsked = 0;

  @override
  Future<SolveOutcome> solve(
    Uri url, {
    Uri? filedAs,
    bool personWaiting = false,
    bool Function()? stillWaiting,
  }) async {
    solves++;
    final site = siteKeys.siteOf(url.host);
    store.recordSolve(
      site,
      cookies: [
        StoredCookie(name: 'cf_clearance', value: 'solved', domain: '.$site'),
      ],
      agent: 'ClearedAgent/1.0',
      url: '$url',
    );
    return const SolveOutcome(SolveResult.cleared);
  }

  @override
  Future<InPageResponse?> sendFromPage(Uri url, InPageRequest request) async {
    pagesAsked++;
    return null;
  }
}
