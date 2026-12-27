import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart';

/// A directory of its own, deleted when the test ends.
Directory tempDir() {
  final dir = Directory.systemTemp.createTempSync('sky_test_fingerprint_');
  addTearDown(() => dir.deleteSync(recursive: true));
  return dir;
}

/// Writes [bytes] to [path] under [dir], making the folders on the way.
File put(Directory dir, String path, List<int> bytes) {
  final file = File('${dir.path}/$path')..createSync(recursive: true);
  file.writeAsBytesSync(bytes);
  return file;
}

void main() {
  group('fingerprint', () {
    test(
      'fingerprint changes with content, size, time and new files',
      () async {
        final dir = tempDir();
        final data = put(dir, 'data.hive', List<int>.filled(64, 7));
        final before = await fingerprint(dir);

        expect(
          await fingerprint(dir),
          before,
          reason: 'an untouched tree gives an equal map',
        );

        // Content, with the length and the modified time put back.
        final modified = data.lastModifiedSync();
        final bytes = data.readAsBytesSync()..[10] = 8;
        data.writeAsBytesSync(bytes);
        data.setLastModifiedSync(modified);
        expect(data.lengthSync(), 64);
        expect(data.lastModifiedSync(), modified);
        final changedContent = await fingerprint(dir);
        expect(changedContent, isNot(before), reason: 'content');

        // Size, with the modified time put back.
        data.writeAsBytesSync([...bytes, 9]);
        data.setLastModifiedSync(modified);
        final changedSize = await fingerprint(dir);
        expect(changedSize, isNot(changedContent), reason: 'size');

        // Time, with the bytes as they were.
        data.setLastModifiedSync(modified.add(const Duration(hours: 1)));
        final changedTime = await fingerprint(dir);
        expect(changedTime, isNot(changedSize), reason: 'modified time');

        // A new file.
        put(dir, 'data.lock', const []);
        final addedFile = await fingerprint(dir);
        expect(addedFile, isNot(changedTime), reason: 'a new file');
        expect(addedFile.keys.toSet(), {'data.hive', 'data.lock'});
      },
    );

    test('a file that is removed or renamed changes it', () async {
      final dir = tempDir();
      final data = put(dir, 'data.hive', const [1, 2, 3]);
      final before = await fingerprint(dir);

      final renamed = data.renameSync('${dir.path}/data.hivec');
      final afterRename = await fingerprint(dir);
      expect(afterRename, isNot(before), reason: 'a rename');
      expect(afterRename.keys, ['data.hivec']);

      renamed.deleteSync();
      expect(await fingerprint(dir), isNot(afterRename), reason: 'a removal');
      expect(await fingerprint(dir), isEmpty);
    });

    test(
      'a changed byte changes it when length and time are the same',
      () async {
        final dir = tempDir();
        final data = put(
          dir,
          'a.bin',
          List<int>.generate(4096, (i) => i % 251),
        );
        final modified = data.lastModifiedSync();
        final before = await fingerprint(dir);

        final bytes = data.readAsBytesSync()..[4095] ^= 0x01;
        data.writeAsBytesSync(bytes);
        data.setLastModifiedSync(modified);

        expect(data.lengthSync(), 4096);
        expect(data.lastModifiedSync(), modified);
        expect(await fingerprint(dir), isNot(before));
      },
    );

    test(
      'it covers files in folders, named with / on every platform',
      () async {
        final dir = tempDir();
        put(dir, 'top.txt', const [1]);
        put(dir, 'a/b/deep.txt', const [2]);
        put(dir, 'a/side.txt', const [3]);

        final map = await fingerprint(dir);

        expect(map.keys, ['a/b/deep.txt', 'a/side.txt', 'top.txt']);
      },
    );

    test(
      'each entry says the length, the modified time and the sha256',
      () async {
        final dir = tempDir();
        // The sha256 of the three bytes "abc" is a published test vector.
        final file = put(dir, 'abc.txt', 'abc'.codeUnits);

        final entry = (await fingerprint(dir))['abc.txt']!;

        expect(entry, contains('3 bytes'));
        expect(
          entry,
          contains(
            'ba7816bf8f01cfea414140de5dae2223'
            'b00361a396177a9cb410ff61f20015ad',
          ),
        );
        expect(
          entry,
          contains(file.lastModifiedSync().toUtc().toIso8601String()),
        );
      },
    );

    test(
      'a directory path with a trailing separator names the same files',
      () async {
        final dir = tempDir();
        put(dir, 'x/y.txt', const [1]);

        final plain = await fingerprint(dir);
        final trailing = await fingerprint(
          Directory('${dir.path}${Platform.pathSeparator}'),
        );

        expect(trailing, plain);
        expect(plain.keys, ['x/y.txt']);
      },
    );

    test('an empty directory has an empty fingerprint', () async {
      expect(await fingerprint(tempDir()), isEmpty);
    });

    test('a directory that does not exist is an error, not an empty map', () {
      final dir = tempDir();
      expect(fingerprint(Directory('${dir.path}/nope')), throwsArgumentError);
    });
  });
}
