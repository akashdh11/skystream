// Plan 2J (Task 2J-5; Rulings 2J-4, 2J-6, 2J-19, and 2J-23's M4, M5, M10 and
// M16): the searchable-providers view, which the search fan-out and the title
// page read. It lists every provider a person can search, in section order:
// by system, then repository position, then plugin order, then the plugin's
// own. Each is ready, pending or failed, from the rows, CloudStream's switch
// and the runtimes' lists.
//
// - searchableProvidersOf runs over hand-made inputs.
// - The provider runs over real runtimes from the root's rigs, since every
//   runtime is a final class: SkyStream's on testJsPool, CloudStream's over
//   FakeCs3Engine, Stremio's over FakeExtensionHttp. The stores are the real
//   ones over a database in memory, and the preferences are in memory too.
//   No plugin code runs: a register evaluates nothing, and a dynamic
//   plugin's list comes from the runtime's cache. An ask the cache can't
//   answer fails at the pool, whose stores no test reaches.
//
// Every address is synthetic.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert' show jsonEncode;

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider, jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/common/extensions/provider_kinds.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/home/home_providers.dart' show homeProvidersOf;

import '../../app/support/held_failure_store.dart';
import '../../app/support/test_cloudstream.dart';
import '../../app/support/test_js_pool.dart';
import '../../app/support/test_preferences.dart';
import '../../support/fake_cs3_engine.dart';
import '../../support/fake_extension_http.dart';
import '../../support/no_stream_addresses.dart';
import '../../support/search_fakes.dart' show nuvioEntry;

const _sky = ExtensionSystem.skystream;
const _cs = ExtensionSystem.cloudstream;
const _st = ExtensionSystem.stremio;

const _ready = SearchableState.ready;
const _pending = SearchableState.pending;
const _failed = SearchableState.failed;

/// The SkyStream plugin [packageName].
ExtensionId _skyId(String packageName) => ExtensionId(_sky, packageName);

/// The CloudStream plugin [name] of the test repository.
ExtensionId _csId(String name) => ExtensionId(_cs, 'a1b2c3d4e5/$name');

/// The Stremio add-on at [url].
ExtensionId _addonId(String url) => ExtensionIds.stremio(url);

/// An add-on whose address holds the person's key (Review Focus 5).
const _keyed = 'https://h.test/k3y/manifest.json';

/// A plugin row, installed and switched on unless told otherwise.
ExtensionPluginRecord _row(
  ExtensionId id, {
  String? name,
  String? repository,
  bool installed = true,
  bool enabled = true,
}) => ExtensionPluginRecord(
  id: id,
  name: name,
  repositoryUrl: repository,
  installedVersion: installed ? '1' : null,
  enabled: enabled,
);

/// A repository row of [system], active unless told otherwise.
ExtensionRepository _repository(
  ExtensionSystem system,
  String url, {
  int position = 0,
  String kind = ExtensionRepository.repositoryKind,
  String state = ExtensionRepository.activeState,
  bool enabled = true,
  String? name,
}) => ExtensionRepository(
  system: system,
  url: url,
  kind: kind,
  state: state,
  name: name,
  position: position,
  enabled: enabled,
  addedAt: DateTime.utc(2026, 11, 19),
);

/// A Stremio add-on row.
ExtensionRepository _addonRow(
  String url, {
  int position = 0,
  bool enabled = true,
  String state = ExtensionRepository.activeState,
  String? name,
}) => _repository(
  _st,
  url,
  position: position,
  kind: ExtensionRepository.addonKind,
  state: state,
  enabled: enabled,
  name: name,
);

/// A registered SkyStream plugin that serves its base provider alone.
SkyStreamRegistered _single(String packageName, {String? name}) =>
    SkyStreamRegistered(
      plugin: _skyId(packageName),
      name: name ?? packageName,
      registration: 1,
      providers: [
        SkyStreamServed(
          namespace: SkyStreamRuntime.baseNamespaceOf(packageName),
          name: name ?? packageName,
        ),
      ],
    );

/// A registered SkyStream plugin that serves the sub-providers [subs], each
/// `(id, name)`, in that order.
SkyStreamRegistered _withSubs(
  String packageName,
  List<(String, String)> subs,
) => SkyStreamRegistered(
  plugin: _skyId(packageName),
  name: packageName,
  registration: 1,
  providers: [
    for (final (id, name) in subs)
      SkyStreamServed(
        namespace: SkyStreamRuntime.subNamespaceOf(packageName, id),
        name: name,
        subId: id,
      ),
  ],
);

/// A registered add-on at [url], named [name] by its manifest.
StremioAddon _addon(String url, String name, {bool enabled = true}) =>
    StremioAddon(
      id: _addonId(url),
      manifestUrl: StremioAddress.normalize(url),
      manifest: StremioManifest(name: name),
      enabled: enabled,
    );

/// A catalog that takes a search.
const _searchCatalog = StremioCatalog(
  type: 'movie',
  id: 'search',
  name: 'Search',
  extras: [StremioCatalogExtra(name: 'search')],
);

/// [view]'s entries as `(id, state)`, in its order.
List<(String, SearchableState)> _entries(SearchableProviders view) => [
  for (final entry in view.providers) (entry.id, entry.state),
];

/// The kinds of each of [view]'s entries, by its id.
Map<String, Set<ProviderKind>> _kinds(SearchableProviders view) => {
  for (final entry in view.providers) entry.id: entry.kinds,
};

/// Whether [view]'s entries are [want], in that order.
bool _is(SearchableProviders view, List<(String, SearchableState)> want) =>
    listEquals(_entries(view), want);

// -- The provider's rig -------------------------------------------------------

/// A phone with 4 GB: the middle class.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// Where the CloudStream plugins of these tests would be; nothing reads it.
const _csRoot = '/data/support/extensions/cloudstream';

/// The plugins' storage over the test's database, which counts and can hold
/// each read of a dynamic plugin's providers list. Each read is one ask of
/// the list: `SkyStreamRuntime.providersOf` reads its cache first.
final class _ListCache extends ExtensionDataStore {
  _ListCache(super.db);

  /// The package of each read of a providers list, in order.
  final asked = <String>[];

  /// While set, the reads wait for it.
  Completer<void>? hold;

  @override
  Future<String?> get(String key) async {
    const suffix = ':$kSkyStreamProvidersKey';
    if (key.endsWith(suffix)) {
      asked.add(key.substring(0, key.length - suffix.length));
      await hold?.future;
    }
    return super.get(key);
  }
}

/// One test's app: the container over the real stores and the rigs'
/// runtimes, and every view the provider gave.
final class _App {
  _App(
    this.container,
    this.prefs,
    this.cache, {
    required Future<void> Function() close,
  }) : _close = close;

  final ProviderContainer container;
  final Preferences prefs;
  final _ListCache cache;
  final Future<void> Function() _close;

  /// Disposes the container and closes its database, once: before a case
  /// builds another app, so that no two databases are open at once (drift's
  /// warning; the 3G-4 review's M2). The test's end closes it otherwise.
  Future<void> close() => _close();

  /// Each value the provider gave, in order.
  final views = <SearchableProviders>[];

  /// Each error the provider gave, in order.
  final errors = <Object>[];

  /// The reader of the view, as a screen that shows it is: [leave] ends it.
  ProviderSubscription<AsyncValue<SearchableProviders>>? _reader;

  /// Starts reading the view, as a screen that shows it does.
  void listen() {
    _reader = container.listen(searchableProvidersProvider, (_, next) {
      switch (next) {
        case AsyncData(:final value):
          views.add(value);
        case AsyncError(:final error):
          errors.add(error);
        default:
      }
    }, fireImmediately: true);
  }

  /// Stops reading the view, as the last screen that shows it going does.
  void leave() {
    _reader?.close();
    _reader = null;
  }

  ExtensionPluginStore get plugins =>
      container.read(extensionPluginStoreProvider);
  ExtensionRepositoryStore get repositories =>
      container.read(extensionRepositoryStoreProvider);
  ExtensionFailureStore get failures =>
      container.read(extensionFailureStoreProvider);
  SkyStreamRuntime get skyStream => container.read(skyStreamRuntimeProvider);
  CloudStreamRuntime get cloudStream =>
      container.read(cloudStreamRuntimeProvider);
  StremioRuntime get stremio => container.read(stremioRuntimeProvider);
  NuvioRuntime get nuvio => container.read(nuvioRuntimeProvider);

  /// Installs the SkyStream plugin [packageName]'s row, from [repository].
  Future<void> installSky(String packageName, {String? repository}) =>
      plugins.setInstalled(
        _skyId(packageName),
        version: '1',
        name: packageName,
        repositoryUrl: repository,
      );

  /// Installs the CloudStream plugin [name]'s row, from [repository].
  Future<void> installCs(String name, {String? repository}) =>
      plugins.setInstalled(
        _csId(name),
        version: '1',
        name: name,
        repositoryUrl: repository,
      );

  /// Waits, in real time, until the last view passes [test], 10 s at most,
  /// and gives it.
  Future<SearchableProviders> until(
    bool Function(SearchableProviders view) test,
  ) async {
    final watch = Stopwatch()..start();
    while (views.isEmpty || !test(views.last)) {
      if (watch.elapsed > const Duration(seconds: 10)) {
        fail('the view never came; the last was ${views.lastOrNull}');
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return views.last;
  }
}

/// Gives what is in flight the time to land.
Future<void> _settled() =>
    Future<void>.delayed(const Duration(milliseconds: 150));

/// A container over a database in memory, fresh preferences, the safe-start
/// [decision], and the rigs' runtimes, with a listener of the view.
///
/// - SkyStream's runtime is on [testJsPool], as `testSkyStreamRuntime`'s is,
///   with its providers lists kept in the test's database ([_ListCache]).
/// - CloudStream's is [testCloudStreamRuntime] over a [FakeCs3Engine].
/// - Stremio's asks a [FakeExtensionHttp].
/// - Nuvio's is [testNuvioRuntime], with no repository until a test hands
///   it one.
///
/// [seed] writes to the database before anything is built, and [prefs] are
/// the stored preferences. While [broken] holds a system, its runtime's
/// provider throws as it builds, as one that cannot be built does.
/// [failures], when given, makes the failure store. Disposed, and the
/// database closed, after the test, unless closed before ([_App.close]).
Future<_App> _app({
  SafeStartDecision decision = SafeStartDecision.normal,
  Future<void> Function(AppDatabase db)? seed,
  Set<ExtensionSystem> broken = const {},
  Map<String, Object> prefs = const {},
  ExtensionFailureStore Function(AppDatabase db)? failures,
  QueryInterceptor? database,
}) async {
  final preferences = await testPreferences(prefs);
  final engine = FakeCs3Engine();
  addTearDown(engine.close);
  final db = database == null
      ? AppDatabase.memory()
      : AppDatabase(NativeDatabase.memory().interceptWith(database));
  ProviderContainer? made;
  var closed = false;
  Future<void> close() async {
    if (closed) return;
    closed = true;
    made?.dispose();
    await db.close();
  }

  addTearDown(close);
  await seed?.call(db);
  final cache = _ListCache(db);
  final container = made = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      preferencesProvider.overrideWithValue(preferences),
      if (failures != null)
        extensionFailureStoreProvider.overrideWithValue(failures(db)),
      safeStartDecisionProvider.overrideWithValue(decision),
      deviceFactsProvider.overrideWithValue(_phone),
      jsPoolProvider.overrideWith(testJsPool),
      skyStreamRuntimeProvider.overrideWith((ref) {
        if (broken.contains(_sky)) throw StateError('no runtime at /secret');
        final runtime = SkyStreamRuntime(
          pool: ref.watch(jsPoolProvider),
          data: cache,
          addresses: NoStreamAddresses(),
          clearance: const AppClearanceAccess(),
        );
        ref.onDispose(() => unawaited(runtime.close()));
        return runtime;
      }),
      cloudStreamRuntimeProvider.overrideWith((ref) {
        if (broken.contains(_cs)) throw StateError('no runtime at /secret');
        return testCloudStreamRuntime(
          ref,
          startEngine: () => Cs3Client.start(dataDir: '$_csRoot/engine'),
        );
      }),
      stremioRuntimeProvider.overrideWith((ref) {
        if (broken.contains(_st)) throw StateError('no runtime at /secret');
        final runtime = StremioRuntime(
          scheduler: ref.read(extensionSchedulerProvider),
          http: FakeExtensionHttp(),
          clearance: const AppClearanceAccess(),
          ramClass: ref.read(deviceFactsProvider).ramClass,
        );
        ref.onDispose(() => unawaited(runtime.close()));
        return runtime;
      }),
      nuvioRuntimeProvider.overrideWith((ref) {
        if (broken.contains(ExtensionSystem.nuvio)) {
          throw StateError('no runtime at /secret');
        }
        return testNuvioRuntime(ref);
      }),
    ],
  );
  return _App(container, preferences, cache, close: close)..listen();
}

/// Holds back what is switched off, as a slow disk does, until [release]: the
/// read of `ExtensionDataStore.providersOff`, the one that looks for a mark in
/// the keys.
final class _HeldSwitches extends QueryInterceptor {
  final _asked = Completer<void>();
  final _released = Completer<void>();

  /// Completes when the read has been asked for.
  Future<void> get asked => _asked.future;

  void release() => _released.complete();

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (statement.contains('instr')) {
      if (!_asked.isCompleted) _asked.complete();
      await _released.future;
    }
    return super.runSelect(executor, statement, args);
  }
}

/// A one-provider SkyStream plugin [packageName] at [version], its code a
/// script string, whose manifest [declares] this besides its names.
SkyStreamPluginSource _source(
  String packageName, {
  int version = 1,
  Map<String, Object?> declares = const {},
}) => SkyStreamPluginSource(
  packageName: packageName,
  version: version,
  manifest: {'packageName': packageName, 'name': packageName, ...declares},
  script: 'function search(q, cb) { cb({ success: true, data: [] }); }',
);

/// A dynamic SkyStream plugin [packageName] (`"providers": []`) at
/// [version], its code a script string, whose manifest [declares] this too.
SkyStreamPluginSource _dynamic(
  String packageName, {
  int version = 1,
  Map<String, Object?> declares = const {},
}) => SkyStreamPluginSource(
  packageName: packageName,
  version: version,
  manifest: {
    'packageName': packageName,
    'name': packageName,
    'providers': const <Object?>[],
    ...declares,
  },
  script: 'function getProviders(cb) { cb({ success: true, data: [] }); }',
);

/// The CloudStream plugin [name], as an install registers it: its details
/// name no provider yet, unless [providers] are given, each of [types].
CloudStreamPluginSource _csSource(
  String name, {
  List<String> providers = const [],
  List<String> types = const [],
}) => CloudStreamPluginSource(
  id: _csId(name),
  name: name,
  version: '1',
  repositoryUrl: 'https://repo.test/plugins.json',
  filePath: '$_csRoot/plugins/a1b2c3d4e5/$name.cs3',
  providers: [
    for (final provider in providers)
      CloudStreamProviderInfo(name: provider, types: types),
  ],
);

/// A Stremio manifest with a catalog that takes a search, as a listing.
String _searchableListing(String name) => jsonEncode({
  'id': 'test.${name.toLowerCase()}',
  'name': name,
  'version': '1.0.0',
  'resources': ['catalog', 'stream'],
  'types': ['movie'],
  'catalogs': [
    {
      'type': 'movie',
      'id': 'search',
      'name': 'Search',
      'extra': [
        {'name': 'search', 'isRequired': true},
      ],
    },
  ],
});

/// The add-ons of [urls], as Stremio's join makes them of its rows, each
/// switched on with a manifest that takes a search.
Future<List<StremioAddon>> _searchableAddons(List<String> urls) =>
    StremioAddon.readAll([
      for (final (i, url) in urls.indexed)
        (url: url, enabled: true, listing: _searchableListing('Add-on $i')),
    ]);

/// A Nuvio repository of the test's.
const _nuvioRepository = 'https://nuvio.test/manifest.json';

/// [_nuvioRepository]'s manifest: one scraper, active on the rig's platform
/// unless Nuvio's switch or the person's choice turns it off.
final _nuvioManifest = NuvioManifest.parse({
  'name': 'Repo',
  'version': '1.0.0',
  'scrapers': [
    {'id': 's1', 'name': 'S1', 'version': '1.0.0', 'filename': 's1.js'},
  ],
}, repositoryUrl: _nuvioRepository)!;

/// Hands [_nuvioRepository] to [app]'s Nuvio runtime, as start-up does: one
/// active scraper.
void _activateNuvio(_App app) => app.nuvio.setRepositories([
  NuvioRepository(manifestUrl: _nuvioRepository, manifest: _nuvioManifest),
]);

void main() {
  group('searchableProvidersOf', () {
    test(
      "a registered plugin's providers are ready, base or each sub-provider",
      () {
        final view = searchableProvidersOf(
          SearchableInputs(
            skyStreamPlugins: [
              _row(_skyId('com.a'), name: 'A row'),
              _row(_skyId('com.b'), name: 'B row'),
            ],
            skyStreamRegistered: [
              _single('com.a', name: 'Alpha'),
              _withSubs('com.b', [('x', 'Ex'), ('y', 'Why')]),
            ],
            cloudStreamPlugins: [_row(_csId('Gamma'))],
            cloudStreamProviders: [
              (plugin: _csId('Gamma'), name: 'Gamma One'),
              (plugin: _csId('Gamma'), name: 'Gamma/Two'),
            ],
          ),
        );
        expect(view.providers, [
          SearchableProvider(
            id: 'skystream:com.a',
            system: _sky,
            plugin: _skyId('com.a'),
            name: 'Alpha',
            state: _ready,
          ),
          SearchableProvider(
            id: 'skystream:com.b::x',
            system: _sky,
            plugin: _skyId('com.b'),
            provider: 'x',
            name: 'Ex',
            pluginName: 'com.b',
            state: _ready,
          ),
          SearchableProvider(
            id: 'skystream:com.b::y',
            system: _sky,
            plugin: _skyId('com.b'),
            provider: 'y',
            name: 'Why',
            pluginName: 'com.b',
            state: _ready,
          ),
          SearchableProvider(
            id: 'cs3:a1b2c3d4e5/Gamma/Gamma One',
            system: _cs,
            plugin: _csId('Gamma'),
            provider: 'Gamma One',
            name: 'Gamma One',
            pluginName: 'Gamma',
            state: _ready,
          ),
          SearchableProvider(
            id: 'cs3:a1b2c3d4e5/Gamma/Gamma/Two',
            system: _cs,
            plugin: _csId('Gamma'),
            provider: 'Gamma/Two',
            name: 'Gamma/Two',
            pluginName: 'Gamma',
            state: _ready,
          ),
        ]);
        expect(view.isEmpty, isFalse);
        expect(view.safeStart, isFalse);
        expect(view.stremioPending, isFalse);

        // The title page finds each by its plugin and provider; the base
        // provider is the plugin-wide entry.
        expect(view.entryFor(_skyId('com.a')), same(view.providers[0]));
        expect(
          view.entryFor(_skyId('com.b'), provider: 'y'),
          same(view.providers[2]),
        );
        expect(
          view.entryFor(_csId('Gamma'), provider: 'Gamma/Two'),
          same(view.providers[4]),
        );
        expect(
          view.entryFor(_skyId('com.b')),
          isNull,
          reason: 'it serves no base provider',
        );
        expect(view.entryFor(_skyId('com.b'), provider: 'z'), isNull);
        expect(view.entryFor(_skyId('com.c')), isNull);
      },
    );

    test('an installed, switched-on row with nothing registered is pending; '
        'with a load row, failed', () {
      final view = searchableProvidersOf(
        SearchableInputs(
          skyStreamPlugins: [
            _row(_skyId('com.a'), name: 'A'),
            _row(_skyId('com.b')),
          ],
          cloudStreamPlugins: [
            _row(_csId('Alpha'), name: 'Alpha'),
            _row(_csId('Beta')),
          ],
          loadFailed: {_skyId('com.b'), _csId('Beta')},
        ),
      );
      expect(view.providers, [
        SearchableProvider(
          id: 'skystream:com.a',
          system: _sky,
          plugin: _skyId('com.a'),
          name: 'A',
          state: _pending,
        ),
        SearchableProvider(
          id: 'skystream:com.b',
          system: _sky,
          plugin: _skyId('com.b'),
          name: 'com.b',
          state: _failed,
        ),
        SearchableProvider(
          id: 'cloudstream:a1b2c3d4e5/Alpha',
          system: _cs,
          plugin: _csId('Alpha'),
          name: 'Alpha',
          state: _pending,
        ),
        SearchableProvider(
          id: 'cloudstream:a1b2c3d4e5/Beta',
          system: _cs,
          plugin: _csId('Beta'),
          name: 'Beta',
          state: _failed,
        ),
      ]);
      // A title waits on its plugin's one entry, whatever its provider.
      expect(
        view.entryFor(_skyId('com.a'), provider: 'x'),
        same(view.providers[0]),
      );
      expect(
        view.entryFor(_csId('Beta'), provider: 'Beta'),
        same(view.providers[3]),
      );
    });

    test('a registered plugin with an old load row is ready', () {
      final view = searchableProvidersOf(
        SearchableInputs(
          skyStreamPlugins: [_row(_skyId('com.a'))],
          skyStreamRegistered: [_single('com.a')],
          cloudStreamPlugins: [_row(_csId('Alpha'))],
          cloudStreamProviders: [(plugin: _csId('Alpha'), name: 'Alpha')],
          loadFailed: {_skyId('com.a'), _csId('Alpha')},
        ),
      );
      expect(_entries(view), [
        ('skystream:com.a', _ready),
        ('cs3:a1b2c3d4e5/Alpha/Alpha', _ready),
      ]);
    });

    test('a switched-off plugin, an uninstalled row and CloudStream switched '
        'off list nothing', () {
      SearchableProviders viewWith({required bool cloudStreamOn}) =>
          searchableProvidersOf(
            SearchableInputs(
              skyStreamPlugins: [
                _row(_skyId('com.gone'), installed: false),
                _row(_skyId('com.off'), enabled: false),
                _row(_skyId('com.on')),
              ],
              // Each still registered: the join has not caught up.
              skyStreamRegistered: [
                _single('com.gone'),
                _single('com.off'),
                _single('com.on'),
              ],
              loadFailed: {_skyId('com.gone'), _skyId('com.off')},
              cloudStreamOn: cloudStreamOn,
              cloudStreamPlugins: [
                _row(_csId('Alpha')),
                _row(_csId('Off'), enabled: false),
              ],
              cloudStreamProviders: [
                (plugin: _csId('Alpha'), name: 'Alpha'),
                (plugin: _csId('Off'), name: 'Off'),
              ],
            ),
          );
      expect(_entries(viewWith(cloudStreamOn: false)), [
        ('skystream:com.on', _ready),
      ]);
      expect(_entries(viewWith(cloudStreamOn: true)), [
        ('skystream:com.on', _ready),
        ('cs3:a1b2c3d4e5/Alpha/Alpha', _ready),
      ]);
    });

    test('the order: system, then repository position, then plugin order, '
        "then the plugin's own; no repository goes last", () {
      const r1 = 'https://r1.test/repo.json';
      const r2 = 'https://r2.test/repo.json';
      const removed = 'https://r0.test/repo.json';
      const c1 = 'https://c1.test/plugins.json';
      const c2 = 'https://c2.test/plugins.json';
      const s1 = 'https://s1.test/manifest.json';
      const s2 = 'https://s2.test/manifest.json';
      final view = searchableProvidersOf(
        SearchableInputs(
          // Each system's rows in the stores' orders: repositories by
          // position, plugins by name ignoring case, then id.
          skyStreamRepositories: [
            _repository(_sky, removed, state: ExtensionRepository.removedState),
            _repository(_sky, r1),
            _repository(_sky, r2, position: 1),
          ],
          skyStreamPlugins: [
            _row(_skyId('com.alpha'), name: 'alpha', repository: r2),
            _row(_skyId('com.beta'), name: 'Beta', repository: r1),
            _row(_skyId('com.delta'), name: 'delta', repository: r1),
            _row(_skyId('com.echo'), name: 'echo', repository: removed),
            _row(_skyId('com.gamma'), name: 'gamma'),
          ],
          skyStreamRegistered: [
            _single('com.alpha'),
            _withSubs('com.beta', [('z', 'Zed'), ('a', 'Ay')]),
            _single('com.delta'),
            _single('com.echo'),
            _single('com.gamma'),
          ],
          cloudStreamRepositories: [
            _repository(_cs, c1),
            _repository(_cs, c2, position: 1),
          ],
          cloudStreamPlugins: [
            _row(_csId('Alpha'), repository: c2),
            _row(_csId('Beta'), repository: c1),
            _row(_csId('Gamma')),
          ],
          cloudStreamProviders: [
            (plugin: _csId('Alpha'), name: 'Alpha'),
            (plugin: _csId('Beta'), name: 'Beta 2'),
            (plugin: _csId('Beta'), name: 'Beta 1'),
          ],
          stremioRepositories: [_addonRow(s1), _addonRow(s2, position: 1)],
          stremioAddons: [_addon(s1, 'S1'), _addon(s2, 'S2')],
          stremioSearchCatalogs: [
            (_addon(s1, 'S1'), _searchCatalog),
            (_addon(s2, 'S2'), _searchCatalog),
          ],
        ),
      );
      expect(_entries(view), [
        ('skystream:com.beta::z', _ready),
        ('skystream:com.beta::a', _ready),
        ('skystream:com.delta', _ready),
        ('skystream:com.alpha', _ready),
        ('skystream:com.echo', _ready),
        ('skystream:com.gamma', _ready),
        ('cs3:a1b2c3d4e5/Beta/Beta 2', _ready),
        ('cs3:a1b2c3d4e5/Beta/Beta 1', _ready),
        ('cs3:a1b2c3d4e5/Alpha/Alpha', _ready),
        ('cloudstream:a1b2c3d4e5/Gamma', _pending),
        ('stremio:${stremioAddonRef(_addonId(s1))}', _ready),
        ('stremio:${stremioAddonRef(_addonId(s2))}', _ready),
      ]);
    });

    test(
      'Stremio lists its searchable add-ons in row order, and pending rows not '
      "yet registered; Cinemeta's fallback stands alone when no add-on has a "
      'search catalog',
      () {
        const a = 'https://a.test/manifest.json';
        const c = 'https://c.test/manifest.json';
        const d = 'https://d.test/manifest.json';
        const e = 'https://e.test/manifest.json';
        const f = 'https://f.test/manifest.json';
        const g = 'https://g.test/manifest.json';
        final view = searchableProvidersOf(
          SearchableInputs(
            stremioRepositories: [
              _addonRow(a),
              _addonRow(_keyed, position: 1),
              _addonRow(c, position: 2),
              _addonRow(d, position: 3, enabled: false),
              _addonRow(e, position: 4),
              _addonRow(
                f,
                position: 5,
                state: ExtensionRepository.removedState,
              ),
              _addonRow(g, position: 6, name: 'Gee'),
            ],
            // C has no search catalog; D was handed over before its switch
            // went off; G was handed over before its switch came on.
            stremioAddons: [
              _addon(a, 'Add-on A'),
              _addon(c, 'Add-on C'),
              _addon(d, 'Add-on D'),
              _addon(e, 'Add-on E'),
              _addon(g, 'Add-on G', enabled: false),
            ],
            stremioSearchCatalogs: [
              (_addon(a, 'Add-on A'), _searchCatalog),
              (_addon(d, 'Add-on D'), _searchCatalog),
              (_addon(e, 'Add-on E'), _searchCatalog),
              (_addon(a, 'Add-on A'), _searchCatalog),
            ],
          ),
        );
        expect(view.providers, [
          SearchableProvider(
            id: 'stremio:${stremioAddonRef(_addonId(a))}',
            system: _st,
            plugin: _addonId(a),
            name: 'Add-on A',
            state: _ready,
          ),
          SearchableProvider(
            id: 'stremio:${stremioAddonRef(_addonId(_keyed))}',
            system: _st,
            plugin: _addonId(_keyed),
            name: 'h.test',
            state: _pending,
          ),
          SearchableProvider(
            id: 'stremio:${stremioAddonRef(_addonId(e))}',
            system: _st,
            plugin: _addonId(e),
            name: 'Add-on E',
            state: _ready,
          ),
          SearchableProvider(
            id: 'stremio:${stremioAddonRef(_addonId(g))}',
            system: _st,
            plugin: _addonId(g),
            name: 'Gee',
            state: _pending,
          ),
        ]);
        expect(view.stremioPending, isTrue);
        expect(view.entryFor(_addonId(_keyed))?.state, _pending);
        // The key is in no entry's key, name or text (Review Focus 5).
        for (final entry in view.providers) {
          expect('${entry.id} ${entry.name} $entry', isNot(contains('k3y')));
        }
        expect('$view', isNot(contains('k3y')));

        // No enabled add-on has a search catalog: the runtime asks
        // Cinemeta's, whose fallback is one entry of its own, after the rows'.
        final cinemeta = StremioBuiltIns.cinemeta;
        final fallback = searchableProvidersOf(
          SearchableInputs(
            stremioRepositories: [_addonRow(c), _addonRow(g, position: 1)],
            stremioAddons: [_addon(c, 'Add-on C')],
            stremioSearchCatalogs: [
              for (final catalog in cinemeta.manifest!.catalogs)
                (cinemeta, catalog),
            ],
          ),
        );
        expect(fallback.providers, [
          SearchableProvider(
            id: 'stremio:${stremioAddonRef(_addonId(g))}',
            system: _st,
            plugin: _addonId(g),
            name: 'g.test',
            state: _pending,
          ),
          SearchableProvider(
            id: 'stremio:${stremioAddonRef(cinemeta.id)}',
            system: _st,
            plugin: cinemeta.id,
            name: 'Cinemeta',
            state: _ready,
          ),
        ]);
        expect(fallback.stremioPending, isTrue);

        final settled = searchableProvidersOf(
          SearchableInputs(
            stremioRepositories: [_addonRow(c)],
            stremioAddons: [_addon(c, 'Add-on C')],
            stremioSearchCatalogs: [
              for (final catalog in cinemeta.manifest!.catalogs)
                (cinemeta, catalog),
            ],
          ),
        );
        expect(_entries(settled), [
          ('stremio:${stremioAddonRef(cinemeta.id)}', _ready),
        ]);
        expect(settled.stremioPending, isFalse);
      },
    );

    test('a CloudStream plugin with no providers yet is pending, and ready '
        'once a load lists them', () {
      final rows = [_row(_csId('Alpha'), name: 'Alpha')];
      // Registered as an install registers it: its details name none yet.
      final installed = _csSource('Alpha');
      final pending = searchableProvidersOf(
        SearchableInputs(
          cloudStreamPlugins: rows,
          cloudStreamSources: [installed],
        ),
      );
      expect(_entries(pending), [('cloudstream:a1b2c3d4e5/Alpha', _pending)]);
      expect(
        pending.entryFor(_csId('Alpha'), provider: 'Alpha Kids'),
        same(pending.providers.single),
      );

      final loaded = searchableProvidersOf(
        SearchableInputs(
          cloudStreamPlugins: rows,
          cloudStreamSources: [installed],
          // A provider named twice is one section: its id names the first.
          cloudStreamProviders: [
            (plugin: _csId('Alpha'), name: 'Alpha'),
            (plugin: _csId('Alpha'), name: 'Alpha Kids'),
            (plugin: _csId('Alpha'), name: 'Alpha'),
          ],
        ),
      );
      expect(_entries(loaded), [
        ('cs3:a1b2c3d4e5/Alpha/Alpha', _ready),
        ('cs3:a1b2c3d4e5/Alpha/Alpha Kids', _ready),
      ]);
      expect(
        loaded.entryFor(_csId('Alpha'), provider: 'Alpha Kids'),
        same(loaded.providers[1]),
      );
    });

    test('a CloudStream plugin a load showed to serve no provider lists '
        'nothing', () {
      // Link extractors alone, as its details say once a load told them; and
      // one whose load told its settings screen and no provider.
      final extractors = CloudStreamPluginSource(
        id: _csId('Extractors'),
        name: 'Extractors',
        version: '1',
        repositoryUrl: 'https://repo.test/plugins.json',
        filePath: '$_csRoot/plugins/a1b2c3d4e5/Extractors.cs3',
        extractors: 12,
      );
      final nothing = CloudStreamPluginSource(
        id: _csId('Nothing'),
        name: 'Nothing',
        version: '1',
        repositoryUrl: 'https://repo.test/plugins.json',
        filePath: '$_csRoot/plugins/a1b2c3d4e5/Nothing.cs3',
        hasSettings: false,
      );
      final view = searchableProvidersOf(
        SearchableInputs(
          cloudStreamPlugins: [
            _row(_csId('Extractors')),
            _row(_csId('Nothing')),
            _row(_csId('Waiting')),
          ],
          cloudStreamSources: [extractors, nothing, _csSource('Waiting')],
          loadFailed: {_csId('Extractors')},
        ),
      );
      expect(_entries(view), [('cloudstream:a1b2c3d4e5/Waiting', _pending)]);
    });

    test('a dynamic plugin whose providersOf failed is failed', () {
      final rows = [_row(_skyId('com.dyn'), name: 'Dyn row')];
      const unread = SkyStreamRegistered(
        plugin: ExtensionId(_sky, 'com.dyn'),
        name: 'Dynamic',
        registration: 1,
        providers: null,
      );
      final asking = searchableProvidersOf(
        SearchableInputs(
          skyStreamPlugins: rows,
          skyStreamRegistered: const [unread],
          // An old load row is no answer: the ask is.
          loadFailed: {_skyId('com.dyn')},
        ),
      );
      expect(asking.providers, [
        SearchableProvider(
          id: 'skystream:com.dyn',
          system: _sky,
          plugin: _skyId('com.dyn'),
          name: 'Dynamic',
          state: _pending,
        ),
      ]);

      final failedAsk = searchableProvidersOf(
        SearchableInputs(
          skyStreamPlugins: rows,
          skyStreamRegistered: const [unread],
          providersFailed: {_skyId('com.dyn')},
        ),
      );
      expect(_entries(failedAsk), [('skystream:com.dyn', _failed)]);
      expect(
        failedAsk.entryFor(_skyId('com.dyn'), provider: 'one')?.state,
        _failed,
      );

      // A list that came back empty serves nothing to search.
      final empty = searchableProvidersOf(
        SearchableInputs(
          skyStreamPlugins: rows,
          skyStreamRegistered: const [
            SkyStreamRegistered(
              plugin: ExtensionId(_sky, 'com.dyn'),
              name: 'Dynamic',
              registration: 1,
              providers: [],
            ),
          ],
        ),
      );
      expect(empty.isEmpty, isTrue);
    });

    test("a provider names its plugin where the two names differ, case and "
        'outer spaces aside, in both systems; an entry of the whole plugin '
        'names none', () {
      final view = searchableProvidersOf(
        SearchableInputs(
          skyStreamPlugins: [
            _row(_skyId('com.one'), name: 'One'),
            _row(_skyId('com.two'), name: 'Two'),
            _row(_skyId('com.wait'), name: 'Wait'),
          ],
          skyStreamRegistered: [
            _single('com.one', name: 'One'),
            _withSubs('com.two', [('x', 'Ex'), ('y', ' COM.two ')]),
          ],
          cloudStreamPlugins: [
            _row(_csId('Atlas'), name: 'Atlas'),
            // Listed under no name: its file's.
            _row(_csId('Nimbus'), name: ' '),
            _row(_csId('Later'), name: 'Later'),
          ],
          cloudStreamProviders: [
            (plugin: _csId('Atlas'), name: ' atlas'),
            (plugin: _csId('Atlas'), name: 'Nova'),
            (plugin: _csId('Nimbus'), name: 'Nova'),
          ],
        ),
      );
      expect(
        {for (final entry in view.providers) entry.id: entry.pluginName},
        {
          'skystream:com.one': null,
          'skystream:com.two::x': 'com.two',
          'skystream:com.two::y': null,
          'skystream:com.wait': null,
          'cs3:a1b2c3d4e5/Atlas/ atlas': null,
          'cs3:a1b2c3d4e5/Atlas/Nova': 'Atlas',
          'cs3:a1b2c3d4e5/Nimbus/Nova': 'Nimbus',
          'cloudstream:a1b2c3d4e5/Later': null,
        },
      );
    });

    test("a SkyStream entry has the name of its plugin's repository, by its "
        'address, while that is in use; none for a plugin of no repository, '
        'and for the other systems', () {
      const harbour = 'https://harbour.test/repo.json';
      const shelf = 'https://shelf.test/repo.json';
      const gone = 'https://gone.test/repo.json';
      const blank = 'https://blank.test/repo.json';
      final view = searchableProvidersOf(
        SearchableInputs(
          skyStreamPlugins: [
            _row(_skyId('com.a'), repository: harbour),
            // Of the same name, from another repository.
            _row(_skyId('com.a2'), repository: shelf),
            _row(_skyId('com.subs'), repository: harbour),
            _row(_skyId('com.wait'), repository: harbour),
            _row(_skyId('com.file')),
            _row(_skyId('com.gone'), repository: gone),
            _row(_skyId('com.blank'), repository: blank),
          ],
          skyStreamRegistered: [
            _single('com.a', name: 'Nimbus'),
            _single('com.a2', name: 'Nimbus'),
            _withSubs('com.subs', [('x', 'Ex')]),
            _single('com.file'),
            _single('com.gone'),
            _single('com.blank'),
          ],
          skyStreamRepositories: [
            // On one line, as the extension pages show it.
            _repository(_sky, harbour, name: ' Harbour\n Repo '),
            _repository(_sky, shelf, name: 'Second Shelf'),
            _repository(
              _sky,
              gone,
              name: 'Gone Repo',
              state: ExtensionRepository.removedState,
            ),
            _repository(_sky, blank, name: ' '),
          ],
          cloudStreamPlugins: [
            _row(_csId('Atlas'), repository: shelf),
            _row(_csId('Later'), repository: shelf),
          ],
          cloudStreamProviders: [(plugin: _csId('Atlas'), name: 'Nova')],
          cloudStreamRepositories: [
            _repository(_cs, shelf, name: "CloudStream's Shelf"),
          ],
          stremioRepositories: [_addonRow(_keyed, name: 'An add-on')],
          nuvioActive: true,
        ),
      );
      expect(
        [
          for (final entry in view.providers)
            (entry.name, entry.repositoryName),
        ],
        unorderedEquals([
          ('Nimbus', 'Harbour Repo'),
          ('Nimbus', 'Second Shelf'),
          ('Ex', 'Harbour Repo'),
          ('com.wait', 'Harbour Repo'),
          ('com.file', null),
          ('com.gone', null),
          ('com.blank', null),
          ('Nova', null),
          ('Later', null),
          ('An add-on', null),
          ('Nuvio', null),
        ]),
      );
    });

    test("each entry has the kinds its plugin declares, a sub-provider its "
        "plugin's, and films where nothing tells them", () {
      const s1 = 'https://s1.test/manifest.json';
      const s2 = 'https://s2.test/manifest.json';
      final cinemeta = StremioBuiltIns.cinemeta;
      SkyStreamRegistered unread(String packageName) => SkyStreamRegistered(
        plugin: _skyId(packageName),
        name: packageName,
        registration: 1,
        providers: null,
      );
      final view = searchableProvidersOf(
        SearchableInputs(
          skyStreamPlugins: [
            _row(_skyId('com.live')),
            _row(_skyId('com.mixed')),
            _row(_skyId('com.silent')),
            _row(_skyId('com.unread')),
            _row(_skyId('com.refused')),
            _row(_skyId('com.waiting')),
          ],
          skyStreamRegistered: [
            _single('com.live'),
            _withSubs('com.mixed', [('x', 'Ex'), ('y', 'Why')]),
            _single('com.silent'),
            unread('com.unread'),
            unread('com.refused'),
          ],
          providersFailed: {_skyId('com.refused')},
          skyStreamManifests: {
            _skyId('com.live'): const {
              'categories': ['LiveTV', 'iptv'],
            },
            _skyId('com.mixed'): const {
              'tvTypes': ['LiveTV', 'Movies'],
            },
            _skyId('com.silent'): const {'name': 'Silent'},
            _skyId('com.unread'): const {'types': 'anime'},
            _skyId('com.refused'): const {'types': 'series'},
          },
          cloudStreamPlugins: [
            _row(_csId('Alpha')),
            _row(_csId('Fresh')),
            _row(_csId('Emptied')),
          ],
          cloudStreamProviders: [
            (plugin: _csId('Alpha'), name: 'Channels'),
            (plugin: _csId('Alpha'), name: 'Both'),
            (plugin: _csId('Alpha'), name: 'Silent'),
          ],
          cloudStreamTypes: const {
            'cs3:a1b2c3d4e5/Alpha/Channels': ['Live'],
            'cs3:a1b2c3d4e5/Alpha/Both': ['Live', 'Movie'],
            'cs3:a1b2c3d4e5/Alpha/Silent': [],
          },
          // Fresh has not loaded yet. Emptied has, and gave none of the
          // providers its details still name.
          cloudStreamSources: [
            _csSource('Fresh'),
            _csSource('Emptied').copyWith(
              providers: const [
                CloudStreamProviderInfo(name: 'One', types: ['Live']),
                CloudStreamProviderInfo(name: 'Two', types: ['Live', 'Anime']),
                CloudStreamProviderInfo(name: 'Three'),
              ],
            ),
          ],
          stremioRepositories: [_addonRow(s1), _addonRow(s2, position: 1)],
          stremioAddons: [_addon(s1, 'S1')],
          stremioSearchCatalogs: [
            (_addon(s1, 'S1'), _searchCatalog),
            (cinemeta, cinemeta.manifest!.catalogs.first),
          ],
          nuvioActive: true,
        ),
      );
      const films = {ProviderKind.movies};
      const live = {ProviderKind.live};
      expect(_kinds(view), {
        'skystream:com.live': live,
        'skystream:com.mixed::x': {...films, ...live},
        'skystream:com.mixed::y': {...films, ...live},
        'skystream:com.silent': films,
        'skystream:com.unread': {ProviderKind.anime},
        'skystream:com.refused': {ProviderKind.series},
        'skystream:com.waiting': films,
        'cs3:a1b2c3d4e5/Alpha/Channels': live,
        'cs3:a1b2c3d4e5/Alpha/Both': {...films, ...live},
        'cs3:a1b2c3d4e5/Alpha/Silent': films,
        'cloudstream:a1b2c3d4e5/Fresh': films,
        'cloudstream:a1b2c3d4e5/Emptied': {
          ...live,
          ProviderKind.anime,
          ...films,
        },
        'stremio:${stremioAddonRef(_addonId(s1))}': films,
        'stremio:${stremioAddonRef(_addonId(s2))}': films,
        'stremio:${stremioAddonRef(cinemeta.id)}': films,
        'nuvio:tmdb': films,
      });
      // Live only: live channels, and nothing beside them.
      expect(
        [
          for (final entry in view.providers)
            if (entry.liveOnly) entry.id,
        ],
        ['skystream:com.live', 'cs3:a1b2c3d4e5/Alpha/Channels'],
      );
    });

    // Ruling 2J-39 (5): one broken runtime blanks no other system's search.
    test("a system whose runtime could not be built reads its rows failed; "
        'the others are unaffected', () {
      const s1 = 'https://s1.test/manifest.json';
      SearchableProviders viewWith(Set<ExtensionSystem> runtimesFailed) =>
          searchableProvidersOf(
            SearchableInputs(
              skyStreamPlugins: [
                _row(_skyId('com.a'), name: 'A'),
                _row(_skyId('com.off'), enabled: false),
              ],
              skyStreamRegistered: [_single('com.a')],
              cloudStreamPlugins: [
                _row(_csId('Alpha'), name: 'Alpha'),
                _row(_csId('Off'), enabled: false),
              ],
              cloudStreamProviders: [(plugin: _csId('Alpha'), name: 'Alpha')],
              stremioRepositories: [
                _addonRow(s1, name: 'S1 row'),
                _addonRow(_keyed, position: 1),
                _addonRow('https://off.test/manifest.json', enabled: false),
              ],
              stremioAddons: [_addon(s1, 'S1')],
              stremioSearchCatalogs: [(_addon(s1, 'S1'), _searchCatalog)],
              runtimesFailed: runtimesFailed,
            ),
          );
      final s1Ref = 'stremio:${stremioAddonRef(_addonId(s1))}';
      final keyedRef = 'stremio:${stremioAddonRef(_addonId(_keyed))}';
      expect(_entries(viewWith({})), [
        ('skystream:com.a', _ready),
        ('cs3:a1b2c3d4e5/Alpha/Alpha', _ready),
        (s1Ref, _ready),
        (keyedRef, _pending),
      ]);
      expect(_entries(viewWith({_sky})), [
        ('skystream:com.a', _failed),
        ('cs3:a1b2c3d4e5/Alpha/Alpha', _ready),
        (s1Ref, _ready),
        (keyedRef, _pending),
      ]);
      expect(_entries(viewWith({_cs})), [
        ('skystream:com.a', _ready),
        ('cloudstream:a1b2c3d4e5/Alpha', _failed),
        (s1Ref, _ready),
        (keyedRef, _pending),
      ]);
      final stremio = viewWith({_st});
      expect(stremio.providers.sublist(2), [
        SearchableProvider(
          id: s1Ref,
          system: _st,
          plugin: _addonId(s1),
          name: 'S1 row',
          state: _failed,
        ),
        SearchableProvider(
          id: keyedRef,
          system: _st,
          plugin: _addonId(_keyed),
          name: 'h.test',
          state: _failed,
        ),
      ]);
      expect(_entries(stremio).first, ('skystream:com.a', _ready));
      expect(
        stremio.stremioPending,
        isFalse,
        reason: 'nothing will register: a Stremio title waits for nothing',
      );
    });

    // Ruling 2J-40, the review's M3 (probe C): the store's order is by name
    // ignoring case, then id, and the view keeps it within one repository.
    test("plugins in one repository keep the rows' order, not id order", () {
      const r1 = 'https://r1.test/repo.json';
      const c1 = 'https://c1.test/plugins.json';
      final view = searchableProvidersOf(
        SearchableInputs(
          skyStreamRepositories: [_repository(_sky, r1)],
          // Aardvark before Zebra by name, though not by id.
          skyStreamPlugins: [
            _row(_skyId('com.zulu'), name: 'Aardvark', repository: r1),
            _row(_skyId('com.alpha'), name: 'Zebra', repository: r1),
          ],
          skyStreamRegistered: [_single('com.alpha'), _single('com.zulu')],
          cloudStreamRepositories: [_repository(_cs, c1)],
          cloudStreamPlugins: [
            _row(_csId('Zulu'), name: 'Aardvark', repository: c1),
            _row(_csId('Alpha'), name: 'Zebra', repository: c1),
          ],
          cloudStreamProviders: [
            (plugin: _csId('Alpha'), name: 'Alpha'),
            (plugin: _csId('Zulu'), name: 'Zulu'),
          ],
        ),
      );
      expect(_entries(view), [
        ('skystream:com.zulu', _ready),
        ('skystream:com.alpha', _ready),
        ('cs3:a1b2c3d4e5/Zulu/Zulu', _ready),
        ('cs3:a1b2c3d4e5/Alpha/Alpha', _ready),
      ]);
    });

    // Ruling 2J-40: a title's provider that its ready plugin doesn't serve is
    // missing (Task 2J-8 shows it so); the plugin-wide entry stands in only
    // while the plugin is pending or failed.
    test('entryFor: for a ready plugin, a named provider it does not serve '
        'gives null; a pending or failed plugin stands for any of its '
        'providers', () {
      final view = searchableProvidersOf(
        SearchableInputs(
          skyStreamPlugins: [
            _row(_skyId('com.one')),
            _row(_skyId('com.subs')),
            _row(_skyId('com.wait')),
            _row(_skyId('com.broken')),
          ],
          skyStreamRegistered: [
            _single('com.one'),
            _withSubs('com.subs', [('x', 'Ex')]),
          ],
          loadFailed: {_skyId('com.broken')},
          cloudStreamPlugins: [_row(_csId('Alpha')), _row(_csId('Beta'))],
          cloudStreamProviders: [(plugin: _csId('Alpha'), name: 'Alpha')],
        ),
      );
      // Ready: the provider asked, or none.
      expect(view.entryFor(_skyId('com.one'))?.state, _ready);
      expect(view.entryFor(_skyId('com.one'), provider: 'gone'), isNull);
      expect(view.entryFor(_skyId('com.subs'), provider: 'x')?.state, _ready);
      expect(view.entryFor(_skyId('com.subs'), provider: 'gone'), isNull);
      expect(view.entryFor(_csId('Alpha'), provider: 'Alpha')?.state, _ready);
      expect(view.entryFor(_csId('Alpha'), provider: 'Gone'), isNull);
      // Pending or failed: the plugin's one entry, whatever the provider.
      expect(view.entryFor(_skyId('com.wait'), provider: 'x')?.state, _pending);
      expect(
        view.entryFor(_skyId('com.broken'), provider: 'x')?.state,
        _failed,
      );
      expect(view.entryFor(_csId('Beta'), provider: 'Beta')?.state, _pending);
    });

    // Plan 6D, 6D-R1: what was switched off inside a SkyStream extension.
    group('a provider switched off', () {
      /// The view over com.subs, which serves x, y and z, among com.a and
      /// com.z, with [off] switched off.
      SearchableProviders viewOf(
        Map<String, Set<String>> off, {
        SkyStreamRegistered? subs,
        bool registered = true,
        Set<ExtensionId> loadFailed = const {},
        Set<ExtensionId> providersFailed = const {},
        Set<ExtensionSystem> runtimesFailed = const {},
        bool enabled = true,
      }) => searchableProvidersOf(
        SearchableInputs(
          skyStreamPlugins: [
            _row(_skyId('com.a')),
            _row(_skyId('com.subs'), enabled: enabled),
            _row(_skyId('com.z')),
          ],
          skyStreamRegistered: [
            _single('com.a'),
            if (registered)
              subs ??
                  _withSubs('com.subs', [
                    ('x', 'Ex'),
                    ('y', 'Why'),
                    ('z', 'Zed'),
                  ]),
            _single('com.z'),
          ],
          loadFailed: loadFailed,
          providersFailed: providersFailed,
          runtimesFailed: runtimesFailed,
          providersOff: off,
        ),
      );

      test('is in no view, and the others keep their order', () {
        final view = viewOf({
          'com.subs': {'y'},
        });
        expect(_entries(view), [
          ('skystream:com.a', _ready),
          ('skystream:com.subs::x', _ready),
          ('skystream:com.subs::z', _ready),
          ('skystream:com.z', _ready),
        ]);
        final subs = _skyId('com.subs');
        expect(view.entryFor(subs, provider: 'y'), isNull);
        expect(view.entryFor(subs, provider: 'z')?.name, 'Zed');
        expect(view.isOff(subs, 'y'), isTrue);
        expect(view.isOff(subs, 'x'), isFalse);
        expect(view.isOff(subs, null), isFalse);
        // Home's list is made of this view.
        final home = homeProvidersOf(
          view,
          skyStream: const [],
          cloudStreamVersions: const {},
          hasMainPage: (_) => false,
        );
        expect(
          [for (final entry in home.providers) entry.id],
          [
            'skystream:com.a',
            'skystream:com.subs::x',
            'skystream:com.subs::z',
            'skystream:com.z',
          ],
        );
      });

      test('with all of them off, their extension lists nothing: it is '
          'neither pending nor failed', () {
        const off = {
          'com.subs': {'x', 'y', 'z'},
        };
        for (final view in [
          viewOf(off),
          // An old load row is no answer, as for any registered plugin.
          viewOf(off, loadFailed: {_skyId('com.subs')}),
        ]) {
          expect(_entries(view), [
            ('skystream:com.a', _ready),
            ('skystream:com.z', _ready),
          ]);
          expect(view.entryFor(_skyId('com.subs'), provider: 'x'), isNull);
        }
      });

      test('has no entry while its extension is pending or has failed '
          'either: nothing waits for it', () {
        const off = {
          'com.subs': {'y'},
        };
        final unread = SkyStreamRegistered(
          plugin: _skyId('com.subs'),
          name: 'com.subs',
          registration: 1,
          providers: null,
        );
        final subs = _skyId('com.subs');
        for (final (view, state) in [
          (viewOf(off, registered: false), _pending),
          (viewOf(off, subs: unread), _pending),
          (viewOf(off, registered: false, loadFailed: {subs}), _failed),
          (viewOf(off, subs: unread, providersFailed: {subs}), _failed),
          (viewOf(off, runtimesFailed: {_sky}), _failed),
        ]) {
          expect(view.entryFor(subs, provider: 'y'), isNull);
          // The others still have their extension's one entry.
          expect(view.entryFor(subs, provider: 'x')?.state, state);
          expect(view.entryFor(subs)?.state, state);
        }
      });

      test("only a SkyStream extension's own providers have a switch: not "
          'its base provider, nor another system', () {
        final view = searchableProvidersOf(
          SearchableInputs(
            skyStreamPlugins: [_row(_skyId('com.a'))],
            skyStreamRegistered: [_single('com.a')],
            cloudStreamPlugins: [_row(_csId('Alpha'))],
            cloudStreamProviders: [(plugin: _csId('Alpha'), name: 'Alpha')],
            providersOff: {
              'com.a': const {'com.a', 'main', ''},
              _csId('Alpha').id: const {'Alpha'},
            },
          ),
        );
        expect(_entries(view), [
          ('skystream:com.a', _ready),
          ('cs3:a1b2c3d4e5/Alpha/Alpha', _ready),
        ]);
        expect(view.entryFor(_skyId('com.a'))?.state, _ready);
        expect(view.isOff(_csId('Alpha'), 'Alpha'), isFalse);
        expect(view.entryFor(_csId('Alpha'), provider: 'Alpha')?.state, _ready);
      });

      test('is part of what a view is equal by, for the extensions it lists '
          'alone', () {
        const off = {
          'com.subs': {'x', 'y'},
        };
        final pending = viewOf(const {}, registered: false);
        final one = viewOf(off, registered: false);
        // The same entries, but another answer for x and y.
        expect(_entries(one), _entries(pending));
        expect(one, isNot(pending));
        final again = viewOf(const {
          'com.subs': {'y', 'x'},
        }, registered: false);
        expect(again, one);
        expect(again.hashCode, one.hashCode);
        // What is left of an extension that is gone, or is off as a whole,
        // makes no other view.
        expect(
          viewOf(const {
            'com.gone': {'x'},
            'com.a': {},
          }, registered: false),
          pending,
        );
        final whole = viewOf(off, enabled: false);
        expect(whole, viewOf(const {}, enabled: false));
        expect(whole.isOff(_skyId('com.subs'), 'x'), isFalse);
      });
    });

    // What Home and Search say where nothing is listed.
    test('offIn has each system with something installed that is off, and that '
        'would be listed', () {
      final subs = _withSubs('com.subs', [('x', 'Ex'), ('y', 'Why')]);
      final cs = _csId('Alpha');
      for (final (why, inputs, want)
          in <(String, SearchableInputs, Set<ExtensionSystem>)>[
            ('nothing installed', const SearchableInputs(), const {}),
            (
              'everything on',
              SearchableInputs(
                skyStreamPlugins: [_row(_skyId('com.subs'))],
                skyStreamRegistered: [subs],
                cloudStreamPlugins: [_row(cs)],
                stremioRepositories: [_addonRow(_keyed)],
              ),
              const {},
            ),
            (
              'an extension that is off as a whole',
              SearchableInputs(
                skyStreamPlugins: [_row(_skyId('com.a'), enabled: false)],
              ),
              {_sky},
            ),
            (
              'every provider of an extension that is on',
              SearchableInputs(
                skyStreamPlugins: [_row(_skyId('com.subs'))],
                skyStreamRegistered: [subs],
                providersOff: const {
                  'com.subs': {'x', 'y'},
                },
              ),
              {_sky},
            ),
            (
              'a provider the extension serves no more',
              SearchableInputs(
                skyStreamPlugins: [_row(_skyId('com.subs'))],
                skyStreamRegistered: [subs],
                providersOff: const {
                  'com.subs': {'gone'},
                },
              ),
              const {},
            ),
            (
              'switches of an extension that is gone',
              SearchableInputs(
                skyStreamRegistered: [subs],
                providersOff: const {
                  'com.subs': {'x'},
                },
              ),
              const {},
            ),
            (
              'a CloudStream plugin that is off',
              SearchableInputs(cloudStreamPlugins: [_row(cs, enabled: false)]),
              {_cs},
            ),
            (
              'CloudStream itself, with a plugin',
              SearchableInputs(
                cloudStreamPlugins: [_row(cs)],
                cloudStreamOn: false,
              ),
              {_cs},
            ),
            (
              'CloudStream itself, with none',
              const SearchableInputs(cloudStreamOn: false),
              const {},
            ),
            (
              'a Stremio add-on that is off',
              SearchableInputs(
                stremioRepositories: [_addonRow(_keyed, enabled: false)],
              ),
              {_st},
            ),
            for (final (what, manifest, counts)
                in <(String, StremioManifest?, bool)>[
                  ('with no manifest yet', null, true),
                  (
                    'with a catalog that takes a search',
                    const StremioManifest(
                      resources: [StremioResource(name: 'catalog')],
                      catalogs: [_searchCatalog],
                    ),
                    true,
                  ),
                  (
                    'with streams, which bring Cinemeta',
                    const StremioManifest(
                      resources: [StremioResource(name: 'stream')],
                    ),
                    true,
                  ),
                  (
                    'with subtitles alone',
                    const StremioManifest(
                      resources: [StremioResource(name: 'subtitles')],
                    ),
                    false,
                  ),
                  (
                    'with a catalog that takes no search',
                    const StremioManifest(
                      resources: [StremioResource(name: 'catalog')],
                      catalogs: [
                        StremioCatalog(type: 'movie', id: 'top', name: 'Top'),
                      ],
                    ),
                    false,
                  ),
                ])
              (
                'a Stremio add-on that is off, $what',
                SearchableInputs(
                  stremioRepositories: [_addonRow(_keyed, enabled: false)],
                  stremioAddons: [
                    StremioAddon(
                      id: _addonId(_keyed),
                      manifestUrl: StremioAddress.normalize(_keyed),
                      manifest: manifest,
                      enabled: false,
                    ),
                  ],
                ),
                counts ? {_st} : const {},
              ),
            (
              'a Stremio add-on that is off and removed',
              SearchableInputs(
                stremioRepositories: [
                  _addonRow(
                    _keyed,
                    enabled: false,
                    state: ExtensionRepository.removedState,
                  ),
                ],
              ),
              const {},
            ),
            (
              'safe start',
              SearchableInputs(
                skyStreamPlugins: [_row(_skyId('com.a'), enabled: false)],
                safeStart: true,
              ),
              const {},
            ),
          ]) {
        expect(searchableProvidersOf(inputs).offIn, want, reason: why);
      }
      // Part of the value: whoever shows it hears of the switch.
      const none = SearchableProviders([]);
      const one = SearchableProviders([], offIn: {_cs});
      expect(one, isNot(none));
      expect(one, const SearchableProviders([], offIn: {_cs}));
      expect(
        one.hashCode,
        const SearchableProviders([], offIn: {_cs}).hashCode,
      );
    });

    test('what is off is switched on again on the page of the one system that '
        "has any, else in Settings' list", () {
      for (final (offIn, among, page)
          in <(Set<ExtensionSystem>, Set<ExtensionSystem>?, SettingsPage)>[
            ({_sky}, null, SettingsPage.skystream),
            ({_cs}, null, SettingsPage.cloudstream),
            ({_st}, null, SettingsPage.stremio),
            ({_cs, _st}, null, SettingsPage.extensions),
            (const {}, null, SettingsPage.extensions),
            // Of those that somebody can show.
            ({_cs, _st}, {_sky, _cs}, SettingsPage.cloudstream),
            ({_sky, _cs}, {_sky, _cs}, SettingsPage.extensions),
            ({_st}, {_sky, _cs}, SettingsPage.extensions),
          ]) {
        expect(
          SearchableProviders(const [], offIn: offIn).switchesPage(among),
          page,
          reason: '$offIn among $among',
        );
      }
    });

    test('under safe start it lists nothing, and says so', () {
      final view = searchableProvidersOf(
        SearchableInputs(
          skyStreamPlugins: [_row(_skyId('com.a'))],
          skyStreamRegistered: [_single('com.a')],
          stremioRepositories: [_addonRow(_keyed)],
          safeStart: true,
        ),
      );
      expect(view, const SearchableProviders([], safeStart: true));
      expect(view.isEmpty, isTrue);
      expect(view.stremioPending, isFalse);
    });

    test('an entry and a view are equal by every field (M16)', () {
      SearchableProvider entry({
        String id = 'skystream:com.a::x',
        ExtensionSystem system = _sky,
        String plugin = 'com.a',
        String? provider = 'x',
        String name = 'Ex',
        String? pluginName = 'Alpha',
        String? repositoryName = 'Harbour Repo',
        SearchableState state = _ready,
        Set<ProviderKind> kinds = const {
          ProviderKind.movies,
          ProviderKind.live,
        },
      }) => SearchableProvider(
        id: id,
        system: system,
        plugin: ExtensionId(system, plugin),
        provider: provider,
        name: name,
        pluginName: pluginName,
        repositoryName: repositoryName,
        state: state,
        kinds: kinds,
      );
      final one = entry();
      final variants = [
        entry(id: 'skystream:com.a::y'),
        entry(system: _cs),
        entry(plugin: 'com.b'),
        entry(provider: null),
        entry(name: 'Why'),
        entry(pluginName: 'Beta'),
        entry(pluginName: null),
        entry(repositoryName: 'Second Shelf'),
        entry(repositoryName: null),
        entry(state: _pending),
        entry(kinds: const {ProviderKind.live}),
        entry(kinds: const {ProviderKind.movies, ProviderKind.anime}),
      ];
      expect(entry(), one);
      expect(entry().hashCode, one.hashCode);
      // Its kinds have no order.
      final turned = entry(
        kinds: const {ProviderKind.live, ProviderKind.movies},
      );
      expect(turned, one);
      expect(turned.hashCode, one.hashCode);
      for (final other in variants) {
        expect(other, isNot(one));
        expect(other.hashCode, isNot(one.hashCode));
      }

      final view = SearchableProviders([one]);
      expect(SearchableProviders([entry()]), view);
      expect(SearchableProviders([entry()]).hashCode, view.hashCode);
      for (final other in [
        SearchableProviders([entry(state: _failed)]),
        const SearchableProviders([]),
        SearchableProviders([one], safeStart: true),
        SearchableProviders([one], stremioPending: true),
      ]) {
        expect(other, isNot(view));
        expect(other.hashCode, isNot(view.hashCode));
      }
    });

    test("stremioAddonRef is the key's SHA-256 cut to 16 hex", () {
      // sha256('stremio:https://h.test/k3y/manifest.json'), and of
      // 'stremio:https://a.test/manifest.json', as shasum -a 256 gives them.
      expect(
        stremioAddonRef(
          const ExtensionId(_st, 'https://h.test/k3y/manifest.json'),
        ),
        'cb9ce2491b23805a',
      );
      expect(
        stremioAddonRef(const ExtensionId(_st, 'https://a.test/manifest.json')),
        '54863b63c6fe70a5',
      );
    });
  });

  group('the provider', () {
    test("each runtime's registryChanged re-emits it", () async {
      final app = await _app();
      app.stremio.setAddons(const []);
      await app.until((view) => view.isEmpty && !view.stremioPending);

      // SkyStream: the row is pending; the register alone makes it ready.
      await app.installSky('com.test.a');
      await app.until(
        (view) => _is(view, [('skystream:com.test.a', _pending)]),
      );
      await app.skyStream.register(_source('com.test.a'));
      await app.until((view) => _is(view, [('skystream:com.test.a', _ready)]));

      // CloudStream: a fresh install is pending until its load lists its
      // provider, named after its file by the engine.
      await app.installCs('Alpha');
      await app.until(
        (view) => _is(view, [
          ('skystream:com.test.a', _ready),
          ('cloudstream:a1b2c3d4e5/Alpha', _pending),
        ]),
      );
      app.cloudStream.register(_csSource('Alpha'));
      await app.cloudStream.load(_csId('Alpha'));
      await app.until(
        (view) => _is(view, [
          ('skystream:com.test.a', _ready),
          ('cs3:a1b2c3d4e5/Alpha/Alpha', _ready),
        ]),
      );

      // Stremio: the row is pending; the hand-over makes it ready.
      await app.repositories.upsert(_addonRow(_keyed));
      final waiting = await app.until((view) => view.stremioPending);
      expect(_entries(waiting).last, (
        'stremio:${stremioAddonRef(_addonId(_keyed))}',
        _pending,
      ));
      app.stremio.setAddons(await _searchableAddons([_keyed]));
      final ready = await app.until((view) => !view.stremioPending);
      expect(_entries(ready), [
        ('skystream:com.test.a', _ready),
        ('cs3:a1b2c3d4e5/Alpha/Alpha', _ready),
        ('stremio:${stremioAddonRef(_addonId(_keyed))}', _ready),
      ]);
    });

    test('a Stremio title waits until the runtime has its first add-ons, be it '
        'none; without a runtime it never does', () async {
      final app = await _app();
      final first = await app.until((view) => view.isEmpty);
      expect(first.stremioPending, isTrue);
      app.stremio.setAddons(const []);
      await app.until((view) => view.isEmpty && !view.stremioPending);

      final broken = await _app(broken: {_st});
      final without = await broken.until((view) => view.isEmpty);
      expect(without.stremioPending, isFalse);
    });

    test(
      'a runtime built again is followed: the view updates after it',
      () async {
        final app = await _app();
        await app.until((view) => view.isEmpty);
        await app.installSky('com.test.a');
        await app.installCs('Alpha');
        await app.repositories.upsert(_addonRow(_keyed));
        await app.skyStream.register(_source('com.test.a'));
        app.cloudStream.register(_csSource('Alpha', providers: ['Alpha']));
        app.stremio.setAddons(await _searchableAddons([_keyed]));
        final ready = [
          ('skystream:com.test.a', _ready),
          ('cs3:a1b2c3d4e5/Alpha/Alpha', _ready),
          ('stremio:${stremioAddonRef(_addonId(_keyed))}', _ready),
        ];
        await app.until((view) => _is(view, ready));

        // Each runtime built again starts with nothing registered, and the view
        // follows the new one: its plugin waits, then serves again.
        final firstSky = app.skyStream;
        app.container.invalidate(skyStreamRuntimeProvider);
        await app.until(
          (view) => view.entryFor(_skyId('com.test.a'))?.state == _pending,
        );
        expect(identical(app.skyStream, firstSky), isFalse);
        await app.skyStream.register(_source('com.test.a'));
        await app.until((view) => _is(view, ready));

        app.container.invalidate(cloudStreamRuntimeProvider);
        await app.until(
          (view) => view.entryFor(_csId('Alpha'))?.state == _pending,
        );
        app.cloudStream.register(_csSource('Alpha', providers: ['Alpha']));
        await app.until((view) => _is(view, ready));

        app.container.invalidate(stremioRuntimeProvider);
        await app.until((view) => view.stremioPending);
        app.stremio.setAddons(await _searchableAddons([_keyed]));
        await app.until((view) => _is(view, ready));
      },
    );

    test(
      "the rows, the load rows and CloudStream's switch re-emit it",
      () async {
        const r1 = 'https://r1.test/repo.json';
        const c1 = 'https://c1.test/plugins.json';
        final app = await _app();
        await app.until((view) => view.isEmpty);

        // A plugin row, and its load row written and cleared.
        await app.installSky('com.test.b');
        await app.until(
          (view) => _is(view, [('skystream:com.test.b', _pending)]),
        );
        await app.failures.record(
          _skyId('com.test.b'),
          ExtensionFailureKinds.load,
          'its code would not load',
        );
        await app.until(
          (view) => _is(view, [('skystream:com.test.b', _failed)]),
        );
        await app.failures.clear(
          _skyId('com.test.b'),
          kind: ExtensionFailureKinds.load,
        );
        await app.until(
          (view) => _is(view, [('skystream:com.test.b', _pending)]),
        );

        // A repository row puts its plugin first: c, from it, before b.
        await app.installSky('com.test.c', repository: r1);
        await app.until(
          (view) => _is(view, [
            ('skystream:com.test.b', _pending),
            ('skystream:com.test.c', _pending),
          ]),
        );
        await app.repositories.upsert(_repository(_sky, r1));
        await app.until(
          (view) => _is(view, [
            ('skystream:com.test.c', _pending),
            ('skystream:com.test.b', _pending),
          ]),
        );

        // CloudStream's rows, its repository's, and its switch.
        await app.installCs('Alpha');
        await app.installCs('Beta', repository: c1);
        final skyStream = [
          ('skystream:com.test.c', _pending),
          ('skystream:com.test.b', _pending),
        ];
        await app.until(
          (view) => _is(view, [
            ...skyStream,
            ('cloudstream:a1b2c3d4e5/Alpha', _pending),
            ('cloudstream:a1b2c3d4e5/Beta', _pending),
          ]),
        );
        await app.repositories.upsert(_repository(_cs, c1));
        final cloudStream = [
          ('cloudstream:a1b2c3d4e5/Beta', _pending),
          ('cloudstream:a1b2c3d4e5/Alpha', _pending),
        ];
        await app.until((view) => _is(view, [...skyStream, ...cloudStream]));
        await app.prefs.set(PrefKeys.cloudStreamEnabled, false);
        await app.until((view) => _is(view, skyStream));
        await app.prefs.set(PrefKeys.cloudStreamEnabled, true);
        await app.until((view) => _is(view, [...skyStream, ...cloudStream]));

        // Stremio's rows.
        await app.repositories.upsert(_addonRow(_keyed));
        await app.until(
          (view) =>
              view.stremioPending &&
              _is(view, [
                ...skyStream,
                ...cloudStream,
                ('stremio:${stremioAddonRef(_addonId(_keyed))}', _pending),
              ]),
        );
      },
    );

    test("a dynamic plugin's list is asked once, and its arrival makes its "
        'sub-providers ready', () async {
      final app = await _app();
      await app.until((view) => view.isEmpty);
      // Its list for version 1 is in the runtime's cache.
      await app.cache.set(
        'com.test.dyn:$kSkyStreamProvidersKey',
        jsonEncode({
          'version': 1,
          'providers': [
            {'id': 'one', 'name': 'One'},
            {'id': 'two', 'name': 'Two'},
          ],
        }),
      );
      await app.installSky('com.test.dyn');
      await app.installSky('com.test.e');
      final hold = app.cache.hold = Completer<void>();
      await app.skyStream.register(_dynamic('com.test.dyn'));

      // Its list is asked, and the plugin waits meanwhile.
      await app.until(
        (view) => _is(view, [
          ('skystream:com.test.dyn', _pending),
          ('skystream:com.test.e', _pending),
        ]),
      );
      await app.until((_) => app.cache.asked.isNotEmpty);
      // Another plugin's register makes the view again: nothing more is asked.
      await app.skyStream.register(_source('com.test.e'));
      await app.until(
        (view) => _is(view, [
          ('skystream:com.test.dyn', _pending),
          ('skystream:com.test.e', _ready),
        ]),
      );
      await _settled();
      expect(app.cache.asked, ['com.test.dyn']);

      // The list arrives: its sub-providers take its place, ready.
      app.cache.hold = null;
      hold.complete();
      final arrived = await app.until(
        (view) => _is(view, [
          ('skystream:com.test.dyn::one', _ready),
          ('skystream:com.test.dyn::two', _ready),
          ('skystream:com.test.e', _ready),
        ]),
      );
      expect(
        arrived.entryFor(_skyId('com.test.dyn'), provider: 'two')?.name,
        'Two',
      );
      expect(app.cache.asked, ['com.test.dyn']);

      // A new registration of it is asked anew. Version 2's list is in no
      // cache, so the runtime asks the plugin, which fails at the pool: the
      // plugin reads failed, and is asked no more while it stays registered
      // so, however often the view is made again.
      await app.skyStream.register(_dynamic('com.test.dyn', version: 2));
      await app.until(
        (view) => view.entryFor(_skyId('com.test.dyn'))?.state == _failed,
      );
      expect(app.cache.asked, ['com.test.dyn', 'com.test.dyn']);
      await app.installSky('com.test.f');
      await app.skyStream.register(_source('com.test.f'));
      await app.until(
        (view) => view.entryFor(_skyId('com.test.f'))?.state == _ready,
      );
      await app.failures.record(
        _skyId('com.test.e'),
        ExtensionFailureKinds.load,
        'an old row',
      );
      await _settled();
      expect(app.cache.asked, ['com.test.dyn', 'com.test.dyn']);
      expect(_entries(app.views.last), [
        ('skystream:com.test.dyn', _failed),
        ('skystream:com.test.e', _ready),
        ('skystream:com.test.f', _ready),
      ]);

      // Registered anew while it reads failed (version 3, its list cached):
      // it is asked again, and its list arrives.
      await app.cache.set(
        'com.test.dyn:$kSkyStreamProvidersKey',
        jsonEncode({
          'version': 3,
          'providers': [
            {'id': 'three', 'name': 'Three'},
          ],
        }),
      );
      await app.skyStream.register(_dynamic('com.test.dyn', version: 3));
      await app.until(
        (view) => _is(view, [
          ('skystream:com.test.dyn::three', _ready),
          ('skystream:com.test.e', _ready),
          ('skystream:com.test.f', _ready),
        ]),
      );
      expect(app.cache.asked, ['com.test.dyn', 'com.test.dyn', 'com.test.dyn']);
    });

    // Task 3I-0. The row alone tells nothing, the manifest of the registered
    // plugin does, whether its list is read or not.
    test("a dynamic plugin has its manifest's kinds before its list is read, "
        'and so has each provider of the list', () async {
      final app = await _app();
      await app.until((view) => view.isEmpty);
      await app.cache.set(
        'com.test.dyn:$kSkyStreamProvidersKey',
        jsonEncode({
          'version': 1,
          'providers': [
            {'id': 'one', 'name': 'One'},
          ],
        }),
      );
      await app.installSky('com.test.dyn');
      final waiting = await app.until((view) => !view.isEmpty);
      expect(_kinds(waiting), {
        'skystream:com.test.dyn': {ProviderKind.movies},
      });

      final hold = app.cache.hold = Completer<void>();
      await app.skyStream.register(
        _dynamic(
          'com.test.dyn',
          declares: {
            'types': ['iptv'],
          },
        ),
      );
      final unread = await app.until((view) => view.providers.single.liveOnly);
      expect(_entries(unread), [('skystream:com.test.dyn', _pending)]);

      app.cache.hold = null;
      hold.complete();
      final arrived = await app.until(
        (view) => _is(view, [('skystream:com.test.dyn::one', _ready)]),
      );
      expect(arrived.providers.single.kinds, {ProviderKind.live});
    });

    test("an update that changes a plugin's kinds gives the view again; the "
        'same kinds in another order do not', () async {
      final app = await _app();
      await app.until((view) => view.isEmpty);
      await app.installSky('com.test.a');
      await app.installCs('Alpha');
      const sky = 'skystream:com.test.a';
      const cs = 'cs3:a1b2c3d4e5/Alpha/Alpha';
      Future<SearchableProviders> untilKinds(
        Set<ProviderKind> ofSky,
        Set<ProviderKind> ofCs,
      ) => app.until((view) {
        final kinds = _kinds(view);
        return setEquals(kinds[sky], ofSky) && setEquals(kinds[cs], ofCs);
      });

      await app.skyStream.register(
        _source(
          'com.test.a',
          declares: {
            'categories': ['Movies', 'Anime'],
          },
        ),
      );
      app.cloudStream.register(
        _csSource('Alpha', providers: ['Alpha'], types: ['Live', 'Movie']),
      );
      await untilKinds(
        const {ProviderKind.movies, ProviderKind.anime},
        const {ProviderKind.movies, ProviderKind.live},
      );

      // The same, in another order: the view is made again, and not given.
      await _settled();
      final given = app.views.length;
      await app.skyStream.register(
        _source(
          'com.test.a',
          version: 2,
          declares: {
            'categories': ['anime', 'movie'],
          },
        ),
      );
      app.cloudStream.register(
        _csSource('Alpha', providers: ['Alpha'], types: ['Movie', 'Live']),
      );
      debugSearchableViewsMade = 0;
      await app.until((_) => debugSearchableViewsMade > 0);
      await _settled();
      expect(app.views, hasLength(given));

      // Others: given again, the entries as they were but for their kinds.
      await app.skyStream.register(
        _source(
          'com.test.a',
          version: 3,
          declares: {
            'categories': ['LiveTV'],
          },
        ),
      );
      app.cloudStream.register(
        _csSource('Alpha', providers: ['Alpha'], types: ['Anime']),
      );
      final changed = await untilKinds(
        const {ProviderKind.live},
        const {ProviderKind.anime},
      );
      expect(_entries(changed), [(sky, _ready), (cs, _ready)]);
    });

    // The two packages' namespaces are one, and the newer has them: the
    // older's kinds are not known, and never the newer's.
    test("a plugin never has the kinds of another that took its settings' "
        'namespace', () async {
      final app = await _app();
      await app.until((view) => view.isEmpty);
      await app.installSky('com.a');
      await app.installSky('com_a');
      await app.skyStream.register(
        _source('com.a', declares: {'types': 'anime'}),
      );
      await app.skyStream.register(
        _source('com_a', declares: {'types': 'iptv'}),
      );
      final view = await app.until(
        (view) => view.entryFor(_skyId('com_a'))?.liveOnly ?? false,
      );
      expect(view.entryFor(_skyId('com.a'))?.kinds, {ProviderKind.movies});
    });

    test("of two CloudStream providers of one name, the first's kinds count, "
        'as it is the one listed', () async {
      final app = await _app();
      await app.until((view) => view.isEmpty);
      await app.installCs('Alpha');
      app.cloudStream.register(
        _csSource('Alpha').copyWith(
          providers: const [
            CloudStreamProviderInfo(name: 'Alpha', types: ['Live']),
            CloudStreamProviderInfo(name: 'Alpha', types: ['Anime']),
          ],
        ),
      );
      final view = await app.until(
        (view) => _is(view, [('cs3:a1b2c3d4e5/Alpha/Alpha', _ready)]),
      );
      expect(view.providers.single.kinds, {ProviderKind.live});
    });

    test('under safe start it is empty and safe', () async {
      final app = await _app(
        decision: const SafeStartDecision(
          skipExtensions: true,
          failedStarts: 2,
        ),
        // A row the view would list on another launch.
        seed: (db) =>
            ExtensionPluginStore(db)
                .setInstalled(_skyId('com.test.a'), version: '1'),
      );
      await app.until((view) => view.safeStart);
      await _settled();
      expect(app.views, [const SearchableProviders([], safeStart: true)]);
      expect(app.views.single.isEmpty, isTrue);
      // It follows nothing: no runtime, store or switch is built for it.
      final container = app.container;
      expect(container.read(skyStreamRuntimeProvider.exists), isFalse);
      expect(container.read(cloudStreamRuntimeProvider.exists), isFalse);
      expect(container.read(stremioRuntimeProvider.exists), isFalse);
      expect(container.read(extensionPluginStoreProvider.exists), isFalse);
      expect(container.read(extensionRepositoryStoreProvider.exists), isFalse);
      expect(container.read(extensionFailureStoreProvider.exists), isFalse);
      // Nor the switch's preference, which the view reads CloudStream's
      // switch from.
      expect(container.read(preferencesProvider.exists), isFalse);
    });

    // Ruling 2J-40, the review's I1: the view is the app's for the session,
    // so what it asked lasts across visits to the screens that read it.
    test('two Search visits make one ask, and a failed ask stays failed '
        'across them; a runtime built again asks afresh', () async {
      final app = await _app();
      await app.until((view) => view.isEmpty);
      await app.installSky('com.test.dyn');
      await app.skyStream.register(_dynamic('com.test.dyn'));
      await app.until(
        (view) => view.entryFor(_skyId('com.test.dyn'))?.state == _failed,
      );
      expect(app.cache.asked, ['com.test.dyn']);

      // The person leaves Search, its last reader with it, and comes back.
      app.leave();
      await _settled();
      app.views.clear();
      app.listen();
      await app.until((_) => true);
      expect(
        app.views.first.entryFor(_skyId('com.test.dyn'))?.state,
        _failed,
        reason: 'failed at once, never pending again',
      );
      await _settled();
      expect(app.cache.asked, ['com.test.dyn'], reason: 'one registration');

      // A runtime built again has registrations of its own.
      app.container.invalidate(skyStreamRuntimeProvider);
      await app.until(
        (view) => view.entryFor(_skyId('com.test.dyn'))?.state == _pending,
      );
      await app.skyStream.register(_dynamic('com.test.dyn'));
      await app.until(
        (view) => view.entryFor(_skyId('com.test.dyn'))?.state == _failed,
      );
      expect(app.cache.asked, ['com.test.dyn', 'com.test.dyn']);
    });

    // Ruling 2J-40, the review's M1 (probe A).
    test('the view gives nothing until every input has come', () async {
      const r1 = 'https://r1.test/repo.json';
      final failures = Completer<HeldFailureStore>();
      final app = await _app(
        prefs: {'cloudstream_enabled': false},
        seed: (db) async {
          final plugins = ExtensionPluginStore(db);
          await ExtensionRepositoryStore(db).upsert(_repository(_sky, r1));
          await plugins.setInstalled(_skyId('com.b'), version: '1', name: 'b');
          await plugins.setInstalled(
            _skyId('com.c'),
            version: '1',
            name: 'c',
            repositoryUrl: r1,
          );
          await plugins.setInstalled(_csId('Alpha'), version: '1');
          await ExtensionFailureStore(db)
              .record(_skyId('com.b'), ExtensionFailureKinds.load, 'it failed');
        },
        failures: (db) {
          final held = HeldFailureStore(db)..holdLists = Completer<void>();
          failures.complete(held);
          return held;
        },
      );
      await _settled();
      expect(app.views, isEmpty, reason: 'the load rows are still unread');
      (await failures.future).holdLists!.complete();
      await app.until((_) => true);
      expect(app.views, hasLength(1));
      // c's repository first; b's load row read; CloudStream off.
      expect(_entries(app.views.single), [
        ('skystream:com.c', _pending),
        ('skystream:com.b', _failed),
      ]);
    });

    // Ruling 2J-40, the review's M4 (probe G).
    test("a store's error reaches the view", () async {
      final app = await _app(
        failures: (db) =>
            HeldFailureStore(db)..listError = StateError('the disk is gone'),
      );
      final watch = Stopwatch()..start();
      while (app.errors.isEmpty) {
        if (watch.elapsed > const Duration(seconds: 10)) fail('no error');
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(app.errors.first, isA<StateError>());
      expect(app.views, isEmpty);
    });

    // Ruling 2J-40, the review's M6: once a turn, however many inputs change
    // in it.
    test('a burst of changes in one turn makes the view once', () async {
      final app = await _app();
      await app.installSky('com.test.a');
      await app.installSky('com.test.b');
      await app.repositories.upsert(_addonRow(_keyed));
      await app.until((view) => view.providers.length == 3);
      final addons = await _searchableAddons([_keyed]);
      await _settled();
      debugSearchableViewsMade = 0;
      // Three changes in one turn: two registrations and a hand-over.
      final a = app.skyStream.register(_source('com.test.a'));
      final b = app.skyStream.register(_source('com.test.b'));
      app.stremio.setAddons(addons);
      await Future.wait([a, b]);
      await app.until(
        (view) => view.providers.every((entry) => entry.state == _ready),
      );
      await _settled();
      expect(debugSearchableViewsMade, 1);
    });

    test("a repository's new name gives the view again, once, and a check of "
        'it that finds the same name does not', () async {
      const url = 'https://harbour.test/repo.json';
      final app = await _app();
      await app.repositories.upsert(
        _repository(_sky, url, name: 'Harbour Repo'),
      );
      await app.installSky('com.test.a', repository: url);
      await app.skyStream.register(_source('com.test.a'));
      await app.until(
        (view) => view.providers.singleOrNull?.repositoryName == 'Harbour Repo',
      );
      await _settled();
      final given = app.views.length;

      // Its row is another, so the view is made again, and not given.
      debugSearchableViewsMade = 0;
      await app.repositories.recordCheck(
        _sky,
        url,
        at: DateTime.utc(2026, 12, 26),
        name: 'Harbour Repo',
      );
      await app.until((_) => debugSearchableViewsMade > 0);
      await _settled();
      expect(app.views, hasLength(given));

      debugSearchableViewsMade = 0;
      await app.repositories.recordCheck(
        _sky,
        url,
        at: DateTime.utc(2026, 12, 27),
        name: 'Second Shelf',
      );
      await app.until(
        (view) => view.providers.single.repositoryName == 'Second Shelf',
      );
      await _settled();
      expect(app.views, hasLength(given + 1));
      expect(debugSearchableViewsMade, 1);
    });

    // Ruling 2J-39 (3): a registration is the runtime's own number for it.
    // Here another package, whose name differs only where a namespace
    // writes `_`, takes the dynamic plugin's settings namespace in the turn
    // the plugin registers anew: nothing but the number tells that
    // registration from the last.
    test('a dynamic plugin whose ask failed is asked anew at its next '
        'registration, as its runtime numbers them', () async {
      final app = await _app();
      await app.until((view) => view.isEmpty);
      await app.installSky('com.a');
      await app.installSky('com_a');
      // Its first registration: no list is cached, and the ask fails.
      await app.skyStream.register(_dynamic('com.a'));
      await app.until(
        (view) => view.entryFor(_skyId('com.a'))?.state == _failed,
      );
      expect(app.cache.asked, ['com.a']);

      await app.cache.set(
        'com.a:$kSkyStreamProvidersKey',
        jsonEncode({
          'version': 2,
          'providers': [
            {'id': 'one', 'name': 'One'},
          ],
        }),
      );
      await Future.wait([
        app.skyStream.register(_dynamic('com.a', version: 2)),
        app.skyStream.register(_source('com_a')),
      ]);
      await app.until(
        (view) => _is(view, [
          ('skystream:com.a::one', _ready),
          ('skystream:com_a', _ready),
        ]),
      );
      expect(app.cache.asked, ['com.a', 'com.a']);
    });

    // Plan 6D, 6D-R1.
    group('a provider switched off', () {
      /// The switch of [id] in the extension [package], as v2 kept it.
      String switchOf(String package, String id) =>
          '$package:_provider_enabled_$id';

      /// An extension with the providers one, two and three in its manifest.
      SkyStreamPluginSource three(String packageName) => _source(
        packageName,
        declares: {
          'providers': [
            for (final id in ['one', 'two', 'three']) {'id': id, 'name': id},
          ],
        },
      );

      test('is in no view from the first one on, and is back without a load '
          'when it is switched on again', () async {
        final app = await _app(
          seed: (db) async {
            await ExtensionPluginStore(db)
                .setInstalled(_skyId('com.test.a'), version: '1', name: 'a');
            // As the import leaves it.
            await ExtensionDataStore(db)
                .set(switchOf('com.test.a', 'two'), 'false');
          },
        );
        final data = app.container.read(extensionDataStoreProvider);
        await app.until((view) => view.providers.length == 1);
        // Before anything is registered, and in the very first view.
        expect(app.views.first.isOff(_skyId('com.test.a'), 'two'), isTrue);
        await app.skyStream.register(three('com.test.a'));
        await app.until(
          (view) => _is(view, [
            ('skystream:com.test.a::one', _ready),
            ('skystream:com.test.a::three', _ready),
          ]),
        );
        final registered = app.skyStream.registered;

        await data.set(switchOf('com.test.a', 'two'), 'true');
        await app.until(
          (view) => _is(view, [
            ('skystream:com.test.a::one', _ready),
            ('skystream:com.test.a::two', _ready),
            ('skystream:com.test.a::three', _ready),
          ]),
        );
        // All of them off, by one burst: nothing listed, and one view made.
        await _settled();
        debugSearchableViewsMade = 0;
        await Future.wait([
          for (final id in ['one', 'two', 'three'])
            data.set(switchOf('com.test.a', id), 'false'),
        ]);
        await app.until((view) => view.isEmpty);
        await _settled();
        expect(debugSearchableViewsMade, 1);
        expect(
          app.views.expand((view) => view.providers),
          everyElement(
            isNot(
              isA<SearchableProvider>().having(
                (entry) => entry.state,
                'state',
                _failed,
              ),
            ),
          ),
        );
        // Nothing was unloaded, or loaded again.
        expect(app.skyStream.registered, registered);
        expect(registered.single.registration, 1);
      });

      test('is waited for: there is no view before it is known what is '
          'switched off', () async {
        final held = _HeldSwitches();
        final app = await _app(
          database: held,
          seed: (db) async {
            await ExtensionPluginStore(db)
                .setInstalled(_skyId('com.test.a'), version: '1', name: 'a');
            await ExtensionDataStore(db)
                .set(switchOf('com.test.a', 'two'), 'false');
          },
        );
        await app.skyStream.register(three('com.test.a'));
        await held.asked;
        await _settled();
        expect(app.views, isEmpty);
        expect(app.errors, isEmpty);

        held.release();
        await app.until((view) => view.providers.length == 2);
        expect(
          app.views.expand((view) => view.providers).map((entry) => entry.id),
          isNot(contains('skystream:com.test.a::two')),
        );
      });

      test('is left out of a list the extension makes, which is asked for '
          'once', () async {
        final app = await _app();
        final data = app.container.read(extensionDataStoreProvider);
        await app.cache.set(
          'com.test.dyn:$kSkyStreamProvidersKey',
          jsonEncode({
            'version': 1,
            'providers': [
              {'id': 'one', 'name': 'One'},
              {'id': 'two', 'name': 'Two'},
            ],
          }),
        );
        await data.set(switchOf('com.test.dyn', 'one'), 'false');
        await app.installSky('com.test.dyn');
        await app.skyStream.register(_dynamic('com.test.dyn'));
        await app.until(
          (view) => _is(view, [('skystream:com.test.dyn::two', _ready)]),
        );
        await data.set(switchOf('com.test.dyn', 'two'), 'false');
        await app.until((view) => view.isEmpty);
        await data.set(switchOf('com.test.dyn', 'one'), null);
        await app.until(
          (view) => _is(view, [('skystream:com.test.dyn::one', _ready)]),
        );
        expect(app.cache.asked, ['com.test.dyn']);
      });

      test("makes no view for another key of an extension's", () async {
        final app = await _app();
        final data = app.container.read(extensionDataStoreProvider);
        await app.installSky('com.test.a');
        await app.skyStream.register(three('com.test.a'));
        await app.until((view) => view.providers.length == 3);
        await _settled();
        debugSearchableViewsMade = 0;
        for (var i = 0; i < 5; i++) {
          await data.set('com.test.a:quality$i', 'false');
          await data.set('com_test_a::cache$i', 'v');
        }
        await _settled();
        expect(debugSearchableViewsMade, 0);
        // It was following all the while.
        await data.set(switchOf('com.test.a', 'one'), 'false');
        await app.until((view) => view.providers.length == 2);
      });
    });

    // Ruling 2J-39 (5): one broken runtime blanks no other system's search,
    // and the view follows it once it is built.
    for (final system in [_sky, _cs, _st]) {
      test('a runtime that cannot be built leaves the view standing: its '
          "system's rows read failed, and the others are unaffected "
          '(${system.name})', () async {
        final broken = {system};
        final app = await _app(broken: broken);
        await app.until((view) => view.isEmpty);
        await app.installSky('com.test.a');
        await app.installCs('Alpha');
        await app.repositories.upsert(_addonRow(_keyed));
        Future<void> registerAll() async {
          if (!broken.contains(_sky)) {
            await app.skyStream.register(_source('com.test.a'));
          }
          if (!broken.contains(_cs)) {
            app.cloudStream.register(_csSource('Alpha', providers: ['Alpha']));
          }
          if (!broken.contains(_st)) {
            app.stremio.setAddons(await _searchableAddons([_keyed]));
          }
        }

        await registerAll();
        await app.until(
          (view) => _is(view, [
            ('skystream:com.test.a', system == _sky ? _failed : _ready),
            if (system == _cs)
              ('cloudstream:a1b2c3d4e5/Alpha', _failed)
            else
              ('cs3:a1b2c3d4e5/Alpha/Alpha', _ready),
            (
              'stremio:${stremioAddonRef(_addonId(_keyed))}',
              system == _st ? _failed : _ready,
            ),
          ]),
        );

        // Built at last: the view follows it, as a runtime built again.
        broken.clear();
        switch (system) {
          case ExtensionSystem.skystream:
            app.container.invalidate(skyStreamRuntimeProvider);
          case ExtensionSystem.cloudstream:
            app.container.invalidate(cloudStreamRuntimeProvider);
          case ExtensionSystem.stremio:
            app.container.invalidate(stremioRuntimeProvider);
          case ExtensionSystem.nuvio:
            // Unreachable: Nuvio's section is TMDB's search (Ruling 3G-5),
            // and its runtime's own group is below.
            fail('this loop covers SkyStream, CloudStream and Stremio');
        }
        await app.until(
          (view) => view.providers.every((entry) => entry.state != _failed),
        );
        await registerAll();
        await app.until(
          (view) => _is(view, [
            ('skystream:com.test.a', _ready),
            ('cs3:a1b2c3d4e5/Alpha/Alpha', _ready),
            ('stremio:${stremioAddonRef(_addonId(_keyed))}', _ready),
          ]),
        );
      });
    }
  });

  // Ruling 3G-5: Nuvio's scrapers have no search, so Nuvio's one section is
  // TMDB's, listed while a scraper is active.
  group("Nuvio's section (Ruling 3G-5)", () {
    test("Nuvio's entry stands last, nuvio:tmdb named Nuvio and ready, while "
        'a scraper is active, and goes when none is', () async {
      // The entry, by the ruling's values.
      const tmdb = SearchableProvider(
        id: 'nuvio:tmdb',
        system: ExtensionSystem.nuvio,
        plugin: ExtensionId(ExtensionSystem.nuvio, 'tmdb'),
        name: 'Nuvio',
        state: SearchableState.ready,
      );
      expect(kNuvioSectionId, 'nuvio:tmdb');
      expect(kNuvioSectionName, 'Nuvio');
      expect(nuvioEntry, tmdb);

      // After every other system's entries, Cinemeta's fallback among them,
      // while a scraper is active; none otherwise.
      final cinemeta = StremioBuiltIns.cinemeta;
      SearchableProviders viewWith({required bool nuvioActive}) =>
          searchableProvidersOf(
            SearchableInputs(
              skyStreamPlugins: [_row(_skyId('com.a'), name: 'A')],
              skyStreamRegistered: [_single('com.a')],
              cloudStreamPlugins: [_row(_csId('Alpha'), name: 'Alpha')],
              cloudStreamProviders: [(plugin: _csId('Alpha'), name: 'Alpha')],
              stremioSearchCatalogs: [
                for (final catalog in cinemeta.manifest!.catalogs)
                  (cinemeta, catalog),
              ],
              nuvioActive: nuvioActive,
            ),
          );
      final active = viewWith(nuvioActive: true);
      expect(_entries(active), [
        ('skystream:com.a', _ready),
        ('cs3:a1b2c3d4e5/Alpha/Alpha', _ready),
        ('stremio:${stremioAddonRef(cinemeta.id)}', _ready),
        ('nuvio:tmdb', _ready),
      ]);
      expect(active.providers.last, tmdb);
      expect(
        viewWith(nuvioActive: false).providers,
        active.providers.sublist(0, 3),
      );
      expect(
        searchableProvidersOf(const SearchableInputs(nuvioActive: true))
            .providers,
        [tmdb],
      );

      // Through the provider: a scraper made active brings it, last, and it
      // stays last as another entry joins.
      final app = await _app();
      await app.until((view) => view.isEmpty);
      await app.installSky('com.test.a');
      await app.skyStream.register(_source('com.test.a'));
      await app.until((view) => _is(view, [('skystream:com.test.a', _ready)]));
      _activateNuvio(app);
      await app.until(
        (view) => _is(view, [
          ('skystream:com.test.a', _ready),
          ('nuvio:tmdb', _ready),
        ]),
      );
      expect(app.views.last.providers.last, tmdb);
      await app.installCs('Alpha');
      final listed = await app.until(
        (view) => _is(view, [
          ('skystream:com.test.a', _ready),
          ('cloudstream:a1b2c3d4e5/Alpha', _pending),
          ('nuvio:tmdb', _ready),
        ]),
      );
      final rest = listed.providers.sublist(0, 2);

      // No scraper active, each way: Nuvio switched off, its one scraper
      // switched off, its repository gone. The entry goes, and the rest
      // stand.
      app.nuvio.setEnabled(false);
      await app.until((view) => listEquals(view.providers, rest));
      app.nuvio.setEnabled(true);
      await app.until((view) => view == listed);
      app.nuvio.setChoices({_nuvioManifest.scrapers.single.id: false});
      await app.until((view) => listEquals(view.providers, rest));
      app.nuvio.setChoices(const {});
      await app.until((view) => view == listed);
      app.nuvio.setRepositories(const []);
      await app.until((view) => listEquals(view.providers, rest));
    });

    test("no Nuvio entry under safe start, or when Nuvio's runtime can't be "
        'built', () async {
      // Safe start lists nothing, an active scraper's entry included.
      expect(
        searchableProvidersOf(
          SearchableInputs(
            skyStreamPlugins: [_row(_skyId('com.a'))],
            skyStreamRegistered: [_single('com.a')],
            nuvioActive: true,
            safeStart: true,
          ),
        ),
        const SearchableProviders([], safeStart: true),
      );

      // Through the provider under safe start: no Nuvio runtime is built for
      // it.
      final safe = await _app(
        decision: const SafeStartDecision(
          skipExtensions: true,
          failedStarts: 2,
        ),
      );
      await safe.until((view) => view.safeStart);
      await _settled();
      expect(safe.views, [const SearchableProviders([], safeStart: true)]);
      expect(safe.container.read(nuvioRuntimeProvider.exists), isFalse);
      await safe.close();

      // A Nuvio runtime that can't be built lists no entry, failed or
      // otherwise, and the other systems stand.
      final broken = {ExtensionSystem.nuvio};
      final app = await _app(broken: broken);
      await app.until((view) => view.isEmpty);
      await app.installSky('com.test.a');
      await app.skyStream.register(_source('com.test.a'));
      await app.until((view) => _is(view, [('skystream:com.test.a', _ready)]));
      await _settled();
      expect(_entries(app.views.last), [('skystream:com.test.a', _ready)]);
      expect(app.errors, isEmpty);

      // Built at last, a scraper active: the view follows it, as a runtime
      // built again.
      broken.clear();
      app.container.invalidate(nuvioRuntimeProvider);
      _activateNuvio(app);
      await app.until(
        (view) => _is(view, [
          ('skystream:com.test.a', _ready),
          ('nuvio:tmdb', _ready),
        ]),
      );
    });

    test('a Nuvio hand-over builds the view again', () async {
      final app = await _app();
      await app.until((view) => view.isEmpty);
      await _settled();

      // The hand-over that makes a scraper active: the view made once, and
      // given with the entry.
      debugSearchableViewsMade = 0;
      _activateNuvio(app);
      await app.until((view) => _is(view, [('nuvio:tmdb', _ready)]));
      await _settled();
      expect(debugSearchableViewsMade, 1);

      // One that leaves the registry as it was: made again, given nothing
      // new.
      final given = app.views.length;
      app.nuvio.setChoices(const {});
      await _settled();
      expect(debugSearchableViewsMade, 2);
      expect(app.views, hasLength(given));

      // The switch, off then on: the entry goes, and comes back.
      app.nuvio.setEnabled(false);
      await app.until((view) => view.isEmpty);
      app.nuvio.setEnabled(true);
      await app.until((view) => _is(view, [('nuvio:tmdb', _ready)]));

      // A runtime built again starts with nothing registered, and the view
      // follows the new one.
      final first = app.nuvio;
      app.container.invalidate(nuvioRuntimeProvider);
      await app.until((view) => view.isEmpty);
      expect(identical(app.nuvio, first), isFalse);
      _activateNuvio(app);
      await app.until((view) => _is(view, [('nuvio:tmdb', _ready)]));
    });
  });
}
