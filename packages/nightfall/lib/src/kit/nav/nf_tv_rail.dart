import 'dart:ui' show Color;

import 'package:flutter/animation.dart'
    show Animation, AnimationBehavior, AnimationController, Curve, CurveTween;
import 'package:flutter/foundation.dart' show ValueChanged;
import 'package:flutter/painting.dart'
    show
        AlignmentDirectional,
        Border,
        BorderRadius,
        BoxDecoration,
        BoxShape,
        CircleBorder,
        EdgeInsetsDirectional,
        TextStyle;
import 'package:flutter/widgets.dart'
    show
        Align,
        BuildContext,
        Center,
        Clip,
        Column,
        DecoratedBox,
        ExcludeSemantics,
        FadeTransition,
        MainAxisSize,
        Padding,
        PositionedDirectional,
        RepaintBoundary,
        SingleTickerProviderStateMixin,
        SizedBox,
        Stack,
        State,
        StatefulWidget,
        StatelessWidget,
        Text,
        ValueKey,
        Widget;

import '../../focus/focus_group.dart'
    show FocusEntry, FocusGroup, FocusGroupKind;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../interaction/nf_focus_ring.dart' show NfFocusRing, NfRingPlacement;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractionState, NfInteractive;
import 'nf_nav_item.dart' show NfNavItem;
import 'nf_nav_pill.dart' show NfNavGlyph;

/// The key of the rail's body, which the kit's tests read for its size, its
/// fill and its hairline.
const ValueKey<String> _bodyKey = ValueKey<String>('nf.railBody');

/// The key of the label hint's pill.
const ValueKey<String> _hintKey = ValueKey<String>('nf.railHint');

/// The key of the box that paints an item's fill, which the kit's test probes
/// read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The stop id of the item called [id]: the stop's name in the rail's one
/// `FocusGroup`.
String _stopId(String id) => 'rail.$id';

/// The navigation rail of a TV (KC-NAV, FX-30; TVN-03, IX-22): a column of round
/// items, Search first, that never grows and has no veil. The shell mounts it on
/// every TV page that is not a pushed page, and owns what happens round it: the
/// entry into the rail, the stop focus returns to (`railReturn`) and Back.
///
/// ## Look
///
/// The rail fills its parent and puts its body in the middle of the start edge,
/// 20 dp in: a `#141414` stadium 36 dp wide with a 0.75 dp hairline and no
/// shadow, as high as its items need and 6 dp of padding above and below them.
/// The items are discs 28 dp across, 7 dp apart, each with its glyph 14 dp
/// across. The current item is the accent on a tint of the accent at 16 % (its
/// selected glyph, where it has one), and the others are text-2 on nothing. A
/// badge hangs its dot off the glyph: the kit's one dot at the TV's 6 dp, in
/// the accent, cut out of what lies behind it, the rail or the current item's
/// tint. On a white face the accent, `#E6E6E6`, is about 1.1 to 1 against the
/// `#F5F5F5` fill and would vanish, so the dot there takes the face's content
/// colour, black, as the accent check of a selected chip turns black when it
/// takes the TV focus (1C Ruling 100). The rail is for a TV, and in native dp.
///
/// ## Focus
///
/// A focused item is a white disc (`#F5F5F5`; `#E1E1E1` under an air mouse and
/// `#DDDDDD` while OK is held) with a black glyph, wearing the TV focus ring of
/// `NfFocusRing`: a 2 dp black gap and a 3 dp `#F5F5F5` band outside the disc.
/// It does not grow. An item is a row, which a TV fills white and never rings or
/// scales (IX-11), and a control would grow ×1.1 (IX-09); the rail is the owner's
/// exception, the ring and no scale, so the rail rings its discs itself, as a
/// card rings its art. An air mouse over an item shows the same look, as it does
/// on every TV control (IX-14), but not the hint below.
///
/// The ring is in the tree for every item whether it shows or not, so focus
/// never builds a disc anew (1C Ruling 51); a TV's `NfInteractive` draws none of
/// its own.
///
/// ## Hint
///
/// A TV has no tooltips (IX-22). The item that has remote or keyboard focus says
/// what it is in a hint; an item that an air mouse is over does not, so at most
/// one hint shows (1C Ruling 101). The hint is a `#232323` stadium 24 dp high,
/// 52 dp from the start edge of the item (24 dp clear of the disc) and centred
/// on it, with 10 dp of padding each side, no hairline, the item's label in the
/// ramp's `label` (11 dp, 600) in text-1, and the popover shadow. It lies over
/// the page, outside the rail's body, and the body does not change for it. It
/// takes no focus, no press and no place in the reading order: the item names
/// itself ([NfNavItem.semanticLabel]), and a hint that was read too would say it
/// twice.
///
/// The hint fades in over `NfMotion.railHint` (150 ms) on the standard curve each
/// time an item takes focus, and goes at once when the item loses it, as the
/// ring does, with no cross-fade from one item to the next (1C Ruling 102). The
/// fade is the one motion Reduce Motion keeps: it is a fade, and
/// `AnimationBehavior.preserve` keeps the platform's Remove animations from
/// squeezing it into a frame. The ring, which Reduce Motion puts on whole at
/// once, is `NfFocusRing`'s own.
///
/// ## Focus stops and semantics
///
/// The rail is one `FocusGroup` called `shell.rail`, of the rail kind that is
/// entered where focus was last, and each item is a stop called `rail.<id>` at
/// its index: Up and Down walk the items and stop at the ends, and the sides are
/// left to the shell. An item's [NfNavItem.focusNode] is its stop's node; the
/// rail never disposes it, because the shell's rail focus owns the nodes.
///
/// Each item is one button that says whether it is the current one, named by its
/// label, or by its badge's name while the dot shows.
///
/// ## Performance
///
/// Nothing runs at rest. A focus move rebuilds the two items it touches, the
/// hint with the one that gains focus, and not the rail. The rail is a repaint
/// boundary, and so is the hint, so a move repaints the rail alone and the fade
/// repaints the hint alone. Every item has a fixed size, so the hint coming and
/// going lays out nothing outside its own item.
class NfTvRail extends StatelessWidget {
  /// A rail of [items], from top to bottom, with the one whose id is
  /// [currentId] marked.
  const NfTvRail({
    super.key,
    required this.items,
    required this.currentId,
    required this.onSelect,
  });

  /// The destinations, from top to bottom: the shell passes Search, Home,
  /// Explore, Library and Settings, in that order. Their ids are unique among
  /// them.
  final List<NfNavItem> items;

  /// The id of the current destination, or an id that is none of the items'
  /// when none is current.
  final String currentId;

  /// Called with the id of the item that is chosen, the current one included.
  /// The rail does not change which one is current: the shell does, and gives
  /// the new [currentId].
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final c = tokens.colors;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Padding(
        padding: EdgeInsetsDirectional.only(start: sizes.tvRailInset),
        // The group is the body's, not the room the rail is laid out in: the
        // focus engine places a group by its box.
        child: FocusGroup(
          id: 'shell.rail',
          kind: FocusGroupKind.rail,
          entry: FocusEntry.remembered,
          // The rail repaints in a layer of its own: a move of focus leaves the
          // page behind it alone.
          child: RepaintBoundary(
            child: SizedBox(
              width: sizes.tvRailWidth,
              child: DecoratedBox(
                key: _bodyKey,
                decoration: BoxDecoration(
                  color: c.surface2,
                  border: Border.all(color: c.hairline, width: sizes.hairline),
                  borderRadius: BorderRadius.circular(sizes.tvRailWidth / 2),
                ),
                child: Padding(
                  padding: EdgeInsetsDirectional.symmetric(
                    vertical: sizes.tvRailPadding,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: sizes.tvRailGap,
                    children: [
                      for (var i = 0; i < items.length; i++) _item(items[i], i),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The item [item], at place [index] in the rail.
  Widget _item(NfNavItem item, int index) {
    final current = item.id == currentId;
    return NfInteractive(
      key: ValueKey<String>('nf.item.${item.id}'),
      kind: NfInteractionKind.row,
      shape: const CircleBorder(),
      onTap: () => onSelect(item.id),
      focusNode: item.focusNode,
      stopId: _stopId(item.id),
      order: index,
      selected: current,
      semanticLabel: item.semanticLabel,
      builder: (context, state) => _face(context, state, item, current),
    );
  }

  /// The item as it looks in [state]: its disc, and beside it the hint while
  /// the item has remote or keyboard focus.
  ///
  /// The disc shows the TV look when the item has focus that is drawn, or an
  /// air mouse is over it (`NfInteractionState.tvFocus`, IX-14). The hint is for
  /// the first of those alone (1C Ruling 101).
  ///
  /// The box that holds the disc is keyed `nf.rail.<id>`: a part that the kit's
  /// tests read from both sides, which holds the disc's fill and its ring.
  Widget _face(
    BuildContext context,
    NfInteractionState state,
    NfNavItem item,
    bool current,
  ) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final c = tokens.colors;
    final tvLook = state.tvFocus;
    // The hint is the rail's focus label (IX-22): it shows for remote or
    // keyboard focus, and not for an air mouse's hover, so at most one shows
    // (1C Ruling 101). It needs the TV too: off one there is no TV look for it
    // to go with.
    final hinted = state.television && state.focused && state.focusVisible;
    // What the disc is filled with, the colour of its glyph, the colour that
    // lies behind its dot (the disc's own fill, laid on the rail), and the
    // colour of the dot itself, null for the accent. The accent vanishes on a
    // white face, so there the dot takes the glyph's colour (1C Ruling 100).
    final Color? fill;
    final Color glyph;
    final Color behind;
    final Color? dotColor;
    if (tvLook) {
      fill = state.tvFill(c);
      glyph = state.tvContent(c);
      behind = fill;
      dotColor = glyph;
    } else if (current) {
      fill = c.accentSoft;
      glyph = c.accent;
      behind = Color.alphaBlend(fill, c.surface2);
      dotColor = null;
    } else {
      fill = null;
      glyph = c.text2;
      behind = c.surface2;
      dotColor = null;
    }
    return SizedBox(
      key: ValueKey<String>('nf.rail.${item.id}'),
      width: sizes.tvRailItem,
      height: sizes.tvRailItem,
      // Its size is fixed, so the hint coming and going lays out this box and
      // nothing above it.
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          NfFocusRing(
            visible: tvLook,
            shape: const CircleBorder(),
            placement: NfRingPlacement.artwork,
            child: DecoratedBox(
              key: _surfaceKey,
              decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
              child: Center(
                child: NfNavGlyph(
                  item: item,
                  current: current,
                  size: sizes.tvRailGlyph,
                  color: glyph,
                  cutOut: behind,
                  dotColor: dotColor,
                ),
              ),
            ),
          ),
          if (hinted)
            PositionedDirectional(
              start: sizes.tvHintOffset,
              top: (sizes.tvRailItem - sizes.tvHintHeight) / 2,
              child: _Hint(
                label: item.label,
                duration: tokens.motion.railHint,
                curve: tokens.motion.standardCurve,
              ),
            ),
        ],
      ),
    );
  }
}

/// The label hint of the focused item (TVN-03, IX-22): a pill beside the disc
/// that fades in when it is built.
///
/// It exists while its item has remote or keyboard focus, and is built anew each
/// time, so each arrival fades in from nothing.
class _Hint extends StatefulWidget {
  const _Hint({
    required this.label,
    required this.duration,
    required this.curve,
  });

  /// What the hint says: the item's label.
  final String label;

  /// How long the fade takes: `NfMotion.railHint`.
  final Duration duration;

  /// The fade's curve: the standard one.
  final Curve curve;

  @override
  State<_Hint> createState() => _HintState();
}

class _HintState extends State<_Hint> with SingleTickerProviderStateMixin {
  /// 0 as the hint is built, 1 once it has faded in. Reduce Motion keeps this
  /// fade, which is all it leaves of a motion, so it runs at full length where
  /// a controller of the default behavior would run at a twentieth of it.
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    animationBehavior: AnimationBehavior.preserve,
  );

  late final Animation<double> _opacity = _controller.drive(
    CurveTween(curve: widget.curve),
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    final c = tokens.colors;
    final TextStyle style = tokens.typography.label.copyWith(color: c.text1);
    // The hint is for the eye, and the item names itself. It lies in a layer of
    // its own, so the fade repaints it and nothing else.
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: FadeTransition(
          opacity: _opacity,
          child: SizedBox(
            height: sizes.tvHintHeight,
            child: DecoratedBox(
              key: _hintKey,
              decoration: BoxDecoration(
                color: c.surface4,
                borderRadius: BorderRadius.circular(sizes.tvHintHeight / 2),
                boxShadow: tokens.elevation.popover,
              ),
              child: Padding(
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: sizes.tvHintPadding,
                ),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    softWrap: false,
                    style: style,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
