// The pool's slot kinds (Rulings 2D-16 and 2E-2): a kind names the scripts a
// slot evaluates, its worker channels, its main-side bridge slot, its snapshot
// and its install script. `skyStream` keeps exactly what it had; `nuvio` gets
// its own. Each test runs real worker isolates on the host QuickJS library,
// which tool/check.sh points LIBQUICKJSC_TEST_PATH at. Every script is a
// synthetic one, in a Dart string.
@Timeout(Duration(seconds: 120))
library;

import 'dart:convert';
import 'dart:isolate';

import 'package:clock/clock.dart';
import 'package:flutter_js_ng/flutter_js.dart' show JavascriptRuntime;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/js/bridge/forwarded_channels.dart'
    show ForwardedChannel, kNuvioForwardedChannels, kNuvioInstallerPrefix;
import 'package:sky_extensions/src/js/worker/js_slot.dart'
    show debugExtraChannels, debugNuvioHost;
import 'package:sky_extensions/src/nuvio/nuvio_bridge_slot.dart'
    show NuvioBridgeSlot;
import 'package:sky_extensions/src/nuvio/worker/nuvio_channels.dart'
    show kNuvioDomChannels;

void main() {
  test("a nuvio slot evaluates the nuvio scripts and registers the nuvio "
      "channels, not SkyStream's", () async {
    final rig = _rig();
    final slot = await rig.open(
      _scraper('a'),
      preferences: const {'scraperId': 'a', 'tmdbKey': 'k1'},
    );
    await rig.pool.evalIn(slot, 'k', _probe);
    // The kind's scripts: the plumbing core, and none of SkyStream's.
    expect(await rig.call(slot, 'globals'), {
      'executeCallback': 'function',
      '_resolveDartAsync': 'function',
      '__nuvio_tick': 'function',
      '_dartAsyncCall': 'undefined',
      'http_get': 'undefined',
      'MultimediaItem': 'undefined',
      'timeout_registry': 'undefined',
    });
    // Its channels: the callback, its own, and the two it forwards, beside
    // the test's two.
    expect(
      await rig.call(slot, 'channels'),
      unorderedEquals(<String>[
        'js_dispatch_callback',
        'nuvio_identity',
        'nuvio_crypto',
        ...kNuvioDomChannels,
        'nuvio_log',
        ...kNuvioForwardedChannels,
        _testChannel,
        _consoleChannel,
      ]),
    );
    // nuvio_identity answers the run's values from the slot's snapshot, at
    // once (2E-4's shape).
    expect(await rig.call(slot, 'identity'), {
      'scraperId': 'a',
      'scraperName': '',
      'settings': <String, Object?>{},
      'tmdbKey': 'k1',
    });
    // SkyStream's channels are not there: a call on one goes nowhere, and
    // nothing reaches the bridge.
    expect(await rig.call(slot, 'skyStreamChannels'), [null, null, null]);
    expect(rig.bridge.handled, isEmpty);
    expect(rig.reports, isEmpty);
  });

  test('a skyStream slot is unchanged: SkyStream\'s local and forwarded '
      'channels, and no nuvio channel', () async {
    final rig = _rig();
    final slot = await rig.open(
      const ExtensionId(ExtensionSystem.skystream, 'com.a'),
      kind: JsSlotKind.skyStream,
    );
    await rig.pool.evalIn(slot, 'k', _probe);
    final channels = await rig.call(slot, 'channels') as List<Object?>;
    expect(
      channels,
      containsAll(<String>[
        'js_dispatch_callback',
        'js_set_timeout',
        'console_log',
        'dom_parse',
        'crypto_md5',
        ...ForwardedChannel.all,
      ]),
    );
    expect(channels, isNot(contains('nuvio_identity')));
    for (final channel in kNuvioForwardedChannels) {
      expect(channels, isNot(contains(channel)));
    }
    expect(await rig.call(slot, 'globals'), {
      'executeCallback': 'function',
      '_resolveDartAsync': 'function',
      '__nuvio_tick': 'undefined',
      '_dartAsyncCall': 'function',
      'http_get': 'function',
      'MultimediaItem': 'function',
      'timeout_registry': 'object',
    });
    // http_request reaches its bridge slot, SkyStream's; nuvio_identity is
    // answered by nobody.
    expect(await rig.call(slot, 'nuvioIdentity'), isNull);
    final answered = await rig.call(slot, 'skyStreamChannels') as List<Object?>;
    expect(answered[2], isA<String>(), reason: "crypto_md5 is SkyStream's");
    expect(rig.bridge.handled, containsAll(<String>['http_request']));
    final attached = rig.bridge.attached.single;
    expect(attached.kind, JsSlotKind.skyStream);
    expect(attached.slot, isA<SkyStreamBridgeSlot>());
    expect(rig.reports, isEmpty);
  });

  test('a nuvio slot attaches a nuvio bridge slot, with its preferences: '
      'its forwarded calls go there, and are answered through '
      '__nuvio_settle', () async {
    final rig = _rig();
    const preferences = {'scraperId': 'a', 'personWaiting': 'true'};
    final slot = await rig.open(_scraper('a'), preferences: preferences);
    final attached = rig.bridge.attached.single;
    expect(attached.owner, _scraper('a'));
    expect(attached.kind, JsSlotKind.nuvio);
    expect(attached.preferences, preferences);
    // The bridge slot reads the run's flags from the snapshot, and keeps none
    // of it (2E-5).
    expect(
      attached.slot,
      isA<NuvioBridgeSlot>().having(
        (slot) => slot.owner,
        'owner',
        _scraper('a'),
      ),
    );
    await rig.pool.evalIn(slot, 'k', _probe);
    // 2E-5's answers, which the worker settles through _resolveDartAsync: the
    // fetch fails through the rig's port, and the solve is refused at once,
    // since the snapshot lets the run start no check.
    expect(await rig.call(slot, 'forward', args: ['nuvio_fetch', 'f1']), [
      'f1',
      null,
      'ExtensionHttpException: no HTTP in these tests',
    ]);
    expect(await rig.call(slot, 'forward', args: ['nuvio_cf_solve', 'c2']), [
      'c2',
      null,
      'Cloudflare check not cleared',
    ]);
    expect(rig.bridge.handled, ['nuvio_fetch', 'nuvio_cf_solve']);
  });

  test("a nuvio_fetch answer's body crosses as bytes, and the worker decodes "
      'it into the answer', () async {
    final rig = _rig(answerFetch: true);
    final slot = await rig.open(_scraper('a'));
    await rig.pool.evalIn(slot, 'k', _probe);
    expect(await rig.call(slot, 'forward', args: ['nuvio_fetch', 'f1']), [
      'f1',
      {'status': 200, 'body': 'héllo'},
      null,
    ]);
  });

  test("a reopened nuvio slot's snapshot is the one it opened with, under a "
      'new nuvio bridge slot', () async {
    final rig = _rig();
    const preferences = {'scraperId': 'a', 'settings': '{"x":1}'};
    final slot = await rig.open(_scraper('a'), preferences: preferences);
    await rig.pool.evalIn(slot, 'k', _probe);
    rig.isolates.single.kill();
    await rig.eventually(() => !rig.pool.stats.positions.single.running);
    expect(await rig.call(slot, 'identity'), {
      'scraperId': 'a',
      'scraperName': '',
      'settings': {'x': 1},
      'tmdbKey': '',
    });
    expect(rig.bridge.attached, hasLength(2));
    final again = rig.bridge.attached.last;
    expect(again.kind, JsSlotKind.nuvio);
    expect(again.preferences, preferences);
    expect(again.slot, isA<NuvioBridgeSlot>());
    expect(identical(again.slot, rig.bridge.attached.first.slot), isFalse);
  });

  test("the nuvio install script calls a plain configurable installer once, "
      'and takes it off globalThis; anything else it leaves', () async {
    final rig = _rig();
    final slot = await rig.open(_scraper('a'));
    final key = jsonEncode('${kNuvioInstallerPrefix}k');
    await rig.pool.evalIn(slot, 'k', '''
globalThis[$key] = function () {
  globalThis.installs = (globalThis.installs || 0) + 1;
  globalThis.k = {
    state: function (cb) {
      cb({ installs: globalThis.installs, left: typeof globalThis[$key] });
    },
    others: function (cb) {
      cb({
        accessor: globalThis.accessorRan === true,
        fixed: globalThis.fixedRan === true,
        fixedLeft: typeof globalThis[${jsonEncode('${kNuvioInstallerPrefix}f')}]
      });
    }
  };
};
''');
    expect(await rig.call(slot, 'state'), {'installs': 1, 'left': 'undefined'});
    // An accessor squatting the name, and a function that cannot be
    // deleted, are not called.
    await rig.pool.evalIn(slot, 'g', '''
Object.defineProperty(globalThis, ${jsonEncode('${kNuvioInstallerPrefix}g')}, {
  configurable: true,
  get: function () {
    return function () { globalThis.accessorRan = true; };
  }
});
''');
    await rig.pool.evalIn(slot, 'f', '''
Object.defineProperty(globalThis, ${jsonEncode('${kNuvioInstallerPrefix}f')}, {
  configurable: false,
  value: function () { globalThis.fixedRan = true; }
});
''');
    // No installer at all: the load still succeeds.
    await rig.pool.evalIn(slot, 'none', 'globalThis.plain = true;');
    expect(await rig.call(slot, 'others'), {
      'accessor': false,
      'fixed': false,
      'fixedLeft': 'function',
    });
    expect(rig.reports, isEmpty);
  });

  test("a nuvio slot's channel host writes to the slot's console: each line "
      "reaches the pool's debug log under the console's limits, cut and "
      'redacted, and a warning says WARN', () async {
    final rig = _rig();
    final slot = await rig.open(_scraper('a'));
    await rig.pool.evalIn(slot, 'k', _probe);
    expect(
      await rig.call(
        slot,
        'say',
        args: [
          [
            ['a line', false],
            ['a check', true],
            ['see https://a.invalid/path?api_key=hunter2', false],
            ['x' * 5000, false],
          ],
        ],
      ),
      'said',
    );
    final lines = rig.debugLogs;
    expect(lines, hasLength(4));
    expect(lines, everyElement(startsWith('js-worker-0: ')));
    expect(lines[0], endsWith(': a line'));
    expect(lines[1], endsWith(': WARN: a check'));
    expect(lines[2], isNot(contains('hunter2')));
    expect(lines[3], endsWith('... [Truncated]'));
    expect(lines[3].length, lessThan(1200));
  });
}

// -- Scripts ------------------------------------------------------------------

/// The name of the test channel that lists a slot's channels.
const _testChannel = 'test_channels';

/// The name of the test channel a `nuvio` slot's host answers by writing a
/// line to the slot's console.
const _consoleChannel = 'test_console';

/// A probe under namespace `k`: what the slot's realm holds, the channels
/// registered for it, and calls on them.
const _probe = r'''
globalThis.k = {
  globals: function (cb) {
    var names = ['executeCallback', '_resolveDartAsync', '__nuvio_tick',
      '_dartAsyncCall', 'http_get', 'MultimediaItem', 'timeout_registry'];
    var out = {};
    for (var i = 0; i < names.length; i++) {
      out[names[i]] = typeof globalThis[names[i]];
    }
    cb(out);
  },
  channels: function (cb) {
    cb(JSON.parse(sendMessage('test_channels', '{}')));
  },
  identity: function (cb) {
    cb(JSON.parse(sendMessage('nuvio_identity', '{}')));
  },
  nuvioIdentity: function (cb) {
    var answer = sendMessage('nuvio_identity', '{}');
    cb(answer === undefined ? null : answer);
  },
  skyStreamChannels: function (cb) {
    var answers = [
      sendMessage('http_request',
          JSON.stringify({ id: 'h1', url: 'https://a.invalid/' })),
      sendMessage('get_storage', JSON.stringify({ id: 's1', key: 'k' })),
      sendMessage('crypto_md5', JSON.stringify('x'))
    ];
    cb(answers.map(function (a) { return a === undefined ? null : a; }));
  },
  say: function (lines, cb) {
    for (var i = 0; i < lines.length; i++) {
      sendMessage('test_console',
          JSON.stringify({ line: lines[i][0], warning: lines[i][1] }));
    }
    cb('said');
  },
  forward: function (channel, id) {
    return new Promise(function (resolve) {
      globalThis.__nuvio_settle = function (id, value, error) {
        resolve([id, value, error]);
      };
      sendMessage(channel, JSON.stringify({ id: id, url: 'https://a.invalid/' }));
    });
  }
};
''';

// -- A pool on real workers ---------------------------------------------------

ExtensionId _scraper(String name) => ExtensionId(
  ExtensionSystem.nuvio,
  'https://repo.invalid/manifest.json/$name',
);

_Rig _rig({bool answerFetch = false}) {
  final rig = _Rig(answerFetch: answerFetch);
  addTearDown(rig.close);
  return rig;
}

final class _Rig {
  _Rig({required bool answerFetch})
    : scheduler = LaneScheduler(
        limits: const LaneLimits(js: 4, cloudstream: 1, http: 4),
      ) {
    bridge = _RecordingBridge(
      http: _NoHttp(),
      clearance: _NoClearance(),
      data: ExtensionDataStore(_db),
      answerFetch: answerFetch,
    );
    pool = JsPool(
      scheduler: scheduler,
      limits: const RuntimeLimits(
        jsConcurrency: 1,
        cs3Concurrency: 1,
        jsHeapStartMb: 64,
        jsHeapSafeMaxMb: 256,
        botCheckPages: 1,
        imageMemoryCacheMb: 32,
      ),
      bridge: bridge,
      failures: ExtensionFailureStore(_db),
      reportError: (worker, error, stack) => reports.add(worker),
      debugLog: debugLogs.add,
      clock: const Clock(),
      spawnWorker: _spawn,
    );
  }

  final _db = AppDatabase.memory();
  final LaneScheduler scheduler;
  late final _RecordingBridge bridge;
  late final JsPool pool;
  final reports = <String>[];

  /// The plugins' console lines, as the pool's debug log took them.
  final debugLogs = <String>[];
  final isolates = <Isolate>[];

  Future<Isolate> _spawn(
    SendPort events, {
    required SendPort onExit,
    required SendPort onError,
    required String debugName,
  }) async {
    final isolate = await Isolate.spawn(
      _testWorkerMain,
      events,
      onExit: onExit,
      onError: onError,
      errorsAreFatal: true,
      debugName: debugName,
    );
    isolates.add(isolate);
    return isolate;
  }

  Future<JsSlotRef> open(
    ExtensionId owner, {
    JsSlotKind kind = JsSlotKind.nuvio,
    Map<String, String> preferences = const {},
  }) => pool.openSlot(owner, kind, preferences: preferences);

  Future<Object?> call(
    JsSlotRef slot,
    String export, {
    List<Object?> args = const [],
  }) => pool.invoke(
    slot,
    'k',
    export,
    args,
    priority: CallPriority.onScreen,
    scope: CallScope(),
  );

  Future<void> eventually(
    bool Function() done, {
    Duration within = const Duration(seconds: 10),
  }) async {
    final watch = Stopwatch()..start();
    while (!done()) {
      if (watch.elapsed > within) fail('it never happened');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<void> close() async {
    await pool.close();
    await scheduler.close();
    await _db.close();
  }
}

/// One `attach` the pool made: what it asked for, and the bridge slot the
/// real bridge gave it.
typedef _Attached = ({
  ExtensionId owner,
  JsSlotKind kind,
  Map<String, String> preferences,
  BridgeSlot slot,
});

/// The real bridge, recording each `attach` and the channel of each call its
/// slots are handed. With [answerFetch], a nuvio slot's `nuvio_fetch` is
/// answered 200 with a body in bytes, as 2E-5's will be.
final class _RecordingBridge extends MainBridge {
  _RecordingBridge({
    required super.http,
    required super.clearance,
    required super.data,
    required this.answerFetch,
  });

  final bool answerFetch;
  final attached = <_Attached>[];

  /// The channel of every call the slots were handed, in order.
  final handled = <String>[];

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
    attached.add((
      owner: owner,
      kind: kind,
      preferences: preferences,
      slot: slot,
    ));
    return _Recorded(slot, this, answerFetch ? reply : null);
  }
}

/// [_slot], with each call it is handed recorded first.
final class _Recorded implements BridgeSlot {
  _Recorded(this._slot, this._bridge, this._answerFetch);

  final BridgeSlot _slot;
  final _RecordingBridge _bridge;
  final void Function(BridgeReply reply)? _answerFetch;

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
  Future<void> handle(BridgeCall call) {
    _bridge.handled.add(call.channel);
    final answer = _answerFetch;
    if (answer != null && call.channel == 'nuvio_fetch') {
      answer(
        BridgeReply(
          call.bridgeId,
          value: const {'status': 200, 'body': ''},
          bytes: TransferableTypedData.fromList([utf8.encode('héllo')]),
        ),
      );
      return Future.value();
    }
    return _slot.handle(call);
  }

  @override
  void close() => _slot.close();
}

/// [jsWorkerMain], with a channel that lists the channels registered for the
/// slot that calls it, and, in a `nuvio` slot, one that its channel host
/// answers by writing to the slot's console. Each test's worker holds one
/// slot at a time.
void _testWorkerMain(SendPort events) {
  debugNuvioHost = (host) => host.sync(_consoleChannel, (payload) {
    final args = payload! as Map<Object?, Object?>;
    host.console(args['line']! as String, warning: args['warning'] == true);
    return null;
  });
  debugExtraChannels = {
    _testChannel: (_) => jsonEncode([
      for (final channels
          in JavascriptRuntime.channelFunctionsRegistered.values)
        if (channels.containsKey(_testChannel)) ...channels.keys,
    ]),
  };
  jsWorkerMain(events);
}

final class _NoHttp implements ExtensionHttp {
  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) => throw const ExtensionHttpException('no HTTP in these tests');
}

final class _NoClearance implements ClearanceAccess {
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
  }) async => false;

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
  }) async => null;
}
