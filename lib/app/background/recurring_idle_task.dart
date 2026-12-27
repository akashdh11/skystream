import 'dart:async' show Timer;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:sky_core/sky_core.dart'
    show IdleContext, IdlePriority, IdleScheduler, IdleTask;
import 'package:skystream/app/background/foreground_countdown.dart';
import 'package:skystream/app/background/foreground_returns.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

/// Idle work that comes back: a task that schedules itself again after each
/// run, no sooner than [floor] after the run's end (1G Ruling 15).
///
/// It is the one copy of that rule. Start-up keeps several of them for the
/// life of the session, among them the HTTP cache's prune
/// (`net.http-cache-prune`, every 6 h at most) and the artwork disk cache's
/// trim (`artwork.disk-bound`, every 30 min at most): neither cache bounds
/// itself, and a TV session can last for days, so once a launch is not enough.
/// The extensions' update pass (`extensions.update-pass`, plan 2H-9) waits for
/// 30 s of foreground time first, and may run for 3 min.
///
/// - **[start]** schedules the task for the next idle moment. With a
///   [firstDelay] it first counts that much foreground time, on a
///   [ForegroundCountdown] over [newStopwatch]'s stopwatches: a stay in the
///   background holds the count. Nothing is scheduled until the count is
///   spent, and a return to the foreground before it schedules nothing.
/// - **Each task it schedules** carries [runLimit], the time a run may go
///   before the scheduler gives it up.
/// - **After each run** it schedules the task again, with `notBefore` set to the
///   run's end plus [floor].
/// - **A run that throws** is logged as a warning by the type of its error
///   alone, `Idle task <id> failed: <error type>`, since the error's text can
///   hold the data it failed on, and is scheduled again the same way. The
///   scheduler never sees the error.
/// - **Each return to the foreground** (`foreground` going from false to true)
///   schedules it again, due once what is left of the floor since the last
///   run's end has passed, or at once when it has, or when no run has ended. A run
///   that never ends never schedules the next one: the scheduler gives it up at
///   its `IdleTask.runLimit` and goes on without it. The return brings such a
///   task back for the rest of a session that can last for days, and a task
///   that is pending anyway is only queued again, no sooner than before.
/// - **[dispose]** cancels the task, a pending one or the run that is going,
///   and stops listening, and counting the first delay. A run that ends after
///   it is not scheduled again.
///
/// ## The floor is monotonic
///
/// The floor is measured on Dart's monotonic `Stopwatch`, started at each run's
/// end, and not on the wall clock, which a TV stick that booted with the wrong
/// time has set by NTP seconds into the session, forward or back (1G Ruling 31's
/// reason; the final review's M6). The scheduler's `notBefore` is on its own
/// clock, `clock`'s, so the floor is held to the stopwatch at both ends of a
/// wait:
///
/// - **A clock set back** would leave the task's `notBefore` that much ahead. So
///   a monotonic `Timer` of the floor, set at each run's end, makes the task due
///   at once when it fires, whatever the scheduler's clock says.
/// - **A clock moved ahead** would let the scheduler start the task early. So a
///   run that starts before the stopwatch has reached the floor does nothing
///   but schedule the task again, for what is left of it.
///
/// [newStopwatch] makes the stopwatch: Dart's monotonic [Stopwatch] unless a
/// test gives `clock.stopwatch`, which follows its fake time, as 1G-5's timeline
/// takes it (1G Ruling 31).
final class RecurringIdleTask {
  /// A task named [id], of [priority], that runs [run] when the app is idle
  /// and comes back no sooner than [floor] after each run, on [scheduler].
  /// [foreground] says whether the app is in front. Nothing is scheduled until
  /// [start], and with a [firstDelay], until the app has been in the
  /// foreground that long since. Each task scheduled carries [runLimit].
  RecurringIdleTask({
    required IdleScheduler scheduler,
    required ValueListenable<bool> foreground,
    required String id,
    required IdlePriority priority,
    required Duration floor,
    required Future<void> Function(IdleContext context) run,
    Stopwatch Function() newStopwatch = Stopwatch.new,
    Duration firstDelay = Duration.zero,
    Duration runLimit = IdleTask.defaultRunLimit,
  }) : _scheduler = scheduler,
       _foreground = foreground,
       _id = id,
       _priority = priority,
       _floor = floor,
       _run = run,
       _newStopwatch = newStopwatch,
       _firstDelay = firstDelay,
       _runLimit = runLimit;

  final IdleScheduler _scheduler;
  final ValueListenable<bool> _foreground;
  final String _id;
  final IdlePriority _priority;
  final Duration _floor;
  final Future<void> Function(IdleContext context) _run;
  final Stopwatch Function() _newStopwatch;
  final Duration _firstDelay;
  final Duration _runLimit;

  /// Started at the end of the last run, or null before the first has ended:
  /// what the floor is measured on.
  Stopwatch? _sinceLastEnd;

  /// The floor after the last run, while it runs: when it fires, the task is
  /// due at once.
  Timer? _floorTimer;

  /// The count of the first delay's foreground time, from [start] until it
  /// is spent.
  ForegroundCountdown? _countdown;

  /// The returns to the foreground, listened to once the first delay is spent
  /// (at [start] when there is none), until [dispose].
  ForegroundReturns? _returns;

  bool _started = false;
  bool _disposed = false;

  /// Schedules the task for the next idle moment, and starts listening to the
  /// foreground; with a first delay, it counts that much foreground time
  /// first, and does both once it is spent. A second call, or one after
  /// [dispose], does nothing.
  void start() {
    if (_started || _disposed) return;
    _started = true;
    if (_firstDelay > Duration.zero) {
      _countdown = ForegroundCountdown(
        foreground: _foreground,
        duration: _firstDelay,
        onDone: _firstDelaySpent,
        newStopwatch: _newStopwatch,
      );
      return;
    }
    _begin();
  }

  /// The first delay's foreground time is spent: the task begins.
  void _firstDelaySpent() {
    _countdown = null;
    if (!_disposed) _begin();
  }

  /// Listens to the returns to the foreground, and schedules the task for
  /// the next idle moment.
  void _begin() {
    _returns = ForegroundReturns(
      foreground: _foreground,
      onReturn: _scheduleAfterReturn,
    );
    _schedule(notBefore: null);
  }

  /// Cancels the task, stops counting the first delay and stops listening.
  /// Doing it again does nothing.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _countdown?.dispose();
    _countdown = null;
    _returns?.dispose();
    _floorTimer?.cancel();
    _floorTimer = null;
    _scheduler.cancel(_id);
  }

  void _schedule({required DateTime? notBefore}) => _scheduler.schedule(
    IdleTask(
      id: _id,
      priority: _priority,
      notBefore: notBefore,
      runLimit: _runLimit,
      run: _runOnce,
    ),
  );

  /// What is left of the floor since the last run's end, by the stopwatch:
  /// nothing once it has passed, or before any run has ended.
  Duration _floorLeft() {
    final since = _sinceLastEnd;
    if (since == null) return Duration.zero;
    final left = _floor - since.elapsed;
    return left.isNegative ? Duration.zero : left;
  }

  /// One run: [_run], its failure logged by type, and the next one scheduled
  /// from its end. A start before the floor has passed by the stopwatch, which
  /// a clock moved ahead allows, schedules the task again for what is left.
  Future<void> _runOnce(IdleContext context) async {
    final left = _floorLeft();
    if (left > Duration.zero) {
      if (!_disposed) _schedule(notBefore: clock.now().add(left));
      return;
    }
    try {
      await _run(context);
    } on Object catch (error) {
      talker.warning('Idle task $_id failed: ${error.runtimeType}');
    }
    _sinceLastEnd = _newStopwatch()..start();
    if (_disposed) return;
    _schedule(notBefore: clock.now().add(_floor));
    _floorTimer?.cancel();
    _floorTimer = Timer(_floor, _floorPassed);
  }

  /// The floor has passed by a monotonic timer: the task is due now, whatever
  /// the scheduler's clock says, which a set back may have put behind.
  void _floorPassed() {
    _floorTimer = null;
    if (!_disposed) _schedule(notBefore: null);
  }

  /// A return to the foreground: the task again, due once what is left of the
  /// floor has passed, and at once if none is left or no run has ended. At once
  /// is no `notBefore` at all, rather than now by the scheduler's clock, which a
  /// later set back would put ahead; while some of the floor is left, its
  /// timer is running, and makes the task due when it ends.
  void _scheduleAfterReturn() {
    if (_disposed) return;
    final left = _floorLeft();
    _schedule(notBefore: left > Duration.zero ? clock.now().add(left) : null);
  }
}
