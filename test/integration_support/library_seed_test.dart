// LibrarySeed (plan 5A, task 5A-11: integration_test/support/library_seed.dart)
// on the host: Library's device tests measure and press what it writes, so it
// has to be what it says, on the disk too.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DownloadPhase, DownloadProblem;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, BookmarkStore, DownloadRecordStore, HistoryStore;

import '../../integration_test/support/library_seed.dart';

void main() {
  for (final size in LibrarySize.values) {
    group('the ${size.name} library', () {
      late AppDatabase db;
      late DownloadRecordStore downloads;
      late BookmarkStore bookmarks;
      late HistoryStore history;
      late Directory folder;
      late LibrarySeed seed;

      setUpAll(() async {
        folder = Directory.systemTemp.createTempSync('library_seed_');
        db = AppDatabase.memory();
        downloads = DownloadRecordStore(db);
        bookmarks = BookmarkStore(db);
        history = HistoryStore(db);
        seed = await LibrarySeed.plant(
          downloads: downloads,
          bookmarks: bookmarks,
          history: history,
          folder: folder,
          nowMs: DateTime.utc(2026, 12, 22).millisecondsSinceEpoch,
          size: size,
          pictures: 'http://127.0.0.1:1',
        );
      });
      tearDownAll(() async {
        await db.close();
        folder.deleteSync(recursive: true);
      });

      test('has as many of everything as it says', () async {
        final rows = await downloads.watchList().first;
        expect(rows, hasLength(size.downloads));
        expect(
          rows.map((row) => row.titleUrl).toSet(),
          hasLength(size.shows + size.films),
        );
        expect(await bookmarks.watchCount().first, size.bookmarks);
        final watched = await history.watchAll(limit: size.history + 1).first;
        expect(watched, hasLength(size.history));
        expect(
          watched.where((title) => title.isFinished),
          hasLength(size.history ~/ 10),
        );
      });

      test('has every phase and every problem', () async {
        final rows = await downloads.watchList().first;
        expect({
          for (final row in rows) row.phase,
        }, DownloadPhase.values.toSet());
        expect({
          for (final row in rows) ?row.problem,
        }, DownloadProblem.values.toSet());
        for (final MapEntry(key: phase, value: count) in seed.phases.entries) {
          expect(rows.where((row) => row.phase == phase), hasLength(count));
        }
      });

      test('has a file for each finished one, but for the one that is gone, '
          'and two with one', () async {
        final rows = await downloads.watchList().first;
        final missing = <String>[];
        final byPath = <String, List<String>>{};
        for (final row in rows) {
          if (row.phase != DownloadPhase.done) continue;
          final file = File(row.file!.path);
          (byPath[file.path] ??= []).add(row.taskId);
          if (!file.existsSync()) {
            missing.add(row.taskId);
          } else {
            expect(file.lengthSync(), row.totalBytes, reason: row.taskId);
          }
        }
        expect(missing, [seed.gone]);
        expect(
          byPath.values
              .where((tasks) => tasks.length > 1)
              .map((tasks) => tasks.toSet()),
          [seed.shared.toSet()],
        );
      });

      test('starts with a finished show whose first two play, each with its '
          'subtitles', () async {
        final rows = await downloads.watchList().first;
        expect([for (final row in rows.take(2)) row.taskId], seed.playable);
        final show = rows.where((row) => row.titleUrl == rows.first.titleUrl);
        expect(show.first.title, LibrarySeed.playableShow);
        expect(show.map((row) => row.phase).toSet(), {DownloadPhase.done});
        for (final task in seed.playable) {
          final side = (await downloads.record(task))!.sideFiles.single;
          expect(File(side.file.path).readAsStringSync(), contains('harbor'));
        }
      });

      test('has names as people meet them', () async {
        final rows = await downloads.watchList().first;
        final names = {for (final row in rows) row.title};
        expect(names.where((name) => name.length == 300), isNotEmpty);
        expect(names.where((name) => name.contains('काँच')), isNotEmpty);
        expect(names.where((name) => name.contains('ميناء')), isNotEmpty);
      });
    });
  }
}
