/// What mpv is to do with a server it waits for: the word behind its command
/// `curl-ask`.
enum AskOrder {
  /// Ask it now.
  now,

  /// The same, and what is on its way from any server is asked for on a new
  /// connection.
  anew,

  /// Ask it no more, until the next order.
  hold,
}

/// Why mpv waits for a server.
enum WaitCause {
  /// The connection is gone, or there is none.
  lost,

  /// It refuses a film which has played. Some servers count what is asked of
  /// them, as each jump does, and refuse everything for up to a minute once it
  /// was too much.
  refused,
}

/// When a server that mpv waits for is asked again.
///
/// By itself our mpv asks one that is lost at once and after 1, 2, 4 and 5
/// seconds, and one that refuses after 0.5, 1, 5, 10, 15 and 20 seconds, with
/// the last pause from then on. That is enough while much of the film is there.
/// With little of it left each second counts, and that is what mpv can't know.
/// The first two times it knows better: a server that takes one connection counts
/// the old one for a second after its end, and an order would take the place of
/// mpv's short pauses. The first order comes just before mpv asks for the third
/// time, and in its place.
///
/// One that refuses isn't asked at all for a film that is paused, and any other
/// for some minutes: nobody may come back to it before the morning.
final class AskPace {
  bool _isHeld = false;
  int? _askedAt;
  int? _refusedSince;
  int? _standsSince;
  int? _pausedSince;

  /// What mpv has to do at [now], a moment in microseconds, or null. [left] is
  /// how much of the film is there from where it is, in seconds.
  AskOrder? look({
    required WaitCause? cause,
    required bool isPaused,
    required bool stands,
    required double? left,
    required int now,
  }) {
    final isRefused = cause == WaitCause.refused;
    final paused = isPaused ? now - (_pausedSince ??= now) : null;
    if (paused == null) _pausedSince = null;
    _refusedSince = isRefused ? _refusedSince ?? now : null;
    if (paused != null &&
        cause != null &&
        (isRefused || paused >= _longBreak)) {
      _askedAt = _standsSince = null;
      if (_isHeld) return null;
      _isHeld = true;
      return AskOrder.hold;
    }
    final goesOn = _isHeld;
    _isHeld = false;
    if (goesOn) return _ask(now);
    _standsSince = cause != null && stands ? _standsSince ?? now : null;
    final isNear = stands || isRefused && left != null && left <= _little;
    if (cause == null || !isNear) {
      _askedAt = null;
      return null;
    }
    final pause = switch (cause) {
      WaitCause.lost => _shortPause,
      WaitCause.refused when now - (_standsSince ?? now) >= _long => _longPause,
      WaitCause.refused => _pause,
    };
    final byItself = switch (_refusedSince) {
      final since? when now - since < _firstTwo => since - _justBefore,
      _ => null,
    };
    final last = _askedAt ??= byItself;
    return last == null || now - last >= pause ? _ask(now) : null;
  }

  AskOrder _ask(int now) {
    _askedAt = now;
    return AskOrder.now;
  }

  /// In seconds of the film: a new connection takes two to four until it brings
  /// something.
  static const _little = 10;

  static const _second = Duration.microsecondsPerSecond;

  /// By then mpv has asked twice, and asks again after five seconds. Of a film in
  /// parts it has done so when it says that all of them are refused.
  static const _firstTwo = _second * 3 ~/ 2;
  static const _justBefore = _second ~/ 2;
  static const _longBreak = 5 * 60 * _second;
  static const _shortPause = 2 * _second;
  static const _pause = 5 * _second;

  /// Once the picture has stood for so long the pauses are longer: the server may
  /// count these requests, too.
  static const _long = 20 * _second;
  static const _longPause = 10 * _second;
}
