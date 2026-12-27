import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';

/// A directory of its own, deleted when the test ends.
Directory tempDir() {
  final dir = Directory.systemTemp.createTempSync('sky_test_hive_frames_');
  addTearDown(() => dir.deleteSync(recursive: true));
  return dir;
}

/// A frame shaped as Hive 2.2.3 writes one without a cipher: its length as a
/// little-endian uint32 (counting itself and the checksum), the key (a type
/// byte, then a uint32 for an int key, or a length byte and the text for a
/// string key), the value, and the CRC-32 of everything before it. Hive's value
/// encoding is not needed here, so [value] is any bytes.
Uint8List frame(Object key, List<int> value) {
  final body = BytesBuilder();
  switch (key) {
    case int():
      body
        ..addByte(0)
        ..add(_uint32(key));
    case String():
      final text = utf8.encode(key);
      body
        ..addByte(1)
        ..addByte(text.length)
        ..add(text);
    default:
      throw ArgumentError.value(key, 'key');
  }
  body.add(value);
  final payload = body.takeBytes();
  final unsealed = BytesBuilder()
    ..add(_uint32(4 + payload.length + 4))
    ..add(payload);
  final sealed = unsealed.takeBytes();
  return (BytesBuilder()
        ..add(sealed)
        ..add(_uint32(hiveCrc32(sealed))))
      .takeBytes();
}

Uint8List _uint32(int value) =>
    Uint8List(4)..buffer.asByteData().setUint32(0, value, Endian.little);

/// The frames joined into one file's bytes.
Uint8List file(List<Uint8List> frames) {
  final out = BytesBuilder();
  for (final frame in frames) {
    out.add(frame);
  }
  return out.takeBytes();
}

/// Writes [bytes] to a new file in [dir] and returns it.
File put(Directory dir, String name, List<int> bytes) =>
    File('${dir.path}/$name')..writeAsBytesSync(bytes);

void main() {
  // Three frames with different keys and value sizes.
  final a = frame('alpha', List<int>.filled(40, 0x11));
  final b = frame('beta', List<int>.filled(25, 0x22));
  final c = frame(7, List<int>.filled(60, 0x33));

  group('hiveFrames', () {
    test('finds the offset and length of each frame', () {
      final frames = hiveFrames(file([a, b, c]));

      expect(frames, [
        (offset: 0, length: a.length),
        (offset: a.length, length: b.length),
        (offset: a.length + b.length, length: c.length),
      ]);
    });

    test('an empty file, or under four bytes, has no frames', () {
      expect(hiveFrames(Uint8List(0)), isEmpty);
      expect(hiveFrames(Uint8List.fromList([8, 0, 0])), isEmpty);
    });

    test('stops at a torn last frame and keeps the whole ones before it', () {
      final bytes = file([a, b, c]);

      final frames = hiveFrames(
        Uint8List.sublistView(bytes, 0, bytes.length - 1),
      );

      expect(frames, hasLength(2));
      expect(frames.last, (offset: a.length, length: b.length));
    });

    test('stops at a length that cannot be right', () {
      // Under Hive's own minimum of 8, and past the end of the file.
      final tooSmall = file([a, _uint32(7), Uint8List(20)]);
      final tooBig = file([a, _uint32(100000), Uint8List(20)]);

      expect(hiveFrames(tooSmall), hasLength(1));
      expect(hiveFrames(tooBig), hasLength(1));
    });

    test('walks a view of a larger buffer from the start of the view', () {
      final padded = Uint8List.fromList([
        9,
        9,
        9,
        ...file([a, b]),
      ]);

      expect(hiveFrames(Uint8List.sublistView(padded, 3)), hasLength(2));
    });
  });

  group('hiveFrameKey', () {
    test('is the key of each frame, a String or an int', () {
      final bytes = file([a, b, c]);

      expect(
        [for (final f in hiveFrames(bytes)) hiveFrameKey(bytes, f)],
        ['alpha', 'beta', 7],
      );
    });

    test('reads a string key as UTF-8, by the length byte', () {
      final bytes = file([
        frame('clé', const [1]),
        frame('日本', const [1]),
        frame('', const [1]),
      ]);

      expect(
        [for (final f in hiveFrames(bytes)) hiveFrameKey(bytes, f)],
        ['clé', '日本', ''],
      );
    });

    test('reads an int key as a little-endian uint32', () {
      final bytes = file([
        frame(0x01020304, const [1]),
        frame(0, const [1]),
      ]);

      expect(
        [for (final f in hiveFrames(bytes)) hiveFrameKey(bytes, f)],
        [0x01020304, 0],
      );
    });

    test(
      'reads a file that is a view of a buffer from the start of the view',
      () {
        final padded = Uint8List.fromList([
          9,
          9,
          9,
          ...file([a, b]),
        ]);
        final view = Uint8List.sublistView(padded, 3);

        expect(
          [for (final f in hiveFrames(view)) hiveFrameKey(view, f)],
          ['alpha', 'beta'],
        );
      },
    );
  });

  group('hiveFrameHasValue', () {
    test(
      'is true for a put, even of a single byte, and false for a delete',
      () {
        // A delete frame is the key and the checksum: no value follows the key.
        final bytes = file([
          frame('put', List<int>.filled(40, 0x11)),
          frame('null', const [0]),
          frame('gone', const []),
          frame(5, const []),
          frame(5, const [3, 1]),
        ]);

        expect(
          [for (final f in hiveFrames(bytes)) hiveFrameHasValue(bytes, f)],
          [true, true, false, false, true],
        );
      },
    );
  });

  group('garbleFrameValue', () {
    test(
      'flips the first count bytes of the value and nothing else, so the frame '
      'keeps its length and fails its checksum',
      () {
        final dir = tempDir();
        final original = file([a, b, c]);
        final f = put(dir, 'box.hive', original);

        garbleFrameValue(f, 1);

        final after = f.readAsBytesSync();
        expect(after, hasLength(original.length));
        final changed = [
          for (var i = 0; i < after.length; i++)
            if (after[i] != original[i]) i,
        ];
        // Frame 1 is "beta": length (4), type (1), length byte (1), 4 key
        // bytes, then the value.
        final valueStart = a.length + 4 + 1 + 1 + 4;
        expect(changed, [for (var i = 0; i < 8; i++) valueStart + i]);
        for (final i in changed) {
          expect(after[i], original[i] ^ 0xFF);
        }
        expect(hiveFrames(after), hiveFrames(original), reason: 'same walk');
        final frames = hiveFrames(after);
        bool valid(int index) => hiveFrameIsIntact(after, frames[index]);
        expect(valid(0), isTrue);
        expect(valid(1), isFalse);
        expect(valid(2), isTrue);
      },
    );

    test('takes the count of bytes it is given', () {
      final dir = tempDir();
      final original = file([a, b, c]);
      final f = put(dir, 'box.hive', original);

      garbleFrameValue(f, 0, count: 3);

      final after = f.readAsBytesSync();
      final changed = [
        for (var i = 0; i < after.length; i++)
          if (after[i] != original[i]) i,
      ];
      expect(changed, [for (var i = 0; i < 3; i++) 4 + 1 + 1 + 5 + i]);
    });

    test('finds the value after an int key, which is five bytes long', () {
      final dir = tempDir();
      final original = file([a, b, c]);
      final f = put(dir, 'box.hive', original);

      garbleFrameValue(f, 2, count: 2);

      final after = f.readAsBytesSync();
      final changed = [
        for (var i = 0; i < after.length; i++)
          if (after[i] != original[i]) i,
      ];
      final valueStart = a.length + b.length + 4 + 5;
      expect(changed, [valueStart, valueStart + 1]);
    });

    test('refuses a count that the value cannot hold, and leaves the file', () {
      final dir = tempDir();
      final original = file([a, b, c]);
      final f = put(dir, 'box.hive', original);

      expect(
        () => garbleFrameValue(f, 1, count: 26),
        throwsA(isA<ArgumentError>()),
      );
      expect(f.readAsBytesSync(), original);
    });
  });

  group('setFrameLength', () {
    test('overwrites the length field of one frame and nothing else', () {
      final dir = tempDir();
      final original = file([a, b, c]);
      final f = put(dir, 'box.hive', original);

      setFrameLength(f, 1, 0x01020304);

      final after = f.readAsBytesSync();
      final changed = [
        for (var i = 0; i < after.length; i++)
          if (after[i] != original[i]) i,
      ];
      expect(changed, everyElement(inInclusiveRange(a.length, a.length + 3)));
      expect(
        ByteData.sublistView(after).getUint32(a.length, Endian.little),
        0x01020304,
      );
      expect(hiveFrames(after), hasLength(1), reason: 'the walk stops there');
    });
  });

  group('truncateTail', () {
    test('cuts the last count bytes, which tears the last frame', () {
      final dir = tempDir();
      final original = file([a, b, c]);
      final f = put(dir, 'box.hive', original);

      truncateTail(f, 7);

      final after = f.readAsBytesSync();
      expect(after, original.sublist(0, original.length - 7));
      expect(hiveFrames(after), hasLength(2));
    });
  });

  group('writeQuarantined', () {
    test('writes <box>.hive.corrupt-<stamp>, the name v2 gave a lost box', () {
      final dir = tempDir();

      final f = writeQuarantined(dir, 'history_box', stamp: 1700000000123);

      expect(f.parent.path, dir.path);
      expect(f.uri.pathSegments.last, 'history_box.hive.corrupt-1700000000123');
      expect(f.readAsBytesSync(), [1, 2, 3], reason: 'the default bytes');
    });

    test('takes the bytes it is given, and has a stamp by default', () {
      final dir = tempDir();

      final f = writeQuarantined(dir, 'library_box', bytes: [9, 8, 7, 6]);

      expect(f.readAsBytesSync(), [9, 8, 7, 6]);
      expect(
        f.uri.pathSegments.last,
        matches(RegExp(r'^library_box\.hive\.corrupt-\d+$')),
      );
    });
  });

  group('writeLockFiles', () {
    test('puts an empty .lock beside each .hive and .hivec, once', () {
      final dir = tempDir();
      put(dir, 'library_box.hive', const [1]);
      put(dir, 'history_box.hivec', const [2]);
      put(dir, 'settings_box.hive', const [3]);
      put(dir, 'settings_box.lock', const [4, 4]);
      writeQuarantined(dir, 'extension_data_box');
      put(dir, 'other.txt', const [5]);

      writeLockFiles(dir);
      final first = _listing(dir);
      writeLockFiles(dir);

      expect(first.keys.toList()..sort(), [
        'extension_data_box.hive.corrupt-1700000000000',
        'history_box.hivec',
        'history_box.lock',
        'library_box.hive',
        'library_box.lock',
        'other.txt',
        'settings_box.hive',
        'settings_box.lock',
      ]);
      expect(first['library_box.lock'], isEmpty);
      expect(first['history_box.lock'], isEmpty);
      expect(first['settings_box.lock'], [
        4,
        4,
      ], reason: 'a lock that is there is left as it is');
      expect(_listing(dir), first, reason: 'a second call changes nothing');
    });
  });

  group('the frame checksum', () {
    test('hiveCrc32 is the standard CRC-32', () {
      // The published check value of CRC-32/ISO-HDLC.
      expect(hiveCrc32('123456789'.codeUnits), 0xCBF43926);
      expect(hiveCrc32(const []), 0);
    });

    test(
      'hiveFrameHasValidChecksum tells a frame from the same frame with a bit '
      'flipped',
      () {
        final whole = frame('key', List<int>.generate(30, (i) => i));
        expect(hiveFrameHasValidChecksum(whole), isTrue);

        for (final index in [0, 5, whole.length ~/ 2, whole.length - 1]) {
          final flipped = Uint8List.fromList(whole)..[index] ^= 0x01;
          expect(
            hiveFrameHasValidChecksum(flipped),
            isFalse,
            reason: 'byte $index',
          );
        }
      },
    );

    test('hiveFrameIsIntact asks it of one frame of a file', () {
      final bytes = file([a, b, c]);
      final frames = hiveFrames(bytes);
      expect(
        [for (final f in frames) hiveFrameIsIntact(bytes, f)],
        [true, true, true],
      );

      // One bit of the middle frame's value: only that frame fails.
      bytes[frames[1].offset + 12] ^= 0x01;
      expect(
        [for (final f in frames) hiveFrameIsIntact(bytes, f)],
        [true, false, true],
      );
    });

    test('hiveFrameIsIntact reads a file that is a view of a buffer', () {
      final padded = Uint8List.fromList([
        9,
        9,
        9,
        ...file([a, b]),
      ]);
      final view = Uint8List.sublistView(padded, 3);
      expect(
        [for (final f in hiveFrames(view)) hiveFrameIsIntact(view, f)],
        [true, true],
      );
    });
  });
}

/// The files of [dir] by name, with their bytes.
Map<String, List<int>> _listing(Directory dir) => {
  for (final entity in dir.listSync())
    if (entity is File) entity.uri.pathSegments.last: entity.readAsBytesSync(),
};
