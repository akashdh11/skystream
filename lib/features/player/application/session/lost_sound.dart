part of '../player_session.dart';

/// The record's word for an open of another source because the one before has no
/// sound to give.
const String _kNoSound = 'no-sound';

/// A film whose picture plays, and whose sound can't be had: it goes on in
/// another source, as one that comes too slowly does ([_SlowSource]), and has a
/// way back. Whoever picked the source, or the sound, is told instead.
extension _LostSound on PlayerSession {
  /// How often a film changes its source by itself because of that.
  static const int _most = 2;

  /// The engine has said it of what is open.
  void _onSoundMissing() {
    if (!_handedToEngine || _ended != null) {
      return _log.lateEngine('sound missing');
    }
    if (_lacksSound) return;
    _lacksSound = true;
    _soundless.add(_attemptIndex);
    // Before its picture is up there is nothing yet to come back to. Then it is
    // looked at once more.
    _leaveSoundless();
  }

  /// The film goes on where it is heard, or the viewer hears why it isn't.
  void _leaveSoundless() {
    final streams = _resolved?.streams;
    if (_disposed || !_lacksSound || !_sawFrames || streams == null) return;
    final to = _whereItSounds(streams);
    if (to == null) return _notify(const AudioNotPlayableNotice());
    if (!_probes.containsKey(to) && !isUncheckableSource(streams[to])) {
      return unawaited(_askWhereItSounds(to, streams[to]));
    }
    _soundChanges++;
    talker.warning('Playback: the source has no sound to give, on to another');
    _log.waitEnd();
    _wentForSound = to;
    unawaited(
      _openAttempt(
        to,
        startAt: _isLive ? Duration.zero : _reopenTarget(to),
        reason: _kNoSound,
        // Did a trial lead here, the way back stays the one that it had.
        revertTo: _policy.trialOf ?? _attemptIndex,
        keepPicture: true,
        autoPlay: !playback.value.paused,
        notice: const ReconnectingNotice(),
      ),
    );
  }

  /// A server that nobody knows anything of is asked before the film goes there.
  Future<void> _askWhereItSounds(int index, StreamResult stream) async {
    final generation = _generation;
    // One is asked at a time, for whatever reason.
    if (_asksBefore) return;
    await _askBefore(index, stream);
    if (generation == _generation) _leaveSoundless();
  }

  /// The next source in the list that the film can go on in, or null where it
  /// stays: the viewer has picked this one, or its sound, or nothing is left.
  int? _whereItSounds(List<StreamResult> streams) {
    final from = _attemptIndex;
    if (_soundChanges >= _most ||
        _pickedRows.contains(from) ||
        tracks.soundIsPicked ||
        _attemptIsTorrent) {
      return null;
    }
    for (var step = 1; step < streams.length; step++) {
      final at = (from + step) % streams.length;
      final stream = streams[at];
      if (_keepsPlace(at) &&
          !_soundless.contains(at) &&
          !isTorrentSource(stream) &&
          torrent.pickedAt(stream.url) == null &&
          keepsLanguage(stream, now: streams[from])) {
        return at;
      }
    }
    return null;
  }

  /// Another film, or its links anew.
  void _forgetLostSound() {
    _lacksSound = false;
    _soundless.clear();
    _wentForSound = null;
    _soundChanges = 0;
  }
}
