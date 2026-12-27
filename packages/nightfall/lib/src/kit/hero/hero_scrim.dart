import 'dart:math' as math;
import 'dart:ui' show Size;

import '../../tokens/nf_over_art.dart' show NfOverArt;
import 'hero_layout.dart' show HeroFrame, HeroLayout;
import 'soft_curve.dart' show softCurve;

/// A stop of the hero's scrim, which is black: how dark it is, `alpha`, at the
/// fraction `at` of the way down the art or, for the darkening from the start,
/// across it.
///
/// Internal to the hero, as all of this library is: the barrel does not export
/// it.
typedef HeroScrimStop = ({double at, double alpha});

/// The part of the art's height at its foot over which it goes over into the
/// page, which is black.
const double _foot = 1 / 6;

/// How a shade runs out: slowly at both ends, in this many straight steps.
const int _steps = 8;

/// A shade between two places of a gradient, [from] and [to], which runs from
/// the first's alpha to the second's slowly at both ends.
List<HeroScrimStop> softShade(HeroScrimStop from, HeroScrimStop to) => [
  for (var i = 0; i <= _steps; i++)
    (
      at: from.at + (to.at - from.at) * i / _steps,
      alpha: from.alpha + (to.alpha - from.alpha) * _eased(i / _steps),
    ),
];

double _eased(double t) => t * t * (3 - 2 * t);

/// Where the words of one slide stand on the art, in dp: how far down it the
/// [title] begins, its lines' or its logo's own, and the small words under it, the
/// meta row's, [small], or where a slide has none, the title's foot; and how far in
/// from its start each of the two ends, 0 for none.
typedef HeroWords = ({
  double title,
  double small,
  double titleEnd,
  double smallEnd,
});

/// What lies between [from] and [to], [t] of the way.
HeroWords heroWordsBetween(HeroWords from, HeroWords to, double t) {
  double at(double a, double b) => a + (b - a) * t;
  return (
    title: at(from.title, to.title),
    small: at(from.small, to.small),
    titleEnd: at(from.titleEnd, to.titleEnd),
    smallEnd: at(from.smallEnd, to.smallEnd),
  );
}

/// The shade down a hero's art of [layout] whose slide has [words] (the owner, 26
/// December 2026: "the carousel shade is also too much", and no black rim round
/// what stands on it): the stops of a gradient, from 0 to 1. Each of these is one
/// soft curve ([softCurve]), they lie over each other, and there is none over the
/// rest.
///
/// - **At the top,** under the system's bar down to its foot, [bar], and under what
///   the screen lays there: small words that end at [smallAbove] and large ones, a
///   wordmark say, that end at [above], 0 for none. It is gone 82 dp under them.
/// - **Behind the words, from below,** where they are as wide as the art, on a
///   phone held upright: it begins 90 dp above the title. Anywhere else the shade
///   behind them comes from the start side ([sideShadeOf]).
/// - **At the foot,** where the art goes over into the page: from none a sixth
///   of its height above it to black, on a phone held upright a part of the shade
///   behind the words. A TV's card has an edge there, and none.
///
/// Under small words it is as dark as they need on a plain white picture, 4.5:1,
/// and under large ones, 3:1 (`NfOverArt`).
List<HeroScrimStop> heroShadeOf({
  required HeroLayout layout,
  required HeroWords words,
  double bar = 0,
  double above = 0,
  double smallAbove = 0,
}) {
  final height = layout.art.height;
  List<HeroScrimStop> curve(List<(double, double)> points) => softCurve([
    for (final (down, alpha) in points) (at: down / height, alpha: alpha),
  ]);
  if (layout.frame == HeroFrame.tv) {
    return const [(at: 0, alpha: 0), (at: 1, alpha: 0)];
  }
  final small = math.max(bar, smallAbove);
  final large = [above, 2 * bar, if (small > 0) small + 24].reduce(math.max);
  final actions = height - layout.lift - layout.actionRow;
  final title = math.min(words.title, words.small - 24);
  return _together([
    if (large > 0)
      curve([
        (0, small > 0 ? .60 : .56),
        if (small > 0) (small, .57),
        (large, .45),
        (large + 36, .17),
        (large + 82, 0),
      ]),
    if (layout.frame == HeroFrame.compact)
      curve([
        (title - 90, 0),
        (title - 42, .17),
        (title, .45),
        (words.small, .57),
        (actions + 12, .60),
        (height - layout.lift + 6, .72),
        (height, 1),
      ])
    else
      softCurve(const [(at: 1 - _foot, alpha: 0), (at: 1, alpha: 1)]),
  ]);
}

/// [curves] over each other: the stops of one gradient, from 0 to 1. Where two of
/// them lie it is darker than each, so none of them ends in a corner.
List<HeroScrimStop> _together(List<List<HeroScrimStop>> curves) {
  final places = {
    0.0,
    1.0,
    for (final curve in curves)
      for (final (:at, alpha: _) in curve)
        if (at > 0 && at < 1) at,
  }.toList()..sort();
  return [
    for (final at in places)
      (
        at: at,
        alpha:
            1 -
            curves.fold(1, (left, curve) => left * (1 - _alphaAt(curve, at))),
      ),
  ];
}

/// How the start of a backdrop that is narrower than its art comes out of the
/// black beside it: across the first two fifths of it.
final List<HeroScrimStop> pictureEdge = softShade(
  (at: 0, alpha: 1),
  (at: .4, alpha: 0),
);

/// The shade behind a hero's words that stand at its art's start: at every place as
/// dark as [down] says that far down the art, times what [across] leaves of it that
/// far from the start edge. A title page's picture has the same shape
/// (`titleShadeWords`, `titleShadeBeside`).
typedef HeroSideShade = ({
  List<HeroScrimStop> down,
  List<HeroScrimStop> across,
});

/// The shade behind [words] on [layout], or null for a hero whose words are as wide
/// as its art. It is as large as they are: it comes softly over the title, is as dark
/// there as large words need and from the small ones on as those need, down to the
/// art's foot, and past the end of the longer it runs out as softly.
///
/// So it has no shape of its own to see on a light picture, as an oval had: one that
/// is dark enough in the corner over the title is as dark well above it, and ends there
/// in a rim.
HeroSideShade? sideShadeOf({
  required HeroLayout layout,
  required HeroWords words,
}) {
  if (layout.frame == HeroFrame.compact) return null;
  final Size(:width, :height) = layout.art;
  final title = math.min(words.title, words.small - 24);
  final end = math.max(words.titleEnd, words.smallEnd);
  return (
    down: softCurve([
      (at: (title - _over) / height, alpha: 0),
      (at: (title - _over * .46) / height, alpha: .17),
      (at: title / height, alpha: .45),
      (at: words.small / height, alpha: .57),
      (at: 1, alpha: NfOverArt.shade),
    ]),
    across: softCurve([
      (at: end / width, alpha: 1),
      (at: (end + _past) / width, alpha: 0),
    ], steps: 12),
  );
}

/// How far over the title the shade behind words at the art's start begins, and how
/// far past their end it has run out, in dp: more than on a phone held upright, for
/// there is the room.
const double _over = 140, _past = 200;

/// How dark [curve] is [at] a place: on the straight line between its stops,
/// and as its first or its last beyond them.
double _alphaAt(List<HeroScrimStop> curve, double at) {
  if (at <= curve.first.at) return curve.first.alpha;
  for (final (i, to) in curve.indexed.skip(1)) {
    if (at > to.at) continue;
    final from = curve[i - 1];
    return from.alpha +
        (to.alpha - from.alpha) * (at - from.at) / (to.at - from.at);
  }
  return curve.last.alpha;
}
