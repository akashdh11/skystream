import 'package:flutter/widgets.dart'
    show
        Border,
        BoxDecoration,
        BoxShape,
        BuildContext,
        Color,
        DecoratedBox,
        SizedBox,
        StatelessWidget,
        Widget;

import '../../tokens/nf_tokens.dart' show NfContext;

/// The colour that a setting has, as a disc: in a settings row (`NfRow`), in a
/// stepper (`NfStepperRow`) and in a picker's option (`NfMenuRow`), 22 across,
/// and 12 dp on a TV (plan 6B §5).
///
/// It is a drawing. A screen reader hears nothing of it: the name of the colour
/// stands beside it.
///
/// Its rim keeps it in sight on any ground, black on a dark card and white on
/// the white of a focused TV row ([onWhite]): it is laid over the colour, light
/// on what is dark and dark on that white.
///
/// Internal to the kit: the barrel does not export it.
class NfSwatch extends StatelessWidget {
  /// A disc of [color], which is opaque.
  const NfSwatch(
    this.color, {
    super.key,
    this.onWhite = false,
    this.enabled = true,
  });

  /// The colour it shows.
  final Color color;

  /// Whether it lies on the white fill of a focused TV row.
  final bool onWhite;

  /// Whether the row it stands in can be used. One that can't is at 38 %.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final rim = onWhite ? colors.badgeOutlineOnWhite : colors.badgeOutline;
    final strength = enabled ? 1.0 : tokens.states.disabledContent;
    return SizedBox.square(
      dimension: tokens.sizes.swatch,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: strength),
          border: Border.all(
            color: rim.withValues(alpha: rim.a * strength),
            width: tokens.sizes.hairline,
          ),
        ),
      ),
    );
  }
}
