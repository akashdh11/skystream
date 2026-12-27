// The device suites' shared app support on the host (plan 2K, Task 2K-4;
// Ruling 2K-26: integration_test/support/plain_app.dart), which the core loop,
// the JS pool suite's keep case and the suites to come share:
// - withRootOverrides mounts bootstrap()'s root scope again with a suite's
//   overrides added after its own, and a failure screen as it is (plan 3B,
//   Ruling 3B-27); withPlainOrigins adds the plain catalog fetcher through
//   it;
// - the plain fetcher is catalogFetcherProvider as the app builds it, but for
//   the origins a test serves over http, which it reads at each request;
// - expectFreshExtensionState reads the stores only once the data layer is
//   ready, and fails at once, writing nothing, unless the extension state is
//   fresh;
// - expectPreviewApp fails at once unless the app's own id, package_info_plus's
//   packageName, mocked here, is the preview app's, exactly (plan 3K, Ruling
//   3K-37); expectTestApp lets a test's own id through as well, and never the
//   production app's.
//
// The plain fetcher is the app's own, over AppExtensionHttp on
// skyDioProvider's client, so no ExtensionHttp of the test's can stand under
// it: what it sends is recorded under that client instead, by an adapter that
// answers every request with an empty listing and keeps the address it was
// sent to. The fresh-state check reads the app's own stores, over a database
// in memory, and the stored preferences: "writing nothing" is no table
// written, as drift reports each insert, update and delete, and no stored
// preference changed. Every address is synthetic, and nothing leaves the
// process.
@Timeout(Duration(seconds: 60))
library;

import 'dart:async' show Completer, StreamSubscription;
import 'dart:io' show File, Platform;
import 'dart:typed_data' show Uint8List;

import 'package:analyzer/dart/analysis/utilities.dart' show parseString;
import 'package:analyzer/dart/ast/ast.dart' show FunctionDeclaration;
import 'package:dio/dio.dart'
    show Dio, Headers, HttpClientAdapter, RequestOptions, ResponseBody;
import 'package:drift/drift.dart' show TableUpdate;
import 'package:flutter/widgets.dart' show Key, SizedBox;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show
        ProviderContainer,
        ProviderObserver,
        ProviderObserverContext,
        ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart' show PackageInfo;
import 'package:sky_core/sky_core.dart'
    show
        AppChannel,
        DeviceFacts,
        ExtensionId,
        ExtensionSystem,
        SafeStartDecision;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, ExtensionRepository, PrefKeys, Preferences;
import 'package:sky_extensions/sky_extensions.dart'
    show CallPriority, CallScope, CatalogFetched;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        dataReadyProvider,
        extensionPluginStoreProvider,
        extensionRepositoryStoreProvider,
        preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show safeStartDecisionProvider;
import 'package:skystream/common/extensions/catalog_providers.dart'
    show catalogFetcherProvider;
import 'package:skystream/common/net/net_providers.dart' show skyDioProvider;

import '../../integration_test/support/plain_app.dart';
import '../app/support/test_preferences.dart';

/// A phone with 4 GB: the middle class.
const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

/// A test server's origin, as `Uri.authority` gives it.
const _listed = '127.0.0.1:8765';

/// The app's client's adapter: answers every request 200 with an empty JSON
/// listing, and keeps the address each was sent to.
final class _Recording implements HttpClientAdapter {
  final asked = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked.add('${options.uri}');
    return ResponseBody.fromString(
      '[]',
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// skyDioProvider over [adapter]: the app's client, which the plain fetcher
/// reads at each request.
Override _client(_Recording adapter) => skyDioProvider.overrideWith((ref) {
  final dio = Dio()..httpClientAdapter = adapter;
  ref.onDispose(dio.close);
  return dio;
});

/// Keeps each provider added to a container it observes.
final class _Added extends ProviderObserver {
  final providers = <Object>[];

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) =>
      providers.add(context.provider);
}

/// [url] fetched through [container]'s catalog fetcher, as a catalog fetches
/// a listing: the empty one comes back from wherever it went.
Future<void> _fetch(ProviderContainer container, String url) async {
  final fetched = await container
      .read(catalogFetcherProvider)
      .fetch(
        Uri.parse(url),
        source: ExtensionId(ExtensionSystem.cloudstream, url),
        maxBytes: 1 << 20,
        priority: CallPriority.onScreen,
        scope: CallScope(),
      );
  expect(fetched, isA<CatalogFetched>(), reason: url);
}

/// The app's extension stores over a database in memory, and the stored
/// preferences holding [prefs], with the data layer ready, or ready once
/// [ready] completes when [open] is given it, and a launch that leaves
/// extensions in unless [open] is given another [SafeStartDecision]. It notes
/// each table a write reaches. Closed by [close], or after the test.
final class _Data {
  _Data._(
    this.container,
    this.preferences,
    this._db,
    this.written,
    this._watch,
  );

  static Future<_Data> open({
    SafeStartDecision decision = SafeStartDecision.normal,
    Map<String, Object> prefs = const {},
    Future<void>? ready,
  }) async {
    final preferences = await testPreferences(prefs);
    final db = AppDatabase.memory();
    final written = <String>[];
    final watch = db.tableUpdates().listen(
      (updates) => written.addAll([for (final update in updates) update.table]),
    );
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWith((ref) => db),
        dataReadyProvider.overrideWith((ref) => ready ?? Future<void>.value()),
        preferencesProvider.overrideWithValue(preferences),
        safeStartDecisionProvider.overrideWithValue(decision),
      ],
    );
    final data = _Data._(container, preferences, db, written, watch);
    addTearDown(data.close);
    return data;
  }

  final ProviderContainer container;
  final Preferences preferences;
  final AppDatabase _db;

  /// Each table a write reached since [open], in order: drift reports every
  /// insert, update and delete made through the database.
  final List<String> written;
  final StreamSubscription<Set<TableUpdate>> _watch;

  /// Every preference the app keeps, as it is stored.
  Map<String, Object?> get stored => {
    for (final key in PrefKeys.all) key.name: preferences.peekRaw(key.name),
  };

  /// Whether [close] has run.
  bool _closed = false;

  /// Stops noting writes, disposes the container and closes the database,
  /// once: before the next case's opens, so no two databases are open at once.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _watch.cancel();
    container.dispose();
    await _db.close();
  }
}

/// A rig whose database holds what [write] writes, which the rig is seen to
/// note: its record of writes is live. drift tells a write's tables a turn of
/// the event queue after it, which the pump waits out.
Future<_Data> _holding(Future<void> Function(_Data data) write) async {
  final data = await _Data.open();
  await write(data);
  await pumpEventQueue();
  expect(data.written, isNotEmpty, reason: "the rig notes a store's write");
  return data;
}

/// [system]'s repository row at a synthetic address, in [state].
ExtensionRepository _repository(
  ExtensionSystem system, {
  String state = ExtensionRepository.activeState,
}) => ExtensionRepository(
  system: system,
  url: 'https://${system.name}.invalid/repo.json',
  kind: system == ExtensionSystem.stremio
      ? ExtensionRepository.addonKind
      : ExtensionRepository.repositoryKind,
  state: state,
  addedAt: DateTime.utc(2026, 11, 21),
);

void main() {
  testWidgets('withRootOverrides mounts the root scope again with the '
      'overrides added, and leaves a root that is no scope as it is', (
    tester,
  ) async {
    final adapter = _Recording();
    final observer = _Added();
    // A root as bootstrap() builds one, with a key, observers and a retry of
    // its own, and two overrides a suite adds to it.
    final own = [deviceFactsProvider.overrideWithValue(_phone)];
    const skipping = SafeStartDecision(skipExtensions: true, failedStarts: 2);
    final more = [
      safeStartDecisionProvider.overrideWithValue(skipping),
      _client(adapter),
    ];
    const app = SizedBox(key: Key('app'));
    final root = ProviderScope(
      key: const Key('root'),
      overrides: own,
      observers: [observer],
      retry: (count, error) => null,
      child: app,
    );

    final mounted = withRootOverrides(root, more);
    expect(mounted, isNot(same(root)), reason: 'a scope mounted again');
    expect(mounted, isA<ProviderScope>());
    final scope = mounted as ProviderScope;
    final expected = [...own, ...more];
    expect(scope.overrides, hasLength(expected.length));
    expect(
      [
        for (var i = 0; i < expected.length; i++)
          identical(scope.overrides[i], expected[i]),
      ],
      [true, true, true],
      reason:
          "the root's own overrides come first, then the ones added, "
          'each in its order',
    );
    expect(scope.key, root.key);
    expect(scope.observers, same(root.observers));
    expect(scope.retry, same(root.retry));
    expect(scope.child, same(app));

    // Mounted, the root's own override and the ones added each hold, and the
    // root's observer sees their providers added.
    await tester.pumpWidget(scope);
    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const Key('app'))),
    );
    expect(container.read(deviceFactsProvider), _phone);
    expect(container.read(safeStartDecisionProvider), skipping);
    expect(container.read(skyDioProvider).httpClientAdapter, same(adapter));
    expect(
      observer.providers,
      containsAll([deviceFactsProvider, safeStartDecisionProvider]),
    );
    await tester.pumpWidget(const SizedBox());

    // A start that failed mounts its failure screen, which has no scope.
    const failure = SizedBox(key: Key('failure'));
    expect(withRootOverrides(failure, more), same(failure));
  });

  testWidgets('withPlainOrigins adds its fetcher through withRootOverrides', (
    tester,
  ) async {
    final adapter = _Recording();
    final observer = _Added();
    // A root as bootstrap() builds one, with a key, observers and a retry of
    // its own.
    final overrides = [
      deviceFactsProvider.overrideWithValue(_phone),
      _client(adapter),
    ];
    const app = SizedBox(key: Key('app'));
    final root = ProviderScope(
      key: const Key('root'),
      overrides: overrides,
      observers: [observer],
      retry: (count, error) => null,
      child: app,
    );

    // What withRootOverrides makes of the root with one override added: the
    // root's own first, in their order, then the one, with the root's key,
    // observers, retry and child.
    final mounted = withPlainOrigins(root, {_listed});
    expect(mounted, isA<ProviderScope>());
    final scope = mounted as ProviderScope;
    expect(scope.overrides, hasLength(overrides.length + 1));
    expect(
      [
        for (var i = 0; i < overrides.length; i++)
          identical(scope.overrides[i], overrides[i]),
      ],
      [true, true],
      reason: "the root's own overrides come first, in their order",
    );
    expect(scope.key, root.key);
    expect(scope.observers, same(root.observers));
    expect(scope.retry, same(root.retry));
    expect(scope.child, same(app));

    // Mounted, the one added is the plain catalog fetcher: an https address
    // of a listed origin goes over http, through the root's own client, and
    // the root's observer sees the fetcher added.
    await tester.pumpWidget(scope);
    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const Key('app'))),
    );
    await tester.runAsync(
      () => _fetch(container, 'https://$_listed/cs/repo.json'),
    );
    expect(adapter.asked, ['http://$_listed/cs/repo.json']);
    expect(observer.providers, contains(catalogFetcherProvider));
    await tester.pumpWidget(const SizedBox());

    // A start that failed mounts its failure screen, which has no scope.
    const failure = SizedBox(key: Key('failure'));
    expect(withPlainOrigins(failure, {_listed}), same(failure));

    // And withRootOverrides is what mounts it: withPlainOrigins hands it the
    // fetcher and makes no scope of its own, so no copy of the remount can
    // drift from the one every suite's override goes through.
    final body =
        parseString(
              content: File('integration_test/support/plain_app.dart')
                  .readAsStringSync(),
            ).unit.declarations
            .whereType<FunctionDeclaration>()
            .singleWhere(
              (function) => function.name.lexeme == 'withPlainOrigins',
            )
            .functionExpression
            .body
            .toSource();
    expect(body, contains('withRootOverrides('));
    expect(body, contains('plainCatalogFetcher('));
    expect(body, isNot(contains('ProviderScope(')));
  });

  test('the plain fetcher sends https to a listed origin as http, and any '
      'other request as it is, reading the origins at each request', () async {
    final adapter = _Recording();
    final plain = {_listed};
    final container = ProviderContainer(
      overrides: [
        deviceFactsProvider.overrideWithValue(_phone),
        _client(adapter),
        plainCatalogFetcher(plain),
      ],
    );
    addTearDown(container.dispose);
    for (final url in [
      'https://$_listed/cs/repo.json?k=v',
      // Another origin, another port, no port, and http already.
      'https://repo.invalid/cs/repo.json',
      'https://127.0.0.1:8766/SkyStreamTest.cs3',
      'https://127.0.0.1/SkyStreamTest.cs3',
      'http://$_listed/SkyStreamTest.cs3',
    ]) {
      await _fetch(container, url);
    }
    // An origin added once the fetcher is built, as a server that starts
    // after the app: the next request reads it.
    const later = '127.0.0.1:40123';
    await _fetch(container, 'https://$later/sky/repo.json');
    plain.add(later);
    await _fetch(container, 'https://$later/sky/repo.json');
    expect(adapter.asked, [
      'http://$_listed/cs/repo.json?k=v',
      'https://repo.invalid/cs/repo.json',
      'https://127.0.0.1:8766/SkyStreamTest.cs3',
      'https://127.0.0.1/SkyStreamTest.cs3',
      'http://$_listed/SkyStreamTest.cs3',
      'https://$later/sky/repo.json',
      'http://$later/sky/repo.json',
    ]);
  });

  test('expectFreshExtensionState reads the stores once the data layer is '
      'ready, passes on a fresh state, and fails, writing nothing, on a '
      'repository row, a plugin row, a switch off, or a safe start that '
      'leaves extensions out', () async {
    final fresh = await _Data.open();
    final freshPrefs = fresh.stored;
    await expectFreshExtensionState(fresh.container);
    await pumpEventQueue();
    expect(fresh.written, isEmpty, reason: 'fresh: no table written');
    expect(fresh.stored, freshPrefs, reason: 'fresh: no preference written');
    await fresh.close();

    // It reads the stores only once the data layer is ready (Rulings 2K-35
    // and 2K-56, M2). Held open, the check is still pending once the event
    // queue has run dry, where stores in memory would have answered it; let
    // go, it finishes, writing nothing.
    final ready = Completer<void>();
    final held = await _Data.open(ready: ready.future);
    final heldPrefs = held.stored;
    var finished = false;
    final check = expectFreshExtensionState(held.container)
        .then((_) => finished = true);
    await pumpEventQueue();
    expect(finished, isFalse, reason: 'the check waits for the data layer');
    ready.complete();
    await check;
    expect(finished, isTrue, reason: 'the data layer ready, the check ends');
    await pumpEventQueue();
    expect(held.written, isEmpty, reason: 'held: no table written');
    expect(held.stored, heldPrefs, reason: 'held: no preference written');
    await held.close();

    // And what it reads is the ready state: a row written while the data
    // layer is held, as a v2 import's are on a device, fails it. A check that
    // read the stores before its wait, then waited, would pass on that early
    // empty read.
    final importing = Completer<void>();
    final imported = await _Data.open(ready: importing.future);
    final failing = expectLater(
      expectFreshExtensionState(imported.container),
      throwsA(
        isA<TestFailure>().having(
          (f) => f.message,
          'message',
          contains('cloudstream has repository rows'),
        ),
      ),
    );
    await pumpEventQueue();
    await imported.container
        .read(extensionRepositoryStoreProvider)
        .upsert(_repository(ExtensionSystem.cloudstream));
    await pumpEventQueue();
    // The import's row, written above, is no write of the check's.
    imported.written.clear();
    final importedPrefs = imported.stored;
    importing.complete();
    await failing;
    await pumpEventQueue();
    expect(imported.written, isEmpty, reason: 'imported: no table written');
    expect(imported.stored, importedPrefs, reason: 'imported: none written');
    await imported.close();

    // Each state that isn't fresh, how it is made, and what the check says.
    final stale = <(String, Future<_Data> Function(), String)>[
      for (final system in ExtensionSystem.values)
        (
          '${system.name}: a repository row',
          () => _holding(
            (data) => data.container
                .read(extensionRepositoryStoreProvider)
                .upsert(_repository(system)),
          ),
          '${system.name} has repository rows',
        ),
      (
        'cloudstream: a removed repository row',
        () => _holding(
          (data) => data.container
              .read(extensionRepositoryStoreProvider)
              .upsert(
                _repository(
                  ExtensionSystem.cloudstream,
                  state: ExtensionRepository.removedState,
                ),
              ),
        ),
        'cloudstream has repository rows',
      ),
      // A switched-off choice: the one write that makes a row for every
      // system, since a Nuvio row is the person's choice of a scraper, which
      // the store's upsert never makes.
      for (final system in ExtensionSystem.values)
        (
          '${system.name}: a plugin row',
          () => _holding(
            (data) => data.container
                .read(extensionPluginStoreProvider)
                .setEnabled(ExtensionId(system, 'synthetic'), false),
          ),
          '${system.name} has plugin rows',
        ),
      (
        "CloudStream's switch off",
        () => _Data.open(prefs: {PrefKeys.cloudStreamEnabled.name: false}),
        "CloudStream's switch is off",
      ),
      (
        "Nuvio's switch off",
        () => _Data.open(prefs: {PrefKeys.nuvioEnabled.name: false}),
        "Nuvio's switch is off",
      ),
      (
        'a safe start that leaves extensions out',
        () => _Data.open(
          decision: const SafeStartDecision(
            skipExtensions: true,
            failedStarts: 2,
          ),
        ),
        'leaves extensions out (safe start)',
      ),
    ];
    for (final (what, open, says) in stale) {
      final data = await open();
      // The case's own row, written above, is no write of the check's.
      data.written.clear();
      final before = data.stored;
      await expectLater(
        expectFreshExtensionState(data.container),
        throwsA(
          isA<TestFailure>().having(
            (f) => f.message,
            'message',
            contains(says),
          ),
        ),
        reason: what,
      );
      await pumpEventQueue();
      expect(data.written, isEmpty, reason: '$what: no table written');
      expect(data.stored, before, reason: '$what: no preference written');
      await data.close();
    }
  });

  test('expectPreviewApp passes as the preview app, and fails at once as the '
      "production app, or as Windows's or Linux's package name", () async {
    // The app's own id, as package_info_plus gives it: all the check reads.
    void runningAs(String packageName) => PackageInfo.setMockInitialValues(
      appName: 'SkyStream',
      packageName: packageName,
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );

    runningAs(AppChannel.preview.applicationId);
    await expectPreviewApp();

    // The production app's id, which a prefix or a substring would pass;
    // the name Windows and Linux give, whatever the channel; and none.
    for (final packageName in [
      AppChannel.production.applicationId,
      'skystream',
      '',
    ]) {
      runningAs(packageName);
      await expectLater(
        expectPreviewApp(),
        throwsA(
          isA<TestFailure>().having(
            (f) => f.message,
            'message',
            contains('preview app only'),
          ),
        ),
        reason: "'$packageName'",
      );
    }
  });

  test(
    "expectTestApp passes as the preview app and as a test's own, and fails at "
    'once as the production app',
    () async {
      void runningAs(String packageName) => PackageInfo.setMockInitialValues(
        appName: 'SkyStream',
        packageName: packageName,
        version: '1.0.0',
        buildNumber: '1',
        buildSignature: '',
      );

      final production = AppChannel.production.applicationId;
      for (final packageName in [
        AppChannel.preview.applicationId,
        '$production.perf',
      ]) {
        runningAs(packageName);
        await expectTestApp();
      }
      for (final packageName in [production, '${production}2', '']) {
        runningAs(packageName);
        await expectLater(
          expectTestApp(),
          throwsA(
            isA<TestFailure>().having(
              (f) => f.message,
              'message',
              contains("never the production app's"),
            ),
          ),
          reason: "'$packageName'",
        );
      }
    },
    skip: Platform.isMacOS
        ? false
        : 'elsewhere it asks for a folder, not an id',
  );
}
