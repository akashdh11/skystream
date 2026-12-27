import 'package:sky_core/sky_core.dart';

import '../model/extension_failure.dart';
import 'call.dart';
import 'lanes.dart';

/// Runs extension calls within the limits of each lane.
abstract interface class ExtensionScheduler implements Pausable {
  /// Runs [call] and returns what it returns. A call that fails, times out or
  /// is cancelled throws its [ExtensionFailure]. On a closed scheduler the
  /// call is refused and throws [ExtensionCancelled], not a [StateError]. The timeout counts from the
  /// moment the call starts, not from when it is queued. While the scheduler is
  /// paused, a [CallPriority.background] call waits in its queue, and starts
  /// once the scheduler resumes; calls of the other priorities start as usual.
  Future<T> run<T>(ExtensionCall<T> call);

  /// Runs every call in [calls] and gives each result as it arrives, in the
  /// order the calls finish and not the order they were given.
  ///
  /// The calls are submitted when the stream is listened to. The stream is
  /// single-subscription: a second listen throws. A failed or timed-out call
  /// gives a [CallError] and does not stop the others. A cancelled call is not
  /// emitted, including a queued call that `close()` drops. Each call's timeout
  /// counts from its start, and background calls wait while the scheduler is
  /// paused. The stream closes when every call has ended.
  ///
  /// Each call runs in its own scope, a child of the scope it was given (see
  /// [CallContext.scope]). Cancelling the subscription cancels the calls that
  /// have not ended, through those child scopes; the callers' scopes are never
  /// cancelled by the stream.
  /// Pausing the subscription does not pause the calls: results are buffered.
  ///
  /// On a closed scheduler the stream closes at once with no results. If the
  /// scheduler is closed while the calls are being submitted, the calls not yet
  /// submitted are refused as cancelled, so they are not emitted, and the
  /// stream closes when the rest have ended.
  Stream<CallResult<T>> runAll<T>(Iterable<ExtensionCall<T>> calls);

  /// Changes the lane limits, for the calls that start from now on. Calls that
  /// are running are left to finish, and queued calls keep their place. A
  /// raised limit starts queued calls at once; under a lowered one, no call
  /// starts until fewer than the new limit are running.
  void resize(LaneLimits limits);

  /// A view of the lanes right now.
  SchedulerStats get stats;
}

/// A live view of how busy the lanes are: each read gives the numbers of that
/// moment.
abstract interface class SchedulerStats {
  /// The number of calls running in [lane].
  int running(ExtensionLane lane);

  /// The number of calls waiting in [lane].
  int queued(ExtensionLane lane);

  /// The limits the lanes have now.
  LaneLimits get limits;
}
