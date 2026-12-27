import 'package:meta/meta.dart';
import 'package:sky_core/sky_core.dart';

import 'download_file.dart';
import 'download_models.dart';

/// A download as a list shows it. It leaves out what can be long: the title's
/// stored episodes, the link and the side files. `DownloadRecordStore.record`
/// reads the whole [DownloadRecord].
///
/// `DownloadRecordStore` makes it. Equality covers every field.
@immutable
final class DownloadRow {
  const DownloadRow({
    required this.taskId,
    this.key,
    required this.titleUrl,
    required this.title,
    required this.posterUrl,
    required this.contentType,
    this.provider,
    this.tmdbId,
    this.source,
    this.addonUrl,
    this.addonType,
    this.episode,
    this.phase,
    this.problem,
    this.file,
    this.totalBytes,
    this.receivedBytes,
    this.isSizeGuess = false,
    this.hasNoLink = false,
    required this.createdAtMs,
    this.finishedAtMs,
  });

  /// What every change of the store goes by: two rows can have one [key].
  final String taskId;

  /// The download's id, or null for a row from before schema 4, which has none
  /// until it is saved again.
  final DownloadKey? key;

  /// The title's address, `''` for one that v2 saved from a TMDB or an AniList
  /// page.
  final String titleUrl;

  /// The title's name.
  final String title;
  final String posterUrl;
  final MultimediaContentType contentType;
  final String? provider;
  final int? tmdbId;

  /// `MultimediaItem.source`, with [addonUrl] and [addonType]: what opens the
  /// title of an add-on.
  final String? source;

  /// Can hold a person's key: never show it, or put it into a log.
  final String? addonUrl;
  final String? addonType;

  /// The entry it was saved from: its name, address, numbers, poster and dub,
  /// and whether its number was only its place in the list. v2 saved one with a
  /// film too, so [key] says whether it is an episode.
  final DownloadEpisode? episode;

  /// How far it has come, or null for a row that v2's storage calls wrote, and
  /// for one from before schema 4.
  final DownloadPhase? phase;

  /// Why it failed or waits, when that is known. Any other phase has none.
  final DownloadProblem? problem;

  /// Its file, or for one that isn't done the place it is going to. Null when
  /// there is none, or nobody knows it.
  final DownloadFile? file;
  final int? totalBytes;
  final int? receivedBytes;

  /// Whether [totalBytes] is a guess: its link leads to a stream (`stream` in
  /// [DownloadLink.data]), and nobody knows how large that is before it is
  /// there.
  final bool isSizeGuess;

  /// Whether nobody knows yet where its film comes from: it has no link, or only
  /// what that is to be like (`like` in [DownloadLink.data]). One that is done
  /// needs none any more.
  final bool hasNoLink;
  final int createdAtMs;

  /// When it was done. Every finished one has it, and no other.
  final int? finishedAtMs;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DownloadRow &&
          other.taskId == taskId &&
          other.key == key &&
          other.titleUrl == titleUrl &&
          other.title == title &&
          other.posterUrl == posterUrl &&
          other.contentType == contentType &&
          other.provider == provider &&
          other.tmdbId == tmdbId &&
          other.source == source &&
          other.addonUrl == addonUrl &&
          other.addonType == addonType &&
          other.episode == episode &&
          other.phase == phase &&
          other.problem == problem &&
          other.file == file &&
          other.totalBytes == totalBytes &&
          other.receivedBytes == receivedBytes &&
          other.isSizeGuess == isSizeGuess &&
          other.hasNoLink == hasNoLink &&
          other.createdAtMs == createdAtMs &&
          other.finishedAtMs == finishedAtMs;

  @override
  int get hashCode => Object.hashAll([
    taskId,
    key,
    titleUrl,
    title,
    posterUrl,
    contentType,
    provider,
    tmdbId,
    source,
    addonUrl,
    addonType,
    episode,
    phase,
    problem,
    file,
    totalBytes,
    receivedBytes,
    isSizeGuess,
    hasNoLink,
    createdAtMs,
    finishedAtMs,
  ]);

  /// Without any address, and so without [key], which can be made of one.
  @override
  String toString() =>
      'DownloadRow($taskId, title: $title, episode: ${episode?.name}, '
      'phase: ${phase?.name}, problem: ${problem?.name}, file: $file, '
      'bytes: $receivedBytes of ${isSizeGuess ? 'about ' : ''}$totalBytes, '
      'createdAtMs: $createdAtMs, '
      'finishedAtMs: $finishedAtMs)';
}

/// A download that is being removed, with what has to go before its row does:
/// its files, and with [DownloadLink.holdsV2Task] the task that v2's downloader
/// still has. [DownloadRecord.createdAtMs] says whether a file at the place of
/// one that isn't done can be its own, and `finishedAtMs`, null where nobody
/// knows it, the same of one that is done. What was written there until
/// [DownloadLink.foreignUntilMs], or is as large as [DownloadLink.foreignBytes],
/// is some other film. [DownloadRecord.link] says whether it ever had one.
typedef DownloadRemoval = ({
  String taskId,
  DownloadPhase? phase,
  int createdAtMs,
  int? finishedAtMs,
  DownloadFile? file,
  List<DownloadSideFile> sideFiles,
  DownloadLink? link,
  bool holdsV2Task,
  int? foreignUntilMs,
  int? foreignBytes,
});

/// Another download at the place of a file: how far it is, and the file as its
/// row spells it.
typedef DownloadNamesake = ({
  String taskId,
  DownloadPhase? phase,
  DownloadFile file,
});

/// One of v2's downloads that isn't done: the link that the import gave its row,
/// which holds the task of v2's downloader, and whether that task had failed.
typedef V2Waiting = ({String taskId, DownloadLink link, bool hasFailed});

/// A download that is done: where its film is, and since when.
typedef V2Finished = ({String taskId, DownloadFile file, int? atMs});

/// The film of one of [V2Waiting], once it is there and whole.
typedef V2Arrival = ({
  String taskId,

  /// The file, as a row keeps it.
  DownloadFile file,

  /// Its full path today.
  String path,
  int bytes,
  int writtenAtMs,

  /// The finished downloads that had their film there. It is gone: this one was
  /// written over it.
  List<String> writtenOver,
});

/// The row of [rows] that is the download of the entry [episode] of a title,
/// whose id today is [key] (`downloadKeyOf`), or null when it isn't saved.
/// [rows] are those of the title (`DownloadRecordStore.rowsOf`); a row of
/// another one never fits.
///
/// A row keeps the id it was saved with, and a title's list changes: a second
/// dub that turns up gives the first one another id on its page. So a row is
/// the entry's when the ids are the same, or when the title, the season, the
/// number, the dub and the name all are. When an entry's name and its id have
/// both changed, its row isn't found: a download that is missed does less harm
/// than a wrong one.
///
/// A film goes by its id alone. An entry without a number of its own
/// (`Episode.hasNumber`) has its address, its name and its dub for an id, so a
/// row that was saved with the same three is its row, whatever id it has: v2
/// counted such a number and didn't say so. The number itself counts only when
/// it is the provider's on both sides. Where it is a place in the list, the
/// newest entry is always the first: it would get the file of the one before.
///
/// Of several rows, one with the same id wins, then a finished one, then the
/// newest. Whoever finds the file of that one gone asks again without it.
DownloadRow? downloadRowFor(
  Iterable<DownloadRow> rows,
  DownloadKey key, [
  Episode? episode,
]) {
  DownloadRow? best;
  for (final row in rows) {
    if (!_isOf(row, key, episode)) continue;
    if (best == null || _wins(row, best, key)) best = row;
  }
  return best;
}

/// The rows of one title, for whoever asks for many of its entries: [rowFor]
/// answers as [downloadRowFor] does, but looks only at the rows that can be the
/// entry's. With a thousand entries and as many rows, that saves a million
/// looks.
final class DownloadRowIndex {
  DownloadRowIndex(Iterable<DownloadRow> rows) {
    for (final row in rows) {
      if (row.key case final key?) (_byKey[key] ??= []).add(row);
      if (row.episode case final saved?) {
        final DownloadEpisode(:name, :url, :dubStatus) = saved;
        (_byNumber[(saved.season, saved.episode, name, dubStatus)] ??= []).add(
          row,
        );
        (_byAddress[(url, name, dubStatus)] ??= []).add(row);
      }
    }
  }

  final Map<DownloadKey, List<DownloadRow>> _byKey = {};
  final Map<(int, int, String, DubStatus), List<DownloadRow>> _byNumber = {};
  final Map<(String, String, DubStatus), List<DownloadRow>> _byAddress = {};

  /// The row that is the download of the entry [episode], whose id today is
  /// [key], or null when it isn't saved.
  DownloadRow? rowFor(DownloadKey key, [Episode? episode]) {
    final alike = switch (episode) {
      null => null,
      Episode(hasNumber: true, :final name, :final dubStatus) =>
        _byNumber[(episode.season, episode.episode, name, dubStatus)],
      Episode(:final url, :final name, :final dubStatus) =>
        _byAddress[(url, name, dubStatus)],
    };
    final same = _byKey[key];
    if (same == null && alike == null) return null;
    return downloadRowFor([...?same, ...?alike], key, episode);
  }
}

bool _isOf(DownloadRow row, DownloadKey key, Episode? episode) {
  if (row.key == key) return true;
  if (row.key?.title != key.title || key.episode == null) return false;
  final saved = row.episode;
  if (saved == null ||
      episode == null ||
      saved.dubStatus != episode.dubStatus ||
      saved.name != episode.name) {
    return false;
  }
  return episode.hasNumber
      ? !saved.numberIsPlace &&
            saved.season == episode.season &&
            saved.episode == episode.episode
      : saved.url.isNotEmpty && saved.url == episode.url;
}

/// Whether [row] is to be taken rather than [other]. The task ids settle a tie,
/// so that the order of the rows never does.
bool _wins(DownloadRow row, DownloadRow other, DownloadKey key) {
  final sameId = row.key == key;
  if (sameId != (other.key == key)) return sameId;
  final isDone = row.phase == DownloadPhase.done;
  if (isDone != (other.phase == DownloadPhase.done)) return isDone;
  if (row.createdAtMs != other.createdAtMs) {
    return row.createdAtMs > other.createdAtMs;
  }
  return row.taskId.compareTo(other.taskId) < 0;
}
