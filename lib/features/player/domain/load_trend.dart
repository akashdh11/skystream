/// Whether what loads for a film stays too little, by how far it is loaded at
/// each look.
///
/// Many servers start each request slowly: with 0.4 MB in its second second and
/// 14 in its sixth. A film that has just been opened, or sent to another place,
/// may stand by then and yet have all that it needs in a moment. So nothing is
/// said in the first four seconds, nor while more comes than shortly before, nor
/// while as much comes as is played.
final class LoadTrend {
  LoadTrend({required this.every})
    : _looks = _stretch.inMicroseconds ~/ every.inMicroseconds;

  /// How much time lies between two looks.
  final Duration every;

  /// What is compared: what came in this time, and in the same time before.
  static const Duration _stretch = Duration(seconds: 2);

  /// How much more than before is more, in percent: a film's seconds aren't all
  /// of one weight.
  static const int _more = 125;

  /// How much of what is played is clearly too little, in percent.
  static const int _little = 80;

  /// No film that gets too little is loaded so much further from one look to the
  /// next. It is at another place then: a resumed film's, or one of a jump that
  /// the engine tells of a moment late.
  static const Duration _leap = Duration(seconds: 10);

  final int _looks;

  /// How far the film was loaded at the last looks.
  final List<Duration> _reached = [];
  Object? _asked;
  double? _rate;

  /// One look at a film that is loaded up to [reach]. True where too little
  /// comes, and it isn't getting better.
  ///
  /// [asked] is what the viewer has asked for so far: with another place or
  /// another sound track the engine loads anew. At a [rate] of 2 a film is
  /// played twice as fast, and needs twice as much. An engine that has all it can
  /// hold takes as much as is played: so what came at another rate says nothing.
  bool staysTooSlow(Duration reach, {required Object asked, double rate = 1}) {
    if (asked != _asked || rate != _rate) startOver();
    _asked = asked;
    _rate = rate;
    if (_reached.lastOrNull case final last?
        when (reach - last).abs() > _leap) {
      startOver();
    }
    _reached.add(reach);
    if (_reached.length <= 2 * _looks) return false;
    if (_reached.length > 2 * _looks + 1) _reached.removeAt(0);
    final came = _reached.last - _reached[_looks];
    final before = _reached[_looks] - _reached.first;
    return came < _stretch * rate && came * 100 <= before * _more;
  }

  /// For how long the [ahead] of a film lasts at a [rate], by what came in the
  /// last two seconds. Null where that is about as much as is played, or where
  /// nothing came in one of them: an engine that holds all it can rests.
  Duration? lasts(Duration ahead, {double rate = 1}) {
    if (_reached.length <= _looks) return null;
    final now = _reached.length - 1;
    final [first, middle, last] = [
      for (final ago in [_looks, _looks ~/ 2, 0]) _reached[now - ago],
    ];
    final came = last - first;
    if (first >= middle ||
        middle >= last ||
        came * 100 >= _stretch * rate * _little) {
      return null;
    }
    return ahead * (1 / (rate - came.inMicroseconds / _stretch.inMicroseconds));
  }

  /// What comes next is another load.
  void startOver() => _reached.clear();
}

/// Whether the line stays too narrow for a film that still opens, by what the
/// engine says of both at each look. Some engines can't tell how far a film is
/// loaded before they show it: they know its rate from its index, long before
/// its first picture is whole.
final class LineTrend {
  LineTrend({required Duration every})
    : _looks = _stretch.inMicroseconds ~/ every.inMicroseconds;

  /// What is compared: a look, and the one so long before it.
  static const Duration _stretch = Duration(seconds: 2);

  /// How much of what the film needs is clearly too little, in percent: a film's
  /// rate is only its mean.
  static const int _little = 80;

  /// How much more than before is more, in percent.
  static const int _more = 125;

  /// How many seconds of a film are enough for its first picture.
  static const int _enough = 5;

  final int _looks;
  final List<int> _rates = [];

  /// One look: [bytes] a second come, and the film has [bits] a second, null
  /// for what the engine can't tell yet. True where too little comes, and it
  /// isn't getting better. At a [rate] of 2 a film is played twice as fast, and
  /// needs twice as much.
  ///
  /// [held] is how many bytes the engine has ahead. One that has enough of them
  /// takes no more, and the line is quiet for that reason alone.
  bool staysTooLittle({int? bytes, int? bits, int? held, double rate = 1}) {
    if (bytes == null ||
        bits == null ||
        bits <= 0 ||
        held != null && held * 8 >= bits * rate * _enough) {
      startOver();
      return false;
    }
    _rates.add(bytes);
    if (_rates.length <= _looks) return false;
    if (_rates.length > _looks + 1) _rates.removeAt(0);
    return bytes * 8 * 100 < bits * rate * _little &&
        bytes * 100 <= _rates.first * _more;
  }

  void startOver() => _rates.clear();
}
