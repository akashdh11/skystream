import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:sky_data/src/seal/seal_key.dart';

/// How often [slowKey] hashes: what each guess at a code costs. It is part of
/// what a code means, so it can never change.
const int kSlowRounds = 200000;

/// The key of a [code], as `readCode` gives it.
///
/// PBKDF2 with HMAC-SHA256 (RFC 8018), slow on purpose and so in an isolate.
/// [salt] is a fixed one, [partySalt] or [pairSalt]: both sides have to know it
/// before they have met. It is not for a password, which wants a salt of its own.
Future<SealKey> slowKey(
  String code, {
  required List<int> salt,
  int rounds = kSlowRounds,
}) async => SealKey.of(
  await Isolate.run(
    () => slowHash(utf8.encode(code), salt, rounds),
    debugName: 'slowKey',
  ),
);

/// The salt of a watch party's code.
final List<int> partySalt = ascii.encode('skystream party v1');

/// The salt of the short code for a second device.
final List<int> pairSalt = ascii.encode('skystream pair v1');

/// The first 32 bytes of PBKDF2-HMAC-SHA256.
///
/// By a loop of its own: the two packages at hand set the key anew in each round
/// and take ten times as long. Here the state after the key is kept, and a round
/// is two blocks.
@visibleForTesting
Uint8List slowHash(List<int> secret, List<int> salt, int rounds) {
  final key = Uint8List(64)
    ..setAll(0, secret.length > 64 ? sha256.convert(secret).bytes : secret);
  final sha = _Blocks();
  Uint32List afterKey(int pad) {
    for (var i = 0; i < 16; i++) {
      sha.words[i] =
          (key[4 * i] ^ pad) << 24 |
          (key[4 * i + 1] ^ pad) << 16 |
          (key[4 * i + 2] ^ pad) << 8 |
          (key[4 * i + 3] ^ pad);
    }
    final state = Uint32List(8);
    sha.hash(_Blocks.start, state);
    return state;
  }

  final (inner, outer) = (afterKey(0x36), afterKey(0x5c));
  final first = Hmac(sha256, secret).convert([...salt, 0, 0, 0, 1]).bytes;
  final block = Uint32List(8);
  for (var i = 0; i < 8; i++) {
    block[i] = ByteData.sublistView(Uint8List.fromList(first)).getUint32(4 * i);
  }
  final sum = Uint32List.fromList(block);
  final words = sha.words;
  // Each block is a hash of 32 bytes behind the 64 of the key, and its end.
  void once(Uint32List from) {
    words.setAll(0, block);
    words[8] = 0x80000000;
    words.fillRange(9, 15, 0);
    words[15] = (64 + 32) * 8;
    sha.hash(from, block);
  }

  for (var round = 1; round < rounds; round++) {
    once(inner);
    once(outer);
    for (var i = 0; i < 8; i++) {
      sum[i] ^= block[i];
    }
  }
  final out = ByteData(32);
  for (var i = 0; i < 8; i++) {
    out.setUint32(4 * i, sum[i]);
  }
  return out.buffer.asUint8List();
}

/// SHA-256 block by block (FIPS 180-4).
final class _Blocks {
  /// The block, in its first 16 words; the others are for the work.
  final Uint32List words = Uint32List(64);

  static final Uint32List start = Uint32List.fromList(const [
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, //
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ]);

  static final Uint32List _constants = Uint32List.fromList(const [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, //
    0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc,
    0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
    0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3,
    0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5,
    0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ]);

  /// Takes the block in after the state [from], and writes the new one to [to].
  void hash(Uint32List from, Uint32List to) {
    final w = words;
    final k = _constants;
    for (var i = 16; i < 64; i++) {
      final x = w[i - 15];
      final y = w[i - 2];
      final s0 = (x >>> 7 | x << 25) ^ (x >>> 18 | x << 14) ^ (x >>> 3);
      final s1 = (y >>> 17 | y << 15) ^ (y >>> 19 | y << 13) ^ (y >>> 10);
      // The list keeps the lower 32 bits.
      w[i] = w[i - 16] + (s0 & 0xffffffff) + w[i - 7] + (s1 & 0xffffffff);
    }
    var a = from[0];
    var b = from[1];
    var c = from[2];
    var d = from[3];
    var e = from[4];
    var f = from[5];
    var g = from[6];
    var h = from[7];
    for (var i = 0; i < 64; i++) {
      final s1 =
          ((e >>> 6 | e << 26) ^ (e >>> 11 | e << 21) ^ (e >>> 25 | e << 7)) &
          0xffffffff;
      final t = h + s1 + (g ^ (e & (f ^ g))) + k[i] + w[i];
      final s0 =
          ((a >>> 2 | a << 30) ^ (a >>> 13 | a << 19) ^ (a >>> 22 | a << 10)) &
          0xffffffff;
      final u = s0 + ((a & b) | (c & (a | b)));
      h = g;
      g = f;
      f = e;
      e = (d + t) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (t + u) & 0xffffffff;
    }
    to[0] = from[0] + a;
    to[1] = from[1] + b;
    to[2] = from[2] + c;
    to[3] = from[3] + d;
    to[4] = from[4] + e;
    to[5] = from[5] + f;
    to[6] = from[6] + g;
    to[7] = from[7] + h;
  }
}
