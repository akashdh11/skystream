/// The library of somebody who has had the app for years, for Library's device
/// tests (plan 5A, task 5A-11): downloads with real files, bookmarks and a
/// history, written through the app's own stores.
///
/// Every title is made up, every address is on an `.invalid` host, and the
/// pictures are the suite's own server's.
library;

import 'dart:convert' show utf8;
import 'dart:io';
import 'dart:isolate' show Isolate;
import 'dart:typed_data' show Uint8List;

import 'package:path/path.dart' as p;
import 'package:sky_core/sky_core.dart'
    show
        DownloadPhase,
        DownloadProblem,
        Episode,
        MultimediaContentType,
        MultimediaItem;
import 'package:sky_data/sky_data.dart'
    show
        Bookmark,
        BookmarkStore,
        DownloadFile,
        DownloadRecord,
        DownloadRecordStore,
        DownloadSideFile,
        HistoryEntry,
        HistoryStore;

import 'plain_film.dart';

/// How much there is of everything.
enum LibrarySize {
  /// A keen person's.
  usual(shows: 40, episodes: 500, films: 20, bookmarks: 60, history: 300),

  /// More than anybody should have.
  big(shows: 100, episodes: 1900, films: 100, bookmarks: 3000, history: 1000);

  const LibrarySize({
    required this.shows,
    required this.episodes,
    required this.films,
    required this.bookmarks,
    required this.history,
  });

  final int shows;

  /// The episodes of all [shows] together.
  final int episodes;
  final int films;
  final int bookmarks;
  final int history;

  int get downloads => episodes + films;
}

/// The library that [LibrarySeed.plant] has written, and what a test asks for by
/// name.
final class LibrarySeed {
  const LibrarySeed._({
    required this.size,
    required this.folder,
    required this.playable,
    required this.gone,
    required this.shared,
    required this.phases,
  });

  /// Writes a library of [size] into the three stores, and its files into
  /// [folder], a folder of the test's own.
  ///
  /// The newest downloads are a show called [playableShow], all of it finished,
  /// whose first two episodes can be played and have subtitles beside them. Every
  /// other finished download has a small file that is no film. In both sizes
  /// there is every phase, a problem of each kind, a finished download whose file
  /// has gone, two that share one file, and names in Hindi, in Arabic and of 300
  /// letters.
  ///
  /// [pictures] is the address of the suite's server, or '' for titles without
  /// pictures; it has [pictureCount] of them. [nowMs] is the time everything was
  /// added before.
  static Future<LibrarySeed> plant({
    required DownloadRecordStore downloads,
    required BookmarkStore bookmarks,
    required HistoryStore history,
    required Directory folder,
    required int nowMs,
    LibrarySize size = LibrarySize.usual,
    String pictures = '',
    int pictureCount = 50,
  }) async {
    String picture(int i) =>
        pictures.isEmpty ? '' : '$pictures/poster/${i % pictureCount}.png';
    final records = _records(size, folder, nowMs, picture);
    await _writeFiles(records);
    // The stores write one after the other whoever asks, so there is nothing to
    // gain from asking for all at once, and a turn between them lets a test's
    // frames through.
    for (final record in records) {
      await downloads.save(record);
    }
    for (var i = 0; i < size.bookmarks; i++) {
      await bookmarks.add(
        Bookmark(
          url: 'https://films.invalid/title/$i',
          title: _nameOf(i, 'Bookmark'),
          posterUrl: picture(i),
          contentType: i.isEven ? 'movie' : 'series',
          provider: 'sample.provider.alpha',
          addedAtMs: nowMs - i * _minute,
        ),
      );
    }
    for (var i = 0; i < size.history; i++) {
      final url = 'https://films.invalid/watched/$i';
      await history.saveProgress(
        HistoryEntry(
          titleUrl: url,
          title: _nameOf(i, 'Watched'),
          posterUrl: picture(i),
          contentType: i.isEven ? 'movie' : 'series',
          provider: 'sample.provider.alpha',
          positionMs: 10 * _minute,
          durationMs: 90 * _minute,
          updatedAtMs: nowMs - i * _minute,
        ),
      );
      // Every tenth was watched to its end.
      if (i % 10 == 9) await history.finish(url, atMs: nowMs - i * _minute);
    }
    final phases = <DownloadPhase, int>{};
    for (final record in records) {
      phases.update(record.phase!, (count) => count + 1, ifAbsent: () => 1);
    }
    return LibrarySeed._(
      size: size,
      folder: folder,
      playable: [for (final record in records.take(2)) record.taskId],
      gone: _taskOf(_goneAt),
      shared: [_taskOf(_sharedAt), _taskOf(_sharedAt + 1)],
      phases: phases,
    );
  }

  /// The show whose first two episodes can be played, first in the list.
  static const String playableShow = 'Glass Harbor';

  final LibrarySize size;

  /// Where the files are.
  final Directory folder;

  /// The ids of the two downloads that can be played, one after the other.
  final List<String> playable;

  /// The id of the finished download whose file has gone.
  final String gone;

  /// The ids of the two finished downloads that share one file.
  final List<String> shared;

  /// How many downloads there are of each phase.
  final Map<DownloadPhase, int> phases;
}

const int _minute = 60000;

/// How long a file is that is no film.
const int _fileBytes = 1000;

/// The places of the two finished downloads that are out of the common, counted
/// from the newest: both are the first show's.
const int _goneAt = 2, _sharedAt = 3;

/// How the first films stand, one of each phase that isn't done and one of each
/// problem, and after them the first episodes of the second show, so that a show
/// is in two sections at once.
const List<(DownloadPhase, DownloadProblem?)> _unfinished = [
  (DownloadPhase.running, null),
  (DownloadPhase.running, null),
  (DownloadPhase.starting, null),
  (DownloadPhase.queued, null),
  (DownloadPhase.queued, null),
  (DownloadPhase.waiting, DownloadProblem.noNetwork),
  (DownloadPhase.paused, null),
  (DownloadPhase.failed, DownloadProblem.noSpace),
  (DownloadPhase.failed, DownloadProblem.noPermission),
  (DownloadPhase.failed, DownloadProblem.siteBusy),
  (DownloadPhase.failed, DownloadProblem.linkExpired),
  (DownloadPhase.failed, DownloadProblem.noLink),
  (DownloadPhase.failed, DownloadProblem.unsupported),
  (DownloadPhase.failed, DownloadProblem.tooLarge),
  (DownloadPhase.failed, DownloadProblem.other),
  (DownloadPhase.waiting, DownloadProblem.debridFetches),
  (DownloadPhase.failed, DownloadProblem.debridSignIn),
  (DownloadPhase.failed, DownloadProblem.debridAccount),
];

String _taskOf(int place) => 'seed-$place';

/// The name of the [i]th title, most of them plain, and one in ten as people
/// really meet them: in Hindi, in Arabic, and far too long.
String _nameOf(int i, String plain) => switch (i % 30) {
  7 => 'काँच का बंदरगाह $i',
  17 => 'ميناء الزجاج $i',
  27 => '$plain $i ${'and the very long way home ' * 12}'.substring(0, 300),
  _ => '$plain $i',
};

/// The downloads, the newest first: the shows, then the films.
List<DownloadRecord> _records(
  LibrarySize size,
  Directory folder,
  int nowMs,
  String Function(int i) picture,
) {
  final records = <DownloadRecord>[];
  void add(
    MultimediaItem item,
    Episode? episode,
    String path, [
    (DownloadPhase, DownloadProblem?) stands = (DownloadPhase.done, null),
  ]) {
    final place = records.length;
    final (phase, problem) = stands;
    final isDone = phase == DownloadPhase.done;
    final isPlayable = place < 2;
    final file = p.join(folder.path, '$path.${isPlayable ? 'mp4' : 'mkv'}');
    final createdAtMs = nowMs - place * _minute;
    records.add(
      DownloadRecord.of(
        taskId: _taskOf(place),
        item: item,
        episode: episode,
        createdAtMs: createdAtMs,
        phase: phase,
        problem: problem,
        file: DownloadFile(
          // The second of the two has the first one's.
          place == _sharedAt + 1 ? records[_sharedAt].file!.path : file,
        ),
        totalBytes: isPlayable
            ? plainFilmBytes
            : isDone
            ? _fileBytes
            : 1400000000,
        receivedBytes: switch (phase) {
          DownloadPhase.running => 420000000,
          DownloadPhase.waiting || DownloadPhase.paused => 900000000,
          _ => null,
        },
        finishedAtMs: isDone ? createdAtMs + _minute : null,
        sideFiles: [
          if (isPlayable)
            DownloadSideFile(
              file: DownloadFile(p.setExtension(file, '.en.srt')),
              label: 'English',
              lang: 'en',
            ),
        ],
      ),
    );
  }

  for (var show = 0; show < size.shows; show++) {
    // What doesn't divide goes to the first shows.
    final count =
        size.episodes ~/ size.shows +
        (show < size.episodes % size.shows ? 1 : 0);
    final episodes = [
      for (var i = 1; i <= count; i++)
        Episode(
          name: 'Part $i',
          url: 'https://films.invalid/show/$show/episode/$i',
          posterUrl: '',
          season: 1,
          episode: i,
        ),
    ];
    final item = MultimediaItem(
      title: show == 0
          ? LibrarySeed.playableShow
          : _nameOf(show, 'Sample Show'),
      url: 'https://films.invalid/show/$show',
      posterUrl: picture(show),
      contentType: MultimediaContentType.series,
      provider: 'sample.provider.alpha',
      episodes: episodes,
    );
    for (final (i, episode) in episodes.indexed) {
      final path = p.join('show-$show', 'part-${i + 1}');
      add(
        item,
        episode,
        path,
        show == 1 && i < 2 ? _unfinished[i] : (DownloadPhase.done, null),
      );
    }
  }
  for (var film = 0; film < size.films; film++) {
    add(
      MultimediaItem(
        title: _nameOf(film, 'Sample Film'),
        url: 'https://films.invalid/film/$film',
        posterUrl: picture(size.shows + film),
        contentType: MultimediaContentType.movie,
        provider: 'sample.provider.alpha',
      ),
      null,
      p.join('film-$film', 'film'),
      film < _unfinished.length
          ? _unfinished[film]
          : (DownloadPhase.done, null),
    );
  }
  return records;
}

/// Writes the files of the finished ones of [records], but for the one that has
/// gone, away from the app's isolate.
Future<void> _writeFiles(List<DownloadRecord> records) {
  final films = <String>{}, small = <String>{}, subtitles = <String>{};
  for (final (place, record) in records.indexed) {
    if (record.phase != DownloadPhase.done || place == _goneAt) continue;
    (place < 2 ? films : small).add(record.file!.path);
    subtitles.addAll([for (final side in record.sideFiles) side.file.path]);
  }
  return Isolate.run(() {
    void write(String path, List<int> bytes) => File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    final film = plainFilm();
    for (final path in films) {
      write(path, film);
    }
    final bytes = Uint8List(_fileBytes);
    for (final path in small) {
      write(path, bytes);
    }
    for (final path in subtitles) {
      write(path, utf8.encode(_subtitle));
    }
  });
}

/// A subtitle of the films that can be played.
const String _subtitle = '''
1
00:00:01,000 --> 00:00:39,000
The harbor is quiet tonight.
''';
