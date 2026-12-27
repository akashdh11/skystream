// The idle scheduler a test runs tasks of by hand, and the context it hands
// each run (plan 3H, Task 3H-3a). Two test files kept private ones before it
// (test/app/background/recurring_idle_task_test.dart and
// idle_scheduler_fuzz_test.dart); the synced feed's tests, and the tasks after
// them, share this one.
import 'dart:async';

import 'package:sky_core/sky_core.dart'
    show IdleContext, IdleScheduler, IdleTask;

/// An [IdleScheduler] that keeps what it is asked, and runs a task only when
/// a test says ([run]).
///
/// - [scheduled] is every task scheduled, in order, and [cancelled] every id
///   cancelled, in order.
/// - [pending] is the task an id waits under, one an id, as the app's
///   scheduler holds them: [schedule] replaces a pending task of the same id,
///   [cancel] drops it, and [run] takes it, since a task that starts is
///   pending no more.
/// - [run] starts the pending task of an id at once, whatever its
///   `notBefore`, priority, network or run limit: the test is the idle
///   moment. While the run goes, [cancel] of its id marks its context
///   cancelled, as the app's scheduler marks a run it no longer wants.
final class RecordingIdleScheduler implements IdleScheduler {
  final List<IdleTask> _scheduled = [];
  final List<String> _cancelled = [];
  final Map<String, IdleTask> _pending = {};
  final Map<String, Set<FakeIdleContext>> _running = {};

  /// Every task scheduled, in order.
  List<IdleTask> get scheduled => List.unmodifiable(_scheduled);

  /// Every id cancelled, in order.
  List<String> get cancelled => List.unmodifiable(_cancelled);

  /// The task pending under [id]: scheduled, and since neither replaced,
  /// cancelled nor run. Null when there is none.
  IdleTask? pending(String id) => _pending[id];

  @override
  void schedule(IdleTask task) {
    _scheduled.add(task);
    _pending[task.id] = task;
  }

  @override
  void cancel(String id) {
    _cancelled.add(id);
    _pending.remove(id);
    for (final context in [...?_running[id]]) {
      context.isCancelled = true;
    }
  }

  /// Runs the task pending under [id] now, handing it [context], or a
  /// [FakeIdleContext] that is idle and never cancelled when none is given.
  ///
  /// The task is pending no more once it starts. The future completes when
  /// the run's does, with its error if the task throws. A [StateError] when
  /// no task with [id] is pending.
  Future<void> run(String id, {FakeIdleContext? context}) async {
    final task = _pending.remove(id);
    if (task == null) throw StateError('no task "$id" is pending');
    final given = context ?? FakeIdleContext();
    final running = _running.putIfAbsent(id, () => {})..add(given);
    try {
      await task.run(given);
    } finally {
      running.remove(given);
    }
  }
}

/// The context of a run a test makes by hand: idle and not cancelled unless
/// the test says so.
///
/// - [shouldYield] and [isCancelled] are the test's to set. Setting
///   [shouldYield] to false, the app idle again, or [isCancelled] to true
///   ends a wait in [yieldNow], as the app's scheduler ends one.
/// - [yieldNow] lets one event through, as the app's does, then returns at
///   once while the app is idle or the run is cancelled; else it waits until
///   it is told one of them.
/// - [yields] counts its calls, [waiting] says whether one waits now, and
///   [whenWaiting] completes once one does.
final class FakeIdleContext implements IdleContext {
  FakeIdleContext({bool shouldYield = false, bool isCancelled = false})
    : _shouldYield = shouldYield,
      _isCancelled = isCancelled;

  bool _shouldYield;
  bool _isCancelled;
  int _yields = 0;

  /// What a call of [yieldNow] waits on, while one waits.
  Completer<void>? _wait;

  /// What [whenWaiting] gave, until a call of [yieldNow] waits.
  Completer<void>? _waited;

  @override
  bool get shouldYield => _shouldYield;

  set shouldYield(bool value) {
    _shouldYield = value;
    if (!value) _wake();
  }

  @override
  bool get isCancelled => _isCancelled;

  set isCancelled(bool value) {
    _isCancelled = value;
    if (value) _wake();
  }

  /// How many times the run called [yieldNow].
  int get yields => _yields;

  /// Whether a call of [yieldNow] waits now.
  bool get waiting => _wait != null;

  /// Completes once a call of [yieldNow] waits, at once when one waits
  /// already.
  Future<void> whenWaiting() => _wait != null
      ? Future<void>.value()
      : (_waited ??= Completer<void>()).future;

  @override
  Future<void> yieldNow() async {
    _yields++;
    await Future<void>.delayed(Duration.zero);
    if (!_shouldYield || _isCancelled) return;
    final wait = _wait ??= Completer<void>();
    final waited = _waited;
    _waited = null;
    waited?.complete();
    await wait.future;
  }

  /// Ends the wait in [yieldNow], if there is one.
  void _wake() {
    final wait = _wait;
    _wait = null;
    wait?.complete();
  }
}
