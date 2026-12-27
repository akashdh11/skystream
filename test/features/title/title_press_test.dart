// A press on Play that waits for what Play plays (plan 4B, Task 4B-2; 4B-R7):
// it plays once, as soon as that is there, and nothing starts by itself on a
// page that was left meanwhile.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart' show TmdbOffline;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show titleServiceProvider;
import 'package:skystream/features/title/application/title_press.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

void main() {
  /// What the presses of [press] have played.
  final played = <PlayThis>[];
  setUp(played.clear);

  TitlePress pressOf(HeldPage page) =>
      page.container.read(page.key.press.notifier);
  bool waits(HeldPage page) => page.container.read(page.key.opensPlay);
  void press(HeldPage page) => pressOf(page).press(played.add);

  /// A page open at season 1, whose Play has gone on to season 2: asked for,
  /// and not there.
  Future<(HeldPage, FakeEpisodesLoad)> needsTheSecond() async {
    final service = FakeTitleService();
    final series = tmdbSeries();
    final first = tmdbEpisodesAt(1001, 1, 3);
    final history = FakeHistory(row: rowOf(series.item.url, first.last));
    final page = await openTmdb(
      service,
      series,
      firstSeason: first,
      history: history,
    );
    history.row.say(rowOf(series.item.url, first.last, at: 1, time: 2000));
    await pumpEventQueue();
    expect(page.plan, const PlayNeedsSeason(2, mayGoOn: true));
    return (page, service.episodeLoads.last);
  }

  FakeTitleService serviceOf(HeldPage page) =>
      page.container.read(titleServiceProvider) as FakeTitleService;

  test('plays at once what is known', () async {
    final page = await openTmdb(
      FakeTitleService(),
      loadedTitle(episodes: episodesOf(3)),
    );
    press(page);
    expect(played, [page.plan]);
    expect(waits(page), isFalse);
  });

  test('pressed before the title is here it waits, and plays once', () async {
    final service = FakeTitleService();
    final loaded = skyLoaded(episodes: episodesOf(3));
    final (:target, :view) = targetOf(loaded);
    final views = viewStream();
    final page = openPageOf(target, service, views);
    press(page);
    expect(waits(page), isTrue);
    await give(views, view);
    press(page);
    expect(played, isEmpty);
    expect(waits(page), isTrue);
    service.loads.single.answer(loaded);
    await pumpEventQueue();
    expect(played, [page.plan]);
    expect(waits(page), isFalse);
  });

  test('is dropped when the title does not come, and when there is nothing to '
      'play', () async {
    for (final answers in <void Function(FakeTitleLoad load)>[
      (load) => load.fail(StateError('no')),
      (load) => load.answer(null),
      (load) => load.answer(aniListLoaded()),
    ]) {
      final service = FakeTitleService();
      final (:target, :view) = targetOf(aniListLoaded());
      final views = viewStream();
      final page = openPageOf(target, service, views);
      await give(views, view);
      press(page);
      expect(waits(page), isTrue);
      answers(service.loads.single);
      await pumpEventQueue();
      expect(played, isEmpty);
      expect(waits(page), isFalse);
    }
  });

  test('waits for the season Play needs, and plays once, however often it was '
      'pressed', () async {
    final (page, second) = await needsTheSecond();
    press(page);
    press(page);
    expect(played, isEmpty);
    expect(waits(page), isTrue);
    expect(serviceOf(page).episodeLoads, hasLength(2), reason: 'it was asked');
    second.answer(tmdbEpisodesAt(1001, 2, 3));
    await pumpEventQueue();
    expect(played, [PlayThis(tmdbEpisodesAt(1001, 2, 1).single)]);
    expect(waits(page), isFalse);
    expect(page.shelf!.season, 1, reason: 'the page stays where it was');
  });

  test('asks again for a season that has failed; when that fails too, the page '
      'opens it, with its Retry', () async {
    final (page, second) = await needsTheSecond();
    second.fail(const TmdbOffline());
    await pumpEventQueue();
    expect(page.shelf!.season, 1);

    press(page);
    expect(waits(page), isTrue);
    expect(serviceOf(page).episodeLoads, hasLength(3));
    serviceOf(page).episodeLoads.last.fail(const TmdbOffline());
    await pumpEventQueue();
    expect(played, isEmpty);
    expect(waits(page), isFalse);
    expect(page.shelf!.season, 2);
    expect(page.shelf!.failed, FailureReason.offline);
    expect(serviceOf(page).episodeLoads, hasLength(3), reason: 'not again');

    // A Retry of the season is no press on Play.
    page.seasons.retrySeason();
    serviceOf(page).episodeLoads.last.answer(tmdbEpisodesAt(1001, 2, 3));
    await pumpEventQueue();
    expect(page.shelf!.episodes, hasLength(3));
    expect(played, isEmpty);
  });

  test('is dropped by what is played instead', () async {
    final (page, second) = await needsTheSecond();
    press(page);
    pressOf(page).drop();
    expect(waits(page), isFalse);
    second.answer(tmdbEpisodesAt(1001, 2, 3));
    await pumpEventQueue();
    expect(played, isEmpty);
  });

  test('is dropped as another page covers this one', () async {
    final (page, second) = await needsTheSecond();
    press(page);
    page.cover();
    await pumpEventQueue();
    second.answer(tmdbEpisodesAt(1001, 2, 3));
    await pumpEventQueue();
    page.uncover();
    await pumpEventQueue();
    expect(played, isEmpty);
    expect(waits(page), isFalse);
    expect(page.plan, isA<PlayThis>(), reason: 'the season came all the same');
  });

  test('comes to nothing on a title with nothing to play', () async {
    final page = await openTmdb(FakeTitleService(), aniListLoaded());
    press(page);
    expect(waits(page), isFalse);
    expect(played, isEmpty);
  });
}
