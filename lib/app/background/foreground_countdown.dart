import 'dart:async' show Timer;

import 'package:flutter/foundation.dart' show ValueListenable, VoidCallback;

/// Calls back once the app has been in the foreground for a given time in all:
/// its timer runs only while the foreground signal is true, and a stay in the
/// background holds the count where it was until the app is back.
///
/// Start-up counts 20 s of foreground time with it, for a session that never
/// goes idle: start-up is complete at the first idle moment or then, whichever
/// comes first (Review Focus 2).
///
/// - **The count** starts when this is made, if the app is in the foreground,
///   or at its first return otherwise. A stay in the background stops it, and
///   the next return goes on with what was left.
/// - **Each stay** is timed by a `Timer` while it lasts, and its length is read
///   from a monotonic `Stopwatch` when it ends, so a step of the wall clock
///   during a stay changes nothing: a TV stick that boots with the wrong time
///   has it set by NTP seconds into the session, forward or back (1G Ruling
///   31's reason). A stay never counts as more than what was left.
/// - **The call** comes once, from the timer, and the countdown is then over:
///   it listens no more.
final class ForegroundCountdown {
  /// Counts [duration] of the foreground time that [foreground] reports, and
  /// calls [onDone] when it is spent.
  ///
  /// [newStopwatch] makes the stopwatch that times each stay: Dart's monotonic
  /// [Stopwatch] unless a test gives `clock.stopwatch`, which follows its fake
  /// time.
  ForegroundCountdown({
    required ValueListenable<bool> foreground,
    required Duration duration,
    required VoidCallback onDone,
    Stopwatch Function() newStopwatch = Stopwatch.new,
  }) : _foreground = foreground,
       _left = duration,
       _onDone = onDone,
       _newStopwatch = newStopwatch {
    _foreground.addListener(_changed);
    if (_foreground.value) _run();
  }

  final ValueListenable<bool> _foreground;
  final VoidCallback _onDone;
  final Stopwatch Function() _newStopwatch;

  /// The foreground time still to go.
  Duration _left;

  /// Set while the app is in the foreground and the count goes on.
  Timer? _timer;

  /// Times the stay in the foreground that [_timer] times.
  Stopwatch? _stay;

  bool _over = false;

  void _changed() {
    if (_over) return;
    if (_foreground.value) {
      if (_timer == null) _run();
    } else {
      _hold();
    }
  }

  void _run() {
    _stay = _newStopwatch()..start();
    _timer = Timer(_left, _fire);
  }

  void _hold() {
    final timer = _timer;
    final stay = _stay;
    if (timer == null || stay == null) return;
    timer.cancel();
    _timer = null;
    final spent = stay.elapsed;
    _left = spent >= _left ? Duration.zero : _left - spent;
  }

  void _fire() {
    _timer = null;
    dispose();
    _onDone();
  }

  /// Stops the count for good: [onDone] is not called after this. Doing it
  /// again does nothing.
  void dispose() {
    if (_over) return;
    _over = true;
    _timer?.cancel();
    _timer = null;
    _foreground.removeListener(_changed);
  }
}
