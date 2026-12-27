import '../data/player_brightness.dart';

/// What the viewer has set in the controls that nobody else keeps. It lives as
/// long as the player: the controls go with the picture, at every next episode
/// and every other source.
final class PlayerKept {
  PlayerBrightness? _screen;

  /// The one screen of this player. The first who asks [make]s it.
  PlayerBrightness screen(PlayerBrightness Function() make) =>
      _screen ??= make();

  /// The last brightness swiped to, from 0 to 1. Null: none has been, and there
  /// is nothing to give back.
  double? brightness;

  /// The last level that was not silence, in percent, for the end of a mute.
  int? beforeMute;

  /// Whether the card with the torrent's figures is up.
  bool torrentCard = false;

  /// Whether the picture stands in its small window. What is round that belongs
  /// to somebody else, so the screen has the system's light meanwhile: Android
  /// would keep all of it at the level of any window it still sees.
  bool get inSmallWindow => _inSmallWindow;
  bool _inSmallWindow = false;
  set inSmallWindow(bool small) {
    if (small == _inSmallWindow) return;
    _inSmallWindow = small;
    if (brightness case final level?) {
      small ? _screen?.reset() : _screen?.set(level);
    }
  }

  /// The player closes: the screen is the system's again.
  void dispose() {
    if (brightness != null) _screen?.reset();
  }
}
