import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_core/sky_core.dart' show LogLevel;
import 'package:sky_data/sky_data.dart';
// The generated row classes: to seed a checkpoint and to read one.
import 'package:sky_data/src/db/app_database.dart';

import '../support/hive_fixtures.dart';
import '../support/v2_downloads.dart';

// One step of the import given up on (plan 7A, R2), and what didn't come over.

const int _now = 1750000000000;
const String _byTheUser = 'skipped by the user after a failed import';
const String _noFolders = 'the folders of the downloads were not known';

/// Why a run ended here: a test's hook threw it.
class _Stop implements Exception {
  const _Stop();
}

class _Secure implements SecureStore {
  final Map<String, String> values = {};
  bool answers = true;

  @override
  Future<String?> read(String key) async =>
      answers ? values[key] : throw StateError('no answer');

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// Preferences in memory that don't take one name while [refused] is set.
base class _Refusing extends InMemorySharedPreferencesAsync {
  _Refusing() : super.empty();

  String? refused;

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) {
    if (key == refused) throw const FileSystemException('disk full');
    return super.setString(key, value, options);
  }
}

/// A reader whose reads of [broken] fail, and which holds the first read of
/// [gated] until [release].
class _Reader extends V2BoxReader {
  _Reader(super.dir, {this.broken = const {}, this.gated});

  final Set<V2Box> broken;
  final V2Box? gated;
  final Completer<void> reached = Completer<void>();
  final Completer<void> _released = Completer<void>();

  void release() => _released.complete();

  @override
  Future<R> readWith<R>(
    V2Box box,
    R Function(V2BoxSnapshot snapshot) map,
  ) async {
    if (box == gated && !reached.isCompleted) {
      reached.complete();
      await _released.future;
    }
    if (broken.contains(box)) throw const FileSystemException('refused');
    return super.readWith(box, map);
  }
}

void main() {
  late Directory dir;
  late AppDatabase db;
  late _Refusing platform;
  late Preferences prefs;
  late _Secure secure;

  /// The steps whose first batch ends the run, as a full disk does.
  late Set<ImportStep> failing;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('v2_importer_give_up_');
    addTearDown(() => dir.deleteSync(recursive: true));
    db = AppDatabase.memory();
    addTearDown(db.close);
    SharedPreferencesAsyncPlatform.instance = platform = _Refusing();
    prefs = await Preferences.open();
    secure = _Secure();
    failing = {};
  });

  V2Importer importer({
    V2BoxReader? reader,
    Future<V2DownloadFolders> Function()? folders,
    void Function(LogLevel level, String message)? log,
  }) => V2Importer(
    db: db,
    prefs: prefs,
    secure: secure,
    copies: SecretCopies.among(prefs),
    v2Directory: dir,
    downloadFolders: folders,
    log: log,
    clock: () => DateTime.fromMillisecondsSinceEpoch(_now),
    debugReader: reader,
    debugAfterBatch: (step, _) =>
        failing.contains(step) ? throw const _Stop() : null,
    debugDelay: (_) async {},
  );

  Future<void> writeV2() async {
    await writeHiveBox(dir, 'settings_box', {
      'theme_mode': 'dark',
      'search_history': <String>['a query'],
      SecureKeys.malAccessToken: 'v2-mal',
    });
    await writeHiveBox(dir, 'history_box', {
      for (var i = 0; i < 2; i++) 'https://site.test/title/$i': historyRow(i),
    });
    await writeHiveBox(dir, 'library_box', {
      for (var i = 0; i < 3; i++)
        'key-$i': libraryRow('https://site.test/library/$i'),
    });
    await writeHiveBox(dir, 'download_metadata_box', {'one': v2BoxFilm('One')});
    await writeHiveBox(dir, 'extension_data_box', {'com.a.one:server': 'x'});
  }

  /// Runs an import that fails in [step].
  Future<void> failsIn(ImportStep step, {V2Importer? on}) => expectLater(
    (on ?? importer()).run(),
    throwsA(isA<V2ImportException>().having((e) => e.step, 'step', step)),
  );

  Future<ImportCheckpointRow?> checkpointOf(ImportStep step) => (db.select(
    db.importCheckpoints,
  )..where((t) => t.step.equals(step.name))).getSingleOrNull();

  /// Puts [step]'s row there as a run that was cut off in a read left it.
  Future<void> seed(
    ImportStep step, {
    int version = V2Importer.version,
    int attempts = 0,
    List<String> notes = const [],
  }) => db
      .into(db.importCheckpoints)
      .insert(
        ImportCheckpointsCompanion.insert(
          step: step.name,
          version: version,
          state: 'reading',
          readCount: 0,
          writtenCount: 0,
          skippedCount: 0,
          prunedCount: 0,
          verified: false,
          parseAttempts: Value(attempts),
          updatedAtMs: 1,
          notesJson: jsonEncode(notes),
        ),
      );

  Future<int> count(String table) async =>
      (await db.customSelect('SELECT count(*) AS n FROM $table').getSingle())
          .read<int>('n');

  Matcher missing(Set<ImportStep> steps, {Set<ImportStep> byUser = const {}}) =>
      isA<ImportMissing>()
          .having((it) => it.steps, 'steps', steps)
          .having((it) => it.givenUpByUser, 'givenUpByUser', byUser)
          .having((it) => it.isEmpty, 'isEmpty', steps.isEmpty);

  group('giving up on one step', () {
    test('records the one that failed and nothing else, and the next run '
        'brings the rest', () async {
      await writeV2();
      failing = {ImportStep.history};
      final it = importer();
      await failsIn(ImportStep.history, on: it);
      expect(await it.nextStep(), ImportStep.history);

      expect(await it.giveUpOnNext(), ImportStep.history);

      expect(it.peekDone(), isFalse, reason: 'the others may still come');
      expect(await it.status(), ImportStatus.interrupted);
      expect(await it.nextStep(), ImportStep.library);
      expect(await count('bookmarks'), 0, reason: 'it runs nothing');
      final row = (await checkpointOf(ImportStep.history))!;
      expect((row.state, row.verified), ('done', false));
      expect(row.notesJson, contains(_byTheUser));
      const gone = {ImportStep.history};
      expect(await importer().missing(), missing(gone, byUser: gone));

      final report = await importer().run();

      expect(report.steps[ImportStep.library]!.written, 3);
      expect(await count('download_records'), 1);
      expect(await count('extension_data'), 1);
      expect(await count('history_entries'), 0);
      expect(it.peekDone(), isTrue);
      // Told by the checkpoints, whichever launch asks.
      expect(await importer().missing(), missing(gone, byUser: gone));
      expect(await importer().nextStep(), isNull);
    });

    test('twice, for two that fail: the good ones between and after them '
        'come', () async {
      await writeV2();
      failing = {ImportStep.history, ImportStep.downloads};
      final it = importer();

      await failsIn(ImportStep.history, on: it);
      expect(await it.giveUpOnNext(), ImportStep.history);
      await failsIn(ImportStep.downloads, on: it);
      expect((await it.missing()).givenUpByUser, {
        ImportStep.history,
      }, reason: 'a second question can say that it is the second');
      expect(await it.giveUpOnNext(), ImportStep.downloads);
      await it.run();

      const gone = {ImportStep.history, ImportStep.downloads};
      expect(await it.missing(), missing(gone, byUser: gone));
      expect(await count('bookmarks'), 3);
      expect(await count('extension_data'), 1);
      expect(secure.values, {SecureKeys.malAccessToken: 'v2-mal'});
      expect(it.peekDone(), isTrue);
    });

    test('by two presses at once is one step', () async {
      await writeV2();
      failing = {ImportStep.history};
      late final V2Importer it;
      // The second press comes when the first has written its step down, and
      // isn't over yet: by itself it would find the next step.
      Future<ImportStep?>? second;
      it = importer(
        log: (_, message) {
          if (message.endsWith(_byTheUser)) second ??= it.giveUpOnNext();
        },
      );
      await failsIn(ImportStep.history, on: it);

      expect(await it.giveUpOnNext(), ImportStep.history);

      expect(second, isNotNull);
      expect(await second, ImportStep.history);
      expect(await it.nextStep(), ImportStep.library);
      // One after it is a press of its own.
      expect(await it.giveUpOnNext(), ImportStep.library);
    });

    test('while a run is under way gives nothing up, and ends as the run '
        'does', () async {
      await writeV2();
      for (final fails in [true, false]) {
        failing = {if (fails) ImportStep.library};
        final reader = _Reader(dir, gated: V2Box.library);
        final it = importer(reader: reader);
        final run = it.run().then<Object?>(
          (_) => null,
          onError: (Object e) => e,
        );
        await reader.reached.future;

        final pressed = it.giveUpOnNext().then<Object?>(
          (step) => step,
          onError: (Object error) => error,
        );
        reader.release();

        expect(await run, fails ? isA<V2ImportException>() : isNull);
        expect(await pressed, fails ? isA<V2ImportException>() : isNull);
        expect(await it.missing(), missing({}));
        expect(await it.nextStep(), fails ? ImportStep.library : null);
      }
      expect(await count('bookmarks'), 3);
    });

    test('is over before a run that is asked for meanwhile begins', () async {
      await writeV2();
      failing = {ImportStep.history};
      final it = importer();
      await failsIn(ImportStep.history, on: it);
      failing = {};

      final step = it.giveUpOnNext();
      final report = await it.run();

      expect(await step, ImportStep.history);
      expect(it.peekDone(), isTrue, reason: 'the run is over when it says so');
      expect(report.steps[ImportStep.history]!.notes, contains(_byTheUser));
      expect(await count('history_entries'), 0);
      expect(await count('bookmarks'), 3);
    });

    test('of none answers null and changes nothing', () async {
      await writeV2();
      final it = importer();
      await it.run();
      final before = await db.select(db.importCheckpoints).get();

      expect(await it.giveUpOnNext(), isNull);

      expect(await db.select(db.importCheckpoints).get(), before);
      expect(await it.missing(), missing({}));
    });

    test('that fails records nothing, and names the step', () async {
      await writeV2();
      failing = {ImportStep.history};
      final it = importer();
      await failsIn(ImportStep.history, on: it);
      await db.customStatement(
        'CREATE TRIGGER refuse BEFORE INSERT ON import_checkpoints '
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      );

      await expectLater(
        it.giveUpOnNext(),
        throwsA(
          isA<V2ImportException>().having(
            (e) => e.step,
            'step',
            ImportStep.history,
          ),
        ),
      );

      expect(await it.nextStep(), ImportStep.history);
      expect(await it.missing(), missing({}));
      await db.customStatement('DROP TRIGGER refuse');
      expect(await it.giveUpOnNext(), ImportStep.history);
    });
  });

  // What "Skip the rest" does: one step after the other, then a run.
  group('giving up until none is left', () {
    Future<List<ImportStep>> giveUpAll(V2Importer it) async => [
      for (
        var step = await it.giveUpOnNext();
        step != null;
        step = await it.giveUpOnNext()
      )
        step,
    ];

    test('records each step that was left, in order, and the run after it only '
        'finishes: it prunes what had come, and reads nothing', () async {
      await writeV2();
      await writeHiveBox(dir, 'history_box', {
        for (var i = 0; i < 1200; i++)
          'https://site.test/title/$i': historyRow(i),
      });
      failing = {ImportStep.library};
      await failsIn(ImportStep.library);
      expect(await count('history_entries'), 1200);

      final reads = <V2Box>[];
      final it = importer(reader: _Listening(dir, reads));
      const left = [
        ImportStep.library,
        ImportStep.downloads,
        ImportStep.extensionData,
        ImportStep.extensions,
      ];
      expect(await giveUpAll(it), left);
      expect(it.peekDone(), isFalse, reason: 'that is for the run to say');
      final events = <ImportProgress>[];
      final report = await it.run(onProgress: events.add);

      expect(reads, isEmpty);
      for (final step in left) {
        final skipped = report.steps[step]!;
        expect(skipped.outcome, BoxReadOutcome.unreadable, reason: step.name);
        expect(skipped.verified, isFalse, reason: step.name);
        expect(skipped.notes, [_byTheUser, 'already done'], reason: step.name);
      }
      for (final step in [ImportStep.settings, ImportStep.secrets]) {
        expect(report.steps[step]!.verified, isTrue, reason: step.name);
      }
      expect(report.verified, isFalse);
      expect(await count('history_entries'), 1000);
      expect(report.steps[ImportStep.history]!.pruned, 200);
      expect(await count('extension_repositories'), 0);
      expect(it.peekDone(), isTrue);
      expect(await it.status(), ImportStatus.done);
      final marks = TrackerSyncStore(db);
      await marks.warm();
      expect(marks.secretsImported, isTrue);
      expect(events.map((e) => e.step), containsAll(ImportStep.values));
      expect(events.last.fraction, 1.0);
      expect(
        events.map((e) => e.fraction).isSorted((a, b) => a.compareTo(b)),
        isTrue,
      );
      expect(await it.missing(), missing({...left}, byUser: {...left}));
    });

    test('that stops at one keeps those before it', () async {
      await writeV2();
      await db.customStatement(
        'CREATE TRIGGER refuse BEFORE INSERT ON import_checkpoints '
        "WHEN NEW.step = 'downloads' AND NEW.state = 'done' "
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      );
      failing = {ImportStep.history};
      final it = importer();
      await failsIn(ImportStep.history, on: it);

      await expectLater(
        giveUpAll(it),
        throwsA(
          isA<V2ImportException>().having(
            (e) => e.step,
            'step',
            ImportStep.downloads,
          ),
        ),
      );

      expect(await it.nextStep(), ImportStep.downloads);
      const gone = {ImportStep.history, ImportStep.library};
      expect(await it.missing(), missing(gone, byUser: gone));
    });
  });

  test('which step is next is only read, and needs no run', () async {
    await writeV2();
    final reader = _Reader(dir);

    expect(await importer(reader: reader).nextStep(), ImportStep.settings);

    expect(await count('import_checkpoints'), 0);
    expect(await importer().status(), ImportStatus.pending);
    expect(await importer().missing(), missing({}));
  });

  group('without the settings', () {
    late String card;

    /// v2's folder for downloads is one that only its settings name, and the
    /// settings step fails, for one of them can't be written.
    Future<void> writeV2OnCard() async {
      await writeV2();
      card = p.join(dir.path, 'Card');
      await writeHiveBox(dir, 'settings_box', {
        'theme_mode': 'dark',
        'download_directory': card,
        SecureKeys.malAccessToken: 'v2-mal',
      });
      v2File(p.join(card, 'Skystream', 'One', 'One.mp4'));
      platform.refused = PrefKeys.themeMode.name;
    }

    Future<V2DownloadFolders> folders() async => V2DownloadFolders(
      support: dir.path,
      downloads: [?prefs.peek(PrefKeys.downloadDirectory)],
      operatingSystem: 'linux',
    );

    test('the sign-ins still come, and downloads count as missing too: nobody '
        'may clear away what v2 knew of them', () async {
      await writeV2OnCard();
      await failsIn(ImportStep.settings, on: importer(folders: folders));

      // Another launch.
      final it = importer(folders: folders);
      expect(await it.giveUpOnNext(), ImportStep.settings);
      final report = await it.run();

      expect(secure.values, {SecureKeys.malAccessToken: 'v2-mal'});
      expect(report.steps[ImportStep.secrets]!.verified, isTrue);
      expect(report.steps[ImportStep.downloads]!.notes, contains(_noFolders));
      expect(await it.hasReadDownloads(), isFalse);
      expect(
        await it.missing(),
        missing(
          {ImportStep.settings, ImportStep.downloads},
          byUser: {ImportStep.settings},
        ),
      );
      // The box could be read for the sign-ins, so it named the folder as well.
      final row = (await DownloadRecordStore(db).all()).single;
      expect(row.file?.path, p.join(card, 'Skystream', 'One', 'One.mp4'));
    });

    test('and with a box that nobody can read, the sign-ins are missing as '
        'well, and the rest comes', () async {
      await writeV2OnCard();
      await failsIn(ImportStep.settings);
      platform.refused = null;

      final it = importer(
        reader: _Reader(dir, broken: {V2Box.settings}),
        folders: folders,
      );
      expect(await it.giveUpOnNext(), ImportStep.settings);
      await it.run();

      expect(secure.values, isEmpty);
      expect(
        await it.missing(),
        missing(
          {ImportStep.settings, ImportStep.secrets, ImportStep.downloads},
          byUser: {ImportStep.settings},
        ),
      );
      expect(await count('bookmarks'), 3);
      expect(await count('download_records'), 1);
    });

    test('a box that ends the app is not read again for the folder', () async {
      await writeV2();
      await seed(ImportStep.settings, attempts: 3);
      await seed(ImportStep.secrets, attempts: 3);
      // v3 is in use, so that its folder may be another one than v2's.
      await BookmarkStore(db).add(
        Bookmark(
          url: 'https://mine.test/',
          legacyKey: 'https://mine.test/',
          title: 'Mine',
          posterUrl: '',
          contentType: 'movie',
          addedAtMs: _now,
        ),
      );
      final reads = <V2Box>[];

      final it = importer(reader: _Listening(dir, reads), folders: folders);
      await it.run();

      expect(reads, isNot(contains(V2Box.settings)));
      expect(
        await it.missing(),
        missing({
          ImportStep.settings,
          ImportStep.secrets,
          ImportStep.downloads,
        }),
      );
    });
  });

  group('missing', () {
    test(
      'is nothing after a whole import, or one with nothing of v2',
      () async {
        await importer().run();
        expect(await importer().missing(), missing({}));

        await prefs.set(PrefKeys.v2ImportVersion, 0);
        await writeV2();
        await importer().run();
        expect(await importer().missing(), missing({}));
      },
    );

    test('names a box that was damaged past reading, though nobody gave it '
        'up', () async {
      await writeV2();
      hiveFile(dir, 'library_box').writeAsBytesSync(List.filled(64, 7));

      final report = await importer().run();

      expect(
        report.steps[ImportStep.library]!.outcome,
        BoxReadOutcome.unreadable,
      );
      expect(await importer().missing(), missing({ImportStep.library}));
    });

    test(
      'names the downloads when only the box of them could be used',
      () async {
        await writeV2();

        await importer(
          folders: () async => throw const FileSystemException('no folder'),
        ).run();

        expect(await importer().missing(), missing({ImportStep.downloads}));
      },
    );

    test('names the sign-ins when nobody could say whose they are, and the '
        'log has no name in it', () async {
      await writeV2();
      // v3 was in use, by somebody who ended another sign-in there, and the
      // store that may have this one says nothing.
      await TrackerSyncStore(db).write('trakt', 'account', 'none');
      secure.answers = false;

      final logged = <String>[];
      final it = importer(log: (_, message) => logged.add(message));
      await it.run();

      expect(await it.missing(), missing({ImportStep.secrets}));
      final notes = (await checkpointOf(ImportStep.secrets))!.notesJson;
      expect(notes, contains('sign-ins left out'));
      expect(notes, isNot(contains('v2-')));
      // The row says which they are, for a try later on. A log goes to others.
      expect(logged.join(), contains('sign-ins left out'));
      expect(logged.join(), isNot(contains('mal')));
    });
  });

  group('the notes of a step', () {
    const early = 'a note of an earlier run';

    Future<List<String>> notes() async =>
        [...(await importer().run()).steps[ImportStep.history]!.notes]
          ..remove('already done');

    test('outlive a read of its box, a read that fails, and the end', () async {
      await writeV2();
      await seed(ImportStep.history, notes: [early]);
      failing = {ImportStep.history};
      await failsIn(ImportStep.history);
      await failsIn(ImportStep.history);
      expect((await checkpointOf(ImportStep.history))!.notesJson, '["$early"]');
      failing = {};

      final report = await importer().run();

      expect(report.steps[ImportStep.history]!.notes, [early]);
      expect(await notes(), [early], reason: 'and they are kept in the row');
    });

    test('outlive giving up, by the import and by the user', () async {
      await writeV2();
      await seed(ImportStep.history, notes: [early]);
      await importer(reader: _Reader(dir, broken: {V2Box.history})).run();
      expect(await notes(), [early, startsWith('skipped: reading this box')]);

      await db.delete(db.importCheckpoints).go();
      await prefs.set(PrefKeys.v2ImportVersion, 0);
      await seed(ImportStep.history, notes: [early]);
      final it = importer();
      expect(await it.giveUpOnNext(), ImportStep.settings);
      expect(await it.giveUpOnNext(), ImportStep.secrets);
      expect(await it.giveUpOnNext(), ImportStep.history);
      await it.run();
      expect(await notes(), [early, _byTheUser]);
    });

    test('of another version of the importer are none of this one', () async {
      await writeV2();
      await seed(
        ImportStep.history,
        version: V2Importer.version + 1,
        notes: [early],
      );

      await importer().run();

      expect(await notes(), isEmpty);
    });
  });
}

/// A reader that says which boxes it read.
class _Listening extends V2BoxReader {
  _Listening(super.dir, this.reads);

  final List<V2Box> reads;

  @override
  Future<R> readWith<R>(V2Box box, R Function(V2BoxSnapshot snapshot) map) {
    reads.add(box);
    return super.readWith(box, map);
  }
}
