// Plan 5B, 5B-R19 and R20: what v2 had begun to download changes hands. On the
// real disk, with the store over a database in memory and a stand-in for v2's
// downloader. A person has waited hours for these bytes, so what a kill leaves at
// the worst moments has a test of its own.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate' show ReceivePort;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show DownloadPhase, DownloadProblem, Episode, MultimediaItem;
import 'package:sky_data/sky_data.dart'
    show
        DownloadFile,
        DownloadKey,
        DownloadLink,
        DownloadRecord,
        DownloadRow,
        V2DownloadFolders;
import 'package:sky_downloads/testing.dart' show SeedFilm;
import 'package:skystream/common/downloads/download_link.dart';
import 'package:skystream/common/downloads/download_places.dart';
import 'package:skystream/common/downloads/film_head.dart';
import 'package:skystream/common/downloads/take_over.dart';
import 'package:skystream/common/downloads/v2_parts.dart';
import 'package:skystream/common/downloads/v2_tasks.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;

import 'support/download_bench.dart' show BenchSites;
import 'support/saved_device.dart';

/// When the tasks of these tests were made.
final _began = DateTime.utc(2026, 12, 1);
const _package = 'com.bbflight.background_downloader';

/// A phone that v2 was used on, or a computer.
class _Phone {
  _Phone({this.system = 'android'});

  final String system;
  final device = SavedDevice();
  final sites = BenchSites();

  /// What each start of the app has asked v2's downloader to end.
  final ended = <String>[];

  /// What the downloader does when it is asked for one.
  Future<bool> Function(String id) onEnd = (_) async => true;

  bool importIsDone = true;

  /// How often a look has begun with the question whether it is.
  int looks = 0;
  bool isAllRead = true;
  DateTime? installedAt = DateTime.utc(2026);

  /// Those that were told to be ours, look by look.
  final taken = <Set<String>>[];

  /// Finds a place for a film, or doesn't, as when the app is killed there.
  DownloadPlaces places = DownloadPlaces();

  late final String data = p.join(device.root.path, 'data');
  late final String support = p.join(data, 'files');
  late final String cache = p.join(data, 'cache');
  late final String moved = p.join(data, 'no_backup', 'v2_parts');

  late final V2DownloadFolders folders = V2DownloadFolders(
    support: support,
    parts: [cache, if (system == 'android') support],
    moved: system == 'android' ? moved : null,
    downloads: [device.usual],
    operatingSystem: system,
  );

  late final parts = V2Parts(folder: moved, wait: Duration.zero);

  V2Tasks tasks() => V2Tasks(
    importIsDone: () => importIsDone,
    support: () => Directory(support),
    system: 'linux',
    end: (id) {
      ended.add(id);
      return onEnd(id);
    },
  );

  /// The take-over of one start of the app.
  V2TakeOver start({
    Duration stillFor = const Duration(milliseconds: 20),
    Duration mostWait = const Duration(seconds: 20),
  }) => V2TakeOver(
    store: device.store,
    tasks: tasks(),
    parts: parts,
    places: places,
    sites: sites,
    importIsDone: () {
      looks++;
      return importIsDone;
    },
    isAllRead: () async => isAllRead,
    folders: () async => folders,
    saved: device.files.folders,
    installedAt: () async => installedAt,
    onTaken: taken.add,
    stillFor: stillFor,
    mostWait: mostWait,
    pause: const Duration(milliseconds: 5),
  );

  Future<void> look([V2TakeOver? takeOver]) async {
    final one = (takeOver ?? start())..look();
    await one.over;
  }

  /// One of v2's downloads called [id], of the film [title], as the import has
  /// left it. [part] is the name of its part by what the downloader has written
  /// down, and [place] the file it was to go to.
  Future<void> begun(
    String id, {
    DownloadPhase phase = DownloadPhase.queued,
    String title = 'Sample Film',
    String? part,
    String? place,
    int parts = 1,
    Map<String, String> headers = const {'Referer': 'https://films.example/'},
    DateTime? at,
    Map<String, Object?> more = const {},
  }) async {
    final path = p.join(
      device.usual,
      'Skystream',
      place ?? '$title/$title.mp4',
    );
    final task = {
      'taskId': id,
      'url': 'https://cdn.films.example/$id',
      'headers': headers,
      'filename': p.basename(path),
      'directory': p.dirname(path).substring(1),
      'baseDirectory': 4,
      'creationTime': (at ?? _began).millisecondsSinceEpoch,
      if (parts > 1) 'chunks': parts,
    };
    for (final folder in [
      'backgroundDownloaderTaskRecords',
      if (part != null) 'backgroundDownloaderPausedTasks',
    ]) {
      File(p.join(support, folder, id))
        ..createSync(recursive: true)
        ..writeAsStringSync(jsonEncode({...task, 'status': 1}));
    }
    final v2 = {
      'task': task,
      if (part != null) 'part': p.join(cache, part),
      ...more,
    };
    await device.store.save(
      DownloadRecord.of(
        taskId: id,
        item: MultimediaItem(
          title: title,
          url: 'https://films.example/watch/$id',
          posterUrl: '',
        ),
        createdAtMs: (at ?? _began).millisecondsSinceEpoch,
        phase: phase,
        problem: phase == DownloadPhase.failed ? DownloadProblem.other : null,
        file: DownloadFile(path),
        link: DownloadLink({'v2': v2}),
      ),
    );
  }

  /// A file of the package's own, in [folder] or the cache.
  File leave(String name, List<int> bytes, {String? folder}) =>
      File(p.join(folder ?? cache, name))
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);

  Future<DownloadRecord> row(String id) async =>
      (await device.store.record(id))!;

  /// Brings the part of [id] to where the engine wants it, and answers what lies
  /// there then. The site says what [film] begins with.
  Future<Uint8List?> bring(String id, SeedFilm film) async {
    final below = p.join(device.usual, 'Skystream');
    Directory(below).createSync(recursive: true);
    final to = p.join(below, '.parts', 'app-1', '$id.part');
    final there = await parts.bring(
      id,
      to: to,
      below: below,
      free: () async => null,
      head: () async => HeadIs(film.bytes(0, V2Parts.headBytes)),
      isWanted: () => true,
      onLater: () async {},
      makeWay: () => fail('nothing is in the way'),
    );
    final file = File(to);
    expect(there, file.existsSync() ? file.lengthSync() : 0);
    return file.existsSync() ? file.readAsBytesSync() : null;
  }

  /// What is left of the package's own files, and of the parts.
  List<String> left() => [
    for (final entity in Directory(data).listSync(recursive: true))
      if (entity is File)
        if (p.split(entity.path) case final names
            when names.any((it) => it.startsWith('backgroundDownloader')) ||
                p.basename(entity.path).startsWith(_package))
          p.relative(entity.path, from: data),
  ]..sort();
}

void main() {
  final film = SeedFilm(1, 300000);
  final other = SeedFilm(2, 300000);
  Uint8List begins(SeedFilm film, int bytes) =>
      Uint8List.fromList(film.bytes(0, bytes));

  test(
    'a paused one: its part is safe, its row has our link, its own place and '
    'how far it is, and nothing of the package is left',
    () async {
      final phone = _Phone();
      phone.sites.cookies['cdn.films.example'] = {'check': 'made-up'};
      phone.leave('$_package-7', begins(film, 200000));
      await phone.begun(
        '71',
        phase: DownloadPhase.paused,
        part: '$_package-7',
        headers: {'Cookie': 'login=made-up; check=old'},
        more: {'size': film.size},
      );
      phone.onEnd = (id) async {
        expect(phone.left(), contains('no_backup/v2_parts/$_package-7'));
        return true;
      };
      await phone.look();

      final row = await phone.row('71');
      expect(phone.ended, ['71']);
      expect(phone.taken, [
        {'71'},
      ]);
      expect((row.phase, row.problem), (DownloadPhase.paused, null));
      expect((row.totalBytes, row.receivedBytes), (film.size, 200000));
      final link = SavedLink.read(row.link)!;
      expect('${link.address}', 'https://cdn.films.example/71');
      expect(link.site, 'films.example');
      expect(link.headers, {'Cookie': 'login=made-up'});
      expect(
        row.file?.path,
        p.join(phone.device.usual, 'Skystream', 'Sample Film', 'Sample Film'),
      );
      expect(phone.left(), ['no_backup/v2_parts/$_package-7']);
      expect(await phone.bring('71', film), begins(film, 200000));
    },
  );

  test('the one that ran has no name for its part: the first bytes of the film '
      'find the longest', () async {
    final phone = _Phone();
    phone
      ..leave('$_package-1', begins(film, 100000))
      ..leave('$_package-2', begins(film, 250000), folder: phone.support)
      ..leave('$_package-3', begins(other, 280000));
    await phone.begun('71');
    await phone.look();
    expect((await phone.row('71')).phase, DownloadPhase.queued);
    expect((await phone.row('71')).receivedBytes, isNull);
    expect(phone.left(), hasLength(3), reason: 'one of them is its own');
    expect(await phone.bring('71', film), begins(film, 250000));

    // The next look finds nobody who looks for one.
    await phone.look();
    expect(phone.left(), isEmpty);
  });

  test('with no part that nobody has named, no site is asked', () async {
    final phone = _Phone()..leave('$_package-7', begins(film, 200000));
    await phone.begun('71', part: '$_package-7');
    await phone.begun('72', title: 'Other');
    await phone.look();
    final bytes = await phone.parts.bring(
      '72',
      to: p.join(phone.device.usual, 'x.part'),
      below: phone.device.usual,
      free: () async => null,
      head: () => fail('asked'),
      isWanted: () => true,
      onLater: () async {},
      makeWay: () => fail('nothing is in the way'),
    );
    expect(bytes, 0);
  });

  group('a kill', () {
    test(
      'between the end of the tasks and the rows: the next start knows every '
      'part, and nobody is taken for a backup',
      () async {
        final phone = _Phone();
        final films = {
          for (var i = 0; i < 3; i++) '7$i': SeedFilm(10 + i, 300000),
        };
        for (final MapEntry(key: id, value: film) in films.entries) {
          phone.leave('$_package-$id', begins(film, 200000));
          await phone.begun(id, title: 'Film $id', part: '$_package-$id');
        }
        // The package deletes what a cancelled one has written down.
        phone
          ..onEnd = (id) async {
            File(p.join(phone.support, 'backgroundDownloaderPausedTasks', id))
                .deleteSync();
            return true;
          }
          ..places = _Killed(1);
        await phone.look();
        expect(await phone.device.store.waitingForV2(), hasLength(2));

        phone
          ..onEnd = ((_) async => false)
          ..places = DownloadPlaces();
        await phone.look();
        expect(phone.taken.last, hasLength(2));
        for (final MapEntry(key: id, value: film) in films.entries) {
          final row = await phone.row(id);
          expect(row.phase, DownloadPhase.queued);
          expect(row.receivedBytes, 200000);
          expect(await phone.bring(id, film), begins(film, 200000), reason: id);
        }
        expect(phone.left(), isEmpty);
      },
    );

    test('behind the last row: the next start takes away what the package has '
        'left', () async {
      final phone = _Phone();
      await phone.begun('71');
      await phone.look();
      phone.leave(
        'metaData',
        const [],
        folder: p.join(phone.support, 'backgroundDownloaderDatabase'),
      );
      expect(phone.left(), isNotEmpty);
      await phone.look();
      expect(phone.left(), isEmpty);
    });
  });

  test(
    'a film that has come meanwhile is finished, and its part goes',
    () async {
      final phone = _Phone();
      phone.leave('$_package-7', begins(film, 200000));
      await phone.begun('71', part: '$_package-7', more: {'size': film.size});
      await phone.begun('72', title: 'Other');
      final place = phone.device.put(
        'Skystream/Sample Film/Sample Film.mp4',
        bytes: film.size,
      );
      await phone.look();
      final row = await phone.row('71');
      expect(
        (row.phase, row.file, row.link),
        (DownloadPhase.done, place, null),
      );
      expect(phone.taken, [
        {'72'},
      ]);
      expect(phone.left(), isEmpty);
    },
  );

  group('the record of a film that is there', () {
    /// Makes the record of [id] one that the package has written: with its kind.
    Map<String, Object?> asWritten(_Phone phone, String id, {int status = 1}) {
      final file = File(
        p.join(phone.support, 'backgroundDownloaderTaskRecords', id),
      );
      final json = {
        ...jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
        'taskType': 'DownloadTask',
        'status': status,
      };
      file.writeAsStringSync(jsonEncode(json));
      return json;
    }

    /// The names of the records, and that none has a link.
    List<String> records(_Phone phone) {
      final folder = Directory(
        p.join(phone.support, 'backgroundDownloaderTaskRecords'),
      );
      return [
        for (final file in folder.listSync().cast<File>())
          if (jsonDecode(file.readAsStringSync()) case {
            'status': 2,
            'progress': 1.0,
            'url': 'https://gone.invalid/',
          })
            p.basename(file.path)
          else
            '${p.basename(file.path)}, as it was',
      ]..sort();
    }

    test('stays as a complete one, also when it said that it runs, and the '
        'record of one that is ours now goes', () async {
      final phone = _Phone();
      await phone.begun('71', more: {'size': film.size});
      await phone.begun('72', title: 'Other');
      asWritten(phone, '71');
      asWritten(phone, '72');
      phone.device.put(
        'Skystream/Sample Film/Sample Film.mp4',
        bytes: film.size,
      );
      // The other one waits for another day, and with it the clean-up.
      phone.onEnd = (id) async =>
          id == '72' ? throw StateError('made up') : true;
      final takeOver = phone.start();
      await phone.look(takeOver);
      expect((await phone.row('71')).phase, DownloadPhase.done);
      expect(records(phone), ['71', '72, as it was']);

      phone.onEnd = (_) async => true;
      await phone.look(takeOver);
      expect(phone.taken.last, {'72'});
      expect(records(phone), ['71']);
      expect(await phone.tasks().hasLeftAnything(), isFalse);
    });

    test('stays too when our list knew of the film before', () async {
      final phone = _Phone();
      await phone.begun('71');
      await phone.begun('72', title: 'Other');
      asWritten(phone, '71');
      asWritten(phone, '72', status: 4);
      final row = await phone.row('71');
      for (final (id, phase) in [
        ('71', DownloadPhase.done),
        ('72', DownloadPhase.failed),
      ]) {
        await phone.device.store.save(
          DownloadRecord.of(
            taskId: id,
            item: row.title.toItem(),
            createdAtMs: row.createdAtMs,
            phase: phase,
            problem: phase == DownloadPhase.failed
                ? DownloadProblem.other
                : null,
            file: row.file,
          ),
        );
      }
      await phone.look();
      expect(phone.ended, isEmpty);
      expect(records(phone), ['71']);
    });
  });

  group('the file at its place', () {
    Future<_Phone> afterFullDisk(List<int> bytes) async {
      final phone = _Phone();
      await phone.begun('71', phase: DownloadPhase.failed);
      File((await phone.row('71')).file!.path)
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);
      await phone.look();
      return phone;
    }

    test('is the beginning of its film: that goes on', () async {
      final phone = await afterFullDisk(begins(film, 220000));
      final row = await phone.row('71');
      expect(
        (row.phase, row.problem),
        (DownloadPhase.failed, DownloadProblem.other),
        reason: 'only the person tries it again',
      );
      expect(row.file?.path, endsWith('Sample Film (2)'));
      expect(await phone.bring('71', film), begins(film, 220000));
      final place = File(
        p.join(phone.device.usual, 'Skystream/Sample Film/Sample Film.mp4'),
      );
      expect(place.existsSync(), isFalse);
      // The place is free now, and the next film of that name gets it. It stays,
      // whatever becomes of this one.
      place.writeAsBytesSync(begins(film, 220000));
      expect(await phone.bring('71', film), begins(film, 220000));
      await phone.parts.drop('71');
      expect(place.readAsBytesSync(), begins(film, 220000));
    });

    test("is somebody else's film: it stays as it is", () async {
      final phone = await afterFullDisk(begins(other, 220000));
      expect(await phone.bring('71', film), isNull);
      expect(
        File(
          p.join(phone.device.usual, 'Skystream/Sample Film/Sample Film.mp4'),
        ).readAsBytesSync(),
        begins(other, 220000),
      );
    });
  });

  test(
    'two that v2 gave one place, for want of a Latin letter, get one each',
    () async {
      final phone = _Phone();
      await phone.begun('71', title: 'तीन पत्ती', place: 'x/.mp4');
      await phone.begun('72', title: '東京物語', place: 'x/.mp4');
      await phone.look();
      final files = {
        for (final id in ['71', '72'])
          p.relative(
            (await phone.row(id)).file!.path,
            from: p.join(phone.device.usual, 'Skystream'),
          ),
      };
      expect(files, {'तीन पत्ती/तीन पत्ती', '東京物語/東京物語'});
    },
  );

  test('of a backup from another phone nothing starts by itself', () async {
    final phone = _Phone()..installedAt = _began.add(const Duration(days: 1));
    await phone.begun('71');
    await phone.begun('72', title: 'Failed', phase: DownloadPhase.failed);
    await phone.begun(
      '73',
      title: 'New',
      at: _began.add(const Duration(days: 2)),
    );
    await phone.look();
    expect((await phone.row('71')).phase, DownloadPhase.paused);
    expect((await phone.row('72')).phase, DownloadPhase.failed);
    expect((await phone.row('73')).phase, DownloadPhase.queued);
  });

  test('one that came in several parts starts over', () async {
    final phone = _Phone();
    phone.leave(
      '$_package.7',
      begins(film, 200000),
      folder: p.join(phone.data, 'app_flutter'),
    );
    await phone.begun('71', parts: 4);
    await phone.look();
    expect(phone.left(), isEmpty, reason: 'nobody looks for the pieces');
    expect(await phone.bring('71', film), isNull);
  });

  group('one that its downloader does not let go of', () {
    test(
      'stays as it is, with all that the package has, until the next look',
      () async {
        final phone = _Phone();
        await phone.begun('71');
        await phone.begun('72', title: 'Other');
        phone.leave('$_package-1', begins(film, 100000));
        phone.onEnd = (id) async =>
            id == '71' ? throw StateError('made up') : true;
        final takeOver = phone.start();
        await phone.look(takeOver);
        expect(phone.taken, [
          {'72'},
        ]);
        expect((await phone.row('71')).link!.holdsV2Task, isTrue);
        expect(phone.left(), [
          'files/backgroundDownloaderTaskRecords/71',
          'no_backup/v2_parts/$_package-1',
        ]);
        phone.onEnd = (_) async => true;
        await phone.look(takeOver);
        expect(phone.taken.last, {'71'});
        expect(await phone.bring('71', film), begins(film, 100000));
      },
    );

    test('writes on into the moved part: it is waited for', () async {
      final phone = _Phone();
      final part = phone.leave('$_package-1', begins(film, 50000));
      await phone.begun('71');
      final job = part.openSync(mode: FileMode.append);
      var written = 50000;
      final writing = Timer.periodic(const Duration(milliseconds: 20), (it) {
        if (written == 250000) return it.cancel();
        job.writeFromSync(film.bytes(written, written + 10000));
        written += 10000;
      });
      addTearDown(writing.cancel);
      await phone.look(
        phone.start(stillFor: const Duration(milliseconds: 300)),
      );
      job.closeSync();
      expect(written, 250000);
      expect(await phone.bring('71', film), begins(film, 250000));
    });

    test('never ends: nothing is taken over', () async {
      final phone = _Phone();
      final part = phone.leave('$_package-1', begins(film, 50000));
      await phone.begun('71');
      final job = part.openSync(mode: FileMode.append);
      final writing = Timer.periodic(
        const Duration(milliseconds: 5),
        (_) => job.writeByteSync(0),
      );
      await phone.look(
        phone.start(
          stillFor: const Duration(milliseconds: 200),
          mostWait: const Duration(milliseconds: 400),
        ),
      );
      writing.cancel();
      job.closeSync();
      expect(phone.taken, isEmpty);
      expect((await phone.row('71')).link!.holdsV2Task, isTrue);
      expect(phone.left(), hasLength(2));
    });
  });

  test(
    'one that is removed meanwhile is not taken over, and its part goes',
    () async {
      final phone = _Phone()..leave('$_package-7', begins(film, 200000));
      await phone.begun('71', part: '$_package-7');
      phone.onEnd = (id) async {
        await phone.device.store.markRemoving([id]);
        return true;
      };
      final takeOver = phone.start();
      await phone.look(takeOver);
      expect(phone.taken, isEmpty);
      expect(
        phone.left(),
        contains('files/backgroundDownloaderTaskRecords/71'),
        reason: 'its removal still needs the package',
      );
      await phone.device.store.removeAll(['71'], onlyMarked: true);
      await phone.look(takeOver);
      expect(phone.left(), isEmpty);
    },
  );

  group('nothing is touched', () {
    Future<void> expectUntouched(_Phone phone) async {
      phone.leave('$_package-7', begins(film, 1000));
      await phone.begun('71', part: '$_package-7');
      final before = phone.left();
      await phone.look();
      expect(phone.ended, isEmpty);
      expect(phone.taken, isEmpty);
      expect(phone.left(), before);
      expect((await phone.row('71')).link!.holdsV2Task, isTrue);
    }

    test('before the import is done', () async {
      await expectUntouched(_Phone()..importIsDone = false);
    });

    test('on iOS, where the package goes on', () async {
      await expectUntouched(_Phone(system: 'ios'));
    });
  });

  test('what the import could not read stays', () async {
    final phone = _Phone()..isAllRead = false;
    await phone.begun('71');
    phone.leave(
      '9',
      const [],
      folder: p.join(phone.support, 'backgroundDownloaderTaskRecords'),
    );
    await phone.look();
    expect(phone.taken, isNotEmpty);
    expect(phone.left(), ['files/backgroundDownloaderTaskRecords/9']);
  });

  test(
    'with nothing unfinished, the dead parts go with what its downloader has '
    'written down, once, and nobody looks there on the days after',
    () async {
      final phone = _Phone();
      phone
        ..leave('$_package-1', begins(film, 1000))
        ..leave('$_package-2', begins(film, 1000), folder: phone.support)
        ..leave(
          'metaData',
          const [],
          folder: p.join(phone.support, 'backgroundDownloaderDatabase'),
        );
      final others = [
        phone.leave('poster.jpg', [1]),
        phone.leave('notes.txt', [1], folder: phone.support),
      ];
      await phone.look();
      expect(phone.left(), isEmpty);
      expect(others.every((it) => it.existsSync()), isTrue);
      expect(Directory(phone.moved).existsSync(), isFalse);

      phone.leave('$_package-3', const [1]);
      await phone.look();
      expect(phone.left(), ['cache/$_package-3'], reason: 'nobody looked');
    },
  );

  for (final isNamed in [true, false]) {
    test('a part ${isNamed ? '' : 'without a name '}that cannot be moved keeps '
        'back its own download alone, and the log says so', () async {
      final phone = _Phone();
      phone
        ..leave('$_package-1', begins(film, 100000))
        ..leave('$_package-2', begins(other, 200000), folder: phone.support);
      await phone.begun(
        '71',
        phase: DownloadPhase.paused,
        part: isNamed ? '$_package-1' : null,
      );
      await phone.begun(
        '72',
        title: 'Other',
        phase: DownloadPhase.paused,
        part: '$_package-2',
        more: {'part': p.join(phone.support, '$_package-2')},
      );
      Process.runSync('chmod', ['555', phone.cache]);
      addTearDown(() => Process.runSync('chmod', ['755', phone.cache]));
      final from = talker.history.length;
      await phone.look();
      expect(phone.ended, ['72']);
      expect(phone.taken, [
        {'72'},
      ]);
      expect((await phone.row('71')).link!.holdsV2Task, isTrue);
      final lines = [
        for (final entry in talker.history.skip(from)) '${entry.message}',
      ];
      expect(lines, hasLength(1));
      expect(lines.single, contains('1 (refused)'));
      expect(lines.single.contains(_package), isFalse);

      Process.runSync('chmod', ['755', phone.cache]);
      await phone.look();
      expect(phone.taken.last, {'71'});
      expect(await phone.bring('71', film), begins(film, 100000));
    }, skip: Platform.isWindows ? 'It has no chmod.' : null);
  }

  test('a dead part that cannot be moved leaves the notes until the next '
      'look', () async {
    final phone = _Phone();
    phone
      ..leave('$_package-1', begins(film, 1000))
      ..leave(
        'metaData',
        const [],
        folder: p.join(phone.support, 'backgroundDownloaderDatabase'),
      );
    Process.runSync('chmod', ['555', phone.cache]);
    addTearDown(() => Process.runSync('chmod', ['755', phone.cache]));
    await phone.look();
    expect(phone.left(), hasLength(2));
    Process.runSync('chmod', ['755', phone.cache]);
    await phone.look();
    expect(phone.left(), isEmpty);
  }, skip: Platform.isWindows ? 'It has no chmod.' : null);

  test('on a desktop nothing has to be ended, and what other apps have in the '
      'temporary folder is not looked at', () async {
    final phone = _Phone(system: 'linux')
      ..leave('$_package-7', begins(film, 200000))
      ..leave('$_package-8', begins(film, 250000));
    await phone.begun('71', phase: DownloadPhase.paused, part: '$_package-7');
    await phone.begun('72');
    await phone.look();
    expect(phone.ended, isEmpty);
    expect(phone.left(), ['cache/$_package-7', 'cache/$_package-8']);
    expect(await phone.bring('71', film), begins(film, 200000));
    expect(await phone.bring('72', film), isNull);
    expect(phone.left(), ['cache/$_package-8']);
  });

  test(
    'whoever has nothing of v2 is asked once, and pays for nothing',
    () async {
      final phone = _Phone();
      Directory(phone.support).createSync(recursive: true);
      final takeOver = phone.start();
      await phone.look(takeOver);
      expect(phone.ended, isEmpty);
      expect(Directory(phone.moved).existsSync(), isFalse);
      expect(await phone.parts.has('71'), isFalse);
      await phone.look(takeOver);
      expect(phone.looks, 1);
    },
  );

  group('bringing a part', () {
    late _Phone phone;
    setUp(() async {
      phone = _Phone()..leave('$_package-1', begins(film, 200000));
      await phone.begun('71');
      await phone.look();
    });

    Future<int?> bring({
      required Future<FilmHead> Function() head,
      bool Function()? isWanted,
      void Function()? onLater,
    }) {
      // What a worker can't be sent: nothing that is given here goes there.
      final port = ReceivePort();
      addTearDown(port.close);
      return phone.parts.bring(
        '71',
        to: p.join(phone.device.usual, '.parts', 'a', '71.part'),
        below: phone.device.usual,
        free: () async => port.hashCode == 0 ? 0 : null,
        head: head,
        isWanted: isWanted ?? () => true,
        onLater: () async => onLater?.call(),
        makeWay: () => fail('nothing is in the way'),
      );
    }

    test('waits for a site that has no answer now', () async {
      var asked = 0, later = 0;
      final bytes = await bring(
        head: () async => ++asked < 3
            ? const HeadLater()
            : HeadIs(film.bytes(0, V2Parts.headBytes)),
        onLater: () => later++,
      );
      expect((bytes, asked, later), (200000, 3, 2));
    });

    test('stops when nobody wants it, and goes on later', () async {
      var asked = 0;
      expect(
        await bring(
          head: () async {
            asked++;
            return const HeadLater();
          },
          isWanted: () => asked < 2,
        ),
        isNull,
      );
      expect(await phone.bring('71', film), begins(film, 200000));
    });

    test('leaves it where it is when the site refuses: another link can still '
        'find it', () async {
      expect(await bring(head: () async => const HeadRefused()), 0);
      expect(await phone.bring('71', film), begins(film, 200000));
    });
  });
}

/// Finds places for the first [_left] films. Then the app is killed.
class _Killed extends DownloadPlaces {
  _Killed(this._left);

  int _left;

  @override
  Future<T> choose<T>({
    required MultimediaItem item,
    Episode? episode,
    required DownloadKey key,
    required String folder,
    required Future<List<DownloadRow>> Function() rows,
    required String? Function(DownloadFile file) pathOf,
    required Future<T> Function(String? place) use,
  }) => _left-- > 0
      ? super.choose(
          item: item,
          episode: episode,
          key: key,
          folder: folder,
          rows: rows,
          pathOf: pathOf,
          use: use,
        )
      : throw StateError('killed');
}
