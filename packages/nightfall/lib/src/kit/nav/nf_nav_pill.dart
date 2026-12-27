import 'dart:ui' show Color;

import 'package:flutter/animation.dart'
    show Animation, AnimationController, CurveTween;
import 'package:flutter/foundation.dart' show ValueChanged, immutable;
import 'package:flutter/painting.dart'
    show
        Border,
        BorderRadius,
        BoxDecoration,
        EdgeInsetsDirectional,
        StadiumBorder;
import 'package:flutter/widgets.dart'
    show
        Align,
        BuildContext,
        Center,
        Clip,
        DecoratedBox,
        Directionality,
        ExcludeSemantics,
        Icon,
        IconTheme,
        MainAxisSize,
        MediaQuery,
        Padding,
        PositionedDirectional,
        Row,
        SingleTickerProviderStateMixin,
        SizedBox,
        Stack,
        State,
        StatefulWidget,
        StatelessWidget,
        Text,
        ValueKey,
        Widget;

import '../../tokens/nf_motion.dart' show NfMotion;
import '../../tokens/nf_sizes.dart' show NfSizes;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_type.dart' show lineStrut;
import '../controls/nf_badge_dot.dart' show NfBadgeDot;
import '../controls/nf_inset_border.dart' show NfInsetBorder;
import '../interaction/nf_interactive.dart'
    show NfInteractionKind, NfInteractive;
import '../text/nf_label_width.dart' show nfLabelWidthOf;
import 'nf_nav_item.dart' show NfNavItem;
import 'nf_nav_row.dart' show NfNavRow, NfNavSlot;

// What the bottom and the top pills share (KC-NAV). Internal to the kit's
// navigation: the barrel does not export any of it.

/// The key of a pill's surface, which tests read for its size, its fill and its
/// hairline.
const ValueKey<String> _pillKey = ValueKey<String>('nf.pill');

/// The key of the Search item, in the bottom pill's own button and in a top
/// pill's.
const ValueKey<String> nfSearchKey = ValueKey<String>('nf.search');

/// How far a badge's dot hangs above its item's glyph (KC-NAV): 2 dp.
const double _dotRise = -2;

/// How far a badge's dot hangs past the end of its item's glyph (KC-NAV): 3 dp.
const double _dotReach = -3;

/// The stop id of the item called [id] in a pill: the stop's name in the pill's
/// one `FocusGroup`.
String nfNavStopId(String id) => 'nav.$id';

/// The room between a pill's edge and its items, hairline included: the pill is
/// as high as its items and this twice (KC-NAV, the pill's padding of 5 dp with
/// its 1 dp hairline, `NfSizes.hairline`).
double nfPillInset({required double pillHeight, required double itemHeight}) =>
    (pillHeight - itemHeight) / 2;

/// The look of a pill's items: how big each is and how it draws.
@immutable
class NfPillLook {
  /// Items [itemHeight] high that draw their glyph [glyph] across, [gap] apart,
  /// [inset] in from the pill's edge.
  const NfPillLook({
    required this.itemWidth,
    required this.itemHeight,
    required this.glyph,
    required this.gap,
    required this.inset,
    this.labelled = false,
  });

  /// How wide an item is, or null for one that is as wide as its label asks.
  final double? itemWidth;

  /// How high an item is.
  final double itemHeight;

  /// The size of an item's glyph.
  final double glyph;

  /// The space between two items.
  final double gap;

  /// The room between the pill's edge and its items, hairline included: above
  /// and below them, and before the first and after the last (`nfPillInset`).
  final double inset;

  /// Whether an item says its label beside its glyph. One that does not shows
  /// the label as a tooltip.
  final bool labelled;
}

/// A pill's surface: `#141414` in a stadium with a 1 dp hairline, never a shadow
/// (KC-NAV). It is [height] high and [width] wide, or as wide as its items if
/// that is null.
///
/// Its [child] is the whole of it, under the hairline and the padding: the slots
/// of its items lie edge to edge from one end to the other (1C Ruling 94), and
/// each item lies in from the edge by what the pill keeps round it.
class NfPillSurface extends StatelessWidget {
  /// A pill round [child].
  const NfPillSurface({
    super.key,
    this.width,
    required this.height,
    required this.child,
  });

  /// How wide the pill is, or null for as wide as [child].
  final double? width;

  /// How high the pill is.
  final double height;

  /// The pill's items.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final c = tokens.colors;
    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        key: _pillKey,
        decoration: BoxDecoration(
          color: c.surface2,
          border: Border.all(color: c.hairline, width: tokens.sizes.hairline),
          borderRadius: BorderRadius.circular(height / 2),
        ),
        child: child,
      ),
    );
  }
}

/// The glyph of an item with its badge's dot, if it has one (KC-NAV): the dot
/// hangs off the top and the end of the glyph, 2 dp above it and 3 dp past it,
/// cut out of whatever lies behind in [cutOut]. It is the accent, or [dotColor]
/// where the glyph is on a white TV face (1C Ruling 100).
///
/// The dot is for the eye; the item names itself (`NfNavItem.semanticLabel`).
class NfNavGlyph extends StatelessWidget {
  /// The glyph of [item], drawn [size] across in [color].
  const NfNavGlyph({
    super.key,
    required this.item,
    required this.current,
    required this.size,
    required this.color,
    required this.cutOut,
    this.dotColor,
  });

  /// The item to draw.
  final NfNavItem item;

  /// Whether the item is the current one, which draws its selected glyph.
  final bool current;

  /// The size of the glyph.
  final double size;

  /// The colour of the glyph.
  final Color color;

  /// The colour of what the dot sits on.
  final Color cutOut;

  /// The colour of the dot, or null for the accent: the content colour of a
  /// white TV face, black, where the glyph is on one.
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    final glyph = Icon(
      item.glyph(current: current),
      size: size,
      color: color,
    );
    if (item.badge == null) return glyph;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        glyph,
        PositionedDirectional(
          top: _dotRise,
          end: _dotReach,
          child: NfBadgeDot(
            key: ValueKey<String>('nf.badge.${item.id}'),
            cutOut: cutOut,
            color: dotColor,
          ),
        ),
      ],
    );
  }
}

/// The items of a pill, with the current item's capsule behind them (KC-NAV;
/// IX-05, IX-22).
///
/// Each item is an `NfInteractive` of the row kind, so a keyboard rings it
/// inside its edge, and a stop `nav.<id>` of the pill's one `FocusGroup`. The
/// current item is drawn in the accent on a capsule of the accent at 16 %, and
/// the others in text-2. A [trailing] item, the Search of a top pill, lies after
/// a hairline.
///
/// ## Slots
///
/// What an item answers to, a tap, the focus and a screen reader, is its slot
/// (1C Ruling 94): the pill's full height and the item's share of its width. The
/// slots lie edge to edge, so no point inside the pill is in none. The pill's
/// padding is split between the first and last slots and the pill's end, and the
/// gap between two items between the two. Between the last of the items and the
/// [trailing] one lies the hairline, 6 dp from each whatever the gap is. The two
/// slots split that room, and the hairline is drawn by the slot of the trailing
/// item, on the line where the two slots meet.
///
/// An item lies inside its slot at KC-NAV's item rect, and its ink, its hover
/// layer and its inset ring follow it there, through a directional
/// `NfInsetBorder`. The capsule lies there too.
///
/// The capsule slides from one item to the next over `NfMotion.standard`
/// (`NfNavRow`). Under Reduce Motion it jumps.
class NfPillItems extends StatefulWidget {
  /// The [items] of a pill, [currentId] marked, drawn as [look] says.
  const NfPillItems({
    super.key,
    required this.items,
    this.trailing,
    required this.currentId,
    required this.onSelect,
    required this.look,
  });

  /// The items, from start to end.
  final List<NfNavItem> items;

  /// An item after the others, set off by a hairline, or null for none.
  final NfNavItem? trailing;

  /// The id of the current item.
  final String currentId;

  /// Called with an item's id when it is chosen.
  final ValueChanged<String> onSelect;

  /// How the items look.
  final NfPillLook look;

  /// How wide the row of [items], and [trailing] after them, lies as a pill
  /// draws them in [look] in [context]: each item's slot, which is its face
  /// and the room the pill keeps round it, from end to end, as [NfPillItems]
  /// lays them out. A pill as wide as its items is as wide as this
  /// (`NfTopPill.widthOf`; plan 3E, Ruling 3E-43(a)).
  static double widthOf(
    BuildContext context, {
    required List<NfNavItem> items,
    NfNavItem? trailing,
    required NfPillLook look,
  }) {
    final sizes = context.nf.sizes;
    final count = items.length + (trailing == null ? 0 : 1);
    var width = 0.0;
    for (var index = 0; index < count; index++) {
      final inset = _insetOf(
        look,
        sizes,
        index: index,
        count: count,
        trailing: trailing != null,
      );
      final item = index < items.length ? items[index] : trailing!;
      // As the slot's padding lays out its face: the two sides, then the
      // face; and the row adds the slots up from the start.
      width += inset.horizontal + _PillItem.faceWidthOf(context, item, look);
    }
    return width;
  }

  /// How far the node at [index] of [count] lies in from the ends of its slot
  /// in a pill drawn in [look] with [sizes]: the pill's inset before the first
  /// and after the last, and half of what lies between two items on the side
  /// of each, which is a gap, or before a [trailing] item its hairline and the
  /// room round that. Above and below the item lies the pill's inset as well.
  static EdgeInsetsDirectional _insetOf(
    NfPillLook look,
    NfSizes sizes, {
    required int index,
    required int count,
    required bool trailing,
  }) {
    // What lies between the node at [at] and the next one.
    double between(int at) =>
        trailing && at == count - 2 ? _Separator.span(sizes) : look.gap;
    return EdgeInsetsDirectional.fromSTEB(
      index == 0 ? look.inset : between(index - 1) / 2,
      look.inset,
      index == count - 1 ? look.inset : between(index) / 2,
      look.inset,
    );
  }

  @override
  State<NfPillItems> createState() => _NfPillItemsState();
}

class _NfPillItemsState extends State<NfPillItems>
    with SingleTickerProviderStateMixin {
  /// How far the capsule has come: 0 where it was, 1 where it belongs. At rest
  /// it is 1, and it is asked for no frame.
  late final AnimationController _slide = AnimationController(
    vsync: this,
    value: 1,
  );

  Animation<double>? _eased;

  /// The index among the nodes of the item [id], or null if the pill has none
  /// like it. The nodes are the items, then the trailing one.
  static int? _nodeIndex(NfPillItems pill, String id) {
    for (var i = 0; i < pill.items.length; i++) {
      if (pill.items[i].id == id) return i;
    }
    return pill.trailing?.id == id ? pill.items.length : null;
  }

  @override
  void didUpdateWidget(NfPillItems oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentId == widget.currentId) return;
    // A capsule that comes from nowhere, or goes nowhere, does not slide.
    if (_nodeIndex(oldWidget, oldWidget.currentId) == null ||
        _nodeIndex(widget, widget.currentId) == null) {
      return;
    }
    if (NfMotion.reduced(context)) {
      _slide.value = 1;
    } else {
      _slide
        ..duration = context.nf.motion.standard
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  /// How far the item at [index] of [count] lies in from the ends of its slot
  /// (`NfPillItems._insetOf`, which [NfPillItems.widthOf] reads too).
  EdgeInsetsDirectional _slotInset(int index, int count) =>
      NfPillItems._insetOf(
        widget.look,
        context.nf.sizes,
        index: index,
        count: count,
        trailing: widget.trailing != null,
      );

  /// The node of the item at [index] of [count]: the items, then the trailing
  /// one.
  Widget _node(int index, int count) {
    final items = widget.items;
    final inItems = index < items.length;
    final item = inItems ? items[index] : widget.trailing!;
    final inset = _slotInset(index, count);
    return NfNavSlot(
      key: inItems ? ValueKey<String>('nf.item.${item.id}') : nfSearchKey,
      inset: inset,
      child: _PillItem(
        item: item,
        current: item.id == widget.currentId,
        index: index,
        look: widget.look,
        inset: inset,
        // The hairline is drawn by the slot that follows the items.
        separated: !inItems && index > 0,
        onSelect: widget.onSelect,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final look = widget.look;
    final count = widget.items.length + (widget.trailing == null ? 0 : 1);
    final selected = _nodeIndex(widget, widget.currentId);
    final Widget capsule = selected == null
        ? const SizedBox.shrink()
        : DecoratedBox(
            key: ValueKey<String>('nf.capsule.${widget.currentId}'),
            decoration: BoxDecoration(
              color: tokens.colors.accentSoft,
              borderRadius: BorderRadius.circular(look.itemHeight / 2),
            ),
          );
    return NfNavRow(
      textDirection: Directionality.of(context),
      // The slots lie edge to edge: the room between the items is theirs.
      gap: 0,
      selected: selected,
      slide: _eased ??= _slide.drive(
        CurveTween(curve: tokens.motion.standardCurve),
      ),
      capsule: capsule,
      nodes: [for (var i = 0; i < count; i++) _node(i, count)],
    );
  }
}

/// The hairline between a top pill's items and its Search (KC-NAV):
/// `NfSizes.hairline` wide, 1 dp, and 24 dp high, 6 dp from the item at each
/// side: the board's margin of 4 and its gap of 2.
class _Separator extends StatelessWidget {
  const _Separator();

  static const double length = 24;
  static const double margin = 6;

  /// What it takes between two items, margins included, with [sizes]'s
  /// hairline.
  static double span(NfSizes sizes) => sizes.hairline + 2 * margin;

  @override
  Widget build(BuildContext context) => SizedBox(
    key: const ValueKey<String>('nf.separator'),
    width: context.nf.sizes.hairline,
    height: length,
    child: DecoratedBox(
      decoration: BoxDecoration(color: context.nf.colors.hairline),
    ),
  );
}

/// One item of a pill (KC-NAV): a glyph, and beside it its label in a labelled
/// pill, in its slot.
class _PillItem extends StatelessWidget {
  const _PillItem({
    required this.item,
    required this.current,
    required this.index,
    required this.look,
    required this.inset,
    required this.separated,
    required this.onSelect,
  });

  final NfNavItem item;
  final bool current;

  /// The item's place in its group, for the focus engine.
  final int index;
  final NfPillLook look;

  /// How far the item lies in from the edges of its slot.
  final EdgeInsetsDirectional inset;

  /// Whether the hairline that sets the item off from the ones before it is
  /// drawn in its slot.
  final bool separated;
  final ValueChanged<String> onSelect;

  /// How wide the face of [item] lies in [look] in [context], as [build] lays
  /// it out: the look's item width, a square's; or in a labelled pill its
  /// padding, its glyph, the gap and its label on one line, the label
  /// measured as its `Text` sets it there (`nfLabelWidthOf`).
  static double faceWidthOf(
    BuildContext context,
    NfNavItem item,
    NfPillLook look,
  ) {
    final width = look.itemWidth;
    if (width != null) return width;
    final tokens = context.nf;
    final sizes = tokens.sizes;
    // An `Icon` is a box of its size, which grows with the text scale where
    // the icon theme says so.
    final glyph = IconTheme.of(context).applyTextScaling ?? false
        ? MediaQuery.textScalerOf(context).scale(look.glyph)
        : look.glyph;
    final label = nfLabelWidthOf(context, item.label, tokens.typography.label);
    // As the face lays itself out: its padding's two sides, then its row,
    // which adds its children up from the start.
    return (sizes.topItemPaddingStart + sizes.topItemPaddingEnd) +
        (glyph + sizes.topLabelGap + label);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final c = tokens.colors;
    final sizes = tokens.sizes;
    final color = current ? c.accent : c.text2;
    final glyph = NfNavGlyph(
      item: item,
      current: current,
      size: look.glyph,
      color: color,
      // The dot sits on the pill, or on the capsule over it for the current item.
      cutOut: current ? Color.alphaBlend(c.accentSoft, c.surface2) : c.surface2,
    );
    final faceKey = ValueKey<String>('nf.face.${item.id}');
    // The face does not depend on the item's state: the layer, the ripple and
    // the ring are the ink's, above it. Built once, a hover or a press rebuilds
    // the control and not this.
    final Widget face = look.labelled
        ? SizedBox(
            key: faceKey,
            height: look.itemHeight,
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                start: sizes.topItemPaddingStart,
                end: sizes.topItemPaddingEnd,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  glyph,
                  SizedBox(width: sizes.topLabelGap),
                  // The item is named by its semantic label.
                  ExcludeSemantics(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      softWrap: false,
                      style: tokens.typography.label.copyWith(color: color),
                      strutStyle: lineStrut(tokens.typography.label),
                    ),
                  ),
                ],
              ),
            ),
          )
        : SizedBox(
            key: faceKey,
            width: look.itemWidth,
            height: look.itemHeight,
            child: Center(child: glyph),
          );
    // The item in its slot, which the control covers whole.
    Widget slot = Padding(padding: inset, child: face);
    if (separated) {
      // The hairline lies on the line where the slot begins: half of it is in
      // the slot of the item before, which is clear there.
      slot = Stack(
        clipBehavior: Clip.none,
        children: [
          slot,
          PositionedDirectional(
            start: -context.nf.sizes.hairline / 2,
            top: 0,
            bottom: 0,
            child: const Align(widthFactor: 1, child: _Separator()),
          ),
        ],
      );
    }
    return NfInteractive(
      kind: NfInteractionKind.row,
      // The ink, the layer and the ring follow the item inside its slot.
      shape: NfInsetBorder.directional(const StadiumBorder(), inset),
      onTap: () => onSelect(item.id),
      focusNode: item.focusNode,
      stopId: nfNavStopId(item.id),
      order: index,
      selected: current,
      // A pill with no labels names its items by tooltip: on hover, on
      // keyboard focus and, on a phone, on a long press (IX-22).
      tooltip: look.labelled ? null : item.label,
      semanticLabel: item.semanticLabel,
      builder: (_, _) => slot,
    );
  }
}
