import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// Runs [body] on a clock that stands still until the test moves it: that of the
/// timers and that of the port.
///
/// Make what is under test inside of [body], or its first futures end on the real
/// clock.
///
/// What is printed comes at once, as in Flutter's tests of widgets. Else Flutter
/// holds back what comes after 12 KB in one second of the real clock, whichever
/// tests that was in, and its timer for that would be one of [body]'s.
void onFakeClock(void Function(FakeClock clock) body) {
  final print = debugPrint;
  if (print == debugPrintThrottled) debugPrint = debugPrintSynchronously;
  fakeAsync((async) {
    debugMonotonicMicros = 0;
    try {
      body(FakeClock._(async));
    } finally {
      debugMonotonicMicros = null;
      debugPrint = print;
    }
  });
}

final class FakeClock {
  FakeClock._(this._async);

  final FakeAsync _async;

  /// The seconds that have passed.
  double get now => debugMonotonicMicros! / 1e6;

  /// The timers that wait, for a test that wants none left.
  int get timers => _async.pendingTimers.length;

  /// Lets everything arrive that is on its way. No time passes.
  void settle() => _async.elapse(Duration.zero);

  /// Lets [time] pass. What runs meanwhile reads the time it is, to 5 ms.
  void pass(Duration time) {
    settle();
    const step = Duration(milliseconds: 5);
    var left = time;
    while (left > Duration.zero) {
      final now = left < step ? left : step;
      debugMonotonicMicros = debugMonotonicMicros! + now.inMicroseconds;
      _async.elapse(now);
      left -= now;
    }
  }
}
