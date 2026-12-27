/// Explore's search over the app's real router, and what a case of its page answers
/// and reads (plan 3S, Task 3S-11).
library;

import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show BaseCacheManager;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show AppDestination, ExploreSearchGrid;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, findStop;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/browse/grid_page_body.dart';
import 'package:skystream/common/browse/grid_sources.dart'
    show gridSourceProvider;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/metadata/explore_suggestions.dart'
    show exploreSuggesterProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/features/explore/explore.dart';

import '../../../app/support/test_preferences.dart';
import '../../../support/grid_fakes.dart';
import '../../../support/pump_router_app.dart';
import 'explore_search_fakes.dart';

/// The page's field: its editable text.
final Finder searchField = find.descendant(
  of: findStop('search-field'),
  matching: find.byType(EditableText),
);

/// The page's list of cards, built onstage or under the lines.
final Finder searchGrid = find.byType(GridPageBody, skipOffstage: false);

String typedIn(WidgetTester tester) =>
    tester.widget<EditableText>(searchField).controller.text;

bool fieldHasFocus(WidgetTester tester) =>
    tester.widget<EditableText>(searchField).focusNode.hasFocus;

/// How far the grid is scrolled.
double gridOffset(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: searchGrid,
            matching: find.byType(Scrollable, skipOffstage: false),
            skipOffstage: false,
          )
          .first,
    )
    .position
    .pixels;

/// Explore's search over the router, and what a case answers and reads.
final class SearchRig {
  SearchRig(this.tester, this.history, {List<BrowseItem>? suggestions})
    : suggester = FakeSuggester(always: suggestions);

  final WidgetTester tester;
  final HistoryLog history;
  final FakeSuggester suggester;
  late final RouterHarness app;

  /// The source of each query's grid, made as the grid is.
  final sources = <String, FakeGridSource>{};

  /// The targets whose sources were made, in order.
  final targets = <ExploreSearchGrid>[];

  List<Override> get overrides => [
    searchHistoryProvider.overrideWith(() => LoggedHistory(history)),
    exploreSuggesterProvider.overrideWithValue(suggester.call),
    gridSourceProvider.overrideWith((ref, target) {
      final search = target as ExploreSearchGrid;
      targets.add(search);
      return sources.putIfAbsent(search.query, FakeGridSource.new);
    }),
  ];

  /// Opens the page over Explore, as its header does.
  Future<void> open() async {
    unawaited(app.container.read(appNavigatorProvider).openExploreSearch());
    await tester.pumpAndSettle();
    expect(find.byType(ExploreSearchPage), findsOneWidget);
  }

  Future<void> goTab(AppDestination tab) async {
    app.container.read(appNavigatorProvider).goTab(tab);
    await tester.pumpAndSettle();
  }

  /// Types [text], and waits until its suggestions are asked for.
  Future<void> type(String text) async {
    await tester.enterText(searchField, text);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
  }

  /// Whether a keyboard with keys is used, whose Enter comes as a key too.
  bool keys = false;

  /// The keyboard's Search key, or Enter: the field's own action.
  Future<void> pressSearch() async {
    if (keys) await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
  }

  /// Answers the last page asked of [query]'s grid.
  Future<void> answer(
    String query,
    List<BrowseItem> items, {
    bool more = false,
  }) async {
    sources[query]!.fetches.last.answer(items, more: more);
    await settleGridPage(tester);
  }

  /// Searches for [query] and answers it with [count] titles.
  Future<void> search(String query, {int count = 60}) async {
    await tester.enterText(searchField, query);
    await pressSearch();
    await answer(query, gridItems(count));
  }

  Future<void> systemBack() async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }
}

Future<SearchRig> openSearch(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  List<String> recents = const [],
  List<BrowseItem>? suggestions,
  String mode = 'tmdb',
  Size? size,
  TextDirection textDirection = TextDirection.ltr,
  List<Override> overrides = const [],
  BaseCacheManager? pictures,
}) async {
  final search = SearchRig(
    tester,
    HistoryLog(recents),
    suggestions: suggestions,
  );
  search.app = await pumpRouterApp(
    tester,
    preset: preset,
    location: '/explore',
    textDirection: textDirection,
    pictures: pictures,
    overrides: [
      ...search.overrides,
      ...overrides,
      preferencesProvider.overrideWithValue(
        await testPreferences({PrefKeys.exploreMode.name: mode}),
      ),
    ],
  );
  if (size != null) {
    tester.view.physicalSize = size * tester.view.devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
  }
  await tester.pumpAndSettle();
  await search.open();
  return search;
}
