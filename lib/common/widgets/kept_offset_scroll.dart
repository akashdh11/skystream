/// A scroll that comes back at a kept offset (plan 3E, Ruling 3E-32; plan 3G,
/// Rulings 3G-67 and 3G-102): the grid page's, for a list that came back from
/// the kept lists, and Search's results', at the place kept for their query.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// The controller of a scroll view that comes back at a kept offset: its
/// position starts at [initialScrollOffset], and never past the end of what
/// the view draws ([_KeptOffsetPosition]). It keeps no offset in a page's
/// storage of its own: the screen keeps its place.
///
/// The offset is given as it is made, or set later until the controller
/// makes its position, as the view's first build does: so a screen that
/// works out where to start at that build, as Search's list does from the
/// sections it then lays out (Ruling 3G-122), still has its first frame
/// drawn there. Setting it once the position is made is a mistake, caught in
/// a debug build: the position has already started.
class KeptOffsetController extends ScrollController {
  /// A controller whose position starts at [offset].
  KeptOffsetController(double offset)
    : _offset = offset,
      super(initialScrollOffset: offset, keepScrollOffset: false);

  double _offset;

  /// Whether the controller has made a position, which started at the
  /// offset then given.
  bool _made = false;

  @override
  double get initialScrollOffset => _offset;

  /// Gives the offset the position starts at, before the controller makes
  /// it.
  set initialScrollOffset(double value) {
    assert(
      !_made,
      'The offset was set after the controller had made its position, which '
      'started at $_offset.',
    );
    _offset = value;
  }

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    _made = true;
    return _KeptOffsetPosition(
      physics: physics,
      context: context,
      initialPixels: initialScrollOffset,
      keepScrollOffset: keepScrollOffset,
      oldPosition: oldPosition,
      debugLabel: debugLabel,
    );
  }
}

/// A position that starts at a kept offset, and at the view's end when that
/// offset lies past it: as a grid kept with a footer that the kept list
/// doesn't draw does, a next page's spinner or "Couldn't load more" (Ruling
/// 3E-32), or Search's list after a section that searched as Search went
/// answered none while it was away, and collapsed.
///
/// The end is taken at the first layout, before its extents are, so the
/// first frame lays the view out at its end. Nothing springs back from past
/// it, under Reduce Motion or not, and no scroll notification is sent from
/// inside that layout. Later layouts are the platform's, as ever.
class _KeptOffsetPosition extends ScrollPositionWithSingleContext {
  _KeptOffsetPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  /// Whether the extents of the first layout are still to come.
  bool _first = true;

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    if (_first) {
      _first = false;
      final end = math.max(minScrollExtent, maxScrollExtent);
      if (hasPixels && pixels > end) {
        // A layout-time correction: the viewport lays itself out again at
        // the end, and only then are the extents taken.
        correctBy(end - pixels);
        return false;
      }
    }
    return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
  }
}
