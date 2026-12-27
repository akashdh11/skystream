import 'package:meta/meta.dart';

/// How soon a pending [IdleTask] gets its turn: every pending [high] task
/// starts before any [normal] one, and every [normal] one before any [low] one.
/// Tasks of the same priority start in the order they were scheduled.
enum IdlePriority { high, normal, low }

/// What a running [IdleTask] is given, so that it can step aside for the user.
///
/// An idle task runs only while the app is idle, and the app stops being idle
/// the moment the user touches it, leaves it or opens the player. Nothing can
/// stop a Dart future halfway, so the task is not stopped: [shouldYield] turns
/// true, and a task that looks at it between its steps calls [yieldNow] and
/// carries on at the next idle moment.
abstract interface class IdleContext {
  /// Whether the app is not idle now: input came, the app went to the
  /// background or the player opened.
  ///
  /// A task that sees it true calls [yieldNow] before its next step.
  bool get shouldYield;

  /// Whether the scheduler no longer wants this run to go on: its task was
  /// cancelled ([IdleScheduler.cancel]), it ran past its [IdleTask.runLimit], or
  /// the scheduler was stopped.
  ///
  /// A task checks it between its steps and ends at once when it reads true.
  /// Nothing else stops a run: a task that never looks keeps running, and a run
  /// that was given up is only left behind, so its work goes on in the
  /// background for as long as it takes.
  bool get isCancelled;

  /// Lets one event through, then waits until the app is idle again or the run
  /// is cancelled, whichever comes first.
  ///
  /// It returns at once, after that one event, when the app is idle already, so
  /// a task may call it between all its steps. The time a run spends in here
  /// does not count against its [IdleTask.runLimit]: nothing else could run
  /// then either.
  Future<void> yieldNow();
}

/// A piece of deferred work for an [IdleScheduler] to run when the app is idle.
@immutable
final class IdleTask {
  IdleTask({
    required this.id,
    required this.run,
    this.priority = IdlePriority.normal,
    this.notBefore,
    this.runLimit = defaultRunLimit,
  });

  /// The default [runLimit]: 2 minutes.
  static const Duration defaultRunLimit = Duration(minutes: 2);

  /// Names the task: scheduling an id that is pending replaces the pending
  /// task, and [IdleScheduler.cancel] takes an id.
  final String id;

  /// The work. The scheduler calls it once, with the context of that run, and
  /// waits for the future it returns. A run that throws is logged, and the next
  /// task starts.
  final Future<void> Function(IdleContext context) run;

  /// Which pending tasks start first.
  final IdlePriority priority;

  /// The task never starts before this time, even when the app is idle. Null
  /// when it may start at the first idle moment.
  final DateTime? notBefore;

  /// How long a run may go without ending or returning from
  /// [IdleContext.yieldNow] before the scheduler gives it up.
  ///
  /// One task runs at a time, so a run that never ends would hold every later
  /// task for the rest of the session. The time is counted from the start of
  /// the run and again from each return from [IdleContext.yieldNow]. A run that
  /// is given up has its context cancelled, is logged, and is left behind: the
  /// next task starts, and if the run ends later, that changes nothing. A long
  /// task that never yields needs a limit of its own.
  final Duration runLimit;
}

/// What features and packages schedule deferred work through.
///
/// The work runs one task at a time, when the app is idle: when it has had no
/// input for a while, is in the foreground and has no video on top of it. The
/// app's implementation is `AppIdleScheduler`.
abstract interface class IdleScheduler {
  /// Queues [task]. A pending task with the same [IdleTask.id] is replaced, and
  /// the new task goes to the back of its priority class: it is the last to be
  /// scheduled, so it starts after the pending tasks of its priority.
  ///
  /// If a run with that id is going, the new task waits behind it. But a run
  /// that is given up ([IdleTask.runLimit]) is left behind, not stopped, so the
  /// new task may then start while the old run is still alive.
  void schedule(IdleTask task);

  /// Drops the pending task with [id], and marks the run with that id, if one
  /// is going, as cancelled ([IdleContext.isCancelled]).
  void cancel(String id);
}
