import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// The media controls of the system, as the engine sees them: those of the
/// desktop on Linux, and mpv's own on Windows.
abstract interface class SystemControls {
  /// What they show, and whether they offer another episode.
  set metadata(MediaMetadata? metadata);

  /// A source is being opened, as [snapshot] says.
  void opened(PlayerSnapshot snapshot);

  /// Every other snapshot goes in here while something is open.
  void update(PlayerSnapshot snapshot);

  /// Nothing is open any more.
  void closed();

  void dispose();
}
