// A test's undo (plan 2K, Task 2K-3; Ruling 2K-19:
// integration_test/support/test_undo.dart) on the host: takeBack leaves no
// row of what a test added, removed or not.
// - An installed plugin is uninstalled through its catalog, as a person's
//   uninstall takes its files, then its row and its failure rows are
//   deleted; a repository's or an add-on's row is deleted, never marked
//   removed as a catalog's removeRepository keeps it.
// - Each step runs whatever came of the others, each within its bound, and
//   the first failure is thrown once all have run.
// - A row already gone is no failure, and a plugin not installed is never
//   uninstalled: Nuvio's catalog would write a row for it, a switched-off
//   choice, and Stremio's refuses every uninstall.
//
// The catalogs and the stores are the app's own, over a database in memory,
// as catalog_providers_test.dart builds them, but with the app's client over
// the default config, which reaches the synthetic repository and add-on on a
// loopback TestHttpServer. Nothing leaves the machine.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, ExtensionId, ExtensionSystem, SafeStartDecision;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        ExtensionFailureKinds,
        ExtensionFailureStore,
        ExtensionIds,
        ExtensionPluginStore,
        ExtensionRepository,
        ExtensionRepositoryStore;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionCatalog;
import 'package:sky_net/sky_net.dart' show SkyHttpConfig, createSkyDio;
import 'package:sky_test/sky_test.dart' show TestHttpServer;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        appSupportDirectoryProvider,
        extensionFailureStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show skyStreamCatalogProvider, stremioAddonCatalogProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show skyStreamPluginRootProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

import '../../integration_test/support/synthetic_set.dart'
    show SkyStreamBatch, SyntheticSkyStream, SyntheticStremio;
import '../../integration_test/support/test_undo.dart';
import '../app/support/test_preferences.dart';

/// A phone with 4 GB: the middle class.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// The app's catalogs and stores over a database in memory, with what
/// start-up gives them: the device facts, a support folder of its own, a
/// normal start, the stored preferences, and the app's client over the
/// default config. The synthetic extensions are served by [server]. Closed
/// after the test.
final class _App {
  _App._(this.container, this.server);

  static Future<_App> open() async {
    // The catalogs log through talker, which prints outside a release build.
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    final support = await Directory.systemTemp.createTemp('test_undo_');
    addTearDown(() => support.delete(recursive: true));
    final server = await TestHttpServer.start();
    addTearDown(server.close);
    final preferences = await testPreferences();
    final db = AppDatabase.memory();
    final container = ProviderContainer(
      overrides: [
        deviceFactsProvider.overrideWithValue(_phone),
        appSupportDirectoryProvider.overrideWithValue(support),
        appDatabaseProvider.overrideWith((ref) => db),
        preferencesProvider.overrideWithValue(preferences),
        safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
        skyDioProvider.overrideWith((ref) {
          final dio = createSkyDio(const SkyHttpConfig());
          ref.onDispose(() => dio.close(force: true));
          return dio;
        }),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    return _App._(container, server);
  }

  final ProviderContainer container;
  final TestHttpServer server;

  ExtensionRepositoryStore get repositories =>
      container.read(extensionRepositoryStoreProvider);
  ExtensionPluginStore get plugins =>
      container.read(extensionPluginStoreProvider);
  ExtensionFailureStore get failures =>
      container.read(extensionFailureStoreProvider);

  /// Where SkyStream's catalog keeps the installed [package]'s files.
  Directory folderOf(String package) => Directory(
    p.join(container.read(skyStreamPluginRootProvider).path, package),
  );

  /// Every extension row the stores hold, of every system: each repository
  /// with its state (`list` reads removed ones too), each plugin, installed
  /// or not, and each failure.
  Future<List<String>> rows() async => [
    for (final system in ExtensionSystem.values) ...[
      for (final row in await repositories.list(system))
        'repository ${row.url} (${row.state})',
      for (final row in await plugins.list(system)) 'plugin ${row.id.key}',
    ],
    for (final row in await failures.list())
      'failure ${row.id.key} ${row.kind}',
  ];
}

/// The catalog it is given, as takeBack reaches it, keeping the uninstalls
/// asked of it, in order: the uninstall of [refused] fails, that of [stuck]
/// never ends, and the others go through to that catalog, each once
/// [onUninstall] has looked at the stores.
final class _Kept extends Fake implements ExtensionCatalog {
  _Kept(this._catalog, {this.refused, this.stuck, this.onUninstall});

  final ExtensionCatalog _catalog;
  final ExtensionId? refused;
  final ExtensionId? stuck;
  final Future<void> Function(ExtensionId plugin)? onUninstall;

  /// The plugins whose uninstall was asked for, in order.
  final uninstalls = <ExtensionId>[];

  @override
  ExtensionSystem get system => _catalog.system;

  @override
  Future<void> uninstall(ExtensionId plugin) async {
    uninstalls.add(plugin);
    await onUninstall?.call(plugin);
    if (plugin == refused) throw StateError('the files are held');
    if (plugin == stuck) return Completer<void>().future;
    return _catalog.uninstall(plugin);
  }
}

void main() {
  test('an installed plugin is uninstalled, its files gone, then its row and '
      "its failure rows deleted, and its repository's row deleted: no row is "
      'left, removed or not', () async {
    final app = await _App.open();
    final sky = SyntheticSkyStream.serve(
      app.server,
      batches: const [SkyStreamBatch(count: 1)],
    );
    final catalog = app.container.read(skyStreamCatalogProvider);
    final plugin = sky.plugin(0);
    final added = await catalog.addRepository(
      sky.repositoryUrl,
      scope: CallScope(),
    );
    await catalog.install(plugin, repositoryUrl: added.url, scope: CallScope());
    await app.failures.record(
      plugin,
      ExtensionFailureKinds.load,
      'it would not load',
    );
    final folder = app.folderOf(sky.packages.single);
    expect(folder.existsSync(), isTrue, reason: 'the install wrote its files');
    expect((await app.plugins.get(plugin))?.installedVersion, '1');
    expect(await app.rows(), [
      'repository ${sky.repositoryUrl} (active)',
      'plugin skystream:dev.skystream.test.synthetic00',
      'failure skystream:dev.skystream.test.synthetic00 load',
    ]);

    await takeBack(
      app.container,
      catalog,
      plugins: [plugin],
      repositories: [added.url],
    );

    expect(
      folder.existsSync(),
      isFalse,
      reason:
          "uninstalled through its catalog, as a person's uninstall takes "
          'its files',
    );
    expect(await app.rows(), isEmpty);
  });

  test("an add-on's row is deleted", () async {
    final app = await _App.open();
    final stremio = SyntheticStremio.serve(
      app.server,
      count: 1,
      query: 'night sky',
    );
    final catalog = app.container.read(stremioAddonCatalogProvider);
    final added = await catalog.addRepository(
      stremio.addons.single,
      scope: CallScope(),
    );
    expect(await app.rows(), ['repository ${added.url} (active)']);

    await takeBack(app.container, catalog, repositories: [added.url]);

    expect(
      await app.rows(),
      isEmpty,
      reason: 'deleted, where a removeRepository keeps it, marked removed',
    );
  });

  test('a step that fails is followed by the rest, and the first failure is '
      'thrown after them', () async {
    final app = await _App.open();
    final sky = SyntheticSkyStream.serve(
      app.server,
      batches: const [SkyStreamBatch(count: 3)],
    );
    final real = app.container.read(skyStreamCatalogProvider);
    final added = await real.addRepository(
      sky.repositoryUrl,
      scope: CallScope(),
    );
    for (var i = 0; i < 3; i++) {
      await real.install(
        sky.plugin(i),
        repositoryUrl: added.url,
        scope: CallScope(),
      );
    }
    // A failure row the refused uninstall leaves, which only takeBack's own
    // clear takes.
    await app.failures.record(
      sky.plugin(0),
      ExtensionFailureKinds.load,
      'it would not load',
    );
    final catalog = _Kept(real, refused: sky.plugin(0), stuck: sky.plugin(2));
    final clock = Stopwatch()..start();

    await expectLater(
      takeBack(
        app.container,
        catalog,
        plugins: [sky.plugin(0), sky.plugin(1), sky.plugin(2)],
        repositories: [added.url],
        each: const Duration(milliseconds: 500),
      ),
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'the files are held',
        ),
      ),
      reason: "the refused uninstall's failure, not the stuck one's after it",
    );

    expect(
      clock.elapsed,
      lessThan(const Duration(seconds: 5)),
      reason: 'the stuck uninstall is given up at its 500 ms',
    );
    expect(catalog.uninstalls, [sky.plugin(0), sky.plugin(1), sky.plugin(2)]);
    expect(
      app.folderOf(sky.packages[1]).existsSync(),
      isFalse,
      reason: 'the uninstall after the refused one went through',
    );
    expect(
      await app.rows(),
      isEmpty,
      reason:
          "every row deleted, the refused and the stuck plugins' too, and "
          "the refused one's failure row",
    );
  });

  test('a row already gone is no failure', () async {
    final app = await _App.open();
    final sky = SyntheticSkyStream.serve(
      app.server,
      batches: const [SkyStreamBatch(count: 1)],
    );
    final real = app.container.read(skyStreamCatalogProvider);
    final plugin = sky.plugin(0);
    final added = await real.addRepository(
      sky.repositoryUrl,
      scope: CallScope(),
    );
    await real.install(plugin, repositoryUrl: added.url, scope: CallScope());
    await takeBack(
      app.container,
      real,
      plugins: [plugin],
      repositories: [added.url],
    );
    expect(await app.rows(), isEmpty);
    // A plugin no row was ever written for, but a failure row.
    final never = ExtensionIds.skyStream('dev.skystream.test.never');
    await app.failures.record(
      never,
      ExtensionFailureKinds.install,
      'its install failed',
    );
    final catalog = _Kept(real);

    await takeBack(
      app.container,
      catalog,
      plugins: [plugin, never],
      repositories: [added.url],
    );

    expect(
      catalog.uninstalls,
      isEmpty,
      reason: 'only an installed plugin is uninstalled',
    );
    expect(
      await app.rows(),
      isEmpty,
      reason:
          'nothing written, and the failure row of the plugin with no row '
          'deleted',
    );
  });

  test('what it is not given stays: another repository, a plugin installed '
      "from it, and the device's switched-off row of a package the "
      'repository taken back lists', () async {
    final app = await _App.open();
    final sky = SyntheticSkyStream.serve(
      app.server,
      batches: const [SkyStreamBatch(count: 2)],
    );
    final catalog = app.container.read(skyStreamCatalogProvider);
    // The device's own rows, there before the test adds anything.
    const own = 'https://own.test/repo.json';
    final ownPlugin = ExtensionIds.skyStream('dev.skystream.test.own');
    await app.repositories.upsert(
      ExtensionRepository(
        system: ExtensionSystem.skystream,
        url: own,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        addedAt: DateTime.utc(2026, 11, 21),
      ),
    );
    await app.plugins.setInstalled(ownPlugin, version: '3', repositoryUrl: own);
    await app.plugins.setEnabled(sky.plugin(1), false);
    final added = await catalog.addRepository(
      sky.repositoryUrl,
      scope: CallScope(),
    );
    await catalog.install(
      sky.plugin(0),
      repositoryUrl: added.url,
      scope: CallScope(),
    );

    await takeBack(
      app.container,
      catalog,
      plugins: [sky.plugin(0)],
      repositories: [added.url],
    );

    expect(await app.rows(), [
      'repository $own (active)',
      'plugin skystream:dev.skystream.test.own',
      'plugin skystream:dev.skystream.test.synthetic01',
    ]);
    expect((await app.plugins.get(ownPlugin))?.installedVersion, '3');
    expect((await app.plugins.get(sky.plugin(1)))?.enabled, isFalse);
  });

  test('a plugin installed over a row the device had is uninstalled, its '
      'files gone, and its row kept, the choice on it with it', () async {
    final app = await _App.open();
    final sky = SyntheticSkyStream.serve(
      app.server,
      batches: const [SkyStreamBatch(count: 1)],
    );
    final catalog = app.container.read(skyStreamCatalogProvider);
    final plugin = sky.plugin(0);
    // The device's row: a pin, and no install.
    await app.plugins.setPinned(plugin, true);
    final added = await catalog.addRepository(
      sky.repositoryUrl,
      scope: CallScope(),
    );
    await catalog.install(plugin, repositoryUrl: added.url, scope: CallScope());
    final folder = app.folderOf(sky.packages.single);
    expect(folder.existsSync(), isTrue, reason: 'the install wrote its files');

    await takeBack(
      app.container,
      catalog,
      uninstallOnly: [plugin],
      repositories: [added.url],
    );

    expect(folder.existsSync(), isFalse, reason: 'uninstalled, its files gone');
    final row = await app.plugins.get(plugin);
    expect(
      (row?.installedVersion, row?.pinned, row?.enabled),
      (null, true, true),
      reason: "the device's row, uninstalled, its pin and switch kept",
    );
    expect(await app.rows(), [
      'plugin skystream:dev.skystream.test.synthetic00',
    ]);
  });

  test(
    'plugins are taken back before repositories: each uninstall, of a '
    "plugin of either kind, finds the repository's row still there",
    () async {
      final app = await _App.open();
      final sky = SyntheticSkyStream.serve(
        app.server,
        batches: const [SkyStreamBatch(count: 2)],
      );
      final real = app.container.read(skyStreamCatalogProvider);
      await app.plugins.setPinned(sky.plugin(1), true);
      final added = await real.addRepository(
        sky.repositoryUrl,
        scope: CallScope(),
      );
      for (var i = 0; i < 2; i++) {
        await real.install(
          sky.plugin(i),
          repositoryUrl: added.url,
          scope: CallScope(),
        );
      }
      // The repository rows each uninstall found.
      final found = <ExtensionId, List<String>>{};
      final catalog = _Kept(
        real,
        onUninstall: (plugin) async => found[plugin] = [
          for (final row in await app.repositories.list(
            ExtensionSystem.skystream,
          ))
            row.url,
        ],
      );

      await takeBack(
        app.container,
        catalog,
        plugins: [sky.plugin(0)],
        uninstallOnly: [sky.plugin(1)],
        repositories: [added.url],
      );

      expect(found, {
        sky.plugin(0): [added.url],
        sky.plugin(1): [added.url],
      });
      expect(await app.repositories.list(ExtensionSystem.skystream), isEmpty);
    },
  );
}
