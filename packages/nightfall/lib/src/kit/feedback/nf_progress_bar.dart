import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/painting.dart' show Radius, StrokeCap, TextDirection;
import 'package:flutter/rendering.dart' show CustomPainter;
import 'package:flutter/widgets.dart'
    show
        BuildContext,
        Canvas,
        Color,
        CustomPaint,
        Directionality,
        Offset,
        Paint,
        RRect,
        RepaintBoundary,
        Semantics,
        Size,
        SizedBox,
        StatelessWidget,
        Widget;

import '../../adaptive/adaptive_types.dart' show DeviceClass;
import '../../tokens/nf_tokens.dart' show NfContext;
import '../../tokens/nf_units.dart' show tvPx;

/// How high the bar is on a surface: 4 dp, and on a TV the board's 6 px.
const double _height = 4;

/// How far something has come (plan 4A; AA §5): what was watched of a title, a
/// download, a search that asks many add-ons.
///
/// A line of the accent on a track, 4 dp high (3 on a TV), its ends round, as
/// wide as its parent lets it be. It fills from its start, so from the right
/// where people read that way. [value] is held between 0 and 1. What has begun
/// shows at the least as a dot, so it never looks like nothing. Under way with
/// no end in sight, as a download whose size nobody knows, is a [value] of
/// null: dashes the whole way.
///
/// A new [value] draws the bar once more, in a layer of its own, and nothing
/// round it; it lays nothing out. The bar never moves by itself, neither to a
/// new value nor without one: a download would keep a weak TV drawing for as
/// long as it runs.
///
/// [onArt] it lies along the lower edge of a picture instead ([paintOnArt]).
///
/// Beside a text that says how far it is, the bar is silent to a screen reader.
/// Alone it takes a [label] and, where the end is known, a [valueLabel].
class NfProgressBar extends StatelessWidget {
  /// A bar filled to [value].
  const NfProgressBar({
    super.key,
    required this.value,
    this.label,
    this.valueLabel,
    this.onArt = false,
  }) : assert(
         label != null || valueLabel == null,
         'a screen reader hears what a bar measures before how far it is',
       ),
       assert(
         label == null || valueLabel != null || value == null,
         'a screen reader hears how far it is, when that is known',
       );

  /// How far: 0 is nothing and 1 is all of it. Null is under way, and how far
  /// isn't known.
  final double? value;

  /// What the bar measures, to a screen reader. It is a parameter because the
  /// kit holds no strings.
  final String? label;

  /// How far it is, to a screen reader: "37%", "3 of 8".
  final String? valueLabel;

  /// Whether it lies along the lower edge of a picture, as wide as that, whose
  /// clip cuts it to its corners: `NfSizes.cardBar` high, its ends square, on a
  /// track that stands out on any picture. It has no layer of its own, so a row
  /// of pictures costs a weak TV nothing more; what goes on while somebody looks
  /// isn't drawn this way.
  final bool onArt;

  /// Draws that bar along the lower edge of a picture of the size [art], for one
  /// that paints what lies on it by itself.
  ///
  /// [value] is held between 0 and 1. What has begun reaches at the least as far
  /// as the picture's corner does ([least], its radius), or the corner would cut
  /// it away.
  static void paintOnArt(
    Canvas canvas,
    Size art, {
    required double value,
    required double height,
    required double least,
    required Color track,
    required Color fill,
    required TextDirection direction,
  }) {
    final top = art.height - height;
    final paint = Paint()..color = track;
    canvas.drawRect(Offset(0, top) & Size(art.width, height), paint);
    final length = art.width * shareOnArt(value, art.width, least: least);
    if (length == 0) return;
    final start = switch (direction) {
      TextDirection.ltr => 0.0,
      TextDirection.rtl => art.width - length,
    };
    canvas.drawRect(
      Offset(start, top) & Size(length, height),
      paint..color = fill,
    );
  }

  /// How much of a picture [width] wide its bar fills for [value]: see
  /// [paintOnArt].
  static double shareOnArt(
    double value,
    double width, {
    required double least,
  }) {
    if (value.isNaN || value <= 0 || width <= 0) return 0;
    return math.min(1, math.max(value, least / width));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nf;
    final colors = tokens.colors;
    final drawn = SizedBox(
      width: double.infinity,
      height: onArt
          ? tokens.sizes.cardBar
          : tokens.device == DeviceClass.tv
          ? tvPx(6)
          : _height,
      child: CustomPaint(
        painter: _BarPainter(
          value: switch (value) {
            null => null,
            final value when value.isNaN => 0,
            final value => value.clamp(0.0, 1.0),
          },
          leastOnArt: onArt ? tokens.radii.card : null,
          track: onArt ? colors.barTrackArt : colors.barTrack,
          fill: colors.accent,
          direction: Directionality.of(context),
        ),
      ),
    );
    final bar = onArt ? drawn : RepaintBoundary(child: drawn);
    final label = this.label;
    return label == null
        ? bar
        : Semantics(label: label, value: valueLabel, child: bar);
  }
}

class _BarPainter extends CustomPainter {
  const _BarPainter({
    required this.value,
    required this.leastOnArt,
    required this.track,
    required this.fill,
    required this.direction,
  });

  /// Between 0 and 1, or null for no end in sight.
  final double? value;

  /// The corner of the picture whose lower edge it is, or null on a surface.
  final double? leastOnArt;
  final Color track;
  final Color fill;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final value = this.value;
    if ((value, leastOnArt) case (final value?, final least?)) {
      return NfProgressBar.paintOnArt(
        canvas,
        size,
        value: value,
        height: size.height,
        least: least,
        track: track,
        fill: fill,
        direction: direction,
      );
    }
    final ends = Radius.circular(size.height / 2);
    final paint = Paint()..color = track;
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, ends), paint);
    if (value == null) return _dashes(canvas, size, paint..color = fill);
    if (value == 0) return;
    // A dot at the least.
    final width = math.max(value * size.width, size.height);
    final start = switch (direction) {
      TextDirection.ltr => 0.0,
      TextDirection.rtl => size.width - width,
    };
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset(start, 0) & Size(width, size.height),
        ends,
      ),
      paint..color = fill,
    );
  }

  /// Dashes twice as long as the bar is high, that far apart or a little more,
  /// so that the first begins where the bar does and the last ends with it.
  static void _dashes(Canvas canvas, Size size, Paint paint) {
    final middle = size.height / 2;
    final dash = 2 * size.height;
    final count = math.max(2, (size.width + dash) ~/ (2 * dash));
    final step = (size.width - dash) / (count - 1);
    canvas.drawPoints(
      PointMode.lines,
      [
        // A line's round ends stand half its width outside it.
        for (var i = 0; i < count; i++) ...[
          Offset(i * step + middle, middle),
          Offset(i * step + dash - middle, middle),
        ],
      ],
      paint
        ..strokeWidth = size.height
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_BarPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.leastOnArt != leastOnArt ||
      oldDelegate.track != track ||
      oldDelegate.fill != fill ||
      oldDelegate.direction != direction;
}
