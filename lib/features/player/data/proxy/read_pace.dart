/// How fast something comes, by a look at it now and then.
///
/// It has no clock of its own: whoever looks says when.
final class ReadPace {
  /// Remembers the looks of the last [memory].
  ReadPace({this.memory = const Duration(seconds: 25)});

  final Duration memory;

  /// Each look: when it was, how many bytes had come by then, and whether the
  /// reader had none left.
  final List<({Duration at, int bytes, bool waits})> _looks = [];

  void look(Duration at, {required int bytes, required bool waits}) {
    _looks.add((at: at, bytes: bytes, waits: waits));
    // One is as old as asked for, or older.
    while (_looks.length > 2 && at - _looks[1].at >= memory) {
      _looks.removeAt(0);
    }
  }

  void startOver() => _looks.clear();

  /// Bytes a second over the [time] that ended [ago]. Null before there was as
  /// much.
  double? over(Duration time, {Duration ago = Duration.zero}) {
    final end = _at(ago), start = _at(ago + time);
    if (end == null || start == null || end <= start) return null;
    return (_looks[end].bytes - _looks[start].bytes) *
        Duration.microsecondsPerSecond /
        (_looks[end].at - _looks[start].at).inMicroseconds;
  }

  /// In what share of the looks of the last [time] the reader waited, from 0 to
  /// 1. Null before there was as much.
  double? waitedOver(Duration time) {
    final start = _at(time);
    if (start == null || start == _looks.length - 1) return null;
    final looks = _looks.skip(start + 1);
    return looks.where((look) => look.waits).length / looks.length;
  }

  /// Whether what comes has grown by more than a third from the [time] before
  /// the last one to the last one: a connection at its start.
  bool growsOver(Duration time) {
    final last = over(time), before = over(time, ago: time);
    return last == null || before == null || last > before * 4 / 3;
  }

  /// The last look that is [ago] old, or older.
  int? _at(Duration ago) {
    if (_looks.isEmpty) return null;
    final until = _looks.last.at - ago;
    final index = _looks.lastIndexWhere((look) => look.at <= until);
    return index < 0 ? null : index;
  }
}
