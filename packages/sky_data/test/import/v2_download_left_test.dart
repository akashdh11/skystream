import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart';

import '../support/v2_downloads.dart';

// What lies on the disk of v2's unfinished downloads when v3 goes on with them
// (plan 5B, R19), on a disk that is made up. What isn't found here is loaded a
// second time, and what is found wrongly becomes part of a film.

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('v2_left_'));
  tearDown(() => root.deleteSync(recursive: true));

  final film = v2FilmPath('Sample Film');
  const cache = '/data/user/0/dev.spike.dl/cache';
  const moved = '/data/user/0/dev.spike.dl/no_backup/v2_parts';
  const part = '$cache/com.bbflight.background_downloader1';

  V2Waiting waiting(
    Map<String, Object?> task, {
    Map<String, Object?> more = const {},
  }) => (
    taskId: task['taskId']! as String,
    link: DownloadLink({
      'v2': {'task': task, ...more},
    }),
    hasFailed: false,
  );

  V2DownloadFolders phone({String? moved}) => V2DownloadFolders(
    support: '/data/user/0/dev.spike.dl/files',
    parts: const [cache],
    moved: moved,
    downloads: const [kV2Folder],
    operatingSystem: 'android',
  );

  V2Left left(
    V2Waiting one,
    Map<String, (int, int)> files, {
    List<V2Finished> finished = const [],
    V2DownloadFolders? folders,
  }) => v2LeftOf(
    [one],
    files: V2DownloadFiles(folders ?? phone(), disk: FakeV2Disk(files: files)),
    finished: finished,
  ).single;

  test('a paused one has the part that its downloader named', () {
    final found = left(
      waiting(v2Task('a', path: film), more: {'part': part, 'size': 900}),
      {part: (300, 4000)},
    );
    expect((found.own, found.ownBytes, found.size), (part, 300, 900));
    expect(found.maybe, isNull);
    expect(found.begun.taskId, 'a');
  });

  test('a part that was moved is found at its new place, by its name', () {
    final name = p.posix.basename(part);
    final found = left(waiting(v2Task('a', path: film), more: {'part': part}), {
      '$moved/$name': (300, 4000),
    }, folders: phone(moved: moved));
    expect((found.own, found.ownBytes), ('$moved/$name', 300));
  });

  test('without its part, or with an empty one, it has none', () {
    final task = v2Task('a', path: film);
    for (final (more, files) in [
      (const <String, Object?>{}, const <String, (int, int)>{}),
      ({'part': part}, const <String, (int, int)>{}),
      ({'part': part}, {part: (0, 4000)}),
    ]) {
      final found = left(waiting(task, more: more), files);
      expect((found.own, found.ownBytes, found.maybe), (null, 0, null));
    }
  });

  test('a file at its place counts when it is longer than the part, and was '
      'written since the task was made', () {
    final task = v2Task('a', path: film, started: 100000);
    V2Left with_(int length, int at) => left(
      waiting(task, more: {'part': part}),
      {part: (300, 104000), film: (length, at)},
    );
    expect(with_(800, 105000).maybe, film);
    // The part stays in the first place all the same: that one is surely its.
    expect(with_(800, 105000).own, part);
    expect(with_(300, 105000).maybe, isNull);
    expect(with_(800, 90000).maybe, isNull, reason: 'it was there before');
    expect(with_(800, 100000 - 2000).maybe, film);
  });

  test(
    "a finished download's film at the same place is never its beginning",
    () {
      // v2 gave one name to every title without a Latin letter.
      final found = left(
        waiting(v2Task('a', path: film)),
        {film: (800, 5000)},
        finished: [(taskId: 'b', file: DownloadFile(film), atMs: 5000)],
      );
      expect((found.own, found.maybe), (null, null));
    },
  );

  test('one that was fetched in several parts begins anew', () {
    final found = left(
      waiting(v2Task('a', path: film, parts: 4), more: {'part': part}),
      {part: (300, 4000), film: (800, 5000)},
    );
    expect((found.own, found.ownBytes, found.maybe), (null, 0, null));
    expect(found.begun.isInParts, isTrue);
  });

  test('one that v2 went on with after the import has the longer part', () {
    final folders = androidFolders(data: p.join(root.path, 'dev.spike.dl'));
    final later = '$cache/${v2Part(2)}';
    final task = v2Task('a', path: film);
    File(folders.preferences!)
      ..createSync(recursive: true)
      ..writeAsStringSync(
        v2Preferences(resumes: {'a': v2ResumeEntry(task, data: later)}),
      );
    final one = waiting(task, more: {'part': part});
    final both = left(one, {
      part: (300, 4000),
      later: (500, 5000),
    }, folders: folders);
    expect((both.own, both.ownBytes), (later, 500));
    final first = left(one, {
      part: (300, 4000),
      later: (100, 5000),
    }, folders: folders);
    expect((first.own, first.ownBytes), (part, 300));
  });

  test('a row that v2 never had a task for isn\'t among them', () {
    final found = v2LeftOf(
      [
        (
          taskId: 'a',
          link: DownloadLink(const {'address': 'https://films.example/a'}),
          hasFailed: false,
        ),
        waiting(v2Task('b', path: film)),
      ],
      files: V2DownloadFiles(phone(), disk: FakeV2Disk()),
      finished: const [],
    );
    expect([for (final one in found) one.begun.taskId], ['b']);
    expect(
      v2LeftOf(
        const [],
        files: V2DownloadFiles(phone(), disk: FakeV2Disk()),
        finished: const [],
      ),
      isEmpty,
    );
  });
}
