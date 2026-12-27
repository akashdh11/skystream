import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import '../models/download_file.dart';
import 'app_database.steps.dart';
import 'tables/bookmark_tables.dart';
import 'tables/change_tables.dart';
import 'tables/collection_tables.dart';
import 'tables/download_tables.dart';
import 'tables/episode_watch_tables.dart';
import 'tables/extension_tables.dart';
import 'tables/history_tables.dart';
import 'tables/home_snapshot_tables.dart';
import 'tables/http_cache_tables.dart';
import 'tables/import_tables.dart';
import 'tables/profile_tables.dart';
import 'tables/search_tables.dart';
import 'tables/tracker_tables.dart';
import 'value_free_errors.dart';

part 'app_database.g.dart';

/// The database file's name in the application support directory.
const String kDatabaseFileName = 'skystream.db';

/// The app's SQLite database.
///
/// **There is one file for each profile** (batch 1, part 0), of this one shape.
/// [kDatabaseFileName] is the first profile's, and holds besides what all of them
/// share. In any other (`profileFileName`) only the tables of a person's own are
/// ever written: the history with its places and marks, the bookmarks, the
/// collections, the searches, what the trackers' sync keeps, and the marks of
/// change.
///
/// Open it with [AppDatabase.open]: SQLite then runs on a background isolate,
/// so a long statement never stalls the main isolate's frames. Each store adds
/// its tables to the list below.
///
/// **Errors hold no values.** [AppDatabase.open] and [AppDatabase.memory] pass
/// every statement through [ValueFreeErrors]: a statement or a batch that
/// fails, or the commit or rollback of a transaction, throws a
/// [DataStoreException], whose text names the operation and the type of the
/// error, and not the statement's values (1I Ruling 47). An [Error], a fault in
/// the code, and drift's `CancellationException`, a select that was cancelled
/// (1I-22), pass as they are. Opening is left alone, and so is a transaction's
/// `BEGIN`, which holds no value either: a file that cannot be opened, or one a
/// newer schema wrote, fails with its own error. A database made with the plain
/// constructor, as the schema tests make one, throws the database's own errors.
///
/// **Room on disk.** [AppDatabase.open] turns incremental auto-vacuum on, and
/// keeps the WAL to 4 MiB: once a checkpoint has copied it into the file, the
/// next write starts it over and cuts it back to that size, where it would
/// keep the size of the largest transaction it ever held. Room that deleted
/// rows leave stays in the file, for the rows written next, until
/// `PRAGMA incremental_vacuum` gives it back to the system. The HTTP cache's
/// prune does, after its transaction, and so does the end of the v2 import,
/// each up to 4096 pages (16 MiB at SQLite's default page size) at a time.
/// A file made before auto-vacuum was turned on never takes it: SQLite fixes
/// the mode when a file's first table is made, so on such a file the vacuum
/// does nothing.
///
/// **The schema is at version 7.** The snapshots
/// `drift_schemas/app_database/drift_schema_v1.json` to `drift_schema_v7.json`
/// hold every table with its columns, defaults and indexes, and
/// `test/db/schema_test.dart` fails when the tables below differ from the
/// snapshot of [schemaVersion], in a table, a column, a default or an index, or
/// in the order of a table's columns (its column-order test compares
/// `PRAGMA table_info` with the snapshot's order, which drift's own check
/// leaves out). A change to any of them is a schema change, and it goes like this
/// (1I Ruling 4; it made version 2 in plan 2C, version 3 in plan 3D, version 4 in
/// plan 5A, version 5 in plan 6D, version 6 in batch 1, part 0, and version 7 for
/// the tracks that are kept with a title):
///
/// 1. Bump [schemaVersion].
/// 2. In `packages/sky_data`, run `dart run drift_dev make-migrations`. It
///    writes the snapshot, `drift_schemas/app_database/drift_schema_vN.json`;
///    from the second version on it also writes the steps file
///    `lib/src/db/app_database.steps.dart` (next to this file, which imports
///    it), the migration test `test/drift/app_database/migration_test.dart`,
///    and a `schema_vN.dart` beside the older ones in
///    `test/drift/app_database/generated/`, where it also updates
///    `schema.dart`. All of it is new code: run `dart format` on it once, and
///    it must pass `flutter analyze`. The schema files were made with
///    `--data-classes --companions`, which `make-migrations` passes itself, so
///    a regenerated one needs no flag. The generated database code
///    (`app_database.g.dart`) comes from `dart run tool/codegen.dart` at the
///    repository root.
/// 3. Add the step to the `migrationSteps(...)` call in [_steps]: a
///    `fromNToM` for the new version, which edits the tables through the
///    `schema` the step is given, never the current table classes. The steps
///    of an upgrade run in one transaction ([migration] runs [_upgrade] in
///    it), so an upgrade that fails part-way leaves the file wholly at its
///    old version, and the next open runs it again
///    (`test/db/app_database_test.dart` proves it on every step so far).
///    So a step holds nothing SQLite refuses or ignores inside a
///    transaction, such as `VACUUM` or `PRAGMA foreign_keys`. [migration]
///    keeps its `from > to` refusal in front of the transaction, and
///    synchronous. drift's own refusal of a downgrade throws a `StateError`,
///    and the tests in `test/db/app_database_test.dart` expect the
///    `UnsupportedError` that [migration] throws. Those tests name
///    the version, so move them up with the bump, and so does the device test
///    of the app's own upgrade
///    (`integration_test/home/home_upgrade_test.dart`). The refusal keeps ending
///    with [_newerSchemaClause]: [isNewerSchemaRefusal] looks for it, and the
///    app shows its own message for a file a newer build wrote.
/// 4. Keep the generated migration test, and change it in two places. Its
///    simple tests call `migrateAndValidate` with no options, which ignores a
///    table, an index or a trigger that the code has and the snapshot lacks:
///    pass `options: const ValidationOptions(validateDropped: true)`. Its
///    data-integrity test ships with empty lists and a TODO: fill them for the
///    tables the step touches, with a row at the old version and the row
///    expected after. `schema_test.dart` keeps its snapshot test and its
///    column-order test, which need no change: they take their versions from
///    [schemaVersion] and `GeneratedHelper.versions` (the code against the
///    newest snapshot, and a file upgraded from each older version). A test
///    that opened a file at an older version with no migration went at the
///    first bump, since the migration test covers an old file now.
/// 5. A column added to a table whose last column is a large one needs a table
///    rebuild, `m.alterTable(TableMigration(...))`, not `ADD COLUMN` (1I Ruling
///    29): `ADD COLUMN` would put the new column after the large one on an
///    upgraded install. Today those last columns are `http_cache_entries.body`,
///    `download_titles.episodes_json`, `extension_data.value`,
///    `tracker_sync.value`, `import_checkpoints.notes_json`,
///    `extension_repositories.listing_json`,
///    `extension_repository_notes.seen_json`, `extension_plugins.details_json`,
///    `home_snapshots.body` and `download_records.link_json`. A new column on
///    one of those tables that is not itself the large one goes before it, so
///    the table is rebuilt.
///    `test/db/large_columns_last_test.dart` checks a fresh database only.
@DriftDatabase(
  tables: [
    HistoryEntries,
    EpisodeProgress,
    EpisodeWatchOverrides,
    Bookmarks,
    DownloadTitles,
    DownloadRecords,
    SearchHistory,
    TrackerSync,
    ExtensionData,
    ExtensionRepositories,
    ExtensionRepositoryNotes,
    ExtensionPlugins,
    ExtensionFailures,
    HttpCacheEntries,
    ImportCheckpoints,
    HomeSnapshots,
    Profiles,
    ChangeMarks,
    Collections,
    CollectionTitles,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Opens [file] on a background isolate, creating it if it is not there. The
  /// isolate shuts down when the database is closed. A statement that fails
  /// throws a [DataStoreException] (see the class doc).
  ///
  /// The `setup` callback runs on that isolate as soon as the file is open,
  /// before drift reads the schema version or makes a table, and in this
  /// order: incremental auto-vacuum, which only a new file takes; WAL mode;
  /// the 4 MiB limit on the WAL; and that what is replaced or deleted is
  /// overwritten in the pages that are written anyway, since a row can hold a
  /// password. The last two hold for the connection only, so each open sets
  /// them. It is sent to the isolate, so it must not capture anything.
  factory AppDatabase.open(File file) => AppDatabase(
    NativeDatabase.createBackgroundConnection(
      file,
      setup: (raw) {
        raw
          ..execute('PRAGMA auto_vacuum = INCREMENTAL')
          ..execute('PRAGMA journal_mode = WAL')
          ..execute('PRAGMA journal_size_limit = 4194304')
          ..execute('PRAGMA secure_delete = FAST');
      },
    ).interceptWith(ValueFreeErrors()),
  );

  /// An in-memory database on the calling isolate, for tests of fast logic.
  /// Anything that measures isolate responsiveness opens a file with [open]
  /// instead. A statement that fails throws a [DataStoreException], as on a
  /// file.
  factory AppDatabase.memory() =>
      AppDatabase(NativeDatabase.memory().interceptWith(ValueFreeErrors()));

  @override
  int get schemaVersion => 7;

  /// The close that is under way or done.
  Future<void>? _closing;

  /// Closes the database once: a second call is the first close, and closes
  /// nothing more. The app's Retry after a failed open closes the database
  /// before its provider lets it go, which closes it as well (plan 1G's final
  /// wave, W3's D2). An open that failed fails its close too.
  @override
  Future<void> close() => _closing ??= super.close();

  /// How [migration]'s refusal of a file it cannot open ends. The refusal and
  /// [isNewerSchemaRefusal] share it.
  static const String _newerSchemaClause =
      'and there is no migration between them.';

  /// Whether [error] is [migration]'s refusal of a file that a newer build of
  /// the app wrote (1G Ruling 24): its text holds the refusal's closing clause.
  ///
  /// The text is what can be checked. Through the background isolate of
  /// [AppDatabase.open], the refusal reaches a caller as a
  /// `DriftRemoteException` that carries the `UnsupportedError`'s text, and a
  /// caller need not depend on drift to tell it from another failure: such a
  /// file can never be opened by this build, while another failure may pass. An
  /// error whose text cannot be read is no refusal.
  static bool isNewerSchemaRefusal(Object error) {
    try {
      return error.toString().contains(_newerSchemaClause);
    } on Object {
      return false;
    }
  }

  /// The steps of an older file's upgrade, one version each, for the
  /// generated `migrationSteps` (`app_database.steps.dart`).
  static final _steps = migrationSteps(
    // Version 2 (plan 2C): the extension state's columns. Every one is
    // `ADD COLUMN`: none of the three tables ends in a large column, and
    // the two large ones are added last, after every other column.
    from1To2: (m, schema) async {
      final repositories = schema.extensionRepositories;
      await m.addColumn(repositories, repositories.position);
      await m.addColumn(repositories, repositories.enabled);
      await m.addColumn(repositories, repositories.lastError);
      await m.addColumn(repositories, repositories.lastUpdatedAtMs);
      await m.addColumn(repositories, repositories.listingJson);
      final plugins = schema.extensionPlugins;
      await m.addColumn(plugins, plugins.name);
      await m.addColumn(plugins, plugins.detailsJson);
      final failures = schema.extensionFailures;
      await m.addColumn(failures, failures.appVersion);
    },
    // Version 3 (plan 3D): the Home snapshots' table, and the bookmarks'
    // second key with its index. Every statement adds and no row is
    // rewritten: `bookmarks` ends in an integer, so its column is
    // `ADD COLUMN`, and the index comes after the column it is on.
    from2To3: (m, schema) async {
      await m.createTable(schema.homeSnapshots);
      await m.addColumn(schema.bookmarks, schema.bookmarks.madeFrom);
      await m.createIndex(schema.bookmarksMadeFrom);
    },
    // Version 4 (plan 5A): what a download, a bookmark and a finished title
    // need for the library. Every column is `ADD COLUMN`: none of the three
    // tables ended in a large one, and `link_json`, which can be, is the last.
    // The rows a download already has stay as they are: the app fills them in
    // when it first looks for their files, which a step cannot.
    from3To4: (m, schema) async {
      final downloads = schema.downloadRecords;
      await m.addColumn(downloads, downloads.titleKey);
      await m.addColumn(downloads, downloads.episodeKey);
      await m.addColumn(downloads, downloads.phase);
      await m.addColumn(downloads, downloads.problem);
      await m.addColumn(downloads, downloads.removing);
      await m.addColumn(downloads, downloads.fileRoot);
      await m.addColumn(downloads, downloads.filePath);
      await m.addColumn(downloads, downloads.totalBytes);
      await m.addColumn(downloads, downloads.receivedBytes);
      await m.addColumn(downloads, downloads.finishedAtMs);
      await m.addColumn(downloads, downloads.sideFilesJson);
      await m.addColumn(downloads, downloads.linkJson);
      final bookmarks = schema.bookmarks;
      await m.addColumn(bookmarks, bookmarks.source);
      await m.addColumn(bookmarks, bookmarks.addonType);
      await m.addColumn(bookmarks, bookmarks.addonRef);
      final history = schema.historyEntries;
      await m.addColumn(history, history.finishedAtMs);
      await schema.database.customStatement(_sourceOfOwnBookmarks);
      await m.createIndex(schema.downloadRecordsKey);
      await m.createIndex(schema.downloadRecordsUnfinished);
    },
    // Version 5 (plans 6D and 6G): what is noted about a repository beside its
    // row, in a table of its own. Nothing is known of the repositories that
    // are there already, so it starts empty and no row is touched.
    from4To5: (m, schema) async {
      await m.createTable(schema.extensionRepositoryNotes);
    },
    // Version 6 (batch 1, part 0): the profiles, the marks of change, and the
    // collections. Nothing that is there gets a mark: until it changes, its own
    // row says when it was changed.
    from5To6: (m, schema) async {
      await m.createTable(schema.profiles);
      await m.createTable(schema.changeMarks);
      await m.createTable(schema.collections);
      await m.createTable(schema.collectionTitles);
      await m.createIndex(schema.collectionTitlesTitleUrl);
    },
    // Version 7: the sound and the subtitle that a person chose in a title. Both
    // are `ADD COLUMN`: the table ends in an integer, and neither is large.
    from6To7: (m, schema) async {
      final history = schema.historyEntries;
      await m.addColumn(history, history.chosenAudio);
      await m.addColumn(history, history.chosenSubtitle);
    },
  );

  /// Fills in where a title came from, for the bookmarks version 3 made itself:
  /// the ones with a `made_from`. One of a provider's title has its `provider`
  /// and needs no source. The key says it for the others: `tmdb:movie:<id>` and
  /// `tmdb:tv:<id>` are TMDB's, `anilist:<id>` is AniList's, and anything else
  /// is an add-on's own id.
  ///
  /// The key and not `made_from`, because the key is what opens the title: a
  /// bookmark of an AniList card whose title was found at TMDB has TMDB's key
  /// and AniList's `made_from`.
  static const String _sourceOfOwnBookmarks = '''
UPDATE bookmarks SET source = CASE
  WHEN rtrim(url, '0123456789') IN ('tmdb:movie:', 'tmdb:tv:') THEN 'tmdb'
  WHEN rtrim(url, '0123456789') = 'anilist:' THEN 'anilist'
  ELSE 'addon' END
WHERE made_from IS NOT NULL AND provider IS NULL''';

  /// Runs the [_steps] from [from] to [to], one version at a time, setting
  /// the file's schema version after each: `stepByStep`'s run, which drift
  /// gives as `Migrator.runMigrationSteps` for a caller that runs it in a
  /// transaction of its own, as [migration] does.
  static Future<void> _upgrade(Migrator m, int from, int to) =>
      m.runMigrationSteps(from: from, to: to, steps: _steps);

  /// Creates every table on a new file, and turns foreign keys on for every
  /// open.
  ///
  /// [MigrationStrategy.onCreate] makes the tables and sets the file's schema
  /// version in one transaction. drift sets the version only after `onCreate`,
  /// and runs it outside any transaction, so a first start that was killed in
  /// it, or had no room for all of it, would leave a file with some tables and
  /// no version. Every later open takes that for a new file, and fails on the
  /// first index that is there already: the app would never start again.
  ///
  /// [MigrationStrategy.onUpgrade] runs [_upgrade] on an older file, in one
  /// transaction: drift runs `onUpgrade` outside any, so each statement of a
  /// step would otherwise commit by itself, and a step that failed or was
  /// killed part-way would leave what it had done on a file still at its old
  /// version, where every later open fails on it (a `duplicate column name`).
  /// In the transaction, an upgrade that fails leaves the file wholly at its
  /// old version, and the next open runs it again. The [Migrator] drift gives
  /// runs its statements in the transaction it is called in.
  ///
  /// drift also sends a downgrade to `onUpgrade`: a file written by a newer
  /// build is refused, before any transaction and synchronously, and its
  /// schema version and rows stay as they were. (`setup` has already run by
  /// then: it switched the file's journal mode to WAL, and left its
  /// auto-vacuum as it was.)
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => transaction(() async {
      await m.createAll();
      await customStatement('PRAGMA user_version = $schemaVersion');
    }),
    onUpgrade: (m, from, to) {
      if (from > to) {
        throw UnsupportedError(
          'The database file is at schema version $from, this build is at '
          '$to, $_newerSchemaClause',
        );
      }
      return transaction(() async {
        await _upgrade(m, from, to);
        // drift sets the version after each step, too, but goes on when that
        // fails. The new tables would then be on a file at its old version.
        await customStatement('PRAGMA user_version = $to');
      });
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );
}
