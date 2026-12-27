import 'dart:async' show Timer, unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/features/party/domain/party_follow.dart';
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_room.dart';

/// Why a press of the viewer did nothing.
enum PartyRefusal {
  /// Only the host may pause, and go on.
  pause,

  /// Only the host may jump.
  jump,

  /// Only the host may pick what plays.
  episode,

  /// The server takes no other film today.
  film,
}

/// Keeps the film in the player with its party, for as long as it holds it: it
/// brings the film to where the party is, tells the room how it goes here, and asks
/// the room for what the viewer does.
///
/// It looks twice a second and at each word of the room, and only while a party runs
/// and the player is up.
///
/// **The host's film leads.** Where it falls behind, the party's place is set by it.
/// Each hiccup of the host's would end in a jump of their own film else.
final class PartyDriver implements FilmHolder {
  PartyDriver({
    required this.line,
    required this.film,
    required this.media,
    required this.onRefused,
    required this.onEpisode,
    required this.onStopped,
    bool isShown = true,
  }) : _isShown = isShown {
    _hold = film.hold(this);
    film.pace.addListener(look);
    _looks = Timer.periodic(every, (_) => look());
    look();
  }

  final PartyLine line;
  final RunningFilm film;

  /// Which [PartyRoom.media] the film is. While the room has another, the film is
  /// left alone.
  int media;

  final void Function(PartyRefusal why) onRefused;

  /// The viewer picked another episode for everybody, or this one is over and the
  /// next begins. It comes back from the room, and begins here with the others
  /// ([playEpisode]).
  final void Function(EpisodeAct act) onEpisode;

  /// The device itself has stopped the film, or it plays again ([_noteStop]).
  final void Function({required bool isStopped}) onStopped;

  static const Duration every = Duration(milliseconds: 500);

  /// How long a film may stand for want of data before the others wait for it.
  static const Duration patience = Duration(seconds: 4);

  /// How far apart two words of the same kind are at least, where the room doesn't
  /// answer.
  static const Duration sayAgain = Duration(seconds: 3);

  /// While the viewer's own press is on its way, the room still says how it was.
  static const Duration hush = Duration(milliseconds: 700);

  late final FilmHold _hold;
  late final Timer _looks;
  final Stopwatch _watch = clock.stopwatch()..start();
  final PartyFollow _follow = PartyFollow();

  bool _isShown;
  double _rate = 1;
  Duration? _loadingSince;
  bool _hasSaidWait = false;
  Duration? _saidReady, _saidNone, _setClock, _askedForHost, _hushedAt;

  /// Whether the film has played since it last stood.
  bool _hasRun = false;

  /// Whether it has yet to be looked at beside the party.
  bool _isNew = true;

  /// When the party or the viewer last had it stand here.
  Duration? _heldAt;

  /// Since when it stands by the device's own doing, and whether that was told.
  Duration? _stoppedAt;
  bool _hasToldStop = false;

  /// The others went on without this film, and it isn't with them again yet: until
  /// then a host's doesn't lead either, or all would go back to where it stood.
  bool _isBehind = false;

  /// The film is the viewer's own again.
  void letGo() {
    _looks.cancel();
    film.pace.removeListener(look);
    _hold.letGo();
  }

  /// The app is seen again, or no more: until then the film is left alone. Whoever
  /// has this tells the room.
  set isShown(bool isShown) {
    if (_isShown == isShown) return;
    _isShown = isShown;
    _isBehind = true;
    if (isShown) look();
  }

  /// The film goes on to [episode], as the party has.
  void playEpisode(EpisodeAct act, int media, {required PartyRoom room}) {
    startAnew(media);
    _hold.playEpisode(
      act.episode,
      at: room.placeAt(line.serverNow ?? room.at),
      isPaused: !room.plays || _stoppedAt != null,
    );
  }

  /// The film is another now: what was said of the last one says nothing.
  void startAnew(int media) {
    this.media = media;
    _follow.startAnew();
    _nudge(1);
    _loadingSince = _saidReady = _saidNone = _setClock = null;
    _unsaid = null;
    _hasSaidWait = _isBehind = false;
  }

  bool _isSince(Duration? then, Duration atLeast) =>
      then == null || _watch.elapsed - then >= atLeast;

  void _nudge(double rate) {
    if (_rate == rate) return;
    _hold.nudge(_rate = rate);
  }

  // -- Keeping step -------------------------------------------------------------

  /// Whether it is looking: what it does to the film tells of itself at once.
  bool _isLooking = false;

  void look() {
    if (_isLooking) return;
    _isLooking = true;
    _look();
    _isLooking = false;
  }

  void _look() {
    _noteStop(film.pace.value);
    line.minds();
    final room = line.now.room;
    final now = line.serverNow;
    if (room == null || room.media != media || !_isShown) return;
    // Nobody knows here what the others do now: it is the viewer's film until then.
    if (line.now.link != PartyLink.there) return _nudge(1);
    if (_unsaid case final plays?) {
      if (!room.mayPause) {
        _unsaid = null;
      } else {
        if (room.plays && !plays) line.tellOfPause();
        _press(plays: plays, at: film.place);
        // Until it is said, the room doesn't know better.
        if (_unsaid != null) return;
      }
    }
    if (now == null || _stoppedAt != null) return;
    final pace = film.pace.value;
    final me = room.me;
    if (pace.stage == FilmStage.failed) {
      if (!(me?.hasNone ?? false) && _isSince(_saidNone, sayAgain)) {
        _saidNone = _watch.elapsed;
        line.none();
      }
      return;
    }
    final isLoading =
        pace.stage == FilmStage.loading ||
        pace.stage == FilmStage.ready && pace.plays && !pace.isMoving;
    _tellOfLoading(room, me, isLoading: isLoading);
    if (!_isSince(_hushedAt, hush)) return;

    // By the engine's own clock: the pace says nothing of a nudge, and is told anew
    // only once it is some way off.
    final place = film.place;
    final party = room.placeAt(now);
    if (_isNew) {
      _isNew = false;
      // Without a picture yet it would open where this viewer had left it, show that
      // for a moment, and have loaded it for nothing.
      if (isLoading && film.now.value.length == Duration.zero) {
        return unawaited(_hold.jumpTo(party));
      }
    }
    if (_leads(room, me, pace, place, party, now, isLoading: isLoading)) return;
    final step = _follow.step(
      PartyFilm(
        place: place,
        isPlaying: pace.plays,
        isLoading: isLoading,
        hasEnded: pace.stage == FilmStage.ended,
        rate: _rate,
      ),
      place: party,
      // It is loaded, and about to say so: it needn't stand until the room has
      // heard it.
      runs:
          room.runs ||
          room.plays &&
              !isLoading &&
              room.waitedFor.every((it) => it.id == room.you),
      now: _watch.elapsed,
    );
    if (step.rate case final rate?) _nudge(rate);
    if (step.goTo case final to?) unawaited(_hold.jumpTo(to));
    switch (step.play) {
      case true:
        _play();
      case false:
        _pause(isWait: room.plays);
      // It stands already, and now for another reason.
      case null
          when !pace.plays &&
              pace.stage == FilmStage.ready &&
              (_isWait ?? false) != room.plays:
        _pause(isWait: room.plays);
      case null:
    }

    // It shows a picture, and is near enough to go on with the others.
    final isThere =
        !isLoading &&
        step.goTo == null &&
        (place - party).abs() <= PartyFollow.far;
    if (isThere &&
        me != null &&
        (!me.isReady || me.isWaitedFor) &&
        _isSince(_saidReady, sayAgain)) {
      _saidReady = _watch.elapsed;
      line.ready();
    }
  }

  void _play() {
    _heldAt = null;
    _isWait = null;
    _hold.play();
  }

  /// Whether it was told last to stand until the others are there. Null where it
  /// doesn't stand by the party's word.
  bool? _isWait;

  /// Whether the party has it stand: somebody has paused, or is waited for.
  bool get hasItStand => _isWait != null;

  void _pause({required bool isWait}) {
    _heldAt = _watch.elapsed;
    _hold.pause(isWait: _isWait = isWait);
  }

  /// A film can stand though nobody here has asked for it: somebody calls, the
  /// headphones were pulled out, another app plays, the viewer's own sleep timer has
  /// run out. Then nothing but the device or the viewer starts it again: it would be
  /// heard by everybody around, or in the middle of a call. The others go on
  /// meanwhile, and it is with them again once it plays.
  void _noteStop(FilmPace pace) {
    if (pace.plays) {
      _hasRun = true;
      _stoppedAt = null;
      if (_hasToldStop) onStopped(isStopped: _hasToldStop = false);
      return;
    }
    if (pace.stage == FilmStage.ready && _hasRun) {
      _hasRun = false;
      if (_isSince(_heldAt, _obeys)) {
        _stoppedAt = _watch.elapsed;
        _isBehind = true;
      }
    }
    // A press on the headphones stops the film first, and says a moment later that
    // it was the viewer.
    if (_stoppedAt case final at? when !_hasToldStop && _isSince(at, _names)) {
      _nudge(1);
      onStopped(isStopped: _hasToldStop = true);
    }
  }

  /// How long an engine may take to stand after it was told to, and how long the
  /// device to say who has stopped the film.
  static const Duration _obeys = Duration(seconds: 2);
  static const Duration _names = Duration(seconds: 1);

  /// After [patience] the others wait, once for each time it stands.
  void _tellOfLoading(
    PartyRoom room,
    PartyMember? me, {
    required bool isLoading,
  }) {
    if (!isLoading) {
      _loadingSince = null;
      _hasSaidWait = false;
      return;
    }
    final since = _loadingSince ??= _watch.elapsed;
    if (_hasSaidWait || me == null || !me.isReady || me.isWaitedFor) return;
    if (!room.plays || _watch.elapsed - since < patience) return;
    _hasSaidWait = true;
    // What was said before this doesn't count for the time after it.
    _saidReady = null;
    line.wait();
  }

  /// Whether this is the host's film, which the party goes by.
  bool _leads(
    PartyRoom room,
    PartyMember? me,
    FilmPace pace,
    Duration place,
    Duration party,
    int now, {
    required bool isLoading,
  }) {
    if (!room.isHost ||
        !room.runs ||
        !(me?.isReady ?? false) ||
        pace.stage != FilmStage.ready ||
        !pace.plays ||
        isLoading) {
      return false;
    }
    final isApart = (place - party).abs() > PartyFollow.apart;
    if (_isBehind && isApart) return false;
    _isBehind = false;
    _nudge(1);
    if (isApart && _isSince(_setClock, sayAgain)) {
      _setClock = _watch.elapsed;
      line.move(plays: true, at: place, canBeMissed: true);
    }
    return true;
  }

  // -- What the viewer does -------------------------------------------------------

  @override
  bool may(ViewerAct act) {
    final room = line.now.room;
    if (act is PauseAct) {
      _heldAt = _watch.elapsed;
      _stoppedAt = null;
    }
    if (room == null || line.now.link == PartyLink.ended) return true;
    // While the app isn't seen the film stops here, and the others go on without this
    // device.
    if (!_isShown) return act is PauseAct || act is PlayAct;
    // The room has gone on to another film already.
    if (room.media != media) return act is PlayAct || act is PauseAct;
    switch (act) {
      case PlayAct() when _stoppedAt != null && room.plays:
        // The others are at it: this device joins them again, wherever they are.
        return true;
      case PlayAct() || PauseAct():
        // Said also where only the host may: it answers whether one is there still.
        _press(plays: act is PlayAct, at: film.place);
        if (room.mayPause) {
          if (act is PauseAct) {
            if (room.plays) line.tellOfPause();
            _isWait = null;
            return true;
          }
          // While somebody loads it begins with them, and not here alone.
          return line.now.link != PartyLink.there ||
              room.waitedFor.every((it) => it.id == room.you);
        }
        onRefused(PartyRefusal.pause);
        return false;
      case JumpAct(:final place):
        if (room.mayLead) {
          _follow.startAnew();
          _isBehind = false;
          _press(plays: room.plays, at: place);
          return true;
        }
        _askForHost();
        onRefused(PartyRefusal.jump);
        return false;
      case EpisodeAct(:final isByItself):
        if (room.mayLead) {
          onEpisode(act);
          return false;
        }
        _askForHost();
        // At the end of an episode the host's device picks the next one.
        if (!isByItself) onRefused(PartyRefusal.episode);
        return false;
    }
  }

  /// The viewer's last press that couldn't be told, for the connection was broken
  /// say: whether the film plays since.
  bool? _unsaid;

  void _press({required bool plays, required Duration at}) {
    // Before it is said: whoever hears of it looks at once.
    final before = _hushedAt;
    _hushedAt = _watch.elapsed;
    _unsaid = null;
    if (line.now.link == PartyLink.there && line.move(plays: plays, at: at)) {
      return;
    }
    _hushedAt = before;
    _unsaid = plays;
  }

  void _askForHost() {
    if (!_isSince(_askedForHost, const Duration(seconds: 10))) return;
    _askedForHost = _watch.elapsed;
    line.askForHost();
  }
}
