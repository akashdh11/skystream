import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, FormFactor;

import '../data/player_platform_service.dart' show PlayerFormFactor;

/// The player's form factor over the kit's: [formFactor]'s device, with the two
/// answers only the player has.
///
/// A device profile that has not resolved yet (not [profileKnown]) is
/// [PlayerFormFactor.unknown], never a guess: the player would pin a television
/// it took for a phone to portrait. And [fullScreenMode], a desktop plugged
/// into a television, is [PlayerFormFactor.tv] to the player and to nothing
/// else.
PlayerFormFactor playerFormFactorFrom(
  FormFactor formFactor, {
  required bool profileKnown,
  required bool fullScreenMode,
}) {
  if (kIsWeb || !profileKnown) return PlayerFormFactor.unknown;
  if (fullScreenMode) return PlayerFormFactor.tv;
  return switch (formFactor.device) {
    DeviceClass.tv => PlayerFormFactor.tv,
    DeviceClass.desktop => PlayerFormFactor.desktop,
    DeviceClass.tablet => PlayerFormFactor.tablet,
    DeviceClass.phone => PlayerFormFactor.phone,
  };
}

extension PlayerFormDevice on PlayerFormFactor {
  /// The device the player is laid out for. One that isn't known yet is a phone:
  /// that layout has every control, and it is only there for a frame or two.
  DeviceClass get device => switch (this) {
    PlayerFormFactor.tv => DeviceClass.tv,
    PlayerFormFactor.desktop => DeviceClass.desktop,
    PlayerFormFactor.tablet => DeviceClass.tablet,
    PlayerFormFactor.phone || PlayerFormFactor.unknown => DeviceClass.phone,
  };
}

/// Hands the form factor the player's screen resolved to everything under it,
/// so no two parts of one player can disagree about the device.
///
/// What the player opens as a route of its own - the panel, a dialog - is not
/// under it, and is told by whoever opens it.
class PlayerFormFactorScope extends InheritedWidget {
  const PlayerFormFactorScope({
    super.key,
    required this.form,
    required super.child,
  });

  final PlayerFormFactor form;

  /// Null where no player's screen is above [context].
  static PlayerFormFactor? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PlayerFormFactorScope>()?.form;

  static PlayerFormFactor of(BuildContext context) {
    final form = maybeOf(context);
    assert(form != null, 'No PlayerFormFactorScope above $context');
    return form!;
  }

  @override
  bool updateShouldNotify(PlayerFormFactorScope oldWidget) =>
      form != oldWidget.form;
}
