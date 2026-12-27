import 'package:flutter/foundation.dart' show ValueListenable;

import 'player_stops.dart' show PlayerStop;
import 'value_dial.dart';

/// The dial for the speed or the volume, as the controls hand it to the window
/// that draws it.
final class PlayerDial {
  const PlayerDial({
    required this.from,
    required this.shown,
    required this.set,
  });

  /// The button that opens it, which it stands over where there is room.
  final PlayerStop from;

  /// The value in force and what can be chosen, whoever changes it. Null when
  /// there is nothing left to choose, and then the dial closes.
  final ValueListenable<ValueDial?> shown;

  /// Sets it, in the numbers of a [ValueDial].
  final Future<void> Function(int value) set;
}
