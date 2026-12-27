import 'package:sky_player_mpv/src/media_keys/system_controls.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// The media controls of a desktop that is made up: they keep what the engine
/// tells them, and the test presses them.
final class MadeUpControls implements SystemControls {
  MadeUpControls({required this.onCommand, required this.onRaise});

  final void Function(RemoteCommand command) onCommand;
  final void Function() onRaise;

  /// What they were told, in order: the title of what plays, each state that is
  /// another, and that something is `opened`, `closed` or `disposed`.
  final List<String> told = [];
  PlaybackState? _state;

  @override
  set metadata(MediaMetadata? metadata) => told.add('"${metadata?.title}"');

  @override
  void opened(PlayerSnapshot snapshot) {
    _state = snapshot.state;
    told.add('opened, ${snapshot.state.name}');
  }

  @override
  void update(PlayerSnapshot snapshot) {
    if (snapshot.state != _state) told.add(snapshot.state.name);
    _state = snapshot.state;
  }

  @override
  void closed() => told.add('closed');

  @override
  void dispose() => told.add('disposed');
}
