import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skystream/common/storage/earlier_temp_files.dart';

void main() {
  late Directory temp;
  final start = DateTime(2026, 12, 22, 12);

  setUp(() {
    temp = Directory.systemTemp.createTempSync('sky_earlier_temp_');
    addTearDown(() => temp.deleteSync(recursive: true));
  });

  File write(String name, {required DateTime changed, int bytes = 10}) =>
      File(p.join(temp.path, name))
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(List.filled(bytes, 0))
        ..setLastModifiedSync(changed);

  Set<String> left() => {
    for (final entry in temp.listSync(recursive: true))
      if (entry is File) p.relative(entry.path, from: temp.path),
  };

  final before = start.subtract(const Duration(days: 3));
  final since = start.add(const Duration(minutes: 5));

  EarlierTempFiles files() =>
      EarlierTempFiles(folder: () async => temp, startedAt: start);

  test('it counts and deletes the app\'s own files of earlier runs, by name, '
      'and nothing else in the folder', () async {
    write('temp_sub_1734000000000', changed: before);
    write('temp_sub_1734000000001.srt', changed: before);
    write('sub_1734000000002_Film.S01E02.srt', changed: before);
    write('temp_1734000000003.sky', changed: before); // v2's
    const others = {
      // This run's: the player may still read them.
      'temp_sub_1766400000000.srt',
      'sub_1766400000001_Film.srt',
      // Other owners' files, in the same folder on a phone.
      'libCachedImageData/a.jpg',
      'torrent_tmp/config.db',
      'loader/run/part',
      'WebView/Default/Cookies',
      'com.bbflight.background_downloader123',
      'subtitle.srt',
      'sub_folder/sub_1734000000002_x.srt',
      'temp_1734000000003.apk',
      'my_temp_sub_1.srt',
    };
    for (final name in others) {
      write(name, changed: name.contains('_17664000') ? since : before);
    }

    expect(await files().bytes(), 40);
    await files().clear();
    expect(left(), others);
    expect(await files().bytes(), 0);
    await files().clear();
    expect(left(), others);
  });

  test(
    'a folder called like one of its files stays, and so does a link',
    () async {
      Directory(p.join(temp.path, 'temp_sub_5')).createSync();
      final outside = write('outside.txt', changed: before);
      Link(p.join(temp.path, 'temp_sub_6')).createSync(outside.path);
      await files().clear();
      expect(outside.existsSync(), isTrue);
      expect(Directory(p.join(temp.path, 'temp_sub_5')).existsSync(), isTrue);
    },
    skip: Platform.isWindows,
  );

  test("folders of earlier runs go with all that is in them: the player's own "
      'subtitles, and the report that was shared last', () async {
    void date(String folder, DateTime changed) => Process.runSync('touch', [
      '-t',
      changed
          .toIso8601String()
          .substring(0, 16)
          .replaceAll(RegExp('[-T:]'), ''),
      p.join(temp.path, folder),
    ]);
    const gone = [
      'subtitles-aB3',
      'shared-report',
      'share_plus',
      'user-file-aB3',
    ];
    const stay = ['subtitles', 'loader', 'my-shared-report', 'user-file'];
    for (final folder in [...gone, ...stay]) {
      write('$folder/one.srt', changed: before);
      write('$folder/more/two.srt', changed: before);
      date('$folder/more', before);
      date(folder, before);
    }
    // Something of this run in one, and one that this run has made.
    write('subtitles-new/one.srt', changed: before);
    write('subtitles-used/one.srt', changed: since);
    date('subtitles-new', since);
    date('subtitles-used', before);

    expect(await files().bytes(), 80);
    await files().clear();
    expect(
      {for (final entry in temp.listSync()) p.basename(entry.path)},
      {...stay, 'subtitles-new', 'subtitles-used'},
    );
  }, skip: Platform.isWindows);

  test('a missing folder has none', () async {
    final none = EarlierTempFiles(
      folder: () async => Directory(p.join(temp.path, 'none')),
      startedAt: start,
    );
    expect(await none.bytes(), 0);
    await none.clear();
  });

  test('what cannot be deleted is told', () async {
    write('temp_sub_1.srt', changed: before);
    Process.runSync('chmod', ['500', temp.path]);
    addTearDown(() => Process.runSync('chmod', ['700', temp.path]));
    await expectLater(files().clear(), throwsA(isA<FileSystemException>()));
    expect(left(), {'temp_sub_1.srt'});
  }, skip: Platform.isWindows);

  test('the start of the run is the time of its making', () {
    final now = DateTime.now();
    final made = EarlierTempFiles(folder: () async => temp).startedAt;
    expect(made.difference(now).inMinutes, 0);
  });
}
