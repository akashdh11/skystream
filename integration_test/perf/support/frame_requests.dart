/// The count of the framework's own frame requests, which is how the perf
/// suites tell an idle app from a busy one. Pure, so
/// `test/integration_support/frame_requests_test.dart` pins it without a
/// device; `PerfBinding` feeds it.
library;

/// Counts one frame request for each frame the framework asks for.
///
/// The live test binding draws a frame on every vsync, asked for or not
/// (pre-flight probe L1), so the frames drawn say nothing about the app. What
/// the framework asks for does: a static tree asks for none, and a running
/// animation asks for one a frame (probe L2b).
///
/// A request can be recorded as excluded, when it is made during something a
/// suite leaves out of its count, such as a slide change of the kit's hero
/// (plan 3C, Ruling 3C-25): it counts in [total], and not in [outside].
final class FrameRequestCounter {
  int _total = 0;
  int _outside = 0;

  /// The frames asked for so far.
  int get total => _total;

  /// The frames asked for so far while nothing was excluded: what a suite
  /// that leaves something out counts.
  int get outside => _outside;

  /// Records one call that asks for a frame.
  ///
  /// A call while a frame is already pending ([alreadyScheduled]) asks for no
  /// new one, so it adds nothing. A [forced] frame always counts. A request
  /// counts in [total] always, and in [outside] unless it is [excluded].
  void record({
    required bool alreadyScheduled,
    bool forced = false,
    bool excluded = false,
  }) {
    if (!forced && alreadyScheduled) return;
    _total++;
    if (!excluded) _outside++;
  }
}
