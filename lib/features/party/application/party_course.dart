import 'dart:async' show Completer, unawaited;

import 'package:clock/clock.dart' show clock;
import 'package:flutter/foundation.dart' show ValueListenable, immutable;
import 'package:sky_core/sky_core.dart' show Episode, LaunchStart, PlayerLaunch;
import 'package:skystream/common/browse/shared_title.dart';
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/features/party/application/party_driver.dart';
import 'package:skystream/features/party/domain/party_line.dart';
import 'package:skystream/features/party/domain/party_room.dart';

/// What the party watches, as this device has it.
@immutable
class OwnFilm {
  const OwnFilm(this.title, {this.launch});

  final SharedTitle title;

  /// What opens it in the player. Null where the viewer picks the source by hand,
  /// from a page of the title: an add-on's, or one that no provider here has.
  final PlayerLaunch? launch;

  /// Whether that is what plays: the very title and episode of [launch]; or, picked
  /// by hand, one with the same ids, else with the same name.
  bool isIn(FilmNow now) {
    if (now.isLive) return false;
    if (launch case final launch? when launch.item.url == now.item.url) {
      return launch.episode?.url == now.episode?.url;
    }
    final episode = now.episode;
    if (title.isFilm != (episode == null)) return false;
    if (episode != null && !_isEpisode(episode, title, title.season)) {
      return false;
    }
    final item = now.item;
    if ((title.tmdbId, item.tmdbId) case (final a?, final b?)) return a == b;
    if ((title.imdbId, item.imdbId) case (final a?, final b?)) return a == b;
    final called = _plain(item.title);
    return called == _plain(title.name) ||
        title.originalName != null && called == _plain(title.originalName!);
  }

  /// [title]'s episode among those of what is in the player, where that is the same
  /// show, and the one of [title] that plays now.
  Episode? _nextIn(FilmNow now, SharedTitle next) {
    final current = now.episode;
    if (current == null || next.isFilm || !title.isSameTitle(next)) return null;
    // A site can have each season as a title of its own, counted from one.
    final season = next.season == title.season ? current.season : next.season;
    final its = (now.item.episodes ?? const <Episode>[]).where(
      (episode) => _isEpisode(episode, next, season),
    );
    return its.where((it) => it.dubStatus == next.dub).firstOrNull ??
        its.firstOrNull;
  }

  static bool _isEpisode(Episode episode, SharedTitle title, int? season) {
    final number = title.episode;
    if (number == null) {
      final name = title.episodeName;
      return name != null && _plain(episode.name) == _plain(name);
    }
    return episode.hasNumber &&
        episode.episode == number &&
        (season == null || episode.season <= 0 || episode.season == season);
  }

  static String _plain(String name) =>
      name.toLowerCase().replaceAll(_notWords, ' ').trim();

  static final _notWords = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);
}

/// How far this device is with what the party watches.
enum PartyOwn {
  /// Nothing is chosen yet.
  nothing,

  /// It is looked for among the viewer's extensions.
  looking,

  /// It is here, and opens by itself once the party plays.
  found,

  /// It is here, and the viewer picks a source.
  byHand,

  /// No provider here has it. The viewer may find it by hand.
  missing,
}

/// A party, and what this device does in it.
@immutable
final class PartyState {
  const PartyState({
    this.now = const PartyNow(),
    this.own = PartyOwn.nothing,
    this.film,
    this.isUp = false,
    this.hasLeft = false,
  });

  final PartyNow now;
  final PartyOwn own;

  /// What the party watches, once it is known here.
  final OwnFilm? film;

  /// Whether the party's film is in the player.
  final bool isUp;

  /// The viewer has closed it, and is still in the party.
  final bool hasLeft;

  PartyRoom? get room => now.room;
  SharedTitle? get title => film?.title;
  bool get isOver => now.link == PartyLink.ended;
}

/// One party from its first word to its last: it brings the film of the party onto
/// this device, opens it when the others begin, and keeps it with theirs
/// ([PartyDriver]).
///
/// - **What is watched** comes with the room's word, also what this device picked
///   itself: so everybody goes the same way, and nothing happens twice.
/// - **It opens by itself** once the party plays and a provider here has it. What the
///   viewer opened by hand is taken in as well, whenever it comes up.
/// - **Never a second player.** One that has another title of the party's is closed
///   first; one that the viewer opened for something else stays, and the party goes on
///   without this device until it closes.
/// - **Whoever closes the film** stays in the party, and isn't waited for. It opens
///   again only when they ask for it ([comeBack]).
final class PartyCourse {
  PartyCourse({
    required PartyLine Function(void Function(PartyNow now) onNow) lineOf,
    required this.films,
    required this.playerUp,
    required this.find,
    required this.play,
    required this.onChange,
    required this.onRefused,
  }) {
    line = lineOf(_heard);
    films.addListener(_filmChanged);
    playerUp.addListener(_playerChanged);
  }

  late final PartyLine line;

  /// The film in the player, and whether there is a player, one that comes or goes
  /// included.
  final ValueListenable<RunningFilm?> films;
  final ValueListenable<bool> playerUp;

  /// Looks for a title among the viewer's extensions, [until] nobody wants it any
  /// more.
  final Future<OwnFilm?> Function(
    SharedTitle title, {
    required Future<void> until,
  })
  find;

  /// Opens the player. It completes when Back has closed that, or at once when none
  /// opens. For one that a link has taken away it never does ([playerUp]).
  final Future<void> Function(PlayerLaunch launch) play;

  final void Function(PartyState state) onChange;
  final void Function(PartyRefusal why) onRefused;

  PartyState _state = const PartyState();
  PartyState get state => _state;

  /// What this device picks for the party, until the room has said it back.
  OwnFilm? _picked;
  Duration _pickAt = Duration.zero;
  bool _pickPlays = false;
  bool _hasSaidPick = false;

  /// Which [PartyRoom.media] this device goes by.
  int _media = 0;

  PartyDriver? _driver;
  bool _isShown = true;

  /// The device itself has stopped the film, for a call say.
  bool _isStopped = false;

  /// The player that this has opened, by its [PartyRoom.media] and its number, until
  /// it has closed.
  ({int media, int number})? _opening;
  int _openings = 0;
  bool _isGone = false;

  /// The search for what is watched now ends with this.
  void Function()? _endSearch;

  final Stopwatch _watch = clock.stopwatch()..start();

  void _tell({
    PartyNow? now,
    PartyOwn? own,
    (OwnFilm?,)? film,
    bool? isUp,
    bool? hasLeft,
  }) => onChange(
    _state = PartyState(
      now: now ?? _state.now,
      own: own ?? _state.own,
      film: film == null ? _state.film : film.$1,
      isUp: isUp ?? _state.isUp,
      hasLeft: hasLeft ?? _state.hasLeft,
    ),
  );

  // -- What the viewer does ----------------------------------------------------

  /// Comes in.
  void begin() => unawaited(line.open());

  /// The party plays from now on, on every device that has the film.
  void playTogether() {
    final room = _state.room;
    if (room == null || room.media == 0) return;
    _setLeft(false);
    line.move(plays: true, at: room.placeAt(line.serverNow ?? room.at));
  }

  /// The party watches [film] from now on. For whoever may lead it.
  void pick(OwnFilm film, {Duration at = Duration.zero, bool plays = false}) {
    _picked = film;
    _pickAt = at;
    _pickPlays = plays;
    _hasSaidPick = false;
    _sayPick();
  }

  /// Opens the film again, where the party is. One that this device began with in
  /// the player has to be found first.
  void comeBack() {
    _setLeft(false);
    if (_state
        case PartyState(own: PartyOwn.byHand || PartyOwn.missing, :final film?)
        when films.value == null) {
      _tell(own: PartyOwn.looking);
      unawaited(_look(film.title, _media));
    }
    _openIt();
  }

  /// Leaves for good. A film that is up is the viewer's own, and plays on.
  void leave() {
    line.leave();
    end();
  }

  /// The app is seen, or no more. The others don't wait for who left it.
  set isShown(bool isShown) {
    if (_isShown == isShown || _isGone) return;
    _isShown = isShown;
    if (isShown) line.awake();
    _sayHow();
    if (!isShown) line.asleep();
    _driver?.isShown = isShown;
    if (isShown) _openIt();
  }

  /// Whether its film stands here by the party's word, and by nobody else's.
  bool get hasFilmStand => _driver?.hasItStand ?? false;

  /// Nothing of it runs any more.
  void end() {
    if (_isGone) return;
    _isGone = true;
    _endSearch?.call();
    films.removeListener(_filmChanged);
    playerUp.removeListener(_playerChanged);
    _letGo();
  }

  // -- What the room says --------------------------------------------------------

  void _heard(PartyNow now) {
    if (_isGone) return;
    if (now.link == PartyLink.ended) {
      end();
      return _tell(now: now, isUp: false);
    }
    _tell(now: now);
    if (now.link != PartyLink.there) {
      // It may not have come through, nor what else was said last.
      _hasSaidPick = false;
      _said = null;
      return;
    }
    final room = now.room!;
    // What is watched comes just before the room's word that counts it.
    if (room.media != _media && now.titleOf == room.media) {
      _mediaCame(room.media, now.title);
    }
    // Somebody else is the host by now, and it would come out of the blue later.
    if (_picked != null && !room.mayLead) _dropPick(PartyRefusal.episode);
    _sayPick();
    _sayHow();
    _openIt();
    _driver?.look();
  }

  /// The room refused something ([PartyLine.onNo]). It says how it is right after,
  /// and that sets most of it right here.
  void refused(PartyNo no) {
    if (_picked == null || !_hasSaidPick) return;
    switch (no) {
      case PartyNo.closed || PartyNo.big || PartyNo.fast:
        _dropPick(PartyRefusal.film);
      case PartyNo.rights:
        _dropPick(PartyRefusal.episode);
      // The party has gone on to something else at the same moment.
      case PartyNo.late:
        _picked = null;
    }
  }

  void _dropPick(PartyRefusal why) {
    _picked = null;
    onRefused(why);
  }

  void _sayPick() {
    final film = _picked;
    if (film == null || _hasSaidPick || !(_state.room?.mayLead ?? false)) {
      return;
    }
    _hasSaidPick = line.pick(film.title, at: _pickAt, plays: _pickPlays);
  }

  void _mediaCame(int media, SharedTitle? title) {
    _media = media;
    _endSearch?.call();
    final picked = _picked;
    _picked = null;
    if (title == null) {
      _letGo();
      return _tell(own: PartyOwn.missing, film: (null,), isUp: false);
    }
    if (picked != null && picked.title == title) {
      _setLeft(false);
      if (picked.launch != null || films.value != null) return _has(picked);
    }
    // Another episode of what is in the player.
    if (_driver?.film.now.value case final now?) {
      if (_state.film?._nextIn(now, title) case final next?) {
        return _has(
          OwnFilm(
            title,
            launch: PlayerLaunch(
              item: now.item,
              videoUrl: next.url,
              episode: next,
            ),
          ),
        );
      }
    }
    _tell(own: PartyOwn.looking, film: (OwnFilm(title),));
    _takeOrClose();
    if (_driver == null) unawaited(_look(title, media));
  }

  /// This device has what the party watches.
  void _has(OwnFilm film) {
    _tell(
      own: film.launch != null ? PartyOwn.found : PartyOwn.byHand,
      film: (film,),
    );
    _takeOrClose();
    _sayHow();
    _openIt();
  }

  Future<void> _look(SharedTitle title, int media) async {
    final ends = Completer<void>();
    _endSearch = () {
      if (!ends.isCompleted) ends.complete();
    };
    final film = await find(title, until: ends.future);
    if (ends.isCompleted || _isGone) return;
    if (film != null) return _has(film);
    _tell(own: PartyOwn.missing);
    _sayHow();
  }

  /// How long a word of this device may take until the room shows it.
  static const Duration _onItsWay = Duration(seconds: 3);
  (String, Duration)? _said;

  /// Tells the room how it stands here, where the room has it otherwise: so nothing
  /// is lost with a connection either.
  void _sayHow() {
    final room = _state.room;
    final me = room?.me;
    if (room == null || me == null || _state.now.link != PartyLink.there) {
      return;
    }
    void say(String what, bool Function() say) {
      if (_said case (final last, final at)
          when last == what && _watch.elapsed - at < _onItsWay) {
        return;
      }
      if (say()) _said = (what, _watch.elapsed);
    }

    final isAway = !_isShown || _isStopped || _state.hasLeft;
    if (me.isAway != isAway) {
      say('away $isAway', () => line.away(isAway: isAway));
    }
    // The film in the player says the rest itself.
    if (_driver != null || room.media != _media) return;
    if (_state.own == PartyOwn.found && !me.hasFound && !me.isReady) {
      say('found $_media', line.found);
    }
    if (_state.own == PartyOwn.missing && !me.hasNone) {
      say('none $_media', line.none);
    }
  }

  void _setLeft(bool hasLeft) {
    if (_state.hasLeft == hasLeft) return;
    _tell(hasLeft: hasLeft);
    _sayHow();
  }

  // -- The film in the player ----------------------------------------------------

  void _filmChanged() {
    if (_isGone) return;
    if (_driver case final driver? when driver.film != films.value) {
      _letGo();
      _tell(isUp: false);
      _setLeft(true);
    }
    if (films.value == null) _isClosing = false;
    _takeOrClose();
    _openIt();
  }

  /// Whether the player closes for the party's next title.
  bool _isClosing = false;

  /// Takes what is in the player into the party where it is the party's; or, where it
  /// was and the party watches something else now, goes on to that or closes it.
  void _takeOrClose() {
    final film = films.value;
    final wanted = _state.film;
    if (film == null || wanted == null || _isClosing) return;
    final now = film.now.value;
    final driver = _driver;
    if (wanted.isIn(now)) {
      if (driver != null) return driver.startAnew(_media);
      _endSearch?.call();
      _tell(isUp: true, hasLeft: false);
      _driver = PartyDriver(
        line: line,
        film: film,
        media: _media,
        onRefused: onRefused,
        onEpisode: _pickEpisode,
        onStopped: ({required isStopped}) {
          _isStopped = isStopped;
          _sayHow();
        },
        isShown: _isShown,
      );
      return _sayHow();
    }
    if (driver == null) return;
    if (wanted.launch case PlayerLaunch(:final item, :final episode?)
        when item.url == now.item.url) {
      return driver.playEpisode(
        EpisodeAct(episode),
        _media,
        room: _state.room!,
      );
    }
    _isClosing = true;
    _letGo();
    _tell(isUp: false);
    film.leave();
  }

  void _letGo() {
    _driver?.letGo();
    _driver = null;
  }

  /// The host goes on to another episode, and everybody with them.
  void _pickEpisode(EpisodeAct act) {
    final was = _state.film?.title;
    final now = _driver?.film.now.value;
    if (was == null || now == null) return;
    final next = act.episode;
    pick(
      OwnFilm(
        was.withEpisode(
          next,
          // As the party counts, whatever this device's extension does.
          season: now.episode?.season == next.season ? was.season : null,
        ),
        launch: PlayerLaunch(item: now.item, videoUrl: next.url, episode: next),
      ),
      plays: true,
    );
  }

  /// What a film is thought to take until its first picture.
  static const Duration _loads = Duration(seconds: 2);

  void _openIt() {
    final room = _state.room;
    final launch = _state.film?.launch;
    if (_isGone ||
        _opening != null ||
        launch == null ||
        room == null ||
        room.media != _media ||
        !room.plays ||
        !_isShown ||
        _state.hasLeft ||
        _driver != null ||
        films.value != null ||
        playerUp.value) {
      return;
    }
    final opened = _opening = (media: _media, number: ++_openings);
    final now = line.serverNow ?? room.at;
    final place = room.placeAt(now);
    // They have been at it for a while, and go on while it loads here.
    final isLate = room.runs && now - room.at > _loads.inMilliseconds;
    unawaited(
      play(
        PlayerLaunch(
          item: launch.item,
          videoUrl: launch.videoUrl,
          episode: launch.episode,
          picture: launch.picture,
          start: LaunchStart(isLate ? place + _loads : place),
        ),
      ).whenComplete(() {
        if (_opening == opened) _hasClosed();
      }),
    );
  }

  /// The player has come up, or has gone, however it went.
  void _playerChanged() =>
      _opening == null || playerUp.value ? _openIt() : _hasClosed();

  void _hasClosed() {
    final media = _opening?.media;
    _opening = null;
    if (_isGone) return;
    // Nothing opened, and nothing would the next time: the viewer may try.
    if (media == _media && _driver == null) _setLeft(true);
    _openIt();
  }
}
