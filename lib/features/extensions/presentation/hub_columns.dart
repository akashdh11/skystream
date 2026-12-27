import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show immutable, listEquals, precisionErrorTolerance;
import 'package:flutter/rendering.dart'
    show
        SliverConstraints,
        SliverGridDelegate,
        SliverGridGeometry,
        SliverGridLayout,
        axisDirectionIsReversed;
import 'package:skystream/features/extensions/presentation/hub_layout.dart';

/// Where the lines of a list lie in [columns] beside each other, on a monitor
/// with the room (owner's point 5, part 3): its extensions in pairs, from the
/// start to the end and then down, each pair as high as the higher one. A caption
/// and whatever else isn't one of many has the whole width.
///
/// Every place is known before a line is built, as in the list of one column
/// (`SliverRowList`).
@immutable
final class HubColumns {
  /// The places of [lines], which are as high as [heights] says. With [divider] a
  /// pair of rows that another one follows has a line under it, that high.
  factory HubColumns.of(
    List<HubLine> lines,
    List<double> heights, {
    required int columns,
    double divider = 0,
  }) {
    final places = <HubPlaceInColumns>[];
    var top = 0.0;
    for (var at = 0; at < lines.length;) {
      if (!isOneOfMany(lines[at])) {
        final height = heights[at];
        places.add((top: top, height: height, column: null, isLast: false));
        top += height;
        at++;
        continue;
      }
      var end = at + 1;
      while (end < lines.length &&
          end < at + columns &&
          isOneOfMany(lines[end])) {
        end++;
      }
      final goesOn = end < lines.length && isOneOfMany(lines[end]);
      var height = heights[at];
      for (var i = at + 1; i < end; i++) {
        height = math.max(height, heights[i]);
      }
      if (goesOn) height += divider;
      for (var i = at; i < end; i++) {
        places.add((top: top, height: height, column: i - at, isLast: !goesOn));
      }
      top += height;
      at = end;
    }
    return HubColumns._(columns, places, top);
  }

  HubColumns._(this.columns, this.places, this.end);

  /// How many columns a repository's extensions stand in, in a list [width] wide
  /// beside another one: two on a large monitor, where one would leave half of each
  /// row empty.
  static int countIn(double width) => width >= 1040 ? 2 : 1;

  final int columns;

  /// Each line's place, in the list's order: its top, its height with the line
  /// under it, its column or null for the whole width, and whether no pair
  /// follows its own.
  final List<HubPlaceInColumns> places;

  /// Where the last one ends.
  final double end;

  /// Whether [line] is one of many that stand beside each other: an extension's
  /// row, or a line of the page's own that isn't wide.
  static bool isOneOfMany(HubLine line) => switch (line.kind) {
    HubLineKind.row || HubLineKind.still => true,
    HubLineKind.own => !line.isWide,
    HubLineKind.caption ||
    HubLineKind.installed ||
    HubLineKind.nothing => false,
  };

  /// How far each line takes the list on: a pair does it with its last one. Added
  /// up they are where each line begins, as in a list of one column.
  late final List<double> steps = [
    for (final (at, place) in places.indexed)
      (at + 1 < places.length ? places[at + 1].top : end) - place.top,
  ];

  @override
  bool operator ==(Object other) =>
      other is HubColumns &&
      other.columns == columns &&
      other.end == end &&
      listEquals(other.places, places);

  @override
  int get hashCode => Object.hash(columns, end, places.length);
}

/// One line's place ([HubColumns.places]).
typedef HubPlaceInColumns = ({
  double top,
  double height,
  int? column,
  bool isLast,
});

/// Lays a list by its [places], its columns [gap] apart.
class HubColumnsDelegate extends SliverGridDelegate {
  const HubColumnsDelegate(this.places, {required this.gap});

  final HubColumns places;
  final double gap;

  /// How wide a column is of [columns] in [width].
  static double widthOf(double width, int columns, double gap) =>
      (width - gap * (columns - 1)) / columns;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) =>
      _HubColumnsLayout(
        places,
        constraints.crossAxisExtent,
        gap,
        isReversed: axisDirectionIsReversed(constraints.crossAxisDirection),
      );

  @override
  bool shouldRelayout(HubColumnsDelegate oldDelegate) =>
      oldDelegate.gap != gap || oldDelegate.places != places;
}

class _HubColumnsLayout extends SliverGridLayout {
  const _HubColumnsLayout(
    this.of,
    this.width,
    this.gap, {
    required this.isReversed,
  });

  final HubColumns of;
  final double width;
  final double gap;

  /// Whether the page is read from the right: the first column stands there.
  final bool isReversed;

  List<HubPlaceInColumns> get _places => of.places;

  /// The first line that ends past [scrollOffset].
  @override
  int getMinChildIndexForScrollOffset(double scrollOffset) {
    var index = 0;
    while (index < _places.length - 1 &&
        _places[index].top + _places[index].height <=
            scrollOffset + precisionErrorTolerance) {
      index++;
    }
    return index;
  }

  /// The last line that begins before [scrollOffset].
  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset) {
    var index = _places.length - 1;
    while (index > 0 &&
        _places[index].top >= scrollOffset - precisionErrorTolerance) {
      index--;
    }
    return math.max(0, index);
  }

  @override
  SliverGridGeometry getGeometryForChildIndex(int index) {
    final place = _places[math.min(index, _places.length - 1)];
    final column = place.column;
    final wide = column == null
        ? width
        : HubColumnsDelegate.widthOf(width, of.columns, gap);
    final fromStart = (column ?? 0) * (wide + gap);
    return SliverGridGeometry(
      scrollOffset: place.top,
      // It counts from the left, whichever side the page is read from.
      crossAxisOffset: isReversed ? width - fromStart - wide : fromStart,
      mainAxisExtent: place.height,
      crossAxisExtent: wide,
    );
  }

  @override
  double computeMaxScrollOffset(int childCount) => of.end;
}
