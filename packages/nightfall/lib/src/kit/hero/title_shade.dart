import 'dart:math' as math;
import 'dart:ui' show Color;

import '../../tokens/nf_over_art.dart' show NfOverArt;
import 'hero_scrim.dart' show HeroScrimStop;
import 'soft_curve.dart' show softCurve;

/// Behind the large name, which needs 3:1.
const double _name = .45;

/// Under the system's own signs at the top of a phone's picture, which bring no
/// ground, and need 3:1: so much of their bar's height, for they stand in the
/// middle of it.
const double _signs = .8;

/// The shade under a system's bar [bar] dp high. From the foot of its signs on it
/// runs out over as much again, and over 50 dp at the least: under an Android's low
/// bar it would be a band else.
List<({double down, double alpha})> _underSigns(double bar) {
  final foot = bar * _signs;
  return [
    (down: 0, alpha: .5),
    (down: foot, alpha: .45),
    (down: foot + math.max(bar * .4, 24), alpha: .17),
    (down: foot + math.max(bar, 50), alpha: 0),
  ];
}

/// How far over the name the shade begins at the most, in dp, and at the most as
/// a part of the picture that is clear over it. Under a phone's bar that is
/// little, and some of it has to stay as it is.
const double _over = 140;
const double _overPart = .6;

/// The same beside the picture's subject, which stays clear whatever the words
/// need: there the shade has room to come slowly, and where they begin high up it
/// goes on past the picture's top. At its foot it is hardly darker than the small
/// words need, for the page's black comes there besides.
const double _overBeside = 200;
const double _lowBeside = .66;

/// The part of a picture, at its foot, in which it goes into the page's black
/// where no words as wide as it is stand on it.
const double _foot = 1 / 6;

/// Behind words as wide as the picture the shade goes on from what they need to
/// the page's black, and has come so far this many dp over the foot.
const double _overFoot = 40;
const double _low = .72;

/// How far behind the words beside a picture's subject the shade runs out: this
/// part of the picture's width, and at least so many dp.
const double _behindPart = .22;
const double _behind = 160;

/// How much darker it is at the start edge there than at the words' end.
const double _atStart = 1.05;

/// How far the edge of a picture that begins inside the page takes to come out
/// of the page's black at the most, in dp: far enough for black, shade and
/// picture to be one and not three beside each other. No further than the page's
/// black is wide, so that nothing jumps in a window that is drawn wider than the
/// picture.
const double _edge = 240;

/// How far outside a line's box it is as dark as the line needs, in dp.
const double _around = 2;

/// How far two of a curve's points are apart at the least, in dp. Nearer than
/// that the darker one, which is lower down, does for both.
const double _apart = 8;

/// The shade down a title's picture [height] dp high, over its whole width (the
/// owner, 26 December 2026): none over most of it, and the page's black at its
/// foot alone. With words as wide as it is, whose name begins on it at [name] and
/// whose facts begin at [facts], one curve from over the name to that black.
///
/// The system's signs lie over it down to [bar], 0 for none.
List<HeroScrimStop> titleShadeDown({
  required double height,
  double? name,
  double? facts,
  double bar = 0,
}) {
  final signs = _underSigns(bar);
  return _together([
    if (name != null && facts != null && name < height)
      _behindWords(
        height: height,
        name: name,
        facts: facts,
        run: math.min(
          _over,
          math.max(
            bar * _signs,
            (name - _around - (bar > 0 ? signs[2].down : 0)) * _overPart,
          ),
        ),
        foot: [(up: _overFoot, alpha: _low), (up: 0, alpha: 1)],
      )
    else
      _intoBlack,
    if (bar > 0)
      softCurve([
        for (final (:down, :alpha) in signs) (at: down / height, alpha: alpha),
      ]),
  ]);
}

/// The shade behind words beside the subject of a title's picture [height] dp
/// high ([titleShadeBeside]), which begin at [name], the large ones, and at
/// [facts], the small ones. It comes softly over them, is as dark as they need,
/// and grows a little to the picture's foot, which has the page's black besides.
List<HeroScrimStop> titleShadeWords({
  required double height,
  required double name,
  required double facts,
}) => _together([
  _behindWords(
    height: height,
    name: name,
    facts: facts,
    run: _overBeside,
    foot: [(up: 0, alpha: _lowBeside)],
  ),
]);

/// One curve from nothing, [run] dp over the name, through what each kind of word
/// needs to what the [foot] is to have, each so far up from there.
List<HeroScrimStop> _behindWords({
  required double height,
  required double name,
  required double facts,
  required double run,
  required List<({double up, double alpha})> foot,
}) {
  final top = name - _around;
  final points = <({double down, double alpha})>[];
  for (final point in [
    for (final (:up, :alpha) in foot.reversed)
      (down: height - up, alpha: alpha),
    (down: facts - _around, alpha: NfOverArt.shade),
    (down: top, alpha: _name),
  ]) {
    if (points.isEmpty || points.last.down - point.down >= _apart) {
      points.add(point);
    }
  }
  // Always from nothing, also where the name begins in the foot's own shade.
  points.add((
    down: math.min(top, points.last.down) - math.max(run, _apart),
    alpha: 0,
  ));
  return softCurve([
    for (final (:down, :alpha) in points.reversed)
      (at: down / height, alpha: alpha),
  ]);
}

/// How much of the shade behind the words is left across a title's picture
/// [width] dp wide, from its start edge, where they stand beside its subject: all
/// of it at [wordsEnd], a little more before that, and from there it runs out.
List<HeroScrimStop> titleShadeBeside({
  required double width,
  required double wordsEnd,
}) {
  final end = wordsEnd + _around;
  return softCurve([
    if (end >= _apart) (at: 0, alpha: _atStart),
    (at: end / width, alpha: 1),
    (at: (end + math.max(_behind, width * _behindPart)) / width, alpha: 0),
  ]);
}

/// The shade at the start edge of a title's picture [width] dp wide that begins
/// [start] inside the page: it comes out of the page's black there.
List<HeroScrimStop> titleShadeEdge({
  required double width,
  required double start,
}) => _together([
  softCurve([
    (at: 0, alpha: 1),
    (at: math.min(_edge, start) / width, alpha: 0),
  ]),
]);

/// The shade across a title's picture that has something else beside its end
/// edge: there it goes into the page's black.
List<HeroScrimStop> titleShadeAcross() => _intoBlack;

final List<HeroScrimStop> _intoBlack = softCurve([
  (at: 1 - _foot, alpha: 0),
  (at: 1, alpha: 1),
]);

/// [stops] for a page whose picture goes into [ground], a soft colour, and not into
/// black: that shines through them, so they are a little darker halfway, by as much
/// as lets the words on them read as well. Where there is none, and where it is
/// whole, they stay as they are.
List<HeroScrimStop> shadeInto(Color ground, List<HeroScrimStop> stops) {
  final light = ground.computeLuminance();
  if (light == 0) return stops;
  // How light it is as a grey, which is what a shade adds to a white picture.
  final grey = light <= .0031308
      ? 12.92 * light
      : 1.055 * math.pow(light, 1 / 2.4) - .055;
  return [
    for (final (:at, :alpha) in stops)
      (
        at: at,
        alpha: alpha <= 0 || alpha >= 1
            ? alpha
            : alpha + 2 * grey * alpha * (1 - alpha),
      ),
  ];
}

/// All of [curves] over each other, as so many gradients would be: the stops of
/// one, from 0 to 1. Where they meet there is no corner, as there would be in the
/// darkest of them.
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
            curves.fold(1.0, (left, curve) => left * (1 - _alphaOf(curve, at))),
      ),
  ];
}

/// How dark [curve] is at [at]. Beyond its stops it goes on as its first and its
/// last.
double _alphaOf(List<HeroScrimStop> curve, double at) {
  final next = curve.indexWhere((stop) => stop.at >= at);
  if (next < 0) return curve.last.alpha;
  if (next == 0) return curve.first.alpha;
  final from = curve[next - 1], to = curve[next];
  return from.alpha +
      (to.alpha - from.alpha) * (at - from.at) / (to.at - from.at);
}
