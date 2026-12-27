import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart' show RenderSliver, SliverGeometry;
import 'package:flutter/widgets.dart';

/// A sliver of no extent that moves its viewport's offset by [amount], once
/// for each [serial], in the layout it is laid out in: how a list keeps a row
/// in its place on screen as rows are added above it. Search's sections keep
/// their anchor with it (Ruling 2J-25, C-I2), and so do the sources panel's
/// rows (plan 2J-9).
///
/// It gives the move as its geometry's `scrollOffsetCorrection`, which the
/// viewport applies with `ScrollPosition.correctBy` before it lays its slivers
/// out again, in the same frame. So the rows under it are never drawn where
/// the move would put them, and nothing is notified of a scroll. A list puts
/// it first among its slivers, so it is laid out before the rows. Moves asked
/// for before the next layout add up.
class OffsetCorrectionSliver extends LeafRenderObjectWidget {
  const OffsetCorrectionSliver({
    super.key,
    required this.serial,
    required this.amount,
  });

  /// Counts the corrections asked for: a new one moves the offset.
  final int serial;

  /// How far the last correction asked for moves the offset.
  final double amount;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderOffsetCorrection(serial);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderOffsetCorrection).ask(serial, amount);
}

class _RenderOffsetCorrection extends RenderSliver {
  _RenderOffsetCorrection(this._serial);

  int _serial;

  /// The moves not given to the viewport yet, added up.
  double _pending = 0;

  /// Moves the offset by [amount] at the next layout, for a new [serial].
  void ask(int serial, double amount) {
    if (serial == _serial) return;
    _serial = serial;
    _pending += amount;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final pending = _pending;
    _pending = 0;
    geometry = pending.abs() < precisionErrorTolerance
        ? SliverGeometry.zero
        : SliverGeometry(scrollOffsetCorrection: pending);
  }
}
