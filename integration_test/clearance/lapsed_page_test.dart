/// A site that answers only its own pages, whose clearance runs out before its
/// time, with real web pages and a site of the test's own.
///
/// Such a site's requests go from inside a hidden page on its address. When the
/// site forgets the clearance (its cookie dropped there, another IP address),
/// that page meets the check. The request then goes the way of a normal check,
/// and the person gets their Verify; the site isn't left alone for ten minutes.
///
/// **The site** is an HTTP server in this test, at the device's own address, on
/// a Mac at `stand-in.localhost` (`stand_in_site_test.dart` says why). It lets
/// through what comes from a browser that has its cookie. The check page asks
/// it twice a second whether it may pass, and the test says when.
///
/// The clearances are kept in memory, on a clock that the test moves on: nothing
/// of the app's own is read or written.
///
/// ```
/// flutter test integration_test/clearance/lapsed_page_test.dart \
///   -d DEVICE --flavor preview --dart-define=SKYSTREAM_CHANNEL=preview \
///   --dart-define=LAPSED_PAGE_E2E=true
/// ```
library;

import 'dart:io';

import 'package:challenge_browser/challenge_browser.dart'
    show ChallengeSheetResult;
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:skystream/core/network/clearance/clearance_interceptor.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_checks.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';

const _e2e = bool.fromEnvironment('LAPSED_PAGE_E2E');

/// How long the site's page stays open after a request, in this test.
const _keptFor = Duration(seconds: 6);

/// The hidden try waits 20 seconds for a check that passes by itself.
const _askLimit = Duration(seconds: 60);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'a clearance that ran out early brings the Verify back, whether the '
    "site's page is still open or not",
    skip: !_e2e,
    (tester) => tester.runAsync(() async {
      final standIn = await _Site.open();
      var ahead = Duration.zero;
      final store = ClearanceStore(clock: () => DateTime.now().add(ahead));
      final keys = await SiteKeys.load();
      final solver = ClearanceSolver(
        store: store,
        siteKeys: keys,
        idlePages: _keptFor,
      );
      solver.presenter =
          ({required page, required site, required cleared}) async {
            standIn.mayPass = true;
            await cleared;
            return ChallengeSheetResult.verified;
          };
      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.interceptors.add(
        ClearanceInterceptor(
          dio: dio,
          store: store,
          solver: solver,
          siteKeys: keys,
          checks: solver.checks,
        ),
      );
      try {
        Future<String?> ask(String path) async =>
            (await dio.get<String>('${standIn.base}$path').timeout(_askLimit))
                .data;

        standIn.mayPass = true;
        expect(await ask('/first'), contains(_Site.content));
        expect(store[standIn.host]!.browserOnly, isTrue);
        expect(await ask('/second'), contains(_Site.content));

        for (final pageIsOpen in [false, true]) {
          final reason = 'the page is ${pageIsOpen ? 'still open' : 'gone'}';
          if (!pageIsOpen) {
            await Future<void>.delayed(_keptFor + const Duration(seconds: 1));
          }
          expect(solver.openPages, pageIsOpen ? 1 : 0, reason: reason);
          standIn.forget();
          ahead += const Duration(minutes: 5);
          expect(await ask('/list'), contains(_Site.check), reason: reason);
          expect(
            solver.checks[standIn.host]!.state,
            CheckState.needsYou,
            reason: reason,
          );
          final verified = await solver
              .verify(standIn.host)
              .timeout(const Duration(seconds: 30));
          expect(verified.result, SolveResult.cleared, reason: reason);
          expect(await ask('/list'), contains(_Site.content), reason: reason);
          expect(solver.checks[standIn.host]!.state, CheckState.cleared);
        }
      } finally {
        dio.close(force: true);
        await solver.dispose();
        await standIn.close();
      }
    }),
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

/// The site: its check, until a browser has the cookie of now.
final class _Site {
  _Site._(this._server, this.host) {
    _server.listen((request) => _answer(request).ignore());
  }

  static Future<_Site> open() async {
    if (Platform.isMacOS) {
      return _Site._(
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
        'stand-in.localhost',
      );
    }
    final own = [
      for (final one in await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      ))
        for (final address in one.addresses)
          if (!address.isLoopback) address,
    ];
    if (own.isEmpty) throw TestFailure('the device has no address of its own');
    return _Site._(await HttpServer.bind(own.first, 0), own.first.address);
  }

  static const content = 'The content of the stand-in site';
  static const check = 'Just a moment...';

  final HttpServer _server;
  final String host;
  String get base => 'http://$host:${_server.port}';

  /// Whether a check page may pass now.
  bool mayPass = false;

  /// The value of the cookie of now. No run finds an older one's in the browser.
  int _pass = DateTime.now().millisecondsSinceEpoch;

  /// Every cookie given so far no longer counts, and no check passes.
  void forget() {
    mayPass = false;
    _pass++;
  }

  Future<void> close() => _server.close(force: true);

  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    if (request.uri.path == '/_may') {
      if (mayPass) {
        response.cookies.add(Cookie('cf_clearance', '$_pass')..path = '/');
      }
      response.write(mayPass ? 'yes' : 'no');
      return response.close();
    }
    final passes =
        _isBrowsers(request) &&
        request.cookies.any(
          (cookie) => cookie.name == 'cf_clearance' && cookie.value == '$_pass',
        );
    if (!passes) {
      response
        ..statusCode = HttpStatus.forbidden
        ..headers.set('cf-mitigated', 'challenge')
        ..headers.set(HttpHeaders.serverHeader, 'cloudflare');
    }
    response
      ..headers.contentType = ContentType.html
      ..write(
        '<!doctype html><html><head>'
        '<title>${passes ? 'Stand-in site' : check}</title>'
        '${passes ? '' : '<script>$_asks</script>'}'
        '</head><body><p>${passes ? content : 'One moment'}</p></body></html>',
      );
    return response.close();
  }

  /// Dart's own client asks for gzip alone, and every browser for deflate too.
  static bool _isBrowsers(HttpRequest request) =>
      request.headers[HttpHeaders.acceptEncodingHeader]
          ?.join(',')
          .contains('deflate') ??
      false;

  static const _asks = '''
window._cf_chl_opt = {};
var asking = setInterval(async function () {
  var answer = await (await fetch("/_may")).text();
  if (answer !== "yes") return;
  clearInterval(asking);
  location.reload();
}, 500);
''';
}
