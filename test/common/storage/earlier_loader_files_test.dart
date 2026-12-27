import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/common/storage/earlier_loader_files.dart';

void main() {
  late Directory cache;

  setUp(() {
    cache = Directory.systemTemp.createTempSync('sky_earlier_loader_');
    addTearDown(() => cache.deleteSync(recursive: true));
  });

  File write(String name, {int bytes = 10}) => File(p.join(cache.path, name))
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(List.filled(bytes, 0));

  /// Everything in the cache folder: files, folders and links.
  Set<String> left() => {
    for (final entry in cache.listSync(recursive: true, followLinks: false))
      p.posix.joinAll(p.split(p.relative(entry.path, from: cache.path))),
  };

  // A new one each time, as each start of the app makes one.
  EarlierLoaderFiles files() =>
      EarlierLoaderFiles(cacheFolder: () async => cache);

  /// Takes the write bit from the folder [name]: nothing in it can be deleted.
  void hold(String name) =>
      Process.runSync('chmod', ['500', p.join(cache.path, name)]);
  void release(String name) =>
      Process.runSync('chmod', ['700', p.join(cache.path, name)]);

  const run = 'loader/store/0123456789abcdef';
  const other = 'loader/store/fedcba9876543210';

  test('a run with its pieces and its lock file is counted and goes, and '
      'nothing beside the folder does', () async {
    write('$run/film/0', bytes: 1000);
    write('$run/film/1', bytes: 200);
    write('$run.lock', bytes: 0);
    write('$other.lock', bytes: 3);
    const beside = {
      'loader.txt',
      'loaders',
      'loaders/a',
      'my-loader',
      'my-loader/a',
      'film.part',
      'torrent_tmp',
      'torrent_tmp/config.db',
      'torrent_tmp/loader',
      'torrent_tmp/loader/a',
    };
    for (final name in beside) {
      if (!beside.any((other) => p.posix.isWithin(name, other))) write(name);
    }

    expect(await files().bytes(), 1203);
    await files().clear();
    expect(left(), beside);
    expect(await files().bytes(), 0);
  });

  test('an empty folder goes too', () async {
    Directory(p.join(cache.path, 'loader')).createSync();
    expect(await files().bytes(), 0);
    await files().clear();
    expect(left(), isEmpty);
  });

  test('without the folder nothing is done, and nothing is made', () async {
    write('film.part');
    final none = EarlierLoaderFiles(
      cacheFolder: () async => Directory(p.join(cache.path, 'none')),
    );
    for (final each in [files(), none]) {
      expect(await each.bytes(), 0);
      await each.clear();
    }
    expect(left(), {'film.part'});
  });

  test('each start deletes what is there then', () async {
    for (var start = 0; start < 2; start++) {
      write('$run/film/$start');
      await files().clear();
      expect(left(), isEmpty, reason: 'start $start');
    }
  });

  test('what cannot go stays, with an error that names no path, the rest goes, '
      'and the next start takes it', () async {
    write('$run/held/lock', bytes: 7);
    write('$run/film/0', bytes: 1000);
    write('$other/film/0', bytes: 1000);
    write('$other.lock', bytes: 3);
    hold('$run/held');
    addTearDown(() {
      if (Directory(p.join(cache.path, run, 'held')).existsSync()) {
        release('$run/held');
      }
    });

    await expectLater(
      files().clear(),
      throwsA(
        isA<FileSystemException>()
            .having(
              (error) => error.message,
              'message',
              '1 could not be deleted',
            )
            .having((error) => error.path, 'path', ''),
      ),
    );
    expect(left(), {
      'loader',
      'loader/store',
      run,
      '$run/held',
      '$run/held/lock',
    });
    expect(await files().bytes(), 7);

    release('$run/held');
    await files().clear();
    expect(left(), isEmpty);
  }, skip: Platform.isWindows);

  test('a file of that name goes', () async {
    write('loader', bytes: 5);
    expect(await files().bytes(), 5);
    await files().clear();
    expect(left(), isEmpty);
  });

  test('a link goes as a link: in the place of the folder, inside it, and one '
      'that leads nowhere', () async {
    write('others/film');
    void link(String name, String target) =>
        Link(p.join(cache.path, name)).createSync(p.join(cache.path, target));

    link('loader', 'others');
    expect(await files().bytes(), 0);
    await files().clear();
    expect(left(), {'others', 'others/film'});

    write('$run/film/0');
    link('$run/folder', 'others');
    link('$run/file', 'others/film');
    expect(await files().bytes(), 10);
    await files().clear();
    expect(left(), {'others', 'others/film'});

    link('loader', 'gone');
    await files().clear();
    expect(left(), {'others', 'others/film'});
  }, skip: Platform.isWindows);
}
