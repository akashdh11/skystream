// The extension runtime's providers: the scheduler and the hub (plan 2B), and
// the JS pool and the SkyStream runtime over the app's ports (plan 2D-13).
//
// The pool's tests that run a plugin start real worker isolates on the host
// QuickJS library, which tool/check.sh points LIBQUICKJSC_TEST_PATH at.
// Synthetic plugins are Dart strings on `.test` hosts.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' show Dio;
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' hide LogLevel;
import 'package:sky_data/sky_data.dart' show AppDatabase;
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_net/sky_net.dart'
    show SkyHttpConfig, SkyNetExtra, createSkyDio, kDefaultBrowserUserAgent;
import 'package:sky_test/sky_test.dart' show ScriptedAdapter, ScriptedAnswer;
import 'package:skystream/common/data/data_providers.dart'
    show appDatabaseProvider, appSupportDirectoryProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider, workerErrorReporterProvider;
import 'package:skystream/common/extensions/extension_providers.dart';
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_interceptor.dart'
    show ClearanceExtra;
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';
import 'package:skystream/core/services/local_proxy_service.dart';
import 'package:talker_flutter/talker_flutter.dart' show LogLevel;

DeviceFacts _facts({required int totalRamMb, required bool lowRam}) =>
    DeviceFacts(
      isTv: false,
      isDesktopOs: false,
      osLowRamFlag: lowRam,
      is32BitUserland: false,
      totalRamMb: totalRamMb,
    );

/// [facts] as start-up gives them: a late value replaces the first.
Override _followed(ValueNotifier<DeviceFacts> facts) =>
    deviceFactsProvider.overrideWith((ref) {
      void adopt() => ref.invalidateSelf();
      facts.addListener(adopt);
      ref.onDispose(() => facts.removeListener(adopt));
      return facts.value;
    });

ProviderContainer _container(ValueNotifier<DeviceFacts> facts) {
  final container = ProviderContainer(overrides: [_followed(facts)]);
  addTearDown(container.dispose);
  return container;
}

/// A support folder of the test's own, deleted after it.
Future<Directory> _support() async {
  final dir = await Directory.systemTemp.createTemp('extension_providers_');
  addTearDown(() => dir.delete(recursive: true));
  return dir;
}

/// A container over the real providers of the JS pool and the SkyStream
/// runtime, with what start-up gives them: the device [facts] (8 GB unless
/// given), the support folder [support], the safe-start [decision], a
/// worker-error reporter, and a database in memory, a fresh one each time the
/// database provider is built, as the app opens a fresh one after a storage
/// Retry, and closed when it is let go, as the app's is. [more] goes on top.
///
/// After the test, the runtime and the pool are closed, so their workers stop
/// and their cache writes end before the folder goes, and then the container.
ProviderContainer _appContainer(
  Directory support, {
  ValueNotifier<DeviceFacts>? facts,
  SafeStartDecision decision = SafeStartDecision.normal,
  List<Override> more = const [],
}) {
  final databases = <AppDatabase>[];
  final container = ProviderContainer(
    overrides: [
      _followed(
        facts ?? ValueNotifier(_facts(totalRamMb: 8192, lowRam: false)),
      ),
      appSupportDirectoryProvider.overrideWithValue(support),
      appDatabaseProvider.overrideWith((ref) {
        final db = AppDatabase.memory();
        databases.add(db);
        ref.onDispose(() => unawaited(db.close()));
        return db;
      }),
      safeStartDecisionProvider.overrideWithValue(decision),
      workerErrorReporterProvider.overrideWithValue((worker, error, stack) {}),
      ...more,
    ],
  );
  // Whether the container is disposed, by the test or after it: a provider
  // of the helper's own, read now, is disposed with it.
  var disposed = false;
  container.read(
    Provider<void>((ref) {
      ref.onDispose(() => disposed = true);
    }),
  );
  addTearDown(() async {
    // A test that disposed the container closed its providers with it.
    if (!disposed) {
      if (container.read(skyStreamRuntimeProvider.exists)) {
        await container.read(skyStreamRuntimeProvider).close();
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
  return container;
}

/// A synthetic plugin [packageName] whose site is `https://site.test`.
SkyStreamPluginSource _plugin(String packageName, String script) =>
    SkyStreamPluginSource(
      packageName: packageName,
      version: 1,
      manifest: {
        'packageName': packageName,
        'name': 'Test plugin',
        'version': 1,
        'baseUrl': 'https://site.test',
      },
      script: script,
    );

/// A launch that follows two that never finished starting: it leaves
/// extensions out.
const _safeStart = SafeStartDecision(skipExtensions: true, failedStarts: 2);

/// The console line of the plugin `com.console`, as the app log takes it.
const _consoleLine = 'js-worker-0: skystream:com.console: a console line';

void main() {
  test(
    'the scheduler takes its lanes from the device facts, and follows a change',
    () async {
      final facts = ValueNotifier(_facts(totalRamMb: 1024, lowRam: true));
      final container = _container(facts);
      final scheduler = container.read(extensionSchedulerProvider);
      // Start-up holds this listen for the session.
      container.listen(extensionSchedulerProvider, (_, _) {});
      expect(
        scheduler.stats.limits,
        const LaneLimits(js: 2, cloudstream: 1, http: 4),
      );
      facts.value = _facts(totalRamMb: 8192, lowRam: false);
      await container.pump();
      expect(
        identical(container.read(extensionSchedulerProvider), scheduler),
        isTrue,
        reason: 'resized, not rebuilt',
      );
      expect(
        scheduler.stats.limits,
        const LaneLimits(js: 8, cloudstream: 4, http: 16),
      );
    },
  );

  test(
    'with nothing listening to the scheduler, late facts do not resize it',
    () async {
      final facts = ValueNotifier(_facts(totalRamMb: 1024, lowRam: true));
      final container = _container(facts);
      final scheduler = container.read(extensionSchedulerProvider);
      facts.value = _facts(totalRamMb: 8192, lowRam: false);
      await container.pump();
      expect(
        scheduler.stats.limits,
        const LaneLimits(js: 2, cloudstream: 1, http: 4),
        reason: 'why start-up holds a listen on the scheduler',
      );
    },
  );

  test(
    'a runtime that throws on the provider hub is logged to talker by name',
    () {
      final container = _container(
        ValueNotifier(_facts(totalRamMb: 8192, lowRam: false)),
      );
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);
      container.read(runtimeHubProvider).add(_Runtime(throwOnPause: true));
      container.read(runtimeHubProvider).pause();
      expect(talker.history.last.logLevel, LogLevel.warning);
      expect(talker.history.last.message, contains('Runtime "fake" failed'));
    },
  );

  test(
    'a grace that runs out on the provider scheduler is logged to talker',
    () {
      fakeAsync((time) {
        final container = _container(
          ValueNotifier(_facts(totalRamMb: 8192, lowRam: false)),
        );
        talker.cleanHistory();
        addTearDown(talker.cleanHistory);
        final scope = CallScope();
        unawaited(
          container
              .read(extensionSchedulerProvider)
              .run(
                ExtensionCall<void>(
                  extension: const ExtensionId(ExtensionSystem.skystream, 'a'),
                  lane: ExtensionLane.http,
                  priority: CallPriority.onScreen,
                  timeout: const Duration(minutes: 5),
                  scope: scope,
                  run: (_) => Completer<void>().future,
                ),
              )
              .catchError((_) {}),
        );
        time.flushMicrotasks();
        scope.cancel();
        time.elapse(const Duration(seconds: 10));
        expect(talker.history.last.logLevel, LogLevel.warning);
        expect(talker.history.last.message, contains('did not stop'));
      });
    },
  );

  test('disposing the container closes the scheduler and the hub', () async {
    final container = _container(
      ValueNotifier(_facts(totalRamMb: 8192, lowRam: false)),
    );
    final scheduler = container.read(extensionSchedulerProvider);
    final hub = container.read(runtimeHubProvider);
    final runtime = _Runtime();
    hub.add(runtime);
    container.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(runtime.closed, isTrue);
    await expectLater(
      scheduler.run(
        ExtensionCall<int>(
          extension: const ExtensionId(ExtensionSystem.skystream, 'a'),
          lane: ExtensionLane.http,
          priority: CallPriority.onScreen,
          timeout: const Duration(seconds: 1),
          scope: CallScope(),
          run: (_) async => 1,
        ),
      ),
      throwsA(isA<ExtensionCancelled>()),
    );
  });

  test('the log sends a warning and a note to the app log', () {
    final container = _container(
      ValueNotifier(_facts(totalRamMb: 8192, lowRam: false)),
    );
    final log = container.read(extensionLogProvider);
    talker.cleanHistory();
    addTearDown(talker.cleanHistory);
    log('a warning', warning: true);
    expect(talker.history.last.logLevel, LogLevel.warning);
    expect(talker.history.last.message, 'a warning');
    log('a note');
    expect(talker.history.last.logLevel, LogLevel.info);
    expect(talker.history.last.message, 'a note');
  });

  group('jsPoolProvider', () {
    test('is one keep-alive pool, sized from the device facts, and resized, '
        'not rebuilt, when late facts land', () async {
      final facts = ValueNotifier(_facts(totalRamMb: 1024, lowRam: true));
      final container = _appContainer(await _support(), facts: facts);
      final pool = container.read(jsPoolProvider);
      // Start-up holds this listen for the session.
      container.listen(jsPoolProvider, (_, _) {});
      expect(identical(container.read(jsPoolProvider), pool), isTrue);
      expect(pool.stats.positions, hasLength(2));
      expect(pool.memory, const JsMemoryPolicy(startMb: 64, safeMaxMb: 256));
      facts.value = _facts(totalRamMb: 8192, lowRam: false);
      await container.pump();
      expect(
        identical(container.read(jsPoolProvider), pool),
        isTrue,
        reason: 'resized, not rebuilt',
      );
      expect(pool.stats.positions, hasLength(8));
      expect(pool.memory, const JsMemoryPolicy(startMb: 256, safeMaxMb: 512));
    });

    test(
      'is built again over a database opened again, as after a storage '
      'Retry: the new pool takes the place of the old, which is closed',
      () async {
        final container = _appContainer(await _support());
        final first = container.read(jsPoolProvider);
        // Start-up holds this listen for the session.
        container.listen(jsPoolProvider, (_, _) {});
        container.invalidate(appDatabaseProvider);
        await container.pump();
        final second = container.read(jsPoolProvider);
        expect(identical(second, first), isFalse, reason: 'built again');
        await expectLater(
          first.openSlot(
            const ExtensionId(ExtensionSystem.skystream, 'com.test.a'),
            JsSlotKind.skyStream,
            preferences: const {},
          ),
          throwsA(isA<ExtensionCancelled>()),
        );
      },
    );

    test('is closed with the container: a slot asked of it then is '
        'refused', () async {
      final container = _appContainer(await _support());
      final pool = container.read(jsPoolProvider);
      container.dispose();
      await expectLater(
        pool.openSlot(
          const ExtensionId(ExtensionSystem.skystream, 'com.test.a'),
          JsSlotKind.skyStream,
          preferences: const {},
        ),
        throwsA(isA<ExtensionCancelled>()),
      );
    });

    test('on a launch that leaves extensions out (safe start) it opens no '
        'slot, and starts no worker', () async {
      final container = _appContainer(await _support(), decision: _safeStart);
      final pool = container.read(jsPoolProvider);
      await expectLater(
        pool.openSlot(
          const ExtensionId(ExtensionSystem.skystream, 'com.test.a'),
          JsSlotKind.skyStream,
          preferences: const {},
        ),
        throwsA(isA<ExtensionCancelled>()),
      );
      expect(pool.stats.workers, 0);
    });

    test('keeps its compiled scripts in <support>/extensions/cache/js/, whose '
        'idle sweep removes a cut write and a stale script and keeps the rest '
        '(Rulings 2D-10 and 2D-38)', () async {
      final support = await _support();
      final dir = Directory(p.join(support.path, 'extensions', 'cache', 'js'))
        ..createSync(recursive: true);
      File file(String name) => File(p.join(dir.path, name));
      final stale = file('${'a' * 64}.qbc')..writeAsBytesSync(const [1]);
      stale.setLastModifiedSync(
        DateTime.now().subtract(const Duration(days: 31)),
      );
      final cut = file('${'b' * 64}.qbc.tmp')..writeAsBytesSync(const [1]);
      final fresh = file('${'c' * 64}.qbc')..writeAsBytesSync(const [1]);
      final container = _appContainer(support);
      await container.read(jsPoolProvider).sweepCache(_Idle());
      expect(
        [stale.existsSync(), cut.existsSync(), fresh.existsSync()],
        [false, false, true],
      );
    });
  });

  group('skyStreamRuntimeProvider', () {
    test('is one keep-alive runtime over the pool, kept when late facts land, '
        'and closed with the container', () async {
      final facts = ValueNotifier(_facts(totalRamMb: 1024, lowRam: true));
      final container = _appContainer(await _support(), facts: facts);
      final runtime = container.read(skyStreamRuntimeProvider);
      // Its plugins' addresses are the app's proxy's, set as the app is.
      expect(container.read(localProxyProvider.exists), isTrue);
      container.listen(jsPoolProvider, (_, _) {});
      expect(
        identical(container.read(skyStreamRuntimeProvider), runtime),
        isTrue,
      );
      facts.value = _facts(totalRamMb: 8192, lowRam: false);
      await container.pump();
      expect(
        identical(container.read(skyStreamRuntimeProvider), runtime),
        isTrue,
      );
      container.dispose();
      await expectLater(
        runtime.register(_plugin('com.test.closed', 'function getHome(cb) {}')),
        throwsA(isA<ExtensionCancelled>()),
      );
    });
  });

  // Plan 2H-5, Ruling 2H-2: where v2 installed SkyStream's plugins, each in a
  // folder named by its package, and where the import found them.
  test('the plugin root is <support>/extensions/plugin', () async {
    final support = await _support();
    final container = _appContainer(support);
    expect(
      container.read(skyStreamPluginRootProvider).path,
      p.join(support.path, 'extensions', 'plugin'),
    );
  });

  group('the providers run a plugin', () {
    // The proxy that a plugin's address starts is looked after when the app
    // comes back.
    TestWidgetsFlutterBinding.ensureInitialized();
    tearDown(LocalProxyService.instance.shutdown);

    test('the template plugin answers through them, in a slot on a worker of '
        'the pool', () async {
      final container = _appContainer(await _support());
      final runtime = container.read(skyStreamRuntimeProvider);
      final source = (await SkyStreamPluginSource.read(
        Directory('assets/plugins'),
      ))!;
      await runtime.register(source);
      final home = await runtime
          .provider(SkyStreamRuntime.baseNamespaceOf(source.packageName))!
          .getHome(scope: CallScope());
      expect(home.keys, ['Trending', 'Latest Series']);
      final stats = container.read(jsPoolProvider).stats;
      expect(stats.workers, 1);
      expect(stats.slotsPerWorker.fold<int>(0, (a, b) => a + b), 1);
    });

    test("a plugin's console line reaches the app log at debug level, as in "
        "v2, under the plugin's label (Ruling 2D-51)", () async {
      final container = _appContainer(await _support());
      final runtime = container.read(skyStreamRuntimeProvider);
      await runtime.register(
        _plugin(
          'com.console',
          "function getHome(cb) { console.log('a console line'); "
              'cb({ success: true, data: {} }); }',
        ),
      );
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);
      await runtime
          .provider(SkyStreamRuntime.baseNamespaceOf('com.console'))!
          .getHome(scope: CallScope());
      final watch = Stopwatch()..start();
      bool logged() =>
          talker.history.any((entry) => entry.message == _consoleLine);
      while (!logged() && watch.elapsed < const Duration(seconds: 5)) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      final entry = talker.history.lastWhere(
        (entry) => entry.message == _consoleLine,
      );
      expect(entry.logLevel, LogLevel.debug);
    });

    test('with skipExtensions, no slot opens: the call fails cancelled, and no '
        'worker starts', () async {
      final container = _appContainer(await _support(), decision: _safeStart);
      final runtime = container.read(skyStreamRuntimeProvider);
      final source = (await SkyStreamPluginSource.read(
        Directory('assets/plugins'),
      ))!;
      await runtime.register(source);
      await expectLater(
        runtime
            .provider(SkyStreamRuntime.baseNamespaceOf(source.packageName))!
            .getHome(scope: CallScope()),
        throwsA(isA<ExtensionCancelled>()),
      );
      final stats = container.read(jsPoolProvider).stats;
      expect(stats.workers, 0);
      expect(stats.slotsPerWorker, everyElement(0));
    });

    test("a plugin's HTTP goes out on the app's client, skyDioProvider's, "
        'with the clearance context of its call and its body back', () async {
      final site = ScriptedAdapter()
        ..enqueue(
          ScriptedAnswer.bytes(
            utf8.encode('listed'),
            headers: {
              'content-type': ['text/plain'],
            },
          ),
        );
      final Dio dio = createSkyDio(const SkyHttpConfig())
        ..httpClientAdapter = site;
      addTearDown(() => dio.close(force: true));
      final container = _appContainer(
        await _support(),
        more: [skyDioProvider.overrideWithValue(dio)],
      );
      final runtime = container.read(skyStreamRuntimeProvider);
      final source = _plugin('com.test.http', r'''
function load(url, cb) {
  http_get('https://site.test/title', { 'X-Plugin': 'yes' }).then(function (res) {
    cb({ success: true, data: { title: res.body + ' ' + res.status, url: url } });
  });
}
''');
      await runtime.register(source);
      final item = await runtime
          .provider(SkyStreamRuntime.baseNamespaceOf(source.packageName))!
          .load('https://site.test/t', scope: CallScope());
      expect(item.title, 'listed 200');
      final sent = site.calls.single;
      expect(sent.uri, Uri.parse('https://site.test/title'));
      expect(sent.headers['X-Plugin'], 'yes');
      expect(sent.headers['User-Agent'], kDefaultBrowserUserAgent);
      expect(sent.headers['Accept-Encoding'], 'identity');
      expect(sent.extra[ClearanceExtra.personWaiting], isTrue);
      expect(sent.extra[ClearanceExtra.source], 'js:com_test_http');
      expect(sent.extra[SkyNetExtra.noRetry], isTrue);
    });

    // Its own site's: Ruling 2D-47 gave it the plugin's site's, on whatever
    // site the stream was.
    test("a proxied stream carries its site's clearance, and the clearance's "
        'cookie names it names are the clearance\'s own: clearanceCookieNames '
        'over AppClearanceAccess', () async {
      final keys = SiteKeys.parse(
        File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
      );
      final store = ClearanceStore();
      Clearance.instance.debugUse(
        store: store,
        siteKeys: keys,
        solver: ClearanceSolver(
          store: store,
          siteKeys: keys,
          openPage: () => throw StateError('no page in this test'),
        ),
      );
      store.recordSolve(
        'site.test',
        cookies: const [
          StoredCookie(
            name: 'cf_clearance',
            value: 'abc',
            domain: '.site.test',
          ),
          StoredCookie(name: '__cf_bm', value: 'x', domain: '.site.test'),
          StoredCookie(
            name: 'elsewhere',
            value: '1',
            domain: '.site.test',
            path: '/other',
          ),
        ],
        agent: 'ClearedAgent/1.0',
        url: 'https://site.test/',
      );
      final container = _appContainer(await _support());
      final runtime = container.read(skyStreamRuntimeProvider);
      final proxied = base64.encode(
        utf8.encode('https://cdn.site.test/v.m3u8'),
      );
      final source = _plugin('com.test.proxied', '''
function loadStreams(url, cb) {
  cb({ success: true, data: [{ url: 'MAGIC_PROXY_v1$proxied', source: 'A',
    headers: { Referer: 'https://site.test/' } }] });
}
''');
      await runtime.register(source);
      final stream =
          (await runtime
                  .provider(
                    SkyStreamRuntime.baseNamespaceOf(source.packageName),
                  )!
                  .loadStreams('https://site.test/t', scope: CallScope()))
              .single;
      final unwrapped = LocalProxyService.unwrap(Uri.parse(stream.url))!;
      expect(unwrapped.url, Uri.parse('https://cdn.site.test/v.m3u8'));
      final names = Clearance.instance
          .forUri(Uri.parse('https://site.test'))!
          .cookies
          .keys
          .toList();
      expect(names, ['cf_clearance', '__cf_bm']);
      expect(unwrapped.rules.keep, names);
      expect(unwrapped.headers, {
        'Referer': 'https://site.test/',
        'Cookie': 'cf_clearance=abc; __cf_bm=x',
        'User-Agent': 'ClearedAgent/1.0',
      });
    });
  });
}

/// An idle moment that the app never ends.
final class _Idle implements IdleContext {
  @override
  bool get shouldYield => false;

  @override
  bool get isCancelled => false;

  @override
  Future<void> yieldNow() async {}
}

class _Runtime implements ExtensionRuntime {
  _Runtime({this.throwOnPause = false});
  final bool throwOnPause;
  bool closed = false;
  @override
  String get name => 'fake';
  @override
  void onMemoryPressure(MemoryPressureLevel level) {}
  @override
  void pause() {
    if (throwOnPause) throw StateError('pause failed');
  }

  @override
  void resume() {}
  @override
  Future<void> close() async => closed = true;
}
