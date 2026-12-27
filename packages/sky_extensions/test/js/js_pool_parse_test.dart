// The result parser (plan 2D-12, Ruling 2D-42): a call can carry a top-level
// function that the worker applies to its value before it answers, so a large
// result is parsed in the worker and only what the parser makes crosses back
// (Ruling 2D-13, Review Focus 5). Each test runs real worker isolates on the
// host QuickJS library, which tool/check.sh points LIBQUICKJSC_TEST_PATH at.
//
// The keyed parse (plan 3E, Ruling 3E-17): a parser that takes a key beside
// the value, the key riding the call as data, so that the worker can read one
// section of a home and nothing else crosses back. It runs where a parser
// runs, fails as one fails, and goes with every attempt as one goes.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/js/worker/js_slot.dart'
    show debugExtraChannels;

void main() {
  group('in the worker (protocol level)', () {
    late _Worker worker;

    setUp(() async {
      worker = await _Worker.spawn();
      await worker.load(1);
    });
    tearDown(() async {
      await worker.shutDown();
      expect(worker.crashes, isEmpty, reason: 'the worker reported errors');
    });

    test('the parser runs in the worker on the answer of each path: cb, a '
        'returned promise, and a timer', () async {
      for (final (export, raw) in [
        ('sync', 's'),
        ('promised', 'p'),
        ('timed', 't'),
      ]) {
        final done = await worker.call(1, export, parse: _tagged);
        expect(done.error, isNull, reason: export);
        expect(done.value, 'js-worker-test:$raw', reason: export);
      }
    });

    test('the void sentinel reaches the parser as null', () async {
      final done = await worker.call(1, 'nothing', parse: _describe);
      expect(done.error, isNull);
      expect(done.value, 'null');
    });

    test('with no parser the value is answered as JSON decodes it', () async {
      final done = await worker.call(1, 'object');
      expect(done.value, {
        'a': [1, 2],
        'b': 'c',
      });
    });

    test('a parser that throws answers a script error that names the export '
        "and the error's type, with no usage, and none of the value", () async {
      final done = await worker.call(1, 'secretive', parse: _throwing);
      final error = done.error!;
      expect(error.kind, JsErrorKind.script);
      expect(error.message, contains('secretive'));
      expect(error.message, contains('StateError'));
      expect(error.message, isNot(contains('hunter2')));
      expect(
        error.usedBytes,
        isNull,
        reason:
            "the failure is the result's, not the runtime's, so it never "
            'counts as one for memory (Ruling 2D-7)',
      );
    });

    test('a parser whose value no port can carry answers a script error that '
        'names the export, and the worker serves on', () async {
      final done = await worker.call(1, 'sync', parse: _unsendable);
      final error = done.error!;
      expect(error.kind, JsErrorKind.script);
      expect(error.message, contains('sync'));
      expect(error.message, contains('could not be sent'));
      expect(error.usedBytes, isNull);
      final after = await worker.call(1, 'sync', parse: _tagged);
      expect(after.value, 'js-worker-test:s', reason: 'the worker serves on');
    });

    test('a call answered twice is parsed once, from its first answer; an '
        'error after the answer keeps the answer', () async {
      final twice = await worker.call(1, 'twice', parse: _tagged);
      expect(twice.value, 'js-worker-test:first');
      final kept = await worker.call(1, 'answerThenThrow', parse: _tagged);
      expect(kept.error, isNull);
      expect(kept.value, 'js-worker-test:kept');
      // Long enough for a second answer to show.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      for (final id in [twice.callId, kept.callId]) {
        expect(
          worker.received.whereType<CallDone>().where((d) => d.callId == id),
          hasLength(1),
        );
      }
    });

    test('an entry that fails after its call answered, at its deadline, keeps '
        'the answer, parsed', () async {
      final done = await worker.call(
        1,
        'answerThenSpin',
        parse: _tagged,
        deadline: const Duration(milliseconds: 500),
      );
      expect(done.error, isNull);
      expect(done.value, 'js-worker-test:kept');
      final after = await worker.call(1, 'sync', parse: _tagged);
      expect(after.value, 'js-worker-test:s', reason: 'the slot serves on');
    });

    test('a cancelled call is neither parsed nor answered', () async {
      final id = worker.send(
        _invoke(worker.nextId(), 1, 'later', '["x"]', parse: _throwing),
      );
      worker.send(CancelCall(id));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(
        worker.received.whereType<CallDone>().where((d) => d.callId == id),
        isEmpty,
      );
      final after = await worker.call(1, 'sync', parse: _tagged);
      expect(after.value, 'js-worker-test:s', reason: 'the slot serves on');
    });

    test('a slot that closes answers its open call killed, with a parser as '
        'without', () async {
      final id = worker.send(
        _invoke(worker.nextId(), 1, 'later', '["x"]', parse: _tagged),
      );
      worker.send(const CloseSlot(1));
      final done = await worker.next<CallDone>((d) => d.callId == id);
      expect(done.error?.kind, JsErrorKind.killed);
    });
  });

  group('through the pool', () {
    test('a parser given to invoke runs in the worker: a 3 MB result is parsed '
        'there, and only what it makes crosses back', () async {
      final rig = _rig();
      final slot = await rig.load('com.a');
      final parsed = await rig.call(
        slot,
        'big',
        args: [3],
        parse: _summary,
      ) as ({String isolate, int items, int chars});
      expect(parsed.isolate, startsWith('js-worker-'));
      expect(Isolate.current.debugName, isNot(startsWith('js-worker-')));
      expect(parsed.items, 3 * 1024);
      expect(parsed.chars, greaterThanOrEqualTo(3 * 1024 * 1024));
    });

    test('a parse failure is ExtensionFailed, naming the export and the '
        "error's type and none of the value", () async {
      final rig = _rig();
      final slot = await rig.load('com.a');
      final failure = await _failureOf(
        rig.call(slot, 'secretive', parse: _throwing),
      );
      expect(failure, isA<ExtensionFailed>());
      expect(failure.message, contains('secretive'));
      expect(failure.message, contains('StateError'));
      expect(failure.message, isNot(contains('hunter2')));
    });

    test('the parser goes with every attempt: a call that ran out of memory is '
        'parsed on its retry', () async {
      final rig = _rig(
        memory: const JsMemoryPolicy(startMb: 16, safeMaxMb: 32),
      );
      final slot = await rig.load('com.a');
      expect(
        await rig.call(slot, 'need', args: [24], parse: _tagged),
        startsWith('js-worker-0:24'),
      );
      expect(slot.debugMemoryMb, 32, reason: 'it ran once more, raised');
    });

    test('a parse that never ends is blamed on its slot: its worker is '
        "abandoned as wedged, and the slot's package is charged", () async {
      final rig = _rig(
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 300),
      );
      final slot = await rig.load('com.w');
      // A parser that spins 2.5 s in Dart, which no deadline can stop.
      await expectLater(
        rig.call(
          slot,
          'sync',
          parse: _spinning,
          timeout: const Duration(milliseconds: 300),
        ),
        throwsA(isA<ExtensionTimedOut>()),
      );
      await rig.eventually(() => rig.reports.isNotEmpty);
      expect(rig.reports.single, 'js-worker-0');
      expect(rig.pool.stats.wedges, {_id('com.w'): 1});
      await rig.eventually(
        () => rig.pool.stats.abandonedIsolates == 0,
        within: const Duration(seconds: 8),
      );
    });
  });

  group('the keyed parse (plan 3E, Ruling 3E-17)', () {
    test("a keyed parse runs in the worker with its key, and its result is the "
        "call's", () async {
      final rig = _rig();
      final slot = await rig.load('com.a');
      // Each way an export answers: cb, a returned promise, and a timer.
      for (final (export, raw) in [
        ('sync', 's'),
        ('promised', 'p'),
        ('timed', 't'),
      ]) {
        expect(
          await rig.call(
            slot,
            export,
            keyedParse: _keyedTagged,
            parseKey: 'Picks of the week',
          ),
          'js-worker-0:Picks of the week:$raw',
          reason: export,
        );
      }
      expect(Isolate.current.debugName, isNot(startsWith('js-worker-')));
      // A large answer is read there, and only what the parse makes crosses.
      final read = await rig.call(
        slot,
        'big',
        args: [3],
        keyedParse: _keyedSummary,
        parseKey: 'some',
      ) as ({String isolate, String key, int items});
      expect(read.isolate, startsWith('js-worker-'));
      expect(read.key, 'some');
      expect(read.items, 3 * 1024);
    });

    test('a keyed parse that throws fails the call, naming the export and the '
        "error's type, never the value", () async {
      final rig = _rig();
      final slot = await rig.load('com.a');
      final failure = await _failureOf(
        rig.call(
          slot,
          'secretive',
          keyedParse: _keyedThrowing,
          parseKey: 'key-7f3a',
        ),
      );
      expect(failure, isA<ExtensionFailed>());
      expect(failure.message, contains('secretive'));
      expect(failure.message, contains('StateError'));
      expect(failure.message, isNot(contains('hunter2')));
      expect(
        failure.message,
        isNot(contains('key-7f3a')),
        reason: 'nor the key',
      );

      // In the worker it is a script error with no usage, as a parse's: the
      // failure is the result's, so it never counts as one for memory.
      final worker = await _Worker.spawn();
      try {
        await worker.load(1);
        final done = await worker.call(
          1,
          'secretive',
          keyedParse: _keyedThrowing,
          parseKey: 'key-7f3a',
        );
        final error = done.error!;
        expect(error.kind, JsErrorKind.script);
        expect(error.message, contains('secretive'));
        expect(error.message, contains('StateError'));
        expect(error.message, isNot(contains('hunter2')));
        expect(error.message, isNot(contains('key-7f3a')));
        expect(error.usedBytes, isNull);
        final after = await worker.call(1, 'sync', parse: _tagged);
        expect(after.value, 'js-worker-test:s', reason: 'the slot serves on');
      } finally {
        await worker.shutDown();
      }
      expect(worker.crashes, isEmpty, reason: 'the worker reported errors');
    });

    test(
      'a call run again for memory carries its keyed parse and key',
      () async {
        final rig = _rig(
          memory: const JsMemoryPolicy(startMb: 16, safeMaxMb: 32),
        );
        final slot = await rig.load('com.a');
        expect(
          await rig.call(
            slot,
            'need',
            args: [24],
            keyedParse: _keyedTagged,
            parseKey: 'K',
          ),
          'js-worker-0:K:24',
        );
        expect(slot.debugMemoryMb, 32, reason: 'it ran once more, raised');
      },
    );

    test('parse and keyedParse together, or a key with no keyed parse, is an '
        'ArgumentError at the call', () async {
      final rig = _rig();
      final slot = await rig.load('com.a');
      for (final (what, parse, keyedParse, parseKey)
          in <(String, JsResultParser?, JsKeyedResultParser?, String?)>[
            ('both parsers, with a key', _tagged, _keyedTagged, 'key-7f3a'),
            ('both parsers, with no key', _tagged, _keyedTagged, null),
            ('a key with no parser', null, null, 'key-7f3a'),
            ('a key with a plain parse', _tagged, null, 'key-7f3a'),
            ('a keyed parse with no key', null, _keyedTagged, null),
          ]) {
        Object? thrown;
        try {
          // Not awaited: the mistake throws as the call is made, before
          // anything is asked.
          rig.pool
              .invoke(
                slot,
                _ns('com.a'),
                'sync',
                const [],
                priority: CallPriority.onScreen,
                scope: CallScope(),
                parse: parse,
                keyedParse: keyedParse,
                parseKey: parseKey,
              )
              .ignore();
        } on ArgumentError catch (error) {
          thrown = error;
        }
        expect(thrown, isA<ArgumentError>(), reason: what);
        expect('$thrown', isNot(contains('key-7f3a')), reason: what);
      }
      expect(rig.pool.stats.openCalls, 0, reason: 'nothing was asked');
      expect(
        await rig.call(slot, 'sync', keyedParse: _keyedTagged, parseKey: 'K'),
        'js-worker-0:K:s',
        reason: 'the slot serves on',
      );
    });
  });
}

// -- Parsers: top-level, so a call carries them to the worker -----------------

/// The isolate the parse ran on, and the value.
Object? _tagged(Object? value) => '${Isolate.current.debugName}:$value';

Object? _describe(Object? value) => value == null ? 'null' : 'not null';

/// Throws with the value in its message, which must never reach the caller.
Object? _throwing(Object? value) => throw StateError('saw $value');

/// A value no port can carry: a receive port, closed, so that it does not keep
/// the worker's isolate alive.
Object? _unsendable(Object? value) => ReceivePort()..close();

/// Where the parse ran, and how much it read.
Object? _summary(Object? value) {
  final items = value! as List<Object?>;
  var chars = 0;
  for (final item in items) {
    chars += ((item! as Map<String, Object?>)['title']! as String).length;
  }
  return (
    isolate: Isolate.current.debugName ?? '',
    items: items.length,
    chars: chars,
  );
}

/// Spins 2.5 s, then answers.
Object? _spinning(Object? value) {
  final watch = Stopwatch()..start();
  while (watch.elapsedMilliseconds < 2500) {}
  return value;
}

// -- Keyed parsers: top-level, the key riding beside them as data -------------

/// The isolate the parse ran on, the key, and the value.
Object? _keyedTagged(Object? value, String key) =>
    '${Isolate.current.debugName}:$key:$value';

/// Throws with the value and the key in its message, neither of which must
/// reach the caller.
Object? _keyedThrowing(Object? value, String key) =>
    throw StateError('saw $value under $key');

/// Where the parse ran, its key, and how many items it read.
Object? _keyedSummary(Object? value, String key) => (
  isolate: Isolate.current.debugName ?? '',
  key: key,
  items: (value! as List<Object?>).length,
);

// -- The plugin ----------------------------------------------------------------

/// A synthetic plugin under [namespace], with an export for each way a call
/// answers.
String _plugin(String namespace) =>
    '''
(function () {
  var MB = 1024 * 1024;
  globalThis[${jsonEncode(namespace)}] = {
    sync: function (cb) { cb('s'); },
    promised: function () { return Promise.resolve('p'); },
    timed: function (cb) { setTimeout(function () { cb('t'); }, 10); },
    nothing: function (cb) { cb(); },
    object: function (cb) { cb({ a: [1, 2], b: 'c' }); },
    secretive: function (cb) { cb({ token: 'hunter2' }); },
    twice: function (cb) { cb('first'); return Promise.resolve('second'); },
    answerThenThrow: function (cb) { cb('kept'); throw new Error('after'); },
    answerThenSpin: function (cb) { cb('kept'); while (true) {} },
    later: function (value, cb) {
      setTimeout(function () { cb('late:' + value); }, 100);
    },
    big: function (mb, cb) {
      var title = new Array(1025).join('x');
      var items = [];
      for (var i = 0; i < mb * 1024; i++) items.push({ title: title });
      cb(items);
    },
    need: function (mb, cb) {
      var chunks = [];
      for (var i = 0; i < mb; i++) chunks.push(new Uint8Array(MB));
      cb(chunks.length);
    }
  };
})();
''';

ExtensionId _id(String packageName) =>
    ExtensionId(ExtensionSystem.skystream, packageName);

String _ns(String packageName) => packageName.replaceAll('.', '_');

/// What [call] failed with. A call that answers fails the test.
Future<ExtensionFailure> _failureOf(Future<Object?> call) async {
  try {
    await call;
  } on ExtensionFailure catch (failure) {
    return failure;
  }
  fail('it answered');
}

InvokeExport _invoke(
  int id,
  int slotId,
  String export,
  String args, {
  JsResultParser? parse,
  JsKeyedResultParser? keyedParse,
  String? parseKey,
  Duration deadline = const Duration(seconds: 10),
}) => InvokeExport(
  id,
  slotId,
  'p',
  export,
  args,
  deadlineNs: jsDeadlineIn(deadline),
  parse: parse,
  keyedParse: keyedParse,
  parseKey: parseKey,
);

// -- A worker driven through the protocol ------------------------------------

class _Worker {
  _Worker._(this._isolate, this._events, this._errors, this._exits);

  static Future<_Worker> spawn() async {
    final events = ReceivePort();
    final errors = ReceivePort();
    final exits = ReceivePort();
    final isolate = await Isolate.spawn(
      jsWorkerMain,
      events.sendPort,
      onError: errors.sendPort,
      onExit: exits.sendPort,
      debugName: 'js-worker-test',
    );
    final worker = _Worker._(isolate, events, errors, exits);
    events.listen(worker._receive);
    errors.listen(worker.crashes.add);
    exits.listen((_) {
      if (!worker._exited.isCompleted) worker._exited.complete();
    });
    final ready = await worker.next<WorkerReady>((_) => true);
    worker._port = ready.port;
    return worker;
  }

  final Isolate _isolate;
  final ReceivePort _events;
  final ReceivePort _errors;
  final ReceivePort _exits;
  final _exited = Completer<void>();
  late final SendPort _port;
  final _waiters = <(bool Function(JsEvent), Completer<JsEvent>)>[];
  var _lastId = 0;

  final received = <Object?>[];
  final crashes = <Object?>[];

  int nextId() => ++_lastId;

  /// Sends [request], and gives its call's id when it is a call.
  int send(JsRequest request) {
    _port.send(request);
    return request is InvokeExport ? request.callId : 0;
  }

  void _receive(Object? message) {
    received.add(message);
    if (message is! JsEvent) return;
    for (final waiter in [..._waiters]) {
      if (waiter.$1(message)) {
        _waiters.remove(waiter);
        waiter.$2.complete(message);
      }
    }
  }

  Future<T> next<T extends JsEvent>(
    bool Function(T event) where, {
    Duration within = const Duration(seconds: 10),
  }) {
    bool matches(JsEvent event) => event is T && where(event);
    for (final message in received) {
      if (message is JsEvent && matches(message)) {
        return Future.value(message as T);
      }
    }
    final waiter = Completer<JsEvent>();
    _waiters.add((matches, waiter));
    return waiter.future
        .timeout(
          within,
          onTimeout: () => throw TimeoutException('no $T within $within'),
        )
        .then((event) => event as T);
  }

  Future<void> load(int slotId) async {
    send(
      OpenSlot(
        slotId,
        JsSlotKind.skyStream,
        memoryMb: 64,
        stackBytes: JsStackPolicy.maxStackBytes(),
        preferences: const {},
      ),
    );
    await next<SlotOpened>((event) => event.slotId == slotId);
    final id = nextId();
    send(
      EvalSource(
        id,
        slotId,
        'p',
        _plugin('p'),
        deadlineNs: jsDeadlineIn(kLoadDeadline),
      ),
    );
    final loaded = await next<EvalDone>((event) => event.requestId == id);
    expect(loaded.error, isNull, reason: 'the plugin did not load');
  }

  Future<CallDone> call(
    int slotId,
    String export, {
    String args = '[]',
    JsResultParser? parse,
    JsKeyedResultParser? keyedParse,
    String? parseKey,
    Duration deadline = const Duration(seconds: 10),
  }) {
    final id = send(
      _invoke(
        nextId(),
        slotId,
        export,
        args,
        parse: parse,
        keyedParse: keyedParse,
        parseKey: parseKey,
        deadline: deadline,
      ),
    );
    return next<CallDone>((event) => event.callId == id);
  }

  Future<void> shutDown() async {
    _port.send(const Shutdown());
    await _exited.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () => _isolate.kill(),
    );
    _events.close();
    _errors.close();
    _exits.close();
  }
}

// -- A pool on real workers ---------------------------------------------------

_Rig _rig({
  JsMemoryPolicy? memory,
  Duration wedgeGrace = const Duration(seconds: 10),
  Duration wedgeConfirmation = const Duration(seconds: 2),
}) {
  final rig = _Rig(
    memory: memory,
    wedgeGrace: wedgeGrace,
    wedgeConfirmation: wedgeConfirmation,
  );
  addTearDown(rig.close);
  return rig;
}

final class _Rig {
  _Rig({
    required JsMemoryPolicy? memory,
    required Duration wedgeGrace,
    required Duration wedgeConfirmation,
  }) : scheduler = LaneScheduler(
         limits: const LaneLimits(js: 4, cloudstream: 1, http: 4),
       ) {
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
      bridge: MainBridge(
        http: _NoHttp(),
        clearance: _NoClearance(),
        data: ExtensionDataStore(_db),
      ),
      failures: ExtensionFailureStore(_db),
      reportError: (worker, error, stack) => reports.add(worker),
      memory: memory,
      clock: const Clock(),
      spawnWorker: _spawn,
      wedgeGrace: wedgeGrace,
      wedgeConfirmation: wedgeConfirmation,
    );
  }

  final _db = AppDatabase.memory();
  final LaneScheduler scheduler;
  late final JsPool pool;
  final reports = <String>[];

  Future<JsSlotRef> load(String packageName) async {
    final slot = await pool.openSlot(
      _id(packageName),
      JsSlotKind.skyStream,
      preferences: const {},
    );
    await pool.evalIn(slot, _ns(packageName), _plugin(_ns(packageName)));
    return slot;
  }

  Future<Object?> call(
    JsSlotRef slot,
    String export, {
    List<Object?> args = const [],
    JsResultParser? parse,
    JsKeyedResultParser? keyedParse,
    String? parseKey,
    Duration? timeout,
  }) => pool.invoke(
    slot,
    _ns(slot.owner.id),
    export,
    args,
    priority: CallPriority.onScreen,
    scope: CallScope(),
    timeout: timeout,
    parse: parse,
    keyedParse: keyedParse,
    parseKey: parseKey,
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

/// The pool's own spawn, with the test channels in each worker.
Future<Isolate> _spawn(
  SendPort events, {
  required SendPort onExit,
  required SendPort onError,
  required String debugName,
}) => Isolate.spawn(
  _testWorkerMain,
  events,
  onExit: onExit,
  onError: onError,
  errorsAreFatal: true,
  debugName: debugName,
);

void _testWorkerMain(SendPort events) {
  debugExtraChannels = const {};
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
