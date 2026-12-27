part of '../player_session.dart';

/// What the side panel and the start-up view show, and what is picked in them.
extension PlayerSessionPicks on PlayerSession {
  /// What "the same media" means to the panel: the episode being played and
  /// the URL this session was launched from.
  ///
  /// Both move together on an advance and neither moves on a re-resolve, a
  /// failover or a hand-picked source, which is exactly the distinction the
  /// keep-previous rule in [_publishPanelData] has to make.
  Object get _panelMedia => (currentEpisode, _videoUrl);

  /// Publishes what the panel shows, from the fields as they stand now.
  ///
  /// Called from every mutation point of its inputs rather than from build:
  /// several of them are bare field writes with no frame behind them
  /// (`_attemptIndex` during a failover), and the panel is a route of its own
  /// that the screen's build does not reach. [PanelData]'s equality drops a
  /// publish that changed nothing, so calling it liberally costs no rebuilds.
  void _publishPanelData() {
    if (_disposed) return;
    final resolved = _resolved;
    final previous = _panelData.value;
    // Never hand an open panel an empty list mid re-resolve: on a television
    // the focused row would unmount and nothing would hold focus. Until the
    // candidates or the resolution exist, the last list stands with no tick.
    //
    // Only for the same media. An advance is not a re-resolve: unscoped, a
    // panel open across an episode ending would go on listing the finished
    // episode's sources, and picking one would act on media no longer playing.
    final media = _panelMedia;
    final carryOver = media == _publishedSourcesMedia;
    final sources =
        resolved?.streams ??
        (carryOver
            ? (_candidates.isNotEmpty ? _candidates : previous.sources)
            : const <StreamResult>[]);
    _publishedSourcesMedia = media;
    _panelData.value = PanelData(
      sources: sources,
      // -1 whenever nothing is playing, which is a re-resolve or the failed
      // stage: the candidate that just died is still in [_attemptIndex], and
      // publishing it would badge a dead source 'Now playing'.
      currentSourceIndex:
          (resolved == null || _stage == PlayerStage.failed || _rests)
          ? -1
          : _attemptIndex,
      // A copy, so a later _probes.clear() cannot empty the chips under an
      // open panel.
      probes: Map<int, ProbeOutcome>.unmodifiable(_probes),
      failedSources: Set<int>.unmodifiable(failedRows),
      playedSources: Set<int>.unmodifiable(_playedRows),
      qualityFilteredFallback: resolved?.qualityFilteredFallback ?? false,
      // None while nothing plays: a failed stage has no stream to choose a
      // quality of.
      qualityLadder: _stage == PlayerStage.failed
          ? const <int>[]
          : _qualityLadder,
      qualityPick: _qualityPick,
      // The list the next arrow walks, filtered the same way, so what the
      // panel offers and what Next does can never disagree.
      episodes: effectiveEpisodes(_args.item, currentEpisode),
      seasonNames: _args.item.seasonNames ?? const [],
      // As the title's page has it: an add-on's episode without a season is one.
      hasSpecials:
          _args.item.source == kAddonItemSource &&
          (_args.item.episodes?.any((episode) => episode.season > 0) ?? false),
      currentEpisode: currentEpisode,
      files: torrentFilesOf(torrent.status),
      currentFileIndex: _playingFile,
      // The show title always; season and episode only when the file playing
      // is known to be that episode. A hand-picked pack file may not be the
      // one the URL match named (see [currentEpisode]), so they are dropped
      // then rather than scoping the search to the wrong episode.
      subtitleTarget: SubtitleSearchTarget.of(
        _args.item,
        _pickedFile != null ? null : currentEpisode,
      ),
    );
  }

  /// Moves off a source that plays but plays badly - failover only reacts to
  /// outright failure.
  ///
  /// [onTrial] is false when the picker was opened from the failed stage: there
  /// is no working session behind it to put back, so a pick that will not play
  /// should walk the failover ladder like any other candidate.
  void pickSource(int index, {required bool onTrial}) {
    if (_disposed) return;
    // Whoever waits for this goes on after it.
    _endChoosing();
    // Before this resolve has opened anything there is nothing to switch away
    // from, so a pick is this resolve's choice: it ends the probe race if the
    // race is still running, and [_start] opens it either way. Recorded as
    // well as sent, because a pick landing as the race finishes would
    // otherwise be completed into a race nobody is listening to any more.
    if (_awaitingFirstOpen) {
      // Only against this resolve's own list. Until the plugin answers, a list
      // on screen - the panel keeps the last one up through a re-resolve - is
      // the previous resolve's, and its row numbers mean nothing in the next.
      if (index < 0 || index >= _candidates.length) return;
      _pickedBeforeOpen = index;
      _pickedRows.add(index);
      _letPlayAsItCan(index);
      _changed();
      final pick = _pick;
      if (pick != null && !pick.isCompleted) pick.complete(index);
      return;
    }
    // Picking the row already playing is a no-op - but in the failed stage, and
    // while somebody chooses after a failure, nothing is playing, and picking
    // the candidate the ladder died on is a deliberate 'try that one again'.
    if (index == _attemptIndex && _stage != PlayerStage.failed && !_rests) {
      return;
    }
    if (_resolved == null) return;
    // Carry the position across, exactly as failover does, including before
    // the first sample lands.
    final at = _reopenTarget(index);
    // The pick is on trial: recovery remembers what it interrupted, so its
    // failure puts that back rather than taking the session down with it. A
    // hand-picked source otherwise deserves the full ladder rather than the
    // leftovers of the walk that already failed.
    if (!onTrial) _policy.reset();
    _letPlayAsItCan(index);
    _pickedRows.add(index);
    unawaited(
      _openAttempt(
        index,
        startAt: at,
        reason: 'pick',
        revertTo: onTrial ? _attemptIndex : null,
      ),
    );
  }

  /// Mirror [index] opens as it can, also when the engine plays only a part of
  /// it, or only from its start: a viewer's pick that waited for the others
  /// would jump back.
  void _letPlayAsItCan(int index) {
    _refusesPlace.remove(index);
    _breaksAtPlace.remove(index);
    _deferred.remove(index);
    _playsInPart.add(index);
  }

  /// A quality picked in the Quality tab: a height, or null for Auto.
  ///
  /// Holds for the rest of this player session. A pick of what plays already
  /// changes only the tick.
  void pickQuality(int? height) {
    if (_disposed || _resolved == null || _stage != PlayerStage.playing) return;
    if (height == _qualityPick) return;
    _qualityPick = height;
    _publishPanelData();
    _lowering = null;
    _dropLighterTrial();
    // Back to Auto, the quality is the player's to choose again, and so is the
    // step down.
    if (height == null &&
        _isTaller(adaptiveMaxHeight) &&
        _toldTooHeavy.remove(_attemptIndex)) {
      _watchDrops();
    }
    _applyQualityPick();
  }

  /// The video tracks of an engine that chooses among them by itself, and
  /// lets the viewer choose: their heights are the Quality tab's rows.
  void _onVideoTracks() {
    final ladder = switch (engine.capabilities.videoSelection) {
      VideoSelection.none => const <int>[],
      VideoSelection.pin || VideoSelection.cap => videoLadderOf(engine.tracks),
    };
    // A reopen of this source keeps its rows until the tracks are back.
    _qualityLadderOf = attemptStreamUrl;
    if (!listEquals(ladder, _qualityLadder)) {
      _qualityLadder = ladder;
      _publishPanelData();
    }
    _applyQualityPick();
  }

  /// Asks for the viewer's quality, or else for the one the device can keep up
  /// with ([_heldTo]), unless this open was asked for it already.
  /// Again after each open: a choice ends with the next one, and another
  /// source has other tracks, so it is the height that is remembered.
  void _applyQualityPick() {
    if (_qualityLadder.isEmpty) return;
    final wanted = videoTrackFor(_qualityPick ?? _heldTo, engine.tracks);
    if (wanted == null || wanted == _videoAsked) return;
    _videoAsked = wanted;
    _log.track(kind: 'video', id: _qualityPick ?? wanted.id);
    unawaited(engine.selectTrack(wanted));
  }

  /// A row selected on the startup view.
  ///
  /// Never on trial: the view is only up while nothing is playing, so there is
  /// no session behind the pick to put back if it will not open, and it walks
  /// the failover ladder from there like any other source.
  void pickFromStartup(int index) {
    if (_disposed || (_pickCooldown?.isActive ?? false)) return;
    // A remote repeats OK while it is held. Without this one long press on a
    // row whose source fails fast reopens it again and again.
    _pickCooldown = Timer(const Duration(milliseconds: 700), () {});
    pickSource(index, onTrial: false);
  }

  /// Opens the source in [row], whose link ran out while whoever gave it had no
  /// new one. Now they may: the site that stood in the way has let us in.
  void renewLink(int row) {
    if (_disposed) return;
    _mayRenew(row);
    pickSource(row, onTrial: false);
  }

  /// The row the startup view marks as being opened, or null when none is.
  ///
  /// Not [_attemptIndex] until this resolve has opened something: that still
  /// names the last resolve's source, or nothing at all. Until then it is the
  /// row the viewer picked, if they have.
  int? get openingIndex {
    if (_stage == PlayerStage.failed) return null;
    if (_awaitingFirstOpen) return _pickedBeforeOpen;
    return _rests ? null : _attemptIndex;
  }
}
