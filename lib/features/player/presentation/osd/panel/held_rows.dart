import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;

/// A row that shows: its place in the list, and its upper edge and height, in dp
/// from the view's upper edge.
typedef ShownRow = ({int index, double top, double height});

/// Where the rows of a long list stand on mpv's screen, as `HeldList` places them
/// in the app's own window.
///
/// The rows are as high as they want to be. Only those that show are measured,
/// and it is one of them that the others are placed from. So five hundred rows
/// cost what the dozen in view costs, and what a person looks at stays where it is
/// while other rows come, go and grow:
///
/// - the row with the focus, if it shows;
/// - else the first that starts in the view. A list at its very top stays there.
///
/// Nothing glides: a step of the wheel, or a row that the focus comes to, is there
/// with the next picture. A row just out of view comes in at the edge it is
/// beyond, with a bit of its neighbour.
final class HeldRows {
  List<String> _keys = const [];
  Map<String, int> _places = const {};

  /// The rows that showed last, each with its upper edge.
  List<(String, double)> _shown = const [];
  bool _isAtTop = true;

  double _by = 0;
  String? _wish;

  List<String> get keys => _keys;
  int? placeOf(String? key) => _places[key];

  /// Whether [key]'s row showed in the last picture.
  bool shows(String? key) => _shown.any((row) => row.$1 == key);

  /// The rows from now on. No two have one key. The first ones there are open on
  /// [opensOn] in the middle of the view, or at the top.
  void update(List<String> keys, {String? opensOn}) {
    if (listEquals(keys, _keys)) return;
    final was = _keys;
    _keys = keys;
    _places = {for (final (index, key) in keys.indexed) key: index};
    assert(_places.length == keys.length, 'two rows have one key in $keys');
    if (was.isEmpty) {
      _shown = const [];
      _wish = opensOn;
    }
    _shown = [for (final (key, top) in _shown) ?_withHeir(was, key, top)];
    if (!_places.containsKey(_wish)) _wish = heirOf(_wish, was);
  }

  (String, double)? _withHeir(List<String> was, String key, double top) {
    final heir = heirOf(key, was);
    return heir == null ? null : (heir, top);
  }

  /// The row that stands for [key] now: itself, or when it has gone the next one
  /// of those that there [were] which is still here, else the one before.
  String? heirOf(String? key, List<String> were) {
    if (key == null || _places.containsKey(key)) return key;
    final from = were.indexOf(key);
    if (from < 0) return null;
    return were.skip(from + 1).where(_places.containsKey).firstOrNull ??
        were.take(from).where(_places.containsKey).lastOrNull;
  }

  /// Moves on by [dp], down the list or, with less than nothing, up.
  void scrollBy(double dp) {
    _by += dp;
    _wish = null;
  }

  /// Brings the row of [key] into view.
  void show(String key) => _wish = key;

  /// Places the rows in a [view] so high, with this much room [above] the first
  /// and [below] the last. [edge] is how much of a neighbour shows beside a row
  /// that was asked for. [heightOf] is asked of the rows that show, and of a few
  /// beside them.
  List<ShownRow> lay({
    required double view,
    double above = 0,
    double below = 0,
    double edge = 0,
    required double Function(int index) heightOf,
    String? focused,
  }) {
    final wish = _places[_wish];
    _wish = null;
    final by = _by;
    _by = 0;
    if (_keys.isEmpty) {
      _shown = const [];
      _isAtTop = true;
      return const [];
    }
    final heights = <int, double>{};
    double high(int index) => heights[index] ??= heightOf(index);
    List<ShownRow> from(int index, double top) =>
        _from(index, top, high, view: view, above: above, below: below);
    List<ShownRow> inMiddle(int index) => from(index, (view - high(index)) / 2);

    List<ShownRow> rows;
    if (_shown.isEmpty) {
      rows = wish == null ? from(0, above) : inMiddle(wish);
    } else {
      final held = _shown.where((row) => row.$1 == focused).firstOrNull;
      final (index, top) = held == null && _isAtTop && by == 0
          ? (0, above)
          : switch (held ?? _firstShown) {
              (final key, final top) => (_places[key]!, top),
            };
      rows = from(index, top - by);
      if (wish != null) {
        final row = rows.where((row) => row.index == wish).firstOrNull;
        if (row == null) {
          rows = inMiddle(wish);
        } else {
          final off = _offOf(row, view, above, below, edge);
          if (off != 0) rows = from(wish, row.top - off);
        }
      }
    }
    _shown = [for (final row in rows) (_keys[row.index], row.top)];
    _isAtTop = rows.first.index == 0 && rows.first.top >= above;
    return rows;
  }

  (String, double) get _firstShown =>
      _shown.where((row) => row.$2 >= 0).firstOrNull ?? _shown.first;

  /// How far the list has to go for all of [row] to show, with an edge of its
  /// neighbours, or for the first one with all that is over it.
  double _offOf(
    ShownRow row,
    double view,
    double above,
    double below,
    double edge,
  ) {
    final isLast = row.index == _keys.length - 1;
    final start = row.top - (row.index == 0 ? above : edge);
    final end = row.top + row.height + (isLast ? below : edge);
    if (start < 0) return start;
    // Where not all of it fits, its beginning shows.
    return end > view ? math.min(end - view, start) : 0;
  }

  /// The rows in view when the one at [index] stands at [top]; but the list
  /// begins no lower than its first row can, and ends no higher than it has to.
  List<ShownRow> _from(
    int index,
    double top,
    double Function(int index) high, {
    required double view,
    required double above,
    required double below,
  }) {
    var first = index;
    var y = top;
    void up() {
      while (y > 0 && first > 0) {
        first--;
        y -= high(first);
      }
      if (first == 0 && y > above) y = above;
    }

    up();
    final rows = <ShownRow>[];
    double fill() {
      rows.clear();
      var end = y;
      for (var at = first; at < _keys.length && end < view; at++) {
        rows.add((index: at, top: end, height: high(at)));
        end += high(at);
      }
      return end;
    }

    final end = fill();
    final isWhole = rows.isEmpty || rows.last.index == _keys.length - 1;
    if (isWhole && end + below < view) {
      y += view - below - end;
      up();
      fill();
    }
    // What is over the view's upper edge altogether.
    while (rows.length > 1 && rows.first.top + rows.first.height <= 0) {
      rows.removeAt(0);
    }
    return rows;
  }
}
