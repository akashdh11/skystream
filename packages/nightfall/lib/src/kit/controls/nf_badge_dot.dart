import 'dart:ui' show Color;

import 'package:flutter/painting.dart' show BoxDecoration, BoxShadow, BoxShape;
import 'package:flutter/widgets.dart'
    show BuildContext, DecoratedBox, SizedBox, StatelessWidget, Widget;

import '../../tokens/nf_tokens.dart' show NfContext;

/// The accent dot of a badge (KC-ICONBUTTONS, Badge; KC-NAV): a disc in the
/// person's accent, with a ring in the colour of what it sits on cut out round
/// it, which separates it from the glyph beside it. It says that something is
/// there and never how many (routine updates are never counted).
///
/// The dot is `NfSizes.badgeDot` across, 8 dp and 6 on a TV, and the ring
/// `NfSizes.badgeDotCutOut` wide, 2 dp on every device. The ring takes no room:
/// the widget is only the dot across. Where the dot sits is for its host to
/// say: an icon button sets it in from the corner of its disc, a navigation
/// item hangs it off the corner of its glyph.
///
/// On a white TV face the accent, `#E6E6E6`, is about 1.1 to 1 against the
/// `#F5F5F5` fill and the dot would vanish, so the host passes [color]: the
/// face's content colour, black, as the accent check of a selected chip turns
/// black when it takes the TV focus (1C Ruling 100).
///
/// The dot is for the eye. It draws nothing a screen reader reads: the host
/// names itself, as `NfIconButton`'s tooltip and `NfNavBadge.semanticLabel` do.
///
/// `NfIconButton` and `NfNavItem` draw this one widget, so a badge looks the
/// same wherever it is. Internal to the kit: the barrel does not export it.
class NfBadgeDot extends StatelessWidget {
  /// A dot cut out of a surface of colour [cutOut], in [color] or the accent.
  const NfBadgeDot({super.key, required this.cutOut, this.color});

  /// The colour of the surface the dot sits on, or null for a surface with no
  /// colour, which has nothing to cut the dot out of.
  final Color? cutOut;

  /// The colour of the dot, or null for the accent: black on a white TV face.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final cutOut = this.cutOut;
    return SizedBox.square(
      dimension: sizes.badgeDot,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color ?? tokens.colors.accent,
          shape: BoxShape.circle,
          boxShadow: cutOut == null
              ? null
              : [BoxShadow(color: cutOut, spreadRadius: sizes.badgeDotCutOut)],
        ),
      ),
    );
  }
}
