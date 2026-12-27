// The JS pool (plan 2D-8): workers, placement, scheduling and supervision.
// Each test runs real worker isolates on the host QuickJS library, which
// tool/check.sh points LIBQUICKJSC_TEST_PATH at. fake_async cannot drive
// isolates, so the backoff and the rest read an injected clock that the tests
// move by hand (Ruling 2D-31).
@Timeout(Duration(seconds: 120))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';

import 'package:clock/clock.dart';
import 'package:flutter_js_ng/quickjs/ffi.dart' show runtimeOpaques;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_extensions/src/js/js_worker_handle.dart'
    show JsWorkerEnd, JsWorkerHandle, JsWorkerListener, spawnJsWorker;
import 'package:sky_extensions/src/js/worker/js_slot.dart'
    show debugExtraChannels, debugSlotFreed;

void main() {
  group('placement (Ruling 2D-5)', () {
    test('two plugins on a jsConcurrency of 2 land on two workers, and a third '
        'on the less loaded one; a tie goes to the lowest index', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      expect(rig.stats.slotsPerWorker, [1, 0]);
      expect(rig.stats.workers, 1, reason: 'workers spawn lazily');
      final b = await rig.load('com.b');
      expect(rig.stats.slotsPerWorker, [1, 1]);
      expect(rig.stats.workers, 2);
      final c = await rig.load('com.c');
      expect(rig.stats.slotsPerWorker, [
        2,
        1,
      ], reason: 'a tie goes to the lowest index');
      final d = await rig.load('com.d');
      expect(rig.stats.slotsPerWorker, [2, 2]);
      await rig.pool.closeSlot(a);
      expect(rig.stats.slotsPerWorker, [1, 2]);
      final e = await rig.load('com.e');
      expect(rig.stats.slotsPerWorker, [
        2,
        2,
      ], reason: 'the less loaded worker');
      // Where each one runs (Review Focus 5): in its worker, never here.
      expect(await rig.call(b, 'where'), 'js-worker-1');
      expect(await rig.call(c, 'where'), 'js-worker-0');
      expect(await rig.call(d, 'where'), 'js-worker-1');
      expect(await rig.call(e, 'where'), 'js-worker-0');
      expect(Isolate.current.debugName, isNot(startsWith('js-worker-')));
      expect(rig.spawned, ['js-worker-0', 'js-worker-1']);
      expect(rig.reports, isEmpty);
    });

    test(
      "the pool's own spawn runs jsWorkerMain, and its calls answer",
      () async {
        final rig = _rig(jsConcurrency: 1, seam: false);
        final a = await rig.load('com.a');
        expect(await rig.call(a, 'echo', args: ['real']), 'com_a:real');
        expect(rig.stats.workers, 1);
        expect(rig.stats.openCalls, 0);
      },
    );
  });

  group('usedBytesOf (Ruling 2D-50)', () {
    test("a loaded slot reads its runtime's own bytes, and more once its "
        'plugin keeps an allocation', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      final first = await rig.pool.usedBytesOf(a);
      expect(first, greaterThan(0));
      expect(await rig.call(a, 'keep', args: [4]), 1);
      expect(
        await rig.pool.usedBytesOf(a),
        greaterThanOrEqualTo(first! + 4 * 1024 * 1024),
      );
    });

    test('a closed slot reads null, and so does a slot whose worker is gone: '
        'the read reopens nothing and starts no worker', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      await rig.pool.closeSlot(a);
      expect(await rig.pool.usedBytesOf(a), isNull);
      await rig.killWorker();
      expect(await rig.pool.usedBytesOf(b), isNull);
      expect(b.isLoaded, isFalse, reason: 'the read reopened nothing');
      expect(rig.stats.workers, 0, reason: 'the read started no worker');
      expect(rig.spawned, ['js-worker-0']);
    });

    test('the read takes no lane: it answers while the js lane is '
        'full', () async {
      final rig = _rig(jsConcurrency: 1, lane: 1);
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      final scope = CallScope();
      final held = rig.call(
        a,
        'hang',
        scope: scope,
        timeout: const Duration(seconds: 30),
      );
      await rig.eventually(() => rig.stats.openCalls == 1);
      var queuedDone = false;
      final queued = rig.call(b, 'echo', args: ['b']);
      queued.whenComplete(() => queuedDone = true).ignore();
      expect(await rig.pool.usedBytesOf(b), greaterThan(0));
      expect(queuedDone, isFalse, reason: 'the lane is still full');
      scope.cancel();
      await expectLater(held, throwsA(isA<ExtensionCancelled>()));
      expect(await queued, 'com_b:b');
    });

    test('a read sent while a call runs answers only after that call ends: '
        'the worker reads between entries', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      // A handler that spins 800 ms in Dart, inside the call's entry.
      final call = rig.call(a, 'wedge', args: [800]);
      await rig.eventually(() => rig.stats.openCalls == 1);
      final watch = Stopwatch()..start();
      final bytes = await rig.pool.usedBytesOf(a);
      expect(rig.stats.openCalls, 0, reason: 'the call answered first');
      expect(watch.elapsed, greaterThan(const Duration(milliseconds: 500)));
      expect(bytes, greaterThan(0));
      expect(await call, 'spun');
    });

    test('a read waiting when its slot closes answers null at once', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      // A handler that spins 800 ms in Dart, which the close cannot stop.
      final call = rig.call(a, 'wedge', args: [800]);
      unawaited(call.then<void>((_) {}, onError: (Object _) {}));
      await rig.eventually(() => rig.stats.openCalls == 1);
      final watch = Stopwatch()..start();
      final read = rig.pool.usedBytesOf(a);
      await rig.pool.closeSlot(a);
      expect(await read, isNull);
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 400)));
    });

    test('a read waiting when its worker dies answers null', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      // Its own outcome depends on which port the pool reads first.
      final call = rig.call(a, 'wedge', args: [600]);
      unawaited(call.then<void>((_) {}, onError: (Object _) {}));
      await rig.eventually(() => rig.stats.openCalls == 1);
      final watch = Stopwatch()..start();
      final read = rig.pool.usedBytesOf(a);
      // The default priority, beforeNextEvent: the kill lands once the call's
      // entry returns, before the worker reads the read.
      rig.isolates.single.kill();
      expect(await read, isNull);
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
      expect(rig.reports.single.$1, 'js-worker-0');
    });

    test('a read waiting in a worker held outside every entry does not hold '
        "back the wedge check: its own deadline extends nobody's", () async {
      final rig = _rig(
        jsConcurrency: 1,
        entry: _stallingWorkerMain,
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 300),
      );
      final a = await rig.load('com.a');
      // The worker's own Dart holds it 4 s, outside every entry.
      final stalled = rig.call(
        a,
        'stall',
        args: [4000],
        timeout: const Duration(milliseconds: 300),
      );
      final stalledEnds = expectLater(
        stalled,
        throwsA(isA<ExtensionTimedOut>()),
      );
      await rig.eventually(() => rig.stats.openCalls == 1);
      final watch = Stopwatch()..start();
      // Sent before the call's deadline; its own is 30 s away.
      final read = rig.pool.usedBytesOf(a);
      await stalledEnds;
      expect(await read, isNull, reason: 'the worker was abandoned');
      expect(
        watch.elapsed,
        lessThan(const Duration(milliseconds: 2500)),
        reason: "abandoned at the call's deadline, grace and confirmation",
      );
      expect(rig.reports.single.$1, 'js-worker-0');
      await rig.eventually(
        () => rig.stats.abandonedIsolates == 0,
        within: const Duration(seconds: 8),
      );
    });

    test('a read waiting when its worker is abandoned as wedged answers '
        'null', () async {
      final rig = _rig(
        jsConcurrency: 1,
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 200),
      );
      final a = await rig.load('com.a');
      // A handler that spins 3 s in Dart, which no deadline can stop.
      final call = rig.call(
        a,
        'wedge',
        args: [3000],
        timeout: const Duration(milliseconds: 300),
      );
      await rig.eventually(() => rig.stats.openCalls == 1);
      final watch = Stopwatch()..start();
      final read = rig.pool.usedBytesOf(a);
      await expectLater(call, throwsA(isA<ExtensionTimedOut>()));
      expect(await read, isNull);
      expect(
        watch.elapsed,
        lessThan(const Duration(milliseconds: 2500)),
        reason: 'abandoned before its handler returned',
      );
      expect(rig.reports.single.$1, 'js-worker-0');
      expect(rig.stats.abandonedIsolates, 1);
      await rig.eventually(
        () => rig.stats.abandonedIsolates == 0,
        within: const Duration(seconds: 8),
      );
    });
  });

  group('a runaway call (Review Focus 1)', () {
    test('fails ExtensionTimedOut at its timeout, and another plugin on the '
        'same worker then answers', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      final watch = Stopwatch()..start();
      final runaway = rig.call(a, 'spin', timeout: const Duration(seconds: 1));
      final other = rig.call(b, 'echo', args: ['x']);
      await expectLater(
        runaway,
        throwsA(
          isA<ExtensionTimedOut>().having(
            (failure) => failure.after,
            'after',
            const Duration(seconds: 1),
          ),
        ),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(await other, 'com_b:x');
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 2500)));
      expect(await rig.call(a, 'echo', args: ['again']), 'com_a:again');
      expect(
        rig.reports,
        isEmpty,
        reason: 'a runaway that its deadline stopped is no wedge',
      );
      expect(rig.stats.abandonedIsolates, 0);
      expect(rig.spawned, ['js-worker-0']);
    });
  });

  group('the wedge check (Ruling 2D-30)', () {
    test("a call that waits behind another slot's runaway is no wedge: the "
        'runaway is bounded by its own deadline', () async {
      final rig = _rig(
        jsConcurrency: 1,
        wedgeGrace: const Duration(milliseconds: 300),
      );
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      final runaway = rig.call(a, 'spin', timeout: const Duration(seconds: 2));
      // Its deadline and the grace pass long before the runaway's deadline,
      // while the worker runs the runaway and answers nothing.
      final queued = rig.call(
        b,
        'echo',
        args: ['b'],
        timeout: const Duration(milliseconds: 500),
      );
      await expectLater(queued, throwsA(isA<ExtensionTimedOut>()));
      await expectLater(runaway, throwsA(isA<ExtensionTimedOut>()));
      // Past every deadline and the grace: the worker answered both.
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(rig.reports, isEmpty, reason: 'a busy worker was taken as wedged');
      expect(rig.stats.abandonedIsolates, 0);
      expect(await rig.call(b, 'echo', args: ['after']), 'com_b:after');
      expect(rig.spawned, ['js-worker-0']);
    });
  });

  group('a worker that dies (Review Focus 3)', () {
    test('fails its pending calls ExtensionCrashed within 1 s, reports the '
        'error, and a new call succeeds on a new worker', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      final first = rig.call(a, 'hang', timeout: const Duration(seconds: 30));
      final second = rig.call(b, 'hang', timeout: const Duration(seconds: 30));
      await rig.eventually(() => rig.stats.openCalls == 2);
      final watch = Stopwatch()..start();
      // The default priority, beforeNextEvent. An immediate kill ends the whole
      // process while plugin JS is inside a channel (Ruling 2D-29).
      rig.isolates.single.kill();
      await expectLater(first, throwsA(_crashed('worker')));
      await expectLater(second, throwsA(_crashed('worker')));
      expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
      expect(rig.reports.single.$1, 'js-worker-0');
      expect(rig.stats.workers, 0);
      expect(rig.stats.openCalls, 0);
      rig.advance(const Duration(seconds: 1));
      expect(await rig.call(a, 'echo', args: ['back']), 'com_a:back');
      expect(await rig.call(b, 'echo', args: ['too']), 'com_b:too');
      expect(rig.spawned, ['js-worker-0', 'js-worker-0']);
      expect(rig.isolates, hasLength(2));
    });

    test('a slot on a dead worker reopens on its next call: its sources run '
        'again with fresh tokens, and its preferences come from the '
        'store', () async {
      final rig = _rig(jsConcurrency: 1);
      final owner = _id('com.a');
      final slot = await rig.pool.openSlot(
        owner,
        JsSlotKind.skyStream,
        preferences: await rig.bridge.preferencesOf(owner),
      );
      await rig.pool.evalIn(slot, 'com_a', _wrapped('com_a'));
      expect(await rig.call(slot, 'set', args: ['k', 'one']), isNull);
      await rig.eventually(() async => await rig.data.get('com.a:k') == 'one');
      await rig.killWorker();
      rig.advance(const Duration(seconds: 1));
      // The reopened slot's snapshot holds the plugin's own write.
      expect(await rig.call(slot, 'get', args: ['k']), 'one');
      // Main stores a write only under a token of the slot's new bridge.
      expect(await rig.call(slot, 'set', args: ['k2', 'two']), isNull);
      await rig.eventually(() async => await rig.data.get('com.a:k2') == 'two');
    });

    test('a load that failed is not run again when its slot reopens', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      await expectLater(
        rig.pool.evalIn(a, 'broken', "throw new Error('broken');"),
        throwsA(isA<ExtensionFailed>()),
      );
      await rig.killWorker();
      rig.advance(const Duration(seconds: 1));
      expect(await rig.call(a, 'echo', args: ['ok']), 'com_a:ok');
    });
  });

  group('cancel and the namespace (Ruling 2D-30)', () {
    test('a scope cancel ends the call as ExtensionCancelled at once, and the '
        "namespace's next call runs", () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      final scope = CallScope();
      final pending = rig.call(
        a,
        'hang',
        scope: scope,
        timeout: const Duration(seconds: 30),
      );
      await rig.eventually(() => rig.stats.openCalls == 1);
      final watch = Stopwatch()..start();
      scope.cancel();
      await expectLater(pending, throwsA(isA<ExtensionCancelled>()));
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 200)));
      await rig.eventually(() => rig.stats.openCalls == 0);
      expect(await rig.call(a, 'echo', args: ['next']), 'com_a:next');
    });

    test('calls of one namespace never overlap, and two namespaces of one slot '
        'do', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      final peaks = await Future.wait([
        for (var i = 0; i < 5; i++) rig.call(a, 'slow'),
      ]);
      expect(peaks, everyElement(1));
      final xy = await rig.load('com.xy', namespaces: ['x', 'y']);
      final both = await Future.wait([
        rig.call(xy, 'slow', namespace: 'x'),
        rig.call(xy, 'slow', namespace: 'y'),
      ]);
      expect(both, contains(2), reason: 'namespaces are serialised apart');
    });

    test('a call that gives up before its turn lets the next one start only '
        'after the running one ends', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      final first = rig.call(a, 'hold', args: [300]);
      final scope = CallScope();
      final second = rig.call(a, 'hold', args: [300], scope: scope);
      final third = rig.call(a, 'hold', args: [300]);
      await rig.eventually(() => rig.stats.openCalls == 1);
      scope.cancel();
      await expectLater(second, throwsA(isA<ExtensionCancelled>()));
      expect(await first, 1);
      expect(await third, 1, reason: 'the third call overlapped the first');
    });

    test("a call's requests are cancelled when it times out, and when its "
        'caller cancels it: its openCall ends', () async {
      final rig = _rig(jsConcurrency: 1);
      final slot = await rig.pool.openSlot(
        _id('com.a'),
        JsSlotKind.skyStream,
        preferences: const {},
      );
      await rig.pool.evalIn(slot, 'com_a', _wrapped('com_a'));
      final timedOut = rig.call(
        slot,
        'fetch',
        args: ['https://a.test/1'],
        timeout: const Duration(milliseconds: 300),
      );
      await rig.eventually(() => rig.http.scopes.length == 1);
      expect(rig.http.scopes.single.isCancelled, isFalse);
      await expectLater(timedOut, throwsA(isA<ExtensionTimedOut>()));
      await rig.eventually(() => rig.http.scopes.single.isCancelled);
      final scope = CallScope();
      final cancelled = rig.call(
        slot,
        'fetch',
        args: ['https://a.test/2'],
        scope: scope,
      );
      await rig.eventually(() => rig.http.scopes.length == 2);
      expect(rig.http.scopes.last.isCancelled, isFalse);
      scope.cancel();
      await expectLater(cancelled, throwsA(isA<ExtensionCancelled>()));
      await rig.eventually(() => rig.http.scopes.last.isCancelled);
    });
  });

  group('spawning', () {
    test('a failed spawn fails ExtensionCrashed(spawn), and nothing runs on '
        'the calling isolate', () async {
      final rig = _rig(jsConcurrency: 1);
      rig.failSpawn = IsolateSpawnException('injected');
      final engines = runtimeOpaques.length;
      await expectLater(
        rig.pool.openSlot(
          _id('com.a'),
          JsSlotKind.skyStream,
          preferences: const {},
        ),
        throwsA(_crashed('spawn')),
      );
      expect(
        runtimeOpaques.length,
        engines,
        reason: 'a runtime was built on the calling isolate',
      );
      expect(rig.stats.workers, 0);
      expect(rig.stats.slotsPerWorker, [0]);
      expect(rig.reports.single.$1, 'js-worker-0');
      expect(
        rig.position.restartAt,
        rig.now.add(const Duration(seconds: 1)),
        reason: 'a failed spawn counts as an exit',
      );
      rig.failSpawn = null;
      rig.advance(const Duration(seconds: 1));
      final a = await rig.load('com.a');
      expect(await rig.call(a, 'echo', args: ['up']), 'com_a:up');
    });
  });

  group('resize', () {
    test('to 1 stops new placements on a second worker, which keeps its slots '
        'until it empties', () async {
      final rig = _rig();
      await rig.load('com.a');
      final b = await rig.load('com.b');
      await rig.load('com.c');
      expect(rig.stats.slotsPerWorker, [2, 1]);
      rig.pool.resize(_limits(jsConcurrency: 1));
      await rig.load('com.d');
      expect(rig.stats.slotsPerWorker, [
        3,
        1,
      ], reason: 'not the less loaded second worker');
      expect(
        await rig.call(b, 'where'),
        'js-worker-1',
        reason: 'no slot moves',
      );
      await rig.pool.closeSlot(b);
      await rig.eventually(() => rig.stats.workers == 1);
      expect(rig.stats.slotsPerWorker, [3]);
      rig.pool.resize(_limits(jsConcurrency: 2));
      final e = await rig.load('com.e');
      expect(rig.stats.slotsPerWorker, [3, 1]);
      expect(await rig.call(e, 'where'), 'js-worker-1');
      expect(rig.reports, isEmpty);
    });
  });

  group('the backoff and the rest (Ruling 2D-31)', () {
    test('restarts wait 1 s, then 5 s; three exits within 60 s rest the worker '
        '5 minutes, and the rest resets the streak', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      await rig.killWorker();
      expect(rig.position.restartAt, rig.now.add(const Duration(seconds: 1)));
      rig.advance(const Duration(seconds: 1));
      expect(await rig.call(a, 'echo', args: ['1']), 'com_a:1');
      await rig.killWorker();
      expect(rig.position.restartAt, rig.now.add(const Duration(seconds: 5)));
      rig.advance(const Duration(seconds: 5));
      expect(await rig.call(a, 'echo', args: ['2']), 'com_a:2');
      await rig.killWorker();
      expect(
        rig.position.restingUntil,
        rig.now.add(const Duration(minutes: 5)),
      );
      final spawns = rig.spawned.length;
      await expectLater(
        rig.call(a, 'echo', args: ['3']),
        throwsA(_crashed('worker')),
      );
      await expectLater(
        rig.pool.openSlot(
          _id('com.b'),
          JsSlotKind.skyStream,
          preferences: const {},
        ),
        throwsA(_crashed('worker')),
        reason: 'every worker rests',
      );
      expect(rig.spawned, hasLength(spawns), reason: 'a rest starts nothing');
      rig.advance(const Duration(minutes: 5));
      expect(await rig.call(a, 'echo', args: ['4']), 'com_a:4');
      await rig.killWorker();
      expect(
        rig.position.restartAt,
        rig.now.add(const Duration(seconds: 1)),
        reason: 'the rest reset the streak',
      );
    });

    test('the third step is 30 s, and a worker up 60 s resets the '
        'streak', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      await rig.killWorker();
      rig.advance(const Duration(seconds: 1));
      expect(await rig.call(a, 'echo', args: ['1']), 'com_a:1');
      rig.advance(const Duration(seconds: 49));
      await rig.killWorker();
      expect(rig.position.restartAt, rig.now.add(const Duration(seconds: 5)));
      rig.advance(const Duration(seconds: 5));
      expect(await rig.call(a, 'echo', args: ['2']), 'com_a:2');
      rig.advance(const Duration(seconds: 45));
      // Two of the three exits fall within 60 s: no rest.
      await rig.killWorker();
      expect(rig.position.restingUntil, isNull);
      expect(rig.position.restartAt, rig.now.add(const Duration(seconds: 30)));
      rig.advance(const Duration(seconds: 30));
      expect(await rig.call(a, 'echo', args: ['3']), 'com_a:3');
      rig.advance(const Duration(seconds: 60));
      await rig.killWorker();
      expect(rig.position.restartAt, rig.now.add(const Duration(seconds: 1)));
    });

    test('a call during the backoff waits out the rest of it, and the calls '
        'waiting on one worker share one spawn', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      await rig.killWorker();
      rig.advance(const Duration(milliseconds: 700));
      final watch = Stopwatch()..start();
      final answers = await Future.wait([
        rig.call(a, 'echo', args: ['a']),
        rig.call(b, 'echo', args: ['b']),
      ]);
      expect(answers, ['com_a:a', 'com_b:b']);
      expect(
        watch.elapsed,
        greaterThanOrEqualTo(const Duration(milliseconds: 250)),
        reason: '300 ms of the backoff were left',
      );
      expect(rig.spawned, ['js-worker-0', 'js-worker-0']);
    });

    test('close() does not wait out a backoff: a call waiting on one ends '
        'cancelled at once, and nothing starts', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      await rig.killWorker();
      rig.advance(const Duration(seconds: 1));
      expect(await rig.call(a, 'echo', args: ['1']), 'com_a:1');
      // The second exit: the next start waits 5 s.
      await rig.killWorker();
      final waiting = rig.call(a, 'echo', args: ['2']);
      final ends = expectLater(waiting, throwsA(isA<ExtensionCancelled>()));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final watch = Stopwatch()..start();
      await rig.pool.close();
      await ends;
      expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
      expect(rig.spawned, hasLength(2), reason: 'a worker started after close');
    });

    test("a dead worker's slots stay pinned to it: while it rests they fail "
        'at once, the other worker serves on, and new slots go '
        'there', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      for (var exit = 1; exit <= 3; exit++) {
        await rig.killWorker();
        if (exit == 3) break;
        rig.advance(const Duration(seconds: 5));
        expect(
          await rig.call(a, 'where'),
          'js-worker-0',
          reason: 'it reopens on its own worker',
        );
      }
      expect(rig.stats.positions.first.restingUntil, isNotNull);
      await expectLater(rig.call(a, 'echo'), throwsA(_crashed('worker')));
      expect(await rig.call(b, 'where'), 'js-worker-1');
      final c = await rig.load('com.c');
      expect(
        await rig.call(c, 'where'),
        'js-worker-1',
        reason: 'a new slot skips the resting worker',
      );
    });
  });

  group('a wedged worker (Rulings 2D-29 and 2D-30)', () {
    test('is abandoned: its calls fail wedged, a new worker serves the next '
        'call, and the abandoned isolate exits once its handler '
        'returns', () async {
      final rig = _rig(
        jsConcurrency: 1,
        wedgeGrace: const Duration(milliseconds: 400),
        wedgeConfirmation: const Duration(milliseconds: 300),
      );
      final w = await rig.load('com.w');
      final v = await rig.load('com.v');
      final watch = Stopwatch()..start();
      // A handler that spins 3 s in Dart, which no deadline can stop.
      await expectLater(
        rig.call(
          w,
          'wedge',
          args: [3000],
          timeout: const Duration(milliseconds: 300),
        ),
        throwsA(isA<ExtensionTimedOut>()),
      );
      // Sent after the stuck call's deadline, it waits in the stuck worker.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final stuck = rig.call(v, 'echo', args: ['v']);
      await expectLater(stuck, throwsA(_crashed('wedged')));
      expect(
        watch.elapsed,
        lessThan(const Duration(milliseconds: 2500)),
        reason: 'abandoned well before its handler returned',
      );
      expect(rig.reports, hasLength(1));
      expect(rig.reports.single.$1, 'js-worker-0');
      expect(
        rig.reports.single.$2,
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'js-worker-0 wedged',
        ),
      );
      expect(rig.stats.abandonedIsolates, 1);
      expect(rig.stats.workers, 0);
      rig.advance(const Duration(seconds: 1));
      expect(await rig.call(v, 'echo', args: ['again']), 'com_v:again');
      expect(rig.spawned, ['js-worker-0', 'js-worker-0']);
      expect(rig.stats.abandonedIsolates, 1, reason: 'its handler still spins');
      await rig.eventually(
        () => rig.stats.abandonedIsolates == 0,
        within: const Duration(seconds: 8),
      );
      expect(
        watch.elapsed,
        greaterThan(const Duration(milliseconds: 2900)),
        reason: 'it exits once its handler returns, and not before',
      );
    });

    test('a package that wedges a worker twice is refused for the rest of the '
        'session, with a failure row', () async {
      final rig = _rig(
        jsConcurrency: 1,
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 300),
      );
      final w = await rig.load('com.w');
      Future<void> wedge() async {
        final reports = rig.reports.length;
        await expectLater(
          rig.call(
            w,
            'wedge',
            args: [1500],
            timeout: const Duration(milliseconds: 200),
          ),
          throwsA(isA<ExtensionTimedOut>()),
        );
        await rig.eventually(() => rig.reports.length == reports + 1);
      }

      await wedge();
      expect(rig.stats.abandonedIsolates, 1);
      rig.advance(const Duration(seconds: 1));
      // Reopened first, so the wedge's 200 ms is for the wedge alone, and not
      // for a worker's spawn as well.
      expect(await rig.call(w, 'echo', args: ['x']), 'com_w:x');
      await wedge();
      expect(rig.stats.abandonedIsolates, greaterThanOrEqualTo(1));
      final spawns = rig.spawned.length;
      await expectLater(
        rig.call(w, 'echo', args: ['no']),
        throwsA(_crashed('wedged')),
      );
      await expectLater(
        rig.pool.evalIn(w, 'com_w', _plugin('com_w')),
        throwsA(_crashed('wedged')),
      );
      await expectLater(
        rig.pool.openSlot(
          _id('com.w'),
          JsSlotKind.skyStream,
          preferences: const {},
        ),
        throwsA(_crashed('wedged')),
      );
      expect(
        rig.spawned,
        hasLength(spawns),
        reason: 'a refused package starts nothing',
      );
      await rig.eventually(() async => (await rig.failures.list()).isNotEmpty);
      final row = (await rig.failures.list()).single;
      expect(row.id, _id('com.w'));
      expect(row.kind, ExtensionFailureKinds.load);
      expect(loadFaultOf(row.message).fault.code, CatalogFaultCode.hung);
      // The switch takes the row away; whoever registers it gives it back,
      // once, and only to one that is refused.
      await rig.pool.keepRefusal(_id('com.w'));
      expect((await rig.failures.list()).single, row);
      await rig.failures.clear(_id('com.w'));
      await rig.pool.keepRefusal(_id('com.o'));
      expect(await rig.failures.list(), isEmpty);
      await rig.pool.keepRefusal(_id('com.w'));
      expect((await rig.failures.list()).single.message, row.message);
      // Another package still runs.
      rig.advance(const Duration(seconds: 5));
      final other = await rig.load('com.o');
      expect(await rig.call(other, 'echo', args: ['ok']), 'com_o:ok');
      await rig.eventually(
        () => rig.stats.abandonedIsolates == 0,
        within: const Duration(seconds: 8),
      );
    });
  });

  group('blame and freezes (Ruling 2D-32)', () {
    test('the wedging call is the second sent to its worker, and its own '
        'package is charged', () async {
      final rig = _rig(
        jsConcurrency: 1,
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 300),
      );
      final a = await rig.load('com.a');
      final w = await rig.load('com.w');
      // Sent first, and given longer: it waits behind the wedge.
      final waiting = rig.call(a, 'hang', timeout: const Duration(seconds: 1));
      final aEnds = expectLater(waiting, throwsA(_crashed('wedged')));
      final wedging = rig.call(
        w,
        'wedge',
        args: [2500],
        timeout: const Duration(milliseconds: 300),
      );
      await expectLater(wedging, throwsA(isA<ExtensionTimedOut>()));
      await aEnds;
      expect(rig.stats.wedges, {_id('com.w'): 1});
      await rig.eventually(() => rig.stats.abandonedIsolates == 0);
    });

    test("the culprit's call is cancelled before the check, and the culprit "
        'is still charged', () async {
      final rig = _rig(
        jsConcurrency: 1,
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 300),
      );
      final a = await rig.load('com.a');
      final w = await rig.load('com.w');
      final scope = CallScope();
      final wedging = rig.call(
        w,
        'wedge',
        args: [2500],
        scope: scope,
        timeout: const Duration(milliseconds: 500),
      );
      await rig.eventually(() => rig.stats.openCalls == 1);
      final waiting = rig.call(
        a,
        'hang',
        timeout: const Duration(milliseconds: 300),
      );
      await rig.eventually(() => rig.stats.openCalls == 2);
      scope.cancel();
      await expectLater(wedging, throwsA(isA<ExtensionCancelled>()));
      await expectLater(waiting, throwsA(isA<ExtensionTimedOut>()));
      await rig.eventually(() => rig.reports.isNotEmpty);
      expect(rig.stats.wedges, {_id('com.w'): 1});
      await rig.eventually(() => rig.stats.abandonedIsolates == 0);
    });

    test("a stalled pool isolate is no wedge: a call's answer that waited "
        'behind its timers still counts', () async {
      final rig = _rig(
        jsConcurrency: 1,
        wedgeGrace: const Duration(milliseconds: 300),
      );
      final a = await rig.load('com.a');
      final pending = rig.call(
        a,
        'hang',
        timeout: const Duration(milliseconds: 300),
      );
      final ends = expectLater(pending, throwsA(isA<ExtensionTimedOut>()));
      await rig.eventually(() => rig.stats.openCalls == 1);
      // The pool's isolate stalls for 1 s, as a long frame or a freeze holds
      // it. The worker answers meanwhile; the answer waits in its queue.
      final stall = Stopwatch()..start();
      while (stall.elapsed < const Duration(seconds: 1)) {}
      await ends;
      await Future<void>.delayed(const Duration(milliseconds: 800));
      expect(rig.reports, isEmpty);
      expect(rig.stats.wedges, isEmpty);
      expect(rig.stats.abandonedIsolates, 0);
      expect(await rig.call(a, 'echo', args: ['after']), 'com_a:after');
      expect(rig.spawned, ['js-worker-0'], reason: 'the same worker serves on');
    });

    test('a check held up more than 1 s decides only after its confirmation: '
        'a worker that recovers by then serves on', () async {
      final rig = _rig(
        jsConcurrency: 1,
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 500),
      );
      final w = await rig.load('com.w');
      // Its channel holds the worker for 2.2 s, past its deadline and the
      // grace, while the pool's isolate stalls for 2 s: the first check
      // runs 1.4 s late, and sees the worker still inside the call.
      final held = rig.call(
        w,
        'wedge',
        args: [2200],
        timeout: const Duration(milliseconds: 300),
      );
      final ends = expectLater(held, throwsA(isA<ExtensionTimedOut>()));
      await rig.eventually(() => rig.stats.openCalls == 1);
      final stall = Stopwatch()..start();
      while (stall.elapsed < const Duration(seconds: 2)) {}
      await ends;
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      expect(rig.reports, isEmpty, reason: 'a late check abandoned it');
      expect(await rig.call(w, 'echo', args: ['on']), 'com_w:on');
      expect(rig.spawned, ['js-worker-0']);
    });

    test('an on-time look at a worker held outside every entry decides only '
        'after the confirmation: one that answers by then serves on', () async {
      final rig = _rig(
        jsConcurrency: 1,
        entry: _stallingWorkerMain,
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(seconds: 1),
      );
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      final waiting = rig.call(
        a,
        'hang',
        timeout: const Duration(milliseconds: 300),
      );
      final waitingEnds = expectLater(
        waiting,
        throwsA(isA<ExtensionTimedOut>()),
      );
      await rig.eventually(() => rig.stats.openCalls == 1);
      // The worker's own Dart holds it 900 ms, past the first look, as a
      // worker frozen with the app would sit there.
      final stalled = rig.call(
        b,
        'stall',
        args: [900],
        timeout: const Duration(milliseconds: 300),
      );
      final stalledEnds = expectLater(
        stalled,
        throwsA(isA<ExtensionTimedOut>()),
      );
      await waitingEnds;
      await stalledEnds;
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      expect(rig.reports, isEmpty, reason: 'abandoned before it could answer');
      expect(await rig.call(a, 'echo', args: ['on']), 'com_a:on');
      expect(rig.spawned, ['js-worker-0']);
    });

    test('a worker held outside every entry is abandoned, and nobody is '
        'charged', () async {
      final rig = _rig(
        jsConcurrency: 1,
        entry: _stallingWorkerMain,
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 500),
      );
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      final waiting = rig.call(
        a,
        'hang',
        timeout: const Duration(milliseconds: 300),
      );
      final waitingEnds = expectLater(
        waiting,
        throwsA(isA<ExtensionTimedOut>()),
      );
      await rig.eventually(() => rig.stats.openCalls == 1);
      final stalled = rig.call(
        b,
        'stall',
        args: [3000],
        timeout: const Duration(milliseconds: 300),
      );
      final stalledEnds = expectLater(
        stalled,
        throwsA(isA<ExtensionTimedOut>()),
      );
      await waitingEnds;
      await stalledEnds;
      // Sent after both deadlines, it waits in the stuck worker.
      final stuck = rig.call(a, 'echo', args: ['x']);
      await expectLater(stuck, throwsA(_crashed('wedged')));
      expect(rig.reports.single.$1, 'js-worker-0');
      expect(
        rig.reports.single.$2,
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'js-worker-0 wedged',
        ),
      );
      expect(rig.stats.wedges, isEmpty, reason: 'it was inside no entry');
      expect(rig.stats.abandonedIsolates, 1);
      await rig.eventually(
        () => rig.stats.abandonedIsolates == 0,
        within: const Duration(seconds: 8),
      );
    });

    test("an idle slot's runaway job does not get a short call on another slot "
        'taken for a wedge', () async {
      final rig = _rig(
        jsConcurrency: 1,
        wedgeGrace: const Duration(milliseconds: 300),
      );
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      // It answers at once, and leaves a job that runs away with no call
      // open: the slow pump runs it under the idle budget, 30 s.
      expect(await rig.call(a, 'leaveRunaway'), 'left');
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      final queued = rig.call(
        b,
        'echo',
        args: ['b'],
        timeout: const Duration(milliseconds: 500),
      );
      await expectLater(queued, throwsA(isA<ExtensionTimedOut>()));
      await Future<void>.delayed(const Duration(milliseconds: 1000));
      expect(rig.reports, isEmpty, reason: 'a busy worker was taken as wedged');
      expect(rig.stats.abandonedIsolates, 0);
    });
  });

  group('supervision guards', () {
    test("the pool's own spawner reports a killed worker under its name, and "
        'its calls fail within 1 s', () async {
      final rig = _rig(jsConcurrency: 1, spawn: spawnJsWorker);
      final a = await rig.load('com.a');
      final pending = rig.call(a, 'hang', timeout: const Duration(seconds: 30));
      final ends = expectLater(pending, throwsA(_crashed('worker')));
      await rig.eventually(() => rig.stats.openCalls == 1);
      final watch = Stopwatch()..start();
      rig.isolates.single.kill();
      await ends;
      expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
      expect(rig.reports, hasLength(1));
      expect(rig.reports.single.$1, 'js-worker-0');
      // The name the pool handed the spawner, which spawnJsWorker gives the
      // isolate as its debugName. (A spawned Isolate object carries none.)
      expect(rig.spawned, ['js-worker-0']);
    });

    test("a worker's uncaught error fails its calls, and is reported as the "
        'VM sent it', () async {
      final rig = _rig(jsConcurrency: 1, entry: _crashingWorkerMain);
      final a = await rig.load('com.a');
      await expectLater(
        rig.call(a, 'hang', timeout: const Duration(seconds: 30)),
        throwsA(_crashed('worker')),
      );
      expect(rig.reports.single.$1, 'js-worker-0');
      expect('${rig.reports.single.$2}', contains('the worker broke'));
    });

    test('a spawner that throws at once fails crashed: spawn, counts as an '
        'exit, and is reported', () async {
      final rig = _rig(
        jsConcurrency: 1,
        rawSpawn: (
          events, {
          required onExit,
          required onError,
          required debugName,
        }) => throw IsolateSpawnException('thrown at once'),
      );
      await expectLater(
        rig.pool.openSlot(
          _id('com.a'),
          JsSlotKind.skyStream,
          preferences: const {},
        ),
        throwsA(_crashed('spawn')),
      );
      expect(rig.position.restartAt, rig.now.add(const Duration(seconds: 1)));
      expect(rig.reports.single.$1, 'js-worker-0');
      expect('${rig.reports.single.$2}', contains('thrown at once'));
    });

    test("a worker keeps no owner of the slots it has closed", () async {
      final rig = _rig(jsConcurrency: 1);
      final keep = await rig.load('com.keep');
      for (var i = 0; i < 30; i++) {
        final slot = await rig.load('com.c$i');
        expect(await rig.call(slot, 'echo', args: ['$i']), 'com_c$i:$i');
        await rig.pool.closeSlot(slot);
      }
      // An answer to a request sent after the last CloseSlot: the worker has
      // handled it.
      expect(await rig.call(keep, 'echo', args: ['on']), 'com_keep:on');
      expect(rig.pool.debugOwnerRecords, lessThanOrEqualTo(2));
    });

    test('a worker that never sends WorkerReady fails crashed: spawn, counts '
        'as an exit, and is killed', () async {
      final rig = _rig(
        jsConcurrency: 1,
        entry: _silentWorkerMain,
        readyTimeout: const Duration(milliseconds: 300),
      );
      final watch = Stopwatch()..start();
      await expectLater(
        rig.pool.openSlot(
          _id('com.a'),
          JsSlotKind.skyStream,
          preferences: const {},
        ),
        throwsA(_crashed('spawn')),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(rig.position.restartAt, rig.now.add(const Duration(seconds: 1)));
      expect(rig.reports.single.$1, 'js-worker-0');
      await rig.eventually(() => rig.exited.contains(rig.isolates.single));
    });

    test('a spawn that never returns, as when the VM never starts the '
        'isolate, fails at the ready timeout', () async {
      final rig = _rig(
        jsConcurrency: 1,
        readyTimeout: const Duration(milliseconds: 300),
        spawn: (
          events, {
          required onExit,
          required onError,
          required debugName,
        }) => Completer<Isolate>().future,
      );
      await expectLater(
        rig.pool
            .openSlot(_id('com.a'), JsSlotKind.skyStream, preferences: const {})
            .timeout(const Duration(seconds: 5)),
        throwsA(_crashed('spawn')),
      );
    });

    test(
      'an isolate that comes up after its ready timeout is killed',
      () async {
        final rig = _rig(
          jsConcurrency: 1,
          readyTimeout: const Duration(milliseconds: 300),
          spawn:
              (
                events, {
                required onExit,
                required onError,
                required debugName,
              }) async {
                await Future<void>.delayed(const Duration(milliseconds: 700));
                return Isolate.spawn(
                  _testWorkerMain,
                  events,
                  onExit: onExit,
                  onError: onError,
                  errorsAreFatal: true,
                  debugName: debugName,
                );
              },
        );
        await expectLater(
          rig.pool.openSlot(
            _id('com.a'),
            JsSlotKind.skyStream,
            preferences: const {},
          ),
          throwsA(_crashed('spawn')),
        );
        await rig.eventually(() => rig.isolates.isNotEmpty);
        await rig.eventually(() => rig.exited.contains(rig.isolates.single));
      },
    );
  });

  group('the lane (Ruling 2D-33)', () {
    test('a call waiting for its busy namespace holds no lane slot', () async {
      final rig = _rig(lane: 2);
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      final first = rig.call(a, 'hold', args: [800]);
      await rig.eventually(() => rig.stats.openCalls == 1);
      final second = rig.call(a, 'hold', args: [10]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final watch = Stopwatch()..start();
      expect(await rig.call(b, 'echo', args: ['b']), 'com_b:b');
      expect(
        watch.elapsed,
        lessThan(const Duration(milliseconds: 400)),
        reason: 'one namespace filled the lane',
      );
      await first;
      await second;
    });

    test("a call's timeout counts from its start in the lane, not from its "
        'wait for the namespace', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      final first = rig.call(a, 'hold', args: [600]);
      await rig.eventually(() => rig.stats.openCalls == 1);
      // It waits 600 ms for its turn, twice its own timeout.
      expect(
        await rig.call(
          a,
          'echo',
          args: ['x'],
          timeout: const Duration(milliseconds: 300),
        ),
        'com_a:x',
      );
      await first;
    });

    test("a call runs on the scheduler's js lane", () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      final scope = CallScope();
      final pending = rig.call(a, 'hang', scope: scope);
      final ends = expectLater(pending, throwsA(isA<ExtensionCancelled>()));
      await rig.eventually(() => rig.stats.openCalls == 1);
      expect(rig.scheduler.stats.running(ExtensionLane.js), 1);
      expect(rig.scheduler.stats.running(ExtensionLane.http), 0);
      scope.cancel();
      await ends;
    });

    test(
      'the lane is free at the timeout, before the worker answers',
      () async {
        final rig = _rig(lane: 1);
        final w = await rig.load('com.w');
        final o = await rig.load('com.o');
        // Its channel holds its worker 1 s, past its 300 ms timeout.
        await expectLater(
          rig.call(
            w,
            'wedge',
            args: [1000],
            timeout: const Duration(milliseconds: 300),
          ),
          throwsA(isA<ExtensionTimedOut>()),
        );
        final watch = Stopwatch()..start();
        expect(await rig.call(o, 'echo', args: ['o']), 'com_o:o');
        expect(
          watch.elapsed,
          lessThan(const Duration(milliseconds: 400)),
          reason: 'the lane waited for the stuck worker',
        );
      },
    );

    test("CancelCall goes to the worker on the caller's cancel, and never on "
        'a timeout', () async {
      final rig = _rig(jsConcurrency: 1, entry: _recordingWorkerMain);
      final a = await rig.load('com.a');
      await expectLater(
        rig.call(a, 'hang', timeout: const Duration(milliseconds: 300)),
        throwsA(isA<ExtensionTimedOut>()),
      );
      await rig.eventually(() => rig.stats.openCalls == 0);
      final scope = CallScope();
      final cancelled = rig.call(a, 'hang', scope: scope);
      final ends = expectLater(cancelled, throwsA(isA<ExtensionCancelled>()));
      await rig.eventually(() => rig.stats.openCalls == 1);
      scope.cancel();
      await ends;
      final seen = '${await rig.call(a, 'requests')}'.split(',');
      expect(seen.where((type) => type == 'CancelCall'), hasLength(1));
    });
  });

  group('priorities within a namespace (Ruling 2D-34)', () {
    test("a person's call starts before its plugin's queued background call, "
        "and before the other plugins' background calls", () async {
      final rig = _rig(lane: 2);
      final plugins = [for (var i = 0; i < 6; i++) await rig.load('com.p$i')];
      final ended = <String>[];
      final background = [
        for (final (i, plugin) in plugins.indexed)
          rig
              .call(
                plugin,
                'hold',
                args: [400],
                priority: CallPriority.background,
              )
              .then((_) => ended.add('background $i')),
      ];
      // The lane keeps a slot for people: one background call runs.
      await rig.eventually(() => rig.stats.openCalls == 1);
      final watch = Stopwatch()..start();
      expect(await rig.call(plugins[4], 'echo', args: ['now']), 'com_p4:now');
      ended.add('person');
      expect(
        watch.elapsed,
        lessThan(const Duration(milliseconds: 300)),
        reason: "it waited for its plugin's queued background call",
      );
      await Future.wait(background);
      expect(ended.first, 'person');
    });

    test("a person's call is not held by its plugin's background call that a "
        'paused scheduler holds back', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      rig.scheduler.pause();
      final held = rig.call(
        a,
        'echo',
        args: ['later'],
        priority: CallPriority.background,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        await rig
            .call(a, 'echo', args: ['now'])
            .timeout(const Duration(seconds: 5)),
        'com_a:now',
      );
      rig.scheduler.resume();
      expect(await held, 'com_a:later');
    });
  });

  group('closing, refusal and placement', () {
    test('closeSlot ends a call waiting for its slot to reopen at once, and '
        'never runs its sources again', () async {
      final rig = _rig(jsConcurrency: 1, entry: _recordingWorkerMain);
      final a = await rig.load('com.a');
      await rig.killWorker();
      // The restart waits out its 1 s backoff: the clock does not move.
      final waiting = rig.call(a, 'echo', args: ['x']);
      final ends = expectLater(waiting, throwsA(isA<ExtensionCancelled>()));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final watch = Stopwatch()..start();
      await rig.pool.closeSlot(a);
      await ends;
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 200)));
      // A slot opened on the restarted worker reads what it was sent.
      final f = await rig.load('com.f');
      final seen = '${await rig.call(f, 'requests')}'.split(',');
      expect(
        seen.where((type) => type == 'OpenSlot'),
        hasLength(1),
        reason: "the closed slot's sources ran again",
      );
    });

    test("a refused package's calls on other workers fail wedged, not "
        'cancelled', () async {
      final rig = _rig(
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 300),
      );
      final w = await rig.load('com.w');
      final elsewhere = await rig.pool.openSlot(
        _id('com.w'),
        JsSlotKind.skyStream,
        preferences: const {},
      );
      // A namespace of its own: calls of one namespace run one at a time,
      // whichever slot they are in (Ruling 2D-34).
      await rig.pool.evalIn(elsewhere, 'com_w_other', _plugin('com_w_other'));
      expect(rig.stats.slotsPerWorker, [1, 1]);
      Future<void> wedge() async {
        final reports = rig.reports.length;
        await expectLater(
          rig.call(
            w,
            'wedge',
            args: [1500],
            timeout: const Duration(milliseconds: 200),
          ),
          throwsA(isA<ExtensionTimedOut>()),
        );
        await rig.eventually(() => rig.reports.length == reports + 1);
      }

      await wedge();
      rig.advance(const Duration(seconds: 1));
      final pending = rig.call(elsewhere, 'hang', namespace: 'com_w_other');
      final ends = expectLater(pending, throwsA(_crashed('wedged')));
      await rig.eventually(() => rig.stats.openCalls == 1);
      // Reopened first, so the wedge's 200 ms is for the wedge alone.
      expect(await rig.call(w, 'echo', args: ['x']), 'com_w:x');
      await wedge();
      await ends;
      await rig.eventually(() => rig.stats.abandonedIsolates == 0);
    });

    test("a refused package's runtimes on other workers are killed as they "
        'are freed (Ruling 2D-6b)', () async {
      final rig = _rig(
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 300),
      );
      final w = await rig.load('com.w');
      final elsewhere = await rig.pool.openSlot(
        _id('com.w'),
        JsSlotKind.skyStream,
        preferences: const {},
      );
      await rig.pool.evalIn(elsewhere, 'com_w_other', _plugin('com_w_other'));
      expect(rig.stats.slotsPerWorker, [1, 1]);
      final flag = Pointer<Int32>.fromAddress(elsewhere.debugKillFlagAddress!);
      Future<void> wedge() async {
        final reports = rig.reports.length;
        await expectLater(
          rig.call(
            w,
            'wedge',
            args: [1500],
            timeout: const Duration(milliseconds: 200),
          ),
          throwsA(isA<ExtensionTimedOut>()),
        );
        await rig.eventually(() => rig.reports.length == reports + 1);
      }

      await wedge();
      expect(flag.value, 0, reason: 'its worker was not the wedged one');
      rig.advance(const Duration(seconds: 1));
      // Reopened first, so the wedge's 200 ms is for the wedge alone.
      expect(await rig.call(w, 'echo', args: ['x']), 'com_w:x');
      await wedge();
      await rig.eventually(() => !elsewhere.isLoaded);
      expect(flag.value, 1, reason: 'refused, and freed for good');
      await rig.eventually(() => rig.stats.abandonedIsolates == 0);
    });

    test('an abandon sets the kill flag of each slot of its worker, and of no '
        'other', () async {
      final rig = _rig(
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 300),
      );
      final w = await rig.load('com.w');
      final o = await rig.load('com.o');
      final v = await rig.load('com.v');
      final flags = [
        for (final slot in [w, v, o])
          Pointer<Int32>.fromAddress(slot.debugKillFlagAddress!),
      ];
      expect([for (final flag in flags) flag.value], [0, 0, 0]);
      await expectLater(
        rig.call(
          w,
          'wedge',
          args: [1500],
          timeout: const Duration(milliseconds: 200),
        ),
        throwsA(isA<ExtensionTimedOut>()),
      );
      await rig.eventually(() => rig.reports.isNotEmpty);
      expect([for (final flag in flags) flag.value], [1, 1, 0]);
      await rig.eventually(() => rig.stats.abandonedIsolates == 0);
    });

    test('a reopen that cannot be placed, when every worker rests, leaves the '
        'slot where it was', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      rig.pool.resize(_limits(jsConcurrency: 1));
      await rig.killWorker(index: 1);
      for (var exit = 1; exit <= 3; exit++) {
        await rig.killWorker();
        if (exit == 3) break;
        rig.advance(const Duration(seconds: 5));
        expect(await rig.call(a, 'echo', args: ['$exit']), 'com_a:$exit');
      }
      await expectLater(rig.call(b, 'echo'), throwsA(_crashed('worker')));
      expect(rig.stats.slotsPerWorker, [1, 1], reason: 'the slot was dropped');
    });

    test('arguments that are not JSON fail ExtensionFailed, naming their type '
        'only', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      await expectLater(
        rig.call(a, 'echo', args: [Object()]),
        throwsA(
          isA<ExtensionFailed>().having(
            (failure) => failure.message,
            'message',
            allOf(
              contains('JsonUnsupportedObjectError'),
              isNot(contains('Instance of')),
            ),
          ),
        ),
      );
    });
  });

  group('slots', () {
    test('a slot that does not open fails the open with our own text, and the '
        'worker stays up (Ruling 2D-20)', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      // The policy follows the limits, and a heap of 0 MiB is refused.
      rig.pool.resize(_limits(jsConcurrency: 1, startMb: 0));
      await expectLater(
        rig.pool.openSlot(
          _id('com.b'),
          JsSlotKind.skyStream,
          preferences: const {},
        ),
        throwsA(
          isA<ExtensionFailed>().having(
            (failure) => failure.message,
            'message',
            contains('did not open'),
          ),
        ),
      );
      expect(rig.stats.workers, 1);
      expect(rig.stats.slotsPerWorker, [1]);
      expect(await rig.call(a, 'echo', args: ['still']), 'com_a:still');
      expect(rig.reports, isEmpty);
    });

    test('closeSlot fails its calls ExtensionCancelled at once, and close() '
        'fails every call and ends every worker', () async {
      final rig = _rig();
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      final onA = rig.call(a, 'hang', timeout: const Duration(seconds: 30));
      await rig.eventually(() => rig.stats.openCalls == 1);
      // Listened to first: the call fails while the slot closes.
      final aEnds = expectLater(onA, throwsA(isA<ExtensionCancelled>()));
      await rig.pool.closeSlot(a);
      await aEnds;
      await expectLater(
        rig.call(a, 'echo'),
        throwsA(isA<ExtensionCancelled>()),
      );
      await expectLater(
        rig.pool.evalIn(a, 'com_a', _plugin('com_a')),
        throwsA(isA<ExtensionCancelled>()),
      );
      final onB = rig.call(b, 'hang', timeout: const Duration(seconds: 30));
      await rig.eventually(() => rig.stats.openCalls == 1);
      final bEnds = expectLater(onB, throwsA(isA<ExtensionCancelled>()));
      await rig.pool.close();
      await bEnds;
      expect(rig.stats.workers, 0);
      await expectLater(
        rig.pool.openSlot(
          _id('com.c'),
          JsSlotKind.skyStream,
          preferences: const {},
        ),
        throwsA(isA<ExtensionCancelled>()),
      );
      expect(rig.reports, isEmpty, reason: 'a planned end is not reported');
    });
  });

  // Ruling 2D-51: a plugin's console lines go to the app's log at debug
  // level, as v2 logged them, named by the package.
  group("a plugin's console", () {
    test("lines go to the debug log under the package's label, and none to "
        'the log', () async {
      final rig = _rig(jsConcurrency: 1);
      final a = await rig.load('com.a');
      expect(await rig.call(a, 'say', args: ['hello']), 'said');
      await rig.eventually(() => rig.debugLogs.length == 2);
      expect(rig.debugLogs, [
        'js-worker-0: skystream:com.a: hello',
        'js-worker-0: skystream:com.a: ERROR: hello',
      ]);
      expect(rig.logs.where((line) => line.contains('hello')), isEmpty);
    });

    test(
      'a log that throws stops nothing: the pool hears its worker on',
      () async {
        final rig = _rig(jsConcurrency: 1, throwingLogs: true);
        final a = await rig.load('com.a');
        expect(await rig.call(a, 'say', args: ['one']), 'said');
        expect(await rig.call(a, 'say', args: ['two']), 'said');
        expect(await rig.call(a, 'echo', args: ['x']), 'com_a:x');
      },
    );
  });

  // Ruling 2D-29, as the final review amended it: a wedged worker's kill lands
  // before its next event, so the worker frees every runtime whose kill flag
  // is set in the event where its stuck entry ends. Before, only the stuck
  // slot closed, and every runtime beside it leaked (a probe measured
  // 300 MB). The worker's isolate tells the test each runtime it frees.
  group('a worker given up on frees every runtime it holds before it goes', () {
    test('an abandoned wedge frees the runtime beside the one it was stuck '
        'in', () async {
      final freed = _FreedSlots();
      final rig = _rig(
        jsConcurrency: 1,
        wedgeGrace: const Duration(milliseconds: 300),
        wedgeConfirmation: const Duration(milliseconds: 200),
        spawn: freed.spawner,
      );
      final a = await rig.load('com.a');
      final b = await rig.load('com.b');
      expect(await rig.call(a, 'echo', args: ['x']), 'com_a:x');
      // A handler that spins 2.5 s in Dart: the worker is abandoned at about
      // 0.8 s, and its kill lands once the handler returns.
      await expectLater(
        rig.call(b, 'wedge', args: [2500], timeout: _short),
        throwsA(isA<ExtensionTimedOut>()),
      );
      await rig.eventually(
        () => rig.exited.length == 1,
        within: const Duration(seconds: 8),
      );
      await freed.settle();
      expect(freed.ids, hasLength(2), reason: 'both runtimes were freed');
      expect(rig.reports.single.$1, 'js-worker-0');
    });

    test("a shutdown's timeout frees every runtime before its kill "
        'lands', () async {
      final freed = _FreedSlots();
      final worker = await freed.start();
      await worker.load(1);
      await worker.load(2);
      // It fails once the worker is stopped: its answer never comes.
      worker.wedge(2, 2000).ignore();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      await worker.handle.shutDown(timeout: _short);
      await worker.exited.timeout(const Duration(seconds: 8));
      await freed.settle();
      expect(freed.ids, unorderedEquals([1, 2]));
    });

    test('a slot closed while its worker is stuck is freed with the others, '
        'before the kill lands', () async {
      final freed = _FreedSlots();
      final worker = await freed.start();
      await worker.load(1);
      await worker.load(2);
      // It fails once the worker is stopped: its answer never comes.
      worker.wedge(2, 2000).ignore();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      // Its CloseSlot waits behind the stuck handler, and the kill lands
      // before the worker reads it.
      worker.handle.closeSlot(1);
      await worker.handle.shutDown(timeout: _short);
      await worker.exited.timeout(const Duration(seconds: 8));
      await freed.settle();
      expect(freed.ids, unorderedEquals([1, 2]));
    });
  });
}

const _short = Duration(milliseconds: 300);

/// The runtimes a test worker frees, by slot id: its isolate sends each one
/// here as it frees it (`debugSlotFreed`).
final class _FreedSlots {
  _FreedSlots() {
    _port.listen(ids.add);
    addTearDown(_port.close);
  }

  final _port = ReceivePort();
  final ids = <Object?>[];

  /// Spawns [_testWorkerMain] in an isolate that tells this port each runtime
  /// it frees.
  Future<Isolate> spawner(
    SendPort events, {
    required SendPort onExit,
    required SendPort onError,
    required String debugName,
  }) => Isolate.spawn(
    _freeingWorkerMain,
    (events, _port.sendPort),
    onExit: onExit,
    onError: onError,
    errorsAreFatal: true,
    debugName: debugName,
  );

  /// A worker of its own, through [JsWorkerHandle], with no pool.
  Future<_HandledWorker> start() async {
    final exits = ReceivePort();
    addTearDown(exits.close);
    final exited = Completer<void>();
    final handle = await JsWorkerHandle.start(
      0,
      spawn:
          (
            events, {
            required onExit,
            required onError,
            required debugName,
          }) async {
            final isolate = await spawner(
              events,
              onExit: onExit,
              onError: onError,
              debugName: debugName,
            );
            isolate.addOnExitListener(exits.sendPort);
            exits.listen((_) {
              if (!exited.isCompleted) exited.complete();
            });
            return isolate;
          },
      grace: const Duration(seconds: 10),
      confirmation: const Duration(seconds: 2),
      readyTimeout: const Duration(seconds: 10),
      listener: _QuietListener(),
    );
    addTearDown(handle.shutDown);
    return _HandledWorker(handle, exited.future);
  }

  /// Lets the frees the isolate sent before it exited arrive.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 50));
}

/// [_testWorkerMain], in an isolate that sends the id of each slot whose
/// runtime it frees to the port it is given.
void _freeingWorkerMain((SendPort, SendPort) ports) {
  final (events, freed) = ports;
  debugSlotFreed = freed.send;
  _testWorkerMain(events);
}

/// A worker that a test drives through its own [JsWorkerHandle].
final class _HandledWorker {
  _HandledWorker(this.handle, this.exited);

  final JsWorkerHandle handle;

  /// Completes when the worker's isolate has exited.
  final Future<void> exited;
  int _lastId = 0;

  static const _owner = ExtensionId(ExtensionSystem.skystream, 'com.a');

  /// Opens slot [slotId] and loads [_plugin] into it as `p`.
  Future<void> load(int slotId) async {
    final opened = await handle.open(
      OpenSlot(
        slotId,
        JsSlotKind.skyStream,
        memoryMb: 64,
        stackBytes: JsStackPolicy.maxStackBytes(),
        preferences: const {},
      ),
      owner: _owner,
    );
    expect(opened, isA<SlotOpened>());
    final loaded = await handle.eval(
      EvalSource(
        ++_lastId,
        slotId,
        'p',
        _plugin('p'),
        deadlineNs: jsDeadlineIn(kLoadDeadline),
      ),
      owner: _owner,
    );
    expect(loaded.error, isNull);
  }

  /// Calls `p.wedge` in slot [slotId]: a handler that spins [ms] in Dart.
  Future<CallDone> wedge(int slotId, int ms) => handle.call(
    InvokeExport(
      ++_lastId,
      slotId,
      'p',
      'wedge',
      '[$ms]',
      deadlineNs: jsDeadlineIn(const Duration(seconds: 30)),
    ),
    owner: _owner,
  );
}

/// A pool's ear that hears nothing it needs to act on.
final class _QuietListener implements JsWorkerListener {
  @override
  void bridgeCall(JsWorkerHandle worker, BridgeCall call) {}

  @override
  void workerLog(JsWorkerHandle worker, WorkerLog line) {}

  @override
  void workerEnded(
    JsWorkerHandle worker,
    JsWorkerEnd end, {
    Object? error,
    ExtensionId? culprit,
  }) {}

  @override
  void abandonedExited(JsWorkerHandle worker) {}
}

ExtensionId _id(String packageName) =>
    ExtensionId(ExtensionSystem.skystream, packageName);

/// The namespace a one-provider package gets: its name with dots as `_`.
String _ns(String packageName) => packageName.replaceAll('.', '_');

RuntimeLimits _limits({required int jsConcurrency, int startMb = 64}) =>
    RuntimeLimits(
      jsConcurrency: jsConcurrency,
      cs3Concurrency: 1,
      jsHeapStartMb: startMb,
      jsHeapSafeMaxMb: 256,
      botCheckPages: 1,
      imageMemoryCacheMb: 32,
    );

/// An [ExtensionCrashed] whose text names [what]: `worker`, `wedged`, `spawn`.
Matcher _crashed(String what) => isA<ExtensionCrashed>().having(
  (failure) => failure.message,
  'message',
  endsWith(': $what'),
);

/// A synthetic plugin under [namespace], with an export for each way a call
/// can go.
String _plugin(String namespace) =>
    '''
globalThis[${jsonEncode(namespace)}] = {
  echo: function (value, cb) { cb(${jsonEncode('$namespace:')} + value); },
  hang: function (cb) { return new Promise(function () {}); },
  spin: function (cb) { while (true) {} },
  wedge: function (ms, cb) {
    cb(sendMessage('test_spin', JSON.stringify({ ms: ms })));
  },
  where: function (cb) { cb(sendMessage('test_isolate', JSON.stringify({}))); },
  requests: function (cb) {
    cb(sendMessage('test_requests', JSON.stringify({})));
  },
  stall: function (ms, cb) { cb('stalled'); },
  say: function (text, cb) { console.log(text); console.error(text); cb('said'); },
  keep: function (mb, cb) {
    globalThis.kept = globalThis.kept || [];
    globalThis.kept.push(new Uint8Array(mb * 1024 * 1024));
    cb(globalThis.kept.length);
  },
  leaveRunaway: function (cb) {
    cb('left');
    Promise.resolve().then(function () { while (true) {} });
  },
  slow: function (cb) { globalThis[${jsonEncode(namespace)}].hold(40, cb); },
  hold: function (ms, cb) {
    globalThis.active = (globalThis.active || 0) + 1;
    globalThis.peak = Math.max(globalThis.peak || 0, globalThis.active);
    setTimeout(function () { globalThis.active -= 1; cb(globalThis.peak); }, ms);
  }
};
''';

/// [namespace]'s plugin as v2's wrapper publishes one: an installer that takes
/// the namespace's token and binds the preference and HTTP calls to it.
String _wrapped(String namespace) =>
    '''
globalThis[${jsonEncode('$kBridgeInstallerPrefix$namespace')}] = function (__ssTok) {
  const send = function (channel, params) {
    params.$kBridgeTokenField = __ssTok;
    return sendMessage(channel, JSON.stringify(params));
  };
  globalThis[${jsonEncode(namespace)}] = {
    get: function (key, cb) { cb(send('get_preference', { key: key })); },
    set: function (key, value, cb) {
      send('set_preference', { key: key, value: value });
      cb();
    },
    fetch: function (url, cb) {
      return _dartAsyncCall('http_request',
          { method: 'GET', url: url, headers: {}, $kBridgeTokenField: __ssTok })
        .then(function (res) { return res.status; });
    }
  };
};
''';

/// The channels every test worker gives a plugin. `test_spin` spins in Dart
/// for the milliseconds it is given, which no deadline can stop: a wedge
/// (Ruling 2D-29). `test_isolate` answers the name of the isolate it runs in
/// (Review Focus 5).
Map<String, Object? Function(Object? args)> _testChannels() => {
  'test_spin': (args) {
    final ms = (args! as Map<Object?, Object?>)['ms']! as int;
    final watch = Stopwatch()..start();
    while (watch.elapsedMilliseconds < ms) {}
    return 'spun';
  },
  'test_isolate': (_) => Isolate.current.debugName,
};

/// The worker's entry for these tests: [jsWorkerMain], with [_testChannels].
void _testWorkerMain(SendPort events) {
  debugExtraChannels = _testChannels();
  jsWorkerMain(events);
}

/// An entry that never sends [WorkerReady]: it only stays alive.
void _silentWorkerMain(SendPort events) {
  ReceivePort().listen((_) {});
}

/// [_testWorkerMain], whose isolate then throws an error nobody catches.
void _crashingWorkerMain(SendPort events) {
  _testWorkerMain(events);
  Timer(
    const Duration(milliseconds: 800),
    () => throw StateError('the worker broke'),
  );
}

/// [_testWorkerMain] behind a port that keeps the type of each request the
/// pool sends it, in order. A plugin reads the list through `test_requests`.
void _recordingWorkerMain(SendPort events) {
  final seen = <String>[];
  debugExtraChannels = {
    ..._testChannels(),
    'test_requests': (_) => seen.join(','),
  };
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
    seen.add('${message.runtimeType}');
    worker?.send(message);
    if (message is Shutdown) {
      fromPool.close();
      fromWorker.close();
    }
  });
  jsWorkerMain(fromWorker.sendPort);
}

/// [_testWorkerMain] behind a port that, when the pool sends a call of the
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

/// A pool on real workers, its own scheduler (with [lane] calls on the js
/// lane) and bridge, an in-memory store, and a clock the test moves. Closed
/// after the test.
///
/// Its workers run [entry] through the pool's spawn seam. [spawn] stands in
/// for the whole spawn, [rawSpawn] is handed to the pool as it is, with no
/// wrapper of the rig's, and [seam] false leaves the pool its own.
_Rig _rig({
  int jsConcurrency = 2,
  int lane = 4,
  Duration wedgeGrace = const Duration(seconds: 10),
  Duration wedgeConfirmation = const Duration(seconds: 2),
  Duration readyTimeout = const Duration(seconds: 10),
  bool seam = true,
  void Function(SendPort events) entry = _testWorkerMain,
  JsWorkerSpawner? spawn,
  JsWorkerSpawner? rawSpawn,
  bool throwingLogs = false,
}) {
  final rig = _Rig(
    jsConcurrency: jsConcurrency,
    lane: lane,
    wedgeGrace: wedgeGrace,
    wedgeConfirmation: wedgeConfirmation,
    readyTimeout: readyTimeout,
    seam: seam,
    entry: entry,
    spawnInstead: spawn,
    rawSpawn: rawSpawn,
    throwingLogs: throwingLogs,
  );
  addTearDown(rig.close);
  return rig;
}

final class _Rig {
  _Rig({
    required int jsConcurrency,
    required int lane,
    required Duration wedgeGrace,
    required Duration wedgeConfirmation,
    required Duration readyTimeout,
    required bool seam,
    required this.entry,
    required this.spawnInstead,
    required JsWorkerSpawner? rawSpawn,
    required bool throwingLogs,
  }) : scheduler = LaneScheduler(
         limits: LaneLimits(js: lane, cloudstream: 1, http: 4),
       ) {
    data = ExtensionDataStore(_db);
    failures = ExtensionFailureStore(_db);
    bridge = MainBridge(
      http: http,
      clearance: _NoClearance(),
      data: data,
      log: (line, {bool warning = false}) => logs.add(line),
    );
    pool = JsPool(
      scheduler: scheduler,
      limits: _limits(jsConcurrency: jsConcurrency),
      bridge: bridge,
      failures: failures,
      reportError: (worker, error, stack) => reports.add((worker, error)),
      log: (line, {bool warning = false}) {
        if (throwingLogs) throw StateError('the log broke');
        logs.add(line);
      },
      debugLog: (line) {
        if (throwingLogs) throw StateError('the debug log broke');
        debugLogs.add(line);
      },
      clock: Clock(() => now),
      spawnWorker: rawSpawn ?? (seam ? _spawn : null),
      wedgeGrace: wedgeGrace,
      wedgeConfirmation: wedgeConfirmation,
      workerReadyTimeout: readyTimeout,
    );
  }

  final void Function(SendPort events) entry;
  final JsWorkerSpawner? spawnInstead;
  final _db = AppDatabase.memory();
  final http = _HangingHttp();
  final LaneScheduler scheduler;
  late final ExtensionDataStore data;
  late final ExtensionFailureStore failures;
  late final MainBridge bridge;
  late final JsPool pool;

  /// The injected clock's time, which only the test moves.
  DateTime now = DateTime.utc(2026, 11, 11, 12);

  /// Every `reportError` call: the worker's name and the error.
  final reports = <(String, Object)>[];
  final logs = <String>[];

  /// The plugins' console lines, as the pool's debug log took them.
  final debugLogs = <String>[];

  /// The name of every worker the pool spawned, in order, and its isolate.
  final spawned = <String>[];
  final isolates = <Isolate>[];

  /// The newest isolate of each worker, by name.
  final _byName = <String, Isolate>{};

  /// The spawned isolates that have exited.
  final exited = <Isolate>{};

  /// When set, each spawn throws it.
  Object? failSpawn;

  JsPoolStats get stats => pool.stats;

  /// The one worker of a pool with a jsConcurrency of 1.
  JsWorkerStats get position => stats.positions.single;

  void advance(Duration by) => now = now.add(by);

  Future<Isolate> _spawn(
    SendPort events, {
    required SendPort onExit,
    required SendPort onError,
    required String debugName,
  }) async {
    spawned.add(debugName);
    final failure = failSpawn;
    if (failure != null) throw failure;
    final instead = spawnInstead;
    final isolate = instead != null
        ? await instead(
            events,
            onExit: onExit,
            onError: onError,
            debugName: debugName,
          )
        : await Isolate.spawn(
            entry,
            events,
            onExit: onExit,
            onError: onError,
            errorsAreFatal: true,
            debugName: debugName,
          );
    isolates.add(isolate);
    _byName[debugName] = isolate;
    final exits = RawReceivePort();
    exits.handler = (Object? _) {
      exited.add(isolate);
      exits.close();
    };
    isolate.addOnExitListener(exits.sendPort);
    return isolate;
  }

  /// Opens [packageName]'s slot and loads [_plugin] under each namespace.
  Future<JsSlotRef> load(String packageName, {List<String>? namespaces}) async {
    final slot = await pool.openSlot(
      _id(packageName),
      JsSlotKind.skyStream,
      preferences: const {},
    );
    for (final namespace in namespaces ?? [_ns(packageName)]) {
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
    CallPriority priority = CallPriority.onScreen,
  }) => pool.invoke(
    slot,
    namespace ?? _ns(slot.owner.id),
    export,
    args,
    priority: priority,
    scope: scope ?? CallScope(),
    timeout: timeout,
  );

  /// Kills worker [index] at the default priority (Ruling 2D-29), and waits
  /// until the pool has seen it go.
  Future<void> killWorker({int index = 0}) async {
    _byName['js-worker-$index']!.kill();
    await eventually(() => !stats.positions[index].running);
  }

  /// Waits until [done] holds, for at most [within].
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
    await pool.close();
    await scheduler.close();
    await _db.close();
  }
}

/// Plugin HTTP that never answers, and fails once its scope is cancelled. It
/// keeps each request's scope.
final class _HangingHttp implements ExtensionHttp {
  final scopes = <CallScope>[];

  @override
  Future<ExtensionHttpResponse> send(
    ExtensionHttpRequest request, {
    required CallScope scope,
  }) async {
    scopes.add(scope);
    await scope.whenCancelled;
    throw const ExtensionHttpException('cancelled');
  }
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
