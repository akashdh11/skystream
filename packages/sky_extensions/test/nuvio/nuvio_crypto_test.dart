// A Nuvio run's crypto (Rulings 2E-6 and 2E-27): v2's `NuvioCrypto`, which
// the worker answers the synchronous `nuvio_crypto` channel with, hex in and
// hex out, or `__NUVIO_ERR__<reason>`, which the polyfill throws in JS as an
// `Error`.
//
// The vector cases are v2's (`test/core/nuvio/nuvio_test.dart`, "crypto
// bridge"), their values kept. The caps, the call cap, v2's reading rules and
// the timing cases are new; their vectors come from Python's hashlib and RFC
// 6070, and PBKDF2 and GCM are held to pointycastle's own one-shot answers.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/export.dart' as pc;
import 'package:sky_extensions/src/nuvio/worker/nuvio_crypto.dart';
import 'package:sky_test/thread_time.dart';

/// Times one warm run of [read], which feeds 100,000 characters of its worst
/// input to one pattern or scan: under 200 ms (2G's C1). The first, untimed
/// run compiles the path; a super-linear one fails either way.
void fast(void Function() read) {
  read();
  expect(threadTime(read).inMilliseconds, lessThan(200));
}

const _err = '__NUVIO_ERR__';

/// [text] as hex, one byte per code unit (ASCII only).
String hexOf(String text) =>
    [for (final unit in text.codeUnits) unit.toRadixString(16).padLeft(2, '0')]
        .join();

/// [bytes] as hex.
String hexOfBytes(List<int> bytes) =>
    [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')].join();

/// [hex] as bytes.
Uint8List bytesOf(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);

void main() {
  group('crypto bridge', () {
    test('digests match known vectors', () {
      // "abc" = 616263
      expect(
        NuvioCrypto.handle({'op': 'digest', 'alg': 'SHA256', 'data': '616263'}),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        NuvioCrypto.handle({'op': 'digest', 'alg': 'MD5', 'data': '616263'}),
        '900150983cd24fb0d6963f7d28e17f72',
      );
    });

    test('hmac matches a known vector', () {
      expect(
        NuvioCrypto.handle({
          'op': 'hmac',
          'alg': 'SHA256',
          'key': '6b6579', // "key"
          'data': '616263',
        }),
        '9c196e32dc0175f86f4b1cb89289d6619de6bee699e4c378e68309ed97a1a6ab',
      );
    });

    test('AES-CBC round-trips', () {
      const key = '00112233445566778899aabbccddeeff';
      const iv = '000102030405060708090a0b0c0d0e0f';
      final encrypted = NuvioCrypto.handle({
        'op': 'aes_encrypt',
        'mode': 'AES-CBC',
        'key': key,
        'iv': iv,
        'data': '48656c6c6f204e7576696f', // "Hello Nuvio"
      });
      expect(encrypted.startsWith(_err), isFalse);
      final decrypted = NuvioCrypto.handle({
        'op': 'aes_decrypt',
        'mode': 'AES-CBC',
        'key': key,
        'iv': iv,
        'data': encrypted,
      });
      expect(decrypted, '48656c6c6f204e7576696f');
    });

    test('pbkdf2 matches RFC 6070 (SHA1, 2 iterations)', () {
      expect(
        NuvioCrypto.handle({
          'op': 'pbkdf2',
          'alg': 'SHA1',
          'pass': '70617373776f7264',
          'salt': '73616c74',
          'iterations': 2,
          'bits': 160,
        }),
        'ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957',
      );
    });

    test('random returns the requested number of bytes', () {
      final hex = NuvioCrypto.handle({'op': 'random', 'bytes': 16});
      expect(hex.length, 32);
    });

    test('an unknown op reports an error instead of throwing', () {
      expect(NuvioCrypto.handle({'op': 'nope'}), startsWith(_err));
    });
  });

  group("v2's reading rules", () {
    test('every digest and hmac, and an unknown name read as SHA-256', () {
      String digest(String alg) =>
          NuvioCrypto.handle({'op': 'digest', 'alg': alg, 'data': '616263'});
      expect(digest('SHA1'), 'a9993e364706816aba3e25717850c26c9cd0d89d');
      expect(
        digest('sha-224'),
        '23097d223405d8228642a477bda255b32aadbce4bda0b3f7e36c9da7',
      );
      expect(
        digest('SHA384'),
        'cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed'
        '8086072ba1e7cc2358baeca134c825a7',
      );
      expect(
        digest('sha_512'),
        'ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a'
        '2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f',
      );
      expect(digest('WHIRLPOOL'), digest('SHA256'));
      expect(
        NuvioCrypto.handle({'op': 'digest', 'data': '616263'}),
        digest('SHA256'),
      );
      expect(
        NuvioCrypto.handle({
          'op': 'hmac',
          'alg': 'SHA1',
          'key': '6b6579',
          'data': '616263',
        }),
        '4fd0b215276ef12f2b3e4c8ecac2811498b656fc',
      );
    });

    test('hex: other characters are skipped, and an odd count gets a leading '
        '0', () {
      String md5(String data) =>
          NuvioCrypto.handle({'op': 'digest', 'alg': 'MD5', 'data': data});
      expect(md5('xyz'), 'd41d8cd98f00b204e9800998ecf8427e');
      expect(md5(''), 'd41d8cd98f00b204e9800998ecf8427e');
      expect(md5('6 1 6'), '49a9119e51c3cf27a9cce14adb3f7ded');
      expect(md5('0616'), '49a9119e51c3cf27a9cce14adb3f7ded');
      expect(md5('6-1:6'), md5('616'));
      expect(md5('61:62:63'), md5('616263'));
      expect(md5('61 62 63'.toUpperCase()), md5('616263'));
    });

    test('pbkdf2 defaults to 1,000 iterations and 256 bits', () {
      final defaults = NuvioCrypto.handle({
        'op': 'pbkdf2',
        'pass': '70',
        'salt': '73',
      });
      expect(
        defaults,
        NuvioCrypto.handle({
          'op': 'pbkdf2',
          'alg': 'SHA256',
          'pass': '70',
          'salt': '73',
          'iterations': 1000,
          'bits': 256,
        }),
      );
      expect(defaults, hasLength(64));
      expect(
        NuvioCrypto.handle({
          'op': 'pbkdf2',
          'alg': 'SHA512',
          'pass': '70',
          'salt': '73',
          'iterations': 1000,
          'bits': 512,
        }),
        'e3d368e7e1f1214acb9fa2029ace9e81e5cd196e4cab06812a1fa6b5cde2f0a7'
        '560c8c4244d4776c65b370176221fdada2b6c8506ef34cc6b33f811ed4567740',
      );
    });

    test('AES: ECB with no padding gives the FIPS-197 vector; CTR, GCM and '
        'ECB round-trip; GCM with no IV uses 12 zero bytes', () {
      expect(
        NuvioCrypto.handle({
          'op': 'aes_encrypt',
          'mode': 'AES-ECB-NoPadding',
          'key': '000102030405060708090a0b0c0d0e0f',
          'data': '00112233445566778899aabbccddeeff',
        }),
        '69c4e0d86a7b0430d8cdb78070b4c55a',
      );
      const key = '000102030405060708090a0b0c0d0e0f';
      const data = '48656c6c6f204e7576696f';
      for (final (mode, iv) in [
        ('AES-CTR', '0102'),
        ('AES-GCM', '000102030405060708090a0b'),
        ('AES-ECB', ''),
        ('AES-CBC', ''),
      ]) {
        final encrypted = NuvioCrypto.handle({
          'op': 'aes_encrypt',
          'mode': mode,
          'key': key,
          'iv': iv,
          'data': data,
        });
        expect(encrypted, isNot(startsWith(_err)), reason: mode);
        expect(
          NuvioCrypto.handle({
            'op': 'aes_decrypt',
            'mode': mode,
            'key': key,
            'iv': iv,
            'data': encrypted,
          }),
          data,
          reason: mode,
        );
      }
      final noIv = NuvioCrypto.handle({
        'op': 'aes_encrypt',
        'mode': 'AES-GCM',
        'key': key,
        'data': data,
      });
      expect(
        noIv,
        NuvioCrypto.handle({
          'op': 'aes_encrypt',
          'mode': 'AES-GCM',
          'key': key,
          'iv': '00' * 12,
          'data': data,
        }),
      );
      // The tag: 16 bytes past the text.
      expect(noIv.length, data.length + 32);
    });

    test('a failure answers an error: a bad key, or an iteration count that '
        'is no number', () {
      expect(
        NuvioCrypto.handle({
          'op': 'aes_encrypt',
          'mode': 'AES-CBC',
          'key': '0011',
          'data': '00',
        }),
        startsWith(_err),
      );
      expect(
        NuvioCrypto.handle({
          'op': 'pbkdf2',
          'pass': '70',
          'salt': '73',
          'iterations': 'many',
        }),
        startsWith(_err),
      );
    });

    test('random: a count below 0 gives nothing', () {
      expect(NuvioCrypto.handle({'op': 'random', 'bytes': -5}), '');
      expect(NuvioCrypto.handle({'op': 'random', 'bytes': 0}), '');
      expect(NuvioCrypto.handle({'op': 'random'}), '');
    });
  });

  group('caps (Ruling 2E-6)', () {
    test("the caps are the ruling's", () {
      expect(kNuvioMaxPbkdf2Iterations, 100000);
      expect(kNuvioMaxPbkdf2KeyBytes, 64);
      expect(kNuvioMaxCryptoDataBytes, 10 * 1024 * 1024);
      expect(kNuvioMaxRandomBytes, 65536);
    });

    test('pbkdf2 derives at 100,000 iterations, and refuses more', () {
      expect(
        NuvioCrypto.handle({
          'op': 'pbkdf2',
          'alg': 'SHA256',
          'pass': hexOf('password'),
          'salt': hexOf('salt'),
          'iterations': 100000,
          'bits': 256,
        }),
        '0394a2ede332c9a13eb82e9b24631604c31df978b4e2f0fbd2c549944f9d79a5',
      );
      expect(
        NuvioCrypto.handle({
          'op': 'pbkdf2',
          'pass': '70',
          'salt': '73',
          'iterations': 100001,
        }),
        '${_err}pbkdf2 iterations are over 100000',
      );
    });

    // Each block of the key costs the iterations again, so the iteration cap
    // holds only with the key's length capped too.
    test('pbkdf2 derives a 64-byte key, and refuses a longer one', () {
      expect(
        NuvioCrypto.handle({
          'op': 'pbkdf2',
          'alg': 'SHA1',
          'pass': hexOf('password'),
          'salt': hexOf('salt'),
          'iterations': 1,
          'bits': 512,
        }),
        '0c60c80f961f0e71f3a9b524af6012062fe037a6e0f0eb94fe8fc46bdc637164'
        'ac2e7a8e3f9d2e83ace57e0d50e5e1071367c179bc86c767fc3f78ddb561363f',
      );
      for (final bits in [513, 520, 1 << 20]) {
        expect(
          NuvioCrypto.handle({
            'op': 'pbkdf2',
            'pass': '70',
            'salt': '73',
            'iterations': 1,
            'bits': bits,
          }),
          '${_err}a pbkdf2 key is over 64 bytes',
          reason: '$bits',
        );
      }
    });

    test('every input may hold 10 MiB, and no more', () {
      final at = 'ab' * kNuvioMaxCryptoDataBytes;
      expect(
        NuvioCrypto.handle({'op': 'digest', 'alg': 'SHA256', 'data': at}),
        'ea5dd3c0999dc52e1c81d9b4c098e83cc21886e7decbdba5d7033eb5f76bf4fd',
      );
      final over = '${at}cd';
      expect(
        NuvioCrypto.handle({'op': 'digest', 'data': over}),
        '${_err}data is over $kNuvioMaxCryptoDataBytes bytes',
      );
      // Characters that are not hex are not counted; a last odd digit is.
      expect(
        NuvioCrypto.handle({'op': 'digest', 'data': '$at zz'}),
        isNot(startsWith(_err)),
      );
      expect(
        NuvioCrypto.handle({'op': 'digest', 'data': '${at}c'}),
        '${_err}data is over $kNuvioMaxCryptoDataBytes bytes',
      );
      for (final (op, field) in [
        ('hmac', 'key'),
        ('aes_encrypt', 'key'),
        ('aes_encrypt', 'iv'),
        ('pbkdf2', 'pass'),
        ('pbkdf2', 'salt'),
      ]) {
        expect(
          NuvioCrypto.handle({'op': op, field: over}),
          '$_err$field is over $kNuvioMaxCryptoDataBytes bytes',
          reason: '$op $field',
        );
      }
    });

    test('random gives at most 65,536 bytes, and refuses more', () {
      expect(
        NuvioCrypto.handle({'op': 'random', 'bytes': 65536}),
        hasLength(2 * 65536),
      );
      expect(
        NuvioCrypto.handle({'op': 'random', 'bytes': 65537}),
        '${_err}random is over 65536 bytes',
      );
    });
  });

  group('timing: 100,000 characters of worst input, under 200 ms', () {
    test("the algorithm's name, stripped of everything but letters and "
        'digits', () {
      fast(() {
        expect(
          NuvioCrypto.handle({
            'op': 'digest',
            'alg': '-_ .' * 25000,
            'data': '616263',
          }),
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
        );
      });
    });

    test('hex: 100,000 characters to skip, or to read', () {
      fast(() {
        expect(
          NuvioCrypto.handle({
            'op': 'digest',
            'alg': 'MD5',
            'data': 'z' * 100000,
          }),
          'd41d8cd98f00b204e9800998ecf8427e',
        );
        expect(
          NuvioCrypto.handle({
            'op': 'digest',
            'alg': 'MD5',
            'data': 'a' * 100000,
          }),
          hasLength(32),
        );
      });
    });
  });

  // RFC 6070's PBKDF2-HMAC-SHA1 vectors (but the 16,777,216-iteration one,
  // past the cap), through the port's own iteration loop.
  group('PBKDF2, driven by our loop over HMac (Ruling 2E-27)', () {
    test("RFC 6070's vectors, the 25-byte key and the NUL case included", () {
      for (final (pass, salt, iterations, bits, key) in [
        (
          'password',
          'salt',
          1,
          160,
          '0c60c80f961f0e71f3a9b524af6012062fe037a6',
        ),
        (
          'password',
          'salt',
          2,
          160,
          'ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957',
        ),
        (
          'password',
          'salt',
          4096,
          160,
          '4b007901b765489abead49d926f721d065a429c1',
        ),
        (
          'passwordPASSWORDpassword',
          'saltSALTsaltSALTsaltSALTsaltSALTsalt',
          4096,
          200,
          '3d2eec4fe41c849b80c8d83662c0e44a8b291a964cf2f07038',
        ),
        (
          'pass\u0000word',
          'sa\u0000lt',
          4096,
          128,
          '56fa6aa75548099dcc37d7f03425e0c3',
        ),
      ]) {
        expect(
          NuvioCrypto.handle({
            'op': 'pbkdf2',
            'alg': 'SHA1',
            'pass': hexOf(pass),
            'salt': hexOf(salt),
            'iterations': iterations,
            'bits': bits,
          }),
          key,
          reason: '$pass $iterations',
        );
      }
    });

    test("every hash, iteration count and key length gives pointycastle's "
        'own answer, and a count below 1 its error', () {
      pc.Digest digestOf(String alg) => switch (alg) {
        'MD5' => pc.MD5Digest(),
        'SHA1' => pc.SHA1Digest(),
        'SHA384' => pc.SHA384Digest(),
        'SHA512' => pc.SHA512Digest(),
        _ => pc.SHA256Digest(),
      };
      for (final alg in [
        'MD5',
        'SHA1',
        'SHA224',
        'SHA256',
        'SHA384',
        'SHA512',
      ]) {
        for (final iterations in [1, 2, 1023, 1024, 1025]) {
          for (final bits in [0, 7, 160, 512]) {
            final derivator =
                pc.PBKDF2KeyDerivator(
                  pc.HMac(
                    digestOf(alg),
                    alg == 'SHA384' || alg == 'SHA512' ? 128 : 64,
                  ),
                )..init(
                  pc.Pbkdf2Parameters(
                    bytesOf('73616c74'),
                    iterations,
                    (bits / 8).ceil(),
                  ),
                );
            expect(
              NuvioCrypto.handle({
                'op': 'pbkdf2',
                'alg': alg,
                'pass': '70617373',
                'salt': '73616c74',
                'iterations': iterations,
                'bits': bits,
              }),
              hexOfBytes(derivator.process(bytesOf('70617373'))),
              reason: '$alg $iterations $bits',
            );
          }
        }
      }
      for (final iterations in [0, -1]) {
        expect(
          NuvioCrypto.handle({
            'op': 'pbkdf2',
            'pass': '70',
            'salt': '73',
            'iterations': iterations,
          }),
          '${_err}Invalid argument(s): Iteration count must be at least 1.',
        );
      }
      // No block to derive, so no count is checked, as in pointycastle.
      expect(
        NuvioCrypto.handle({
          'op': 'pbkdf2',
          'pass': '70',
          'salt': '73',
          'iterations': 0,
          'bits': 0,
        }),
        '',
      );
    });
  });

  group('GCM, fed in chunks (Ruling 2E-27)', () {
    test("every length, around the 64 KiB chunks, gives pointycastle's "
        'one-shot answer, and decrypts back', () {
      final key = bytesOf('000102030405060708090a0b0c0d0e0f');
      final iv = bytesOf('000102030405060708090a0b');
      for (final length in [0, 1, 15, 16, 17, 65535, 65536, 65537, 200000]) {
        final data = Uint8List.fromList([
          for (var i = 0; i < length; i++) (i * 7 + 3) & 0xff,
        ]);
        final oneShot = pc.GCMBlockCipher(pc.AESEngine())
          ..init(
            true,
            pc.AEADParameters(pc.KeyParameter(key), 128, iv, Uint8List(0)),
          );
        final expected = hexOfBytes(oneShot.process(data));
        final encrypted = NuvioCrypto.handle({
          'op': 'aes_encrypt',
          'mode': 'AES-GCM',
          'key': hexOfBytes(key),
          'iv': hexOfBytes(iv),
          'data': hexOfBytes(data),
        });
        expect(encrypted, expected, reason: '$length');
        expect(
          NuvioCrypto.handle({
            'op': 'aes_decrypt',
            'mode': 'AES-GCM',
            'key': hexOfBytes(key),
            'iv': hexOfBytes(iv),
            'data': encrypted,
          }),
          hexOfBytes(data),
          reason: '$length',
        );
      }
    });

    test('a tag that does not match fails, as one shot fails it', () {
      final encrypted = NuvioCrypto.handle({
        'op': 'aes_encrypt',
        'mode': 'AES-GCM',
        'key': '000102030405060708090a0b0c0d0e0f',
        'data': '00' * 100,
      });
      final last = encrypted.substring(encrypted.length - 2);
      final tampered =
          '${encrypted.substring(0, encrypted.length - 2)}'
          '${last == '00' ? '01' : '00'}';
      expect(
        NuvioCrypto.handle({
          'op': 'aes_decrypt',
          'mode': 'AES-GCM',
          'key': '000102030405060708090a0b0c0d0e0f',
          'data': tampered,
        }),
        startsWith(_err),
      );
    });
  });

  // Ruling 2E-27: no crypto call runs past its cap of wall time; the two slow
  // ones at the caps end within a small injected cap and a second, and the
  // next call answers.
  group('the call cap (Ruling 2E-27)', () {
    const cap = Duration(milliseconds: 100);

    String endsInTime(Map<String, Object?> request) {
      final watch = Stopwatch()..start();
      final answer = NuvioCrypto.handle(request, cap: cap);
      watch.stop();
      expect(watch.elapsed, lessThan(cap + const Duration(seconds: 1)));
      return answer;
    }

    test('PBKDF2 with SHA-512 at 100,000 iterations and a 64-byte key', () {
      expect(
        endsInTime({
          'op': 'pbkdf2',
          'alg': 'SHA512',
          'pass': '70',
          'salt': '73',
          'iterations': 100000,
          'bits': 512,
        }),
        '${_err}a crypto call may take at most 100 ms',
      );
      expect(
        NuvioCrypto.handle({'op': 'digest', 'alg': 'MD5', 'data': '616263'}),
        '900150983cd24fb0d6963f7d28e17f72',
      );
    });

    test('GCM over 10 MiB', () {
      expect(
        endsInTime({
          'op': 'aes_encrypt',
          'mode': 'AES-GCM',
          'key': '000102030405060708090a0b0c0d0e0f',
          'data': 'ab' * kNuvioMaxCryptoDataBytes,
        }),
        '${_err}a crypto call may take at most 100 ms',
      );
      expect(
        NuvioCrypto.handle({'op': 'digest', 'alg': 'MD5', 'data': '616263'}),
        '900150983cd24fb0d6963f7d28e17f72',
      );
    });
  });
}
