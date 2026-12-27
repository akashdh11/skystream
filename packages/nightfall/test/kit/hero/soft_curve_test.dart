// The curve of the shades over a picture (the owner, 26 December 2026): through
// its points, never past them, and with nothing in it that the eye takes for a
// line: no edge, no level part, no band.
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/src/kit/hero/hero_scrim.dart' show HeroScrimStop;
import 'package:nightfall/src/kit/hero/soft_curve.dart';

/// How steep each straight piece is.
List<double> _slopesOf(List<HeroScrimStop> stops) => [
  for (var i = 1; i < stops.length; i++)
    (stops[i].alpha - stops[i - 1].alpha) / (stops[i].at - stops[i - 1].at),
];

void main() {
  const words = [
    (at: .2, alpha: .0),
    (at: .45, alpha: .45),
    (at: .6, alpha: .6),
    (at: .83, alpha: .66),
    (at: 1.0, alpha: 1.0),
  ];
  const bar = [
    (at: .0, alpha: .56),
    (at: .1, alpha: .45),
    (at: .14, alpha: .17),
    (at: .2, alpha: .0),
  ];

  for (final (name, points) in [
    ('down over words', words),
    ('out from an edge', bar),
    (
      'with two points far apart and two close',
      const [
        (at: .0, alpha: .0),
        (at: .9, alpha: .1),
        (at: .91, alpha: .9),
        (at: 1.0, alpha: 1.0),
      ],
    ),
  ]) {
    group(name, () {
      final stops = softCurve(points);

      test('goes through every point, in at least 24 pieces', () {
        expect(stops, containsAllInOrder(points));
        expect(stops.first, points.first);
        expect(stops.last, points.last);
        expect(stops.length, greaterThan(24));
      });

      test('never turns, and is never level on the way', () {
        final isDown = points.first.alpha > points.last.alpha;
        for (final slope in _slopesOf(stops)) {
          expect(isDown ? -slope : slope, greaterThan(0));
        }
        for (var i = 1; i < stops.length; i++) {
          expect(stops[i].at, greaterThan(stops[i - 1].at));
        }
      });

      test('begins and ends flat', () {
        final slopes = _slopesOf(stops);
        final steepest = slopes
            .map((it) => it.abs())
            .reduce((a, b) => a > b ? a : b);
        expect(slopes.first.abs(), lessThan(steepest / 2));
        expect(slopes.last.abs(), lessThan(steepest / 2));
      });
    });
  }

  test(
    'has no bend that the eye takes for a line: finer steps, smaller bends',
    () {
      double sharpest(int steps) {
        final slopes = _slopesOf(softCurve(words, steps: steps));
        return [
          for (var i = 1; i < slopes.length; i++)
            (slopes[i] - slopes[i - 1]).abs(),
        ].reduce((a, b) => a > b ? a : b);
      }

      // A curve with a corner in it would keep that corner however fine it is drawn.
      expect(sharpest(96), lessThan(sharpest(24) * .45));
      expect(sharpest(384), lessThan(sharpest(96) * .45));
    },
  );

  test('turns flat at a point that is darker than both beside it, and is level '
      'only between two that are the same', () {
    final stops = softCurve(const [
      (at: .0, alpha: .2),
      (at: .3, alpha: .6),
      (at: .6, alpha: .6),
      (at: 1.0, alpha: .1),
    ]);
    for (final (:at, :alpha) in stops) {
      expect(alpha, inInclusiveRange(.1, .6));
      if (at >= .3 && at <= .6) expect(alpha, closeTo(.6, 1e-12));
    }
  });

  test('two points are one soft step, and one is itself', () {
    final stops = softCurve(const [(at: 0, alpha: 0), (at: 1, alpha: 1)]);
    expect(stops.length, 25);
    expect(stops[12].alpha, closeTo(.5, 1e-12));
    expect(softCurve(const [(at: .4, alpha: .3)]), const [(at: .4, alpha: .3)]);
  });
}
