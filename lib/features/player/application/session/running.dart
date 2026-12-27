part of '../player_session.dart';

/// How far a place may lie from where the film was to be expected before it
/// counts as another one.
const Duration _kSameRun = Duration(milliseconds: 1500);

/// What others read of the film while it runs, and what they do with one that
/// they hold ([FilmHolder]).
extension PlayerSessionRunning on PlayerSession {
  // What is read.

  /// What plays.
  FilmNow get filmNow {
    final view = viewState.value;
    return FilmNow(
      item: view.item,
      episode: view.episode,
      length: view.isLive || !view.pictureUp
          ? Duration.zero
          : playback.value.duration,
      isLive: view.isLive,
      hasNext: view.hasNext,
      hasPrevious: view.hasPrevious,
    );
  }

  /// How far the film has come.
  FilmStage get filmStage {
    if (_stage == PlayerStage.failed) return FilmStage.failed;
    if (_ended != null) return FilmStage.ended;
    final value = playback.value;
    final loads =
        !_handedToEngine ||
        !_sawFrames ||
        _parked ||
        engine.current.isDormant ||
        value.stalled ||
        _restsUnseen ||
        playback.opensAgain ||
        value.paused && engine.current.state == PlaybackState.buffering ||
        switch (value.phase) {
          PlaybackPhase.playing || PlaybackPhase.paused => false,
          // At its end it opens again, or what follows it is on its way.
          PlaybackPhase.idle ||
          PlaybackPhase.opening ||
          PlaybackPhase.buffering ||
          PlaybackPhase.ended ||
          PlaybackPhase.error => true,
        };
    return loads ? FilmStage.loading : FilmStage.ready;
  }

  /// Whether it plays or is to play, as somebody asked for last. What the engine
  /// or recovery stops by itself is nobody's pause.
  bool get isToPlay {
    if (_playAsked case final asked?) return asked;
    if (_restsUnseen) return true;
    if (_awaitingFirstOpen) return true;
    // What failed, or is on its way out, can't say it.
    if (_policy.phase != RecoveryPhase.watching || _linkAsk != null) {
      return _playsAfterFailure;
    }
    return _handedToEngine ? !playback.value.paused : _opensPlaying;
  }

  /// Whether it plays on while the app is out of sight: in the engine's small
  /// window, as sound alone, or in a computer's hidden window.
  bool get playsUnseen => switch (defaultTargetPlatform) {
    // No engine pauses by itself on a computer.
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => true,
    _ => _playsBehindApps || _pipBeside,
  };

  /// Whether the engine has paused it because the app went away. That can come a
  /// moment before the app is gone, and nobody shall take it for a pause of the
  /// viewer's until then.
  bool get _restsUnseen {
    if (!_playedAsLeft || _playsBehindApps || !playback.value.paused) {
      return false;
    }
    final since = _pausedAt;
    return _away ||
        _isLeaving &&
            (since == null ||
                clock.now().difference(since) < _kEnginesOwnPause);
  }

  /// Where the film is, or where it begins once it is open.
  Duration get filmPlace {
    if (_awaitingFirstOpen) return _beginsAt ?? Duration.zero;
    if (!pictureUp) return _reopenTarget();
    final value = playback.value;
    return value.moving ? playback.cueClock.position : value.position;
  }

  // What a viewer does, and who is asked first.

  /// Whether somebody holds the film.
  bool get isInHand => _holder != null;

  /// Whether what a viewer does takes effect.
  bool may(ViewerAct act) => _holder?.may(act) ?? true;

  bool _mayGoOnTo(Episode? next) => next == null || may(EpisodeAct(next));

  /// The viewer pauses.
  void pause() {
    if (may(const PauseAct())) pauseNow();
  }

  /// The viewer goes to [place], and hears whether the film does.
  Future<bool> jumpTo(Duration place) async =>
      may(JumpAct(place)) && await goTo(place);

  // What takes effect.

  /// With [isWait] it stands until those who watch together are all there.
  void pauseNow({bool isWait = false}) {
    if (_disposed) return;
    _tellWait(isWait);
    _playsLater(false);
    unawaited(playback.pause());
  }

  /// Whether nobody has paused the film that stands: those who watch together
  /// wait for one of them.
  bool get waitsForOthers => _isWait && playback.value.paused;

  void _tellWait(bool isWait) {
    if (_isWait == isWait) return;
    _isWait = isWait;
    if (!playback.value.paused) return;
    _syncPlayingState(playback.value);
    _changed();
  }

  /// Keeps for the open that is to come whether the film [plays]. False where
  /// there is something that can be told so itself.
  bool _playsLater(bool plays) {
    if (_handedToEngine ||
        _parked ||
        _rests ||
        _stage == PlayerStage.failed ||
        _linkAsk != null ||
        playback.opensAgain) {
      return false;
    }
    _playAsked = _opensPlaying = plays;
    return true;
  }

  /// Goes to [place]. What has no picture yet opens there, or goes there with its
  /// first one.
  Future<bool> goTo(Duration place) {
    if (_disposed) return Future.value(false);
    if (_awaitingFirstOpen) {
      _beginsAt = place;
      return Future.value(true);
    }
    if (!pictureUp && !_isLive && _stage != PlayerStage.failed) {
      _goesTo = history.resumePosition = place;
      return Future.value(true);
    }
    return playback.seekTo(place);
  }

  /// The first picture is up: goes where the film was sent meanwhile, unless it
  /// was opened there.
  void _goWhereSent() {
    final to = _goesTo;
    _goesTo = _beginsAt = null;
    if (to == null || _lastOpen?.startAt == to) return;
    unawaited(playback.seekTo(to));
  }

  /// Plays [episode] from [start] on, whatever plays now.
  Future<void> beginEpisode(Episode episode, LaunchStart start) async {
    if (_disposed || _handedBack) return;
    _isWait = false;
    if (episode == currentEpisode && _ended == null) {
      start.isPaused ? pauseNow() : playNow();
      await goTo(start.at);
      return;
    }
    _advances++;
    try {
      history.finish(goesOn: true);
      await _startEpisode(episode, start: start);
    } finally {
      _advances--;
    }
  }

  // Who holds it.

  /// [holder] is asked from now on before what a viewer does takes effect.
  void takeInHand(FilmHolder holder) {
    if (_disposed) return;
    _holder = holder;
    _isWait = false;
    _ran = null;
    _nextEpisodeOffer = null;
    _showResumeHint = false;
    _dropOtherPlace();
    if (playback.value.rate != 1) unawaited(playback.setRate(1));
    _changed();
  }

  /// The film is the viewer's own again.
  void letGoOfFilm() {
    if (_holder == null) return;
    _holder = null;
    _tellWait(false);
    unawaited(playback.nudge(1));
    _changed();
  }

  /// Follows where the film runs, for [_askAfterwards].
  void _noteRun(PlaybackValue value) {
    if (!isInHand) return;
    final now = clock.now();
    final expected = switch (_ran) {
      null => value.position,
      final ran when ran.moves =>
        ran.place + now.difference(ran.at) * value.rate,
      final ran => ran.place,
    };
    if ((value.position - expected).abs() > _kSameRun) _jumpedFrom = expected;
    _ran = (place: value.position, at: now, moves: value.moving);
  }

  /// The engine has already done what somebody pressed on the system's controls,
  /// or on a headset. The holder is asked all the same, and after a no it is
  /// undone.
  void _askAfterwards(RemoteAction action, Duration? position) {
    if (!isInHand || _handedBack) return;
    switch (action) {
      case RemoteAction.play:
        final wasWait = _isWait;
        _isWait = false;
        if (!may(const PlayAct())) pauseNow(isWait: wasWait);
      case RemoteAction.pause:
        if (!may(const PauseAct())) playNow();
      case RemoteAction.seekTo ||
          RemoteAction.seekForward ||
          RemoteAction.seekBackward:
        final from = _jumpedFrom;
        _jumpedFrom = null;
        final to = position ?? playback.value.position;
        if (!may(JumpAct(to)) && from != null) unawaited(goTo(from));
      case RemoteAction.next || RemoteAction.previous || RemoteAction.stop:
        break; // The app's own to do.
    }
  }
}
