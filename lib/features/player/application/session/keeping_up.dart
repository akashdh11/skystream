part of '../player_session.dart';

/// The record's word for an open in a lower quality, because the device has no
/// decoder for the one before.
const String _kLighter = 'lighter';

/// A device that can't keep up with the picture: the engine is asked how many
/// pictures it has dropped.
extension _KeepingUp on PlayerSession {
  /// How many windows of the count the lower quality may take to be seen. Some
  /// engines play out what they have loaded first, two minutes at most.
  static const int _windowsToLower = 24;

  /// From an open's first picture to the next open. The viewer is told once for
  /// a source, and the engine isn't asked after that.
  void _watchDrops() {
    _dropsTimer?.cancel();
    if (!engine.capabilities.stats || _toldTooHeavy.contains(_attemptIndex)) {
      return;
    }
    final drops = PictureDrops();
    _dropsTimer = Timer.periodic(
      PictureDrops.window,
      (timer) => unawaited(_countDrops(drops, timer)),
    );
  }

  Future<void> _countDrops(PictureDrops drops, Timer timer) async {
    final value = playback.value;
    // Hurried on, an engine leaves pictures out on purpose. And a small window
    // has no room to say anything.
    if (!value.moving || value.rate > 1 || !_foreground || _inPip) {
      return drops.startOver();
    }
    // The better picture is still up, and nobody has seen how the lower one
    // plays.
    if (_lowering case (:final from, :final windows)?) {
      _lowering = windows > 0 ? (from: from, windows: windows - 1) : null;
      return drops.startOver();
    }
    final seeks = playback.seekRequests;
    final PlaybackStats stats;
    try {
      stats = await engine.stats();
    } on Object {
      return drops.startOver();
    }
    if (_disposed || !timer.isActive) return;
    final tooHeavy = drops.counted(
      dropped: stats.droppedFrames,
      shown: stats.renderedFrames,
      seeks: seeks,
    );
    if (!tooHeavy) return;
    timer.cancel();
    talker.warning(
      'Playback: the device can\'t keep up, ${stats.droppedFrames} pictures '
      'dropped and ${stats.renderedFrames ?? 'an unknown number'} shown',
    );
    if (_goesLighter()) return;
    _toldTooHeavy.add(_attemptIndex);
    _notify(TooHeavyNotice(_whereLighter()));
  }

  /// Whether a [limit] on the picture's height leaves room above
  /// [kLighterHeight]. Null is no limit.
  bool _isTaller(int? limit) => limit == null || limit > kLighterHeight;

  /// The tallest quality of what is open under a [limit]. Null while none is
  /// known.
  int? _tallestUnder(int? limit) => limit == null
      ? _qualityLadder.firstOrNull
      : heightUnderCap(limit, _qualityLadder);

  /// Whether the source that is open comes in several qualities of one film. The
  /// pictures of one file needn't be the same film: a second angle, or a layer
  /// that is none by itself.
  bool get _hasQualities => switch (_lastOpen?.source) {
    RemoteSource(:final mediaType) => mediaType != MediaType.progressive,
    _ => false,
  };

  /// Has automatic quality take [kLighterHeight] at most from here on, and says
  /// whether that helps: where the source plays in a better one and has one to go
  /// down to. What the viewer picked is left alone.
  ///
  /// The film plays on meanwhile, as when a viewer picks a quality. It holds for
  /// what this player opens later as well, so it happens once: the device won't
  /// be quicker with the next episode, and whoever wants more can pick it.
  bool _goesLighter() {
    const most = kLighterHeight;
    if (_qualityPick != null || !_isTaller(adaptiveMaxHeight)) return false;
    if (!_hasQualities) return false;
    // Another quality of a live channel may begin at its edge, and whoever
    // watches behind it would lose their place.
    final now = engine.current;
    if (now.isLive && now.seekableEnd != null && !now.atLiveEdge) return false;
    final height = nearestLadderHeight(
      playback.value.videoSize?.height,
      _qualityLadder,
    );
    final lower = heightUnderCap(most, _qualityLadder);
    if (height == null || lower == null || lower > most || lower >= height) {
      return false;
    }
    adaptiveMaxHeight = most;
    _heldTo = most;
    _lowering = (from: height, windows: _windowsToLower);
    _applyQualityPick();
    // Only an open's first picture starts the next count.
    _watchDrops();
    return true;
  }

  /// The device can't decode what plays ([kind]), and automatic quality may have
  /// chosen too tall a picture for it: the same source opens once more with
  /// [kLighterHeight] at most, at the same place, before another one is tried.
  /// False where nothing speaks for it, and where that was tried already.
  bool _opensLighter(FailureKind kind) {
    final cap = renditionCapFor(
      heldTo: adaptiveMaxHeight,
      preferenceHeight: _preferenceHeightAtOpen,
    );
    final url = attemptStreamUrl;
    if (kind != FailureKind.decoder ||
        url == null ||
        _lighterTrial != null ||
        _qualityPick != null ||
        _linkAsk != null ||
        !_isTaller(cap) ||
        !_hasQualities) {
      return false;
    }
    // The qualities may not be known yet: it can fail before it lists them.
    final chosen = _tallestUnder(cap);
    final lighter = heightUnderCap(kLighterHeight, _qualityLadder);
    if (chosen != null &&
        lighter != null &&
        (lighter >= chosen || lighter > kLighterHeight)) {
      return false;
    }
    talker.warning('Playback: no decoder for it, so once more in a lower one');
    // Otherwise recovery noted it as the failure came.
    if (_policy.phase == RecoveryPhase.watching) _notePauseAtFailure();
    _log.waitEnd();
    final was = nearestLadderHeight(
      playback.value.videoSize?.height,
      _qualityLadder,
    );
    _lighterTrial = (of: url, before: adaptiveMaxHeight, cap: cap, was: was);
    adaptiveMaxHeight = kLighterHeight;
    unawaited(
      _openAttempt(
        _attemptIndex,
        startAt: _reopenTarget(),
        reason: _kLighter,
        keepPicture: true,
        autoPlay: _playsAfterFailure,
      ),
    );
    return true;
  }

  /// The try with a lower quality is over without a picture: it wasn't the
  /// height, and what opens next may be as tall as before.
  void _dropLighterTrial() {
    final trial = _lighterTrial;
    if (trial == null) return;
    _lighterTrial = null;
    adaptiveMaxHeight = trial.before;
  }

  /// Tells the viewer that automatic quality went down, once its picture is up.
  void _noteLighter() {
    if (_lowering == null && _lighterTrial == null) return;
    // Until the engine has the new open, the picture is the one before.
    if (!_handedToEngine || !playback.value.pictured) return;
    final now = nearestLadderHeight(
      playback.value.videoSize?.height,
      _qualityLadder,
    );
    if (now == null || now > kLighterHeight) return;
    var from = _lowering?.from;
    if (_lighterTrial case final trial?) {
      final tallest = _tallestUnder(trial.cap);
      // Nothing taller was ever there.
      if (tallest == null || tallest <= now) return _dropLighterTrial();
      from = trial.was ?? tallest;
      // It may have failed on its way to a taller one, or for no reason of size:
      // the limit stays, but what would be said might not be so.
      if (from <= now) from = null;
    }
    _lowering = _lighterTrial = null;
    if (from != null) _notify(LighterQualityNotice(now, tooHeavy: from));
  }

  /// The tab of the options panel with something lighter: this source in a lower
  /// quality, or else another one. Null where there is neither.
  PlayerPanelTab? _whereLighter() {
    final size = playback.value.videoSize;
    final height = nearestLadderHeight(size?.height, _qualityLadder);
    if (height != null && height > _qualityLadder.last) {
      return PlayerPanelTab.quality;
    }
    final streams = _resolved?.streams ?? const <StreamResult>[];
    final own = streams.elementAtOrNull(_attemptIndex);
    final lines =
        linesOfPicture(size) ?? (own == null ? null : linesOfSource(own));
    if (lines == null) return null;
    for (final (index, stream) in streams.indexed) {
      if (index != _attemptIndex &&
          !_failedRows.contains(index) &&
          isLighter(linesOfSource(stream), than: lines)) {
        return PlayerPanelTab.sources;
      }
    }
    return null;
  }
}
