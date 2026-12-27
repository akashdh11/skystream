import 'dart:ui' show Color;

import 'package:flutter/painting.dart' show Border, BoxBorder;
import 'package:flutter/widgets.dart' show BuildContext, InheritedWidget;

import '../../input/input_modality.dart' show InputModality;
import '../../tokens/nf_over_art.dart' show NfOverArt;
import '../../tokens/nf_tinted_ground.dart' show NfTintedGround;

/// Says that the controls below stand on a picture: at rest each of them lies on
/// [color], a see-through black, in place of its own solid ground, and has no line
/// round it (the owner, 26 December 2026).
///
/// `NfButton` and `NfIconButton` (tonal, and a floating disc), `NfPickerPill`,
/// `NfChip`, `NfInputChip`, `NfFieldButton`, a filled `NfBadge` and a neutral
/// `NfCardBadge` read it.
/// What has a look that says something keeps it: a filled button, a chosen chip,
/// what is dangerous, disabled or live. On a TV nothing changes.
class NfArtGround extends InheritedWidget {
  /// Lays the controls of [child] on [color].
  const NfArtGround({
    super.key,
    required this.color,
    this.own = 0,
    required super.child,
  }) : assert(own >= 0 && own <= 1);

  /// `NfOverArt.control` over a shade or on a hero, `NfOverArt.ground` where
  /// nothing dark lies under them, or null where no picture does: then each
  /// control has its own look.
  final Color? color;

  /// How far the controls have gone over to their own look, from 0 to 1, as the
  /// page comes up behind a header that stays.
  final double own;

  /// A control's [fill] at rest, as it is in [context].
  static Color? fillIn(BuildContext context, Color? fill) =>
      _of(context)?._over(fill) ?? fill;

  /// The solid [grey] of a control or a badge at rest, as it is in [context]: on a
  /// picture as [fillIn] has it, and else a step lighter than the page, whatever
  /// colour that has (`NfTintedGround`).
  static Color greyIn(BuildContext context, Color grey) {
    final isOnArt =
        context.dependOnInheritedWidgetOfExactType<NfArtGround>()?.color !=
        null;
    // On a TV too: a see-through white is no ground for words on a picture.
    return isOnArt
        ? fillIn(context, grey)!
        : NfTintedGround.fillIn(context, grey);
  }

  /// The line round a control at rest, [line] and [width] wide of its own, or null
  /// where it has none.
  static BoxBorder? borderIn(BuildContext context, Color line, double width) {
    final own = ownIn(context);
    return own == 0
        ? null
        : Border.all(
            color: line.withValues(alpha: line.a * own),
            width: width,
          );
  }

  /// The ink of a control's quiet words, [ink] of its own.
  static Color quietInkIn(BuildContext context, Color ink) =>
      Color.lerp(NfOverArt.quiet, ink, ownIn(context))!;

  /// How far the controls in [context] have gone over to their own look: for a part
  /// of them on a darker ground than the rest.
  static double ownIn(BuildContext context) => _of(context)?.own ?? 1;

  static NfArtGround? _of(BuildContext context) {
    final it = context.dependOnInheritedWidgetOfExactType<NfArtGround>();
    return it == null ||
            it.color == null ||
            it.own == 1 ||
            InputModality.televisionOf(context)
        ? null
        : it;
  }

  Color _over(Color? fill) => Color.lerp(color, fill, own)!;

  @override
  bool updateShouldNotify(NfArtGround oldWidget) =>
      color != oldWidget.color || own != oldWidget.own;
}
