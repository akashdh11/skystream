// Plan 3S (Task 3S-8): the whole way from an add-on's address to Explore's
// rows, over real sockets: sky_test's StremioStandIn, the app's own HTTP port
// and a real Stremio runtime. So the stand-in answers as the runtime asks, for
// the suites that build on it (3S-9, 3S-10 and 3S-13). The rows' own rules are
// explore_catalogs_test.dart's.
//
// Every socket is held to the loopback, and nothing here prints an address.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, StremioAddon;
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, createSkyDio;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/app_extension_http.dart';
import 'package:skystream/features/explore/application/explore_catalogs.dart';

import '../../support/loopback_only.dart';
import '../../support/stremio_catalog_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late StremioStandIn standIn;
  late CatalogRig rig;
  late StremioAddon addon;

  setUp(() async {
    holdSocketsToLoopback();
    standIn = await StremioStandIn.start();
    addTearDown(standIn.close);
    final dio = createSkyDio(const SkyHttpConfig());
    addTearDown(() => dio.close(force: true));
    rig = CatalogRig(port: AppExtensionHttp(() => dio));
    final answer = await rig.runtime.fetchManifest(
      standIn.manifestUrl,
      scope: CallScope(),
    );
    addon = StremioAddon(
      id: ExtensionIds.stremio(answer.manifestUrl),
      manifestUrl: answer.manifestUrl,
      manifest: answer.manifest,
    );
    rig.register([addon]);
  });

  test(
    "Explore's rows are the stand-in's catalogs, each as its kind",
    () async {
      final page = rig.container.listen(exploreCatalogsProvider, (_, _) {});
      final feed = rig.container.read(exploreCatalogsProvider.notifier);
      List<String> rows() => [
        for (final CatalogRow(:catalog, :load, :landscape) in page.read().rows)
          '${catalog.catalog.key} $load${landscape ? ', landscape' : ''}',
      ];
      Future<void> until(String row) async {
        final deadline = DateTime.now().add(const Duration(seconds: 20));
        while (!rows().contains(row)) {
          if (DateTime.now().isAfter(deadline)) fail('timed out: ${rows()}');
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      }

      await until('movie/popular idle');
      for (final row in page.read().rows) {
        feed.slotBuilt(row.id);
      }
      await until('movie/failing failed (other)');
      await until('movie/stuck shown 20');
      await until('movie/empty empty');
      expect(rows(), [
        'movie/popular shown 20',
        'series/popular shown 20',
        'movie/wide shown 20, landscape',
        // Its first page of 20 starts with one title twice.
        'movie/doubles shown 19',
        'movie/stuck shown 20',
        'movie/empty empty',
        'movie/slow loading',
        'movie/failing failed (other)',
      ]);

      standIn
        ..release('movie/slow')
        ..mend('movie/failing');
      feed.retryRow(page.read().rows.last.id);
      await until('movie/slow shown 20');
      await until('movie/failing shown 20');
    },
  );

  test('a page is asked by skip and genre', () async {
    final popular = addon.manifest!.catalogs.first;
    // The last genre's name holds what an address may not.
    final page = await rig.runtime.catalogPage(
      addon,
      popular,
      extra: {'skip': '60', 'genre': popular.genres.last},
      scope: CallScope(),
    );
    expect(page.sent, 2);
    expect(page.items.map((title) => title.name), [
      'Stand-in Film 244',
      'Stand-in Film 248',
    ]);
  });
}
