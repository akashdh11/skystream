// A slot's run clock (Rulings 2E-3 and 2E-17): it stops while its bridge slot
// holds it, as around a bot check a person works through. The clock lives in
// two native words per slot, which the pool alone writes and the worker reads
// at every deadline check, so a hold never waits behind another slot's entry.
// A call's deadline moves later by the time held while it is open, in the
// worker and in the pool's wedge watch alike, but never past its hard
// deadline, the scheduler's timeout. A `nuvio` slot's ticks carry the run
// clock's time, so a scraper's own timers wait too.
//
// Each pool test runs real worker isolates on the host QuickJS library, which
// tool/check.sh points LIBQUICKJSC_TEST_PATH at, with short real durations: a
// real worker cannot run in fake time.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/js/entry_words.dart' show JsEntryWords;
import 'package:sky_extensions/src/js/run_clock.dart' show RunClockWords;
import 'package:sky_extensions/src/js/worker/js_slot.dart'
    show JsSlot, debugExtraChannels, debugRunClockConfirming;

void main() {
  group('the run clock words', () {
    test('holds nest: only the first hold and the last release write; the '
        'release adds the span, rounded up, and a release with no hold does '
        'nothing', () {
      const base = 7 * _s;
      final pool = RunClockWords.allocate(baseNs: base);
      // The worker reads the same two words through its own view of them.
      final worker = RunClockWords.at(pool.address, baseNs: base);
      expect(worker.isHeld, isFalse);
      expect(worker.heldNs(base + _s), 0);

      pool.hold(held: true, nowNs: base + 1000 * _ms + 400);
      expect(_word(pool.address), 1001, reason: 'heldSinceMs, plus 1');
      expect(worker.isHeld, isTrue);
      expect(worker.heldNs(base + 1500 * _ms), 500 * _ms);

      pool.hold(held: true, nowNs: base + 1200 * _ms);
      expect(_word(pool.address), 1001, reason: 'a second hold writes nothing');
      pool.hold(held: false, nowNs: base + 1700 * _ms);
      expect(worker.isHeld, isTrue, reason: 'one hold is still taken');
      expect(_word(pool.address + 4), 0);

      pool.hold(held: false, nowNs: base + 2000 * _ms + 400);
      expect(worker.isHeld, isFalse);
      expect(_word(pool.address + 4), 1001, reason: 'heldTotalMs, rounded up');
      expect(worker.heldNs(base + 9 * _s), 1001 * _ms);

      pool.hold(held: false, nowNs: base + 3 * _s);
      expect(worker.isHeld, isFalse);
      expect(worker.heldNs(base + 9 * _s), 1001 * _ms);

      // A second hold adds to the total.
      pool
        ..hold(held: true, nowNs: base + 4 * _s)
        ..hold(held: false, nowNs: base + 4250 * _ms);
      expect(worker.heldNs(base + 9 * _s), 1251 * _ms);
    });

    test("a hold's start far from the base is kept modulo 2^32 ms, and read "
        'back as the instant nearest now', () {
      for (final startMs in [(1 << 31) + 10, (1 << 32) + 10, (1 << 33) - 3]) {
        final pool = RunClockWords.allocate(baseNs: 0);
        final worker = RunClockWords.at(pool.address, baseNs: 0);
        pool.hold(held: true, nowNs: startMs * _ms);
        expect(
          worker.heldNs((startMs + 50) * _ms),
          50 * _ms,
          reason: 'a hold begun $startMs ms after the base',
        );
        pool.hold(held: false, nowNs: (startMs + 80) * _ms);
        expect(worker.heldNs((startMs + 900) * _ms), 80 * _ms);
      }
    });
  });

  group('a read of the words that sees a release out of order '
      '(Ruling 2E-20)', () {
    test("a reader that sees the hold's end before the new total does not "
        'end the held call: a call ends for time only on a second read, at '
        'least 1 ms later', () async {
      // A slot on the test isolate, so the test decides when it reads.
      final events = <JsEvent>[];
      final entryWords = JsEntryWords.allocate();
      final slot = JsSlot.open(
        OpenSlot(
          1,
          JsSlotKind.nuvio,
          memoryMb: 64,
          stackBytes: JsStackPolicy.maxStackBytes(),
          preferences: const {},
        ),
        emit: events.add,
        entryWords: entryWords,
      )!;
      addTearDown(() {
        debugRunClockConfirming = null;
        slot.close('the test is over');
      });
      final address = events.whereType<SlotOpened>().single.runClockAddress;
      // The pool's side of the words.
      final pool = RunClockWords.at(address, baseNs: entryWords.baseNs);
      slot.eval(
        EvalSource(2, 1, 'k', _script, deadlineNs: jsDeadlineIn(kLoadDeadline)),
      );
      final startNs = jsMonotonicNow();
      slot.invoke(
        InvokeExport(
          3,
          1,
          'k',
          'hang',
          '[]',
          deadlineNs: startNs + 100 * _ms,
          hardDeadlineNs: startNs + 60 * _s,
        ),
      );
      pool.hold(held: true, nowNs: jsMonotonicNow());
      await Future<void>.delayed(const Duration(milliseconds: 300));
      slot.expireOverdue();
      expect(_callsDone(events), isEmpty, reason: 'held past its 100 ms');

      // The release as a reader can see it on a weakly ordered CPU: the hold's
      // end first...
      final heldMs = _msBetween(startNs, jsMonotonicNow());
      _setWord(address, 0);
      // ...and the new total a moment later, while the slot waits to read the
      // words again.
      var confirmations = 0;
      int? firstReadNs;
      debugRunClockConfirming = (readNs) {
        confirmations++;
        firstReadNs = readNs;
        _setWord(address + 4, heldMs);
      };
      slot.expireOverdue();
      final returnedNs = jsMonotonicNow();
      expect(confirmations, 1, reason: 'the first read found it past due');
      expect(
        returnedNs - firstReadNs!,
        greaterThanOrEqualTo(_ms),
        reason: 'the second read came at least 1 ms after the first',
      );
      expect(_callsDone(events), isEmpty, reason: 'the second read saw all');
      expect(slot.isWaiting, isTrue);

      // Past its moved deadline, two reads agree, and it ends for time.
      debugRunClockConfirming = (_) => confirmations++;
      await Future<void>.delayed(const Duration(milliseconds: 150));
      slot.expireOverdue();
      expect(confirmations, 2);
      expect(_callsDone(events).single.error?.kind, JsErrorKind.timedOut);
    });
  });

  group('a clock never held (Ruling 2E-21)', () {
    test('is read once, with no wait: a SkyStream slot\'s timeouts and late '
        'calls answer at once, as before, and so do a Nuvio slot\'s until '
        'its clock is held', () async {
      var confirmations = 0;
      debugRunClockConfirming = (_) => confirmations++;
      addTearDown(() => debugRunClockConfirming = null);
      for (final kind in JsSlotKind.values) {
        final events = <JsEvent>[];
        final slot = JsSlot.open(
          OpenSlot(
            1,
            kind,
            memoryMb: 64,
            stackBytes: JsStackPolicy.maxStackBytes(),
            preferences: const {},
          ),
          emit: events.add,
          entryWords: JsEntryWords.allocate(),
        )!;
        addTearDown(() => slot.close('the test is over'));
        slot.eval(
          EvalSource(
            2,
            1,
            'k',
            _script,
            deadlineNs: jsDeadlineIn(kLoadDeadline),
          ),
        );
        final startNs = jsMonotonicNow();
        slot.invoke(
          InvokeExport(
            3,
            1,
            'k',
            'hang',
            '[]',
            deadlineNs: startNs + 50 * _ms,
            hardDeadlineNs: startNs + 60 * _s,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
        slot.expireOverdue();
        final lateNs = jsMonotonicNow();
        slot.invoke(
          InvokeExport(
            4,
            1,
            'k',
            'hang',
            '[]',
            deadlineNs: lateNs - _ms,
            hardDeadlineNs: lateNs - _ms,
          ),
        );
        expect(
          [
            for (final done in _callsDone(events))
              (done.callId, done.error?.kind),
          ],
          [(3, JsErrorKind.timedOut), (4, JsErrorKind.timedOut)],
          reason: '$kind: the timeout and the late call',
        );
        expect(confirmations, 0, reason: '$kind: no second read, no wait');
      }
    });
  });

  group('the wedge watch while a call is held (Ruling 2E-21)', () {
    test("a neighbour stuck in a channel, inside its entry, is abandoned: the "
        "held call's look checks the running entry first", () async {
      final rig = _rig(
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 300),
      );
      final a = await rig.open(_scraper('a'));
      final b = await rig.open(_scraper('b'));
      await rig.pool.evalIn(a, 'k', _script);
      await rig.pool.evalIn(b, 'k', _wedging);
      final watch = Stopwatch()..start();
      final held = _Ended(
        watch,
        rig.call(
          a,
          'k',
          'hang',
          budget: const Duration(seconds: 1),
          timeout: const Duration(seconds: 6),
        ),
      );
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      rig.bridge.holds.first(held: true);
      // b's call spins 4 s in a channel, inside its entry; its caller gives
      // up, so a's held call is the only one the pool watches.
      final gaveUp = CallScope();
      rig.leave(
        rig.pool.invoke(
          b,
          'k',
          'wedge',
          const [4000],
          priority: CallPriority.onScreen,
          scope: gaveUp,
          timeout: const Duration(seconds: 6),
          budget: const Duration(milliseconds: 500),
        ),
      );
      await rig.until(watch, 200);
      gaveUp.cancel();
      expect(await held.failure, _crashed('wedged'));
      // a's look at its 1 s plus the grace, then the confirmation: well
      // before b's spin ends.
      expect(held.at, _between(1200, 2800));
      expect(rig.pool.stats.wedges[_scraper('b')], 1, reason: 'b is blamed');
      expect(rig.reports, ['js-worker-0']);
    });

    test('a worker stuck outside every entry is abandoned: a held call\'s '
        'moved deadline keeps no other request waiting', () async {
      final rig = _rig(
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 300),
        entry: _stallingWorkerMain,
      );
      final a = await rig.open(_scraper('a'));
      final b = await rig.open(_scraper('b'));
      await rig.pool.evalIn(a, 'k', _script);
      await rig.pool.evalIn(b, 'k', _wedging);
      final watch = Stopwatch()..start();
      final held = _Ended(
        watch,
        rig.call(
          a,
          'k',
          'hang',
          budget: const Duration(seconds: 1),
          timeout: const Duration(seconds: 6),
        ),
      );
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      rig.bridge.holds.first(held: true);
      await rig.until(watch, 250);
      // b's call reaches a worker that spins 4 s in the Dart of its
      // message, outside every entry, before it reads it.
      final stalled = _Ended(
        watch,
        rig.call(
          b,
          'k',
          'stall',
          args: const [4000],
          budget: const Duration(milliseconds: 500),
          timeout: const Duration(seconds: 6),
        ),
      );
      expect(await stalled.failure, _crashed('wedged'));
      expect(await held.failure, _crashed('wedged'));
      // b's look at its 0.75 s and a's unmoved 1 s, plus the grace, then
      // the confirmation: well before the stall ends.
      expect(stalled.at, _between(1200, 2800));
      expect(rig.pool.stats.wedges, isEmpty, reason: 'nobody is blamed');
      expect(rig.reports, ['js-worker-0']);
    });
  });

  test("a held clock moves the call's deadline: a call due at 2 s, held 3 s, "
      'times out after about 5 s', () async {
    final rig = _rig();
    final slot = await rig.open(_scraper('a'));
    await rig.pool.evalIn(slot, 'k', _script);
    final watch = Stopwatch()..start();
    final call = _Ended(
      watch,
      rig.call(slot, 'k', 'hang', budget: const Duration(seconds: 2)),
    );
    await rig.eventually(() => rig.pool.stats.openCalls == 1);
    final hold = rig.bridge.holds.single;
    hold(held: true);
    await Future<void>.delayed(const Duration(seconds: 3));
    expect(call.at, isNull, reason: 'its 2 s passed while the clock was held');
    hold(held: false);
    expect(await call.failure, isA<ExtensionTimedOut>());
    expect(call.at, _between(4700, 6500));
    expect(rig.reports, isEmpty);
  });

  test('ticks carry the run clock, and stop while it is held', () async {
    final rig = _rig();
    // Before the open, so it never lags the run clock, which starts there.
    final opened = Stopwatch()..start();
    final slot = await rig.open(_scraper('a'));
    await rig.pool.evalIn(slot, 'k', _script);
    await rig.pool.evalIn(slot, 'r', _reader);
    rig.leave(rig.call(slot, 'k', 'hang'));

    // Ticks come while the call is open, every 32 ms or so, each with the run
    // time, which never runs ahead of the time since the slot opened.
    await rig.eventuallyAsync(() async => (await rig.ticks(slot)).length >= 5);
    final before = await rig.ticks(slot);
    for (var i = 1; i < before.length; i++) {
      expect(before[i], greaterThanOrEqualTo(before[i - 1]));
    }
    expect(before.last, lessThanOrEqualTo(opened.elapsedMilliseconds));

    final hold = rig.bridge.holds.single;
    hold(held: true);
    // A tick the worker had already begun lands before the hold does.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final heldAt = await rig.ticks(slot);
    await Future<void>.delayed(const Duration(seconds: 1));
    final heldLater = await rig.ticks(slot);
    expect(heldLater, heldAt, reason: 'no tick runs while the clock is held');

    hold(held: false);
    await rig.eventuallyAsync(
      () async => (await rig.ticks(slot)).length >= heldLater.length + 3,
    );
    final after = await rig.ticks(slot);
    final resumed = after[heldLater.length];
    expect(
      resumed - heldLater.last,
      lessThan(500),
      reason: 'the held second is not run time',
    );
    expect(
      after.last,
      lessThan(opened.elapsedMilliseconds - 900),
      reason: 'the run clock lags the wall clock by the time held',
    );
    expect(rig.reports, isEmpty);
  });

  test("a skyStream slot has no tick, whatever its realm defines", () async {
    final rig = _rig();
    final slot = await rig.open(
      const ExtensionId(ExtensionSystem.skystream, 'com.a'),
      kind: JsSlotKind.skyStream,
    );
    await rig.pool.evalIn(slot, 'k', _script);
    await rig.pool.evalIn(slot, 'r', _reader);
    rig.leave(rig.call(slot, 'k', 'hang'));
    await rig.eventually(() => rig.pool.stats.openCalls == 1);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(await rig.ticks(slot), isEmpty);
  });

  test("the pool's wedge watch follows a moved deadline: a held call past "
      'its first deadline is not looked at as wedged', () async {
    final rig = _rig(
      wedgeGrace: const Duration(milliseconds: 300),
      wedgeConfirmation: const Duration(milliseconds: 300),
    );
    final slot = await rig.open(_scraper('a'));
    await rig.pool.evalIn(slot, 'k', _script);
    final watch = Stopwatch()..start();
    final call = _Ended(
      watch,
      rig.call(slot, 'k', 'hang', budget: const Duration(seconds: 1)),
    );
    await rig.eventually(() => rig.pool.stats.openCalls == 1);
    final hold = rig.bridge.holds.single;
    hold(held: true);
    // Well past its first deadline, its grace and a confirmation.
    await Future<void>.delayed(const Duration(milliseconds: 2500));
    expect(call.at, isNull);
    expect(rig.pool.stats.abandonedIsolates, 0);
    expect(rig.pool.stats.wedges, isEmpty);
    hold(held: false);
    expect(await call.failure, isA<ExtensionTimedOut>());
    expect(call.at, _between(3200, 5000));
    expect(rig.pool.stats.abandonedIsolates, 0);
    expect(rig.pool.stats.wedges, isEmpty);
    expect(rig.pool.stats.workers, 1);
    expect(rig.reports, isEmpty);
  });

  group("the hard deadline, the scheduler's timeout (Ruling 2E-17)", () {
    test('a hold never let go ends the call at the timeout, in the worker '
        'too', () async {
      final rig = _rig(spy: true);
      final slot = await rig.open(_scraper('a'));
      await rig.pool.evalIn(slot, 'k', _script);
      final startNs = jsMonotonicNow();
      final watch = Stopwatch()..start();
      final call = _Ended(
        watch,
        rig.call(
          slot,
          'k',
          'hang',
          budget: const Duration(seconds: 1),
          timeout: const Duration(seconds: 2),
        ),
      );
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      rig.bridge.holds.single(held: true);
      expect(await call.failure, isA<ExtensionTimedOut>());
      expect(call.at, _between(1900, 2700));
      // The worker gave up on it at the same instant: nothing of the call
      // outlives the backstop, though the clock is still held.
      await rig.eventually(() => rig.callsDone.isNotEmpty);
      final (_, kind, atNs) = rig.callsDone.single;
      expect(kind, JsErrorKind.timedOut.name);
      expect(_msBetween(startNs, atNs), _between(1900, 2700));
    });

    test(
      'a budget above the timeout is cut to it, in the worker too',
      () async {
        final rig = _rig(spy: true);
        final slot = await rig.open(_scraper('a'));
        await rig.pool.evalIn(slot, 'k', _script);
        final startNs = jsMonotonicNow();
        await expectLater(
          rig.call(
            slot,
            'k',
            'hang',
            budget: const Duration(seconds: 5),
            timeout: const Duration(seconds: 1),
          ),
          throwsA(isA<ExtensionTimedOut>()),
        );
        await rig.eventually(() => rig.callsDone.isNotEmpty);
        final (_, kind, atNs) = rig.callsDone.single;
        expect(kind, JsErrorKind.timedOut.name);
        expect(_msBetween(startNs, atNs), _between(900, 1700));
      },
    );
  });

  group("a neighbour's long entry on the same worker", () {
    test('a hold taken while it runs still saves the call: the worker sees it '
        'at its next deadline check', () async {
      final rig = _rig();
      final a = await rig.open(_scraper('a'));
      final b = await rig.open(_scraper('b'));
      await rig.pool.evalIn(a, 'k', _script);
      await rig.pool.evalIn(b, 'k', _spinner);
      final watch = Stopwatch()..start();
      final call = _Ended(
        watch,
        rig.call(a, 'k', 'hang', budget: const Duration(seconds: 1)),
      );
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      await rig.until(watch, 300);
      // b's entry: 1.5 s of busy JS, which keeps the worker from every
      // message and every tick of its pump.
      final spun = rig.call(b, 'k', 'spin', args: const [1500]);
      await rig.until(watch, 600);
      final hold = rig.bridge.holds.first;
      hold(held: true);
      final heldAt = watch.elapsedMilliseconds;
      expect(await spun, 'spun');
      await rig.until(watch, 3000);
      expect(call.at, isNull, reason: 'a held at ${heldAt}ms, inside its 1 s');
      hold(held: false);
      expect(await call.failure, isA<ExtensionTimedOut>());
      // It had about 1 s - 0.6 s left when the hold began.
      expect(call.at, _between(3200, 4100));
      expect(rig.reports, isEmpty);
    });

    test('a release that comes while it runs is counted alike on both sides: '
        'the worker is not abandoned', () async {
      final rig = _rig(
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 300),
      );
      final a = await rig.open(_scraper('a'));
      final b = await rig.open(_scraper('b'));
      await rig.pool.evalIn(a, 'k', _script);
      await rig.pool.evalIn(b, 'k', _spinner);
      final watch = Stopwatch()..start();
      final call = _Ended(
        watch,
        rig.call(a, 'k', 'hang', budget: const Duration(seconds: 2)),
      );
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      final hold = rig.bridge.holds.first;
      await rig.until(watch, 100);
      hold(held: true);
      await rig.until(watch, 500);
      final spun = rig.call(b, 'k', 'spin', args: const [1500]);
      await rig.until(watch, 700);
      hold(held: false);
      expect(await spun, 'spun');
      expect(await call.failure, isA<ExtensionTimedOut>());
      // Its 2 s, and the 0.6 s held: the worker read the release from the
      // words, not from a message queued behind b's entry.
      expect(call.at, _between(2400, 3300));
      expect(rig.pool.stats.abandonedIsolates, 0);
      expect(rig.pool.stats.wedges, isEmpty);
      expect(rig.pool.stats.workers, 1);
      expect(rig.reports, isEmpty);
    });
  });

  group('holds through the pool', () {
    test('they nest: the clock runs again only when the last one is let '
        'go', () async {
      final rig = _rig();
      final slot = await rig.open(_scraper('a'));
      await rig.pool.evalIn(slot, 'k', _script);
      await rig.pool.evalIn(slot, 'r', _reader);
      final watch = Stopwatch()..start();
      final call = _Ended(
        watch,
        rig.call(slot, 'k', 'hang', budget: const Duration(seconds: 1)),
      );
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      final hold = rig.bridge.holds.single;
      await rig.until(watch, 100);
      hold(held: true);
      await rig.until(watch, 400);
      hold(held: true);
      await rig.until(watch, 1500);
      hold(held: false);
      final ticks = await rig.ticks(slot);
      await rig.until(watch, 2500);
      expect(call.at, isNull, reason: 'one hold is still taken');
      expect(await rig.ticks(slot), ticks, reason: 'and no tick runs');
      hold(held: false);
      expect(await call.failure, isA<ExtensionTimedOut>());
      // Held from 0.1 s to 2.5 s: its 1 s ends at about 3.4 s.
      expect(call.at, _between(3200, 4100));
    });

    test('a call answered while its slot is held is answered, and a hold '
        'moves only the calls it covers', () async {
      final rig = _rig();
      final slot = await rig.open(_scraper('a'));
      await rig.pool.evalIn(slot, 'k', _script);
      final watch = Stopwatch()..start();
      final fetched = _Ended(
        watch,
        rig.call(slot, 'k', 'fetchOnce', budget: const Duration(seconds: 1)),
      );
      await rig.eventually(() => rig.bridge.fetches.isNotEmpty);
      final hold = rig.bridge.holds.single;
      await rig.until(watch, 100);
      hold(held: true);
      await rig.until(watch, 1500);
      // Past its first deadline, while held: its answer comes now.
      rig.bridge.fetches.removeAt(0)();
      expect(await fetched.value, 'fetched');

      // A call that starts while the slot is held has its whole budget
      // after the release...
      final hung = _Ended(
        watch,
        rig.call(slot, 'k', 'hang', budget: const Duration(seconds: 1)),
      );
      await rig.until(watch, 2500);
      expect(hung.at, isNull);
      hold(held: false);
      expect(await hung.failure, isA<ExtensionTimedOut>());
      expect(hung.at, _between(3300, 4100));

      // ...and one after the release has its budget and no more.
      final after = Stopwatch()..start();
      await expectLater(
        rig.call(slot, 'k', 'hang', budget: const Duration(seconds: 1)),
        throwsA(isA<ExtensionTimedOut>()),
      );
      expect(after.elapsedMilliseconds, _between(900, 1700));
      expect(rig.reports, isEmpty);
    });

    test('two calls on a held slot each move by the time held while they '
        'are open', () async {
      final rig = _rig();
      final slot = await rig.open(_scraper('a'));
      await rig.pool.evalIn(slot, 'k', _script);
      await rig.pool.evalIn(slot, 'b', _second);
      final watch = Stopwatch()..start();
      final first = _Ended(
        watch,
        rig.call(slot, 'k', 'hang', budget: const Duration(seconds: 1)),
      );
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      final hold = rig.bridge.holds.single;
      await rig.until(watch, 100);
      hold(held: true);
      await rig.until(watch, 1100);
      final second = _Ended(
        watch,
        rig.call(slot, 'b', 'hang', budget: const Duration(seconds: 1)),
      );
      await rig.eventually(() => rig.pool.stats.openCalls == 2);
      await rig.until(watch, 2100);
      expect(first.at, isNull);
      expect(second.at, isNull);
      hold(held: false);
      expect(await first.failure, isA<ExtensionTimedOut>());
      expect(await second.failure, isA<ExtensionTimedOut>());
      // The first: 1 s, and 2 s held. The second: started at 1.1 s, 1 s held.
      expect(first.at, _between(2800, 3600));
      expect(second.at, _between(2900, 3700));
      expect(rig.reports, isEmpty);
    });
  });

  test('a call that runs out of memory while its clock is held is sent once: '
      'it fails ExtensionOutOfMemory, and no held time is carried to another '
      'attempt (Ruling 2E-81)', () async {
    final rig = _rig();
    final slot = await rig.open(_scraper('a'));
    await rig.pool.evalIn(slot, 'k', _outOfMemoryAfterFetch);
    final watch = Stopwatch()..start();
    final call = _Ended(
      watch,
      rig.call(slot, 'k', 'grow', budget: const Duration(seconds: 1)),
    );
    await rig.eventually(() => rig.bridge.fetches.isNotEmpty);
    final hold = rig.bridge.holds.single;
    hold(held: true);
    // Past the call's first deadline, held: then it runs out of memory.
    await rig.until(watch, 1500);
    rig.bridge.fetches.removeAt(0)();
    expect(
      await call.failure,
      isA<ExtensionOutOfMemory>().having((f) => f.limitMb, 'limitMb', 96),
    );
    hold(held: false);
    expect(await rig.call(slot, 'k', 'attempts'), 1);
    expect(slot.debugMemoryMb, 96, reason: 'nothing raised in place');
    expect(rig.reports, isEmpty);
  });

  test('a run per slot leaves nothing behind: the pool keeps the run clock '
      'words of open slots only', () async {
    final rig = _rig();
    final keep = await rig.open(_scraper('keep'));
    for (var i = 0; i < 20; i++) {
      final slot = await rig.open(_scraper('run$i'));
      await rig.pool.evalIn(slot, 'k', _script);
      rig.bridge.holds.last(held: true);
      await rig.pool.closeSlot(slot);
    }
    expect(rig.pool.debugRunClockRecords, 1);
    expect(keep.debugRunClockAddress, isNotNull);
  });

  test('a hold for a closed slot is ignored: its words stay as they were, '
      'and the slot beside it runs on', () async {
    final rig = _rig();
    final a = await rig.open(_scraper('a'));
    final b = await rig.open(_scraper('b'));
    await rig.pool.evalIn(b, 'k', _script);
    await rig.pool.evalIn(b, 'r', _reader);
    final address = a.debugRunClockAddress!;
    final holdA = rig.bridge.holds.first;
    // An open slot's words are the pool's to write.
    holdA(held: true);
    expect(_word(address), isNot(0), reason: 'heldSinceMs');
    holdA(held: false);
    expect(_word(address), 0);
    final total = _word(address + 4);
    await rig.pool.closeSlot(a);
    holdA(held: true);
    holdA(held: true);
    expect(_word(address), 0, reason: 'nothing written for a closed slot');
    expect(_word(address + 4), total);
    // b's clock runs on: its ticks come, and its call times out on time.
    final watch = Stopwatch()..start();
    final call = _Ended(
      watch,
      rig.call(b, 'k', 'hang', budget: const Duration(seconds: 1)),
    );
    await rig.eventuallyAsync(() async => (await rig.ticks(b)).isNotEmpty);
    expect(await call.failure, isA<ExtensionTimedOut>());
    expect(call.at, lessThan(const Duration(milliseconds: 2500)));
    expect(rig.pool.stats.workers, 1);
    expect(rig.reports, isEmpty);
  });
}

const _ms = 1000 * 1000;
const _s = 1000 * _ms;

/// The 32-bit word at [address].
int _word(int address) => Pointer<Int32>.fromAddress(address).value;

/// Writes [value] into the 32-bit word at [address].
void _setWord(int address, int value) =>
    Pointer<Int32>.fromAddress(address).value = value;

/// The calls a slot answered, of [events].
List<CallDone> _callsDone(List<JsEvent> events) =>
    events.whereType<CallDone>().toList();

/// An [ExtensionCrashed] whose text names [what], as `wedged`.
Matcher _crashed(String what) => isA<ExtensionCrashed>().having(
  (failure) => failure.message,
  'message',
  endsWith(': $what'),
);

/// The whole milliseconds from [fromNs] to [toNs].
int _msBetween(int fromNs, int toNs) => (toNs - fromNs) ~/ _ms;

/// A [Duration] or a number of milliseconds within [low, high] ms.
Matcher _between(int low, int high) => predicate<Object?>((value) {
  final ms = switch (value) {
    final Duration duration => duration.inMilliseconds,
    final int ms => ms,
    _ => null,
  };
  return ms != null && ms >= low && ms <= high;
}, 'between $low ms and $high ms');

/// A scraper's namespace `k`: a call that never settles, one that answers at
/// once, one that waits for a fetch, and the ticks it sees, recorded in place
/// of the kind's no-op.
const _script = r'''
globalThis.__nuvio_tick = function (ms) {
  (globalThis.ticks = globalThis.ticks || []).push(ms);
};
globalThis.k = {
  hang: function (cb) { return new Promise(function () {}); },
  fetchOnce: function (cb) {
    return new Promise(function (resolve) {
      globalThis.__nuvio_settle = function (id, value, error) {
        resolve(error || 'fetched');
      };
      sendMessage('nuvio_fetch', JSON.stringify({ id: 'f1' }));
    });
  }
};
''';

/// A second namespace, `b`, with a call that never settles.
const _second = r'''
globalThis.b = {
  hang: function (cb) { return new Promise(function () {}); }
};
''';

/// Namespace `r`, which reads what `k` leaves while `k`'s call is open.
const _reader = r'''
globalThis.r = {
  ticks: function (cb) { cb(globalThis.ticks || []); }
};
''';

/// A neighbour's namespace `k`: a call that spins in a channel's Dart, inside
/// its entry, for the milliseconds it is given, and one that never settles,
/// for the stalling worker to hold its message.
const _wedging = r'''
globalThis.k = {
  wedge: function (ms, cb) {
    cb(sendMessage('test_spin', JSON.stringify({ ms: ms })));
  },
  stall: function (ms, cb) { return new Promise(function () {}); }
};
''';

/// A neighbour's namespace `k`: an entry of busy JS for the milliseconds it
/// is given.
const _spinner = r'''
globalThis.k = {
  spin: function (ms, cb) {
    var end = Date.now() + ms;
    while (Date.now() < end) {}
    cb('spun');
  }
};
''';

/// Namespace `k`, whose `grow` waits for a fetch and then runs out of memory
/// at a slot's floor (96 MB), and `attempts`, how often `grow` ran.
const _outOfMemoryAfterFetch = r'''
globalThis.k = {
  grow: function (cb) {
    globalThis.attempts = (globalThis.attempts || 0) + 1;
    return new Promise(function (resolve, reject) {
      globalThis.__nuvio_settle = function () {
        try {
          globalThis.big = new Uint8Array(128 * 1024 * 1024);
          resolve('no out of memory');
        } catch (e) {
          reject(e);
        }
      };
      sendMessage('nuvio_fetch', JSON.stringify({ id: 'f1' }));
    });
  },
  attempts: function (cb) { cb(globalThis.attempts || 0); }
};
''';

ExtensionId _scraper(String name) => ExtensionId(
  ExtensionSystem.nuvio,
  'https://repo.invalid/manifest.json/$name',
);

/// A call's outcome, and when it came on [watch].
final class _Ended {
  _Ended(Stopwatch watch, Future<Object?> call) {
    final done = call.then<(Object?, Object?)>(
      (value) => (value, null),
      onError: (Object error) => (null, error),
    );
    _done = done.whenComplete(() => at = watch.elapsed);
  }

  late final Future<(Object?, Object?)> _done;

  /// When it ended, or null while it runs.
  Duration? at;

  Future<Object?> get value async => (await _done).$1;
  Future<Object?> get failure async => (await _done).$2;
}

_Rig _rig({
  Duration wedgeGrace = const Duration(seconds: 10),
  Duration wedgeConfirmation = const Duration(seconds: 2),
  bool spy = false,
  void Function(SendPort events) entry = _testWorkerMain,
}) {
  final rig = _Rig(
    wedgeGrace: wedgeGrace,
    wedgeConfirmation: wedgeConfirmation,
    spy: spy,
    entry: entry,
  );
  addTearDown(rig.close);
  return rig;
}

final class _Rig {
  _Rig({
    required Duration wedgeGrace,
    required Duration wedgeConfirmation,
    required this.spy,
    required this.entry,
  }) : scheduler = LaneScheduler(
         limits: const LaneLimits(js: 4, cloudstream: 1, http: 4),
       ) {
    bridge = _HoldingBridge(
      http: _NoHttp(),
      clearance: _NoClearance(),
      data: ExtensionDataStore(_db),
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
      clock: const Clock(),
      spawnWorker: _spawn,
      wedgeGrace: wedgeGrace,
      wedgeConfirmation: wedgeConfirmation,
    );
    _spied.listen((message) {
      callsDone.add(message! as (int, String?, int));
    });
  }

  /// Whether each worker reports the calls it answers.
  final bool spy;

  /// Each worker's entry, when it does not [spy].
  final void Function(SendPort events) entry;
  final _db = AppDatabase.memory();
  final LaneScheduler scheduler;
  late final _HoldingBridge bridge;
  late final JsPool pool;
  final reports = <String>[];

  /// With [spy], each call the worker answers: its id, its error's kind or
  /// null, and when, on `jsMonotonicNow`'s clock.
  final callsDone = <(int, String?, int)>[];
  final _spied = ReceivePort();

  Future<Isolate> _spawn(
    SendPort events, {
    required SendPort onExit,
    required SendPort onError,
    required String debugName,
  }) => spy
      ? Isolate.spawn(
          _spyingWorkerMain,
          (events, _spied.sendPort),
          onExit: onExit,
          onError: onError,
          errorsAreFatal: true,
          debugName: debugName,
        )
      : Isolate.spawn(
          entry,
          events,
          onExit: onExit,
          onError: onError,
          errorsAreFatal: true,
          debugName: debugName,
        );

  Future<JsSlotRef> open(
    ExtensionId owner, {
    JsSlotKind kind = JsSlotKind.nuvio,
  }) => pool.openSlot(owner, kind, preferences: const {});

  /// Calls [export] of [namespace] in [slot]: [budget] on its run clock, and
  /// [timeout], the scheduler's, well past it unless given: the backstop
  /// (Ruling 2E-3).
  Future<Object?> call(
    JsSlotRef slot,
    String namespace,
    String export, {
    List<Object?> args = const [],
    Duration budget = const Duration(seconds: 30),
    Duration timeout = const Duration(seconds: 60),
  }) => pool.invoke(
    slot,
    namespace,
    export,
    args,
    priority: CallPriority.onScreen,
    scope: CallScope(),
    timeout: timeout,
    budget: budget,
  );

  /// Lets [call] run on with no one waiting for it.
  void leave(Future<Object?> call) =>
      unawaited(call.then<void>((_) {}, onError: (Object _) {}));

  /// The run times `__nuvio_tick` was given in [slot], through namespace `r`.
  Future<List<int>> ticks(JsSlotRef slot) async => [
    for (final tick in await call(slot, 'r', 'ticks') as List<Object?>)
      tick! as int,
  ];

  /// Waits until [watch] reads [ms] milliseconds.
  Future<void> until(Stopwatch watch, int ms) async {
    final left = ms - watch.elapsedMilliseconds;
    if (left > 0) await Future<void>.delayed(Duration(milliseconds: left));
  }

  Future<void> eventually(
    bool Function() done, {
    Duration within = const Duration(seconds: 10),
  }) => eventuallyAsync(() async => done(), within: within);

  Future<void> eventuallyAsync(
    Future<bool> Function() done, {
    Duration within = const Duration(seconds: 10),
  }) async {
    final watch = Stopwatch()..start();
    while (!await done()) {
      if (watch.elapsed > within) fail('it never happened');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  Future<void> close() async {
    await pool.close();
    await scheduler.close();
    await _db.close();
    _spied.close();
  }
}

/// The real bridge, keeping the `holdClock` of each slot it attaches, in
/// order: what a bridge slot calls around a bot check. A `nuvio_fetch` that
/// waits for an answer is held back in [fetches], answered when the test
/// runs it.
final class _HoldingBridge extends MainBridge {
  _HoldingBridge({
    required super.http,
    required super.clearance,
    required super.data,
  });

  final holds = <void Function({required bool held})>[];

  /// The answers to the held-back fetches, in order.
  final fetches = <void Function()>[];

  @override
  BridgeSlot attach(
    ExtensionId owner, {
    required JsSlotKind kind,
    required Map<String, String> preferences,
    required void Function(BridgeReply reply) reply,
    required void Function({required bool held}) holdClock,
  }) {
    holds.add(holdClock);
    return _FetchesHeldBack(
      super.attach(
        owner,
        kind: kind,
        preferences: preferences,
        reply: reply,
        holdClock: holdClock,
      ),
      this,
      reply,
    );
  }
}

/// [_slot], whose `nuvio_fetch` calls wait in its bridge's `fetches`.
final class _FetchesHeldBack implements BridgeSlot {
  _FetchesHeldBack(this._slot, this._bridge, this._reply);

  final BridgeSlot _slot;
  final _HoldingBridge _bridge;
  final void Function(BridgeReply reply) _reply;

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
    if (call.channel != 'nuvio_fetch') return _slot.handle(call);
    _bridge.fetches.add(
      () => _reply(BridgeReply(call.bridgeId, value: const {'status': 200})),
    );
    return Future.value();
  }

  @override
  void close() => _slot.close();
}

void _testWorkerMain(SendPort events) {
  debugExtraChannels = _testChannels();
  jsWorkerMain(events);
}

/// The channels every test worker gives a script: `test_spin` spins in Dart
/// for the milliseconds it is given, inside the entry that calls it, where no
/// deadline reaches it: a wedge (Ruling 2D-29).
Map<String, Object? Function(Object? args)> _testChannels() => {
  'test_spin': (args) {
    final ms = (args! as Map<Object?, Object?>)['ms']! as int;
    final watch = Stopwatch()..start();
    while (watch.elapsedMilliseconds < ms) {}
    return 'spun';
  },
};

/// [jsWorkerMain] behind a port that, when the pool sends a call of the
/// export `stall`, spins first for the milliseconds it carries: the worker's
/// own Dart, outside every entry, where no deadline reaches it.
void _stallingWorkerMain(SendPort events) {
  debugExtraChannels = _testChannels();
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
    if (message is InvokeExport && message.export == 'stall') {
      final ms = (jsonDecode(message.argsJson) as List<Object?>).first! as int;
      final watch = Stopwatch()..start();
      while (watch.elapsedMilliseconds < ms) {}
    }
    worker?.send(message);
    if (message is Shutdown) {
      fromPool.close();
      fromWorker.close();
    }
  });
  jsWorkerMain(fromWorker.sendPort);
}

/// [jsWorkerMain] behind a port that sends the test each call the worker
/// answers: its id, its error's kind or null, and when.
void _spyingWorkerMain((SendPort, SendPort) ports) {
  final (events, spied) = ports;
  debugExtraChannels = _testChannels();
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
    if (message is CallDone) {
      spied.send((message.callId, message.error?.kind.name, jsMonotonicNow()));
    }
    events.send(message);
  });
  fromPool.listen((message) {
    worker?.send(message);
    if (message is Shutdown) {
      fromPool.close();
      fromWorker.close();
    }
  });
  jsWorkerMain(fromWorker.sendPort);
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
