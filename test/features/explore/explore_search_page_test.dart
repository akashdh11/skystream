// Explore's search, its page (plan 3S, Task 3S-11, decisions 26 to 28 and Q1):
// by touch, by mouse and by a keyboard. What it opens with, the lines, a
// submit's grid, nothing found and a failure, Back's steps, what stays over a
// title page and a tab switch, the history it shares with Search, and 200 %
// text.
//
// Every case but the goldens runs the app's real router (pumpRouterApp), the
// page pushed over Explore as its header pushes it. The history and the
// suggestions are in memory (support/explore_search_fakes.dart), and each
// query's grid is a FakeGridSource of its own, whose pages the case answers.
// The goldens skip off Linux (skipGoldens), and none is committed. Every
// title, word and address is made up.
library;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfBottomPill,
        NfPosterCard,
        NfSpinner,
        NfTopPill,
        nfCaps;
import 'package:sky_core/sky_core.dart' show AppDestination, ExploreSearchGrid;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, skipGoldens;
import 'package:skystream/common/browse/grid_source.dart' show GridFetchFailed;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show searchableProvidersProvider;
import 'package:skystream/common/metadata/explore_feed.dart'
    show exploreFeedProvider;
import 'package:skystream/common/metadata/explore_words.dart' show ExploreMode;
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/explore/explore.dart';
import 'package:skystream/features/search/search.dart' show SearchScreen;
import 'package:skystream/features/title/title.dart' show TitleScreen;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../../support/grid_fakes.dart';
import '../../support/page_names.dart';
import '../../support/search_fakes.dart' show skyEntry, viewOf;
import '../../support/system_back.dart';
import '../../support/test_logging.dart' show expectLogHoldsNone;
import 'support/explore_fakes.dart';
import 'support/explore_search_fakes.dart';
import 'support/explore_search_rig.dart';

final _en = lookupAppLocalizations(const Locale('en'));

/// A computer's window that has the page's narrow form.
const _narrow = Size(700, 800);

final Finder _back = findStop('explore-search-back');

Finder _recent(int index) => findStop('search-panel.recent.$index');

Finder _suggestion(int index) => findStop('search-panel.suggestion.$index');

void main() {
  group('opens', () {
    testWidgets('with the field in focus, the keyboard up, the recents under '
        'it, and no pill', (tester) async {
      final search = await openSearch(tester, recents: ['harbor', 'meadow']);
      expect(fieldHasFocus(tester), isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(find.text(_en.searchHint), findsOneWidget);
      expect(find.text(nfCaps(_en.recentSearches)), findsOneWidget);
      expect(find.text('harbor'), findsOneWidget);
      expect(find.text('meadow'), findsOneWidget);
      expect(find.byType(NfBottomPill).hitTestable(), findsNothing);
      expect(search.suggester.asks, isEmpty);
      expect(search.targets, isEmpty);
      // The magnifier is the field's own, and nothing is behind the field.
      expect(
        tester.getRect(findStop('search-field')).right,
        greaterThan(
          tester.view.physicalSize.width / tester.view.devicePixelRatio - 40,
        ),
      );
    });

    testWidgets('by its name for a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await openSearch(tester);
      expect(routeNames(), [_en.search]);
      semantics.dispose();
    });

    testWidgets('over the source Explore shows, with the same hint in each', (
      tester,
    ) async {
      for (final mode in ['tmdb', 'anime', 'stremio']) {
        final search = await openSearch(tester, mode: mode);
        expect(find.text(_en.searchHint), findsOneWidget, reason: mode);
        await search.type('harbor');
        expect(
          search.suggester.asks.single.search,
          ExploreSearchGrid(mode, 'harbor'),
        );
        await search.pressSearch();
        expect(search.targets.single, ExploreSearchGrid(mode, 'harbor'));
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    });
  });

  group('the lines', () {
    testWidgets('a suggestion says its title, what it is and its year, under a '
        'spinner while the request runs, and opens its title', (tester) async {
      final search = await openSearch(tester, recents: ['harbor lights']);
      await search.type('harbor');
      expect(find.byType(NfSpinner), findsOneWidget);
      expect(find.text('harbor lights'), findsOneWidget);
      search.suggester.asks.single.answer(gridItems(3));
      await tester.pumpAndSettle();
      expect(find.byType(NfSpinner), findsNothing);
      expect(find.text(nfCaps(_en.searchSuggestions)), findsOneWidget);
      for (final text in ['Title 1', nfCaps(_en.movie), '2001']) {
        expect(
          find.descendant(of: _suggestion(1), matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }

      await tester.tap(_suggestion(1));
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsOneWidget);
      expect(search.history.added, ['Title 1']);
      expect(search.targets, isEmpty, reason: 'no search was run');

      await search.systemBack();
      expect(find.byType(TitleScreen), findsNothing);
      expect(typedIn(tester), 'harbor');
      expect(_suggestion(2), findsOneWidget);
      expect(search.suggester.asks, hasLength(1));
    });

    testWidgets('a suggestion opened by touch puts the keyboard away, and Back '
        'shows the lines without it', (tester) async {
      final search = await openSearch(tester, suggestions: gridItems(3));
      await search.type('harbor');
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tap(_suggestion(1));
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsOneWidget);
      await search.systemBack();
      expect(find.byType(TitleScreen), findsNothing);
      expect(_suggestion(1), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(fieldHasFocus(tester), isFalse);

      // The field's × then puts the person into it, the keyboard up, over the
      // recents, the opened title first.
      await tester.tap(findStop('search-field.clear'));
      await tester.pumpAndSettle();
      expect(typedIn(tester), isEmpty);
      expect(fieldHasFocus(tester), isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(
        find.descendant(of: _recent(0), matching: find.text('Title 1')),
        findsOneWidget,
      );
    });

    testWidgets('words that nothing matches say so, in place of the lines', (
      tester,
    ) async {
      final search = await openSearch(tester, recents: ['meadow']);
      await search.type('zzzz');
      expect(find.text(_en.exploreSearchNone), findsNothing);
      search.suggester.asks.single.answer(const []);
      await tester.pumpAndSettle();
      expect(find.text(_en.exploreSearchNone), findsOneWidget);
      await search.type('mead');
      search.suggester.asks.last.answer(const []);
      await tester.pumpAndSettle();
      expect(find.text('meadow'), findsOneWidget);
      expect(find.text(_en.exploreSearchNone), findsNothing);
    });

    testWidgets('a recent is searched for with a tap, and × and Clear take '
        'them from the history Search shares', (tester) async {
      final search = await openSearch(
        tester,
        recents: ['harbor', 'meadow', 'lantern'],
        // Search shows its recents once it has a provider to ask.
        overrides: [
          searchableProvidersProvider.overrideWith(
            (ref) => Stream.value(viewOf([skyEntry('com.zeta')])),
          ),
        ],
      );
      await tester.tap(findStop('search-panel.recent.1.remove'));
      await tester.pumpAndSettle();
      expect(search.history.entries, ['harbor', 'lantern']);
      expect(_recent(2), findsNothing);

      await tester.tap(_recent(1));
      await tester.pump();
      expect(typedIn(tester), 'lantern');
      expect(search.history.entries, ['lantern', 'harbor']);
      expect(search.targets.single.query, 'lantern');
      await search.answer('lantern', gridItems(4));
      expect(tester.testTextInput.isVisible, isFalse);

      // Search reads the same history.
      await search.goTab(AppDestination.search);
      expect(find.byType(SearchScreen), findsOneWidget);
      await tester.tap(searchField);
      await tester.pumpAndSettle();
      expect(_recent(0), findsOneWidget);
      expect(find.text('lantern'), findsOneWidget);
      await search.goTab(AppDestination.explore);

      await tester.tap(searchField);
      await tester.pumpAndSettle();
      await tester.enterText(searchField, '');
      await tester.pumpAndSettle();
      await tester.tap(findStop('search-panel.clear'));
      await tester.pumpAndSettle();
      expect(find.text(_en.searchClearRecentsTitle), findsOneWidget);
      await tester.tap(find.text(_en.searchClearRecents).last);
      await tester.pumpAndSettle();
      expect(search.history.entries, isEmpty);
      expect(_recent(0), findsNothing);
    });

    testWidgets('the last line can be brought above the keyboard', (
      tester,
    ) async {
      final search = await openSearch(tester, suggestions: gridItems(10));
      await search.type('harbor');
      const keyboard = 320.0;
      tester.view.viewInsets = FakeViewPadding(
        bottom: keyboard * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        _suggestion(9),
        find.byKey(const PageStorageKey<String>('explore-search-lines')),
        const Offset(0, -120),
      );
      await tester.drag(
        find.byKey(const PageStorageKey<String>('explore-search-lines')),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      final screen =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(
        tester.getRect(_suggestion(9)).bottom,
        lessThanOrEqualTo(screen - keyboard),
      );
    });
  });

  group('a submit', () {
    testWidgets('from the Search key shows the grid, writes the history and '
        'puts the keyboard away', (tester) async {
      final search = await openSearch(tester);
      await search.type('harbor');
      await search.pressSearch();
      expect(search.history.entries, ['harbor']);
      expect(search.suggester.asks.single.scope.isCancelled, isTrue);
      expect(search.sources['harbor']!.requests.single.page, 0);
      await search.answer('harbor', gridItems(8));
      expect(find.byType(NfPosterCard), findsWidgets);
      expect(fieldHasFocus(tester), isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(typedIn(tester), 'harbor');

      // A blank field searches for nothing.
      await tester.tap(searchField);
      await tester.enterText(searchField, '  ');
      await search.pressSearch();
      expect(search.history.entries, ['harbor']);
      expect(search.targets, hasLength(1));
    });

    testWidgets('with a keyboard leaves focus in the field, and Down goes on '
        'to the first title', (tester) async {
      final search = await openSearch(
        tester,
        preset: FormFactorPreset.desktop,
        size: _narrow,
      );
      search.keys = true;
      await search.type('  ');
      await search.pressSearch();
      expectFocus('search-field');
      expect(search.targets, isEmpty, reason: 'a blank field');
      await search.search('harbor');
      expectFocus('search-field');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(focusedStopId(), startsWith('explore-search-grid'));
    });

    testWidgets('that finds nothing says so, and what to do', (tester) async {
      final search = await openSearch(tester);
      await search.search('harbor', count: 0);
      expect(find.text(_en.exploreSearchNone), findsOneWidget);
      expect(find.text(_en.exploreSearchNoneHint), findsOneWidget);
      expect(search.history.entries, ['harbor']);
    });

    testWidgets("that fails has the grid's Retry, and the same words "
        'submitted again ask again too', (tester) async {
      final search = await openSearch(tester);
      await tester.enterText(searchField, 'harbor');
      await search.pressSearch();
      final source = search.sources['harbor']!;
      source.fetches.last.fail(const GridFetchFailed(FailureReason.other));
      await settleGridPage(tester);
      expect(find.text(_en.exploreSearchNone), findsNothing);
      await tester.tap(findStop('explore-search-retry'));
      await tester.pump();
      expect([for (final r in source.requests) r.page], [0, 0]);
      source.fetches.last.fail(const GridFetchFailed(FailureReason.other));
      await settleGridPage(tester);

      await tester.tap(searchField);
      await tester.pumpAndSettle();
      await search.pressSearch();
      expect([for (final r in source.requests) r.page], [0, 0, 0]);
      await search.answer('harbor', gridItems(3));
      expect(find.byType(NfPosterCard), findsNWidgets(3));

      // Found, the same words show the grid they have.
      await tester.tap(searchField);
      await tester.pumpAndSettle();
      await search.pressSearch();
      await settleGridPage(tester);
      expect(source.requests, hasLength(3));
      expect(find.byType(NfPosterCard), findsNWidgets(3));
    });

    testWidgets('of other words starts at the top of a grid of its own', (
      tester,
    ) async {
      final search = await openSearch(tester);
      await search.search('harbor');
      await tester.drag(searchGrid, const Offset(0, -700));
      await tester.pumpAndSettle();
      expect(gridOffset(tester), greaterThan(300));
      await tester.tap(searchField);
      await tester.pumpAndSettle();
      await search.search('meadow');
      expect(gridOffset(tester), 0);
      expect(search.targets.last.query, 'meadow');
    });
  });

  testWidgets('with keys, Search in the header opens it with no pill over it, '
      'and Back gives focus to Search again', (tester) async {
    // Films with a key, so the header has Search.
    final search = await openSearch(
      tester,
      preset: FormFactorPreset.desktop,
      overrides: [
        exploreFeedProvider.overrideWith(
          () => FixedExploreFeed(
            exploreLive(
              tmdb: exploreModeFeed(
                ExploreMode.tmdb,
                rows: {0: exploreTmdbRow(6)},
              ),
            ),
          ),
        ),
      ],
    );
    await search.systemBack();
    expect(search.app.location, '/explore');
    expect(find.byType(NfTopPill).hitTestable(), findsOneWidget);

    final header = tester.element(findStop('explore-search'));
    expect(
      FocusEngine.of(header)
          .focusStop(FocusMemory.routeKeyOf(header), 'explore-search'),
      isTrue,
    );
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(search.app.location, '/explore/search');
    expect(find.byType(NfTopPill).hitTestable(), findsNothing);
    expectFocus('search-field');

    await search.systemBack();
    expect(search.app.location, '/explore');
    expectFocus('explore-search');
  });

  testWidgets(
    'on a desktop a click on Search opens it with the field in focus, '
    'ready to type',
    (tester) async {
      final search = await openSearch(
        tester,
        preset: FormFactorPreset.desktop,
        overrides: [
          exploreFeedProvider.overrideWith(
            () => FixedExploreFeed(
              exploreLive(tmdb: exploreModeFeed(ExploreMode.tmdb)),
            ),
          ),
        ],
      );
      await search.systemBack();
      await tester.tap(findStop('explore-search'));
      await tester.pumpAndSettle();
      expect(search.app.location, '/explore/search');
      expectFocus('search-field');
      tester.testTextInput.enterText('harbor');
      await tester.pump();
      expect(
        tester.widget<EditableText>(searchField).controller.text,
        'harbor',
      );
    },
  );

  group('Back', () {
    testWidgets('goes from the lines to the grid they cover, then to Explore, '
        'by both ways of the system and by the arrow', (tester) async {
      for (final way in [...SystemBack.values, null]) {
        final search = await openSearch(tester);
        Future<void> back() async {
          if (way != null) return way.go(tester);
          await tester.tap(_back);
          await tester.pumpAndSettle();
        }

        await search.search('harbor');
        await tester.drag(searchGrid, const Offset(0, -500));
        await tester.pumpAndSettle();
        final place = gridOffset(tester);
        await tester.tap(searchField);
        await tester.pumpAndSettle();
        await search.type('harbor li');
        expect(find.byType(NfPosterCard), findsNothing);

        await back();
        expect(search.app.location, '/explore/search', reason: '$way');
        expect(typedIn(tester), 'harbor');
        expect(find.byType(NfPosterCard), findsWidgets);
        expect(gridOffset(tester), place);
        expect(search.sources['harbor']!.requests, hasLength(1));

        await back();
        expect(search.app.location, '/explore', reason: '$way');
        expect(search.app.exits, 0);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    });

    testWidgets('that puts the keyboard away leaves the lines as they are, and '
        'the next goes on from them', (tester) async {
      final search = await openSearch(tester, suggestions: gridItems(3));
      await search.search('harbor');
      await tester.tap(searchField);
      await tester.pumpAndSettle();
      await search.type('harbor li');
      // The system takes this Back itself, and the app hears only that the
      // keyboard has gone.
      tester.testTextInput.closeConnection();
      await tester.pumpAndSettle();
      expect(typedIn(tester), 'harbor li');
      expect(_suggestion(2), findsOneWidget);
      await search.systemBack();
      expect(typedIn(tester), 'harbor');
      expect(find.byType(NfPosterCard), findsWidgets);
      expect(search.app.location, '/explore/search');
    });

    testWidgets('by Esc takes the same steps', (tester) async {
      final search = await openSearch(
        tester,
        preset: FormFactorPreset.desktop,
        size: _narrow,
      );
      await search.search('harbor');
      await search.type('harbor li');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(typedIn(tester), 'harbor');
      expect(find.byType(NfPosterCard), findsWidgets);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(search.app.location, '/explore');
    });

    testWidgets('from the lines alone goes to Explore, and the next search '
        'starts empty', (tester) async {
      final search = await openSearch(tester);
      await search.type('harbor');
      await search.systemBack();
      expect(search.app.location, '/explore');
      expect(search.suggester.asks.single.scope.isCancelled, isTrue);
      await search.open();
      expect(typedIn(tester), isEmpty);
      expect(fieldHasFocus(tester), isTrue);
    });
  });

  group('stays', () {
    testWidgets('over a title page and a tab switch: the grid at its place, '
        'and nothing asked again', (tester) async {
      final search = await openSearch(tester);
      await search.search('harbor');
      await tester.drag(searchGrid, const Offset(0, -500));
      await tester.pumpAndSettle();
      final place = gridOffset(tester);
      expect(place, greaterThan(200));

      final card = find.byType(NfPosterCard).hitTestable().first;
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsOneWidget);
      await search.systemBack();
      expect(gridOffset(tester), place);

      await search.goTab(AppDestination.library);
      expect(find.byType(ExploreSearchPage), findsNothing);
      await search.goTab(AppDestination.explore);
      expect(search.app.location, '/explore/search');
      expect(gridOffset(tester), place);
      expect(typedIn(tester), 'harbor');
      expect(fieldHasFocus(tester), isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(search.sources['harbor']!.requests, hasLength(1));
    });

    testWidgets('over a tab switch: what was typed, and its lines', (
      tester,
    ) async {
      final search = await openSearch(
        tester,
        recents: ['harbor lights'],
        suggestions: gridItems(3),
      );
      await search.type('harbor');
      await search.goTab(AppDestination.library);
      await search.goTab(AppDestination.explore);
      expect(typedIn(tester), 'harbor');
      expect(find.text('harbor lights'), findsOneWidget);
      expect(_suggestion(2), findsOneWidget);
      expect(fieldHasFocus(tester), isFalse, reason: 'no keyboard comes up');
      await tester.pump(const Duration(seconds: 1));
      expect(search.suggester.asks, hasLength(1));
    });
  });

  testWidgets('no word typed reaches a log or a location', (tester) async {
    talker.cleanHistory();
    final search = await openSearch(tester);
    await search.type('quietlantern');
    await search.pressSearch();
    search.sources['quietlantern']!.fetches.last.fail(
      const GridFetchFailed(FailureReason.other),
    );
    await settleGridPage(tester);
    expect(search.app.router.state.uri.toString(), '/explore/search');
    expectLogHoldsNone(['quietlantern']);
  });

  testWidgets('at 200 % text, in both directions, nothing overflows and every '
      'line can be reached', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final direction in TextDirection.values) {
      final search = await openSearch(
        tester,
        textDirection: direction,
        recents: ['harbor and a long line of words that is cut'],
        suggestions: gridItems(10),
      );
      await search.type('harbor');
      expect(tester.takeException(), isNull);
      await tester.dragUntilVisible(
        _suggestion(9),
        find.byKey(const PageStorageKey<String>('explore-search-lines')),
        const Offset(0, -200),
      );
      expect(tester.takeException(), isNull);
      await search.pressSearch();
      await search.answer('harbor', const []);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });

  group('goldens', () {
    // Last in the file: once loaded, the app's fonts stay for its other cases.
    setUpAll(loadAppTestFonts);

    Future<SearchRig> page(
      WidgetTester tester,
      FormFactorPreset preset, {
      String? text,
    }) async {
      final search = SearchRig(
        tester,
        HistoryLog(['harbor', 'quiet field', 'meadow']),
        suggestions: gridItems(6),
      );
      await pumpAppScreen(
        tester,
        const ExploreSearchPage(),
        preset: preset,
        overrides: [
          ...search.overrides,
          preferencesProvider.overrideWithValue(await testPreferences({})),
        ],
      );
      await tester.pumpAndSettle();
      if (text != null) await search.type(text);
      await tester.pumpAndSettle();
      return search;
    }

    testWidgets('golden: explore search, typing, phonePortrait', (
      tester,
    ) async {
      await page(tester, FormFactorPreset.phonePortrait, text: 'ha');
      await expectLater(
        find.byType(ExploreSearchPage),
        matchesGoldenFile('goldens/explore_search_typing_phonePortrait.png'),
      );
    }, skip: skipGoldens);

    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
    ]) {
      testWidgets('golden: explore search, empty, ${preset.name}', (
        tester,
      ) async {
        await page(tester, preset);
        await expectLater(
          find.byType(ExploreSearchPage),
          matchesGoldenFile('goldens/explore_search_empty_${preset.name}.png'),
        );
      }, skip: skipGoldens);

      testWidgets('golden: explore search, results, ${preset.name}', (
        tester,
      ) async {
        final search = await page(tester, preset);
        await search.search('harbor', count: 30);
        await expectLater(
          find.byType(ExploreSearchPage),
          matchesGoldenFile(
            'goldens/explore_search_results_${preset.name}.png',
          ),
        );
      }, skip: skipGoldens);
    }

    testWidgets('golden: explore search, nothing found, phonePortrait', (
      tester,
    ) async {
      final search = await page(tester, FormFactorPreset.phonePortrait);
      await search.search('harbor', count: 0);
      await expectLater(
        find.byType(ExploreSearchPage),
        matchesGoldenFile('goldens/explore_search_none_phonePortrait.png'),
      );
    }, skip: skipGoldens);
  });
}
