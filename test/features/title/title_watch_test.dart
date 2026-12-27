// What was watched of a page's title, as the stores say it (plan 4B, Task
// 4B-2): it waits for none that fails, says nothing twice, rests while the page
// is covered, and ends with it.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart' show debugPrintSynchronously;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DubStatus, Episode;
import 'package:sky_data/sky_data.dart'
    show
        EpisodeMark,
        TmdbEpisode,
        TmdbSeasonDetails,
        episodeMarkKey,
        episodeMarkKeyByPlace;
import 'package:sky_extensions/sky_extensions.dart' show StremioVideo;
import 'package:sky_test/sky_test.dart' show threadTime;
import 'package:skystream/common/extensions/metadata_titles.dart'
    show tmdbEpisodesOf;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/title/application/title_seasons.dart';
import 'package:skystream/features/title/application/title_watch.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

final _loaded = loadedTitle(
  episodes: [...episodesOf(3), ...episodesOf(3, season: 2)],
);
final _url = _loaded.item.url;

/// Waits for [isSo], ten seconds at most.
Future<void> _until(bool Function() isSo) async {
  for (var turn = 0; !isSo() && turn < 2000; turn++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(isSo(), isTrue);
}

void main() {
  TitleWatchState? watchOf(HeldPage page) =>
      page.container.read(titleWatchProvider(page.key.target, 'the route'));

  test('it has the title\'s row, each place and each mark', () async {
    final [first, second, ...] = _loaded.item.episodes!;
    final row = rowOf(_url, second);
    final place = leftIn(_url, first);
    final history = FakeHistory(row: row, places: [place]);
    final page = await openTmdb(
      FakeTitleService(),
      _loaded,
      history: history,
      marks: FakeMarks({
        episodeMarkKey(_url, first): (watched: true, atMs: 7),
        episodeMarkKey('https://site.test/other', second): (
          watched: true,
          atMs: 8,
        ),
      }),
    );
    final watched = watchOf(page)!;
    expect(watched.last, row);
    expect(watched.places, {first.url: place});
    expect(watched.markOf(first), (watched: true, atMs: 7));
    expect(watched.markOf(second), isNull, reason: 'another title\'s');
    expect(history.asked, [_url]);
    expect('$watched', isNot(contains('site.test')));
  });

  // `Episode ==` takes no notice of the dub; the marks' key does.
  test('a sub and a dub of one episode have a mark each', () async {
    Episode entry(DubStatus dub) => Episode(
      name: 'Episode 1',
      url: 'https://site.test/e1',
      season: 1,
      episode: 1,
      dubStatus: dub,
    );
    final sub = entry(DubStatus.subbed);
    final dub = entry(DubStatus.dubbed);
    final loaded = loadedTitle(episodes: [sub, dub, ...episodesOf(3).skip(1)]);
    final page = await openTmdb(
      FakeTitleService(),
      loaded,
      marks: FakeMarks({episodeMarkKey(_url, dub): (watched: true, atMs: 7)}),
    );
    // The page shows one kind at a time.
    final itsSub = page.shelf!.episodes.first;
    page.seasons.selectKind(DubStatus.dubbed);
    final itsDub = page.shelf!.episodes.first;
    expect(
      [itsSub.dubStatus, itsDub.dubStatus],
      [sub.dubStatus, dub.dubStatus],
    );
    expect(watchOf(page)!.markOf(itsSub), isNull);
    expect(watchOf(page)!.markOf(itsDub), isNotNull);
  });

  test('a mark that v2 set by an entry\'s place counts until it has its own, '
      'and not where a numbered entry has that number', () async {
    Episode entry(int number, String name, {bool isPlace = false, int? inV2}) =>
        Episode(
          name: name,
          url: 'https://site.test/$name',
          season: 1,
          episode: number,
          numberIsPlace: isPlace,
          v2Number: inV2,
        );
    final one = entry(1, 'one', isPlace: true, inV2: 1);
    // v2 counted the dubs in between through.
    final two = entry(2, 'two', isPlace: true, inV2: 4);
    // A special in third place, and the real third episode.
    final special = entry(3, 'special', isPlace: true);
    final three = entry(3, 'three');
    const seen = (watched: true, atMs: 7);
    final page = await openTmdb(
      FakeTitleService(),
      loadedTitle(episodes: [one, two, special, three]),
      marks: FakeMarks({
        episodeMarkKeyByPlace(_url, one)!: seen,
        episodeMarkKeyByPlace(_url, two)!: seen,
        episodeMarkKey(_url, two): (watched: false, atMs: 9),
        episodeMarkKey(_url, three): seen,
      }),
    );
    final watched = watchOf(page)!;
    expect(watched.markOf(one), seen);
    expect(watched.markOf(two), (watched: false, atMs: 9));
    expect(watched.markOf(three), seen);
    expect(watched.markOf(special), isNull);
  });

  test('a store that fails knows nothing: the title plays all the same, the '
      'store is not asked without end, and the log has no address', () async {
    final logged = <String>[];
    final listening = talker.stream.listen(
      (said) => logged.add(said.generateTextMessage()),
    );
    addTearDown(listening.cancel);
    final second = _loaded.item.episodes![1];
    var before = 0;
    for (final broken in ['row', 'places', 'marks']) {
      final history = FakeHistory(row: rowOf(_url, second));
      final marks = FakeMarks();
      final Said<Object?> said = switch (broken) {
        'row' => history.row,
        'places' => history.places,
        _ => marks.said,
      };
      said.fail(FormatException('of $_url'));
      final page = await openTmdb(
        FakeTitleService(),
        _loaded,
        history: history,
        marks: marks,
      );
      final plan = page.plan! as PlayThis;
      expect(
        plan.episode,
        broken == 'row' ? _loaded.item.episodes!.first : second,
        reason: broken,
      );
      expect(page.shelf, isNotNull, reason: broken);
      // Asked again each time another store has answered, and then no more.
      final asked = said.asked;
      expect(asked, inInclusiveRange(1, 8), reason: broken);
      await pumpEventQueue(times: 100);
      expect(said.asked, asked, reason: broken);
      page.container.dispose();
      final failures = logged.where((said) => said.contains('did not come'));
      // One line, however often it was asked. Each season has marks of its own.
      expect(
        failures.length - before,
        broken == 'marks' ? 2 : 1,
        reason: broken,
      );
      before = failures.length;
    }
    expect(logged.join(), contains('Title page: '));
    expect(logged.join(), isNot(contains('site.test')));
  });

  test('a store that fails later takes nothing back', () async {
    final second = _loaded.item.episodes![1];
    final history = FakeHistory(row: rowOf(_url, second));
    final page = await openTmdb(FakeTitleService(), _loaded, history: history);
    expect((page.plan! as PlayThis).episode, second);
    history.row.fail();
    history.places.fail();
    await pumpEventQueue();
    expect((page.plan! as PlayThis).episode, second);
    expect(page.shelfStates, hasLength(2), reason: 'none, then the first');
  });

  test('a place written as the title plays moves what shows it, and not the '
      'seasons; the same again moves nothing', () async {
    final history = FakeHistory();
    final page = await openTmdb(FakeTitleService(), _loaded, history: history);
    final heard = <TitleWatchState?>[];
    page.container.listen(
      titleWatchProvider(page.key.target, 'the route'),
      (_, next) => heard.add(next),
    );
    final first = _loaded.item.episodes!.first;
    history.places.say([leftIn(_url, first, at: 0.2)]);
    await pumpEventQueue();
    expect(heard, hasLength(1));
    history.places.say([leftIn(_url, first, at: 0.2)]);
    history.row.say(null);
    await pumpEventQueue();
    expect(heard, hasLength(1));
    expect(page.shelfStates, hasLength(2), reason: 'none, then the first');
  });

  test('covered by another page it rests, and has the latest once that has '
      'gone', () async {
    final history = FakeHistory();
    final marks = FakeMarks();
    final page = await openTmdb(
      FakeTitleService(),
      _loaded,
      history: history,
      marks: marks,
    );
    expect(history.row.awake, 1);
    expect(history.places.awake, 1);
    expect(marks.said.awake, 2, reason: 'one for each season');
    page.cover();
    // A short rest is none: a page that is built again has one too.
    await pumpEventQueue();
    expect(history.row.awake, 1);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(history.row.awake, 0);
    expect(history.places.awake, 0);
    expect(marks.said.awake, 0);
    expect(marks.said.listeners, 2, reason: 'they rest, and aren\'t gone');

    final second = _loaded.item.episodes![1];
    history.row.say(rowOf(_url, second));
    await pumpEventQueue();
    expect((page.plan! as PlayThis).resume, isNull);
    page.uncover();
    await pumpEventQueue();
    expect((page.plan! as PlayThis).episode, second);
    expect((page.plan! as PlayThis).resume, isNotNull);
    expect(marks.asked, [3, 3], reason: 'the keys were made once');
  });

  test('a page that goes listens to no store any more', () async {
    final history = FakeHistory();
    final marks = FakeMarks();
    final page = await openTmdb(
      FakeTitleService(),
      _loaded,
      history: history,
      marks: marks,
    );
    page.close();
    await pumpEventQueue();
    expect(history.row.listeners, 0);
    expect(history.places.listeners, 0);
    expect(marks.said.listeners, 0);
  });

  test('two pages of one title share the title\'s own rows', () async {
    final history = FakeHistory();
    final page = await openTmdb(FakeTitleService(), _loaded, history: history);
    page.container.listen(titleRowProvider(_url), (_, _) {});
    await pumpEventQueue();
    expect(history.asked, [_url]);
  });

  test('a season that lands keeps what Play plays until its marks are '
      'known', () async {
    final service = FakeTitleService();
    final series = tmdbSeries();
    final marks = FakeMarks();
    final page = await openTmdb(
      service,
      series,
      firstSeason: tmdbEpisodesAt(1001, 1, 3),
      marks: marks,
    );
    final plan = page.plan;
    marks.said.hold();
    page.seasons.selectSeason(2);
    service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 2, 3));
    await pumpEventQueue();
    expect(page.shelf!.episodes, hasLength(3), reason: 'its rows show');
    expect(page.plan, plan);
    expect(watchOf(page)!.marks.keys, [1]);
    marks.said.letGo();
    await pumpEventQueue();
    expect(watchOf(page)!.marks.keys, unorderedEquals([1, 2]));
    expect(page.plan, plan);
  });

  test('the keys of a long season are made once, a few milliseconds a '
      'turn', () async {
    // A clock on which every look at it takes a millisecond.
    var ms = 0;
    var turns = 0;
    final marks = FakeMarks();
    await withClock(
      Clock(() => DateTime.fromMillisecondsSinceEpoch(ms++)),
      () => runZoned(
        () => openTmdb(
          FakeTitleService(),
          loadedTitle(episodes: episodesOf(1200)),
          marks: marks,
        ).then((page) => Future<void>.delayed(const Duration(seconds: 1))),
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, run) {
            if (duration == Duration.zero) turns++;
            return parent.createTimer(zone, duration, run);
          },
        ),
      ),
    );
    expect(marks.asked, [1200]);
    expect(turns, greaterThan(1200 ~/ 5));
  });

  // v2 read the videos of such a show as season 0, and kept their marks so.
  group(
    "the old mark of a Stremio show's episode whose video names no season",
    () {
      StremioVideo video(int? season, int episode) => StremioVideo(
        id: 'tt1:$episode:$season',
        title: 'Video $episode',
        season: season,
        episode: episode,
      );
      LoadedTitle show(List<StremioVideo> videos) =>
          stremioLoaded(type: 'series', videos: videos);
      String oldKey(LoadedTitle title, int episode) => episodeMarkKey(
        title.item.url,
        Episode(name: '', url: '', episode: episode),
      );
      Future<List<bool?>> marksOf(
        LoadedTitle title,
        Map<String, EpisodeMark> marks,
      ) async {
        final page = await openTmdb(
          FakeTitleService(),
          title,
          marks: FakeMarks(marks),
        );
        return [
          for (final episode in title.item.episodes!)
            watchOf(page)!.markOf(episode)?.watched,
        ];
      }

      test('counts, and Play goes on after it', () async {
        final title = show([video(null, 1), video(null, 2)]);
        final marks = {oldKey(title, 1): (watched: true, atMs: 5)};
        expect(await marksOf(title, marks), [true, null]);
        final page = await openTmdb(
          FakeTitleService(),
          title,
          marks: FakeMarks(marks),
        );
        expect(page.plan, PlayThis(title.item.episodes!.last));
      });

      test('until the episode has one of its own', () async {
        final title = show([video(null, 1), video(null, 2)]);
        expect(
          await marksOf(title, {
            oldKey(title, 1): (watched: true, atMs: 5),
            episodeMarkKey(title.item.url, title.item.episodes!.first): (
              watched: false,
              atMs: 1,
            ),
          }),
          [false, null],
        );
      });

      test("is a Special's in a show that has those", () async {
        final title = show([video(0, 1), video(1, 1), video(1, 2)]);
        expect(
          await marksOf(title, {oldKey(title, 1): (watched: true, atMs: 5)}),
          [true, null, null],
        );
      });

      // The address is the show's, whichever add-on describes it.
      test("is a Special's when another add-on lists season 1 alone", () async {
        final title = show([video(1, 1), video(1, 2)]);
        final marks = {oldKey(title, 1): (watched: true, atMs: 5)};
        expect(await marksOf(title, marks), [null, null]);
        final page = await openTmdb(
          FakeTitleService(),
          title,
          marks: FakeMarks(marks),
        );
        expect(page.plan, PlayThis(title.item.episodes!.first));
      });

      test("and no other title's", () async {
        final title = loadedTitle(episodes: episodesOf(2));
        expect(
          await marksOf(title, {oldKey(title, 1): (watched: true, atMs: 5)}),
          [null, null],
        );
      });
    },
  );

  // Plan 4D, 4D-R3: which season Play goes on in is known without asking for
  // any.
  group("the marks of a TMDB series' seasons that aren't here", () {
    LoadedTitle series(List<(int, int?)> counts) {
      final bare = tmdbSeries(
        seasons: [for (final (season, _) in counts) season],
      );
      return LoadedTitle(
        bare.item,
        bare.origin,
        facts: TitleFacts(
          source: const TmdbSource(),
          seasons: [
            for (final (season, count) in counts)
              SeasonFacts(season, episodeCount: count),
          ],
        ),
      );
    }

    test('are found by the keys its episodes will have', () async {
      // As the service makes them, from 1 and straight through.
      List<Episode> of(int season, List<int> numbers) => tmdbEpisodesOf(
        TmdbSeasonDetails(
          tvId: 1001,
          number: season,
          episodes: [
            for (final number in numbers)
              TmdbEpisode(season: season, number: number, name: 'Any'),
          ],
        ),
      );
      final [_, second] = of(1, [1, 2]);
      final [third] = of(2, [3]);
      final [first, _] = of(3, [1, 2]);
      final [special] = of(0, [1]);
      final title = series([(1, 2), (2, 2), (3, 2), (4, null), (0, 1)]);
      final page = await openTmdb(
        FakeTitleService(),
        title,
        marks: FakeMarks({
          for (final (at, episode) in [second, third, first, special].indexed)
            episodeMarkKey(title.item.url, episode): (
              watched: true,
              atMs: at + 1,
            ),
        }),
      );
      final watched = watchOf(page)!;
      expect(watched.elsewhere!.watchedIn(1), 1);
      expect(watched.elsewhere!.watchedIn(2), 2);
      expect(watched.elsewhere!.watchedIn(3), 3);
      expect(watched.elsewhere!.watchedIn(4), isNull);
      expect(watched.elsewhere!.watchedIn(0), isNull, reason: 'never Play\'s');
      expect(watched.markOf(third), (watched: true, atMs: 2));
    });

    test('and one that says not watched is none', () async {
      final title = series([(1, 2), (2, 2)]);
      final page = await openTmdb(
        FakeTitleService(),
        title,
        marks: FakeMarks({
          episodeMarkKey(title.item.url, tmdbEpisodesAt(1001, 2, 1).single): (
            watched: false,
            atMs: 9,
          ),
        }),
      );
      expect(watchOf(page)!.elsewhere!.watchedIn(2), isNull);
    });

    test('forty seasons and 1,200 marks: the keys take turns of a few '
        'milliseconds, and are asked for once', () async {
      // A clock on which every look at it takes a millisecond.
      var ms = DateTime(2026, 12, 23).millisecondsSinceEpoch;
      final title = series([for (var s = 1; s <= 40; s++) (s, 30)]);
      final all = [
        for (var s = 1; s <= 40; s++) ...tmdbEpisodesAt(1001, s, 30),
      ];
      final marks = FakeMarks({
        for (final (at, episode) in all.indexed)
          episodeMarkKey(title.item.url, episode): (
            watched: true,
            atMs: at + 1,
          ),
      });
      final service = FakeTitleService();
      var turns = 0;
      final watch = Stopwatch()..start();
      final page = await runZoned(
        () => withClock(
          Clock(() => DateTime.fromMillisecondsSinceEpoch(ms++)),
          () => openTmdb(service, title, marks: marks),
        ),
        zoneSpecification: ZoneSpecification(
          createTimer: (self, parent, zone, duration, run) {
            if (duration == Duration.zero) turns++;
            return parent.createTimer(zone, duration, run);
          },
        ),
      );
      await _until(() => watchOf(page) != null);
      expect(turns, greaterThan(1200 ~/ 5));
      debugPrintSynchronously(
        'forty seasons: known after ${watch.elapsedMilliseconds} ms, '
        '$turns turns',
      );
      expect(marks.asked, [30 + 39 * 60], reason: 'from 1, and straight on');
      await _until(() => service.episodeLoads.any((ask) => ask.season == 40));
      expect(service.episodeLoads.map((ask) => ask.season), [1, 40]);
      service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 40, 31));
      await _until(() => page.plan is PlayThis);
      expect((page.plan! as PlayThis).episode!.episode, 31);

      final watched = watchOf(page)!;
      final seasons = [
        for (var s = 1; s <= 40; s++)
          (number: s, episodes: s == 40 ? tmdbEpisodesAt(1001, 40, 31) : null),
      ];
      PlayPlan plan() => seriesPlan(
        seasons: seasons,
        now: DateTime(2026, 12, 23),
        markOf: watched.markOf,
        watchedIn: watched.elsewhere!.watchedIn,
      );
      plan();
      final took = threadTime(() {
        for (var i = 0; i < 100; i++) {
          plan();
        }
      });
      debugPrintSynchronously('one plan: ${took.inMicroseconds / 100} us');
      expect(took, lessThan(const Duration(milliseconds: 500)));
    });
  });

  test('a season of 0 is shown as the first, and as the Specials where the '
      'title has those', () {
    Episode of(int season) => Episode(name: '', url: '', season: season);
    List<int> shownIn(List<int> seasons) => [
      for (final season in [-1, 0, 1, 2]) seasonNumberIn(seasons, of(season)),
    ];
    expect(shownIn(const [1, 2]), [1, 1, 1, 2]);
    expect(shownIn(const [1, 2, 0]), [0, 0, 1, 2]);
  });
}
