import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/thread_time.dart';

/// Computes until the thread has used [milliseconds] of processor time: on a
/// busy machine, a loop that watched the wall clock would use less.
void compute(int milliseconds) {
  final start = threadClock().used;
  while ((threadClock().used - start).inMilliseconds < milliseconds) {}
}

/// Why a test of the thread's own clock cannot run, or false.
final _noThreadClock = Platform.isMacOS || Platform.isLinux
    ? false
    : 'the wall clock stands in here';

void main() {
  test('threadTime is what the work computes, however long it takes', () {
    final elapsed = Stopwatch()..start();
    final used = threadTime(() => compute(50));
    elapsed.stop();
    expect(used, greaterThanOrEqualTo(const Duration(milliseconds: 50)));
    // The clock counts this thread alone, in the units it should. A
    // millisecond, as the two clocks need not run at quite the same rate.
    expect(used, lessThan(elapsed.elapsed + const Duration(milliseconds: 1)));
  });

  test('threadTime leaves out what the work waits for', () {
    final used = threadTime(() => sleep(const Duration(milliseconds: 200)));
    expect(used, lessThan(const Duration(milliseconds: 100)));
  }, skip: _noThreadClock);

  test('threadTime refuses work that is not over when it returns', () {
    expect(() => threadTime(() async {}), throwsArgumentError);
  });

  test('threadClock names the thread', () {
    expect(threadClock().thread, threadClock().thread);
    expect(threadClock().thread, isNot(0));
  }, skip: _noThreadClock);
}
