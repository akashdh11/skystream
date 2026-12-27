// An Android phone's folders, on the disk of whoever runs this.
@Tags(['alone'])
@TestOn('!windows')
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart'
    show
        DownloadPhase,
        DownloadProblem,
        Episode,
        MultimediaContentType,
        MultimediaItem,
        downloadKeyOf;
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/import/v2_box_mappings.dart';
import 'package:sky_data/src/import/v2_download_join.dart';
import 'package:sky_test/sky_test.dart';

import '../support/hive_fixtures.dart';
import '../support/open_file.dart';
import '../support/v2_downloads.dart';

// The import's downloads step with the files of v2's package beside the box
// (5A-R5): real boxes, real record files and films on the real disk. What each
// state of a download becomes is in v2_download_join_test.dart.

/// What a test throws to stand for the system killing the app.
class _Kill implements Exception {
  const _Kill();
}

final Matcher _killed = throwsA(
  isA<V2ImportException>().having((e) => e.cause, 'cause', isA<_Kill>()),
);

class _NoSecrets implements SecureStore {
  const _NoSecrets();

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<void> delete(String key) async {}
}

/// A reader whose worker dies at the next [deaths] reads of the downloads box,
/// with an error that names what it read, and which can change what the mapping
/// made of it.
class _ScriptedReader extends V2BoxReader {
  _ScriptedReader(super.dir, {this.deaths = 0, this.change});

  int deaths;
  final DownloadsBox Function(DownloadsBox box)? change;

  /// The boxes read, in order.
  final List<V2Box> reads = [];

  @override
  Future<R> readWith<R>(
    V2Box box,
    R Function(V2BoxSnapshot snapshot) map,
  ) async {
    reads.add(box);
    if (box == V2Box.downloads && deaths > 0) {
      deaths--;
      throw RemoteError('Secret Film: the worker was killed', '');
    }
    final mapped = await super.readWith(box, map);
    final change = this.change;
    return change != null && mapped is DownloadsBox
        ? change(mapped) as R
        : mapped;
  }
}

/// Joins nothing, and says so as a fault nobody has thought of would.
V2Joined _broken({
  required List<V2DownloadTitle> titles,
  required Map<String, V2TaskRecord> records,
  required V2Look look,
}) => throw StateError('made-up=${titles.length}');

void main() {
  late Directory root;
  late AppDatabase db;
  late Preferences prefs;
  late List<String> logs;

  // Some of these import again, into a database of its own.
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  Future<Preferences> newPreferences() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    return Preferences.open();
  }

  /// v3 as it is right after it was installed.
  Future<void> install() async {
    db = AppDatabase.memory();
    addTearDown(db.close);
    prefs = await newPreferences();
  }

  setUp(() async {
    root = Directory.systemTemp.createTempSync('v2_downloads_');
    addTearDown(() => root.deleteSync(recursive: true));
    await install();
    logs = [];
    Directory(p.join(root.path, 'Download')).createSync();
    for (final folder in ['files', 'cache']) {
      Directory(p.join(root.path, 'dev.spike.dl', folder))
          .createSync(recursive: true);
    }
  });

  V2DownloadFolders folders() => androidFolders(
    data: p.join(root.path, 'dev.spike.dl'),
    downloads: [p.join(root.path, 'Download')],
  );
  Directory support() => Directory(folders().support);
  String pathOf(String film) =>
      p.join(root.path, 'Download', 'Skystream', film, '$film.mkv');

  Future<void> writeBox(Map<String, Object?> entries) =>
      writeHiveBox(support(), 'download_metadata_box', entries);

  V2Importer importer({
    Future<V2DownloadFolders> Function()? ask,
    bool asks = true,
    V2BoxReader? reader,
    AppDatabase? database,
    Preferences? preferences,
    void Function(ImportStep step)? beforeParse,
    void Function(ImportStep step, int written)? afterBatch,
    void Function()? pause,
    int? patience,
  }) => V2Importer(
    db: database ?? db,
    prefs: preferences ?? prefs,
    secure: const _NoSecrets(),
    copies: SecretCopies.among(preferences ?? prefs),
    v2Directory: support(),
    downloadFolders: asks ? ask ?? () async => folders() : null,
    log: (level, message) => logs.add('${level.name}: $message'),
    debugReader: reader,
    debugBeforeParse: beforeParse,
    debugAfterBatch: afterBatch,
    debugDelay: (_) async => pause?.call(),
    debugPatience: patience,
  );

  Future<StepReport> bring([V2Importer? from]) async =>
      (await (from ?? importer()).run()).steps[ImportStep.downloads]!;

  Future<List<DownloadRecord>> rows() => DownloadRecordStore(db).all();

  /// Takes every right to [path] away, until the test ends.
  void refuse(String path) {
    Process.runSync('chmod', ['000', path]);
    addTearDown(() => Process.runSync('chmod', ['755', path]));
  }

  /// A finished download, its film on the disk and its record: with its title,
  /// if the caller writes that into the box.
  void finished(String id) {
    writeV2Files(
      folders(),
      records: [v2Record(v2Task(id, path: pathOf(id)), V2TaskStatus.complete)],
    );
    v2File(pathOf(id));
  }

  /// Puts something among the records that never answers whoever opens it, as a
  /// film's folder on a drive that is gone: a pipe that nobody writes to.
  String neverAnswers() {
    final pipe = p.join(
      support().path,
      'backgroundDownloaderTaskRecords',
      'silent',
    );
    File(pipe).parent.createSync(recursive: true);
    expect(Process.runSync('mkfifo', [pipe]).exitCode, 0);
    // The worker still waits when the test ends. This lets it go.
    addTearDown(() => File(pipe).openSync(mode: FileMode.write).closeSync());
    return pipe;
  }

  /// The app ends [times] times while it reads for the downloads step.
  Future<void> endTheApp({required int times}) async {
    for (var launch = 1; launch <= times; launch++) {
      final run = importer(
        beforeParse: (step) {
          if (step == ImportStep.downloads) throw const _Kill();
        },
      ).run();
      await expectLater(run, _killed);
    }
  }

  test('each download comes over with its state, its file and what going on '
      'with it needs', () async {
    const ids = ['done', 'paused', 'refused', 'running'];
    final tasks = {
      for (final id in ids) id: v2Task(id, path: pathOf(id), started: 1000),
    };
    final part = p.join(root.path, 'dev.spike.dl', 'cache', v2Part(-7));
    v2File(part, length: 300);
    v2File(pathOf('done'), length: 1234, modifiedMs: 5000);
    writeV2Files(
      folders(),
      records: [
        v2Record(tasks['done']!, V2TaskStatus.complete),
        v2Record(tasks['paused']!, V2TaskStatus.paused),
        v2Record(
          tasks['refused']!,
          V2TaskStatus.failed,
          exception: v2Exception('TaskHttpException', code: 403),
        ),
        v2Record(tasks['running']!, V2TaskStatus.running),
      ],
      resumeFiles: [
        v2ResumeEntry(tasks['paused']!, data: part, start: 300, eTag: '"e"'),
      ],
    );
    await writeBox({for (final id in ids) id: v2BoxFilm(id)});

    final step = await bring();

    expect(step.outcome, BoxReadOutcome.ok);
    expect((step.read, step.written, step.skipped), (4, 8, 0));
    expect(step.verified, isTrue);
    expect(step.notes, isEmpty);
    final store = DownloadRecordStore(db);
    final done = (await store.record('done'))!;
    expect(done.phase, DownloadPhase.done);
    expect(done.file, DownloadFile(pathOf('done')));
    expect((done.totalBytes, done.finishedAtMs), (1234, 5000));
    expect(done.link, isNull);
    final paused = (await store.record('paused'))!;
    expect(paused.phase, DownloadPhase.paused);
    expect(paused.file, DownloadFile(pathOf('paused')));
    expect(paused.receivedBytes, 300);
    expect(paused.link!.data, {
      'v2': {
        'task': tasks['paused'],
        'part': part,
        'start': 300,
        'eTag': '"e"',
      },
    });
    final refused = (await store.record('refused'))!;
    expect(refused.phase, DownloadPhase.failed);
    expect(refused.problem, DownloadProblem.linkExpired);
    expect(refused.link!.data, {
      'v2': {'task': tasks['refused']},
    });
    expect((await store.record('running'))!.phase, DownloadPhase.queued);
  });

  test(
    'without the folders the box comes over alone, as it always did',
    () async {
      finished('done');
      await writeBox({'done': v2BoxFilm('done')});
      final step = await bring(importer(asks: false));
      expect((step.read, step.written), (1, 2));
      expect(step.notes, isEmpty);
      expect((await rows()).single.phase, isNull);
    },
  );

  test('the folders are asked for once the settings are over, so the one a '
      'person chose counts', () async {
    final card = p.join(root.path, 'Card');
    await writeHiveBox(support(), 'settings_box', {'download_directory': card});
    await writeBox({'lost': v2BoxFilm('Lost')});
    final film = p.join(card, 'Skystream', 'Lost', 'Lost.mp4');
    v2File(film);
    final step = await bring(
      importer(
        ask: () async => androidFolders(
          data: p.join(root.path, 'dev.spike.dl'),
          downloads: [
            ?prefs.peek(PrefKeys.downloadDirectory),
            p.join(root.path, 'Download'),
          ],
        ),
      ),
    );
    expect(step.verified, isTrue);
    final row = (await rows()).single;
    expect((row.phase, row.file), (DownloadPhase.done, DownloadFile(film)));
  });

  test('folders that nobody can name cost no record', () async {
    finished('done');
    await writeBox({'done': v2BoxFilm('done')});
    final step = await bring(
      importer(ask: () async => throw StateError('made-up=1')),
    );
    expect(step.verified, isTrue);
    expect((await rows()).single.phase, DownloadPhase.done);
    expect(
      await importer().hasReadDownloads(),
      isFalse,
      reason: "Android's preferences were not looked for",
    );
    expect(logs.where((line) => line.startsWith('warning')), [
      'warning: v2 import: the folders of the downloads are not known '
          '(StateError)',
    ]);
  });

  group('without the box the finished ones come over by the names of their '
      'files', () {
    setUp(() {
      finished('Sample Film');
      writeV2Files(
        folders(),
        records: [
          v2Record(v2Task('x', path: pathOf('Other')), V2TaskStatus.paused),
        ],
      );
    });

    Future<void> expectTheFilm() async {
      final row = (await rows()).single;
      expect(row.title.title, 'Sample Film');
      expect((row.phase, row.taskId), (DownloadPhase.done, 'Sample Film'));
      expect(row.key, (title: 'v2:Sample Film', episode: null));
      expect(row.file, DownloadFile(pathOf('Sample Film')));
    }

    test('when it is not there', () async {
      await writeHiveBox(support(), 'library_box', {});
      final step = await bring();
      expect(step.outcome, BoxReadOutcome.missing);
      expect((step.read, step.written, step.skipped), (2, 2, 1));
      expect(step.verified, isTrue);
      expect(step.notes, [
        'skipped (a record without a title that is no finished film): 1',
      ]);
      await expectTheFilm();
    });

    test('when nothing of it can be read', () async {
      hiveFile(support(), 'download_metadata_box').writeAsStringSync('no box');
      final step = await bring();
      expect(step.outcome, BoxReadOutcome.unreadable);
      expect(step.verified, isFalse);
      expect(
        step.notes.first,
        'the box was damaged past reading, and nothing came from it',
      );
      await expectTheFilm();
    });

    test('when it cannot be read, three times in a row', () async {
      await writeBox({'Sample Film': v2BoxFilm('Sample Film')});
      final reader = _ScriptedReader(support(), deaths: 3);
      final step = await bring(importer(reader: reader));
      expect(step.outcome, BoxReadOutcome.unreadable);
      expect(step.verified, isFalse);
      expect(step.notes, [
        'skipped: reading this box failed twice (RemoteError)',
        'skipped (a record without a title that is no finished film): 1',
      ]);
      await expectTheFilm();
      expect(await importer().hasReadDownloads(), isFalse);
      expect(await importer().status(), ImportStatus.done);
      expect((await bring()).written, 2, reason: 'its checkpoint says so');
    });

    test('when reading it alone ended the app too', () async {
      await writeBox({'Sample Film': v2BoxFilm('Sample Film')});
      await endTheApp(times: 4);
      final reader = _ScriptedReader(support());
      final step = await bring(importer(reader: reader));
      expect(reader.reads, isNot(contains(V2Box.downloads)));
      expect(step.notes, [
        'skipped: reading this box ended the app three times',
        'skipped (a record without a title that is no finished film): 1',
      ]);
      await expectTheFilm();
    });

    test('but not when reading the files ended the app as well', () async {
      await writeBox({'Sample Film': v2BoxFilm('Sample Film')});
      await endTheApp(times: 5);
      var reads = 0;
      final step = await bring(
        importer(
          beforeParse: (step) {
            if (step == ImportStep.downloads) reads++;
          },
        ),
      );
      expect(reads, 0);
      expect((step.outcome, step.written), (BoxReadOutcome.unreadable, 0));
      expect(step.notes, [
        'skipped: reading this box ended the app three times',
      ]);
      expect(await rows(), isEmpty);
      expect(await importer().status(), ImportStatus.done);
    });
  });

  group('without the files the box comes over alone, and nothing says how far '
      'each came', () {
    setUp(() async {
      finished('1');
      await writeBox({
        '1': v2BoxFilm('Sample Film'),
        '2': v2BoxFilm('Sample Second'),
      });
    });

    Future<void> expectTheTitles(StepReport step) async {
      expect((step.outcome, step.verified), (BoxReadOutcome.ok, true));
      expect((step.read, step.written, step.skipped), (2, 4, 0));
      expect(step.notes, [
        'the files that say how far each download came could not be used',
      ]);
      final all = await rows();
      expect(
        {for (final row in all) row.title.title},
        {'Sample Film', 'Sample Second'},
      );
      expect(all.map((row) => row.phase), [null, null]);
      expect(await importer().hasReadDownloads(), isFalse);
    }

    test('when reading both ended the app three times, as a disk that never '
        'answers makes a person do', () async {
      await endTheApp(times: 3);
      // Killed again, while it writes: the next run knows as much as this one.
      await expectLater(
        importer(
          afterBatch: (step, _) {
            if (step == ImportStep.downloads) throw const _Kill();
          },
        ).run(),
        _killed,
      );
      await expectTheTitles(await bring());
      expect(
        logs,
        contains(
          'warning: v2 import: downloads: '
          'skipped: reading this box ended the app three times',
        ),
      );
    });

    test('when reading both failed twice', () async {
      final reader = _ScriptedReader(support(), deaths: 2);
      await expectTheTitles(await bring(importer(reader: reader)));
    });

    test('when the system goes on refusing them: what nobody could read is '
        'never called finished', () async {
      refuse(p.join(support().path, 'backgroundDownloaderTaskRecords'));
      await expectTheTitles(await bring());
      expect(logs.where((line) => line.startsWith('warning')), [
        for (final attempt in [1, 2])
          'warning: v2 import: reading download_metadata_box failed '
              '(PathAccessException), attempt $attempt of 2',
        'warning: v2 import: downloads: skipped: reading this box failed '
            'twice (PathAccessException)',
        'warning: v2 import: downloads: the files that say how far each '
            'download came could not be used',
      ]);
    });

    test('when they never answer: once, not again in this launch, and the box '
        'counts no read against itself (7A-R10)', () async {
      final pipe = neverAnswers();
      var isKilled = false;
      final reader = _ScriptedReader(support());
      final it = importer(
        reader: reader,
        patience: 1,
        afterBatch: (step, _) {
          if (step != ImportStep.downloads || isKilled) return;
          isKilled = true;
          throw const _Kill();
        },
      );
      await expectLater(it.run(), _killed);
      final row = await db
          .customSelect(
            "SELECT parse_attempts FROM import_checkpoints WHERE step = 'downloads'",
          )
          .getSingle();
      expect(row.read<int>('parse_attempts'), 0);
      // They would answer by now. Whoever asked them would bring a state.
      final away = p.join(root.path, 'silent');
      File(pipe).renameSync(away);
      addTearDown(() => File(away).renameSync(pipe));
      reader.reads.clear();

      await expectTheTitles(await bring(it));

      expect(reader.reads, [
        V2Box.downloads,
        V2Box.extensionData,
      ], reason: 'the box once, alone, and then the box of the next step');
      expect((await it.missing()).steps, {ImportStep.downloads});
      expect(
        logs,
        contains(
          'warning: v2 import: downloads: the files of the downloads did not '
          'answer, so the box was read alone',
        ),
      );
    });
  });

  test('files that never answer leave a box that is missing behind', () async {
    await writeHiveBox(support(), 'library_box', {});
    neverAnswers();

    final step = await bring(importer(patience: 1));

    expect((step.outcome, step.verified), (BoxReadOutcome.unreadable, false));
    expect((await importer().missing()).steps, {ImportStep.downloads});
  });

  test('nobody waits for ever for the folders, nor twice in one launch: what '
      'is known without them counts', () async {
    finished('1');
    await writeBox({'1': v2BoxFilm('Sample Film')});
    var questions = 0;
    final it = importer(
      ask: () {
        questions++;
        return Completer<V2DownloadFolders>().future;
      },
      patience: 1,
      afterBatch: (step, _) {
        if (step == ImportStep.downloads && questions == 1) {
          questions = 10;
          throw const _Kill();
        }
      },
    );
    await expectLater(it.run(), _killed);

    final step = await bring(it);

    expect(questions, 10);
    expect(step.notes, ['the folders of the downloads were not known']);
    expect((await it.missing()).steps, {ImportStep.downloads});
    expect((await rows()).single.title.title, 'Sample Film');
  });

  test('files that the system refuses for a moment are asked for again, so '
      'that each download comes with its state', () async {
    final paused = v2Task('paused', path: pathOf('paused'));
    final cut = v2Task('cut', path: pathOf('cut'));
    writeV2Files(
      folders(),
      records: [
        v2Record(paused, V2TaskStatus.paused),
        v2Record(cut, V2TaskStatus.complete),
      ],
    );
    // It ran when the app was killed: only the preferences know that its film
    // is short.
    v2File(pathOf('cut'), length: 40);
    final preferences = File(folders().preferences!)
      ..createSync(recursive: true)
      ..writeAsStringSync(
        v2Preferences(
          progresses: {
            'cut': {'task': cut, 'progress': 0.1, 'expectedFileSize': 400},
          },
        ),
      );
    await writeBox({
      for (final id in ['paused', 'cut']) id: v2BoxFilm(id),
    });

    for (final path in [
      p.join(support().path, 'backgroundDownloaderTaskRecords'),
      preferences.path,
    ]) {
      refuse(path);
      final database = AppDatabase.memory();
      addTearDown(database.close);
      final step = await bring(
        importer(
          database: database,
          preferences: await newPreferences(),
          pause: () => Process.runSync('chmod', ['755', path]),
        ),
      );
      expect(step.verified, isTrue, reason: path);
      expect(step.notes, isEmpty, reason: path);
      final rows = await DownloadRecordStore(database).all();
      expect(
        {for (final row in rows) row.taskId: row.phase},
        {'paused': DownloadPhase.paused, 'cut': DownloadPhase.queued},
        reason: path,
      );
    }
  });

  test('a box that is given up on without a file that helps is skipped as any '
      'other', () async {
    await writeBox({'1': v2BoxFilm('Sample Film')});
    final step = await bring(
      importer(reader: _ScriptedReader(support(), deaths: 3)),
    );
    expect((step.outcome, step.read), (BoxReadOutcome.unreadable, 0));
    expect(step.notes, [
      'skipped: reading this box failed twice (RemoteError)',
    ]);
    expect(await importer().status(), ImportStatus.done);
  });

  test('a run killed while it writes them leaves none, and the next one brings '
      'each once', () async {
    for (final id in ['a', 'b']) {
      finished(id);
    }
    await writeBox({'a': v2BoxFilm('a'), 'b': v2BoxFilm('b')});
    await expectLater(
      importer(
        afterBatch: (step, _) {
          if (step == ImportStep.downloads) throw const _Kill();
        },
      ).run(),
      _killed,
    );
    expect(await rows(), isEmpty);
    final step = await bring();
    expect((step.written, step.verified), (4, true));
    expect(
      {for (final row in await rows()) row.taskId: row.phase},
      {'a': DownloadPhase.done, 'b': DownloadPhase.done},
    );
  });

  test(
    'two torn files among 40 are counted, and cost no other download',
    () async {
      for (var i = 0; i < 40; i++) {
        finished('$i');
      }
      final records = p.join(
        folders().support,
        'backgroundDownloaderTaskRecords',
      );
      File(p.join(records, '7')).writeAsStringSync('{"taskId": "7", "sta');
      File(p.join(records, 'none')).writeAsStringSync('[]');
      await writeBox({for (var i = 0; i < 40; i++) '$i': v2BoxFilm('$i')});
      final step = await bring();
      expect((step.read, step.written, step.skipped), (42, 80, 2));
      expect(step.notes, [
        'skipped (a record file or an entry that cannot be read): 2',
      ]);
      final all = await rows();
      expect(all, hasLength(40));
      expect(all.every((row) => row.phase == DownloadPhase.done), isTrue);
    },
  );

  test("all that v2's downloader had written down is read once the import is "
      'done, also when there was nothing', () async {
    expect(await importer().hasReadDownloads(), isFalse);
    await writeBox({'done': v2BoxFilm('done')});
    await expectLater(
      importer(
        afterBatch: (step, _) {
          if (step == ImportStep.downloads) throw const _Kill();
        },
      ).run(),
      _killed,
    );
    expect(await importer().hasReadDownloads(), isFalse);
    await bring();
    expect(await importer().hasReadDownloads(), isTrue);

    await install();
    await prefs.set(PrefKeys.v2ImportVersion, V2Importer.version);
    expect(await importer().hasReadDownloads(), isTrue);
  });

  test('downloads of one film are one row, and the report says so', () async {
    finished('Sample Film');
    writeV2Files(
      folders(),
      records: [
        v2Record(
          v2Task('older', path: pathOf('Sample Film')),
          V2TaskStatus.failed,
        ),
      ],
    );
    await writeBox({
      'Sample Film': v2BoxFilm('Sample Film'),
      'older': v2BoxFilm('Sample Film'),
    });
    final step = await bring();
    expect((step.read, step.written, step.skipped), (2, 2, 1));
    expect(step.notes, ['skipped (another row has the same download): 1']);
    expect((await rows()).single.taskId, 'Sample Film');
  });

  test("a special that v2 counted as number 13 is not what the page's episode "
      '13 finds, and that one of v2 is', () async {
    const address = 'https://films.example/show';
    MultimediaItem listing(Episode episode) => MultimediaItem(
      title: 'Sample Show',
      url: address,
      posterUrl: '',
      contentType: MultimediaContentType.series,
      episodes: [episode],
    );
    Episode entry(String name, String data) =>
        Episode(name: name, url: 'cs3data:$data', season: 1, episode: 13);
    final real = entry('Episode 13', 'dGhpcnRlZW4=');
    final special = entry('Making of', 'c3BlY2lhbA==');
    await writeBox({
      'real': v2BoxRow(listing(real), episode: real),
      'special': v2BoxRow(listing(special), episode: special),
    });
    await bring();

    final rows = await DownloadRecordStore(db).rowsOf(address);
    expect({for (final row in rows) row.taskId}, {'real', 'special'});
    final key = downloadKeyOf(listing(real), real);
    expect(downloadRowFor(rows, key, real)?.taskId, 'real');
    final specials = rows.where((row) => row.taskId == 'special');
    expect(downloadRowFor(specials, key, real), isNull);
  });

  test('a fault in the join costs the states and no download', () async {
    finished('done');
    final box = V2BoxSnapshot(
      box: V2Box.downloads,
      outcome: BoxReadOutcome.ok,
      entries: {'done': v2BoxFilm('done')},
    );
    final mapped = downloadsMapper(folders(), join: _broken)(box);
    expect(mapped.records.single.taskId, 'done');
    expect(mapped.records.single.phase, isNull);
    expect(mapped.summary.read, 1);
    expect(mapped.summary.skipped, isEmpty);
    const note =
        'the files that say how far each download came could not be used '
        '(StateError)';
    expect(mapped.note, note);

    // The report and the log pass it on.
    await writeBox({'done': v2BoxFilm('done')});
    final step = await bring(
      importer(reader: _ScriptedReader(support(), change: (_) => mapped)),
    );
    expect(step.notes, [note]);
    expect(await importer().hasReadDownloads(), isFalse);
    expect(logs, contains('warning: v2 import: downloads: $note'));
  });

  test('a box that is missing is mapped without waiting for a disk, since '
      'that runs where the caller is', () {
    finished('done');
    const missing = V2BoxSnapshot(
      box: V2Box.downloads,
      outcome: BoxReadOutcome.missing,
    );
    expect(downloadsMapper(folders())(missing).records, isEmpty);
  });

  test('no note, log line or exception holds a name, an address, a key or an '
      'id', () async {
    finished('Secret Film');
    writeV2Files(
      folders(),
      records: [
        v2Record(
          v2Task('Secret Id', path: pathOf('Secret Name')),
          V2TaskStatus.failed,
          exception: v2Exception('TaskException', description: 'Secret Text'),
        ),
      ],
    );
    File(p.join(folders().support, 'backgroundDownloaderTaskRecords', 'Secret'))
        .writeAsStringSync('{"Secret": ');
    await writeBox({
      'Secret Film': v2BoxFilm('Secret Film'),
      'Secret Title': v2BoxFilm('Secret Film'),
      'Secret Row': 'Secret',
    });
    final said = <String>[];
    for (final deaths in [0, 2, 3]) {
      await install();
      final step = await bring(
        importer(reader: _ScriptedReader(support(), deaths: deaths)),
      );
      expect(step.notes, isNotEmpty);
      said.addAll([...step.notes, '$step']);
    }
    for (final text in [...said, ...logs]) {
      expect(text, isNot(contains('Secret')));
      expect(text, isNot(contains('films.example')));
      expect(text, isNot(contains('made-up')));
      expect(text, isNot(contains(root.path)));
    }
  });

  test('nothing of v2 is changed', () async {
    finished('done');
    writeV2Files(
      folders(),
      records: [v2Record(v2Task('p', path: pathOf('p')), V2TaskStatus.paused)],
    );
    File(folders().preferences!)
      ..createSync(recursive: true)
      ..writeAsStringSync(v2Preferences());
    await writeBox({'done': v2BoxFilm('done'), 'p': v2BoxFilm('p')});
    final before = await fingerprint(root);
    await bring();
    expect(await fingerprint(root), before);
  });

  test(
    'a thousand downloads are read in the worker, and the app stays free',
    () async {
      const count = 1000;
      final data = p.join(root.path, 'dev.spike.dl');
      final running = <String, Map<String, Object?>>{};
      final records = <Map<String, Object?>>[];
      final box = <String, Object?>{};
      for (var i = 0; i < count; i++) {
        final task = v2Task(
          '$i',
          path: pathOf('Film $i'),
          more: {
            'headers': {'Cookie': 'made-up=${'x' * 400}'},
          },
        );
        final status = V2TaskStatus.values[i % V2TaskStatus.values.length];
        records.add(v2Record(task, status));
        if (status == V2TaskStatus.running) running['$i'] = task;
        if (status == V2TaskStatus.complete) v2File(pathOf('Film $i'));
        box['$i'] = v2BoxFilm('Film $i');
      }
      writeV2Files(folders(), records: records);
      File(folders().preferences!)
        ..createSync(recursive: true)
        ..writeAsStringSync(v2Preferences(running: running));
      for (var i = 0; i < 40; i++) {
        v2File(p.join(data, 'cache', v2Part(i)));
      }
      await writeBox(box);

      // Each run imports into a database of its own, open as the app's is.
      final runs = [
        for (var i = 0; i < 6; i++)
          (openFile('downloads_$i.db'), await newPreferences()),
      ];
      for (final (database, _) in runs) {
        await database.customSelect('SELECT 1').get();
      }
      var ran = 0;
      late StepReport step;
      final hold = await lowestMaxHold(() async {
        final (database, preferences) = runs[ran++];
        step = await bring(
          importer(database: database, preferences: preferences),
        );
      });
      expect((step.read, step.skipped, step.verified), (count, 0, true));
      final (database, _) = runs[ran - 1];
      final done = [
        for (final row in await DownloadRecordStore(database).all())
          if (row.phase == DownloadPhase.done) row.taskId,
      ];
      expect(done, hasLength(count ~/ V2TaskStatus.values.length));
      expect(hold, lessThan(kFrameBudget));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
