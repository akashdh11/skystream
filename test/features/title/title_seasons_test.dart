// The two who ask for a TMDB series' seasons (plan 4B, Task 4B-2): the person,
// who opens one, and Play, which goes on in one. Each wants one at a time. A
// season both want is asked for once.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Episode;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/application/title_seasons.dart';

import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

void main() {
  late FakeTitleService service;
  late HeldPage page;

  setUp(() async {
    service = FakeTitleService();
    page = await openTmdb(
      service,
      tmdbSeries(seasons: const [1, 2, 3, 4]),
      firstSeason: tmdbEpisodesAt(1001, 1, 3),
    );
  });

  TitleSeasonsState now() => page.container.read(page.key.seasons)!;

  /// The one ask that runs for [season].
  FakeEpisodesLoad askOf(int season) => service.episodeLoads
      .where((load) => load.season == season && !load.scope.isCancelled)
      .single;

  test('neither ends what the other asks for', () {
    page.asks
      ..bring(2)
      ..open(3);
    expect(now().asked, {2, 3});
    page.asks.open(4);
    expect(now().asked, {2, 4}, reason: 'the person has left season 3');
    page.asks.bring(3);
    expect(now().asked, {3, 4}, reason: 'Play goes on in another');
  });

  test(
    'a season both want is asked for once, and until neither does',
    () async {
      page.asks
        ..bring(2)
        ..open(2);
      final ask = askOf(2);
      expect(service.episodeLoads.where((load) => load.season == 2), [ask]);
      page.asks.open(1);
      expect(ask.scope.isCancelled, isFalse, reason: 'Play wants it still');
      page.asks
        ..open(2)
        ..bring(3);
      expect(ask.scope.isCancelled, isFalse, reason: 'the person does');
      page.asks.open(1);
      expect(ask.scope.isCancelled, isTrue);
      expect(now().asked, {3});

      askOf(3).answer(tmdbEpisodesAt(1001, 3, 2));
      await pumpEventQueue();
      expect(now().asked, isEmpty);
      expect(now().here.keys, unorderedEquals([1, 3]));
    },
  );

  test(
    'one asked for ahead that does not come is no failure anyone sees: it '
    'is not asked for ahead again, but at once when Play goes on in it',
    () async {
      page.asks.bringNext(2);
      askOf(2).fail(StateError('no net'));
      await pumpEventQueue();
      expect(now().failed, isEmpty);
      expect(now().missed, {2});
      page.asks.bringNext(2);
      expect(now().asked, isEmpty);

      page.asks.bring(2);
      expect(now().asked, {2});
      expect(now().missed, isEmpty);
    },
  );

  test('one asked for ahead that the person opens meanwhile fails as theirs '
      'does', () async {
    page.asks
      ..bringNext(2)
      ..open(2);
    askOf(2).fail(StateError('no net'));
    await pumpEventQueue();
    expect(now().failed.keys, [2]);
    expect(now().missed, isEmpty);
  });

  // Its Specials come first in the list, all with the numbers its season has.
  test('an anime that is linked to no TMDB title has them beside its one '
      'season', () async {
    final bare = aniListLoaded();
    final all = [
      Episode(name: 'OVA', url: '', season: 0, episode: 1),
      Episode(name: 'One', url: '', season: 1, episode: 1),
      Episode(name: 'Two', url: '', season: 1, episode: 2),
    ];
    final other = await openTmdb(
      FakeTitleService(),
      LoadedTitle(bare.item.copyWith(episodes: all), bare.origin),
    );
    final seasons = other.container.read(other.key.seasons)!;
    expect(seasons.numbers, [1, 0]);
    expect(seasons.here, {0: all.take(1), 1: all.skip(1)});
  });

  test('one that is here, or is none of the title\'s, is not asked for', () {
    final before = now();
    page.asks
      ..open(1)
      ..bring(1)
      ..open(9)
      ..bring(9);
    expect(service.episodeLoads, hasLength(1));
    expect(now(), same(before));
  });

  test(
    'both end with the page, and what they still give lands nowhere',
    () async {
      page.asks
        ..bring(2)
        ..open(3);
      final asks = [askOf(2), askOf(3)];
      page.close();
      await pumpEventQueue();
      for (final ask in asks) {
        expect(ask.scope.isCancelled, isTrue);
        ask.answer(tmdbEpisodesAt(1001, ask.season, 3));
      }
      await pumpEventQueue();
    },
  );
}
