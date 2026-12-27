import 'dart:async';
import 'dart:io';

import '../thread_time.dart';

/// How often the probe's timer asks to run. An idle isolate answers about this
/// often, so a gap well above it is a stall.
const Duration _tickPeriod = Duration(milliseconds: 1);

/// Measures how long the isolate it starts on goes without running a timer.
///
/// It runs a 1 ms periodic timer and notes the time between its ticks. Any task
/// that holds the isolate, such as a synchronous query or a long loop, delays
/// the next tick by about its length, so the largest gap between ticks is the
/// longest stall the probe saw.
///
/// A gap holds whatever kept the next tick back: the isolate's own work, but
/// also a busy machine, which can keep the isolate's thread from a core for
/// longer than a frame. [largestHold] counts the isolate's own work alone, by
/// its thread's processor time.
///
/// Start it, run the work, then [stop] it. For an assertion about work, use
/// [lowestMaxGap] or [lowestMaxHold] rather than one probe: a single sample is
/// noisy when the machine is busy.
class MaxGapProbe {
  MaxGapProbe._() : _clock = Stopwatch()..start() {
    _timer = Timer.periodic(_tickPeriod, (_) => _record());
  }

  /// Starts a probe on the calling isolate. The time before the first tick
  /// counts as a gap.
  static MaxGapProbe start() => MaxGapProbe._();

  final Stopwatch _clock;
  late final Timer _timer;
  Duration _lastTick = Duration.zero;
  Duration _largest = Duration.zero;
  Duration _largestStart = Duration.zero;
  var _threadAtLastTick = threadClock();
  Duration _largestHold = Duration.zero;

  /// Cancels the timer and returns the largest gap between its ticks.
  ///
  /// The stretch from the last tick to this call counts as a gap too, so a
  /// stall at the very end of the work, after which no tick ran, is not lost.
  /// A second call returns the same gap.
  Duration stop() {
    if (_timer.isActive) {
      _timer.cancel();
      _record();
    }
    return _largest;
  }

  /// How long after [start] the largest gap so far began: the time of the
  /// tick before it, or zero when it is the stretch before the first tick.
  ///
  /// After [stop], it says when the stall that [stop] reports began, so that a
  /// timeline recorded over the same work can be read at that time.
  Duration get largestGapStart => _largestStart;

  /// The most processor time that the isolate used between two ticks so far,
  /// the stretches before the first and after the last included.
  Duration get largestHold => _largestHold;

  void _record() {
    final now = _clock.elapsed;
    final gap = now - _lastTick;
    if (gap > _largest) {
      _largest = gap;
      _largestStart = _lastTick;
    }
    _lastTick = now;

    final thread = threadClock();
    // An isolate that has moved to another thread since the last tick has no
    // reading of that thread to compare: the whole gap counts, so that no hold
    // is missed.
    final hold = thread.thread == _threadAtLastTick.thread
        ? thread.used - _threadAtLastTick.used
        : gap;
    if (hold > _largestHold) _largestHold = hold;
    _threadAtLastTick = thread;
  }
}

/// One frame at 60 Hz: a gap or a hold under it passes, and [lowestMaxGap] and
/// [lowestMaxHold] stop there.
///
/// On GitHub it is two frames: its machines take two to three times as long for
/// the same work as the Mac on which these tests were written, and no two of
/// them the same.
final Duration kFrameBudget = Duration(
  milliseconds: Platform.environment['GITHUB_ACTIONS'] == 'true' ? 32 : 16,
);

/// How long [lowestMaxGap] waits after a run that stalled, before it runs
/// again.
const Duration _pauseAfterStall = Duration(milliseconds: 200);

/// Runs [work] under a fresh [MaxGapProbe], up to [attempts] times, and
/// returns the lowest of the runs' largest gaps. It stops at the first run
/// under [enough].
///
/// A test that [work] keeps the calling isolate responsive asserts that this
/// is under [kFrameBudget]. **One that allows less says so with [enough] too:**
/// else the first run under a frame is the only one, and it is the slowest, for
/// it compiles the work. One sample of the largest gap flakes when the
/// machine is busy, because a stall of the whole process looks like a stall of
/// the isolate. Work that really holds the isolate stalls in every run, so it
/// fails all of them, and the lowest of a few runs is the honest figure.
///
/// A busy machine stalls in bursts, and the runs of work that is quick follow
/// one another within a fraction of a second. At a load average of a few
/// hundred an idle isolate crosses [kFrameBudget] by itself, and one burst
/// takes down every run it spans. So after a run that stalled, and only then,
/// it waits 200 ms, outside the probe, before the next. A run under the budget
/// returns at once, and nothing waits after the last run.
///
/// Work that really holds the isolate takes [attempts] runs and `attempts - 1`
/// pauses to fail: give a test of such work, or of work whose single run is
/// long, a timeout to match.
///
/// [work] has to be repeatable, so do its set-up outside the closure. To
/// measure a database, open a file on its background isolate: an in-memory
/// database runs on the calling isolate, and the probe would only measure the
/// database itself.
///
/// If [work] throws, the probe stops and the error reaches the caller.
Future<Duration> lowestMaxGap(
  Future<void> Function() work, {
  int attempts = 6,
  Duration? enough,
}) => _lowest(work, attempts, enough ?? kFrameBudget, (probe) => probe.stop());

/// [lowestMaxGap] by the isolate's own processor time: the lowest of the runs'
/// [MaxGapProbe.largestHold]s.
///
/// For a test that runs beside others: a busy machine can keep every run's
/// thread from a core for longer than a frame, which makes a gap and no hold.
/// Work that computes on the calling isolate makes both. What only keeps that
/// isolate waiting (`sleep`, a lock, a slow disk, a garbage collection that
/// another isolate needs) makes a gap alone, so a test for that, or for what a
/// user sees on a device, needs [lowestMaxGap].
Future<Duration> lowestMaxHold(
  Future<void> Function() work, {
  int attempts = 6,
  Duration? enough,
}) => _lowest(
  work,
  attempts,
  enough ?? kFrameBudget,
  (probe) => probe.largestHold,
);

/// The lowest [figure] of the runs of [work], in the loop that [lowestMaxGap]
/// describes.
Future<Duration> _lowest(
  Future<void> Function() work,
  int attempts,
  Duration enough,
  Duration Function(MaxGapProbe stopped) figure,
) async {
  if (attempts < 1) {
    throw ArgumentError.value(attempts, 'attempts', 'must be at least 1');
  }
  var lowest = figure(await _probed(work));
  // Every earlier run stalled, or the loop would have ended: this pause is
  // only ever between two runs, the one before it a stall.
  for (var run = 1; run < attempts && lowest >= enough; run++) {
    await Future<void>.delayed(_pauseAfterStall);
    final again = figure(await _probed(work));
    if (again < lowest) lowest = again;
  }
  return lowest;
}

/// The stopped probe of one run of [work]. It stops even if [work] throws, so
/// no timer outlives the run.
Future<MaxGapProbe> _probed(Future<void> Function() work) async {
  final probe = MaxGapProbe.start();
  try {
    await work();
  } finally {
    probe.stop();
  }
  return probe;
}
