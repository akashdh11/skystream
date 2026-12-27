// Nuvio's runtime provider (plan 2E-7): a keep-alive runtime over the app's
// scheduler, pool and HTTP, built with the device's RAM class and built again
// (the old one closed, its switch let go of) when the class or the pool
// changes; code in v2's folder, the TMDB key and the platform as v2's
// repository read them; the global switch followed; and closed from the start
// on a launch that leaves extensions out, which sends no request.
//
// The app's client is a Dio whose adapter answers every request 404 and keeps
// what it was asked, so a request that went out is seen. The tests that run a
// scraper start a real worker on the host QuickJS library, which
// tool/check.sh points LIBQUICKJSC_TEST_PATH at. The keys here are synthetic.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io';

import 'package:dio/dio.dart'
    show Dio, HttpClientAdapter, RequestOptions, ResponseBody;
import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        ValueNotifier,
        debugDefaultTargetPlatformOverride,
        debugPrint;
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
        extensionCatalogStoreProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/extensions/app_clearance_access.dart';
import 'package:skystream/common/extensions/app_extension_http.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider, jsPoolProvider;
import 'package:skystream/common/extensions/nuvio_providers.dart';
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
final _mid = _facts(totalRamMb: 4096);
final _high = _facts(totalRamMb: 8192);

const _repo = 'https://repo.test/manifest.json';

/// A scraper that answers one stream, named `from the file`.
const _answering = '''
function getStreams() {
  return Promise.resolve([{ url: 'https://x/', name: 'from the file' }]);
}
module.exports = { getStreams: getStreams };
''';

/// A scraper that loads a page longer than a low or mid device's page cap,
/// which is its HTML budget, and answers the refusal it gets.
const _overlong =
    '''
function getStreams() {
  try {
    cheerio.load('x'.repeat($kNuvioHtmlBudgetMid + 1));
    return [{ url: 'https://x/', name: 'loaded' }];
  } catch (e) {
    return [{ url: 'https://x/', name: e.message }];
  }
}
module.exports = { getStreams: getStreams };
''';

/// Answers 404 to everything but the addresses [answers] names, and keeps
/// what it was asked.
final class _CountingAdapter implements HttpClientAdapter {
  final asked = <Uri>[];

  /// What a request to an address answers, by the address.
  final answers = <String, Future<ResponseBody> Function()>{};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked.add(options.uri);
    final answer = answers['${options.uri}'];
    return answer == null ? ResponseBody.fromString('', 404) : answer();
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

  NuvioRuntime get runtime => container.read(nuvioRuntimeProvider);

  /// Registers one repository listing the scraper `s1` (with [extra]) and
  /// gives its id.
  ExtensionId register(
    NuvioRuntime on, {
    Map<String, Object?> extra = const {},
  }) {
    final manifest = NuvioManifest.parse({
      'name': 'Repo',
      'version': '1.0.0',
      'scrapers': [
        {
          'id': 's1',
          'name': 'S1',
          'version': '1.0.0',
          'filename': 's1.js',
          ...extra,
        },
      ],
    }, repositoryUrl: _repo);
    on.setRepositories([
      NuvioRepository(manifestUrl: _repo, manifest: manifest),
    ]);
    return manifest!.scrapers.single.id;
  }

  /// Keeps [code] as the file of [scraper], `s1` at 1.0.0, in v2's folder, so
  /// a run takes it from there without fetching it.
  void keepCode(ExtensionId scraper, String code) {
    final folder = Directory(p.join(support.path, 'nuvio_plugins'))
      ..createSync(recursive: true);
    File(
      p.join(
        folder.path,
        nuvioCodeFileName(scraper.id.split('/').first, 's1', '1.0.0'),
      ),
    ).writeAsStringSync(code);
  }

  /// A fan-out of [on] for [id], to its end.
  Future<NuvioStreamsProgress> fanOut(NuvioRuntime on, String id) async =>
      (await on
              .streams(
                NuvioStreamRequest(tmdbId: id, mediaType: 'movie'),
                scope: CallScope(),
              )
              .toList())
          .last;
}

/// A container over the real Nuvio provider and the pool under it, with what
/// start-up gives them: the device facts (8 GB unless given), a support
/// folder of its own, the safe-start [decision], the stored [prefs], a
/// database in memory, and the counting client. Disposed after the test.
Future<_App> _app({
  ValueNotifier<DeviceFacts>? facts,
  SafeStartDecision decision = SafeStartDecision.normal,
  Map<String, Object> prefs = const {},
}) async {
  // The runtime logs through talker, which prints outside a release build.
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  addTearDown(() => debugPrint = printing);
  final support = await Directory.systemTemp.createTemp('nuvio_prov_');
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
      workerErrorReporterProvider.overrideWithValue((worker, error, stack) {}),
      skyDioProvider.overrideWith((ref) {
        final dio = Dio()..httpClientAdapter = adapter;
        ref.onDispose(dio.close);
        return dio;
      }),
    ],
  );
  var disposed = false;
  container.read(
    Provider<void>((ref) {
      ref.onDispose(() => disposed = true);
    }),
  );
  addTearDown(() async {
    if (!disposed) {
      if (container.read(nuvioRuntimeProvider.exists)) {
        await container.read(nuvioRuntimeProvider).close();
      }
      if (container.read(jsPoolProvider.exists)) {
        await container.read(jsPoolProvider).close();
      }
      container.dispose();
    }
    for (final db in databases) {
      await db.close();
    }
  });
  return _App(container, adapter, preferences, support);
}

Future<Object> _failureOf(Future<Object?> work) async {
  try {
    await work;
  } on Object catch (error) {
    return error;
  }
  fail('it answered');
}

/// Completes once [done] holds, polling the event queue for 10 s at most.
Future<void> _until(bool Function() done) async {
  final deadline = DateTime.now().add(const Duration(seconds: 10));
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) fail('it never happened');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// The `api_key` the TMDB lookups of [adapter] carried, in order, as text
/// that is not printed on a failure.
List<String> _keysAsked(_CountingAdapter adapter) => [
  for (final uri in adapter.asked)
    if (uri.host == 'api.themoviedb.org') uri.queryParameters['api_key'] ?? '',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TmdbConfig.setUserApiKey(null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('is one keep-alive runtime over the app\'s client, switched on by '
      'default, that asks nothing as it is built', () async {
    final app = await _app();
    final runtime = app.runtime;
    expect(
      identical(app.container.read(nuvioRuntimeProvider), runtime),
      isTrue,
    );
    expect(app.adapter.asked, isEmpty);
    expect(runtime.scrapers, isEmpty);
    // The pool it runs on is the app's own.
    expect(app.container.read(jsPoolProvider.exists), isTrue);
    // Its code comes through the app's client.
    final id = app.register(runtime);
    final last = await app.fanOut(runtime, '1');
    expect(last.statuses.single.scraper, id);
    expect(last.statuses.single.outcome, NuvioRunOutcome.failed);
    expect(app.adapter.asked.map((uri) => '$uri'), ['https://repo.test/s1.js']);
  });

  test('keeps its code in v2\'s folder, <support>/nuvio_plugins, and runs a '
      'scraper from the file there without fetching it', () async {
    final app = await _app();
    final runtime = app.runtime;
    app.keepCode(app.register(runtime), _answering);
    final last = await app.fanOut(runtime, '1');
    expect(last.streams.single.name, 'from the file');
    expect(app.adapter.asked, isEmpty, reason: 'the file was there');
  });

  test('a scraper\'s own requests go through the app\'s client, by the '
      'pool\'s bridge', () async {
    final app = await _app();
    final runtime = app.runtime;
    app.keepCode(app.register(runtime), '''
function getStreams() {
  return fetch('https://site.test/page').then(function (r) {
    return [{ url: 'https://x/', name: 'status:' + r.status }];
  });
}
module.exports = { getStreams: getStreams };
''');
    final last = await app.fanOut(runtime, '1');
    expect(last.streams.single.name, 'status:404');
    expect(app.adapter.asked.map((uri) => '$uri'), ['https://site.test/page']);
  });

  group('the TMDB key', () {
    /// A fan-out for an IMDb id, which asks TMDB's lookup with the key.
    Future<List<String>> lookup(_App app) async {
      final runtime = app.runtime;
      app.register(runtime);
      await app.fanOut(runtime, 'tt0111161');
      return _keysAsked(app.adapter);
    }

    test('is the one set for Nuvio, read at each run', () async {
      TmdbConfig.setUserApiKey('app-key-synthetic');
      final app = await _app(
        prefs: {'nuvio_tmdb_api_key': 'own-key-synthetic'},
      );
      expect(await lookup(app), ['own-key-synthetic']);
      await app.prefs.set(PrefKeys.nuvioTmdbApiKey, 'newer-key-synthetic');
      await app.fanOut(app.runtime, 'tt0111161');
      expect(_keysAsked(app.adapter), [
        'own-key-synthetic',
        'newer-key-synthetic',
      ], reason: 'the key is read each time: the runtime was not rebuilt');
    });

    test('falls back to the app\'s own when none is set', () async {
      TmdbConfig.setUserApiKey('app-key-synthetic');
      expect(await lookup(await _app()), ['app-key-synthetic']);
    });

    test('falls back to the app\'s own when the one set is blank', () async {
      TmdbConfig.setUserApiKey('app-key-synthetic');
      final app = await _app(prefs: {'nuvio_tmdb_api_key': '  \n'});
      expect(await lookup(app), ['app-key-synthetic']);
    });

    test('asks nothing when neither key is set', () async {
      final app = await _app();
      expect(await lookup(app), isEmpty);
    });

    test('is trimmed, as v2 trimmed what it kept', () async {
      final app = await _app(
        prefs: {'nuvio_tmdb_api_key': ' own-key-synthetic '},
      );
      expect(await lookup(app), ['own-key-synthetic']);
    });

    // `== … isTrue`, not `equals`: a failure then never prints a key.
    test('nuvioTmdbKeyOf reads the stored key, else the app\'s', () async {
      TmdbConfig.setUserApiKey('app-key-synthetic');
      expect(
        nuvioTmdbKeyOf(await testPreferences({})) == 'app-key-synthetic',
        isTrue,
      );
      expect(
        nuvioTmdbKeyOf(await testPreferences({'nuvio_tmdb_api_key': 'k'})) ==
            'k',
        isTrue,
      );
    });
  });

  group('the platform', () {
    test('is the name v2\'s repository matched platforms against', () {
      final names = {
        TargetPlatform.android: 'android',
        TargetPlatform.iOS: 'ios',
        TargetPlatform.macOS: 'macos',
        TargetPlatform.windows: 'windows',
        TargetPlatform.linux: 'linux',
        TargetPlatform.fuchsia: 'fuchsia',
      };
      for (final MapEntry(:key, :value) in names.entries) {
        debugDefaultTargetPlatformOverride = key;
        expect(nuvioPlatformName(), value, reason: '$key');
      }
    });

    test('decides which scrapers are active', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final app = await _app();
      final runtime = app.runtime;
      app.register(
        runtime,
        extra: {
          'supportedPlatforms': ['android'],
        },
      );
      expect(runtime.scrapers, hasLength(1));
      expect(runtime.activeScrapers, isEmpty);
      app.register(
        runtime,
        extra: {
          'supportedPlatforms': ['ios'],
        },
      );
      expect(runtime.activeScrapers, hasLength(1));
    });
  });

  test('its switch reaches setEnabled: off at launch runs no scraper; on, '
      'they are active; off again, none', () async {
    final app = await _app(prefs: {'nuvio_enabled': false});
    final runtime = app.runtime;
    app.register(runtime);
    expect(runtime.scrapers, hasLength(1));
    expect(runtime.activeScrapers, isEmpty);
    await app.prefs.set(PrefKeys.nuvioEnabled, true);
    await pumpEventQueue();
    expect(runtime.activeScrapers, hasLength(1));
    await app.prefs.set(PrefKeys.nuvioEnabled, false);
    await pumpEventQueue();
    expect(runtime.activeScrapers, isEmpty);
  });

  test('is built again on a new RAM class, the old one closed', () async {
    final facts = ValueNotifier(_low);
    final app = await _app(facts: facts);
    final first = app.runtime;
    facts.value = _high;
    final second = app.runtime;
    expect(identical(first, second), isFalse);
    expect(
      await _failureOf(first.settingsOf(ExtensionIds.nuvio(_repo, 's1'))),
      isA<ExtensionCancelled>(),
    );
    expect(
      (await second.settingsOf(ExtensionIds.nuvio(_repo, 's1'))).values,
      isEmpty,
      reason: 'the new one is open',
    );
  });

  test('an unchanged class keeps the runtime', () async {
    final facts = ValueNotifier(_high);
    final app = await _app(facts: facts);
    final first = app.runtime;
    facts.value = _facts(totalRamMb: 16384);
    expect(identical(app.runtime, first), isTrue);
  });

  // The 2E-7 review's P7c: the class it is given is the device's, not only
  // a rebuild when it changes.
  test('runs with the HTML budget of the device\'s RAM class: a page longer '
      'than it is refused at the budget', () async {
    final facts = ValueNotifier(_low);
    final app = await _app(facts: facts);
    Future<String?> refusal() async {
      final runtime = app.runtime;
      app.keepCode(app.register(runtime), _overlong);
      return (await app.fanOut(runtime, '1')).streams.single.name;
    }

    expect(
      await refusal(),
      'cheerio.load refused: a page may be at most $kNuvioHtmlBudgetLow '
      'characters',
    );
    facts.value = _mid;
    expect(
      await refusal(),
      'cheerio.load refused: a page may be at most $kNuvioHtmlBudgetMid '
      'characters',
    );
  });

  // The 2E-7 review's L1: start-up's promise that a new pool builds the
  // runtime again.
  test('is built again on a new pool, the old one closed: the new one runs '
      'its scrapers there and leaves no slot open', () async {
    final app = await _app();
    final first = app.runtime;
    final firstPool = app.container.read(jsPoolProvider);
    app.container.invalidate(jsPoolProvider);
    final second = app.runtime;
    final pool = app.container.read(jsPoolProvider);
    expect(identical(second, first), isFalse);
    expect(identical(pool, firstPool), isFalse);
    expect(
      await _failureOf(first.settingsOf(ExtensionIds.nuvio(_repo, 's1'))),
      isA<ExtensionCancelled>(),
    );
    app.keepCode(app.register(second), _answering);
    final last = await app.fanOut(second, '1');
    expect(last.streams.single.name, 'from the file');
    expect(pool.stats.slotsPerWorker.fold(0, (a, b) => a + b), 0);
  });

  // The 2E-7 review's L5: a replaced runtime is let go of, switch and all.
  test('a runtime built again on a new RAM class no longer follows the '
      'switch; the new one does', () async {
    final facts = ValueNotifier(_low);
    final app = await _app(facts: facts);
    final first = app.runtime;
    app.register(first);
    expect(first.activeScrapers, hasLength(1));
    facts.value = _high;
    final second = app.runtime;
    expect(identical(second, first), isFalse);
    await app.prefs.set(PrefKeys.nuvioEnabled, false);
    await pumpEventQueue();
    expect(
      first.activeScrapers,
      hasLength(1),
      reason: 'its switch subscription was cancelled',
    );
    app.register(second);
    expect(second.activeScrapers, isEmpty, reason: 'the new one follows it');
  });

  // Plan 2H-4 (Ruling 2H-16): the code store is a keep-alive provider of its
  // own, which the runtime reads, and 2H-9's catalog will: a run's hold and
  // its fetch in flight keep its file through the catalog's prune.
  test('the pass and the runtime share one code store', () async {
    final facts = ValueNotifier(_high);
    final app = await _app(facts: facts);
    final store = app.container.read(nuvioCodeStoreProvider);
    expect(store.folder.path, p.join(app.support.path, 'nuvio_plugins'));
    final runtime = app.runtime;
    final id = app.register(runtime);
    // Its file is there, empty: a run fetches it, holding it meanwhile.
    app.keepCode(id, '');
    final file = File(
      p.join(
        store.folder.path,
        nuvioCodeFileName(id.id.split('/').first, 's1', '1.0.0'),
      ),
    );
    final release = Completer<void>();
    app.adapter.answers['https://repo.test/s1.js'] = () async {
      await release.future;
      return ResponseBody.fromString(_answering, 200);
    };
    // The repository's manifest now lists s2 alone: a prune would delete
    // s1's file.
    await app.container
        .read(extensionRepositoryStoreProvider)
        .upsert(
          ExtensionRepository(
            system: ExtensionSystem.nuvio,
            url: _repo,
            kind: ExtensionRepository.repositoryKind,
            state: ExtensionRepository.activeState,
            addedAt: DateTime.utc(2026),
          ),
        );
    app.adapter.answers[_repo] = () async => ResponseBody.fromString(
      jsonEncode({
        'name': 'Repo',
        'version': '1.1.0',
        'scrapers': [
          {'id': 's2', 'name': 'S2', 'version': '1.0.0', 'filename': 's2.js'},
        ],
      }),
      200,
      headers: {
        'content-type': ['application/json'],
      },
    );
    final catalog = NuvioCatalog(
      fetcher: CatalogFetcher(
        http: AppExtensionHttp(() => app.container.read(skyDioProvider)),
        scheduler: app.container.read(extensionSchedulerProvider),
        clearance: const AppClearanceAccess(),
      ),
      code: () => app.container.read(nuvioCodeStoreProvider),
      repositories: () => app.container.read(extensionRepositoryStoreProvider),
      plugins: () => app.container.read(extensionPluginStoreProvider),
      vault: () => app.container.read(nuvioSettingsVaultProvider),
      writes: () => app.container.read(extensionCatalogStoreProvider),
      enabled: () => true,
      platform: nuvioPlatformName(),
    );
    Future<CatalogSystemReport> pass() => catalog.update(
      CatalogPass(
        scope: CallScope(),
        priority: CallPriority.background,
        beforeStep: () async => true,
      ),
    );

    final fanOut = app.fanOut(runtime, '1');
    await _until(() => app.adapter.asked.any((uri) => uri.path == '/s1.js'));
    final report = await pass();
    expect(report.failures, isEmpty);
    expect(app.adapter.asked.where((uri) => '$uri' == _repo), hasLength(1));
    expect(
      file.existsSync(),
      isTrue,
      reason: "the run's hold and fetch are in the pass's store",
    );

    release.complete();
    expect((await fanOut).streams.single.name, 'from the file');
    await pass();
    expect(file.existsSync(), isFalse, reason: 'let go of, it is pruned');

    // A runtime built again reads the same store.
    facts.value = _mid;
    expect(identical(app.runtime, runtime), isFalse);
    expect(
      identical(app.container.read(nuvioCodeStoreProvider), store),
      isTrue,
    );
  });

  test('is closed when the container is disposed', () async {
    final app = await _app();
    final runtime = app.runtime;
    app.container.dispose();
    expect(
      await _failureOf(runtime.settingsOf(ExtensionIds.nuvio(_repo, 's1'))),
      isA<ExtensionCancelled>(),
    );
    expect(app.adapter.asked, isEmpty);
  });

  test('a launch that leaves extensions out ends every call cancelled, '
      'closes its fan-outs without an event, and sends no request', () async {
    TmdbConfig.setUserApiKey('app-key-synthetic');
    final app = await _app(
      decision: const SafeStartDecision(skipExtensions: true, failedStarts: 2),
    );
    final runtime = app.runtime;
    final id = app.register(runtime);
    expect(await _failureOf(runtime.settingsOf(id)), isA<ExtensionCancelled>());
    expect(
      await _failureOf(runtime.saveSettings(id, const {'a': 1})),
      isA<ExtensionCancelled>(),
    );
    expect(
      await runtime
          .streams(
            const NuvioStreamRequest(tmdbId: 'tt0111161', mediaType: 'movie'),
            scope: CallScope(),
          )
          .toList(),
      isEmpty,
    );
    expect(app.adapter.asked, isEmpty);
  });
}
