// The JS worker isolate, its protocol and its runtime slots (plan 2D-5). Each
// test spawns a real worker on the host QuickJS library, opens slots and loads
// a synthetic plugin from a Dart string. Needs LIBQUICKJSC_TEST_PATH, which
// tool/check.sh sets.
@Timeout(Duration(seconds: 90))
library;

import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_js_ng/quickjs/quickjs_runtime2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/js/entry_words.dart';
import 'package:sky_extensions/src/js/worker/js_slot.dart'
    show debugExtraChannels;

/// A synthetic plugin: one namespace, `p`, with an export for each way a call
/// can end.
const _plugin = r'''
globalThis.p = {
  echo: function (value, cb) { cb('echo:' + value); },
  nothing: function (cb) { cb(); },
  later: function (value) { return Promise.resolve('later:' + value); },
  spin: function (cb) { while (true) {} },
  spinLater: function (cb) {
    return Promise.resolve().then(function () { while (true) {} });
  },
  recurse: function (cb) {
    function down(n) { return down(n + 1) + 1; }
    cb(down(0));
  },
  // A recursion that calls a bridge channel, nativeMd5's, every `period`
  // levels, 1 being every level. It fails with what ended it and the depth
  // it reached.
  recurseThrough: function (period, cb) {
    var depth = 0;
    function down(n) {
      depth = n;
      if (n % period === 0) nativeMd5('level ' + n);
      return down(n + 1) + 1;
    }
    try { down(0); } catch (e) { throw new Error(String(e) + ' at depth ' + depth); }
  },
  // The same, with console.log as the channel.
  recurseLogging: function (period, cb) {
    var depth = 0;
    function down(n) {
      depth = n;
      if (n % period === 0) console.log('level ' + n);
      return down(n + 1) + 1;
    }
    try { down(0); } catch (e) { throw new Error(String(e) + ' at depth ' + depth); }
  },
  grow: function (cb) { cb(new Uint8Array(64 * 1024 * 1024).length); },
  keep: function (mb, cb) {
    globalThis.kept = globalThis.kept || [];
    globalThis.kept.push(new Uint8Array(mb * 1024 * 1024));
    cb(globalThis.kept.length);
  },
  hang: function (cb) { return new Promise(function () {}); },
  mark: function (cb) { globalThis.marked = true; cb('marked'); },
  marked: function (cb) { cb(globalThis.marked === true); },
  loaded: function (cb) { cb(globalThis.loaded === true); },
  wedge: function (ms, cb) {
    cb(sendMessage('test_spin', JSON.stringify({ ms: ms })));
  },
  parseBig: function (n) {
    var html = new Array(n + 1).join('<div><p>x</p></div>');
    return _dartAsyncCall('dom_parse', { html: html }).then(function () {
      return 'parsed';
    });
  }
};
''';

const _mib = 1024 * 1024;

/// Schedules a 3 s spin through flutter_js_ng's own `SetTimeout` channel, as
/// any plugin can: the callback table and `sendMessage` are globals.
const _timerSpin = r'''
__NATIVE_FLUTTER_JS__setTimeoutCallbacks['x'] = function () {
  var end = Date.now() + 3000; while (Date.now() < end) {}
};
sendMessage('SetTimeout', JSON.stringify({ timeoutIndex: "'x'", timeout: 50 }));
''';

void main() {
  late _Worker worker;

  setUp(() async => worker = await _Worker.spawn());
  tearDown(() async {
    await worker.shutDown();
    expect(
      worker.crashes,
      isEmpty,
      reason: 'the worker isolate reported errors',
    );
    expect(
      worker.received,
      everyElement(isA<JsEvent>()),
      reason: 'the worker sends protocol events and nothing else',
    );
  });

  test("an invoke returns the export's value through cb", () async {
    final opened = await worker.load(1);
    expect(opened.killFlagAddress, isNot(0));
    final done = await worker.call(1, 'echo', args: '["hi"]');
    expect(done.error, isNull);
    expect(done.value, 'echo:hi');
  });

  test('a cb called with no value answers null', () async {
    await worker.load(1);
    final done = await worker.call(1, 'nothing');
    expect(done.error, isNull);
    expect(done.value, isNull);
  });

  test('a returned promise is answered through the job pump', () async {
    await worker.load(1);
    final done = await worker.call(1, 'later', args: '["x"]');
    expect(done.error, isNull);
    expect(done.value, 'later:x');
  });

  test('a runaway loop ends as timedOut within its deadline plus 2 s, '
      'and the same slot then answers', () async {
    await worker.load(1);
    const deadline = Duration(seconds: 1);
    final watch = Stopwatch()..start();
    final done = await worker.call(1, 'spin', deadline: deadline);
    expect(done.error?.kind, JsErrorKind.timedOut);
    expect(watch.elapsed, lessThan(deadline + const Duration(seconds: 2)));
    expect(done.error?.usedBytes, isNotNull);
    final again = await worker.call(1, 'echo', args: '["again"]');
    expect(again.value, 'echo:again');
  });

  test('a loop inside a promise job ends as timedOut at the call\'s deadline, '
      'and the same slot then answers', () async {
    await worker.load(1);
    const deadline = Duration(seconds: 1);
    final watch = Stopwatch()..start();
    final done = await worker.call(1, 'spinLater', deadline: deadline);
    expect(done.error?.kind, JsErrorKind.timedOut);
    expect(watch.elapsed, lessThan(deadline + const Duration(seconds: 2)));
    final again = await worker.call(1, 'echo', args: '["again"]');
    expect(again.value, 'echo:again');
  });

  test('unbounded recursion ends as a script error naming RangeError, '
      'and the worker lives on', () async {
    await worker.load(1);
    final done = await worker.call(1, 'recurse');
    expect(done.error?.kind, JsErrorKind.script);
    expect(done.error?.message, contains('RangeError'));
    final after = await worker.call(1, 'echo', args: '["after"]');
    expect(after.value, 'echo:after');
  });

  // Ruling 2D-8, as the final review amended it: the stack's top is taken at
  // the outermost entry only. A channel's callback converts each string it is
  // given from inside JS, and when that conversion took the top again, the
  // limit moved deeper with every channel call: a recursion that crossed a
  // channel ran off the thread's stack and ended the process (SIGBUS).
  group('a recursion through a bridge channel ends in a RangeError, and the '
      'worker lives on', () {
    for (final (export, period, what) in [
      ('recurseThrough', 1, 'a channel call at every level'),
      ('recurseThrough', 100, 'a channel call every 100 levels'),
      ('recurseThrough', 400, 'a channel call every 400 levels'),
      ('recurseLogging', 200, 'console.log every 200 levels'),
    ]) {
      test(what, () async {
        await worker.load(1);
        final done = await worker.call(1, export, args: '[$period]');
        expect(done.error?.kind, JsErrorKind.script);
        expect(done.error?.message, contains('RangeError'));
        final depth = int.parse(
          RegExp(r'at depth (\d+)').firstMatch(done.error!.message)!.group(1)!,
        );
        expect(depth, greaterThan(period), reason: 'it crossed the channel');
        final after = await worker.call(1, 'echo', args: '["after"]');
        expect(after.value, 'echo:after');
      });
    }
  });

  test('a 64 MB array in a 16 MB slot ends as outOfMemory with usedBytes '
      'set', () async {
    await worker.load(1, memoryMb: 16);
    final done = await worker.call(1, 'grow');
    expect(done.error?.kind, JsErrorKind.outOfMemory);
    expect(done.error?.usedBytes, inInclusiveRange(1, 16 * _mib));
    final after = await worker.call(1, 'echo', args: '["after"]');
    expect(after.value, 'echo:after');
  });

  test('RaiseLimit raises a slot\'s limit in place, and its plugin is still '
      'loaded', () async {
    await worker.load(1, memoryMb: 16);
    final refused = await worker.call(1, 'grow');
    expect(refused.error?.kind, JsErrorKind.outOfMemory);
    worker.send(const RaiseLimit(1, 128));
    final done = await worker.call(1, 'grow');
    expect(done.error, isNull);
    expect(done.value, 64 * _mib);
  });

  test('a second slot on the same worker answers while the first is '
      'idle', () async {
    await worker.load(1);
    await worker.load(2);
    final waiting = worker.call(
      1,
      'hang',
      deadline: const Duration(seconds: 30),
    );
    waiting.ignore();
    final two = await worker.call(2, 'echo', args: '["two"]');
    expect(two.value, 'echo:two');
    // Calls are not queued behind one another in a slot either: the pool keeps
    // one call per namespace, and a package has several namespaces.
    final one = await worker.call(1, 'echo', args: '["one"]');
    expect(one.value, 'echo:one');
  });

  test("after killAt on a slot's address, its next invoke is killed", () async {
    final opened = await worker.load(1);
    await worker.load(2);
    QuickJsRuntime2.killAt(opened.killFlagAddress);
    final done = await worker.call(1, 'echo', args: '["dead"]');
    expect(done.error?.kind, JsErrorKind.killed);
    final reload = await worker.eval(1, _plugin);
    expect(reload.error?.kind, JsErrorKind.killed);
    final other = await worker.call(2, 'echo', args: '["alive"]');
    expect(other.value, 'echo:alive');
  });

  test('a kill stops a running call at once, as killed and not '
      'timedOut', () async {
    final opened = await worker.load(1);
    final watch = Stopwatch()..start();
    final running = worker.call(
      1,
      'spin',
      deadline: const Duration(seconds: 30),
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    QuickJsRuntime2.killAt(opened.killFlagAddress);
    final done = await running;
    expect(done.error?.kind, JsErrorKind.killed);
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });

  test('a cancelled call is never answered, even after its deadline', () async {
    await worker.load(1);
    worker.send(
      InvokeExport(
        1000,
        1,
        'p',
        'hang',
        '[]',
        deadlineNs: jsDeadlineIn(const Duration(milliseconds: 300)),
      ),
    );
    worker.send(const CancelCall(1000));
    await Future<void>.delayed(const Duration(seconds: 1));
    // Only a pump answers `later`, and every pump run first expires the calls
    // past their deadline. So the cancelled call's expiry has been decided
    // before `later` answers, whatever the slow tick did. `echo` answers on
    // its own, so it would prove nothing here.
    final next = await worker.call(1, 'later', args: '["next"]');
    expect(next.value, 'later:next');
    expect(
      worker.received.whereType<CallDone>().where((e) => e.callId == 1000),
      isEmpty,
    );
  });

  test('a slot with two open calls pumps under the earlier of their '
      'deadlines', () async {
    await worker.load(1);
    final watch = Stopwatch()..start();
    final early = worker.call(
      1,
      'hang',
      deadline: const Duration(milliseconds: 500),
    );
    // Its job spins until a deadline stops it: the early call's, if the pump
    // keeps to the earlier deadline.
    final late = worker.call(
      1,
      'spinLater',
      deadline: const Duration(seconds: 20),
    );
    late.ignore();
    final done = await early;
    expect(done.error?.kind, JsErrorKind.timedOut);
    expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
  });

  test('a kill while a slot only pumps still ends it as killed', () async {
    final opened = await worker.load(1);
    final waiting = worker.call(
      1,
      'hang',
      deadline: const Duration(seconds: 5),
    );
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final watch = Stopwatch()..start();
    // No request follows the kill, so only the job pump can find it.
    QuickJsRuntime2.killAt(opened.killFlagAddress);
    final done = await waiting;
    expect(done.error?.kind, JsErrorKind.killed);
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });

  test('CloseSlot answers a waiting call as killed', () async {
    await worker.load(1);
    final waiting = worker.call(
      1,
      'hang',
      deadline: const Duration(seconds: 30),
    );
    worker.send(const CloseSlot(1));
    expect((await waiting).error?.kind, JsErrorKind.killed);
    final later = await worker.call(1, 'echo', args: '["gone"]');
    expect(later.error?.kind, JsErrorKind.killed);
  });

  test('Shutdown answers a waiting call as killed, and the worker '
      'exits', () async {
    await worker.load(1);
    final waiting = worker.call(
      1,
      'hang',
      deadline: const Duration(seconds: 30),
    );
    expect(await worker.shutDown(), isTrue, reason: 'the worker did not exit');
    expect((await waiting).error?.kind, JsErrorKind.killed);
  });

  // Ruling 2D-52: JS that runs while none of its slot's calls is open gets 2 s
  // an entry, not the load's 30 s. The scheduler counts the lane as free then,
  // so 30 s of it held the worker from the plugins beside it.
  group('JS that runs while no call of its slot is open is cut at 2 s', () {
    test("a timer's callback, and the slot beside it answers then", () async {
      await worker.load(1);
      await worker.load(2);
      final watch = Stopwatch()..start();
      final scheduled = await worker.eval(
        1,
        'setTimeout(function () { while (true) {} }, 10);',
      );
      expect(scheduled.error, isNull);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final other = await worker.call(
        2,
        'echo',
        args: '["two"]',
        deadline: const Duration(seconds: 5),
      );
      expect(other.value, 'echo:two');
      expect(watch.elapsed, lessThan(const Duration(seconds: 4)));
    });

    test('a promise job, and the slot beside it answers then', () async {
      await worker.load(1);
      await worker.load(2);
      final watch = Stopwatch()..start();
      final scheduled = await worker.eval(
        1,
        'Promise.resolve().then(function () { while (true) {} });',
      );
      expect(scheduled.error, isNull);
      // The pump runs it at its next tick, within a second.
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      final other = await worker.call(
        2,
        'echo',
        args: '["two"]',
        deadline: const Duration(seconds: 5),
      );
      expect(other.value, 'echo:two');
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });
  });

  test("a plugin's SetTimeout through flutter_js_ng's own channel holds up "
      'no other slot', () async {
    await worker.load(1);
    await worker.load(2);
    final scheduled = await worker.eval(1, _timerSpin);
    expect(scheduled.error, isNull);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final watch = Stopwatch()..start();
    final other = await worker.call(2, 'echo', args: '["two"]');
    expect(other.value, 'echo:two');
    expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
  });

  test("a plugin's pending SetTimeout does not keep the worker alive after "
      'Shutdown', () async {
    await worker.load(1);
    final scheduled = await worker.eval(
      1,
      r'''sendMessage('SetTimeout', JSON.stringify({ timeoutIndex: "'none'", timeout: 4000 }));''',
    );
    expect(scheduled.error, isNull);
    final watch = Stopwatch()..start();
    expect(await worker.shutDown(), isTrue, reason: 'the worker did not exit');
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });

  test('an OpenSlot with a stack or heap out of range fails, and the other '
      'slots keep answering', () async {
    await worker.load(1);
    final max = JsStackPolicy.maxStackBytes();
    // (slot, stack bytes, heap MiB): Ruling 2D-20 takes a stack in (0, max]
    // and a heap above 0. A stack of 0 would leave QuickJS's own 1 MiB.
    final refused = [(2, 0, 64), (3, -1, 64), (4, max + 1, 64), (5, max, 0)];
    for (final (slotId, stackBytes, memoryMb) in refused) {
      worker.send(
        OpenSlot(
          slotId,
          JsSlotKind.skyStream,
          memoryMb: memoryMb,
          stackBytes: stackBytes,
          preferences: const {},
        ),
      );
      final failed = await worker.next<SlotOpenFailed>(
        (event) => event.slotId == slotId,
      );
      expect(failed.error.kind, JsErrorKind.script, reason: 'slot $slotId');
    }
    expect(worker.received.whereType<SlotOpened>().map((e) => e.slotId), [1]);
    final one = await worker.call(1, 'echo', args: '["still"]');
    expect(one.value, 'echo:still');
    final two = await worker.call(2, 'echo');
    expect(two.error?.kind, JsErrorKind.killed);
  });

  // Ruling 2D-30: a deadline is an instant on one clock for the whole process,
  // so the pool's deadline holds however long a request waited in the worker.
  test('a call read after its deadline is answered timedOut at once, and '
      'never runs', () async {
    await worker.load(1);
    worker.send(
      InvokeExport(
        2000,
        1,
        'p',
        'mark',
        '[]',
        deadlineNs: jsMonotonicNow() - 1,
      ),
    );
    final done = await worker.next<CallDone>((event) => event.callId == 2000);
    expect(done.error?.kind, JsErrorKind.timedOut);
    expect(done.error?.usedBytes, isNotNull);
    final marked = await worker.call(1, 'marked');
    expect(marked.value, isFalse, reason: 'the export ran after its deadline');
  });

  test('a load read after its deadline is answered timedOut, and never '
      'runs', () async {
    await worker.load(1);
    worker.send(
      EvalSource(
        2001,
        1,
        'p',
        'globalThis.loaded = true;',
        deadlineNs: jsMonotonicNow() - 1,
      ),
    );
    final done = await worker.next<EvalDone>(
      (event) => event.requestId == 2001,
    );
    expect(done.error?.kind, JsErrorKind.timedOut);
    final loaded = await worker.call(1, 'loaded');
    expect(loaded.value, isFalse, reason: 'the load ran after its deadline');
  });

  test("a call that waits behind another slot's slice stops at its own "
      'instant, not at a budget counted from when it was read', () async {
    await worker.load(1);
    await worker.load(2);
    final watch = Stopwatch()..start();
    final first = worker.call(1, 'spin', deadline: const Duration(seconds: 1));
    final queued = worker.call(
      2,
      'spin',
      deadline: const Duration(milliseconds: 900),
    );
    expect((await first).error?.kind, JsErrorKind.timedOut);
    expect((await queued).error?.kind, JsErrorKind.timedOut);
    // It is read at about 1 s, past its instant. Counted from the read, as
    // before Ruling 2D-30, it would have spun on to about 1.9 s.
    expect(watch.elapsed, lessThan(const Duration(milliseconds: 1500)));
  });

  test('a call past its deadline is answered before the next message is '
      'read (Ruling 2D-32)', () async {
    await worker.load(1);
    await worker.load(2);
    final waiting = worker.call(
      1,
      'hang',
      deadline: const Duration(milliseconds: 200),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    // A spin holds the worker past the waiting call's deadline, and a request
    // comes right behind it, ahead of the pump's next tick.
    worker.send(
      InvokeExport(
        4000,
        2,
        'p',
        'spin',
        '[]',
        deadlineNs: jsDeadlineIn(const Duration(milliseconds: 500)),
      ),
    );
    worker.send(
      InvokeExport(
        4001,
        1,
        'p',
        'echo',
        '["r"]',
        deadlineNs: jsDeadlineIn(const Duration(seconds: 10)),
      ),
    );
    final expired = await waiting;
    expect(expired.error?.kind, JsErrorKind.timedOut);
    await worker.next<CallDone>((event) => event.callId == 4001);
    final order = [
      for (final done in worker.received.whereType<CallDone>()) done.callId,
    ];
    expect(
      order.indexOf(expired.callId),
      lessThan(order.indexOf(4001)),
      reason: 'the request was read before the overdue call was answered',
    );
  });

  // Ruling 2D-32: the worker publishes the entry it runs, so the pool can
  // tell a wedge, and whose, from its own isolate.
  group('the published entry', () {
    late _Worker spinner;
    late JsEntryWords words;

    setUp(() async {
      spinner = await _Worker.spawn(entry: _spinningWorkerMain);
      final ready = spinner.ready;
      words = JsEntryWords.at(
        slotAddress: ready.entrySlotAddress,
        deadlineAddress: ready.entryDeadlineAddress,
        baseNs: ready.entryBaseNs,
      );
    });
    tearDown(() async => spinner.shutDown());

    // A script answers from inside its entry, and the worker leaves the entry
    // after: on a busy machine the answer is here before the words are cleared.
    Future<void> expectNoEntry() async {
      final watch = Stopwatch()..start();
      while (words.read() != null && watch.elapsedMilliseconds < 5000) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(words.read(), isNull);
    }

    test('while a call runs a channel that spins, the words hold its slot and '
        'its deadline; after it, no slot', () async {
      expect(words.read(), isNull);
      await spinner.load(3);
      expect(words.read(), isNull, reason: 'the worker is in no entry');
      final deadlineNs = jsDeadlineIn(const Duration(seconds: 5));
      spinner.send(
        InvokeExport(3000, 3, 'p', 'wedge', '[700]', deadlineNs: deadlineNs),
      );
      await Future<void>.delayed(const Duration(milliseconds: 250));
      final running = words.read();
      expect(running?.slotId, 3);
      expect(running?.deadlineNs, closeTo(deadlineNs, _msInNs));
      final done = await spinner.next<CallDone>((e) => e.callId == 3000);
      expect(done.value, 'spun');
      await expectNoEntry();
    });

    test('the job pump publishes its slot and the deadline it runs '
        'under', () async {
      await spinner.load(4);
      final deadlineNs = jsDeadlineIn(const Duration(seconds: 1));
      spinner.send(
        InvokeExport(3001, 4, 'p', 'spinLater', '[]', deadlineNs: deadlineNs),
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
      final running = words.read();
      expect(running?.slotId, 4, reason: 'the pump runs its job');
      expect(running?.deadlineNs, closeTo(deadlineNs, _msInNs));
      final done = await spinner.next<CallDone>((e) => e.callId == 3001);
      expect(done.error?.kind, JsErrorKind.timedOut);
      await expectNoEntry();
    });

    test("a timer of the worker's own bridge publishes its slot while it "
        'parses', () async {
      await spinner.load(5);
      final deadlineNs = jsDeadlineIn(const Duration(seconds: 20));
      spinner.send(
        InvokeExport(
          3002,
          5,
          'p',
          'parseBig',
          '[$_bigParse]',
          deadlineNs: deadlineNs,
        ),
      );
      var seen = false;
      final watch = Stopwatch()..start();
      // The parse runs in the bridge's timer, after the call's own entry.
      while (!spinner.received.whereType<CallDone>().any(
        (e) => e.callId == 3002,
      )) {
        final running = words.read();
        if (running != null &&
            !identical(running, JsEntryWords.changing) &&
            running.slotId == 5 &&
            watch.elapsed > const Duration(milliseconds: 300)) {
          seen = true;
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
        if (watch.elapsed > const Duration(seconds: 20)) break;
      }
      final done = await spinner.next<CallDone>((e) => e.callId == 3002);
      expect(done.value, 'parsed');
      expect(seen, isTrue, reason: 'the parse ran with no slot published');
      await expectNoEntry();
    });
  });

  test('a load that throws reports a script error', () async {
    await worker.open(1);
    final done = await worker.eval(1, "throw new TypeError('no such thing');");
    expect(done.error?.kind, JsErrorKind.script);
    expect(done.error?.message, contains('TypeError: no such thing'));
    expect(done.error?.usedBytes, isNotNull);
  });

  // People see a load's message now (Ruling 2D-48), so it is what the plugin
  // threw, whatever the value.
  test('a load whose top level throws a string fails with that text', () async {
    await worker.open(1);
    final done = await worker.eval(1, 'throw "the plugin\'s own words";');
    expect(done.error?.kind, JsErrorKind.script);
    expect(done.error?.message, "the plugin's own words");
  });

  test('a load that loops ends as timedOut at its deadline', () async {
    await worker.open(1);
    final done = await worker.eval(
      1,
      'while (true) {}',
      deadline: const Duration(milliseconds: 500),
    );
    expect(done.error?.kind, JsErrorKind.timedOut);
    expect(done.error?.usedBytes, isNotNull);
  });

  test('a request for a slot that is not open is answered killed', () async {
    final call = await worker.call(9, 'echo');
    expect(call.error?.kind, JsErrorKind.killed);
    final load = await worker.eval(9, '1');
    expect(load.error?.kind, JsErrorKind.killed);
  });

  group('the usage read (Ruling 2D-50)', () {
    test("ReadUsage answers the bytes a slot's runtime holds, and more once "
        'its plugin keeps an allocation', () async {
      await worker.load(1);
      final first = (await worker.usage(1)).usedBytes;
      expect(first, greaterThan(0));
      expect((await worker.call(1, 'keep', args: '[4]')).value, 1);
      final second = (await worker.usage(1)).usedBytes;
      expect(second, greaterThanOrEqualTo(first! + 4 * _mib));
    });

    test('ReadUsage answers null for a slot never opened, a closed one and a '
        'killed one', () async {
      expect((await worker.usage(9)).usedBytes, isNull);
      await worker.load(1);
      worker.send(const CloseSlot(1));
      expect((await worker.usage(1)).usedBytes, isNull);
      final opened = await worker.load(2);
      QuickJsRuntime2.killAt(opened.killFlagAddress);
      expect((await worker.usage(2)).usedBytes, isNull);
    });

    test('a ReadUsage sent while a call runs is answered after that call: the '
        'worker reads between entries', () async {
      final spinner = await _Worker.spawn(entry: _spinningWorkerMain);
      addTearDown(spinner.shutDown);
      await spinner.load(5);
      spinner.send(
        InvokeExport(
          3100,
          5,
          'p',
          'wedge',
          '[400]',
          deadlineNs: jsDeadlineIn(const Duration(seconds: 5)),
        ),
      );
      final read = await spinner.usage(5);
      expect(read.usedBytes, greaterThan(0));
      final callAt = spinner.received.indexWhere(
        (message) => message is CallDone && message.callId == 3100,
      );
      expect(callAt, isNot(-1), reason: 'the call had answered');
      expect(callAt, lessThan(spinner.received.indexOf(read)));
    });
  });

  test('every request and event crosses a port intact', () async {
    final port = ReceivePort();
    addTearDown(port.close);
    final messages = <Object>[
      OpenSlot(
        1,
        JsSlotKind.skyStream,
        memoryMb: 64,
        stackBytes: 524288,
        preferences: const {'quality': '1080p'},
      ),
      const EvalSource(2, 1, 'p', 'globalThis.p = {};', deadlineNs: 1234),
      const InvokeExport(3, 1, 'p', 'search', '["q"]', deadlineNs: 5678),
      const CancelCall(3),
      const RaiseLimit(1, 128),
      const CloseSlot(1),
      BridgeReply(
        4,
        value: const {'code': 200},
        error: 'none',
        bytes: TransferableTypedData.fromList([
          Uint8List.fromList([1, 2, 3]),
        ]),
      ),
      const Shutdown(),
      WorkerReady(
        port.sendPort,
        entrySlotAddress: 8,
        entryDeadlineAddress: 12,
        entryBaseNs: 99,
      ),
      const SlotOpened(1, 4096),
      const SlotOpenFailed(
        7,
        JsCallError(JsErrorKind.script, 'a stack of 0 bytes'),
      ),
      const EvalDone(
        2,
        error: JsCallError(JsErrorKind.timedOut, 'interrupted', usedBytes: 10),
      ),
      const CallDone(3, value: ['a', 1]),
      BridgeCall(4, 1, 'http_request', const {'url': 'https://site.invalid/'}),
      const WorkerLog('slot 1 closed', warning: true),
      const WorkerLog('a console line', console: true, slotId: 3),
      const ReadUsage(5, 1),
      const UsageRead(5, 2048),
      const UsageRead(6, null),
    ];
    final arrived = port.take(messages.length).toList();
    messages.forEach(port.sendPort.send);
    final got = await arrived;
    expect(got.map(_describe), messages.map(_describe));
    final reply = got[6] as BridgeReply;
    expect(reply.bytes?.materialize().asUint8List(), [1, 2, 3]);
    expect((got[8] as WorkerReady).port, port.sendPort);
  });
}

/// [message]'s fields as text. The switches are exhaustive, so a message class
/// added to the protocol fails to compile here until this test covers it.
String _describe(Object? message) => switch (message) {
  final JsRequest request => switch (request) {
    OpenSlot() =>
      'OpenSlot ${request.slotId} ${request.kind} ${request.memoryMb} '
          '${request.stackBytes} ${request.preferences}',
    EvalSource() =>
      'EvalSource ${request.requestId} ${request.slotId} '
          '${request.namespace} ${request.source} ${request.deadlineNs}',
    InvokeExport() =>
      'InvokeExport ${request.callId} ${request.slotId} ${request.namespace} '
          '${request.export} ${request.argsJson} ${request.deadlineNs}',
    CancelCall() => 'CancelCall ${request.callId}',
    RaiseLimit() => 'RaiseLimit ${request.slotId} ${request.memoryMb}',
    CloseSlot() => 'CloseSlot ${request.slotId}',
    ReadUsage() => 'ReadUsage ${request.requestId} ${request.slotId}',
    BridgeReply() =>
      'BridgeReply ${request.bridgeId} ${request.value} ${request.error} '
          '${request.bytes != null}',
    Shutdown() => 'Shutdown',
  },
  final JsEvent event => switch (event) {
    WorkerReady() =>
      'WorkerReady ${event.entrySlotAddress} ${event.entryDeadlineAddress} '
          '${event.entryBaseNs}',
    SlotOpened() => 'SlotOpened ${event.slotId} ${event.killFlagAddress}',
    SlotOpenFailed() => 'SlotOpenFailed ${event.slotId} ${_error(event.error)}',
    EvalDone() => 'EvalDone ${event.requestId} ${_error(event.error)}',
    CallDone() =>
      'CallDone ${event.callId} ${event.value} ${_error(event.error)}',
    UsageRead() => 'UsageRead ${event.requestId} ${event.usedBytes}',
    BridgeCall() =>
      'BridgeCall ${event.bridgeId} ${event.slotId} ${event.channel} '
          '${event.payload}',
    WorkerLog() =>
      'WorkerLog ${event.line} ${event.warning} ${event.console} '
          '${event.slotId}',
  },
  _ => 'not a protocol message: ${message.runtimeType}',
};

String _error(JsCallError? error) =>
    error == null ? 'ok' : '${error.kind} ${error.message} ${error.usedBytes}';

/// A worker isolate under test. It records every message the worker sends.
class _Worker {
  _Worker._(this._isolate, this._events, this._errors, this._exits);

  static Future<_Worker> spawn({
    void Function(SendPort events) entry = jsWorkerMain,
  }) async {
    final events = ReceivePort();
    final errors = ReceivePort();
    final exits = ReceivePort();
    final isolate = await Isolate.spawn(
      entry,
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
    final ready = worker.ready = await worker.next<WorkerReady>((_) => true);
    worker._port = ready.port;
    return worker;
  }

  /// The worker's first message.
  late final WorkerReady ready;

  final Isolate _isolate;
  final ReceivePort _events;
  final ReceivePort _errors;
  final ReceivePort _exits;
  final _exited = Completer<void>();
  late final SendPort _port;
  final _waiters = <(bool Function(JsEvent), Completer<JsEvent>)>[];

  /// Ids for requests and calls, unique within the worker. Tests that pick
  /// their own use 1000 and up.
  var _lastId = 0;

  /// Every message the worker sent, in order.
  final received = <Object?>[];

  /// The errors the worker isolate reported.
  final crashes = <Object?>[];

  void send(JsRequest request) => _port.send(request);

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

  /// The first event of type [T] that [where] accepts, received or to come.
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
          onTimeout: () =>
              throw TimeoutException('no $T within $within, after $received'),
        )
        .then((event) => event as T);
  }

  Future<SlotOpened> open(int slotId, {int memoryMb = 64}) {
    send(
      OpenSlot(
        slotId,
        JsSlotKind.skyStream,
        memoryMb: memoryMb,
        stackBytes: JsStackPolicy.maxStackBytes(),
        preferences: const {},
      ),
    );
    return next<SlotOpened>((event) => event.slotId == slotId);
  }

  /// Opens [slotId] and loads [_plugin] into it.
  Future<SlotOpened> load(int slotId, {int memoryMb = 64}) async {
    final opened = await open(slotId, memoryMb: memoryMb);
    final loaded = await eval(slotId, _plugin);
    expect(loaded.error, isNull, reason: 'the plugin did not load');
    return opened;
  }

  Future<EvalDone> eval(
    int slotId,
    String source, {
    Duration deadline = const Duration(seconds: 30),
  }) {
    final id = ++_lastId;
    send(
      EvalSource(id, slotId, 'p', source, deadlineNs: jsDeadlineIn(deadline)),
    );
    return next<EvalDone>(
      (event) => event.requestId == id,
      within: deadline + const Duration(seconds: 10),
    );
  }

  /// Reads slot [slotId]'s used bytes (Ruling 2D-50).
  Future<UsageRead> usage(int slotId) {
    final id = ++_lastId;
    send(ReadUsage(id, slotId));
    return next<UsageRead>((event) => event.requestId == id);
  }

  Future<CallDone> call(
    int slotId,
    String export, {
    String args = '[]',
    Duration deadline = const Duration(seconds: 10),
  }) {
    final id = ++_lastId;
    send(
      InvokeExport(
        id,
        slotId,
        'p',
        export,
        args,
        deadlineNs: jsDeadlineIn(deadline),
      ),
    );
    return next<CallDone>(
      (event) => event.callId == id,
      within: deadline + const Duration(seconds: 10),
    );
  }

  /// Sends [Shutdown] and waits for the isolate to exit. Kills it if it has
  /// not exited within 10 s, and answers whether it exited on its own.
  Future<bool> shutDown() async {
    if (!_exited.isCompleted) send(const Shutdown());
    var exited = true;
    await _exited.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        exited = false;
        // Never Isolate.immediate: it ends the whole process while plugin
        // JS is inside a channel (Ruling 2D-29).
        _isolate.kill(priority: Isolate.beforeNextEvent);
      },
    );
    _events.close();
    _errors.close();
    _exits.close();
    return exited;
  }
}

const _msInNs = 1000 * 1000;

/// Divs in [_plugin]'s `parseBig`: a parse of about 4 MB, which takes the
/// bridge's timer well over 300 ms.
const _bigParse = 200000;

/// [jsWorkerMain], with a channel that spins in Dart for the milliseconds it
/// is given: work that no deadline can stop.
void _spinningWorkerMain(SendPort events) {
  debugExtraChannels = {
    'test_spin': (args) {
      final ms = (args! as Map<Object?, Object?>)['ms']! as int;
      final watch = Stopwatch()..start();
      while (watch.elapsedMilliseconds < ms) {}
      return 'spun';
    },
  };
  jsWorkerMain(events);
}
