/// What somebody has who tried an early 3.0, after the update to the version
/// with profiles (batch 1, part 0): the file it left is at schema 5, with the
/// library of years, and the app's own stores find every single thing of it, and
/// the tracker's sign-in, without anybody being asked who they are. How a step
/// that breaks off goes on is in sky_data's app_database_test.
library;

import 'dart:io';

import 'package:drift/drift.dart' show TableOrViewStatements, Variable;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/tracking/tracker.dart'
    show Tracker, TrackerAccount;
import 'package:skystream/common/tracking/tracker_marks.dart';
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionProvider;

import '../../../integration_test/support/library_seed.dart';
import '../../../packages/sky_data/test/drift/app_database/generated/schema_v5.dart'
    show DatabaseAtV5;
import '../../app/support/test_preferences.dart';
import '../../support/memory_secure_store.dart';

const _show = 'https://films.invalid/show/0';

void main() {
  late Directory dir;
  final now = DateTime.now().millisecondsSinceEpoch;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('early_three_');
    addTearDown(() => dir.deleteSync(recursive: true));
  });

  /// Everything that the stores say there is.
  Future<Map<String, Object?>> everything(
    AppDatabase db, {
    required HistoryStore history,
    required EpisodeWatchStore marks,
    required BookmarkStore bookmarks,
    required DownloadRecordStore downloads,
    required SearchHistoryStore searches,
    required TrackerSyncStore trackers,
  }) async => {
    'history': [
      // What was watched to its end too.
      for (final row in await db.select(db.historyEntries).get()) row.toJson(),
    ],
    'to go on with': [
      for (final entry in await history.recent(limit: 5000))
        (entry.titleUrl, entry.title, entry.positionMs, entry.updatedAtMs),
    ],
    'the last played': await history.title(_show),
    'episodes': await history.episodesOf(_show),
    'marks': {
      for (final MapEntry(:key, :value) in (await marks.marksOf([
        for (var i = 0; i < 40; i++) 'key$i',
      ])).entries)
        key: value,
    },
    'bookmarks': await bookmarks.all(),
    'downloads': [
      for (final record in await downloads.all())
        (
          record.taskId,
          record.phase,
          record.problem,
          record.file?.path,
          record.totalBytes,
          record.receivedBytes,
          record.sideFiles.length,
        ),
    ],
    'searches': await searches.recent(),
    'tracker': await trackers.read('trakt', 'last_sync'),
  };

  /// The file as an early 3.0 leaves it: written by the stores, then put row by
  /// row into a file that is made as version 5 was. Gives what the stores said.
  Future<Map<String, Object?>> leaveEarlyFile(File file) async {
    final db = AppDatabase(NativeDatabase.memory());
    final history = HistoryStore(db);
    final marks = EpisodeWatchStore(db);
    final bookmarks = BookmarkStore(db);
    final downloads = DownloadRecordStore(db);
    final searches = SearchHistoryStore(db);
    final trackers = TrackerSyncStore(db);
    await LibrarySeed.plant(
      downloads: downloads,
      bookmarks: bookmarks,
      history: history,
      folder: Directory(p.join(dir.path, 'films'))..createSync(),
      nowMs: now,
    );
    for (var i = 1; i <= 12; i++) {
      await history.saveProgress(
        HistoryEntry(
          titleUrl: _show,
          title: LibrarySeed.playableShow,
          posterUrl: '',
          contentType: 'series',
          season: 1,
          episode: i,
          lastEpisodeUrl: '$_show/episode/$i',
          positionMs: i * 60000,
          durationMs: 2400000,
          updatedAtMs: now + i,
        ),
        episode: EpisodeProgressEntry(
          episodeUrl: '$_show/episode/$i',
          titleUrl: _show,
          season: 1,
          episode: i,
          positionMs: i * 60000,
          durationMs: 2400000,
          updatedAtMs: now + i,
        ),
      );
    }
    await marks.putAll({for (var i = 0; i < 40; i++) 'key$i': i.isEven});
    await searches.add('glass');
    await searches.add('harbor');
    await trackers.write('trakt', 'last_sync', '$now');
    await TrackerMarks(
      trackers,
      Tracker.trakt,
    ).setAccount(TrackerMark.connected);

    final early = DatabaseAtV5(NativeDatabase(file));
    for (final table in early.allTables) {
      final name = table.actualTableName;
      // Only what version 5 knew.
      final columns = [for (final column in table.$columns) column.name];
      final rows = await db
          .customSelect('SELECT ${columns.join(', ')} FROM "$name"')
          .get();
      for (final row in rows) {
        await early.customInsert(
          'INSERT INTO "$name" (${columns.join(', ')}) '
          'VALUES (${List.filled(columns.length, '?').join(', ')})',
          variables: [for (final column in columns) Variable(row.data[column])],
        );
      }
    }
    expect(
      (await early.customSelect('PRAGMA user_version').getSingle()).data.values,
      [5],
    );
    await early.close();
    final all = await everything(
      db,
      history: history,
      marks: marks,
      bookmarks: bookmarks,
      downloads: downloads,
      searches: searches,
      trackers: trackers,
    );
    await db.close();
    return all;
  }

  test('nothing of an early 3.0 is missing after the update, a tracker\'s '
      'sign-in neither, and nobody is asked who they are', () async {
    final file = File(p.join(dir.path, ProfileNames.file(Profile.firstId)));
    final before = await leaveEarlyFile(file);
    const size = LibrarySize.usual;
    expect(before['history'], hasLength(size.history + 1));
    expect(before['episodes'], hasLength(12));
    expect(before['marks'], hasLength(40));
    expect(before['bookmarks'], hasLength(size.bookmarks));
    expect(before['downloads'], hasLength(size.downloads));

    final secrets = MemorySecureStore();
    await secrets.write(SecureKeys.traktAccessToken, 'made-up');
    final closes = DatabaseCloses();
    final settings = await testPreferences();
    // Opened twice: the update, and the start after it.
    for (var start = 1; start <= 2; start++) {
      final app = ProviderContainer(
        overrides: [
          appSupportDirectoryProvider.overrideWithValue(dir),
          devicePreferencesProvider.overrideWithValue(settings),
          preferencesProvider.overrideWith(
            (ref) => settings.of(ref.watch(openProfileIdProvider)),
          ),
          databaseClosesProvider.overrideWithValue(closes),
          platformSecureStoreProvider.overrideWithValue(secrets),
          deviceFactsProvider.overrideWithValue(
            const DeviceFacts(
              isTv: false,
              isDesktopOs: false,
              osLowRamFlag: false,
              is32BitUserland: false,
              totalRamMb: 4096,
            ),
          ),
        ],
      );
      expect(app.read(openProfileIdProvider), Profile.firstId);
      await app.read(dataReadyProvider.future);
      final shared = app.read(appDatabaseProvider);
      expect(
        (await shared.customSelect('PRAGMA user_version').getSingle())
            .data
            .values,
        [shared.schemaVersion],
      );
      final after = await everything(
        shared,
        history: app.read(historyStoreProvider),
        marks: app.read(episodeWatchStoreProvider),
        bookmarks: app.read(bookmarkStoreProvider),
        downloads: app.read(downloadRecordStoreProvider),
        searches: app.read(searchHistoryStoreProvider),
        trackers: app.read(trackerSyncStoreProvider),
      );
      for (final MapEntry(key: what, :value) in before.entries) {
        expect(after[what], value, reason: '$what, start $start');
      }
      expect(
        await app.read(trackerSessionProvider(Tracker.trakt)).look(),
        TrackerAccount.connected,
      );
      expect(
        await app.read(secureStoreProvider).read(SecureKeys.traktAccessToken),
        'made-up',
      );
      // One person, and no further file.
      expect(await shared.profiles.count().getSingle(), lessThanOrEqualTo(1));
      expect(
        [
          for (final entity in dir.listSync())
            if (entity.path.endsWith('.db')) p.basename(entity.path),
        ],
        [p.basename(file.path)],
      );
      app.dispose();
      await closes.settle(const Duration(seconds: 10));
    }
  });
}
