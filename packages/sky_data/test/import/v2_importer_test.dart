import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:drift/drift.dart'
    show
        OrderingTerm,
        QueryExecutor,
        QueryInterceptor,
        ApplyInterceptor,
        TableOrViewStatements,
        Value,
        driftRuntimeOptions;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_core/sky_core.dart'
    show
        Actor,
        Episode,
        ExtensionSystem,
        LogLevel,
        MultimediaContentType,
        MultimediaItem;
import 'package:sky_data/sky_data.dart';
// The generated row classes: to read the checkpoints and to seed rows.
import 'package:sky_data/src/db/app_database.dart';
import 'package:sky_data/src/import/row_mappers.dart';
import 'package:sky_test/sky_test.dart';

import '../support/hive_fixtures.dart';
import '../support/open_file.dart';

// Every test here writes v2's boxes with the real Hive (`writeHiveBox`) into a
// directory of its own, and imports them into a database that is not in that
// directory: in memory, or a file in another temporary directory (1I Ruling
// 13). The end-to-end cases on fixtures that v2's own code wrote are in the
// root's `test/data/v2_import_e2e_test.dart`.

/// Whether the trackers' sessions take a sign-in without a mark for one that may
/// come from v2, once [db]'s import is over (plan 6E, Ruling 6E-R2).
Future<bool> _mayComeFromV2(AppDatabase db) async {
  final store = TrackerSyncStore(db);
  await store.warm();
  return store.secretsImported;
}

/// What the importer's clock reads in these tests.
const int _now = 1750000000000;

/// A legacy preferences source over a map that records every key asked for.
class _FakeLegacy implements LegacyPrefsSource {
  _FakeLegacy(this.values);
  final Map<String, Object?> values;
  final List<String> asked = [];

  @override
  Future<Object?> get(String key) async {
    asked.add(key);
    return values[key];
  }
}

/// A legacy preferences source that has the first key asked for and fails for
/// every other, with a text that must never reach the import's exception or its
/// log. One that fails for all of them stops nothing: see
/// v2_importer_trouble_test.dart.
class _ThrowingLegacy implements LegacyPrefsSource {
  bool _isAsked = false;

  @override
  Future<Object?> get(String key) async {
    if (_isAsked) throw StateError('secret value');
    _isAsked = true;
    return null;
  }
}

const String _repoA = 'https://repo-a.test/index.json';
const String _repoB = 'https://repo-b.test/index.json';
const String _repoC = 'https://repo-c.test/index.json';
const String _collection = 'https://coll.test/c.json';
const String _csRepo1 = 'https://cs1.test/repo.json';
const String _csRepo2 = 'https://cs2.test/repo.json';
const String _nuvio1 = 'https://nuvio1.test/manifest.json';
const String _nuvio2 = 'https://nuvio2.test/manifest.json';
const String _stremioStored = 'stremio://addon.test/KEYSECRET123/manifest.json';
const String _stremioId = 'https://addon.test/KEYSECRET123/manifest.json';
const String _tmdbKey = 'tmdb-secret-key-777';

String _csInfo(String internal, int version) => jsonEncode({
  'internalName': internal,
  'name': '$internal plugin',
  'url': 'https://plugins.test/$internal.cs3',
  'version': version,
});

/// What a test throws to stand for the system killing the app.
class _Kill implements Exception {
  const _Kill();
}

/// A run that a test's hook killed: the run throws its own exception, with the
/// hook's [_Kill] as the cause (1I Ruling 38).
final Matcher _killed = throwsA(
  isA<V2ImportException>().having((e) => e.cause, 'cause', isA<_Kill>()),
);

/// A run that a SQLite trigger refused with [message]: the run throws its own
/// exception, with the database's error as the cause.
Matcher _refused(String message) => throwsA(
  isA<V2ImportException>().having(
    (e) => e.cause,
    'cause',
    _sqliteError(contains(message)),
  ),
);

/// What the database throws for a statement that failed: a
/// [DataStoreException], whose text holds no value, with SQLite's error, whose
/// text matches [text], as its cause.
Matcher _sqliteError(Matcher text) =>
    isA<DataStoreException>().having((e) => '${e.cause}', 'cause', text);

/// Lets this test keep several databases open without drift's warning, which
/// is about two instances over one file: each of these has its own.
void allowSeveralDatabases() {
  final before = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  addTearDown(
    () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = before,
  );
}

/// What the fake secure store throws when it is told to fail, as the platform
/// does on Linux without libsecret.
class _KeyringMissing implements Exception {
  const _KeyringMissing();
}

/// Refuses SQLite's incremental vacuum, and runs every other statement: a
/// file whose vacuum fails, as a full or locked disk can make it (1I's b17).
class _RefusedVacuum extends QueryInterceptor {
  @override
  Future<void> runCustom(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    if (statement.contains('incremental_vacuum')) {
      throw StateError('the vacuum was refused');
    }
    return super.runCustom(executor, statement, args);
  }
}

/// Says when rows are deleted, before they are.
class _AtDelete extends QueryInterceptor {
  _AtDelete(this.onDelete);

  final void Function() onDelete;

  @override
  Future<int> runUpdate(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    if (statement.startsWith('DELETE')) onDelete();
    return super.runUpdate(executor, statement, args);
  }
}

/// A secure store in memory that can be told to fail its reads or its writes.
class _MemorySecure implements SecureStore {
  final Map<String, String> values = {};
  bool failReads = false;
  bool failWrites = false;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw const _KeyringMissing();
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw const _KeyringMissing();
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// A reader that notes every read, and whose worker can be made to die on the
/// next reads of one box.
class _ScriptedReader extends V2BoxReader {
  _ScriptedReader(super.dir, {this.dyingBox, this.deaths = 0, Object? death})
    : death = death ?? RemoteError('the worker was killed', '');

  /// The box whose reads die, while [deaths] is above 0.
  final V2Box? dyingBox;
  int deaths;

  /// What a dying read fails with.
  final Object death;

  /// The boxes read, in order.
  final List<V2Box> reads = [];

  @override
  Future<R> readWith<R>(V2Box box, R Function(V2BoxSnapshot snapshot) map) {
    reads.add(box);
    if (box == dyingBox && deaths > 0) {
      deaths--;
      return Future<R>.error(death);
    }
    return super.readWith(box, map);
  }
}

/// A reader that holds the first read of one box until [release], so a test
/// can look at the database while that read is in flight.
class _GatedReader extends V2BoxReader {
  _GatedReader(super.dir, this.gated);

  final V2Box gated;

  /// Completes when the read of [gated] has started.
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
    return super.readWith(box, map);
  }
}

/// A preference platform in memory that refuses to store one name.
base class _RefusingPlatform extends InMemorySharedPreferencesAsync {
  _RefusingPlatform(this.refused) : super.empty();

  final String refused;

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

Future<Preferences> openPreferences([
  SharedPreferencesAsyncPlatform? platform,
]) {
  SharedPreferencesAsyncPlatform.instance =
      platform ?? InMemorySharedPreferencesAsync.empty();
  return Preferences.open();
}

// --- v2's boxes ---

/// `settings_box` as v2 left it: a preference of each type, a per-package key,
/// the search history, the episode-watch marks, the sync outbox, two plaintext
/// tokens, an empty one, and a dead key. 12 entries: 9 for the settings step
/// and the 3 tokens for the secrets step.
Map<String, Object?> settingsBox() => {
  'theme_mode': 'dark',
  'download_concurrency': 7,
  'player_sub_size': 26.0,
  'watch_history_enabled': false,
  'custom_base_url_com.example.alpha': 'https://alpha.example.test/',
  'search_history': <String>[
    'Newest query',
    'older query',
    '  NEWEST QUERY ',
    'oldest query',
  ],
  'episode_watch_overrides_v1': jsonEncode({
    'mark-a': true,
    'mark-b': false,
    'mark-c': true,
  }),
  'tracking_sync_outbox_v1': '[{"op":"markWatched","session":"s1"}]',
  'trakt_access_token': 'legacy-trakt-token',
  'mal_access_token': 'legacy-mal-token',
  'simkl_access_token': '',
  'player_readahead': 30,
};

String episodeUrl(int title, int episode) =>
    'https://site.test/title/$title/e$episode';

/// An `EP_` row as v2's `saveProgress` wrote it: the title's 21 fields, with
/// the episode's URL, number, position and time.
Map<String, Object?> episodeRow(int title, int episode) => {
  ...historyRow(title),
  'lastEpisodeUrl': episodeUrl(title, episode),
  'episode': episode,
  'position': 500 * episode,
  'timestamp': 1700000001000 + 10 * title + episode,
};

/// [titles] title rows and, for each, [episodes] `EP_` rows.
Map<String, Object?> historyBox({int titles = 4, int episodes = 3}) => {
  for (var i = 0; i < titles; i++) 'https://site.test/title/$i': historyRow(i),
  for (var i = 0; i < titles; i++)
    for (var e = 0; e < episodes; e++)
      'EP_${episodeUrl(i, e)}': episodeRow(i, e),
};

Map<String, Object?> libraryBox([int count = 3]) => {
  for (var i = 0; i < count; i++)
    'https://site.test/library/$i': libraryRow('https://site.test/library/$i'),
};

const Map<String, Object?> extensionBox = {
  'com_example_alpha::cursor': '42',
  'com.example.alpha:server': 'server-2',
  'legacy_flat_key': 'flat',
};

Episode episodeOf(int n) => Episode(
  name: 'Episode $n',
  url: 'https://site.test/show/e$n',
  season: 1,
  episode: n,
  rating: 7.5,
  runtime: 24,
);

MultimediaItem show() => MultimediaItem(
  title: 'A Show',
  url: 'https://site.test/show',
  posterUrl: 'https://img.test/show.jpg',
  contentType: MultimediaContentType.series,
  episodes: [for (var n = 1; n <= 3; n++) episodeOf(n)],
  cast: [Actor(name: 'Somebody')],
);

MultimediaItem film() => MultimediaItem(
  title: 'A Film',
  url: 'https://site.test/film',
  posterUrl: 'https://img.test/film.jpg',
  duration: 100,
);

/// Three downloads, as `saveDownloadMetadata` stored them: two episodes of one
/// show, saved from the same item, and a film.
Map<String, Object?> downloadsBox() => jsonDecode(
  jsonEncode({
    'task-1': {
      'item': show().toJson(),
      'episode': episodeOf(1).toJson(),
      'timestamp': 1700000000300,
    },
    'task-2': {
      'item': show().toJson(),
      'episode': episodeOf(2).toJson(),
      'timestamp': 1700000000100,
    },
    'task-3': {
      'item': film().toJson(),
      'episode': null,
      'timestamp': 1700000000200,
    },
  }),
) as Map<String, Object?>;

/// Writes the five boxes into [dir], with [history] for `history_box`.
Future<void> writeV2(Directory dir, {Map<String, Object?>? history}) async {
  await writeHiveBox(dir, 'settings_box', settingsBox());
  await writeHiveBox(dir, 'history_box', history ?? historyBox());
  await writeHiveBox(dir, 'library_box', libraryBox());
  await writeHiveBox(dir, 'download_metadata_box', downloadsBox());
  await writeHiveBox(dir, 'extension_data_box', extensionBox);
}

/// The number of rows in each table the importer writes.
Future<Map<String, int>> rowCounts(AppDatabase db) async => {
  'history_entries': await db.historyEntries.count().getSingle(),
  'episode_progress': await db.episodeProgress.count().getSingle(),
  'bookmarks': await db.bookmarks.count().getSingle(),
  'download_titles': await db.downloadTitles.count().getSingle(),
  'download_records': await db.downloadRecords.count().getSingle(),
  'search_history': await db.searchHistory.count().getSingle(),
  'episode_watch_overrides': await db.episodeWatchOverrides.count().getSingle(),
  'tracker_sync': await db.trackerSync.count().getSingle(),
  'extension_data': await db.extensionData.count().getSingle(),
  'import_checkpoints': await db.importCheckpoints.count().getSingle(),
};

Future<ImportCheckpointRow?> checkpointOf(AppDatabase db, ImportStep step) =>
    (db.select(
      db.importCheckpoints,
    )..where((t) => t.step.equals(step.name))).getSingleOrNull();

/// The note a step skipped for a crash loop carries (1I Rulings 34, 39).
const String _endedTheAppThreeTimes =
    'skipped: reading this box ended the app three times';

void main() {
  late Directory dir;
  late AppDatabase db;
  late Preferences prefs;
  late _MemorySecure secure;
  late List<String> logs;

  /// The pauses the importer asked for, in order. No test waits for real.
  late List<Duration> pauses;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('sky_data_v2_importer_');
    addTearDown(() => dir.deleteSync(recursive: true));
    db = AppDatabase.memory();
    addTearDown(db.close); // tear-downs run last first: closed, then deleted
    prefs = await openPreferences();
    secure = _MemorySecure();
    logs = [];
    pauses = [];
  });

  V2Importer importer({
    void Function(ImportStep step, int written)? afterBatch,
    void Function(ImportStep step)? beforeParse,
    V2BoxReader? reader,
    AppDatabase? database,
    Preferences? preferences,
    SecretCopies? copies,
    void Function(LogLevel level, String message)? log,
    Future<void> Function(Duration pause)? delay,
    LegacyPrefsSource? legacy,
  }) => V2Importer(
    db: database ?? db,
    legacyPrefs: legacy,
    prefs: preferences ?? prefs,
    copies: copies ?? SecretCopies.among(preferences ?? prefs),
    secure: secure,
    v2Directory: dir,
    log: log ?? (level, message) => logs.add('${level.name}: $message'),
    clock: () => DateTime.fromMillisecondsSinceEpoch(_now),
    debugAfterBatch: afterBatch,
    debugBeforeParse: beforeParse,
    debugReader: reader,
    debugDelay: delay ?? (pause) async => pauses.add(pause),
  );

  group('status', () {
    test('status: notNeeded, pending, interrupted, done', () async {
      expect(await importer().status(), ImportStatus.notNeeded);

      await writeV2(dir);
      expect(await importer().status(), ImportStatus.pending);

      await expectLater(
        importer(
          afterBatch: (step, _) {
            if (step == ImportStep.history) throw const _Kill();
          },
        ).run(),
        _killed,
      );
      expect(await importer().status(), ImportStatus.interrupted);
      expect(importer().peekDone(), isFalse);

      await importer().run();
      expect(await importer().status(), ImportStatus.done);
      expect(importer().peekDone(), isTrue);
    });

    test('an install with only boxes v2 moved aside is pending, and its run '
        'reports them', () async {
      writeQuarantined(dir, 'history_box');
      writeQuarantined(dir, 'library_box', stamp: 1700000000500);

      expect(await importer().status(), ImportStatus.pending);
      final report = await importer().run();

      // Each step finds its box missing: what v2 moved aside is not read.
      expect(report.steps.keys, ImportStep.values);
      for (final MapEntry(key: step, value: stepReport)
          in report.steps.entries) {
        expect(stepReport.outcome, BoxReadOutcome.missing, reason: step.name);
        expect(stepReport.verified, isTrue, reason: step.name);
      }
      expect(report.quarantinedFiles, [
        'history_box.hive.corrupt-1700000000000',
        'library_box.hive.corrupt-1700000000500',
      ]);
      expect(await importer().status(), ImportStatus.done);
    });

    test('a parse attempt alone makes the import interrupted', () async {
      await writeV2(dir);
      await expectLater(
        importer(beforeParse: (_) => throw const _Kill()).run(),
        _killed,
      );

      expect(await importer().status(), ImportStatus.interrupted);
      final settings = await checkpointOf(db, ImportStep.settings);
      expect(settings!.parseAttempts, 1);
      expect(settings.state, isNot('done'));
    });

    test('peekDone reads the version from the preferences alone', () async {
      expect(importer().peekDone(), isFalse);
      await prefs.set(PrefKeys.v2ImportVersion, V2Importer.version);
      expect(importer().peekDone(), isTrue);
      await prefs.set(PrefKeys.v2ImportVersion, V2Importer.version + 1);
      expect(importer().peekDone(), isTrue);
      expect(await importer().status(), ImportStatus.done);
    });
  });

  group('run', () {
    test('imports every box into its tables, and reads them back through the '
        'stores', () async {
      await writeV2(dir);

      final report = await importer().run();

      expect(report.verified, isTrue);
      expect(report.steps.keys, ImportStep.values);
      for (final MapEntry(key: step, value: stepReport)
          in report.steps.entries) {
        // The extensions step reads no box, and finds no legacy state here.
        expect(
          stepReport.outcome,
          step == ImportStep.extensions
              ? BoxReadOutcome.missing
              : BoxReadOutcome.ok,
          reason: step.name,
        );
      }

      // History: the mapper's rows, every field of them.
      final history = mapHistory(historyBox());
      final historyStore = HistoryStore(db);
      for (final title in history.titles.rows) {
        expect(await historyStore.title(title.titleUrl), title);
      }
      for (final episode in history.episodes.rows) {
        expect(await historyStore.episode(episode.episodeUrl), episode);
      }
      expect(await db.historyEntries.count().getSingle(), 4);
      expect(await db.episodeProgress.count().getSingle(), 12);
      expect(report.steps[ImportStep.history]!.read, 16);
      expect(report.steps[ImportStep.history]!.written, 16);

      // Library: v2's key kept, every bookmark added at the import's time.
      final bookmarks = await BookmarkStore(db).all();
      expect(
        bookmarks.toSet(),
        mapLibrary(libraryBox(), importedAtMs: _now).rows.toSet(),
      );
      expect(bookmarks.map((b) => b.addedAtMs).toSet(), {_now});
      expect(report.steps[ImportStep.library]!.written, 3);

      // Downloads: the records a save would make, two episodes sharing one
      // snapshot of the show, stamped with the earlier download's time.
      final records = await DownloadRecordStore(db).all();
      expect(records.toSet(), mapDownloads(downloadsBox()).rows.toSet());
      final snapshots = await (db.select(
        db.downloadTitles,
      )..orderBy([(t) => OrderingTerm.asc(t.titleUrl)])).get();
      expect(snapshots.map((s) => s.titleUrl), [
        'https://site.test/film',
        'https://site.test/show',
      ]);
      final showSnapshot = snapshots.last;
      expect(
        showSnapshot.itemHash,
        DownloadTitle.fromItem(show()).itemHash,
        reason: 'keyed as DownloadRecordStore.save keys it (1I Ruling 25)',
      );
      expect(showSnapshot.updatedAtMs, 1700000000100);
      expect(report.steps[ImportStep.downloads]!.read, 3);
      expect(report.steps[ImportStep.downloads]!.written, 5);

      // Extension data: every key with its owner, at the import's time.
      final extensionData = ExtensionDataStore(db);
      for (final MapEntry(:key, :value) in extensionBox.entries) {
        expect(await extensionData.get(key), value);
      }
      final rows = await db.select(db.extensionData).get();
      expect(
        {for (final row in rows) row.key: row.owner},
        {
          'com_example_alpha::cursor': 'com_example_alpha',
          'com.example.alpha:server': 'com.example.alpha',
          'legacy_flat_key': null,
        },
      );
      expect(rows.map((row) => row.updatedAtMs).toSet(), {_now});

      expect(prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
    });

    test('settings: preferences keep their types, and the search history, the '
        'marks and the outbox land in their tables', () async {
      await writeHiveBox(dir, 'settings_box', settingsBox());

      final report = await importer().run();

      expect(prefs.peekRaw('theme_mode'), 'dark');
      expect(prefs.peekRaw('download_concurrency'), 7);
      expect(
        prefs.peekRaw('player_sub_size'),
        isA<double>().having((value) => value, 'value', 26.0),
      );
      expect(prefs.peekRaw('watch_history_enabled'), false);
      expect(
        prefs.peekRaw('custom_base_url_com.example.alpha'),
        'https://alpha.example.test/',
      );
      for (final notAPreference in [
        'player_readahead',
        'search_history',
        'episode_watch_overrides_v1',
        'tracking_sync_outbox_v1',
        'trakt_access_token',
        'mal_access_token',
        'simkl_access_token',
      ]) {
        expect(
          prefs.containsRaw(notAPreference),
          isFalse,
          reason: notAPreference,
        );
      }

      // Trimmed and folded as the store's replaceAll keeps them, newest first,
      // a millisecond apart.
      expect(await SearchHistoryStore(db).recent(), [
        'Newest query',
        'older query',
        'oldest query',
      ]);
      final searches = await (db.select(
        db.searchHistory,
      )..orderBy([(t) => OrderingTerm.desc(t.usedAtMs)])).get();
      expect(searches.map((row) => row.usedAtMs), [_now, _now - 1, _now - 2]);

      // The marks, stamped in the order v2 kept them, the last one newest, so
      // a prune drops the earliest marked first.
      final marks = EpisodeWatchStore(db);
      expect(await marks.get('mark-a'), isTrue);
      expect(await marks.get('mark-b'), isFalse);
      expect(await marks.get('mark-c'), isTrue);
      final markRows = await (db.select(
        db.episodeWatchOverrides,
      )..orderBy([(t) => OrderingTerm.asc(t.updatedAtMs)])).get();
      expect(markRows.map((row) => row.key), ['mark-a', 'mark-b', 'mark-c']);
      expect(markRows.last.updatedAtMs, _now);

      expect(
        await TrackerSyncStore(db)
            .read(TrackerSyncStore.outboxService, TrackerSyncStore.outboxKey),
        '[{"op":"markWatched","session":"s1"}]',
      );

      final settings = report.steps[ImportStep.settings]!;
      expect(settings.read, 9);
      expect(settings.skipped, 1, reason: 'the dead key');
      expect(settings.written, 5 + 3 + 3 + 1);
      expect(settings.verified, isTrue);
      expect(
        settings.notes,
        contains('skipped (dead key, nothing reads it): 1'),
      );

      final secrets = report.steps[ImportStep.secrets]!;
      expect(secrets.read, 3);
      expect(secrets.written, 2);
      expect(secrets.skipped, 1, reason: 'the empty token');
      expect(secrets.verified, isTrue);
      expect(secure.values, {
        'trakt_access_token': 'legacy-trakt-token',
        'mal_access_token': 'legacy-mal-token',
      });
    });

    test('a row already in a table stays, null columns included (7A-R1, which '
        'takes the place of 1I Ruling 19)', () async {
      const url = 'https://site.test/title/0';
      await db
          .into(db.historyEntries)
          .insert(
            HistoryEntriesCompanion.insert(
              titleUrl: url,
              title: 'An older title',
              posterUrl: 'https://img.test/old.jpg',
              bannerUrl: const Value('https://img.test/old-banner.jpg'),
              contentType: 'movie',
              addonUrl: const Value('https://old.test/manifest.json'),
              positionMs: 1,
              durationMs: 2,
              updatedAtMs: 3,
            ),
          );
      final before = await db.select(db.historyEntries).get();
      // v2's row has a description, which the one that is there has not: they
      // are not mixed.
      await writeHiveBox(dir, 'history_box', {url: historyRow(0)});

      await importer().run();

      expect(await db.select(db.historyEntries).get(), before);
      expect(before.single.description, isNull);
      expect(historyRow(0)['description'], isNotNull);
    });

    test('an empty install is notNeeded and run marks it done', () async {
      final events = <ImportProgress>[];

      final report = await importer().run(onProgress: events.add);

      expect(report.steps, isEmpty);
      expect(report.verified, isTrue);
      expect(report.quarantinedFiles, isEmpty);
      expect(events, isEmpty);
      expect(prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
      expect(await importer().status(), ImportStatus.done);
      expect(await db.importCheckpoints.count().getSingle(), 0);
      expect(await _mayComeFromV2(db), isFalse);
    });

    test('an unused install imports zero rows and is done', () async {
      for (final box in V2Box.values) {
        await writeHiveBox(dir, box.fileName, const {});
      }
      expect(await importer().status(), ImportStatus.pending);

      final report = await importer().run();

      expect(report.steps.keys, ImportStep.values);
      for (final MapEntry(key: step, value: stepReport)
          in report.steps.entries) {
        expect(
          stepReport.outcome,
          step == ImportStep.extensions
              ? BoxReadOutcome.missing
              : BoxReadOutcome.ok,
          reason: step.name,
        );
        // The extensions step always writes its two switches.
        final switches = step == ImportStep.extensions ? 2 : 0;
        expect(stepReport.read, switches, reason: step.name);
        expect(stepReport.written, switches, reason: step.name);
        expect(stepReport.verified, isTrue, reason: step.name);
      }
      expect(report.verified, isTrue);
      expect(await importer().status(), ImportStatus.done);
      final counts = await rowCounts(db)
        ..remove('import_checkpoints');
      expect(counts.values, everyElement(0), reason: '$counts');
    });

    test('a missing box is a step with nothing to do', () async {
      await writeHiveBox(dir, 'library_box', libraryBox());

      final report = await importer().run();

      expect(report.steps[ImportStep.library]!.outcome, BoxReadOutcome.ok);
      for (final step in [
        ImportStep.settings,
        ImportStep.secrets,
        ImportStep.history,
        ImportStep.downloads,
        ImportStep.extensionData,
      ]) {
        expect(
          report.steps[step]!.outcome,
          BoxReadOutcome.missing,
          reason: step.name,
        );
        expect(report.steps[step]!.verified, isTrue, reason: step.name);
      }
      expect(report.verified, isTrue);
    });

    test('running twice changes nothing', () async {
      await writeV2(dir);
      await importer().run();
      final counts = await rowCounts(db);
      final checkpoints = await db.select(db.importCheckpoints).get();

      final reads = <ImportStep>[];
      var batches = 0;
      final again = await importer(
        beforeParse: reads.add,
        afterBatch: (_, _) => batches++,
      ).run();

      expect(reads, isEmpty, reason: 'no box is read again');
      expect(batches, 0, reason: 'no row is written again');
      expect(await rowCounts(db), counts);
      expect(await db.select(db.importCheckpoints).get(), checkpoints);
      expect(again.steps.keys, ImportStep.values);
      for (final step in again.steps.values) {
        expect(step.notes, contains('already done'));
      }
      expect(again.verified, isTrue);
      expect(again.steps[ImportStep.history]!.written, 16);
    });

    test('a salvaged box imports what it can, and its notes say what that '
        'means (1I Ruling 32)', () async {
      await writeHiveBox(dir, 'library_box', libraryBox(10));
      truncateTail(hiveFile(dir, 'library_box'), 7);

      final report = await importer().run();

      final library = report.steps[ImportStep.library]!;
      expect(library.outcome, BoxReadOutcome.salvaged);
      expect(library.read, 9);
      expect(library.written, 9);
      expect(library.verified, isTrue);
      expect(
        library.notes,
        containsAll([
          'the box was damaged and salvaged: 0 bad frames and '
              '${hiveFile(dir, 'library_box').lengthSync() - _wholeFramesLength(dir, 'library_box')} '
              'bytes left out',
          'a salvaged row may hold an older value, and an entry deleted in v2 '
              'may be back',
        ]),
      );
      expect(await db.bookmarks.count().getSingle(), 9);
    });

    test('a box that is garbage is unreadable, and its step is not '
        'verified', () async {
      await writeV2(dir);
      // Bytes that hold no frame at all: the reader can keep nothing.
      hiveFile(
        dir,
        'library_box',
      ).writeAsBytesSync([for (var i = 0; i < 64; i++) (i * 37 + 3) % 256]);

      final report = await importer().run();

      final library = report.steps[ImportStep.library]!;
      expect(library.outcome, BoxReadOutcome.unreadable);
      expect(library.written, 0);
      expect(library.verified, isFalse);
      expect(
        library.notes,
        contains('the box was damaged past reading, and nothing came from it'),
      );
      expect(report.verified, isFalse);
      expect((await checkpointOf(db, ImportStep.library))!.verified, isFalse);
      expect(report.steps[ImportStep.history]!.verified, isTrue);
      expect(prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
    });

    test('two rows of a damaged box that name one url are one row, the later '
        'kept', () async {
      // v2 keyed a url one way, so only a damaged or edited box has this: the
      // same title under its url and under another key.
      await writeHiveBox(dir, 'library_box', {
        'https://site.test/library/0': libraryRow(
          'https://site.test/library/0',
        ),
        'https://site.test/library/1': libraryRow(
          'https://site.test/library/1',
        ),
        'zz-edited-key': {
          ...libraryRow('https://site.test/library/0'),
          'title': 'The later row',
        },
      });

      final report = await importer().run();

      final library = report.steps[ImportStep.library]!;
      expect(library.read, 3);
      expect(library.written, 2);
      expect(library.verified, isTrue);
      expect(
        library.notes,
        contains(
          'rows that named a key another row also named, the later kept: 1',
        ),
      );
      final bookmarks = await BookmarkStore(db).all();
      expect(
        bookmarks
            .firstWhere((b) => b.url == 'https://site.test/library/0')
            .title,
        'The later row',
      );
    });

    // Plan 3D, Ruling 3D-4: v2 kept no address a bookmark was made from.
    test('every bookmark the import writes has no madeFrom', () async {
      await writeHiveBox(dir, 'library_box', {
        ...libraryBox(),
        // No v2 build wrote this field; a row that holds it anyway still
        // comes in with none.
        'https://site.test/library/stray': {
          ...libraryRow('https://site.test/library/stray'),
          'madeFrom': 'https://site.test/list/0',
        },
      });

      final report = await importer().run();

      expect(report.steps[ImportStep.library]!.written, 4);
      final bookmarks = await BookmarkStore(db).all();
      expect(bookmarks, hasLength(4));
      expect(bookmarks.map((b) => b.madeFrom), everyElement(isNull));
      // The column itself, past the store's mapping.
      final rows = await db
          .customSelect('SELECT made_from FROM bookmarks')
          .get();
      expect(rows, hasLength(4));
      expect(
        rows.map((row) => row.read<String?>('made_from')),
        everyElement(isNull),
      );
    });

    test(
      'notes and logs carry counts and reasons, never a key or a value',
      () async {
        await writeHiveBox(dir, 'settings_box', settingsBox());
        await writeHiveBox(dir, 'history_box', {
          ...historyBox(titles: 2, episodes: 1),
          'https://site.test/no-url': {'title': 'No url here'},
          'https://site.test/not-a-map': 'https://site.test/a-string',
          'EP_https://site.test/no-title-url': {'lastEpisodeUrl': 'x'},
        });
        await writeHiveBox(dir, 'library_box', {
          ...libraryBox(),
          'https://site.test/library/broken': ['https://site.test/a-list'],
        });
        truncateTail(hiveFile(dir, 'library_box'), 5);
        await writeHiveBox(dir, 'extension_data_box', {
          ...extensionBox,
          'com.example.alpha:token': 42,
        });

        final report = await importer().run();

        final history = report.steps[ImportStep.history]!;
        expect(history.skipped, 3);
        expect(
          history.notes,
          containsAll([
            'skipped (row has no url): 2',
            'skipped (row is not a map): 1',
          ]),
        );
        final texts = [
          ...logs,
          for (final step in report.steps.values) ...step.notes,
        ];
        expect(texts, isNotEmpty);
        for (final text in texts) {
          for (final secret in [
            'https://',
            'site.test',
            'example.test',
            'legacy-',
            'EP_',
            'Newest query',
            'markWatched',
            'com.example.alpha',
            'com_example_alpha',
            'server-2',
          ]) {
            expect(text, isNot(contains(secret)), reason: text);
          }
        }
      },
    );
  });

  group('secrets', () {
    test('a legacy plaintext token moves to the secure store; an existing '
        'secure value wins', () async {
      secure.values['mal_access_token'] = 'newer';
      await writeHiveBox(dir, 'settings_box', settingsBox());

      final report = await importer().run();

      expect(secure.values['trakt_access_token'], 'legacy-trakt-token');
      expect(secure.values['mal_access_token'], 'newer');
      expect(
        prefs.containsRaw('trakt_access_token'),
        isFalse,
        reason: 'no plaintext copy when the secure write worked',
      );
      expect(prefs.containsRaw('mal_access_token'), isFalse);
      final secrets = report.steps[ImportStep.secrets]!;
      expect(secrets.written, 1);
      expect(secrets.skipped, 2, reason: 'the kept value and the empty token');
      expect(
        secrets.notes,
        contains('secure store values kept over the plaintext ones: 1'),
      );
      expect(await _mayComeFromV2(db), isTrue);
    });

    test('when the secure write fails the plaintext stays reachable, as in v2', () async {
      secure.failWrites = true;
      await writeHiveBox(dir, 'settings_box', settingsBox());

      final report = await importer().run();

      expect(secure.values, isEmpty);
      expect(prefs.peekRaw('trakt_access_token'), 'legacy-trakt-token');
      expect(prefs.peekRaw('mal_access_token'), 'legacy-mal-token');
      final secrets = report.steps[ImportStep.secrets]!;
      expect(secrets.written, 2);
      expect(secrets.verified, isTrue);
      expect(
        secrets.notes,
        contains(
          'secrets kept as plaintext preferences, as in v2, because the secure '
          'store refused them: 2',
        ),
      );
    });

    test('a plain copy goes to its own place where the platform has one, and '
        'no setting holds it', () async {
      secure.failWrites = true;
      await writeHiveBox(dir, 'settings_box', settingsBox());
      final apart = await CopiesFile.open(File(p.join(dir.path, 'copies')));

      final report = await importer(
        copies: SecretCopies.apart(() async => apart, settings: prefs),
      ).run();

      expect(report.verified, isTrue);
      expect(
        SecureKeys.all.where((name) => apart[name] != null),
        unorderedEquals([
          SecureKeys.traktAccessToken,
          SecureKeys.malAccessToken,
        ]),
      );
      expect(SecureKeys.all.where(prefs.containsRaw), isEmpty);
    });

    test('a place for the copies that does not open stops the run, which '
        'the next one takes up', () async {
      secure.failWrites = true;
      await writeHiveBox(dir, 'settings_box', settingsBox());
      await expectLater(
        importer(
          copies: SecretCopies.apart(
            () async => throw const FileSystemException('unreadable'),
            settings: prefs,
          ),
        ).run(),
        throwsA(
          isA<V2ImportException>()
              .having((e) => e.step, 'step', ImportStep.secrets)
              .having((e) => e.cause, 'cause', isA<FileSystemException>()),
        ),
      );
      expect(SecureKeys.all.where(prefs.containsRaw), isEmpty);

      secure.failWrites = false;
      final report = await importer().run();
      expect(report.steps[ImportStep.secrets]!.written, 2);
      expect(secure.values, hasLength(2));
    });

    test('a secure read that throws counts as no value', () async {
      secure.failReads = true;
      await writeHiveBox(dir, 'settings_box', settingsBox());

      final report = await importer().run();

      expect(secure.values, {
        'trakt_access_token': 'legacy-trakt-token',
        'mal_access_token': 'legacy-mal-token',
      });
      expect(prefs.containsRaw('trakt_access_token'), isFalse);
      expect(report.steps[ImportStep.secrets]!.written, 2);
    });

    test('a secure value an earlier attempt wrote counts as written, not as '
        'kept', () async {
      // A run that wrote the secrets and was killed before their checkpoint.
      secure.values['trakt_access_token'] = 'legacy-trakt-token';
      secure.values['mal_access_token'] = 'newer';
      await writeHiveBox(dir, 'settings_box', settingsBox());

      final report = await importer().run();

      final secrets = report.steps[ImportStep.secrets]!;
      expect(secrets.written, 1, reason: 'the Trakt token, written before');
      expect(
        secrets.skipped,
        2,
        reason: 'the newer MAL value and the empty one',
      );
      expect(
        secrets.notes,
        contains('secure store values kept over the plaintext ones: 1'),
      );
      expect(secure.values['trakt_access_token'], 'legacy-trakt-token');
      expect(secure.values['mal_access_token'], 'newer');
    });

    test('a plaintext copy an earlier attempt left goes once the secure write '
        'works', () async {
      prefs = await openPreferences(
        InMemorySharedPreferencesAsync.withData({
          'trakt_access_token': 'legacy-trakt-token',
          'mal_access_token': 'legacy-mal-token',
        }),
      );
      secure.values['mal_access_token'] = 'newer';
      await writeHiveBox(dir, 'settings_box', settingsBox());

      await importer().run();

      expect(prefs.containsRaw('trakt_access_token'), isFalse);
      expect(prefs.containsRaw('mal_access_token'), isFalse);
      expect(secure.values['trakt_access_token'], 'legacy-trakt-token');
      expect(secure.values['mal_access_token'], 'newer');
    });
  });

  group('resuming', () {
    test('a kill rolls the step back whole, and the next run resumes it with '
        'no duplicates and nothing lost', () async {
      await writeV2(dir, history: historyBox(titles: 100, episodes: 9));

      await expectLater(
        importer(
          afterBatch: (step, written) {
            if (step == ImportStep.history && written >= 500) {
              throw const _Kill();
            }
          },
        ).run(),
        _killed,
      );
      expect(await db.historyEntries.count().getSingle(), 0);
      expect(await db.episodeProgress.count().getSingle(), 0);
      expect(
        (await checkpointOf(db, ImportStep.settings))!.state,
        'done',
        reason: 'the steps before it stay done',
      );

      final report = await importer().run();

      expect(await db.historyEntries.count().getSingle(), 100);
      expect(await db.episodeProgress.count().getSingle(), 900);
      expect(
        report.steps[ImportStep.settings]!.notes,
        contains('already done'),
      );
      expect(report.steps[ImportStep.secrets]!.notes, contains('already done'));
      expect(
        report.steps[ImportStep.history]!.notes,
        isNot(contains('already done')),
      );
      expect(report.steps[ImportStep.history]!.written, 1000);
      expect(report.verified, isTrue);
    });

    test('a resumed step reports what its checkpoint recorded', () async {
      await writeV2(dir);
      truncateTail(hiveFile(dir, 'settings_box'), 5);
      await expectLater(
        importer(
          beforeParse: (step) {
            if (step == ImportStep.history) throw const _Kill();
          },
        ).run(),
        _killed,
      );

      final report = await importer().run();

      final settings = report.steps[ImportStep.settings]!;
      expect(settings.outcome, BoxReadOutcome.salvaged);
      expect(settings.read, 8, reason: 'the torn frame was the dead key');
      expect(settings.verified, isTrue);
      expect(
        settings.notes,
        containsAll([
          'a salvaged row may hold an older value, and an entry deleted in v2 '
              'may be back',
          'already done',
        ]),
      );
    });

    test('settings is read once for both of its steps, and again by a run '
        'that resumes at secrets', () async {
      await writeV2(dir);
      final first = _ScriptedReader(dir);
      // The secure store refuses, and so does the preference store for the
      // fallback: the run stops in the secrets step, after settings is done.
      secure.failWrites = true;
      final refusing = await openPreferences(
        _RefusingPlatform('trakt_access_token'),
      );
      // A preference write that fails is no data problem: the run stops.
      await expectLater(
        importer(reader: first, preferences: refusing).run(),
        throwsA(
          isA<V2ImportException>()
              .having((e) => e.step, 'step', ImportStep.secrets)
              .having((e) => e.cause, 'cause', isA<FileSystemException>()),
        ),
      );
      expect(first.reads, [V2Box.settings]);
      expect((await checkpointOf(db, ImportStep.settings))!.state, 'done');

      secure.failWrites = false;
      final second = _ScriptedReader(dir);
      final report = await importer(reader: second).run();

      expect(second.reads, [
        V2Box.settings,
        V2Box.history,
        V2Box.library,
        V2Box.downloads,
        V2Box.extensionData,
      ]);
      expect(
        report.steps[ImportStep.settings]!.notes,
        contains('already done'),
      );
      expect(report.steps[ImportStep.secrets]!.written, 2);
      expect(secure.values['trakt_access_token'], 'legacy-trakt-token');
    });

    test('a box whose read ended the app three times is skipped, and the '
        'rest imports', () async {
      await writeV2(dir);
      void killDownloads(ImportStep step) {
        if (step == ImportStep.downloads) throw const _Kill();
      }

      for (var launch = 1; launch <= 3; launch++) {
        await expectLater(importer(beforeParse: killDownloads).run(), _killed);
        expect(await importer().status(), ImportStatus.interrupted);
        expect(
          (await checkpointOf(db, ImportStep.downloads))!.parseAttempts,
          launch,
        );
      }

      // The fourth launch does not even try: the hook would kill it again.
      final report = await importer(beforeParse: killDownloads).run();

      final downloads = report.steps[ImportStep.downloads]!;
      expect(downloads.outcome, BoxReadOutcome.unreadable);
      expect(downloads.verified, isFalse);
      expect(downloads.notes, contains(_endedTheAppThreeTimes));
      expect(report.verified, isFalse);
      for (final step in ImportStep.values) {
        if (step == ImportStep.downloads) continue;
        expect(report.steps[step]!.verified, isTrue, reason: step.name);
      }
      expect(await db.downloadRecords.count().getSingle(), 0);
      expect(await db.extensionData.count().getSingle(), 3);
      expect(prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
      expect(await importer().status(), ImportStatus.done);
      final checkpoint = (await checkpointOf(db, ImportStep.downloads))!;
      expect(checkpoint.state, 'done');
      expect(checkpoint.verified, isFalse);
      expect(logs.where((line) => line.startsWith('warning')), isNotEmpty);
    });

    test(
      'two kills in one read cost no box: the third launch reads it',
      () async {
        // Two impatient restarts while a large box was read (1I Ruling 39).
        await writeV2(dir);
        for (var launch = 1; launch <= 2; launch++) {
          await expectLater(
            importer(
              beforeParse: (step) {
                if (step == ImportStep.history) throw const _Kill();
              },
            ).run(),
            _killed,
          );
        }

        final report = await importer().run();

        expect(report.steps[ImportStep.history]!.outcome, BoxReadOutcome.ok);
        expect(report.steps[ImportStep.history]!.written, 16);
        expect(report.verified, isTrue);
      },
    );

    test('a settings box whose read ended the app three times skips both of '
        'its steps', () async {
      await writeV2(dir);
      for (var launch = 1; launch <= 3; launch++) {
        await expectLater(
          importer(beforeParse: (_) => throw const _Kill()).run(),
          _killed,
        );
      }

      final report = await importer().run();

      for (final step in [ImportStep.settings, ImportStep.secrets]) {
        expect(
          report.steps[step]!.outcome,
          BoxReadOutcome.unreadable,
          reason: step.name,
        );
        expect(report.steps[step]!.notes, contains(_endedTheAppThreeTimes));
      }
      expect(report.steps[ImportStep.history]!.written, 16);
      expect(secure.values, isEmpty);
    });

    test(
      'a read in flight is recorded as an attempt until it returns',
      () async {
        // What a kill in the middle of a read leaves behind: the attempt is
        // committed before the read starts, and cleared only once it returns.
        await writeV2(dir);
        final reader = _GatedReader(dir, V2Box.history);

        final running = importer(reader: reader).run();
        await reader.reached.future;

        final during = (await checkpointOf(db, ImportStep.history))!;
        expect(during.parseAttempts, 1);
        expect(during.state, 'reading');
        expect(await importer().status(), ImportStatus.interrupted);
        reader.release();
        await running;
        final after = (await checkpointOf(db, ImportStep.history))!;
        expect(after.parseAttempts, 0);
        expect(after.state, 'done');
      },
    );

    test(
      'a kill during the write phase never counts as a failed read',
      () async {
        await writeV2(dir, history: historyBox(titles: 300, episodes: 0));
        for (var launch = 1; launch <= 2; launch++) {
          await expectLater(
            importer(
              afterBatch: (step, _) {
                if (step == ImportStep.history) throw const _Kill();
              },
            ).run(),
            _killed,
          );
          expect(
            (await checkpointOf(db, ImportStep.history))!.parseAttempts,
            0,
            reason: 'the parse had returned',
          );
        }

        final report = await importer().run();

        final history = report.steps[ImportStep.history]!;
        expect(history.outcome, BoxReadOutcome.ok);
        expect(history.written, 300);
        expect(await db.historyEntries.count().getSingle(), 300);
        expect(report.verified, isTrue);
      },
    );

    // The read failures a run outlives: the worker died or could not start,
    // or the system refused the file (1I Rulings 34, 37).
    final failures = <Object>[
      RemoteError('the worker was killed', ''),
      IsolateSpawnException('no memory for another isolate'),
      const FileSystemException(
        'Cannot open file',
        '/v2/box',
        OSError('EIO', 5),
      ),
    ];

    for (final failure in failures) {
      test(
        'a read that fails once is made again (${failure.runtimeType})',
        () async {
          await writeV2(dir);
          final reader = _ScriptedReader(
            dir,
            dyingBox: V2Box.history,
            deaths: 1,
            death: failure,
          );

          final report = await importer(reader: reader).run();

          expect(
            reader.reads.where((box) => box == V2Box.history),
            hasLength(2),
          );
          expect(report.steps[ImportStep.history]!.outcome, BoxReadOutcome.ok);
          expect(report.steps[ImportStep.history]!.written, 16);
          expect(report.verified, isTrue);
          expect(
            (await checkpointOf(db, ImportStep.history))!.parseAttempts,
            0,
          );
        },
      );

      test('a read that fails twice is recorded unreadable, and the rest '
          'imports (${failure.runtimeType})', () async {
        await writeV2(dir);
        final reader = _ScriptedReader(
          dir,
          dyingBox: V2Box.library,
          deaths: 2,
          death: failure,
        );

        final report = await importer(reader: reader).run();

        final library = report.steps[ImportStep.library]!;
        expect(library.outcome, BoxReadOutcome.unreadable);
        expect(library.verified, isFalse);
        expect(
          library.notes,
          contains(
            'skipped: reading this box failed twice (${failure.runtimeType})',
          ),
        );
        expect(await db.bookmarks.count().getSingle(), 0);
        expect(report.steps[ImportStep.downloads]!.written, 5);
        expect(prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
        expect((await checkpointOf(db, ImportStep.library))!.state, 'done');
        expect(await importer().status(), ImportStatus.done);
      });
    }

    test('a read that fails and is then killed still counts: three such '
        'launches skip the box (1I Ruling 41)', () async {
      // On a 1 GB stick the worker of the first attempt dies (out of memory)
      // and the retry, with that memory still taken, ends the app. A returned
      // failure must not clear the count, or every launch would end at 1.
      await writeV2(dir);
      for (var launch = 1; launch <= 3; launch++) {
        var parses = 0;
        await expectLater(
          importer(
            reader: _ScriptedReader(dir, dyingBox: V2Box.history, deaths: 1),
            beforeParse: (step) {
              if (step == ImportStep.history && ++parses == 2) {
                throw const _Kill();
              }
            },
          ).run(),
          _killed,
        );
        expect(
          (await checkpointOf(db, ImportStep.history))!.parseAttempts,
          launch,
          reason: 'launch $launch',
        );
      }

      final report = await importer(beforeParse: (_) {}).run();

      final history = report.steps[ImportStep.history]!;
      expect(history.outcome, BoxReadOutcome.unreadable);
      expect(history.notes, contains(_endedTheAppThreeTimes));
      expect(report.steps[ImportStep.library]!.written, 3);
    });

    test('a read the system refused is made again after a 500 ms pause '
        '(1I Ruling 41)', () async {
      // Too many open files, a sharing violation on Windows: a moment can clear
      // them.
      await writeV2(dir);
      final events = <String>[];
      final reader = _ScriptedReader(
        dir,
        dyingBox: V2Box.history,
        deaths: 1,
        death: const FileSystemException('Too many open files'),
      );

      final report = await importer(
        reader: reader,
        beforeParse: (step) => events.add('read ${step.name}'),
        delay: (pause) async => events.add('pause $pause'),
      ).run();

      expect(report.steps[ImportStep.history]!.written, 16);
      expect(events, [
        'read settings',
        'read history',
        'pause ${const Duration(milliseconds: 500)}',
        'read history',
        'read library',
        'read downloads',
        'read extensionData',
      ]);
    });

    test('a worker that died is read again at once: waiting would not help '
        'it', () async {
      await writeV2(dir);
      final reader = _ScriptedReader(dir, dyingBox: V2Box.library, deaths: 1);

      final report = await importer(reader: reader).run();

      expect(report.steps[ImportStep.library]!.written, 3);
      expect(pauses, isEmpty);
    });

    test('a box the system refuses to read is skipped after one retry, and '
        'the run finishes (1I Ruling 37)', () async {
      await writeV2(dir);
      final file = hiveFile(dir, 'history_box');
      addTearDown(() => Process.runSync('chmod', ['644', file.path]));
      Process.runSync('chmod', ['000', file.path]);
      try {
        file.readAsBytesSync();
        markTestSkipped('the file is readable despite chmod 000 (root?)');
        return;
      } on FileSystemException {
        // As intended: this process cannot read it either.
      }
      final reader = _ScriptedReader(dir);

      final report = await importer(reader: reader).run();

      expect(reader.reads.where((box) => box == V2Box.history), hasLength(2));
      expect(pauses, [const Duration(milliseconds: 500)]);
      final history = report.steps[ImportStep.history]!;
      expect(history.outcome, BoxReadOutcome.unreadable);
      expect(history.verified, isFalse);
      expect(
        history.notes.single,
        matches(RegExp(r'^skipped: reading this box failed twice \(\w+\)$')),
      );
      expect(
        history.notes.single,
        isNot(contains(dir.path)),
        reason: 'the note names the error type, not its text',
      );
      expect(report.verified, isFalse);
      expect(report.steps[ImportStep.library]!.written, 3);
      expect(await db.historyEntries.count().getSingle(), 0);
      expect(prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
      expect(await importer().status(), ImportStatus.done);
      final checkpoint = (await checkpointOf(db, ImportStep.history))!;
      expect(checkpoint.parseAttempts, 0, reason: 'no crash was counted');
      expect(checkpoint.verified, isFalse);
      for (final line in logs) {
        expect(line, isNot(contains(dir.path)));
      }
    }, skip: Platform.isWindows ? 'chmod has no effect on Windows' : false);

    test('a v2 directory that cannot be listed still imports, and reports no '
        'quarantined file', () async {
      // Its files can be opened by name (the x bit) but it cannot be listed
      // (no r bit). Listing the quarantined files is for the report only, and
      // must not fail a run.
      await writeV2(dir);
      writeQuarantined(dir, 'history_box');
      addTearDown(() => Process.runSync('chmod', ['755', dir.path]));
      Process.runSync('chmod', ['311', dir.path]);
      try {
        dir.listSync();
        markTestSkipped('the directory lists despite chmod 311 (root?)');
        return;
      } on FileSystemException {
        // As intended: this process cannot list it either.
      }

      final report = await importer().run();

      expect(report.verified, isTrue);
      expect(report.steps[ImportStep.history]!.written, 16);
      expect(report.quarantinedFiles, isEmpty);
      expect(
        logs,
        contains(
          startsWith(
            'warning: v2 import: the v2 directory could not be listed',
          ),
        ),
      );
    }, skip: Platform.isWindows ? 'chmod has no effect on Windows' : false);

    test('a programming error in a read surfaces in debug instead of skipping '
        'the box', () async {
      // An unsendable mapping is an ArgumentError, a mapping bug a TypeError:
      // asserts are on in tests, and in debug the run fails on them.
      for (final error in <Object>[
        ArgumentError('Illegal argument in isolate message'),
        TypeError(),
      ]) {
        await writeV2(dir);
        final reader = _ScriptedReader(
          dir,
          dyingBox: V2Box.history,
          deaths: 1,
          death: error,
        );

        await expectLater(
          importer(reader: reader).run(),
          throwsA(
            isA<V2ImportException>()
                .having((e) => e.step, 'step', ImportStep.history)
                .having((e) => e.cause, 'cause', same(error)),
          ),
        );
        expect(
          (await checkpointOf(db, ImportStep.history))!.parseAttempts,
          0,
          reason: 'the read returned: its count is back to what it was',
        );
      }
    });
  });

  group('verification and atomicity', () {
    // Each step with rows in the database refuses its done checkpoint once.
    const tableOf = {
      ImportStep.settings: 'search_history',
      ImportStep.history: 'history_entries',
      ImportStep.library: 'bookmarks',
      ImportStep.downloads: 'download_records',
      ImportStep.extensionData: 'extension_data',
    };
    for (final MapEntry(key: step, value: table) in tableOf.entries) {
      test("a step's rows and its done checkpoint commit together "
          '(${step.name})', () async {
        await writeV2(dir);
        await db.customStatement(
          'CREATE TRIGGER refuse_done BEFORE INSERT ON import_checkpoints '
          "WHEN NEW.step = '${step.name}' AND NEW.state = 'done' "
          "BEGIN SELECT RAISE(ABORT, 'checkpoint refused'); END",
        );

        await expectLater(importer().run(), _refused('checkpoint refused'));

        final count = await db
            .customSelect('SELECT count(*) AS n FROM $table')
            .getSingle();
        expect(count.read<int>('n'), 0, reason: 'the rows went with it');
        await db.customStatement('DROP TRIGGER refuse_done');
        final report = await importer().run();
        expect(report.verified, isTrue);
      });
    }

    test(
      'a count that does not match at first is written again, once',
      () async {
        await writeV2(dir);
        // The first bookmark written disappears once, as a write that did not
        // land would.
        await db.customStatement('CREATE TABLE dropped_once (n INTEGER)');
        await db.customStatement(
          'CREATE TRIGGER drop_once AFTER INSERT ON bookmarks '
          'WHEN NOT EXISTS (SELECT 1 FROM dropped_once) BEGIN '
          'INSERT INTO dropped_once VALUES (1); '
          'DELETE FROM bookmarks WHERE url = NEW.url; END',
        );
        final batches = <int>[];

        final report = await importer(
          afterBatch: (step, written) {
            if (step == ImportStep.library) batches.add(written);
          },
        ).run();

        expect(
          batches,
          hasLength(2),
          reason: 'written, counted, written again',
        );
        final library = report.steps[ImportStep.library]!;
        expect(library.verified, isTrue);
        expect(library.written, 3);
        expect(await db.bookmarks.count().getSingle(), 3);
      },
    );

    test('a count that still does not match is recorded, with a note, and the '
        'run goes on', () async {
      await writeV2(dir);
      // A bookmark that goes as soon as it is there, both times.
      await db.customStatement(
        'CREATE TRIGGER drop_one AFTER INSERT ON bookmarks '
        "WHEN NEW.url LIKE '%/1' "
        'BEGIN DELETE FROM bookmarks WHERE url = NEW.url; END',
      );
      final batches = <int>[];

      final report = await importer(
        afterBatch: (step, written) {
          if (step == ImportStep.library) batches.add(written);
        },
      ).run();

      expect(batches, hasLength(2));
      final library = report.steps[ImportStep.library]!;
      expect(library.verified, isFalse);
      expect(
        library.notes,
        contains('not verified: bookmarks holds 2 rows where 3 were written'),
      );
      expect(report.verified, isFalse);
      expect((await checkpointOf(db, ImportStep.library))!.verified, isFalse);
      expect(report.steps[ImportStep.downloads]!.verified, isTrue);
      expect(prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
    });
  });

  group('errors (1I Ruling 38)', () {
    for (final onFile in [false, true]) {
      test(
        'a failed run throws V2ImportException naming the step and the '
        'error type, never a value (${onFile ? 'a file' : 'in memory'})',
        () async {
          // A file database answers through its isolate, so drift wraps the
          // SQLite error in a DriftRemoteException whose text is the same.
          if (onFile) allowSeveralDatabases();
          final database = onFile ? openFile('refused.db') : db;
          await writeHiveBox(dir, 'history_box', historyBox());
          await database.customStatement(
            'CREATE TRIGGER refuse_titles BEFORE INSERT ON history_entries '
            "BEGIN SELECT RAISE(ABORT, 'refused'); END",
          );

          final thrown = await importer(database: database)
              .run()
              .then<Object?>((_) => null, onError: (Object error) => error);

          expect(thrown, isA<V2ImportException>());
          final error = thrown! as V2ImportException;
          expect(error.step, ImportStep.history);
          expect(
            error.errorType,
            onFile
                ? 'DriftRemoteException(SqliteException)'
                : 'SqliteException',
          );
          // The cause is what the database threw, which keeps SQLite's error,
          // the statement and its values, for a debugger.
          expect(
            error.cause,
            _sqliteError(
              allOf(contains('https://site.test/title/0'), contains('Title 0')),
            ),
          );
          final text = '$error';
          expect(text, contains('history'));
          expect(text, contains('SqliteException'));
          for (final value in [
            'https://',
            'site.test',
            'Title 0',
            'refused',
            'INSERT',
            'parameters',
            'history_entries',
          ]) {
            expect(text, isNot(contains(value)), reason: text);
          }
          for (final line in logs) {
            for (final value in ['https://', 'site.test', 'Title 0']) {
              expect(line, isNot(contains(value)), reason: line);
            }
          }
          expect(
            logs.where((line) => line.startsWith('error: ')),
            isNotEmpty,
            reason: 'the failure is logged, by step and type',
          );
        },
      );
    }

    test('an error before the steps names no step', () async {
      await writeHiveBox(dir, 'history_box', historyBox());
      await db.customStatement('DROP TABLE home_snapshots');

      await expectLater(
        importer().run(),
        throwsA(
          isA<V2ImportException>()
              .having((e) => e.step, 'step', isNull)
              .having((e) => '$e', 'text', isNot(contains('home_snapshots'))),
        ),
      );
    });

    // 1I's b19: recording that a box was read is a write like any other. Its
    // failure was taken for the read's, and after two the box was skipped for
    // good, with no one asked (against 1I Ruling 37).
    test('a store that cannot record a read fails the run, and skips no '
        'box', () async {
      await writeHiveBox(dir, 'history_box', historyBox());
      await db.customStatement(
        'CREATE TRIGGER refuse_read_record BEFORE UPDATE ON import_checkpoints '
        "WHEN NEW.state = 'writing' "
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      );

      final thrown = await importer().run().then<Object?>(
        (_) => null,
        onError: (Object error) => error,
      );

      // The first box read fails the run, whichever step reads it first.
      expect(thrown, isA<V2ImportException>());
      final step = (thrown! as V2ImportException).step;
      expect(step, isNotNull);
      expect(
        (await checkpointOf(db, step!))?.state,
        'reading',
        reason: 'not given up: no one chose to skip it',
      );
      expect(prefs.peek(PrefKeys.v2ImportVersion), 0);
      expect(
        logs.where((line) => line.contains('failed') || line.contains('skip')),
        everyElement(startsWith('error: ')),
        reason: 'no read is said to have failed, and no box is skipped',
      );
    });

    // 1I's b17: the vacuum only gives free pages back to the system, and an
    // upgrade must not stop on the failure screen for it.
    test('a vacuum that fails is logged by its type, and the run still '
        'completes and marks the import done', () async {
      final database = AppDatabase(
        NativeDatabase.memory().interceptWith(_RefusedVacuum()),
      );
      addTearDown(database.close);
      await writeHiveBox(dir, 'history_box', historyBox());

      final report = await importer(database: database).run();

      expect(report.verified, isTrue);
      expect(prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
      expect(logs.where((line) => line.contains('vacuum')), [
        'warning: v2 import: the vacuum after the prune failed '
            '(StateError); the free pages stay in the file until a later '
            'vacuum',
      ]);
    });
  });

  group('bounds', () {
    test(
      'history over the bounds is imported, then pruned and reported',
      () async {
        await writeHiveBox(dir, 'history_box', {
          for (var i = 0; i < 1200; i++)
            'https://site.test/title/$i': historyRow(i),
        });

        final report = await importer().run();

        final history = report.steps[ImportStep.history]!;
        expect(history.read, 1200);
        expect(history.written, 1200);
        expect(history.verified, isTrue, reason: 'counted before the prune');
        expect(history.pruned, 200);
        expect(await db.historyEntries.count().getSingle(), 1000);
        final store = HistoryStore(db);
        expect(await store.title('https://site.test/title/199'), isNull);
        expect(await store.title('https://site.test/title/200'), isNotNull);
        expect((await checkpointOf(db, ImportStep.history))!.prunedCount, 200);

        final again = await importer().run();
        expect(again.steps[ImportStep.history]!.pruned, 200);
      },
    );

    test(
      'marks over their bound are pruned, the earliest marked first',
      () async {
        await writeHiveBox(dir, 'settings_box', {
          'episode_watch_overrides_v1': jsonEncode({
            for (var i = 0; i < 20100; i++)
              'mark-${i.toString().padLeft(5, '0')}': true,
          }),
        });

        final report = await importer().run();

        expect(report.steps[ImportStep.settings]!.pruned, 100);
        expect(await db.episodeWatchOverrides.count().getSingle(), 20000);
        final marks = EpisodeWatchStore(db);
        expect(await marks.get('mark-00099'), isNull);
        expect(await marks.get('mark-00100'), isTrue);
      },
      timeout: const Timeout(Duration(minutes: 1)),
    );

    test('the version is set after the prune, and also when the prune fails '
        '(7A-R5)', () async {
      await writeHiveBox(dir, 'history_box', {
        for (var i = 0; i < 1200; i++)
          'https://site.test/title/$i': historyRow(i),
      });
      for (final fails in [false, true]) {
        final seen = <int>[];
        final database = AppDatabase(
          NativeDatabase.memory().interceptWith(
            _AtDelete(() {
              seen.add(prefs.peek(PrefKeys.v2ImportVersion));
              if (fails) throw StateError('prune refused');
            }),
          ),
        );
        addTearDown(database.close);
        logs.clear();

        final report = await importer(database: database).run();

        expect(seen, isNotEmpty);
        expect(seen, everyElement(0));
        expect(prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
        final history = report.steps[ImportStep.history]!;
        expect((history.written, history.pruned), (1200, fails ? 0 : 200));
        expect(
          await database.historyEntries.count().getSingle(),
          fails ? 1200 : 1000,
        );
        expect(logs.where((line) => line.contains('the prune failed')), [
          if (fails)
            'warning: v2 import: the prune failed (StateError); the stores '
                'prune at a later write past their bounds',
        ]);
        await prefs.set(PrefKeys.v2ImportVersion, 0);
      }
    });

    test('the end of a run gives the free room in the file back', () async {
      allowSeveralDatabases();
      final database = openFile('vacuum.db');
      Future<int> freePages() async =>
          (await database.customSelect('PRAGMA freelist_count').getSingle())
              .read<int>('freelist_count');
      // 4 MiB that a deleted row left free in the file, as the import's
      // replaced rows and its prune leave room.
      await database.customStatement(
        'INSERT INTO extension_data (key, owner, updated_at_ms, value) '
        "VALUES ('k', NULL, 0, randomblob(4194304))",
      );
      await database.customStatement('DELETE FROM extension_data');
      expect(await freePages(), greaterThan(1000));
      await writeV2(dir);

      await importer(database: database).run();

      expect(await freePages(), 0);
      expect(await importer(database: database).status(), ImportStatus.done);
    });
  });

  group('progress and sharing', () {
    test('progress events cover every step and end at 1.0', () async {
      await writeV2(dir, history: historyBox(titles: 600, episodes: 0));
      final events = <ImportProgress>[];

      await importer().run(onProgress: events.add);

      expect(events.first.step, ImportStep.settings);
      expect(events.first.stepIndex, 0);
      expect(events.first.fraction, 0);
      expect(events.map((e) => e.step).toSet(), ImportStep.values.toSet());
      expect(events.last.step, ImportStep.extensions);
      expect(events.last.fraction, 1.0);
      for (var i = 1; i < events.length; i++) {
        expect(
          events[i].fraction,
          greaterThanOrEqualTo(events[i - 1].fraction),
          reason: 'event $i: ${events[i]}',
        );
      }
      for (final event in events) {
        expect(event.stepCount, ImportStep.values.length);
        expect(event.stepIndex, event.step.index);
        expect(event.done, inInclusiveRange(0, event.total));
      }
      // A step's work is its read, one unit, and one unit per row. Its start
      // comes before the read, with nothing known yet; then the read; one
      // every 250 rows; and its end.
      expect(
        [
          for (final event in events)
            if (event.step == ImportStep.history) (event.done, event.total),
        ],
        [(0, 0), (1, 601), (251, 601), (501, 601), (601, 601), (601, 601)],
      );
      expect(
        events
            .firstWhere((e) => e.step == ImportStep.history && e.done == 251)
            .fraction,
        closeTo((2 + 251 / 601) / ImportStep.values.length, 1e-9),
      );
      for (final step in ImportStep.values) {
        final start = events.firstWhere((e) => e.step == step);
        expect((start.done, start.total), (0, 0), reason: step.name);
        expect(
          start.fraction,
          closeTo(step.index / ImportStep.values.length, 1e-9),
          reason: step.name,
        );
      }
    });

    test('a step starts before its box is read', () async {
      await writeV2(dir);
      final reader = _GatedReader(dir, V2Box.history);
      final events = <ImportProgress>[];

      final running = importer(reader: reader).run(onProgress: events.add);
      await reader.reached.future;

      expect(events.last.step, ImportStep.history);
      expect((events.last.done, events.last.total), (0, 0));
      expect(events.last.fraction, closeTo(2 / ImportStep.values.length, 1e-9));
      reader.release();
      await running;
    });

    test('an install whose steps write nothing still ends at 1.0', () async {
      for (final box in V2Box.values) {
        await writeHiveBox(dir, box.fileName, const {});
      }
      final events = <ImportProgress>[];

      await importer().run(onProgress: events.add);

      expect(events.last.fraction, 1.0);
      for (var i = 1; i < events.length; i++) {
        expect(
          events[i].fraction,
          greaterThanOrEqualTo(events[i - 1].fraction),
          reason: 'event $i: ${events[i]}',
        );
      }
    });

    test('a listener runs in the zone it was registered in, outside the '
        "import's transaction", () async {
      // The listener is called in the middle of the history step's
      // transaction. Called in that transaction's zone, its count would run in
      // the transaction and see the first batch only; in its own zone, it waits
      // for the commit and sees every title. Its own zone is the app's, with
      // the app's error handler, or a widget test's fake clock.
      await writeV2(dir, history: historyBox(titles: 600, episodes: 0));
      Future<int>? counted;
      Object? zoneMark;

      await runZoned(
        () => importer().run(
          onProgress: (event) {
            if (event.step == ImportStep.history && event.done == 251) {
              zoneMark = Zone.current[#listenerZone];
              counted = db.historyEntries.count().getSingle();
            }
          },
        ),
        zoneValues: {#listenerZone: 'registered here'},
      );

      expect(zoneMark, 'registered here');
      expect(await counted, 600);
    });

    test('the log runs in the zone the importer was made in', () async {
      await writeV2(dir);
      final zoneMarks = <Object?>{};
      final made = runZoned(
        () => importer(
          log: (level, message) => zoneMarks.add(Zone.current[#logZone]),
        ),
        zoneValues: {#logZone: 'made here'},
      );

      await made.run();

      expect(zoneMarks, {'made here'});
    });

    test('a listener that throws does not stop the import', () async {
      await writeV2(dir);

      final report = await importer().run(
        onProgress: (_) => throw StateError('the screen is gone'),
      );

      expect(report.verified, isTrue);
      expect(prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
    });

    test('two concurrent run calls share one run', () async {
      await writeV2(dir);
      final reads = <ImportStep>[];
      final shared = importer(beforeParse: reads.add);
      final first = <ImportProgress>[];
      final second = <ImportProgress>[];

      final a = shared.run(onProgress: first.add);
      final b = shared.run(onProgress: second.add);

      expect(identical(a, b), isTrue);
      final (reportA, reportB) = (await a, await b);
      expect(identical(reportA, reportB), isTrue);
      expect(reads, [
        ImportStep.settings,
        ImportStep.history,
        ImportStep.library,
        ImportStep.downloads,
        ImportStep.extensionData,
      ], reason: 'each box read once');
      expect(
        second.last.fraction,
        1.0,
        reason: 'the second caller hears it too',
      );
      expect(first.last.fraction, 1.0);
      expect(await db.historyEntries.count().getSingle(), 4);

      // A call after the run has finished does not join it.
      final later = shared.run();
      expect(identical(later, a), isFalse);
      expect(
        (await later).steps[ImportStep.history]!.notes,
        contains('already done'),
      );
    });

    test('a failed run lets the next call start again', () async {
      await writeV2(dir);
      var kill = true;
      final shared = importer(
        beforeParse: (step) {
          if (kill && step == ImportStep.history) throw const _Kill();
        },
      );
      await expectLater(shared.run(), _killed);

      kill = false;
      final report = await shared.run();

      expect(report.steps[ImportStep.history]!.written, 16);
    });
  });

  group('the v2 directory', () {
    test(
      'is byte-identical after a run, a torn box and locks included',
      () async {
        await writeV2(dir);
        truncateTail(hiveFile(dir, 'history_box'), 7);
        writeQuarantined(dir, 'history_box');
        writeLockFiles(dir);
        final before = await fingerprint(dir);

        final report = await importer().run();

        expect(
          report.steps[ImportStep.history]!.outcome,
          BoxReadOutcome.salvaged,
        );
        expect(report.quarantinedFiles, [
          'history_box.hive.corrupt-1700000000000',
        ]);
        expect(await fingerprint(dir), before);
      },
    );
  });

  group('the calling isolate', () {
    // lowestMaxHold's worst case is six runs, so this test gets a minute.
    test('stays responsive while a large history imports', () async {
      await writeHiveBox(
        dir,
        'history_box',
        historyBox(titles: 500, episodes: 9),
      );
      // A database file on its background isolate and fresh preferences for
      // each run: a run on an imported database would return at once.
      allowSeveralDatabases();
      final runs = [
        for (var i = 0; i < 6; i++)
          importer(
            database: openFile('import_$i.db'),
            preferences: await openPreferences(),
          ),
      ];
      var next = 0;
      late ImportReport report;

      final gap = await lowestMaxHold(() async {
        report = await runs[next++].run();
      });

      expect(report.steps[ImportStep.history]!.written, 5000);
      expect(gap, lessThan(kFrameBudget));
    }, timeout: const Timeout(Duration(minutes: 1)));

    test(
      'stays responsive while long series download records import: their '
      "titles' JSON and hash are made in the worker (1I Ruling 27)",
      () async {
        // Eight titles of 1,500 episodes each. Making one title's JSON and hash
        // takes several milliseconds, and the snapshot rows of all eight are
        // built in one batch: made on this isolate, they would stall it far
        // past a frame.
        allowSeveralDatabases();
        MultimediaItem longSeries(int t) => MultimediaItem(
          title: 'Long series $t',
          url: 'https://site.test/long/$t',
          posterUrl: 'https://img.test/long/$t.jpg',
          contentType: MultimediaContentType.series,
          episodes: [
            for (var e = 1; e <= 1500; e++)
              Episode(
                name: 'Episode $e of a long running series',
                url: 'https://site.test/long/$t/e$e',
                season: e ~/ 100 + 1,
                episode: e % 100 + 1,
                description: 'What happens in episode $e, told at some length.',
                posterUrl: 'https://img.test/long/$t/e$e.jpg',
              ),
          ],
        );
        await writeHiveBox(
          dir,
          'download_metadata_box',
          jsonDecode(
            jsonEncode({
              for (var t = 0; t < 8; t++)
                'long-task-$t': {
                  'item': longSeries(t).toJson(),
                  'episode': null,
                  'timestamp': 1700000000000 + t,
                },
            }),
          ) as Map<String, Object?>,
        );
        final runs = [
          for (var i = 0; i < 6; i++)
            importer(
              database: openFile('downloads_$i.db'),
              preferences: await openPreferences(),
            ),
        ];
        var next = 0;
        late ImportReport report;

        final gap = await lowestMaxHold(() async {
          report = await runs[next++].run();
        });

        expect(report.steps[ImportStep.downloads]!.written, 16);
        expect(report.steps[ImportStep.downloads]!.verified, isTrue);
        expect(gap, lessThan(kFrameBudget));
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  });

  group('ImportProgress', () {
    test('a step is at its start until its work is known, and done when '
        'all of it is', () {
      const starting = ImportProgress(
        step: ImportStep.secrets,
        stepIndex: 1,
        stepCount: 6,
        done: 0,
        total: 0,
      );
      expect(starting.fraction, closeTo(1 / 6, 1e-9));
      const ended = ImportProgress(
        step: ImportStep.secrets,
        stepIndex: 1,
        stepCount: 6,
        done: 1,
        total: 1,
      );
      expect(ended.fraction, closeTo(2 / 6, 1e-9));
      const half = ImportProgress(
        step: ImportStep.history,
        stepIndex: 2,
        stepCount: 6,
        done: 50,
        total: 100,
      );
      expect(half.fraction, closeTo(2.5 / 6, 1e-9));
    });
  });

  group('ImportReport', () {
    test('is verified when every step is', () {
      const ok = StepReport(outcome: BoxReadOutcome.ok, verified: true);
      const not = StepReport(outcome: BoxReadOutcome.ok, verified: false);
      expect(
        const ImportReport(steps: {}, elapsed: Duration.zero).verified,
        isTrue,
      );
      expect(
        const ImportReport(
          steps: {ImportStep.settings: ok, ImportStep.history: ok},
          elapsed: Duration.zero,
        ).verified,
        isTrue,
      );
      expect(
        const ImportReport(
          steps: {ImportStep.settings: ok, ImportStep.history: not},
          elapsed: Duration.zero,
        ).verified,
        isFalse,
      );
    });
  });

  group('the extensions step', () {
    late _FakeLegacy legacy;

    File write(String relative, String text) {
      final file = File(p.join(dir.path, relative));
      file.parent.createSync(recursive: true);
      return file..writeAsStringSync(text);
    }

    /// A legacy install with something in every system.
    void seedLegacy() {
      write(
        p.join('extensions', 'plugin', 'com.a.one', 'meta.json'),
        jsonEncode({
          'packageName': 'com.a.one',
          'name': 'One',
          'version': 3,
          'repositoryUrl': ' $_repoA ',
        }),
      );
      for (final package in ['com.a.three', 'com.a.four']) {
        write(
          p.join('extensions', 'plugin', package, 'meta.json'),
          jsonEncode({'packageName': package, 'version': 1}),
        );
      }
      write(p.join('extensions', 'cloudstream', 'plugins', 'a1.cs3'), 'x');
      write(p.join('extensions', 'cloudstream', 'plugins', 'a2.cs3'), 'x');
      write(
        p.join('extensions', 'cloudstream', 'installed.json'),
        jsonEncode([
          {
            'repositoryUrl': ' $_csRepo1 ',
            'info': jsonDecode(_csInfo('Alpha', 4)),
            'file': 'plugins/a1.cs3',
            'loadError':
                'failed to load https://x.test/p?key=SECRETKEY123 boom',
            'loadErrorVersion': '3.1.0',
          },
          {
            'repositoryUrl': _csRepo2,
            'info': jsonDecode(_csInfo('Alpha', 5)),
            'file': 'plugins/a2.cs3',
          },
        ]),
      );
      legacy = _FakeLegacy({
        'extension_repo_urls': [_repoA, ' $_repoB ', _repoA],
        'extension_removed_repo_urls': [_repoB, 'https://gone.test/index.json'],
        'extension_collections': jsonEncode({
          _collection: [_repoA, _repoC],
        }),
        'extension_seen_plugins': jsonEncode({
          _repoA: ['com.a.one', 'com.a.two', 'com.a.four'],
          _repoC: ['com.a.two', 'com.a.three', 'com.a.four'],
        }),
        'cloudstream_enabled_v1': false,
        'cloudstream_home_provider_v1': 'ProviderX',
        'cloudstream_removed_repos_v1': ['https://cs-gone.test/repo.json'],
        'cloudstream_repos_v1': [
          jsonEncode({
            'url': ' $_csRepo1 ',
            'name': 'CS one',
            'plugins': [jsonDecode(_csInfo('Alpha', 4))],
          }),
        ],
        'nuvio_enabled_v1': false,
        'nuvio_tmdb_api_key': _tmdbKey,
        'nuvio_repos_v1': [
          jsonEncode({
            'manifestUrl': ' $_nuvio1 ',
            'addedAt': '2024-05-06T07:08:09Z',
            'lastCheckedAt': '2024-02-03T04:05:06+02:00',
            'lastUpdatedAt': '2024-02-04T00:00:00Z',
            'manifest': {
              'name': 'N1',
              'scrapers': [
                {'id': 'scraper1'},
                {'id': 'scraper2'},
              ],
            },
            'disabled': ['scraper1'],
            'enabledOverrides': ['scraper2', 'scraper1'],
          }),
          jsonEncode({
            'manifestUrl': _nuvio2,
            'manifest': {
              'scrapers': [
                {'id': 'scraper1'},
              ],
            },
            'enabledOverrides': ['scraper1'],
          }),
          // The first one's address once trimmed: a repeat, dropped with its
          // choices.
          jsonEncode({
            'manifestUrl': _nuvio1,
            'enabledOverrides': ['scraper3'],
          }),
        ],
        'nuvio_scraper_settings_scraper1': '{"quality":"hd"}',
        'stremio_addons_v2': [
          jsonEncode({
            'manifestUrl': _stremioStored,
            'enabled': false,
            'addedAt': '2024-01-02T03:04:05Z',
            'manifest': {'id': 'addon.x'},
          }),
          // A repeat in the middle: the next add-on is at position 1.
          jsonEncode({'manifestUrl': ' $_stremioId '}),
          jsonEncode({'manifestUrl': 'https://addon2.test/manifest.json'}),
        ],
      });
    }

    /// Every row the step wrote, in comparable text.
    Future<Map<String, Object?>> snapshot([AppDatabase? other]) async {
      final target = other ?? db;
      final repos = ExtensionRepositoryStore(target);
      final plugins = ExtensionPluginStore(target);
      return {
        for (final system in ExtensionSystem.values) ...{
          'repos ${system.name}': [
            for (final r in await repos.list(system))
              '${r.kind}/${r.state}/${r.url}/${r.position}/${r.enabled}/'
                  '${r.name}/${r.addedAt.millisecondsSinceEpoch}/'
                  '${r.lastCheckedAt}/${r.lastUpdatedAt}/'
                  '${await repos.listing(system, r.url)}',
          ],
          'plugins ${system.name}': [
            for (final r in await plugins.list(system))
              '${r.id.key}/${r.name}/${r.repositoryUrl}/${r.installedVersion}/'
                  '${r.enabled}/${r.customBaseUrl}/${r.seenAt}/'
                  '${await plugins.details(r.id)}',
          ],
        },
        'failures': [
          for (final f in await ExtensionFailureStore(target).list())
            '${f.id.key}/${f.kind}/${f.message}/${f.failedAt}/${f.attempts}/'
                '${f.appVersion}',
        ],
        'counts': await rowCounts(target),
      };
    }

    test('a full legacy state imports into the rows the ruling names', () async {
      await writeV2(dir);
      seedLegacy();
      await prefs.set(
        PrefKeys.customBaseUrl('com.a.one'),
        'https://custom.test/',
      );
      final progress = <ImportProgress>[];

      final report = await importer(legacy: legacy)
          .run(onProgress: progress.add);

      expect(report.verified, isTrue);
      final step = report.steps[ImportStep.extensions]!;
      expect(step.outcome, BoxReadOutcome.ok);
      expect(step.verified, isTrue);
      expect(progress.every((e) => e.stepCount == 7), isTrue);
      expect(progress.map((e) => e.step), contains(ImportStep.extensions));
      final at = DateTime.fromMillisecondsSinceEpoch(_now, isUtc: true);

      final repos = ExtensionRepositoryStore(db);
      // SkyStream: saved repositories (the repeat dropped, a saved and removed
      // address active), the collection after them, then the removed one.
      final sky = await repos.list(ExtensionSystem.skystream);
      expect(
        [for (final r in sky) (r.url, r.kind, r.state, r.position)],
        [
          (_repoA, 'repository', 'active', 0),
          (_repoB, 'repository', 'active', 1),
          (_collection, 'collection', 'active', 2),
          (
            removedAddressOf('https://gone.test/index.json'),
            'repository',
            'removed',
            3,
          ),
        ],
      );
      expect(sky.every((r) => r.addedAt == at && r.enabled), isTrue);
      expect(
        jsonDecode(
          (await repos.listing(ExtensionSystem.skystream, _collection))!,
        ),
        [_repoA, _repoC],
      );
      // CloudStream: the listing travels, a removed address is a removed row.
      final cs = await repos.list(ExtensionSystem.cloudstream);
      expect(
        [for (final r in cs) (r.url, r.state, r.name)],
        [
          (_csRepo1, 'active', 'CS one'),
          (removedAddressOf('https://cs-gone.test/repo.json'), 'removed', null),
        ],
      );
      expect(
        jsonDecode(
          (await repos.listing(ExtensionSystem.cloudstream, _csRepo1))!,
        )['name'],
        'CS one',
      );
      // Nuvio: manifest, stored time or the clock.
      final nuvio = await repos.list(ExtensionSystem.nuvio);
      expect(nuvio.map((r) => r.url), [_nuvio1, _nuvio2]);
      expect(nuvio[0].addedAt, DateTime.utc(2024, 5, 6, 7, 8, 9));
      expect(nuvio[1].addedAt, at);
      expect(nuvio[0].lastCheckedAt, DateTime.utc(2024, 2, 3, 2, 5, 6));
      expect(nuvio[0].lastUpdatedAt, DateTime.utc(2024, 2, 4));
      expect(nuvio[1].lastCheckedAt, isNull);
      expect(
        jsonDecode(
          (await repos.listing(ExtensionSystem.nuvio, _nuvio1))!,
        )['name'],
        'N1',
      );
      // Stremio: keyed by the normalised address, the repeat dropped.
      final stremio = await repos.list(ExtensionSystem.stremio);
      expect(
        [for (final r in stremio) (r.url, r.position)],
        [(_stremioId, 0), ('https://addon2.test/manifest.json', 1)],
      );
      expect(stremio.first.kind, 'addon');
      expect(stremio.first.enabled, isFalse);
      expect(stremio.first.addedAt, DateTime.utc(2024, 1, 2, 3, 4, 5));
      expect(
        jsonDecode((await repos.listing(ExtensionSystem.stremio, _stremioId))!),
        {'id': 'addon.x'},
      );

      final plugins = ExtensionPluginStore(db);
      // SkyStream: installed wins over seen and keeps seenAt; seen rows name
      // the first repository that listed them.
      final one = (await plugins.get(ExtensionIds.skyStream('com.a.one')))!;
      expect(one.installedVersion, '3');
      expect(one.name, 'One');
      expect(one.repositoryUrl, _repoA);
      expect(one.customBaseUrl, 'https://custom.test/');
      expect(one.seenAt, at);
      expect(await plugins.details(one.id), contains('"packageName"'));
      final two = (await plugins.get(ExtensionIds.skyStream('com.a.two')))!;
      expect(two.installed, isFalse);
      expect(two.seenAt, at);
      expect(two.repositoryUrl, _repoA);
      // An install with no repository takes the one that listed it, and
      // stays without one when two did (v2's pinRepositoryUrl).
      expect(
        (await plugins.get(ExtensionIds.skyStream('com.a.three')))!
            .repositoryUrl,
        _repoC,
      );
      expect(
        (await plugins.get(ExtensionIds.skyStream('com.a.four')))!
            .repositoryUrl,
        isNull,
      );
      // CloudStream: two repositories, one internal name, two rows. Their ids
      // hash the address as stored, spaces and all; the columns are trimmed.
      final csPlugins = await plugins.list(ExtensionSystem.cloudstream);
      expect(
        csPlugins.map((r) => r.id),
        unorderedEquals([
          ExtensionIds.cloudStream(' $_csRepo1 ', 'Alpha'),
          ExtensionIds.cloudStream(_csRepo2, 'Alpha'),
        ]),
      );
      final a1 = (await plugins.get(
        ExtensionIds.cloudStream(' $_csRepo1 ', 'Alpha'),
      ))!;
      // Hashed as stored: the trimmed address is another id.
      expect(
        await plugins.get(ExtensionIds.cloudStream(_csRepo1, 'Alpha')),
        isNull,
      );
      expect(a1.installedVersion, '4');
      expect(a1.name, 'Alpha plugin');
      expect(a1.repositoryUrl, _csRepo1);
      expect(await plugins.details(a1.id), contains('plugins/a1.cs3'));
      // Nuvio choices (2C-6): disabled is off, an override not disabled is on.
      final n1s1 = (await plugins.get(
        ExtensionIds.nuvio(' $_nuvio1 ', 'scraper1'),
      ))!;
      final n1s2 = (await plugins.get(
        ExtensionIds.nuvio(' $_nuvio1 ', 'scraper2'),
      ))!;
      final n2s1 = (await plugins.get(
        ExtensionIds.nuvio(_nuvio2, 'scraper1'),
      ))!;
      expect([n1s1.enabled, n1s2.enabled, n2s1.enabled], [false, true, true]);
      expect(n1s1.installedVersion, isNull);
      expect(n1s1.repositoryUrl, _nuvio1);
      expect(
        await plugins.get(ExtensionIds.nuvio(_nuvio1, 'scraper1')),
        isNull,
      );
      // The repeat repository's scraper3 has no row.
      expect(await plugins.list(ExtensionSystem.nuvio), hasLength(3));
      for (final spelled in [_nuvio1, ' $_nuvio1 ']) {
        expect(
          await plugins.get(ExtensionIds.nuvio(spelled, 'scraper3')),
          isNull,
        );
      }

      // The one load error, with an address cut to its host.
      final failures = await ExtensionFailureStore(db).list();
      expect(failures, hasLength(1));
      expect(
        failures.single.id,
        ExtensionIds.cloudStream(' $_csRepo1 ', 'Alpha'),
      );
      expect(failures.single.kind, 'load');
      expect(failures.single.attempts, 1);
      expect(failures.single.appVersion, '3.1.0');
      expect(failures.single.failedAt, at);

      // The settings, once per scraper, as v2 had them, for both repositories
      // (6G-R18), under a key and owner no SkyStream plugin can form.
      final data = ExtensionDataStore(db);
      expect(await data.get('nuvio/scraper1'), '{"quality":"hd"}');
      final row = await (db.select(
        db.extensionData,
      )..where((t) => t.key.equals('nuvio/scraper1'))).getSingle();
      expect(row.owner, 'nuvio/scraper1');
      // What the extensionData step wrote is still there, and whose settings the
      // three installed SkyStream plugins have.
      expect(await data.get('com.example.alpha:server'), 'server-2');
      expect(await db.extensionData.count().getSingle(), 4 + 3);

      expect(prefs.peek(PrefKeys.cloudStreamEnabled), isFalse);
      expect(prefs.peek(PrefKeys.nuvioEnabled), isFalse);
      expect(prefs.peek(PrefKeys.cloudStreamHomeProvider), 'ProviderX');
      expect(prefs.peek(PrefKeys.nuvioTmdbApiKey), _tmdbKey);
    });

    test('a nuvio:<k> row of v2\'s extension data, as a SkyStream plugin named '
        'nuvio kept it, survives the step unchanged', () async {
      await writeV2(dir);
      await writeHiveBox(dir, 'extension_data_box', {
        'nuvio:scraper1': 'kept by a plugin named nuvio',
      });
      legacy = _FakeLegacy({
        'nuvio_repos_v1': [
          jsonEncode({
            'manifestUrl': _nuvio1,
            'manifest': {
              'scrapers': [
                {'id': 'scraper1'},
              ],
            },
          }),
        ],
        'nuvio_scraper_settings_scraper1': '{"quality":"hd"}',
      });

      final report = await importer(legacy: legacy).run();

      expect(report.verified, isTrue);
      final rows = {
        for (final row in await db.select(db.extensionData).get()) row.key: row,
      };
      // As the extensionData step wrote it: the plugin's value, owned by the
      // package name.
      expect(
        rows['nuvio:scraper1'],
        const ExtensionDataRow(
          key: 'nuvio:scraper1',
          owner: 'nuvio',
          updatedAtMs: _now,
          value: 'kept by a plugin named nuvio',
        ),
      );
      expect(rows['nuvio/scraper1']?.value, '{"quality":"hd"}');
      expect(rows['nuvio/scraper1']?.owner, 'nuvio/scraper1');
      expect(rows, hasLength(extensionBox.length + 2));
    });

    test('a load error with a key in an address is stored with only the '
        'host', () async {
      await writeV2(dir);
      seedLegacy();

      await importer(legacy: legacy).run();

      final failure = (await ExtensionFailureStore(db).list()).single;
      expect(failure.message, contains('x.test'));
      expect(failure.message, isNot(contains('SECRETKEY123')));
      expect(failure.message, isNot(contains('/p?key')));
    });

    // Plan 6G, 6G-2s: those that were there before the update share what v2 had
    // for a scraper's id, and nobody who comes after it does.
    test('two Nuvio repositories that list the same scraper have what v2 saved '
        'for it, however often the import was cut off, and nobody else '
        'has', () async {
      await writeV2(dir);
      const later = 'https://nuvio-later.test/manifest.json';
      final legacy = _FakeLegacy({
        'nuvio_repos_v1': [
          for (final url in [_nuvio1, _nuvio2])
            jsonEncode({
              'manifestUrl': url,
              'manifest': {
                'scrapers': [
                  {'id': 'scraper1'},
                ],
              },
            }),
        ],
        'nuvio_scraper_settings_scraper1': '{"quality":"hd"}',
      });
      for (final cutOff in [ImportStep.extensionData, ImportStep.extensions]) {
        await expectLater(
          importer(
            legacy: legacy,
            afterBatch: (step, _) {
              if (step == cutOff) throw const _Kill();
            },
          ).run(),
          _killed,
        );
      }
      await importer(legacy: legacy).run();

      final settings = NuvioSettingsStore(db);
      await settings.noteShares();
      await ExtensionCatalogStore(db).apply(
        ExtensionCatalogWrite(
          system: ExtensionSystem.nuvio,
          at: DateTime.utc(2026),
          added: [
            ExtensionRepository(
              system: ExtensionSystem.nuvio,
              url: later,
              kind: ExtensionRepository.repositoryKind,
              state: ExtensionRepository.activeState,
              addedAt: DateTime.utc(2026),
            ),
          ],
        ),
      );
      Future<String?> has(String url) async =>
          (await settings.read(ExtensionIds.nuvio(url, 'scraper1'))).value;
      expect(await has(_nuvio1), '{"quality":"hd"}');
      expect(await has(_nuvio2), '{"quality":"hd"}');
      expect(await has(later), isNull);
    });

    // "Not now": the app runs once before the import, and notes then who shares
    // v2's settings, though v2's repositories aren't there yet.
    test('a Nuvio repository has what v2 saved for its scrapers also when the '
        'app ran before the import; one that came since keeps to its '
        'own', () async {
      await writeV2(dir);
      const again = 'https://nuvio-again.test/manifest.json';
      const gone = 'https://nuvio-gone.test/manifest.json';
      const later = 'https://nuvio-later.test/manifest.json';
      final legacy = _FakeLegacy({
        'nuvio_repos_v1': [
          for (final (url, ids) in [
            (_nuvio1, ['scraper1']),
            (_nuvio2, ['scraper1']),
            (again, ['scraper1', 'scraper2']),
            (gone, ['scraper3']),
          ])
            jsonEncode({
              'manifestUrl': url,
              'manifest': {
                'scrapers': [
                  for (final id in ids) {'id': id},
                ],
              },
            }),
        ],
        for (final id in ['scraper1', 'scraper2', 'scraper3'])
          'nuvio_scraper_settings_$id': '{"quality":"hd"}',
      });
      ExtensionRepository added(String url) => ExtensionRepository(
        system: ExtensionSystem.nuvio,
        url: url,
        kind: ExtensionRepository.repositoryKind,
        state: ExtensionRepository.activeState,
        addedAt: DateTime.utc(2026),
      );
      final settings = NuvioSettingsStore(db);
      Future<String?> has(String url) async =>
          (await settings.read(ExtensionIds.nuvio(url, 'scraper1'))).value;

      importer(legacy: legacy).postpone();
      await settings.noteShares();
      final repositories = ExtensionRepositoryStore(db);
      for (final url in [_nuvio2, again, gone, later]) {
        await repositories.upsert(added(url));
      }
      await repositories.setState(
        ExtensionSystem.nuvio,
        gone,
        ExtensionRepository.removedState,
      );
      await db
          .into(db.extensionData)
          .insert(
            ExtensionDataCompanion.insert(
              key: '/nuvio/${ExtensionIds.nuvioSlug(again)}/scraper1',
              owner: Value('/nuvio/${ExtensionIds.nuvioSlug(again)}'),
              value: '{"quality":"sd"}',
              updatedAtMs: 0,
            ),
          );

      await importer(legacy: legacy).run();

      expect(await has(_nuvio1), '{"quality":"hd"}', reason: 'brought');
      expect(await has(_nuvio2), '{"quality":"hd"}', reason: 'added, empty');
      expect(await has(again), '{"quality":"sd"}', reason: "v3's own stays");
      expect(await has(later), isNull, reason: 'v2 never had it');
      expect(await settings.openShares(), [_nuvio2, _nuvio1]);

      // What only the two that got no share would have used doesn't stay behind.
      expect(await settings.dropUnshared(), isEmpty, reason: 'two are open');
      await settings.settle({
        for (final url in [_nuvio1, _nuvio2]) url: ['scraper1'],
      });
      expect(
        {for (final row in await settings.dropUnshared()) row.key},
        {'nuvio/scraper2', 'nuvio/scraper3'},
      );
      expect(await has(_nuvio1), '{"quality":"hd"}');
      expect(await has(again), '{"quality":"sd"}');
    });

    test('a kill after the read and before the commit leaves nothing, and a '
        'resume gives the same rows and counts', () async {
      await writeV2(dir);
      seedLegacy();
      await expectLater(
        importer(
          legacy: legacy,
          afterBatch: (step, _) {
            if (step == ImportStep.extensions) throw const _Kill();
          },
        ).run(),
        _killed,
      );
      // Rolled back whole; the step is not done.
      expect(await db.extensionRepositories.count().getSingle(), 0);
      expect(await db.extensionPlugins.count().getSingle(), 0);
      expect(await db.extensionFailures.count().getSingle(), 0);
      expect(await db.extensionData.count().getSingle(), 3);
      expect(await checkpointOf(db, ImportStep.extensions), isNull);

      final report = await importer(legacy: legacy).run();
      expect(report.verified, isTrue);
      final resumed = await snapshot();

      final fresh = AppDatabase.memory();
      addTearDown(fresh.close);
      allowSeveralDatabases();
      // A clean run in another database, over the same files.
      await importer(
        legacy: legacy,
        database: fresh,
        preferences: await openPreferences(),
      ).run();
      expect(resumed, await snapshot(fresh));
    });

    // The 2C-11 review: the app's source reads SharedPreferences, whose get can
    // throw.
    test('a legacy get that throws fails the step by the error\'s type alone, '
        'writes nothing of the step, and a resumed run completes it', () async {
      await writeV2(dir);
      seedLegacy();

      Object? failure;
      try {
        await importer(legacy: _ThrowingLegacy()).run();
      } on Object catch (error) {
        failure = error;
      }

      expect(
        failure,
        isA<V2ImportException>()
            .having((e) => e.step, 'step', ImportStep.extensions)
            .having((e) => e.errorType, 'errorType', 'StateError')
            .having((e) => e.cause, 'cause', isA<StateError>()),
      );
      expect(
        '$failure',
        'V2ImportException: the extensions step failed (StateError)',
      );
      expect(
        logs,
        contains(
          'error: v2 import: the extensions step failed '
          '(StateError)',
        ),
      );
      expect(logs.join('\n'), isNot(contains('secret value')));
      // Nothing of the step: no row, no preference, no checkpoint. The steps
      // before it are done.
      expect(await db.extensionRepositories.count().getSingle(), 0);
      expect(await db.extensionPlugins.count().getSingle(), 0);
      expect(await db.extensionFailures.count().getSingle(), 0);
      expect(await db.extensionData.count().getSingle(), extensionBox.length);
      expect(prefs.peek(PrefKeys.cloudStreamHomeProvider), isNull);
      expect(await checkpointOf(db, ImportStep.extensions), isNull);
      expect((await checkpointOf(db, ImportStep.extensionData))!.state, 'done');
      expect(await importer(legacy: legacy).status(), ImportStatus.interrupted);

      final report = await importer(legacy: legacy).run();

      expect(report.verified, isTrue);
      expect(
        report.steps[ImportStep.extensionData]!.notes,
        contains('already done'),
      );
      expect(report.steps[ImportStep.extensions]!.outcome, BoxReadOutcome.ok);
      expect((await checkpointOf(db, ImportStep.extensions))!.state, 'done');
      expect(
        await ExtensionRepositoryStore(db).list(ExtensionSystem.skystream),
        isNotEmpty,
      );
      expect(prefs.peek(PrefKeys.cloudStreamHomeProvider), 'ProviderX');
      expect(await importer(legacy: legacy).status(), ImportStatus.done);
    });

    test('a second run is a no-op, because the step is done', () async {
      await writeV2(dir);
      seedLegacy();
      await importer(legacy: legacy).run();
      final before = await snapshot();
      legacy.asked.clear();

      final again = await importer(legacy: legacy).run();

      expect(
        again.steps[ImportStep.extensions]!.notes,
        contains('already done'),
      );
      expect(legacy.asked, isEmpty);
      expect(await snapshot(), before);
    });

    // Whose settings they are (plan 6C, 6C-13), over records in the shapes v2
    // left them in. The values are made up, and compared with isTrue only.
    group('the settings of the SkyStream plugins it brings', () {
      const names = [
        'com.a.one',
        'com.a.two',
        'com.a.three',
        'com.a.four',
        'com.a.five',
        'com.a.six',
        'com.a.gone',
      ];

      /// v2's folders and settings: an address with spaces around it, another
      /// case and a slash at its end; one that is no text; none at all; a folder
      /// from before addresses, whose plugin.json v2 didn't believe; a damaged
      /// meta.json, and one that isn't even text; and settings of a plugin that
      /// was removed.
      Future<void> seedRecords() async {
        await writeV2(dir);
        await writeHiveBox(dir, 'extension_data_box', {
          for (final name in names) ...{
            '$name:password': 'pass-$name',
            '${name.replaceAll('.', '_')}::token': 'token-$name',
          },
        });
        String folder(String name, String file) =>
            p.join('extensions', 'plugin', name, file);
        write(
          folder('com.a.one', 'meta.json'),
          jsonEncode({
            'packageName': 'com.a.one',
            'name': 'One',
            'version': 3,
            'repositoryUrl': ' HTTPS://Repo-A.test/index.json/ ',
          }),
        );
        write(
          folder('com.a.two', 'meta.json'),
          jsonEncode({
            'packageName': 'com.a.two',
            'name': 7,
            'repositoryUrl': 5,
          }),
        );
        write(
          folder('com.a.three', 'meta.json'),
          jsonEncode({'packageName': 'com.a.three', 'version': 1}),
        );
        write(
          folder('com.a.four', 'plugin.json'),
          jsonEncode({
            'packageName': 'com.a.four',
            'version': 2,
            'repositoryUrl': 'https://ignored.test/r',
          }),
        );
        write(folder('com.a.five', 'meta.json'), '{"packageName":"com.a.fi');
        write(
          folder('com.a.six', 'meta.json'),
          '',
        ).writeAsBytesSync([0xff, 0xfe]);
        legacy = _FakeLegacy({
          'extension_repo_urls': [_repoA, _repoB],
        });
      }

      /// Whose settings each has: the address, and the time it was written.
      Future<Map<String, (String, int)>> stamps() async => {
        for (final row in await db.select(db.extensionData).get())
          if (row.key.startsWith('/from/'))
            row.key.substring('/from/'.length): (row.value, row.updatedAtMs),
      };

      const brought = {
        'com.a.one': (_repoA, _now),
        'com.a.two': (' v2', _now),
        'com.a.three': (' v2', _now),
        'com.a.four': (' v2', _now),
      };

      /// Installs [name] from [url] after the import, as a catalog does.
      Future<void> install(String name, String url) async {
        final id = ExtensionIds.skyStream(name);
        final row = await ExtensionPluginStore(db).get(id);
        await ExtensionDataStore(db).replacing(
          id,
          repositoryUrl: url,
          install: () => ExtensionCatalogStore(db).apply(
            ExtensionCatalogWrite(
              system: ExtensionSystem.skystream,
              at: DateTime.fromMillisecondsSinceEpoch(_now + 1000, isUtc: true),
              installs: [
                ExtensionPluginInstall(
                  id: id,
                  expectedVersion: row?.installedVersion,
                  expectedRepositoryUrl: row?.repositoryUrl,
                  version: '9',
                  repositoryUrl: url,
                ),
              ],
            ),
          ),
          isWritten: (applied) => applied.installed.contains(id),
        );
      }

      /// Whether [name] has what v2 kept for it, and nothing else.
      Future<bool> hasV2s(String name) async {
        final data = ExtensionDataStore(db);
        final own = {
          for (final owner in ExtensionDataStore.skyStreamOwners(name))
            ...await data.valuesOf(owner),
        };
        return own.length == 2 &&
            own['$name:password'] == 'pass-$name' &&
            own['${name.replaceAll('.', '_')}::token'] == 'token-$name';
      }

      Future<bool> hasNone(String name) async {
        final data = ExtensionDataStore(db);
        return (await data.valuesOf(name)).isEmpty &&
            (await data.valuesOf(name.replaceAll('.', '_'))).isEmpty;
      }

      /// Runs the import again from its start, as a new version of it would.
      Future<void> runAgain() async {
        await db.delete(db.importCheckpoints).go();
        await prefs.set(PrefKeys.v2ImportVersion, V2Importer.version - 1);
        final report = await importer(legacy: legacy).run();
        for (final step in [ImportStep.extensionData, ImportStep.extensions]) {
          expect(report.steps[step]!.notes, isNot(contains('already done')));
        }
      }

      test('belong to the address v2 recorded, spelled as the repositories '
          'compare theirs, or to nobody yet', () async {
        await seedRecords();
        await importer(legacy: legacy).run();
        expect(await stamps(), brought);
        for (final name in names) {
          expect(await hasV2s(name), isTrue, reason: name);
        }

        // Its update, from the same address without the slash.
        await install('com.a.one', _repoA);
        expect(await hasV2s('com.a.one'), isTrue);
        await install('com.a.one', _repoB);
        expect(await hasNone('com.a.one'), isTrue, reason: 'another address');
        await install('com.a.one', 'https://REPO-A.test/index.json/');
        expect(await hasV2s('com.a.one'), isTrue, reason: 'back again');
      });

      test('go with the first update of one that has no address, which settles '
          'it', () async {
        await seedRecords();
        await importer(legacy: legacy).run();
        for (final name in ['com.a.two', 'com.a.three', 'com.a.four']) {
          await install(name, _repoB);
          expect(await hasV2s(name), isTrue, reason: name);
          expect((await stamps())[name]?.$1, _repoB, reason: name);
          await install(name, _repoA);
          expect(await hasNone(name), isTrue, reason: '$name from elsewhere');
          await install(name, _repoB);
          expect(await hasV2s(name), isTrue, reason: '$name back again');
        }
      });

      test('of one that v3 can\'t read, or that was removed, are nobody\'s: '
          'the next install doesn\'t get them, and they are kept', () async {
        await seedRecords();
        await importer(legacy: legacy).run();
        for (final name in ['com.a.five', 'com.a.six', 'com.a.gone']) {
          await install(name, _repoA);
          expect(await hasNone(name), isTrue, reason: name);
          expect(
            await ExtensionDataStore(db).keepsSettingsOf(name),
            isTrue,
            reason: name,
          );
        }
      });

      test('an import that was cut off, and one that runs a second time, write '
          'the same', () async {
        await seedRecords();
        await expectLater(
          importer(
            legacy: legacy,
            afterBatch: (step, _) {
              if (step == ImportStep.extensions) throw const _Kill();
            },
          ).run(),
          _killed,
        );
        expect(await stamps(), isEmpty, reason: 'rolled back whole');
        for (final run in [importer(legacy: legacy).run, runAgain]) {
          await run();
          expect(await stamps(), brought);
          for (final name in names) {
            expect(await hasV2s(name), isTrue, reason: name);
          }
        }
      });

      test('a second import leaves an address that an update has settled, and '
          'what that one has', () async {
        await seedRecords();
        await prefs.set(
          PrefKeys.customBaseUrl('com.a.one'),
          'https://custom.test/',
        );
        Future<String?> website() async =>
            (await ExtensionPluginStore(db)
                    .get(ExtensionIds.skyStream('com.a.one')))
                ?.customBaseUrl;
        await importer(legacy: legacy).run();
        expect(await website() == 'https://custom.test/', isTrue);
        await install('com.a.three', _repoB);
        await install('com.a.one', _repoB);
        await ExtensionDataStore(db).set('com.a.one:password', 'pass-b');
        final settled = await stamps();
        expect(settled['com.a.one']?.$1, _repoB);
        expect(settled['com.a.three']?.$1, _repoB);

        await runAgain();

        expect(await stamps(), settled);
        final data = ExtensionDataStore(db);
        final own = await data.valuesOf('com.a.one');
        expect(own.length == 1, isTrue);
        expect(own['com.a.one:password'] == 'pass-b', isTrue);
        expect(await data.valuesOf('com_a_one'), isEmpty);
        expect(await website() == null, isTrue, reason: 'nor the website');
        expect(await hasV2s('com.a.three'), isTrue);
        await install('com.a.one', _repoA);
        expect(await hasV2s('com.a.one'), isTrue, reason: 'still kept for it');
        expect(await website() == 'https://custom.test/', isTrue);
      });

      // Its storage was moved to it by the first one.
      test('a second import leaves the storage of an extension that came '
          'since', () async {
        await seedRecords();
        await writeHiveBox(dir, 'extension_data_box', {
          'com_foo_bar::token': 'token-foo',
        });
        write(
          p.join('extensions', 'plugin', 'com.foo-bar', 'meta.json'),
          jsonEncode({'packageName': 'com.foo-bar', 'repositoryUrl': _repoA}),
        );
        await importer(legacy: legacy).run();
        await install('com.foo.bar', _repoB);
        final data = ExtensionDataStore(db);
        await data.set('com_foo_bar::token', 'token-since');

        await runAgain();

        expect(await data.get('com_foo_bar::token') == 'token-since', isTrue);
        expect(await data.get('com.foo-bar/::token') == 'token-foo', isTrue);
      });

      test('the storage two names shared goes along with the only one that is '
          'installed, and stays with the dots where both are', () async {
        await seedRecords();
        await writeHiveBox(dir, 'extension_data_box', {
          'com_foo_bar::token': 'token-foo',
          'com_foo_two::token': 'token-two',
          'com.foo-bar:password': 'pass-foo',
        });
        for (final name in ['com.foo-bar', 'com.foo-two', 'com.foo.two']) {
          write(
            p.join('extensions', 'plugin', name, 'meta.json'),
            jsonEncode({'packageName': name, 'repositoryUrl': _repoA}),
          );
        }
        await importer(legacy: legacy).run();
        final data = ExtensionDataStore(db);
        Future<bool> has(String owner, String value) async =>
            (await data.valuesOf(owner)).values.contains(value);
        expect(
          await has(
            ExtensionDataStore.skyStreamOwners('com.foo-bar').last,
            'token-foo',
          ),
          isTrue,
        );
        expect(await has('com_foo_bar', 'token-foo'), isFalse);
        expect(await has('com.foo-bar', 'pass-foo'), isTrue);
        expect(await has('com_foo_two', 'token-two'), isTrue);
      });
    });

    test('a state with nothing gives an empty step marked done, outcome '
        'missing', () async {
      await writeV2(dir);

      final report = await importer().run();

      final step = report.steps[ImportStep.extensions]!;
      expect(step.outcome, BoxReadOutcome.missing);
      expect(step.verified, isTrue);
      expect(step.written, 2); // the two switches
      final row = (await checkpointOf(db, ImportStep.extensions))!;
      expect(row.state, 'done');
      expect(row.outcome, 'missing');
      expect(await db.extensionRepositories.count().getSingle(), 0);
      expect(await db.extensionPlugins.count().getSingle(), 0);
      expect(await db.extensionFailures.count().getSingle(), 0);
      expect(await db.extensionData.count().getSingle(), 3);
      expect(prefs.peek(PrefKeys.cloudStreamEnabled), isTrue);
      expect(prefs.peek(PrefKeys.nuvioEnabled), isTrue);
      expect(prefs.peek(PrefKeys.cloudStreamHomeProvider), isNull);
      expect(prefs.peek(PrefKeys.nuvioTmdbApiKey), isNull);
    });

    test('an address both saved and removed is active, and its removed entry '
        'is a repeat, in SkyStream as in CloudStream', () async {
      await writeV2(dir);
      legacy = _FakeLegacy({
        'extension_repo_urls': [_repoA],
        'extension_removed_repo_urls': [' $_repoA ', _repoB],
        'cloudstream_repos_v1': [
          jsonEncode({'url': _csRepo1, 'name': 'CS one'}),
        ],
        'cloudstream_removed_repos_v1': [' $_csRepo1 ', _csRepo2],
      });

      final report = await importer(legacy: legacy).run();

      final repos = ExtensionRepositoryStore(db);
      expect(
        [
          for (final r in await repos.list(ExtensionSystem.skystream))
            (r.url, r.state),
        ],
        [(_repoA, 'active'), (removedAddressOf(_repoB), 'removed')],
      );
      expect(
        [
          for (final r in await repos.list(ExtensionSystem.cloudstream))
            (r.url, r.state),
        ],
        [(_csRepo1, 'active'), (removedAddressOf(_csRepo2), 'removed')],
      );
      // One repeat in each system, counted the same way: read, and skipped
      // with the note.
      final step = report.steps[ImportStep.extensions]!;
      expect(step.written, 4 + 2, reason: 'four rows and the two switches');
      expect(step.skipped, 2);
      expect(step.read, step.written + step.skipped);
      expect(
        step.notes,
        contains(
          'skipped (an address or id an earlier entry already named): 2',
        ),
      );
    });

    test('the legacy source is only read, and the support folder is '
        'unchanged', () async {
      await writeV2(dir);
      seedLegacy();
      final before = await fingerprint(dir);

      await importer(legacy: legacy).run();

      expect(legacy.asked, isNotEmpty);
      expect(await fingerprint(dir), before);
    });

    test('the step logs counts only: no address, key, setting or error '
        'text', () async {
      await writeV2(dir);
      seedLegacy();

      await importer(legacy: legacy).run();

      final lines = logs.where((l) => l.contains('extensions')).toList();
      expect(lines, isNotEmpty);
      final text = logs.join('\n');
      for (final secret in [
        '://',
        '.test',
        'KEYSECRET123',
        'SECRETKEY123',
        _tmdbKey,
        'quality',
        'ProviderX',
        'scraper1',
        'com.a.one',
      ]) {
        expect(text, isNot(contains(secret)), reason: secret);
      }
    });
  });

  test('the log hears every step at info', () async {
    await writeV2(dir);

    await importer().run();

    for (final step in ImportStep.values) {
      expect(
        logs.where(
          (line) => line.startsWith('info: ') && line.contains(step.name),
        ),
        isNotEmpty,
        reason: step.name,
      );
    }
    expect(
      logs.where((line) => line.startsWith('${LogLevel.error.name}:')),
      isEmpty,
    );
  });
}

/// The bytes of [box]'s file that are in whole frames.
int _wholeFramesLength(Directory dir, String box) {
  final frames = hiveFrames(hiveFile(dir, box).readAsBytesSync());
  return frames.isEmpty ? 0 : frames.last.offset + frames.last.length;
}
