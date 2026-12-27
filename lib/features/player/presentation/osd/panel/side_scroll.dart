import 'dart:math' as math;

/// A row of tabs or chips that is wider than its place, and scrolls sideways in
/// it. All of it is in dp from the side where the script starts.
final class SideScroll {
  double _from = 0;
  String? _wish;

  /// What was brought to the middle last, as long as nobody moved on from it, and how
  /// wide the row and its place were.
  String? _middle;
  (double, double)? _was;

  /// How much of the row lies before its place, and after it.
  double get before => _from;
  double get after => _after;
  double _after = 0;

  /// Moves on by [dp], towards the end or, with less than nothing, the start.
  void by(double dp) {
    _from += dp;
    _wish = _middle = null;
  }

  /// Brings the one of [key] to the middle.
  void show(String key) => _wish = _middle = key;

  /// Where each of [widths] begins, with [gap] between them, in a place [room]
  /// wide. With [holds] the one in the middle stays there as the place or the row
  /// changes.
  Map<String, double> lay(
    Map<String, double> widths, {
    double gap = 0,
    required double room,
    bool holds = false,
  }) {
    final starts = <String, double>{};
    var end = 0.0;
    for (final MapEntry(:key, value: width) in widths.entries) {
      starts[key] = end;
      end += width + gap;
    }
    final now = (end, room);
    if (holds && now != _was) _wish ??= _middle;
    _was = now;
    if (starts[_wish] case final start?) {
      _from = start + widths[_wish]! / 2 - room / 2;
    }
    _wish = null;
    final most = math.max(0.0, end - gap - room);
    _from = _from.clamp(0, most);
    _after = most - _from;
    return {
      for (final MapEntry(:key, value: start) in starts.entries)
        key: start - _from,
    };
  }
}
