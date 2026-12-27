/// The history group of the storage contract: what a save gives back for a
/// movie and for a series, the `EP_` fallbacks and the season/episode fallback
/// (the resume position of an episode the player asks about), the same as one
/// place with the time it was stored, updates, the
/// cascade of a removal, the 21 fields of a row, the order of the list, and URLs
/// of 250, 251 and 300 characters end to end.
library;

import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/core/storage/storage_service.dart' show StoredPlace;

import '../../../support/v2/v2_storage_service.dart';
import 'support.dart';

/// The 21 fields of a title's row in `getWatchHistory()`.
const List<String> _historyKeys = <String>[
  'title',
  'url',
  'posterUrl',
  'bannerUrl',
  'description',
  'contentType',
  'provider',
  'tmdbId',
  'imdbId',
  'source',
  'addonUrl',
  'addonType',
  'position',
  'duration',
  'lastStreamUrl',
  'lastEpisodeUrl',
  'season',
  'episode',
  'episodeTitle',
  'episodePosterUrl',
  'timestamp',
];

/// The URLs of [rows] as `getWatchHistory()` lists them: newest first, and the
/// rows of one timestamp by ascending URL.
///
/// v2 stamps `DateTime.now()`, so titles saved one after another can share a
/// millisecond, and a tie has no order of its own: this supplies one.
///
/// Ascending URL is v2's own order for ties only for at most 33 rows whose URLs
/// are up to 250 characters long. v2 walks the rows in Hive's key order (the
/// URL, or its md5 above 250 characters) and sorts them by time with Dart's
/// `List.sort`, which keeps the order of equal elements for up to 33 of them
/// and may reorder them above that. Ascending URL is also the rule the new
/// store documents (`HistoryStore`: rows of one time come in ascending URL
/// order). Do not reuse this beyond that range: v2 itself does not give the
/// order there, so a test that expects it fails on Hive.
List<String> _newestFirstByUrl(List<Map<String, dynamic>> rows) {
  final sorted = [...rows]
    ..sort((a, b) {
      final byTime = (b['timestamp'] as int).compareTo(a['timestamp'] as int);
      return byTime != 0
          ? byTime
          : (a['url'] as String).compareTo(b['url'] as String);
    });
  return [for (final row in sorted) row['url'] as String];
}

void historyContract(ContractBackend backend) {
  V2StorageService storage() => backend.storage;
  HistoryRepository history() =>
      backend.container.read(historyRepositoryProvider);

  /// The position and the duration of [place], which the player goes on from, or
  /// null where no row answers. Each case that asks v2's four getters asks the
  /// app's two readers of a place the same question.
  (int, int)? numbersOf(StoredPlace? place) =>
      place == null ? null : (place.positionMs, place.durationMs);

  group('history', () {
    test('a movie save gives its position, duration and stream', () async {
      final r = history();
      final movie = sampleItem(filmUrl('001'), title: 'Film 001');
      expect(storage().getPosition(movie.url), 0, reason: 'nothing saved yet');
      expect(storage().getDuration(movie.url), 0);
      expect(storage().getPlace(movie.url), isNull);
      expect(r.getLastStreamUrl(movie.url), isNull);
      expect(storage().getLastEpisodeUrl(movie.url), isNull);

      await r.saveProgress(
        movie,
        1500000,
        6000000,
        lastStreamUrl: streamUrl('film-001'),
      );

      expect(storage().getPosition(movie.url), 1500000);
      expect(storage().getDuration(movie.url), 6000000);
      expect(numbersOf(storage().getPlace(movie.url)), (1500000, 6000000));
      expect(r.getLastStreamUrl(movie.url), streamUrl('film-001'));
      expect(storage().getLastEpisodeUrl(movie.url), isNull);
      expect(storage().getPosition(filmUrl('999')), 0, reason: 'another title');
      expect(storage().getPlace(filmUrl('999')), isNull);
      expect(r.getLastStreamUrl(filmUrl('999')), isNull);
    });

    test('a series save gives each episode its own position', () async {
      final r = history();
      final show = sampleItem(
        showUrl('010'),
        title: 'Show 010',
        type: MultimediaContentType.series,
      );
      final ep1 = episodeUrl('010', 1);
      final ep2 = episodeUrl('010', 2);

      await r.saveProgress(
        show,
        600000,
        1500000,
        lastStreamUrl: streamUrl('s1'),
        lastEpisodeUrl: ep1,
        season: 1,
        episode: 1,
        episodeTitle: 'Episode 1',
        episodePosterUrl: imageUrl('e1'),
      );
      await r.saveProgress(
        show,
        300000,
        1400000,
        lastStreamUrl: streamUrl('s2'),
        lastEpisodeUrl: ep2,
        season: 1,
        episode: 2,
        episodeTitle: 'Episode 2',
        episodePosterUrl: imageUrl('e2'),
      );

      expect(storage().getEpisodePosition(ep1), 600000);
      expect(storage().getEpisodeDuration(ep1), 1500000);
      expect(storage().getEpisodePosition(ep2), 300000);
      expect(storage().getEpisodeDuration(ep2), 1400000);
      expect(numbersOf(storage().getEpisodePlace(ep1)), (600000, 1500000));
      expect(numbersOf(storage().getEpisodePlace(ep2)), (300000, 1400000));
      // The title's own row follows the episode saved last.
      expect(storage().getPosition(show.url), 300000);
      expect(storage().getDuration(show.url), 1400000);
      expect(numbersOf(storage().getPlace(show.url)), (300000, 1400000));
      expect(storage().getLastEpisodeUrl(show.url), ep2);
      expect(r.getLastStreamUrl(show.url), streamUrl('s2'));
      // An episode's URL reaches its row through the plain getters too.
      expect(storage().getPosition(ep1), 600000);
      expect(storage().getDuration(ep1), 1500000);
      expect(storage().getPosition(ep2), 300000);
      expect(storage().getDuration(ep2), 1400000);
      expect(numbersOf(storage().getPlace(ep1)), (600000, 1500000));
      expect(numbersOf(storage().getPlace(ep2)), (300000, 1400000));
      // The stream and the episode link are the title row's alone.
      expect(r.getLastStreamUrl(ep1), isNull);
      expect(storage().getLastEpisodeUrl(ep1), isNull);
      // And the list holds the title once.
      expect(r.getWatchHistory().map((item) => item.item.url), [show.url]);
    });

    test('an anime keeps a row for each episode, as a series does', () async {
      final r = history();
      final anime = sampleItem(
        showUrl('011'),
        type: MultimediaContentType.anime,
      );
      final ep = episodeUrl('011', 7);
      await r.saveProgress(
        anime,
        42000,
        1440000,
        lastEpisodeUrl: ep,
        season: 1,
        episode: 7,
      );
      await r.saveProgress(
        anime,
        1000,
        1440000,
        lastEpisodeUrl: episodeUrl('011', 8),
        season: 1,
        episode: 8,
      );
      expect(storage().getEpisodePosition(ep), 42000);
      expect(storage().getEpisodeDuration(ep), 1440000);
      expect(numbersOf(storage().getEpisodePlace(ep)), (42000, 1440000));
    });

    test('a title that is not a series gets no episode row', () async {
      final r = history();
      for (final (i, type) in [
        MultimediaContentType.movie,
        MultimediaContentType.other,
        MultimediaContentType.livestream,
      ].indexed) {
        final url = 'https://clips.example.test/other/$i';
        final ep = '$url/part';
        await r.saveProgress(
          sampleItem(url, type: type),
          100,
          200,
          lastEpisodeUrl: ep,
          season: 1,
          episode: 4,
        );
        expect(
          storage().getLastEpisodeUrl(url),
          ep,
          reason: '${type.name}: title row',
        );
        expect(
          storage().getEpisodePosition(ep),
          0,
          reason: '${type.name} has no row of its own for the episode',
        );
        expect(
          (storage().getPlace(ep), storage().getEpisodePlace(ep)),
          (null, null),
          reason: '${type.name}: nor a place',
        );
        expect(
          storage().getEpisodePosition(
            '$url/again',
            mainUrl: url,
            season: 1,
            episode: 4,
          ),
          100,
          reason: '${type.name}: only the title row answers, by the fallback',
        );
        expect(
          numbersOf(
            storage().getEpisodePlace(
              '$url/again',
              mainUrl: url,
              season: 1,
              episode: 4,
            ),
          ),
          (100, 200),
          reason: '${type.name}: and so for the place',
        );
      }
    });

    test('an episode with no row of its own reads the title row when '
        'its season and episode match', () async {
      final r = history();
      final show = sampleItem(
        showUrl('020'),
        type: MultimediaContentType.series,
      );
      await r.saveProgress(
        show,
        450000,
        1500000,
        lastEpisodeUrl: episodeUrl('020', 5),
        season: 2,
        episode: 5,
      );
      const elsewhere = 'https://mirror.example.test/show/020/s2e5';

      expect(
        storage().getEpisodePosition(
          elsewhere,
          mainUrl: show.url,
          season: 2,
          episode: 5,
        ),
        450000,
      );
      expect(
        storage().getEpisodeDuration(
          elsewhere,
          mainUrl: show.url,
          season: 2,
          episode: 5,
        ),
        1500000,
      );
      expect(
        numbersOf(
          storage().getEpisodePlace(
            elsewhere,
            mainUrl: show.url,
            season: 2,
            episode: 5,
          ),
        ),
        (450000, 1500000),
      );
    });

    test('the fallback gives 0 when the season or the episode differs, or '
        'when what it needs is missing', () async {
      final r = history();
      final show = sampleItem(
        showUrl('021'),
        type: MultimediaContentType.series,
      );
      await r.saveProgress(
        show,
        450000,
        1500000,
        lastEpisodeUrl: episodeUrl('021', 5),
        season: 2,
        episode: 5,
      );
      const elsewhere = 'https://mirror.example.test/show/021/s2e5';

      for (final (season, episode, why) in <(int?, int?, String)>[
        (2, 6, 'the next episode'),
        (3, 5, 'the same episode of the next season'),
        (1, 5, 'the same episode of the season before'),
        (null, 5, 'no season'),
        (2, null, 'no episode'),
        (null, null, 'neither'),
      ]) {
        expect(
          storage().getEpisodePosition(
            elsewhere,
            mainUrl: show.url,
            season: season,
            episode: episode,
          ),
          0,
          reason: 'position for $why',
        );
        expect(
          storage().getEpisodeDuration(
            elsewhere,
            mainUrl: show.url,
            season: season,
            episode: episode,
          ),
          0,
          reason: 'duration for $why',
        );
        expect(
          storage().getEpisodePlace(
            elsewhere,
            mainUrl: show.url,
            season: season,
            episode: episode,
          ),
          isNull,
          reason: 'place for $why',
        );
      }
      expect(
        storage().getEpisodePosition(elsewhere, season: 2, episode: 5),
        0,
        reason: 'no title to read',
      );
      expect(
        storage().getEpisodePosition(
          elsewhere,
          mainUrl: showUrl('404'),
          season: 2,
          episode: 5,
        ),
        0,
        reason: 'a title that was never saved',
      );
      expect(
        storage().getEpisodePosition(show.url),
        0,
        reason:
            'without the fallback arguments the title row is not an episode',
      );
      for (final (place, why) in [
        (
          storage().getEpisodePlace(elsewhere, season: 2, episode: 5),
          'no title to read',
        ),
        (
          storage().getEpisodePlace(
            elsewhere,
            mainUrl: showUrl('404'),
            season: 2,
            episode: 5,
          ),
          'a title that was never saved',
        ),
        (storage().getEpisodePlace(show.url), 'a title is not an episode'),
      ]) {
        expect(place, isNull, reason: 'place: $why');
      }
    });

    test('the fallback gives 0 when the title row has no season or episode, '
        'and matches 0 and 0 when it was saved as 0 and 0', () async {
      final r = history();
      final unnumbered = sampleItem(
        showUrl('022'),
        type: MultimediaContentType.series,
      );
      await r.saveProgress(
        unnumbered,
        111,
        222,
        lastEpisodeUrl: episodeUrl('022', 1),
      );
      final zero = sampleItem(
        showUrl('023'),
        type: MultimediaContentType.series,
      );
      await r.saveProgress(
        zero,
        333,
        444,
        lastEpisodeUrl: episodeUrl('023', 1),
        season: 0,
        episode: 0,
      );
      const elsewhere = 'https://mirror.example.test/show/elsewhere';

      for (final (season, episode) in [(1, 1), (0, 0), (1, 0), (0, 1)]) {
        expect(
          storage().getEpisodePosition(
            elsewhere,
            mainUrl: unnumbered.url,
            season: season,
            episode: episode,
          ),
          0,
          reason: 'a title row saved with null reads null == $season/$episode',
        );
        expect(
          storage().getEpisodeDuration(
            elsewhere,
            mainUrl: unnumbered.url,
            season: season,
            episode: episode,
          ),
          0,
        );
        expect(
          storage().getEpisodePlace(
            elsewhere,
            mainUrl: unnumbered.url,
            season: season,
            episode: episode,
          ),
          isNull,
          reason: 'and no place for $season/$episode',
        );
      }
      expect(
        storage().getEpisodePosition(
          elsewhere,
          mainUrl: zero.url,
          season: 0,
          episode: 0,
        ),
        333,
      );
      expect(
        storage().getEpisodeDuration(
          elsewhere,
          mainUrl: zero.url,
          season: 0,
          episode: 0,
        ),
        444,
      );
      expect(
        numbersOf(
          storage().getEpisodePlace(
            elsewhere,
            mainUrl: zero.url,
            season: 0,
            episode: 0,
          ),
        ),
        (333, 444),
      );
      expect(
        storage().getEpisodePosition(
          elsewhere,
          mainUrl: zero.url,
          season: 1,
          episode: 1,
        ),
        0,
      );
      expect(
        storage().getEpisodePlace(
          elsewhere,
          mainUrl: zero.url,
          season: 1,
          episode: 1,
        ),
        isNull,
      );
    });

    test('an episode with a row of its own ignores the fallback', () async {
      final r = history();
      final show = sampleItem(
        showUrl('024'),
        type: MultimediaContentType.series,
      );
      final ep1 = episodeUrl('024', 1);
      await r.saveProgress(
        show,
        100,
        1000,
        lastEpisodeUrl: ep1,
        season: 1,
        episode: 1,
      );
      await r.saveProgress(
        show,
        900,
        2000,
        lastEpisodeUrl: episodeUrl('024', 2),
        season: 1,
        episode: 2,
      );

      // The title row is on episode 2 now; asking for episode 1 by its URL
      // answers from its own row whatever else is passed.
      for (final (mainUrl, season, episode) in <(String?, int?, int?)>[
        (null, null, null),
        (show.url, 1, 1),
        (show.url, 1, 2),
        (showUrl('404'), 9, 9),
      ]) {
        expect(
          storage().getEpisodePosition(
            ep1,
            mainUrl: mainUrl,
            season: season,
            episode: episode,
          ),
          100,
        );
        expect(
          storage().getEpisodeDuration(
            ep1,
            mainUrl: mainUrl,
            season: season,
            episode: episode,
          ),
          1000,
        );
        expect(
          numbersOf(
            storage().getEpisodePlace(
              ep1,
              mainUrl: mainUrl,
              season: season,
              episode: episode,
            ),
          ),
          (100, 1000),
          reason: 'its place, asked as $season/$episode',
        );
      }
    });

    test('the fallback is tried only when a season and an episode are asked '
        'for, even of a title row saved without them', () async {
      final r = history();
      final unnumbered = sampleItem(
        showUrl('026'),
        type: MultimediaContentType.series,
      );
      await r.saveProgress(
        unnumbered,
        111,
        222,
        lastEpisodeUrl: episodeUrl('026', 1),
      );
      const elsewhere = 'https://mirror.example.test/show/026/special';

      // The title row holds no season and no episode, and the question holds
      // none either; v2 went to the title row only when both were given.
      expect(
        storage().getEpisodePosition(elsewhere, mainUrl: unnumbered.url),
        0,
      );
      expect(
        storage().getEpisodeDuration(elsewhere, mainUrl: unnumbered.url),
        0,
      );
      expect(
        storage().getEpisodePosition(
          elsewhere,
          mainUrl: unnumbered.url,
          season: 1,
        ),
        0,
      );
      for (final season in [null, 1]) {
        expect(
          storage().getEpisodePlace(
            elsewhere,
            mainUrl: unnumbered.url,
            season: season,
          ),
          isNull,
          reason: 'no place either, asked with season $season',
        );
      }
    });

    test('a URL that is a title and also an episode of another title answers '
        'each getter from its own row', () async {
      // v2 looked a URL up as a title first, and as an `EP_` row only when no
      // title had it; the episode getters look at the `EP_` row first.
      final r = history();
      const shared = 'https://series.example.test/show/027/watch/1';
      await r.saveProgress(sampleItem(shared, title: 'Also a title'), 10, 100);
      await r.saveProgress(
        sampleItem(showUrl('027'), type: MultimediaContentType.series),
        20,
        200,
        lastEpisodeUrl: shared,
        season: 1,
        episode: 1,
      );

      expect(storage().getPosition(shared), 10, reason: 'its title row');
      expect(storage().getDuration(shared), 100);
      expect(
        storage().getEpisodePosition(shared),
        20,
        reason: 'its episode row',
      );
      expect(storage().getEpisodeDuration(shared), 200);
      expect(numbersOf(storage().getPlace(shared)), (10, 100));
      expect(numbersOf(storage().getEpisodePlace(shared)), (20, 200));
    });

    test("a film's place is its title's row, with the time of the "
        'save', () async {
      final r = history();
      final film = sampleItem(filmUrl('025'));
      expect(r.placeOf(film), isNull, reason: 'nothing saved yet');

      final before = DateTime.now().millisecondsSinceEpoch;
      await r.saveProgress(film, 1500000, 6000000);
      final after = DateTime.now().millisecondsSinceEpoch;

      final place = r.placeOf(film)!;
      expect((place.positionMs, place.durationMs), (1500000, 6000000));
      expect(place.updatedAtMs, inInclusiveRange(before, after));
      expect(
        r.placeOf(sampleItem(filmUrl('999'))),
        isNull,
        reason: 'another title',
      );
    });

    test(
      'each episode keeps its own place, and the time it was left',
      () async {
        final r = history();
        final show = sampleItem(
          showUrl('026'),
          type: MultimediaContentType.series,
        );
        final third = sampleEpisode(show.url, 1, 3);
        final fourth = sampleEpisode(show.url, 1, 4);
        Future<void> leave(Episode episode, int position) => r.saveProgress(
          show,
          position,
          1500000,
          lastEpisodeUrl: episode.url,
          season: episode.season,
          episode: episode.episode,
        );
        expect(r.placeOf(show, third), isNull, reason: 'nothing saved yet');

        await leave(third, 1050000);
        await touch(storage(), r.getWatchHistory().single, 5000, 1050000);
        final before = DateTime.now().millisecondsSinceEpoch;
        await leave(fourth, 300000);

        expect(r.placeOf(show, third), (
          positionMs: 1050000,
          durationMs: 1500000,
          updatedAtMs: 5000,
        ), reason: 'the title has moved on, and its time with it');
        final later = r.placeOf(show, fourth)!;
        expect((later.positionMs, later.durationMs), (300000, 1500000));
        expect(later.updatedAtMs, greaterThanOrEqualTo(before));
        expect(r.placeOf(show, sampleEpisode(show.url, 1, 5)), isNull);
        expect(r.placeOfEpisode(show.url, third), r.placeOf(show, third));
      },
    );

    test("an episode at a new address has the title's place, when that was "
        'saved on its number', () async {
      final r = history();
      final show = sampleItem(
        showUrl('027'),
        type: MultimediaContentType.series,
      );
      await r.saveProgress(
        show,
        450000,
        1500000,
        lastEpisodeUrl: episodeUrl('027', 5),
        season: 2,
        episode: 5,
      );
      await touch(storage(), r.getWatchHistory().single, 5000, 450000);
      Episode elsewhere(int season, int number, {bool isPlace = false}) =>
          Episode(
            name: 'Elsewhere',
            url: 'https://mirror.example.test/show/027',
            season: season,
            episode: number,
            numberIsPlace: isPlace,
          );

      expect(r.placeOf(show, elsewhere(2, 5)), (
        positionMs: 450000,
        durationMs: 1500000,
        updatedAtMs: 5000,
      ));
      for (final (episode, why) in [
        (elsewhere(2, 6), 'the next episode'),
        (elsewhere(3, 5), 'the same number in the next season'),
        (elsewhere(2, 5, isPlace: true), 'a number that is only a place'),
      ]) {
        expect(r.placeOf(show, episode), isNull, reason: why);
      }
      expect(
        r.placeOf(sampleItem(showUrl('404')), elsewhere(2, 5)),
        isNull,
        reason: 'a title that was never saved',
      );
    });

    test('an entry without a number has only its address', () async {
      final r = history();
      final show = sampleItem(
        showUrl('028'),
        type: MultimediaContentType.series,
      );
      final special = Episode(name: 'Special', url: '${show.url}/special-1');
      await r.saveProgress(
        show,
        450000,
        1500000,
        lastEpisodeUrl: special.url,
        season: special.season,
        episode: special.episode,
      );

      expect(r.placeOf(show, special)?.positionMs, 450000);
      expect(
        r.placeOf(show, Episode(name: 'Another', url: '${show.url}/special-2')),
        isNull,
        reason: 'every such entry has season 0 and number 0',
      );
    });

    test('a row that only points at an episode is a place at 0', () async {
      final r = history();
      final show = sampleItem(
        showUrl('029'),
        type: MultimediaContentType.series,
      );
      final next = sampleEpisode(show.url, 1, 2);
      await r.saveProgress(
        show,
        0,
        0,
        lastEpisodeUrl: next.url,
        season: next.season,
        episode: next.episode,
      );

      final place = r.placeOf(show, next)!;
      expect((place.positionMs, place.durationMs), (0, 0));
    });

    test('a save replaces the whole title row', () async {
      final r = history();
      final show = sampleItem(
        showUrl('025'),
        type: MultimediaContentType.series,
      );
      final ep1 = episodeUrl('025', 1);
      await r.saveProgress(
        show,
        600000,
        1500000,
        lastStreamUrl: streamUrl('s1'),
        lastEpisodeUrl: ep1,
        season: 1,
        episode: 1,
      );
      expect(r.getLastStreamUrl(show.url), streamUrl('s1'));
      expect(storage().getLastEpisodeUrl(show.url), ep1);

      // The next episode is rolled forward with nothing resolved yet.
      await r.saveProgress(
        show,
        0,
        0,
        lastEpisodeUrl: episodeUrl('025', 2),
        season: 1,
        episode: 2,
      );
      expect(r.getLastStreamUrl(show.url), isNull, reason: 'not merged');
      expect(storage().getLastEpisodeUrl(show.url), episodeUrl('025', 2));
      expect(storage().getPosition(show.url), 0);
      expect(
        storage().getEpisodePosition(ep1),
        600000,
        reason: 'the first episode keeps its own row',
      );
    });

    test('updateHistoryItemTimestampAndPosition changes the title row and '
        'the episode row it names', () async {
      final r = history();
      final show = sampleItem(
        showUrl('030'),
        type: MultimediaContentType.series,
      );
      final ep1 = episodeUrl('030', 1);
      final ep2 = episodeUrl('030', 2);
      await r.saveProgress(
        show,
        600000,
        1500000,
        lastEpisodeUrl: ep1,
        season: 1,
        episode: 1,
      );
      await r.saveProgress(
        show,
        300000,
        1400000,
        lastEpisodeUrl: ep2,
        season: 1,
        episode: 2,
      );

      // Naming the episode the item last played.
      final listed = r.getWatchHistory().single;
      expect(listed.lastEpisodeUrl, ep2);
      await touch(storage(), listed, 5000, 777000);

      expect(storage().getPosition(show.url), 777000);
      expect(storage().getEpisodePosition(ep2), 777000);
      expect(
        storage().getEpisodePosition(ep1),
        600000,
        reason: 'another episode',
      );
      expect(
        storage().getDuration(show.url),
        1400000,
        reason: 'only the position',
      );
      expect(storage().getEpisodeDuration(ep2), 1400000);
      expect(r.getWatchHistory().single.timestamp, 5000);

      // Naming the first episode.
      await storage().updateHistoryItemTimestampAndPosition(
        show.url,
        ep1,
        9000,
        55,
      );
      expect(storage().getPosition(show.url), 55);
      expect(storage().getEpisodePosition(ep1), 55);
      expect(storage().getEpisodePosition(ep2), 777000);
      expect(r.getWatchHistory().single.timestamp, 9000);

      // With no episode named, only the title row changes.
      await storage().updateHistoryItemTimestampAndPosition(
        show.url,
        null,
        9500,
        66,
      );
      expect(storage().getPosition(show.url), 66);
      expect(storage().getEpisodePosition(ep1), 55);
    });

    test('updateHistoryItemTimestampAndPosition changes only rows that '
        'exist', () async {
      final r = history();
      final s = storage();
      final movie = sampleItem(filmUrl('040'));
      await r.saveProgress(movie, 100, 1000);

      await s.updateHistoryItemTimestampAndPosition(
        showUrl('404'),
        episodeUrl('404', 1),
        1,
        2,
      );
      expect(r.getWatchHistory().map((item) => item.item.url), [
        movie.url,
      ], reason: 'no row for a title that was never saved');
      expect(storage().getPosition(showUrl('404')), 0);
      expect(storage().getEpisodePosition(episodeUrl('404', 1)), 0);

      const missingEpisode = 'https://series.example.test/show/404/watch/9';
      await s.updateHistoryItemTimestampAndPosition(
        movie.url,
        missingEpisode,
        7000,
        700,
      );
      expect(storage().getPosition(movie.url), 700);
      expect(r.getWatchHistory().single.timestamp, 7000);
      expect(
        storage().getEpisodePosition(missingEpisode),
        0,
        reason: 'no episode row appears',
      );
    });

    test('removeFromHistory removes the title and its episodes only', () async {
      final r = history();
      final a = sampleItem(showUrl('050'), type: MultimediaContentType.series);
      final b = sampleItem(showUrl('051'), type: MultimediaContentType.anime);
      final movie = sampleItem(filmUrl('052'));
      final a1 = episodeUrl('050', 1);
      final a2 = episodeUrl('050', 2);
      final b1 = episodeUrl('051', 1);
      await r.saveProgress(
        a,
        10,
        100,
        lastEpisodeUrl: a1,
        season: 1,
        episode: 1,
      );
      await r.saveProgress(
        a,
        20,
        200,
        lastEpisodeUrl: a2,
        season: 1,
        episode: 2,
      );
      await r.saveProgress(
        b,
        30,
        300,
        lastEpisodeUrl: b1,
        season: 1,
        episode: 1,
      );
      await r.saveProgress(movie, 40, 400);

      await r.removeFromHistory(a.url);

      expect(storage().getPosition(a.url), 0);
      expect(storage().getLastEpisodeUrl(a.url), isNull);
      expect(
        storage().getEpisodePosition(a1),
        0,
        reason: 'its episodes go with it',
      );
      expect(storage().getEpisodePosition(a2), 0);
      expect(storage().getEpisodeDuration(a2), 0);
      expect(storage().getPosition(b.url), 30, reason: 'another title');
      expect(storage().getEpisodePosition(b1), 30);
      expect(storage().getPosition(movie.url), 40);
      expect(r.getWatchHistory().map((item) => item.item.url).toSet(), {
        b.url,
        movie.url,
      });

      await r.removeFromHistory(filmUrl('404')); // nothing to remove
      expect(r.getWatchHistory(), hasLength(2));
    });

    test('clearAllHistory removes every title and episode', () async {
      final r = history();
      final show = sampleItem(
        showUrl('060'),
        type: MultimediaContentType.series,
      );
      final ep = episodeUrl('060', 1);
      await r.saveProgress(
        show,
        10,
        100,
        lastEpisodeUrl: ep,
        season: 1,
        episode: 1,
      );
      await r.saveProgress(sampleItem(filmUrl('061')), 20, 200);

      await storage().clearAllHistory();

      expect(r.getWatchHistory(), isEmpty);
      expect(storage().getPosition(show.url), 0);
      expect(storage().getEpisodePosition(ep), 0);
      expect(storage().getPosition(filmUrl('061')), 0);

      await r.saveProgress(sampleItem(filmUrl('062')), 30, 300);
      expect(r.getWatchHistory(), hasLength(1), reason: 'it keeps working');
    });

    test('getWatchHistory maps have exactly the 21 v2 fields', () async {
      final s = storage();
      final show = sampleItem(
        showUrl('070'),
        title: 'Show 070',
        type: MultimediaContentType.anime,
        posterUrl: imageUrl('poster'),
        bannerUrl: imageUrl('banner'),
        description: 'A description.',
        provider: 'Sample Source A',
        tmdbId: 4242,
        imdbId: 'tt0004242',
        source: 'addon',
        addonUrl: 'https://addon.example.test/manifest.json',
        addonType: 'series',
      );
      final before = DateTime.now().millisecondsSinceEpoch;
      await s.saveProgress(
        show,
        111000,
        222000,
        lastStreamUrl: streamUrl('a'),
        lastEpisodeUrl: episodeUrl('070', 3),
        season: 1,
        episode: 3,
        episodeTitle: 'Episode 3',
        episodePosterUrl: imageUrl('e3'),
      );
      final after = DateTime.now().millisecondsSinceEpoch;

      final row = s.getWatchHistory().single;
      expect(row.keys, unorderedEquals(_historyKeys));
      expect(row['timestamp'], isA<int>());
      expect(row['timestamp'], inInclusiveRange(before, after));
      expect(
        {
          for (final entry in row.entries)
            if (entry.key != 'timestamp') entry.key: entry.value,
        },
        {
          'title': 'Show 070',
          'url': show.url,
          'posterUrl': imageUrl('poster'),
          'bannerUrl': imageUrl('banner'),
          'description': 'A description.',
          'contentType': 'anime',
          'provider': 'Sample Source A',
          'tmdbId': 4242,
          'imdbId': 'tt0004242',
          'source': 'addon',
          'addonUrl': 'https://addon.example.test/manifest.json',
          'addonType': 'series',
          'position': 111000,
          'duration': 222000,
          'lastStreamUrl': streamUrl('a'),
          'lastEpisodeUrl': episodeUrl('070', 3),
          'season': 1,
          'episode': 3,
          'episodeTitle': 'Episode 3',
          'episodePosterUrl': imageUrl('e3'),
        },
      );
    });

    test('a map has all 21 fields when the optional ones are null', () async {
      final s = storage();
      await s.saveProgress(
        sampleItem(filmUrl('071'), title: 'Film 071'),
        5,
        10,
      );

      final row = s.getWatchHistory().single;
      expect(row.keys, unorderedEquals(_historyKeys));
      for (final key in [
        'bannerUrl',
        'description',
        'provider',
        'tmdbId',
        'imdbId',
        'source',
        'addonUrl',
        'addonType',
        'lastStreamUrl',
        'lastEpisodeUrl',
        'season',
        'episode',
        'episodeTitle',
        'episodePosterUrl',
      ]) {
        expect(row[key], isNull, reason: key);
      }
      expect(row['contentType'], 'movie');
      expect(row['position'], 5);
      expect(row['duration'], 10);
    });

    test('getWatchHistory lists titles only, not their episodes', () async {
      final s = storage();
      for (final id in ['080', '081']) {
        final show = sampleItem(
          showUrl(id),
          type: MultimediaContentType.series,
        );
        for (var n = 1; n <= 3; n++) {
          await s.saveProgress(
            show,
            n * 10,
            100,
            lastEpisodeUrl: episodeUrl(id, n),
            season: 1,
            episode: n,
          );
        }
      }
      final urls = s.getWatchHistory().map((row) => row['url']).toSet();
      expect(s.getWatchHistory(), hasLength(2));
      expect(urls, {showUrl('080'), showUrl('081')});
    });

    test('getWatchHistory is newest first', () async {
      final s = storage();
      final urls = [for (var i = 0; i < 5; i++) filmUrl('09$i')];
      for (final url in urls) {
        await s.saveProgress(sampleItem(url), 1, 2);
      }

      final rows = s.getWatchHistory();
      expect(rows.map((row) => row['url']).toSet(), urls.toSet());
      expect([for (final row in rows) row['url']], _newestFirstByUrl(rows));
      for (var i = 1; i < rows.length; i++) {
        expect(
          rows[i - 1]['timestamp'] as int,
          greaterThanOrEqualTo(rows[i]['timestamp'] as int),
        );
      }
    });

    test('getWatchHistory orders by the timestamps the rows carry', () async {
      final s = storage();
      final stamps = {
        filmUrl('100'): 3000,
        filmUrl('101'): 1000,
        filmUrl('102'): 4000,
        filmUrl('103'): 2000,
      };
      for (final url in stamps.keys) {
        await s.saveProgress(sampleItem(url), 1, 2);
      }
      for (final MapEntry(:key, :value) in stamps.entries) {
        await s.updateHistoryItemTimestampAndPosition(key, null, value, 1);
      }

      expect(
        [for (final row in s.getWatchHistory()) row['url']],
        [filmUrl('102'), filmUrl('100'), filmUrl('103'), filmUrl('101')],
      );

      // Saving a title again makes it the newest.
      await s.saveProgress(sampleItem(filmUrl('101')), 6, 8);
      expect(s.getWatchHistory().first['url'], filmUrl('101'));
      expect(s.getWatchHistory(), hasLength(4));
    });

    test('the adapter gives each row as a HistoryItem', () async {
      final r = history();
      final show = sampleItem(
        showUrl('110'),
        title: 'Show 110',
        type: MultimediaContentType.series,
        posterUrl: imageUrl('poster'),
        bannerUrl: imageUrl('banner'),
        description: 'A description.',
        provider: 'Sample Source A',
        tmdbId: 4242,
        imdbId: 'tt0004242',
        source: 'addon',
        addonUrl: 'https://addon.example.test/manifest.json',
        addonType: 'series',
      );
      await r.saveProgress(
        show,
        500,
        2000,
        lastStreamUrl: streamUrl('a'),
        lastEpisodeUrl: episodeUrl('110', 2),
        season: 1,
        episode: 2,
        episodeTitle: 'Episode 2',
        episodePosterUrl: imageUrl('e2'),
      );

      final listed = r.getWatchHistory().single;
      expect(listed.item.title, 'Show 110');
      expect(listed.item.url, show.url);
      expect(listed.item.posterUrl, imageUrl('poster'));
      expect(listed.item.bannerUrl, imageUrl('banner'));
      expect(listed.item.description, 'A description.');
      expect(listed.item.contentType, MultimediaContentType.series);
      expect(listed.item.provider, 'Sample Source A');
      expect(listed.item.tmdbId, 4242);
      expect(listed.item.imdbId, 'tt0004242');
      expect(listed.item.source, 'addon');
      expect(listed.item.addonUrl, 'https://addon.example.test/manifest.json');
      expect(listed.item.addonType, 'series');
      expect(listed.position, 500);
      expect(listed.duration, 2000);
      expect(listed.progress, 0.25);
      expect(listed.lastStreamUrl, streamUrl('a'));
      expect(listed.lastEpisodeUrl, episodeUrl('110', 2));
      expect(listed.season, 1);
      expect(listed.episode, 2);
      expect(listed.episodeTitle, 'Episode 2');
      expect(listed.episodePosterUrl, imageUrl('e2'));
      expect(listed.timestamp, greaterThan(0));
    });

    for (final length in [250, 251, 300]) {
      test('a $length-character URL works end to end, for a title and for '
          'an episode', () async {
        final r = history();
        final s = storage();
        final titleUrl = stretchUrl(showUrl('long'), length);
        final epUrl = stretchUrl(episodeUrl('long', 1), length);
        expect(titleUrl.length, length);
        expect(epUrl.length, length);
        final show = sampleItem(titleUrl, type: MultimediaContentType.series);

        await r.saveProgress(
          show,
          70000,
          90000,
          lastStreamUrl: streamUrl('long'),
          lastEpisodeUrl: epUrl,
          season: 1,
          episode: 1,
        );

        expect(storage().getPosition(titleUrl), 70000);
        expect(storage().getDuration(titleUrl), 90000);
        expect(r.getLastStreamUrl(titleUrl), streamUrl('long'));
        expect(storage().getLastEpisodeUrl(titleUrl), epUrl, reason: 'in full');
        expect(storage().getEpisodePosition(epUrl), 70000);
        expect(storage().getEpisodeDuration(epUrl), 90000);
        expect(storage().getPosition(epUrl), 70000);
        expect(
          storage().getEpisodePosition(
            'https://mirror.example.test/long',
            mainUrl: titleUrl,
            season: 1,
            episode: 1,
          ),
          70000,
          reason: 'the fallback reaches a long title row',
        );
        final row = s.getWatchHistory().single;
        expect(row['url'], titleUrl, reason: 'listed with its URL, not a key');
        expect(row['lastEpisodeUrl'], epUrl);

        await touch(storage(), r.getWatchHistory().single, 123456, 80000);
        expect(storage().getPosition(titleUrl), 80000);
        expect(storage().getEpisodePosition(epUrl), 80000);
        expect(r.getWatchHistory().single.timestamp, 123456);

        await r.removeFromHistory(titleUrl);
        expect(storage().getPosition(titleUrl), 0);
        expect(storage().getEpisodePosition(epUrl), 0, reason: 'cascaded');
        expect(r.getWatchHistory(), isEmpty);
      });
    }
  });
}
