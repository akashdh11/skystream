import 'package:flutter/foundation.dart' show immutable;

/// How this device's film runs, at the moment it is asked.
@immutable
final class PartyFilm {
  const PartyFilm({
    required this.place,
    this.isPlaying = false,
    this.isLoading = false,
    this.hasEnded = false,
    this.rate = 1,
  });

  final Duration place;

  /// Whether it plays, or would but for the network, rather than being paused.
  final bool isPlaying;

  /// Whether it shows no moving picture though it should: it opens, has stopped
  /// for want of data, or goes to another place.
  final bool isLoading;

  final bool hasEnded;
  final double rate;
}

/// What to do to the film to be in step: nothing where all are null.
@immutable
final class PartyStep {
  const PartyStep({this.play, this.goTo, this.rate});

  static const none = PartyStep();

  final bool? play;
  final Duration? goTo;
  final double? rate;

  @override
  bool operator ==(Object other) =>
      other is PartyStep &&
      other.play == play &&
      other.goTo == goTo &&
      other.rate == rate;

  @override
  int get hashCode => Object.hash(play, goTo, rate);

  @override
  String toString() => 'PartyStep(play: $play, goTo: $goTo, rate: $rate)';
}

/// Keeps one film in step with its party, asked every half second.
///
/// - Less than [near] apart nothing is done.
/// - From [apart] on it plays a little faster or slower until it is [near] again:
///   nobody hears or sees that.
/// - More than [far] behind it jumps, and aims ahead by as long as its last jumps
///   took to show a picture. Is it far behind again when it has landed, it plays
///   faster for a while before the next jump, and longer each time: a source that
///   loads slowly would do nothing but jump else. More than [far] ahead it waits where it is, with what
///   it has loaded, for a jump would have to load anew; only a place that is
///   further ahead than [longestWait] is jumped back from.
///
/// While the party stands still all go to the same picture, to start together.
final class PartyFollow {
  static const Duration near = Duration(milliseconds: 200);
  static const Duration apart = Duration(milliseconds: 600);
  static const Duration far = Duration(milliseconds: 2500);
  static const Duration longestWait = Duration(seconds: 12);

  /// Standing still, a picture may be this far from the party's.
  static const Duration nearStill = Duration(milliseconds: 1500);

  static const double faster = 1.08;
  static const double slower = .92;

  /// How long no jump follows another; twice as long after each that missed, up to
  /// [longestRest].
  static const Duration rest = Duration(seconds: 6);
  static const Duration longestRest = Duration(minutes: 1);

  /// What a jump is thought to take, at the least and at the most.
  static const Duration _quickJump = Duration(milliseconds: 200);
  static const Duration _slowJump = Duration(seconds: 10);

  /// How often in a row it has to be [apart] before the rate changes: one late
  /// report is no drift.
  static const int _looks = 3;

  Duration? _jumpedAt;
  bool _hasLanded = true;
  Duration _jumpTakes = const Duration(milliseconds: 500);
  Duration _rests = rest;
  bool _isCatchingUp = false;
  bool _isWaiting = false;
  int _apartFor = 0;

  /// The next step of [film] towards the party's [place], where it [runs] or stands
  /// still. [now] comes from a clock that only goes forward.
  PartyStep step(
    PartyFilm film, {
    required Duration place,
    required bool runs,
    required Duration now,
  }) {
    if (film.hasEnded) return PartyStep.none;
    if (film.isLoading) {
      final wasCatchingUp = _isCatchingUp;
      _isCatchingUp = false;
      return wasCatchingUp ? const PartyStep(rate: 1) : PartyStep.none;
    }
    _land(now);
    final ahead = film.place - place;
    final play = film.isPlaying == runs ? null : runs;
    final jumpedAt = _jumpedAt;
    final rests = jumpedAt != null && now - jumpedAt < _rests;

    if (!runs) {
      _isWaiting = false;
      return PartyStep(
        play: play,
        goTo: ahead.abs() > nearStill && !rests ? _jumpTo(place, now) : null,
        rate: _evenRate(film),
      );
    }
    if (_isWaiting ? ahead > near : ahead > far && ahead <= longestWait) {
      _isWaiting = true;
      return PartyStep(
        play: film.isPlaying ? false : null,
        rate: _evenRate(film),
      );
    }
    _isWaiting = false;
    if (ahead.abs() > far && !rests) {
      if (jumpedAt != null) {
        final longer = _rests * 2;
        _rests = longer > longestRest ? longestRest : longer;
      }
      final to = _jumpTo(place + _jumpTakes, now);
      return PartyStep(play: play, goTo: to, rate: _evenRate(film));
    }
    if (ahead.abs() < near) {
      _jumpedAt = null;
      _rests = rest;
    }
    _apartFor = ahead.abs() > apart ? _apartFor + 1 : 0;
    if (_isCatchingUp ? ahead.abs() > near : _apartFor >= _looks) {
      _isCatchingUp = true;
      final rate = ahead > Duration.zero ? slower : faster;
      return PartyStep(play: play, rate: _isAt(film, rate) ? null : rate);
    }
    return PartyStep(play: play, rate: _evenRate(film));
  }

  /// Forgets all but how long a jump takes: another film, or another source.
  void startAnew() {
    _jumpedAt = null;
    _hasLanded = true;
    _rests = rest;
    _isCatchingUp = false;
    _isWaiting = false;
    _apartFor = 0;
  }

  Duration _jumpTo(Duration place, Duration now) {
    _jumpedAt = now;
    _hasLanded = false;
    _isCatchingUp = false;
    _apartFor = 0;
    return place < Duration.zero ? Duration.zero : place;
  }

  /// The film shows a picture: after a jump, that says how long one takes.
  void _land(Duration now) {
    final jumpedAt = _jumpedAt;
    if (_hasLanded || jumpedAt == null) return;
    _hasLanded = true;
    final took = (_jumpTakes + (now - jumpedAt)) ~/ 2;
    _jumpTakes = took < _quickJump
        ? _quickJump
        : took > _slowJump
        ? _slowJump
        : took;
  }

  /// Back to the usual rate, or null where the film has it.
  double? _evenRate(PartyFilm film) {
    _isCatchingUp = false;
    return _isAt(film, 1) ? null : 1;
  }

  /// An engine says 1.0800000429 for 1.08.
  static bool _isAt(PartyFilm film, double rate) =>
      (film.rate - rate).abs() < .01;
}
