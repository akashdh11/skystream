import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show DownloadProblem;
import 'package:sky_data/src/import/v2_download_files.dart';

import '../support/v2_downloads.dart';

void main() {
  late Directory scratch;
  setUp(() => scratch = Directory.systemTemp.createTempSync('v2_files_'));
  tearDown(() => scratch.deleteSync(recursive: true));

  /// Takes every right to [path] away, until the test ends.
  void refuse(String path) {
    Process.runSync('chmod', ['000', path]);
    addTearDown(() => Process.runSync('chmod', ['755', path]));
  }

  final path = v2FilmPath('Sample Film');
  final task = v2Task('1', path: path, started: 1234, triesLeft: 2);
  String data() => p.join(scratch.path, 'dev.spike.dl');
  File preferences() =>
      File(p.join(data(), 'shared_prefs', 'dev.spike.dl_preferences.xml'));
  File record(String name) =>
      File(p.join(data(), 'files', 'backgroundDownloaderTaskRecords', name));

  group('the records', () {
    test('hold the task as the package wrote it, and how it stood', () {
      final read = readV2(
        scratch,
        records: [
          v2Record(
            task,
            V2TaskStatus.failed,
            exception: v2Exception('TaskHttpException', code: 403),
          ),
        ],
      );
      final (:records, :unreadable, look: _) = read;
      expect(records.keys, ['1']);
      expect(records['1']!.status, V2TaskStatus.failed);
      expect(records['1']!.problem, DownloadProblem.linkExpired);
      expect(records['1']!.task.json, task, reason: 'nothing more or less');
      expect(records['1']!.task.path, path);
      expect(records['1']!.task.startedAtMs, 1234);
      expect(records['1']!.task.hasTriesLeft, isTrue);
      expect(records['1']!.task.hasFailedBefore, isFalse);
      expect(records['1']!.task.isInParts, isFalse);
      expect(unreadable, 0);
    });

    test('say how many tries the task had, and Android leaves a zero out', () {
      (bool, bool) told(Map<String, Object?> json) {
        final task = V2Task.of(json, androidFolders())!;
        return (task.hasTriesLeft, task.hasFailedBefore);
      }

      Map<String, Object?> without(String key) =>
          v2Task('1', path: path, tries: 3)..remove(key);
      expect(told(v2Task('1', path: path, triesLeft: 3)), (true, false));
      expect(told(v2Task('1', path: path, tries: 3, triesLeft: 2)), (
        true,
        true,
      ));
      expect(told(without('retriesRemaining')), (false, true));
      expect(told(without('retriesRemaining')..remove('retries')), (
        false,
        false,
      ));
    });

    test('a torn one and one that is no record cost none of 40 good ones', () {
      final folders = androidFolders(data: data());
      writeV2Files(
        folders,
        records: [
          for (var i = 0; i < 40; i++)
            v2Record(
              v2Task('$i', path: v2FilmPath('Film $i')),
              V2TaskStatus.complete,
            ),
        ],
      );
      final whole = record('7').readAsStringSync();
      record('torn').writeAsStringSync(whole.substring(0, whole.length ~/ 2));
      record('empty').writeAsStringSync('');
      record('list').writeAsStringSync('[1, 2]');
      record('bytes').writeAsBytesSync([0xff, 0xfe, 0x00, 0x7b]);
      record('strange').writeAsStringSync('{"hello": "world"}');
      final read = V2DownloadFiles(folders).read();
      expect(read.records, hasLength(40));
      expect(read.unreadable, 5);
    });

    test('one that v2 cannot have written is none', () {
      for (final odd in [
        {'status': 8},
        {'status': -1},
        {'status': 'complete'},
        {'taskId': ''},
        {'taskId': 5},
        {'filename': ''},
        {'filename': null},
        {'directory': 7},
        {'baseDirectory': 2},
        {'baseDirectory': 0}, // iOS's alone
      ]) {
        final read = readV2(
          scratch,
          records: [
            {...v2Record(task, V2TaskStatus.complete), ...odd},
          ],
        );
        expect(read.records, isEmpty, reason: '$odd');
        expect(read.unreadable, 1, reason: '$odd');
        Directory(data()).deleteSync(recursive: true);
      }
    });

    test('a piece of a download in several parts is no download', () {
      final read = readV2(
        scratch,
        records: [
          v2Record(
            v2Task('2', path: path, more: {'group': 'chunk'}),
            V2TaskStatus.running,
          ),
        ],
      );
      expect(read.records, isEmpty);
      expect(read.unreadable, 0);
    });

    test('an install that never downloaded has none', () {
      final read = V2DownloadFiles(androidFolders(data: data())).read();
      expect(read.records, isEmpty);
      expect(read.look.entries, isEmpty);
      expect(read.look.resumes, isEmpty);
      expect(read.unreadable + read.look.unreadable, 0);
    });
  });

  group('the preferences', () {
    test('say how each task stands, and the name of one is enough for an '
        'entry', () {
      final look = readV2(
        scratch,
        running: {'1': task},
        statuses: {
          '2': v2StatusEntry(
            v2Task('2', path: path),
            V2TaskStatus.failed,
            exception: v2Exception('TaskConnectionException'),
          ),
        },
        progresses: {
          '3': {'task': task, 'progress': 0.5, 'expectedFileSize': 700},
        },
        resumes: {
          '4': v2ResumeEntry(task, data: '/cache/${v2Part(-4)}', start: 9),
        },
      ).look;
      expect(look.entries.keys, ['1', '2', '3', '4']);
      expect(look.entries['1']!.status, isNull);
      expect(look.entries['1']!.task!.path, path);
      expect(look.entries['2']!.status, V2TaskStatus.failed);
      expect(look.entries['2']!.problem, DownloadProblem.siteBusy);
      expect(look.entries['2']!.task!.id, '2');
      expect(look.entries['3']!.size, 700);
      expect(look.entries['4']!.status, isNull);
      expect(look.unreadable, 0);
    });

    test("read every one of XML's escapes, once", () {
      const odd = 'a & b < c > d "e" \'f\' &lt; &amp;amp; ä 日本';
      readV2(
        scratch,
        running: {
          '1': v2Task('1', path: path, more: {'metaData': odd}),
        },
      );
      final file = preferences();
      file.writeAsStringSync(
        file.readAsStringSync().replaceFirst(
          'ä',
          '&#228;&#x1F600;&#55357;&#56832;&apos;&#99999999;',
        ),
      );
      final look = V2DownloadFiles(androidFolders(data: data())).look();
      expect(
        look.entries['1']!.task!.json['metaData'],
        odd.replaceFirst('ä', "ä😀😀'&#99999999;"),
      );
    });

    test('as they were before Android began to write them, where it was cut '
        'off', () {
      readV2(scratch, running: {'1': task});
      final file = preferences();
      File('${file.path}.bak').writeAsStringSync(
        v2Preferences(
          statuses: {'1': v2StatusEntry(task, V2TaskStatus.paused)},
        ),
      );
      for (final anew in [file.readAsStringSync(), '<?xml vers']) {
        file.writeAsStringSync(anew);
        final look = V2DownloadFiles(androidFolders(data: data())).look();
        expect(look.entries['1']!.status, V2TaskStatus.paused);
        expect((look.hasAllEntries, look.unreadable), (true, 0));
      }
    });

    test('cut off: what is whole in them counts', () {
      readV2(
        scratch,
        running: {'1': task},
        statuses: {'1': v2StatusEntry(task, V2TaskStatus.paused)},
      );
      final file = preferences();
      final text = file.readAsStringSync();
      file.writeAsStringSync(
        text.substring(0, text.indexOf('statusUpdateMap') + 200),
      );
      final look = V2DownloadFiles(androidFolders(data: data())).look();
      expect(look.entries.keys, ['1']);
      expect(look.entries['1']!.status, isNull);
      expect((look.hasAllEntries, look.unreadable), (false, 1));
    });

    test('an entry that is no JSON names its task and says nothing of it', () {
      readV2(
        scratch,
        statuses: {
          for (final id in ['1', '2'])
            id: v2StatusEntry(v2Task(id, path: path), V2TaskStatus.paused),
        },
      );
      final file = preferences();
      file.writeAsStringSync(
        file.readAsStringSync().replaceFirst(
          '&quot;1&quot;:&quot;{',
          '&quot;1&quot;:&quot;',
        ),
      );
      final look = V2DownloadFiles(androidFolders(data: data())).look();
      expect(look.entries['1']!.status, isNull);
      expect(look.entries['1']!.isTorn, isTrue);
      expect(look.entries['2']!.status, V2TaskStatus.paused);
      expect(look.entries['2']!.isTorn, isFalse);
      expect((look.hasAllEntries, look.unreadable), (true, 1));
    });

    test('a map that is no JSON costs only itself', () {
      readV2(
        scratch,
        running: {'1': task},
        statuses: {'1': v2StatusEntry(task, V2TaskStatus.paused)},
      );
      final file = preferences();
      file.writeAsStringSync(
        file.readAsStringSync().replaceFirst('taskMap.v2">{', 'taskMap.v2">'),
      );
      final look = V2DownloadFiles(androidFolders(data: data())).look();
      expect(look.entries['1']!.status, V2TaskStatus.paused);
      expect((look.hasAllEntries, look.unreadable), (false, 1));
    });

    test('empty ones, and those of an app that never downloaded', () {
      for (final xml in [
        "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map />\n",
        "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map>\n"
            '    <string name="other">{</string>\n</map>\n',
        v2Preferences(),
      ]) {
        preferences()
          ..createSync(recursive: true)
          ..writeAsStringSync(xml);
        final look = V2DownloadFiles(androidFolders(data: data())).look();
        expect(look.entries, isEmpty);
        expect((look.hasAllEntries, look.unreadable), (true, 0), reason: xml);
      }
    });

    test('are not read where the app gives none, as on iOS', () {
      readV2(scratch, running: {'1': task});
      final look = V2DownloadFiles(
        V2DownloadFolders(support: p.join(data(), 'files')),
      ).look();
      expect(look.entries, isEmpty);
    });
  });

  group('the size of the whole file', () {
    int? size(
      Map<String, String>? headers, {
      int? code,
      int refusal = -1,
      int expected = -1,
    }) {
      final look = readV2(
        scratch,
        statuses: {
          '1': v2StatusEntry(
            task,
            V2TaskStatus.failed,
            code: code,
            headers: headers,
            exception: v2Exception('TaskException', code: refusal),
          ),
        },
        progresses: {
          '1': {'task': task, 'progress': 0.5, 'expectedFileSize': expected},
        },
      ).look;
      return look.entries['1']!.size;
    }

    test('is the total of a range before anything else', () {
      const range = {
        'content-length': '300',
        'content-range': 'bytes 400-699/700',
      };
      expect(size(range, code: 206, expected: 5), 700);
      expect(size(range), 700);
      expect(
        size({'content-length': '300', 'content-range': 'bytes 400-699/*'}),
        300,
      );
    });

    test('else the length of an answer that is the whole file, or that has no '
        'code', () {
      expect(size({'content-length': '700'}, code: 200, expected: 5), 700);
      expect(size({'content-length': '700'}), 700);
    });

    test('never the length of a rest, or of a refusal', () {
      expect(size({'content-length': '300'}, code: 206), isNull);
      expect(size({'content-length': '300'}, code: 404), isNull);
      expect(size({'content-length': '300'}, refusal: 500), isNull);
      expect(size({'content-length': '300'}, code: 206, expected: 700), 700);
    });

    test('else the one that the progress was counted by', () {
      expect(size(null, expected: 700), 700);
      expect(size(null), isNull);
      expect(size({'content-length': '-1'}, expected: 0), isNull);
      expect(size({'content-length': 'long'}), isNull);
    });
  });

  group('where a task can go on', () {
    final part = '/cache/${v2Part(-5)}';
    V2Resume? resume({
      Map<String, Object?>? file,
      Map<String, Object?>? entry,
      int parts = 1,
      Map<String, (int, int)> files = const {},
    }) {
      final task = v2Task('1', path: path, parts: parts);
      final read = readV2(
        scratch,
        records: [v2Record(task, V2TaskStatus.paused)],
        resumeFiles: [?file],
        resumes: {'1': ?entry},
        disk: FakeV2Disk(files: files),
      );
      return read.look.resumeOf(read.records['1']!.task);
    }

    test('its ResumeData file says, and the preferences over it', () {
      final file = v2ResumeEntry(task, data: part, start: 400, eTag: '"a"');
      final there = {part: (450, 9000)};
      final old = resume(file: file, files: there)!;
      expect((old.part, old.start, old.eTag), (part, 400, '"a"'));

      final entry = v2ResumeEntry(task, data: part, start: 440);
      final newer = resume(file: file, entry: entry, files: there)!;
      expect((newer.part, newer.start, newer.eTag), (part, 440, null));
    });

    test('nowhere when its part is gone, or it came in several', () {
      final file = v2ResumeEntry(task, data: part, start: 400);
      expect(resume(file: file), isNull);
      expect(resume(), isNull);
      final pieces = v2ResumeEntry(
        v2Task('1', path: path, parts: 4),
        data: jsonEncode([task]),
      );
      expect(resume(file: pieces, parts: 4), isNull);
    });

    test("iOS keeps bytes of its own there, which are no part's path", () {
      final file = v2ResumeEntry(task, data: 'YnBsaXN0MDDUAQID', start: 400);
      final own = resume(file: file)!;
      expect((own.part, own.start), (null, 400));
    });

    test('a torn or empty file is counted and left out', () {
      final folders = androidFolders(data: data());
      for (final (name, text) in [('1', ''), ('2', '{"task": {"taskId"')]) {
        File(p.join(folders.support, 'backgroundDownloaderResumeData', name))
          ..createSync(recursive: true)
          ..writeAsStringSync(text);
      }
      final look = V2DownloadFiles(folders).look();
      expect(look.resumes, isEmpty);
      expect(look.unreadable, 2);
    });
  });

  group('what the system refuses is not taken for nothing:', () {
    V2DownloadFiles files() => V2DownloadFiles(androidFolders(data: data()));
    final refused = throwsA(isA<FileSystemException>());

    setUp(
      () => readV2(
        scratch,
        records: [v2Record(task, V2TaskStatus.paused)],
        running: {'1': task},
        resumeFiles: [v2ResumeEntry(task, data: '/cache/${v2Part(1)}')],
      ),
    );

    test('the folder of the records', () {
      refuse(record('1').parent.path);
      expect(() => files().read(), refused);
      expect(files().look().entries.keys, ['1'], reason: 'it needs none');
    });

    test('the folder of what the paused ones need', () {
      refuse(p.join(data(), 'files', 'backgroundDownloaderResumeData'));
      expect(() => files().read(), refused);
      expect(() => files().look(), refused);
    });

    test('the preferences, and what they were before Android began to write '
        'them', () {
      final before = File('${preferences().path}.bak')
        ..writeAsStringSync(v2Preferences());
      expect(files().look().entries, isEmpty);
      refuse(before.path);
      expect(() => files().look(), refused);
      before.deleteSync();
      expect(files().look().entries.keys, ['1']);
      refuse(preferences().path);
      expect(() => files().look(), refused);
    });

    test('but one record among many costs only itself', () {
      writeV2Files(
        androidFolders(data: data()),
        records: [v2Record(v2Task('2', path: path), V2TaskStatus.complete)],
      );
      refuse(record('1').path);
      final read = files().read();
      expect((read.records.keys.single, read.unreadable), ('2', 1));
    });
  }, skip: Platform.isWindows ? 'no chmod there' : null);

  // The rule by its lines is in v2_download_join_test.dart.
  group('in doubt a film is not whole:', () {
    bool isWhole({
      V2TaskEntry? entry,
      bool hasAllEntries = true,
      Set<String>? listed,
    }) {
      final folders = androidFolders();
      final look = V2Look(
        folders,
        entries: {'1': ?entry},
        hasAllEntries: hasAllEntries,
        disk: FakeV2Disk(
          files: {path: (700, 9000)},
          folders: listed ?? {...folders.parts},
        ),
      );
      final file = look.fileAt(path)!;
      return look.isWhole(V2Task.of(task, folders)!, file);
    }

    test('a folder of parts cannot be listed', () {
      expect(isWhole(), isTrue);
      final folders = androidFolders().parts;
      for (final folder in folders) {
        expect(isWhole(listed: {folder}), isFalse);
      }
    });

    test('the preferences were cut off, or what they say of it is torn', () {
      expect(isWhole(entry: const V2TaskEntry()), isTrue);
      expect(isWhole(entry: const V2TaskEntry(isTorn: true)), isFalse);
      expect(isWhole(hasAllEntries: false), isFalse);
      // What was read of it is enough.
      for (final entry in const [
        V2TaskEntry(size: 700, isTorn: true),
        V2TaskEntry(status: V2TaskStatus.complete, isTorn: true),
      ]) {
        expect(isWhole(entry: entry, hasAllEntries: false), isTrue);
      }
    });
  });

  test('a task that failed as the preferences have it has failed, though who '
      'asks does not know it yet', () {
    // The system ran it again after the update, and the disk was full: a short
    // film is there, and no part beside it.
    V2File? arrived(V2TaskEntry entry) =>
        V2Look(
          androidFolders(),
          entries: {'1': entry},
          disk: FakeV2Disk(files: {path: (700, 9000)}),
        ).arrivedAmong([
          V2Unfinished(V2Task.of(task, androidFolders())!, download: 1),
        ], finished: const [])['1'];

    const file = (length: 700, modifiedMs: 9000);
    expect(arrived(const V2TaskEntry()), file);
    for (final status in [
      V2TaskStatus.failed,
      V2TaskStatus.notFound,
      V2TaskStatus.waitingToRetry,
    ]) {
      expect(arrived(V2TaskEntry(status: status)), isNull);
      expect(arrived(V2TaskEntry(status: status, size: 700)), file);
    }
  });

  group('the disk', () {
    test(
      'gives the length and the time of a file, and nothing of a folder',
      () {
        final file = File(p.join(scratch.path, 'Skystream', 'A', 'A.mp4'))
          ..createSync(recursive: true)
          ..writeAsStringSync('12345')
          ..setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(5000));
        final look = V2Look(V2DownloadFolders(support: scratch.path));
        expect(look.fileAt(file.path), (length: 5, modifiedMs: 5000));
        expect(look.fileAt(file.parent.path), isNull);
      },
    );

    test('a file is gone only when the folder that v2 saved into can be '
        'listed', () {
      final look = V2Look(V2DownloadFolders(support: scratch.path));
      String film(String folder) =>
          p.join(scratch.path, folder, 'Skystream', 'A', 'A.mp4');
      File(p.join(scratch.path, 'here', 'other')).createSync(recursive: true);
      expect(look.isGone(film('here')), isTrue);
      expect(look.isGone(film('card')), isFalse);
      File(film('here')).createSync(recursive: true);
      expect(look.isGone(film('here')), isTrue, reason: 'it asks once');
      expect(
        V2Look(V2DownloadFolders(support: scratch.path)).isGone(film('here')),
        isFalse,
      );
    });

    test('on a desktop an empty folder says nothing: the drive that belongs '
        'there may be out', () {
      bool isGone(String system, {Map<String, (int, int)> files = const {}}) =>
          V2Look(
            androidFolders(system: system),
            disk: FakeV2Disk(files: files),
          ).isGone(path);
      expect(isGone('android'), isTrue);
      expect(isGone('linux'), isFalse);
      expect(isGone('linux', files: {'$kV2Folder/other': (1, 1)}), isTrue);
    });

    test('the folder above Skystream', () {
      String above(String path, [p.Context? context]) =>
          folderAboveSkystream(path, context: context ?? p.posix);
      expect(above('/a/b/Skystream/T/T.mp4'), '/a/b');
      expect(above('/a/b/Skystream/T/Season 2/S2-E1 x.mp4'), '/a/b');
      expect(above('/a/SkyStream/Skystream/T/T.mp4'), '/a/SkyStream');
      expect(above('/Skystream/T/T.mp4'), '/');
      expect(above('/a/b/c/film.mp4'), '/a/b');
      expect(above(r'D:\Skystream\T\T.mp4', p.windows), r'D:\');
    });
  });

  test('no text shows what a task holds: links and headers are in it', () {
    final read = readV2(
      scratch,
      records: [v2Record(task, V2TaskStatus.complete)],
    );
    expect('${read.records['1']!.task}', 'V2Task(1)');
  });

  test(
    'the folders can be sent to a worker, and nothing is changed there',
    () async {
      final folders = androidFolders(data: data());
      readV2(
        scratch,
        records: [v2Record(task, V2TaskStatus.running)],
        running: {'1': task},
        resumeFiles: [v2ResumeEntry(task, data: '/cache/${v2Part(1)}')],
      );
      Map<String, String> contents() => {
        for (final file in scratch.listSync(recursive: true).whereType<File>())
          file.path: '${file.lastModifiedSync()} ${file.readAsStringSync()}',
      };
      final before = contents();
      final (records, entries, resumes) = await Isolate.run(() {
        final read = V2DownloadFiles(folders).read();
        return (
          read.records.length,
          read.look.entries.length,
          read.look.resumes.length,
        );
      });
      expect((records, entries, resumes), (1, 1, 1));
      expect(contents(), before);
    },
  );
}
