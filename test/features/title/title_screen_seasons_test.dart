// Plan 3K, Task 3K-4b (Rulings 3K-15, 3K-16 and 3K-18): a TMDB series' seasons
// on the title page.
//
// Its first season shows with it, and a TV's first stop is the first episode,
// else the shown season's chip (M4). Another season, picked, says it loads in a
// live region, with no stop and nothing moving, or why it failed, with a Retry in
// the episodes' group, whose OK leaves focus on the season's chip as the rows
// come; one that answers no episode leaves "Loading…" for "No episodes found"
// (Ruling 3K-33, the 3K-4b review's m1). A series with no season to list is still
// no film: no Play, no chips, no rows, and no first focus.

import 'package:flutter/semantics.dart' show debugSemanticsDisableAnimations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart' show FocusGroup, NfChip;
import 'package:sky_data/sky_data.dart' show TmdbOffline;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, press;
import 'package:skystream/features/title/presentation/episode_list.dart'
    show seasonRetryStop;
import 'package:skystream/features/title/presentation/episode_tools.dart';
import 'package:skystream/features/title/presentation/season_chips.dart'
    show seasonStop;

import '../../support/app_golden.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';
import 'support/title_screen_support.dart';
import 'support/watch_fakes.dart' show begunAt;

/// What stands for the episodes of a season that loads: still places for its
/// cards, and on a TV a line.
final _loading = find.byKey(const ValueKey<String>('title-season-loading'));

/// What an episode's card or row begins with: its picture, or its glyph.
Finder _startOf(String stop) => find.byWidgetPredicate(
  (widget) =>
      widget.key == ValueKey<String>('$stop.picture') ||
      widget.key == ValueKey<String>('$stop.glyph'),
);

/// The focus group whose id is [id].
Finder _group(String id) =>
    find.byWidgetPredicate((widget) => widget is FocusGroup && widget.id == id);

void main() {
  setUpAll(loadAppTestFonts);

  // -- A TMDB series' seasons (plan 3K, Task 3K-4b) -------------------------

  // Plan 4B, 4B-R2: every title with something to play has a Play, a series too.
  testWidgets("a TMDB series shows Play and its first season's episodes, and "
      'on a TV its first stop is Play', (tester) async {
    await pumpLoadedTitle(
      tester,
      loaded: datedTmdbSeries(),
      calls: FakeSourcesCalls(),
      preset: FormFactorPreset.tv,
      firstSeason: tmdbEpisodesAt(1001, 1, 3),
      history: begunAt(
        datedTmdbSeries().item.url,
        tmdbEpisodesAt(1001, 1, 3).first,
      ),
    );
    makeRoomForSources(tester);
    await tester.pumpAndSettle();
    expect(find.byType(EpisodeTools), findsOneWidget);
    for (var n = 1; n <= 3; n++) {
      expect(findStop('title-episode-1-$n'), findsOneWidget);
      expect(find.text('$n. Stand-in Episode $n'), findsOneWidget);
    }
    expect(findStop('title-season-1'), findsOneWidget);
    expect(findStop('title-season-2'), findsOneWidget);
    expect(find.text('Play S1 E1'), findsOneWidget);
    expectFocus('title-play');
  });

  // The dispatch's rule (the 3K-2 review's risk 7): still no film.
  testWidgets('a TMDB series with no season to list says No episodes found', (
    tester,
  ) async {
    final service = FakeTitleService();
    await pumpTmdbSeries(
      tester,
      service,
      series: datedTmdbSeries(seasons: const []),
    );
    expect(find.text('Episodes'), findsNothing);
    expect(find.text('No episodes found'), findsOneWidget);
    expect(find.text('2019'), findsOneWidget);
    expect(findStop('title-play'), findsNothing, reason: 'no Play');
    expect(find.byType(NfChip), findsNothing, reason: 'no chips');
    expect(builtStopIds(), {
      'title-back',
      'title-find-streams',
      'title-bookmark',
      'title-menu',
      'title-retry',
      'title-direct-links',
    }, reason: 'no row, nor any other stop');
    // The one asked for with the title (plan 4D, 4D-R3), which isn't one of its.
    expect(service.episodeLoads.single.scope.isCancelled, isTrue);
  });

  // There is nothing to play, so Play goes, and the focus with it to what stands
  // beside it (4B-R7; 4D-R5). The other season is under it.
  testWidgets('on a TV, a series whose first season has no episode has its '
      "focus on Find sources, over that season's chip", (tester) async {
    final service = FakeTitleService();
    await pumpTmdbSeries(
      tester,
      service,
      firstSeason: const [],
      preset: FormFactorPreset.tv,
    );
    expect(find.text('No episodes found'), findsOneWidget);
    expect(findStop('title-play'), findsNothing);
    expectFocus('title-find-streams');
    await press(tester, 'D');
    expectFocus('title-direct-links');
    await press(tester, 'D');
    expectFocus('title-season-1');
  });

  // Ruling 3K-16: in the rows' place, read as it shows; nothing moves, so no
  // frame is asked (spec §6, §7).
  testWidgets('a season that loads says so in a live region, with no stop and '
      'nothing animating', (tester) async {
    final semantics = tester.ensureSemantics();
    // Disposed in a finally block and not with addTearDown: the framework's
    // end-of-test check runs before the tear-downs (1E Ruling 26).
    try {
      final service = FakeTitleService();
      await pumpTmdbSeries(
        tester,
        service,
        firstSeason: tmdbEpisodesAt(1001, 1, 3),
      );
      await tester.tap(findStop(seasonStop(2)));
      await showChange(tester);
      expect(shelfOf(tester).loading, isTrue);
      final line = _loading;
      expect(line, findsOneWidget);
      expect(
        tester.getSemantics(line),
        isSemantics(label: 'Loading…', isLiveRegion: true),
      );
      // No episodes' list is built while it loads, so Down from the chips
      // finds no stop under them (the 3K-4b review's m4).
      expect(_group('title-episodes'), findsNothing);
      expect(builtStopIds(), {
        'title-back',
        'title-play',
        'title-find-streams',
        'title-bookmark',
        'title-menu',
        'title-direct-links',
        'title-season-1',
        'title-season-2',
        // Which way they go holds for the season that comes too.
        'title-order',
        // And so do the ticks.
        'title-select',
      });
      expect(find.text('No episodes found'), findsNothing);

      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(line, findsOneWidget, reason: 'it still loads');
    } finally {
      semantics.dispose();
    }
  });

  // Ruling 3K-15 (the 3K-4b review's m1): the screen hears a state only when
  // it is unequal to the last. A picked season that answers no episode
  // differs from the same season loading by its `loading` alone, and must
  // still move the page off "Loading…". On a TV focus stays on its chip,
  // as it does when rows land.
  testWidgets('a picked season that answers no episode leaves Loading… for '
      'No episodes found, and on a TV focus stays on its chip', (tester) async {
    final service = FakeTitleService();
    await pumpTmdbSeries(
      tester,
      service,
      firstSeason: tmdbEpisodesAt(1001, 1, 3),
      preset: FormFactorPreset.tv,
    );
    expectFocus('title-play');
    await press(tester, 'DDRO');
    await showChange(tester);
    expectFocus(seasonStop(2));
    expect(_loading, findsOneWidget);

    service.episodeLoads.last.answer(const []);
    await showChange(tester);
    final shown = shelfOf(tester);
    expect(shown.season, 2);
    expect(shown.loading, isFalse);
    expect(shown.episodes, isEmpty);
    expect(
      _loading,
      findsNothing,
      reason: 'the screen hears the state that ends the load',
    );
    expect(find.text('No episodes found'), findsOneWidget);
    expectFocus(seasonStop(2));
    expect(tester.takeException(), isNull);
  });

  // Ruling 3K-16: one presenter of a failure's words, and the Retry inside
  // the episodes' group.
  testWidgets('a season that fails says why with its Retry, which asks it '
      'again', (tester) async {
    final service = FakeTitleService();
    await pumpTmdbSeries(
      tester,
      service,
      firstSeason: tmdbEpisodesAt(1001, 1, 3),
    );
    await tester.tap(findStop(seasonStop(2)));
    await showChange(tester);
    service.episodeLoads.last.fail(const TmdbOffline());
    await showChange(tester);
    expect(find.text("Couldn't connect"), findsOneWidget);
    expect(_loading, findsNothing);
    expect(findStop(seasonRetryStop), findsOneWidget);
    expect(
      find.descendant(
        of: _group('title-episodes'),
        matching: findStop(seasonRetryStop),
      ),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
    expect(findStop('title-retry'), findsNothing, reason: "not the page's");
    expect(service.episodeLoads, hasLength(2));

    await tester.tap(findStop(seasonRetryStop));
    await showChange(tester);
    expect(service.episodeLoads, hasLength(3));
    expect(service.episodeLoads.last.season, 2);
    expect(_loading, findsOneWidget);
    expect(findStop(seasonRetryStop), findsNothing);

    service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 2, 3));
    await showChange(tester);
    expect(findStop('title-episode-2-1'), findsOneWidget);
    expect(find.text("Couldn't connect"), findsNothing);
  });

  // Ruling 3K-16 (3B's rule): focus is never lost round a Retry, and it goes
  // to the shown season's chip by the focus engine, not where the kit's
  // recovery would land it: the chip Down came from.
  testWidgets("on a TV, Down from the season chips reaches the season's "
      "Retry, and its OK leaves focus on the season's chip as the rows come", (
    tester,
  ) async {
    final service = FakeTitleService();
    await pumpTmdbSeries(
      tester,
      service,
      series: datedTmdbSeries(seasons: const [1, 2, 3]),
      firstSeason: tmdbEpisodesAt(1001, 1, 3),
      preset: FormFactorPreset.tv,
    );
    expectFocus('title-play');
    await press(tester, 'DD');
    expectFocus('title-season-1');
    await press(tester, 'R');
    expectFocus('title-season-2');
    await press(tester, 'O');
    await showChange(tester);
    service.episodeLoads.last.fail(const TmdbOffline());
    await showChange(tester);
    expectFocus('title-season-2');

    await press(tester, 'D');
    expectFocus(seasonRetryStop);
    await press(tester, 'O');
    await showChange(tester);
    expectFocus('title-season-2');
    expect(service.episodeLoads, hasLength(3));
    expect(_loading, findsOneWidget);

    service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 2, 3));
    await showChange(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(findStop('title-episode-2-1'), findsOneWidget);
    expectFocus('title-season-2');
    await press(tester, 'DD');
    expectFocus('title-episode-2-1');

    // Season 3 fails too, and its Retry is reached from Season 2's chip: OK
    // puts focus on Season 3's, the season shown.
    await press(tester, 'UU');
    expectFocus('title-season-2');
    await press(tester, 'R');
    expectFocus('title-season-3');
    await press(tester, 'O');
    await showChange(tester);
    service.episodeLoads.last.fail(const TmdbOffline());
    await showChange(tester);
    await press(tester, 'L');
    expectFocus('title-season-2');
    await press(tester, 'D');
    expectFocus(seasonRetryStop);
    await press(tester, 'O');
    await showChange(tester);
    expectFocus('title-season-3');
    service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 3, 2));
    await showChange(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(findStop('title-episode-3-1'), findsOneWidget);
    expectFocus('title-season-3');
  });

  // Every UI task tests right to left and Reduce Motion (Global Constraints).
  testWidgets("right to left, and under Reduce Motion, a season's rows show "
      'at once', (tester) async {
    // As the frame's ring test reads it (1E Ruling 29; 1C Ruling 144).
    debugSemanticsDisableAnimations = false;
    addTearDown(() => debugSemanticsDisableAnimations = null);
    final service = FakeTitleService();
    await pumpTmdbSeries(
      tester,
      service,
      firstSeason: tmdbEpisodesAt(1001, 1, 3),
      locale: const Locale('ar'),
      reduceMotion: true,
    );
    await tester.tap(findStop(seasonStop(2)));
    await tester.pumpAndSettle();
    expect(findStop('title-episode-2-1'), findsNothing, reason: 'it loads');

    service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 2, 3));
    await showChange(tester);
    // In the frame the answer lands: every row, from the start edge, and
    // nothing animating.
    for (var n = 1; n <= 3; n++) {
      expect(findStop('title-episode-2-$n'), findsOneWidget);
    }
    expect(tester.hasRunningAnimations, isFalse);
    final width = windowOf(tester).width;
    double start(Rect r) => width - r.right;
    final row = tester.getRect(findStop('title-episode-2-1'));
    final picture = tester.getRect(_startOf('title-episode-2-1'));
    expect(start(picture), closeTo(tokensOf(tester).spacing.gutter, 1));
    expect(start(picture) - start(row), lessThan(row.width / 4));
    expect(tester.takeException(), isNull);
  });
}
