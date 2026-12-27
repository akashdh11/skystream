// What the SkyStream tests share: a pool on real worker isolates (the host
// QuickJS library, which tool/check.sh points LIBQUICKJSC_TEST_PATH at), a
// scheduler that keeps every call it is given, a bridge over an in-memory
// store, fakes for the app's ports, and a SkyStream runtime over them. Each
// worker passes the type of every request the pool sends it to the rig
// ([SkyRig.requests]), so a test can count the loads that reach a worker.
//
// Synthetic plugins are Dart strings on `.test` and `.invalid` hosts. Each is
// registered under a package name of its own.

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/js/worker/js_slot.dart'
    show debugExtraChannels;

/// Helpers every synthetic plugin gets ahead of its own text: an item with a
/// title, and v2's success envelope.
const skyPrelude = r'''
function item(title) {
  return { title: title, url: 'https://site.test/' + title, posterUrl: '' };
}
function ok(data) { return { success: true, data: data }; }
''';

/// A rig, closed after the test. [dataOf] and [failuresOf] stand in for the
/// stores, as subclasses that fail, count or wait. With [wedgeWait], a worker is given up that
/// long past a deadline it missed, and as long again to make sure.
SkyRig skyRig({
  int jsConcurrency = 1,
  ExtensionDataStore Function(AppDatabase db)? dataOf,
  ExtensionFailureStore Function(AppDatabase db)? failuresOf,
  Duration formLimit = const Duration(seconds: 20),
  Duration? wedgeWait,
}) {
  final rig = SkyRig(
    jsConcurrency: jsConcurrency,
    dataOf: dataOf,
    failuresOf: failuresOf,
    formLimit: formLimit,
    wedgeWait: wedgeWait,
  );
  addTearDown(rig.close);
  return rig;
}

final class SkyRig {
  SkyRig({
    int jsConcurrency = 1,
    ExtensionDataStore Function(AppDatabase db)? dataOf,
    ExtensionFailureStore Function(AppDatabase db)? failuresOf,
    Duration formLimit = const Duration(seconds: 20),
    Duration? wedgeWait,
  }) : scheduler = RecordingScheduler(
         LaneScheduler(
           limits: const LaneLimits(js: 4, cloudstream: 1, http: 4),
         ),
       ) {
    _requests.listen((name) => requests.add(name! as String));
    data = (dataOf ?? ExtensionDataStore.new)(_db);
    failures = (failuresOf ?? ExtensionFailureStore.new)(_db);
    bridge = MainBridge(
      http: http,
      clearance: clearance,
      data: data,
      log: (line, {bool warning = false}) => logs.add(line),
    );
    pool = JsPool(
      scheduler: scheduler,
      limits: RuntimeLimits(
        jsConcurrency: jsConcurrency,
        cs3Concurrency: 1,
        jsHeapStartMb: 64,
        jsHeapSafeMaxMb: 256,
        botCheckPages: 1,
        imageMemoryCacheMb: 32,
      ),
      bridge: bridge,
      failures: failures,
      reportError: (worker, error, stack) => reports.add(worker),
      log: (line, {bool warning = false}) => logs.add(line),
      debugLog: consoles.add,
      spawnWorker: _spawn,
      wedgeGrace: wedgeWait ?? const Duration(seconds: 10),
      wedgeConfirmation: wedgeWait ?? const Duration(seconds: 2),
    );
    runtime = SkyStreamRuntime(
      pool: pool,
      data: data,
      addresses: addresses,
      clearance: clearance,
      log: (line, {bool warning = false}) => logs.add(line),
      failures: failures,
      formLimit: formLimit,
    );
  }

  final _db = AppDatabase.memory();
  late final ExtensionDataStore data;
  late final ExtensionFailureStore failures;
  final http = RecordingHttp();
  final clearance = FakeClearance();
  final addresses = FakeStreamAddresses();
  final RecordingScheduler scheduler;
  late final MainBridge bridge;
  late final JsPool pool;
  late final SkyStreamRuntime runtime;
  final logs = <String>[];

  /// The plugins' console lines, as the pool hands them to the debug log.
  final consoles = <String>[];
  final reports = <String>[];
  var _lastPackage = 0;

  /// The type of every request the pool sent its workers, in order.
  final requests = <String>[];
  final _requests = ReceivePort();

  /// How many loads reached a worker.
  int get loadsSent => requests.where((name) => name == 'EvalSource').length;

  /// While set, a worker's spawn waits for it: a slot's open is then held
  /// after it has been placed.
  Completer<void>? spawnGate;

  /// The pool's own spawn, behind [spawnGate], of a worker that passes the
  /// rig each request's type ([_recordingWorkerMain]).
  Future<Isolate> _spawn(
    SendPort events, {
    required SendPort onExit,
    required SendPort onError,
    required String debugName,
  }) async {
    await spawnGate?.future;
    return Isolate.spawn(
      _recordingWorkerMain,
      (events, _requests.sendPort),
      onExit: onExit,
      onError: onError,
      errorsAreFatal: true,
      debugName: debugName,
    );
  }

  /// A package name no other plugin of this rig has.
  String freshPackage() => 'com.test.p${++_lastPackage}';

  /// A source for [script], after [skyPrelude], under [packageName] (a fresh
  /// one when null), with a manifest on `https://site.test` plus [manifest].
  SkyStreamPluginSource source(
    String script, {
    String? packageName,
    int version = 1,
    Map<String, Object?> manifest = const {},
    String? customBaseUrl,
  }) {
    final name = packageName ?? freshPackage();
    return SkyStreamPluginSource(
      packageName: name,
      version: version,
      manifest: {
        'packageName': name,
        'name': 'Test plugin',
        'version': version,
        'baseUrl': 'https://site.test',
        ...manifest,
      },
      script: '$skyPrelude\n$script',
      customBaseUrl: customBaseUrl,
    );
  }

  /// Registers [script] as a one-provider plugin and gives its provider.
  Future<SkyStreamProvider> provider(
    String script, {
    String? packageName,
    Map<String, Object?> manifest = const {},
    String? customBaseUrl,
  }) async {
    final source = this.source(
      script,
      packageName: packageName,
      manifest: manifest,
      customBaseUrl: customBaseUrl,
    );
    await runtime.register(source);
    return runtime.provider(
      SkyStreamRuntime.baseNamespaceOf(source.packageName),
    )!;
  }

  /// The calls the pool gave the scheduler for [export]'s namespace, in order.
  List<ExtensionCall<Object?>> callsFor(ExtensionId owner) => [
    for (final call in scheduler.calls)
      if (call.extension == owner) call,
  ];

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
    await _db.close();
    _requests.close();
  }
}

/// [jsWorkerMain] behind a port that passes [ports]' second port the type of
/// each request the pool sends, before the worker reads it. Its channel
/// `test_spin` spins in Dart for the milliseconds it is given, which no deadline
/// can stop: a hang the pool gives the worker up for (Ruling 2D-29).
void _recordingWorkerMain((SendPort, SendPort) ports) {
  debugExtraChannels = {
    'test_spin': (args) {
      final ms = (args! as Map<Object?, Object?>)['ms']! as int;
      final watch = Stopwatch()..start();
      while (watch.elapsedMilliseconds < ms) {}
      return 'spun';
    },
  };
  final (events, sent) = ports;
  final fromWorker = ReceivePort();
  final fromPool = ReceivePort();
  SendPort? worker;
  fromWorker.listen((message) {
    if (message is WorkerReady) {
      worker = message.port;
      events.send(
        WorkerReady(
          fromPool.sendPort,
          entrySlotAddress: message.entrySlotAddress,
          entryDeadlineAddress: message.entryDeadlineAddress,
          entryBaseNs: message.entryBaseNs,
        ),
      );
      return;
    }
    events.send(message);
  });
  fromPool.listen((message) {
    sent.send('${message.runtimeType}');
    worker?.send(message);
    if (message is Shutdown) {
      fromPool.close();
      fromWorker.close();
    }
  });
  jsWorkerMain(fromWorker.sendPort);
}

/// [ExtensionId] of the SkyStream package [packageName].
ExtensionId skyId(String packageName) =>
    ExtensionId(ExtensionSystem.skystream, packageName);

/// What [call] failed with. A call that answers fails the test.
Future<ExtensionFailure> failureOf(Future<Object?> call) async {
  try {
    await call;
  } on ExtensionFailure catch (failure) {
    return failure;
  }
  fail('it answered');
}

/// An [ExtensionFailed] whose message is [message].
Matcher failedWith(Object? message) => isA<ExtensionFailed>().having(
  (failure) => failure.message,
  'message',
  message,
);

/// The scheduler the pool runs on, keeping every call it is given.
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

/// Plugin HTTP that answers every request 200 with [body] as JSON, and keeps
/// each request. While [hold] is set, a request is kept at once and answered
/// only once it completes.
final class RecordingHttp implements ExtensionHttp {
  final requests = <ExtensionHttpRequest>[];
  String body = '{"ok":true}';
  Completer<void>? hold;

  /// What a request fails with, when set.
  Object Function(ExtensionHttpRequest request)? failWith;

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    requests.add(request);
    await hold?.future;
    if (failWith case final fail?) throw fail(request);
    final bytes = Uint8List.fromList(utf8.encode(body));
    return ExtensionHttpResponse(
      statusCode: 200,
      headers: const {
        'content-type': ['application/json'],
      },
      finalUrl: request.url,
      body: TransferableTypedData.fromList([bytes]),
      head: bytes.length > kExtensionHttpHeadBytes
          ? bytes.sublist(0, kExtensionHttpHeadBytes)
          : bytes,
    );
  }
}

/// The clearance of a few sites, merged as v2's `Clearance.withClearance`
/// merges it: its cookies into the Cookie header, the clearance winning, and
/// its agent unless the headers carry one.
final class FakeClearance implements ClearanceAccess {
  /// The cookies each site's clearance holds, by host.
  final cookies = <String, Map<String, String>>{};

  /// The names of those that go over https alone.
  final secure = <String>{};
  static const agent = 'ClearedAgent/1.0';

  /// Whether a person waited, for each captcha asked.
  final captchas = <bool>[];

  /// What [solveSite] answers: null unless a test sets it.
  SiteClearance? siteClearance;

  @override
  Map<String, String> withClearance(Uri url, Map<String, String> headers) {
    final held = {
      for (final MapEntry(:key, :value) in (cookies[url.host] ?? {}).entries)
        if (url.isScheme('https') || !secure.contains(key)) key: value,
    };
    if (held.isEmpty) return headers;
    final merged = Map<String, String>.of(headers);
    final cookieKey = merged.keys
        .where((k) => k.toLowerCase() == 'cookie')
        .firstOrNull;
    final all = <String, String>{};
    if (cookieKey != null) {
      for (final pair in merged.remove(cookieKey)!.split(';')) {
        final at = pair.indexOf('=');
        if (at > 0) {
          all[pair.substring(0, at).trim()] = pair.substring(at + 1).trim();
        }
      }
    }
    all.addAll(held);
    merged['Cookie'] = [for (final e in all.entries) '${e.key}=${e.value}']
        .join('; ');
    if (!merged.keys.any((k) => k.toLowerCase() == 'user-agent')) {
      merged['User-Agent'] = agent;
    }
    return merged;
  }

  @override
  Future<bool> clearPageCheck(
    Uri url,
    int statusCode,
    String body, {
    Map<String, List<String>> headers = const {},
    bool personWaiting = false,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => false;

  @override
  Future<String?> solveCaptcha(
    String siteKey,
    Uri page, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async {
    captchas.add(personWaiting);
    return 'captcha-token';
  }

  @override
  Future<SiteClearance?> solveSite(
    Uri url, {
    required bool personWaiting,
    bool Function()? stillWaiting,
    String? checkSource,
  }) async => siteClearance;
}

/// One address the fake proxy minted, and what it was asked for.
typedef Proxied = ({
  String url,
  Map<String, String> headers,
  ProxyRules? rules,
  List<String> clearanceCookies,
});

/// Local stream addresses that mint `http://127.0.0.1:9/...` and keep what
/// each was asked for. With [delay] each takes that long, and [peak] counts
/// how many ran at once.
final class FakeStreamAddresses implements StreamAddresses {
  final proxied = <Proxied>[];
  final playlists = <String>[];
  Duration delay = Duration.zero;
  int _active = 0;
  int peak = 0;

  Future<void> _work() async {
    _active++;
    if (_active > peak) peak = _active;
    try {
      if (delay > Duration.zero) await Future<void>.delayed(delay);
    } finally {
      _active--;
    }
  }

  @override
  Future<String> proxy(
    String url, {
    Map<String, String> headers = const {},
    ProxyRules? rules,
    List<String> clearanceCookies = const [],
  }) async {
    proxied.add((
      url: url,
      headers: headers,
      rules: rules,
      clearanceCookies: clearanceCookies,
    ));
    final n = proxied.length;
    await _work();
    return 'http://127.0.0.1:9/proxy/$n';
  }

  @override
  Future<String> servePlaylist(String m3u8) async {
    playlists.add(m3u8);
    final n = playlists.length;
    await _work();
    return 'http://127.0.0.1:9/$n.m3u8';
  }
}
