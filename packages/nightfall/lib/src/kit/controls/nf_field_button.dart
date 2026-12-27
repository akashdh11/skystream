import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter/painting.dart'
    show
        Border,
        BorderRadius,
        BoxBorder,
        BoxDecoration,
        EdgeInsetsDirectional,
        StadiumBorder,
        TextOverflow;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        DecoratedBox,
        ExcludeSemantics,
        Expanded,
        Icon,
        IconData,
        MediaQuery,
        Padding,
        Row,
        SizedBox,
        StatelessWidget,
        Text,
        ValueKey,
        Widget;

import '../../tokens/nf_colors.dart' show NfColors;
import '../../tokens/nf_states.dart' show NfStates;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show lineStrut, scaledLineHeight;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../interaction/nf_touch_target.dart' show NfTouchTarget;
import '../text/nf_fit_line.dart' show NfFitLine;
import 'nf_art_ground.dart' show NfArtGround;

/// The key of the box that paints the button's fill and outline: the part that
/// the kit's test probes read (`surfaceColor`, `surfaceBorder`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The room between the box's ends and what is in it, a search field's
/// (KC-SEARCH): 16 dp on every device.
const double _padding = 16;

/// The gap between the glyph and the hint, a text field's (KC-FIELDS): 10 dp.
const double _gap = 10;

/// A button shaped like the kit's search field (plan 3S, E3): a magnifier and a
/// hint in the field's pill, for a header whose search opens on a page of its
/// own.
///
/// It looks as an `NfTextField` for a search, with a leading glyph, looks while
/// it is empty and has no focus: a `#141414` pill with a field's edge, the glyph
/// and the hint in `text3`, 16 dp in from its ends and 10 dp apart. It is as wide
/// as its host makes it, as a field is, so in a row it goes in an `Expanded` or a
/// box; the hint is one line, cut with an ellipsis. In large text it is drawn
/// smaller first, down to its size at 100 % (plan 7C, R5).
///
/// ## Look
///
/// Nothing can be typed in it, so it answers as a button does and not as a
/// field: [NfInteractive] paints the hover, focus and pressed layers, and a
/// ring inside its edge on keyboard focus, where a field draws its outline.
/// Under a layer the glyph and the hint are `text2`, which stays readable there.
/// On a TV it takes the field's white, with a `#5C5C5C` hint and a `#3D3D3D`
/// glyph, and like a field it never grows (IX-11). Disabled ([onPressed] null),
/// the fill stays, the outline is white at 12 % and the content 38 %, as a
/// disabled field's.
///
/// ## Size
///
/// It is `NfSizes.searchField` high, as that is, or [height] in a toolbar of lower
/// controls, and grows with its line at large text. On a phone and a tablet it
/// lies in a 48 dp tap target where it is lower than that (`NfTouchTarget`).
///
/// A screen reader hears one button, named by [hint], or by [semanticLabel]
/// alone when it has one.
class NfFieldButton extends StatelessWidget {
  /// A button that says [hint] in a search field's pill and calls [onPressed].
  const NfFieldButton({
    super.key,
    required this.hint,
    required this.onPressed,
    this.icon = NfIcons.search,
    this.semanticLabel,
    this.height,
    this.autofocus = false,
    this.stopId,
    this.order,
  });

  /// What the pill says, as the hint of the field it stands for: "Search
  /// movies". It is a parameter because the kit holds no strings.
  final String hint;

  /// Called when the button is tapped, clicked or activated by a key: the
  /// screen opens the page the field is on. Null disables the button.
  final VoidCallback? onPressed;

  /// The glyph at the start: a magnifier unless told otherwise.
  final IconData icon;

  /// What a screen reader calls the button, in place of its [hint], or null
  /// for the hint.
  final String? semanticLabel;

  /// How high the pill is at the least, or null for a search field's height,
  /// `NfSizes.searchField`: `NfSizes.buttonM` beside the pills of a header.
  final double? height;

  /// Whether the button takes focus when it first builds.
  final bool autofocus;

  /// The id of the button's `FocusStop`, or null to register none.
  final String? stopId;

  /// The stop's place in its group, for a row that builds lazily: its index,
  /// so a button built again keeps its place among the stops (1C Ruling 152).
  final int? order;

  /// How high the pill is on the page of [context]: [height], or the hint's line
  /// where large text needs more.
  double _heightOf(BuildContext context) {
    final tokens = context.nf;
    return math.max(
      height ?? tokens.sizes.searchField,
      scaledLineHeight(
        MediaQuery.textScalerOf(context),
        tokens.typography.body,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return NfInteractive(
      // As a field: it fills its room, so on a TV it fills white and doesn't
      // grow, and off one its ring is inside its edge.
      kind: NfInteractionKind.row,
      onTap: onPressed,
      enabled: onPressed != null,
      autofocus: autofocus,
      stopId: stopId,
      order: order,
      semanticLabel: semanticLabel,
      shape: NfTouchTarget.shape(
        tokens,
        const StadiumBorder(),
        _heightOf(context),
      ),
      builder: _face,
    );
  }

  /// The fill, the outline, and the colours of the glyph and the hint in
  /// [state], with a hairline [hairline] wide: an empty text field's.
  ({Color? fill, BoxBorder? border, Color glyph, Color hint}) _look(
    BuildContext context,
    NfColors c,
    NfStates s,
    double hairline,
    NfInteractionState state,
  ) {
    if (state.disabled) {
      final content = c.text1.withValues(alpha: s.disabledContent);
      return (
        fill: c.surface2,
        border: Border.all(
          color: c.text1.withValues(alpha: s.disabledContainer),
          width: hairline,
        ),
        glyph: content,
        hint: content,
      );
    }
    if (state.tvFocus) {
      return (
        fill: state.tvFill(c),
        border: null,
        glyph: c.onWhite2,
        hint: c.onWhite3,
      );
    }
    final ink = NfArtGround.quietInkIn(context, state.quietInk(c));
    return (
      fill: NfArtGround.fillIn(context, c.surface2),
      border: NfArtGround.borderIn(context, c.fieldOutline, hairline),
      glyph: ink,
      hint: ink,
    );
  }

  Widget _face(BuildContext context, NfInteractionState state) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final look = _look(
      context,
      tokens.colors,
      tokens.states,
      sizes.hairline,
      state,
    );
    final height = _heightOf(context);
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
          padding: const EdgeInsetsDirectional.symmetric(horizontal: _padding),
          child: Row(
            children: [
              Icon(icon, size: sizes.fieldIcon, color: look.glyph),
              const SizedBox(width: _gap),
              Expanded(
                // With a name of its own the button is read by it, and the hint
                // would say a second one.
                child: ExcludeSemantics(
                  excluding: semanticLabel != null,
                  // In large text it is drawn smaller first, down to 100 %.
                  child: NfFitLine.label(
                    context,
                    tokens.typography.body,
                    Text(
                      hint,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: tokens.typography.body.copyWith(color: look.hint),
                      strutStyle: lineStrut(tokens.typography.body),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
