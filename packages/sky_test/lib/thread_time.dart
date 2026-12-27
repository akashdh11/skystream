/// The processor time a call uses of its thread ([threadTime]), for the tests
/// that hold code to a time limit: on a busy machine a call takes several times
/// as long, but uses hardly more of its thread.
///
/// Pure Dart, and an entry point of its own, for the packages that cannot take
/// the whole of sky_test: sky_core has no Flutter, so its tests import this
/// file by path.
library;

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

/// The number of `CLOCK_THREAD_CPUTIME_ID` where tests run, or null: the wall
/// clock stands in there.
final int? _clockId = Platform.isMacOS
    ? 16
    : Platform.isLinux
    ? 3
    : null;

@Native<Int Function(Int, Pointer<Int64>)>(
  symbol: 'clock_gettime',
  isLeaf: true,
)
external int _clockGetTime(int clock, Pointer<Int64> time);

@Native<UintPtr Function()>(symbol: 'pthread_self', isLeaf: true)
external int _pthreadSelf();

/// A `struct timespec`: seconds, then nanoseconds.
final Int64List _timespec = Int64List(2);

final Stopwatch _wall = Stopwatch()..start();

/// The processor time the calling thread has used so far, and which thread that
/// is.
///
/// An isolate runs an event on one thread from start to end, but may run the
/// next event on another: only two readings of the same thread have a
/// difference that means something.
({int thread, Duration used}) threadClock() {
  final id = _clockId;
  if (id == null || _clockGetTime(id, _timespec.address) != 0) {
    return (thread: 0, used: _wall.elapsed);
  }
  return (
    thread: _pthreadSelf(),
    used: Duration(microseconds: _timespec[0] * 1000000 + _timespec[1] ~/ 1000),
  );
}

/// The processor time that [work], a synchronous call, uses of its thread.
///
/// Time that [work] only waits (for a core, a disk, a lock, `sleep`) does not
/// count, nor does what another isolate does for it. A limit on either of those
/// needs a [Stopwatch].
///
/// Off macOS and Linux this is the wall clock's time.
Duration threadTime(void Function() work) {
  if (work is Future<Object?> Function()) {
    // The time to its first await would pass any limit.
    throw ArgumentError.value(work, 'work', 'must be synchronous');
  }
  final start = threadClock().used;
  work();
  return threadClock().used - start;
}
