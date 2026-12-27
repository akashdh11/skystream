import 'dart:async';

import 'package:clock/clock.dart';
import 'package:sky_core/sky_core.dart';

import '../logging/extension_log.dart';
import '../model/duration_text.dart';
import '../model/extension_failure.dart';
import 'call.dart';
import 'call_scope.dart';
import 'extension_scheduler.dart';
import 'lanes.dart';

/// An [ExtensionScheduler] that keeps a queue per lane and priority and starts
/// calls as slots free up.
///
/// Each lane runs at most its limit of calls at once. A cancelled or timed-out
/// call keeps its slot until its run returns or `cancelGrace` has passed.
/// A run that ignores its cancel past the grace goes on beside the calls that
/// then start (Ruling 2B-2). Waiting calls start by priority, then by arrival.
/// In a lane with a limit above 1, background calls hold at most one slot
/// fewer than the limit, so a call a person is waiting for never waits only
/// for background work.
///
/// Calls that share an [ExtensionCall.exclusiveKey] run one at a time, in
/// every lane (Ruling 2D-34). A call whose key a running call holds waits in
/// its place, holding no slot, and the next pick takes the first call in the
/// usual order whose key is free, so it never holds back the calls behind it.
/// A key is held as a slot is: until the call's run returns, or for the grace
/// after a cancel. Its release wakes every lane.
final class LaneScheduler implements ExtensionScheduler {
  /// Creates a scheduler with [limits]. Warnings go to [log], when given.
  /// [cancelGrace] is how long a cancelled call may hold its slot.
  LaneScheduler({
    required this._limits,
    this._log,
    this._cancelGrace = const Duration(seconds: 10),
  });

  LaneLimits _limits;
  final ExtensionLog? _log;
  final Duration _cancelGrace;
  bool _closed = false;
  bool _paused = false;

  // Per lane, per priority, the calls that wait: an insertion-ordered identity
  // set, so the first in is `first` and a cancelled call leaves in O(1).
  final Map<ExtensionLane, List<Set<_Pending<Object?>>>> _queues = {
    for (final lane in ExtensionLane.values)
      lane: [
        for (final _ in CallPriority.values) Set<_Pending<Object?>>.identity(),
      ],
  };
  final Map<ExtensionLane, int> _running = {
    for (final lane in ExtensionLane.values) lane: 0,
  };
  final Map<ExtensionLane, int> _runningBackground = {
    for (final lane in ExtensionLane.values) lane: 0,
  };

  /// The keys of the calls running now, in every lane (Ruling 2D-34).
  final Set<Object> _heldKeys = {};

  final Map<ExtensionLane, bool> _draining = {
    for (final lane in ExtensionLane.values) lane: false,
  };
  final Map<ExtensionLane, bool> _drainAgain = {
    for (final lane in ExtensionLane.values) lane: false,
  };

  late final SchedulerStats _stats = _LaneStats(this);

  @override
  SchedulerStats get stats => _stats;

  @override
  Future<T> run<T>(ExtensionCall<T> call) => _submit(call).future;

  /// Queues [call] and gives its result with its own scope, which is null when
  /// the call ended at once without one.
  ({Future<T> future, CallScope? scope}) _submit<T>(ExtensionCall<T> call) {
    // A closed scheduler refuses as cancelled, like the queue `close()` drops
    // (Ruling 2B-13).
    if (_closed || call.scope.isCancelled) {
      return (
        future: Future<T>.error(ExtensionCancelled(call.extension)),
        scope: null,
      );
    }
    final pending = _Pending<T>(call);
    _queues[call.lane]![call.priority.index].add(pending);
    // The one listener is on the call's own scope, which dies with the call,
    // so the caller's scope keeps nothing of a finished call (Ruling 2B-7).
    pending.scope.whenCancelled.then<void>((_) => _onCancel(pending));
    _drain(call.lane);
    return (future: pending.completer.future, scope: pending.scope);
  }

  @override
  Stream<CallResult<T>> runAll<T>(Iterable<ExtensionCall<T>> calls) {
    final batch = calls.toList();
    // Own scopes of the calls the stream has not yet seen end.
    final open = Set<CallScope>.identity();
    late final StreamController<CallResult<T>> controller;
    var cancelled = false;
    var remaining = batch.length;

    void ended() {
      if (--remaining == 0 && !cancelled) controller.close();
    }

    controller = StreamController<CallResult<T>>(
      onListen: () {
        if (_closed || batch.isEmpty) {
          controller.close();
          return;
        }
        for (final call in batch) {
          final submitted = _submit(call);
          final scope = submitted.scope;
          if (scope != null) open.add(scope);
          submitted.future.then<void>(
            (value) {
              if (scope != null) open.remove(scope);
              if (!cancelled) controller.add(CallValue(call.extension, value));
              ended();
            },
            onError: (Object error, StackTrace _) {
              if (scope != null) open.remove(scope);
              // Only an ExtensionFailure reaches here: the scheduler turns
              // every other error into one.
              if (!cancelled &&
                  error is ExtensionFailure &&
                  error is! ExtensionCancelled) {
                controller.add(CallError(call.extension, error));
              }
              ended();
            },
          );
        }
      },
      onCancel: () {
        cancelled = true;
        final scopes = open.toList();
        open.clear();
        for (final scope in scopes) {
          scope.cancel();
        }
      },
    );
    return controller.stream;
  }

  @override
  void resize(LaneLimits limits) {
    _limits = limits;
    for (final lane in ExtensionLane.values) {
      _drain(lane);
    }
  }

  @override
  void pause() => _paused = true;

  @override
  void resume() {
    if (!_paused) return;
    _paused = false;
    for (final lane in ExtensionLane.values) {
      _drain(lane);
    }
  }

  /// Cancels every queued call and refuses later ones. Calls that are running
  /// go on to their end.
  Future<void> close() async {
    _closed = true;
    for (final lane in ExtensionLane.values) {
      for (final queue in _queues[lane]!) {
        while (queue.isNotEmpty) {
          final pending = queue.first;
          queue.remove(pending);
          pending.scope.detach();
          pending.fail(ExtensionCancelled(pending.call.extension));
        }
      }
    }
  }

  /// Starts as many waiting calls of [lane] as its limit allows. A call that
  /// asks for a drain while one is running on the lane only marks it: the
  /// running drain goes round once more, so drains never nest.
  void _drain(ExtensionLane lane) {
    if (_draining[lane]!) {
      _drainAgain[lane] = true;
      return;
    }
    _draining[lane] = true;
    try {
      do {
        _drainAgain[lane] = false;
        // The limit is read on every turn: a run's synchronous part may resize.
        while (_running[lane]! < _limits[lane]) {
          final next = _nextFor(lane, _limits[lane]);
          if (next == null) break;
          if (next.scope.isCancelled) {
            // Cancelled while it waited, before the notice came.
            next.fail(ExtensionCancelled(next.call.extension));
            continue;
          }
          _start(lane, next);
        }
      } while (_drainAgain[lane]!);
    } finally {
      _draining[lane] = false;
    }
  }

  /// Takes the most urgent waiting call that may start now, or null. A call
  /// whose key a running call holds is passed over, and keeps its place.
  _Pending<Object?>? _nextFor(ExtensionLane lane, int limit) {
    final queues = _queues[lane]!;
    for (final priority in CallPriority.values) {
      final queue = queues[priority.index];
      if (queue.isEmpty) continue;
      if (priority == CallPriority.background && _paused) continue;
      if (priority == CallPriority.background && limit > 1) {
        if (_runningBackground[lane]! >= limit - 1) continue;
      }
      _Pending<Object?>? next;
      for (final waiting in queue) {
        final key = waiting.call.exclusiveKey;
        if (key == null || !_heldKeys.contains(key)) {
          next = waiting;
          break;
        }
      }
      if (next == null) continue;
      queue.remove(next);
      return next;
    }
    return null;
  }

  /// The one place a call starts: its timeout begins here.
  void _start(ExtensionLane lane, _Pending<Object?> pending) {
    final call = pending.call;
    pending.started = true;
    final key = call.exclusiveKey;
    if (key != null) _heldKeys.add(key);
    _running[lane] = _running[lane]! + 1;
    if (call.priority == CallPriority.background) {
      _runningBackground[lane] = _runningBackground[lane]! + 1;
    }
    pending.timeout = _Timeout(call.timeout, () {
      pending.fail(ExtensionTimedOut(call.extension, call.timeout));
      pending.scope.cancel();
    });
    pending.execute(() => _release(lane, pending));
  }

  /// What a call does when its own scope is cancelled, by the caller or by its
  /// timeout. Told apart by whether it has started or ended.
  void _onCancel(_Pending<Object?> pending) {
    if (pending.released) return;
    final call = pending.call;
    if (!pending.started) {
      if (_queues[call.lane]![call.priority.index].remove(pending)) {
        pending.fail(ExtensionCancelled(call.extension));
      }
      return;
    }
    pending.fail(ExtensionCancelled(call.extension));
    pending.timeout?.cancel();
    // The slot waits for the run, but not for longer than the grace.
    pending.graceTimer ??= Timer(_cancelGrace, () {
      if (pending.released) return;
      // Release first, and let a log that throws do no harm: the slot and
      // the lane's drain must not depend on it.
      _release(call.lane, pending);
      try {
        _log?.call(
          'Extension ${call.extension.label} did not stop '
          '${durationText(_cancelGrace)} after its cancel; its slot is released',
          warning: true,
        );
      } catch (_) {}
    });
  }

  /// The one place a slot is given back, once per call: when its run returns
  /// or its grace after a cancel ends, whichever comes first.
  void _release(ExtensionLane lane, _Pending<Object?> pending) {
    if (pending.released) return;
    pending.released = true;
    pending.timeout?.cancel();
    pending.graceTimer?.cancel();
    pending.scope.detach();
    _running[lane] = _running[lane]! - 1;
    if (pending.call.priority == CallPriority.background) {
      _runningBackground[lane] = _runningBackground[lane]! - 1;
    }
    final key = pending.call.exclusiveKey;
    if (key == null || !_heldKeys.remove(key)) {
      _drain(lane);
      return;
    }
    // A call of the key may wait in any lane.
    for (final other in ExtensionLane.values) {
      _drain(other);
    }
  }
}

/// A call that waits or runs, with the completer of its result.
final class _Pending<T> {
  _Pending(this.call) : scope = CallScope(parent: call.scope);

  final ExtensionCall<T> call;
  final Completer<T> completer = Completer<T>();

  /// The call's own scope, made when it is queued and handed to its run.
  final CallScope scope;
  bool started = false;
  _Timeout? timeout;
  Timer? graceTimer;
  bool released = false;

  /// Runs the call, completes the result, then calls [onEnd].
  void execute(void Function() onEnd) {
    // Future.sync catches a synchronous throw, so this cannot throw.
    final future = Future<T>.sync(
      () => call.run(
        _Context(
          call.extension,
          scope,
          ({required held}) => timeout?.hold(held: held),
        ),
      ),
    );
    future.then<void>(
      (value) {
        if (!completer.isCompleted) completer.complete(value);
        onEnd();
      },
      onError: (Object error, StackTrace stack) {
        fail(_toFailure(error), stack);
        onEnd();
      },
    );
  }

  void fail(ExtensionFailure failure, [StackTrace? stack]) {
    if (!completer.isCompleted) completer.completeError(failure, stack);
  }

  /// Never throws, even for an error whose toString does.
  ExtensionFailure _toFailure(Object error) {
    if (error is ExtensionFailure) return error;
    String text;
    try {
      text = '$error';
    } catch (_) {
      text = Error.safeToString(error);
    }
    // An extension's own error comes as a failure: this is the app's code's.
    return ExtensionFailed(call.extension, text, isOurs: true);
  }
}

final class _Context implements CallContext {
  _Context(this.extension, this.scope, this._holdTimeout);

  final void Function({required bool held}) _holdTimeout;

  @override
  final ExtensionId extension;

  @override
  final CallScope scope;

  @override
  bool get isCancelled => scope.isCancelled;

  @override
  Future<void> get whenCancelled => scope.whenCancelled;

  @override
  void holdTimeout({required bool held}) => _holdTimeout(held: held);
}

/// A running call's timeout, which stands still while it is held
/// ([CallContext.holdTimeout]). It has one timer at a time: the timeout's own
/// or, while held, what is left of [_mostHeld].
final class _Timeout {
  _Timeout(this._whole, this._onEnd) : _left = _whole {
    _run();
  }

  /// The most that one call's holds last, all of them together.
  static const Duration _mostHeld = Duration(minutes: 5);

  /// The least that is left after a hold, of a timeout that is as long: for
  /// the request that is sent again, also where the first answer came late or
  /// the device's clock was set meanwhile.
  static const Duration _leastAfter = Duration(seconds: 10);

  final Duration _whole;

  final void Function() _onEnd;

  /// What was left of the timeout, and of the time it may be held, when
  /// [_timer] was started at [_since].
  Duration _left;
  Duration _mayHold = _mostHeld;
  late DateTime _since;
  Timer? _timer;

  int _holds = 0;
  bool _standsStill = false;
  bool _over = false;

  void hold({required bool held}) {
    if (_over) return;
    if (held) {
      _holds++;
      if (_holds > 1 || _mayHold == Duration.zero) return;
      final least = _whole < _leastAfter ? _whole : _leastAfter;
      final left = _after(_left);
      _left = left < least ? least : left;
      _standsStill = true;
      _start(_mayHold, () => _goOn(Duration.zero));
    } else if (_holds > 0) {
      _holds--;
      if (_holds == 0 && _standsStill) _goOn(_after(_mayHold));
    }
  }

  void cancel() {
    _over = true;
    _timer?.cancel();
  }

  void _goOn(Duration mayHold) {
    _mayHold = mayHold;
    _standsStill = false;
    _run();
  }

  void _run() => _start(_left, () {
    _over = true;
    _onEnd();
  });

  void _start(Duration within, void Function() end) {
    _timer?.cancel();
    _since = clock.now();
    _timer = Timer(within, end);
  }

  /// [left] less the time since [_timer] was started. A clock that was set
  /// meanwhile gives none back, and takes no more than there was.
  Duration _after(Duration left) {
    final spent = clock.now().difference(_since);
    if (spent.isNegative) return left;
    return spent > left ? Duration.zero : left - spent;
  }
}

final class _LaneStats implements SchedulerStats {
  _LaneStats(this._scheduler);

  final LaneScheduler _scheduler;

  @override
  int running(ExtensionLane lane) => _scheduler._running[lane]!;

  @override
  int queued(ExtensionLane lane) =>
      _scheduler._queues[lane]!.fold(0, (sum, queue) => sum + queue.length);

  @override
  LaneLimits get limits => _scheduler._limits;
}
