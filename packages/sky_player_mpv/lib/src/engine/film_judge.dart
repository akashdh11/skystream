import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../client/mpv_error.dart';
import '../client/mpv_event.dart';
import 'ask_pace.dart';
import 'film_reading.dart';
import 'mpv_errors.dart';
import 'mpv_options.dart' show OpenAs;

/// How it stands with a film, or what has to be done for it.
@immutable
sealed class FilmVerdict {
  const FilmVerdict();
}

/// It goes on, as far as anybody can tell.
final class FilmGoesOn extends FilmVerdict {
  const FilmGoesOn();
}

/// It stands until it is opened again, which is soon.
final class FilmWaits extends FilmVerdict {
  const FilmWaits();
}

/// It has played to its end.
final class FilmIsOver extends FilmVerdict {
  const FilmIsOver({this.isAtLength = false});

  /// Whether it stands at its length, though its clock may say a little less.
  final bool isAtLength;
}

/// It can't go on.
final class FilmHasFailed extends FilmVerdict {
  const FilmHasFailed(this.failure);

  final Failed failure;
}

/// The app has to hear what is wrong. The film goes on by itself if it can.
final class FilmIsInTrouble extends FilmVerdict {
  const FilmIsInTrouble(this.failure, {this.stands = true});

  final Failed failure;

  /// Whether the picture stands. If not, there is more of the film to play.
  final bool stands;
}

/// The server refuses the rest of its sound. The picture plays on.
final class FilmIsSilent extends FilmVerdict {
  const FilmIsSilent();
}

/// It has to be opened again, to go on [at] this position.
final class FilmOpensAgain extends FilmVerdict {
  const FilmOpensAgain({required this.at, this.openAs = OpenAs.said});

  final Duration at;
  final OpenAs openAs;
}

/// It has a hole here, or stands for a track that was turned off, and goes on if
/// it is sent [to] this second of mpv's time.
final class FilmNeedsPush extends FilmVerdict {
  const FilmNeedsPush(this.to);

  final double to;
}

/// Nothing can be shown where it was sent to. That may be a part that is broken, so
/// it is looked for farther on, at the position [to]. Until it is found there it
/// stands where it was sent to.
final class FilmIsSoughtBehind extends FilmVerdict {
  const FilmIsSoughtBehind(this.to);

  final Duration to;
}

/// mpv must not read so far ahead in it: it asks for parts that don't exist yet.
final class FilmReadsTooFar extends FilmVerdict {
  const FilmReadsTooFar();
}

/// Says what becomes of a film, for one `open` and all files of it.
///
/// mpv itself waits for a server that is lost. What is left is to tell the app
/// ([FilmIsInTrouble]), to open again what mpv can't go on with, to end what
/// takes too long, and to say what an end means: mpv calls it the end, too, when
/// the server refuses the rest of a film.
///
/// It gets every line of mpv's log ([read]), and a [FilmReading] whenever mpv has
/// nothing more to say and a few times a second ([judge]). mpv can drop lines, so
/// a film ends without them, too.
///
/// **Trouble holds until something has come in since.** Each stream of a film
/// tells its own, and what was lost isn't always found again in the log.
final class FilmJudge {
  FilmJudge(PlaybackSource source)
    : _isLocal = source is LocalSource,
      _isTorrent = source is TorrentSource,
      _isHttp = switch (source) {
        RemoteSource(:final uri) || TorrentSource(streamUri: final uri) =>
          uri.isScheme('http') || uri.isScheme('https'),
        LocalSource() => false,
      },
      _isStream =
          source is RemoteSource && source.mediaType != MediaType.progressive,
      _isDash = source is RemoteSource && source.mediaType == MediaType.dash,
      _hasKeys = source is RemoteSource && source.clearKeys.isNotEmpty,
      _mayBeLive = source is RemoteSource && source.isLiveHint != false;

  final bool _isLocal;
  final bool _isTorrent;
  final bool _isHttp;

  /// Whether it is said to be HLS or DASH.
  final bool _isStream;
  final bool _isDash;
  final bool _hasKeys;
  final bool _mayBeLive;

  /// The number of the file it is at, and of the place. A line can tell of a new
  /// file before there is a reading of it, so the place has a file of its own.
  int _file = 0;
  int _place = 0;
  int _placeOfFile = 0;

  /// Whether somebody has sent it to that place since its file was opened.
  bool _wasSought = false;

  // What the lines say.

  /// The server's latest word, if it was a bad one: the first line of it, as long
  /// as nothing has come in since.
  MpvTrouble? _trouble;

  /// Whether nothing answers mpv, for all it has said.
  bool _isLost = false;

  /// Since when, by [_clock].
  int? _lostSince;

  /// For how long nothing has come in though mpv waits for it, how much it held
  /// then, and the longest such time after which something did come.
  int _nothingFor = 0;
  (int, double?)? _heldThen;
  int _longestNothing = 0;
  bool _getsNothing = false;

  /// Whether mpv said that it waits for the server, and not yet that it is over.
  bool _isWaiting = false;

  /// Whether it waits for a server that refuses the whole film, though that comes
  /// in parts.
  bool _refusesAll = false;

  /// Whether what mpv gave up last is a part for which the server has no time, and
  /// that alone: it had others.
  bool _isPartAlone = false;

  /// Whether the server has refused something since the film was sent to this
  /// place.
  bool _isRefusedHere = false;

  /// Whether nothing more is asked for, if the film comes in one file: the server
  /// has refused the rest, or mpv has given up on it.
  bool _isCutShort = false;

  /// What ended the newest answer that broke off since the film was sent to this
  /// place, or else the newest refusal there. What comes in later doesn't mend
  /// it: that can be what curl still had, or another track.
  MpvTrouble? _brokenOff;

  /// Whether mpv has left out the rest of a file behind that. In HLS and DASH the
  /// file can be a single part.
  bool _isRestLeftOut = false;

  /// Since when in the film mpv has told of no picture that is there, in seconds.
  double? _blindSince;

  /// The same for its sound, and whether that has been told.
  double? _deafSince;
  bool _isSilenceTold = false;

  /// What mpv was asked before this is of the sound before.
  int _soundSince = 0;

  /// Whether the film itself says how long it is. Of one that doesn't, mpv takes
  /// what has come for the length.
  bool _saysLength = false;

  /// Whether a live stream has ended for mpv because its list of parts could not
  /// be read any more.
  bool _hasLostList = false;

  /// How many parts in a row were left out, by the playlist they are of.
  final Map<String, int> _leftOut = {};

  /// When the newest of them was, by [_clock], and for how long the film has stood
  /// while more were left out.
  int _leftOutAt = 0;
  int _losesFor = 0;

  /// When the first part was refused while the film opens, by [_clock], and
  /// whether that goes on.
  int? _refusedSince;
  bool _refusesParts = false;

  /// The film was no stream, or none that mpv can read.
  bool _isEmptyStream = false;
  bool _isUnnamed = false;

  /// Whether that was said of the address itself, which mpv took for a list of
  /// films. Said later it is about the first of them.
  bool? _isListUnnamed;
  OpenAs _openAs = OpenAs.said;
  bool _hasNewEncoder = false;
  bool _runsAhead = false;
  bool _readsLess = false;
  int _undecoded = 0;
  String? _noDecoder;

  /// How many pictures and how many pieces of sound in a row could not be decoded:
  /// since the film was sent to this place, or since it has shown something there.
  int _unshown = 0;
  int _unheard = 0;

  /// Whether the server had to be asked for this place, and whether its line broke
  /// not long ago. Only then can what comes be something else than the film: a film
  /// that plays on in one answer may be broken, but it is the film.
  bool _isAskedAnew = true;
  bool _hasLineBroken = false;

  /// How far the film was there when its line broke, in mpv's time.
  double? _brokeAt;

  // What comes in.

  /// The number of the newest line about trouble.
  int _since = 0;

  /// What mpv held when somebody last looked, in this place and since the newest
  /// trouble. Null: the next look says it.
  ({double? end, int bytes})? _held = _nothing;

  /// The number of that look.
  int _asked = -1;

  /// How far the film was there in this file, for all anybody knows.
  double? _reach;

  /// Whether a track was turned off and nothing has come in since.
  bool _mayBeFree = false;

  // How long. All in microseconds.

  int? _judgedAt;

  /// The time from the last call to this one.
  int _passed = 0;

  /// Moves a second at most from one call to the next: a computer that slept has
  /// not waited for a minute.
  int _clock = 0;

  /// When mpv began with the first file, and whether an early loss has had its
  /// second try.
  int? _begunAt;
  bool _hasTriedEarly = false;

  /// How long the film has stood without anything coming in, and how much of that
  /// counts already as [_outFor].
  int _quietFor = 0;
  int _counted = 0;

  /// How fast mpv read the film when somebody last looked, and when it had last
  /// counted anew on its way to a place.
  int _rate = 0;
  int? _readAt;

  /// How many connections fell silent while the film stood, since it last played
  /// for good. Each may have brought a little, and that mends nothing.
  int _silences = 0;
  bool _stood = false;

  /// How long this outage has lasted, over all its pieces.
  int _outFor = 0;

  /// How long the film has played since it last stood, and in all.
  int _playedFor = 0;
  int _playedInAll = 0;

  /// How much further on the film has got since this outage began, and up to
  /// where. What it shows a second time doesn't count.
  Duration _gotOnBy = Duration.zero;
  Duration? _furthest;

  /// How far it has come by playing since it was sent to this place, and the time
  /// it showed last. Its own clock leaps at each advertisement.
  Duration? _playedTo;
  double? _playedAt;

  /// How long it has played at this place with nothing missing.
  int _playedHere = 0;

  /// The position at which it showed something last, at this place.
  Duration? _seenAt;

  /// Whether it has shown a picture at this place in a pause.
  bool _hasLanded = false;

  /// How often it was looked for farther on since it last played well, where from,
  /// and when the film was sent there.
  int _looks = 0;
  Duration? _soughtFrom;
  int _placeSince = 0;

  /// What mpv had said when it was sent farther on, until it leaves: what it can't
  /// decode meanwhile is still of the place before.
  int? _leavesAt;

  /// Whether it goes on somewhere before that, since its line broke.
  bool _hasFallenBack = false;

  /// Where the film was seen last, or was sent to, if nothing of it can be shown
  /// from there on. mpv's clock says nothing then: it leaps, back to where the
  /// film began or on to its end.
  Duration? get lostAt => _lostAt;
  Duration? _lostAt;

  // The outage.

  /// Whether the server is there, as far as mpv has said.
  bool get isWell => _trouble == null && !_isLost && !isOffline;

  /// Whether one is on, and nobody but the server can end it. Only then it counts
  /// whether the computer [isOffline].
  bool get isOut => _isOut;
  bool _isOut = false;

  /// Whether the film should go on from another server, if one has it, too: this
  /// one is gone, or refuses one part after the other, and what is loaded will
  /// soon have played.
  bool get needsOtherServer => _needsOtherServer;
  bool _needsOtherServer = false;

  /// Whether this computer has no network. No outage gets longer meanwhile.
  bool isOffline = false;

  /// What the app was told of it.
  Failed? _told;

  /// Why it is on, if no line of mpv's says so.
  String _reason = _silence;

  /// How many times the film was opened again, and how long until the next time.
  /// Null when none is due.
  int _tries = 0;
  int? _untilTry;

  /// Whether the file was opened by such a try, and how long it has shown nothing.
  bool _isTry = false;
  int _tryFor = 0;

  /// The file that such a try has opened, as long as nobody has said what it
  /// brought, and how many of them in a row have brought something else than the
  /// film.
  int? _triedIn;
  int _pages = 0;

  /// Whether a live stream that isn't there, or not for us, has been opened again.
  bool _hasAskedAgain = false;

  // What a live stream is like.

  /// The first file of which mpv knew no more than it had read.
  int? _openEnded;

  /// The newest file that was found to go on.
  int? _goesOn;

  /// Whether it had an end from the start, so that it is no live stream at all.
  bool _hasLength = false;

  // The holes.

  final List<_Hole> _holes = [];

  /// Where mpv says that the picture leaps to.
  double? _leapsTo;

  /// Where the film was opened again for a hole. A part that is missing there a
  /// second time is given up.
  Duration? _fetchedAt;

  /// Where it was when it was looked at last while it played, and how long it has
  /// been there.
  ({double time, Duration position})? _last;
  int _stillFor = 0;

  // The lines.

  /// Takes in a line of mpv's log: its [number] among all that mpv told, and that
  /// of the [file] it is about.
  void read(MpvLogMessage line, {required int number, required int file}) {
    if (file != _file) _beginFile(file);
    final sign = signOf(line);
    if (_ofTheLine.contains(sign)) {
      _hasLineBroken = true;
      _brokeAt = null;
    }
    switch (sign) {
      case MpvSign.refused ||
          MpvSign.lost ||
          MpvSign.lostButTriesAgain ||
          MpvSign.lostAndWaits ||
          MpvSign.refusesAll ||
          MpvSign.lostAndLeftOut:
        _refusesAll = sign == MpvSign.refusesAll;
        // This one is about the part that was given up just before it.
        if (sign != MpvSign.lostAndLeftOut) _isPartAlone = false;
        // That is no word about the parts, and the film may come to stand for it:
        // those that were left out before it don't make an end of it then.
        if (_refusesAll) _leftOut.clear();
        _isWaiting = _refusesAll || sign == MpvSign.lostAndWaits;
        _note(MpvTrouble(line.text), isLost: sign != MpvSign.lost);
        if (sign == MpvSign.lostAndLeftOut) _leaveOut();
        if (sign == MpvSign.lostAndLeftOut || sign == MpvSign.lost) {
          _isCutShort = true;
          _brokenOff = _trouble;
        }
      case MpvSign.partFailed:
        _countRefusal();
      case MpvSign.partLeftOut:
        _countRefusal();
        final playlist = _ofPlaylist.firstMatch(line.text)?[1] ?? '';
        _leftOut.update(playlist, (count) => count + 1, ifAbsent: () => 1);
        _leftOutAt = _clock;
        _leaveOut();
      case MpvSign.newEncoder:
        _hasNewEncoder = true;
      case MpvSign.isBack:
        _isLost = _isWaiting = _isCutShort = false;
        if (_trouble?.isRefusal ?? false) _trouble = null;
        return;
      case MpvSign.givenUp || MpvSign.partGivenUp:
        _isWaiting = false;
        _isCutShort = true;
        _brokenOff = _trouble ?? MpvTrouble(line.text);
        _isPartAlone = sign == MpvSign.partGivenUp;
        if (!_isPartAlone) return;
        _isLost = false;
        // Of one that had come in part nothing else tells.
        _leaveOut();
      case MpvSign.restLeftOut:
        _hasLostList = true;
        _isRestLeftOut = _brokenOff != null;
      case MpvSign.emptyStream:
        _isEmptyStream = true;
        return;
      case MpvSign.unnamedPlaylist:
        _isUnnamed = true;
        return;
      case MpvSign.undecoded:
        _undecoded++;
        if (_leavesAt != null) return;
        line.prefix == 'vd' ? _unshown++ : _unheard++;
        return;
      case MpvSign.noDecoder:
        _noDecoder ??= line.text;
        return;
      case MpvSign.leap:
        _leapsTo = leapIn(line.text)!.to.inMicroseconds / _second;
        return;
      case MpvSign.goesOnAnew:
        if (_stood) _silences++;
        return;
      case MpvSign.triesAgain ||
          MpvSign.sendsParts ||
          MpvSign.sendsNoParts ||
          MpvSign.notOpened ||
          null:
        return;
    }
    _since = number;
    _held = null;
  }

  void _note(MpvTrouble trouble, {required bool isLost}) {
    final isRefusal = trouble.isRefusal;
    if (_trouble?.isRefusal != isRefusal) _trouble = trouble;
    if (isRefusal && !_isWaiting) {
      _isLost = false;
      _isRefusedHere = _isCutShort = true;
      if (_brokenOff?.isRefusal ?? true) _brokenOff = trouble;
      if (trouble.status == 404) _runsAhead = true;
    } else if (isLost) {
      _isLost = true;
    }
  }

  void _countRefusal() {
    if (!(_trouble?.isRefusal ?? false)) return;
    final since = _refusedSince ??= _clock;
    if (_clock - since >= _longestRefusal) _refusesParts = true;
  }

  /// A part of the film is missing behind what there is of it.
  void _leaveOut() {
    final trouble = _trouble;
    final wasAway = trouble != null && !trouble.isRefusal && !_isPartAlone;
    if (_holes.lastOrNull case final last? when last.to == null) {
      last.wasAway |= wasAway;
    } else if (_holes.length < _mostHoles) {
      _holes.add(_Hole(_reach, wasAway: wasAway));
    }
  }

  /// A track was turned off. The lost server that the film stands for, or soon
  /// will, may be that track's alone. mpv waits for it all the same, until a seek
  /// leads out of what it holds. What was asked of mpv before [number] is from
  /// before that.
  void trackOff({required int number}) {
    _mayBeFree = true;
    _since = number;
    _held = null;
  }

  /// The film goes on from another server, and mpv no longer waits for the one that
  /// was lost. It says nothing of that. [number] is as for [trackOff].
  void serverLeft({required int number}) {
    _trouble = null;
    _isLost = _isWaiting = _isCutShort = false;
    _lostSince = null;
    _leftOut.clear();
    _since = number;
    _held = null;
    _forgetWait();
  }

  /// What nothing came after was no wait that a slow server is known by.
  void _forgetWait() {
    _nothingFor = 0;
    _heldThen = null;
  }

  // The verdict.

  /// What becomes of the film at [now], a moment in microseconds. Each order is
  /// given once.
  FilmVerdict judge(FilmReading film, int now) {
    _passed = (now - (_judgedAt ?? now)).clamp(0, _second);
    _judgedAt = now;
    _clock += _passed;
    if (film.file != _file) _beginFile(film.file);
    if (film.place != _place) _beginPlace(film);
    if (_leavesAt != film.wentAt || _isLookOver) _leavesAt = null;
    _blindSince = film.lacksPicture ? _blindSince ?? film.time : null;
    _deafSince = film.lacksSound ? _deafSince ?? film.time : null;
    if (film case FilmReading(:final mpvLength?, bufferEnd: final end?)) {
      if (mpvLength - end >= _farBeyond) _saysLength = true;
    }
    if (_hasGrown(film) && _countsAsNew(film)) _relieve();
    _isRefused =
        _isWaiting &&
        (_refusesAll || !film.isInParts) &&
        (_trouble?.isRefusal ?? false);
    // mpv doesn't wait for a server if it wants nothing.
    if (film.isIdle && film.asked! >= _since) _mayBeFree = false;
    _count(film);
    _stood = _stands(film);
    if (!film.stands || _leftOut.isEmpty) {
      _losesFor = 0;
    } else if (_clock - _leftOutAt < _oneLoss) {
      _losesFor += _passed;
    }
    _lostAt = _isLostHere(film) || _neverCame(film)
        ? _soughtFrom ?? _lastSeen(film)
        : _soughtFrom;
    final FilmReading(:time, bufferEnd: end) = film;
    final left = time == null || end == null ? null : end - time;
    // No server can be blamed while the computer has no network.
    _lostSince = !_isLost
        ? null
        : isOffline
        ? _clock
        : _lostSince ?? _clock;
    final isWaited = !film.isIdle && !film.isPaused;
    final held = (film.bytes, end);
    _getsNothing = isWaited && held == _heldThen;
    if (_getsNothing) {
      _nothingFor = isOffline ? 0 : _nothingFor + _passed;
    } else {
      if (isWaited) _longestNothing = math.max(_longestNothing, _nothingFor);
      _nothingFor = 0;
    }
    _heldThen = held;
    _needsOtherServer =
        film.isInParts &&
        film.isUp &&
        !film.isPaused &&
        !film.isIdle &&
        !isOffline &&
        (left == null || left < _littleLeft) &&
        (_clock - (_lostSince ?? _clock) >= _goneFor ||
            _nothingFor >= _patienceWith(film) ||
            _leftOut.values.any((count) => count > 1));
    _askOrder = _pace.look(
      cause: _isRefused
          ? WaitCause.refused
          : _isWaiting && !(_trouble?.isRefusal ?? false)
          ? WaitCause.lost
          : null,
      isPaused: film.isPaused,
      stands: film.stands,
      left: left,
      now: now,
    );
    final verdict = film.isOpening ? _whileItOpens(film) : _whileItIsOn(film);
    // mpv says that it is at its end then, or will, though nothing of it was seen
    // here.
    if (verdict is FilmHasFailed &&
        _seenAt == null &&
        (film.isOpening || _saysItsEnd(film))) {
      _lostAt ??= film.sentTo;
    }
    return verdict;
  }

  void _beginFile(int file) {
    _file = file;
    _forgetWait();
    _trouble = null;
    _isLost = _isWaiting = _isRefusedHere = _isCutShort = false;
    _hasNewEncoder = _hasLostList = _mayBeFree = false;
    _isEmptyStream = _isUnnamed = false;
    _isListUnnamed = null;
    _leftOut.clear();
    _refusedSince = null;
    _refusesParts = false;
    _noDecoder = null;
    _holes.clear();
    _brokenOff = null;
    _hasLineBroken = false;
    _isRestLeftOut = false;
    _leapsTo = _reach = _blindSince = _deafSince = null;
    _held = _nothing;
    _untilTry = null;
    _tryFor = 0;
  }

  void _beginPlace(FilmReading film) {
    // A new file is a new place, too.
    final isSeek = film.file == _placeOfFile;
    _wasSought = isSeek;
    _place = film.place;
    _placeOfFile = film.file;
    _last = null;
    _forgetWait();
    _stillFor = 0;
    _readAt = null;
    _playedTo = null;
    _playedAt = null;
    _seenAt = null;
    _hasLanded = _hasFallenBack = false;
    _unshown = _unheard = _playedHere = _looks = 0;
    _soughtFrom = null;
    _leavesAt = null;
    _placeSince = _clock;
    _isAskedAnew = !film.wasHeld;
    // While it opens all tries count together.
    if (!film.isOpening) _quietFor = _counted = 0;
    if (!isSeek) {
      _playedFor = 0;
      return;
    }
    _furthest = null;
    _isRefusedHere = false;
    _leftOut.clear();
    _leapsTo = _blindSince = _deafSince = null;
    // The viewer may come by them again.
    for (final hole in _holes) {
      hole.isPassed = false;
    }
    // What mpv has at a new place it had to get first.
    _held = film.wasHeld ? null : (end: film.time, bytes: _unknown);
    _isFirstHere = !film.wasHeld;
    if (!film.wasHeld) {
      _reach = null;
      _brokenOff = null;
      _hasLineBroken = false;
      _isRestLeftOut = false;
      _isCutShort = _hasLostList = _mayBeFree = false;
      // [_isWaiting] stays: in a file that isn't a part mpv waits on for what it
      // has asked for, begins the jump once that has come, and says nothing before
      // that. In DASH each track can be such a file. What comes in ends it.
    }
    if (film.end == null) _untilTry = null;
  }

  /// Whether something has come in since the last look, and since the newest
  /// trouble.
  bool _hasGrown(FilmReading film) {
    final FilmReading(:asked, bufferEnd: end, :bytes) = film;
    if (asked == null || asked == _asked || asked < _since) return false;
    _asked = asked;
    _reach = end ?? _reach;
    if (_holes.lastOrNull case final last?) last.to ??= end;
    final before = _held;
    _held = (end: end ?? before?.end, bytes: bytes);
    return switch (before) {
      null => false,
      // Only the time the last picture stays, which mpv counts at the end.
      (end: _, bytes: final last) when film.hasReadAll && bytes == last =>
        false,
      (end: final last?, bytes: _) when end != null => end > last,
      _ => bytes > before.bytes,
    };
  }

  /// Whether what has come in says that the server is well. While the film plays
  /// on it may be what curl had fetched before, up to four megabytes.
  bool _countsAsNew(FilmReading film) {
    if (film.isOpening || _isFirstHere) return true;
    return _isCutShort && !film.isInParts
        ? film.stands && _isAway(film)
        : film.stands || !_isWaiting;
  }

  /// Whether the server refuses the film, and mpv asks it again and again. If it
  /// is one part that is refused, mpv soon goes on with the next one instead.
  bool _isRefused = false;
  final AskPace _pace = AskPace();

  /// What mpv is to do now with the server that it waits for. Each order is given
  /// once.
  AskOrder? get askOrder => _askOrder;
  AskOrder? _askOrder;

  /// Whether nothing has come in yet at a place that mpv had to ask for. The
  /// first of it is new for sure.
  bool _isFirstHere = false;

  /// Something has come in: whatever was wrong is over.
  void _relieve() {
    _isFirstHere = false;
    _trouble = null;
    _isLost = _isWaiting = _isRefusedHere = _isCutShort = false;
    _hasNewEncoder = _hasLostList = _mayBeFree = false;
    _leftOut.clear();
    _refusedSince = null;
    _refusesParts = false;
    _quietFor = _counted = _tryFor = 0;
  }

  /// Whether mpv reads its way to a place. In a film that doesn't say where in it
  /// something is, it holds nothing until it is there, and that can take minutes.
  /// It counts anew every second: a rate that stays the same to the byte is an old
  /// one, for its reader is stuck. To the film's beginning there is no such way.
  bool _isRead(FilmReading film) {
    final before = _rate;
    _rate = film.rate;
    if (!film.isOnItsWay || film.position <= Duration.zero) {
      _readAt = null;
    } else if (film.rate > 0 && film.rate != before) {
      _readAt = _clock;
    }
    final last = _readAt;
    return last != null && _clock - last < _betweenCounts;
  }

  void _count(FilmReading film) {
    final passed = _passed;
    final isRead = _isRead(film);
    if (film.hasBegun) _begunAt ??= _clock;
    if (_untilTry case final left?) {
      if (film.isOpening || !film.isPaused) _untilTry = left - passed;
    }
    if (film.isUp) _isTry = false;
    if (film.isOpening) {
      if (film.hasBegun && !isRead) _quietFor += passed;
      if (film.isUp) _quietFor = 0;
      return;
    }
    if (film.time case final time? when film.isPlaying) {
      final step = time - (_playedAt ?? time);
      final played = step > 0 && step < _longestStep
          ? (step * _second).round()
          : 0;
      if (_missesNothing) _playedHere += passed;
      if (_playedHere >= _foundAgain) _soughtFrom = null;
      if (_playedHere >= _soonHere && _looks > 0) {
        _looks = 0;
        _placeSince = _clock;
      }
      // One picture can stand for longer than a step of the clock takes.
      final stillShows =
          step == 0 && _playedHere >= _soonHere && _goesOnWell(film);
      if (played > 0 || stillShows) _onShown(film);
      _playedTo =
          (_playedTo ?? _landedAt(film)) + Duration(microseconds: played);
      _playedAt = time;
    } else if (_showsStill(film) && (!_hasLanded || _goesOnWell(film))) {
      // The viewer may go on from there picture by picture.
      _hasLanded = true;
      _soughtFrom = null;
      _onShown(film);
    }
    // mpv may play the sound of a film whose picture has broken off.
    if (film.isPlaying && _untilTry == null) {
      _quietFor = _counted = 0;
      _playedInAll += passed;
      if (_seen(film) < film.position) {
        // To the viewer that is an outage, whatever they hear.
        if (_told != null) _outFor += passed;
        return;
      }
      _playedFor += passed;
      // A channel that is opened again leaps to its edge, and that is no way it
      // has made.
      if (!film.isLive) _countNew(film.position);
      if (!_isRefused && (_playedFor >= _longEnough || _hasGotOn)) _forgive();
    } else if (_stands(film)) {
      _playedFor = 0;
      if (isRead) {
        _quietFor = _counted = 0;
      } else {
        _quietFor += passed;
        if (!film.isUp && film.hasBegun) _tryFor += passed;
      }
    }
  }

  /// The film shows something, and it is the film if it goes on from there.
  void _onShown(FilmReading film) {
    _hasFallenBack |= _isBehindItself(film);
    if (_hasFallenBack) return;
    _seenAt = film.position;
    _triedIn = null;
    _pages = _unshown = _unheard = 0;
    if (!_hasLineBroken) return;
    if (film.time case final time?) {
      final broke = _brokeAt ??= math.max(film.bufferEnd ?? time, time);
      if (time - broke > _soundAgain) _hasLineBroken = false;
    }
  }

  bool get _missesNothing => _unshown == 0 && _unheard == 0;

  /// Whether nothing speaks against what the film shows, though its clock doesn't
  /// move on by itself.
  bool _goesOnWell(FilmReading film) =>
      _missesNothing && !_isBehindItself(film);

  /// Whether the film has leapt back since its line broke, and nobody sent it
  /// there. Matroska and TS play whatever the server sends for the rest, also the
  /// film's beginning, and no line of mpv's tells that.
  bool _isBehindItself(FilmReading film) {
    final last = _seenAt;
    return last != null &&
        _hasLineBroken &&
        film.isUp &&
        !film.isOnItsWay &&
        last - film.position > _credits &&
        _mayBeElsewhere(film);
  }

  /// Whether the seek of a film that is paused has landed.
  static bool _showsStill(FilmReading film) =>
      film.isPaused && film.isUp && !film.isOnItsWay && !_isAtItsEnd(film);

  /// At the end of what mpv has of it the film stands, too, if it is to go on.
  bool _stands(FilmReading film) =>
      film.stands || _untilTry != null && !film.isPaused;

  /// Whether a film that stands needs the server. A seek inside the buffer lands
  /// without it.
  bool _isAway(FilmReading film) => !film.wasHeld || _quietFor >= _second;

  /// A server that breaks off again and again and sends some of the film each
  /// time never lets it play for long, and yet the film gets on. Nobody watches one
  /// that stands for more than twice as long as it plays.
  bool get _hasGotOn =>
      _gotOnBy >= _farEnough && _gotOnBy.inMicroseconds * 2 >= _outFor;

  void _countNew(Duration position) {
    final step = position - (_furthest ?? position);
    if (step < Duration.zero) return;
    _furthest = position;
    if (step.inMicroseconds < _longestStep * _second) _gotOnBy += step;
  }

  /// It plays again for good. The next outage is another one.
  void _forgive() {
    _gotOnBy = Duration.zero;
    _told = null;
    _reason = _silence;
    _outFor = _tries = _silences = 0;
    _hasAskedAgain = false;
  }

  // While it opens.

  FilmVerdict _whileItOpens(FilmReading film) {
    // mpv has taken the parts of the film for films.
    if (film.isFromList && _openAs == OpenAs.said) {
      if (_isListUnnamed ??= _isUnnamed) return _openAsOther(film);
    }
    if (film.startsOver) return const FilmHasFailed(_onlyWhole);
    // Nobody waits for a source that has never played.
    if (_isRefused && _playedInAll == 0) {
      return FilmHasFailed(_trouble!.toFailure());
    }
    if (_untilTry case final left?) {
      if (left <= 0) return _openAgain(film);
    } else {
      if (_lookBehind(film) case final verdict?) return verdict;
      if (_failureInside(film) ?? _failureHere(film) case final failure?) {
        return FilmHasFailed(failure);
      }
      if (film.end != null || film.isAtEnd) return _atStart(film);
      if (_refusesParts) return FilmHasFailed(_trouble!.toFailure());
    }
    // Until the file is loaded mpv says nothing of what comes in.
    final longest = _isTorrent ? _patience : _longestStart;
    return _quietFor >= longest
        ? FilmHasFailed(_failure())
        : const FilmGoesOn();
  }

  /// It has ended before the app heard of a picture.
  FilmVerdict _atStart(FilmReading film) {
    if (_isThrough(film)) return const FilmIsOver();
    // The look that says where it stands is on its way.
    final isSoon = film.end == null && film.hasDecoded && !film.isUp;
    if (isSoon && _mayBeElsewhere(film)) return const FilmGoesOn();
    final trouble = _trouble;
    final Failed? failure;
    if (_errorOf(film.end) case final error?) {
      failure = error == MpvError.success
          ? _nothingInIt
          : failureOfEnd(
              error,
              trouble: trouble,
              noDecoder: _noDecoder,
              isLocal: _isLocal,
              hasKeys: _hasKeys,
              openedAsStream: switch (_openAs) {
                OpenAs.said => _isStream,
                OpenAs.hls => true,
                OpenAs.list => false,
              },
              isEmptyStream: _isEmptyStream,
            );
    } else if (trouble != null) {
      failure = trouble.toFailure();
    } else if (!film.hasDecoded) {
      failure = _nothingInIt;
    } else if (_hasHungUp(film)) {
      failure = _failure(_hungUp);
    } else {
      return const FilmIsOver();
    }
    if (failure == null) return _openAsOther(film);
    final isLost =
        failure.kind == FailureKind.network &&
        !(trouble?.isRefusal ?? false) &&
        !_isLocal;
    if (isLost && _isTorrent) {
      _planTry();
      return const FilmGoesOn();
    }
    if (isLost && !_hasTriedEarly && _clock - _begunAt! < _earlyEnough) {
      _hasTriedEarly = true;
      _untilTry = _second;
      return const FilmGoesOn();
    }
    return FilmHasFailed(failure);
  }

  /// It isn't what mpv took it for.
  FilmVerdict _openAsOther(FilmReading film) {
    final isHls = _isUnnamed && _openAs == OpenAs.said;
    _openAs = isHls ? OpenAs.hls : OpenAs.list;
    return FilmOpensAgain(at: film.position, openAs: _openAs);
  }

  /// What is wrong with the film itself, though mpv plays on. It shows within the
  /// first seconds.
  Failed? _failureInside(FilmReading film) {
    if (_playedInAll >= _firstSeconds) return null;
    if (film.isPicture) return _nothingInIt;
    if (_undecoded > _mostUndecoded && (_hasKeys || _isDash || film.isDash)) {
      return const Failed(
        kind: FailureKind.drm,
        message: 'The keys of the film are missing or wrong.',
      );
    }
    final noDecoder = _noDecoder;
    return noDecoder == null || !film.missesTrack
        ? null
        : Failed(kind: FailureKind.decoder, message: failureText(noDecoder));
  }

  /// What the server has sent for this place is no part of the film: some know no
  /// ranges, answer as if they did, and send the file's beginning. mpv can't
  /// decode that, or finds nothing in it. It reads on to the end, however long
  /// that takes, and calls it the end of the film.
  ///
  /// A film can be broken, too. mpv finds its way behind that, and a tenth of it
  /// may be missing at the end.
  Failed? _failureHere(FilmReading film) {
    final lostAt = _lostAt;
    if (lostAt == null || _neverCame(film)) return null;
    if (_hasFallenBack) return _notTheFilm;
    if (!_isAtItsEnd(film)) {
      if (!_missesTooMuch(film)) return null;
    } else if (film.length case final length? when !_isBackAtStart(film)) {
      final tenth = length ~/ _mostMissing;
      final mayMiss = _seenAt != null && tenth > _credits ? tenth : _credits;
      if (length - lostAt <= mayMiss) return null;
    }
    if (film.isOpening) return _onlyWhole;
    // Some of what came may have been decoded by chance, and then it is up.
    final begins = _wasSought ? null : film.sentTo;
    return begins != null && lostAt - begins < _chance
        ? _onlyWhole
        : _notTheFilm;
  }

  /// Whether so much of what has come here can't be decoded that it is either
  /// something else than the film or a long part that is broken.
  bool _missesTooMuch(FilmReading film) {
    final isNew = _isAskedAnew && _playedHere < _soonHere;
    return (isNew || _hasLineBroken) && _missing(film) > _mostInARow;
  }

  /// Looks behind a part that is broken, before the film is given up: farther on a
  /// server that sends something else does that, too, but a film with a broken part
  /// is there. On a slow line that would take too long.
  FilmVerdict? _lookBehind(FilmReading film) {
    final (from, length) = (_lostAt, film.length);
    if (from == null || _looks >= _farther.length) return null;
    if (_hasFallenBack || _isAtItsEnd(film) || !_missesTooMuch(film)) {
      return null;
    }
    if (_isLookOver) return null;
    final to = from + _farther[_looks];
    // While it opens nobody may know yet how long it is. Beyond its end nothing is.
    if (length == null ? !film.isOpening : length - to <= _credits) return null;
    _looks++;
    _soughtFrom = from;
    _leavesAt = film.wentAt;
    _unshown = _unheard = _playedHere = 0;
    return FilmIsSoughtBehind(to);
  }

  bool get _isLookOver => _clock - _placeSince > _longestLook;

  /// How many pictures and pieces of sound have come here for nothing. Some sound
  /// has more than a thousand pieces in a second, most has two for a picture.
  int _missing(FilmReading film) =>
      film.hasPicture ? _unshown + math.min(_unheard, 2 * _unshown) : _unheard;

  /// Whether nothing of a film in one file can be shown from where it was seen
  /// last. It may be a part that is broken, and mpv finds its way behind that.
  bool _isLostHere(FilmReading film) {
    if (!_mayBeElsewhere(film)) return false;
    if (_hasFallenBack || _isBehindItself(film)) return true;
    // A film can have sound that nobody can decode, and still be seen.
    final missed = film.hasPicture ? _unshown : _unheard;
    if (missed > _mostUndecoded) return true;
    // In Matroska mpv leaves out what it can't read, and says nothing of it: the
    // film has come to its end from the place it was sent to, and showed nothing.
    if (_seenAt != null || !_isAtItsEnd(film)) return false;
    if (_trouble != null || _brokenOff != null) return false;
    return !_hasDecoded(film) ||
        _isBackAtStart(film) ||
        film.length != null && film.position - _lastSeen(film) > _credits;
  }

  /// Whether nothing has come from the place the film was sent to. Most often mpv
  /// said why: the server refused it, or was away for too long. mpv looks for the
  /// film's last picture then, finds none, and says that it is there.
  bool _neverCame(FilmReading film) =>
      _seenAt == null &&
      film.sentTo != null &&
      film.length != null &&
      !film.wasHeld &&
      _isAtItsEnd(film) &&
      (_brokenOff == null ? _isAllPages(film) : _saysItsEnd(film));

  /// Whether something else has come in place of all the parts from there on, if
  /// nothing was seen of them. mpv says no word of that. As at any end a tenth of
  /// the film may be missing.
  bool _isAllPages(FilmReading film) {
    final FilmReading(:sentTo, :length) = film;
    if (_isLocal || !film.isInParts || film.isLive) return false;
    if (sentTo == null || length == null) return false;
    final rest = length - sentTo;
    // Nothing takes back that the server was lost but what comes in.
    final isRefused = _trouble?.isRefusal ?? false;
    return !_isLost &&
        !isRefused &&
        _leftOut.isEmpty &&
        rest > _credits &&
        rest * _mostMissing > length;
  }

  /// Whether a film that was sent far beyond its start has ended there. One in TS
  /// says nowhere how long it is, and mpv takes that from the last thing the
  /// server sends: from its beginning, if it makes that up.
  bool _isBackAtStart(FilmReading film) =>
      _seenAt == null &&
      film.isUp &&
      film.position < _credits &&
      _lastSeen(film) > _credits * 2;

  /// Whether the server had to find a place in the film. Its start every server
  /// has, and a channel has no other.
  bool _mayBeElsewhere(FilmReading film) =>
      _isHttp &&
      !film.isInParts &&
      !film.isLive &&
      (film.length != null || film.isOpening) &&
      _lastSeen(film) > Duration.zero;

  Duration _lastSeen(FilmReading film) =>
      _seenAt ?? film.sentTo ?? film.position;

  /// Whether mpv's clock stands where the film ends.
  static bool _saysItsEnd(FilmReading film) => switch (film.length) {
    final length? => length - film.position <= _credits,
    null => false,
  };

  static bool _isAtItsEnd(FilmReading film) =>
      film.isAtEnd || film.end?.reason == MpvEndFileReason.eof;

  // Once it is on.

  FilmVerdict _whileItIsOn(FilmReading film) {
    if (film.startsOver) return const FilmHasFailed(_onlyWhole);
    if (_lookBehind(film) case final verdict?) return verdict;
    if (_failureInside(film) ?? _failureHere(film) case final failure?) {
      return FilmHasFailed(failure);
    }
    _learnLength(film);
    if (_untilTry == null) {
      if (_hasEndedMeanwhile(film)) return const FilmIsOver();
      if (_isAtEnd(film)) {
        if (_atEnd(film) case final verdict?) return verdict;
      } else if (film.stands) {
        _tryIfNeeded(film);
      }
    }
    return _inOutage(film) ??
        _atHole(film) ??
        _withoutSound(film) ??
        _aheadOfTime(film);
  }

  /// The film has come to where its sound breaks off, and the picture plays on.
  /// The sound may be the shorter one: only a refusal tells that there should be
  /// more. In DASH a server refuses parts, too, that never were, so there it takes
  /// more of the film than sounds are shorter by.
  FilmVerdict? _withoutSound(FilmReading film) {
    if (_isSilenceTold || !film.isInParts || !film.isPlaying) return null;
    if ((film.asked ?? 0) < _soundSince) return null;
    if (!(_brokenOff?.isRefusal ?? false) || _isThrough(film)) return null;
    if (!_hasRunOut(film, film.soundEnd ?? _deafSince)) return null;
    final FilmReading(:length, :position) = film;
    if ((_isDash || film.isDash) && length != null) {
      if ((length - position) * _mostMissing <= length) return null;
    }
    _isSilenceTold = true;
    return const FilmIsSilent();
  }

  /// Another sound plays from now on. What was refused of the one before says
  /// nothing of it.
  ///
  /// [number] is as for [trackOff].
  void soundChanged({required int number}) {
    _isSilenceTold = false;
    _soundSince = number;
    _deafSince = null;
    _brokenOff = null;
  }

  /// Whether there is nothing more of it: mpv says so, or the server refuses all
  /// that is left. mpv would still ask for each part of that.
  bool _isAtEnd(FilmReading film) {
    if (film.end case final end?) {
      // By somebody else, or together with mpv.
      return end.reason != MpvEndFileReason.stop &&
          end.reason != MpvEndFileReason.quit;
    }
    if (film.isAtEnd || _isAtBreak(film)) return true;
    final isRefused = _isRefusedHere && (_trouble?.isRefusal ?? false);
    if (!film.stands || !isRefused) return false;
    // mpv may have it all, and only look for the place the viewer wants.
    final FilmReading(bufferEnd: end, :time) = film;
    final hasMore = end != null && time != null && end - time > 1;
    return film.hasReadAll && !hasMore ||
        _losesFor >= _allLost &&
            _leftOut.entries.any(
              (of) => of.value >= (of.key.isEmpty ? _mostOfAny : _mostLeftOut),
            );
  }

  /// Whether it has come to where one of its tracks breaks off. mpv plays the
  /// others on, and the picture stands.
  ///
  /// The sound may well be the shorter one, and a server says no to the parts
  /// that never were. So of the sound it takes a file that was cut off.
  bool _isAtBreak(FilmReading film) {
    if (_brokenOff == null || !film.isInParts || _isThrough(film)) return false;
    return !_mayBeJump(film) && _hasRunOut(film, _pictureEnd(film)) ||
        _isRestLeftOut && _hasRunOut(film, film.bufferEnd);
  }

  double? _pictureEnd(FilmReading film) => film.pictureEnd ?? _blindSince;

  /// Whether mpv may tell of no picture only because the film's clock jumps, as
  /// it does around an advertisement.
  bool _mayBeJump(FilmReading film) {
    final FilmReading(:time) = film;
    final since = _blindSince;
    if (since == null || time == null || !film.isPlaying) return false;
    return time - since < _longestJump;
  }

  /// Whether the film has come to the [end] of a track of which nothing more
  /// comes. mpv has read on in the others then. At a hole it does that, too, but
  /// no farther than the hole is long, and it wants more.
  bool _hasRunOut(FilmReading film, double? end) {
    final FilmReading(:time, :readTo) = film;
    if (end == null || time == null || readTo == null) return false;
    final isThere =
        film.isPlaying && time >= end ||
        film.stands && _isAway(film) && end - time < 1;
    return isThere && readTo - end >= (film.isIdle ? _shorter : _longestHole);
  }

  /// What the end means. The first that fits counts. Null: the film has to be
  /// opened again.
  FilmVerdict? _atEnd(FilmReading film) {
    if (_brokenOff == null && _neverCame(film)) {
      return _afterPage(_isReplaced.message);
    }
    if (_isThrough(film) && _saysLength) return _over(film);
    // It came in one answer, and that broke off. Opened again it would begin at
    // its start.
    if (_brokenOff case final trouble?
        when !trouble.isRefusal && film.isUp && !film.isLive && !film.canSeek) {
      return const FilmHasFailed(_onlyWhole);
    }
    if (_isThrough(film)) return _over(film);
    if (_isAtBreak(film) ||
        !film.isLive && (_isRestLeftOut || _seen(film) < film.position)) {
      _trouble ??= _brokenOff;
    }
    final trouble = _trouble;
    final error = _errorOf(film.end);
    if (trouble != null && trouble.isRefusal) {
      // The server may count its connections, and the old one for some seconds
      // still. And mpv asks again by itself only once a film is open, so nobody
      // else does that for one that was opened again.
      if (trouble.mayPass && (film.isLive || !film.isUp)) {
        _planTry();
        return null;
      }
      if (!film.isLive || _hasAskedAgain) {
        return FilmHasFailed(trouble.toFailure());
      }
      // The address may hand out a new token.
      _hasAskedAgain = true;
      return FilmOpensAgain(at: film.position);
    }
    if (trouble == null && error == null && !_hasDecoded(film)) {
      return const FilmHasFailed(_nothingInIt);
    }
    // Any error of a file that never came up is no answer: the page of a hotel
    // where one signs in says 200, too. But many a server says so of a film that it
    // no longer has, and time and again that is what it means. The app knows how to
    // tell, and where another link is. A channel's address can be a page for a while.
    final cameToNothing = error != null && (film.isLive || !film.isUp);
    // Of what has no length nobody may know yet that it is one.
    final isFilm = film.length != null || !_mayBeLive;
    final isPage =
        error == MpvError.unknownFormat && trouble == null && !film.isUp;
    if (isPage && isFilm && !_isLocal && !_isTorrent) {
      return _afterPage(mpvErrorName(error!));
    }
    if (!_isLocal && (trouble != null || cameToNothing || _hasHungUp(film))) {
      if (trouble == null) {
        _reason = error == null ? _hungUp : mpvErrorName(error);
      }
      _planTry();
      return null;
    }
    if (error != null) {
      return FilmHasFailed(failureOfEnd(error, isLocal: _isLocal)!);
    }
    return switch (film.length) {
      final length? when _missingOf(film, length) * _mostMissing > length =>
        FilmHasFailed(switch (_brokenOff) {
          // It was refused before a jump back in the buffer.
          final trouble? when trouble.isRefusal => trouble.toFailure(),
          _ => const Failed(
            kind: FailureKind.source,
            message: 'The film breaks off before its end.',
          ),
        }),
      _ => _over(film),
    };
  }

  /// Something else than the film has come. That may pass, but not once
  /// [_mostPages] tries in a row have brought it.
  FilmVerdict? _afterPage(String reason) {
    // The viewer can send it to many places before there is another try.
    final pages = _triedIn == _file ? _pages + 1 : _pages;
    _triedIn = null;
    if (pages >= _mostPages) return const FilmHasFailed(_isReplaced);
    _reason = reason;
    _planTry();
    _pages = pages;
    return null;
  }

  /// How much of the film is missing at its end.
  Duration _missingOf(FilmReading film, Duration length) {
    final played = _playedTo ?? Duration.zero;
    return length - (played > film.position ? played : film.position);
  }

  /// Where it began at this place. That may be a little before what it was sent to.
  /// A position behind it is of an advertisement whose clock is ahead.
  static Duration _landedAt(FilmReading film) => switch (film.sentTo) {
    final sentTo? when sentTo < film.position => sentTo,
    _ => film.position,
  };

  /// The end of a film in parts is its length, if all of them came. Its clock may
  /// well say less there: each advertisement in it has a clock of its own, and who
  /// began behind one is off by as much as that takes.
  ///
  /// No more than [_mostMissing] allows, though. A server can also answer with a
  /// page to sign in where a part should be, and mpv says no word of that.
  FilmIsOver _over(FilmReading film) => FilmIsOver(
    isAtLength:
        film.isInParts &&
        (_isThrough(film) || _brokenOff == null && _leftOut.isEmpty),
  );

  /// Whether the film has been seen to its end. What the parts say of their length
  /// can be a few seconds too much.
  bool _isThrough(FilmReading film) => switch (film.length) {
    final length? => _hasDecoded(film) && length - _seen(film) <= _credits,
    null => false,
  };

  /// How far the film has been seen. Where the server gives no more of the picture,
  /// mpv plays the sound on, and nobody has seen that.
  Duration _seen(FilmReading film) {
    if (_neverCame(film)) return film.sentTo!;
    final FilmReading(:time, :position) = film;
    final end = _pictureEnd(film);
    if (_brokenOff == null || !film.isInParts || time == null || end == null) {
      return position;
    }
    final stood = time - end;
    return stood < _shorter
        ? position
        : position - Duration(microseconds: (stood * _second).round());
  }

  /// A film that has played for a while was decoded, whatever mpv says of it.
  bool _hasDecoded(FilmReading film) =>
      film.hasDecoded || _playedInAll >= _firstSeconds;

  /// Whether what has ended is a channel, and only for mpv: it comes as one
  /// endless file and the server hung up, or its list of parts was no list for a
  /// while.
  bool _hasHungUp(FilmReading film) {
    if (film.length != null || _hasLength) return false;
    return film.isInParts ? _hasLostList && film.isLive : _mayBeLive;
  }

  void _learnLength(FilmReading film) {
    final FilmReading(:mpvLength, bufferEnd: end) = film;
    if (!film.isLive || !film.isUp || _openEnded != null || _hasLength) return;
    if (film.asked == null || mpvLength == null || end == null) return;
    // The clock has gone back, and mpv's length stays where it was highest.
    if (end < 0) return;
    mpvLength - end < _farBeyond ? _openEnded = film.file : _hasLength = true;
  }

  /// Whether a live stream that was opened again is over by now. It would begin
  /// at its first part, perhaps hours back.
  ///
  /// Only the first look tells. Behind an advertisement or a new encoder the
  /// channel's clock can go back, and mpv's length stays where it was highest.
  bool _hasEndedMeanwhile(FilmReading film) {
    final FilmReading(:file, :mpvLength, bufferEnd: end) = film;
    final isNew = switch (_openEnded) {
      final first? => file > first && file != _goesOn,
      null => false,
    };
    if (!isNew || !film.isInParts || !film.isLive) return false;
    if (film.asked == null || mpvLength == null || end == null) return false;
    // mpv counts from the first picture on, and those that need it can lie before
    // it. The next look tells.
    if (end < 0 && end > -_farBeyond) return false;
    // Less than that: the clock has gone back already.
    final isOver = end >= 0 && mpvLength - end >= _farBeyond;
    if (!isOver) _goesOn = file;
    return isOver;
  }

  // The outage.

  /// Has the film opened again if mpv gets nothing more from it by itself.
  void _tryIfNeeded(FilmReading film) {
    if (_hasNewEncoder) {
      _reason = 'The stream has begun anew.';
      _planTry();
    } else if (!film.isUp) {
      // TorrServer answers only once it has got something from others.
      if (_tryFor >= (_isTorrent ? _patience : _longestTry)) _planTry();
    } else if (!_isHttp && !_isLocal && _quietFor >= _longestSilence) {
      _planTry();
    }
  }

  bool get _mayPass => _trouble?.mayPass ?? false;

  void _planTry() {
    _pages = 0;
    final pauses = _mayPass ? _pausesRefused : _pauses;
    _untilTry = pauses[math.min(_tries++, pauses.length - 1)];
    _tryFor = 0;
  }

  FilmVerdict _openAgain(FilmReading film) {
    _untilTry = null;
    _isTry = true;
    _triedIn = film.file + 1;
    return FilmOpensAgain(at: _seen(film), openAs: _openAs);
  }

  /// What there is to do about an outage. Null when none is on, or nothing but to
  /// wait for mpv.
  FilmVerdict? _inOutage(FilmReading film) {
    final isSilent = _quietFor >= _longestSilence && !film.isIdle;
    final isTrying = _untilTry != null || _isTry;
    final isLost = (_isLost || _silences >= _mostSilences) && _isAway(film);
    _isOut = _stands(film) && (isTrying || isLost || isSilent);
    if (_isOut) {
      if (_outFor == 0) _gotOnBy = Duration.zero;
      if (!isOffline) _outFor += _quietFor - _counted;
      _counted = _quietFor;
    } else if (!film.isPaused && !_isLost && !_getsNothing) {
      isOffline = false;
    }
    // One that stands though it has all it wants is stuck.
    if (_outFor >= _patience || film.isIdle && _quietFor >= _patience) {
      return FilmHasFailed(_failure());
    }
    if (_isOut && _mayBeFree && _untilTry == null && film.isUp) {
      _mayBeFree = false;
      if (film.time case final time?) return FilmNeedsPush(time + _freeing);
    }
    // The app looks for another link while the film plays on. It may have heard
    // that the server was lost before that one refused.
    final isRefused = _isRefused || isTrying && _mayPass;
    if (_isOut && _told == null ||
        isRefused && _told?.kind != FailureKind.expired) {
      final failure = _told = _failure(_reason, true);
      return FilmIsInTrouble(failure, stands: _isOut);
    }
    return switch (_untilTry) {
      null => null,
      <= 0 when !film.isPaused => _openAgain(film),
      _ => const FilmWaits(),
    };
  }

  int get _patience => _isTorrent ? 3 * _minute : _minute;

  /// Nothing comes in. mpv's own words count for more than ours, those from before
  /// the last try, or before the last of the film came, for more than none.
  Failed _failure([String reason = _silence, bool isRecoverable = false]) {
    final trouble = _trouble;
    if (trouble != null && (trouble.isRefusal || !isRecoverable)) {
      return trouble.toFailure(recoverable: isRecoverable);
    }
    final told = _told;
    final ofBefore = trouble == null ? told?.kind : null;
    return Failed(
      kind: ofBefore ?? (_isLocal ? FailureKind.source : FailureKind.network),
      message: trouble != null
          ? failureText(trouble.text)
          : told?.message ?? reason,
      recoverable: isRecoverable,
      httpStatus: trouble != null ? trouble.status : told?.httpStatus,
    );
  }

  // Small things that mpv needs help with.

  /// Behind a hole picture and sound stay seconds apart, or the picture stands,
  /// until mpv seeks. Null when there is none here, or nothing behind it yet.
  ///
  /// mpv waits some twenty seconds for a part, then FFmpeg leaves it out and never
  /// asks for it again. If nothing says that the server had others meanwhile, such
  /// a part is there after all once it is back, so the film is opened again instead.
  FilmVerdict? _atHole(FilmReading film) {
    final FilmReading(:time, bufferEnd: end) = film;
    if (!film.isPlaying || time == null) {
      _stillFor = 0;
      return null;
    }
    final last = _last;
    _last = (time: time, position: film.position);
    _stillFor = time == last?.time ? _stillFor + _passed : 0;
    final leapsTo = _leapsTo;
    _leapsTo = null;
    // Not every leap has a line: where the sound leaps first, mpv begins anew
    // behind the hole and plays on.
    final hasLeapt =
        last != null &&
        time - last.time > _passed / _second * _fastest + _smallestLeap;
    final here = hasLeapt ? last.time : time;
    final hole = _holes.firstWhereOrNull(
      (hole) => !hole.isPassed && hole.isNear(here),
    );
    if (hole == null) return null;
    final stands =
        _stillFor >= _longestStill && end != null && end > time + _step;
    final to = leapsTo ?? (stands ? time + _step : null);
    if (hole.wasAway &&
        (to != null || hasLeapt) &&
        !_isLost &&
        !film.isLive &&
        film.canSeek) {
      final at = hasLeapt ? last.position : film.position;
      if (!_wasFetched(at)) {
        _fetchedAt = at;
        hole.isPassed = true;
        _reason = _partsMissing;
        _isTry = true;
        // The server is back, so the film has all the time to come up again.
        _outFor = _tries = 0;
        return FilmOpensAgain(at: at);
      }
    }
    if (to == null) return null;
    hole.isPassed = true;
    return FilmNeedsPush(to);
  }

  bool _wasFetched(Duration at) => switch (_fetchedAt) {
    final last? => (at - last).abs() < _samePlace,
    null => false,
  };

  FilmVerdict _aheadOfTime(FilmReading film) {
    if (!_runsAhead || _readsLess || !film.isDash || !film.isLive) {
      return const FilmGoesOn();
    }
    _readsLess = true;
    return const FilmReadsTooFar();
  }

  /// The error a file ended with. Null when it ended as a film does.
  static int? _errorOf(MpvEndFile? end) =>
      end == null || end.reason == MpvEndFileReason.eof ? null : end.error;

  static const _nothing = (end: double.negativeInfinity, bytes: 0);

  /// More than mpv ever holds, for a number that nobody has asked for.
  static const _unknown = 0x7fffffffffff;

  static const _second = Duration.microsecondsPerSecond;
  static const _minute = Duration.microsecondsPerMinute;

  /// The pauses before the film is opened again.
  static const _pauses = [0, _second, 2 * _second, 4 * _second, 5 * _second];

  /// The same for one that refuses: it may count how often it is asked.
  static const _pausesRefused = [
    ...[0, _second, 2 * _second, 5 * _second, 5 * _second, 5 * _second],
    10 * _second,
  ];

  /// By then three seconds have gone since the film was lost.
  static const _mostPages = 3;

  /// How long the server may refuse one part after another while the film opens.
  static const _longestRefusal = 2 * _second;
  static const _longestStart = 30 * _second;

  /// So soon after an `open` a lost connection is worth another try.
  static const _earlyEnough = 5 * _second;

  /// What a film is made of shows by then.
  static const _firstSeconds = 3 * _second;

  /// A film that is well has two at most.
  static const _mostUndecoded = 50;

  /// So many in a row, and what the server has sent for a new place isn't the
  /// film. This is seven seconds of picture and sound, or twenty behind a seek:
  /// there mpv looks for the picture alone.
  static const _mostInARow = 500;

  /// So much farther on a film is looked for when nothing can be shown where it was
  /// sent to. Most parts that are broken are shorter than the first.
  static const _farther = [Duration(seconds: 30), Duration(seconds: 75)];

  /// And not when it has taken longer than this to find out.
  static const _longestLook = 6 * _second;

  /// Once it has played for so long there its position goes along.
  static const _foundAgain = _second ~/ 2;

  /// A film that has played for so long at a new place is there: noise can be
  /// played for a moment, too.
  static const _soonHere = 2 * _second;

  /// What the film shows so many seconds behind the place where its line broke is
  /// what the server has sent since, and the film. Up to four megabytes of what
  /// came before that can still lie in between, in curl.
  static const _soundAgain = 60;

  /// What tells that the server is asked anew for the rest of a film.
  static const _ofTheLine = {
    MpvSign.lost,
    MpvSign.lostButTriesAgain,
    MpvSign.lostAndWaits,
    MpvSign.lostAndLeftOut,
    MpvSign.triesAgain,
    MpvSign.goesOnAnew,
    MpvSign.isBack,
    MpvSign.givenUp,
  };
  static const _longestSilence = 15 * _second;

  /// mpv counts once a second what it reads, and is looked at when it is asked.
  static const _betweenCounts = 2 * _second;

  /// How long a server is gone before another one is asked, and how much of the
  /// film is left then, in seconds. A short outage costs nobody anything while
  /// more than that is loaded.
  static const _goneFor = 4 * _second;
  static const _littleLeft = 10.0;
  static const _mostGone = 12 * _second;

  /// How long nothing may come before the server counts as gone, too. A slow one
  /// takes its time for each part, and has shown how much.
  ///
  /// At the edge of a live stream nothing comes until its next part is made.
  int _patienceWith(FilmReading film) => film.isLive && !film.stands
      ? _mostGone
      : (_longestNothing * 3 ~/ 2).clamp(_goneFor, _mostGone);
  static const _longestTry = 10 * _second;

  /// One connection can always die. Where the next one does so, too, it is the
  /// server.
  static const _mostSilences = 2;

  /// Once it has played so long, an outage is over.
  static const _longEnough = 10 * _second;

  /// Or once the film has got so much further on, however often it stood.
  static const _farEnough = Duration(seconds: 10);

  /// So many parts in a row, and the server refuses all. DASH doesn't say which
  /// stream of the film a part is of, and it has two.
  static const _mostLeftOut = 4;
  static const _mostOfAny = 2 * _mostLeftOut;

  /// And for so long, while the film stands. A part that is left out counts for
  /// [_oneLoss] at most, until the next one: if only the sound is missing, mpv is
  /// through with all of that in no time, and the picture comes next.
  static const _allLost = 6 * _second;
  static const _oneLoss = 5 * _second;

  static const _credits = Duration(seconds: 5);

  /// So much of what is no part of the film may be shown by chance.
  static const _chance = Duration(milliseconds: 500);

  /// So much shorter than the sound a picture can be, in seconds, though all of
  /// it is there.
  static const _shorter = 5;

  /// How long mpv can tell of no picture while the film's clock jumps, in seconds:
  /// four at the longest on a real one.
  static const _longestJump = 10;

  /// How long a hole can be in seconds, before the server has refused too many
  /// parts in a row: three, of ten seconds each.
  static const _longestHole = 30;

  /// More than that from one call to the next is a leap of the clock, in seconds.
  static const _longestStep = 5;

  /// A tenth of a film may be missing before it counts as broken off.
  static const _mostMissing = 10;

  /// In seconds: a live stream isn't longer than what mpv has read of it.
  static const _farBeyond = 10;

  /// How long a picture stands at a hole, and how far on it is sent, in seconds.
  static const _longestStill = 750 * Duration.microsecondsPerMillisecond;
  static const _step = 0.5;

  /// What tells a leap from a film at its highest speed: seconds of the film.
  static const _fastest = 4;
  static const _smallestLeap = 1;
  static const _mostHoles = 1000;

  /// Closer than any two holes in a row, whichever track comes to one first.
  static const _samePlace = Duration(seconds: 2);

  /// How far on the film is sent once a track was turned off, in seconds.
  static const _freeing = 1.0;

  static final _ofPlaylist = RegExp(r' of playlist (\d+) failed ');

  static const _silence = 'The server sends nothing.';
  static const _hungUp = 'The server hung up.';
  static const _partsMissing = 'Parts of the film did not come.';
  static const _onlyWhole = Failed(
    kind: FailureKind.wholeFileOnly,
    message: 'The server sends the film only from its start.',
  );
  static const _notTheFilm = Failed(
    kind: FailureKind.source,
    message: 'What the server sends from here on is not the film.',
  );
  static const _isReplaced = Failed(
    kind: FailureKind.expired,
    message: 'The server sends something else in place of the film.',
  );
  static const _nothingInIt = Failed(
    kind: FailureKind.source,
    message: 'There is nothing to play in it.',
  );
}

/// A place where a part of the film is missing.
final class _Hole {
  _Hole(this.from, {required this.wasAway});

  /// It lies between what mpv held before the part was left out and what it held
  /// afterwards, in seconds. Null when nobody knows.
  final double? from;
  double? to;

  /// Whether the server was away when it was asked for the part, and didn't
  /// refuse it.
  bool wasAway;

  /// Whether the film was sent on behind it, or opened again for it.
  bool isPassed = false;

  bool isNear(double time) {
    final first = from ?? time;
    final last = to ?? time;
    return time >= first - around.inSeconds && time <= last + around.inSeconds;
  }

  /// How far off the numbers can be.
  static const around = Duration(seconds: 10);
}
