// The live clearance suite's raw recorder (`RawResponses`; Task 2I-9's
// review, I1): every answer is noted under the address the round asked, the
// clearance layer's retry included, as v2's suite noted them. Before, a retry
// went under the address the request ended at, after a redirect or a site's
// first-met move.
//
// Hermetic: the app's clearance interceptor and v2's solver, with a hidden
// page that clears the check, sky_test's loopback server behind named sites,
// and the request sent as the suite sends it, through AppExtensionHttp.
import 'dart:io';

import 'package:dio/dio.dart' show Dio, Interceptor;
import 'package:dio/io.dart' show IOHttpClientAdapter;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionHttpRequest;
import 'package:sky_net/sky_net.dart'
    show ClearanceHook, SkyHttpConfig, createSkyDio;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/common/extensions/app_extension_http.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';

import '../../integration_test/clearance/raw_responses.dart';
import '../core/network/clearance/fakes.dart';

/// The Public Suffix List, which the clearance reads site names with.
final _keys = SiteKeys.parse(
  File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
);

/// The app's hook: the clearance interceptor `Clearance.instance` gives.
final class _AppClearance implements ClearanceHook {
  const _AppClearance();

  @override
  Future<void> ready() async {}

  @override
  Interceptor? interceptorFor(Dio dio) =>
      Clearance.instance.interceptorFor(dio);
}

void main() {
  setUp(() {
    // v2's solver logs each solve through the app's logger, which prints
    // outside a release build. No test here reads the log.
    final logging = talker.settings.enabled;
    talker.settings.enabled = false;
    addTearDown(() => talker.settings.enabled = logging);
  });

  /// What a [RawResponses] put first notes when the round asks [asked],
  /// which redirects to [landing] behind a Cloudflare check that a hidden
  /// page clears with a cookie for [cookieDomain]. The clearance layer solves
  /// the check and sends the request again, with the clearance.
  Future<Map<String, List<String>>> noted({
    required String asked,
    required String landing,
    required String cookieDomain,
  }) async {
    final store = ClearanceStore();
    final solver = ClearanceSolver(
      store: store,
      siteKeys: _keys,
      openPage: PageFactory([
        FakePage(const [
          Step.check(),
          Step('Site', clearance: 'fresh'),
        ], cookieDomain: cookieDomain),
      ]).call,
      // No test here waits for these limits. Short ones ran out on a busy Mac.
      needsPersonAfter: const Duration(seconds: 10),
      giveUpAfter: const Duration(seconds: 15),
      pollEvery: const Duration(milliseconds: 2),
      callLimit: const Duration(seconds: 10),
    );
    addTearDown(solver.dispose);
    Clearance.instance.debugUse(store: store, siteKeys: _keys, solver: solver);

    final server = await TestHttpServer.start();
    addTearDown(server.close);
    server
      ..route(Uri.parse(asked).path, (request) async {
        request.response
          ..statusCode = HttpStatus.movedPermanently
          ..headers.set(HttpHeaders.locationHeader, landing);
        await request.response.close();
      })
      ..route(Uri.parse(landing).path, (request) async {
        final cleared = (request.headers.value(HttpHeaders.cookieHeader) ?? '')
            .contains('cf_clearance=fresh');
        request.response
          ..statusCode = cleared ? HttpStatus.ok : HttpStatus.forbidden
          ..headers.contentType = ContentType.html;
        if (!cleared) request.response.headers.set('cf-mitigated', 'challenge');
        request.response.write(
          cleared ? 'the page' : '<title>Just a moment...</title>',
        );
        await request.response.close();
      });

    final dio = createSkyDio(
      const SkyHttpConfig(),
      clearance: const _AppClearance(),
    );
    addTearDown(() => dio.close(force: true));
    // Every named site is the loopback server.
    final adapter = dio.httpClientAdapter as IOHttpClientAdapter;
    final create = adapter.createHttpClient!;
    adapter.createHttpClient = () => create()
      ..findProxy = ((_) => 'DIRECT')
      ..connectionFactory = (url, proxyHost, proxyPort) =>
          Socket.startConnect(InternetAddress.loopbackIPv4, server.base.port);
    final raw = RawResponses();
    // First, as the suite puts it.
    dio.interceptors.insert(0, raw);

    final response = await AppExtensionHttp(() => dio).send(
      ExtensionHttpRequest(
        method: 'GET',
        url: Uri.parse(asked),
        headers: const {'Accept': 'text/html'},
      ),
      scope: CallScope(),
    );
    expect(response.statusCode, HttpStatus.ok, reason: 'solved and sent again');
    return raw.seen;
  }

  /// [seen] holds [asked] alone: the check, then the retry.
  void expectAskedAlone(Map<String, List<String>> seen, String asked) {
    expect(seen.keys, [asked], reason: '$seen');
    expect(seen[asked], [
      allOf(startsWith('403'), contains('cf-challenge')),
      allOf(startsWith('200'), contains('retried')),
    ]);
  }

  test('a check met where a redirect on the same site led is noted under the '
      'address asked, its retry with it', () async {
    const asked = 'http://site.test/start';
    expectAskedAlone(
      await noted(
        asked: asked,
        landing: 'http://site.test/landing',
        cookieDomain: '.site.test',
      ),
      asked,
    );
  });

  test('so is one met where the site moved, the move met for the first '
      'time', () async {
    const asked = 'http://old.test/start';
    expectAskedAlone(
      await noted(
        asked: asked,
        landing: 'http://new.test/landing',
        cookieDomain: '.new.test',
      ),
      asked,
    );
  });
}
