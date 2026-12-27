import 'dart:math' as math;

import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../client/mpv_event.dart';
import 'film_judge.dart';
import 'film_reading.dart';
import 'film_time.dart';
import 'live_sign.dart';
import 'mpv_cache_state.dart';
import 'mpv_values.dart';
import 'playlist_facts.dart';

/// How a film stands. What mpv tells and answers goes in, the port's snapshot
/// comes out. Each `open` gets one of these, and a `reopen` gives it another
/// file.
///
/// **What mpv tells is late and has gaps.** An event says that something has
/// happened, but not which of two seeks has landed. A changed value comes a
/// batch later, one that is the same as before not at all. So this counts what
/// it is told, and believes only what was asked for after the event in
/// question: the values of a new file ([know]), and a [look] for everything that
/// moves.
///
/// Whenever mpv has nothing more to say it [settle]s, and then has the [next]
/// snapshot.
final class MpvState {
  /// [values] are what mpv says, kept up by whoever hears it. [start] and
  /// [paused] are what the app asked for, and [isLive] and [isKnownFilm] what the
  /// source says.
  MpvState(
    this._values, {
    Duration? start,
    required bool paused,
    bool? isLive,
    bool isKnownFilm = false,
  }) : _start = start,
       _target = start ?? Duration.zero,
       _sentTo = start ?? Duration.zero,
       pauseWish = paused,
       _file = _File(0, start: start),
       _saysFilm = isLive == false,
       _saysLive = isLive ?? false,
       _sign = LiveSign(isLive, isKnownFilm: isKnownFilm);

  /// What mpv tells by itself whenever it changes. Nothing that does so with
  /// every picture: the numbers of HDR10+ and Dolby Vision in `video-params` do,
  /// so of that only these four parts.
  static const watched = [
    'pause',
    'speed',
    'volume',
    'core-idle',
    'paused-for-cache',
    'seeking',
    'eof-reached',
    // For the [ScreenSizes].
    'display-width',
    'display-height',
    ..._ofFile,
  ];

  /// What belongs to a file.
  static const _ofFile = [
    'seekable',
    'track-list',
    'video-params/dw',
    'video-params/dh',
    'video-params/rotate',
    'video-params/gamma',
    'hwdec-current',
    PlaylistFacts.property,
    ..._decoded,
  ];

  /// What has a value once anything was decoded at all.
  static const _decoded = ['video-dec-params/w', 'audio-params'];

  /// What to ask for when a file is loaded.
  static const askedOnce = [
    ..._ofFile,
    'duration',
    'demuxer-cache-state',
    'file-format',
    'file-size',
  ];

  /// What to ask for in each look. The first five change all the time. A change of
  /// the last two decides much, and mpv can pass over one. Of the second it says
  /// nothing when it begins anew without a seek: see [look]. Asked for behind the
  /// time, it lets no wrong one through.
  static const askedOften = [
    'time-pos',
    'seeking',
    'duration',
    'demuxer-cache-state',
    'frame-drop-count',
    'eof-reached',
    'paused-for-cache',
  ];

  final MpvValues _values;

  /// Where the film was to begin. Null means at its beginning, or at the edge of
  /// a live stream.
  Duration? _start;
  final LiveSign _sign;

  /// Whether the source itself says that this is no channel, or that it is one.
  final bool _saysFilm;
  final bool _saysLive;
  final _time = FilmTime();
  _File _file;

  /// Counts what has happened, so that two things can be told apart by which
  /// came first.
  int _count = 0;

  MpvLook? _look;
  bool _wantsLook = false;

  /// Shows in place of the real position: the start until there is a picture,
  /// and the target of a seek until it has landed.
  Duration? _target;
  _Seek? _seek;

  /// What shows as `paused` while mpv's own `pause` isn't what the viewer wants:
  /// from an `open` until the engine has set it. Null means mpv's counts.
  bool? pauseWish;

  /// When mpv was told to go one picture on or back. None of how it gets there
  /// shows.
  int? steppedAt;

  /// Whether this `open` has shown a picture.
  bool get hasPicture => _hasPicture;
  bool _hasPicture = false;

  /// Whether this `open` was a film that could go somewhere, by [_canSeek].
  bool _couldSeek = false;

  /// Whether this `open` had any picture or sound to decode.
  bool _hasDecoded = false;

  /// Where the film stands while nothing of it can be shown: see
  /// `FilmJudge.lostAt`.
  Duration? standsAt;

  /// Counts the places the film was sent to: each file, and each of the viewer's
  /// seeks.
  int _place = 0;

  /// The position of the newest one. Null for the edge of a live stream.
  Duration? _sentTo;

  /// Whether mpv held the newest one when the film was sent there.
  bool _wasHeld = false;

  /// When the film was told to go on behind a hole, and what had happened by
  /// then. Null when it has got there.
  ({int at, int count})? _push;

  /// Where the live edge was at a moment.
  ({Duration position, int at})? _edge;

  // What the engine tells it.

  /// Another file is on its way in place of the one that is open. The film goes
  /// on [at] this position, or where a seek under way goes. Before its first
  /// picture it begins as it was to begin, and a live stream goes on at its edge.
  /// Answers what that means for the file's own start.
  Duration? reload(Duration at) {
    final goesToEdge = isLive && _hasPicture;
    final start = switch (_seek) {
      _ when goesToEdge => null,
      null => _hasPicture ? at : _start,
      _ => _target,
    };
    _target = _sentTo = goesToEdge ? null : start ?? Duration.zero;
    _seek = null;
    _push = null;
    _place++;
    _wasHeld = false;
    _file = _File(_file.number + 1, start: start, isAtEdge: goesToEdge)
      ..hasMoved = _hasPicture;
    goesToEdge ? _time.forget() : _time.restart();
    return start;
  }

  /// Whether it has begun where only a film does, and turned out to be a channel
  /// that has no such place: its playlist has dropped its first parts. It belongs
  /// at its edge then, and has to be opened again for it.
  ///
  /// Where the source says so itself nobody has to wait until it drops one. And
  /// whoever has gone elsewhere meanwhile stays there.
  bool leavesItsStart() {
    if (_file.start == null || !_file.isKnown || _file.hasMoved) return false;
    final hasNoStart = switch (_list) {
      PlaylistFacts(isWhole: false, first: > 1) => _saysLive && !_hasPicture,
      _ => false,
    };
    if (!isLive || !hasNoStart && !_sign.hasDropped) return false;
    if (!_hasPicture) _start = null;
    return true;
  }

  /// Whether it is to begin behind all that there is of a film in the making, as
  /// one may that was watched another day. mpv would read on until that place comes
  /// and show nothing: it has to be opened again where its last part begins.
  bool startsBehindIt() {
    final start = _file.start;
    if (start == null || _hasPicture || _seek != null) return false;
    final last = _list?.isWhole == false ? _lastPart : null;
    if (last == null || start <= last) return false;
    _start = last;
    return true;
  }

  /// The file's entry in mpv's playlist. What mpv tells of another one doesn't
  /// count.
  void follow(int entryId) => _file.entry = entryId;

  /// The values of [askedOnce], for the [file] that was open when they were asked
  /// for.
  void know(Object file, Map<String, Object?> values) {
    if (!identical(file, _file) || !_file.isOpen) return;
    _values.addAll(values);
    _file
      ..isKnown = true
      ..listed = _listed
      ..saysLength = switch (_values.number('duration')) {
        final duration? => !LiveSign.endsWithBuffer(
          duration,
          _cache.readTo ?? _cache.end,
        ),
        null => false,
      };
    if (_isLiveManifest) {
      _sign.sayLive();
      // FFmpeg begins it at its edge, whatever it was told.
      if (isLive && !_hasPicture) _start = null;
    }
    if (_decoded.any((name) => values[name] != null)) _hasDecoded = true;
  }

  /// Something new to look at: see [wantsLook]. Each look has a number of its own
  /// among all that happens.
  MpvLook askLook() {
    _wantsLook = false;
    return MpvLook._(_file, ++_count);
  }

  /// The values of [askedOften], which came in [at] this moment.
  void look(MpvLook look, Map<String, Object?> values, {required int at}) {
    if (!identical(look._file, _file) || !_file.isOpen) return;
    values = {...values};
    final beginsAnew = values.remove('seeking') == true;
    if (_file.droppedAt > _file.soughtAt) values.remove('time-pos');
    // Behind a hole in the film mpv starts its decoders anew. Until they show
    // something it says where the last seek went, which may be far away.
    if (beginsAnew && _seek == null && _push == null && _file.isUp) {
      values['time-pos'] = null;
    }
    _values.addAll(values);
    look
      .._at = at
      .._isMoving = _values['core-idle'] == false
      .._isAtEnd = _values.isTrue('eof-reached');
    // It went elsewhere since the last one, or is on its way. And over what can't
    // be shown mpv leaps, so that is no cut.
    final hasMoved = _file.movedAt > (_look?._asked ?? -1) || _push != null;
    if (hasMoved || standsAt != null) _time.forget();
    _look = look;
    if (_values.number('time-pos') case final time?) {
      _time.follow(
        time,
        at: at,
        rate: _values.number('speed') ?? 1,
        moving: look._isMoving,
      );
    }
  }

  /// Everything mpv tells, in order.
  void receive(MpvEvent event) {
    _count++;
    final file = _file;
    switch (event) {
      case MpvStartFile(:final entryId):
        file.isOpen = entryId == file.entry;
      case MpvEndFile(:final entryId, :final replacedBy)
          when entryId == file.entry:
        file.isOpen = false;
        if (replacedBy == null) {
          file.end = event;
        } else {
          file
            ..entry = replacedBy
            ..isFromList = true;
        }
      case _ when !file.isOpen:
        break; // Of another film.
      case MpvFileLoaded():
        file.isLoaded = true;
      case MpvSeek():
        file.soughtAt = file.movedAt = _count;
        // One that comes before the answer to the newest seek is of an older one.
        if (_seek?.answeredAt != null) _seek!.hasBegun = true;
      case MpvPlaybackRestart():
        file.restartedAt = file.movedAt = _count;
        if (_seek?.hasBegun ?? false) _seek!.overAt = _count;
        _wantsLook = true;
      case MpvPropertyChange(name: 'eof-reached', value: true):
        _wantsLook = true;
      case MpvPropertyChange(:final name, value: _?)
          when _decoded.contains(name):
        _hasDecoded = true;
      default:
    }
  }

  /// The viewer wants to go to [target].
  void seek(Duration target) {
    _goTo(target);
    _seek = _Seek();
  }

  void _goTo(Duration target) {
    _wasHeld = _cache.holds(_time.timeOf(target));
    _place++;
    _file.hasMoved = true;
    _target = _sentTo = target;
    _push = null;
  }

  /// mpv is told to go on at [time], since the film has a hole in front of it.
  /// The viewer didn't ask for that, so it doesn't show as a seek.
  void push(double time, {required int now}) {
    _time.jumpTo(time);
    _push = (at: now, count: _count);
  }

  /// mpv is told to drop what it holds, right before a seek, at [now].
  void drop({required int now}) => _file
    ..droppedAt = ++_count
    ..droppedOn = now;

  /// mpv went to [target] without being asked, and has told of it. By [now] it
  /// may be there already.
  void jump(Duration target, {required int now}) {
    final isThere = _file.restartedAt > _file.soughtAt;
    _goTo(target);
    _seek = _Seek()
      ..answeredAt = now
      ..hasBegun = true
      ..overAt = isThere ? _file.restartedAt : null;
  }

  /// mpv has answered to the newest seek.
  void seekAnswered({required bool isDone, required int now}) {
    final seek = _seek;
    if (seek == null) return;
    isDone ? seek.answeredAt = now : _end(seek);
  }

  /// Nothing comes of [seek] any more. A look shows where the film is instead.
  void _end(_Seek seek) {
    seek.overAt = ++_count;
    _wantsLook = true;
  }

  /// mpv has nothing more to say. Works out whether the picture is up by now, and
  /// whether the seek has landed. [last] is the newest snapshot. [isWell]: the
  /// server is there, as far as anybody knows.
  void settle(PlayerSnapshot last, int now, {bool isWell = true}) {
    final file = _file;
    if (_push case (:final at, :final count)
        when now - at >= _longestPush ||
            file.restartedAt > file.soughtAt &&
                file.soughtAt > count &&
                _hasLookedSince(file.restartedAt)) {
      _push = null;
    }
    // mpv goes nowhere in some streams, and says nothing of it.
    if (file.droppedAt > file.soughtAt &&
        now - file.droppedOn >= _longestPush) {
      file.droppedAt = 0;
    }
    final hasRestarted =
        file.isKnown &&
        file.restartedAt > 0 &&
        _hasLookedSince(file.restartedAt);
    if (!file.isUp && hasRestarted) {
      file.isUp = true;
      _comeUp(last);
    }
    if (file.isUp && !file.hasFirstBuffer) {
      file.hasFirstBuffer = !_values.isTrue('paused-for-cache');
      // The edge is where a player begins to play, which it hasn't yet.
      if (_edge case (:final position, at: _)) {
        _edge = (position: position, at: _look!._at);
      }
    }
    if (_tells && _cache.farthest != null) _couldSeek = true;
    final list = _list;
    if (list != null && list.hasDropped && !list.isWhole) _sign.drop();
    final held = _cache.end;
    if (!isWell || _held?.end != held) {
      _held = held == null ? null : (end: held, at: now);
    }
    if (_hasPicture && file.isUp && !_sign.isSettled) {
      final cache = _cache;
      _sign.look(
        at: _look!._at,
        duration: _values.number('duration'),
        readTo: cache.readTo ?? cache.end,
        bufferEnd: isWell && !cache.isIdle && _seek == null ? cache.end : null,
        hasReadAll: cache.hasReadAll,
        isInParts: _isInParts,
        isDash: isDash,
        isFile: _isFile,
        hasMoved: file.hasMoved,
        saysLength: file.saysLength,
        list: list,
      );
    }

    final seek = _seek;
    if (seek == null) return;
    if (seek case _Seek(:final answeredAt?, hasBegun: false, overAt: null)
        when now - answeredAt >= _longestBefore && !_values.isTrue('seeking')) {
      // mpv has dropped it, and says nothing about that.
      _end(seek);
    }
    final isOver = switch (seek.overAt) {
      final over? => _hasLookedSince(over),
      null =>
        seek.hasBegun && _hasLookedSince(file.soughtAt) && _look!._isAtEnd,
    };
    if (!isOver || !file.isUp) return;
    _seek = null;
    if (!_endsShortOf(_target)) _target = null;
  }

  /// Whether mpv has landed at the end of what it has, and that lies before
  /// [target]: its reader has given up on the rest. The film isn't there then,
  /// and goes on from the target if it can.
  bool _endsShortOf(Duration? target) {
    final time = _values.number('time-pos');
    return target != null &&
        time != null &&
        isAtEnd &&
        _time.positionOf(time) < target - _nearTarget;
  }

  /// The first picture of a file is there.
  void _comeUp(PlayerSnapshot last) {
    final look = _look!;
    if (_seek == null) _target = null;
    if (_values.number('time-pos') case final time?) {
      if (isOpenEnded && _hasPicture) {
        // It was opened again at the edge, which has moved on meanwhile. A sound
        // device that plays faster than the clock goes gets ahead of that, and
        // the film never goes back.
        final was = last.clock.anchor;
        final edge = _edgeAt(look._at) ?? was;
        final position = edge > was ? edge : was;
        _time.goOn(time: time, position: position);
        _edge = (position: position, at: look._at);
      } else if (!_hasPicture && _start == null) {
        _edge = (position: _time.positionOf(time), at: look._at);
      }
    }
    _hasPicture = true;
  }

  // What the engine wants to know.

  /// The number of the newest thing that has happened, and that of the file.
  int get count => _count;
  int get fileNumber => _file.number;

  /// How the film stands, for whoever judges it. [last] is the newest snapshot.
  FilmReading reading(PlayerSnapshot last, int now) {
    final file = _file;
    final isOpening = last.state == PlaybackState.opening;
    final isPaused = _pausedAfter(last, now);
    final cache = _cache;
    // What mpv holds at the place before this one says nothing.
    final isThere = switch (_seek) {
      null => identical(_look?._file, file),
      final seek => seek.hasBegun && _hasLookedSince(file.soughtAt),
    };
    final isGoing =
        file.isUp && file.end == null && _target == null && !_isWaiting(now);
    final duration = _tells ? _length : last.duration;
    final timePos = _values.number('time-pos');
    final time = switch (_target) {
      final target? => _time.timeOf(target),
      null => file.isUp ? timePos : null,
    };
    return FilmReading(
      file: file.number,
      place: _place,
      sentTo: _sentTo,
      wasHeld: _wasHeld,
      wentAt: file.soughtAt,
      asked: isThere ? _look!._asked : null,
      bufferEnd: isThere ? cache.end : null,
      pictureEnd: isThere && _hasMotion ? cache.pictureEnd : null,
      lacksPicture: isThere && _hasMotion && cache.pictureEnd == null,
      soundEnd: isThere && _hasSound ? cache.soundEnd : null,
      lacksSound: isThere && _hasSound && cache.soundEnd == null,
      hasPicture: !file.isKnown || _hasMotion,
      readTo: isThere ? cache.readTo : null,
      bytes: isThere ? cache.bytes : 0,
      rate: cache.bytesPerSecond,
      hasReadAll: isThere && cache.hasReadAll,
      isIdle: isThere && cache.isIdle,
      time: time,
      position:
          _target ??
          (_tells && file.isUp && timePos != null
              ? _positionOf(timePos, duration ?? Duration.zero)
              : null) ??
          last.clock.positionAt(now),
      length: isOpenEnded || duration == Duration.zero ? null : duration,
      mpvLength: file.isKnown ? _values.number('duration') : null,
      end: file.end,
      isOpening: isOpening,
      hasBegun: file.isOpen || file.end != null,
      isUp: file.isUp,
      isOnItsWay: _target != null,
      isPaused: isPaused,
      stands: !isOpening && !isPaused && !isGoing,
      isPlaying:
          !isOpening && !isPaused && isGoing && _values['core-idle'] == false,
      isAtEnd: isAtEnd || _standsAtItsEnd(now),
      hasDecoded: _hasDecoded,
      missesTrack: _missesTrack,
      isPicture: _isPicture,
      canSeek: _values['seekable'] != false,
      startsOver: _startsOver,
      isLive: isOpenEnded,
      isInParts: isInParts,
      isDash: isDash,
      isFromList: file.isFromList,
    );
  }

  /// Whether the film begins at its start, though it was told to begin elsewhere:
  /// its server sends it only from there. A channel in one endless file looks the
  /// same to mpv, which takes what it has read for the length, and that one may
  /// play. But it doesn't come as a file that says at its head how long it is.
  bool get _startsOver =>
      _file.isKnown &&
      _values['seekable'] == false &&
      !isOpenEnded &&
      (_saysFilm || _hasHead) &&
      (_file.start ?? Duration.zero) > Duration.zero;

  /// Whether the file is of a kind that says its length at its head.
  bool get _hasHead => switch (_values['file-format']) {
    final String format => const {
      'mov',
      'mkv',
      'matroska',
      'avi',
    }.contains(format.split(',').first),
    _ => false,
  };

  /// Whether the file holds a still picture and nothing that plays. mpv would
  /// show one for five seconds.
  bool get _isPicture {
    if (!_file.isKnown) return false;
    final tracks = _values['track-list'];
    if (tracks is! List<Object?>) return false;
    var isPicture = false;
    for (final track in tracks) {
      if (track case {'type': 'video' || 'audio'}) {
        if (track['image'] != true) return false;
        isPicture = true;
      }
    }
    return isPicture;
  }

  /// Whether mpv plays a picture of it that moves: no cover of a song.
  bool get _hasMotion {
    final tracks = _values['track-list'];
    if (!_file.isKnown || tracks is! List<Object?>) return false;
    return tracks.any(
      (track) => switch (track) {
        {'type': 'video', 'selected': true} =>
          track['image'] != true && track['albumart'] != true,
        _ => false,
      },
    );
  }

  /// Whether mpv plays a sound of the film's own: a file beside it has parts of
  /// its own.
  bool get _hasSound {
    final tracks = _values['track-list'];
    if (!_file.isKnown || tracks is! List<Object?>) return false;
    return tracks.any(
      (track) => switch (track) {
        {'type': 'audio', 'selected': true} => track['external'] != true,
        _ => false,
      },
    );
  }

  /// Whether the film has a picture or sound of which mpv plays none.
  bool get _missesTrack {
    final has = <String>{};
    final plays = <String>{};
    if (_values['track-list'] case final List<Object?> tracks
        when _file.isKnown) {
      for (final track in tracks) {
        if (track case {'type': final String type}
            when track['image'] != true && track['albumart'] != true) {
          has.add(type);
          if (track['selected'] == true) plays.add(type);
        }
      }
    }
    return const [
      'video',
      'audio',
    ].any((type) => has.contains(type) && !plays.contains(type));
  }

  /// Stands for the file that is open now, or on its way.
  Object get file => _file;

  /// Its entry in mpv's playlist, once it has one.
  int? get entry => _file.entry;

  /// Whether mpv is at that file: it has begun with it, and it hasn't ended.
  bool get isOpen => _file.isOpen;

  /// Whether that file is the first entry of a list that the address was.
  bool get isFromList => _file.isFromList;

  /// Whether that file is loaded: mpv takes seeks and picks for it.
  bool get isLoaded => _file.isLoaded && _file.isOpen;

  /// Whether a position can be told to mpv in its own time: see [timeOf].
  bool get knowsTime => isLoaded && (_file.isUp || !_file.isAtEdge);

  /// Whether something has happened that only a look can explain.
  bool get wantsLook => _wantsLook && _file.isOpen;

  /// How the file ended, when it did by itself.
  MpvEndFile? get end => _file.end;

  /// Whether there is nothing more to play.
  bool get isAtEnd {
    if (_seek != null) return false;
    if (_file.end?.reason == MpvEndFileReason.eof) return true;
    final look = _look;
    return _file.isKnown &&
        look != null &&
        identical(look._file, _file) &&
        look._isAtEnd;
  }

  /// Whether mpv waits for more of a playlist that has no more, though its last
  /// line is missing.
  bool _standsAtItsEnd(int now) {
    final (end, time) = (_sign.stoodAt, _values.number('time-pos'));
    if (end == null || time == null) return false;
    if (!_file.isUp || _seek != null || !_isWaiting(now)) return false;
    final left = _list?.left;
    if (left != null && left > 1) return false;
    if (end - time < _lastOfList) return true;
    // Its parts may be shorter than the playlist says: many round to whole seconds.
    // The last one is there, and nothing comes behind it.
    final held = _held;
    return left != null &&
        held != null &&
        held.end - time < _lastOfList &&
        now - held.at >= _behindLast;
  }

  /// Where that ends which mpv has, and since when, while the server is well.
  ({double end, int at})? _held;

  /// Whether it is live for sure, so that the viewer may be told.
  bool get isLive => _sign.isLive ?? false;

  /// Whether it is played as a channel. The viewer may not be told yet: see
  /// [LiveSign].
  bool get isOpenEnded => _sign.isOpenEnded;

  /// Whether what is played as a channel is about as new as the channel, at
  /// [position] by [now].
  bool isAtEdge(Duration position, int now) =>
      switch (isOpenEnded ? _liveOffset(position, now) : null) {
        final offset? => offset <= _nearEdge,
        null => false,
      };

  /// Whether it is live, or may yet turn out to be. Only its first picture tells
  /// for sure where the source doesn't, and often only time.
  bool get mayBeLive {
    if (_sign.isLive case final isLive?) return isLive;
    if (_list case final list?) return !list.isWhole;
    if (_isFile || _cache.hasReadAll) return false;
    final duration = _values.number('duration');
    return duration == null ||
        LiveSign.endsWithBuffer(duration, _cache.readTo ?? _cache.end);
  }

  /// Whether it comes in one file that is no channel: its server knows how large
  /// it is or sends any part of it, or only films are of its kind.
  bool get _isFile =>
      _file.isKnown &&
      !_isInParts &&
      (_hasHead ||
          _values.isTrue('seekable') ||
          _values.number('file-size') != null);

  /// What the film's playlist says of itself, if it can be asked.
  PlaylistFacts? get _list =>
      _isInParts ? PlaylistFacts.of(_values[PlaylistFacts.property]) : null;

  /// Whether its playlist has to be fetched again before anybody knows if it is
  /// that of a film, and how long that is.
  bool get mayGrow => _list?.isWhole == false && !_sign.knowsLength && !isLive;

  bool get isDash => _file.isKnown && _values['file-format'] == 'dash';

  /// Whether its manifest says that it is a channel. FFmpeg goes nowhere in such a
  /// one, and to any place of a film. One without our patches says yes to both.
  bool get _isLiveManifest => isDash && _values['seekable'] == false;

  /// Whether nothing may be opened beside it, or nobody knows yet. FFmpeg reads
  /// such a manifest again
  /// and again, and clears away behind each time what every reader of XML in the
  /// program shares: another one at work in that moment brings the program down.
  bool get isAlone => !_file.isKnown || _isLiveManifest;

  /// Whether it comes in parts, as HLS and DASH do. Only there several pictures
  /// are the qualities of one.
  bool get isInParts => _file.isKnown && _isInParts;
  bool get _isInParts => const ['hls', 'dash'].contains(_values['file-format']);

  /// Whether nothing moves in this film: it is paused, and the buffer is full. A
  /// live stream goes on without the viewer.
  bool get isStill =>
      _file.isUp &&
      _seek == null &&
      _values.isTrue('pause') &&
      _cache.isIdle &&
      !isOpenEnded;

  /// What decodes the picture and the sound.
  List<DecoderSelected> get decoders => [
    if (_tells && _file.isUp)
      if (_values['track-list'] case final List<Object?> tracks)
        for (final track in tracks)
          if (track case {
            'type': final String type,
            'selected': true,
            'decoder': final String decoder,
          })
            if (type == 'video' || type == 'audio')
              DecoderSelected(
                type: type == 'video' ? TrackType.video : TrackType.audio,
                name: decoder,
                hardware: type == 'video' && _hasHardwareDecoder,
              ),
  ];

  bool get _hasHardwareDecoder =>
      !const [null, '', 'no'].contains(_values['hwdec-current']);

  // The snapshot.

  /// The snapshot that follows on [last]. The same one when nothing has changed.
  PlayerSnapshot next(PlayerSnapshot last, int now, FilmVerdict verdict) {
    final paused = _pausedAfter(last, now);
    final state = _stateNow(last.state, verdict, now);
    final hasFailed = state == PlaybackState.failed;
    final tells = _tells && !hasFailed;
    final duration = tells ? _length ?? Duration.zero : last.duration;
    final clock = _clockNow(
      last.clock,
      now,
      duration: duration,
      isAtLength:
          duration > Duration.zero &&
          state == PlaybackState.ended &&
          (verdict is FilmIsOver && verdict.isAtLength ||
              // mpv's clock says less there, however often it is asked.
              last.state == state && last.clock.anchor == last.duration),
      isPlaying:
          state == PlaybackState.ready &&
          !paused &&
          (_values['core-idle'] == false ||
              _push != null && last.clock.playing),
    );
    final volume = _volumeNow(_values) ?? last.volume;
    if (!tells) {
      return last.copyWith(
        state: state,
        paused: paused,
        clock: clock,
        volume: volume,
        // A file that is opened again holds nothing yet.
        bufferedFrom: last.bufferedFrom == null ? null : clock.positionAt(now),
        // A file that has ended can only be opened again.
        isSeekable: last.isSeekable && !hasFailed && _file.end == null,
      );
    }
    final position = clock.positionAt(now);
    final mayBeLive = this.mayBeLive;
    final window = this.isLive
        ? _window(position, now)
        : mayBeLive
        ? _making(position, now)
        : null;
    // Its first picture may be there before mpv says where one can go. Both show
    // together, or the bar would change twice.
    final isLive = this.isLive && (window != null || last.isLive || _saysLive);
    final offset = isLive ? _liveOffset(position, now) : null;
    final (width, height) = _size;
    return PlayerSnapshot(
      state: state,
      paused: paused,
      clock: clock,
      duration: duration,
      buffered: _within(duration, _bufferedTo(position, now)),
      bufferedFrom: isLive ? window?.start : _heldFrom(position),
      // Of a channel that comes as one endless file mpv says no, and yet it goes
      // back in what it has kept.
      // So does whatever nobody knows yet for what it is.
      isSeekable: isLive || mayBeLive ? window != null : _canSeek,
      isLive: isLive,
      seekableStart: window?.start,
      seekableEnd: window?.end,
      atLiveEdge: isLive && isAtEdge(position, now),
      liveOffset: offset,
      videoWidth: width,
      videoHeight: height,
      volume: volume,
      route: 'mpv',
    );
  }

  /// Whether a film can go anywhere at all. mpv says no when the server sends it
  /// only as a whole, and still goes to all that it holds. That is nothing for a
  /// moment when the film begins anew: the controls don't go dead for it.
  bool get _canSeek => _values.isTrue('seekable') || _couldSeek;

  /// Whether mpv can go to [position] in the file that is open.
  bool canReach(Duration position) =>
      isOpenEnded ||
      _values['seekable'] != false ||
      _hasNewCache && _cache.holds(_time.timeOf(position));

  /// Where the file was to begin, if it couldn't: the server has sent it as a
  /// whole. It is known once the file is.
  Duration? get missedStart => switch (_file.start) {
    final start? when start > Duration.zero && !canReach(start) => start,
    _ => null,
  };

  /// Whether what is known of the cache is of the file that is open, not of the
  /// one before it.
  bool get _hasNewCache => _tells && _file.isUp;

  /// The last place before [position] that mpv can go to, if the film is there
  /// from that one on: mpv goes no farther than to the newest key picture.
  Duration? lastHeldBefore(Duration position) {
    final stretch = _hasNewCache ? _newestAround(_time.timeOf(position)) : null;
    return stretch == null
        ? null
        : _time.positionOf(stretch.end) - const Duration(milliseconds: 1);
  }

  /// Where the live edge is by [now], if mpv holds the stream from [position] up
  /// to there. It can be a little before the edge, so that enough is left to play
  /// on. Null when the stream has to be opened again for it, and when it is there
  /// already: whoever wants to go there then wants it anew.
  Duration? heldEdge(Duration position, int now) {
    final edge = _edgeAt(now);
    final end = _cache.end;
    final stretch = _hasNewCache && _seek == null
        ? _cache.around(_time.timeOf(position))
        : null;
    if (edge == null || end == null || stretch == null) return null;
    final last = _time.positionOf(math.min(stretch.end, end - _enoughAtEdge));
    final to = edge < last ? edge : last;
    final isAhead = to > position + _nearTarget;
    return isAhead && edge - to <= _shortOfEdge ? to : null;
  }

  /// The stretch that ends before [time], though the film is there up to it.
  MpvStretch? _newestAround(double time) => switch (_cache.farthest) {
    final stretch? when time >= stretch.start && time <= (_cache.end ?? 0) =>
      stretch,
    _ => null,
  };

  /// mpv's time at [position], for a seek.
  double timeOf(Duration position) => _time.timeOf(position);

  /// The position at mpv's [time].
  Duration positionOf(Duration time) =>
      _time.positionOf(time.inMicroseconds / Duration.microsecondsPerSecond);

  /// The snapshot that follows on [last] while nothing is open.
  static PlayerSnapshot idle(PlayerSnapshot last, MpvValues values) =>
      PlayerSnapshot(
        clock: PlaybackClock.zero.copyWith(
          rate: values.number('speed') ?? last.clock.rate,
        ),
        volume: _volumeNow(values) ?? last.volume,
      );

  /// Where a seek to [position] goes. At the very end of a film mpv never lands,
  /// and the ends of a live window move on.
  static Duration reachable(PlayerSnapshot current, Duration position) {
    var (first, last) = (Duration.zero, current.duration - _beforeEnd);
    if (current case PlayerSnapshot(
      :final seekableStart?,
      :final seekableEnd?,
    )) {
      (first, last) = (seekableStart, seekableEnd);
      if (current.isLive) (first, last) = (first + _inWindow, last - _inWindow);
      if (last < first) first = last = (seekableStart + seekableEnd) ~/ 2;
    } else if (last <= Duration.zero) {
      last = position; // Its length isn't known.
    }
    if (position > last) position = last;
    return position < first ? first : position;
  }

  /// Whether what [_values] says of a file is about this one, and all there. What
  /// was known of the film stays until a file that is loaded again is up.
  bool get _tells =>
      _file.isKnown && _file.isOpen && (_file.isUp || !_hasPicture);

  /// Whether the last look was asked for after [event].
  bool _hasLookedSince(int event) =>
      identical(_look?._file, _file) && _look!._asked >= event;

  /// Whether mpv still shows the picture of a step. It plays for one on, seeks for
  /// one back, and pauses again by itself.
  bool _isStepping(int now) => switch (steppedAt) {
    final at? => now - at < _longestStep,
    null => false,
  };

  /// What `paused` says behind [last].
  bool _pausedAfter(PlayerSnapshot last, int now) =>
      pauseWish ??
      (_isStepping(now) ? true : _values['pause'] as bool?) ??
      last.paused;

  /// Whether mpv waits for more of the film, or for a seek to land.
  bool _isWaiting(int now) =>
      !_isStepping(now) &&
      (_values.isTrue('paused-for-cache') ||
          _values.isTrue('seeking') && _push == null);

  PlaybackState _stateNow(PlaybackState last, FilmVerdict verdict, int now) =>
      switch (verdict) {
        FilmHasFailed() => PlaybackState.failed,
        FilmIsOver() => PlaybackState.ended,
        _ when !_hasPicture => PlaybackState.opening,
        FilmWaits() || FilmIsInTrouble(stands: true) => PlaybackState.buffering,
        _ when !_file.isUp || _target != null || standsAt != null =>
          PlaybackState.buffering,
        // The first picture shows even if the film then waits for more: mpv's
        // window is up with it.
        _ when _isWaiting(now) && last != PlaybackState.opening =>
          PlaybackState.buffering,
        _ => PlaybackState.ready,
      };

  /// The clock that follows on [last]: the same one when it still says where the
  /// film is. It never stands or begins behind the end of the film, and it stands
  /// there when it [isAtLength].
  PlaybackClock _clockNow(
    PlaybackClock last,
    int now, {
    required Duration duration,
    required bool isAtLength,
    required bool isPlaying,
  }) {
    final rate = _values.number('speed') ?? last.rate;
    final seen = _target == null && standsAt == null && !isAtLength
        ? _seenSince(last, duration)
        : null;
    final anchor = isAtLength
        ? duration
        : seen ??
              _within(duration, _target ?? standsAt ?? last.positionAt(now));
    final goesOn =
        isPlaying == last.playing &&
        rate == last.rate &&
        (isPlaying ? seen == null : anchor == last.anchor);
    if (goesOn) return last;
    // A film that stood at the last look goes on from there now, however long ago
    // that look was.
    final goesByLook = seen != null && (_look!._isMoving || !isPlaying);
    return PlaybackClock(
      anchor: anchor,
      anchorMicros: goesByLook ? _look!._at : now,
      rate: rate,
      playing: isPlaying,
    );
  }

  /// Where the last look saw the film. Null when [clock] goes by that look
  /// already, or by something newer.
  Duration? _seenSince(PlaybackClock clock, Duration duration) {
    final look = _look;
    final time = _values.number('time-pos');
    if (look == null || time == null || !_tells || !_file.isUp) return null;
    final position = _positionOf(time, duration);
    final isIn = look._at == clock.anchorMicros && position == clock.anchor;
    return isIn || look._at < clock.anchorMicros ? null : position;
  }

  /// Where in the film mpv's [time] is. Null if that is far behind the end its
  /// list gives, on the clock of an advertisement: the position goes on by itself
  /// there.
  Duration? _positionOf(double time, Duration duration) {
    final position = _time.positionOf(time);
    return switch (_file.listed) {
      final listed? when position.inSeconds > listed + _farBeyond => null,
      _ => _within(duration, position),
    };
  }

  /// [position], or the end of the film if that comes first. A [duration] of zero
  /// isn't known.
  static Duration _within(Duration duration, Duration position) =>
      duration > Duration.zero && position > duration ? duration : position;

  /// Null when it isn't known, as for a live stream.
  Duration? get _length =>
      switch (_file.listed ?? _sign.stoodAt ?? _values.number('duration')) {
        final duration? when _sign.knowsLength && duration > 0 => Duration(
          microseconds: (duration * Duration.microsecondsPerSecond).round(),
        ),
        _ => null,
      };

  /// The length that the list of a film in parts gives, as long as mpv says that
  /// one. Later it adds what the clock of an advertisement is ahead by. Null if it
  /// is no longer than what mpv has read, as where the list isn't complete, or if
  /// the list itself says that it isn't.
  double? get _listed =>
      switch ((_values.number('duration'), _cache.readTo ?? _cache.end)) {
        (final length?, final readTo)
            when _isInParts &&
                (_list?.isWhole ?? true) &&
                length - (readTo ?? 0) >= _farBeyond =>
          length,
        _ => null,
      };

  /// mpv counts in percent.
  static double? _volumeNow(MpvValues values) =>
      switch (values.number('volume')) {
        final percent? => (percent * 100).round() / 10000,
        null => null,
      };

  /// The picture's size as it is shown. mpv says it as it was before the picture
  /// was turned.
  (int?, int?) get _size {
    final width = _values.number('video-params/dw')?.toInt();
    final height = _values.number('video-params/dh')?.toInt();
    final turned = _values.number('video-params/rotate') ?? 0;
    return turned % 180 == 90 ? (height, width) : (width, height);
  }

  MpvCacheState get _cache => MpvCacheState.of(_values['demuxer-cache-state']);

  /// How much of the film mpv holds, in bytes.
  int get heldBytes => _cache.bytes;

  /// Whether mpv has read the film to its end, and whether it reads none of it
  /// just now, since all it may hold is there.
  bool get hasReadAll => _cache.hasReadAll;
  bool get rests => _cache.isIdle;

  /// How fast mpv reads the film just now.
  int get bytesPerSecond => _cache.bytesPerSecond;

  /// From where on mpv holds the film up to [position], to go back in it. Null
  /// when it doesn't say. Around the target of a seek it may hold nothing.
  Duration? _heldFrom(Duration position) {
    final time = _time.timeOf(position);
    final stretch =
        _cache.around(time) ??
        // Of a film that comes only as a whole nothing else can be gone to.
        (_values['seekable'] == false ? _newestAround(time) : null);
    if (stretch == null) return _target == null ? null : position;
    final start = _time.positionOf(stretch.start);
    return start < Duration.zero ? Duration.zero : start;
  }

  /// How far the film is there from [position] on.
  Duration _bufferedTo(Duration position, int now) {
    final time = _time.timeOf(position);
    // Where a seek goes, the buffer of the old place is of no use.
    final end = _target == null ? _cache.end : _cache.around(time)?.end;
    return end == null
        ? position
        : _reach(_time.positionOf(end), position, now);
  }

  /// What the viewer of a live stream can go back and forth in.
  ({Duration start, Duration end})? _window(Duration position, int now) {
    final stretch = _cache.farthest;
    if (stretch == null) return null;
    // Behind a cut the stretch still begins on the old clock, and it ends on it
    // when that one was ahead.
    final start = _time.positionOf(stretch.start);
    final end = math.min(stretch.end, _cache.end ?? stretch.end);
    return (
      start: start < _time.begin || start > position ? _time.begin : start,
      end: _reach(_time.positionOf(end), position, now),
    );
  }

  /// What there is by now of a stream that may be a film in the making: all that
  /// its playlist has, and without one what mpv holds. It ends where the last part
  /// begins, or there would be nothing left to play.
  ({Duration start, Duration end})? _making(Duration position, int now) {
    final Duration start, end;
    if (_lastPart case final last?) {
      (start, end) = (Duration.zero, last);
    } else {
      final held = _window(position, now);
      if (held == null) return null;
      // What mpv lets go of behind the film moves on.
      final first = held.start + _inWindow;
      start = held.start <= _time.begin
          ? held.start
          : first < position
          ? first
          : position;
      end = held.end - _inWindow;
    }
    return end < start ? null : (start: start, end: end);
  }

  /// Where the last part of its playlist begins, as long as that has all of its
  /// parts. Null where it can't be asked, or has none but that one.
  Duration? get _lastPart {
    final list = _values['seekable'] == false ? null : _list;
    if (list == null || list.hasDropped || _time.begin != Duration.zero) {
      return null;
    }
    final last = list.length - math.max(list.target, _inWindow.inSeconds);
    return last < 0 ? null : Duration(milliseconds: (last * 1000).round());
  }

  /// [end], if the film can be there up to that place. Before a cut the newest
  /// part is on another clock: that says nothing.
  Duration _reach(Duration end, Duration position, int now) {
    final offset = isOpenEnded ? _liveOffset(position, now) : null;
    final isOff = offset != null && end > position + offset + _beyondEdge;
    return end < position || isOff ? position : end;
  }

  /// Where the live edge is by now.
  Duration? _edgeAt(int now) => switch (_edge) {
    (:final position, :final at) => position + Duration(microseconds: now - at),
    null => null,
  };

  /// How far behind the live edge it plays, in whole seconds.
  Duration? _liveOffset(Duration position, int now) {
    final edge = _edgeAt(now);
    if (edge == null) return null;
    return edge > position
        ? Duration(seconds: (edge - position).inSeconds)
        : Duration.zero;
  }

  static const _beforeEnd = Duration(milliseconds: 100);

  /// In seconds: what mpv has read of a film is less than its length by that much.
  static const _farBeyond = 10;

  /// Where mpv waits for more, so much is left of what it has, in seconds.
  static const _lastOfList = 2;

  /// So long nothing comes behind the last part of a playlist before that was all,
  /// in microseconds.
  static const _behindLast = 5 * Duration.microsecondsPerSecond;
  static const _inWindow = Duration(seconds: 3);
  static const _nearEdge = Duration(seconds: 10);

  /// So much has to be left to play behind the place where LIVE leads through what
  /// is loaded, in seconds. A stream that is opened again waits for more, but this
  /// one has shown that it comes.
  static const _enoughAtEdge = 4;

  /// And no farther than this before the edge may that be.
  static const _shortOfEdge = Duration(seconds: 4);

  /// The edge is where a player begins, a few segments before the newest one.
  static const _beyondEdge = Duration(minutes: 1);

  /// How long mpv may take from the answer to a seek until it begins, in
  /// microseconds.
  static const _longestBefore = Duration.microsecondsPerSecond;

  /// The picture of a step is there by then, in microseconds.
  static const _longestStep = Duration.microsecondsPerSecond;

  /// How long it may take to get behind a hole without a word to the viewer, in
  /// microseconds.
  static const _longestPush = 2 * Duration.microsecondsPerSecond;

  /// A seek that ends no farther than this before its target has landed.
  static const _nearTarget = Duration(seconds: 1);
}

/// A look at what moves, from the moment it is asked for.
final class MpvLook {
  MpvLook._(this._file, this._asked);

  final _File _file;

  /// What had happened by then.
  final int _asked;

  /// When it came in.
  int _at = 0;

  /// Whether the film went on by then.
  bool _isMoving = false;

  /// Whether mpv had nothing more to play.
  bool _isAtEnd = false;
}

/// One file of mpv's. The numbers are those of `MpvState._count`.
final class _File {
  _File(this.number, {this.start, this.isAtEdge = false});

  /// The how manieth of this `open` it is, from zero on.
  final int number;

  /// Where it was told to begin. Null for its own start, or its edge.
  final Duration? start;

  /// Whether it is a live stream that goes on at its edge. Its time says nothing
  /// until its picture is there.
  final bool isAtEdge;
  int? entry;

  /// Whether the [entry] is the first one of a list that the address was.
  bool isFromList = false;

  /// Whether mpv is at it: it has started and not ended.
  bool isOpen = false;
  bool isLoaded = false;

  /// Whether its values were read.
  bool isKnown = false;

  /// The length its list gives, in seconds, if it has one that does.
  double? listed;

  /// Whether it had a length by then that mpv hadn't read yet.
  bool saysLength = false;

  /// Whether its picture is there.
  bool isUp = false;

  /// Whether so much of it has been there that mpv could begin.
  bool hasFirstBuffer = false;

  /// When mpv was told to drop what it holds and to seek. Until it begins with
  /// that it has no time of its own, and says the place of the seek before.
  int droppedAt = 0;

  /// The moment of that, in microseconds.
  int droppedOn = 0;
  int soughtAt = 0;
  int restartedAt = 0;

  /// The later of the last two.
  int movedAt = 0;

  /// Whether the film was sent to another place while this file was there, or
  /// this file goes on where one before it was.
  bool hasMoved = false;

  /// How it ended, if it did by itself.
  MpvEndFile? end;
}

/// The way to a place the viewer asked for: mpv answers, begins, and lands.
final class _Seek {
  /// In microseconds.
  int? answeredAt;
  bool hasBegun = false;

  /// From then on a look shows where the film is: the number of what ended it.
  int? overAt;
}
