// Plan 2J (Task 2J-8; Rulings 2J-1, 2J-7, 2J-9, 2J-19 and 2J-40; Review
// Focus 3 and 5): the title service, which finds a title's provider or
// add-on in the searchable-providers view and loads the title from it,
// stamped for the player and 2I. It runs over the root's real runtime rigs,
// since every runtime is a final class (Ruling 2J-23, M5):
//
// - SkyStream plugins registered from script strings on a real pool: their
//   loads run in a worker isolate on the host QuickJS library
//   (LIBQUICKJSC_TEST_PATH, which tool/check.sh sets).
// - A CloudStream plugin on the real runtime over a FakeCs3Engine.
// - Stremio add-ons on the real runtime over a fake HTTP port, one of them
//   at an address that holds a key.
//
// Two cases run all three over a scheduler that keeps every call's lane and
// priority (Ruling 2J-51): each load runs at onScreen, and under the page's
// own scope, so a page popped mid-load ends its call.
//
// Every address is synthetic.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:isolate' show TransferableTypedData;
import 'dart:typed_data' show Uint8List;

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show AppDatabase, ExtensionDataStore, ExtensionIds;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider, jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/stremio_addon_ref.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/extensions/title_service.dart';

import '../../app/support/test_cloudstream.dart';
import '../../app/support/test_js_pool.dart';
import '../../support/fake_cs3_engine.dart';
import '../../support/fake_extension_http.dart';
import '../../support/recording_scheduler.dart';

/// A phone with 4 GB: the middle class.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// An add-on whose address holds the person's key (Review Focus 5).
const _keyed = 'https://h.test/k3y/manifest.json';

/// A second add-on, which answers meta too.
const _other = 'https://b.test/manifest.json';

/// A container over the device facts and [overrides], disposed after the
/// test.
ProviderContainer _container(List<Override> overrides) {
  final container = ProviderContainer(
    overrides: [deviceFactsProvider.overrideWithValue(_phone), ...overrides],
  );
  addTearDown(container.dispose);
  return container;
}

/// A container whose SkyStream runtime is `testSkyStreamRuntime`'s, on a real
/// pool (`testJsPool`) whose plugins' storage is over the test's database: a
/// slot reads its preferences from it as it opens.
ProviderContainer _skyStreamContainer() {
  final db = AppDatabase.memory();
  addTearDown(db.close);
  final container = _container([
    jsPoolProvider.overrideWith(
      (ref) => testJsPool(ref, data: ExtensionDataStore(db)),
    ),
    skyStreamRuntimeProvider.overrideWith(testSkyStreamRuntime),
  ]);
  // The runtime and the pool close before the database does, so their
  // worker stops first.
  addTearDown(() async {
    await container.read(skyStreamRuntimeProvider).close();
    await container.read(jsPoolProvider).close();
  });
  return container;
}

/// A container whose Stremio runtime is a real one over [http].
ProviderContainer _stremioContainer(FakeExtensionHttp http) => _container([
  stremioRuntimeProvider.overrideWith((ref) {
    final runtime = StremioRuntime(
      scheduler: ref.read(extensionSchedulerProvider),
      http: http,
      clearance: const AppClearanceAccess(),
      ramClass: ref.read(deviceFactsProvider).ramClass,
    );
    ref.onDispose(() => unawaited(runtime.close()));
    return runtime;
  }),
]);

/// An HTTP port that answers nothing until the request's call is cancelled,
/// and then 404: a call that is never cancelled waits for its own timeout.
final class _HeldHttp implements ExtensionHttp {
  /// Every request sent, in order.
  final requests = <ExtensionHttpRequest>[];

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    requests.add(request);
    await scope.whenCancelled;
    final bytes = Uint8List(0);
    return ExtensionHttpResponse(
      statusCode: 404,
      headers: const {},
      finalUrl: request.url,
      body: TransferableTypedData.fromList([bytes]),
      head: bytes,
    );
  }
}

/// A container whose SkyStream, CloudStream and Stremio runtimes are the
/// rigs', Stremio's over [http], all over a [RecordingScheduler] sized for
/// [_phone], which keeps the lane and the priority of every call it runs,
/// disposed after the test: the runtimes and the pool close before the
/// database and the scheduler do.
({ProviderContainer container, RecordingScheduler scheduler}) _allRuntimes(
  ExtensionHttp http,
) {
  final db = AppDatabase.memory();
  final scheduler = RecordingScheduler.sizedFor(_phone);
  final container = ProviderContainer(
    overrides: [
      deviceFactsProvider.overrideWithValue(_phone),
      extensionSchedulerProvider.overrideWithValue(scheduler),
      jsPoolProvider.overrideWith(
        (ref) => testJsPool(ref, data: ExtensionDataStore(db)),
      ),
      skyStreamRuntimeProvider.overrideWith(testSkyStreamRuntime),
      cloudStreamRuntimeProvider.overrideWith(
        (ref) => testCloudStreamRuntime(
          ref,
          startEngine: () => Cs3Client.start(
            dataDir: '/data/support/extensions/cloudstream/engine',
          ),
        ),
      ),
      stremioRuntimeProvider.overrideWith((ref) {
        final runtime = StremioRuntime(
          scheduler: ref.read(extensionSchedulerProvider),
          http: http,
          clearance: const AppClearanceAccess(),
          ramClass: ref.read(deviceFactsProvider).ramClass,
        );
        ref.onDispose(() => unawaited(runtime.close()));
        return runtime;
      }),
    ],
  );
  addTearDown(() async {
    await container.read(skyStreamRuntimeProvider).close();
    await container.read(jsPoolProvider).close();
    container.dispose();
    await scheduler.close();
    await db.close();
  });
  return (container: container, scheduler: scheduler);
}

/// The CloudStream plugin of these cases, with its one provider, Alpha.
const _alpha = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Alpha');

/// Registers [_alpha] on [container]'s CloudStream runtime.
void _registerAlpha(ProviderContainer container) => container
    .read(cloudStreamRuntimeProvider)
    .register(
      const CloudStreamPluginSource(
        id: _alpha,
        name: 'Alpha',
        version: '1',
        repositoryUrl: 'https://repo.test/plugins.json',
        filePath: '/data/support/extensions/cloudstream/plugins/Alpha.cs3',
        providers: [CloudStreamProviderInfo(name: 'Alpha')],
      ),
    );

/// How long a cancelled call may take to end: far less than any runtime's
/// own timeout (the pool's 90 s, CloudStream's 60 s, an add-on's 12 s), so a
/// call its cancel never reached fails here, and fast.
const _ends = Duration(seconds: 5);

/// Waits, in real time, until [done], 10 s at most.
Future<void> _until(bool Function() done) async {
  final watch = Stopwatch()..start();
  while (!done()) {
    if (watch.elapsed > const Duration(seconds: 10)) fail('it never came');
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
}

/// A plugin's script whose `load` counts its calls in its namespace, and
/// answers a title named by its namespace's sub-provider (`base` for the base
/// provider) and that count.
const _countingScript = '''
var calls = 0;
function load(url, cb) {
  calls++;
  cb({ success: true, data: {
    title: (manifest.providerId || 'base') + ' #' + calls,
    url: url,
    posterUrl: ''
  } });
}
''';

/// A registered add-on at [url], named [name], that answers `meta` for films.
StremioAddon _metaAddon(String url, String name, {bool enabled = true}) =>
    StremioAddon(
      id: ExtensionIds.stremio(url),
      manifestUrl: StremioAddress.normalize(url),
      manifest: StremioManifest.parse({
        'id': 'test.${Uri.parse(url).host}',
        'name': name,
        'version': '1.0.0',
        'resources': ['meta'],
        'types': ['movie'],
      }),
      enabled: enabled,
    );

/// The address [url]'s meta of the film [id] is asked at.
Uri _metaAt(String url, String id) =>
    StremioAddress.resourceUrl(url, resource: 'meta', type: 'movie', id: id);

/// A meta answer: the film [id], named [name].
String _meta(String id, String name) => jsonEncode({
  'meta': {'id': id, 'type': 'movie', 'name': name, 'releaseInfo': '2021'},
});

/// [plugin]'s entry in the view, ready: its base provider, or [provider].
SearchableProvider _entry(
  ExtensionId plugin, {
  String? provider,
  SearchableState state = SearchableState.ready,
}) => SearchableProvider(
  id: switch (plugin.system) {
    ExtensionSystem.cloudstream when provider != null =>
      CloudStreamProviderId.format(plugin, provider),
    _ => provider == null ? plugin.key : '${plugin.key}::$provider',
  },
  system: plugin.system,
  plugin: plugin,
  provider: provider,
  name: provider ?? plugin.id,
  state: state,
);

void main() {
  test('a SkyStream title loads once from its namespace, stamped '
      '<pkg>::<sub>, or <pkg> for the base', () async {
    final container = _skyStreamContainer();
    final runtime = container.read(skyStreamRuntimeProvider);
    const subs = 'com.test.subs';
    const single = 'com.test.single';
    await runtime.register(
      SkyStreamPluginSource(
        packageName: subs,
        version: 1,
        manifest: const {
          'packageName': subs,
          'name': 'Subs',
          'baseUrl': 'https://site.test',
          'providers': [
            {'id': 'one', 'name': 'One'},
            {'id': 'two', 'name': 'Two'},
          ],
        },
        script: _countingScript,
      ),
    );
    await runtime.register(
      SkyStreamPluginSource(
        packageName: single,
        version: 1,
        manifest: const {
          'packageName': single,
          'name': 'Single',
          'baseUrl': 'https://single.test',
        },
        script: _countingScript,
      ),
    );
    const subsPlugin = ExtensionId(ExtensionSystem.skystream, subs);
    const singlePlugin = ExtensionId(ExtensionSystem.skystream, single);
    final service = container.read(titleServiceProvider);

    final two = _entry(subsPlugin, provider: 'two');
    final fromTwo = (await service.load(
      const ProviderTitle(
        subsPlugin,
        'https://site.test/title/7',
        provider: 'two',
        name: 'Seven',
      ),
      ResolutionReady(provider: two),
      scope: CallScope(),
    ))!;
    // Sub-provider two's namespace, asked once.
    expect(fromTwo.item.title, 'two #1');
    expect(fromTwo.item.url, 'https://site.test/title/7');
    expect(fromTwo.item.provider, 'com.test.subs::two');
    expect(
      fromTwo.origin,
      const ProviderOrigin(plugin: subsPlugin, provider: 'two'),
    );

    final fromBase = (await service.load(
      const ProviderTitle(singlePlugin, 'https://single.test/title/8'),
      ResolutionReady(provider: _entry(singlePlugin)),
      scope: CallScope(),
    ))!;
    expect(fromBase.item.title, 'base #1');
    expect(fromBase.item.provider, 'com.test.single');
    expect(fromBase.origin, const ProviderOrigin(plugin: singlePlugin));
    expect(
      (fromBase.origin as ProviderOrigin).system,
      ExtensionSystem.skystream,
    );

    // Sub-provider one was never asked: its own count starts at 1.
    final fromOne = (await service.load(
      const ProviderTitle(
        subsPlugin,
        'https://site.test/title/9',
        provider: 'one',
      ),
      ResolutionReady(provider: _entry(subsPlugin, provider: 'one')),
      scope: CallScope(),
    ))!;
    expect(fromOne.item.title, 'one #1');
    expect(fromOne.item.provider, 'com.test.subs::one');

    // A provider its runtime doesn't serve is asked nothing.
    await expectLater(
      service.load(
        const ProviderTitle(
          subsPlugin,
          'https://site.test/title/1',
          provider: 'three',
        ),
        ResolutionReady(provider: _entry(subsPlugin, provider: 'three')),
        scope: CallScope(),
      ),
      throwsA(isA<ExtensionCancelled>()),
    );
  });

  test(
    'a CloudStream title loads from its provider id, its stamp kept',
    () async {
      final engine = FakeCs3Engine()..held.add('load');
      addTearDown(engine.close);
      final container = _container([
        cloudStreamRuntimeProvider.overrideWith(
          (ref) => testCloudStreamRuntime(
            ref,
            startEngine: () => Cs3Client.start(
              dataDir: '/data/support/extensions/cloudstream/engine',
            ),
          ),
        ),
      ]);
      const plugin = ExtensionId(
        ExtensionSystem.cloudstream,
        'a1b2c3d4e5/Alpha',
      );
      container
          .read(cloudStreamRuntimeProvider)
          .register(
            const CloudStreamPluginSource(
              id: plugin,
              name: 'Alpha',
              version: '1',
              repositoryUrl: 'https://repo.test/plugins.json',
              filePath:
                  '/data/support/extensions/cloudstream/plugins/Alpha.cs3',
              providers: [CloudStreamProviderInfo(name: 'Alpha')],
            ),
          );

      final loading = container
          .read(titleServiceProvider)
          .load(
            const ProviderTitle(
              plugin,
              'https://alpha.test/dune',
              provider: 'Alpha',
              name: 'Dune',
            ),
            ResolutionReady(provider: _entry(plugin, provider: 'Alpha')),
            scope: CallScope(),
          );
      await engine.until(() => engine.requestsOf('load').isNotEmpty);
      final asked = engine.requestsOf('load').single;
      expect(asked.params['provider'], 'Alpha');
      expect(asked.params['url'], 'https://alpha.test/dune');
      asked.answer({
        'name': 'Dune',
        'type': 'Movie',
        'year': 2021,
        'plot': 'A desert planet.',
        'dataUrl': 'dune-data',
      });

      final loaded = (await loading)!;
      expect(loaded.item.title, 'Dune');
      expect(loaded.item.year, 2021);
      expect(loaded.item.url, 'https://alpha.test/dune');
      // The runtime's stamp, the provider's id, kept as it is.
      expect(
        loaded.item.provider,
        CloudStreamProviderId.format(plugin, 'Alpha'),
      );
      expect(loaded.item.episodes, hasLength(1));
      expect(
        loaded.origin,
        const ProviderOrigin(plugin: plugin, provider: 'Alpha'),
      );
      expect(
        (loaded.origin as ProviderOrigin).system,
        ExtensionSystem.cloudstream,
      );
    },
  );

  test('a Stremio title asks meta with the add-on its ref matches, else with '
      'none; null is not described', () async {
    final http = FakeExtensionHttp();
    final container = _stremioContainer(http);
    final keyed = _metaAddon(_keyed, 'Keyed');
    final other = _metaAddon(_other, 'Bee');
    container.read(stremioRuntimeProvider).setAddons([keyed, other]);
    http
      ..answer(_metaAt(_keyed, 'x1'), _meta('x1', 'From the keyed one'))
      ..answer(_metaAt(_other, 'x1'), _meta('x1', 'From Bee'));
    final service = container.read(titleServiceProvider);
    const view = SearchableProviders([]);

    // The ref matches the second add-on: it is asked first, and answers.
    final matched = StremioTitle(
      'movie',
      'x1',
      addonRef: stremioAddonRef(other.id),
      name: 'X',
    );
    final ready = service.resolve(matched, view) as ResolutionReady;
    expect(ready.addon?.id, other.id);
    final asked = service.askedAddons(matched, ready);
    expect(asked.map((addon) => addon.name), ['Bee', 'Keyed']);
    expect('$asked', isNot(contains('k3y')));
    final fromOther = (await service.load(matched, ready, scope: CallScope()))!;
    expect(http.requests.map((r) => r.url), [_metaAt(_other, 'x1')]);
    expect(fromOther.item.title, 'From Bee');
    expect(fromOther.item.provider, 'Bee');
    expect(fromOther.item.addonUrl, other.manifestUrl);
    expect(fromOther.item.source, 'addon');
    final origin = fromOther.origin as StremioOrigin;
    expect(origin.addon.id, other.id);
    expect(origin.listedBy?.id, other.id);
    expect(origin.meta.id, 'x1');

    // The one that listed it has nothing of it, and another describes it.
    http
      ..answer(_metaAt(_keyed, 'x5'), _meta('x5', 'From the keyed one'))
      ..answer(_metaAt(_other, 'x5'), '{}')
      ..requests.clear();
    final elsewhere = StremioTitle(
      'movie',
      'x5',
      addonRef: stremioAddonRef(other.id),
    );
    final described = await service.load(
      elsewhere,
      service.resolve(elsewhere, view) as ResolutionReady,
      scope: CallScope(),
    );
    final from = described!.origin as StremioOrigin;
    expect((from.addon.id, from.listedBy?.id), (keyed.id, other.id));
    http.requests.clear();

    // No add-on has its ref, or the title names none: the chain from the
    // first, which answers. Each case asks an id of its own, since the
    // runtime keeps each meta it was given.
    for (final title in [
      const StremioTitle('movie', 'x3', addonRef: 'ffffffffffffffff'),
      const StremioTitle('movie', 'x4'),
    ]) {
      http
        ..answer(
          _metaAt(_keyed, title.id),
          _meta(title.id, 'From the keyed one'),
        )
        ..answer(_metaAt(_other, title.id), _meta(title.id, 'From Bee'))
        ..requests.clear();
      final none = service.resolve(title, view) as ResolutionReady;
      expect(none.addon, isNull);
      expect(none.provider, isNull);
      final fromFirst = (await service.load(title, none, scope: CallScope()))!;
      expect(http.requests.map((r) => r.url), [_metaAt(_keyed, title.id)]);
      expect(fromFirst.item.title, 'From the keyed one');
      expect(fromFirst.item.addonUrl, keyed.manifestUrl);
      expect((fromFirst.origin as StremioOrigin).addon.id, keyed.id);
      expect((fromFirst.origin as StremioOrigin).listedBy, isNull);
      // Review Focus 5: what a log can hold names the add-on by its host.
      for (final text in ['$none', '${fromFirst.origin}', '$fromFirst']) {
        expect(text, isNot(contains('k3y')), reason: text);
      }
    }

    // No add-on has the meta, and the id is no IMDb id, so no Cinemeta.
    final nowhere = service.resolve(
      const StremioTitle('movie', 'x2'),
      view,
    ) as ResolutionReady;
    expect(
      await service.load(
        const StremioTitle('movie', 'x2'),
        nowhere,
        scope: CallScope(),
      ),
      isNull,
    );
  });

  test('resolve: ready, waiting, failed, missing, off', () {
    final http = FakeExtensionHttp();
    final container = _stremioContainer(http);
    final keyed = _metaAddon(_keyed, 'Keyed');
    final off = _metaAddon(_other, 'Off', enabled: false);
    container.read(stremioRuntimeProvider).setAddons([keyed, off]);
    final service = container.read(titleServiceProvider);
    const sky = ExtensionId(ExtensionSystem.skystream, 'com.test.subs');
    const cs = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Alpha');
    const base = ProviderTitle(sky, 'https://site.test/1');
    const sub = ProviderTitle(sky, 'https://site.test/1', provider: 'two');
    const csTitle = ProviderTitle(
      cs,
      'https://alpha.test/1',
      provider: 'Alpha',
    );

    // Ready: the entry of that very provider.
    final two = _entry(sky, provider: 'two');
    final alpha = _entry(cs, provider: 'Alpha');
    final ready = SearchableProviders([
      _entry(sky, provider: 'one'),
      two,
      alpha,
    ]);
    expect(service.resolve(sub, ready), ResolutionReady(provider: two));
    expect(service.resolve(csTitle, ready), ResolutionReady(provider: alpha));

    // Waiting: a pending plugin's one entry stands for each provider.
    final pending = SearchableProviders([
      _entry(sky, state: SearchableState.pending),
      _entry(cs, state: SearchableState.pending),
    ]);
    expect(service.resolve(sub, pending), const ResolutionWaiting());
    expect(service.resolve(base, pending), const ResolutionWaiting());
    expect(service.resolve(csTitle, pending), const ResolutionWaiting());

    // Failed: the view marks it failed, since it couldn't load.
    final failed = SearchableProviders([
      _entry(sky, state: SearchableState.failed),
    ]);
    expect(
      service.resolve(sub, failed),
      const ResolutionUnavailable(failedToLoad: true),
    );

    // Missing: no entry, or a provider a ready plugin no longer serves
    // (Ruling 2J-40): never its base provider in its place.
    const missing = ResolutionUnavailable(failedToLoad: false);
    expect(service.resolve(sub, const SearchableProviders([])), missing);
    expect(
      service.resolve(csTitle, SearchableProviders([_entry(sky)])),
      missing,
    );
    final baseOnly = SearchableProviders([_entry(sky)]);
    expect(
      service.resolve(base, baseOnly),
      ResolutionReady(provider: _entry(sky)),
    );
    expect(service.resolve(sub, baseOnly), missing);
    expect(
      service.resolve(
        csTitle,
        SearchableProviders([_entry(cs, provider: 'Beta')]),
      ),
      missing,
    );

    // A Stremio title: waiting while an add-on row is pending, else ready,
    // with the enabled add-on its ref matches, or none.
    final keyedTitle = StremioTitle(
      'movie',
      'x1',
      addonRef: stremioAddonRef(keyed.id),
    );
    final offTitle = StremioTitle(
      'movie',
      'x1',
      addonRef: stremioAddonRef(off.id),
    );
    expect(
      service.resolve(
        keyedTitle,
        const SearchableProviders([], stremioPending: true),
      ),
      const ResolutionWaiting(),
    );
    final matched = service.resolve(keyedTitle, const SearchableProviders([]));
    expect(matched, isA<ResolutionReady>());
    expect((matched as ResolutionReady).addon?.id, keyed.id);
    // Review Focus 5: the resolution that holds the keyed add-on prints its
    // host alone (Ruling 2J-51 (5)).
    expect('$matched', isNot(contains('k3y')));
    expect('$matched', contains('stremio:h.test'));
    expect(
      service.resolve(offTitle, const SearchableProviders([])),
      const ResolutionReady(),
      reason: 'a switched-off add-on matches nothing',
    );
    expect(
      service.resolve(
        const StremioTitle('movie', 'x1'),
        const SearchableProviders([]),
      ),
      const ResolutionReady(),
    );

    // Off: safe start asks nothing, of either kind.
    const safe = SearchableProviders([], safeStart: true);
    expect(service.resolve(sub, safe), const ResolutionOff());
    expect(service.resolve(keyedTitle, safe), const ResolutionOff());
    expect(http.requests, isEmpty, reason: 'resolve asks nothing');
  });

  // Ruling 2J-51 (1): a page that goes cancels its scope, and that cancel
  // must reach the runtime's call, or the call runs on to its own timeout:
  // the pool's 90 s, CloudStream's 60 s on TV-low's one slot, which the next
  // title or search waits behind, or the listing add-on's 40 s.
  test("the page's scope reaches each runtime's call: cancelling it ends a "
      'SkyStream load, a CloudStream load and a Stremio meta', () async {
    final engine = FakeCs3Engine()..held.add('load');
    addTearDown(engine.close);
    final http = _HeldHttp();
    final (:container, :scheduler) = _allRuntimes(http);
    const never = 'com.test.never';
    await container
        .read(skyStreamRuntimeProvider)
        .register(
          SkyStreamPluginSource(
            packageName: never,
            version: 1,
            manifest: const {
              'packageName': never,
              'name': 'Never',
              'baseUrl': 'https://never.test',
            },
            script: 'function load(url, cb) { /* never answers */ }',
          ),
        );
    _registerAlpha(container);
    container.read(stremioRuntimeProvider).setAddons([
      _metaAddon(_other, 'Bee'),
    ]);
    const neverPlugin = ExtensionId(ExtensionSystem.skystream, never);
    final service = container.read(titleServiceProvider);

    // SkyStream: its load in flight on the pool, which never answers.
    final skyScope = CallScope();
    final sky = service.load(
      const ProviderTitle(neverPlugin, 'https://never.test/1'),
      ResolutionReady(provider: _entry(neverPlugin)),
      scope: skyScope,
    );
    await _until(() => scheduler.on(ExtensionLane.js).isNotEmpty);
    skyScope.cancel();
    await expectLater(sky.timeout(_ends), throwsA(isA<ExtensionCancelled>()));

    // CloudStream: its load held at the engine.
    final csScope = CallScope();
    final cs = service.load(
      const ProviderTitle(_alpha, 'https://alpha.test/dune', provider: 'Alpha'),
      ResolutionReady(provider: _entry(_alpha, provider: 'Alpha')),
      scope: csScope,
    );
    await engine.until(() => engine.requestsOf('load').isNotEmpty);
    csScope.cancel();
    await expectLater(cs.timeout(_ends), throwsA(isA<ExtensionCancelled>()));

    // Stremio: its meta's request held at the add-on.
    final stremioScope = CallScope();
    final stremio = service.load(
      const StremioTitle('movie', 'x9'),
      const ResolutionReady(),
      scope: stremioScope,
    );
    await _until(() => http.requests.isNotEmpty);
    stremioScope.cancel();
    await expectLater(
      stremio.timeout(_ends),
      throwsA(isA<ExtensionCancelled>()),
    );
  });

  // Ruling 2J-51 (2): a person waits for a title page. At background, a
  // SkyStream load gets the 20 s background timeout and no person waiting,
  // CloudStream's loses its pass through the loaded-set gate, and Stremio's
  // meta asks with nobody waiting.
  test('each load runs at onScreen: a SkyStream load, a CloudStream load and '
      'a Stremio meta', () async {
    final engine = FakeCs3Engine()..held.add('load');
    addTearDown(engine.close);
    final http = FakeExtensionHttp();
    final (:container, :scheduler) = _allRuntimes(http);
    const single = 'com.test.single';
    await container
        .read(skyStreamRuntimeProvider)
        .register(
          SkyStreamPluginSource(
            packageName: single,
            version: 1,
            manifest: const {
              'packageName': single,
              'name': 'Single',
              'baseUrl': 'https://single.test',
            },
            script: _countingScript,
          ),
        );
    _registerAlpha(container);
    container.read(stremioRuntimeProvider).setAddons([
      _metaAddon(_other, 'Bee'),
    ]);
    http.answer(_metaAt(_other, 'x1'), _meta('x1', 'From Bee'));
    const singlePlugin = ExtensionId(ExtensionSystem.skystream, single);
    final service = container.read(titleServiceProvider);

    final fromSky = await service.load(
      const ProviderTitle(singlePlugin, 'https://single.test/title/1'),
      ResolutionReady(provider: _entry(singlePlugin)),
      scope: CallScope(),
    );
    expect(fromSky!.item.title, 'base #1');
    expect(scheduler.on(ExtensionLane.js), isNotEmpty);
    expect(scheduler.on(ExtensionLane.js), everyElement(CallPriority.onScreen));

    final cs = service.load(
      const ProviderTitle(_alpha, 'https://alpha.test/dune', provider: 'Alpha'),
      ResolutionReady(provider: _entry(_alpha, provider: 'Alpha')),
      scope: CallScope(),
    );
    await engine.until(() => engine.requestsOf('load').isNotEmpty);
    engine.requestsOf('load').single.answer({
      'name': 'Dune',
      'type': 'Movie',
      'dataUrl': 'dune-data',
    });
    expect((await cs)!.item.title, 'Dune');
    expect(scheduler.on(ExtensionLane.cloudstream), isNotEmpty);
    expect(
      scheduler.on(ExtensionLane.cloudstream),
      everyElement(CallPriority.onScreen),
    );

    final fromStremio = await service.load(
      const StremioTitle('movie', 'x1'),
      const ResolutionReady(),
      scope: CallScope(),
    );
    expect(fromStremio!.item.title, 'From Bee');
    expect(scheduler.on(ExtensionLane.http), isNotEmpty);
    expect(
      scheduler.on(ExtensionLane.http),
      everyElement(CallPriority.onScreen),
    );
  });
}
