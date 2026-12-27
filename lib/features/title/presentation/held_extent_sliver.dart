import 'dart:math' as math;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:skystream/features/title/presentation/settled_sliver_list.dart'
    show FarUnderTheView;

/// A box among a page's slivers whose height may change while the person reads
/// what is under it, as Available Sources does when a site's check comes and
/// goes.
///
/// Once it has scrolled out over the top, or while the focus is under it and it
/// [holdsFocus], what is under it stays where it is on the screen: the page's
/// offset moves by as much as the box grew, in the same layout, so no frame
/// shows anything else. Else what is under it moves, as under any box, and so it
/// does while the box is [FarUnderTheView], where nobody sees it.
class HeldExtentSliver extends SingleChildRenderObjectWidget {
  const HeldExtentSliver({
    super.key,
    required this.holdsFocus,
    required Widget super.child,
  });

  /// Whether what is under the box keeps its place while the focus is there,
  /// though the box is in view.
  final bool holdsFocus;

  /// Whether the focus is on something in a later sliver of the page than the
  /// box that [context] is in. May be asked during a layout.
  static bool isFocusUnder(BuildContext context) =>
      context
          .findAncestorRenderObjectOfType<_RenderHeldExtent>()
          ?._isFocusUnder ??
      false;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeldExtent(holdsFocus);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderHeldExtent)._holdsFocus = holdsFocus;
}

/// Slivers of a page that may come, go or change their height while the person
/// reads what is under them, as a title's trailers do when TMDB's answer comes
/// late. What is under them stays where it is as it does under a
/// [HeldExtentSliver] that holds the focus.
class HeldSliver extends SingleChildRenderObjectWidget {
  const HeldSliver({super.key, required Widget sliver}) : super(child: sliver);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHeldSliver();
}

class _RenderHeldExtent extends RenderSliverToBoxAdapter with _HeldExtent {
  _RenderHeldExtent(this._holdsFocus);

  @override
  bool _holdsFocus;

  @override
  void performLayout() {
    super.performLayout();
    if (child case final box?) _hold(box.size.height);
  }
}

class _RenderHeldSliver extends RenderProxySliver with _HeldExtent {
  @override
  bool get _holdsFocus => true;

  @override
  void performLayout() {
    super.performLayout();
    // What moves the page itself is laid out again.
    if (geometry!.scrollOffsetCorrection != null) return;
    _hold(geometry!.scrollExtent);
  }
}

/// A sliver whose height changes, and what is under it.
mixin _HeldExtent on RenderSliver {
  bool get _holdsFocus;

  /// How high it was at the last layout.
  double? _height;

  /// Told by the order of the slivers: where a box stands can't be asked for in a
  /// layout, as its size and those round it can't be, and where the last layout
  /// left them says nothing of one that had no height.
  bool get _isFocusUnder {
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null || !focused.mounted) return false;
    // It can be on its way out in this very frame. Then it is under nothing any
    // more, which a debug build answers with an assertion.
    var isInTree = true;
    assert(() {
      isInTree = (focused as Element).debugIsActive;
      return true;
    }(), 'only ever true');
    if (!isInTree) return false;
    // Each that is round this one, and what of it this one is in.
    final round = <RenderObject, RenderObject?>{};
    RenderObject? within;
    for (RenderObject? at = this; at != null; at = at.parent) {
      round[at] = within;
      within = at;
    }
    // The same of the focus, up to what is round both.
    RenderObject? beside;
    var both = focused.findRenderObject();
    while (both != null && !round.containsKey(both)) {
      beside = both;
      both = both.parent;
    }
    // On another page, or in this one, it is in no sliver beside it.
    final mine = round[both];
    if (mine is! RenderSliver || beside is! RenderSliver) return false;
    for (RenderObject? next = mine; next != null;) {
      next = switch (next.parentData) {
        ContainerParentDataMixin<RenderSliver>(:final nextSibling) =>
          nextSibling,
        _ => null,
      };
      if (identical(next, beside)) return true;
    }
    return false;
  }

  /// Moves the page where it has to, now that the sliver is [now] high.
  void _hold(double now) {
    final was = _height;
    _height = now;
    if (was == null || (now - was).abs() < precisionErrorTolerance) return;
    if (constraints.isFarUnderTheView) return;
    final SliverConstraints(
      :scrollOffset,
      precedingScrollExtent: before,
      viewportMainAxisExtent: view,
      remainingPaintExtent: left,
    ) = constraints;
    // What was nothing yet is over the top only once the page has left it behind.
    final isOver =
        scrollOffset >
        math.max(was - precisionErrorTolerance, precisionErrorTolerance);
    if (!isOver && !(_holdsFocus && _isFocusUnder)) return;
    // The page is never moved over its start.
    final offset = scrollOffset > 0
        ? before + scrollOffset
        : before - (view - left);
    final move = now > was || now - was > -offset ? now - was : -offset;
    if (move.abs() < precisionErrorTolerance) return;
    geometry = SliverGeometry(scrollOffsetCorrection: move);
  }
}
