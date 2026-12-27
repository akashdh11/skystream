part of 'js_pool_test.dart';

/// What the tests share: the app's providers over a temporary support folder,
/// the test server, and the plugins registered with the runtime.
final class _Rig {
  _Rig._(
    this.facts,
    this.server,
    this.container,
    this.workerErrors,
    this.clearance,
    this.bridge,
    this._support,
    this.preferences,
    this.sky,
  );

  /// Makes the rig, and adds to [undo] what undoes each part, as it is made.
  static Future<_Rig> open(List<Future<void> Function()> undo) async {
    final facts = await readDeviceFacts();
    final support = await Directory.systemTemp.createTemp('js_pool_test_');
    undo.add(() async {
      try {
        await support.delete(recursive: true);
      } on FileSystemException {
        // Left for the system's own sweep of its temporary folder.
      }
    });
    final server = await TestHttpServer.start();
    undo.add(server.close);
    _serveSite(server);
    final sky = SyntheticSkyStream.serve(
      server,
      batches: const [SkyStreamBatch(count: 20)],
    );
    final nuvioCode = _nuvioScrapers(
      'http://${server.base.host}:${server.base.port}',
    );
    _serveNuvio(server, nuvioCode);

    // The clearances in memory: the app's own are never read.
    final keys = await SiteKeys.load();
    final store = ClearanceStore();
    Clearance.instance.debugUse(
      store: store,
      siteKeys: keys,
      solver: ClearanceSolver(store: store, siteKeys: keys),
    );

    // The preferences, which start-up opens: an empty store in memory, never
    // the app's own. The catalogs read the person's switches there.
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final preferences = await Preferences.open();

    final workerErrors = <String>[];
    final clearance = _HoldingClearance();
    // The app's pool, built as `jsPoolProvider` builds it, but for its
    // bridge: it counts the `nuvio` slots open, and its clearance is the
    // app's own except for `solveSite`, which a case may hold.
    _CountingBridge? bridge;
    final container = ProviderContainer(
      overrides: [
        // As `jsPoolProvider` builds the pool, but for the counting bridge,
        // the holding clearance, no resize hook (the facts are fixed), and no
        // safe-start close (moot: the safe start below leaves extensions in).
        jsPoolProvider.overrideWith((ref) {
          final log = ref.read(extensionLogProvider);
          final counting = bridge = _CountingBridge(
            http: AppExtensionHttp(() => ref.read(skyDioProvider)),
            clearance: clearance,
            data: ref.watch(extensionDataStoreProvider),
            log: log,
          );
          final pool = JsPool(
            scheduler: ref.watch(extensionSchedulerProvider),
            limits: ref.read(deviceFactsProvider).limits,
            bridge: counting,
            failures: ref.watch(extensionFailureStoreProvider),
            reportError: ref.read(workerErrorReporterProvider),
            log: log,
            debugLog: talker.debug,
            cache: JsBytecodeCache(
              Directory(p.join(support.path, 'extensions', 'cache', 'js')),
            ),
          );
          ref.onDispose(pool.close);
          return pool;
        }),
        deviceFactsProvider.overrideWithValue(facts),
        appSupportDirectoryProvider.overrideWithValue(support),
        safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
        workerErrorReporterProvider.overrideWithValue(
          (worker, error, stack) => workerErrors.add(worker),
        ),
        dohSettingsStoreProvider.overrideWithValue(const DefaultDohSettings()),
        preferencesProvider.overrideWithValue(preferences),
      ],
    );
    undo.add(() async {
      final closes = container.read(databaseClosesProvider);
      // The runtime and the pool close first, so their workers stop and
      // their cache writes end before the folder goes.
      if (container.read(skyStreamRuntimeProvider.exists)) {
        await container.read(skyStreamRuntimeProvider).close();
      }
      if (container.read(jsPoolProvider.exists)) {
        await container.read(jsPoolProvider).close();
      }
      container.dispose();
      await closes.settle(const Duration(seconds: 10));
    });
    // The pool is built here, so the bridge is made before the rig is.
    container.read(jsPoolProvider);
    final rig = _Rig._(
      facts,
      server,
      container,
      workerErrors,
      clearance,
      bridge!,
      support,
      preferences,
      sky,
    );

    // What the app has made before a plugin runs: the database's first
    // statement and the HTTP client's first request. Neither is the pool's,
    // so neither counts in its baselines. No plugin's request is sent, so the
    // plugin HTTP bridge's first use falls in the 20 plugins' figure.
    await container.read(extensionDataStoreProvider).get('js_pool_test');
    await container.read(skyDioProvider).get<Object?>('${rig.site}/warm');

    final runtime = rig.runtime;
    final folder = await _installTemplate(support);
    final template = await SkyStreamPluginSource.read(
      folder,
      customBaseUrl: rig.site,
    );
    expect(template, isNotNull, reason: 'the template is in its folder');
    await runtime.register(template!);
    rig.templatePackage = template.packageName;
    await runtime.register(
      SkyStreamPluginSource(
        packageName: _emptyPackage,
        version: 1,
        manifest: syntheticManifest(_emptyPackage),
        script: _emptyScript,
      ),
    );
    for (var i = 0; i < sky.packages.length; i++) {
      await runtime.register(sky.source(i));
    }

    // Nuvio's runtimes, closed before the pool is.
    rig.nuvio = rig._nuvioRuntime(_nuvioBudget);
    rig.nuvioHeld = rig._nuvioRuntime(_nuvioHeldBudget);
    rig.nuvioDeep = rig._nuvioRuntime(_nuvioDeepBudget);
    undo.add(() async {
      await rig.nuvio.close();
      await rig.nuvioHeld.close();
      await rig.nuvioDeep.close();
    });
    final repository = NuvioRepository(
      manifestUrl: rig.nuvioManifestUrl,
      manifest: NuvioManifest.parse({
        'name': 'Synthetic',
        'version': '1.0.0',
        'scrapers': [
          for (final key in nuvioCode.keys)
            {
              'id': key,
              'name': key.toUpperCase(),
              'version': '1.0.0',
              'filename': '$key.js',
            },
        ],
      }, repositoryUrl: rig.nuvioManifestUrl),
      position: 0,
    );
    rig.nuvio.setRepositories([repository]);
    rig.nuvioHeld.setRepositories([repository]);
    rig.nuvioDeep.setRepositories([repository]);
    return rig;
  }

  /// The device's own facts, as start-up reads them.
  final DeviceFacts facts;
  final _HoldingClearance clearance;
  final _CountingBridge bridge;
  final Directory _support;
  final TestHttpServer server;
  final ProviderContainer container;

  /// The preferences the container's providers read: in memory, empty.
  final Preferences preferences;

  /// Plan 2D-14's 20 synthetic plugins and the site they ask, on [server]:
  /// the rig registers each one's source with the runtime.
  final SyntheticSkyStream sky;

  /// The worker of each report the pool sent.
  final List<String> workerErrors;

  /// The template's package, as its manifest names it.
  late final String templatePackage;

  /// Nuvio's runtime with the short budgets, the one of 7 s the held clock's
  /// case runs on, and the one of 20 s the deep page runs on.
  late final NuvioRuntime nuvio;
  late final NuvioRuntime nuvioHeld;
  late final NuvioRuntime nuvioDeep;

  /// The synthetic repository's manifest address: its scrapers' code is at
  /// `/nuvio/<id>.js` beside it.
  String get nuvioManifestUrl => '$site/nuvio/manifest.json';

  /// A Nuvio runtime over the app's own providers, as `nuvioRuntimeProvider`
  /// builds one, with [budget] as its run budget and 12 s of check wait. Its
  /// code is [code]'s when given, else a store's of its own over
  /// `<support>/nuvio_plugins`.
  NuvioRuntime _nuvioRuntime(Duration budget, {NuvioCodeStore? code}) {
    final scheduler = container.read(extensionSchedulerProvider);
    final log = container.read(extensionLogProvider);
    final http = AppExtensionHttp(() => container.read(skyDioProvider));
    return NuvioRuntime(
      pool: pool,
      scheduler: scheduler,
      http: http,
      vault: container.read(nuvioSettingsVaultProvider),
      code:
          code ??
          NuvioCodeStore(
            Directory(p.join(_support.path, 'nuvio_plugins')),
            http: http,
            scheduler: scheduler,
            log: log,
          ),
      tmdbKey: () => '',
      platform: nuvioPlatformName(),
      ramClass: facts.ramClass,
      log: log,
      runBudget: budget,
      maxCheckWait: _nuvioMaxCheckWait,
    );
  }

  ExtensionId _idOf(String scraper) =>
      ExtensionIds.nuvio(nuvioManifestUrl, scraper);

  /// Every snapshot of a fan-out of [scrapers] on [runtime], to its end.
  Future<List<NuvioStreamsProgress>> fanOut(
    NuvioRuntime runtime,
    NuvioStreamRequest request,
    Set<String> scrapers, {
    bool fresh = false,
  }) => runtime
      .streams(
        request,
        scope: CallScope(),
        only: {for (final scraper in scrapers) _idOf(scraper)},
        fresh: fresh,
      )
      .toList();

  NuvioScraperStatus statusOf(NuvioStreamsProgress progress, String scraper) =>
      progress.statuses.singleWhere(
        (status) => status.scraper == _idOf(scraper),
      );

  /// The outcome [scraper] ended with, as the line gives it ([_outcomeOf]).
  String outcomeOf(NuvioStreamsProgress progress, String scraper) =>
      _outcomeOf(statusOf(progress, scraper));

  JsPool get pool => container.read(jsPoolProvider);
  SkyStreamRuntime get runtime => container.read(skyStreamRuntimeProvider);

  /// The test server's address, with no path: the plugins' base URL.
  String get site => 'http://${server.base.host}:${server.base.port}';

  /// The template's provider.
  SkyStreamProvider get template => providerOf(templatePackage);

  /// The provider of synthetic plugin [index].
  SkyStreamProvider synthetic(int index) => providerOf(sky.packages[index]);

  /// The provider of the one-provider plugin [packageName], registered with
  /// the runtime.
  SkyStreamProvider providerOf(String packageName) =>
      runtime.provider(SkyStreamRuntime.baseNamespaceOf(packageName))!;

  /// A slot of the pool's own for [packageName], with [script] loaded into it
  /// as the wrapper loads a plugin.
  Future<JsSlotRef> loadedSlot(String packageName, String script) async {
    final namespace = SkyStreamRuntime.baseNamespaceOf(packageName);
    final slot = await pool.openSlot(
      ExtensionId(ExtensionSystem.skystream, packageName),
      JsSlotKind.skyStream,
      preferences: const {},
    );
    await pool.evalIn(
      slot,
      namespace,
      buildSkyStreamWrapper(
        script,
        namespace: namespace,
        manifest: syntheticManifest(packageName),
      ),
    );
    return slot;
  }

  /// [packageName]'s `getHome` in [slot], through `JsPool.invoke`.
  Future<Object?> call(
    JsSlotRef slot,
    String packageName, {
    Duration? timeout,
  }) => pool.invoke(
    slot,
    SkyStreamRuntime.baseNamespaceOf(packageName),
    'getHome',
    const [],
    priority: CallPriority.onScreen,
    scope: CallScope(),
    timeout: timeout,
  );
}

/// The rig's own route on the test server, `/warm`, which the app's client
/// asks before any plugin runs. Plan 2D-14's site beside it is the
/// generator's ([SyntheticSkyStream]).
void _serveSite(TestHttpServer server) =>
    server.route('/warm', (request) => answerJson(request, {'ok': true}));

/// Installs SkyStream's template from the app's bundle into [support]'s
/// plugin folder, `extensions/plugin/<package>/`, where v2's install puts a
/// plugin, and gives that folder.
Future<Directory> _installTemplate(Directory support) async {
  final manifest = await _asset('assets/plugins/plugin.json');
  final script = await _asset('assets/plugins/plugin.js');
  final json = jsonDecode(utf8.decode(manifest)) as Map<String, Object?>;
  final folder = Directory(
    p.join(
      support.path,
      'extensions',
      'plugin',
      json['packageName']! as String,
    ),
  );
  await folder.create(recursive: true);
  await File(p.join(folder.path, 'plugin.json')).writeAsBytes(manifest);
  await File(p.join(folder.path, 'plugin.js')).writeAsBytes(script);
  return folder;
}

Future<Uint8List> _asset(String key) async {
  final data = await rootBundle.load(key);
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

/// [limits] with one JS worker: what the baselines and the runaway hold the
/// pool to while they place their slots.
RuntimeLimits _oneWorker(RuntimeLimits limits) => RuntimeLimits(
  jsConcurrency: 1,
  cs3Concurrency: limits.cs3Concurrency,
  jsHeapStartMb: limits.jsHeapStartMb,
  jsHeapSafeMaxMb: limits.jsHeapSafeMaxMb,
  botCheckPages: limits.botCheckPages,
  imageMemoryCacheMb: limits.imageMemoryCacheMb,
);

/// The process's resident memory: the median of three reads, each after a
/// 1 s wait, as the QoE suite reads `ProcessInfo.currentRss`.
Future<int> _rss() async {
  final reads = <int>[];
  for (var i = 0; i < 3; i++) {
    await Future<void>.delayed(const Duration(seconds: 1));
    reads.add(ProcessInfo.currentRss);
  }
  return (reads..sort())[1];
}

/// [bytes] of RSS in MiB, to one decimal place, as the QoE suite gives
/// memory.
double _mb(int bytes) => (bytes / (1 << 20) * 10).round() / 10;

/// [bytes] of a runtime's own heap in MiB, to two decimal places: the count
/// is exact, and a slot's is a fraction of a MiB. Null when it was not read.
double? _runtimeMb(int? bytes) =>
    bytes == null ? null : (bytes / (1 << 20) * 100).round() / 100;

/// The app's clearance but for `solveSite`, which answers `cf_clearance=ok`,
/// after [hold] when one is set: the held check of a case.
final class _HoldingClearance implements ClearanceAccess {
  final _app = const AppClearanceAccess();

  /// How long `solveSite` waits before it answers; null, it asks the app's.
  Duration? hold;

  /// How many held solves were asked, and how long the last one waited.
  int solves = 0;
  int heldMs = 0;

  @override
  Map<String, String> withClearance(Uri url, Map<String, String> headers) =>
      _app.withClearance(url, headers);

  @override
  Future<bool> clearPageCheck(
    Uri url,
    int statusCode,
    String body, {
    Map<String, List<String>> headers = const {},
    bool personWaiting = false,
    bool Function()? stillWaiting,
    String? checkSource,
  }) => _app.clearPageCheck(
    url,
    statusCode,
    body,
    headers: headers,
    personWaiting: personWaiting,
    checkSource: checkSource,
  );

  @override
  Future<String?> solveCaptcha(
    String siteKey,
    Uri page, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) => _app.solveCaptcha(
    siteKey,
    page,
    personWaiting: personWaiting,
    checkSource: checkSource,
  );

  @override
  Future<SiteClearance?> solveSite(
    Uri url, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async {
    final wait = hold;
    if (wait == null) {
      return _app.solveSite(
        url,
        personWaiting: personWaiting,
        checkSource: checkSource,
      );
    }
    solves++;
    final watch = Stopwatch()..start();
    await Future<void>.delayed(wait);
    heldMs = watch.elapsedMilliseconds;
    return const SiteClearance(
      cookies: {'cf_clearance': 'ok'},
      userAgent: 'Held/1.0',
    );
  }
}

/// The app's bridge, which counts the `nuvio` slots: how many it attached,
/// how many are open, and the most that were open at once.
final class _CountingBridge extends MainBridge {
  _CountingBridge({
    required super.http,
    required super.clearance,
    required super.data,
    super.log,
  });

  int opened = 0;
  int open = 0;
  int maxOpen = 0;

  /// Starts a new count, with what is open now.
  void resetCounts() {
    opened = 0;
    maxOpen = open;
  }

  @override
  BridgeSlot attach(
    ExtensionId owner, {
    required JsSlotKind kind,
    required Map<String, String> preferences,
    required void Function(BridgeReply reply) reply,
    required void Function({required bool held}) holdClock,
  }) {
    final slot = super.attach(
      owner,
      kind: kind,
      preferences: preferences,
      reply: reply,
      holdClock: holdClock,
    );
    if (kind != JsSlotKind.nuvio) return slot;
    opened++;
    open++;
    if (open > maxOpen) maxOpen = open;
    return _CountedSlot(slot, this);
  }
}

/// A `nuvio` slot's bridge, its close counted.
final class _CountedSlot implements BridgeSlot {
  _CountedSlot(this._slot, this._bridge);

  final BridgeSlot _slot;
  final _CountingBridge _bridge;
  bool _closed = false;

  @override
  ExtensionId get owner => _slot.owner;

  @override
  String installScript(String namespace) => _slot.installScript(namespace);

  @override
  void Function() openCall(
    String namespace,
    String export, {
    bool background = false,
  }) => _slot.openCall(namespace, export, background: background);

  @override
  Future<void> handle(BridgeCall call) => _slot.handle(call);

  @override
  void close() {
    _slot.close();
    if (_closed) return;
    _closed = true;
    _bridge.open--;
  }
}
