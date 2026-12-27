part of '../player_session.dart';

/// The record's word for an open over several connections, of a film that has
/// played over one.
const String _kOverSeveral = 'proxy-slowHost';

/// The load of one open, looked at from its start on.
final class _Load {
  final SlowLoadWatch film = SlowLoadWatch();
  final LoadTrend trend = LoadTrend(every: _SlowHost._step);

  /// The line by the engine's own numbers, and what they said last: of a film
  /// that still opens.
  final LineTrend line = LineTrend(every: _SlowHost._step);
  bool isTooNarrow = false;
  bool isAsked = false;

  /// For how long it has waited without a break.
  Duration waits = Duration.zero;

  /// For how long the player has asked for the line.
  Duration asks = Duration.zero;

  /// For how long a download has rested because of that.
  Duration rests = Duration.zero;
}

/// What plays runs low. The player asks for the line first, for which the
/// downloads rest. A film that runs dry all the same has a server that may slow
/// each connection: the app's proxy reads it over several.
extension _SlowHost on PlayerSession {
  /// How often the engine's report is looked at.
  static const Duration _step = Duration(milliseconds: 500);

  /// A wait this long asks for the line whatever it is for: a start, a jump.
  static const Duration _longWait = Duration(seconds: 5);

  /// A film that stands before a second of it was played counts once it has
  /// stood this long: some devices start with less than that, and stand for many
  /// seconds then.
  static const Duration _stands = Duration(seconds: 1);

  /// With this much ahead the line is given back.
  static const Duration _plenty = Duration(seconds: 30);

  /// Or with no more than this missing at the end, where one track may stop
  /// before the others.
  static const Duration _tail = Duration(seconds: 10);

  /// How soon after the question the downloads have mostly said whether one
  /// rests. A later answer comes while the server is measured, and ends that
  /// ([SlowHosts.ask]).
  static const Duration _answered = Duration(seconds: 1);

  /// For how long something still comes in for a download that rests.
  static const Duration _runsOut = Duration(seconds: 5);

  /// The server is measured with no less than this ahead, or once the film
  /// stands. That takes some of the line, all but half a second of what is ahead
  /// at the most: it must not bring about the wait that it is there against.
  static const Duration _spare = Duration(seconds: 4);
  static const Duration _reserve = Duration(milliseconds: 500);

  /// Or as soon as what is ahead lasts no longer than it takes to help: a second
  /// for the downloads, some for the trial, and as many for the new open. A film
  /// that gets clearly too little stands by then in any case.
  static const Duration _helpTakes = Duration(seconds: 10);

  /// Or before its first picture, once it has waited [_longWait]. On a line that
  /// is all there is that takes from what the picture waits for: no longer than
  /// this. Many servers start each request so slowly that a heavy film's comes in
  /// its fifth second only.
  static const Duration _whileItOpens = Duration(seconds: 8);

  /// A film with this much ahead has all that a picture takes: it waits for
  /// something else, a decoder that gives nothing, and loads no further.
  static const Duration _shows = Duration(seconds: 5);

  /// From the engine's having an open until the next one.
  void _watchLoad() {
    _loadTimer?.cancel();
    _endTrial();
    // A saved film needs no line.
    if (_lastOpen?.source is LocalSource) return _line.giveBack();
    final load = _Load();
    _loadTimer = Timer.periodic(_step, (timer) => _checkLoad(load, timer));
  }

  /// Nothing plays any more, and nothing will by itself.
  void _endLoadWatch() {
    // Nothing was ever asked for then.
    if (_loadTimer == null) return;
    _loadTimer?.cancel();
    _endTrial();
    _line.giveBack();
  }

  /// What is measured was for a film that is no longer open.
  void _endTrial() {
    _leaveTrial?.call();
    _leaveTrial = null;
  }

  void _checkLoad(_Load load, Timer timer) {
    load
      ..asks = _line.needed.value ? load.asks + _step : Duration.zero
      ..rests = _line.downloadRests.value ? load.rests + _step : Duration.zero;
    if (!_handedToEngine ||
        // Nothing loads for nobody, and the downloads may use the time.
        !_attended ||
        // It may be played again from here.
        _sawEnded ||
        _linkAsk != null ||
        _policy.phase != RecoveryPhase.watching ||
        _parked ||
        // Nothing comes for another reason then.
        _policy.offline ||
        _policy.engineHolds) {
      load
        ..film.startOver()
        ..trend.startOver()
        ..waits = Duration.zero;
      return _slowWatch.interrupted();
    }
    final value = playback.value;
    final asked = (playback.seekRequests, value.activeAudioId);
    final waits =
        !value.paused &&
        (value.stalled || value.isBuffering || value.opensPlaying);
    load.waits = waits ? load.waits + _step : Duration.zero;
    // Until its first picture it may still tell of what played before.
    final runsDry =
        _sawFrames &&
        (load.film.reported(
              position: value.position,
              // A channel has little ahead at all times.
              buffered: _isLive ? null : value.buffered,
              duration: value.duration,
              asked: asked,
              paused: value.paused,
              stalled: value.stalled,
            ) ||
            value.stalled && load.film.hasBegun && load.waits >= _stands);
    final staysSo = load.trend.staysTooSlow(
      value.buffered ?? value.position,
      asked: asked,
      rate: value.rate,
    );
    // While it waits nothing is played, and after a jump it has to load first.
    final standsIn =
        staysSo &&
            load.film.hasBegun &&
            load.waits == Duration.zero &&
            !value.paused
        ? _standsIn(load, value)
        : null;
    final standsSoon = standsIn != null && standsIn <= _helpTakes;
    final tooSlow = _sawFrames
        ? standsSoon || runsDry && staysSo
        : load.waits >= _longWait && _opensTooSlowly(load, value, staysSo);
    if (runsDry || standsSoon || load.waits >= _longWait) {
      _line.ask();
    } else if (_hasPlenty(value)) {
      _line.giveBack();
    }
    if (load.rests > Duration.zero && load.rests <= _runsOut) {
      load.film.startOver();
      load.trend.startOver();
    } else if (tooSlow &&
        (load.rests > Duration.zero || load.asks >= _answered)) {
      _lookAtServer(value, timer, standsIn: standsSoon ? standsIn : null);
    }
    if (timer.isActive) _mindSlowSource(value, runsDry: runsDry);
  }

  /// When a film stands that gets clearly too little; null for any other.
  Duration? _standsIn(_Load load, PlaybackValue value) {
    final buffered = value.buffered;
    // A channel has little ahead at all times.
    if (!_sawFrames || buffered == null || _isLive || _isLoadedToEnd(value)) {
      return null;
    }
    return load.trend.lasts(buffered - value.position, rate: value.rate);
  }

  /// Whether too little comes for a film that has shown nothing yet, by how far
  /// it is loaded ([staysSo]). Where the engine can't tell that before its first
  /// picture it goes by what it says of the line and of the film.
  bool _opensTooSlowly(_Load load, PlaybackValue value, bool staysSo) {
    final ahead = (value.buffered ?? Duration.zero) - value.position;
    if (ahead >= _shows || _isLoadedToEnd(value)) return false;
    if (ahead > Duration.zero) return staysSo;
    if (engine.capabilities.stats && !load.isAsked) {
      load.isAsked = true;
      unawaited(_askOfLine(load, value.rate));
    }
    return load.isTooNarrow;
  }

  Future<void> _askOfLine(_Load load, double rate) async {
    try {
      final PlaybackStats(:extra, :bufferedBytes) = await engine.stats();
      load.isTooNarrow = load.line.staysTooLittle(
        bytes: int.tryParse(extra['networkBytesPerSecond'] ?? ''),
        bits: int.tryParse(extra['filmBitsPerSecond'] ?? ''),
        held: bufferedBytes,
        rate: rate,
      );
    } on Object {
      load.isTooNarrow = false;
    } finally {
      load.isAsked = false;
    }
  }

  bool _hasPlenty(PlaybackValue value) {
    final buffered = value.buffered;
    return buffered != null &&
        (buffered - value.position >= _plenty || _isLoadedToEnd(value));
  }

  bool _isLoadedToEnd(PlaybackValue value) =>
      !_isLive &&
      value.duration > Duration.zero &&
      (value.buffered ?? Duration.zero) >= value.duration - _tail;

  /// The film runs dry with the line for itself, and will go on so, or gets too
  /// little to show its first picture soon: whether its server is why. It
  /// [standsIn] so long, if that is known.
  void _lookAtServer(
    PlaybackValue value,
    Timer timer, {
    required Duration? standsIn,
  }) {
    final source = _lastOpen?.source;
    final hosts = _read(slowHostsProvider);
    if (source is! RemoteSource ||
        _isLive ||
        _stopEndsMore ||
        _inPip ||
        value.duration == Duration.zero ||
        _sawFrames && (value.buffered ?? Duration.zero) == Duration.zero ||
        !hosts.canHelp(source)) {
      return;
    }
    // Twice as fast it needs twice as much.
    final lasts = value.duration * (1 / math.max(1, value.rate));
    if (_overSeveral && hosts.knows(source)) {
      return unawaited(hosts.check(source, lasts: lasts));
    }
    if (hosts.knows(source) || hosts.takes(source)) {
      timer.cancel();
      return _opensOverSeveral();
    }
    final Duration? within;
    if (!_sawFrames) {
      within = _whileItOpens;
    } else if (value.stalled) {
      within = null;
    } else {
      final left = standsIn ?? value.buffered! - value.position;
      if (left < _spare) return;
      within = left - _reserve;
    }
    _leaveTrial = () => hosts.leave(source);
    // It does nothing while it runs, and for a while after a no.
    unawaited(
      hosts.ask(
        source,
        at: value.position.inMilliseconds / value.duration.inMilliseconds,
        lasts: lasts,
        within: within,
        opens: !_sawFrames,
        downloadRests: _line.downloadRests,
        comesWith: _comesWith,
      ),
    );
  }

  /// How many bytes a second the film has come with over the last seconds. Null
  /// where the engine can't tell.
  Future<int?> _comesWith() async {
    if (!engine.capabilities.stats) return null;
    try {
      final PlaybackStats(:extra) = await engine.stats();
      return int.tryParse(extra['networkBytesPerSecond'] ?? '');
    } on Object {
      return null;
    }
  }

  /// Why a source opens once more that was refused with [status] before its first
  /// picture: its server was measured meanwhile, and may only have meant that
  /// this was a request too many. Null where that can't be.
  ProxyReason? _refusedWhileMeasured(int? status) =>
      _leaveTrial != null &&
          !_sawFrames &&
          const {403, 429, 503, 509}.contains(status)
      ? ProxyReason.slowHost
      : null;

  /// Opens the film that plays, or was about to, once more. Its server is known
  /// now, so it goes through the proxy ([_proxyReasonFor]), or is read otherwise
  /// there. What plays goes on until that is ready.
  void _opensOverSeveral() {
    _wasUnseen = !pictureUp;
    _log.waitEnd();
    unawaited(
      _openAttempt(
        _attemptIndex,
        startAt: _reopenTarget(),
        reason: _kOverSeveral,
        keepPicture: true,
        notice: const ReconnectingNotice(),
      ),
    );
  }

  /// The film has played on until its new open was ready, and the viewer has
  /// paused it by then, or [sought]. That holds in the new open. Gives the place
  /// where the film is: one that has shown nothing yet is where it was to begin,
  /// whatever the engine says, or where the viewer wants it.
  Duration _playedOnTo({required bool sought}) {
    final value = playback.value;
    final place = _wasUnseen && !sought ? _reopenTarget() : value.position;
    history.lastSeenPosition = place;
    qoe.startsAt(place);
    _opensPlaying = !value.paused;
    unawaited(system.keepScreenOn(_opensPlaying));
    if (sought) {
      // Nobody has heard of it: what the engine said was about a film on its way
      // out.
      history
        ..sought()
        ..goOnFrom(place, length: value.duration);
    }
    return place;
  }

  /// Whether [source], which plays [url], is a film whose server is known to
  /// slow each connection.
  bool _isSlowFilm(RemoteSource source, String url) =>
      !_looksLive(url) && _read(slowHostsProvider).knows(source);

  /// Why [source], which plays [url], goes through the app's proxy although the
  /// engine could open it by itself, by what is known of its server. Null where
  /// nothing is.
  ProxyReason? _proxyReasonFor(RemoteSource source, String url) =>
      _read(proxiedServersProvider).reasonFor(source) ??
      (_isSlowFilm(source, url) ? ProxyReason.slowHost : null);
}
