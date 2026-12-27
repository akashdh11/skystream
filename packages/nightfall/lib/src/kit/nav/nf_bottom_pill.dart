import 'dart:math' as math;
import 'dart:ui' show Color, lerpDouble;

import 'package:flutter/animation.dart' show Tween;
import 'package:flutter/foundation.dart' show ValueChanged;
import 'package:flutter/painting.dart'
    show
        AlignmentDirectional,
        Border,
        BoxDecoration,
        BoxShape,
        CircleBorder,
        EdgeInsetsDirectional;
import 'package:flutter/widgets.dart'
    show
        Align,
        BuildContext,
        Center,
        Column,
        CrossAxisAlignment,
        DecoratedBox,
        MainAxisSize,
        MediaQuery,
        Padding,
        RepaintBoundary,
        Row,
        SizedBox,
        StatelessWidget,
        TweenAnimationBuilder,
        ValueKey,
        Widget;

import '../../focus/focus_group.dart' show FocusGroup, FocusGroupKind;
import '../../overlays/nf_toast_host.dart' show NfToastClearance;
import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractive;
import '../interaction/nf_touch_target.dart' show NfTouchTarget;
import 'nf_nav_item.dart' show NfNavItem;
import 'nf_nav_pill.dart'
    show
        NfNavGlyph,
        NfPillItems,
        NfPillLook,
        NfPillSurface,
        nfNavStopId,
        nfPillInset,
        nfSearchKey;

/// The key of the box that paints the Search button's fill and hairline, which
/// the kit's test probes read (`surfaceColor`).
const ValueKey<String> _surfaceKey = ValueKey<String>('nf.surface');

/// The floating pill at the bottom of a phone held upright, with its Search
/// button beside it (KC-NAV; IX-05, IX-22).
///
/// ## Look
///
/// The pill is `#141414` with a 1 dp hairline, a stadium with no shadow: 232 ×
/// 60, its [items] 55 × 48 with 5 dp of padding inside the hairline. Each shows
/// its glyph alone, 24 dp, in `#ABABAB`; the current one is in the accent on a
/// capsule of the accent at 16 %, which slides from one item to the next over
/// 240 ms and jumps under Reduce Motion. Search is not in the pill. It is a 60
/// dp disc of its own, 8 dp after the pill, drawn the same way: `#141414` with a
/// hairline and a `#F5F5F5` glyph, in the accent on the accent at 16 % while it
/// is the current one.
///
/// The pair stands as low as the platform's own floating bars do
/// (`NfSizes.bottomLift`): 21 dp above the window's edge on iOS, and everywhere
/// else on the bottom padding of the screen, 8 dp from the edge at the least.
/// [NfBottomPill] keeps that room itself. It takes its own width and height,
/// 300 dp wide, and centres itself in the room it is given, at the bottom of it,
/// as [NfTopPill] does, so the shell puts it where it belongs and need not centre
/// it.
///
/// ## Compact
///
/// [compact] shrinks the pill to 164 × 44, its items to 39 × 36 and their
/// glyphs to 20 dp, and Search to 44 dp, over 240 ms. The shell sets it after
/// 24 dp of downward scroll and clears it on a scroll up or at the top. Under
/// Reduce Motion it jumps.
///
/// A phone and a tablet give a control a 48 dp touch target, so the 44 dp
/// Search disc lies in a box 48 dp square that takes the taps beside it, as an
/// icon button's does (1C Rulings 73 and 79). That box is taller than the pill,
/// and the row would lift the pill by half the difference; the padding below
/// the pair gives that much way, so the pill's bottom edge stays where the lift
/// puts it, through the shrink and after it (1C Ruling 95). It is wider than
/// the disc as well, and the pair gives that back: the box reaches into the
/// gap, and the gap that shows between the pill and the disc stays KC-NAV's
/// 8 dp (1C Ruling 104).
///
/// ## Items
///
/// An item with a badge shows the accent dot on its glyph and is named by the
/// badge. Every item has a tooltip, which a long press shows (and a hover
/// shows, with a pointer): the pill has no labels. Search is [search]; the
/// current item is the one whose id is [currentId], and none is current if it is
/// neither.
///
/// Each item answers to its whole slot in the pill, the pill's full height and
/// its share of the width, though it is drawn at KC-NAV's item rect inside it
/// (1C Ruling 94).
///
/// Every item, Search included, is a stop `nav.<id>` of one `FocusGroup(id:
/// 'nav', kind: tabs)` whose selected stop is the current one, so Tab lands on
/// the current destination and the arrows walk the items and then Search. The
/// items in the pill take the inset ring (IX-05); the Search disc stands alone
/// and takes the outer one.
///
/// ## Toasts
///
/// The pill owns the bottom of the window up to its top edge, and a toast keeps
/// clear of it (1C Rulings 142 and 147). The reach is read from where the pill is
/// drawn, so a pill inside a `SafeArea` counts the inset that the area takes, and
/// it is the pill's top edge as it will stand, so a toast moves with the pill as
/// it shrinks and grows. A pill that is not onstage, under a page that covers it,
/// keeps no clearance.
///
/// ## What stands over it
///
/// [above] is a bar of the page's owner over the pair, the pill's gap from it and
/// centred as the pair is: what plays on another device, say. It goes down and up
/// with the pill as that shrinks and grows, and toasts keep clear of it too. It is
/// no item of the pill: it brings its own group, and the arrows go up to it.
class NfBottomPill extends StatelessWidget {
  /// A pill of [items] and a Search button, with the item [currentId] marked.
  const NfBottomPill({
    super.key,
    required this.items,
    required this.currentId,
    required this.onSelect,
    required this.search,
    this.compact = false,
    this.above,
  });

  /// The destinations in the pill, from start to end. Search is not one.
  final List<NfNavItem> items;

  /// The id of the current destination, one of [items] or [search].
  final String currentId;

  /// Called with the id of the item that is chosen, the current one included.
  final ValueChanged<String> onSelect;

  /// The Search button, which lies beside the pill and not in it.
  final NfNavItem search;

  /// Whether the pill is shrunk, as the page scrolls down.
  final bool compact;

  /// A bar that stands over the pair, or null.
  final Widget? above;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final motion = tokens.motion;
    final lift = tokens.sizes.bottomLift(MediaQuery.paddingOf(context).bottom);
    // The height that the pill is moving to, which a toast keeps clear of.
    final rest =
        (compact ? tokens.sizes.bottomPillCompact : tokens.sizes.bottomPill)
            .height;
    // Shrink-wrapped, and at the bottom and in the middle of what it is given:
    // under a tight width it lies centred, not at the start.
    return Align(
      alignment: AlignmentDirectional.bottomCenter,
      widthFactor: 1,
      heightFactor: 1,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (above case final above?)
            Padding(
              padding: EdgeInsetsDirectional.only(
                bottom: tokens.sizes.bottomGap,
              ),
              child: NfToastClearance.drawnBottom(child: above),
            ),
          FocusGroup(
            // The same pair as a bar comes over it or goes.
            key: const ValueKey<String>('nf.pair'),
            id: 'nav',
            kind: FocusGroupKind.tabs,
            selectedStopId: nfNavStopId(currentId),
            // The pill repaints as it shrinks and as its capsule slides: that is
            // all of this layer, and the page behind it is left alone.
            child: RepaintBoundary(
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(end: compact ? 1 : 0),
                duration: NfMotion.reduced(context)
                    ? Duration.zero
                    : motion.standard,
                curve: motion.standardCurve,
                builder: (context, shrunk, _) =>
                    _pair(context, shrunk, lift, rest),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The pill and Search, [shrunk] of the way from 0 (full size) to 1 (compact),
  /// [lift] above the bottom of the room, and the pill [rest] high once it has
  /// got there.
  Widget _pair(BuildContext context, double shrunk, double lift, double rest) {
    final tokens = context.nf;
    final sizes = tokens.sizes;
    double between(double full, double compact) =>
        lerpDouble(full, compact, shrunk)!;
    final pillWidth = between(
      sizes.bottomPill.width,
      sizes.bottomPillCompact.width,
    );
    final pillHeight = between(
      sizes.bottomPill.height,
      sizes.bottomPillCompact.height,
    );
    final itemHeight = between(
      sizes.bottomItem.height,
      sizes.bottomItemCompact,
    );
    final glyph = between(sizes.bottomGlyph, sizes.bottomGlyphCompact);
    final inset = nfPillInset(pillHeight: pillHeight, itemHeight: itemHeight);
    final searchSize = between(sizes.searchButton, sizes.searchButtonCompact);
    // The box that Search lies in, where it has a touch target: the row centres
    // it beside the pill, and a box taller than the pill would lift the pill by
    // half the difference. The padding below gives that much way.
    final searchBox = NfTouchTarget.applies(tokens, searchSize)
        ? math.max(searchSize, sizes.touchTarget)
        : searchSize;
    final lowered = math.max(0.0, searchBox - pillHeight) / 2;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        bottom: math.max(0.0, lift - lowered),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // The pill owns the bottom of the window up to its top edge, where it
          // is drawn and where it will stand once it has shrunk or grown: a
          // toast keeps clear of it, and moves with it over the same 240 ms
          // (1C Rulings 142 and 147). Where the pill is drawn takes in the safe
          // inset, which a `SafeArea` above it may have taken from the media.
          NfToastClearance.drawnBottom(
            restHeight: rest,
            child: NfPillSurface(
              width: pillWidth,
              height: pillHeight,
              child: NfPillItems(
                items: items,
                currentId: currentId,
                onSelect: onSelect,
                look: NfPillLook(
                  // The items share the pill's width: 55 dp each of 220, and 39
                  // of 156 when it is compact.
                  itemWidth: items.isEmpty
                      ? 0
                      : (pillWidth - 2 * inset) / items.length,
                  itemHeight: itemHeight,
                  glyph: glyph,
                  gap: 0,
                  inset: inset,
                ),
              ),
            ),
          ),
          // The gap that shows is the board's 8 dp: the box round a disc smaller
          // than the touch target reaches into it (1C Ruling 104).
          SizedBox(
            width: math.max(
              0.0,
              sizes.bottomGap - (searchBox - searchSize) / 2,
            ),
          ),
          _SearchButton(
            item: search,
            current: search.id == currentId,
            index: items.length,
            size: searchSize,
            glyph: glyph,
            onSelect: onSelect,
          ),
        ],
      ),
    );
  }
}

/// The Search disc beside the pill (KC-NAV): a button of its own, the pill's
/// surface in a circle, in the touch target of the device where it has one.
class _SearchButton extends StatelessWidget {
  const _SearchButton({
    required this.item,
    required this.current,
    required this.index,
    required this.size,
    required this.glyph,
    required this.onSelect,
  });

  final NfNavItem item;
  final bool current;

  /// The disc's place in the group, after the pill's items.
  final int index;

  /// How big the disc is.
  final double size;

  /// How big its glyph is.
  final double glyph;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final c = tokens.colors;
    // The current disc is the accent at 16 % over the pill's surface.
    final fill = current
        ? Color.alphaBlend(c.accentSoft, c.surface2)
        : c.surface2;
    final disc = DecoratedBox(
      key: _surfaceKey,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: Border.all(color: c.hairline, width: tokens.sizes.hairline),
      ),
      child: Center(
        child: NfNavGlyph(
          item: item,
          current: current,
          size: glyph,
          color: current ? c.accent : c.text1,
          cutOut: fill,
        ),
      ),
    );
    // The disc in the middle of a 48 dp box where it is smaller and the device
    // has a touch target, and on its own elsewhere (1C Ruling 95).
    final face = NfTouchTarget.wrap(
      tokens,
      height: size,
      width: size,
      surface: disc,
    );
    return NfInteractive(
      key: nfSearchKey,
      kind: NfInteractionKind.control,
      // The ink and the ring follow the disc inside its box.
      shape: NfTouchTarget.shape(
        tokens,
        const CircleBorder(),
        size,
        width: size,
      ),
      onTap: () => onSelect(item.id),
      focusNode: item.focusNode,
      stopId: nfNavStopId(item.id),
      order: index,
      selected: current,
      tooltip: item.label,
      semanticLabel: item.semanticLabel,
      builder: (_, _) => face,
    );
  }
}
