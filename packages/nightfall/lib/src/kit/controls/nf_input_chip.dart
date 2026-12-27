import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter/painting.dart'
    show
        BorderRadius,
        BoxBorder,
        BoxDecoration,
        EdgeInsetsDirectional,
        FontWeight,
        StadiumBorder,
        TextOverflow;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        DecoratedBox,
        ExcludeSemantics,
        Flexible,
        Icon,
        MainAxisAlignment,
        MainAxisSize,
        MediaQuery,
        Padding,
        Row,
        Semantics,
        SizedBox,
        StatelessWidget,
        Text,
        ValueKey,
        Widget;

import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../interaction/nf_touch_target.dart' show NfTouchTarget;
import '../text/nf_letters_feet.dart' show NfLettersFeet;
import 'nf_art_ground.dart' show NfArtGround;

/// The key of the box that paints the chip's fill and outline: the part that
/// the kit's test probes read (`surfaceColor`, `surfaceBorder`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The input chip of Nightfall (Ruling 3C-19; SRCH-16 to SRCH-18): a filter or
/// a setting that is in force, such as Explore's "Action" or "7.0+ Stars",
/// which a press removes, or Anime's "Title Lang: Romaji", which no press
/// removes.
///
/// A pill as high as `NfSizes.chip`, 32 dp and 28 on a TV, or as its label's
/// line where large text needs more, with `NfSizes.chipPadding` at each end, 14
/// dp and 12 on a TV; filled with `surface2` (`#141414`), as the kit's other
/// pills are, so its words read where the chip lies over artwork (plan 3S,
/// decision 12); a hairline outline in `NfColors.outline` (`#3D3D3D`,
/// `NfSizes.hairline` wide); and its label, one line of the type ramp's
/// `label` at 500 in `#F5F5F5`, cut with an ellipsis when it does not fit.
///
/// ## Removable
///
/// With [onRemove], which then needs [removeLabel], an `NfIcons.close` at
/// `NfSizes.check` (18 dp, and 12.5 on a TV) follows the label, `NfSizes.chipGap`
/// after it (8 dp, and 6 on a TV), and sits at the end in right-to-left too.
/// The chip is then one control: one focus stop, [stopId], and one button to a
/// screen reader named `'<label>, <removeLabel>'`, "Action, Remove". A tap, a
/// click or OK calls [onRemove]; the × is not a control of its own.
///
/// - Off a TV [NfInteractive] paints the hover, focus and pressed layers above
///   it and rings it on keyboard focus, as it does a filter chip.
/// - On a TV it is a control: focused, it fills white with a black label and
///   ×, has no outline and grows ×1.1, with no ring; OK held settles it to
///   ×1.0 and `#DDDDDD` (IX-09). Reduce Motion makes the ×1.1 instant.
///
/// ## Text
///
/// Without [onRemove] it is text (SRCH-18: a display setting is not removed
/// here): no ×, no stop, whatever [stopId] says, and no tap. A screen reader
/// reads its label as one node. It may have an [icon] before its label, such as
/// an add-on's, in a square of `NfSpacing.s16`, `NfSizes.chipGap` from it.
///
/// ## Tap target
///
/// On a phone and a tablet the pill lies in a 48 dp box, as a filter chip's
/// does (`NfTouchTarget`; 1C Rulings 73 and 76), with the ink and the ring on
/// the pill. A chip that is text keeps the same box, so a row of chips is as
/// high whichever of them remove. A desktop and a TV have no target.
class NfInputChip extends StatelessWidget {
  /// Removable when [onRemove] is given, which then needs [removeLabel].
  const NfInputChip({
    super.key,
    required this.label,
    this.onRemove,
    this.removeLabel,
    this.icon,
    this.stopId,
    this.order,
  }) : assert(
         onRemove == null || removeLabel != null,
         "a removable chip is named '<label>, <removeLabel>': give removeLabel",
       );

  /// What is in force: "Action", "7.0+ Stars", "Title Lang: Romaji". It is a
  /// parameter because the kit holds no strings.
  final String label;

  /// Called when the chip is tapped, clicked or activated by a key: the screen
  /// removes what it says. Null makes the chip text.
  final VoidCallback? onRemove;

  /// What a press does, said after the label to a screen reader: "Remove".
  /// It is needed with [onRemove], and read only then.
  final String? removeLabel;

  /// What goes before the label, filling the square it is given, or null for
  /// nothing.
  final Widget? icon;

  /// The id of the chip's `FocusStop`, or null to register none. A chip that
  /// is text registers none either way.
  final String? stopId;

  /// The stop's place in its group, for a row that builds its chips lazily:
  /// its index, so a chip built again after the row scrolls back keeps its
  /// place among the stops (1C Ruling 152).
  final int? order;

  @override
  Widget build(BuildContext context) {
    if (onRemove == null) {
      // Text: one node, read as its label, with no stop and no tap.
      return Semantics(
        container: true,
        child: _chip(context, _look(context, null)),
      );
    }
    final tokens = context.nf;
    return NfInteractive(
      kind: NfInteractionKind.control,
      onTap: onRemove,
      stopId: stopId,
      order: order,
      semanticLabel: '$label, $removeLabel',
      // The ink and the ring follow the pill inside the tap target.
      shape: NfTouchTarget.shape(
        tokens,
        const StadiumBorder(),
        _height(context),
      ),
      builder: (context, state) => _chip(context, _look(context, state)),
    );
  }

  /// The board's height, or the label's line where large text needs more, as
  /// a filter chip's.
  double _height(BuildContext context) {
    final tokens = context.nf;
    final line = scaledLineHeight(
      MediaQuery.textScalerOf(context),
      tokens.typography.label,
    );
    return math.max(tokens.sizes.chip, line);
  }

  /// The fill, the outline and the colour of the content in [state], or at
  /// rest for a chip that is text, whose [state] is null.
  ({Color? fill, BoxBorder? border, Color content}) _look(
    BuildContext context,
    NfInteractionState? state,
  ) {
    final tokens = context.nf;
    final c = tokens.colors;
    if (state != null && state.tvFocus) {
      return (fill: state.tvFill(c), border: null, content: state.tvContent(c));
    }
    return (
      fill: NfArtGround.fillIn(context, c.surface2),
      border: NfArtGround.borderIn(context, c.outline, tokens.sizes.hairline),
      content: c.text1,
    );
  }

  Widget _chip(
    BuildContext context,
    ({Color? fill, BoxBorder? border, Color content}) look,
  ) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final height = _height(context);
    final removable = onRemove != null;
    final icon = this.icon;
    final surface = DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: look.fill,
        border: look.border,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(horizontal: sizes.chipPadding),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              SizedBox.square(dimension: tokens.spacing.s16, child: icon),
              SizedBox(width: sizes.chipGap),
            ],
            Flexible(
              // A removable chip is named '<label>, <removeLabel>', so the
              // label would say a second name.
              child: ExcludeSemantics(
                excluding: removable,
                child: NfLettersFeet(
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: tokens.typography.label.copyWith(
                      fontWeight: FontWeight.w500,
                      color: look.content,
                    ),
                    strutStyle: lineStrut(tokens.typography.label),
                  ),
                ),
              ),
            ),
            if (removable) ...[
              SizedBox(width: sizes.chipGap),
              Icon(NfIcons.close, size: sizes.check, color: look.content),
            ],
          ],
        ),
      ),
    );
    // On a phone and a tablet the pill lies in a 48 dp box.
    return NfTouchTarget.wrap(tokens, height: height, surface: surface);
  }
}
