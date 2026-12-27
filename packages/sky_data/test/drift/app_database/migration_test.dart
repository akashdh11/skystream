// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:sky_data/src/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'generated/schema.dart';

import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;
import 'generated/schema_v4.dart' as v4;
import 'generated/schema_v5.dart' as v5;
import 'generated/schema_v6.dart' as v6;
import 'generated/schema_v7.dart' as v7;

void main() {
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      group('from $fromVersion', () {
        for (final toVersion in versions.skip(i + 1)) {
          test('to $toVersion', () async {
            final schema = await verifier.schemaAt(fromVersion);
            final db = AppDatabase(schema.newConnection());
            await verifier.migrateAndValidate(
              db,
              toVersion,
              // By default the check ignores a table, an index or a trigger
              // that the code has and the snapshot lacks.
              options: const ValidationOptions(validateDropped: true),
            );
            await db.close();
          });
        }
      });
    }
  });

  // The following template shows how to write tests ensuring your migrations
  // preserve existing data.
  // Testing this can be useful for migrations that change existing columns
  // (e.g. by alterating their type or constraints). Migrations that only add
  // tables or columns typically don't need these advanced tests. For more
  // information, see https://drift.simonbinder.eu/migrations/tests/#verifying-data-integrity
  // The generated template ships with empty lists (a TODO). Only the three
  // extension tables, whose columns version 2 adds, carry rows here: a row
  // each, which must come through with the new columns at their defaults.
  test('migration from v1 to v2 does not corrupt data', () async {
    // Add data to insert into the old database, and the expected rows after the
    // migration.
    final oldHistoryEntriesData = <v1.HistoryEntriesData>[];
    final expectedNewHistoryEntriesData = <v2.HistoryEntriesData>[];

    final oldEpisodeProgressData = <v1.EpisodeProgressData>[];
    final expectedNewEpisodeProgressData = <v2.EpisodeProgressData>[];

    final oldEpisodeWatchOverridesData = <v1.EpisodeWatchOverridesData>[];
    final expectedNewEpisodeWatchOverridesData =
        <v2.EpisodeWatchOverridesData>[];

    final oldBookmarksData = <v1.BookmarksData>[];
    final expectedNewBookmarksData = <v2.BookmarksData>[];

    final oldDownloadTitlesData = <v1.DownloadTitlesData>[];
    final expectedNewDownloadTitlesData = <v2.DownloadTitlesData>[];

    final oldDownloadRecordsData = <v1.DownloadRecordsData>[];
    final expectedNewDownloadRecordsData = <v2.DownloadRecordsData>[];

    final oldSearchHistoryData = <v1.SearchHistoryData>[];
    final expectedNewSearchHistoryData = <v2.SearchHistoryData>[];

    final oldTrackerSyncData = <v1.TrackerSyncData>[];
    final expectedNewTrackerSyncData = <v2.TrackerSyncData>[];

    final oldExtensionDataData = <v1.ExtensionDataData>[];
    final expectedNewExtensionDataData = <v2.ExtensionDataData>[];

    final oldExtensionRepositoriesData = <v1.ExtensionRepositoriesData>[
      const v1.ExtensionRepositoriesData(
        system: 'skystream',
        url: 'https://repo.example.test/skystream/repo.json',
        kind: 'repository',
        state: 'active',
        name: 'Example repository',
        addedAtMs: 1700000000000,
        lastCheckedAtMs: 1700000060000,
        etag: '"v1"',
      ),
    ];
    final expectedNewExtensionRepositoriesData = <v2.ExtensionRepositoriesData>[
      const v2.ExtensionRepositoriesData(
        system: 'skystream',
        url: 'https://repo.example.test/skystream/repo.json',
        kind: 'repository',
        state: 'active',
        name: 'Example repository',
        addedAtMs: 1700000000000,
        lastCheckedAtMs: 1700000060000,
        etag: '"v1"',
        position: 0,
        enabled: 1,
      ),
    ];

    final oldExtensionPluginsData = <v1.ExtensionPluginsData>[
      const v1.ExtensionPluginsData(
        system: 'cloudstream',
        packageName: 'com.example.plugin',
        installedVersion: '4',
        enabled: 0,
        pinned: 1,
        seenAtMs: 1700000000000,
      ),
    ];
    final expectedNewExtensionPluginsData = <v2.ExtensionPluginsData>[
      const v2.ExtensionPluginsData(
        system: 'cloudstream',
        packageName: 'com.example.plugin',
        installedVersion: '4',
        enabled: 0,
        pinned: 1,
        seenAtMs: 1700000000000,
      ),
    ];

    final oldExtensionFailuresData = <v1.ExtensionFailuresData>[
      const v1.ExtensionFailuresData(
        system: 'nuvio',
        packageName: 'scraper',
        kind: 'load',
        message: 'It did not load.',
        failedAtMs: 1700000000000,
        attempts: 2,
      ),
    ];
    final expectedNewExtensionFailuresData = <v2.ExtensionFailuresData>[
      const v2.ExtensionFailuresData(
        system: 'nuvio',
        packageName: 'scraper',
        kind: 'load',
        message: 'It did not load.',
        failedAtMs: 1700000000000,
        attempts: 2,
      ),
    ];

    final oldHttpCacheEntriesData = <v1.HttpCacheEntriesData>[];
    final expectedNewHttpCacheEntriesData = <v2.HttpCacheEntriesData>[];

    final oldImportCheckpointsData = <v1.ImportCheckpointsData>[];
    final expectedNewImportCheckpointsData = <v2.ImportCheckpointsData>[];

    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 2,
      createOld: v1.DatabaseAtV1.new,
      createNew: v2.DatabaseAtV2.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.historyEntries, oldHistoryEntriesData);
        batch.insertAll(oldDb.episodeProgress, oldEpisodeProgressData);
        batch.insertAll(
          oldDb.episodeWatchOverrides,
          oldEpisodeWatchOverridesData,
        );
        batch.insertAll(oldDb.bookmarks, oldBookmarksData);
        batch.insertAll(oldDb.downloadTitles, oldDownloadTitlesData);
        batch.insertAll(oldDb.downloadRecords, oldDownloadRecordsData);
        batch.insertAll(oldDb.searchHistory, oldSearchHistoryData);
        batch.insertAll(oldDb.trackerSync, oldTrackerSyncData);
        batch.insertAll(oldDb.extensionData, oldExtensionDataData);
        batch.insertAll(
          oldDb.extensionRepositories,
          oldExtensionRepositoriesData,
        );
        batch.insertAll(oldDb.extensionPlugins, oldExtensionPluginsData);
        batch.insertAll(oldDb.extensionFailures, oldExtensionFailuresData);
        batch.insertAll(oldDb.httpCacheEntries, oldHttpCacheEntriesData);
        batch.insertAll(oldDb.importCheckpoints, oldImportCheckpointsData);
      },
      validateItems: (newDb) async {
        expect(
          expectedNewHistoryEntriesData,
          await newDb.select(newDb.historyEntries).get(),
        );
        expect(
          expectedNewEpisodeProgressData,
          await newDb.select(newDb.episodeProgress).get(),
        );
        expect(
          expectedNewEpisodeWatchOverridesData,
          await newDb.select(newDb.episodeWatchOverrides).get(),
        );
        expect(
          expectedNewBookmarksData,
          await newDb.select(newDb.bookmarks).get(),
        );
        expect(
          expectedNewDownloadTitlesData,
          await newDb.select(newDb.downloadTitles).get(),
        );
        expect(
          expectedNewDownloadRecordsData,
          await newDb.select(newDb.downloadRecords).get(),
        );
        expect(
          expectedNewSearchHistoryData,
          await newDb.select(newDb.searchHistory).get(),
        );
        expect(
          expectedNewTrackerSyncData,
          await newDb.select(newDb.trackerSync).get(),
        );
        expect(
          expectedNewExtensionDataData,
          await newDb.select(newDb.extensionData).get(),
        );
        expect(
          expectedNewExtensionRepositoriesData,
          await newDb.select(newDb.extensionRepositories).get(),
        );
        expect(
          expectedNewExtensionPluginsData,
          await newDb.select(newDb.extensionPlugins).get(),
        );
        expect(
          expectedNewExtensionFailuresData,
          await newDb.select(newDb.extensionFailures).get(),
        );
        expect(
          expectedNewHttpCacheEntriesData,
          await newDb.select(newDb.httpCacheEntries).get(),
        );
        expect(
          expectedNewImportCheckpointsData,
          await newDb.select(newDb.importCheckpoints).get(),
        );
      },
    );
  });

  // Version 3 (plan 3D, Rulings 3D-2 and 3D-3) makes a table, adds a column
  // and makes an index, and rewrites no row: what a file held at version 2
  // comes through whole, every bookmark made from no address, and no snapshot
  // is there.
  test('migration from v2 to v3 keeps every row, and each bookmark has no '
      'madeFrom', () async {
    final oldHistoryEntriesData = <v2.HistoryEntriesData>[
      const v2.HistoryEntriesData(
        titleUrl: 'https://site.test/show',
        title: 'A Show',
        posterUrl: 'https://img.test/show.jpg',
        bannerUrl: 'https://img.test/show-banner.jpg',
        description: 'A show with every field set.',
        contentType: 'series',
        provider: 'Provider',
        tmdbId: 4242,
        imdbId: 'tt0004242',
        source: 'addon',
        addonUrl: 'https://addon.test/manifest.json',
        addonType: 'series',
        positionMs: 61000,
        durationMs: 1800000,
        lastStreamUrl: 'https://stream.test/show/e2.m3u8',
        lastEpisodeUrl: 'https://site.test/show/e2',
        season: 1,
        episode: 2,
        episodeTitle: 'The Second',
        episodePosterUrl: 'https://img.test/show-e2.jpg',
        updatedAtMs: 1700000000000,
      ),
    ];
    final expectedNewHistoryEntriesData = <v3.HistoryEntriesData>[
      const v3.HistoryEntriesData(
        titleUrl: 'https://site.test/show',
        title: 'A Show',
        posterUrl: 'https://img.test/show.jpg',
        bannerUrl: 'https://img.test/show-banner.jpg',
        description: 'A show with every field set.',
        contentType: 'series',
        provider: 'Provider',
        tmdbId: 4242,
        imdbId: 'tt0004242',
        source: 'addon',
        addonUrl: 'https://addon.test/manifest.json',
        addonType: 'series',
        positionMs: 61000,
        durationMs: 1800000,
        lastStreamUrl: 'https://stream.test/show/e2.m3u8',
        lastEpisodeUrl: 'https://site.test/show/e2',
        season: 1,
        episode: 2,
        episodeTitle: 'The Second',
        episodePosterUrl: 'https://img.test/show-e2.jpg',
        updatedAtMs: 1700000000000,
      ),
    ];

    final oldEpisodeProgressData = <v2.EpisodeProgressData>[
      const v2.EpisodeProgressData(
        episodeUrl: 'https://site.test/show/e2',
        titleUrl: 'https://site.test/show',
        season: 1,
        episode: 2,
        episodeTitle: 'The Second',
        episodePosterUrl: 'https://img.test/show-e2.jpg',
        lastStreamUrl: 'https://stream.test/show/e2.m3u8',
        positionMs: 61000,
        durationMs: 1800000,
        updatedAtMs: 1700000000000,
      ),
    ];
    final expectedNewEpisodeProgressData = <v3.EpisodeProgressData>[
      const v3.EpisodeProgressData(
        episodeUrl: 'https://site.test/show/e2',
        titleUrl: 'https://site.test/show',
        season: 1,
        episode: 2,
        episodeTitle: 'The Second',
        episodePosterUrl: 'https://img.test/show-e2.jpg',
        lastStreamUrl: 'https://stream.test/show/e2.m3u8',
        positionMs: 61000,
        durationMs: 1800000,
        updatedAtMs: 1700000000000,
      ),
    ];

    // One with a banner, a description and a provider, one with none.
    final oldBookmarksData = <v2.BookmarksData>[
      const v2.BookmarksData(
        url: 'https://site.test/film',
        legacyKey: 'https://site.test/film',
        title: 'A Film',
        posterUrl: 'https://img.test/film.jpg',
        contentType: 'movie',
        addedAtMs: 1700000000001,
      ),
      const v2.BookmarksData(
        url: 'https://site.test/show',
        legacyKey: 'https://site.test/show',
        title: 'A Show',
        posterUrl: 'https://img.test/show.jpg',
        bannerUrl: 'https://img.test/show-banner.jpg',
        description: 'A show with every field set.',
        contentType: 'series',
        provider: 'Provider',
        addedAtMs: 1700000000000,
      ),
    ];

    final oldExtensionRepositoriesData = <v2.ExtensionRepositoriesData>[
      const v2.ExtensionRepositoriesData(
        system: 'skystream',
        url: 'https://repo.example.test/skystream/repo.json',
        kind: 'repository',
        state: 'active',
        name: 'Example repository',
        addedAtMs: 1700000000000,
        lastCheckedAtMs: 1700000060000,
        etag: '"v1"',
        position: 0,
        enabled: 1,
      ),
    ];
    final expectedNewExtensionRepositoriesData = <v3.ExtensionRepositoriesData>[
      const v3.ExtensionRepositoriesData(
        system: 'skystream',
        url: 'https://repo.example.test/skystream/repo.json',
        kind: 'repository',
        state: 'active',
        name: 'Example repository',
        addedAtMs: 1700000000000,
        lastCheckedAtMs: 1700000060000,
        etag: '"v1"',
        position: 0,
        enabled: 1,
      ),
    ];

    final oldExtensionPluginsData = <v2.ExtensionPluginsData>[
      const v2.ExtensionPluginsData(
        system: 'cloudstream',
        packageName: 'com.example.plugin',
        installedVersion: '4',
        enabled: 0,
        pinned: 1,
        seenAtMs: 1700000000000,
      ),
    ];
    final expectedNewExtensionPluginsData = <v3.ExtensionPluginsData>[
      const v3.ExtensionPluginsData(
        system: 'cloudstream',
        packageName: 'com.example.plugin',
        installedVersion: '4',
        enabled: 0,
        pinned: 1,
        seenAtMs: 1700000000000,
      ),
    ];

    final oldExtensionFailuresData = <v2.ExtensionFailuresData>[
      const v2.ExtensionFailuresData(
        system: 'nuvio',
        packageName: 'scraper',
        kind: 'load',
        message: 'It did not load.',
        failedAtMs: 1700000000000,
        attempts: 2,
      ),
    ];
    final expectedNewExtensionFailuresData = <v3.ExtensionFailuresData>[
      const v3.ExtensionFailuresData(
        system: 'nuvio',
        packageName: 'scraper',
        kind: 'load',
        message: 'It did not load.',
        failedAtMs: 1700000000000,
        attempts: 2,
      ),
    ];

    await verifier.testWithDataIntegrity(
      oldVersion: 2,
      newVersion: 3,
      createOld: v2.DatabaseAtV2.new,
      createNew: v3.DatabaseAtV3.new,
      openTestedDatabase: AppDatabase.new,
      options: const ValidationOptions(validateDropped: true),
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.historyEntries, oldHistoryEntriesData);
        batch.insertAll(oldDb.episodeProgress, oldEpisodeProgressData);
        batch.insertAll(oldDb.bookmarks, oldBookmarksData);
        batch.insertAll(
          oldDb.extensionRepositories,
          oldExtensionRepositoriesData,
        );
        batch.insertAll(oldDb.extensionPlugins, oldExtensionPluginsData);
        batch.insertAll(oldDb.extensionFailures, oldExtensionFailuresData);
      },
      validateItems: (newDb) async {
        expect(
          await newDb.select(newDb.historyEntries).get(),
          expectedNewHistoryEntriesData,
        );
        expect(
          await newDb.select(newDb.episodeProgress).get(),
          expectedNewEpisodeProgressData,
        );
        expect(await _bookmarksByUrl(newDb), _expectedNewBookmarksData);
        expect(
          await newDb.select(newDb.extensionRepositories).get(),
          expectedNewExtensionRepositoriesData,
        );
        expect(
          await newDb.select(newDb.extensionPlugins).get(),
          expectedNewExtensionPluginsData,
        );
        expect(
          await newDb.select(newDb.extensionFailures).get(),
          expectedNewExtensionFailuresData,
        );
        expect(await newDb.select(newDb.homeSnapshots).get(), isEmpty);
      },
    );
  });

  // A file at version 1 takes both steps in its one upgrade: the extension
  // columns come at their defaults, as from 1 to 2, and the bookmarks are made
  // from no address.
  test('migration from v1 to v3 keeps every row', () async {
    final oldBookmarksData = <v1.BookmarksData>[
      const v1.BookmarksData(
        url: 'https://site.test/film',
        legacyKey: 'https://site.test/film',
        title: 'A Film',
        posterUrl: 'https://img.test/film.jpg',
        contentType: 'movie',
        addedAtMs: 1700000000001,
      ),
      const v1.BookmarksData(
        url: 'https://site.test/show',
        legacyKey: 'https://site.test/show',
        title: 'A Show',
        posterUrl: 'https://img.test/show.jpg',
        bannerUrl: 'https://img.test/show-banner.jpg',
        description: 'A show with every field set.',
        contentType: 'series',
        provider: 'Provider',
        addedAtMs: 1700000000000,
      ),
    ];

    final oldExtensionRepositoriesData = <v1.ExtensionRepositoriesData>[
      const v1.ExtensionRepositoriesData(
        system: 'skystream',
        url: 'https://repo.example.test/skystream/repo.json',
        kind: 'repository',
        state: 'active',
        name: 'Example repository',
        addedAtMs: 1700000000000,
        lastCheckedAtMs: 1700000060000,
        etag: '"v1"',
      ),
    ];
    final expectedNewExtensionRepositoriesData = <v3.ExtensionRepositoriesData>[
      const v3.ExtensionRepositoriesData(
        system: 'skystream',
        url: 'https://repo.example.test/skystream/repo.json',
        kind: 'repository',
        state: 'active',
        name: 'Example repository',
        addedAtMs: 1700000000000,
        lastCheckedAtMs: 1700000060000,
        etag: '"v1"',
        position: 0,
        enabled: 1,
      ),
    ];

    final oldExtensionPluginsData = <v1.ExtensionPluginsData>[
      const v1.ExtensionPluginsData(
        system: 'cloudstream',
        packageName: 'com.example.plugin',
        installedVersion: '4',
        enabled: 0,
        pinned: 1,
        seenAtMs: 1700000000000,
      ),
    ];
    final expectedNewExtensionPluginsData = <v3.ExtensionPluginsData>[
      const v3.ExtensionPluginsData(
        system: 'cloudstream',
        packageName: 'com.example.plugin',
        installedVersion: '4',
        enabled: 0,
        pinned: 1,
        seenAtMs: 1700000000000,
      ),
    ];

    final oldExtensionFailuresData = <v1.ExtensionFailuresData>[
      const v1.ExtensionFailuresData(
        system: 'nuvio',
        packageName: 'scraper',
        kind: 'load',
        message: 'It did not load.',
        failedAtMs: 1700000000000,
        attempts: 2,
      ),
    ];
    final expectedNewExtensionFailuresData = <v3.ExtensionFailuresData>[
      const v3.ExtensionFailuresData(
        system: 'nuvio',
        packageName: 'scraper',
        kind: 'load',
        message: 'It did not load.',
        failedAtMs: 1700000000000,
        attempts: 2,
      ),
    ];

    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 3,
      createOld: v1.DatabaseAtV1.new,
      createNew: v3.DatabaseAtV3.new,
      openTestedDatabase: AppDatabase.new,
      options: const ValidationOptions(validateDropped: true),
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.bookmarks, oldBookmarksData);
        batch.insertAll(
          oldDb.extensionRepositories,
          oldExtensionRepositoriesData,
        );
        batch.insertAll(oldDb.extensionPlugins, oldExtensionPluginsData);
        batch.insertAll(oldDb.extensionFailures, oldExtensionFailuresData);
      },
      validateItems: (newDb) async {
        expect(await _bookmarksByUrl(newDb), _expectedNewBookmarksData);
        expect(
          await newDb.select(newDb.extensionRepositories).get(),
          expectedNewExtensionRepositoriesData,
        );
        expect(
          await newDb.select(newDb.extensionPlugins).get(),
          expectedNewExtensionPluginsData,
        );
        expect(
          await newDb.select(newDb.extensionFailures).get(),
          expectedNewExtensionFailuresData,
        );
        expect(await newDb.select(newDb.homeSnapshots).get(), isEmpty);
      },
    );
  });

  // Version 4 (plan 5A) adds columns to three tables and makes two indexes.
  // What a file held at version 3 comes through whole, with nothing in the new
  // columns but where the bookmarks came from that version 3 made itself.
  test('migration from v3 to v4 keeps every row, and only the bookmarks that '
      'v3 made get a source', () async {
    // Each bookmark's key, the address it was made from and its provider, and
    // the source it has afterwards.
    const bookmarks = [
      // TMDB's titles.
      ('tmdb:movie:42', 'tmdb:movie:42', null, 'tmdb'),
      ('tmdb:tv:42', 'tmdb:tv:42', null, 'tmdb'),
      // An AniList card's, before and after its title was found at TMDB.
      ('anilist:7', 'anilist:7', null, 'anilist'),
      ('tmdb:tv:43', 'anilist:8', null, 'tmdb'),
      // An add-on's, two of them with an id that is much like the others'.
      ('tt0004243', 'tt0004243', null, 'addon'),
      ('tmdb:4244', 'tmdb:4244', null, 'addon'),
      ('anilist:9:1', 'anilist:9:1', null, 'addon'),
      // A provider's.
      ('https://site.test/a', 'https://site.test/a', 'com.example.site', null),
      // v2's, which don't say what they were made from.
      ('https://site.test/b', null, 'Provider', null),
      ('tmdb:movie:44', null, null, null),
    ];

    await verifier.testWithDataIntegrity(
      oldVersion: 3,
      newVersion: 4,
      createOld: v3.DatabaseAtV3.new,
      createNew: v4.DatabaseAtV4.new,
      openTestedDatabase: AppDatabase.new,
      options: const ValidationOptions(validateDropped: true),
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.bookmarks, [
          for (final (url, madeFrom, provider, _) in bookmarks)
            v3.BookmarksData(
              url: url,
              legacyKey: url,
              title: 'Title of $url',
              posterUrl: 'https://img.test/poster.jpg',
              bannerUrl: 'https://img.test/banner.jpg',
              description: 'A description.',
              contentType: 'movie',
              provider: provider,
              addedAtMs: 1700000000000,
              madeFrom: madeFrom,
            ),
        ]);
        batch.insertAll(oldDb.historyEntries, [
          const v3.HistoryEntriesData(
            titleUrl: 'https://site.test/show',
            title: 'A Show',
            posterUrl: 'https://img.test/show.jpg',
            contentType: 'series',
            provider: 'Provider',
            positionMs: 61000,
            durationMs: 1800000,
            lastEpisodeUrl: 'https://site.test/show/e2',
            season: 1,
            episode: 2,
            updatedAtMs: 1700000000000,
          ),
        ]);
        batch.insertAll(oldDb.downloadTitles, [
          const v3.DownloadTitlesData(
            titleUrl: 'https://site.test/show',
            itemHash: 'hash',
            title: 'A Show',
            posterUrl: 'https://img.test/show.jpg',
            contentType: 'series',
            episodesJson: '[{"name":"The Second"}]',
            updatedAtMs: 1700000000000,
          ),
        ]);
        batch.insertAll(oldDb.downloadRecords, [
          const v3.DownloadRecordsData(
            taskId: 'task-1',
            titleUrl: 'https://site.test/show',
            itemHash: 'hash',
            episodeUrl: 'https://site.test/show/e2',
            episodeName: 'The Second',
            season: 1,
            episode: 2,
            episodePosterUrl: 'https://img.test/show-e2.jpg',
            dubStatus: 'dubbed',
            createdAtMs: 1700000000000,
          ),
        ]);
      },
      validateItems: (newDb) async {
        expect(
          await newDb.select(newDb.bookmarks).get(),
          unorderedEquals([
            for (final (url, madeFrom, provider, source) in bookmarks)
              v4.BookmarksData(
                url: url,
                legacyKey: url,
                title: 'Title of $url',
                posterUrl: 'https://img.test/poster.jpg',
                bannerUrl: 'https://img.test/banner.jpg',
                description: 'A description.',
                contentType: 'movie',
                provider: provider,
                addedAtMs: 1700000000000,
                madeFrom: madeFrom,
                source: source,
              ),
          ]),
        );
        expect(await newDb.select(newDb.historyEntries).get(), [
          const v4.HistoryEntriesData(
            titleUrl: 'https://site.test/show',
            title: 'A Show',
            posterUrl: 'https://img.test/show.jpg',
            contentType: 'series',
            provider: 'Provider',
            positionMs: 61000,
            durationMs: 1800000,
            lastEpisodeUrl: 'https://site.test/show/e2',
            season: 1,
            episode: 2,
            updatedAtMs: 1700000000000,
          ),
        ]);
        expect(await newDb.select(newDb.downloadTitles).get(), [
          const v4.DownloadTitlesData(
            titleUrl: 'https://site.test/show',
            itemHash: 'hash',
            title: 'A Show',
            posterUrl: 'https://img.test/show.jpg',
            contentType: 'series',
            episodesJson: '[{"name":"The Second"}]',
            updatedAtMs: 1700000000000,
          ),
        ]);
        expect(await newDb.select(newDb.downloadRecords).get(), [
          const v4.DownloadRecordsData(
            taskId: 'task-1',
            titleUrl: 'https://site.test/show',
            itemHash: 'hash',
            episodeUrl: 'https://site.test/show/e2',
            episodeName: 'The Second',
            season: 1,
            episode: 2,
            episodePosterUrl: 'https://img.test/show-e2.jpg',
            dubStatus: 'dubbed',
            createdAtMs: 1700000000000,
            removing: 0,
          ),
        ]);
      },
    );
  });

  // Version 5 (plans 6D and 6G) makes one table, for what is noted about a
  // repository. No row is touched, and nothing is noted of the repositories
  // that are there.
  test('migration from v4 to v5 keeps every repository, and notes nothing '
      'about them', () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 4,
      newVersion: 5,
      createOld: v4.DatabaseAtV4.new,
      createNew: v5.DatabaseAtV5.new,
      openTestedDatabase: AppDatabase.new,
      options: const ValidationOptions(validateDropped: true),
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.extensionRepositories, [
          for (final system in ['cloudstream', 'nuvio'])
            v4.ExtensionRepositoriesData(
              system: system,
              url: 'https://repo.example.test/$system.json',
              kind: 'repository',
              state: 'active',
              name: 'Example repository',
              addedAtMs: 1700000000000,
              lastCheckedAtMs: 1700000060000,
              etag: '"v1"',
              position: 1,
              enabled: 0,
              lastUpdatedAtMs: 1700000060000,
              listingJson: '{"plugins":[]}',
            ),
        ]);
        batch.insert(
          oldDb.extensionPlugins,
          const v4.ExtensionPluginsData(
            system: 'nuvio',
            packageName: 'example/scraper',
            repositoryUrl: 'https://repo.example.test/nuvio.json',
            enabled: 0,
            pinned: 0,
          ),
        );
      },
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.extensionRepositories).get(), [
          for (final system in ['cloudstream', 'nuvio'])
            v5.ExtensionRepositoriesData(
              system: system,
              url: 'https://repo.example.test/$system.json',
              kind: 'repository',
              state: 'active',
              name: 'Example repository',
              addedAtMs: 1700000000000,
              lastCheckedAtMs: 1700000060000,
              etag: '"v1"',
              position: 1,
              enabled: 0,
              lastUpdatedAtMs: 1700000060000,
              listingJson: '{"plugins":[]}',
            ),
        ]);
        expect(await newDb.select(newDb.extensionPlugins).get(), [
          const v5.ExtensionPluginsData(
            system: 'nuvio',
            packageName: 'example/scraper',
            repositoryUrl: 'https://repo.example.test/nuvio.json',
            enabled: 0,
            pinned: 0,
          ),
        ]);
        expect(
          await newDb.select(newDb.extensionRepositoryNotes).get(),
          isEmpty,
        );
      },
    );
  });

  test('migration from v6 to v7 keeps every title of the history, and no track '
      'is chosen in any', () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 6,
      newVersion: 7,
      createOld: v6.DatabaseAtV6.new,
      createNew: v7.DatabaseAtV7.new,
      openTestedDatabase: AppDatabase.new,
      options: const ValidationOptions(validateDropped: true),
      createItems: (batch, oldDb) => batch.insertAll(oldDb.historyEntries, [
        for (final (i, finishedAtMs) in [null, 1700000090000].indexed)
          v6.HistoryEntriesData(
            titleUrl: 'https://site.test/show/$i',
            title: 'A Show',
            posterUrl: 'https://img.test/show.jpg',
            contentType: 'series',
            provider: 'Provider',
            positionMs: 60000,
            durationMs: 1440000,
            lastEpisodeUrl: 'https://site.test/show/$i/e2',
            season: 1,
            episode: 2,
            updatedAtMs: 1700000000000,
            finishedAtMs: finishedAtMs,
          ),
      ]),
      validateItems: (newDb) async {
        expect(await newDb.select(newDb.historyEntries).get(), [
          for (final (i, finishedAtMs) in [null, 1700000090000].indexed)
            v7.HistoryEntriesData(
              titleUrl: 'https://site.test/show/$i',
              title: 'A Show',
              posterUrl: 'https://img.test/show.jpg',
              contentType: 'series',
              provider: 'Provider',
              positionMs: 60000,
              durationMs: 1440000,
              lastEpisodeUrl: 'https://site.test/show/$i/e2',
              season: 1,
              episode: 2,
              updatedAtMs: 1700000000000,
              finishedAtMs: finishedAtMs,
            ),
        ]);
      },
    );
  });

  // What a person's file goes through, however old it is: every step in one
  // opening, with something in every table.
  for (final (version, open)
      in <(int, GeneratedDatabase Function(QueryExecutor))>[
        (1, v1.DatabaseAtV1.new),
        (2, v2.DatabaseAtV2.new),
        (3, v3.DatabaseAtV3.new),
        (4, v4.DatabaseAtV4.new),
        (5, v5.DatabaseAtV5.new),
        (6, v6.DatabaseAtV6.new),
      ]) {
    test('a file of version $version with a row in every table keeps each value '
        'up to today', () async {
      final folder = Directory.systemTemp.createTempSync('migration_test_');
      addTearDown(() => folder.deleteSync(recursive: true));
      final file = File(p.join(folder.path, 'old.db'));
      final old = open(NativeDatabase(file));
      for (final name in (await _allRows(old)).keys) {
        final columns = await old
            .customSelect('PRAGMA table_info("$name")')
            .get();
        await old.customStatement(
          'INSERT INTO "$name" VALUES (${[for (final column in columns) column.read<String>('type').toUpperCase() == 'TEXT' ? "'x'" : '1'].join(', ')})',
        );
      }
      final before = await _allRows(old);
      await old.close();

      final now = AppDatabase(NativeDatabase(file));
      addTearDown(now.close);
      final after = await _allRows(now);
      for (final MapEntry(key: name, value: rows) in before.entries) {
        expect(rows, hasLength(1), reason: name);
        for (final MapEntry(key: column, :value) in rows.single.entries) {
          expect(after[name]!.single[column], value, reason: '$name.$column');
        }
      }
      final made = after.keys.toSet().difference(before.keys.toSet());
      expect([for (final name in made) ...after[name]!], isEmpty);
    });
  }
}

/// Every table of [db], with its rows.
Future<Map<String, List<Map<String, Object?>>>> _allRows(
  GeneratedDatabase db,
) async => {
  for (final table
      in await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name NOT LIKE 'sqlite_%'",
          )
          .get())
    table.read<String>('name'): [
      for (final row
          in await db
              .customSelect('SELECT * FROM "${table.read<String>('name')}"')
              .get())
        row.data,
    ],
};

/// The two bookmarks of the upgrades to version 3, as version 3 holds them:
/// every field as it was, and made from no address.
const _expectedNewBookmarksData = <v3.BookmarksData>[
  v3.BookmarksData(
    url: 'https://site.test/film',
    legacyKey: 'https://site.test/film',
    title: 'A Film',
    posterUrl: 'https://img.test/film.jpg',
    contentType: 'movie',
    addedAtMs: 1700000000001,
    madeFrom: null,
  ),
  v3.BookmarksData(
    url: 'https://site.test/show',
    legacyKey: 'https://site.test/show',
    title: 'A Show',
    posterUrl: 'https://img.test/show.jpg',
    bannerUrl: 'https://img.test/show-banner.jpg',
    description: 'A show with every field set.',
    contentType: 'series',
    provider: 'Provider',
    addedAtMs: 1700000000000,
    madeFrom: null,
  ),
];

/// The bookmarks of [db], a file at version 3, in URL order.
Future<List<v3.BookmarksData>> _bookmarksByUrl(v3.DatabaseAtV3 db) =>
    (db.select(db.bookmarks)..orderBy([(t) => OrderingTerm.asc(t.url)])).get();
