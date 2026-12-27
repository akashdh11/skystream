part of '../player_session.dart';

/// What the screen builds from, and the small answers it gives back.
extension PlayerSessionView on PlayerSession {
  PlayerStage get stage => _stage;

  /// Why nothing plays, on the failed stage.
  PlayerFailure? get failure => _failure;

  /// The one line there is to say about what the player is doing.
  PlayerNotice? get notice => _notice;

  /// Why the last source was given up on, while the next one opens.
  ({StreamResult source, PlayerFailure failure})? get failReason => _failReason;

  /// Whether a picture is on screen: this attempt's own, or one kept from the
  /// attempt before.
  bool get pictureUp => _sawFrames || _keptPicture;

  /// Whether what plays is live, for all that the viewer sees: the item is a
  /// channel, or the engine has said so of a picture. What an address looks like
  /// is no reason to say it.
  bool get isLive => _isLive && _liveIsKnown;

  /// Why playback stopped with nothing playing after it, or null while it
  /// goes on.
  EndedKind? get ended => _ended;

  /// The next episode, while the up-next card offers it.
  Episode? get upNext => _nextEpisodeOffer;

  /// Whether to say that playback went on from a stored place.
  bool get showResumeHint => _showResumeHint;

  /// The sources there are, as soon as they are known.
  List<StreamResult> get sources => _resolved?.streams ?? _candidates;

  /// How each source checked so far has answered.
  Map<int, ProbeOutcome> get probes => _probes;

  /// Rows that have shown a picture.
  Set<int> get playedRows => _playedRows;

  /// Rows that would not play. One that is only put off, because a part of it
  /// would, isn't one of them: its turn is still to come.
  Set<int> get failedRows => _failedRows.difference(_deferred);

  /// The plugin that is asked for links, by its own name.
  String? get pluginName => _pluginName;

  /// When it was asked.
  DateTime? get linksAskedAt => _linksAskedAt;

  /// What the episode's links are asked by.
  String get videoUrl => _videoUrl;

  bool get attemptIsTorrent => _attemptIsTorrent;

  bool get inPip => _inPip;

  /// What the side panel shows.
  ValueListenable<PanelData> get panelData => _panelData;

  /// The seek bar's buffered band.
  ValueListenable<double> get bufferedFraction => _bufferedFraction;

  /// Everything the screen draws, as the fields stand.
  ///
  /// The collections are copies: the session goes on writing in its own.
  PlayerViewState _viewNow() => PlayerViewState(
    stage: _stage,
    notice: _notice,
    offline: _policy.offline && !_signInWanted,
    signInWanted:
        _signInWanted && (_stage == PlayerStage.failed || !_isOfThisDevice),
    failure: _failure,
    failReason: _failReason,
    startup: PlayerStartupModel(
      sources: sources,
      probes: Map<int, ProbeOutcome>.unmodifiable(_probes),
      failedRows: Set<int>.unmodifiable(failedRows),
      failures: Map<int, PlayerFailure>.unmodifiable(_rowFailures),
      files: question.value,
      playedRows: Set<int>.unmodifiable(_playedRows),
      currentIndex: openingIndex,
      awaitingFirstOpen: _awaitingFirstOpen,
      isTorrent: _attemptIsTorrent,
      pluginName: _pluginName,
      linksAskedAt: _linksAskedAt,
    ),
    pictureUp: pictureUp,
    isLive: isLive,
    // Those of the episode, not of what else its torrent has.
    skipSegments: _pickedFile == null ? _skipSegments : const [],
    upNext: _nextEpisodeOffer,
    upNextPasses: _nextEpisodeOffer == null ? 0 : _whatFollows.passed,
    ended: _ended,
    resumeHint: _showResumeHint ? history.initialResume : null,
    otherPlace: _otherPlace,
    torrentStatus: torrent.status,
    // It replaces the title, because inside a season pack "Show S02" says
    // nothing about which episode is on screen.
    torrentFileLabel: _pickedFile?.name,
    item: _args.item,
    episode: currentEpisode,
    hasNext: hasNext,
    hasPrevious: previousEpisode != null,
    isInHand: isInHand,
    waitsForOthers: waitsForOthers,
    canSeek: _goesAnywhere,
    fit: _fit,
    inPip: _inPip,
    pipBeside: _pipBeside,
    isFullscreen: _filmInFront?.isFullscreen ?? _isFullscreen,
    rotationHeld: system.viewerChoseOrientation,
    capabilities: _capabilities,
    engine: engine.capabilities,
  );

  /// Play, whoever presses it: on the failed screen it is Retry.
  ///
  /// While recovery waits, the engine has let the source go and has nothing to
  /// start, so the source is opened again where it was, now rather than when
  /// the wait runs out.
  void play() {
    if (may(const PlayAct())) playNow();
  }

  void playNow() {
    _isWait = false;
    // Nothing is there to play until somebody has chosen it.
    if (_disposed || _rests || _playsLater(true)) return;
    if (_linkAsk case final ask?) {
      // It plays once its link is there: what opens is told so.
      _pauseRequestsAtFailure = playback.pauseRequests;
      _pausedAtFailure = false;
      unawaited(system.keepScreenOn(true));
      if (ask.stillOpening || playback.opensAgain) unawaited(playback.play());
      // A link that came while it was paused waits for this.
      if (!_foreground) _syncAttended();
      return;
    }
    // Nothing is left that could play. The system's controls are still there.
    if (_stage == PlayerStage.failed) return retry();
    if (_waitsWithoutMedia) {
      _log.waitEnd();
      unawaited(
        _openAttempt(
          _attemptIndex,
          startAt: _reopenTarget(),
          reason: 'play',
          keepPicture: true,
        ),
      );
      return;
    }
    unawaited(playback.play());
  }

  /// The one button for both. What waits without media behind the start-up view
  /// is never running, whatever the engine said last. What opens again under the
  /// bars is: a press there is meant to pause it.
  void togglePlay() {
    final value = playback.value;
    final runs = playback.opensAgain
        ? !value.paused
        : !_waitsWithoutMedia &&
              (value.isRunning ||
                  waitsForOthers ||
                  pictureUp && value.opensPlaying);
    runs ? pause() : play();
  }

  /// Recovery waits, and the engine has nothing open: it was stopped under its
  /// picture, or gave the source up before it had one.
  bool get _waitsWithoutMedia {
    if (_stage != PlayerStage.playing) return false;
    if (_parked) return true;
    return switch (_policy.phase) {
      RecoveryPhase.checking ||
      RecoveryPhase.waiting ||
      RecoveryPhase.scheduled => engine.current.state == PlaybackState.failed,
      RecoveryPhase.watching || RecoveryPhase.gaveUp => false,
    };
  }

  /// The viewer scales the video in another way. Both the engine and what the
  /// screen draws, because which one does it depends on the platform. Best
  /// effort: an engine that can't leaves the picture as it was.
  void setFit(VideoFit fit) {
    if (_disposed) return;
    engine.setVideoFit(fit).ignore();
    _fit = fit;
    _changed();
  }

  /// What the system's media controls show of the title. The screen says it, in
  /// the viewer's language, before the first open and whenever it changes.
  void describe(MediaMetadata metadata) {
    if (_disposed) return;
    final title = _filmTitle;
    _metadata = metadata;
    _tellMetadata();
    if (_filmTitle != title) _tellFilmTitle();
  }

  void _tellMetadata() {
    final metadata = _metadata;
    if (metadata == null || metadata == _metadataTold) return;
    if (!engine.capabilities.mediaSession) return;
    _metadataTold = metadata;
    unawaited(engine.setMediaMetadata(metadata));
  }

  /// The viewer has taken the offer to start over, or sent it away. So has the
  /// offer of another device's place, which comes where that is.
  void dismissResumeHint() {
    if (_disposed) return;
    _showResumeHint = false;
    _endOffer();
    _changed();
  }

  /// Start over, on the resume hint: the same source, from its beginning.
  void startOverFromHint() {
    history.resumePosition = Duration.zero;
    unawaited(playback.seekTo(Duration.zero));
  }
}
