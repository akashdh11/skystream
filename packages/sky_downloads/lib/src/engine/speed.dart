import 'dart:collection';

/// How fast a film arrives: that of the last few seconds.
///
/// It has no clock: it is told the time.
final class Speed {
  Speed({required this._over});

  final Duration _over;
  final Queue<({DateTime at, int bytes})> _seen = Queue();

  /// That so many [bytes] are there at the time [at].
  void saw(int bytes, DateTime at) {
    // Some were given up, or somebody has changed the clock.
    if (_seen.isNotEmpty &&
        (bytes < _seen.last.bytes || at.isBefore(_seen.last.at))) {
      _seen.clear();
    }
    _seen.add((at: at, bytes: bytes));
    // The first one is as old as the time looked at, or a little older.
    while (_seen.length > 2 &&
        !_seen.elementAt(1).at.isAfter(at.subtract(_over))) {
      _seen.removeFirst();
    }
  }

  /// Nothing is known any more.
  void forget() => _seen.clear();

  /// Bytes a second, or null when there is too little to tell.
  int? get perSecond {
    if (_seen.length < 2) return null;
    final time = _seen.last.at.difference(_seen.first.at);
    if (time < const Duration(milliseconds: 900)) return null;
    final bytes = _seen.last.bytes - _seen.first.bytes;
    return bytes * Duration.microsecondsPerSecond ~/ time.inMicroseconds;
  }
}
