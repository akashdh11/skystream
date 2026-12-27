// What the tests of Search's bar and of its provider picker share: the screen
// over a real controller that notes what it is told, and the finders of the
// bar's parts and of the picker's rows.
//
// The screen is hosted as the shell hosts it (pumpAppScreen), over a
// SearchSources whose answers the test gives, the test's views and a real
// LaneScheduler, a history that holds nothing and writes nothing, and 3A's TMDB
// client over a scripted network with no key, so typing asks TMDB nothing.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusGroup, FocusGroupKind, NfMenuRow, NfPickerPill;
import 'package:sky_extensions/sky_extensions.dart' show LaneLimits;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, findStop;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/application/search_view_state.dart';
import 'package:skystream/features/search/presentation/search_bar.dart';
import 'package:skystream/features/search/search.dart';

import '../../../support/app_golden.dart';
import '../../../support/search_fakes.dart';
import '../../developer/support/fakes.dart' show FakeNavigator;

/// Lanes wide enough that every search of a test runs at once.
const _wide = LaneLimits(js: 16, cloudstream: 16, http: 16);

/// The search history, holding nothing and writing nothing: these tests open no
/// database.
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

/// What the search's controller was told, in order.
final class BarTold {
  final texts = <String>[];
  final submits = <String>[];

  /// Each choice between Movies & Shows and Live TV, true for Live TV.
  final lives = <bool>[];

  /// The name of each provider chosen, null for all of them.
  final providers = <String?>[];
}

/// The real controller, which notes in [_told] what it is told before it does
/// it.
final class _Spy extends SearchScreenController {
  _Spy(this._told);

  final BarTold _told;

  @override
  void setText(String text) {
    _told.texts.add(text);
    super.setText(text);
  }

  @override
  void submit(String text) {
    _told.submits.add(text);
    super.submit(text);
  }

  @override
  void chooseLive({required bool live}) {
    _told.lives.add(live);
    super.chooseLive(live: live);
  }

  @override
  void chooseProvider(SearchableProvider? provider) {
    _told.providers.add(provider?.name);
    super.chooseProvider(provider);
  }
}

/// Pumps [screen], the search screen unless a case gives its own, over
/// [sources] and the views of [views], with TMDB's [tmdb], then lets the first
/// view arrive. Answers what the controller is told.
Future<BarTold> pumpSearchBar(
  WidgetTester tester, {
  FakeSearchSources? sources,
  required Stream<SearchableProviders> views,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
  KeylessTmdb? tmdb,
  Widget screen = const SearchScreen(),
}) async {
  final told = BarTold();
  await pumpAppScreen(
    tester,
    screen,
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ...searchOverrides(
        sources: sources ?? FakeSearchSources(),
        views: views,
        limits: _wide,
      ),
      appNavigatorProvider.overrideWithValue(FakeNavigator()),
      searchHistoryProvider.overrideWith(_NoHistory.new),
      (tmdb ?? KeylessTmdb()).override,
      searchScreenControllerProvider.overrideWith(() => _Spy(told)),
    ],
  );
  await tester.pump();
  return told;
}

/// Makes the window [size], in dp, on [preset]'s device.
Future<void> sizeWindow(
  WidgetTester tester,
  FormFactorPreset preset,
  Size size,
) async {
  tester.view.physicalSize = size * preset.devicePixelRatio;
  await tester.pump();
}

/// The bar's field: its editable text.
final Finder barField = find.descendant(
  of: findStop('search-field'),
  matching: find.byType(EditableText),
);

/// The pill of the stop [stop].
Finder barPill(String stop) =>
    find.ancestor(of: findStop(stop), matching: find.byType(NfPickerPill));

/// The menu's row at [index].
Finder menuRow(int index) => find.ancestor(
  of: findStop('menu.$index'),
  matching: find.byType(NfMenuRow),
);

/// The focus group [id] of [kind].
Finder groupOf(String id, FocusGroupKind kind) => find.byWidgetPredicate(
  (widget) => widget is FocusGroup && widget.id == id && widget.kind == kind,
  description: 'the focus group "$id" (${kind.name})',
);

/// The picker's list.
final Finder pickerList = groupOf('search-picker', FocusGroupKind.list);

/// The picker's row at [index] of those it shows.
Finder pickerRow(int index) => find.ancestor(
  of: findStop('search-picker.$index'),
  matching: find.byType(NfMenuRow),
);

/// The picker's field: its editable text.
final Finder pickerField = find.descendant(
  of: findStop('search-picker.field'),
  matching: find.byType(EditableText),
);

/// The rows the picker shows, top to bottom.
List<NfMenuRow> pickerRows(WidgetTester tester) => tester
    .widgetList<NfMenuRow>(
      find.descendant(of: pickerList, matching: find.byType(NfMenuRow)),
    )
    .toList();

/// The labels of the rows the picker shows.
List<String> pickerLabels(WidgetTester tester) => [
  for (final row in pickerRows(tester)) row.label,
];

/// The labels of the picker's checked rows.
List<String> pickerChecked(WidgetTester tester) => [
  for (final row in pickerRows(tester))
    if (row.selected ?? false) row.label,
];

/// The bar.
SearchQueryBar barOf(WidgetTester tester) =>
    tester.widget<SearchQueryBar>(find.byType(SearchQueryBar));

/// The container the bar reads.
ProviderContainer barContainer(WidgetTester tester) =>
    ProviderScope.containerOf(
      tester.element(find.byType(SearchQueryBar)),
      listen: false,
    );

/// The view state as it stands.
SearchViewState barState(WidgetTester tester) =>
    barContainer(tester).read(searchScreenControllerProvider);

/// The controller, the noting one.
SearchScreenController barController(WidgetTester tester) =>
    barContainer(tester).read(searchScreenControllerProvider.notifier);

/// The label the pill of [stop] draws.
String pillLabel(WidgetTester tester, String stop) =>
    tester.widget<NfPickerPill>(barPill(stop)).label;
