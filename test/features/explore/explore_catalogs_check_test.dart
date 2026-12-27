// Plan 3S (Task 3S-8's review): a catalog's row whose site wants a bot check
// passed, over the app's own clearance, which files a check, and what passes
// it, by site. The add-on is on a subdomain of its site. Only the browser's
// page, the person and the server are faked.
//
// A file of its own, since the app's clearance stays the test's once it is
// set. The time is the real one, as the clearance reads it.
import 'dart:convert' show jsonEncode;
import 'dart:io' show ContentType, File, InternetAddress, Socket;

import 'package:challenge_browser/challenge_browser.dart'
    show ChallengeSheetResult;
import 'package:dio/io.dart' show IOHttpClientAdapter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, createSkyDio;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/common/extensions/app_extension_http.dart';
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/common/net/app_clearance_hook.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';
import 'package:skystream/features/explore/application/explore_catalogs.dart';

import '../../core/network/clearance/fakes.dart';
import '../../support/loopback_only.dart';
import '../../support/stremio_catalog_fakes.dart';

/// The Public Suffix List, which the clearance reads site names with.
final _siteKeys = SiteKeys.parse(File(SiteKeys.asset).readAsStringSync());

/// Waits until [done] holds, for at most 10 s.
Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out waiting');
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HostChecks checks;
  late ProviderSubscription<ExploreCatalogsState> explore;

  CatalogRowLoad load() => explore.read().rows.single.load;

  // Each case begins with the row failed for its site's check.
  setUp(() async {
    holdSocketsToLoopback();
    // The clearance logs each check, which would print.
    final logging = talker.settings.enabled;
    talker.settings.enabled = false;
    addTearDown(() => talker.settings.enabled = logging);

    // It answers a request that carries what passed the check, and no other.
    final server = await TestHttpServer.start();
    addTearDown(server.close);
    server.routeUnder('/', (request) async {
      final cookies = request.headers.value('cookie') ?? '';
      final response = request.response;
      if (cookies.contains('cf_clearance=tapped')) {
        response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'metas': entriesOf(3)}));
      } else {
        response
          ..statusCode = 403
          ..headers.contentType = ContentType.html
          ..headers.set('cf-mitigated', 'challenge')
          ..write('<title>Just a moment...</title>');
      }
      await response.close();
    });

    // The site's page shows its check until the person Verify asks passes it.
    final sitePage = FakePage(const [Step.check()], cookieDomain: '.site.test');
    final store = ClearanceStore();
    final solver = ClearanceSolver(
      store: store,
      siteKeys: _siteKeys,
      openPage: PageFactory([sitePage]).call,
      pollEvery: const Duration(milliseconds: 5),
      needsPersonAfter: const Duration(milliseconds: 50),
    );
    addTearDown(solver.dispose);
    solver.presenter =
        ({required page, required site, required cleared}) async {
          sitePage.clearNow();
          await cleared;
          return ChallengeSheetResult.verified;
        };
    Clearance.instance.debugUse(
      store: store,
      siteKeys: _siteKeys,
      solver: solver,
    );

    // Every host's address leads to the server, with nothing around HTTP.
    final dio = createSkyDio(
      const SkyHttpConfig(),
      clearance: const AppClearanceHook(),
    );
    addTearDown(() => dio.close(force: true));
    final adapter = dio.httpClientAdapter as IOHttpClientAdapter;
    final create = adapter.createHttpClient!;
    adapter.createHttpClient = () => create()
      ..findProxy = ((_) => 'DIRECT')
      ..connectionFactory = (_, _, _) =>
          Socket.startConnect(InternetAddress.loopbackIPv4, server.base.port);

    final rig = CatalogRig(
      addons: [
        addonAt('addon.site.test', catalogs: [catalogOf('movie', 'one')]),
      ],
      port: AppExtensionHttp(() => dio),
    );
    checks = rig.container.read(hostChecksProvider);
    explore = rig.container.listen(exploreCatalogsProvider, (_, _) {});
    await pumpEventQueue();
    rig.container
        .read(exploreCatalogsProvider.notifier)
        .slotBuilt(explore.read().rows.single.id);
    await _until(() => load() is CatalogRowFailed);
    expect((load() as CatalogRowFailed).reason, FailureReason.needsCheck);
  });

  test("Verify, given the row's host, has the check passed for its add-on's "
      'requests: the row shows by itself', () async {
    final host = (load() as CatalogRowFailed).host!;
    expect(await checks.verify(host), isTrue);
    await _until(() => load() is CatalogRowShown);
  });

  test('the row shows by itself when another screen has had the check '
      'passed', () async {
    // By the host of the check itself, as Search and Home do.
    final check = checks.since(DateTime(2000)).single;
    expect(await checks.verify(check.host), isTrue);
    await _until(() => load() is CatalogRowShown);
  });
}
