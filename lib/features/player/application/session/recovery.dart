part of '../player_session.dart';

/// The record's word for an open behind a part that a film's server doesn't
/// have ([ReopenSource.pastHole]).
const String _kPastHole = 'past-hole';

/// How long nothing has to come of a source until that can be for the way there,
/// and not for a line that was gone for a moment.
const Duration _kNothingCame = Duration(seconds: 10);

/// Why a link opens once more through the app's proxy, before what for.
const String _kSecondWay = 'proxy-';

/// The record's word for a page in the film's place.
const String _kPageForLog = 'a web page';

/// What happens when a source fails: [RecoveryPolicy] decides, and this carries
/// it out.
extension _Recovery on PlayerSession {
  /// The attempt failed, noticed by [sign] (spec 2, *Detection*), and
  /// recovery decides what happens next. [failure] is what the viewer is told
  /// if it comes to a failover or the failed screen. With [pauseNoted] it is a
  /// while ago, and whether it was paused then is known. [networkChanged] as in
  /// [RecoveryPolicy.failed].
  void _onFailure(
    FailureSign sign,
    PlayerFailure failure, {
    bool pauseNoted = false,
    bool networkChanged = false,
  }) {
    if (_disposed || _resolved == null) return;
    if (_linkAsk case final ask?) {
      // A new link is being asked for: this one is what comes without it. The
      // first failure is what the ask was sent for.
      if (ask.stillOpening) {
        ask
          ..stillOpening = false
          ..withoutHelp = () => _onFailure(sign, failure, pauseNoted: true);
      }
      return;
    }
    _tellOfJump();
    final before = _policy.phase;
    final step = _policy.failed(
      sign,
      detail: failure,
      networkChanged: networkChanged,
    );
    if (step is Carry && _policy.phase == before) {
      // Nothing new to recover: the check while opening has nowhere proven
      // to go, or this attempt's failure was already reported. A stalled
      // player that then errors is one failure, and its second report must
      // not move what the first one set, such as the viewer's pause.
      return;
    }
    // Recovery has the attempt now: nothing is opening for the first-frame
    // watch to judge, and what comes next is not up to a hold.
    _firstFrame = null;
    _heldAttempt = null;
    final torrent = this.torrent.status;
    _log.error(
      failure.code,
      sign: sign.name,
      torrent: _attemptIsTorrent && torrent != null
          ? <String, Object?>{
              'peers': torrent.peers,
              'totalPeers': torrent.totalPeers,
              'loadedMb': torrent.loadedBytes ~/ (1 << 20),
            }
          : null,
    );
    _lastFailureDetail = failure;
    if (!pauseNoted) _notePauseAtFailure();
    // A source that failed is parked while recovery checks and waits: its
    // engine has given it up. A stall keeps its engine, which may yet ride it
    // out. Over a film the bars stay as long as recovery is at its source. A
    // channel is mostly back in a moment, so there they stay until recovery has
    // to wait. One that has just opened again and shown nothing has had that
    // moment.
    final recovering =
        _policy.phase != RecoveryPhase.watching &&
        _policy.phase != RecoveryPhase.gaveUp;
    // The failure's not-playing edge let the display sleep (see
    // [_syncPlayingState]), and recovery can wait minutes over the picture: a
    // phone that slept through "Waiting for network…" came back to sound on a
    // dark screen. The failed screen lets it sleep again ([_fail]).
    // A paused film leaves it asleep.
    if (recovering && _playsAfterFailure) unawaited(system.keepScreenOn(true));
    // An engine that tries by itself is kept too.
    if (recovering &&
        sign != FailureSign.stalled &&
        pictureUp &&
        !_policy.engineHolds) {
      _park(staysUp: !isLive || _sawFrames && _foreground && step is! WaitHere);
    }
    _run(step);
  }

  void _notePauseAtFailure() {
    _pauseRequestsAtFailure = playback.pauseRequests;
    final pausedByLeaving = _away && _playedAsLeft && !_playsBehindApps;
    _pausedAtFailure = _handedToEngine
        ? playback.value.paused && !pausedByLeaving
        : !_opensPlaying;
  }

  /// Whether what recovery opens next plays: the viewer's pause outlives a
  /// failure, one asked for since and the one before. An engine that is still
  /// at its source says itself what the viewer wants: they may have paused and
  /// played on in the meantime.
  bool get _playsAfterFailure => _policy.engineHolds && !_parked
      ? !playback.value.paused
      : playback.pauseRequests == _pauseRequestsAtFailure && !_pausedAtFailure;

  /// The viewer's jumps count for recovery: before it hears of anything else.
  void _tellOfJump() {
    final seeks = playback.seekRequests;
    if (seeks == _jumpsTold) return;
    _jumpsTold = seeks;
    if (_viewerSought && !_isLive) _policy.jumped();
  }

  /// Parks the failed source: the engine has given it up, and opened again,
  /// even paused, it would only fail again. So it is let go, and the start-up
  /// view covers the wait. [stillPlays] is for a source that hasn't failed, and
  /// has to stop wherever it plays.
  ///
  /// With [staysUp] the bars stay over the wait instead, and the last picture
  /// under them where the engine keeps it: a stop would take it away, and the
  /// next open replaces what is left.
  void _park({bool stillPlays = false, bool staysUp = false}) {
    final resolved = _resolved;
    if (_lastOpen == null || resolved == null || _parked) return;
    _parked = true;
    // Under the start-up view's source line.
    _setFailReason(_lastFailureOf(resolved.streams[_attemptIndex]));
    // The failed source can still be reported on, and one already on its way,
    // saying playing, would read as a new attempt's.
    _handedToEngine = false;
    // Whatever it still tried by itself.
    _policy.engineLetGo();
    staysUp ? _staysUp() : _setKeptPicture(false);
    _setSawFrames(false);
    // After the frame flag: a film that stops over a picture lets the display
    // sleep ([_syncPlayingState]).
    if (staysUp) playback.letGo(isLive: isLive, paused: !_playsAfterFailure);
    // One that hasn't given it up has to, as where a check has refused its link.
    if (staysUp && !_engineHasIt && _engineKeepsPicture) return;
    if (stillPlays || !_stopEndsMore) unawaited(engine.stop());
  }

  /// Whether the engine is still at what it was given.
  bool get _engineHasIt => switch (engine.current.state) {
    PlaybackState.opening ||
    PlaybackState.buffering ||
    PlaybackState.ready => true,
    PlaybackState.idle || PlaybackState.failed || PlaybackState.ended => false,
  };

  /// Whether the engine leaves the last picture on the screen while what plays
  /// opens again. With the app out of sight it is gone when that is back.
  bool get _engineKeepsPicture =>
      _foreground && playback.capabilities.keepsPicture;

  /// Lets the bars stay while the same source opens again by itself, until its
  /// new picture is there: a film's for as long as recovery is at it, for the
  /// viewer has a place in it. A channel's for [kPictureHeldFor] in all, from the
  /// failure on and through the open that follows it: it goes on wherever it is
  /// by then.
  void _staysUp() {
    _setKeptPicture(true);
    if (isLive) _heldPicture ??= Timer(kPictureHeldFor, _dropHeldPicture);
  }

  /// A channel has no new picture yet, and the start-up view says how it stands.
  void _dropHeldPicture() {
    if (_disposed || _heldPicture == null) return;
    _setKeptPicture(false);
    // Nobody has stopped it yet.
    if (_parked && !_stopEndsMore) unawaited(engine.stop());
  }

  /// Whether a stop would take more than the film: behind other apps it ends
  /// the playing there until the app is back, and it may close the engine's
  /// small window. What waits for its source there keeps both, and the next
  /// open replaces what the engine has.
  bool get _stopEndsMore => !_foreground || _pipBeside;

  /// Acts on what recovery asked for, then arms its next wake-up.
  void _run(RecoveryStep step) {
    if (_disposed) return;
    final resolved = _resolved;
    switch (step) {
      case Carry():
        break;
      case RunCheck(:final source):
        unawaited(_runCheck(source));
      case ReopenSource(
        :final source,
        :final live,
        :final keepPicture,
        :final pastHole,
        :final isFar,
      ):
        _log.waitEnd();
        if (!keepPicture && resolved != null) {
          _setFailReason(_lastFailureOf(resolved.streams[source]));
        }
        unawaited(
          _openAttempt(
            source,
            startAt: pastHole ?? (live ? Duration.zero : _reopenTarget(source)),
            reason: pastHole != null
                ? _kPastHole
                : live
                ? 'reconnect'
                : 'retry',
            keepPicture: keepPicture,
            autoPlay: _playsAfterFailure,
            notice: const ReconnectingNotice(),
            leavesMinuteOut: isFar,
          ),
        );
      case FailOverTo(:final source, :final detail, revert: false)
          when _refusesPlace.isNotEmpty &&
              _probes[source] == ProbeOutcome.unseekable:
        // It would begin anew as well, and comes behind the one that waits.
        _beginAsItCan(_reasonOf(detail));
      case FailOverTo(:final source, :final detail, :final revert):
        _log.waitEnd();
        _failOverTo(source, _reasonOf(detail), revert: revert);
      case WaitHere(:final label):
        _dropHeldPicture();
        _log.wait(
          label: label.name,
          positionMs: _reopenTarget().inMilliseconds,
        );
      case EndHere(:final length, :final cutShort):
        _log.waitEnd();
        // Nothing opens again.
        playback.hasAgain();
        // The card comes over the film's end, and not over a start.
        _setKeptPicture(true);
        _setStatus(null);
        cutShort ? _endsShort() : _finished(length, length);
      // A long list can use up the session's reopens before it ends. So can one
      // source in a long evening, and whoever was watching that keeps the place.
      case GiveUp(:final cause, :final detail)
          when (cause == GiveUpCause.noSourceLeft || !_hasWatched) &&
              (_refusesPlace.isNotEmpty ||
                  _deferred.isNotEmpty ||
                  _breaksAtPlace.isNotEmpty):
        _beginAsItCan(_reasonOf(detail));
      case GiveUp(:final cause, :final detail):
        _log
          ..waitEnd()
          ..gaveUp(cause: cause.name);
        _giveUp(_reasonOf(detail));
    }
    _syncRecoveryLabel();
    _armRecoveryTimer();
  }

  /// The last resort: the film from its start, or else a mirror of which only a
  /// part plays, or one that breaks off somewhere. That one goes to where the
  /// viewer has gone back to, if they have.
  void _beginAsItCan(PlayerFailure failure) {
    _log.waitEnd();
    if (_choosing != null) {
      _markFailed(_attemptIndex, failure);
      return _rest();
    }
    final next =
        _refusesPlace.firstOrNull ??
        _deferred.firstOrNull ??
        _breaksAtPlace.keys.first;
    if (_refusesPlace.contains(next)) _fromStart.add(next);
    final broke = _breaksAtPlace[next];
    if (broke != null) {
      _beganAnew[next] = broke;
      // It names the place that the film doesn't go on from now.
      _showResumeHint = false;
    }
    _letPlayAsItCan(next);
    _policy.reset();
    _failOverTo(next, failure, revert: false, reason: 'degraded');
  }

  /// Why the source playing is given up: [detail], unless more is known by now.
  ///
  /// Recovery only ever hands back what it was handed, and [_onFailure] hands
  /// it a PlayerFailure. That is what was noticed first. Where it only says
  /// that nothing more came, what the server has told the check since tells the
  /// viewer why.
  PlayerFailure _reasonOf(Object detail) {
    final failure = detail as PlayerFailure;
    final onlyStopped = switch (failure) {
      EngineErrorFailure(description: null) ||
      NoAnswerFailure() ||
      NeverStartedFailure() ||
      StoppedRespondingFailure() ||
      NetworkDroppedFailure() ||
      LiveFeedDroppedFailure() ||
      EndedBeforePlayingFailure() ||
      EndedEarlyFailure() => true,
      _ => false,
    };
    if (onlyStopped && _foundNotSafe) return const NotSafeFailure();
    // To an engine a page is a film of a kind that it can't play.
    if (_isAtPage && (onlyStopped || failure is UnsupportedSourceFailure)) {
      return LinkGoneFailure(
        _kPageForLog,
        notRenewed: _notRenewed.contains(_attemptIndex),
      );
    }
    if (onlyStopped && _probes[_attemptIndex] == ProbeOutcome.notVideo) {
      return const UnsupportedSourceFailure('not a video');
    }
    // The engine's words are nothing for the viewer, and this is.
    if (_foundNobody &&
        (failure is EngineErrorFailure || failure is EndedEarlyFailure)) {
      return const NoAnswerFailure();
    }
    final gone = switch (failure) {
      LinkGoneFailure(:final forTheLog) => forTheLog,
      _ when onlyStopped && _foundGone => failure.code,
      _ => null,
    };
    return gone == null
        ? failure
        : LinkGoneFailure(
            gone,
            notRenewed: _notRenewed.contains(_attemptIndex),
          );
  }

  /// Whether the server of what plays gives out a web page in the film's place.
  bool get _isAtPage =>
      _probes[_attemptIndex] == ProbeOutcome.notVideo &&
      !_isIntercepted(_attemptIndex) &&
      switch (_resolved?.streams.elementAtOrNull(_attemptIndex)) {
        final playing? => !isKnownArchive(playing.url),
        null => false,
      };

  /// Checks [source]'s server for recovery and tells it what came back.
  Future<void> _runCheck(int source) async {
    final resolved = _resolved;
    if (resolved == null || source < 0 || source >= resolved.streams.length) {
      return;
    }
    final generation = _checkGeneration;
    CheckResult result;
    try {
      result = await _read(sourceCheckProvider)(resolved.streams[source]);
    } on Object {
      result = const CheckResult(
        kind: CheckClass.network,
        outcome: ProbeOutcome.unhealthy,
        fault: NetworkFault.other,
      );
    }
    if (_disposed || generation != _checkGeneration) return;
    _log.check(
      sourceIndex: source,
      kind: result.kind.name,
      status: result.status,
      fault: result.fault?.name,
      ms: result.elapsed.inMilliseconds,
    );
    if (result.isArchive) _onProbe(_resolveGeneration, source, result.outcome);
    if (source == _attemptIndex) _heardNobody(result.fault);
    result = await _throughSignIn(source, result);
    if (_disposed || generation != _checkGeneration) return;
    if (source == _attemptIndex) {
      _noteWholeFile(result);
      // While all is well it is no answer to why something failed later.
      final failed = _policy.phase != RecoveryPhase.watching;
      _foundGone =
          failed && result.kind == CheckClass.gone && !result.isArchive;
      _foundNotSafe = failed && result.fault == NetworkFault.certificate;
      _foundNobody = failed && result.kind == CheckClass.network;
    }
    // The app went away and came back, and recovery asks anew: the links that
    // are being asked for come first.
    if (_linkAsk != null) return;
    if (source == _attemptIndex && _isLeftToParts(result)) {
      return _opensSecondWay(ProxyReason.parts);
    }
    void goOn() {
      _run(_policy.checked(source, result));
      _mindSpareLink();
    }

    if (source == _attemptIndex &&
        (result.kind == CheckClass.answers && _policy.leapsInVain ||
            _maybeRenewed(
              result,
              played: _playedRows.contains(source),
              isOwnPage: !_isIntercepted(source),
            )) &&
        _policy.phase != RecoveryPhase.watching &&
        !_policy.leavesToEngine(result) &&
        _askForLinkAgain(withoutHelp: goOn)) {
      return;
    }
    goOn();
  }

  /// What [result] says of the source that failed: its server may send the
  /// whole file, whatever part it is asked for. An engine can know that by
  /// itself (`FailureKind.wholeFileOnly`), and nothing is checked then.
  void _noteWholeFile(CheckResult result) {
    final source = _attemptIndex;
    if (result.kind != CheckClass.answers ||
        _fromStart.contains(source) ||
        _tookPlace.contains(source) ||
        _reopenTarget(source) <= Duration.zero) {
      return;
    }
    final askedForPlace = _givenStart != null;
    // One that failed at its start had its try. Unless it has played since, or
    // the network was away.
    if (!askedForPlace && !_playedRows.contains(source) && !_policy.waited) {
      return;
    }
    // One that sent us the film's middle is asked for the place first.
    if (!askedForPlace && _sentMiddle.contains(source)) return;
    final knownBefore = _probes[source] == ProbeOutcome.unseekable;
    final sendsWhole =
        result.outcome == ProbeOutcome.unseekable ||
        (askedForPlace ? result.sentWhole : knownBefore);
    if (sendsWhole) _noteSendsWhole(source);
  }

  /// The engine's own word for it, of the source that failed.
  void _noteRefusesPlace() {
    final source = _attemptIndex;
    _noteSendsWhole(
      source,
      hadItsTry: _givenStart == null && !_playedRows.contains(source),
    );
  }

  /// The source that failed did so for what its file is, with [httpStatus] where
  /// its server's answer says it. Where that was at the place the film was left
  /// at before, the file can be good up to there. An engine may show a picture or
  /// two before it comes to the break. One that breaks in the film's first moments
  /// has nothing to begin for, nor has what is no film at all, and who has jumped
  /// on from that place chose the one where it broke.
  void _noteBreaksAtPlace(int? httpStatus) {
    final source = _attemptIndex;
    final hasNoSuchPart = httpStatus == HttpStatus.requestedRangeNotSatisfiable;
    final (place, leftAt) = (_givenStart, history.initialResume?.position);
    final moments = _policy.limits.healthyPlayback;
    if ((httpStatus == null || hasNoSuchPart) &&
        _probes[source] != ProbeOutcome.notVideo &&
        place != null &&
        leftAt != null &&
        place > moments &&
        (place - leftAt).abs() < moments &&
        history.resumePosition - place < moments &&
        !_isLive &&
        !_hasWatched &&
        !_beganAnew.containsKey(source)) {
      _breaksAtPlace[source] = place;
    }
  }

  /// The engine can't open the source that failed by itself, and the app's
  /// proxy may ([secondWayFor]): the same link opens once more that way, at the
  /// same place. False when nothing speaks for it. One that came through the
  /// proxy has had its try.
  bool _takesSecondWay(FailureKind kind, int? httpStatus) {
    final last = _lastOpen;
    final source = last?.source;
    if (source is! RemoteSource ||
        last?.delivery.via != AppRoute.direct ||
        // A check has refused the link meanwhile, and a new one is asked for.
        _linkAsk != null) {
      return false;
    }
    final reason =
        // What we asked beside the engine is the likeliest reason of all.
        _refusedWhileMeasured(httpStatus) ??
        secondWayFor(
          source,
          _deliveredTo ?? engine.capabilities,
          kind: kind,
          httpStatus: httpStatus,
          hasPlayed: _playedRows.contains(_attemptIndex),
        );
    if (reason == null) return false;
    _opensSecondWay(reason);
    return true;
  }

  /// Whether the server that gives our check a part of the film, by [result], may
  /// refuse how the engine asks: that has heard no answer at all, and has shown
  /// nothing of the source. Some hang up on whoever wants all of a film, or much
  /// of it. The proxy asks otherwise. Once for each link: it comes through there
  /// from then on. After a wait it was the network that had gone. And where the
  /// engine has heard nothing for long ([_kNothingCame]) a source that is left
  /// comes before that.
  bool _isLeftToParts(CheckResult result) {
    final last = _lastOpen;
    final source = last?.source;
    return _unanswered == _generation &&
        _policy.phase != RecoveryPhase.watching &&
        !_policy.waited &&
        result.kind == CheckClass.answers &&
        result.outcome == ProbeOutcome.healthy &&
        result.status == HttpStatus.partialContent &&
        (_attemptAge < _kNothingCame || !_hasSourceLeft) &&
        source is RemoteSource &&
        mayHaveOtherForm(source) &&
        !isLoopback(source.uri) &&
        last?.delivery.via == AppRoute.direct &&
        !_playedRows.contains(_attemptIndex) &&
        !_handedBack &&
        _attended;
  }

  /// The engine has given up on a source of which nothing has come, as an answer
  /// or as a picture, for [_kNothingCame]. In some networks IPv6 takes a
  /// connection and leads nowhere, and an engine may stay with it. True where that
  /// can be: the proxy opens the same link over IPv4 then, if its server answers
  /// there, and [otherwise] follows if not. A source that is left comes before
  /// that, and each link is asked about once.
  bool _isLeftToIPv4(
    FailureKind kind,
    int? httpStatus, {
    required void Function() otherwise,
  }) {
    final last = _lastOpen;
    final source = last?.source;
    if (kind != FailureKind.network ||
        httpStatus != null ||
        source is! RemoteSource ||
        source.interceptorHandle != null ||
        isLoopback(source.uri) ||
        last?.delivery.via != AppRoute.direct ||
        // The viewer's own service gives IPv4 alone, and the system's isn't to
        // hear of the name.
        _dohUrl != null ||
        _hasShown ||
        !_hasNetwork ||
        _linkAsk != null ||
        _attemptAge < _kNothingCame ||
        _askedOverIPv4 == source.uri ||
        _policy.onTrial ||
        _hasSourceLeft) {
      return false;
    }
    _askedOverIPv4 = source.uri;
    // Nothing is opening meanwhile for this one to judge.
    _firstFrame = null;
    unawaited(_lookForIPv4(source.uri, otherwise));
    return true;
  }

  Future<void> _lookForIPv4(Uri server, void Function() otherwise) async {
    final (generation, attempt) = (_checkGeneration, _generation);
    final answers = await _read(answersOverIPv4Provider)(server);
    if (_disposed || generation != _checkGeneration || attempt != _generation) {
      return;
    }
    // A new link may be on its way by now, and nothing opens for nobody.
    answers && _linkAsk == null && !_handedBack && _attended
        ? _opensSecondWay(ProxyReason.silence)
        : otherwise();
  }

  /// Whether another source than the one that plays hasn't failed yet.
  bool get _hasSourceLeft {
    final count = _resolved?.streams.length ?? 0;
    return Iterable<int>.generate(count)
        .any((row) => row != _attemptIndex && !_policy.isFailed(row));
  }

  /// Opens what has failed once more through the app's proxy, for [reason].
  void _opensSecondWay(ProxyReason reason) {
    _secondWays[_attemptIndex] = reason;
    // Otherwise recovery noted it as the failure came.
    if (_policy.phase == RecoveryPhase.watching) _notePauseAtFailure();
    _log.waitEnd();
    unawaited(
      _openAttempt(
        _attemptIndex,
        startAt: _reopenTarget(),
        reason: '$_kSecondWay${reason.name}',
        keepPicture: true,
        autoPlay: _playsAfterFailure,
      ),
    );
  }

  /// The server of [source] sends its film only from the start, whatever was
  /// found before. One open there is worth a try, and only one: none where it
  /// [hadItsTry], as one that failed at its start had.
  void _noteSendsWhole(int source, {bool hadItsTry = false}) {
    _tookPlace.remove(source);
    _sentMiddle.remove(source);
    if (!hadItsTry && !_fromStart.contains(source)) _refusesPlace.add(source);
    if (_probes[source] != ProbeOutcome.unseekable) {
      _onProbe(_resolveGeneration, source, ProbeOutcome.unseekable);
    }
  }

  /// Moves to another source: the start-up view names it (spec 2: "The
  /// start-up view appears only for a failover to another source, where it
  /// shows which one"). [reason] is the record's.
  void _failOverTo(
    int index,
    PlayerFailure failure, {
    required bool revert,
    String? reason,
  }) {
    final resolved = _resolved;
    if (resolved == null) return;
    _markFailed(_attemptIndex, failure);
    if (_choosing != null) return _rest();
    // The viewer hasn't asked for the one that failed, and the film goes on where
    // it was. That is said only to whoever has heard of the change.
    final change = _slowChange;
    final unasked =
        revert && {change?.to, _wentForSound}.contains(_attemptIndex);
    if (revert) {
      if (!unasked || (change?.said ?? false)) {
        _notify(const SourceRestoredNotice());
      }
    } else if (index != _attemptIndex) {
      // Failover is otherwise silent: the engine is quietly handed a
      // different URL behind a frame that has stopped moving. This says
      // why, until the next source produces a frame - naming the source it
      // is about, because the line above it names the next one.
      _setFailReason((
        source: resolved.streams[_attemptIndex],
        failure: failure,
      ));
    }
    unawaited(
      _openAttempt(
        index,
        startAt: _reopenTarget(index),
        reason: reason ?? (revert ? 'revert' : 'failover'),
        keepPicture: unasked,
        autoPlay: _playsAfterFailure,
      ),
    );
  }

  /// Recovery gave up: the failed screen, which still offers Retry.
  void _giveUp(PlayerFailure failure) {
    final resolved = _resolved;
    if (resolved == null) return;
    _markFailed(_attemptIndex, failure);
    // Say what actually went wrong: a single-source channel refused for DRM
    // should name the scheme rather than just count to one.
    _fail(NoSourcesPlayableFailure(resolved.streams.length, reason: failure));
  }

  /// Arms the one timer recovery asks for, at its next due time.
  void _armRecoveryTimer() {
    _keepAwakeThroughWait();
    _recoveryTimer?.cancel();
    _recoveryTimer = null;
    // What it would wake up for waits for the new link.
    if (_linkAsk != null) return;
    final due = _policy.nextDue;
    if (due == null || _disposed) return;
    final wait = due.difference(clock.now());
    _recoveryTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
      _recoveryTimer = null;
      // A page that leaves opens nothing more.
      if (!_disposed && !_handedBack) _run(_policy.due());
    });
  }

  /// Lets the display sleep once a wait over the picture has lasted
  /// [kWaitKeepsAwakeFor]: a played source whose server never answers waits
  /// for ever (spec 2), and a phone left on "Reconnecting…" shouldn't stay lit
  /// all night. Its next playing edge takes the lock again.
  void _keepAwakeThroughWait() {
    if (_policy.label == RecoveryLabel.none) {
      _waitAwake?.cancel();
      _waitAwake = null;
      return;
    }
    _waitAwake ??= Timer(kWaitKeepsAwakeFor, () {
      if (_disposed || _policy.label == RecoveryLabel.none) return;
      unawaited(system.keepScreenOn(false));
    });
  }

  /// The pill over the picture, from recovery's label. Nothing when it has no
  /// label: the open that follows a step sets its own line.
  void _syncRecoveryLabel() {
    switch (_policy.label) {
      case RecoveryLabel.reconnecting:
        _setStatus(const ReconnectingNotice());
      case RecoveryLabel.waitingForNetwork:
        _setStatus(_noNetworkNotice);
      case RecoveryLabel.none:
        break;
    }
  }

  /// The line over a picture that stands while its source is tried again:
  /// "Waiting for network…" while there is none, or that the Wi-Fi wants a
  /// sign-in, else "Reconnecting…".
  PlayerNotice get _holdNotice =>
      _policy.offline ? _noNetworkNotice : const ReconnectingNotice();

  PlayerNotice get _noNetworkNotice =>
      _signInWanted ? const SignInNotice() : const WaitingForNetworkNotice();

  /// Records that row [index] was opened and would not play, and why, for the
  /// source lists to say so.
  void _markFailed(int index, PlayerFailure failure) {
    if (_disposed) return;
    _failedRows.add(index);
    _rowFailures
      ..remove(index)
      ..[index] = failure;
    _changed();
    _publishPanelData();
  }

  /// The last failure as [source]'s, for [_setFailReason], while the same source
  /// is tried again: its link isn't called gone as long as it may still play.
  ({StreamResult source, PlayerFailure failure})? _lastFailureOf(
    StreamResult source,
  ) => switch (_lastFailureDetail) {
    null => null,
    LinkGoneFailure(:final forTheLog) => (
      source: source,
      failure: EngineErrorFailure.ofThePort(forTheLog),
    ),
    final failure => (source: source, failure: failure),
  };

  void _fail(PlayerFailure failure) {
    if (_disposed) return;
    // A failure ends the open chain as a new attempt does: an open still
    // waiting on the engine's answer returns when it comes, instead of setting
    // the playing stage over the failed one.
    _generation++;
    _dropLinkAsk();
    question.leave();
    _endChoosing();
    _log.error(failure.code);
    // Nothing is opening any more, so nothing has a first frame to be late for.
    _firstFrame = null;
    // A source given up on must not start behind the failed frame: the engine
    // may still be trying to open it. Its last report, without a track, says
    // nothing about what the viewer chose: Retry and a pick go on with that.
    _handedToEngine = false;
    _endLoadWatch();
    unawaited(engine.stop());
    // Same rule as [_showEnded] and [_setSawFrames]: the failed frame unmounts
    // the whole controls subtree, so the chip that undoes the lock goes with
    // it and Back would do nothing on the first press.
    _setKeptPicture(false);
    _clearLock();
    // Nothing plays here: the display may sleep. Retry and a pick take the
    // wakelock again as they open.
    unawaited(system.keepScreenOn(false));
    // Retry goes on from what is stored, and that can be minutes behind.
    history.flush();
    _stage = PlayerStage.failed;
    // Resolution itself can fail before anything opened. A pick from the
    // failed stage is a fresh open, not a choice for a resolve that is over.
    _awaitingFirstOpen = false;
    _failure = failure;
    // The failed frame says it in [_failure]; carried past here it would
    // resurface under the next hand-picked source's line.
    _failReason = null;
    // Before the screen hears of it, or that would still show the film's own
    // full screen.
    _takeFilmAway();
    _changed();
    // Nothing is playing any more, so the panel's tick has to go out - the
    // last publish was [_openAttempt]'s, naming the candidate that just died.
    _publishPanelData();
    _signInLost = false;
    _canBeSignIn(failure)
        ? unawaited(_askOfSignIn(anew: true))
        : _endSignInWait();
  }

  /// Tells recovery when the device's network goes and comes back (spec 2:
  /// "Check at once when connectivity changes"), starting from [first], the
  /// session's one question at its start. Every change also keeps [_metered]
  /// current, the way `isOnMeteredNetwork` reads it, and the QoE log records
  /// the first answer and every change.
  ///
  /// A stall already ten seconds old when the network comes back, or gives way
  /// to another one, is recovery's at once: the connection it waits on died
  /// with the network. Not while the source delivers, as a slow one does for
  /// longer than that before its film moves.
  void _listenForConnectivity(Future<List<ConnectivityResult>> first) {
    unawaited(
      first.then((results) {
        // The network this player opened on, unless a change came first.
        if (!_disposed && _network == null) _hearNetwork(results);
      }, onError: (Object _) {}),
    );
    _connectivity = Connectivity().onConnectivityChanged.listen((results) {
      _metered = Future<bool>.value(
        results.contains(ConnectivityResult.mobile),
      );
      if (_disposed) return;
      final before = _network;
      // Before anything opens in it.
      if (before != null &&
          !const SetEquality<ConnectivityResult>().equals(
            before.toSet(),
            results.toSet(),
          )) {
        _read(proxiedServersProvider).changesNetwork();
      }
      _hearNetwork(results);
      // None that was there is another network too.
      final lost =
          before != null && before.any((had) => !results.contains(had));
      if (_isOnline(results) && lost) _leaveLostConnection();
    });
  }

  /// The device has another network: a stall of ten seconds waits on a
  /// connection that died with the one before.
  void _leaveLostConnection() {
    if (_bytesArriving ||
        !_attended ||
        _stage != PlayerStage.playing ||
        _policy.phase != RecoveryPhase.watching ||
        _stalledFor < kStallOfLostNetwork) {
      return;
    }
    _onFailure(
      FailureSign.stalled,
      const NetworkDroppedFailure(),
      networkChanged: true,
    );
  }

  /// Whether [results] name a connection.
  static bool _isOnline(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);

  /// Takes [results], the newest word on the network, at once. Only Windows'
  /// "none" waits until the device was asked for an address, which it has
  /// behind a VPN or a firewall that spoils Windows' guess; a newer word that
  /// came meanwhile stands.
  void _hearNetwork(List<ConnectivityResult> results) {
    _network = results;
    _isAddressAsked = false;
    switch (_read(offlineProbeProvider).isNone(results)) {
      case final bool none:
        _tellNetwork(results, online: !none);
      case final Future<bool> asked:
        _isAddressAsked = true;
        unawaited(
          asked.then((none) {
            if (_disposed || !identical(_network, results)) return;
            _isAddressAsked = false;
            _tellNetwork(results, online: !none);
          }),
        );
    }
  }

  /// Asks for the address once more while something is waited for: by recovery,
  /// by the engine under a line that says so, or for a sign-in. Windows' "none"
  /// may stay all the time, as behind a VPN, and nothing is said then when the
  /// connection itself goes, or comes back.
  void _askForAddressAgain() {
    final results = _network;
    if (_isAddressAsked || results == null || _isOnline(results)) return;
    final isWaiting = switch (_policy.phase) {
      RecoveryPhase.checking ||
      RecoveryPhase.waiting ||
      RecoveryPhase.scheduled => true,
      RecoveryPhase.watching ||
      RecoveryPhase.gaveUp => _lastStallAction == StallAction.told,
    };
    if (!isWaiting && !_signInWanted && !_signInLost) return;
    final asked = _read(offlineProbeProvider).isNone(results);
    // Where no address counts, the system says so itself when it is over.
    if (asked is! Future<bool>) return;
    _isAddressAsked = true;
    unawaited(
      asked.then((none) {
        if (_disposed || !identical(_network, results)) return;
        _isAddressAsked = false;
        if (none != _hasNetwork) return;
        _tellNetwork(results, online: !none);
        if (!none) _leaveLostConnection();
      }),
    );
  }

  void _tellNetwork(List<ConnectivityResult> results, {required bool online}) {
    _hasNetwork = online;
    qoe.network(results, online: online);
    _onNetworkForSignIn();
    _run(_policy.connectivity(online: online && !_signInWanted));
    // A line that is up already says from now on what is waited for.
    if (_lastStallAction == StallAction.told) _setStatus(_holdNotice);
    _changed();
  }
}
