// Plan 2H-9: the catalogs' providers (Rulings 2H-1 and 2H-10). Each catalog
// is kept alive and built once per container, so each system has one lock,
// and reads its runtime, stores, root and preferences at each use: a runtime
// or a store built again is reached by the next call, with no catalog built
// again. Nuvio's catalog prunes the runtime's own code store.
//
// The container stands on the real providers, over a database in memory, a
// support folder of its own, the stored preferences, and the app's client,
// whose adapter answers every request 404 and keeps what it was asked. Every
// address is synthetic.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart'
    show Dio, HttpClientAdapter, RequestOptions, ResponseBody;
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/foundation.dart' show ValueNotifier, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        appSupportDirectoryProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart';
import 'package:skystream/common/extensions/extension_updates.dart';
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioCodeStoreProvider;
import 'package:skystream/common/extensions/stremio_providers.dart';
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

import '../../app/support/test_preferences.dart';

DeviceFacts _facts({required int totalRamMb, bool lowRam = false}) =>
    DeviceFacts(
      isTv: false,
      isDesktopOs: false,
      osLowRamFlag: lowRam,
      is32BitUserland: false,
      totalRamMb: totalRamMb,
    );

final _low = _facts(totalRamMb: 1024, lowRam: true);
final _high = _facts(totalRamMb: 8192);

/// A Stremio add-on, as its row stores it.
const _addon = 'https://addon.test/manifest.json';

/// Answers 404 to everything, and keeps what it was asked.
final class _CountingAdapter implements HttpClientAdapter {
  final asked = <Uri>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked.add(options.uri);
    return ResponseBody.fromString('', 404);
  }

  @override
  void close({bool force = false}) {}
}

/// [facts] as start-up gives them: a late value replaces the first.
Override _followed(ValueNotifier<DeviceFacts> facts) =>
    deviceFactsProvider.overrideWith((ref) {
      void adopt() => ref.invalidateSelf();
      facts.addListener(adopt);
      ref.onDispose(() => facts.removeListener(adopt));
      return facts.value;
    });

final class _App {
  _App(this.container, this.adapter, this.prefs, this.support);

  final ProviderContainer container;
  final _CountingAdapter adapter;
  final Preferences prefs;
  final Directory support;

  /// The four catalogs' providers, in pass order.
  List<ExtensionCatalog> get catalogs => [
    container.read(skyStreamCatalogProvider),
    container.read(cloudStreamCatalogProvider),
    container.read(nuvioCatalogProvider),
    container.read(stremioAddonCatalogProvider),
  ];
}

/// A container over the real providers, with what start-up gives them: the
/// device facts ([facts], 8 GB unless given), a support folder of its own,
/// the safe-start [decision], a normal start unless given, the stored
/// [prefs], a database in memory (a new one each time the provider is built),
/// and the counting client. Disposed after the test.
Future<_App> _app({
  ValueNotifier<DeviceFacts>? facts,
  Map<String, Object> prefs = const {},
  SafeStartDecision decision = SafeStartDecision.normal,
}) async {
  // The catalogs log through talker, which prints outside a release build.
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  addTearDown(() => debugPrint = printing);
  final support = await Directory.systemTemp.createTemp('catalog_prov_');
  addTearDown(() => support.delete(recursive: true));
  final adapter = _CountingAdapter();
  final preferences = await testPreferences(prefs);
  final databases = <AppDatabase>[];
  final container = ProviderContainer(
    overrides: [
      _followed(facts ?? ValueNotifier(_high)),
      appSupportDirectoryProvider.overrideWithValue(support),
      appDatabaseProvider.overrideWith((ref) {
        final db = AppDatabase.memory();
        databases.add(db);
        ref.onDispose(() => unawaited(db.close()));
        return db;
      }),
      preferencesProvider.overrideWithValue(preferences),
      safeStartDecisionProvider.overrideWithValue(decision),
      skyDioProvider.overrideWith((ref) {
        final dio = Dio()..httpClientAdapter = adapter;
        ref.onDispose(dio.close);
        return dio;
      }),
    ],
  );
  addTearDown(() async {
    container.dispose();
    for (final db in databases) {
      await db.close();
    }
  });
  return _App(container, adapter, preferences, support);
}

/// One pass at once, as "Check for updates" makes it.
CatalogPass _pass() => CatalogPass(
  scope: CallScope(),
  priority: CallPriority.onScreen,
  beforeStep: () async => true,
);

/// Why each system's own check asked nothing, or null for one that ran.
Future<Map<ExtensionSystem, CatalogSkip?>> _skips(
  ExtensionUpdates updates,
) async => {
  for (final system in ExtensionSystem.values)
    system: (await updates.checkForUpdates(system)).skipped,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the catalogs are built once', () async {
    final facts = ValueNotifier(_low);
    final app = await _app(facts: facts);
    final container = app.container;
    final catalogs = app.catalogs;
    expect(
      [for (final catalog in catalogs) catalog.system],
      [
        ExtensionSystem.skystream,
        ExtensionSystem.cloudstream,
        ExtensionSystem.nuvio,
        ExtensionSystem.stremio,
      ],
    );
    // CloudStream's can neither say nor delete what an extension left, so its
    // hub never offers to (plan 6C, 6C-14).
    expect(catalogs[1], isNot(isA<CatalogData>()));
    final updates = container.read(extensionUpdatesProvider);
    final inOrder = container.read(extensionCatalogsProvider);
    expect(
      [for (var i = 0; i < 4; i++) identical(inOrder[i], catalogs[i])],
      [true, true, true, true],
      reason: 'the pass runs the providers\' own catalogs, in pass order',
    );
    void expectTheSame(String why) {
      final now = app.catalogs;
      expect(
        [for (var i = 0; i < 4; i++) identical(now[i], catalogs[i])],
        [true, true, true, true],
        reason: why,
      );
      expect(
        identical(container.read(extensionCatalogsProvider), inOrder),
        isTrue,
        reason: why,
      );
      expect(
        identical(container.read(extensionUpdatesProvider), updates),
        isTrue,
        reason: why,
      );
    }

    // A new RAM class builds Stremio's runtime again, the old one closed.
    final first = container.read(stremioRuntimeProvider);
    facts.value = _high;
    final second = container.read(stremioRuntimeProvider);
    expect(identical(first, second), isFalse);
    expectTheSame('a runtime built again builds no catalog');
    // The catalog's next pass reaches the new runtime: the add-on's manifest
    // is asked for, once. The old runtime would have cancelled its call, and
    // asked nothing.
    await container
        .read(extensionRepositoryStoreProvider)
        .upsert(
          ExtensionRepository(
            system: ExtensionSystem.stremio,
            url: _addon,
            kind: ExtensionRepository.addonKind,
            state: ExtensionRepository.activeState,
            addedAt: DateTime.utc(2026, 11, 1),
          ),
        );
    final stremio = catalogs.last;
    final report = await stremio.update(_pass());
    expect(report.stopped, isFalse, reason: 'its call was not cancelled');
    expect(app.adapter.asked, hasLength(1));
    expect(app.adapter.asked.single.host, 'addon.test');
    expect(report.failures, hasLength(1), reason: 'a 404 is no manifest');
    // A database built again, as a storage Retry builds it, builds new
    // stores, and no catalog. It opens beside the one let go of, which closes
    // on its own time: drift's warning of a second database is kept quiet,
    // and put back after the test.
    final warns = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(
      () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = warns,
    );
    container.invalidate(appDatabaseProvider);
    expectTheSame('a store built again builds no catalog');
    final again = await stremio.update(_pass());
    expect(
      [again.updated, again.failures, again.stopped],
      [isEmpty, isEmpty, false],
      reason: 'the new database holds no add-on: the new store was read',
    );
    expect(app.adapter.asked, hasLength(1));
  });

  test(
    "each system's switch is read at each pass, not when its catalog is built",
    () async {
      final app = await _app();
      final updates = app.container.read(extensionUpdatesProvider);
      expect(app.catalogs, hasLength(4), reason: 'built while both are on');
      await app.prefs.set(PrefKeys.cloudStreamEnabled, false);
      await app.prefs.set(PrefKeys.nuvioEnabled, false);
      expect(await _skips(updates), {
        ExtensionSystem.skystream: null,
        ExtensionSystem.cloudstream: CatalogSkip.switchedOff,
        ExtensionSystem.nuvio: CatalogSkip.switchedOff,
        ExtensionSystem.stremio: null,
      });
      expect(app.adapter.asked, isEmpty, reason: 'no repository to ask');
    },
  );

  test("Nuvio's catalog prunes the runtime's code store: a file a run holds "
      'stays, and goes once it is let go of', () async {
    final app = await _app();
    final code = app.container.read(nuvioCodeStoreProvider);
    final scraper = NuvioManifest.parse({
      'name': 'Repo',
      'version': '1.0.0',
      'scrapers': [
        {'id': 's1', 'name': 'S1', 'version': '1.0.0', 'filename': 's1.js'},
      ],
    }, repositoryUrl: 'https://repo.test/nuvio.json')!.scrapers.single;
    final file = File(p.join(code.folder.path, code.fileNameOf(scraper)))
      ..createSync(recursive: true)
      ..writeAsStringSync('// a scraper no manifest names any more');
    final nuvio = app.container.read(nuvioCatalogProvider);
    // A run holds its file, on the store the provider gives the runtime.
    final release = code.hold(scraper);
    final held = await nuvio.update(_pass());
    expect(held.skipped, isNull, reason: 'Nuvio is on');
    expect(file.existsSync(), isTrue, reason: 'the hold was seen');
    release();
    await nuvio.update(_pass());
    expect(file.existsSync(), isFalse, reason: 'no manifest names it');
  });

  // Ruling 2H-58 (M2): the providers' wiring of safe start and of each
  // system's own switch, on the real four catalogs.
  test(
    "the app's pass under safe start: Check for updates reports every system "
    'skipped and asks nothing, and the background half runs nothing',
    () async {
      final app = await _app(
        decision: const SafeStartDecision(
          skipExtensions: true,
          failedStarts: 2,
        ),
      );
      final updates = app.container.read(extensionUpdatesProvider);
      expect(await _skips(updates), {
        for (final system in ExtensionSystem.values)
          system: CatalogSkip.safeStart,
      });
      expect(await updates.runInBackground(_NeverIdle()), isNull);
      expect(app.adapter.asked, isEmpty);
    },
  );

  test("each switch is its own system's: CloudStream off alone leaves Nuvio "
      'on', () async {
    final app = await _app();
    final updates = app.container.read(extensionUpdatesProvider);
    await app.prefs.set(PrefKeys.cloudStreamEnabled, false);
    expect(await _skips(updates), {
      ExtensionSystem.skystream: null,
      ExtensionSystem.cloudstream: CatalogSkip.switchedOff,
      ExtensionSystem.nuvio: null,
      ExtensionSystem.stremio: null,
    });
  });

  test(
    "SkyStream's catalog reads the GitHub proxy switch at each fetch",
    () async {
      const raw = 'https://raw.githubusercontent.com/owner/repo/main';
      final app = await _app();
      final sky = app.container.read(skyStreamCatalogProvider);
      await app.container
          .read(extensionRepositoryStoreProvider)
          .upsert(
            ExtensionRepository(
              system: ExtensionSystem.skystream,
              url: '$raw/repo.json',
              kind: ExtensionRepository.repositoryKind,
              state: ExtensionRepository.activeState,
              addedAt: DateTime.utc(2026, 11, 1),
            ),
          );
      await sky.update(_pass());
      expect(app.adapter.asked, [Uri.parse('$raw/repo.json')]);
      await app.prefs.set(PrefKeys.githubProxyEnabled, true);
      await sky.update(_pass());
      expect(
        app.adapter.asked.last,
        Uri.parse('https://cdn.jsdelivr.net/gh/owner/repo@main/repo.json'),
      );
      expect(app.adapter.asked, hasLength(2));
    },
  );
}

/// The context of an idle run that never goes idle again: no step would run.
final class _NeverIdle implements IdleContext {
  @override
  bool get shouldYield => true;

  @override
  bool get isCancelled => false;

  @override
  Future<void> yieldNow() => Completer<void>().future;
}
