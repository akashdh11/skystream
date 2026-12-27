// Plan 4D (Task 4D-2a): what is known of a title now is more than it was, and
// none of it may make what the history and the bookmarks store larger.
import 'dart:convert' show jsonEncode;

import 'package:clock/clock.dart' show Clock, withClock;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show MultimediaItem, TmdbKind;
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/extensions/metadata_titles.dart';

import '../../app/support/test_preferences.dart' show testPreferences;
import '../../support/v2/v2_view_of_the_stores.dart';

/// A series' details of a usual length: 400 letters of text, three genres and
/// four seasons.
final _details = TmdbTitleDetails(
  kind: TmdbKind.tv,
  id: 1001,
  title: 'A Series of a Usual Name',
  overview: 'A made-up text. ' * 25,
  posterUrl: 'https://image.tmdb.org/t/p/w500/${'p' * 27}.jpg',
  backdropUrl: 'https://image.tmdb.org/t/p/w1280/${'b' * 27}.jpg',
  logoUrl: 'https://image.tmdb.org/t/p/w500/${'l' * 27}.png',
  genres: const ['Drama', 'Mystery', 'Sci-Fi & Fantasy'],
  releaseDate: DateTime.utc(2022, 2, 17),
  voteAverage: 8.4,
  imdbId: 'tt11280740',
  seasons: [
    for (var number = 1; number <= 4; number++)
      TmdbSeasonSummary(number: number, episodeCount: 10),
  ],
);

/// The same with all that its page says: 30 people and 12 videos.
final _page = TmdbTitlePage(
  details: _details,
  status: 'Returning Series',
  runtimeMinutes: 50,
  certificates: const {'US': 'TV-MA'},
  nextEpisode: TmdbEpisode(
    season: 4,
    number: 3,
    airDate: DateTime.utc(2027, 1, 14),
  ),
  cast: [
    for (var n = 0; n < 30; n++)
      TmdbCastMember(
        name: 'Some Person $n',
        part: 'Some Part $n',
        photoUrl: 'https://image.tmdb.org/t/p/w185/${'c' * 27}.jpg',
      ),
  ],
  videos: [
    for (var n = 0; n < 12; n++)
      TmdbVideo(key: 'video-key-$n', type: 'Trailer'),
  ],
);

/// Every row of the database once [item] is bookmarked and an episode of it has
/// been played, as JSON. The marks of what was changed are left out: they hold
/// the time, and nothing of a title.
Future<String> _rowsOf(MultimediaItem item) =>
    withClock(Clock.fixed(DateTime(2026, 12, 22)), () async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final storage = V2ViewOfTheStores(
        prefs: await testPreferences(),
        history: HistoryStore(db),
        episodeWatch: EpisodeWatchStore(db),
        bookmarks: BookmarkStore(db),
        downloads: DownloadRecordStore(db),
        searchHistory: SearchHistoryStore(db),
        extensionData: ExtensionDataStore(db),
        trackerSync: TrackerSyncStore(db),
        clock: () => DateTime(2026, 12, 22),
      );
      await storage.addToLibrary(item);
      await storage.saveProgress(
        item,
        60000,
        3000000,
        lastEpisodeUrl: 'tmdb:tv:1001:4:2',
        season: 4,
        episode: 2,
        episodeTitle: 'An Episode',
      );
      return jsonEncode({
        for (final table in db.allTables)
          if (table != db.changeMarks)
            table.actualTableName: [
              for (final row
                  in await db
                      .customSelect('SELECT * FROM "${table.actualTableName}"')
                      .get())
                row.data,
            ],
      });
    });

void main() {
  test(
    'the history and a bookmark store the same of a title as before',
    () async {
      final before = tmdbItemOf(_details);
      final now = tmdbPageItemOf(_page);
      expect(
        jsonEncode(now.toJson()).length,
        greaterThan(jsonEncode(before.toJson()).length * 3),
        reason: 'the item itself has grown',
      );
      final stored = await _rowsOf(now);
      expect(stored, await _rowsOf(before));
      expect(stored, contains('A Series of a Usual Name'));
    },
  );
}
