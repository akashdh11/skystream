/// A database file at schema 2, for plan 3D's upgrade suite (Task 3D-9,
/// Ruling 3D-21): `integration_test/home/home_upgrade_test.dart` starts the
/// app on it, and the app upgrades it to the newest.
///
/// [writeSchemaTwoDatabase] makes the file as this build makes one, at
/// schema 7, writes its rows through the stores, then cuts it back to version
/// 2 exactly: schema 7's two columns of the history go, then schema 6's four
/// tables with their index, then schema 5's table of repositories' notes, then
/// what schema 4 added, its columns and its two indexes, then what schema 3 did,
/// the bookmarks' second key with its index and the Home snapshots' table, and
/// the file says version 2. A host test,
/// `test/integration_support/schema_two_file_test.dart`, holds the result to
/// drift's own snapshot of schema 2, `drift_schema_v2.json`.
///
/// Every row is made up, its addresses on `.invalid` hosts: no real site,
/// provider, add-on or title.
library;

import 'dart:io';

import 'package:drift/native.dart' show NativeDatabase;
import 'package:sky_data/sky_data.dart'
    show
        AppDatabase,
        Bookmark,
        BookmarkStore,
        EpisodeProgressEntry,
        HistoryEntry,
        HistoryStore;

/// Makes [file] a database at schema 2, holding three titles, one episode row
/// and two bookmarks, and answers the keys it wrote: the titles' and the
/// episode's history keys, and the bookmarks' addresses.
///
/// The rows, all films, written through [HistoryStore] and [BookmarkStore]
/// at schema 7 ([AppDatabase.open]):
/// - a provider's film, stamped `sample.provider.alpha`, with the episode
///   row, since the store writes an episode only with its title, and every
///   title here is a film;
/// - an add-on's film, `tt0000003`, from `https://addon.invalid/manifest.json`,
///   stamped with the add-on's name, as v2 stamped one;
/// - a TMDB film, `tmdb:movie:1`, source `tmdb`, stamped `Unknown`, as the
///   player stamps a title of no provider;
/// - the provider's film and the TMDB film bookmarked, made from no address.
///
/// Then, on a raw connection, opened with no migration and no version check
/// as sky_data's own tests open a file raw, it drops schema 7's columns
/// ([_schemaSeven]), schema 6's tables ([_schemaSix]), schema 5's table `extension_repository_notes`, what schema 4 added ([_schemaFour]), the
/// bookmarks' index `bookmarks_made_from` and their column `made_from`, an index
/// first each time, since SQLite keeps an indexed column, then the table
/// `home_snapshots`, and sets `user_version` to 2.
///
/// [file] should not exist: an older file is opened and upgraded, and what it
/// held stays.
Future<({List<String> titles, List<String> episodes, List<String> bookmarks})>
writeSchemaTwoDatabase(File file) async {
  // Three seconds apart, the provider's film the newest.
  final at = DateTime.utc(2026, 11, 20).millisecondsSinceEpoch;
  const film = 'https://sample.invalid/title/film';
  const episode = 'https://sample.invalid/title/film/part/1';
  const addonFilm = 'tt0000003';
  const tmdbFilm = 'tmdb:movie:1';

  final db = AppDatabase.open(file);
  try {
    final history = HistoryStore(db);
    await history.saveProgress(
      HistoryEntry(
        titleUrl: film,
        title: 'Sample Film',
        posterUrl: 'https://sample.invalid/poster/film.jpg',
        contentType: 'movie',
        provider: 'sample.provider.alpha',
        positionMs: 1200000,
        durationMs: 5400000,
        updatedAtMs: at + 6000,
      ),
      episode: EpisodeProgressEntry(
        episodeUrl: episode,
        titleUrl: film,
        positionMs: 1200000,
        durationMs: 5400000,
        updatedAtMs: at + 6000,
      ),
    );
    await history.saveProgress(
      HistoryEntry(
        titleUrl: addonFilm,
        title: 'Sample Add-on Film',
        posterUrl: 'https://addon.invalid/poster/tt0000003.jpg',
        contentType: 'movie',
        provider: 'Sample Add-on',
        imdbId: addonFilm,
        source: 'addon',
        addonUrl: 'https://addon.invalid/manifest.json',
        addonType: 'movie',
        positionMs: 600000,
        durationMs: 6000000,
        updatedAtMs: at + 3000,
      ),
    );
    await history.saveProgress(
      HistoryEntry(
        titleUrl: tmdbFilm,
        title: 'Sample TMDB Film',
        posterUrl: 'https://image.invalid/poster/1.jpg',
        contentType: 'movie',
        provider: 'Unknown',
        tmdbId: 1,
        source: 'tmdb',
        positionMs: 300000,
        durationMs: 6600000,
        updatedAtMs: at,
      ),
    );
    final bookmarks = BookmarkStore(db);
    await bookmarks.add(
      Bookmark(
        url: film,
        title: 'Sample Film',
        posterUrl: 'https://sample.invalid/poster/film.jpg',
        contentType: 'movie',
        provider: 'sample.provider.alpha',
        addedAtMs: at,
      ),
    );
    await bookmarks.add(
      Bookmark(
        url: tmdbFilm,
        title: 'Sample TMDB Film',
        posterUrl: 'https://image.invalid/poster/1.jpg',
        contentType: 'movie',
        addedAtMs: at,
      ),
    );
  } finally {
    await db.close();
  }

  final raw = AppDatabase(NativeDatabase(file, enableMigrations: false));
  try {
    for (final column in _schemaSeven) {
      await raw.customStatement(
        'ALTER TABLE history_entries DROP COLUMN $column',
      );
    }
    await raw.customStatement('DROP INDEX collection_titles_title_url');
    for (final table in _schemaSix) {
      await raw.customStatement('DROP TABLE $table');
    }
    await raw.customStatement('DROP TABLE extension_repository_notes');
    await raw.customStatement('DROP INDEX download_records_key');
    await raw.customStatement('DROP INDEX download_records_unfinished');
    for (final MapEntry(key: table, value: columns) in _schemaFour.entries) {
      for (final column in columns) {
        await raw.customStatement('ALTER TABLE $table DROP COLUMN $column');
      }
    }
    await raw.customStatement('DROP INDEX bookmarks_made_from');
    await raw.customStatement('ALTER TABLE bookmarks DROP COLUMN made_from');
    await raw.customStatement('DROP TABLE home_snapshots');
    await raw.customStatement('PRAGMA user_version = 2');
  } finally {
    await raw.close();
  }
  return (
    titles: const [film, addonFilm, tmdbFilm],
    episodes: const [episode],
    bookmarks: const [film, tmdbFilm],
  );
}

/// The columns schema 7 added to the history's titles.
const _schemaSeven = ['chosen_audio', 'chosen_subtitle'];

/// The tables schema 6 added, a table after those that point at it.
const _schemaSix = [
  'collection_titles',
  'collections',
  'change_marks',
  'profiles',
];

/// The columns schema 4 added to each table (plan 5A).
const _schemaFour = {
  'download_records': [
    'title_key',
    'episode_key',
    'phase',
    'problem',
    'removing',
    'file_root',
    'file_path',
    'total_bytes',
    'received_bytes',
    'finished_at_ms',
    'side_files_json',
    'link_json',
  ],
  'bookmarks': ['source', 'addon_type', 'addon_ref'],
  'history_entries': ['finished_at_ms'],
};
