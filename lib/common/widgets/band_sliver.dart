import 'dart:math' as math;

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/rendering.dart'
    show
        Axis,
        RenderSliverSingleBoxAdapter,
        RenderSliverToBoxAdapter,
        RenderViewport,
        SemanticsConfiguration,
        SliverGeometry,
        SliverHitTestResult;
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfArtGround,
        NfContext,
        NfHero,
        NfOverArt,
        NfRail,
        NfRailEndKind;

/// How far the rows of a page start over its hero, on the layout of [context]:
/// by the gap above the first row, which holds nothing, over the hero's foot,
/// which is black. So the first row's title stands as near to the hero as on
/// the boards, and more of its cards is in view, which counts most on a phone
/// held sideways (plan 3S, decision 1). 0 on a TV, whose hero is a card of its
/// own with the whole gap under it.
double heroFootOf(BuildContext context) {
  final tokens = context.nf;
  return tokens.device == DeviceClass.tv ? 0 : tokens.spacing.rowGap;
}

/// How much of a hero's end on the layout of [context] leaves its taps to the
/// first row under it: as far as the tap target of the row's heading reaches
/// up into the gap that the hero's foot lies over (`NfRail.reachOf`; plan 3I,
/// decision 17). A tap a little above the heading opens the row then, and not the
/// hero's title. The hero holds nothing there but its black foot.
double heroFootFreeOf(BuildContext context) =>
    NfRail.reachOf(context, end: NfRailEndKind.page, gap: heroFootOf(context));

/// A sliver of one box, [overlap] of whose end lies over the next sliver: that
/// one starts [overlap] before the box ends, or where the box starts when the
/// box is no longer than that ([double.infinity] for any box). The box paints
/// over what comes after it and takes its hits first, as a viewport paints and
/// hits its first slivers on top; hits that miss the box's controls fall
/// through to what lies under it, and so do all in the last [free] of it. With
/// no [overlap] it is a [SliverToBoxAdapter].
///
/// Home's header lies whole over the hero with it, and the hero's foot over
/// the first row's gap ([heroFootOf]) on Home and Explore.
class BandSliver extends SingleChildRenderObjectWidget {
  /// The box [child], [overlap] of its end over the next sliver, and the last
  /// [free] of that taking no hits.
  const BandSliver({
    super.key,
    required this.overlap,
    this.free = 0,
    required Widget super.child,
  }) : assert(overlap >= 0, 'an overlap is a length'),
       assert(free >= 0 && free <= overlap, 'a part of the overlap');

  /// How much of the box's end lies over the next sliver, at most all of it.
  final double overlap;

  /// How much of the box's end takes no hits, though it is drawn over what lies
  /// under it: a part of the [overlap], or 0, the default.
  final double free;

  @override
  RenderBandSliver createRenderObject(BuildContext context) =>
      RenderBandSliver(overlap: overlap, free: free);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderBandSliver renderObject,
  ) => renderObject
    ..overlap = overlap
    ..free = free;
}

/// The render object of a [BandSliver].
class RenderBandSliver extends RenderSliverToBoxAdapter {
  /// A box whose end lies [overlap] over the next sliver, and takes no hits in
  /// the last [free] of it.
  RenderBandSliver({required double overlap, required this.free})
    : _overlap = overlap;

  double _overlap;

  /// See [BandSliver.overlap].
  set overlap(double value) {
    if (value == _overlap) return;
    _overlap = value;
    markNeedsLayout();
  }

  /// See [BandSliver.free]. It is read as a hit is tested.
  double free;

  /// How long the box is along the scroll.
  double _extentOf(RenderBox child) => switch (constraints.axis) {
    Axis.horizontal => child.size.width,
    Axis.vertical => child.size.height,
  };

  @override
  bool hitTestChildren(
    SliverHitTestResult result, {
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) {
    final child = this.child;
    if (child != null &&
        free > 0 &&
        mainAxisPosition - childMainAxisPosition(child) >=
            _extentOf(child) - free) {
      return false;
    }
    return super.hitTestChildren(
      result,
      mainAxisPosition: mainAxisPosition,
      crossAxisPosition: crossAxisPosition,
    );
  }

  @override
  void performLayout() {
    super.performLayout();
    final child = this.child;
    if (_overlap == 0 || child == null) return;
    final constraints = this.constraints;
    final extent = _extentOf(child);
    // The room the box takes in the scroll; it paints and is hit whole.
    final kept = math.max(0.0, extent - _overlap);
    final whole = geometry!;
    geometry = SliverGeometry(
      scrollExtent: kept,
      paintExtent: whole.paintExtent,
      maxPaintExtent: whole.maxPaintExtent,
      layoutExtent: calculatePaintOffset(constraints, from: 0, to: kept),
      hitTestExtent: whole.hitTestExtent,
      hasVisualOverflow: whole.hasVisualOverflow,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: kept),
    );
  }
}

/// Whether a header that reaches [extent] down the window of [context] may stay
/// there as the page scrolls ([PinnedBandSliver]): when it leaves the page three
/// quarters of the window's height at the least.
bool bandMayStay(BuildContext context, double extent) =>
    extent <= MediaQuery.sizeOf(context).height / 4;

/// How far the page of [context] scrolls until a header that stays at its top,
/// and reaches [extent] down it, has its whole ground ([PinnedBandSliver.fade]):
/// before the first of the hero's words gets under it, which start clear of
/// [contentTopInset] (`NfHero.contentTopInset`).
double bandFadeOf(
  BuildContext context, {
  required double extent,
  required double contentTopInset,
}) {
  final words = NfHero.wordsTopOf(context, contentTopInset: contentTopInset);
  return clampDouble(words - extent, context.nf.spacing.s8, 64);
}

/// The first sliver of a page: one box that lies over the page's top and stays
/// there. It takes no room, so the next sliver starts where it does and scrolls
/// away under it. Its box has a ground, or none ([PinnedBandSliver.bare]).
///
/// At the page's top it draws no ground, and what misses its controls hits what
/// lies under it. As the page scrolls it takes [color], whole once the page has
/// scrolled [fade], and then nothing under it shows through, nor is hit through
/// it. A page that is pulled down past its top leaves it where it is.
///
/// Where a picture lies under it ([overArt]) its controls stand on a see-through
/// black at the top (`NfArtGround`), and go over to their own look as [color]
/// comes.
///
/// A focused control that is brought into view comes to rest clear of it, as of
/// any pinned header.
///
/// Explore's header does it on an upright phone (plan 3S, decision 11), and
/// Home's on a phone and in a computer's window as narrow (the owner, 26 December
/// 2026), where it leaves the page room enough ([bandMayStay]). [bandFadeOf] gives
/// both their [fade].
class PinnedBandSliver extends StatelessWidget {
  /// The box [child] at the page's top, with [color] behind it from [fade] on.
  const PinnedBandSliver({
    super.key,
    required this.color,
    required this.fade,
    this.overArt = false,
    required this.child,
  }) : assert(fade > 0, 'the colour comes in over a length');

  /// The box [child] at the page's top with no ground, wherever the page is: what
  /// scrolls under it shows and is hit beside its controls, which have grounds of
  /// their own. A page's pill beside the shell's stands in one (`PagePillBand`).
  const PinnedBandSliver.bare({super.key, required this.child})
    : color = null,
      fade = 1,
      overArt = false;

  /// What the box lies on once the page has scrolled, or null for no ground.
  final Color? color;

  /// How far the page scrolls until the box has the whole of [color].
  final double fade;

  /// Whether a picture lies under the box at the page's top.
  final bool overArt;

  /// The box.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (color == null) {
      return _PinnedBand(color: null, fade: fade, child: child);
    }
    // The colour changes with each frame of a scroll, and the box doesn't.
    final box = RepaintBoundary(child: child);
    // Its place in the tree is the same with a picture and without.
    return SliverLayoutBuilder(
      builder: (context, constraints) => _PinnedBand(
        color: color,
        fade: fade,
        child: NfArtGround(
          color: overArt ? NfOverArt.control : null,
          own: _shownAt(constraints.scrollOffset, fade),
          child: box,
        ),
      ),
    );
  }
}

/// How much of its colour a box has whose page has scrolled [offset], and which has
/// all of it from [fade] on: 0 to 1.
double _shownAt(double offset, double fade) => clampDouble(offset / fade, 0, 1);

class _PinnedBand extends SingleChildRenderObjectWidget {
  const _PinnedBand({
    required this.color,
    required this.fade,
    required Widget super.child,
  });

  final Color? color;
  final double fade;

  @override
  RenderPinnedBandSliver createRenderObject(BuildContext context) =>
      RenderPinnedBandSliver(color: color, fade: fade);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderPinnedBandSliver renderObject,
  ) => renderObject
    ..color = color
    ..fade = fade;
}

/// The render object of a [PinnedBandSliver].
class RenderPinnedBandSliver extends RenderSliverSingleBoxAdapter {
  /// A box at the page's top, with [color] behind it from [fade] on.
  RenderPinnedBandSliver({required Color? color, required double fade})
    : _color = color,
      _fade = fade;

  Color? _color;

  /// See [PinnedBandSliver.color].
  set color(Color? value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
  }

  double _fade;

  /// See [PinnedBandSliver.fade].
  set fade(double value) {
    if (value == _fade) return;
    _fade = value;
    markNeedsPaint();
  }

  /// How much of the colour the box has, 0 to 1: a bare one has none.
  double get _shown =>
      _color == null ? 0 : _shownAt(constraints.scrollOffset, _fade);

  @override
  double childMainAxisPosition(RenderBox child) => 0;

  @override
  void performLayout() {
    final child = this.child!;
    child.layout(constraints.asBoxConstraints(), parentUsesSize: true);
    final extent = switch (constraints.axis) {
      Axis.vertical => child.size.height,
      Axis.horizontal => child.size.width,
    };
    geometry = SliverGeometry(
      paintOrigin: constraints.overlap,
      paintExtent: math.min(
        extent,
        constraints.remainingPaintExtent - constraints.overlap,
      ),
      maxPaintExtent: extent,
      layoutExtent: 0,
      maxScrollObstructionExtent: extent,
      hasVisualOverflow: true,
    );
  }

  @override
  bool hitTestSelf({
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) => _shown == 1;

  @override
  void paint(PaintingContext context, Offset offset) {
    final shown = _shown;
    if (_color case final color? when shown > 0) {
      context.canvas.drawRect(
        offset & child!.size,
        Paint()..color = color.withValues(alpha: color.a * shown),
      );
    }
    super.paint(context, offset);
  }

  // The box doesn't scroll, so a screen reader keeps it out of what does, as it
  // does Flutter's own pinned header.
  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config.addTagForChildren(RenderViewport.excludeFromScrolling);
  }
}
