import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueChanged, internal;
import 'package:flutter/widgets.dart'
    show Align, Alignment, BuildContext, StatelessWidget, Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../focus/focus_group.dart' show FocusGroup, FocusGroupKind;
import '../../tokens/nf_tokens.dart' show NfContext, NfTokens;
import 'nf_nav_item.dart' show NfNavItem;
import 'nf_nav_pill.dart'
    show NfPillItems, NfPillLook, NfPillSurface, nfNavStopId, nfPillInset;
import 'nf_pill_away.dart' show NfPillAway;

/// The space between two items of a top pill (KC-NAV): 2 dp, and more for a
/// finger (`NfTopPill._gapOf`). The items of the bottom pill are flush.
const double _itemGap = 2;

/// How a top pill is drawn (KC-NAV).
enum NfTopPillStyle {
  /// The icon pill of a tablet and a window under 1200 dp: 52 dp high, its items
  /// 40 dp across with a 22 dp glyph, and a tooltip for each. On a tablet they
  /// lie 8 dp apart, so that a finger has 48 dp for each, and in a window 2.
  icon,

  /// The labelled pill of a large window: 56 dp high, its items 44 dp high with
  /// a 20 dp glyph and the label beside it, in 14/600 where the ramp says so.
  /// The labels name the items, so it has no tooltips.
  labelled,

  /// The icon pill of a phone on its side (a window under 480 dp high), which
  /// hides as the page scrolls down and comes back as it scrolls up. It is the
  /// [icon] pill in every other way, and its tooltips follow a long press.
  landscape,
}

/// The pill at the top of a tablet, a desktop window or a phone on its side,
/// with Search inside it (KC-NAV; IX-05, IX-22).
///
/// ## Look
///
/// The pill is `#141414` with a 1 dp hairline, a stadium with no shadow, as high
/// as [style] says and as wide as its items, 5 dp of padding inside the
/// hairline. Its [items] lie from start to end, 2 dp apart, or 8 where a finger
/// needs it, then a hairline 24 dp high and 6 dp from the item at each side,
/// then Search. The current item is in the
/// accent on a capsule of the accent at 16 %, which slides from one item to the
/// next over 240 ms and jumps under Reduce Motion; the others are in `#ABABAB`.
///
/// The pill is as big as its items and no more. Given room it lies in the
/// middle of it, and the shell puts it where it belongs, in the middle of its
/// header.
///
/// ## Hiding
///
/// [hidden] takes the pill out of the way: it slides up and fades over 240 ms,
/// and comes back the same way. Under Reduce Motion it only fades. A hidden pill
/// takes no tap, no focus and no screen reader: it is gone, not just clear.
///
/// ## Items
///
/// An item with a badge shows the accent dot on its glyph and is named by the
/// badge. A pill with no labels, [NfTopPillStyle.icon] and [NfTopPillStyle.landscape],
/// gives each item a tooltip: it shows 500 ms into a pointer's hover, at once on
/// keyboard focus, and on a long press on a phone.
///
/// Every item, Search included, is a stop `nav.<id>` of one `FocusGroup(id:
/// 'nav', kind: tabs)` whose selected stop is the current one, so Tab lands on
/// the current destination once and the arrows walk the items. Each takes the
/// inset ring (IX-05).
///
/// Each item answers to its whole slot in the pill, to a tap, to the focus and
/// to a screen reader: the pill's full height and its share of the width, with
/// the padding, the gaps and the hairline split between neighbours, so that no
/// tap inside the pill misses. The item is drawn at KC-NAV's item rect inside its
/// slot, and its ink, its hover layer, its ring and the capsule follow it
/// there (1C Ruling 94).
class NfTopPill extends StatelessWidget {
  /// A pill of [items] and Search, with the item [currentId] marked.
  const NfTopPill({
    super.key,
    required this.items,
    required this.currentId,
    required this.onSelect,
    required this.search,
    this.style = NfTopPillStyle.icon,
    this.hidden = false,
  });

  /// The destinations, from start to end. Search is not one.
  final List<NfNavItem> items;

  /// The id of the current destination, one of [items] or [search].
  final String currentId;

  /// Called with the id of the item that is chosen, the current one included.
  final ValueChanged<String> onSelect;

  /// The Search item, which lies last, after a hairline.
  final NfNavItem search;

  /// How the pill is drawn.
  final NfTopPillStyle style;

  /// Whether the pill is out of the way.
  final bool hidden;

  /// How wide a pill of [items] and [search], drawn in [style], lies in
  /// [context]: the width it lays out to for them, given the room, as its
  /// build lays them out (plan 3E, Ruling 3E-43(a)). A page that keeps clear
  /// of the pill reads it before the pill is laid out, as Home's header does
  /// in phone landscape.
  ///
  /// An icon pill's items are squares, so only their number counts. A
  /// labelled pill's are as wide as their labels, measured as the pill's
  /// `Text` sets them in [context]: at its text scale, with its default text
  /// style, bold text and spacing overrides. So it makes [context] depend on
  /// those and on the theme.
  static double widthOf(
    BuildContext context, {
    required List<NfNavItem> items,
    required NfNavItem search,
    NfTopPillStyle style = NfTopPillStyle.icon,
  }) => NfPillItems.widthOf(
    context,
    items: items,
    trailing: search,
    look: lookOf(context.nf, style),
  );

  /// How high a pill of [style] is with [tokens]: KC-NAV's 52 dp for an icon
  /// pill, 56 for a labelled one. A page's pill beside it is as high
  /// (`NfPagePill`).
  static double heightOf(NfTokens tokens, NfTopPillStyle style) =>
      style == NfTopPillStyle.labelled
      ? tokens.sizes.topPillLabelled
      : tokens.sizes.topPillIcon;

  /// The space between two items [itemWidth] wide with [tokens]. On a phone and
  /// a tablet it is as much as an item's slot needs to be a touch target, 48 dp,
  /// since the slots lie edge to edge and none can reach past its own: 8 dp
  /// round an icon item. An item as wide as its label, or null, is wide enough,
  /// and a mouse and a remote need no more than KC-NAV's 2 (plan 7C).
  static double _gapOf(NfTokens tokens, double? itemWidth) =>
      switch (tokens.device) {
        DeviceClass.phone || DeviceClass.tablet when itemWidth != null =>
          math.max(_itemGap, tokens.sizes.touchTarget - itemWidth),
        _ => _itemGap,
      };

  /// The look of a pill's items in [style] with [tokens] (KC-NAV): an icon
  /// item a square with its glyph, a labelled one as wide as its label, apart by
  /// [_gapOf], in from the pill's edge by what its height keeps round them. With
  /// [squares] it is a labelled one's too: the actions of a page's pill
  /// (`NfPagePill`).
  @internal
  static NfPillLook lookOf(
    NfTokens tokens,
    NfTopPillStyle style, {
    bool squares = false,
  }) {
    final sizes = tokens.sizes;
    final labelled = style == NfTopPillStyle.labelled;
    final itemHeight = labelled ? sizes.topItemLabelled : sizes.topItemIcon;
    // An icon item is a square, a labelled one as wide as its label.
    final itemWidth = labelled && !squares ? null : itemHeight;
    return NfPillLook(
      itemWidth: itemWidth,
      itemHeight: itemHeight,
      glyph: labelled ? sizes.topGlyphLabelled : sizes.topGlyphIcon,
      gap: _gapOf(tokens, itemWidth),
      inset: nfPillInset(
        pillHeight: heightOf(tokens, style),
        itemHeight: itemHeight,
      ),
      labelled: labelled && !squares,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    return Align(
      widthFactor: 1,
      heightFactor: 1,
      alignment: Alignment.center,
      child: NfPillAway(
        hidden: hidden,
        child: FocusGroup(
          id: 'nav',
          kind: FocusGroupKind.tabs,
          selectedStopId: nfNavStopId(currentId),
          child: NfPillSurface(
            height: heightOf(tokens, style),
            child: NfPillItems(
              items: items,
              trailing: search,
              currentId: currentId,
              onSelect: onSelect,
              look: lookOf(tokens, style),
            ),
          ),
        ),
      ),
    );
  }
}
