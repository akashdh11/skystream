import 'dart:typed_data';

import 'byte_work.dart';

/// Opens [bytes], a part that is locked with AES-128 as HLS does it: in CBC,
/// with a [key] and a [start] vector of 16 bytes each.
///
/// Null when they can't be locked so, or when the key has another length. With
/// a wrong key nonsense comes out: AES itself doesn't notice that, but whoever
/// joins the parts does.
///
/// It is written out here because of its speed. A package's way took a tenth of
/// what the line brings on a small TV, and that only opens what a site hands
/// out to anyone: no secret of a person's depends on it.
Uint8List? unlock(
  Uint8List bytes, {
  required Uint8List key,
  required Uint8List start,
}) {
  if (key.length != 16 || start.length != 16) return null;
  if (bytes.isEmpty || bytes.length % 16 != 0) return null;
  final open = _open(bytes, _keysOf(key), start);
  // A transport stream that is whole as it is was never filled up: whatever its
  // last bytes look like, they are its own.
  if (open.first == 0x47 && open.length % 188 == 0) return open;
  // The last block is filled up with bytes that say how many they are. Some
  // sites leave that out.
  final fill = open.last;
  final isFilled =
      fill >= 1 &&
      fill <= 16 &&
      open.skip(open.length - fill).every((byte) => byte == fill);
  return isFilled ? Uint8List.sublistView(open, 0, open.length - fill) : open;
}

Uint8List _open(Uint8List bytes, Uint32List keys, Uint8List start) {
  final out = Uint8List(bytes.length);
  final (one, two, three, four, last) = _tables;
  // What the block before was, still locked.
  var p0 = start.u32(0), p1 = start.u32(4);
  var p2 = start.u32(8), p3 = start.u32(12);
  for (var at = 0; at < bytes.length; at += 16) {
    final c0 = bytes.u32(at), c1 = bytes.u32(at + 4);
    final c2 = bytes.u32(at + 8), c3 = bytes.u32(at + 12);
    var a = c0 ^ keys[0], b = c1 ^ keys[1];
    var c = c2 ^ keys[2], d = c3 ^ keys[3];
    for (var k = 4; k < 40; k += 4) {
      final e =
          one[a >> 24] ^
          two[d >> 16 & 255] ^
          three[c >> 8 & 255] ^
          four[b & 255] ^
          keys[k];
      final f =
          one[b >> 24] ^
          two[a >> 16 & 255] ^
          three[d >> 8 & 255] ^
          four[c & 255] ^
          keys[k + 1];
      final g =
          one[c >> 24] ^
          two[b >> 16 & 255] ^
          three[a >> 8 & 255] ^
          four[d & 255] ^
          keys[k + 2];
      final h =
          one[d >> 24] ^
          two[c >> 16 & 255] ^
          three[b >> 8 & 255] ^
          four[a & 255] ^
          keys[k + 3];
      a = e;
      b = f;
      c = g;
      d = h;
    }
    out
      ..put32(at, _end(last, a, d, c, b) ^ keys[40] ^ p0)
      ..put32(at + 4, _end(last, b, a, d, c) ^ keys[41] ^ p1)
      ..put32(at + 8, _end(last, c, b, a, d) ^ keys[42] ^ p2)
      ..put32(at + 12, _end(last, d, c, b, a) ^ keys[43] ^ p3);
    p0 = c0;
    p1 = c1;
    p2 = c2;
    p3 = c3;
  }
  return out;
}

@pragma('vm:prefer-inline')
int _end(Uint8List last, int w, int x, int y, int z) =>
    last[w >> 24] << 24 |
    last[x >> 16 & 255] << 16 |
    last[y >> 8 & 255] << 8 |
    last[z & 255];

/// The keys of all rounds, in the order in which they open.
Uint32List _keysOf(Uint8List key) {
  final locks = Uint32List(44);
  for (var i = 0; i < 4; i++) {
    locks[i] = ByteData.sublistView(key).getUint32(4 * i);
  }
  var round = 1;
  for (var i = 4; i < 44; i++) {
    var word = locks[i - 1];
    if (i % 4 == 0) {
      word =
          _box[word >> 16 & 255] << 24 |
          _box[word >> 8 & 255] << 16 |
          _box[word & 255] << 8 |
          _box[word >> 24];
      word ^= round << 24;
      round = _twice(round);
    }
    locks[i] = locks[i - 4] ^ word;
  }
  final (one, two, three, four, _) = _tables;
  final opens = Uint32List(44);
  for (var k = 0; k <= 10; k++) {
    for (var i = 0; i < 4; i++) {
      final word = locks[4 * (10 - k) + i];
      // The tables undo the box too, so it goes in first.
      opens[4 * k + i] = k == 0 || k == 10
          ? word
          : one[_box[word >> 24]] ^
                two[_box[word >> 16 & 255]] ^
                three[_box[word >> 8 & 255]] ^
                four[_box[word & 255]];
    }
  }
  return opens;
}

int _twice(int value) => value << 1 & 255 ^ (value & 128 == 0 ? 0 : 0x1b);

int _times(int a, int b) {
  var sum = 0;
  for (var (left, by) = (a, b); by > 0; (left, by) = (_twice(left), by >> 1)) {
    if (by & 1 == 1) sum ^= left;
  }
  return sum;
}

/// The box of AES: each byte's inverse in its field, turned and mixed.
final Uint8List _box = () {
  final box = Uint8List(256);
  // All values in the order of the powers of 3, and the inverses backwards.
  var (value, inverse) = (1, 1);
  do {
    value ^= _twice(value);
    inverse = _times(inverse, 0xf6);
    var mixed = 0x63 ^ inverse;
    for (var by = 1; by <= 4; by++) {
      mixed ^= inverse << by & 255 | inverse >> 8 - by;
    }
    box[value] = mixed;
  } while (value != 1);
  box[0] = 0x63;
  return box;
}();

/// What a round does with each of a word's four bytes, and the box backwards
/// for the last one.
final (Uint32List, Uint32List, Uint32List, Uint32List, Uint8List) _tables = () {
  final back = Uint8List(256);
  for (var i = 0; i < 256; i++) {
    back[_box[i]] = i;
  }
  Uint32List turned(int by) {
    final table = Uint32List(256);
    for (var i = 0; i < 256; i++) {
      final byte = back[i];
      final word =
          _times(byte, 14) << 24 |
          _times(byte, 9) << 16 |
          _times(byte, 13) << 8 |
          _times(byte, 11);
      table[i] = word >> by | word << 32 - by;
    }
    return table;
  }

  return (turned(0), turned(8), turned(16), turned(24), back);
}();
