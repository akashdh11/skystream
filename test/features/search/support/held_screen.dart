// The search screen over a query that the case holds (plan 3I, Task 3I-7b): the
// sections stand as it says, whatever the fan-out would make of them, in a
// window, a language and a text scale of its own.
//
// Every provider and title is made up.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusMemory, NfStatusChip, NfToastHost;
import 'package:sky_data/sky_data.dart' show BookmarkStore;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, expectFocus;
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/common/search/search_results.dart'
    show SearchResultsState;
import 'package:skystream/features/search/presentation/search_section_view.dart';
import 'package:skystream/features/search/search.dart';

import '../../../support/app_golden.dart';
import '../../../support/search_fakes.dart';
import '../../developer/support/fakes.dart' show FakeNavigator;
import 'held_search.dart';

/// The search history, holding nothing and writing nothing.
final class _NoHistory extends SearchHistory {
  @override
  Stream<List<String>> build() => Stream.value(const []);

  @override
  Future<void> add(String query) async {}

  @override
  Future<void> remove(String query) async {}

  @override
  Future<void> clear() async {}
}

/// The bookmarks, which nothing here asks for.
final class _NoBookmarks extends Fake implements BookmarkStore {}

/// [count] providers, "Provider 1" on, in source order.
List<SearchableProvider> madeUpProviders(int count) => [
  for (var at = 1; at <= count; at++)
    skyEntry('com.p${'$at'.padLeft(3, '0')}', name: 'Provider $at'),
];

/// Pumps the search screen over [query], of [providers], laid out like
/// [preset], or in a window of [size] of that device, at [textScale], in
/// [locale].
Future<void> pumpHeldSearch(
  WidgetTester tester, {
  required List<SearchableProvider> providers,
  required SearchResultsState query,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Size? size,
  double textScale = 1,
  Locale? locale,
  bool reduceMotion = false,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final views = StreamController<SearchableProviders>.broadcast();
  addTearDown(() => unawaited(views.close()));
  await pumpAppScreen(
    tester,
    const NfToastHost(
      suppressed: AlwaysStoppedAnimation<bool>(false),
      child: SearchScreen(),
    ),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ...searchOverrides(sources: FakeSearchSources(), views: views.stream),
      heldSearch,
      appNavigatorProvider.overrideWithValue(FakeNavigator()),
      bookmarkStoreProvider.overrideWithValue(_NoBookmarks()),
      searchHistoryProvider.overrideWith(_NoHistory.new),
      KeylessTmdb().override,
    ],
  );
  if (size != null) {
    tester.view.physicalSize = size * preset.devicePixelRatio;
  }
  await tester.pump();
  views.add(viewOf(providers));
  await tester.pump();
  await holdSearch(tester, query);
}

/// The results' one scroll view.
final Finder heldList = find.byKey(const ValueKey<String>('search-sections'));

/// The results' scroll position.
ScrollPosition heldPosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(of: heldList, matching: find.byType(Scrollable)).first,
    )
    .position;

/// The chip of [entry], in view or not.
Finder heldChip(SearchableProvider entry) => find.byWidgetPredicate(
  (widget) => widget is NfStatusChip && widget.label == entry.name,
  description: 'the chip of ${entry.name}',
  skipOffstage: false,
);

/// The section of [entry], in view or not.
Finder heldSectionOf(SearchableProvider entry) => find.byWidgetPredicate(
  (widget) =>
      widget is SearchSectionView && widget.section.provider.id == entry.id,
  description: 'the section of ${entry.name}',
  skipOffstage: false,
);

/// Focuses the stop [stop] of the screen, as a key would.
Future<void> focusHeld(WidgetTester tester, String stop) async {
  final screen = tester.element(find.byType(SearchScreen));
  expect(
    FocusEngine.of(screen).focusStop(FocusMemory.routeKeyOf(screen), stop),
    isTrue,
    reason: stop,
  );
  await tester.pumpAndSettle();
  expectFocus(stop);
}
