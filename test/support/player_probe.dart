// The stand-in for the player in the app's tests. The real one needs an engine,
// and what the tests of the shell and the router ask of it is a page that holds
// focus and goes when Back is pressed.
import 'package:material_ui/material_ui.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:sky_core/sky_core.dart' show PlayerLaunch;
import 'package:sky_test/sky_test.dart' show TestStop;

/// What `pumpRouterApp` builds in place of the player: a page with one focus
/// stop, `player-probe`, that has focus from the start (`autofocus: true`). The
/// player takes focus when it opens, so a test of where focus goes as it opens
/// and closes sees the same hand-off as it would with the real one.
///
/// It is an ordinary route, so Back pops it as it pops any other. It handles no
/// key of its own, so a key that a test sends reaches the shell's handlers
/// unless something above the probe keeps it.
///
/// [launch] is what the route host opened it with, for a test to compare.
class PlayerProbe extends StatelessWidget {
  const PlayerProbe({super.key, required this.launch});

  /// What the player was opened with.
  final PlayerLaunch launch;

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: TestStop('player-probe', autofocus: true));
}
