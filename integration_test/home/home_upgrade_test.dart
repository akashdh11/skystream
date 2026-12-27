/// The upgrade on a device (plan 3D, Task 3D-10; Rulings 3D-21 and 3D-22):
/// `HOME-UPGRADE`, on a fresh install of the preview app, from one of two
/// shapes, `--dart-define=HOME_UPGRADE_FROM=v2` or `=schema2`:
/// - **`v2`:** released v2's install, its Hive boxes written through v2's own
///   storage (`V2StorageService`) and its CloudStream note through v2's legacy
///   SharedPreferences (`writeV2Install`), which the app's import brings in
///   at schema 7, behind its migration screen;
/// - **`schema2`:** a database file at schema 2 (`writeSchemaTwoDatabase`),
///   with the import marked done in the preferences
///   (`PrefKeys.v2ImportVersion`, nothing in the file) and v2's form of a
///   SkyStream sub-provider stored as Home's choice, which the app's data
///   layer upgrades to schema 7.
///
/// Then each upgrade is read back from the device's own database, its
/// preferences and Continue watching, with Home's choice moved to the view's
/// form on its first read. Every row is made up, its addresses on `.invalid`
/// hosts.
///
/// The real app starts through `bootstrap()`, as the core loop and the title
/// kinds' suite start it, so it runs on the app's own data: its support
/// folder, its database and its preferences.
///
/// **Before anything** it fails at once, writing nothing, unless it runs as
/// the preview app (`expectPreviewApp`: the production app's data is never
/// touched), unless `HOME_UPGRADE_FROM` is `v2` or `schema2`, naming the
/// define, and unless the support folder holds no `skystream.db`, since each
/// shape needs a fresh install.
///
/// **The steps, in order:**
/// 1. **The shape,** written before `bootstrap()`, so before the app first
///    opens its database: `v2`, `writeV2Install()`; `schema2`,
///    `writeSchemaTwoDatabase(<support>/skystream.db)`, then the preferences
///    opened (`Preferences.open()`) with `v2ImportVersion` set to
///    `V2Importer.version` and `activeProviderId` to
///    `sample.provider.alpha::sub1`.
/// 2. **The app:** `bootstrap()`; for `v2`, the migration screen runs the
///    import; the shell waited for, then the data layer (`dataReadyProvider`).
/// 3. **The checks,** each on the app's own database and stores:
///    - `PRAGMA user_version` is 7;
///    - the upgraded file's tables, each table's columns in their order, and
///      its index names equal a fresh `AppDatabase.memory()`'s, read as
///      sky_data's database test reads them
///      (`packages/sky_data/test/db/app_database_test.dart`, `_columns`;
///      M15): `structure_same`;
///    - every title, episode and bookmark the shape wrote is there, by its
///      key, and every bookmark's `madeFrom` is null;
///    - there is no snapshot row;
///    - Home's choice: `v2` gives
///      `HomeChosen('cs3:0123456789/SamplePlugin/Sample Provider')`, its
///      CloudStream note made the choice, with `activeProviderId` that and
///      the note (`cloudStreamHomeProvider`) removed; `schema2` gives
///      `HomeChosen('skystream:sample.provider.alpha::sub1')`, with
///      `activeProviderId` that;
///    - Continue watching's target for each row: every row of either shape
///      can reopen its title, a provider's (`ProviderTitle`), an add-on's
///      (`StremioTitle` of the add-on's ref), v2's AniList anime
///      (`AniListTitle`) or a TMDB film (`TmdbTitle`).
///
/// It prints one line, pass or fail, every figure null that its step did not
/// reach, each recorded the moment it is measured:
///
/// ```
/// HOME-UPGRADE {"from":…,"version":…,"structure_same":…,"rows":{"titles":…,"episodes":…,"bookmarks":…},"made_from_null":…,"choice":…,"note":…,"targets":[…]}
/// ```
///
/// - `from`: the define, `v2` or `schema2`.
/// - `version`: the file's `PRAGMA user_version` once upgraded.
/// - `structure_same`: whether its tables, columns and index names are a
///   fresh database's.
/// - `rows`: how many of the shape's titles, episodes and bookmarks are there
///   by their keys: 4, 2 and 3 from `v2`, 3, 1 and 2 from `schema2`.
/// - `made_from_null`: whether every bookmark's `madeFrom` is null.
/// - `choice`: Home's choice as its first read gives it.
/// - `note`: v2's CloudStream note as stored once the choice has settled:
///   null once removed.
/// - `targets`: each row's target in Continue watching, as its toString gives
///   it (every address cut to its host), in the shape's order of its titles.
///
/// **It stays out of CI's smoke step,** as the core loop and the title kinds'
/// suite do: each run needs a fresh install, and the smoke legs share one
/// (Ruling 3D-21; `.github/workflows/ci.yml`).
///
/// **Running it,** as the exit's round runs it on each target (Ruling 3D-22),
/// one target at a time, each line under the controller's watchdog: from
/// `v2`, then from `schema2`, each on a fresh install:
///
/// ```
/// D='--flavor preview --dart-define=SKYSTREAM_CHANNEL=preview --dart-define=SKYSTREAM_NO_BACKGROUND_UPDATES=true'
/// flutter test integration_test/home/home_upgrade_test.dart -d DEVICE $D --dart-define=HOME_UPGRADE_FROM=v2
/// flutter test integration_test/home/home_upgrade_test.dart -d DEVICE $D --dart-define=HOME_UPGRADE_FROM=schema2
/// ```
///
/// - **macOS** (`-d macos`), under the preview-data guard: before the first
///   run, the owner's preview support folder,
///   `~/Library/Application Support/dev.akash.skystream.preview`, is moved
///   aside, and its preferences, which live in its user defaults
///   (`SharedPreferencesAsyncFoundationOptions`), with v2's legacy keys
///   beside them, are exported (`defaults export dev.akash.skystream.preview
///   FILE`, when `defaults read` finds the domain) and deleted. Before the
///   second run, the first run's folder and defaults are deleted, so it too
///   runs on a fresh install. After the second, its folder and defaults are
///   deleted and the owner's put back, then `build/macos` is removed. The
///   suite keeps the display awake while it runs ([_keepAwake]).
/// - **The TV emulator** (`Television_4K`, `-d SERIAL`), at 1080p
///   through `tool/perf/at_1080p.sh`, with `--no-uninstall`: the preview app
///   is uninstalled before each run, which takes its database, both its
///   preference stores and v2's boxes with it, and after the last:
///
///   ```
///   adb -s SERIAL uninstall dev.akash.skystream.preview
///   bash tool/perf/at_1080p.sh --serial SERIAL -- flutter test integration_test/home/home_upgrade_test.dart -d SERIAL --no-uninstall $D --dart-define=HOME_UPGRADE_FROM=v2
///   adb -s SERIAL uninstall dev.akash.skystream.preview
///   bash tool/perf/at_1080p.sh --serial SERIAL -- flutter test integration_test/home/home_upgrade_test.dart -d SERIAL --no-uninstall $D --dart-define=HOME_UPGRADE_FROM=schema2
///   adb -s SERIAL uninstall dev.akash.skystream.preview
///   ```
///
/// `SKYSTREAM_NO_BACKGROUND_UPDATES` keeps the app's own update pass from
/// starting on the new install.
// The printed line is the report.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart'
    show getApplicationSupportDirectory;
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        ProviderTitle,
        StremioTitle,
        TitleTarget,
        TmdbKind,
        TmdbTitle;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        ExtensionIds,
        PrefKeys,
        Preferences,
        V2Importer,
        kDatabaseFileName;
import 'package:skystream/app/bootstrap/bootstrap.dart' show bootstrap;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        bookmarkStoreProvider,
        dataReadyProvider,
        historyStoreProvider,
        preferencesProvider;
import 'package:skystream/common/extensions/stremio_addon_ref.dart'
    show stremioAddonRef;
import 'package:skystream/common/home/continue_watching.dart'
    show continueWatchingProvider;
import 'package:skystream/common/home/home_choice.dart'
    show HomeChosen, homeChoiceProvider;

import '../support/device_steps.dart' show keepAwake, pumpUntil;
import '../support/plain_app.dart' show expectPreviewApp;
import '../support/schema_two_file.dart';
import '../support/v2_install.dart';

/// The shape the commands name: `v2` or `schema2`.
const _from = String.fromEnvironment('HOME_UPGRADE_FROM');

/// v2's CloudStream note (`writeV2Install`): the provider v2 named for Home
/// when it cleared the choice, which becomes the choice.
const _note = 'cs3:0123456789/SamplePlugin/Sample Provider';

/// The schema-2 shape's stored choice, in v2's form of a SkyStream
/// sub-provider, and the view's form its first read moves it to.
const _schemaTwoStored = 'sample.provider.alpha::sub1';
const _schemaTwoChosen = 'skystream:sample.provider.alpha::sub1';

/// The made-up SkyStream package both shapes' provider rows are stamped
/// with, and the add-on their add-on film came from.
const _package = 'sample.provider.alpha';
const _addonUrl = 'https://addon.invalid/manifest.json';

/// The schema version the app upgrades to.
const _version = 7;

/// How long a wait looks before it pumps again.
const _step = Duration(milliseconds: 100);

/// What a shape wrote, and what the upgrade must give back of it: the keys
/// of its titles, episodes and bookmarks, the choice in the view's form, and
/// each title's target, in the order of its titles.
typedef _Shape = ({
  List<String> titles,
  List<String> episodes,
  List<String> bookmarks,
  String chosen,
  Map<String, TitleTarget> targets,
});

void main() {
  // Every frame the app asks for is drawn between the test's own pumps, as on
  // a device: the app runs as it would for a person.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    "the upgrade from released v2's install, or from a schema-2 file: schema "
    '3 with a fresh database\'s structure, every row kept by its key, every '
    "bookmark made from no address, no snapshot, Home's choice in the view's "
    "form, and Continue watching's targets",
    (tester) async {
      // The HOME-UPGRADE line's figures, in its order: null for a step not
      // reached.
      final rows = <String, Object?>{
        'titles': null,
        'episodes': null,
        'bookmarks': null,
      };
      final line = <String, Object?>{
        'from': null,
        'version': null,
        'structure_same': null,
        'rows': rows,
        'made_from_null': null,
        'choice': null,
        'note': null,
        'targets': null,
      };
      // bootstrap()'s error capture replaces both, and the binding checks
      // them as the test body ends, before any tear-down: they are put back
      // first.
      final errorWidgetBuilder = ErrorWidget.builder;
      final debugPrintBefore = debugPrint;
      keepAwake();
      try {
        // Before anything is written: the preview app's data alone, never
        // the production app's.
        await expectPreviewApp();
        if (_from != 'v2' && _from != 'schema2') {
          fail(
            'HOME_UPGRADE_FROM is '
            "${_from.isEmpty ? 'not given' : "'$_from'"}: pass "
            '--dart-define=HOME_UPGRADE_FROM=v2 or '
            '--dart-define=HOME_UPGRADE_FROM=schema2, each on a fresh install',
          );
        }
        line['from'] = _from;
        final support = await getApplicationSupportDirectory();
        final file = File(p.join(support.path, kDatabaseFileName));
        if (file.existsSync()) {
          fail(
            'the support folder holds $kDatabaseFileName: the upgrade needs a '
            'fresh install',
          );
        }

        // The shape, before bootstrap(), so before the app first opens its
        // database.
        final _Shape shape;
        if (_from == 'v2') {
          final wrote = await writeV2Install();
          expect(wrote.note, _note);
          shape = (
            titles: wrote.titles,
            episodes: wrote.episodes,
            bookmarks: wrote.bookmarks,
            chosen: _note,
            targets: _v2Targets(),
          );
        } else {
          await support.create(recursive: true);
          final wrote = await writeSchemaTwoDatabase(file);
          // The import marked done, which is the preferences' marker alone,
          // and v2's form of the choice.
          final prefs = await Preferences.open();
          await prefs.set(PrefKeys.v2ImportVersion, V2Importer.version);
          await prefs.set(PrefKeys.activeProviderId, _schemaTwoStored);
          shape = (
            titles: wrote.titles,
            episodes: wrote.episodes,
            bookmarks: wrote.bookmarks,
            chosen: _schemaTwoChosen,
            targets: _schemaTwoTargets(),
          );
        }

        // The app: for v2 the migration screen runs the import first, so the
        // shell may take longer than a launch's.
        unawaited(bootstrap());
        await pumpUntil(
          tester,
          () => find.byType(AppShell).evaluate().isNotEmpty,
          reason: 'the shell',
          timeout: const Duration(seconds: 120),
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(AppShell)),
        );
        await container
            .read(dataReadyProvider.future)
            .timeout(
              const Duration(seconds: 60),
              onTimeout: () =>
                  fail('Timed out after 60 s waiting for the data layer.'),
            );
        final db = container.read(appDatabaseProvider);

        // The schema: version 7, and a fresh database's structure.
        final version =
            (await db.customSelect('PRAGMA user_version').getSingle())
                .read<int>('user_version');
        line['version'] = version;
        expect(version, _version);
        await _expectFreshStructure(db, line);

        // Every row the shape wrote, by its key.
        final history = container.read(historyStoreProvider);
        final titles = [
          for (final key in shape.titles)
            if (await history.title(key) != null) key,
        ];
        final episodes = [
          for (final key in shape.episodes)
            if (await history.episode(key) != null) key,
        ];
        final bookmarks = await container.read(bookmarkStoreProvider).all();
        final addresses = {for (final bookmark in bookmarks) bookmark.url};
        final kept = [
          for (final key in shape.bookmarks)
            if (addresses.contains(key)) key,
        ];
        rows['titles'] = titles.length;
        rows['episodes'] = episodes.length;
        rows['bookmarks'] = kept.length;
        expect(titles, shape.titles, reason: 'every title, by its key');
        expect(episodes, shape.episodes, reason: 'every episode, by its key');
        expect(kept, shape.bookmarks, reason: 'every bookmark, by its address');
        final madeFromNull = bookmarks.every((b) => b.madeFrom == null);
        line['made_from_null'] = madeFromNull;
        expect(
          madeFromNull,
          isTrue,
          reason: 'every bookmark made from no address',
        );
        final snapshots =
            (await db
                    .customSelect('SELECT COUNT(*) AS n FROM home_snapshots')
                    .getSingle())
                .read<int>('n');
        expect(snapshots, 0, reason: 'no snapshot row');

        // Home's choice, moved to the view's form at its first read. Its
        // writes go without being waited for, so they are looked for, 10 s
        // at most.
        final choice = container.read(homeChoiceProvider);
        line['choice'] = '$choice';
        expect(choice, HomeChosen(shape.chosen));
        final prefs = container.read(preferencesProvider);
        await _settle(
          tester,
          () =>
              prefs.peek(PrefKeys.activeProviderId) == shape.chosen &&
              prefs.peek(PrefKeys.cloudStreamHomeProvider) == null,
          const Duration(seconds: 10),
        );
        line['note'] = prefs.peek(PrefKeys.cloudStreamHomeProvider);
        expect(prefs.peek(PrefKeys.activeProviderId), shape.chosen);
        if (_from == 'v2') {
          expect(
            prefs.peek(PrefKeys.cloudStreamHomeProvider),
            isNull,
            reason: 'the note removed once it made the choice',
          );
        }

        // Continue watching's target for each row.
        final list = container.listen(continueWatchingProvider, (_, _) {});
        try {
          await pumpUntil(
            tester,
            () => (list.read().value?.length ?? 0) >= shape.targets.length,
            reason: "Continue watching's rows",
            timeout: const Duration(seconds: 30),
          );
          final targets = {
            for (final item in list.read().value!)
              item.row.titleUrl: item.target,
          };
          line['targets'] = [
            for (final key in shape.targets.keys) targets[key]?.toString(),
          ];
          for (final MapEntry(:key, value: target) in shape.targets.entries) {
            expect(targets[key], target, reason: "the row $key's target");
          }
        } finally {
          list.close();
        }
      } finally {
        print('HOME-UPGRADE ${jsonEncode(line)}');
        ErrorWidget.builder = errorWidgetBuilder;
        debugPrint = debugPrintBefore;
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

/// Each v2 title's target (`writeV2Install`'s rows): the package's film; its
/// sub-provider's series, stamped `<package>::sub1`; the add-on's film; and
/// v2's AniList anime.
Map<String, TitleTarget> _v2Targets() {
  final package = ExtensionIds.skyStream(_package);
  return {
    'https://sample.invalid/title/film': ProviderTitle(
      package,
      'https://sample.invalid/title/film',
      name: 'Sample Film',
    ),
    'https://sample.invalid/title/series': ProviderTitle(
      package,
      'https://sample.invalid/title/series',
      provider: 'sub1',
      name: 'Sample Series',
    ),
    'tt0000003': _addonFilm(),
    'anilist:21': const AniListTitle(21, name: 'Sample Anime'),
  };
}

/// Each schema-2 title's target (`writeSchemaTwoDatabase`'s rows): the
/// package's film, the add-on's film, and a TMDB film.
Map<String, TitleTarget> _schemaTwoTargets() => {
  'https://sample.invalid/title/film': ProviderTitle(
    ExtensionIds.skyStream(_package),
    'https://sample.invalid/title/film',
    name: 'Sample Film',
  ),
  'tt0000003': _addonFilm(),
  'tmdb:movie:1': const TmdbTitle(TmdbKind.movie, 1, name: 'Sample TMDB Film'),
};

/// Both shapes' add-on film: a Stremio title of its own id, its add-on named
/// by its ref, never by its address.
StremioTitle _addonFilm() => StremioTitle(
  'movie',
  'tt0000003',
  addonRef: stremioAddonRef(ExtensionIds.stremio(_addonUrl)),
  name: 'Sample Add-on Film',
);

/// Compares [db]'s structure with a fresh `AppDatabase.memory()`'s (M15):
/// every table, each table's columns in their order, and the index names.
/// Records `structure_same` in [line] before it fails on a difference.
Future<void> _expectFreshStructure(
  AppDatabase db,
  Map<String, Object?> line,
) async {
  final columns = await _columnsOf(db);
  final indexes = await _indexNamesOf(db);
  // The fresh database runs in memory on this isolate, beside the app's own:
  // drift's warning about a second database is for two over one executor,
  // which these are not.
  final warned = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final fresh = AppDatabase.memory();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = warned;
  final Map<String, List<String>> freshColumns;
  final List<String> freshIndexes;
  try {
    freshColumns = await _columnsOf(fresh);
    freshIndexes = await _indexNamesOf(fresh);
  } finally {
    await fresh.close();
  }
  line['structure_same'] =
      listEquals(columns.keys.toList(), freshColumns.keys.toList()) &&
      columns.keys.every(
        (table) => listEquals(columns[table], freshColumns[table]),
      ) &&
      listEquals(indexes, freshIndexes);
  expect(columns, freshColumns, reason: 'the tables and their columns');
  expect(indexes, freshIndexes, reason: 'the index names');
}

/// Every table of [db] but SQLite's own, by name, with its columns in their
/// order, read as sky_data's database test reads them (`_columns`).
Future<Map<String, List<String>>> _columnsOf(AppDatabase db) async {
  final tables = await db
      .customSelect(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%' ORDER BY name",
      )
      .get();
  return {
    for (final table in tables.map((row) => row.read<String>('name')))
      table: [
        for (final column
            in await db.customSelect('PRAGMA table_info($table)').get())
          column.read<String>('name'),
      ],
  };
}

/// Every index of [db], by name, in order, read from `sqlite_master` as
/// sky_data's database test reads them (`_indexes`).
Future<List<String>> _indexNamesOf(AppDatabase db) async => [
  for (final row
      in await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'index' "
            'ORDER BY name',
          )
          .get())
    row.read<String>('name'),
];

/// Pumps every 100 ms until [done], or for [within]: whether [done] came.
Future<bool> _settle(
  WidgetTester tester,
  bool Function() done,
  Duration within,
) async {
  final clock = Stopwatch()..start();
  while (!done()) {
    if (clock.elapsed >= within) return false;
    await tester.pump(_step);
  }
  return true;
}
