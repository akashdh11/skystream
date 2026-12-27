// Plan 2J (Task 2J-9; Ruling 2J-8; Ruling 2J-23's M17): the app's sources
// calls, over the runtimes as the app builds them. A provider's links come
// from its namespace, or its provider by name, with CloudStream's "its own
// screen took Play", the provider found by the one lookup the title service
// loads by (servedProviderOf); Stremio's and Nuvio's fan-outs are narrowed,
// and asked past their kept answers, as the panel asks. Every call runs under
// the panel's scope, at the runtimes' default priority, `sources`: never
// `background`, a Nuvio fan-out included, on the low class too (2E's carry).
// The links of an episode that nobody waits for yet are asked for at
// `background`, where nothing may come up over the picture (plan 4D, 4D-10).
//
// Every runtime is a final class (Ruling 2J-23, M5), so each runs as the
// title service's test runs it: SkyStream on a real pool, its plugins in a
// worker isolate on the host QuickJS library (LIBQUICKJSC_TEST_PATH, which
// tool/check.sh sets); CloudStream over a FakeCs3Engine; Stremio and Nuvio
// over a fake HTTP port. The scheduler under them keeps each call's lane and
// priority. Every address and key is synthetic.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:io' show Directory;

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        ExtensionDataStore,
        ExtensionIds,
        NuvioSettingsStore,
        PrefKeys;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider, jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart'
    show nuvioRuntimeProvider, nuvioTmdbKeyOf;
import 'package:skystream/common/extensions/sources_calls.dart';
import 'package:skystream/common/extensions/stremio_providers.dart'
    show stremioRuntimeProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show
        ProviderOrigin,
        ServedCloudStream,
        ServedProvider,
        ServedSkyStream,
        servedProviderOf;

import '../../app/support/test_cloudstream.dart';
import '../../app/support/test_js_pool.dart';
import '../../app/support/test_preferences.dart';
import '../../support/fake_cs3_engine.dart';
import '../../support/fake_extension_http.dart';
import '../../support/memory_secure_store.dart';
import '../../support/recording_scheduler.dart';

/// A phone with 1 GB, which says it is low on memory: the low class, whose
/// Nuvio gate has one place (2E's carry).
const _low = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: true,
  is32BitUserland: false,
  totalRamMb: 1024,
);

/// A container on [_low] over a [RecordingScheduler] sized for it, which
/// keeps the lane and the priority of every call it runs, and [overrides],
/// disposed after the test.
({ProviderContainer container, RecordingScheduler scheduler}) _container(
  List<Override> overrides,
) {
  final scheduler = RecordingScheduler.sizedFor(_low);
  final container = ProviderContainer(
    overrides: [
      deviceFactsProvider.overrideWithValue(_low),
      extensionSchedulerProvider.overrideWithValue(scheduler),
      ...overrides,
    ],
  );
  addTearDown(() async {
    container.dispose();
    await scheduler.close();
  });
  return (container: container, scheduler: scheduler);
}

/// The calls over [container]'s runtimes, as the app builds them, with no
/// TMDB key of the person's.
SourcesCalls _calls(ProviderContainer container) => AppSourcesCalls(
  skyStream: () => container.read(skyStreamRuntimeProvider),
  cloudStream: () => container.read(cloudStreamRuntimeProvider),
  stremio: () => container.read(stremioRuntimeProvider),
  nuvio: () => container.read(nuvioRuntimeProvider),
  tmdbKey: () => '',
);

/// A plugin whose `loadStreams` answers one stream, at an address named by
/// its namespace's sub-provider (`base` for the base provider).
const _streamingScript = '''
function loadStreams(url, cb) {
  cb({ success: true, data: [{
    url: 'https://cdn.test/' + (manifest.providerId || 'base') + '.m3u8',
    source: 'Auto'
  }] });
}
''';

/// An add-on at [url] that serves streams for films.
StremioAddon _streamAddon(
  String url, {
  List<Object> resources = const ['stream'],
  List<String> types = const ['movie'],
  List<String>? idPrefixes,
  bool enabled = true,
}) => StremioAddon(
  id: ExtensionIds.stremio(url),
  enabled: enabled,
  manifestUrl: StremioAddress.normalize(url),
  manifest: StremioManifest.parse({
    'id': 'test.${Uri.parse(url).host}',
    'name': Uri.parse(url).host,
    'version': '1.0.0',
    'resources': resources,
    'types': types,
    'idPrefixes': ?idPrefixes,
  }),
);

/// The settings of Nuvio's scrapers, which only a run of one that has some reads.
final class _NoNuvioSettings extends Fake implements NuvioSettingsStore {}

void main() {
  test("a provider's links come from its namespace, the base one or a "
      "sub-provider's, under the panel's scope at sources; a provider its "
      'runtime no longer serves is asked nothing', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final (:container, :scheduler) = _container([
      jsPoolProvider.overrideWith(
        (ref) => testJsPool(ref, data: ExtensionDataStore(db)),
      ),
      skyStreamRuntimeProvider.overrideWith(testSkyStreamRuntime),
    ]);
    addTearDown(() async {
      await container.read(skyStreamRuntimeProvider).close();
      await container.read(jsPoolProvider).close();
    });
    // A plugin with sub-providers has a namespace for each, and none of its
    // own; a plugin with none has its own.
    const package = 'com.test.subs';
    const single = 'com.test.single';
    final runtime = container.read(skyStreamRuntimeProvider);
    await runtime.register(
      SkyStreamPluginSource(
        packageName: package,
        version: 1,
        manifest: const {
          'packageName': package,
          'name': 'Subs',
          'baseUrl': 'https://site.test',
          'providers': [
            {'id': 'one', 'name': 'One'},
          ],
        },
        script: _streamingScript,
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
        script: _streamingScript,
      ),
    );
    const plugin = ExtensionId(ExtensionSystem.skystream, package);
    const singlePlugin = ExtensionId(ExtensionSystem.skystream, single);
    final calls = _calls(container);

    final fromOne = await calls.providerStreams(
      const ProviderOrigin(plugin: plugin, provider: 'one'),
      'https://site.test/title/1',
      scope: CallScope(),
    );
    expect(fromOne.streams.single.url, 'https://cdn.test/one.m3u8');
    expect(fromOne.screenTookPlay, isFalse);
    final fromBase = await calls.providerStreams(
      const ProviderOrigin(plugin: singlePlugin),
      'https://single.test/title/1',
      scope: CallScope(),
    );
    expect(fromBase.streams.single.url, 'https://cdn.test/base.m3u8');
    expect(scheduler.on(ExtensionLane.js), isNotEmpty);
    expect(scheduler.on(ExtensionLane.js), everyElement(CallPriority.sources));

    // The panel's scope, cancelled, ends the call.
    await expectLater(
      calls.providerStreams(
        const ProviderOrigin(plugin: plugin, provider: 'one'),
        'https://site.test/title/1',
        scope: CallScope()..cancel(),
      ),
      throwsA(isA<ExtensionCancelled>()),
    );
    await expectLater(
      calls.providerStreams(
        const ProviderOrigin(plugin: plugin, provider: 'two'),
        'https://site.test/title/1',
        scope: CallScope(),
      ),
      throwsA(isA<ExtensionCancelled>()),
    );
  });

  test("a CloudStream provider's links come by its name at sources, and say "
      'when its own screen took Play', () async {
    final engine = FakeCs3Engine()..held.add('loadLinks');
    addTearDown(engine.close);
    final (:container, :scheduler) = _container([
      cloudStreamRuntimeProvider.overrideWith(
        (ref) => testCloudStreamRuntime(
          ref,
          startEngine: () => Cs3Client.start(
            dataDir: '/data/support/extensions/cloudstream/engine',
          ),
        ),
      ),
    ]);
    const plugin = ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/Alpha');
    container
        .read(cloudStreamRuntimeProvider)
        .register(
          const CloudStreamPluginSource(
            id: plugin,
            name: 'Alpha',
            version: '1',
            repositoryUrl: 'https://repo.test/plugins.json',
            filePath: '/data/support/extensions/cloudstream/plugins/Alpha.cs3',
            providers: [CloudStreamProviderInfo(name: 'Alpha')],
          ),
        );
    final calls = _calls(container);
    const origin = ProviderOrigin(plugin: plugin, provider: 'Alpha');

    Future<({List<StreamResult> streams, bool screenTookPlay})> ask(
      Map<String, Object?> answer,
    ) async {
      final asked = engine.requestsOf('loadLinks').length;
      final links = calls.providerStreams(
        origin,
        CloudStreamTokens.episode('dune-data'),
        scope: CallScope(),
      );
      await engine.until(() => engine.requestsOf('loadLinks').length > asked);
      final request = engine.requestsOf('loadLinks').last;
      expect(request.params['provider'], 'Alpha');
      expect(request.params['data'], 'dune-data');
      request.answer(answer);
      return links;
    }

    final played = await ask({'links': <Object>[], 'fullScreen': true});
    expect(played.streams, isEmpty);
    expect(played.screenTookPlay, isTrue);
    final linked = await ask({
      'links': [
        {'url': 'https://alpha.test/v.m3u8', 'name': 'Server'},
      ],
    });
    expect(linked.streams.single.url, 'https://alpha.test/v.m3u8');
    expect(linked.screenTookPlay, isFalse);
    expect(scheduler.on(ExtensionLane.cloudstream), isNotEmpty);
    expect(
      scheduler.on(ExtensionLane.cloudstream),
      everyElement(CallPriority.sources),
    );
  });

  test('the panel finds its provider by the lookup the title page loaded '
      "it by: SkyStream's base or sub-provider namespace, CloudStream's "
      'provider by its id, from that runtime alone; one not served is '
      'cancelled, and a Stremio or a Nuvio origin names none', () async {
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final engine = FakeCs3Engine();
    addTearDown(engine.close);
    final (:container, scheduler: _) = _container([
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
    ]);
    addTearDown(() async {
      await container.read(skyStreamRuntimeProvider).close();
      await container.read(jsPoolProvider).close();
    });
    // As in the first case: a namespace for each sub-provider and none of
    // the plugin's own, or the plugin's own when it has none.
    const package = 'com.test.subs';
    const single = 'com.test.single';
    final skyStream = container.read(skyStreamRuntimeProvider);
    await skyStream.register(
      SkyStreamPluginSource(
        packageName: package,
        version: 1,
        manifest: const {
          'packageName': package,
          'name': 'Subs',
          'baseUrl': 'https://site.test',
          'providers': [
            {'id': 'one', 'name': 'One'},
          ],
        },
        script: _streamingScript,
      ),
    );
    await skyStream.register(
      SkyStreamPluginSource(
        packageName: single,
        version: 1,
        manifest: const {
          'packageName': single,
          'name': 'Single',
          'baseUrl': 'https://single.test',
        },
        script: _streamingScript,
      ),
    );
    const csPlugin = ExtensionId(
      ExtensionSystem.cloudstream,
      'a1b2c3d4e5/Alpha',
    );
    final cloudStream = container.read(cloudStreamRuntimeProvider)
      ..register(
        const CloudStreamPluginSource(
          id: csPlugin,
          name: 'Alpha',
          version: '1',
          repositoryUrl: 'https://repo.test/plugins.json',
          filePath: '/data/support/extensions/cloudstream/plugins/Alpha.cs3',
          providers: [CloudStreamProviderInfo(name: 'Alpha')],
        ),
      );
    // Each origin is looked up in its own system's runtime: reading the other
    // one fails the case.
    ServedProvider skyStreamOf(ProviderOrigin origin) => servedProviderOf(
      origin,
      skyStream: () => skyStream,
      cloudStream: () => fail('a SkyStream origin read CloudStream'),
    );
    ServedProvider cloudStreamOf(ProviderOrigin origin) => servedProviderOf(
      origin,
      skyStream: () => fail('a CloudStream origin read SkyStream'),
      cloudStream: () => cloudStream,
    );
    Matcher cancelled(ExtensionId plugin) => throwsA(
      isA<ExtensionCancelled>().having(
        (failure) => failure.extension,
        'extension',
        plugin,
      ),
    );

    const subs = ExtensionId(ExtensionSystem.skystream, package);
    const lone = ExtensionId(ExtensionSystem.skystream, single);
    expect(
      skyStreamOf(const ProviderOrigin(plugin: subs, provider: 'one')),
      isA<ServedSkyStream>()
          .having(
            (served) => served.provider.namespace,
            'namespace',
            'com_test_subs__one',
          )
          .having((served) => served.provider.providerId, 'providerId', 'one'),
    );
    expect(
      skyStreamOf(const ProviderOrigin(plugin: lone)),
      isA<ServedSkyStream>()
          .having(
            (served) => served.provider.namespace,
            'namespace',
            'com_test_single',
          )
          .having((served) => served.provider.providerId, 'providerId', null),
    );
    // A sub-provider the plugin doesn't declare, and the base provider of a
    // plugin with sub-providers, which has none.
    expect(
      () => skyStreamOf(const ProviderOrigin(plugin: subs, provider: 'two')),
      cancelled(subs),
    );
    expect(
      () => skyStreamOf(const ProviderOrigin(plugin: subs)),
      cancelled(subs),
    );

    expect(
      cloudStreamOf(const ProviderOrigin(plugin: csPlugin, provider: 'Alpha')),
      isA<ServedCloudStream>().having(
        (served) => served.provider.id,
        'id',
        CloudStreamProviderId.format(csPlugin, 'Alpha'),
      ),
    );
    // A provider the plugin doesn't list, and none named.
    expect(
      () => cloudStreamOf(
        const ProviderOrigin(plugin: csPlugin, provider: 'Beta'),
      ),
      cancelled(csPlugin),
    );
    expect(
      () => cloudStreamOf(const ProviderOrigin(plugin: csPlugin)),
      cancelled(csPlugin),
    );
    // The lookup never starts the engine.
    expect(engine.starts, 0);

    // A Stremio add-on or a Nuvio scraper is no provider: an error of the
    // caller's, which reads neither runtime.
    for (final plugin in [
      ExtensionIds.stremio('https://a.test/manifest.json'),
      ExtensionIds.nuvio('https://n.test/manifest.json', 'scraper'),
    ]) {
      expect(
        () => servedProviderOf(
          ProviderOrigin(plugin: plugin, provider: 'x'),
          skyStream: () => fail('${plugin.system.name} read SkyStream'),
          cloudStream: () => fail('${plugin.system.name} read CloudStream'),
        ),
        throwsArgumentError,
      );
    }
  });

  test("Stremio's fan-out walks at sources, narrowed to the add-ons asked "
      'again', () async {
    final http = FakeExtensionHttp();
    final (:container, :scheduler) = _container([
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
    final a = _streamAddon('https://a.test/manifest.json');
    final b = _streamAddon('https://b.test/k3y/manifest.json');
    container.read(stremioRuntimeProvider).setAddons([a, b]);
    final calls = _calls(container);
    const request = StremioStreamRequest(type: 'movie', contentId: 'tt0816692');

    final all = await calls
        .stremioStreams(request, scope: CallScope())
        .toList();
    expect(all.last.statuses.map((status) => status.addon), [a.id, b.id]);
    expect(scheduler.on(ExtensionLane.http), hasLength(2));
    expect(
      scheduler.on(ExtensionLane.http),
      everyElement(CallPriority.sources),
    );

    final again = await calls
        .stremioStreams(
          request,
          scope: CallScope(),
          only: {b.id},
          forceRefresh: true,
        )
        .toList();
    expect(again.last.statuses.map((status) => status.addon), [b.id]);
    expect(scheduler.on(ExtensionLane.http), hasLength(3));
    expect(
      scheduler.on(ExtensionLane.http),
      everyElement(CallPriority.sources),
    );
    expect(
      http.requests.map((request) => request.personWaiting),
      everyElement(isTrue),
    );

    // In the background nobody waits, so no request may bring up a check.
    final sent = http.requests.length;
    await calls
        .stremioStreams(
          request,
          scope: CallScope(),
          priority: CallPriority.background,
          forceRefresh: true,
        )
        .toList();
    expect(scheduler.on(ExtensionLane.http), hasLength(5));
    expect(
      scheduler.on(ExtensionLane.http).skip(3),
      everyElement(CallPriority.background),
    );
    expect(http.requests.length, greaterThan(sent));
    expect(
      http.requests.skip(sent).map((request) => request.personWaiting),
      everyElement(isFalse),
    );
  });

  test("Nuvio's fan-out runs at sources, never background, on the low class "
      "(2E's carry; Ruling 2J-23, M17), with the person's key", () async {
    // The runtime logs a lookup that failed through talker, which prints
    // outside a release build.
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = printing);
    final http = FakeExtensionHttp();
    final folder = await Directory.systemTemp.createTemp('2j9_nuvio_');
    addTearDown(() => folder.delete(recursive: true));
    final prefs = await testPreferences({
      PrefKeys.nuvioTmdbApiKey.name: 'k3y-synthetic',
    });
    final (:container, :scheduler) = _container([
      preferencesProvider.overrideWithValue(prefs),
      jsPoolProvider.overrideWith(testJsPool),
      nuvioRuntimeProvider.overrideWith((ref) {
        final scheduler = ref.read(extensionSchedulerProvider);
        final runtime = NuvioRuntime(
          pool: ref.read(jsPoolProvider),
          scheduler: scheduler,
          http: http,
          vault: NuvioSettingsVault(
            secrets: MemorySecureStore(),
            rows: _NoNuvioSettings(),
          ),
          code: NuvioCodeStore(folder, http: http, scheduler: scheduler),
          // Read as the app's runtime reads it.
          tmdbKey: () => nuvioTmdbKeyOf(ref.read(preferencesProvider)),
          platform: 'android',
          ramClass: ref.read(deviceFactsProvider).ramClass,
        );
        ref.onDispose(() => unawaited(runtime.close()));
        return runtime;
      }),
    ]);
    addTearDown(() async {
      await container.read(nuvioRuntimeProvider).close();
      await container.read(jsPoolProvider).close();
    });
    const repository = 'https://repo.test/manifest.json';
    final manifest = NuvioManifest.parse({
      'name': 'Repo',
      'version': '1.0.0',
      'scrapers': [
        {'id': 's1', 'name': 'S1', 'version': '1.0.0', 'filename': 's1.js'},
      ],
    }, repositoryUrl: repository);
    container.read(nuvioRuntimeProvider).setRepositories([
      NuvioRepository(manifestUrl: repository, manifest: manifest),
    ]);
    // Through the app's own provider, as the panel reads it.
    final calls = container.read(sourcesCallsProvider);
    expect(calls.nuvioActive, isTrue);
    expect(calls.hasTmdbKey, isTrue);
    expect(calls.findersOn(ExtensionSystem.nuvio), FindersOn.links);
    expect(calls.idsOn(ExtensionSystem.nuvio), {manifest!.scrapers.single.id});
    container.read(nuvioRuntimeProvider).setEnabled(false);
    expect(calls.nuvioActive, isFalse);
    expect(calls.findersOn(ExtensionSystem.nuvio), FindersOn.off);
    expect(calls.idsOn(ExtensionSystem.nuvio), isEmpty);
    container.read(nuvioRuntimeProvider).setEnabled(true);
    // One that is for other devices can't be switched on here.
    final away = NuvioManifest.parse({
      'name': 'Away',
      'version': '1.0.0',
      'scrapers': [
        {
          'id': 's2',
          'name': 'S2',
          'version': '1.0.0',
          'filename': 's2.js',
          'supportedPlatforms': ['ios'],
        },
      ],
    }, repositoryUrl: 'https://away.test/manifest.json');
    container.read(nuvioRuntimeProvider).setRepositories([
      NuvioRepository(
        manifestUrl: 'https://away.test/manifest.json',
        manifest: away,
      ),
    ]);
    expect(calls.nuvioActive, isFalse);
    expect(calls.findersOn(ExtensionSystem.nuvio), FindersOn.none);
    container.read(nuvioRuntimeProvider).setRepositories([
      NuvioRepository(manifestUrl: repository, manifest: manifest),
    ]);

    final asked = await calls
        .nuvioStreams(
          const NuvioStreamRequest(tmdbId: 'tt0816692', mediaType: 'movie'),
          scope: CallScope(),
        )
        .toList();
    expect(asked.last.isLoading, isFalse);
    expect(asked.last.statuses.single.scraper, manifest.scrapers.single.id);
    // The TMDB lookup of the IMDb id, which only a key allows, and the
    // scraper's code: both at sources, on the low class.
    expect(
      http.requests.map((request) => request.url.host),
      contains('api.themoviedb.org'),
    );
    expect(scheduler.on(ExtensionLane.http), hasLength(greaterThan(1)));
    expect(
      scheduler.calls.map((call) => call.$2),
      everyElement(CallPriority.sources),
    );

    // Narrowed to a scraper it doesn't have, past the cache: nothing runs.
    final before = scheduler.calls.length;
    final narrowed = await calls
        .nuvioStreams(
          const NuvioStreamRequest(tmdbId: '157336', mediaType: 'movie'),
          scope: CallScope(),
          only: {ExtensionIds.nuvio(repository, 'other')},
          fresh: true,
        )
        .toList();
    expect(narrowed.single.statuses, isEmpty);
    expect(scheduler.calls, hasLength(before));

    // In the background it all runs there. That no check comes up then is the
    // runtime's own test (`personWaiting`, nuvio_runtime_test.dart).
    await calls
        .nuvioStreams(
          const NuvioStreamRequest(tmdbId: '157336', mediaType: 'movie'),
          scope: CallScope(),
          priority: CallPriority.background,
        )
        .toList();
    expect(scheduler.calls.length, greaterThan(before));
    expect(
      scheduler.calls.skip(before).map((call) => call.$2),
      everyElement(CallPriority.background),
    );
  });

  test('Stremio and Nuvio are waited for until they are told what is '
      'installed, that nobody is included, and a runtime built in the place '
      'of one that was not after it', () async {
    final prefs = await testPreferences({});
    final (:container, scheduler: _) = _container([
      preferencesProvider.overrideWithValue(prefs),
      stremioRuntimeProvider.overrideWith((ref) {
        final runtime = StremioRuntime(
          scheduler: ref.read(extensionSchedulerProvider),
          http: FakeExtensionHttp(),
          clearance: const AppClearanceAccess(),
          ramClass: ref.read(deviceFactsProvider).ramClass,
        );
        ref.onDispose(() => unawaited(runtime.close()));
        return runtime;
      }),
      jsPoolProvider.overrideWith(testJsPool),
      nuvioRuntimeProvider.overrideWith(testNuvioRuntime),
    ]);
    final calls = container.read(sourcesCallsProvider);
    for (final (system, buildAgain, tell) in [
      (
        ExtensionSystem.stremio,
        () => container.invalidate(stremioRuntimeProvider),
        () => container.read(stremioRuntimeProvider).setAddons(const []),
      ),
      (
        ExtensionSystem.nuvio,
        () => container.invalidate(nuvioRuntimeProvider),
        () => container.read(nuvioRuntimeProvider)
          ..setRepositories(const [])
          ..setChoices(const {}),
      ),
    ]) {
      final first = calls.untilReady(system);
      expect(first, isNotNull, reason: system.name);
      buildAgain();
      await first;
      final second = calls.untilReady(system);
      expect(second, isNotNull, reason: '${system.name}, built again');
      tell();
      await second;
      expect(calls.untilReady(system), isNull, reason: system.name);
    }
  });

  test(
    'counts the add-ons that have links for a TMDB title of a kind, and says '
    'as they are switched on and off',
    () async {
      final (:container, scheduler: _) = _container([
        preferencesProvider.overrideWithValue(await testPreferences({})),
        stremioRuntimeProvider.overrideWith((ref) {
          final runtime = StremioRuntime(
            scheduler: ref.read(extensionSchedulerProvider),
            http: FakeExtensionHttp(),
            clearance: const AppClearanceAccess(),
            ramClass: ref.read(deviceFactsProvider).ramClass,
          );
          ref.onDispose(() => unawaited(runtime.close()));
          return runtime;
        }),
        jsPoolProvider.overrideWith(testJsPool),
        nuvioRuntimeProvider.overrideWith(testNuvioRuntime),
      ]);
      final calls = container.read(sourcesCallsProvider);
      var changes = 0;
      final heard = calls.registriesChanged.listen((_) => changes++);
      addTearDown(heard.cancel);
      int count(TmdbKind? kind) =>
          calls.countFor(ExtensionSystem.stremio, kind: kind);
      await pumpEventQueue();
      expect(count(null), 0);
      FindersOn on() => calls.findersOn(ExtensionSystem.stremio);
      expect(on(), FindersOn.none);

      container.read(stremioRuntimeProvider).setAddons([
        _streamAddon('https://film.test/manifest.json'),
        _streamAddon(
          'https://both.test/manifest.json',
          types: ['movie', 'series'],
          idPrefixes: ['tt'],
        ),
        // One that lists titles, and one with ids of its own.
        _streamAddon('https://list.test/manifest.json', resources: ['catalog']),
        _streamAddon('https://own.test/manifest.json', idPrefixes: ['own:']),
      ]);
      await pumpEventQueue();
      expect(changes, greaterThan(0));
      expect(count(TmdbKind.movie), 2);
      expect(count(TmdbKind.tv), 1);
      expect(count(null), 2);
      expect(on(), FindersOn.links);
      // Not the one that lists titles.
      expect(calls.idsOn(ExtensionSystem.stremio), {
        for (final host in ['film', 'both', 'own'])
          ExtensionIds.stremio('https://$host.test/manifest.json'),
      });
      expect(calls.countFor(ExtensionSystem.nuvio), 0);
      expect(calls.idsOn(ExtensionSystem.nuvio), isEmpty);
      expect(calls.idsOn(ExtensionSystem.skystream), isEmpty);
      expect(calls.findersOn(ExtensionSystem.nuvio), FindersOn.none);
      expect(calls.countFor(ExtensionSystem.skystream), 0);

      // Nobody counts for a film, but not for the same reason.
      for (final (one, says) in [
        (
          _streamAddon('https://live.test/manifest.json', types: ['tv']),
          FindersOn.links,
        ),
        (
          _streamAddon(
            'https://list.test/manifest.json',
            resources: ['catalog'],
          ),
          FindersOn.lists,
        ),
        (
          _streamAddon('https://film.test/manifest.json', enabled: false),
          FindersOn.off,
        ),
        // It is on, but its manifest couldn't be read.
        (
          StremioAddon(
            id: ExtensionIds.stremio('https://torn.test/manifest.json'),
            manifestUrl: 'https://torn.test/manifest.json',
          ),
          FindersOn.lists,
        ),
      ]) {
        container.read(stremioRuntimeProvider).setAddons([one]);
        await pumpEventQueue();
        expect(count(TmdbKind.movie), 0);
        expect(on(), says);
        expect(
          calls.idsOn(ExtensionSystem.stremio),
          says == FindersOn.links ? {one.id} : isEmpty,
        );
      }

      changes = 0;
      container.read(stremioRuntimeProvider).setAddons(const []);
      await pumpEventQueue();
      expect(changes, greaterThan(0));
      expect(count(null), 0);
      expect(on(), FindersOn.none);
    },
  );

  test('Nuvio is active with a scraper to run, and a key is there when one '
      'is set and not blank; neither ever throws', () async {
    final noKey = await testPreferences({PrefKeys.nuvioTmdbApiKey.name: '   '});
    final (:container, scheduler: _) = _container([
      preferencesProvider.overrideWithValue(noKey),
      jsPoolProvider.overrideWith(testJsPool),
      nuvioRuntimeProvider.overrideWith(testNuvioRuntime),
    ]);
    final calls = container.read(sourcesCallsProvider);
    expect(calls.nuvioActive, isFalse, reason: 'no repository');
    expect(calls.hasTmdbKey, isFalse, reason: 'blank, and no app key here');

    // Runtimes that can't be built, and a key that can't be read.
    final broken = AppSourcesCalls(
      skyStream: () => throw StateError('no runtime'),
      cloudStream: () => throw StateError('no runtime'),
      stremio: () => throw StateError('no runtime'),
      nuvio: () => throw StateError('no runtime'),
      tmdbKey: () => throw StateError('no preferences'),
    );
    for (final system in ExtensionSystem.values) {
      expect(broken.untilReady(system), isNull, reason: system.name);
    }
    for (final system in ExtensionSystem.values) {
      expect(broken.findersOn(system), FindersOn.none, reason: system.name);
    }
    expect(broken.nuvioActive, isFalse);
    expect(broken.hasTmdbKey, isFalse);
  });
}
