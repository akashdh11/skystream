// CloudStream's providers (plan 2F-8): the root of its files, and the
// keep-alive runtime over the app's scheduler, failure store, version, RAM
// class and web port, whose engine starts in
// <support>/extensions/cloudstream/engine with a worker's death reported
// once (Ruling 2F-49), closed on a launch that leaves extensions out, and
// following CloudStream's switch; and the pages its plugins' screens show on
// the JVM engines (plan 2F-11, Ruling 2F-74), and the app's DNS over HTTPS
// resolver (plan NP-05, Task 15A), which the runtime is handed.
//
// The engine is [FakeCs3Engine]: the client's worker isolate is real, and the
// engine is played on the test's isolate. The bot-check clearance's set-up is
// the app's clearance hook, which these tests give one that loads nothing, and
// the resolver is one that asks no service.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' show Dio, Interceptor;
import 'package:flutter/foundation.dart' show ValueNotifier, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_net/sky_net.dart'
    show ClearanceHook, DohResolver, DohSettings;
import 'package:skystream/common/app_info/app_version.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/extensions/cloudstream_providers.dart';
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/net/local_proxy_provider.dart'
    show localProxyProvider;
import 'package:skystream/common/net/net_providers.dart'
    show clearanceHookProvider, dohResolverProvider;

import '../../app/support/test_preferences.dart';
import '../../features/extensions/support/cloudstream_page_fakes.dart'
    show answerChallengeHost;
import '../../support/fake_cs3_engine.dart';

/// The app's version, as `keptAppVersionProvider` reads it.
const _version = '3.0.0 +300';

DeviceFacts _facts({
  required int totalRamMb,
  bool lowRam = false,
  bool isTv = false,
}) => DeviceFacts(
  isTv: isTv,
  isDesktopOs: false,
  osLowRamFlag: lowRam,
  is32BitUserland: false,
  totalRamMb: totalRamMb,
);

/// A device of the low RAM class, and one of the high.
final _low = _facts(totalRamMb: 1024, lowRam: true);
final _high = _facts(totalRamMb: 8192);

/// [facts] as start-up gives them: a late value replaces the first.
Override _followed(ValueNotifier<DeviceFacts> facts) =>
    deviceFactsProvider.overrideWith((ref) {
      void adopt() => ref.invalidateSelf();
      facts.addListener(adopt);
      ref.onDispose(() => facts.removeListener(adopt));
      return facts.value;
    });

/// The clearance hook of a test: nothing to load, nothing to apply.
final class _NoClearance implements ClearanceHook {
  const _NoClearance();

  @override
  Future<void> ready() async {}

  @override
  Interceptor? interceptorFor(Dio dio) => null;
}

/// The app's DNS over HTTPS resolver, off as it starts: it asks no service, and
/// finds every host at one address.
final class _Resolver extends DohResolver {
  _Resolver() {
    apply(const DohSettings());
  }

  @override
  Future<String?> resolve(String host) async => '203.0.113.7';
}

/// One test's app: the support folder, the preferences, what the worker
/// errors reported, the engine, and the resolver.
final class _App {
  _App(this.support, this.prefs, this.engine, this.resolver);

  final Directory support;
  final Preferences prefs;
  final FakeCs3Engine engine;
  final DohResolver resolver;
  late final ProviderContainer container;
  final reports = <(String, Object, StackTrace?)>[];

  CloudStreamRuntime get runtime => container.read(cloudStreamRuntimeProvider);

  /// The source of the installed plugin [name], in the CloudStream folder.
  CloudStreamPluginSource source(String name) => CloudStreamPluginSource(
    id: ExtensionId(ExtensionSystem.cloudstream, 'a1b2c3d4e5/$name'),
    name: name,
    version: '1',
    repositoryUrl: 'https://repo.test/plugins.json',
    filePath: p.join(
      support.path,
      'extensions',
      'cloudstream',
      'plugins',
      'a1b2c3d4e5',
      '$name.cs3',
    ),
    providers: [CloudStreamProviderInfo(name: name)],
  );

  /// Registers the plugin [name] on [runtime], and gives its id.
  ExtensionId register(String name, [CloudStreamRuntime? on]) {
    final made = source(name);
    (on ?? runtime).register(made);
    return made.id;
  }
}

/// A container over the real CloudStream providers, with what start-up gives
/// them: the device [facts] (8 GB unless given), a support folder of its own,
/// the safe-start [decision], the stored [prefs], the app's version (read
/// before the runtime, as start-up reads it, unless [versionFirst] is
/// false), a worker-error reporter that keeps what it hears, a database in
/// memory, a clearance hook that loads nothing, and a [_Resolver]. Disposed
/// after the test, with its folder and its database.
Future<_App> _app({
  ValueNotifier<DeviceFacts>? facts,
  SafeStartDecision decision = SafeStartDecision.normal,
  Map<String, Object> prefs = const {},
  bool versionFirst = true,
}) async {
  // The runtime logs through talker, which prints outside a release build.
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  addTearDown(() => debugPrint = printing);
  final support = await Directory.systemTemp.createTemp('cloudstream_prov_');
  addTearDown(() => support.delete(recursive: true));
  final engine = FakeCs3Engine();
  addTearDown(engine.close);
  final resolver = _Resolver();
  addTearDown(resolver.close);
  final app = _App(support, await testPreferences(prefs), engine, resolver);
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
      preferencesProvider.overrideWithValue(app.prefs),
      safeStartDecisionProvider.overrideWithValue(decision),
      workerErrorReporterProvider.overrideWithValue(
        (worker, error, stack) => app.reports.add((worker, error, stack)),
      ),
      keptAppVersionProvider.overrideWith((ref) async => _version),
      clearanceHookProvider.overrideWithValue(const _NoClearance()),
      dohResolverProvider.overrideWithValue(resolver),
    ],
  );
  app.container = container;
  var disposed = false;
  container.read(
    Provider<void>((ref) {
      ref.onDispose(() => disposed = true);
    }),
  );
  addTearDown(() async {
    if (!disposed) {
      if (container.read(cloudStreamRuntimeProvider.exists)) {
        await container.read(cloudStreamRuntimeProvider).close();
      }
      container.dispose();
    }
    for (final db in databases) {
      await db.close();
    }
  });
  if (versionFirst) await container.read(keptAppVersionProvider.future);
  return app;
}

/// Checks that no engine started for [app]: one started meanwhile has had
/// the time to tell its fake, whose first message comes from its worker.
Future<void> _expectNoEngine(_App app) async {
  await Future<void>.delayed(const Duration(milliseconds: 300));
  expect(app.engine.starts, 0);
}

/// What [work] failed with.
Future<Object> _failureOf(Future<Object?> work) async {
  try {
    await work;
  } on Object catch (error) {
    return error;
  }
  fail('it answered');
}

void main() {
  // The app's language reads the device's through the binding.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('cloudStreamPagesProvider (plan 2F-11, Ruling 2F-74)', () {
    test("is one keep-alive set of pages, the runtime's: a page the engine "
        'asks for opens in it', () async {
      final app = await _app();
      final pages = app.container.read(cloudStreamPagesProvider);
      expect(
        identical(app.container.read(cloudStreamPagesProvider), pages),
        isTrue,
      );
      await app.runtime.load(app.register('Alpha'));
      app.engine.emit({
        'event': 'webRequest',
        'op': 'page',
        'rid': 4,
        'session': 2,
        'node': 9,
        'url': 'https://site.test/',
      });
      // A test has no browser engine: the pages try one, cannot open it,
      // and tell the engine that asked that the page closed.
      await app.engine.until(() => app.engine.requestsOf('webPage').isNotEmpty);
      expect(app.engine.requestsOf('webPage').single.params, {
        'rid': 4,
        'type': 'closed',
      });
      expect(pages.failedAt(2, 9), isTrue, reason: 'the pages were asked');
    });

    test('is let go of with the container: a page it holds closes, its '
        "browser disposed, and what a desktop page's own close button says "
        'ends (review Minor 3)', () async {
      // The platform's browser engine, answered as a platform would.
      final host = answerChallengeHost();
      final app = await _app();
      final pages = app.container.read(cloudStreamPagesProvider);
      await pages.open({
        'event': 'webRequest',
        'op': 'page',
        'rid': 4,
        'session': 2,
        'node': 9,
        'url': 'https://site.test/',
      }, (rid, type, fields) async => const {});
      expect(pages.at(2, 9), isNotNull, reason: "a page in the app's browser");
      expect(host, isNot(contains('dispose')));
      var ended = false;
      pages.backs.listen(null, onDone: () => ended = true);
      app.container.dispose();
      await pumpEventQueue();
      expect(host, contains('dispose'), reason: 'its browser page went');
      expect(pages.at(2, 9), isNull);
      expect(ended, isTrue);
    });
  });

  test('cloudStreamRootProvider is <support>/extensions/cloudstream, where '
      "v2 kept CloudStream's plugins and the import found them", () async {
    final app = await _app();
    expect(
      app.container.read(cloudStreamRootProvider).path,
      p.join(app.support.path, 'extensions', 'cloudstream'),
    );
  });

  group('cloudStreamRuntimeProvider', () {
    test("a reset waits for its close, as for the database's", () async {
      final app = await _app();
      await app.runtime.load(app.register('Alpha'));
      final closes = app.container.read(databaseClosesProvider);
      expect(await closes.settle(Duration.zero), isTrue);
      app.container.dispose();
      expect(await closes.settle(Duration.zero), isFalse);
      expect(await closes.settle(const Duration(seconds: 10)), isTrue);
    });

    test('is one keep-alive runtime, on the cloudstream lane of the app '
        'scheduler, that starts no engine until a plugin is needed; its '
        'engine then starts in <support>/extensions/cloudstream/engine; it '
        'is closed with the container', () async {
      final app = await _app();
      final runtime = app.runtime;
      expect(identical(app.runtime, runtime), isTrue);
      final alpha = app.register('Alpha');
      expect(app.engine.starts, 0, reason: 'registering loads nothing');
      app.engine.held.add('search');
      final call = runtime.call(
        alpha,
        'search',
        {'provider': 'Alpha', 'query': 'q'},
        scope: CallScope(),
        priority: CallPriority.onScreen,
        engineBound: const Duration(seconds: 60),
      );
      await app.engine.until(() => app.engine.requestsOf('search').isNotEmpty);
      expect(
        app.container
            .read(extensionSchedulerProvider)
            .stats
            .running(ExtensionLane.cloudstream),
        1,
      );
      expect(app.engine.dataDirs, [
        p.join(app.support.path, 'extensions', 'cloudstream', 'engine'),
      ]);
      app.engine.requestsOf('search').single.answer({'items': <Object?>[]});
      expect(await call, {'items': <Object?>[]});
      app.container.dispose();
      expect(await _failureOf(runtime.load(alpha)), isA<ExtensionCancelled>());
    });

    test('its loaded set follows the RAM class of the device facts: six '
        'plugins stay loaded on a low device; facts that keep the class keep '
        'the runtime; a late move to a high device builds it again, and '
        'twenty-four stay loaded', () async {
      final facts = ValueNotifier(_low);
      final app = await _app(facts: facts);
      final low = app.runtime;
      // Start-up holds it for the session.
      app.container.listen(cloudStreamRuntimeProvider, (_, _) {});
      final names = ['A', 'B', 'C', 'D', 'E', 'F', 'G'];
      for (final name in names) {
        await low.load(app.register(name, low));
      }
      expect(app.engine.unloads, [
        app.source('A').filePath,
      ], reason: 'the seventh load made room under the cap of six');
      facts.value = _facts(totalRamMb: 1024, lowRam: true, isTv: true);
      await app.container.pump();
      expect(identical(app.runtime, low), isTrue, reason: 'still low');
      facts.value = _high;
      await app.container.pump();
      final high = app.runtime;
      expect(identical(high, low), isFalse, reason: 'built again');
      expect(
        await _failureOf(low.load(app.source('A').id)),
        isA<ExtensionCancelled>(),
        reason: 'the old runtime was closed as its provider was built again',
      );
      for (final name in names) {
        await high.load(app.register(name, high));
      }
      expect(app.engine.unloads, [app.source('A').filePath], reason: 'no more');
      expect(app.engine.starts, 2);
    });

    test("a failed load leaves a load row with the app's kept version; a "
        'runtime built before the version is known is built again once it '
        'is, so its rows carry it', () async {
      final app = await _app(versionFirst: false);
      final early = app.runtime;
      await app.container.read(keptAppVersionProvider.future);
      await app.container.pump();
      final runtime = app.runtime;
      expect(identical(runtime, early), isFalse);
      final broken = app.register('Broken');
      app.engine.loadErrors[app.source('Broken').filePath] = (
        'java.lang.IllegalStateException',
        'it broke',
      );
      expect(await _failureOf(runtime.load(broken)), isA<ExtensionFailed>());
      final failures = app.container.read(extensionFailureStoreProvider);
      List<ExtensionFailureRecord> rows = const [];
      await app.engine.until(() {
        unawaited(failures.list().then((listed) => rows = listed));
        return rows.isNotEmpty;
      });
      expect(rows.single.id, broken);
      expect(rows.single.kind, ExtensionFailureKinds.load);
      expect(rows.single.appVersion, _version);
    });

    test('on a launch that leaves extensions out (safe start) it is closed '
        'from the start, with no web port: a plugin is refused, no engine '
        "starts, and the app's language and repositories are never read "
        '(Ruling 2F-62)', () async {
      final app = await _app(
        decision: const SafeStartDecision(
          skipExtensions: true,
          failedStarts: 2,
        ),
      );
      final alpha = app.register('Alpha');
      expect(
        await _failureOf(app.runtime.load(alpha)),
        isA<ExtensionCancelled>(),
      );
      await _expectNoEngine(app);
      // The port is built from these two, and nothing else here reads them.
      expect(app.container.read(appLocaleProvider.exists), isFalse);
      expect(
        app.container.read(extensionRepositoryStoreProvider.exists),
        isFalse,
      );
      expect(
        app.container.read(cloudStreamPagesProvider.exists),
        isFalse,
        reason: 'no pages either (Ruling 2F-74)',
      );
      expect(app.container.read(dohResolverProvider.exists), isFalse);
      expect(app.container.read(localProxyProvider.exists), isFalse);
    });

    test("CloudStream's switch reaches setEnabled: off at launch refuses its "
        'plugins and starts nothing; on, they load; off again unloads them '
        'and refuses them', () async {
      final app = await _app(prefs: {'cloudstream_enabled': false});
      final runtime = app.runtime;
      final alpha = app.register('Alpha');
      expect(await _failureOf(runtime.load(alpha)), isA<ExtensionCancelled>());
      await _expectNoEngine(app);
      await app.prefs.set(PrefKeys.cloudStreamEnabled, true);
      await pumpEventQueue();
      await runtime.load(alpha);
      expect(app.engine.loads, [app.source('Alpha').filePath]);
      await app.prefs.set(PrefKeys.cloudStreamEnabled, false);
      await app.engine.until(() => app.engine.unloads.isNotEmpty);
      expect(app.engine.unloads, [app.source('Alpha').filePath]);
      expect(await _failureOf(runtime.load(alpha)), isA<ExtensionCancelled>());
    });

    test("the engine's worker dying is reported once, by its client, with "
        "the worker's own error and stack (Ruling 2F-49)", () async {
      final app = await _app();
      await app.runtime.load(app.register('Alpha'));
      app.engine.crashWorker();
      await app.engine.until(() => app.reports.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(app.reports, hasLength(1));
      final (worker, error, stack) = app.reports.single;
      expect(worker, 'cs3-engine');
      expect('$error', contains('a bug in the worker'));
      expect(stack, isNotNull);
    });

    test(
      "its web port tells a new engine the app's language and its active "
      'CloudStream repositories, and the language again as it changes',
      () async {
        final app = await _app(prefs: {'language': 'hi'});
        final repositories = app.container.read(
          extensionRepositoryStoreProvider,
        );
        ExtensionRepository row(
          String url, {
          ExtensionSystem system = ExtensionSystem.cloudstream,
          String state = ExtensionRepository.activeState,
          bool enabled = true,
        }) => ExtensionRepository(
          system: system,
          url: url,
          kind: ExtensionRepository.repositoryKind,
          state: state,
          name: 'Repo ${url.length}',
          enabled: enabled,
          addedAt: DateTime.utc(2026, 11, 13),
        );
        await repositories.upsert(row('https://repo.test/plugins.json'));
        await repositories.upsert(
          row(
            'https://removed.test/plugins.json',
            state: ExtensionRepository.removedState,
          ),
        );
        await repositories.upsert(
          row('https://off.test/plugins.json', enabled: false),
        );
        await repositories.upsert(
          row('https://sky.test/repo.json', system: ExtensionSystem.skystream),
        );
        await app.runtime.load(app.register('Alpha'));
        expect(
          app.engine
              .requestsOf('setRepositories')
              .single
              .params['repositories'],
          [
            {
              'url': 'https://repo.test/plugins.json',
              'name': 'Repo ${'https://repo.test/plugins.json'.length}',
            },
          ],
        );
        expect(app.engine.requestsOf('setLanguage').single.params, {
          'language': 'hi',
        });
        await app.prefs.set(PrefKeys.language, 'kn');
        await app.engine.until(
          () => app.engine.requestsOf('setLanguage').length == 2,
        );
        expect(app.engine.requestsOf('setLanguage').last.params, {
          'language': 'kn',
        });
      },
    );

    test("the app's DNS over HTTPS is its engine's: a new engine is told "
        'whether it is on, and again as it changes, and gets the addresses '
        "the app's resolver finds", () async {
      final app = await _app();
      await app.runtime.load(app.register('Alpha'));
      expect(app.engine.requestsOf('setDns').single.params, {'on': false});
      app.resolver.apply(const DohSettings(enabled: true));
      await app.engine.until(() => app.engine.requestsOf('setDns').length == 2);
      expect(app.engine.requestsOf('setDns').last.params, {'on': true});
      app.engine.emit({'event': 'dnsRequest', 'rid': 4, 'host': 'site.test'});
      await app.engine.until(
        () => app.engine.requestsOf('dnsReply').isNotEmpty,
      );
      expect(app.engine.requestsOf('dnsReply').single.params, {
        'rid': 4,
        'address': '203.0.113.7',
      });
      // And so it is for the addresses of its links, which are the proxy's.
      expect(app.container.read(localProxyProvider.exists), isTrue);
    });
  });
}
