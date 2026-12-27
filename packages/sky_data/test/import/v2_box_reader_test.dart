import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart';
import 'package:sky_test/sky_test.dart';

import '../support/hive_fixtures.dart';

/// Ten library rows, keyed `u0` to `u9`, which is also the order Hive keeps.
Map<String, Object?> tenRows() => {
  for (var i = 0; i < 10; i++) 'u$i': libraryRow('u$i'),
};

/// What Hive says when a frame's checksum does not match, or a frame is cut off
/// or has a length that cannot be one. The memory backend says it for all three.
final Matcher _hiveChecksumComplaint = allOf(
  startsWith('HiveError'),
  contains('Wrong checksum'),
);

/// A key too long for its frame: a label for the test, the box it was in, the
/// key, whether the real Hive writes that frame, why it misparses, and what
/// Hive says about it.
typedef _LongKey = (String, V2Box, String, bool, String, Matcher);

/// What [_whereMapped] notes of a snapshot, and the isolate it ran in.
typedef _Mapped = ({
  String? isolate,
  BoxReadOutcome outcome,
  List<Object> keys,
  String? sourcePath,
  int droppedBytes,
});

/// A mapping for [V2BoxReader.readWith] that says where it ran. Top-level, so
/// that it can be sent to the worker.
_Mapped _whereMapped(V2BoxSnapshot snapshot) => (
  isolate: Isolate.current.debugName,
  outcome: snapshot.outcome,
  keys: snapshot.entries.keys.toList(),
  sourcePath: snapshot.sourcePath,
  droppedBytes: snapshot.droppedBytes,
);

Never _failToMap(V2BoxSnapshot snapshot) =>
    throw StateError('the mapping failed');

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('sky_data_v2_box_reader_');
    addTearDown(() => dir.deleteSync(recursive: true));
  });

  /// Reads [box] and checks that the directory is exactly what it was, with
  /// the lock file that v2 leaves beside each box in it: a read that opened a
  /// box through Hive's file backend would delete that lock.
  Future<V2BoxSnapshot> readUntouched(V2Box box) async {
    writeLockFiles(dir);
    final before = await fingerprint(dir);
    final snapshot = await V2BoxReader(dir).read(box);
    expect(
      await fingerprint(dir),
      before,
      reason: 'the reader must not write, rename, truncate or lock anything',
    );
    return snapshot;
  }

  String pathOf(String fileName) => p.join(dir.path, fileName);

  group('V2Box', () {
    test('names the five boxes by the file names v2 gave them', () {
      expect(
        {for (final box in V2Box.values) box: box.fileName},
        {
          V2Box.library: 'library_box',
          V2Box.settings: 'settings_box',
          V2Box.extensionData: 'extension_data_box',
          V2Box.downloads: 'download_metadata_box',
          V2Box.history: 'history_box',
        },
      );
    });
  });

  group('V2BoxReader.read', () {
    test('reads a box without touching the directory', () async {
      await writeHiveBox(dir, 'library_box', {
        'u1': {'title': 'A', 'url': 'u1'},
      });
      // v2's directory has a lock beside each box. It has to be in the
      // fingerprint: a read through Hive's file backend takes the lock and
      // removes it again, and on a directory without one leaves no trace.
      writeLockFiles(dir);
      final before = await fingerprint(dir);
      expect(before.keys, ['library_box.hive', 'library_box.lock']);

      final snap = await V2BoxReader(dir).read(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.ok);
      expect(snap.entries['u1'], {'title': 'A', 'url': 'u1'});
      expect(
        await fingerprint(dir),
        before,
        reason: 'no .lock taken or removed, no truncation, no rename',
      );
      expect(snap.box, V2Box.library);
      expect(snap.sourcePath, pathOf('library_box.hive'));
      expect(snap.goodFrames, 1);
      expect(snap.badFrames, 0);
      expect(snap.droppedBytes, 0);
      expect(snap.firstError, isNull);
    });

    test('an ok read counts frames, not entries', () async {
      // Four frames: put a, put b, put a over the first, delete b.
      await writeHiveBox(dir, 'library_box', {'a': 1, 'b': 2});
      await writeHiveBox(dir, 'library_box', {'a': 3}, thenDelete: ['b']);

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.ok);
      expect(snap.entries, {'a': 3});
      expect(snap.goodFrames, 4);
      expect(snap.badFrames, 0);
      expect(snap.droppedBytes, 0);
      expect(snap.firstError, isNull);
    });

    test('reads each of the five boxes from its own file', () async {
      for (final box in V2Box.values) {
        await writeHiveBox(dir, box.fileName, {'key of ${box.name}': box.name});
      }
      writeLockFiles(dir);
      final before = await fingerprint(dir);
      expect(before.keys.where((path) => path.endsWith('.lock')), hasLength(5));

      final snapshots = await Future.wait([
        for (final box in V2Box.values) V2BoxReader(dir).read(box),
      ]);

      for (final snap in snapshots) {
        expect(snap.outcome, BoxReadOutcome.ok, reason: snap.box.name);
        expect(snap.entries, {'key of ${snap.box.name}': snap.box.name});
        expect(snap.sourcePath, pathOf('${snap.box.fileName}.hive'));
        expect(snap.firstError, isNull, reason: snap.box.name);
      }
      expect(await fingerprint(dir), before, reason: 'locks and boxes alike');
    });

    test('an empty box file is a box with no entries', () async {
      File(pathOf('settings_box.hive')).writeAsBytesSync(const []);

      final snap = await readUntouched(V2Box.settings);

      expect(snap.outcome, BoxReadOutcome.ok);
      expect(snap.entries, isEmpty);
      expect(snap.goodFrames, 0);
      expect(snap.sourcePath, pathOf('settings_box.hive'));
    });

    test(
      'values come back as maps with String keys, lists and scalars',
      () async {
        await writeHiveBox(dir, 'download_metadata_box', {
          'task': {
            'item': {
              'title': 'T',
              'episodes': [
                {'season': 1, 'name': 'E1'},
                {'season': 2, 'name': null},
              ],
              'tags': <String>['a', 'b'],
            },
            'timestamp': 1700000000000,
            'ratio': 0.5,
            'done': true,
            'nothing': null,
          },
          'strings': <String>['x', 'y'],
          'bytes': Uint8List.fromList([1, 2, 3]),
          'when': DateTime.utc(2020, 1, 2),
          'mixed': <Object?>[1, 'two', null],
          // Rows that are not maps, as messy installs have them.
          'null row': null,
          'text row': 'not a map',
          'int row': 5,
        });

        final snap = await readUntouched(V2Box.downloads);

        expect(snap.outcome, BoxReadOutcome.ok);
        expect(snap.entries['task'], {
          'item': {
            'title': 'T',
            'episodes': [
              {'season': 1, 'name': 'E1'},
              {'season': 2, 'name': null},
            ],
            'tags': ['a', 'b'],
          },
          'timestamp': 1700000000000,
          'ratio': 0.5,
          'done': true,
          'nothing': null,
        });
        expect(snap.entries['strings'], ['x', 'y']);
        expect(snap.entries['bytes'], [1, 2, 3]);
        expect(snap.entries['mixed'], [1, 'two', null]);
        expect(snap.entries['text row'], 'not a map');
        expect(snap.entries['int row'], 5);
        expect(
          snap.entries.containsKey('null row'),
          isTrue,
          reason: 'a null value is an entry; only a delete removes one',
        );
        expect(snap.entries['null row'], isNull);
        expect(
          snap.entries['when'],
          isNull,
          reason: 'a DateTime is not a type v2 stored; it must not leak out',
        );
        expect(snap.entries.containsKey('when'), isTrue);

        // The declared shapes, not just equal contents: a consumer may cast.
        final task = snap.entries['task']! as Map<String, Object?>;
        final item = task['item']! as Map<String, Object?>;
        expect(item['episodes'], isA<List<Object?>>());
        expect(item['episodes'], isNot(isA<List<Map<String, Object?>>>()));
        expect(
          (item['episodes']! as List<Object?>).first,
          isA<Map<String, Object?>>(),
        );
        expect(item['tags'], isA<List<Object?>>());
        expect(
          item['tags'],
          isNot(isA<List<String>>()),
          reason: 'every list is a List<Object?>, as the interface says',
        );
        expect(snap.entries['strings'], isNot(isA<List<String>>()));
        expect(snap.entries['bytes'], isNot(isA<Uint8List>()));
      },
    );

    test(
      'keys come back in Hive order: ints first, then strings sorted',
      () async {
        // Written out of order; Hive keeps the keys sorted.
        File(pathOf('history_box.hive')).writeAsBytesSync([
          ...encodeHivePut('b', 'string b'),
          ...encodeHivePut(2, 'int two'),
          ...encodeHivePut('B', 'string capital b'),
          ...encodeHivePut('a', 'string a'),
          ...encodeHivePut(1, 'int one'),
        ]);

        final snap = await readUntouched(V2Box.history);

        expect(snap.outcome, BoxReadOutcome.ok);
        expect(snap.entries.keys.toList(), [1, 2, 'B', 'a', 'b']);
        expect(snap.entries[1], 'int one');
        expect(snap.entries['B'], 'string capital b');
      },
    );

    test('a salvaged box keeps Hive order too', () async {
      File(pathOf('history_box.hive')).writeAsBytesSync([
        ...encodeHivePut('b', 'string b'),
        ...encodeHivePut(2, 'int two'),
        ...encodeHivePut('bad', 'garbled below'),
        ...encodeHivePut('a', 'string a'),
        ...encodeHivePut(1, 'int one'),
      ]);
      garbleFrameValue(hiveFile(dir, 'history_box'), 2, count: 4);

      final snap = await readUntouched(V2Box.history);

      expect(snap.outcome, BoxReadOutcome.salvaged);
      expect(snap.entries.keys.toList(), [1, 2, 'a', 'b']);
    });

    test('a torn tail is salvaged up to the last whole frame', () async {
      await writeHiveBox(dir, 'library_box', tenRows());
      final file = hiveFile(dir, 'library_box');
      final lastFrame = hiveFrames(file.readAsBytesSync()).last;
      truncateTail(file, 7);

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.salvaged);
      expect(snap.entries.keys, [for (var i = 0; i < 9; i++) 'u$i']);
      expect(snap.entries['u8'], libraryRow('u8'));
      expect(snap.goodFrames, 9);
      expect(snap.badFrames, 0);
      expect(snap.droppedBytes, lastFrame.length - 7);
      expect(snap.sourcePath, pathOf('library_box.hive'));
      expect(snap.firstError, _hiveChecksumComplaint);
    });

    test('fewer than four bytes after the last frame are dropped', () async {
      await writeHiveBox(dir, 'library_box', tenRows());
      hiveFile(
        dir,
        'library_box',
      ).writeAsBytesSync(const [9, 0, 0], mode: FileMode.append, flush: true);

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.salvaged);
      expect(snap.entries.keys, [for (var i = 0; i < 10; i++) 'u$i']);
      expect(snap.goodFrames, 10);
      expect(snap.badFrames, 0);
      expect(snap.droppedBytes, 3);
    });

    test(
      'a garbled middle frame is skipped and later frames are kept',
      () async {
        await writeHiveBox(dir, 'library_box', tenRows());
        garbleFrameValue(hiveFile(dir, 'library_box'), 5, count: 8);

        final snap = await readUntouched(V2Box.library);

        expect(snap.outcome, BoxReadOutcome.salvaged);
        expect(snap.entries, hasLength(9));
        expect(snap.entries.keys, [
          for (var i = 0; i < 10; i++)
            if (i != 5) 'u$i',
        ]);
        expect(snap.entries['u9'], libraryRow('u9'));
        expect(snap.goodFrames, 9);
        expect(snap.badFrames, 1);
        expect(snap.droppedBytes, 0);
        expect(snap.firstError, _hiveChecksumComplaint);
      },
    );

    test('a garbled first and last frame cost only those frames', () async {
      await writeHiveBox(dir, 'library_box', tenRows());
      final file = hiveFile(dir, 'library_box');
      garbleFrameValue(file, 0);
      garbleFrameValue(file, 9);

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.salvaged);
      expect(snap.entries.keys, [for (var i = 1; i < 9; i++) 'u$i']);
      expect(snap.goodFrames, 8);
      expect(snap.badFrames, 2);
      expect(snap.droppedBytes, 0);
    });

    test('a garbled frame and a torn tail are both reported', () async {
      await writeHiveBox(dir, 'library_box', tenRows());
      final file = hiveFile(dir, 'library_box');
      garbleFrameValue(file, 2);
      truncateTail(file, 3);

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.salvaged);
      expect(snap.entries.keys, [
        for (var i = 0; i < 9; i++)
          if (i != 2) 'u$i',
      ]);
      expect(snap.goodFrames, 8);
      expect(snap.badFrames, 1);
      expect(snap.droppedBytes, greaterThan(0));
    });

    test('a later delete frame still deletes after salvage', () async {
      // put a, put b, put c, delete a; then b is garbled.
      await writeHiveBox(
        dir,
        'library_box',
        {'a': libraryRow('a'), 'b': libraryRow('b'), 'c': libraryRow('c')},
        thenDelete: ['a'],
      );
      garbleFrameValue(hiveFile(dir, 'library_box'), 1);

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.salvaged);
      expect(snap.entries.keys, ['c']);
      expect(snap.entries.containsKey('a'), isFalse);
      expect(snap.goodFrames, 3);
      expect(snap.badFrames, 1);
    });

    test('a later put still replaces an earlier one after salvage', () async {
      // put a=old, then (a second run of v2) put a=new and b; b is garbled.
      await writeHiveBox(dir, 'library_box', {'a': 'old'});
      await writeHiveBox(dir, 'library_box', {
        'a': 'new',
        'b': libraryRow('b'),
      });
      garbleFrameValue(hiveFile(dir, 'library_box'), 2);

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.salvaged);
      expect(snap.entries, {'a': 'new'});
      expect(snap.goodFrames, 2);
      expect(snap.badFrames, 1);
    });

    test(
      'salvage can give back an older value: the newest save is garbled',
      () async {
        // The player saved a position twice; the second save did not survive.
        await writeHiveBox(dir, 'history_box', {
          'title': {'position': 100},
        });
        await writeHiveBox(dir, 'history_box', {
          'title': {'position': 900},
        });
        garbleFrameValue(hiveFile(dir, 'history_box'), 1);

        final snap = await readUntouched(V2Box.history);

        expect(snap.outcome, BoxReadOutcome.salvaged);
        expect(snap.entries, {
          'title': {'position': 100},
        });
        expect(snap.goodFrames, 1);
        expect(snap.badFrames, 1);
      },
    );

    test(
      'salvage can bring a deleted entry back: its delete frame is torn',
      () async {
        // put a, put b, delete a; the last frame is cut short.
        await writeHiveBox(
          dir,
          'library_box',
          {'a': libraryRow('a'), 'b': libraryRow('b')},
          thenDelete: ['a'],
        );
        truncateTail(hiveFile(dir, 'library_box'), 3);

        final snap = await readUntouched(V2Box.library);

        expect(snap.outcome, BoxReadOutcome.salvaged);
        expect(snap.entries.keys, ['a', 'b'], reason: 'the lost delete');
        expect(snap.goodFrames, 2);
        expect(snap.badFrames, 0);
        expect(snap.droppedBytes, greaterThan(0));
      },
    );

    test('a salvaged settings box keeps every kind of value exactly', () async {
      final settings = <String, Object?>{
        'active_provider_id': null,
        'always_on_top': true,
        'declined_update_tag': 'v2.8.0',
        'download_concurrency': 3,
        'player_sub_bg_opacity': 0.5,
        'player_sub_color': 0xFFFFFFFF,
        'player_sub_raise': -1.25,
        'player_sub_size': 22.0,
        'search_history': <String>['one', 'two'],
        'zz_garbled': 'twenty characters...',
      };
      await writeHiveBox(dir, 'settings_box', settings);
      garbleFrameValue(hiveFile(dir, 'settings_box'), settings.length - 1);

      final snap = await readUntouched(V2Box.settings);

      expect(snap.outcome, BoxReadOutcome.salvaged);
      expect(snap.entries, {...settings}..remove('zz_garbled'));
      // Equal is not enough: 22.0 == 22 in Dart. A double stored as an int
      // would reset a setting, so the types are pinned too.
      expect(snap.entries['player_sub_size'], isA<double>());
      expect(snap.entries['player_sub_bg_opacity'], isA<double>());
      expect(snap.entries['player_sub_raise'], isA<double>());
      expect(snap.entries['download_concurrency'], isA<int>());
      expect(snap.entries['player_sub_color'], isA<int>());
      expect(snap.entries['always_on_top'], isTrue);
      expect(snap.entries['active_provider_id'], isNull);
      expect(snap.entries.containsKey('active_provider_id'), isTrue);
    });

    test('a value that cannot be reduced to plain data makes its frame bad, with the reason', () async {
      // A HiveList needs the box it points into, which a read does not have;
      // v2 never stored one. The frame is whole and checked, and Hive opens it,
      // so this stands for any failure in reducing a value: the frame is
      // skipped, and the reader's own error is kept, not mistaken for damage.
      await writeHiveBox(dir, 'library_box', {
        'u1': libraryRow('u1'),
        'u3': libraryRow('u3'),
      });
      final file = hiveFile(dir, 'library_box');
      final written = file.readAsBytesSync();
      final second = hiveFrames(written)[1];
      final hiveList = encodeHiveRaw('u2', [
        12, // a HiveList
        1, 0, 0, 0, // of one key
        3, ...'abc'.codeUnits, // in the box abc
        1, 1, ...'k'.codeUnits, // the string key k
      ]);
      file.writeAsBytesSync([
        ...written.sublist(0, second.offset),
        ...hiveList,
        ...written.sublist(second.offset),
      ]);

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.salvaged);
      expect(snap.entries.keys, ['u1', 'u3']);
      expect(snap.goodFrames, 2);
      expect(snap.badFrames, 1);
      expect(snap.firstError, contains('open the box "abc"'));
      expect(snap.firstError, isNot(contains('checksum')));
    });

    // Hive 2.2.3 writes a string key's length in one byte
    // (BinaryWriterImpl.writeKey), and its only guard is an assert on the key's
    // UTF-16 length (Frame.assertKey): it is blind to non-ASCII text, and
    // release builds strip it. So v2 wrote some keys as whole frames with a
    // valid checksum that no longer read back as they were written, and Hive's
    // own open of the file fails on them. Two kinds of key:
    //
    // - Up to 255 UTF-16 units and over 255 UTF-8 bytes, a long non-ASCII URL:
    //   the real Hive writes it, with asserts on or off. The file here is
    //   written by Hive itself, and hive_fixtures_test.dart proves it is byte
    //   for byte what the encoder writes.
    // - Over 255 UTF-16 units, such as an extension's key (v2 hashes the keys
    //   of the library and history boxes above 250 units, not these): only a
    //   release build wrote it. The frame is built by the encoder.
    for (final (label, box, key, byRealHive, why, error) in <_LongKey>[
      (
        '200 CJK characters, 600 bytes',
        V2Box.library,
        '链' * 200,
        true,
        'the length byte, 88, ends inside a character: the strict UTF-8 '
            'decoder throws',
        startsWith('FormatException'),
      ),
      (
        '150 accented characters, 300 bytes',
        V2Box.library,
        'é' * 150,
        true,
        'the length byte, 44, ends the key on a character boundary, and the '
            'rest of the key is read as a value with an unknown type id',
        allOf(startsWith('HiveError'), contains('unknown typeId')),
      ),
      (
        '300 ASCII characters, an extension key written by a release build',
        V2Box.extensionData,
        'ns::${'k' * 296}',
        false,
        'the length byte, 44, ends the key after 44 characters, and the rest '
            'of the key is read as a value with an unknown type id',
        allOf(startsWith('HiveError'), contains('unknown typeId')),
      ),
    ]) {
      test('a key over 255 UTF-8 bytes, as v2 wrote it, '
          'is skipped and the rest kept ($label)', () async {
        const good = {'u1': 'value of u1', 'u3': 'value of u3'};
        const long = 'value of the long key';
        final file = hiveFile(dir, box.fileName);
        if (byRealHive) {
          await writeHiveBox(dir, box.fileName, {
            'u1': good['u1'],
            key: long,
            'u3': good['u3'],
          });
        } else {
          await writeHiveBox(dir, box.fileName, good);
          final written = file.readAsBytesSync();
          final second = hiveFrames(written)[1];
          file.writeAsBytesSync([
            ...written.sublist(0, second.offset),
            ...encodeHivePut(key, long),
            ...written.sublist(second.offset),
          ]);
        }
        final bytes = file.readAsBytesSync();
        final frames = hiveFrames(bytes);
        expect(frames, hasLength(3), reason: 'the walk finds all three frames');
        final bad = Uint8List.sublistView(
          bytes,
          frames[1].offset,
          frames[1].offset + frames[1].length,
        );
        expect(
          hiveFrameHasValidChecksum(bad),
          isTrue,
          reason: 'a whole, checked frame, not a garbled one ($why)',
        );

        final snap = await readUntouched(box);

        expect(snap.outcome, BoxReadOutcome.salvaged);
        expect(snap.entries, good);
        expect(snap.goodFrames, 2);
        expect(snap.badFrames, 1);
        expect(snap.droppedBytes, 0);
        expect(snap.firstError, error, reason: 'what Hive says is wrong');
      });
    }

    test('a length field below the minimum of 8 ends the walk', () async {
      await writeHiveBox(dir, 'library_box', tenRows());
      final file = hiveFile(dir, 'library_box');
      final frames = hiveFrames(file.readAsBytesSync());
      final total = file.lengthSync();
      setFrameLength(file, 4, 7);

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.salvaged);
      expect(snap.entries.keys, [for (var i = 0; i < 4; i++) 'u$i']);
      expect(snap.goodFrames, 4);
      expect(
        snap.badFrames,
        0,
        reason:
            'a length below 8 is no frame: it is not probed, and the walk '
            'does not go on from a made-up offset',
      );
      expect(snap.droppedBytes, total - frames[4].offset);
    });

    test(
      'a length of exactly 8 is a frame with no key: bad, and the walk goes on',
      () async {
        // 8 is the smallest length Hive accepts: the length field and the
        // checksum with nothing between them. A length of 7 ends the walk (the
        // test above); 8 is a frame, which fails to read for want of a key.
        await writeHiveBox(dir, 'library_box', {
          'u1': libraryRow('u1'),
          'u2': libraryRow('u2'),
        });
        final file = hiveFile(dir, 'library_box');
        final bytes = file.readAsBytesSync();
        final second = hiveFrames(bytes)[1];
        final keyless = Uint8List(8);
        ByteData.sublistView(keyless).setUint32(0, 8, Endian.little);
        ByteData.sublistView(keyless)
            .setUint32(4, hiveCrc32(keyless.sublist(0, 4)), Endian.little);
        file.writeAsBytesSync([
          ...bytes.sublist(0, second.offset),
          ...keyless,
          ...bytes.sublist(second.offset),
        ]);

        final snap = await readUntouched(V2Box.library);

        expect(snap.outcome, BoxReadOutcome.salvaged);
        expect(snap.entries.keys, ['u1', 'u2']);
        expect(snap.goodFrames, 2);
        expect(snap.badFrames, 1);
        expect(snap.droppedBytes, 0);
      },
    );

    test(
      'a length field that runs past the end of the file ends the walk',
      () async {
        await writeHiveBox(dir, 'library_box', tenRows());
        final file = hiveFile(dir, 'library_box');
        final frames = hiveFrames(file.readAsBytesSync());
        final total = file.lengthSync();
        setFrameLength(file, 6, total - frames[6].offset + 1);

        final snap = await readUntouched(V2Box.library);

        expect(snap.outcome, BoxReadOutcome.salvaged);
        expect(snap.entries.keys, [for (var i = 0; i < 6; i++) 'u$i']);
        expect(snap.goodFrames, 6);
        expect(snap.badFrames, 0);
        expect(snap.droppedBytes, total - frames[6].offset);
      },
    );

    test('a file with no frame in it is unreadable, not an error', () async {
      File(pathOf('library_box.hive'))
          .writeAsBytesSync(List<int>.filled(100, 0xFF));

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.unreadable);
      expect(snap.entries, isEmpty);
      expect(snap.goodFrames, 0);
      expect(snap.badFrames, 0);
      expect(snap.droppedBytes, 100);
      expect(snap.sourcePath, pathOf('library_box.hive'));
      expect(snap.firstError, _hiveChecksumComplaint);
    });

    test('a box whose every frame is bad is unreadable', () async {
      await writeHiveBox(dir, 'library_box', {
        'u1': libraryRow('u1'),
        'u2': libraryRow('u2'),
        'u3': libraryRow('u3'),
      });
      final file = hiveFile(dir, 'library_box');
      for (var i = 0; i < 3; i++) {
        garbleFrameValue(file, i);
      }

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.unreadable);
      expect(snap.entries, isEmpty);
      expect(snap.goodFrames, 0);
      expect(snap.badFrames, 3);
      expect(snap.droppedBytes, 0);
    });

    test('a box torn inside its first frame is unreadable', () async {
      await writeHiveBox(dir, 'library_box', {'u1': libraryRow('u1')});
      final file = hiveFile(dir, 'library_box');
      final length = file.lengthSync();
      truncateTail(file, 5);

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.unreadable);
      expect(snap.entries, isEmpty);
      expect(snap.droppedBytes, length - 5);
    });

    test('only a .hivec present is read as the box', () async {
      await writeHiveBox(dir, 'library_box', tenRows());
      copyToHivec(dir, 'library_box');
      hiveFile(dir, 'library_box').deleteSync();

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.ok);
      expect(snap.entries.keys, [for (var i = 0; i < 10; i++) 'u$i']);
      expect(snap.sourcePath, pathOf('library_box.hivec'));
      expect(
        hiveFile(dir, 'library_box').existsSync(),
        isFalse,
        reason: 'Hive would have renamed it to .hive; the reader must not',
      );
      expect(hivecFile(dir, 'library_box').existsSync(), isTrue);
    });

    test('with both a .hive and a .hivec, the .hive wins', () async {
      await writeHiveBox(dir, 'library_box', {'u0': libraryRow('u0')});
      final older = hiveFile(dir, 'library_box').readAsBytesSync();
      await writeHiveBox(dir, 'library_box', {'u1': libraryRow('u1')});
      // Written last: opening the box with Hive, as the line above does,
      // deletes a .hivec that sits next to the .hive. This one is what an
      // interrupted compaction leaves: a copy cut off in the middle.
      hivecFile(
        dir,
        'library_box',
      ).writeAsBytesSync(older.sublist(0, older.length - 7));

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.ok);
      expect(snap.entries.keys, ['u0', 'u1']);
      expect(snap.sourcePath, pathOf('library_box.hive'));
      expect(
        hivecFile(dir, 'library_box').existsSync(),
        isTrue,
        reason: 'Hive would have deleted it; the reader must not',
      );
    });

    test('a damaged .hivec is salvaged where it is', () async {
      await writeHiveBox(dir, 'library_box', tenRows());
      final copy = copyToHivec(dir, 'library_box');
      hiveFile(dir, 'library_box').deleteSync();
      truncateTail(copy, 7);

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.salvaged);
      expect(snap.entries.keys, [for (var i = 0; i < 9; i++) 'u$i']);
      expect(snap.sourcePath, pathOf('library_box.hivec'));
    });

    test('a missing box is missing, not an error', () async {
      final snap = await readUntouched(V2Box.history);

      expect(snap.outcome, BoxReadOutcome.missing);
      expect(snap.box, V2Box.history);
      expect(snap.entries, isEmpty);
      expect(snap.sourcePath, isNull);
      expect(snap.goodFrames, 0);
      expect(snap.badFrames, 0);
      expect(snap.droppedBytes, 0);
      expect(snap.firstError, isNull);
    });

    test('a directory that is not there holds no boxes', () async {
      final snap = await V2BoxReader(Directory(pathOf('no_such_directory')))
          .read(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.missing);
      expect(snap.entries, isEmpty);
      expect(
        Directory(pathOf('no_such_directory')).existsSync(),
        isFalse,
        reason: 'Hive would have created it',
      );
    });

    test('a quarantined file is not the box', () async {
      writeQuarantined(dir, 'library_box');

      final snap = await readUntouched(V2Box.library);

      expect(snap.outcome, BoxReadOutcome.missing);
    });

    test('a file that cannot be read is an error, not an unreadable box', () async {
      // An unreadable box would be written off as lost, with the import marked
      // done. A file system error is not a verdict on the data: it stays an
      // error so that the import can be run again.
      await writeHiveBox(dir, 'library_box', tenRows());
      final file = hiveFile(dir, 'library_box');
      addTearDown(() => Process.runSync('chmod', ['644', file.path]));
      Process.runSync('chmod', ['000', file.path]);
      try {
        file.readAsBytesSync();
        markTestSkipped('the file is readable despite chmod 000 (root?)');
        return;
      } on FileSystemException {
        // As intended: this process cannot read it either.
      }

      await expectLater(
        V2BoxReader(dir).read(V2Box.library),
        throwsA(isA<FileSystemException>()),
      );
    }, skip: Platform.isWindows ? 'chmod has no effect on Windows' : false);

    // The worst case of lowestMaxHold is six runs and the pauses between them,
    // and the salvage opens 5,000 boxes in memory in each run: on a busy machine
    // that is past the default 30 seconds, so these two get a minute.
    test('parsing 5,000 rows keeps the calling isolate responsive', () async {
      await writeHiveBox(dir, 'history_box', {
        for (var i = 0; i < 5000; i++)
          'https://site.test/title/$i': historyRow(i),
      });
      late V2BoxSnapshot snap;

      final gap = await lowestMaxHold(() async {
        snap = await V2BoxReader(dir).read(V2Box.history);
      });

      expect(snap.outcome, BoxReadOutcome.ok);
      expect(snap.entries, hasLength(5000));
      expect(snap.goodFrames, 5000);
      expect(snap.entries['https://site.test/title/4999'], historyRow(4999));
      expect(gap, lessThan(kFrameBudget));
    }, timeout: const Timeout(Duration(minutes: 1)));

    test('salvaging 5,000 rows keeps the calling isolate responsive', () async {
      await writeHiveBox(dir, 'history_box', {
        for (var i = 0; i < 5000; i++)
          'https://site.test/title/$i': historyRow(i),
      });
      final file = hiveFile(dir, 'history_box');
      garbleFrameValue(file, 2500);
      truncateTail(file, 7);
      late V2BoxSnapshot snap;

      final gap = await lowestMaxHold(() async {
        snap = await V2BoxReader(dir).read(V2Box.history);
      });

      expect(snap.outcome, BoxReadOutcome.salvaged);
      expect(snap.entries, hasLength(4998));
      expect(snap.goodFrames, 4998);
      expect(snap.badFrames, 1);
      // The rows themselves, ints and nulls included: the first, the two
      // either side of the garbled one, and the last whole one.
      for (final i in [0, 2499, 2501, 4998]) {
        expect(
          snap.entries['https://site.test/title/$i'],
          historyRow(i),
          reason: 'row $i',
        );
      }
      expect(snap.entries.containsKey('https://site.test/title/2500'), isFalse);
      expect(snap.entries.containsKey('https://site.test/title/4999'), isFalse);
      expect(gap, lessThan(kFrameBudget));
    }, timeout: const Timeout(Duration(minutes: 1)));
  });

  group('V2BoxReader.readWith', () {
    test('maps the snapshot in the isolate that parsed it', () async {
      await writeHiveBox(dir, 'library_box', tenRows());
      final before = await fingerprint(dir);

      final mapped = await V2BoxReader(dir)
          .readWith(V2Box.library, _whereMapped);

      expect(mapped.isolate, 'v2import_library_box');
      expect(mapped.isolate, isNot(Isolate.current.debugName));
      expect(mapped.outcome, BoxReadOutcome.ok);
      expect(mapped.keys, [for (var i = 0; i < 10; i++) 'u$i']);
      expect(mapped.sourcePath, pathOf('library_box.hive'));
      expect(await fingerprint(dir), before);
    });

    test('maps a salvaged snapshot with its counts', () async {
      await writeHiveBox(dir, 'library_box', tenRows());
      truncateTail(hiveFile(dir, 'library_box'), 7);

      final mapped = await V2BoxReader(dir)
          .readWith(V2Box.library, _whereMapped);

      expect(mapped.outcome, BoxReadOutcome.salvaged);
      expect(mapped.keys, [for (var i = 0; i < 9; i++) 'u$i']);
      expect(mapped.droppedBytes, greaterThan(0));
    });

    test('maps a missing box, which has nothing to parse, here', () async {
      final mapped = await V2BoxReader(dir)
          .readWith(V2Box.history, _whereMapped);

      expect(mapped.outcome, BoxReadOutcome.missing);
      expect(mapped.keys, isEmpty);
      expect(mapped.sourcePath, isNull);
      expect(mapped.isolate, Isolate.current.debugName);
    });

    test('read is readWith that keeps the snapshot as it is', () async {
      await writeHiveBox(dir, 'library_box', tenRows());

      final read = await V2BoxReader(dir).read(V2Box.library);
      final mapped = await V2BoxReader(dir)
          .readWith(V2Box.library, (snapshot) => snapshot);

      expect(read.entries, mapped.entries);
      expect(read.outcome, mapped.outcome);
      expect(read.goodFrames, mapped.goodFrames);
      expect(read.sourcePath, mapped.sourcePath);
    });

    test('an error the mapping throws reaches the caller', () async {
      await writeHiveBox(dir, 'library_box', tenRows());

      await expectLater(
        V2BoxReader(dir).readWith<void>(V2Box.library, _failToMap),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('V2BoxReader.hasV2Data', () {
    test(
      'is false for an empty directory and for one that is not there',
      () async {
        expect(await V2BoxReader(dir).hasV2Data(), isFalse);
        expect(
          await V2BoxReader(Directory(pathOf('no_such_directory'))).hasV2Data(),
          isFalse,
        );
      },
    );

    for (final box in V2Box.values) {
      test('is true when only ${box.fileName}.hive is there', () async {
        await writeHiveBox(dir, box.fileName, {'k': 'v'});

        expect(await V2BoxReader(dir).hasV2Data(), isTrue);
      });
    }

    test('is true for a box that has only a .hivec', () async {
      await writeHiveBox(dir, 'settings_box', {'k': 'v'});
      copyToHivec(dir, 'settings_box');
      hiveFile(dir, 'settings_box').deleteSync();

      expect(await V2BoxReader(dir).hasV2Data(), isTrue);
    });

    test('is true for an empty box: an unused install still imports', () async {
      File(pathOf('history_box.hive')).writeAsBytesSync(const []);

      expect(await V2BoxReader(dir).hasV2Data(), isTrue);
    });

    // A box v2 moved aside is never read, but the import's report lists it, so
    // an install that has nothing else still runs the import.
    for (final box in V2Box.values) {
      test(
        'is true when only ${box.fileName}.hive.corrupt-<ms> is there',
        () async {
          writeQuarantined(dir, box.fileName);
          final before = await fingerprint(dir);

          expect(await V2BoxReader(dir).hasV2Data(), isTrue);
          expect(await fingerprint(dir), before);
        },
      );
    }

    test('is false when there is only what v2 leaves around a box', () async {
      for (final name in [
        'library_box.lock',
        'library_box.hive.lock',
        'other_box.hive',
        'library_box.txt',
        'x_library_box.hive',
        'history_box.hive.bak',
        // Look like a box moved aside, and are not.
        'other_box.hive.corrupt-1700000000000',
        'library_box.lock.corrupt-1700000000000',
        'library_box.hive.corrupt-',
      ]) {
        File(pathOf(name)).writeAsBytesSync(const [1, 2, 3]);
      }
      final before = await fingerprint(dir);

      expect(await V2BoxReader(dir).hasV2Data(), isFalse);
      expect(await fingerprint(dir), before);
    });

    // It was false once, and the import was marked done for good (7A-R6).
    test(
      'fails when the directory cannot be listed and shows no box',
      () async {
        // Its files can be opened by name (the x bit), so a box would be found;
        // what v2 moved aside can only be found by a listing (the r bit).
        writeQuarantined(dir, 'history_box');
        addTearDown(() => Process.runSync('chmod', ['755', dir.path]));
        Process.runSync('chmod', ['311', dir.path]);
        try {
          dir.listSync();
          markTestSkipped('the directory lists despite chmod 311 (root?)');
          return;
        } on FileSystemException {
          // As intended: this process cannot list it either.
        }

        await expectLater(
          V2BoxReader(dir).hasV2Data(),
          throwsA(isA<FileSystemException>()),
        );
        Process.runSync('chmod', ['755', dir.path]);
        await writeHiveBox(dir, 'history_box', {'k': 'v'});
        Process.runSync('chmod', ['311', dir.path]);
        expect(await V2BoxReader(dir).hasV2Data(), isTrue);
      },
      skip: Platform.isWindows ? 'chmod has no effect on Windows' : false,
    );

    // `exists` says no for a file that the system won't look at, too.
    test('is true for a box that the list names and exists denies, and reading '
        'it fails', () async {
      await writeHiveBox(dir, 'library_box', {'k': 'v'});
      addTearDown(() => Process.runSync('chmod', ['755', dir.path]));
      Process.runSync('chmod', ['444', dir.path]);
      if (hiveFile(dir, 'library_box').existsSync()) {
        markTestSkipped('the box shows despite chmod 444 (root?)');
        return;
      }

      final reader = V2BoxReader(dir);
      expect(await reader.hasV2Data(), isTrue);
      await expectLater(
        reader.read(V2Box.library),
        throwsA(isA<FileSystemException>()),
      );
      final other = await reader.read(V2Box.history);
      expect(other.outcome, BoxReadOutcome.missing);
    }, skip: Platform.isWindows ? 'chmod has no effect on Windows' : false);
  });

  group('V2BoxReader.delete', () {
    test('takes the files of those boxes alone', () async {
      const gone = [
        'history_box.hive',
        'history_box.hivec',
        'history_box.lock',
        'history_box.hive.corrupt-1734000000000',
        'settings_box.hive',
      ];
      const stay = [
        'library_box.hive',
        'download_metadata_box.hive',
        'history_box.hive.bak',
        'my_history_box.hive',
        'skystream.db',
      ];
      for (final name in [...gone, ...stay]) {
        File(p.join(dir.path, name)).writeAsStringSync('x');
      }
      Directory(p.join(dir.path, 'settings_box.lock')).createSync();
      await V2BoxReader(dir).delete({V2Box.history, V2Box.settings});
      expect({
        for (final entity in dir.listSync())
          if (entity is File) p.basename(entity.path),
      }, stay.toSet());
      await V2BoxReader(dir).delete({V2Box.history, V2Box.settings});
      await V2BoxReader(Directory(p.join(dir.path, 'none')))
          .delete({V2Box.history});
    });

    test('fails when one stays', () async {
      File(p.join(dir.path, 'history_box.hive')).writeAsStringSync('x');
      Process.runSync('chmod', ['500', dir.path]);
      addTearDown(() => Process.runSync('chmod', ['700', dir.path]));
      await expectLater(
        V2BoxReader(dir).delete({V2Box.history}),
        throwsA(isA<FileSystemException>()),
      );
    }, skip: Platform.isWindows);
  });

  group('V2BoxReader.quarantinedFiles', () {
    test('quarantined .corrupt- files are reported and left alone', () async {
      await writeHiveBox(dir, 'library_box', {'u1': libraryRow('u1')});
      // Written out of order, to see them sorted.
      writeQuarantined(dir, 'history_box', stamp: 1700000000500);
      writeQuarantined(dir, 'library_box', stamp: 1700000000100);
      writeQuarantined(dir, 'library_box', stamp: 1700000000050);
      writeQuarantined(dir, 'settings_box', stamp: 7);
      writeQuarantined(dir, 'extension_data_box', stamp: 1700000009999);
      writeQuarantined(dir, 'download_metadata_box', stamp: 1700000000001);
      // Look alike, are not: another box, no stamp, a stamp that is not digits,
      // the .lock v2 moved aside with the box, a prefix, a suffix.
      for (final name in [
        'other_box.hive.corrupt-1700000000000',
        'library_box.hive.corrupt-',
        'library_box.hive.corrupt-12x',
        'library_box.lock.corrupt-1700000000000',
        'x_library_box.hive.corrupt-1',
        'library_box.hive.corrupt-1.bak',
        'library_box.hive',
      ]) {
        File(pathOf(name)).writeAsBytesSync(const [1]);
      }
      // Files are what v2 moved aside; a directory of that name is not one.
      Directory(pathOf('history_box.hive.corrupt-1700000000999')).createSync();
      final before = await fingerprint(dir);

      final names = await V2BoxReader(dir).quarantinedFiles();

      expect(names, [
        'download_metadata_box.hive.corrupt-1700000000001',
        'extension_data_box.hive.corrupt-1700000009999',
        'history_box.hive.corrupt-1700000000500',
        'library_box.hive.corrupt-1700000000050',
        'library_box.hive.corrupt-1700000000100',
        'settings_box.hive.corrupt-7',
      ]);
      expect(
        await fingerprint(dir),
        before,
        reason: 'reported, not read, moved or deleted',
      );
    });

    test(
      'is empty when nothing was quarantined or there is no directory',
      () async {
        await writeHiveBox(dir, 'library_box', {'u1': libraryRow('u1')});

        expect(await V2BoxReader(dir).quarantinedFiles(), isEmpty);
        expect(
          await V2BoxReader(Directory(pathOf('no_such_directory')))
              .quarantinedFiles(),
          isEmpty,
        );
      },
    );
  });
}
