// integration_test/player/smoke_links.dart's recipes on the host (plan 2I,
// Task 2I-7's fix round 2; Ruling 2I-37, n2): a switch the device kept fails
// a recipe at once, naming it, even where the recipe's own add or install is
// what brings the extension back.
//
// The catalogs keep a person's switch. An add-on removed while it was
// switched off comes back off when added again, in place. A plugin
// uninstalled while it was off keeps its row, and so its switch, for the next
// install. Its runtime never serves either, so a recipe that went on would
// wait out its bound and name no switch.
//
// What the recipe added is then taken back leaving no row (Ruling 2K-19): the
// cases read every repository row of the system, removed or not, which a
// catalog's removal, keeping its row marked removed, would fail. What the
// device had stays (Ruling 2K-33): its repositories and add-ons, its plugin
// rows and its installs, the add-on and the plugin a recipe found there among
// them. The plugin rows taken back are those written since the recipe's note,
// the seen rows an add's first look writes for every package it lists among
// them; a plugin installed over a row the device kept is only uninstalled.
//
// The catalogs and the stores are the app's own, over an in-memory database.
// Their fetches, and the Stremio runtime's, go to a fake HTTP that answers
// the listings, the manifests, one SkyStream archive and one CloudStream file,
// and records every request: nothing leaves the process. No join runs, and
// SkyStream's and CloudStream's runtimes are closed, as on a launch that left
// extensions out: a recipe that reaches its wait for the runtime to serve its
// plugin ends there at once, saying the runtime closed, and takes back what it
// did.

import 'dart:async' show unawaited;
import 'dart:convert' show utf8;
import 'dart:io';
import 'dart:isolate' show TransferableTypedData;
import 'dart:typed_data' show Uint8List;

import 'package:archive/archive.dart' show Archive, ArchiveFile, ZipEncoder;

import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show DeviceFacts, ExtensionSystem, SafeStartDecision;
import 'package:sky_data/sky_data.dart' show AppDatabase, ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        CatalogFetcher,
        ExtensionHttp,
        ExtensionHttpRequest,
        ExtensionHttpResponse,
        StremioRuntime;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        appSupportDirectoryProvider,
        dataReadyProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart'
    show AppClearanceAccess;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show
        catalogFetcherProvider,
        cloudStreamCatalogProvider,
        skyStreamCatalogProvider,
        stremioAddonCatalogProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show
        extensionSchedulerProvider,
        jsPoolProvider,
        skyStreamPluginRootProvider,
        skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

import '../../integration_test/player/smoke_links.dart';
import '../../integration_test/player/smoke_sources.dart';
import '../app/support/test_cloudstream.dart' show testCloudStreamRuntime;
import '../app/support/test_js_pool.dart' show testJsPool, testSkyStreamRuntime;
import '../app/support/test_preferences.dart';
import '../support/fake_extension_http.dart';

const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// A local source plays this; these sources are not local.
final _media = Uri.parse('http://127.0.0.1:9/unused');

const _manifest = 'https://addon.invalid/manifest.json';

/// The device's own add-on, which no recipe here adds.
const _ownManifest = 'https://own.invalid/manifest.json';

const _skyRepository = 'https://sky.invalid/repo.json';
const _skyArchive = 'https://sky.invalid/dev.example.films.sky';
const _skyPackage = 'dev.example.films';

/// The other package [_skyRepository] lists, which the device has no row of
/// before a recipe adds the repository.
const _skyShows = 'dev.example.shows';

/// The device's own SkyStream repository, which no recipe here adds, and the
/// package the device installed from it.
const _ownSkyRepository = 'https://own.invalid/sky.json';
const _ownSkyPackage = 'dev.example.own';

const _csRepository = 'https://cs.invalid/repo.json';
const _csFile = 'https://cs.invalid/Films.cs3';

/// The device's own CloudStream repository, which no recipe here adds.
const _ownCsRepository = 'https://own.invalid/cs.json';

/// [_skyArchive]'s plugin: a `plugin.json` naming [_skyPackage] and a script,
/// which no runtime here runs.
final _skyArchiveBytes = ZipEncoder().encodeBytes(
  Archive()
    ..add(
      ArchiveFile.string(
        'plugin.json',
        '{"packageName": "$_skyPackage", "name": "Films", "version": 1}',
      ),
    )
    ..add(
      ArchiveFile.string(
        'plugin.js',
        'function search(query, cb) { cb({ success: true, data: [] }); }',
      ),
    ),
);

/// [_csFile]'s bytes, which open as a zip's do: the catalog stores them, and no
/// engine here loads them.
final _csFileBytes = Uint8List.fromList(utf8.encode('PK, synthetic'));

/// [FakeExtensionHttp], but that [_skyArchive] and [_csFile] answer 200 with
/// their bytes, which a string body can't carry. Every request is kept in
/// [fake]'s.
final class _Http implements ExtensionHttp {
  _Http(this.fake);

  final FakeExtensionHttp fake;

  final _bytes = <String, Uint8List>{
    _skyArchive: _skyArchiveBytes,
    _csFile: _csFileBytes,
  };

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    final bytes = _bytes['${request.url}'];
    if (bytes == null) return fake.send(request, scope: scope);
    fake.requests.add(request);
    return ExtensionHttpResponse(
      statusCode: 200,
      headers: const {
        'content-type': ['application/octet-stream'],
      },
      finalUrl: request.url,
      body: TransferableTypedData.fromList([bytes]),
      head: bytes,
    );
  }
}

/// The app's own catalogs and stores over an in-memory database, the
/// catalogs' fetches and the Stremio runtime's asking [http], and the data
/// layer ready. The app's own network client throws as it is read
/// ([_offline]): the catalogs' short codes would reach it, and nothing else
/// here does. SkyStream's and CloudStream's runtimes are closed, so a recipe
/// that reaches its wait for one ends there at once. The launch leaves
/// extensions in unless [open] is given another safe-start decision. Closed by
/// [close].
///
/// A case reads a store inside `tester.runAsync` alone: a store first read in
/// the case's fake time builds the database's shared write queue there, and
/// every extension write after it, a catalog's among them, would wait on that
/// fake time for ever.
final class _Offline {
  _Offline._(this.container, this.http, this._db, this._support);

  static Future<_Offline> open({
    SafeStartDecision decision = SafeStartDecision.normal,
  }) async {
    final http = FakeExtensionHttp()
      ..answer(
        Uri.parse(_manifest),
        '{"id": "test.skystream.switched", "name": "Switched Add-on", '
        '"version": "1.0.0", "resources": ["stream"], "types": ["movie"], '
        '"idPrefixes": ["tt"], "catalogs": []}',
      )
      ..answer(
        Uri.parse(_ownManifest),
        '{"id": "test.skystream.own", "name": "Own Add-on", '
        '"version": "1.0.0", "resources": ["stream"], "types": ["movie"], '
        '"idPrefixes": ["tt"], "catalogs": []}',
      )
      ..answer(
        Uri.parse(_skyRepository),
        '{"name": "Films Repository", "packageName": "dev.example.repo", '
        '"pluginLists": ["https://sky.invalid/plugins.json"]}',
      )
      ..answer(
        Uri.parse('https://sky.invalid/plugins.json'),
        '[{"packageName": "$_skyPackage", "name": "Films", "version": 1, '
        '"url": "$_skyArchive"}, '
        '{"packageName": "$_skyShows", "name": "Shows", "version": 1, '
        '"url": "https://sky.invalid/$_skyShows.sky"}]',
      )
      ..answer(
        Uri.parse(_ownSkyRepository),
        '{"name": "Own Repository", "packageName": "dev.example.ownrepo", '
        '"pluginLists": ["https://own.invalid/sky-plugins.json"]}',
      )
      ..answer(
        Uri.parse('https://own.invalid/sky-plugins.json'),
        '[{"packageName": "$_ownSkyPackage", "name": "Own", "version": 1, '
        '"url": "https://own.invalid/$_ownSkyPackage.sky"}]',
      )
      ..answer(
        Uri.parse(_csRepository),
        '{"name": "Films Repository", '
        '"pluginLists": ["https://cs.invalid/plugins.json"]}',
      )
      ..answer(
        Uri.parse('https://cs.invalid/plugins.json'),
        '[{"internalName": "Films", "name": "Films", "url": "$_csFile", '
        '"version": 1, "tvTypes": ["Movie"]}, '
        '{"internalName": "Shows", "name": "Shows", '
        '"url": "https://cs.invalid/Shows.cs3", "version": 1, '
        '"tvTypes": ["Movie"]}]',
      )
      ..answer(
        Uri.parse(_ownCsRepository),
        '{"name": "Own Repository", '
        '"pluginLists": ["https://own.invalid/cs-plugins.json"]}',
      )
      ..answer(
        Uri.parse('https://own.invalid/cs-plugins.json'),
        '[{"internalName": "Own", "name": "Own", '
        '"url": "https://own.invalid/Own.cs3", "version": 1, '
        '"tvTypes": ["Movie"]}]',
      );
    final support = await Directory.systemTemp.createTemp('smoke_links_');
    final db = AppDatabase.memory();
    final preferences = await testPreferences();
    final container = ProviderContainer(
      overrides: [
        deviceFactsProvider.overrideWithValue(_phone),
        appSupportDirectoryProvider.overrideWithValue(support),
        appDatabaseProvider.overrideWith((ref) => db),
        preferencesProvider.overrideWithValue(preferences),
        dataReadyProvider.overrideWith((ref) async {}),
        safeStartDecisionProvider.overrideWithValue(decision),
        // The one real client in the catalogs' reach (Ruling 2I-39).
        skyDioProvider.overrideWith((ref) => throw StateError(_offline)),
        catalogFetcherProvider.overrideWith(
          (ref) => CatalogFetcher(
            http: _Http(http),
            scheduler: ref.watch(extensionSchedulerProvider),
            clearance: const AppClearanceAccess(),
          ),
        ),
        stremioRuntimeProvider.overrideWith((ref) {
          final runtime = StremioRuntime(
            scheduler: ref.read(extensionSchedulerProvider),
            http: http,
            clearance: const AppClearanceAccess(),
            ramClass: ref.read(deviceFactsProvider).ramClass,
          );
          ref.onDispose(runtime.close);
          return runtime;
        }),
        // Closed, as on a launch that leaves extensions out: their
        // registryChanged has ended, so a recipe's wait for one to serve its
        // plugin fails at once. The pool starts no worker.
        jsPoolProvider.overrideWith((ref) => testJsPool(ref)),
        skyStreamRuntimeProvider.overrideWith((ref) {
          final runtime = testSkyStreamRuntime(ref);
          unawaited(runtime.close());
          return runtime;
        }),
        cloudStreamRuntimeProvider.overrideWith((ref) {
          final runtime = testCloudStreamRuntime(ref);
          unawaited(runtime.close());
          return runtime;
        }),
      ],
    );
    return _Offline._(container, http, db, support);
  }

  final ProviderContainer container;
  final FakeExtensionHttp http;
  final AppDatabase _db;
  final Directory _support;

  /// Every address asked for so far.
  List<String> get asked => [for (final r in http.requests) '${r.url}'];

  /// Every repository row of [system], removed or not (the store's `list`
  /// reads them all, where a catalog lists the active ones alone), each as
  /// its address and its state, and `off` when it is switched off.
  Future<List<String>> rowsIn(
    WidgetTester tester,
    ExtensionSystem system,
  ) async => [
    for (final r in (await tester.runAsync(
      () => container.read(extensionRepositoryStoreProvider).list(system),
    ))!)
      '${r.url} (${r.state}${r.enabled ? '' : ', off'})',
  ];

  /// Every plugin row of [system], sorted, each as its id and what it holds:
  /// `installed <version>`, `off` when switched off, and `pinned`.
  Future<List<String>> pluginsIn(
    WidgetTester tester,
    ExtensionSystem system,
  ) async => [
    for (final r in (await tester.runAsync(
      () => container.read(extensionPluginStoreProvider).list(system),
    ))!)
      [
        r.id.id,
        if (r.installed) 'installed ${r.installedVersion}',
        if (!r.enabled) 'off',
        if (r.pinned) 'pinned',
      ].join(' '),
  ]..sort();

  /// Where SkyStream's catalog keeps the installed [package]'s files.
  Directory folderOf(String package) => Directory(
    p.join(container.read(skyStreamPluginRootProvider).path, package),
  );

  /// Whether [close] has run.
  bool _closed = false;

  /// Disposes the container, and closes the database and deletes the
  /// temporary folder, once. Each case runs it as a tear-down, so one that
  /// fails leaves nothing behind either (Ruling 2I-39, 2I-7's n4). A
  /// tear-down runs after the case's fake time has ended.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    container.dispose();
    await _db.close();
    await _support.delete(recursive: true);
  }
}

/// A switch the device kept, named at once.
Matcher _namesTheSwitch(String message) =>
    throwsA(isA<StateError>().having((e) => e.message, 'message', message));

/// A recipe's wait for the closed runtime to serve [what], ended at once.
Matcher _closedBefore(String what) => throwsA(
  isA<StateError>().having(
    (e) => e.message,
    'message',
    'the runtime closed before $what',
  ),
);

/// SkyStream's recipe for [_skyPackage], from [_skyRepository].
const _skyFilms = SmokeSource(
  id: 'films',
  kind: SmokeKind.skystream,
  repository: _skyRepository,
  plugin: _skyPackage,
  query: 'films',
);

/// A launch after two that never finished starting, which leaves extensions
/// out, and what a recipe then says.
const _safeStart = SafeStartDecision(skipExtensions: true, failedStarts: 2);
const _leftOut =
    'earlier launches ended before first idle, so this one leaves extensions '
    'out (safe start, after 2 failed starts): nothing would serve the source';

/// What a read of the app's own network client says here.
const _offline =
    "smoke_links_test runs offline: nothing may read the app's "
    'network client';

void main() {
  // Ruling 2I-39 (2I-7's n3): the catalogs' short codes go through the app's
  // own network client (catalogShortcodesProvider), the one real client the
  // catalogs reach. Here it throws, so a later case that asked it would fail,
  // sending nothing, whatever addresses it picks.
  testWidgets("the app's own network client can't be read here: anything "
      'that asks it fails before a request leaves', (tester) async {
    final app = (await tester.runAsync(_Offline.open))!;
    addTearDown(app.close);
    expect(
      () => app.container.read(skyDioProvider),
      throwsA(predicate((Object error) => '$error'.contains(_offline))),
    );
  });

  testWidgets('a stremio add-on the device removed while it was switched off '
      'fails at once when added again, naming the switch, and is taken back, '
      "leaving no row, and the device's other add-on as it was", (
    tester,
  ) async {
    final app = (await tester.runAsync(_Offline.open))!;
    addTearDown(app.close);
    final catalog = app.container.read(stremioAddonCatalogProvider);
    final address = ExtensionIds.normalizeStremioAddress(_manifest);
    final own = ExtensionIds.normalizeStremioAddress(_ownManifest);
    await tester.runAsync(() async {
      await catalog.addRepository(_ownManifest, scope: CallScope());
      await catalog.addRepository(_manifest, scope: CallScope());
      await catalog.setEnabled(ExtensionIds.stremio(address), false);
      await catalog.removeRepository(address);
    });
    final clock = Stopwatch()..start();
    await expectLater(
      smokeLinks(
        tester,
        app.container,
        const SmokeSource(
          id: 'switched',
          kind: SmokeKind.stremio,
          manifest: _manifest,
          type: 'movie',
          imdb: 'tt0000001',
        ),
        media: _media,
      ),
      _namesTheSwitch(
        'the add-on at addon.invalid is switched off, so Stremio never serves '
        'it',
      ),
    );
    expect(clock.elapsed, lessThan(const Duration(seconds: 10)));
    expect(
      await app.rowsIn(tester, ExtensionSystem.stremio),
      ['$own (active)'],
      reason:
          'the add-on taken back with no row, removed or not, and the '
          "device's own add-on left as it was",
    );
  });

  testWidgets('a skystream plugin the device uninstalled while it was '
      'switched off fails at once, naming the switch, with nothing installed '
      'and its repository taken back with the rows its add wrote, leaving '
      "the device's own as they were", (tester) async {
    final app = (await tester.runAsync(_Offline.open))!;
    addTearDown(app.close);
    final catalog = app.container.read(skyStreamCatalogProvider);
    await tester.runAsync(() async {
      final plugins = app.container.read(extensionPluginStoreProvider);
      // The device's own repository, and a plugin it installed from it.
      await catalog.addRepository(_ownSkyRepository, scope: CallScope());
      await plugins.setInstalled(
        ExtensionIds.skyStream(_ownSkyPackage),
        version: '1',
        repositoryUrl: _ownSkyRepository,
      );
      // The row an uninstall leaves, its switch kept: made here by switching
      // the plugin off before any install, as a choice can precede one.
      await catalog.setEnabled(ExtensionIds.skyStream(_skyPackage), false);
    });
    await expectLater(
      smokeLinks(tester, app.container, _skyFilms, media: _media),
      _namesTheSwitch(
        '$_skyPackage is switched off, so SkyStream never serves it',
      ),
    );
    expect(app.asked, isNot(contains(_skyArchive)));
    expect(
      await app.rowsIn(tester, ExtensionSystem.skystream),
      ['$_ownSkyRepository (active)'],
      reason:
          'its repository taken back with no row, removed or not, and the '
          "device's own left as it was",
    );
    expect(
      await app.pluginsIn(tester, ExtensionSystem.skystream),
      ['$_skyPackage off', '$_ownSkyPackage installed 1'],
      reason:
          "the seen row the add wrote for $_skyShows taken back, the device's "
          'switched-off row and its install kept',
    );
  });

  testWidgets('a cloudstream plugin the device uninstalled while it was '
      'switched off fails at once, naming the switch, with nothing installed '
      'and its repository taken back with the rows its add wrote, leaving '
      "the device's own as they were", (tester) async {
    final app = (await tester.runAsync(_Offline.open))!;
    addTearDown(app.close);
    final catalog = app.container.read(cloudStreamCatalogProvider);
    final films = ExtensionIds.cloudStream(_csRepository, 'Films');
    final own = ExtensionIds.cloudStream(_ownCsRepository, 'Own');
    await tester.runAsync(() async {
      final plugins = app.container.read(extensionPluginStoreProvider);
      // The device's own repository, and a plugin it installed from it.
      await catalog.addRepository(_ownCsRepository, scope: CallScope());
      await plugins.setInstalled(
        own,
        version: '1',
        repositoryUrl: _ownCsRepository,
      );
      await catalog.setEnabled(films, false);
    });
    await expectLater(
      smokeLinks(
        tester,
        app.container,
        const SmokeSource(
          id: 'films',
          kind: SmokeKind.cloudstream,
          repository: _csRepository,
          plugin: 'Films',
          query: 'films',
        ),
        media: _media,
      ),
      _namesTheSwitch('Films is switched off, so CloudStream never serves it'),
    );
    expect(app.asked, isNot(contains(_csFile)));
    expect(
      await app.rowsIn(tester, ExtensionSystem.cloudstream),
      ['$_ownCsRepository (active)'],
      reason:
          'ensureInstalled takes back what it added (CloudStreamChanges.undo) '
          "with no row, removed or not, and leaves the device's own as it was",
    );
    expect(
      await app.pluginsIn(tester, ExtensionSystem.cloudstream),
      ['${films.id} off', '${own.id} installed 1']..sort(),
      reason:
          "the seen row the add wrote for Shows taken back, the device's "
          'switched-off row and its install kept',
    );
  });

  // Ruling 2K-33: what a recipe found on the device is never taken back.
  testWidgets('a stremio add-on the device has, switched off, fails at once, '
      'naming the switch, and keeps its row as it was', (tester) async {
    final app = (await tester.runAsync(_Offline.open))!;
    addTearDown(app.close);
    final catalog = app.container.read(stremioAddonCatalogProvider);
    final address = ExtensionIds.normalizeStremioAddress(_manifest);
    await tester.runAsync(() async {
      await catalog.addRepository(_manifest, scope: CallScope());
      await catalog.setEnabled(ExtensionIds.stremio(address), false);
    });
    await expectLater(
      smokeLinks(
        tester,
        app.container,
        const SmokeSource(
          id: 'switched',
          kind: SmokeKind.stremio,
          manifest: _manifest,
          type: 'movie',
          imdb: 'tt0000001',
        ),
        media: _media,
      ),
      _namesTheSwitch(
        'the add-on at addon.invalid is switched off, so Stremio never serves '
        'it',
      ),
    );
    expect(await app.rowsIn(tester, ExtensionSystem.stremio), [
      '$address (active, off)',
    ], reason: 'the recipe found it active, and added nothing to take back');
  });

  testWidgets('a skystream plugin the device has installed is left installed '
      'when its recipe fails, its repository and rows as they were', (
    tester,
  ) async {
    final app = (await tester.runAsync(_Offline.open))!;
    addTearDown(app.close);
    final catalog = app.container.read(skyStreamCatalogProvider);
    await tester.runAsync(() async {
      final plugins = app.container.read(extensionPluginStoreProvider);
      await catalog.addRepository(_skyRepository, scope: CallScope());
      await plugins.setInstalled(
        ExtensionIds.skyStream(_skyPackage),
        version: '1',
        repositoryUrl: _skyRepository,
      );
    });
    await expectLater(
      smokeLinks(tester, app.container, _skyFilms, media: _media),
      _closedBefore('$_skyPackage to be served'),
    );
    expect(
      app.asked,
      isNot(contains(_skyArchive)),
      reason: 'installed already, so not installed again',
    );
    expect(await app.rowsIn(tester, ExtensionSystem.skystream), [
      '$_skyRepository (active)',
    ]);
    expect(await app.pluginsIn(tester, ExtensionSystem.skystream), [
      '$_skyPackage installed 1',
      _skyShows,
    ], reason: "the device's install, and the seen row its own add wrote");
  });

  testWidgets('a skystream plugin a recipe installs over a row the device '
      'kept is uninstalled again when the recipe fails, its files gone and '
      'its row kept', (tester) async {
    final app = (await tester.runAsync(_Offline.open))!;
    addTearDown(app.close);
    // The device's row: switched on and pinned, and not installed.
    await tester.runAsync(
      () => app.container
          .read(extensionPluginStoreProvider)
          .setPinned(ExtensionIds.skyStream(_skyPackage), true),
    );
    await expectLater(
      smokeLinks(tester, app.container, _skyFilms, media: _media),
      _closedBefore('$_skyPackage to be served'),
    );
    expect(app.asked, contains(_skyArchive), reason: 'the recipe installed it');
    expect(
      app.folderOf(_skyPackage).existsSync(),
      isFalse,
      reason: 'uninstalled again, its files gone',
    );
    expect(await app.rowsIn(tester, ExtensionSystem.skystream), isEmpty);
    expect(
      await app.pluginsIn(tester, ExtensionSystem.skystream),
      ['$_skyPackage pinned'],
      reason:
          "the device's row kept, uninstalled, with its pin; the seen row the "
          'add wrote for $_skyShows taken back',
    );
  });

  testWidgets('a cloudstream plugin ensureInstalled installs over a row the '
      'device kept is uninstalled again when it fails, its row kept', (
    tester,
  ) async {
    final app = (await tester.runAsync(_Offline.open))!;
    addTearDown(app.close);
    final films = ExtensionIds.cloudStream(_csRepository, 'Films');
    // The device's row: switched on and pinned, and not installed.
    await tester.runAsync(
      () => app.container
          .read(extensionPluginStoreProvider)
          .setPinned(films, true),
    );
    await expectLater(
      smokeLinks(
        tester,
        app.container,
        const SmokeSource(
          id: 'films',
          kind: SmokeKind.cloudstream,
          repository: _csRepository,
          plugin: 'Films',
          query: 'films',
        ),
        media: _media,
      ),
      _closedBefore('Films to be served'),
    );
    expect(
      app.asked,
      contains(_csFile),
      reason: 'ensureInstalled installed it',
    );
    expect(await app.rowsIn(tester, ExtensionSystem.cloudstream), isEmpty);
    expect(
      await app.pluginsIn(tester, ExtensionSystem.cloudstream),
      ['${films.id} pinned'],
      reason:
          "the device's row kept, uninstalled, with its pin; the seen row the "
          'add wrote for Shows taken back',
    );
  });

  // Ruling 2I-50: a launch that leaves extensions out (safe start) registers
  // nothing, and every call on its runtimes ends cancelled, as the exit's iOS
  // QoE met it after two quick rows. What the case pins: the local recipes
  // fail at once, naming safe start, ask nothing and write no row (Ruling
  // 2K-29 (4)).
  testWidgets('on a launch that leaves extensions out, the local skystream '
      'and stremio recipes fail at once, naming safe start, and write '
      'nothing', (tester) async {
    final local = parseSmokeSources(const [
      {'id': 'skystream-local', 'kind': 'skystream', 'repository': 'local'},
      {'id': 'stremio-local', 'kind': 'stremio', 'manifest': 'local'},
    ]).sources;
    expect(
      [for (final source in local) source.kind],
      [SmokeKind.skystream, SmokeKind.stremio],
    );
    for (final source in local) {
      final app = (await tester.runAsync(
        () => _Offline.open(decision: _safeStart),
      ))!;
      addTearDown(app.close);
      await expectLater(
        smokeLinks(tester, app.container, source, media: _media),
        throwsA(
          isA<StateError>().having((e) => e.message, 'message', _leftOut),
        ),
        reason: source.id,
      );
      expect(app.asked, isEmpty, reason: source.id);
      final rows = await tester.runAsync(() async {
        final repositories = app.container.read(
          extensionRepositoryStoreProvider,
        );
        final plugins = app.container.read(extensionPluginStoreProvider);
        return [
          for (final system in [
            ExtensionSystem.skystream,
            ExtensionSystem.stremio,
          ]) ...[
            ...await repositories.list(system),
            ...await plugins.list(system),
          ],
        ];
      });
      expect(rows, isEmpty, reason: source.id);
      // Before the next source's app: one database open at a time. The
      // tear-down stays for a case that fails first, and closes once.
      await tester.runAsync(app.close);
    }
  });
}
