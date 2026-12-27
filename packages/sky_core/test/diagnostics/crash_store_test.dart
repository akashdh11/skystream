import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

CrashRecord r(int i, {CrashKind kind = CrashKind.flutter}) => CrashRecord(
  time: DateTime.utc(2026, 10, 20).add(Duration(seconds: i)),
  kind: kind,
  message: 'boom $i',
  stack: '#0 f',
  context: 'ctx',
);

/// The line a store writes for `r(i)`.
String lineOf(int i) => jsonEncode(r(i).toJson());

/// The messages of [records], in the order given.
List<String> messagesOf(List<CrashRecord> records) => [
  for (final record in records) record.message,
];

/// Watches the files the code under test uses: how often it reads one, and
/// whether each write is flushed to the disk. It sees every [File] made while it
/// is installed, and the store makes its file in its constructor, so the store
/// to watch is the one built inside `runWithIOOverrides`.
base class _FileSpy extends IOOverrides {
  /// How many times a file was read.
  int reads = 0;

  /// The `flush` argument of each write, in order.
  final List<bool> flushes = [];

  @override
  File createFile(String path) => _SpiedFile(super.createFile(path), this);
}

/// A [File] that forwards the few members the code under test uses and reports
/// reads and writes to its [_FileSpy]. Any other member throws, so code that
/// went another way could not slip past the spy: it would fail its test.
class _SpiedFile implements File {
  _SpiedFile(this._inner, this._spy);

  final File _inner;
  final _FileSpy _spy;

  @override
  String get path => _inner.path;

  @override
  Future<Uint8List> readAsBytes() {
    _spy.reads++;
    return _inner.readAsBytes();
  }

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) {
    _spy.flushes.add(flush);
    return _inner.writeAsString(
      contents,
      mode: mode,
      encoding: encoding,
      flush: flush,
    );
  }

  @override
  Future<File> rename(String newPath) => _inner.rename(newPath);

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      _inner.delete(recursive: recursive);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('crash_store'));
  tearDown(() => dir.delete(recursive: true));
  File crashes() => File('${dir.path}/crashes.jsonl');
  test(
    'records survive a new store on the same directory, newest first',
    () async {
      await FileCrashStore(dir).record(r(1));
      await FileCrashStore(dir).record(r(2));
      final recent = await FileCrashStore(dir).recent();
      expect(recent.map((x) => x.message), ['boom 2', 'boom 1']);
      expect(recent.first.kind, CrashKind.flutter);
      expect(recent.first.time, DateTime.utc(2026, 10, 20, 0, 0, 2));
    },
  );
  test('keeps the newest 50, and recent returns 20 by default', () async {
    final store = FileCrashStore(dir);
    for (var i = 0; i < 60; i++) {
      await store.record(r(i));
    }
    final all = await store.recent(limit: 100);
    expect(
      [all.length, all.first.message, all.last.message],
      [50, 'boom 59', 'boom 10'],
    );
    expect(await store.recent(), hasLength(20));
  });
  test('a corrupt line is skipped, not fatal', () async {
    File('${dir.path}/crashes.jsonl').writeAsStringSync('{not json\n');
    final store = FileCrashStore(dir);
    await store.record(r(1));
    expect((await store.recent()).single.message, 'boom 1');
  });
  test('clear forgets them all, those that are on their way too, and the store '
      'goes on', () async {
    final store = FileCrashStore(dir);
    await store.record(r(1));
    unawaited(store.record(r(2)));
    expect(await store.clear(), isTrue);
    expect(crashes().existsSync(), isFalse);
    expect(await store.recent(), isEmpty);
    expect(
      await store.clear(),
      isTrue,
      reason: 'nothing is left, as it should',
    );
    await store.record(r(3));
    expect(messagesOf(await store.recent()), ['boom 3']);
    expect(messagesOf(await FileCrashStore(dir).recent()), ['boom 3']);
  });
  test('clear says so when they stay', () async {
    final store = FileCrashStore(dir);
    crashes().createSync();
    Process.runSync('chmod', ['500', dir.path]);
    addTearDown(() => Process.runSync('chmod', ['700', dir.path]));
    expect(await store.clear(), isFalse);
  }, testOn: '!windows');
  test('every kind survives the file', () async {
    final store = FileCrashStore(dir);
    for (final kind in CrashKind.values) {
      await store.record(r(kind.index, kind: kind));
    }
    expect(
      (await store.recent()).map((x) => x.kind).toSet(),
      CrashKind.values.toSet(),
    );
  });
  test('records written at the same moment keep their order', () async {
    final store = FileCrashStore(dir);
    await Future.wait([
      store.record(r(1)),
      store.record(r(2)),
      store.record(r(3)),
    ]);
    expect((await store.recent()).map((x) => x.message), [
      'boom 3',
      'boom 2',
      'boom 1',
    ]);
  });
  test(
    'a record cut off by a dying process does not swallow the next one',
    () async {
      File('${dir.path}/crashes.jsonl')
          .writeAsStringSync('{"time":"2026-10-20T00:00:00.000Z","ki');
      final store = FileCrashStore(dir);
      await store.record(r(1));
      expect((await store.recent()).single.message, 'boom 1');
    },
  );
  test('a directory that cannot be used never throws', () async {
    final blocker = File('${dir.path}/blocker')..writeAsStringSync('x');
    final store = FileCrashStore(Directory(blocker.path));
    await expectLater(store.record(r(1)), completes);
    expect(await store.recent(), isEmpty);
  });

  // Behaviour the seven tests above leave open: the JSON shape, the queue, the
  // line count the store keeps, the trimming, and what happens after an error.
  group('CrashRecord', () {
    test('toJson writes the time in UTC, the kind by name and each field', () {
      final record = CrashRecord(
        time: DateTime.utc(2026, 10, 20, 1, 2, 3, 456),
        kind: CrashKind.isolate,
        message: 'm',
        stack: 's',
        context: 'c',
      );
      expect(record.toJson(), {
        'time': '2026-10-20T01:02:03.456Z',
        'kind': 'isolate',
        'message': 'm',
        'stack': 's',
        'context': 'c',
      });
    });
    test('the kinds are stored under their names', () {
      expect(
        [
          for (final kind in CrashKind.values)
            r(0, kind: kind).toJson()['kind'],
        ],
        ['flutter', 'platform', 'isolate', 'exit'],
      );
    });
    test('toJson writes a local time as UTC', () {
      final local = DateTime(2026, 10, 20, 12, 30);
      final written = CrashRecord(
        time: local,
        kind: CrashKind.flutter,
        message: 'm',
      ).toJson()['time'];
      expect(written, local.toUtc().toIso8601String());
      expect(written, endsWith('Z'));
    });
    test('toJson leaves out a stack and a context that are null', () {
      final json = CrashRecord(
        time: DateTime.utc(2026),
        kind: CrashKind.exit,
        message: 'm',
      ).toJson();
      expect(json.keys, unorderedEquals(['time', 'kind', 'message']));
    });
    test(
      'fromJson reads what toJson wrote, and the time comes back in UTC',
      () {
        final back = CrashRecord.fromJson(
          r(7, kind: CrashKind.platform).toJson(),
        );
        // DateTime equality includes the UTC flag.
        expect(back.time, DateTime.utc(2026, 10, 20, 0, 0, 7));
        expect(back.time.isUtc, isTrue);
        expect(
          [back.kind, back.message, back.stack, back.context],
          [CrashKind.platform, 'boom 7', '#0 f', 'ctx'],
        );
      },
    );
    test('fromJson accepts a stack and a context that are null or missing', () {
      const time = '2026-10-20T00:00:00.000Z';
      for (final json in <Map<String, Object?>>[
        {'time': time, 'kind': 'exit', 'message': 'm'},
        {
          'time': time,
          'kind': 'exit',
          'message': 'm',
          'stack': null,
          'context': null,
        },
      ]) {
        final record = CrashRecord.fromJson(json);
        expect([record.stack, record.context], [null, null], reason: '$json');
      }
    });
    test('fromJson returns UTC however the time was written', () {
      CrashRecord withTime(String time) => CrashRecord.fromJson({
        'time': time,
        'kind': 'flutter',
        'message': 'm',
      });
      for (final written in [
        '2026-10-20T00:00:02Z',
        '2026-10-20T05:30:02+05:30',
        '2026-10-20T00:00:02',
      ]) {
        expect(withTime(written).time.isUtc, isTrue, reason: written);
      }
      expect(
        withTime('2026-10-20T05:30:02+05:30').time,
        DateTime.utc(2026, 10, 20, 0, 0, 2),
      );
    });
    test('fromJson throws a FormatException for what is not a record', () {
      final good = <String, Object?>{
        'time': '2026-10-20T00:00:00.000Z',
        'kind': 'flutter',
        'message': 'm',
      };
      final bad = <Map<String, Object?>>[
        {...good}..remove('time'),
        {...good, 'time': 5},
        {...good, 'time': null},
        {...good, 'time': 'yesterday'},
        {...good}..remove('kind'),
        {...good, 'kind': 3},
        {...good, 'kind': 'meltdown'},
        {...good}..remove('message'),
        {...good, 'message': null},
        {...good, 'message': 7},
        {...good, 'stack': 4},
        {
          ...good,
          'context': <String>['a'],
        },
      ];
      expect(CrashRecord.fromJson(good).message, 'm');
      for (final json in bad) {
        expect(
          () => CrashRecord.fromJson(json),
          throwsFormatException,
          reason: '$json',
        );
      }
    });
  });

  group('writeFileAtomically', () {
    test('creates the file, then replaces what it holds', () async {
      final file = File('${dir.path}/state');
      await writeFileAtomically(file, 'one');
      expect(file.readAsStringSync(), 'one');
      await writeFileAtomically(file, 'two\n');
      expect(file.readAsStringSync(), 'two\n');
    });
    test('flushes what it writes to the disk before it renames', () async {
      final spy = _FileSpy();
      await IOOverrides.runWithIOOverrides(
        () => writeFileAtomically(File('${dir.path}/state'), 'x'),
        spy,
      );
      expect(spy.flushes, [true]);
    });
    test('writes UTF-8, and leaves no temporary file behind', () async {
      final file = File('${dir.path}/state');
      await writeFileAtomically(file, 'ಕನ್ನಡ 🎬');
      expect(file.readAsStringSync(), 'ಕನ್ನಡ 🎬');
      expect(dir.listSync().map((e) => e.uri.pathSegments.last), ['state']);
    });
    test(
      'a write that fails throws and leaves the old contents alone',
      () async {
        final file = File('${dir.path}/state')..writeAsStringSync('old');
        // The temporary file is named <name>.tmp, so this name is taken.
        Directory('${dir.path}/state.tmp').createSync();
        await expectLater(
          writeFileAtomically(file, 'new'),
          throwsA(isA<FileSystemException>()),
        );
        expect(file.readAsStringSync(), 'old');
      },
    );
    test('a rename that fails throws and leaves no temporary file', () async {
      // A file cannot be renamed over a directory.
      final target = Directory('${dir.path}/state')..createSync();
      await expectLater(
        writeFileAtomically(File(target.path), 'new'),
        throwsA(isA<FileSystemException>()),
      );
      expect(File('${dir.path}/state.tmp').existsSync(), isFalse);
      expect(target.existsSync(), isTrue);
    });
    test('a directory that is missing is an error, not created', () async {
      final file = File('${dir.path}/missing/state');
      await expectLater(
        writeFileAtomically(file, 'x'),
        throwsA(isA<FileSystemException>()),
      );
      expect(Directory('${dir.path}/missing').existsSync(), isFalse);
    });
  });

  group('FileCrashStore', () {
    test('keeps one line of JSON for each record in crashes.jsonl', () async {
      final store = FileCrashStore(dir);
      await store.record(r(1));
      await store.record(r(2));
      expect(store.file.parent.path, dir.path);
      expect(store.file.uri.pathSegments.last, 'crashes.jsonl');
      expect(crashes().readAsLinesSync(), [
        '{"time":"2026-10-20T00:00:01.000Z","kind":"flutter",'
            '"message":"boom 1","stack":"#0 f","context":"ctx"}',
        lineOf(2),
      ]);
    });
    test(
      'text with line breaks, quotes and any script stays one line',
      () async {
        final nasty =
            'one\ntwo\r\nthree "quoted" \\ back\u2028sep ಕನ್ನಡ हिन्दी 🎬 '
            'nul\u0000 cut${String.fromCharCode(0xD83C)}';
        final store = FileCrashStore(dir);
        await store.record(
          CrashRecord(
            time: DateTime.utc(2026, 10, 20),
            kind: CrashKind.platform,
            message: nasty,
            stack: nasty,
            context: nasty,
          ),
        );
        expect(crashes().readAsLinesSync(), hasLength(1));
        final back = (await store.recent()).single;
        expect([back.message, back.stack, back.context], [nasty, nasty, nasty]);
      },
    );
    test(
      'recent is empty before anything is recorded, and creates nothing',
      () async {
        final missing = Directory('${dir.path}/diagnostics');
        expect(await FileCrashStore(missing).recent(), isEmpty);
        expect(missing.existsSync(), isFalse);
      },
    );
    test('the first record creates the directory, parents included', () async {
      final store = FileCrashStore(Directory('${dir.path}/a/b/diagnostics'));
      await store.record(r(1));
      expect(messagesOf(await store.recent()), ['boom 1']);
    });
    test('recent returns at most limit records, none for 0 or less', () async {
      final store = FileCrashStore(dir);
      for (var i = 1; i <= 5; i++) {
        await store.record(r(i));
      }
      expect(messagesOf(await store.recent(limit: 3)), [
        'boom 5',
        'boom 4',
        'boom 3',
      ]);
      expect(await store.recent(limit: 0), isEmpty);
      expect(await store.recent(limit: -1), isEmpty);
    });

    group('reading', () {
      test('recent is newest appended first, not sorted by time', () async {
        // An exit record carries the earlier run's time, and is appended
        // after the records of this run.
        final store = FileCrashStore(dir);
        await store.record(r(100));
        await store.record(r(1));
        expect(messagesOf(await store.recent()), ['boom 1', 'boom 100']);
      });
      test('skips lines that are valid JSON but not records', () async {
        crashes().writeAsStringSync(
          [
            lineOf(1),
            '',
            '[1,2,3]',
            '42',
            '"text"',
            'null',
            '{"time":"2026-10-20T00:00:00.000Z","kind":"meltdown","message":"m"}',
            '{"time":"nope","kind":"flutter","message":"m"}',
            '{"kind":"flutter","message":"m"}',
            '{"time":"2026-10-20T00:00:00.000Z","kind":"flutter"}',
            lineOf(2),
            '',
          ].join('\n'),
        );
        expect(messagesOf(await FileCrashStore(dir).recent()), [
          'boom 2',
          'boom 1',
        ]);
      });
      test('limit counts records, not the lines skipped on the way', () async {
        crashes().writeAsStringSync(
          '${lineOf(1)}\n${lineOf(2)}\njunk\n{not json\n',
        );
        expect(messagesOf(await FileCrashStore(dir).recent(limit: 2)), [
          'boom 2',
          'boom 1',
        ]);
      });
      test('a file cut inside a character costs only that line', () async {
        // 0xE0 0xA4 are the first two of the three bytes of a Devanagari letter.
        crashes().writeAsBytesSync([
          ...utf8.encode('${lineOf(1)}\n'),
          ...utf8.encode('{"message":"'),
          0xE0,
          0xA4,
        ]);
        final store = FileCrashStore(dir);
        expect(messagesOf(await store.recent()), ['boom 1']);
        await store.record(r(2));
        expect(messagesOf(await store.recent()), ['boom 2', 'boom 1']);
      });
    });

    group('a cut-off last line', () {
      test('that was only missing its newline is kept whole', () async {
        crashes().writeAsStringSync(lineOf(1));
        final store = FileCrashStore(dir);
        await store.record(r(2));
        expect(crashes().readAsLinesSync(), [lineOf(1), lineOf(2)]);
        expect(messagesOf(await store.recent()), ['boom 2', 'boom 1']);
      });
      test('is ended by the next record and stays in the file', () async {
        const torn = '{"time":"2026-10-20T00:00:00.000Z","ki';
        crashes().writeAsStringSync('${lineOf(1)}\n$torn');
        await FileCrashStore(dir).record(r(2));
        expect(crashes().readAsLinesSync(), [lineOf(1), torn, lineOf(2)]);
      });
      test('counts as a line when the store trims', () async {
        const torn = '{"time":"2026-10-20T00:00:00.000Z","ki';
        crashes().writeAsStringSync('${lineOf(1)}\n${lineOf(2)}\n$torn');
        await FileCrashStore(dir, keep: 3).record(r(3));
        expect(crashes().readAsLinesSync(), [lineOf(2), torn, lineOf(3)]);
      });
    });

    group('trimming', () {
      test('the first record counts the lines an earlier run left', () async {
        crashes().writeAsStringSync(
          [for (var i = 0; i < 55; i++) '${lineOf(i)}\n'].join(),
        );
        await FileCrashStore(dir).record(r(100));
        final lines = crashes().readAsLinesSync();
        expect(
          [lines.length, lines.first, lines.last],
          [50, lineOf(6), lineOf(100)],
        );
      });
      test('keeps exactly keep records', () async {
        final store = FileCrashStore(dir, keep: 3);
        for (var i = 1; i <= 3; i++) {
          await store.record(r(i));
        }
        expect(messagesOf(await store.recent()), [
          'boom 3',
          'boom 2',
          'boom 1',
        ]);
        await store.record(r(4));
        expect(messagesOf(await store.recent()), [
          'boom 4',
          'boom 3',
          'boom 2',
        ]);
        expect(crashes().readAsLinesSync(), hasLength(3));
      });
      test(
        'counts lines that are not records, and keeps them as they are',
        () async {
          crashes().writeAsStringSync(
            'junk 1\njunk 2\n${lineOf(1)}\n${lineOf(2)}\n',
          );
          final store = FileCrashStore(dir, keep: 4);
          await store.record(r(3));
          expect(crashes().readAsLinesSync(), [
            'junk 2',
            lineOf(1),
            lineOf(2),
            lineOf(3),
          ]);
          expect(messagesOf(await store.recent()), [
            'boom 3',
            'boom 2',
            'boom 1',
          ]);
        },
      );
      test('leaves only crashes.jsonl in the directory', () async {
        final store = FileCrashStore(dir, keep: 3);
        for (var i = 0; i < 10; i++) {
          await store.record(r(i));
        }
        expect(dir.listSync().map((e) => e.uri.pathSegments.last), [
          'crashes.jsonl',
        ]);
      });
      test('a trim that fails keeps the record, and is tried again', () async {
        // The temporary file is named crashes.jsonl.tmp, so this name is taken.
        final blocker = Directory('${dir.path}/crashes.jsonl.tmp')
          ..createSync();
        final store = FileCrashStore(dir, keep: 3);
        for (var i = 1; i <= 5; i++) {
          await store.record(r(i));
        }
        expect(crashes().readAsLinesSync(), hasLength(5));
        expect(messagesOf(await store.recent(limit: 10)), [
          'boom 5',
          'boom 4',
          'boom 3',
          'boom 2',
          'boom 1',
        ]);
        blocker.deleteSync();
        await store.record(r(6));
        expect(crashes().readAsLinesSync(), [lineOf(4), lineOf(5), lineOf(6)]);
      });
      test('a count that has gone stale does not cost a record', () async {
        final store = FileCrashStore(dir, keep: 3);
        for (var i = 1; i <= 3; i++) {
          await store.record(r(i));
        }
        // Someone else empties the file: the store still counts three lines.
        crashes().writeAsStringSync('${lineOf(1)}\n');
        await store.record(r(4));
        expect(messagesOf(await store.recent()), ['boom 4', 'boom 1']);
      });
    });

    group('one at a time', () {
      test('recent sees records that were not awaited', () async {
        final store = FileCrashStore(dir);
        unawaited(store.record(r(1)));
        unawaited(store.record(r(2)));
        expect(messagesOf(await store.recent()), ['boom 2', 'boom 1']);
      });
      test('recent does not see a record called after it', () async {
        final store = FileCrashStore(dir);
        await store.record(r(1));
        final before = store.recent();
        final writing = store.record(r(2));
        final after = store.recent();
        expect(messagesOf(await before), ['boom 1']);
        expect(messagesOf(await after), ['boom 2', 'boom 1']);
        await writing;
      });
      test('a burst with trims in it comes out whole and in order', () async {
        final store = FileCrashStore(dir);
        await Future.wait([for (var i = 0; i < 120; i++) store.record(r(i))]);
        expect(messagesOf(await store.recent(limit: 100)), [
          for (var i = 119; i >= 70; i--) 'boom $i',
        ]);
        expect(crashes().readAsLinesSync(), [
          for (var i = 70; i < 120; i++) lineOf(i),
        ]);
      });
    });

    group('after an error', () {
      test(
        'a directory that is in the way is not fatal, nor for good',
        () async {
          final inTheWay = Directory('${dir.path}/diagnostics');
          File(inTheWay.path).writeAsStringSync('x');
          final store = FileCrashStore(inTheWay);
          await store.record(r(1));
          expect(await store.recent(), isEmpty);
          File(inTheWay.path).deleteSync();
          await store.record(r(2));
          expect(messagesOf(await store.recent()), ['boom 2']);
        },
      );
      test(
        'a crashes.jsonl that is a directory is not fatal, nor for good',
        () async {
          final inTheWay = Directory('${dir.path}/crashes.jsonl')..createSync();
          final store = FileCrashStore(dir);
          await expectLater(store.record(r(1)), completes);
          expect(await store.recent(), isEmpty);
          inTheWay.deleteSync();
          await store.record(r(2));
          expect(messagesOf(await store.recent()), ['boom 2']);
        },
      );
    });

    group('writing', () {
      test('flushes every append and every trim to the disk', () async {
        final spy = _FileSpy();
        await IOOverrides.runWithIOOverrides(() async {
          final store = FileCrashStore(dir, keep: 2);
          for (var i = 0; i < 4; i++) {
            await store.record(r(i));
          }
        }, spy);
        // Four appends, and the temporary file of each of the two trims.
        expect(spy.flushes, allOf(hasLength(6), everyElement(isTrue)));
      });
    });

    group('reading the file', () {
      test('happens once, for the first record, not once per record', () async {
        final spy = _FileSpy();
        await IOOverrides.runWithIOOverrides(() async {
          final store = FileCrashStore(dir, keep: 20);
          for (var i = 0; i < 20; i++) {
            await store.record(r(i));
          }
          // A file with exactly keep lines is no reason to read it again.
          expect(spy.reads, 1);
          // The record after that is the first to need a trim, which reads it.
          await store.record(r(20));
          expect(spy.reads, 2);
          expect(await store.recent(), hasLength(20));
        }, spy);
      });
      test('happens again after an error, and a lost directory is recreated', () async {
        final spy = _FileSpy();
        await IOOverrides.runWithIOOverrides(() async {
          final store = FileCrashStore(dir);
          await store.record(r(1));
          expect(spy.reads, 1);
          dir.deleteSync(recursive: true);
          // The directory is gone, so this record cannot be written. The store
          // finds that out by trying, without reading anything.
          await store.record(r(2));
          expect(spy.reads, 1);
          // The next record looks at the file again, and the directory is back.
          await store.record(r(3));
          expect(spy.reads, 2);
          expect((await store.recent()).first.message, 'boom 3');
        }, spy);
      });
    });
  });
}
