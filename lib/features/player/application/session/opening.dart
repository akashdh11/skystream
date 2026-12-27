part of '../player_session.dart';

/// From a title to a source the engine has: the links, the choice among them,
/// and all that one open needs to know.
extension _Opening on PlayerSession {
  /// Resolve the candidate list, then open the best one.
  ///
  /// Everything that can fail is inside one try, so every failure lands on the
  /// failed stage rather than as an exception out of [PlayerSession.start].
  ///
  /// [ahead] are the links, where they were asked for before it came to this.
  /// [again] asks for them anew. [fromTop] plays from the start, wherever the
  /// title was left.
  Future<void> _start({
    LinksAhead? ahead,
    bool again = false,
    bool fromTop = false,
  }) async {
    if (_disposed || _handedBack) return;
    // Everything this run learns is stamped with this, so the previous run's
    // stragglers - a probe still in flight when the viewer advanced - can be
    // told apart from this one's answers and dropped.
    final generation = ++_resolveGeneration;
    // Whatever the last run learned describes the last run. A retry re-probes
    // and an episode advance resolves different media, and either one showing
    // the previous attempt list is worse than showing nothing.
    _forgetSources();
    _publishPanelData();
    _setFailReason(null);
    _awaitingFirstOpen = true;
    _pickedBeforeOpen = null;
    final pick = _pick = Completer<int>();
    _abandonPendingResolve();
    final abandon = _abandonResolve = Completer<void>();
    final scope = _linksScope = CallScope();
    final episode = currentEpisode;
    final handedOver = _preloaded;
    _dropOtherPlace();
    // Asked alongside the plugin rather than after it: where to resume does not
    // depend on which source opens, and the trackers have that long to answer.
    final lookup = fromTop || _beginsAt != null
        ? ResumeLookup(answer: Future.value())
        : history.lookupResume(
            episode: episode,
            videoUrl: _videoUrl,
            passesSeen: _comesOn,
          );
    try {
      // A Stremio item's next episode is asked of its add-on, which the
      // item names as its provider.
      _pluginName = handedOver == null
          ? pluginFor(_read, _args.item, _videoUrl)?.name ??
                (_args.item.source == kAddonItemSource
                    ? _args.item.provider
                    : null)
          : null;
      _linksAskedAt = DateTime.now();
      // Plugin resolution is a network round trip and can be the longest part
      // of startup. The view narrates it from what [_onCandidates] and
      // [_onProbe] record, and a row picked during the probe race ends it.
      final resolved = await resolvePlayback(
        read: _read,
        item: _args.item,
        videoUrl: _videoUrl,
        scope: scope,
        episode: episode,
        playing: _movedOn ? _lastShown : null,
        playingAsked: _lastShownAsked,
        preloadedStreams: handedOver,
        again: again,
        ahead: ahead,
        resumes: () => (lookup.point ?? _beginsAt) != null,
        onCandidates: (streams) => _onCandidates(generation, streams),
        onProbe: (index, outcome) => _onProbe(generation, index, outcome),
        pick: pick.future,
        abandon: abandon.future,
      );
      if (_disposed || scope.isCancelled) return;
      _resolved = resolved;
      // On the title's page, which hands it over first.
      if (_args.isPicked && (handedOver?.isNotEmpty ?? false)) {
        _pickedRows.add(0);
      }
      _findLastPlayed(resolved.streams);
      // A new resolve: recovery learns the candidates, and what the race
      // found about them.
      _checkGeneration += 1;
      _policy.candidatesChanged(_recoveryCandidates(resolved.streams));
      _tellPolicyOfProbes();
      // Asked for anew, they can still be the ones that have just failed:
      // whoever gave them may have kept them.
      if (handedOver == null && !again) {
        _noteLinksCame((_) => true, at: resolved.askedAhead);
      }
      _publishPanelData();
      // The race is over. A pick from here on is held for the first open -
      // see [pickSource].
      _pick = null;

      history.beginSession(episode: episode, videoUrl: _videoUrl);

      // Per session. The hint belongs to the resume point resolved just below
      // and recovery's budgets to the media about to be opened, which
      // `candidatesChanged` started again; carrying either forward offers a
      // stale position or refuses to reconnect a feed that has not dropped.
      _resumeHintOffered = false;
      _showResumeHint = false;

      // Not awaited: both skip sources are network lookups against
      // crowdsourced databases, and playback must not wait on a convenience.
      unawaited(loadSkipSegments(episode));

      // Somebody is choosing: opened now, a link would play while they are on
      // their way to another one.
      while (_pickedBeforeOpen == null) {
        final choosing = _choosing;
        if (choosing == null) break;
        // For as long as nothing opens the display may sleep.
        unawaited(system.keepScreenOn(false));
        await choosing.future;
        if (_disposed || scope.isCancelled) return;
      }

      // Applied as a start position rather than a seek, which removes the
      // question of when the engine is ready enough to seek.
      _pickUpFrom(lookup);

      // A row picked since the race is the viewer's choice, and it outranks the
      // resolver's. The resolver's is moved off a source that cannot seek when
      // there is a place to pick up from: it would play from the top. Another
      // device's can have become known after the race.
      final first =
          _pickedBeforeOpen ??
          (history.resumePosition > Duration.zero || history.share != null
              ? resumeSourceIndex(
                  preferred: resolved.index,
                  total: resolved.streams.length,
                  probes: _probes,
                )
              : resolved.index);
      _pickedBeforeOpen = null;
      _awaitingFirstOpen = false;
      await _openAttempt(
        first,
        startAt: history.placeIn(resolved.streams.elementAtOrNull(first)?.url),
      );
    } catch (e) {
      // Given up: a newer resolve or the way out has taken over.
      if (scope.isCancelled) return;
      // An extension's own full-screen screen (a game) took the Play and left
      // nothing to play: back to the title, with nothing said.
      if (e is StreamResolutionException &&
          e.failure == StreamResolutionFailure.extensionScreen) {
        if (!_disposed) _host.leaveQuietly();
        return;
      }
      _fail(
        e is StreamResolutionException
            ? ResolutionFailure(e)
            : UnexpectedFailure(e),
      );
    }
  }

  /// A source may have a new address each time it is asked for. The one that was
  /// playing is the same copy of the film in [fresh], with the same tracks.
  void _findLastPlayed(List<StreamResult> fresh) {
    if (_lastPlayed case (:final episode, link: final last)
        when episode == _videoUrl) {
      final link = sameLinkIn(fresh, last);
      if (link == null) return;
      _lastPlayed = (episode: episode, link: link);
      tracks.sourceMoved(from: last.url, to: link.url);
      history.linkMoved(from: last.url, to: link.url);
    }
  }

  /// [streams] as recovery knows them.
  List<RecoveryCandidate> _recoveryCandidates(List<StreamResult> streams) => [
    for (final stream in streams)
      RecoveryCandidate(
        authority: Uri.tryParse(stream.url)?.authority ?? '',
        checkable: !isUncheckableSource(stream),
      ),
  ];

  void _tellPolicyOfProbes() {
    for (final entry in _probes.entries) {
      if (entry.value != ProbeOutcome.trying) {
        _policy.probed(entry.key, entry.value);
      }
    }
  }

  void _abandonPendingResolve() {
    final abandon = _abandonResolve;
    if (abandon != null && !abandon.isCompleted) abandon.complete();
    _linksScope?.cancel();
    _dropLinkAsk();
    _dropAhead();
    // After the cancel: who waits for a pick then sees that it is over.
    _endChoosing();
  }

  /// Drops everything the source list knew about the last resolve. The screen
  /// isn't told: the first [_start] runs before it has built, and every caller
  /// that runs later tells it in the same stretch anyway.
  void _forgetSources() {
    // An open that is still on its way was one of these.
    _generation++;
    // Nobody is told of the last video's pictures over the next one's links.
    _dropsTimer?.cancel();
    _loadTimer?.cancel();
    _dropLinkAsk();
    question.leave();
    _refreshes.forget();
    _quietRefreshes.forget();
    _linksCame.clear();
    _notRenewed.clear();
    // The links themselves too. While new ones are looked for, the start-up
    // view would go on listing these, and a tap on one counts in the new list.
    _resolved = null;
    _candidates = const <StreamResult>[];
    _deferred.clear();
    _playsInPart.clear();
    _refusesPlace.clear();
    _breaksAtPlace.clear();
    _beganAnew.clear();
    _secondWays.clear();
    _fromStart.clear();
    _tookPlace.clear();
    _middles.clear();
    _partsAsked.clear();
    _sentMiddle.clear();
    _probes.clear();
    _failedRows.clear();
    _rowFailures.clear();
    _toldTooHeavy.clear();
    _forgetSlowSources();
    _forgetLostSound();
    _rests = false;
    _torrentAt = null;
    _playedRows.clear();
    _hasWatched = false;
    _qualityLadder = const <int>[];
    _qualityLadderOf = null;
  }

  /// The candidate list, the moment resolution has one.
  ///
  /// Indices in [_probes] and in [ResolvedPlayback] are indices into this, so
  /// it is stored rather than counted: "Source 2 of 5" needs the 5, and the
  /// attempt list needs the names.
  void _onCandidates(int generation, List<StreamResult> streams) {
    if (_disposed || generation != _resolveGeneration) return;
    _candidates = streams;
    _publishPanelData();
    _changed();
  }

  /// One probe answered.
  ///
  /// [generation] is the resolve that dispatched it, and an answer from any
  /// older one is dropped: the losing probes keep running for seconds after a
  /// resolve returns, and [index] means nothing once another resolve has
  /// replaced the list it indexes.
  void _onProbe(int generation, int index, ProbeOutcome outcome) {
    if (_disposed || generation != _resolveGeneration) return;
    // There is a better answer already.
    if (outcome == ProbeOutcome.unseekable && _servesParts(index)) {
      outcome = ProbeOutcome.healthy;
    } else if (outcome == ProbeOutcome.healthy &&
        !_servesParts(index) &&
        (_refusesPlace.contains(index) || _fromStart.contains(index))) {
      outcome = ProbeOutcome.unseekable;
    }
    _probes[index] = outcome;
    if (outcome != ProbeOutcome.trying) _policy.probed(index, outcome);
    // The race lets the only source open before it has an answer.
    if (outcome == ProbeOutcome.unhealthy && index == _attemptIndex) {
      final link = _resolved?.streams.elementAtOrNull(index);
      if (link != null) _heardNobody(faultLastFoundAt(link.url));
    }
    _publishPanelData();
    _changed();
  }

  /// Opens one candidate.
  ///
  /// The generation counter is bumped first and re-checked after every await.
  /// Without it a failover triggered by a dying source can land after the user
  /// has already moved on, and hand the engine media nobody asked for.
  ///
  /// [keepPicture] keeps the bars on screen through a same-source reopen, when a
  /// picture is up (spec 2, *The reopen*), with [notice] as the line over it, or
  /// else "Reconnecting…": see [_staysUp]. Every other open puts the start-up
  /// view up, naming the source. [autoPlay] false opens it paused.
  ///
  /// [revertTo] is the source a trial pick interrupted: recovery goes back to
  /// it if the pick won't play. With [leavesMinuteOut] the viewer is told that,
  /// once it plays.
  Future<void> _openAttempt(
    int index, {
    required Duration startAt,
    int? revertTo,
    String reason = 'first',
    bool keepPicture = false,
    bool autoPlay = true,
    PlayerNotice? notice,
    bool leavesMinuteOut = false,
  }) async {
    final resolved = _resolved;
    if (resolved == null || _disposed) return;
    if (index < 0 || index >= resolved.streams.length) {
      return _fail(NoSourcesPlayableFailure(resolved.streams.length));
    }

    final generation = ++_generation;
    final asked = (playback.seekRequests, playback.pauseRequests);
    _dropsTimer?.cancel();
    _loadTimer?.cancel();
    _dropLinkAsk();
    // One that was asked about another open.
    question.leave();
    _rests = false;
    _openedFile = null;
    _sawError = false;
    _sawEnded = false;
    // An open is what "a video" means to an engine, and each new one selects
    // its tracks for itself.
    tracks.arm(resolved.streams[index].url);
    // Every way back into playback goes through here - Start Over, a failover,
    // a hand-picked source - and none of them may leave the ended card up over
    // media that is opening.
    _ended = null;
    // The Quality tab's ladder is one source's. Another source's open takes
    // it down until the engine lists that one's own; a reopen of this one
    // keeps it.
    if (resolved.streams[index].url != _qualityLadderOf) {
      _qualityLadderOf = null;
      _qualityLadder = const <int>[];
    }
    _videoAsked = const TrackRef.auto(TrackType.video);
    _heldTo = _lowering = null;
    // A line that breaks before its picture says nothing of the decoder.
    if (_lighterTrial?.of != resolved.streams[index].url) _dropLighterTrial();
    _judgeAnew(index, reason);
    _lacksSound = false;
    if (index != _wentForSound) _wentForSound = null;
    // A rebuild of its own: the startup view's highlighted row, source line
    // and "Source n of m" all follow this, and nothing else in an open is
    // guaranteed to change the screen - a failover from a source that never
    // played changes no other state the build reads.
    _attemptIndex = index;
    // Opened again - re-picked by the viewer - so its earlier failure no
    // longer describes it; the row reads as opening from here.
    _failedRows.remove(index);
    _rowFailures.remove(index);
    _foundGone = _foundNotSafe = _foundNobody = false;
    _changed();
    // Published here, not only at open: this is the write the panel's
    // 'Now playing' tick follows through a failover or a trial revert.
    _publishPanelData();
    // Recovery's attempt: the open ends any recovery under way, and replaces
    // any park.
    _parked = false;
    _opensPlaying = _playAsked ?? autoPlay;
    _behindHole = reason == _kPastHole;
    _leavesMinuteOut = leavesMinuteOut;
    // Every open keeps the display on until playback decides - Retry's and a
    // pick from the failed screen's too - except one opened paused, which
    // sleeps as a pause does.
    unawaited(system.keepScreenOn(_opensPlaying));
    _checkGeneration += 1;
    final url = resolved.streams[index].url;
    _policy.opened(
      source: index,
      live: _looksLive(url) && _liveIsSure(url),
      revertTo: revertTo,
    );
    _armRecoveryTimer();

    // The outgoing attempt's last position goes to history before it is
    // forgotten: the sample is cleared on the next line.
    history.flush();

    // Per attempt, not per session. "Did this source play" and the
    // end-of-media check both ask about this media, and a sample left behind
    // by the last one answers for the wrong one.
    history.sample = null;
    _handedToEngine = false;
    // Play in the notification may have opened it: somebody listens again.
    if (!_foreground) _syncAttended();
    // The picture stays through a same-source reopen that asks for it, when
    // one is up; set before the frame flag goes, so the lock - which belongs
    // to the picture - stays with it.
    final keep = keepPicture && pictureUp && (!isLive || _foreground);
    final holds = keep && _engineKeepsPicture;
    _goesOnUnseen =
        reason == _kTooSlow ||
        reason == _kNoSound ||
        _playedRows.contains(index) &&
            (keepPicture ||
                reason == _kNewLink ||
                reason.startsWith(_kSecondWay));
    if (keep) {
      // An engine that still has it can be told where to go, and to play or
      // pause, until it gets the new open.
      if (playback.opensAgain || !_engineHasIt) {
        playback.letGo(isLive: isLive, paused: !autoPlay);
      }
      _staysUp();
    } else {
      _setKeptPicture(false);
    }
    _setSawFrames(false);
    // Seeded with the start position rather than zero: until the engine has the
    // new media its values are the previous one's, and treating that as
    // movement would both hide a stall and sample the wrong position.
    history.lastSeenPosition = startAt;
    _startAttemptClock();

    final stream = resolved.streams[index];
    final live = _looksLive(stream.url);
    final liveIsSure = _liveIsSure(stream.url);
    final pickedFile = torrent.pickedAt(stream.url) != null;
    qoe.opened(
      index,
      stream,
      startAt,
      reason,
      item: _args.item,
      torrentFile: pickedFile,
      keptPicture: keep,
      autoPlay: autoPlay,
      ahead: reason == 'first' && resolved.askedAhead != null,
      preloaded: _isReady(stream),
    );

    // One that opens paused too: it loads all the same, and shows its first
    // picture.
    _watchFirstFrame(
      generation,
      torrent: isTorrentSource(stream) || pickedFile,
    );

    // The race only checked the top few. A source opened from past them -
    // picked by the viewer, or reached by failover - is checked now, while it
    // opens rather than in front of it, so its row says what it would have.
    if (!_probes.containsKey(index) && !isUncheckableSource(stream)) {
      _checkWhileOpening(index, stream);
    } else if (_probes[index] == ProbeOutcome.unhealthy) {
      _heardNobody(faultLastFoundAt(stream.url));
    }

    // Which candidate is being tried is the startup view's to say - its pill,
    // its source line and its highlighted row all follow [_attemptIndex]. What
    // is left for the status line is anything unusual about this open, and a
    // line left over from the last one is not that. While the bars stay up it is
    // the pill, saying why the picture stands still or has gone.
    _setStatus(keep ? notice ?? const ReconnectingNotice() : null);

    // The key does not have to be in the playlist: the W3C ClearKey exchange
    // is a plain JSON request, so it is worth asking the licence server before
    // giving up. fetchClearKeys answers inline keys without a round trip and
    // never throws, so this costs nothing on the ordinary path.
    final keys = await fetchClearKeys(stream);
    if (_disposed || generation != _generation) return;
    if (keys.isEmpty) {
      // PlayReady needs a CDM this app does not have, and a licence server that
      // answered with nothing usable will answer the same way again - so this
      // candidate gets no retry, while the others may not be encrypted at all.
      //
      // Widevine is the engine's to say: it may have it.
      final obstacle = drmObstacleFor(stream);
      if (obstacle != null && obstacle != DrmObstacle.widevine) {
        return _onFailure(FailureSign.unplayable, DrmBlockedFailure(obstacle));
      }
    }

    // A torrent has to be prepared and seeded before anything can open it, and
    // that can take a while on a cold magnet - so say so rather than sitting on
    // a blank screen.
    final isTorrent = isTorrentSource(stream);
    // A file picked out of a pack is served over plain http by the torrent
    // server, so isTorrentSource no longer sees it - but it still needs the
    // patient stall deadline while the piece cache fills.
    _attemptIsTorrent = isTorrent || pickedFile;
    _changed();
    if (isTorrent) {
      // Opened again it is still the same files, and the same one of them is the
      // title until the server says another.
      final before = _torrentAt;
      final again = before?.torrent.url == stream.url;
      _torrentAt = (
        row: index,
        torrent: stream,
        file: again ? before?.file : null,
      );
      if (!again) torrent.forgetStatus();
      _setStatus(const PreparingTorrentNotice());
      torrent.start();
    } else if (!torrent.started) {
      // The next player open ends an external player's hold.
      unawaited(_read(torrentServiceProvider).releaseExternal());
    }
    // A magnet's sizes reach the torrent server before it is added: its
    // write happens at its start, before the first add (spec 5), and the
    // server applies it to the running engine. A pack file picked out of a
    // loaded torrent hands over nothing.
    BufferPlan? torrentPlan;
    if (isTorrent) {
      final metered = await _metered;
      if (_disposed || generation != _generation) return;
      final plan = await _planBuffer(
        stream,
        BufferMedia.torrent,
        metered: metered,
      );
      if (_disposed || generation != _generation) return;
      final cacheMb = plan.torrentCacheMb!;
      _read(torrentServiceProvider).bufferForNextStart(
        cacheMb: cacheMb,
        readAheadPercent: torrentReadAheadPercent(cacheMb),
      );
      torrentPlan = plan;
    }
    final chosen = isTorrent
        ? question.answerFor(stream.url, episode: currentEpisode)
        : null;
    var playable = await playableUrlFor(
      read: _read,
      stream: stream,
      choose: (videos) =>
          _chooseVideo(videos, torrent: stream, generation: generation),
    );
    if (_disposed || generation != _generation) return;
    if (playable != null && chosen != null) {
      // A link can name a file itself. What the viewer picked counts more.
      playable = await _read(torrentServiceProvider)
          .getStreamUrlForFileIndex(chosen);
      if (_disposed || generation != _generation) return;
    }
    if (isTorrent) {
      _log.torrent(_read(torrentServiceProvider).takeStartSettings()?.toJson());
      final file = playable == null ? null : torrentFileAt(playable);
      _openedFile = file;
      _torrentAt = (row: index, torrent: stream, file: file);
      _publishPanelData();
    }
    if (playable == null) {
      return _onFailure(
        FailureSign.unplayable,
        const TorrentNotPreparedFailure(),
      );
    }

    final source = _sourceOf(
      stream,
      playable: playable,
      live: live,
      torrent: _attemptIsTorrent,
      clearKeys: keys,
    );
    if (source == null) {
      return _onFailure(
        FailureSign.unplayable,
        const NoPlayableAddressFailure(),
      );
    }
    final delivery = await _deliver(source, index, generation);
    if (delivery == null) return;
    if (_disposed || generation != _generation) return _letGoOf(delivery);
    // Auto's cap follows the quality preference in force now - mobile data's
    // on a metered link, Wi-Fi's otherwise, as source sorting decides it -
    // read at each open: a viewer who leaves Wi-Fi keeps what plays until
    // something opens the media again. A pick from the Quality tab
    // overrides it.
    final metered = await _metered;
    if (_disposed || generation != _generation) return _letGoOf(delivery);
    final settingsNow =
        _read(playerSettingsProvider).asData?.value ?? const PlayerSettings();
    final preference = metered
        ? settingsNow.mobileQuality
        : settingsNow.wifiQuality;
    _preferenceHeightAtOpen = qualityPreferenceHeight(preference);
    _renditionCap = renditionCapFor(
      heldTo: adaptiveMaxHeight,
      pick: _qualityPick,
      preferenceHeight: _preferenceHeightAtOpen,
    );

    // A torrent can take a minute to come this far, and a source before this one
    // can have failed. As long as nothing of the film has been seen, what
    // another device has told meanwhile still counts.
    var start = startAt;
    if (_toldInTime case final told?
        when !pickedFile && !_beganAnew.containsKey(index)) {
      _pickUpFrom(told);
      start = history.lastSeenPosition = history.placeIn(stream.url);
      qoe.startsAt(start);
    }

    history.opens(stream.url, file: _openedFile);
    _isLive = live;
    _liveIsKnown = liveIsSure;
    _lookWhetherItWasLive(source, stream.url);
    final audioLanguages = tracks.audioLanguages;
    // How far ahead this media reads (spec 1.2): from its bitrate, the
    // network, and the memory free now.
    final plan =
        torrentPlan ??
        await _planBuffer(
          stream,
          _bufferMediaFor(source, live: _isLive),
          metered: metered,
        );
    if (_disposed || generation != _generation) return _letGoOf(delivery);
    // Read once for each open: a change holds from the next one.
    final choices = _read(engineChoicesProvider);
    final budget = _budgetOf(plan, settings: settingsNow, choices: choices);
    _log.engine(
      via: delivery.via != AppRoute.direct ? delivery.via.name : null,
      reason: delivery.reason?.name,
      budgetMb: budget.maxBytes >> 20,
    );
    final before = _lastOpen;
    try {
      await engine.configure(
        engineOptionsFrom(
          choices,
          engine.capabilities,
          dohUrl: _dohUrl,
          // As `SeekFacts.showsPictures` has it: only under a finger.
          seekPreviews: switch (form) {
            PlayerFormFactor.phone ||
            PlayerFormFactor.tablet => _wants(PrefKeys.playerSeekPictures),
            _ => false,
          },
        ),
      );
      final playsBehindApps =
          choices.backgroundAudio && engine.capabilities.backgroundAudio;
      // Before the open: Android lets the service start only from the screen.
      if (playsBehindApps != _playsBehindApps) {
        _playsBehindApps = playsBehindApps;
        await engine.setBackgroundPlayback(playsBehindApps);
      }
      if (_disposed || generation != _generation) return _letGoOf(delivery);
      if (engine.window != null && !await _filmMayOpen(generation)) {
        return _letGoOf(delivery);
      }
      var plays = autoPlay;
      if (reason == _kOverSeveral &&
          asked != (playback.seekRequests, playback.pauseRequests)) {
        start = _playedOnTo(sought: playback.seekRequests != asked.$1);
        plays = _opensPlaying;
      } else if (keep) {
        // The bars were there meanwhile: a jump, a pause and Play all count.
        if (playback.seekRequests != asked.$1 && !_isLive) {
          start = history.lastSeenPosition = _reopenTarget(index);
          qoe.startsAt(start);
        }
        if (playback.opensAgain ||
            !autoPlay ||
            playback.pauseRequests != asked.$2) {
          plays = !playback.value.paused;
        }
        if (plays != _opensPlaying) {
          _opensPlaying = plays;
          unawaited(system.keepScreenOn(plays));
        }
      }
      // Said while there was nothing to say it to.
      if (_playAsked case final asked?) plays = _opensPlaying = asked;
      if (_goesTo case final to? when !pickedFile) {
        start = history.lastSeenPosition = to;
        qoe.startsAt(start);
      }
      await _handOver(
        source,
        delivery,
        startAt: start,
        budget: budget,
        // For an engine that chooses by itself. Automatic quality, that is:
        // what the viewer picked is no preference.
        preferences: TrackPreferences(
          audioLanguages: audioLanguages,
          subtitleLanguages: tracks.subtitleLanguagesAsked,
          subtitles: tracks.subtitlesStartOff
              ? SubtitleSelection.off
              : SubtitleSelection.auto,
          maxVideoHeight: renditionCapFor(
            heldTo: adaptiveMaxHeight,
            preferenceHeight: _preferenceHeightAtOpen,
          ),
        ),
        autoPlay: plays,
        keepPicture: holds,
      );
    } on Object {
      // The engine refused the call. The open says so itself, or recovery would
      // wait for the first frame's deadline.
      _letGoOf(delivery);
      if (_disposed || generation != _generation) return;
      // It stays with what it had.
      _lastOpen = before;
      return _onFailure(
        FailureSign.engineError,
        const EngineErrorFailure(null),
      );
    }
    if (_disposed || generation != _generation) return;
    // Restarted here as well as above: everything between the two is setup —
    // torrent preparation, a proxy handshake — and the deadline the watchdog
    // enforces is on the engine producing a frame, not on getting to its open.
    tracks.engineHas(stream.url);
    _delaySound();
    _startAttemptClock();
    // The source's subtitle files are read and drawn by SkyStream, unless the
    // engine takes them. Listed here and fetched when first shown; see
    // [SideCarSubtitles].
    //
    // Sent with the video's headers: a source's subtitles sit behind the same
    // checks as its video. What signs in to the video's site goes along only
    // to that site ([headersBeside]). A local file has no use for them.
    //
    // An engine that reads files itself has them from the source, and listed
    // here as well each would be there twice. Only the playlists are left: see
    // [TrackPolicy.joinedFor].
    final listed = <SideCarSource>[];
    final enginesOwn = <String?>[];
    for (final sub in stream.subtitles ?? const <SubtitleFile>[]) {
      final url = _playableUri(sub.url);
      if (url == null) continue;
      if (!playback.appDrawsFiles &&
          (!isSubtitlePlaylist(url) || tracks.joinedFor(url) != null)) {
        enginesOwn.add(languageCodeOf(sub.lang) ?? sub.label);
        continue;
      }
      listed.add((
        url: url,
        label: sub.label,
        language: sub.lang,
        headersFor: url.scheme.startsWith('http')
            ? (to) => headersBeside(stream, to)
            : null,
      ));
    }
    tracks.listSourceFiles(listed, from: start, enginesOwn: enginesOwn);

    if (_stage != PlayerStage.playing) {
      _stage = PlayerStage.playing;
      _changed();
      // The stage is an input to the published tick - see
      // [_publishPanelData] - and this is the only write that turns it
      // back on, so the tick would stay off after a recovery without it.
      _publishPanelData();
    }
  }

  /// The DNS-over-HTTPS service that finds the hosts of what opens now, null
  /// where the device's own DNS does.
  Uri? get _dohUrl => _read(dohResolverProvider).activeEndpoint;

  /// [source], row [index], as the engine gets it in the open of [generation].
  /// Null when it doesn't: another open has taken over, or this one failed and
  /// recovery knows.
  Future<Handed?> _deliver(
    PlaybackSource source,
    int index,
    int generation,
  ) async {
    final capabilities = await engine.capabilitiesFor(source);
    if (_disposed || generation != _generation) return null;
    _deliveredTo = capabilities;
    MpdSummary? mpd;
    if (source is RemoteSource && needsMpd(source, capabilities)) {
      final manifest = await _read(playlistTextProvider)(
        source.uri,
        source.headers,
      );
      if (_disposed || generation != _generation) return null;
      mpd = manifest == null ? null : await mpdSummaryOf(manifest);
      if (_disposed || generation != _generation) return null;
    }
    final url = _resolved!.streams[index].url;
    _overSeveral = source is RemoteSource && _isSlowFilm(source, url);
    final plan = await planDelivery(
      source,
      capabilities,
      gateway: gateway,
      mpd: mpd,
      dnsOverHttps: _dohUrl != null,
      // What has played goes on, whatever its manifest says this time.
      allowDegraded:
          _playsInPart.contains(index) || _playedRows.contains(index),
      secondWay: source is RemoteSource
          ? _secondWays[index] ?? _proxyReasonFor(source, url)
          : null,
    );
    if (plan is Handed) _given.add(plan);
    final held = plan is! Handed || await _holdInterceptorOf(plan);
    if (_disposed || generation != _generation) {
      _letGoOf(plan);
      return null;
    }
    switch (plan) {
      case Handed():
        if (held) return plan;
        _letGoOf(plan);
        _onInterceptorGone(UnplayableReason.proxy);
      case Skipped(:final reason, interceptorGone: true):
        _onInterceptorGone(reason);
      case Skipped(:final reason):
        _onFailure(FailureSign.unplayable, UnsupportedByEngineFailure(reason));
      case Deferred():
        _deferred.add(index);
        _onFailure(FailureSign.unplayable, const EngineErrorFailure(null));
    }
    return null;
  }

  /// Keeps the extension loaded whose interceptor the engine takes for
  /// [plan]'s source by itself. False when that is gone.
  Future<bool> _holdInterceptorOf(Handed plan) async {
    final source = plan.source;
    if (plan.via != AppRoute.direct || source is! RemoteSource) return true;
    final handle = source.interceptorHandle;
    if (handle == null) return true;
    final letGo = await _read(interceptorHoldProvider)(handle);
    if (letGo == null) return false;
    // The source may have been let go of meanwhile.
    _given.contains(plan) ? _holds[plan] = letGo : letGo();
    return true;
  }

  /// The subtitle playlists of the source that opens, as the files made of
  /// them so far.
  Iterable<ExternalSubtitle> _joinedPlaylists() sync* {
    final stream = _resolved?.streams.elementAtOrNull(_attemptIndex);
    for (final sub in stream?.subtitles ?? const <SubtitleFile>[]) {
      final url = _playableUri(sub.url);
      final file = url == null ? null : tracks.joinedFor(url);
      if (file != null) yield file;
    }
  }

  /// [source] with the files made of its subtitle playlists, and with those the
  /// viewer added, behind its own.
  PlaybackSource _withAddedFiles(PlaybackSource source) {
    final added = [..._joinedPlaylists(), ...tracks.addedFiles];
    if (added.isEmpty) return source;
    final subtitles = [...source.subtitles, ...added];
    return switch (source) {
      RemoteSource() => source.copyWith(subtitles: subtitles),
      TorrentSource(:final streamUri) => TorrentSource(
        streamUri,
        subtitles: subtitles,
      ),
      LocalSource(:final uri) => LocalSource(uri, subtitles: subtitles),
    };
  }

  /// Gives the engine what [delivery] has of [source], and nothing of what it
  /// had. One that won't play it says so with an event.
  Future<void> _handOver(
    PlaybackSource source,
    Handed delivery, {
    required Duration startAt,
    required BufferBudget budget,
    required TrackPreferences preferences,
    required bool autoPlay,
    required bool keepPicture,
  }) async {
    _lastOpen = (source: source, delivery: delivery, startAt: startAt);
    // One that still had the film goes to it no more.
    if (_keptPicture) playback.letGo(isLive: isLive, paused: !autoPlay);
    // From the call on all it says is about the new source (rule 2 of the
    // port), and it may say that it failed before it has answered.
    _handedToEngine = true;
    _playAsked = null;
    final toShare = history.goesToShare && _pickedFile == null;
    _shareWay = toShare ? _ShareWay.unknown : _ShareWay.none;
    _furthest = Duration.zero;
    // Where they went counts for the whole session, not for one attempt.
    if (_viewerSought) _dropOtherPlace();
    _appSeeks = playback.seekRequests;
    // A film whose address only looks live goes on where it was.
    _givenStart = startAt > Duration.zero && !_sendsOnlyFromStart
        ? startAt
        : null;
    // This is its one try from there, unless it plays.
    if (_givenStart == null) _refusesPlace.remove(_attemptIndex);
    _watchLoad();
    // It takes over what it has ready, or lets go of it.
    _ready = null;
    playback.handsOver(startAt: _givenStart ?? Duration.zero);
    await engine.open(
      _withAddedFiles(delivery.source),
      start: _givenStart ?? _ownStartOf(source),
      autoPlay: autoPlay,
      budget: budget,
      preferences: preferences,
      liveTargetOffset: const Duration(milliseconds: kLiveDelayMs),
      keepPicture: keepPicture,
    );
    // It has this one: nothing plays what came before. Unless a later one was
    // quicker to be taken, and this is gone already.
    final before = _given.indexOf(delivery);
    if (before > 0) _given.sublist(0, before).forEach(_letGoOf);
  }

  /// Whether the server of the source that opens sends its file only from the
  /// start: an engine may refuse such a source for any other place. The film
  /// begins anew then, and its place stays kept ([PlaybackHistory.beginsAt]).
  bool get _sendsOnlyFromStart =>
      !_servesParts(_attemptIndex) &&
      (_fromStart.contains(_attemptIndex) ||
          _probes[_attemptIndex] == ProbeOutcome.unseekable);

  /// Whether what plays can go anywhere in it, as far as its server goes. The
  /// system's controls offer a seek by this alone. The app's bar knows more: it
  /// lets go where the film is at hand, and says why it can't elsewhere.
  bool get _goesAnywhere => !_sendsOnlyFromStart || _isLive;

  /// Whether what plays can go to [position]. Where the server only sends the
  /// whole film, an engine reads all of it up to there: minutes without a
  /// picture. What it holds is there at once, and so is the film's start.
  FutureOr<bool> _canGoTo(Duration position, SeekMode mode) {
    final dragged = mode != SeekMode.exact;
    if (_goesAnywhere) {
      return !_mayComeWhole || !dragged && _isAtHand(position)
          ? true
          : _goesUnlessWhole(position, dragged: dragged);
    }
    if (!dragged && _isAtHand(position)) return true;
    // The check has seen the first bytes alone, and there are servers that send
    // the whole film for those and any other part as it is asked for.
    final index = _attemptIndex;
    final generation = _generation;
    final asked = _middles[index] ??= _askForMiddle(index);
    // The film doesn't follow a finger, not even through what it holds: an
    // engine lets go of what is behind it, so there might be no way back once
    // the finger lifts at a place it can't go to.
    if (dragged) return false;
    return asked.then((_) {
      if (_disposed || generation != _generation) return false;
      return !_sendsOnlyFromStart || _isAtHand(position);
    });
  }

  /// Whether nobody knows if the server of what plays sends parts of its film.
  bool get _mayComeWhole {
    final link = _resolved?.streams.elementAtOrNull(_attemptIndex);
    return link != null &&
        !_isLive &&
        !_servesParts(_attemptIndex) &&
        partsAreUnknown(link.url);
  }

  /// [_canGoTo] where that is so ([_mayComeWhole]): the server is asked again,
  /// and only its clear word keeps the film where it is. One that says nothing
  /// holds up a single jump, for as long as a check takes. The film goes along
  /// with a finger meanwhile, as far as the engine does.
  FutureOr<bool> _goesUnlessWhole(Duration position, {required bool dragged}) {
    final index = _attemptIndex;
    final generation = _generation;
    final asked = _partsAsked[index] ??= _askForParts(index);
    if (dragged) return true;
    return asked.then((_) {
      if (_disposed || generation != _generation) return false;
      return !_sendsOnlyFromStart || _isAtHand(position);
    });
  }

  /// Asks the server of the source at [index] once more what the check asked,
  /// which knows a playlist from a film, and for the film's middle where it
  /// sends the whole of it.
  Future<void> _askForParts(int index) async {
    StreamResult? link() => _resolved?.streams.elementAtOrNull(index);
    final stream = link();
    if (stream == null) return;
    final result = await checkSource(
      stream,
      known: _read(knownServersProvider),
    );
    if (_disposed ||
        !identical(link(), stream) ||
        result.outcome != ProbeOutcome.unseekable) {
      return;
    }
    _onProbe(_resolveGeneration, index, ProbeOutcome.unseekable);
    await (_middles[index] ??= _askForMiddle(index));
  }

  void _sayFromStartOnly() {
    if (!_disposed && _sendsOnlyFromStart) {
      _notify(const PlaysFromStartOnlyNotice());
    }
  }

  /// Whether a film whose server only sends the whole of it is at [position] in
  /// no time.
  bool _isAtHand(Duration position) {
    final PlaybackValue(position: at, :buffered) = playback.value;
    // Where the engine doesn't say from where on it holds the film, it is taken
    // for the last 20 s.
    final held =
        engine.current.bufferedFrom ??
        (_furthest > at ? _furthest : at) - const Duration(seconds: 20);
    // An engine may not say how far it has loaded, as right after a seek.
    final loaded = buffered != null && buffered > at ? buffered : at;
    // The way back to the start is short wherever the film is, a minute ahead is
    // not.
    return position <= at && position < const Duration(minutes: 1) ||
        position >= held && position <= loaded;
  }

  /// Asks the server of the source at [index] for the film's middle. One that
  /// sends it can go anywhere, whatever the check found. One that says nothing
  /// is asked again at the next jump.
  Future<void> _askForMiddle(int index) async {
    StreamResult? link() => _resolved?.streams.elementAtOrNull(index);
    final stream = link();
    if (stream == null) return;
    final sent = await sendsMiddle(stream);
    // An answer is about the link that was asked, however often the others
    // were renewed meanwhile.
    if (_disposed || !identical(link(), stream)) return;
    if (sent == null) unawaited(_middles.remove(index));
    if (sent ?? false) _noteParts(index, _sentMiddle);
  }

  /// Whether the server of the source at [index] is known to send parts of its
  /// film.
  bool _servesParts(int index) =>
      _tookPlace.contains(index) || _sentMiddle.contains(index);

  /// The server of the source at [index] has sent a part of its film, as [seen]
  /// keeps.
  void _noteParts(int index, Set<int> seen) {
    seen.add(index);
    if (_probes[index] == ProbeOutcome.unseekable) {
      _onProbe(_resolveGeneration, index, ProbeOutcome.healthy);
    }
  }

  /// Nothing plays [plan]'s source, or ever will: what the gateway made for it
  /// goes back, once.
  void _letGoOf(DeliveryPlan plan) {
    if (plan is! Handed || !_given.remove(plan)) return;
    _holds.remove(plan)?.call();
    if (plan.via == AppRoute.direct) return;
    if (plan.source case final RemoteSource made) gateway.release(made);
  }

  void _letGoOfAll() => [..._given].forEach(_letGoOf);

  /// Runs the reachability check for [stream], opened without having been
  /// checked.
  ///
  /// Alongside the open, never in front of it: a pick is the viewer's choice
  /// and failover has already waited long enough. A "no" can still end the
  /// open - see [_abandonUnreachable] - but only on the terms set there.
  /// Stamped with the resolve it belongs to, like the race's own probes, so an
  /// answer that lands after the list has changed is dropped.
  void _checkWhileOpening(int index, StreamResult stream) {
    final generation = _resolveGeneration;
    final attempt = _generation;
    _onProbe(generation, index, ProbeOutcome.trying);
    unawaited(
      checkSource(
        stream,
        headAfterError: true,
        known: _read(knownServersProvider),
      ).then(
        (result) {
          _onProbe(generation, index, result.outcome);
          // A busy server may only be so for the check: some allow a film one
          // connection, and the engine has it.
          if (!result.outcome.reached && result.kind != CheckClass.busy) {
            _abandonUnreachable(attempt, index, result);
          }
          if (!_disposed && attempt == _generation) {
            _heardNobody(result.fault);
          }
        },
        onError: (Object _) =>
            _onProbe(generation, index, ProbeOutcome.unhealthy),
      ),
    );
  }

  /// Gives up on the source at [index], which the check has just found
  /// unreachable while it opened, for one known to work.
  ///
  /// Only the open that asked, and only before it has a picture - a source on
  /// screen was reached, whatever the probe says. And only when there is
  /// somewhere proven to go: the session a hand-picked source interrupted, or
  /// a source the check vouched for. With neither, the open carries on,
  /// because the probe is wrong about slow hosts and its word alone must not
  /// end the only hope left.
  ///
  /// The row keeps its "unreachable" once this has run, so picking it again
  /// opens it with no check to overrule the viewer: they have seen the verdict
  /// and asked anyway.
  ///
  /// A link that ran out, by [result], is asked for again first, while the engine
  /// goes on with this one.
  void _abandonUnreachable(int attempt, int index, CheckResult result) {
    if (_disposed || attempt != _generation || _attemptIndex != index) return;
    _policy.heard(index, result);
    // Recovery decides: only before the attempt's first picture, and only
    // with somewhere proven to go. An archive is left for whatever comes next.
    void giveUp({bool pauseNoted = false}) => _onFailure(
      result.isArchive && !_sawFrames
          ? FailureSign.unplayable
          : FailureSign.unreachableWhileOpening,
      result.isPage && !_isIntercepted(index)
          ? const LinkGoneFailure(_kPageForLog)
          : result.outcome == ProbeOutcome.notVideo
          ? const UnsupportedSourceFailure('not a video')
          : LinkGoneFailure.saidBy(result.status) || result.isSiteCheck
          ? LinkGoneFailure('HTTP ${result.status}')
          : result.fault == NetworkFault.certificate
          ? const NotSafeFailure()
          : const NoAnswerFailure(),
      pauseNoted: pauseNoted,
    );
    if (_maybeRenewed(
          result,
          played: _playedRows.contains(index),
          isOwnPage: _isOwnPage(index),
        ) &&
        _policy.phase == RecoveryPhase.watching) {
      // For nobody nothing is asked for. The engine will say it too, and that
      // is looked into on the return.
      if (!_attended) return;
      if (_askForLinkAgain(
        withoutHelp: () => giveUp(pauseNoted: true),
        stillOpening: true,
      )) {
        return;
      }
    }
    giveUp();
  }

  /// What the engine opens for [stream], or null when that has no address it can
  /// play. [playable] is what [playableUrlFor] made of its own, [live] whether it
  /// looks live, [torrent] whether the torrent server has it, and [clearKeys] are
  /// its keys.
  ///
  /// Nothing else makes a source: what an engine has got ready ([_getReady]) is
  /// of use for an equal one alone.
  PlaybackSource? _sourceOf(
    StreamResult stream, {
    required String playable,
    required bool live,
    bool torrent = false,
    Map<String, String> clearKeys = const {},
  }) => toPlaybackSource(
    stream,
    headers: playbackHeaders(stream),
    playableUrl: playable,
    torrent: torrent,
    clearKeys: clearKeys,
    isLive: _typedLive ? live : _liveHintFor(stream.url),
    isKnownFilm: isFilmByEntry(_args.item),
    windowsPaths: hasWindowsPaths,
    typed: isTypedLink(_args.item, _args.preloadedStreams),
    ownFiles: _ownFiles,
  );

  /// What the engine may hold of a film that [plan] is for.
  BufferBudget _budgetOf(
    BufferPlan plan, {
    required PlayerSettings settings,
    required EngineChoices choices,
  }) => budgetFromPlan(
    plan,
    platform: defaultTargetPlatform,
    // Until the device has said what it is, it may be a television.
    television: switch (form) {
      PlayerFormFactor.tv || PlayerFormFactor.unknown => true,
      _ => false,
    },
    userBufferMb: settings.bufferOverrideMb,
    userMaxBuffer: choices.bufferLength,
  );

  /// The read-ahead for [stream], opening as [media] on a network that is
  /// [metered] or not, under the rule in [bufferPlanFor], recorded in the QoE
  /// log.
  Future<BufferPlan> _planBuffer(
    StreamResult stream,
    BufferMedia media, {
    required bool metered,
  }) async {
    final memory = await _memory;
    // The next open's reading, taken while this one plays.
    _memory = readDeviceMemory();
    final plan = _bufferPlanOf(
      stream,
      media,
      episode: currentEpisode,
      measured: history.initialResume?.total,
      memory: memory,
      metered: metered,
    );
    _log.buffer({
      ...plan.toJson(),
      'totalMb': memory.totalMb,
      'freeMb': memory.freeMb,
      'metered': metered,
      'overrideMb': _currentSettings().bufferOverrideMb,
    });
    return plan;
  }

  /// [_planBuffer]'s answer for [stream], which is of [episode]. [measured] is
  /// how long that was when it played here before.
  BufferPlan _bufferPlanOf(
    StreamResult stream,
    BufferMedia media, {
    required Episode? episode,
    required DeviceMemory memory,
    required bool metered,
    Duration? measured,
  }) {
    final profile = _read(deviceProfileProvider).asData?.value;
    final item = _args.item;
    return bufferPlanFor(
      media: media,
      memory: memory,
      fallbackRamMb:
          profile?.physicalRamMb ??
          tierRamMb(profile?.tier ?? DeviceTier.standard),
      metered: metered,
      fileBytes: probedSizeOf(stream.url) ?? sizeFromLabel(stream.source),
      runtime: runtimeFor(
        measured: measured,
        episodeMinutes: episode?.runtime,
        itemMinutes: item.duration,
        tmdbMinutes: item is TmdbDetails ? item.runtime : null,
      ),
      label: stream.source,
      height: stream.quality,
      maxHeight: _guessedHeight,
      overrideMb: _currentSettings().bufferOverrideMb,
    );
  }

  /// The height by which the buffer rule turns the memory into seconds.
  ///
  /// On Apple's devices seconds are all that an engine goes by. The others stop
  /// at the budget's bytes by themselves, so a 4K picture gets fewer seconds
  /// than this says, and one of 1080 lines doesn't get as few.
  int? get _guessedHeight => switch (defaultTargetPlatform) {
    TargetPlatform.iOS || TargetPlatform.macOS => _renditionCap,
    _ => math.min(_renditionCap ?? kLighterHeight, kLighterHeight),
  };

  /// What kind of media [source] is, for the buffer rule.
  BufferMedia _bufferMediaFor(PlaybackSource source, {required bool live}) =>
      switch (source) {
        TorrentSource() => BufferMedia.torrent,
        LocalSource() => BufferMedia.local,
        RemoteSource() when live => BufferMedia.live,
        RemoteSource(:final uri) when looksLikeHls(uri) || looksLikeDash(uri) =>
          BufferMedia.adaptive,
        RemoteSource() => BufferMedia.httpFile,
      };

  /// Plugins hand back both real URLs and bare filesystem paths; only the
  /// former survive [Uri.parse].
  Uri? _playableUri(String raw) => addressOf(
    raw,
    windowsPaths: hasWindowsPaths,
    own: _ownFiles.contains(raw),
  );

  /// Where a reopen starts: where playback last was, which is where it is going
  /// while a seek is on its way. A live stream reopens at its live start;
  /// [_isLive] is the item's and the address's word, which a live window's
  /// length and seekability don't change. Where that is only a guess, the place
  /// is kept until the engine has said what plays.
  ///
  /// [row] is the source that opens, where that is another one. A place in a
  /// file picked out of a torrent is none in the title, nor the other way
  /// round. And a link that only its engine calls live says nothing about the
  /// title's others. One that broke off at the film's place and was begun anew
  /// isn't sent there again, nor to right before it, where an engine may have
  /// begun.
  Duration _reopenTarget([int? row]) {
    final url = row == null
        ? attemptStreamUrl
        : _resolved?.streams.elementAtOrNull(row)?.url;
    if (_isLive && _liveIsKnown && (_typedLive || url == attemptStreamUrl)) {
      return Duration.zero;
    }
    final place = history.placeIn(url);
    final broke = _beganAnew[row ?? _attemptIndex];
    return broke != null && place >= broke - _policy.limits.healthyPlayback
        ? Duration.zero
        : place;
  }
}
