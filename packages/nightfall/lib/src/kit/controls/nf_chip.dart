import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show ValueChanged;
import 'package:flutter/painting.dart'
    show
        Border,
        BorderRadius,
        BoxBorder,
        BoxDecoration,
        BoxFit,
        EdgeInsetsDirectional,
        FontWeight,
        StadiumBorder,
        TextOverflow;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Center,
        DecoratedBox,
        FittedBox,
        Flexible,
        Icon,
        IconData,
        MainAxisAlignment,
        MainAxisSize,
        MediaQuery,
        Padding,
        Row,
        SizedBox,
        StatelessWidget,
        Text,
        ValueKey,
        Widget;

import '../../tokens/nf_colors.dart' show NfColors;
import '../../tokens/nf_sizes.dart' show NfSizes;
import '../../tokens/nf_states.dart' show NfStates;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../interaction/nf_touch_target.dart' show NfTouchTarget;
import '../text/nf_fit_line.dart' show NfFitLine;
import '../text/nf_letters_feet.dart' show NfLettersFeet;
import 'nf_art_ground.dart' show NfArtGround;

/// The key of the box that paints a chip's fill and outline: the part that the
/// kit's test probes read (`surfaceColor`, `surfaceBorder`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// How strong the outline of a TV's selected chip is: 32 % of `#F5F5F5`
/// (Kit-Focus, Chip: "selected, unfocused: #232323 + 32% outline + accent
/// check"). `NfColors` has no token for it.
const double _tvSelectedOutline = 0.32;

/// The filter chip of Nightfall (KC-CHIPS; IX-09, IX-24): one choice of a row
/// that filters a list, such as Home's types, an add-on's genres or Explore's
/// filters. Several may be selected at once, or one; the row decides.
///
/// Search's chips came in Phase 3 as components of their own (plan 3C, Ruling
/// 3C-19), with this chip's look: `NfInputChip`, a filter or a setting in
/// force, which a press may remove, and `NfStatusChip`, a source of a search
/// and where it stands, which retries when it failed.
///
/// A pill as high as `NfSizes.chip`, 32 dp and 28 on a TV, with
/// `NfSizes.chipPadding` at each end, 14 dp and 12 on a TV. Its label is one
/// line of the type ramp's `label`, 500 at rest and 600 selected, cut with an
/// ellipsis when it does not fit. In large text it is drawn smaller first, down to
/// its size at 100 % ([NfFitLine.label]). A selected chip leads with an 18 dp check
/// (12.5 dp on a TV), which takes the place of [icon]; the gap after it is
/// `NfSizes.chipGap`. Large text makes the chip taller, never clipped: it is as
/// high as its label's line once that is more than the board's height.
///
/// On a phone and a tablet the pill lies in a 48 dp tap target, as a button of
/// S or M does (1C Rulings 73 and 76): `NfTouchTarget` gives the chip a layout
/// height of 48, with the pill in the middle of it, and the ink and the ring
/// follow the pill. A pill under 48 dp wide, a chip of two letters, is widened to
/// 48. A row of chips that wants the target gives its chips 48 dp of height. A
/// desktop and a TV have no target.
///
/// ## Look
///
/// - At rest: no fill, a 1 dp `#3D3D3D` outline (0.75 dp on a TV), and a
///   `#F5F5F5` label.
/// - Selected: a `#F5F5F5` fill with a black label and check, and no outline.
///   The state layer that [NfInteractive] paints above it is black, so a hover
///   or a press shows on the white (1C Ruling 58).
/// - On a TV, white means focus, so a selected chip rests `#232323` with a 32 %
///   outline, a `#F5F5F5` label and a check in the person's accent. A focused
///   chip, selected or not, is white with black content and grows ×1.1, with
///   no ring (IX-09).
/// - [filled], in a panel over a film: no outline anywhere. At rest it lies on
///   grey, `surface4`; a TV's on `surface3`, and its selected one on `surface4`,
///   where the check says it.
/// - Disabled ([enabled] false, or no [onSelected]): the outline, or the fill
///   of a selected chip, is white at 12 % and the content white at 38 %. The
///   D-pad and Tab skip it.
///
/// ## In columns
///
/// Chips that stand in columns of one width, as the presets of a dial do, are
/// [stretched]: as wide as their column, the label in its middle. A label that
/// is too wide for that is drawn smaller there, never cut. Off a TV the selected
/// one has no check, for which there is no room: its white fill says it. On a TV
/// white is the focus's, so the check stays.
///
/// A screen reader hears a button named by [label] that says whether it is
/// selected.
class NfChip extends StatelessWidget {
  /// A chip that says [label] and is [selected] or not.
  const NfChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onSelected,
    this.icon,
    this.enabled = true,
    this.stretched = false,
    this.filled = false,
    this.autofocus = false,
    this.stopId,
    this.order,
  });

  /// The least room between a [stretched] chip's edge and its content.
  static const double stretchedPadding = 4;

  /// What the chip says. It is a parameter because the kit holds no strings.
  final String label;

  /// Whether the chip is selected.
  final bool selected;

  /// Called with the selection a tap asks for, the opposite of [selected]. The
  /// caller keeps the selection and builds the chip again with it. Null
  /// disables the chip.
  final ValueChanged<bool>? onSelected;

  /// A line icon ahead of the label while the chip is not selected, or null
  /// for none. A selected chip shows its check there instead.
  final IconData? icon;

  /// Whether the chip can be used.
  final bool enabled;

  /// Whether the chip is as wide as its place, which has an end. See "In
  /// columns" above.
  final bool stretched;

  /// Whether the chip lies on grey at rest and has no outline. See "Look" above.
  final bool filled;

  /// Whether the chip takes focus when it first builds.
  final bool autofocus;

  /// The id of the chip's `FocusStop`, or null to register none.
  final String? stopId;

  /// The stop's place in its group, for a row that builds its chips lazily:
  /// its index, so a chip built again after the row scrolls back keeps its
  /// place among the stops (1C Ruling 152).
  final int? order;

  /// How high a chip is laid out in [context]: its pill at the text scale
  /// there, or the 48 dp tap target round it on a phone and a tablet. A row
  /// that builds its chips as they come into view takes it for its own height,
  /// which it needs before it has built one (plan 3S, Task 3S-9).
  static double heightOf(BuildContext context) {
    final tokens = context.nf;
    final pill = _heightOf(context);
    return NfTouchTarget.applies(tokens, pill)
        ? tokens.sizes.touchTarget
        : pill;
  }

  @override
  Widget build(BuildContext context) {
    final onSelected = this.onSelected;
    final active = enabled && onSelected != null;
    return NfInteractive(
      kind: NfInteractionKind.control,
      // The ink and the ring follow the pill inside the tap target.
      shape: NfTouchTarget.shape(
        context.nf,
        const StadiumBorder(),
        _heightOf(context),
      ),
      onTap: active ? () => onSelected(!selected) : null,
      enabled: active,
      autofocus: autofocus,
      stopId: stopId,
      order: order,
      selected: selected,
      // A selected chip is white, so its layer is black (1C Ruling 58). A TV
      // paints no layer.
      layerColor: selected ? context.nf.colors.onWhite1 : null,
      builder: _face,
    );
  }

  /// The fill, the outline, and the colours of the label and of the glyph in
  /// [state].
  ({Color? fill, BoxBorder? border, Color content, Color glyph}) _look(
    BuildContext context,
    NfColors c,
    NfStates s,
    NfSizes sizes,
    NfInteractionState state,
  ) {
    Border outline(Color color) =>
        Border.all(color: color, width: sizes.hairline);
    if (state.disabled) {
      final dim = c.text1.withValues(alpha: s.disabledContainer);
      final content = c.text1.withValues(alpha: s.disabledContent);
      return selected
          ? (fill: dim, border: null, content: content, glyph: content)
          : (
              fill: filled ? dim : null,
              border: filled ? null : outline(dim),
              content: content,
              glyph: content,
            );
    }
    if (state.tvFocus) {
      final content = state.tvContent(c);
      return (
        fill: state.tvFill(c),
        border: null,
        content: content,
        glyph: content,
      );
    }
    if (!selected && filled) {
      return (
        fill: state.television ? c.surface3 : c.surface4,
        border: null,
        content: c.text1,
        glyph: c.text1,
      );
    }
    if (!selected) {
      return (
        fill: NfArtGround.fillIn(context, null),
        border: NfArtGround.borderIn(context, c.outline, sizes.hairline),
        content: c.text1,
        glyph: c.text1,
      );
    }
    if (state.television) {
      return (
        fill: c.surface4,
        border: filled
            ? null
            : outline(c.text1.withValues(alpha: _tvSelectedOutline)),
        content: c.text1,
        glyph: filled ? c.text1 : c.accent,
      );
    }
    return (
      fill: c.text1,
      border: null,
      content: c.onWhite1,
      glyph: c.onWhite1,
    );
  }

  /// The pill's height: the board's, or the label's line where large text
  /// needs more.
  static double _heightOf(BuildContext context) {
    final tokens = context.nf;
    final line = scaledLineHeight(
      MediaQuery.textScalerOf(context),
      tokens.typography.label,
    );
    return math.max(tokens.sizes.chip, line);
  }

  Widget _face(BuildContext context, NfInteractionState state) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final look = _look(context, tokens.colors, tokens.states, sizes, state);
    final style = tokens.typography.label.copyWith(
      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      color: look.content,
    );
    final height = _heightOf(context);
    final glyph = !selected
        ? icon
        : stretched && !state.television
        ? null
        : NfIcons.check;
    final words = Text(
      label,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: style,
      strutStyle: lineStrut(style),
    );
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (glyph != null) ...[
          Icon(glyph, size: sizes.check, color: look.glyph),
          SizedBox(width: sizes.chipGap),
        ],
        // A stretched chip draws all of its content smaller.
        if (stretched)
          NfLettersFeet(child: words)
        else
          Flexible(child: NfFitLine.label(context, style, words)),
      ],
    );
    // On a phone and a tablet the pill lies in a 48 dp tap target.
    return NfTouchTarget.wrap(
      tokens,
      height: height,
      surface: DecoratedBox(
        key: _surfaceKey,
        decoration: BoxDecoration(
          color: look.fill,
          border: look.border,
          borderRadius: BorderRadius.circular(height / 2),
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: stretched ? NfChip.stretchedPadding : sizes.chipPadding,
          ),
          child: stretched
              ? Center(
                  child: FittedBox(fit: BoxFit.scaleDown, child: content),
                )
              : content,
        ),
      ),
    );
  }
}
