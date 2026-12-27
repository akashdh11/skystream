import 'dart:math' as math;

import 'package:sky_downloads/sky_downloads.dart';
import 'package:test/test.dart';

ByteRanges _of(List<(int, int)> pairs) =>
    pairs.fold(ByteRanges.none, (sum, pair) => sum.add(pair.$1, pair.$2));

void main() {
  test('what touches or overlaps becomes one, in any order', () {
    final whole = _of([(0, 30)]);
    expect(_of([(0, 10), (10, 20), (20, 30)]), whole);
    expect(_of([(20, 30), (0, 10), (10, 20)]), whole);
    expect(_of([(0, 25), (5, 30)]), whole);
    expect(_of([(5, 10), (0, 30)]), whole);
    expect(_of([(0, 10), (20, 30)]).toPlain(), [
      [0, 10],
      [20, 30],
    ]);
    expect(_of([(7, 7)]).isEmpty, isTrue);
    expect(() => _of([(7, 6)]), throwsArgumentError);
    expect(() => _of([(-1, 6)]), throwsArgumentError);
  });

  test('cut back keeps what lies before the place', () {
    final ranges = _of([(0, 10), (20, 30)]);
    expect(ranges.cutBackTo(30), ranges);
    expect(ranges.cutBackTo(25), _of([(0, 10), (20, 25)]));
    expect(ranges.cutBackTo(20), _of([(0, 10)]));
    expect(ranges.cutBackTo(3), _of([(0, 3)]));
    expect(ranges.cutBackTo(0), ByteRanges.none);
  });

  test('the first gap, with a size and without', () {
    expect(ByteRanges.none.firstGap(9), (from: 0, to: 9));
    expect(ByteRanges.none.firstGap(null), (from: 0, to: null));
    final ranges = _of([(0, 10), (20, 30)]);
    expect(ranges.firstGap(40), (from: 10, to: 20));
    expect(ranges.firstGap(15), (from: 10, to: 15));
    expect(ranges.firstGap(null), (from: 10, to: 20));
    expect(_of([(0, 10)]).firstGap(null), (from: 10, to: null));
    expect(_of([(0, 10)]).firstGap(10), isNull);
    expect(_of([(5, 10)]).firstGap(10), (from: 0, to: 5));
  });

  test('all there is every byte, not only the last one', () {
    expect(_of([(0, 10)]).covers(10), isTrue);
    expect(_of([(0, 10)]).covers(11), isFalse);
    expect(_of([(0, 4), (5, 10)]).covers(10), isFalse);
    expect(_of([(9, 10)]).covers(10), isFalse);
  });

  test('it does what a list of all bytes would', () {
    final random = math.Random(7);
    var ranges = ByteRanges.none;
    var bytes = List.filled(60, false);
    for (var i = 0; i < 3000; i++) {
      final from = random.nextInt(60);
      final to = from + random.nextInt(61 - from);
      if (random.nextInt(8) == 0) {
        ranges = ranges.cutBackTo(from);
        bytes = [for (var at = 0; at < 60; at++) at < from && bytes[at]];
      } else {
        ranges = ranges.add(from, to);
        bytes.fillRange(from, to, true);
      }
      expect(ranges.bytes, bytes.where((it) => it).length);
      expect(ranges.end, bytes.lastIndexOf(true) + 1);
      expect(ranges.covers(60), !bytes.contains(false));
      final gap = ranges.firstGap(60)?.from ?? -1;
      expect(gap, bytes.indexOf(false));
      final a = random.nextInt(60);
      final b = a + random.nextInt(61 - a);
      expect(ranges.overlaps(a, b), bytes.sublist(a, b).contains(true));
      for (var at = 1; at < ranges.all.length; at++) {
        expect(ranges.all[at].from, greaterThan(ranges.all[at - 1].to));
      }
      expect(ByteRanges.fromPlain(ranges.toPlain()), ranges);
    }
  });

  test('says of a place whether it is there, and how far that goes', () {
    final ranges = ByteRanges.none.add(10, 20).add(30, 40);
    expect(ranges.stretchAt(0), (isThere: false, to: 10));
    expect(ranges.stretchAt(10), (isThere: true, to: 20));
    expect(ranges.stretchAt(19), (isThere: true, to: 20));
    expect(ranges.stretchAt(20), (isThere: false, to: 30));
    expect(ranges.stretchAt(40), (isThere: false, to: null));
    expect(ByteRanges.none.stretchAt(5), (isThere: false, to: null));
  });

  test('a list that is not in order is not read', () {
    for (final wrong in <Object?>[
      null,
      7,
      [7],
      [
        [0, 10],
        [5, 20],
      ],
      [
        [20, 30],
        [0, 10],
      ],
      [
        [10, 10],
      ],
      [
        [-5, 10],
      ],
      [
        [0, 10, 20],
      ],
      [
        [0, '10'],
      ],
    ]) {
      expect(
        () => ByteRanges.fromPlain(wrong),
        throwsA(isA<NotReadable>()),
        reason: '$wrong',
      );
    }
  });
}
