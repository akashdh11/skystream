import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart'
    show Expression, StringExpressionOperators, Value;
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
// The generated row classes: to read a checkpoint.
import 'package:sky_data/src/db/app_database.dart';
import 'package:sky_data/src/import/v2_box_mappings.dart';
import 'package:sky_data/src/stores/extension_settings_home.dart';

import '../support/hive_fixtures.dart';
import '../support/v2_downloads.dart';
import '../support/v2_install.dart';

// A part of the import that is tried again later, in the app that is in use
// (plan 7A, part B). That a whole step comes beside what v3 has written is
// v2_importer_compare_test's; here is what a try may not do, and each part that
// had come but for something.

const int _imported = 1750000000000;
const int _later = _imported + 24 * 60 * 60 * 1000;

/// Why a try ended here: a test's hook threw it, as a kill of the app would end
/// it.
class _Kill implements Exception {
  const _Kill();
}

class _Secure implements SecureStore {
  final Map<String, String> values = {};
  bool answers = true;

  /// Those of which it says nothing, though it answers.
  Set<String> kept = const {};

  /// Whether it refuses every call, as a Mac's does without Apple's signature.
  bool refuses = false;

  /// Whether another program holds its file, as on Windows.
  bool isHeld = false;

  /// How many writes it takes before it is locked.
  int? takes;

  void _ask(String key) {
    if (refuses) throw PlatformException(code: '-34018');
    if (isHeld) throw const FileSystemException('held');
    if (!answers || kept.contains(key) || takes == 0) {
      throw PlatformException(code: KeyRingStore.lockedCode);
    }
  }

  @override
  Future<String?> read(String key) async {
    _ask(key);
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    _ask(key);
    if (takes case final left?) takes = left - 1;
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// v2's own preferences, whose file can be torn.
class _Legacy implements LegacyPrefsSource {
  _Legacy(this._v2);
  final V2Install _v2;
  bool isTorn = false;

  @override
  Future<Object?> get(String key) =>
      isTorn ? throw const FormatException('torn') : _v2.get(key);
}

/// A reader that the system refuses the boxes [refused], and that can't join
/// the downloads with their files while [areFilesRefused].
class _Reader extends V2BoxReader {
  _Reader(super.dir);

  Set<V2Box> refused = const {};
  bool areFilesRefused = false;

  /// The boxes and the copies read, in order.
  final List<String> reads = [];

  @override
  Future<R> readWith<R>(
    V2Box box,
    R Function(V2BoxSnapshot snapshot) map,
  ) async {
    reads.add(box.fileName);
    if (refused.contains(box)) throw const FileSystemException('refused');
    return box == V2Box.downloads && areFilesRefused
        ? await super.readWith(box, mapDownloadsBoxAlone) as R
        : super.readWith(box, map);
  }

  @override
  Future<R> readAsideWith<R>(
    V2Box box,
    String file,
    R Function(V2BoxSnapshot snapshot) map,
  ) {
    reads.add(file);
    return super.readAsideWith(box, file, map);
  }
}

void main() {
  late V2Install v2;
  late AppDatabase db;
  late Preferences prefs;
  late _Secure secure;
  late _Legacy legacy;
  late _Reader reader;
  late bool areFoldersKnown;

  /// Where the app is killed: at a read, or while it writes.
  late ImportStep? killedAtReadOf;
  late ImportStep? killedInWritesOf;

  setUp(() async {
    final root = Directory.systemTemp.createTempSync('v2_try_again_');
    addTearDown(() => root.deleteSync(recursive: true));
    v2 = await V2Install.write(root);
    db = AppDatabase.memory();
    addTearDown(db.close);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    prefs = await Preferences.open();
    secure = _Secure();
    legacy = _Legacy(v2);
    reader = _Reader(v2.support);
    areFoldersKnown = true;
    killedAtReadOf = killedInWritesOf = null;
  });

  V2Importer importer({
    int at = _later,
    KeyRingStore? ring,
    Preferences? settings,
    int launch = 1,
  }) => V2Importer(
    db: db,
    prefs: settings ?? prefs,
    secure: ring ?? secure,
    copies: SecretCopies.among(settings ?? prefs),
    v2Directory: v2.support,
    legacyPrefs: legacy,
    downloadFolders: () async => areFoldersKnown
        ? v2.foldersFor(settings ?? prefs)
        : throw const FileSystemException('unknown'),
    clock: () => DateTime.fromMillisecondsSinceEpoch(at),
    debugReader: reader,
    debugLaunch: launch,
    debugBeforeParse: (step) =>
        step == killedAtReadOf ? throw const _Kill() : null,
    debugAfterBatch: (step, _) =>
        step == killedInWritesOf ? throw const _Kill() : null,
    debugDelay: (_) async {},
  );

  Future<void> import({Set<ImportStep> lacks = const {}}) async {
    await importer(at: _imported).run();
    final missing = await importer().missing();
    expect(missing.steps, lacks, reason: 'what the test begins with');
  }

  /// Every row of the database, by its table, and the settings, and the secure
  /// store.
  Future<Map<String, Object?>> look({bool butForAttempts = false}) async {
    final tables = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite%'",
        )
        .map((row) => row.read<String>('name'))
        .get();
    return {
      for (final table in tables)
        table: [
          for (final row
              in await db
                  .customSelect('SELECT * FROM "$table" ORDER BY 1, 2')
                  .get())
            {...row.data}..removeWhere(
              (name, _) => butForAttempts && name == 'parse_attempts',
            ),
        ],
      'settings': {for (final name in prefs.names) name: prefs.peekRaw(name)},
      'secure': {...secure.values},
    };
  }

  /// The parts in which [before] and what is there now differ, by name.
  Future<Set<String>> changedSince(
    Map<String, Object?> before, {
    bool butForAttempts = false,
  }) async {
    final now = await look(butForAttempts: butForAttempts);
    return {
      for (final part in {...before.keys, ...now.keys})
        if (!const DeepCollectionEquality().equals(before[part], now[part]))
          part,
    };
  }

  Future<ImportCheckpointRow> checkpointOf(ImportStep step) => (db.select(
    db.importCheckpoints,
  )..where((t) => t.step.equals(step.name))).getSingle();

  Future<List<Object?>> notesOf(ImportStep step) async =>
      jsonDecode((await checkpointOf(step)).notesJson) as List<Object?>;

  Matcher bringing(Set<ImportStep> steps, {Set<ImportStep> lacks = const {}}) =>
      isA<ImportRetry>()
          .having((it) => it.brought, 'brought', steps)
          .having((it) => it.missing.steps, 'missing', lacks)
          .having((it) => it.trouble, 'trouble', isNull)
          .having((it) => it.hasChanged, 'hasChanged', isTrue);

  Matcher changingNothing({Set<ImportStep> lacks = const {}}) =>
      isA<ImportRetry>()
          .having((it) => it.brought, 'brought', isEmpty)
          .having((it) => it.missing.steps, 'missing', lacks)
          .having((it) => it.hasChanged, 'hasChanged', isFalse);

  test(
    'where nothing is missing it reads nothing and changes nothing',
    () async {
      await import();
      final before = await look();
      reader.reads.clear();

      expect(await importer().tryAgain(), changingNothing());

      expect(reader.reads, isEmpty);
      expect(await changedSince(before), isEmpty);
    },
  );

  test('while the import isn\'t over it does nothing', () async {
    killedInWritesOf = ImportStep.library;
    await expectLater(importer().run(), throwsA(isA<V2ImportException>()));
    killedInWritesOf = null;
    final before = await look();

    expect((await importer().tryAgain()).hasChanged, isFalse);

    expect(await changedSince(before), isEmpty);
  });

  test('two presses are one try', () async {
    reader.refused = {V2Box.library};
    await import(lacks: {ImportStep.library});
    reader
      ..refused = const {}
      ..reads.clear();
    final it = importer();

    final answers = await Future.wait([it.tryAgain(), it.tryAgain()]);

    expect(answers.first, same(answers.last));
    expect(answers.first, bringing({ImportStep.library}));
    expect(reader.reads, [V2Box.library.fileName]);
  });

  group('a try that brings nothing leaves the import as it was:', () {
    const stepsOf = {
      V2Box.settings: {
        ImportStep.settings,
        ImportStep.secrets,
        ImportStep.downloads,
      },
      V2Box.history: {ImportStep.history},
      V2Box.library: {ImportStep.library},
      V2Box.extensionData: {ImportStep.extensionData},
    };
    for (final MapEntry(key: box, value: lacks) in stepsOf.entries) {
      test('${box.fileName} is refused again', () async {
        reader.refused = {box};
        await import(lacks: lacks);
        final before = await look();
        // The downloads that it lacks are here, and their folder is unknown
        // still. That this is noted again is all that may be new.
        final isAlone = lacks.length == 1;

        for (var time = 0; time < 5; time++) {
          final retry = await importer().tryAgain();
          expect(retry.missing.steps, lacks);
          expect(retry.trouble, isNull);
          expect(retry.hasChanged, isFalse);
        }

        expect(await changedSince(before), {
          if (!isAlone) 'import_checkpoints',
        });
        // It was not given up for good by the many tries.
        reader.refused = const {};
        expect(await importer().tryAgain(), bringing(lacks));
      });
    }

    test('killed while it reads, at the next start nothing is asked, and after '
        'three kills it still can be tried', () async {
      reader.refused = {V2Box.history};
      await import(lacks: {ImportStep.history});
      reader.refused = const {};
      final before = await look(butForAttempts: true);

      killedAtReadOf = ImportStep.history;
      for (var time = 0; time < 3; time++) {
        final retry = await importer().tryAgain();
        expect(retry.trouble, isNotNull);
        expect(retry.hasChanged, isFalse);
        // The next start.
        expect(importer().peekDone(), isTrue);
        expect(await importer().status(), ImportStatus.done);
        await importer().run();
        expect(
          await changedSince(before, butForAttempts: true),
          isEmpty,
          reason: 'after ${time + 1} kills',
        );
      }
      killedAtReadOf = null;

      // Three reads ended the app, so this one isn't made.
      reader.reads.clear();
      expect(
        await importer().tryAgain(),
        changingNothing(lacks: {ImportStep.history}),
      );
      expect(reader.reads, isEmpty);
      // Whoever presses once more wants it.
      expect(await importer().tryAgain(), bringing({ImportStep.history}));
    });

    for (final (step, box) in [
      (ImportStep.history, V2Box.history),
      (ImportStep.library, V2Box.library),
      (ImportStep.extensionData, V2Box.extensionData),
    ]) {
      test('killed while it writes the ${step.name}', () async {
        reader.refused = {box};
        await import(lacks: {step});
        reader.refused = const {};
        final before = await look();

        killedInWritesOf = step;
        final retry = await importer().tryAgain();
        expect(retry.trouble, isNotNull);
        expect(retry.missing.steps, {step});
        expect(retry.hasChanged, isFalse);
        expect(await changedSince(before), isEmpty);

        killedInWritesOf = null;
        await importer().run();
        expect(await importer().tryAgain(), bringing({step}));
      });
    }

    test('a part that fails keeps those that came before it', () async {
      reader.refused = {V2Box.history, V2Box.library};
      await import(lacks: {ImportStep.history, ImportStep.library});
      reader.refused = const {};
      killedInWritesOf = ImportStep.library;

      final retry = await importer().tryAgain();

      expect(retry.brought, {ImportStep.history});
      expect(retry.missing.steps, {ImportStep.library});
      expect((retry.hasChanged, retry.trouble != null), (true, true));
      killedInWritesOf = null;
      expect(await importer().tryAgain(), bringing({ImportStep.library}));
    });

    test('nor does it keep those that come after it away', () async {
      reader.refused = {V2Box.history, V2Box.library};
      await import(lacks: {ImportStep.history, ImportStep.library});
      reader.refused = const {};
      killedInWritesOf = ImportStep.history;

      final retry = await importer().tryAgain();

      expect(retry.brought, {ImportStep.library});
      expect(retry.missing.steps, {ImportStep.history});
      expect((retry.hasChanged, retry.trouble != null), (true, true));
    });
  });

  test('a sync that was joined since hears of each part that came, though the '
      'next one ended the app', () async {
    reader.refused = {V2Box.history, V2Box.library};
    await import(lacks: {ImportStep.history, ImportStep.library});
    reader.refused = const {};
    await db.transaction(() => ChangeLog.of(db).noteRead());
    Future<int> marksOf(PortableKind kind) async =>
        (await db
                .customSelect(
                  "SELECT count(*) AS n FROM change_marks WHERE kind = '${kind.name}'",
                )
                .getSingle())
            .read<int>('n');
    expect(await marksOf(PortableKind.title), 0);

    killedInWritesOf = ImportStep.library;
    await importer().tryAgain();

    final titles = await db.select(db.historyEntries).get();
    expect(await marksOf(PortableKind.title), titles.length);
    expect(await marksOf(PortableKind.bookmark), 0);
  });

  group('the settings', () {
    const lacks = {
      ImportStep.settings,
      ImportStep.secrets,
      ImportStep.downloads,
    };
    setUp(() async {
      reader.refused = {V2Box.settings};
      await import(lacks: lacks);
      reader.refused = const {};
    });

    test('are as old as the import where v2 kept no time, and one that '
        'another device has put back stays so', () async {
      await db.transaction(
        () =>
            ChangeLog.of(db)
                .deleted(PortableKind.setting, [PrefKeys.themeMode.name]),
      );

      expect(await importer().tryAgain(), bringing(lacks));

      expect(prefs.containsRaw(PrefKeys.themeMode.name), isFalse);
      expect(prefs.peekRaw('language'), 'kn');
      final searches = await db.select(db.searchHistory).get();
      final marks = await db.select(db.episodeWatchOverrides).get();
      expect(searches, isNotEmpty);
      expect(marks, isNotEmpty);
      expect(
        [
          for (final it in searches) it.usedAtMs,
          for (final it in marks) it.updatedAtMs,
        ].max,
        lessThanOrEqualTo(_imported),
      );
    });

    group('where the system refuses in silence', () {
      setUp(() {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
      });

      test('are asked for at the next launch, and nothing is left of it when '
          'they are there', () async {
        expect(await importer().tryAgain(), bringing(lacks));
        const asks = 'its settings have to be on the disk after launch ';
        expect(await notesOf(ImportStep.settings), contains(startsWith(asks)));
        expect((await importer().missing()).steps, isEmpty);

        final next = await Preferences.open();
        expect(
          (await importer(settings: next, launch: 2).missing()).steps,
          isEmpty,
        );
        expect(
          await notesOf(ImportStep.settings),
          isNot(contains(startsWith(asks))),
        );
      });

      test('are missing again at the next launch when they are not, and '
          'come', () async {
        await importer().tryAgain();
        // Nothing of it got to the disk.
        SharedPreferencesAsyncPlatform.instance =
            InMemorySharedPreferencesAsync.empty();
        final next = await Preferences.open();
        await next.set(PrefKeys.v2ImportVersion, V2Importer.version);
        final it = importer(settings: next, launch: 2);
        expect((await it.missing()).steps, {ImportStep.settings});
        // A sync takes what isn't there any more for deleted here.
        await db.transaction(
          () => ChangeLog.of(db).deleted(PortableKind.setting, ['language']),
        );

        expect(await it.tryAgain(), bringing({ImportStep.settings}));

        expect(next.peekRaw('language'), 'kn');
      });
    });
  });

  test('what was made and deleted in v3 stays deleted, though v2 had it '
      'too', () async {
    reader.refused = {V2Box.library, V2Box.history};
    await import(lacks: {ImportStep.library, ImportStep.history});
    final bookmarks = BookmarkStore(db);
    await bookmarks.add(
      Bookmark(
        url: V2Install.bookmark,
        title: 'Of v3',
        posterUrl: '',
        contentType: 'movie',
        addedAtMs: _later,
      ),
    );
    await bookmarks.remove(V2Install.bookmark);
    reader.refused = const {};

    await importer().tryAgain();

    final there = await db.select(db.bookmarks).get();
    expect(there, hasLength(2));
    expect(there.map((row) => row.url), isNot(contains(V2Install.bookmark)));
    expect(
      await notesOf(ImportStep.library),
      contains(endsWith(': entries that were deleted in v3 left out: 1')),
    );
  });

  group('downloads whose state nobody could read', () {
    Future<Map<String, DownloadRecord>> rows() async => {
      for (final it in await DownloadRecordStore(db).all()) it.taskId: it,
    };

    // The usual folder is known by the record of the unfinished one, so nothing
    // but the film in the chosen one is looked for at a wrong place.
    const later = V2Install.inChosen, deleted = V2Install.inUsual;
    for (final (what, begin, mend) in [
      (
        'for want of their folders',
        () => areFoldersKnown = false,
        () => areFoldersKnown = true,
      ),
      (
        'for want of their files',
        () => reader.areFilesRefused = true,
        () => reader.areFilesRefused = false,
      ),
    ]) {
      test('$what: they learn it, and one that was deleted in v3 stays '
          'deleted', () async {
        begin();
        await import(lacks: {ImportStep.downloads});
        final store = DownloadRecordStore(db);
        final before = await rows();
        expect(before, hasLength(4));
        final there = DownloadFile(V2Install.pathIn(v2.chosenFolder, later));
        expect(before[later]!.file, isNot(there));
        await store.remove(deleted);
        // Somebody has gone on with this one since.
        await store.setState(V2Install.unfinished, DownloadPhase.queued);
        final ofSeries = before[V2Install.ofSeries];
        mend();

        expect(await importer().tryAgain(), bringing({ImportStep.downloads}));

        final now = await rows();
        expect(now.keys, before.keys.toSet()..remove(deleted));
        final film = now[later]!;
        expect(film.phase, DownloadPhase.done);
        expect(film.file, there);
        expect(film.title, before[later]!.title);
        expect(now[V2Install.unfinished]!.phase, DownloadPhase.queued);
        expect(now[V2Install.ofSeries]!.key, ofSeries!.key);
        expect(await importer().hasReadDownloads(), isTrue);
      });
    }

    test('without the box the films came by the names of their files: they get '
        'their titles, and no second row', () async {
      for (final (id, folder) in [
        (V2Install.inChosen, v2.chosenFolder),
        (V2Install.inUsual, v2.usualFolder),
      ]) {
        final path = p.join(folder, 'Skystream', id, '$id.mkv');
        writeV2Files(
          androidFolders(data: p.dirname(v2.support.path)),
          records: [v2Record(v2Task(id, path: path), V2TaskStatus.complete)],
        );
      }
      reader.refused = {V2Box.downloads};
      await import(lacks: {ImportStep.downloads});
      final before = await rows();
      expect(before.keys, {V2Install.inChosen, V2Install.inUsual});
      reader.refused = const {};

      expect(await importer().tryAgain(), bringing({ImportStep.downloads}));

      final now = await rows();
      expect(now.keys, containsAll(before.keys));
      for (final id in before.keys) {
        expect(now[id]!.title.url, V2Install.film(id).url, reason: id);
        expect(now[id]!.file, before[id]!.file, reason: id);
      }
      expect(now.keys, contains(V2Install.unfinished));
      final titles = await db.select(db.downloadTitles).get();
      expect(titles.map((row) => row.titleUrl).toSet(), {
        for (final it in now.values) it.title.url,
      }, reason: 'the names of files are gone with the rows that had them');
    });
  });

  group('the extensions', () {
    Future<void> uninstall(String name) async {
      await ExtensionPluginStore(db)
          .setUninstalled(ExtensionIds.skyStream(name));
      // As the app does it: the copy that v2 had is v3's.
      Directory(p.join(v2.support.path, 'extensions/plugin', name))
          .deleteSync(recursive: true);
    }

    Future<Set<String>> installed() async => {
      for (final row in await db.select(db.extensionPlugins).get())
        if (row.installedVersion != null) row.packageName,
    };

    test('that came without v2\'s own preferences get the rest, and one that '
        'was removed in v3 stays removed', () async {
      legacy.isTorn = true;
      await import(lacks: {ImportStep.extensions});
      expect(await installed(), containsAll([V2Install.alpha, V2Install.beta]));
      await uninstall(V2Install.beta);
      await ExtensionPluginStore(db)
          .setEnabled(ExtensionIds.skyStream(V2Install.alpha), false);
      final before = await installed();
      legacy.isTorn = false;

      expect(await importer().tryAgain(), bringing({ImportStep.extensions}));

      expect(await installed(), containsAll(before));
      expect(await installed(), isNot(contains(V2Install.beta)));
      final alpha = await ExtensionPluginStore(db)
          .get(ExtensionIds.skyStream(V2Install.alpha));
      expect(alpha!.enabled, isFalse);
      final repositories = await db.select(db.extensionRepositories).get();
      expect(
        repositories.map((row) => row.url),
        containsAll([V2Install.repository, V2Install.cloudRepository]),
      );
      expect(prefs.peek(PrefKeys.cloudStreamEnabled), isFalse);
    });

    test(
      'of which one list could not be read come once it can, and a '
      'repository or an add-on that was removed in v3 stays removed',
      () async {
        final list = File(
          p.join(v2.support.path, 'extensions/cloudstream/installed.json'),
        );
        final whole = list.readAsStringSync();
        list.writeAsStringSync('[{"info":');
        await import(lacks: {ImportStep.extensions});
        final repositories = ExtensionRepositoryStore(db);
        await repositories.setState(
          ExtensionSystem.skystream,
          V2Install.repository,
          ExtensionRepository.removedState,
        );
        // An add-on goes with its row, and so do the settings of a scraper that was
        // emptied: nothing says that they were there.
        final addons = await (db.delete(
          db.extensionRepositories,
        )..where((t) => t.system.equals(ExtensionSystem.stremio.name))).go();
        expect(addons, isPositive);
        Expression<bool> isOfNuvio($ExtensionDataTable t) =>
            t.key.like('nuvio/%');
        final settings = await (db.delete(
          db.extensionData,
        )..where(isOfNuvio)).go();
        expect(settings, isPositive);
        await uninstall(V2Install.alpha);
        final before = await installed();
        Future<Set<(String, String, String)>> known() async => {
          for (final row in await db.select(db.extensionRepositories).get())
            (row.system, row.url, row.state),
        };
        final repositoriesBefore = await known();
        list.writeAsStringSync(whole);

        expect(await importer().tryAgain(), bringing({ImportStep.extensions}));

        expect((await installed()).difference(before), hasLength(1));
        expect(await installed(), isNot(contains(V2Install.alpha)));
        expect(await known(), repositoriesBefore);
        expect(
          await (db.select(db.extensionData)..where(isOfNuvio)).get(),
          isEmpty,
        );
      },
    );

    group('get the settings that had not come,', () {
      const alpha = V2Install.alpha;
      final id = ExtensionIds.skyStream(alpha);
      const stranger = 'https://stranger.test/index.json';

      Future<bool> hasV2s(String package) async {
        final rows = await db.select(db.extensionData).get();
        return rows.any(
          (row) =>
              ExtensionDataStore.skyStreamOwners(package).contains(row.owner) &&
              !row.key.startsWith('/'),
        );
      }

      setUp(() async {
        reader.refused = {V2Box.extensionData};
        await import(lacks: {ImportStep.extensionData});
        reader.refused = const {};
        expect(await hasV2s(alpha), isFalse);
      });

      Future<void> tryIt() async => expect(
        await importer().tryAgain(),
        bringing({ImportStep.extensionData}),
      );

      /// What a crash leaves of an install from [stranger]: the settings are
      /// set aside, the files are replaced or not, and no row was written.
      Future<void> crash() async {
        final stamp = await readStamp(db, alpha);
        await db.transaction(
          () => takeSettings(db, id, stamp, to: stranger, atMs: _later),
        );
      }

      Future<void> settle({required bool isFromBefore}) async => expect(
        await ExtensionDataStore(db).settle(
          id,
          files: () async => (
            isOfRow: false,
            address: isFromBefore ? V2Install.repository : stranger,
          ),
        ),
        isTrue,
      );

      test('those that v2 had installed', () async {
        await tryIt();
        expect(await hasV2s(alpha), isTrue);
        expect(await hasV2s(V2Install.beta), isTrue);
      });

      test('but not while an install from another address is open', () async {
        await crash();
        await tryIt();
        expect(await hasV2s(alpha), isFalse);
        expect(await hasV2s(V2Install.beta), isTrue, reason: 'the others do');
      });

      test('but not when the files turned out to be the other '
          "address's", () async {
        await crash();
        await settle(isFromBefore: false);
        await tryIt();
        expect(await hasV2s(alpha), isFalse);
      });

      test(
        'and so they do when the files turned out to be the old ones',
        () async {
          await crash();
          await settle(isFromBefore: true);
          await tryIt();
          expect(await hasV2s(alpha), isTrue);
        },
      );

      test('also one without an address that was updated from the repository '
          'it is of', () async {
        final it = ExtensionIds.skyStream(V2Install.beta);
        final data = ExtensionDataStore(db);
        await data.replacing(
          it,
          repositoryUrl: V2Install.repository,
          install: () => ExtensionCatalogStore(db).apply(
            ExtensionCatalogWrite(
              system: ExtensionSystem.skystream,
              at: DateTime.fromMillisecondsSinceEpoch(_later, isUtc: true),
              installs: [
                ExtensionPluginInstall(
                  id: it,
                  expectedVersion: '3',
                  expectedRepositoryUrl: null,
                  version: '4',
                  repositoryUrl: V2Install.repository,
                ),
              ],
            ),
          ),
          isWritten: (applied) => applied.installed.contains(it),
        );
        final stamp = await readStamp(db, V2Install.beta);
        expect(stamp!.address, isNot(kImportedStamp));
        expect(stamp.atMs, _imported);

        await tryIt();

        expect(await hasV2s(V2Install.beta), isTrue);
      });
    });
  });

  group('the sign-ins', () {
    const trakt = SecureKeys.traktAccessToken, mal = SecureKeys.malAccessToken;
    const debrid = SecureKeys.debridApiKey;
    late TrackerSyncStore marks;
    setUp(() => marks = TrackerSyncStore(db));

    test('that nobody could say anything of come when the store answers, and '
        'one that was deleted since does not', () async {
      // "Not now", and v3 in use: a row of its own is enough.
      importer(at: _imported).postpone();
      await SearchHistoryStore(db).add('of v3');
      secure.answers = false;
      await import(lacks: {ImportStep.secrets});
      expect(secure.values, isEmpty);
      secure.answers = true;
      await marks.write('mal', 'account', 'left');

      expect(await importer().tryAgain(), bringing({ImportStep.secrets}));

      expect(secure.values.containsKey(trakt), isTrue);
      expect(secure.values.containsKey(debrid), isTrue);
      expect(secure.values.containsKey(mal), isFalse);
    });

    test(
      'bring what v2 had still to tell the trackers, which went while nobody '
      'was signed in, but not beside one of v3',
      () async {
        importer(at: _imported).postpone();
        await SearchHistoryStore(db).add('of v3');
        secure.answers = false;
        await import(lacks: {ImportStep.secrets});
        secure.answers = true;
        Future<String?> queue() => marks.read(
          TrackerSyncStore.outboxService,
          TrackerSyncStore.outboxKey,
        );
        final ofV2 = await queue();
        expect(ofV2, isNotNull);
        Future<void> goes() => marks.write(
          TrackerSyncStore.outboxService,
          TrackerSyncStore.outboxKey,
          null,
        );
        for (final service in ['trakt', 'simkl', 'mal', 'anilist']) {
          await marks.write(service, 'account', 'none');
        }
        await goes();
        final before = {...secure.values};

        expect(await importer().tryAgain(), bringing({ImportStep.secrets}));
        expect(await queue(), ofV2);

        // The same, with somebody signed in.
        await goes();
        secure.values
          ..clear()
          ..addAll(before);
        await db
            .into(db.importCheckpoints)
            .insertOnConflictUpdate(
              (await checkpointOf(ImportStep.secrets)).copyWith(
                outcome: Value(BoxReadOutcome.unreadable.name),
                notesJson: '[]',
              ),
            );
        await marks.write('mal', 'account', 'of v3');

        expect(await importer().tryAgain(), bringing({ImportStep.secrets}));
        expect(secure.values.keys, contains(trakt));
        expect(await queue(), isNull);
      },
    );

    group('that had not come at all', () {
      setUp(() async {
        reader.refused = {V2Box.settings};
        await import(
          lacks: {
            ImportStep.settings,
            ImportStep.secrets,
            ImportStep.downloads,
          },
        );
        reader.refused = const {};
      });

      test('come where v3 has only noted that nobody is signed in, and the '
          'note goes', () async {
        for (final service in ['trakt', 'simkl', 'mal', 'anilist']) {
          await marks.write(service, 'account', 'none');
        }
        await prefs.set(PrefKeys.debridMark, 'off');

        await importer().tryAgain();

        expect(secure.values.keys.toSet(), SecureKeys.v2.toSet());
        for (final service in ['trakt', 'simkl', 'mal', 'anilist']) {
          expect(await marks.read(service, 'account'), isNull, reason: service);
        }
        expect(prefs.peek(PrefKeys.debridMark), isNull);
      });

      test('come whole or not at all: beside a part of one of v3 there is '
          'none of v2, nor where the store does not say', () async {
        const traktNames = {
          trakt,
          SecureKeys.traktRefreshToken,
          SecureKeys.traktTokenExpiresAt,
        };
        const debridNames = {
          debrid,
          SecureKeys.debridProvider,
          SecureKeys.debridUsername,
        };
        const malNames = {mal, SecureKeys.malRefreshToken};
        // The app was ended while somebody signed in. The marks still say that
        // nobody is.
        await marks.write('trakt', 'account', 'none');
        await prefs.set(PrefKeys.debridMark, 'off');
        secure.values[SecureKeys.traktRefreshToken] = 'of v3';
        secure.values[SecureKeys.debridProvider] = 'of v3';
        secure.kept = {SecureKeys.malRefreshToken};

        final retry = await importer().tryAgain();

        expect(retry.missing.steps, {ImportStep.secrets});
        expect(
          secure.values.keys.toSet(),
          SecureKeys.v2.toSet()
            ..removeAll({...traktNames, ...debridNames, ...malNames})
            ..addAll({SecureKeys.traktRefreshToken, SecureKeys.debridProvider}),
        );
        expect(await marks.read('trakt', 'account'), 'none');
        expect(prefs.peek(PrefKeys.debridMark), 'off');

        secure.kept = const {};
        expect(await importer().tryAgain(), bringing({ImportStep.secrets}));
        expect(secure.values.keys, containsAll(malNames));
        expect(secure.values.keys, isNot(contains(trakt)));
      });

      test(
        'leave out the password of an account for subtitles that has another '
        'name in v3, or none any more',
        () async {
          await prefs.set(PrefKeys.playerOsUser, '');

          await importer().tryAgain();

          expect(
            secure.values.keys.toSet(),
            SecureKeys.v2.toSet()..remove(SecureKeys.playerOsPass),
          );
        },
      );

      test(
        'are left out where another program holds the file of the store, for '
        'a password may have been changed since',
        () async {
          secure.isHeld = true;

          final retry = await importer().tryAgain();

          expect(retry.missing.steps, {ImportStep.secrets});
          final copies = SecretCopies.among(prefs);
          expect([for (final name in SecureKeys.v2) ?copies[name]], isEmpty);
          secure.isHeld = false;
          expect(await importer().tryAgain(), bringing({ImportStep.secrets}));
        },
      );

      test('come as plain copies where the store refuses every call', () async {
        secure.refuses = true;

        expect(
          await importer().tryAgain(),
          bringing({
            ImportStep.settings,
            ImportStep.secrets,
            ImportStep.downloads,
          }),
        );

        expect(secure.values, isEmpty);
        final copies = SecretCopies.among(prefs);
        for (final name in SecureKeys.v2) {
          expect(copies[name], isNotEmpty, reason: name);
        }
      });

      test(
        'come whole where the store is locked in the middle of one',
        () async {
          for (final service in ['trakt', 'simkl', 'mal', 'anilist']) {
            await marks.write(service, 'account', 'none');
          }
          // The first name of the first of them.
          secure.takes = 1;

          await importer().tryAgain();

          final copies = SecretCopies.among(prefs);
          for (final names in [
            {
              trakt,
              SecureKeys.traktRefreshToken,
              SecureKeys.traktTokenExpiresAt,
            },
            {mal, SecureKeys.malRefreshToken},
            {debrid, SecureKeys.debridProvider, SecureKeys.debridUsername},
          ]) {
            expect(
              names.where(
                (name) => (secure.values[name] ?? copies[name]) == null,
              ),
              isEmpty,
            );
          }
          expect(secure.values, hasLength(1));
        },
      );

      test(
        'come once the key ring is open that was left locked in this launch',
        () async {
          secure.answers = false;
          final ring = KeyRingStore(secure);
          await expectLater(
            ring.read(trakt),
            throwsA(isA<PlatformException>()),
          );
          secure.answers = true;

          await importer(ring: ring).tryAgain();

          expect(secure.values.keys.toSet(), SecureKeys.v2.toSet());
        },
      );

      test('stay out where somebody has signed out, and the queue for the '
          'trackers too', () async {
        for (final service in ['trakt', 'simkl', 'mal', 'anilist']) {
          await marks.write(service, 'account', 'left');
        }
        await prefs.set(PrefKeys.debridMark, 'off:cleared');

        await importer().tryAgain();

        expect(
          secure.values.keys.toSet().intersection({trakt, mal, debrid}),
          isEmpty,
        );
        expect(await marks.read('trakt', 'account'), 'left');
        expect(prefs.peek(PrefKeys.debridMark), 'off:cleared');
        expect(
          await marks.read(
            TrackerSyncStore.outboxService,
            TrackerSyncStore.outboxKey,
          ),
          isNull,
        );
      });
    });
  });

  group('the copies that v2 had moved aside are read', () {
    String aside(int at) => '${V2Box.library.fileName}.hive.corrupt-$at';

    /// A box with [count] bookmarks, as a copy that v2 moved aside at [at].
    Future<void> writeAside(int at, int count) async {
      final scratch = Directory.systemTemp.createTempSync('v2_aside_');
      addTearDown(() => scratch.deleteSync(recursive: true));
      await writeHiveBox(scratch, V2Box.library.fileName, {
        for (var i = 0; i < count; i++)
          'key-$i': libraryRow('https://site.test/aside/$at/$i'),
      });
      hiveFile(
        scratch,
        V2Box.library.fileName,
      ).copySync(p.join(v2.support.path, aside(at)));
    }

    void tear(File file) =>
        file.writeAsBytesSync(List.filled(4096, 0xFF), flush: true);

    test('where the box itself gives nothing: the newest that can be '
        'read', () async {
      tear(hiveFile(v2.support, V2Box.library.fileName));
      await writeAside(1000, 1);
      await writeAside(2000, 2);
      await writeAside(3000, 3);
      tear(File(p.join(v2.support.path, aside(3000))));
      await import(lacks: {ImportStep.library});
      reader.reads.clear();

      final retry = await importer().tryAgain();
      expect(retry, bringing({ImportStep.library}));
      expect(retry.notWhole, {ImportStep.library});

      expect(reader.reads, [V2Box.library.fileName, aside(3000), aside(2000)]);
      expect(await db.select(db.bookmarks).get(), hasLength(2));
      expect(
        await notesOf(ImportStep.library),
        contains('from a copy that v2 had moved aside'),
      );
    });

    test('and not where nobody can say what is in the box, which may be read '
        'the next time', () async {
      reader.refused = {V2Box.library, V2Box.downloads};
      const lacks = {ImportStep.library, ImportStep.downloads};
      await writeAside(1000, 1);
      hiveFile(v2.support, V2Box.downloads.fileName).copySync(
        p.join(
          v2.support.path,
          '${V2Box.downloads.fileName}.hive.corrupt-1000',
        ),
      );
      await import(lacks: lacks);
      final before = await look();
      reader.reads.clear();

      expect(await importer().tryAgain(), changingNothing(lacks: lacks));

      expect(reader.reads, contains(V2Box.library.fileName));
      expect(reader.reads, contains(V2Box.downloads.fileName));
      expect(reader.reads.where((file) => file.contains('corrupt')), isEmpty);
      expect(await changedSince(before), isEmpty);
      reader.refused = const {};
      final retry = await importer().tryAgain();
      expect(retry, bringing(lacks));
      expect(retry.notWhole, isEmpty);
    });

    test('and not where it can be read by now', () async {
      reader.refused = {V2Box.library};
      await writeAside(1000, 1);
      await import(lacks: {ImportStep.library});
      reader
        ..refused = const {}
        ..reads.clear();

      expect(await importer().tryAgain(), bringing({ImportStep.library}));

      expect(reader.reads, [V2Box.library.fileName]);
      expect(await db.select(db.bookmarks).get(), hasLength(3));
    });

    test('and where neither the box nor a copy is there any more, the step is '
        'settled, and is not called whole', () async {
      reader.refused = {V2Box.library, V2Box.settings};
      const lacks = {
        ImportStep.settings,
        ImportStep.secrets,
        ImportStep.library,
        ImportStep.downloads,
      };
      await import(lacks: lacks);
      reader.refused = const {};
      final box = hiveFile(v2.support, V2Box.library.fileName);
      box.deleteSync();

      final retry = await importer().tryAgain();

      expect(retry, bringing(lacks));
      expect(retry.notWhole, {ImportStep.library});
      expect(await db.select(db.bookmarks).get(), isEmpty);
    });

    test('and a reset that deletes the boxes settles their steps, and leaves '
        'the others', () async {
      reader.refused = {V2Box.library, V2Box.settings, V2Box.extensionData};
      await import(
        lacks: {
          ImportStep.settings,
          ImportStep.secrets,
          ImportStep.library,
          ImportStep.extensionData,
          ImportStep.downloads,
        },
      );
      reader.refused = const {};
      await writeAside(1000, 1);

      await importer().forget({V2Box.library, V2Box.history, V2Box.settings});

      expect((await importer().missing()).steps, {
        ImportStep.extensionData,
        ImportStep.downloads,
      });
      expect(await reader.asidesOf(V2Box.library), isEmpty);
      expect(
        await importer().tryAgain(),
        bringing({ImportStep.extensionData, ImportStep.downloads}),
      );
      expect(await db.select(db.bookmarks).get(), isEmpty);
    });

    test('and nothing changes where none can be read', () async {
      tear(hiveFile(v2.support, V2Box.library.fileName));
      await writeAside(1000, 1);
      tear(File(p.join(v2.support.path, aside(1000))));
      await import(lacks: {ImportStep.library});
      final before = await look();

      expect(
        await importer().tryAgain(),
        changingNothing(lacks: {ImportStep.library}),
      );

      expect(await changedSince(before), isEmpty);
    });
  });
}
