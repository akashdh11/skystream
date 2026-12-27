import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart'
    show RenderSliverList, SliverConstraints;
import 'package:flutter/widgets.dart';

/// A sliver from which no move of the page can be heard.
extension FarUnderTheView on SliverConstraints {
  /// Whether the sliver starts further down than the page lays out, or the page
  /// is pulled as far past its start.
  ///
  /// As long as it is that far away its constraints stay the same. So the
  /// viewport, which asks again after a `scrollOffsetCorrection`, gets the answer
  /// it had, and moves the page again and again before it gives up. And nothing
  /// that is seen depends on such a sliver: it never has to move the page.
  bool get isFarUnderTheView =>
      scrollOffset <= 0 && remainingCacheExtent <= precisionErrorTolerance;
}

/// A [SliverList] that never moves the page while its start is in the view, or
/// under it.
///
/// Flutter's own measures upwards from the first row it still has. When the rows
/// over that one have another height than they had, as with other episodes, a new
/// text size or another language, it asks the page to move, one row at a time.
/// That keeps what is seen where it is while the list goes on over the view. But
/// where the page went to the list's start, or to its own, in one step, it would
/// land too low by all that those rows have grown, and never come to rest where
/// the list is [FarUnderTheView]. The first row belongs at the start then, so this
/// one lays itself out again instead.
class SettledSliverList extends SliverList {
  SettledSliverList.builder({
    super.key,
    required super.itemBuilder,
    required super.itemCount,
  }) : super.builder();

  @override
  RenderSliverList createRenderObject(BuildContext context) =>
      _RenderSettledList(childManager: context as SliverMultiBoxAdaptorElement);
}

class _RenderSettledList extends RenderSliverList {
  _RenderSettledList({required super.childManager});

  @override
  void performLayout() {
    super.performLayout();
    // Each time it has come at least one row nearer to its first.
    while (geometry!.scrollOffsetCorrection != null &&
        constraints.scrollOffset <= 0) {
      super.performLayout();
    }
  }
}
