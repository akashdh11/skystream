import 'package:sky_core/sky_core.dart';

import '../model/extension_failure.dart';
import 'call_scope.dart';
import 'lanes.dart';

/// How soon a call is wanted. When a lane is full, a more urgent call goes
/// ahead of a less urgent one that is waiting.
enum CallPriority {
  /// The person is looking at the result now.
  onScreen,

  /// A search for sources for something the person chose.
  sources,

  /// Work nobody is waiting for, such as a refresh. While the scheduler is
  /// paused it waits in its queue, and it starts once the scheduler resumes.
  background,
}

/// What a running call can see: who it runs for and whether it was stopped.
abstract interface class CallContext {
  /// The extension the call runs for.
  ExtensionId get extension;

  /// The call's own scope: made when the call is queued, a child of the
  /// caller's scope, cancelled by the caller's cancel or by the timeout, and
  /// detached when the call ends.
  ///
  /// A runtime hangs its interrupt or `CancelToken` on it. Cancelling it ends
  /// the call as cancelled, and the slot then waits for the run to return or
  /// for the grace, whichever comes first.
  CallScope get scope;

  /// Whether the call has been cancelled, so it can stop early.
  bool get isCancelled;

  /// Completes when the call is cancelled, and never completes with an error.
  /// For a call that is never cancelled, it never completes.
  Future<void> get whenCancelled;

  /// Holds the call's timeout while [held], and lets it go on once each hold
  /// has been let go: a site's check is worked on for the call, by a hidden
  /// page or by the person, and that is no slowness of the extension's.
  ///
  /// What was left of the timeout is left again then, and ten seconds at
  /// least, so that a check passed late still has its answer.
  ///
  /// The holds of one call last five minutes in all: a puzzle takes long by a
  /// TV's remote. Then the timeout goes on by itself, so a check that nobody
  /// answers ends the call. On a call that has ended it does nothing.
  void holdTimeout({required bool held});
}

/// One piece of work for an extension, ready to hand to the scheduler.
final class ExtensionCall<T> {
  ExtensionCall({
    required this.extension,
    required this.lane,
    required this.priority,
    required this.timeout,
    required this.scope,
    required this.run,
    this.exclusiveKey,
  });

  /// The extension the call runs for.
  final ExtensionId extension;

  /// The lane the call waits and runs in.
  final ExtensionLane lane;

  /// How soon the call is wanted.
  final CallPriority priority;

  /// How long the call may take once it has started. Time spent waiting in the
  /// queue does not count, nor does the time the call holds it
  /// ([CallContext.holdTimeout]).
  final Duration timeout;

  /// The scope that cancels the call.
  final CallScope scope;

  /// The work itself. It is given a [CallContext] when it starts.
  final Future<T> Function(CallContext context) run;

  /// Calls that share a key run one at a time (Ruling 2D-34). The scheduler
  /// starts a call only while no call of its key runs; one that waits for its
  /// key holds no slot and keeps its place, and never holds back a call whose
  /// key is free. Keys compare with `==`. Null, the default, runs beside any
  /// call.
  ///
  /// - A key must not change its `==` or `hashCode` while a call holds it, or
  ///   it is never released and every later call of it waits for good: use a
  ///   value that is immutable, such as a record of strings.
  /// - "One at a time" means one call holding the key's slot. A call that
  ///   ignores its cancel past `cancelGrace` gives its slot, and its key, back
  ///   while its run goes on (Ruling 2B-2), so its successor can overlap it.
  /// - When a key shared by calls on different lanes frees, the lanes are
  ///   drained in [ExtensionLane]'s order, so the first lane's waiting call
  ///   takes it, even before a more urgent call waiting on a later lane.
  final Object? exclusiveKey;
}

/// What came of a call: a [CallValue] or a [CallError].
sealed class CallResult<T> {
  const CallResult(this.extension);

  /// The extension the call ran for.
  final ExtensionId extension;
}

/// A call that finished with a value.
final class CallValue<T> extends CallResult<T> {
  const CallValue(super.extension, this.value);

  /// What the call returned.
  final T value;
}

/// A call that failed or timed out. A cancelled call is never emitted.
final class CallError<T> extends CallResult<T> {
  const CallError(super.extension, this.failure);

  /// Why the call did not finish.
  final ExtensionFailure failure;
}
