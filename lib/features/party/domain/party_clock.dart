/// The server's clock, as this device reckons it from the answers to its looks.
///
/// It runs on a stopwatch: the device's own clock can be set while a film runs. An
/// answer is as good as its way was short, since nobody knows which half of the way
/// took longer. So the one with the shortest way counts, until a new round of looks
/// has a better one or [forget] was called.
final class PartyClock {
  /// [elapsed] is a stopwatch's.
  PartyClock(this._elapsed);

  final Duration Function() _elapsed;

  /// The looks that wait for their answer.
  final _asked = <int>{};

  int? _offset;
  int _way = 0;

  int get _now => _elapsed().inMilliseconds;

  /// Whether the server's time is known.
  bool get isKnown => _offset != null;

  /// The server's time in milliseconds. Before the first answer a place in the film
  /// can't be reckoned from it.
  int get now => _now + (_offset ?? 0);

  /// Begins a look: what the server sends back with its answer.
  int ask() {
    final now = _now;
    _asked.add(now);
    return now;
  }

  /// The answer to [look]: the server's time was [server].
  void heard(int look, int server) {
    if (!_asked.remove(look)) return;
    final way = _now - look;
    if (_offset != null && way > _way) return;
    _way = way;
    _offset = server + way ~/ 2 - _now;
  }

  /// The device slept, and the stopwatch may have stood still: the next answer
  /// counts, whatever its way.
  void forget() {
    _asked.clear();
    _offset = null;
  }

  /// A new round begins. Its answers count where they are nearly as good as the best
  /// one so far, which grows old.
  void renew() => _way += 50;
}
