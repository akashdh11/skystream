import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter/painting.dart'
    show
        Alignment,
        Border,
        BorderRadius,
        BoxBorder,
        BoxDecoration,
        EdgeInsetsDirectional,
        ShapeBorder,
        StadiumBorder,
        TextOverflow;
import 'package:flutter/rendering.dart' show BoxConstraints;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Center,
        ConstrainedBox,
        DecoratedBox,
        ExcludeSemantics,
        Flexible,
        GlobalKey,
        Icon,
        IconData,
        IconTheme,
        MainAxisAlignment,
        MainAxisSize,
        MediaQuery,
        Padding,
        Positioned,
        PositionedDirectional,
        Row,
        SizedBox,
        Stack,
        State,
        StatefulWidget,
        Text,
        ValueKey,
        Widget;

import '../../input/input_modality.dart' show InputModality;
import '../../tokens/nf_colors.dart' show NfColors;
import '../../tokens/nf_sizes.dart' show NfSizes;
import '../../tokens/nf_states.dart' show NfStates;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show lineStrut;
import '../../tokens/nf_units.dart' show tvPx;
import '../icons/nf_icons.dart' show NfIcons;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../interaction/nf_touch_target.dart' show NfTouchTarget;
import '../nav/nf_page_pill.dart' show NfPillAction;
import '../text/nf_fit_line.dart' show NfFitLine;
import '../text/nf_label_width.dart' show nfLabelWidthOf, nfLeastLabelWidthOf;
import '../text/nf_own_way.dart' show NfOwnWay;
import 'nf_art_ground.dart' show NfArtGround;
import 'nf_inset_border.dart' show NfInsetBorder;

/// The key of the box that paints the pill's fill and hairline: the part that
/// the kit's test probes read (`surfaceColor`, `surfaceBorder`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The padding at each end of the pill (Ruling 3C-19): 16 dp, and on a TV
/// `tvPx(24)`.
const double _reach = 16;

/// How wide the label may be before an ellipsis cuts it (Ruling 3C-19): 280
/// dp, and on a TV `tvPx(400)`.
const double _labelMost = 280;

/// How wide the slot of an action is at the pill's start, a tap target. The label
/// starts where it ends, 12 dp from the glyph, and the glyph stands 16 dp from the
/// pill's edge.
const double _actionSlot = 48;

/// How far the chevron follows the label beside an action, and how far it stands from the
/// pill's end. To the eye that is 16 dp, as from the action's glyph to the label, and as
/// far from the end as the glyph is from the start: each drawing has air of its own.
const double _chevronGap = 11;
const double _chevronEnd = 14;

/// How far the layer and the ring of the label reach back over the slot, so that they
/// don't start at its first letter. The slot lies over that and takes its presses.
const double _underAction = 6;

/// How far in from its slot the face of an action lies, a circle round its glyph, and
/// that of the label, which starts where the circle ends.
const _actionInset = EdgeInsetsDirectional.fromSTEB(10, 4, 6, 4);
const _besideAction = EdgeInsetsDirectional.fromSTEB(0, 4, 4, 4);

/// The picker pill of Nightfall (R3-23; Ruling 3C-19): the name of what is
/// picked, a provider on Home, and a chevron that says a press opens the
/// choice.
///
/// A pill as high as `NfSizes.buttonM`, 40 dp and 30 on a TV, padded 16 dp at
/// each end (`tvPx(24)`, 12 dp, on a TV). Its label is one line of the type
/// ramp's `buttonM`, cut with an ellipsis past 280 dp (`tvPx(400)`, 200 dp, on
/// a TV) or wherever its host is narrower. `NfIcons.chevronDown` follows it at
/// `NfSizes.buttonIconM`, 8 dp after it (`tvPx(12)`), the gap of a button's
/// icon. The chevron sits at the end in right-to-left too. An [icon], when
/// given, leads the label as the chevron follows it: at its size, its gap away
/// and in its colour, in every state (plan 3S, decision 10).
///
/// ## Look
///
/// - At rest: `surface2` (`#141414`) with a hairline (`NfColors.hairline`,
///   `NfSizes.hairline` wide), fully round, and a `#F5F5F5` label and chevron.
///   Over a picture the ground it is given, without the hairline (`NfArtGround`).
/// - Off a TV [NfInteractive] paints the hover, focus and pressed layers above
///   it, and rings it on keyboard focus, as it does a button.
/// - On a TV it is a control: focused, it fills white with black content, has
///   no hairline and grows ×1.1, with no ring; OK held settles it to ×1.0 and
///   `#DDDDDD` (IX-09).
/// - Disabled ([onPressed] null): the fill is white at 12 % and the content
///   white at 38 %, with the hairline kept, as a floating icon button's. The
///   D-pad and Tab skip it.
///
/// It has no animation of its own: no border sweeps round it, as v2's did
/// (R3-23), and it never grows under a pointer. What moves is the kit's
/// feedback for every control: the state layer and the ripple off a TV, and
/// the TV's ×1.1, which Reduce Motion makes instant.
///
/// ## With an action
///
/// An [action] stands in the same pill, directly before the label: a glyph with a press
/// of its own, as Home's search of the provider that the pill names (the owner, 28
/// December 2026). The ground is one, with no line between the two. Each has its own
/// half of it, edge to edge, so no point of the pill misses and none is both; its own
/// layer and ring, inside its half as in a page's pill (`NfPagePill`); its own name for a
/// screen reader; and its own stop, the action's at [order] and the label's after it.
/// It is for a finger, a pointer and a keyboard. On a TV an action is a disc of its own
/// before the pill.
///
/// ## Tall
///
/// On a TV a [tall] pill is `tvPx(88)`, 44 dp, high, as Search's scope and
/// provider pills are in U3's band (plan 3T, Ruling 3T-6), with the regular
/// pill's label, chevron and padding. Off a TV it is the regular pill.
///
/// ## Tap target
///
/// On a phone and a tablet the pill lies in a 48 dp tap target, as a button of
/// M does (`NfTouchTarget`; 1C Rulings 66 and 73): the box is 48 dp high, with
/// the pill in the middle of it, and the ink and the ring follow the pill. An
/// [action]'s half is 48 dp wide too. A desktop and a TV have no target.
///
/// A screen reader hears one button named by [label], or by [semanticLabel]
/// alone when it has one.
///
/// ## Its width
///
/// [widthOf] gives how wide a pill of a label lies before it is laid out
/// (plan 3G, Ruling 3G-123), as Search's bar reads its scope pill at the
/// wider of its two labels, and of one with an [icon] when it is given that.
class NfPickerPill extends StatefulWidget {
  /// A pill that says [label] and calls [onPressed] when it is pressed.
  const NfPickerPill({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.action,
    this.stopId,
    this.order,
    this.autofocus = false,
    this.semanticLabel,
    this.tall = false,
  });

  /// What is picked: a provider's name, or the screen's "Choose provider". It
  /// is a parameter because the kit holds no strings. A name that goes the other way
  /// than the page is cut at its own end (`NfOwnWay`).
  final String label;

  /// Called when the pill is tapped, clicked or activated by a key: the screen
  /// opens its picker. Null disables the pill.
  final VoidCallback? onPressed;

  /// The glyph before the label, or null, the default, for none: what kind of
  /// thing is picked, as Explore's pill shows its source (plan 3S, decision
  /// 10). It is for the eye: a screen reader hears the label.
  final IconData? icon;

  /// What stands in the pill before the label with a press of its own, or null, the
  /// default, for nothing. A pill with one can always be pressed, and the action counts
  /// nothing.
  final NfPillAction? action;

  /// The id of the pill's `FocusStop`, or null to register none.
  final String? stopId;

  /// The stop's place in its group, for a row that builds lazily: its index,
  /// so a pill built again keeps its place among the stops (1C Ruling 152). With an
  /// [action] it is that one's, and the pill's own is the next.
  final int? order;

  /// Whether the pill takes focus when it first builds.
  final bool autofocus;

  /// What a screen reader calls the pill, in place of its [label], or null
  /// for the label: "Provider, Nimbus", from the screen's own strings. The
  /// drawn label is then for the eye alone, so the name is read once.
  final String? semanticLabel;

  /// Whether the pill is a tall one: on a TV `tvPx(88)`, 44 dp, high, with the
  /// regular pill's label, chevron and padding, as U3's scope and provider
  /// pills are (plan 3T, Ruling 3T-6). Off a TV it changes nothing, and
  /// [widthOf] is the same either way.
  final bool tall;

  /// How wide a pill that says [label] lies in [context], given the room: the
  /// width it lays out to, as [build] lays it out (plan 3G, Ruling 3G-123). A
  /// screen that places the pill by a label it doesn't show reads it before
  /// the pill is laid out, as Search's bar does with its scope pill's two
  /// labels.
  ///
  /// The padding at each end, 16 dp (`tvPx(24)` on a TV); the label on one
  /// line, measured as the pill's `Text` sets it in [context] (`buttonM`, at
  /// its text scale, on its default text style, bold where the platform asks
  /// for bold text, with the spacing overrides) and cut at its most, 280 dp
  /// (`tvPx(400)`); the gap, 8 dp (`tvPx(12)`); and the chevron, at
  /// `NfSizes.buttonIconM`; and with an [icon], its glyph and gap too. On a
  /// phone and a tablet, at least the tap target's 48 dp. So it makes
  /// [context] depend on those, on the theme and on whether the device is a
  /// TV. A [tall] pill is as wide as a regular one, and one [withAction] 33 dp wider.
  ///
  /// With [least] it is how narrow the pill may be for the label to keep all its
  /// letters: in large text that is drawn smaller first.
  static double widthOf(
    BuildContext context,
    String label, {
    IconData? icon,
    bool withAction = false,
    bool least = false,
  }) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    // The pill's one sign of a TV, its interaction state's: the modality's.
    final tv = InputModality.televisionOf(context);
    final text = math.min(
      (least ? nfLeastLabelWidthOf : nfLabelWidthOf)(
        context,
        label,
        tokens.typography.buttonM,
        isName: true,
      ),
      tv ? tvPx(400) : _labelMost,
    );
    // An `Icon` is a box of its size, which grows with the text scale where
    // the icon theme says so.
    final glyph = IconTheme.of(context).applyTextScaling ?? false
        ? MediaQuery.textScalerOf(context).scale(sizes.buttonIconM)
        : sizes.buttonIconM;
    final gap = tv ? tvPx(12) : tokens.spacing.s8;
    final chevronGap = withAction ? _chevronGap : gap;
    // As the face lays itself out: its padding's two ends, then its row,
    // which adds up its glyphs and gaps before the label, which may give way.
    final glyphs = (icon == null ? 0 : glyph + gap) + chevronGap + glyph;
    final ends = withAction
        ? _actionSlot + _chevronEnd
        : 2 * (tv ? tvPx(24) : _reach);
    final width = ends + (glyphs + text);
    return NfTouchTarget.applies(tokens, sizes.buttonM)
        ? math.max(width, sizes.touchTarget)
        : width;
  }

  @override
  State<NfPickerPill> createState() => _NfPickerPillState();
}

class _NfPickerPillState extends State<NfPickerPill> {
  /// Keeps the pill's own control, and the focus on it, as an action comes or goes.
  final _control = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final NfPickerPill(:onPressed, :tall) = widget;
    if (widget.action case final action?) return _withAction(context, action);
    return NfInteractive(
      key: _control,
      kind: NfInteractionKind.control,
      onTap: onPressed,
      enabled: onPressed != null,
      autofocus: widget.autofocus,
      stopId: widget.stopId,
      order: widget.order,
      semanticLabel: widget.semanticLabel,
      // The ink and the ring follow the pill inside the tap target, at its
      // face's height. Only a tall pill asks for the pill's one sign of a TV
      // here, the modality's, which is its interaction state's.
      shape: NfTouchTarget.shape(
        tokens,
        const StadiumBorder(),
        _height(tokens.sizes, tv: tall && InputModality.televisionOf(context)),
      ),
      builder: _face,
    );
  }

  /// How high the pill is, [tv] saying whether it is on a TV: as high as
  /// `NfSizes.buttonM`, and a [tall] pill on a TV `tvPx(88)`, 44 dp (Ruling
  /// 3T-6).
  double _height(NfSizes sizes, {required bool tv}) =>
      widget.tall && tv ? tvPx(88) : sizes.buttonM;

  /// The fill, the hairline and the colour of the content in [state], with a
  /// hairline [hairline] wide.
  ({Color? fill, BoxBorder? border, Color content}) _look(
    BuildContext context,
    NfColors c,
    NfStates s,
    double hairline,
    NfInteractionState state,
  ) {
    if (state.disabled) {
      return (
        fill: c.text1.withValues(alpha: s.disabledContainer),
        border: Border.all(color: c.hairline, width: hairline),
        content: c.text1.withValues(alpha: s.disabledContent),
      );
    }
    if (state.tvFocus) {
      return (fill: state.tvFill(c), border: null, content: state.tvContent(c));
    }
    return (
      fill: NfArtGround.greyIn(context, c.surface2),
      border: NfArtGround.borderIn(context, c.hairline, hairline),
      content: c.text1,
    );
  }

  Widget _face(BuildContext context, NfInteractionState state) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    // One sign of a TV for the whole pill, the one its look reads: the
    // state's, as a button's (1C Ruling 158).
    final tv = state.television;
    final height = _height(sizes, tv: tv);
    final look = _look(
      context,
      tokens.colors,
      tokens.states,
      sizes.hairline,
      state,
    );
    final surface = DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: look.fill,
        border: look.border,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Padding(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: tv ? tvPx(24) : _reach,
        ),
        child: _words(context, look.content, tv: tv),
      ),
    );
    // On a phone and a tablet the pill lies in a 48 dp tap target.
    return NfTouchTarget.wrap(tokens, height: height, surface: surface);
  }

  /// The label in [content], after the [icon] if there is one, and the chevron.
  Widget _words(
    BuildContext context,
    Color content, {
    required bool tv,
    double? chevronGap,
  }) {
    final tokens = context.nf;
    // The gap between the label and the chevron, and an icon: a button's gap
    // between its icon and its label (KC-BUTTONS, Anatomy), 8 dp, and on a TV
    // the board's 12 px, which is 6 dp, as `NfButton` has it. Ruling 3C-19
    // gives none.
    final gap = SizedBox(width: tv ? tvPx(12) : tokens.spacing.s8);
    Icon glyph(IconData glyph) =>
        Icon(glyph, size: tokens.sizes.buttonIconM, color: content);
    final way = NfOwnWay.ofName(context, widget.label);
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon case final icon?) ...[glyph(icon), gap],
        // Cut at its most, and sooner where the host is narrower, so the
        // chevron always shows.
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: tv ? tvPx(400) : _labelMost),
            // With a name of its own the pill is read by it, and the label
            // would say a second one.
            child: ExcludeSemantics(
              excluding: widget.semanticLabel != null,
              // In large text it is drawn smaller first, down to 100 %.
              child: NfFitLine.label(
                context,
                tokens.typography.buttonM,
                Text(
                  widget.label,
                  textDirection: way.textDirection,
                  textAlign: way.textAlign,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: tokens.typography.buttonM.copyWith(color: content),
                  strutStyle: lineStrut(tokens.typography.buttonM),
                ),
              ),
            ),
          ),
        ),
        if (chevronGap == null) gap else SizedBox(width: chevronGap),
        glyph(NfIcons.chevronDown),
      ],
    );
  }

  /// The pill with [action] in it: one ground, and over it the two halves, each a
  /// control of its own over the whole of its slot.
  Widget _withAction(BuildContext context, NfPillAction action) {
    assert(widget.onPressed != null, 'a pill with an action can be pressed');
    assert(action.count == null, 'the action of a picker pill has no count');
    final tokens = context.nf;
    final c = tokens.colors;
    final sizes = tokens.sizes;
    final height = sizes.buttonM;
    final order = widget.order;
    ShapeBorder faceIn(EdgeInsetsDirectional inset) => NfTouchTarget.shape(
      tokens,
      NfInsetBorder.directional(const StadiumBorder(), inset),
      height,
    );
    final picker = NfInteractive(
      key: _control,
      kind: NfInteractionKind.row,
      onTap: widget.onPressed,
      autofocus: widget.autofocus,
      stopId: widget.stopId,
      order: order == null ? null : order + 1,
      semanticLabel: widget.semanticLabel,
      shape: faceIn(_besideAction),
      builder: (context, _) => NfTouchTarget.wrap(
        tokens,
        height: height,
        surface: Padding(
          padding: const EdgeInsetsDirectional.only(
            start: _underAction,
            end: _chevronEnd,
          ),
          child: _words(context, c.text1, tv: false, chevronGap: _chevronGap),
        ),
      ),
    );
    final sign = NfInteractive(
      kind: NfInteractionKind.row,
      onTap: action.busy ? null : action.onPressed,
      stopId: action.stopId,
      order: order,
      tooltip: action.label,
      semanticLabel: action.semanticLabel ?? action.label,
      shape: faceIn(_actionInset),
      builder: (_, _) => NfTouchTarget.wrap(
        tokens,
        height: height,
        width: _actionSlot,
        surface: Padding(
          padding: _actionInset,
          child: Center(
            child: action.faceOf(size: sizes.topGlyphLabelled, color: c.text1),
          ),
        ),
      ),
    );
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: NfTouchTarget.wrap(
            tokens,
            height: height,
            surface: DecoratedBox(
              key: _surfaceKey,
              decoration: BoxDecoration(
                color: NfArtGround.greyIn(context, c.surface2),
                border: NfArtGround.borderIn(
                  context,
                  c.hairline,
                  sizes.hairline,
                ),
                borderRadius: BorderRadius.circular(height / 2),
              ),
            ),
          ),
        ),
        // The pill's own stop is there before the action's: the first stop of a page is
        // where an arrow goes that finds nothing focused.
        Padding(
          padding: const EdgeInsetsDirectional.only(
            start: _actionSlot - _underAction,
          ),
          child: picker,
        ),
        PositionedDirectional(start: 0, top: 0, bottom: 0, child: sign),
      ],
    );
  }
}
