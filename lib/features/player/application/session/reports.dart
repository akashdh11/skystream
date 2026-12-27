part of '../player_session.dart';

/// The way to the place that another device told as a share of the title.
enum _ShareWay {
  /// There is no such place, or this attempt is past it.
  none,

  /// How long the title is isn't known yet.
  unknown,

  /// The player has sent the engine there.
  underWay,
}

/// What the engine reports, and what follows from it.
extension _Reports on PlayerSession {
  /// Samples progress, and only while playback is genuinely running.
  ///
  /// What comes before the engine has the new media still describes the last
  /// one.
  void _onPlaybackValue() {
    if (_disposed) return;
    _noteLighter();
    final value = playback.value;
    _tellOfJump();
    final wasPaused = _pausedAt != null;
    if (wasPaused && !value.paused) {
      // From the notification, say, with nobody at the player before.
      viewerIsThere();
      _catchUp(value);
    }
    _pausedAt = value.paused ? _pausedAt ?? clock.now() : null;
    if (_isLeaving && value.paused && !wasPaused) {
      _ownPause?.cancel();
      _ownPause = Timer(_kEnginesOwnPause, _runNews.tell);
    }
    final dormant = engine.current.isDormant;
    final wakesOrRests = dormant != _wasDormant;
    _wasDormant = dormant;
    // Paused or played from the notification, or with the headset.
    if (wakesOrRests || (!_foreground && value.paused != wasPaused)) {
      // Not in here: it can open a source, which reports at once.
      scheduleMicrotask(_syncAttended);
    }
    _noteRun(value);
    if (viewState.value.waitsForOthers != waitsForOthers) _changed();
    _syncPlayingState(value);
    _syncOrientation(value);
    qoe.observe(value);
    qoe.positionChanged(
      value.position,
      seeks: playback.seekRequests,
      arrived: engine.current.state == PlaybackState.ready,
    );
    // Further back than that the engine has begun anew.
    final at = value.position;
    if (at > _furthest || at < _furthest - const Duration(seconds: 30)) {
      _furthest = at;
    }
    // Ahead of every early return below: a subtitle the media selected for
    // itself is just as on during a stall, an error or the end of the file,
    // and the window this closes has to close on the same tick whatever the
    // state says.
    tracks.onReport(value);
    if (!history.hasSession) return;

    final runsNow = value.isRunning;
    final ranBefore = _ranLastValue;
    _ranLastValue = runsNow;
    if (_parked && _handedToEngine && runsNow) {
      // The source was given up on while its open was still on its way, and it
      // plays after all: a new attempt, which recovery watches like any other,
      // with an attempt's own edges, clocks and checks - a second error of the
      // same kind was the first attempt's.
      _parked = false;
      _sawError = false;
      _sawEnded = false;
      _checkGeneration += 1;
      _startAttemptClock();
      _log.waitEnd();
      final resolved = _resolved;
      if (resolved != null && _attemptIndex < resolved.streams.length) {
        qoe.opened(
          _attemptIndex,
          resolved.streams[_attemptIndex],
          _lastOpen?.startAt ?? Duration.zero,
          'play',
          item: _args.item,
          torrentFile: _pickedFile != null,
          keptPicture: _keptPicture,
        );
      }
      _policy.opened(source: _attemptIndex, live: _isLive);
      _armRecoveryTimer();
      _syncRecoveryLabel();
      _watchFirstFrame(_generation, torrent: _attemptIsTorrent);
    }

    if (!_handedToEngine && _keptPicture) _hearPlaceAsked(value);
    if (_handedToEngine && value.phase != PlaybackPhase.error) {
      _hearLive(value);
    }
    // Both come as events too, which say more: [_onEngineEvent].
    if (value.phase == PlaybackPhase.error ||
        value.phase == PlaybackPhase.ended) {
      return;
    }
    if (_handedToEngine) {
      if (_goesToShare(value)) return;
      _hearReport(value);
    }

    if (_handedToEngine) _maybeWithdrawOffer(value);

    // An engine names the place it opens at, and a seek's target, as its
    // position at once: only its clock says that it plays.
    final advanced = value.position != history.lastSeenPosition && value.moving;
    history.lastSeenPosition = value.position;
    final running =
        value.phase != PlaybackPhase.paused && (value.isPlaying || advanced);

    if (running) {
      // The outgoing media is still playing through the setup of the next
      // attempt. Its ticks keep the watchdog quiet, but are not sampled: the
      // recorder and the resume point may already describe the next episode.
      if (!_handedToEngine) {
        if (advanced) _resetStallClock();
        return;
      }
      final sample = ProgressSample(
        position: value.position,
        duration: value.duration,
        token: history.token,
      );
      if (advanced) _onProgress();
      final taken = history.recordRunning(
        sample,
        // Nothing is watched at a seek's target before it plays there: fed
        // with it, a drag to the end marked the title watched, which nobody
        // can take back. And in a live stream the length is only its window's.
        counts: value.moving && !_isOfLive(value),
        saidLive: value.live || _isLiveAsBefore,
      );
      if (taken) {
        _comesOn = false;
        _maybeAskAhead(sample);
        _maybeOfferNextEpisode(sample);
      }
      return;
    }

    // Pausing is the user's own save point, so flush past the rate limit.
    // Once, as it begins: an engine reports a pause again and again while its
    // buffer fills. And the media on its way out can still say so, at a place
    // of its own.
    if (value.phase == PlaybackPhase.paused && _handedToEngine && ranBefore) {
      history.paused();
    }
  }

  /// The viewer goes to another place while the film waits to be opened again:
  /// there it goes on, and that is the place to store if they leave.
  void _hearPlaceAsked(PlaybackValue value) {
    if (!_viewerSought || _isLive || value.duration <= Duration.zero) return;
    history
      ..sought()
      ..headsFor(value.position, length: value.duration)
      ..goOnFrom(value.position, length: value.duration);
  }

  /// What the engine says of itself: that the picture is up, where playback is
  /// going, and how far the buffer reaches.
  void _hearReport(PlaybackValue value) {
    if (_sawEnded) {
      // A seek away from the end plays on, and has an end of its own to come.
      _sawEnded = false;
      if (_ended != null) {
        _ended = null;
        _changed();
      }
    }
    // Its first `ready` is the picture, whether it plays, is paused or stands
    // at zero.
    final firstPicture = value.pictured && !_sawFrames;
    if (_viewerSought && !value.live) {
      history.sought();
    } else if (firstPicture) {
      history.beginsAt(value.position);
    }
    if (firstPicture) _onProgress();
    if (value.paused &&
        !engine.current.isDormant &&
        engine.current.state == PlaybackState.ready) {
      _onBackPaused();
    }
    if (value.moving || _viewerSought) _behindHole = false;
    // A seek's target too, also one asked for before the picture: a reopen
    // belongs there.
    if (!_behindHole &&
        (value.pictured || playback.seekRequests != _seenSeekRequests) &&
        !_isOfLive(value)) {
      if (!value.moving) {
        history.headsFor(value.position, length: value.duration);
      }
      history.goOnFrom(value.position, length: value.duration);
    }
    final reach = value.buffered ?? Duration.zero;
    if (reach > _bufferedTo) _bytesArrivedAt = _attemptAge;
    _bufferedTo = reach;
    _hearLetIn(reach, moves: value.moving);
    _bufferedFraction.value = value.live
        ? 0
        : bufferedFraction(duration: value.duration, reach: reach) ?? 0;
    _mindOtherPlace(value);
    _mindStartOver(value);
  }

  /// The engine stands at its picture, paused. A wait for it is over then,
  /// though the position will not move before the viewer plays on.
  void _onBackPaused() {
    final waited = _policy.phase != RecoveryPhase.watching;
    _policy.engineIsBack();
    if (!waited || _policy.phase != RecoveryPhase.watching) return;
    _log.waitEnd();
    _armRecoveryTimer();
    _resetStallClock();
    _setStatus(null);
    _signInIsOver();
  }

  /// Whether what plays is still on its way to the place that another device
  /// told ([PlaybackHistory.share]). It opens at its start and is sent there as
  /// soon as it says how long it is. Until it has arrived nothing it says
  /// counts, so the start-up view stays over what it shows meanwhile.
  bool _goesToShare(PlaybackValue value) {
    if (_shareWay == _ShareWay.none) return false;
    // A live stream has no such place, and the viewer's own seek outranks it.
    if (value.live || _viewerSought) {
      _shareWay = _ShareWay.none;
      if (!value.live) history.dropShare();
      return false;
    }
    if (_shareWay == _ShareWay.unknown) {
      // At an address like a channel's the length may be a window's, until the
      // first picture says what plays.
      final place =
          value.seekable && !_sendsOnlyFromStart && (value.pictured || !_isLive)
          ? history.findShare(value.duration)
          : null;
      if (place != null) {
        _shareWay = _ShareWay.underWay;
        _givenStart = place;
        _appSeeks++;
        qoe.startsAt(place);
        // The place has a wait of its own, as one that is opened at has.
        _watchFirstFrame(_generation, torrent: _attemptIsTorrent);
        unawaited(playback.seekTo(place));
        return true;
      }
      // With its picture up and no way to go there it plays from its start, and
      // a length that comes later moves nothing under the viewer.
      if (!value.pictured) return true;
      _shareWay = _ShareWay.none;
      // Opened at that place it says so by itself.
      if (_sendsOnlyFromStart && _lastOpen?.startAt == Duration.zero) {
        _notify(const PlaysFromStartOnlyNotice());
      }
      return false;
    }
    // The engine's own word: what it said before the seek can still be on its
    // way here.
    if (engine.current.state != PlaybackState.ready) return true;
    _shareWay = _ShareWay.none;
    return false;
  }

  /// Failures, ends, and what else the engine tells of once.
  void _onEngineEvent(PlayerEvent event) {
    if (_disposed) return;
    switch (event) {
      case Failed(recoverable: true, :final kind):
        // It is trying again by itself, and is waited for.
        if (!_handedToEngine || _ended != null) return;
        _run(
          _policy.engineTries(
            // A refusal would say that there is a network.
            _signInWanted ? FailureKind.network : kind,
            torrent: _attemptIsTorrent,
          ),
        );
        _mindSpareLink();
      case Failed(:final kind, :final message, :final httpStatus):
        // Behind the ended card there is nothing left to play.
        if (!_handedToEngine || _ended != null) return _log.lateEngine('error');
        if (_sawError) return;
        _sawError = true;
        final film = _filmInParts;
        // Just before it gives up an engine may go back to the beginning of the
        // part it had, and say that it plays there. The film stood here.
        if (film != null && film.at > _reopenTarget()) {
          history.goOnFrom(film.at, length: film.length);
        }
        final failure = switch (kind) {
          FailureKind.unsupported => UnsupportedSourceFailure(message),
          FailureKind.decoder => UndecodableFailure(message),
          FailureKind.expired => LinkGoneFailure(message),
          FailureKind.drm => DrmBlockedFailure(_whatLocks, message),
          FailureKind.network || FailureKind.source
              when LinkGoneFailure.saidBy(httpStatus) =>
            LinkGoneFailure(message),
          // It has played as far as it goes.
          FailureKind.source
              when _sawFrames && httpStatus == null && !_isLive =>
            EndedEarlyFailure(message),
          _ => EngineErrorFailure.ofThePort(message),
        };
        void fails() {
          _unanswered = kind == FailureKind.network && httpStatus == null
              ? _generation
              : null;
          _policy.engineFailed(kind, status: httpStatus, film: film);
          // An engine calls a 416 the network's, as it does most answers of a
          // server, but it is the file that has no such part.
          final fileBroke =
              kind == FailureKind.source ||
              httpStatus == HttpStatus.requestedRangeNotSatisfiable;
          if (fileBroke) history.forgetHeading();
          if (_takesSecondWay(kind, httpStatus)) return;
          if (_opensLighter(kind)) return;
          if (kind == FailureKind.expired) return _onExpired(failure);
          void blamesFile() {
            final refusesPlace = kind == FailureKind.wholeFileOnly;
            if (refusesPlace && !_isLive) _noteRefusesPlace();
            if (fileBroke) _noteBreaksAtPlace(httpStatus);
            _onFailure(
              // A channel has no place to keep: its server is asked anew.
              refusesPlace && _isLive
                  ? FailureSign.engineError
                  : failureSignOf(kind),
              failure,
            );
          }

          if (!_isLeftToPage(kind, otherwise: blamesFile) &&
              !_isLeftToIPv4(kind, httpStatus, otherwise: blamesFile)) {
            blamesFile();
          }
        }

        scheduleMicrotask(() {
          _policy.engineGaveUp();
          final isLeft = _isLeftToWifi(
            kind,
            failure,
            status: httpStatus,
            otherwise: fails,
          );
          if (!isLeft) fails();
        });
      case Ended():
        if (!_handedToEngine) return _log.lateEngine('ended');
        if (_sawEnded) return;
        _sawEnded = true;
        // Taken now: a source opened meanwhile has a value of its own.
        final said = playback.value;
        scheduleMicrotask(() => _handleEnded(said));
      case TracksChanged():
        _onVideoTracks();
      case CapabilitiesChanged():
        _onVideoTracks();
        _tellMetadata();
        if (_handedToEngine) _delaySound();
        _changed();
        // With a small window it has only now the film may go there, and what
        // was decided while it had none is still to be said.
        _syncPlayingState(playback.value);
        _tellAutoPip();
      case PipChanged(:final active):
        _onPip(active, beside: true);
      case DecoderSelected(:final type, :final name, :final hardware):
        _log.decoder(kind: type.name, name: name, hardware: hardware);
      case RemoteCommand(handled: false, :final action, :final position):
        _onRemoteCommand(action, position);
      case RemoteCommand(action: RemoteAction.play)
          when _waitsWithoutMedia || _linkAsk != null:
        // The engine has nothing open that could play.
        if (!_handedBack) play();
      case RemoteCommand(action: RemoteAction.stop):
        // The engine has stopped it. A player without a film is no page to stay
        // on.
        if (!_handedBack) _host.leaveQuietly();
      case RemoteCommand(:final action, :final position):
        _askAfterwards(action, position);
      case SoundMissing():
        _onSoundMissing();
      case VideoSizeChanged() || CuesChanged():
        break; // In the engine's snapshots, and for the subtitles.
    }
  }

  /// Why the engine can't unlock what it has opened. A licence server was asked,
  /// by the engine or for the keys that it was given, and gave none that works;
  /// or nobody had one to ask.
  DrmObstacle get _whatLocks {
    final stream = _resolved?.streams.elementAtOrNull(_attemptIndex);
    return switch (_lastOpen?.source) {
      RemoteSource(licenseUri: _?) => DrmObstacle.licenceServer,
      RemoteSource(:final clearKeys)
          when clearKeys.isNotEmpty &&
              stream != null &&
              clearKeysFor(stream).isEmpty =>
        DrmObstacle.licenceServer,
      _ => DrmObstacle.unknown,
    };
  }

  /// Where the film stands and how long it is, zero when this attempt hasn't
  /// heard. Null for all but HLS and DASH, whose parts are files of their own,
  /// and for a channel.
  ({Duration at, Duration length})? get _filmInParts {
    final value = playback.value;
    final inParts = switch (_lastOpen?.source) {
      RemoteSource(mediaType: MediaType.hls || MediaType.dash) => true,
      _ => false,
    };
    if (!inParts || _isOfLive(value)) return null;
    // What was reported last can be a second old.
    final place = _reopenTarget();
    final plays = value.pictured && !_behindHole;
    return (
      at: plays && value.position > place ? value.position : place,
      length: value.duration > Duration.zero
          ? value.duration
          : history.sample?.duration ?? history.titleLength,
    );
  }

  /// The viewer's own seek step, as the bars' buttons take it.
  Duration get _seekStep => switch (_settings.value.seekDuration) {
    final seconds when seconds > 0 => Duration(seconds: seconds),
    _ => const Duration(seconds: 10),
  };

  /// A press on the system's media controls, on a headset or a remote, which
  /// the engine leaves to the app.
  void _onRemoteCommand(RemoteAction action, Duration? position) {
    // On its way out the player takes no more orders.
    if (_handedBack) return;
    switch (action) {
      case RemoteAction.play:
        play();
      case RemoteAction.pause:
        pause();
      case RemoteAction.next:
        // With nothing after this one an advance would end the title.
        if (hasNext) next();
      case RemoteAction.previous:
        unawaited(previous());
      case RemoteAction.seekForward:
        seekRelative(_seekStep);
      case RemoteAction.seekBackward:
        seekRelative(-_seekStep);
      case RemoteAction.seekTo:
        if (position != null) unawaited(jumpTo(position));
      case RemoteAction.stop:
        // The page goes once the app is on the screen again; the sound now.
        unawaited(playback.pause());
        _host.leaveQuietly();
    }
  }

  /// The position moved, which is the only proof that any of this is working.
  ///
  /// Two different clocks hang off it. The stall window restarts immediately —
  /// that is what stops the watchdog firing during healthy playback. The
  /// recovery budgets wait for a real stretch of playback first, because a
  /// source that plays three seconds after every reopen would otherwise refill
  /// them forever and never let failover reach a source that works.
  void _onProgress() {
    final firstFrame = !_sawFrames;
    // Read before the clock resets it: this is the only record that the
    // watchdog said anything.
    final watchdogSpoke = _lastStallAction != StallAction.none;
    // Recovery hears every move: healthy playback refills its budgets, and a
    // stall the engine rode out by itself ends its wait.
    final wasRecovering = _policy.phase != RecoveryPhase.watching;
    _policy.moved();
    if (firstFrame) _policy.pictured();
    if (!_hasWatched && _policy.playsWell) {
      _hasWatched = true;
      // Whoever watches one that began anew is where that one is, also for the
      // store, a new link and every other source.
      if (_beganAnew.containsKey(_attemptIndex)) history.sought();
      _breaksAtPlace.clear();
      _beganAnew.clear();
    }
    final recovered = wasRecovering && _policy.phase == RecoveryPhase.watching;
    if (recovered) {
      _log.waitEnd();
      _armRecoveryTimer();
    }
    final recovering = watchdogSpoke || recovered;
    _setSawFrames(true);
    // The hold has ended. Not before the new picture counts: without either, the
    // lock would come off.
    if (firstFrame) _setKeptPicture(false);
    _resetStallClock();
    // A picture is up, so the video's tracks are as known as they will get:
    // the snapshot that brought it may be the last one for a while if
    // nothing else changes.
    if (firstFrame) {
      tracks.onFirstFrame();
      _goWhereSent();
    }
    // Whatever the status line was announcing has happened - the first
    // picture, or the position moving again after "Reconnecting…". Clearing on
    // the first frame alone would leave the pill up through a recovery.
    if (firstFrame || recovering) {
      _setStatus(null);
      _signInIsOver();
    }
    if (firstFrame) {
      // The link is good after all, and has yet to run out.
      _dropLinkAsk();
      _askedAgainFor = _askedQuietlyFor = -1;
      _linksCame.remove(_attemptIndex);
      _notRenewed.remove(_attemptIndex);
      _log.firstFrame(
        // A live position is a place in the window, not time played.
        firstPositionMs: _isLive
            ? null
            : playback.value.position.inMilliseconds,
        startAtMs: qoe.startAtMs,
      );
      _firstFrame = null;
      // Recorded for the source lists: this row has proved it can be reached.
      final isItsFirst = _playedRows.add(_attemptIndex);
      _refusesPlace.remove(_attemptIndex);
      // One that had played by itself before needed the proxy for something of
      // another server's, in mid-film.
      if ((_secondWays[_attemptIndex], _lastOpen?.source)
          case (final reason?, RemoteSource(:final uri)) when isItsFirst) {
        _read(proxiedServersProvider).add(uri, reason);
      }
      _notePlaceReached();
      final asked = _lastOpen?.startAt ?? Duration.zero;
      if (_givenStart == null && asked > Duration.zero) {
        _notify(const PlaysFromStartOnlyNotice());
      }
      final shown = _resolved?.streams.elementAtOrNull(_attemptIndex);
      if (shown != null && !isFilePath(shown.url)) {
        // A reconnect opens the same link, which was chosen for the network it
        // was first opened on.
        if (shown.url != _lastShown?.url) {
          _lastShownAsked = _preferenceHeightAtOpen;
        }
        _lastShown = shown;
        _lastPlayed = (episode: _videoUrl, link: shown);
      }
      _changed();
      _publishPanelData();
      _watchDrops();
      _saySlowChange();
      if (_lacksSound) scheduleMicrotask(_leaveSoundless);
      if (_leavesMinuteOut && !_viewerSought) {
        _notify(const MinuteMissingNotice());
      }
      _setFailReason(null);
      // A new picture, so the bars come up over it for a moment; on a
      // television that is also where focus lands. They stay as they are where
      // nobody asked for one.
      if (!_goesOnUnseen) _host.showControls();
      // The seek has already been applied as a start position, so this is a
      // notice rather than a prompt - and it belongs on the first real frame,
      // not on the stage change, which fires while the engine is still opening.
      // Nor over a film that can only start at its beginning.
      if (history.initialResume != null &&
          !history.beganAnew &&
          !isInHand &&
          !_resumeHintOffered) {
        _resumeHintOffered = true;
        _showResumeHint = true;
        _changed();
      }
    }
  }

  /// Whether the first picture came at the place in the film that the engine was
  /// asked for, and not at the film's start. A place early in the film tells
  /// nothing of its server: an engine reads up to one that is near.
  void _notePlaceReached() {
    final asked = _givenStart;
    if (asked == null ||
        asked < const Duration(minutes: 5) ||
        playback.value.position < asked - const Duration(seconds: 15)) {
      return;
    }
    _noteParts(_attemptIndex, _tookPlace);
  }

  /// End-of-media is ambiguous: a finished film and a truncated download look
  /// identical to the engine. Only a position short of the duration
  /// distinguishes them.
  ///
  /// [said] is the report that said so, which still names the place it ended
  /// at.
  void _handleEnded(PlaybackValue said) {
    if (_disposed) return;
    history.flush();
    // It has nothing left to try, whatever it had said before.
    _policy.engineGaveUp();

    // A live feed has no end. Reaching one means the stream dropped:
    // recovery reconnects it through its live budget, keeping the picture. What
    // [said] doesn't call live has ended, whatever its address looks like.
    if (_isOfLive(said)) {
      if (attemptStreamUrl case final url?) _endedLive.add(url);
      _onFailure(FailureSign.falseEnd, const LiveFeedDroppedFailure());
      return;
    }

    if (_endsForGood(said)) return;

    final PlaybackValue(:position, :duration) = said;
    // How long some films are is known by their end alone.
    if (duration <= Duration.zero &&
        history.isOverAt(position, played: _sawFrames)) {
      // Opened again there, it may have no picture left to show, and what comes
      // after the film mustn't wait behind the start-up view for one.
      _setSawFrames(true);
      _setStatus(null);
      return _finished(position, position);
    }

    if (!_sawFrames) {
      // This source ended without ever producing a frame, so there is nothing
      // that could have finished. It is a dead candidate, not a watched
      // episode - advancing on it would skip an episode nobody saw.
      _onFailure(FailureSign.falseEnd, const EndedBeforePlayingFailure());
      return;
    }
    // Two ways to be a failure wearing an ending's clothes: see [isFalseEnd].
    if (isFalseEnd(position: position, duration: duration)) {
      _onFailure(FailureSign.falseEnd, const EndedEarlyFailure());
      return;
    }
    _finished(position, duration);
  }

  /// Whether what has ended as [said], far from its length, did so at the same
  /// place before: opened again there it had no more, so that is all there is of
  /// it. Where much is missing the film goes on from another source, and else it
  /// is over.
  bool _endsForGood(PlaybackValue said) {
    // Opened at its end it may have no picture to show, and say nothing.
    final (place, length) = _sawFrames
        ? (said.position, said.duration)
        : (_lastOpen?.startAt ?? Duration.zero, history.endedLength);
    if (length <= Duration.zero ||
        !isFalseEnd(position: place, duration: length)) {
      return false;
    }
    final again = _sawFrames
        ? history.endsAgainAt(place, length: length)
        : history.hasEndedAt(place);
    if (!again) return false;
    const failure = EndedEarlyFailure();
    _firstFrame = null;
    _log.error(failure.code, sign: FailureSign.falseEnd.name);
    _lastFailureDetail = failure;
    _notePauseAtFailure();
    _run(
      _policy.endedAgain(
        length: length,
        missesMuch: length - place > length * kMayBeMissing,
        detail: failure,
      ),
    );
    return true;
  }

  /// The film breaks off here for good, and much of it is missing: nobody has seen
  /// that. So it isn't watched, its place stays, and what follows it waits until
  /// the viewer asks for it.
  void _endsShort() {
    _dropLinkAsk();
    if (_pickedFile != null) return _showEnded(EndedKind.finished);
    final lookup = _whatFollows;
    _showEnded(
      lookup.next != null
          ? EndedKind.declinedNext
          : lookup.isUnknown
          ? EndedKind.episodeFinished
          : EndedKind.finished,
    );
  }

  /// The film has ended at [position], [duration] long: it is watched, and the
  /// next episode or the ended card comes.
  void _finished(Duration position, Duration duration) {
    // Nothing of it is needed any more.
    _dropLinkAsk();
    // A file beside the title that the viewer picked in its torrent is what they
    // wanted to see, however short or long. The title isn't watched by it:
    // nothing is stored, and no episode follows.
    if (_pickedFile != null) return _showEnded(EndedKind.finished);
    // A third: all of a clip that a host shows in the title's place. The same
    // source shows it again, so the title goes on from another one.
    if (history.isStandIn(duration)) {
      _onFailure(FailureSign.unplayable, const EndedEarlyFailure());
      return;
    }
    // The end is the place to keep. The last sample can be from before a drag,
    // and Start Over and the title page would go on from there. The trackers
    // aren't told: the viewer hasn't watched what they dragged over.
    history.sample = ProgressSample(
      position: position,
      duration: duration,
      token: history.token,
    );
    history.flush();
    // The only place the card can be raised from. Everything above is a
    // failure dressed as an ending and lands on the startup view with a
    // named reason instead.
    unawaited(
      _advance(automatic: true).then((outcome) {
        switch (outcome) {
          case _Advance.playing:
            break;
          case _Advance.finished:
            _showEnded(EndedKind.finished);
          case _Advance.unknown:
            _showEnded(EndedKind.episodeFinished);
          case _Advance.declined:
            _showEnded(EndedKind.declinedNext);
        }
      }),
    );
  }

  /// Replaces the one line the viewer is given about what the player is doing.
  ///
  /// Cheap enough to call unconditionally: it is a no-op when the notice has
  /// not changed, which is what stops per-tick callers rebuilding the screen.
  void _setStatus(PlayerNotice? notice) {
    if (_disposed || notice == _notice) return;
    _notice = notice;
    _changed();
  }

  /// The second line under the status, or none. Same no-op-on-equal rule as
  /// [_setStatus], for the same reason.
  void _setFailReason(({StreamResult source, PlayerFailure failure})? reason) {
    if (_disposed || reason == _failReason) return;
    _failReason = reason;
    _changed();
  }

  /// Says whether this attempt has a picture yet, and tells the screen.
  ///
  /// Written here rather than assigned in place because the startup view
  /// hangs off it: an open returns long before the engine has a picture, so
  /// this is the flag that decides whether the viewer is looking at the video
  /// or at an opaque panel saying what is being tried.
  void _setSawFrames(bool value) {
    // The lock belongs to the picture that was on screen when it was set, and
    // every path that takes that picture away comes through here. It goes on
    // over the next episode's all the same.
    //
    // Ahead of the early return on purpose: `_setSawFrames(false)` is called
    // twice on some paths and the second call would otherwise do nothing.
    if (!value && !_keptPicture && !_betweenEpisodes) _clearLock();
    if (value) _betweenEpisodes = false;
    if (_sawFrames == value) return;
    _sawFrames = value;
    if (value) {
      _endChoosing();
    }
    if (!_disposed) {
      _changed();
    }
  }

  /// Says whether the bars stay up through a same-source reopen, and tells the
  /// screen: the start-up view, the controls and the pill all follow
  /// [PlayerSession.pictureUp].
  void _setKeptPicture(bool value) {
    if (!value) {
      _heldPicture?.cancel();
      _heldPicture = null;
    }
    if (!value) playback.hasAgain();
    if (_keptPicture == value) return;
    _keptPicture = value;
    if (!value && !_sawFrames && !_betweenEpisodes) _clearLock();
    if (!_disposed) {
      _changed();
    }
  }

  /// Fans the playing/not-playing edge out to the two things that follow it,
  /// and tells the system whether the film goes on in the small window.
  ///
  /// Only on a change: `MainActivity.isPlaying` is otherwise set once, at
  /// enterPip time, and the wakelock is a platform call with no business
  /// running on every position tick.
  ///
  /// The wakelock follows playback rather than the screen's lifetime, so a
  /// player parked on pause lets the display sleep. One that waits for others
  /// doesn't: it goes on by itself.
  void _syncPlayingState(PlaybackValue value) {
    final plays = value.isPlaying || waitsForOthers;
    final flipped = plays != _wasPlaying;
    final small = _goesOnSmall(value);
    if (!flipped && small == _toldGoesOnSmall) return;
    _wasPlaying = plays;
    system.syncPip(plays, videoSize: value.videoSize, whenLeft: small);
    _toldGoesOnSmall = small;
    _tellAutoPip();
    if (!flipped) return;
    // Only a real stop releases the screen. The engine also reports
    // not-playing across every open - failover, a torrent file switch, the
    // next episode - and a reopen can take minutes on a cold magnet; dropping
    // the wakelock there is exactly the case [PlayerSession.start] took it for.
    unawaited(
      plays
          ? system.keepScreenOn(true)
          : (_sawFrames ? system.keepScreenOn(false) : Future<void>.value()),
    );
  }

  /// Tells an engine with a small window of its own whether the film goes on in
  /// it. Whether it has one can change with the film, and one that has none
  /// throws at the word: it hears it once it has.
  void _tellAutoPip() {
    // An engine that goes takes its small window along.
    if (_disposed ||
        !engine.capabilities.pip ||
        _toldGoesOnSmall == _toldAutoPip) {
      return;
    }
    _toldAutoPip = _toldGoesOnSmall;
    unawaited(engine.setAutoPip(_toldAutoPip));
  }

  /// Whether a viewer who leaves the app now takes the film along in the small
  /// window: one that plays, on a phone or a tablet, with nothing of the app's
  /// over it. Not with the button switched off in Settings: that viewer wants
  /// no small window.
  bool _goesOnSmall(PlaybackValue value) =>
      !_handedBack &&
      !_covered &&
      value.pictured &&
      value.videoSize != null &&
      value.isRunning &&
      !value.paused &&
      switch (form) {
        PlayerFormFactor.phone || PlayerFormFactor.tablet => true,
        PlayerFormFactor.tv ||
        PlayerFormFactor.desktop ||
        PlayerFormFactor.unknown => false,
      } &&
      _viewState.value.canEnterPip &&
      _currentSettings().showPip;

  /// Points the device the way the video is shaped.
  ///
  /// By the size the picture is shown in, whichever way up it is stored. Before
  /// an engine knows it, it reports null, and the device stays as [_expectFilm]
  /// has it.
  ///
  /// [PlayerFormFactor.tv] and [PlayerFormFactor.desktop] are excluded:
  /// `setPreferredOrientations` has no handler in the macOS, Windows or Linux
  /// embedders, and a television is landscape by construction.
  ///
  /// No `unknown` guard: the service's own form-factor gate handles a profile
  /// that is still resolving, and also disarms a settle that a change of form
  /// factor has invalidated.
  ///
  /// Nothing once [PlayerSessionSurroundings.handBack] has run: the engine plays on while the route
  /// leaves, and its next tick would start the settle again and turn the page
  /// underneath sideways. Nor before this attempt's media is with the engine
  /// ([_handedToEngine]): until then every tick is the outgoing video's, and
  /// its shape is not the next one's to settle on.
  void _syncOrientation(PlaybackValue value) {
    if (_handedBack || !_handedToEngine) return;
    if (value.videoSize != null) _awaitsShape = false;
    system.applyVideoOrientation(form, renderedSize: value.videoSize);
  }
}
