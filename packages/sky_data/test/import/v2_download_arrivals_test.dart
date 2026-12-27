import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart';

import '../support/v2_downloads.dart';

// Which of v2's unfinished downloads have arrived since v3 took them over
// (plan 5A, R4), on a disk that is made up. The files that v2's downloader
// really leaves are in `v2_downloads_real_test.dart`.

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('v2_arrivals_'));
  tearDown(() => root.deleteSync(recursive: true));

  final film = v2FilmPath('Sample Film');
  const cache = '/data/user/0/dev.spike.dl/cache';

  /// One that waits, with [more] of what the import kept of it in its link.
  V2Waiting waiting(
    Map<String, Object?> task, {
    bool hasFailed = false,
    Map<String, Object?> more = const {},
  }) => (
    taskId: task['taskId']! as String,
    link: DownloadLink({
      'v2': {'task': task, ...more},
    }),
    hasFailed: hasFailed,
  );

  /// What the look finds on [disk], where the package's own files are those of
  /// [folders], or none.
  List<V2Arrival> look(
    List<V2Waiting> waiting,
    FakeV2Disk disk, {
    List<V2Finished> finished = const [],
    V2DownloadFolders? folders,
  }) => v2ArrivalsAmong(
    waiting,
    files: V2DownloadFiles(folders ?? androidFolders(), disk: disk),
    finished: finished,
  );

  /// The folders of a phone whose preferences say how the tasks in [statuses]
  /// stand; what lies on [disk] is seen from there too.
  (V2DownloadFolders, FakeV2Disk) phoneThatSays(
    Map<String, (Map<String, Object?>, V2TaskStatus)> statuses,
    FakeV2Disk disk,
  ) {
    final folders = androidFolders(data: p.join(root.path, 'dev.spike.dl'));
    File(folders.preferences!)
      ..createSync(recursive: true)
      ..writeAsStringSync(
        v2Preferences(
          statuses: {
            for (final MapEntry(key: id, value: (task, status))
                in statuses.entries)
              id: v2StatusEntry(task, status),
          },
        ),
      );
    return (
      folders,
      FakeV2Disk(files: disk.files, folders: {kV2Folder, ...folders.parts}),
    );
  }

  test('one whose film is there, newer than its task and with no longer part, '
      'has arrived', () {
    final arrival = look([
      waiting(v2Task('a', path: film, started: 1000)),
    ], FakeV2Disk(files: {film: (300, 5000)})).single;
    expect((arrival.taskId, arrival.path), ('a', film));
    expect(arrival.file, DownloadFile(film));
    expect((arrival.bytes, arrival.writtenAtMs), (300, 5000));
    expect(arrival.writtenOver, isEmpty);
  });

  test(
    'one that is being copied into its place has not, until it is whole',
    () {
      final task = [waiting(v2Task('a', path: film))];
      final disk = FakeV2Disk(
        files: {film: (100, 5000), '$cache/${v2Part(1)}': (300, 4000)},
      );
      expect(look(task, disk), isEmpty);
      disk.files[film] = (300, 6000);
      expect(look(task, disk).single.bytes, 300);
      disk.files.remove('$cache/${v2Part(1)}');
      expect(look(task, disk).single.bytes, 300);
    },
  );

  test('a part counts for the download that has it by its link or by the '
      "downloader's entry, wherever it was moved to", () {
    const moved = '/data/user/0/dev.spike.dl/no_backup/v2_parts';
    final folders = V2DownloadFolders(
      support: '/data/user/0/dev.spike.dl/files',
      parts: const [cache],
      moved: moved,
      downloads: const [kV2Folder],
      operatingSystem: 'android',
    );
    final other = v2FilmPath('Other');
    final task = waiting(v2Task('a', path: film));
    final paused = waiting(
      v2Task('b', path: other),
      more: {'part': '$cache/${v2Part(1)}'},
    );
    final disk = FakeV2Disk(files: {film: (100, 5000)});
    List<String> arrived() => [
      for (final arrival in look([task, paused], disk, folders: folders))
        arrival.taskId,
    ];
    expect(arrived(), ['a'], reason: 'the folder needs not be there');
    for (final folder in [cache, moved]) {
      disk.files['$folder/${v2Part(1)}'] = (300, 4000);
      expect(arrived(), ['a'], reason: "it is the other one's");
      disk.files.remove('$folder/${v2Part(1)}');
      disk.files['$folder/${v2Part(2)}'] = (300, 4000);
      expect(arrived(), isEmpty, reason: 'nobody knows whose it is');
      disk.files.remove('$folder/${v2Part(2)}');
    }
    disk.asked.clear();
    arrived();
    expect(
      disk.asked.lastIndexOf(moved),
      greaterThan(disk.asked.lastIndexOf(cache)),
      reason: 'one that is being moved is seen at one of the two at least',
    );
  });

  test('a film that is older than its task, that a finished download has, or '
      'that nobody can look at, is no arrival', () {
    final task = [waiting(v2Task('a', path: film, started: 100000))];
    expect(look(task, FakeV2Disk(files: {film: (300, 5000)})), isEmpty);
    final there = FakeV2Disk(files: {film: (300, 200000)});
    expect(look(task, there), hasLength(1));
    expect(
      look(
        task,
        there,
        finished: [
          (taskId: 'b', file: DownloadFile(film.toLowerCase()), atMs: 200000),
        ],
      ),
      isEmpty,
      reason: 'one file, however its name is spelled',
    );
    expect(look(task, FakeV2Disk(folders: const {})), isEmpty);
  });

  // v2 kept only Latin letters, so all films of some languages have one place.
  test('of two that were to go to one place it is only the one of which it is '
      'certain: the downloader has finished it, or its size is right', () {
    final disk = FakeV2Disk(files: {film: (300, 5000)});
    final tasks = [
      v2Task('first', path: film, started: 1000),
      v2Task('second', path: film, started: 2000),
    ];
    final both = [for (final task in tasks) waiting(task)];
    expect(look(both, disk), isEmpty, reason: 'nobody can say whose it is');
    for (final task in tasks) {
      final id = task['taskId']! as String;
      final (folders, seen) = phoneThatSays({
        id: (task, V2TaskStatus.complete),
      }, disk);
      expect(look(both, seen, folders: folders).single.taskId, id);
      final sized = [
        for (final other in tasks)
          waiting(other, more: {'size': other == task ? 300 : 900}),
      ];
      expect(look(sized, disk).single.taskId, id);
    }
    // One that failed there speaks against the other's just as much.
    expect(
      look([waiting(tasks.first, hasFailed: true), both.last], disk),
      isEmpty,
    );
    final (folders, seen) = phoneThatSays({
      for (final task in tasks)
        task['taskId']! as String: (task, V2TaskStatus.complete),
    }, disk);
    expect(look(both, seen, folders: folders).single.taskId, 'second');
  });

  test("at the place of a finished one it is that one's film, until the "
      'downloader has finished another and the file is newer', () {
    final task = v2Task('a', path: film, started: 1000);
    V2Finished done(int? atMs) =>
        (taskId: 'b', file: DownloadFile(film), atMs: atMs);
    final disk = FakeV2Disk(files: {film: (300, 9000)});
    final (folders, seen) = phoneThatSays({
      'a': (task, V2TaskStatus.complete),
    }, disk);
    const other = (taskId: 'c', file: DownloadFile('/c'), atMs: 1);
    final arrival = look(
      [waiting(task)],
      seen,
      folders: folders,
      finished: [done(5000), other],
    ).single;
    expect(arrival.taskId, 'a');
    expect(arrival.writtenOver, ['b']);
    for (final atMs in [9000, 7000, null]) {
      expect(
        look([waiting(task)], seen, folders: folders, finished: [done(atMs)]),
        isEmpty,
        reason: '$atMs',
      );
    }
    expect(
      look([waiting(task)], disk, finished: [done(5000)]),
      isEmpty,
      reason: 'nothing says that it is that film',
    );
  });

  test('a file that the import saw there, and that was no whole film, never '
      'becomes one, and a later one does', () {
    // Half a film, whose part the system has cleared away since.
    final disk = FakeV2Disk(files: {film: (100, 5000)});
    final task = v2Task('a', path: film);
    expect(look([waiting(task)], disk), hasLength(1));
    final seen = [
      waiting(task, more: {'other': 5000}),
    ];
    expect(look(seen, disk), isEmpty);
    disk.files[film] = (300, 9000);
    expect(look(seen, disk).single.bytes, 300);
    // With the size known, that decides.
    final sized = [
      waiting(task, more: {'other': 9000, 'size': 300}),
    ];
    expect(look(sized, disk), hasLength(1));
    disk.files[film] = (299, 9500);
    expect(look(sized, disk), isEmpty);
  });

  test('one that had failed has arrived only when the downloader says so', () {
    final task = v2Task('a', path: film);
    final disk = FakeV2Disk(files: {film: (300, 5000)});
    final failed = [waiting(task, hasFailed: true)];
    expect(look(failed, disk), isEmpty);
    final (folders, seen) = phoneThatSays({
      'a': (task, V2TaskStatus.complete),
    }, disk);
    expect(look(failed, seen, folders: folders), hasLength(1));
  });

  test('nor has one that is to go on after a try that failed, by its link or '
      'by its task', () {
    final disk = FakeV2Disk(files: {film: (300, 5000)});
    final first = v2Task('a', path: film, triesLeft: 3);
    final later = v2Task('a', path: film, tries: 3, triesLeft: 2);
    expect(look([waiting(first)], disk), hasLength(1));
    expect(
      look([
        waiting(first, more: {'failed': true}),
      ], disk),
      isEmpty,
    );
    expect(look([waiting(later)], disk), isEmpty);
  });

  test('nothing changes while the downloader writes what it knows', () {
    final folders = androidFolders(data: p.join(root.path, 'dev.spike.dl'));
    final whole = v2Preferences(
      running: {'b': v2Task('b', path: v2FilmPath('Other'))},
    );
    final preferences = File(folders.preferences!)..createSync(recursive: true);
    final task = [waiting(v2Task('a', path: film))];
    final disk = FakeV2Disk(
      files: {film: (300, 5000)},
      folders: {kV2Folder, ...folders.parts},
    );
    for (final length in [0, whole.length ~/ 3, whole.length - 10]) {
      preferences.writeAsStringSync(whole.substring(0, length));
      expect(look(task, disk, folders: folders), isEmpty, reason: '$length');
    }
    preferences.writeAsStringSync(whole);
    expect(look(task, disk, folders: folders), hasLength(1));
  });

  test('on iOS a film that is there is whole, in the container of today', () {
    const before = '/var/mobile/Containers/Data/Application/OLD/Documents';
    const today = '/var/mobile/Containers/Data/Application/NEW/Documents';
    const inside = 'Skystream/Sample Film/Sample Film.mp4';
    final folders = V2DownloadFolders(
      support: '/var/mobile/Containers/Data/Application/NEW/Library',
      downloads: const [today],
      documents: today,
      operatingSystem: 'ios',
    );
    final arrival = look(
      [waiting(v2Task('a', path: '$before/$inside'))],
      FakeV2Disk(
        files: {'$today/$inside': (300, 5000)},
        folders: const {today},
        ignoreCase: false,
      ),
      folders: folders,
    ).single;
    expect(arrival.path, '$today/$inside');
    expect(
      arrival.file,
      const DownloadFile(inside, root: DownloadRoot.documents),
    );
  });

  test('without a task that can be read nothing is asked', () {
    final disk = FakeV2Disk(files: {film: (300, 5000)});
    expect(look(const [], disk), isEmpty);
    expect(
      look([
        for (final link in [
          {'v2': 'no task'},
          {
            'v2': {'task': 7},
          },
          {
            'v2': {'task': v2Task('another', path: film)},
          },
          {'url': 'https://films.example/a'},
        ])
          (taskId: 'a', link: DownloadLink(link), hasFailed: false),
      ], disk),
      isEmpty,
    );
    expect(disk.asked, isEmpty);
  });
}
