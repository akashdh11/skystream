import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';
import 'package:sky_downloads/src/hls/unlock.dart';
import 'package:test/test.dart';

Uint8List _hex(String digits) => Uint8List.fromList([
  for (var i = 0; i < digits.length; i += 2)
    int.parse(digits.substring(i, i + 2), radix: 16),
]);

/// What another's AES makes of [bytes], filled up as HLS does it.
Uint8List _lock(Uint8List bytes, Uint8List key, Uint8List start) =>
    (PaddedBlockCipher('AES/CBC/PKCS7')..init(
          true,
          PaddedBlockCipherParameters(
            ParametersWithIV(KeyParameter(key), start),
            null,
          ),
        ))
        .process(bytes);

void main() {
  test('it opens the example of the standard', () {
    // NIST SP 800-38A, F.2.2.
    final open = unlock(
      _hex(
        '7649abac8119b246cee98e9b12e9197d5086cb9b507219ee95db113a917678b2'
        '73bed6b8e3c1743b7116e69e222295163ff1caa1681fac09120eca307586e1a7',
      ),
      key: _hex('2b7e151628aed2a6abf7158809cf4f3c'),
      start: _hex('000102030405060708090a0b0c0d0e0f'),
    );
    // It isn't filled up, so nothing goes.
    expect(
      open,
      _hex(
        '6bc1bee22e409f96e93d7e117393172aae2d8a571e03ac9c9eb76fac45af8e51'
        '30c81c46a35ce411e5fbc1191a0a52eff69f2445df4f9b17ad2b417be66c3710',
      ),
    );
  });

  test('it opens what somebody else has locked, whatever the length', () {
    final random = Random(1);
    Uint8List some(int length) => Uint8List.fromList([
      for (var i = 0; i < length; i++) random.nextInt(256),
    ]);
    for (final length in [1, 15, 16, 17, 188, 1000, 65536]) {
      final (bytes, key, start) = (some(length), some(16), some(16));
      expect(
        unlock(_lock(bytes, key, start), key: key, start: start),
        bytes,
        reason: '$length',
      );
    }
  });

  test('a transport stream that nobody has filled up keeps its last byte, '
      'whatever that is', () {
    final (key, start) = (Uint8List(16)..[3] = 9, Uint8List(16)..[15] = 4);
    // 4 packets are 47 blocks.
    final part = Uint8List(4 * 188)..fillRange(0, 4 * 188, 0x55);
    for (var at = 0; at < part.length; at += 188) {
      part[at] = 0x47;
    }
    part.last = 1;
    final cipher = CBCBlockCipher(AESEngine())
      ..init(true, ParametersWithIV(KeyParameter(key), start));
    final locked = Uint8List(part.length);
    for (var at = 0; at < part.length; at += 16) {
      cipher.processBlock(part, at, locked, at);
    }
    expect(unlock(locked, key: key, start: start), part);
    // Filled up, it is opened as every other.
    expect(unlock(_lock(part, key, start), key: key, start: start), part);
  });

  test('what was never locked so, or a page in place of a key, is none', () {
    final sixteen = Uint8List(16);
    for (final (bytes, key) in [
      (Uint8List(0), sixteen),
      (Uint8List(17), sixteen),
      (sixteen, Uint8List(15)),
      (sixteen, Uint8List(400)),
    ]) {
      expect(unlock(bytes, key: key, start: sixteen), isNull);
    }
  });
}
