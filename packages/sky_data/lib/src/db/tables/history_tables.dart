import 'package:drift/drift.dart';

/// One row per title the user has played, keyed by the title's URL: v2's
/// `history_box` row under the title URL (`storage_service.dart:516-546`).
///
/// [contentType] holds the string v2 wrote (`MultimediaContentType.name`,
/// such as `'series'`), so a v2 map reads back unchanged.
///
/// [finishedAtMs] is schema 4's (plan 5A): when the title was played to its
/// end, or null while it isn't finished.
///
/// [chosenAudio] and [chosenSubtitle] are schema 7's: the sound and the subtitle
/// that a person chose by hand in this title, in the player's own words, or null
/// where they chose none. They belong to the row, and go with it.
@DataClassName('HistoryRow')
@TableIndex(name: 'history_entries_updated_at_ms', columns: {#updatedAtMs})
class HistoryEntries extends Table {
  TextColumn get titleUrl => text()();
  TextColumn get title => text()();
  TextColumn get posterUrl => text()();
  TextColumn get bannerUrl => text().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get contentType => text()();
  TextColumn get provider => text().nullable()();
  IntColumn get tmdbId => integer().nullable()();
  TextColumn get imdbId => text().nullable()();
  TextColumn get source => text().nullable()();
  TextColumn get addonUrl => text().nullable()();
  TextColumn get addonType => text().nullable()();
  IntColumn get positionMs => integer()();
  IntColumn get durationMs => integer()();
  TextColumn get lastStreamUrl => text().nullable()();
  TextColumn get lastEpisodeUrl => text().nullable()();
  IntColumn get season => integer().nullable()();
  IntColumn get episode => integer().nullable()();
  TextColumn get episodeTitle => text().nullable()();
  TextColumn get episodePosterUrl => text().nullable()();
  IntColumn get updatedAtMs => integer()();
  IntColumn get finishedAtMs => integer().nullable()();
  TextColumn get chosenAudio => text().nullable()();
  TextColumn get chosenSubtitle => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {titleUrl};
}

/// One row per episode the user has played, keyed by the episode's URL alone,
/// as v2's `EP_` + episode URL key was (`storage_service.dart:548-553`).
///
/// There is no foreign key to [HistoryEntries]: v2's `EP_` rows outlive their
/// title row (an orphan still answers `getPosition`), so orphans import as they
/// are, and the store removes a title's episodes in code.
@DataClassName('EpisodeProgressRow')
@TableIndex(name: 'episode_progress_title_url', columns: {#titleUrl})
@TableIndex(name: 'episode_progress_updated_at_ms', columns: {#updatedAtMs})
class EpisodeProgress extends Table {
  TextColumn get episodeUrl => text()();
  TextColumn get titleUrl => text()();
  IntColumn get season => integer().nullable()();
  IntColumn get episode => integer().nullable()();
  TextColumn get episodeTitle => text().nullable()();
  TextColumn get episodePosterUrl => text().nullable()();
  TextColumn get lastStreamUrl => text().nullable()();
  IntColumn get positionMs => integer()();
  IntColumn get durationMs => integer()();
  IntColumn get updatedAtMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {episodeUrl};
}
