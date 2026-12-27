/// The search fan-out's pacer (plan 2J-6; Rulings 2J-5 and 2J-23, I5 and
/// M1): a search's calls go to a lane at most one per slot.
library;

import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart' show ExtensionId;

import '../model/extension_failure.dart';
import 'call.dart';
import 'call_scope.dart';
import 'extension_scheduler.dart';
import 'lane_gate.dart';
import 'lanes.dart';

/// Holds a search's calls back so that at most as many are inside a lane as
/// the lane has slots, the next let in as one leaves (Ruling 2J-5).
///
/// It only holds admission: each call it lets in takes its own scheduler
/// slot (no `runAll`), and a waiter holds nothing and waits outside the
/// scheduler. A title's load asked on the same lane then waits for the
/// search calls already in flight on it, one per slot (Review Focus 2,
/// Ruling 2J-23, I5). What it doesn't count can still leave a call it lets
/// in waiting in the scheduler's queue, with a load behind it:
/// - other work on the lane (a Nuvio run, a Stremio walk, a page's own load)
///   takes slots too;
/// - a call gives its place back as its future ends, but the scheduler keeps
///   a cancelled or timed-out call's slot until its run returns, for up to
///   its cancel grace (10 s). In that window the next call it lets in waits
///   in the scheduler's queue, and so does a new query's first call while
///   the last query's cancelled calls keep theirs. On TV-low, where
///   CloudStream has one slot and gives a search 60 s, a CloudStream title
///   opened mid-search so waits up to 70 s, not 60 s (Ruling 2J-44).
///
/// It is one [LaneGate] per lane, with [LaneGate.keepOneFree] off, so its
/// waiters, a scope's cancel and the place each call gives back are the
/// gate's (M1):
/// - the room on a lane is the scheduler's `stats.limits[lane]`, read at
///   each admit, so a resize counts from the next one;
/// - waiters go in the order they came, all at [CallPriority.onScreen];
/// - while [paused], nothing is let in, on any lane, and the calls inside go
///   on: a search whose screen is covered (Ruling 2J-5).
///
/// One pacer is one search's: each query makes its own, under its own scope.
final class FanOutPacer {
  /// A pacer over [scheduler]'s lanes, whose limits it reads at each admit.
  FanOutPacer(ExtensionScheduler scheduler)
    : _gates = {
        for (final lane in ExtensionLane.values)
          lane: LaneGate(scheduler, lane, keepOneFree: false),
      };

  final Map<ExtensionLane, LaneGate> _gates;

  bool _paused = false;

  /// Lets a call of [owner] into [lane]: null when it may go at once, as
  /// [LaneGate.enter] gives, else a future that completes when it may, or
  /// fails [ExtensionCancelled] for [owner] when [scope] is cancelled first.
  /// A call let in must [leave] once, when it ends.
  Future<void>? enter(ExtensionLane lane, ExtensionId owner, CallScope scope) =>
      _gates[lane]!.enter(owner, CallPriority.onScreen, scope);

  /// Gives back the place of a call let into [lane], once, when it ends: the
  /// next waiter there goes in, unless the pacer is paused.
  void leave(ExtensionLane lane) => _gates[lane]!.leave();

  /// Whether nothing is let in, from [pause] to [resume].
  bool get paused => _paused;

  /// Lets nothing in on any lane until [resume]. The calls inside go on.
  void pause() {
    _paused = true;
    for (final gate in _gates.values) {
      gate.pause();
    }
  }

  /// Lets the waiters in again, on every lane, while there is room.
  void resume() {
    _paused = false;
    for (final gate in _gates.values) {
      gate.resume();
    }
  }

  /// How many calls are inside [lane], for tests: every place given back
  /// once leaves none.
  @visibleForTesting
  // A test's view of the gate's own count: test-only on both sides.
  // ignore: invalid_use_of_visible_for_testing_member
  int debugInside(ExtensionLane lane) => _gates[lane]!.debugInside;

  /// How many calls wait at [lane], for tests.
  @visibleForTesting
  // A test's view of the gate's own count: test-only on both sides.
  // ignore: invalid_use_of_visible_for_testing_member
  int debugWaiting(ExtensionLane lane) => _gates[lane]!.debugWaiting;
}
