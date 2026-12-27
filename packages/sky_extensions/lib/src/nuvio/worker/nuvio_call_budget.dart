/// One synchronous call's budget of wall time (Rulings 2E-27 and 2E-31): a
/// stopwatch started when the call starts, which the call's work reads as it
/// goes. Past the cap the work throws the call's error, which ends the call
/// with a reason the scraper sees.
library;

/// The wall time one call may take, read by its work.
///
/// [tick] is the cheap read: it counts the work done, and reads the
/// stopwatch once 1,024 units have gone by since its last read. Work that is
/// cheap per unit ticks per unit, and work that is dear says so with its
/// weight. [check] reads the stopwatch at once, for work whose units are each
/// dear, such as a page's text.
final class NuvioCallBudget {
  /// A budget of [cap] from now, whose error past it is [over]'s.
  NuvioCallBudget(Duration cap, this._over)
    : _capMicros = cap.inMicroseconds,
      _watch = Stopwatch()..start();

  final int _capMicros;
  final Exception Function() _over;
  final Stopwatch _watch;
  int _pending = 0;

  /// Counts [work] units done, and past 1,024 since the last read, reads the
  /// stopwatch: past the cap, it throws.
  void tick([int work = 1]) {
    _pending += work;
    if (_pending < _readEvery) return;
    _pending = 0;
    if (_watch.elapsedMicroseconds > _capMicros) throw _over();
  }

  /// Reads the stopwatch now: past the cap, it throws.
  void check() {
    _pending = 0;
    if (_watch.elapsedMicroseconds > _capMicros) throw _over();
  }

  static const _readEvery = 1024;
}

/// [cap] as a reason says it: `3 s`, or `150 ms`.
String nuvioCapText(Duration cap) => cap.inMilliseconds % 1000 == 0
    ? '${cap.inSeconds} s'
    : '${cap.inMilliseconds} ms';
