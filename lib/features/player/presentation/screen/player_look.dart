import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show Theme, TooltipTheme, TooltipTriggerMode;
import 'package:nightfall/nightfall.dart'
    show NfContext, NfFlatOverlays, NfTheme;

import '../view_models/player_metrics.dart';

/// Nightfall over the picture: its theme for the layout the player has, and no
/// blurred shadow under anything that is opened from here.
class PlayerLook extends StatelessWidget {
  const PlayerLook({super.key, required this.device, required this.child});

  /// The player's layout, which in "Full screen mode" isn't the app's.
  final DeviceClass device;
  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: NfTheme.build(device: device),
    child: NfFlatOverlays(
      child: Builder(
        // Without this, text that no Material holds is Flutter's red one.
        builder: (context) => DefaultTextStyle(
          style: context.nf.typography.body.copyWith(
            color: context.nf.colors.text1,
          ),
          child: child,
        ),
      ),
    ),
  );
}

/// A button that goes on for as long as it is held: a long press on it doesn't
/// bring its name up over the value it changes. A pointer that rests on it still
/// does, and so does the focus of a keyboard.
class HeldButtonName extends StatelessWidget {
  const HeldButtonName({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TooltipTheme(
    data: TooltipTheme.of(context)
        .copyWith(triggerMode: TooltipTriggerMode.manual),
    child: child,
  );
}
