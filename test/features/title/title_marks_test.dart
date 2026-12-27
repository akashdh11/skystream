// Marks set by hand on a page's episodes, and taking them back (plan 4E, Task
// 4E-2), over a real database: after each change the cards, Play and Home say
// the same.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show DubStatus, Episode, TmdbKind, TmdbTitle, kCompletedFraction;
import 'package:sky_data/sky_data.dart';
import 'package:sky_extensions/sky_extensions.dart' show StremioVideo;
import 'package:sky_test/sky_test.dart' show kFrameBudget, lowestMaxHold;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, SavedOrigin;
import 'package:skystream/features/title/application/title_marks.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

/// Two seasons of three.
final _loaded = loadedTitle(
  episodes: [...episodesOf(3), ...episodesOf(3, season: 2)],
);

/// The time the marks are set at, in milliseconds.
const _now = 50000;

/// A page over the app's own stores.
final class _Page {
  _Page(this.page, this.title, this.db, this.marks, this.history);

  final HeldPage page;
  final LoadedTitle title;
  final AppDatabase db;
  final EpisodeWatchStore marks;
  final HistoryStore history;

  String get url => title.item.url;

  TitleMarks get hand => page.container.read(page.key.marks.notifier);

  /// What there is to take back.
  EpisodesMarked? get last => page.container.read(page.key.marks);

  List<Episode> season(int number) =>
      page.container.read(page.key.seasons)!.here[number]!;

  Episode at(int season, int number) => this.season(season)[number - 1];

  /// Whether the card of [episode] says watched, not watched, or nothing.
  bool? card(Episode episode) =>
      page.container.read(page.key.watch)?.markOf(episode)?.watched;

  /// What Play plays: its season and number, and where it goes on, in percent.
  (int, int, int)? get play => switch (page.plan) {
    PlayThis(:final episode?, :final resume) => (
      episode.season,
      episode.episode,
      ((resume?.fraction ?? 0) * 100).round(),
    ),
    _ => null,
  };

  /// What Home's card offers: the same, or null when the title isn't there.
  Future<(int, int, int)?> home() async {
    await settle();
    final row = (await history.watchRecent().first).singleOrNull;
    return row == null
        ? null
        : (
            row.season!,
            row.episode!,
            row.durationMs == 0
                ? 0
                : (row.positionMs / row.durationMs * 100).round(),
          );
  }

  /// Lets the database's news reach the page.
  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await pumpEventQueue();
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  /// Everything the two stores hold, row by row.
  Future<List<Object>> all() async => [
    ...await db.customSelect('SELECT * FROM history_entries').get(),
    ...await db
        .customSelect('SELECT * FROM episode_progress ORDER BY episode_url')
        .get(),
    ...await db
        .customSelect('SELECT * FROM episode_watch_overrides ORDER BY "key"')
        .get(),
  ].map((row) => row.data.toString()).toList();
}

void main() {
  /// The page of [loaded], with its [row] and [places] in the history, and
  /// what was [watched], and when.
  Future<_Page> open({
    LoadedTitle? loaded,
    HistoryEntry? row,
    List<EpisodeProgressEntry> places = const [],
    Map<Episode, int> watched = const {},
    List<Episode>? firstSeason,
    FakeTitleService? service,
    AppDatabase? on,
  }) async {
    final db = on ?? AppDatabase.memory();
    addTearDown(db.close);
    var stamp = _now;
    final marks = EpisodeWatchStore(
      db,
      clock: () => DateTime.fromMillisecondsSinceEpoch(stamp),
    );
    final history = HistoryStore(db);
    final title = loaded ?? _loaded;
    for (final MapEntry(key: episode, value: at) in watched.entries) {
      stamp = at;
      await marks.putAll({episodeMarkKey(title.item.url, episode): true});
    }
    stamp = _now;
    if (row != null) await history.saveProgress(row);
    for (final place in places) {
      await history.saveProgress(row!, episode: place);
    }
    final page = await openTmdb(
      service ?? FakeTitleService(),
      title,
      firstSeason: firstSeason,
      history: history,
      marks: marks,
    );
    final held = page.container.listen(page.key.marks, (_, _) {});
    addTearDown(held.close);
    final opened = _Page(page, title, db, marks, history);
    await opened.settle();
    return opened;
  }

  final url = _loaded.item.url;
  final [e1, e2, e3, ...] = _loaded.item.episodes!;

  group('marked as watched', () {
    test(
      'the one Home offers: it goes on to the next, at its old time and with '
      'the place that one has',
      () async {
        final page = await open(
          row: rowOf(url, e1, time: 1000),
          places: [leftIn(url, e1, at: 0.4), leftIn(url, e2, at: 0.2)],
        );
        expect(page.play, (1, 1, 40));

        final said = await page.hand.mark([page.at(1, 1)], watched: true);
        expect(
          said,
          isA<EpisodesMarked>().having((it) => it.count, 'count', 1),
        );
        expect(await page.home(), (1, 2, 20));
        expect(page.card(page.at(1, 1)), isTrue);
        expect(page.play, (1, 2, 20));
        final row = (await page.history.title(url))!;
        expect(row.updatedAtMs, 1000, reason: 'Home keeps its order');
        expect(row.lastStreamUrl, isNull, reason: 'that was the other one\'s');
        expect(row.lastEpisodeUrl, e2.url);
        expect(row.title, 'Glass Harbor');
        expect((page.last!.count, page.last!.watched), (1, true));
      },
    );

    test('another one: Home stays', () async {
      final page = await open(row: rowOf(url, e1));
      await page.hand.mark([page.at(1, 2)], watched: true);
      expect(await page.home(), (1, 1, 40));
      expect(page.card(page.at(1, 2)), isTrue);
      expect(page.play, (1, 1, 40));

      // It goes past that one when its turn comes, and into the next season.
      await page.hand.mark([page.at(1, 1)], watched: true);
      expect(await page.home(), (1, 3, 0));
      expect(page.play, (1, 3, 0));
      await page.hand.mark([page.at(1, 3)], watched: true);
      expect(await page.home(), (2, 1, 0));
      expect(page.play, (2, 1, 0));
    });

    test('the last one: the title is finished, and Play starts with what was '
        'left out', () async {
      final last = _loaded.item.episodes!.last;
      final page = await open(row: rowOf(url, last), places: [leftIn(url, e2)]);
      await page.hand.mark([page.at(2, 3)], watched: true);
      expect(await page.home(), isNull);
      expect(await page.history.episodesOf(url), isEmpty);
      expect(
        (await page.history.watchAll(limit: 9).first).single.isFinished,
        isTrue,
      );
      expect(page.play, (1, 1, 0));
    });

    for (final (order, how) in [
      ([1, 2], 'in order'),
      ([2, 1], 'backwards'),
    ]) {
      test('all of it, season by season $how: finished, and Play is at the '
          'first', () async {
        final page = await open(row: rowOf(url, e2));
        for (final number in order) {
          await page.hand.mark(page.season(number), watched: true);
        }
        expect(await page.home(), isNull);
        expect(page.play, (1, 1, 0));
      });
    }

    test('without a history: there is none after it either', () async {
      final page = await open();
      await page.hand.mark([page.at(1, 1)], watched: true);
      expect(await page.home(), isNull);
      expect(await page.history.watchAll(limit: 9).first, isEmpty);
      expect(page.play, (1, 2, 0));
    });

    test('nothing at all writes nothing', () async {
      final page = await open(row: rowOf(url, e1));
      final before = await page.all();
      expect(
        await page.hand.mark(const [], watched: true),
        isA<EpisodesMarked>().having((it) => it.count, 'count', 0),
      );
      expect(await page.all(), before);
      expect(page.last, isNull);
    });
  });

  group('marked as unwatched', () {
    test(
      "a saved Sub leaves the history of the Dub alone, which isn't",
      () async {
        Episode entry(DubStatus dub) => Episode(
          name: 'Part 1',
          url: 'https://site.test/${dub.name}/1',
          season: 1,
          episode: 1,
          dubStatus: dub,
        );
        final sub = entry(DubStatus.subbed), dub = entry(DubStatus.dubbed);
        final item = loadedTitle(episodes: [sub, dub]).item;
        final row = rowOf(item.url, dub);
        final page = await open(
          loaded: LoadedTitle(
            item,
            SavedOrigin(const TmdbTitle(TmdbKind.tv, 1001), episodes: [sub]),
          ),
          row: row,
        );
        await page.hand.mark([page.at(1, 1)], watched: false);
        await page.settle();
        expect(await page.history.title(item.url), row);
      },
    );
    test('forgets where they were left: the card and Play both start '
        'anew', () async {
      final page = await open(
        row: rowOf(url, e2, time: 1000),
        places: [
          leftIn(url, e1),
          leftIn(url, e2, at: 0.4),
          leftIn(url, e3, at: 0.3),
        ],
      );
      await page.hand.mark([page.at(1, 1), page.at(1, 2)], watched: false);
      expect(await page.home(), (1, 2, 0));
      expect(page.play, (1, 2, 0));
      expect(page.card(page.at(1, 1)), isFalse);
      final row = (await page.history.title(url))!;
      expect(
        (row.positionMs, row.durationMs, row.updatedAtMs),
        (0, 0, 1000),
        reason: 'with a length a tracker\'s place in it would come back',
      );
      expect(
        [for (final it in await page.history.episodesOf(url)) it.episodeUrl],
        [e3.url],
      );
    });

    test('another one: Home stays where it is', () async {
      final page = await open(
        row: rowOf(url, e2),
        places: [leftIn(url, e1), leftIn(url, e2, at: 0.4)],
      );
      await page.hand.mark([page.at(1, 1)], watched: false);
      expect(await page.home(), (1, 2, 40));
      expect(page.play, (1, 2, 40));
      expect(await page.history.episode(e1.url), isNull);
    });

    test('wins over a mark v2 set by an entry\'s place, which stays', () async {
      final entries = [
        for (final (i, name) in ['First', 'Second'].indexed)
          Episode(
            name: name,
            url: 'https://site.test/$name',
            season: 1,
            episode: i + 1,
            numberIsPlace: true,
            v2Number: i + 1,
          ),
      ];
      final loaded = loadedTitle(episodes: entries);
      final byPlace = episodeMarkKeyByPlace(loaded.item.url, entries.first)!;
      final page = await open(loaded: loaded);
      await page.marks.putAll({byPlace: true});
      await page.settle();
      expect(page.card(page.at(1, 1)), isTrue);
      await page.hand.mark([page.at(1, 1)], watched: false);
      await page.settle();
      expect(page.card(page.at(1, 1)), isFalse);
      expect(await page.marks.get(byPlace), isTrue);
    });
  });

  group('a season that isn\'t here', () {
    final series = tmdbSeries();
    List<Episode> its(int season) => tmdbEpisodesAt(1001, season, 2);

    /// The page of a TMDB series left in the last episode of its first season,
    /// which has just been marked as watched.
    Future<(_Page, FakeTitleService)> marked() async {
      final service = FakeTitleService();
      final page = await open(
        loaded: series,
        service: service,
        firstSeason: its(1),
        row: rowOf(series.item.url, its(1).last, time: 1000),
      );
      final said = await page.hand.mark([page.at(1, 2)], watched: true);
      expect(said, isA<EpisodesMarked>(), reason: 'nobody waits for it');
      expect(await page.home(), (1, 2, 40), reason: 'until it is here');
      return (page, service);
    }

    List<FakeEpisodesLoad> asksOf(FakeTitleService service, int season) => [
      for (final ask in service.episodeLoads)
        if (ask.season == season && !ask.answered && !ask.scope.isCancelled)
          ask,
    ];

    test('is asked for, and Home goes on when it comes; one undo takes back '
        'both', () async {
      final (page, service) = await marked();
      for (final ask in asksOf(service, 2)) {
        ask.answer(its(2));
      }
      await page.settle();
      expect(await page.home(), (2, 1, 0));
      expect(page.play, (2, 1, 0));

      expect(await page.hand.undo(), MarksUndo.done);
      expect(await page.home(), (1, 2, 40));
      expect(page.play, (1, 2, 40));
    });

    test('comes when the page has closed: Home goes on all the same', () async {
      final (page, service) = await marked();
      page.page.close();
      await page.settle();
      asksOf(service, 2).single.answer(its(2));
      expect(await page.home(), (2, 1, 0));
    });

    test('comes when the change was taken back: nothing is written', () async {
      final (page, service) = await marked();
      final asks = asksOf(service, 2);
      expect(await page.hand.undo(), MarksUndo.done);
      final before = await page.all();
      for (final ask in asks) {
        if (!ask.answered) ask.answer(its(2));
      }
      await page.settle();
      expect(await page.all(), before);
    });

    test('comes when the player has saved something: that stays', () async {
      final (page, service) = await marked();
      final played = rowOf(series.item.url, its(1).first, time: 60000);
      await page.history.saveProgress(played);
      for (final ask in asksOf(service, 2)) {
        ask.answer(its(2));
      }
      await page.settle();
      expect(await page.history.title(series.item.url), played);
    });

    test('doesn\'t come: Home stays', () async {
      final (page, service) = await marked();
      for (final ask in asksOf(service, 2)) {
        ask.fail(const TmdbOffline());
      }
      expect(await page.home(), (1, 2, 40));
      expect(page.card(page.at(1, 2)), isTrue);
      expect(page.last, isNotNull);
    });
  });

  group('up to here', () {
    test('marks it and all before it, from the first season on', () async {
      final page = await open(row: rowOf(url, e1));
      final said = await page.hand.markUpTo(page.at(2, 2));
      expect(said, isA<EpisodesMarked>().having((it) => it.count, 'count', 5));
      expect(await page.home(), (2, 3, 0));
      expect(page.play, (2, 3, 0));
      expect(page.card(page.at(1, 1)), isTrue);
      expect(page.card(page.at(2, 3)), isNull);
    });

    test('takes the dubs alone, and in a season that has none what it '
        'shows', () async {
      Episode of(int season, int n, DubStatus dub) => Episode(
        name: 'Episode $n',
        url: 'https://site.test/$season/$n/${dub.name}',
        season: season,
        episode: n,
        dubStatus: dub,
      );
      final page = await open(
        loaded: loadedTitle(
          episodes: [
            of(1, 1, DubStatus.none),
            for (final dub in [DubStatus.subbed, DubStatus.dubbed])
              for (var n = 1; n <= 3; n++) of(2, n, dub),
          ],
        ),
      );
      List<Episode> all(DubStatus dub) => [
        for (final one in page.season(2))
          if (one.dubStatus == dub) one,
      ];
      await page.hand.markUpTo(all(DubStatus.dubbed)[1]);
      await page.settle();
      expect(page.card(page.at(1, 1)), isTrue);
      expect(all(DubStatus.dubbed).map(page.card), [true, true, null]);
      expect(all(DubStatus.subbed).map(page.card), [null, null, null]);
    });

    test('leaves the Specials out, and of a Special takes those before '
        'it', () async {
      StremioVideo video(int season, int n) => StremioVideo(
        id: 'tt1:$season:$n',
        title: 'Episode $n',
        season: season,
        episode: n,
      );
      final loaded = stremioLoaded(
        type: 'series',
        videos: [
          for (final season in [0, 1])
            for (var n = 1; n <= 3; n++) video(season, n),
        ],
      );
      final page = await open(loaded: loaded);
      await page.hand.markUpTo(page.at(1, 2));
      await page.settle();
      expect(
        [for (final one in page.season(0)) page.card(one)],
        [
          null, null, null, //
        ],
      );
      expect(page.card(page.at(1, 1)), isTrue);

      await page.hand.markUpTo(page.at(0, 2));
      await page.settle();
      expect(
        [for (final one in page.season(0)) page.card(one)],
        [
          true, true, null, //
        ],
      );
      expect(page.card(page.at(1, 3)), isNull);
    });

    test('is offered while one before it isn\'t watched', () async {
      final page = await open(watched: {e1: 1});
      expect(page.hand.hasUnwatchedBefore(page.at(1, 1)), isFalse);
      expect(page.hand.hasUnwatchedBefore(page.at(1, 2)), isFalse);
      expect(page.hand.hasUnwatchedBefore(page.at(1, 3)), isTrue);
      expect(page.hand.hasUnwatchedBefore(page.at(2, 1)), isTrue);
      await page.hand.markUpTo(page.at(2, 1));
      await page.settle();
      expect(page.hand.hasUnwatchedBefore(page.at(2, 1)), isFalse);
      expect(page.hand.hasUnwatchedBefore(page.at(2, 2)), isFalse);
    });

    group('with seasons that aren\'t here', () {
      final series = tmdbSeries(seasons: const [1, 2, 3]);
      List<Episode> its(int season) => tmdbEpisodesAt(1001, season, 2);

      Future<(_Page, FakeTitleService)> opened() async {
        final service = FakeTitleService();
        final page = await open(
          loaded: series,
          service: service,
          firstSeason: its(3),
          row: rowOf(series.item.url, its(3).first),
        );
        return (page, service);
      }

      test('asks for them one after the other, and marks when all are '
          'here', () async {
        final (page, service) = await opened();
        final before = await page.all();
        expect(
          page.hand.hasUnwatchedBefore(page.at(3, 1)),
          isTrue,
          reason: 'nobody knows, so it is offered',
        );
        final told = <int>[];
        final said = page.hand.markUpTo(page.at(3, 1), onAsk: told.add);
        await page.settle();
        expect([for (final ask in service.episodeLoads) ask.season], [3, 1]);
        service.episodeLoads.last.answer(its(1));
        await page.settle();
        expect([for (final ask in service.episodeLoads) ask.season], [3, 1, 2]);
        expect(await page.all(), before, reason: 'not before all are here');
        service.episodeLoads.last.answer(its(2));
        expect(
          await said,
          isA<EpisodesMarked>().having((it) => it.count, 'count', 5),
        );
        expect(await page.home(), (3, 2, 0));
        expect(told, [1, 2]);
      });

      test('marks nothing when one doesn\'t come, and names it', () async {
        final (page, service) = await opened();
        final before = await page.all();
        final said = page.hand.markUpTo(page.at(3, 2));
        await page.settle();
        service.episodeLoads.last.answer(its(1));
        await page.settle();
        service.episodeLoads.last.fail(const TmdbOffline());
        expect(
          await said,
          isA<MarkSeasonMissing>().having((it) => it.season, 'season', 2),
        );
        expect(await page.all(), before);
        expect(page.last, isNull);

        // Pressed again it asks again, for that one alone.
        final again = page.hand.markUpTo(page.at(3, 2));
        await page.settle();
        expect(
          [for (final ask in service.episodeLoads) ask.season],
          [
            3, 1, 2, 2, //
          ],
        );
        service.episodeLoads.last.answer(its(2));
        expect(await again, isA<EpisodesMarked>());
      });
    });
  });

  group('taken back', () {
    test('every row is what it was, times and all', () async {
      final page = await open(
        row: rowOf(url, e2, time: 1000),
        places: [leftIn(url, e1, time: 900), leftIn(url, e2, at: 0.4)],
        watched: {e1: 700},
      );
      final before = await page.all();
      for (final (episodes, watched) in [
        ([page.at(1, 2)], true),
        ([page.at(1, 1), page.at(1, 2)], false),
        (_loaded.item.episodes!, true),
      ]) {
        await page.hand.mark(episodes, watched: watched);
        expect(page.last!.count, episodes.length);
        expect(page.last!.watched, watched);
        expect(await page.all(), isNot(before));
        expect(await page.hand.undo(), MarksUndo.done);
        expect(await page.all(), before);
        expect(page.last, isNull);
        expect(await page.home(), (1, 2, 40));
        expect(page.play, (1, 2, 40));
      }
      expect(
        await page.hand.undo(),
        MarksUndo.nothing,
        reason: 'there is nothing left',
      );
      expect(await page.all(), before);
    });

    test('only the last of two', () async {
      final page = await open(row: rowOf(url, e1));
      await page.hand.mark([page.at(1, 1)], watched: true);
      final between = await page.all();
      await page.hand.mark([page.at(1, 2)], watched: true);
      expect(await page.home(), (1, 3, 0));
      expect(await page.hand.undo(), MarksUndo.done);
      expect(await page.all(), between);
      expect(await page.hand.undo(), MarksUndo.nothing);
      expect(await page.home(), (1, 2, 0));
    });

    test('only the one that is meant, where one is named', () async {
      final page = await open();
      final first = await page.hand.mark([page.at(1, 1)], watched: true);
      final second = await page.hand.mark([page.at(1, 2)], watched: true);
      expect(
        await page.hand.undo(of: first as EpisodesMarked),
        MarksUndo.nothing,
      );
      expect(page.last, same(second));
      expect(
        await page.hand.undo(of: second as EpisodesMarked),
        MarksUndo.done,
      );
      await page.settle();
      expect(page.card(page.at(1, 1)), isTrue);
      expect(page.card(page.at(1, 2)), isNull);
    });

    test('after the page has closed', () async {
      final page = await open(row: rowOf(url, e1), places: [leftIn(url, e1)]);
      final before = await page.all();
      final hand = page.hand;
      final marking = hand.mark(page.season(1), watched: true);
      page.page.close();
      page.page.container.dispose();
      expect(await marking, isA<EpisodesMarked>());
      expect(await page.all(), isNot(before));
      expect(await hand.undo(), MarksUndo.done);
      expect(await page.all(), before);
    });

    test('leaves what the player has saved since', () async {
      final page = await open(
        row: rowOf(url, e1),
        places: [leftIn(url, e1, at: 0.4), leftIn(url, e2, at: 0.2)],
      );
      await page.hand.mark([page.at(1, 1), page.at(1, 2)], watched: false);
      final played = rowOf(url, e2, at: 0.7, time: 60000);
      await page.history.saveProgress(
        played,
        episode: leftIn(url, e2, at: 0.7, time: 60000),
      );
      expect(await page.hand.undo(), MarksUndo.done);
      expect(await page.home(), (1, 2, 70));
      expect(page.card(page.at(1, 1)), isNull);
      expect((await page.history.episode(e2.url))!.updatedAtMs, 60000);
      expect(await page.history.episode(e1.url), isNotNull);
    });
  });

  test('two presses at once: the second goes by what the first has '
      'written', () async {
    final page = await open(row: rowOf(url, e1));
    final first = page.hand.mark([page.at(1, 1)], watched: true);
    final second = page.hand.mark([page.at(1, 2)], watched: true);
    await Future.wait([first, second]);
    expect(await page.home(), (1, 3, 0));
  });

  test('a history that can\'t be written: nothing is marked, and nothing is '
      'told', () async {
    final page = await open(row: rowOf(url, e1), watched: {e1: 700});
    final before = await page.all();
    await page.db.customStatement(
      'CREATE TRIGGER refuse BEFORE UPDATE ON history_entries '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    expect(
      await page.hand.mark(page.season(1), watched: true),
      isA<MarksNotSaved>(),
    );
    expect(await page.all(), before);
    expect(page.last, isNull);
    expect(await page.hand.undo(), MarksUndo.nothing);

    await page.db.customStatement('DROP TRIGGER refuse');
    await page.hand.mark(page.season(1), watched: true);
    expect(await page.home(), (2, 1, 0));
  });

  test('1,200 episodes, and back: no task holds up a frame', () async {
    final folder = Directory.systemTemp.createTempSync('title_marks_');
    addTearDown(() => folder.deleteSync(recursive: true));
    final long = loadedTitle(episodes: episodesOf(1200));
    final all = long.item.episodes!;
    final page = await open(
      loaded: long,
      on: AppDatabase.open(File('${folder.path}/marks.db')),
      row: rowOf(long.item.url, all[599]),
      places: [
        for (var i = 0; i < 600; i += 50)
          leftIn(long.item.url, all[i], at: kCompletedFraction),
      ],
    );
    final before = await page.all();
    final hold = await lowestMaxHold(() async {
      final said = await page.hand.mark(page.season(1), watched: true);
      expect((said as EpisodesMarked).count, 1200);
      expect(await page.hand.undo(), MarksUndo.done);
    });
    expect(hold, lessThan(kFrameBudget));
    expect(await page.all(), before);
  }, timeout: const Timeout(Duration(seconds: 60)));
}
