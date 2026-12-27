import 'dart:ui' show Clip, Color, Offset;

import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter/painting.dart'
    show Border, BorderSide, BoxBorder, BoxDecoration, BoxShape, CircleBorder;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Center,
        DecoratedBox,
        FocusNode,
        Icon,
        IconData,
        PositionedDirectional,
        Semantics,
        Stack,
        StackFit,
        StatelessWidget,
        TickerMode,
        ValueKey,
        Widget;

import '../../tokens/nf_colors.dart' show NfColors;
import '../../tokens/nf_sizes.dart' show NfSizes;
import '../../tokens/nf_states.dart' show NfStates;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../feedback/nf_download_ring.dart' show NfDownloadRing, NfRing;
import '../feedback/nf_spinner.dart' show NfSpinner, NfSpinnerSize;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import '../interaction/nf_touch_target.dart' show NfTouchTarget;
import 'nf_art_ground.dart' show NfArtGround;
import 'nf_badge_dot.dart' show NfBadgeDot;
import 'nf_button.dart' show NfButtonSize;
import 'nf_rim_count.dart' show NfRimCount;

/// The key of the box that paints an icon button's disc: the part that the
/// kit's test probes read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// What an icon button looks like (KC-ICONBUTTONS, Kinds).
enum NfIconButtonStyle {
  /// A `#F5F5F5` disc with a black glyph: the one thing a page is there to have
  /// added, where its header has no room for the words of a filled `NfButton`
  /// (the extension pages, 26 December 2026). White means focus on a TV, so there
  /// it rests tonal.
  filled,

  /// A `#232323` disc with a `#F5F5F5` glyph: the actions of Details and the
  /// player's value dialog.
  tonal,

  /// No fill, a `#F5F5F5` glyph: Close and More in sheet headers and toolbars.
  /// It is the default. A TV has no bare glyphs, so there one rests tonal.
  ghost,

  /// Ghost with a quieter `#ABABAB` glyph, for a card or a row's overflow.
  quiet,

  /// A `#141414` disc with a hairline and a `#F5F5F5` glyph, for a control that
  /// sits on the page: an app bar's Back. A TV keeps it as it is.
  floating,

  /// A veil of white at 8 % with a `#F5F5F5` glyph, for a control inside
  /// another one: the disc that clears a text field (KC-FIELDS). On the white
  /// face of a focused TV field ([NfIconButton.onWhite]) it is black at 8 %
  /// with a black glyph. It is `NfSizes.clearDisc` across, 32 and 28 dp on a
  /// TV, with the small glyph, whatever the button's size (1C-11 review).
  veil,

  /// A rail's scroll arrow (KC-ARROWS): `#141414` at 90 % with a hairline and
  /// a `#F5F5F5` chevron of 18 dp, `NfSizes.railArrow` (40 dp) across, whatever
  /// the button's size. It lies over the cards, for a pointer alone; a TV has
  /// none (1C-14 review).
  arrow,
}

/// The icon button of Nightfall (KC-ICONBUTTONS; IX-09, IX-12, IX-13, IX-22).
///
/// A glyph on a circle, [size] across: 48, 40 or 32 dp on a phone, 52, 40 or 32
/// on a tablet and a desktop, and 36, 30 or 24 on a TV, with a glyph of 22, 20
/// or 16 (16, 14 or 12 on a TV). It is always a circle.
///
/// ## Touch target
///
/// Off a TV the button lies in a box 48 dp square (`NfTouchTarget`), so a 32 dp
/// disc keeps 8 dp of room round it that takes a tap, shows a pointer's hover
/// and carries the tooltip. The state layer, the ripple and the focus ring
/// follow the disc and not the box. On a TV the box is the disc: the control is
/// the whole target.
///
/// A host that gives less than 48 dp of height gets a box as tall as it allows,
/// and never a squashed disc: an S in a row of 32 dp keeps its 32 dp disc, in a
/// box 48 wide and 32 high, with its ink and its ring on the disc (1C Ruling
/// 79). A host that wants the 48 dp target gives it 48 dp of height.
///
/// ## Look
///
/// The button draws its rest fill and its glyph; [NfInteractive] paints the
/// layers and the ripple above them (1C Ruling 58). See [NfIconButtonStyle]
/// for the fills. [danger] turns the glyph `#FF8A8A`, and [dangerFill] the disc
/// red at 14 % (`NfColors.dangerTonal`). Disabled ([onPressed]
/// null), the disc is white at 12 % (none for a ghost or quiet button off a TV)
/// and the glyph white at 38 %. A floating button's hairline is
/// `NfSizes.hairline`.
///
/// On a TV a focused button is a white disc with a black glyph (`#B3261E` for
/// [danger]), grows ×1.1 and shows no ring; OK held settles it to ×1.0 and
/// `#DDDDDD` (IX-09, IX-12).
///
/// ## Off
///
/// A disabled button takes no focus. One that is held down and gets to its end,
/// as the + of a dial does, would lose it under the thumb: such a button is [off]
/// for as long as it has the focus. It looks disabled and a press does nothing,
/// and it keeps the focus and shows it. On a TV that is the white disc with its
/// glyph dimmed.
///
/// ## Toggled
///
/// A button given a [selectedIcon] is a toggle, a bookmark say. [selected]
/// swaps its glyph for [selectedIcon] and keeps the fill, and a screen reader
/// hears a switch that is on or off (`NfInteractive.toggled` says why it is no
/// button then). Any other button is not a toggle: [selected] does nothing to
/// it and a screen reader hears no toggled state (1C Ruling 61).
///
/// ## Expanded
///
/// A button that opens and closes a part of the page below it, a list's
/// chevron say, says whether that part is open through [expanded]: a screen
/// reader hears it expanded or collapsed. The caller gives the glyph and the
/// name of what a press does then. Null, the default, says neither.
///
/// ## Busy
///
/// While [busy] an extra-small `NfSpinner`, in the glyph's colour, turns in the
/// glyph's place, and the button takes no press. As a busy `NfButton` it stays
/// enabled and keeps focus: a TV's focus stays where the work began.
///
/// ## Badge
///
/// [dot] draws an accent dot, 8 dp across (6 dp on a TV), set in from the top
/// and the end of the disc by 6 dp (5 dp on a TV), measured from inside the
/// hairline of a floating button, with a 2 dp cut-out round it in the colour of
/// the disc, so that the cut-out never bites the outline. It says an update or
/// a count exists. It is for the eye: tell a screen reader through [tooltip],
/// which is its name. While a TV's focus fills the disc white the dot is black,
/// the colour of the disc's glyph: the accent on that white would not show (1C
/// Ruling 100).
///
/// A dot is for an S or an M button, as the board draws it, and an L one
/// asserts (1C Ruling 74): the corner of a round L disc lies further from its
/// middle than that of an M, and the same inset leaves the ring of the cut-out
/// outside the outline.
///
/// ## Count
///
/// [count] says how many, where a [dot] says only that there are some: the
/// filters in force on a phone's Filters button (plan 3S, decision 10), which
/// has no room for the word. It is an `NfCountBadge` with its middle on the
/// disc's edge, halfway between the top and the end, so it hangs over the disc
/// and takes no room of its own: one digit on an M by 3 dp. It grows about its
/// middle with the text, up to 1.3 times and no further, one digit on an M then
/// 6 dp over the edge: the disc keeps its size, and a larger count would hide
/// the glyph. It is cut out of the disc as a [dot] is, which keeps the accent
/// off the glyph beside it. In the accent, it turns black on the white of a
/// TV's focus. A count of 0 is drawn, as a button's is (`NfButton.count`): a
/// screen that shows none at 0 passes null.
///
/// ## Name
///
/// [tooltip] is the name of the button, a parameter because the kit holds no
/// strings. On every device it is the button's label for a screen reader, and
/// off a TV it is also a tooltip, shown on a pointer's hover and at once on
/// keyboard focus (IX-22). The tooltip is kept out of semantics, so the name is
/// read once: iOS joins a label and a tooltip, and the desktop bridges give a
/// button named by its tooltip alone an empty name (1C Ruling 64).
///
/// A toggle whose tooltip changes with it, "Add to bookmarks" and "Remove from
/// bookmarks", needs a [name] that doesn't: a screen reader says the state after
/// the name, and "Remove from bookmarks, on" says the wrong thing.
///
/// A [count] is heard after the name. The kit composes no words, so a screen
/// that says what is counted, "Filters, 3 active", gives them as the [name],
/// which is then all that is heard.
class NfIconButton extends StatelessWidget {
  /// A button that draws [icon], is named [tooltip] and calls [onPressed].
  const NfIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.name,
    required this.onPressed,
    this.style = NfIconButtonStyle.ghost,
    this.size = NfButtonSize.m,
    this.selected = false,
    this.selectedIcon,
    this.ring,
    this.expanded,
    this.danger = false,
    this.dangerFill = false,
    this.busy = false,
    this.dot = false,
    this.count,
    this.off = false,
    this.focusNode,
    this.autofocus = false,
    this.stopId,
    this.order,
    this.onWhite = false,
    this.spins = true,
    this.onOptions,
  }) : assert(
         !dangerFill || (danger && style == NfIconButtonStyle.tonal),
         'the red fill is that of a tonal button that is destructive',
       ),
       assert(
         !dot || size != NfButtonSize.l,
         'a dot is for an S or M icon button: on an L disc it spills past the '
         'outline',
       ),
       assert(count == null || count >= 0, 'a count is never negative'),
       assert(count == null || !dot, 'a count says what a dot says, and more');

  /// The glyph.
  final IconData icon;

  /// The name of the button: its tooltip, and what a screen reader says.
  /// See "Name" above.
  final String tooltip;

  /// What a screen reader says instead of [tooltip] and [count], for a toggle
  /// whose tooltip changes with it, and for a count that needs words. See "Name"
  /// above.
  final String? name;

  /// Called when the button is tapped, clicked or activated by a key. Null
  /// disables the button.
  final VoidCallback? onPressed;

  /// What the button looks like.
  final NfIconButtonStyle style;

  /// How big the disc is.
  final NfButtonSize size;

  /// Whether a toggle is on. It means something only for a button that has a
  /// [selectedIcon].
  final bool selected;

  /// The glyph of a toggle that is on, normally the filled variant of [icon].
  /// Giving one makes the button a toggle.
  final IconData? selectedIcon;

  /// Whether the part of the page the button opens stands open, or null for a
  /// button that opens none (see "Expanded").
  final bool? expanded;

  /// Whether the button is destructive (IX-12).
  final bool danger;

  /// Whether the disc of a tonal [danger] button is red too, at 14 %, as a
  /// tonal `NfButton`'s is: for one that stands in that button's place, as a
  /// toolbar's Delete with no room for its label.
  final bool dangerFill;

  /// Whether what a press began is still going on (see "Busy").
  final bool busy;

  /// Whether to draw the accent dot. It is for an S or M icon button only, as
  /// the board draws it: on an L disc the ring of its cut-out spills past the
  /// outline (1C Ruling 74).
  final bool dot;

  /// What is drawn round the glyph, which is then an [NfDownloadRing]'s, or null
  /// for nothing. A [selectedIcon] has none.
  final NfRing? ring;

  /// What the button counts, 0 or more, or null, the default, for no count.
  /// See "Count" above.
  final int? count;

  /// Whether the button does nothing just now and keeps the focus all the same.
  /// [onPressed] isn't called then. See "Off" above.
  final bool off;

  /// The focus node of the button, or null for one of its own.
  final FocusNode? focusNode;

  /// Whether the button takes focus when it first builds.
  final bool autofocus;

  /// The id of the button's `FocusStop`, or null to register none.
  final String? stopId;

  /// The stop's place in its group, for a row that builds its buttons lazily:
  /// its index, so a button built again after the row scrolls back keeps its
  /// place among the stops (1C Ruling 152).
  final int? order;

  /// Whether the button lies on a white face, the focused field or row of a TV,
  /// where it rests black at 8 % with a black glyph: a veil of white would not
  /// show there, and a dark disc would be the strongest thing on it. A
  /// [NfIconButtonStyle.floating] button and an [NfIconButtonStyle.arrow] never
  /// lie on one, and ignore it.
  final bool onWhite;

  /// Whether the spinner of a [busy] button turns. False holds it still, for a
  /// weak TV, where a turning spinner takes frames that the page needs.
  final bool spins;

  /// Called when options are asked for on the button, as
  /// `NfInteractive.onOptions` is, [busy] or not: for one that stands in a row
  /// with options, which are the same there. Null, the default, for none.
  /// Whether it is null stays the same for the button's life.
  final void Function(Offset? at)? onOptions;

  /// The disc's diameter and its glyph's size.
  (double, double) _geometry(NfSizes sizes) => switch (style) {
    NfIconButtonStyle.veil => (sizes.clearDisc, sizes.iconGlyphS),
    NfIconButtonStyle.arrow => (sizes.railArrow, sizes.railArrowGlyph),
    _ => switch (size) {
      NfButtonSize.s => (sizes.buttonS, sizes.iconGlyphS),
      NfButtonSize.m => (sizes.buttonM, sizes.iconGlyphM),
      NfButtonSize.l => (sizes.buttonL, sizes.iconGlyphL),
    },
  };

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final (diameter, _) = _geometry(tokens.sizes);
    return NfInteractive(
      kind: NfInteractionKind.control,
      onTap: off || busy ? null : onPressed,
      onOptions: onOptions,
      enabled: off || onPressed != null,
      off: off,
      focusNode: focusNode,
      autofocus: autofocus,
      stopId: stopId,
      order: order,
      tooltip: tooltip,
      // The name is the label on every device; the tooltip is kept out of
      // semantics (1C Ruling 64).
      semanticLabel: name ?? tooltip,
      // A toggle reports whether it is on; any other button reports nothing (1C
      // Ruling 61).
      toggled: selectedIcon == null ? null : selected,
      danger: danger,
      // A filled disc is white, so its layer is black, as a filled button's is.
      layerColor: style == NfIconButtonStyle.filled
          ? context.nf.colors.onWhite1
          : null,
      // The ink and the ring follow the disc inside the touch target.
      shape: NfTouchTarget.shape(
        tokens,
        const CircleBorder(),
        diameter,
        width: diameter,
        onDesktop: true,
      ),
      builder: _face,
    );
  }

  /// The fill, the border and the glyph colour in [state], with a hairline
  /// [hairline] wide.
  ({Color? fill, BoxBorder? border, Color glyph}) _look(
    BuildContext context,
    NfColors c,
    NfStates s,
    double hairline,
    NfInteractionState state,
  ) {
    final border =
        style == NfIconButtonStyle.floating || style == NfIconButtonStyle.arrow
        ? Border.fromBorderSide(BorderSide(color: c.hairline, width: hairline))
        : null;
    final isFilled = style == NfIconButtonStyle.filled && !state.television;
    final restFill = switch (style) {
      NfIconButtonStyle.filled when isFilled => c.text1,
      NfIconButtonStyle.filled => onWhite ? c.veilOnWhite : c.surface4,
      NfIconButtonStyle.tonal =>
        dangerFill
            ? c.dangerTonal
            : onWhite
            ? c.veilOnWhite
            : c.surface4,
      NfIconButtonStyle.floating => c.surface2,
      NfIconButtonStyle.arrow => c.scrollArrow,
      // White means focus on a TV, and a bare glyph is no target to find from
      // the sofa, so there these rest tonal.
      NfIconButtonStyle.ghost || NfIconButtonStyle.quiet =>
        !state.television
            ? null
            : onWhite
            ? c.veilOnWhite
            : c.surface4,
      // A veil of the content's colour: white at 8 %, and black at 8 % on the
      // white of a focused TV field.
      NfIconButtonStyle.veil => onWhite ? c.veilOnWhite : c.veil,
    };
    if (state.disabled || (off && !state.tvFocus)) {
      return (
        fill: restFill == null
            ? null
            // On the white of a TV's focused row, white would be nothing at all.
            : onWhite
            ? c.veilOnWhite
            : c.text1.withValues(alpha: s.disabledContainer),
        border: border,
        glyph: onWhite
            ? c.onWhite3
            : c.text1.withValues(alpha: s.disabledContent),
      );
    }
    if (state.tvFocus) {
      final glyph = state.tvContent(c, danger: danger);
      return (
        fill: state.tvFill(c),
        border: null,
        glyph: off ? glyph.withValues(alpha: s.disabledContent) : glyph,
      );
    }
    final grounded =
        style == NfIconButtonStyle.floating ||
        style == NfIconButtonStyle.tonal && !dangerFill && !onWhite;
    return (
      fill: !grounded
          ? restFill
          // A floating disc covers what goes by under it.
          : style == NfIconButtonStyle.floating
          ? NfArtGround.fillIn(context, restFill)
          : NfArtGround.greyIn(context, restFill!),
      border: style == NfIconButtonStyle.floating
          ? NfArtGround.borderIn(context, c.hairline, hairline)
          : border,
      glyph: danger
          ? c.dangerText
          : isFilled || onWhite && border == null
          ? c.onWhite1
          : style == NfIconButtonStyle.quiet
          ? c.text2
          : c.text1,
    );
  }

  Widget _face(BuildContext context, NfInteractionState state) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final (diameter, glyphSize) = _geometry(sizes);
    final look = _look(
      context,
      tokens.colors,
      tokens.states,
      sizes.hairline,
      state,
    );
    final onIcon = selectedIcon;
    Widget disc = DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: look.fill,
        border: look.border,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: busy
            ? TickerMode(
                enabled: spins,
                child: NfSpinner(
                  size: NfSpinnerSize.xs,
                  color: look.glyph,
                  onWhite: onWhite || state.tvFocus,
                ),
              )
            : ring != null
            ? NfDownloadRing(
                icon: icon,
                ring: ring!,
                onWhite: state.tvFocus,
                color: look.glyph,
              )
            : Icon(
                onIcon != null && selected ? onIcon : icon,
                size: glyphSize,
                color: look.glyph,
              ),
      ),
    );
    if (dot) {
      // The board sets the dot in from the inside of the button's border, so
      // that its cut-out never bites the outline. The border is the style's, so
      // the dot stays put when a TV's focus takes the hairline away.
      final inset =
          sizes.badgeDotInset +
          (style == NfIconButtonStyle.floating ? sizes.hairline : 0);
      disc = Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          disc,
          PositionedDirectional(
            top: inset,
            end: inset,
            // On a white TV face the dot takes the face's content colour.
            child: NfBadgeDot(
              cutOut: look.fill,
              color: state.tvFocus ? look.glyph : null,
            ),
          ),
        ],
      );
    }
    if (count case final count?) {
      disc = NfRimCount(
        count: count,
        // On a disc that shows the page through it, a disabled one say, its
        // colour would lie there twice and hide nothing.
        cutOut: look.fill?.a == 1 ? look.fill : null,
        onWhite: state.tvFocus,
        // With words of its own the button is read by them, and the digits would
        // say the count again.
        said: name == null,
        disc: disc,
      );
    }
    // The disc, in the middle of the touch target off a TV, and on its own on a
    // TV.
    final face = NfTouchTarget.wrap(
      tokens,
      height: diameter,
      width: diameter,
      surface: disc,
      onDesktop: true,
    );
    // One that opens a part of the page says whether that is open. It merges
    // into the button's own node.
    return expanded == null ? face : Semantics(expanded: expanded, child: face);
  }
}
