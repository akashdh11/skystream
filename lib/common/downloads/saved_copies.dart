/// Which saved file a film or an episode is played from, with no network (plan
/// 5A, §3): for the title's page, the player and Library. And what is known of a
/// title by its downloads alone.
library;

import 'package:collection/collection.dart' show IterableExtension;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart'
    show
        DownloadPhase,
        Episode,
        MultimediaItem,
        ProviderTitle,
        SubtitleFile,
        TitleTarget,
        downloadKeyOf,
        titleKeyOf;
import 'package:sky_data/sky_data.dart'
    show
        DataStoreException,
        DownloadFile,
        DownloadRecord,
        DownloadRecordStore,
        DownloadRow,
        downloadRowFor,
        v2PlacesOf;
import 'package:skystream/common/data/data_providers.dart'
    show downloadRecordStoreProvider;
import 'package:skystream/common/downloads/play_saved.dart' show withAddressIn;
import 'package:skystream/common/downloads/saved_files.dart';
import 'package:skystream/common/downloads/title_downloads.dart'
    show DownloadedCopy, SavedTitle;
import 'package:skystream/common/downloads/title_watch.dart' show TitleEntries;
import 'package:skystream/core/logger/app_logger.dart' show talker;

part 'saved_copies.g.dart';

/// A finished download as Library plays it: its record, what the disk says of
/// its file now, and the copy to play, which is there exactly when the file is.
typedef SavedDownload = ({
  DownloadRecord record,
  FileLook look,
  DownloadedCopy? copy,
});

/// Finds the saved copies.
class SavedCopies {
  const SavedCopies({required this._store, required this._files});

  final DownloadRecordStore _store;
  final SavedFiles _files;

  /// The saved copy of [item], or of its [episode], or null when there is none
  /// to play: nothing is saved, its file is gone or out of reach, or it isn't
  /// finished. The answer for `TitleDownloads.copyOf`. It never throws.
  ///
  /// The rows decide, by `downloadRowFor`: of several the first whose file is
  /// there. An episode that no row knows can still have a file, as after v2 was
  /// installed again. That one is looked for where v2 put it, and taken only
  /// when it is certain whose it is: the names are whole in its path, no other
  /// entry has the same place, or can have had it, and no row names the file. A
  /// file that is missed does less harm than a wrong one. So a film's is looked
  /// for only while a row from before schema 4 has its title: all that the path
  /// says is that title, and a remake has the same. And while there is no row at
  /// all, nobody looks for any: see [_nothingIsSaved].
  Future<DownloadedCopy?> copyOf(
    MultimediaItem item, [
    Episode? episode,
  ]) async {
    try {
      if (await _nothingIsSaved()) return null;
      final key = downloadKeyOf(item, episode);
      // The entry that the key is of: a film has none, and the only one of a
      // series can go unsaid.
      final entry = key.episode == null
          ? null
          : episode ?? item.episodes!.single;
      final rows = [
        for (final row in await _store.rowsOf(key.title))
          // One without a phase says nothing until Library has looked for its
          // file (`SavedRows`).
          if (row.phase != null) row,
      ];
      final own = <DownloadRow>[];
      for (
        var row = downloadRowFor(rows, key, entry);
        row != null;
        row = downloadRowFor(rows, key, entry)
      ) {
        own.add(row);
        rows.remove(row);
      }
      if (own.isNotEmpty) return await _firstThere(own);
      final canHaveOne = entry != null || await _store.hasOldOf(item.title);
      return canHaveOne ? await _whereV2PutIt(item, entry) : null;
    } on DataStoreException catch (error) {
      talker.warning('Downloads: no saved copy could be looked for: $error');
      return null;
    }
  }

  /// The title behind [target] as its downloads kept it, the answer for
  /// `TitleDownloads.savedTitle`. It never throws.
  ///
  /// Of the finished downloads whose file isn't gone, the one that was made last says
  /// what the title is: its list is the newest, whenever its file was done. One whose
  /// list has nothing of what was saved is passed over. A file that was removed
  /// outside the app keeps no page alive. One whose folder
  /// can't be reached, or hasn't answered [_soon], counts as there, as the title's
  /// page shows it (`TitleWatch`).
  Future<SavedTitle?> titleOf(TitleTarget target) async {
    final key = switch (target) {
      ProviderTitle(:final address) => address,
      _ => titleKeyOf(target),
    };
    if (key == null) return null;
    try {
      final rows = await _store.rowsOf(key);
      final done = [
        for (final row in rows)
          if (row.phase == DownloadPhase.done) row,
      ];
      if (done.isEmpty) return null;
      final looks = await _files.look([
        for (final row in done) ?row.file,
      ], within: _soon);
      bool isGone(DownloadRow row) =>
          row.phase == DownloadPhase.done &&
          (row.file == null || looks[row.file] is FileGone);
      final there = done.whereNot(isGone).sorted((a, b) {
        final byTime = b.createdAtMs.compareTo(a.createdAtMs);
        return byTime != 0 ? byTime : a.taskId.compareTo(b.taskId);
      });
      for (final row in there) {
        final record = await _store.record(row.taskId);
        if (record == null) continue;
        final item = record.title
            // The address can hold a person's key, and is nobody's business here.
            .withStreamAddon(null)
            .toItem()
            .copyWith(url: key);
        final isListed = item.episodes != null;
        final episodes = isListed
            ? TitleEntries(item).finishedAmong(rows, gone: isGone)
            : _unlisted(there, key);
        final isAnother =
            isListed || there.any((it) => it.key?.episode != null);
        // Its list no longer has what was saved of it.
        if (episodes.isEmpty && isAnother) continue;
        return (item: item, episodes: List<Episode>.unmodifiable(episodes));
      }
    } on DataStoreException catch (error) {
      talker.warning('Downloads: a saved title was not read: $error');
    }
    return null;
  }

  /// The episodes that [rows] are of, whose title, saved as [key], came without a
  /// list: by season and number, the Specials last.
  static List<Episode> _unlisted(List<DownloadRow> rows, String key) {
    final byId = <String, Episode>{
      for (final row in rows)
        if ((row.key?.episode, row.episode) case (final id?, final saved?))
          id: withAddressIn(key, saved.toEpisode()),
    };
    int seasonOf(Episode it) => it.season > 0 ? it.season : 1 << 30;
    return byId.values.sorted((a, b) {
      final bySeason = seasonOf(a).compareTo(seasonOf(b));
      return bySeason != 0 ? bySeason : a.episode.compareTo(b.episode);
    });
  }

  /// The finished download of [taskId], to play it from Library, or null when
  /// there is none any more, or it isn't finished.
  Future<SavedDownload?> download(String taskId) async {
    final record = await _store.record(taskId);
    if (record == null || record.phase != DownloadPhase.done) return null;
    final looks = await _files.look(_filesOf(record));
    return (
      record: record,
      look: record.file == null
          ? const FileGone()
          : looks[record.file] ?? const FileOutOfReach(),
      copy: _copyIn(record, looks),
    );
  }

  /// Whether [copyOf] ends here, before it has asked for a folder or a file: for
  /// somebody who never downloads, a press on Play costs one question to the
  /// database.
  Future<bool> _nothingIsSaved() => _store.isEmpty();

  /// The first of [rows] whose file is there. One that isn't finished has half a
  /// film at most.
  Future<DownloadedCopy?> _firstThere(List<DownloadRow> rows) async {
    final records = [
      for (final row in rows)
        if (row.phase == DownloadPhase.done) ?await _store.record(row.taskId),
    ];
    final looks = await _files.look(records.expand(_filesOf), saysGone: false);
    for (final record in records) {
      if (_copyIn(record, looks) case final copy?) return copy;
    }
    return null;
  }

  /// The file that no row names, of [item] or its [entry], where v2's rule puts
  /// it. Nothing says that there is one, so a press on Play waits only
  /// [_briefly] for it.
  Future<DownloadedCopy?> _whereV2PutIt(
    MultimediaItem item,
    Episode? entry,
  ) async {
    final folders = await _files.folders();
    final places = v2PlacesOf(
      item,
      entry,
      folders.ofV2,
      documents: folders.documents,
    );
    if (!places.titleIsWhole || !places.episodeIsWhole || places.isShared) {
      return null;
    }
    final looks = await _files.look(
      places.files,
      within: _briefly,
      saysGone: false,
    );
    for (final file in places.files) {
      if (looks[file] case FileThere(:final path)) {
        return await _isNamed(file) ? null : DownloadedCopy(path: path);
      }
    }
    return null;
  }

  /// Whether a row names [file], one that is being removed too: its file is
  /// about to go.
  Future<bool> _isNamed(DownloadFile file) async =>
      (await _store.othersWith(file)).isNotEmpty ||
      (await _store.removing()).any((row) => row.file == file);

  static List<DownloadFile> _filesOf(DownloadRecord record) => [
    ?record.file,
    for (final side in record.sideFiles) side.file,
  ];

  /// The copy that [record] is of by [looks], with the subtitles that are there,
  /// or null when its file isn't.
  static DownloadedCopy? _copyIn(
    DownloadRecord record,
    Map<DownloadFile, FileLook> looks,
  ) => switch (looks[record.file]) {
    FileThere(:final path) => DownloadedCopy(
      path: path,
      streamAddonUrl: record.title.streamAddonUrl,
      subtitles: [
        for (final side in record.sideFiles)
          if (looks[side.file] case FileThere(:final path))
            SubtitleFile(url: path, label: side.label, lang: side.lang),
      ],
    ),
    _ => null,
  };
}

/// Long enough for a disk that turns, and too short to be felt as waiting.
const Duration _briefly = Duration(milliseconds: 400);

/// How long a page that has nothing else to show waits for the disk.
const Duration _soon = Duration(seconds: 1);

/// The app's one [SavedCopies].
@Riverpod(keepAlive: true)
SavedCopies savedCopies(Ref ref) => SavedCopies(
  store: ref.watch(downloadRecordStoreProvider),
  files: ref.watch(savedFilesProvider),
);
