import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart'
    show ApplyInterceptor, OrderingTerm, driftRuntimeOptions;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_core/sky_core.dart'
    show DownloadPhase, ExtensionSystem, MultimediaContentType, MultimediaItem;
import 'package:sky_data/sky_data.dart';

import '../support/hive_fixtures.dart';
import '../support/rows_text.dart';
import '../support/select_log.dart';
import '../support/v2_downloads.dart';

// An import only adds (plan 7A, R1): it can come after "Not now", when v3 has
// been used already. What v3 wrote by then is written here through v3's own
// stores, before the import runs. All of it is made up.

/// What the importer's clock reads in these tests.
const int _now = 1750000000000;

const String _repoA = 'https://repo-a.test/index.json';
const String _repoB = 'https://repo-b.test/index.json';

/// Why a run ended here: a test's hook threw it.
class _Stop implements Exception {
  const _Stop();
}

class _Legacy implements LegacyPrefsSource {
  _Legacy(this.values);
  final Map<String, Object?> values;

  @override
  Future<Object?> get(String key) async => values[key];
}

/// A reader whose first [refusals] reads the system refuses.
class _Refused extends V2BoxReader {
  _Refused(super.dir, this.refusals);
  int refusals;

  @override
  Future<R> readWith<R>(V2Box box, R Function(V2BoxSnapshot snapshot) map) =>
      refusals-- > 0
      ? throw const FileSystemException('refused')
      : super.readWith(box, map);
}

/// A secure store in memory, which can be told not to answer.
class _Secure implements SecureStore {
  final Map<String, String> values = {};
  bool answers = true;

  @override
  Future<String?> read(String key) async =>
      answers ? values[key] : throw StateError('locked');

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

void main() {
  late Directory dir;
  late AppDatabase db;
  late Preferences prefs;
  late _Secure secure;
  late List<String> logs;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('v2_importer_adds_');
    addTearDown(() => dir.deleteSync(recursive: true));
    db = AppDatabase.memory();
    addTearDown(db.close);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    prefs = await Preferences.open();
    secure = _Secure();
    logs = [];
  });

  V2Importer importer({
    AppDatabase? database,
    LegacyPrefsSource? legacy,
    Future<V2DownloadFolders> Function()? folders,
    void Function(ImportStep step, int written)? afterBatch,
    V2BoxReader? reader,
    int at = _now,
  }) => V2Importer(
    db: database ?? db,
    prefs: prefs,
    secure: secure,
    copies: SecretCopies.among(prefs),
    v2Directory: dir,
    legacyPrefs: legacy,
    downloadFolders: folders,
    log: (level, message) => logs.add('${level.name}: $message'),
    clock: () => DateTime.fromMillisecondsSinceEpoch(at),
    debugAfterBatch: afterBatch,
    debugReader: reader,
    debugDelay: (_) async {},
  );

  /// Runs the import up to [step], in which it fails, as on a full disk.
  Future<void> failIn(ImportStep step, {LegacyPrefsSource? legacy}) =>
      expectLater(
        importer(
          legacy: legacy,
          afterBatch: (at, _) => at == step ? throw const _Stop() : null,
        ).run(),
        throwsA(isA<V2ImportException>().having((e) => e.step, 'step', step)),
      );

  Future<int> count(String table) async =>
      (await db.customSelect('SELECT count(*) AS n FROM $table').getSingle())
          .read<int>('n');

  /// [count] rows of [table], made in one statement by [select] over `i`, which
  /// counts from 0.
  Future<void> many(String into, int count, String select) =>
      db.customStatement(
        'WITH RECURSIVE n(i) AS (SELECT 0 UNION ALL SELECT i + 1 FROM n '
        'WHERE i + 1 < $count) INSERT INTO $into SELECT $select FROM n',
      );

  HistoryEntry watched(String url, {int at = _now - 1000, int position = 7}) =>
      HistoryEntry(
        titleUrl: url,
        title: 'From v3',
        posterUrl: 'https://img.test/v3.jpg',
        contentType: 'series',
        positionMs: position,
        durationMs: 100000,
        updatedAtMs: at,
      );

  EpisodeProgressEntry episode(String title, String url, {int at = _now}) =>
      EpisodeProgressEntry(
        episodeUrl: url,
        titleUrl: title,
        positionMs: 5,
        durationMs: 100000,
        updatedAtMs: at,
      );

  Bookmark bookmark(String url, {int at = _now - 1000}) => Bookmark(
    url: url,
    legacyKey: url,
    title: 'From v3',
    posterUrl: '',
    contentType: 'movie',
    addedAtMs: at,
  );

  test('a sync that was joined before the import came to its end hears of what '
      'it brought, and nobody else keeps notes of it', () async {
    await writeHiveBox(dir, 'library_box', {
      for (var i = 0; i < 2; i++)
        'key-$i': libraryRow('https://site.test/library/$i'),
    });
    await writeHiveBox(dir, 'history_box', {
      'https://site.test/title/0': historyRow(0),
    });
    final log = ChangeLog.of(db);
    await log.noteRead();
    await BookmarkStore(db).add(bookmark('https://site.test/library/0'));
    final before = await log.lastSeq();
    await importer().run();
    expect(
      {
        for (final mark in await log.after(before, most: 9))
          (mark.kind, mark.key, mark.deleted, mark.merged),
      },
      {
        ('bookmark', 'https://site.test/library/1', false, false),
        ('title', 'https://site.test/title/0', false, false),
      },
    );

    final alone = AppDatabase.memory();
    addTearDown(alone.close);
    await importer(database: alone).run();
    expect(await ChangeLog.of(alone).all(PortableKind.bookmark), isEmpty);
  });

  group('a row that is there stays,', () {
    test('whole, and the others come', () async {
      const title = 'https://site.test/title/0';
      await HistoryStore(db)
          .saveProgress(watched(title), episode: episode(title, '$title/e1'));
      await BookmarkStore(db).add(bookmark('https://site.test/library/0'));
      await EpisodeWatchStore(db).putAll({'mark-a': false});
      await SearchHistoryStore(db).add('NEWEST query');
      await ExtensionDataStore(db).set('com.a.one:server', 'mine');
      Future<List<Object>> mine() async => [
        await db.select(db.historyEntries).get(),
        await db.select(db.episodeProgress).get(),
        await db.select(db.bookmarks).get(),
        await db.select(db.episodeWatchOverrides).get(),
        await db.select(db.searchHistory).get(),
        await db.select(db.extensionData).get(),
      ];
      final before = await mine();

      await writeHiveBox(dir, 'settings_box', {
        'search_history': <String>['Newest query', 'older query'],
        'episode_watch_overrides_v1': '{"mark-a":true,"mark-b":true}',
      });
      await writeHiveBox(dir, 'history_box', {
        for (var i = 0; i < 2; i++) 'https://site.test/title/$i': historyRow(i),
        for (var e = 1; e < 3; e++)
          'EP_$title/e$e': {...historyRow(0), 'lastEpisodeUrl': '$title/e$e'},
      });
      await writeHiveBox(dir, 'library_box', {
        for (var i = 0; i < 2; i++)
          'key-$i': libraryRow('https://site.test/library/$i'),
      });
      await writeHiveBox(dir, 'extension_data_box', {
        'com.a.one:server': 'theirs',
        'com.a.one:quality': 'hd',
      });

      final report = await importer().run();

      final after = await mine();
      for (final (i, rows) in before.indexed) {
        final now = after[i] as List<Object>;
        expect(now, containsAll(rows as List<Object>));
        expect(now, hasLength(rows.length + 1), reason: '${now.first}');
      }
      expect(report.verified, isTrue);
      for (final (step, written, left) in [
        (ImportStep.history, 2, 2),
        (ImportStep.library, 1, 1),
        (ImportStep.extensionData, 1, 1),
        (ImportStep.settings, 2, 2),
      ]) {
        final it = report.steps[step]!;
        expect((it.written, it.skipped), (written, left), reason: step.name);
      }
    });

    test('and is no reason to call the import wrong, whatever else is in the '
        'tables', () async {
      await BookmarkStore(db).add(bookmark('https://elsewhere.test/1'));
      await TrackerSyncStore(db).write('trakt', 'account', 'connected');
      await ExtensionDataStore(db).set('com.a.one:server', 'mine');
      await writeHiveBox(dir, 'settings_box', {
        'tracking_sync_outbox_v1': '[{"op":"markWatched"}]',
      });
      await writeHiveBox(dir, 'library_box', {
        'key': libraryRow('https://site.test/library/0'),
      });
      await writeHiveBox(dir, 'extension_data_box', {'com.b.two:server': 'x'});

      final report = await importer().run();

      expect(report.verified, isTrue);
      expect(await count('bookmarks'), 2);
      expect(
        await TrackerSyncStore(db)
            .read(TrackerSyncStore.outboxService, TrackerSyncStore.outboxKey),
        '[{"op":"markWatched"}]',
      );
    });

    test('and so does a setting, and the switches of the extensions', () async {
      await prefs.set(PrefKeys.themeMode, 'light');
      await prefs.set(PrefKeys.nuvioEnabled, true);
      await prefs.set(PrefKeys.nuvioTmdbApiKey, 'mine');
      await writeHiveBox(dir, 'settings_box', {
        'theme_mode': 'dark',
        'download_concurrency': 7,
      });

      final report = await importer(
        legacy: _Legacy({
          'nuvio_enabled_v1': false,
          'cloudstream_enabled_v1': false,
          'nuvio_tmdb_api_key': 'theirs',
        }),
      ).run();

      expect(prefs.peek(PrefKeys.themeMode), 'light');
      expect(prefs.peek(PrefKeys.downloadConcurrency), 7);
      expect(prefs.peek(PrefKeys.nuvioEnabled), isTrue);
      expect(prefs.peek(PrefKeys.nuvioTmdbApiKey), 'mine');
      expect(report.verified, isTrue);
      expect(report.steps[ImportStep.settings]!.skipped, 1);
    });

    test("and v2's queue for the trackers stays out beside v3's, and the log "
        'says so', () async {
      final sync = TrackerSyncStore(db);
      await sync.write(
        TrackerSyncStore.outboxService,
        TrackerSyncStore.outboxKey,
        '["v3"]',
      );
      await writeHiveBox(dir, 'settings_box', {
        'tracking_sync_outbox_v1': '["v2"]',
      });

      await importer().run();

      expect(
        await sync.read(
          TrackerSyncStore.outboxService,
          TrackerSyncStore.outboxKey,
        ),
        '["v3"]',
      );
      expect(logs, contains(contains('queue')));
    });

    test("and an episode doesn't come back to a title that was finished "
        'since', () async {
      const title = 'https://site.test/title/0';
      final history = HistoryStore(db);
      await history.saveProgress(watched(title));
      await history.finish(title, atMs: _now - 500);
      await writeHiveBox(dir, 'history_box', {
        title: historyRow(0),
        'EP_$title/e1': {...historyRow(0), 'lastEpisodeUrl': '$title/e1'},
      });

      await importer().run();

      expect(await history.episode('$title/e1'), isNull);
      expect(await history.title(title), isNull);
    });
  });

  group('times and bounds:', () {
    test("what v2 kept no time for comes before the oldest that is there, in "
        "v2's order", () async {
      const first = _now - 5000;
      await db.customStatement(
        "INSERT INTO search_history VALUES ('mine', 'mine', $first)",
      );
      await db.customStatement(
        "INSERT INTO episode_watch_overrides VALUES ('mine', 1, $first)",
      );
      await BookmarkStore(db).add(bookmark('https://mine.test/', at: first));
      await writeHiveBox(dir, 'settings_box', {
        'search_history': <String>['b', 'a'],
        'episode_watch_overrides_v1': '{"m1":true,"m2":true}',
      });
      await writeHiveBox(dir, 'library_box', {
        'key': libraryRow('https://site.test/library/0'),
      });

      await importer().run();

      expect(await SearchHistoryStore(db).recent(), ['mine', 'b', 'a']);
      final marks = await (db.select(
        db.episodeWatchOverrides,
      )..orderBy([(t) => OrderingTerm.asc(t.updatedAtMs)])).get();
      expect(marks.map((row) => row.key), ['m1', 'm2', 'mine']);
      expect(marks[1].updatedAtMs, lessThan(first));
      expect((await BookmarkStore(db).all()).map((it) => it.url), [
        'https://mine.test/',
        'https://site.test/library/0',
      ]);
    });

    test("v2's oldest stay out where a table is full, and nothing of v3's "
        'goes, a finished title neither', () async {
      final history = HistoryStore(db);
      // Older than all of v2's, and finished: the store's own prune would take
      // it first.
      await history.saveProgress(watched('https://mine.test/', at: 5));
      await history.finish('https://mine.test/', atMs: _now);
      await many(
        'episode_watch_overrides',
        19998,
        "'mine-' || i, 1, $_now + i",
      );
      await many('search_history', 48, "'mine ' || i, 'mine ' || i, $_now + i");
      await writeHiveBox(dir, 'history_box', {
        for (var i = 0; i < 1100; i++)
          'https://site.test/title/$i': historyRow(i),
      });
      await writeHiveBox(dir, 'settings_box', {
        'search_history': <String>[for (var i = 0; i < 9; i++) 'theirs $i'],
        'episode_watch_overrides_v1': jsonEncode({
          for (var i = 0; i < 9; i++) 'theirs-$i': true,
        }),
      });

      final report = await importer().run();

      expect(report.verified, isTrue);
      expect(await count('history_entries'), 1000);
      expect(await count("history_entries WHERE title_url LIKE '%mine%'"), 1);
      expect(await history.title('https://site.test/title/100'), isNull);
      expect(await history.title('https://site.test/title/101'), isNotNull);
      expect(await count('episode_watch_overrides'), 20000);
      expect(
        await count("episode_watch_overrides WHERE key LIKE 'mine%'"),
        19998,
      );
      expect(await EpisodeWatchStore(db).get('theirs-8'), isTrue);
      expect(await EpisodeWatchStore(db).get('theirs-6'), isNull);
      expect(await count('search_history'), 50);
      expect((await SearchHistoryStore(db).recent()).skip(48), [
        'theirs 0',
        'theirs 1',
      ]);
      // The bounds are the stores' own.
      expect(await history.prune(), 0);
      expect(await EpisodeWatchStore(db).prune(), 0);
    });

    test(
      'a table of v3 that is over its bound for the moment keeps it all',
      () async {
        await many(
          'history_entries (title_url, title, poster_url, content_type, '
              'position_ms, duration_ms, updated_at_ms)',
          1030,
          "'https://mine.test/' || i, 'mine', '', 'movie', 1, 2, 1000 + i",
        );
        await writeHiveBox(dir, 'history_box', {
          'https://site.test/title/1': historyRow(1),
        });

        final report = await importer().run();

        expect(await count('history_entries'), 1030);
        expect(report.steps[ImportStep.history]!.pruned, 0);
      },
    );

    test('what an earlier run brought is pruned at the end, and what v3 has '
        'written since is not', () async {
      await writeHiveBox(dir, 'history_box', {
        for (var i = 0; i < 1200; i++)
          'https://site.test/title/$i': historyRow(i),
      });
      await writeHiveBox(dir, 'library_box', {
        'key': libraryRow('https://site.test/library/0'),
      });
      await failIn(ImportStep.library);
      expect(await count('history_entries'), 1200);
      // v3's store with room for them, so that its own prune takes none.
      final history = HistoryStore(db, maxTitles: 5000);
      await history.finish('https://site.test/title/3', atMs: _now + 1);
      await history.saveProgress(
        watched('https://site.test/title/4', at: _now + 2),
      );

      final report = await importer(at: _now + 1000).run();

      expect(await count('history_entries'), 1000);
      expect(report.steps[ImportStep.history]!.pruned, 200);
      expect(await count('history_entries WHERE finished_at_ms > 0'), 1);
      expect(await history.title('https://site.test/title/4'), isNotNull);
      expect(await history.title('https://site.test/title/201'), isNull);
      expect(await history.title('https://site.test/title/202'), isNotNull);
    });

    test('a first import looks no key up, and asks no more for a thousand rows '
        'than for ten; over rows that are there it looks', () async {
      Future<List<String>> asked(int rows, {bool used = false}) async {
        final log = SelectLog();
        final database = AppDatabase(
          NativeDatabase.memory().interceptWith(log),
        );
        addTearDown(database.close);
        if (used) {
          await HistoryStore(database)
              .saveProgress(watched('https://mine.test/'));
        }
        await prefs.set(PrefKeys.v2ImportVersion, 0);
        final folder = Directory(p.join(dir.path, 'of-$rows-$used'))
          ..createSync();
        await writeHiveBox(folder, 'settings_box', {
          'episode_watch_overrides_v1': jsonEncode({
            for (var i = 0; i < rows; i++) 'mark-$i': true,
          }),
        });
        await writeHiveBox(folder, 'history_box', {
          for (var i = 0; i < rows; i++)
            'https://site.test/title/$i': historyRow(i),
        });
        await writeHiveBox(folder, 'library_box', {
          for (var i = 0; i < rows; i++)
            'key-$i': libraryRow('https://site.test/library/$i'),
        });
        await writeHiveBox(folder, 'extension_data_box', {
          for (var i = 0; i < rows; i++) 'com.a.one:key-$i': 'value',
        });
        log.statements.clear();
        final report = await V2Importer(
          db: database,
          prefs: prefs,
          secure: secure,
          copies: SecretCopies.among(prefs),
          v2Directory: folder,
        ).run();
        expect(report.verified, isTrue);
        return log.statements;
      }

      final few = await asked(10), many = await asked(900);
      expect(many, hasLength(few.length));
      expect(few.length, lessThan(60));
      final beside = await asked(900, used: true);
      expect(beside.length, greaterThan(many.length + 3));
    });
  });

  group('a sign-in', () {
    const trakt = {
      SecureKeys.traktAccessToken: 'v2-access',
      SecureKeys.traktRefreshToken: 'v2-refresh',
    };

    for (final mark in ['connected', 'ended', 'told']) {
      test('that the person made or ended in v3 is never written over: its '
          'mark says $mark', () async {
        await TrackerSyncStore(db).write('trakt', 'account', mark);
        if (mark == 'connected') {
          secure.values[SecureKeys.traktAccessToken] = 'v3-access';
        }
        final before = {...secure.values};
        await writeHiveBox(dir, 'settings_box', {
          ...trakt,
          SecureKeys.malAccessToken: 'v2-mal',
        });

        final report = await importer().run();

        expect(secure.values, {...before, SecureKeys.malAccessToken: 'v2-mal'});
        final step = report.steps[ImportStep.secrets]!;
        expect((step.written, step.skipped), (1, 2));
        expect(step.verified, isTrue);
      });
    }

    test(
      'of v3 stays also when the store that has it says nothing just then',
      () async {
        await TrackerSyncStore(db).write('trakt', 'account', 'connected');
        secure
          ..values[SecureKeys.traktAccessToken] = 'v3-access'
          ..answers = false;
        await writeHiveBox(dir, 'settings_box', trakt);

        await importer().run();

        expect(secure.values, {SecureKeys.traktAccessToken: 'v3-access'});
      },
    );

    test('of v3 stays that lies in a plain copy, and so does a sign-out that '
        'the store still owes', () async {
      await prefs.setRaw(SecureKeys.playerOsPass, 'v3-pass');
      await prefs.setRaw(SecureKeys.playerSubdlPass, '');
      secure.values[SecureKeys.playerSubdlPass] = 'gone';
      await writeHiveBox(dir, 'settings_box', {
        SecureKeys.playerOsPass: 'v2-pass',
        SecureKeys.playerSubdlPass: 'v2-other',
      });

      final report = await importer().run();

      expect(prefs.peekRaw(SecureKeys.playerOsPass), 'v3-pass');
      expect(prefs.peekRaw(SecureKeys.playerSubdlPass), '');
      expect(secure.values, {SecureKeys.playerSubdlPass: 'gone'});
      expect(report.verified, isTrue);
    });

    test('of debrid stays by its mark', () async {
      await prefs.set(PrefKeys.debridMark, 'on:premium:1');
      secure.answers = false;
      await writeHiveBox(dir, 'settings_box', {
        SecureKeys.debridProvider: 'v2-service',
        SecureKeys.debridApiKey: 'v2-code',
      });

      await importer().run();

      expect(secure.values, isEmpty);
      expect(prefs.containsRaw(SecureKeys.debridApiKey), isFalse);
    });

    test('that nobody can say anything about stays out once v3 has been in '
        'use, and the step says that it is missing', () async {
      await BookmarkStore(db).add(bookmark('https://mine.test/'));
      secure.answers = false;
      await writeHiveBox(dir, 'settings_box', trakt);

      final report = await importer().run();

      expect(secure.values, isEmpty);
      expect(
        report.steps[ImportStep.secrets]!.notes,
        contains(startsWith('sign-ins left out')),
      );
    });

    test(
      'comes when the store says that it has none, also after v3 was used',
      () async {
        await BookmarkStore(db).add(bookmark('https://mine.test/'));
        await writeHiveBox(dir, 'settings_box', trakt);

        await importer().run();

        expect(secure.values, trakt);
      },
    );

    test('that the person ended while the import waited stays out, and is not '
        'missing', () async {
      // The settings step had read the box when it failed, so the sign-ins' step
      // has a row. v3 looks for none of v2's before that row says done.
      await writeHiveBox(dir, 'settings_box', {
        ...trakt,
        'search_history': <String>['a'],
      });
      await failIn(ImportStep.settings);
      await TrackerSyncStore(db).write('trakt', 'account', 'none');

      final report = await importer().run();

      expect(secure.values, isEmpty);
      expect(report.steps[ImportStep.secrets]!.notes, [
        "sign-ins of v3 kept over v2's: 2",
      ]);
      expect((await importer().missing()).isEmpty, isTrue);
    });
  });

  group('a download', () {
    MultimediaItem film(String name) => MultimediaItem(
      title: name,
      url: 'https://site.test/$name',
      posterUrl: '',
      contentType: MultimediaContentType.movie,
    );

    Future<void> ofV3(
      String name, {
      DownloadPhase phase = DownloadPhase.done,
      DownloadFile? file,
    }) => DownloadRecordStore(db).save(
      DownloadRecord.of(
        taskId: 'v3-$name',
        item: film(name),
        createdAtMs: _now,
        phase: phase,
        file: file,
      ),
    );

    Map<String, Object?> ofV2(String name) => {
      'item': jsonDecode(jsonEncode(film(name).toJson())),
      'episode': null,
      'timestamp': 1000,
    };

    test('of a title and episode that have a row already stays out, with its '
        'title', () async {
      await ofV3('again');
      final titles = await count('download_titles');
      await writeHiveBox(dir, 'download_metadata_box', {
        'task-1': ofV2('again'),
        'task-2': ofV2('other'),
      });

      final report = await importer().run();

      expect(
        (await DownloadRecordStore(db).all()).map((it) => it.taskId),
        unorderedEquals(['v3-again', 'task-2']),
      );
      expect(await count('download_titles'), titles + 1);
      final step = report.steps[ImportStep.downloads]!;
      expect((step.verified, step.skipped), (true, 1));
    });

    test('in the folder that the person had chosen in v2 is found there, also '
        'when v3 has another one by now', () async {
      final old = p.join(dir.path, 'Card'), other = p.join(dir.path, 'Other');
      await writeHiveBox(dir, 'settings_box', {'download_directory': old});
      await writeHiveBox(dir, 'library_box', {
        'key': libraryRow('https://site.test/library/0'),
      });
      await writeHiveBox(dir, 'download_metadata_box', {
        'lost': v2BoxFilm('Lost'),
      });
      final path = p.join(old, 'Skystream', 'Lost', 'Lost.mp4');
      v2File(path);
      Future<V2DownloadFolders> folders() async => V2DownloadFolders(
        support: dir.path,
        downloads: [?prefs.peek(PrefKeys.downloadDirectory)],
        operatingSystem: 'linux',
      );
      for (final isLate in [false, true]) {
        // In the second round the settings came first, and v3 changed them.
        if (isLate) await failIn(ImportStep.library);
        await prefs.set(PrefKeys.downloadDirectory, other);
        await BookmarkStore(db).add(bookmark('https://mine.test/'));

        await importer(folders: folders).run();

        final row = (await DownloadRecordStore(db).all()).single;
        expect(row.file, DownloadFile(path), reason: 'late: $isLate');
        expect(prefs.peek(PrefKeys.downloadDirectory), other);

        await db.delete(db.importCheckpoints).go();
        await db.delete(db.downloadRecords).go();
        await db.delete(db.bookmarks).go();
        await prefs.set(PrefKeys.downloadDirectory, null);
        await prefs.set(PrefKeys.v2ImportVersion, 0);
      }
    });

    test('is found in the folder chosen in v2 also when all that was done in '
        'v3 since is to choose another', () async {
      final old = p.join(dir.path, 'Card');
      await writeHiveBox(dir, 'settings_box', {'download_directory': old});
      await writeHiveBox(dir, 'library_box', {
        'key': libraryRow('https://site.test/library/0'),
      });
      await writeHiveBox(dir, 'download_metadata_box', {
        'lost': v2BoxFilm('Lost'),
      });
      final path = p.join(old, 'Skystream', 'Lost', 'Lost.mp4');
      v2File(path);
      await failIn(ImportStep.downloads);
      await prefs.set(PrefKeys.downloadDirectory, p.join(dir.path, 'Other'));

      // The first of its reads is the one for the folder. A refusal can pass.
      final it = importer(
        reader: _Refused(dir, 1),
        folders: () async => V2DownloadFolders(
          support: dir.path,
          downloads: [?prefs.peek(PrefKeys.downloadDirectory)],
          operatingSystem: 'linux',
        ),
      );
      await it.run();

      final row = (await DownloadRecordStore(db).all()).single;
      expect(row.file, DownloadFile(path));
      expect((await it.missing()).isEmpty, isTrue);
    });
  });

  group('an extension', () {
    void folder(String name, {int version = 3, String? repository}) {
      File(p.join(dir.path, 'extensions', 'plugin', name, 'meta.json'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          jsonEncode({
            'packageName': name,
            'name': 'Of v2',
            'version': version,
            'repositoryUrl': ?repository,
          }),
        );
    }

    final one = ExtensionIds.skyStream('com.a.one');
    ExtensionPluginStore plugins() => ExtensionPluginStore(db);

    Future<void> install(
      String name,
      String url, {
      String version = '9',
    }) async {
      final id = ExtensionIds.skyStream(name);
      await ExtensionDataStore(db).replacing(
        id,
        repositoryUrl: url,
        install: () async {
          final row = await plugins().get(id);
          return ExtensionCatalogStore(db).apply(
            ExtensionCatalogWrite(
              system: ExtensionSystem.skystream,
              at: DateTime.fromMillisecondsSinceEpoch(_now, isUtc: true),
              installs: [
                ExtensionPluginInstall(
                  id: id,
                  expectedVersion: row?.installedVersion,
                  expectedRepositoryUrl: row?.repositoryUrl,
                  version: version,
                  repositoryUrl: url,
                ),
              ],
            ),
          );
        },
        isWritten: (applied) => applied.installed.contains(id),
      );
    }

    Future<void> addRepository(String url, {required int at}) =>
        ExtensionRepositoryStore(db).upsert(
          ExtensionRepository(
            system: ExtensionSystem.skystream,
            url: url,
            kind: ExtensionRepository.repositoryKind,
            state: ExtensionRepository.activeState,
            addedAt: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
          ),
        );

    test('that v3 has only listed becomes the one v2 installed, and keeps its '
        'choices', () async {
      final seen = DateTime.fromMillisecondsSinceEpoch(_now - 9, isUtc: true);
      await ExtensionPluginStore(db, clock: () => seen).markSeen([one]);
      await plugins().setEnabled(one, false);
      folder('com.a.one', repository: _repoA);
      await writeHiveBox(dir, 'settings_box', {
        'custom_base_url_com.a.one': 'https://custom.test/',
      });

      final report = await importer().run();

      final row = (await plugins().get(one))!;
      expect(row.installedVersion, '3');
      expect(row.repositoryUrl, _repoA);
      expect(row.name, 'Of v2');
      expect(row.customBaseUrl == 'https://custom.test/', isTrue);
      expect(await plugins().details(one), isNotNull);
      expect((row.enabled, row.seenAt), (false, seen));
      expect(report.steps[ImportStep.extensions]!.verified, isTrue);
    });

    test('that v3 has installed or removed stays as v3 has it', () async {
      folder('com.a.one', repository: _repoA);
      folder('com.a.two', repository: _repoA);
      await install('com.a.one', _repoB);
      await install('com.a.two', _repoB);
      await plugins().setUninstalled(ExtensionIds.skyStream('com.a.two'));

      await importer().run();

      final row = (await plugins().get(one))!;
      expect((row.installedVersion, row.repositoryUrl), ('9', _repoB));
      final removed = await plugins().get(ExtensionIds.skyStream('com.a.two'));
      expect(removed!.installedVersion, isNull);
    });

    test('of a repository that v3 added comes after it, and one that v2 had '
        'gets no settings from a stranger', () async {
      // Nobody knows where v2 had it from: its settings are for the first
      // repository that comes from v2.
      folder('com.a.one');
      await writeHiveBox(dir, 'extension_data_box', {
        'com.a.one:password': 'made-up',
      });
      await addRepository(_repoB, at: _now - 100);

      await importer(
        legacy: _Legacy({
          'extension_repo_urls': [_repoA],
        }),
      ).run();

      final repositories = await ExtensionRepositoryStore(db)
          .list(ExtensionSystem.skystream);
      expect(repositories.map((it) => it.url), [_repoB, _repoA]);
      final data = ExtensionDataStore(db);
      await install('com.a.one', _repoB);
      expect(await data.valuesOf('com.a.one'), isEmpty);
    });

    test(
      'of v2 whose repository the person added again keeps its settings',
      () async {
        folder('com.a.one');
        await writeHiveBox(dir, 'extension_data_box', {
          'com.a.one:password': 'made-up',
        });
        await addRepository(_repoA, at: _now - 100);

        await importer(
          legacy: _Legacy({
            'extension_repo_urls': [_repoA],
          }),
        ).run();

        await install('com.a.one', _repoA);
        final own = await ExtensionDataStore(db).valuesOf('com.a.one');
        expect(own.values.contains('made-up'), isTrue);
      },
    );

    test(
      "leaves the storage of one that v3 installed under v2's name for it",
      () async {
        folder('com.foo-bar', repository: _repoA);
        await install('com.foo.bar', _repoB);
        final data = ExtensionDataStore(db);
        await data.set('com_foo_bar::token', 'v3');

        await importer().run();

        expect(await data.get('com_foo_bar::token') == 'v3', isTrue);
      },
    );
  });

  // Plan 6C, 6C-R20: only a hash of its address is kept, so nothing here finds
  // it by comparing.
  group('a repository that was removed', () {
    const word = 'k3y0fmine';
    const one = 'https://one.test/$word/index.json';
    const oneSpelledAnew = 'https://ONE.test/$word/index.json/';
    const sky = ExtensionSystem.skystream;
    const cs = ExtensionSystem.cloudstream;
    ExtensionRepositoryStore repositories() => ExtensionRepositoryStore(db);

    // An import reads the preferences only where v2 left a file.
    setUp(
      () => writeHiveBox(dir, 'settings_box', {
        'search_history': <String>['a query'],
      }),
    );

    Future<void> added(String url, {bool isRemoved = false}) async {
      await repositories().upsert(
        ExtensionRepository(
          system: sky,
          url: url,
          kind: ExtensionRepository.repositoryKind,
          state: ExtensionRepository.activeState,
          addedAt: DateTime.fromMillisecondsSinceEpoch(_now - 9, isUtc: true),
        ),
      );
      if (!isRemoved) return;
      await repositories().setState(sky, url, ExtensionRepository.removedState);
    }

    Future<List<(String, String)>> rows([
      ExtensionSystem system = sky,
    ]) async => [
      for (final row in await repositories().list(system)) (row.url, row.state),
    ];

    test('in v2 comes without its address, also from what was seen '
        'there', () async {
      final report = await importer(
        legacy: _Legacy({
          'extension_repo_urls': [_repoA],
          'extension_removed_repo_urls': [one],
          'extension_seen_plugins': jsonEncode({
            one: ['com.a.seen'],
            _repoA: ['com.a.other'],
          }),
          'cloudstream_removed_repos_v1': [one],
        }),
      ).run();

      expect(report.steps[ImportStep.extensions]!.verified, isTrue);
      expect(await columnsHolding(db, word), isEmpty);
      for (final system in [sky, cs]) {
        final there = await repositories().at(system, oneSpelledAnew);
        expect(there?.state, ExtensionRepository.removedState);
      }
      final plugins = await ExtensionPluginStore(db).list(sky);
      expect(
        {for (final it in plugins) it.id.id: it.repositoryUrl},
        {'com.a.seen': removedKeyOf(one), 'com.a.other': _repoA},
      );
    });

    test('in v3 stays removed, whatever v2 says of it', () async {
      await added(_repoB);
      await added(one, isRemoved: true);

      final report = await importer(
        legacy: _Legacy({
          'extension_repo_urls': [one, oneSpelledAnew, _repoA],
          'extension_seen_plugins': jsonEncode({
            one: ['com.a.seen'],
          }),
        }),
      ).run();

      expect(report.steps[ImportStep.extensions]!.verified, isTrue);
      expect(await rows(), [
        (_repoB, ExtensionRepository.activeState),
        (removedAddressOf(one), ExtensionRepository.removedState),
        (_repoA, ExtensionRepository.activeState),
      ]);
      expect(await columnsHolding(db, word), isEmpty);
    });

    test('in v3 leaves installed what v2 had from there, and it is nobody '
        "else's", () async {
      await added(one, isRemoved: true);
      void folder(String path, Map<String, Object?> meta) =>
          File(p.join(dir.path, 'extensions', path, 'meta.json'))
            ..parent.createSync(recursive: true)
            ..writeAsStringSync(jsonEncode(meta));
      folder('plugin/com.a.one', {
        'packageName': 'com.a.one',
        'name': 'Of v2',
        'version': 3,
        'repositoryId': 'a.repo',
        'repositoryUrl': oneSpelledAnew,
      });
      folder('plugin/com.a.other', {
        'packageName': 'com.a.other',
        'name': 'Of v2',
        'version': 3,
        'repositoryUrl': _repoA,
      });

      final report = await importer(
        legacy: _Legacy({
          'extension_repo_urls': [one, _repoA],
        }),
      ).run();

      expect(report.steps[ImportStep.extensions]!.verified, isTrue);
      Future<Map<String, Object?>> installed() async => {
        for (final (row, details) in await ExtensionPluginStore(
          db,
        ).installedWithDetails(sky))
          row.id.id: (
            row.installedVersion,
            row.repositoryUrl,
            (jsonDecode(details!) as Map)['repositoryId'],
            (jsonDecode(details) as Map)['repositoryUrl'],
          ),
      };
      final stands = removedKeyOf(one);
      expect(await installed(), {
        'com.a.one': ('3', stands, 'a.repo', stands),
        'com.a.other': ('3', _repoA, null, _repoA),
      });
      expect(await columnsHolding(db, word), isEmpty);

      await added(one);
      expect(await installed(), {
        'com.a.one': ('3', one, 'a.repo', one),
        'com.a.other': ('3', _repoA, null, _repoA),
      });
    });

    test('in v2, and is there in v3, stays there', () async {
      await added(one);

      final report = await importer(
        legacy: _Legacy({
          'extension_removed_repo_urls': [oneSpelledAnew, _repoB],
          'extension_seen_plugins': jsonEncode({
            one: ['com.a.seen'],
          }),
        }),
      ).run();

      expect(report.steps[ImportStep.extensions]!.verified, isTrue);
      expect(await rows(), [
        (one, ExtensionRepository.activeState),
        (removedAddressOf(_repoB), ExtensionRepository.removedState),
      ]);
      final seen = await ExtensionPluginStore(db)
          .get(ExtensionIds.skyStream('com.a.seen'));
      expect(seen?.repositoryUrl, one);
    });

    test("isn't younger than v2's own: it is no stranger to them", () async {
      // v2 kept no time for a repository. What v3 added since dates them back.
      await added(one, isRemoved: true);
      await importer(
        legacy: _Legacy({
          'extension_repo_urls': [one, _repoA],
        }),
      ).run();
      expect(
        (await repositories().at(sky, _repoA))!.addedAt,
        DateTime.fromMillisecondsSinceEpoch(_now, isUtc: true),
      );
    });
  });
}
