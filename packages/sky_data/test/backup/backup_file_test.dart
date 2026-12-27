import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/export.dart'
    show
        AEADParameters,
        Argon2BytesGenerator,
        Argon2Parameters,
        ChaCha20Poly1305,
        ChaCha7539Engine,
        KeyParameter,
        Poly1305;
import 'package:sky_data/src/backup/backup_file.dart';

/// Made up for these tests.
const _password = 'ein Käse, drei Löcher';

final _body = utf8.encode('{"kind":"bookmark","key":"a"}\n' * 200);

Uint8List _file({String? password}) => writeBackupFile(
  about: const {'device': 'Mac', 'made': 1766870640000},
  body: _body,
  password: password,
);

Matcher _throwsFault(BackupFault fault) =>
    throwsA(isA<BackupFileException>().having((e) => e.fault, 'fault', fault));

/// [bytes] with a right sum at the end, as somebody who means harm would have
/// it.
Uint8List _summed(List<int> bytes) =>
    Uint8List.fromList([...bytes, ...sha256.convert(bytes).bytes]);

Uint8List _hex(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);

void main() {
  test('without a password the file gives back what went in', () {
    final file = BackupFile.parse(_file());
    expect(file.isSealed, isFalse);
    expect(file.about, {'device': 'Mac', 'made': 1766870640000});
    expect(file.open(), _body);
    // A password that nobody asked for changes nothing.
    expect(file.open(password: 'x'), _body);
  });

  test('with one it says what it is, and opens with that one alone', () {
    final bytes = _file(password: _password);
    final file = BackupFile.parse(bytes);
    expect(file.isSealed, isTrue);
    expect(file.about['device'], 'Mac');
    expect(() => file.open(), _throwsFault(BackupFault.needsPassword));
    expect(
      () => file.open(password: ''),
      _throwsFault(BackupFault.needsPassword),
    );
    expect(
      () => file.open(password: '$_password '),
      _throwsFault(BackupFault.wrongPassword),
    );
    expect(file.open(password: _password), _body);
  });

  test('two files with one password have nothing in common', () {
    final a = BackupFile.parse(_file(password: _password));
    final b = BackupFile.parse(_file(password: _password));
    expect(a.open(password: _password), b.open(password: _password));
    expect(_file(password: _password), isNot(_file(password: _password)));
  });

  test('an empty password is no password', () {
    expect(() => _file(password: ''), throwsArgumentError);
  });

  test('a file cut short or changed is damaged, not a wrong password', () {
    final bytes = _file(password: _password);
    for (final part in [
      Uint8List.sublistView(bytes, 0, bytes.length - 1),
      Uint8List.sublistView(bytes, 0, bytes.length ~/ 2),
      Uint8List.sublistView(bytes, 0, 19),
      Uint8List.sublistView(bytes, 0, 17),
      Uint8List.fromList(bytes)..[bytes.length - 40] ^= 1,
    ]) {
      expect(() => BackupFile.parse(part), _throwsFault(BackupFault.damaged));
    }
  });

  test('the words about a sealed file can not be changed', () {
    final bytes = _file(password: _password);
    final text = latin1.decode(bytes.sublist(0, bytes.length - 32));
    final changed = BackupFile.parse(
      _summed(latin1.encode(text.replaceFirst('"Mac"', '"Mad"'))),
    );
    expect(changed.about['device'], 'Mad');
    expect(
      () => changed.open(password: _password),
      _throwsFault(BackupFault.wrongPassword),
    );
  });

  test('other files, and one of a later version, are told apart', () {
    for (final other in [
      <int>[],
      utf8.encode('{"settings": {}}'),
      gzip.encode(_body),
    ]) {
      expect(
        () => BackupFile.parse(Uint8List.fromList(other)),
        _throwsFault(BackupFault.notABackup),
      );
    }
    expect(
      () => BackupFile.parse(utf8.encode('SkyStream backup 2\nwhatever')),
      _throwsFault(BackupFault.newer),
    );
    expect(
      () => BackupFile.parse(utf8.encode('SkyStream backup x\n{}\n')),
      _throwsFault(BackupFault.damaged),
    );
  });

  test('a header that is none, or asks too much, opens nothing', () {
    Uint8List withHeader(Object? header) => _summed([
      ...utf8.encode('SkyStream backup 1\n${jsonEncode(header)}\n'),
      ...List.filled(40, 7),
    ]);
    Map<String, Object?> seal(Map<String, Object?> changes) => {
      'about': const <String, Object?>{},
      'seal': {
        'cipher': 'chacha20-poly1305',
        'hash': 'argon2id',
        'salt': base64.encode(Uint8List(16)),
        'nonce': base64.encode(Uint8List(12)),
        'memory': 1024,
        'passes': 1,
        ...changes,
      },
    };
    for (final header in <Object?>[
      null,
      3,
      const <Object?>[],
      const <String, Object?>{},
      const {'about': 3},
      const {'about': <String, Object?>{}, 'seal': 3},
      const {'about': <String, Object?>{}, 'seal': <String, Object?>{}},
      seal({'memory': 4 << 20}),
      seal({'memory': 0}),
      seal({'passes': 1 << 30}),
      seal({'passes': 0}),
      seal({'salt': '!'}),
      seal({'salt': ''}),
      seal({'nonce': base64.encode(Uint8List(24))}),
    ]) {
      expect(
        () => BackupFile.parse(withHeader(header)),
        _throwsFault(BackupFault.damaged),
        reason: '$header',
      );
    }
    expect(
      () => BackupFile.parse(withHeader(seal({'cipher': 'other'}))),
      _throwsFault(BackupFault.newer),
    );
    expect(
      () => BackupFile.parse(withHeader(seal({}))).open(password: 'x'),
      _throwsFault(BackupFault.wrongPassword),
    );
  });

  test('a small file that unpacks to a huge one is stopped', () {
    final bomb = gzip.encode(Uint8List(kBackupMostUnpacked + 1));
    expect(bomb.length, lessThan(1 << 20));
    final file = BackupFile.parse(
      _summed([...utf8.encode('SkyStream backup 1\n{"about":{}}\n'), ...bomb]),
    );
    expect(() => file.open(), _throwsFault(BackupFault.tooLarge));
  });

  test('a file that is too large is not read at all', () {
    final large = Uint8List(kBackupMostBytes + 1)
      ..setAll(0, ascii.encode('SkyStream backup 1\n'));
    expect(() => BackupFile.parse(large), _throwsFault(BackupFault.tooLarge));
  });

  test('nothing is written that could not be read again', () {
    final random = Random(1);
    for (final body in [
      Uint8List(kBackupMostUnpacked + 1),
      // It doesn't get smaller as it is packed.
      Uint8List.fromList([
        for (var i = 0; i < kBackupMostBytes; i++) random.nextInt(256),
      ]),
    ]) {
      expect(
        () => writeBackupFile(about: const {}, body: body),
        _throwsFault(BackupFault.tooLarge),
      );
    }
  });

  test('a body that is no gzip is damaged', () {
    final file = BackupFile.parse(
      _summed(utf8.encode('SkyStream backup 1\n{"about":{}}\nnot packed')),
    );
    expect(() => file.open(), _throwsFault(BackupFault.damaged));
  });

  test('what an exception says holds nothing of the file', () {
    expect(
      const BackupFileException(BackupFault.wrongPassword).toString(),
      'BackupFileException(wrongPassword)',
    );
  });

  group('what the package makes is what the standards say', () {
    // A changed package must not make files that no other version can open.
    test('Argon2id, RFC 9106, 5.3', () {
      final hash = Argon2BytesGenerator()
        ..init(
          Argon2Parameters(
            Argon2Parameters.ARGON2_id,
            Uint8List(16)..fillRange(0, 16, 2),
            desiredKeyLength: 32,
            iterations: 3,
            memory: 32,
            lanes: 4,
            secret: Uint8List(8)..fillRange(0, 8, 3),
            additional: Uint8List(12)..fillRange(0, 12, 4),
          ),
        );
      expect(
        hash.process(Uint8List(32)..fillRange(0, 32, 1)),
        _hex(
          '0d640df58d78766c08c037a34a8b53c9'
          'd01ef0452d75b65eb52520e96b01e659',
        ),
      );
    });

    test('ChaCha20-Poly1305, RFC 8439, 2.8.2', () {
      final plain = ascii.encode(
        "Ladies and Gentlemen of the class of '99: If I could offer you only "
        'one tip for the future, sunscreen would be it.',
      );
      final cipher = ChaCha20Poly1305(ChaCha7539Engine(), Poly1305())
        ..init(
          true,
          AEADParameters(
            KeyParameter(
              Uint8List.fromList([for (var i = 0; i < 32; i++) 0x80 + i]),
            ),
            128,
            _hex('070000004041424344454647'),
            _hex('50515253c0c1c2c3c4c5c6c7'),
          ),
        );
      final out = Uint8List(plain.length + 16);
      final written = cipher.processBytes(plain, 0, plain.length, out, 0);
      cipher.doFinal(out, written);
      expect(out.sublist(0, 16), _hex('d31a8d34648e60db7b86afbc53ef7ec2'));
      expect(
        out.sublist(plain.length),
        _hex('1ae10b594f09e26a7e902ecbd0600691'),
      );
    });
  });

  test('the same chance makes the same file', () {
    Uint8List made() => writeBackupFile(
      about: const {'device': 'Mac'},
      body: _body,
      password: _password,
      random: Random(7),
    );
    expect(made(), made());
  });
}
