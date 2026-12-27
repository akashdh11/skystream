// Plan 3D (Task 3D-3; Rulings 3D-7 and 3D-9, with I5 and N9): the
// Home-providers view, which lists the providers Home can show: every
// SkyStream entry of the searchable-providers view, and its CloudStream
// providers that have a main page, each with its plugin's registration; how a
// chosen id resolves against it; and what Home reads off a provider's id.
//
// - homeProvidersOf runs over hand-made views.
// - The provider runs over an overridden searchable view, the real plugin
//   store over a database in memory, and the rigs' runtimes: SkyStream's on
//   testJsPool, CloudStream's testCloudStreamRuntime. A register evaluates
//   nothing, so no plugin code runs.
//
// Every package, plugin and address is made up.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider;
import 'package:skystream/common/extensions/provider_kinds.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin;
import 'package:skystream/common/home/home_providers.dart';

import '../../app/support/test_cloudstream.dart';
import '../../app/support/test_js_pool.dart';
import '../../app/support/test_preferences.dart';
import '../../support/fake_cs3_engine.dart';
import 'support/home_fakes.dart';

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

/// The searchable view's entry for [packageName]'s base provider, [name].
SearchableProvider _base(String packageName, String name) => SearchableProvider(
  id: 'skystream:$packageName',
  system: _sky,
  plugin: _skyId(packageName),
  name: name,
  state: _ready,
);

/// The repository of [system] at [url], in use, called [name].
ExtensionRepository _named(ExtensionSystem system, String url, String name) =>
    ExtensionRepository(
      system: system,
      url: url,
      kind: ExtensionRepository.repositoryKind,
      state: ExtensionRepository.activeState,
      name: name,
      addedAt: DateTime.utc(2026, 12, 26),
    );

/// The searchable view's entry for [packageName]'s sub-provider [subId].
SearchableProvider _sub(
  String packageName,
  String subId,
  String name, {
  String? pluginName,
}) => SearchableProvider(
  id: 'skystream:$packageName::$subId',
  system: _sky,
  plugin: _skyId(packageName),
  provider: subId,
  name: name,
  pluginName: pluginName,
  state: _ready,
);

/// The searchable view's one plugin-wide entry for [packageName], pending
/// unless told otherwise.
SearchableProvider _skyPlugin(
  String packageName, {
  SearchableState state = _pending,
}) => SearchableProvider(
  id: 'skystream:$packageName',
  system: _sky,
  plugin: _skyId(packageName),
  name: packageName,
  state: state,
);

/// The searchable view's entry for the CloudStream provider [name] of
/// [plugin], ready.
SearchableProvider _csProvider(
  String plugin,
  String name, {
  String? pluginName,
}) => SearchableProvider(
  id: 'cs3:a1b2c3d4e5/$plugin/$name',
  system: _cs,
  plugin: _csId(plugin),
  provider: name,
  name: name,
  pluginName: pluginName,
  state: _ready,
);

/// The searchable view's one plugin-wide entry for the CloudStream plugin
/// [plugin], pending unless told otherwise.
SearchableProvider _csPlugin(
  String plugin, {
  SearchableState state = _pending,
}) => SearchableProvider(
  id: 'cloudstream:a1b2c3d4e5/$plugin',
  system: _cs,
  plugin: _csId(plugin),
  name: plugin,
  state: state,
);

/// The searchable [entry], its plugin declaring [kinds].
SearchableProvider _declaring(
  SearchableProvider entry,
  Set<ProviderKind> kinds,
) => SearchableProvider(
  id: entry.id,
  system: entry.system,
  plugin: entry.plugin,
  provider: entry.provider,
  name: entry.name,
  state: entry.state,
  kinds: kinds,
);

/// A ready Stremio add-on of the searchable view.
const _addon = SearchableProvider(
  id: 'stremio:0123456789abcdef',
  system: _st,
  plugin: ExtensionId(_st, 'https://addon.home.test/manifest.json'),
  name: 'Home Add-on',
  state: _ready,
);

/// A registered SkyStream plugin [packageName], named [name], at its
/// [registration]: its base provider alone, or the sub-providers [subs], each
/// `(id, name)`.
SkyStreamRegistered _registered(
  String packageName, {
  String? name,
  int registration = 1,
  List<(String, String)>? subs,
}) => SkyStreamRegistered(
  plugin: _skyId(packageName),
  name: name ?? packageName,
  registration: registration,
  providers: subs == null
      ? [
          SkyStreamServed(
            namespace: SkyStreamRuntime.baseNamespaceOf(packageName),
            name: name ?? packageName,
          ),
        ]
      : [
          for (final (id, subName) in subs)
            SkyStreamServed(
              namespace: SkyStreamRuntime.subNamespaceOf(packageName, id),
              name: subName,
              subId: id,
            ),
        ],
);

/// [homeProvidersOf] over [view], SkyStream's registered plugins [skyStream],
/// CloudStream's installed versions [versions], and the CloudStream provider
/// ids with a main page, [pages].
HomeProviders _home(
  SearchableProviders view, {
  List<SkyStreamRegistered> skyStream = const [],
  Map<ExtensionId, String> versions = const {},
  Set<String> pages = const {},
}) => homeProvidersOf(
  view,
  skyStream: skyStream,
  cloudStreamVersions: versions,
  hasMainPage: pages.contains,
);

/// [view]'s ids, in its order.
List<String> _ids(HomeProviders view) => [
  for (final entry in view.providers) entry.id,
];

// -- The provider's rig -------------------------------------------------------

/// A phone with 4 GB: the middle class.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// The searchable view's values, as its overridden provider gives them: the
/// latest first to each reader, then each new one.
final class _Views {
  final _changes = StreamController<SearchableProviders>.broadcast();
  SearchableProviders? _latest;

  /// Whether the next reader is given no latest value, as a searchable view
  /// built again gives none until its rows have come.
  bool holdNext = false;

  Stream<SearchableProviders> get stream => Stream.multi((listener) {
    final latest = _latest;
    if (latest != null && !holdNext) listener.add(latest);
    holdNext = false;
    final changes = _changes.stream.listen(listener.add);
    listener.onCancel = changes.cancel;
  });

  /// Gives [view] as the searchable view's next value.
  void set(SearchableProviders view) {
    _latest = view;
    _changes.add(view);
  }

  Future<void> close() => _changes.close();
}

/// One test's container, and what its view gave.
final class _App {
  _App(this.container, {_Views? views, Future<void> Function()? close})
    : _views = views,
      _close = close;

  final ProviderContainer container;
  final _Views? _views;
  final Future<void> Function()? _close;

  /// The overridden searchable view's values: none over the real one.
  _Views get views => _views!;

  /// Disposes the container and closes its database, once: before the next
  /// container of a test opens its own, so no two are open at once.
  Future<void> close() => _close?.call() ?? Future<void>.value();

  /// How many times the searchable view and the plugin store were built.
  int searchableBuilds = 0;
  int storeBuilds = 0;

  /// Each value the view gave, in order.
  final values = <HomeProviders>[];

  /// Each error the view gave, in order.
  final errors = <Object>[];

  /// Each loading state the view went through after its first value: one a
  /// build of the view anew.
  final reloads = <AsyncValue<HomeProviders>>[];

  /// The view's reader while [read]: a stand-in for the feed, keep-alive,
  /// which listens to the view and keeps each value it hears in [values].
  late final _reader = Provider<void>((ref) {
    ref.listen(homeProvidersProvider, (_, next) {
      if (next case AsyncData(:final value)) values.add(value);
    });
  });
  ProviderSubscription<void>? _reading;

  /// Starts reading the view through a stand-in for the feed, as Home shown
  /// does: through a provider that listens to it.
  void read() =>
      _reading = container.listen(_reader, (_, _) {}, fireImmediately: true);

  /// Stops reading it, as Home hidden does: with nothing reading the
  /// stand-in, Riverpod pauses it, and the view with it.
  void hide() {
    _reading?.close();
    _reading = null;
  }

  /// Starts reading the view, as a screen that shows it does.
  void listen() {
    container.listen(homeProvidersProvider, (_, next) {
      if (next.isLoading) {
        if (values.isNotEmpty) reloads.add(next);
        return;
      }
      switch (next) {
        case AsyncData(:final value):
          values.add(value);
        case AsyncError(:final error):
          errors.add(error);
        default:
      }
    }, fireImmediately: true);
  }

  ExtensionPluginStore get plugins =>
      container.read(extensionPluginStoreProvider);
  SkyStreamRuntime get skyStream => container.read(skyStreamRuntimeProvider);
  CloudStreamRuntime get cloudStream =>
      container.read(cloudStreamRuntimeProvider);

  /// Waits, in real time, until the last value passes [test], 10 s at most,
  /// and gives it.
  Future<HomeProviders> until(bool Function(HomeProviders view) test) async {
    final watch = Stopwatch()..start();
    while (values.isEmpty || !test(values.last)) {
      if (watch.elapsed > const Duration(seconds: 10)) {
        fail('the view never came; the last was ${values.lastOrNull}');
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    return values.last;
  }
}

/// Gives what is in flight the time to land.
Future<void> _settled() =>
    Future<void>.delayed(const Duration(milliseconds: 150));

/// A container over a database in memory, the safe-start [decision], an
/// overridden searchable view that counts its builds, the plugin store over
/// the database, counted too, and the rigs' runtimes. [ready] is the data
/// layer's readiness, done at once unless given. Disposed, and the database
/// closed, after the test.
Future<_App> _app({
  Future<void> Function()? ready,
  SafeStartDecision decision = SafeStartDecision.normal,
}) async {
  final db = AppDatabase.memory();
  addTearDown(db.close);
  final views = _Views();
  addTearDown(views.close);
  late final _App app;
  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      safeStartDecisionProvider.overrideWithValue(decision),
      deviceFactsProvider.overrideWithValue(_phone),
      dataReadyProvider.overrideWith(
        (ref) => ready?.call() ?? Future<void>.value(),
      ),
      searchableProvidersProvider.overrideWith((ref) {
        app.searchableBuilds++;
        return views.stream;
      }),
      extensionPluginStoreProvider.overrideWith((ref) {
        app.storeBuilds++;
        return ExtensionPluginStore(ref.watch(appDatabaseProvider));
      }),
      jsPoolProvider.overrideWith(testJsPool),
      skyStreamRuntimeProvider.overrideWith(testSkyStreamRuntime),
      cloudStreamRuntimeProvider.overrideWith(testCloudStreamRuntime),
    ],
  );
  addTearDown(container.dispose);
  return app = _App(container, views: views);
}

/// Which follows a runtime's registry first, the Home view or the searchable
/// view: each hears every change, and makes its view at a timer of its own.
enum _Order {
  /// The Home view builds the searchable view, after its own subscriptions,
  /// as in a launch that opens on Home.
  homeFirst,

  /// The searchable view is built, and subscribes, before the Home view.
  searchableFirst,

  /// The searchable view first, then both runtimes built again, which each
  /// follows anew, in whatever order the rebuild takes.
  afterRebuild,
}

/// A container over the real searchable view, in [order]: the real stores
/// over a database in memory, preferences in memory, the rigs' SkyStream and
/// CloudStream runtimes, a Stremio runtime that cannot be built, which fails
/// Stremio alone (no add-on is installed), and a Nuvio runtime that cannot
/// be built, so that no Nuvio entry is listed (the 3G-4 review's M6: said,
/// not left to the real runtime's build failing). The view is read from the
/// start, and nothing is installed yet; through a stand-in for the feed
/// ([_App.read]) when [throughFeed]. Closed after the test, unless closed
/// before. [startEngine] gives CloudStream an engine, which it has none of
/// otherwise.
Future<_App> _realApp(
  _Order order, {
  bool throughFeed = false,
  Cs3EngineStarter? startEngine,
}) async {
  final preferences = await testPreferences();
  final db = AppDatabase.memory();
  final container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      preferencesProvider.overrideWithValue(preferences),
      safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
      deviceFactsProvider.overrideWithValue(_phone),
      dataReadyProvider.overrideWith((ref) => Future<void>.value()),
      jsPoolProvider.overrideWith(testJsPool),
      skyStreamRuntimeProvider.overrideWith(testSkyStreamRuntime),
      cloudStreamRuntimeProvider.overrideWith(
        (ref) => testCloudStreamRuntime(ref, startEngine: startEngine),
      ),
      stremioRuntimeProvider.overrideWith(
        (ref) => throw StateError('no Stremio runtime in these tests'),
      ),
      nuvioRuntimeProvider.overrideWith(
        (ref) => throw StateError('no Nuvio runtime in these tests'),
      ),
    ],
  );
  var closed = false;
  Future<void> close() async {
    if (closed) return;
    closed = true;
    container.dispose();
    await db.close();
  }

  addTearDown(close);
  final app = _App(container, close: close);
  if (order != _Order.homeFirst) {
    container.listen(
      searchableProvidersProvider,
      (_, _) {},
      fireImmediately: true,
    );
    await container.read(searchableProvidersProvider.future);
  }
  if (throughFeed) {
    app.read();
  } else {
    app.listen();
  }
  await app.until((view) => view.isEmpty);
  if (order == _Order.afterRebuild) {
    container
      ..invalidate(skyStreamRuntimeProvider)
      ..invalidate(cloudStreamRuntimeProvider);
    await container.read(searchableProvidersProvider.future);
    await _settled();
  }
  return app;
}

/// Whether [view] lists [id] ready, at [registration].
bool _readyAt(HomeProviders view, String id, String? registration) =>
    view.providers.any(
      (entry) =>
          entry.id == id &&
          entry.state == _ready &&
          entry.registration == registration,
    );

/// The CloudStream plugin [name] at [version], as a load would register it:
/// its providers [pages], each named with whether it has a main page.
CloudStreamPluginSource _csSource(
  String name, {
  String version = '1.0.0',
  required Map<String, bool> pages,
}) => CloudStreamPluginSource(
  id: _csId(name),
  name: name,
  version: version,
  repositoryUrl: 'https://repo.home.test/plugins.json',
  filePath: '/data/support/extensions/cloudstream/a1b2c3d4e5/$name.cs3',
  providers: [
    for (final MapEntry(key: provider, value: page) in pages.entries)
      CloudStreamProviderInfo(name: provider, hasMainPage: page),
  ],
);

/// A one-provider SkyStream plugin [packageName] at [version], its code a
/// script string.
SkyStreamPluginSource _skySource(String packageName, {int version = 1}) =>
    SkyStreamPluginSource(
      packageName: packageName,
      version: version,
      manifest: {'packageName': packageName, 'name': packageName},
      script: 'function getHome(cb) { cb({ success: true, data: {} }); }',
    );

/// A SkyStream plugin [packageName] at [version] that declares the one
/// sub-provider [subId], its code a script string.
SkyStreamPluginSource _subSource(
  String packageName,
  String subId, {
  int version = 1,
}) => SkyStreamPluginSource(
  packageName: packageName,
  version: version,
  manifest: {
    'packageName': packageName,
    'name': packageName,
    'providers': [
      {'id': subId, 'name': 'Sub $subId'},
    ],
  },
  script: 'function getHome(cb) { cb({ success: true, data: {} }); }',
);

void main() {
  test('the view lists every SkyStream entry and the CloudStream providers '
      'with a main page, and no Stremio add-on', () {
    final base = _base('com.test.base', 'Base');
    final sub = _sub('com.test.subs', 'sub1', 'Subs One');
    final pending = _skyPlugin('com.test.pending');
    final paged = _csProvider('HomePlugin', 'Home Provider');
    final pageless = _csProvider('HomePlugin', 'Pageless');
    final csPending = _csPlugin('Pending');

    final view = _home(
      SearchableProviders([
        base,
        sub,
        pending,
        paged,
        pageless,
        csPending,
        _addon,
      ]),
      pages: {paged.id},
    );

    expect(view.providers, [
      HomeProvider(
        id: base.id,
        plugin: base.plugin,
        name: 'Base',
        state: _ready,
      ),
      HomeProvider(
        id: sub.id,
        plugin: sub.plugin,
        provider: 'sub1',
        name: 'Subs One',
        state: _ready,
      ),
      HomeProvider(
        id: pending.id,
        plugin: pending.plugin,
        name: 'com.test.pending',
        state: _pending,
      ),
      HomeProvider(
        id: paged.id,
        plugin: paged.plugin,
        provider: 'Home Provider',
        name: 'Home Provider',
        state: _ready,
      ),
      HomeProvider(
        id: csPending.id,
        plugin: csPending.plugin,
        name: 'Pending',
        state: _pending,
      ),
    ]);
    expect(view.safeStart, isFalse);
    expect(view.isEmpty, isFalse);

    // Failed entries are listed too, a SkyStream plugin's and a CloudStream
    // plugin's, so Home can name them; a view of nothing Home can show is
    // empty, and not a safe start.
    final failed = _home(
      SearchableProviders([
        _skyPlugin('com.test.failed', state: _failed),
        _csPlugin('Failed', state: _failed),
        pageless,
        _addon,
      ]),
    );
    expect(_ids(failed), [
      'skystream:com.test.failed',
      'cloudstream:a1b2c3d4e5/Failed',
    ]);
    expect(failed.providers.map((entry) => entry.state), [_failed, _failed]);
    final nothing = _home(SearchableProviders([pageless, _addon]));
    expect(nothing.isEmpty, isTrue);
    expect(nothing.safeStart, isFalse);
  });

  test("a SkyStream entry's repository's name is its searchable entry's", () {
    final searchable = searchableProvidersOf(
      SearchableInputs(
        skyStreamPlugins: [
          ExtensionPluginRecord(
            id: _skyId('com.test.base'),
            repositoryUrl: 'https://harbour.test/repo.json',
            installedVersion: '1',
          ),
        ],
        skyStreamRepositories: [
          _named(_sky, 'https://harbour.test/repo.json', 'Harbour Repo'),
        ],
        cloudStreamPlugins: [
          ExtensionPluginRecord(
            id: _csId('Atlas'),
            repositoryUrl: 'https://shelf.test/repo.json',
            installedVersion: '1',
          ),
        ],
        cloudStreamProviders: [(plugin: _csId('Atlas'), name: 'Atlas')],
        cloudStreamRepositories: [
          _named(_cs, 'https://shelf.test/repo.json', 'Second Shelf'),
        ],
      ),
    );
    final view = _home(searchable, pages: {'cs3:a1b2c3d4e5/Atlas/Atlas'});
    expect(
      [for (final entry in view.providers) (entry.name, entry.repositoryName)],
      [('com.test.base', 'Harbour Repo'), ('Atlas', null)],
    );
  });

  test(
    "an entry's plugin's name is its searchable entry's, for both systems",
    () {
      final view = _home(
        SearchableProviders([
          _base('com.test.base', 'Base'),
          _sub(
            'dev.skystream.home.alpha',
            'sub1',
            'Alpha One',
            pluginName: 'Alpha',
          ),
          _csProvider('HomePlugin', 'Home Provider'),
          _csProvider('AtlasPlugin', 'Nova', pluginName: 'Atlas'),
        ]),
        skyStream: [
          _registered('com.test.base', name: 'Base Plugin'),
          _registered(
            'dev.skystream.home.alpha',
            name: 'Alpha',
            subs: [('sub1', 'Alpha One')],
          ),
        ],
        versions: {_csId('HomePlugin'): '1.0.0'},
        pages: {homeCs.id, 'cs3:a1b2c3d4e5/AtlasPlugin/Nova'},
      );

      expect(view.providers.map((entry) => entry.pluginName), [
        null,
        'Alpha',
        null,
        'Atlas',
      ]);
      expect(view.providers[1], alphaSub);
      expect(view.providers[2], homeCs);

      // The fixtures' base provider, as a view gives it.
      final base = _home(
        SearchableProviders([_base('dev.skystream.home.alpha', 'Alpha')]),
        skyStream: [_registered('dev.skystream.home.alpha', name: 'Alpha')],
      );
      expect(base.providers, [alphaBase]);
    },
  );

  test("each entry carries its plugin's registration: SkyStream's "
      "registration, CloudStream's installed version", () {
    final view = _home(
      SearchableProviders([
        _sub('com.test.twice', 'a', 'Twice A'),
        _sub('com.test.twice', 'b', 'Twice B'),
        _skyPlugin('com.test.pending'),
        _csProvider('HomePlugin', 'Home Provider'),
        _csProvider('HomePlugin', 'Second'),
        _csProvider('Unlisted', 'Unlisted Provider'),
        _csPlugin('Pending'),
      ]),
      skyStream: [
        _registered(
          'com.test.twice',
          registration: 2,
          subs: [('a', 'Twice A'), ('b', 'Twice B')],
        ),
      ],
      versions: {_csId('HomePlugin'): '1.2.0', _csId('Pending'): '3.0.0'},
      pages: {
        'cs3:a1b2c3d4e5/HomePlugin/Home Provider',
        'cs3:a1b2c3d4e5/HomePlugin/Second',
        'cs3:a1b2c3d4e5/Unlisted/Unlisted Provider',
      },
    );

    expect(
      [for (final entry in view.providers) (entry.id, entry.registration)],
      [
        ('skystream:com.test.twice::a', '2'),
        ('skystream:com.test.twice::b', '2'),
        // A pending entry has none: its plugin is not registered, and a
        // CloudStream plugin-wide entry has no provider to load.
        ('skystream:com.test.pending', null),
        ('cs3:a1b2c3d4e5/HomePlugin/Home Provider', '1.2.0'),
        ('cs3:a1b2c3d4e5/HomePlugin/Second', '1.2.0'),
        // No installed version known for its plugin.
        ('cs3:a1b2c3d4e5/Unlisted/Unlisted Provider', null),
        ('cloudstream:a1b2c3d4e5/Pending', null),
      ],
    );
  });

  test("each entry has its searchable entry's kinds", () {
    const live = {ProviderKind.live};
    const mixed = {ProviderKind.series, ProviderKind.live};
    const anime = {ProviderKind.anime};
    final view = _home(
      SearchableProviders([
        _declaring(_base('com.test.base', 'Base'), live),
        _declaring(_sub('com.test.subs', 'sub1', 'Subs One'), mixed),
        _declaring(_skyPlugin('com.test.pending'), anime),
        _declaring(_csProvider('HomePlugin', 'Home Provider'), mixed),
        _declaring(_csPlugin('Pending'), live),
        _csPlugin('Undeclared'),
      ]),
      pages: {'cs3:a1b2c3d4e5/HomePlugin/Home Provider'},
    );

    expect(
      {for (final entry in view.providers) entry.id: entry.kinds},
      {
        'skystream:com.test.base': live,
        'skystream:com.test.subs::sub1': mixed,
        'skystream:com.test.pending': anime,
        'cs3:a1b2c3d4e5/HomePlugin/Home Provider': mixed,
        'cloudstream:a1b2c3d4e5/Pending': live,
        'cloudstream:a1b2c3d4e5/Undeclared': {ProviderKind.movies},
      },
    );
  });

  test('under safe start the view is empty, says so, and every choice reads '
      'off', () {
    final view = _home(
      const SearchableProviders([], safeStart: true),
      skyStream: [_registered('dev.skystream.home.alpha', name: 'Alpha')],
      versions: {_csId('HomePlugin'): '1.0.0'},
      pages: {homeCs.id},
    );

    expect(view.isEmpty, isTrue);
    expect(view.safeStart, isTrue);
    expect(view, const HomeProviders([], safeStart: true));
    for (final id in [
      alphaBase.id,
      alphaSub.id,
      homeCs.id,
      'skystream:com.test.gone',
      'stremio:0123456789abcdef',
      '',
    ]) {
      expect(view.resolve(id), const HomeOff(), reason: id);
    }
    // Off before anything listed is looked at.
    expect(
      const HomeProviders([alphaBase], safeStart: true).resolve(alphaBase.id),
      const HomeOff(),
    );
  });

  test('resolve: a ready entry is ready, a pending plugin\'s waits, and a '
      'failed, gone or pageless one is not available', () {
    final view = _home(
      SearchableProviders([
        _base('com.test.base', 'Base'),
        _skyPlugin('com.test.pending'),
        _skyPlugin('com.test.failed', state: _failed),
        _sub('com.test.subs', 'sub1', 'Subs One'),
        _csProvider('HomePlugin', 'Home Provider'),
        _csProvider('HomePlugin', 'Pageless'),
        _csPlugin('Pending'),
        _csPlugin('Failed', state: _failed),
        _addon,
      ]),
      skyStream: [
        _registered('com.test.base', name: 'Base'),
        _registered('com.test.subs', subs: [('sub1', 'Subs One')]),
      ],
      pages: {'cs3:a1b2c3d4e5/HomePlugin/Home Provider'},
    );
    HomeProvider entry(String id) =>
        view.providers.singleWhere((entry) => entry.id == id);

    for (final id in [
      'skystream:com.test.base',
      'skystream:com.test.subs::sub1',
      'cs3:a1b2c3d4e5/HomePlugin/Home Provider',
    ]) {
      expect(view.resolve(id), HomeReady(entry(id)), reason: id);
    }

    for (final id in [
      'skystream:com.test.pending::sub1',
      'skystream:com.test.pending',
      'cs3:a1b2c3d4e5/Pending/X',
    ]) {
      expect(view.resolve(id), const HomeWaiting(), reason: id);
    }

    for (final id in [
      // A failed plugin, which the view still lists.
      'skystream:com.test.failed',
      'skystream:com.test.failed::sub1',
      'cs3:a1b2c3d4e5/Failed/X',
      // Absent: removed, switched off, or never installed.
      'skystream:com.test.gone',
      'cs3:a1b2c3d4e5/Gone/Gone Provider',
      // A CloudStream provider whose main page went.
      'cs3:a1b2c3d4e5/HomePlugin/Pageless',
      // A ready plugin that serves sub-providers only, and a sub-provider
      // it no longer serves.
      'skystream:com.test.subs',
      'skystream:com.test.subs::sub2',
      // Ids that name no SkyStream or CloudStream provider.
      'stremio:0123456789abcdef',
      'cloudstream:a1b2c3d4e5/Pending',
      'com.test.base',
      '',
    ]) {
      expect(view.resolve(id), const HomeUnavailable(), reason: id);
    }
  });

  // 6D-R1: an extension's own providers have switches.
  test("a provider the person switched off isn't waited for, while its plugin "
      'loads too; the others of that plugin are', () {
    final pending = _home(
      SearchableProviders(
        [_skyPlugin('com.test.pending')],
        switchedOff: {
          _skyId('com.test.pending'): const {'sub1'},
        },
      ),
    );
    expect(
      pending.resolve('skystream:com.test.pending::sub1'),
      const HomeUnavailable(),
    );
    for (final id in [
      'skystream:com.test.pending::sub2',
      'skystream:com.test.pending',
    ]) {
      expect(pending.resolve(id), const HomeWaiting(), reason: id);
    }
    expect(pending.allOff, isFalse, reason: 'one may turn up yet');
  });

  test('hasOthers: something is on, and none of it has a page for Home', () {
    // An add-on, and a CloudStream provider without a main page.
    for (final others in [
      [_addon],
      [_csProvider('Beta', 'Beta')],
    ]) {
      final view = _home(SearchableProviders(others));
      expect(view.isEmpty, isTrue, reason: '$others');
      expect(view.hasOthers, isTrue, reason: '$others');
      expect(view, isNot(const HomeProviders([])));
      expect(view, const HomeProviders([], hasOthers: true));
      expect(view.hashCode, const HomeProviders([], hasOthers: true).hashCode);
    }
    // Nothing at all, everything off, and one Home shows beside an add-on.
    expect(_home(const SearchableProviders([])).hasOthers, isFalse);
    expect(
      _home(const SearchableProviders([], offIn: {_sky})).hasOthers,
      isFalse,
    );
    final beside = _home(
      SearchableProviders([
        _sub('com.test.subs', 'sub3', 'Subs Three'),
        _addon,
      ]),
      skyStream: [
        _registered('com.test.subs', subs: [('sub3', 'Subs Three')]),
      ],
    );
    expect(beside.isEmpty, isFalse);
    expect(beside.hasOthers, isFalse);
  });

  test(
    'allOff: nothing at all is on, and something Home could show is off',
    () {
      final off = {
        _skyId('com.test.subs'): {'sub1', 'sub2'},
      };
      const sky = {_sky};
      const stremio = {_st};
      for (final offIn in [
        sky,
        const {_cs},
        {...sky, ...stremio},
      ]) {
        expect(
          _home(SearchableProviders(const [], offIn: offIn)).allOff,
          isTrue,
          reason: '$offIn',
        );
      }
      expect(_home(const SearchableProviders([])).allOff, isFalse);
      expect(
        _home(const SearchableProviders([], offIn: stremio)).allOff,
        isFalse,
        reason: 'Home shows no add-on',
      );
      // One without a home page is on: Search has it, and Home doesn't list it.
      final beside = _home(
        SearchableProviders([_csProvider('Beta', 'Beta')], offIn: sky),
      );
      expect(beside.isEmpty, isTrue);
      expect(beside.allOff, isFalse);
      expect(
        _home(
          SearchableProviders(
            [_sub('com.test.subs', 'sub3', 'Subs Three')],
            switchedOff: off,
            offIn: sky,
          ),
          skyStream: [
            _registered('com.test.subs', subs: [('sub3', 'Subs Three')]),
          ],
        ).allOff,
        isFalse,
      );
      // What is off is part of the value: Home hears of a switch.
      expect(
        HomeProviders(const [], switchedOff: off),
        HomeProviders(
          const [],
          switchedOff: {
            _skyId('com.test.subs'): const {'sub2', 'sub1'},
          },
        ),
      );
      expect(
        HomeProviders(const [], switchedOff: off).hashCode,
        HomeProviders(
          const [],
          switchedOff: {
            _skyId('com.test.subs'): const {'sub2', 'sub1'},
          },
        ).hashCode,
      );
      for (final other in [
        const HomeProviders([]),
        HomeProviders(const [], switchedOff: off, allOff: true),
        HomeProviders(
          const [],
          switchedOff: {
            _skyId('com.test.subs'): const {'sub1'},
          },
        ),
        HomeProviders(
          const [],
          switchedOff: {
            _skyId('com.test.other'): const {'sub1', 'sub2'},
          },
        ),
      ]) {
        expect(HomeProviders(const [], switchedOff: off), isNot(other));
      }
    },
  );

  test("homeProviderOriginOf reads the view's ids, and nothing else", () {
    expect(
      homeProviderOriginOf('skystream:dev.skystream.home.alpha'),
      ProviderOrigin(plugin: _skyId('dev.skystream.home.alpha')),
    );
    expect(
      homeProviderOriginOf('skystream:dev.skystream.home.alpha::sub1'),
      ProviderOrigin(
        plugin: _skyId('dev.skystream.home.alpha'),
        provider: 'sub1',
      ),
    );
    // Split at the first `::`, as v2 split a stamp.
    expect(
      homeProviderOriginOf('skystream:pkg::a::b'),
      ProviderOrigin(plugin: _skyId('pkg'), provider: 'a::b'),
    );
    expect(
      homeProviderOriginOf('cs3:a1b2c3d4e5/HomePlugin/Home Provider'),
      ProviderOrigin(plugin: _csId('HomePlugin'), provider: 'Home Provider'),
    );
    for (final id in [
      // v2's forms, which the choice moves to the view's.
      'dev.skystream.home.alpha',
      'dev.skystream.home.alpha::sub1',
      // A plugin-wide CloudStream entry, a Stremio add-on.
      'cloudstream:a1b2c3d4e5/HomePlugin',
      'stremio:0123456789abcdef',
      // Malformed.
      'cs3:bad',
      'cs3:a1b2c3d4e5/HomePlugin/',
      'skystream:',
      'skystream:::sub1',
      'skystream:pkg::',
      'skystream:a:b',
      '',
    ]) {
      expect(homeProviderOriginOf(id), isNull, reason: id);
    }
  });

  test('homeProviderNameOf names a provider from its id', () {
    expect(
      homeProviderNameOf('cs3:a1b2c3d4e5/HomePlugin/Home Provider'),
      'Home Provider',
    );
    expect(homeProviderNameOf('skystream:pkg::sub1'), 'sub1');
    expect(homeProviderNameOf('skystream:pkg'), 'pkg');
    // Anything else is named by itself.
    for (final id in ['stremio:0123456789abcdef', 'cs3:bad', 'pkg', '']) {
      expect(homeProviderNameOf(id), id, reason: id);
    }
  });

  test("the provider follows the searchable view and CloudStream's "
      'registry', () async {
    final app = await _app();
    app.listen();

    // CloudStream's plugin, installed at 1.0.0 and registered at 1.0.0 with
    // a provider that has a main page and one that has none: the searchable
    // view lists both, and the Home view the first alone, at the registered
    // source's version.
    await app.plugins.setInstalled(
      _csId('HomePlugin'),
      version: '1.0.0',
      name: 'HomePlugin',
    );
    app.cloudStream.register(
      _csSource(
        'HomePlugin',
        pages: {'Home Provider': true, 'Pageless': false},
      ),
    );
    final cloudStream = [
      _csProvider('HomePlugin', 'Home Provider'),
      _csProvider('HomePlugin', 'Pageless'),
    ];
    app.views.set(SearchableProviders(cloudStream));
    await app.until((view) => listEquals(view.providers, [homeCs]));

    // A registry change that turns the page on adds the provider, though
    // the searchable view is as it was.
    app.cloudStream.register(
      _csSource('HomePlugin', pages: {'Home Provider': true, 'Pageless': true}),
    );
    final paged = await app.until((view) => view.providers.length == 2);
    expect(_ids(paged), [homeCs.id, 'cs3:a1b2c3d4e5/HomePlugin/Pageless']);

    // The plugin row moved to a new installed version alone gives no new
    // registration: the runtime still runs the version it registered.
    await app.plugins.setInstalled(_csId('HomePlugin'), version: '1.2.0');
    await _settled();
    expect(app.values.last, paged);

    // The runtime registering the new version's source gives each of the
    // plugin's entries the new registration.
    app.cloudStream.register(
      _csSource(
        'HomePlugin',
        version: '1.2.0',
        pages: {'Home Provider': true, 'Pageless': true},
      ),
    );
    final updated = await app.until(
      (view) => view.providers.every((entry) => entry.registration == '1.2.0'),
    );
    expect(_ids(updated), _ids(paged));

    // A new searchable view is followed.
    app.views.set(
      SearchableProviders([_skyPlugin('com.test.late'), ...cloudStream]),
    );
    final followed = await app.until(
      (view) => view.providers.first.id == 'skystream:com.test.late',
    );
    expect(_ids(followed), ['skystream:com.test.late', ..._ids(paged)]);
    expect(app.errors, isEmpty);

    // A value equal to the last is not given again.
    final given = app.values.length;
    app.views.set(
      SearchableProviders([_skyPlugin('com.test.late'), ...cloudStream]),
    );
    await _settled();
    expect(app.values, hasLength(given));

    // And the view was never built again: it listens to the searchable view,
    // where a watch would build it anew, loading, at each of its values.
    expect(app.reloads, isEmpty);
  });

  test("a searchable entry's kinds, changed, give the view again; the same in "
      'another order do not', () async {
    final app = await _app();
    app.listen();
    void declare(Set<ProviderKind> kinds) => app.views.set(
      SearchableProviders([_declaring(_base('com.test.base', 'Base'), kinds)]),
    );
    declare(const {ProviderKind.movies, ProviderKind.anime});
    await app.until((view) => view.providers.single.kinds.length == 2);
    final given = app.values.length;

    declare(const {ProviderKind.anime, ProviderKind.movies});
    await _settled();
    expect(app.values, hasLength(given));

    declare(const {ProviderKind.live});
    final changed = await app.until(
      (view) => view.providers.single.kinds.length == 1,
    );
    expect(changed.providers.single.kinds, {ProviderKind.live});
    // The change alone: nothing came for the other order meanwhile.
    expect(app.values, hasLength(given + 1));
  });

  test('nothing is made while the searchable view is built again, until its '
      'next value', () async {
    final app = await _app();
    app.listen();
    await app.skyStream.register(_skySource('com.test.sky'));
    final searchable = SearchableProviders([
      _base('com.test.sky', 'com.test.sky'),
    ]);
    app.views.set(searchable);
    await app.until((view) => view.providers.single.registration == '1');
    final given = app.values.length;

    // The searchable view built again, its first value not come, and a
    // registry change meanwhile: nothing.
    app.views.holdNext = true;
    app.container.invalidate(searchableProvidersProvider);
    await app.skyStream.register(_skySource('com.test.sky', version: 2));
    await _settled();
    expect(app.values, hasLength(given));
    expect(app.searchableBuilds, 2);

    // Its first value: the view is made, with the new registration.
    app.views.set(searchable);
    await app.until((view) => view.providers.single.registration == '2');
  });

  test("a runtime built again gives no view until the searchable view's next "
      'value', () async {
    final app = await _app();
    app.listen();
    await app.skyStream.register(_skySource('com.test.sky'));
    await app.plugins.setInstalled(
      _csId('HomePlugin'),
      version: '1.0.0',
      name: 'HomePlugin',
    );
    app.cloudStream.register(
      _csSource('HomePlugin', pages: {'Home Provider': true}),
    );
    app.views.set(
      SearchableProviders([
        _base('com.test.sky', 'com.test.sky'),
        _csProvider('HomePlugin', 'Home Provider'),
      ]),
    );
    final first = await app.until(
      (view) =>
          view.providers.length == 2 &&
          view.providers.every((entry) => entry.registration != null),
    );
    expect(_ids(first), ['skystream:com.test.sky', homeCs.id]);
    final given = app.values.length;
    final oldSkyStream = app.skyStream;
    final oldCloudStream = app.cloudStream;

    // Each runtime built again, and the plugin registered on the new
    // SkyStream one: nothing, while the searchable view still holds what it
    // made of the old runtimes.
    app.container
      ..invalidate(skyStreamRuntimeProvider)
      ..invalidate(cloudStreamRuntimeProvider);
    expect(app.cloudStream, isNot(same(oldCloudStream)));
    expect(app.skyStream, isNot(same(oldSkyStream)));
    await app.skyStream.register(_skySource('com.test.sky', version: 2));
    await _settled();
    expect(app.values, hasLength(given));

    // The searchable view's next value, made of the new runtimes, where
    // CloudStream's plugin waits: the view is made over them.
    app.views.set(
      SearchableProviders([
        _base('com.test.sky', 'com.test.sky'),
        _csPlugin('HomePlugin'),
      ]),
    );
    final next = await app.until(
      (view) => view.providers.last.provider == null,
    );
    expect(
      [
        for (final entry in next.providers)
          (entry.id, entry.state, entry.registration),
      ],
      [
        ('skystream:com.test.sky', _ready, '1'),
        ('cloudstream:a1b2c3d4e5/HomePlugin', _pending, null),
      ],
    );
  });

  test('a SkyStream plugin registered anew gives its entries the new '
      'registration, though the searchable view is as it was', () async {
    final app = await _app();
    app.listen();
    await app.skyStream.register(_skySource('com.test.sky'));
    app.views.set(SearchableProviders([_base('com.test.sky', 'com.test.sky')]));
    await app.until((view) => view.providers.single.registration == '1');

    // An update: a changed source, the same provider.
    await app.skyStream.register(_skySource('com.test.sky', version: 2));
    final updated = await app.until(
      (view) => view.providers.single.registration == '2',
    );
    expect(_ids(updated), ['skystream:com.test.sky']);
  });

  test('a plugin update that renames the chosen sub-provider never shows the '
      'old sub-provider ready at the new registration, whichever subscribes '
      'first', () async {
    for (final order in _Order.values) {
      final app = await _realApp(order);
      const package = 'com.test.subs';
      await app.plugins.setInstalled(
        _skyId(package),
        version: '1',
        name: package,
      );
      await app.skyStream.register(_subSource(package, 'a'));
      await app.until((view) => _readyAt(view, 'skystream:$package::a', '1'));
      final from = app.values.length;

      // The update: its sub-provider `a` is `b` now, at registration 2.
      await app.skyStream.register(_subSource(package, 'b', version: 2));
      await app.until((view) => _readyAt(view, 'skystream:$package::b', '2'));
      await _settled();

      for (final view in app.values.sublist(from)) {
        expect(
          _readyAt(view, 'skystream:$package::a', '2'),
          isFalse,
          reason: '${order.name}: $view',
        );
      }
      expect(_ids(app.values.last), ['skystream:$package::b']);
      expect(app.errors, isEmpty, reason: order.name);
      await app.close();
    }
  });

  test('an unregister never shows a ready entry with no registration, '
      'whichever subscribes first', () async {
    for (final order in _Order.values) {
      final app = await _realApp(order);
      const package = 'com.test.sky';
      await app.plugins.setInstalled(
        _skyId(package),
        version: '1',
        name: package,
      );
      await app.skyStream.register(_skySource(package));
      await app.until((view) => _readyAt(view, 'skystream:$package', '1'));
      final from = app.values.length;

      // Unregistered, its row still installed: it waits.
      await app.skyStream.unregister(package);
      await app.until((view) => view.providers.single.state == _pending);
      await _settled();

      for (final view in app.values.sublist(from)) {
        expect(
          view.providers.where(
            (entry) => entry.state == _ready && entry.registration == null,
          ),
          isEmpty,
          reason: '${order.name}: $view',
        );
      }
      expect(app.errors, isEmpty, reason: order.name);
      await app.close();
    }
  });

  test("a CloudStream plugin's reload that succeeded is a new registration, "
      'told once; one that failed is none (6D-R9)', () async {
    final engine = FakeCs3Engine();
    addTearDown(engine.close);
    final app = await _realApp(
      _Order.homeFirst,
      startEngine: () => Cs3Client.start(dataDir: '/data/cs3/home'),
    );
    final id = _csId('HomePlugin');
    await app.plugins.setInstalled(id, version: '1.0.0', name: 'HomePlugin');
    final source = _csSource('HomePlugin', pages: {'HomePlugin': true});
    // As the engine tells the load: the same provider, with a main page.
    engine.mainPages.add(source.filePath);
    app.cloudStream.register(source);
    const provider = 'cs3:a1b2c3d4e5/HomePlugin/HomePlugin';
    await app.cloudStream.load(id);
    await app.until((view) => _readyAt(view, provider, '1.0.0'));
    await _settled();
    final from = app.values.length;

    engine.loadErrors[source.filePath] = ('java.lang.Error', 'it broke');
    await expectLater(
      app.cloudStream.reloadAfresh(id),
      throwsA(isA<ExtensionFailed>()),
    );
    await _settled();
    expect([
      for (final view in app.values.sublist(from))
        for (final entry in view.providers) entry.registration,
    ], everyElement(anyOf(isNull, '1.0.0')));

    engine.loadErrors.clear();
    await app.cloudStream.reloadAfresh(id);
    await app.until((view) => _readyAt(view, provider, '1.0.0, 1'));
    await _settled();
    expect(
      app.values.where((view) => _readyAt(view, provider, '1.0.0, 1')),
      hasLength(1),
    );
    await app.close();
  });

  test('a CloudStream update that renames its provider goes from the one to '
      'the other with no view between, whichever subscribes first', () async {
    for (final order in _Order.values) {
      final app = await _realApp(order);
      await app.plugins.setInstalled(
        _csId('HomePlugin'),
        version: '1.0.0',
        name: 'HomePlugin',
      );
      app.cloudStream.register(
        _csSource('HomePlugin', pages: {'Home Provider': true}),
      );
      await app.until((view) => _readyAt(view, homeCs.id, '1.0.0'));
      final from = app.values.length;

      // The update: its provider is `Renamed` now, at 1.2.0.
      app.cloudStream.register(
        _csSource('HomePlugin', version: '1.2.0', pages: {'Renamed': true}),
      );
      const renamed = 'cs3:a1b2c3d4e5/HomePlugin/Renamed';
      await app.until((view) => _readyAt(view, renamed, '1.2.0'));
      await _settled();

      expect(
        [for (final view in app.values.sublist(from)) _ids(view)],
        [
          [renamed],
        ],
        reason: order.name,
      );
      expect(app.errors, isEmpty, reason: order.name);
      await app.close();
    }
  });

  // N1 (Ruling 3D-30): each change while nothing reads the view (Home
  // hidden, Search closed), what makes it, and the right view after it.
  const hidden = 'com.test.hidden';
  const hiddenBase = 'skystream:$hidden';
  for (final (change, make, right)
      in <
        (
          String,
          Future<void> Function(_App app),
          bool Function(HomeProviders view),
        )
      >[
        (
          'an update with the same provider',
          (app) => app.skyStream.register(_skySource(hidden, version: 2)),
          (view) =>
              _ids(view).single == hiddenBase &&
              _readyAt(view, hiddenBase, '2'),
        ),
        (
          'an update that renames the chosen sub-provider',
          (app) => app.skyStream.register(_subSource(hidden, 'b', version: 2)),
          (view) =>
              _ids(view).single == '$hiddenBase::b' &&
              _readyAt(view, '$hiddenBase::b', '2'),
        ),
        (
          'an unregister',
          (app) => app.skyStream.unregister(hidden),
          (view) =>
              _ids(view).single == hiddenBase &&
              view.providers.single.state == _pending &&
              view.providers.single.registration == null,
        ),
      ]) {
    test('with nothing reading the view, $change never meets the searchable '
        'view from before it: the reader that comes back hears the right '
        'view alone', () async {
      final app = await _realApp(_Order.homeFirst, throughFeed: true);
      await app.plugins.setInstalled(
        _skyId(hidden),
        version: '1',
        name: hidden,
      );
      final renames = change.contains('renames');
      await app.skyStream.register(
        renames ? _subSource(hidden, 'a') : _skySource(hidden),
      );
      await app.until(
        (view) => _readyAt(view, renames ? '$hiddenBase::a' : hiddenBase, '1'),
      );

      // Home hidden: nothing reads the view, and the change lands.
      app.hide();
      await _settled();
      final from = app.values.length;
      await make(app);
      await _settled();
      expect(app.values, hasLength(from), reason: 'heard while hidden');

      // Home shown again.
      app.read();
      await app.until(right);
      await _settled();
      final heard = app.values.sublist(from);
      expect(heard, everyElement(heard.last), reason: '$heard');
      expect(right(heard.last), isTrue, reason: '${heard.last}');
      expect(app.errors, isEmpty);
    });
  }

  test('before the data layer is ready the view gives no value and reads no '
      'searchable view', () async {
    final ready = Completer<void>();
    final app = await _app(ready: () => ready.future);
    app.views.set(SearchableProviders([_base('com.test.base', 'Base')]));
    app.listen();
    await _settled();

    expect(app.values, isEmpty);
    expect(app.container.read(homeProvidersProvider).hasValue, isFalse);
    expect(app.searchableBuilds, 0);
    expect(app.storeBuilds, 0);

    ready.complete();
    final first = await app.until((_) => true);
    expect(_ids(first), ['skystream:com.test.base']);
    expect(app.searchableBuilds, 1);
    // It reads no store at all: CloudStream's versions are its runtime's.
    expect(app.storeBuilds, 0);
  });

  test('under safe start the provider gives the empty view, says so, and '
      'follows nothing', () async {
    final app = await _app(
      decision: const SafeStartDecision(skipExtensions: true, failedStarts: 3),
    );
    app.views.set(SearchableProviders([_base('com.test.base', 'Base')]));
    app.listen();
    final view = await app.until((_) => true);
    await _settled();

    expect(view, const HomeProviders([], safeStart: true));
    expect(app.values, [const HomeProviders([], safeStart: true)]);
    expect(app.searchableBuilds, 0);
    expect(app.storeBuilds, 0);
  });

  test('a provider, the view and each resolution are equal by every field, '
      'and print no address', () {
    HomeProvider copy({
      String id = 'skystream:dev.skystream.home.alpha::sub1',
      ExtensionId? plugin,
      String? provider = 'sub1',
      String name = 'Alpha One',
      String? pluginName = 'Alpha',
      String? repositoryName,
      String? registration = '1',
      SearchableState state = _ready,
      Set<ProviderKind> kinds = const {ProviderKind.movies},
    }) => HomeProvider(
      id: id,
      plugin: plugin ?? _skyId('dev.skystream.home.alpha'),
      provider: provider,
      name: name,
      pluginName: pluginName,
      repositoryName: repositoryName,
      registration: registration,
      state: state,
      kinds: kinds,
    );

    expect(copy(), alphaSub);
    expect(copy().hashCode, alphaSub.hashCode);
    for (final (field, other) in [
      ('id', copy(id: 'skystream:dev.skystream.home.alpha::sub2')),
      ('plugin', copy(plugin: _skyId('dev.skystream.home.beta'))),
      ('provider', copy(provider: 'sub2')),
      ('name', copy(name: 'Alpha Two')),
      ('pluginName', copy(pluginName: 'Beta')),
      ('repositoryName', copy(repositoryName: 'Harbour Repo')),
      ('registration', copy(registration: '2')),
      ('state', copy(state: _pending)),
      ('kinds', copy(kinds: const {ProviderKind.live})),
    ]) {
      expect(other, isNot(alphaSub), reason: field);
    }
    // Its kinds have no order.
    final kinds = copy(kinds: const {ProviderKind.movies, ProviderKind.live});
    final turned = copy(kinds: const {ProviderKind.live, ProviderKind.movies});
    expect(turned, kinds);
    expect(turned.hashCode, kinds.hashCode);

    expect(
      HomeProviders([copy(), homeCs]),
      const HomeProviders([alphaSub, homeCs]),
    );
    expect(
      HomeProviders([copy(), homeCs]).hashCode,
      const HomeProviders([alphaSub, homeCs]).hashCode,
    );
    expect(
      const HomeProviders([alphaBase]),
      isNot(const HomeProviders([alphaBase], safeStart: true)),
    );
    expect(
      const HomeProviders([alphaBase]),
      isNot(const HomeProviders([alphaSub])),
    );
    expect(HomeReady(copy()), const HomeReady(alphaSub));
    expect(HomeReady(copy()).hashCode, const HomeReady(alphaSub).hashCode);
    expect(const HomeReady(alphaSub), isNot(const HomeReady(alphaBase)));
    // New objects, not the canonical const ones, so that == alone makes
    // each equal to its own kind and tells the kinds apart.
    final made = <HomeResolution>[
      // ignore: prefer_const_constructors
      HomeWaiting(),
      // ignore: prefer_const_constructors
      HomeUnavailable(),
      // ignore: prefer_const_constructors
      HomeOff(),
    ];
    expect(made, const [HomeWaiting(), HomeUnavailable(), HomeOff()]);
    expect(made.toSet(), hasLength(3));
    expect(
      made.map((resolution) => resolution.hashCode),
      const [
        HomeWaiting(),
        HomeUnavailable(),
        HomeOff(),
      ].map((resolution) => resolution.hashCode),
    );

    expect(
      alphaSub.toString(),
      'HomeProvider(skystream:dev.skystream.home.alpha::sub1, ready, '
      'registration 1)',
    );
    expect(
      copy(registration: null, state: _pending).toString(),
      'HomeProvider(skystream:dev.skystream.home.alpha::sub1, pending)',
    );
    expect(
      const HomeProviders([homeCs]).toString(),
      'HomeProviders([HomeProvider(cs3:a1b2c3d4e5/HomePlugin/Home Provider, '
      'ready, registration 1.0.0)])',
    );
    expect(
      const HomeProviders([], safeStart: true).toString(),
      'HomeProviders([], safe start)',
    );
  });

  test("a provider's toString cuts an address in its id or its registration "
      'to its host, wherever it is printed: a CloudStream id carries its '
      "provider's own name, and a registration its plugin's version", () {
    const evil = 'https://evil.test/k?x=1';
    const provider = HomeProvider(
      id: 'cs3:a1b2c3d4e5/HomePlugin/$evil',
      plugin: ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/HomePlugin'),
      provider: evil,
      name: evil,
      registration: 'https://evil.test/v?x=1',
      state: _ready,
    );
    for (final printed in [
      '$provider',
      '${const HomeProviders([provider])}',
      '${const HomeReady(provider)}',
    ]) {
      expect(printed, contains('evil.test'), reason: printed);
      for (final cut in ['/k', '/v', 'x=1']) {
        expect(printed, isNot(contains(cut)), reason: printed);
      }
    }
    expect(
      '$provider',
      'HomeProvider(cs3:a1b2c3d4e5/HomePlugin/https://evil.test/…, ready, '
          'registration https://evil.test/…)',
    );
  });
}
