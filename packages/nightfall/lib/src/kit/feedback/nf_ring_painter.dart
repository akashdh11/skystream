import 'dart:math' as math;

import 'package:flutter/animation.dart' show Animation;
import 'package:flutter/rendering.dart';

const double _full = 2 * math.pi;
const double _twelveOClock = -math.pi / 2;

/// Paints a ring's track and arc, or a disc in place of both: a download's ring, and the
/// one that says how far a button's film has come. The arc runs clockwise from twelve
/// o'clock, also where people read right to left, as a clock does there. It paints again
/// with [turn], as long as there is one.
class NfRingPainter extends CustomPainter {
  NfRingPainter({
    this.turn,
    required this.progress,
    required this.stroke,
    required this.track,
    required this.arc,
    this.disc,
  }) : super(repaint: turn);

  final Animation<double>? turn;

  /// How much of it is full, or null for a quarter.
  final double? progress;
  final double stroke;
  final Color track, arc;
  final Color? disc;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    if (disc case final disc?) {
      canvas.drawCircle(centre, size.width / 2, Paint()..color = disc);
      return;
    }
    // The strokes lie inside the size.
    final radius = (size.width - stroke) / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawCircle(centre, radius, paint);
    final length = progress ?? 0.25;
    if (length == 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: radius),
      _twelveOClock + (turn?.value ?? 0) * _full,
      length * _full,
      false,
      paint
        ..color = arc
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(NfRingPainter oldDelegate) =>
      oldDelegate.turn != turn ||
      oldDelegate.progress != progress ||
      oldDelegate.stroke != stroke ||
      oldDelegate.track != track ||
      oldDelegate.arc != arc ||
      oldDelegate.disc != disc;

  @override
  bool shouldRebuildSemantics(NfRingPainter oldDelegate) => false;
}
