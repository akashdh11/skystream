// What a person meets at the edges of the title page: a narrow half with large
// text, two quick presses, a season that ends badly (final review B of 4B, 4C).
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfMenuRow;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TmdbOffline;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/presentation/episode_list.dart'
    show seasonRetryStop;
import 'package:skystream/features/title/presentation/episode_tools.dart'
    show EpisodeTools, titleOrderStop, titleSelectStop, titleUndoStop;
import 'package:skystream/features/title/presentation/season_chips.dart';
import 'package:skystream/features/title/presentation/second_press.dart'
    show SecondPress;
import 'package:skystream/features/title/presentation/selection_bar.dart';
import 'package:skystream/features/title/presentation/title_actions.dart'
    show TitleActions;
import 'package:skystream/features/title/presentation/title_page_tv.dart'
    show titleForgetStop, titleReadMoreStop;
import 'package:skystream/features/title/presentation/title_text_panel.dart'
    show titleTextStop;

import '../../support/app_golden.dart';
import 'support/page_support.dart' show tmdbSeries;
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/stores_page.dart';
import 'support/title_fakes.dart';
import 'support/watch_fakes.dart';

/// The time between the two presses of someone who presses OK twice.
const _twice = Duration(milliseconds: 250);

/// Presses [key] until [stop] has the focus.
Future<void> _until(WidgetTester tester, String key, String stop) async {
  for (var i = 0; i < 8 && focusedStopId() != stop; i++) {
    await press(tester, key);
    await tester.pumpAndSettle();
  }
  expectFocus(stop);
}

void main() {
  setUpAll(loadAppTestFonts);

  group('how much is left stays inside Play, and Play inside the story', () {
    for (final (preset, size, textScale) in [
      (FormFactorPreset.desktop, const Size(840, 700), 1.0),
      (FormFactorPreset.desktop, const Size(840, 700), 2.0),
      (FormFactorPreset.desktop, const Size(1024, 768), 2.0),
      (FormFactorPreset.tabletPortrait, const Size(860, 1180), 2.0),
    ]) {
      testWidgets('${preset.name} $size x$textScale', (tester) async {
        final page = await openTitle(
          tester,
          twoSeasons,
          preset: preset,
          window: size,
          textScale: textScale,
          history: FakeHistory(row: rowOf(twoSeasonsUrl, firstEpisode)),
        );
        await page.land();
        expect(tester.takeException(), isNull);
        final play = tester.getRect(findStop('title-play'));
        final left = find.descendant(
          of: findStop('title-play'),
          matching: find.textContaining('36 min'),
        );
        // In large text the button may have room for its name alone.
        if (textScale == 1 || left.evaluate().isNotEmpty) {
          expect(tester.getRect(left).right, lessThan(play.right));
        }
        expect(
          play.right,
          lessThanOrEqualTo(
            tester.getRect(find.byType(TitleActions)).right + .5,
          ),
        );
      });
    }
  });

  testWidgets('TV: OK twice on Remove from History removes it, and leaves '
      'the bookmark as it was', (tester) async {
    final page = await openTitle(
      tester,
      twoSeasons,
      preset: FormFactorPreset.tv,
      history: FakeHistory(row: rowOf(twoSeasonsUrl, firstEpisode)),
    );
    await page.land();
    await tester.pumpAndSettle();
    await _until(tester, 'R', titleForgetStop);
    await press(tester, 'OO', between: _twice);
    await tester.pumpAndSettle();
    expect(page.history.removed, [twoSeasonsUrl]);
    expect(page.bookmarks.writes, isEmpty);
  });

  group('TV: OK twice on Undo takes the mark back, and does no more', () {
    for (final (count, what) in [(3, 'order'), (45, 'list of ranges')]) {
      testWidgets('$count episodes: no $what', (tester) async {
        final page = await openOverStores(
          tester,
          loaded: skyLoaded(
            title: 'Hollow Peak',
            type: MultimediaContentType.series,
            episodes: episodesOf(count),
          ),
          preset: FormFactorPreset.tv,
        );
        await _until(tester, 'D', episodeStopOf(1));
        await press(tester, 'M');
        await tester.pumpAndSettle();
        await page.pick('Mark as watched');
        expect(page.status(1), 'Watched');
        await _until(tester, 'U', titleUndoStop);
        bool ascending() => tester
            .widget<EpisodeTools>(find.byType(EpisodeTools))
            .shelf
            .ascending;
        final before = ascending();
        await press(tester, 'O');
        // The store's answers need a pump each, and the second OK comes in the
        // same half second.
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 5));
        }
        expect(
          findStop(titleUndoStop),
          findsNothing,
          reason: 'the probe: Undo has gone, else the second OK is on it',
        );
        await press(tester, 'O');
        await page.settle();
        expect(page.status(1), isNot('Watched'));
        expect(ascending(), before, reason: 'the order is as it was');
        expect(find.byType(NfMenuRow), findsNothing);
        expect(
          find.textContaining('41'),
          findsNothing,
          reason: 'no list of ranges is open',
        );
        expect(findStop(titleOrderStop), findsOneWidget);
      });
    }
  });

  group('TV: OK twice plays nothing', () {
    for (final what in ['watched', 'close']) {
      testWidgets('in the bar of the selected episodes: $what', (tester) async {
        final page = await openOverStores(tester, preset: FormFactorPreset.tv);
        await _until(tester, 'D', seasonStop(1));
        await press(tester, 'D');
        await _until(tester, 'R', titleSelectStop);
        await press(tester, 'O');
        await page.settle();
        expectFocus(episodeStopOf(1));
        await press(tester, 'O');
        await page.settle();
        expect(find.text('1 selected'), findsOneWidget);
        await _until(tester, 'U', 'title-selection.watched');
        if (what == 'close') {
          await _until(tester, 'L', 'title-selection.close');
        }
        await press(tester, 'O');
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 5));
        }
        expect(
          focusedStopId(),
          startsWith('title-episode-'),
          reason: 'the probe: the bar has gone, else the second OK is on it',
        );
        await press(tester, 'O');
        await page.settle();
        expect(page.open.navigator.launches, isEmpty);
        expect(page.status(1), what == 'watched' ? 'Watched' : null);
        // One that is meant comes later, and plays.
        await tester.pump(SecondPress.rest);
        await press(tester, 'O');
        await page.settle();
        expect(page.open.navigator.launches, hasLength(1));
      });
    }

    testWidgets("on the page's Retry", (tester) async {
      final page = await openTitle(
        tester,
        twoSeasons,
        preset: FormFactorPreset.tv,
      );
      await page.fail(const TmdbOffline());
      await tester.pumpAndSettle();
      expectFocus('title-retry');
      await press(tester, 'O');
      await tester.pump(_twice);
      expectFocus('title-play');
      await press(tester, 'O');
      await tester.pump();
      page.service.loads.last.answer(twoSeasons);
      await letLand(tester);
      await tester.pumpAndSettle();
      expect(find.text('Play S1 E1'), findsOneWidget);
      expect(page.navigator.launches, isEmpty);
    });
  });

  testWidgets("TV: OK twice on the Retry of a title's only season leaves the "
      'order as it was', (tester) async {
    final page = await openTitle(
      tester,
      tmdbSeries(seasons: const [1]),
      preset: FormFactorPreset.tv,
    );
    await page.land();
    page.service.episodeLoads.last.fail(const TmdbOffline());
    await tester.pumpAndSettle();
    await _until(tester, 'D', seasonRetryStop);
    await press(tester, 'O');
    await tester.pump(_twice);
    expectFocus(titleOrderStop);
    await press(tester, 'O');
    page.service.episodeLoads.last.answer(tmdbEpisodesAt(1001, 1, 3));
    await letLand(tester);
    await tester.pumpAndSettle();
    expect(
      tester.widget<EpisodeTools>(find.byType(EpisodeTools)).shelf.ascending,
      isTrue,
    );
  });

  testWidgets('a film goes on in the copy that was watched, and names no '
      'episode, whatever number that was sent with', (tester) async {
    final film = skyLoaded(
      episodes: [
        for (final (index, (name, kind)) in const [
          ('Sub', DubStatus.subbed),
          ('Dub', DubStatus.dubbed),
        ].indexed)
          Episode(
            name: name,
            dubStatus: kind,
            url: 'https://site.test/$name',
            season: 1,
            episode: index + 1,
            numberIsPlace: true,
          ),
      ],
    );
    final dub = film.item.episodes!.last;
    final page = await openTitle(
      tester,
      film,
      history: FakeHistory(row: rowOf(film.item.url, dub)),
    );
    await page.land();
    await tester.pumpAndSettle();
    expect(find.text('Resume'), findsOneWidget);
    await tester.tap(findStop('title-play'));
    await tester.pumpAndSettle();
    expect(page.navigator.launches.single.videoUrl, dub.url);
  });

  group('a screen reader is told how a season ended', () {
    for (final fails in [true, false]) {
      testWidgets(fails ? 'it failed' : 'it is empty', (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          final page = await openTitle(
            tester,
            tmdbSeries(seasons: const [1, 2]),
            // So tall that the line under the heading is built.
            window: const Size(390, 1600),
          );
          await page.land();
          final load = page.service.episodeLoads.last;
          fails ? load.fail(const TmdbOffline()) : load.answer(const []);
          await tester.pumpAndSettle();
          final line = fails
              ? find.byKey(const ValueKey<String>('title-season-failed'))
              : find.text('No episodes found');
          expect(line, findsOneWidget);
          final words = tester.widget<Text>(line).data!;
          expect(
            find.semantics.byPredicate(
              (node) =>
                  node.flagsCollection.isLiveRegion &&
                  node.label.contains(words),
            ),
            findsOne,
            reason: words,
          );
          // And whoever explores the screen finds it where it stands.
          expect(
            find.semantics.byPredicate(
              (node) =>
                  !node.flagsCollection.isLiveRegion && node.label == words,
            ),
            findsOne,
            reason: words,
          );
        } finally {
          semantics.dispose();
        }
      });
    }
  });

  testWidgets('TV with text x2: selecting begins, the first card stays where '
      'it is under the head, and the count is whole', (tester) async {
    final page = await openOverStores(
      tester,
      preset: FormFactorPreset.tv,
      textScale: 2,
    );
    await _until(tester, 'D', episodeStopOf(1));
    await _until(tester, 'U', titleOrderStop);
    await _until(tester, 'R', titleSelectStop);
    final tools = tester.getRect(find.byType(EpisodeTools));
    final card = tester.getRect(findStop(episodeStopOf(1)));
    await press(tester, 'O');
    await page.settle();
    final bar = tester.getRect(find.byType(SelectionBar));
    expect(
      tester.getRect(findStop(episodeStopOf(1))).top - bar.top,
      moreOrLessEquals(card.top - tools.top, epsilon: .5),
    );
    final words = tester.renderObjectList<RenderParagraph>(
      find.descendant(
        of: find.byType(SelectionBar),
        matching: find.byType(RichText),
      ),
    );
    for (final text in words) {
      expect(
        text.textSize.height,
        lessThanOrEqualTo(text.size.height + .5),
        reason: text.text.toPlainText(),
      );
    }
  });

  group('with Reduce Motion nothing glides: it is there in the next frame', () {
    /// Where everything that scrolls stands now.
    List<double> places(WidgetTester tester) => [
      for (final state in tester.stateList<ScrollableState>(
        find.byType(Scrollable),
      ))
        state.position.pixels,
    ];

    /// That the next frame after [press] is the last one that moves anything.
    Future<void> expectAtOnce(
      WidgetTester tester,
      Future<void> Function() press, {
      required String reason,
    }) async {
      final before = places(tester);
      await press();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      final after = places(tester);
      expect(after, isNot(before), reason: '$reason: the probe moves it');
      await tester.pumpAndSettle();
      expect(places(tester), after, reason: reason);
    }

    testWidgets('TV: down to the episodes, and in the whole text', (
      tester,
    ) async {
      final series = skyLoaded(
        title: 'Hollow Peak',
        type: MultimediaContentType.series,
        episodes: episodesOf(45),
      );
      final loaded = LoadedTitle(
        series.item.copyWith(
          description: 'A town at the foot of a mountain that hums. ' * 60,
        ),
        series.origin,
      );
      final page = await openTitle(
        tester,
        loaded,
        preset: FormFactorPreset.tv,
        reduceMotion: true,
      );
      await page.land();
      await tester.pumpAndSettle();
      await _until(tester, 'U', titleReadMoreStop);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus(titleTextStop);
      await expectAtOnce(
        tester,
        () => press(tester, 'D'),
        reason: 'the whole text',
      );
      await press(tester, 'B');
      await tester.pumpAndSettle();
      await _until(tester, 'D', episodeStopOf(1));
      await expectAtOnce(
        tester,
        () => press(tester, 'DD'),
        reason: 'the episodes',
      );
    });

    testWidgets('a phone: another season is chosen, far along the row', (
      tester,
    ) async {
      final loaded = skyLoaded(
        title: 'Hollow Peak',
        type: MultimediaContentType.series,
        episodes: [
          for (var season = 1; season <= 20; season++)
            ...episodesOf(2, season: season),
        ],
      );
      final page = await openTitle(
        tester,
        loaded,
        window: const Size(390, 1600),
        reduceMotion: true,
      );
      await page.land();
      await tester.pumpAndSettle();
      final chips = find.byType(SeasonChips);
      final next = find.descendant(
        of: chips,
        matching: findStop(seasonStop(4)),
      );
      await expectAtOnce(
        tester,
        () => tester.tap(next),
        reason: 'the row of seasons',
      );
    });
  });
}
