import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/import/v2_download_join.dart';

import '../support/v2_downloads.dart';

// v2's downloads by the lines of plan 5A's R5, over a disk that is only told.
// The real files of the package are in v2_downloads_real_test.dart.

/// Joins [titles] with the JSON of record files, and with what the preferences
/// and the ResumeData files say.
V2Joined join({
  required List<V2DownloadTitle> titles,
  List<Map<String, Object?>> records = const [],
  Map<String, V2TaskEntry> entries = const {},
  Map<String, V2Resume> resumes = const {},
  Map<String, (int length, int modifiedMs)> files = const {},
  V2DownloadFolders? folders,
  FakeV2Disk? disk,
}) {
  final where = folders ?? androidFolders();
  return joinV2Downloads(
    titles: titles,
    records: {
      for (final json in records)
        json['taskId']! as String: V2TaskRecord.of(json, where)!,
    },
    look: V2Look(
      where,
      entries: entries,
      resumes: resumes,
      disk: disk ?? FakeV2Disk(files: files),
    ),
  );
}

/// The one row of a join that leaves nothing out.
DownloadRecord only(V2Joined joined) {
  expect(joined.leftOut, isEmpty);
  return joined.rows.single;
}

/// How a row stands, in short.
String stateOf(DownloadRecord row) =>
    [row.phase?.name ?? 'no phase', ?row.problem?.name].join(' ');

Map<String, String> statesOf(V2Joined joined) => {
  for (final row in joined.rows) row.taskId: stateOf(row),
};

void main() {
  final path = v2FilmPath('Sample Film');
  final task = v2Task('1', path: path);
  Map<String, Object?> record(V2TaskStatus status, {String? type, int? code}) =>
      v2Record(
        task,
        status,
        exception: type == null ? null : v2Exception(type, code: code ?? -1),
      );
  const part =
      '/data/user/0/dev.spike.dl/cache/'
      'com.bbflight.background_downloader-7';

  group('complete:', () {
    test('done, at the path of the record', () {
      final row = only(
        join(
          titles: [v2Film('1', added: 1500)],
          records: [record(V2TaskStatus.complete)],
          files: {path: (700, 9000)},
        ),
      );
      expect(stateOf(row), 'done');
      expect(row.file, DownloadFile(path));
      expect(row.totalBytes, 700);
      expect(row.createdAtMs, 1500);
      expect(row.finishedAtMs, 9000, reason: "the file's own time");
      expect(row.receivedBytes, 700, reason: 'nothing is left to look up');
      expect(row.link, isNull);
    });

    test('and its file is gone: still done, at that path', () {
      final row = only(
        join(
          titles: [v2Film('1', added: 1500)],
          records: [record(V2TaskStatus.complete)],
        ),
      );
      expect(stateOf(row), 'done');
      expect(row.file, DownloadFile(path));
      expect(row.finishedAtMs, 1500, reason: 'the time it was added');
      expect((row.totalBytes, row.receivedBytes), (null, null));
    });

    test('and its file is empty, as a kill leaves it when the last copy has '
        'just begun: it goes on', () {
      final row = only(
        join(
          titles: [v2Film('1')],
          records: [record(V2TaskStatus.complete)],
          files: {path: (0, 9000)},
        ),
      );
      expect(stateOf(row), 'queued');
      expect(row.link!.data, {
        'v2': {'task': task, 'other': 9000},
      });
    });

    test('v2 called it so, but the preferences name it and its file is short: '
        'as they say', () {
      String told(V2TaskEntry entry) => stateOf(
        only(
          join(
            titles: [v2Film('1')],
            records: [record(V2TaskStatus.complete)],
            entries: {'1': entry},
            files: {path: (300, 9000), part: (700, 8000)},
          ),
        ),
      );
      // It ran when the app was killed: `taskMap` alone names it.
      expect(told(const V2TaskEntry()), 'queued');
      expect(told(const V2TaskEntry(size: 700)), 'queued');
      expect(told(const V2TaskEntry(status: V2TaskStatus.running)), 'queued');
      expect(told(const V2TaskEntry(status: V2TaskStatus.paused)), 'paused');
      expect(
        told(const V2TaskEntry(status: V2TaskStatus.notFound)),
        'failed linkExpired',
      );
      expect(told(const V2TaskEntry(status: V2TaskStatus.failed)), 'failed');
      // The size is known, and right: nothing else counts.
      expect(
        told(const V2TaskEntry(status: V2TaskStatus.failed, size: 300)),
        'done',
      );
    });

    test('beside an older entry that says failed: done, when nothing says that '
        'its file is short', () {
      final row = only(
        join(
          titles: [v2Film('1')],
          records: [record(V2TaskStatus.complete)],
          entries: {'1': const V2TaskEntry(status: V2TaskStatus.failed)},
          files: {path: (700, 9000)},
        ),
      );
      expect(stateOf(row), 'done');
    });

    test('and the preferences name it while its card is out: as they say, and '
        'the next look asks again', () {
      final row = only(
        join(
          titles: [v2Film('1')],
          records: [record(V2TaskStatus.complete)],
          entries: {'1': const V2TaskEntry()},
          disk: FakeV2Disk(folders: const {}),
        ),
      );
      expect(stateOf(row), 'queued');
    });

    test('only the preferences know it: done', () {
      final row = only(
        join(
          titles: [v2Film('1')],
          records: [record(V2TaskStatus.running)],
          entries: {
            '1': const V2TaskEntry(status: V2TaskStatus.complete, size: 700),
          },
          files: {path: (700, 9000)},
        ),
      );
      expect(stateOf(row), 'done');
      expect(row.finishedAtMs, 9000);
    });
  });

  group('to go on by itself:', () {
    test('enqueued, running and waiting to try again are queued', () {
      for (final status in [
        V2TaskStatus.enqueued,
        V2TaskStatus.running,
        V2TaskStatus.waitingToRetry,
      ]) {
        final row = only(
          join(titles: [v2Film('1')], records: [record(status)]),
        );
        expect(stateOf(row), 'queued', reason: status.name);
        expect(row.file, DownloadFile(path));
        expect(row.finishedAtMs, isNull);
        expect(row.link!.data, {
          'v2': {
            'task': task,
            // Nothing else of the row says that it failed once.
            if (status == V2TaskStatus.waitingToRetry) 'failed': true,
          },
        });
      }
    });

    test('the preferences are newer than the record', () {
      for (final (status, state) in [
        (V2TaskStatus.running, 'queued'),
        (V2TaskStatus.paused, 'paused'),
        (V2TaskStatus.canceled, 'paused'),
        (V2TaskStatus.notFound, 'failed linkExpired'),
      ]) {
        final row = only(
          join(
            titles: [v2Film('1')],
            records: [record(V2TaskStatus.running)],
            entries: {'1': V2TaskEntry(status: status)},
          ),
        );
        expect(stateOf(row), state, reason: status.name);
      }
    });

    test('an entry that says nothing of the state leaves it to the record', () {
      final row = only(
        join(
          titles: [v2Film('1')],
          records: [record(V2TaskStatus.paused)],
          entries: {'1': const V2TaskEntry()},
        ),
      );
      expect(stateOf(row), 'paused');
    });

    test('a title whose record is torn, but which the preferences know, goes '
        'by them', () {
      final folders = androidFolders();
      final row = only(
        join(
          titles: [v2Film('1')],
          entries: {'1': V2TaskEntry(task: V2Task.of(task, folders))},
        ),
      );
      expect(stateOf(row), 'queued');
      expect(row.file, DownloadFile(path));
      expect(row.link!.data, {
        'v2': {'task': task},
      });
    });
  });

  group('paused:', () {
    const resume = V2Resume(part: part, start: 400, eTag: '"abc"');

    test('with its part, where it stands, the ETag and the size', () {
      final row = only(
        join(
          titles: [v2Film('1')],
          records: [record(V2TaskStatus.paused)],
          entries: {'1': const V2TaskEntry(size: 700)},
          resumes: {'1': resume},
          files: {part: (450, 8000)},
        ),
      );
      expect(stateOf(row), 'paused');
      expect(row.file, DownloadFile(path));
      expect(row.receivedBytes, 400);
      expect(row.totalBytes, 700);
      expect(row.link!.data, {
        'v2': {
          'task': task,
          'part': part,
          'start': 400,
          'eTag': '"abc"',
          'size': 700,
        },
      });
    });

    test('its part is gone: it starts over', () {
      final row = only(
        join(
          titles: [v2Film('1')],
          records: [record(V2TaskStatus.paused)],
          entries: {'1': const V2TaskEntry(size: 700)},
          resumes: {'1': resume},
        ),
      );
      expect(row.receivedBytes, isNull);
      expect(row.link!.data, {
        'v2': {'task': task, 'size': 700},
      });
    });

    test('in several parts: nothing of them, since it starts over', () {
      final inParts = v2Task('1', path: path, parts: 4);
      final row = only(
        join(
          titles: [v2Film('1')],
          records: [v2Record(inParts, V2TaskStatus.paused)],
          entries: {'1': const V2TaskEntry(size: 700)},
          resumes: {'1': resume},
          files: {part: (450, 8000)},
        ),
      );
      expect(stateOf(row), 'paused');
      expect(row.totalBytes, 700);
      expect(row.receivedBytes, isNull);
      expect(row.link!.data, {
        'v2': {'task': inParts, 'size': 700},
      });
    });

    test('cancelled, and its title still there', () {
      final joined = join(
        titles: [v2Film('1')],
        records: [record(V2TaskStatus.canceled)],
      );
      expect(stateOf(only(joined)), 'paused');
    });

    test('a number that JSON cannot write costs the link, not the row', () {
      final row = only(
        join(
          titles: [v2Film('1')],
          records: [
            v2Record(
              v2Task('1', path: path, more: {'odd': double.infinity}),
              V2TaskStatus.paused,
            ),
          ],
        ),
      );
      expect(stateOf(row), 'paused');
      expect(row.link, isNull);
    });
  });

  group('failed:', () {
    test('nothing there, or the link refused: it no longer works', () {
      for (final json in [
        record(V2TaskStatus.notFound),
        for (final code in [401, 403, 404, 410])
          record(V2TaskStatus.failed, type: 'TaskHttpException', code: code),
      ]) {
        final row = only(join(titles: [v2Film('1')], records: [json]));
        expect(stateOf(row), 'failed linkExpired');
        expect(row.file, DownloadFile(path));
        expect(row.link!.data, {
          'v2': {'task': task},
        });
      }
    });

    test('the same when only the preferences say so, with tries left', () {
      for (final entry in const [
        V2TaskEntry(status: V2TaskStatus.notFound),
        V2TaskEntry(
          status: V2TaskStatus.failed,
          problem: DownloadProblem.linkExpired,
        ),
      ]) {
        final row = only(
          join(
            titles: [v2Film('1')],
            records: [
              v2Record(
                v2Task('1', path: path, triesLeft: 3),
                V2TaskStatus.running,
              ),
            ],
            entries: {'1': entry},
          ),
        );
        expect(stateOf(row), 'failed linkExpired');
      }
    });

    test('in the preferences only: queued while there are tries left, or when '
        'it came in several parts', () {
      String told({int triesLeft = 0, int parts = 1}) => stateOf(
        only(
          join(
            titles: [v2Film('1')],
            records: [
              v2Record(
                v2Task('1', path: path, triesLeft: triesLeft, parts: parts),
                V2TaskStatus.running,
              ),
            ],
            entries: {
              '1': const V2TaskEntry(
                status: V2TaskStatus.failed,
                problem: DownloadProblem.siteBusy,
              ),
            },
          ),
        ),
      );
      expect(told(triesLeft: 3), 'queued');
      expect(told(parts: 4), 'queued');
      expect(told(), 'failed siteBusy');
    });

    test('one that is to go on all the same keeps that it failed', () {
      final again = v2Task('1', path: path, triesLeft: 3);
      final row = only(
        join(
          titles: [v2Film('1')],
          records: [v2Record(again, V2TaskStatus.running)],
          entries: {'1': const V2TaskEntry(status: V2TaskStatus.failed)},
        ),
      );
      expect(stateOf(row), 'queued');
      expect(row.link!.data, {
        'v2': {'task': again, 'failed': true},
      });
    });

    test('the tries that are left are those of the newer task', () {
      final folders = androidFolders();
      final row = only(
        join(
          titles: [v2Film('1')],
          records: [
            v2Record(
              v2Task('1', path: path, triesLeft: 3),
              V2TaskStatus.running,
            ),
          ],
          entries: {
            '1': V2TaskEntry(
              status: V2TaskStatus.failed,
              task: V2Task.of(task, folders),
            ),
          },
        ),
      );
      expect(stateOf(row), 'failed');
    });

    test('v2 knew of it: failed, with tries left or without, and with its '
        'reason when that is certain', () {
      for (final (type, text, state) in [
        ('TaskFileSystemException', 'ENOSPC', 'failed noSpace'),
        ('TaskFileSystemException', 'EACCES', 'failed noPermission'),
        ('TaskConnectionException', '', 'failed siteBusy'),
        ('TaskException', 'who knows', 'failed'),
      ]) {
        final row = only(
          join(
            titles: [v2Film('1')],
            records: [
              v2Record(
                v2Task('1', path: path, triesLeft: 2),
                V2TaskStatus.failed,
                exception: v2Exception(type, description: text),
              ),
            ],
          ),
        );
        expect(stateOf(row), state);
      }
    });
  });

  group('a file that has come since:', () {
    String told(
      V2TaskStatus status, {
      V2TaskEntry? entry,
      int length = 700,
      int modified = 9000,
      int parts = 1,
      int triesLeft = 0,
      int? tries,
      V2DownloadFolders? folders,
      Map<String, (int, int)> more = const {},
      Map<String, V2Resume> resumes = const {},
    }) => stateOf(
      only(
        join(
          titles: [v2Film('1')],
          records: [
            v2Record(
              v2Task(
                '1',
                path: path,
                parts: parts,
                tries: tries,
                triesLeft: triesLeft,
              ),
              status,
            ),
          ],
          entries: {'1': ?entry},
          folders: folders,
          resumes: resumes,
          files: {path: (length, modified), ...more},
        ),
      ),
    );

    test('a whole one, and nothing speaks against it: done', () {
      expect(told(V2TaskStatus.enqueued), 'done');
      expect(told(V2TaskStatus.running), 'done');
      expect(told(V2TaskStatus.running, tries: 3, triesLeft: 3), 'done');
      expect(told(V2TaskStatus.paused), 'done');
      expect(told(V2TaskStatus.canceled), 'done');
    });

    test('older than the task, by more than a memory card is out: another '
        "one's", () {
      final late = v2Task('1', path: path, started: 9000);
      String at(int modified) => stateOf(
        only(
          join(
            titles: [v2Film('1')],
            records: [v2Record(late, V2TaskStatus.running)],
            files: {path: (700, modified)},
          ),
        ),
      );
      expect(at(6999), 'queued');
      expect(at(7000), 'done');
    });

    test('an empty one is none', () {
      expect(told(V2TaskStatus.running, length: 0), 'queued');
    });

    test('where the size is known, it alone decides', () {
      const known = V2TaskEntry(size: 700);
      expect(told(V2TaskStatus.running, entry: known), 'done');
      expect(told(V2TaskStatus.running, entry: known, length: 699), 'queued');
      expect(told(V2TaskStatus.running, entry: known, length: 701), 'queued');
      // Also against a longer part, for one that failed, and in several parts.
      expect(
        told(V2TaskStatus.running, entry: known, more: {part: (900, 8000)}),
        'done',
      );
      expect(told(V2TaskStatus.failed, entry: known), 'done');
      expect(told(V2TaskStatus.running, entry: known, parts: 4), 'done');
    });

    test('one that failed, or came in several parts, is short for all anybody '
        'knows', () {
      // A full disk leaves a short film at the end and no part beside it.
      expect(told(V2TaskStatus.failed), 'failed');
      expect(told(V2TaskStatus.notFound), 'failed linkExpired');
      expect(
        told(
          V2TaskStatus.running,
          entry: const V2TaskEntry(status: V2TaskStatus.failed),
        ),
        'failed',
      );
      // So does each try before the last, and v2 gave a download four.
      expect(told(V2TaskStatus.waitingToRetry), 'queued');
      for (final left in [2, 1, 0]) {
        expect(
          told(V2TaskStatus.running, tries: 3, triesLeft: left),
          'queued',
          reason: '$left tries left',
        );
      }
      // The pieces lie elsewhere, and a kill can come while they are joined.
      expect(told(V2TaskStatus.running, parts: 4), 'queued');
    });

    test('on iOS each film comes into its place in one step, so it is whole '
        'whatever went wrong before', () {
      String onIos(V2TaskStatus status, {int parts = 1}) => told(
        status,
        tries: 3,
        triesLeft: 1,
        parts: parts,
        folders: androidFolders(system: 'ios'),
      );
      expect(onIos(V2TaskStatus.running), 'done');
      expect(onIos(V2TaskStatus.waitingToRetry), 'done');
      expect(onIos(V2TaskStatus.running, parts: 4), 'queued');
    });

    test('a longer part that can be its own speaks against it', () {
      expect(
        told(V2TaskStatus.running, more: {part: (701, 8000)}),
        'queued',
        reason: 'killed in the last step, while the part was copied',
      );
      expect(told(V2TaskStatus.running, more: {part: (700, 8000)}), 'done');
      // It was there before the download was.
      expect(told(V2TaskStatus.running, more: {part: (900, 999)}), 'done');
      // Another download names it.
      expect(
        told(
          V2TaskStatus.running,
          more: {part: (900, 8000)},
          resumes: {'2': const V2Resume(part: part)},
        ),
        'done',
      );
      expect(
        told(
          V2TaskStatus.running,
          more: {part: (900, 8000)},
          resumes: {'1': const V2Resume(part: part)},
        ),
        'queued',
      );
      // A desktop hides one beside the film when its temporary folder is no
      // use.
      expect(
        told(
          V2TaskStatus.running,
          more: {'${p.dirname(path)}/.${v2Part(3)}': (900, 8000)},
        ),
        'queued',
      );
      // Any other long file there is no part.
      expect(
        told(
          V2TaskStatus.running,
          more: {'/data/user/0/dev.spike.dl/cache/pictures': (900, 8000)},
        ),
        'done',
      );
    });

    test('one that is no whole film, or not surely its own, is remembered by '
        'its time and its size, so that no later look takes it for its film, '
        'and no removal', () {
      (Object?, Object?) remembered(V2TaskStatus status, {int parts = 1}) {
        final v2 =
            only(
                  join(
                    titles: [v2Film('1')],
                    records: [
                      v2Record(v2Task('1', path: path, parts: parts), status),
                    ],
                    files: {path: (300, 9000), part: (700, 8000)},
                  ),
                ).link!.data['v2']!
                as Map<String, Object?>;
        return (v2['other'], v2['otherSize']);
      }

      expect(remembered(V2TaskStatus.running), (9000, 300));
      expect(remembered(V2TaskStatus.failed), (9000, 300));
      expect(remembered(V2TaskStatus.running, parts: 4), (9000, 300));
    });

    test('one that a finished row has is that one', () {
      final joined = join(
        titles: [
          v2Film('1', film: 'One', address: 'https://films.example/1'),
          v2Film('2', film: 'Two', address: 'https://films.example/2'),
        ],
        records: [
          v2Record(v2Task('1', path: path), V2TaskStatus.complete),
          v2Record(v2Task('2', path: path, started: 2000), V2TaskStatus.paused),
        ],
        files: {path: (700, 9000)},
      );
      expect(statesOf(joined), {'1': 'done', '2': 'paused'});
    });

    test("of two that were going there it is nobody's until it is certain "
        'whose it is', () {
      Map<String, String> told(Map<String, V2TaskEntry> entries) => statesOf(
        join(
          titles: [
            for (final id in ['1', '2'])
              v2Film(id, film: id, address: 'https://films.example/$id'),
          ],
          records: [
            v2Record(v2Task('1', path: path), V2TaskStatus.running),
            v2Record(
              v2Task('2', path: path, started: 5000),
              V2TaskStatus.running,
            ),
          ],
          entries: entries,
          files: {path: (700, 9000)},
        ),
      );
      expect(told(const {}), {'1': 'queued', '2': 'queued'});
      expect(told(const {'1': V2TaskEntry(size: 700)}), {
        '1': 'done',
        '2': 'queued',
      });
      expect(told(const {'2': V2TaskEntry(status: V2TaskStatus.complete)}), {
        '1': 'queued',
        '2': 'done',
      });
    });

    test('of one film that was started twice it is the one started last before '
        'the file was written', () {
      final joined = join(
        titles: [
          for (final (id, added) in [('1', 1000), ('2', 5000)])
            v2Film(id, added: added),
        ],
        records: [
          v2Record(v2Task('1', path: path), V2TaskStatus.running),
          v2Record(
            v2Task('2', path: path, started: 5000),
            V2TaskStatus.running,
          ),
        ],
        files: {path: (700, 9000)},
      );
      expect(statesOf(joined)['2'], 'done');
    });
  });

  group('a title that no record knows:', () {
    const card = '/storage/1234-5678/Films';

    DownloadRecord found(
      Map<String, (int, int)> files, {
      String? card,
      Set<String> there = const {kV2Folder},
    }) => only(
      join(
        titles: [v2Film('1', added: 1500)],
        folders: androidFolders(downloads: [?card, kV2Folder]),
        disk: FakeV2Disk(files: files, folders: there),
      ),
    );

    test("is done at the first place where v2's own rule finds it", () {
      final inUsual = found({path: (700, 9000)}, card: card);
      expect(stateOf(inUsual), 'done');
      expect(inUsual.file, DownloadFile(path));
      expect(inUsual.totalBytes, 700);
      expect(inUsual.finishedAtMs, 9000);

      const onCard = '$card/Skystream/Sample Film/Sample Film.mp4';
      final chosen = found({
        path: (700, 9000),
        onCard: (800, 9500),
      }, card: card);
      expect(chosen.file, const DownloadFile(onCard));
    });

    test('also as a .mov, which v2 saved and never found again', () {
      final mov = v2FilmPath('Sample Film', ending: 'mov');
      expect(found({mov: (700, 9000)}).file, DownloadFile(mov));
    });

    test('also in a folder that only the other records name', () {
      const other = '$card/Skystream/Other/Other.mp4';
      const here = '$card/Skystream/Sample Film/Sample Film.mkv';
      final joined = join(
        titles: [
          v2Film('1'),
          v2Film('2', film: 'Other'),
        ],
        records: [v2Record(v2Task('2', path: other), V2TaskStatus.complete)],
        files: {other: (5, 9000), here: (700, 9000)},
      );
      expect(joined.rows.first.file, const DownloadFile(here));
    });

    test('by the names as the source wrote them', () {
      final escaped = v2FilmPath('Salt amp Pepper');
      final title = v2Film('1', film: 'Salt & Pepper');
      final row = only(
        join(
          titles: [
            (
              record: title.record,
              names: (title: 'Salt &amp; Pepper', episode: null),
            ),
          ],
          files: {escaped: (700, 9000)},
        ),
      );
      expect(row.file, DownloadFile(escaped));
    });

    test('found nowhere, it is done where v2 would have put it', () {
      final row = found(const {}, card: card, there: {card, kV2Folder});
      expect(stateOf(row), 'done');
      expect(
        row.file,
        const DownloadFile('$card/Skystream/Sample Film/Sample Film.mp4'),
      );
      expect(row.finishedAtMs, 1500);
    });

    test('while a card that can have it is out, or with an empty file alone, '
        'it has no state yet', () {
      for (final row in [
        found(const {}, card: card),
        found({path: (0, 9000)}),
      ]) {
        expect(stateOf(row), 'no phase');
        expect(row.file, isNull);
      }
      const onCard = '$card/Skystream/Sample Film/Sample Film.mkv';
      expect(
        found({path: (0, 9000), onCard: (700, 9000)}, card: card).file,
        const DownloadFile(onCard),
      );
    });

    test('two of one download are the newer one while nobody can look, as v2 '
        'left them when a failed one was started again', () {
      const taken = 'another row has the same download';
      for (final (downloads, there) in [
        (const [card], const <String>{}),
        (const [kV2Folder, card], const {kV2Folder}),
      ]) {
        for (final (first, second, stays) in [
          (1000, 5000, '2'),
          (5000, 1000, '1'),
          (1000, 1000, '2'),
        ]) {
          final joined = join(
            titles: [
              v2Film('1', added: first),
              v2Film('2', added: second),
            ],
            folders: androidFolders(downloads: downloads),
            disk: FakeV2Disk(folders: there),
          );
          expect(statesOf(joined), {stays: 'no phase'});
          expect(joined.leftOut, {taken: 1});
        }
      }
    });

    test('two of one download stay while nobody can look, when v2 gave their '
        'films two names', () {
      for (final downloads in const [
        [card],
        <String>[],
      ]) {
        final joined = join(
          titles: [
            for (final (id, name) in [
              ('1', 'Sample Film'),
              ('2', 'A New Name'),
            ])
              (record: v2Film(id).record, names: (title: name, episode: null)),
          ],
          folders: androidFolders(downloads: downloads),
          disk: FakeV2Disk(folders: const {}),
        );
        expect(statesOf(joined), {'1': 'no phase', '2': 'no phase'});
      }
    });

    test('two of one episode stay while nobody can look, when its show got a '
        'second season between them: v2 wrote them to two folders', () {
      V2DownloadTitle saved(String id, {required int seasons}) {
        final episodes = [
          for (var season = 1; season <= seasons; season++)
            Episode(
              name: 'The Ash Road',
              url: 'https://films.example/show/$season/1',
              season: season,
              episode: 1,
            ),
        ];
        return (
          record: DownloadRecord.of(
            taskId: id,
            item: MultimediaItem(
              title: 'Sample Show',
              url: 'https://films.example/show',
              posterUrl: '',
              contentType: MultimediaContentType.series,
              episodes: episodes,
            ),
            episode: episodes.first,
            createdAtMs: 1000,
          ),
          names: (title: 'Sample Show', episode: 'The Ash Road'),
        );
      }

      V2Joined joined(int first, int second) => join(
        titles: [
          saved('1', seasons: first),
          saved('2', seasons: second),
        ],
        folders: androidFolders(downloads: const [card]),
        disk: FakeV2Disk(folders: const {}),
      );
      expect(statesOf(joined(1, 2)), {'1': 'no phase', '2': 'no phase'});
      expect(statesOf(joined(2, 2)), {'2': 'no phase'});
    });

    test('without any folder to look in it has no state yet', () {
      final row = only(
        join(
          titles: [v2Film('1')],
          folders: androidFolders(downloads: const []),
        ),
      );
      expect(row.phase, isNull);
      expect(row.file, isNull);
    });
  });

  group('a record without its title:', () {
    test('is done and named by its file', () {
      final row = only(
        join(
          titles: const [],
          records: [record(V2TaskStatus.complete)],
          files: {path: (700, 9000)},
        ),
      );
      expect(stateOf(row), 'done');
      expect(row.title.title, 'Sample Film');
      expect(row.title.url, '');
      expect(row.key, (title: 'v2:1', episode: null));
      expect(row.file, DownloadFile(path));
      expect(row.createdAtMs, 1000, reason: 'when its task was made');
    });

    test('an episode gets the name of its show', () {
      String named(String path) => only(
        join(
          titles: const [],
          records: [v2Record(v2Task('1', path: path), V2TaskStatus.complete)],
          files: {path: (700, 9000)},
        ),
      ).title.title;
      expect(
        named('$kV2Films/Sample Show/S1-E2 Pilot.mp4'),
        'Sample Show S1-E2 Pilot',
      );
      expect(
        named('$kV2Films/Sample Show/Season 2/S2-E1 Again.mp4'),
        'Sample Show S2-E1 Again',
      );
      expect(named('$kV2Films/S1-E1 .mp4'), 'S1-E1 ');
    });

    test('is nothing when it is not done, or its file is gone', () {
      for (final (status, files) in [
        (V2TaskStatus.running, {path: (700, 9000)}),
        (V2TaskStatus.canceled, {path: (700, 9000)}),
        (V2TaskStatus.failed, <String, (int, int)>{}),
        (V2TaskStatus.complete, <String, (int, int)>{}),
      ]) {
        final joined = join(
          titles: const [],
          records: [record(status)],
          files: files,
        );
        expect(joined.rows, isEmpty, reason: status.name);
        expect(joined.withoutTitle, 1);
        expect(joined.leftOut.values, [1]);
      }
    });

    test('is nothing when a row with a title has its file: it was cancelled '
        'and started again', () {
      for (final (status, state) in [
        (V2TaskStatus.complete, 'done'),
        (V2TaskStatus.failed, 'failed'),
      ]) {
        final joined = join(
          titles: [v2Film('2')],
          records: [
            record(V2TaskStatus.complete),
            v2Record(v2Task('2', path: path, started: 2000), status),
          ],
          files: {path.toUpperCase(): (700, 9000)},
        );
        expect(statesOf(joined), {'2': state});
        expect(joined.leftOut.values, [1]);
      }
    });

    test('two of them with one file are one', () {
      final joined = join(
        titles: const [],
        records: [
          record(V2TaskStatus.complete),
          v2Record(
            v2Task('2', path: path, started: 2000),
            V2TaskStatus.complete,
          ),
        ],
        files: {path: (700, 9000)},
      );
      expect(statesOf(joined), {'2': 'done'});
      expect(joined.leftOut.values, [1]);
    });
  });

  group('several rows of one download:', () {
    final other = v2FilmPath('Sample Film', ending: 'mp4');
    const card =
        '/storage/1234-5678/Films/Skystream/Sample Film/'
        'Sample Film.mkv';
    Map<String, Object?> at(
      String id,
      String path,
      V2TaskStatus status, {
      int started = 1000,
    }) => v2Record(v2Task(id, path: path, started: started), status);

    test('two files are two rows', () {
      final joined = join(
        titles: [v2Film('1'), v2Film('2')],
        records: [
          at('1', path, V2TaskStatus.complete),
          at('2', other, V2TaskStatus.complete),
        ],
        files: {path: (700, 9000), other: (800, 9500)},
      );
      expect(statesOf(joined), {'1': 'done', '2': 'done'});
      expect(joined.leftOut, isEmpty);
    });

    test('one file is one row, of the one that wrote it', () {
      final joined = join(
        titles: [v2Film('1'), v2Film('2', added: 8000)],
        records: [
          at('1', path, V2TaskStatus.complete),
          at('2', path, V2TaskStatus.complete, started: 8000),
        ],
        files: {path: (700, 9000)},
      );
      expect(statesOf(joined), {'2': 'done'});
      expect(joined.leftOut.values, [1]);
    });

    test('a finished one goes when its file is gone, and one that is to go on '
        'stays', () {
      final joined = join(
        titles: [v2Film('1'), v2Film('2')],
        records: [
          at('1', path, V2TaskStatus.complete),
          at('2', other, V2TaskStatus.paused),
        ],
      );
      expect(statesOf(joined), {'2': 'paused'});
      expect(joined.leftOut.values, [1]);
    });

    test('a finished one whose card is out stays beside a newer one', () {
      for (final status in [V2TaskStatus.complete, V2TaskStatus.paused]) {
        final joined = join(
          titles: [v2Film('1'), v2Film('2', added: 2000)],
          records: [
            at('1', card, V2TaskStatus.complete),
            at('2', path, status, started: 2000),
          ],
          files: status == V2TaskStatus.complete
              ? {path: (700, 9000)}
              : const {},
        );
        expect(statesOf(joined), {
          '1': 'done',
          '2': status == V2TaskStatus.complete ? 'done' : 'paused',
        });
        expect(joined.leftOut, isEmpty);
      }
    });

    test('of those that are to go on the newest stays, beside a finished one '
        'too', () {
      final joined = join(
        titles: [
          v2Film('1'),
          v2Film('2', added: 3000),
          v2Film('3', added: 2000),
        ],
        records: [
          at('1', path, V2TaskStatus.complete),
          at('2', other, V2TaskStatus.running, started: 3000),
          at('3', other, V2TaskStatus.paused, started: 2000),
        ],
        files: {path: (700, 9000)},
      );
      expect(statesOf(joined), {'1': 'done', '2': 'queued'});
      expect(joined.leftOut.values, [1]);
    });

    test('one that failed goes beside any of them, whichever is newer', () {
      for (final (status, state) in [
        (V2TaskStatus.complete, 'done'),
        (V2TaskStatus.paused, 'paused'),
      ]) {
        final joined = join(
          titles: [v2Film('1'), v2Film('2', added: 3000)],
          records: [
            at('1', path, status),
            at('2', other, V2TaskStatus.failed, started: 3000),
          ],
          files: status == V2TaskStatus.complete
              ? {path: (700, 9000)}
              : const {},
        );
        expect(statesOf(joined), {'1': state});
      }
    });

    test('of failed ones alone, and of one that is gone, the newest stays', () {
      final failed = join(
        titles: [v2Film('1', added: 2000), v2Film('2')],
        records: [
          at('1', path, V2TaskStatus.failed, started: 2000),
          at('2', path, V2TaskStatus.failed),
        ],
      );
      expect(statesOf(failed), {'1': 'failed'});

      final gone = join(
        titles: [v2Film('1'), v2Film('2', added: 2000)],
        records: [
          at('1', other, V2TaskStatus.failed),
          at('2', path, V2TaskStatus.complete, started: 2000),
        ],
      );
      expect(statesOf(gone), {'2': 'done'});
      expect(gone.leftOut.values, [1]);
    });
  });

  group('two downloads with one file:', () {
    V2Joined both(
      String second,
      Map<String, (int, int)> files, {
      String system = 'android',
    }) => join(
      titles: [
        v2Film('1', film: 'One', address: 'https://films.example/1'),
        v2Film(
          '2',
          film: 'Two',
          address: 'https://films.example/2',
          added: 5000,
        ),
      ],
      records: [
        v2Record(v2Task('1', path: path), V2TaskStatus.complete),
        v2Record(
          v2Task('2', path: second, started: 5000),
          V2TaskStatus.complete,
        ),
      ],
      folders: androidFolders(system: system),
      disk: FakeV2Disk(files: files, ignoreCase: system != 'linux'),
    );

    test('it is the one that was started last before it was written; the other '
        'is done and has none', () {
      final after = both(path, {path: (700, 9000)});
      expect(statesOf(after), {'1': 'done', '2': 'done'});
      expect(after.rows.map((row) => row.file), [null, DownloadFile(path)]);
      expect(after.rows.first.totalBytes, isNull);
      expect(after.leftOut, isEmpty);

      final between = both(path, {path: (700, 2000)});
      expect(between.rows.map((row) => row.file), [DownloadFile(path), null]);
    });

    test("without a time it is the newest's", () {
      final gone = both(path, const {});
      expect(gone.rows.map((row) => row.file), [null, DownloadFile(path)]);
    });

    test('paths that differ in the case of their letters are one, but on '
        'Linux', () {
      const spelled = '$kV2Films/SAMPLE film/Sample FILM.mkv';
      final android = both(spelled, {path: (700, 9000)});
      expect(android.rows.map((row) => row.file), [
        null,
        const DownloadFile(spelled),
      ]);

      final linux = both(spelled, {
        path: (700, 9000),
        spelled: (800, 9500),
      }, system: 'linux');
      expect(linux.rows.map((row) => row.file), [
        DownloadFile(path),
        const DownloadFile(spelled),
      ]);
    });
  });

  group('the systems:', () {
    const documents = '/var/mobile/Containers/Data/Application/NEW/Documents';
    final ios = V2DownloadFolders(
      support:
          '/var/mobile/Containers/Data/Application/NEW/Library/'
          'Application Support',
      downloads: const [documents],
      documents: documents,
      operatingSystem: 'ios',
    );
    const film = 'Skystream/Sample Film/Sample Film.mp4';

    test('iOS: a file in the app\'s own Documents folder is kept relative to '
        'it', () {
      for (final json in [
        v2Task('1', path: film, base: 0),
        // A full path, into the container that v2 had.
        v2Task(
          '1',
          path: '/var/mobile/Containers/Data/Application/OLD/Documents/$film',
        ),
        v2Task(
          '1',
          path:
              '/private/var/mobile/Containers/Data/Application/OLD/'
              'Documents/$film',
        ),
      ]) {
        final row = only(
          join(
            titles: [v2Film('1')],
            records: [v2Record(json, V2TaskStatus.complete)],
            folders: ios,
            files: {'$documents/$film': (700, 9000)},
          ),
        );
        expect(
          row.file,
          const DownloadFile(film, root: DownloadRoot.documents),
        );
        expect(row.totalBytes, 700);
      }
    });

    test('iOS: a file that is there is whole, since the system moves it there '
        'at the end', () {
      final joined = join(
        titles: [v2Film('1')],
        records: [
          v2Record(v2Task('1', path: film, base: 0), V2TaskStatus.running),
        ],
        folders: ios,
        files: {'$documents/$film': (700, 9000)},
      );
      expect(stateOf(only(joined)), 'done');
    });

    test(
      'iOS: a title without a record is found there too, and kept relative',
      () {
        final row = only(
          join(
            titles: [v2Film('1')],
            folders: ios,
            files: {'$documents/$film': (700, 9000)},
          ),
        );
        expect(
          row.file,
          const DownloadFile(film, root: DownloadRoot.documents),
        );
      },
    );

    test('Windows: a path with its drive, in any case', () {
      const path =
          r'C:\Users\me\Downloads\Skystream\Sample Film\Sample Film.mp4';
      final windows = V2DownloadFolders(
        support: r'C:\Users\me\AppData\Roaming\app',
        parts: const [r'C:\Users\me\AppData\Local\Temp'],
        downloads: const [r'C:\Users\me\Downloads'],
        operatingSystem: 'windows',
      );
      final disk = FakeV2Disk(
        files: {
          path.toLowerCase(): (700, 9000),
          r'C:\Users\me\AppData\Local\Temp\com.bbflight.background_downloader5':
              (900, 8000),
        },
        context: p.windows,
      );
      expect(
        only(
          join(
            titles: [v2Film('1')],
            records: [v2Record(v2Task('1', path: path), V2TaskStatus.complete)],
            folders: windows,
            disk: disk,
          ),
        ).file,
        const DownloadFile(path),
      );
      final running = only(
        join(
          titles: [v2Film('1')],
          records: [v2Record(v2Task('1', path: path), V2TaskStatus.running)],
          folders: windows,
          disk: disk,
        ),
      );
      expect(stateOf(running), 'queued', reason: 'its part is longer');
    });
  });

  test('a folder that is out of reach is asked once, not for each file', () {
    const drive = '/Volumes/Gone';
    final disk = FakeV2Disk(folders: const {});
    final joined = join(
      titles: [
        for (var i = 0; i < 50; i++)
          v2Film('$i', film: 'Film $i', address: 'https://films.example/$i'),
      ],
      records: [
        for (var i = 0; i < 50; i++)
          v2Record(
            v2Task('$i', path: '$drive/Skystream/Film $i/Film $i.mp4'),
            V2TaskStatus.complete,
          ),
      ],
      disk: disk,
    );
    expect(joined.rows, hasLength(50));
    expect(joined.rows.every((row) => stateOf(row) == 'done'), isTrue);
    expect(disk.asked.where((path) => path.startsWith(drive)), hasLength(2));
  });
}
