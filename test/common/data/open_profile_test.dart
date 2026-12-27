/// Another profile than the first is open (batch 1, part 0), over real database
/// files: what is a person's is written and read in their own file and under
/// their own names, all the rest where it always was, and before somebody has
/// said who they are nothing of a person's is looked at.
library;

import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart'
    show TableOrViewStatements, driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/profiles/profiles.dart';
import 'package:skystream/common/tracking/tracker.dart' show Tracker;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionProvider, trackerSessionsProvider;

import '../../app/support/test_preferences.dart';

/// The tables that are a person's.
const _personal = {
  'bookmarks',
  'collections',
  'collection_titles',
  'history_entries',
  'episode_progress',
  'episode_watch_overrides',
  'search_history',
  'tracker_sync',
};

/// A secure store that notes which names it was asked for.
final class _Secrets implements SecureStore {
  final Map<String, String> values = {};
  final Set<String> asked = {};

  @override
  Future<String?> read(String key) async {
    asked.add(key);
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

void main() {
  late Directory dir;
  late Preferences settings;
  late DatabaseCloses closes;
  late _Secrets secrets;

  final warned = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);
  tearDownAll(
    () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = warned,
  );

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('open_profile_');
    addTearDown(() => dir.deleteSync(recursive: true));
    SharedPreferences.setMockInitialValues({});
    settings = await testPreferences();
    closes = DatabaseCloses();
    secrets = _Secrets();
  });

  /// One root of the app over the test's folder.
  ProviderContainer root({bool isTv = false}) {
    final container = ProviderContainer(
      overrides: [
        appSupportDirectoryProvider.overrideWithValue(dir),
        devicePreferencesProvider.overrideWithValue(settings),
        preferencesProvider.overrideWith(
          (ref) => settings.of(ref.watch(openProfileIdProvider)),
        ),
        databaseClosesProvider.overrideWithValue(closes),
        platformSecureStoreProvider.overrideWithValue(secrets),
        deviceFactsProvider.overrideWithValue(
          DeviceFacts(
            isTv: isTv,
            isDesktopOs: false,
            osLowRamFlag: false,
            is32BitUserland: false,
            totalRamMb: 4096,
          ),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await closes.settle(const Duration(seconds: 10));
    });
    return container;
  }

  Future<void> leave(ProviderContainer container) async {
    container.dispose();
    await closes.settle(const Duration(seconds: 10));
  }

  Future<void> bookmark(BookmarkStore store, String url) => store.add(
    Bookmark(
      url: url,
      title: url,
      posterUrl: '',
      contentType: 'movie',
      addedAtMs: 1,
    ),
  );

  /// Has a second profile made, with which the next root begins, and a film in
  /// the first one's bookmarks. It has no file yet.
  Future<String> maya() async {
    final first = root();
    await first.read(dataReadyProvider.future);
    await bookmark(first.read(bookmarkStoreProvider), 'mine');
    final made = await first.read(profileStoreProvider).make(name: 'Maya');
    await leave(first);
    await settings.set(PrefKeys.openProfile, made.id);
    return made.id;
  }

  List<String> databases() => [
    for (final entity in dir.listSync())
      if (entity.path.endsWith('.db')) p.basename(entity.path),
  ]..sort();

  /// The tables of [db] that have a row.
  Future<Set<String>> filled(AppDatabase db) async => {
    for (final table in db.allTables)
      if (await table.count().getSingle() > 0) table.actualTableName,
  };

  test('while nobody looks at the list of profiles, a new one is noted for the '
      'next start, and the database closes', () async {
    final app = root();
    await app.read(dataReadyProvider.future);
    await app.read(profileStoreProvider).make(name: 'Maya');
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (settings.peek(PrefKeys.openProfile) == null &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(settings.peek(PrefKeys.openProfile), Profile.firstId);
    await app
        .read(appDatabaseProvider)
        .close()
        .timeout(const Duration(seconds: 10));
  });

  test('with one profile there is one file and one database', () async {
    final only = root();
    await only.read(dataReadyProvider.future);
    await bookmark(only.read(bookmarkStoreProvider), 'mine');
    only.read(portableRecordsProvider);
    expect(
      only.read(profileDatabaseProvider),
      same(only.read(appDatabaseProvider)),
    );
    expect(only.read(preferencesProvider), same(settings));
    expect(databases(), [kDatabaseFileName]);
    expect(settings.names, isNot(contains(PrefKeys.openProfile.name)));
  });

  test('what the last run has left of a profile goes at the start', () async {
    final gone = '1' * 32;
    final name = ProfileNames.own(gone, SecureKeys.traktAccessToken);
    secrets.values[name] = 'made-up';
    await settings.set(PrefKeys.profilesToErase, [gone]);
    final app = root();
    await app.read(dataReadyProvider.future);
    // Nobody waits for it, so this looks until it is done.
    for (var i = 0; i < 200 && settings.profilesToErase.isNotEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    expect(secrets.values, isEmpty);
    expect(settings.names, isNot(contains(PrefKeys.profilesToErase.name)));
  });

  test("what a person gathers goes into their file, and everybody's into the "
      'shared one', () async {
    final id = await maya();
    final hers = root();
    await hers.read(dataReadyProvider.future);
    expect(databases(), {kDatabaseFileName, ProfileNames.file(id)});
    expect(await hers.read(bookmarkStoreProvider).all(), isEmpty);

    await bookmark(hers.read(bookmarkStoreProvider), 'hers');
    await hers
        .read(historyStoreProvider)
        .saveProgress(
          HistoryEntry(
            titleUrl: 'film',
            title: 'Film',
            posterUrl: '',
            contentType: 'movie',
            positionMs: 60000,
            durationMs: 600000,
            updatedAtMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    await hers.read(searchHistoryStoreProvider).add('one');
    await hers.read(trackerSyncStoreProvider).write('trakt', 'account', 'x');
    await hers
        .read(extensionDataStoreProvider)
        .setOwned('a/b', '1', owner: 'a/b');

    final own = await filled(hers.read(profileDatabaseProvider));
    final shared = await filled(hers.read(appDatabaseProvider));
    expect(own, {
      'bookmarks',
      'history_entries',
      'search_history',
      'tracker_sync',
      'change_marks',
    });
    expect(own.difference(_personal), {'change_marks'});
    // The film that the first one had, and nothing else of anybody's.
    expect(shared.intersection(_personal), {'bookmarks'});
    expect(shared, contains('extension_data'));
    expect(
      [
        for (final each in await ProfileData.over(
          hers.read(appDatabaseProvider),
        ).bookmarks.all())
          each.url,
      ],
      ['mine'],
    );
  });

  test('her settings and sign-ins have names of their own', () async {
    final id = await maya();
    secrets.values.addAll({
      for (final name in SecureKeys.personal) name: 'made-up',
    });
    final hers = root();
    await hers.read(dataReadyProvider.future);
    await hers
        .read(preferencesProvider)
        .set(PrefKeys.playerAudioLanguage, 'hi');
    await hers.read(preferencesProvider).set(PrefKeys.themeMode, 'dark');
    expect(settings.names, {
      ProfileNames.own(id, PrefKeys.playerAudioLanguage.name),
      PrefKeys.themeMode.name,
      PrefKeys.openProfile.name,
      PrefKeys.v2ImportVersion.name,
    });

    // The first one's sign-ins are there, and nobody of hers.
    expect(await hers.read(trackerSessionsProvider).isAnybodySignedIn(), false);
    final before = {...secrets.values};
    await hers
        .read(trackerSessionProvider(Tracker.trakt))
        .connected(const TrackerTokens(access: 'hers'));
    expect(await hers.read(trackerSessionsProvider).isAnybodySignedIn(), true);
    expect(secrets.values, {
      ...before,
      ProfileNames.own(id, SecureKeys.traktAccessToken): 'hers',
    });
    expect(secrets.asked.difference(SecureKeys.ofProfile(id)), isEmpty);
  });

  test('on a TV nothing of anybody is read before they have said who they are, '
      "and everybody's can be", () async {
    final id = await maya();
    final asking = root(isTv: true);
    final ready = asking.read(dataReadyProvider.future);
    var isReady = false;
    unawaited(ready.then((_) => isReady = true));
    await asking.read(sharedDataReadyProvider).future;
    expect(isReady, isFalse);
    expect(asking.read(profilesProvider).value, isA<ProfileAsked>());
    expect(asking.read(extensionDataStoreProvider).isWarm, isTrue);
    expect(databases(), [kDatabaseFileName]);
    expect(asking.read(bookmarkStoreProvider).isWarm, isFalse);

    await asking.read(profilesProvider.notifier).open(id);
    await ready;
    expect(asking.read(bookmarkStoreProvider).isWarm, isTrue);
    expect(databases(), contains(ProfileNames.file(id)));
  });

  test(
    'one that is deleted takes her file, settings and sign-ins with her, and '
    "nothing of the others'",
    () async {
      final id = await maya();
      final first = root();
      await settings.set(PrefKeys.openProfile, Profile.firstId);
      await first.read(dataReadyProvider.future);
      await first
          .read(profileFilesProvider)
          .on(id, (data) => bookmark(data.bookmarks, 'hers'));
      await settings.of(id).set(PrefKeys.playerAudioLanguage, 'hi');
      await settings.set(PrefKeys.playerAudioLanguage, 'en');
      final name = ProfileNames.own(id, SecureKeys.traktAccessToken);
      secrets.values
        ..[name] = 'made-up'
        ..[SecureKeys.traktAccessToken] = 'made-up';
      expect(databases(), hasLength(2));

      await first.read(profilesProvider.notifier).remove(id);
      expect(databases(), [kDatabaseFileName]);
      expect(secrets.values.keys, [SecureKeys.traktAccessToken]);
      expect(settings.names.where((name) => name.contains(id)), isEmpty);
      expect(settings.peek(PrefKeys.playerAudioLanguage), 'en');
      expect(
        (await first.read(profileStoreProvider).list()).single.id,
        Profile.firstId,
      );
    },
  );

  test('a backup made while she is there holds what is everybody\'s', () async {
    final id = await maya();
    final hers = root();
    await hers.read(dataReadyProvider.future);
    await bookmark(hers.read(bookmarkStoreProvider), 'hers');
    final page = await hers
        .read(portableRecordsProvider)
        .read(scope: PortableScope.openFile, now: DateTime.now(), most: 1000);
    expect(page.isLast, isTrue);
    expect(
      {
        for (final record in page.records)
          if (record.kind == PortableKind.bookmark) record.profile,
      },
      {Profile.firstId, id},
    );
  });
}
