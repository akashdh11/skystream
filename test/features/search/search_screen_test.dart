// Plan 2J (Task 2J-7; Rulings 2J-5, 2J-6, 2J-22 (7), 2J-25 (C-I2) and 2J-49;
// Ruling 2J-23's I3, I6 and M11; Review Focus 1): the Search tab.
//
// - **The field** searches on submit alone: Enter, OK on a TV, or the search
//   button. Typing searches nothing.
// - **The sections** are rails in the view's order, each known by its
//   provider's id: group `search-<id>`, cards `search-<id>.<j>`, its heading
//   `search-<id>.viewAll` (its end tile `search-<id>.end` on a TV). Every state that
//   stands has the rail's height. One that searches shows its header over
//   still skeleton cards, and has no stop (plan 3G, Ruling 3G-64). Nothing
//   reads a failure's English message. A section that found nothing, failed,
//   or was cut short with nothing collapses to its chip, which says how it
//   stands, and whose Retry is `search-chips.<id>` (plan 3G, Ruling 3G-15).
// - **The anchor:** sections added above the focused card, or above a phone's
//   first section on screen, leave it where it is.
// - **A section that answers,** or a pending plugin's providers that take its
//   place, move no focus: not a card's, not a page's over the screen, and not
//   focus hidden after a touch (Task 3G-12b: the line that held focus while
//   its section searched is gone).
// - **No extensions:** a view with nothing to search, Nuvio's entry alone
//   with no TMDB key among them (plan 3G, Rulings 3G-37 and 3G-38), says to
//   add extensions, with Go to Extensions, before a query and after one.
// - **The states** (plan 3G, Task 3G-13): before a query "Search your
//   providers"; a query every section answers with nothing, "No results for
//   “q”". The rest are test/features/search/search_states_test.dart's.
// - **Over the real router:** the query and its results survive a tab
//   switch, the search's holder keeping them (plan 3G, Ruling 3G-7), and
//   nothing is asked again; under a pushed title the results stay and the
//   search pauses; at rest the tab asks for no frame.
// - **The D-pad held off a TV** (plan 3T, Rulings 3T-17 and 3T-51): on a
//   phone at CI's pixel_6 size, where search_dpad_hold_test's hold ends:
//   Right on the first section's twentieth card, then Down, held by its count
//   off a TV (search_hold_ends.dart), each section's heading and then its first
//   card, on the seventh's heading.
//
// The screen is hosted as the shell hosts it (pumpAppScreen), over a
// SearchSources whose answers the test gives, the test's views and a real
// LaneScheduler (test/support/search_fakes.dart), and a history that holds
// nothing and writes nothing. Right to left is Arabic (1E
// Ruling 30), and Reduce Motion is read as the developer page's test reads
// it. The goldens skip off Linux (skipGoldens); the kit-goldens workflow draws
// their masters, and none is committed (Ruling 2J-22 (6)). Every address is
// synthetic.
import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show debugSemanticsDisableAnimations;
import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        FocusStop,
        InputModalityScope,
        NfButton,
        NfContext,
        NfIcons,
        NfInteractive,
        NfPosterCard,
        NfRail,
        NfSkeleton,
        NfSpinner,
        NfStatusChip,
        NfTextField,
        TvTextEntry,
        TvTextEntryScope;
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        focusedStopId,
        hold,
        press,
        skipGoldens;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSectionStatus;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/search_sources.dart'
    show searchSourcesProvider;
import 'package:skystream/common/l10n/own_direction.dart' show inOwnDirection;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/common/search/search_order.dart' show kOtherListsWait;
import 'package:skystream/common/widgets/scaled_line_height.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/presentation/search_section_view.dart';
import 'package:skystream/features/search/search.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../integration_test/perf/support/search_hold_ends.dart';
import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';
import '../../support/search_fakes.dart';
import '../developer/support/fakes.dart';
import 'support/held_search.dart';

final _l10n = AppLocalizationsEn();

/// Lanes wide enough that every search of a test runs at once.
const _wide = LaneLimits(js: 16, cloudstream: 16, http: 16);

/// The search history, holding nothing and writing nothing: the screen's
/// tests open no database.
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

/// A TV's text entry that answers [value], and counts the times it was asked.
class _Entry implements TvTextEntry {
  _Entry(this.value);

  final String value;
  var asked = 0;
  TextInputAction? action;

  @override
  Future<String?> edit(
    BuildContext context, {
    required String initial,
    String? hint,
    String? title,
    String? submitLabel,
    bool obscure = false,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
  }) async {
    asked++;
    action = textInputAction;
    return value;
  }
}

/// The section of [entry].
Finder _section(SearchableProvider entry, {bool skipOffstage = true}) =>
    find.byWidgetPredicate(
      (widget) =>
          widget is SearchSectionView && widget.section.provider.id == entry.id,
      skipOffstage: skipOffstage,
    );

/// The card titled [title].
Finder _card(String title) => find.widgetWithText(NfPosterCard, title);

/// The chip of [entry], by its label, its provider's name (plan 3G, Ruling
/// 3G-15): where a section that collapsed says how it stands.
NfStatusChip _chipOf(WidgetTester tester, SearchableProvider entry) =>
    tester.widget<NfStatusChip>(
      find.byWidgetPredicate(
        (widget) => widget is NfStatusChip && widget.label == entry.name,
        skipOffstage: false,
      ),
    );

/// The field's text.
final Finder _field = find.byType(EditableText);

/// The scrollable of the sections.
Finder _sectionsScroll() => find
    .descendant(
      of: find.byKey(const ValueKey<String>('search-sections')),
      matching: find.byType(Scrollable),
    )
    .first;

/// The scroll position of [entry]'s rail.
ScrollPosition _railOf(WidgetTester tester, SearchableProvider entry) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: _section(entry, skipOffstage: false),
            matching: find.byType(Scrollable, skipOffstage: false),
          )
          .first,
    )
    .position;

/// The text [text] inside [entry]'s section.
Finder _lineOf(SearchableProvider entry, String text) =>
    find.descendant(of: _section(entry), matching: find.text(text));

/// The search screen's controller.
SearchScreenController _controller(WidgetTester tester) =>
    ProviderScope.containerOf(
      tester.element(find.byType(SearchScreen)),
      listen: false,
    ).read(searchScreenControllerProvider.notifier);

/// Pumps the search screen as the shell hosts it, over [sources], the views of
/// [views] and a scheduler of [limits], with [navigator], and a TV's text
/// [entry] when one is given, then lets the first view arrive.
Future<void> _pump(
  WidgetTester tester, {
  required FakeSearchSources sources,
  required Stream<SearchableProviders> views,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
  FakeNavigator? navigator,
  TvTextEntry? entry,
  LaneLimits limits = _wide,
  List<Override> overrides = const [],
}) async {
  await pumpAppScreen(
    tester,
    entry == null
        ? const SearchScreen()
        : TvTextEntryScope(entry: entry, child: const SearchScreen()),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ...searchOverrides(sources: sources, views: views, limits: limits),
      appNavigatorProvider.overrideWithValue(navigator ?? FakeNavigator()),
      _noHistory,
      ...overrides,
      KeylessTmdb().override,
    ],
  );
  await tester.pump();
}

/// Types [query] in the field and submits it with the keyboard's action, as
/// a phone, a tablet or a desktop does.
Future<void> _type(WidgetTester tester, String query) async {
  await tester.enterText(_field, query);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pump();
}

/// Submits the field's text as a TV does, focus on the field: OK on it opens
/// the system entry's panel with that text, and the keyboard's search action
/// there confirms it. The panel goes, focus comes back to the field, and the
/// field submits the text. A TV's bar has had no search button since plan 3T
/// (Ruling 3T-7).
Future<void> _submitOnTv(WidgetTester tester) async {
  expectFocus('search-field');
  await press(tester, 'O');
  expectFocus('ime.field');
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pump();
  // The panel's exit: `NfMotion.exit`, 120 ms at most.
  await tester.pump(const Duration(milliseconds: 150));
  expect(findStop('ime.field', skipOffstage: false), findsNothing);
  expectFocus('search-field');
}

/// Focuses the stop [stop] on the screen's route, as a press that lands on it
/// does, and draws it: programmatic focus takes two pumps.
Future<void> _focusOn(WidgetTester tester, String stop) async {
  final screen = tester.element(find.byType(SearchScreen));
  expect(
    FocusEngine.of(screen).focusStop(FocusMemory.routeKeyOf(screen), stop),
    isTrue,
    reason: stop,
  );
  await tester.pump();
  await tester.pump();
  expectFocus(stop);
}

/// The view of a broadcast stream the test gives, closed after the test.
StreamController<SearchableProviders> _views() {
  final views = StreamController<SearchableProviders>.broadcast();
  // Not awaited (Ruling 2J-50, C3): a close waits for its done event to
  // reach the view's subscription, and a paused one, as under a page that
  // covers the screen, takes it only once resumed. When a check fails before
  // the tree goes, nothing resumes it, and an awaited close would hang the
  // run.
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

/// Checks that the list's sections are [expected], in that order: those the
/// controller shows, and those the list has built, top to bottom, which it
/// builds as they come into view, one section past each edge.
void _expectOrder(WidgetTester tester, List<String> expected, String when) {
  final state = ProviderScope.containerOf(
    tester.element(find.byType(SearchScreen)),
    listen: false,
  ).read(searchScreenControllerProvider);
  expect(
    [for (final section in state.shown) section.provider.id],
    expected,
    reason: when,
  );
  final built = _order(tester);
  expect(built, isNotEmpty, reason: when);
  expect(built, [
    for (final id in expected)
      if (built.contains(id)) id,
  ], reason: when);
}

/// The sections' ids as the screen lays them out, top to bottom: those built.
List<String> _order(WidgetTester tester) {
  final sections = tester
      .widgetList<SearchSectionView>(
        find.byType(SearchSectionView, skipOffstage: false),
      )
      .toList();
  sections.sort(
    (a, b) => tester
        .getRect(find.byWidget(a, skipOffstage: false))
        .top
        .compareTo(tester.getRect(find.byWidget(b, skipOffstage: false)).top),
  );
  return [for (final section in sections) section.section.provider.id];
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('typing searches nothing; Enter does, each time', (tester) async {
    final sources = FakeSearchSources();
    final a = skyEntry('com.a');
    await _pump(tester, sources: sources, views: Stream.value(viewOf([a])));
    expect(find.text('Search your providers'), findsOneWidget);

    await tester.enterText(_field, 'd');
    await tester.pump();
    await tester.enterText(_field, 'dune');
    await tester.pump(const Duration(seconds: 1));
    expect(sources.searches, isEmpty, reason: 'typing searches nothing');
    expect(find.text('Search your providers'), findsOneWidget);

    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(sources.asked, [a.id]);
    expect(sources.searches.single.query, 'dune');

    await tester.showKeyboard(_field);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(sources.searches, hasLength(2));
    expect(sources.searches.last.query, 'dune');
    expect(
      sources.searches.first.scope.isCancelled,
      isTrue,
      reason: 'Enter searches again, and the last is cancelled',
    );

    // A blank field searches nothing.
    await tester.enterText(_field, '   ');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(sources.searches, hasLength(2));
  });

  testWidgets('a card opens its title', (tester) async {
    final sources = FakeSearchSources();
    final navigator = FakeNavigator();
    final a = skyEntry('com.a');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([a])),
      navigator: navigator,
    );
    await _type(tester, 'dune');
    sources.searchOf(a).answer(['Dune', 'Dune: Part Two']);
    await tester.pump();

    await tester.tap(_card('Dune: Part Two'));
    await tester.pump();
    expect(navigator.targets, [
      ProviderTitle(
        a.plugin,
        'https://site.test/com.a/1',
        name: 'Dune: Part Two',
      ),
    ]);
  });

  testWidgets('Add extensions opens the extensions page', (tester) async {
    final sources = FakeSearchSources();
    final navigator = FakeNavigator();
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf(const [])),
      navigator: navigator,
    );
    expect(find.text('Add extensions to search them'), findsOneWidget);
    await tester.tap(find.widgetWithText(NfButton, 'Go to Extensions'));
    await tester.pump();
    expect(navigator.pages, [SettingsPage.extensions]);
    expect(sources.searches, isEmpty);
  });

  testWidgets('safe start says extensions are off for this launch', (
    tester,
  ) async {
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
    expect(find.text('Add extensions to search them'), findsNothing);
  });

  testWidgets("a view of Nuvio's entry alone with no TMDB key says to add "
      'extensions before a query and after one, never the idle body or '
      '"Loading…"', (tester) async {
    final sources = FakeSearchSources()..canSearchTmdb = false;
    final navigator = FakeNavigator();
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf(const [nuvioEntry])),
      navigator: navigator,
    );
    void expectNoExtensions(String when) {
      expect(
        find.text('Add extensions to search them'),
        findsOneWidget,
        reason: when,
      );
      expect(
        find.widgetWithText(NfButton, 'Go to Extensions'),
        findsOneWidget,
        reason: when,
      );
      expect(find.text('Search your providers'), findsNothing, reason: when);
      expect(find.text('Loading…'), findsNothing, reason: when);
    }

    expectNoExtensions('before a query');
    await _type(tester, 'dune');
    await tester.pump(const Duration(seconds: 1));
    expectNoExtensions('after a query');
    expect(sources.tmdb, isEmpty, reason: 'TMDB is asked nothing');
    expect(sources.searches, isEmpty);

    await tester.tap(find.widgetWithText(NfButton, 'Go to Extensions'));
    await tester.pump();
    expect(navigator.pages, [SettingsPage.extensions]);
  });

  testWidgets('a query that every section answers with nothing says no '
      'results were found; one that something found shows its sections', (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    await _pump(tester, sources: sources, views: Stream.value(viewOf([a, b])));
    await _type(tester, 'dune');
    sources.searchOf(a).answer(const []);
    await tester.pump();
    expect(
      find.text('No results for “dune”'),
      findsNothing,
      reason: 'b searches',
    );
    // The title words keep nothing of an answer without the query's words.
    sources.searchOf(b).answer(['Arrival']);
    await tester.pump();
    expect(find.text('No results for “dune”'), findsOneWidget);
    expect(find.byType(SearchSectionView), findsNothing);

    await _type(tester, 'dune');
    sources.searchOf(a).answer(const []);
    sources.searchOf(b).answer(['Dune']);
    await tester.pump();
    expect(find.text('No results for “dune”'), findsNothing);
    // a found nothing: it collapses to its chip (plan 3G, Ruling 3G-15).
    expect(_section(a, skipOffstage: false), findsNothing);
    expect(_chipOf(tester, a).value, '· none');
    expect(_card('Dune'), findsOneWidget);
  });

  testWidgets('a new query\'s sections start at the top', (tester) async {
    final sources = FakeSearchSources();
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e']) skyEntry('com.$name'),
    ];
    await _pump(tester, sources: sources, views: Stream.value(viewOf(entries)));
    await _type(tester, 'dune');
    tester.state<ScrollableState>(_sectionsScroll()).position.jumpTo(600);
    await tester.pump();
    expect(
      tester.state<ScrollableState>(_sectionsScroll()).position.pixels,
      600,
    );
    await tester.showKeyboard(_field);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(tester.state<ScrollableState>(_sectionsScroll()).position.pixels, 0);
  });

  testWidgets('each state says how it stands, never in an English message', (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final loading = skyEntry('com.loading', name: 'Loading one');
    final waiting = skyEntry(
      'com.waiting',
      name: 'Waiting one',
      state: SearchableState.pending,
    );
    final none = skyEntry('com.none', name: 'None one');
    final timeout = skyEntry('com.timeout', name: 'Timeout one');
    final check = csEntry('Check', provider: 'Check one');
    final offline = skyEntry('com.offline', name: 'Offline one');
    final other = skyEntry('com.other', name: 'Other one');
    final cut = skyEntry('com.cut', name: 'Cut one');
    final broken = skyEntry(
      'com.broken',
      name: 'Broken one',
      state: SearchableState.failed,
    );
    final results = skyEntry('com.results', name: 'Results one');
    final all = [
      loading,
      waiting,
      none,
      timeout,
      check,
      offline,
      other,
      cut,
      broken,
      results,
    ];
    await _pump(tester, sources: sources, views: Stream.value(viewOf(all)));
    await _type(tester, 'dune');
    sources.searchOf(none).answer(const []);
    sources
        .searchOf(timeout)
        .fail(ExtensionTimedOut(timeout.plugin, const Duration(seconds: 90)));
    sources
        .searchOf(check)
        .fail(ExtensionNeedsPerson(check.plugin, 'k3y.test'));
    sources
        .searchOf(offline)
        .fail(ExtensionNetworkFailed(offline.plugin, 'refused by k3y.test'));
    sources
        .searchOf(other)
        .fail(ExtensionFailed(other.plugin, 'TypeError: secret k3y'));
    sources.searchOf(cut).fail(ExtensionCancelled(cut.plugin));
    sources.searchOf(results).answer(['Dune']);
    await tester.pump();

    // A section that found nothing, failed, or was cut short with nothing,
    // collapses to its chip, which says how it stands (plan 3G, Ruling
    // 3G-15): its Retry where running it again can ask something, and none
    // for a provider that could not load (Ruling 3G-62).
    final chips = {
      none: '· none',
      timeout: 'failed · Retry',
      check: 'failed · Retry',
      offline: 'failed · Retry',
      other: 'failed · Retry',
      cut: 'failed · Retry',
      broken: 'failed',
    };
    final retried = {timeout, check, offline, other, cut};
    for (final MapEntry(key: entry, value: value) in chips.entries) {
      expect(_section(entry, skipOffstage: false), findsNothing);
      expect(_chipOf(tester, entry).value, value, reason: entry.id);
      expect(
        findStop('search-chips.${entry.id}'),
        retried.contains(entry) ? findsOneWidget : findsNothing,
        reason: '${entry.id}: Retry for failed and cut short alone',
      );
    }
    for (final entry in [loading, waiting, results]) {
      await tester.scrollUntilVisible(
        _section(entry),
        200,
        scrollable: _sectionsScroll(),
      );
      await tester.pump();
      // The header names the provider, its system's tag drawn in capitals
      // (plan 3G, Ruling 3G-16).
      expect(_lineOf(entry, entry.name), findsOneWidget, reason: entry.id);
      expect(
        _lineOf(
          entry,
          entry.system == ExtensionSystem.cloudstream
              ? 'CLOUDSTREAM'
              : 'SKYSTREAM',
        ),
        findsOneWidget,
        reason: entry.id,
      );
      // One that searches, its provider loading or not, shows still skeleton
      // cards and no line, and its header no note (Ruling 3G-64 (1)); its
      // chip says it searches. One with results shows its cards, and its
      // header says how many.
      final searching = entry != results;
      expect(
        find.descendant(of: _section(entry), matching: find.byType(NfSkeleton)),
        searching ? findsWidgets : findsNothing,
        reason: entry.id,
      );
      for (final line in ['Loading…', 'Waiting for it to load']) {
        expect(
          _lineOf(entry, line),
          findsNothing,
          reason: '${entry.id}: $line',
        );
      }
      expect(
        _lineOf(entry, '1 result'),
        searching ? findsNothing : findsOneWidget,
        reason: entry.id,
      );
      expect(
        find.descendant(of: _section(entry), matching: _card('Dune')),
        searching ? findsNothing : findsOneWidget,
        reason: entry.id,
      );
      for (final stop in ['retry', 'line']) {
        expect(
          findStop('search-${entry.id}.$stop'),
          findsNothing,
          reason: '${entry.id}: no $stop of its own, its chip has them',
        );
      }
    }
    // Not one of the failures' own English messages, nor what they carried.
    for (final message in [
      'did not answer',
      'needs you',
      'network failed',
      'TypeError',
      'k3y',
      'was cancelled',
    ]) {
      expect(
        find.textContaining(message, skipOffstage: false),
        findsNothing,
        reason: message,
      );
    }
  });

  testWidgets('every state has the rail\'s height, the rail filling it', (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      for (final scale in [1.0, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final sources = FakeSearchSources();
        final results = skyEntry(
          'com.results',
          name: 'A provider with a name long enough to need two lines here',
        );
        final none = skyEntry('com.none');
        final failed = skyEntry('com.failed');
        final searching = skyEntry('com.searching');
        final waiting = skyEntry('com.waiting', state: SearchableState.pending);
        await _pump(
          tester,
          sources: sources,
          views: Stream.value(
            viewOf([results, none, failed, searching, waiting]),
          ),
          preset: preset,
        );
        _controller(tester).submit('dune');
        await tester.pump();
        sources.searchOf(results).answer(['Dune', 'Dune: Part Two']);
        sources.searchOf(none).answer(const []);
        sources
            .searchOf(failed)
            .fail(ExtensionTimedOut(failed.plugin, const Duration(seconds: 1)));
        await tester.pump();
        expect(tester.takeException(), isNull);
        // None and a failure collapse to their chips (plan 3G, Ruling
        // 3G-15): the sections that stand are measured.
        for (final entry in [none, failed]) {
          expect(_section(entry, skipOffstage: false), findsNothing);
        }
        final heights = <String, double>{};
        for (final entry in [results, searching, waiting]) {
          await tester.scrollUntilVisible(
            _section(entry),
            100,
            scrollable: _sectionsScroll(),
          );
          heights[entry.id] = tester.getSize(_section(entry)).height;
        }
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          _section(results),
          -100,
          scrollable: _sectionsScroll(),
        );
        expect(
          heights.values.toSet(),
          hasLength(1),
          reason: '${preset.name} at $scale: $heights',
        );
        // The rail's own content, its row with the ring's room under it, ends
        // where its section ends: the height is the rail's, no more, no less.
        // The extent is `NfRail.heightOf`'s sum (Ruling 3G-16), which adds in
        // another order than the rail's layout does: the two may differ in a
        // double's last bit, never by more.
        final section = tester.getRect(_section(results, skipOffstage: false));
        final row = find.descendant(
          of: _section(results, skipOffstage: false),
          matching: find.byKey(
            const ValueKey<String>('nf.ringRoom'),
            skipOffstage: false,
          ),
        );
        expect(
          tester.getRect(row).bottom,
          moreOrLessEquals(section.bottom),
          reason: '${preset.name} at $scale',
        );
      }
    }
  });

  testWidgets('TV: starts on the field; OK asks the entry and submits; Down '
      'reaches the first section\'s cards, and Retry is a stop', (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final navigator = FakeNavigator();
    final entry = _Entry('dune');
    final r = skyEntry('com.r');
    final f = csEntry('F', provider: 'F1');
    await _pump(
      tester,
      sources: sources,
      views: Stream.value(viewOf([r, f])),
      preset: FormFactorPreset.tv,
      navigator: navigator,
      entry: entry,
    );
    expectFocus('search-field');
    expect(sources.searches, isEmpty, reason: 'nothing searches at rest');

    await press(tester, 'O');
    await tester.pump();
    expect(entry.asked, 1);
    expect(entry.action, TextInputAction.search);
    expect(sources.searches.map((search) => search.query), ['dune', 'dune']);
    expect(_editable(tester).controller.text, 'dune');

    sources.searchOf(r).answer(['Dune', 'Dune: Part Two']);
    sources
        .searchOf(f)
        .fail(ExtensionTimedOut(f.plugin, const Duration(seconds: 60)));
    await tester.pump();

    // Down from the field enters the letter grid, on its a, and Up comes
    // back; Down from a pill is the results' entry (plan 3T, Ruling 3T-8).
    await press(tester, 'D');
    expectFocus('search-grid.a');
    await press(tester, 'U');
    expectFocus('search-field');
    // Right past the field's ×, which its text shows, to the provider pill.
    await press(tester, 'RR');
    expectFocus('search-provider');

    // f failed: it collapsed to its chip, whose Retry is the band's stop,
    // over the sections (plan 3G, Ruling 3G-15).
    await press(tester, 'D');
    expectFocus('search-chips.${f.id}');
    await press(tester, 'D');
    expectFocus('search-${r.id}.0');
    await press(tester, 'R');
    expectFocus('search-${r.id}.1');
    await press(tester, 'O');
    expect(navigator.targets.single.name, 'Dune: Part Two');
    await press(tester, 'U');
    expectFocus('search-chips.${f.id}');
    await press(tester, 'O');
    expect(sources.asked, [r.id, f.id, f.id], reason: 'Retry asks it again');
    // Retry goes as its section searches again, no other chip a stop: focus
    // goes to the first card of the first section with hits (Ruling 3G-63).
    // Up passes the band, which has no stop now, to the pills, never the
    // field (plan 3T, Ruling 3T-8): the provider pill, which the pills' group
    // remembers.
    await tester.pump();
    await tester.pump();
    expectFocus('search-${r.id}.0');
    await press(tester, 'U');
    expectFocus('search-provider');
  });

  testWidgets('TV: sections that fail, run again, answer or split while a card '
      'has focus leave its focus, its stop id and its place where they are, and '
      'one that answers joins after those that had', (tester) async {
    final sources = FakeSearchSources();
    final views = _views();
    final entry = _Entry('dune');
    final a = skyEntry('com.a');
    final p = csEntry('P', state: SearchableState.pending);
    final k = skyEntry('com.k');
    final l = skyEntry('com.l');
    await _pump(
      tester,
      sources: sources,
      views: views.stream,
      preset: FormFactorPreset.tv,
      entry: entry,
    );
    await _give(tester, views, viewOf([a, p, k, l]));
    await press(tester, 'O');
    await tester.pump();
    // Titles that hold the query: the title words keep them.
    sources.searchOf(k).answer(['Dune K0', 'Dune K1', 'Dune K2']);
    sources.searchOf(l).answer(['Dune L0']);
    await tester.pump();

    // k and l have answered, so they stand above a, which searches, and the
    // pending plugin's (plan 3I, decision 6): Down from the provider pill
    // enters k's first card. Since plan 3T the field's Down enters the letter
    // grid, and a pill's is the results' entry (Ruling 3T-8): Right past the
    // field's ×, which its text shows, to the pill.
    await press(tester, 'RR');
    expectFocus('search-provider');
    await press(tester, 'D');
    expectFocus('search-${k.id}.0');
    await tester.pump(const Duration(seconds: 1));
    final place = tester.getRect(_card('Dune K0'));
    // The card's own node: focus is never lost and found again.
    final node = FocusManager.instance.primaryFocus;

    Future<void> expectStill(List<String> order, String when) async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expectFocus('search-${k.id}.0');
      expect(FocusManager.instance.primaryFocus, same(node), reason: when);
      expect(tester.getRect(_card('Dune K0')), place, reason: when);
      _expectOrder(tester, order, when);
    }

    // a fails, runs again, and answers: it joins after k and l, above p's.
    sources
        .searchOf(a)
        .fail(ExtensionTimedOut(a.plugin, const Duration(seconds: 30)));
    await expectStill([k.id, l.id, p.id], 'a failed');
    _controller(tester).retry(a.id);
    await expectStill([k.id, l.id, a.id, p.id], 'a runs again');
    sources.searchOf(a).answer(['Dune A0', 'Dune A1']);
    await expectStill([k.id, l.id, a.id, p.id], 'a answered');

    // The pending plugin's one section becomes its two providers'.
    final p1 = csEntry('P', provider: 'P1');
    final p2 = csEntry('P', provider: 'P2');
    await _give(tester, views, viewOf([a, p1, p2, k, l]));
    await expectStill([k.id, l.id, a.id, p1.id, p2.id], 'p split');
    expect(sources.asked, containsAll([p1.id, p2.id]));
    // One of them answers before the other.
    sources.searchOf(p2).answer(['Dune P0']);
    await expectStill([k.id, l.id, a.id, p2.id, p1.id], 'P2 answered');
  });

  testWidgets(
    'phone, scrolled: a plugin that splits, a provider that joins and '
    'one that answers leave the first section on screen where it is',
    (tester) async {
      final sources = FakeSearchSources();
      final views = _views();
      final a = skyEntry('com.a');
      final p = csEntry('P', state: SearchableState.pending);
      final b = skyEntry('com.b');
      final c = skyEntry('com.c');
      final d = skyEntry('com.d');
      final e = skyEntry('com.e');
      await _pump(tester, sources: sources, views: views.stream);
      await _give(tester, views, viewOf([a, p, b, c, d, e]));
      await _type(tester, 'dune');
      for (final entry in [a, b, c, d, e]) {
        sources.searchOf(entry).answer(['Dune ${entry.plugin.id}']);
      }
      await tester.pump();

      // Scrolled half-way into the third of those that answered, c. The
      // plugin's stands below them all (plan 3I, decision 6).
      final position = tester
          .state<ScrollableState>(_sectionsScroll())
          .position;
      final extent =
          tester.getRect(_section(b, skipOffstage: false)).top -
          tester.getRect(_section(a, skipOffstage: false)).top;
      position.jumpTo(extent * 2.5);
      await tester.pump();
      final cAt = tester.getRect(_section(c, skipOffstage: false));
      final dAt = tester.getRect(_section(d));
      void expectStill(String when) {
        expect(
          tester.getRect(_section(c, skipOffstage: false)),
          cAt,
          reason: when,
        );
        expect(tester.getRect(_section(d)), dAt, reason: when);
        expect(position.pixels, closeTo(extent * 2.5, 0.01), reason: when);
      }

      final p1 = csEntry('P', provider: 'P1');
      final p2 = csEntry('P', provider: 'P2');
      final j = skyEntry('com.j');
      await _give(tester, views, viewOf([a, p1, p2, b, c, d, e]));
      expectStill('P split');
      await _give(tester, views, viewOf([a, p1, p2, b, j, c, d, e]));
      expectStill('J joined');
      sources.searchOf(j).answer(['Dune J']);
      await tester.pump();
      await tester.pump();
      expectStill('J answered');
      _expectOrder(tester, [
        for (final entry in [a, b, c, d, e, j, p1, p2]) entry.id,
      ], 'J answered');
    },
  );

  testWidgets('covered by a page, two plugins that split and one that answers '
      'leave the first section on screen where it was', (tester) async {
    final sources = FakeSearchSources();
    final views = _views();
    final a = skyEntry('com.a');
    final p = csEntry('P', state: SearchableState.pending);
    final q = csEntry('Q', state: SearchableState.pending);
    final rest = [
      for (final name in ['b', 'c', 'd', 'e']) skyEntry('com.$name'),
    ];
    await _pump(tester, sources: sources, views: views.stream);
    await _give(tester, views, viewOf([a, p, q, ...rest]));
    await _type(tester, 'dune');
    // One after the other: the last is asked once a place is free, and still
    // searches as the page comes.
    final [b, c, d, e] = rest;
    for (final entry in [a, b, c, d]) {
      sources.searchOf(entry).answer(['Dune ${entry.plugin.id}']);
      await tester.pump();
    }
    final position = tester.state<ScrollableState>(_sectionsScroll()).position;
    final extent =
        tester.getRect(_section(b, skipOffstage: false)).top -
        tester.getRect(_section(a, skipOffstage: false)).top;
    // Half-way into the third of those that answered, c: the plugins' stand
    // below them all.
    position.jumpTo(extent * 2.5);
    await tester.pump();
    final cAt = tester.getRect(_section(c, skipOffstage: false));

    // An opaque page over the screen, which turns its ticker mode off.
    final navigator = Navigator.of(tester.element(find.byType(SearchScreen)));
    unawaited(
      navigator.push(
        PageRouteBuilder<void>(
          pageBuilder: (context, _, _) =>
              const ColoredBox(color: Color(0xFF000000)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final p1 = csEntry('P', provider: 'P1');
    final p2 = csEntry('P', provider: 'P2');
    await _give(tester, views, viewOf([a, p1, p2, q, ...rest]));
    await _give(
      tester,
      views,
      viewOf([
        a,
        p1,
        p2,
        csEntry('Q', provider: 'Q1'),
        csEntry('Q', provider: 'Q2'),
        ...rest,
      ]),
    );
    sources.searchOf(e).answer(['Dune ${e.plugin.id}']);
    await tester.pump();
    navigator.pop();
    await tester.pump();
    // Asked as the screen reads the view again.
    sources.searchOf(p2).answer(['Dune P2']);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getRect(_section(c, skipOffstage: false)), cAt);
    expect(position.pixels, closeTo(extent * 2.5, 0.01));
  });

  testWidgets('every control has semantics: the field, the provider pill, a '
      "card, a section's heading and Retry", (tester) async {
    final semantics = tester.ensureSemantics();
    // Disposed in a finally block, not with addTearDown: the framework's
    // end-of-test check runs before the tear-downs (1E Ruling 26).
    try {
      final sources = FakeSearchSources();
      final a = skyEntry('com.a');
      final f = skyEntry('com.f');
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf([a, f])),
      );
      expect(
        tester.getSemantics(_field),
        // An empty field is named by its hint.
        isSemantics(label: 'Search movies, series…', isTextField: true),
      );
      expect(
        tester.getSemantics(findStop('search-provider')),
        isSemantics(
          label: 'Search in: All providers',
          isButton: true,
          hasTapAction: true,
        ),
      );
      await _type(tester, 'dune');
      // More than its row has in sight, so its heading opens its grid.
      sources.searchOf(a).answer([
        'Dune',
        for (var n = 1; n < 12; n++) 'Dune $n',
      ]);
      sources.searchOf(f).fail(ExtensionCancelled(f.plugin));
      await tester.pump();
      // A card with a menu has a ⋯ off a TV, and the ⋯'s wrapper round its
      // control: its button is its NfInteractive, the first (the kit's doc).
      expect(
        tester.getSemantics(
          find
              .descendant(
                of: _card('Dune'),
                matching: find.byType(NfInteractive),
              )
              .first,
        ),
        isSemantics(label: 'Dune', isButton: true, hasTapAction: true),
      );
      // The heading, a button too, is named by its title, its tag and its
      // note, and then by what it opens (plan 3G, Ruling 3G-16).
      expect(
        tester.getSemantics(findStop('search-${a.id}.viewAll')),
        isSemantics(
          label: 'com.a, SkyStream, 12 results, ${_l10n.viewAll}',
          isHeader: true,
          isButton: true,
          hasTapAction: true,
        ),
      );
      // f, cut short with nothing, collapsed to its chip: its Retry is the
      // chip's (plan 3G, Ruling 3G-15).
      expect(
        tester.getSemantics(findStop('search-chips.${f.id}')),
        isSemantics(
          label: "com.f, couldn't search. Retry",
          isButton: true,
          hasTapAction: true,
        ),
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
    'right to left: the field starts with its glyph on the right, and '
    'a rail runs from the right',
    (tester) async {
      final sources = FakeSearchSources();
      final a = skyEntry('com.a');
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf([a])),
        locale: const Locale('ar'),
      );
      await _type(tester, 'dune');
      sources.searchOf(a).answer(['Dune', 'Dune: Part Two']);
      await tester.pump();
      expect(
        Directionality.of(tester.element(find.byType(SearchScreen))),
        TextDirection.rtl,
      );
      expect(
        tester
            .getRect(
              find.descendant(
                of: findStop('search-field'),
                matching: find.byIcon(NfIcons.search),
              ),
            )
            .left,
        greaterThanOrEqualTo(tester.getRect(_field).right),
      );
      expect(
        tester.getRect(_card('Dune')).left,
        greaterThan(tester.getRect(_card('Dune: Part Two')).left),
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final reduceMotion in [true, false]) {
    testWidgets('desktop, Reduce Motion $reduceMotion: a card\'s focus ring '
        'grows only without it', (tester) async {
      // As the developer page's test reads it: the card's state layer fades
      // in over 50 ms, which Reduce Motion allows, and 60 ms later it has
      // ended. What still runs is the ring's growth, which takes 150 ms,
      // unless it is reduced (1E Ruling 29; 1C Ruling 144).
      debugSemanticsDisableAnimations = false;
      addTearDown(() => debugSemanticsDisableAnimations = null);
      final sources = FakeSearchSources();
      final a = skyEntry('com.a');
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf([a])),
        preset: FormFactorPreset.desktop,
        reduceMotion: reduceMotion,
      );
      _controller(tester).submit('dune');
      await tester.pump();
      sources.searchOf(a).answer(['Dune', 'Dune: Part Two']);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      // The cursor stands in the field as Search opens. The field leaves it
      // first, as Flutter's own decoration of it moves then.
      _editable(tester).focusNode.unfocus();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isFalse, reason: 'at rest');
      final screen = tester.element(find.byType(SearchScreen));
      InputModalityScope.revealFocus(screen);
      FocusEngine.of(screen)
          .focusStop(FocusMemory.routeKeyOf(screen), 'search-${a.id}.1');
      await tester.pump();
      await tester.pump(); // programmatic focus needs two pumps
      expectFocus('search-${a.id}.1');
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.hasRunningAnimations, !reduceMotion);
    });
  }

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    for (final (name, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
      testWidgets('golden: search, ${preset.name}, $name', (tester) async {
        // On a TV redrawn as U3, the keyboard column beside the results (plan
        // 3T, Ruling 3T-20); the query is written into the field by its
        // entry, as Ruling 3T-13(i) has the TV goldens do.
        final sources = FakeSearchSources();
        final entry = _Entry('dune');
        final results = skyEntry('com.results', name: 'Template');
        final searching = csEntry('Searching', provider: 'Big Catalog');
        final failed = skyEntry('com.failed', name: 'Slow Site');
        final none = addonEntry('none.test');
        await _pump(
          tester,
          sources: sources,
          views: Stream.value(viewOf([results, searching, failed, none])),
          preset: preset,
          locale: locale,
          entry: entry,
        );
        if (preset.isTv) {
          await press(tester, 'O');
          await tester.pump();
        } else {
          await _type(tester, 'dune');
        }
        sources.searchOf(results).answer([
          'Dune',
          'Dune: Part Two',
          'Dune Drifter',
          'Dunes of Mars',
        ]);
        sources
            .searchOf(failed)
            .fail(
              ExtensionTimedOut(failed.plugin, const Duration(seconds: 90)),
            );
        sources.stremio.single.batch(none.plugin, const []);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(SearchScreen),
          matchesGoldenFile('goldens/search_${preset.name}_$name.png'),
        );
      }, skip: skipGoldens);
    }
  }

  testWidgets("a new query's rails start at their start: a rail scrolled in "
      'the last query opens at offset 0', (tester) async {
    final sources = FakeSearchSources();
    final a = skyEntry('com.a');
    await _pump(tester, sources: sources, views: Stream.value(viewOf([a])));
    await _type(tester, 'dune');
    sources.searchOf(a).answer([for (var i = 0; i < 10; i++) 'Dune $i']);
    await tester.pump();
    _railOf(tester, a).jumpTo(600);
    await tester.pump();
    expect(_railOf(tester, a).pixels, 600);

    await _type(tester, 'dune part');
    sources.searchOf(a).answer([for (var i = 0; i < 10; i++) 'Dune Part $i']);
    await tester.pump();
    expect(_card('Dune Part 0'), findsOneWidget);
    expect(_railOf(tester, a).pixels, 0);
  });

  // Plan 3E, Task 3E-2a (Rulings 3E-9 and 3E-10; I2): Search's rails pass no
  // generation, so a query's cards are its own whatever its count; and a
  // rail's title is one line of its own, cut with an ellipsis and heard
  // whole.

  testWidgets('a second query with as many hits shows its own cards', (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final a = skyEntry('com.a');
    await _pump(tester, sources: sources, views: Stream.value(viewOf([a])));
    List<String> shown() => [
      for (final card in tester.widgetList<NfPosterCard>(
        find.byType(NfPosterCard),
      ))
        card.title,
    ];
    await _type(tester, 'dune');
    sources.searchOf(a).answer(['Dune', 'Dune: Part Two', 'Dune Messiah']);
    await tester.pump();
    expect(shown(), ['Dune', 'Dune: Part Two', 'Dune Messiah']);

    await _type(tester, 'alien');
    sources.searchOf(a).answer(['Alien', 'Aliens', 'Alien 3']);
    await tester.pump();
    expect(tester.widget<NfRail>(find.byType(NfRail)).itemCount, 3);
    expect(shown(), ['Alien', 'Aliens', 'Alien 3']);
  });

  testWidgets("a provider's long name is cut on its rail's one line", (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    const name =
        'A provider whose name is far longer than one line of a rail can hold';
    for (final locale in [null, const Locale('ar')]) {
      final sources = FakeSearchSources();
      final a = skyEntry('com.a', name: name);
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf([a])),
        locale: locale,
      );
      await _type(tester, 'dune');
      sources.searchOf(a).answer(['Dune', 'Dune: Part Two']);
      await tester.pump();
      final title = find.descendant(
        of: find.byType(NfRail),
        matching: find.text(name),
      );
      final context = tester.element(title);
      // The rail's own one line, at the page's text scale, cut.
      expect(
        [
          tester.widget<Text>(title).maxLines,
          tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
          tester.getSize(title).height,
        ],
        [
          1,
          isTrue,
          scaledLineHeight(
            MediaQuery.textScalerOf(context),
            context.nf.typography.titleM,
          ),
        ],
        reason: '$locale',
      );
      // Heard whole, one heading of the name, its system's tag and the note
      // (plan 3G, Ruling 3G-12).
      final node = tester.getSemantics(title);
      expect(node, isSemantics(isHeader: true), reason: '$locale');
      final l10n = lookupAppLocalizations(locale ?? const Locale('en'));
      // Where the count has no Arabic words, it is kept in its own order there.
      final count = inOwnDirection(context, l10n.searchSectionResults(2));
      expect(node.label, '$name, SkyStream, $count', reason: '$locale');
    }
    handle.dispose();
  });

  testWidgets('TV: a split during a reveal keeps the focused card fully on '
      'screen, in its place', (tester) async {
    final a = skyEntry('com.a');
    final p = csEntry('P', state: SearchableState.pending);
    final k = skyEntry('com.k');
    final l = skyEntry('com.l');
    final m = skyEntry('com.m');
    final n = skyEntry('com.n');

    /// Walks to k's first card, then Down to l's, and gives [split] the
    /// moment l's reveal is under way; then lets it all settle, and gives
    /// where l's first card is.
    Future<Rect> walk({required bool split}) async {
      final sources = FakeSearchSources();
      final views = _views();
      await _pump(
        tester,
        sources: sources,
        views: views.stream,
        preset: FormFactorPreset.tv,
        entry: _Entry('dune'),
      );
      await _give(tester, views, viewOf([a, p, k, l, m, n]));
      await press(tester, 'O');
      await tester.pump();
      for (final entry in [a, k, l, m, n]) {
        sources.searchOf(entry).answer(['Dune ${entry.plugin.id}']);
      }
      await tester.pump();
      // p, as its plugin loads, searches and has no stop (Ruling 3G-64 (5)):
      // two presses from the provider pill reach k's first card, past a's.
      // Since plan 3T the letter grid lies under the field (Ruling 3T-2), whose
      // Down enters it (Ruling 3T-8).
      await _focusOn(tester, 'search-provider');
      await press(tester, 'DD');
      expectFocus('search-${k.id}.0');
      await tester.pump(const Duration(seconds: 1));
      await press(tester, 'D');
      expectFocus('search-${l.id}.0');
      final position = tester
          .state<ScrollableState>(_sectionsScroll())
          .position;
      expect(
        position.isScrollingNotifier.value,
        isTrue,
        reason: "l's reveal is under way",
      );
      if (split) {
        await _give(
          tester,
          views,
          viewOf([
            a,
            csEntry('P', provider: 'P1'),
            csEntry('P', provider: 'P2'),
            k,
            l,
            m,
            n,
          ]),
        );
      }
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expectFocus('search-${l.id}.0');
      return tester.getRect(_card('Dune com.l'));
    }

    final place = await walk(split: false);
    final screen = Offset.zero & FormFactorPreset.tv.logicalSize;
    expect(screen.top <= place.top && place.bottom <= screen.bottom, isTrue);
    expect(await walk(split: true), place);
  });

  testWidgets('a searching section shows its header over still skeleton '
      'cards: with sections searching and nothing changing, no ticker runs, '
      'off screen too', (tester) async {
    final sources = FakeSearchSources();
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e', 'f', 'g'])
        skyEntry('com.$name'),
    ];
    await _pump(tester, sources: sources, views: Stream.value(viewOf(entries)));
    await _type(tester, 'dune');
    // The first has answered; the others search, the fourth of them built below
    // the screen.
    sources.searchOf(entries[0]).answer(['Dune ${entries[0].plugin.id}']);
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(find.byType(NfSpinner, skipOffstage: false), findsNothing);
    for (final searching in [entries[1], entries[3]]) {
      final section = _section(searching, skipOffstage: false);
      expect(section, findsOneWidget, reason: '${searching.id} is built');
      // Its header, its system's tag and its provider's name, and no line
      // (plan 3G, Ruling 3G-64 (1)).
      for (final (text, found) in [
        ('SKYSTREAM', findsOneWidget),
        (searching.name, findsOneWidget),
        ('Loading…', findsNothing),
      ]) {
        expect(
          find.descendant(
            of: section,
            matching: find.text(text, skipOffstage: false),
          ),
          found,
          reason: '${searching.id}: $text',
        );
      }
      expect(
        find.descendant(
          of: section,
          matching: find.byType(NfSkeleton, skipOffstage: false),
        ),
        findsWidgets,
      );
    }
    expect(
      tester.getRect(_section(entries[3], skipOffstage: false)).top,
      greaterThan(FormFactorPreset.phonePortrait.logicalSize.height),
      reason: 'the fourth is off screen',
    );
  });

  testWidgets('TV: Down passes each section that searches, which has no stop, '
      'to the next section with cards; it reads its header and no line, and '
      'asks nothing', (tester) async {
    // Plan 3G, Ruling 3G-64 (5): a searching section, its provider loading or
    // not, has no stop. Between two with cards it is one that landed and runs
    // again; any other stands below them (plan 3I, decision 6). The list builds
    // one section past each edge (Ruling 3G-68 (1)), so one such section lies
    // between two with cards here: a longer run is Task 3G-15b's entry rule.
    final semantics = tester.ensureSemantics();
    try {
      final sources = FakeSearchSources();
      final navigator = FakeNavigator();
      final first = skyEntry('com.first');
      final searching = skyEntry('com.searching');
      final second = skyEntry('com.second');
      final waiting = skyEntry('com.waiting', state: SearchableState.pending);
      final none = skyEntry('com.none');
      final broken = skyEntry('com.broken', state: SearchableState.failed);
      final third = skyEntry('com.third');
      final again = skyEntry('com.again');
      final fourth = skyEntry('com.fourth');
      final all = [
        first,
        searching,
        second,
        waiting,
        none,
        broken,
        third,
        again,
        fourth,
      ];
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf(all)),
        preset: FormFactorPreset.tv,
        navigator: navigator,
        overrides: [heldSearch],
      );
      await holdSearch(
        tester,
        heldQuery(
          landedSections(
            all,
            again: {
              for (final entry in [searching, waiting, again])
                all.indexOf(entry),
            },
            changed: {
              none: heldSection(none, SearchSectionStatus.none),
              broken: heldSection(
                broken,
                SearchSectionStatus.failed,
                failure: FailureReason.other,
              ),
            },
          ),
        ),
      );
      // None, and a provider that could not load, collapse to their chips,
      // which are no stops (plan 3G, Rulings 3G-15 and 3G-62): Down passes
      // them.
      for (final entry in [none, broken]) {
        expect(_section(entry, skipOffstage: false), findsNothing);
        expect(findStop('search-chips.${entry.id}'), findsNothing);
      }

      // Into the results from the provider pill: since plan 3T the letter grid
      // lies under the field (Ruling 3T-2), whose Down enters it (Ruling
      // 3T-8).
      await _focusOn(tester, 'search-provider');
      await press(tester, 'D');
      expectFocus('search-${first.id}.0');
      for (final (passed, next) in [
        (searching, second),
        (waiting, third),
        (again, fourth),
      ]) {
        final section = _section(passed, skipOffstage: false);
        expect(section, findsOneWidget, reason: '${passed.id} is built');
        expect(
          find.descendant(
            of: section,
            matching: find.byType(FocusStop, skipOffstage: false),
          ),
          findsNothing,
          reason: '${passed.id} has no stop',
        );
        for (final line in ['Loading…', 'Waiting for it to load']) {
          expect(
            find.descendant(
              of: section,
              matching: find.text(line, skipOffstage: false),
            ),
            findsNothing,
            reason: '${passed.id}: $line',
          );
        }
        // It reads its header: its system's tag and its provider's name, and
        // no note while it searches.
        final title = find.descendant(
          of: section,
          matching: find.text(passed.name, skipOffstage: false),
        );
        expect(
          tester.getSemantics(title),
          isSemantics(isHeader: true, label: '${passed.name}, SkyStream'),
          reason: passed.id,
        );
        await press(tester, 'D');
        expectFocus('search-${next.id}.0');
      }
      await press(tester, 'O');
      expect(navigator.targets.single.name, 'Dune ${fourth.name} 0');
      expect(sources.searches, isEmpty, reason: 'and asks nothing');
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('a cut-short section whose provider left the view, or loads '
      'again, shows no Retry, which would ask nothing', (tester) async {
    final sources = FakeSearchSources();
    final views = _views();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    final p = csEntry('P', state: SearchableState.pending);
    await _pump(tester, sources: sources, views: views.stream);
    await _give(tester, views, viewOf([a, b, p]));
    await _type(tester, 'dune');
    sources.searchOf(a).fail(ExtensionCancelled(a.plugin));
    sources.searchOf(b).fail(ExtensionCancelled(b.plugin));
    await tester.pump();
    // Cut short with nothing, each collapsed to its chip, whose Retry is a
    // stop (plan 3G, Ruling 3G-15).
    expect(findStop('search-chips.${a.id}'), findsOneWidget);
    expect(findStop('search-chips.${b.id}'), findsOneWidget);

    // a leaves the view; b is in it, loading again; the pending plugin
    // leaves it too, before it ever loaded.
    await _give(
      tester,
      views,
      viewOf([skyEntry('com.b', state: SearchableState.pending)]),
    );
    for (final entry in [a, b, p]) {
      expect(
        _section(entry, skipOffstage: false),
        findsNothing,
        reason: '${entry.id} collapsed to its chip',
      );
      expect(_chipOf(tester, entry).value, 'failed', reason: entry.id);
      expect(
        findStop('search-chips.${entry.id}'),
        findsNothing,
        reason: entry.id,
      );
    }

    // b ready again: its Retry comes back.
    await _give(tester, views, viewOf([b]));
    expect(findStop('search-chips.${b.id}'), findsOneWidget);
    expect(findStop('search-chips.${a.id}'), findsNothing);
  });

  testWidgets('an answer rebuilds neither the bar nor a section that did not '
      'change: each keeps its element and its widget', (tester) async {
    final sources = FakeSearchSources();
    final views = _views();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    final c = skyEntry('com.c');
    await _pump(tester, sources: sources, views: views.stream);
    await _give(tester, views, viewOf([a, b, c]));
    await _type(tester, 'dune');
    sources.searchOf(a).answer(['Dune a']);
    await tester.pump();
    final aElement = tester.element(_section(a));
    final aWidget = tester.widget<SearchSectionView>(_section(a));
    final field = tester.widget<NfTextField>(find.byType(NfTextField));

    // b answers while c still searches: the tab stays searching.
    sources.searchOf(b).answer(['Dune b']);
    await tester.pump();
    expect(_card('Dune b'), findsOneWidget);
    expect(tester.element(_section(a)), same(aElement));
    expect(tester.widget<SearchSectionView>(_section(a)), same(aWidget));
    expect(
      tester.widget<NfTextField>(find.byType(NfTextField)),
      same(field),
      reason: 'the bar is not built again',
    );

    // A provider joins: the list is built again for it, and a keeps its
    // widget all the same.
    await _give(tester, views, viewOf([a, b, c, skyEntry('com.d')]));
    expect(_section(skyEntry('com.d'), skipOffstage: false), findsOneWidget);
    expect(tester.element(_section(a)), same(aElement));
    expect(tester.widget<SearchSectionView>(_section(a)), same(aWidget));
  });

  testWidgets('TV: a section that answers below the focused card, after a '
      'Retry too, leaves focus on that card and the list where it was; Down '
      'enters it on its first card, its rail at its start', (tester) async {
    final sources = FakeSearchSources();
    final views = _views();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    final f = skyEntry('com.f');
    await _pump(
      tester,
      sources: sources,
      views: views.stream,
      preset: FormFactorPreset.tv,
      entry: _Entry('dune'),
    );
    await _give(tester, views, viewOf([a, b, f]));
    await press(tester, 'O');
    await tester.pump();
    sources.searchOf(a).answer(['Dune A0']);
    sources
        .searchOf(f)
        .fail(ExtensionTimedOut(f.plugin, const Duration(seconds: 60)));
    await tester.pump();
    final position = tester.state<ScrollableState>(_sectionsScroll()).position;

    /// Answers [entry]'s search with 20 titles, focus on the card [above],
    /// and checks that focus stays on it, with the list where it was and
    /// [entry]'s rail at 0; then that Down enters [entry] on its first card,
    /// its rail still at 0.
    Future<void> answerBelow(
      SearchableProvider entry,
      String above,
      String when,
    ) async {
      expectFocus(above);
      await tester.pump(const Duration(seconds: 1));
      final pixels = position.pixels;
      sources.searchOf(entry).answer([
        for (var index = 0; index < 20; index++)
          'Dune ${entry.plugin.id} $index',
      ]);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expectFocus(above);
      expect(position.pixels, pixels, reason: when);
      expect(_railOf(tester, entry).pixels, 0, reason: when);
      await press(tester, 'D');
      expectFocus('search-${entry.id}.0');
      expect(_railOf(tester, entry).pixels, 0, reason: when);
    }

    // Down walks onto f's chip, the band's stop: f failed, and collapsed to
    // it (plan 3G, Ruling 3G-15). Down again reaches a's first card, b
    // searching below it with no stop (Ruling 3G-64 (5)). From the scope
    // pill, past the field's ×, which its text shows: since plan 3T the
    // field's Down enters the letter grid, and a pill's is the results'
    // entry (Ruling 3T-8).
    await press(tester, 'RR');
    expectFocus('search-provider');
    await press(tester, 'D');
    expectFocus('search-chips.${f.id}');
    await press(tester, 'D');
    await answerBelow(b, 'search-${a.id}.0', 'b answered');
    // Up goes to a's card, then on from the first section to the chips,
    // entered on f's chip, their one stop (Ruling 3G-68(4)). The chip's
    // Retry runs f again, its section back after b's, and hands focus to the
    // first card of the first section with hits (Ruling 3G-63); Down walks
    // onto b's first card, f searching below it.
    await press(tester, 'U');
    expectFocus('search-${a.id}.0');
    await press(tester, 'U');
    await tester.pump(const Duration(seconds: 1));
    expectFocus('search-chips.${f.id}');
    await press(tester, 'O');
    await tester.pump();
    await tester.pump();
    expectFocus('search-${a.id}.0');
    await press(tester, 'D');
    await answerBelow(f, 'search-${b.id}.0', 'f answered after Retry');
  });

  for (final (change, providers) in [
    ('splits into two providers', ['P1', 'P2']),
    (
      'becomes one section with a new id, as a CloudStream plugin does,',
      ['P1'],
    ),
  ]) {
    testWidgets('TV: a pending plugin that $change while focus is on the '
        'card above it leaves that card and the list where they are: the new '
        'sections start where the pending one did', (tester) async {
      final sources = FakeSearchSources();
      final views = _views();
      final a = skyEntry('com.a');
      final p = csEntry('P', state: SearchableState.pending);
      final k = skyEntry('com.k');
      final l = skyEntry('com.l');
      await _pump(
        tester,
        sources: sources,
        views: views.stream,
        preset: FormFactorPreset.tv,
        entry: _Entry('dune'),
      );
      await _give(tester, views, viewOf([a, p, k, l]));
      await press(tester, 'O');
      await tester.pump();
      for (final entry in [a, k, l]) {
        sources.searchOf(entry).answer(['Dune ${entry.plugin.id}']);
      }
      await tester.pump();
      // a's first card, k's, then l's, the last that has answered: p, whose
      // plugin loads, stands below it (plan 3I, decision 6). From the provider
      // pill: since plan 3T the letter grid lies under the field (Ruling 3T-2),
      // whose Down enters it (Ruling 3T-8).
      await _focusOn(tester, 'search-provider');
      await press(tester, 'DDD');
      expectFocus('search-${l.id}.0');
      await tester.pump(const Duration(seconds: 1));
      final position = tester
          .state<ScrollableState>(_sectionsScroll())
          .position;
      final pixels = position.pixels;
      final place = tester.getRect(_section(p, skipOffstage: false));
      final card = tester.getRect(_card('Dune com.l'));
      // The card's own node: focus is never lost and found again.
      final node = FocusManager.instance.primaryFocus;

      final loaded = [
        for (final name in providers) csEntry('P', provider: name),
      ];
      await _give(tester, views, viewOf([a, ...loaded, k, l]));
      await tester.pump(const Duration(seconds: 1));
      expectFocus('search-${l.id}.0');
      expect(FocusManager.instance.primaryFocus, same(node));
      expect(
        tester.getRect(_card('Dune com.l')),
        card,
        reason: 'the focused card did not move',
      );
      expect(position.pixels, pixels, reason: 'nor did the list');
      expect(
        tester.getRect(_section(loaded.first, skipOffstage: false)),
        place,
        reason: 'the first new section is where the pending one was',
      );
    });
  }

  testWidgets('desktop: a pending plugin that splits as a provider joins, both '
      'before the focused card in the source order, leaves that card and the '
      'list where they were', (tester) async {
    final sources = FakeSearchSources();
    final views = _views();
    final p = csEntry('P', state: SearchableState.pending);
    final a = skyEntry('com.a');
    final k = skyEntry('com.k');
    await _pump(
      tester,
      sources: sources,
      views: views.stream,
      preset: FormFactorPreset.desktop,
    );
    await _give(tester, views, viewOf([p, a, k]));
    await _type(tester, 'dune');
    for (final entry in [a, k]) {
      sources.searchOf(entry).answer(['Dune ${entry.plugin.id}']);
    }
    await tester.pump();
    // Keyboard focus on the provider pill, then Down to a's chip, the nearest
    // stop below, and to a's one card: a, which has answered, stands first. Its
    // reveal comes to rest.
    final context = tester.element(find.byType(SearchScreen));
    final engine = FocusEngine.of(context);
    final routeKey = FocusMemory.routeKeyOf(context);
    expect(engine.focusStop(routeKey, 'search-provider'), isTrue);
    await tester.pump();
    await press(tester, 'D');
    expectFocus('search-chips.${a.id}');
    await press(tester, 'D');
    expectFocus('search-${a.id}.0');
    await tester.pump(const Duration(seconds: 1));
    expectFocus('search-${a.id}.0');
    final position = tester.state<ScrollableState>(_sectionsScroll()).position;
    expect(position.isScrollingNotifier.value, isFalse);
    final pixels = position.pixels;
    final card = tester.getRect(_card('Dune com.a'));

    // The plugin's providers come in its place, and a provider joins: they
    // search, so they stand below a and k (plan 3I, decision 6).
    final p1 = csEntry('P', provider: 'P1');
    final p2 = csEntry('P', provider: 'P2');
    await _give(tester, views, viewOf([skyEntry('com.j'), p1, p2, a, k]));
    await tester.pump(const Duration(seconds: 1));
    expectFocus('search-${a.id}.0');
    expect(position.pixels, pixels);
    expect(tester.getRect(_card('Dune com.a')), card);
    _expectOrder(tester, [
      for (final entry in [a, k, skyEntry('com.j'), p1, p2]) entry.id,
    ], 'joined and split');
  });

  testWidgets('phone: a section that answers while focus is hidden on a card '
      'moves neither focus nor the list, as the kit leaves a touch be', (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final views = _views();
    final entries = [
      for (final name in ['a', 'b', 'c', 'd', 'e']) skyEntry('com.$name'),
    ];
    final b = entries[1];
    await _pump(tester, sources: sources, views: views.stream);
    await _give(tester, views, viewOf(entries));
    await _type(tester, 'dune');
    for (final entry in entries) {
      if (entry != b) {
        sources.searchOf(entry).answer(['Dune ${entry.plugin.id}']);
      }
    }
    await tester.pump();
    // Focus on c's first card, hidden, as a phone keeps it after a keyboard
    // has gone. Then the list scrolled until half of c is above its top. b
    // searches, below all the others.
    final c = entries[2];
    final context = tester.element(_section(c, skipOffstage: false));
    final engine = FocusEngine.of(context);
    final routeKey = FocusMemory.routeKeyOf(context);
    expect(engine.focusStop(routeKey, 'search-${c.id}.0'), isTrue);
    await tester.pump();
    final node = FocusManager.instance.primaryFocus;
    final position = tester.state<ScrollableState>(_sectionsScroll()).position;
    final top = tester
        .getRect(find.byKey(const ValueKey<String>('search-sections')))
        .top;
    final cAt = tester.getRect(_section(c));
    position.jumpTo(position.pixels + cAt.top - top + cAt.height / 2);
    await tester.pump();
    final pixels = position.pixels;

    sources.searchOf(b).answer(['Dune B0', 'Dune B1']);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    _expectOrder(tester, [
      for (final entry in entries)
        if (entry != b) entry.id,
      b.id,
    ], 'b answered');
    expect(focusedStopId(), 'search-${c.id}.0');
    expect(FocusManager.instance.primaryFocus, same(node));
    expect(position.pixels, pixels, reason: 'the list did not move');
  });

  testWidgets('TV: a section that answers as a page opens over the screen '
      'leaves focus on the page', (tester) async {
    final sources = FakeSearchSources();
    final views = _views();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    await _pump(
      tester,
      sources: sources,
      views: views.stream,
      preset: FormFactorPreset.tv,
      entry: _Entry('dune'),
    );
    await _give(tester, views, viewOf([a, b]));
    await press(tester, 'O');
    await tester.pump();
    sources.searchOf(a).answer(['Dune A0']);
    await tester.pump();
    // a's first card, b searching below it with no stop (plan 3G, Ruling
    // 3G-64 (5)), from the provider pill: since plan 3T the letter grid lies
    // under the field (Ruling 3T-2), whose Down enters it (Ruling 3T-8).
    await _focusOn(tester, 'search-provider');
    await press(tester, 'D');
    expectFocus('search-${a.id}.0');
    await tester.pump(const Duration(seconds: 1));

    final page = FocusNode(debugLabel: 'page');
    addTearDown(page.dispose);
    unawaited(
      Navigator.of(tester.element(find.byType(SearchScreen))).push(
        PageRouteBuilder<void>(
          pageBuilder: (context, _, _) => Focus(
            focusNode: page,
            autofocus: true,
            child: const ColoredBox(color: Color(0xFF000000)),
          ),
        ),
      ),
    );
    sources.searchOf(b).answer(['Dune B0', 'Dune B1']);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(page.hasPrimaryFocus, isTrue, reason: 'focus is on the page');
  });

  testWidgets('desktop: a Stremio section that grows under keyboard focus on '
      'its first card, which the wheel scrolled part away, asks for no '
      'reveal: the list stays where the wheel left it', (tester) async {
    final sources = FakeSearchSources(catalogs: 2);
    final views = _views();
    final addon = addonEntry('addon.test');
    final rest = [
      for (final name in ['a', 'b', 'c']) skyEntry('com.$name'),
    ];
    await _pump(
      tester,
      sources: sources,
      views: views.stream,
      preset: FormFactorPreset.desktop,
    );
    await _give(tester, views, viewOf([addon, ...rest]));
    await _type(tester, 'dune');
    // Its second catalog is slow, and waited for no longer; the others answer
    // after it, so its section is the first.
    final stremio = sources.stremio.single;
    stremio.batch(addon.plugin, ['Dune S0']);
    await tester.pump(kOtherListsWait);
    for (final entry in rest) {
      sources.searchOf(entry).answer(['Dune ${entry.plugin.id}']);
    }
    await tester.pump();
    // Keyboard focus on the provider pill, then Down to the add-on's chip, the
    // nearest stop below, and to its one card; then the wheel scrolls the list
    // until half of its section is above its top, and the list comes to rest
    // there.
    final context = tester.element(find.byType(SearchScreen));
    final engine = FocusEngine.of(context);
    final routeKey = FocusMemory.routeKeyOf(context);
    expect(engine.focusStop(routeKey, 'search-provider'), isTrue);
    await tester.pump();
    await press(tester, 'D');
    expectFocus('search-chips.${addon.id}');
    await press(tester, 'D');
    expectFocus('search-${addon.id}.0');
    await tester.pump(const Duration(seconds: 1));
    expectFocus('search-${addon.id}.0');
    final position = tester.state<ScrollableState>(_sectionsScroll()).position;
    final top = tester
        .getRect(find.byKey(const ValueKey<String>('search-sections')))
        .top;
    final at = tester.getRect(_section(addon));
    position.jumpTo(position.pixels + at.top - top + at.height / 2);
    await tester.pump();
    final pixels = position.pixels;

    // Its second catalog answers: the section grows, and its first card,
    // still its first stop, keeps focus.
    stremio.batch(addon.plugin, ['Dune S1']);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_card('Dune S1'), findsOneWidget);
    expectFocus('search-${addon.id}.0');
    expect(position.pixels, pixels, reason: 'the list did not move');
  });

  testWidgets('desktop: a section above the focused card that goes, and comes '
      'back in its place, while the list is at rest asks for no reveal again: '
      'the list moves by it alone, and the card keeps its place, part off '
      'screen', (tester) async {
    final a = skyEntry('com.a');
    final p = skyEntry('com.p');
    final rest = [
      for (final name in ['k', 'l', 'm', 'n', 'o']) skyEntry('com.$name'),
    ];
    final k = rest.first;
    final all = [a, p, ...rest];
    await _pump(
      tester,
      sources: FakeSearchSources(),
      views: Stream.value(viewOf(all)),
      preset: FormFactorPreset.desktop,
      overrides: [heldSearch],
    );
    final stands = heldQuery(landedSections(all));
    await holdSearch(tester, stands);
    // Focus on k's first card, as the keys put it there.
    final context = tester.element(_section(k, skipOffstage: false));
    expect(
      FocusEngine.of(context)
          .focusStop(FocusMemory.routeKeyOf(context), 'search-${k.id}.0'),
      isTrue,
    );
    await tester.pump();
    expectFocus('search-${k.id}.0');
    // The wheel scrolls the list until half of k is above its top, and the
    // list comes to rest there.
    final position = tester.state<ScrollableState>(_sectionsScroll()).position;
    final top = tester
        .getRect(find.byKey(const ValueKey<String>('search-sections')))
        .top;
    final kAt = tester.getRect(_section(k));
    final extent =
        kAt.top - tester.getRect(_section(p, skipOffstage: false)).top;
    position.jumpTo(position.pixels + kAt.top - top + kAt.height / 2);
    await tester.pump();
    expect(position.isScrollingNotifier.value, isFalse);
    final pixels = position.pixels;
    final cardOfK = _card('Dune ${k.name} 0');
    final card = tester.getRect(cardOfK);
    expect(card.top, lessThan(top), reason: 'the card is part off screen');

    // p ran again in its place and found nothing: it goes, to its chip.
    await holdSearch(
      tester,
      heldQuery(
        landedSections(
          all,
          changed: {p: heldSection(p, SearchSectionStatus.none, landed: 2)},
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(_section(p, skipOffstage: false), findsNothing);
    expectFocus('search-${k.id}.0');
    expect(position.pixels, closeTo(pixels - extent, 0.01));
    expect(tester.getRect(cardOfK), card);

    // And stands there again.
    await holdSearch(tester, stands);
    await tester.pump(const Duration(seconds: 1));
    expect(_section(p, skipOffstage: false), findsOneWidget);
    expectFocus('search-${k.id}.0');
    expect(position.pixels, closeTo(pixels, 0.01));
    expect(tester.getRect(cardOfK), card);
  });

  // Plan 3G, Task 3G-13: the idle state's title and none's, in the words of
  // plan 3G's string table.
  for (final (locale, idle, nothing) in [
    ('hi', 'अपने प्रदाताओं में खोजें', '“dune” के लिए कोई परिणाम नहीं'),
    ('kn', 'ನಿಮ್ಮ ಪ್ರೊವೈಡರ್‌ಗಳಲ್ಲಿ ಹುಡುಕಿ', '“dune” ಗೆ ಯಾವುದೇ ಫಲಿತಾಂಶಗಳಿಲ್ಲ'),
  ]) {
    testWidgets('$locale: the idle title and "no results" read as '
        'written', (tester) async {
      final sources = FakeSearchSources();
      final a = skyEntry('com.a');
      await _pump(
        tester,
        sources: sources,
        views: Stream.value(viewOf([a])),
        locale: Locale(locale),
      );
      expect(find.text(idle), findsOneWidget);
      _controller(tester).submit('dune');
      await tester.pump();
      sources.searchOf(a).answer(const []);
      await tester.pump();
      expect(find.text(nothing), findsOneWidget);
    });
  }

  // Over the real router (pumpRouterApp), with its defaults but for the
  // sources and the view.
  testWidgets('the query and its results survive a tab switch, and nothing '
      'is asked again', (tester) async {
    final sources = FakeSearchSources();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    final app = await pumpRouterApp(
      tester,
      location: '/search',
      overrides: [
        searchSourcesProvider.overrideWithValue(sources),
        searchableProvidersProvider.overrideWith(
          (ref) => Stream.value(viewOf([a, b])),
        ),
        _noHistory,
        KeylessTmdb().override,
      ],
    );
    await _type(tester, 'dune');
    sources.searchOf(a).answer(['Dune']);
    await tester.pump();
    expect(_card('Dune'), findsOneWidget);

    app.router.go('/home');
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen, skipOffstage: false), findsNothing);
    expect(
      sources.searchOf(b).scope.isCancelled,
      isFalse,
      reason:
          "a tab switch unmounts the screen; the search's holder keeps the "
          "query, and b's call runs on",
    );
    sources.searchOf(b).answer(['Dune: Part Two']);
    await tester.pump();

    app.router.go('/search');
    await tester.pumpAndSettle();
    expect(_editable(tester).controller.text, 'dune');
    expect(_card('Dune'), findsOneWidget, reason: 'the results stayed');
    expect(
      _card('Dune: Part Two'),
      findsOneWidget,
      reason: 'with what landed while Search was away',
    );
    expect(find.text('Search your providers'), findsNothing);
    expect(sources.searches, hasLength(2), reason: 'nothing asked again');
  });

  testWidgets('under a pushed title the results stay and the search '
      'pauses; back, it resumes', (tester) async {
    final sources = FakeSearchSources();
    final a = skyEntry('com.a');
    final b = skyEntry('com.b');
    final c = skyEntry('com.c');
    final d = skyEntry('com.d');
    final app = await pumpRouterApp(
      tester,
      location: '/search',
      overrides: [
        searchSourcesProvider.overrideWithValue(sources),
        searchableProvidersProvider.overrideWith(
          (ref) => Stream.value(viewOf([a, b, c, d])),
        ),
        _noHistory,
        KeylessTmdb().override,
      ],
    );
    // The harness's scheduler has two js slots: two searches run at once.
    await _type(tester, 'dune');
    expect(sources.asked, [a.id, b.id]);
    sources.searchOf(a).answer(['Dune']);
    await tester.pump();
    expect(sources.asked, [a.id, b.id, c.id]);

    await tester.tap(_card('Dune'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(app.location, '/title');
    sources.searchOf(b).answer(const []);
    await tester.pump();
    expect(sources.asked, [
      a.id,
      b.id,
      c.id,
    ], reason: 'covered, the search submits nothing new');
    expect(
      find.widgetWithText(NfPosterCard, 'Dune', skipOffstage: false),
      findsOneWidget,
      reason: 'the card stays under the title',
    );

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(app.location, '/search');
    expect(sources.asked, [a.id, b.id, c.id, d.id], reason: 'it resumes');
    expect(_card('Dune'), findsOneWidget, reason: 'the results stayed');
  });

  testWidgets("TV: a new query's rails are entered on their first card, not "
      "the one the last query's left, and start at their start", (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final a = skyEntry('com.a');
    await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      location: '/search',
      overrides: [
        searchSourcesProvider.overrideWithValue(sources),
        searchableProvidersProvider.overrideWith(
          (ref) => Stream.value(viewOf([a])),
        ),
        _noHistory,
      ],
    );
    expectFocus('search-field');
    // A TV's field takes its text from an entry; here it is set as one would,
    // and the entry confirms it. 3G pressed on past the field's × to the
    // search button, which a TV's bar no longer has (plan 3T, Ruling 3T-7).
    _editable(tester).controller.text = 'dune';
    await tester.pump();
    await _submitOnTv(tester);
    sources.searchOf(a).answer([for (var i = 0; i < 10; i++) 'Dune $i']);
    await tester.pump();
    // Into the results from the provider pill: since plan 3T the letter grid
    // lies under the field (Ruling 3T-2), whose Down enters it (Ruling 3T-8).
    await _focusOn(tester, 'search-provider');
    await press(tester, 'D');
    expectFocus('search-${a.id}.0');
    await press(tester, 'RRRRRR');
    expectFocus('search-${a.id}.6');
    await tester.pump(const Duration(seconds: 1));
    expect(_railOf(tester, a).pixels, greaterThan(0));
    // Up enters the bar on the stop it was left on, the provider pill, focused
    // since the submit. Since plan 3T a TV submits from the field (Ruling
    // 3T-7) and enters the results from the pills (Ruling 3T-8), so this
    // tells no forgotten memory from a kept one; the new query's first card,
    // below, does.
    await press(tester, 'U');
    expectFocus('search-provider');

    await _focusOn(tester, 'search-field');
    _editable(tester).controller.text = 'dune part';
    await tester.pump();
    await _submitOnTv(tester);
    sources.searchOf(a).answer([for (var i = 0; i < 10; i++) 'Dune Part $i']);
    await tester.pump();
    expect(_railOf(tester, a).pixels, 0);
    await _focusOn(tester, 'search-provider');
    await press(tester, 'D');
    expectFocus('search-${a.id}.0');
  });

  // Plan 3T (Rulings 3T-17 and 3T-51): search_dpad_hold_test's end stops off
  // a TV. Seven sections of 20 hits, focus put on the first section's first
  // card as the suite puts it (focusStop). Right held 19 repeats: nineteen
  // moves to the section's twentieth card, and the twentieth press moves
  // nothing, as a row off a TV has no end tile. Down is held from there by the
  // window's count in holdEnds. Each key event is drawn as a remote's come,
  // two frames apart, and where focus landed is read after it.
  Future<void> holdOffTv(
    WidgetTester tester,
    Size window, {
    double pixelRatio = 2,
    required int downRepeats,
    required List<(int, String)> down,
  }) async {
    final sources = FakeSearchSources();
    final entries = [
      for (var i = 0; i < 7; i++) skyEntry('com.s$i', name: 'S$i'),
    ];
    await _pump(tester, sources: sources, views: Stream.value(viewOf(entries)));
    tester.view.physicalSize = window * pixelRatio;
    tester.view.devicePixelRatio = pixelRatio;
    addTearDown(tester.view.reset);
    await tester.pump();
    await _type(tester, 'dune');
    for (final entry in entries) {
      sources.searchOf(entry).answer([
        for (var n = 0; n < 20; n++) 'Dune ${entry.name} $n',
      ]);
    }
    await tester.pump();
    await tester.pump();
    String stop(SearchableProvider entry, String part) =>
        'search-${entry.id}.$part';
    await _focusOn(tester, stop(entries[0], '0'));
    final landed = <String?>[];
    Future<void> drawn(Duration time) async {
      await tester.pump();
      await tester.pump(time);
      landed.add(focusedStopId());
    }

    await hold(
      tester,
      'R',
      repeats: 19,
      initialDelay: const Duration(milliseconds: 400),
      wait: drawn,
    );
    expect(landed, [
      for (var j = 1; j < 20; j++) stop(entries[0], '$j'),
      stop(entries[0], '19'),
    ], reason: 'Right, press by press');
    landed.clear();
    await hold(
      tester,
      'D',
      repeats: downRepeats,
      initialDelay: const Duration(milliseconds: 400),
      wait: drawn,
    );
    expect(landed, [
      for (final (section, part) in down) stop(entries[section], part),
    ], reason: 'Down, press by press');
    await tester.pumpAndSettle();
    final (section, part) = down.last;
    expectFocus(stop(entries[section], part));
  }

  // The phone at CI's pixel_6 size, 1080 × 2400 px at 2.625, 411 × 914 dp,
  // which the nightly drives the suite on, and in a window a little wider. Down
  // held 10 repeats: eleven moves by the engine, two for each section, its
  // heading and then its row's first card, right under it (Ruling 3T-51), and
  // last the seventh's heading.
  for (final (window, pixelRatio) in const [
    (Size(1080 / 2.625, 2400 / 2.625), 2.625),
    (Size(480, 960), 2.0),
  ]) {
    testWidgets('on a phone ${window.width.round()} dp wide Right held 19 '
        "repeats from the first card ends on the first section's twentieth "
        "card, and Down held 10 repeats from there on the seventh section's "
        "heading, search-<seventh>.viewAll, each section's heading then its "
        'first card', (tester) async {
      await holdOffTv(
        tester,
        window,
        pixelRatio: pixelRatio,
        downRepeats: holdEnds.phone.downRepeats,
        down: [
          for (var k = 1; k < 6; k++) ...[(k, 'viewAll'), (k, '0')],
          (6, 'viewAll'),
        ],
      );
    });
  }

  // A wider window. Right leaves focus at the window's right edge, where the
  // second section's row lies nearer than its heading at the far start, by the
  // kit's rule for Up and Down, Android's own: Down enters the row on its first
  // card. From there each heading stands right under focus, and the cards right
  // under their heading, so every section after takes two presses.
  for (final window in const [
    Size(holdWideFrom, 960),
    Size(744, 1133),
    Size(800, 1280),
    Size(1280, 720),
    Size(1728, 1000),
  ]) {
    testWidgets('in a window of ${window.width} x ${window.height} Down held '
        "10 repeats from the first section's twentieth card ends on the "
        "seventh section's first card, the second section's first card and "
        "then each section's heading and first card", (tester) async {
      await holdOffTv(
        tester,
        window,
        downRepeats: holdEnds.wide.downRepeats,
        down: [
          (1, '0'),
          for (var k = 2; k < 7; k++) ...[(k, 'viewAll'), (k, '0')],
        ],
      );
    });
  }

  testWidgets('on a computer the cursor stands in the field as Search opens '
      'with nothing searched', (tester) async {
    for (final (preset, isInField) in [
      (FormFactorPreset.desktop, true),
      (FormFactorPreset.tabletLandscape, false),
      (FormFactorPreset.phonePortrait, false),
    ]) {
      await _pump(
        tester,
        sources: FakeSearchSources(),
        views: Stream.value(viewOf([skyEntry('com.a')])),
        preset: preset,
      );
      await tester.pump();
      expect(
        _editable(tester).focusNode.hasFocus,
        isInField,
        reason: preset.name,
      );
      if (isInField) {
        // What is typed goes in, and searches.
        await _type(tester, 'glass');
        final container = ProviderScope.containerOf(
          tester.element(find.byType(SearchScreen)),
          listen: false,
        );
        expect(container.read(searchScreenControllerProvider).query, 'glass');
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  // The kit hides focus at every click, and shows none before the first key.
  testWidgets('so it does as a click on its tab opens it', (tester) async {
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.desktop,
      location: '/settings',
      overrides: [
        searchableProvidersProvider.overrideWith(
          (ref) => Stream.value(viewOf([skyEntry('com.a')])),
        ),
      ],
    );
    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is NfInteractive && widget.stopId == 'nav.search',
      ),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(app.location, '/search');
    expect(
      FocusManager.instance.highlightMode,
      FocusHighlightMode.touch,
      reason: 'focus is hidden',
    );
    expect(_editable(tester).focusNode.hasFocus, isTrue);
  });

  testWidgets('on a computer the cursor stays out of a Search that a page '
      'covers as it opens', (tester) async {
    Route<void> page(Widget child) =>
        PageRouteBuilder(pageBuilder: (_, _, _) => child);
    await pumpAppScreen(
      tester,
      Navigator(
        onGenerateInitialRoutes: (_, _) => [
          page(const SearchScreen()),
          page(const SizedBox.expand()),
        ],
      ),
      preset: FormFactorPreset.desktop,
      overrides: [
        ...searchOverrides(
          sources: FakeSearchSources(),
          views: Stream.value(viewOf([skyEntry('com.a')])),
          limits: _wide,
        ),
        appNavigatorProvider.overrideWithValue(FakeNavigator()),
        _noHistory,
        KeylessTmdb().override,
      ],
    );
    await tester.pump();
    final field = tester.widget<EditableText>(
      find.byType(EditableText, skipOffstage: false),
    );
    expect(field.focusNode.hasFocus, isFalse);
  });

  testWidgets('at rest with no query the tab settles', (tester) async {
    // pumpRouterApp settles, and would fail if the tab kept asking for
    // frames: a phone's field takes no focus by itself, so no caret blinks.
    for (final view in [
      viewOf(const []),
      viewOf([skyEntry('com.a')]),
    ]) {
      await pumpRouterApp(
        tester,
        location: '/search',
        overrides: [
          searchableProvidersProvider.overrideWith((ref) => Stream.value(view)),
        ],
      );
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_editable(tester).focusNode.hasFocus, isFalse);
    }
  });
}

EditableText _editable(WidgetTester tester) =>
    tester.widget<EditableText>(_field);
