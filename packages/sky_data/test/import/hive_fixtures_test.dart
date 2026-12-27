import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as p;
import 'package:sky_test/sky_test.dart';

import '../support/hive_fixtures.dart';

/// Whether asserts are on in this run, as they are under `flutter test`.
final bool _assertsAreOn = () {
  var on = false;
  assert(on = true);
  return on;
}();

// The reader's tests build their files with these fixtures, so the fixtures are
// proved against the real Hive first: if the encoder drifted from Hive, the
// tests of the long-key frame would be testing the encoder.
void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('sky_data_hive_fixtures_');
    addTearDown(() => dir.deleteSync(recursive: true));
  });

  group('the test-side frame encoder', () {
    test('writes the frames the real Hive writes, byte for byte', () async {
      final entries = <String, Object?>{
        'u1': libraryRow('u1'),
        'n': null,
        'flag': true,
        'count': 42,
        'big': 1700000000000,
        'ratio': 0.25,
        'text': 'héllo 链接',
        'tags': <String>['a', 'bc', ''],
        'mixed': <Object?>[
          1,
          'two',
          null,
          3.5,
          <String, Object?>{'k': false},
        ],
        'nested': {
          'a': {
            'b': [
              <String>['c'],
            ],
          },
        },
      };
      await writeHiveBox(dir, 'x_box', entries, thenDelete: ['n']);

      final expected = BytesBuilder();
      for (final entry in entries.entries) {
        expected.add(encodeHivePut(entry.key, entry.value));
      }
      expected.add(encodeHiveDelete('n'));

      expect(hiveFile(dir, 'x_box').readAsBytesSync(), expected.takeBytes());
    });

    test('writes an int key as Hive does', () async {
      Hive.init(dir.path);
      try {
        final box = await Hive.openBox<dynamic>('int_box');
        await box.put(7, 'seven');
        await box.delete(7);
      } finally {
        await Hive.close();
      }

      expect(hiveFile(dir, 'int_box').readAsBytesSync(), [
        ...encodeHivePut(7, 'seven'),
        ...encodeHiveDelete(7),
      ]);
    });

    test('its checksum is the standard CRC-32', () {
      // The published check value of CRC-32/ISO-HDLC.
      expect(hiveCrc32(ascii.encode('123456789')), 0xCBF43926);
    });

    test('hiveFrameHasValidChecksum tells a frame from the same frame with a flipped '
        'bit', () {
      final frame = encodeHivePut('key', 'value');
      expect(hiveFrameHasValidChecksum(frame), isTrue);

      for (final index in [0, 5, frame.length ~/ 2, frame.length - 1]) {
        final flipped = Uint8List.fromList(frame)..[index] ^= 0x01;
        expect(
          hiveFrameHasValidChecksum(flipped),
          isFalse,
          reason: 'byte $index',
        );
      }
    });

    // A string key's length takes one byte of the frame, so a key that takes
    // more than 255 UTF-8 bytes is written with a length that wrapped. Hive's
    // only guard is an assert on the key's UTF-16 length, and these keys are
    // under 255 of those, so the real Hive writes them, debug builds and
    // release builds alike. The frame has a valid checksum, which is what sets
    // it apart from a garbled frame: it is a whole, checked frame that reads
    // back wrong.
    for (final (label, key) in [
      ('200 CJK characters, 600 bytes', '链' * 200),
      ('150 accented characters, 300 bytes', 'é' * 150),
    ]) {
      test(
        'writes the long-key frame the real Hive writes, byte for byte, with a '
        'valid checksum ($label)',
        () async {
          final keyBytes = utf8.encode(key);
          expect(key.length, lessThanOrEqualTo(255));
          expect(keyBytes.length, greaterThan(255));
          final row = libraryRow(key);

          await writeHiveBox(dir, 'x_box', {key: row});

          final written = hiveFile(dir, 'x_box').readAsBytesSync();
          expect(written, encodeHivePut(key, row));
          expect(hiveFrames(written), hasLength(1));
          expect(
            hiveFrameHasValidChecksum(written),
            isTrue,
            reason: 'a whole frame, checked, that misparses',
          );
          expect(written[4], 1, reason: 'a string key');
          expect(
            written[5],
            keyBytes.length & 0xFF,
            reason: 'the length byte wrapped, as the reader will find it',
          );
          expect(written[5], lessThan(keyBytes.length));
        },
      );
    }

    test(
      'a key over 255 UTF-16 units is the one frame only the encoder writes',
      () async {
        // The real Hive's assert refuses it; a release build, which strips
        // asserts, wrote it. v2 hashes the keys of its library and history
        // boxes above 250 units, but its extension data keys are not hashed.
        final key = 'ns::${'k' * 296}';
        expect(key.length, 300);

        if (_assertsAreOn) {
          await expectLater(
            writeHiveBox(dir, 'x_box', {key: 'v'}),
            throwsA(isA<HiveError>()),
          );
        }

        final frame = encodeHivePut(key, 'v');
        expect(frame[5], 300 & 0xFF);
        expect(
          ByteData.sublistView(frame).getUint32(0, Endian.little),
          frame.length,
          reason: 'the length field is the real length of the frame',
        );
        expect(hiveFrameHasValidChecksum(frame), isTrue);
      },
    );
  });

  group('the lock files', () {
    Future<void> openAndCloseThroughHive(String name) async {
      Hive.init(dir.path);
      try {
        final box = await Hive.openBox<dynamic>(name);
        await box.close();
      } finally {
        await Hive.close();
      }
    }

    test('are put beside the boxes and nothing else, once', () async {
      await writeHiveBox(dir, 'library_box', {'k': 'v'});
      await writeHiveBox(dir, 'history_box', {'k': 'v'});
      File(p.join(dir.path, 'settings_box.hivec')).writeAsBytesSync(const [1]);
      writeQuarantined(dir, 'extension_data_box');
      File(p.join(dir.path, 'other.txt')).writeAsBytesSync(const [1]);

      writeLockFiles(dir);
      final first = await fingerprint(dir);
      writeLockFiles(dir);

      expect(first.keys, [
        'extension_data_box.hive.corrupt-1700000000000',
        'history_box.hive',
        'history_box.lock',
        'library_box.hive',
        'library_box.lock',
        'other.txt',
        'settings_box.hivec',
        'settings_box.lock',
      ]);
      expect(
        await fingerprint(dir),
        first,
        reason: 'a second call changes nothing',
      );
    });

    test('show a read through the file backend, which a clean directory hides', () async {
      // Why the reader's tests keep v2's locks in the directory. Hive's open
      // creates the lock and its close deletes it, so on a directory without a
      // lock a reader that regressed to the file backend would leave the
      // fingerprint as it was. With the lock that v2 left, the close deletes
      // something that was there.
      await writeHiveBox(dir, 'library_box', {'k': 'v'});

      final clean = await fingerprint(dir);
      await openAndCloseThroughHive('library_box');
      expect(
        await fingerprint(dir),
        clean,
        reason: 'no lock before, none after',
      );

      writeLockFiles(dir);
      final locked = await fingerprint(dir);
      await openAndCloseThroughHive('library_box');
      expect(await fingerprint(dir), isNot(locked));
      expect(File(p.join(dir.path, 'library_box.lock')).existsSync(), isFalse);
    });
  });
}
