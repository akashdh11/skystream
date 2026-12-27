// Memory (plan 2D-10, Ruling 2D-7): a plugin that runs out of memory runs once
// more after its slot's limit is raised, and then fails with a clear error and
// a failure row. Each test runs real worker isolates on the host QuickJS
// library, which tool/check.sh points LIBQUICKJSC_TEST_PATH at, under a small
// policy: a slot starts at 16 MB and may be raised to 32 MB. Synthetic plugins
// hold typed arrays to reach a size. A worker's requests reach the test through
// a port of their own, so a test sees each raise and each attempt.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:flutter_js_ng/quickjs/quickjs_runtime2.dart'
    show QuickJsRuntime2;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';

/// The brief's small policy: start at 16 MB, raise to at most 32 MB.
const _small = JsMemoryPolicy(startMb: 16, safeMaxMb: 32);

void main() {
  group('what fails for memory (Ruling 2D-7)', () {
    test('QuickJS running out, or a script error at 90% of the limit or more; '
        'never a timeout or a kill', () {
      const limitMb = 10;
      const limit = limitMb * 1024 * 1024;
      // Exactly 9 MiB: 90% of 10 MiB is a whole number of bytes.
      const ninety = limit * 9 ~/ 10;
      for (final (kind, usedBytes, expected) in <(JsErrorKind, int?, bool)>[
        (JsErrorKind.outOfMemory, 0, true),
        (JsErrorKind.outOfMemory, null, true),
        (JsErrorKind.script, limit * 899 ~/ 1000, false),
        (JsErrorKind.script, ninety - 1, false),
        (JsErrorKind.script, ninety, true),
        (JsErrorKind.script, limit, true),
        (JsErrorKind.script, null, false),
        (JsErrorKind.timedOut, limit, false),
        (JsErrorKind.timedOut, null, false),
        (JsErrorKind.killed, limit, false),
        (JsErrorKind.killed, null, false),
      ]) {
        expect(
          JsPool.isMemoryFailure(
            JsCallError(kind, 'what QuickJS said', usedBytes: usedBytes),
            limitMb,
          ),
          expected,
          reason: '${kind.name} at $usedBytes of $limit bytes',
        );
      }
      // The limit is the attempt's own: 9 MiB is under 90% of 11 MiB.
      expect(
        JsPool.isMemoryFailure(
          const JsCallError(JsErrorKind.script, 'x', usedBytes: ninety),
          limitMb + 1,
        ),
        isFalse,
      );
    });
  });

  group('a call that runs out of memory (Ruling 2D-7)', () {
    test('a plugin that needs 24 MB succeeds on the retry, and another '
        "slot's limit is unchanged", () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      expect(rig.pool.stats.slotsPerWorker, [2], reason: 'one worker for both');
      expect(await rig.call(a, 'need', args: [24]), 24);
      expect(await rig.attempts(a, 'need'), 2, reason: 'it ran once more');
      // One RaiseLimit, to a's runtime alone, between the two attempts.
      final raise = rig.raises.single;
      expect(raise.memoryMb, 32);
      final needs = rig.invokes('need');
      expect(needs, hasLength(2));
      expect(needs.map((attempt) => attempt.slotId).toSet(), {raise.slotId});
      expect(
        rig.sent.indexOf(raise),
        allOf(
          greaterThan(rig.sent.indexOf(needs[0])),
          lessThan(rig.sent.indexOf(needs[1])),
        ),
      );
      expect(a.debugMemoryMb, 32);
      expect(b.debugMemoryMb, 16);
      // What each runtime holds now: 24 MB fit in a's, and not in b's.
      expect(await rig.call(a, 'probe', args: [24]), isTrue);
      expect(await rig.call(b, 'probe', args: [24]), isFalse);
      expect(await rig.call(b, 'probe', args: [8]), isTrue);
      // The raised limit stays with a: its next such call runs once.
      expect(await rig.call(a, 'need', args: [24]), 24);
      expect(await rig.attempts(a, 'need'), 3);
      expect(rig.raises, hasLength(1));
      expect(await rig.rows(), isEmpty, reason: 'nothing failed');
      expect(rig.reports, isEmpty);
      expect(rig.pool.stats.abandonedIsolates, 0);
    });

    test('one that needs 64 MB fails ExtensionTooLarge, with a failure '
        'row', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      final failure = await _failureOf(rig.call(a, 'need', args: [64]));
      expect(failure, _tooLarge(neededMb: 64, safeMaxMb: 32));
      expect(await rig.attempts(a, 'need'), 2);
      expect(rig.raises.single.memoryMb, 32);
      final row = await rig.onlyRow();
      expect(row.id, _id('com.a'));
      expect(row.kind, ExtensionFailureKinds.load);
      expect(row.message, storedLoadFailure(failure));
      // Long enough for a second write to show.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect((await rig.onlyRow()).attempts, 1, reason: 'one row write');
      // The slot serves on, at its raised limit.
      expect(a.debugMemoryMb, 32);
      expect(await rig.call(a, 'echo', args: ['on']), 'com_a:on');
    });

    test('one in a slot already at the maximum fails ExtensionOutOfMemory at '
        'once: nothing is raised, and nothing runs again', () async {
      final rig = _rig(
        memory: const JsMemoryPolicy(startMb: 32, safeMaxMb: 32),
      );
      final a = await rig.load('com.a');
      final failure = await _failureOf(rig.call(a, 'need', args: [64]));
      expect(failure, _outOfMemory(32));
      expect(await rig.attempts(a, 'need'), 1);
      expect(rig.raises, isEmpty);
      final row = await rig.onlyRow();
      expect(row.kind, ExtensionFailureKinds.load);
      expect(row.message, storedLoadFailure(failure));
    });

    test('a slot that an earlier retry raised to the maximum fails its next '
        'out-of-memory call ExtensionOutOfMemory at once', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      expect(await rig.call(a, 'need', args: [24]), 24);
      final failure = await _failureOf(rig.call(a, 'need', args: [64]));
      expect(failure, _outOfMemory(32));
      expect(
        await rig.attempts(a, 'need'),
        3,
        reason: 'two for the first call, and one for the second',
      );
      expect(rig.raises, hasLength(1));
      expect((await rig.onlyRow()).message, storedLoadFailure(failure));
    });

    test('a call that needs more than one raise climbs to it within the one '
        'call (Ruling 2D-39)', () async {
      final rig = _rig(
        memory: const JsMemoryPolicy(startMb: 16, safeMaxMb: 64),
      );
      final a = await rig.load('com.a');
      expect(await rig.call(a, 'need', args: [40]), 40);
      expect(await rig.attempts(a, 'need'), 3, reason: 'at 16, 32 and 64 MB');
      expect(rig.raises.map((raise) => raise.memoryMb), [32, 64]);
      expect(a.debugMemoryMb, 64);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await rig.rows(), isEmpty, reason: 'nothing failed');
    });

    test('a climb that fails at the safe maximum fails ExtensionTooLarge, with '
        'one failure row (Ruling 2D-39)', () async {
      final rig = _rig(
        memory: const JsMemoryPolicy(startMb: 16, safeMaxMb: 64),
      );
      final a = await rig.load('com.a');
      final failure = await _failureOf(rig.call(a, 'need', args: [100]));
      expect(failure, _tooLarge(neededMb: 128, safeMaxMb: 64));
      expect(await rig.attempts(a, 'need'), 3);
      expect(rig.raises.map((raise) => raise.memoryMb), [32, 64]);
      expect((await rig.onlyRow()).message, storedLoadFailure(failure));
      // Long enough for a second write to show.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect((await rig.onlyRow()).attempts, 1, reason: 'one row write');
    });

    test('a safe maximum that is no doubling caps the climb: 16, 32, then '
        '40 MB', () async {
      final rig = _rig(
        memory: const JsMemoryPolicy(startMb: 16, safeMaxMb: 40),
      );
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      expect(await rig.call(a, 'need', args: [36]), 36);
      expect(await rig.attempts(a, 'need'), 3);
      expect(rig.raises.map((raise) => raise.memoryMb), [32, 40]);
      expect(a.debugMemoryMb, 40);
      final failure = await _failureOf(rig.call(b, 'need', args: [64]));
      expect(failure, _tooLarge(neededMb: 80, safeMaxMb: 40));
      expect(await rig.attempts(b, 'need'), 3);
      expect(b.debugMemoryMb, 40);
    });

    test('a plugin that catches its own out of memory and fails with usage '
        'over 90% is treated as out of memory', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      // It fails in its own words, a script error, holding 15 of its 16 MB.
      expect(await rig.call(a, 'catchOwn', args: [24]), 24);
      expect(await rig.attempts(a, 'catchOwn'), 2);
      expect(rig.raises.single.memoryMb, 32);
      // Its retry is judged by the same rule: at the maximum, too large.
      final failure = await _failureOf(rig.call(b, 'catchOwn', args: [64]));
      expect(failure, _tooLarge(neededMb: 64, safeMaxMb: 32));
      expect(await rig.attempts(b, 'catchOwn'), 2);
      expect((await rig.onlyRow()).id, _id('com.b'));
    });

    test('a script error well under the limit is not retried', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      // At about 1% of its limit, and at about half of it.
      for (final (mb, tries) in [(0, 1), (8, 2)]) {
        final failure = await _failureOf(rig.call(a, 'bad', args: [mb]));
        expect(
          failure,
          isA<ExtensionFailed>().having(
            (failed) => failed.message,
            'message',
            contains('TypeError'),
          ),
        );
        expect(await rig.attempts(a, 'bad'), tries);
      }
      expect(rig.raises, isEmpty);
      expect(a.debugMemoryMb, 16);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await rig.rows(), isEmpty, reason: 'a row is for memory only');
    });
  });

  group('the retry (Ruling 2D-7)', () {
    test('a retry that fails some other way fails as that: no row', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      final failure = await _failureOf(rig.call(a, 'oomThenBad'));
      expect(
        failure,
        isA<ExtensionFailed>().having(
          (failed) => failed.message,
          'message',
          contains('TypeError'),
        ),
      );
      expect(await rig.attempts(a, 'oomThenBad'), 2);
      expect(rig.raises.single.memoryMb, 32);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await rig.rows(), isEmpty);
    });

    test('the 90% rule can take a script error near the limit for memory: '
        'it costs one retry and a raised limit, and the caller sees the '
        "plugin's own error", () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      // 15 MB is over 90% of 16 MB, and under half of 32 MB.
      final failure = await _failureOf(rig.call(a, 'bad', args: [15]));
      expect(
        failure,
        isA<ExtensionFailed>().having(
          (failed) => failed.message,
          'message',
          contains('TypeError'),
        ),
      );
      expect(await rig.attempts(a, 'bad'), 2);
      expect(rig.raises.single.memoryMb, 32);
      expect(a.debugMemoryMb, 32);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await rig.rows(), isEmpty);
    });

    test("a climb stays inside its call's deadline (Ruling 2D-30): every "
        'attempt carries the same instant, the deadline cuts the climb, and '
        'nothing is taken for a wedge or written as a row', () async {
      final rig = _rig(
        memory: const JsMemoryPolicy(startMb: 16, safeMaxMb: 64),
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 300),
      );
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      // Each attempt spins 100 ms, then needs 48 MB: it fails for memory at
      // 16 MB at about 100 ms and at 32 MB at about 200 ms, fits at 64 MB,
      // and then spins until the deadline cuts it. The third request is sent
      // by about 200 ms, so it has about 800 ms of headroom before the cut.
      final failure = await _failureOf(
        rig.call(
          a,
          'late',
          args: [100, 48],
          timeout: const Duration(seconds: 1),
        ),
      );
      expect(
        failure,
        isA<ExtensionTimedOut>().having(
          (timedOut) => timedOut.after,
          'after',
          const Duration(seconds: 1),
        ),
      );
      final attempts = rig.invokes('late');
      expect(attempts, hasLength(3));
      expect(
        attempts.map((attempt) => attempt.deadlineNs),
        everyElement(attempts.first.deadlineNs),
        reason: 'an attempt had a deadline of its own',
      );
      expect(rig.raises.map((raise) => raise.memoryMb), [32, 64]);
      expect(await rig.call(b, 'echo', args: ['b']), 'com_b:b');
      // Past the deadline, the grace and two confirmations: no wedge, and
      // no row, since the climb ended in a timeout.
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(rig.reports, isEmpty);
      expect(rig.pool.stats.abandonedIsolates, 0);
      expect(rig.spawned, ['js-worker-0']);
      expect(await rig.rows(), isEmpty);
      expect(await rig.call(a, 'echo', args: ['a']), 'com_a:a');
    });

    test("a caller's cancel during a retry ends the call at once: the retry is "
        'cancelled in the worker, and no row is written', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      final scope = CallScope();
      // It runs out of memory once, and then waits forever.
      final call = rig.call(a, 'oomThenHang', scope: scope);
      await rig.eventually(() => rig.invokes('oomThenHang').length == 2);
      await rig.eventually(() => rig.pool.stats.openCalls == 1);
      scope.cancel();
      expect(await _failureOf(call), isA<ExtensionCancelled>());
      final retry = rig.invokes('oomThenHang').last;
      await rig.eventually(() => rig.cancels.isNotEmpty);
      expect(rig.cancels.single.callId, retry.callId);
      expect(rig.raises.single.memoryMb, 32);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await rig.rows(), isEmpty);
    });

    test('two namespaces of one slot that run out of memory at once raise its '
        'limit once', () async {
      final rig = _rig(
        memory: const JsMemoryPolicy(startMb: 16, safeMaxMb: 64),
      );
      final xy = await rig.load('com.xy', namespaces: ['x', 'y']);
      final answers = await Future.wait([
        rig.call(xy, 'need', args: [20], namespace: 'x'),
        rig.call(xy, 'need', args: [20], namespace: 'y'),
      ]);
      expect(answers, [20, 20]);
      expect(await rig.attempts(xy, 'need', namespace: 'x'), 2);
      expect(
        await rig.attempts(xy, 'need', namespace: 'y'),
        2,
        reason: 'both ran at 16 MB first',
      );
      expect(rig.raises.map((raise) => raise.memoryMb), [32]);
      expect(xy.debugMemoryMb, 32);
      // 40 MB would fit had the second failure raised it again, to 64 MB.
      expect(await rig.call(xy, 'probe', args: [40], namespace: 'x'), isFalse);
    });

    test('two namespaces of one slot that climb at once raise its limit once '
        'a step (Ruling 2D-39)', () async {
      final rig = _rig(
        memory: const JsMemoryPolicy(startMb: 16, safeMaxMb: 128),
      );
      final xy = await rig.load('com.xy', namespaces: ['x', 'y']);
      final answers = await Future.wait([
        rig.call(xy, 'need', args: [40], namespace: 'x'),
        rig.call(xy, 'need', args: [40], namespace: 'y'),
      ]);
      expect(answers, [40, 40]);
      expect(await rig.attempts(xy, 'need', namespace: 'x'), 3);
      expect(
        await rig.attempts(xy, 'need', namespace: 'y'),
        3,
        reason: 'both ran at 16 MB, then at 32 MB',
      );
      expect(rig.raises.map((raise) => raise.memoryMb), [32, 64]);
      expect(xy.debugMemoryMb, 64);
      // 100 MB would fit had a step been taken twice, up to 128 MB.
      expect(await rig.call(xy, 'probe', args: [100], namespace: 'x'), isFalse);
    });

    test('a raised limit stays with its slot when the slot reopens on a new '
        'worker', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      expect(await rig.call(a, 'need', args: [24]), 24);
      await rig.killWorker();
      rig.advance(const Duration(seconds: 1));
      expect(await rig.call(a, 'probe', args: [24]), isTrue);
      expect(rig.spawned, ['js-worker-0', 'js-worker-0']);
      expect(rig.sent.whereType<OpenSlot>().map((open) => open.memoryMb), [
        16,
        32,
      ]);
      expect(rig.raises, hasLength(1), reason: 'it reopened at 32 MB');
    });
  });

  group('a load that runs out of memory (Rulings 2D-7 and 2D-18)', () {
    test('runs once more, whole, after a raise, and a call that waited for it '
        'then answers (Ruling 2D-35)', () async {
      final rig = _rig();
      final slot = await rig.open('com.a');
      final load = rig.pool.evalIn(slot, 'com_a', _wrappedNeeding('com_a', 24));
      final call = rig.call(slot, 'echo', args: ['x']);
      await load;
      expect(await call, 'com_a:x');
      expect(await rig.call(slot, 'loads'), 2);
      expect(rig.raises.single.memoryMb, 32);
      expect(slot.debugMemoryMb, 32);
      // Each attempt ran the source, which defines the installer, and then
      // the install script, which takes it off globalThis.
      expect(
        rig.sent.where((request) => request == 'EvalSource'),
        hasLength(4),
      );
      expect(await rig.rows(), isEmpty);
    });

    test('one that needs 64 MB fails ExtensionTooLarge with one failure row, '
        'and the call that waited for it fails the same', () async {
      final rig = _rig();
      final slot = await rig.open('com.a');
      final load = rig.pool.evalIn(slot, 'com_a', _wrappedNeeding('com_a', 64));
      final call = rig.call(slot, 'echo', args: ['x']);
      final failure = await _failureOf(load);
      expect(failure, _tooLarge(neededMb: 64, safeMaxMb: 32));
      expect(await _failureOf(call), _tooLarge(neededMb: 64, safeMaxMb: 32));
      expect(rig.raises.single.memoryMb, 32);
      final row = await rig.onlyRow();
      expect(row.kind, ExtensionFailureKinds.load);
      expect(row.message, storedLoadFailure(failure));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect((await rig.onlyRow()).attempts, 1, reason: 'one row write');
    });

    test('climbs as a call does: one that needs 40 MB loads after three tries '
        '(Ruling 2D-39)', () async {
      final rig = _rig(
        memory: const JsMemoryPolicy(startMb: 16, safeMaxMb: 64),
      );
      final slot = await rig.open('com.a');
      await rig.pool.evalIn(slot, 'com_a', _wrappedNeeding('com_a', 40));
      expect(await rig.call(slot, 'loads'), 3);
      expect(await rig.call(slot, 'echo', args: ['x']), 'com_a:x');
      // Each try ran the source and then the install script.
      expect(
        rig.sent.where((request) => request == 'EvalSource'),
        hasLength(6),
      );
      expect(rig.raises.map((raise) => raise.memoryMb), [32, 64]);
      expect(slot.debugMemoryMb, 64);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await rig.rows(), isEmpty);
    });

    test('a load whose climb fails at the safe maximum fails '
        'ExtensionTooLarge, with one failure row (Ruling 2D-39)', () async {
      final rig = _rig(
        memory: const JsMemoryPolicy(startMb: 16, safeMaxMb: 64),
      );
      final slot = await rig.open('com.a');
      final failure = await _failureOf(
        rig.pool.evalIn(slot, 'com_a', _wrappedNeeding('com_a', 100)),
      );
      expect(failure, _tooLarge(neededMb: 128, safeMaxMb: 64));
      expect(rig.raises.map((raise) => raise.memoryMb), [32, 64]);
      expect((await rig.onlyRow()).message, storedLoadFailure(failure));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect((await rig.onlyRow()).attempts, 1, reason: 'one row write');
    });

    test('a cached load that fails at over 90% of its limit keeps its file, '
        'and runs from it after the raise (Ruling 2D-10)', () async {
      final dir = _tempDir();
      final file = _seed(dir, _catchingLoad, 'com_a');
      final before = file.readAsBytesSync();
      final rig = _rig(cache: dir);
      final slot = await rig.open('com.a');
      await rig.pool.evalIn(slot, 'com_a', _catchingLoad);
      expect(rig.raises.single.memoryMb, 32);
      expect(slot.debugMemoryMb, 32);
      // Long enough for a removal or a write to land.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(
        file.existsSync(),
        isTrue,
        reason: 'a failure for memory says nothing about the bytes',
      );
      expect(file.readAsBytesSync(), before);
      expect(
        rig.pool.debugCacheWritesStarted,
        0,
        reason: 'the retry ran from the file',
      );
    });
  });

  group('a nuvio slot (Ruling 2E-81)', () {
    test("opens at the floor, v2's 96 MB, on the low class's policy; a "
        'skyStream slot opens at the start', () async {
      final rig = _rig(memory: _lowClass);
      await rig.open('a', kind: JsSlotKind.nuvio);
      await rig.open('com.b');
      expect(rig.sent.whereType<OpenSlot>().map((open) => open.memoryMb), [
        96,
        64,
      ]);
    });

    test("the floor under other policies: the start when that is higher, "
        "never past the safe maximum", () async {
      for (final (policy, nuvio) in [
        (const JsMemoryPolicy(startMb: 128, safeMaxMb: 256), 128),
        (const JsMemoryPolicy(startMb: 16, safeMaxMb: 32), 32),
        (const JsMemoryPolicy(startMb: 96, safeMaxMb: 512), 96),
      ]) {
        // One rig at a time: each has a database of its own.
        final other = _Rig(
          memory: policy,
          jsConcurrency: 1,
          wedgeGrace: const Duration(seconds: 10),
          wedgeConfirmation: const Duration(seconds: 2),
          cache: null,
        );
        try {
          expect(
            other.pool.debugStartMbOf(_scraper('x'), JsSlotKind.nuvio),
            nuvio,
            reason: '$policy',
          );
          expect(
            other.pool.debugStartMbOf(_id('com.x'), JsSlotKind.skyStream),
            policy.startMb,
          );
        } finally {
          await other.close();
        }
      }
    });

    test('a call that runs out of memory runs once: its scraper\'s limit is '
        'raised for the session, the call fails ExtensionOutOfMemory with no '
        "failure row, and the scraper's next slot opens raised", () async {
      final rig = _rig(memory: _lowClass);
      final a = await rig.load('a', kind: JsSlotKind.nuvio);
      final failure = await _failureOf(rig.call(a, 'need', args: [120]));
      expect(failure, _outOfMemory(96));
      expect(await rig.attempts(a, 'need'), 1, reason: 'never run again');
      expect(rig.raises, isEmpty, reason: 'nothing raised in place');
      expect(a.debugMemoryMb, 96);
      // Long enough for a write to show: the scraper's runtime answers the
      // failure with a new run, so it writes none (Ruling 2E-86).
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await rig.rows(), isEmpty);
      expect(
        rig.logs,
        contains(
          '${_scraper('a').label} ran short of memory at 96 MB; its next '
          'runtime opens at 192 MB',
        ),
      );
      // The scraper's next slot opens at 192 MB, and the call fits there;
      // another scraper's opens at the floor.
      final again = await rig.load('a', kind: JsSlotKind.nuvio);
      expect(await rig.call(again, 'need', args: [120]), 120);
      await rig.open('b', kind: JsSlotKind.nuvio);
      expect(rig.sent.whereType<OpenSlot>().map((open) => open.memoryMb), [
        96,
        192,
        96,
      ]);
      expect(rig.raises, isEmpty);
    });

    test('at the safe maximum it fails ExtensionTooLarge, needing twice that, '
        'with the failure row, written at that failure only', () async {
      final rig = _rig(memory: _lowClass);
      final failures = <ExtensionFailure>[];
      for (var i = 0; i < 3; i++) {
        final slot = await rig.load('a', kind: JsSlotKind.nuvio);
        failures.add(await _failureOf(rig.call(slot, 'need', args: [300])));
        await rig.pool.closeSlot(slot);
      }
      expect(failures[0], _outOfMemory(96));
      expect(failures[1], _outOfMemory(192));
      expect(failures[2], _tooLarge(neededMb: 512, safeMaxMb: 256));
      expect(rig.sent.whereType<OpenSlot>().map((open) => open.memoryMb), [
        96,
        192,
        256,
      ]);
      final row = await rig.onlyRow();
      expect(row.id, _scraper('a'));
      expect(row.kind, ExtensionFailureKinds.load);
      expect(row.message, storedLoadFailure(failures[2]));
      // Long enough for a second write to show.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect((await rig.onlyRow()).attempts, 1, reason: 'one row write');
      expect(rig.pool.debugStartMbOf(_scraper('a'), JsSlotKind.nuvio), 256);
      expect(rig.raises, isEmpty);
    });

    test('a load that runs out of memory runs once too', () async {
      final rig = _rig(memory: _lowClass);
      final slot = await rig.open('a', kind: JsSlotKind.nuvio);
      final failure = await _failureOf(
        rig.pool.evalIn(slot, 'repo_a', _holdingAtTopLevel(120)),
      );
      expect(failure, _outOfMemory(96));
      expect(
        rig.sent.where((request) => request == 'EvalSource'),
        hasLength(1),
        reason: 'the source ran once, and no install script after it',
      );
      expect(rig.raises, isEmpty);
      expect(rig.pool.debugStartMbOf(_scraper('a'), JsSlotKind.nuvio), 192);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await rig.rows(), isEmpty, reason: 'it goes again, so no row');
    });

    test('two slots of one scraper that run out of memory at the same limit '
        'raise its limit once', () async {
      final rig = _rig(memory: _lowClass);
      final a = await rig.load('a', kind: JsSlotKind.nuvio);
      final b = await rig.load('a', kind: JsSlotKind.nuvio);
      final failures = await Future.wait([
        _failureOf(rig.call(a, 'need', args: [120])),
        _failureOf(rig.call(b, 'need', args: [120])),
      ]);
      expect(failures, everyElement(_outOfMemory(96)));
      expect(rig.pool.debugStartMbOf(_scraper('a'), JsSlotKind.nuvio), 192);
      expect(
        rig.logs.where((line) => line.contains('ran short of memory')),
        hasLength(1),
      );
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(await rig.rows(), isEmpty);
    });
  });
}

ExtensionId _id(String packageName) =>
    ExtensionId(ExtensionSystem.skystream, packageName);

/// A scraper's id, for a `nuvio` slot: its namespace is the id, as [_ns]
/// leaves it.
ExtensionId _scraper(String name) =>
    ExtensionId(ExtensionSystem.nuvio, 'repo_$name');

/// The policy of the low class on a 1 GB device: a 64 MB start and a 256 MB
/// safe maximum.
const _lowClass = JsMemoryPolicy(startMb: 64, safeMaxMb: 256);

/// The namespace a one-provider package gets: its name with dots as `_`.
String _ns(String packageName) => packageName.replaceAll('.', '_');

Matcher _tooLarge({required int neededMb, required int safeMaxMb}) =>
    isA<ExtensionTooLarge>()
        .having((failure) => failure.neededMb, 'neededMb', neededMb)
        .having((failure) => failure.safeMaxMb, 'safeMaxMb', safeMaxMb);

Matcher _outOfMemory(int limitMb) => isA<ExtensionOutOfMemory>().having(
  (failure) => failure.limitMb,
  'limitMb',
  limitMb,
);

/// What [call] failed with. A call that answers fails the test.
Future<ExtensionFailure> _failureOf(Future<Object?> call) async {
  try {
    await call;
  } on ExtensionFailure catch (failure) {
    return failure;
  }
  fail('it answered');
}

/// A synthetic plugin under [namespace]. Its exports count their attempts,
/// and hold what they need a megabyte at a time, so an attempt that is short
/// of room runs out partway.
String _plugin(String namespace) =>
    '''
(function () {
  var MB = 1024 * 1024;
  var counts = {};
  var held = null;
  function attempt(name) { counts[name] = (counts[name] || 0) + 1; }
  function hold(mb) {
    var chunks = [];
    for (var i = 0; i < mb; i++) chunks.push(new Uint8Array(MB));
    return chunks;
  }
  globalThis[${jsonEncode(namespace)}] = {
    echo: function (value, cb) { cb(${jsonEncode('$namespace:')} + value); },
    attempts: function (name, cb) { cb(counts[name] || 0); },
    need: function (mb, cb) {
      attempt('need');
      cb(hold(mb).length);
    },
    catchOwn: function (mb, cb) {
      attempt('catchOwn');
      held = null;
      var chunks = [];
      try {
        for (var i = 0; i < mb; i++) chunks.push(new Uint8Array(MB));
      } catch (e) {
        held = chunks;
        throw new Error('gave up after ' + chunks.length + ' MB');
      }
      cb(chunks.length);
    },
    bad: function (mb, cb) {
      attempt('bad');
      held = null;
      held = hold(mb);
      null.x;
    },
    oomThenBad: function (cb) {
      attempt('oomThenBad');
      if (counts.oomThenBad === 1) hold(64);
      null.x;
    },
    oomThenHang: function (cb) {
      attempt('oomThenHang');
      if (counts.oomThenHang === 1) hold(64);
      return new Promise(function () {});
    },
    probe: function (mb, cb) {
      held = null;
      try { cb(new Uint8Array(mb * MB).length === mb * MB); }
      catch (e) { cb(false); }
    },
    late: function (ms, mb, cb) {
      attempt('late');
      var t0 = Date.now();
      while (Date.now() - t0 < ms) {}
      var chunks = hold(mb);
      while (true) {}
    }
  };
})();
''';

/// [namespace]'s plugin as v2's wrapper publishes one, whose body holds [mb]
/// MB for as long as it is loaded. The install script runs the body.
String _wrappedNeeding(String namespace, int mb) =>
    '''
globalThis[${jsonEncode('$kBridgeInstallerPrefix$namespace')}] = function (__ssTok) {
  globalThis.loads = (globalThis.loads || 0) + 1;
  var chunks = [];
  for (var i = 0; i < $mb; i++) chunks.push(new Uint8Array(1024 * 1024));
  globalThis[${jsonEncode(namespace)}] = {
    echo: function (value, cb) { cb(${jsonEncode('$namespace:')} + value); },
    loads: function (cb) { cb(globalThis.loads); },
    held: function (cb) { cb(chunks.length); }
  };
};
''';

/// A source that holds [mb] MB at its top level, as it is evaluated.
String _holdingAtTopLevel(int mb) =>
    '''
globalThis.kept = [];
for (var i = 0; i < $mb; i++) globalThis.kept.push(new Uint8Array(1024 * 1024));
''';

/// A load that holds 24 MB at its top level. Short of room, it keeps what it
/// got and fails in its own words, as a plugin that catches its own out of
/// memory does.
const _catchingLoad = '''
globalThis.big = null;
(function () {
  var chunks = [];
  try {
    for (var i = 0; i < 24; i++) chunks.push(new Uint8Array(1024 * 1024));
  } catch (e) {
    globalThis.big = chunks;
    throw new Error('gave up');
  }
  globalThis.big = chunks;
})();
''';

Directory _tempDir() {
  final dir = Directory.systemTemp.createTempSync('sky_pool_memory_test');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return dir;
}

/// Writes the cache file a first load of [source] under [namespace] would:
/// compiled here, in the test isolate, which is a test's own business.
File _seed(Directory dir, String source, String namespace) {
  final runtime = QuickJsRuntime2();
  final Uint8List bytes;
  try {
    bytes = runtime.compileToBytes(source)!;
  } finally {
    runtime.dispose();
  }
  final key = JsBytecodeCache.keyOf(
    source: source,
    wrapperVersion: kJsWrapperVersion,
    namespace: namespace,
    engineVersion: bytes.first,
    engineBuild: QuickJsRuntime2.engineVersion(),
  );
  return File('${dir.path}/$key.qbc')
    ..writeAsBytesSync([...ascii.encode(key), ...bytes]);
}

/// The worker's entry for these tests: [jsWorkerMain] behind a port that
/// sends the test each request the pool makes. The kinds a test reads go as
/// they are, and the rest as their type's name.
void _recordingWorkerMain((SendPort, SendPort) ports) {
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
    sent.send(switch (message) {
      OpenSlot() || RaiseLimit() || InvokeExport() || CancelCall() => message,
      _ => '${message.runtimeType}',
    });
    worker?.send(message);
    if (message is Shutdown) {
      fromPool.close();
      fromWorker.close();
    }
  });
  jsWorkerMain(fromWorker.sendPort);
}

/// A pool on real recording workers under [memory], with its own scheduler,
/// bridge and in-memory store, a clock the test moves, and a bytecode cache in
/// [cache] when given. Closed after the test.
_Rig _rig({
  JsMemoryPolicy memory = _small,
  int jsConcurrency = 1,
  Duration wedgeGrace = const Duration(seconds: 10),
  Duration wedgeConfirmation = const Duration(seconds: 2),
  Directory? cache,
}) {
  final rig = _Rig(
    memory: memory,
    jsConcurrency: jsConcurrency,
    wedgeGrace: wedgeGrace,
    wedgeConfirmation: wedgeConfirmation,
    cache: cache,
  );
  addTearDown(rig.close);
  return rig;
}

final class _Rig {
  _Rig({
    required JsMemoryPolicy memory,
    required int jsConcurrency,
    required Duration wedgeGrace,
    required Duration wedgeConfirmation,
    required Directory? cache,
  }) : scheduler = LaneScheduler(
         limits: const LaneLimits(js: 4, cloudstream: 1, http: 4),
       ) {
    _sent.listen(sent.add);
    failures = ExtensionFailureStore(_db);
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
      bridge: MainBridge(
        http: _NoHttp(),
        clearance: _NoClearance(),
        data: ExtensionDataStore(_db),
        log: (line, {bool warning = false}) => logs.add(line),
      ),
      failures: failures,
      reportError: (worker, error, stack) => reports.add(worker),
      log: (line, {bool warning = false}) => logs.add(line),
      cache: cache == null ? null : JsBytecodeCache(cache),
      memory: memory,
      clock: Clock(() => now),
      spawnWorker: _spawn,
      wedgeGrace: wedgeGrace,
      wedgeConfirmation: wedgeConfirmation,
    );
  }

  final _db = AppDatabase.memory();
  final LaneScheduler scheduler;
  late final ExtensionFailureStore failures;
  late final JsPool pool;

  /// The injected clock's time, which only the test moves.
  DateTime now = DateTime.utc(2026, 11, 11, 12);

  /// Each request the pool sent a worker, in order: an [OpenSlot], a
  /// [RaiseLimit], an [InvokeExport] or a [CancelCall] as it is, and the rest
  /// by type name.
  final sent = <Object?>[];
  final _sent = ReceivePort('memory test requests');

  /// The name of every worker the pool spawned, in order.
  final spawned = <String>[];
  final _byName = <String, Isolate>{};

  /// The workers named in a `reportError`.
  final reports = <String>[];
  final logs = <String>[];

  List<RaiseLimit> get raises => sent.whereType<RaiseLimit>().toList();

  List<CancelCall> get cancels => sent.whereType<CancelCall>().toList();

  /// The attempts sent for [export], in order.
  List<InvokeExport> invokes(String export) => [
    for (final request in sent.whereType<InvokeExport>())
      if (request.export == export) request,
  ];

  void advance(Duration by) => now = now.add(by);

  Future<Isolate> _spawn(
    SendPort events, {
    required SendPort onExit,
    required SendPort onError,
    required String debugName,
  }) async {
    spawned.add(debugName);
    final isolate = await Isolate.spawn(
      _recordingWorkerMain,
      (events, _sent.sendPort),
      onExit: onExit,
      onError: onError,
      errorsAreFatal: true,
      debugName: debugName,
    );
    _byName[debugName] = isolate;
    return isolate;
  }

  Future<JsSlotRef> open(
    String packageName, {
    JsSlotKind kind = JsSlotKind.skyStream,
  }) => pool.openSlot(
    kind == JsSlotKind.nuvio ? _scraper(packageName) : _id(packageName),
    kind,
    preferences: const {},
  );

  /// Opens [packageName]'s slot of [kind] and loads [_plugin] under each
  /// namespace.
  Future<JsSlotRef> load(
    String packageName, {
    List<String>? namespaces,
    JsSlotKind kind = JsSlotKind.skyStream,
  }) async {
    final slot = await open(packageName, kind: kind);
    for (final namespace in namespaces ?? [_ns(slot.owner.id)]) {
      await pool.evalIn(slot, namespace, _plugin(namespace));
    }
    return slot;
  }

  Future<Object?> call(
    JsSlotRef slot,
    String export, {
    List<Object?> args = const [],
    String? namespace,
    Duration? timeout,
    CallScope? scope,
  }) => pool.invoke(
    slot,
    namespace ?? _ns(slot.owner.id),
    export,
    args,
    priority: CallPriority.onScreen,
    scope: scope ?? CallScope(),
    timeout: timeout,
  );

  /// How many times [slot]'s plugin has run [export], as it counts them.
  Future<int> attempts(
    JsSlotRef slot,
    String export, {
    String? namespace,
  }) async =>
      (await call(slot, 'attempts', args: [export], namespace: namespace))!
          as int;

  Future<List<ExtensionFailureRecord>> rows() => failures.list();

  /// The one failure row, once it is written.
  Future<ExtensionFailureRecord> onlyRow() async {
    await eventually(() async => (await rows()).isNotEmpty);
    final all = await rows();
    expect(all, hasLength(1));
    return all.single;
  }

  /// Kills the worker at the default priority (Ruling 2D-29), and waits until
  /// the pool has seen it go.
  Future<void> killWorker() async {
    _byName['js-worker-0']!.kill();
    await eventually(() => !pool.stats.positions.first.running);
  }

  /// Waits until [done] holds, for at most 10 s.
  Future<void> eventually(FutureOr<bool> Function() done) async {
    final watch = Stopwatch()..start();
    while (!await done()) {
      if (watch.elapsed > const Duration(seconds: 10)) {
        fail('it never happened');
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<void> close() async {
    await pool.close();
    await scheduler.close();
    await _db.close();
    _sent.close();
  }
}

final class _NoHttp implements ExtensionHttp {
  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async => throw const ExtensionHttpException('no network in this test');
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
