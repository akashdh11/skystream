// What "Reset Data" deletes from the database (plan 6F, task 6F-8a): all of it
// or nothing, and of the trackers' rows only what waits to be sent. That each
// table has a fate, and that this is what it says, is
// test/app/storage/data_fates_test.dart's in the app.
import 'dart:convert' show utf8;

import 'package:drift/drift.dart' show TableOrViewStatements;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_data/src/db/app_database.dart';
import 'package:sky_net/sky_net.dart' show CachedResponse;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/one_device.dart' show runHere;

Future<Preferences> _settings() {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  return Preferences.open();
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.memory();
    addTearDown(db.close);
    for (final folded in ['one', 'three']) {
      await db
          .into(db.searchHistory)
          .insert(
            SearchHistoryCompanion.insert(
              folded: folded,
              query: folded,
              usedAtMs: folded.length,
            ),
          );
    }
    final trackers = TrackerSyncStore(db);
    await trackers.write(
      TrackerSyncStore.outboxService,
      TrackerSyncStore.outboxKey,
      '[]',
    );
    await trackers.write('trakt', 'account', 'connected');
  });

  test('of the trackers only what waits to be sent goes', () async {
    await clearUserData(db);
    expect(await db.searchHistory.count().getSingle(), 0);
    final rows = await db.select(db.trackerSync).get();
    expect([for (final row in rows) row.service], ['trakt']);
  });

  test('the profiles, their marks and the collections go with it, and an open '
      'profile keeps its place at the trackers', () async {
    final profiles = DriftProfileStore(
      db,
      settings: await _settings(),
      erase: (_) async {},
    );
    await profiles.make(name: 'Maya');
    await profiles.rename(Profile.firstId, 'Me');
    await db
        .into(db.collections)
        .insert(
          CollectionsCompanion.insert(
            id: 'c',
            name: 'Best',
            position: 0,
            madeAtMs: 1,
          ),
        );
    await clearPersonalData(db);
    expect(await db.collections.count().getSingle(), 0);
    expect(await profiles.list(), hasLength(2));
    expect(await db.trackerSync.count().getSingle(), 1);
    await clearUserData(db);
    expect((await profiles.list()).single.name, isNull);
    expect(await db.changeMarks.count().getSingle(), 0);
    await clearPersonalData(db, withSignIns: true);
    expect(await db.trackerSync.count().getSingle(), 0);
  });

  test('what tells of somebody\'s taste or plays goes from among the web\'s '
      'answers, which stay', () async {
    final answers = DriftHttpCacheStore(db);
    for (final key in [
      kForYouRow,
      kListedTitlesRow,
      'GET https://films.test/',
    ]) {
      await answers.write(
        key,
        CachedResponse(
          statusCode: 200,
          headers: const {},
          body: utf8.encode('{}'),
          storedAt: DateTime.utc(2026),
          expiresAt: DateTime.utc(2027),
        ),
      );
    }
    await clearPersonalData(db);
    final rows = await db.select(db.httpCacheEntries).get();
    expect([for (final row in rows) row.key], ['GET https://films.test/']);
  });

  test("the first profile's PIN stays where its sign-ins aren't gone yet, and "
      'nobody else does', () async {
    final profiles = DriftProfileStore(
      db,
      settings: await _settings(),
      erase: (_) async {},
      runInWorker: runHere,
    );
    await profiles.make(name: 'Maya');
    await profiles.setPin(Profile.firstId, '1234');
    await clearUserData(db, keepsLock: true);
    expect((await profiles.list()).single.hasPin, isTrue);
    expect(await db.searchHistory.count().getSingle(), 0);
  });

  test(
    'one table that refuses, as on a full disk, leaves everything',
    () async {
      await db.customStatement(
        'CREATE TRIGGER full BEFORE DELETE ON tracker_sync '
        "BEGIN SELECT RAISE(ABORT, 'full'); END",
      );
      await expectLater(clearUserData(db), throwsA(isA<DataStoreException>()));
      expect(await db.searchHistory.count().getSingle(), 2);
      expect(await db.trackerSync.count().getSingle(), 2);

      await db.customStatement('DROP TRIGGER full');
      await clearUserData(db);
      expect(await db.searchHistory.count().getSingle(), 0);
    },
  );
}
