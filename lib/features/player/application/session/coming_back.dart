part of '../player_session.dart';

/// How long a film has been paused whose link may have run out meanwhile.
const Duration _kLongPause = Duration(minutes: 10);

/// When its server is asked again, at the earliest, where nobody answered: a
/// device that has slept needs a moment for its network.
const Duration _kLooksAgain = Duration(seconds: 5);

/// What a long pause leaves behind: a link that has run out, or a channel that
/// has gone on without its viewer.
extension PlayerSessionComingBack on PlayerSession {
  /// Somebody is at the player: the app is back on the screen, or they touch it,
  /// press a key or move the mouse. After a long pause the server is asked for the
  /// link once, before they press Play. Where it refuses that, a new one is got
  /// ready, and the film goes on with it where it was.
  void viewerIsThere() {
    final pausedAt = _pausedAt;
    if (pausedAt == null ||
        _disposed ||
        _handedBack ||
        !_attended ||
        !_handedToEngine ||
        !_sawFrames ||
        _ended != null ||
        _asksForLink ||
        _policy.phase != RecoveryPhase.watching) {
      return;
    }
    final looked = _lookedAt;
    final since = looked != null && looked.isAfter(pausedAt)
        ? looked
        : pausedAt;
    if (clock.now().difference(since) < _kLongPause) return;
    final playing = _resolved?.streams.elementAtOrNull(_attemptIndex);
    if (playing == null || isUncheckableSource(playing)) return;
    _lookedAt = clock.now();
    unawaited(_lookAtLink(playing));
  }

  /// Whether it has been paused for as long as that.
  bool get _longPaused => switch (_pausedAt) {
    final since? => clock.now().difference(since) >= _kLongPause,
    null => false,
  };

  Future<void> _lookAtLink(StreamResult playing) async {
    final (attempt, row) = (_generation, _attemptIndex);
    CheckResult? result;
    try {
      result = await _read(sourceCheckProvider)(playing);
    } on Object {
      // The engine finds out, if nobody else does.
    }
    if (_disposed ||
        attempt != _generation ||
        !identical(playing, _resolved?.streams.elementAtOrNull(row))) {
      return;
    }
    if (result == null || result.kind == CheckClass.network) {
      // So nobody has looked: the next touch does, or Play.
      _lookedAt = clock.now().subtract(_kLongPause - _kLooksAgain);
    }
    if (result == null) return;
    _log.check(
      sourceIndex: row,
      kind: result.kind.name,
      status: result.status,
      fault: result.fault?.name,
      ms: result.elapsed.inMilliseconds,
    );
    final isOwnPage = _isOwnPage(row);
    if (!_maybeRenewed(result, played: true, isOwnPage: isOwnPage)) return;
    _foundRefused = true;
    _mindSpareLink(somebodyCame: true);
  }

  /// [value] plays on after a pause, at a place that a channel's server has no
  /// more: it goes on live.
  void _catchUp(PlaybackValue value) {
    final start = value.windowStart;
    if (!_handedToEngine ||
        !value.live ||
        start == null ||
        value.position >= start) {
      return;
    }
    goLive();
  }
}
