import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:sky_core/sky_core.dart' show Episode, LaunchStart;

import '../../../common/playback/running_film.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../application/player_controller.dart';
import '../application/player_session.dart';
import 'film_controls.dart';
import 'track_choices.dart';

/// The film of one player for those who follow and steer it from outside.
///
/// What they do comes to the same as the viewer's own press: where the controls
/// are up, it goes through them and shows on the film. It works out nothing as
/// long as nobody listens or asks.
final class SessionFilm implements RunningFilm {
  SessionFilm({
    required this.session,
    required this.controller,
    required AppLocalizations Function() l10n,
    required VoidCallback leave,
  }) : _leave = leave,
       _choices = TrackChoices(
         session: session,
         controller: controller,
         l10n: l10n,
       );

  final PlayerSession session;
  final PlayerController controller;
  final TrackChoices _choices;
  final VoidCallback _leave;

  _Hold? _hold;
  bool _isClosed = false;

  /// The controls over the film, while there are any.
  FilmControls? get controls => _controls;
  FilmControls? _controls;
  set controls(FilmControls? controls) {
    if (identical(controls, _controls)) return;
    if (_controls case final before?) {
      before.volumeNews.removeListener(_volume.look);
      _lastVolume = before.volume;
    }
    _controls = controls;
    controls?.volumeNews.addListener(_volume.look);
    // They can come while the page is built.
    scheduleMicrotask(_volume.look);
  }

  FilmVolume? _lastVolume;

  // What is read.

  @override
  ValueListenable<FilmNow> get now => _now;
  late final _now = _Followed(() => session.filmNow, [
    session.viewState,
    session.playback,
  ]);

  @override
  ValueListenable<FilmPace> get pace => _pace;
  late final _pace = _Followed(_paceNow, [
    session.viewState,
    session.playback,
    session.runNews,
  ], isSame: (told, next) => told.foretells(next));

  @override
  ValueListenable<FilmTracks> get tracks => _tracks;
  late final _tracks = _Followed(_tracksNow, [
    session.viewState,
    session.playback,
    session.tracks.sideCars,
  ]);

  @override
  ValueListenable<FilmVolume> get volume => _volume;
  late final _volume = _Followed(_volumeNow, [session.playback]);

  @override
  Duration get place => _isClosed ? pace.value.place : session.filmPlace;

  @override
  Duration? get loadedTo => session.playback.value.buffered;

  FilmPace _paceNow() {
    final stage = session.filmStage;
    final value = session.playback.value;
    return FilmPace(
      stage: stage,
      plays: session.isToPlay,
      playsUnseen: session.playsUnseen,
      isMoving: stage == FilmStage.ready && value.moving,
      rate: value.rate,
      place: session.filmPlace,
      readAt: clock.now(),
    );
  }

  FilmTracks _tracksNow() => session.viewState.value.pictureUp
      ? FilmTracks(
          subtitles: _choices.subtitles.map(_trackOf).toList(),
          audio: _choices.audio.map(_trackOf).toList(),
        )
      : const FilmTracks();

  static FilmTrack _trackOf(TrackChoice choice) =>
      FilmTrack(id: choice.id, name: choice.name, isOn: choice.on);

  FilmVolume _volumeNow() =>
      _controls?.volume ?? _lastVolume ?? const FilmVolume();

  // What is done as the viewer does it.

  bool get _isOver => session.viewState.value.ended != null;

  void _do(VoidCallback act) {
    if (_isClosed) return;
    act();
    // Not all of it shows in what the engine or the view says.
    _pace.look();
  }

  @override
  void play() => _do(_isOver ? controller.startOver : controller.play);

  @override
  void pause() => _do(controller.pause);

  @override
  void togglePlay() => (pace.value.plays || session.waitsForOthers) && !_isOver
      ? pause()
      : play();

  @override
  void jumpBy(Duration step) => _do(() {
    final controls = _controls;
    controls == null
        ? controller.seekRelative(step)
        : controls.input.steps.by(step);
  });

  @override
  Future<bool> jumpTo(Duration place) async {
    if (_isClosed) return false;
    final goes = controller.jumpTo(place);
    _pace.look();
    return goes;
  }

  @override
  void next() => _do(() {
    if (_controls case final controls?) return controls.commands.nextEpisode();
    if (session.viewState.value.hasNext) controller.next();
  });

  @override
  void previous() => _do(() {
    if (session.viewState.value.hasPrevious) controller.previous();
  });

  @override
  void chooseSubtitle(FilmTrack? track) => _do(() {
    if (track != null) return _choose(_choices.subtitles, track);
    controller.panelOpened();
    controller.disableSubtitles().ignore();
  });

  @override
  void chooseAudio(FilmTrack track) =>
      _do(() => _choose(_choices.audio, track));

  void _choose(List<TrackChoice> from, FilmTrack track) {
    for (final choice in from) {
      if (choice.id != track.id) continue;
      // As in the options panel: from here on the viewer chooses, and no rule.
      controller.panelOpened();
      choice.select().ignore();
      return;
    }
  }

  @override
  void setVolume(int percent) => _do(() => _controls?.setVolume(percent));

  @override
  void toggleMute() => _do(() => _controls?.toggleMute());

  @override
  void leave() => _do(_leave);

  // Who holds it.

  @override
  FilmHold hold(FilmHolder holder) {
    final hold = _hold = _Hold(this);
    _do(() => session.takeInHand(holder));
    return hold;
  }

  /// The player goes. What was read last stays, and nothing can be done any more.
  void close() {
    controls = null;
    for (final followed in [_now, _pace, _tracks, _volume]) {
      followed.close();
    }
    _isClosed = true;
  }
}

final class _Hold implements FilmHold {
  const _Hold(this._film);

  final SessionFilm _film;

  PlayerSession get _session => _film.session;

  /// Nothing once it has let go, or somebody else has taken the film.
  void _do(VoidCallback act) {
    if (identical(_film._hold, this)) _film._do(act);
  }

  @override
  void play() => _do(_session.playNow);

  @override
  void pause({bool isWait = false}) =>
      _do(() => _session.pauseNow(isWait: isWait));

  @override
  Future<bool> jumpTo(Duration place) {
    var goes = Future.value(false);
    _do(() => goes = _session.goTo(place));
    return goes;
  }

  @override
  void nudge(double rate) =>
      _do(() => unawaited(_session.playback.nudge(rate.clamp(0.92, 1.08))));

  @override
  void playEpisode(
    Episode episode, {
    Duration at = Duration.zero,
    bool isPaused = false,
  }) => _do(
    () => unawaited(
      _session.beginEpisode(episode, LaunchStart(at, isPaused: isPaused)),
    ),
  );

  @override
  void letGo() => _do(() {
    _film._hold = null;
    _session.letGoOfFilm();
  });
}

/// What [_read] finds, told again when one of [_sources] has news and it has
/// changed. It follows them only while somebody listens.
final class _Followed<T> extends ChangeNotifier implements ValueListenable<T> {
  _Followed(this._read, this._sources, {this.isSame});

  final T Function() _read;
  final List<Listenable> _sources;

  /// Whether the next is no news after the one that was told. Null: when they
  /// are equal.
  final bool Function(T told, T next)? isSame;

  late T _told;
  bool _isClosed = false;

  @override
  T get value => _isClosed || hasListeners ? _told : _read();

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners && !_isClosed) {
      _told = _read();
      for (final source in _sources) {
        source.addListener(look);
      }
    }
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    final listened = hasListeners;
    super.removeListener(listener);
    if (listened && !hasListeners && !_isClosed) _letGo();
  }

  void _letGo() {
    for (final source in _sources) {
      source.removeListener(look);
    }
  }

  void look() {
    if (_isClosed || !hasListeners) return;
    final next = _read();
    if (isSame?.call(_told, next) ?? _told == next) return;
    _told = next;
    notifyListeners();
  }

  void close() {
    if (_isClosed) return;
    _told = _read();
    if (hasListeners) _letGo();
    _isClosed = true;
  }
}
