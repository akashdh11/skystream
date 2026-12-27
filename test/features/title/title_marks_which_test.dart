// What a person marks by hand (plan 4E, Task 4E-2; the review of it) where it is
// easy to mark or take back the wrong one: a Sub and a Dub under one address, an
// Undo while a season loads, and an episode that isn't out yet. The rest is
// title_marks_test.dart's.
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/application/title_marks.dart';
import 'package:skystream/features/title/domain/play_plan.dart';

import 'support/page_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await pumpEventQueue();
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

typedef _Opened = ({
  HeldPage page,
  EpisodeWatchStore marks,
  HistoryStore history,
});

Future<_Opened> _open(
  LoadedTitle title, {
  FakeTitleService? service,
  List<Episode>? firstSeason,
  HistoryEntry? row,
  List<EpisodeProgressEntry> places = const [],
}) async {
  final db = AppDatabase.memory();
  addTearDown(db.close);
  final marks = EpisodeWatchStore(db);
  final history = HistoryStore(db);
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
  await _settle();
  return (page: page, marks: marks, history: history);
}

/// Three episodes, each as Sub and as Dub; under one address when [isShared].
LoadedTitle _both({required bool isShared}) => loadedTitle(
  episodes: [
    for (final kind in const [DubStatus.subbed, DubStatus.dubbed])
      for (var n = 1; n <= 3; n++)
        Episode(
          name: 'Episode $n',
          url: 'https://site.test/$n${isShared ? '' : '-${kind.name}'}',
          season: 1,
          episode: n,
          dubStatus: kind,
        ),
  ],
);

/// A season of [count], whose last episode isn't out yet.
LoadedTitle _airing(int count) => loadedTitle(
  episodes: [
    for (var n = 1; n <= count; n++)
      Episode(
        name: 'Episode $n',
        url: 'https://site.test/$n',
        season: 1,
        episode: n,
        airedAt: n < count ? DateTime.utc(2020) : DateTime.utc(2999),
      ),
  ],
);

/// The first episode of [title] as Dub. The list has Sub and Dub of each number
/// side by side.
Episode _firstDub(LoadedTitle title) => title.item.episodes!.firstWhere(
  (episode) => episode.dubStatus == DubStatus.dubbed,
);

void main() {
  for (final isShared in [false, true]) {
    test('the Dub the history names, marked as watched: Home and Play go on '
        '(one address for Sub and Dub: $isShared)', () async {
      final title = _both(isShared: isShared);
      final first = _firstDub(title);
      final (:page, marks: _, :history) = await _open(
        title,
        row: rowOf(title.item.url, first),
        places: [leftIn(title.item.url, first, at: 0.4)],
      );
      page.seasons.selectKind(DubStatus.dubbed);
      await _settle();
      final shown = page.shelf!.episodes.first;
      expect(shown.dubStatus, DubStatus.dubbed);
      await page.container.read(page.key.marks.notifier).mark([
        shown,
      ], watched: true);
      await _settle();
      final row = await history.title(title.item.url);
      final plan = page.plan;
      expect(
        (row?.episode, plan is PlayThis ? plan.episode?.episode : null),
        (2, 2),
      );
    });

    test('and marked as unwatched: its place is forgotten in the row too '
        '(one address for Sub and Dub: $isShared)', () async {
      final title = _both(isShared: isShared);
      final first = _firstDub(title);
      final (:page, marks: _, :history) = await _open(
        title,
        row: rowOf(title.item.url, first),
        places: [leftIn(title.item.url, first, at: 0.4)],
      );
      page.seasons.selectKind(DubStatus.dubbed);
      await _settle();
      await page.container.read(page.key.marks.notifier).mark([
        page.shelf!.episodes.first,
      ], watched: false);
      await _settle();
      expect((await history.title(title.item.url))!.positionMs, 0);
    });
  }

  test('Undo pressed while "up to here" waits for a season takes back what its '
      'button names', () async {
    final service = FakeTitleService();
    final series = tmdbSeries(seasons: const [1, 2]);
    final (:page, :marks, history: _) = await _open(
      series,
      service: service,
      firstSeason: tmdbEpisodesAt(1001, 2, 3),
      row: rowOf(series.item.url, tmdbEpisodesAt(1001, 2, 3).first),
    );
    final hand = page.container.read(page.key.marks.notifier);
    final its = page.container.read(page.key.seasons)!.here[2]!;
    bool? markOf(Episode episode) =>
        page.container.read(page.key.watch)?.markOf(episode)?.watched;
    await hand.mark([its[2]], watched: true);
    await _settle();
    expect(markOf(its[2]), isTrue);
    final upTo = hand.markUpTo(its[0]);
    await _settle();
    expect(service.episodeLoads.last.season, 1);
    // Undo stands there and names the one episode marked first.
    expect(page.container.read(page.key.marks)!.count, 1);
    final undone = hand.undo();
    await _settle();
    service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 1, 3));
    final said = await upTo;
    final undo = await undone;
    await _settle();
    expect(
      (undo, said is EpisodesMarked, markOf(its[2]), markOf(its[0])),
      (MarksUndo.done, true, null, true),
    );
  });

  test('all of an airing season marked as watched: the episode to come is left '
      'out', () async {
    final title = _airing(3);
    final (:page, marks: _, :history) = await _open(
      title,
      row: rowOf(title.item.url, title.item.episodes!.first),
    );
    await page.container
        .read(page.key.marks.notifier)
        .mark(page.shelf!.episodes, watched: true);
    await _settle();
    final watch = page.container.read(page.key.watch)!;
    expect(
      (
        watch.markOf(page.shelf!.episodes.last)?.watched,
        (await history.title(title.item.url))?.episode,
      ),
      (null, 3),
    );
  });

  test(
    'an episode that is not out yet can still be marked by itself, and up to '
    'it',
    () async {
      final title = _airing(3);
      final (:page, marks: _, history: _) = await _open(title);
      final its = page.shelf!.episodes;
      final hand = page.container.read(page.key.marks.notifier);
      EpisodesMarked said(MarkOutcome outcome) => outcome as EpisodesMarked;
      expect(said(await hand.mark([its.last], watched: true)).count, 1);
      await hand.undo();
      expect(said(await hand.markUpTo(its.last)).count, 3);
      await hand.undo();
      await _settle();
      // Of those before it, one that isn't out is no reason to offer it.
      expect(hand.hasUnwatchedBefore(its[1]), isTrue);
      await hand.mark([its.first], watched: true);
      await _settle();
      expect(hand.hasUnwatchedBefore(its[1]), isFalse);
    },
  );
}
