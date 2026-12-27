import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/seal.dart';

String _hex(List<int> bytes) =>
    [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')].join();

void main() {
  group('a code', () {
    test('has the letters it may have, and is another each time', () {
      final codes = {for (var i = 0; i < 500; i++) newCode(kPartyCodeLetters)};
      expect(codes, hasLength(500));
      final letters = codes.expand((code) => code.split('')).toSet();
      expect(letters, kCodeLetters.split('').toSet());
      expect(codes.every((code) => code.length == 8), isTrue);
    });

    test('is read in whatever way somebody types it', () {
      for (final typed in [
        'K7QM4TXA',
        'k7qm 4txa',
        ' K7QM-4TXA\n',
        'k7–qm 4t—xa',
      ]) {
        expect(readCode(typed, 8), 'K7QM4TXA', reason: typed);
      }
      for (final typed in [
        '',
        'K7QM4TX',
        'K7QM4TXAA',
        'K7QM4TX0',
        'K7QM4TXI',
        'K7QM4TXß',
      ]) {
        expect(readCode(typed, 8), isNull, reason: typed);
      }
    });

    test('is shown in fours, and read again', () {
      expect(showCode('K7QM4TXA'), 'K7QM 4TXA');
      expect(showCode('K7QM4TXAP2'), 'K7QM 4TXA P2');
      final code = newCode(kDeviceCodeLetters);
      expect(readCode(showCode(code), kDeviceCodeLetters), code);
    });
  });

  group('a seal', () {
    final key = SealKey.of([for (var i = 0; i < 32; i++) i]);
    final text = utf8.encode('{"title":"A film of nobody’s","at":1234.5}');

    test('is what another program makes of the same key', () {
      // By Node's crypto: chacha20-poly1305 and hkdf.
      const sealed =
          'AWRlZmdoaWprbG1ub08zz6PsyRNwwfxUX5TgtP5QqfQU8T-JwqJGFDJjQe7f6NjGwp'
          'ULeECrwf-QaKPoyMTbjx0fazbpXr_rlgS2UfEvLT4FkCspnY-ositGpN5d';
      expect(key.open(sealed, of: 'sync'), text);
      expect(
        _hex(key.derive('sync').bytes),
        '8478126d4a4cdfe2ea4af29ff64f4a6f89034bcffdde2379d6497e9830b09116',
      );
      expect(key.idFor('sync'), '31e71cbd7970d4fb8c2edde4d3d4fe98');
    });

    test('opens to what went in, of any length, and is never the same', () {
      for (final length in [0, 1, 15, 16, 17, 63, 64, 65, 1000, 40000]) {
        final clear = [for (var i = 0; i < length; i++) i * 7 % 256];
        final sealed = key.seal(clear, of: 'sync');
        expect(sealed, matches(RegExp(r'^[A-Za-z0-9_-]+$')));
        expect(key.open(sealed, of: 'sync'), clear, reason: '$length');
        expect(key.seal(clear, of: 'sync'), isNot(sealed));
      }
    });

    test('hides how long it is, but for steps of 64', () {
      int lengthOf(int letters) => base64Url
          .decode(
            base64Url.normalize(key.seal(List.filled(letters, 0), of: 'x')),
          )
          .length;
      expect({for (var i = 0; i < 64; i++) lengthOf(i)}, {29 + 64});
      expect(lengthOf(64), 29 + 128);
      // Its own zeros at the end aren't taken for those.
      expect(key.open(key.seal([1, 0x80, 0, 0], of: 'x'), of: 'x'), [
        1,
        0x80,
        0,
        0,
      ]);
    });

    test('of a newer app is told from a broken one', () {
      final bytes = base64Url.decode(
        base64Url.normalize(key.seal(text, of: 'x')),
      )..[0] = 2;
      expect(
        () => key.open(base64Url.encode(bytes), of: 'x'),
        throwsA(isA<SealNewer>()),
      );
    });

    test('is broken by another key, another purpose and any change', () {
      final sealed = key.seal(text, of: 'party chat');
      final broken = throwsA(isA<SealBroken>());
      expect(() => key.open(sealed, of: 'party who'), broken);
      expect(() => SealKey.random().open(sealed, of: 'party chat'), broken);
      expect(() => key.derive('x').open(sealed, of: 'party chat'), broken);
      final bytes = base64Url.decode(base64Url.normalize(sealed));
      for (var i = 0; i < bytes.length; i++) {
        final changed = base64Url.encode([...bytes]..[i] ^= 1);
        expect(() => key.open(changed, of: 'party chat'), broken, reason: '$i');
      }
      for (final none in [
        '',
        'AQ',
        '!',
        sealed.substring(4),
        '${sealed}AAAA',
      ]) {
        expect(() => key.open(none, of: 'party chat'), broken, reason: none);
      }
    });

    test('says nothing of the key or of the text', () {
      expect('$key ${const SealBroken()}', 'SealKey SealBroken');
    });

    test('a key has 32 bytes', () {
      expect(() => SealKey.of(const [1, 2, 3]), throwsArgumentError);
      expect(SealKey.of([...key.bytes]), key);
      expect(SealKey.random(), isNot(SealKey.random()));
    });
  });

  test('a member of a party knows its id before the server says it', () {
    // By Node's crypto, as the server makes it.
    expect(partyIdOf('a secret of nobody’s'), 'q63rbqbO0oAlUnC6');
  });

  group('the slow key', () {
    test('is PBKDF2 with HMAC-SHA256 (RFC 7914, section 11)', () {
      expect(
        _hex(slowHash(utf8.encode('passwd'), utf8.encode('salt'), 1)),
        '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc',
      );
      expect(
        _hex(slowHash(utf8.encode('Password'), utf8.encode('NaCl'), 80000)),
        '4ddcd8f60b98be21830cee5ef22701f9641a4418d04c0414aeff08876b34ab56',
      );
    });

    test('takes a secret longer than a block', () {
      // By Python's hashlib.pbkdf2_hmac.
      expect(
        _hex(slowHash(utf8.encode('a' * 100), utf8.encode('salt'), 3)),
        '338c89a22703aed3e2d593f2febdd48122aedc8ee805d48b5aa2a6b2c2d3db60',
      );
    });

    test(
      'is the same for the same code, and another for another salt',
      () async {
        final [one, two, other] = await Future.wait([
          slowKey('K7QM4TXA', salt: partySalt, rounds: 10),
          slowKey('K7QM4TXA', salt: partySalt, rounds: 10),
          slowKey('K7QM4TXA', salt: pairSalt, rounds: 10),
        ]);
        expect(one, two);
        expect(one, isNot(other));
      },
    );
  });
}
