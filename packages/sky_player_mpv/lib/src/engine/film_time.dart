import 'dart:math' as math;

/// Turns mpv's time into the port's positions and back. The two run side by
/// side, always the same step apart, until mpv's time leaps although nobody
/// sought.
///
/// It does at a cut in a stream, where another encoder took over: by hours, or to
/// zero, where it stands for seconds. The film goes on all the while, and so do
/// the positions ([follow]).
final class FilmTime {
  /// How far the position is ahead of mpv's time, in seconds.
  double _ahead = 0;

  /// The time mpv said last. Null when the next one can't be compared with it.
  ({double time, int at})? _last;

  /// How long the film has played since mpv last said another time, in seconds.
  /// Its time is that of the picture, which may stand while the sound plays on: a
  /// slide, or a hole in the video. Then it catches up in one step.
  double _unseen = 0;

  /// How it was before the newest leap, and the time that one went to.
  ({double time, double ahead, Duration begin})? _leap;

  /// How long the film has played since that leap, in seconds.
  double _sinceLeap = 0;

  /// Whether mpv's time stands at zero since it leapt there.
  bool _stands = false;

  /// The position where mpv's present clock began. A time that comes out before
  /// this one is of another clock.
  Duration get begin => _begin;
  Duration _begin = Duration.zero;

  /// The position at mpv's [time].
  Duration positionOf(double time) {
    final micros = ((time + _ahead) * Duration.microsecondsPerSecond).round();
    return Duration(microseconds: micros < 0 ? 0 : micros);
  }

  /// mpv's time at [position]. Never below zero: mpv counts a time with a minus
  /// from the film's end.
  double timeOf(Duration position) => math.max(
    0,
    position.inMicroseconds / Duration.microsecondsPerSecond - _ahead,
  );

  /// Another file begins, and its time is the position.
  void restart() {
    _leap = null;
    _ahead = 0;
    _begin = Duration.zero;
    forget();
  }

  /// From now on mpv's [time] is this [position]: a live stream that was opened
  /// again goes on there.
  void goOn({required double time, required Duration position}) {
    _leap = null;
    _ahead = position.inMicroseconds / Duration.microsecondsPerSecond - time;
    _begin = position;
    forget();
  }

  /// mpv went to another place by itself, or was told to. That is no leap.
  void forget() {
    _last = null;
    _unseen = 0;
    _stands = false;
  }

  /// The film leapt to [time] because a part of it is missing. That is no cut: the
  /// position leaps along.
  void jumpTo(double time) {
    if (_leap case final leap? when (leap.time - time).abs() < _mostOff) {
      _ahead = leap.ahead;
      _begin = leap.begin;
    }
    _leap = null;
    forget();
  }

  /// mpv said [time] at [at], a moment in microseconds. The film has played at
  /// [rate] since the last one, or has stood if it isn't [moving].
  void follow(
    double time, {
    required int at,
    required double rate,
    required bool moving,
  }) {
    final last = _last;
    _last = (time: time, at: at);
    if (last == null) return;
    final passed = (at - last.at) / Duration.microsecondsPerSecond * rate;
    final played = _unseen + (moving ? passed : 0);
    if (moving) _sinceLeap += passed;
    if (!_stands && time == last.time) {
      _unseen = played;
      return;
    }
    final step = time - last.time;
    // It can lag far behind the clock: the computer slept.
    final most = _unseen + passed + _mostOff;
    _unseen = 0;
    if (!_stands && step > -_mostOff && step < most) return;
    // While mpv starts anew behind a leap, it says where the last seek went. So
    // two of them in a row are one.
    final (:ahead, :begin, time: _) = switch (_leap) {
      final leap? when _sinceLeap < _soon => leap,
      _ => (time: time, ahead: _ahead, begin: _begin),
    };
    _leap = (time: time, ahead: ahead, begin: begin);
    _sinceLeap = 0;
    _ahead += last.time + played - time;
    _begin = positionOf(time);
    _stands = time == 0;
  }

  /// How far mpv's time may be off what the clock says, in seconds.
  static const _mostOff = 5;

  /// How long it plays at least from one cut to the next, in seconds.
  static const _soon = 1;
}
