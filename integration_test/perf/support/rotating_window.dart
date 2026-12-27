/// The rotating hero's idle window, which the kit idle suite, Home's idle
/// suite and Explore's idle suite measure (plan 3C, Rulings 3C-25, 3C-65 and
/// 3C-66; plan 3E, Ruling 3E-18; plan 3F, Ruling 3F-25), in one place, so a
/// fix to its barrier or its checks is made once (Ruling 3E-57, M6). It waits
/// in real time and never pumps (`perf_report.dart`). Of the suites' support
/// only these pump: `ExploreSteps.landRows`, before any window measures;
/// Search's focus landing (`SearchSteps._untilFocused`); and sky_test's
/// `press`, in Search's walk and a TV's typing and in the template's Backs
/// (`TemplateSteps.leaveTitle` and `leavePlayer`).
library;

import 'dart:developer' show Timeline;
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter_test/flutter_test.dart';

import 'frame_recorder.dart';
import 'hero_changes.dart';
import 'perf_binding.dart';

/// What a rotating window counted, once it has passed its own checks
/// ([rotatingWindow]).
final class RotatingWindow {
  const RotatingWindow._({
    required this.length,
    required this.start,
    required this.end,
    required this.outside,
    required this.transitions,
  });

  /// How long it counted.
  final Duration length;

  /// When it opened and closed, on the timeline's clock in microseconds
  /// (`Timeline.now`), which `HeroChanges` and the engine's frame timings
  /// read too.
  final int start, end;

  /// The frames asked for outside a slide change in it.
  final int outside;

  /// The slide changes that started in it.
  final int transitions;

  /// What turns one of its counts into a rate per 5 s.
  double get per5s => 5 / length.inSeconds;
}

/// Counts [length] of a rotating hero, from just after a change has settled,
/// and checks itself before it gives its counts, so a suite reports only a
/// window that passed (Ruling 3C-66, n2). [changes] hears the hero's changes
/// from the screen's first frame, and [binding]'s predicate leaves their
/// spans out (`PerfBinding.excluding`).
///
/// - **Its counts:** the frames asked for outside a change
///   ([PerfBinding.requests]' `outside`), and the changes started.
/// - **Its barrier** (Ruling 3C-65): once the counts are read, it asks for a
///   frame, which begins after the window's end. The engine reports timings
///   in frame order, so once that frame's has come, every settle frame's has.
///   It is asked for after the counts were read, so it is never in them.
/// - **The change still open** at the window's end, if one is, is waited for
///   until it settles (Ruling 3C-66, n1), and only while it is open.
/// - **Its checks** (M5; Rulings 3C-30 and 3C-65): a change started in the
///   window, or it measured a hero at rest; one frame began between each
///   change's fadeEnd and its settled, the one after the fade's last; no
///   change was open as it opened; and every change that started in it
///   settled, in it or, for the one open at its end, just after. A change
///   that never settles would leave `changing` true, and its span would hide
///   every request after it.
Future<RotatingWindow> rotatingWindow(
  PerfBinding binding,
  HeroChanges changes, {
  Duration length = const Duration(seconds: 10),
}) async {
  final outsideBefore = binding.requests.outside;
  final startedBefore = changes.started;
  final settledBefore = changes.settled;
  final settlesBefore = changes.settles.length;
  // The window opens just after a settled, so no change is open as it starts.
  final changingAtStart = changes.changing;
  // Every frame the engine reports from here on, on the timeline's clock,
  // which HeroChanges reads too. The callback comes off once: after the
  // barrier below, or in the tear-down when the test fails before it.
  final reported = <FrameTiming>[];
  void timed(List<FrameTiming> timings) => reported.addAll(timings);
  var timing = true;
  void stopTiming() {
    if (!timing) return;
    timing = false;
    binding.removeTimingsCallback(timed);
  }

  binding.addTimingsCallback(timed);
  addTearDown(stopTiming);
  final windowStart = Timeline.now;
  await Future<void>.delayed(length);
  final windowEnd = Timeline.now;
  final outside = binding.requests.outside - outsideBefore;
  final transitions = changes.started - startedBefore;
  final settledInWindow = changes.settled - settledBefore;
  final changingAtEnd = changes.changing;
  final settles = changes.settles.sublist(settlesBefore);
  // The barrier, asked for once the counts are read.
  binding.scheduleFrame();
  final barrier = await firstFrameBuiltAfterIn(reported, windowEnd);
  stopTiming();
  expect(
    barrier,
    isNotNull,
    reason:
        'the engine reported no frame begun after the window within 3 s, so '
        'the settle frames could not be counted',
  );
  // The next change starts at least 5 s after the open one did, so the wait
  // counts no new one, and the count is read at once after it.
  if (changes.changing) {
    await changes.untilSettled(within: const Duration(seconds: 2));
  }
  final settledSince = changes.settled - settledBefore;
  final frames = List.of(reported);
  // A window with no change in it would read idle whatever the hero asks for
  // during one.
  expect(
    transitions,
    greaterThanOrEqualTo(1),
    reason:
        'no slide change started in the ${length.inSeconds} s window, so it '
        'measured a hero at rest',
  );
  // The span it leaves out ends with the settle frame (Ruling 3C-30): a hero
  // that reported settled late would hide the requests of the frames after
  // it. So one frame began between each change's fadeEnd and its settled: the
  // one after the fade's last. Counted in frames, since the fade's last frame
  // rebuilds the slots, and when it overruns its vsync the settle frame comes
  // a vsync later, past two periods.
  final drawn = [
    for (final frame in frames)
      if (frame.timestampInMicroseconds(FramePhase.vsyncStart) case final vsync
          when vsync >= windowStart && vsync <= windowEnd)
        frame,
  ];
  expect(
    drawn.length,
    greaterThan(1),
    reason: 'the engine reported no frames drawn in the window',
  );
  expect(
    settles,
    isNotEmpty,
    reason: 'no change settled in the window, so no settle was checked',
  );
  final period = _framePeriodMs(drawn);
  for (final (i, (:fadeEnd, :settled)) in settles.indexed) {
    final begun = frames.where((frame) {
      final start = frame.timestampInMicroseconds(FramePhase.buildStart);
      return start > fadeEnd && start <= settled;
    }).length;
    expect(
      begun,
      1,
      reason:
          'change ${i + 1} of the window settled ${(settled - fadeEnd) / 1000} '
          'ms after its fade ended, a frame period being $period ms, and '
          '$begun frames began in between: it settles once the frame after '
          "the fade's last is drawn",
    );
  }
  // And every change that started in the window settled in it, or is the one
  // still open at its end (Ruling 3C-65).
  expect(
    changingAtStart,
    isFalse,
    reason: 'the window opens just after a settled, with no change open',
  );
  expect(
    settledInWindow + (changingAtEnd ? 1 : 0),
    transitions,
    reason:
        'a change that started in the window never settled: $transitions '
        'started in it, $settledInWindow settled in it, and '
        '${changingAtEnd ? 'one was' : 'none was'} open at its end',
  );
  expect(
    settledSince,
    transitions,
    reason:
        '$transitions changes started in the window, and $settledSince '
        'settled from its start to the end of the wait for the one open at '
        'its end',
  );
  return RotatingWindow._(
    length: length,
    start: windowStart,
    end: windowEnd,
    outside: outside,
    transitions: transitions,
  );
}

/// The frame period over [frames]: the median gap, in milliseconds, between
/// the vsync starts of one frame and the next.
double _framePeriodMs(List<FrameTiming> frames) {
  final starts = [
    for (final frame in frames)
      frame.timestampInMicroseconds(FramePhase.vsyncStart),
  ]..sort();
  final gaps = [
    for (var i = 1; i < starts.length; i++) starts[i] - starts[i - 1],
  ]..sort();
  if (gaps.isEmpty) return 0;
  final middle = gaps.length ~/ 2;
  final median = gaps.length.isOdd
      ? gaps[middle].toDouble()
      : (gaps[middle - 1] + gaps[middle]) / 2;
  return median / 1000;
}
