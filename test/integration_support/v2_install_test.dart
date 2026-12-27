// writeV2Install (plan 3D, Task 3D-9: integration_test/support/v2_install.dart)
// on the host: released v2's install, written through v2's own
// StorageService and its legacy SharedPreferences, which the upgrade suite,
// integration_test/home/home_upgrade_test.dart, starts the app on (Ruling
// 3D-21), read back by the real importer as test/data/v2_import_e2e_test.dart
// runs it, its database in a folder of its own (1I Ruling 13).
//
// Nothing here reaches a real folder or store. path_provider answers a
// temporary folder, as the v2 fixtures point it (V2Fixture.mockPathProvider),
// and the test first proves that its call with no answer set fails, rather
// than giving a real folder. v2's legacy SharedPreferences, the new
// preferences and the secure store are in memory. The helper closes Hive
// before it returns, which the test checks by the boxes' lock files, and Hive
// is closed again after the test, so no box of it stays open for another.
@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart' show Hive;
import 'package:path_provider/path_provider.dart'
    show getApplicationSupportDirectory;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        BookmarkStore,
        FlutterSecureStore,
        PrefKeys,
        Preferences,
        SecretCopies,
        V2Importer,
        kDatabaseFileName;
import 'package:skystream/common/data/legacy_prefs_source.dart'
    show AppLegacyPrefsSource;

import '../../integration_test/support/v2_install.dart';
import '../data/v2_fixtures.dart' show V2Fixture;

void main() {
  test("writeV2Install writes v2's boxes and its note as v2 did, and the "
      'importer reads them back', () async {
    // With no answer set, path_provider's call fails: a test that missed its
    // mock writes nothing to a real folder.
    TestWidgetsFlutterBinding.ensureInitialized();
    await expectLater(
      getApplicationSupportDirectory(),
      throwsA(isA<MissingPluginException>()),
    );

    final support = Directory.systemTemp.createTempSync('v2_install_');
    final dbFolder = Directory.systemTemp.createTempSync('v2_install_db_');
    addTearDown(() async {
      await Hive.close();
      for (final folder in [support, dbFolder]) {
        if (folder.existsSync()) folder.deleteSync(recursive: true);
      }
    });
    V2Fixture.mockPathProvider(support);
    SharedPreferences.setMockInitialValues({});

    final wrote = await writeV2Install();
    expect(wrote.note, 'cs3:0123456789/SamplePlugin/Sample Provider');
    // Hive closed again before the helper returns: no box's lock file is
    // left for the importer. The tear-down's own close would hide a helper
    // that left the boxes open (Ruling 3D-40, M1).
    expect(
      [
        for (final file in support.listSync())
          if (file.path.endsWith('.lock')) file.uri.pathSegments.last,
      ],
      isEmpty,
      reason: "the boxes' lock files: Hive left open",
    );

    // The importer, as the e2e test runs it, but through the app's own
    // source of v2's legacy keys.
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final prefs = await Preferences.open();
    final db = AppDatabase.open(File('${dbFolder.path}/$kDatabaseFileName'));
    addTearDown(db.close);
    final report = await V2Importer(
      db: db,
      prefs: prefs,
      copies: SecretCopies.among(prefs),
      secure: FlutterSecureStore(),
      v2Directory: support,
      legacyPrefs: const AppLegacyPrefsSource(),
    ).run();
    expect(report.verified, isTrue);

    // The four titles: the provider's film, its sub-provider's series, the
    // add-on's film and v2's AniList anime.
    final titles = {
      for (final row in await db.select(db.historyEntries).get())
        row.titleUrl: row,
    };
    expect(wrote.titles, hasLength(4));
    expect(titles.keys, unorderedEquals(wrote.titles));
    expect(wrote.titles.skip(2), ['tt0000003', 'anilist:21']);
    expect(
      [
        for (final key in wrote.titles)
          (
            titles[key]!.contentType,
            titles[key]!.provider,
            titles[key]!.source,
            titles[key]!.addonUrl,
          ),
      ],
      [
        ('movie', 'sample.provider.alpha', null, null),
        ('series', 'sample.provider.alpha::sub1', null, null),
        (
          'movie',
          'Sample Add-on',
          'addon',
          'https://addon.invalid/manifest.json',
        ),
        ('anime', 'Unknown', 'anilist', null),
      ],
    );

    // The series' two episodes.
    final episodes = await db.select(db.episodeProgress).get();
    expect(wrote.episodes, hasLength(2));
    expect(
      episodes.map((row) => row.episodeUrl),
      unorderedEquals(wrote.episodes),
    );
    expect(episodes.map((row) => row.titleUrl), everyElement(wrote.titles[1]));

    // The three bookmarks, made from no address: v2 kept none.
    final bookmarks = await BookmarkStore(db).all();
    expect(wrote.bookmarks, hasLength(3));
    expect(bookmarks.map((b) => b.url), unorderedEquals(wrote.bookmarks));
    expect(bookmarks.map((b) => b.madeFrom), everyElement(isNull));

    // The choice as v2 left it, cleared to its `'__NONE__'`, and the note
    // that names the CloudStream provider it cleared.
    expect(prefs.peek(PrefKeys.activeProviderId), '__NONE__');
    expect(prefs.peek(PrefKeys.cloudStreamHomeProvider), wrote.note);
  });
}
