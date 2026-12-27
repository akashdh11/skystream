import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show OsdKey, OsdKeyPhase;

import '../view_models/player_shortcuts.dart' show KeyPhase;

/// How far the press of [key] is, as the player's keys have it.
KeyPhase phaseOf(OsdKey key) => switch (key.phase) {
  OsdKeyPhase.down => KeyPhase.down,
  OsdKeyPhase.repeat => KeyPhase.repeat,
  OsdKeyPhase.up => KeyPhase.up,
};
