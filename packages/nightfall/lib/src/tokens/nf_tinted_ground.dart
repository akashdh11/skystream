import 'dart:ui' show Color;

import 'package:flutter/widgets.dart' show BuildContext, InheritedWidget;

/// Says that what is below lies on a page whose black may have a colour in it, as a
/// title's has its picture's (`NfTitleGround`).
///
/// A grey surface there is a see-through white, as light as that grey is on black:
/// the same on a black page, and a step lighter than the page on every other. A
/// solid one would be darker than its page.
///
/// `NfSkeleton`, a picture that loads or has failed (`NfArtwork`), `NfSourceCard`,
/// `NfPickerPill`, `NfTags`, a tonal `NfButton` and `NfIconButton` and a filled
/// `NfBadge` read it. It isn't for what stands on a picture (`NfArtGround`), nor for
/// what has to cover something, as a floating disc.
class NfTintedGround extends InheritedWidget {
  const NfTintedGround({super.key, this.isOn = true, required super.child});

  /// False where a picture may lie under [child] too, in some windows: a grey there
  /// stays solid.
  final bool isOn;

  /// The grey [surface] as it is in [context]. Quiet words on it are text-2:
  /// text-3 has 4.5:1 on the page's colour, and less on a surface that lies on it.
  static Color fillIn(BuildContext context, Color surface) =>
      context.dependOnInheritedWidgetOfExactType<NfTintedGround>()?.isOn ??
          false
      ? surface.withValues(alpha: surface.r, red: 1, green: 1, blue: 1)
      : surface;

  @override
  bool updateShouldNotify(NfTintedGround oldWidget) => isOn != oldWidget.isOn;
}
