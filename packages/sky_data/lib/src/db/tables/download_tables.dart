import 'package:drift/drift.dart';

import '../../models/download_file.dart';

/// One row per snapshot of a title's slim item, keyed by the title's URL and
/// [itemHash], the hash of the slim item (`DownloadTitle.itemHash`).
///
/// v2 kept the whole `MultimediaItem` JSON with each download
/// (`storage_service.dart:916-927`): episodes, cast, streams, recommendations.
/// A row here keeps only the fields the downloads path reads (the downloads
/// tab, `DownloadService.getDownloadPath`, and the player a download opens
/// in). Downloads saved from an identical item share one row, so a 40-episode
/// season downloaded from one details page is one row instead of 40 copies of
/// the item.
///
/// A row is a snapshot: it is added when no row of the same title has the
/// item's hash, and it is never rewritten. When the item changes between two
/// downloads of a title (the show gains a season, a poster changes), the next
/// download adds a second row and the first keeps its item, as v2's
/// per-download item did. That matters to the files: `getDownloadPath` puts an
/// episode in a `Season N` folder only when the item lists more than one
/// season, and `getDownloadedFile` finds the file again by recomputing that
/// from the item, so each download needs the item it was made from.
///
/// Not kept: the cast, trailers, recommendations, streams, tags, headers and
/// the fields only the details screen reads.
///
/// [contentType] holds `MultimediaContentType.name`. [episodesJson] is the
/// title's episodes as a JSON array of `DownloadEpisode.toJson` maps: the
/// player's next-episode and previous-episode lookups, its Episodes tab and
/// `getDownloadPath`'s season count all read the list. [syncDataJson] is the
/// item's `syncData` map as JSON. [description] is kept because a played
/// download writes it into the watch history (`StorageService.saveProgress`),
/// and [duration], in minutes, because the player's buffer plan reads it
/// (`_planBuffer` in `session/opening.dart`). [updatedAtMs] is the time of the save that
/// added the row.
///
/// [episodesJson] is the last column, on purpose. SQLite keeps a row's columns
/// in the order they are declared, and a list of hundreds of episodes is far
/// over 4 KiB and continues on overflow pages, so a column declared after it
/// can only be reached by following them.
@DataClassName('DownloadTitleRow')
class DownloadTitles extends Table {
  TextColumn get titleUrl => text()();
  TextColumn get itemHash => text()();
  TextColumn get title => text()();
  TextColumn get posterUrl => text()();
  TextColumn get bannerUrl => text().nullable()();
  TextColumn get logoUrl => text().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get contentType => text()();
  TextColumn get provider => text().nullable()();
  IntColumn get tmdbId => integer().nullable()();
  TextColumn get imdbId => text().nullable()();
  IntColumn get year => integer().nullable()();
  IntColumn get duration => integer().nullable()();
  TextColumn get syncDataJson => text().nullable()();
  TextColumn get source => text().nullable()();
  TextColumn get addonUrl => text().nullable()();
  TextColumn get streamAddonUrl => text().nullable()();
  TextColumn get addonType => text().nullable()();
  IntColumn get updatedAtMs => integer()();
  TextColumn get episodesJson => text()();

  @override
  Set<Column<Object>> get primaryKey => {titleUrl, itemHash};
}

/// One row per download, keyed by `background_downloader`'s task id: v2's
/// `download_metadata_box` entry `{item, episode, timestamp}`
/// (`storage_service.dart:916-927`), with the item moved to [DownloadTitles].
///
/// [titleUrl] and [itemHash] together name the snapshot of the title that the
/// download was saved from.
///
/// The episode the download is of lives in [episodeUrl], [episodeName],
/// [season], [episode], [episodePosterUrl] and [dubStatus] (`DubStatus.name`);
/// a download of a film has none of them. The episode's runtime, air date,
/// description and rating are not columns: they are the snapshot's entry for
/// the same URL. Whether its number was only its place in the list
/// (`Episode.numberIsPlace`) is no column either: its [episodeKey] tells.
///
/// There is no foreign key to [DownloadTitles]. The store writes a record and
/// its snapshot in one transaction and deletes a snapshot with its last record,
/// and it skips a record whose snapshot is missing. The index on [titleUrl]
/// finds the records that point at a snapshot.
///
/// The columns from [titleKey] on are schema 4's (plan 5A), added with `ADD
/// COLUMN`. A row from before has none of them:
/// - [titleKey] and [episodeKey] are the download's id (`downloadKeyOf`),
///   worked out once, when the row is saved, from the whole list of the title.
///   Two rows can have one id. A film has no [episodeKey]. The index on both
///   finds the rows of a title.
/// - [phase] and [problem] hold a `DownloadPhase.name` and a
///   `DownloadProblem.name`. The partial index holds the rows that are neither
///   done nor without a phase. SQLite uses it for a query that says
///   `phase <> 'done'` in its text, with no variable for the word.
/// - [removing] marks a row whose files are being deleted.
/// - [filePath] is where the file is, or for a download that isn't done where
///   it is going to: a full path, or below [fileRoot] (`DownloadRoot.name`).
/// - [finishedAtMs] is when it was done.
/// - [sideFilesJson] is a JSON array of the files that go with it.
/// - [linkJson] is what going on with it needs, as a JSON object. It can hold
///   cookies and tokens, so it is a [DownloadLink] in every row and companion,
///   which doesn't show them. It is the last column because it can be large,
///   as `episodes_json` is in [DownloadTitles].
@DataClassName('DownloadRecordRow')
@TableIndex(name: 'download_records_title_url', columns: {#titleUrl})
@TableIndex(name: 'download_records_key', columns: {#titleKey, #episodeKey})
@TableIndex.sql(
  'CREATE INDEX download_records_unfinished ON download_records (phase) '
  "WHERE phase <> 'done'",
)
class DownloadRecords extends Table {
  TextColumn get taskId => text()();
  TextColumn get titleUrl => text()();
  TextColumn get itemHash => text()();
  TextColumn get episodeUrl => text().nullable()();
  TextColumn get episodeName => text().nullable()();
  IntColumn get season => integer().nullable()();
  IntColumn get episode => integer().nullable()();
  TextColumn get episodePosterUrl => text().nullable()();
  TextColumn get dubStatus => text().nullable()();
  IntColumn get createdAtMs => integer()();
  TextColumn get titleKey => text().nullable()();
  TextColumn get episodeKey => text().nullable()();
  TextColumn get phase => text().nullable()();
  TextColumn get problem => text().nullable()();
  BoolColumn get removing => boolean().withDefault(const Constant(false))();
  TextColumn get fileRoot => text().nullable()();
  TextColumn get filePath => text().nullable()();
  IntColumn get totalBytes => integer().nullable()();
  IntColumn get receivedBytes => integer().nullable()();
  IntColumn get finishedAtMs => integer().nullable()();
  TextColumn get sideFilesJson => text().nullable()();
  TextColumn get linkJson =>
      text().nullable().map(const DownloadLinkConverter())();

  @override
  Set<Column<Object>> get primaryKey => {taskId};
}

/// Hands [DownloadRecords.linkJson] on as a [DownloadLink] only, so that no
/// text of a row, or of the companion that writes one, shows what it holds. A
/// damaged text is no link.
class DownloadLinkConverter extends TypeConverter<DownloadLink?, String?> {
  const DownloadLinkConverter();

  @override
  DownloadLink? fromSql(String? fromDb) => DownloadLink.read(fromDb);

  @override
  String? toSql(DownloadLink? value) => value?.json;
}
