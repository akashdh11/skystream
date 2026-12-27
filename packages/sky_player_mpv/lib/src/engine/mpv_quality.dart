import 'dart:math';
import 'dart:ui' show Size;

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show BufferBudget;

import 'line_speed.dart';
import 'start_pace.dart';

/// One quality of an HLS or DASH stream.
@immutable
final class Quality {
  const Quality({
    required this.id,
    this.bitrate,
    this.width,
    this.height,
    this.server,
  });

  /// The track's id, like `v:2`.
  final String id;

  /// Bits a second, as far as the stream says. It can be missing, or nonsense.
  final int? bitrate;

  final int? width;
  final int? height;

  /// The number of the server that has it. Null if nobody knows.
  final int? server;

  /// Whether nobody misses anything when this fills a [screen]: a picture with 80
  /// percent of the pixels it takes there, each way, looks as sharp as one with
  /// all of them.
  ///
  /// A screen that stands on its side counts as one that lies: it may be turned
  /// while the film plays.
  bool covers(Size screen) {
    final height = this.height ?? 0;
    if (height <= 0) return false;
    final width = switch (this.width) {
      final width? when width > 0 => width,
      _ => height * 16 / 9,
    };
    final larger = min(
      screen.longestSide / width,
      screen.shortestSide / height,
    );
    return larger * 0.8 < 1.001;
  }
}

/// Another quality is to play from now on.
@immutable
final class QualityChange {
  const QualityChange(
    this.id, {
    this.reopen = false,
    this.isForEdge = false,
    this.isBeforePicture = false,
    this.leaves,
  });

  final String id;

  /// Whether the stream has to be opened again for it. [AutoQuality.open] then
  /// asks for this quality.
  final bool reopen;

  /// Whether it brings the viewer to the edge of a live stream. It is off once
  /// they go somewhere else.
  final bool isForEdge;

  /// Whether the film's first picture still waits.
  final bool isBeforePicture;

  /// The number of the server that is lost, if that is why. What plays beside the
  /// picture has to leave it, too.
  final int? leaves;
}

/// What the viewer sees.
enum PictureState {
  plays,

  /// It stands until more is loaded: at the start, after a seek, in a stall.
  waits,

  /// The viewer has paused it.
  paused,
}

/// Automatic quality: which quality of an HLS or DASH stream plays.
///
/// mpv takes one when it opens the stream and stays with it. Every change has its
/// price: what is loaded goes, and the picture waits for the new quality. So this
/// goes down only when the picture is about to stop, or keeps stopping. It goes
/// up at once only where the line is so fast that nobody sees it, and otherwise
/// waits until the viewer seeks or pauses.
///
/// The first film of all opens on a guess of the line. It goes up once soon after
/// its beginning, where the line has shown by then that it is so fast.
///
/// Our own mpv plays the old quality until the new one is there ([goesUnseen]).
/// Then there is nothing to hide, and a film goes up as soon as it has ten seconds
/// ahead and the line carries a better one.
///
/// A live stream goes up once at most, as it plays: a change there passes over
/// seconds of it, or opens it again. But a channel can run for hours, and began
/// in a quality for the line of that minute.
///
/// Before the first picture there is little to lose. So there it goes down as soon
/// as it shows that the picture would be long in coming.
///
/// There is one for each `open` of the app; it stays through every reopen. Time
/// comes in with each call, in microseconds. A [QualityChange] that comes out is
/// to be made at once, null means that all stays as it is.
final class AutoQuality {
  /// [maxHeight] is the tallest picture it may take.
  AutoQuality({this.maxHeight, LineSpeed? line})
    : _line = line ?? LineSpeed.shared,
      _gauge = LineGauge(line ?? LineSpeed.shared);

  final int? maxHeight;
  static const _anyHeight = 1 << 31;

  final LineSpeed _line;
  final LineGauge _gauge;

  /// How fast the film plays. At double speed a quality needs twice the line.
  double speed = 1;

  /// Whether another quality comes without a stop, and what is loaded of the old
  /// one isn't lost before. Never on a live stream.
  bool goesUnseen = false;

  static const _second = 1000000;

  /// All qualities, the lowest first. Empty if there is nothing to choose.
  List<_Rung> _all = const [];

  /// Those that are not too tall, or the lowest if all are.
  List<_Rung> _suited = const [];

  /// Those it may choose. Of two that need the same only the first, since a stream
  /// lists its spare server last, and none of a server that is lost.
  List<_Rung> _allowed = const [];

  /// The servers that are lost, and since when. One that has been so for long
  /// enough counts as there again, and longer each time: only a try can tell.
  final Map<int, int> _lostAt = {};

  /// How often each was lost since the stream was opened.
  final Map<int, int> _losses = {};

  /// Whether the film left what the viewer picked, since its server was lost.
  bool _hasLeftPick = false;

  /// Whether the stream is open, and there is something to choose. Until then
  /// mpv still tells of the one before.
  bool _hasChoice = false;
  bool _isDash = false;
  bool _isLive = false;

  /// Whether each part of a live stream shows how fast the line is. On DASH the
  /// reader rests too often for that, and picture and sound have parts of their
  /// own. Then only the beginning shows it, and that among much else that loads.
  bool get _partsTell => !_isDash && _isInOneList;
  bool _isInOneList = true;

  /// Whether the rest of the film is loaded.
  bool _isDone = false;

  String? _playing;
  String? _picked;

  /// The quality that the stream is opened again for.
  String? _aim;

  /// No step down before this: after an open or a seek the buffer is low
  /// anyway.
  int _quietUntil = 0;
  int? _lastDown;
  int? _lastUp;

  /// Whether the line was only a guess when the film was first opened, and it has
  /// not gone up for that yet. Null before the first [open].
  bool? _onGuess;

  /// When it went up for that, and until when a seek holds it back.
  int? _lastEarly;
  int _noEarlyUntil = 0;

  /// What it would need after that step, and since when the line has shown no
  /// more: the one step should lead all the way.
  int _early = 0;
  int _earlySince = 0;

  int? _slowSince;
  int? _healthySince;
  int? _playsSince;
  int? _lastRest;

  /// How the film comes before its first picture. Null from then on, and once the
  /// quality has gone down for it.
  StartPace? _pace;

  bool _hasPlayed = false;
  int? _waitsSince;
  bool _isCounted = false;
  int? _lastStall;
  int? _stallBefore;

  /// A wait that begins before this is for another track, and no stall.
  int _changesUntil = 0;

  /// Whether the viewer has sought or paused since they were last at the live
  /// edge. Else only the line can have left them behind it.
  bool _hasLeftEdge = false;

  /// Whether to open the stream again would take the viewer away from a place
  /// they chose. Only mpv's memory holds what lies behind the edge of live DASH.
  bool _isBehind = false;

  /// This live stream's step up. One is all it may take.
  QualityChange? _step;

  /// Since when the line carries a better quality of it. A line that gets faster
  /// shows that little by little, and the one step should lead all the way.
  int? _betterSince;

  /// Since when somebody has looked more often for it.
  int? _closerSince;

  /// How many pictures mpv had dropped at the last look, and how many of them
  /// this computer has lost in this stream. The first ten seconds of a quality
  /// don't count: some always go while sound and picture find together.
  int? _dropped;
  int _lost = 0;

  /// With so many lost, a live stream doesn't go up any more.
  static const _tooManyLost = 10;

  /// What a quality needs that kept stopping though the line should carry it.
  /// Neither it nor a better one is tried again in this film.
  int? _tooMuch;

  /// The stream is about to open, or to open again, [at] this place in the film.
  /// Returns the `hls-bitrate` for it: mpv takes the best quality that needs no
  /// more.
  int open(int now, {required Duration at}) {
    _onGuess ??= !_line.isKnown;
    _hasChoice = _isBehind = false;
    _lostAt.clear();
    _losses.clear();
    _hasLeftPick = false;
    _hasLeftEdge = at > Duration.zero;
    _startAfresh(now);
    _pace = StartPace();
    _gauge.restart(now, opens: true, crowded: at == Duration.zero);
    if (_all.isEmpty) return _fitting;
    return (_find(_aim) ?? _find(_picked) ?? _best).needs;
  }

  /// The stream is open and has these qualities; mpv took [playing]. A change is
  /// to be made before the first picture.
  ///
  /// None is larger than the smallest that covers each of the [screens]: the
  /// viewer may take the window from one to another. Where none covers them, or
  /// nobody knows of a screen, they set no limit.
  QualityChange? opened(
    List<Quality> qualities, {
    required String? playing,
    required bool isDash,
    Iterable<Size> screens = const [],
  }) {
    if (isDash) _gauge.alone();
    _isDash = isDash;
    _all = _inOrder(qualities);
    _hasChoice = _all.isNotEmpty;
    final enough = [
      if (screens.isNotEmpty)
        for (final quality in qualities)
          if (screens.every(quality.covers)) quality.height!,
    ].minOrNull;
    final tallest = min(maxHeight ?? _anyHeight, enough ?? _anyHeight);
    _suited = [
      for (final quality in _all)
        if ((quality.height ?? 0) <= tallest) quality,
    ];
    if (_suited.isEmpty) {
      _suited = _all.where((it) => it.needs == _all.first.needs).toList();
    }
    _allow();
    if (!_hasChoice || playing == null) return null;
    final aim = _find(_aim);
    final to = aim ?? (_picked == null ? _best : _find(_picked));
    final from = _find(playing);
    _aim = null;
    if (to == null || to.id == playing) return null;
    // Which server it is on counts only where one was lost.
    final isAsGood = to.needs == from?.needs;
    if (isAsGood && (aim == null || to.server == from?.server)) return null;
    return QualityChange(to.id);
  }

  void _allow() {
    List<_Rung> those(Iterable<_Rung> qualities) {
      final found = <_Rung>[];
      for (final quality in qualities) {
        if (quality.needs != found.lastOrNull?.needs) found.add(quality);
      }
      return found;
    }

    bool isThere(_Rung quality) => !_lostAt.containsKey(quality.server);
    _allowed = those(_suited.where(isThere));
    if (_allowed.isEmpty) _allowed = _all.where(isThere).take(1).toList();
    if (_allowed.isEmpty) _allowed = those(_suited);
  }

  /// How it goes, about four times a second. The first picture comes once the film
  /// is loaded up to [awaited]. Null as long as nobody knows, and for what may be
  /// live: a line can't be told by that. [dropped] is how many pictures mpv has
  /// dropped so far. [isInOneList] unless an HLS stream has the sound or the
  /// subtitle that plays in a list of its own. [budget] is what mpv may hold.
  QualityChange? tick(
    int now, {
    required String? playing,
    required PictureState picture,
    required BufferState buffer,
    required bool isLive,
    BufferBudget? budget,
    bool isAtEdge = true,
    bool isInOneList = true,
    Duration? awaited,
    int? dropped,
  }) {
    if (!_hasChoice) return null;
    _playing = playing;
    _isLive = isLive;
    _isInOneList = isInOneList;
    _countLost(now, dropped);
    if (picture == PictureState.paused) {
      _hasLeftEdge = true;
    } else if (picture == PictureState.plays && isAtEdge) {
      _hasLeftEdge = false;
    }
    // Who has just paused is still near the edge, but wants to go on from there.
    _isBehind =
        isLive &&
        _isDash &&
        _hasLeftEdge &&
        (!isAtEdge || picture == PictureState.paused);
    _isDone = buffer.loading == Loading.done;
    final came = _gauge.tick(
      now,
      buffer,
      isLive: isLive,
      waits: picture == PictureState.waits,
      edgeTells: _partsTell,
    );
    final runs = buffer.loading == Loading.runs;
    final loads = runs && !_gauge.isDown(now);
    _countStalls(now, picture, loads: loads, came: came);
    final current = _current;
    if (picture != PictureState.waits) _pace = null;
    if (current == null) return null;
    _pace?.look(now, buffer);
    if (buffer.ahead > _most) _most = buffer.ahead;
    _room = isLive || budget == null ? null : _roomOf(budget, current);
    if (_downAtStart(now, current, awaited) case final change?) {
      return change;
    }

    final isSlow =
        loads &&
        buffer.ahead < _orShare(.5, const Duration(seconds: 4)) &&
        (_carries < current.needs || _gauge.fallsBehind);
    _slowSince = isSlow ? _slowSince ?? now : null;

    // A small buffer never holds ten seconds, but its reader rests once it has
    // all it may hold. At the edge of a live stream neither ever happens: there
    // it is enough that it plays on.
    if (!runs) _lastRest = now;
    final isHealthy = isLive
        ? picture == PictureState.plays && !_hasLeftEdge && !_gauge.fallsBehind
        : picture != PictureState.waits &&
              (buffer.ahead >= _orShare(.8, const Duration(seconds: 10)) ||
                  _within(20, now, _lastRest));
    _healthySince = isHealthy ? _healthySince ?? now : null;
    if (!isHealthy) _betterSince = null;
    if (picture == PictureState.plays) {
      _playsSince ??= now;
    } else {
      _playsSince = null;
    }

    _forgive(now);
    return _back(now, current) ??
        _down(now, current) ??
        _up(now, current, unseen: picture == PictureState.paused) ??
        _upEarly(
          now,
          current,
          isFilm: !isLive && awaited != null,
          ahead: buffer.ahead,
        );
  }

  /// A server that was lost for a minute may be there again.
  void _forgive(int now) {
    if (_lostAt.isEmpty) return;
    final before = _lostAt.length;
    _lostAt.removeWhere(
      (server, at) => !_within(60 << min(_losses[server]! - 1, 5), now, at),
    );
    if (_lostAt.length < before) _allow();
  }

  /// Back to what the viewer picked, once its server may be there again. Nobody
  /// sees it. Where they would, it waits for the next seek.
  QualityChange? _back(int now, _Rung current, {bool seeks = false}) {
    if (!_hasLeftPick || _isDone || _isLive) return null;
    final to = _find(_picked);
    if (to == null || _lostAt.containsKey(to.server)) return null;
    final isHealthy = _healthySince != null && !_within(5, now, _healthySince);
    if (!seeks && !(goesUnseen && isHealthy)) return null;
    _hasLeftPick = false;
    return to.id == current.id ? null : _change(now, to);
  }

  /// The most of a film that mpv ever has ahead with a [budget], in this quality.
  /// Of its bytes some are for what has played.
  static Duration _roomOf(BufferBudget budget, _Rung current) {
    final bits = budget.maxBytes * 8 * 2 / 3;
    final fits = Duration(
      microseconds: (bits / max(1, current.needs) * _second).round(),
    );
    // What is on disk takes none of them.
    return budget.diskCacheBytes > 0 || budget.maxBuffer < fits
        ? budget.maxBuffer
        : fits;
  }

  /// See [_roomOf]. Null if nobody knows.
  Duration? _room;

  /// The most there was since the last change or seek. A stream says what its
  /// largest parts need, so there can be room for more than that tells.
  Duration _most = Duration.zero;

  /// So many seconds ahead, or this [share] of all that there is room for: with a
  /// small budget more never comes.
  Duration _orShare(double share, Duration seconds) {
    var room = _room;
    if (room == null) return seconds;
    if (room < _most) room = _most;
    return room * share < seconds ? room * share : seconds;
  }

  /// The viewer seeks, and doesn't wonder at a short wait: a better quality comes
  /// now. To be asked before the seek is sent.
  QualityChange? seeking(int now) {
    _hasLeftEdge = true;
    _aim = null;
    _noEarlyUntil = now + 10 * _second;
    final current = _current;
    final change = current == null
        ? null
        : _back(now, current, seeks: true) ?? _up(now, current, unseen: true);
    if (change == null) _startAfresh(now);
    return change;
  }

  /// The server that the picture comes from is lost. The film goes on with the
  /// same quality from another one, or with the next one below it. Null if there
  /// is no other: it waits.
  ///
  /// It leaves what the viewer picked for that, and comes back to it. Nothing comes
  /// from this server for a minute, unless all others are lost, too. One of which
  /// that has been a while may be back.
  QualityChange? serverLost(int now) {
    final current = _current;
    final server = current?.server;
    if (current == null || server == null) return null;
    final others = {
      for (final quality in _all)
        if (quality.server case final other? when other != server)
          if (!isGone(other, now)) other,
    };
    if (others.isEmpty) return null;
    _lostAt.removeWhere((other, _) => others.contains(other));
    lose(server, now);
    final those = _picked == null
        ? _allowed
        : _all.where((it) => !_lostAt.containsKey(it.server)).toList();
    final to = those.lastWhere(
      (quality) => quality.needs <= current.needs,
      orElse: () => those.first,
    );
    _hasLeftPick = _picked != null;
    return _change(now, to, leaves: server);
  }

  /// The film leaves [server], maybe with its sound alone.
  void lose(int server, int now) {
    _lostAt[server] = now;
    _losses.update(server, (times) => times + 1, ifAbsent: () => 1);
    _allow();
  }

  /// Whether [server] was lost so lately that it is no use to ask it again.
  bool isGone(int server, int now) => _within(15, now, _lostAt[server]);

  /// Whether to look at what comes in more often than [tick] does, and to
  /// [measure] it. A channel has one step up, and that goes as far as its line is
  /// known to carry. But its parts can be there within one look, and then the
  /// line seems no faster than one part a look. A minute and a half of every ten:
  /// a channel can run for hours, and its line can get better.
  bool wantsCloserLooks(int now) {
    final current = _current;
    final since = now - (_closerSince ?? now);
    return current != null &&
        _isLive &&
        _partsTell &&
        _step == null &&
        _lost < _tooManyLost &&
        _healthySince != null &&
        _picked == null &&
        _gauge.wasQuick &&
        _allowed.last.needs > current.needs &&
        since % (600 * _second) < 90 * _second;
  }

  /// What a closer look shows, while the channel plays.
  void measure(int now, BufferState buffer) {
    if (!wantsCloserLooks(now)) return;
    _closerSince ??= now;
    _gauge.tick(now, buffer, isLive: true, waits: false);
  }

  /// [change] is not made after all: the viewer has gone somewhere else first.
  void calledOff(QualityChange change) {
    if (identical(change, _step)) _step = null;
  }

  /// Whether a better quality may come yet. A pause hides the change, as soon as
  /// the buffer has proved itself: so it has to be told of that, too, though
  /// nothing moves.
  bool mayGoUp(int now) {
    final current = _current;
    return current != null &&
        !_isLive &&
        !_isSettled(now) &&
        _best.needs > current.needs;
  }

  /// Another track is to play from now on, be it a sound. mpv waits for that one,
  /// however fast the line is.
  void changing(int now) => _changesUntil = now + 2 * _second;

  /// The viewer picked a quality. It stays through stalls and reopens, until
  /// [automatic].
  void picked(String id) {
    _picked = _playing = id;
    _hasLeftPick = false;
    _aim = null;
  }

  /// The viewer leaves the choice to it, maybe again. The best quality comes at
  /// once, also on a live stream: they have asked for it.
  QualityChange? automatic(int now) {
    _picked = null;
    _hasLeftPick = false;
    final current = _current;
    if (current == null || _best.needs == current.needs || _isBehind) {
      return null;
    }
    return _change(now, _best);
  }

  /// Whether nothing is to change. No quality helps against a line that is down,
  /// and what is loaded would be lost.
  bool _isSettled(int now) => _picked != null || _isDone || _gauge.isDown(now);

  /// The first picture would be long in coming, and comes sooner in a quality
  /// that the line carries. Once for each open.
  QualityChange? _downAtStart(int now, _Rung current, Duration? awaited) {
    final pace = _pace;
    if (pace == null || awaited == null) return null;
    final line = _isSettled(now) ? null : pace.tooSlowFor(speed);
    if (line == null) return null;
    final to = _bestOn(line / speed);
    if (to.needs >= current.needs) return null;
    final share = to.needs / current.needs;
    if (!pace.isWorth(share, awaited: awaited)) return null;
    _pace = null;
    _lastDown = now;
    _line.fell(line);
    _change(now, to);
    return QualityChange(to.id, isBeforePicture: true);
  }

  QualityChange? _down(int now, _Rung current) {
    if (_isSettled(now) || _isBehind) return null;
    if (now < _quietUntil || _within(30, now, _lastDown)) return null;
    final isSlow = _slowSince != null && !_within(5, now, _slowSince);
    final keepsStopping = _within(60, now, _stallBefore);
    if (!isSlow && !keepsStopping) return null;
    if (current.needs <= _allowed.first.needs) return null;
    var to = _best;
    if (to.needs >= current.needs) {
      // The line should carry it, and yet the picture keeps stopping.
      to = _allowed.lastWhere((quality) => quality.needs < current.needs);
      if (!_gauge.isCrowded) _tooMuch = current.needs;
    }
    _lastDown = now;
    return _change(now, to);
  }

  /// [unseen] if the viewer won't notice that the picture waits. Otherwise the
  /// line has to be four times as fast as the new quality needs. A channel's step
  /// is its only one, so there it has to be that fast most of the time, and a few
  /// good seconds don't count. On live DASH only the beginning shows the line, it
  /// never seems as fast as it is, and twice is enough.
  QualityChange? _up(int now, _Rung current, {required bool unseen}) {
    if (_isSettled(now)) return null;
    // A seek or a pause on a live stream leads away from its edge, and a change
    // would take the viewer back there. Whom the line has left behind it doesn't
    // mind.
    if (_isLive && (unseen || _hasLeftEdge || _step != null)) return null;
    if (_isLive && _lost >= _tooManyLost) return null;
    if (goesUnseen && !_isLive) return _upUnseen(now, current);
    if (_healthySince == null || _within(30, now, _healthySince)) return null;
    if (_within(120, now, _lastUp)) return null;
    // A seek or a pause may bring the rest of the way soon after it.
    if (!unseen && _within(120, now, _lastEarly)) return null;
    var to = _best;
    if (!unseen) {
      final times = _isLive && _isDash ? 2 : 4;
      final carries = _isLive && !_isDash
          ? min(_carries, _gauge.usualLoad(now) / speed)
          : _carries;
      to = _allowed.lastWhere(
        (quality) =>
            quality.needs <= to.needs && quality.needs * times <= carries,
        orElse: () => current,
      );
    }
    if (to.needs <= current.needs) {
      _betterSince = null;
      return null;
    }
    if (_isLive) {
      final since = _betterSince ??= now;
      if (_within(30, now, since)) return null;
    }
    _lastUp = now;
    final change = _change(now, to);
    if (_isLive) _step = change;
    return change;
  }

  /// Nobody sees the change, so it needs no line of four times. But the seconds
  /// that are loaded of the old quality come again, so it doesn't change for every
  /// better second of the line, nor soon after it had to go down.
  QualityChange? _upUnseen(int now, _Rung current) {
    if (_healthySince == null || _within(5, now, _healthySince)) return null;
    if (_within(30, now, _lastUp) || _within(60, now, _lastDown)) return null;
    final to = _best;
    if (to.needs <= current.needs) return null;
    _lastUp = now;
    return _change(now, to);
  }

  /// The film opened on a guess of the line, and what has come since shows how
  /// fast that is. So it goes up as soon as it has played for three seconds over a
  /// healthy buffer. Everybody sees this change, so the line has to be four times
  /// as fast, and there is only one.
  ///
  /// If nobody does, one second is enough, and a line that carries it. In the
  /// seven seconds that are loaded, such a line brings a part of the better one,
  /// and what that needs behind it. If the line turns out to be faster still, the
  /// film goes up again as any other.
  QualityChange? _upEarly(
    int now,
    _Rung current, {
    required bool isFilm,
    required Duration ahead,
  }) {
    final line = _line.measuredFor(goesUnseen ? 2 : 3);
    if (!isFilm || _onGuess != true || line == null) return null;
    if (_isSettled(now) || _lastDown != null || now < _noEarlyUntil) {
      return null;
    }
    final isSound = goesUnseen
        ? _playsSince != null &&
              !_within(1, now, _playsSince) &&
              (ahead >= _orShare(.8, const Duration(seconds: 7)) ||
                  _within(20, now, _lastRest))
        : _healthySince != null && !_within(3, now, _healthySince);
    if (!isSound) return null;
    final carries = line / speed;
    final best = _bestOn(carries);
    final to = goesUnseen
        ? best
        : _allowed.lastWhere(
            (quality) =>
                quality.needs <= best.needs && quality.needs * 4 <= carries,
            orElse: () => current,
          );
    if (to.needs <= current.needs) return null;
    if (to.needs != _early) {
      _early = to.needs;
      _earlySince = now;
    }
    if (!goesUnseen && to != _allowed.last && _within(2, now, _earlySince)) {
      return null;
    }
    _onGuess = false;
    _lastEarly = now;
    if (goesUnseen) _lastUp = now;
    _line.carried(line);
    return _change(now, to);
  }

  QualityChange _change(int now, _Rung to, {int? leaves}) {
    _startAfresh(now);
    _lastStall = _stallBefore = null;
    _gauge.restart(now);
    // A live DASH stream ends soon after a change.
    final reopen = _isLive && _isDash;
    if (reopen) _aim = to.id;
    final goesUp = to.needs > (_current?.needs ?? to.needs);
    _playing = to.id;
    return QualityChange(
      to.id,
      reopen: reopen,
      isForEdge: reopen || _isLive && goesUp,
      leaves: leaves,
    );
  }

  /// The buffer begins anew, and the picture waits for it without a stall.
  void _startAfresh(int now) {
    _quietUntil = now + 10 * _second;
    _healthySince = _betterSince = _lastRest = _waitsSince = null;
    _most = Duration.zero;
    _hasPlayed = false;
    _pace?.restart();
  }

  void _countLost(int now, int? dropped) {
    final before = _dropped;
    _dropped = dropped ?? before;
    if (dropped == null || before == null || now < _quietUntil) return;
    // mpv counts anew with each file.
    _lost += max(0, dropped - before);
  }

  /// A stall counts when it is over, or when more comes after two seconds: then
  /// the line is slow and not down. From ten seconds on it counts again.
  void _countStalls(
    int now,
    PictureState picture, {
    required bool loads,
    required bool came,
  }) {
    if (picture == PictureState.waits && loads) {
      if (_hasPlayed && now >= _changesUntil) {
        _waitsSince = now;
        _isCounted = false;
      }
      _hasPlayed = false;
      if (_waitsSince == null || !came) return;
      if (!_isCounted && !_within(2, now, _waitsSince)) _countStall(now);
      if (!_within(10, now, _waitsSince)) _countStall(now);
      return;
    }
    _hasPlayed = picture == PictureState.plays;
    if (_hasPlayed && _waitsSince != null && !_isCounted) _countStall(now);
    _waitsSince = null;
  }

  void _countStall(int now) {
    _isCounted = true;
    _stallBefore = _lastStall;
    _lastStall = now;
  }

  /// What the line carries for a second of the film.
  double get _carries => _line.bitsPerSecond / speed;

  /// What a quality may need at most.
  int get _fitting => _fittingOn(_carries);

  int _fittingOn(double carries) {
    final most = (carries * 0.7).floor();
    final tooMuch = _tooMuch;
    return tooMuch == null ? most : min(most, tooMuch - 1);
  }

  _Rung get _best => _bestOn(_carries);

  _Rung _bestOn(double carries) => _allowed.lastWhere(
    (quality) => quality.needs <= _fittingOn(carries),
    orElse: () => _allowed.first,
  );

  /// What plays, or null while there is nothing to change.
  _Rung? get _current => _hasChoice ? _find(_playing) : null;

  _Rung? _find(String? id) {
    for (final quality in _all) {
      if (quality.id == id) return quality;
    }
    return null;
  }

  static bool _within(int seconds, int now, int? at) =>
      at != null && now - at < seconds * _second;

  static List<_Rung> _inOrder(List<Quality> qualities) {
    bool differ(int? Function(Quality) by) =>
        qualities.every((quality) => (by(quality) ?? 0) > 0) &&
        qualities.map(by).toSet().length > 1;
    final hasBitrates = differ((quality) => quality.bitrate);
    final hasHeights = differ((quality) => quality.height);
    if (!hasBitrates && !hasHeights) {
      // One quality on two servers is a choice, too, once one of them is lost.
      final servers = {for (final quality in qualities) quality.server};
      if (servers.length < 2) return const [];
    }
    final inOrder = [
      for (final Quality(:id, :bitrate, :height, :server) in qualities)
        (
          id: id,
          // About what H.264 needs for a height: 5.8 Mbit/s for 1080.
          needs: hasBitrates
              ? bitrate!
              : hasHeights
              ? 5 * height! * height
              : 1,
          height: height,
          server: server,
        ),
    ];
    mergeSort(inOrder, compare: (a, b) => a.needs.compareTo(b.needs));
    return inOrder;
  }
}

/// A quality, and the bits a second it needs.
typedef _Rung = ({String id, int needs, int? height, int? server});
