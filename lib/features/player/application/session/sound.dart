part of '../player_session.dart';

/// The delay that the viewer gave a title's sound: the next film from the same
/// place has it without being asked.
extension _Sound on PlayerSession {
  StreamResult? get _openLink =>
      _resolved?.streams.elementAtOrNull(_attemptIndex);

  /// The viewer moves the sound.
  void _keepAudioDelay(Duration delay) {
    final link = _openLink;
    if (link == null) return;
    (_audioDelays ??= AudioDelays(
      _read(preferencesProvider),
    )).keep(_args.item.url, link, delay);
  }

  /// Gives the sound of the link that has just opened the delay that is kept for
  /// it, else none: the one before may have come from elsewhere. Opened again it
  /// has its delay still. An engine can learn only later that it can move the
  /// sound, and is told then.
  void _delaySound() {
    final link = _openLink;
    if (link == null) return;
    if (!engine.capabilities.audioDelay) {
      _delayedLink = null;
      return;
    }
    if (link.url == _delayedLink) return;
    _delayedLink = link.url;
    final kept = (_audioDelays ??= AudioDelays(
      _read(preferencesProvider),
    )).of(_args.item.url, link);
    if (kept == playback.value.audioDelay) return;
    // An engine that refuses leaves the sound as it is.
    playback.setDelays(audio: kept).ignore();
  }
}
