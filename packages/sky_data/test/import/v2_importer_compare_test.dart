import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor, BatchedStatements;
import 'package:drift/native.dart' show NativeDatabase, SqliteException;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_core/sky_core.dart' show DownloadPhase, ExtensionSystem;
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/db/value_free_errors.dart' show ValueFreeErrors;

import '../support/v2_install.dart';

// The test that finds the next fault of its kind (plan 7A, Task 1, M9).
//
// One install of v2 is imported cleanly: that is the measure. Then the import
// fails in one step after the other, and what a person has at the end, the
// whole database, all settings and the whole secure store, is laid beside the
// measure:
// - after "Continue" only that step's part may be missing, and what the plan
//   says follows from it: [_parts] has it in words, one row for each step;
// - after "Not now", v3 in use and the next start, only what v3 wrote may be
//   different;
// - and so it is after "Continue", v3 in use and "Try again".
//
// The tables are the schema's own, so one that comes later is in it by itself.
// A difference is told by the names of the table, the row and its columns, and
// never by a value: there are sign-ins among them.

/// What the importer's clock reads in the first run, and in the measure's.
const int _now = 1750000000000;

/// When v3 is used after a "Not now", and when the next start is.
const int _later = _now + 1;
const int _nextDay = _now + 24 * 60 * 60 * 1000;

const String _settings = 'the settings';
const String _secure = 'the secure store';
const String _checkpoints = 'import_checkpoints';

/// The tables that nothing of v2 comes into. Whoever adds a table that belongs
/// here says so; any other has to get a row from [V2Install].
const Set<String> _notFromV2 = {
  'extension_repository_notes', // who added a repository in v3
  'home_snapshots', // Home's pictures of itself
  'http_cache_entries', // answers from the network
  'profiles', // v2 had one person per device
  'change_marks', // what came from v2 was changed before there were marks
  'collections',
  'collection_titles',
};

/// The times that say when the import ran, where it isn't one that v2's rows
/// get to stand before v3's. The next start is a day later than the measure, as
/// it is for a person, so there these read [_nextDay].
const Map<String, String> _timesOfTheRun = {
  _checkpoints: 'updated_at_ms',
  'extension_data': 'updated_at_ms',
  'extension_plugins': 'seen_at_ms',
  'extension_failures': 'failed_at_ms',
};

/// A device that runs full. Until it has room again it takes nothing, neither
/// into the database nor among the settings nor into the secure store; or, with
/// [fullAtTheEndOf], everything but the row that says that this step is done.
/// Then all that a step writes outside its transaction is there, and nothing of
/// the rest.
class _Device extends QueryInterceptor {
  bool isFull = false;
  ImportStep? fullAtTheEndOf;

  void hasRoomAgain() {
    isFull = false;
    fullAtTheEndOf = null;
  }

  void _write([String statement = '', List<Object?> args = const []]) {
    final step = fullAtTheEndOf;
    if (isFull ||
        step != null &&
            statement.contains(_checkpoints) &&
            args.contains(step.name) &&
            args.contains('done')) {
      throw SqliteException(extendedResultCode: 13, message: 'full');
    }
  }

  void takesSetting() {
    if (isFull) {
      throw FileSystemException(
        'full',
        null,
        OSError('', Platform.isWindows ? 112 : 28),
      );
    }
  }

  @override
  Future<int> runInsert(
    QueryExecutor on,
    String statement,
    List<Object?> args,
  ) {
    _write(statement, args);
    return super.runInsert(on, statement, args);
  }

  @override
  Future<int> runUpdate(
    QueryExecutor on,
    String statement,
    List<Object?> args,
  ) {
    _write(statement, args);
    return super.runUpdate(on, statement, args);
  }

  @override
  Future<int> runDelete(
    QueryExecutor on,
    String statement,
    List<Object?> args,
  ) {
    _write(statement, args);
    return super.runDelete(on, statement, args);
  }

  @override
  Future<void> runBatched(QueryExecutor on, BatchedStatements statements) {
    _write();
    return super.runBatched(on, statements);
  }
}

/// The settings on [_device].
base class _Store extends InMemorySharedPreferencesAsync {
  _Store(this._device) : super.empty();
  final _Device _device;

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async {
    _device.takesSetting();
    return super.setString(key, value, options);
  }

  @override
  Future<bool> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) async {
    _device.takesSetting();
    return super.setBool(key, value, options);
  }

  @override
  Future<bool> setInt(
    String key,
    int value,
    SharedPreferencesOptions options,
  ) async {
    _device.takesSetting();
    return super.setInt(key, value, options);
  }

  @override
  Future<bool> setDouble(
    String key,
    double value,
    SharedPreferencesOptions options,
  ) async {
    _device.takesSetting();
    return super.setDouble(key, value, options);
  }

  @override
  Future<bool> setStringList(
    String key,
    List<String> value,
    SharedPreferencesOptions options,
  ) async {
    _device.takesSetting();
    return super.setStringList(key, value, options);
  }
}

/// The secure store on [_device].
class _Secure implements SecureStore {
  _Secure(this._device);
  final _Device _device;
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    _device.takesSetting();
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}

typedef _Row = Map<String, Object?>;

/// All that a person has: each table's rows by their keys, and as two more
/// tables the settings and the secure store.
typedef _State = Map<String, Map<String, _Row>>;

/// A row that isn't as it was expected: missing, one too many, or other in
/// [columns].
typedef _Difference = ({
  String table,
  String key,
  bool isMissing,
  bool isExtra,
  Set<String> columns,
});

List<_Difference> _differences({
  required _State expected,
  required _State actual,
}) => [
  for (final table in {...expected.keys, ...actual.keys})
    for (final key in {...?expected[table]?.keys, ...?actual[table]?.keys})
      if ((expected[table]?[key], actual[table]?[key])
          case (final before, final now)
          when !const DeepCollectionEquality().equals(before, now))
        (
          table: table,
          key: key,
          isMissing: now == null,
          isExtra: before == null,
          columns: {
            if (before != null && now != null)
              for (final column in {...before.keys, ...now.keys})
                if (!const DeepCollectionEquality().equals(
                  before[column],
                  now[column],
                ))
                  column,
          },
        ),
];

/// [differences] in words, by names alone.
List<String> _named(Iterable<_Difference> differences) => [
  for (final it in differences)
    '${it.table}, ${it.key}: '
        '${it.isMissing
            ? 'missing'
            : it.isExtra
            ? 'one too many'
            : 'other in ${it.columns.join(', ')}'}',
];

/// A device with v3 on it, right after it was installed.
class _App {
  _App(this._v2, this.prefs, this._device, this.secure);

  static Future<_App> install(V2Install v2) async {
    final device = _Device();
    SharedPreferencesAsyncPlatform.instance = _Store(device);
    return _App(v2, await Preferences.open(), device, _Secure(device));
  }

  final V2Install _v2;
  final _Device _device;
  final _Secure secure;
  Preferences prefs;

  late final AppDatabase db = AppDatabase(
    NativeDatabase.memory()
        .interceptWith(_device)
        .interceptWith(ValueFreeErrors()),
  );

  /// The importer of this launch.
  late V2Importer importer = _importerAt(_now);

  V2Importer _importerAt(int at) => V2Importer(
    db: db,
    prefs: prefs,
    secure: secure,
    copies: SecretCopies.among(prefs),
    v2Directory: _v2.support,
    legacyPrefs: _v2,
    downloadFolders: () async => _v2.foldersFor(prefs),
    clock: () => DateTime.fromMillisecondsSinceEpoch(at),
    debugDelay: (_) async {},
  );

  /// Ends this launch and starts the next, [at] its time: of what this one had
  /// in memory nothing is left.
  Future<void> startAgain({required int at}) async {
    prefs = await Preferences.open();
    importer = _importerAt(at);
  }

  /// Runs an import that finds no room in [step]: from its beginning, or only
  /// when it is about to be done.
  Future<void> failIn(ImportStep step, {required bool atItsEnd}) async {
    if (atItsEnd) _device.fullAtTheEndOf = step;
    await expectLater(
      importer.run(
        onProgress: atItsEnd
            ? null
            : (it) => _device.isFull = _device.isFull || it.step == step,
      ),
      throwsA(
        isA<V2ImportException>()
            .having((e) => e.step, 'step', step)
            .having((e) => e.reason, 'reason', V2ImportTrouble.noRoom),
      ),
    );
    _device.hasRoomAgain();
  }

  /// All that is there. The settings are those on the disk.
  Future<_State> look() async {
    final state = <String, Map<String, _Row>>{};
    final tables = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite%'",
        )
        .map((row) => row.read<String>('name'))
        .get();
    for (final table in tables) {
      final columns = await db
          .customSelect('PRAGMA table_info("$table")')
          .map((row) => (row.read<int>('pk'), row.read<String>('name')))
          .get();
      final keys = [
        for (final (place, name) in columns.sortedBy<num>((it) => it.$1))
          if (place > 0) name,
      ];
      expect(keys, isNotEmpty, reason: 'the rows of $table have no key');
      final rows = await db.customSelect('SELECT * FROM "$table"').get();
      state[table] = {
        for (final row in rows)
          [for (final key in keys) '${row.data[key]}'].join(' | '): {
            ...row.data,
          },
      };
    }
    final onDisk = await Preferences.open();
    state[_settings] = {
      for (final name in onDisk.names)
        name: {
          'value': switch (onDisk.peekRaw(name)) {
            // The steps whose settings have come, in whatever order they did.
            final List<Object?> steps
                when name == PrefKeys.v2SettingsBrought.name =>
              steps.toSet(),
            final value => value,
          },
        },
    };
    state[_secure] = {
      for (final MapEntry(:key, :value) in secure.values.entries)
        key: {'value': value},
    };
    return state;
  }
}

/// What a step brings, and what else is other without it.
class _Part {
  const _Part(
    this.words,
    this.isRow, {
    this.isOutside,
    this.follows = 'nothing',
    this.isFollowing,
    this.missing = const {},
  });

  /// What it brings, and what the plan says follows when that doesn't come.
  final String words;
  final String follows;

  /// Whether this row of a table is one the step writes. They come in one
  /// transaction, so without the step all of them are missing.
  final bool Function(String table, String key) isRow;

  /// The same for what it writes beside the database, before that.
  final bool Function(String table, String key)? isOutside;

  final bool Function(_Difference it)? isFollowing;

  /// The steps besides itself of which the app says that something is missing.
  final Set<ImportStep> missing;
}

bool _isStampOrNuvio(String key) =>
    key.startsWith('/from/') || key.startsWith('nuvio/');

final Map<ImportStep, _Part> _parts = {
  ImportStep.settings: _Part(
    'the settings, the searches, the marks of the episodes and the queue for '
    'the trackers',
    (table, _) => const {
      'search_history',
      'episode_watch_overrides',
      'tracker_sync',
    }.contains(table),
    isOutside: (table, key) =>
        table == _settings && _v2.settings.containsKey(key),
    follows:
        'nobody knows the folder that the person had chosen for the '
        "downloads (R2: they count as missing too, and v2's own records of them "
        'stay), nor the website address they had given an extension',
    isFollowing: (it) => switch ((it.table, it.key)) {
      (_checkpoints, 'downloads') => it.columns.difference(const {
        'notes_json',
      }).isEmpty,
      ('download_records', V2Install.inChosen) =>
        it.columns.difference(_whereAFilmIs).isEmpty,
      ('extension_plugins', 'skystream | ${V2Install.alpha}') =>
        it.columns.difference(const {'custom_base_url'}).isEmpty,
      _ => false,
    },
    missing: {ImportStep.downloads},
  ),
  ImportStep.secrets: _Part(
    'the sign-ins',
    (_, _) => false,
    isOutside: (table, _) => table == _secure,
  ),
  ImportStep.history: _Part(
    'the titles and the episodes that were watched',
    (table, _) => const {'history_entries', 'episode_progress'}.contains(table),
  ),
  ImportStep.library: _Part(
    'the bookmarks',
    (table, _) => table == 'bookmarks',
  ),
  ImportStep.downloads: _Part(
    'the downloads and their titles',
    (table, _) => const {'download_records', 'download_titles'}.contains(table),
  ),
  ImportStep.extensionData: _Part(
    'what the extensions had saved',
    (table, key) => table == 'extension_data' && !_isStampOrNuvio(key),
  ),
  ImportStep.extensions: _Part(
    'the repositories, the extensions, their failures, whose settings are '
    "whose, and the settings of Nuvio's",
    (table, key) =>
        const {
          'extension_repositories',
          'extension_plugins',
          'extension_failures',
        }.contains(table) ||
        table == 'extension_data' && _isStampOrNuvio(key),
    isOutside: (table, key) =>
        table == _settings && V2Install.extensionSettings.containsKey(key),
    follows:
        "an extension's storage stays under the name that v2 had for it, "
        'for it moves once the extension is there',
    isFollowing: (it) =>
        it.table == 'extension_data' &&
        (it.isExtra && it.key.startsWith(V2Install.betaStorageInV2) ||
            it.isMissing && it.key.startsWith('${V2Install.beta}/')),
  ),
};

/// The columns of a download that tell of its file.
const Set<String> _whereAFilmIs = {
  'phase',
  'problem',
  'file_root',
  'file_path',
  'total_bytes',
  'received_bytes',
  'finished_at_ms',
};

late V2Install _v2;

void main() {
  late _State measure;

  /// v3 on a device of its own.
  Future<_App> install() async {
    final app = await _App.install(_v2);
    addTearDown(app.db.close);
    return app;
  }

  setUpAll(() async {
    final root = Directory.systemTemp.createTempSync('v2_importer_compare_');
    addTearDown(() => root.deleteSync(recursive: true));
    _v2 = await V2Install.write(root);
    final app = await install();
    final report = await app.importer.run();
    expect(report.verified, isTrue);
    expect((await app.importer.missing()).isEmpty, isTrue);
    measure = await app.look();
  });

  test('the measure has something in every table, and every sign-in and '
      'setting', () {
    expect({
      for (final MapEntry(key: table, value: rows) in measure.entries)
        if (rows.isEmpty) table,
    }, _notFromV2);
    expect(measure[_secure]!.keys, unorderedEquals(SecureKeys.v2));
    expect(
      measure[_settings]!.keys,
      containsAll([..._v2.settings.keys, ...V2Install.extensionSettings.keys]),
    );
    // The films are found where the settings say, and the storage has moved.
    expect(
      measure['download_records']![V2Install.inChosen]!['phase'],
      DownloadPhase.done.name,
    );
    expect(
      measure['extension_data']!.keys.where(
        (key) => key.startsWith('${V2Install.beta}/'),
      ),
      isNotEmpty,
    );
  });

  test('another clean import is the same to the last column', () async {
    final app = await install();
    await app.importer.run();
    expect(
      _named(_differences(expected: measure, actual: await app.look())),
      isEmpty,
    );
  });

  group('after "Continue"', () {
    for (final MapEntry(key: step, value: part) in _parts.entries) {
      for (final atItsEnd in [false, true]) {
        test('without the ${step.name} step, which failed at its '
            '${atItsEnd ? 'end' : 'beginning'}, only this is missing: '
            '${part.words}; and what follows: ${part.follows}', () async {
          final app = await install();
          await app.failIn(step, atItsEnd: atItsEnd);

          expect(await app.importer.giveUpOnNext(), step);
          await app.importer.run();

          final now = await app.look();
          final differences = _differences(expected: measure, actual: now);
          bool isOutside(_Difference it) =>
              part.isOutside?.call(it.table, it.key) ?? false;
          expect(
            _named(
              differences.whereNot(
                (it) =>
                    it.isMissing && part.isRow(it.table, it.key) ||
                    !atItsEnd && it.isMissing && isOutside(it) ||
                    // That the step was given up on, and that its settings
                    // weren't brought.
                    it.table == _checkpoints && it.key == step.name ||
                    !atItsEnd &&
                        part.isOutside != null &&
                        it.table == _settings &&
                        it.key == PrefKeys.v2SettingsBrought.name ||
                    (part.isFollowing?.call(it) ?? false),
              ),
            ),
            isEmpty,
          );
          // The part itself is missing whole. Else the row above would allow
          // more than it says.
          for (final MapEntry(key: table, value: rows) in measure.entries) {
            for (final key in rows.keys) {
              final isGone = !now[table]!.containsKey(key);
              if (part.isRow(table, key)) {
                expect(isGone, isTrue, reason: '$table, $key');
              } else if (part.isOutside?.call(table, key) ?? false) {
                expect(isGone, !atItsEnd, reason: '$table, $key');
              }
            }
          }
          final missing = await app.importer.missing();
          expect(missing.steps, {step, ...part.missing});
          expect(missing.givenUpByUser, {step});
          expect(app.importer.peekDone(), isTrue);
        });
      }
    }
  });

  // A kill leaves what a full device leaves at the end of a step: all that was
  // written beside the database, and nothing of the transaction.
  group('after a kill', () {
    for (final step in ImportStep.values) {
      test(
        'in the ${step.name} step, the next start brings all of it, once',
        () async {
          final app = await install();
          await app.failIn(step, atItsEnd: true);

          await app.startAgain(at: _now);
          await app.importer.run();

          final now = await app.look();
          final expected = _copyOf(measure);
          _expectSameSteps(expected.remove(_checkpoints)!, now);
          expect(
            _named(_differences(expected: expected, actual: now)),
            isEmpty,
          );
        },
      );
    }
  });

  // On Apple's systems the importer doesn't believe that a setting was taken,
  // and goes a way of its own to be sure of it.
  for (final system in [TargetPlatform.android, TargetPlatform.iOS]) {
    group(
      'after "Not now", v3 in use and the next start, on ${system.name},',
      () {
        setUp(() {
          debugDefaultTargetPlatformOverride = system;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
        });
        for (final step in ImportStep.values) {
          for (final atItsEnd in [false, true]) {
            test('all of v2 is there but for what v3 wrote, when the '
                '${step.name} step found no room at its '
                '${atItsEnd ? 'end' : 'beginning'}', () async {
              final app = await install();
              await app.failIn(step, atItsEnd: atItsEnd);
              app.importer.postpone();
              expect(app.importer.isPostponed, isTrue);
              final before = await app.look();
              await _use(app);
              final used = await app.look();
              expect(
                {
                  for (final table in measure.keys)
                    if (_differences(
                      expected: {table: before[table]!},
                      actual: {table: used[table]!},
                    ).isEmpty)
                      table,
                },
                {_checkpoints},
                reason: 'v3 has to write into every table',
              );

              await app.startAgain(at: _nextDay);
              final report = await app.importer.run();

              expect(report.verified, isTrue);
              expect((await app.importer.missing()).isEmpty, isTrue);
              _expectBesideV3(
                measure: measure,
                before: before,
                used: used,
                now: _atTheMeasuresTime(await app.look()),
              );
            });
          }

          // In the same launch, as the app's word about it offers it, and in a
          // later one, as Settings does.
          for (final isLaterLaunch in [false, true]) {
            for (final atItsEnd in [false, true]) {
              test(
                'after "Continue" all of v2 is there but for what v3 wrote, '
                'when the ${step.name} step, which found no room at its '
                '${atItsEnd ? 'end' : 'beginning'}, is tried again '
                '${isLaterLaunch ? 'in a later launch' : 'at once'}',
                () async {
                  final app = await install();
                  await app.failIn(step, atItsEnd: atItsEnd);
                  await app.importer.giveUpOnNext();
                  await app.importer.run();
                  final short = {step, ..._parts[step]!.missing};
                  expect((await app.importer.missing()).steps, short);
                  final before = await app.look();
                  await _use(app);
                  final used = await app.look();
                  if (isLaterLaunch) await app.startAgain(at: _nextDay);

                  final retry = await app.importer.tryAgain();

                  expect(retry.trouble, isNull);
                  expect(retry.missing.isEmpty, isTrue, reason: '$retry');
                  expect(retry.brought, short);
                  expect(retry.hasChanged, isTrue);
                  expect(app.importer.peekDone(), isTrue);
                  _expectBesideV3(
                    measure: measure,
                    before: before,
                    used: used,
                    now: _atTheMeasuresTime(await app.look()),
                  );

                  // Nothing is left to try, and nothing changes any more.
                  final after = await app.look();
                  expect((await app.importer.tryAgain()).hasChanged, isFalse);
                  expect(
                    _named(
                      _differences(expected: after, actual: await app.look()),
                    ),
                    isEmpty,
                  );
                },
              );
            }
          }

          test('all of v2 is there when v3 has only changed settings since the '
              '${step.name} step found no room', () async {
            final app = await install();
            await app.failIn(step, atItsEnd: true);
            app.importer.postpone();
            final before = await app.look();
            await _changeSettings(app, folder: _v2.otherFolder);
            final used = await app.look();
            await app.startAgain(at: _now);

            await app.importer.run();

            final expected = _copyOf(measure);
            _addWhatV3Wrote(expected, before: before, used: used);
            final now = await app.look();
            _expectSameSteps(expected.remove(_checkpoints)!, now);
            expect(
              _named(_differences(expected: expected, actual: now)),
              isEmpty,
            );
          });
        }
      },
    );
  }
}

/// Changes one of v2's settings, puts another one back to its default, which
/// removes it, and sets one that v2 had not. Of the extensions' the same. The
/// folder for downloads becomes [folder], or the default.
///
/// Only what has come can be put back: a setting of v2's that isn't there yet
/// has its default already.
Future<void> _changeSettings(_App app, {String? folder}) async {
  final prefs = app.prefs;
  final there = (await Preferences.open()).names;
  await prefs.set(PrefKeys.themeMode, 'light');
  await prefs.set(PrefKeys.exploreLanguage, 'hi');
  await prefs.set(PrefKeys.cloudStreamEnabled, true);
  if (folder != null) await prefs.set(PrefKeys.downloadDirectory, folder);
  for (final name in [
    if (folder == null) PrefKeys.downloadDirectory.name,
    PrefKeys.playerSeekDuration.name,
    PrefKeys.nuvioTmdbApiKey.name,
  ]) {
    if (there.contains(name)) await prefs.setRaw(name, null);
  }
}

/// Uses v3 as somebody does who has read "Not now": into every table goes a row
/// of its own, and where v2 has one that v3 can have as well, that one with
/// something else in it. Of what has come over already the person removes some.
Future<void> _use(_App app) async {
  final db = app.db;
  DateTime clock() => DateTime.fromMillisecondsSinceEpoch(_later);
  await _changeSettings(app);
  await _removeSome(db);

  // The last of v2's searches and the first of its marks: those that come keep
  // their places in the row, and so their times.
  final searches = SearchHistoryStore(db, clock: clock);
  await searches.add(V2Install.searches.last.toUpperCase());
  await searches.add('from v3');
  await EpisodeWatchStore(
    db,
    clock: clock,
  ).putAll({V2Install.marks.first: false, 'mark-of-v3': true});

  final history = HistoryStore(db);
  for (final title in [V2Install.series, 'https://mine.test/title']) {
    await history.saveProgress(
      HistoryEntry(
        titleUrl: title,
        title: 'From v3',
        posterUrl: '',
        contentType: 'series',
        positionMs: 7,
        durationMs: 100000,
        updatedAtMs: _later,
      ),
      episode: EpisodeProgressEntry(
        episodeUrl: title == V2Install.series ? V2Install.episode : '$title/e1',
        titleUrl: title,
        positionMs: 7,
        durationMs: 100000,
        updatedAtMs: _later,
      ),
    );
  }
  for (final url in [V2Install.bookmark, 'https://mine.test/bookmark']) {
    await BookmarkStore(db).add(
      Bookmark(
        url: url,
        title: 'From v3',
        posterUrl: '',
        contentType: 'movie',
        addedAtMs: _later,
      ),
    );
  }

  // Somebody downloads a film again that isn't there, and no other.
  final downloads = DownloadRecordStore(db);
  final isThere = await downloads.record(V2Install.inUsual) != null;
  for (final id in [if (!isThere) V2Install.inUsual, 'mine']) {
    await downloads.save(
      DownloadRecord.of(
        taskId: 'v3-$id',
        item: V2Install.film(id, poster: 'https://img.test/v3.jpg'),
        createdAtMs: _later,
        phase: DownloadPhase.done,
        file: DownloadFile('/of/v3/$id.mkv'),
      ),
    );
  }

  await _signInAndOut(app, clock);
  await _useExtensions(db, clock);

  await DriftProfileStore(
    db,
    settings: await Preferences.open(),
    erase: (_) async {},
  ).make(name: 'From v3');
  // The bookmark is v2's as well, and stays in the collection when it comes.
  await db.customStatement(
    "INSERT INTO collections VALUES ('mine', 'From v3', 0, $_later)",
  );
  await db.customStatement(
    'INSERT INTO collection_titles VALUES (?, ?, 0, ?)',
    ['mine', V2Install.bookmark, _later],
  );

  // The two that keep what can be had again.
  await db.customStatement(
    "INSERT INTO home_snapshots VALUES ('mine', 'mine', 1, 1, x'00')",
  );
  await db.customStatement(
    'INSERT INTO http_cache_entries (key, status_code, headers_json, '
    'stored_at_ms, expires_at_ms, size_bytes, body) '
    "VALUES ('mine', 200, '{}', 1, 2, 1, x'00')",
  );
}

/// Removes one of v2's rows from each table that a person can remove from, where
/// it has come by now. It must not come back.
Future<void> _removeSome(AppDatabase db) async {
  await SearchHistoryStore(db).remove(V2Install.searches[1]);
  await HistoryStore(db).remove('https://site.test/title/1');
  await BookmarkStore(db).remove('https://site.test/library/1');
  await DownloadRecordStore(db).remove(V2Install.unfinished);
  await ExtensionDataStore(db).set('${V2Install.alpha}:quality', null);
}

const List<String> _trakt = [
  SecureKeys.traktAccessToken,
  SecureKeys.traktRefreshToken,
  SecureKeys.traktTokenExpiresAt,
];
const List<String> _mal = [
  SecureKeys.malAccessToken,
  SecureKeys.malRefreshToken,
];

/// Signs in to Trakt, with a sign-in that names no end, and out of MyAnimeList,
/// with the marks that the app keeps of both, and queues something.
Future<void> _signInAndOut(_App app, DateTime Function() clock) async {
  final sync = TrackerSyncStore(app.db, clock: clock);
  await app.secure.write(SecureKeys.traktAccessToken, 'made-up of v3');
  await app.secure.write(SecureKeys.traktRefreshToken, 'made-up of v3');
  await app.secure.delete(SecureKeys.traktTokenExpiresAt);
  await sync.write('trakt', 'account', 'connected');
  await sync.write('trakt', 'owner', 'somebody');
  for (final name in _mal) {
    await app.secure.delete(name);
  }
  await sync.write('mal', 'account', 'left');
  await sync.write(
    TrackerSyncStore.outboxService,
    TrackerSyncStore.outboxKey,
    '[{"of":"v3"}]',
  );
}

const String _repositoryOfV3 = 'https://mine.test/index.json';

/// Adds a repository of its own and one that v2 had, installs an extension of
/// the first and one of v2's CloudStream extensions, and only sees one of v2's
/// in the other, which it switches off.
Future<void> _useExtensions(AppDatabase db, DateTime Function() clock) async {
  final repositories = ExtensionRepositoryStore(db, clock: clock);
  for (final url in [_repositoryOfV3, V2Install.repository]) {
    await repositories.upsert(
      ExtensionRepository(
        system: ExtensionSystem.skystream,
        url: url,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        addedAt: clock().toUtc(),
      ),
    );
  }
  await repositories.markPackagesSeen(
    ExtensionSystem.skystream,
    _repositoryOfV3,
    ['com.of.v3'],
  );

  final plugins = ExtensionPluginStore(db, clock: clock);
  final mine = ExtensionIds.skyStream('com.of.v3');
  final data = ExtensionDataStore(db, clock: clock);
  await data.replacing(
    mine,
    repositoryUrl: _repositoryOfV3,
    install: () => ExtensionCatalogStore(db).apply(
      ExtensionCatalogWrite(
        system: ExtensionSystem.skystream,
        at: clock().toUtc(),
        installs: [
          ExtensionPluginInstall(
            id: mine,
            expectedVersion: null,
            expectedRepositoryUrl: null,
            version: '1',
            repositoryUrl: _repositoryOfV3,
          ),
        ],
      ),
    ),
    isWritten: (applied) => applied.installed.contains(mine),
  );
  final seen = ExtensionIds.skyStream(V2Install.alpha);
  await plugins.markSeen([seen]);
  await plugins.setEnabled(seen, false);

  final cloud = ExtensionIds.cloudStream(
    V2Install.cloudRepository,
    V2Install.cloudPlugin,
  );
  await plugins.upsert(
    ExtensionPluginRecord(
      id: cloud,
      name: 'Of v3',
      repositoryUrl: V2Install.cloudRepository,
      installedVersion: '9',
    ),
  );
  final failures = ExtensionFailureStore(db, clock: clock);
  for (final id in [mine, cloud]) {
    await failures.record(id, ExtensionFailureKinds.load, 'of v3');
  }
  await data.set('com.of.v3:server', 'mine');
  await data.set('${V2Install.alpha}:server', 'mine');
}

_State _copyOf(_State state) => {
  for (final MapEntry(key: table, value: rows) in state.entries)
    table: {
      for (final MapEntry(:key, :value) in rows.entries) key: {...value},
    },
};

/// Puts into [state] what v3 wrote between [before] and [used], each row whole,
/// and takes out what it removed.
void _addWhatV3Wrote(
  _State state, {
  required _State before,
  required _State used,
}) {
  for (final it in _differences(expected: before, actual: used)) {
    if (it.isMissing) {
      state[it.table]!.remove(it.key);
    } else {
      state[it.table]![it.key] = used[it.table]![it.key]!;
    }
  }
}

/// [state] with the times of the second run as if it had been the measure's.
_State _atTheMeasuresTime(_State state) {
  for (final MapEntry(key: table, value: column) in _timesOfTheRun.entries) {
    for (final row in state[table]!.values) {
      if (row[column] == _nextDay) row[column] = _now;
    }
  }
  return state;
}

/// Expects in [now] all of the [measure] and all that v3 wrote between [before]
/// and [used], and nothing else. Beside what v3 wrote, the plan names five
/// things that are other than in the measure (7A-R1):
void _expectBesideV3({
  required _State measure,
  required _State before,
  required _State used,
  required _State now,
}) {
  final expected = _copyOf(measure);

  // 1. A sign-in that the person made or ended in v3 is theirs whole.
  expected[_secure]!.removeWhere(
    (name, _) => _trakt.contains(name) || _mal.contains(name),
  );

  // 2. A film that was downloaded again is one download, v3's.
  final again = V2Install.film(V2Install.inUsual).url;
  if (used['download_records']!.containsKey('v3-${V2Install.inUsual}')) {
    expected['download_records']!.remove(V2Install.inUsual);
    expected['download_titles']!.removeWhere(
      (_, row) => row['title_url'] == again,
    );
  }

  _addWhatV3Wrote(expected, before: before, used: used);

  // 3. An extension that v3 only saw is the one v2 had installed, with v3's
  // choice and the time it was seen.
  const seen = 'skystream | ${V2Install.alpha}';
  final ofV3 = used['extension_plugins']![seen]!;
  expected['extension_plugins']![seen] = {
    ...measure['extension_plugins']![seen]!,
    for (final column in ['enabled', 'pinned', 'seen_at_ms'])
      column: ofV3[column],
  };

  // 4. v2's repositories come after v3's, in v2's order.
  final repositories = used['extension_repositories']!;
  final first = repositories.values.map((row) => row['position']! as int).max;
  for (final MapEntry(:key, value: row)
      in expected['extension_repositories']!.entries) {
    if (row['system'] == 'skystream' && !repositories.containsKey(key)) {
      row['position'] = (row['position']! as int) + first + 1;
    }
  }

  // 5. What v3 had already stays out, and the steps say how much that is.
  _expectSameSteps(expected.remove(_checkpoints)!, now);

  expect(_named(_differences(expected: expected, actual: now)), isEmpty);
}

/// Takes the checkpoints out of [now] and expects those of [expected]. A step
/// that found something of v3's has written less than there was, and says so in
/// a note more: these three columns are looked at here and not compared.
void _expectSameSteps(Map<String, _Row> expected, _State now) {
  final actual = now.remove(_checkpoints)!;
  const written = {'written_count', 'skipped_count', 'notes_json'};
  expect(
    _named(
      _differences(
        expected: {_checkpoints: expected},
        actual: {_checkpoints: actual},
      ).whereNot(
        (it) =>
            !it.isExtra &&
            !it.isMissing &&
            it.columns.difference(written).isEmpty,
      ),
    ),
    isEmpty,
  );
  // The time that the settings' stamps are of is a part's own.
  List<Object?> notesOf(_Row row) => [
    for (final note
        in jsonDecode(row['notes_json']! as String) as List<Object?>)
      if (!'$note'.startsWith('the time of the stamps on the settings: ')) note,
  ];
  for (final MapEntry(key: step, value: row) in actual.entries) {
    final inMeasure = expected[step]!;
    expect(
      row['written_count']! as int,
      lessThanOrEqualTo(inMeasure['written_count']! as int),
      reason: step,
    );
    final notes = notesOf(row);
    expect(notes, containsAll(notesOf(inMeasure)), reason: step);
    expect(
      notes.toSet().difference(notesOf(inMeasure).toSet()),
      everyElement(
        anyOf(
          contains(': rows were there already and stay; '),
          contains(': entries that were deleted in v3 left out: '),
          'tried again later',
          // iOS and macOS alone: they say nothing when they can't save.
          startsWith('its settings have to be on the disk after launch '),
          startsWith("settings of v3 kept over v2's: "),
          startsWith("sign-ins of v3 kept over v2's: "),
          startsWith('entries of extensions that v3 has installed itself '),
        ),
      ),
      reason: step,
    );
  }
}
