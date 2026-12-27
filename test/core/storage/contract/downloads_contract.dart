/// The downloads group of the storage contract: what `getDownloadMetadata` gives
/// back of a saved download, read the way v2's downloads list read it
/// (`downloads_provider.dart` at f5523ae0).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';

import '../../../support/v2/v2_storage_service.dart';
import 'support.dart';

MultimediaItem _downloadedSeries() => MultimediaItem(
  title: 'Series 300',
  url: 'https://series.example.test/download/300',
  posterUrl: imageUrl('download/300/poster'),
  bannerUrl: imageUrl('download/300/banner'),
  logoUrl: imageUrl('download/300/logo'),
  description: 'A description of a downloaded series.',
  contentType: MultimediaContentType.series,
  provider: 'Sample Source A',
  year: 2019,
  score: 7.4,
  duration: 24,
  status: ShowStatus.ongoing,
  tags: const ['Drama', 'Sample'],
  contentRating: 'TV-14',
  cast: [Actor(name: 'Actor 001', role: 'Main', roleIsEnum: true)],
  syncData: const {'mal': '40001', 'anilist': '50001'},
  tmdbId: 300001,
  imdbId: 'tt0300001',
  source: 'addon',
  addonUrl: 'https://addon.example.test/manifest.json',
  streamAddonUrl: 'https://addon2.example.test/manifest.json',
  addonType: 'series',
  episodes: [
    Episode(
      name: 'Episode 2',
      url: 'https://series.example.test/download/300/s1e2',
      season: 1,
      episode: 2,
      dubStatus: DubStatus.subbed,
    ),
    Episode(
      name: 'Episode 1',
      url: 'https://series.example.test/download/300/s1e1',
      season: 1,
      episode: 1,
      description: 'The first episode.',
      posterUrl: imageUrl('download/300/s1e1'),
      rating: 7.5,
      runtime: 24,
      airDate: '2024-01-02',
      dubStatus: DubStatus.dubbed,
    ),
    Episode(
      name: 'Episode 1',
      url: 'https://series.example.test/download/300/s2e1',
      season: 2,
      episode: 1,
      runtime: 25,
    ),
  ],
);

MultimediaItem _downloadedFilm() => MultimediaItem(
  title: 'Film 301',
  url: 'https://films.example.test/download/301',
  posterUrl: imageUrl('download/301/poster'),
  description: 'A downloaded film.',
  provider: 'Sample Source B',
  year: 2011,
  duration: 112,
  tmdbId: 301,
  imdbId: 'tt0000301',
);

/// What the downloads path reads of a downloaded item: what
/// `MultimediaItem.fromJson` and `Episode.fromJson` make of the stored map.
void _expectDownloadedItem(MultimediaItem actual, MultimediaItem expected) {
  expect(actual.url, expected.url);
  expect(actual.title, expected.title);
  expect(actual.posterUrl, expected.posterUrl);
  expect(actual.bannerUrl, expected.bannerUrl);
  expect(actual.logoUrl, expected.logoUrl);
  expect(actual.description, expected.description);
  expect(actual.contentType, expected.contentType);
  expect(actual.provider, expected.provider);
  expect(actual.year, expected.year);
  expect(actual.duration, expected.duration);
  expect(actual.syncData, expected.syncData);
  expect(actual.tmdbId, expected.tmdbId);
  expect(actual.imdbId, expected.imdbId);
  expect(actual.source, expected.source);
  expect(actual.addonUrl, expected.addonUrl);
  expect(actual.streamAddonUrl, expected.streamAddonUrl);
  expect(actual.addonType, expected.addonType);
  final actualEpisodes = actual.episodes ?? const <Episode>[];
  final expectedEpisodes = expected.episodes ?? const <Episode>[];
  expect(actualEpisodes, hasLength(expectedEpisodes.length));
  for (var i = 0; i < expectedEpisodes.length; i++) {
    _expectDownloadedEpisode(actualEpisodes[i], expectedEpisodes[i]);
  }
}

void _expectDownloadedEpisode(Episode actual, Episode expected) {
  expect(actual.name, expected.name);
  expect(actual.url, expected.url);
  expect(actual.season, expected.season);
  expect(actual.episode, expected.episode);
  expect(actual.description, expected.description);
  expect(actual.posterUrl, expected.posterUrl);
  expect(actual.rating, expected.rating);
  expect(actual.runtime, expected.runtime);
  expect(actual.airDate, expected.airDate);
  expect(actual.dubStatus, expected.dubStatus);
}

/// The item and the episode of a stored download as v2's downloads list read
/// them.
({MultimediaItem item, Episode? episode, int timestamp}) _readDownload(
  Map<String, dynamic> metadata,
) => (
  item: MultimediaItem.fromJson(
    Map<String, dynamic>.from(metadata['item'] as Map),
  ),
  episode: metadata['episode'] != null
      ? Episode.fromJson(Map<String, dynamic>.from(metadata['episode'] as Map))
      : null,
  timestamp: (metadata['timestamp'] as int?) ?? 0,
);

void downloadsContract(ContractBackend backend) {
  V2StorageService storage() => backend.storage;

  group('downloads', () {
    test('a download nobody saved reads as null', () async {
      expect(await storage().getDownloadMetadata('task-404'), isNull);
    });

    test('a film is saved with no episode and a timestamp', () async {
      final s = storage();
      final film = _downloadedFilm();
      final before = DateTime.now().millisecondsSinceEpoch;
      await s.saveDownloadMetadata('task-1', film);
      final after = DateTime.now().millisecondsSinceEpoch;

      final metadata = await s.getDownloadMetadata('task-1');
      expect(metadata, isNotNull);
      final read = _readDownload(metadata!);
      _expectDownloadedItem(read.item, film);
      expect(read.episode, isNull);
      expect(read.timestamp, inInclusiveRange(before, after));
    });

    test(
      'a series is saved with its episodes and the episode downloaded',
      () async {
        final s = storage();
        final series = _downloadedSeries();
        final chosen = series.episodes![1];
        expect(chosen.episode, 2, reason: 'sorted: s1e1, s1e2, s2e1');
        final before = DateTime.now().millisecondsSinceEpoch;
        await s.saveDownloadMetadata('task-2', series, episode: chosen);
        final after = DateTime.now().millisecondsSinceEpoch;

        final read = _readDownload((await s.getDownloadMetadata('task-2'))!);
        _expectDownloadedItem(read.item, series);
        expect(read.episode, isNotNull);
        _expectDownloadedEpisode(read.episode!, chosen);
        expect(read.timestamp, inInclusiveRange(before, after));
      },
    );

    test('an episode keeps the fields the player reads', () async {
      final s = storage();
      final series = _downloadedSeries();
      final detailed = series.episodes!.first;
      expect(detailed.description, isNotNull);
      await s.saveDownloadMetadata('task-3', series, episode: detailed);

      final read = _readDownload((await s.getDownloadMetadata('task-3'))!);
      expect(read.episode?.description, 'The first episode.');
      expect(read.episode?.posterUrl, imageUrl('download/300/s1e1'));
      expect(read.episode?.rating, 7.5);
      expect(read.episode?.runtime, 24);
      expect(read.episode?.airDate, '2024-01-02');
      expect(read.episode?.dubStatus, DubStatus.dubbed);
    });

    test('removing a download removes only that one', () async {
      final s = storage();
      await s.saveDownloadMetadata('task-4', _downloadedFilm());
      await s.saveDownloadMetadata('task-5', _downloadedSeries());

      await s.removeDownloadMetadata('task-4');

      expect(await s.getDownloadMetadata('task-4'), isNull);
      expect(await s.getDownloadMetadata('task-5'), isNotNull);
      await s.removeDownloadMetadata('task-4'); // already gone
      await s.removeDownloadMetadata('task-404');
    });

    test('two tasks of one title are two records, and a task id is replaced '
        'by its next save', () async {
      final s = storage();
      final series = _downloadedSeries();
      final chosen = series.episodes!.first;
      await s.saveDownloadMetadata('task-6', series, episode: chosen);
      await s.saveDownloadMetadata('task-7', series, episode: chosen);
      expect(await s.getDownloadMetadata('task-6'), isNotNull);
      expect(await s.getDownloadMetadata('task-7'), isNotNull);

      await s.saveDownloadMetadata('task-6', _downloadedFilm());
      final read = _readDownload((await s.getDownloadMetadata('task-6'))!);
      expect(read.item.title, 'Film 301');
      expect(read.episode, isNull, reason: 'the new record replaced the old');
      final other = _readDownload((await s.getDownloadMetadata('task-7'))!);
      expect(other.item.title, 'Series 300');
    });
  });
}
