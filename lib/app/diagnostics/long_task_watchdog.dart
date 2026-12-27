// Task 2B-10: the long-task watchdog (D4, spec 5.13). A timer-gap probe on the
// UI isolate: a periodic timer compares the time since its last tick with the
// tick period. When the isolate was busy the timer fires late, and the
// lateness is the long task.
import 'dart:async';

import 'package:sky_core/sky_core.dart' show Pausable;

/// Logs the stretches for which the UI isolate was busy: one line at once for
/// the first long task, the later ones within [quiet] counted into the next
/// line. Started in debug and profile builds only (`AppStartup`).
///
/// It is [Pausable]: timers stop while a mobile app is suspended, and the
/// first tick back would be late by the whole suspension, so the probe stops
/// when the app leaves the foreground and restarts, with a fresh last tick,
/// when it returns.
///
/// Cost: in profile builds the 50 ms timer adds about 20 wakeups a second to
/// the UI isolate, visible in idle-power and CPU traces. Release builds never
/// start it.
final class LongTaskWatchdog implements Pausable {
  /// [warn] gets each line. [tick] is the period of the probe, [threshold] the
  /// lateness that makes a long task, [quiet] the least time between two
  /// lines. [elapsed] is a monotonic clock; when null, [start] starts a
  /// `Stopwatch` and reads that.
  LongTaskWatchdog({
    required void Function(String line) warn,
    Duration tick = const Duration(milliseconds: 50),
    Duration threshold = const Duration(milliseconds: 250),
    Duration quiet = const Duration(seconds: 10),
    Duration Function()? elapsed,
  }) : _warn = warn,
       _tick = tick,
       _threshold = threshold,
       _quiet = quiet,
       _elapsed = elapsed;

  final void Function(String line) _warn;
  final Duration _tick;
  final Duration _threshold;
  final Duration _quiet;
  Duration Function()? _elapsed;

  Timer? _timer;
  bool _paused = false;
  Duration _lastTick = Duration.zero;
  Duration? _lastLine;
  int _counted = 0;

  /// Whether the probe is going.
  bool get running => _timer != null;

  /// Starts the probe; a second call does nothing more.
  void start() {
    if (_timer != null) return;
    _paused = false;
    if (_elapsed == null) {
      final stopwatch = Stopwatch()..start();
      _elapsed = () => stopwatch.elapsed;
    }
    _arm();
  }

  void _arm() {
    _lastTick = _elapsed!();
    _timer = Timer.periodic(_tick, (_) => _onTick());
  }

  /// Stops the probe for good, and reports the long tasks that were counted
  /// and not yet reported.
  void stop() {
    final wasStarted = _timer != null || _paused;
    _timer?.cancel();
    _timer = null;
    _paused = false;
    if (wasStarted && _counted > 0) {
      final count = _counted;
      _counted = 0;
      _warn('Long task: $count more since');
    }
  }

  /// The app left the foreground: stops the timer and keeps the count.
  @override
  void pause() {
    if (_timer == null) return;
    _timer!.cancel();
    _timer = null;
    _paused = true;
  }

  /// The app is back: starts the timer again from a fresh last tick, so the
  /// time away is not measured.
  @override
  void resume() {
    if (!_paused) return;
    _paused = false;
    _arm();
  }

  void _onTick() {
    final now = _elapsed!();
    final late = now - _lastTick - _tick;
    _lastTick = now;
    if (late < _threshold) return;
    final last = _lastLine;
    if (last != null && now - last < _quiet) {
      _counted++;
      return;
    }
    final more = _counted > 0 ? ' ($_counted more since)' : '';
    _counted = 0;
    _lastLine = now;
    _warn('Long task: the UI isolate was busy ${late.inMilliseconds} ms$more');
  }
}
