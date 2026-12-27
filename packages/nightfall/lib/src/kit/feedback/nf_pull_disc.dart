import 'dart:math' as math;

import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/foundation.dart' show Listenable, immutable;
import 'package:flutter/widgets.dart'
    show
        Canvas,
        Color,
        CustomPainter,
        Offset,
        Paint,
        PaintingStyle,
        Path,
        Rect,
        Size;

/// The disc of a pull to refresh, as Chrome's on Android is (the owner, 29 December
/// 2026): how far it comes down with the finger, its arrow as it grows and turns, and
/// the arc that turns while the page asks. The figures are read from a recording of
/// Chrome 133 and are those of Android's own `SwipeRefreshLayout`.
///
/// How big the disc is.
const double kPullDisc = 40;

/// How far the disc comes down before a finger that lets go asks the page: a pull of
/// twice that, as the disc goes half as far as the finger.
const double kPullWay = 64;

/// How far down the disc's top is while the page asks.
const double kPullRest = kPullWay - kPullDisc;

/// How far down the disc's top can be pulled.
const double kPullMost = kPullRest + kPullWay;

/// The arc's middle line, and the arrow at its end.
const double _radius = 8.75;
const double _arrowWide = 10;
const double _arrowHigh = 5;

/// The arc at its longest and at its shortest, as parts of a circle.
const double _long = 0.8;
const double _short = 0.01;

/// How long the arc takes to grow and to shrink again, in seconds; how much it grows,
/// and so how far its start moves on in that; and how far the whole of it turns.
const double _cycle = 1.332;
const double _grows = _long - 2 * _short;
const double _ringTurns = 0.21;
const double _allTurns = 0.6;

/// The arc on the disc: where it begins and how long it is, in circles from three
/// o'clock on, and how big the arrow at its end is, from 0, none, to 1.
typedef PullArc = ({double start, double sweep, double arrow});

/// No arc: an empty disc.
const PullArc kPullNoArc = (start: 0, sweep: 0, arrow: 0);

/// Whether a finger that lets go of the disc after a pull of [finger] asks the page.
bool pullAsks(double finger) => finger / 2 >= kPullWay;

/// How far past the asking point a pull of [finger] is, from 0 to 0.5: it gets harder.
double _pastOf(double finger) {
  final over = ((finger / 2 - kPullWay) / kPullWay).clamp(0.0, 2.0);
  return 2 * (over / 4 - over * over / 16);
}

/// Where the disc's top is under a pull of [finger].
double pullTopOf(double finger) =>
    -kPullDisc +
    math.min(finger / 2, kPullWay) +
    2 * kPullWay * _pastOf(finger);

/// The arc under a pull of [finger]: it comes once the disc is well in sight, and grows
/// and turns until a finger that lets go asks; after that it only turns.
PullArc pullArcOf(double finger) {
  final way = math.min(1.0, finger / 2 / kPullWay);
  final grown = math.max(0.0, way - 0.4) * 5 / 3;
  return (
    start: (-0.25 + 0.4 * grown + 2 * _pastOf(finger)) / 2,
    sweep: _long * grown,
    arrow: grown,
  );
}

/// The arc [seconds] after it began to turn by itself, from [held], as the finger let go
/// of it: what there is of it shrinks to its end first, and then it grows and shrinks for
/// as long as it takes.
PullArc turningArcOf(PullArc held, double seconds) {
  var start = held.start, left = seconds;
  if (held.sweep > _short) {
    const shrinks = _cycle / 2;
    // To the next whole place of the ring, so that it goes on from there.
    final on = (held.start / _long).floor() + 1 - held.start;
    final gone = held.sweep - _short;
    if (left < shrinks) {
      final part = left / shrinks;
      return (
        start: held.start + (gone + on) * part,
        sweep: held.sweep - gone * part,
        arrow: 0,
      );
    }
    left -= shrinks;
    start += gone + on;
  }
  final cycles = left / _cycle, whole = cycles.floor(), part = cycles - whole;
  start += (_grows + _ringTurns) * whole;
  final turned = _ringTurns * part + _allTurns * cycles;
  if (part < 0.5) {
    final sweep = _short + _grows * Curves.fastOutSlowIn.transform(part * 2);
    return (start: start + turned, sweep: sweep, arrow: 0);
  }
  final sweep =
      _short + _grows * (1 - Curves.fastOutSlowIn.transform(part * 2 - 1));
  return (
    start: start + turned + _short + _grows - sweep,
    sweep: sweep,
    arrow: 0,
  );
}

/// How the disc looks now: how far down its top is, how big it is, its arc, and how
/// strong the arc is.
@immutable
class PullLook {
  const PullLook({
    required this.top,
    this.scale = 1,
    this.arc = kPullNoArc,
    this.ink = 1,
  });

  final double top;
  final double scale;
  final PullArc arc;
  final double ink;
}

/// Paints the disc as [look] says, anew whenever [repaint] speaks. It comes out from the
/// top of its box. Chrome's is cut there by its toolbar; here a page's header lies bare
/// over the page, often over a picture, and a cut with no edge to be seen looks broken.
/// So the disc grows out of that line instead, as Android has it for such a place: a
/// whole one, as high as what of it is out.
class PullDiscPainter extends CustomPainter {
  PullDiscPainter({
    required Listenable repaint,
    required this.look,
    required this.disc,
    required this.arc,
    required this.stroke,
  }) : super(repaint: repaint);

  final PullLook Function() look;
  final Color disc;
  final Color arc;

  /// How thick the arc is.
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final now = look();
    if (now.scale <= 0 || now.top <= -kPullDisc) return;
    const middle = kPullDisc / 2;
    final out = math.min(1.0, now.top / kPullDisc + 1);
    canvas
      ..save()
      ..translate(size.width / 2, math.max(0.0, now.top) + middle * out)
      ..scale(now.scale * out)
      ..drawCircle(Offset.zero, middle, Paint()..color = disc);
    if (now.arc.sweep > 0) {
      const circle = 2 * math.pi;
      final start = now.arc.start * circle, sweep = now.arc.sweep * circle;
      final colour = arc.withValues(alpha: arc.a * now.ink);
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: _radius),
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = colour,
      );
      if (now.arc.arrow > 0) {
        final half = _arrowWide / 2 * now.arc.arrow;
        canvas
          ..rotate(start + sweep)
          ..drawPath(
            Path()
              ..moveTo(_radius - half, 0)
              ..lineTo(_radius + half, 0)
              ..lineTo(_radius, _arrowHigh * now.arc.arrow)
              ..close(),
            Paint()..color = colour,
          );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PullDiscPainter oldDelegate) =>
      oldDelegate.disc != disc ||
      oldDelegate.arc != arc ||
      oldDelegate.stroke != stroke;

  @override
  bool shouldRebuildSemantics(PullDiscPainter oldDelegate) => false;
}
