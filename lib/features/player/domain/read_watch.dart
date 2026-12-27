/// Sees from the figures of an engine whether a film comes in though nothing of
/// it is loaded: an engine that knows no other way to a place reads the film
/// through until it is there, and throws away what lies before.
///
/// What it is told are the engine's own figures of the line, looked at every
/// few seconds.
final class ReadWatch {
  /// Slower than this part of what the film needs it never gets anywhere: a
  /// server that sends a few bytes now and then is as good as dead.
  static const double _least = 0.25;

  /// What a film needs that doesn't say so, in bits a second.
  static const int _assumed = 1000000;

  int? _last;

  /// One look at the figures. Whether the film has come in since the one before.
  ///
  /// A figure that is the same to the byte wasn't measured anew. An engine that
  /// rests goes on saying the last one, and so does one whose reader is stuck.
  bool comesIn({required int? bytesPerSecond, int? filmBitsPerSecond}) {
    final before = _last;
    _last = bytesPerSecond;
    if (bytesPerSecond == null || before == null || bytesPerSecond == before) {
      return false;
    }
    final needs = filmBitsPerSecond != null && filmBitsPerSecond > 0
        ? filmBitsPerSecond
        : _assumed;
    return bytesPerSecond * 8 >= needs * _least;
  }

  /// Another source, or the same one opened again.
  void startOver() => _last = null;
}
