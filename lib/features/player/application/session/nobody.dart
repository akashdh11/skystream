part of '../player_session.dart';

/// How long after the first silence of a server it is asked for a connection.
const Duration _kNobodyAfter = Duration(seconds: 2);

/// How long after that it is asked once more, before anything is made of it. A
/// server may only start late, and a device that has just woken has no line yet.
const Duration _kNobodySure = Duration(seconds: 5);

/// How long until it all begins anew where nothing shows that the line works.
const Duration _kNobodyAgain = Duration(seconds: 10);

/// How long another server has to show that.
const Duration _kLineLook = Duration(seconds: 3);

/// A source that nobody is at: its name doesn't exist, or no connection is taken
/// there. An engine asks such a server for half a minute, and recovery takes the
/// silence for the device's own network and waits as long again. So another
/// server is asked, which tells the two apart.
extension _Nobody on PlayerSession {
  /// A check of the source that opens has got no answer, for [fault].
  void _heardNobody(NetworkFault? fault) {
    if (_hasShown) return;
    switch (fault) {
      case NetworkFault.dns ||
          NetworkFault.refused ||
          NetworkFault.unreachable ||
          // It can also be that somebody is there, and slow. A connection tells.
          NetworkFault.timeout:
        if (_nobodySince?.attempt != _generation) {
          _lookForNobodyIn(_kNobodyAfter);
        }
      default:
        break;
    }
  }

  /// Whether there was a picture of what plays, now or before it broke.
  bool get _hasShown => _sawFrames || _playedRows.contains(_attemptIndex);

  /// [again] is for the second look, after one that has found nobody.
  void _lookForNobodyIn(Duration wait, {bool again = false}) => _nobodySince = (
    attempt: _generation,
    at: clock.now().add(wait),
    again: again,
  );

  /// The second-by-second look at that.
  void _mindNobody() {
    final heard = _nobodySince;
    if (heard == null || _asksNobody) return;
    if (heard.attempt != _generation || _hasShown) {
      _nobodySince = null;
    } else if (!_attended) {
      // The line may take a moment once the viewer is back.
      _lookForNobodyIn(_kNobodyAfter);
    } else if (!clock.now().isBefore(heard.at)) {
      unawaited(_lookForNobody(isSecond: heard.again));
    }
  }

  /// Gives the source up if nobody is there, twice, and the device's line works.
  /// What has come of it by then is left alone, and so is one whose names another
  /// service finds, or whose requests an extension may send elsewhere.
  Future<void> _lookForNobody({required bool isSecond}) async {
    final attempt = _generation;
    final stream = _resolved?.streams.elementAtOrNull(_attemptIndex);
    final server = stream == null ? null : parseAsWritten(stream.url);
    if (stream == null ||
        server == null ||
        stream.interceptorHandle != null ||
        isUncheckableSource(stream) ||
        _dohUrl != null) {
      _nobodySince = null;
      return;
    }
    bool isOver() =>
        _disposed || attempt != _generation || _hasShown || _linkAsk != null;
    _asksNobody = true;
    try {
      // Behind a Wi-Fi that wants a sign-in there is nobody anywhere.
      if (isSecond && (_isWithoutLine || !await _lineWorks(server))) {
        if (!isOver()) _lookForNobodyIn(_kNobodyAgain);
        return;
      }
      if (isOver()) return;
      final isNobody = await _read(nobodyThereProvider)(server);
      if (isOver()) return;
      if (!isNobody || await _hasBegunToCome()) {
        if (!isOver()) _nobodySince = null;
        return;
      }
      if (isOver()) return;
      if (!isSecond) return _lookForNobodyIn(_kNobodySure, again: true);
      if (_isWithoutLine) return _lookForNobodyIn(_kNobodyAgain);
    } finally {
      _asksNobody = false;
    }
    _nobodySince = null;
    _foundNobody = true;
    _onFailure(
      FailureSign.nobodyThere,
      const NoAnswerFailure(),
      pauseNoted: _policy.phase != RecoveryPhase.watching,
    );
  }

  bool get _isWithoutLine => _signInWanted || _policy.offline;

  /// Whether another server than [server] answers now: the title's picture's,
  /// which the app asks anyway, or another source's.
  Future<bool> _lineWorks(Uri server) async {
    final links = _resolved?.streams ?? const <StreamResult>[];
    final title = _args.item;
    final hosts = {server.authority};
    final others =
        [
          for (final picture in [
            _episode?.posterUrl,
            title.posterUrl,
            title.bannerUrl,
          ])
            if (picture != null) StreamResult(url: picture, source: ''),
        ].where(PlayerSessionSignIn._isSealed).followedBy([
          for (final (row, link) in links.indexed)
            if (!_policy.isFailed(row)) link,
        ]);
    final asked = others.where((link) {
      final at = Uri.tryParse(link.url);
      return at != null &&
          (at.isScheme('https') || at.isScheme('http')) &&
          !isLoopback(at) &&
          hosts.add(at.authority);
    });
    final works =
        await Stream.fromFutures([
              for (final link in asked.take(2))
                _read(sourceCheckProvider)(link)
                    .then(
                      (said) => PlayerSessionSignIn._isFromOutside(link, said),
                    )
                    .onError((_, _) => false),
            ])
            .any((isFromOutside) => isFromOutside)
            .timeout(_kLineLook, onTimeout: () => false);
    if (works && !_disposed) _isReached();
    return works;
  }

  /// Whether the engine has got anything of the source that opens.
  Future<bool> _hasBegunToCome() async {
    if (!_handedToEngine) return false;
    final loaded = playback.value.buffered ?? Duration.zero;
    if (loaded > (_givenStart ?? Duration.zero)) return true;
    if (!engine.capabilities.stats) return false;
    try {
      final rate = (await engine.stats()).extra['networkBytesPerSecond'];
      return rate != null && rate != '0';
    } on Object {
      return false;
    }
  }
}
