import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:skystream/common/browse/left_place.dart';
import 'package:skystream/common/browse/shared_title.dart';

part 'remote_app.g.dart';

/// What the phone remote needs of the app on the device that is steered, and a
/// feature can't reach.
abstract interface class RemoteApp {
  /// Leaves the player, as the Back of the device's own remote does. Its Esc
  /// leaves full screen first. Everywhere else Esc is Back.
  void leavePlayer();

  /// Brings a computer's window forward: keys reach the app only there. Nothing
  /// where it is in front already, and on a TV.
  Future<void> comeForward();

  /// Opens Search with the cursor in its field, also over what was searched
  /// before.
  void openSearchField();

  /// Looks for [title] in this device's own extensions and plays it. It says on
  /// the screen how that goes, which can take a while. It begins where the phone
  /// [left] it, unless it was watched here since.
  void play(SharedTitle title, {LeftPlace? left});

  /// On the phone: opens the remote over the window (`PlayOn.openRemote`).
  void openRemote();
}

/// `lib/app` supplies it (`remoteOverrides()`).
@Riverpod(keepAlive: true)
RemoteApp remoteApp(Ref ref) => throw StateError(
  'remoteAppProvider is overridden by remoteOverrides() in lib/app',
);
