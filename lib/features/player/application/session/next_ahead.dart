part of '../player_session.dart';

/// How long the platform has to say whether the link is metered.
const Duration _kMeteredWait = Duration(seconds: 3);

/// The next episode's links, asked for while this one still plays, so that
/// "Next" and the up-next card have something to open at once: after four fifths
/// of it, and once more shortly before the change. The engine gets the start of
/// the link that is going to open, where it can, and only of the later ones.
///
/// It is a convenience and no more: whatever it doesn't know, or what has grown
/// old, is asked for as the episode starts, as ever.
extension _NextAhead on PlayerSession {
  /// Asks, once [sample] is late enough in the episode, and once more shortly
  /// before its end. There it asks again as well when the answer has grown old:
  /// after a long pause, or a long way back.
  void _maybeAskAhead(ProgressSample sample) {
    if (_handedBack ||
        _advancing ||
        _nextEpisodeDeclined ||
        _isLive ||
        _asksForLink ||
        _isKeptWaiting) {
      return;
    }
    final outro = _skipSegments.firstWhereOrNull(
      (segment) => segment.type == SkipType.outro,
    );
    final credits = outro == null
        ? null
        : Duration(milliseconds: (outro.startTime * 1000).round());
    final length = sample.duration;
    if (sample.position < nextLinksFrom(length, outro: credits)) {
      return _endAheadAsk();
    }
    // Another one may follow since: the title's page has heard which are filler.
    final next = nextEpisode;
    if (_aheadOf != null && _aheadOf != next?.url) _dropAhead();
    final isLast =
        sample.position >= nextLinksAgainFrom(length, outro: credits);
    final sent = _aheadSent;
    final age = sent == null ? null : clock.now().difference(sent);
    if (age != null) {
      if (!isLast || _aheadIsLast && age < kNextLinksLast) return;
      // One that is still under way isn't asked beside it.
      if (_aheadScope != null && age < kNextLinksLast) return;
    }
    if (!_read(playsNextProvider)) return;
    if (next == null) return;
    if (age != null && age < kNextLinksNew) {
      // Those are new enough. With none, they are asked for a little later.
      final ahead = _ahead;
      if (ahead == null) return;
      _aheadIsLast = true;
      unawaited(_getReady(next, ahead));
      return;
    }
    unawaited(_askAhead(next, isLast: isLast));
  }

  /// Whether the film waits for its server, which refuses it, is busy or doesn't
  /// answer. That is often the next episode's as well, and one that hears from
  /// more than the engine may refuse for longer.
  bool get _isKeptWaiting {
    final waits =
        _isRefused ||
        _policy.engineHolds ||
        _policy.phase != RecoveryPhase.watching;
    return waits && !_isAllThere;
  }

  /// Asks for the links of [next]. Those that are there stay until the new ones
  /// have come and one of them was found good.
  Future<void> _askAhead(Episode next, {required bool isLast}) async {
    final before = _ahead?.videoUrl == next.url ? _ahead : null;
    _aheadScope?.cancel();
    _aheadOf = next.url;
    _aheadSent = clock.now();
    _aheadIsLast = isLast;
    final scope = _aheadScope = CallScope();
    if (await _savedCopyOf(next) != null) {
      // It needs no links, nor those that were there before it was saved.
      if (!scope.isCancelled) _ahead = null;
    } else if (!scope.isCancelled) {
      final ahead = await askAhead(
        read: _read,
        item: _args.item,
        videoUrl: next.url,
        episode: next,
        playing: _lastShown,
        playingAsked: _lastShownAsked,
        scope: scope,
        onLinks: (links) => _ahead = _isGood(before) ? before : links,
      );
      if (!scope.isCancelled) _ahead = ahead ?? before;
    }
    if (!identical(_aheadScope, scope)) return;
    _aheadScope = null;
    if (!isLast) return;
    if (_ahead case final ahead? when _isGood(ahead)) {
      await _getReady(next, ahead);
    }
  }

  /// Whether the links of [ahead] are young enough to be opened.
  bool _isGood(LinksAhead? ahead) =>
      ahead != null && clock.now().difference(ahead.askedAt) < kNextLinksLast;

  /// Has the engine get the start of [next] ready: of the link that "Next" would
  /// open of [ahead]. Nobody waits for it, and where it comes to nothing nobody is
  /// told and nothing is tried again.
  ///
  /// It is for a provider's own link that the check found good and that the
  /// engine gets as it is. Any other costs more than it saves: a proxy or an
  /// extension's interceptor would have to be kept for it, a manifest or a key
  /// asked for. Nor is it for the server that the film comes from now, where that
  /// sends a file only from its start: such a server often allows one connection,
  /// and ends the film's for a second.
  Future<void> _getReady(Episode next, LinksAhead ahead) async {
    bool isWanted() =>
        !_disposed &&
        identical(_ahead, ahead) &&
        _foreground &&
        !_isKeptWaiting &&
        !_nextEpisodeDeclined &&
        _read(playsNextProvider);
    try {
      if (!isWanted() || _goesOnWithin(next) || await _isMetered()) return;
      if (!isWanted()) return;
      final stream = await choiceAhead(
        ahead,
        read: _read,
        item: _args.item,
        playing: _lastShown,
        playingAsked: _lastShownAsked,
      );
      if (stream == null || !isWanted()) return;
      final source = _plainSourceOf(stream);
      if (source == null) return;
      if (_sendsOnlyFromStart && _isOnServerOfFilm(source.uri)) return;
      final able = await engine.capabilitiesFor(source);
      final memory = await _memory;
      if (!isWanted() ||
          !able.preload ||
          !opensAsItIs(source, able, dnsOverHttps: _dohUrl != null)) {
        return;
      }
      final budget = _budgetOf(
        _bufferPlanOf(
          stream,
          _bufferMediaFor(source, live: false),
          episode: next,
          memory: memory,
          metered: false,
        ),
        settings: _currentSettings(),
        choices: _read(engineChoicesProvider),
      );
      _ready = source;
      await engine.preload(source, budget: budget);
    } on Object catch (error) {
      _ready = null;
      // A player that was left meanwhile takes no more calls.
      if (_disposed) return;
      talker.warning(
        'Player: the next episode is not ready (${error.runtimeType})',
      );
    }
  }

  /// [stream] as the engine gets it, where that is the link as it is. Null for
  /// what needs more: a proxy, an extension's interceptor or a key.
  RemoteSource? _plainSourceOf(StreamResult stream) {
    if (isUncheckableSource(stream) ||
        _looksLive(stream.url) ||
        clearKeysFor(stream).isNotEmpty ||
        drmObstacleFor(stream) != null ||
        stream.interceptorHandle != null) {
      return null;
    }
    final source = _sourceOf(stream, playable: stream.url, live: false);
    return source is RemoteSource && _proxyReasonFor(source, stream.url) == null
        ? source
        : null;
  }

  /// Whether [link] is on the server that what plays comes from.
  bool _isOnServerOfFilm(Uri link) {
    final playing = _resolved?.streams.elementAtOrNull(_attemptIndex);
    return playing != null && Uri.tryParse(playing.url)?.host == link.host;
  }

  /// Whether [episode] goes on where the viewer left it, by what this device
  /// knows. The engine would have its start for nothing.
  bool _goesOnWithin(Episode episode) {
    final point = resumePointFor(
      read: _read,
      item: _args.item,
      episode: episode,
      videoUrl: episode.url,
    );
    return point != null && !point.isSeen;
  }

  /// Whether the link is metered, and true where nobody can say: no mobile data
  /// is spent on a guess. The platform's word alone isn't enough, for it says
  /// "no" where it could not be asked.
  Future<bool> _isMetered() async {
    try {
      if (await _metered.timeout(_kMeteredWait)) return true;
      return await _read(networkIsMeteredProvider)().timeout(_kMeteredWait);
    } on Object {
      return true;
    }
  }

  /// Whether the open of [stream] that comes now takes over what the engine was
  /// told to get ready.
  bool _isReady(StreamResult stream) {
    final ready = _ready;
    return ready != null &&
        // A stop has let go of it.
        engine.current.state != PlaybackState.idle &&
        _sourceOf(stream, playable: stream.url, live: false) == ready;
  }

  /// Whoever is still being asked can stop: the viewer went back into the
  /// episode, or what plays needs its own extension now. Links that are there
  /// stay, and a later sample asks again as if this ask had not been.
  void _endAheadAsk() {
    final scope = _aheadScope;
    if (scope == null) return;
    _aheadScope = null;
    scope.cancel();
    _aheadSent = _ahead?.askedAt;
    _aheadIsLast = false;
  }

  /// The links that were asked for ahead of [videoUrl], if they are good still.
  /// Nothing is left of them here, nor of those of another episode.
  LinksAhead? _takeAhead(String videoUrl) {
    final ahead = _ahead;
    _dropAhead();
    return ahead?.videoUrl == videoUrl && _isGood(ahead) ? ahead : null;
  }

  /// Another episode begins, or this one once more, or the viewer leaves:
  /// whoever is still being asked can stop.
  void _dropAhead() {
    _aheadScope?.cancel();
    _aheadScope = null;
    _ahead = null;
    _aheadOf = null;
    _aheadSent = null;
    _aheadIsLast = false;
  }
}
