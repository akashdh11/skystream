import 'dart:math' as math;

import 'hero_scrim.dart' show HeroScrimStop;

/// The stops of a shade that goes softly through [points], whose places grow:
/// one curve, without an edge, a level part between two points that differ, or a
/// band (the owner, 26 December 2026).
///
/// It is a monotone cubic (Fritsch and Carlson): exact at each of the points, never
/// darker or lighter between two of them than they are, and flat where it begins and
/// ends. A gradient draws it in straight pieces, at least [steps] of them, and at
/// least [_least] from one point to the next.
List<HeroScrimStop> softCurve(List<HeroScrimStop> points, {int steps = 24}) {
  if (points.length < 2) return points;
  final last = points.length - 1;
  final widths = [
    for (var i = 0; i < last; i++) points[i + 1].at - points[i].at,
  ];
  assert(widths.every((it) => it > 0), 'the places of $points do not grow');
  final slopes = [
    for (var i = 0; i < last; i++)
      (points[i + 1].alpha - points[i].alpha) / widths[i],
  ];
  // Each point's own slope: none at the ends and at a turn, else the harmonic mean
  // of those beside it, by how wide they are, which can't overshoot.
  final tangents = [
    0.0,
    for (var i = 1; i < last; i++)
      if (slopes[i - 1] * slopes[i] <= 0)
        0.0
      else
        3 *
            (widths[i - 1] + widths[i]) /
            ((2 * widths[i] + widths[i - 1]) / slopes[i - 1] +
                (widths[i] + 2 * widths[i - 1]) / slopes[i]),
    0.0,
  ];
  final all = points.last.at - points.first.at;
  return [
    points.first,
    for (var i = 0; i < last; i++)
      if (math.max(_least, (steps * widths[i] / all).ceil()) case final pieces)
        for (var step = 1; step <= pieces; step++)
          if (step == pieces)
            points[i + 1]
          else
            _between(
              points[i],
              points[i + 1],
              tangents[i] * widths[i],
              tangents[i + 1] * widths[i],
              step / pieces,
            ),
  ];
}

const int _least = 6;

/// The place [t] of the way from [a] to [b], which it leaves and reaches as steeply
/// as [out] and [into] say, over the whole way.
HeroScrimStop _between(
  HeroScrimStop a,
  HeroScrimStop b,
  double out,
  double into,
  double t,
) {
  final square = t * t, cube = square * t;
  return (
    at: a.at + (b.at - a.at) * t,
    alpha:
        a.alpha +
        (b.alpha - a.alpha) * (3 * square - 2 * cube) +
        out * (cube - 2 * square + t) +
        into * (cube - square),
  );
}
