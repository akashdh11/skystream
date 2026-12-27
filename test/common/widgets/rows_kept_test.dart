// Plan 3S, Task 3S-10 (decision 17): how far a page moves as its rows come and
// go, so that what a person looks at stays where it is.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/widgets/rows_kept.dart';

/// Rows called [ids], each 100 high but those [heights] gives.
List<PlacedRow> _rows(String ids, [Map<String, double> heights = const {}]) => [
  for (final id in ids.split('')) (id: id, height: heights[id] ?? 100),
];

/// How far the page moves from [before] to [after], its rows starting 300 down
/// unless given, looked at from [line] or with the row [kept] in its place.
double _moved(
  List<PlacedRow> before,
  List<PlacedRow> after, {
  double aboveBefore = 300,
  double? above,
  double line = 0,
  String? kept,
}) => keptMoveOf(
  before: before,
  after: after,
  aboveBefore: aboveBefore,
  above: above ?? aboveBefore,
  line: line,
  kept: kept,
);

void main() {
  test(
    'a row is in view while any of it lies between the line and the foot',
    () {
      // c lies from 500 to 600.
      bool shows(double line, double foot, {String id = 'c'}) =>
          rowInView(_rows('abcd'), id, above: 300, line: line, foot: foot);
      expect(shows(520, 540), isTrue);
      expect(shows(0, 501), isTrue);
      expect(shows(599, 900), isTrue);
      expect(shows(0, 500), isFalse);
      expect(shows(600, 900), isFalse);
      expect(shows(0, 900, id: 'x'), isFalse);
    },
  );

  test('with what lies above the rows in view, nothing moves', () {
    for (final after in ['', 'bcd', 'xabcd', 'd']) {
      expect(_moved(_rows('abcd'), _rows(after)), 0, reason: after);
      expect(
        _moved(_rows('abcd'), _rows(after), line: 299),
        0,
        reason: '$after, a line of it',
      );
    }
  });

  test('a row above the first in view goes, comes, or changes its height: the '
      'page moves by that much', () {
    // The line cuts through c, from 500 to 600.
    double from(List<PlacedRow> after) =>
        _moved(_rows('abcd'), after, line: 520);
    expect(from(_rows('bcd')), -100);
    expect(from(_rows('cd')), -200);
    expect(from(_rows('abcd', {'a': 0})), -100, reason: 'empty, in its place');
    expect(from(_rows('abcd', {'b': 60})), -40);
    expect(from(_rows('xabcd')), 100);
    expect(from(_rows('xyabcd', {'x': 0})), 100);
  });

  test('a row at or under the line that goes moves nothing above it', () {
    // The line on c's first pixel, at 500: c is the first in view.
    expect(_moved(_rows('abcd'), _rows('abc'), line: 500), 0);
    expect(_moved(_rows('abcd'), _rows('abcxd'), line: 500), 0);
    // On its last pixel it still is; a pixel on, d is.
    expect(_moved(_rows('abcd'), _rows('abd'), line: 599), -99);
    expect(_moved(_rows('abcd'), _rows('abd'), line: 600), -100);
  });

  test('the row the line cuts through goes: the next that stays starts at the '
      'line, else the last above ends there', () {
    expect(_moved(_rows('abcd'), _rows('abd'), line: 520), -20);
    expect(_moved(_rows('abcd'), _rows('abcd', {'c': 0}), line: 520), -20);
    expect(_moved(_rows('abcde'), _rows('abe'), line: 520), -20);
    // Nothing under it is left: b ends at 500, 20 above the line.
    expect(_moved(_rows('abcd'), _rows('ab'), line: 520), -20);
    // None of them is: the rows would start at the line.
    expect(_moved(_rows('abcd'), _rows('xy'), line: 520), -220);
  });

  test('with a row kept it is that one, whatever the line cuts', () {
    // d is kept, at 600.
    double from(List<PlacedRow> after) =>
        _moved(_rows('abcde'), after, line: 520, kept: 'd');
    expect(from(_rows('acde')), -100);
    expect(from(_rows('xabcde')), 100);
    expect(from(_rows('abcde', {'e': 0, 'd': 220})), 0);
    // It goes: the next takes its place, else the one above ends there.
    expect(from(_rows('abce')), 0);
    expect(from(_rows('ae')), -200);
    expect(from(_rows('abc')), 0);
    expect(from(_rows('ab')), -100);
    // With the page's top in view too: the one with focus stays.
    expect(_moved(_rows('abcde'), _rows('bcde'), kept: 'd'), -100);
    // One the page doesn't have is as none.
    expect(_moved(_rows('abcd'), _rows('bcd'), line: 520, kept: 'z'), -100);
  });

  test('what lies above the rows grows or shrinks: they stay, but with it in '
      'view', () {
    expect(_moved(_rows('abcd'), _rows('abcd'), above: 380, line: 520), 80);
    expect(_moved(_rows('abcd'), _rows('abcd'), above: 380, kept: 'a'), 80);
    expect(_moved(_rows('abcd'), _rows('abcd'), above: 380, line: 200), 0);
    expect(_moved(_rows('abcd'), _rows('bcd'), above: 380, line: 520), -20);
  });

  // Plan 3I, decision 24: what a person looks at without a remote.
  test('the row looked at is the first whose title is in view', () {
    // The rows begin at 300, each title 20 down its row.
    String? at(double line, {double foot = 1000, List<PlacedRow>? rows}) =>
        titledRowOf(
          rows ?? _rows('abcd'),
          above: 300,
          titleAt: 20,
          line: line,
          foot: foot,
        );
    expect(at(0), 'a');
    expect(at(320), 'a', reason: 'its title on the line');
    expect(at(321), 'a', reason: 'a pixel of rounding');
    expect(at(322), 'b', reason: "a's title is above the view");
    expect(at(620), 'd');
    expect(at(622), isNull, reason: 'the tail of the last row');
    expect(at(0, foot: 320), isNull, reason: 'no title in view yet');
    expect(at(0, foot: 321), 'a');
    expect(
      at(0, rows: _rows('abcd', {'a': 0, 'b': 0})),
      'c',
      reason: 'a row with nothing in it has no title',
    );
    expect(at(0, rows: const []), isNull);
  });
}
