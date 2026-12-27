import 'dart:math' as math;
import 'dart:typed_data';

/// A film that is only a seed and a size: each byte is a function of its place.
///
/// So 5 GB cost nothing, and any stretch of a file can be checked without the
/// rest. It begins with [head], an MP4's first bytes when nothing is said, and
/// everything behind that looks like noise.
final class SeedFilm {
  SeedFilm(this.seed, this.size, {List<int>? head})
    : head = Uint8List.fromList(head ?? _mp4),
      _original = null,
      _differsFrom = 0,
      _differsTo = 0;

  SeedFilm._differing(
    SeedFilm original,
    this.seed,
    this._differsFrom,
    this._differsTo,
  ) : head = original.head,
      size = original.size,
      _original = original;

  final int seed;
  final int size;

  /// The first bytes, by which a kind of film is told.
  final Uint8List head;

  final SeedFilm? _original;
  final int _differsFrom;
  final int _differsTo;

  /// The same film but for the bytes from [from] up to [to], every one of which
  /// is another.
  SeedFilm differing(int from, [int? to]) =>
      SeedFilm._differing(this, seed, from, to ?? size);

  /// The byte at the place [at].
  int byteAt(int at) => bytes(at, at + 1).single;

  /// The bytes from [from] up to [to], or up to the end.
  Uint8List bytes(int from, [int? to]) {
    final end = math.min(to ?? size, size);
    if (from >= end) return Uint8List(0);
    if (_original case final original?) {
      final bytes = original.bytes(from, end);
      for (
        var at = math.max(from, _differsFrom);
        at < math.min(end, _differsTo);
        at++
      ) {
        bytes[at - from] ^= 0xff;
      }
      return bytes;
    }
    final bytes = Uint8List(end - from);
    var at = from;
    while (at < end) {
      final word = _word(at >> 3);
      do {
        bytes[at - from] = at < head.length
            ? head[at]
            : (word >> ((at & 7) << 3)) & 0xff;
        at++;
      } while (at < end && at & 7 != 0);
    }
    return bytes;
  }

  /// The place in the film of the first of [bytes] that isn't this film's, when
  /// they stand from [from] on, or null when all are.
  int? firstWrong(int from, List<int> bytes) {
    final right = this.bytes(from, from + bytes.length);
    for (var i = 0; i < bytes.length; i++) {
      if (i >= right.length || bytes[i] != right[i]) return from + i;
    }
    return null;
  }

  /// Eight bytes of noise for the [index]th eight of the film: the last steps of
  /// SplitMix64, which need no byte before these.
  int _word(int index) {
    var word = (seed + 1) * 0x5851f42d4c957f2d + index * 0x2545f4914f6cdd1d;
    word = (word ^ (word >>> 30)) * 0x3f58476d1ce4e5b9;
    word = (word ^ (word >>> 27)) * 0x14d049bb133111eb;
    return word ^ (word >>> 31);
  }

  static const List<int> _mp4 = [
    0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70, 0x69, 0x73, 0x6f, 0x6d, //
    0, 0, 2, 0, 0x69, 0x73, 0x6f, 0x6d, 0x6d, 0x70, 0x34, 0x32,
  ];
}
