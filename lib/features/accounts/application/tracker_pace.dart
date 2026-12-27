import 'package:clock/clock.dart';
import 'package:sky_data/sky_data.dart'
    show
        TrackerAlreadyThere,
        TrackerFailure,
        TrackerNotFound,
        TrackerRateLimited,
        TrackerUnreadable;

/// The wait after the [count]th failure in a row: 30 seconds, then twice as long
/// each time, up to two hours.
Duration trackerBackoff(int count) {
  const longest = Duration(hours: 2);
  // Eight doublings are more than two hours.
  if (count > 8) return longest;
  final wait = const Duration(seconds: 30) * (1 << (count < 1 ? 0 : count - 1));
  return wait < longest ? wait : longest;
}

/// When a service may be asked again (Ruling 6E-R16).
///
/// - **It asked for quiet,** a 429: nobody asks it anything until then
///   ([isQuiet]), whatever it is about.
/// - **It gave no answer,** or one that is about the app and not about what was
///   asked: what waits for it waits on ([next]). What somebody does right now is
///   tried all the same.
///
/// It lives as long as the app does: after a restart each service is asked once.
final class TrackerPace {
  DateTime? _quietUntil;
  DateTime? _nextTry;
  int _failures = 0;

  /// The longest quiet that is kept. A service that asks for more is asked once
  /// a day.
  static const _longestQuiet = Duration(days: 1);

  /// The shortest quiet that a service is believed to mean.
  static const _shortestQuiet = Duration(seconds: 1);

  /// Until when the service asked for quiet, or null when that is over.
  DateTime? get quietUntil => _ahead(_quietUntil, _longestQuiet);

  /// Whether the service asked for quiet, and the time isn't over.
  bool get isQuiet => quietUntil != null;

  /// How much of the quiet is left.
  Duration get quietLeft =>
      quietUntil?.difference(clock.now()) ?? Duration.zero;

  /// When what waits may be tried again, or null for now.
  DateTime? get next {
    final quiet = quietUntil;
    final retry = _retryAt;
    if (quiet == null || retry == null) return quiet ?? retry;
    return quiet.isAfter(retry) ? quiet : retry;
  }

  /// The service answered.
  void answered() {
    _failures = 0;
    _nextTry = null;
  }

  /// The service failed over [why].
  void failed(TrackerFailure why) {
    switch (why) {
      // It is there, and it read the question.
      case TrackerNotFound() || TrackerAlreadyThere() || TrackerUnreadable():
        answered();
      case TrackerRateLimited(:final retryAfter):
        // A wait of nothing, or until a time that is over by this device's
        // clock, would have it asked again at once, and again.
        final asked = retryAfter != null && retryAfter >= _shortestQuiet
            ? retryAfter
            : trackerBackoff(++_failures);
        _quietUntil = clock.now().add(
          asked < _longestQuiet ? asked : _longestQuiet,
        );
      default:
        missed();
    }
  }

  /// No use came of asking: the next try waits.
  ///
  /// What failed while the last wait still runs says nothing new. Somebody who
  /// pauses and plays on through an outage would put off for hours what waits.
  void missed() {
    if (_retryAt != null) return;
    _nextTry = clock.now().add(trackerBackoff(++_failures));
  }

  DateTime? get _retryAt => _ahead(_nextTry, trackerBackoff(99));

  /// The device has a network again: what failed without one is tried now.
  void networkBack() => answered();

  /// [at] when it is still to come. One further off than [longest] was set
  /// before somebody put the device's clock back, and is over.
  static DateTime? _ahead(DateTime? at, Duration longest) {
    if (at == null) return null;
    final left = at.difference(clock.now());
    return left > Duration.zero && left <= longest ? at : null;
  }
}
