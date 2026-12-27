// Writing the big shapes in setUpAll takes seconds, more on a busy machine, and
// each import of them takes a second or two: the default 30 seconds is too
// close.
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart' show DeepCollectionEquality;
import 'package:drift/drift.dart'
    show
        HasResultSet,
        ResultSetImplementation,
        TableOrViewStatements,
        driftRuntimeOptions;
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart'
    show
        DownloadPhase,
        Episode,
        ExtensionSystem,
        MultimediaContentType,
        MultimediaItem,
        TmdbKind,
        TmdbTitle,
        downloadKeyOf;
import 'package:sky_data/sky_data.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/app/storage/data_fates.dart'
    show clearedSettings, settingsAfterReset;
import 'package:skystream/common/extensions/metadata_titles.dart';
import 'package:skystream/common/home/continue_watching.dart';

import 'v2_fixtures.dart';

// The importer against installs written by v2's own code. The cases that need
// only a few rows, and the ones that break the importer on purpose, run on
// hand-written boxes in sky_data's test/import/v2_importer_test.dart. Every
// importer here keeps its database in a directory of its own, never in the v2
// directory it reads (1I Ruling 13).

/// v2's SharedPreferences, read through `get` alone, as the app's own source
/// will read them (2C-11).
class _LegacyPrefs implements LegacyPrefsSource {
  const _LegacyPrefs();

  @override
  Future<Object?> get(String key) async =>
      (await SharedPreferences.getInstance()).get(key);
}

/// What a test throws to stand for the system killing the app.
class _Kill implements Exception {
  const _Kill();
}

/// A run that a test's hook killed: the run throws its own exception, with the
/// hook's [_Kill] as the cause (1I Ruling 38).
final Matcher _killed = throwsA(
  isA<V2ImportException>().having((e) => e.cause, 'cause', isA<_Kill>()),
);

Future<Preferences> _openPreferences() {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  return Preferences.open();
}

void main() {
  final templates = <V2Shape, V2Template>{};

  setUpAll(() async {
    for (final shape in [
      V2Shape.everything,
      V2Shape.partlyCorrupt,
      V2Shape.largeHistory,
    ]) {
      templates[shape] = await V2Template.write(shape);
    }
  });

  tearDownAll(() {
    for (final template in templates.values) {
      template.delete();
    }
  });

  late Directory dir;
  late Directory dbDir;
  late AppDatabase db;
  late Preferences prefs;
  late SecureStore secure;

  /// A database file in [dbDir], on its background isolate as the app opens
  /// it, closed when the test ends.
  AppDatabase openDatabase(String name) {
    final database = AppDatabase.open(File('${dbDir.path}/$name'));
    addTearDown(database.close);
    return database;
  }

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('v2_import_e2e_');
    dbDir = Directory.systemTemp.createTempSync('v2_import_e2e_db_');
    addTearDown(() async {
      V2Fixture.restorePathProvider();
      await Hive.close();
      for (final d in [dir, dbDir]) {
        if (d.existsSync()) d.deleteSync(recursive: true);
      }
    });
    // v2's SharedPreferences, with no extension state until a test writes it.
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    secure = FlutterSecureStore();
    prefs = await _openPreferences();
    db = openDatabase(kDatabaseFileName);
  });

  V2Importer importer({
    void Function(ImportStep step, int written)? afterBatch,
    AppDatabase? into,
    Preferences? withPrefs,
  }) => V2Importer(
    db: into ?? db,
    prefs: withPrefs ?? prefs,
    copies: SecretCopies.among(withPrefs ?? prefs),
    secure: secure,
    v2Directory: dir,
    legacyPrefs: const _LegacyPrefs(),
    debugAfterBatch: afterBatch,
  );

  test('a full run imports every box and verifies the counts', () async {
    final f = await templates[V2Shape.everything]!.copyTo(dir);
    expect(await importer().status(), ImportStatus.pending);

    final report = await importer().run();

    expect(report.verified, isTrue);
    final history = report.steps[ImportStep.history]!;
    expect(history.read, f.expect.titles + f.expect.episodes); // 5,000
    expect(history.written, f.expect.titles + f.expect.episodes);
    expect(await db.historyEntries.count().getSingle(), f.expect.titles);
    expect(await db.episodeProgress.count().getSingle(), f.expect.episodes);
    expect(await db.bookmarks.count().getSingle(), f.expect.bookmarks);
    expect(await db.trackerSync.count().getSingle(), 1);
    expect(
      prefs.peek(PrefKeys.downloadConcurrency),
      f.expect.downloadConcurrency,
    );
    expect(prefs.peek(PrefKeys.watchHistoryEnabled), isFalse);
    expect(await secure.read('trakt_access_token'), f.expect.plaintextTrakt);
    expect(prefs.containsRaw('trakt_access_token'), isFalse);
    expect(report.quarantinedFiles, isEmpty);
    expect(prefs.peek(PrefKeys.v2ImportVersion), V2Importer.version);
    expect(await importer().status(), ImportStatus.done);

    // A count cannot see a row written under the wrong key form (an md5 for a
    // long URL, an EP_ prefix kept), which is what turns a resume position into
    // 0 (Review Focus 3). So the keys themselves are compared, and v2's own
    // values for the settings, the search history and the snapshots.
    final titles = await db.select(db.historyEntries).get();
    expect({
      for (final row in titles) row.titleUrl,
    }, f.expect.allTitleUrls.toSet());
    final episodes = await db.select(db.episodeProgress).get();
    expect({
      for (final row in episodes)
        (
          url: row.episodeUrl,
          titleUrl: row.titleUrl,
          season: row.season,
          episode: row.episode,
        ),
    }, f.expect.allEpisodes.toSet());
    final sample = await HistoryStore(db).episode(f.expect.sampleEpisodeUrl);
    expect(sample?.positionMs, f.expect.sampleEpisodePosition);

    final records = await db.select(db.downloadRecords).get();
    expect({for (final row in records) row.taskId}, f.expect.taskIds.toSet());
    final extensionData = await db.select(db.extensionData).get();
    expect({
      for (final row in extensionData) row.key,
    }, f.expect.extensionKeys.toSet());
    final marks = await db.select(db.episodeWatchOverrides).get();
    expect({for (final row in marks) row.key}, f.expect.overrideKeys.toSet());

    // What v2 itself held, read the way the importer reads it.
    final reader = V2BoxReader(dir);
    final library = (await reader.read(V2Box.library)).entries;
    final bookmarks = await db.select(db.bookmarks).get();
    expect(
      {for (final row in bookmarks) row.url},
      {
        for (final row in library.values)
          if (row case {'url': final String url}) url,
      },
    );
    expect(
      {for (final row in bookmarks) row.legacyKey},
      library.keys.toSet(),
      reason: "v2's own keys: an md5 for a url over 250 characters",
    );
    expect([
      for (final row in bookmarks)
        if (row.url.length > 250) row.legacyKey,
    ], everyElement(matches(RegExp(r'^[0-9a-f]{32}$'))));
    expect(bookmarks.where((row) => row.url.length > 250), hasLength(3));
    final settings = (await reader.read(V2Box.settings)).entries;
    for (final key in f.expect.playerKeys) {
      // Switched off, it was a way round faults of v2's player: v3 begins with
      // Auto.
      if (key == PrefKeys.playerHwDec.name) {
        expect(settings, contains(key), reason: '$key: v2 had it');
        expect(prefs.containsRaw(key), isFalse, reason: '$key: not taken over');
        continue;
      }
      expect(prefs.peekRaw(key), settings[key], reason: key);
      expect(
        _kindOf(prefs.peekRaw(key)),
        _kindOf(settings[key]),
        reason: '$key keeps its type: a double stays a double',
      );
    }
    // v2.9.1's switch for a part of its player that this app doesn't have.
    expect(settings.keys, contains('dev_use_loader'));
    expect(prefs.names, isNot(contains('dev_use_loader')));
    // Titles stand below their posters here, wherever v2 had them.
    expect(settings['title_position'], 'inside');
    expect(prefs.names, isNot(contains('title_position')));
    expect(
      await SearchHistoryStore(db).recent(),
      settings['search_history'],
      reason: 'v2 kept its list newest first, trimmed and folded already',
    );
    final downloads = (await reader.read(V2Box.downloads)).entries;
    final snapshots = {
      for (final row in downloads.values)
        if (row case {'item': final Map<String, Object?> item})
          _snapshotKeyOf(MultimediaItem.fromJson(item)),
    };
    final titleRows = await db.select(db.downloadTitles).get();
    expect(snapshots, hasLength(lessThan(f.expect.taskIds.length)));
    expect({
      for (final row in titleRows) (row.titleUrl, row.itemHash),
    }, snapshots);
  });

  test('what Reset Data clears does not come back with the next start', () async {
    await templates[V2Shape.everything]!.copyTo(dir);
    await importer().run();
    await clearUserData(db);
    final writes = settingsAfterReset(
      prefs.names,
      platform: TargetPlatform.android,
    );
    await prefs.alone((write) async {
      for (final MapEntry(key: name, :value) in writes.entries) {
        await write(name, value);
      }
    });

    // The next start asks whether there is anything to import, and runs what is
    // left of it.
    final next = importer(withPrefs: await Preferences.open());
    expect(await next.status(), ImportStatus.done);
    await next.run();
    for (final table in <ResultSetImplementation<HasResultSet, Object?>>[
      db.bookmarks,
      db.historyEntries,
      db.episodeProgress,
      db.episodeWatchOverrides,
      db.searchHistory,
      db.trackerSync,
    ]) {
      expect(await table.count().getSingle(), 0, reason: table.entityName);
    }
    final after = await Preferences.open();
    for (final key in clearedSettings) {
      // DNS over HTTPS is written as off: with no value the next start would
      // look for v2's.
      final isDoh = key.name == PrefKeys.dohEnabled.name;
      expect(
        after.peekRaw(key.name),
        isDoh ? isFalse : isNull,
        reason: key.name,
      );
    }
    expect(await db.downloadRecords.count().getSingle(), isPositive);
    expect(await db.extensionData.count().getSingle(), isPositive);
  });

  test('the v2 directory is byte-identical after a run', () async {
    await templates[V2Shape.partlyCorrupt]!.copyTo(dir);
    final before = await fingerprint(dir);
    expect(
      before.keys.where((path) => path.endsWith('.lock')),
      isNotEmpty,
      reason: 'a killed v2 leaves its locks, and a read must not touch them',
    );

    await importer().run();

    expect(await fingerprint(dir), before);
  });

  test('a kill after 1,000 history rows resumes with no duplicates and '
      'nothing lost', () async {
    final f = await templates[V2Shape.everything]!.copyTo(dir);
    final killed = importer(
      afterBatch: (step, written) {
        if (step == ImportStep.history && written >= 1000) throw const _Kill();
      },
    );

    await expectLater(killed.run(), _killed);
    expect(
      await db.historyEntries.count().getSingle(),
      0,
      reason: 'the step rolled back whole',
    );
    expect(await importer().status(), ImportStatus.interrupted);

    final report = await importer().run();

    expect(await db.historyEntries.count().getSingle(), f.expect.titles);
    expect(await db.episodeProgress.count().getSingle(), f.expect.episodes);
    expect(report.steps[ImportStep.settings]!.notes, contains('already done'));
    expect(report.steps[ImportStep.secrets]!.notes, contains('already done'));
    expect(
      report.steps[ImportStep.history]!.written,
      f.expect.titles + f.expect.episodes,
    );
    expect(report.verified, isTrue);
    expect(await importer().status(), ImportStatus.done);
  });

  group('the extensions step', () {
    late V2ExtensionExpect x;
    late Map<String, String> folderBefore;
    late Map<String, Object?> legacyBefore;

    /// A v2 folder with the five boxes and the legacy extension state, and
    /// what each of them holds before the import.
    Future<V2Fixture> writeInstall() async {
      final f = await templates[V2Shape.everything]!.copyTo(dir);
      x = await V2ExtensionFixture.write(dir);
      folderBefore = await fingerprint(dir);
      legacyBefore = await V2ExtensionFixture.snapshot();
      return f;
    }

    /// Every extension row a run left, in a form two runs compare.
    Future<Map<String, Object?>> rowsOf(AppDatabase database) async {
      final repositories = await database
          .select(database.extensionRepositories)
          .get();
      final plugins = await database.select(database.extensionPlugins).get();
      final failures = await database.select(database.extensionFailures).get();
      final data = await database.select(database.extensionData).get();
      return {
        'repositories': {
          for (final r in repositories)
            '${r.system}|${_shown(r.system, r.url)}': {
              ...r.toJson(),
              'url': _shown(r.system, r.url),
            },
        },
        'plugins': {
          for (final r in plugins) '${r.system}|${r.packageName}': r.toJson(),
        },
        'failures': {
          for (final r in failures)
            '${r.system}|${r.packageName}|${r.kind}': r.toJson(),
        },
        'data': {
          for (final r in data) r.key: [r.owner, r.value],
        },
      };
    }

    test('imports the rows, the four preferences and the nuvio settings '
        'that v2 implies', () async {
      final f = await writeInstall();

      final report = await importer().run();

      expect(report.verified, isTrue);
      expect(report.steps[ImportStep.extensions]!.outcome, BoxReadOutcome.ok);
      // The step counts every row it wrote and the four preferences it set
      // (the fixture sets the home provider and the TMDB key, so all four).
      expect(
        report.steps[ImportStep.extensions]!.written,
        x.repositories.length +
            x.plugins.length +
            x.failureIds.length +
            x.data.length +
            4,
      );
      expect(await importer().status(), ImportStatus.done);

      final repositories = ExtensionRepositoryStore(db);
      final plugins = ExtensionPluginStore(db);
      final failures = ExtensionFailureStore(db);

      // Of a repository that was removed under v2 only a hash of its address comes
      // over (plan 6C, 6C-R20).
      String stored(String url, String state) =>
          state == ExtensionRepository.removedState
          ? removedAddressOf(url)
          : url;

      final wantedRepositories = {
        for (final r in x.repositories)
          '${r.system.name}|${stored(r.url, r.state)}': r,
      };
      var repositoryRows = 0;
      for (final system in ExtensionSystem.values) {
        final rows = await repositories.list(system);
        repositoryRows += rows.length;
        expect(
          [for (final r in rows) _shown(system.name, r.url)],
          [
            for (final r in x.repositories)
              if (r.system == system)
                _shown(system.name, stored(r.url, r.state)),
          ],
          reason: '${system.name}: the rows, in v2\'s order',
        );
        for (final (i, row) in rows.indexed) {
          final want = wantedRepositories['${system.name}|${row.url}']!;
          final why = '${system.name} #$i';
          expect(row.position, i, reason: why);
          expect(row.position, want.position, reason: why);
          expect(row.kind, want.kind, reason: why);
          expect(row.state, want.state, reason: why);
          expect(row.name, want.name, reason: why);
          expect(row.enabled, want.enabled, reason: why);
          if (want.addedAt != null) {
            expect(row.addedAt, want.addedAt, reason: why);
          }
          expect(row.lastCheckedAt, want.lastCheckedAt, reason: why);
          expect(row.lastUpdatedAt, want.lastUpdatedAt, reason: why);
          final listing = await repositories.listing(system, row.url);
          expect(
            listing == null ? null : jsonDecode(listing),
            want.listing,
            reason: '$why: the listing',
          );
        }
      }
      expect(repositoryRows, x.repositories.length);

      final gone = [
        for (final r in x.repositories)
          if (r.state == ExtensionRepository.removedState) r.url,
      ];
      expect(
        gone,
        hasLength(2),
        reason: 'one of SkyStream, one of CloudStream',
      );
      for (final r in await db.select(db.extensionRepositories).get()) {
        final row = '${r.toJson()}';
        for (final url in gone) {
          expect(
            row.contains(url) || row.contains(Uri.parse(url).host),
            isFalse,
            reason: 'a row holds the address of a removed repository',
          );
        }
      }

      var pluginRows = 0;
      for (final system in ExtensionSystem.values) {
        pluginRows += (await plugins.list(system)).length;
      }
      expect(pluginRows, x.plugins.length);
      for (final want in x.plugins) {
        final row = await plugins.get(want.id);
        final why = want.id.label;
        expect(row, isNotNull, reason: why);
        expect(row!.name, want.name, reason: why);
        expect(row.repositoryUrl, want.repositoryUrl, reason: why);
        expect(row.installedVersion, want.installedVersion, reason: why);
        expect(row.enabled, want.enabled, reason: why);
        expect(row.customBaseUrl, want.customBaseUrl, reason: why);
        expect(row.seenAt != null, want.seen, reason: why);
        expect(row.pinned, isFalse, reason: why);
        final details = await plugins.details(want.id);
        expect(
          details != null,
          want.installedVersion != null,
          reason: '$why: details only for an installed plugin',
        );
      }

      final failed = await failures.list();
      expect({for (final r in failed) r.id}, x.failureIds.toSet());
      expect(failed, hasLength(x.failureIds.length));
      for (final r in failed) {
        expect(r.kind, 'load');
        expect(r.attempts, 1);
        expect(x.failureVersions, contains(r.appVersion));
        for (final secret in x.secrets) {
          expect(
            r.message.contains(secret),
            isFalse,
            reason: 'a failure message holds the host and no key',
          );
        }
        expect(r.message, contains('example.test'));
      }

      expect(prefs.peek(PrefKeys.cloudStreamEnabled), x.cloudStreamEnabled);
      expect(prefs.peek(PrefKeys.nuvioEnabled), x.nuvioEnabled);
      expect(
        prefs.peek(PrefKeys.cloudStreamHomeProvider),
        x.cloudStreamHomeProvider,
      );
      expect(prefs.peek(PrefKeys.nuvioTmdbApiKey), x.nuvioTmdbApiKey);

      // The extension_data step's rows are all still there, and the nuvio
      // settings are beside them, one row to a scraper id. So is whose settings
      // each installed SkyStream plugin has (plan 6C, 6C-13): the address v2
      // recorded for its copy, or the mark that it recorded none.
      const stamps = {
        '/from/com.example.alpha': 'https://repo-one.example.test/repo.json',
        '/from/com.example.beta': 'https://repo-two.example.test/repo.json',
        '/from/com.example.delta': ' v2',
      };
      final rows = await db.select(db.extensionData).get();
      expect(rows.map((r) => r.key).toSet(), {
        ...f.expect.extensionKeys,
        ...x.data.keys,
        ...stamps.keys,
      });
      expect({
        for (final row in rows)
          if (stamps.containsKey(row.key)) row.key: row.value,
      }, stamps);
      for (final MapEntry(:key, :value) in x.data.entries) {
        final row = rows.singleWhere((r) => r.key == key);
        expect(jsonDecode(row.value), value, reason: key);
        expect(row.owner, key, reason: '$key is owned by its own key');
      }
      for (final secret in x.secrets) {
        expect(
          rows.any((r) => r.key.contains(secret)),
          isFalse,
          reason: 'no key of a row holds the address key',
        );
      }
    });

    test(
      'never writes a v2 file, a legacy key or an extension folder',
      () async {
        await writeInstall();
        expect(
          folderBefore.keys.where((path) => path.contains('extensions')),
          isNotEmpty,
          reason:
              'the plugin folders and the cloudstream files are in the v2 '
              'directory',
        );

        await importer().run();

        expect(await fingerprint(dir), folderBefore);
        // Key by key, so that a failure names a key and never prints a value:
        // a value can hold an add-on's address with its key.
        final legacyAfter = await V2ExtensionFixture.snapshot();
        expect(legacyAfter.keys.toSet(), legacyBefore.keys.toSet());
        for (final key in legacyBefore.keys) {
          expect(
            const DeepCollectionEquality().equals(
              legacyAfter[key],
              legacyBefore[key],
            ),
            isTrue,
            reason: 'legacy key $key reads back the same',
          );
        }
      },
    );

    test('a kill inside the step rolls it back whole, and a resume gives '
        'the rows of a clean run', () async {
      await writeInstall();
      var asked = 0;
      final killed = importer(
        afterBatch: (step, written) {
          if (step != ImportStep.extensions) return;
          asked++;
          throw const _Kill();
        },
      );

      await expectLater(killed.run(), _killed);

      expect(asked, 1, reason: 'the kill was inside the step');
      final afterKill = await rowsOf(db);
      expect(afterKill['repositories'], isEmpty);
      expect(afterKill['plugins'], isEmpty);
      expect(afterKill['failures'], isEmpty);
      expect(
        (afterKill['data']! as Map).keys.where(
          (k) => '$k'.startsWith('nuvio/'),
        ),
        isEmpty,
        reason: 'the transaction rolled back whole',
      );
      expect(await importer().status(), ImportStatus.interrupted);

      final report = await importer().run();

      expect(report.verified, isTrue);
      expect(report.steps[ImportStep.history]!.notes, contains('already done'));
      expect(report.steps[ImportStep.extensions]!.outcome, BoxReadOutcome.ok);
      expect(await importer().status(), ImportStatus.done);
      final resumed = await rowsOf(db);
      expect(resumed['repositories'], hasLength(x.repositories.length));
      expect(resumed['plugins'], hasLength(x.plugins.length));
      expect(resumed['failures'], hasLength(x.failureIds.length));

      // A run that was never killed, into a database of its own.
      final other = openDatabase('clean.db');
      final cleanPrefs = await _openPreferences();
      await importer(into: other, withPrefs: cleanPrefs).run();
      final clean = await rowsOf(other);
      // The clock stamps what v2 kept no time for, so a row's own stamp is not
      // what two runs share.
      Object? withoutStamps(Object? rows) => switch (rows) {
        Map() => {
          for (final e in rows.entries)
            if (!_stamps.contains(e.key)) e.key: withoutStamps(e.value),
        },
        _ => rows,
      };
      expect(withoutStamps(resumed), withoutStamps(clean));
      expect(
        cleanPrefs.peek(PrefKeys.nuvioTmdbApiKey),
        prefs.peek(PrefKeys.nuvioTmdbApiKey),
      );
    });

    test('a second run changes nothing', () async {
      await writeInstall();
      await importer().run();
      final first = await rowsOf(db);

      final report = await importer().run();

      expect(
        report.steps[ImportStep.extensions]!.notes,
        contains('already done'),
      );
      expect(await rowsOf(db), first);
    });

    test('an install with boxes and no extension state is marked missing and '
        'writes no extension row', () async {
      await templates[V2Shape.everything]!.copyTo(dir);

      final report = await importer().run();

      expect(
        report.steps[ImportStep.extensions]!.outcome,
        BoxReadOutcome.missing,
      );
      final rows = await rowsOf(db);
      expect(rows['repositories'], isEmpty);
      expect(rows['plugins'], isEmpty);
      expect(rows['failures'], isEmpty);
      expect(prefs.peek(PrefKeys.cloudStreamEnabled), isTrue);
      expect(prefs.peek(PrefKeys.nuvioEnabled), isTrue);
      expect(prefs.peek(PrefKeys.cloudStreamHomeProvider), isNull);
      expect(prefs.peek(PrefKeys.nuvioTmdbApiKey), isNull);
    });
  });

  test('a partly corrupt install salvages and still finishes', () async {
    final f = await templates[V2Shape.partlyCorrupt]!.copyTo(dir);

    final report = await importer().run();

    expect(report.steps[ImportStep.history]!.outcome, BoxReadOutcome.salvaged);
    expect(report.steps[ImportStep.library]!.outcome, BoxReadOutcome.salvaged);
    expect(report.quarantinedFiles, hasLength(1));
    expect(await importer().status(), ImportStatus.done);
    expect(await db.historyEntries.count().getSingle(), f.expect.titles);
    expect(await db.episodeProgress.count().getSingle(), f.expect.episodes);
    expect(await db.bookmarks.count().getSingle(), f.expect.bookmarks);
    for (final step in [ImportStep.history, ImportStep.library]) {
      expect(
        report.steps[step]!.notes,
        contains(
          'a salvaged row may hold an older value, and an entry deleted in v2 '
          'may be back',
        ),
        reason: step.name,
      );
    }
    // What was readable is all there and counted right.
    expect(report.verified, isTrue);
  });

  test('a legacy plaintext token moves to the secure store; an existing '
      'secure value wins', () async {
    FlutterSecureStorage.setMockInitialValues({'mal_access_token': 'newer'});
    // Plaintext trakt_access_token and mal_access_token in settings_box.
    final f = await V2Fixture.write(dir, V2Shape.settings);

    await importer().run();

    expect(await secure.read('trakt_access_token'), f.expect.plaintextTrakt);
    expect(await secure.read('mal_access_token'), 'newer');
    expect(
      prefs.containsRaw('trakt_access_token'),
      isFalse,
      reason: 'no plaintext copy when the secure write worked',
    );
    expect(prefs.containsRaw('mal_access_token'), isFalse);
  });

  test("what v2 kept of TMDB's titles, which had no address there, opens them "
      '(5A-R5, R6)', () async {
    // As v2 wrote them: one row and one `EP_` row for the title played last,
    // and a download with all of its title but an address.
    final played = {
      'title': 'Sample &amp; Show',
      'url': '',
      'posterUrl': '',
      'contentType': 'series',
      'provider': 'Unknown',
      'tmdbId': 1399,
      'source': null,
      'position': 600000,
      'duration': 2400000,
      'lastEpisodeUrl': '',
      'season': 2,
      'episode': 5,
      'timestamp': 1700000000000,
    };
    Map<String, Object?> download(
      String title,
      MultimediaContentType type,
      int tmdbId, [
      Episode? episode,
    ]) => jsonDecode(
      jsonEncode({
        'item': MultimediaItem(
          title: title,
          url: '',
          posterUrl: '',
          contentType: type,
          tmdbId: tmdbId,
        ).toJson(),
        'episode': episode?.toJson(),
        'timestamp': 1700000000000,
      }),
    ) as Map<String, Object?>;
    Hive.init(dir.path);
    await (await Hive.openBox<dynamic>('history_box'))
        .putAll({'': played, 'EP_': played});
    await (await Hive.openBox<dynamic>('download_metadata_box')).putAll({
      'film': download('Sample Film', MultimediaContentType.movie, 900010),
      'episode': download(
        'Sample Show',
        MultimediaContentType.series,
        1399,
        Episode(name: 'Pilot', url: '', season: 2, episode: 5),
      ),
    });
    await Hive.close();
    final films = Directory('${dbDir.path}/Skystream/Sample Film')
      ..createSync(recursive: true);
    File('${films.path}/Sample Film.mkv').writeAsStringSync('a film');

    final report = await V2Importer(
      db: db,
      prefs: prefs,
      secure: secure,
      copies: SecretCopies.among(prefs),
      v2Directory: dir,
      downloadFolders: () async =>
          V2DownloadFolders(support: dir.path, downloads: [dbDir.path]),
    ).run();
    expect(report.verified, isTrue);

    // The title pages as the app makes them now.
    final show = tmdbItemOf(
      const TmdbTitleDetails(kind: TmdbKind.tv, id: 1399, title: 'Sample Show'),
    );
    final [pilot] = tmdbEpisodesOf(
      const TmdbSeasonDetails(
        tvId: 1399,
        number: 2,
        episodes: [TmdbEpisode(season: 2, number: 5, name: 'Pilot')],
      ),
    );
    final film = tmdbItemOf(
      const TmdbTitleDetails(
        kind: TmdbKind.movie,
        id: 900010,
        title: 'Sample Film',
      ),
    );

    // Continue watching opens the show, whose page finds the position.
    final history = HistoryStore(db);
    final [row] = await history.recent();
    expect(row.title, 'Sample & Show');
    expect(
      historyTargetOf(row),
      const TmdbTitle(TmdbKind.tv, 1399, name: 'Sample & Show'),
    );
    expect((row.titleUrl, row.lastEpisodeUrl), (show.url, pilot.url));
    expect((await history.episode(pilot.url))?.positionMs, 600000);

    // The pages find what was saved, and the saved titles name their pages.
    final downloads = DownloadRecordStore(db);
    final savedFilm = (await downloads.record('film'))!;
    expect(savedFilm.key, downloadKeyOf(film));
    expect(
      (savedFilm.key.title, savedFilm.title.source),
      (film.url, film.source),
    );
    expect(savedFilm.phase, DownloadPhase.done);
    expect(savedFilm.totalBytes, 'a film'.length);
    final savedPilot = (await downloads.record('episode'))!;
    expect(savedPilot.key, downloadKeyOf(show, pilot));
    expect(
      (savedPilot.key.title, savedPilot.title.source),
      (show.url, show.source),
    );
  });

  test('the import reads and maps off the calling isolate', () async {
    final f = await templates[V2Shape.largeHistory]!.copyTo(dir);
    // A fresh database and fresh preferences for each run: a run on an
    // imported database would return at once. Each database is open before
    // the measuring starts, as the app's is before the import.
    final allowedBefore = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(
      () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = allowedBefore,
    );
    final runs = <V2Importer>[];
    for (var i = 0; i < 6; i++) {
      final database = openDatabase('gap_$i.db');
      await database.customSelect('SELECT 1').get();
      final settings = await _openPreferences();
      runs.add(
        V2Importer(
          db: database,
          prefs: settings,
          copies: SecretCopies.among(settings),
          secure: secure,
          v2Directory: dir,
        ),
      );
    }
    var next = 0;
    late ImportReport report;

    final gap = await lowestMaxHold(() async {
      report = await runs[next++].run();
    });

    expect(
      report.steps[ImportStep.history]!.written,
      f.expect.titles + f.expect.episodes,
    );
    expect(gap, lessThan(kFrameBudget));
  });
}

/// An address as a failure message may show it: a Stremio manifest address can
/// hold the person's key in its path, so only its host is shown.
String _shown(String system, String url) =>
    system == ExtensionSystem.stremio.name ? Uri.parse(url).host : url;

/// The fields that hold the import's clock where v2 kept no time, which two
/// runs do not share.
const Set<String> _stamps = {'addedAtMs', 'seenAtMs', 'failedAtMs'};

/// The key of the title snapshot a download of [item] is stored under.
(String, String) _snapshotKeyOf(MultimediaItem item) {
  final title = DownloadTitle.fromItem(item);
  return (title.url, title.itemHash);
}

/// The kind of a stored value, the part of its type a setting must keep.
String _kindOf(Object? value) => switch (value) {
  null => 'null',
  bool() => 'bool',
  int() => 'int',
  double() => 'double',
  String() => 'String',
  List() => 'List',
  _ => 'other',
};
