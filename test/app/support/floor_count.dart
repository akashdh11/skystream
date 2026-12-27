// The cap on a recurring idle task that has lost its floor, for the tests that
// run start-up's recurring tasks (backlog g33).
import 'package:clock/clock.dart';

/// The most runs one recurring idle task may make within one of its floors in
/// a test. A task that keeps its floor makes one.
const int kRunawayCap = 20;

/// Notes the runs of one recurring idle task, and calls [onRunaway] each time
/// more than [kRunawayCap] of them fall within one [floor] of each other, on
/// the test's fake time.
///
/// A task that keeps its floor runs at most once in any stretch shorter than
/// the floor, however long the test runs, so only a task that has lost it gets
/// there. Such a task runs again at once, through microtasks, which no test
/// timeout ends: uncapped, it would hold the run, and CI's job, to the job's
/// own cap. The count is per floor and not per test, so a test that pumps a
/// day of fake time is not taken for one that lost its floor.
///
/// Make it in the test's body, where `clock` follows the test's fake time.
class FloorCount {
  /// A count for a task whose floor is [floor].
  FloorCount(this.floor);

  /// The task's floor.
  final Duration floor;

  /// What to do when the task has run more than [kRunawayCap] times within
  /// one [floor].
  void Function()? onRunaway;

  /// How many runs were noted in all.
  int get runs => _runs;
  int _runs = 0;

  final Stopwatch _time = clock.stopwatch()..start();

  /// When each run within the last [floor] was noted, by [_time].
  final List<Duration> _withinFloor = [];

  /// Notes one run.
  void note() {
    _runs++;
    final now = _time.elapsed;
    _withinFloor
      ..removeWhere((at) => now - at >= floor)
      ..add(now);
    if (_withinFloor.length > kRunawayCap) onRunaway?.call();
  }
}
