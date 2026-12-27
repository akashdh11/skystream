import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart'
    show RenderSliverFixedExtentList, SliverGeometry;
import 'package:flutter/widgets.dart';

/// A list of fixed extents for TV-low (plan 3H, Ruling 3H-21): a
/// [SliverFixedExtentList] that builds nothing while it lies wholly past the
/// view. Home's own, which plan 3G moved here (Ruling 3G-13) and Search's
/// results share (Task 3G-15b).
///
/// On TV-low, a TV of the low RAM class, Home's page and Search's results
/// build no rail beyond their view, their cache extent 0 (lever 1: plan 3E's
/// Ruling 3E-24, plan 3G's Ruling 3G-20). Flutter's list of fixed extents
/// builds its first child at layout wherever it lies
/// (`sliver_fixed_extent_list.dart:367-381`), so a list that a box above it
/// pushed wholly past the view, as the synced row pushes Home's provider
/// rails and a tall check section Search's sections, would still build its
/// first rail and decode its posters (C1). This one
/// builds nothing there, and reports the extent the framework's list
/// reports, so the page's extent and every later sliver's offset are the
/// framework list's, and only what is built changes. Anywhere else it lays
/// out as the framework's ([RenderLazyFixedExtentList]).
///
/// Built again with another count while it holds no child, as wholly past
/// the view, it is laid out again, so it reports the new count's whole
/// extent at once, where the framework's list, holding its first child,
/// keeps its last layout's extent until it lays out again, unless it had
/// run out of children (plan 3H, Ruling 3H-37, I1).
///
/// Its users make it on TV-low alone: Home's screen the synced row's slot and
/// the provider rails' list, and Search's results their sections' list. Each
/// keeps the framework's list, and its cache extent, on every other device:
/// its users' choice, not the widget's, which lays out anywhere.
///
/// Made with [anchor], it moves the page by its whole extent at its first
/// layout, once, so the slivers below it keep their place on screen (N1).
class LazyFixedExtentList extends SliverFixedExtentList {
  /// A list of [delegate]'s children, each [itemExtent] long, which moves the
  /// page by its whole extent at its first layout when [anchor].
  const LazyFixedExtentList({
    super.key,
    required super.delegate,
    required super.itemExtent,
    this.anchor = false,
  });

  /// Whether the list moves the page by its whole extent at its first
  /// layout, once, so the slivers below it keep their place on screen: as a
  /// row that comes in above a TV's focused row would otherwise push that
  /// row down, or wholly past the view (N1). False by default.
  final bool anchor;

  @override
  RenderLazyFixedExtentList createRenderObject(BuildContext context) =>
      RenderLazyFixedExtentList(
        childManager: context as SliverMultiBoxAdaptorElement,
        itemExtent: itemExtent,
        anchor: anchor,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderLazyFixedExtentList renderObject,
  ) {
    super.updateRenderObject(context, renderObject);
    renderObject.anchor = anchor;
    // Holding no child, as wholly past the view, the list would not be laid
    // out again by a build with another count: the element's build updates
    // the children it holds alone, and looks one past them only after it
    // ran out of children, which a layout past the view never says. So the
    // list would keep its last count's extent. Laid out again, it reports
    // the count it has now, and past the view that builds no child (plan
    // 3H, Ruling 3H-37, I1).
    if (renderObject.firstChild == null) renderObject.markNeedsLayout();
  }
}

/// [LazyFixedExtentList]'s render object: the framework's list of fixed
/// extents, but in two things.
///
/// - **Wholly past the view:** at a scroll offset of 0, with no room left of
///   the cache region, its remaining cache extent within
///   [precisionErrorTolerance] of 0, as the framework's own index math rounds
///   (`sliver_fixed_extent_list.dart:139-161`; N5), it builds no child, and
///   lets go of every child it built while it lay nearer. It reports its
///   whole extent, the child count times the item extent, as the framework's
///   list gives it there: the child manager's estimate from its first child
///   alone. It paints nothing, so it has no visual overflow. Anywhere else,
///   in the view, in the cache region or above them, it lays out as the
///   framework's.
/// - **Its anchor:** made with `anchor`, its first layout moves the page by
///   its whole extent (`SliverGeometry.scrollOffsetCorrection`): the
///   viewport moves its offset by that much and lays the page out again, so
///   the slivers below it keep their place on screen. Once: a later layout
///   moves nothing, and nor does an anchor given after the first layout. At
///   an extent of 0, as the synced row's slot has while Home loads, it moves
///   nothing: the framework asserts on a correction of 0
///   (`rendering/sliver.dart:661`; S2).
class RenderLazyFixedExtentList extends RenderSliverFixedExtentList {
  /// The render object of a list of [childManager]'s children, each
  /// [itemExtent] long, which moves the page by its whole extent at its
  /// first layout when [anchor].
  RenderLazyFixedExtentList({
    required super.childManager,
    required super.itemExtent,
    this.anchor = false,
  });

  /// Whether the list moves the page by its whole extent at its first
  /// layout. Read at that layout alone, so a change needs no layout.
  bool anchor;

  /// Whether the list has been laid out: its anchor moves the page at its
  /// first layout alone.
  bool _laidOut = false;

  @override
  void performLayout() {
    final constraints = this.constraints;
    final first = !_laidOut;
    _laidOut = true;
    if (first && anchor) {
      final extent = _wholeExtent;
      // Nothing to move at an extent of 0 (S2).
      if (extent > 0.0) {
        geometry = SliverGeometry(scrollOffsetCorrection: extent);
        return;
      }
    }
    if (constraints.scrollOffset > 0.0 ||
        constraints.remainingCacheExtent >= precisionErrorTolerance) {
      super.performLayout();
      return;
    }
    // Wholly past the view: no child, and none kept from nearer. The child
    // manager looks one child past the last it holds at its next build when
    // told it ran out of children; told so, it would build the first.
    childManager
      ..didStartLayout()
      ..setDidUnderflow(false);
    collectGarbage(childCount, 0);
    final extent = _wholeExtent;
    geometry = SliverGeometry(
      scrollExtent: extent,
      maxPaintExtent: extent,
      paintExtent: calculatePaintOffset(constraints, from: 0.0, to: extent),
      cacheExtent: calculateCacheOffset(constraints, from: 0.0, to: extent),
    );
    childManager.didFinishLayout();
  }

  /// The list's whole extent as the framework's list reports it with its
  /// first child alone laid out, at the list's start: the child manager's
  /// estimate from that child, to the last bit.
  double get _wholeExtent => estimateMaxScrollOffset(
    constraints,
    firstIndex: 0,
    lastIndex: 0,
    leadingScrollOffset: 0.0,
    trailingScrollOffset: itemExtent,
  );
}
