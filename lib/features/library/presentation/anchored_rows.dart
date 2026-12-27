/// A list of rows whose heights are known, in one column or in several, in which
/// nothing the person looks at moves when rows come, go, grow or change places
/// (plan 5A, task 5A-9).
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show listEquals, precisionErrorTolerance;
import 'package:flutter/rendering.dart'
    show
        RenderSliverGrid,
        SliverConstraints,
        SliverGeometry,
        SliverGridGeometry,
        SliverGridLayout;
import 'package:flutter/semantics.dart' show OrdinalSortKey;
import 'package:flutter/widgets.dart';

/// Where a row lies in a list of several columns.
enum RowLies {
  /// Over all of them, under every row before it: the head of a section.
  across,

  /// In the column after the last one's, from the first after a head.
  next,

  /// Under the row before it, in the same column: an episode of an open show.
  under,
}

/// Where each row of a list lies, before any is built.
@immutable
final class RowsLayout {
  /// Rows named [keys], each as high as [extents] says at its place.
  ///
  /// In several [columns] they go across and then down, each as [lies] says at its
  /// place. A column is as long as its rows are high: when a row grows, or gets
  /// rows [RowLies.under] it, no other changes its column.
  factory RowsLayout(
    List<String> keys,
    List<double> extents, {
    int columns = 1,
    List<RowLies> lies = const [],
  }) {
    assert(
      columns == 1 || lies.length == keys.length,
      'each row lies somewhere',
    );
    final starts = <double>[], at = <int?>[];
    final ends = List<double>.filled(columns, 0);
    var next = 0, last = 0;
    for (final (place, extent) in extents.indexed) {
      switch (columns == 1 ? RowLies.under : lies[place]) {
        case RowLies.across:
          final top = ends.reduce(math.max);
          starts.add(top);
          at.add(null);
          ends.fillRange(0, columns, top + extent);
          next = 0;
        case RowLies.next:
          last = next;
          next = (next + 1) % columns;
          starts.add(ends[last]);
          at.add(last);
          ends[last] += extent;
        case RowLies.under:
          starts.add(ends[last]);
          at.add(last);
          ends[last] += extent;
      }
    }
    final order = [for (var place = 0; place < keys.length; place++) place];
    if (columns > 1) {
      order.sort((a, b) {
        final byStart = starts[a].compareTo(starts[b]);
        return byStart != 0 ? byStart : a.compareTo(b);
      });
    }
    final indexes = List<int>.filled(keys.length, 0), downTo = <double>[];
    for (final (index, place) in order.indexed) {
      indexes[place] = index;
      downTo.add(
        math.max(downTo.lastOrNull ?? 0, starts[place] + extents[place]),
      );
    }
    return RowsLayout._(
      keys: keys,
      columns: columns,
      extent: ends.reduce(math.max),
      extents: extents,
      starts: starts,
      at: at,
      order: order,
      indexes: indexes,
      downTo: downTo,
      places: {for (final (place, key) in keys.indexed) key: place},
    );
  }

  const RowsLayout._({
    required this.keys,
    required this.columns,
    required this.extent,
    required this._extents,
    required this._starts,
    required this._at,
    required this._order,
    required this._indexes,
    required this._downTo,
    required this._places,
  });

  /// The rows in their order: across, and then down.
  final List<String> keys;

  final int columns;

  /// How high all the rows are together.
  final double extent;

  final List<double> _extents, _starts;

  /// The column of each, or null for one that lies over all of them.
  final List<int?> _at;

  /// The places of the rows from the top down, and the index of each place in it.
  /// The list builds them in this order, so that what is in view is a run of it.
  final List<int> _order, _indexes;

  /// How far down the rows of [_order] go, up to each.
  final List<double> _downTo;
  final Map<String, int> _places;

  /// The place of the row [key], or null when it isn't in the list.
  int? placeOf(String key) => _places[key];

  /// Where the row [key] starts, from the top of the list.
  double? startOf(String key) => switch (_places[key]) {
    final place? => _starts[place],
    null => null,
  };

  /// How high the row at [place] is.
  double extentAt(int place) => _extents[place];

  /// The column of the row at [place], or null when it lies over all of them.
  int? columnAt(int place) => _at[place];

  /// The rows with a part between [from] and [to], from the top.
  List<String> between(double from, double to) => [
    for (
      var index = _firstPast(from);
      index < _order.length &&
          _starts[_order[index]] < to - precisionErrorTolerance;
      index++
    )
      if (_order[index] case final place
          when _starts[place] + _extents[place] >
              from + precisionErrorTolerance)
        keys[place],
  ];

  /// The index in [_order] of the first row that ends below [offset], or how many
  /// there are.
  int _firstPast(double offset) =>
      _firstWhere((index) => _downTo[index] > offset + precisionErrorTolerance);

  /// The index in [_order] of the last row that starts above [offset], or the
  /// first.
  int _lastBefore(double offset) => math.max(
    _firstWhere(
          (index) => _starts[_order[index]] >= offset - precisionErrorTolerance,
        ) -
        1,
    0,
  );

  /// The first index [test] holds for, when it holds for all after it.
  int _firstWhere(bool Function(int index) test) {
    var low = 0, high = _order.length;
    while (low < high) {
      final half = (low + high) >> 1;
      if (test(half)) {
        high = half;
      } else {
        low = half + 1;
      }
    }
    return low;
  }

  /// Whether every row is where it is in [other].
  bool isAs(RowsLayout other) =>
      other.columns == columns &&
      listEquals(other.keys, keys) &&
      listEquals(other._extents, _extents) &&
      listEquals(other._at, _at);
}

/// How far the list has to be scrolled on, as its rows go from [before] to
/// [now], for what the person sees between [from] and [to] to stay where it is:
/// as far as [anchorOf] goes. The other arguments are its.
double anchoredMove({
  required RowsLayout before,
  required RowsLayout now,
  required double from,
  required double to,
  String? held,
  String? Function(String key)? heirOf,
}) => switch (anchorOf(
  before: before,
  now: now,
  from: from,
  to: to,
  held: held,
  heirOf: heirOf,
)) {
  (:final was, now: final here) => now.startOf(here)! - before.startOf(was)!,
  null => 0,
};

/// Which row stays where it is, as the rows go from [before] to [now], when the
/// person sees what is between [from] and [to]: its key in the one and in the
/// other. Null when the list stays as far scrolled as it is.
///
/// - **The row with focus**, [held], stays when it is in view, wherever it has
///   gone in the list. Where there is none any more, [heirOf] says which row
///   stands for it.
/// - **Else the first row that is in view from its top** does. Those that the edge
///   cuts count last: when one grows, or leaves for elsewhere, the whole rows
///   under it stay. And one that has itself gone elsewhere, as a download that
///   is done leaves "In progress", doesn't take the page with it: the first row
///   counts that is still in order with most of the others in view.
/// - **In several columns** the first rows of the columns can go different ways.
///   When one above them goes, the first column's goes up a line, and the others
///   only move over; when a show opens in the first, the others stay. So of the
///   outer two the one that goes less far stays. It is [kept] through the next
///   changes, or the page would lose a line with every download that is done:
///   until it is done itself.
/// - **At its top** the list stays there, and shows what comes in above.
({String was, String now})? anchorOf({
  required RowsLayout before,
  required RowsLayout now,
  required double from,
  required double to,
  String? held,
  String? Function(String key)? heirOf,
  String? kept,
}) {
  ({String was, String now})? standsFor(String key) =>
      switch (now.placeOf(key) != null ? key : heirOf?.call(key)) {
        final heir? when now.placeOf(heir) != null => (was: key, now: heir),
        _ => null,
      };

  final seen = before.between(from, to);
  if (held != null && seen.contains(held)) return standsFor(held);
  if (from <= precisionErrorTolerance || seen.isEmpty) return null;

  final still = [
    for (final key in seen)
      if (now.placeOf(key) case final place?)
        (key: key, was: before.placeOf(key)!, place: place),
  ];
  if (still.isEmpty) return standsFor(seen.first);
  double moveOf(({String key, int was, int place}) row) =>
      (now._starts[row.place] - before._starts[row.was]).abs();

  /// Those that [row] stood above and stands under now, or the other way round.
  Iterable<({String key, int was, int place})> turnedWith(
    ({String key, int was, int place}) row,
  ) => still.where(
    (other) => (other.was < row.was) != (other.place < row.place),
  );
  bool isInOrder(({String key, int was, int place}) row) =>
      turnedWith(row).length * 2 < math.max(still.length - 1, 1);

  /// Whether it is [row] that has gone past others, and not one of them past it.
  bool hasLeft(({String key, int was, int place}) row) {
    final passed = turnedWith(row);
    return passed.isNotEmpty &&
        passed.every((other) => turnedWith(other).length <= passed.length);
  }

  final whole = still.where(
    (row) => before._starts[row.was] >= from - precisionErrorTolerance,
  );
  if (now.columns > 1 && before.columns == now.columns) {
    // What came or went in its own column says nothing of the others.
    final last = still.where((row) => row.key == kept).firstOrNull;
    if (last != null &&
        isInOrder(last) &&
        !hasLeft(last) &&
        (moveOf(last) <= precisionErrorTolerance ||
            now._at[last.place] != before._at[last.was])) {
      return (was: last.key, now: last.key);
    }
    final firsts = <int, ({String key, int was, int place})>{};
    for (final row in whole.where(isInOrder)) {
      final column = before._at[row.was];
      // All that is under a head goes with it.
      if (column == null) {
        if (firsts.isEmpty) return (was: row.key, now: row.key);
        break;
      }
      firsts.putIfAbsent(column, () => row);
    }
    if (firsts.isNotEmpty) {
      final left = firsts[firsts.keys.reduce(math.min)]!;
      final right = firsts[firsts.keys.reduce(math.max)]!;
      final row = moveOf(right) < moveOf(left) ? right : left;
      return (was: row.key, now: row.key);
    }
  }
  final row =
      whole.where(isInOrder).firstOrNull ??
      still.where((row) => !whole.contains(row)).where(isInOrder).firstOrNull ??
      still.reduce((a, b) => moveOf(a) <= moveOf(b) ? a : b);
  return (was: row.key, now: row.key);
}

/// The rows of a [RowsLayout], built as they come into view, their columns [gap]
/// apart.
///
/// When it is given another layout, its viewport's offset moves by
/// [anchoredMove] in the same frame, before anything is drawn, and nobody is
/// told of a scroll (as `OffsetCorrectionSliver` does it). It knows itself how
/// far it is scrolled, so it needs no controller, and whatever lies above it on
/// the page may scroll with it.
class AnchoredRows extends SliverGrid {
  /// The rows of [layout], each made by [row] from its key.
  AnchoredRows({
    super.key,
    required this.layout,
    this.gap = 0,
    required Widget Function(String key) row,
    this.held,
    this.heirOf,
  }) : super(
         gridDelegate: _Rows(layout, gap),
         delegate: SliverChildBuilderDelegate(
           (context, index) {
             final place = layout._order[index], key = layout.keys[place];
             // A screen reader goes across and then down as well, and not down
             // one column after the other.
             return Semantics(
               key: _RowKey(key),
               sortKey: layout.columns == 1
                   ? null
                   : OrdinalSortKey(place.toDouble()),
               child: row(key),
             );
           },
           childCount: layout.keys.length,
           // A row that moves keeps its element, and so its focus.
           findChildIndexCallback: (key) => switch (key) {
             _RowKey(value: final key) => switch (layout.placeOf(key)) {
               final place? => layout._indexes[place],
               null => null,
             },
             _ => null,
           },
           // No row is kept alive: one that is needed again is built again.
           addAutomaticKeepAlives: false,
         ),
       );

  final RowsLayout layout;
  final double gap;

  /// The row with focus, while focus shows, and which row stands for one that
  /// has gone: `anchorOf`'s.
  final String? held;
  final String? Function(String key)? heirOf;

  @override
  RenderSliverGrid createRenderObject(BuildContext context) =>
      _RenderAnchoredRows(
        childManager: context as SliverMultiBoxAdaptorElement,
        rows: _Rows(layout, gap),
        page: Scrollable.maybeOf(context)?.position,
      );

  @override
  void updateRenderObject(BuildContext context, RenderSliverGrid renderObject) {
    (renderObject as _RenderAnchoredRows)
      ..page = Scrollable.maybeOf(context)?.position
      ..show(_Rows(layout, gap), held: held, heirOf: heirOf);
  }
}

/// Names what the list builds for a row, whose own key is the row's.
final class _RowKey extends ValueKey<String> {
  const _RowKey(super.value);
}

/// Gives the list's slivers the places of a [RowsLayout].
final class _Rows extends SliverGridDelegate {
  const _Rows(this.layout, this.gap);

  final RowsLayout layout;
  final double gap;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) => _RowsInWidth(
    layout,
    gap: gap,
    width: constraints.crossAxisExtent,
    isFromRight: axisDirectionIsReversed(constraints.crossAxisDirection),
  );

  @override
  bool shouldRelayout(_Rows oldDelegate) =>
      oldDelegate.gap != gap || !oldDelegate.layout.isAs(layout);
}

/// The places of [layout] in a list [width] wide.
final class _RowsInWidth extends SliverGridLayout {
  const _RowsInWidth(
    this.layout, {
    required this.gap,
    required this.width,
    required this.isFromRight,
  });

  final RowsLayout layout;
  final double gap, width;

  /// Whether the first column is on the right.
  final bool isFromRight;

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset) =>
      layout._firstPast(scrollOffset);

  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset) =>
      layout._lastBefore(scrollOffset);

  @override
  SliverGridGeometry getGeometryForChildIndex(int index) {
    // Asked where the list has been scrolled past.
    if (index >= layout.keys.length) {
      return SliverGridGeometry(
        scrollOffset: layout.extent,
        crossAxisOffset: 0,
        mainAxisExtent: 0,
        crossAxisExtent: width,
      );
    }
    final place = layout._order[index];
    final columns = layout.columns, column = layout._at[place];
    final cell = math.max((width - (columns - 1) * gap) / columns, 0.0);
    return SliverGridGeometry(
      scrollOffset: layout._starts[place],
      crossAxisOffset: column == null
          ? 0
          : (isFromRight ? columns - 1 - column : column) * (cell + gap),
      mainAxisExtent: layout._extents[place],
      crossAxisExtent: column == null ? width : cell,
    );
  }

  /// How long the list is, from the heights it knows.
  @override
  double computeMaxScrollOffset(int childCount) => layout.extent;
}

class _RenderAnchoredRows extends RenderSliverGrid {
  _RenderAnchoredRows({
    required super.childManager,
    required this._rows,
    required this.page,
  }) : super(gridDelegate: _rows);

  _Rows _rows;

  /// How far the page round the rows is scrolled.
  ScrollPosition? page;

  /// The layout last laid out, while another waits for its turn, and how far the
  /// page could be scrolled with it.
  RowsLayout? _before;
  double? _end;
  String? _held;
  String? Function(String key)? _heirOf;

  /// Where the rows started on the page when they were laid out last, how high the
  /// view was, and how wide.
  double _start = 0, _view = 0;
  double? _width;

  /// How high all is that stands under the rows. A page that fits the view
  /// doesn't say: its end is 0, however much room is left.
  double _under = 0;

  /// The row that stayed last in several columns, how far below the top of the
  /// view it started before the window got another width, and where the page stood
  /// last: once it stands elsewhere the person has scrolled, and another row is
  /// the one.
  ({String key, double below, double at})? _kept;

  void show(_Rows rows, {String? held, String? Function(String key)? heirOf}) {
    final isAs = rows.layout.isAs(_rows.layout);
    if (!isAs) {
      if (_before == null) _comesAfter(_rows.layout);
      _held = held;
      _heirOf = heirOf;
    }
    // Asks for a layout when a row lies elsewhere.
    gridDelegate = _rows = rows;
  }

  void _comesAfter(RowsLayout before) {
    _before = before;
    _end = switch (page) {
      final page? when page.hasContentDimensions => page.maxScrollExtent,
      _ => null,
    };
  }

  @override
  void performLayout() {
    if ((_kept, page) case (final kept?, final page?)
        when page.hasPixels &&
            (page.pixels - kept.at).abs() > precisionErrorTolerance) {
      _kept = null;
    }
    final isWindowAs =
        (_width ?? constraints.crossAxisExtent) == constraints.crossAxisExtent;
    if (!isWindowAs && _before == null) {
      // What stands over the rows can have changed, and they themselves not.
      _comesAfter(_rows.layout);
      _held = null;
    }
    if (_before case final before?) {
      _before = null;
      final from = constraints.scrollOffset;
      final move =
          isWindowAs && math.max(before.columns, _rows.layout.columns) == 1
          ? _within(
              anchoredMove(
                before: before,
                now: _rows.layout,
                from: from,
                to: from + constraints.remainingPaintExtent,
                held: _held,
                heirOf: _heirOf,
              ),
              before,
            )
          : _keepPlace(before);
      _noteWindow();
      if (move.abs() > precisionErrorTolerance) {
        geometry = SliverGeometry(scrollOffsetCorrection: move);
        return;
      }
    }
    super.performLayout();
    _noteWindow();
  }

  void _noteWindow() {
    _start = constraints.precedingScrollExtent;
    _view = constraints.viewportMainAxisExtent;
    _width = constraints.crossAxisExtent;
  }

  /// How far the page has to move for a row to stay where it is as the rows of
  /// [before] lie differently in several columns, or in a window of another width:
  /// the one with focus, or else the one that stayed last, or the first in view.
  /// So a window that is dragged wide and back ends where it began. What stands
  /// over the rows can have changed with it: a small one has the page's header
  /// outside the scroll view.
  double _keepPlace(RowsLayout before) {
    final page = this.page, now = _rows.layout;
    if (page == null || !page.hasPixels) return 0;
    final at = page.pixels, from = at - _start;
    final seen = before.between(from, from + _view);
    final held = seen.contains(_held) ? _held : null;
    // The arrows can have gone on from it without a scroll.
    final kept = held == null || held == _kept?.key ? _kept : null;
    final isSame =
        before.columns == now.columns && _width == constraints.crossAxisExtent;
    final ({String was, String now})? anchor;
    if (isSame) {
      anchor = anchorOf(
        before: before,
        now: now,
        from: from,
        to: from + _view,
        held: held,
        heirOf: _heirOf,
        kept: kept?.key,
      );
    } else if (kept != null && now.placeOf(kept.key) != null) {
      anchor = (was: kept.key, now: kept.key);
    } else if (held != null) {
      final heir = now.placeOf(held) != null ? held : _heirOf?.call(held);
      anchor = heir == null || now.placeOf(heir) == null
          ? null
          : (was: held, now: heir);
    } else {
      final still = seen.where((key) => now.placeOf(key) != null);
      // At the top of the page its head stays.
      final key = from <= precisionErrorTolerance
          ? null
          : still
                    .where(
                      (key) =>
                          before.startOf(key)! >=
                          from - precisionErrorTolerance,
                    )
                    .firstOrNull ??
                still.firstOrNull;
      anchor = key == null ? null : (was: key, now: key);
    }
    if (anchor == null) {
      _kept = null;
      return 0;
    }
    final stood = before.startOf(anchor.was)! - from;
    // Only another width brings it back to where it was before the first one: the
    // end of the page can have held it elsewhere since, and there the person
    // sees it.
    final first = kept != null && anchor.was == kept.key ? kept.below : stood;
    final below = isSame ? stood : first;
    // In a window that is lower now it may not go out of sight, or focus would go
    // from it.
    final view = constraints.viewportMainAxisExtent;
    final reach = isSame && view == _view
        ? below
        : math.max(view - now.extentAt(now.placeOf(anchor.now)!), 0);
    final start = constraints.precedingScrollExtent + now.startOf(anchor.now)!;
    final move = _within(start - math.min(below, reach) - at, before);
    // Where the end of the page has moved it now, in the same columns, is its
    // place from here on.
    final moved = isSame ? start - (at + move) - stood : 0;
    _kept = (key: anchor.now, below: first + moved, at: at + move);
    return move;
  }

  /// [move] as far as the page goes, now that its rows lie differently than
  /// [before]. Past its end there would be nothing to see, until the page has
  /// glided back.
  double _within(double move, RowsLayout before) {
    final page = this.page, end = _end;
    if (page == null || end == null || !page.hasPixels) return move;
    final at = page.pixels;
    if (end > 0) _under = end - (_start + before.extent - _view);
    // A page that is pulled past its end stays pulled as far.
    final last =
        math.max(
          constraints.precedingScrollExtent +
              _rows.layout.extent +
              _under -
              constraints.viewportMainAxisExtent,
          0.0,
        ) +
        math.max(at - end, 0.0);
    return move.clamp(
      -math.max(at, 0.0),
      math.max(last - at, -math.max(at, 0.0)),
    );
  }
}
