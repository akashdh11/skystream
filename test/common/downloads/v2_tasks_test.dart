// Plan 5A (Task 5A-4; 5A-R12) and 5B (5B-R20): ending what v2 had begun, and
// taking away what is left but for the records of finished films (5C-6b), over
// the folders that v2's downloader keeps and a stand-in for the package itself.
// The records are those of a real Android (`sky_data`'s recorded files).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart'
    show DownloadTask, ParallelDownloadTask, TaskRecord, TaskStatus;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/common/downloads/v2_tasks.dart';

void main() {
  late Directory support;
  setUp(() => support = Directory.systemTemp.createTempSync('v2_tasks_'));
  tearDown(() => support.deleteSync(recursive: true));

  const records = 'backgroundDownloaderTaskRecords';
  const resumes = 'backgroundDownloaderResumeData';
  const paused = 'backgroundDownloaderPausedTasks';

  /// Makes a file for each of [names] in the package's [folder].
  void put(String folder, List<String> names) {
    for (final name in names) {
      File(p.join(support.path, folder, name)).createSync(recursive: true);
    }
  }

  /// The names of all files below the support folder.
  List<String> left() => [
    for (final entity in support.listSync(recursive: true))
      if (entity is File) p.relative(entity.path, from: support.path),
  ]..sort();

  /// What was asked of the package.
  final asked = <String>[];
  setUp(asked.clear);

  V2Tasks tasks({
    bool importIsDone = true,
    Future<bool> Function(String id)? answer,
    Duration limit = const Duration(seconds: 10),
    String system = 'linux',
  }) => V2Tasks(
    system: system,
    importIsDone: () => importIsDone,
    support: () => support,
    limit: limit,
    end: (id) {
      asked.add(id);
      return answer?.call(id) ?? Future.value(true);
    },
  );

  test('each is asked for alone, and what the package kept of them goes, by '
      'its exact name', () async {
    // A running one has a record alone, a paused one all three.
    put(records, ['running', 'paused', 'paused-2', 'other']);
    put(resumes, ['paused', 'other', 'Paused.json']);
    put(paused, ['paused', 'other']);
    put('backgroundDownloaderDatabase', ['paused']);
    expect(await tasks().end(['running', 'paused']), isEmpty);
    expect(asked, ['running', 'paused']);
    expect(left(), [
      'backgroundDownloaderDatabase/paused',
      '$paused/other',
      '$resumes/Paused.json',
      '$resumes/other',
      '$records/other',
      '$records/paused-2',
    ]);
  });

  test('a no is an end too, as for one that only waited, and the next one is '
      'asked for', () async {
    put(records, ['waiting', 'running']);
    final ended = tasks(answer: (id) async => id != 'waiting');
    expect(await ended.end(['waiting', 'running']), isEmpty);
    expect(asked, ['waiting', 'running']);
    expect(left(), isEmpty);
  });

  test('one that the package had an error for may still run: it is named, and '
      'its files stay, unless nobody minds', () async {
    put(records, ['a', 'bad', 'c']);
    put(resumes, ['bad']);
    final withError = tasks(
      answer: (id) async => id == 'bad' ? throw StateError('made up') : true,
    );
    expect(await withError.end(['a', 'bad', 'c']), {'bad'});
    expect(asked, ['a', 'bad', 'c']);
    expect(left(), ['$resumes/bad', '$records/bad']);
    expect(await withError.end(['bad'], evenUnsure: true), isEmpty);
    expect(left(), isEmpty);
  });

  test('once it has not answered in time it is not asked again', () async {
    put(records, ['a', 'silent', 'c']);
    final silent = tasks(
      answer: (id) =>
          id == 'silent' ? Completer<bool>().future : Future.value(true),
      limit: const Duration(milliseconds: 20),
    );
    expect(await silent.end(['a', 'silent', 'c']), {'silent', 'c'});
    expect(asked, ['a', 'silent']);
    expect(left(), ['$records/c', '$records/silent']);
    expect(await silent.end(['silent', 'c'], evenUnsure: true), isEmpty);
    expect(left(), isEmpty);
  });

  test('before the import is done nothing is asked and nothing goes', () async {
    put(records, ['a']);
    for (final evenUnsure in [false, true]) {
      final before = tasks(importIsDone: false);
      expect(await before.end(['a'], evenUnsure: evenUnsure), {'a'});
    }
    expect(asked, isEmpty);
    expect(left(), ['$records/a']);
  });

  test(
    'what it kept of one stays until it is written down elsewhere',
    () async {
      put(records, ['a', 'b']);
      put(resumes, ['a']);
      expect(await tasks().end(['a', 'b'], keepsRecords: true), isEmpty);
      expect(left(), ['$resumes/a', '$records/a', '$records/b']);
      await tasks().forget(['a']);
      expect(left(), ['$records/b']);
      await tasks().forget([]);
    },
  );

  group('the clean-up', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final calls = <String>[];

    void answer(Object? Function() say) {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(v2DownloaderChannel, (call) async {
            calls.add('${call.method}, ${left().length} files');
            return say();
          });
    }

    setUp(() {
      put(records, ['a', 'b']);
      put('backgroundDownloaderDatabase', ['metaData']);
      put('extensions', ['a']);
    });
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(v2DownloaderChannel, null),
    );

    test('takes its folders and nothing else, on Android after its jobs and '
        'entries', () async {
      answer(() => true);
      expect(await tasks(system: 'android').hasLeftAnything(), isTrue);
      expect(
        await tasks(system: 'android').cleanUp(finished: const {}),
        isTrue,
      );
      expect(calls, ['cleanUp, 4 files']);
      expect(left(), ['extensions/a']);
      expect(await tasks().hasLeftAnything(), isFalse);
    });

    test(
      'is due until all is gone, and never on iOS, where the package goes on '
      'for the app',
      () async {
        answer(() => true);
        expect(await tasks(system: 'ios').isCleanUpDue(), isFalse);
        expect(await tasks(system: 'android').isCleanUpDue(), isTrue);
        expect(
          await tasks(system: 'android').cleanUp(finished: const {}),
          isTrue,
        );
        expect(await tasks(system: 'android').isCleanUpDue(), isFalse);
      },
    );

    test('on a desktop asks no runner', () async {
      answer(() => true);
      expect(await tasks().cleanUp(finished: const {}), isTrue);
      expect(calls, isEmpty);
      expect(left(), ['extensions/a']);
    });

    test('is done again when the system said no, or nothing', () async {
      for (final say in <Object? Function()>[
        () => false,
        () => null,
        () => throw PlatformException(code: 'made up'),
      ]) {
        answer(say);
        expect(
          await tasks(system: 'android').cleanUp(finished: const {}),
          isFalse,
        );
        expect(await tasks().hasLeftAnything(), isTrue);
      }
    });

    test('waits for the import', () async {
      answer(() => true);
      final early = tasks(importIsDone: false, system: 'android');
      expect(await early.cleanUp(finished: const {}), isFalse);
      expect(calls, isEmpty);
      expect(left(), hasLength(4));
    });
  });

  group('the records of finished films', () {
    const database = 'backgroundDownloaderDatabase';
    const one = '425899353';
    const inParts = '1976623447';

    File record(String id) => File(p.join(support.path, records, id));

    Map<String, Object?> read(String id) =>
        jsonDecode(record(id).readAsStringSync()) as Map<String, Object?>;

    /// Puts what was recorded of v2 as [state] below the support folder.
    void recorded(String state) {
      final file = File(
        'packages/sky_data/test/fixtures/v2_downloads/$state.json',
      );
      final json = jsonDecode(file.readAsStringSync()) as Map;
      final files = json['files'] as Map<String, Object?>;
      for (final MapEntry(key: path, value: text) in files.entries) {
        if (!path.startsWith('files/background')) continue;
        File(p.join(support.path, p.relative(path, from: 'files')))
          ..createSync(recursive: true)
          ..writeAsStringSync(text! as String);
      }
    }

    /// Changes the record [id] as [change] says.
    void alter(String id, Map<String, Object?> change) =>
        record(id).writeAsStringSync(jsonEncode({...read(id), ...change}));

    /// Every text in [json], however deep.
    Iterable<String> textsIn(Object? json) sync* {
      switch (json) {
        case final String text:
          yield text;
        case final List<Object?> list:
          yield* list.expand(textsIn);
        case final Map<String, Object?> map:
          yield* map.values.expand(textsIn);
      }
    }

    /// All bytes of the package's folders.
    String everything() => [
      for (final path in left())
        latin1.decode(File(p.join(support.path, path)).readAsBytesSync()),
    ].join('\n');

    /// Each kept record with its text and its time.
    Map<String, (String, DateTime)> stateOf(Iterable<String> ids) => {
      for (final id in ids)
        id: (record(id).readAsStringSync(), record(id).lastModifiedSync()),
    };

    setUp(() {
      recorded('01-complete');
      recorded('02-complete-4-parts');
      put(database, ['metaData']);
    });

    test('stay, and the package reads them as complete, with their names and '
        'their folder', () async {
      final before = {
        for (final id in [one, inParts]) id: TaskRecord.fromJson(read(id)),
      };
      expect(await tasks().cleanUp(finished: {one, inParts}), isTrue);
      for (final MapEntry(key: id, value: was) in before.entries) {
        final now = TaskRecord.fromJson(read(id));
        expect((now.status, now.progress), (TaskStatus.complete, 1.0));
        expect(now.exception, isNull);
        expect(now.expectedFileSize, was.expectedFileSize);
        expect(now.taskId, id);
        expect(now.task, isA<DownloadTask>());
        expect(now.task.filename, was.task.filename);
        expect(now.task.displayName, was.task.displayName);
        expect(now.task.directory, was.task.directory);
        expect(now.task.baseDirectory, was.task.baseDirectory);
        expect(now.task.creationTime, was.task.creationTime);
        expect(now.group, was.group);
        expect(read(id)['takenOver'], isTrue);
      }
      final parts = TaskRecord.fromJson(read(inParts)).task;
      expect((parts as ParallelDownloadTask).chunks, 4);
      expect(left(), contains('$database/metaData'));
    });

    test('hold no address, no header, no cookie and nothing else that nobody '
        'can account for', () async {
      alter(one, {
        'headers': {
          'Cookie': 'login=made-up-1',
          'Referer': 'https://a.example',
        },
        'post': 'made-up-2',
        'options': {'auth': 'made-up-3'},
        'exception': {'type': 'TaskException', 'description': 'made-up-4'},
        'responseHeaders': {'set-cookie': 'made-up-5'},
        'responseBody': 'made-up-6',
        'mirrors': ['https://made-up-7.example/film.mp4'],
        // Known by its name, but not what the package writes there.
        'group': {'of': 'made-up-8'},
        'chunks': 'made-up-9',
      });
      final kept = {
        for (final id in [one, inParts])
          for (final key in ['taskId', 'filename', 'directory', 'displayName'])
            read(id)[key],
        'default',
        'DownloadTask',
        'ParallelDownloadTask',
      };
      final gone = {
        for (final id in [one, inParts])
          for (final text in textsIn(read(id)))
            if (!kept.contains(text) && text != 'GET') text,
      };
      expect(gone.where((it) => it.contains('made-up')), hasLength(9));
      expect(gone.where((it) => it.startsWith('http')).length, greaterThan(5));
      expect(gone.where((it) => !everything().contains(it)), isEmpty);

      expect(await tasks().cleanUp(finished: {one, inParts}), isTrue);
      final now = everything();
      expect(gone.where(now.contains), isEmpty);
      expect('http'.allMatches(now), hasLength(2));
      expect('https://gone.invalid/'.allMatches(now), hasLength(2));
      expect(TaskRecord.fromJson(read(one)).task.url, 'https://gone.invalid/');
    });

    test('are all that stays: what is not finished, cannot be read or is of '
        'another kind goes', () async {
      recorded('05-paused');
      recorded('06-paused-4-parts');
      recorded('07-failed-403');
      recorded('08-not-found-404');
      recorded('12a-before-the-cancels');
      recorded('12-cancelled');
      recorded('13-finished-while-gone');
      final task = read(one);
      for (final (name, text) in [
        ('empty', ''),
        ('torn', '{"taskId":"torn","status":2,"url":"https://films.exam'),
        ('list', '["https://films.example"]'),
        (
          'upload',
          jsonEncode({...task, 'taskId': 'upload', 'taskType': 'UploadTask'}),
        ),
        (
          'uri',
          jsonEncode({...task, 'taskId': 'uri', 'taskType': 'UriDownloadTask'}),
        ),
        (
          'no-kind',
          jsonEncode({...task, 'taskId': 'no-kind', 'taskType': null}),
        ),
        // Nobody could take it away by its id.
        ('another', jsonEncode(task)),
      ]) {
        record(name).writeAsStringSync(text);
      }
      record('latin').writeAsBytesSync([0xe9, 0xff]);
      File(p.join(record('folder').path, 'x')).createSync(recursive: true);
      expect(left().length, greaterThan(15));

      expect(await tasks().cleanUp(finished: {one, inParts}), isTrue);
      expect(left(), [
        '$database/metaData',
        '$database/takenOver',
        '$records/$inParts',
        '$records/$one',
      ]);
      expect(await tasks().hasLeftAnything(), isFalse);
    });

    test(
      'are nothing to clean up, and that is known without opening one',
      () async {
        expect(await tasks().hasLeftAnything(), isTrue);
        expect(await tasks().cleanUp(finished: {one, inParts}), isTrue);
        // v2 makes these at every start.
        for (final folder in [resumes, paused]) {
          Directory(p.join(support.path, folder)).createSync();
        }
        final opened = <String>[];
        await IOOverrides.runZoned(
          () async {
            expect(await tasks().hasLeftAnything(), isFalse);
            expect(await tasks(system: 'android').isCleanUpDue(), isFalse);
          },
          createFile: (path) {
            opened.add(p.relative(path, from: support.path));
            return Zone.root.run(() => File(path));
          },
        );
        expect(opened.toSet(), {p.join(database, 'takenOver')});
      },
    );

    test('are cleaned to the end after a kill between two of them', () async {
      final second = record(inParts).readAsStringSync();
      expect(await tasks().cleanUp(finished: {one, inParts}), isTrue);
      final first = stateOf([one]);
      // One is done, the other was being written, and nothing says so yet.
      File(p.join(support.path, database, 'takenOver')).deleteSync();
      File(p.join(support.path, database, 'takenOver.new'))
          .writeAsStringSync('{"taskId":"19766');
      record(inParts).writeAsStringSync(second);
      put(resumes, ['1']);

      expect(await tasks().hasLeftAnything(), isTrue);
      expect(await tasks().cleanUp(finished: {one, inParts}), isTrue);
      expect(await tasks().hasLeftAnything(), isFalse);
      expect(stateOf([one]), first, reason: 'it was not written again');
      expect(read(inParts)['takenOver'], isTrue);
      expect(left(), [
        '$database/metaData',
        '$database/takenOver',
        '$records/$inParts',
        '$records/$one',
      ]);
    });

    test('stay as they are when v2 was used in between, and one that is '
        'finished here since joins them', () async {
      final raw = read(one);
      expect(await tasks().cleanUp(finished: {one, inParts}), isTrue);
      final before = stateOf([one, inParts]);
      for (final (id, isOurs) in [('77', true), ('78', false)]) {
        record(id).writeAsStringSync(jsonEncode({...raw, 'taskId': id}));
        expect(await tasks().hasLeftAnything(), isTrue);
        expect(await tasks().cleanUp(finished: {one, inParts, '77'}), isTrue);
        expect(await tasks().hasLeftAnything(), isFalse);
        expect(record(id).existsSync(), isOurs);
        expect(everything(), isNot(contains('films.example')));
        expect(stateOf([one, inParts]), before);
      }
      // A person has removed one there.
      record('77').deleteSync();
      expect(await tasks().hasLeftAnything(), isFalse);
    });

    test('are looked at again when our own note is gone or broken', () async {
      expect(await tasks().cleanUp(finished: {one, inParts}), isTrue);
      final before = stateOf([one, inParts]);
      final note = File(p.join(support.path, database, 'takenOver'));
      for (final broken in [
        '',
        '{',
        '{"a":1}',
        '[]',
        '[1]',
        '["$one"]',
        null,
      ]) {
        broken == null ? note.deleteSync() : note.writeAsStringSync(broken);
        expect(await tasks().hasLeftAnything(), isTrue, reason: broken);
        expect(await tasks().cleanUp(finished: {one, inParts}), isTrue);
        expect(await tasks().hasLeftAnything(), isFalse);
      }
      expect(stateOf([one, inParts]), before);
    });

    test('one whose film has come though the record says that it runs is '
        'written down as complete', () async {
      recorded('13-finished-while-gone');
      recorded('05-paused');
      final came = [
        for (final entry in Directory(p.join(support.path, records)).listSync())
          p.basename(entry.path),
      ]..removeWhere((id) => read(id)['status'] == 2);
      expect(came, hasLength(greaterThan(2)));
      final first = came.first;
      await tasks().forget([first], haveArrived: true);
      expect(TaskRecord.fromJson(read(first)).status, TaskStatus.complete);
      expect(await tasks().hasLeftAnything(), isTrue);

      expect(
        await tasks().cleanUp(finished: {one, inParts, ...came, 'v3-1'}),
        isTrue,
      );
      for (final id in came) {
        final now = TaskRecord.fromJson(read(id));
        expect((now.status, now.progress), (TaskStatus.complete, 1.0));
      }
      expect(everything(), isNot(contains('films.example')));
      expect(left(), hasLength(came.length + 4));
    });

    /// v2 had two tries for one film. Its next start called the first complete
    /// too, since the film was there, and the import has made one row of both.
    test('of two tries for one film only that of our list stays, whatever they '
        'say', () async {
      recorded('11b-after-the-next-start');
      final tries = [
        for (final entry in Directory(p.join(support.path, records)).listSync())
          p.basename(entry.path),
      ]..removeWhere((id) => id == one || id == inParts);
      expect(tries, hasLength(2));
      expect({for (final id in tries) read(id)['status']}, {2});
      expect(
        await tasks().cleanUp(finished: {one, inParts, tries.last}),
        isTrue,
      );
      expect(record(tries.first).existsSync(), isFalse);
      expect(record(tries.last).existsSync(), isTrue);
      await tasks().forgetRemoved([tries.last]);
      expect(await tasks().hasLeftAnything(), isFalse);
    });

    test(
      'one that a person removes is gone, and with the last one all',
      () async {
        expect(await tasks().cleanUp(finished: {one, inParts}), isTrue);
        await tasks().forgetRemoved([one, 'v3-1', '../$inParts']);
        expect(record(one).existsSync(), isFalse);
        expect(record(inParts).existsSync(), isTrue);
        expect(await tasks().hasLeftAnything(), isFalse);
        await tasks().forgetRemoved([inParts]);
        expect(await tasks().cleanUp(finished: {one, inParts}), isTrue);
        expect(support.listSync(), isEmpty);
        await tasks().forgetRemoved([one]);
      },
    );

    test(
      'one that is removed while all are cleaned does not come back',
      () async {
        final both = tasks();
        final cleaned = both.cleanUp(finished: {one, inParts});
        await both.forgetRemoved([one]);
        expect(
          File(p.join(support.path, database, 'takenOver')).existsSync(),
          isTrue,
          reason: 'the clean-up has written all it had to write',
        );
        await cleaned;
        expect(record(one).existsSync(), isFalse);
      },
    );

    test('one that cannot be written keeps its old text, and it is tried '
        'again', () async {
      final before = record(one).readAsStringSync();
      recorded('07-failed-403');
      final folder = Directory(p.join(support.path, database));
      Process.runSync('chmod', ['555', folder.path]);
      addTearDown(() => Process.runSync('chmod', ['755', folder.path]));
      expect(await tasks().cleanUp(finished: {one, inParts}), isFalse);
      expect(record(one).readAsStringSync(), before);
      expect(Directory(p.join(support.path, records)).listSync(), hasLength(2));
      Process.runSync('chmod', ['755', folder.path]);
      expect(await tasks().cleanUp(finished: {one, inParts}), isTrue);
      expect(read(one)['takenOver'], isTrue);
    }, skip: Platform.isWindows ? 'It has no chmod.' : null);

    /// A kill in between: the note stands for all of them.
    test('are written before our note is, which nobody looks behind', () async {
      final folder = Directory(p.join(support.path, records));
      Process.runSync('chmod', ['555', folder.path]);
      addTearDown(() => Process.runSync('chmod', ['755', folder.path]));
      expect(await tasks().cleanUp(finished: {one, inParts}), isFalse);
      final note = File(p.join(support.path, database, 'takenOver'));
      expect(note.existsSync(), isFalse);
      expect(await tasks().hasLeftAnything(), isTrue);
      Process.runSync('chmod', ['755', folder.path]);
      expect(await tasks().cleanUp(finished: {one, inParts}), isTrue);
      expect(note.existsSync(), isTrue);
    }, skip: Platform.isWindows ? 'It has no chmod.' : null);

    test('on iOS only what v2 alone has written is touched', () async {
      put(resumes, ['ours']);
      put(paused, ['ours']);
      recorded('07-failed-403');
      expect(await tasks(system: 'ios').hasLeftAnything(), isTrue);
      expect(
        await tasks(system: 'ios').cleanUp(finished: {one, inParts}),
        isTrue,
      );
      expect(await tasks(system: 'ios').hasLeftAnything(), isFalse);
      expect(left(), [
        '$database/metaData',
        '$database/takenOver',
        '$paused/ours',
        '$resumes/ours',
        '$records/$inParts',
        '$records/$one',
      ]);
    });

    test('go with a Factory Reset, on each system', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(v2DownloaderChannel, (_) async => true);
      for (final system in ['android', 'ios', 'windows']) {
        recorded('01-complete');
        put(resumes, ['1']);
        put('extensions', ['a']);
        expect(
          await tasks(system: system).cleanUp(finished: {one, inParts}),
          isTrue,
        );
        expect(record(one).existsSync(), isTrue);
        expect(await tasks(system: system).eraseAll(), isTrue, reason: system);
        expect(left(), ['extensions/a'], reason: system);
      }
    });
  });

  test('for none, the package is not asked at all', () async {
    expect(await tasks(importIsDone: false).end([]), isEmpty);
    expect(asked, isEmpty);
  });

  test('an id that is no name leads nowhere', () async {
    put(records, ['a']);
    final outside = File(p.join(support.path, 'outside'))..createSync();
    await tasks().end(['', '.', '..', '../outside', outside.path, 'x/../a']);
    expect(left(), ['$records/a', 'outside']);
  });
}
