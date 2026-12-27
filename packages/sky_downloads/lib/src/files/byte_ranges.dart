import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';

import '../plain.dart';

/// A stretch of a file: from the byte [from] up to, but without, the byte [to].
typedef ByteRange = ({int from, int to});

/// A stretch that is missing. Without a [to] nobody knows where it ends.
typedef ByteGap = ({int from, int? to});

/// Which bytes of a file there are: stretches in their order that never touch.
@immutable
final class ByteRanges {
  const ByteRanges._(this.all);

  /// The stretches in the plain form [plain], a list of pairs. They have to be
  /// in order, without one inside another.
  factory ByteRanges.fromPlain(Object? plain) {
    if (plain is! List) throw const NotReadable();
    var ranges = none;
    for (final pair in plain) {
      if (pair case [final int from, final int to]
          when from >= ranges.end && from < to) {
        ranges = ranges.add(from, to);
      } else {
        throw const NotReadable();
      }
    }
    return ranges;
  }

  /// No byte at all.
  static const ByteRanges none = ByteRanges._([]);

  /// The stretches from front to back. Between two of them something is missing.
  final List<ByteRange> all;

  bool get isEmpty => all.isEmpty;
  bool get isNotEmpty => all.isNotEmpty;

  /// How many bytes these are.
  int get bytes => all.fold(0, (sum, range) => sum + range.to - range.from);

  /// The place behind the last one.
  int get end => all.isEmpty ? 0 : all.last.to;

  /// These, and the bytes from [from] up to [to].
  ByteRanges add(int from, int to) {
    if (from < 0 || to < from) throw ArgumentError('No stretch of a file.');
    if (from == to) return this;
    var start = from;
    var end = to;
    final before = <ByteRange>[];
    final behind = <ByteRange>[];
    for (final range in all) {
      if (range.to < from) {
        before.add(range);
      } else if (range.from > to) {
        behind.add(range);
      } else {
        start = math.min(start, range.from);
        end = math.max(end, range.to);
      }
    }
    return ByteRanges._(
      List.unmodifiable([...before, (from: start, to: end), ...behind]),
    );
  }

  /// These and the ones of [other].
  ByteRanges addAll(ByteRanges other) =>
      other.all.fold(this, (sum, range) => sum.add(range.from, range.to));

  /// What of these lies before the byte [offset].
  ByteRanges cutBackTo(int offset) => end <= offset
      ? this
      : ByteRanges._(
          List.unmodifiable([
            for (final range in all)
              if (range.from < offset)
                (from: range.from, to: math.min(range.to, offset)),
          ]),
        );

  /// Whether one of the bytes from [from] up to [to] is among these.
  bool overlaps(int from, int to) =>
      from < to && all.any((range) => range.from < to && from < range.to);

  /// Whether the byte at [place] is among these, and up to which place that
  /// stays so. Null is as far as anybody asks.
  ({bool isThere, int? to}) stretchAt(int place) {
    for (final range in all) {
      if (place < range.from) return (isThere: false, to: range.from);
      if (place < range.to) return (isThere: true, to: range.to);
    }
    return (isThere: false, to: null);
  }

  /// Whether every byte of a file of [total] bytes is there.
  bool covers(int total) => firstGap(total) == null;

  /// The first stretch that is missing of a file of [total] bytes, or null when
  /// none is. When nobody knows the [total], there is always one.
  ByteGap? firstGap(int? total) {
    var at = 0;
    for (final range in all) {
      if (total != null && at >= total) return null;
      if (range.from > at) {
        return (
          from: at,
          to: total == null ? range.from : math.min(range.from, total),
        );
      }
      at = range.to;
    }
    return total != null && at >= total ? null : (from: at, to: total);
  }

  /// The plain form: a list of pairs.
  List<List<int>> toPlain() => [
    for (final range in all) [range.from, range.to],
  ];

  @override
  bool operator ==(Object other) =>
      other is ByteRanges &&
      const ListEquality<ByteRange>().equals(other.all, all);

  @override
  int get hashCode => Object.hashAll(all);

  @override
  String toString() =>
      'ByteRanges(${all.map((range) => '${range.from}-${range.to}').join(', ')})';
}
