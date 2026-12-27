import 'dart:math';

import 'playlist_facts.dart';

/// Whether what plays is live, and whether mpv knows how long it is.
///
/// Where nobody says how long a stream is, mpv takes what it has read for the
/// length. That may be a channel, or a film: its server doesn't know how large it
/// is, its playlist lacks the last line, or it is still being made. Time tells
/// them apart. The end of a film stands still, or comes faster than the film
/// plays. Only that of a channel comes as fast as time passes. Where the playlist
/// itself can be asked ([PlaylistFacts]) it is known sooner: only a channel's
/// drops its first parts. Who makes a film just as fast as it plays can't be told
/// from a channel by the time, so one that is known to be a film isn't live by it.
///
/// Until that is sure ([isLive] is null) nobody may be told that it is live, nor
/// how long it is. One that is wrongly called live can't be sought in, and has no
/// end.
final class LiveSign {
  /// [hint] is what the source says, and [isKnownFilm] as well.
  LiveSign(this._hint, {this._isKnownFilm = false}) : _isLive = _hint;

  final bool? _hint;
  final bool _isKnownFilm;

  /// Null while it isn't known yet.
  bool? get isLive => _isLive;
  bool? _isLive;

  /// Whether it has to be played as a channel: it is one, or mpv holds all that
  /// there is of its playlist, and nobody knows whether that is its end.
  bool get isOpenEnded => _isLive ?? _isOpenEnded;
  bool _isOpenEnded = false;

  /// Whether mpv's length is that of the film, and not of what it has read.
  bool get knowsLength => _isLive != true && (_knowsLength || _stoodAt != null);
  bool _knowsLength = false;

  /// Whether no look can change any of this any more.
  bool get isSettled => _isLive == true || _knowsLength;

  /// Where a playlist without its last line ends after all, in seconds of mpv's
  /// time. It is the film's length, since a film like that begins at zero.
  double? get stoodAt => _stoodAt;
  double? _stoodAt;

  /// When all there is of a playlist was there for the first time, and when
  /// somebody looked last.
  int? _since;
  int? _lookedAt;

  /// How the end moves of what mpv holds.
  final _buffer = _End();

  /// What is known of the playlists that were fetched while it plays, and how
  /// often one had been when somebody looked last. Each is compared only with
  /// itself: two qualities of a film needn't count their parts from the same
  /// number, nor come to the same length.
  final Map<int, _Playlist> _lists = {};
  int? _fetches;

  /// Whether its playlist has dropped its first parts: see [drop].
  bool get hasDropped => _hasDropped;
  bool _hasDropped = false;

  /// Its playlist has dropped its first parts. That can be heard before there is a
  /// picture to look at.
  void drop() {
    if (isSettled) return;
    _hasDropped = true;
    sayLive();
  }

  /// Its manifest says that it is a channel. That is known before the picture, too.
  void sayLive() {
    if (isSettled) return;
    _isOpenEnded = true;
    _stoodAt = null;
    _isLive = _hint ?? true;
  }

  /// Takes a look at what plays, [at] a moment in microseconds. The first one
  /// belongs to the first picture. All else is in seconds.
  ///
  /// [readTo]: how far mpv has read the track it has read farthest. [bufferEnd]:
  /// how far the film is there, on all tracks. Null while that says nothing of
  /// the film's end, since mpv wants no more for now, or the server is away.
  /// [isFile]: the server knows how large it is or sends any part of it, or it is
  /// of a kind that only films are. [hasMoved]: it was sent to another place, and
  /// what mpv has read there may be less than before. [saysLength]: it had its
  /// length as soon as it was open. [list]: what its playlist says, if it can be
  /// asked.
  void look({
    required int at,
    required double? duration,
    required double? readTo,
    required double? bufferEnd,
    bool hasReadAll = false,
    bool isInParts = false,
    bool isDash = false,
    bool isFile = false,
    bool hasMoved = false,
    bool saysLength = false,
    PlaylistFacts? list,
  }) {
    if (isSettled) return;
    if (list != null && list.isWhole) {
      // mpv has its length only if it was whole when the film was opened.
      if (_fetches != null) _stoodAt = list.length;
      _knowsLength = true;
      _isLive = false;
      return;
    }
    if (duration != null &&
        list == null &&
        (hasReadAll ||
            !hasMoved &&
                // For another quality mpv may throw away all that it has read,
                // and still names the length it had read before.
                (readTo != null || saysLength || !isInParts) &&
                !endsWithBuffer(duration, readTo))) {
      _knowsLength = true;
      _isLive = false;
      return;
    }
    if (isFile && !isInParts) {
      _isLive = false;
      return;
    }
    // A computer that slept has not waited for the next part.
    if (at - (_lookedAt ?? at) > _longestLook) {
      _buffer.forget();
      for (final own in _lists.values) {
        own.end.forget();
      }
    }
    _lookedAt = at;
    if (list != null) {
      _ask(list, at: at, readTo: readTo, bufferEnd: bufferEnd);
      return;
    }
    if (isInParts && duration != null) {
      _isOpenEnded = at - (_since ??= at) >= _longEnough;
      // The manifest of a film says its length.
      if (isDash) {
        if (_isOpenEnded) _isLive ??= true;
        return;
      }
    }
    if ((bufferEnd, _stoodAt) case (final now?, final stoodAt?)
        when now > stoodAt + _smallest) {
      _goOn();
    }
    _follow(_buffer, bufferEnd, at, canStand: isInParts);
  }

  /// What had come to its end goes on after all: its encoder was only away.
  void _goOn() {
    _stoodAt = null;
    _isLive = _hint;
  }

  /// Asks a playlist without its last line.
  void _ask(
    PlaylistFacts list, {
    required int at,
    required double? readTo,
    required double? bufferEnd,
  }) {
    if (list.hasDropped) return drop();
    // It is fetched once for each part at most, so its end is seen late by as
    // much as one is long.
    final part = list.target.clamp(0, _longestPart).toDouble();
    final own = _lists[list.index] ??= _Playlist();
    // One that wasn't seen before may have grown meanwhile. By less than a part it
    // is only another quality.
    final was = own.length ?? (_stoodAt ?? list.length) + part;
    if (list.length > was + _smallest) _goOn();
    own.length = list.length;
    bool isItsEnd(double? end) =>
        end != null && end >= list.length - max(list.target, _tolerance);
    _isOpenEnded = isItsEnd(readTo) && at - (_since ??= at) >= _longEnough;
    // A few parts that count from a high number are a channel's, as a rule. Its
    // encoder may be away just as it is opened.
    final isShort = list.first > 1 && list.length <= 10 * part;
    final still = max(
      isShort ? _stillOfShort : _still,
      (3 * part * _second).round(),
    );
    if (list.fetches != _fetches) {
      _fetches = list.fetches;
      _follow(own.end, list.length, at, still: still);
    }
    // Once it has a length only its playlist takes that back: the pictures and
    // sounds of a film end a little before or behind the sum that it names.
    if (_stoodAt != null) return _buffer.forget();
    // At its end mpv waits for more, and says nothing of what it fetches.
    _follow(_buffer, isItsEnd(bufferEnd) ? bufferEnd : null, at, still: still);
  }

  /// Takes a look at an [end], which is at [seconds] now.
  void _follow(
    _End end,
    double? seconds,
    int at, {
    bool canStand = true,
    int still = _still,
  }) {
    end.take(seconds, at);
    // Of a file that stands still nobody knows whether that is its end.
    if (end.last case (end: final stands, at: final since)
        when canStand && at - since >= still) {
      _stoodAt ??= stands;
      _isLive = false;
    } else if (_isLive == null &&
        !_isKnownFilm &&
        !_hasGained &&
        end.keepsPace(at)) {
      _isLive = true;
    }
  }

  /// Whether an end has gained more on the time than any channel's could. Who makes
  /// a film faster than it plays, and then waits for its viewer, keeps pace from
  /// there on. So nothing takes this back.
  bool get _hasGained =>
      _buffer.hasGained || _lists.values.any((own) => own.end.hasGained);

  /// Whether mpv knows of no more than it has read, as of a channel. A film may
  /// look like that for a moment. Where mpv has read nothing yet, the length is
  /// none of its own making.
  static bool endsWithBuffer(double duration, double? readTo) =>
      readTo != null && duration - readTo < _atEnd;

  /// In seconds.
  static const _atEnd = 0.5;

  /// Longer parts than that are none that a channel has.
  static const _longestPart = 30.0;

  /// In microseconds, as all below. By then a film that is all there has said so.
  static const _longEnough = 300 * Duration.microsecondsPerMillisecond;

  /// A channel's next part is there by then: few are longer than ten seconds.
  static const _still = 15 * _second;
  static const _stillOfShort = 60 * _second;

  /// While the film goes on somebody looks a few times a second.
  static const _longestLook = 3 * _second;
}

/// One playlist as it was when it was fetched last.
final class _Playlist {
  /// In seconds. Null before anybody looked.
  double? length;

  /// How its end moves.
  final end = _End();
}

/// How the end of something moves.
final class _End {
  /// The end as it is, and since when it has been seen there. Null while nobody
  /// knows where it is.
  _Mark? get last => _last;
  _Mark? _last;

  /// Where the end came to, and when. The first one isn't among them: nobody knows
  /// since when it was there.
  final List<_Mark> _steps = [];

  /// The first of them, also once it is too old to be there, and the largest step
  /// since.
  _Mark? _first;
  double _largest = 0;

  /// Whether it has ever run ahead of the time by more than any channel's could.
  bool get hasGained => _hasGained;
  bool _hasGained = false;

  void forget() {
    _last = null;
    _steps.clear();
    _first = null;
    _largest = 0;
  }

  /// It is at [seconds] now, or nobody knows where.
  void take(double? seconds, int at) {
    final last = _last;
    if (seconds == null || last == null || seconds <= last.end - _tolerance) {
      forget();
      if (seconds != null) _last = (end: seconds, at: at);
      return;
    }
    if (seconds <= last.end + _smallest) return;
    _last = (end: seconds, at: at);
    // Where it comes in small pieces, one of each second is enough.
    if (_steps.lastOrNull case final newest? when at - newest.at < _second) {
      return;
    }
    if (_steps.lastOrNull case final newest?) {
      _largest = max(_largest, seconds - newest.end);
    }
    // From the first one on, and not from where it was least ahead: a channel makes
    // up for a gap.
    final first = _first ??= (end: seconds, at: at);
    final gained = seconds - first.end - (at - first.at) / _second;
    if (gained > max(_mostAhead, 2 * _largest)) _hasGained = true;
    _steps
      ..removeWhere((step) => at - step.at > _longestWatch)
      ..add((end: seconds, at: at));
  }

  /// Whether it has come as fast as time has passed, up to [now]: for a minute and
  /// ten of its largest steps, and never further off than one of them. So a film
  /// that is being made at 0.8 or 1.2 times that pace is none, nor one that comes
  /// over a line a little faster than it plays: that has run ahead before.
  bool keepsPace(int now) {
    if (_last?.at != now || _steps.isEmpty) return false;
    // From the newest one back: how far ahead of the time each is, the lowest and
    // the highest of them, and the largest step between them.
    double ahead(_Mark step) => step.end - step.at / _second;
    var after = _steps.last;
    var (lowest, highest, largest) = (ahead(after), ahead(after), 0.0);
    var isInTime = false;
    for (final step in _steps.reversed.skip(1)) {
      largest = max(largest, after.end - step.end);
      lowest = min(lowest, ahead(step));
      highest = max(highest, ahead(step));
      if (highest - ahead(step) > _mostAhead) return false;
      final watched = now - step.at;
      final off = max(highest - ahead(step), ahead(step) - lowest);
      isInTime |=
          watched >= max(_shortestWatch, (10 * largest * _second).round()) &&
          off <= largest + _late;
      after = step;
    }
    return isInTime;
  }

  /// A part is seen a moment after it is there, in seconds.
  static const _late = 0.5;

  /// No channel's end runs so far ahead of the time, in seconds.
  static const _mostAhead = 20.0;

  /// In microseconds. The parts of some channels have ten seconds, and two may
  /// come at once.
  static const _shortestWatch = 60 * _second;
  static const _longestWatch = 240 * _second;
}

typedef _Mark = ({double end, int at});

const _second = Duration.microsecondsPerSecond;

/// In seconds. What mpv says of an end is off by up to the second one.
const _smallest = 0.01;
const _tolerance = 1.5;
