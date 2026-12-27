part of '../player_session.dart';

/// Which episode plays, and what comes after it.
extension PlayerSessionEpisodes on PlayerSession {
  /// The episode this session is playing: an explicitly passed episode wins,
  /// otherwise match the route's token against the series' own episode list.
  Episode? get currentEpisode {
    if (_episode != null) return _episode;
    final type = _args.item.contentType;
    final isSeries =
        type == MultimediaContentType.series ||
        type == MultimediaContentType.anime;
    if (!isSeries) return null;
    return _args.item.episodes?.firstWhereOrNull((e) => e.url == _videoUrl);
  }

  /// Whether an episode follows this one. Recomputed rather than cached so it
  /// cannot go stale after an advance.
  bool get hasNext => nextEpisode != null;

  /// The episode after this one, or null: a film, or the end of the list.
  Episode? get nextEpisode => _whatFollows.next;

  /// What follows this one, as the viewer wants it: with "Skip filler episodes" on
  /// the next of the story, once the title's page knows which those are.
  NextEpisodeLookup get _whatFollows => nextEpisodeFor(
    item: _args.item,
    current: currentEpisode,
    videoUrl: _videoUrl,
    moreEpisodes: _args.moreEpisodes,
    passes: passedNow(_read, _args.item),
  );

  /// The episode before this one, recomputed for the same reason.
  Episode? get previousEpisode => previousEpisodeFor(
    item: _args.item,
    current: currentEpisode,
    videoUrl: _videoUrl,
  );

  /// The bars' Next.
  void next() {
    if (_mayGoOnTo(nextEpisode)) unawaited(_advance());
  }

  /// The ended card's Next. Not `automatic`: this is the viewer changing their
  /// mind, and the refusal that stopped the advance must not stop them.
  void nextFromEnded() {
    if (!_mayGoOnTo(nextEpisode)) return;
    _ended = null;
    _changed();
    unawaited(_advance());
  }

  /// Play, on the up-next card.
  void acceptUpNext() {
    _nextEpisodeOffer = null;
    _changed();
    next();
  }

  /// Cancel, on the up-next card.
  void declineUpNext() {
    _nextEpisodeOffer = null;
    _nextEpisodeDeclined = true;
    _changed();
  }

  /// Moves to the next episode in place, on the engine there is.
  ///
  /// In place rather than a fresh route, which would tear down and rebuild the
  /// native view. The cost is that every per-episode field has to be reset by
  /// hand, so the reset is a single block rather than scattered.
  ///
  /// [automatic] marks the end-of-media caller, and is the only one that a
  /// refusal applies to, or "Play next episode" switched off: pressing Next in
  /// the chrome or on the ended card is the viewer asking for it.
  Future<_Advance> _advance({bool automatic = false}) async {
    // [_Advance.playing] rather than a refusal: a player that is gone has no card
    // to show, and an advance already in flight owns the transition - the
    // outgoing engine delivers its `ended` late, and that call must not raise
    // a card over the episode already loading.
    if (_disposed || _handedBack || _advancing) return _Advance.playing;
    _advances++;
    try {
      final lookup = _whatFollows;

      // The outgoing episode's session ends first.
      history.finish(goesOn: true);

      final next = lookup.next;
      if (next == null) {
        // Only a located last episode means "finished". A current episode we
        // could not find in the list means "don't know", and deleting the
        // series on that would cascade across every per-episode row.
        if (lookup.isFinalEpisode) {
          clearFinishedFromHistory(read: _read, item: _args.item);
        }
        return lookup.isUnknown ? _Advance.unknown : _Advance.finished;
      }

      // Cancel on the up-next card has to survive end of media: nothing is
      // rolled forward here, and the card offers the episode back, so a binge
      // is still one press away.
      if (automatic &&
          (_nextEpisodeDeclined ||
              !_read(playsNextProvider) ||
              !may(EpisodeAct(next, isByItself: true)))) {
        return _Advance.declined;
      }

      // Asked for by the viewer it is as any other pick ([pickEpisode]).
      if (automatic) {
        rollForwardHistory(read: _read, item: _args.item, next: next);
      }
      await _startEpisode(next, comesOn: true);
      return _Advance.playing;
    } finally {
      _advances--;
    }
  }

  /// Goes back one episode.
  ///
  /// The mirror of [_advance] with the two things that only make sense going
  /// forwards left out: there is no ended card to raise, because the list
  /// running out backwards simply means the button was not rendered, and
  /// nothing is cleared from history - `clearFinishedFromHistory` is the
  /// series finishing, which is not what stepping back is.
  ///
  /// It does take the same [_advancing] latch. The two directions move the
  /// same engine to a different episode, and letting one start while the
  /// other is in flight is how a viewer ends up two episodes from where they
  /// pressed.
  Future<void> previous() async {
    if (_disposed || _handedBack || _advancing) return;
    final previous = previousEpisode;
    if (previous == null || !_mayGoOnTo(previous)) return;
    _advances++;
    try {
      // The outgoing episode's session ends first, exactly as an advance ends
      // it.
      history.finish(goesOn: true);
      await _startEpisode(previous);
    } finally {
      _advances--;
    }
  }

  /// Plays [next] because the viewer asked for it from the panel, rather than
  /// because the last one ended.
  ///
  /// Everything the advance does apart from choosing the episode, so the two
  /// cannot drift: the same per-episode reset, the same look on disk for a
  /// downloaded copy.
  ///
  /// Continue watching stays on the episode it is on until the viewer is in this
  /// one: whoever only looks into it goes on where they were
  /// ([PlaybackProgressRecorder.record]).
  Future<void> pickEpisode(Episode next) async {
    if (_disposed || _handedBack || _advancing || next == currentEpisode) {
      return;
    }
    if (!_mayGoOnTo(next)) return;
    _advances++;
    try {
      // The outgoing episode's session ends first, exactly as it does when one
      // runs out.
      history.finish(goesOn: true);
      await _startEpisode(next);
    } finally {
      _advances--;
    }
  }

  /// Swaps this session onto [next], on the engine it already has. With [links]
  /// nobody is asked for any. [start] says where it begins; one that is held
  /// begins at its start, and any other where the viewer had left it, unless they
  /// only had its last minutes left and [comesOn] from the episode before.
  Future<void> _startEpisode(
    Episode next, {
    List<StreamResult>? links,
    LaunchStart? start,
    bool comesOn = false,
  }) async {
    _movedOn = true;
    _comesOn = comesOn;
    _beginsAt = start?.at ?? (isInHand ? Duration.zero : null);
    _playAsked = start?.isPaused ?? false ? false : null;
    _goesTo = null;
    final ahead = _takeAhead(next.url);
    // What the engine says from here on is about the last episode. Taking the
    // delays back below makes some engines speak at once, and the tracks they
    // name would be remembered as this one's.
    _handedToEngine = false;
    // Per-episode reset. The history's session is begun again by _start();
    // _generation and the attempt/edge flags are _openAttempt()'s. These are
    // the ones nothing else clears.
    history.sample = null;
    history.lastStreamUrl = null;
    // Now rather than in _start(): the download lookup below can take a
    // moment, and the startup view is up through it listing whatever
    // sources it is given - which must not be the finished episode's.
    _forgetSources();
    _awaitingFirstOpen = true;
    _pickedBeforeOpen = null;
    if (_stage == PlayerStage.failed) {
      // Another episode after one that would not play starts as Retry does.
      unawaited(system.keepScreenOn(true));
      _stage = PlayerStage.resolving;
      _failure = null;
      _notice = null;
    }
    // The next episode's tracks are its own. The languages the viewer picked by
    // hand go on, and nothing else does; a subtitle file they added was for the
    // last episode as well.
    tracks.nextEpisode();
    // So are its delays: lip-sync set for the last episode was set for its
    // file, and the engine gives every new media the ones last set.
    _forgetDelays();
    _preloaded = null; // route sources belong to the first episode only
    forgetSkipSegments(); // previous episode's intro/outro
    // Both offers belong to the episode that just ended. The refusal
    // especially: "not this time" must not silence the next episode's card.
    _nextEpisodeOffer = null;
    _nextEpisodeDeclined = false;
    // A card left standing over an episode that is loading would offer Start
    // Over on media nobody is watching any more.
    _ended = null;
    _showResumeHint = false;
    torrent.clearForNewEpisode();
    _publishPanelData();

    // The outgoing episode's last picture comes down here, before the first
    // await, and not in _openAttempt where every other attempt drops it.
    // Everything between here and the next open - the download lookup, the
    // plugin resolve - can take seconds over a frozen frame.
    _betweenEpisodes = true;
    _setKeptPicture(false);
    _setSawFrames(false);
    _setStatus(null);

    _episode = next;
    _publishPanelData();
    _changed(); // title/subtitle follow the new episode
    // A downloaded episode plays from disk, exactly as the details screen
    // does when it launches the first one.
    final saved = links == null ? await _savedCopyOf(next) : null;
    if (_disposed) return;
    _preloaded = links ?? saved?.links;
    _ownFiles = PlayerSession._filesOf(saved?.links);
    _videoUrl = saved?.videoUrl ?? next.url;
    _publishPanelData();

    // After the call, not after its end: by then it has written down whom it
    // asks for links, which the start-up view says.
    final started = _start(
      ahead: saved == null && links == null ? ahead : null,
    );
    _changed();
    await started;
  }

  /// The copy of [episode], or of the film, that is saved on the device, and null
  /// when there is none.
  ///
  /// It is the one link of its list, so the history keeps the episode's own
  /// address and the subtitles saved beside the file come along. The list calls
  /// it as it does the copy that Library or a title's page plays
  /// (`launchOfSaved`), never by the provider it came from. While the app has no
  /// downloads of its own it is v2's, whose path is the address itself.
  Future<({String videoUrl, List<StreamResult>? links})?> _savedCopyOf(
    Episode? episode,
  ) async {
    try {
      final downloads = _read(titleDownloadsProvider);
      if (downloads == null) {
        final local = await _read(downloadServiceProvider)
            .getDownloadedFile(_args.item, episode: episode);
        return local == null ? null : (videoUrl: local.path, links: null);
      }
      final copy = await downloads.copyOf(_args.item, episode);
      if (copy == null) return null;
      return (
        videoUrl: episode?.url ?? _videoUrl,
        links: [
          StreamResult(
            url: copy.path,
            source: textsIn(_read(appLocaleProvider)).downloaded,
            providerName: '',
            subtitles: copy.subtitles,
          ),
        ],
      );
    } catch (_) {
      // The lookup is a convenience; fall back to streaming.
      return null;
    }
  }

  /// Plays the finished media again, from the top.
  ///
  /// Through [_start] rather than a mere `play()`: it is the only path that
  /// mints a fresh token, recorder and tracker - which this session needs,
  /// because `finish()` has already fired - and that re-resolves a URL which
  /// may have expired during the credits. A film that ended far too early has a
  /// place still, and it is the one it can't go on from.
  void startOver() {
    if (_disposed || !may(const JumpAct(Duration.zero))) return;
    _beginsAt = _goesTo = null;
    _comesOn = false;
    history.sample = null;
    _handedToEngine = false;
    // The refusal was made about the previous viewing of this episode. Left
    // set, the whole re-watch runs with the auto-advance silently off. The
    // offer goes with it: it belongs to the run that just ended.
    _nextEpisodeDeclined = false;
    _nextEpisodeOffer = null;
    _ended = null;
    // A file picked out of a torrent plays again itself: the torrent's link
    // would open the torrent's own.
    if (_pickedFile != null) return _playFileAgain();
    _forgetSources();
    _changed();
    _setKeptPicture(false);
    // The finished picture comes down here, before the first await, for the
    // reason [_startEpisode] drops it in the same place: the resolve can take
    // seconds, and they would otherwise be spent on a frozen last frame.
    _setSawFrames(false);
    _setStatus(null);
    unawaited(_start(fromTop: true));
    _changed();
  }

  /// Plays the file picked out of a torrent again, from the top. Its server is
  /// this device, so its address is as good as it was.
  void _playFileAgain() {
    history
      ..beginAgain(episode: currentEpisode, videoUrl: _videoUrl)
      ..filePicked(attemptStreamUrl!);
    _policy.reset();
    _setKeptPicture(false);
    _setSawFrames(false);
    _setStatus(null);
    _changed();
    unawaited(
      _openAttempt(_attemptIndex, startAt: Duration.zero, reason: 'again'),
    );
  }

  /// Raises the ended card, once. On a locked screen it waits for the lock.
  void _showEnded(EndedKind kind) {
    if (_disposed || _ended == kind) return;
    _ended = kind;
    _changed();
  }

  /// Starts the whole resolve-and-open chain again from the failed stage.
  ///
  /// Deliberately from [_start] rather than from the last candidate: the
  /// failure may have been in resolution itself, and every recovery budget is
  /// spent by the time the failed stage is reachable.
  void retry() {
    if (_disposed) return;
    _policy.reset();
    _signInIsOver();
    // Awake from here: resolving again can take seconds before the open.
    unawaited(system.keepScreenOn(true));
    // A Stremio title's links came from its add-on, and by now every one of
    // them has failed - or expired, on a page left open: ask it again.
    if (_args.item.source == kAddonItemSource) _preloaded = null;
    // Nor can a saved copy play whose file is gone: ask for links. One that is
    // still there is tried again, for with no network there is nothing else.
    // The one on another machine is looked for further down.
    if (_preloaded case [final copy]
        when savedFileIsGone(copy.url, windowsPaths: hasWindowsPaths)) {
      _preloaded = null;
    }
    _stage = PlayerStage.resolving;
    _failure = null;
    _notice = null;
    _forgetSources();
    _publishPanelData();
    // An answer that was kept holds the links that have just failed.
    unawaited(switch (_preloaded) {
      [final copy] when _ownFiles.contains(copy.url) && isShared(copy.url) =>
        _startWithShared(copy.url),
      _ => _start(again: true),
    });
    _changed();
  }

  /// [retry] with a saved copy at [path] on another machine. That one can be off,
  /// and then the answer takes long: with none the links are asked for.
  Future<void> _startWithShared(String path) async {
    final generation = ++_resolveGeneration;
    final copy = _preloaded;
    final isThere = await sharedFileIsThere(path);
    // Another episode may have been picked meanwhile.
    if (_disposed ||
        generation != _resolveGeneration ||
        !identical(copy, _preloaded)) {
      return;
    }
    if (!isThere) {
      _preloaded = null;
      _ownFiles = const {};
    }
    await _start(again: true);
  }

  /// Raises the up-next card in the closing seconds of an episode.
  ///
  /// Position-driven rather than end-of-media driven, so the viewer decides
  /// during the credits.
  void _maybeOfferNextEpisode(ProgressSample sample) {
    // _advancing matters: the transition awaits a download lookup and a full
    // resolve, and a late tick from the outgoing episode would re-arm the card
    // over the episode already loading.
    if (_nextEpisodeDeclined || _advancing || isInHand || _isLive) return;
    if (_nextEpisodeOffer case final offered?) {
      // It is another one now that somebody knows which are filler.
      final next = nextEpisode;
      if (next == null || next.url == offered.url) return;
      _nextEpisodeOffer = next;
      return _changed();
    }
    if (sample.duration - sample.position > _kNextEpisodeLeadIn) return;
    final next = nextEpisode;
    if (next == null) return;
    _nextEpisodeOffer = next;
    _offerFrom = null;
    _changed();
  }

  /// Takes the card away from a viewer who has gone back before its place. That
  /// is no refusal: it comes again there.
  void _maybeWithdrawOffer(PlaybackValue value) {
    if (_nextEpisodeOffer == null || value.duration <= Duration.zero) return;
    final from = _offerFrom ?? value.duration - _kNextEpisodeLeadIn;
    if (value.position >= from - _kOfferSlack) return;
    _nextEpisodeOffer = null;
    _changed();
  }

  /// Raises the same card because the viewer pressed Skip Outro, rather than
  /// because the position reached the last fifteen seconds.
  ///
  /// The one deliberate asymmetry is the refusal: the automatic path
  /// early-returns on [_nextEpisodeDeclined], this one clears it. "Not this
  /// time, automatically" must not veto "yes, now, on purpose".
  void offerUpNextNow() {
    if (_disposed) return;
    // The same two guards the automatic path opens with, for the same
    // reasons: an advance in flight already owns the transition and a card
    // raised into it would stand over the episode already loading, and a live
    // channel has no next episode to offer.
    if (_advancing || isInHand || _isLive) return;
    final next = nextEpisode;
    if (next == null) return;
    _nextEpisodeDeclined = false;
    _nextEpisodeOffer = next;
    // The chip that asked stands from the start of the credits on.
    final at = playback.value.position;
    _offerFrom = _credits.where((start) => start <= at).maxOrNull ?? at;
    _changed();
  }

  /// Takes back the delays of the episode that ended.
  void _forgetDelays() {
    _delayedLink = null;
    final value = playback.value;
    if (value.audioDelay == Duration.zero &&
        value.subtitleDelay == Duration.zero) {
      return;
    }
    unawaited(
      playback.setDelays(audio: Duration.zero, subtitles: Duration.zero),
    );
  }

  /// How much of [episode] the viewer has already seen, for the panel's
  /// Episodes tab.
  ///
  /// Asked per row as the list builds it, never precomputed into a map: every
  /// call costs a SHA-256 over the episode key plus up to four store reads.
  /// See `EpisodeProgressLookup`.
  ///
  /// `isWatched` is asked first and short-circuits, because it is the only
  /// authority that honours an explicit mark from the details screen.
  /// `item.url` is the series key both stores are written under
  /// (playback_progress.dart).
  EpisodeProgress episodeProgress(Episode episode) {
    final mainUrl = _args.item.url;
    if (_read(episodeWatchRepositoryProvider).isWatched(mainUrl, episode)) {
      return const EpisodeProgress(watched: true);
    }
    final place = _read(historyRepositoryProvider).placeOf(_args.item, episode);
    if (place == null || place.durationMs <= 0) return EpisodeProgress.none;
    return EpisodeProgress(
      fraction: (place.positionMs / place.durationMs).clamp(0.0, 1.0),
    );
  }
}
