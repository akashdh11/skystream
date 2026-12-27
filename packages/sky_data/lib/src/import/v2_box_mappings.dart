import 'dart:io' show FileSystemException;
import 'dart:isolate';
import 'dart:math' as math;

import 'package:meta/meta.dart';

import '../models/bookmark.dart';
import '../models/download_models.dart';
import '../models/history_models.dart';
import '../prefs/pref_keys.dart';
import '../stores/search_history_store.dart';
import 'row_mappers.dart';
import 'settings_import_plan.dart';
import 'v2_box_reader.dart';
import 'v2_download_files.dart';
import 'v2_download_join.dart';
import 'v2_settings_keys.dart';

// What each of v2's boxes comes to for the importer.
//
// These run in the isolate that parsed the box ([V2BoxReader.readWith]), so
// the main isolate gets the rows it writes and does none of the mapping. They
// are top-level, so that they can be sent to that isolate, and what they
// return holds plain objects only. They keep the reasons entries were skipped
// and drop the keys, which can be URLs: no skipped key leaves the worker.
//
// The file is private to the package: the barrel does not export it.

/// How a box read, and what one step took from it.
///
/// [read] is the number of the box's entries that are the step's, [skipped]
/// how many of them were left out by reason, and [repeated] how many rows
/// named a key an earlier row of the box also named (only a damaged box has
/// them; the later row is kept).
@internal
typedef BoxSummary = ({
  BoxReadOutcome outcome,
  int badFrames,
  int droppedBytes,
  int read,
  Map<String, int> skipped,
  int repeated,
});

/// The settings box, for the settings and the secrets steps: each step's
/// summary, and what each writes.
///
/// The search history is as the store keeps it, newest first;
/// [searchQueriesLeftOut] is how many of v2's entries that dropped (blank, a
/// repeat, or past the bound). The marks are in v2's order.
@internal
typedef SettingsBox = ({
  BoxSummary settings,
  BoxSummary secrets,
  Map<String, Object> preferences,
  Map<String, String> secretValues,
  List<({String folded, String query})> searchHistory,
  int searchQueriesLeftOut,
  List<(String key, bool watched)> marks,
  String? outbox,
});

/// Plans the settings box ([planSettingsImport]) and splits it between the
/// settings step and the secrets step.
@internal
SettingsBox mapSettingsBox(V2BoxSnapshot snapshot) {
  final plan = planSettingsImport(snapshot.entries);
  bool isSecret(Object key) =>
      key is String && V2SettingsKeys.homeOf(key) == V2KeyHome.secure;
  final secretsRead = snapshot.entries.keys.where(isSecret).length;
  final settingsSkipped = <String, int>{};
  final secretsSkipped = <String, int>{};
  for (final MapEntry(:key, value: reason) in plan.dropped.entries) {
    (isSecret(key) ? secretsSkipped : settingsSkipped).update(
      reason,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
  }
  final searchHistory = normalizeSearchHistory(
    plan.searchHistory,
    maxEntries: searchHistoryMaxEntries,
  );
  return (
    settings: _summaryOf(
      snapshot,
      read: snapshot.entries.length - secretsRead,
      skipped: settingsSkipped,
    ),
    secrets: _summaryOf(snapshot, read: secretsRead, skipped: secretsSkipped),
    preferences: plan.preferences,
    secretValues: plan.secrets,
    searchHistory: searchHistory,
    searchQueriesLeftOut: plan.searchHistory.length - searchHistory.length,
    marks: List.unmodifiable([
      for (final MapEntry(:key, :value) in plan.episodeWatchOverrides.entries)
        (key, value),
    ]),
    outbox: plan.trackerOutbox,
  );
}

/// The folder for downloads that a person had chosen in v2, from its settings
/// box, or null when none was.
@internal
String? chosenFolderIn(V2BoxSnapshot snapshot) =>
    chosenFolderOf(planSettingsImport(snapshot.entries).preferences);

/// The same from the [preferences] that the settings step makes of the box.
@internal
String? chosenFolderOf(Map<String, Object> preferences) =>
    switch (preferences[PrefKeys.downloadDirectory.name]) {
      final String path when path.trim().isNotEmpty => path.trim(),
      _ => null,
    };

/// The history box: its title rows and episode rows.
@internal
typedef HistoryBox = ({
  BoxSummary summary,
  List<HistoryEntry> titles,
  List<EpisodeProgressEntry> episodes,
});

@internal
HistoryBox mapHistoryBox(V2BoxSnapshot snapshot) {
  final (:titles, :episodes) = mapHistory(snapshot.entries);
  final uniqueTitles = _lastOfEachKey(titles.rows, (t) => t.titleUrl);
  final uniqueEpisodes = _lastOfEachKey(episodes.rows, (e) => e.episodeUrl);
  return (
    summary: _summaryOf(
      snapshot,
      read: snapshot.entries.length,
      skipped: _countByReason([
        ...titles.skipped.values,
        ...episodes.skipped.values,
      ]),
      repeated:
          titles.rows.length -
          uniqueTitles.length +
          episodes.rows.length -
          uniqueEpisodes.length,
    ),
    titles: uniqueTitles,
    episodes: uniqueEpisodes,
  );
}

/// The library box: its bookmarks.
@internal
typedef LibraryBox = ({BoxSummary summary, List<Bookmark> bookmarks});

/// The mapping of the library box, with every bookmark added at
/// [importedAtMs]. Made in a top-level function, so that the closure holds
/// the time and nothing else.
@internal
LibraryBox Function(V2BoxSnapshot snapshot) libraryMapper(int importedAtMs) =>
    (snapshot) {
      final mapped = mapLibrary(snapshot.entries, importedAtMs: importedAtMs);
      final bookmarks = _lastOfEachKey(mapped.rows, (b) => b.url);
      return (
        summary: _summaryOf(
          snapshot,
          read: snapshot.entries.length,
          skipped: _countByReason(mapped.skipped.values),
          repeated: mapped.rows.length - bookmarks.length,
        ),
        bookmarks: bookmarks,
      );
    };

/// A title snapshot to write, and the time of the earliest download saved
/// from it, which a save of the downloads in order would have stamped it with.
@internal
typedef DownloadSnapshot = ({DownloadTitle title, int addedAtMs});

/// The downloads: the title snapshots and the records; the task ids of those that
/// v2 had finished and whose file is certainly [gone]; and a [note] when the files
/// that say how far each came could not be used.
@internal
typedef DownloadsBox = ({
  BoxSummary summary,
  List<DownloadSnapshot> snapshots,
  List<DownloadRecord> records,
  Set<String> gone,
  String? note,
});

/// The downloads box alone: every download without a state.
@internal
DownloadsBox mapDownloadsBox(V2BoxSnapshot snapshot) {
  final mapped = mapDownloads(snapshot.entries);
  return _downloadsOf(
    snapshot,
    mapped.rows,
    read: snapshot.entries.length,
    skipped: _countByReason(mapped.skipped.values),
  );
}

/// The same after reading the box together with the files has been given up on:
/// with a [note] that says so.
@internal
DownloadsBox mapDownloadsBoxAlone(V2BoxSnapshot snapshot) =>
    _withNote(mapDownloadsBox(snapshot), v2FilesUnused);

/// What the report's note begins with when nobody read what v2's downloader had
/// written down ([V2Importer.hasReadDownloads]). The reports of people's imports
/// hold it: it stays as it is.
@internal
const String v2FilesUnused =
    'the files that say how far each download came could not be used';

DownloadsBox _withNote(DownloadsBox box, String note) => (
  summary: box.summary,
  snapshots: box.snapshots,
  records: box.records,
  gone: box.gone,
  note: note,
);

/// The mapping of the downloads box joined with the files in [folders], which
/// say how far each download came: see [joinV2Downloads]. Made in a top-level
/// function, so that the closure holds the folders and nothing else.
///
/// A box that is missing is mapped on the calling isolate, which must not wait
/// for a disk, so its files are left alone: [downloadsWithoutBox] reads them.
/// [atFiles] is told once the box is mapped and the files are next, which may
/// never answer. [join] is for a test.
@internal
DownloadsBox Function(V2BoxSnapshot snapshot) downloadsMapper(
  V2DownloadFolders folders, {
  SendPort? atFiles,
  @visibleForTesting V2Join join = joinV2Downloads,
}) =>
    (snapshot) => snapshot.outcome == BoxReadOutcome.missing
    ? mapDownloadsBox(snapshot)
    : _joinedDownloads(snapshot, folders, join, atFiles);

/// The downloads that the files in [folders] tell of by themselves, for a box
/// that is missing or can't be read ([outcome]): the finished ones, by the
/// names of their files. In a worker, which tells [atFiles] when it begins.
@internal
Future<DownloadsBox> downloadsWithoutBox(
  V2DownloadFolders folders, {
  required BoxReadOutcome outcome,
  SendPort? atFiles,
}) => Isolate.run(
  () => _joinedDownloads(
    V2BoxSnapshot(box: V2Box.downloads, outcome: outcome),
    folders,
    joinV2Downloads,
    atFiles,
  ),
  debugName: 'v2import_download_files',
);

DownloadsBox _joinedDownloads(
  V2BoxSnapshot snapshot,
  V2DownloadFolders folders,
  V2Join join,
  SendPort? atFiles,
) {
  try {
    final mapped = mapDownloads(snapshot.entries);
    atFiles?.send(null);
    final files = V2DownloadFiles(folders).read();
    final joined = join(
      titles: [
        for (final record in mapped.rows)
          (record: record, names: v2NamesOf(snapshot.entries[record.taskId])),
      ],
      records: files.records,
      look: files.look,
    );
    final unreadable = files.unreadable + files.look.unreadable;
    return _downloadsOf(
      snapshot,
      joined.rows,
      read: snapshot.entries.length + joined.withoutTitle + unreadable,
      skipped: {
        ..._countByReason(mapped.skipped.values),
        ...joined.leftOut,
        if (unreadable > 0) _unreadableFile: unreadable,
      },
      gone: joined.gone,
    );
  } on FileSystemException {
    // The system refuses the package's files. The read is made once more, as
    // when it refuses the box: it can be over a moment later.
    rethrow;
  } catch (error, stack) {
    // Nothing else here throws as far as anyone knows. If it does, the downloads
    // still come over, as they did before their files were read.
    assert(() {
      if (error is ArgumentError || error is TypeError) {
        Error.throwWithStackTrace(error, stack);
      }
      return true;
    }());
    return _withNote(
      mapDownloadsBox(snapshot),
      '$v2FilesUnused (${error.runtimeType})',
    );
  }
}

/// Why an entry of v2's package is left out. Like every reason, it holds no
/// value.
const String _unreadableFile = 'a record file or an entry that cannot be read';

/// [rows] for the importer. Records saved from an identical item share one
/// title, whose episodes JSON and hash are made once, here (1I Ruling 27): the
/// title keeps them when it is sent back, so the main isolate builds the rows
/// without making them again.
DownloadsBox _downloadsOf(
  V2BoxSnapshot snapshot,
  List<DownloadRecord> rows, {
  required int read,
  required Map<String, int> skipped,
  Set<String> gone = const {},
}) {
  final snapshots = <DownloadTitle, DownloadSnapshot>{};
  final records = <DownloadRecord>[];
  for (final record in rows) {
    final known = snapshots[record.title];
    final title = known?.title ?? record.title;
    snapshots[title] = (
      title: title,
      addedAtMs: known == null
          ? record.createdAtMs
          : math.min(known.addedAtMs, record.createdAtMs),
    );
    records.add(
      identical(title, record.title) ? record : record.withTitle(title),
    );
  }
  snapshots.keys.forEach(_makeSnapshotKey);
  return (
    summary: _summaryOf(snapshot, read: read, skipped: skipped),
    snapshots: List.unmodifiable(snapshots.values),
    records: List.unmodifiable(records),
    gone: gone,
    note: null,
  );
}

/// The extension data box: its keys and values.
@internal
typedef ExtensionBox = ({BoxSummary summary, List<(String, String)> rows});

@internal
ExtensionBox mapExtensionBox(V2BoxSnapshot snapshot) {
  final mapped = mapExtensionData(snapshot.entries);
  return (
    summary: _summaryOf(
      snapshot,
      read: snapshot.entries.length,
      skipped: _countByReason(mapped.skipped.values),
    ),
    rows: mapped.rows,
  );
}

BoxSummary _summaryOf(
  V2BoxSnapshot snapshot, {
  required int read,
  required Map<String, int> skipped,
  int repeated = 0,
}) => (
  outcome: snapshot.outcome,
  badFrames: snapshot.badFrames,
  droppedBytes: snapshot.droppedBytes,
  read: read,
  skipped: skipped,
  repeated: repeated,
);

/// How many times each reason occurs in [reasons].
Map<String, int> _countByReason(Iterable<String> reasons) {
  final counts = <String, int>{};
  for (final reason in reasons) {
    counts.update(reason, (count) => count + 1, ifAbsent: () => 1);
  }
  return counts;
}

/// The last of [rows] for each key, as whole-row replacements in the box's
/// order would leave them: only a damaged box names a key twice.
List<T> _lastOfEachKey<T>(List<T> rows, String Function(T row) keyOf) {
  final byKey = <String, T>{};
  for (final row in rows) {
    byKey[keyOf(row)] = row;
  }
  return byKey.length == rows.length ? rows : List.unmodifiable(byKey.values);
}

/// Makes [title]'s episodes JSON and hash on this isolate, where they are
/// kept.
void _makeSnapshotKey(DownloadTitle title) => title.snapshotKey;
