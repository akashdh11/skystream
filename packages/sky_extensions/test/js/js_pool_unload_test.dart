// Unload (plan 2D-11, Rulings 2D-15, 2D-38, 2D-40 and 2D-41): a slot with no
// call for the idle time is unloaded and reopens on its next call, critical
// memory pressure unloads every slot not in use, a worker left with no
// runtime stops, and the pool is an ExtensionRuntime. Each pool test runs
// real worker isolates on the host QuickJS library, which tool/check.sh
// points LIBQUICKJSC_TEST_PATH at. fake_async cannot drive isolates, so the
// idle time is read from an injected clock that only the test moves, and a
// short idle time keeps the pool's looks at it coming. A worker's requests
// reach the test through a port of their own.
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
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

/// The idle time in these tests: short, so that the pool looks often.
const _idle = Duration(milliseconds: 300);

const _ms = Duration(milliseconds: 1);

void main() {
  group('the pool as an ExtensionRuntime (Ruling 2D-15)', () {
    test('it is an ExtensionRuntime named js, which a RuntimeHub reaches, '
        'and its idle time is 10 minutes unless given', () async {
      final rig = _rig();
      expect(rig.pool, isA<ExtensionRuntime>());
      expect(rig.pool.name, 'js');
      final hub = RuntimeHub()..add(rig.pool);
      final a = await rig.load('com.a');
      expect(a.isLoaded, isTrue);
      hub.onMemoryPressure(MemoryPressureLevel.critical);
      expect(a.isLoaded, isFalse);
      final defaults = JsPool(
        scheduler: rig.scheduler,
        limits: _limits(jsConcurrency: 1),
        bridge: rig.bridge,
        failures: rig.failures,
        reportError: (worker, error, stack) {},
      );
      addTearDown(defaults.close);
      expect(defaults.idleUnload, const Duration(minutes: 10));
    });
  });

  group('the idle unload (Ruling 2D-15)', () {
    test("an idle slot is unloaded once the idle time has passed on the pool's "
        'clock, and not before: its runtime is killed, then freed, and the '
        'slot stays pinned', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      expect(await rig.call(a, 'echo', args: ['x']), 'com_a:x');
      final flag = Pointer<Int32>.fromAddress(a.debugKillFlagAddress!);
      // 1 ms short: the pool's looks come and go, and keep it.
      rig.advance(_idle - _ms);
      await Future<void>.delayed(_idle * 3);
      expect(a.isLoaded, isTrue);
      expect(flag.value, 0);
      expect(rig.closes, isEmpty);
      expect(rig.stats.positions.single.loaded, 1);
      rig.advance(_ms);
      await rig.eventually(() => !a.isLoaded);
      expect(flag.value, 1, reason: 'killed (Ruling 2D-6b)');
      await rig.eventually(() => rig.closes.isNotEmpty);
      expect(rig.closes.single.slotId, rig.opens.single.slotId);
      expect(rig.stats.positions.single.loaded, 0);
      expect(rig.stats.positions.single.slots, 1, reason: 'it stays pinned');
      expect(a.isClosed, isFalse);
      expect(
        rig.stats.workers,
        1,
        reason: 'the worker waits out an idle time of its own',
      );
      expect(rig.logs, contains(allOf(contains('com.a'), contains('idle'))));
      expect(rig.reports, isEmpty);
    });

    test('an open call keeps its slot, and the idle time counts from the '
        "call's end", () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      final scope = CallScope();
      final hanging = rig.call(
        a,
        'hang',
        scope: scope,
        timeout: const Duration(seconds: 30),
      );
      final ends = expectLater(hanging, throwsA(isA<ExtensionCancelled>()));
      await rig.eventually(() => rig.stats.openCalls == 1);
      rig.advance(_idle * 3);
      await Future<void>.delayed(_idle * 3);
      expect(a.isLoaded, isTrue);
      expect(rig.closes, isEmpty);
      expect(rig.stats.openCalls, 1);
      scope.cancel();
      await ends;
      await rig.eventually(() => !a.debugInUse);
      rig.advance(_idle - _ms);
      await Future<void>.delayed(_idle * 2);
      expect(a.isLoaded, isTrue, reason: 'its idle time began at the end');
      rig.advance(_ms);
      await rig.eventually(() => !a.isLoaded);
    });

    test('a load in flight keeps its slot, past the idle time and under '
        'critical pressure (Ruling 2D-41)', () async {
      final rig = _rig();
      final a = await rig.open('com.a');
      final load = rig.pool.evalIn(a, 'com_a', _slowLoad('com_a', 2000));
      await rig.eventually(() => rig.evals.isNotEmpty);
      expect(a.debugInUse, isTrue);
      rig.advance(_idle * 3);
      rig.pool.onMemoryPressure(MemoryPressureLevel.critical);
      expect(a.isLoaded, isTrue);
      await Future<void>.delayed(_idle * 2);
      expect(a.isLoaded, isTrue);
      expect(rig.closes, isEmpty);
      await load;
      expect(await rig.call(a, 'echo', args: ['x']), 'com_a:x');
      expect(rig.opens, hasLength(1), reason: 'never reopened');
    });

    test('a clock set back starts the idle time again', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      rig.advance(const Duration(hours: -1));
      // A look sees the clock behind the slot's last use.
      await Future<void>.delayed(_idle * 2);
      expect(a.isLoaded, isTrue);
      rig.advance(_idle);
      await rig.eventually(() => !a.isLoaded);
    });
  });

  group('a reopen after an unload', () {
    test('an unloaded slot reopens on its next call: its namespace runs again '
        'from the cached bytecode under a fresh token, with its preferences '
        'from the store', () async {
      final dir = _tempDir();
      final rig = _rig(cache: dir);
      final a = await rig.load('com.a');
      await rig.eventually(() => _qbcFiles(dir).length == 1);
      await rig.eventually(() => rig.evals.length == 2);
      expect(rig.evals.map((eval) => (eval.keyed, eval.fromBytes)), [
        (true, false),
        (false, false),
      ], reason: 'compiled, then the install script as text');
      expect(await rig.call(a, 'set', args: ['k', 'one']), isNull);
      await rig.eventually(() async => await rig.data.get('com.a:k') == 'one');
      rig.pool.onMemoryPressure(MemoryPressureLevel.critical);
      expect(a.isLoaded, isFalse);
      // It opened with no preferences: 'one' comes from the store.
      expect(await rig.call(a, 'get', args: ['k']), 'one');
      expect(a.isLoaded, isTrue);
      await rig.eventually(() => rig.evals.length == 4);
      expect(rig.opens, hasLength(2));
      expect(rig.evals.skip(2).map((eval) => (eval.keyed, eval.fromBytes)), [
        (true, true),
        (false, false),
      ], reason: 'from the cached bytes, then a new install script');
      final installs = [
        for (final eval in rig.evals)
          if (!eval.keyed) eval.text,
      ];
      expect(installs.last, isNot(installs.first), reason: 'a fresh token');
      expect(rig.pool.debugCacheWritesStarted, 1, reason: 'no compile again');
    });

    test('an unloaded slot keeps its raised limit, and reopens at it '
        '(Ruling 2D-40)', () async {
      final rig = _rig(
        memory: const JsMemoryPolicy(startMb: 16, safeMaxMb: 32),
      );
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      // 24 MB does not fit in 16: the retry raises a's limit to 32.
      expect(await rig.call(a, 'need', args: [24]), 24);
      expect(a.debugMemoryMb, 32);
      await rig.eventually(() => rig.raises.length == 1);
      // Both go idle, and are unloaded.
      rig.advance(_idle);
      await rig.eventually(() => !a.isLoaded && !b.isLoaded);
      expect(await rig.call(a, 'probe', args: [24]), isTrue);
      await rig.eventually(() => rig.opens.length == 3);
      expect(rig.opens.map((open) => open.memoryMb), [16, 16, 32]);
      expect(rig.raises, hasLength(1), reason: 'it reopened at 32 MB');
      expect(a.debugMemoryMb, 32);
      // b's limit was never raised: it reopens at the start.
      expect(await rig.call(b, 'probe', args: [24]), isFalse);
      await rig.eventually(() => rig.opens.length == 4);
      expect(rig.opens.last.memoryMb, 16);
    });
  });

  group('a reopen is a use of its slot (Ruling 2D-41)', () {
    test('a reopen whose caller gave up still ends in the idle look: its slot '
        'unloads once idle', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      rig.pool.onMemoryPressure(MemoryPressureLevel.critical);
      expect(rig.stats.workers, 0);
      // The look armed by the last call finds nothing, and arms none.
      await Future<void>.delayed(_idle * 2);
      // The call gives up while its reopen starts a worker.
      await expectLater(
        rig.call(a, 'echo', args: ['x'], timeout: _ms),
        throwsA(isA<ExtensionTimedOut>()),
      );
      await rig.eventually(() => a.isLoaded);
      rig.advance(_idle);
      await rig.eventually(() => !a.isLoaded);
    });

    test('an orphaned reopen that fails leaves no worker running empty: it '
        'stops once the idle time has passed', () async {
      final rig = _rig();
      final a = await rig.open('com.a');
      await rig.pool.evalIn(a, 'com_a', _fragilePlugin('com_a'));
      expect(await rig.call(a, 'set', args: ['broken', 'yes']), isNull);
      await rig.eventually(
        () async => await rig.data.get('com.a:broken') == 'yes',
      );
      rig.pool.onMemoryPressure(MemoryPressureLevel.critical);
      expect(rig.stats.workers, 0);
      await Future<void>.delayed(_idle * 2);
      // The reopen outlives its caller, starts the worker, and fails.
      await expectLater(
        rig.call(a, 'echo', args: ['x'], timeout: _ms),
        throwsA(isA<ExtensionTimedOut>()),
      );
      await rig.eventually(() => rig.closes.length == 2);
      expect(a.isLoaded, isFalse);
      expect(rig.stats.workers, 1);
      rig.advance(_idle);
      await rig.eventually(() => rig.stats.workers == 0);
    });

    test('a worker with a slot in use is not idle: critical keeps the worker '
        "under a reopen held in its preference read, and the call "
        'answers', () async {
      final rig = _rig(gated: true);
      final a = await rig.load('com.a');
      // a idles out, and its worker stays up for an idle time of its own.
      rig.advance(_idle);
      await rig.eventually(() => !a.isLoaded);
      expect(rig.stats.workers, 1);
      rig.gate.hold();
      final call = rig.call(a, 'echo', args: ['x']);
      await rig.eventually(() => rig.gate.reads == 1);
      rig.pool.onMemoryPressure(MemoryPressureLevel.critical);
      expect(rig.stats.workers, 1, reason: 'a is in use: its reopen runs');
      rig.gate.release();
      expect(await call, 'com_a:x');
    });

    test('a call that joins a reopen its first caller gave up answers, though '
        'critical pressure came between', () async {
      final rig = _rig(gated: true);
      final a = await rig.load('com.a');
      rig.advance(_idle);
      await rig.eventually(() => !a.isLoaded);
      rig.gate.hold();
      final scope = CallScope();
      final first = rig.call(a, 'echo', args: ['one'], scope: scope);
      final firstEnds = expectLater(first, throwsA(isA<ExtensionCancelled>()));
      await rig.eventually(() => rig.gate.reads == 1);
      scope.cancel();
      await firstEnds;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      rig.pool.onMemoryPressure(MemoryPressureLevel.critical);
      expect(rig.stats.workers, 1, reason: 'the reopen still uses a');
      final second = rig.call(a, 'echo', args: ['two']);
      rig.gate.release();
      expect(await second, 'com_a:two');
      expect(rig.opens, hasLength(2), reason: 'it joined the one reopen');
    });
  });

  group('memory pressure (Ruling 2D-15)', () {
    test('critical unloads every slot with no call or load running, at once, '
        'and keeps a slot with an open call, and its call', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      final c = await rig.load('com.c');
      final scope = CallScope();
      final hanging = rig.call(
        b,
        'hang',
        scope: scope,
        timeout: const Duration(seconds: 30),
      );
      final ends = expectLater(hanging, throwsA(isA<ExtensionCancelled>()));
      await rig.eventually(() => rig.stats.openCalls == 1);
      rig.pool.onMemoryPressure(MemoryPressureLevel.critical);
      expect([a.isLoaded, b.isLoaded, c.isLoaded], [false, true, false]);
      expect(rig.stats.workers, 1, reason: 'b holds a runtime there');
      await rig.eventually(() => rig.closes.length == 2);
      expect(rig.closes.map((close) => close.slotId).toSet(), {
        rig.opens[0].slotId,
        rig.opens[2].slotId,
      });
      expect(rig.stats.openCalls, 1, reason: "b's call goes on");
      expect(rig.logs, contains(contains('memory pressure')));
      // One warning, one pass: b keeps its runtime once its call ends.
      scope.cancel();
      await ends;
      await rig.eventually(() => !b.debugInUse);
      await Future<void>.delayed(_idle * 2);
      expect(b.isLoaded, isTrue);
      expect(await rig.call(a, 'echo', args: ['back']), 'com_a:back');
      expect(await rig.call(c, 'echo', args: ['too']), 'com_c:too');
      expect(rig.reports, isEmpty);
    });

    test('critical also stops a worker that it leaves with no runtime, at '
        'once; the next call starts it again, and nothing is '
        'reported', () async {
      final rig = _rig(jsConcurrency: 2);
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      expect(rig.stats.slotsPerWorker, [1, 1]);
      final scope = CallScope();
      final hanging = rig.call(
        b,
        'hang',
        scope: scope,
        timeout: const Duration(seconds: 30),
      );
      final ends = expectLater(hanging, throwsA(isA<ExtensionCancelled>()));
      await rig.eventually(() => rig.stats.openCalls == 1);
      rig.pool.onMemoryPressure(MemoryPressureLevel.critical);
      expect(a.isLoaded, isFalse);
      expect(rig.stats.positions.map((position) => position.running), [
        false,
        true,
      ]);
      await rig.eventually(() => rig.exited.contains(rig.isolates[0]));
      expect(rig.exited, isNot(contains(rig.isolates[1])));
      expect(await rig.call(a, 'echo', args: ['x']), 'com_a:x');
      expect(rig.spawned, ['js-worker-0', 'js-worker-1', 'js-worker-0']);
      expect(rig.stats.positions.first.restartAt, isNull, reason: 'no exit');
      expect(rig.reports, isEmpty, reason: 'a planned stop');
      scope.cancel();
      await ends;
    });

    test('background unloads nothing and stops nothing, where critical, sent '
        'after it, unloads', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      rig.pool.onMemoryPressure(MemoryPressureLevel.background);
      expect(a.isLoaded, isTrue);
      await Future<void>.delayed(_idle * 2);
      expect(a.isLoaded, isTrue);
      expect(rig.closes, isEmpty);
      expect(rig.stats.workers, 1);
      rig.pool.onMemoryPressure(MemoryPressureLevel.critical);
      expect(a.isLoaded, isFalse);
      expect(rig.stats.workers, 0);
    });
  });

  group('workers (Ruling 2D-5)', () {
    test('a worker left with no runtime stops once the idle time has passed '
        'since its last unload; a later call starts it again, and nothing is '
        'reported', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      rig.advance(_idle);
      await rig.eventually(() => !a.isLoaded);
      expect(rig.stats.workers, 1);
      rig.advance(_idle - _ms);
      await Future<void>.delayed(_idle * 2);
      expect(rig.stats.workers, 1, reason: 'its idle time began at the unload');
      rig.advance(_ms);
      await rig.eventually(() => rig.stats.workers == 0);
      await rig.eventually(() => rig.exited.contains(rig.isolates.single));
      expect(rig.stats.positions.single.slots, 1, reason: 'a stays pinned');
      expect(rig.logs, contains(contains('js-worker-0')));
      expect(await rig.call(a, 'echo', args: ['x']), 'com_a:x');
      expect(rig.spawned, ['js-worker-0', 'js-worker-0']);
      expect(rig.stats.positions.single.restartAt, isNull, reason: 'no exit');
      expect(rig.reports, isEmpty);
    });

    test('a worker emptied by closeSlot is kept for the idle time, counted '
        'from the close, then stops', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      await rig.pool.closeSlot(a);
      // The clock moves before the pool's next look: the idle time counts
      // from the close, not from the look that first sees the worker empty.
      rig.advance(_idle - _ms);
      await Future<void>.delayed(_idle * 2);
      expect(rig.stats.workers, 1, reason: 'kept for the next slot');
      rig.advance(_ms);
      await rig.eventually(() => rig.stats.workers == 0);
      final b = await rig.load('com.b');
      expect(await rig.call(b, 'echo', args: ['x']), 'com_b:x');
      expect(rig.spawned, ['js-worker-0', 'js-worker-0']);
      expect(rig.reports, isEmpty);
    });

    test('a planned stop after a healthy run starts the crash streak again '
        '(Ruling 2D-31): a crash soon after the respawn backs off 1 s, not '
        '30 s', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      DateTime? restartAt() => rig.stats.positions.single.restartAt;
      // Two crashes in a row: the next step would be 30 s.
      await rig.killWorker();
      expect(restartAt(), rig.now.add(const Duration(seconds: 1)));
      rig.advance(const Duration(seconds: 1));
      expect(await rig.call(a, 'echo', args: ['1']), 'com_a:1');
      await rig.killWorker();
      expect(restartAt(), rig.now.add(const Duration(seconds: 5)));
      rig.advance(const Duration(seconds: 5));
      expect(await rig.call(a, 'echo', args: ['2']), 'com_a:2');
      // A healthy run, 60 s up, ended by the idle stop.
      rig.advance(const Duration(seconds: 60));
      await rig.eventually(() => !a.isLoaded);
      rig.advance(_idle);
      await rig.eventually(() => rig.stats.workers == 0);
      // The respawn, and a crash at once.
      expect(await rig.call(a, 'echo', args: ['3']), 'com_a:3');
      await rig.killWorker();
      expect(
        restartAt(),
        rig.now.add(const Duration(seconds: 1)),
        reason: 'the streak started again',
      );
    });
  });

  group('pause, close and the hooks', () {
    test("pause holds nothing back (Ruling 2D-41): a background call waits in "
        'the paused scheduler, holding nothing, and so does the reopen it '
        'needs; the idle unload goes on, a call a person waits for reopens at '
        'once, and a first load runs', () async {
      final rig = _rig();
      final hub = RuntimeHub()..add(rig.pool);
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      // As start-up does: the hub and the scheduler pause with the app.
      hub.pause();
      rig.scheduler.pause();
      final later = rig.call(
        a,
        'echo',
        args: ['later'],
        priority: CallPriority.background,
      );
      // A call queued is no use of its slot (Ruling 2D-41): a goes idle with
      // b, and both are unloaded while the app is away.
      rig.advance(_idle);
      await rig.eventually(() => !a.isLoaded && !b.isLoaded);
      await rig.eventually(() => rig.closes.length == 2);
      expect(await rig.call(b, 'echo', args: ['now']), 'com_b:now');
      final c = await rig.load('com.c');
      expect(await rig.call(c, 'echo', args: ['c']), 'com_c:c');
      await rig.eventually(() => rig.opens.length == 4);
      expect(
        a.isLoaded,
        isFalse,
        reason: 'its call has not started, nor the reopen it needs',
      );
      hub.resume();
      rig.scheduler.resume();
      expect(await later, 'com_a:later');
      expect(a.isLoaded, isTrue);
      await rig.eventually(() => rig.opens.length == 5);
    });

    test('close() kills every slot, then shuts every worker down; the hooks '
        'do nothing after it', () async {
      final rig = _rig(jsConcurrency: 2);
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      final flags = [
        for (final slot in [a, b])
          Pointer<Int32>.fromAddress(slot.debugKillFlagAddress!),
      ];
      expect([for (final flag in flags) flag.value], [0, 0]);
      await rig.pool.close();
      expect([for (final flag in flags) flag.value], [1, 1]);
      expect(rig.stats.workers, 0);
      await rig.eventually(() => rig.exited.length == 2);
      rig.pool
        ..onMemoryPressure(MemoryPressureLevel.critical)
        ..pause()
        ..resume();
      expect(rig.reports, isEmpty);
    });

    test('closeSlot kills its runtime (Ruling 2D-6b): a slot closed in the '
        'middle of a long slice frees its worker at once', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      final flag = Pointer<Int32>.fromAddress(a.debugKillFlagAddress!);
      final spinning = rig.call(
        a,
        'spin',
        timeout: const Duration(seconds: 20),
      );
      final ends = expectLater(spinning, throwsA(isA<ExtensionCancelled>()));
      await rig.eventually(() => rig.stats.openCalls == 1);
      // Long enough for the slice to be running in the worker.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final watch = Stopwatch()..start();
      await rig.pool.closeSlot(a);
      await ends;
      expect(flag.value, 1);
      expect(await rig.call(b, 'echo', args: ['x']), 'com_b:x');
      expect(
        watch.elapsed,
        lessThan(const Duration(seconds: 3)),
        reason: "well before the slice's deadline, 20 s away",
      );
    });

    test('each hook returns in under 1 ms, with its work posted', () async {
      final rig = _rig(jsConcurrency: 2);
      final slots = [
        for (final name in ['com.a', 'com.b', 'com.c', 'com.d'])
          await rig.load(name),
      ];
      Duration timed(void Function() hook) {
        final watch = Stopwatch()..start();
        hook();
        return watch.elapsed;
      }

      final times = <String, List<Duration>>{};
      void time(String hook, void Function() run) =>
          (times[hook] ??= []).add(timed(run));
      for (var round = 0; round < 3; round++) {
        // Each round's calls reload what the last round unloaded.
        for (final slot in slots) {
          expect(
            await rig.call(slot, 'echo', args: ['$round']),
            '${_ns(slot.owner.id)}:$round',
          );
        }
        time('pause', rig.pool.pause);
        time('resume', rig.pool.resume);
        time(
          'background',
          () => rig.pool.onMemoryPressure(MemoryPressureLevel.background),
        );
        time(
          'critical',
          () => rig.pool.onMemoryPressure(MemoryPressureLevel.critical),
        );
        // What it did by the time it returned; the workers hear of it later.
        expect(slots.where((slot) => slot.isLoaded), isEmpty);
        expect(rig.stats.workers, 0);
      }
      for (final MapEntry(key: hook, value: runs) in times.entries) {
        // The best of three: the first round warms each path, and a garbage
        // collection can land on any one.
        final best = runs.reduce((x, y) => x < y ? x : y);
        expect(
          best,
          lessThan(const Duration(milliseconds: 1)),
          reason: '$hook took $runs',
        );
      }
      await rig.eventually(() => rig.exited.length == rig.isolates.length);
    });
  });

  group('the cache sweep (Ruling 2D-38)', () {
    final now = DateTime.utc(2026, 11, 11, 12);
    final old = now.subtract(const Duration(days: 30, seconds: 1));
    final recent = now.subtract(
      const Duration(days: 30) - const Duration(seconds: 1),
    );

    test('it removes every .tmp file and every .qbc file older than 30 days, '
        'and nothing else', () async {
      final cache = JsBytecodeCache(Directory('${_tempDir().path}/js'));
      final stale = _file(cache, '${_key('stale')}.qbc', modified: old);
      final fresh = _file(cache, '${_key('fresh')}.qbc', modified: recent);
      final cut = _file(cache, '${_key('cut')}.qbc.tmp', modified: now);
      final stray = _file(cache, 'stray.tmp', modified: now);
      final notes = _file(cache, 'notes.txt', modified: old);
      final nested = _file(cache, 'sub/${_key('nested')}.qbc', modified: old);
      expect(await cache.sweep(now: now), 3);
      expect(
        [stale, fresh, cut, stray, notes, nested].map((f) => f.existsSync()),
        [false, true, false, false, true, true],
      );
      expect(JsBytecodeCache.staleAfter, const Duration(days: 30));
    });

    test('it keeps the files of a key that keep protects', () async {
      final cache = JsBytecodeCache(Directory('${_tempDir().path}/js'));
      final kept = _key('kept');
      final keptQbc = _file(cache, '$kept.qbc', modified: old);
      final keptTmp = _file(cache, '$kept.qbc.tmp', modified: old);
      final other = _file(cache, '${_key('other')}.qbc', modified: old);
      expect(await cache.sweep(now: now, keep: (key) => key == kept), 1);
      expect([keptQbc, keptTmp, other].map((f) => f.existsSync()), [
        true,
        true,
        false,
      ]);
    });

    test('a folder not made yet is no error', () async {
      final cache = JsBytecodeCache(Directory('${_tempDir().path}/none/js'));
      expect(await cache.sweep(now: now), 0);
    });

    test('it yields to its idle context between files, and stops once the run '
        'is cancelled', () async {
      final cache = JsBytecodeCache(Directory('${_tempDir().path}/js'));
      final files = [
        for (final name in ['a', 'b', 'c', 'd'])
          _file(cache, '${_key(name)}.qbc', modified: old),
      ];
      final idle = _Context();
      expect(await cache.sweep(now: now, context: idle), 4);
      expect(idle.yields, 0, reason: 'nothing asked it to');
      final more = [
        for (final name in ['e', 'f', 'g', 'h'])
          _file(cache, '${_key(name)}.qbc', modified: old),
      ];
      final busy = _Context(shouldYield: true);
      busy.onYield = () async {
        if (busy.yields == 2) busy.isCancelled = true;
      };
      expect(await cache.sweep(now: now, context: busy), 1);
      expect(busy.yields, 2);
      expect(more.where((f) => f.existsSync()), hasLength(3));
      expect(files.where((f) => f.existsSync()), isEmpty);
    });

    test("the pool's sweep keeps a key whose write is in flight, one in flight "
        'when it began, and one written since', () async {
      final dir = _tempDir();
      final hold = Completer<void>();
      final rig = _rig(cache: dir, holdCacheWrites: hold.future);
      final cache = JsBytecodeCache(dir);
      final pinned = rig.now.subtract(const Duration(days: 31));
      // a's compile is written, but the write waits.
      final a = await rig.load('com.a');
      await rig.eventually(() => rig.pool.debugCacheWritesStarted == 1);
      final aKey = _keyOf(_plugin('com_a'), 'com_a');
      final aTmp = _file(cache, '$aKey.qbc.tmp', modified: pinned);
      final aOld = _file(cache, '$aKey.qbc', modified: pinned);
      final other = _file(cache, '${_key('other')}.qbc', modified: pinned);
      await rig.pool.sweepCache(_Context());
      expect([aTmp, aOld, other].map((f) => f.existsSync()), [
        true,
        true,
        false,
      ]);
      // The write lands while a second sweep yields. That sweep's look at the
      // file is made to come first: it began while the write was in flight.
      final landing = _Context(shouldYield: true);
      landing.onYield = () async {
        if (landing.yields > 1) return;
        hold.complete();
        await rig.eventually(() => _headerOf(aOld) == aKey);
        aOld.setLastModifiedSync(pinned);
      };
      await rig.pool.sweepCache(landing);
      expect(landing.yields, greaterThan(1));
      expect(aOld.existsSync(), isTrue, reason: 'in flight when it began');
      expect(_headerOf(aOld), aKey);
      expect(await rig.call(a, 'echo', args: ['x']), 'com_a:x');
      // b's file is a miss, so its load compiles and writes it while the
      // sweep yields. The sweep's look at it is made to come first.
      final b = await rig.open('com.b');
      final bKey = _keyOf(_plugin('com_b'), 'com_b');
      final bFile = _file(cache, '$bKey.qbc', modified: pinned);
      final idle = _Context(shouldYield: true);
      idle.onYield = () async {
        if (idle.yields > 1) return;
        await rig.pool.evalIn(b, 'com_b', _plugin('com_b'));
        await rig.eventually(() => _headerOf(bFile) == bKey);
        bFile.setLastModifiedSync(pinned);
      };
      await rig.pool.sweepCache(idle);
      expect(idle.yields, greaterThan(1));
      expect(bFile.existsSync(), isTrue, reason: 'written since it began');
      expect(_headerOf(bFile), bKey);
    });

    test("the pool's sweep does nothing without a cache", () async {
      final rig = _rig();
      await rig.pool.sweepCache(_Context());
    });
  });
}

ExtensionId _id(String packageName) =>
    ExtensionId(ExtensionSystem.skystream, packageName);

/// The namespace a one-provider package gets: its name with dots as `_`.
String _ns(String packageName) => packageName.replaceAll('.', '_');

RuntimeLimits _limits({required int jsConcurrency}) => RuntimeLimits(
  jsConcurrency: jsConcurrency,
  cs3Concurrency: 1,
  jsHeapStartMb: 64,
  jsHeapSafeMaxMb: 256,
  botCheckPages: 1,
  imageMemoryCacheMb: 32,
);

/// [namespace]'s plugin as v2's wrapper publishes one: an installer, which
/// runs no plugin code at its top level, so it may go through the cache. The
/// install script hands it the namespace's token.
String _plugin(String namespace) =>
    '''
globalThis[${jsonEncode('$kBridgeInstallerPrefix$namespace')}] = function (__ssTok) {
  var MB = 1024 * 1024;
  var held = null;
  var send = function (channel, params) {
    params.$kBridgeTokenField = __ssTok;
    return sendMessage(channel, JSON.stringify(params));
  };
  globalThis[${jsonEncode(namespace)}] = {
    echo: function (value, cb) { cb(${jsonEncode('$namespace:')} + value); },
    hang: function (cb) { return new Promise(function () {}); },
    spin: function (cb) { while (true) {} },
    need: function (mb, cb) {
      var chunks = [];
      for (var i = 0; i < mb; i++) chunks.push(new Uint8Array(MB));
      cb(chunks.length);
    },
    probe: function (mb, cb) {
      held = null;
      try { cb(new Uint8Array(mb * MB).length === mb * MB); }
      catch (e) { cb(false); }
    },
    get: function (key, cb) { cb(send('get_preference', { key: key })); },
    set: function (key, value, cb) {
      send('set_preference', { key: key, value: value });
      cb();
    }
  };
};
''';

/// [namespace]'s plugin, whose installer refuses to run once the preference
/// `broken` is `yes`: a reopen of it then fails.
String _fragilePlugin(String namespace) =>
    '''
globalThis[${jsonEncode('$kBridgeInstallerPrefix$namespace')}] = function (__ssTok) {
  var send = function (channel, params) {
    params.$kBridgeTokenField = __ssTok;
    return sendMessage(channel, JSON.stringify(params));
  };
  if (send('get_preference', { key: 'broken' }) === 'yes') {
    throw new Error('it will not install');
  }
  globalThis[${jsonEncode(namespace)}] = {
    echo: function (value, cb) { cb(${jsonEncode('$namespace:')} + value); },
    set: function (key, value, cb) {
      send('set_preference', { key: key, value: value });
      cb();
    }
  };
};
''';

/// [_plugin], whose source spins [ms] at its top level before it publishes the
/// installer: a load that takes that long.
String _slowLoad(String namespace, int ms) =>
    '''
(function () { var t0 = Date.now(); while (Date.now() - t0 < $ms) {} })();
${_plugin(namespace)}
''';

/// A key for [name]: any 64 hex digits will do.
String _key(String name) => JsBytecodeCache.keyOf(
  source: name,
  wrapperVersion: kJsWrapperVersion,
  namespace: name,
  engineVersion: 1,
  engineBuild: 'test',
);

/// The key the pool gives [source] under [namespace] on this engine: its
/// bytecode version is the first byte of a compile, made here, in the test
/// isolate, which is a test's own business.
String _keyOf(String source, String namespace) {
  final runtime = QuickJsRuntime2();
  final Uint8List bytes;
  try {
    bytes = runtime.compileToBytes(source)!;
  } finally {
    runtime.dispose();
  }
  return JsBytecodeCache.keyOf(
    source: source,
    wrapperVersion: kJsWrapperVersion,
    namespace: namespace,
    engineVersion: bytes.first,
    engineBuild: QuickJsRuntime2.engineVersion(),
  );
}

/// A file at [path] in [cache]'s folder, modified at [modified].
File _file(JsBytecodeCache cache, String path, {required DateTime modified}) {
  final file = File('${cache.dir.path}/$path')
    ..createSync(recursive: true)
    ..writeAsBytesSync(utf8.encode('not bytecode'));
  file.setLastModifiedSync(modified);
  return file;
}

/// The key a cache file opens with, or null when it holds none.
String? _headerOf(File file) {
  if (!file.existsSync()) return null;
  final bytes = file.readAsBytesSync();
  if (bytes.length < 64) return null;
  return ascii.decode(bytes.sublist(0, 64), allowInvalid: true);
}

/// The `.qbc` files in [dir].
List<File> _qbcFiles(Directory dir) => [
  if (dir.existsSync())
    for (final entry in dir.listSync())
      if (entry is File && entry.path.endsWith('.qbc')) entry,
];

Directory _tempDir() {
  final dir = Directory.systemTemp.createTempSync('sky_pool_unload_test');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return dir;
}

/// An idle run's context, which a test drives. [onYield] runs inside each
/// yield.
final class _Context implements IdleContext {
  _Context({this.shouldYield = false});

  @override
  bool shouldYield;

  @override
  bool isCancelled = false;

  int yields = 0;
  Future<void> Function()? onYield;

  @override
  Future<void> yieldNow() async {
    yields++;
    await onYield?.call();
  }
}

/// A source the pool sent a worker, as the test sees it.
final class _EvalSeen {
  const _EvalSeen(
    this.namespace, {
    required this.keyed,
    required this.fromBytes,
    this.text,
  });

  final String namespace;

  /// Whether it went through the cache.
  final bool keyed;

  /// Whether it came as cached bytecode.
  final bool fromBytes;

  /// The text of a source sent with no key: an install script.
  final String? text;
}

/// The worker's entry for these tests: [jsWorkerMain] behind a port that
/// sends the test each request the pool makes: the kinds a test reads as they
/// are, a source as an [_EvalSeen], and the rest by type name.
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
      OpenSlot() || RaiseLimit() || CloseSlot() => message,
      EvalSource(
        :final namespace,
        :final cacheKey,
        :final bytecode,
        :final source,
      ) =>
        _EvalSeen(
          namespace,
          keyed: cacheKey != null,
          fromBytes: bytecode != null,
          text: cacheKey == null ? source : null,
        ),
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

/// A pool on real recording workers with an idle time of [idleUnload], its own
/// scheduler, bridge and in-memory store, a clock the test moves, and a
/// bytecode cache in [cache] when given. With [gated], the store is a
/// [_GatedData], which can hold a reopen's preference read. Closed after the
/// test.
_Rig _rig({
  int jsConcurrency = 1,
  Duration idleUnload = _idle,
  JsMemoryPolicy? memory,
  Directory? cache,
  Future<void>? holdCacheWrites,
  bool gated = false,
}) {
  final rig = _Rig(
    jsConcurrency: jsConcurrency,
    idleUnload: idleUnload,
    memory: memory,
    cache: cache,
    holdCacheWrites: holdCacheWrites,
    gated: gated,
  );
  addTearDown(rig.close);
  return rig;
}

final class _Rig {
  _Rig({
    required int jsConcurrency,
    required Duration idleUnload,
    required JsMemoryPolicy? memory,
    required Directory? cache,
    required Future<void>? holdCacheWrites,
    required bool gated,
  }) : scheduler = LaneScheduler(
         limits: const LaneLimits(js: 4, cloudstream: 1, http: 4),
       ) {
    _sent.listen(sent.add);
    data = gated ? _GatedData(_db) : ExtensionDataStore(_db);
    failures = ExtensionFailureStore(_db);
    bridge = MainBridge(
      http: _NoHttp(),
      clearance: _NoClearance(),
      data: data,
      log: (line, {bool warning = false}) => logs.add(line),
    );
    pool = JsPool(
      scheduler: scheduler,
      limits: _limits(jsConcurrency: jsConcurrency),
      bridge: bridge,
      failures: failures,
      reportError: (worker, error, stack) => reports.add(worker),
      log: (line, {bool warning = false}) => logs.add(line),
      cache: cache == null ? null : JsBytecodeCache(cache),
      holdCacheWrites: holdCacheWrites,
      memory: memory,
      idleUnload: idleUnload,
      clock: Clock(() => now),
      spawnWorker: _spawn,
    );
  }

  final _db = AppDatabase.memory();
  final LaneScheduler scheduler;
  late final ExtensionDataStore data;
  late final ExtensionFailureStore failures;
  late final MainBridge bridge;
  late final JsPool pool;

  /// The injected clock's time, which only the test moves.
  DateTime now = DateTime.utc(2026, 11, 11, 12);

  /// Each request the pool sent a worker, in order: an [OpenSlot], a
  /// [RaiseLimit] or a [CloseSlot] as it is, a source as an [_EvalSeen], and
  /// the rest by type name.
  final sent = <Object?>[];
  final _sent = ReceivePort('unload test requests');

  /// The name of every worker the pool spawned, in order, its isolate, and
  /// the isolates that have exited.
  final spawned = <String>[];
  final isolates = <Isolate>[];
  final exited = <Isolate>{};

  /// The workers named in a `reportError`.
  final reports = <String>[];
  final logs = <String>[];

  JsPoolStats get stats => pool.stats;

  /// The store, when the rig was built gated.
  _GatedData get gate => data as _GatedData;

  List<OpenSlot> get opens => sent.whereType<OpenSlot>().toList();

  List<CloseSlot> get closes => sent.whereType<CloseSlot>().toList();

  List<RaiseLimit> get raises => sent.whereType<RaiseLimit>().toList();

  List<_EvalSeen> get evals => sent.whereType<_EvalSeen>().toList();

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
    isolates.add(isolate);
    final exits = RawReceivePort();
    exits.handler = (Object? _) {
      exited.add(isolate);
      exits.close();
    };
    isolate.addOnExitListener(exits.sendPort);
    return isolate;
  }

  Future<JsSlotRef> open(String packageName) => pool.openSlot(
    _id(packageName),
    JsSlotKind.skyStream,
    preferences: const {},
  );

  /// Opens [packageName]'s slot and loads [_plugin] as its namespace.
  Future<JsSlotRef> load(String packageName) async {
    final slot = await open(packageName);
    final namespace = _ns(packageName);
    await pool.evalIn(slot, namespace, _plugin(namespace));
    return slot;
  }

  Future<Object?> call(
    JsSlotRef slot,
    String export, {
    List<Object?> args = const [],
    Duration? timeout,
    CallScope? scope,
    CallPriority priority = CallPriority.onScreen,
  }) => pool.invoke(
    slot,
    _ns(slot.owner.id),
    export,
    args,
    priority: priority,
    scope: scope ?? CallScope(),
    timeout: timeout,
  );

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

  /// Kills the newest worker at the default priority (Ruling 2D-29), and waits
  /// until the pool has seen it go.
  Future<void> killWorker() async {
    isolates.last.kill();
    await eventually(() => !stats.positions.first.running);
  }

  Future<void> close() async {
    await pool.close();
    await scheduler.close();
    await _db.close();
    _sent.close();
  }
}

/// An extension store whose snapshot reads, the reads a reopen makes through
/// `MainBridge.preferencesOf`, are counted, and wait while it is held.
final class _GatedData extends ExtensionDataStore {
  _GatedData(super.db);

  /// The snapshot reads made so far.
  int reads = 0;
  Completer<void>? _held;

  /// Holds every snapshot read from now on, until [release].
  void hold() => _held ??= Completer<void>();

  void release() {
    _held?.complete();
    _held = null;
  }

  @override
  Future<Map<String, String>> valuesOf(String owner) async {
    reads++;
    final held = _held;
    if (held != null) await held.future;
    return super.valuesOf(owner);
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
