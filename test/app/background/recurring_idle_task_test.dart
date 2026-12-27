// Task 1G-13: RecurringIdleTask, the one copy of the rule by which an idle task
// schedules itself again (1G Ruling 15). The tests run under fakeAsync, as
// 1G-1's do, over a real AppIdleScheduler.
//
// Plan 2H-9 adds a first delay of foreground time, and the network flag and
// the run limit each task it schedules carries (gap 8). Those tests read what
// the task schedules from a scheduler that only keeps it.
import 'dart:async' show Completer, unawaited;

import 'package:clock/clock.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show IdleContext, IdlePriority, IdleScheduler, IdleTask;
import 'package:skystream/app/background/idle_scheduler.dart';
import 'package:skystream/app/background/recurring_idle_task.dart';
import 'package:skystream/core/logger/app_logger.dart' show appLogRing;

/// The most runs a test lets one task make before it disposes it.
///
/// A task whose floor is lost runs again at once, through microtasks, which no
/// test timeout ends: it would hold the run, and CI's job, to its cap. Every
/// callback below disposes its task past this many runs, so such a fault fails
/// the test's count instead.
const int _runCap = 20;

void main() {
  late ValueNotifier<bool> foreground;
  late ValueNotifier<bool> player;
  setUp(() {
    foreground = ValueNotifier(true);
    player = ValueNotifier(false);
  });
  // A task that fails is logged through talker, which prints outside a release
  // build; the printing is kept out of the run.
  setUp(() {
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() => debugPrint = originalDebugPrint);
  });
  AppIdleScheduler make() =>
      AppIdleScheduler(foreground: foreground, playerOnTop: player);
  void wait(FakeAsync a, int ms) => a
    ..elapse(Duration(milliseconds: ms))
    ..flushMicrotasks();

  test(
    'it runs at the next idle moment, then no sooner than its floor after each run',
    () => fakeAsync((a) {
      final s = make();
      var runs = 0;
      late final RecurringIdleTask chore;
      chore = RecurringIdleTask(
        scheduler: s,
        foreground: foreground,
        id: 'chore',
        priority: IdlePriority.low,
        floor: const Duration(minutes: 30),
        run: (_) async {
          if (++runs > _runCap) chore.dispose();
        },
        newStopwatch: clock.stopwatch,
      )..start();
      wait(a, 2000);
      expect(runs, 1);
      wait(a, 30 * 60 * 1000 - 1);
      expect(runs, 1);
      wait(a, 1);
      expect(runs, 2);
      chore.dispose();
      s.dispose();
    }),
  );
  test(
    'a run that throws is logged by its error type alone and tried again after the floor',
    () => fakeAsync((a) {
      final s = make();
      var runs = 0;
      late final RecurringIdleTask chore;
      chore = RecurringIdleTask(
        scheduler: s,
        foreground: foreground,
        id: 'chore',
        priority: IdlePriority.low,
        floor: const Duration(minutes: 30),
        run: (_) async {
          if (++runs > _runCap) chore.dispose();
          throw StateError('row 7 holds a secret');
        },
        newStopwatch: clock.stopwatch,
      )..start();
      wait(a, 2000);
      expect(
        appLogRing.snapshot().last.message,
        allOf(
          contains('chore'),
          contains('StateError'),
          isNot(contains('secret')),
        ),
      );
      wait(a, 30 * 60 * 1000);
      expect(runs, 2);
      chore.dispose();
      s.dispose();
      appLogRing.clear();
    }),
  );
  test(
    'a return to the foreground before the floor does not run it early',
    () => fakeAsync((a) {
      final s = make();
      var runs = 0;
      late final RecurringIdleTask chore;
      chore = RecurringIdleTask(
        scheduler: s,
        foreground: foreground,
        id: 'chore',
        priority: IdlePriority.low,
        floor: const Duration(minutes: 30),
        run: (_) async {
          if (++runs > _runCap) chore.dispose();
        },
        newStopwatch: clock.stopwatch,
      )..start();
      wait(a, 2000);
      expect(runs, 1);
      foreground.value = false;
      wait(a, 10000);
      foreground.value = true;
      wait(a, 2000);
      expect(runs, 1);
      wait(a, 30 * 60 * 1000);
      expect(runs, 2);
      chore.dispose();
      s.dispose();
    }),
  );

  test(
    'a return to the foreground after the floor has passed runs it at the next idle moment',
    () => fakeAsync((a) {
      final s = make();
      var runs = 0;
      late final RecurringIdleTask chore;
      chore = RecurringIdleTask(
        scheduler: s,
        foreground: foreground,
        id: 'chore',
        priority: IdlePriority.low,
        floor: const Duration(minutes: 30),
        run: (_) async {
          if (++runs > _runCap) chore.dispose();
        },
        newStopwatch: clock.stopwatch,
      )..start();
      wait(a, 2000);
      expect(runs, 1);
      foreground.value = false;
      wait(a, 31 * 60 * 1000); // the floor passes in the background
      expect(runs, 1, reason: 'nothing runs in the background');
      foreground.value = true;
      wait(a, 1999);
      expect(runs, 1, reason: 'the quiet period first');
      wait(a, 1);
      expect(runs, 2);
      chore.dispose();
      s.dispose();
    }),
  );

  test(
    'a run that never ends is given up and not scheduled again by itself; a return to the foreground brings the task back',
    () => fakeAsync((a) {
      final s = make();
      var runs = 0;
      late final RecurringIdleTask chore;
      chore = RecurringIdleTask(
        scheduler: s,
        foreground: foreground,
        id: 'chore',
        priority: IdlePriority.low,
        floor: const Duration(minutes: 30),
        run: (_) {
          if (++runs > _runCap) chore.dispose();
          return Completer<void>().future; // hangs, as a stuck open would
        },
        newStopwatch: clock.stopwatch,
      )..start();
      wait(a, 2000);
      expect(runs, 1);
      wait(a, 2 * 60 * 1000); // the run limit: the scheduler gives it up
      wait(a, 60 * 60 * 1000);
      expect(runs, 1, reason: 'a run that never ended scheduled nothing');
      foreground.value = false;
      foreground.value = true;
      wait(a, 2000);
      expect(runs, 2);
      chore.dispose();
      s.dispose();
    }),
  );

  test(
    'the error is logged as a warning, named by the task, and the scheduler logs nothing of its own',
    () => fakeAsync((a) {
      appLogRing.clear();
      final s = make();
      var runs = 0;
      late final RecurringIdleTask chore;
      chore = RecurringIdleTask(
        scheduler: s,
        foreground: foreground,
        id: 'net.http-cache-prune',
        priority: IdlePriority.low,
        floor: const Duration(hours: 6),
        run: (_) async {
          if (++runs > _runCap) chore.dispose();
          throw const FormatException('api_key=abc');
        },
        newStopwatch: clock.stopwatch,
      )..start();
      wait(a, 2000);
      expect(
        [
          for (final entry in appLogRing.snapshot())
            (entry.level.name, entry.message),
        ],
        [('warning', 'Idle task net.http-cache-prune failed: FormatException')],
      );
      chore.dispose();
      s.dispose();
      appLogRing.clear();
    }),
  );

  test(
    'each run gets the context of its run, and a run that yields is scheduled again after it ends',
    () => fakeAsync((a) {
      final s = make();
      final contexts = <IdleContext>[];
      var ends = 0;
      late final RecurringIdleTask chore;
      chore = RecurringIdleTask(
        scheduler: s,
        foreground: foreground,
        id: 'chore',
        priority: IdlePriority.low,
        floor: const Duration(minutes: 30),
        run: (context) async {
          contexts.add(context);
          if (contexts.length > _runCap) chore.dispose();
          s.reportActivity(); // the user is back mid-run
          if (context.shouldYield) await context.yieldNow();
          ends++;
        },
        newStopwatch: clock.stopwatch,
      )..start();
      wait(a, 2000);
      expect([contexts.length, ends], [1, 0], reason: 'yielded');
      wait(a, 2000);
      expect(ends, 1, reason: 'went on at the next idle moment');
      wait(a, 30 * 60 * 1000 - 1);
      expect(contexts, hasLength(1), reason: 'the floor counts from the end');
      wait(a, 1);
      expect(contexts, hasLength(2));
      expect(identical(contexts.first, contexts.last), isFalse);
      chore.dispose();
      s.dispose();
    }),
  );

  test(
    'dispose cancels the pending run and stops listening to the foreground',
    () => fakeAsync((a) {
      final s = make();
      var runs = 0;
      late final RecurringIdleTask chore;
      chore = RecurringIdleTask(
        scheduler: s,
        foreground: foreground,
        id: 'chore',
        priority: IdlePriority.low,
        floor: const Duration(minutes: 30),
        run: (_) async {
          if (++runs > _runCap) chore.dispose();
        },
        newStopwatch: clock.stopwatch,
      )..start();
      chore.dispose();
      wait(a, 2000);
      foreground.value = false;
      foreground.value = true;
      wait(a, 60 * 60 * 1000);
      expect(runs, 0);
      s.dispose();
    }),
  );

  test(
    'a run that ends after dispose is not scheduled again',
    () => fakeAsync((a) {
      final s = make();
      var runs = 0;
      late final RecurringIdleTask chore;
      chore = RecurringIdleTask(
        scheduler: s,
        foreground: foreground,
        id: 'chore',
        priority: IdlePriority.low,
        floor: const Duration(minutes: 30),
        run: (_) async {
          runs++;
          chore.dispose();
        },
        newStopwatch: clock.stopwatch,
      )..start();
      wait(a, 2000);
      wait(a, 60 * 60 * 1000);
      expect(runs, 1);
      s.dispose();
    }),
  );

  // The final review's M6: the floor is monotonic. The task's stopwatch follows
  // fakeAsync's own clock, which is never stepped, while the scheduler and the
  // task read a wall clock that the test steps.
  test(
    'a wall clock set back after a run does not stretch the floor',
    () => fakeAsync((a) {
      var back = Duration.zero;
      final monotonic = clock;
      withClock(Clock(() => monotonic.now().subtract(back)), () {
        final s = make();
        var runs = 0;
        late final RecurringIdleTask chore;
        chore = RecurringIdleTask(
          scheduler: s,
          foreground: foreground,
          id: 'chore',
          priority: IdlePriority.low,
          floor: const Duration(minutes: 30),
          run: (_) async {
            if (++runs > _runCap) chore.dispose();
          },
          newStopwatch: monotonic.stopwatch,
        )..start();
        wait(a, 2000);
        expect(runs, 1);
        back = const Duration(hours: 1); // NTP sets the clock back an hour
        wait(a, 30 * 60 * 1000 - 1);
        expect(runs, 1);
        wait(a, 1);
        expect(runs, 2, reason: '30 min of monotonic time, not of the wall');
        chore.dispose();
        s.dispose();
      });
    }),
  );

  test(
    'a wall clock moved ahead after a run does not cut the floor short',
    () => fakeAsync((a) {
      var ahead = Duration.zero;
      final monotonic = clock;
      withClock(Clock(() => monotonic.now().add(ahead)), () {
        final s = make();
        var runs = 0;
        late final RecurringIdleTask chore;
        chore = RecurringIdleTask(
          scheduler: s,
          foreground: foreground,
          id: 'chore',
          priority: IdlePriority.low,
          floor: const Duration(minutes: 30),
          run: (_) async {
            if (++runs > _runCap) chore.dispose();
          },
          newStopwatch: monotonic.stopwatch,
        )..start();
        wait(a, 2000);
        expect(runs, 1);
        ahead = const Duration(days: 365); // NTP on a stick that booted in 2025
        s.reportActivity(); // the next idle moment looks at the queue
        wait(a, 2000);
        expect(
          runs,
          1,
          reason:
              'the scheduler says the floor passed, the '
              'stopwatch says 2 s',
        );
        wait(a, 30 * 60 * 1000 - 2000 - 1); // the floor ends at 30:02
        expect(runs, 1);
        wait(a, 1);
        expect(runs, 2);
        chore.dispose();
        s.dispose();
      });
    }),
  );

  test(
    'a return after a wall clock set back runs the task once the floor has passed by the stopwatch',
    () => fakeAsync((a) {
      var back = Duration.zero;
      final monotonic = clock;
      withClock(Clock(() => monotonic.now().subtract(back)), () {
        final s = make();
        var runs = 0;
        late final RecurringIdleTask chore;
        chore = RecurringIdleTask(
          scheduler: s,
          foreground: foreground,
          id: 'chore',
          priority: IdlePriority.low,
          floor: const Duration(minutes: 30),
          run: (_) async {
            if (++runs > _runCap) chore.dispose();
          },
          newStopwatch: monotonic.stopwatch,
        )..start();
        wait(a, 2000);
        foreground.value = false;
        back = const Duration(hours: 1);
        wait(a, 20 * 60 * 1000);
        foreground.value = true; // 20 min in: 10 min of the floor are left
        wait(a, 10 * 60 * 1000 - 1);
        expect(runs, 1);
        wait(a, 1);
        expect(runs, 2, reason: 'what was left by the stopwatch, not an hour');
        chore.dispose();
        s.dispose();
      });
    }),
  );

  // Found by a model-based fuzz of the wave: a return that finds the floor
  // passed makes the task due at once, with no notBefore for a set back to put
  // ahead.
  test(
    'a return after the floor, then a wall clock set back, still runs the task at the next idle moment',
    () => fakeAsync((a) {
      var back = Duration.zero;
      final monotonic = clock;
      withClock(Clock(() => monotonic.now().subtract(back)), () {
        final s = make();
        var runs = 0;
        late final RecurringIdleTask chore;
        chore = RecurringIdleTask(
          scheduler: s,
          foreground: foreground,
          id: 'chore',
          priority: IdlePriority.low,
          floor: const Duration(minutes: 30),
          run: (_) async {
            if (++runs > _runCap) chore.dispose();
          },
          newStopwatch: monotonic.stopwatch,
        )..start();
        wait(a, 2000);
        foreground.value = false;
        wait(a, 31 * 60 * 1000); // the floor passes in the background
        foreground.value = true;
        back = const Duration(hours: 1);
        wait(a, 2000);
        expect(runs, 2);
        chore.dispose();
        s.dispose();
      });
    }),
  );

  test(
    'a floor that ends while the player is up, with a wall clock set back after, still runs the task when the player closes',
    () => fakeAsync((a) {
      var back = Duration.zero;
      final monotonic = clock;
      withClock(Clock(() => monotonic.now().subtract(back)), () {
        final s = make();
        var runs = 0;
        late final RecurringIdleTask chore;
        chore = RecurringIdleTask(
          scheduler: s,
          foreground: foreground,
          id: 'chore',
          priority: IdlePriority.low,
          floor: const Duration(minutes: 30),
          run: (_) async {
            if (++runs > _runCap) chore.dispose();
          },
          newStopwatch: monotonic.stopwatch,
        )..start();
        wait(a, 2000);
        player.value = true; // never idle under the player
        wait(a, 30 * 60 * 1000); // the floor ends under it
        back = const Duration(hours: 1); // and then the clock is set back
        player.value = false;
        wait(a, 2000);
        expect(runs, 2, reason: 'due at once, with no notBefore to put ahead');
        chore.dispose();
        s.dispose();
      });
    }),
  );

  // Plan 2H-9: the update pass waits for 30 s of foreground time, and may run
  // for 3 min (Ruling 2H-8).
  group('a first delay and the run limit (plan 2H-9)', () {
    /// A task named `chore`, of low priority, with a floor of 1 h, that does
    /// nothing when it runs.
    RecurringIdleTask recurring(
      IdleScheduler scheduler, {
      Duration firstDelay = Duration.zero,
      Duration runLimit = IdleTask.defaultRunLimit,
    }) => RecurringIdleTask(
      scheduler: scheduler,
      foreground: foreground,
      id: 'chore',
      priority: IdlePriority.low,
      floor: const Duration(hours: 1),
      firstDelay: firstDelay,
      runLimit: runLimit,
      run: (_) async {},
      newStopwatch: clock.stopwatch,
    );

    test(
      'a first delay counts foreground time only',
      () => fakeAsync((a) {
        final s = _KeepingScheduler();
        final chore = recurring(s, firstDelay: const Duration(seconds: 30))
          ..start();
        wait(a, 29 * 1000);
        expect(s.scheduled, isEmpty, reason: '29 s in front');
        foreground.value = false;
        wait(a, 60 * 1000);
        expect(
          s.scheduled,
          isEmpty,
          reason: 'a stay in the background holds the count',
        );
        foreground.value = true;
        wait(a, 999);
        expect(s.scheduled, isEmpty, reason: '29.999 s in front');
        wait(a, 1);
        expect(
          [for (final task in s.scheduled) (task.id, task.notBefore)],
          [('chore', null)],
          reason: 'the 30th second in front schedules it, due at once',
        );
        chore.dispose();
      }),
    );

    test(
      'a return before the first delay schedules nothing',
      () => fakeAsync((a) {
        final s = _KeepingScheduler();
        final chore = recurring(s, firstDelay: const Duration(seconds: 30))
          ..start();
        wait(a, 10 * 1000);
        foreground.value = false;
        wait(a, 5 * 1000);
        foreground.value = true; // a return, 10 s into the count
        wait(a, 1);
        expect(s.scheduled, isEmpty);
        wait(a, 20 * 1000 - 1);
        expect(s.scheduled, hasLength(1), reason: 'the count is spent');
        // From then on a return schedules it, as for any recurring task.
        foreground.value = false;
        foreground.value = true;
        expect(s.scheduled, hasLength(2));
        chore.dispose();
      }),
    );

    test(
      'the task carries its priority and its run limit each time',
      () => fakeAsync((a) {
        final s = _KeepingScheduler();
        final chore = recurring(s, runLimit: const Duration(minutes: 3))
          ..start();
        // The start's, then a run's end's, a return's, and the floor's.
        unawaited(s.scheduled.single.run(_Context()));
        a.flushMicrotasks();
        foreground.value = false;
        foreground.value = true;
        wait(a, 60 * 60 * 1000);
        expect(s.scheduled, hasLength(4));
        for (final task in s.scheduled) {
          expect(
            [task.id, task.priority, task.runLimit],
            ['chore', IdlePriority.low, const Duration(minutes: 3)],
          );
        }
        chore.dispose();
        // A task made without a limit has the default.
        final plain = _KeepingScheduler();
        final other = RecurringIdleTask(
          scheduler: plain,
          foreground: foreground,
          id: 'other',
          priority: IdlePriority.low,
          floor: const Duration(hours: 1),
          run: (_) async {},
          newStopwatch: clock.stopwatch,
        )..start();
        expect(plain.scheduled.single.runLimit, IdleTask.defaultRunLimit);
        other.dispose();
      }),
    );

    test(
      'dispose before the first delay has passed stops its count: nothing is '
      'ever scheduled',
      () => fakeAsync((a) {
        final s = _KeepingScheduler();
        final chore = recurring(s, firstDelay: const Duration(seconds: 30))
          ..start();
        wait(a, 10 * 1000);
        chore.dispose();
        expect(a.pendingTimers, isEmpty, reason: 'the count is stopped');
        foreground.value = false;
        foreground.value = true;
        wait(a, 60 * 60 * 1000);
        expect(s.scheduled, isEmpty);
        expect(s.cancelled, ['chore']);
      }),
    );
  });
}

/// An idle scheduler that only keeps what it is asked: each task scheduled,
/// in order, and each id cancelled. Nothing runs unless a test runs it.
final class _KeepingScheduler implements IdleScheduler {
  final scheduled = <IdleTask>[];
  final cancelled = <String>[];

  @override
  void schedule(IdleTask task) => scheduled.add(task);

  @override
  void cancel(String id) => cancelled.add(id);
}

/// The context of a run a test makes by hand: idle, and never cancelled.
final class _Context implements IdleContext {
  @override
  bool get shouldYield => false;

  @override
  bool get isCancelled => false;

  @override
  Future<void> yieldNow() async {}
}
