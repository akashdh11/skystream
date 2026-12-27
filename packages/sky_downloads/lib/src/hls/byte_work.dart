import 'dart:typed_data';

/// Numbers as a stream's file has them, the high byte first. What lies behind
/// the end is a [RangeError].
extension BigEnd on Uint8List {
  int u16(int at) => this[at] << 8 | this[at + 1];

  int u32(int at) => u16(at) << 16 | u16(at + 2);

  int i32(int at) => u32(at).toSigned(32);

  int u64(int at) => u32(at) << 32 | u32(at + 4);

  void put16(int at, int value) {
    this[at] = value >> 8;
    this[at + 1] = value;
  }

  void put32(int at, int value) {
    put16(at, value >> 16);
    put16(at + 2, value);
  }

  void put64(int at, int value) {
    put32(at, value >> 32);
    put32(at + 4, value);
  }

  /// The stretch from [start] to [end], without a copy.
  Uint8List cut(int start, [int? end]) =>
      Uint8List.sublistView(this, start, end);

  bool has(List<int> other, int at) {
    if (at < 0 || at + other.length > length) return false;
    for (var i = 0; i < other.length; i++) {
      if (this[at + i] != other[i]) return false;
    }
    return true;
  }
}

/// [value] / [below], towards the lower number.
int floorOf(int value, int below) => (value - value % below) ~/ below;

/// [value], counted in [from] a second, in [to] a second, towards the lower
/// number. Neither step runs over for a clock that counts from 1970.
int inScale(int value, {required int from, required int to}) {
  final whole = floorOf(value, from);
  return whole * to + (value - whole * from) * to ~/ from;
}

/// Bytes that grow, and can still be changed where they lie.
final class GrowingBytes {
  GrowingBytes([int room = 1024]) : _data = Uint8List(room);

  Uint8List _data;
  int length = 0;

  /// What is there now. It is only good until the next [add].
  Uint8List get data => _data;

  /// Puts [bytes] at the end, and answers where they begin.
  int add(Uint8List bytes) {
    final at = length;
    final end = at + bytes.length;
    if (end > _data.length) {
      final larger = Uint8List(end + end ~/ 4);
      larger.setRange(0, at, _data);
      _data = larger;
    }
    _data.setRange(at, end, bytes);
    length = end;
    return at;
  }

  /// All of it. Nothing may be added after that.
  Uint8List take() => _data.cut(0, length);

  /// A copy of all of it, no larger than that. The room is kept for the next.
  Uint8List takeCopy() {
    final copy = Uint8List.fromList(take());
    length = 0;
    return copy;
  }
}
