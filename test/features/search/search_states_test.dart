// Plan 3G (Task 3G-13; Rulings 3G-15, 3G-17, 3G-56, 3G-65, 3G-89, 3G-90 and
// 3G-91; R3-62, R3-72, rule 5 and rule 6): Search's states, and the check
// section.
//
// - **The states,** each the kit's empty state claiming no focus of its own:
//   - idle with no recents and no suggestions: "Search your providers", the
//     search icon;
//   - none: "No results for “q”"; scoped, its primary Search all providers
//     (`search-all`) widens the query to All;
//   - failed: "Search didn't work", its body the line every failed or
//     cut-short section in scope gives, else none, its primary Retry
//     (`search-again`) running the failed sections again while one of them
//     can be asked, its provider not away, or else, with every one away or
//     with no section in scope, as after a view that failed before any
//     value, submitting the query again through the screen's submit;
//   - none and failed while the site of a section in scope needs the person:
//     "Waiting for a site check", no error and no Retry, which could not help
//     before the check; narrowed, its primary Search all providers;
//   - offline: "You're offline", Home's, with Retry (`search-again`);
//   - no extensions and safe start: 2J's, Go to Extensions on
//     `search-extensions`.
//
//   none, failed and offline draw in the results under the chips band and
//   the summary, which stay while a section is in scope; with none in scope
//   (Ruling 3G-87) neither shows, and the state draws at the band's place.
//   idle, no extensions and safe start draw in the screen's body. The
//   screen's InitialFocus names the field, on a TV too since plan 3T (Ruling
//   3T-8), never the state's primary: off a TV no state takes focus.
// - **The check section** (plan 3I, decisions 9 and 12 to 14), between the
//   summary and the sections while a site's row stands: one box, closed at
//   first and by each new search, of a line, Verify (`search-checks.verify`;
//   Verify all with two) and a chevron (`search-checks.sites`) that shows the
//   sites' rows, each with its own Verify (`search-checks.<i>`) and Ask again
//   (`search-checks.ask-<i>`). A site that cleared has its sections asked
//   again and keeps its row. While a site is being checked, its sections with
//   no titles still search, to the eye, and their chips say "site check". A
//   Verify that goes under focus leaves focus on the chevron, the whole box on
//   the first card. It is as high as the results count it, on every device,
//   and at rest nothing schedules a frame. The box's own file
//   (site_checks_box_test) has its line, its rows, its words and its keys.
// - **The anchor:** while the view's top lies above the sections, with no
//   section focused, the box, a site more in it, and a section a chip's
//   Retry brings back show, what is in view above them stays, and the
//   sections move down; past the sections' top what the check section does
//   above the view moves nothing in view.
//
// The screen is hosted as the shell hosts it (pumpAppScreen), under a toast
// host, over a SearchSources whose answers the test gives, the test's views
// and a real LaneScheduler (test/support/search_fakes.dart), host checks the
// case sets (FakeSearchHostChecks), a history that holds nothing and writes
// nothing, and 3A's TMDB client over a scripted network with no key
// (KeylessTmdb), so typing asks TMDB nothing and nothing is suggested. The
// controller is the real one, which notes what the screen asks of it. The
// states the fan-out never makes are given to the search's holder by the case.
// A check's query is submitted at a fixed time, so the host checks the case
// sets count for it. The TV's case shows the screen over a view already
// heard, and kept listened to as the app's holder keeps it, and a state the
// case gave the holder first, as at a tab's return, so the screen's entry
// sees the state. Right to left is Arabic (1E Ruling 30). The goldens skip
// off Linux (skipGoldens); the Ubuntu VM draws them, and none is committed.
// Every provider, title, host and address is made up.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        InitialFocus,
        NfButton,
        NfEmptyState,
        NfIcons,
        NfStatusChip,
        NfStatusChipKind,
        NfToastHost;
import 'package:sky_core/sky_core.dart' show ExtensionSystem, SettingsPage;
import 'package:sky_extensions/sky_extensions.dart'
    show
        ExtensionCancelled,
        ExtensionNeedsPerson,
        ExtensionNetworkFailed,
        ExtensionTimedOut,
        LaneLimits;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, skipGoldens;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState, hostChecksProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSectionStatus;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/net/sign_in_probe.dart'
    show signInProbeProvider;
import 'package:skystream/common/search/search_checks.dart';
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/common/search/search_results.dart';
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/common/search/search_scope.dart';
import 'package:skystream/common/widgets/site_checks_box.dart'
    show SiteChecksBox;
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/application/search_view_state.dart';
import 'package:skystream/features/search/presentation/search_checks_view.dart'
    show SearchChecksSize, SearchChecksView;
import 'package:skystream/features/search/presentation/search_section_view.dart';
import 'package:skystream/features/search/presentation/search_states.dart'
    show SearchStateView, searchStateStopsOf;
import 'package:skystream/features/search/presentation/search_status.dart'
    show SearchHead, SearchStatusLine;
import 'package:skystream/features/search/search.dart';

import '../../support/app_golden.dart';
import '../../support/fake_connection.dart';
import '../../support/fake_sign_in_probe.dart';
import '../../support/search_fakes.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/held_search.dart';

/// Lanes wide enough that every search of a test runs at once.
const _wide = LaneLimits(js: 16, cloudstream: 16, http: 16);

/// The search history, holding nothing and writing nothing: no recents, and
/// no database opened.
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

/// [_NoHistory] as the search history.
final _noHistory = searchHistoryProvider.overrideWith(_NoHistory.new);

/// What the screen asked of the controller, as [_Spy] notes it.
final class _Told {
  /// Each query submitted, in order.
  final submits = <String>[];

  /// Each provider chosen, null for all, in order.
  final providers = <SearchableProvider?>[];

  /// How many times the failed sections were run again.
  var retries = 0;

  /// Each host verified, in order.
  final verifies = <String>[];

  /// How many times every host was verified.
  var verifiedAll = 0;
}

/// The real controller, which notes in [_told] what the screen asks of it
/// before it does it.
final class _Spy extends SearchScreenController {
  _Spy(this._told);

  final _Told _told;

  @override
  void submit(String text) {
    _told.submits.add(text);
    super.submit(text);
  }

  @override
  void chooseProvider(SearchableProvider? provider) {
    _told.providers.add(provider);
    super.chooseProvider(provider);
  }

  @override
  void retryFailed() {
    _told.retries++;
    super.retryFailed();
  }

  @override
  Future<bool> verify(String host) {
    _told.verifies.add(host);
    return super.verify(host);
  }

  @override
  Future<void> verifyAll({required Future<bool> Function() stands}) {
    _told.verifiedAll++;
    return super.verifyAll(stands: stands);
  }
}

/// A check row of [host] at [state], for the sections of [entries].
SearchCheck _row(
  String host,
  HostCheckState state,
  List<SearchableProvider> entries, {
  bool silenced = false,
  bool searchingAgain = false,
}) => SearchCheck(
  host: host,
  state: state,
  silenced: silenced,
  sectionIds: {for (final entry in entries) entry.id},
  searchingAgain: searchingAgain,
);

/// The goldens' sites on their way: one that needs you, one that cleared and
/// one, met by an extension with no name, being checked.
List<SearchCheck> _way(SearchableProvider a, SearchableProvider b) => [
  SearchCheck(
    host: 'one.site.test',
    state: HostCheckState.needsPerson,
    movedFrom: 'old.site.test',
    sectionIds: {a.id},
  ),
  _row('two.site.test', HostCheckState.cleared, [b]),
  const SearchCheck(
    host: 'three.site.test',
    state: HostCheckState.checking,
    nameless: true,
  ),
];

/// The goldens' sites whose checks ended without clearing, one silenced.
List<SearchCheck> _badEnd(SearchableProvider a, SearchableProvider b) => [
  _row('one.site.test', HostCheckState.blocked, [a]),
  _row('two.site.test', HostCheckState.ineffective, [b], silenced: true),
];

/// The container of the search screen.
ProviderContainer _container(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(SearchScreen)),
  listen: false,
);

/// The search screen's controller.
SearchScreenController _controller(WidgetTester tester) =>
    _container(tester).read(searchScreenControllerProvider.notifier);

/// The search screen's view state.
SearchViewState _viewState(WidgetTester tester) =>
    _container(tester).read(searchScreenControllerProvider);

/// The results' one scroll view.
final Finder _list = find.byKey(const ValueKey<String>('search-sections'));

/// The results' scroll position.
ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(of: _list, matching: find.byType(Scrollable)).first,
    )
    .position;

/// The chips band: its focus group, a row.
Finder _band() => find.byWidgetPredicate(
  (widget) =>
      widget is FocusGroup &&
      widget.id == 'search-chips' &&
      widget.kind == FocusGroupKind.row,
  description: 'the chips band',
);

/// The row of [host] in the open check section, known by its host.
Finder _rowOf(String host, {bool skipOffstage = true}) =>
    find.byKey(ValueKey<String>(host), skipOffstage: skipOffstage);

/// The check section with the room under it, as the results count it.
final Finder _checksView = find.byType(SearchChecksView, skipOffstage: false);

/// The stop of the check section's Verify, and of its header row, which opens and closes it.
final Finder _verify = findStop('search-checks.verify');
final Finder _sites = findStop('search-checks.sites');

/// The stop of the [index]th site's own Verify, in the open rows.
Finder _siteVerify(int index) => findStop('search-checks.$index');

/// The button round the stop [stop].
NfButton _buttonOf(WidgetTester tester, Finder stop) => tester.widget<NfButton>(
  find.ancestor(of: stop, matching: find.byType(NfButton)),
);

/// The one empty state on screen.
NfEmptyState _emptyState(WidgetTester tester) =>
    tester.widget<NfEmptyState>(find.byType(NfEmptyState));

/// The section of [entry].
Finder _section(SearchableProvider entry, {bool skipOffstage = true}) =>
    find.byWidgetPredicate(
      (widget) =>
          widget is SearchSectionView && widget.section.provider.id == entry.id,
      skipOffstage: skipOffstage,
    );

/// The stop of [entry]'s chip.
Finder _chipStop(SearchableProvider entry) =>
    findStop('search-chips.${entry.id}');

/// The chips' values, in their order on the band.
List<String?> _chipValues(WidgetTester tester) => [
  for (final chip in tester.widgetList<NfStatusChip>(
    find.descendant(of: _band(), matching: find.byType(NfStatusChip)),
  ))
    chip.value,
];

/// The stop the screen's InitialFocus names.
String _initialStop(WidgetTester tester) => tester
    .widget<InitialFocus>(
      find
          .descendant(
            of: find.byType(SearchScreen),
            matching: find.byType(InitialFocus),
          )
          .first,
    )
    .stopId;

/// What the field's page storage keeps as its committed query.
Object? _storedQuery(WidgetTester tester) {
  final screen = tester.element(find.byType(SearchScreen));
  return PageStorage.maybeOf(screen)
      ?.readState(screen, identifier: 'search-query');
}

/// The field's text.
final Finder _field = find.byType(EditableText);

/// The overrides of a case: [sources], the views of [views] and wide lanes,
/// the app's navigator [navigator] and the host checks [checks] (fresh fakes
/// where not given), the controller noting in [told], a history of nothing,
/// TMDB's client of no key, then [overrides].
List<Override> _overridesOf({
  required FakeSearchSources sources,
  required Stream<SearchableProviders> views,
  required _Told told,
  FakeNavigator? navigator,
  FakeSearchHostChecks? checks,
  List<Override> overrides = const [],
}) => [
  ...searchOverrides(sources: sources, views: views, limits: _wide),
  appNavigatorProvider.overrideWithValue(navigator ?? FakeNavigator()),
  hostChecksProvider.overrideWithValue(checks ?? FakeSearchHostChecks()),
  searchScreenControllerProvider.overrideWith(() => _Spy(told)),
  _noHistory,
  KeylessTmdb().override,
  ...overrides,
];

/// Pumps the search screen as the shell hosts it, under a toast host, with
/// [_overridesOf]'s overrides, under Reduce Motion when [reduceMotion], then
/// lets the first view arrive. Gives what the screen asks of the controller.
Future<_Told> _pump(
  WidgetTester tester, {
  required FakeSearchSources sources,
  required Stream<SearchableProviders> views,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
  FakeNavigator? navigator,
  FakeSearchHostChecks? checks,
  List<Override> overrides = const [],
}) async {
  final told = _Told();
  await pumpAppScreen(
    tester,
    const NfToastHost(
      suppressed: AlwaysStoppedAnimation<bool>(false),
      child: SearchScreen(),
    ),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: _overridesOf(
      sources: sources,
      views: views,
      told: told,
      navigator: navigator,
      checks: checks,
      overrides: overrides,
    ),
  );
  await tester.pump();
  return told;
}

/// The place the search screen shows in once a case says ([_pumpUnshown]).
const _unshown = ValueKey<String>('search-states.unshown');

/// Pumps an empty page on [preset], over the view [view], already heard, and
/// the holder's build made to give [heldSearchState]'s state: the search screen
/// shows once the case sets the notifier it gives back, so the screen's first
/// entry sees the state the case gave the container it gives back.
Future<({ValueNotifier<bool> shown, ProviderContainer container})> _pumpUnshown(
  WidgetTester tester, {
  required FormFactorPreset preset,
  required SearchableProviders view,
}) async {
  final shown = ValueNotifier<bool>(false);
  addTearDown(shown.dispose);
  await pumpAppScreen(
    tester,
    NfToastHost(
      suppressed: const AlwaysStoppedAnimation<bool>(false),
      child: ValueListenableBuilder<bool>(
        key: _unshown,
        valueListenable: shown,
        builder: (context, on, _) =>
            on ? const SearchScreen() : const SizedBox.expand(),
      ),
    ),
    preset: preset,
    overrides: _overridesOf(
      sources: FakeSearchSources(),
      views: Stream.value(view),
      told: _Told(),
      overrides: [heldSearch],
    ),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byKey(_unshown)),
    listen: false,
  );
  // The view heard before the screen is there, as the search's holder and
  // Home's feed keep it listened to in the app: a provider no one listens
  // to is paused, and would give its value only once the screen listens.
  container.listen(searchableProvidersProvider, (_, _) {});
  await tester.pump();
  return (shown: shown, container: container);
}

/// Types [query] in the field and submits it with the keyboard's action, as
/// a phone, a tablet or a desktop does.
Future<void> _type(WidgetTester tester, String query) async {
  await tester.enterText(_field, query);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pump();
}

/// The view of a broadcast stream the test gives, closed after the test.
StreamController<SearchableProviders> _views() {
  final views = StreamController<SearchableProviders>.broadcast();
  // Not awaited (Ruling 2J-50, C3): a paused subscription takes the close
  // only once resumed, and an awaited close would hang a failed run.
  addTearDown(() => unawaited(views.close()));
  return views;
}

/// Gives [view] and draws it.
Future<void> _give(
  WidgetTester tester,
  StreamController<SearchableProviders> views,
  SearchableProviders view,
) async {
  views.add(view);
  await tester.pump();
  await tester.pump();
}

/// Lets a change land: its frame, focus moved after the frame, and a
/// reveal's glide.
Future<void> _land(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Focuses the stop [stop] through the focus engine, as a key would, and
/// lets it land.
Future<void> _focusOn(WidgetTester tester, String stop) async {
  final screen = tester.element(find.byType(SearchScreen));
  expect(
    FocusEngine.of(screen).focusStop(FocusMemory.routeKeyOf(screen), stop),
    isTrue,
    reason: stop,
  );
  await _land(tester);
  expectFocus(stop);
}

/// [count] titles of [entry], each holding the query.
List<String> _titles(SearchableProvider entry, [int count = 3]) => [
  for (var index = 0; index < count; index++) 'Dune ${entry.name} $index',
];

/// A timeout of [entry]'s search.
ExtensionTimedOut _timeout(SearchableProvider entry) =>
    ExtensionTimedOut(entry.plugin, const Duration(seconds: 30));

/// [entry]'s search, which couldn't reach the network.
ExtensionNetworkFailed _offline(SearchableProvider entry) =>
    ExtensionNetworkFailed(entry.plugin, 'made-up cause');

/// Keeps [entry] as the one provider the person chose, beside the held results.
void _chosen(WidgetTester tester, SearchableProvider entry) =>
    ProviderScope.containerOf(
      tester.element(find.byType(SearchScreen)),
      listen: false,
    ).read(searchLastChoiceProvider.notifier).keep(onlyOf(entry));

/// Pumps the search screen on [preset] over the view of [entries], its holder
/// giving [state], with [only] chosen where one is given, as the screen draws
/// it at rest.
Future<void> _pumpHeld(
  WidgetTester tester, {
  required FormFactorPreset preset,
  Locale? locale,
  required List<SearchableProvider> entries,
  required SearchResultsState state,
  SearchableProvider? only,
}) async {
  final views = _views();
  await _pump(
    tester,
    sources: FakeSearchSources(),
    views: views.stream,
    preset: preset,
    locale: locale,
    overrides: [heldSearch],
  );
  await _give(tester, views, viewOf(entries));
  if (only != null) _chosen(tester, only);
  await holdSearch(tester, state);
  await tester.pump(const Duration(milliseconds: 500));
  expect(tester.takeException(), isNull);
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('idle with no recents and no suggestions shows Search your '
      'providers', (tester) async {
    final sources = FakeSearchSources();
    final a = skyEntry('com.a');
    await _pump(tester, sources: sources, views: Stream.value(viewOf([a])));
    expect(find.text('Search your providers'), findsOneWidget);
    final idle = _emptyState(tester);
    expect(idle.icon, NfIcons.search);
    expect(idle.body, isNull);
    expect(idle.primary, isNull);
    expect(idle.error, isFalse);
    expect(
      idle.claimFocus,
      isFalse,
      reason: "the screen's InitialFocus names the stops",
    );
    expect(
      find.text('Search for your favorite content'),
      findsNothing,
      reason: "2J's idle lines are gone",
    );
    expect(find.text('Press the Search key or Enter to start'), findsNothing);
    expect(_list, findsNothing, reason: 'no results, no chips, no summary');

    // Typing searches nothing, and with no key TMDB suggests nothing: idle
    // still.
    await tester.enterText(_field, 'du');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Search your providers'), findsOneWidget);
    expect(sources.searches, isEmpty);
  });

  testWidgets('none reads No results for “q”, and scoped offers Search all '
      'providers, which sets All', (tester) async {
    final sources = FakeSearchSources();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');
    final told = await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, b])),
    );
    await _type(tester, 'dune');
    sources.searchOf(a).answer(const []);
    await tester.pump();
    expect(find.text('No results for “dune”'), findsNothing, reason: 'b too');
    sources.searchOf(b).answer(const []);
    await tester.pump();
    expect(find.text('No results for “dune”'), findsOneWidget);
    var none = _emptyState(tester);
    expect(none.icon, NfIcons.search);
    expect(none.body, isNull);
    expect(none.error, isFalse);
    expect(none.claimFocus, isFalse);
    expect(none.primary, isNull, reason: 'All: there is no wider search');
    expect(findStop('search-all'), findsNothing);

    // Only Alpha: its none offers every provider.
    _controller(tester).chooseProvider(a);
    await tester.pump();
    await tester.pump();
    expect(find.text('No results for “dune”'), findsOneWidget);
    none = _emptyState(tester);
    expect(none.primary?.label, 'Search all providers');
    expect(none.primary?.stopId, 'search-all');
    expect(findStop('search-all'), findsOneWidget);

    told.providers.clear();
    await tester.tap(findStop('search-all'));
    await tester.pump();
    await tester.pump();
    expect(told.providers, [null]);
    expect(
      _viewState(tester).choice,
      const SearchChoice(),
      reason: 'the query is All again',
    );
    expect(find.text('No results for “dune”'), findsOneWidget);
    expect(findStop('search-all'), findsNothing, reason: 'All: none to offer');
  });

  testWidgets("failed reads Search didn't work with the shared reason's line, "
      'or none with mixed reasons, and Retry retries the failed sections', (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');
    final c = skyEntry('com.c', name: 'Gamma');
    final told = await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, b, c])),
    );

    // a and b time out, and c finds nothing: one line, the timeouts'.
    await _type(tester, 'dune');
    sources.searchOf(a).fail(_timeout(a));
    sources.searchOf(b).fail(_timeout(b));
    sources.searchOf(c).answer(const []);
    await tester.pump();
    expect(find.text("Search didn't work"), findsOneWidget);
    var failed = _emptyState(tester);
    expect(failed.icon, NfIcons.alert);
    expect(failed.error, isTrue);
    expect(failed.claimFocus, isFalse);
    expect(
      failed.body,
      'It took too long to answer',
      reason: "the timeouts' line: c's none says nothing",
    );
    expect(failed.primary?.label, 'Retry');
    expect(failed.primary?.stopId, 'search-again');

    // Retry runs the failed sections again, and only those.
    await tester.tap(findStop('search-again'));
    await tester.pump();
    expect(told.retries, 1);
    expect(told.submits, ['dune'], reason: 'sections in scope: no submit');
    expect(sources.asked.skip(3), [a.id, b.id]);
    expect(find.text("Search didn't work"), findsNothing, reason: 'they run');

    // Two reasons: no line, the chips naming each.
    sources.searchOf(a).fail(_timeout(a));
    sources.searchOf(b).fail(_offline(b));
    await tester.pump();
    expect(find.text("Search didn't work"), findsOneWidget);
    failed = _emptyState(tester);
    expect(failed.body, isNull, reason: 'a timeout and an offline');
    expect(find.text('It took too long to answer'), findsNothing);
    expect(find.text("Couldn't connect"), findsNothing);
    expect(_chipValues(tester), ['failed · Retry', 'failed · Retry', '· none']);

    // Every one cut short: their one line.
    await _type(tester, 'dune');
    sources.searchOf(a).fail(ExtensionCancelled(a.plugin));
    sources.searchOf(b).fail(ExtensionCancelled(b.plugin));
    sources.searchOf(c).answer(const []);
    await tester.pump();
    expect(find.text("Search didn't work"), findsOneWidget);
    expect(_emptyState(tester).body, 'It stopped before answering');
    // Each can be asked again, none away (Ruling 3G-90): Retry runs them
    // again, and submits nothing (3G-13 re-review N3).
    final asked = sources.asked.length;
    await tester.tap(findStop('search-again'));
    await tester.pump();
    expect(told.retries, 2);
    expect(told.submits, ['dune', 'dune'], reason: 'cut short: no submit');
    expect(sources.asked.skip(asked), [a.id, b.id]);

    // One failed and one cut short: their two lines, so none.
    await _type(tester, 'dune');
    sources.searchOf(a).fail(_timeout(a));
    sources.searchOf(b).fail(ExtensionCancelled(b.plugin));
    sources.searchOf(c).answer(const []);
    await tester.pump();
    expect(find.text("Search didn't work"), findsOneWidget);
    expect(
      _emptyState(tester).body,
      isNull,
      reason: 'a timeout and a section cut short',
    );
    expect(find.text('It took too long to answer'), findsNothing);
    expect(find.text('It stopped before answering'), findsNothing);

    // A view that failed before it gave any: the query has no section, and
    // Retry submits it again through the screen's submit, as the field does.
    final broken = _views();
    final again = await _pump(
      tester,
      sources: FakeSearchSources(),
      views: broken.stream,
    );
    broken.addError(StateError('made-up view failure'));
    await tester.pump();
    _controller(tester).submit('dune');
    await tester.pump();
    expect(find.text("Search didn't work"), findsOneWidget);
    expect(_viewState(tester).sections, isEmpty);
    expect(_emptyState(tester).body, isNull, reason: 'no section to name');
    expect(_storedQuery(tester), isNull, reason: 'the field submitted nothing');
    await tester.tap(findStop('search-again'));
    await tester.pump();
    expect(again.retries, 0, reason: 'no section to run again');
    expect(again.submits, ['dune', 'dune'], reason: 'the query again');
    expect(
      _storedQuery(tester),
      'dune',
      reason: "through the screen's submit: the field's kept query",
    );
  });

  testWidgets("with every failed section's provider away, Retry submits the "
      'query again, failed or offline', (tester) async {
    // Ruling 3G-90: Retry runs the failed sections again only while one of
    // them can be asked, its provider not away (Ruling 3G-62); with every one
    // away it would ask nothing (Ruling 3G-42), so it submits the query again
    // through the screen's submit, as with no section in scope. Offline's
    // Retry keeps to the same rule (3G-13 re-review N3).
    final device = FakeConnection()..use();
    for (final offline in [false, true]) {
      device.offline = offline;
      final when = offline ? 'offline' : 'failed';
      final title = offline ? "You're offline" : "Search didn't work";
      Object failure(SearchableProvider entry) =>
          offline ? _offline(entry) : _timeout(entry);
      final sources = FakeSearchSources();
      final a = skyEntry('com.a', name: 'Alpha');
      final b = skyEntry('com.b', name: 'Beta');
      final views = _views();
      final told = await _pump(tester, sources: sources, views: views.stream);
      await _give(tester, views, viewOf([a, b]));
      _controller(tester).submit('dune');
      await tester.pump();
      sources.searchOf(a).fail(failure(a));
      sources.searchOf(b).fail(failure(b));
      await tester.pump();

      // a leaves the view: b can still be asked, so Retry runs b again alone.
      await _give(tester, views, viewOf([b]));
      expect(find.text(title), findsOneWidget, reason: when);
      expect(_viewState(tester).away, {a.id}, reason: when);
      await tester.tap(findStop('search-again'));
      await tester.pump();
      expect(told.retries, 1, reason: when);
      expect(told.submits, ['dune'], reason: '$when: b can be asked');
      expect(sources.asked.skip(2), [b.id], reason: when);
      sources.searchOf(b).fail(failure(b));
      await tester.pump();

      // b leaves too: no failed section can be asked, so Retry submits the
      // query again through the screen's submit.
      await _give(tester, views, viewOf(const []));
      expect(find.text(title), findsOneWidget, reason: when);
      expect(_viewState(tester).away, {a.id, b.id}, reason: when);
      expect(
        _storedQuery(tester),
        isNull,
        reason: '$when: the field submitted nothing',
      );
      await tester.tap(findStop('search-again'));
      await tester.pump();
      expect(told.retries, 1, reason: '$when: nothing to run again');
      expect(told.submits, ['dune', 'dune'], reason: '$when: the query again');
      expect(
        _storedQuery(tester),
        'dune',
        reason: "$when: through the screen's submit, the field's kept query",
      );
    }
  });

  testWidgets("offline reads You're offline, and Retry retries", (
    tester,
  ) async {
    (FakeConnection()..offline = true).use();
    final sources = FakeSearchSources();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');
    final told = await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, b])),
    );
    await _type(tester, 'dune');
    sources.searchOf(a).fail(_offline(a));
    sources.searchOf(b).fail(_offline(b));
    await tester.pump();
    expect(find.text("You're offline"), findsOneWidget);
    final offline = _emptyState(tester);
    expect(offline.icon, NfIcons.wifiOff);
    expect(offline.error, isTrue);
    expect(offline.claimFocus, isFalse);
    expect(offline.body, isNull);
    expect(offline.primary?.label, 'Retry');
    expect(offline.primary?.stopId, 'search-again');
    expect(find.text("Search didn't work"), findsNothing);

    await tester.tap(findStop('search-again'));
    await tester.pump();
    expect(told.retries, 1);
    expect(sources.asked.skip(2), [a.id, b.id], reason: 'both run again');
    expect(find.text("You're offline"), findsNothing, reason: 'they run');
  });

  testWidgets('the chips and the status stay above none, failed and '
      'offline', (tester) async {
    // Two sections in scope, so the band and the status stand (Ruling
    // 3G-87): the case after this one has none in scope.
    final device = FakeConnection()..use();
    for (final (phase, title) in [
      ('none', 'No results for “dune”'),
      ('failed', "Search didn't work"),
      ('offline', "You're offline"),
    ]) {
      device.offline = phase == 'offline';
      final sources = FakeSearchSources();
      final a = skyEntry('com.a', name: 'Alpha');
      final b = skyEntry('com.b', name: 'Beta');
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf([a, b])),
      );
      await _type(tester, 'dune');
      final bandAt = tester.getRect(_band());
      final statusAt = tester.getRect(find.byType(SearchStatusLine));
      expect(find.text('2 providers · 0 answered'), findsOneWidget);
      for (final entry in [a, b]) {
        final search = sources.searchOf(entry);
        switch (phase) {
          case 'none':
            search.answer(const []);
          case 'failed':
            search.fail(_timeout(entry));
          default:
            search.fail(_offline(entry));
        }
      }
      await tester.pump();
      expect(find.text(title), findsOneWidget, reason: phase);
      expect(
        find.descendant(of: _list, matching: _band()),
        findsOneWidget,
        reason: '$phase: the band is in the list',
      );
      expect(tester.getRect(_band()), bandAt, reason: '$phase: where it was');
      expect(_chipValues(tester), hasLength(2), reason: phase);
      expect(
        find.descendant(
          of: _list,
          matching: find.text(
            phase == 'none'
                ? '2 providers · all answered'
                : '2 providers · 0 answered · 2 failed',
          ),
        ),
        findsOneWidget,
        reason: '$phase: the status too',
      );
      expect(
        tester.getRect(find.byType(SearchStatusLine)),
        statusAt,
        reason: phase,
      );
      final state = find.descendant(
        of: _list,
        matching: find.byType(NfEmptyState),
      );
      expect(state, findsOneWidget, reason: '$phase: the state under them');
      expect(
        tester.getRect(state).top,
        greaterThanOrEqualTo(bandAt.bottom),
        reason: phase,
      );
    }
  });

  testWidgets('with no section in scope, neither the band nor the status '
      'shows above none or failed', (tester) async {
    // Ruling 3G-87: none with no section in scope (Ruling 3G-55), the query
    // narrowed to a provider it has no section of, and failed with no section
    // (Ruling 3G-56), the view having failed before it gave any. Neither the
    // band nor the status shows, and the state draws at their place:
    // the padding's top, which the screen leaves at the list's top.
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');

    /// Where the state is centred: the room the results leave it.
    Finder room() => find
        .ancestor(
          of: find.byType(SearchStateView),
          matching: find.byType(Center),
        )
        .first;

    void expectAtTheBandsPlace(String title, String phase, Finder list) {
      expect(find.text(title), findsOneWidget, reason: phase);
      expect(_viewState(tester).sections, isEmpty, reason: '$phase: none');
      expect(_band(), findsNothing, reason: '$phase: no band');
      expect(
        find.byType(SearchStatusLine),
        findsNothing,
        reason: '$phase: no status',
      );
      expect(
        find.descendant(of: list, matching: find.byType(NfEmptyState)),
        findsOneWidget,
        reason: '$phase: drawn in the results',
      );
      expect(
        tester.getRect(room()).top,
        // What scrolls ends at the bar's foot, 12 over the first line.
        closeTo(tester.getRect(list).top + 12, 0.01),
        reason: "$phase: at the head's place",
      );
    }

    // none: under All, a's section stands, with the status at the list's top
    // and the band under it; narrowed to b, which has no section, none is in
    // scope.
    final views = _views();
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: views.stream,
      overrides: [heldSearch],
    );
    await _give(tester, views, viewOf([a, b]));
    final sections = [heldSection(a, SearchSectionStatus.results, hits: 2)];
    await holdSearch(tester, heldQuery(sections));
    expect(
      tester.getRect(find.byType(SearchHead)).top,
      // What scrolls ends at the bar's foot, 12 over the first line.
      closeTo(tester.getRect(_list).top + 12, 0.01),
      reason: "the head's place",
    );
    expect(find.textContaining('answered'), findsOneWidget);
    _chosen(tester, b);
    await holdSearch(tester, heldQuery(sections, only: b));
    expectAtTheBandsPlace(
      'No results for “dune”',
      'none',
      find.byKey(const ValueKey<String>('search-one-results')),
    );

    // failed: a view that failed before it gave any, then a query.
    final broken = _views();
    await _pump(tester, sources: FakeSearchSources(), views: broken.stream);
    broken.addError(StateError('made-up view failure'));
    await tester.pump();
    _controller(tester).submit('dune');
    await tester.pump();
    expectAtTheBandsPlace("Search didn't work", 'failed', _list);
  });

  testWidgets('with every provider switched off the tab says so, and leads to '
      'where they are switched on', (tester) async {
    // One system's own page where only that one has any that are off.
    for (final (offIn, page) in const [
      ({ExtensionSystem.cloudstream}, SettingsPage.cloudstream),
      (
        {ExtensionSystem.cloudstream, ExtensionSystem.stremio},
        SettingsPage.extensions,
      ),
    ]) {
      final navigator = FakeNavigator();
      await _pump(
        tester,
        sources: FakeSearchSources(),
        views: Stream.value(SearchableProviders(const [], offIn: offIn)),
        navigator: navigator,
      );
      expect(find.text('Your providers are switched off'), findsOneWidget);
      expect(find.text('Switch one on under Extensions.'), findsOneWidget);
      final state = _emptyState(tester);
      expect(state.icon, NfIcons.puzzle);
      expect(state.error, isFalse);
      expect(state.claimFocus, isFalse);
      expect(_band(), findsNothing);
      await tester.tap(findStop('search-extensions'));
      await tester.pump();
      expect(navigator.pages, [page]);
    }
  });

  testWidgets("no extensions and safe start keep 2J's states", (tester) async {
    final sources = FakeSearchSources();
    final navigator = FakeNavigator();
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf(const [])),
      navigator: navigator,
    );
    expect(find.text('Add extensions to search them'), findsOneWidget);
    final empty = _emptyState(tester);
    expect(empty.icon, NfIcons.puzzle);
    expect(empty.error, isFalse);
    expect(empty.claimFocus, isFalse);
    expect(empty.primary?.label, 'Go to Extensions');
    expect(empty.primary?.stopId, 'search-extensions');
    expect(_band(), findsNothing, reason: 'in the body, with no chips');
    await tester.tap(findStop('search-extensions'));
    await tester.pump();
    expect(navigator.pages, [SettingsPage.extensions]);
    // A query over it searches nothing, and keeps it.
    await _type(tester, 'dune');
    expect(find.text('Add extensions to search them'), findsOneWidget);
    expect(sources.searches, isEmpty);

    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: Stream.value(const SearchableProviders([], safeStart: true)),
    );
    expect(
      find.text(
        "Extensions are off for this launch, because the app didn't start "
        'properly. They load again next time.',
      ),
      findsOneWidget,
    );
    final off = _emptyState(tester);
    expect(off.icon, NfIcons.puzzle);
    expect(off.primary, isNull);
    expect(off.claimFocus, isFalse);
    expect(_band(), findsNothing);
  });

  testWidgets("on a TV the screen's InitialFocus lands on the field, never the "
      "state's primary", (tester) async {
    // Since plan 3T a fresh entry lands on the field on a TV, and a state
    // that comes late takes nothing (Ruling 3T-8): 3G's TV landed on the
    // state's primary while one showed. Each state's primary still shows,
    // where it has one.
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');
    const timeout = FailureReason.timeout;
    const offline = FailureReason.offline;
    const none = SearchSectionStatus.none;
    const failed = SearchSectionStatus.failed;
    final listed = viewOf([a, b]);
    for (final (label, view, held, primary) in [
      (
        'no extensions',
        viewOf(const []),
        const SearchResultsState(),
        'search-extensions',
      ),
      (
        'none, scoped',
        listed,
        heldQuery([heldSection(a, none), heldSection(b, none)], only: a),
        'search-all',
      ),
      (
        'failed',
        listed,
        heldQuery([
          heldSection(a, failed, failure: timeout),
          heldSection(b, failed, failure: timeout),
        ]),
        'search-again',
      ),
      (
        'offline',
        listed,
        heldQuery([
          heldSection(a, failed, failure: offline),
          heldSection(b, failed, failure: offline),
        ]),
        'search-again',
      ),
      // No state with a primary.
      ('idle', listed, const SearchResultsState(), null),
      (
        'none under All',
        listed,
        heldQuery([heldSection(a, none), heldSection(b, none)]),
        null,
      ),
      (
        'safe start',
        const SearchableProviders([], safeStart: true),
        const SearchResultsState(),
        null,
      ),
      // A cut-short section with hits stands, so no state shows (Ruling
      // 3G-57 is the final fix wave's): none to wait for.
      (
        'failed with a section standing',
        listed,
        heldQuery([
          heldSection(a, SearchSectionStatus.cutShort, hits: 2),
          heldSection(b, failed, failure: timeout),
        ]),
        null,
      ),
    ]) {
      for (final preset in [FormFactorPreset.tv, FormFactorPreset.desktop]) {
        final unshown = await _pumpUnshown(tester, preset: preset, view: view);
        unshown.container.read(heldSearchState.notifier).give(held);
        if (held.scope != const SearchScope.all()) {
          // What the person chose is kept beside the results.
          unshown.container
              .read(searchLastChoiceProvider.notifier)
              .keep(onlyOf(a));
        }
        unshown.shown.value = true;
        await _land(tester);
        final where = '$label, ${preset.name}';
        if (preset.isTv) {
          expect(_initialStop(tester), 'search-field', reason: where);
          expect(
            focusedStopId(),
            'search-field',
            reason: '$where: focus lands there',
          );
          if (primary != null) {
            expect(findStop(primary), findsOneWidget, reason: '$where: shown');
          }
        } else {
          expect(_initialStop(tester), 'search-field', reason: where);
          // With nothing searched the cursor stands there, on a computer.
          expect(
            focusedStopId(),
            held.query.isEmpty ? 'search-field' : isNull,
            reason: where,
          );
        }
      }
    }
  });

  testWidgets('the check section is one closed box between the summary and the '
      'sections: the sites counted in a line, Verify, and Verify all once two '
      'need you', (tester) async {
    final sources = FakeSearchSources();
    final checks = FakeSearchHostChecks();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');
    final c = skyEntry('com.c', name: 'Gamma');
    final d = skyEntry('com.d', name: 'Delta');
    final told = await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, b, c, d])),
      checks: checks,
    );
    checks.put(hostCheckOf('one.site.test', [a]));
    await submitCheckQuery(tester);
    // A provider behind a check that just finds nothing.
    sources.searchOf(a).answer(const []);
    sources.searchOf(d).answer(_titles(d));
    await _land(tester);

    // One site: the line, Verify and the chevron, its row hidden.
    expect(find.text('1 site needs you'), findsOneWidget);
    expect(_buttonOf(tester, _verify).label, 'Verify');
    expect(_sites, findsOneWidget);
    expect(_rowOf('one.site.test'), findsNothing, reason: 'closed at first');
    final box = tester.getRect(findCheckSection());
    expect(box.height, 58, reason: "the board's");
    // Between the chips and the sections, d the first standing: it has
    // answered, and b and c search (plan 3I, decision 6).
    expect(
      find.text('4 providers · 1 answered · 1 site check'),
      findsOneWidget,
    );
    expect(box.top, greaterThanOrEqualTo(tester.getRect(_band()).bottom));
    // The room between them is d's own (plan 3I, decision 17).
    expect(tester.getRect(_section(d)).top, closeTo(box.bottom, 0.01));
    expect(searchSectionGapOf(tester.element(_section(d))), 16);

    // A second site two providers met: Verify all, in the same box.
    checks
      ..put(hostCheckOf('two.site.test', [b, c]))
      ..emit();
    await _land(tester);
    expect(find.text('2 sites need you'), findsOneWidget);
    expect(_buttonOf(tester, _verify).label, 'Verify all');
    expect(tester.getRect(findCheckSection()), box, reason: 'where it was');

    // Verify all shows each site's check, one at a time, in the order they
    // were met; a page the person closes moves on to the next.
    await tester.tap(_verify);
    await _land(tester);
    expect(told.verifiedAll, 1);
    expect(checks.verifyCalls, ['one.site.test']);
    expect(find.text("Opening one.site.test's check…"), findsOneWidget);
    expect(_buttonOf(tester, _verify).busy, isTrue);
    checks.answer('one.site.test', cleared: false);
    await _land(tester);
    expect(checks.verifyCalls, ['one.site.test', 'two.site.test']);
    checks.answer('two.site.test', cleared: false);
    await _land(tester);
    expect(find.text('2 sites need you'), findsOneWidget);
    expect(_buttonOf(tester, _verify).busy, isFalse);

    // One left that needs you: Verify asks for that one.
    checks
      ..put(hostCheckOf('one.site.test', [a], state: HostCheckState.blocked))
      ..emit();
    await _land(tester);
    expect(
      find.text("1 site needs you · 1 couldn't be checked"),
      findsOneWidget,
    );
    expect(_buttonOf(tester, _verify).label, 'Verify');
    expect(told.verifies, isEmpty);
    await tester.tap(_verify);
    await _land(tester);
    expect(told.verifies, ['two.site.test']);
    checks.answer('two.site.test', cleared: false);
    await _land(tester);
  });

  testWidgets("Verify opens its site's check, busy meanwhile; once it cleared "
      'the site is asked again and its row stays for the query', (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final checks = FakeSearchHostChecks();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, b])),
      checks: checks,
    );
    checks.put(hostCheckOf('one.site.test', [a]));
    await submitCheckQuery(tester);
    sources.searchOf(a).fail(ExtensionNeedsPerson(a.plugin, 'one.site.test'));
    sources.searchOf(b).answer(_titles(b));
    await _land(tester);
    final box = tester.getRect(findCheckSection());
    expect(_buttonOf(tester, _verify).busy, isFalse, reason: 'at rest');
    expect(_section(a), findsNothing, reason: 'it waits for you, collapsed');

    await tester.tap(_verify);
    await _land(tester);
    expect(checks.verifyCalls, ['one.site.test']);
    expect(find.text("Opening one.site.test's check…"), findsOneWidget);
    expect(_buttonOf(tester, _verify).busy, isTrue, reason: 'its page opens');
    await tester.tap(_verify);
    await tester.pump();
    expect(checks.verifyCalls, ['one.site.test'], reason: 'busy: no press');

    // It clears: a is asked again, and the box says so, with no Verify.
    checks
      ..put(hostCheckOf('one.site.test', [a], state: HostCheckState.cleared))
      ..emit()
      ..answer('one.site.test', cleared: true);
    await _land(tester);
    expect(sources.asked.skip(2), [a.id], reason: 'a runs again, once');
    expect(find.text('1 cleared'), findsOneWidget);
    expect(_verify, findsNothing, reason: 'nothing to verify');
    expect(_sites, findsOneWidget);
    expect(_section(a), findsOneWidget, reason: 'it searches');

    // Its titles come, and the row stays where it was, for the query.
    sources.searchOf(a).answer(_titles(a));
    await _land(tester);
    expect(find.text('1 cleared'), findsOneWidget);
    expect(tester.getRect(findCheckSection()), box);
    expect(find.text('Dune Alpha 0'), findsOneWidget);
    expect(sources.asked.skip(2), [a.id]);
  });

  testWidgets("the chevron opens the sites' rows, each naming the providers "
      'its check met as their sections do, and hides them again; a new search '
      'closes them', (tester) async {
    final sources = FakeSearchSources();
    final checks = FakeSearchHostChecks();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');
    final c = csEntry('Gamma');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, b, c])),
      checks: checks,
    );
    checks
      ..put(hostCheckOf('one.site.test', [a, b]))
      ..put(
        hostCheckOf(
          'two.site.test',
          const [],
          state: HostCheckState.blocked,
          nameless: true,
        ),
      );
    await submitCheckQuery(tester);
    await _land(tester);
    expect(_viewState(tester).checksOpen, isFalse);
    expect(_rowOf('one.site.test'), findsNothing);

    await tester.tap(_sites);
    await _land(tester);
    expect(_viewState(tester).checksOpen, isTrue);
    for (final (host, texts) in [
      (
        'one.site.test',
        ['one.site.test', 'Alpha, Beta', 'Needs a quick check from you'],
      ),
      (
        'two.site.test',
        [
          'two.site.test',
          'A CloudStream extension',
          'Blocked by the site; try without a VPN',
        ],
      ),
    ]) {
      for (final text in texts) {
        expect(
          find.descendant(of: _rowOf(host), matching: find.text(text)),
          findsOneWidget,
          reason: '$host: $text',
        );
      }
    }
    // A row's Verify asks for its own site.
    await tester.tap(_siteVerify(0));
    await _land(tester);
    expect(checks.verifyCalls, ['one.site.test']);
    checks.answer('one.site.test', cleared: false);
    await _land(tester);

    await tester.tap(_sites);
    await _land(tester);
    expect(_rowOf('one.site.test'), findsNothing, reason: 'hidden again');

    // Open, and the query is another: closed, its sites still told.
    await tester.tap(_sites);
    await _land(tester);
    expect(_rowOf('one.site.test'), findsOneWidget);
    await submitCheckQuery(tester);
    await _land(tester);
    expect(_viewState(tester).checksOpen, isFalse);
    expect(findCheckSection(), findsOneWidget);
    expect(_rowOf('one.site.test'), findsNothing);
  });

  testWidgets('a silenced site says that its check won\'t open by itself, and '
      'Ask again takes that back', (tester) async {
    final checks = FakeSearchHostChecks();
    final a = skyEntry('com.a', name: 'Alpha');
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: Stream.value(viewOf([a])),
      checks: checks,
    );
    checks.put(hostCheckOf('one.site.test', [a], silenced: true));
    await submitCheckQuery(tester);
    await _land(tester);
    expect(find.text("Won't open by itself"), findsNothing, reason: 'closed');
    await tester.tap(_sites);
    await _land(tester);
    expect(find.text("Won't open by itself"), findsOneWidget);

    await tester.tap(findStop('search-checks.ask-0'));
    await _land(tester);
    expect(checks.unsilenceCalls, ['one.site.test']);
    expect(find.text("Won't open by itself"), findsNothing);
    expect(findStop('search-checks.ask-0'), findsNothing);
    expect(checks.verifyCalls, isEmpty, reason: 'nothing opens by itself');
    expect(_siteVerify(0), findsOneWidget, reason: 'it still needs you');
  });

  testWidgets("while a section's site is being checked it still searches, and "
      'its chip says so; the page waits with it, until the check ends', (
    tester,
  ) async {
    // Plan 3I, decision 9: the search stays open while a check may still
    // clear. a found nothing and b failed, each behind a check of its own.
    final sources = FakeSearchSources();
    final checks = FakeSearchHostChecks();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = csEntry('beta', provider: 'Beta');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, b])),
      checks: checks,
    );
    checks
      ..put(hostCheckOf('one.site.test', [a], state: HostCheckState.checking))
      ..put(hostCheckOf('two.site.test', [b], state: HostCheckState.checking));
    await submitCheckQuery(tester);
    sources.searchOf(a).answer(const []);
    sources.searchOf(b).fail(_timeout(b));
    await _land(tester);
    expect(find.text('Checking 2 sites automatically…'), findsOneWidget);
    expect(_verify, findsNothing, reason: 'nothing for you to do');
    expect(_chipValues(tester), ['site check', 'site check']);
    final chip = tester.widget<NfStatusChip>(
      find.descendant(of: _band(), matching: find.byType(NfStatusChip)).first,
    );
    expect(chip.kind, NfStatusChipKind.pending);
    expect(chip.semanticLabel, 'Alpha, waiting for a site check');
    expect(_section(a), findsOneWidget, reason: 'its grey boxes stay');
    expect(_section(b), findsOneWidget);
    expect(find.byType(NfEmptyState), findsNothing);
    expect(_viewState(tester).phase, SearchPhase.searching);

    // a's site turns out to block: a collapses as it ended, and says so.
    checks
      ..put(hostCheckOf('one.site.test', [a], state: HostCheckState.blocked))
      ..emit();
    await _land(tester);
    expect(_chipValues(tester), ['· none', 'site check']);
    expect(_section(a), findsNothing);
    expect(_section(b), findsOneWidget);
    expect(find.byType(NfEmptyState), findsNothing, reason: 'b still waits');

    // b's site wants the person: b collapses, its chip still says where it
    // waits, and so does the page, under the box: nothing went wrong, and a
    // Retry could not help before the check.
    checks
      ..put(hostCheckOf('two.site.test', [b]))
      ..emit();
    await _land(tester);
    expect(_chipValues(tester), ['· none', 'site check']);
    expect(_chipStop(b), findsNothing, reason: 'no Retry of its own');
    expect(_section(b), findsNothing);
    final waits = _emptyState(tester);
    expect(waits.title, 'Waiting for a site check');
    expect(waits.icon, NfIcons.shieldCheck);
    expect(waits.error, isFalse);
    expect(waits.body, isNull);
    expect(waits.primary, isNull);
    expect(waits.secondary, isNull);
    expect(find.text("Search didn't work"), findsNothing);
    expect(
      tester.getRect(find.byType(NfEmptyState)).top,
      greaterThanOrEqualTo(tester.getRect(findCheckSection()).bottom),
    );

    // Its Verify clears it: b is asked again, and its titles come.
    await tester.tap(_verify);
    await _land(tester);
    expect(_section(b), findsOneWidget, reason: 'searching while it opens');
    checks
      ..put(hostCheckOf('two.site.test', [b], state: HostCheckState.cleared))
      ..emit()
      ..answer('two.site.test', cleared: true);
    await _land(tester);
    sources.searchOf(b).answer(_titles(b));
    await _land(tester);
    expect(_chipValues(tester), ['· none', '3']);
    expect(find.text('Dune Beta 0'), findsOneWidget);
  });

  testWidgets('every provider came back empty and a site needs you: the page '
      'waits for the check under the box, and says No results once it ends '
      'without clearing', (tester) async {
    final sources = FakeSearchSources();
    final checks = FakeSearchHostChecks();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, b])),
      checks: checks,
    );
    checks.put(hostCheckOf('one.site.test', [a]));
    await submitCheckQuery(tester);
    sources.searchOf(a).answer(const []);
    sources.searchOf(b).answer(const []);
    await _land(tester);
    expect(find.text('1 site needs you'), findsOneWidget);
    expect(_chipValues(tester), ['site check', '· none']);
    expect(_emptyState(tester).title, 'Waiting for a site check');
    expect(find.textContaining('No results'), findsNothing);
    expect(_viewState(tester).phase, SearchPhase.none);

    // The page's text grows while both show: the results count the box anew,
    // which the state's sliver checks in a debug build.
    final box = tester.getSize(findCheckSection()).height;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _land(tester);
    expect(tester.getSize(findCheckSection()).height, greaterThan(box));
    expect(tester.takeException(), isNull);
    expect(_emptyState(tester).title, 'Waiting for a site check');

    // The site blocks: nothing more can come of it.
    checks
      ..put(hostCheckOf('one.site.test', [a], state: HostCheckState.blocked))
      ..emit();
    await _land(tester);
    expect(_chipValues(tester), ['· none', '· none']);
    expect(_emptyState(tester).title, 'No results for “dune”');
  });

  testWidgets('one provider failed and the site of another needs you: the page '
      'waits, the failed one keeps its Retry in its chip, and once the check '
      'ends without clearing the page says that Search failed', (tester) async {
    final sources = FakeSearchSources();
    final checks = FakeSearchHostChecks();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');
    final told = await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, b])),
      checks: checks,
    );
    checks.put(hostCheckOf('one.site.test', [a]));
    await submitCheckQuery(tester);
    sources.searchOf(a).fail(_timeout(a));
    sources.searchOf(b).fail(_timeout(b));
    await _land(tester);
    expect(_viewState(tester).phase, SearchPhase.failed);
    expect(_chipValues(tester), ['site check', 'failed · Retry']);
    expect(_emptyState(tester).title, 'Waiting for a site check');
    expect(findStop('search-again'), findsNothing);
    expect(searchStateStopsOf(_viewState(tester)), isEmpty);
    expect(_chipStop(b), findsOneWidget);

    checks
      ..put(hostCheckOf('one.site.test', [a], state: HostCheckState.blocked))
      ..emit();
    await _land(tester);
    expect(_emptyState(tester).title, "Search didn't work");
    expect(_emptyState(tester).error, isTrue);
    await tester.tap(findStop('search-again'));
    await tester.pump();
    expect(told.retries, 1);
  });

  testWidgets('a search that failed on a Wi-Fi that wants a sign-in says so', (
    tester,
  ) async {
    final wifi = FakeSignInProbe()..wanted = true;
    final sources = FakeSearchSources();
    final a = skyEntry('com.a', name: 'Alpha');
    final told = await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a])),
      overrides: [signInProbeProvider.overrideWithValue(wifi)],
    );
    await submitCheckQuery(tester);
    expect(wifi.asks, 0);
    sources.searchOf(a).fail(_timeout(a));
    await _land(tester);
    await tester.pump();
    expect(_viewState(tester).phase, SearchPhase.failed);
    expect(_emptyState(tester).title, 'This Wi-Fi needs a sign-in');
    await tester.tap(findStop('search-again.sign-in'));
    await tester.pump();
    expect(wifi.opened, 1);
    expect(told.retries, 0);
    await tester.tap(findStop('search-again'));
    await tester.pump();
    expect(told.retries, 1);
  });

  testWidgets('a search that found nothing on such a Wi-Fi says so too', (
    tester,
  ) async {
    final wifi = FakeSignInProbe()..wanted = true;
    final sources = FakeSearchSources();
    final a = skyEntry('com.a', name: 'Alpha');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a])),
      overrides: [signInProbeProvider.overrideWithValue(wifi)],
    );
    await submitCheckQuery(tester);
    sources.searchOf(a).answer(const []);
    await _land(tester);
    await tester.pump();
    expect(_viewState(tester).phase, SearchPhase.none);
    expect(_emptyState(tester).title, 'This Wi-Fi needs a sign-in');
    expect(searchStateStopsOf(_viewState(tester)), {
      'search-again',
      'search-again.sign-in',
    });

    wifi.wanted = false;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _land(tester);
    expect(find.text('This Wi-Fi needs a sign-in'), findsNothing);
  });

  testWidgets("a section with titles keeps them and its count, whatever its "
      'site asks; a check with no name marks no chip', (tester) async {
    final sources = FakeSearchSources();
    final checks = FakeSearchHostChecks();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = csEntry('beta', provider: 'Beta');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, b])),
      checks: checks,
    );
    checks
      ..put(hostCheckOf('one.site.test', [a]))
      ..put(hostCheckOf('two.site.test', const [], nameless: true));
    await submitCheckQuery(tester);
    sources.searchOf(a).answer(_titles(a));
    sources.searchOf(b).fail(_timeout(b));
    await _land(tester);
    expect(find.text('2 sites need you'), findsOneWidget);
    expect(_chipValues(tester), ['3', 'failed · Retry']);
    expect(_section(a), findsOneWidget);
    expect(_section(b), findsNothing);

    // The nameless one clears: every CloudStream section without titles is
    // asked again.
    checks
      ..put(
        hostCheckOf(
          'two.site.test',
          const [],
          state: HostCheckState.cleared,
          nameless: true,
        ),
      )
      ..emit();
    await _land(tester);
    expect(sources.asked.skip(2), [b.id]);
    expect(_section(b), findsOneWidget);
  });

  testWidgets('with no check met the search listens once, reads once, and '
      'draws no box', (tester) async {
    final sources = FakeSearchSources();
    final checks = FakeSearchHostChecks();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, b])),
      checks: checks,
    );
    await submitCheckQuery(tester);
    sources.searchOf(a).answer(_titles(a));
    sources.searchOf(b).fail(_timeout(b));
    await _land(tester);
    expect(checks.log, ['listen', 'since'], reason: 'no answer reads again');
    expect(find.byType(SiteChecksBox), findsNothing);
    expect(tester.getSize(_checksView).height, 0);
    expect(_chipValues(tester), ['3', 'failed · Retry']);
  });

  testWidgets("on a TV a focused Verify that goes leaves focus on the box's "
      'chevron, and the whole box that goes, on the first card of the first '
      'section with hits', (tester) async {
    // While the box stands it has its chevron, which the kit's focus recovery
    // moves to. The whole box goes as no provider left in the scope met a
    // check, and the results move focus on (Ruling 3G-120).
    final views = _views();
    final a = skyEntry('com.a', name: 'Alpha');
    final x = skyEntry('com.x', name: 'Xi');
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: views.stream,
      preset: FormFactorPreset.tv,
      overrides: [heldSearch],
    );
    await _give(tester, views, viewOf([a, x]));
    final waiting = heldSection(
      a,
      SearchSectionStatus.failed,
      failure: FailureReason.needsCheck,
    );
    final again = heldSection(a, SearchSectionStatus.searching);
    final results = heldSection(x, SearchSectionStatus.results, hits: 3);
    for (final open in [false, true]) {
      await holdSearch(
        tester,
        heldQuery(
          [waiting, results],
          checks: [
            _row('one.site.test', HostCheckState.needsPerson, [a]),
          ],
          checksOpen: open,
        ),
      );
      // From the field: Flutter's own landing, on the stop focused before,
      // would be the field, so the chevron is the recovery's choice.
      await _focusOn(tester, 'search-field');
      await _focusOn(tester, 'search-checks.verify');
      await holdSearch(
        tester,
        heldQuery(
          [again, results],
          checks: [
            _row('one.site.test', HostCheckState.cleared, [
              a,
            ], searchingAgain: true),
          ],
          checksOpen: open,
        ),
      );
      await _land(tester);
      expect(_verify, findsNothing, reason: 'the site cleared');
      expectFocus('search-checks.sites');

      await holdSearch(tester, heldQuery([again, results]));
      await _land(tester);
      expect(findCheckSection(skipOffstage: false), findsNothing);
      expectFocus('search-${x.id}.0');
    }
  });

  testWidgets('the check section is as high as the results count it, and as '
      'wide as the screen gives it, on every device, closed and open, at '
      '100 and 200 % text, and right to left', (tester) async {
    final a = skyEntry('com.a', name: 'Alpha');
    final b = csEntry('Beta', provider: 'A made-up provider of a long name');
    for (final (preset, scale, locale) in [
      (FormFactorPreset.phonePortrait, 1.0, null),
      (FormFactorPreset.phonePortrait, 2.0, null),
      (FormFactorPreset.phoneLandscape, 1.0, null),
      (FormFactorPreset.tabletPortrait, 1.0, const Locale('ar')),
      (FormFactorPreset.tabletPortrait, 2.0, null),
      (FormFactorPreset.desktop, 1.0, null),
      (FormFactorPreset.desktop, 2.0, const Locale('ar')),
      (FormFactorPreset.tv, 1.0, null),
      (FormFactorPreset.tv, 2.0, null),
    ]) {
      final where = '${preset.name}, $scale×, $locale';
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final views = _views();
      await _pump(
        tester,
        sources: FakeSearchSources(),
        views: views.stream,
        preset: preset,
        locale: locale,
        overrides: [heldSearch],
      );
      await _give(tester, views, viewOf([a, b]));
      for (final open in [false, true]) {
        await holdSearch(
          tester,
          heldQuery(
            [
              heldSection(a, SearchSectionStatus.none),
              heldSection(b, SearchSectionStatus.none),
            ],
            checks: [
              _row('one.site.test', HostCheckState.needsPerson, [a]),
              _row(
                'a-made-up-host-far-longer-than-any-phone-is-wide.site.test',
                HostCheckState.ineffective,
                [b],
                silenced: true,
              ),
            ],
            checksOpen: open,
          ),
        );
        await _land(tester);
        // With a state under it, the state's sliver has checked that what is
        // drawn above is what the results counted.
        expect(tester.takeException(), isNull, reason: '$where, open: $open');
        final view = tester.widget<SearchChecksView>(_checksView);
        final context = tester.element(_checksView);
        expect(
          tester.getSize(_checksView),
          Size(
            view.width,
            SearchChecksView.extentOf(
              context,
              SearchChecksSize(_viewState(tester)),
              width: view.width,
            ),
          ),
          reason: '$where, open: $open',
        );
      }
    }
  });

  testWidgets('what is in view stays put as the check section above it comes, '
      'changes, opens, grows and goes', (tester) async {
    final views = _views();
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
        skyEntry('com.$name', name: name.toUpperCase()),
    ];
    final [a, b, _, d, e, ...] = entries;
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: views.stream,
      overrides: [heldSearch],
    );
    await _give(tester, views, viewOf(entries));
    final sections = [
      for (final entry in entries)
        heldSection(entry, SearchSectionStatus.results, hits: 3),
    ];
    await holdSearch(tester, heldQuery(sections));
    final lead = tester.getRect(_section(a)).top - tester.getRect(_list).top;
    final extent =
        tester.getRect(_section(b)).top - tester.getRect(_section(a)).top;
    // The list set mid-way: d is the first section on screen, 40 dp into it.
    _position(tester).jumpTo(lead + 3 * extent + 40);
    await tester.pump();
    final pixels = _position(tester).pixels;
    final dAt = tester.getRect(_section(d));
    final eAt = tester.getRect(_section(e));

    /// Gives the holder [rows] as its check rows, and says how far the
    /// offset moved, which nothing in view may: by the section drawn.
    Future<double> rowsNow(
      List<SearchCheck> rows,
      String when, {
      bool open = false,
    }) async {
      await holdSearch(
        tester,
        heldQuery(sections, checks: rows, checksOpen: open),
      );
      expect(tester.getRect(_section(d)), dAt, reason: when);
      expect(tester.getRect(_section(e)), eAt, reason: when);
      final moved = _position(tester).pixels - pixels;
      expect(
        moved,
        closeTo(tester.getSize(_checksView).height, 0.01),
        reason: when,
      );
      return moved;
    }

    SearchCheck one(HostCheckState state) => _row('one.site.test', state, [a]);
    final two = _row('two.site.test', HostCheckState.needsPerson, [b]);
    final closed = await rowsNow([
      one(HostCheckState.checking),
    ], 'a site came above');
    expect(closed, 58 + 16, reason: 'the box, and the room under it');
    // Closed, it is as high whatever its sites say, and however many.
    for (final rows in [
      [one(HostCheckState.needsPerson)],
      [one(HostCheckState.opening), two],
      [one(HostCheckState.cleared), two],
      [one(HostCheckState.unreachable), two],
    ]) {
      expect(await rowsNow(rows, '$rows'), closed, reason: '$rows');
    }

    // Open: as a site is checked, needs you, opens and clears, still.
    final opened = await rowsNow(
      [one(HostCheckState.checking), two],
      'opened',
      open: true,
    );
    expect(opened, greaterThan(closed));
    for (final state in [
      HostCheckState.needsPerson,
      HostCheckState.opening,
      HostCheckState.cleared,
    ]) {
      expect(
        await rowsNow([one(state), two], state.name, open: true),
        closeTo(opened, 0.01),
        reason: '${state.name}: as high',
      );
    }
    // A site more, and one that ends badly in more words: it grows.
    final more = await rowsNow(
      [
        one(HostCheckState.cleared),
        two,
        _row('three.site.test', HostCheckState.ineffective, [b]),
      ],
      'a third',
      open: true,
    );
    expect(more, greaterThan(opened));
    // They go: the offset is back.
    expect(await rowsNow(const [], 'the sites went'), 0);
    expect(findCheckSection(skipOffstage: false), findsNothing);
  });

  testWidgets("at the list's top with no section focused, the check section "
      "shows above the sections, a section brought back by its chip's Retry "
      'stands below those that have answered, and the chips band and the '
      'summary stay', (tester) async {
    final sources = FakeSearchSources();
    final checks = FakeSearchHostChecks();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');
    final c = skyEntry('com.c', name: 'Gamma');
    final x = skyEntry('com.x', name: 'Xi');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a, b, c, x])),
      checks: checks,
    );
    await submitCheckQuery(tester);
    sources.searchOf(a).fail(_timeout(a));
    sources.searchOf(b).answer(_titles(b));
    sources.searchOf(c).answer(_titles(c));
    await tester.pump();
    expect(_position(tester).pixels, 0);
    final bandAt = tester.getRect(_band());
    expect(find.text('4 providers · 2 answered · 1 failed'), findsOneWidget);
    final status = find.byType(SearchStatusLine);
    final statusAt = tester.getRect(status);
    final bAt = tester.getRect(_section(b));
    final extent = tester.getRect(_section(c)).top - bAt.top;

    // x, under the rest, meets a check: the box shows, and the sections move
    // down by it.
    checks
      ..put(hostCheckOf('one.site.test', [x]))
      ..emit();
    await _land(tester);
    expect(_position(tester).pixels, 0, reason: 'nothing corrected');
    expect(find.text('1 site needs you'), findsOneWidget);
    final checksAt = tester.getRect(_checksView);
    expect(checksAt.top, greaterThanOrEqualTo(bandAt.bottom));
    expect(checksAt.height, greaterThan(0));
    expect(tester.getRect(_section(b)).top, bAt.top + checksAt.height);
    expect(tester.getRect(_band()), bandAt, reason: 'the band stays');
    expect(tester.getRect(status), statusAt, reason: 'the status stays');

    // a's chip's Retry brings a back: it searches below c, the last that has
    // answered (plan 3I, decision 6), and the rest stay.
    await tester.tap(_chipStop(a));
    await tester.pump();
    await tester.pump();
    expect(_position(tester).pixels, 0, reason: 'nothing corrected');
    final bTop = bAt.top + checksAt.height;
    expect(tester.getRect(_section(b)).top, bTop, reason: 'b stays');
    expect(
      tester.getRect(_section(a, skipOffstage: false)).top,
      closeTo(bTop + 2 * extent, 0.01),
    );
    expect(tester.getRect(_checksView), checksAt, reason: 'the box stays');
    expect(tester.getRect(_band()), bandAt, reason: 'the band stays');
    expect(tester.getRect(status), statusAt, reason: 'the status stays');
  });

  testWidgets('the check section shows and says a host, never an address', (
    tester,
  ) async {
    final views = _views();
    final a = skyEntry('com.a', name: 'Alpha');
    final b = skyEntry('com.b', name: 'Beta');
    final c = skyEntry('com.c', name: 'Gamma');
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: views.stream,
      overrides: [heldSearch],
    );
    await _give(tester, views, viewOf([a, b, c]));
    // Hosts the checks gave as addresses all the same.
    const address =
        'https://made-up-user@one.site.test:8443/watch/made-up?id=x';
    const moved = 'https://made-up-user@old.site.test:8443/watch/made-up?id=y';
    const elsewhere =
        'https://made-up-user@else.site.test:8443/watch/made-up?id=z';
    await holdSearch(
      tester,
      heldQuery(
        [
          heldSection(
            a,
            SearchSectionStatus.failed,
            failure: FailureReason.needsCheck,
          ),
          heldSection(b, SearchSectionStatus.none),
          heldSection(c, SearchSectionStatus.results, hits: 2),
        ],
        checks: [
          SearchCheck(
            host: address,
            state: HostCheckState.opening,
            movedFrom: moved,
            silenced: true,
            sectionIds: {a.id},
          ),
          SearchCheck(
            host: 'two.site.test',
            state: HostCheckState.sentElsewhere,
            elsewhere: elsewhere,
            sectionIds: {b.id},
          ),
        ],
        checksOpen: true,
      ),
    );
    await _land(tester);
    final texts = [
      for (final text in tester.widgetList<Text>(
        find.descendant(of: findCheckSection(), matching: find.byType(Text)),
      ))
        text.data ?? text.textSpan?.toPlainText() ?? '',
      // What the rows and their buttons are heard as, too.
      for (final semantics in tester.widgetList<Semantics>(
        find.descendant(
          of: findCheckSection(),
          matching: find.byType(Semantics),
        ),
      ))
        semantics.properties.label ?? '',
    ];
    final said = texts.join('\n');
    for (final host in [
      "Opening one.site.test's check…",
      'moved from old.site.test',
      'else.site.test',
      'Ask again, one.site.test',
    ]) {
      expect(said, contains(host));
    }
    for (final text in texts) {
      expect(text.contains('://'), isFalse, reason: 'no scheme');
      expect(text.contains('/watch'), isFalse, reason: 'no path');
      expect(text.contains('made-up'), isFalse, reason: 'no user, no path');
      expect(text.contains('8443'), isFalse, reason: 'no port');
    }
  });

  testWidgets('away from the top, a check that comes, clears and has its '
      'section asked again above moves nothing in view', (tester) async {
    final sources = FakeSearchSources();
    final checks = FakeSearchHostChecks();
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'])
        skyEntry('com.$name', name: name.toUpperCase()),
    ];
    final [a, b, _, d, e, _, _, h] = entries;
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf(entries)),
      checks: checks,
    );
    await submitCheckQuery(tester);
    for (final entry in entries.take(7)) {
      sources.searchOf(entry).answer(_titles(entry));
    }
    await tester.pump();
    final lead = tester.getRect(_section(a)).top - tester.getRect(_list).top;
    final extent =
        tester.getRect(_section(b)).top - tester.getRect(_section(a)).top;
    // d is the first section on screen, 40 dp into it; h is far under the
    // view, the check section far above it.
    _position(tester).jumpTo(lead + 3 * extent + 40);
    await tester.pump();
    final pixels = _position(tester).pixels;
    final dAt = tester.getRect(_section(d));
    final eAt = tester.getRect(_section(e));

    void expectStill(String when) {
      expect(tester.getRect(_section(d)), dAt, reason: when);
      expect(tester.getRect(_section(e)), eAt, reason: when);
      expect(
        _position(tester).pixels,
        closeTo(pixels + 58 + 16, 0.01),
        reason: when,
      );
    }

    // h meets a check: the box comes above, and the offset moves by it.
    checks
      ..put(hostCheckOf('one.site.test', [h]))
      ..emit();
    await _land(tester);
    expectStill('the box came');
    sources.searchOf(h).fail(ExtensionNeedsPerson(h.plugin, 'one.site.test'));
    await _land(tester);
    expectStill('h failed');

    // Its host clears: h is asked again, and the box keeps its height.
    unawaited(_controller(tester).verify('one.site.test'));
    await _land(tester);
    expectStill('its check opens');
    checks
      ..put(hostCheckOf('one.site.test', [h], state: HostCheckState.cleared))
      ..emit()
      ..answer('one.site.test', cleared: true);
    await _land(tester);
    expect(find.text('1 cleared', skipOffstage: false), findsOneWidget);
    expectStill('it cleared');
    sources.searchOf(h).answer(_titles(h));
    await _land(tester);
    expectStill('h answered');
  });

  testWidgets('with the list a little off its top and the open box in view, a '
      'site more shows under its rows, the rows in view stay, and the sections '
      'move down', (tester) async {
    // Ruling 3G-89: while the view's top lies above the sections, in the
    // band, the summary or the check section, there is no anchor. What sits
    // at the view's top stays put, and what changes below it flows. On a TV
    // focus is on the first row's Verify, which is no section's.
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final when = preset.name;
      final views = _views();
      final entries = [
        for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
          skyEntry('com.$name', name: name.toUpperCase()),
      ];
      final [a, b, ...] = entries;
      await _pump(
        tester,
        sources: FakeSearchSources(),
        views: views.stream,
        preset: preset,
        overrides: [heldSearch],
      );
      await _give(tester, views, viewOf(entries));
      final sections = [
        for (final entry in entries)
          heldSection(entry, SearchSectionStatus.results, hits: 3),
      ];
      final one = _row('one.site.test', HostCheckState.needsPerson, [a]);
      final two = _row('two.site.test', HostCheckState.needsPerson, [b]);
      await holdSearch(
        tester,
        heldQuery(sections, checks: [one], checksOpen: true),
      );
      if (preset.isTv) await _focusOn(tester, 'search-checks.0');
      // 24 dp down: the band's top above the view, the first row and its
      // Verify in it.
      _position(tester).jumpTo(24);
      await _land(tester);
      final pixels = _position(tester).pixels;
      expect(pixels, 24, reason: when);
      final rowAt = tester.getRect(_rowOf('one.site.test'));
      final verifyAt = tester.getRect(_siteVerify(0));
      final checksAt = tester.getRect(_checksView);
      final aAt = tester.getRect(_section(a));
      final top = tester.getRect(_list).top;
      expect(verifyAt.top, greaterThan(top), reason: '$when: Verify in view');

      await holdSearch(
        tester,
        heldQuery(sections, checks: [one, two], checksOpen: true),
      );
      await _land(tester);
      expect(
        _position(tester).pixels,
        pixels,
        reason: '$when: nothing corrected',
      );
      expect(
        tester.getRect(_rowOf('one.site.test')),
        rowAt,
        reason: '$when: the row in view stays',
      );
      expect(
        tester.getRect(_siteVerify(0)),
        verifyAt,
        reason: '$when: Verify too',
      );
      expect(
        tester.getRect(_rowOf('two.site.test')).top,
        closeTo(rowAt.bottom, 0.01),
        reason: '$when: the row added shows under it',
      );
      final grown = tester.getRect(_checksView).height - checksAt.height;
      expect(grown, greaterThan(0), reason: when);
      expect(
        tester.getRect(_section(a)).top,
        closeTo(aAt.top + grown, 0.01),
        reason: '$when: the sections move down',
      );
      if (preset.isTv) expectFocus('search-checks.0');
    }

    // On a TV with a's first card focused, the view's top in the check
    // section: the focused section is the anchor before the view's top is
    // weighed (Ruling 3G-89), so a stays put, and the offset grows by the row
    // added (3G-13 re-review N3).
    final views = _views();
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
        skyEntry('com.$name', name: name.toUpperCase()),
    ];
    final [a, b, ...] = entries;
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: views.stream,
      preset: FormFactorPreset.tv,
      overrides: [heldSearch],
    );
    await _give(tester, views, viewOf(entries));
    final sections = [
      for (final entry in entries)
        heldSection(entry, SearchSectionStatus.results, hits: 3),
    ];
    final one = _row('one.site.test', HostCheckState.needsPerson, [a]);
    final two = _row('two.site.test', HostCheckState.needsPerson, [b]);
    await holdSearch(
      tester,
      heldQuery(sections, checks: [one], checksOpen: true),
    );
    await _focusOn(tester, 'search-${a.id}.0');
    // 8 dp into the check section: the band and the summary above the view.
    final top = tester.getRect(_list).top;
    final into =
        tester.getRect(_checksView).top - top + _position(tester).pixels;
    _position(tester).jumpTo(into + 8);
    await _land(tester);
    final pixels = _position(tester).pixels;
    expect(pixels, into + 8, reason: 'tv, a focused');
    final checksAt = tester.getRect(_checksView);
    final aAt = tester.getRect(_section(a));
    expect(
      [checksAt.top < top, checksAt.bottom > top],
      [isTrue, isTrue],
      reason: "the view's top in the check section",
    );

    await holdSearch(
      tester,
      heldQuery(sections, checks: [one, two], checksOpen: true),
    );
    await _land(tester);
    final grown = tester.getRect(_checksView).height - checksAt.height;
    expect(grown, greaterThan(0), reason: 'a row added');
    expect(
      tester.getRect(_section(a)).top,
      closeTo(aAt.top, 0.01),
      reason: 'a stays',
    );
    expect(
      _position(tester).pixels,
      closeTo(pixels + grown, 0.01),
      reason: 'the offset grows by the row',
    );
    expectFocus('search-${a.id}.0');
  });

  testWidgets('a check under way draws no frame at rest, closed or open, and '
      'right to left the box mirrors', (tester) async {
    // Nothing ticks at rest (rule 6), and right to left is pinned here as
    // well as in the goldens the Mac skips. A section with titles stands, so
    // nothing else on the page moves.
    for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
      final views = _views();
      final a = skyEntry('com.a', name: 'Alpha');
      final b = skyEntry('com.b', name: 'Beta');
      await _pump(
        tester,
        sources: FakeSearchSources(),
        views: views.stream,
        locale: locale,
        overrides: [heldSearch],
      );
      await _give(tester, views, viewOf([a, b]));
      for (final (open, state) in [
        (false, HostCheckState.checking),
        (true, HostCheckState.checking),
        (false, HostCheckState.opening),
        (true, HostCheckState.opening),
      ]) {
        final when = '$dir, ${state.name}, open: $open';
        await holdSearch(
          tester,
          heldQuery(
            [
              heldSection(a, SearchSectionStatus.results, hits: 2),
              heldSection(b, SearchSectionStatus.results, hits: 2),
            ],
            checks: [
              _row('one.site.test', state, [a]),
              _row('two.site.test', HostCheckState.needsPerson, [b]),
            ],
            checksOpen: open,
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        expect(tester.binding.hasScheduledFrame, isFalse, reason: when);
        final line = tester.getRect(
          find
              .descendant(of: findCheckSection(), matching: find.byType(Text))
              .first,
        );
        final verify = tester.getRect(_verify);
        // The row's sign for open or closed, at its end; the row is all of it.
        final chevron = tester.getRect(
          find.descendant(
            of: findCheckSection(),
            matching: find.byIcon(
              open ? NfIcons.chevronUp : NfIcons.chevronDown,
            ),
          ),
        );
        if (locale == null) {
          expect(verify.left, greaterThanOrEqualTo(line.right), reason: when);
          expect(
            chevron.left,
            greaterThanOrEqualTo(verify.right),
            reason: when,
          );
        } else {
          expect(verify.right, lessThanOrEqualTo(line.left), reason: when);
          expect(chevron.right, lessThanOrEqualTo(verify.left), reason: when);
        }
      }
    }
  });

  for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
    // None scoped to one provider: its title, and Search all providers.
    testWidgets('golden: search none, phonePortrait, $dir', (tester) async {
      final template = skyEntry('com.template', name: 'Template');
      final other = csEntry('Other', provider: 'Big Catalog');
      await _pumpHeld(
        tester,
        preset: FormFactorPreset.phonePortrait,
        locale: locale,
        entries: [template, other],
        only: template,
        state: heldQuery([
          heldSection(template, SearchSectionStatus.none),
          heldSection(other, SearchSectionStatus.none),
        ], only: template),
      );
      await expectLater(
        find.byType(SearchScreen),
        matchesGoldenFile('goldens/search_none_phonePortrait_$dir.png'),
      );
    }, skip: skipGoldens);
  }

  // Failed with one reason: its line, and Retry.
  testWidgets('golden: search failed, desktop, ltr', (tester) async {
    final slow = skyEntry('com.slow', name: 'Slow Site');
    final slower = csEntry('Slower', provider: 'Big Catalog');
    await _pumpHeld(
      tester,
      preset: FormFactorPreset.desktop,
      entries: [slow, slower],
      state: heldQuery([
        heldSection(
          slow,
          SearchSectionStatus.failed,
          failure: FailureReason.timeout,
        ),
        heldSection(
          slower,
          SearchSectionStatus.failed,
          failure: FailureReason.timeout,
        ),
      ]),
    );
    await expectLater(
      find.byType(SearchScreen),
      matchesGoldenFile('goldens/search_failed_desktop_ltr.png'),
    );
  }, skip: skipGoldens);

  testWidgets('golden: search offline, tabletPortrait, ltr', (tester) async {
    final first = skyEntry('com.first', name: 'Template');
    final second = addonEntry('second.test');
    await _pumpHeld(
      tester,
      preset: FormFactorPreset.tabletPortrait,
      entries: [first, second],
      state: heldQuery([
        heldSection(
          first,
          SearchSectionStatus.failed,
          failure: FailureReason.offline,
        ),
        heldSection(
          second,
          SearchSectionStatus.failed,
          failure: FailureReason.offline,
        ),
      ]),
    );
    await expectLater(
      find.byType(SearchScreen),
      matchesGoldenFile('goldens/search_offline_tabletPortrait_ltr.png'),
    );
  }, skip: skipGoldens);

  // The check section closed, open, and with two checks that ended without
  // clearing, over a section with titles and one that waits; open right to
  // left, too.
  for (final (name, rows, open, preset, locale) in [
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.tv,
    ]) ...[
      ('closed', _way, false, preset, null),
      ('open', _way, true, preset, null),
      ('bad_end', _badEnd, true, preset, null),
    ],
    ('open', _way, true, FormFactorPreset.desktop, null),
    ('open', _way, true, FormFactorPreset.desktop, const Locale('ar')),
  ]) {
    final dir = locale == null ? 'ltr' : 'rtl';
    testWidgets('golden: search checks $name, ${preset.name}, $dir', (
      tester,
    ) async {
      final checked = skyEntry('com.checked', name: 'Checked');
      final other = csEntry('Other', provider: 'Big Catalog');
      final results = skyEntry('com.results', name: 'Template');
      await _pumpHeld(
        tester,
        preset: preset,
        locale: locale,
        entries: [checked, other, results],
        state: heldQuery(
          [
            heldSection(
              checked,
              SearchSectionStatus.failed,
              failure: FailureReason.needsCheck,
            ),
            heldSection(other, SearchSectionStatus.none),
            heldSection(results, SearchSectionStatus.results, hits: 4),
          ],
          checks: rows(checked, other),
          checksOpen: open,
        ),
      );
      await expectLater(
        find.byType(SearchScreen),
        matchesGoldenFile(
          'goldens/search_checks_${name}_${preset.name}_$dir.png',
        ),
      );
    }, skip: skipGoldens);
  }

  // Nothing found while the sites of all, or of the one asked, need the person:
  // the page waits under the box, with no Retry.
  for (final (preset, locale, narrowed) in [
    (FormFactorPreset.phonePortrait, null, false),
    (FormFactorPreset.phonePortrait, const Locale('ar'), false),
    (FormFactorPreset.phonePortrait, null, true),
    (FormFactorPreset.desktop, null, false),
    (FormFactorPreset.tv, null, false),
  ]) {
    final dir = locale == null ? 'ltr' : 'rtl';
    final of = narrowed ? '_one' : '';
    testWidgets('golden: search waits for a check$of, ${preset.name}, $dir', (
      tester,
    ) async {
      final checked = skyEntry('com.checked', name: 'Checked');
      final other = csEntry('Other', provider: 'Big Catalog');
      await _pumpHeld(
        tester,
        preset: preset,
        locale: locale,
        entries: [checked, other],
        only: narrowed ? checked : null,
        state: heldQuery(
          [
            for (final entry in [checked, other])
              heldSection(
                entry,
                SearchSectionStatus.failed,
                failure: FailureReason.needsCheck,
              ),
          ],
          checks: [
            _row('one.site.test', HostCheckState.needsPerson, [checked]),
            if (!narrowed)
              _row('two.site.test', HostCheckState.needsPerson, [other]),
          ],
          only: narrowed ? checked : null,
        ),
      );
      await expectLater(
        find.byType(SearchScreen),
        matchesGoldenFile('goldens/search_waits${of}_${preset.name}_$dir.png'),
      );
    }, skip: skipGoldens);
  }

  testWidgets('golden: search idle, tv, ltr', (tester) async {
    // Redrawn as U3: the band, the keyboard column with the letter grid, and
    // the idle body in the results column (plan 3T, Ruling 3T-20).
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: Stream.value(viewOf([skyEntry('com.a', name: 'Template')])),
      preset: FormFactorPreset.tv,
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(SearchScreen),
      matchesGoldenFile('goldens/search_idle_tv_ltr.png'),
    );
  }, skip: skipGoldens);
}
