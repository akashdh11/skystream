import 'dart:math';

import 'line_speed.dart';

/// How fast a film comes before its first picture. It shows within a second when
/// that would take too long.
final class StartPace {
  static const _second = 1000000;

  /// It takes so long to tell: a film comes in bursts.
  static const _shortest = 3 * _second ~/ 4;

  /// A shorter wait isn't worth a change.
  static const _patience = 4 * _second;

  /// What a change costs besides the loading: the servers are asked anew, for the
  /// sound as well.
  static const _change = _second;

  /// The first look that found something of the film, and the newest that found
  /// more. In between mpv may read what doesn't show, like the sound.
  _Look? _first;
  _Look? _last;

  /// The newest look, whatever it found.
  _Look? _newest;

  /// For how long nothing has come up to that one, and the longest that this
  /// took since the first look: a server that stops for a moment says nothing of
  /// the line.
  int _silence = 0;
  int _pause = 0;

  /// mpv reads somewhere else from now on.
  void restart() => _first = _last = _newest = null;

  /// Takes in one look at what is loaded.
  void look(int now, BufferState buffer) {
    if (buffer.loading != Loading.runs) return restart();
    if (buffer.bytes == 0 || buffer.until <= Duration.zero) return;
    final look = (
      at: now,
      until: buffer.until.inMicroseconds,
      bytes: buffer.bytes,
    );
    final last = _last;
    if (last == null || look.until < last.until || look.bytes < last.bytes) {
      _first = _last = look;
      _silence = _pause = 0;
    } else {
      final isSilent = look.bytes == _newest!.bytes;
      _silence = isSilent ? _silence + look.at - _newest!.at : 0;
      _pause = max(_pause, _silence);
      if (look.until > last.until) _last = look;
    }
    _newest = look;
  }

  /// What the line carries, in bits a second, if the film comes more slowly than
  /// it plays at [speed]. Null as long as nothing says so.
  int? tooSlowFor(double speed) {
    if (_came case (:final film, :final bits, :final time)
        when time >= _shortest && film < time * speed) {
      return bits * _second ~/ time;
    }
    return null;
  }

  /// Whether the first picture is worth a change to a quality that needs [share]
  /// of what this one does. It comes once the film is loaded up to [awaited], and
  /// all that is there goes with the change.
  bool isWorth(double share, {required Duration awaited}) {
    final (:film, bits: _, :time) = _came!;
    final goal = awaited.inMicroseconds;
    final left = (goal - _last!.until) * time / film;
    final anew = (goal - _first!.until) * share * time / film + _change;
    return left > max(_patience, anew);
  }

  /// Microseconds of the film and bits, and the time they took without the
  /// longest pause.
  ({int film, int bits, int time})? get _came => switch ((_first, _last)) {
    (final first?, final last?) when last.until > first.until => (
      film: last.until - first.until,
      bits: (last.bytes - first.bytes) * 8,
      time: last.at - first.at - _pause,
    ),
    _ => null,
  };
}

/// When it was, how far the film was loaded, and how many bytes that were.
typedef _Look = ({int at, int until, int bytes});
