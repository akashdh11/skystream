// The idle scheduler the tests run tasks of by hand (plan 3H, Task 3H-3a):
// it keeps every task scheduled and every id cancelled, holds one pending
// task an id, as the app's scheduler does, and runs one only when a test
// says, handing it a context the test controls (FakeIdleContext).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show IdleContext, IdleTask;

import 'recording_idle_scheduler.dart';

/// A task [id] whose run notes the context it is given into [given], then
/// runs [body] when one is given.
IdleTask _task(
  String id, {
  List<IdleContext>? given,
  Future<void> Function(IdleContext context)? body,
}) => IdleTask(
  id: id,
  run: (context) async {
    given?.add(context);
    await body?.call(context);
  },
);

void main() {
  test('schedule replaces a pending task of the same id; cancel drops it and '
      'marks a run cancelled; run hands the task its context', () async {
    final scheduler = RecordingIdleScheduler();
    expect(scheduler.scheduled, isEmpty);
    expect(scheduler.cancelled, isEmpty);
    expect(scheduler.pending('a'), isNull);

    // Schedule: every task kept in order; one pending task an id, the last.
    final a1 = _task('a');
    final b = _task('b');
    final a2 = _task('a');
    scheduler
      ..schedule(a1)
      ..schedule(b)
      ..schedule(a2);
    expect(scheduler.scheduled, hasLength(3));
    expect(scheduler.scheduled[0], same(a1));
    expect(scheduler.scheduled[1], same(b));
    expect(scheduler.scheduled[2], same(a2));
    expect(scheduler.pending('a'), same(a2), reason: 'a2 replaced a1');
    expect(scheduler.pending('b'), same(b));

    // Cancel drops the pending task, and is kept.
    scheduler.cancel('b');
    expect(scheduler.pending('b'), isNull);
    expect(scheduler.cancelled, ['b']);
    scheduler.cancel('none');
    expect(scheduler.cancelled, ['b', 'none']);
    // A cancelled task can't be run: nothing of 'b' is pending.
    await expectLater(scheduler.run('b'), throwsStateError);

    // Run hands the pending task the context given, and the task is no
    // longer pending once it starts, as the app's scheduler starts one.
    final given = <IdleContext>[];
    final context = FakeIdleContext();
    final c = _task('c', given: given);
    scheduler.schedule(c);
    await scheduler.run('c', context: context);
    expect(given, hasLength(1));
    expect(given.single, same(context));
    expect(scheduler.pending('c'), isNull);
    await expectLater(
      scheduler.run('c'),
      throwsStateError,
      reason: 'a task runs once: nothing of c is pending any more',
    );

    // With no context given, it is handed one that is idle and not
    // cancelled, whose yieldNow returns at once.
    scheduler.schedule(_task('d', given: given));
    await scheduler.run('d');
    final idle = given.last;
    expect(idle, isA<FakeIdleContext>());
    expect(idle.shouldYield, isFalse);
    expect(idle.isCancelled, isFalse);
    await idle.yieldNow();

    // While a run goes, cancel marks its context cancelled.
    final gate = Completer<void>();
    scheduler.schedule(_task('e', given: given, body: (_) => gate.future));
    final running = scheduler.run('e');
    await pumpEventQueue();
    final runContext = given.last;
    expect(runContext.isCancelled, isFalse);
    // A task scheduled with the id of a run going waits behind it, pending.
    final e2 = _task('e');
    scheduler.schedule(e2);
    scheduler.cancel('e');
    expect(runContext.isCancelled, isTrue);
    expect(
      scheduler.pending('e'),
      isNull,
      reason: 'cancel drops the pending e2 too',
    );
    gate.complete();
    await running;
    // Once a run has ended, a cancel of its id marks its context no more.
    final ended = FakeIdleContext();
    scheduler.schedule(_task('h'));
    await scheduler.run('h', context: ended);
    scheduler.cancel('h');
    expect(ended.isCancelled, isFalse);

    // A run whose task throws fails with the task's error.
    scheduler.schedule(
      IdleTask(id: 'g', run: (_) async => throw StateError('fails')),
    );
    await expectLater(scheduler.run('g'), throwsStateError);

    // The context's yieldNow: at once while the app is idle; while it isn't,
    // it waits until told, by shouldYield turning false, or by a cancel.
    final yielding = FakeIdleContext(shouldYield: true);
    var returned = false;
    final first = yielding.yieldNow().then((_) => returned = true);
    await yielding.whenWaiting();
    expect(yielding.waiting, isTrue);
    expect(returned, isFalse, reason: 'it waits while the app is not idle');
    await pumpEventQueue();
    expect(returned, isFalse);
    yielding.shouldYield = false;
    await first;
    expect(returned, isTrue);
    expect(yielding.waiting, isFalse);
    expect(yielding.yields, 1);

    yielding.shouldYield = true;
    var cancelledOut = false;
    final second = yielding.yieldNow().then((_) => cancelledOut = true);
    await yielding.whenWaiting();
    yielding.isCancelled = true;
    await second;
    expect(cancelledOut, isTrue, reason: 'a cancel ends the wait');
    expect(yielding.yields, 2);
    // Cancelled, it never waits again.
    await yielding.yieldNow();
    expect(yielding.yields, 3);
  });
}
