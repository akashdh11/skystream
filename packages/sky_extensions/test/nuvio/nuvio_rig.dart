// What the Nuvio runtime's tests share (plan 2E-6): a pool on real worker
// isolates with the host QuickJS library, which tool/check.sh points
// LIBQUICKJSC_TEST_PATH at; the real main bridge, so each `nuvio` slot gets
// the real `NuvioBridgeSlot` (2E-5), over a fake `ExtensionHttp` that routes
// synthetic hosts and a fake `ClearanceAccess`; an in-memory
// `ExtensionDataStore`; a code store over a temporary folder; the logs; and
// a `NuvioRuntime` over them, with its run budget and check wait scaled down
// (a real pool can't run in fake time).
//
// Every scraper and manifest is synthetic, in a Dart string or map, on
// `.test` and `.invalid` hosts. A scraper's code is served at
// `https://repo.test/<id>.js`, and the code store fetches it from there.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/js/worker/js_slot.dart'
    show debugExtraChannels;

import 'fake_secrets.dart';
import 'were_there_before.dart';

/// The repository every test registers unless it names another.
const kRepoUrl = 'https://repo.test/manifest.json';

/// What the probe channel's worker entry registers: a channel a scraper calls
/// with `sendMessage('nuvio_probe', JSON.stringify({}))`, which answers the
/// name of the isolate that evaluates it.
const kProbeChannel = 'nuvio_probe';

/// A rig, closed after the test. Its pool's heap policy is the low class's
/// on a 1 GB device unless given: a 64 MB start and a 256 MB safe maximum. With
/// [after], it is that one's phone as the next start of the app finds it.
NuvioRig nuvioRig({
  NuvioRig? after,
  AppDatabase? db,
  int jsConcurrency = 2,
  Duration runBudget = const Duration(seconds: 10),
  Duration maxCheckWait = const Duration(seconds: 4),
  String platform = 'android',
  RamClass ramClass = RamClass.low,
  int jsHeapStartMb = 64,
  int jsHeapSafeMaxMb = 256,
  Duration? wedgeWait,
}) {
  final rig = NuvioRig(
    after: after,
    db: db,
    jsConcurrency: jsConcurrency,
    runBudget: runBudget,
    maxCheckWait: maxCheckWait,
    platform: platform,
    ramClass: ramClass,
    jsHeapStartMb: jsHeapStartMb,
    jsHeapSafeMaxMb: jsHeapSafeMaxMb,
    wedgeWait: wedgeWait,
  );
  addTearDown(rig.close);
  return rig;
}

final class NuvioRig {
  /// On [db], which it closes at its end, or on that of the rig [after] which it
  /// starts.
  NuvioRig({
    NuvioRig? after,
    AppDatabase? db,
    this.jsConcurrency = 2,
    Duration runBudget = const Duration(seconds: 10),
    Duration maxCheckWait = const Duration(seconds: 4),
    String platform = 'android',
    RamClass ramClass = RamClass.low,
    int jsHeapStartMb = 64,
    int jsHeapSafeMaxMb = 256,
    Duration? wedgeWait,
  }) : _db = after?.db ?? db ?? AppDatabase.memory(),
       _ownsDb = after == null,
       secrets = after?.secrets ?? FakeSecrets(),
       scheduler = RecordingScheduler(
         LaneScheduler(
           limits: LaneLimits(js: jsConcurrency, cloudstream: 1, http: 4),
         ),
       ),
       codeFolder = Directory.systemTemp.createTempSync('nuvio_rig') {
    data = ExtensionDataStore(_db);
    vault = NuvioSettingsVault(
      secrets: secrets,
      rows: NuvioSettingsStore(_db),
      log: (line, {bool warning = false}) => logs.add(line),
    );
    bridge = CountingBridge(
      http: http,
      clearance: clearance,
      data: data,
      log: (line, {bool warning = false}) => bridgeLogs.add(line),
    );
    pool = JsPool(
      scheduler: scheduler,
      limits: RuntimeLimits(
        jsConcurrency: jsConcurrency,
        cs3Concurrency: 1,
        jsHeapStartMb: jsHeapStartMb,
        jsHeapSafeMaxMb: jsHeapSafeMaxMb,
        botCheckPages: 1,
        imageMemoryCacheMb: 32,
      ),
      bridge: bridge,
      failures: failures,
      reportError: (worker, error, stack) => reports.add(worker),
      log: (line, {bool warning = false}) => poolLogs.add(line),
      debugLog: debugLogs.add,
      spawnWorker: _spawn,
      wedgeGrace: wedgeWait ?? const Duration(seconds: 10),
      wedgeConfirmation: wedgeWait ?? const Duration(seconds: 2),
    );
    code = NuvioCodeStore(
      Directory('${codeFolder.path}/nuvio_plugins'),
      http: http,
      scheduler: scheduler,
      log: (line, {bool warning = false}) => logs.add(line),
    );
    runtime = NuvioRuntime(
      pool: pool,
      scheduler: scheduler,
      http: http,
      vault: vault,
      code: code,
      tmdbKey: _readTmdbKey,
      platform: platform,
      ramClass: ramClass,
      log: (line, {bool warning = false}) => logs.add(line),
      runBudget: runBudget,
      maxCheckWait: maxCheckWait,
    );
  }

  final int jsConcurrency;
  final AppDatabase _db;
  final bool _ownsDb;

  /// The database its stores are over: a test's other rig may share it, so
  /// the test has one database (the rig that made it closes it).
  AppDatabase get db => _db;

  late final ExtensionDataStore data;

  /// Leaves [settings] for the scraper [scraperId], as v2 did: in its row, with
  /// [kRepoUrl] among the repositories that were there before the app noted who
  /// shares those rows.
  Future<void> v2Left(String scraperId, String settings) async {
    await ExtensionRepositoryStore(_db).upsert(
      ExtensionRepository(
        system: ExtensionSystem.nuvio,
        url: kRepoUrl,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        addedAt: DateTime.utc(2026, 11),
        position: 0,
      ),
    );
    final row = NuvioSettingsRow.shared(scraperId);
    await data.setOwned(row.key, settings, owner: row.owner);
    await wereThereBefore(_db);
  }

  /// The text that is saved for [kRepoUrl]'s scraper [scraperId], in the row that
  /// it uses.
  Future<String?> savedFor(String scraperId) async =>
      (await NuvioSettingsStore(_db).read(idOf(scraperId))).value;

  /// Where the key of the saved passwords lies.
  final FakeSecrets secrets;
  late final NuvioSettingsVault vault;

  /// The pool's failure rows.
  late final failures = ExtensionFailureStore(_db);
  final http = FakeHttp();
  final clearance = FakeClearance();
  final RecordingScheduler scheduler;
  late final CountingBridge bridge;
  late final JsPool pool;
  late final NuvioCodeStore code;
  late final NuvioRuntime runtime;

  /// The code store's temporary folder.
  final Directory codeFolder;

  /// What `tmdbKey()` answers the runtime: read at each run and lookup.
  String tmdbKey = '';

  /// How many of the next reads of the key throw, as a broken preference
  /// read would.
  int tmdbKeyFailures = 0;

  String _readTmdbKey() {
    if (tmdbKeyFailures > 0) {
      tmdbKeyFailures--;
      throw StateError('the key could not be read');
    }
    return tmdbKey;
  }

  /// The runtime's and the code store's log lines.
  final logs = <String>[];

  /// The pool's own log lines.
  final poolLogs = <String>[];

  /// The scrapers' console lines, as the pool's debug log took them.
  final debugLogs = <String>[];

  /// The bridge slots' log lines.
  final bridgeLogs = <String>[];

  /// The requests the scrapers sent: every one but the code store's and the
  /// TMDB lookup's.
  List<SentRequest> get scraperRequests => [
    for (final sent in http.sent)
      if (sent.request.url.host != 'repo.test' &&
          sent.request.url.host != 'api.themoviedb.org')
        sent,
  ];

  /// Every log line of every part.
  List<String> get allLogs => [
    ...logs,
    ...poolLogs,
    ...debugLogs,
    ...bridgeLogs,
  ];

  /// The worker errors reported.
  final reports = <String>[];

  /// While set, a worker's spawn fails with it, after [spawnDelay].
  Object? failSpawn;
  Duration spawnDelay = Duration.zero;

  /// How many spawns were asked for.
  int spawns = 0;

  Future<Isolate> _spawn(
    SendPort events, {
    required SendPort onExit,
    required SendPort onError,
    required String debugName,
  }) async {
    spawns++;
    final failure = failSpawn;
    if (failure != null) {
      if (spawnDelay > Duration.zero) await Future<void>.delayed(spawnDelay);
      throw failure;
    }
    return Isolate.spawn(
      nuvioProbeWorkerMain,
      events,
      onExit: onExit,
      onError: onError,
      errorsAreFatal: true,
      debugName: debugName,
    );
  }

  /// A synthetic scraper's manifest entry, with its [code] served at
  /// `https://repo.test/<id>.js`. The entry lists [extra] too.
  Map<String, Object?> scraper(
    String id,
    String code, {
    String? name,
    String version = '1.0.0',
    Map<String, Object?> extra = const {},
  }) {
    http.answer('https://repo.test/$id.js', body: code);
    return {
      'id': id,
      'name': name ?? id.toUpperCase(),
      'version': version,
      'filename': '$id.js',
      ...extra,
    };
  }

  /// A repository at [url] listing [scrapers], as its row's listing reads.
  NuvioRepository repository(
    List<Map<String, Object?>> scrapers, {
    String url = kRepoUrl,
    int position = 0,
  }) => NuvioRepository(
    manifestUrl: url,
    manifest: NuvioManifest.parse({
      'name': 'Repo',
      'version': '1.0.0',
      'scrapers': scrapers,
    }, repositoryUrl: url),
    position: position,
  );

  /// Registers one repository listing [scrapers], and gives their ids, in
  /// order.
  List<ExtensionId> register(
    List<Map<String, Object?>> scrapers, {
    String url = kRepoUrl,
  }) {
    runtime.setRepositories([repository(scrapers, url: url)]);
    return [for (final entry in scrapers) idOf('${entry['id']}', url: url)];
  }

  /// The id of the scraper [scraperId] of the repository at [url].
  ExtensionId idOf(String scraperId, {String url = kRepoUrl}) =>
      ExtensionIds.nuvio(url, scraperId);

  /// Every snapshot of a fan-out for [request], to its end.
  Future<List<NuvioStreamsProgress>> fanOut(
    NuvioStreamRequest request, {
    CallScope? scope,
    CallPriority priority = CallPriority.sources,
    Set<ExtensionId>? only,
    bool fresh = false,
  }) => runtime
      .streams(
        request,
        scope: scope ?? CallScope(),
        priority: priority,
        only: only,
        fresh: fresh,
      )
      .toList();

  Future<void> eventually(
    FutureOr<bool> Function() done, {
    Duration within = const Duration(seconds: 10),
  }) async {
    final watch = Stopwatch()..start();
    while (!await done()) {
      if (watch.elapsed > within) fail('it never happened');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<void> close() async {
    await runtime.close();
    await pool.close();
    await scheduler.close();
    if (_ownsDb) await _db.close();
    if (codeFolder.existsSync()) codeFolder.deleteSync(recursive: true);
  }
}

/// A movie request for [id].
NuvioStreamRequest movie(String id) =>
    NuvioStreamRequest(tmdbId: id, mediaType: 'movie');

// -- Synthetic scrapers --------------------------------------------------------

/// A scraper that answers one stream, named [name], at
/// `https://cdn.test/<name>/<id>`.
String oneStream(String name) =>
    '''
module.exports = {
  getStreams: function (tmdbId) {
    return [{ url: 'https://cdn.test/$name/' + tmdbId, name: '$name' }];
  }
};
''';

/// A scraper that answers no stream.
const noStreams = '''
module.exports = { getStreams: function () { return []; } };
''';

/// A scraper that fetches [url] first, then answers one stream named by the
/// page's text.
String afterFetch(String url) =>
    '''
module.exports = {
  getStreams: async function (tmdbId) {
    var r = await fetch('$url');
    var text = await r.text();
    return [{ url: 'https://cdn.test/' + tmdbId + '/' + r.status, name: text }];
  }
};
''';

/// A scraper whose one stream is named by the probe channel's answer: the
/// isolate that evaluates it.
const probing =
    '''
module.exports = {
  getStreams: function () {
    return [{
      url: 'https://cdn.test/probe',
      name: String(sendMessage('$kProbeChannel', JSON.stringify({})))
    }];
  }
};
''';

/// A scraper whose stream is named by the id and the type it was given.
const idEcho = '''
module.exports = {
  getStreams: function (tmdbId, mediaType) {
    return [{ url: 'https://cdn.test/id', name: tmdbId + '|' + mediaType }];
  }
};
''';

/// A scraper whose stream is named by the settings it sees.
const settingsEcho = '''
module.exports = {
  getStreams: function () {
    return [{ url: 'https://cdn.test/s', name: JSON.stringify(SCRAPER_SETTINGS) }];
  }
};
''';

/// A scraper that never answers.
const neverAnswers = '''
module.exports = { getStreams: function () { return new Promise(function () {}); } };
''';

/// The failure [failure] is: an [ExtensionCrashed] of [what].
Matcher crashed(String what) => isA<ExtensionCrashed>().having(
  (failure) => failure.message,
  'message',
  endsWith(': $what'),
);

/// The status of [scraper] in [progress].
NuvioScraperStatus statusOf(NuvioStreamsProgress progress, ExtensionId id) =>
    progress.statuses.singleWhere((status) => status.scraper == id);

/// [jsWorkerMain] with the probe channel ([kProbeChannel]), and with
/// `test_spin`, which spins in Dart for the milliseconds it is given: no
/// deadline can stop it, so the pool gives the worker up (Ruling 2D-29).
void nuvioProbeWorkerMain(SendPort events) {
  debugExtraChannels = {
    kProbeChannel: (_) => Isolate.current.debugName,
    'test_spin': (args) {
      final ms = (args! as Map<Object?, Object?>)['ms']! as int;
      final watch = Stopwatch()..start();
      while (watch.elapsedMilliseconds < ms) {}
      return 'spun';
    },
  };
  jsWorkerMain(events);
}

/// The real bridge, attaching the real slots, which counts the `nuvio` slots
/// open at once: each attach is a slot opened on its worker, and each close
/// of its bridge slot a slot closed.
final class CountingBridge extends MainBridge {
  CountingBridge({
    required super.http,
    required super.clearance,
    required super.data,
    super.log,
  });

  /// The owner of each `nuvio` slot opened, in order.
  final opened = <ExtensionId>[];

  /// The owner of each `nuvio` slot closed, in order.
  final closed = <ExtensionId>[];

  /// The snapshot each `nuvio` slot opened with, in order.
  final snapshots = <Map<String, String>>[];

  /// How many `nuvio` slots are open now, and the most there ever were.
  int open = 0;
  int maxOpen = 0;

  /// Told the owner of each `nuvio` slot as it closes, while its run's
  /// answer is still on its way.
  void Function(ExtensionId owner)? onClose;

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
    opened.add(owner);
    snapshots.add(Map.of(preferences));
    open++;
    if (open > maxOpen) maxOpen = open;
    return _CountedSlot(slot, this);
  }
}

/// A `nuvio` slot's real bridge slot, its close counted.
final class _CountedSlot implements BridgeSlot {
  _CountedSlot(this._slot, this._bridge);

  final BridgeSlot _slot;
  final CountingBridge _bridge;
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
    _bridge.closed.add(owner);
    _bridge.open--;
    _bridge.onClose?.call(owner);
  }
}

/// What a route of [FakeHttp] answers a request with.
typedef FakeRoute = Future<ExtensionHttpResponse> Function(
  ExtensionHttpRequest request,
  CallScope scope,
);

/// One request [FakeHttp] was sent, and the scope it was sent under.
typedef SentRequest = ({ExtensionHttpRequest request, CallScope scope});

/// The app's port, routing synthetic addresses by `scheme://host/path` (the
/// query is not read). An address with no route fails as a host never
/// reached, sent once.
final class FakeHttp implements ExtensionHttp {
  final _routes = <String, FakeRoute>{};

  /// Every request sent, in order.
  final sent = <SentRequest>[];

  /// The requests sent to [host].
  List<SentRequest> to(String host) => [
    for (final request in sent)
      if (request.request.url.host == host) request,
  ];

  static String _keyOf(Uri url) => '${url.scheme}://${url.host}${url.path}';

  /// Routes [url] to [route].
  void route(String url, FakeRoute route) =>
      _routes[_keyOf(Uri.parse(url))] = route;

  /// Answers [url] with [status], [headers] and [body], at once or after
  /// [delay].
  void answer(
    String url, {
    int status = 200,
    Map<String, List<String>> headers = const {},
    String body = '',
    Duration delay = Duration.zero,
  }) => route(url, (request, scope) async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return respond(request, status: status, headers: headers, body: body);
  });

  /// Answers [url] with [value] as JSON.
  void json(String url, Object? value) => answer(
    url,
    headers: const {
      'content-type': ['application/json'],
    },
    body: jsonEncode(value),
  );

  /// Holds [url]'s requests until their scope is cancelled, then fails them
  /// as the port fails a cancelled request.
  void hold(String url) => route(url, (request, scope) async {
    await scope.whenCancelled;
    throw const ExtensionHttpException('the request was cancelled');
  });

  /// Answers [url] after a bot check the client works through for [wait]:
  /// the request's `onCheckWait` is told the wait starts, then that it ends,
  /// and the page is answered. With [wait] null the check never ends: the
  /// request is held until its scope is cancelled.
  void checkWait(String url, {Duration? wait, String body = ''}) =>
      route(url, (request, scope) async {
        request.onCheckWait?.call(waiting: true);
        if (wait == null) {
          await scope.whenCancelled;
          throw const ExtensionHttpException('the request was cancelled');
        }
        await Future.any([Future<void>.delayed(wait), scope.whenCancelled]);
        request.onCheckWait?.call(waiting: false);
        if (scope.isCancelled) {
          throw const ExtensionHttpException('the request was cancelled');
        }
        return respond(request, body: body);
      });

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) {
    sent.add((request: request, scope: scope));
    final route = _routes[_keyOf(request.url)];
    if (route == null) {
      return Future.error(const ExtensionHttpException('no route in the rig'));
    }
    return route(request, scope);
  }
}

/// [request]'s answer: [status], [headers] and [body].
ExtensionHttpResponse respond(
  ExtensionHttpRequest request, {
  int status = 200,
  Map<String, List<String>> headers = const {},
  String body = '',
}) {
  final bytes = Uint8List.fromList(utf8.encode(body));
  return ExtensionHttpResponse(
    statusCode: status,
    headers: headers,
    finalUrl: request.url,
    body: TransferableTypedData.fromList([bytes]),
    head: bytes.length > kExtensionHttpHeadBytes
        ? bytes.sublist(0, kExtensionHttpHeadBytes)
        : bytes,
  );
}

/// One ask of the clearance: the address, and what it was filed under.
typedef ClearanceAsk = ({Uri url, bool personWaiting, String? checkSource});

/// The app's clearance, as the bridge slot sees it: no page is a check, and
/// no site clears. It keeps every ask.
final class FakeClearance implements ClearanceAccess {
  final solves = <ClearanceAsk>[];
  final pageChecks = <ClearanceAsk>[];

  @override
  Map<String, String> withClearance(Uri url, Map<String, String> headers) =>
      headers;

  @override
  Future<bool> clearPageCheck(
    Uri url,
    int statusCode,
    String body, {
    Map<String, List<String>> headers = const {},
    bool personWaiting = false,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async {
    pageChecks.add((
      url: url,
      personWaiting: personWaiting,
      checkSource: checkSource,
    ));
    return false;
  }

  @override
  Future<String?> solveCaptcha(
    String siteKey,
    Uri page, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => null;

  @override
  Future<SiteClearance?> solveSite(
    Uri url, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async {
    solves.add((
      url: url,
      personWaiting: personWaiting,
      checkSource: checkSource,
    ));
    return null;
  }
}

/// The scheduler the pool and the runtime run on, keeping every call it is
/// given.
final class RecordingScheduler implements ExtensionScheduler {
  RecordingScheduler(this._inner);

  final LaneScheduler _inner;
  final calls = <ExtensionCall<Object?>>[];

  @override
  Future<T> run<T>(ExtensionCall<T> call) {
    calls.add(call);
    return _inner.run(call);
  }

  @override
  Stream<CallResult<T>> runAll<T>(Iterable<ExtensionCall<T>> calls) {
    final all = calls.toList();
    this.calls.addAll(all);
    return _inner.runAll(all);
  }

  @override
  void resize(LaneLimits limits) => _inner.resize(limits);

  @override
  SchedulerStats get stats => _inner.stats;

  @override
  void pause() => _inner.pause();

  @override
  void resume() => _inner.resume();

  Future<void> close() => _inner.close();
}
