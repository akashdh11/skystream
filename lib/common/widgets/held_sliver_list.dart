/// The rows of a [HeldList] as they scroll: how they are laid out so that the
/// list opens on one of them, and keeps still what a person looks at.
///
/// @docImport 'package:skystream/common/widgets/held_list.dart';
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// What the state round a [HeldSliverList] tells it, and asks of it.
final class SliverHold {
  SliverHold({
    required this.placeOf,
    required this.focused,
    required this.bound,
    required this.onMoved,
    required this.onReach,
  });

  /// The place that the row of an element has now; null for one that has gone.
  final int? Function(Object element) placeOf;

  /// The place of the row that has the focus; null while none shows it. Asked
  /// at every layout.
  final int? Function() focused;

  /// Where the scroll is on its way to; null while it is on none.
  final double? Function() bound;

  /// The list's offset has just moved so far, and all that shows is where it
  /// was: a way that the scroll is on has to move as far.
  final ValueChanged<double> onMoved;

  /// How far the list can scroll now, after every layout: a way that the scroll
  /// is on goes no further.
  final ValueChanged<double> onReach;

  RenderHeldSliverList? _rows;
  Object? _wish;

  /// Puts the row of [element] in the middle of the view, or as near as the
  /// list's ends let it. The next layout does it, before anything is drawn, and
  /// builds none of the rows on the way there. A view with no height yet has it
  /// as soon as it gets one.
  void show(Object element) {
    _wish = element;
    _rows?.markNeedsLayout();
  }

  /// Where a view that stands at [from] has to stand for the row at [index] to
  /// show whole, with an edge of its neighbours, or for the first one with
  /// everything over it. While all of that shows it is [from]; else the row goes
  /// to the middle, and where not all of it fits, the row goes first. It may lie
  /// past the list's end. Null while the row isn't built.
  double? revealOf(int index, {required double from}) =>
      _rows?._revealOf(index, from);
}

/// Rows as high as they want to be, built as they scroll in.
///
/// Flutter's own list measures from the first row it has built. So a row out of
/// sight that grows moves everything under it, and to open on the fortieth row
/// it builds the thirty-nine before it. This one measures from the row that a
/// person looks at.
///
/// - It opens on the row [SliverHold.show] names: that one is built first, then
///   its neighbours out to the view's ends.
/// - From then on, at every layout, the row that has the focus stays where it is
///   on the screen, if it shows there. What changes over it, a row or what
///   scrolls over the rows, grows and shrinks upwards.
/// - With no such row, what is at the view's upper edge stays: the first row that
///   starts in the view, or the part of what scrolls over the rows that shows. So
///   a list at its very top stays there, and what comes in over it is seen.
///
/// The view's own offset takes up the difference, before anything is drawn. How
/// far the first row is from the start is a guess until it is built, and put
/// right in the same way.
class HeldSliverList extends SliverMultiBoxAdaptorWidget {
  const HeldSliverList({
    super.key,
    required super.delegate,
    required this.hold,
    this.edge = 0,
    this.foot = 0,
  });

  final SliverHold hold;

  /// How much of its neighbours shows beside a row that is shown.
  final double edge;

  /// The room under the last row.
  final double foot;

  // The rows' own element, so that one that comes in where another stood gets
  // the place of that one, as Flutter's list has it.
  @override
  SliverMultiBoxAdaptorElement createElement() =>
      SliverMultiBoxAdaptorElement(this, replaceMovedChildren: true);

  @override
  RenderHeldSliverList createRenderObject(BuildContext context) =>
      RenderHeldSliverList(
        childManager: context as SliverMultiBoxAdaptorElement,
        hold: hold,
        edge: edge,
        foot: foot,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderHeldSliverList renderObject,
  ) => renderObject
    ..edge = edge
    ..foot = foot;
}

class _HeldParentData extends SliverMultiBoxAdaptorParentData {
  /// Where the row was at the last layout, from the first row's start. Null for
  /// one that wasn't there.
  ///
  /// [layoutOffset] doesn't tell: when the rows change, the element clears it
  /// for a row that moves, and gives it to the one that takes the place.
  double? stood;
}

/// [HeldSliverList]'s render object.
class RenderHeldSliverList extends RenderSliverList {
  RenderHeldSliverList({
    required super.childManager,
    required this._hold,
    required this.edge,
    required this._foot,
  });

  final SliverHold _hold;

  /// Read as a row is shown, so another one needs no layout.
  double edge;

  double _foot;
  set foot(double value) {
    if (_foot == value) return;
    _foot = value;
    markNeedsLayout();
  }

  /// How much scrolled over the rows at the last layout, and how high the view
  /// was.
  double _over = 0;
  double _view = 0;

  /// How far the view could scroll at the last layout.
  double _reach = 0;

  /// Whether the layout that is under way has moved the view.
  bool _hasMoved = false;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _hold._rows = this;
  }

  @override
  void detach() {
    _hold._rows = null;
    super.detach();
  }

  @override
  void setupParentData(RenderObject child) {
    if (child.parentData is! _HeldParentData) {
      child.parentData = _HeldParentData();
    }
  }

  _HeldParentData _of(RenderBox row) => row.parentData! as _HeldParentData;

  /// Where [child] starts. One that is kept out of sight has no place once the
  /// rows have changed, and whoever wants to bring it into view asks for it:
  /// that gets what is about right.
  @override
  double? childScrollOffset(RenderObject child) {
    final data = child.parentData! as _HeldParentData;
    if (data.layoutOffset != null || !data.keptAlive) return data.layoutOffset;
    final first = firstChild, last = lastChild;
    if (first == null || last == null) return 0;
    final start = _of(first).layoutOffset!;
    final length = _of(last).layoutOffset! + paintExtentOf(last) - start;
    final at = start + (data.index! - indexOf(first)) * length / childCount;
    return math.max(0, at);
  }

  /// The view's offset now, with every move that this layout has made.
  double get _pixels =>
      (RenderAbstractViewport.of(this) as RenderViewportBase).offset.pixels;

  @override
  void performLayout() {
    if (_moves(_settle())) return;
    super.performLayout();
    final rows = geometry!;
    assert(
      rows.scrollOffsetCorrection == null,
      'the first row is in its place',
    );
    _note();
    final extent = rows.scrollExtent + _foot;
    final reach = _over + extent - _view;
    if ((_hasMoved || reach < _reach) && _moves(_toEnd(reach))) return;
    _hasMoved = false;
    _reach = reach;
    _hold.onReach(math.max(0, reach));
    geometry = rows.copyWith(
      scrollExtent: extent,
      maxPaintExtent: rows.maxPaintExtent + _foot,
    );
  }

  /// Moves the view by [move], and says whether that is anything: then the
  /// viewport lays everything out again.
  bool _moves(double move) {
    if (move.abs() <= precisionErrorTolerance) return false;
    _hasMoved = true;
    _hold.onMoved(move);
    geometry = SliverGeometry(scrollOffsetCorrection: move);
    return true;
  }

  /// Notes where everything is, for the next layout.
  void _note() {
    for (var row = firstChild; row != null; row = childAfter(row)) {
      final data = _of(row);
      data.stood = data.layoutOffset;
    }
    _over = constraints.precedingScrollExtent;
    _view = constraints.viewportMainAxisExtent;
  }

  /// Lays out the rows down to the one that keeps its place, and says how far
  /// the view's offset has to move for that; 0 once it has.
  double _settle() {
    if (_hold._wish case final wish?
        when constraints.viewportMainAxisExtent > 0) {
      _hold._wish = null;
      if (_hold.placeOf(wish) case final index?) return _open(index);
    }
    final over = constraints.precedingScrollExtent;
    final at = _hold.bound() ?? _pixels;
    final lit = _litAt(at);
    if (lit == null && (at <= 0 || at < _over)) {
      // The list shows its start, and begins with its first row.
      if (firstChild case final first? when indexOf(first) > 0) {
        collectGarbage(childCount, 0);
      }
      return at <= math.max(0, over) ? 0 : _toStart(over - _over, at);
    }
    final kept = lit ?? _firstAt(at);
    return kept == null ? 0 : _keep(kept, at: at, whole: lit != null);
  }

  /// The row that has the focus, if it shows in a view that stands at [at].
  RenderBox? _litAt(double at) {
    final index = _hold.focused();
    for (var row = firstChild; row != null; row = childAfter(row)) {
      if (indexOf(row) != index) continue;
      final top = _topAt(row, at);
      return top != null && top < _view && top + paintExtentOf(row) > 0
          ? row
          : null;
    }
    return null;
  }

  /// The first row that starts in a view that stands at [at]. If none does, the
  /// nearest one over it: the one that fills the view, unless rows have gone.
  RenderBox? _firstAt(double at) {
    RenderBox? nearest;
    for (var row = firstChild; row != null; row = childAfter(row)) {
      final top = _topAt(row, at);
      if (top == null) continue;
      if (nearest != null && top >= _view) break;
      nearest = row;
      if (top > -precisionErrorTolerance) break;
    }
    return nearest ?? firstChild;
  }

  /// Where [row] started at the last layout, in a view that stands at [at].
  double? _topAt(RenderBox row, double at) {
    final stood = _of(row).stood;
    return stood == null ? null : _over + stood - at;
  }

  /// Lays out [kept] where it is, and over it the rows as they are now. A row
  /// that was [whole] in the view stays so, also when it has grown or the view
  /// has got lower.
  double _keep(RenderBox kept, {required double at, required bool whole}) {
    final room = constraints.asBoxConstraints();
    final top = _topAt(kept, at) ?? 0;
    final wasWhole =
        whole &&
        top > -precisionErrorTolerance &&
        top + paintExtentOf(kept) < _view + precisionErrorTolerance;
    kept.layout(room, parentUsesSize: true);
    _of(kept).layoutOffset = _of(kept).stood ?? _of(kept).layoutOffset ?? 0;

    var first = kept;
    void put(RenderBox row) {
      _of(row).layoutOffset = childScrollOffset(first)! - paintExtentOf(row);
      first = row;
    }

    for (
      var row = childBefore(first);
      row != null && indexOf(row) == indexOf(first) - 1;
      row = childBefore(row)
    ) {
      row.layout(room, parentUsesSize: true);
      put(row);
    }
    // Over a place where a row isn't built yet, those that are count for
    // nothing: they are built again in their turn.
    var loose = 0;
    for (var row = childBefore(first); row != null; row = childBefore(row)) {
      loose++;
    }
    if (loose > 0) collectGarbage(loose, 0);
    final reach = _pixels - _over + constraints.cacheOrigin;
    while (indexOf(first) > 0 && childScrollOffset(first)! > reach) {
      put(insertAndLayoutLeadingChild(room, parentUsesSize: true)!);
    }

    // The very first row starts at 0. Any other is where it was guessed to be,
    // and leaves the rows over it some room.
    final index = indexOf(first);
    final start = childScrollOffset(first)!;
    final length = childScrollOffset(kept)! + paintExtentOf(kept) - start;
    final shift = index == 0
        ? -start
        : start < index
        ? index * length / (indexOf(kept) - index + 1) - start
        : 0.0;

    final view = constraints.viewportMainAxisExtent;
    var move = shift + constraints.precedingScrollExtent - _over;
    if (wasWhole) {
      move += math.max(0, math.min(top + paintExtentOf(kept) - view, top));
    }
    // Nothing is over the first row but what scrolls there.
    if (index == 0) move = _toStart(move, at);

    // The rows under it are still to be laid out, and are nowhere till then.
    var isOver = true;
    for (RenderBox? row = first; row != null; row = childAfter(row)) {
      final data = _of(row);
      if (isOver) data.layoutOffset = data.layoutOffset! + shift;
      data.stood = isOver ? data.layoutOffset : null;
      if (identical(row, kept)) isOver = false;
    }
    _over = constraints.precedingScrollExtent;
    _view = view;
    return move;
  }

  /// How far back the view has to go to stand no further than [reach], where the
  /// list's end is at its own.
  ///
  /// Flutter sees to that itself in a list at rest, but not once a layout has
  /// moved the view, nor while anything else does: a way it is on, a finger, a
  /// wheel that went to an end that was only guessed. What pulls the view past an
  /// end that stays where it is, as a finger may, is left alone.
  ///
  /// Only where the view stands counts. A way that would lead past the end stops
  /// there ([SliverHold.onReach]): to move the view by all that the way is too
  /// long would throw the row it goes to out of sight, for a frame.
  double _toEnd(double reach) =>
      _toStart(math.min(0, reach - _pixels), _hold.bound() ?? _pixels);

  /// [move], or as much of it as takes neither the view nor a scroll that is on
  /// its way to [at] past the list's start.
  double _toStart(double move, double at) {
    final least = math.min(at, _pixels);
    return math.max(move, math.min(0, least) - least);
  }

  /// Builds the row at [place], and round it what shows in the view when that
  /// row is in the middle.
  double _open(int place) {
    collectGarbage(childCount, 0);
    addInitialChild(index: place);
    final room = constraints.asBoxConstraints();
    final view = constraints.viewportMainAxisExtent;
    final over = constraints.precedingScrollExtent;
    final row = firstChild!..layout(room, parentUsesSize: true);
    final height = paintExtentOf(row);

    // Where it starts in the view. The first one has everything over it there,
    // as far as that has room.
    var top = math.max(
      0.0,
      place == 0 ? math.min(over, view - height - edge) : (view - height) / 2,
    );
    var under = height;
    for (var last = row; top + under < view;) {
      final next = insertAndLayoutChild(
        room,
        after: last,
        parentUsesSize: true,
      );
      if (next == null) {
        // The list ends here, so its end is at the view's.
        top = math.max(top, view - under - _foot);
        break;
      }
      under += paintExtentOf(next);
      last = next;
    }
    var first = row;
    var ahead = 0.0;
    while (ahead < top && indexOf(first) > 0) {
      first = insertAndLayoutLeadingChild(room, parentUsesSize: true)!;
      ahead += paintExtentOf(first);
    }
    if (indexOf(first) == 0) top = math.min(top, over + ahead);

    var offset = indexOf(first) * (ahead + under) / childCount;
    for (RenderBox? next = first; next != null; next = childAfter(next)) {
      _of(next).layoutOffset = offset;
      offset += paintExtentOf(next);
    }
    _note();
    return over + childScrollOffset(row)! - top - _pixels;
  }

  double? _revealOf(int index, double from) {
    var row = firstChild;
    while (row != null && indexOf(row) != index) {
      row = childAfter(row);
    }
    if (row == null) return null;
    final view = constraints.viewportMainAxisExtent;
    final top = _over + childScrollOffset(row)!;
    final bottom = top + paintExtentOf(row);
    final start = index == 0 ? 0.0 : top - edge;
    final isLast = index == childManager.childCount - 1;
    final end = bottom + (isLast ? _foot : edge);
    if (from <= start && end <= from + view) return from;
    var to = math.max((top + bottom - view) / 2, end - view);
    to = math.min(to, math.max(start, end - view));
    return math.max(0, math.min(to, top));
  }
}
