import 'package:flutter/widgets.dart' show IconData;
import 'package:material_ui/material_ui.dart' show Icons;

/// The signs of the phone remote that the kit doesn't have.
abstract final class RemoteIcons {
  /// A phone, upright.
  static const IconData phone = Icons.smartphone_outlined;

  /// Ten seconds back, as the player's own bar shows it.
  static const IconData back10 = Icons.replay_10_outlined;
  static const IconData forward10 = Icons.forward_10_outlined;
}
