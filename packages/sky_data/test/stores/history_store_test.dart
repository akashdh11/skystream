import 'dart:async' show unawaited;

import 'package:drift/drift.dart'
    show ApplyInterceptor, StringExpressionOperators, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart';
// The generated companions, to seed rows faster than the store writes them.
import 'package:sky_data/src/db/app_database.dart';
import 'package:sky_data/src/stores/history_store.dart'
    show episodeProgressRow, historyTitleRow;
import 'package:sky_test/sky_test.dart';

import '../support/not_warm.dart';
import '../support/open_file.dart';
import '../support/select_log.dart';

HistoryEntry movie({
  required String url,
  int at = 0,
  int pos = 0,
  int dur = 0,
}) => HistoryEntry(
  titleUrl: url,
  title: 'Movie $url',
  posterUrl: 'https://img.test/$url.jpg',
  contentType: 'movie',
  positionMs: pos,
  durationMs: dur,
  updatedAtMs: at,
);

HistoryEntry series({
  required String url,
  String? lastEpisodeUrl,
  int? season,
  int? episode,
  int at = 0,
  int pos = 0,
  int dur = 0,
}) => HistoryEntry(
  titleUrl: url,
  title: 'Series $url',
  posterUrl: 'https://img.test/$url.jpg',
  contentType: 'series',
  positionMs: pos,
  durationMs: dur,
  lastEpisodeUrl: lastEpisodeUrl,
  season: season,
  episode: episode,
  updatedAtMs: at,
);

EpisodeProgressEntry ep({
  required String url,
  required String titleUrl,
  int at = 0,
  int pos = 0,
  int dur = 0,
}) => EpisodeProgressEntry(
  episodeUrl: url,
  titleUrl: titleUrl,
  positionMs: pos,
  durationMs: dur,
  updatedAtMs: at,
);

/// Every field set, so a lost or crossed field shows.
const full = HistoryEntry(
  titleUrl: 'https://p.test/show',
  title: 'Show',
  posterUrl: 'https://p.test/poster.jpg',
  bannerUrl: 'https://p.test/banner.jpg',
  description: 'A show',
  contentType: 'series',
  provider: 'Provider',
  tmdbId: 42,
  imdbId: 'tt0042',
  source: 'stremio',
  addonUrl: 'https://addon.test/manifest.json',
  addonType: 'catalog',
  positionMs: 60000,
  durationMs: 1440000,
  lastStreamUrl: 'https://p.test/stream.m3u8',
  lastEpisodeUrl: 'https://p.test/show/e2',
  season: 1,
  episode: 2,
  episodeTitle: 'Two',
  episodePosterUrl: 'https://p.test/e2.jpg',
  updatedAtMs: 1700000000000,
);

const fullEpisode = EpisodeProgressEntry(
  episodeUrl: 'https://p.test/show/e2',
  titleUrl: 'https://p.test/show',
  season: 1,
  episode: 2,
  episodeTitle: 'Two',
  episodePosterUrl: 'https://p.test/e2.jpg',
  lastStreamUrl: 'https://p.test/stream.m3u8',
  positionMs: 60000,
  durationMs: 1440000,
  updatedAtMs: 1700000000000,
);

/// Builds an entry from a v2 map, the inverse of [HistoryEntry.toV2Map].
HistoryEntry titleFromV2(Map<String, Object?> m) => HistoryEntry(
  titleUrl: m['url']! as String,
  title: m['title']! as String,
  posterUrl: m['posterUrl']! as String,
  bannerUrl: m['bannerUrl'] as String?,
  description: m['description'] as String?,
  contentType: m['contentType']! as String,
  provider: m['provider'] as String?,
  tmdbId: m['tmdbId'] as int?,
  imdbId: m['imdbId'] as String?,
  source: m['source'] as String?,
  addonUrl: m['addonUrl'] as String?,
  addonType: m['addonType'] as String?,
  positionMs: m['position']! as int,
  durationMs: m['duration']! as int,
  lastStreamUrl: m['lastStreamUrl'] as String?,
  lastEpisodeUrl: m['lastEpisodeUrl'] as String?,
  season: m['season'] as int?,
  episode: m['episode'] as int?,
  episodeTitle: m['episodeTitle'] as String?,
  episodePosterUrl: m['episodePosterUrl'] as String?,
  updatedAtMs: m['timestamp']! as int,
);

/// Builds an episode entry from a v2 map, the inverse of
/// [EpisodeProgressEntry.toV2Map].
EpisodeProgressEntry episodeFromV2(Map<String, Object?> m) =>
    EpisodeProgressEntry(
      episodeUrl: m['lastEpisodeUrl']! as String,
      titleUrl: m['url']! as String,
      season: m['season'] as int?,
      episode: m['episode'] as int?,
      episodeTitle: m['episodeTitle'] as String?,
      episodePosterUrl: m['episodePosterUrl'] as String?,
      lastStreamUrl: m['lastStreamUrl'] as String?,
      positionMs: m['position']! as int,
      durationMs: m['duration']! as int,
      updatedAtMs: m['timestamp']! as int,
    );

/// A value of the same type as [value] that is not equal to it.
Object other(Object? value) => switch (value) {
  final String s => '$s~',
  final int i => i + 1,
  _ => throw ArgumentError.value(value, 'value', 'not a String or an int'),
};

/// Writes [titles] titles (`t<i>`, updated at [at] + `i`) and [episodes]
/// episodes (`e<i>`, updated at [at] + `i`, twenty to a title) in one batch.
Future<void> seed(
  AppDatabase db, {
  int titles = 0,
  int episodes = 0,
  int at = 0,
}) => db.batch((b) {
  b.insertAll(db.historyEntries, [
    for (var i = 0; i < titles; i++)
      HistoryEntriesCompanion.insert(
        titleUrl: 't$i',
        title: 'Title $i',
        posterUrl: 'https://img.test/t$i.jpg',
        contentType: 'series',
        positionMs: i,
        durationMs: 1000000,
        updatedAtMs: at + i,
      ),
  ]);
  b.insertAll(db.episodeProgress, [
    for (var i = 0; i < episodes; i++)
      EpisodeProgressCompanion.insert(
        episodeUrl: 'e$i',
        titleUrl: 't${i ~/ 20}',
        positionMs: i,
        durationMs: 1000000,
        updatedAtMs: at + i,
      ),
  ]);
});

String urlOf(HistoryEntry e) => e.titleUrl;

/// Checks the synchronous view against the database: the whole newest-first
/// list, every episode row, and each of [titleUrls] and [episodeUrls], whether
/// the database has it or not.
Future<void> expectViewMatches(
  HistoryStore store,
  AppDatabase db, {
  List<String> titleUrls = const [],
  List<String> episodeUrls = const [],
  String? step,
}) async {
  expect(
    store.peekNewestFirst(),
    await store.recent(limit: 1 << 20),
    reason: step,
  );
  final rows = await db.select(db.episodeProgress).get();
  for (final url in {...rows.map((r) => r.episodeUrl), ...episodeUrls}) {
    expect(
      store.peekEpisode(url),
      await store.episode(url),
      reason: '$step: $url',
    );
  }
  for (final url in titleUrls) {
    expect(store.peekTitle(url), await store.title(url), reason: '$step: $url');
  }
}

/// The test's in-memory database and a store over it, made on first use: a
/// test on a database file then opens no second database, which drift's debug
/// build would warn about.
AppDatabase? _memory;
HistoryStore? _store;
AppDatabase get db => _memory ??= AppDatabase.memory();
HistoryStore get store => _store ??= HistoryStore(db);

void main() {
  tearDown(() async {
    await _memory?.close();
    _memory = null;
    _store = null;
  });

  test('a series save writes the title row and the episode row', () async {
    await store.saveProgress(
      series(
        url: 's1',
        lastEpisodeUrl: 's1e2',
        season: 1,
        episode: 2,
        pos: 60000,
      ),
      episode: ep(url: 's1e2', titleUrl: 's1', pos: 60000, dur: 1440000),
    );
    expect((await store.title('s1'))!.lastEpisodeUrl, 's1e2');
    expect((await store.episode('s1e2'))!.durationMs, 1440000);

    // Over v2's 250-character key limit the URL is still the key, in full.
    final long = 'https://p.test/${'x' * 300}';
    await store.saveProgress(movie(url: long, at: 1));
    expect((await store.title(long))!.titleUrl, long);
  });

  test('a save replaces the whole row, as Hive put did', () async {
    await store.saveProgress(full, episode: fullEpisode);
    expect(await store.title(full.titleUrl), full);
    expect(await store.episode(fullEpisode.episodeUrl), fullEpisode);

    // Every optional field is null now; none of the old values may survive.
    final bare = movie(url: full.titleUrl, at: 5);
    final bareEpisode = ep(
      url: fullEpisode.episodeUrl,
      titleUrl: full.titleUrl,
    );
    await store.saveProgress(bare, episode: bareEpisode);
    expect(await store.title(full.titleUrl), bare);
    expect(await store.episode(fullEpisode.episodeUrl), bareEpisode);

    expect(
      () => store.saveProgress(
        bare,
        episode: ep(url: 'x', titleUrl: 'other'),
      ),
      throwsArgumentError,
      reason: "an episode row belongs to the title it is saved with",
    );
  });

  test('whoever asked hears which titles have no row any more', () async {
    final gone = <List<String>?>[];
    final db = AppDatabase.memory();
    addTearDown(db.close);
    final store = HistoryStore(db, maxTitles: 2, onTitlesGone: gone.add);
    for (final (at, url) in ['m1', 'm2', 'm3', 'm4'].indexed) {
      await store.saveProgress(movie(url: url, at: at));
    }
    await store.finish('m4', atMs: 5);
    expect(gone, isEmpty, reason: 'a finished one keeps its row');
    await store.remove('m9');
    expect(gone, isEmpty);
    await store.remove('m3');
    expect(gone, [
      ['m3'],
    ]);
    gone.clear();
    await store.saveProgress(movie(url: 'm5', at: 5));
    await store.prune();
    expect(gone, [
      unorderedEquals(['m1', 'm4']),
    ], reason: 'four are two too many, and the finished one goes first');
    gone.clear();
    // A sync has taken it out by itself.
    await store.warm();
    await store.refresh(titles: {'m5', 'm9'}, episodes: {});
    expect(gone, [
      ['m9'],
    ]);
    gone.clear();
    await store.clear();
    expect(gone, [null]);
  });

  test(
    "remove takes the title's episodes with it, and no other title's",
    () async {
      await store.saveProgress(
        series(url: 's1', at: 1),
        episode: ep(url: 's1e1', titleUrl: 's1', at: 1),
      );
      await store.saveProgress(
        series(url: 's1', at: 2),
        episode: ep(url: 's1e2', titleUrl: 's1', at: 2),
      );
      await store.saveProgress(
        series(url: 's2', at: 3),
        episode: ep(url: 's2e1', titleUrl: 's2', at: 3),
      );
      // A title's episodes, newest first.
      final ofS1 = await store.episodesOf('s1');
      expect(ofS1.map((e) => e.episodeUrl), ['s1e2', 's1e1']);
      expect(await store.watchEpisodesOf('s1').first, ofS1);

      await store.remove('s1');
      expect(await store.title('s1'), isNull);
      expect(await store.episode('s1e1'), isNull);
      expect(await store.episode('s1e2'), isNull);
      expect(await store.episodesOf('s1'), isEmpty);
      expect(await store.title('s2'), isNotNull);
      expect(await store.episode('s2e1'), isNotNull);
    },
  );

  test('touch changes time and position only on rows that exist', () async {
    final title = series(url: 's1', lastEpisodeUrl: 's1e1', at: 1, pos: 10);
    final episode = ep(url: 's1e1', titleUrl: 's1', at: 1, pos: 10, dur: 99);
    await store.saveProgress(title, episode: episode);

    await store.touch('s1', episodeUrl: 's1e1', timestampMs: 7, positionMs: 70);
    final touched = {'timestamp': 7, 'position': 70};
    expect((await store.title('s1'))!.toV2Map(), {
      ...title.toV2Map(),
      ...touched,
    });
    expect((await store.episode('s1e1'))!.toV2Map(), {
      ...episode.toV2Map(),
      ...touched,
    });

    // No episode URL: the title row alone.
    await store.touch('s1', timestampMs: 8, positionMs: 80);
    expect((await store.title('s1'))!.updatedAtMs, 8);
    expect((await store.episode('s1e1'))!.updatedAtMs, 7);

    // A missing episode row is not created, and the title row still changes.
    await store.touch('s1', episodeUrl: 's1e9', timestampMs: 9, positionMs: 90);
    expect(await store.episode('s1e9'), isNull);
    expect((await store.title('s1'))!.updatedAtMs, 9);
    expect((await store.episode('s1e1'))!.updatedAtMs, 7, reason: 'not s1e9');

    // A missing title row is not created.
    await store.touch('s9', timestampMs: 9, positionMs: 90);
    expect(await store.title('s9'), isNull);
  });

  test('touch with no title row leaves the episode row as it was', () async {
    final episode = ep(url: 's1e1', titleUrl: 's1', at: 1, pos: 10);
    await store.saveProgress(series(url: 's1', at: 1), episode: episode);
    // An orphan, as v2's EP_ rows could be: pruning the title keeps it.
    expect(await HistoryStore(db, maxTitles: 0).prune(), 1);
    expect(await store.title('s1'), isNull);

    // v2 updates the EP_ row only inside its check of the title row
    // (storage_service.dart:581-607).
    await store.touch('s1', episodeUrl: 's1e1', timestampMs: 5, positionMs: 50);
    expect(await store.episode('s1e1'), episode);
  });

  group('a finished title', () {
    /// A series at 40 % of its second episode, both episodes saved.
    Future<({HistoryEntry title, List<EpisodeProgressEntry> episodes})>
    begun() async {
      for (final (url, at) in [('s-e1', 100), ('s-e2', 200)]) {
        await store.saveProgress(
          series(url: 's', lastEpisodeUrl: url, at: at, pos: 40, dur: 100),
          episode: ep(url: url, titleUrl: 's', at: at, pos: 40, dur: 100),
        );
      }
      return (
        title: (await store.title('s'))!,
        episodes: await store.episodesOf('s'),
      );
    }

    /// The whole history: each title's URL, its position and whether it is
    /// finished.
    Future<List<(String, int, bool)>> all() async => [
      for (final (:entry, :isFinished)
          in await store.watchAll(limit: 1 << 20).first)
        (entry.titleUrl, entry.positionMs, isFinished),
    ];

    for (final warm in [false, true]) {
      test('is in the whole history, and nowhere else, '
          '${warm ? 'warm' : 'cold'}', () async {
        if (warm) await store.warm();
        await store.saveProgress(movie(url: 'm', at: 150, pos: 7, dur: 100));
        await begun();
        await store.finish('s', atMs: 300);
        await store.warm();

        expect(await all(), [('s', 40, true), ('m', 7, false)]);
        expect(await store.title('s'), isNull);
        expect(await store.watchTitle('s').first, isNull);
        expect((await store.recent()).map(urlOf), ['m']);
        expect((await store.watchRecent().first).map(urlOf), ['m']);
        expect(await store.episodesOf('s'), isEmpty);
        expect(await store.episode('s-e2'), isNull);
        await expectViewMatches(
          store,
          db,
          titleUrls: ['s', 'm'],
          episodeUrls: ['s-e1', 's-e2'],
        );
      });
    }

    test('gets no row it had not', () async {
      await store.finish('nobody', atMs: 1);
      expect(await all(), isEmpty);
    });

    test('stays finished when it is saved at 85 % or more, as the player does '
        'last of all, and its episode is not saved', () async {
      await store.warm();
      await begun();
      await store.finish('s', atMs: 300);
      for (final (pos, at) in [(100, 310), (85, 320)]) {
        await store.saveProgress(
          series(url: 's', lastEpisodeUrl: 's-e2', at: at, pos: pos, dur: 100),
          episode: ep(url: 's-e2', titleUrl: 's', at: at, pos: pos, dur: 100),
        );
        expect(await all(), [('s', pos, true)]);
        expect(await store.title('s'), isNull);
        expect(await store.episode('s-e2'), isNull);
        await expectViewMatches(
          store,
          db,
          titleUrls: ['s'],
          episodeUrls: ['s-e2'],
        );
      }
      final (:entry, isFinished: _) =
          (await store.watchAll(limit: 1).first).single;
      expect(entry.updatedAtMs, 320, reason: 'the time as saved');
    });

    test('is unfinished again when it is saved below 85 %, or without a '
        'length', () async {
      await store.warm();
      for (final (pos, dur) in [(84, 100), (0, 100), (500, 0)]) {
        await begun();
        await store.finish('s', atMs: 300);
        await store.saveProgress(
          series(url: 's', lastEpisodeUrl: 's-e1', at: 400, pos: pos, dur: dur),
          episode: ep(url: 's-e1', titleUrl: 's', at: 400, pos: pos, dur: dur),
        );
        expect(await all(), [('s', pos, false)]);
        expect((await store.title('s'))?.positionMs, pos);
        expect((await store.episodesOf('s')).map((e) => e.episodeUrl), [
          's-e1',
        ]);
        await expectViewMatches(
          store,
          db,
          titleUrls: ['s'],
          episodeUrls: ['s-e1', 's-e2'],
        );
      }
    });

    test('isn\'t touched by a tracker', () async {
      await store.warm();
      await begun();
      await store.finish('s', atMs: 300);
      await store.touch(
        's',
        episodeUrl: 's-e2',
        timestampMs: 900,
        positionMs: 5,
      );
      expect(await all(), [('s', 40, true)]);
      expect(await store.title('s'), isNull);
      expect(store.peekTitle('s'), isNull);
    });

    test('goes when the person removes it, and when all is cleared', () async {
      await store.warm();
      await begun();
      await store.finish('s', atMs: 300);
      await store.remove('s');
      expect(await all(), isEmpty);
      await begun();
      await store.finish('s', atMs: 300);
      await store.clear();
      expect(await all(), isEmpty);
      expect(await db.select(db.historyEntries).get(), isEmpty);
    });

    test('can be put back as it was: what goes can be read before, and written '
        'after', () async {
      await store.warm();
      final before = await begun();
      await store.finish('s', atMs: 300);
      for (final episode in before.episodes) {
        await store.saveProgress(before.title, episode: episode);
      }
      expect(await store.title('s'), before.title);
      expect(await store.episodesOf('s'), before.episodes);
      await expectViewMatches(
        store,
        db,
        titleUrls: ['s'],
        episodeUrls: ['s-e1', 's-e2'],
      );
    });

    test(
      'finished twice is one title, at the time it was watched last',
      () async {
        await store.saveProgress(movie(url: 'other', at: 500));
        for (final at in [100, 900]) {
          await store.saveProgress(movie(url: 'm', at: at, pos: 5, dur: 100));
          await store.finish('m', atMs: at + 10);
        }
        expect(await all(), [('m', 5, true), ('other', 0, false)]);
      },
    );

    test('is heard by who watches: Continue Watching loses it, and the whole '
        'history marks it', () async {
      final recent = <List<String>>[];
      final whole = <List<(String, bool)>>[];
      final title = <int?>[];
      final heard = [
        store.watchRecent().listen((rows) => recent.add([...rows.map(urlOf)])),
        store
            .watchAll(limit: 20)
            .listen(
              (rows) => whole.add([
                for (final row in rows) (row.entry.titleUrl, row.isFinished),
              ]),
            ),
        store.watchTitle('m').listen((row) => title.add(row?.positionMs)),
      ];
      addTearDown(() async {
        for (final one in heard) {
          await one.cancel();
        }
      });
      await pumpEventQueue();
      await store.saveProgress(movie(url: 'm', at: 1, pos: 5, dur: 100));
      await pumpEventQueue();
      await store.finish('m', atMs: 2);
      await pumpEventQueue();
      expect(recent, [
        <String>[],
        ['m'],
        <String>[],
      ]);
      expect(whole, [
        <(String, bool)>[],
        [('m', false)],
        [('m', true)],
      ]);
      expect(title, [null, 5, null]);
    });

    test(
      'goes before any other when there are too many, the oldest first',
      () async {
        final small = HistoryStore(db, maxTitles: 3);
        await small.warm();
        for (var at = 1; at <= 6; at++) {
          await small.saveProgress(movie(url: 'm$at', at: at));
        }
        for (final url in ['m2', 'm5', 'm6']) {
          await small.finish(url, atMs: 10);
        }
        // m4, m3 and m1 aren't finished: they are as many as are kept.
        expect(await small.prune(), 3);
        expect(
          (await small.watchAll(limit: 9).first).map((it) => urlOf(it.entry)),
          ['m4', 'm3', 'm1'],
        );
        await small.finish('m3', atMs: 11);
        await small.finish('m4', atMs: 11);
        await small.saveProgress(movie(url: 'm7', at: 7));
        expect(await small.prune(), 1);
        expect(
          (await small.watchAll(limit: 9).first).map((it) => urlOf(it.entry)),
          ['m7', 'm4', 'm1'],
          reason: 'of the finished ones the older went',
        );
        await expectViewMatches(small, db, titleUrls: ['m1', 'm3', 'm4', 'm7']);
      },
    );

    test(
      'leaves Continue Watching its whole window, among a thousand titles',
      () async {
        await seed(db, titles: 1000);
        await (db.update(db.historyEntries)
              ..where((t) => t.titleUrl.like('t%9')))
            .write(const HistoryEntriesCompanion(finishedAtMs: Value(1)));
        final window = await store.recent();
        expect(window, hasLength(20));
        expect(window.map(urlOf).take(3), ['t998', 't997', 't996']);
        expect(window.map(urlOf), isNot(contains('t989')));
        expect((await store.watchAll(limit: 120).first), hasLength(120));
        await store.warm();
        expect(store.peekNewestFirst(), hasLength(900));
      },
    );
  });

  group('a film that was left at 85 % or more', () {
    for (final warm in [false, true]) {
      test('is finished without a mark, in every read, '
          '${warm ? 'warm' : 'cold'}', () async {
        if (warm) await store.warm();
        for (final (url, pos) in [('at', 85), ('past', 99), ('before', 84)]) {
          await store.saveProgress(
            movie(url: url, at: pos, pos: pos, dur: 100),
          );
        }
        await store.saveProgress(movie(url: 'no length', at: 1, pos: 900));
        // An episode there isn't the end of its series.
        await store.saveProgress(
          series(url: 's', lastEpisodeUrl: 's-e1', at: 2, pos: 99, dur: 100),
          episode: ep(url: 's-e1', titleUrl: 's', at: 2, pos: 99, dur: 100),
        );
        await store.warm();

        const going = ['before', 's', 'no length'];
        expect((await store.recent()).map(urlOf), going);
        expect((await store.watchRecent().first).map(urlOf), going);
        expect(store.peekNewestFirst().map(urlOf), going);
        expect(
          [
            for (final row in await store.watchAll(limit: 10).first)
              if (row.isFinished) urlOf(row.entry),
          ],
          ['past', 'at'],
        );
        expect((await store.finished(limit: 10)).map(urlOf), ['past', 'at']);
        for (final url in ['at', 'past']) {
          expect(await store.title(url), isNull);
          expect(await store.watchTitle(url).first, isNull);
          expect(store.peekFinished(url)?.isMarked, isFalse);
        }
        await expectViewMatches(
          store,
          db,
          titleUrls: ['at', 'past', 'before', 's', 'no length'],
          episodeUrls: ['s-e1'],
        );
      });
    }

    test('is no title for whoever changes one that is going on', () async {
      final left = movie(url: 'm', at: 1, pos: 90, dur: 100);
      await store.saveProgress(left);
      expect(
        await store.change(
          'm',
          title: movie(url: 'm', at: 2),
          onlyIf: left,
        ),
        isNull,
      );
      await store.touch('m', timestampMs: 9, positionMs: 5);
      expect((await store.anyTitle('m'))?.entry, left);
    });

    test('goes before one that is going on, when there are too many', () async {
      final small = HistoryStore(db, maxTitles: 1);
      await small.saveProgress(movie(url: 'going', at: 1, pos: 5, dur: 100));
      await small.saveProgress(movie(url: 'over', at: 2, pos: 90, dur: 100));
      await small.prune();
      expect(
        (await small.watchAll(limit: 9).first).map((it) => it.entry).map(urlOf),
        ['going'],
      );
    });
  });

  group('a place that moves nothing', () {
    Future<(List<HistoryRow>, List<EpisodeProgressRow>)> rows() async => (
      await db.select(db.historyEntries).get(),
      await db.select(db.episodeProgress).get(),
    );

    /// A series at 40 % of its first episode, by season and number too.
    Future<void> begun() => store.saveProgress(
      series(
        url: 's',
        lastEpisodeUrl: 's-e1',
        season: 1,
        episode: 1,
        at: 100,
        pos: 40,
        dur: 100,
      ),
      episode: ep(url: 's-e1', titleUrl: 's', at: 100, pos: 40, dur: 100),
    );

    setUp(() => store.warm());

    test('is kept nowhere without a row', () async {
      await store.keepPlace(movie(url: 'm', at: 1, pos: 1, dur: 100));
      await store.keepPlace(
        series(url: 's', lastEpisodeUrl: 's-e1', at: 1, pos: 1, dur: 100),
        episode: ep(url: 's-e1', titleUrl: 's', at: 1, pos: 1, dur: 100),
      );
      final (titles, episodes) = await rows();
      expect([...titles, ...episodes], isEmpty);
    });

    test(
      'is put over the one of the same film, and nothing else changes',
      () async {
        await store.saveProgress(full);
        final (:entry, isFinished: _) = (await store.anyTitle(full.titleUrl))!;
        expect(entry, full);
        await store.saveProgress(
          const HistoryEntry(
            titleUrl: 'm',
            title: 'Film',
            posterUrl: 'p',
            description: 'What it is about',
            contentType: 'movie',
            lastStreamUrl: 'link',
            positionMs: 40,
            durationMs: 100,
            updatedAtMs: 1,
          ),
        );
        await store.keepTracks('m', (audio: 'ja', subtitle: null));
        await store.keepPlace(movie(url: 'm', at: 5, pos: 1, dur: 101));
        final film = (await store.title('m'))!;
        expect(
          (film.positionMs, film.durationMs, film.updatedAtMs),
          (1, 101, 5),
        );
        expect(
          (film.title, film.description, film.lastStreamUrl),
          ('Film', 'What it is about', 'link'),
        );
        expect(store.peekTracks('m')?.audio, 'ja');
        expect(await store.title(full.titleUrl), full);
        await expectViewMatches(
          store,
          db,
          titleUrls: ['m', full.titleUrl],
          episodeUrls: const [],
        );
      },
    );

    test(
      'leaves a series on its episode, and is that of the episode that has a '
      'row',
      () async {
        await begun();
        await store.saveProgress(
          series(url: 's', lastEpisodeUrl: 's-e2', at: 200, pos: 0, dur: 0),
          episode: ep(url: 's-e2', titleUrl: 's', at: 200),
        );
        final before = await store.title('s');
        await store.keepPlace(
          series(url: 's', lastEpisodeUrl: 's-e1', at: 300, pos: 90, dur: 100),
          episode: ep(url: 's-e1', titleUrl: 's', at: 300, pos: 90, dur: 100),
        );
        expect(await store.title('s'), before);
        final first = (await store.episode('s-e1'))!;
        expect((first.positionMs, first.updatedAtMs), (90, 300));
        await expectViewMatches(
          store,
          db,
          titleUrls: ['s'],
          episodeUrls: ['s-e1', 's-e2'],
        );
      },
    );

    test('is that of a series on the same episode, by its address or, without '
        'one, by its number', () async {
      for (final (index, title) in [
        series(url: 's', lastEpisodeUrl: 's-e1', at: 300, pos: 1, dur: 100),
        series(url: 's', season: 1, episode: 1, at: 300, pos: 1, dur: 100),
        // The Dub of it, whose place is its own.
        series(
          url: 's',
          lastEpisodeUrl: 's-e1-dub',
          season: 1,
          episode: 1,
          at: 300,
          pos: 1,
          dur: 100,
        ),
        // Another season's, and one whose number says nothing.
        series(
          url: 's',
          lastEpisodeUrl: 's2-e1',
          season: 2,
          episode: 1,
          at: 300,
          pos: 1,
          dur: 100,
        ),
        series(url: 's', lastEpisodeUrl: 's-?', at: 300, pos: 1, dur: 100),
      ].indexed) {
        await begun();
        await store.keepPlace(title);
        final now = (await store.title('s'))!;
        expect(now.positionMs, index < 2 ? 1 : 40, reason: '$index');
        expect(now.lastEpisodeUrl, 's-e1');
        expect((await store.episode('s-e1'))?.positionMs, 40);
      }
    });

    test('leaves what is finished finished, and is there for whoever opens it '
        'again', () async {
      await begun();
      await store.finish('s', atMs: 150);
      await store.keepPlace(
        series(url: 's', lastEpisodeUrl: 's-e1', at: 300, pos: 88, dur: 100),
        episode: ep(url: 's-e1', titleUrl: 's', at: 300, pos: 88, dur: 100),
      );
      expect(await store.title('s'), isNull);
      expect(await store.episodesOf('s'), isEmpty);
      final (:entry, :isFinished) = (await store.anyTitle('s'))!;
      expect(
        (entry.positionMs, entry.updatedAtMs, isFinished),
        (88, 300, true),
      );
      expect(await store.watchAnyTitle('s').first, await store.anyTitle('s'));
      expect(store.peekFinished('s'), (
        positionMs: 88,
        durationMs: 100,
        updatedAtMs: 300,
        episodeUrl: 's-e1',
        season: 1,
        episode: 1,
        streamUrl: null,
        isMarked: true,
      ));
      expect((await rows()).$1.single.finishedAtMs, 150);

      // Also a film that is finished by its place alone, once that goes back.
      await store.saveProgress(movie(url: 'm', at: 10, pos: 90, dur: 100));
      await store.keepPlace(movie(url: 'm', at: 20, pos: 1, dur: 100));
      expect((await store.recent()).map(urlOf), isEmpty);
      expect(store.peekFinished('m')?.positionMs, 1);
    });

    test(
      'of a title that ends elsewhere than its row says is its end',
      () async {
        const link = 'https://cdn.test/film.mkv';
        await store.saveProgress(
          const HistoryEntry(
            titleUrl: 'm',
            title: 'Film',
            posterUrl: '',
            contentType: 'movie',
            lastStreamUrl: link,
            positionMs: 40001,
            durationMs: 100001,
            updatedAtMs: 10,
          ),
        );
        await store.finish('m', atMs: 20, startsOver: true);
        final film = store.peekFinished('m')!;
        expect(film.positionMs / film.durationMs, greaterThanOrEqualTo(0.95));
        expect((film.durationMs, film.updatedAtMs), (100001, 10));
        expect((film.streamUrl, film.isMarked), (link, true));
        // One that nobody has played, and one that is past it already.
        await store.finish('nobody', atMs: 20, startsOver: true);
        expect(await store.anyTitle('nobody'), isNull);
        await store.saveProgress(movie(url: 'm2', at: 10, pos: 98, dur: 100));
        await store.finish('m2', atMs: 20, startsOver: true);
        expect(store.peekFinished('m2')?.positionMs, 98);
      },
    );

    test('is a change that the other devices are told of', () async {
      final log = ChangeLog.of(db);
      Future<List<int>> numbers() async => [
        (await log.all(PortableKind.title))['s']!.seq,
        (await log.all(PortableKind.episode))['s-e1']!.seq,
      ];
      await begun();
      final before = await numbers();
      await store.keepPlace(
        series(url: 's', lastEpisodeUrl: 's-e1', at: 300, pos: 1, dur: 100),
        episode: ep(url: 's-e1', titleUrl: 's', at: 300, pos: 1, dur: 100),
      );
      final after = await numbers();
      expect(after.first, greaterThan(before.first));
      expect(after.last, greaterThan(before.last));
    });

    test(
      'of a finished title is gone once that plays again, or is removed',
      () async {
        await store.saveProgress(movie(url: 'm', at: 10, pos: 90, dur: 100));
        await store.finish('m', atMs: 11);
        expect(store.peekFinished('m')?.isMarked, isTrue);
        await store.saveProgress(movie(url: 'm', at: 20, pos: 3, dur: 100));
        expect(store.peekFinished('m'), isNull);
        await store.finish('m', atMs: 21);
        await store.remove('m');
        expect(store.peekFinished('m'), isNull);
        expect(await store.anyTitle('m'), isNull);
      },
    );
  });

  group('the tracks that a person chose', () {
    const ja = (audio: 'ja', subtitle: null);

    /// What stands in the title's row.
    Future<ChosenTracks?> stored(String url) async {
      final row = await (db.select(
        db.historyEntries,
      )..where((t) => t.titleUrl.equals(url))).getSingleOrNull();
      return row == null
          ? null
          : (audio: row.chosenAudio, subtitle: row.chosenSubtitle);
    }

    setUp(() async {
      await store.warm();
      await store.saveProgress(movie(url: 'm', at: 100, pos: 40, dur: 100));
    });

    test('stay with the title through every write that comes after', () async {
      final before = await store.title('m');
      expect(store.peekTracks('m'), isNull);
      await store.keepTracks('m', ja);
      await store.keepTracks('m', (audio: null, subtitle: 'es forced'));
      const both = (audio: 'ja', subtitle: 'es forced');
      expect(store.peekTracks('m'), both);
      expect(await store.title('m'), before, reason: 'nothing else changes');

      for (final (step, write) in <(String, Future<Object?> Function())>[
        (
          'saved further on',
          () => store.saveProgress(movie(url: 'm', at: 200, pos: 50, dur: 100)),
        ),
        ('touched', () => store.touch('m', timestampMs: 300, positionMs: 60)),
        (
          'changed',
          () => store.change('m', title: movie(url: 'm', at: 400, pos: 5)),
        ),
        ('finished', () => store.finish('m', atMs: 500)),
        (
          'saved at its end',
          () => store.saveProgress(movie(url: 'm', at: 600, pos: 95, dur: 100)),
        ),
        (
          'begun again',
          () => store.saveProgress(movie(url: 'm', at: 700, pos: 1, dur: 100)),
        ),
        ('kept within the bounds', store.prune),
      ]) {
        await write();
        expect(store.peekTracks('m'), both, reason: step);
        expect(await stored('m'), both, reason: step);
      }
      final again = HistoryStore(db);
      await again.warm();
      expect(again.peekTracks('m'), both, reason: 'after a start of the app');
    });

    test(
      'are one by one: null says nothing of the one, and an empty text takes '
      'the choice away',
      () async {
        await store.keepTracks('m', (audio: 'ja', subtitle: 'none'));
        await store.keepTracks('m', (audio: '', subtitle: null));
        expect(store.peekTracks('m'), (audio: null, subtitle: 'none'));
        await store.keepTracks('m', (audio: null, subtitle: null));
        expect(store.peekTracks('m'), (audio: null, subtitle: 'none'));
        await store.keepTracks('m', (audio: null, subtitle: ''));
        expect(store.peekTracks('m'), isNull);
        expect(await stored('m'), (audio: null, subtitle: null));
      },
    );

    test('of a title without a row are kept nowhere', () async {
      await store.keepTracks('nobody', ja);
      expect(store.peekTracks('nobody'), isNull);
      expect(await stored('nobody'), isNull);
      await store.saveProgress(movie(url: 'nobody'));
      expect(store.peekTracks('nobody'), isNull);
    });

    test('are there of a finished title too', () async {
      await store.finish('m', atMs: 200);
      await store.keepTracks('m', ja);
      expect(store.peekTracks('m'), ja);
      expect(store.peekTitle('m'), isNull);
    });

    test('go with the title', () async {
      for (final (step, takeAway) in <(String, Future<Object?> Function())>[
        ('removed', () => store.remove('m')),
        ('cleared', store.clear),
        ('one too many', HistoryStore(db, maxTitles: 0).prune),
      ]) {
        await store.saveProgress(movie(url: 'm', at: 1));
        await store.keepTracks('m', ja);
        await takeAway();
        if (step == 'one too many') {
          // Another store's write, as a sync's is.
          await store.exclusively(
            () => store.refresh(titles: {'m'}, episodes: const {}),
          );
        }
        expect(store.peekTracks('m'), isNull, reason: step);
        await store.saveProgress(movie(url: 'm', at: 2));
        expect(store.peekTracks('m'), isNull, reason: '$step, watched again');
        expect(await stored('m'), (audio: null, subtitle: null), reason: step);
      }
    });

    test('are a change that the other devices are told of', () async {
      final log = ChangeLog.of(db);
      Future<int?> number() async =>
          (await log.all(PortableKind.title))['m']?.seq;
      final before = await number();
      await store.keepTracks('m', ja);
      expect(await number(), greaterThan(before!));
    });

    test('are asked for once the store is warm', () {
      expect(() => HistoryStore(db).peekTracks('m'), throwsStateError);
    });
  });

  group('a change', () {
    /// A series in its third episode of four, each of the three with its row.
    Future<HistoryEntry> begun() async {
      for (final (n, at) in [(1, 100), (2, 200), (3, 300)]) {
        await store.saveProgress(
          series(
            url: 's',
            lastEpisodeUrl: 's-e$n',
            season: 1,
            episode: n,
            at: at,
            pos: 40,
            dur: 100,
          ),
          episode: ep(url: 's-e$n', titleUrl: 's', at: at, pos: 40, dur: 100),
        );
      }
      return (await store.title('s'))!;
    }

    /// The series as it is once Home has gone on to its fourth episode, at the
    /// time it had.
    final next = series(
      url: 's',
      lastEpisodeUrl: 's-e4',
      season: 1,
      episode: 4,
      at: 300,
    );

    /// Both tables as they stand, row by row.
    Future<(List<HistoryRow>, List<EpisodeProgressRow>)> rows() async => (
      await db.select(db.historyEntries).get(),
      await db.select(db.episodeProgress).get(),
    );

    Future<void> expectNoRows() async {
      final (titles, episodes) = await rows();
      expect([...titles, ...episodes], isEmpty);
    }

    Future<void> expectRows(
      (List<HistoryRow>, List<EpisodeProgressRow>) wanted, {
      String? step,
    }) async {
      final (titles, episodes) = await rows();
      expect(titles, unorderedEquals(wanted.$1), reason: step);
      expect(episodes, unorderedEquals(wanted.$2), reason: step);
      await store.warm();
      await expectViewMatches(
        store,
        db,
        titleUrls: ['s', 'm'],
        episodeUrls: ['s-e1', 's-e2', 's-e3', 's-e4', 'm-e1'],
        step: step,
      );
    }

    for (final warm in [false, true]) {
      final how = warm ? 'warm' : 'cold';

      test(
        'puts another episode in the title\'s row, and back, $how',
        () async {
          if (warm) await store.warm();
          await begun();
          final before = await rows();

          final change = await store.change('s', title: next);
          expect(await store.title('s'), next);
          expect(await store.episodesOf('s'), hasLength(3));

          await store.takeBack(change!);
          await expectRows(before, step: 'taken back');
        },
      );

      test('forgets the places it is told, of that title alone, and gives them '
          'back, $how', () async {
        if (warm) await store.warm();
        await begun();
        await store.saveProgress(
          series(url: 'm', lastEpisodeUrl: 'm-e1', at: 50),
          episode: ep(url: 'm-e1', titleUrl: 'm', at: 50, pos: 7),
        );
        final before = await rows();

        final change = await store.change(
          's',
          forget: {'s-e1', 's-e3', 's-e9', 'm-e1'},
        );
        expect(
          [for (final e in await store.episodesOf('s')) e.episodeUrl],
          ['s-e2'],
        );
        expect(await store.episode('m-e1'), isNotNull);

        await store.takeBack(change!);
        await expectRows(before, step: 'taken back');
      });

      test('finishes the title as finish does, and takes that back, '
          '$how', () async {
        if (warm) await store.warm();
        final last = await begun();
        final before = await rows();

        final change = await store.change('s', finishedAtMs: 900);
        expect(await store.title('s'), isNull);
        expect(await store.episodesOf('s'), isEmpty);
        expect((await store.watchAll(limit: 9).first).single, (
          entry: last,
          isFinished: true,
        ));

        await store.takeBack(change!);
        await expectRows(before, step: 'taken back');
      });
    }

    test('gives a title without a row none, and forgets the places v2 left '
        'without one', () async {
      await db
          .into(db.episodeProgress)
          .insert(
            EpisodeProgressCompanion.insert(
              episodeUrl: 's-e1',
              titleUrl: 's',
              positionMs: 5,
              durationMs: 100,
              updatedAtMs: 1,
            ),
          );
      final before = await rows();
      final change = await store.change('s', title: next, forget: {'s-e1'});
      await expectNoRows();
      await store.takeBack(change!);
      await expectRows(before, step: 'taken back');
    });

    test(
      'is not made when the row is no longer the one it was made for',
      () async {
        final last = await begun();
        await store.touch('s', timestampMs: 400, positionMs: 60);
        final before = await rows();
        final change = await store.change(
          's',
          title: next,
          forget: {'s-e1'},
          onlyIf: last,
        );
        expect(change, isNull);
        await expectRows(before);

        final now = (await store.title('s'))!;
        expect(await store.change('s', title: next, onlyIf: now), isNotNull);
        expect(await store.title('s'), next);
      },
    );

    test('is not made for a title that was removed or finished '
        'meanwhile', () async {
      final last = await begun();
      await store.finish('s', atMs: 800);
      expect(await store.change('s', title: next, onlyIf: last), isNull);
      expect(await store.title('s'), isNull);
      await store.remove('s');
      expect(await store.change('s', title: next, onlyIf: last), isNull);
      await expectNoRows();
    });

    test('taken back leaves what the player has saved since', () async {
      await begun();
      final change = await store.change(
        's',
        title: next,
        forget: {'s-e1', 's-e2'},
      );
      final played = series(
        url: 's',
        lastEpisodeUrl: 's-e2',
        season: 1,
        episode: 2,
        at: 500,
        pos: 11,
        dur: 100,
      );
      final place = ep(url: 's-e2', titleUrl: 's', at: 500, pos: 11, dur: 100);
      await store.saveProgress(played, episode: place);

      await store.takeBack(change!);
      expect(await store.title('s'), played);
      expect(await store.episode('s-e2'), place);
      expect(
        (await store.episode('s-e1'))?.positionMs,
        40,
        reason: 'nobody has written this one since',
      );
    });

    test('that finished a title leaves it as the player did when it is watched '
        'again', () async {
      await begun();
      final change = await store.change('s', finishedAtMs: 900);
      final again = series(url: 's', lastEpisodeUrl: 's-e1', at: 950, pos: 3);
      await store.saveProgress(
        again,
        episode: ep(url: 's-e1', titleUrl: 's', at: 950, pos: 3),
      );
      await store.takeBack(change!);
      expect(await store.title('s'), again);
      expect((await store.episode('s-e1'))?.positionMs, 3);
      expect((await store.episode('s-e3'))?.positionMs, 40);
    });

    test('taken back gives no places to a title that was removed or finished '
        'since', () async {
      await begun();
      final first = await store.change('s', forget: {'s-e1'});
      await store.finish('s', atMs: 900);
      await store.takeBack(first!);
      expect(await store.episodesOf('s'), isEmpty);
      expect(await store.title('s'), isNull);

      await store.remove('s');
      await begun();
      final second = await store.change('s', forget: {'s-e1'});
      await store.remove('s');
      await store.takeBack(second!);
      await expectNoRows();
    });

    test('and the one after it are taken back one by one', () async {
      await begun();
      final before = await rows();
      final first = await store.change('s', title: next, forget: {'s-e1'});
      final second = await store.change('s', finishedAtMs: 900);
      await store.takeBack(second!);
      await store.takeBack(first!);
      await expectRows(before);
    });

    test('that fails half way is not there, nor is half of one taken '
        'back', () async {
      await store.warm();
      await begun();
      final before = await rows();
      await db.customStatement(
        'CREATE TRIGGER refuse_delete BEFORE DELETE ON episode_progress '
        "WHEN OLD.episode_url = 's-e2' BEGIN SELECT RAISE(ABORT, 'no'); END",
      );
      await expectLater(
        store.change('s', title: next, forget: {'s-e1', 's-e2'}),
        throwsA(anything),
      );
      await expectRows(before, step: 'the change failed');

      final change = await store.change('s', title: next, forget: {'s-e1'});
      final after = await rows();
      await db.customStatement(
        'CREATE TRIGGER refuse_insert BEFORE INSERT ON episode_progress '
        "BEGIN SELECT RAISE(ABORT, 'no'); END",
      );
      await expectLater(store.takeBack(change!), throwsA(anything));
      await expectRows(after, step: 'taking back failed');
    });

    test('of 1,200 places, and taking it back, keep the isolate '
        'responsive', () async {
      final file = openFile('change.db');
      final big = HistoryStore(file);
      await file.batch((b) {
        b.insert(file.historyEntries, historyTitleRow(movie(url: 's')));
        b.insertAll(file.episodeProgress, [
          for (var i = 0; i < 1200; i++)
            episodeProgressRow(ep(url: 's-e$i', titleUrl: 's', at: i, pos: i)),
        ]);
      });
      await big.warm();
      final all = {for (var i = 0; i < 1200; i++) 's-e$i'};
      final gap = await lowestMaxHold(() async {
        final change = await big.change('s', forget: all);
        expect(big.peekEpisode('s-e1199'), isNull);
        await big.takeBack(change!);
      });
      expect(gap, lessThan(kFrameBudget));
      expect(await big.episodesOf('s'), hasLength(1200));
      expect(big.peekEpisode('s-e1199')?.positionMs, 1199);
    });
  });

  test('watchTitle emits for its own row only', () async {
    final s1 = <HistoryEntry?>[];
    final s1Episodes = <List<EpisodeProgressEntry>>[];
    final newest = <List<HistoryEntry>>[];
    final subscriptions = [
      store.watchTitle('s1').listen(s1.add),
      store.watchEpisodesOf('s1').listen(s1Episodes.add),
      store.watchRecent(limit: 1).listen(newest.add),
    ];
    addTearDown(() => Future.wait(subscriptions.map((s) => s.cancel())));
    await pumpEventQueue();

    final first = series(url: 's1', at: 10);
    final firstEpisode = ep(url: 's1e1', titleUrl: 's1', at: 10);
    await store.saveProgress(first, episode: firstEpisode);
    await pumpEventQueue();

    // Writes to s2, older than s1, change none of the three results.
    await store.saveProgress(
      series(url: 's2', at: 1),
      episode: ep(url: 's2e1', titleUrl: 's2', at: 1),
    );
    await store.touch('s2', episodeUrl: 's2e1', timestampMs: 2, positionMs: 5);
    await store.remove('s2');
    await pumpEventQueue();

    final second = series(url: 's1', at: 20, pos: 9);
    await store.saveProgress(second);
    await pumpEventQueue();

    expect(s1, [null, first, second]);
    expect(s1Episodes, [
      <EpisodeProgressEntry>[],
      [firstEpisode],
    ]);
    expect(newest, [
      <HistoryEntry>[],
      [first],
      [second],
    ], reason: 's1 stays the newest title, so only its own saves show');
  });

  test('prune keeps the newest 1,000 titles and 10,000 episodes', () async {
    for (var i = 0; i < 1005; i++) {
      await store.saveProgress(movie(url: 'm$i', at: i));
    }
    expect(await store.prune(), 5);
    expect(await store.title('m0'), isNull);
    expect(await store.title('m4'), isNull);
    expect(await store.title('m5'), isNotNull);
    expect(await store.title('m1004'), isNotNull);

    // 1,200 over the bound: more rows than one delete statement takes.
    await seed(db, episodes: 11200);
    expect(await store.prune(), 1200);
    expect(await store.episode('e1199'), isNull);
    expect(await store.episode('e1200'), isNotNull);
    expect(await store.episode('e11199'), isNotNull);
    expect(await store.prune(), 0);

    expect(() => HistoryStore(db, maxTitles: -1), throwsRangeError);
    expect(() => HistoryStore(db, maxEpisodes: -1), throwsRangeError);
  });

  test(
    'prune bounds titles and episodes on their own, ties kept by URL',
    () async {
      final small = HistoryStore(db, maxTitles: 2, maxEpisodes: 2);
      await small.warm();
      // Title a (oldest) has four episodes; b and c tie at time 2.
      for (final (url, at) in [('a1', 5), ('a2', 5), ('a3', 6), ('a4', 4)]) {
        await small.saveProgress(
          series(url: 'a', at: 1),
          episode: ep(url: url, titleUrl: 'a', at: at),
        );
      }
      for (final (url, at) in [('c', 2), ('b', 2), ('d', 3)]) {
        await small.saveProgress(movie(url: url, at: at));
      }

      // Titles d@3, b@2, c@2, a@1 keep the first two: of the tie, the smaller
      // URL stays. Episodes a3@6, a1@5, a2@5, a4@4 likewise keep two.
      expect(await small.prune(), 4);
      expect((await small.recent()).map(urlOf), ['d', 'b']);
      // Title a is gone, and its newest episodes stay: the bounds are separate.
      expect((await small.episodesOf('a')).map((e) => e.episodeUrl), [
        'a3',
        'a1',
      ]);
      await expectViewMatches(
        small,
        db,
        titleUrls: ['a', 'b', 'c', 'd'],
        episodeUrls: ['a1', 'a2', 'a3', 'a4'],
      );
    },
  );

  test('saveProgress prunes once titles exceed maxTitles + 50', () async {
    final small = HistoryStore(db, maxTitles: 2);
    for (var i = 0; i < 52; i++) {
      await small.saveProgress(movie(url: 'm$i', at: i));
    }
    expect(await small.recent(limit: 100), hasLength(52));
    await small.saveProgress(movie(url: 'm52', at: 52));
    // The bound holds exactly: the row the save wrote is one of the two.
    expect((await small.recent(limit: 100)).map(urlOf), ['m52', 'm51']);
  });

  test('saveProgress prunes once episodes exceed maxEpisodes + 500', () async {
    // One title, far under its own trigger (10 + 50), so only the episodes
    // can set the prune off. The slack is fixed at 500, so the bound is 1.
    final small = HistoryStore(db, maxTitles: 10, maxEpisodes: 1);
    await seed(db, episodes: 500); // e0..e499, updated at 0..499
    await small.warm();
    Future<int> episodeCount() async =>
        (await db.select(db.episodeProgress).get()).length;

    await small.saveProgress(
      series(url: 's1', at: 1000),
      episode: ep(url: 's1e1', titleUrl: 's1', at: 1000),
    );
    expect(await episodeCount(), 501, reason: '1 + 500 is not over the bound');

    await small.saveProgress(
      series(url: 's1', at: 1001),
      episode: ep(url: 's1e2', titleUrl: 's1', at: 1001),
    );
    expect(await episodeCount(), 1);
    expect(await small.episode('s1e2'), isNotNull, reason: 'the newest stays');
    expect((await small.recent()).map(urlOf), ['s1']);
    await expectViewMatches(
      small,
      db,
      titleUrls: ['s1'],
      episodeUrls: ['e0', 'e499', 's1e1', 's1e2'],
    );
  });

  test('a save never prunes the rows it wrote, however old its time', () async {
    // A clock running behind stamps the save older than every row, and the
    // save crosses the title trigger (2 + 50). Its own rows stay, and its
    // prune takes the oldest other rows instead, so the bounds still hold.
    final small = HistoryStore(db, maxTitles: 2, maxEpisodes: 2);
    await seed(db, titles: 52, episodes: 10, at: 1000);
    await small.warm();
    final title = series(url: 'late', lastEpisodeUrl: 'late-e1', at: 1);
    final episode = ep(url: 'late-e1', titleUrl: 'late', at: 1);
    await small.saveProgress(title, episode: episode);

    expect(await small.title('late'), title);
    expect(await small.episode('late-e1'), episode);
    expect((await small.recent(limit: 100)).map(urlOf), ['t51', 'late']);
    expect(
      (await db.select(db.episodeProgress).get()).map((r) => r.episodeUrl),
      unorderedEquals(['e9', 'late-e1']),
    );
    await expectViewMatches(
      small,
      db,
      titleUrls: ['late', 't51', 't50'],
      episodeUrls: ['late-e1', 'e9', 'e8'],
    );

    // A prune that no save set off still goes by age alone.
    await small.saveProgress(movie(url: 'newer', at: 2000));
    expect(await small.prune(), 1);
    expect(await small.title('late'), isNull);
  });

  test(
    'recent, watchRecent and peekNewestFirst are newest first, ties by URL',
    () async {
      // Warm first, so the view holds the rows in the order they were saved,
      // not in the database's key order. U+E000 sorts before U+10000 in
      // SQLite's order (UTF-8 bytes) but after it in String.compareTo (UTF-16
      // code units); the view must side with the database.
      await store.warm();
      for (final (url, at) in [
        ('b', 2),
        ('\u{10000}', 2),
        ('a', 2),
        ('d', 1),
        ('c', 3),
        ('\u{E000}', 2),
      ]) {
        await store.saveProgress(movie(url: url, at: at));
      }
      const order = ['c', 'a', 'b', '\u{E000}', '\u{10000}', 'd'];
      expect((await store.recent()).map(urlOf), order);
      expect((await store.watchRecent().first).map(urlOf), order);
      expect(store.peekNewestFirst().map(urlOf), order);
      expect((await store.recent(limit: 2)).map(urlOf), ['c', 'a']);
      expect((await store.watchRecent(limit: 2).first).map(urlOf), ['c', 'a']);
    },
  );

  test('peeks agree with the database and throw before warm', () async {
    final small = HistoryStore(db, maxTitles: 1, maxEpisodes: 1);
    await small.saveProgress(
      series(url: 's1', lastEpisodeUrl: 's1e1', at: 1),
      episode: ep(url: 's1e1', titleUrl: 's1', at: 1),
    );
    expect(small.isWarm, isFalse);
    expect(() => small.peekTitle('s1'), throwsStateError);
    expect(() => small.peekEpisode('s1e1'), throwsStateError);
    expect(small.peekNewestFirst, throwsStateError);

    await small.warm();
    expect(small.isWarm, isTrue);
    const titles = ['s1', 's2', 's3'];
    const episodes = ['s1e1', 's1e2', 's2e1', 's3e1'];
    Future<void> check(String step) => expectViewMatches(
      small,
      db,
      titleUrls: titles,
      episodeUrls: episodes,
      step: step,
    );
    await check('warm');

    final steps = <String, Future<Object?> Function()>{
      'save': () => small.saveProgress(
        series(url: 's2', lastEpisodeUrl: 's2e1', at: 2),
        episode: ep(url: 's2e1', titleUrl: 's2', at: 2),
      ),
      'save over a row': () => small.saveProgress(
        series(url: 's1', lastEpisodeUrl: 's1e2', at: 3),
        episode: ep(url: 's1e2', titleUrl: 's1', at: 3),
      ),
      'save a movie': () => small.saveProgress(movie(url: 's3', at: 4)),
      'touch': () =>
          small.touch('s1', episodeUrl: 's1e1', timestampMs: 5, positionMs: 5),
      'touch a missing title': () =>
          small.touch('s9', episodeUrl: 's2e1', timestampMs: 6, positionMs: 6),
      'remove': () => small.remove('s2'),
      'prune': small.prune,
      'save after prune': () => small.saveProgress(
        series(url: 's3', at: 7),
        episode: ep(url: 's3e1', titleUrl: 's3', at: 7),
      ),
      'clear': small.clear,
    };
    for (final MapEntry(key: step, value: write) in steps.entries) {
      await write();
      await check(step);
    }
  });

  test('every peek before warm throws an error that names the store', () {
    expect(() => store.peekTitle('t'), throwsNotWarm('HistoryStore'));
    expect(() => store.peekEpisode('e'), throwsNotWarm('HistoryStore'));
    expect(store.peekNewestFirst, throwsNotWarm('HistoryStore'));
  });

  test('peekNewestFirst is the same list until a write', () async {
    await store.saveProgress(movie(url: 'm1', at: 1));
    await store.warm();
    final a = store.peekNewestFirst();
    expect(identical(store.peekNewestFirst(), a), isTrue);

    await store.saveProgress(movie(url: 'm2', at: 2));
    final b = store.peekNewestFirst();
    expect(identical(b, a), isFalse);
    expect(b.map(urlOf), ['m2', 'm1']);
    expect(a.map(urlOf), ['m1'], reason: 'a list handed out never changes');
    expect(() => a.add(movie(url: 'x')), throwsUnsupportedError);
  });

  test('a failed warm leaves the view cold, and can be tried again', () async {
    await store.saveProgress(movie(url: 'm1', at: 1));
    await db.customStatement('ALTER TABLE history_entries RENAME TO hidden');
    await expectLater(store.warm(), throwsA(anything));
    expect(store.isWarm, isFalse);
    expect(() => store.peekTitle('m1'), throwsStateError);

    await db.customStatement('ALTER TABLE hidden RENAME TO history_entries');
    await store.warm();
    expect(store.peekTitle('m1'), isNotNull);
  });

  test('warming 10,000 episodes keeps the isolate responsive', () async {
    final file = openFile('warm.db');
    await seed(file, titles: 500, episodes: 10000);

    final gap = await lowestMaxHold(() => HistoryStore(file).warm());
    expect(gap, lessThan(kFrameBudget));

    final warmed = HistoryStore(file);
    await warmed.warm();
    expect(warmed.peekNewestFirst(), hasLength(500));
    expect(warmed.peekEpisode('e0'), isNotNull);
    expect(warmed.peekEpisode('e9999'), isNotNull);
  });

  test('warm reads each table in pages of 500 rows', () async {
    final log = SelectLog();
    final counted = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(counted.close);
    // 1,000 titles: two full pages, then the empty page that ends the loop.
    // 1,200 episodes: two full pages, then the short page that ends it.
    await seed(counted, titles: 1000, episodes: 1200);
    log.statements.clear();

    final paged = HistoryStore(counted);
    await paged.warm();
    expect(
      log.statements.where((s) => s.contains('history_entries')),
      hasLength(3),
    );
    expect(
      log.statements.where((s) => s.contains('episode_progress')),
      hasLength(3),
    );
    expect(log.statements, hasLength(6), reason: log.statements.join('\n'));
    expect(paged.peekNewestFirst(), hasLength(1000));
    expect(paged.peekEpisode('e1199'), isNotNull);
  });

  test('warm reads 999 rows in two queries, so a page is exactly 500', () async {
    final log = SelectLog();
    final counted = AppDatabase(NativeDatabase.memory().interceptWith(log));
    addTearDown(counted.close);
    // The test above, with 1,000 and 1,200 rows, allows any page size from 401
    // to 500. 999 rows take two queries only if a page holds 500 to 999 rows,
    // so the two together leave 500.
    await seed(counted, episodes: 999);
    log.statements.clear();

    final paged = HistoryStore(counted);
    await paged.warm();
    expect(
      log.statements.where((s) => s.contains('episode_progress')),
      hasLength(2),
      reason: log.statements.join('\n'),
    );
    expect(paged.peekEpisode('e0'), isNotNull);
    expect(paged.peekEpisode('e498'), isNotNull);
    expect(paged.peekEpisode('e998'), isNotNull);
  });

  test('a write that lands while warm pages is in the view', () async {
    final file = openFile('race.db');
    // Several pages of each table, so the warm-up takes many turns.
    await seed(file, titles: 1200, episodes: 1500);
    final racing = HistoryStore(file);

    final warming = racing.warm();
    var warmed = false;
    final marked = warming.then((_) => warmed = true);
    // One write per turn of the event loop until the warm-up is done. Their
    // URLs sort before every seeded one, behind pages already read.
    final writes = <Future<void>>[];
    while (!warmed && writes.length < 1000) {
      final url = 'a${writes.length}';
      writes.add(
        racing.saveProgress(
          series(url: url, at: 100000 + writes.length),
          episode: ep(url: '${url}e1', titleUrl: url, at: 100000),
        ),
      );
      await Future<void>.delayed(Duration.zero);
    }
    await marked;
    await Future.wait(writes);

    expect(writes, isNotEmpty);
    for (var i = 0; i < writes.length; i++) {
      expect(racing.peekTitle('a$i'), isNotNull, reason: 'a$i');
      expect(racing.peekEpisode('a${i}e1'), isNotNull, reason: 'a${i}e1');
    }
    await expectViewMatches(racing, file);
  });

  test('a failed write leaves the view as it was', () async {
    final small = HistoryStore(db, maxTitles: 0, maxEpisodes: 0);
    final title = series(url: 's1', lastEpisodeUrl: 's1e1', at: 1);
    final episode = ep(url: 's1e1', titleUrl: 's1', at: 1);
    await small.saveProgress(title, episode: episode);
    await small.warm();
    final newest = small.peekNewestFirst();

    // From here SQLite refuses every write to the episode table. Each write
    // below changes the title row first, so its transaction must roll that
    // back as well.
    for (final op in ['INSERT', 'UPDATE', 'DELETE']) {
      await db.customStatement(
        'CREATE TRIGGER refuse_$op BEFORE $op ON episode_progress '
        "BEGIN SELECT RAISE(ABORT, 'refused'); END",
      );
    }
    final writes = <String, Future<Object?> Function()>{
      'save': () => small.saveProgress(
        series(url: 's1', at: 2),
        episode: ep(url: 's1e1', titleUrl: 's1', at: 2),
      ),
      'touch': () =>
          small.touch('s1', episodeUrl: 's1e1', timestampMs: 3, positionMs: 3),
      'remove': () => small.remove('s1'),
      'prune': small.prune,
      'clear': small.clear,
    };
    for (final MapEntry(key: name, value: write) in writes.entries) {
      await expectLater(write(), throwsA(anything), reason: name);
      expect(await small.title('s1'), title, reason: '$name: database');
      expect(await small.episode('s1e1'), episode, reason: '$name: database');
      expect(small.peekTitle('s1'), title, reason: '$name: view');
      expect(small.peekEpisode('s1e1'), episode, reason: '$name: view');
      expect(identical(small.peekNewestFirst(), newest), isTrue, reason: name);
    }

    // The failures leave the store working.
    for (final op in ['INSERT', 'UPDATE', 'DELETE']) {
      await db.customStatement('DROP TRIGGER refuse_$op');
    }
    await small.touch('s1', episodeUrl: 's1e1', timestampMs: 4, positionMs: 4);
    expect(small.peekEpisode('s1e1')!.updatedAtMs, 4);
  });

  test('the value classes compare by every field and map to v2\'s 21 keys', () {
    expect(full.toV2Map(), {
      'title': 'Show',
      'url': 'https://p.test/show',
      'posterUrl': 'https://p.test/poster.jpg',
      'bannerUrl': 'https://p.test/banner.jpg',
      'description': 'A show',
      'contentType': 'series',
      'provider': 'Provider',
      'tmdbId': 42,
      'imdbId': 'tt0042',
      'source': 'stremio',
      'addonUrl': 'https://addon.test/manifest.json',
      'addonType': 'catalog',
      'position': 60000,
      'duration': 1440000,
      'lastStreamUrl': 'https://p.test/stream.m3u8',
      'lastEpisodeUrl': 'https://p.test/show/e2',
      'season': 1,
      'episode': 2,
      'episodeTitle': 'Two',
      'episodePosterUrl': 'https://p.test/e2.jpg',
      'timestamp': 1700000000000,
    });
    // v2's maps always hold all 21 keys, null or not.
    expect(movie(url: 'm').toV2Map(), hasLength(21));
    expect(fullEpisode.toV2Map(), {
      'title': null,
      'url': 'https://p.test/show',
      'posterUrl': null,
      'bannerUrl': null,
      'description': null,
      'contentType': null,
      'provider': null,
      'tmdbId': null,
      'imdbId': null,
      'source': null,
      'addonUrl': null,
      'addonType': null,
      'position': 60000,
      'duration': 1440000,
      'lastStreamUrl': 'https://p.test/stream.m3u8',
      'lastEpisodeUrl': 'https://p.test/show/e2',
      'season': 1,
      'episode': 2,
      'episodeTitle': 'Two',
      'episodePosterUrl': 'https://p.test/e2.jpg',
      'timestamp': 1700000000000,
    });

    final copy = titleFromV2(full.toV2Map());
    expect(copy, full);
    expect(copy.hashCode, full.hashCode);
    for (final MapEntry(:key, :value) in full.toV2Map().entries) {
      final changed = titleFromV2({...full.toV2Map(), key: other(value)});
      expect(changed, isNot(full), reason: key);
    }

    final episodeCopy = episodeFromV2(fullEpisode.toV2Map());
    expect(episodeCopy, fullEpisode);
    expect(episodeCopy.hashCode, fullEpisode.hashCode);
    for (final MapEntry(:key, :value) in fullEpisode.toV2Map().entries) {
      if (value == null) continue; // a title-only key
      final changed = episodeFromV2({
        ...fullEpisode.toV2Map(),
        key: other(value),
      });
      expect(changed, isNot(fullEpisode), reason: key);
    }
  });

  test(
    'finished gives the newest finished titles alone, and watchIsEmpty whether '
    'there is any title at all',
    () async {
      final db = AppDatabase.memory();
      addTearDown(db.close);
      final store = HistoryStore(db);
      final empty = <bool>[];
      final heard = store.watchIsEmpty().listen(empty.add);
      addTearDown(heard.cancel);
      await pumpEventQueue();
      expect(empty, [true]);

      for (final (at, url) in ['a', 'b', 'c', 'd'].indexed) {
        await store.saveProgress(movie(url: url, at: at, pos: 1, dur: 10));
      }
      await store.finish('a', atMs: 10);
      await store.finish('c', atMs: 11);
      await store.finish('d', atMs: 12);
      await pumpEventQueue();

      expect([
        for (final row in await store.finished(limit: 2)) row.titleUrl,
      ], hasLength(2));
      expect(
        {for (final row in await store.finished(limit: 9)) row.titleUrl},
        {'a', 'c', 'd'},
      );
      expect(empty, [true, false]);

      await store.clear();
      await pumpEventQueue();
      expect(empty, [true, false, true]);
    },
  );

  test('is settled once what was asked for before is written', () async {
    final done = <String>[];
    unawaited(
      store
          .saveProgress(movie(url: 'a', at: 1, pos: 5, dur: 10))
          .then((_) => done.add('written')),
    );
    await store.settled().then((_) => done.add('settled'));
    expect(done, ['written', 'settled']);
    expect((await store.title('a'))?.positionMs, 5);
  });
}
