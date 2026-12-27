part of '../player_session.dart';

/// The watches of the second-by-second tick: a source that never shows a
/// picture, one whose picture stands still, and an engine that never says how
/// its own tries have ended.
extension _Watchdogs on PlayerSession {
  /// How long the current attempt has been running, on the wall clock.
  Duration get _attemptAge => clock.now().difference(_attemptStartedAt);

  /// How long the position has stood still.
  Duration get _stalledFor => _stallClock.stalledFor;

  /// Starts the first-frame watch for the attempt stamped [generation]:
  /// given up on after 30 s with no sign of progress, or 60 s whatever the
  /// progress; three minutes for a [torrent], waiting on pieces to seed (plan
  /// note 6). Judged on the watchdog's tick, whatever the engine reports: the
  /// stall watchdog stands down while the engine says paused or ended, and
  /// before [PlayerStage.playing], and a source stuck in any of those said
  /// "Opening…" for minutes.
  void _watchFirstFrame(int generation, {required bool torrent}) {
    _firstFrameGeneration = generation;
    _firstFrame = FirstFrameWatch(torrent: torrent);
  }

  /// One tick of the first-frame watch.
  void _checkFirstFrame() {
    final watch = _firstFrame;
    if (watch == null || _disposed) return;
    if (_sawFrames || _firstFrameGeneration != _generation) {
      _firstFrame = null;
      return;
    }
    // Off screen and unheard, parked, or behind what stands over the player:
    // the wait is nobody's, and starts over rather than giving up on a source
    // nobody is watching. The engine's own small window has a viewer.
    if (!_attended || _inPip && !_pipBeside || _parked || _hold != null) {
      watch.restart();
      return;
    }
    // What the opening attempt has to show for itself counts from the next tick
    // on.
    if (watch.verdict == FirstFrameVerdict.wait) {
      if (_handedToEngine) {
        final PlaybackValue(:phase, :buffered, :position) = playback.value;
        // It may have to read the film from its start to this place.
        if (position > Duration.zero && _attemptAge >= _kAsksAfter) {
          unawaited(_askForFigures());
        }
        watch.sample(
          OpeningSample(
            state: phase,
            buffered: buffered ?? Duration.zero,
            cameInAt: _cameInAt,
          ),
        );
      }
      return;
    }
    _firstFrame = null;
    _policy.engineFailed(FailureKind.unknown, film: _filmInParts);
    _onFailure(FailureSign.neverStarted, const NeverStartedFailure());
  }

  /// Starts the attempt's clocks. Called when an attempt begins and again when
  /// the engine is finally handed media.
  void _startAttemptClock() {
    _attemptStartedAt = clock.now();
    _stallClock.reset();
    _resetStallClock();
    _bufferedTo = Duration.zero;
    _bytesArrivedAt = _cameInAt = null;
    _reads.startOver();
    _lastSeekAt = null;
    _restsOnItsWay = false;
  }

  void _resetStallClock() {
    _stallClock.restart();
    _stallRestarted = true;
    _lastStallAction = StallAction.none;
  }

  /// The one thing that notices a source has gone quiet.
  ///
  /// An engine on a half-open socket may report neither an error nor an end. So
  /// the trigger is the position that stands still, whatever the engine says of
  /// itself.
  void _checkStall() {
    if (_disposed || _stage != PlayerStage.playing) return;
    final value = playback.value;
    // Recovery is under way: its own schedule runs, and a parked or
    // reopening source is not a stall.
    if (_policy.phase != RecoveryPhase.watching || _parked) {
      _restsOnItsWay |= _standsSinceSeek;
      _resetStallClock();
      return;
    }

    // A frozen position is only a stall if playback was supposed to be
    // happening. A deliberate pause, a backgrounded app and PiP all freeze it
    // legitimately - and the clock restarts with them, so ten minutes paused
    // is not ten minutes stalled the instant play resumes.
    final playbackExpected =
        _attended &&
        (!_inPip || _pipBeside) &&
        value.phase != PlaybackPhase.paused &&
        value.phase != PlaybackPhase.ended &&
        value.phase != PlaybackPhase.error;
    if (!playbackExpected) {
      // Clear the "Reconnecting" line here too: _resetStallClock zeroes the
      // action flag, so _onProgress would never see a recovery to clear it on.
      if (_lastStallAction != StallAction.none) _setStatus(null);
      _restsOnItsWay |= _standsSinceSeek;
      _resetStallClock();
      return;
    }
    // The way to a place goes on after a pause, and so does the time it gets.
    if (_restsOnItsWay) {
      _restsOnItsWay = false;
      _lastSeekAt = _attemptAge;
    }
    // A seek freezes the reported position on purpose: the demuxer has to
    // reposition and refill before it reports anything at the new place, and
    // on a slow source that outlasts the recover threshold. Measured from
    // before the seek it reads as a dead source, and the recovery reopens the
    // media - which is why a skip forward could end with the duration blank,
    // the position at zero and every track back at the engine's own choice.
    // The window restarts instead, so a source that really cannot deliver
    // after a seek is still caught, just measured from the seek.
    final seeks = playback.seekRequests;
    if (seeks != _seenSeekRequests) {
      _seenSeekRequests = seeks;
      _lastSeekAt = _attemptAge;
      if (_lastStallAction != StallAction.none) _setStatus(null);
      _resetStallClock();
      return;
    }

    // The position moved since the last tick, or the count started again since:
    // there is no stall.
    final moved = _stallClock.tick(value.position);
    final restarted = _stallRestarted;
    _stallRestarted = false;
    if (moved || restarted) return;

    // A source that has never shown a picture is the first-frame deadline's to
    // judge, on its own watch - see [_checkFirstFrame]. This one stands
    // down in exactly the states such a source gets stuck in.
    if (!_sawFrames) return;

    // The engine is trying again under the frozen picture: a line over the
    // last frame, cleared by the next movement - see [_onProgress].
    if (_policy.holdShows &&
        _lastStallAction == StallAction.none &&
        _stalledFor >= _kHoldSaysAfter) {
      _lastStallAction = StallAction.told;
      _setStatus(_holdNotice);
    }
    final afterSeek = _standsSinceSeek;
    if (_stalledFor >= _kAsksAfter) unawaited(_askForFigures());
    if (!afterSeek) unawaited(_lookAtSilence(value));
    final cameInAt = _cameInAt;
    final action = stallActionFor(
      stalledFor: _stalledFor,
      lastAction: _lastStallAction,
      recoverAfter: _attemptIsTorrent
          ? kTorrentStallRecoverAfter
          : kStallRecoverAfter,
      arriving: _bytesArriving,
      afterSeek: afterSeek,
      cameInAgo: cameInAt == null ? null : _attemptAge - cameInAt,
    );
    if (action != StallAction.recover) return;
    _resetStallClock();
    _lastStallAction = StallAction.recover;
    _onFailure(FailureSign.stalled, const StoppedRespondingFailure());
  }

  /// Whether the stall began with a seek - allowing for the one report of the
  /// target before the picture freezes - so it has its refill ahead of it.
  bool get _standsSinceSeek {
    final seekAt = _lastSeekAt;
    return seekAt != null &&
        _attemptAge - _stalledFor - seekAt <= _kAfterSeekSlack;
  }

  /// A film may stand on a connection that has died without a word, which no
  /// engine hears of. Its server is asked then, once for each such place. Where
  /// it answers, the film is loaded anew from there. A channel goes its own way.
  Future<void> _lookAtSilence(PlaybackValue value) async {
    final stream = _resolved?.streams.elementAtOrNull(_attemptIndex);
    if (stream == null ||
        _isLive ||
        _attemptIsTorrent ||
        !engine.capabilities.stats ||
        isUncheckableSource(stream) ||
        _stalledFor < _kSilentStand ||
        _attemptAge - (_bytesArrivedAt ?? Duration.zero) < _kSilence ||
        _asksSilent ||
        _silentAt == value.position) {
      return;
    }
    final (attempt, seeks) = (_generation, playback.seekRequests);
    bool isOver() =>
        _disposed ||
        attempt != _generation ||
        seeks != playback.seekRequests ||
        playback.value.position != value.position ||
        playback.value.paused ||
        _bytesArriving ||
        _parked ||
        _linkAsk != null ||
        _policy.engineHolds ||
        _policy.phase != RecoveryPhase.watching;
    // One that can't tell is waited for as long as ever.
    Future<bool> isSilent() async =>
        (await engine.stats()).extra['networkBytesPerSecond'] == '0';
    if (isOver()) return;
    _asksSilent = true;
    try {
      if (!await isSilent() || isOver()) return;
      _silentAt = value.position;
      final result = await _read(sourceCheckProvider)(stream);
      final isThere =
          result.kind == CheckClass.answers &&
          (!result.isPage || _isIntercepted(_attemptIndex));
      // It may have begun to come again meanwhile.
      if (!isThere || isOver() || !await isSilent() || isOver()) return;
    } on Object {
      return;
    } finally {
      _asksSilent = false;
    }
    _resetStallClock();
    _lastStallAction = StallAction.recover;
    _onFailure(FailureSign.stalled, const StoppedRespondingFailure());
  }

  /// The net under an engine that tries again by itself: it promises to play on
  /// or to give up, and without that word the film would wait for ever. By a
  /// count of its own: the stall's rests as soon as recovery is under way.
  void _checkEngineHold() {
    // While a new link is asked for the engine has been let go of.
    if (_disposed || !_policy.engineHolds || _linkAsk != null) return;
    // It may have to read the film from its start to where that broke off.
    if (!playback.value.paused) unawaited(_askForFigures());
    final cameInAt = _cameInAt;
    final due = _policy.nextDue;
    final overdue = _policy.engineStands(
      waitedFor: !playback.value.paused,
      seeks: playback.seekRequests,
      arriving: cameInAt != null && _attemptAge - cameInAt <= _kArrivalWindow,
    );
    // A pause stops the checks, and its end starts them.
    if (due != _policy.nextDue) _armRecoveryTimer();
    if (!overdue) return;
    _onFailure(FailureSign.stalled, const StoppedRespondingFailure());
  }

  /// Whether the source has delivered anything in the last few seconds.
  ///
  /// A frozen picture over a source still delivering is a refill - a seek
  /// fetching its keyframe run-up and a fresh buffer - not a source gone
  /// quiet. A few seconds rather than one tick, because bytes come in bursts.
  bool get _bytesArriving {
    final at = _bytesArrivedAt;
    return at != null && _attemptAge - at <= _kArrivalWindow;
  }
}
