// What the redaction's timing tests read (Ruling 2E-85): the best of five runs
// after one that warms the work up, each by the processor time it uses, so that
// a busy machine does not fail a bound that the work keeps.

// By path: sky_core cannot depend on sky_test, which needs Flutter. This file
// of it does not.
// ignore: avoid_relative_lib_imports
import '../../../sky_test/lib/thread_time.dart';

/// The best of five timed runs of [work], after one untimed run.
Duration bestOfFive(void Function() work) {
  work();
  var best = const Duration(days: 1);
  for (var i = 0; i < 5; i++) {
    final used = threadTime(work);
    if (used < best) best = used;
  }
  return best;
}
