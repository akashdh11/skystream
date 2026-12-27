import 'dart:math' show Random;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/focus/spatial_geometry.dart'
    show pickInColumn, pickNearestCentre;

const _src = Rect.fromLTWH(0, 0, 100, 100);
int? _pick(
  Rect from,
  List<Rect> to,
  TraversalDirection d, {
  TextDirection dir = TextDirection.ltr,
}) => pickInDirection(from, to, d, textDirection: dir);

/// A layout and the box a press from [from] must reach: its index in [to], or
/// null when focus must stay.
typedef _Case = ({String name, Rect from, List<Rect> to, int? want});

_Case _c(String name, List<Rect> to, int? want, {Rect from = _src}) =>
    (name: name, from: from, to: to, want: want);

/// [r] reflected top to bottom, so that a layout for Down becomes one for Up.
Rect _flipY(Rect r) => Rect.fromLTRB(r.left, -r.bottom, r.right, -r.top);

/// [r] reflected left to right, so that a layout for Right becomes one for Left.
Rect _flipX(Rect r) => Rect.fromLTRB(-r.right, r.top, -r.left, r.bottom);

/// Checks [c], written for [press], and then the same layout reflected with
/// [flip] and pressed [opposite]. None of these layouts ties, so the answer
/// holds in either text direction and in whatever order the boxes are listed.
/// [note] is added to the reason of a failure.
void _expectInEveryDirection(
  _Case c,
  TraversalDirection press,
  Rect Function(Rect) flip,
  TraversalDirection opposite, {
  String note = '',
}) {
  for (final (from, to, direction) in [
    (c.from, c.to, press),
    (flip(c.from), [for (final r in c.to) flip(r)], opposite),
  ]) {
    for (final dir in TextDirection.values) {
      final why = '${direction.name}, $dir$note';
      expect(_pick(from, to, direction, dir: dir), c.want, reason: why);
      final lastFirst = to.reversed.toList();
      expect(
        _pick(from, lastFirst, direction, dir: dir),
        c.want == null ? null : to.length - 1 - c.want!,
        reason: '$why, boxes listed last to first',
      );
    }
  }
}

/// [r] with one edge moved by [by]: 0 is the left, 1 the top, 2 the right and
/// 3 the bottom.
Rect _moved(Rect r, int edge, double by) => Rect.fromLTRB(
  r.left + (edge == 0 ? by : 0),
  r.top + (edge == 1 ? by : 0),
  r.right + (edge == 2 ? by : 0),
  r.bottom + (edge == 3 ? by : 0),
);

/// [r] with every edge off by up to a billionth, either way.
Rect _noisy(Rect r, Random random) {
  double hair() => (random.nextDouble() * 2 - 1) * 1e-9;
  return Rect.fromLTRB(
    r.left + hair(),
    r.top + hair(),
    r.right + hair(),
    r.bottom + hair(),
  );
}

/// Three rows of three keys that are [width] wide together, the middle row half
/// a key in, rows 56 apart and 48 tall. Each left edge is the one before plus a
/// key width, the way a Row adds up flex children, so unless [width] / 3 is
/// exact in binary the edges carry rounding noise. [origin] moves the whole
/// layout, as a parent's offset does.
List<Rect> _staggered(double width, {double origin = 0}) {
  final key = width / 3;
  final keys = <Rect>[];
  for (var row = 0; row < 3; row++) {
    var left = row.isOdd ? key / 2 : 0.0;
    for (var col = 0; col < 3; col++) {
      keys.add(Rect.fromLTWH(origin + left, origin + row * 56.0, key, 48));
      left += key;
    }
  }
  return keys;
}

/// [r] with its axes swapped, so that rows of keys become columns.
Rect _transposed(Rect r) => Rect.fromLTRB(r.top, r.left, r.bottom, r.right);

/// Presses [there] from [layout]'s [key] and then [back] from where that
/// lands, and expects to be at [key] again.
void _expectRoundTrip(
  List<Rect> layout,
  int key,
  TraversalDirection there,
  TraversalDirection back,
  TextDirection dir,
  String note,
) {
  final why = '${there.name} then ${back.name} from key $key, $dir, $note';
  final landed = _pick(layout[key], layout, there, dir: dir);
  expect(landed, isNotNull, reason: why);
  expect(_pick(layout[landed!], layout, back, dir: dir), key, reason: why);
}

// The cases below are data, one case to a line or two. `dart format` would
// break every Rect onto a line of its own.
// dart format off

/// Layouts for Down; flipped, they are layouts for Up. Beams, not bands.
final _verticalCases = <_Case>[
  _c('an in-beam stop beats a nearer diagonal one that is not entirely closer',
      const [Rect.fromLTRB(0, 150, 100, 250), Rect.fromLTRB(150, 120, 250, 220)], 0),
  _c('an outsider that is entirely closer wins on 13·major² + minor²',
      const [Rect.fromLTRB(0, 300, 100, 400), Rect.fromLTRB(150, 120, 250, 220)], 1),
  _c('a box that only touches the beam from the right is outside it',
      const [Rect.fromLTRB(100, 120, 200, 220), Rect.fromLTRB(0, 160, 100, 260)], 1),
  _c('a box that only touches the beam from the left is outside it',
      const [Rect.fromLTRB(-100, 120, 0, 220), Rect.fromLTRB(0, 160, 100, 260)], 1),
  _c('a box that overlaps the beam by 1e-3 is in it',
      const [Rect.fromLTRB(99.999, 120, 199.999, 220), Rect.fromLTRB(0, 160, 100, 260)], 0),
  _c('a box beside the source that reaches past it never beats a stop in the beam',
      const [Rect.fromLTRB(150, 50, 250, 200), Rect.fromLTRB(0, 400, 100, 500)], 1),
  _c('a box that starts where the source ends is entirely past it',
      const [Rect.fromLTRB(0, 300, 100, 400), Rect.fromLTRB(150, 100, 250, 220)], 1),
  _c('an outsider that ends where the stop in the beam begins is entirely closer',
      const [Rect.fromLTRB(0, 200, 100, 300), Rect.fromLTRB(150, 120, 250, 200)], 1),
  _c('an outsider that ends 1e-3 before the stop in the beam begins is entirely closer',
      const [Rect.fromLTRB(0, 200.001, 100, 300.001), Rect.fromLTRB(150, 120, 250, 200)], 1),
  _c('an outsider that ends 1e-3 after the stop in the beam begins is not',
      const [Rect.fromLTRB(0, 199.999, 100, 299.999), Rect.fromLTRB(150, 120, 250, 200)], 0),
  _c('with no box in the beam the nearer one wins on distance',
      const [Rect.fromLTRB(150, 200, 250, 300), Rect.fromLTRB(150, 120, 250, 220)], 1),
  _c('an outsider past the source counts as at least a pixel deep',
      const [Rect.fromLTRB(150, 100, 250, 100.5), Rect.fromLTRB(80, 100.75, 500, 200)], 1),
  _c('an outsider a pixel and a half deep counts as that deep, no more',
      const [Rect.fromLTRB(150, 100, 250, 101.5), Rect.fromLTRB(80, 101.75, 500, 200)], 0),
  _c('distances run centre to centre, not edge to edge',
      const [Rect.fromLTRB(-300, 120, 300, 220), Rect.fromLTRB(-60, 120, 40, 220)], 0),
  _c('13 · 20² + 100² beats 124², the distance along the press weighing 13 times its square',
      const [Rect.fromLTRB(50, 120, 250, 220), Rect.fromLTRB(50, 50, 298, 200)], 0),
  _c('13 · 20² + 100² loses to 122², the distance along the press weighing 13 times its square',
      const [Rect.fromLTRB(50, 120, 250, 220), Rect.fromLTRB(50, 50, 294, 200)], 1),
  _c('a taller box beside the source, or one standing on it, is not below it',
      const [Rect.fromLTRB(150, 0, 250, 200), Rect.fromLTRB(0, 0, 100, 200)], null),
  _c('a box that starts 1e-3 below the source\'s top and ends below it is below it',
      const [Rect.fromLTRB(150, 0.001, 250, 200)], 0),
  _c('a shorter box beside the source, flush with its bottom, is not below it',
      const [Rect.fromLTRB(150, 40, 250, 100)], null),
  _c('the source, a box inside it and one around it are not below it',
      const [_src, Rect.fromLTRB(10, 10, 90, 90), Rect.fromLTRB(-50, -50, 150, 100)], null),
  _c('a box behind the source is never picked',
      const [Rect.fromLTRB(0, -200, 100, -100)], null),
];

/// Layouts for Right; flipped, they are layouts for Left. Bands, not beams.
final _sidewaysCases = <_Case>[
  _c('the nearest leading edge wins',
      const [Rect.fromLTRB(120, 0, 220, 100), Rect.fromLTRB(300, 10, 400, 90)], 0),
  _c('the nearest leading edge wins even when a farther box is better centred',
      const [Rect.fromLTRB(125, 90, 225, 190), Rect.fromLTRB(130, 0, 230, 100)], 0),
  _c('distances run centre to centre, not edge to edge',
      const [Rect.fromLTRB(120, -300, 220, 300), Rect.fromLTRB(120, -60, 220, 40)], 0),
  _c('a box in another band is never reached',
      const [Rect.fromLTRB(110, 150, 210, 250)], null),
  _c('a box that only touches the band is outside it',
      const [Rect.fromLTRB(150, 100, 250, 200), Rect.fromLTRB(150, -100, 250, 0)], null),
  _c('a box that overlaps the band by a sliver is in it',
      const [Rect.fromLTRB(150, 99, 250, 199)], 0),
  _c('a box that overlaps the band by 1e-3 is in it',
      const [Rect.fromLTRB(150, 99.999, 250, 199.999)], 0),
  _c('a box 1e-3 clear of the band is outside it',
      const [Rect.fromLTRB(150, 100.001, 250, 200.001), Rect.fromLTRB(150, -100.001, 250, -0.001)], null),
  _c('a box reaching over the source\'s far edge is beside it, with no gap',
      const [Rect.fromLTRB(120, 0, 220, 100), Rect.fromLTRB(50, 0, 150, 100)], 1),
  _c('an overlap counts as no gap, however deep',
      const [Rect.fromLTRB(80, 0, 180, 100), Rect.fromLTRB(50, -10, 150, 90)], 0),
  _c('the source, a box inside it and one around it are not beside it',
      const [_src, Rect.fromLTRB(10, 10, 90, 90), Rect.fromLTRB(-50, 0, 150, 100)], null),
  _c('a wider box with the same left edge is not beside the source',
      const [Rect.fromLTRB(0, 0, 200, 100)], null),
  _c('a narrower box inside the source, flush with its right edge, is not beside it',
      const [Rect.fromLTRB(40, 0, 100, 100)], null),
  _c('a box behind the source is never picked',
      const [Rect.fromLTRB(-200, 0, -100, 100)], null),
];

// dart format on

void main() {
  test('Left and Right stay in the band: the nearest leading edge wins', () {
    expect(
      _pick(_src, const [
        Rect.fromLTWH(120, 0, 100, 100),
        Rect.fromLTWH(300, 10, 100, 80),
      ], TraversalDirection.right),
      0,
    );
  });
  test('a sideways press never moves to another band', () {
    expect(
      _pick(_src, const [
        Rect.fromLTWH(110, 150, 100, 100),
      ], TraversalDirection.right),
      isNull,
    );
  });
  test('Down: an in-beam stop beats a nearer diagonal one that is not entirely closer', () {
    expect(
      _pick(_src, const [
        Rect.fromLTWH(0, 150, 100, 100),
        Rect.fromLTWH(150, 120, 100, 100),
      ], TraversalDirection.down),
      0,
    );
  });
  test('Down: an outsider entirely closer wins on 13·major² + minor²', () {
    expect(
      _pick(_src, const [
        Rect.fromLTWH(0, 300, 100, 100),
        Rect.fromLTWH(150, 120, 100, 100),
      ], TraversalDirection.down),
      1,
    );
  });
  test('staggered keys: Down takes the end-side key and Up the start-side one, so Down then Up returns', () {
    const kb05 = Rect.fromLTWH(480, 0, 96, 48),
        kb06 = Rect.fromLTWH(576, 0, 96, 48),
        kb07 = Rect.fromLTWH(672, 0, 96, 48);
    const kb15 = Rect.fromLTWH(528, 56, 96, 48),
        kb16 = Rect.fromLTWH(624, 56, 96, 48);
    expect(_pick(kb06, const [kb15, kb16], TraversalDirection.down), 1);
    expect(_pick(kb16, const [kb06, kb07], TraversalDirection.up), 0);
    // Right-to-left: the end side is the left.
    expect(
      _pick(
        kb06,
        const [kb15, kb16],
        TraversalDirection.down,
        dir: TextDirection.rtl,
      ),
      0,
    );
    expect(
      _pick(
        kb15,
        const [kb05, kb06],
        TraversalDirection.up,
        dir: TextDirection.rtl,
      ),
      1,
    );
  });
  test('a band tie goes to the lower stop toward the end and the upper one toward the start', () {
    const from = Rect.fromLTWH(200, 40, 100, 100);
    const upperRight = Rect.fromLTWH(320, 0, 100, 100),
        lowerRight = Rect.fromLTWH(320, 80, 100, 100);
    const upperLeft = Rect.fromLTWH(80, 0, 100, 100),
        lowerLeft = Rect.fromLTWH(80, 80, 100, 100);
    expect(
      _pick(from, const [upperRight, lowerRight], TraversalDirection.right),
      1,
    );
    expect(
      _pick(from, const [upperLeft, lowerLeft], TraversalDirection.left),
      0,
    );
    expect(
      _pick(
        from,
        const [upperLeft, lowerLeft],
        TraversalDirection.left,
        dir: TextDirection.rtl,
      ),
      1,
    );
    expect(
      _pick(
        from,
        const [upperRight, lowerRight],
        TraversalDirection.right,
        dir: TextDirection.rtl,
      ),
      0,
    );
  });
  test('nothing in that direction: stay, never wrap', () {
    expect(
      _pick(_src, const [
        Rect.fromLTWH(-200, 0, 100, 100),
      ], TraversalDirection.right),
      isNull,
    );
    expect(
      _pick(_src, const [
        Rect.fromLTWH(0, -200, 100, 100),
      ], TraversalDirection.down),
      isNull,
    );
  });

  // The rules above, pinned further. A case is a layout and the box a press
  // must reach. It runs as written, and again reflected and pressed the
  // opposite way, in both text directions and with the boxes listed both ways.
  group('Down and Up decide alike', () {
    for (final c in _verticalCases) {
      test(c.name, () {
        _expectInEveryDirection(
          c,
          TraversalDirection.down,
          _flipY,
          TraversalDirection.up,
        );
      });
    }
  });

  group('Right and Left decide alike', () {
    for (final c in _sidewaysCases) {
      test(c.name, () {
        _expectInEveryDirection(
          c,
          TraversalDirection.right,
          _flipX,
          TraversalDirection.left,
        );
      });
    }
  });

  group('ties', () {
    test('a tie of 13·major² + minor² is settled by side, though the boxes sit at different distances', () {
      // Both are in the beam. `near` is 1 away and 6 off centre, `over` overlaps
      // the source and is 7 off centre: 13 · 1² + 6² = 49 = 13 · 0² + 7².
      const near = Rect.fromLTRB(6, 101, 106, 201),
          over = Rect.fromLTRB(-7, 50, 93, 200);
      const to = [near, over];
      final flipped = [for (final r in to) _flipY(r)];
      expect(_pick(_src, to, TraversalDirection.down), 0);
      expect(
        _pick(_src, to, TraversalDirection.down, dir: TextDirection.rtl),
        1,
      );
      expect(_pick(_flipY(_src), flipped, TraversalDirection.up), 1);
      expect(
        _pick(
          _flipY(_src),
          flipped,
          TraversalDirection.up,
          dir: TextDirection.rtl,
        ),
        0,
      );
    });

    test('with no text direction given, ties read left to right', () {
      const kb06 = Rect.fromLTWH(576, 0, 96, 48),
          kb07 = Rect.fromLTWH(672, 0, 96, 48);
      const kb15 = Rect.fromLTWH(528, 56, 96, 48),
          kb16 = Rect.fromLTWH(624, 56, 96, 48);
      expect(
        pickInDirection(kb06, const [kb15, kb16], TraversalDirection.down),
        1,
      );
      expect(
        pickInDirection(kb16, const [kb06, kb07], TraversalDirection.up),
        0,
      );
      const from = Rect.fromLTWH(200, 40, 100, 100);
      const upperRight = Rect.fromLTWH(320, 0, 100, 100),
          lowerRight = Rect.fromLTWH(320, 80, 100, 100);
      expect(
        pickInDirection(from, const [
          upperRight,
          lowerRight,
        ], TraversalDirection.right),
        1,
      );
      const upperLeft = Rect.fromLTWH(80, 0, 100, 100),
          lowerLeft = Rect.fromLTWH(80, 80, 100, 100);
      expect(
        pickInDirection(from, const [
          upperLeft,
          lowerLeft,
        ], TraversalDirection.left),
        0,
      );
    });

    test('a tie in every measure keeps the box listed first', () {
      const beside = Rect.fromLTRB(120, 0, 220, 100),
          below = Rect.fromLTRB(0, 120, 100, 220);
      for (final dir in TextDirection.values) {
        expect(
          _pick(
            _src,
            const [beside, beside],
            TraversalDirection.right,
            dir: dir,
          ),
          0,
        );
        expect(
          _pick(_src, const [below, below], TraversalDirection.down, dir: dir),
          0,
        );
      }
    });

    test('on a staggered keyboard Down then Up, and Up then Down, return to the same key', () {
      // Three rows of ten 96 x 48 keys, the middle row shifted half a key. The
      // end keys of a row have only one key to take on one side, so only the
      // keys between them are checked.
      final keys = [
        for (var row = 0; row < 3; row++)
          for (var col = 0; col < 10; col++)
            Rect.fromLTWH(
              col * 96.0 + (row.isOdd ? 48 : 0),
              row * 56.0,
              96,
              48,
            ),
      ];
      for (final dir in TextDirection.values) {
        int? press(int from, TraversalDirection d) =>
            _pick(keys[from], keys, d, dir: dir);
        for (var row = 0; row < 3; row++) {
          for (var col = 1; col < 9; col++) {
            final key = row * 10 + col;
            final why = 'row $row key $col, $dir';
            if (row < 2) {
              final below = press(key, TraversalDirection.down);
              expect(below, isNotNull, reason: why);
              expect(below! ~/ 10, row + 1, reason: 'Down from $why');
              expect(
                press(below, TraversalDirection.up),
                key,
                reason: 'Down then Up from $why',
              );
            }
            if (row > 0) {
              final above = press(key, TraversalDirection.up);
              expect(above, isNotNull, reason: why);
              expect(above! ~/ 10, row - 1, reason: 'Up from $why');
              expect(
                press(above, TraversalDirection.down),
                key,
                reason: 'Up then Down from $why',
              );
            }
          }
        }
      }
    });
  });

  // 1D Ruling 17: layout leaves rounding noise on boxes that are meant to line
  // up, so values within 1e-6 are equal where a tie is decided, and edges that
  // touch within 1e-6 touch.
  group('float noise', () {
    test('ties stay reversible on a fractional staggered layout', () {
      // 500 / 3 has no exact binary form, so the keys' edges carry rounding
      // noise and mirror-image keys are not quite equally far. 480 / 3 = 160 is
      // exact. The same layout built on it is what every press, from every
      // key, must agree with. The columns are the layout turned on its side.
      final exactRows = _staggered(480);
      final exactColumns = [for (final r in exactRows) _transposed(r)];
      for (final origin in [0.0, 37.3]) {
        final rows = _staggered(500, origin: origin);
        final columns = [for (final r in rows) _transposed(r)];
        for (final dir in TextDirection.values) {
          for (final (name, layout, exact) in [
            ('rows', rows, exactRows),
            ('columns', columns, exactColumns),
          ]) {
            for (var key = 0; key < layout.length; key++) {
              for (final d in TraversalDirection.values) {
                expect(
                  _pick(layout[key], layout, d, dir: dir),
                  _pick(exact[key], exact, d, dir: dir),
                  reason:
                      '${d.name} from key $key of the $name, origin $origin, $dir',
                );
              }
            }
          }
          // The middle key of a row has a key either side of it in the next
          // row, so it is where a tie is decided. What a press takes it to must
          // take it back.
          for (var row = 0; row < 3; row++) {
            final key = row * 3 + 1;
            final note = 'origin $origin';
            if (row < 2) {
              _expectRoundTrip(
                rows,
                key,
                TraversalDirection.down,
                TraversalDirection.up,
                dir,
                note,
              );
              _expectRoundTrip(
                columns,
                key,
                TraversalDirection.right,
                TraversalDirection.left,
                dir,
                note,
              );
            }
            if (row > 0) {
              _expectRoundTrip(
                rows,
                key,
                TraversalDirection.up,
                TraversalDirection.down,
                dir,
                note,
              );
              _expectRoundTrip(
                columns,
                key,
                TraversalDirection.left,
                TraversalDirection.right,
                dir,
                note,
              );
            }
          }
        }
      }
    });

    test('touching edges keep their meaning under float noise', () {
      // Layout leaves a hair of rounding noise on edges that are meant to
      // touch, either way. Every case above must still answer as written with
      // any one edge of any box moved 1e-9 either way, and with every edge of
      // every box moved at random at once.
      final random = Random(1027);
      void check(
        _Case c,
        TraversalDirection press,
        Rect Function(Rect) flip,
        TraversalDirection opposite,
      ) {
        final boxes = [c.from, ...c.to];
        _Case withBoxes(List<Rect> moved) => (
          name: c.name,
          from: moved.first,
          to: moved.sublist(1),
          want: c.want,
        );
        for (var i = 0; i < boxes.length; i++) {
          for (var edge = 0; edge < 4; edge++) {
            for (final by in [1e-9, -1e-9]) {
              _expectInEveryDirection(
                withBoxes([
                  for (var k = 0; k < boxes.length; k++)
                    k == i ? _moved(boxes[k], edge, by) : boxes[k],
                ]),
                press,
                flip,
                opposite,
                note: ', "${c.name}" with edge $edge of box $i moved by $by',
              );
            }
          }
        }
        for (var draw = 0; draw < 20; draw++) {
          _expectInEveryDirection(
            withBoxes([for (final r in boxes) _noisy(r, random)]),
            press,
            flip,
            opposite,
            note: ', "${c.name}" with noise on every edge, draw $draw',
          );
        }
      }

      for (final c in _verticalCases) {
        check(c, TraversalDirection.down, _flipY, TraversalDirection.up);
      }
      for (final c in _sidewaysCases) {
        check(c, TraversalDirection.right, _flipX, TraversalDirection.left);
      }
    });

    test('values 1e-3 apart are not a tie', () {
      // The tolerance is a millionth, so a thousandth is a real difference. It
      // decides on its own, and the tie rule does not get to.
      // Band gaps: 20.001 against 20, though the farther box is the centred one.
      _expectInEveryDirection(
        _c('band gaps 1e-3 apart', const [
          Rect.fromLTRB(120.001, 0, 220.001, 100),
          Rect.fromLTRB(120, 40, 220, 140),
        ], 1),
        TraversalDirection.right,
        _flipX,
        TraversalDirection.left,
      );
      // Centre offsets: 40 against 40.001, the nearer one the upper box, which
      // the tie rule would not take toward the end.
      _expectInEveryDirection(
        _c('centre offsets 1e-3 apart', const [
          Rect.fromLTRB(120, -40, 220, 60),
          Rect.fromLTRB(120, 40.001, 220, 140.001),
        ], 0),
        TraversalDirection.right,
        _flipX,
        TraversalDirection.left,
      );
      // Weighted distances: 7700 against 7700.001, the nearer one on the left,
      // which Down does not take toward the end.
      _expectInEveryDirection(
        _c('weighted distances 1e-3 apart', const [
          Rect.fromLTRB(50.00001, 120, 150.00001, 220),
          Rect.fromLTRB(-50, 120, 50, 220),
        ], 1),
        TraversalDirection.down,
        _flipY,
        TraversalDirection.up,
      );
      // Centres: equally far from the centre line, 1e-3 apart. They are two
      // different centres, so the side rule settles it and not the list order.
      const upper = Rect.fromLTRB(120, -0.0005, 220, 99.9995);
      const lower = Rect.fromLTRB(120, 0.0005, 220, 100.0005);
      expect(_pick(_src, const [upper, lower], TraversalDirection.right), 1);
      expect(
        _pick(
          _src,
          const [upper, lower],
          TraversalDirection.right,
          dir: TextDirection.rtl,
        ),
        0,
      );
      const leftOne = Rect.fromLTRB(-0.0005, 120, 99.9995, 220);
      const rightOne = Rect.fromLTRB(0.0005, 120, 100.0005, 220);
      expect(
        _pick(_src, const [leftOne, rightOne], TraversalDirection.down),
        1,
      );
      expect(
        _pick(
          _src,
          const [leftOne, rightOne],
          TraversalDirection.down,
          dir: TextDirection.rtl,
        ),
        0,
      );
    });

    test('a band gap within ε defers to the centre offset', () {
      // The first box is a billionth nearer and 40 off the centre line, the
      // second is dead centre. The gaps are equal for any purpose, so the
      // offset decides.
      _expectInEveryDirection(
        _c('band gaps a billionth apart', const [
          Rect.fromLTRB(120, 40, 220, 140),
          Rect.fromLTRB(120 + 1e-9, 0, 220 + 1e-9, 100),
        ], 1),
        TraversalDirection.right,
        _flipX,
        TraversalDirection.left,
      );
    });

    test('a centre offset within ε is a tie settled by side', () {
      // 40 above the centre line and 40 below it, give or take a billionth:
      // equal for any purpose, so the side rule decides, not which is nearer
      // by a hair.
      const upper = Rect.fromLTRB(120, -40, 220, 60);
      for (final by in [1e-9, -1e-9]) {
        final to = [upper, Rect.fromLTRB(120, 40 + by, 220, 140 + by)];
        final flipped = [for (final r in to) _flipX(r)];
        final why = 'the lower box moved by $by';
        expect(_pick(_src, to, TraversalDirection.right), 1, reason: why);
        expect(
          _pick(_src, to, TraversalDirection.right, dir: TextDirection.rtl),
          0,
          reason: why,
        );
        expect(
          _pick(_flipX(_src), flipped, TraversalDirection.left),
          0,
          reason: why,
        );
        expect(
          _pick(
            _flipX(_src),
            flipped,
            TraversalDirection.left,
            dir: TextDirection.rtl,
          ),
          1,
          reason: why,
        );
      }
    });

    test('a weighted distance within ε is a tie settled by side', () {
      // The tie of 13·major² + minor² above, with the near box moved a
      // billionth along the press either way. The scores are no longer equal,
      // but only by a hair.
      const over = Rect.fromLTRB(-7, 50, 93, 200);
      for (final by in [1e-9, -1e-9]) {
        final to = [Rect.fromLTRB(6, 101 + by, 106, 201 + by), over];
        final flipped = [for (final r in to) _flipY(r)];
        final why = 'the near box moved by $by';
        expect(_pick(_src, to, TraversalDirection.down), 0, reason: why);
        expect(
          _pick(_src, to, TraversalDirection.down, dir: TextDirection.rtl),
          1,
          reason: why,
        );
        expect(
          _pick(_flipY(_src), flipped, TraversalDirection.up),
          1,
          reason: why,
        );
        expect(
          _pick(
            _flipY(_src),
            flipped,
            TraversalDirection.up,
            dir: TextDirection.rtl,
          ),
          0,
          reason: why,
        );
      }
    });

    test('a full tie within ε keeps the first-listed box', () {
      // A twin a billionth off, in each way that can matter. Nothing tells it
      // from the box, so whichever is listed first wins, in either order and
      // either text direction.
      void expectFirstWins(
        Rect from,
        Rect box,
        Rect twin,
        TraversalDirection press,
      ) {
        for (final dir in TextDirection.values) {
          expect(
            _pick(from, [box, twin], press, dir: dir),
            0,
            reason: '${press.name}, $dir, the box first',
          );
          expect(
            _pick(from, [twin, box], press, dir: dir),
            0,
            reason: '${press.name}, $dir, the twin first',
          );
        }
      }

      const beside = Rect.fromLTRB(120, 0, 220, 100);
      const gapTwin = Rect.fromLTRB(120 + 1e-9, 0, 220 + 1e-9, 100);
      const offsetTwin = Rect.fromLTRB(120, 1e-9, 220, 100 + 1e-9);
      for (final twin in [gapTwin, offsetTwin]) {
        expectFirstWins(_src, beside, twin, TraversalDirection.right);
        expectFirstWins(
          _flipX(_src),
          _flipX(beside),
          _flipX(twin),
          TraversalDirection.left,
        );
      }
      const below = Rect.fromLTRB(0, 120, 100, 220);
      const centreTwin = Rect.fromLTRB(1e-9, 120, 100 + 1e-9, 220);
      expectFirstWins(_src, below, centreTwin, TraversalDirection.down);
      expectFirstWins(
        _flipY(_src),
        _flipY(below),
        _flipY(centreTwin),
        TraversalDirection.up,
      );
    });
  });

  group('many boxes', () {
    test(
      'on a grid every press steps to the neighbour and stops at the edge',
      () {
        // Four rows of five 96 x 48 keys, 8 apart, with the source in the list.
        const columns = 5, rows = 4;
        final cells = [
          for (var row = 0; row < rows; row++)
            for (var col = 0; col < columns; col++)
              Rect.fromLTWH(col * 104.0, row * 56.0, 96, 48),
        ];
        for (final dir in TextDirection.values) {
          for (var row = 0; row < rows; row++) {
            for (var col = 0; col < columns; col++) {
              final cell = row * columns + col;
              int? press(TraversalDirection d) =>
                  _pick(cells[cell], cells, d, dir: dir);
              final why = 'row $row key $col, $dir';
              expect(
                press(TraversalDirection.right),
                col < columns - 1 ? cell + 1 : null,
                reason: 'Right from $why',
              );
              expect(
                press(TraversalDirection.left),
                col > 0 ? cell - 1 : null,
                reason: 'Left from $why',
              );
              expect(
                press(TraversalDirection.down),
                row < rows - 1 ? cell + columns : null,
                reason: 'Down from $why',
              );
              expect(
                press(TraversalDirection.up),
                row > 0 ? cell - columns : null,
                reason: 'Up from $why',
              );
            }
          }
        }
      },
    );

    test('with no boxes to go to, every press stays', () {
      for (final d in TraversalDirection.values) {
        for (final dir in TextDirection.values) {
          expect(
            _pick(_src, const [], d, dir: dir),
            isNull,
            reason: '${d.name}, $dir',
          );
        }
      }
    });
  });

  // The grid's column rule and the nearest-centre entry (1D-9).

  group('pickInColumn', () {
    // A grid of 100 dp cards, 10 dp apart: three to a row, and a last row of
    // one. Card i is at row i ~/ 3, column i % 3.
    final grid = [
      for (var i = 0; i < 7; i++)
        Rect.fromLTWH((i % 3) * 110.0, (i ~/ 3) * 110.0, 100, 100),
    ];
    List<Rect> others(int i) => [...grid]..removeAt(i);
    int? fromCard(int i, {required bool down, TextDirection? dir}) {
      final picked = pickInColumn(
        grid[i],
        others(i),
        down: down,
        textDirection: dir ?? TextDirection.ltr,
      );
      return picked == null || picked < i ? picked : picked + 1;
    }

    test('Up and Down keep the column', () {
      for (final dir in TextDirection.values) {
        expect(fromCard(1, down: true, dir: dir), 4, reason: '$dir');
        expect(fromCard(4, down: false, dir: dir), 1, reason: '$dir');
        expect(fromCard(5, down: false, dir: dir), 2, reason: '$dir');
      }
    });

    test('a short last row takes its last card, and nothing lies past it', () {
      expect(fromCard(4, down: true), 6);
      expect(fromCard(5, down: true), 6);
      expect(fromCard(6, down: true), isNull);
      expect(fromCard(1, down: false), isNull);
    });

    test('the next row is the nearest one, even when its card lies far across and one further down lies in the column', () {
      const source = Rect.fromLTWH(110, 0, 100, 100);
      const farAcross = Rect.fromLTWH(1000, 110, 100, 100);
      const inColumnBelow = Rect.fromLTWH(110, 220, 100, 100);
      // The beam rule skips the row: 13·10² + 890² against 13·120².
      expect(
        pickInDirection(source, const [
          farAcross,
          inColumnBelow,
        ], TraversalDirection.down),
        1,
      );
      expect(
        pickInColumn(source, const [farAcross, inColumnBelow], down: true),
        0,
      );
    });

    test('between two cards as near, Down takes the end side and Up the start side', () {
      const source = Rect.fromLTWH(55, 0, 100, 100);
      const below = [
        Rect.fromLTWH(0, 110, 100, 100),
        Rect.fromLTWH(110, 110, 100, 100),
      ];
      const above = [
        Rect.fromLTWH(0, -110, 100, 100),
        Rect.fromLTWH(110, -110, 100, 100),
      ];
      expect(pickInColumn(source, below, down: true), 1);
      expect(pickInColumn(source, above, down: false), 0);
      expect(
        pickInColumn(
          source,
          below,
          down: true,
          textDirection: TextDirection.rtl,
        ),
        0,
      );
      expect(
        pickInColumn(
          source,
          above,
          down: false,
          textDirection: TextDirection.rtl,
        ),
        1,
      );
      expect(
        pickInColumn(source, const [
          Rect.fromLTWH(0, 110, 100, 100),
          Rect.fromLTWH(0, 110, 100, 100),
        ], down: true),
        0,
        reason: 'a tie in every measure keeps the card listed first',
      );
    });

    test('with no boxes, nothing is picked', () {
      expect(pickInColumn(_src, const [], down: true), isNull);
      expect(pickInColumn(_src, const [], down: false), isNull);
    });
  });

  group('pickNearestCentre', () {
    test('picks the box whose centre is nearest, wherever it lies', () {
      expect(
        pickNearestCentre(_src, const [
          Rect.fromLTWH(300, 0, 100, 100),
          Rect.fromLTWH(-120, 90, 100, 100),
          Rect.fromLTWH(0, -250, 100, 100),
        ]),
        1,
      );
    });

    test('a tie keeps the box listed first, and no boxes pick nothing', () {
      expect(
        pickNearestCentre(_src, const [
          Rect.fromLTWH(200, 0, 100, 100),
          Rect.fromLTWH(-200, 0, 100, 100),
        ]),
        0,
      );
      expect(pickNearestCentre(_src, const []), isNull);
    });
  });
}
