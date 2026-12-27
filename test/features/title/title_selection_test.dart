// The episodes a person has ticked on a page (plan 4E, Task 4E-4; 4E-R3, 4E-R4):
// which are, what "Select all" and Shift take, and when it ends. What the page
// shows of it is title_select_test.dart's.
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DubStatus, Episode;
import 'package:sky_data/sky_data.dart' show TmdbOffline;
import 'package:sky_test/sky_test.dart' show kFrameBudget, lowestMaxHold;
import 'package:skystream/common/extensions/title_facts.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/application/title_selection.dart';

import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

/// Two seasons of three.
final _two = loadedTitle(
  episodes: [...episodesOf(3), ...episodesOf(3, season: 2)],
);

/// A season of [count], each there as a Sub and as a Dub.
LoadedTitle _dubbed(int count) => loadedTitle(
  episodes: [
    for (final kind in const [DubStatus.subbed, DubStatus.dubbed])
      for (var n = 1; n <= count; n++)
        Episode(
          name: 'Episode $n',
          url: 'https://site.test/$n',
          season: 1,
          episode: n,
          dubStatus: kind,
        ),
  ],
);

void main() {
  Future<HeldPage> open(LoadedTitle loaded, {FakeTitleService? service}) async {
    final page = await openTmdb(service ?? FakeTitleService(), loaded);
    final held = page.container.listen(page.key.selecting, (_, _) {});
    addTearDown(held.close);
    return page;
  }

  TitleSelection? now(HeldPage page) => page.container.read(page.key.selecting);
  TitleSelecting hand(HeldPage page) =>
      page.container.read(page.key.selecting.notifier);
  List<Episode> season(HeldPage page, int number) =>
      page.container.read(page.key.seasons)!.here[number]!;

  /// Those ticked, each as its season and number, in order.
  List<(int, int)> ticked(HeldPage page) =>
      [for (final it in now(page)!.episodes) (it.season, it.episode)]
        ..sort((a, b) => (a.$1 * 100 + a.$2) - (b.$1 * 100 + b.$2));

  /// What "Select all" is on [page] now.
  SelectAll offered(HeldPage page) => SelectAll.of(
    now(page)!,
    seasons: page.container.read(page.key.seasons)!,
    shelf: page.shelf!,
  );

  group('it begins', () {
    test('from the button with none, and goes on without one', () async {
      final page = await open(_two);
      expect(now(page), isNull);
      hand(page).start();
      expect(ticked(page), isEmpty);
      final first = season(page, 1).first;
      hand(page).toggle(first);
      expect(now(page)!.has(first), isTrue);
      hand(page).toggle(first);
      expect(now(page)!.count, 0);
      hand(page).end();
      expect(now(page), isNull);
    });

    test('from a menu with that one, and ends with its last tick', () async {
      final page = await open(_two);
      final [first, second, _] = season(page, 1);
      hand(page).start(from: first);
      expect(ticked(page), [(1, 1)]);
      hand(page)
        ..toggle(second)
        ..toggle(first);
      expect(ticked(page), [(1, 2)]);
      hand(page).toggle(second);
      expect(now(page), isNull);
    });

    test('once: a second start changes nothing', () async {
      final page = await open(_two);
      final [first, second, _] = season(page, 1);
      hand(page)
        ..start(from: first)
        ..start(from: second)
        ..start();
      expect(ticked(page), [(1, 1)]);
    });

    test('not on a film, and a tick without it does nothing', () async {
      final film = await open(loadedTitle(episodes: episodesOf(1)));
      hand(film).start();
      expect(now(film), isNull);
      final page = await open(_two);
      hand(page).toggle(season(page, 1).first);
      expect(now(page), isNull);
      expect(await hand(page).all(), isNull);
      expect(now(page), isNull);
    });
  });

  test('a Sub and its Dub are two, though they are equal', () async {
    final page = await open(_dubbed(2));
    final all = season(page, 1);
    final sub = all.firstWhere((it) => it.dubStatus == DubStatus.subbed);
    final dub = all.firstWhere(
      (it) => it.dubStatus == DubStatus.dubbed && it.episode == sub.episode,
    );
    expect(sub, dub, reason: 'by address, season and number');
    hand(page)
      ..start()
      ..toggle(sub);
    expect(now(page)!.has(dub), isFalse);
    hand(page).toggle(dub);
    expect(now(page)!.count, 2);
  });

  group('ticks stay', () {
    test('through another season, range, order and kind', () async {
      final page = await open(_dubbed(45));
      final first = page.shelf!.episodes.first;
      hand(page).start(from: first);
      page.seasons
        ..openNext()
        ..turn()
        ..selectKind(DubStatus.dubbed);
      await pumpEventQueue();
      expect(now(page)!.has(first), isTrue);
      expect(now(page)!.count, 1);

      final two = await open(_two);
      hand(two).start(from: season(two, 1).first);
      two.seasons.selectSeason(2);
      await pumpEventQueue();
      expect(ticked(two), [(1, 1)]);
    });

    test('as a season lands', () async {
      final service = FakeTitleService();
      final page = await open(tmdbSeries(), service: service);
      service.episodeLoads.single.answer(tmdbEpisodesAt(1001, 1, 3));
      await pumpEventQueue();
      hand(page).start(from: season(page, 1).last);
      page.seasons.selectSeason(2);
      service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 2, 3));
      await pumpEventQueue();
      expect(ticked(page), [(1, 3)]);
      expect(now(page)!.has(season(page, 1).last), isTrue);
    });
  });

  test('a title loaded anew ends it: its episodes are others', () async {
    final service = FakeTitleService();
    final page = await open(_two, service: service);
    hand(page).start(from: season(page, 1).first);
    page.loader.reload();
    await pumpEventQueue();
    service.loads.last.answer(
      loadedTitle(episodes: [...episodesOf(3), ...episodesOf(3, season: 2)]),
    );
    await pumpEventQueue();
    expect(now(page), isNull);
  });

  group('Shift takes all between', () {
    test(
      'down and up, over the order the list has, and unticks none',
      () async {
        for (final isTurned in [false, true]) {
          final page = await open(loadedTitle(episodes: episodesOf(9)));
          if (isTurned) page.seasons.turn();
          await pumpEventQueue();
          final its = season(page, 1);
          hand(page)
            ..start()
            ..toggle(its[4]);
          expect(await hand(page).reach(its[6]), isNull);
          expect(ticked(page), [(1, 5), (1, 6), (1, 7)], reason: '$isTurned');
          // Back over them: from the one pressed last.
          await hand(page).reach(its[3]);
          expect(ticked(page), [
            for (var n = 4; n <= 7; n++) (1, n),
          ], reason: '$isTurned');
        }
      },
    );

    test('over ranges and over seasons', () async {
      final page = await open(
        loadedTitle(
          episodes: [
            ...episodesOf(45),
            ...episodesOf(3, season: 2),
            ...episodesOf(3, season: 3),
          ],
        ),
      );
      hand(page)
        ..start()
        ..toggle(season(page, 1)[18]);
      page.seasons.openNext();
      await hand(page).reach(season(page, 1)[21]);
      expect(ticked(page), [for (var n = 19; n <= 22; n++) (1, n)]);

      hand(page)
        ..end()
        ..start()
        ..toggle(season(page, 1).last);
      page.seasons.selectSeason(3);
      await hand(page).reach(season(page, 3).first);
      expect(ticked(page), [(1, 45), (2, 1), (2, 2), (2, 3), (3, 1)]);
    });

    test('with none pressed before it, that one', () async {
      final page = await open(_two);
      hand(page).start();
      await hand(page).reach(season(page, 1)[1]);
      expect(ticked(page), [(1, 2)]);
    });

    test('in the kind that shows alone', () async {
      final page = await open(_dubbed(5));
      page.seasons.selectKind(DubStatus.dubbed);
      await pumpEventQueue();
      final its = page.shelf!.episodes;
      hand(page)
        ..start()
        ..toggle(its[1]);
      await hand(page).reach(its[3]);
      expect(ticked(page), [(1, 2), (1, 3), (1, 4)]);
      expect(
        now(page)!.episodes.every((it) => it.dubStatus == DubStatus.dubbed),
        isTrue,
      );
    });
  });

  group('Select all', () {
    test('takes the season in the kind that shows, all its ranges, and then '
        'the title', () async {
      final page = await open(_dubbed(45));
      var at = DateTime(2026);
      await withClock(Clock(() => at), () async {
        hand(page).start();
        expect(offered(page), isA<SelectSeason>());
        await hand(page).all();
        expect(now(page)!.count, 45);
        expect(offered(page), const SelectTitle(90));
        // A double press means once.
        at = at.add(const Duration(milliseconds: 499));
        await hand(page).all();
        expect(now(page)!.count, 45);
        at = at.add(const Duration(milliseconds: 1));
        await hand(page).all();
        expect(now(page)!.count, 90);
        expect(offered(page), isA<SelectNothing>());
        await hand(page).all();
        expect(now(page)!.count, 90);
      });
    });

    test('of a season ticked by hand means the title at once', () async {
      final page = await open(_two);
      hand(page).start();
      season(page, 1).forEach(hand(page).toggle);
      expect(offered(page), const SelectTitle(6));
      await hand(page).all();
      expect(now(page)!.count, 6);
    });

    test('says how many they are where seasons that aren\'t here say it, and '
        'nothing where one doesn\'t', () async {
      for (final (counts, expected) in [
        (const {1: 3, 2: 10, 3: 8}, 21),
        (const {1: 3, 2: 10}, null),
      ]) {
        final series = tmdbSeries(seasons: const [1, 2, 3]);
        final service = FakeTitleService();
        final page = await open(
          LoadedTitle(
            series.item,
            series.origin,
            facts: TitleFacts(
              source: const TmdbSource(),
              seasons: [
                for (final MapEntry(:key, :value) in counts.entries)
                  SeasonFacts(key, episodeCount: value),
              ],
            ),
          ),
          service: service,
        );
        service.episodeLoads.single.answer(tmdbEpisodesAt(1001, 1, 3));
        await pumpEventQueue();
        hand(page).start();
        season(page, 1).forEach(hand(page).toggle);
        expect(offered(page), SelectTitle(expected));
      }
    });

    group('with seasons that aren\'t here', () {
      Future<(HeldPage, FakeTitleService)> opened() async {
        final service = FakeTitleService();
        final page = await open(
          tmdbSeries(seasons: const [1, 2, 3]),
          service: service,
        );
        service.episodeLoads.single.answer(tmdbEpisodesAt(1001, 1, 2));
        await pumpEventQueue();
        hand(page).start();
        season(page, 1).forEach(hand(page).toggle);
        return (page, service);
      }

      test('asks for one after the other, says so after half a second, and '
          'ticks when all are here', () async {
        final (page, service) = await opened();
        final done = hand(page).all();
        await pumpEventQueue();
        expect(service.episodeLoads.last.season, 2);
        expect(now(page)!.asking, isNull);
        await Future<void>.delayed(const Duration(milliseconds: 600));
        expect(now(page)!.asking, 2);
        // It asks already: another press begins nothing.
        expect(await hand(page).all(), isNull);
        expect(service.episodeLoads, hasLength(2));

        service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 2, 2));
        await pumpEventQueue();
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(service.episodeLoads.last.season, 3);
        expect(now(page)!.asking, 3, reason: 'it goes on saying so');
        expect(now(page)!.count, 2, reason: 'not before all are here');
        service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 3, 2));
        expect(await done, isNull);
        expect(now(page)!.asking, isNull);
        expect(now(page)!.count, 6);
      });

      test('ticks none when one doesn\'t come, and names it', () async {
        final (page, service) = await opened();
        final done = hand(page).all();
        await pumpEventQueue();
        service.episodeLoads.last.fail(const TmdbOffline());
        expect(await done, 2);
        expect(now(page)!.count, 2);
        expect(now(page)!.asking, isNull);
        // And it can be tried again.
        final again = hand(page).all();
        await pumpEventQueue();
        expect(service.episodeLoads, hasLength(3));
        service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 2, 2));
        await pumpEventQueue();
        service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 3, 2));
        expect(await again, isNull);
        expect(now(page)!.count, 6);
      });

      test(
        'one that was ended meanwhile gets none, nor does the next',
        () async {
          final (page, service) = await opened();
          final done = hand(page).all();
          await pumpEventQueue();
          final first = season(page, 1).first;
          hand(page)
            ..end()
            ..start(from: first);
          service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 2, 2));
          expect(await done, isNull);
          await pumpEventQueue();
          expect(now(page)!.count, 1);
          expect(now(page)!.asking, isNull);
        },
      );

      test('a tick set meanwhile stays, and so does what is said', () async {
        final (page, service) = await opened();
        final done = hand(page).all();
        await Future<void>.delayed(const Duration(milliseconds: 600));
        hand(page).toggle(season(page, 1).first);
        expect(now(page)!.count, 1);
        expect(now(page)!.asking, 2);
        service.episodeLoads.last.fail(const TmdbOffline());
        expect(await done, 2);
        expect(now(page)!.count, 1);
      });
    });
  });

  test('2,400 are ticked without holding a frame up', () async {
    final page = await open(
      loadedTitle(
        episodes: [...episodesOf(1200), ...episodesOf(1200, season: 2)],
      ),
    );
    final hold = await lowestMaxHold(() async {
      hand(page).start();
      var at = DateTime(2026);
      await withClock(Clock(() => at), () async {
        await hand(page).all();
        at = at.add(const Duration(seconds: 1));
        await hand(page).all();
      });
      expect(now(page)!.count, 2400);
      hand(page).toggle(season(page, 1).first);
      expect(offered(page), isA<SelectSeason>());
      hand(page).end();
    });
    expect(hold, lessThan(kFrameBudget));
  });
}
