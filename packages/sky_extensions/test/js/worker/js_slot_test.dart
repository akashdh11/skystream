// A JS slot on the test isolate (plan 2D-5). worker_test.dart drives slots
// through a real worker. These tests reach what only the slot's own isolate
// sees: what flutter_js_ng prints, the timers it starts and the engines it
// builds. Needs LIBQUICKJSC_TEST_PATH, which tool/check.sh sets.
@Timeout(Duration(seconds: 60))
library;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_js_ng/quickjs/ffi.dart' show runtimeOpaques;
import 'package:flutter_js_ng/quickjs/quickjs_runtime2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/js/worker/js_slot.dart';

/// Schedules [callback] through flutter_js_ng's own `SetTimeout` channel, as
/// any plugin can: the callback table and `sendMessage` are globals.
String _scheduled(String callback, {int timeoutMs = 10}) =>
    '''
__NATIVE_FLUTTER_JS__setTimeoutCallbacks['x'] = function () { $callback };
sendMessage('SetTimeout', JSON.stringify({ timeoutIndex: "'x'", timeout: $timeoutMs }));
''';

const _echo = 'globalThis.p = { echo: function (v, cb) { cb(v); } };';

void main() {
  late List<JsEvent> events;
  late List<String> printed;
  var lastId = 0;

  setUp(() {
    events = [];
    printed = [];
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => printed.add('$message');
    addTearDown(() => debugPrint = original);
  });

  JsSlot? open(
    int slotId, {
    QuickJsRuntime2 Function(OpenSlot request)? newRuntime,
  }) => JsSlot.open(
    OpenSlot(
      slotId,
      JsSlotKind.skyStream,
      memoryMb: 64,
      stackBytes: JsStackPolicy.maxStackBytes(),
      preferences: const {},
    ),
    emit: events.add,
    newRuntime: newRuntime,
  );

  /// Opens [slotId], which must open, and closes it after the test.
  JsSlot opened(int slotId) {
    final slot = open(slotId);
    expect(slot, isNotNull, reason: 'slot $slotId did not open');
    addTearDown(() => slot!.close('the test is over'));
    return slot!;
  }

  /// Evaluates [source] in [slot] and answers the load's error.
  JsCallError? load(JsSlot slot, String source) {
    final id = ++lastId;
    slot.eval(
      EvalSource(
        id,
        slot.slotId,
        'p',
        source,
        deadlineNs: jsDeadlineIn(kLoadDeadline),
      ),
    );
    return events
        .whereType<EvalDone>()
        .singleWhere((e) => e.requestId == id)
        .error;
  }

  test("a plugin's SetTimeout through flutter_js_ng's own channel runs "
      'nothing', () async {
    final slot = opened(1);
    expect(
      load(
        slot,
        'globalThis.ran = false; '
        'globalThis.p = { ran: function (cb) { cb(globalThis.ran); } };',
      ),
      isNull,
    );
    expect(load(slot, _scheduled('globalThis.ran = true;')), isNull);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    slot.invoke(
      InvokeExport(
        100,
        1,
        'p',
        'ran',
        '[]',
        deadlineNs: jsDeadlineIn(_seconds5),
      ),
    );
    expect(events.whereType<CallDone>().single.value, isFalse);
  });

  test(
    'a closed slot never builds a new engine, whatever fires after',
    () async {
      final slot = open(1)!;
      expect(
        load(slot, _scheduled('globalThis.ran = true;', timeoutMs: 20)),
        isNull,
      );
      slot.close('closed by the test');
      final engines = runtimeOpaques.length;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      slot.eval(
        EvalSource(200, 1, 'p', '1', deadlineNs: jsDeadlineIn(kLoadDeadline)),
      );
      slot.invoke(
        InvokeExport(
          201,
          1,
          'p',
          'ran',
          '[]',
          deadlineNs: jsDeadlineIn(_seconds5),
        ),
      );
      slot.pump(8);
      slot.raiseLimit(128);
      expect(runtimeOpaques.length, engines, reason: 'an engine was rebuilt');
      expect(events.whereType<EvalDone>().last.error?.kind, JsErrorKind.killed);
      expect(
        events.whereType<CallDone>().single.error?.kind,
        JsErrorKind.killed,
      );
    },
  );

  test('a failed job\'s text does not reach the print', () {
    final slot = opened(1);
    expect(
      load(slot, '''
        queueMicrotask(function () { throw new Error('secret job text'); });
        sendMessage('ConsoleLog', JSON.stringify(['log', 'secret console text']));
      '''),
      isNull,
    );
    slot.pump(1);
    expect(printed.where((line) => line.contains('secret')), isEmpty);
  });

  // Ruling 2D-32: the worker expires overdue calls before it handles each
  // message, so a request read just after a call's deadline never runs ahead
  // of that call's answer.
  test(
    'expireOverdue answers a call past its deadline, with no pump',
    () async {
      final slot = opened(1);
      expect(
        load(
          slot,
          'globalThis.p = { hang: function (cb) { return new Promise(function () {}); } };',
        ),
        isNull,
      );
      slot.invoke(
        InvokeExport(
          400,
          1,
          'p',
          'hang',
          '[]',
          deadlineNs: jsDeadlineIn(const Duration(milliseconds: 50)),
        ),
      );
      slot.expireOverdue();
      expect(events.whereType<CallDone>(), isEmpty, reason: 'not overdue yet');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      slot.expireOverdue();
      expect(
        events.whereType<CallDone>().single.error?.kind,
        JsErrorKind.timedOut,
      );
    },
  );

  // Ruling 2D-20. Neither failure can happen with flutter_js_ng as it is, so
  // these tests stand in for its constructor.
  test('a runtime that cannot be built fails the open, and a slot already '
      'open keeps answering', () {
    final first = opened(1);
    expect(load(first, _echo), isNull);
    final broken = open(2, newRuntime: (_) => throw StateError('no engine'));
    expect(broken, isNull);
    final failed = events.whereType<SlotOpenFailed>().single;
    expect(failed.slotId, 2);
    expect(failed.error.kind, JsErrorKind.script);
    first.invoke(
      InvokeExport(
        300,
        1,
        'p',
        'echo',
        '["still"]',
        deadlineNs: jsDeadlineIn(_seconds5),
      ),
    );
    expect(events.whereType<CallDone>().single.value, 'still');
  });

  test('a runtime without a kill flag fails the open, and is freed', () {
    final engines = runtimeOpaques.length;
    expect(open(3, newRuntime: (_) => _NoKillFlag()), isNull);
    final failed = events.whereType<SlotOpenFailed>().single;
    expect(failed.slotId, 3);
    expect(failed.error.kind, JsErrorKind.script);
    expect(runtimeOpaques.length, engines, reason: 'the runtime was not freed');
  });

  test('a runtime that cannot be set up fails the open, and is freed', () {
    final engines = runtimeOpaques.length;
    expect(open(4, newRuntime: (_) => _NoChannels()), isNull);
    final failed = events.whereType<SlotOpenFailed>().single;
    expect(failed.slotId, 4);
    expect(failed.error.kind, JsErrorKind.script);
    expect(runtimeOpaques.length, engines, reason: 'the runtime was not freed');
  });
}

const _seconds5 = Duration(seconds: 5);

/// A runtime whose kill flag reads 0. flutter_js_ng gives one to every engine,
/// so only a test can build this.
class _NoKillFlag extends QuickJsRuntime2 {
  @override
  int get killFlagAddress => 0;
}

/// A runtime that takes flutter_js_ng's own channels while it is built, and
/// refuses every channel after, so a slot's set-up fails.
class _NoChannels extends QuickJsRuntime2 {
  _NoChannels() {
    _built = true;
  }

  var _built = false;

  @override
  bool setupBridge(String channelName, void Function(dynamic args) fn) => _built
      ? throw StateError('no channels')
      : super.setupBridge(channelName, fn);
}
