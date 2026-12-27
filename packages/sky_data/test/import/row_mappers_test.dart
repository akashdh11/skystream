import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/src/import/legacy_extension_state.dart';
import 'package:sky_data/src/import/row_mappers.dart';
import 'package:sky_data/src/import/v2_box_reader.dart';
import 'package:sky_data/src/models/bookmark.dart';
import 'package:sky_data/src/models/download_models.dart';
import 'package:sky_data/src/models/history_models.dart';
import 'package:sky_data/src/stores/extension_data_store.dart';

import '../support/hive_fixtures.dart';

// The reasons a row is skipped. They become import notes, so they are short and
// stable, and they never hold a value. The tests pin the words so that a change
// shows.
const _rowNotMap = 'row is not a map';
const _noUrl = 'row has no url';
const _noEpisodeUrl = 'episode row has no episode url';
const _keyNotText = 'key is not a string';
const _valueNotText = 'value is not a string';
const _itemNotMap = 'item is not a map';
const _itemUnreadable = 'item cannot be read';
const _episodeNotMap = 'episode is not a map';
const _episodeUnreadable = 'episode cannot be read';

// --- v2's own reading of the same data, ported as oracles ---

/// `StorageService._getKey` (`storage_service.dart:141-144`).
String v2Key(String url) =>
    url.length <= 250 ? url : md5.convert(utf8.encode(url)).toString();

/// `HistoryItem.fromMap` (`history_repository.dart:34-64`): the fields it
/// reads, with the content type as the enum `parseContentType` makes of it.
/// Like v2, it throws a TypeError for a value of the wrong type.
Map<String, Object?> v2HistoryItem(Map<String, Object?> map) => {
  'title': (map['title'] as String?) ?? '',
  'url': (map['url'] as String?) ?? '',
  'posterUrl': (map['posterUrl'] as String?) ?? '',
  'bannerUrl': map['bannerUrl'] as String?,
  'description': map['description'] as String?,
  'contentType': MultimediaItem.parseContentType(
    (map['type'] as String?) ?? (map['contentType'] as String?) ?? 'movie',
  ),
  'provider': map['provider'] as String?,
  'tmdbId': map['tmdbId'] as int?,
  'imdbId': map['imdbId'] as String?,
  'source': map['source'] as String?,
  'addonUrl': map['addonUrl'] as String?,
  'addonType': map['addonType'] as String?,
  'position': (map['position'] as int?) ?? 0,
  'duration': (map['duration'] as int?) ?? 0,
  'lastStreamUrl': map['lastStreamUrl'] as String?,
  'lastEpisodeUrl': map['lastEpisodeUrl'] as String?,
  'season': map['season'] as int?,
  'episode': map['episode'] as int?,
  'episodeTitle': map['episodeTitle'] as String?,
  'episodePosterUrl': map['episodePosterUrl'] as String?,
  'timestamp': (map['timestamp'] as int?) ?? 0,
};

/// The fields of a mapped title in the shape of [v2HistoryItem].
Map<String, Object?> fieldsOfTitle(HistoryEntry e) => {
  ...e.toV2Map(),
  'contentType': MultimediaItem.parseContentType(e.contentType),
};

/// `StorageService.getLibraryItems` for one row (`storage_service.dart:169`).
Map<String, Object?> v2LibraryItem(Map<String, Object?> map) => {
  'title': (map['title'] as String?) ?? '',
  'url': (map['url'] as String?) ?? '',
  'posterUrl': (map['posterUrl'] as String?) ?? '',
  'bannerUrl': map['bannerUrl'] as String?,
  'description': map['description'] as String?,
  'contentType': MultimediaItem.parseContentType(
    (map['type'] as String?) ?? (map['contentType'] as String?),
  ),
  'provider': map['provider'] as String?,
};

Map<String, Object?> fieldsOfBookmark(Bookmark b) => {
  'title': b.title,
  'url': b.url,
  'posterUrl': b.posterUrl,
  'bannerUrl': b.bannerUrl,
  'description': b.description,
  'contentType': MultimediaItem.parseContentType(b.contentType),
  'provider': b.provider,
};

/// What v2's `DownloadsNotifier._refreshList` made of one
/// `getDownloadMetadata` entry (`downloads_provider.dart:60-77` at f5523ae0).
/// It throws a TypeError for a value of the wrong type, as v2 did.
({MultimediaItem item, Episode? episode, int timestamp}) v2DownloadItem(
  Map<String, Object?> metadata,
) => (
  item: MultimediaItem.fromJson(
    Map<String, dynamic>.from(metadata['item'] as Map),
  ),
  episode: metadata['episode'] != null
      ? Episode.fromJson(Map<String, dynamic>.from(metadata['episode'] as Map))
      : null,
  timestamp: (metadata['timestamp'] as int?) ?? 0,
);

// --- fixtures ---

/// A history row as v2's `saveProgress` stored it, with all 21 keys, null or
/// not (`storage_service.dart:516-540`). Every parameter has a value that no
/// other parameter has.
Map<String, Object?> v2Entry({
  String title = 'A Show',
  String url = 'https://s',
  String posterUrl = 'https://img.test/s.jpg',
  String? bannerUrl = 'https://img.test/s-banner.jpg',
  String? description = 'About the show.',
  String contentType = 'series',
  String? provider = 'Provider',
  int? tmdbId = 1399,
  String? imdbId = 'tt0944947',
  String? source = 'addon',
  String? addonUrl = 'https://addon.test/manifest.json',
  String? addonType = 'series',
  int position = 1500,
  int duration = 3000000,
  String? lastStreamUrl = 'https://cdn.test/s/e2.m3u8',
  String? lastEpisodeUrl,
  int? season,
  int? episode,
  String? episodeTitle = 'The Episode',
  String? episodePosterUrl = 'https://img.test/e2.jpg',
  int timestamp = 1700000000000,
}) => {
  'title': title,
  'url': url,
  'posterUrl': posterUrl,
  'bannerUrl': bannerUrl,
  'description': description,
  'contentType': contentType,
  'provider': provider,
  'tmdbId': tmdbId,
  'imdbId': imdbId,
  'source': source,
  'addonUrl': addonUrl,
  'addonType': addonType,
  'position': position,
  'duration': duration,
  'lastStreamUrl': lastStreamUrl,
  'lastEpisodeUrl': lastEpisodeUrl,
  'season': season,
  'episode': episode,
  'episodeTitle': episodeTitle,
  'episodePosterUrl': episodePosterUrl,
  'timestamp': timestamp,
};

/// A library row as v2's `addToLibrary` stored it (`storage_service.dart:149`).
Map<String, Object?> v2Bookmark({
  String url = 'https://s',
  String? type = 'series',
}) => {
  'title': 'A Show',
  'url': url,
  'posterUrl': 'https://img.test/s.jpg',
  'bannerUrl': 'https://img.test/s-banner.jpg',
  'description': 'About the show.',
  'type': type,
  'provider': 'Provider',
};

Episode _episode(int season, int number) => Episode(
  name: 'S$season E$number',
  url: 'https://p.test/show/s${season}e$number',
  season: season,
  episode: number,
  description: 'What happens in $season/$number.',
  posterUrl: 'https://img.test/s${season}e$number.jpg',
  rating: 7.5,
  runtime: 42,
  airDate: '2021-0$season-0$number',
  airedAt: DateTime.utc(2021, season, number),
  dubStatus: DubStatus.subbed,
  headers: const {'Cookie': 'c'},
  streams: [const StreamResult(url: 'https://cdn.test/e.m3u8', source: 'x')],
);

/// A series with the fields v2 wrote that the downloads path never reads.
MultimediaItem sampleShow() => MultimediaItem(
  title: 'The Show',
  url: 'https://p.test/show',
  posterUrl: 'https://img.test/show.jpg',
  bannerUrl: 'https://img.test/show-banner.jpg',
  logoUrl: 'https://img.test/show-logo.png',
  description: 'A show.',
  contentType: MultimediaContentType.series,
  provider: 'ProviderOne',
  year: 2021,
  duration: 45,
  syncData: const {'imdb': 'tt1234567', 'tmdb': '4242'},
  tmdbId: 4242,
  imdbId: 'tt1234567',
  source: 'addon',
  addonUrl: 'https://addon.test/manifest.json',
  streamAddonUrl: 'https://other.test/manifest.json',
  addonType: 'series',
  headers: const {'Referer': 'https://p.test/'},
  score: 8.4,
  tags: const ['drama'],
  cast: [Actor(name: 'An Actor')],
  trailers: [Trailer(url: 'https://p.test/trailer.mp4')],
  recommendations: [
    MultimediaItem(
      title: 'Another',
      url: 'https://p.test/other',
      posterUrl: 'https://img.test/other.jpg',
    ),
  ],
  episodes: [
    for (var season = 1; season <= 2; season++)
      for (var number = 1; number <= 3; number++) _episode(season, number),
  ],
);

MultimediaItem sampleFilm() => MultimediaItem(
  title: 'A Film',
  url: 'https://p.test/film',
  posterUrl: 'https://img.test/film.jpg',
  description: 'A film.',
  provider: 'ProviderOne',
  year: 2019,
  duration: 118,
  tmdbId: 77,
);

/// What `saveDownloadMetadata` stored (`storage_service.dart:916-927`), as the
/// reader hands it over: plain data.
Map<String, Object?> v2Download(
  MultimediaItem item, {
  Episode? episode,
  Object? timestamp = 1700000000000,
}) => jsonDecode(
  jsonEncode({
    'item': item.toJson(),
    'episode': episode?.toJson(),
    'timestamp': timestamp,
  }),
) as Map<String, Object?>;

/// What `jsonEncode` makes of the box, to see whether mapping changed it.
String _snapshot(Map<Object, Object?> box) =>
    jsonEncode({for (final e in box.entries) '${e.key}': e.value});

// Top-level so that each closure holds the box and nothing else.
Future<({Mapped<HistoryEntry> titles, Mapped<EpisodeProgressEntry> episodes})>
_historyInIsolate(Map<Object, Object?> box) =>
    Isolate.run(() => mapHistory(box));

Future<Mapped<Bookmark>> _libraryInIsolate(Map<Object, Object?> box) =>
    Isolate.run(() => mapLibrary(box, importedAtMs: 77));

Future<Mapped<DownloadRecord>> _downloadsInIsolate(Map<Object, Object?> box) =>
    Isolate.run(() => mapDownloads(box));

Future<Mapped<(String key, String value)>> _extensionDataInIsolate(
  Map<Object, Object?> box,
) => Isolate.run(() => mapExtensionData(box));

/// Marks a field that is left out of a row.
const Object _absent = Object();

/// Values of the wrong type for any field, and the empty ones.
final List<Object?> _wrongValues = <Object?>[
  null,
  true,
  0,
  7,
  -3,
  1.5,
  26.0,
  '',
  'x',
  '12',
  <Object?>[],
  <Object?>['a'],
  <String, Object?>{},
  <String, Object?>{'a': 1},
];

/// [row] with [field] set to [value], or without it when [value] is [_absent].
Map<String, Object?> _with(
  Map<String, Object?> row,
  String field,
  Object? value,
) {
  final copy = {...row};
  if (identical(value, _absent)) {
    copy.remove(field);
  } else {
    copy[field] = value;
  }
  return copy;
}

void main() {
  group('mapHistory', () {
    test('a title row and its EP_ rows, full URLs taken from the entries', () {
      final m = mapHistory({
        'https://s': v2Entry(
          url: 'https://s',
          lastEpisodeUrl: 'https://s/e2',
          season: 1,
          episode: 2,
        ),
        'EP_https://s/e2': v2Entry(
          url: 'https://s',
          lastEpisodeUrl: 'https://s/e2',
          position: 5,
          duration: 9,
        ),
      });
      expect(m.titles.rows.single.titleUrl, 'https://s');
      expect(
        m.episodes.rows.single,
        isA<EpisodeProgressEntry>()
            .having((e) => e.episodeUrl, 'url', 'https://s/e2')
            .having((e) => e.titleUrl, 'title', 'https://s'),
      );
      expect(m.titles.skipped, isEmpty);
      expect(m.episodes.skipped, isEmpty);
    });

    test('an md5 key still maps through the entry url', () {
      final longTitle = 'https://site.test/title/${'a' * 300}';
      final longEpisode = '$longTitle/season-1/episode-2';
      expect(v2Key(longTitle), hasLength(32));
      final m = mapHistory({
        v2Key(longTitle): v2Entry(url: longTitle, lastEpisodeUrl: longEpisode),
        'EP_${v2Key(longEpisode)}': v2Entry(
          url: longTitle,
          lastEpisodeUrl: longEpisode,
        ),
      });
      expect(m.titles.rows.single.titleUrl, longTitle);
      expect(m.episodes.rows.single.episodeUrl, longEpisode);
      expect(m.episodes.rows.single.titleUrl, longTitle);
    });

    test('non-map rows and rows without url are skipped with a reason', () {
      final m = mapHistory({
        'a': 5,
        'b': {...v2Entry(), 'url': null},
      });
      expect(m.titles.rows, isEmpty);
      expect(m.titles.skipped, {'a': _rowNotMap, 'b': _noUrl});
      expect(m.titles.skipped.length, 2);
    });

    test('contentType, ids, add-on fields and timestamps carry over', () {
      // Every one of the 21 fields holds a value of its own.
      final row = <String, Object?>{
        'title': 'T',
        'url': 'https://s',
        'posterUrl': 'P',
        'bannerUrl': 'B',
        'description': 'D',
        'contentType': 'anime',
        'provider': 'Prov',
        'tmdbId': 1399,
        'imdbId': 'tt1',
        'source': 'src',
        'addonUrl': 'au',
        'addonType': 'at',
        'position': 111,
        'duration': 222,
        'lastStreamUrl': 'ls',
        'lastEpisodeUrl': 'https://s/e9',
        'season': 3,
        'episode': 9,
        'episodeTitle': 'ET',
        'episodePosterUrl': 'EPU',
        'timestamp': 1700000000123,
      };
      expect(row.length, 21);
      expect(row.values.toSet().length, 21);

      final m = mapHistory({'https://s': row, 'EP_https://s/e9': row});

      // v2's stored map, back out of the mapped row.
      expect(m.titles.rows.single.toV2Map(), row);
      expect(
        m.titles.rows.single,
        const HistoryEntry(
          titleUrl: 'https://s',
          title: 'T',
          posterUrl: 'P',
          bannerUrl: 'B',
          description: 'D',
          contentType: 'anime',
          provider: 'Prov',
          tmdbId: 1399,
          imdbId: 'tt1',
          source: 'src',
          addonUrl: 'au',
          addonType: 'at',
          positionMs: 111,
          durationMs: 222,
          lastStreamUrl: 'ls',
          lastEpisodeUrl: 'https://s/e9',
          season: 3,
          episode: 9,
          episodeTitle: 'ET',
          episodePosterUrl: 'EPU',
          updatedAtMs: 1700000000123,
        ),
      );
      // The EP_ row holds the fields of an episode.
      expect(
        m.episodes.rows.single,
        const EpisodeProgressEntry(
          episodeUrl: 'https://s/e9',
          titleUrl: 'https://s',
          season: 3,
          episode: 9,
          episodeTitle: 'ET',
          episodePosterUrl: 'EPU',
          lastStreamUrl: 'ls',
          positionMs: 111,
          durationMs: 222,
          updatedAtMs: 1700000000123,
        ),
      );
    });

    test('odd values are salvaged', () {
      final m = mapHistory({
        'https://s': {
          ...v2Entry(),
          'timestamp': 'x',
          'position': null,
          'duration': null,
          'tmdbId': '12',
          'season': 1.5,
          'episode': 3,
        },
        'EP_https://s/e1': {
          ...v2Entry(lastEpisodeUrl: 'https://s/e1'),
          'timestamp': 1.5,
          'position': null,
          'duration': '9',
          'season': '1',
          'episode': 4,
        },
      });
      final title = m.titles.rows.single;
      expect(title.updatedAtMs, 0);
      expect(title.positionMs, 0);
      expect(title.durationMs, 0);
      expect(title.tmdbId, isNull);
      expect(title.season, isNull);
      expect(title.episode, 3);

      final episode = m.episodes.rows.single;
      expect(episode.updatedAtMs, 0);
      expect(episode.positionMs, 0);
      expect(episode.durationMs, 0);
      expect(episode.season, isNull);
      expect(episode.episode, 4);
      expect(m.titles.skipped, isEmpty);
      expect(m.episodes.skipped, isEmpty);
    });

    test('rows that cannot be placed are skipped, each with its reason', () {
      final m = mapHistory({
        'a': 5,
        'b': 'text',
        'c': null,
        'd': <Object?>[],
        'e': {...v2Entry(), 'url': null},
        'f': {...v2Entry(), 'url': ''},
        'g': {...v2Entry(), 'url': 5},
        'h': {...v2Entry()}..remove('url'),
        'i': {
          ...v2Entry(),
          'url': <Object?>['https://s'],
        },
        'EP_j': 7,
        'EP_k': {...v2Entry(lastEpisodeUrl: 'https://s/e'), 'url': null},
        'EP_l': {...v2Entry(lastEpisodeUrl: 'https://s/e'), 'url': ''},
        'EP_${v2Key('x' * 300)}': v2Entry(),
        'kept': v2Entry(url: 'https://kept'),
      });
      expect(m.titles.rows.single.titleUrl, 'https://kept');
      expect(m.titles.skipped, {
        'a': _rowNotMap,
        'b': _rowNotMap,
        'c': _rowNotMap,
        'd': _rowNotMap,
        'e': _noUrl,
        'f': _noUrl,
        'g': _noUrl,
        'h': _noUrl,
        'i': _noUrl,
      });
      expect(m.episodes.rows, isEmpty);
      expect(m.episodes.skipped, {
        'EP_j': _rowNotMap,
        'EP_k': _noUrl,
        'EP_l': _noUrl,
        'EP_${v2Key('x' * 300)}': _noEpisodeUrl,
      });
    });

    group('the episode URL of an EP_ row', () {
      final md5Name = v2Key('x' * 300);

      /// An EP_ row under [key] whose entry has [lastEpisodeUrl] (or none), and
      /// the episode URL it maps to, or null for a row that is skipped.
      String? episodeUrlOf(String key, Object? lastEpisodeUrl) {
        final m = mapHistory({
          key: {...v2Entry(), 'lastEpisodeUrl': lastEpisodeUrl},
        });
        expect(
          m.episodes.rows.length + m.episodes.skipped.length,
          1,
          reason: 'mapped or skipped, once',
        );
        expect(m.titles.rows, isEmpty);
        expect(m.titles.skipped, isEmpty);
        return m.episodes.rows.isEmpty
            ? null
            : m.episodes.rows.single.episodeUrl;
      }

      test('is lastEpisodeUrl, even when the key says another', () {
        expect(
          episodeUrlOf('EP_https://s/from-key', 'https://s/from-entry'),
          'https://s/from-entry',
        );
        expect(
          episodeUrlOf('EP_$md5Name', 'https://s/the-long-url'),
          'https://s/the-long-url',
        );
      });

      test('else the key without its prefix', () {
        expect(episodeUrlOf('EP_https://s/e2', null), 'https://s/e2');
        expect(episodeUrlOf('EP_https://s/e2', ''), 'https://s/e2');
        expect(episodeUrlOf('EP_https://s/e2', 7), 'https://s/e2');
        expect(episodeUrlOf('EP_https://s/e2', <Object?>['x']), 'https://s/e2');
        // Only the prefix goes: a URL that holds EP_ again keeps it.
        expect(episodeUrlOf('EP_EP_https://s/e2', null), 'EP_https://s/e2');
      });

      test(
        'else the row is skipped: an md5 hides the URL, and no key is none',
        () {
          expect(episodeUrlOf('EP_$md5Name', null), isNull);
          expect(episodeUrlOf('EP_$md5Name', ''), isNull);
          expect(episodeUrlOf('EP_', null), isNull);
        },
      );

      test('an md5 is exactly 32 lowercase hex characters', () {
        const hex = 'abcdef0123456789';
        const lower32 = hex + hex;
        expect(lower32, hasLength(32));
        // None of these is an md5, so each is taken as the URL.
        for (final name in [
          lower32.substring(1), // 31
          '${lower32}0', // 33
          lower32.toUpperCase(), // upper case
          '${lower32.substring(0, 31)}g', // not hex
          '$lower32/more', // not at the end
          'path/$lower32', // not at the start
          '$lower32\n', // a trailing newline
        ]) {
          expect(episodeUrlOf('EP_$name', null), name, reason: name);
        }
        expect(episodeUrlOf('EP_$lower32', null), isNull);
      });
    });

    test('an EP_ row keeps its own episode fields, not the title row\'s', () {
      final m = mapHistory({
        'https://s': v2Entry(
          lastEpisodeUrl: 'https://s/e2',
          season: 1,
          episode: 2,
          episodeTitle: 'Two',
          position: 200,
        ),
        'EP_https://s/e1': v2Entry(
          lastEpisodeUrl: 'https://s/e1',
          season: 1,
          episode: 1,
          episodeTitle: 'One',
          position: 100,
          lastStreamUrl: 'https://cdn.test/one.m3u8',
        ),
      });
      expect(m.titles.rows.single.episode, 2);
      expect(m.titles.rows.single.positionMs, 200);
      final episode = m.episodes.rows.single;
      expect(episode.episodeUrl, 'https://s/e1');
      expect(episode.episode, 1);
      expect(episode.episodeTitle, 'One');
      expect(episode.positionMs, 100);
      expect(episode.lastStreamUrl, 'https://cdn.test/one.m3u8');
    });

    test('only a key that starts with EP_ makes an episode row', () {
      const keys = [
        'EP-https://a',
        'Ep_https://b',
        'ep_https://c',
        'EPhttps://d',
        'E',
        'EP',
        'https://EP_e',
        ' EP_f',
      ];
      final m = mapHistory({
        for (var i = 0; i < keys.length; i++)
          keys[i]: v2Entry(url: 'https://t$i'),
      });
      expect(m.episodes.rows, isEmpty);
      expect(m.episodes.skipped, isEmpty);
      expect(
        [for (final r in m.titles.rows) r.titleUrl],
        [for (var i = 0; i < keys.length; i++) 'https://t$i'],
      );
    });

    group('a TMDB title, which v2 gave no address (5A-R6)', () {
      /// The row v2.9 kept for the last such title, or its `EP_` row.
      Map<String, Object?> played({
        String contentType = 'series',
        Object? tmdbId = 1399,
        Object? source,
        int? season = 2,
        int? episode = 5,
      }) => {
        ...v2Entry(
          url: '',
          provider: 'Unknown',
          contentType: contentType,
          lastEpisodeUrl: '',
          season: season,
          episode: episode,
          addonUrl: null,
          addonType: null,
        ),
        'tmdbId': tmdbId,
        'source': source,
      };

      test('goes by its number, with tmdb as its source', () {
        for (final source in [null, '']) {
          final m = mapHistory({
            '': played(source: source),
            'EP_': played(source: source),
          });
          final title = m.titles.rows.single;
          expect(title.titleUrl, 'tmdb:tv:1399');
          expect(title.source, 'tmdb');
          expect(title.lastEpisodeUrl, 'tmdb:tv:1399:2:5');
          expect((title.season, title.episode), (2, 5));
          expect(title.positionMs, 1500);
          final episode = m.episodes.rows.single;
          expect(episode.episodeUrl, 'tmdb:tv:1399:2:5');
          expect(episode.titleUrl, 'tmdb:tv:1399');
          expect(episode.positionMs, 1500);
          expect({...m.titles.skipped, ...m.episodes.skipped}, isEmpty);
        }
      });

      test('a film has no episode, and anything that is no film is a show', () {
        HistoryEntry titleOf(String contentType) => mapHistory({
          '': played(contentType: contentType, season: null, episode: null),
        }).titles.rows.single;

        expect(titleOf('movie').titleUrl, 'tmdb:movie:1399');
        expect(titleOf('movie').lastEpisodeUrl, isNull);
        for (final show in ['series', 'tv', 'anime', 'cartoon']) {
          expect(titleOf(show).titleUrl, 'tmdb:tv:1399', reason: show);
        }
      });

      test('each of the two rows goes by its own number', () {
        final m = mapHistory({
          '': played(tmdbId: 1, season: 3, episode: 4),
          'EP_': played(tmdbId: 2, season: 1, episode: 0),
        });
        expect(m.titles.rows.single.lastEpisodeUrl, 'tmdb:tv:1:3:4');
        expect(m.episodes.rows.single.episodeUrl, 'tmdb:tv:2:1:0');
        expect(m.episodes.rows.single.titleUrl, 'tmdb:tv:2');
      });

      test('stays out when nothing says whose number it is', () {
        final rows = {
          'v2.8, without the field': played()..remove('source'),
          "AniList's": played(source: 'anilist'),
          "an add-on's": played(source: 'addon'),
          'no number': played(tmdbId: null),
          'a text': played(tmdbId: '1399'),
          'zero': played(tmdbId: 0),
          'too long': played(tmdbId: 1000000000),
        };
        for (final MapEntry(key: name, value: row) in rows.entries) {
          final m = mapHistory({'': row, 'EP_': row});
          expect(m.titles.rows, isEmpty, reason: name);
          expect(m.titles.skipped, {'': _noUrl}, reason: name);
          expect(m.episodes.rows, isEmpty, reason: name);
          expect(m.episodes.skipped, {'EP_': _noEpisodeUrl}, reason: name);
        }
      });

      test('an episode that no key can hold is left out, and its title is '
          'not', () {
        for (final (season, episode) in [
          (null, 5),
          (2, null),
          (-1, 5),
          (2, 100000),
        ]) {
          final row = played(season: season, episode: episode);
          final m = mapHistory({'': row, 'EP_': row});
          expect(m.titles.rows.single.titleUrl, 'tmdb:tv:1399');
          expect(m.titles.rows.single.lastEpisodeUrl, isNull);
          expect(m.episodes.skipped, {'EP_': _noEpisodeUrl});
        }
      });

      test('a title with an address keeps it, and its source', () {
        final row = v2Entry(source: null, lastEpisodeUrl: 'https://s/e2');
        final m = mapHistory({'https://s': row, 'EP_https://s/e2': row});
        expect(m.titles.rows.single.titleUrl, 'https://s');
        expect(m.titles.rows.single.source, isNull);
        expect(m.titles.rows.single.lastEpisodeUrl, 'https://s/e2');
        expect(m.episodes.rows.single.episodeUrl, 'https://s/e2');
      });
    });

    test('names lose the escapes of HTML, and nothing else changes', () {
      final row = {
        ...v2Entry(
          title: 'Tom &amp; Jerry &#8211; &quot;Best&quot;',
          episodeTitle: 'Q&amp;A',
          description: 'A cat &amp; a mouse.',
          posterUrl: 'https://img.test/p.jpg?a=1&amp;b=2',
          lastEpisodeUrl: 'https://s/e?a=1&amp;b=2',
        ),
      };
      final m = mapHistory({'https://s': row, 'EP_https://s/e': row});
      final title = m.titles.rows.single;
      expect(title.title, 'Tom & Jerry \u2013 "Best"');
      expect(title.episodeTitle, 'Q&A');
      expect(title.description, 'A cat &amp; a mouse.');
      expect(title.posterUrl, 'https://img.test/p.jpg?a=1&amp;b=2');
      expect(title.lastEpisodeUrl, 'https://s/e?a=1&amp;b=2');
      expect(m.episodes.rows.single.episodeTitle, 'Q&A');
      expect(m.episodes.rows.single.episodeUrl, 'https://s/e?a=1&amp;b=2');

      // A name that only holds the sign is as it was.
      for (final name in ['Tom & Jerry', 'AT&T', '&', '&;', '&nosuch;']) {
        final same = mapHistory({'https://s': v2Entry(title: name)});
        expect(same.titles.rows.single.title, name);
      }
    });

    test("an add-on's row of v2.8, a cs3data address, a live channel and any "
        'stamp come over as they are', () {
      const data = 'cs3data:{"id":7,"name":"A & B"}';
      final rows = {
        'tt0944947': v2Entry(url: 'tt0944947', provider: 'Add-on')
          ..remove('source'),
        data: v2Entry(url: data, provider: 'com.lagradost.Sample'),
        'https://live.test/1': v2Entry(
          url: 'https://live.test/1',
          contentType: 'livestream',
          provider: 'Unknown',
          title: 'Error: no title',
        ),
        '/storage/film.mkv': v2Entry(
          url: '/storage/film.mkv',
          provider: 'Lokal',
        ),
      };
      final m = mapHistory(rows);
      expect(m.titles.skipped, isEmpty);
      expect(
        [
          for (final row in m.titles.rows)
            (row.titleUrl, row.provider, row.source, row.contentType),
        ],
        [
          ('tt0944947', 'Add-on', null, 'series'),
          (data, 'com.lagradost.Sample', 'addon', 'series'),
          ('https://live.test/1', 'Unknown', 'addon', 'livestream'),
          ('/storage/film.mkv', 'Lokal', 'addon', 'series'),
        ],
      );
      expect(m.titles.rows[2].title, 'Error: no title');
    });

    test('an EP_ row whose title row is gone still maps', () {
      final m = mapHistory({
        'EP_https://s/e1': v2Entry(lastEpisodeUrl: 'https://s/e1'),
      });
      expect(m.titles.rows, isEmpty);
      expect(m.episodes.rows.single.titleUrl, 'https://s');
    });

    test('rows come out in the box order', () {
      final m = mapHistory({
        'https://c': v2Entry(url: 'https://c'),
        'EP_https://c/2': v2Entry(
          url: 'https://c',
          lastEpisodeUrl: 'https://c/2',
        ),
        'https://a': v2Entry(url: 'https://a'),
        'EP_https://c/1': v2Entry(
          url: 'https://c',
          lastEpisodeUrl: 'https://c/1',
        ),
        'https://b': v2Entry(url: 'https://b'),
      });
      expect(
        [for (final r in m.titles.rows) r.titleUrl],
        ['https://c', 'https://a', 'https://b'],
      );
      expect(
        [for (final r in m.episodes.rows) r.episodeUrl],
        ['https://c/2', 'https://c/1'],
      );
    });

    test('a row under an int key maps through its url', () {
      // v2 never wrote one and its getWatchHistory would have thrown; what the
      // row says is still readable.
      final m = mapHistory({7: v2Entry(url: 'https://int-key')});
      expect(m.titles.rows.single.titleUrl, 'https://int-key');
    });

    test('type is read before contentType, then movie, as HistoryItem.fromMap '
        'does', () {
      final m = mapHistory({
        'a': {...v2Entry(url: 'https://a'), 'type': 'anime'},
        'b': {...v2Entry(url: 'https://b'), 'type': 7},
        'c': {...v2Entry(url: 'https://c'), 'contentType': null},
        'd': {...v2Entry(url: 'https://d')}..remove('contentType'),
        'e': {...v2Entry(url: 'https://e'), 'contentType': 7},
        'f': {...v2Entry(url: 'https://f'), 'contentType': 'TV'},
        'g': {...v2Entry(url: 'https://g'), 'contentType': ''},
      });
      expect(
        [for (final r in m.titles.rows) r.contentType],
        [
          'anime', // type wins
          'series', // type is not a string: contentType
          'movie', // none
          'movie',
          'movie', // contentType is not a string
          'TV', // the stored string, not normalised
          '', // the empty string is a string
        ],
      );
    });

    test('every field reads like HistoryItem.fromMap, or is salvaged', () {
      // Each field of the 21 and `type` in turn: left out, and given each value
      // of the wrong type. Where v2's reader accepts the row, the mapper must
      // say what it says; where v2 threw a TypeError, the mapper must not, and
      // gives the field's default.
      const defaults = <String, Object?>{
        'title': '',
        'posterUrl': '',
        'bannerUrl': null,
        'description': null,
        'provider': null,
        'tmdbId': null,
        'imdbId': null,
        'source': null,
        'addonUrl': null,
        'addonType': null,
        'position': 0,
        'duration': 0,
        'lastStreamUrl': null,
        'lastEpisodeUrl': null,
        'season': null,
        'episode': null,
        'episodeTitle': null,
        'episodePosterUrl': null,
        'timestamp': 0,
      };
      final base = v2Entry(
        lastEpisodeUrl: 'https://s/e2',
        season: 1,
        episode: 2,
      );
      var accepted = 0;
      var salvaged = 0;
      for (final field in [...base.keys.where((k) => k != 'url'), 'type']) {
        for (final value in [_absent, ..._wrongValues]) {
          final row = _with(base, field, value);
          Map<String, Object?>? v2;
          try {
            v2 = v2HistoryItem(row);
          } on TypeError {
            v2 = null;
          }
          final m = mapHistory({'https://s': row});
          final reason =
              '$field = ${identical(value, _absent) ? 'absent' : value}';
          expect(m.titles.skipped, isEmpty, reason: reason);
          final mapped = fieldsOfTitle(m.titles.rows.single);
          if (v2 != null) {
            accepted++;
            expect(mapped, v2, reason: reason);
          } else {
            salvaged++;
            // Everything but the bad field reads as it did.
            final good = v2HistoryItem(base);
            for (final key in mapped.keys) {
              if (key == field || (field == 'type' && key == 'contentType')) {
                continue;
              }
              expect(mapped[key], good[key], reason: '$reason: $key');
            }
            if (field == 'type') {
              // type is not a string, so contentType is read.
              expect(mapped['contentType'], MultimediaContentType.series);
            } else if (field == 'contentType') {
              // contentType is not a string, and there is no type: movie.
              expect(mapped['contentType'], MultimediaContentType.movie);
            } else {
              expect(mapped[field], defaults[field], reason: reason);
            }
          }
        }
      }
      // Both branches ran.
      expect(accepted, greaterThan(50));
      expect(salvaged, greaterThan(50));
    });

    test('every field of an EP_ row reads like the title row\'s, or is '
        'salvaged', () {
      // The fields an EP_ row keeps are read as HistoryItem.fromMap and the
      // position and duration getters read them: where v2 accepts the value,
      // the mapper says what v2 says; where v2 threw, the mapper gives the
      // field's default.
      const defaults = <String, Object?>{
        'season': null,
        'episode': null,
        'episodeTitle': null,
        'episodePosterUrl': null,
        'lastStreamUrl': null,
        'position': 0,
        'duration': 0,
        'timestamp': 0,
      };
      final base = v2Entry(
        lastEpisodeUrl: 'https://s/e2',
        season: 1,
        episode: 2,
        position: 70,
        duration: 80,
      );
      final good = v2HistoryItem(base);
      var accepted = 0;
      var salvaged = 0;
      for (final field in defaults.keys) {
        for (final value in [_absent, ..._wrongValues]) {
          final row = _with(base, field, value);
          Map<String, Object?>? v2;
          try {
            v2 = v2HistoryItem(row);
          } on TypeError {
            v2 = null;
          }
          final e = mapHistory({'EP_https://s/e2': row}).episodes.rows.single;
          final mapped = <String, Object?>{
            'season': e.season,
            'episode': e.episode,
            'episodeTitle': e.episodeTitle,
            'episodePosterUrl': e.episodePosterUrl,
            'lastStreamUrl': e.lastStreamUrl,
            'position': e.positionMs,
            'duration': e.durationMs,
            'timestamp': e.updatedAtMs,
          };
          final reason =
              '$field = ${identical(value, _absent) ? 'absent' : value}';
          expect(e.episodeUrl, 'https://s/e2', reason: reason);
          expect(e.titleUrl, 'https://s', reason: reason);
          if (v2 != null) {
            accepted++;
            for (final key in defaults.keys) {
              expect(mapped[key], v2[key], reason: '$reason: $key');
            }
          } else {
            salvaged++;
            for (final key in defaults.keys) {
              expect(
                mapped[key],
                key == field ? defaults[key] : good[key],
                reason: '$reason: $key',
              );
            }
          }
        }
      }
      expect(accepted, greaterThan(20));
      expect(salvaged, greaterThan(20));
    });
  });

  group('mapLibrary', () {
    test('the Hive key becomes legacyKey and type becomes contentType', () {
      final m = mapLibrary({
        'k': {'url': 'u', 'type': 'series'},
        'm': {'url': 'u2'},
      }, importedAtMs: 1700000000000);
      expect(m.skipped, isEmpty);
      final series = m.rows[0];
      expect(series.legacyKey, 'k');
      expect(series.url, 'u');
      expect(series.contentType, 'series');
      // Neither type nor contentType: v2's parseContentType(null) is movie.
      expect(m.rows[1].legacyKey, 'm');
      expect(m.rows[1].contentType, 'movie');
    });

    test('rows without a url are skipped with a reason', () {
      final m = mapLibrary({
        'k': {'title': 'A'},
        'j': {'url': ''},
      }, importedAtMs: 1);
      expect(m.rows, isEmpty);
      expect(m.skipped, {'k': _noUrl, 'j': _noUrl});
      expect(m.skipped.length, 2);
    });

    test('a row v2 wrote carries over whole, stamped with the import time', () {
      final m = mapLibrary({
        'https://s': v2Bookmark(url: 'https://s'),
      }, importedAtMs: 1700000000555);
      expect(
        m.rows.single,
        Bookmark(
          url: 'https://s',
          legacyKey: 'https://s',
          title: 'A Show',
          posterUrl: 'https://img.test/s.jpg',
          bannerUrl: 'https://img.test/s-banner.jpg',
          description: 'About the show.',
          contentType: 'series',
          provider: 'Provider',
          addedAtMs: 1700000000555,
        ),
      );
    });

    test('every row gets the same import time', () {
      final m = mapLibrary({
        for (var i = 0; i < 5; i++) 'u$i': v2Bookmark(url: 'u$i'),
      }, importedAtMs: 42);
      expect({for (final b in m.rows) b.addedAtMs}, {42});
    });

    test('a long URL keeps the md5 v2 keyed it by, and its full url', () {
      final long = 'https://site.test/title/${'a' * 300}';
      final m = mapLibrary({
        v2Key(long): v2Bookmark(url: long),
      }, importedAtMs: 1);
      expect(m.rows.single.url, long);
      expect(m.rows.single.legacyKey, v2Key(long));
      expect(m.rows.single.legacyKey, Bookmark.legacyKeyFor(long));
    });

    test('the key is kept as it is, even when it is not the url', () {
      // v2 listed in key order, so the order of the box survives the move. The
      // box order here is neither the order of the keys nor of the urls.
      final m = mapLibrary({
        'zzz': v2Bookmark(url: 'https://b'),
        'aaa': v2Bookmark(url: 'https://c'),
        'mmm': v2Bookmark(url: 'https://a'),
      }, importedAtMs: 1);
      expect(
        [for (final b in m.rows) (b.legacyKey, b.url)],
        [('zzz', 'https://b'), ('aaa', 'https://c'), ('mmm', 'https://a')],
      );
    });

    test('contentType is type, else contentType, else movie, as stored', () {
      final m = mapLibrary({
        'a': {'url': 'a', 'type': 'anime', 'contentType': 'series'},
        'b': {'url': 'b', 'contentType': 'series'},
        'c': {'url': 'c', 'type': 7, 'contentType': 'series'},
        'd': {'url': 'd', 'type': null},
        'e': {'url': 'e', 'type': 7},
        'f': {'url': 'f', 'type': 'TV'},
        'g': {'url': 'g', 'type': ''},
      }, importedAtMs: 1);
      expect(
        [for (final b in m.rows) b.contentType],
        ['anime', 'series', 'series', 'movie', 'movie', 'TV', ''],
      );
    });

    test('non-map rows are skipped, and an int key still maps', () {
      final m = mapLibrary({
        3: v2Bookmark(url: 'https://int-key'),
        'a': 'text',
        'b': null,
        'c': <Object?>[],
      }, importedAtMs: 1);
      expect(m.rows.single.url, 'https://int-key');
      expect(m.rows.single.legacyKey, '3');
      expect(m.skipped, {'a': _rowNotMap, 'b': _rowNotMap, 'c': _rowNotMap});
    });

    test('its name loses the escapes of HTML, and its key does not', () {
      const url = 'https://s?a=1&amp;b=2';
      final m = mapLibrary({
        url: {...v2Bookmark(url: url), 'title': 'Tom &amp; Jerry'},
      }, importedAtMs: 1);
      expect(m.rows.single.title, 'Tom & Jerry');
      expect((m.rows.single.url, m.rows.single.legacyKey), (url, url));
    });

    test('every field reads like getLibraryItems, or is salvaged', () {
      const defaults = <String, Object?>{
        'title': '',
        'posterUrl': '',
        'bannerUrl': null,
        'description': null,
        'provider': null,
      };
      final base = {...v2Bookmark(), 'contentType': 'anime'};
      var accepted = 0;
      var salvaged = 0;
      for (final field in [
        'title',
        'posterUrl',
        'bannerUrl',
        'description',
        'type',
        'contentType',
        'provider',
      ]) {
        for (final value in [_absent, ..._wrongValues]) {
          final row = _with(base, field, value);
          Map<String, Object?>? v2;
          try {
            v2 = v2LibraryItem(row);
          } on TypeError {
            v2 = null;
          }
          final m = mapLibrary({'https://s': row}, importedAtMs: 1);
          final reason =
              '$field = ${identical(value, _absent) ? 'absent' : value}';
          expect(m.skipped, isEmpty, reason: reason);
          final mapped = fieldsOfBookmark(m.rows.single);
          if (v2 != null) {
            accepted++;
            expect(mapped, v2, reason: reason);
          } else {
            salvaged++;
            final good = v2LibraryItem(base);
            for (final key in mapped.keys) {
              if (key == field || (key == 'contentType' && field == 'type')) {
                continue;
              }
              expect(mapped[key], good[key], reason: '$reason: $key');
            }
            if (field == 'type') {
              // type is not a string, so contentType is read.
              expect(mapped['contentType'], MultimediaContentType.anime);
            } else if (field == 'contentType') {
              expect(mapped['contentType'], MultimediaContentType.series);
            } else {
              expect(mapped[field], defaults[field], reason: reason);
            }
          }
        }
      }
      expect(accepted, greaterThan(20));
      expect(salvaged, greaterThan(20));
    });
  });

  group('mapDownloads', () {
    test('MultimediaItem.fromJson then DownloadTitle.fromItem; bad JSON is '
        'skipped', () {
      final show = sampleShow();
      final episode = show.episodes![3];
      final m = mapDownloads({
        'task-1': v2Download(show, episode: episode, timestamp: 1700000000999),
        'task-2': {'item': 'not a map', 'episode': null, 'timestamp': 5},
      });

      expect(m.rows.single.taskId, 'task-1');
      expect(m.rows.single.createdAtMs, 1700000000999);
      expect(
        m.rows.single.title,
        DownloadTitle.fromItem(
          MultimediaItem.fromJson(
            Map<String, dynamic>.from(v2Download(show)['item']! as Map),
          ),
        ),
      );
      expect(m.rows.single.episode?.url, episode.url);
      expect(m.rows.single.episode?.season, 2);
      expect(m.rows.single.episode?.episode, 1);
      expect(m.skipped, {'task-2': _itemNotMap});
    });

    test('a title for adults comes over as one', () {
      for (final isAdult in [true, false]) {
        final item = MultimediaItem(
          title: 'A Film',
          url: 'tmdb:movie:77',
          posterUrl: '',
          isAdult: isAdult,
        );
        final row = mapDownloads({'t': v2Download(item)}).rows.single;
        expect(row.title.isAdult, isAdult);
      }
    });

    test('a film has no episode, and keeps the whole slim item', () {
      final film = sampleFilm();
      final m = mapDownloads({'task-f': v2Download(film)});
      final record = m.rows.single;
      expect(record.episode, isNull);
      expect(record.title.title, 'A Film');
      expect(record.title.contentType, MultimediaContentType.movie);
      expect(record.title.tmdbId, 77);
      expect(record.title.year, 2019);
      expect(record.title.episodes, isEmpty);
    });

    test('a title without an address goes by its TMDB number, and gets tmdb as '
        'its source', () {
      MultimediaItem item({
        String url = '',
        MultimediaContentType type = MultimediaContentType.movie,
        int? tmdbId = 900010,
        String? source,
      }) => MultimediaItem(
        title: 'Sample',
        url: url,
        posterUrl: 'https://img.test/sample.jpg',
        contentType: type,
        tmdbId: tmdbId,
        source: source,
      );
      final pilot = Episode(name: 'Pilot', url: '', season: 1, episode: 2);
      DownloadRecord mapped(MultimediaItem item, [Episode? episode]) =>
          mapDownloads({'t': v2Download(item, episode: episode)}).rows.single;

      final film = mapped(item());
      expect(film.key, (title: 'tmdb:movie:900010', episode: null));
      expect((film.title.source, film.title.url), ('tmdb', ''));

      final show = mapped(item(type: MultimediaContentType.series), pilot);
      expect(show.key, (title: 'tmdb:tv:900010', episode: '1:2:none'));
      expect(show.title.source, 'tmdb');

      // These have no TMDB key, so nothing says that TMDB knows them.
      final aniList = mapped(item(source: 'anilist'), pilot);
      expect((aniList.key.title, aniList.title.source), ('Sample', 'anilist'));
      final unknown = mapped(item(tmdbId: null));
      expect((unknown.key.title, unknown.title.source), ('Sample', null));
      final own = mapped(item(url: 'https://p.test/film'));
      expect(own.key.title, 'https://p.test/film');
      expect(own.title.source, isNull);
    });

    test("a film's own entry, which v2 saved with it, is no episode", () {
      final entry = Episode(
        name: 'A Film',
        url: 'cs3data:{"id":42}',
        season: 1,
        episode: 1,
      );
      final item = sampleFilm().copyWith(episodes: [entry]);
      final m = mapDownloads({'t': v2Download(item, episode: entry)});
      final record = m.rows.single;
      expect(record.key, (title: 'https://p.test/film', episode: null));
      expect(record.episode?.url, 'cs3data:{"id":42}');
    });

    test('a numbered CloudStream entry has its name in its key, for v2 may '
        'have counted the number', () {
      final special = Episode(
        name: 'Making of',
        url: 'cs3data:eyJpZCI6MTN9',
        season: 1,
        episode: 13,
      );
      final show = sampleShow();
      final m = mapDownloads({'t': v2Download(show, episode: special)});
      expect(m.rows.single.key, (
        title: show.url,
        episode: '1:13:none:Making of',
      ));
    });

    test('v2NamesOf gives the names as the source wrote them', () {
      final film = v2Download(sampleFilm().copyWith(title: 'Q&amp;A'));
      expect(v2NamesOf(film), (title: 'Q&amp;A', episode: null));
      final show = v2Download(
        sampleShow(),
        episode: Episode(name: 'Tom &amp; Jerry', url: 'https://p.test/1'),
      );
      expect(v2NamesOf(show), (title: 'The Show', episode: 'Tom &amp; Jerry'));
      for (final row in <Object?>[
        null,
        5,
        <String, Object?>{},
        {'item': 5},
        {
          'item': {'title': 5},
        },
      ]) {
        expect(v2NamesOf(row), isNull, reason: '$row');
      }
    });

    test('the record is the one DownloadRecord.of makes from the objects', () {
      // The same keying the store's save uses, so an imported record gets the
      // snapshot a save of the same item would.
      final show = sampleShow();
      final episode = show.episodes![0];
      final m = mapDownloads({
        'task-1': v2Download(show, episode: episode, timestamp: 12),
      });
      final stored = v2Download(show, episode: episode, timestamp: 12);
      final item = MultimediaItem.fromJson(
        Map<String, dynamic>.from(stored['item']! as Map),
      );
      final back = Episode.fromJson(
        Map<String, dynamic>.from(stored['episode']! as Map),
      );
      final expected = DownloadRecord.of(
        taskId: 'task-1',
        item: item,
        episode: back,
        createdAtMs: 12,
      );
      expect(m.rows.single, expected);
      expect(m.rows.single.title.itemHash, expected.title.itemHash);
    });

    test('the task id is the Hive key, and the order is the box order', () {
      final m = mapDownloads({
        'b-task': v2Download(sampleFilm()),
        'a-task': v2Download(sampleShow()),
      });
      expect([for (final r in m.rows) r.taskId], ['b-task', 'a-task']);
    });

    test('createdAtMs is the timestamp when it is an int, else 0', () {
      final film = sampleFilm();
      Object? at(Object? timestamp) {
        final entry = {...v2Download(film), 'timestamp': timestamp};
        return mapDownloads({'t': entry}).rows.single.createdAtMs;
      }

      expect(at(1700000000000), 1700000000000);
      expect(at(0), 0);
      expect(at(null), 0);
      expect(at('1700000000000'), 0);
      expect(at(1.5), 0);
      expect(at(true), 0);
      expect(at(<Object?>[1]), 0);
      expect(
        mapDownloads({
          't': {...v2Download(film)}..remove('timestamp'),
        }).rows.single.createdAtMs,
        0,
      );
    });

    test('a row that cannot be read is skipped, each with its reason', () {
      final show = sampleShow();
      final good = v2Download(show, episode: show.episodes![0]);
      Map<String, Object?> itemWith(String field, Object? value) => {
        ...good,
        'item': {...(good['item']! as Map<String, Object?>), field: value},
      };
      Map<String, Object?> episodeWith(String field, Object? value) => {
        ...good,
        'episode': {
          ...(good['episode']! as Map<String, Object?>),
          field: value,
        },
      };
      final m = mapDownloads({
        'ok': good,
        'not-a-map': 5,
        'null-row': null,
        'no-item': {'episode': null, 'timestamp': 1},
        'null-item': {...good, 'item': null},
        'list-item': {...good, 'item': <Object?>[]},
        'title-not-text': itemWith('title', 5),
        'episodes-not-a-list': itemWith('episodes', 'x'),
        'sync-data-not-text': itemWith('syncData', <String, Object?>{'a': 1}),
        'episode-text': {...good, 'episode': 'x'},
        'episode-list': {...good, 'episode': <Object?>[]},
        'episode-name-not-text': episodeWith('name', 5),
        'episode-streams-not-a-list': episodeWith('streams', 5),
        7: good,
      });
      expect(m.rows.single.taskId, 'ok');
      expect(m.skipped, {
        'not-a-map': _rowNotMap,
        'null-row': _rowNotMap,
        'no-item': _itemNotMap,
        'null-item': _itemNotMap,
        'list-item': _itemNotMap,
        'title-not-text': _itemUnreadable,
        'episodes-not-a-list': _itemUnreadable,
        'sync-data-not-text': _itemUnreadable,
        'episode-text': _episodeNotMap,
        'episode-list': _episodeNotMap,
        'episode-name-not-text': _episodeUnreadable,
        'episode-streams-not-a-list': _episodeUnreadable,
        '7': _keyNotText,
      });
    });

    test('skips exactly the rows downloads_provider could not read', () {
      final show = sampleShow();
      final good = v2Download(show, episode: show.episodes![2], timestamp: 9);
      final corpus = <String, Map<String, Object?>>{
        'good': good,
        'film': v2Download(sampleFilm(), timestamp: 3),
        'no timestamp': {...good}..remove('timestamp'),
        'null timestamp': {...good, 'timestamp': null},
        'null episode': {...good, 'episode': null},
        'no episode': {...good}..remove('episode'),
        'no item': {...good}..remove('item'),
        'item text': {...good, 'item': 'x'},
        'item number': {...good, 'item': 5},
        'item empty map': {...good, 'item': <String, Object?>{}},
        'episode empty map': {...good, 'episode': <String, Object?>{}},
        'episode text': {...good, 'episode': 'x'},
        'item without type': {
          ...good,
          'item': {...(good['item']! as Map<String, Object?>)}..remove('type'),
        },
        'item with contentType': {
          ...good,
          'item': {
            ...(good['item']! as Map<String, Object?>),
            'type': null,
            'contentType': 'anime',
          },
        },
        'title not text': {
          ...good,
          'item': {...(good['item']! as Map<String, Object?>), 'title': 5},
        },
        'episodes not a list': {
          ...good,
          'item': {
            ...(good['item']! as Map<String, Object?>),
            'episodes': <String, Object?>{},
          },
        },
        'tmdbId text': {
          ...good,
          'item': {...(good['item']! as Map<String, Object?>), 'tmdbId': '5'},
        },
        'year text': {
          ...good,
          'item': {...(good['item']! as Map<String, Object?>), 'year': '2021'},
        },
        'episode season text': {
          ...good,
          'episode': {
            ...(good['episode']! as Map<String, Object?>),
            'season': '1',
          },
        },
      };
      var read = 0;
      var unread = 0;
      for (final MapEntry(key: name, value: entry) in corpus.entries) {
        ({MultimediaItem item, Episode? episode, int timestamp})? v2;
        try {
          v2 = v2DownloadItem(entry);
        } catch (_) {
          v2 = null;
        }
        final m = mapDownloads({'task': entry});
        if (v2 == null) {
          unread++;
          expect(m.rows, isEmpty, reason: name);
          expect(m.skipped.keys, ['task'], reason: name);
        } else {
          read++;
          expect(m.skipped, isEmpty, reason: name);
          expect(
            m.rows.single,
            DownloadRecord.of(
              taskId: 'task',
              item: v2.item,
              episode: v2.episode,
              createdAtMs: v2.timestamp,
            ),
            reason: name,
          );
        }
      }
      expect(read, greaterThan(5));
      expect(unread, greaterThan(5));
    });
  });

  group('mapExtensionData', () {
    test('non-string values are skipped, as v2 could not read them', () {
      final m = mapExtensionData({'a:k': 'v', 'b:k': 3});
      expect(m.rows, [('a:k', 'v')]);
      expect(m.skipped, {'b:k': _valueNotText});
    });

    test('every kind of key v2 wrote maps as it is', () {
      final m = mapExtensionData({
        'ns::key': 'plugin storage',
        'com.example.plugin:key': 'preference',
        'com.example.plugin:_provider_enabled_main': 'true',
        'flat-key-from-before-attribution': 'old',
        'with:colons:in::the:key': 'x',
        '': 'empty key',
      });
      expect(m.rows, [
        ('ns::key', 'plugin storage'),
        ('com.example.plugin:key', 'preference'),
        ('com.example.plugin:_provider_enabled_main', 'true'),
        ('flat-key-from-before-attribution', 'old'),
        ('with:colons:in::the:key', 'x'),
        ('', 'empty key'),
      ]);
      expect(m.skipped, isEmpty);
    });

    test('an empty value is a value; a null or structured one is not', () {
      final m = mapExtensionData({
        'empty': '',
        'null': null,
        'list': <Object?>['a'],
        'map': <String, Object?>{'a': 'b'},
        'bool': true,
        'double': 1.5,
        'int-key-is-skipped-below': 'kept',
        5: 'int key',
      });
      expect(m.rows, [('empty', ''), ('int-key-is-skipped-below', 'kept')]);
      expect(m.skipped, {
        'null': _valueNotText,
        'list': _valueNotText,
        'map': _valueNotText,
        'bool': _valueNotText,
        'double': _valueNotText,
        '5': _keyNotText,
      });
    });

    test('a value is kept exactly as stored, whitespace and all', () {
      // Plugins keep JSON and text in these values, newline at the end and all.
      const values = <Object, Object?>{
        'ns::a': ' ',
        'ns::b': '  padded value\n',
        'ns::c': '{"json":true}\n',
        'ns::d': '\u0C95\u0CA8\u0CCD\u0CA8\u0CA1 \u{1F600}',
        'ns::e': '\t',
      };
      final m = mapExtensionData(values);
      expect({for (final (key, value) in m.rows) key: value}, values);
      expect(m.skipped, isEmpty);
    });

    test('a long value and the box order are kept', () {
      final long = 'x' * 200000;
      final m = mapExtensionData({'b:k': long, 'a:k': 'v'});
      expect([for (final r in m.rows) r.$1], ['b:k', 'a:k']);
      expect(m.rows.first.$2, long);
    });
  });

  group('planExtensionRows', () {
    /// A legacy state that holds only the settings of the scrapers [ids].
    LegacyExtensionState withScraperSettings(List<String> ids) =>
        LegacyExtensionState(
          skyStream: LegacySkyStreamState(
            repositories: const [],
            removedRepositories: const [],
            collections: const {},
            seenPackages: const {},
            plugins: const [],
          ),
          cloudStream: LegacyCloudStreamState(
            enabled: true,
            homeProvider: null,
            removedRepositories: const [],
            repositories: const [],
            plugins: const [],
          ),
          nuvio: LegacyNuvioState(
            enabled: true,
            tmdbApiKey: null,
            repositories: const [],
            scraperSettings: {for (final id in ids) id: '{"quality":"hd"}'},
          ),
          stremio: LegacyStremioState(addons: const []),
        );

    // The rows that v2 leaves, 6G-R18 (Ruling 2C-17 before it).
    // A scraper's settings can hold a credential, and v2 kept
    // them out of every plugin's reach. A SkyStream plugin reads and writes
    // `<packageName>:<key>` (its preferences) and `<namespace>::<key>` (its
    // own storage), and its data is removed by its two owners
    // (js_engine.dart:407-488, ExtensionDataStore.skyStreamOwners).
    test('no key or owner a SkyStream plugin can form, for any package name '
        '(nuvio included), is a Nuvio settings key or starts like one', () {
      const scraperIds = [
        'x',
        's-alpha',
        'a:b',
        '/x',
        '::k',
        'nuvio',
        'com.example.alpha',
      ];
      final rows = planExtensionRows(
        withScraperSettings(scraperIds),
        now: DateTime.utc(2025),
        customBaseUrl: (_) => null,
      );
      final keys = rows.dataKeys;
      expect(keys, hasLength(scraperIds.length));
      expect(
        [for (final row in rows.data) row.owner.value],
        keys,
        reason: 'each settings key is its own owner',
      );
      // What every Nuvio settings key starts with, whatever its scraper id.
      var start = keys.first;
      for (final key in keys) {
        var i = 0;
        while (i < start.length && i < key.length && start[i] == key[i]) {
          i++;
        }
        start = start.substring(0, i);
      }
      expect(start, isNotEmpty);

      // Valid package names (`^[A-Za-z0-9][A-Za-z0-9._-]*$`, v2's install
      // check): the awkward ones, and many more at random, half of them
      // starting with `nuvio`.
      final valid = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');
      const alphanumeric =
          'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
      const anyChar = '$alphanumeric._-';
      final random = Random(2017);
      String pick(String from) => from[random.nextInt(from.length)];
      final packages = [
        'nuvio',
        'Nuvio',
        'NUVIO',
        'nuvio.x',
        'nuvio-x',
        'nuvio_x',
        'nuvio.',
        'nuvio..x',
        'nuvio__x',
        'nuvi',
        'nuvioo',
        'n',
        '0',
        'com.nuvio',
        'com.example.alpha',
        'a___b',
        for (var i = 0; i < 2000; i++)
          [
            if (i.isEven) 'nuvio' else pick(alphanumeric),
            for (var n = random.nextInt(12); n > 0; n--) pick(anyChar),
          ].join(),
      ];
      // What a plugin can put after the `:` or the `::`: anything.
      const pluginKeys = ['', 'x', '/', '/x', 'nuvio/x', ':', '::x', 'a/b'];
      for (final package in packages) {
        expect(valid.hasMatch(package), isTrue, reason: package);
        final owners = ExtensionDataStore.skyStreamOwners(package);
        final namespace = owners.last;
        for (final formed in [
          ...owners,
          for (final key in pluginKeys) ...[
            '$package:$key',
            '$namespace::$key',
          ],
        ]) {
          expect(keys, isNot(contains(formed)), reason: '$package: $formed');
          expect(
            formed.startsWith(start),
            isFalse,
            reason: '$package: $formed starts with "$start"',
          );
        }
      }
    });
  });

  group('all four', () {
    Map<Object, Object?> messyHistory() => {
      'https://a': v2Entry(url: 'https://a', lastEpisodeUrl: 'https://a/1'),
      'EP_https://a/1': v2Entry(
        url: 'https://a',
        lastEpisodeUrl: 'https://a/1',
      ),
      'EP_${v2Key('y' * 300)}': v2Entry(url: 'https://a'),
      'bad': 5,
      3: v2Entry(url: 'https://int'),
    };
    Map<Object, Object?> messyLibrary() => {
      'https://a': v2Bookmark(url: 'https://a'),
      'no-url': {'title': 'x'},
      'bad': 'text',
    };
    Map<Object, Object?> messyDownloads() => {
      't1': v2Download(sampleShow(), episode: sampleShow().episodes![1]),
      't2': v2Download(sampleFilm()),
      'bad': 5,
      'unreadable': {'item': <Object?>[]},
    };
    Map<Object, Object?> messyExtensionData() => {'a:k': 'v', 'b:k': 3, 4: 'x'};

    test('do not change the box', () {
      for (final (box, map)
          in <(Map<Object, Object?>, void Function(Map<Object, Object?>))>[
            (messyHistory(), mapHistory),
            (messyLibrary(), (b) => mapLibrary(b, importedAtMs: 1)),
            (messyDownloads(), mapDownloads),
            (messyExtensionData(), mapExtensionData),
          ]) {
        final before = _snapshot(box);
        map(box);
        expect(_snapshot(box), before);
      }
    });

    test('the mapped rows and the skip notes cannot be modified', () {
      final history = mapHistory(messyHistory());
      final library = mapLibrary(messyLibrary(), importedAtMs: 1);
      final downloads = mapDownloads(messyDownloads());
      final extensionData = mapExtensionData(messyExtensionData());
      expect(() => history.titles.rows.clear(), throwsUnsupportedError);
      expect(() => history.episodes.rows.clear(), throwsUnsupportedError);
      expect(() => history.titles.skipped['x'] = 'y', throwsUnsupportedError);
      expect(() => library.rows.clear(), throwsUnsupportedError);
      expect(() => library.skipped['x'] = 'y', throwsUnsupportedError);
      expect(() => downloads.rows.clear(), throwsUnsupportedError);
      expect(() => downloads.skipped['x'] = 'y', throwsUnsupportedError);
      expect(() => extensionData.rows.clear(), throwsUnsupportedError);
      expect(() => extensionData.skipped['x'] = 'y', throwsUnsupportedError);
    });

    test('run in another isolate and come back whole', () async {
      // The importer may map where it parsed the box.
      final history = messyHistory();
      final here = mapHistory(history);
      final there = await _historyInIsolate(history);
      expect(there.titles.rows, here.titles.rows);
      expect(there.titles.skipped, here.titles.skipped);
      expect(there.episodes.rows, here.episodes.rows);
      expect(there.episodes.skipped, here.episodes.skipped);
      expect(there.titles.rows, isNotEmpty);
      expect(there.episodes.rows, isNotEmpty);

      final library = messyLibrary();
      final libraryHere = mapLibrary(library, importedAtMs: 77);
      final libraryThere = await _libraryInIsolate(library);
      expect(libraryThere.rows, libraryHere.rows);
      expect(libraryThere.skipped, libraryHere.skipped);
      expect(libraryThere.rows.single.addedAtMs, 77);

      final downloads = messyDownloads();
      final downloadsHere = mapDownloads(downloads);
      final downloadsThere = await _downloadsInIsolate(downloads);
      expect(downloadsThere.rows, downloadsHere.rows);
      expect(downloadsThere.skipped, downloadsHere.skipped);
      expect(downloadsThere.rows, hasLength(2));
      // The snapshot key of a record made elsewhere is the one made here.
      expect(
        [for (final r in downloadsThere.rows) r.title.itemHash],
        [for (final r in downloadsHere.rows) r.title.itemHash],
      );

      final extensionData = messyExtensionData();
      final extensionHere = mapExtensionData(extensionData);
      final extensionThere = await _extensionDataInIsolate(extensionData);
      expect(extensionThere.rows, extensionHere.rows);
      expect(extensionThere.skipped, extensionHere.skipped);
    });

    test('a reason never holds a value', () {
      const canary = 'CANARY-77b0c4';
      final history = mapHistory({
        'a': canary,
        'b': {
          ...v2Entry(),
          'url': <Object?>[canary],
        },
        'EP_c': {
          ...v2Entry(),
          'url': <Object?>[canary],
          'lastEpisodeUrl': null,
        },
        'EP_${v2Key('q' * 300)}': {...v2Entry(), 'title': canary},
      });
      final library = mapLibrary({
        'a': canary,
        'b': {
          'url': <Object?>[canary],
        },
      }, importedAtMs: 1);
      final downloads = mapDownloads({
        'a': canary,
        'b': {'item': canary},
        'c': {
          'item': {
            'title': <Object?>[canary],
          },
        },
        'd': {
          'item': <String, Object?>{},
          'episode': {
            'name': <Object?>[canary],
          },
        },
        'e': {'item': <String, Object?>{}, 'episode': canary},
      });
      final extensionData = mapExtensionData({
        'a': <Object?>[canary],
        'b': {canary: canary},
      });
      final reasons = [
        ...history.titles.skipped.values,
        ...history.episodes.skipped.values,
        ...library.skipped.values,
        ...downloads.skipped.values,
        ...extensionData.skipped.values,
      ];
      expect(reasons.length, 13);
      for (final reason in reasons) {
        expect(reason, isNot(contains(canary)));
        expect(reason, isNotEmpty);
      }
    });

    test(
      'whatever the rows hold, each is mapped or skipped, and none throws',
      () {
        final random = Random(1213);
        Object? junk() => switch (random.nextInt(16)) {
          0 => null,
          1 => true,
          2 => 0,
          3 => -7,
          4 => 0x80000000,
          5 => 1.5,
          6 => double.nan,
          7 => double.infinity,
          8 => '',
          9 => 'text',
          10 => '12',
          11 => <Object?>[],
          12 => <Object?>['a', 1],
          13 => <String, Object?>{},
          14 => <String, Object?>{'a': 1},
          _ => 'x' * 300,
        };
        Object? maybeJunk(Object? value) =>
            random.nextInt(3) == 0 ? junk() : value;
        Map<String, Object?> shaky(Map<String, Object?> row) => {
          for (final e in row.entries)
            if (random.nextInt(8) != 0) e.key: maybeJunk(e.value),
        };
        Object? shakyRow(Map<String, Object?> row) =>
            random.nextInt(8) == 0 ? junk() : shaky(row);

        for (var round = 0; round < 150; round++) {
          final history = <Object, Object?>{};
          final library = <Object, Object?>{};
          final downloads = <Object, Object?>{};
          final extensionData = <Object, Object?>{};
          for (var i = 0; i < 30; i++) {
            final url = 'https://s/$i';
            final long = 'https://s/${'l' * 300}/$i';
            history[switch (random.nextInt(5)) {
              0 => url,
              1 => 'EP_$url',
              2 => 'EP_${v2Key(long)}',
              3 => v2Key(long),
              _ => i,
            }] = shakyRow(
              v2Entry(
                url: url,
                lastEpisodeUrl: '$url/e',
                season: 1,
                episode: i,
              ),
            );
            library[random.nextBool() ? url : i] = shakyRow(
              v2Bookmark(url: url),
            );
            downloads[random.nextInt(5) == 0
                ? i
                : 'task-$i'] = random.nextInt(6) == 0
                ? junk()
                : {
                    'item': random.nextInt(4) == 0
                        ? junk()
                        : shaky(sampleFilm().toJson()),
                    'episode': random.nextInt(2) == 0
                        ? null
                        : maybeJunk(shaky(_episode(1, i).toJson())),
                    'timestamp': maybeJunk(1700000000000 + i),
                  };
            extensionData[random.nextInt(5) == 0 ? i : 'ns::$i'] = junk();
          }

          final h = mapHistory(history);
          expect(
            h.titles.rows.length +
                h.titles.skipped.length +
                h.episodes.rows.length +
                h.episodes.skipped.length,
            history.length,
          );
          for (final t in h.titles.rows) {
            expect(t.titleUrl, isNotEmpty);
          }
          for (final e in h.episodes.rows) {
            expect(e.episodeUrl, isNotEmpty);
            expect(e.titleUrl, isNotEmpty);
          }
          final l = mapLibrary(library, importedAtMs: 5);
          expect(l.rows.length + l.skipped.length, library.length);
          for (final b in l.rows) {
            expect(b.url, isNotEmpty);
          }
          final d = mapDownloads(downloads);
          expect(d.rows.length + d.skipped.length, downloads.length);
          final x = mapExtensionData(extensionData);
          expect(x.rows.length + x.skipped.length, extensionData.length);
          for (final reason in [
            ...h.titles.skipped.values,
            ...h.episodes.skipped.values,
            ...l.skipped.values,
            ...d.skipped.values,
            ...x.skipped.values,
          ]) {
            expect(reason, isNotEmpty);
          }
        }
      },
    );

    test('boxes written by real Hive map to what v2 wrote', () async {
      final dir = Directory.systemTemp.createTempSync('sky_data_row_mappers_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final long = 'https://site.test/title/${'z' * 300}';
      final longEpisode = '$long/episode-5';
      final show = sampleShow();
      final history = <String, Object?>{
        'https://s': v2Entry(
          lastEpisodeUrl: 'https://s/e2',
          season: 1,
          episode: 2,
        ),
        'EP_https://s/e2': v2Entry(
          lastEpisodeUrl: 'https://s/e2',
          season: 1,
          episode: 2,
        ),
        v2Key(long): v2Entry(
          url: long,
          title: 'Long',
          lastEpisodeUrl: longEpisode,
          season: 1,
          episode: 5,
          position: 0,
        ),
        'EP_${v2Key(longEpisode)}': v2Entry(
          url: long,
          title: 'Long',
          lastEpisodeUrl: longEpisode,
          season: 1,
          episode: 5,
          position: 0,
        ),
        'https://film': v2Entry(
          url: 'https://film',
          contentType: 'movie',
          tmdbId: null,
          imdbId: null,
          bannerUrl: null,
          description: null,
          provider: null,
          source: null,
          addonUrl: null,
          addonType: null,
          lastStreamUrl: null,
          episodeTitle: null,
          episodePosterUrl: null,
        ),
      };
      await writeHiveBox(dir, 'history_box', history);
      await writeHiveBox(dir, 'library_box', {
        'https://s': libraryRow('https://s'),
        v2Key(long): libraryRow(long),
      });
      await writeHiveBox(dir, 'download_metadata_box', {
        'task-a': v2Download(
          show,
          episode: show.episodes![4],
          timestamp: 1700000000321,
        ),
        'task-b': v2Download(sampleFilm(), timestamp: 1700000000123),
      });
      await writeHiveBox(dir, 'extension_data_box', {
        'ns::counter': '41',
        'com.example.plugin:token': 'abc',
        'com.example.plugin:empty': '',
      });
      final reader = V2BoxReader(dir);

      // History: the title rows give back v2's stored maps.
      final h = mapHistory((await reader.read(V2Box.history)).entries);
      expect(h.titles.skipped, isEmpty);
      expect(h.episodes.skipped, isEmpty);
      expect(
        {for (final t in h.titles.rows) t.titleUrl: t.toV2Map()},
        {
          'https://s': history['https://s'],
          long: history[v2Key(long)],
          'https://film': history['https://film'],
        },
      );
      expect(
        {for (final e in h.episodes.rows) e.episodeUrl: e},
        {
          'https://s/e2': const EpisodeProgressEntry(
            episodeUrl: 'https://s/e2',
            titleUrl: 'https://s',
            season: 1,
            episode: 2,
            episodeTitle: 'The Episode',
            episodePosterUrl: 'https://img.test/e2.jpg',
            lastStreamUrl: 'https://cdn.test/s/e2.m3u8',
            positionMs: 1500,
            durationMs: 3000000,
            updatedAtMs: 1700000000000,
          ),
          longEpisode: EpisodeProgressEntry(
            episodeUrl: longEpisode,
            titleUrl: long,
            season: 1,
            episode: 5,
            episodeTitle: 'The Episode',
            episodePosterUrl: 'https://img.test/e2.jpg',
            lastStreamUrl: 'https://cdn.test/s/e2.m3u8',
            positionMs: 0,
            durationMs: 3000000,
            updatedAtMs: 1700000000000,
          ),
        },
      );

      // Library.
      final l = mapLibrary(
        (await reader.read(V2Box.library)).entries,
        importedAtMs: 99,
      );
      expect(l.skipped, isEmpty);
      expect(
        {for (final b in l.rows) b.legacyKey: b.url},
        {'https://s': 'https://s', v2Key(long): long},
      );

      // Downloads.
      final d = mapDownloads((await reader.read(V2Box.downloads)).entries);
      expect(d.skipped, isEmpty);
      final byTask = {for (final r in d.rows) r.taskId: r};
      expect(byTask.keys, unorderedEquals(['task-a', 'task-b']));
      expect(byTask['task-a']!.createdAtMs, 1700000000321);
      expect(byTask['task-a']!.episode?.url, show.episodes![4].url);
      expect(byTask['task-a']!.title.episodes, hasLength(6));
      expect(byTask['task-b']!.episode, isNull);
      expect(byTask['task-b']!.title.tmdbId, 77);

      // Extension data.
      final x = mapExtensionData(
        (await reader.read(V2Box.extensionData)).entries,
      );
      expect(x.skipped, isEmpty);
      expect(
        {for (final (key, value) in x.rows) key: value},
        {
          'ns::counter': '41',
          'com.example.plugin:token': 'abc',
          'com.example.plugin:empty': '',
        },
      );
    });
  });
}
