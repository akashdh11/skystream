import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/db/app_database.dart'
    show ExtensionPluginsCompanion;

import '../support/full_disk.dart';
import '../support/hive_fixtures.dart';
import '../support/v2_downloads.dart';

// What stops an import and what doesn't (plan 7A, R3, R5 and R10), what it
// notes of the losses that a person can mend (R7 and R9), and one that is put
// off ("Not now").

const int _now = 1750000000000;

class _Legacy implements LegacyPrefsSource {
  _Legacy(this.values);
  final Map<String, Object?> values;

  @override
  Future<Object?> get(String key) async => values[key];
}

/// v2's store of preferences while its file is torn: opening it fails, so every
/// question does.
class _Torn extends _Legacy {
  _Torn(super.values);
  bool isTorn = true;

  @override
  Future<Object?> get(String key) async {
    if (isTorn) throw const FormatException('made-up text of a setting');
    return super.get(key);
  }
}

class _Secure implements SecureStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// A secure store as Android's: it says once whether it lost entries.
class _Losing extends _Secure implements SecureStoreLosses {
  _Losing(this.answer);

  /// What it says to that, once; afterwards it is no.
  Future<bool> Function() answer;
  final List<String> asked = [];

  @override
  Future<bool> haveEntriesBeenLost() {
    asked.add('losses');
    final now = answer;
    answer = () async => false;
    return now();
  }

  @override
  Future<String?> read(String key) {
    asked.add('read');
    return super.read(key);
  }
}

/// A secure store that never answers.
class _Silent implements SecureStore {
  int questions = 0;

  Future<T> _ask<T>() {
    questions++;
    return Completer<T>().future;
  }

  @override
  Future<String?> read(String key) => _ask();

  @override
  Future<void> write(String key, String value) => _ask();

  @override
  Future<void> delete(String key) => _ask();
}

/// [_store], which takes no secret any more.
class _Refuser implements SecureStore, SecureStoreLosses {
  _Refuser(this._store);
  final _Losing _store;

  @override
  Future<bool> haveEntriesBeenLost() => _store.haveEntriesBeenLost();

  @override
  Future<String?> read(String key) => _store.read(key);

  @override
  Future<void> write(String key, String value) => throw StateError('made up');

  @override
  Future<void> delete(String key) => _store.delete(key);
}

/// A secure store that takes nothing and has nothing, as on Linux without a key
/// ring.
class _NoStore implements SecureStore {
  @override
  Future<String?> read(String key) => throw StateError('made up');

  @override
  Future<void> write(String key, String value) => throw StateError('made up');

  @override
  Future<void> delete(String key) => throw StateError('made up');
}

/// Preferences in memory that don't take the name [refused] while there is one,
/// and don't answer for the name [unanswered].
base class _Refusing extends InMemorySharedPreferencesAsync {
  _Refusing() : super.empty();

  String? refused;
  String? unanswered;
  final Completer<void> isAsked = Completer<void>();

  @override
  Future<bool> setInt(String key, int value, SharedPreferencesOptions options) {
    if (key == unanswered) {
      isAsked.complete();
      return Completer<bool>().future;
    }
    if (key == refused) throw const FileSystemException('x', 'y');
    return super.setInt(key, value, options);
  }

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) {
    if (key == refused) {
      throw const FileSystemException('x', 'y', OSError('z', 28));
    }
    return super.setString(key, value, options);
  }
}

/// A reader that fails a test which reads a box.
class _NoReader extends V2BoxReader {
  _NoReader(super.dir);

  @override
  Future<R> readWith<R>(V2Box box, R Function(V2BoxSnapshot snapshot) map) =>
      fail('it reads ${box.fileName}');
}

/// A reader that the system refuses every box.
class _Refused extends V2BoxReader {
  _Refused(super.dir);

  @override
  Future<R> readWith<R>(
    V2Box box,
    R Function(V2BoxSnapshot snapshot) map,
  ) async => throw const FileSystemException('x', 'y', OSError('z', 13));
}

/// A reader that holds the first read until [release].
class _GatedReader extends V2BoxReader {
  _GatedReader(super.dir);

  final Completer<void> reached = Completer<void>();
  final Completer<void> _released = Completer<void>();

  void release() => _released.complete();

  @override
  Future<R> readWith<R>(
    V2Box box,
    R Function(V2BoxSnapshot snapshot) map,
  ) async {
    if (!reached.isCompleted) {
      reached.complete();
      await _released.future;
    }
    return super.readWith(box, map);
  }
}

void main() {
  late Directory dir;
  late AppDatabase db;
  late _Refusing platform;
  late Preferences prefs;
  late List<String> logs;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('v2_importer_trouble_');
    addTearDown(() => dir.deleteSync(recursive: true));
    db = AppDatabase.memory();
    addTearDown(db.close);
    SharedPreferencesAsyncPlatform.instance = platform = _Refusing();
    prefs = await Preferences.open();
    logs = [];
  });

  V2Importer importer({
    V2BoxReader? reader,
    LegacyPrefsSource? legacy,
    SecureStore? secure,
    void Function()? pause,
  }) => V2Importer(
    db: db,
    prefs: prefs,
    secure: secure ?? _Secure(),
    copies: SecretCopies.among(prefs),
    v2Directory: dir,
    legacyPrefs: legacy,
    log: (level, message) => logs.add('${level.name}: $message'),
    clock: () => DateTime.fromMillisecondsSinceEpoch(_now),
    debugReader: reader,
    debugDelay: (_) async => pause?.call(),
    debugPatience: 1,
  );

  /// Closes [database], which may never have opened: that fails its close too.
  Future<void> closed(AppDatabase database) =>
      database.close().then((_) {}, onError: (Object _) {});

  Future<int> count(String table) async =>
      (await db.customSelect('SELECT count(*) AS n FROM $table').getSingle())
          .read<int>('n');

  Future<V2ImportException> failureOf(Future<Object?> run) async {
    try {
      await run;
    } on V2ImportException catch (error) {
      return error;
    }
    fail('it did not fail');
  }

  /// The folder that v2 has for the extension [name], with [record] in it.
  void folder(String name, String? record, {String file = 'meta.json'}) {
    final path = p.join(dir.path, 'extensions', 'plugin', name);
    Directory(path).createSync(recursive: true);
    File(p.join(path, 'plugin.js')).writeAsStringSync('// made up');
    if (record != null) File(p.join(path, file)).writeAsStringSync(record);
  }

  String recordOf(String name) =>
      jsonEncode({'packageName': name, 'name': name, 'version': 1});

  group('why it failed', () {
    test('is no room before anything else, then whether it was in a step', () {
      const full = FileSystemException('x', 'y', OSError('z', 28));
      const other = FileSystemException('x', 'y', OSError('z', 13));
      V2ImportTrouble of(ImportStep? step, Object cause) =>
          V2ImportException(step, 'made up', cause).reason;

      expect(of(ImportStep.history, full), V2ImportTrouble.noRoom);
      expect(of(null, full), V2ImportTrouble.noRoom);
      expect(of(ImportStep.history, other), V2ImportTrouble.other);
      expect(of(null, other), V2ImportTrouble.outsideSteps);
    }, testOn: '!windows');

    // A step that has far more rows than the database may still grow by.
    const many = 3000;
    final boxes = <ImportStep, (String, Map<String, Object?> Function())>{
      ImportStep.settings: (
        'settings_box',
        () => {
          'episode_watch_overrides_v1':
              '{${[for (var i = 0; i < many; i++) '"mark-$i-${'x' * 40}":true'].join(',')}}',
        },
      ),
      ImportStep.history: (
        'history_box',
        () => {
          for (var i = 0; i < many; i++)
            'https://site.test/title/$i': historyRow(i),
        },
      ),
      ImportStep.library: (
        'library_box',
        () => {
          for (var i = 0; i < many; i++)
            'key-$i': libraryRow('https://site.test/library/$i'),
        },
      ),
      ImportStep.downloads: (
        'download_metadata_box',
        () => {for (var i = 0; i < many; i++) '$i': v2BoxFilm('Film $i')},
      ),
      ImportStep.extensionData: (
        'extension_data_box',
        () => {for (var i = 0; i < many; i++) 'com.a.one:$i': 'x' * 50},
      ),
    };
    const tables = {
      ImportStep.settings: 'episode_watch_overrides',
      ImportStep.history: 'history_entries',
      ImportStep.library: 'bookmarks',
      ImportStep.downloads: 'download_records',
      ImportStep.extensionData: 'extension_data',
      ImportStep.extensions: 'extension_repositories',
    };
    for (final MapEntry(key: step, value: table) in tables.entries) {
      test('is no room when the device is full in the ${step.name} step, and '
          'with room the import goes on', () async {
        if (boxes[step] case (final name, final content)?) {
          await writeHiveBox(dir, name, content());
        } else {
          await writeHiveBox(dir, 'settings_box', {});
        }
        final legacy = _Legacy({
          if (step == ImportStep.extensions)
            'extension_repo_urls': [
              for (var i = 0; i < many; i++) 'https://repo-$i.test/index.json',
            ],
        });
        final pages = (await db.customSelect('PRAGMA page_count').getSingle())
            .read<int>('page_count');
        await db.customStatement('PRAGMA max_page_count = ${pages + 8}');

        final error = await failureOf(importer(legacy: legacy).run());

        expect((error.step, error.reason), (step, V2ImportTrouble.noRoom));
        expect(await count(table), 0);
        expect(await importer().nextStep(), step, reason: 'nothing given up');
        await db.customStatement('PRAGMA max_page_count = 1000000');
        final report = await importer(legacy: legacy).run();
        expect(report.verified, isTrue);
        expect(await count(table), greaterThan(900));
        expect((await importer().missing()).isEmpty, isTrue);
      });
    }
  });

  test('it is no room, too, when the database only says that it could not be '
      'opened, and the device has none', () async {
    final file = Directory(p.join(dir.path, 'no.db'))..createSync();
    db = AppDatabase.open(File(file.path));
    addTearDown(() => closed(db));
    for (final isFull in [true, false]) {
      final error = await (FullDisk()..isFull = isFull).run(
        () => failureOf(importer().run()),
      );
      expect(error.step, isNull);
      expect(
        error.reason,
        isFull ? V2ImportTrouble.noRoom : V2ImportTrouble.outsideSteps,
      );
      expect(logs.last.endsWith(': the device has no room'), isFull);
    }
  });

  // The preferences show a value whose write failed as if it were there, for as
  // long as the app runs. The next launch reads the disk.
  for (final (step, name) in [
    (ImportStep.settings, PrefKeys.themeMode.name),
    (ImportStep.extensions, PrefKeys.nuvioTmdbApiKey.name),
  ]) {
    test(
      'a value of the ${step.name} step whose write failed is written by the '
      'next try, also in the same launch',
      () async {
        await writeHiveBox(dir, 'settings_box', {'theme_mode': 'dark'});
        final legacy = _Legacy({'nuvio_tmdb_api_key': 'made-up'});
        platform.refused = name;
        final error = await failureOf(importer(legacy: legacy).run());
        expect(error.step, step);
        expect(prefs.containsRaw(name), isTrue, reason: 'only seemingly');
        platform.refused = null;

        await importer(legacy: legacy).run();

        final nextLaunch = await Preferences.open();
        expect(nextLaunch.containsRaw(name), isTrue);
        expect(nextLaunch.peek(PrefKeys.themeMode), 'dark');
        expect(nextLaunch.peek(PrefKeys.nuvioTmdbApiKey) == 'made-up', isTrue);
      },
    );
  }

  // Settings that are brought twice would undo what a person did in between.
  group('settings that were brought before their step failed', () {
    // More rows than the database may still grow by.
    const many = 3000;

    Future<void> fails(ImportStep step, _Legacy legacy) async {
      final pages = (await db.customSelect('PRAGMA page_count').getSingle())
          .read<int>('page_count');
      await db.customStatement('PRAGMA max_page_count = ${pages + 8}');
      final error = await failureOf(importer(legacy: legacy).run());
      expect((error.step, error.reason), (step, V2ImportTrouble.noRoom));
      await db.customStatement('PRAGMA max_page_count = 1000000');
    }

    test('do not come again: what was taken back since stays away, and what '
        'was changed stays', () async {
      await writeHiveBox(dir, 'settings_box', {
        'theme_mode': 'dark',
        'subtitle_size': 26.0,
        'player_seek_duration': 30,
        'episode_watch_overrides_v1':
            '{${[for (var i = 0; i < many; i++) '"mark-$i-${'x' * 40}":true'].join(',')}}',
      });
      final before = {...prefs.names};
      await fails(ImportStep.settings, _Legacy({}));
      final brought = prefs.names.difference(before);
      expect(prefs.peek(PrefKeys.themeMode), 'dark');

      // "Not now"; then, in the next launch, a person at the settings.
      prefs = await Preferences.open();
      await prefs.setRaw(PrefKeys.themeMode.name, null);
      final others = brought.difference({
        PrefKeys.themeMode.name,
        PrefKeys.v2SettingsBrought.name,
      });
      expect(others, hasLength(2));
      await prefs.setRaw(others.first, 7);

      prefs = await Preferences.open();
      final report = await importer().run();

      prefs = await Preferences.open();
      expect(prefs.containsRaw(PrefKeys.themeMode.name), isFalse);
      expect(prefs.peekRaw(others.first), 7);
      expect(prefs.containsRaw(others.last), isTrue);
      expect(await count('episode_watch_overrides'), greaterThan(900));
      final step = report.steps[ImportStep.settings]!;
      expect(step.verified, isTrue);
      expect(step.notes, contains("settings of v3 kept over v2's: 2"));
      expect((await importer().missing()).isEmpty, isTrue);
    });

    test("nor do the extensions' own", () async {
      await writeHiveBox(dir, 'settings_box', {});
      final legacy = _Legacy({
        'nuvio_tmdb_api_key': 'made-up',
        'cloudstream_enabled_v1': false,
        'extension_repo_urls': [
          for (var i = 0; i < many; i++) 'https://repo-$i.test/index.json',
        ],
      });
      await fails(ImportStep.extensions, legacy);
      await prefs.setRaw(PrefKeys.nuvioTmdbApiKey.name, null);

      prefs = await Preferences.open();
      await importer(legacy: legacy).run();

      prefs = await Preferences.open();
      expect(prefs.containsRaw(PrefKeys.nuvioTmdbApiKey.name), isFalse);
      expect(prefs.peek(PrefKeys.cloudStreamEnabled), isFalse);
    });
  });

  // iOS and macOS take a setting, write it down a while later, and tell nobody
  // when they can't.
  group('settings that the system never saved', () {
    final legacy = _Legacy({
      'nuvio_tmdb_api_key': 'made-up',
      'cloudstream_enabled_v1': false,
    });

    setUp(() async {
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await writeHiveBox(dir, 'settings_box', {
        'theme_mode': 'dark',
        'trakt_access_token': 'made-up',
        'search_history': ['a query'],
      });
    });

    /// The next launch, of an app whose settings are those of before the import.
    Future<void> launchWithout() async {
      SharedPreferencesAsyncPlatform.instance = platform = _Refusing();
      prefs = await Preferences.open();
    }

    for (final system in [TargetPlatform.iOS, TargetPlatform.macOS]) {
      test('come once more on ${system.name}, and nothing else does', () async {
        debugDefaultTargetPlatformOverride = system;
        final secure = _Secure();
        await importer(legacy: legacy, secure: secure).run();
        final all = prefs.names;
        // What a person does while the app runs is in the database at once.
        await db.customStatement('DELETE FROM search_history');
        secure.values.clear();

        await launchWithout();
        final report = await importer(legacy: legacy, secure: secure).run();

        expect(prefs.names, all);
        expect(prefs.peek(PrefKeys.themeMode), 'dark');
        expect(prefs.peek(PrefKeys.cloudStreamEnabled), isFalse);
        expect(prefs.peek(PrefKeys.nuvioTmdbApiKey) == 'made-up', isTrue);
        expect(await count('search_history'), 0);
        expect(secure.values, isEmpty);
        expect(report.verified, isTrue);
        expect((await importer().missing()).isEmpty, isTrue);
      });
    }

    test('are only those without the mark: what a person has taken back stays '
        'away', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await importer(legacy: legacy).run();
      for (final name in [
        PrefKeys.themeMode.name,
        PrefKeys.nuvioTmdbApiKey.name,
        PrefKeys.v2ImportVersion.name,
      ]) {
        await prefs.setRaw(name, null);
      }

      prefs = await Preferences.open();
      await importer(reader: _NoReader(dir), legacy: legacy).run();

      expect(prefs.containsRaw(PrefKeys.themeMode.name), isFalse);
      expect(prefs.containsRaw(PrefKeys.nuvioTmdbApiKey.name), isFalse);
      expect(importer().peekDone(), isTrue);
    });

    test('are left alone where the system says when it can not save', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await importer(legacy: legacy).run();
      await launchWithout();
      await importer(reader: _NoReader(dir), legacy: legacy).run();
      expect(prefs.names, {PrefKeys.v2ImportVersion.name});
    });

    test('are named as missing when v2 can not be read again', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await importer(legacy: legacy).run();
      final before = await db
          .customSelect(
            "SELECT updated_at_ms AS at FROM import_checkpoints WHERE step = 'settings'",
          )
          .getSingle();

      await launchWithout();
      var pauses = 0;
      final report = await importer(
        reader: _Refused(dir),
        legacy: _Torn({}),
        pause: () => pauses++,
      ).run();

      expect(pauses, 2);
      expect(report.steps, hasLength(ImportStep.values.length));
      final missing = await importer().missing();
      expect(missing.steps, {ImportStep.settings, ImportStep.extensions});
      expect(missing.givenUpByUser, isEmpty);
      final after = await db
          .customSelect(
            "SELECT updated_at_ms AS at FROM import_checkpoints WHERE step = 'settings'",
          )
          .getSingle();
      expect(after.data, before.data);
      expect(importer().peekDone(), isTrue);
    });
  });

  // On Windows and Linux the settings lie in one file, which the app writes
  // itself ([SettingsFileStore]).
  group('the file of the settings', () {
    late FullDisk disk;
    late File file;

    Future<Preferences> nextLaunch() {
      SharedPreferencesAsyncPlatform.instance = SettingsFileStore(
        () async => dir,
      );
      return Preferences.open();
    }

    setUp(() async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      disk = FullDisk();
      prefs = await nextLaunch();
      file = File(p.join(dir.path, 'skystream_preferences.json'));
    });

    for (final step in [
      ImportStep.settings,
      ImportStep.secrets,
      ImportStep.extensions,
    ]) {
      test('without room in the ${step.name} step nothing is given up, and '
          'with room the import goes on', () async {
        await writeHiveBox(dir, 'settings_box', {
          'theme_mode': 'dark',
          'trakt_access_token': 'made-up',
        });
        final legacy = _Legacy({'cloudstream_enabled_v1': false});
        final secure = _NoStore();
        final error = await disk.run(
          () => failureOf(
            importer(legacy: legacy, secure: secure).run(
              onProgress: (it) => disk.isFull = disk.isFull || it.step == step,
            ),
          ),
        );
        expect((error.step, error.reason), (step, V2ImportTrouble.noRoom));
        expect(await importer().nextStep(), step);

        disk.isFull = false;
        prefs = await nextLaunch();
        await importer(legacy: legacy, secure: secure).run();

        prefs = await nextLaunch();
        expect(prefs.peek(PrefKeys.themeMode), 'dark');
        expect(prefs.peek(PrefKeys.cloudStreamEnabled), isFalse);
        final copy = SecretCopies.among(prefs)['trakt_access_token'];
        expect(copy == 'made-up', isTrue);
        expect((await importer().missing()).isEmpty, isTrue);
      });
    }

    test('without room at the very end, and after it, loses nothing: the next '
        'launch marks the import done, and reads nothing for it', () async {
      await writeHiveBox(dir, 'settings_box', {'theme_mode': 'dark'});
      await disk.run(() async {
        final report = await importer().run(
          onProgress: (it) {
            if (it.step == ImportStep.extensions && it.fraction == 1) {
              disk.isFull = true;
            }
          },
        );
        expect(report.verified, isTrue);
        // Start-up's own count, for one.
        await expectLater(
          prefs.set(PrefKeys.v2ImportInterruptedLaunches, 1),
          throwsA(predicate<Object>(isNoRoom)),
        );
      });

      expect(logs.where((it) => it.startsWith('warning')), [
        'warning: v2 import: the import is over, but that could not be saved '
            '(FileSystemException); the next launch does it',
      ]);
      disk.isFull = false;
      prefs = await nextLaunch();
      expect(prefs.peek(PrefKeys.themeMode), 'dark');
      expect(importer().peekDone(), isFalse);
      expect(await importer().status(), ImportStatus.interrupted);
      expect(await importer().nextStep(), isNull);
      await importer(reader: _NoReader(dir)).run();
      prefs = await nextLaunch();
      expect(importer().peekDone(), isTrue);
    });

    // "Reset settings" leaves the same: whoever asked for it gets none of it
    // back, and no sign-in that was ended since.
    test('damaged past reading after the import, or deleted, is not filled '
        'again from v2', () async {
      await writeHiveBox(dir, 'settings_box', {
        'theme_mode': 'dark',
        'trakt_access_token': 'made-up',
      });
      final legacy = _Legacy({'cloudstream_enabled_v1': false});
      final secure = _NoStore();
      await importer(legacy: legacy, secure: secure).run();
      final copy = SecretCopies.among(prefs)['trakt_access_token'];
      expect(copy == 'made-up', isTrue);

      for (final lose in [
        () => file.writeAsStringSync('{"theme_mo'),
        file.deleteSync,
      ]) {
        lose();
        prefs = await nextLaunch();
        expect(prefs.names, isEmpty);
        await importer(
          reader: _NoReader(dir),
          legacy: legacy,
          secure: secure,
        ).run();

        prefs = await nextLaunch();
        expect(importer().peekDone(), isTrue);
        expect(prefs.names, {PrefKeys.v2ImportVersion.name});
      }
    });
  });

  // What comes after the last step fails nothing (7A-R5).
  group('at the very end', () {
    Future<void> expectTheNextLaunchToMarkIt() async {
      prefs = await Preferences.open();
      expect(importer().peekDone(), isFalse);
      await importer(reader: _NoReader(dir)).run();
      expect((await Preferences.open()).peek(PrefKeys.v2ImportVersion), 1);
      expect(await count('bookmarks'), 1);
    }

    setUp(
      () => writeHiveBox(dir, 'library_box', {
        'key': libraryRow('https://site.test/library/0'),
      }),
    );

    test('a marker that is refused is a line in the log', () async {
      platform.refused = PrefKeys.v2ImportVersion.name;

      final report = await importer().run();

      expect(report.verified, isTrue);
      expect(logs.where((it) => it.startsWith('warning')), [
        'warning: v2 import: the import is over, but that could not be saved '
            '(FileSystemException); the next launch does it',
      ]);
      platform.refused = null;
      await expectTheNextLaunchToMarkIt();
    });

    test('an app that is killed before the marker is there imports nothing '
        'again', () async {
      platform.unanswered = PrefKeys.v2ImportVersion.name;
      unawaited(importer().run());
      await platform.isAsked.future;
      platform.unanswered = null;

      await expectTheNextLaunchToMarkIt();
    });
  });

  group('the secure store', () {
    final secrets = {
      for (final name in ['trakt_access_token', 'debrid_api_key'])
        name: 'made-up-$name',
    };

    test('that never answers is asked once, and the secrets stay plain as v2 '
        'had them', () async {
      await writeHiveBox(dir, 'settings_box', secrets);
      final store = _Silent();

      final report = await importer(secure: store).run();

      expect(store.questions, 1);
      final step = report.steps[ImportStep.secrets]!;
      expect((step.written, step.verified), (2, true));
      final copies = SecretCopies.among(prefs);
      for (final MapEntry(:key, :value) in secrets.entries) {
        expect(copies[key] == value, isTrue, reason: key);
      }
      expect((await importer().missing()).isEmpty, isTrue);
    });

    test('that never answers after v3 was in use leaves a sign-in out, and '
        'says so', () async {
      await writeHiveBox(dir, 'settings_box', secrets);
      await SearchHistoryStore(db).add('made up');
      final store = _Silent();

      await importer(secure: store).run();

      expect(store.questions, 1);
      final copies = SecretCopies.among(prefs);
      expect(secrets.keys.where((key) => copies[key] != null), isEmpty);
      expect((await importer().missing()).steps, {ImportStep.secrets});
    });

    test('is asked for what it lost before anything else, and once: the answer '
        'outlives a step that fails (7A-R9)', () async {
      await writeHiveBox(dir, 'settings_box', secrets);
      final store = _Losing(() async => true);
      final refused = _Refuser(store);
      platform.refused = 'trakt_access_token';
      final error = await failureOf(importer(secure: refused).run());
      expect(error.step, ImportStep.secrets);
      expect(store.asked.first, 'losses');
      expect((await importer().missing()).signInsLost, isFalse);
      platform.refused = null;

      await importer(secure: store).run();

      final missing = await importer().missing();
      expect(missing.signInsLost, isTrue);
      expect(missing.steps, isEmpty);
    });

    // It has read the box and asked the store by then, so it has a row, and v3
    // is used without what it brings ("Not now").
    group('whose step failed on its way', () {
      const sign = {
        'trakt_access_token': 'made-up-access',
        'trakt_refresh_token': 'made-up-refresh',
      };
      late _Losing store;

      setUp(() async {
        await writeHiveBox(dir, 'settings_box', sign);
        store = _Losing(() async => false);
        platform.refused = 'trakt_access_token';
        final error = await failureOf(importer(secure: _Refuser(store)).run());
        expect(error.step, ImportStep.secrets);
        expect(store.asked, contains('read'));
        platform.refused = null;
        prefs = await Preferences.open();
        final marks = TrackerSyncStore(db);
        await marks.warm();
        expect(marks.secretsImported, isFalse, reason: 'nobody looks yet');
        await SearchHistoryStore(db).add('made up');
      });

      test("gets v2's sign-in with the next run", () async {
        await importer(secure: store).run();

        expect(mapEquals(store.values, sign), isTrue);
        expect((await importer().missing()).isEmpty, isTrue);
      });

      test('gets none that the person has ended meanwhile, and calls none '
          'missing', () async {
        await TrackerSyncStore(db).write('trakt', 'account', 'none');

        final report = await importer(secure: store).run();

        expect(store.values, isEmpty);
        expect(report.steps[ImportStep.secrets]!.notes, [
          "sign-ins of v3 kept over v2's: 2",
        ]);
        expect((await importer().missing()).isEmpty, isTrue);
      });
    });

    for (final (answer, name) in [
      (() async => false, 'no'),
      (() async => throw StateError('made up'), 'an error'),
      (() => Completer<bool>().future, 'no answer'),
    ]) {
      test('lost nothing when it says $name', () async {
        await writeHiveBox(dir, 'settings_box', secrets);
        final store = _Losing(answer);

        await importer(secure: store).run();

        expect((await importer().missing()).isEmpty, isTrue);
        expect(store.values.length, 2, reason: 'it is asked all the same');
      });
    }
  });

  // A crash of v2's can leave the file half-written on Windows and Linux.
  group("v2's own preferences", () {
    const switches = [
      PrefKeys.cloudStreamEnabled,
      PrefKeys.nuvioEnabled,
      PrefKeys.cloudStreamHomeProvider,
      PrefKeys.nuvioTmdbApiKey,
    ];

    setUp(() async {
      await writeHiveBox(dir, 'library_box', {});
      folder('com.a.one', recordOf('com.a.one'));
    });

    test('that can not be read at all cost no extension that lies in its '
        'folder, and the person is told', () async {
      await prefs.set(PrefKeys.nuvioEnabled, false);

      final report = await importer(legacy: _Torn({})).run();

      final plugin = await db.select(db.extensionPlugins).getSingle();
      expect(plugin.packageName, 'com.a.one');
      expect(report.steps[ImportStep.extensions]!.verified, isTrue);
      expect(importer().peekDone(), isTrue);
      expect((await importer().missing()).steps, {ImportStep.extensions});
      expect(prefs.peek(PrefKeys.nuvioEnabled), isFalse);
      expect(
        [
          for (final key in switches)
            if (prefs.containsRaw(key.name)) key.name,
        ],
        [PrefKeys.nuvioEnabled.name],
        reason: 'nobody read them, so nothing is written',
      );
      expect(logs.join(), isNot(contains('made-up text')));
    });

    test('that fail for a moment are asked again', () async {
      final legacy = _Torn({
        'extension_repo_urls': ['https://repo.test/index.json'],
        'nuvio_enabled_v1': false,
      });

      await importer(legacy: legacy, pause: () => legacy.isTorn = false).run();

      expect(await count('extension_repositories'), 1);
      expect(prefs.peek(PrefKeys.nuvioEnabled), isFalse);
      expect((await importer().missing()).isEmpty, isTrue);
    });
  });

  // A person can install them again, so they are counted (7A-R7).
  group('extensions that can not be taken over', () {
    Map<String, Object?> entry(String name, String file) => {
      'repositoryUrl': 'https://repo.test/repo.json',
      'info': {'internalName': name, 'name': name, 'url': 'x', 'version': 1},
      'file': file,
    };

    setUp(() async {
      await writeHiveBox(dir, 'library_box', {});
      folder('com.a.good', recordOf('com.a.good'));
      final root = Directory(p.join(dir.path, 'extensions', 'cloudstream'))
        ..createSync(recursive: true);
      File(p.join(root.path, 'good.cs3')).writeAsStringSync('made up');
      File(p.join(root.path, 'installed.json')).writeAsStringSync(
        jsonEncode([
          entry('Good', 'good.cs3'),
          entry('Gone', 'gone.cs3'),
          // It was installed twice, and one of the two is there.
          entry('Good', 'gone.cs3'),
          'no entry',
        ]),
      );
      folder('com.a.torn', '{"packageName": "com.a.to');
      folder('com.a.nameless', '{"version": 1}', file: 'plugin.json');
      // Neither of these was an extension to v2.
      folder('com.a.nothing', null);
      folder('.tmp-install-com.a.new-1', '{');
    });

    test('are counted in the last step, whatever the reason', () async {
      final report = await importer().run();

      final step = report.steps[ImportStep.extensions]!;
      expect(step.notes, [
        // The second copy of one that is there is among those whose file is gone.
        'skipped (a plugin whose record does not read): 2',
        'skipped (a CloudStream extension whose file is gone or can not be read): 2',
        'skipped (a CloudStream extension whose entry does not read): 1',
        'extensions that have to be installed again: 4',
        // For a try later on: what somebody sets from now on is newer.
        startsWith('the time of the stamps on the settings: '),
      ]);
      expect((step.skipped, step.verified), (5, true));
      final missing = await importer().missing();
      expect(missing.extensionsToInstall, 4);
      expect(missing.steps, isEmpty);
      expect(missing.isEmpty, isFalse);
      expect(await count('extension_plugins'), 2);
    });

    test('are none any more once v3 has installed them, but one that it only '
        'saw in a repository is', () async {
      Future<void> plugin(String system, String name, String? version) => db
          .into(db.extensionPlugins)
          .insert(
            ExtensionPluginsCompanion.insert(
              system: system,
              packageName: name,
              installedVersion: Value(version),
            ),
          );
      await plugin('skystream', 'com.a.torn', '2');
      await plugin('skystream', 'com.a.nameless', null);

      await importer().run();

      expect((await importer().missing()).extensionsToInstall, 3);
    });

    test('are a missing part when nobody can say which they were, after a second '
        'look; the rest of the step comes', () async {
      File(p.join(dir.path, 'extensions', 'cloudstream', 'installed.json'))
          .writeAsStringSync('[{"info":');
      final legacy = _Legacy({
        'extension_repo_urls': ['https://repo.test/repo.json'],
      });
      var pauses = 0;
      final report = await importer(
        legacy: legacy,
        pause: () => pauses++,
      ).run();

      expect(pauses, 1);
      final step = report.steps[ImportStep.extensions]!;
      expect(step.verified, isTrue);
      expect(
        step.notes.last,
        'nobody can say which extensions v2 had installed: a folder or a list '
        'of them could not be read',
      );
      final missing = await importer().missing();
      expect(missing.steps, {ImportStep.extensions});
      expect(missing.extensionsToInstall, 2);
      expect(await count('extension_plugins'), 1);
      expect(await count('extension_repositories'), 1);
      expect(importer().peekDone(), isTrue);
    });
  });

  test(
    'a list of extensions that reads at the second look is no missing part',
    () async {
      await writeHiveBox(dir, 'settings_box', {'theme_mode': 'dark'});
      final list = File(
        p.join(dir.path, 'extensions', 'cloudstream', 'installed.json'),
      )..createSync(recursive: true);
      list.writeAsStringSync('[{"info":');

      final report = await importer(pause: () => list.writeAsStringSync('[]'))
          .run();

      expect(report.steps[ImportStep.extensions]!.notes, isEmpty);
      expect((await importer().missing()).isEmpty, isTrue);
    },
  );

  test('a folder of v2 that can not be listed is not an install without v2: '
      'nothing is marked done, and the next run brings all', () async {
    await writeHiveBox(dir, 'settings_box', {'theme_mode': 'dark'});
    addTearDown(() => Process.runSync('chmod', ['755', dir.path]));
    Process.runSync('chmod', ['000', dir.path]);
    try {
      dir.listSync();
      markTestSkipped('the folder lists despite chmod 000 (root?)');
      return;
    } on FileSystemException {
      // As intended.
    }

    final error = await failureOf(importer().run());
    expect((error.step, error.reason), (null, V2ImportTrouble.outsideSteps));
    expect(importer().peekDone(), isFalse);

    Process.runSync('chmod', ['755', dir.path]);
    await importer().run();
    expect(prefs.peek(PrefKeys.themeMode), 'dark');
    expect(importer().peekDone(), isTrue);
  }, skip: Platform.isWindows ? 'chmod has no effect on Windows' : false);

  group('put off', () {
    test('it writes nothing, and only for this process: the next run brings '
        'all', () async {
      await writeHiveBox(dir, 'library_box', {
        'key': libraryRow('https://site.test/library/0'),
      });
      final it = importer();
      expect(it.isPostponed, isFalse);

      it.postpone();

      expect(it.isPostponed, isTrue);
      expect(await count('import_checkpoints'), 0);
      expect(it.peekDone(), isFalse);
      expect(await it.status(), ImportStatus.pending);
      expect(importer().isPostponed, isTrue, reason: "the app's root anew");
      prefs = await Preferences.open();
      expect(importer().isPostponed, isFalse, reason: 'the next launch asks');
      expect(it.isPostponed, isTrue);

      await it.run();

      expect(it.isPostponed, isFalse);
      expect(it.peekDone(), isTrue);
      expect(await count('bookmarks'), 1);
    });

    test('a run that goes on is still waited for', () async {
      await writeHiveBox(dir, 'library_box', {
        'key': libraryRow('https://site.test/library/0'),
      });
      final reader = _GatedReader(dir);
      final it = importer(reader: reader);
      final run = it.run();
      await reader.reached.future;

      it.postpone();

      expect(it.isPostponed, isFalse);
      reader.release();
      await run;
      expect(it.peekDone(), isTrue);
    });
  });
}
