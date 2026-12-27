/// The film that runs in the player, for the two that follow and steer it from
/// outside: the phone as a remote, and people who watch together.
///
/// `runningFilmProvider` has it, and null while there is no player. The player's
/// page puts its film there and takes it away again; nobody else does.
library;

import 'dart:async' show scheduleMicrotask;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show Episode, MultimediaItem;

part 'running_film.g.dart';

/// The one film that runs, or null.
///
/// It changes in a microtask, never in the middle of a build, as
/// `playerUpProvider` does.
@Riverpod(keepAlive: true)
RunningFilms runningFilm(Ref ref) {
  final films = RunningFilms();
  ref.onDispose(films.dispose);
  return films;
}

/// Where the player's page says which film it has.
final class RunningFilms extends ValueNotifier<RunningFilm?> {
  RunningFilms() : super(null);

  /// One player may come while another still leaves: the last to come counts.
  final _here = <RunningFilm>[];

  bool _disposed = false;

  void came(RunningFilm film) {
    _here.add(film);
    _tell();
  }

  void went(RunningFilm film) {
    _here.remove(film);
    _tell();
  }

  void _tell() => scheduleMicrotask(() {
    if (!_disposed) value = _here.lastOrNull;
  });

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// One film in the player, from its page's first frame to its last. The next
/// episode is the same film with another [now].
///
/// Nothing of it runs while nobody listens or asks: the player works these values
/// out for whoever does.
abstract interface class RunningFilm {
  /// What plays.
  ValueListenable<FilmNow> get now;

  /// How it plays. It tells of every change but the steady run of the place.
  ValueListenable<FilmPace> get pace;

  /// Where the film is at this moment.
  Duration get place;

  /// How far it is loaded. Null where the engine doesn't say it.
  Duration? get loadedTo;

  /// What there is to choose from. Empty until the film is open.
  ValueListenable<FilmTracks> get tracks;

  /// The volume that the viewer sees and sets.
  ValueListenable<FilmVolume> get volume;

  // What a press of the viewer does, here or on the phone. Where somebody holds
  // the film ([hold]), they are asked first.

  void play();
  void pause();
  void togglePlay();

  /// By [step], and no further than the film goes.
  void jumpBy(Duration step);

  /// Whether the film goes to [place]: some servers send it only from its start.
  Future<bool> jumpTo(Duration place);

  /// Nothing where there is none: see [FilmNow.hasNext].
  void next();
  void previous();

  /// Null is off.
  void chooseSubtitle(FilmTrack? track);
  void chooseAudio(FilmTrack track);

  /// In percent. The device has the last word: on a TV it is the TV's own.
  void setVolume(int percent);
  void toggleMute();

  /// Closes the player, and what stands over it. Nobody is asked.
  void leave();

  /// Takes the film in hand for people who watch together. One holds it at a
  /// time. Until [FilmHold.letGo]:
  ///
  /// - [holder] is asked before what a viewer does takes effect;
  /// - no next episode begins by itself, and nothing offers to start over or to
  ///   go on from another device's place;
  /// - the film runs at its own speed, and there is no dial for another.
  FilmHold hold(FilmHolder holder);
}

/// What whoever holds a film does with it. Nobody is asked, and nothing of it is
/// a viewer's doing.
abstract interface class FilmHold {
  void play();

  /// With [isWait] it only stands until those who watch together are all there.
  /// Nobody has paused it then: that brings no bars up, the button still pauses,
  /// and the screen stays on. Said of a film that stands already, it tells why.
  void pause({bool isWait = false});

  /// Also before the film's first picture: it opens there then.
  Future<bool> jumpTo(Duration place);

  /// A little faster or slower for a while, 0.92 to 1.08, to catch up unseen. It
  /// is no speed that the viewer has set: nothing shows it. 1 ends it, and so do
  /// [letGo] and the next source that is opened. Sound that goes to a receiver
  /// untouched can't be sped up; the film then runs on as it does.
  void nudge(double rate);

  /// Another episode of [FilmNow.item], [at] its place and not where this viewer
  /// had left it.
  void playEpisode(
    Episode episode, {
    Duration at = Duration.zero,
    bool isPaused = false,
  });

  /// The film is the viewer's own again, and goes on as it is.
  void letGo();
}

/// Who holds a film.
abstract interface class FilmHolder {
  /// Whether [act] takes effect. After false nothing happens here: the holder
  /// says why, or does it for everybody.
  ///
  /// The system's own controls, a headset's button among them, can pause or jump
  /// before the app hears of it. That is asked as well, and undone after false.
  bool may(ViewerAct act);
}

/// What a viewer does to a film that is held.
@immutable
sealed class ViewerAct {
  const ViewerAct();
}

final class PlayAct extends ViewerAct {
  const PlayAct();
}

final class PauseAct extends ViewerAct {
  const PauseAct();
}

/// A jump to [place]: the bar, a key, "Skip intro", or "Play again" at the end.
final class JumpAct extends ViewerAct {
  const JumpAct(this.place);
  final Duration place;
}

/// Another episode: picked from the list, Next or Previous, or, where it
/// [isByItself], what begins at the end of this one.
final class EpisodeAct extends ViewerAct {
  const EpisodeAct(this.episode, {this.isByItself = false});
  final Episode episode;
  final bool isByItself;
}

/// What plays.
@immutable
final class FilmNow {
  const FilmNow({
    required this.item,
    this.episode,
    this.length = Duration.zero,
    this.isLive = false,
    this.hasNext = false,
    this.hasPrevious = false,
  });

  /// The title, with its ids. Its addresses and headers can hold a key: they stay
  /// on this device.
  final MultimediaItem item;

  /// Null for a film.
  final Episode? episode;

  /// Zero until it is known, and for a channel.
  final Duration length;

  final bool isLive;

  /// Whether an episode follows this one, and whether one comes before it.
  final bool hasNext;
  final bool hasPrevious;

  @override
  bool operator ==(Object other) =>
      other is FilmNow &&
      other.item == item &&
      other.episode == episode &&
      other.length == length &&
      other.isLive == isLive &&
      other.hasNext == hasNext &&
      other.hasPrevious == hasPrevious;

  @override
  int get hashCode =>
      Object.hash(item, episode, length, isLive, hasNext, hasPrevious);
}

/// How far a film has come.
enum FilmStage {
  /// It opens, waits for data, looks for another source or for the network.
  loading,

  /// Its picture is up, and it plays or is paused.
  ready,

  /// It is over.
  ended,

  /// Nothing played, and nothing is being tried any more.
  failed,
}

/// How a film plays, as it was at [readAt].
@immutable
final class FilmPace {
  const FilmPace({
    this.stage = FilmStage.loading,
    this.plays = true,
    this.playsUnseen = false,
    this.isMoving = false,
    this.rate = 1,
    this.place = Duration.zero,
    required this.readAt,
  });

  final FilmStage stage;

  /// What was asked for last, play or pause: a film that loads [plays] as well.
  final bool plays;

  /// Whether it goes on while the app is out of sight, in a small window or as
  /// sound alone. One that rests until the app is back [plays] as well.
  final bool playsUnseen;

  /// Whether the picture runs at this moment. Not in the short while after a
  /// jump, nor in a wait that is still too short to be [FilmStage.loading].
  final bool isMoving;

  /// The speed that the viewer has set. A [FilmHold.nudge] doesn't show in it.
  final double rate;

  /// Where the film was at [readAt], by `clock`.
  final Duration place;
  final DateTime readAt;

  /// Where it is at [moment] if nothing comes between.
  Duration placeAt(DateTime moment) =>
      isMoving ? place + moment.difference(readAt) * rate : place;

  Duration get placeNow => placeAt(clock.now());

  /// Whether [next] is only this with time gone by. Its place may lie [within]
  /// that much of where it was to be expected.
  bool foretells(
    FilmPace next, {
    Duration within = const Duration(milliseconds: 300),
  }) =>
      next.stage == stage &&
      next.plays == plays &&
      next.playsUnseen == playsUnseen &&
      next.isMoving == isMoving &&
      next.rate == rate &&
      (next.place - placeAt(next.readAt)).abs() <= within;
}

/// The subtitles and the sound that a film offers.
@immutable
final class FilmTracks {
  const FilmTracks({this.subtitles = const [], this.audio = const []});

  /// None of them [FilmTrack.isOn]: they are off.
  final List<FilmTrack> subtitles;
  final List<FilmTrack> audio;

  @override
  bool operator ==(Object other) =>
      other is FilmTracks &&
      listEquals(other.subtitles, subtitles) &&
      listEquals(other.audio, audio);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(subtitles), Object.hashAll(audio));
}

@immutable
final class FilmTrack {
  const FilmTrack({required this.id, required this.name, this.isOn = false});

  /// For this film and this source only.
  final String id;

  /// In the viewer's language, as the player's own panel says it.
  final String name;
  final bool isOn;

  @override
  bool operator ==(Object other) =>
      other is FilmTrack &&
      other.id == id &&
      other.name == name &&
      other.isOn == isOn;

  @override
  int get hashCode => Object.hash(id, name, isOn);
}

/// The volume in percent. 0 is silence; over 100 the player makes it louder.
@immutable
final class FilmVolume {
  const FilmVolume({this.level = 100, this.least = 0, this.most = 100});
  final int level;

  /// What can be set here. A TV's own volume isn't the app's: there [least] is
  /// 100.
  final int least;
  final int most;

  @override
  bool operator ==(Object other) =>
      other is FilmVolume &&
      other.level == level &&
      other.least == least &&
      other.most == most;

  @override
  int get hashCode => Object.hash(level, least, most);
}
