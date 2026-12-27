/// A Nuvio run's crypto (Ruling 2E-6): v2's `NuvioCrypto`
/// (`lib/core/nuvio/data/nuvio_crypto.dart`), which the worker answers the
/// synchronous `nuvio_crypto` channel with: hex in and hex out, or
/// `__NUVIO_ERR__<reason>`, which the polyfill throws in JS as an `Error`.
///
/// Its operations, their defaults and their reading rules are v2's. What
/// changed:
/// - **The caps** (Ruling 2E-6, as 2D-55 set them for SkyStream's):
///   - PBKDF2 at most [kNuvioMaxPbkdf2Iterations] iterations and a key of
///     [kNuvioMaxPbkdf2KeyBytes] bytes;
///   - each input at most [kNuvioMaxCryptoDataBytes] bytes;
///   - random at most [kNuvioMaxRandomBytes] bytes, where v2 cut a longer
///     request short.
///
///   Each is checked before the work it bounds, and answers its reason.
/// - **The call cap** (Rulings 2E-27 and 2E-31). No call runs past
///   [kNuvioCallCap] of wall time. The two operations that can come near it
///   at the caps read a budget made when the call starts: PBKDF2, whose
///   iterations run here over pointycastle's HMAC, reading the clock every
///   1,024 of them (SHA-512 at 100,000 iterations and a 64-byte key took
///   2.5 s), and GCM, fed in 64 KiB chunks, reading it between them (10 MiB
///   took 7.6 s). Past the cap the call answers its reason. Each other
///   operation took at most 0.35 s at 10 MiB. The loops of this file over
///   a call's arguments read the clock every 64 Ki units too: the hex in and
///   out, ECB and CBC with no padding, and the algorithm's and mode's names,
///   upper-cased a chunk at a time (Ruling 2E-43).
/// - **Hex** is read and written in one pass over code units, with the same
///   answers: v2 cut a 10 MiB input into ten million substrings.
library;

import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:pointycastle/export.dart' as pc;

import '../nuvio_limits.dart';
import 'nuvio_call_budget.dart';

/// The most PBKDF2 iterations a run may ask for (Ruling 2E-6).
const int kNuvioMaxPbkdf2Iterations = 100000;

/// The longest key PBKDF2 may derive, in bytes (Ruling 2E-6). Each block of
/// the key costs the iterations again, so the iteration cap holds only with
/// this one.
const int kNuvioMaxPbkdf2KeyBytes = 64;

/// The most bytes any one input may hold (Ruling 2E-6).
const int kNuvioMaxCryptoDataBytes = 10 * 1024 * 1024;

/// The most random bytes a run may ask for at once (Ruling 2E-6), as
/// WebCrypto's `getRandomValues` allows.
const int kNuvioMaxRandomBytes = 65536;

/// Native half of the crypto surface Nuvio scrapers expect.
///
/// Real providers reach for `crypto-js` (AES + digests), WebCrypto digests and
/// `crypto.getRandomValues`. QuickJS ships none of that, so the JS side calls
/// through one bridge channel and this class does the work with
/// `package:crypto` and PointyCastle. Everything is hex in / hex out to keep
/// the bridge textual.
abstract final class NuvioCrypto {
  static final Random _random = Random.secure();

  /// Handles one `{op: …}` request, within [cap] of wall time. Returns hex,
  /// or `__NUVIO_ERR__<message>`, which the JS side turns back into a thrown
  /// Error. It never throws. Tests pass a smaller cap.
  static String handle(
    Map<String, Object?> request, {
    Duration cap = kNuvioCallCap,
  }) {
    final budget = NuvioCallBudget(cap, () => const _Capped());
    try {
      final op = request['op']?.toString() ?? '';
      switch (op) {
        case 'digest':
          return _hex(
            _digest(
              _alg(request['alg'], budget),
              _bytes(request, 'data', budget),
            ),
            budget,
          );
        case 'hmac':
          return _hex(
            Uint8List.fromList(
              c.Hmac(
                _hasher(_alg(request['alg'], budget)),
                _bytes(request, 'key', budget),
              ).convert(_bytes(request, 'data', budget)).bytes,
            ),
            budget,
          );
        case 'pbkdf2':
          final iterations = (request['iterations'] as num?)?.toInt() ?? 1000;
          final bits = (request['bits'] as num?)?.toInt() ?? 256;
          if (iterations > kNuvioMaxPbkdf2Iterations) {
            return '${_err}pbkdf2 iterations are over '
                '$kNuvioMaxPbkdf2Iterations';
          }
          if ((bits / 8).ceil() > kNuvioMaxPbkdf2KeyBytes) {
            return '${_err}a pbkdf2 key is over $kNuvioMaxPbkdf2KeyBytes bytes';
          }
          return _hex(
            _pbkdf2(
              alg: _alg(request['alg'], budget),
              password: _bytes(request, 'pass', budget),
              salt: _bytes(request, 'salt', budget),
              iterations: iterations,
              bits: bits,
              budget: budget,
            ),
            budget,
          );
        case 'aes_encrypt':
        case 'aes_decrypt':
          return _hex(
            _aes(
              encrypt: op == 'aes_encrypt',
              mode: request['mode']?.toString() ?? 'AES-CBC',
              key: _bytes(request, 'key', budget),
              iv: _bytes(request, 'iv', budget),
              data: _bytes(request, 'data', budget),
              budget: budget,
            ),
            budget,
          );
        case 'random':
          final count = (request['bytes'] as num?)?.toInt() ?? 0;
          if (count > kNuvioMaxRandomBytes) {
            return '${_err}random is over $kNuvioMaxRandomBytes bytes';
          }
          return _hex(
            Uint8List.fromList(
              List<int>.generate(max(0, count), (_) => _random.nextInt(256)),
            ),
            budget,
          );
        default:
          return '${_err}unsupported crypto op: $op';
      }
    } on _Capped {
      return '${_err}a crypto call may take at most ${nuvioCapText(cap)}';
    } on _Oversized catch (oversized) {
      return '$_err${oversized.field} is over $kNuvioMaxCryptoDataBytes bytes';
    } on Object catch (error) {
      return '$_err$error';
    }
  }

  static const _err = '__NUVIO_ERR__';

  /// The bytes GCM is fed at a time: a whole number of its 16-byte blocks.
  static const _gcmChunk = 64 * 1024;

  /// The units a loop over a call's arguments takes between two reads of the
  /// clock: a power of two, and a whole number of AES blocks.
  static const _chunk = 64 * 1024;

  /// [text] upper-cased a chunk at a time, the clock read before each:
  /// `toUpperCase` maps each character on its own, so the chunks' upper cases
  /// joined are the whole's (a surrogate pair stays in one chunk). [visit]
  /// gets each chunk's, and ends the walk by answering false.
  static void _upperChunks(
    String text,
    NuvioCallBudget budget,
    bool Function(String upper) visit,
  ) {
    var at = 0;
    while (at < text.length) {
      budget.check();
      var end = min(at + _chunk, text.length);
      if (end < text.length && (text.codeUnitAt(end - 1) & 0xFC00) == 0xD800) {
        end++;
      }
      if (!visit(text.substring(at, end).toUpperCase())) return;
      at = end;
    }
  }

  // --- helpers -------------------------------------------------------------

  static final _notAlphanumeric = RegExp('[^A-Z0-9]');

  /// The hash [raw] names, v2's way: its upper case stripped of all but
  /// letters and digits, one of the six, or else SHA-256. Read a chunk at a
  /// time, and no further than it can still name one.
  static String _alg(Object? raw, NuvioCallBudget budget) {
    final name = StringBuffer();
    _upperChunks(raw?.toString() ?? 'SHA256', budget, (upper) {
      name.write(upper.replaceAll(_notAlphanumeric, ''));
      // Longer than every name: none of them, whatever follows.
      return name.length <= 6;
    });
    final stripped = name.toString();
    return _algorithms.contains(stripped) ? stripped : 'SHA256';
  }

  static const _algorithms = {
    'MD5',
    'SHA1',
    'SHA224',
    'SHA256',
    'SHA384',
    'SHA512',
  };

  /// Which of AES's modes and paddings [mode] names, as v2 read them: its
  /// upper case holds `GCM`, `CTR`, `ECB` or `NOPADDING`. Read a chunk at a
  /// time, each with the eight characters before it, so a name across two
  /// chunks is found.
  static ({bool gcm, bool ctr, bool ecb, bool noPadding}) _modeOf(
    String mode,
    NuvioCallBudget budget,
  ) {
    var gcm = false;
    var ctr = false;
    var ecb = false;
    var noPadding = false;
    var tail = '';
    _upperChunks(mode, budget, (upper) {
      final text = '$tail$upper';
      gcm = gcm || text.contains('GCM');
      ctr = ctr || text.contains('CTR');
      ecb = ecb || text.contains('ECB');
      noPadding = noPadding || text.contains('NOPADDING');
      tail = text.length > 8 ? text.substring(text.length - 8) : text;
      return !(gcm && ctr && ecb && noPadding);
    });
    return (gcm: gcm, ctr: ctr, ecb: ecb, noPadding: noPadding);
  }

  static c.Hash _hasher(String alg) => switch (alg) {
    'MD5' => c.md5,
    'SHA1' => c.sha1,
    'SHA224' => c.sha224,
    'SHA384' => c.sha384,
    'SHA512' => c.sha512,
    _ => c.sha256,
  };

  static Uint8List _digest(String alg, Uint8List data) =>
      Uint8List.fromList(_hasher(alg).convert(data).bytes);

  /// pointycastle's `PBKDF2KeyDerivator.process`, step for step and with its
  /// answers and errors, its iterations reading [budget]'s clock every 1,024.
  static Uint8List _pbkdf2({
    required String alg,
    required Uint8List password,
    required Uint8List salt,
    required int iterations,
    required int bits,
    required NuvioCallBudget budget,
  }) {
    final pc.Digest digest = switch (alg) {
      'MD5' => pc.MD5Digest(),
      'SHA1' => pc.SHA1Digest(),
      'SHA384' => pc.SHA384Digest(),
      'SHA512' => pc.SHA512Digest(),
      _ => pc.SHA256Digest(),
    };
    final blockLength = switch (alg) {
      'SHA384' || 'SHA512' => 128,
      _ => 64,
    };
    final mac = pc.HMac(digest, blockLength);
    final keyLength = (bits / 8).ceil();
    final key = Uint8List(keyLength);
    final macLength = mac.macSize;
    final blocks = (keyLength + macLength - 1) ~/ macLength;
    final counter = Uint8List(4);
    final derived = Uint8List(blocks * macLength);
    final state = Uint8List(macLength);
    mac.init(pc.KeyParameter(password.sublist(0)));
    for (var block = 0; block < blocks; block++) {
      // The block's number, big-endian.
      for (var place = 3; ; place--) {
        counter[place]++;
        if (counter[place] != 0) break;
      }
      if (iterations <= 0) {
        throw ArgumentError('Iteration count must be at least 1.');
      }
      final at = block * macLength;
      mac
        ..update(salt, 0, salt.length)
        ..update(counter, 0, counter.length)
        ..doFinal(state, 0);
      derived.setRange(at, at + macLength, state);
      for (var count = 1; count < iterations; count++) {
        if (count % 1024 == 0) budget.check();
        mac
          ..update(state, 0, macLength)
          ..doFinal(state, 0);
        for (var j = 0; j < macLength; j++) {
          derived[at + j] ^= state[j];
        }
      }
    }
    key.setRange(0, keyLength, derived);
    return key;
  }

  static Uint8List _aes({
    required bool encrypt,
    required String mode,
    required Uint8List key,
    required Uint8List iv,
    required Uint8List data,
    required NuvioCallBudget budget,
  }) {
    final (:gcm, :ctr, :ecb, :noPadding) = _modeOf(mode, budget);

    if (gcm) {
      final cipher = pc.GCMBlockCipher(pc.AESEngine())
        ..init(
          encrypt,
          pc.AEADParameters(
            pc.KeyParameter(key),
            128,
            iv.isEmpty ? Uint8List(12) : iv,
            Uint8List(0),
          ),
        );
      // pointycastle's `process`, fed a chunk at a time. Each chunk is a
      // view of its own: pointycastle reads its input from the offset it is
      // given with `skip`, which walks there from the start.
      final out = Uint8List(cipher.getOutputSize(data.length));
      var length = 0;
      for (var at = 0; at < data.length; at += _gcmChunk) {
        budget.check();
        final end = min(at + _gcmChunk, data.length);
        final chunk = Uint8List.sublistView(data, at, end);
        length += cipher.processBytes(chunk, 0, chunk.length, out, length);
      }
      budget.check();
      length += cipher.doFinal(out, length);
      return Uint8List.view(out.buffer, 0, length);
    }

    if (ctr) {
      final cipher = pc.CTRStreamCipher(pc.AESEngine())
        ..init(encrypt, pc.ParametersWithIV(pc.KeyParameter(key), _iv16(iv)));
      return cipher.process(data);
    }

    final pc.BlockCipher base = ecb
        ? pc.ECBBlockCipher(pc.AESEngine())
        : pc.CBCBlockCipher(pc.AESEngine());

    final params = ecb
        ? pc.KeyParameter(key)
        : pc.ParametersWithIV<pc.KeyParameter>(pc.KeyParameter(key), _iv16(iv));

    if (noPadding) {
      base.init(encrypt, params);
      final out = Uint8List(data.length);
      var offset = 0;
      while (offset < data.length) {
        if (offset % _chunk == 0) budget.check();
        offset += base.processBlock(data, offset, out, offset);
      }
      return out;
    }

    final padded = pc.PaddedBlockCipherImpl(pc.PKCS7Padding(), base)
      ..init(
        encrypt,
        pc.PaddedBlockCipherParameters<
          pc.CipherParameters,
          pc.CipherParameters
        >(params, null),
      );
    return padded.process(data);
  }

  static Uint8List _iv16(Uint8List iv) {
    if (iv.length == 16) return iv;
    final out = Uint8List(16);
    for (var i = 0; i < iv.length && i < 16; i++) {
      out[i] = iv[i];
    }
    return out;
  }

  /// [request]'s [field] read as hex, v2's way: every character that is no
  /// hex digit is skipped, and an odd count of digits reads as if a `0`
  /// came first. It throws [_Oversized] when that is more bytes than an
  /// input may hold, before it allocates them.
  static Uint8List _bytes(
    Map<String, Object?> request,
    String field,
    NuvioCallBudget budget,
  ) {
    final text = request[field]?.toString() ?? '';
    var digits = 0;
    for (var i = 0; i < text.length; i++) {
      if (i % _chunk == 0) budget.check();
      if (_nibble(text.codeUnitAt(i)) >= 0) digits++;
    }
    final length = (digits + 1) ~/ 2;
    if (length > kNuvioMaxCryptoDataBytes) throw _Oversized(field);
    final out = Uint8List(length);
    // The place of each digit, counting the leading 0 of an odd count.
    var place = digits.isOdd ? 1 : 0;
    for (var i = 0; i < text.length; i++) {
      if (i % _chunk == 0) budget.check();
      final nibble = _nibble(text.codeUnitAt(i));
      if (nibble < 0) continue;
      if (place.isEven) {
        out[place >> 1] = nibble << 4;
      } else {
        out[place >> 1] |= nibble;
      }
      place++;
    }
    return out;
  }

  /// The value of the hex digit [unit], or -1 for any other character.
  static int _nibble(int unit) {
    if (unit >= 0x30 && unit <= 0x39) return unit - 0x30;
    if (unit >= 0x61 && unit <= 0x66) return unit - 0x61 + 10;
    if (unit >= 0x41 && unit <= 0x46) return unit - 0x41 + 10;
    return -1;
  }

  /// [bytes] as lower-case hex, two digits a byte.
  static String _hex(Uint8List bytes, NuvioCallBudget budget) {
    final out = Uint8List(bytes.length * 2);
    for (var i = 0; i < bytes.length; i++) {
      if (i % _chunk == 0) budget.check();
      final byte = bytes[i];
      out[2 * i] = _digits.codeUnitAt(byte >> 4);
      out[2 * i + 1] = _digits.codeUnitAt(byte & 15);
    }
    return String.fromCharCodes(out);
  }

  static const _digits = '0123456789abcdef';
}

/// A call past its cap of wall time.
final class _Capped implements Exception {
  const _Capped();
}

/// An input over [kNuvioMaxCryptoDataBytes]: its [field].
final class _Oversized implements Exception {
  const _Oversized(this.field);

  final String field;
}
