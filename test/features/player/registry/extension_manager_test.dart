// Plan 2I (Task 2I-3; Rulings 2I-3, 2I-4, 2I-5, 2I-19 and 2I-22 (1); Review
// Focus 1, 3 and 4): the registry, v2's ExtensionManager by its name over the
// SkyStream and CloudStream runtimes, and the parser of the stamps 2J's
// launches carry.
//
// - The parser runs on strings alone.
// - The registry runs over real runtimes from the root's rigs, since every
//   runtime is a final class, as the providers view's test runs them:
//   SkyStream's on testJsPool, its plugins in a worker isolate on the host
//   QuickJS library (LIBQUICKJSC_TEST_PATH, which tool/check.sh sets);
//   CloudStream's over a FakeCs3Engine; the preferences in memory. Nothing
//   listens to the registry: each case reads it, as the player does.
// - Under safe start the runtimes are the app's own providers, which the
//   decision builds closed.
//
// Every plugin is a synthetic Dart string, and every address is synthetic.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory;

import 'package:cs3_engine/cs3_engine.dart' show Cs3Client;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        DeviceFacts,
        ExtensionId,
        ExtensionSystem,
        MultimediaItem,
        SafeStartDecision,
        StreamResult;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, ExtensionDataStore, PrefKeys, Preferences;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        CloudStreamPluginSource,
        CloudStreamProviderId,
        CloudStreamProviderInfo,
        CloudStreamRuntime,
        CloudStreamTokens,
        ExtensionCancelled,
        SkyStreamPluginSource,
        SkyStreamRuntime,
        kSkyStreamProvidersKey;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show appDatabaseProvider, appSupportDirectoryProvider, preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart'
    show AppClearanceAccess;
import 'package:skystream/common/extensions/cloudstream_providers.dart'
    show cloudStreamRuntimeProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider, jsPoolProvider, skyStreamRuntimeProvider;
import 'package:skystream/common/extensions/title_service.dart'
    show ProviderOrigin;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/player/data/registry/base_provider.dart'
    show ExtensionScreenEnded, SkyStreamProvider;
import 'package:skystream/features/player/data/registry/extension_manager.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show StreamResolutionException, StreamResolutionFailure, resolvePlayback;

import '../../../app/support/test_cloudstream.dart' show testCloudStreamRuntime;
import '../../../app/support/test_js_pool.dart' show testJsPool;
import '../../../app/support/test_preferences.dart' show testPreferences;
import '../../../support/fake_cs3_engine.dart' show FakeCs3Engine;
import '../../../support/no_stream_addresses.dart' show NoStreamAddresses;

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

/// A plugin whose `loadStreams` answers one stream, at an address named by
/// its namespace's sub-provider (`base` for the base provider) and by the
/// address it was asked for.
const _streamingScript = '''
function loadStreams(url, cb) {
  cb({ success: true, data: [{
    url: 'https://cdn.test/' + (manifest.providerId || 'base') +
      '.m3u8?title=' + encodeURIComponent(url),
    source: 'Auto'
  }] });
}
''';

/// A one-provider SkyStream plugin [packageName], named [name] by its
/// manifest.
SkyStreamPluginSource _source(String packageName, {required String name}) =>
    SkyStreamPluginSource(
      packageName: packageName,
      version: 1,
      manifest: {'packageName': packageName, 'name': name},
      script: _streamingScript,
    );

/// A SkyStream plugin [packageName] named `Subs` that serves the
/// sub-providers [subs], as its manifest declares them.
SkyStreamPluginSource _withSubs(
  String packageName,
  List<Map<String, Object?>> subs,
) => SkyStreamPluginSource(
  packageName: packageName,
  version: 1,
  manifest: {
    'packageName': packageName,
    'name': 'Subs',
    'baseUrl': 'https://site.test',
    'providers': subs,
  },
  script: _streamingScript,
);

/// A dynamic SkyStream plugin [packageName] (`"providers": []`), whose code
/// is a script string.
SkyStreamPluginSource _dynamic(String packageName) => SkyStreamPluginSource(
  packageName: packageName,
  version: 1,
  manifest: {
    'packageName': packageName,
    'name': packageName,
    'providers': const <Object?>[],
  },
  script: 'function getProviders(cb) { cb({ success: true, data: [] }); }',
);

/// The CloudStream plugin [name] of the test repository, with the stored
/// [providers] an install registers it with.
CloudStreamPluginSource _csSource(
  String name, {
  required List<String> providers,
}) => CloudStreamPluginSource(
  id: ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/$name'),
  name: name,
  version: '1',
  repositoryUrl: 'https://repo.test/plugins.json',
  filePath: '$_csRoot/plugins/a1b2c3d4e5/$name.cs3',
  providers: [
    for (final provider in providers) CloudStreamProviderInfo(name: provider),
  ],
);

/// The plugins' storage over the test's database, which counts each read of
/// a dynamic plugin's providers list: `SkyStreamRuntime.providersOf` reads
/// its cache first, so each read is one ask of the list.
final class _ListReads extends ExtensionDataStore {
  _ListReads(super.db);

  /// The package of each read of a providers list, in order.
  final asked = <String>[];

  @override
  Future<String?> get(String key) {
    const suffix = ':$kSkyStreamProvidersKey';
    if (key.endsWith(suffix)) {
      asked.add(key.substring(0, key.length - suffix.length));
    }
    return super.get(key);
  }
}

/// One test's app: the container over the rigs' runtimes, and its inputs.
final class _App {
  _App(this.container, this.prefs, this.engine, this.store);

  final ProviderContainer container;
  final Preferences prefs;
  final FakeCs3Engine engine;
  final _ListReads store;

  SkyStreamRuntime get skyStream => container.read(skyStreamRuntimeProvider);
  CloudStreamRuntime get cloudStream =>
      container.read(cloudStreamRuntimeProvider);

  /// What the registry lists now, read as the player reads it: nothing
  /// listens to it.
  List<SkyStreamProvider> get providers =>
      container.read(extensionManagerProvider.notifier).getAllProviders();

  /// [providers] as `(packageName, name, checkSource)`, in their order.
  List<(String, String, String?)> get listed => [
    for (final provider in providers)
      (provider.packageName, provider.name, provider.checkSource),
  ];

  /// The provider listed now under the stamp [packageName].
  SkyStreamProvider provider(String packageName) =>
      providers.singleWhere((provider) => provider.packageName == packageName);

  /// The links of the CloudStream provider [packageName] for the episode
  /// `dune-data`, its plugin's `loadLinks` answered with [answer], as the
  /// engine answers.
  Future<List<StreamResult>> linksAnswered(
    String packageName,
    Map<String, Object?> answer,
  ) async {
    final asked = engine.requestsOf('loadLinks').length;
    final links = provider(
      packageName,
    ).loadStreams(CloudStreamTokens.episode('dune-data'), scope: CallScope());
    await engine.until(() => engine.requestsOf('loadLinks').length > asked);
    final request = engine.requestsOf('loadLinks').last;
    expect(request.params['provider'], 'Alpha');
    expect(request.params['data'], 'dune-data');
    request.answer(answer);
    return links;
  }
}

/// A container over the rigs' runtimes, as the providers view's test builds
/// one: SkyStream's on [testJsPool], with the plugins' storage over a
/// database in memory, and CloudStream's [testCloudStreamRuntime] over a
/// [FakeCs3Engine] that holds each `loadLinks` for the test to answer. The
/// preferences are in memory. While [broken] holds a system, its runtime's
/// provider throws as it builds, as one that can't be built does.
///
/// After the test, the runtimes close and then the pool they stand on, so
/// their workers have stopped before the container and the database go.
Future<_App> _app({Set<ExtensionSystem> broken = const {}}) async {
  final preferences = await testPreferences();
  final engine = FakeCs3Engine()..held.add('loadLinks');
  addTearDown(engine.close);
  final db = AppDatabase.memory();
  addTearDown(db.close);
  final store = _ListReads(db);
  // Each built pool's and runtime's close, in the order they were built.
  final closes = <Future<void> Function()>[];
  final container = ProviderContainer(
    overrides: [
      preferencesProvider.overrideWithValue(preferences),
      deviceFactsProvider.overrideWithValue(_phone),
      jsPoolProvider.overrideWith((ref) {
        final pool = testJsPool(ref, data: store);
        closes.add(pool.close);
        return pool;
      }),
      skyStreamRuntimeProvider.overrideWith((ref) {
        if (broken.contains(ExtensionSystem.skystream)) {
          throw StateError('no SkyStream runtime here');
        }
        final runtime = SkyStreamRuntime(
          pool: ref.watch(jsPoolProvider),
          data: store,
          addresses: NoStreamAddresses(),
          clearance: const AppClearanceAccess(),
        );
        ref.onDispose(() => unawaited(runtime.close()));
        closes.add(runtime.close);
        return runtime;
      }),
      cloudStreamRuntimeProvider.overrideWith((ref) {
        if (broken.contains(ExtensionSystem.cloudstream)) {
          throw StateError('no CloudStream runtime here');
        }
        final runtime = testCloudStreamRuntime(
          ref,
          startEngine: () => Cs3Client.start(dataDir: '$_csRoot/engine'),
        );
        closes.add(runtime.close);
        return runtime;
      }),
    ],
  );
  addTearDown(() async {
    for (final close in closes.reversed) {
      await close();
    }
    container.dispose();
  });
  return _App(container, preferences, engine, store);
}

/// A container over the app's own runtime providers, with what start-up
/// gives them, on a launch that leaves extensions out: the decision builds
/// each runtime closed, as `jsPoolProvider` closes its pool and
/// `cloudStreamRuntimeProvider` its runtime. Its support folder and database
/// go after the test.
Future<ProviderContainer> _safeStart() async {
  final support = await Directory.systemTemp.createTemp('registry_');
  addTearDown(() => support.delete(recursive: true));
  final db = AppDatabase.memory();
  addTearDown(db.close);
  final container = ProviderContainer(
    overrides: [
      appSupportDirectoryProvider.overrideWithValue(support),
      appDatabaseProvider.overrideWithValue(db),
      preferencesProvider.overrideWithValue(await testPreferences()),
      deviceFactsProvider.overrideWithValue(_phone),
      safeStartDecisionProvider.overrideWithValue(
        const SafeStartDecision(skipExtensions: true, failedStarts: 2),
      ),
      workerErrorReporterProvider.overrideWithValue((worker, error, stack) {}),
      keptAppVersionProvider.overrideWith((ref) => 'test'),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// CloudStream's provider `Alpha` of the plugin `Alpha`, as the registry
/// lists it: its id for its stamp and its check source, and its name.
const _alpha = (
  'cs3:a1b2c3d4e5/Alpha/Alpha',
  'Alpha',
  'cs3:a1b2c3d4e5/Alpha/Alpha',
);

/// The SkyStream plugin `com.test.a`, named `Test A`, as the registry lists
/// it.
const _testA = ('com.test.a', 'Test A', 'js:com_test_a');

void main() {
  group('the parser', () {
    test('a stamp names its origin', () {
      expect(
        providerOriginOf('com.a'),
        const ProviderOrigin(
          plugin: ExtensionId(ExtensionSystem.skystream, 'com.a'),
        ),
      );
      expect(
        providerOriginOf('com.a::x::y'),
        const ProviderOrigin(
          plugin: ExtensionId(ExtensionSystem.skystream, 'com.a'),
          provider: 'x::y',
        ),
      );
      expect(
        providerOriginOf('cs3:0123456789/Plugin/A/B'),
        const ProviderOrigin(
          plugin: ExtensionId(ExtensionSystem.cloudstream, '0123456789/Plugin'),
          provider: 'A/B',
        ),
      );
      for (final stamp in ['', '::x', 'cs3:bad']) {
        expect(providerOriginOf(stamp), isNull, reason: "'$stamp'");
      }
    });

    test("every stamp 2J's title service makes parses back to the origin it "
        'was made from', () {
      // A SkyStream title's stamp, as `AppTitleService` makes it (the
      // `provider:` of the item it loads, in title_service.dart): its plugin's
      // package name, or `<package>::<sub-provider id>`, the id as the plugin
      // gave it.
      String skyStreamStamp(ProviderOrigin origin) => origin.provider == null
          ? origin.plugin.id
          : '${origin.plugin.id}::${origin.provider}';
      const sky = ExtensionSystem.skystream;
      for (final origin in const [
        ProviderOrigin(plugin: ExtensionId(sky, 'com.a')),
        ProviderOrigin(plugin: ExtensionId(sky, 'a-b_c.9')),
        ProviderOrigin(plugin: ExtensionId(sky, 'com.a'), provider: 'one'),
        ProviderOrigin(plugin: ExtensionId(sky, 'com.a'), provider: 'x::y'),
        ProviderOrigin(plugin: ExtensionId(sky, 'com.a'), provider: '::'),
        ProviderOrigin(plugin: ExtensionId(sky, 'com.a'), provider: ':x'),
        ProviderOrigin(plugin: ExtensionId(sky, 'com.a'), provider: ''),
        ProviderOrigin(plugin: ExtensionId(sky, 'com.a'), provider: 'cs3:x/y'),
        ProviderOrigin(plugin: ExtensionId(sky, 'com.a'), provider: 'Ünï d/e'),
      ]) {
        final stamp = skyStreamStamp(origin);
        expect(providerOriginOf(stamp), origin, reason: "'$stamp'");
      }
      // A CloudStream title keeps the runtime's stamp: its provider's id.
      const cs = ExtensionSystem.cloudstream;
      for (final origin in const [
        ProviderOrigin(
          plugin: ExtensionId(cs, 'a1b2c3d4e5/Alpha'),
          provider: 'Alpha',
        ),
        ProviderOrigin(
          plugin: ExtensionId(cs, '0123456789/Plugin'),
          provider: 'A/B',
        ),
        ProviderOrigin(
          plugin: ExtensionId(cs, '0123456789/Plugin'),
          provider: 'A::B',
        ),
        ProviderOrigin(plugin: ExtensionId(cs, 'r/P'), provider: 'Ünï cödé'),
      ]) {
        final stamp = CloudStreamProviderId.format(
          origin.plugin,
          origin.provider!,
        );
        expect(providerOriginOf(stamp), origin, reason: "'$stamp'");
      }
    });
  });

  group('over real runtimes', () {
    test('a plugin registered after a lookup is found at the next one, '
        'nothing listening', () async {
      final app = await _app();
      expect(app.providers, isEmpty);
      await app.skyStream.register(_source('com.test.a', name: 'Test A'));
      expect(app.listed, [_testA]);
    });

    test('each sub-provider is listed under <pkg>::<subId>, by its own name '
        "and its namespace's check source", () async {
      final app = await _app();
      await app.skyStream.register(
        _withSubs('com.test.subs', [
          {'id': 'one', 'name': 'One'},
          {'id': 'a.b', 'name': 'Dotted'},
          {'id': 'blank', 'name': ' '},
        ]),
      );
      expect(app.listed, [
        ('com.test.subs::one', 'One', 'js:com_test_subs__one'),
        // The stamp keeps the id as the plugin gave it; the check source is
        // its namespace's.
        ('com.test.subs::a.b', 'Dotted', 'js:com_test_subs__a_b'),
        // A blank name is the plugin's (Ruling 2J-38).
        ('com.test.subs::blank', 'Subs', 'js:com_test_subs__blank'),
      ]);
    });

    test('a dynamic plugin whose list is unread lists nothing, and its '
        'providers once the list is read', () async {
      final app = await _app();
      // Its list for version 1 is in the runtime's cache, so reading it runs
      // no plugin code.
      await app.store.set(
        'com.test.dyn:$kSkyStreamProvidersKey',
        jsonEncode({
          'version': 1,
          'providers': [
            {'id': 'one', 'name': 'One'},
            {'id': 'two', 'name': 'Two'},
          ],
        }),
      );
      await app.skyStream.register(_dynamic('com.test.dyn'));
      expect(app.listed, isEmpty);
      expect(app.store.asked, isEmpty, reason: 'the registry asks no list');

      await app.skyStream.providersOf('com.test.dyn');
      expect(app.listed, [
        ('com.test.dyn::one', 'One', 'js:com_test_dyn__one'),
        ('com.test.dyn::two', 'Two', 'js:com_test_dyn__two'),
      ]);
      expect(app.store.asked, ['com.test.dyn']);
    });

    test("CloudStream's providers are listed by id while CloudStream is on, "
        'and none while it is off', () async {
      final app = await _app();
      await app.skyStream.register(_source('com.test.a', name: 'Test A'));
      app.cloudStream.register(_csSource('Alpha', providers: ['Alpha', 'B/C']));
      const bc = (
        'cs3:a1b2c3d4e5/Alpha/B/C',
        'B/C',
        'cs3:a1b2c3d4e5/Alpha/B/C',
      );
      // SkyStream's come first, then CloudStream's, each in its order.
      expect(app.listed, [_testA, _alpha, bc]);

      await app.prefs.set(PrefKeys.cloudStreamEnabled, false);
      expect(app.listed, [_testA]);
      await app.prefs.set(PrefKeys.cloudStreamEnabled, true);
      expect(app.listed, [_testA, _alpha, bc]);
    });

    test('a blank-named CloudStream provider is not listed, and its stamp '
        'ends noProvider', () async {
      final app = await _app();
      // The blank one's id, `cs3:a1b2c3d4e5/Alpha/`, names no provider: the
      // parser refuses an empty name, and so does the runtime's own lookup.
      app.cloudStream.register(_csSource('Alpha', providers: ['', 'Beta']));
      talker.cleanHistory();
      expect(app.listed, [
        ('cs3:a1b2c3d4e5/Alpha/Beta', 'Beta', 'cs3:a1b2c3d4e5/Alpha/Beta'),
      ]);
      // The skip is logged by its kind alone: no name, and no address.
      final logged = [for (final line in talker.history) line.message ?? ''];
      expect(logged, contains(contains('CloudStream')));
      expect(logged, everyElement(isNot(contains('a1b2c3d4e5'))));
      expect(logged, everyElement(isNot(contains('Alpha'))));

      await expectLater(
        resolvePlayback(
          read: app.container.read,
          item: MultimediaItem(
            title: 'A Film',
            url: 'https://alpha.test/film/1',
            posterUrl: '',
            provider: 'cs3:a1b2c3d4e5/Alpha/',
          ),
          videoUrl: CloudStreamTokens.episode('dune-data'),
          scope: CallScope(),
          probeCandidates: 0,
        ),
        throwsA(
          isA<StreamResolutionException>().having(
            (e) => e.failure,
            'failure',
            StreamResolutionFailure.noProvider,
          ),
        ),
      );
    });

    test('a provider left out is warned of once for the registry\'s life, '
        'however often it is looked up', () async {
      final app = await _app();
      app.cloudStream.register(_csSource('Alpha', providers: ['', 'Beta']));
      talker.cleanHistory();
      // The player looks up on each rebuild while it waits, and on a tick.
      for (var lookup = 0; lookup < 3; lookup++) {
        expect(app.listed, hasLength(1));
      }
      final warnings = [
        for (final line in talker.history)
          if (line.message case final message?
              when message.startsWith('Registry:'))
            message,
      ];
      expect(warnings, hasLength(1));
    });

    test("loadStreams asks the runtime's provider of its stamp and gives its "
        'links', () async {
      final app = await _app();
      await app.skyStream.register(
        _withSubs('com.test.subs', [
          {'id': 'one', 'name': 'One'},
          {'id': 'two', 'name': 'Two'},
        ]),
      );
      app.cloudStream.register(_csSource('Alpha', providers: ['Alpha']));

      final fromTwo = await app
          .provider('com.test.subs::two')
          .loadStreams('https://site.test/title/1', scope: CallScope());
      expect(
        fromTwo.single.url,
        'https://cdn.test/two.m3u8?title=https%3A%2F%2Fsite.test%2Ftitle%2F1',
      );

      final fromAlpha = await app.linksAnswered(_alpha.$1, {
        'links': [
          {'url': 'https://alpha.test/v.m3u8', 'name': 'Server'},
        ],
      });
      expect(fromAlpha.single.url, 'https://alpha.test/v.m3u8');
    });

    test('links asked for ahead of time come up in nobody\'s way: the runtimes '
        'count nobody as waiting', () async {
      final app = await _app();
      await app.skyStream.register(_source('com.test.a', name: 'Test A'));
      app.cloudStream.register(_csSource('Alpha', providers: ['Alpha']));
      final alpha = app.provider(_alpha.$1);

      for (final (ask, waited) in [
        (alpha.loadStreams, true),
        (alpha.loadStreamsAhead, false),
      ]) {
        final before = app.engine.requestsOf('loadLinks').length;
        final links = ask(
          CloudStreamTokens.episode('dune-data'),
          scope: CallScope(),
        );
        await app.engine.until(
          () => app.engine.requestsOf('loadLinks').length > before,
        );
        expect(app.cloudStream.personWaiting, waited);
        app.engine.requestsOf('loadLinks').last.answer({
          'links': [
            {'url': 'https://alpha.test/v.m3u8', 'name': 'Server'},
          ],
        });
        expect((await links)!.single.url, 'https://alpha.test/v.m3u8');
      }

      // A call in the background waits while the scheduler is paused, and only
      // such a call does.
      final scheduler = app.container.read(extensionSchedulerProvider)..pause();
      final plugin = app.provider('com.test.a');
      var came = false;
      final ahead = plugin
          .loadStreamsAhead('https://site.test/title/1', scope: CallScope())
          .whenComplete(() => came = true);
      await plugin.loadStreams('https://site.test/title/1', scope: CallScope());
      expect(came, isFalse);
      scheduler.resume();
      expect(await ahead, hasLength(1));
    });

    test('a CloudStream screen that took Play with no links throws '
        'ExtensionScreenEnded; one with links gives them', () async {
      final app = await _app();
      app.cloudStream.register(_csSource('Alpha', providers: ['Alpha']));

      await expectLater(
        app.linksAnswered(_alpha.$1, {'links': <Object>[], 'fullScreen': true}),
        throwsA(isA<ExtensionScreenEnded>()),
      );
      final linked = await app.linksAnswered(_alpha.$1, {
        'links': [
          {'url': 'https://alpha.test/v.m3u8', 'name': 'Server'},
        ],
      });
      expect(linked.single.url, 'https://alpha.test/v.m3u8');
    });

    test('a failure passes as it is: a provider its runtime stopped serving '
        'between the lookup and the call ends ExtensionCancelled', () async {
      final app = await _app();
      await app.skyStream.register(_source('com.test.a', name: 'Test A'));
      final provider = app.provider('com.test.a');
      await app.skyStream.unregister('com.test.a');

      await expectLater(
        provider.loadStreams('https://site.test/title/1', scope: CallScope()),
        throwsA(
          isA<ExtensionCancelled>().having(
            (failure) => failure.extension,
            'extension',
            const ExtensionId(ExtensionSystem.skystream, 'com.test.a'),
          ),
        ),
      );
    });

    test(
      "Back ends an ask that is under way, a plugin's and CloudStream's",
      () async {
        final app = await _app();
        await app.skyStream.register(
          SkyStreamPluginSource(
            packageName: 'com.test.slow',
            version: 1,
            manifest: const {'packageName': 'com.test.slow', 'name': 'Slow'},
            // It never answers.
            script: 'function loadStreams(url, cb) {}',
          ),
        );
        app.cloudStream.register(_csSource('Alpha', providers: ['Alpha']));

        for (final (stamp, begun) in [
          ('com.test.slow', Future<void>.value),
          (
            _alpha.$1,
            () => app.engine.until(
              () => app.engine.requestsOf('loadLinks').isNotEmpty,
            ),
          ),
        ]) {
          final scope = CallScope();
          final links = app
              .provider(stamp)
              .loadStreams('https://site.test/title/1', scope: scope);
          await begun();
          scope.cancel();
          await expectLater(
            links,
            throwsA(isA<ExtensionCancelled>()),
            reason: stamp,
          );
        }
      },
    );

    test('the runtimes are read at each call, never watched: a runtime built '
        'again builds no registry again', () async {
      final app = await _app();
      await app.skyStream.register(_source('com.test.a', name: 'Test A'));
      expect(app.listed, [_testA]);
      final built = app.container.read(extensionManagerProvider);

      app.container.invalidate(skyStreamRuntimeProvider);
      // The next lookup reads the runtime built again, which has registered
      // nothing yet, and the registry isn't built again under it.
      expect(app.listed, isEmpty);
      expect(app.container.read(extensionManagerProvider), same(built));
    });

    test('runtimes closed from the start, as under safe start, list nothing, '
        'and a stamped resolve with no list ends noProvider', () async {
      final container = await _safeStart();
      // Nothing is waited for: no join runs, so nothing is registered.
      expect(
        container.read(extensionManagerProvider.notifier).getAllProviders(),
        isEmpty,
      );
      // Each runtime was built as the decision builds it, closed, and serves
      // nothing: a build that failed would throw at these reads.
      expect(container.read(skyStreamRuntimeProvider).registered, isEmpty);
      expect(container.read(cloudStreamRuntimeProvider).providers(), isEmpty);
      await expectLater(
        resolvePlayback(
          read: container.read,
          item: MultimediaItem(
            title: 'A Film',
            url: 'https://site.test/film/1',
            posterUrl: '',
            provider: 'com.test.a',
          ),
          videoUrl: 'https://site.test/film/1',
          scope: CallScope(),
          probeCandidates: 0,
        ),
        throwsA(
          isA<StreamResolutionException>().having(
            (e) => e.failure,
            'failure',
            StreamResolutionFailure.noProvider,
          ),
        ),
      );
    });

    // A case for each runtime that breaks, so that each opens one database:
    // drift warns of two open at once.
    group('a runtime that throws as it builds lists nothing, and the other '
        'still lists', () {
      test("SkyStream's: CloudStream still lists", () async {
        final app = await _app(broken: {ExtensionSystem.skystream});
        app.cloudStream.register(_csSource('Alpha', providers: ['Alpha']));
        expect(app.listed, [_alpha]);
      });

      test("CloudStream's: SkyStream still lists", () async {
        final app = await _app(broken: {ExtensionSystem.cloudstream});
        await app.skyStream.register(_source('com.test.a', name: 'Test A'));
        expect(app.listed, [_testA]);
      });
    });

    test('activeProviderProvider is null', () async {
      final app = await _app();
      await app.skyStream.register(_source('com.test.a', name: 'Test A'));
      expect(app.listed, [_testA]);
      expect(app.container.read(activeProviderProvider), isNull);
    });
  });
}
