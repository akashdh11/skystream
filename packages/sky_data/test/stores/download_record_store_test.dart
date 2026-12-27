import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:crypto/crypto.dart' show sha256;
import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:sky_test/sky_test.dart' show kFrameBudget, lowestMaxHold;

import '../support/open_file.dart';

/// Every value below that the downloads path never reads holds [mark] (the word
/// `dropped` unless a test says otherwise), so one search of the stored text
/// shows whether any of it was kept. The values the path does read never hold
/// it.
Episode _episode(int season, int number, String mark, int pad) => Episode(
  name: 'S$season E$number title',
  url: 'https://p.test/series/long-show/s${season}e$number',
  season: season,
  episode: number,
  description: 'Season $season, episode $number: what happens.${' x' * pad}',
  posterUrl: 'https://img.test/long/s${season}e$number.jpg',
  rating: 6.5 + number * 0.5,
  runtime: 40 + number,
  airDate:
      '2021-${season.toString().padLeft(2, '0')}-'
      '${number.toString().padLeft(2, '0')}',
  airedAt: DateTime.utc(2021, season, number),
  dubStatus: switch (season) {
    2 => DubStatus.subbed,
    3 => DubStatus.dubbed,
    _ => DubStatus.none,
  },
  headers: {'Cookie': '$mark-cookie'},
  playbackPolicy: '$mark-policy',
  streams: [StreamResult(url: 'https://$mark.test/ep.m3u8', source: mark)],
);

/// A series with every field of `MultimediaItem` set: the ones the downloads
/// path reads, and the ones it never does. [synopsisPad] makes each episode's
/// synopsis that many two-character pads (` x`) longer, for a title of the size
/// real overviews give.
MultimediaItem sampleSeries({
  int seasons = 3,
  int perSeason = 4,
  String posterUrl = 'https://img.test/long/poster.jpg',
  String? bannerUrl = 'https://img.test/long/banner.jpg',
  String droppedMark = 'dropped',
  int synopsisPad = 0,
}) => MultimediaItem(
  title: 'The Long Show',
  url: 'https://p.test/series/long-show',
  posterUrl: posterUrl,
  bannerUrl: bannerUrl,
  logoUrl: 'https://img.test/long/logo.png',
  description: 'A show that runs for several seasons.',
  contentType: MultimediaContentType.series,
  provider: 'ProviderOne',
  year: 2021,
  duration: 45,
  syncData: const {'imdb': 'tt1234567', 'tmdb': '4242', 'anilist': '99'},
  tmdbId: 4242,
  imdbId: 'tt1234567',
  source: 'addon',
  addonUrl: 'https://addon.test/manifest.json',
  streamAddonUrl: 'https://other.test/manifest.json',
  addonType: 'series',
  headers: {'Referer': 'https://$droppedMark.test/'},
  score: 8.4,
  status: ShowStatus.ongoing,
  tags: ['$droppedMark-tag'],
  contentRating: '$droppedMark-rating',
  cast: [Actor(name: '$droppedMark actor')],
  trailers: [Trailer(url: 'https://$droppedMark.test/trailer.mp4')],
  recommendations: [
    MultimediaItem(
      title: '$droppedMark recommendation',
      url: 'https://$droppedMark.test/rec',
      posterUrl: 'https://$droppedMark.test/rec.jpg',
    ),
  ],
  playbackPolicy: '$droppedMark-policy',
  isAdult: true,
  nextAiring: NextAiring(episode: 4, unixTime: 1900000000, season: 3),
  comingSoon: true,
  seasonNames: [SeasonName(season: 1, name: '$droppedMark season')],
  streams: [
    StreamResult(
      url: 'https://$droppedMark.test/stream.m3u8',
      source: droppedMark,
    ),
  ],
  episodes: [
    for (var s = 1; s <= seasons; s++)
      for (var e = 1; e <= perSeason; e++)
        _episode(s, e, droppedMark, synopsisPad),
  ],
);

/// A film: no episodes at all.
MultimediaItem sampleMovie() => MultimediaItem(
  title: 'A Film',
  url: 'https://p.test/movie/film',
  posterUrl: 'https://img.test/film.jpg',
  description: 'A film.',
  provider: 'ProviderOne',
  year: 2019,
  duration: 118,
  tmdbId: 77,
);

/// Only the fields the downloads path reads, with where it reads them: the
/// downloads list (title, posterUrl, contentType, tmdbId, episode numbers; v2's
/// `downloads_tab.dart` at f5523ae0, which Phase 5 rebuilds),
/// `download_service.dart` (title, contentType, the seasons of the
/// episodes), the player (`stream_resolver.dart`: url, provider, source,
/// addonUrl, streamAddonUrl, addonType, year, imdbId, tmdbId;
/// `skip_segments.dart` and `subtitle_search_target.dart`: syncData;
/// `player_screen.dart`: logoUrl, bannerUrl, duration, and for the up-next
/// card each episode's name, posterUrl, rating, runtime and description), the
/// episode list (`player_episodes_tab.dart`: runtime, airDate, dubStatus) and
/// the history row a played download writes (description).
Map<String, Object?> usedFields(MultimediaItem i) => {
  'title': i.title,
  'url': i.url,
  'posterUrl': i.posterUrl,
  'bannerUrl': i.bannerUrl,
  'logoUrl': i.logoUrl,
  'description': i.description,
  'contentType': i.contentType,
  'provider': i.provider,
  'year': i.year,
  'duration': i.duration,
  'syncData': i.syncData,
  'tmdbId': i.tmdbId,
  'imdbId': i.imdbId,
  'source': i.source,
  'addonUrl': i.addonUrl,
  'streamAddonUrl': i.streamAddonUrl,
  'addonType': i.addonType,
  'episodes': [
    for (final e in i.episodes ?? const <Episode>[])
      {
        'url': e.url,
        'name': e.name,
        'season': e.season,
        'episode': e.episode,
        'posterUrl': e.posterUrl,
        'dubStatus': e.dubStatus,
        'runtime': e.runtime,
        'airDate': e.airDate,
        'description': e.description,
        'rating': e.rating,
      },
  ],
};

/// The seasons of [title], counted as `DownloadService.getDownloadPath` counts
/// them (`download_service.dart:832-836`): from the item the metadata parses
/// into, which decides whether a download's file is in a `Season N` folder.
int seasonCount(DownloadTitle title) =>
    MultimediaItem.fromJson(title.toItemJson()).episodes
        ?.map((e) => e.season)
        .toSet()
        .length ??
    0;

DownloadRecord rec(
  String taskId,
  MultimediaItem item, {
  Episode? episode,
  int at = 0,
}) => DownloadRecord.of(
  taskId: taskId,
  item: item,
  episode: episode,
  createdAtMs: at,
);

/// A title of 150 episodes built field by field, so that its canonical text can
/// be written out without this code: the two digests below were made from that
/// text by a script (`hashlib`), not by the code under test.
DownloadTitle bigTitle() => DownloadTitle(
  url: 'https://p.test/big',
  title: 'Big',
  posterUrl: 'https://img.test/big.jpg',
  contentType: MultimediaContentType.anime,
  syncData: const {'b': '2', 'a': '1'},
  episodes: [
    for (var i = 1; i <= 150; i++)
      DownloadEpisode(
        name: 'Episode $i',
        url: 'https://p.test/big/$i',
        season: 1 + (i - 1) ~/ 50,
        episode: (i - 1) % 50 + 1,
        description: i.isEven ? 'Synopsis $i' : null,
        rating: 6.5 + (i % 4) * 0.5,
        runtime: 24,
        airDate: '2020-01-${(i % 28 + 1).toString().padLeft(2, '0')}',
        dubStatus: DubStatus.values[i % 3],
      ),
  ],
);

/// The sha256 of `bigTitle()`'s canonical text.
const bigItemHash =
    'a977c99745aa966d65506901e8d237e3b5d7e1edcbdb2bd1599729010cb948b4';

/// The sha256 of the episodes JSON text a snapshot of `bigTitle()` keeps.
const bigEpisodesDigest =
    'bff7ed752a53a83beebbf596a9ac2ad21bbe11b53df428f4c559cd46eeca4253';

/// A slim episode with every field set, and a named parameter for each.
DownloadEpisode dlEpisode({
  String name = 'Pilot',
  String url = 'https://p.test/e1',
  int season = 1,
  int number = 2,
  bool numberIsPlace = false,
  int? v2Number,
  int? v2Season,
  String? description = 'The first one.',
  String? posterUrl = 'https://img.test/e1.jpg',
  double? rating = 7.5,
  int? runtime = 42,
  String? airDate = '2021-01-01',
  DubStatus dubStatus = DubStatus.subbed,
}) => DownloadEpisode(
  name: name,
  url: url,
  season: season,
  episode: number,
  numberIsPlace: numberIsPlace,
  v2Number: v2Number,
  v2Season: v2Season,
  description: description,
  posterUrl: posterUrl,
  rating: rating,
  runtime: runtime,
  airDate: airDate,
  dubStatus: dubStatus,
);

/// A slim title with every field set, and a named parameter for each.
DownloadTitle dlTitle({
  String url = 'https://p.test/show',
  String name = 'Show',
  String posterUrl = 'https://img.test/poster.jpg',
  String? bannerUrl = 'https://img.test/banner.jpg',
  String? logoUrl = 'https://img.test/logo.png',
  String? description = 'A show.',
  MultimediaContentType contentType = MultimediaContentType.series,
  String? provider = 'ProviderOne',
  int? year = 2021,
  int? duration = 45,
  Map<String, String>? syncData = const {'imdb': 'tt1'},
  int? tmdbId = 4,
  String? imdbId = 'tt1',
  String? source = 'addon',
  String? addonUrl = 'https://a.test/m.json',
  String? streamAddonUrl = 'https://b.test/m.json',
  String? addonType = 'series',
  List<DownloadEpisode>? episodes,
}) => DownloadTitle(
  url: url,
  title: name,
  posterUrl: posterUrl,
  bannerUrl: bannerUrl,
  logoUrl: logoUrl,
  description: description,
  contentType: contentType,
  provider: provider,
  year: year,
  duration: duration,
  syncData: syncData,
  tmdbId: tmdbId,
  imdbId: imdbId,
  source: source,
  addonUrl: addonUrl,
  streamAddonUrl: streamAddonUrl,
  addonType: addonType,
  episodes: episodes ?? [dlEpisode()],
);

/// Each slim episode that differs from `dlEpisode()` in one field, by the
/// field.
Map<String, DownloadEpisode> episodeVariants() => {
  'name': dlEpisode(name: 'Other'),
  'url': dlEpisode(url: 'https://p.test/other'),
  'season': dlEpisode(season: 2),
  'episode': dlEpisode(number: 3),
  'numberIsPlace': dlEpisode(numberIsPlace: true),
  'v2Number': dlEpisode(v2Number: 2),
  'v2Season': dlEpisode(v2Season: 0),
  'description': dlEpisode(description: 'Other'),
  'description to null': dlEpisode(description: null),
  'posterUrl': dlEpisode(posterUrl: 'https://img.test/other.jpg'),
  'posterUrl to null': dlEpisode(posterUrl: null),
  'rating': dlEpisode(rating: 1),
  'rating to null': dlEpisode(rating: null),
  'runtime': dlEpisode(runtime: 1),
  'runtime to null': dlEpisode(runtime: null),
  'airDate': dlEpisode(airDate: '1999-01-01'),
  'airDate to null': dlEpisode(airDate: null),
  'dubStatus': dlEpisode(dubStatus: DubStatus.dubbed),
};

/// Each slim title that differs from `dlTitle()` in one field, by the field,
/// and the ones that differ in a slim episode.
Map<String, DownloadTitle> titleVariants() => {
  'url': dlTitle(url: 'https://p.test/other'),
  'title': dlTitle(name: 'Other'),
  'posterUrl': dlTitle(posterUrl: 'https://img.test/other.jpg'),
  'bannerUrl': dlTitle(bannerUrl: 'https://img.test/other.jpg'),
  'bannerUrl to null': dlTitle(bannerUrl: null),
  'logoUrl': dlTitle(logoUrl: 'https://img.test/other.png'),
  'logoUrl to null': dlTitle(logoUrl: null),
  'description': dlTitle(description: 'Other'),
  'description to null': dlTitle(description: null),
  'contentType': dlTitle(contentType: MultimediaContentType.anime),
  'provider': dlTitle(provider: 'Other'),
  'provider to null': dlTitle(provider: null),
  'year': dlTitle(year: 1999),
  'year to null': dlTitle(year: null),
  'duration': dlTitle(duration: 1),
  'duration to null': dlTitle(duration: null),
  'syncData': dlTitle(syncData: const {'imdb': 'tt2'}),
  'syncData key': dlTitle(syncData: const {'tmdb': 'tt1'}),
  'syncData to null': dlTitle(syncData: null),
  'syncData to empty': dlTitle(syncData: const {}),
  'tmdbId': dlTitle(tmdbId: 5),
  'tmdbId to null': dlTitle(tmdbId: null),
  'imdbId': dlTitle(imdbId: 'tt2'),
  'imdbId to null': dlTitle(imdbId: null),
  'source': dlTitle(source: 'other'),
  'source to null': dlTitle(source: null),
  'addonUrl': dlTitle(addonUrl: 'https://c.test/m.json'),
  'addonUrl to null': dlTitle(addonUrl: null),
  'streamAddonUrl': dlTitle(streamAddonUrl: 'https://c.test/m.json'),
  'streamAddonUrl to null': dlTitle(streamAddonUrl: null),
  'addonType': dlTitle(addonType: 'movie'),
  'addonType to null': dlTitle(addonType: null),
  // Two fields that swap their values are not the same title.
  'provider and source swapped': dlTitle(
    provider: 'addon',
    source: 'ProviderOne',
  ),
  'title and poster swapped': dlTitle(
    name: 'https://img.test/poster.jpg',
    posterUrl: 'Show',
  ),
  'no episodes': dlTitle(episodes: const []),
  'one more episode': dlTitle(
    episodes: [
      dlEpisode(),
      dlEpisode(url: 'u2'),
    ],
  ),
  for (final MapEntry(key: field, value: other) in episodeVariants().entries)
    'episode $field': dlTitle(episodes: [other]),
};

/// Runs a hook once, after the next SELECT has read its rows and before the
/// caller sees them. Call [arm] first: until then it does nothing.
class _AfterNextSelect extends QueryInterceptor {
  _AfterNextSelect(this._hook);

  final Future<void> Function() _hook;
  bool _armed = false;

  void arm() => _armed = true;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final rows = await super.runSelect(executor, statement, args);
    if (_armed) {
      _armed = false;
      await _hook();
    }
    return rows;
  }
}

/// The test's in-memory database and a store over it, made on first use.
AppDatabase? _memory;
DownloadRecordStore? _store;
AppDatabase get db => _memory ??= AppDatabase.memory();
DownloadRecordStore get store => _store ??= DownloadRecordStore(db);

Future<int> count(String table) async =>
    (await db.customSelect('SELECT COUNT(*) AS n FROM $table').getSingle())
        .read<int>('n');

/// The raw rows of [table], by its first column unless [orderBy] says
/// otherwise, as the database holds them.
Future<List<Map<String, Object?>>> rows(
  String table, {
  String orderBy = '1',
}) async => [
  for (final row
      in await db.customSelect('SELECT * FROM $table ORDER BY $orderBy').get())
    row.data,
];

void main() {
  tearDown(() async {
    await _memory?.close();
    _memory = null;
    _store = null;
  });

  test('withStreamAddon changes the add-on that gives the links, and no other '
      'field', () {
    const other = 'https://c.test/m.json';
    expect(dlTitle().withStreamAddon(other), dlTitle(streamAddonUrl: other));
    expect(dlTitle().withStreamAddon(null), dlTitle(streamAddonUrl: null));
    final same = dlTitle();
    expect(same.withStreamAddon(same.streamAddonUrl), same);
  });

  test('the item comes back with every field downloads use', () async {
    final item = sampleSeries();
    // The sample really does carry what the store must not keep.
    expect(item.cast, isNotEmpty);
    expect(item.streams, isNotEmpty);
    expect(item.recommendations, isNotEmpty);
    expect(item.headers, isNotEmpty);
    expect(item.episodes!.map((e) => e.season).toSet(), {1, 2, 3});

    await store.save(rec('t1', item, episode: item.episodes![4], at: 7));
    final back = MultimediaItem.fromJson(
      (await store.record('t1'))!.title.toItemJson(),
    );

    expect(usedFields(back), usedFields(item));
    expect(back.isAdult, isTrue);
    expect(back.cast, isNull);
    expect(back.streams, isNull);
    expect(back.trailers, isNull);
    expect(back.recommendations, isNull);
    expect(back.tags, isNull);
    expect(back.headers, isNull);
    // The rest of what the path never reads comes back as the default.
    expect(back.score, isNull);
    expect(back.status, ShowStatus.unknown);
    expect(back.contentRating, isNull);
    expect(back.playbackPolicy, isNull);
    expect(back.nextAiring, isNull);
    expect(back.comingSoon, isFalse);
    expect(back.seasonNames, isNull);
    for (final e in back.episodes!) {
      expect(e.streams, isNull, reason: e.url);
      expect(e.headers, isNull, reason: e.url);
      expect(e.playbackPolicy, isNull, reason: e.url);
      expect(e.airedAt, isNull, reason: e.url);
    }

    // And none of it is in the database, not merely left out of the output.
    final stored = [
      for (final table in ['download_titles', 'download_records'])
        for (final row in await rows(table)) ...row.values,
    ].join('\n');
    expect(stored, isNot(contains('dropped')));
    expect(stored, contains('The Long Show'));
  });

  test('a film comes back without episodes', () async {
    final film = sampleMovie();
    await store.save(rec('f1', film, at: 1));
    final saved = (await store.record('f1'))!;
    expect(saved.episode, isNull);
    final back = MultimediaItem.fromJson(saved.title.toItemJson());
    expect(usedFields(back), usedFields(film));
    expect(back.episodes, isNull);
    expect(back.contentType, MultimediaContentType.movie);
  });

  test('every content type comes back as itself', () async {
    for (final type in MultimediaContentType.values) {
      final item = MultimediaItem(
        title: 'A ${type.name}',
        url: 'https://p.test/${type.name}',
        posterUrl: 'https://img.test/p.jpg',
        contentType: type,
      );
      await store.save(rec('task-${type.name}', item, at: type.index));
      final saved = (await store.record('task-${type.name}'))!;
      expect(saved.title.contentType, type, reason: type.name);
      expect(
        MultimediaItem.fromJson(saved.title.toItemJson()).contentType,
        type,
        reason: type.name,
      );
    }
    // The column holds the enum's name.
    expect(
      (await rows('download_titles')).map((r) => r['content_type']),
      unorderedEquals([
        for (final type in MultimediaContentType.values) type.name,
      ]),
    );
  });

  test('two episodes of one series share one title row', () async {
    // Two separate items that are equal, as two taps on one details page give.
    final first = sampleSeries();
    final second = sampleSeries();
    expect(identical(first, second), isFalse);
    await store.save(rec('t1', first, episode: first.episodes![0], at: 1));
    await store.save(rec('t2', second, episode: second.episodes![1], at: 2));

    expect(await count('download_titles'), 1);
    expect(await count('download_records'), 2);
    final one = (await store.record('t1'))!;
    final two = (await store.record('t2'))!;
    expect(one.title, two.title);
    expect(one.episode!.episode, 1);
    expect(two.episode!.episode, 2);
    // Both records point at the one snapshot.
    final hash = DownloadTitle.fromItem(first).itemHash;
    expect((await rows('download_titles')).single['item_hash'], hash);
    expect((await rows('download_records')).map((r) => r['item_hash']), [
      hash,
      hash,
    ]);
  });

  test('a title for adults is still one once it is read back', () async {
    const ids = {'anilist': '7'};
    for (final (id, title) in [
      ('t1', sampleMovie().copyWith(isAdult: true)),
      ('t2', sampleMovie().copyWith(isAdult: true, syncData: ids)),
      ('t3', sampleMovie().copyWith(syncData: ids)),
    ]) {
      await store.save(rec(id, title));
      final saved = (await store.record(id))!.title;
      for (final read in [
        saved.toItem(),
        MultimediaItem.fromJson(saved.toItemJson()),
      ]) {
        expect(read.isAdult, title.isAdult, reason: id);
        expect(read.syncData, title.syncData, reason: id);
      }
    }
  });

  test(
    'a changed item adds a snapshot and older records keep theirs',
    () async {
      // A show that gains a season between two downloads.
      final s1 = sampleSeries(
        seasons: 1,
        perSeason: 2,
        posterUrl: 'https://img.test/old.jpg',
      );
      final s2 = sampleSeries(
        seasons: 2,
        perSeason: 2,
        posterUrl: 'https://img.test/new.jpg',
        bannerUrl: null,
      );
      await store.save(rec('t1', s1, episode: s1.episodes![0], at: 10));
      await store.save(rec('t2', s2, episode: s2.episodes![2], at: 20));

      // One title, two snapshots of it, each stamped by the save that added it.
      final snapshots = await rows('download_titles', orderBy: 'updated_at_ms');
      expect(snapshots.map((r) => r['title_url']), [s1.url, s1.url]);
      expect(snapshots.map((r) => r['item_hash']), [
        DownloadTitle.fromItem(s1).itemHash,
        DownloadTitle.fromItem(s2).itemHash,
      ]);
      expect(snapshots.map((r) => r['updated_at_ms']), [10, 20]);

      final first = (await store.record('t1'))!;
      final second = (await store.record('t2'))!;
      expect(first.title, DownloadTitle.fromItem(s1));
      expect(second.title, DownloadTitle.fromItem(s2));
      expect(first.title.posterUrl, 'https://img.test/old.jpg');
      expect(first.title.bannerUrl, isNotNull);
      expect(second.title.posterUrl, 'https://img.test/new.jpg');
      expect(second.title.bannerUrl, isNull);
      // The older record keeps its one season, so the folder v2's
      // getDownloadedFile looks in is the one the file was saved to.
      expect(seasonCount(first.title), 1);
      expect(seasonCount(second.title), 2);
      // The records keep their own episodes too.
      expect(first.episode!.name, s1.episodes![0].name);
      expect(second.episode!.name, s2.episodes![2].name);

      // all() and watchRecord hand out each record with its own snapshot.
      final all = {for (final r in await store.all()) r.taskId: r};
      expect(all['t1']!.title, first.title);
      expect(all['t2']!.title, second.title);
      expect((await store.watchRecord('t1').first)!.title, first.title);
      expect((await store.watchRecord('t2').first)!.title, second.title);
    },
  );

  test('removing the last record removes its title', () async {
    final item = sampleSeries();
    await store.save(rec('t1', item, episode: item.episodes![0], at: 1));
    await store.save(rec('t2', item, episode: item.episodes![1], at: 2));

    await store.remove('t1');
    await store.remove('t2');
    expect(await count('download_records'), 0);
    expect(await count('download_titles'), 0);
    expect(await store.record('t1'), isNull);
    expect(await store.all(), isEmpty);
  });

  test(
    'removing one of two records that share a title keeps the title',
    () async {
      final item = sampleSeries();
      await store.save(rec('t1', item, episode: item.episodes![0], at: 1));
      await store.save(rec('t2', item, episode: item.episodes![1], at: 2));

      await store.remove('t1');
      expect(await count('download_titles'), 1);
      expect(await store.record('t1'), isNull);
      final left = (await store.record('t2'))!;
      expect(left.title, DownloadTitle.fromItem(item));
      expect(left.episode!.episode, 2);
    },
  );

  test(
    'a snapshot another record points at stays, and goes with its last record',
    () async {
      final s1 = sampleSeries(seasons: 1, perSeason: 2);
      final s2 = sampleSeries(seasons: 2, perSeason: 2);
      await store.save(rec('a', s1, episode: s1.episodes![0], at: 1));
      await store.save(rec('b', s1, episode: s1.episodes![1], at: 2));
      await store.save(rec('c', s2, episode: s2.episodes![2], at: 3));
      expect(await count('download_titles'), 2);

      // a and b share a snapshot: it stays for b when a goes.
      await store.remove('a');
      expect(await count('download_titles'), 2);
      expect((await store.record('b'))!.title, DownloadTitle.fromItem(s1));
      expect((await store.record('c'))!.title, DownloadTitle.fromItem(s2));

      // b was the last record of its snapshot: that goes, c's stays.
      await store.remove('b');
      expect((await rows('download_titles')).map((r) => r['item_hash']), [
        DownloadTitle.fromItem(s2).itemHash,
      ]);
      expect((await store.record('c'))!.title, DownloadTitle.fromItem(s2));

      await store.remove('c');
      expect(await count('download_titles'), 0);
      expect(await count('download_records'), 0);
    },
  );

  test('removing a record leaves the titles of other downloads', () async {
    final series = sampleSeries();
    final film = sampleMovie();
    await store.save(rec('t1', series, episode: series.episodes![0], at: 1));
    await store.save(rec('f1', film, at: 2));

    await store.remove('t1');
    expect(await count('download_titles'), 1);
    expect((await store.record('f1'))!.title.url, film.url);
  });

  test('removing a task that is not there changes nothing', () async {
    final item = sampleSeries();
    await store.save(rec('t1', item, episode: item.episodes![0], at: 1));
    await store.remove('nothing');
    expect(await count('download_records'), 1);
    expect(await count('download_titles'), 1);
    expect(await store.record('nothing'), isNull);
  });

  test('all() is newest first, and tied times come in task order', () async {
    final item = sampleSeries();
    final film = sampleMovie();
    // Tied records are saved in the reverse of the order they must come in, so
    // a list left in insertion order is wrong.
    await store.save(rec('d', film, at: 9));
    await store.save(rec('b', item, episode: item.episodes![2], at: 5));
    await store.save(rec('c', item, episode: item.episodes![0], at: 9));
    await store.save(rec('a', item, episode: item.episodes![1], at: 5));
    await store.save(rec('e', film, at: 1));

    final all = await store.all();
    expect(all.map((r) => r.taskId), ['c', 'd', 'a', 'b', 'e']);
    expect(all.map((r) => r.createdAtMs), [9, 9, 5, 5, 1]);
    expect(all.first.title.url, item.url);
    expect(all[1].title.url, film.url);
    expect(
      () => all.add(all.first),
      throwsUnsupportedError,
      reason: 'the list is not for changing',
    );
  });

  test('all() gives every record its own snapshot', () async {
    final v1 = sampleSeries(seasons: 1, perSeason: 2);
    final v2 = sampleSeries(seasons: 2, perSeason: 2);
    final film = sampleMovie();
    await store.save(rec('t1', v1, episode: v1.episodes![0], at: 3));
    await store.save(rec('t2', v1, episode: v1.episodes![1], at: 2));
    await store.save(rec('t3', v2, episode: v2.episodes![2], at: 4));
    await store.save(rec('f1', film, at: 1));

    final all = await store.all();
    expect(all.map((r) => r.taskId), ['t3', 't1', 't2', 'f1']);
    expect(all.map((r) => r.title.url), [v2.url, v1.url, v1.url, film.url]);
    expect(all[0].title, DownloadTitle.fromItem(v2));
    expect(all[1].title, DownloadTitle.fromItem(v1));
    expect(all[2].title, all[1].title, reason: 'one snapshot, shared');
    expect(all[3].title, DownloadTitle.fromItem(film));
    expect(all.map((r) => seasonCount(r.title)), [2, 1, 1, 0]);
  });

  test('a record comes back as it was made', () async {
    final item = sampleSeries();
    final made = rec('t1', item, episode: item.episodes![4], at: 1234);
    await store.save(made);
    expect(await store.record('t1'), made);
    expect(await store.all(), [made]);
    expect((await store.record('t1'))!.createdAtMs, 1234);
    expect((await store.record('t1'))!.taskId, 't1');
  });

  test('a snapshot row is never rewritten', () async {
    final full = sampleSeries();
    await store.save(rec('t1', full, at: 1));
    const optional = [
      'banner_url',
      'logo_url',
      'description',
      'provider',
      'tmdb_id',
      'imdb_id',
      'year',
      'duration',
      'sync_data_json',
      'source',
      'addon_url',
      'stream_addon_url',
      'addon_type',
    ];
    final before = (await rows('download_titles')).single;
    for (final column in optional) {
      expect(before[column], isNotNull, reason: 'the full item sets $column');
    }
    expect(before['updated_at_ms'], 1);

    // The same item again, saved later for another task: the row is reused
    // exactly as it is, down to the time it was added.
    await store.save(rec('t2', sampleSeries(), at: 5));
    expect(await rows('download_titles'), [before]);

    // The same URL with a bare item, every optional field null: a second row,
    // and the first keeps all of its values.
    final bare = MultimediaItem(
      title: 'Bare',
      url: full.url,
      posterUrl: 'https://img.test/bare.jpg',
      contentType: MultimediaContentType.series,
    );
    await store.save(rec('t3', bare, at: 9));
    final both = await rows('download_titles', orderBy: 'updated_at_ms');
    expect(both, hasLength(2));
    expect(both.first, before);
    for (final column in optional) {
      expect(both.last[column], isNull, reason: '$column of the bare item');
    }
    expect(both.last['title'], 'Bare');
    expect(both.last['episodes_json'], '[]');
    expect(both.last['updated_at_ms'], 9);

    // Each record reads the item it was saved with.
    expect((await store.record('t1'))!.title, DownloadTitle.fromItem(full));
    expect((await store.record('t2'))!.title, DownloadTitle.fromItem(full));
    final bareTitle = (await store.record('t3'))!.title;
    expect(bareTitle.bannerUrl, isNull);
    expect(bareTitle.syncData, isNull);
    expect(bareTitle.episodes, isEmpty);
  });

  test('a later save replaces the record row whole: an episode now null is cleared', () async {
    final item = sampleSeries();
    await store.save(rec('t1', item, episode: item.episodes![5], at: 1));
    const episodeColumns = [
      'episode_url',
      'episode_name',
      'season',
      'episode',
      'episode_poster_url',
      'dub_status',
    ];
    final before = (await rows('download_records')).single;
    for (final column in episodeColumns) {
      expect(before[column], isNotNull, reason: 'the episode sets $column');
    }
    expect(before['dub_status'], 'subbed');

    await store.save(rec('t1', item, at: 2));

    final after = (await rows('download_records')).single;
    for (final column in episodeColumns) {
      expect(after[column], isNull, reason: '$column survived the replace');
    }
    expect(after['created_at_ms'], 2);
    expect(await count('download_records'), 1);
    expect((await store.record('t1'))!.episode, isNull);
  });

  test(
    "a record's own episode takes the rest from the title's entry for its URL",
    () async {
      final item = sampleSeries();
      final listed = item.episodes![4];
      await store.save(rec('t1', item, episode: listed, at: 1));

      final own = (await store.record('t1'))!.episode!;
      // In the record's own columns.
      expect(own.name, listed.name);
      expect(own.url, listed.url);
      expect(own.season, listed.season);
      expect(own.episode, listed.episode);
      expect(own.posterUrl, listed.posterUrl);
      expect(own.dubStatus, listed.dubStatus);
      // From the title's slim episode with the same URL.
      expect(own.runtime, listed.runtime);
      expect(own.airDate, listed.airDate);
      expect(own.description, listed.description);
      expect(own.rating, listed.rating);

      // The parser of a download's episode reads it back.
      final parsed = Episode.fromJson(own.toJson());
      expect(parsed.name, listed.name);
      expect(parsed.url, listed.url);
      expect(parsed.season, listed.season);
      expect(parsed.episode, listed.episode);
      expect(parsed.posterUrl, listed.posterUrl);
      expect(parsed.dubStatus, listed.dubStatus);
      expect(parsed.runtime, listed.runtime);
      expect(parsed.airDate, listed.airDate);
      expect(parsed.description, listed.description);
      expect(parsed.rating, listed.rating);
    },
  );

  test("a record's own episode that the title does not list has no runtime or air date", () async {
    final item = sampleSeries();
    final unlisted = Episode(
      name: 'Special',
      url: 'https://p.test/series/long-show/special',
      posterUrl: 'https://img.test/long/special.jpg',
      runtime: 99,
      airDate: '2020-01-01',
      description: 'Not in the list.',
      rating: 9.1,
      dubStatus: DubStatus.dubbed,
    );
    final made = rec('t1', item, episode: unlisted, at: 1);
    // What the record keeps is already what it will read back as.
    expect(made.episode!.runtime, isNull);
    await store.save(made);

    final own = (await store.record('t1'))!.episode!;
    expect(own, made.episode);
    expect(own.name, 'Special');
    expect(own.url, unlisted.url);
    expect(own.season, 0);
    expect(own.episode, 0);
    expect(own.posterUrl, unlisted.posterUrl);
    expect(own.dubStatus, DubStatus.dubbed);
    expect(own.runtime, isNull);
    expect(own.airDate, isNull);
    expect(own.description, isNull);
    expect(own.rating, isNull);
  });

  test('an episode with no URL takes nothing from the title', () async {
    final item = sampleSeries();
    // A title entry with no URL would match any episode that has none.
    final noUrl = Episode(name: 'Nameless', url: '', season: 1, episode: 9);
    final withEmpty = item.copyWith(
      episodes: [
        ...item.episodes!,
        Episode(name: 'x', url: '', runtime: 5),
      ],
    );
    await store.save(rec('t1', withEmpty, episode: noUrl, at: 1));
    final own = (await store.record('t1'))!.episode!;
    expect(own.url, '');
    expect(own.name, 'Nameless');
    expect(own.runtime, isNull);
  });

  test(
    'a task saved again under another snapshot drops the one nobody uses now',
    () async {
      final series = sampleSeries();
      final film = sampleMovie();
      // The same URL as the series, with another item behind it.
      final changed = sampleSeries(seasons: 1, perSeason: 1);
      await store.save(rec('t1', series, episode: series.episodes![0], at: 1));

      // To another title: the series snapshot goes.
      await store.save(rec('t1', film, at: 2));
      expect((await rows('download_titles')).map((r) => r['title_url']), [
        film.url,
      ]);
      expect((await store.record('t1'))!.title.url, film.url);

      // Back to the series, then to a changed item of the same title.
      await store.save(rec('t1', series, episode: series.episodes![0], at: 3));
      await store.save(
        rec('t1', changed, episode: changed.episodes![0], at: 4),
      );
      expect((await rows('download_titles')).map((r) => r['item_hash']), [
        DownloadTitle.fromItem(changed).itemHash,
      ]);

      // A snapshot another record points at stays when this one leaves it.
      await store.save(
        rec('t2', changed, episode: changed.episodes![0], at: 5),
      );
      await store.save(rec('t1', series, episode: series.episodes![1], at: 6));
      expect(await count('download_titles'), 2);
      expect(
        (await store.record('t2'))!.title,
        DownloadTitle.fromItem(changed),
      );
      expect((await store.record('t1'))!.title, DownloadTitle.fromItem(series));
    },
  );

  test('writes land in the order they were issued', () async {
    final film = sampleMovie();
    // Twenty saves of one task, each from a changed item, without waiting.
    final writes = <Future<void>>[];
    late MultimediaItem lastItem;
    for (var i = 0; i < 20; i++) {
      final item = sampleSeries(posterUrl: 'https://img.test/p$i.jpg');
      lastItem = item;
      writes.add(
        store.save(rec('t1', item, episode: item.episodes![i % 12], at: i)),
      );
    }
    await Future.wait(writes);
    final last = (await store.record('t1'))!;
    expect(last.createdAtMs, 19);
    expect(last.title.posterUrl, 'https://img.test/p19.jpg');
    expect(last.episode!.name, lastItem.episodes![19 % 12].name);
    // Every older snapshot went with the save that left it.
    expect(await count('download_titles'), 1);

    // Saved, removed, saved again, without waiting between.
    final mixed = <Future<void>>[
      store.save(rec('m1', film, at: 1)),
      store.remove('m1'),
      store.save(rec('m1', film, at: 3)),
      store.save(rec('m2', film, at: 4)),
      store.remove('m2'),
    ];
    await Future.wait(mixed);
    expect((await store.record('m1'))!.createdAtMs, 3);
    expect(await store.record('m2'), isNull);
    expect(await count('download_records'), 2);
    expect(await count('download_titles'), 2);
  });

  test(
    'save is one transaction: a record the database refuses leaves no title',
    () async {
      final item = sampleSeries();
      await db.customStatement(
        'CREATE TRIGGER refuse_record BEFORE INSERT ON download_records '
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      );
      await expectLater(
        store.save(rec('t1', item, episode: item.episodes![0], at: 1)),
        throwsA(anything),
      );
      expect(await count('download_titles'), 0);
      expect(await count('download_records'), 0);

      // The failure leaves the store working.
      await db.customStatement('DROP TRIGGER refuse_record');
      await store.save(rec('t1', item, episode: item.episodes![0], at: 2));
      expect(await count('download_titles'), 1);
    },
  );

  test(
    'a failed save leaves the older record and title as they were',
    () async {
      final older = sampleSeries(seasons: 1, perSeason: 1);
      await store.save(rec('t1', older, episode: older.episodes![0], at: 1));
      await db.customStatement(
        'CREATE TRIGGER refuse_record BEFORE INSERT ON download_records '
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      );
      final newer = sampleSeries(posterUrl: 'https://img.test/new.jpg');
      await expectLater(
        store.save(rec('t1', newer, episode: newer.episodes![3], at: 2)),
        throwsA(anything),
      );
      await db.customStatement('DROP TRIGGER refuse_record');

      final kept = (await store.record('t1'))!;
      expect(kept.createdAtMs, 1);
      expect(kept.title.posterUrl, older.posterUrl);
      expect(kept.title.episodes, hasLength(1));
      // The snapshot the failed save began to add is not left behind.
      expect(await count('download_titles'), 1);
    },
  );

  test('remove is one transaction: a title the database will not drop keeps its record', () async {
    final item = sampleSeries();
    await store.save(rec('t1', item, episode: item.episodes![0], at: 1));
    await db.customStatement(
      'CREATE TRIGGER refuse_title BEFORE DELETE ON download_titles '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    await expectLater(store.remove('t1'), throwsA(anything));
    expect(await count('download_records'), 1);
    expect(await count('download_titles'), 1);
    expect(await store.record('t1'), isNotNull);

    await db.customStatement('DROP TRIGGER refuse_title');
    await store.remove('t1');
    expect(await count('download_records'), 0);
    expect(await count('download_titles'), 0);
  });

  test('all() reads the records and their titles as one snapshot', () async {
    final series = sampleSeries();
    final film = sampleMovie();
    late DownloadRecordStore racing;
    Future<void>? moving;
    final hook = _AfterNextSelect(() async {
      // A save moves the task to another title, so the snapshot the first query
      // found a record under is dropped, between all()'s two queries. It is
      // issued from the root zone: inside all()'s own zone drift would run it
      // as part of all()'s transaction.
      moving = Zone.root.run(() => racing.save(rec('t1', film, at: 9)));
      await pumpEventQueue();
    });
    final intercepted = AppDatabase(
      NativeDatabase.memory().interceptWith(hook),
    );
    addTearDown(intercepted.close);
    racing = DownloadRecordStore(intercepted);
    await racing.save(rec('t1', series, episode: series.episodes![0], at: 1));

    hook.arm();
    final snapshot = await racing.all();
    await moving;

    // The list is the state before the move, whole: the record is not lost for
    // want of a snapshot the move took away.
    expect(snapshot.map((r) => r.taskId), ['t1']);
    expect(snapshot.single.title.url, series.url);
    // The move did happen, once all() was done.
    expect((await racing.record('t1'))!.title.url, film.url);
  });

  test('titles are keyed by url and item hash, and records are indexed by title url', () async {
    final titleColumns = await db
        .customSelect('PRAGMA table_info(download_titles)')
        .get();
    expect(
      {
        for (final c in titleColumns)
          if (c.read<int>('pk') > 0) c.read<int>('pk'): c.read<String>('name'),
      },
      {1: 'title_url', 2: 'item_hash'},
    );

    final recordColumns = await db
        .customSelect('PRAGMA table_info(download_records)')
        .get();
    final column = {for (final c in recordColumns) c.read<String>('name'): c};
    expect(column['task_id']!.read<int>('pk'), 1);
    expect(column['item_hash']!.read<int>('notnull'), 1);
    expect(column['title_url']!.read<int>('notnull'), 1);

    final indexes = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND tbl_name = 'download_records'",
        )
        .get();
    expect(
      indexes.map((row) => row.read<String>('name')),
      contains('download_records_title_url'),
    );
  });

  test('a record whose snapshot is missing is not returned', () async {
    final item = sampleSeries();
    await store.save(rec('t1', item, episode: item.episodes![0], at: 1));
    // One with no snapshot of its title at all, one whose title has a snapshot
    // under another hash.
    await db.customStatement(
      'INSERT INTO download_records '
      '(task_id, title_url, item_hash, created_at_ms) '
      "VALUES ('orphan', 'https://gone.test/title', 'abc', 5)",
    );
    await db.customStatement(
      'INSERT INTO download_records '
      '(task_id, title_url, item_hash, created_at_ms) '
      "VALUES ('stale', '${item.url}', 'not-the-hash', 6)",
    );

    expect(await store.record('orphan'), isNull);
    expect(await store.record('stale'), isNull);
    expect((await store.all()).map((r) => r.taskId), ['t1']);
    expect(await store.watchRecord('orphan').first, isNull);
    expect(await store.watchRecord('stale').first, isNull);
  });

  test(
    'damaged JSON in a title row reads as no episodes and no sync data',
    () async {
      final item = sampleSeries();
      await store.save(rec('t1', item, episode: item.episodes![0], at: 1));
      await db.customStatement(
        "UPDATE download_titles SET episodes_json = '[{\"name\"', "
        "sync_data_json = 'not json'",
      );

      final saved = (await store.record('t1'))!;
      expect(saved.title.episodes, isEmpty);
      expect(saved.title.syncData, isNull);
      expect(saved.title.title, 'The Long Show');
      expect(saved.episode!.name, item.episodes![0].name);
      expect((await store.all()).single.title.episodes, isEmpty);
    },
  );

  test('an episode entry that does not parse is left out and the others are read', () async {
    final item = sampleSeries(seasons: 1, perSeason: 2);
    await store.save(rec('t1', item, episode: item.episodes![0], at: 1));
    await store.save(rec('f1', sampleMovie(), at: 2));
    // Valid JSON throughout, but some entries hold a value of the wrong type
    // (a season that is text, a name that is a number, a rating that is
    // text) or are not objects at all.
    await db.customStatement(
      "UPDATE download_titles SET episodes_json = '["
      '{"name":"A","url":"u1","season":"1"},'
      '{"name":"B","url":"u2","season":2,"episode":3},'
      '{"name":5,"url":"u3"},'
      '{"name":"D","url":"u4","rating":"high"},'
      '{"name":"E","url":"u5","dubStatus":7},'
      '7,"x",null,[1]]'
      "' WHERE title_url = '${item.url}'",
    );

    final saved = (await store.record('t1'))!;
    // B and E are readable (E's dub status is not one the enum knows, so it
    // reads as none); the other entries are left out.
    expect(saved.title.episodes.map((e) => e.url), ['u2', 'u5']);
    expect(saved.title.episodes.first.season, 2);
    expect(saved.title.episodes.first.episode, 3);
    expect(saved.title.title, 'The Long Show');
    expect(saved.episode!.name, item.episodes![0].name);
    // One damaged row does not fail the list, and the others are as they were.
    final all = await store.all();
    expect(all.map((r) => r.taskId), ['f1', 't1']);
    expect(
      all.firstWhere((r) => r.taskId == 't1').title.episodes,
      saved.title.episodes,
    );
    expect(
      all.firstWhere((r) => r.taskId == 'f1').title.url,
      sampleMovie().url,
    );
  });

  test(
    'a snapshot is parsed once: every later read of it gives the same title',
    () async {
      final item = sampleSeries();
      await store.save(rec('t1', item, episode: item.episodes![0], at: 1));
      await store.save(rec('t2', item, episode: item.episodes![1], at: 2));

      final first = (await store.record('t1'))!.title;
      expect(
        identical((await store.record('t1'))!.title, first),
        isTrue,
        reason: 'a second read of the record',
      );
      expect(
        identical((await store.record('t2'))!.title, first),
        isTrue,
        reason: 'the other record of the snapshot',
      );
      expect(
        identical((await store.watchRecord('t1').first)!.title, first),
        isTrue,
        reason: 'watchRecord',
      );
      expect(
        (await store.all()).every((r) => identical(r.title, first)),
        isTrue,
        reason: 'all()',
      );
    },
  );

  test('a snapshot leaves the parsed ones with its last record and stays with the others', () async {
    final a = sampleSeries(seasons: 1, perSeason: 2);
    final b = sampleSeries(seasons: 2, perSeason: 2);
    await store.save(rec('t1', a, episode: a.episodes![0], at: 1));
    await store.save(rec('t2', a, episode: a.episodes![1], at: 2));
    await store.save(rec('t3', b, episode: b.episodes![2], at: 3));
    final titleA = (await store.record('t1'))!.title;
    final titleB = (await store.record('t3'))!.title;
    expect(identical(titleA, titleB), isFalse, reason: 'two snapshots');

    // t2 still points at A: it stays.
    await store.remove('t1');
    expect(identical((await store.record('t2'))!.title, titleA), isTrue);

    // t2 was its last record: the snapshot goes, and the entry with it. The
    // same item saved again is a new row under the same key, and is read afresh.
    await store.remove('t2');
    await store.save(rec('t4', a, episode: a.episodes![0], at: 4));
    final again = (await store.record('t4'))!.title;
    expect(again, titleA);
    expect(identical(again, titleA), isFalse);

    // The other snapshot was not touched.
    expect(identical((await store.record('t3'))!.title, titleB), isTrue);
  });

  test('a rating that is not a number is stored as no rating', () async {
    for (final bad in [double.nan, double.infinity, double.negativeInfinity]) {
      expect(
        DownloadEpisode.fromEpisode(Episode(name: 'x', url: 'u', rating: bad))
            .rating,
        isNull,
        reason: '$bad',
      );
    }
    // A number is kept, zero included.
    expect(
      DownloadEpisode.fromEpisode(Episode(name: 'x', url: 'u', rating: 0))
          .rating,
      0.0,
    );

    // A title with such ratings still saves, and reads back with no rating
    // where there was none to keep.
    final item = MultimediaItem(
      title: 'Odd ratings',
      url: 'https://p.test/odd',
      posterUrl: 'https://img.test/odd.jpg',
      contentType: MultimediaContentType.series,
      episodes: [
        Episode(
          name: 'a',
          url: 'https://p.test/odd/a',
          season: 1,
          episode: 1,
          rating: double.nan,
        ),
        Episode(
          name: 'b',
          url: 'https://p.test/odd/b',
          season: 1,
          episode: 2,
          rating: 8.5,
        ),
        Episode(
          name: 'c',
          url: 'https://p.test/odd/c',
          season: 1,
          episode: 3,
          rating: double.infinity,
        ),
      ],
    );
    await store.save(rec('t1', item, episode: item.episodes![1], at: 1));
    final saved = (await store.record('t1'))!;
    expect(saved.title.episodes.map((e) => e.rating), [null, 8.5, null]);
    expect(saved.episode!.rating, 8.5);
  });

  test('save keeps the main isolate responsive for a title of 3,000 episodes', () async {
    final file = openFile('gap.db');
    final fileStore = DownloadRecordStore(file);
    // With synopses of 220 characters, about what TMDB's overviews run to. Four
    // items that differ in their poster, so four snapshots.
    final items = [
      for (var i = 0; i < 4; i++)
        sampleSeries(
          seasons: 30,
          perSeason: 100,
          synopsisPad: 110,
          posterUrl: 'https://img.test/gap$i.jpg',
        ),
    ];
    expect(items.first.episodes, hasLength(3000));
    // Opens the database and its isolate, and the first worker, so that what is
    // measured is the save.
    await fileStore.save(
      rec('again', items[0], episode: items[0].episodes![0], at: 0),
    );

    // A task saved again from the item it already has: every attempt finds the
    // task's previous row and has its hash to compare. Each attempt makes its
    // record afresh, as a caller does, so that none finds the title's JSON and
    // hash already worked out by an earlier one.
    var attempt = 0;
    final again = await lowestMaxHold(() {
      attempt++;
      return fileStore.save(
        rec('again', items[0], episode: items[0].episodes![0], at: attempt),
      );
    });
    expect(again, lessThan(kFrameBudget), reason: 'a task saved again');

    // New tasks from items the store has not seen: each attempt adds a snapshot
    // of a megabyte and a half.
    var next = 0;
    final added = await lowestMaxHold(() {
      next++;
      final item = items[next];
      return fileStore.save(
        rec('new$next', item, episode: item.episodes![0], at: next),
      );
    });
    expect(added, lessThan(kFrameBudget), reason: 'a new snapshot');

    // And the work was done.
    final saved = (await fileStore.record('new1'))!;
    expect(saved.title.episodes, hasLength(3000));
    expect(saved.title, DownloadTitle.fromItem(items[1]));
    expect((await fileStore.record('again'))!.createdAtMs, attempt);
  });

  test('a title of 100 episodes or more is prepared on a worker isolate, a smaller one inline', () async {
    var worker = 0;
    Future<R> counting<R>(FutureOr<R> Function() computation) {
      worker++;
      return Isolate.run(computation);
    }

    final counted = DownloadRecordStore(db, runInWorker: counting);
    final at99 = sampleSeries(seasons: 1, perSeason: 99);
    final at100 = sampleSeries(seasons: 1, perSeason: 100);
    final at101 = sampleSeries(seasons: 1, perSeason: 101);
    expect([at99, at100, at101].map((i) => i.episodes!.length), [99, 100, 101]);

    await counted.save(rec('film', sampleMovie(), at: 1));
    await counted.save(rec('s99', at99, episode: at99.episodes![0], at: 2));
    expect(worker, 0, reason: 'a film, and 99 episodes');
    await counted.save(rec('s100', at100, episode: at100.episodes![0], at: 3));
    expect(worker, 1, reason: '100 episodes');
    await counted.save(rec('s101', at101, episode: at101.episodes![0], at: 4));
    expect(worker, 2, reason: '101 episodes');

    // Whichever way it was prepared, each landed whole.
    expect((await counted.record('film'))!.title.url, sampleMovie().url);
    expect((await counted.record('s99'))!.title, DownloadTitle.fromItem(at99));
    expect(
      (await counted.record('s100'))!.title,
      DownloadTitle.fromItem(at100),
    );
    expect(
      (await counted.record('s101'))!.title,
      DownloadTitle.fromItem(at101),
    );
    expect(await count('download_titles'), 4);
  });

  test('the worker and the main isolate make the same JSON and hash', () async {
    // The store's own worker.
    await store.save(
      DownloadRecord(taskId: 'w', title: bigTitle(), createdAtMs: 1),
    );
    final viaWorker = (await rows('download_titles')).single;
    await store.remove('w');

    // The same title with the preparation done inline.
    Future<R> inline<R>(FutureOr<R> Function() computation) async =>
        computation();
    final inlineStore = DownloadRecordStore(db, runInWorker: inline);
    await inlineStore.save(
      DownloadRecord(taskId: 'i', title: bigTitle(), createdAtMs: 2),
    );
    final viaInline = (await rows('download_titles')).single;

    // Byte for byte the same, and the same as the independent digests.
    expect(viaWorker['item_hash'], bigItemHash);
    expect(viaInline['item_hash'], bigItemHash);
    expect(viaInline['episodes_json'], viaWorker['episodes_json']);
    expect(
      sha256
          .convert(utf8.encode(viaWorker['episodes_json'] as String))
          .toString(),
      bigEpisodesDigest,
    );
    // And the title's own getter, on this isolate.
    expect(bigTitle().itemHash, bigItemHash);
    expect(
      sha256.convert(utf8.encode(bigTitle().episodesJson)).toString(),
      bigEpisodesDigest,
    );
    // What is read back is the title that was saved.
    expect((await inlineStore.record('i'))!.title, bigTitle());
  });

  test('writes land in the order they were issued when some are prepared on a worker', () async {
    final film = sampleMovie();
    // The first save of each big title takes a worker; the film's does not, and
    // must not overtake the one ahead of it.
    final writes = <Future<void>>[
      store.save(
        DownloadRecord(taskId: 'x', title: bigTitle(), createdAtMs: 1),
      ),
      store.remove('x'),
      store.save(rec('x', film, at: 3)),
      store.save(
        DownloadRecord(taskId: 'y', title: bigTitle(), createdAtMs: 4),
      ),
      store.remove('y'),
      store.save(
        DownloadRecord(taskId: 'y', title: bigTitle(), createdAtMs: 6),
      ),
    ];
    await Future.wait(writes);

    expect((await store.all()).map((r) => '${r.taskId}@${r.createdAtMs}'), [
      'y@6',
      'x@3',
    ]);
    expect((await store.record('x'))!.title.url, film.url);
    expect((await store.record('y'))!.title, bigTitle());
    expect(await count('download_titles'), 2);
  });

  test('a worker that fails fails its own save and no other', () async {
    var calls = 0;
    Future<R> flaky<R>(FutureOr<R> Function() computation) {
      if (++calls == 1) return Future<R>.error(StateError('no worker'));
      return Isolate.run(computation);
    }

    final flakyStore = DownloadRecordStore(db, runInWorker: flaky);
    final first = flakyStore.save(
      DownloadRecord(taskId: 'a', title: bigTitle(), createdAtMs: 1),
    );
    final second = flakyStore.save(rec('b', sampleMovie(), at: 2));
    final third = flakyStore.save(
      DownloadRecord(taskId: 'c', title: bigTitle(), createdAtMs: 3),
    );
    await expectLater(first, throwsStateError);
    await second;
    await third;

    expect(await flakyStore.record('a'), isNull);
    expect(await flakyStore.record('b'), isNotNull);
    expect((await flakyStore.record('c'))!.title, bigTitle());
    // The failed save added nothing: the film's snapshot and the big one.
    expect(await count('download_titles'), 2);
    expect(calls, 2, reason: 'the two big titles; the film needs no worker');
  });

  test('watchRecord emits the record, then each change to it', () async {
    final item = sampleSeries(seasons: 1, perSeason: 2);
    final seen = <DownloadRecord?>[];
    final subscription = store.watchRecord('t1').listen(seen.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    expect(seen, [null]);

    final first = rec('t1', item, episode: item.episodes![0], at: 1);
    await store.save(first);
    await pumpEventQueue();
    expect(seen, [null, first]);

    // The record's episode changes.
    final again = rec('t1', item, episode: item.episodes![1], at: 2);
    await store.save(again);
    await pumpEventQueue();
    expect(seen, [null, first, again]);

    // The record is saved again from a changed item: it points at another
    // snapshot now.
    final changed = sampleSeries(
      seasons: 2,
      perSeason: 2,
      posterUrl: 'https://img.test/new.jpg',
    );
    final moved = rec('t1', changed, episode: changed.episodes![3], at: 3);
    await store.save(moved);
    await pumpEventQueue();
    expect(seen, [null, first, again, moved]);
    expect(seen.last!.title.posterUrl, 'https://img.test/new.jpg');
    expect(seen.last!.title.episodes, hasLength(4));

    await store.remove('t1');
    await pumpEventQueue();
    expect(seen, hasLength(5));
    expect(seen.last, isNull);
  });

  test('watchRecord stays quiet for other records', () async {
    final series = sampleSeries(seasons: 1, perSeason: 3);
    final film = sampleMovie();
    final mine = rec('t1', series, episode: series.episodes![0], at: 1);
    await store.save(mine);

    final seen = <DownloadRecord?>[];
    final subscription = store.watchRecord('t1').listen(seen.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    expect(seen, [mine]);

    // Other titles' records, saved and removed.
    await store.save(rec('f1', film, at: 2));
    await pumpEventQueue();
    await store.save(rec('f2', film, at: 3));
    await pumpEventQueue();
    await store.remove('f1');
    await pumpEventQueue();
    await store.remove('f2');
    await pumpEventQueue();
    // Another record of this record's title, whose item is the same.
    await store.save(rec('t2', series, episode: series.episodes![1], at: 4));
    await pumpEventQueue();
    await store.remove('t2');
    await pumpEventQueue();
    // Another record of this record's title, from a changed item: a snapshot of
    // its own, and this record's is not touched.
    final changed = sampleSeries(
      seasons: 1,
      perSeason: 4,
      posterUrl: 'https://img.test/new.jpg',
    );
    await store.save(rec('t3', changed, episode: changed.episodes![3], at: 5));
    await pumpEventQueue();
    await store.remove('t3');
    await pumpEventQueue();
    // This record again, as it already is.
    await store.save(mine);
    await pumpEventQueue();

    expect(seen, [mine]);
  });

  test('the value classes compare by every field', () {
    final baseEpisode = dlEpisode();
    expect(dlEpisode(), baseEpisode);
    expect(dlEpisode().hashCode, baseEpisode.hashCode);
    for (final MapEntry(key: field, value: other)
        in episodeVariants().entries) {
      expect(other, isNot(baseEpisode), reason: field);
    }

    final baseTitle = dlTitle();
    expect(dlTitle(), baseTitle);
    expect(dlTitle().hashCode, baseTitle.hashCode);
    for (final MapEntry(key: field, value: other) in titleVariants().entries) {
      expect(other, isNot(baseTitle), reason: field);
    }

    DownloadRecord record({
      String taskId = 't1',
      DownloadTitle? title,
      DownloadEpisode? episode = const DownloadEpisode(name: 'Pilot', url: 'u'),
      int createdAtMs = 5,
      DownloadKey key = (title: 'title', episode: 'episode'),
      DownloadPhase? phase = DownloadPhase.failed,
      DownloadProblem? problem = DownloadProblem.linkExpired,
      DownloadFile? file = const DownloadFile('/d/a.mp4'),
      int? totalBytes = 20,
      int? receivedBytes = 10,
      int? finishedAtMs,
      List<DownloadSideFile> sideFiles = const [
        DownloadSideFile(file: DownloadFile('/d/a.srt'), label: 'English'),
      ],
      Map<String, Object?>? link = const {'url': 'https://x.test/1'},
    }) => DownloadRecord(
      taskId: taskId,
      title: title ?? dlTitle(),
      episode: episode,
      createdAtMs: createdAtMs,
      key: key,
      phase: phase,
      problem: problem,
      file: file,
      totalBytes: totalBytes,
      receivedBytes: receivedBytes,
      finishedAtMs: finishedAtMs,
      sideFiles: sideFiles,
      link: link == null ? null : DownloadLink(link),
    );
    DownloadRecord done(int at) =>
        record(phase: DownloadPhase.done, problem: null, finishedAtMs: at);
    final baseRecord = record();
    expect(record(), baseRecord);
    expect(record().hashCode, baseRecord.hashCode);
    expect(done(7), done(7));
    expect(done(8), isNot(done(7)), reason: 'finishedAtMs');
    // One that is as v2 saved it, whose id is worked out when it is compared.
    DownloadRecord plain({String name = 'Show'}) => DownloadRecord(
      taskId: 't1',
      title: dlTitle(name: name),
      episode: dlEpisode(),
      createdAtMs: 5,
    );
    expect(plain(), plain());
    expect(plain().hashCode, plain().hashCode);
    expect(plain(name: 'Other'), isNot(plain()));
    final changedRecords = <String, DownloadRecord>{
      'taskId': record(taskId: 't2'),
      'title': record(title: dlTitle(name: 'Other')),
      'episode': record(
        episode: const DownloadEpisode(name: 'Other', url: 'u'),
      ),
      'episode to null': record(episode: null),
      'createdAtMs': record(createdAtMs: 6),
      "the title's key": record(key: (title: 'other', episode: 'episode')),
      "the episode's key": record(key: (title: 'title', episode: null)),
      'phase': record(phase: DownloadPhase.waiting),
      'problem': record(problem: DownloadProblem.noSpace),
      'problem to null': record(problem: null),
      'phase to null': record(phase: null, problem: null),
      'file': record(file: const DownloadFile('/d/b.mp4')),
      "the file's root": record(
        file: const DownloadFile('/d/a.mp4', root: DownloadRoot.documents),
      ),
      'file to null': record(file: null),
      'totalBytes': record(totalBytes: 21),
      'receivedBytes': record(receivedBytes: 11),
      'sideFiles': record(
        sideFiles: const [
          DownloadSideFile(
            file: DownloadFile('/d/a.srt'),
            label: 'English',
            lang: 'en',
          ),
        ],
      ),
      'sideFiles to none': record(sideFiles: const []),
      'link': record(link: const {'url': 'https://x.test/2'}),
      'link to null': record(link: null),
    };
    for (final MapEntry(key: field, value: other) in changedRecords.entries) {
      expect(other, isNot(baseRecord), reason: field);
    }
    // Records of one title share it, and stay what they were.
    final shared = dlTitle();
    for (final one in [baseRecord, done(7), plain()]) {
      expect(one.withTitle(shared), one);
      expect(identical(one.withTitle(shared).title, shared), isTrue);
    }
    expect(baseRecord.toString(), allOf(contains('t1'), contains('Show')));
    expect(baseEpisode.toString(), contains('Pilot'));
    for (final text in ['$baseRecord', '$baseEpisode', '${dlTitle()}']) {
      expect(text, isNot(contains('.test')), reason: 'an address');
    }
  });

  test('the item hash: equal slim items have one, any difference another', () {
    final base = dlTitle();
    expect(base.itemHash, matches(RegExp(r'^[0-9a-f]{64}$')));

    // Equal items built apart have the same hash, and so have the same title
    // with its sync data in another order.
    expect(dlTitle().itemHash, base.itemHash);
    final ab = dlTitle(syncData: {'a': '1', 'b': '2'});
    final ba = dlTitle(syncData: {'b': '2', 'a': '1'});
    expect(ab, ba);
    expect(ab.itemHash, ba.itemHash);
    expect(
      DownloadTitle.fromItem(sampleSeries()).itemHash,
      DownloadTitle.fromItem(sampleSeries()).itemHash,
    );

    // What the store does not keep does not change it.
    final noisy = DownloadTitle.fromItem(
      sampleSeries(
        droppedMark: 'ignored',
      ).copyWith(score: 1.5, status: ShowStatus.completed, comingSoon: false),
    );
    expect(noisy, DownloadTitle.fromItem(sampleSeries()));
    expect(noisy.itemHash, DownloadTitle.fromItem(sampleSeries()).itemHash);

    // Whether it is for adults is kept, so it does.
    expect(
      DownloadTitle.fromItem(sampleSeries().copyWith(isAdult: false)).itemHash,
      isNot(noisy.itemHash),
    );

    // A difference in any field of the title or of an episode gives another
    // hash, and no two of the variants share one.
    final hashes = <String, String>{'the base': base.itemHash};
    for (final MapEntry(key: field, value: other) in titleVariants().entries) {
      expect(other.itemHash, isNot(base.itemHash), reason: field);
      hashes[field] = other.itemHash;
    }
    expect(hashes.values.toSet(), hasLength(hashes.length));

    // An empty value is not a missing one, and the order of episodes counts.
    expect(
      dlTitle(bannerUrl: '').itemHash,
      isNot(dlTitle(bannerUrl: null).itemHash),
    );
    expect(
      dlTitle(syncData: const {}).itemHash,
      isNot(dlTitle(syncData: null).itemHash),
    );
    expect(
      dlTitle(episodes: [dlEpisode(description: '')]).itemHash,
      isNot(dlTitle(episodes: [dlEpisode(description: null)]).itemHash),
    );
    final a = dlEpisode(url: 'https://p.test/a', number: 1);
    final b = dlEpisode(url: 'https://p.test/b', number: 2);
    expect(
      dlTitle(episodes: [a, b]).itemHash,
      isNot(dlTitle(episodes: [b, a]).itemHash),
    );
  });

  test('the item hash is the sha256 of a fixed canonical encoding', () {
    final title = DownloadTitle(
      url: 'https://p.test/s',
      title: 'S',
      posterUrl: 'https://img.test/p.jpg',
      contentType: MultimediaContentType.series,
      syncData: const {'b': '2', 'a': '1'},
      episodes: const [
        DownloadEpisode(
          name: 'E',
          url: 'https://p.test/e',
          season: 1,
          episode: 2,
          rating: 7.5,
          dubStatus: DubStatus.subbed,
        ),
      ],
    );
    // The title's fields in a fixed order as a JSON array (the sync data as
    // key and value pairs sorted by key), a newline, then the episodes as the
    // JSON array the store keeps in `episodes_json`.
    const canonical =
        '["https://p.test/s","S","https://img.test/p.jpg",null,null,null,'
        '"series",null,null,null,[["a","1"],["b","2"]],null,null,null,null,'
        'null,null]\n'
        '[{"name":"E","url":"https://p.test/e","season":1,"episode":2,'
        '"description":null,"posterUrl":null,"rating":7.5,"runtime":null,'
        '"airDate":null,"dubStatus":"subbed"}]';
    expect(title.itemHash, sha256.convert(utf8.encode(canonical)).toString());
    // A stored key must not change with a refactor. (The digest of the text
    // above, worked out with `shasum -a 256`.)
    expect(
      title.itemHash,
      '00a86b70afdcdb9d453d1791c6b64266c95c8acceb172582794e891bf36ec0ce',
    );
  });

  test('a snapshot read back hashes to the key it is stored under', () async {
    final item = sampleSeries();
    await store.save(rec('t1', item, episode: item.episodes![0], at: 1));
    final key = (await rows('download_titles')).single['item_hash'];
    expect(key, DownloadTitle.fromItem(item).itemHash);
    expect((await store.record('t1'))!.title.itemHash, key);
    expect((await store.all()).single.title.itemHash, key);
  });

  test('toJson and toItemJson write the keys the v2 readers parse', () {
    final item = sampleSeries(seasons: 1, perSeason: 1);
    final title = DownloadTitle.fromItem(item);

    expect(
      title.toItemJson().keys,
      unorderedEquals([
        'title',
        'url',
        'posterUrl',
        'bannerUrl',
        'logoUrl',
        'description',
        'type',
        'episodes',
        'provider',
        'year',
        'duration',
        'syncData',
        'isAdult',
        'tmdbId',
        'imdbId',
        'source',
        'addonUrl',
        'streamAddonUrl',
        'addonType',
      ]),
    );
    expect(title.toItemJson()['type'], 'series');

    final episode = DownloadEpisode.fromEpisode(item.episodes!.single);
    expect(
      episode.toJson().keys,
      unorderedEquals([
        'name',
        'url',
        'season',
        'episode',
        'description',
        'posterUrl',
        'rating',
        'runtime',
        'airDate',
        'dubStatus',
      ]),
    );
    expect(episode.toJson()['dubStatus'], 'none');
    expect(DownloadEpisode.fromJson(episode.toJson()), episode);
    expect(title.toItemJson()['episodes'], [episode.toJson()]);
  });

  test('an episode keeps that its number is only its place in the list', () {
    Episode entry({required bool numberIsPlace}) => Episode(
      name: 'Full match',
      url: 'https://p.test/match',
      season: 1,
      episode: 3,
      numberIsPlace: numberIsPlace,
    );
    final counted = DownloadEpisode.fromEpisode(entry(numberIsPlace: true));
    final numbered = DownloadEpisode.fromEpisode(entry(numberIsPlace: false));
    expect(counted.toEpisode().numberIsPlace, isTrue);
    expect(numbered.toEpisode().numberIsPlace, isFalse);
    expect(counted, isNot(numbered));

    // As `Episode` writes it: only when it is so. The text of a title that was
    // saved before, and with it the key of its snapshot, stays as it was.
    expect(numbered.toJson().keys, isNot(contains('numberIsPlace')));
    expect(counted.toJson(), {...numbered.toJson(), 'numberIsPlace': true});
    expect(DownloadEpisode.fromJson(counted.toJson()), counted);
    expect(DownloadEpisode.fromJson(numbered.toJson()), numbered);
    expect(Episode.fromJson(counted.toJson()).numberIsPlace, isTrue);
  });

  test('an episode keeps where v2 had it, for the marks set there', () {
    Episode entry({int? v2Number, int? v2Season}) => Episode(
      name: 'Part',
      url: 'https://p.test/part',
      season: 1,
      episode: 3,
      v2Number: v2Number,
      v2Season: v2Season,
    );
    final moved = DownloadEpisode.fromEpisode(entry(v2Number: 3, v2Season: 0));
    final same = DownloadEpisode.fromEpisode(entry());
    final back = DownloadEpisode.fromJson(moved.toJson());
    expect(back, moved);
    expect((back.toEpisode().v2Number, back.toEpisode().v2Season), (3, 0));
    expect(same.toJson().keys, isNot(contains(startsWith('v2'))));
    expect(moved.toJson(), {...same.toJson(), 'v2Number': 3, 'v2Season': 0});
  });

  test('toItem gives the item back, as far as it was kept', () {
    for (final item in [sampleSeries(), sampleMovie()]) {
      final title = DownloadTitle.fromItem(item);
      expect(usedFields(title.toItem()), usedFields(item));
      expect(DownloadTitle.fromItem(title.toItem()), title);
    }
    expect(DownloadTitle.fromItem(sampleMovie()).toItem().episodes, isNull);
    // The names are the ones that were kept: nothing is read as JSON again,
    // which would take an entity out of them.
    final odd = dlTitle(
      name: 'Q&amp;A',
      episodes: [dlEpisode(name: 'You &amp; Me')],
    ).toItem();
    expect((odd.title, odd.episodes!.single.name), ('Q&amp;A', 'You &amp; Me'));
  });

  test('a title keeps its own copies of the item\'s lists and maps', () {
    final syncData = {'imdb': 'tt1'};
    final item = MultimediaItem(
      title: 'Show',
      url: 'https://p.test/show',
      posterUrl: 'https://img.test/poster.jpg',
      syncData: syncData,
      episodes: [Episode(name: 'One', url: 'https://p.test/one')],
    );
    final title = DownloadTitle.fromItem(item);
    syncData['imdb'] = 'changed';
    expect(title.syncData, {'imdb': 'tt1'});
    expect(() => title.syncData!['x'] = 'y', throwsUnsupportedError);
    expect(
      () => title.episodes.add(title.episodes.first),
      throwsUnsupportedError,
    );
  });
}
