part of '../player_session.dart';

/// What makes a stream live.
extension _Live on PlayerSession {
  /// How long the picture of a title that was live before is up without a length
  /// until it is taken for a channel again. A film's can come a moment after it,
  /// and yesterday's event may be a recording today.
  static const Duration _lengthComesWithin = Duration(seconds: 3);

  bool get _typedLive =>
      _args.item.contentType == MultimediaContentType.livestream;

  /// What the engine said of the link at [url], where it is the last one that
  /// played.
  bool? _saidLive(String url) =>
      _liveIsKnown && url == history.lastStreamUrl ? _isLive : null;

  /// Whether the source at [url] is live, as far as anybody can tell before its
  /// first picture.
  bool _looksLive(String url) =>
      _saidLive(url) ??
      (history.isLiveLink(url) || isLiveSource(_args.item, url));

  /// Whether that is more than what an address looks like. The engine says by
  /// its first picture what plays, and until then a film behind such an address
  /// keeps its place.
  bool _liveIsSure(String url) => _typedLive || _saidLive(url) != null;

  /// Where [source] begins without a kept place, or null where its engine
  /// chooses. A film begins at its start, and the engine is told so: a list that
  /// lacks its last line looks to it like a channel's, which begins at its end.
  /// No torrent is a list, and to go to its start could ask for its last pieces
  /// first. What was live the last time is a channel, most likely.
  Duration? _ownStartOf(PlaybackSource source) =>
      switch (_args.item.contentType) {
        MultimediaContentType.movie ||
        MultimediaContentType.series ||
        MultimediaContentType.anime =>
          source is TorrentSource ||
                  history.opensLive ||
                  (_wereLiveBefore[_videoUrl] ?? false)
              ? null
              : Duration.zero,
        MultimediaContentType.livestream || MultimediaContentType.other => null,
      };

  /// What the engine is told of the source at [url]: whether it is live, or null
  /// where it has to find out. It answers with what it is told, so a guess stays
  /// with us. What it has said itself of the same link is none, and brings a
  /// channel back at its edge, also one that keeps all it has shown.
  ///
  /// Not once that has come to an end: it may be over for good, and an engine
  /// that is told doesn't say so.
  bool? _liveHintFor(String url) =>
      history.isLiveLink(url) && !_endedLive.contains(url) ? true : null;

  /// The [source] at [url] opens: whether the title was live another day.
  void _lookWhetherItWasLive(PlaybackSource source, String url) {
    _undecidedSince = null;
    // It was taken for a channel and has come to an end, which most likely was
    // the line's: it opens again. But nobody takes it for one any more until its
    // engine is sure, or a recording would begin anew at each end.
    final wasNone = _isLiveAsBefore && _endedLive.contains(url);
    if (wasNone) {
      _isLive = isLiveSource(_args.item, url);
      _liveIsKnown = false;
    }
    _isLiveAsBefore = _isLiveAsBefore && isLive;
    _wasLiveBefore =
        source is RemoteSource &&
        !_typedLive &&
        !_endedLive.contains(url) &&
        _wereLiveBefore.putIfAbsent(
          _videoUrl,
          () =>
              // Its pace may have said so before anybody knew of its entry.
              !isFilmByEntry(_args.item) &&
              _read(knownChannelsProvider).has(_args.item.url, _videoUrl),
        );
  }

  /// For the next time that somebody opens the title.
  void _keepAsLive() {
    if (_keptAsLive == _videoUrl || _typedLive || isFilmByEntry(_args.item)) {
      return;
    }
    _keptAsLive = _videoUrl;
    _read(knownChannelsProvider).keep(_args.item.url, _videoUrl);
  }

  /// What plays has a length: it is a film after all, or was an event that is
  /// over. Beside a link that was live today it is something else of the title's, a
  /// clip in place of its channel say.
  void _forgetItWasLive() {
    final wasTakenForLive = _wasLiveBefore;
    _wasLiveBefore = false;
    final isKept = _keptAsLive == _videoUrl;
    if (isKept ? !history.opensLive : !wasTakenForLive) return;
    _wereLiveBefore[_videoUrl] = false;
    _keptAsLive = null;
    _read(knownChannelsProvider).forget(_args.item.url, _videoUrl);
  }

  /// Whether what plays is taken for the channel that it was another day: its
  /// picture is up, and nobody has said a length, nor that it is live.
  bool _isAsBefore(PlaybackValue value) {
    if (!_wasLiveBefore) return false;
    final now = clock.now();
    final since = _undecidedSince ??= now;
    return _isLiveAsBefore || now.difference(since).abs() >= _lengthComesWithin;
  }

  /// Whether [value] is of something live: the engine says so, or has said it of
  /// the same link before and doesn't know again yet.
  bool _isOfLive(PlaybackValue value) => value.live || isLive;

  /// Takes the engine's word for whether what plays is live:
  /// a film by its address can be a channel, and an event can become a
  /// recording while it plays. In one step, and before anything else is made of
  /// the same report.
  void _hearLive(PlaybackValue value) {
    if (!value.pictured) return;
    if (value.live) {
      _isLiveAsBefore = false;
      history.saidLive();
      _keepAsLive();
    } else if (value.duration > Duration.zero) {
      _forgetItWasLive();
    }
    final live = value.live || _isAsBefore(value);
    if (_liveIsKnown && live == _isLive) return;
    // Opened again, a channel can take a while to show that it is one. What is
    // a film after all has a length.
    if (isLive && value.duration <= Duration.zero) return;
    _isLive = live;
    _liveIsKnown = true;
    _isLiveAsBefore = live && !value.live;
    _policy.turned(live: live);
    if (live) {
      // The viewer can have made the film faster, and a channel has no speed to
      // choose.
      if (value.rate != 1) unawaited(playback.setRate(1));
      history.turnedLive();
      _nextEpisodeOffer = null;
      _showResumeHint = false;
      _endOffer();
    } else {
      history.turnedFilm();
    }
    _changed();
  }
}

/// Seeks that take more than a place: by a step, in a live window, to its edge.
extension PlayerSessionSeeks on PlayerSession {
  /// Seeks by [delta] from wherever playback is, for the PiP buttons.
  ///
  /// Clamped at both ends: overshooting the duration would trip the
  /// end-of-media handler and advance an episode the viewer only meant to skip
  /// forward in.
  ///
  /// Counted from the published position, unlike the controls' own arrows,
  /// which chain off their last target. No chain can straddle this:
  /// the controls are built only while `!inPip`, so they are unmounted
  /// before a PiP window exists to press these buttons in.
  void seekRelative(Duration delta) {
    final value = playback.value;
    if (!value.seekable) return;
    // A live window counts from where the stream began.
    if (value.live) {
      final place = LiveWindow.of(value)?.step(delta);
      if (place != null) seekInLiveWindow(place);
      return;
    }
    var target = value.position + delta;
    if (value.stretch case (:final from, :final to)?) {
      if (target > to) target = to;
      if (target < from) target = from;
      // Behind the beginning of its last part a step on would go back.
      if (delta > Duration.zero && target <= value.position) return;
    }
    if (target < Duration.zero) target = Duration.zero;
    if (value.duration > Duration.zero && target > value.duration) {
      target = value.duration;
    }
    unawaited(jumpTo(target));
  }

  /// Seeks a live stream inside its window (spec section 8).
  void seekInLiveWindow(double fraction) {
    final window = LiveWindow.of(playback.value);
    if (window != null) unawaited(playback.seekTo(window.placeAt(fraction)));
  }

  /// Back to the live edge. Where the engine can't go there by itself, to the
  /// end of what it can play.
  void goLive() {
    if (engine.capabilities.liveEdgeSeek) {
      return unawaited(playback.seekToLiveEdge());
    }
    seekInLiveWindow(1);
  }
}
