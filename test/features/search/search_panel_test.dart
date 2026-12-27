// Plan 3G (Task 3G-14; Ruling 3G-18, with Rulings 3G-66, 3G-77 and 3G-78):
// Search's panel, SearchPanel, and where the screen shows it.
//
// - **What it holds:** RECENT SEARCHES with Clear, ten recents with the field
//   empty and four matching while typing, then SUGGESTIONS, TMDB's titles for
//   the text from 2 characters, at most 10, none a shown recent's repeat, and
//   none without a key. Each heading shows only with rows under it, and the
//   panel only while it holds a row.
// - **Its rows:** a recent's row picks it, its × removes it ("Remove <q> from
//   search history"); a suggestion's row picks it, its fill arrow ("Put
//   <title> in the search field") writes the title into the screen's field,
//   the caret at its end, and tells setText, searching nothing and writing no
//   history. A pick goes through the screen's onPick: the field, the kept
//   query (`search-query`), the route's focus memory forgotten, then pick,
//   whose history add is the controller's.
// - **Clear** asks "Clear recent searches?" with Cancel focused, a destructive
//   confirm; confirmed it empties the one store, and Cancel, Esc and Back keep
//   it. The panel stays open under it, and focus goes back to the field.
// - **Where it shows:** before any query it is the body, on every form factor.
//   After one, focusing the field shows it: on a phone in place of the
//   results, which stay built offstage with their tickers off and come back
//   as they were; on a tablet and a desktop as a flyout under the field, as
//   wide as it, over the results, even when the bar takes two lines; on a TV
//   not at all. A submit, a pick, Esc, Back, a tap outside and focus leaving
//   the field and the panel close it, and a tap on a row leaves the field
//   focused until the row hears it. Back closes it before the shell sees it.
//   Held sideways, a phone hides its pill as the panel scrolls, and has it
//   back as the panel closes over results at their top.
//   In the flyout, a × or a fill arrow shows its tooltip on a hover and on
//   key focus. At rest, Esc is the page's Back: on a TV, to the rail.
// - **On macOS,** Esc in the focused field is the platform's (Ruling
//   3G-136): the framework leaves the key, and the text input's
//   `cancelOperation:`, which the field maps to DismissIntent, closes the
//   flyout, focus kept.
// - Right to left mirrors it; under Reduce Motion the flyout opens at once.
//
// The screen is hosted as the shell hosts it (pumpAppScreen), over a
// SearchSources whose answers the test gives and a real LaneScheduler
// (test/support/search_fakes.dart), and over the real router (pumpRouterApp)
// where Back, Esc and the shell's rungs are the case. The history is a
// recording stand-in for searchHistoryProvider, never drift. TMDB's client is
// 3A's own over a scripted network: KeylessTmdb, or KeyedTmdb with a made-up
// key, read as a truth value alone (test/support/search_fakes.dart). Where
// the screen is hosted alone, the controller is the real one, spied on: each
// setText, submit and pick it is told is noted, then done. Right to left is
// Arabic (1E Ruling 30). The goldens skip off Linux (skipGoldens); the Ubuntu
// VM draws them, and none is committed. Every query, title and host is made
// up.
import 'dart:async' show Completer, StreamController, unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/services.dart' show LogicalKeyboardKey, TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        NfButton,
        NfIconButton,
        NfIcons,
        NfMenuRow,
        NfPosterCard,
        NfTopPill,
        nfCaps;
import 'package:sky_core/sky_core.dart' show SearchSectionGrid;
import 'package:sky_extensions/sky_extensions.dart'
    show
        CallScope,
        ExtensionCrashed,
        ExtensionNeedsPerson,
        LaneLimits,
        LaneScheduler;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        focusedStopId,
        press,
        skipGoldens,
        stopNode;
import 'package:skystream/common/browse/grid_source.dart'
    show GridBatch, GridRequest;
import 'package:skystream/common/browse/grid_sources.dart'
    show gridSourceProvider;
import 'package:skystream/common/extensions/extension_providers.dart'
    show extensionSchedulerProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState, hostChecksProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSectionStatus;
import 'package:skystream/common/extensions/search_sources.dart'
    show searchSourcesProvider;
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/metadata/search_suggestions.dart'
    show kSearchSuggestionDelay;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/shell_insets.dart' show ShellInsets;
import 'package:skystream/common/search/search_checks.dart' show SearchCheck;
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/common/search/search_choice.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/application/search_view_state.dart';
import 'package:skystream/features/search/presentation/search_chips.dart'
    show searchChipStop;
import 'package:skystream/features/search/presentation/search_panel.dart';
import 'package:skystream/features/search/presentation/search_results_view.dart'
    show SearchResultsView;
import 'package:skystream/features/search/presentation/search_section_view.dart'
    show SearchSectionView;
import 'package:skystream/features/search/search.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';
import '../../support/search_fakes.dart';
import '../../support/shell_wordmark.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/held_search.dart';

/// Lanes wide enough that every search of a test runs at once.
const _wide = LaneLimits(js: 16, cloudstream: 16, http: 16);

/// Twelve made-up recents, newest first: ten show with the field empty, and
/// `velvet arc`, the eleventh, does not.
const _twelve = [
  'nimbus drift',
  'quartz bay',
  'nightjar',
  'nimble fox',
  'ember lane',
  'nine moons',
  'harbor glass',
  'nil point',
  'cobalt reach',
  'nimbus core',
  'velvet arc',
  'nimbus ridge',
];

/// The four recents of [_twelve] that match `n` and `ni`, newest first.
const _niRecents = ['nimbus drift', 'nightjar', 'nimble fox', 'nine moons'];

/// The four recents of [_twelve] that match `nim`, newest first.
const _nimRecents = [
  'nimbus drift',
  'nimble fox',
  'nimbus core',
  'nimbus ridge',
];

/// TMDB's answer for `nim`: a shown recent's repeat in capitals, which goes,
/// and a recent that `nim` does not show, which stays.
const _nimAnswer = [
  'NIMBLE FOX',
  'Nimbus Rising',
  'Nimrod Gate',
  'Nil Point',
  'Nimbus Core II',
];

/// What the panel suggests for `nim`, of [_nimAnswer].
const _nimSuggestions = [
  'Nimbus Rising',
  'Nimrod Gate',
  'Nil Point',
  'Nimbus Core II',
];

/// What the history stand-in holds, newest first, and each add, remove and
/// clear it was told.
final class _Log {
  _Log([List<String> entries = const []]) : entries = [...entries];

  final List<String> entries;

  /// Each query added, trimmed, in order.
  final added = <String>[];

  /// Each query removed, in order.
  final removed = <String>[];

  /// How many times it was cleared.
  var cleared = 0;

  /// Called as it is cleared, before the entries go.
  void Function()? onClear;

  /// While set, a clear waits for it before the entries go, as a store that
  /// answers late does: the case completes it.
  Completer<void>? hold;
}

/// The search history over a [_Log], in memory: it adds, removes and clears
/// as the store does, folding a repeat in another case to the front, and
/// notes each. A clear empties it once the log's [_Log.hold] lets it.
final class _History extends SearchHistory {
  _History(this._log);

  final _Log _log;

  @override
  Stream<List<String>> build() => Stream.value(List.unmodifiable(_log.entries));

  void _show() => state = AsyncData(List.unmodifiable(_log.entries));

  @override
  Future<void> add(String query) async {
    final trimmed = query.trim();
    _log.added.add(trimmed);
    if (trimmed.isEmpty) return;
    _log.entries
      ..removeWhere((entry) => entry.toLowerCase() == trimmed.toLowerCase())
      ..insert(0, trimmed);
    _show();
  }

  @override
  Future<void> remove(String query) async {
    _log.removed.add(query);
    final folded = query.trim().toLowerCase();
    _log.entries.removeWhere((entry) => entry.toLowerCase() == folded);
    _show();
  }

  @override
  Future<void> clear() async {
    _log.cleared++;
    _log.onClear?.call();
    final hold = _log.hold;
    if (hold != null) await hold.future;
    _log.entries.clear();
    _show();
  }
}

/// [log]'s stand-in as the search history.
Override _historyOf(_Log log) =>
    searchHistoryProvider.overrideWith(() => _History(log));

/// What the search's controller was told, in order: each setText's text,
/// each submit's text (a pick's included, as pick submits) and each pick's
/// query, with [onPick] called as a pick is told, before it runs.
final class _Told {
  final texts = <String>[];
  final submits = <String>[];
  final picks = <String>[];
  void Function(String query)? onPick;
}

/// The real controller, which notes each setText, submit and pick in [_told]
/// before it does it.
final class _Spy extends SearchScreenController {
  _Spy(this._told);

  final _Told _told;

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
  void pick(String query) {
    _told.picks.add(query);
    _told.onPick?.call(query);
    super.pick(query);
  }
}

/// A made-up SkyStream provider.
final _zeta = skyEntry('com.zeta', name: 'Zeta');

/// Pumps the search screen as the shell hosts it, over [sources] and a view
/// of [providers] (Zeta alone unless a case gives its own), wide lanes,
/// [history]'s stand-in and TMDB's [tmdb] (a keyless client unless a case
/// gives one), then lets the first view arrive. Gives what the spied
/// controller is told.
Future<_Told> _pump(
  WidgetTester tester, {
  required _Log history,
  FakeSearchSources? sources,
  List<SearchableProvider>? providers,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
  Override? tmdb,
}) async {
  final told = _Told();
  await pumpAppScreen(
    tester,
    const SearchScreen(),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ...searchOverrides(
        sources: sources ?? FakeSearchSources(),
        views: Stream.value(viewOf(providers ?? [_zeta])),
        limits: _wide,
      ),
      appNavigatorProvider.overrideWithValue(FakeNavigator()),
      _historyOf(history),
      tmdb ?? KeylessTmdb().override,
      searchScreenControllerProvider.overrideWith(() => _Spy(told)),
    ],
  );
  await tester.pump();
  return told;
}

/// Pumps the app on its real router at Search, laid out like [preset], over
/// [sources], the host checks [checks] where a case gives them, a view of
/// [providers] (Zeta alone unless a case gives its
/// own), or the views [views] makes where a case gives it, [history]'s
/// stand-in and a keyless TMDB client. Where a case gives [limits], a
/// scheduler of those lanes, closed with its container, takes the place of
/// the rig's own, which runs two JS searches at a time (pumpRouterApp).
Future<RouterHarness> _pumpRouter(
  WidgetTester tester, {
  required _Log history,
  required FakeSearchSources sources,
  List<SearchableProvider>? providers,
  Stream<SearchableProviders> Function()? views,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection textDirection = TextDirection.ltr,
  FakeSearchHostChecks? checks,
  LaneLimits? limits,
  bool held = false,
}) => pumpRouterApp(
  tester,
  preset: preset,
  textDirection: textDirection,
  location: '/search',
  overrides: [
    searchSourcesProvider.overrideWithValue(sources),
    searchableProvidersProvider.overrideWith(
      (ref) => views?.call() ?? Stream.value(viewOf(providers ?? [_zeta])),
    ),
    _historyOf(history),
    if (checks != null) hostChecksProvider.overrideWithValue(checks),
    if (limits != null)
      extensionSchedulerProvider.overrideWith((ref) {
        final scheduler = LaneScheduler(limits: limits);
        ref.onDispose(scheduler.close);
        return scheduler;
      }),
    KeylessTmdb().override,
    if (held) heldSearch,
  ],
);

/// The bar's field: its editable text.
final Finder _field = find.descendant(
  of: findStop('search-field'),
  matching: find.byType(EditableText),
);

EditableText _editable(WidgetTester tester) =>
    tester.widget<EditableText>(_field);

/// Whether the field has focus.
bool _fieldFocused(WidgetTester tester) => _editable(tester).focusNode.hasFocus;

/// The panel, wherever it shows.
Finder _panel() => find.byType(SearchPanel);

/// The flyout.
Finder _flyout() => find.byType(SearchPanelFlyout);

/// The results, onstage or, with [skipOffstage] false, built offstage too.
Finder _results({bool skipOffstage = true}) =>
    find.byType(SearchResultsView, skipOffstage: skipOffstage);

/// The labels of the panel's rows whose stops start `search-panel.<kind>.`.
List<String> _rows(WidgetTester tester, String kind) => [
  for (final row in tester.widgetList<NfMenuRow>(
    find.descendant(of: _panel(), matching: find.byType(NfMenuRow)),
  ))
    if (row.stopId?.startsWith('search-panel.$kind.') ?? false) row.label,
];

/// The recents the panel shows, top to bottom.
List<String> _recents(WidgetTester tester) => _rows(tester, 'recent');

/// The suggestions the panel shows, top to bottom.
List<String> _suggestions(WidgetTester tester) => _rows(tester, 'suggestion');

/// The card titled [title].
Finder _card(String title) => find.widgetWithText(NfPosterCard, title);

/// [entry]'s section.
Finder _section(SearchableProvider entry) => find.byWidgetPredicate(
  (widget) =>
      widget is SearchSectionView && widget.section.provider.id == entry.id,
  skipOffstage: false,
);

/// The scroll position of [entry]'s rail, built onstage or off.
ScrollPosition _railOf(WidgetTester tester, SearchableProvider entry) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: _section(entry),
            matching: find.byType(Scrollable, skipOffstage: false),
          )
          .first,
    )
    .position;

/// The scroll position of the results' list, built onstage or off.
ScrollPosition _listOf(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(
              const ValueKey<String>('search-sections'),
              skipOffstage: false,
            ),
            matching: find.byType(Scrollable, skipOffstage: false),
          )
          .first,
    )
    .position;

/// The focus group [id] of [kind].
Finder _group(String id, FocusGroupKind kind) => find.byWidgetPredicate(
  (widget) => widget is FocusGroup && widget.id == id && widget.kind == kind,
  description: 'the focus group "$id" (${kind.name})',
);

/// The panel's lines, in their list's order, `search-panel.lines`: each
/// line's row group, by its id and its `order`.
List<({String id, int? order})> _lines(WidgetTester tester) => [
  for (final group in tester.widgetList<FocusGroup>(
    find.descendant(
      of: _group('search-panel.lines', FocusGroupKind.list),
      matching: find.byWidgetPredicate(
        (widget) => widget is FocusGroup && widget.kind == FocusGroupKind.row,
      ),
    ),
  ))
    (id: group.id, order: group.order),
];

/// Whether the pill of a phone held sideways is hidden, as a list that
/// scrolls down hides it.
bool _pillHidden(WidgetTester tester) =>
    tester.widget<NfTopPill>(find.byType(NfTopPill)).hidden;

/// Empties the field, which opens ten recents over the results, at their top,
/// so the pill shows.
Future<void> _openRecents(WidgetTester tester) async {
  await tester.tap(_field);
  await tester.enterText(_field, '');
  await tester.pumpAndSettle();
  expect(_recents(tester), hasLength(10));
  expect(_results(), findsNothing);
  expect(_pillHidden(tester), isFalse, reason: 'the recents at their top');
}

/// Drags the open recents some way down, which hides the pill.
Future<void> _scrollRecents(WidgetTester tester) async {
  final list = find.ancestor(of: _panel(), matching: find.byType(Scrollable));
  await tester.drag(list.first, const Offset(0, -110));
  await tester.pumpAndSettle();
  expect(_pillHidden(tester), isTrue, reason: 'the recents scrolled');
}

/// The container the screen reads.
ProviderContainer _container(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(SearchScreen)),
  listen: false,
);

/// The view state as it stands.
SearchViewState _state(WidgetTester tester) =>
    _container(tester).read(searchScreenControllerProvider);

/// What the page's storage keeps as the committed query.
Object? _storedQuery(WidgetTester tester) {
  final screen = tester.element(find.byType(SearchScreen));
  return PageStorage.maybeOf(screen)
      ?.readState(screen, identifier: 'search-query');
}

/// Focuses the stop [id] on the screen's route, as the focus engine does.
bool _focusStop(WidgetTester tester, String id) {
  final screen = tester.element(find.byType(SearchScreen));
  return FocusEngine.of(screen).focusStop(FocusMemory.routeKeyOf(screen), id);
}

/// Waits out the suggestions' 350 ms, and lets their answer land.
Future<void> _settleSuggestions(WidgetTester tester) async {
  await tester.pump(kSearchSuggestionDelay);
  await tester.pump();
  await tester.pump();
}

/// Types [query] and submits it, then answers each of [entries] with ten
/// titles, `<query> <n>`, and Zeta's alone with the same names.
Future<void> _search(
  WidgetTester tester,
  FakeSearchSources sources,
  String query, {
  List<SearchableProvider>? entries,
}) async {
  await tester.enterText(_field, query);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pump();
  final answered = entries ?? [_zeta];
  for (final entry in answered) {
    sources.searchOf(entry).answer([
      for (var n = 0; n < 10; n++)
        answered.length == 1 ? '$query $n' : '$query $n ${entry.name}',
    ]);
  }
  await tester.pump();
}

/// Whether [box] lies under the field, [gap] below it, as wide as it, its
/// start on the field's start.
void _expectUnderField(WidgetTester tester, Rect box, {double gap = 8}) {
  final field = tester.getRect(findStop('search-field'));
  expect(box.left, moreOrLessEquals(field.left, epsilon: 0.5));
  expect(box.right, moreOrLessEquals(field.right, epsilon: 0.5));
  expect(box.top, moreOrLessEquals(field.bottom + gap, epsilon: 0.5));
}

/// Notes, for each frame from its making on, how many panels the frame built,
/// in place or in the flyout: read once the frame is laid out and painted,
/// from a persistent frame callback registered after the renderer's. It stops
/// at [stop], and at the case's end.
final class _PanelFrames {
  _PanelFrames(WidgetTester tester) {
    addTearDown(stop);
    tester.binding.addPersistentFrameCallback((_) {
      if (_noting) panels.add(_panel().evaluate().length);
    });
  }

  /// How many panels each frame built, a count a frame.
  final panels = <int>[];

  var _noting = true;

  /// Stops noting.
  void stop() => _noting = false;
}

/// The person's tap in the field, which opens the panel, then Esc, which
/// closes it and leaves focus in the field (Ruling 3G-98(2)): keys are in
/// use from there.
Future<void> _toFieldByEsc(WidgetTester tester, String when) async {
  await tester.tap(_field);
  await tester.pumpAndSettle();
  expect(_panel(), findsOne, reason: '$when: the tap opens the panel');
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
  expect(_panel(), findsNothing, reason: '$when: Esc closes it');
  expect(_fieldFocused(tester), isTrue, reason: '$when: Esc keeps the field');
}

/// Searches `dune` over Zeta alone, whose search fails as its worker
/// crashes: the failed state shows under the band, its Retry `search-again`,
/// and Zeta's chip offers Retry. Then focus goes to the field by the person's tap and
/// Esc ([_toFieldByEsc]).
Future<void> _failSearch(
  WidgetTester tester,
  FakeSearchSources sources,
  String when,
) async {
  await tester.enterText(_field, 'dune');
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pump();
  sources.searchOf(_zeta).fail(ExtensionCrashed(_zeta.plugin, 'made-up cause'));
  await tester.pumpAndSettle();
  expect(_state(tester).phase, SearchPhase.failed, reason: when);
  expect(findStop(searchChipStop(_zeta.id)), findsOne, reason: when);
  expect(findStop('search-again'), findsOne, reason: when);
  await _toFieldByEsc(tester, when);
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('before any query the panel is the body: RECENT SEARCHES with '
      'Clear and 10 recents, then SUGGESTIONS', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final tmdb = KeyedTmdb();
      await _pump(
        tester,
        history: _Log(_twelve),
        preset: preset,
        tmdb: tmdb.override,
      );
      final when = 'on ${preset.name}';
      expect(_state(tester).phase, SearchPhase.idle, reason: when);
      expect(find.text('Search your providers'), findsNothing, reason: when);
      expect(_panel(), findsOne, reason: when);
      expect(_flyout(), findsNothing, reason: '$when: the body, no flyout');
      expect(find.text('RECENT SEARCHES'), findsOne, reason: when);
      expect(findStop('search-panel.clear'), findsOne, reason: when);
      expect(_recents(tester), _twelve.take(10), reason: when);
      expect(find.text('velvet arc'), findsNothing, reason: when);
      expect(find.text('SUGGESTIONS'), findsNothing, reason: when);
      final field = tester.getRect(findStop('search-field'));
      final heading = tester.getRect(find.text('RECENT SEARCHES'));
      expect(heading.top, greaterThan(field.bottom), reason: when);
      expect(
        tester.getRect(findStop('search-panel.recent.0')).top,
        greaterThan(heading.bottom),
        reason: when,
      );
      if (preset == FormFactorPreset.tv) continue;

      // Typing: the recents that match, then SUGGESTIONS under them.
      tmdb.titles(_nimAnswer);
      await tester.enterText(_field, 'nim');
      await _settleSuggestions(tester);
      expect(_recents(tester), _nimRecents, reason: when);
      expect(_suggestions(tester), _nimSuggestions, reason: when);
      final last = tester.getRect(findStop('search-panel.recent.3'));
      final suggestions = tester.getRect(find.text('SUGGESTIONS'));
      expect(suggestions.top, greaterThanOrEqualTo(last.bottom), reason: when);
      expect(
        tester.getRect(findStop('search-panel.suggestion.0')).top,
        greaterThanOrEqualTo(suggestions.bottom),
        reason: when,
      );
      expect(_flyout(), findsNothing, reason: when);
    }

    // With no recent and no suggestion, the idle state stands in its place
    // (Ruling 3G-66(1)).
    await _pump(tester, history: _Log());
    expect(_panel(), findsNothing);
    expect(find.text('Search your providers'), findsOne);
  });

  testWidgets('typing shows 4 matching recents, then up to 10 suggestions '
      "without a recent's repeat, and under 2 characters none", (tester) async {
    final tmdb = KeyedTmdb();
    await _pump(tester, history: _Log(_twelve), tmdb: tmdb.override);

    // One character: four recents, no suggestion and nothing asked.
    await tester.enterText(_field, 'n');
    await tester.pump();
    expect(_recents(tester), _niRecents);
    await _settleSuggestions(tester);
    expect(tmdb.asked, isEmpty);
    expect(_suggestions(tester), isEmpty);
    expect(find.text('SUGGESTIONS'), findsNothing);

    // Two: TMDB's twelve titles, ten of them shown, 350 ms on.
    tmdb.titles([for (var n = 1; n <= 12; n++) 'Starling Tale $n']);
    await tester.enterText(_field, 'ni');
    await tester.pump();
    expect(_suggestions(tester), isEmpty, reason: 'none before 350 ms');
    await _settleSuggestions(tester);
    expect(tmdb.asked, ['ni']);
    expect(_recents(tester), _niRecents);
    expect(_suggestions(tester), [
      for (var n = 1; n <= 10; n++) 'Starling Tale $n',
    ]);

    // A shown recent's repeat, whatever its case, goes; a recent the text
    // doesn't show stays.
    tmdb.titles(_nimAnswer);
    await tester.enterText(_field, 'nim');
    await _settleSuggestions(tester);
    expect(_recents(tester), _nimRecents);
    expect(_suggestions(tester), _nimSuggestions);
    final shown = {for (final recent in _recents(tester)) recent.toLowerCase()};
    for (final suggestion in _suggestions(tester)) {
      expect(shown, isNot(contains(suggestion.toLowerCase())));
    }

    // Back under 2 characters: none at once.
    await tester.enterText(_field, 'n');
    await tester.pump();
    expect(_suggestions(tester), isEmpty);
    expect(find.text('SUGGESTIONS'), findsNothing);
    await _settleSuggestions(tester);
    expect(tmdb.asked, ['ni', 'nim']);
  });

  testWidgets('without a key the panel shows recents alone', (tester) async {
    // TMDB would answer, were it asked: nothing asks it without a key.
    final keyless = KeylessTmdb();
    keyless.adapter.enqueue(tmdbTitlesAnswer(_nimAnswer));
    keyless.adapter.enqueue(tmdbTitlesAnswer(_nimAnswer));
    await _pump(tester, history: _Log(_twelve), tmdb: keyless.override);
    await tester.enterText(_field, 'nim');
    await _settleSuggestions(tester);
    expect(_recents(tester), _nimRecents);
    expect(_suggestions(tester), isEmpty);
    expect(find.text('SUGGESTIONS'), findsNothing);
    expect(keyless.adapter.calls, isEmpty);
  });

  testWidgets("a recent's × removes it and is heard as Remove <q> from "
      'search history', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final history = _Log(const [
        'nimbus drift',
        'nimbus ridge',
        'quartz bay',
      ]);
      await _pump(tester, history: history);
      expect(
        tester.getSemantics(findStop('search-panel.recent.1.remove')),
        isSemantics(
          label: 'Remove nimbus ridge from search history',
          isButton: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(findStop('search-panel.recent.1.remove'));
      await tester.pump();
      await tester.pump();
      expect(history.removed, ['nimbus ridge']);
      expect(history.added, isEmpty);
      expect(_recents(tester), ['nimbus drift', 'quartz bay']);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets("a suggestion's fill arrow writes its title into the screen's "
      'field controller, the caret at its end, and calls setText, without '
      'submitting; a tap on its row goes through onPick, which writes the '
      'field, then picks', (tester) async {
    final sources = FakeSearchSources();
    final tmdb = KeyedTmdb();
    final told = await _pump(
      tester,
      history: _Log(_twelve),
      sources: sources,
      tmdb: tmdb.override,
    );
    tmdb.titles(_nimAnswer);
    await tester.enterText(_field, 'nim');
    await _settleSuggestions(tester);
    expect(_suggestions(tester).first, 'Nimbus Rising');
    told.texts.clear();

    // The fill: the field holds the title, the caret at its end, and the
    // controller hears it; nothing is searched, submitted or picked.
    tmdb.titles(const ['Nimbus Rising', 'Nimbus Rising Again']);
    await tester.tap(findStop('search-panel.suggestion.0.fill'));
    await tester.pump();
    final filled = _editable(tester).controller.value;
    expect(filled.text, 'Nimbus Rising');
    expect(filled.selection, const TextSelection.collapsed(offset: 13));
    expect(told.texts, ['Nimbus Rising']);
    expect(told.submits, isEmpty);
    expect(told.picks, isEmpty);
    expect(_state(tester).query, isEmpty);
    expect(_state(tester).panel.text, 'Nimbus Rising');
    expect(sources.searches, isEmpty);
    expect(_storedQuery(tester), isNull);
    await _settleSuggestions(tester);
    expect(tmdb.asked, ['nim', 'Nimbus Rising']);
    expect(_suggestions(tester), ['Nimbus Rising', 'Nimbus Rising Again']);

    // A tap on a row: onPick writes the field and the kept query, then picks.
    String? fieldAtPick;
    Object? keptAtPick;
    told.onPick = (query) {
      fieldAtPick = _editable(tester).controller.text;
      keptAtPick = _storedQuery(tester);
    };
    await tester.tap(findStop('search-panel.suggestion.1'));
    await tester.pump();
    expect(told.picks, ['Nimbus Rising Again']);
    expect(fieldAtPick, 'Nimbus Rising Again');
    expect(keptAtPick, 'Nimbus Rising Again');
    final picked = _editable(tester).controller.value;
    expect(picked.text, 'Nimbus Rising Again');
    expect(picked.selection, const TextSelection.collapsed(offset: 19));
    expect(_state(tester).query, 'Nimbus Rising Again');
    expect(sources.asked, [_zeta.id]);
  });

  testWidgets('a pick adds the query to history, and a fill adds nothing', (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final tmdb = KeyedTmdb();
    final history = _Log(_twelve);
    await _pump(
      tester,
      history: history,
      sources: sources,
      tmdb: tmdb.override,
    );
    tmdb.titles(_nimAnswer);
    await tester.enterText(_field, 'nim');
    await _settleSuggestions(tester);
    expect(_suggestions(tester), _nimSuggestions);
    expect(history.added, isEmpty, reason: "a suggestion's arrival adds none");

    tmdb.titles(const ['Nimrod Gate']);
    await tester.tap(findStop('search-panel.suggestion.1.fill'));
    await tester.pump();
    await _settleSuggestions(tester);
    expect(_editable(tester).controller.text, 'Nimrod Gate');
    expect(history.added, isEmpty, reason: 'a fill adds none');

    // A suggestion picked.
    await tester.tap(findStop('search-panel.suggestion.0'));
    await tester.pump();
    await tester.pump();
    expect(history.added, ['Nimrod Gate']);
    sources.searchOf(_zeta).answer(const ['Nimrod Gate']);
    await tester.pump();

    // A grid's location adds nothing: the section's View all, then its
    // grid's first page, the search's kept hit.
    final controller = _container(tester)
        .read(searchScreenControllerProvider.notifier);
    await controller.viewAll(_zeta.id);
    final grid = _container(tester).listen(
      gridSourceProvider(
        SearchSectionGrid('Nimrod Gate', _zeta.id, name: _zeta.name),
      ),
      (_, _) {},
    );
    final scope = CallScope();
    GridBatch? page;
    unawaited(
      grid
          .read()
          .fetch(GridRequest(page: 0, loaded: 0, filter: null, scope: scope))
          .then((batch) => page = batch),
    );
    await tester.pump();
    expect(
      [for (final item in page?.items ?? const []) item.title],
      ['Nimrod Gate'],
    );
    scope.cancel();
    grid.close();
    expect(history.added, ['Nimrod Gate']);

    // A retry and a scope change add nothing.
    controller.chooseProvider(_zeta);
    await tester.pump();
    controller.retry(_zeta.id);
    await tester.pump();
    expect(history.added, ['Nimrod Gate']);

    // A recent picked from the panel over the results, the field emptied
    // first by its ×.
    await tester.showKeyboard(_field);
    await tester.pump();
    await tester.tap(findStop('search-field.clear'));
    await tester.pump();
    await tester.pump();
    expect(_recents(tester).take(2), ['Nimrod Gate', 'nimbus drift']);
    await tester.tap(findStop('search-panel.recent.1'));
    await tester.pump();
    await tester.pump();
    expect(history.added, ['Nimrod Gate', 'nimbus drift']);
  });

  testWidgets("after a pick from the flyout, a keyboard entering a rail lands "
      "on the new results' first card, not the last query's remembered one", (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final history = _Log(const ['dune messiah', 'dune part two']);
    await _pumpRouter(
      tester,
      history: history,
      sources: sources,
      preset: FormFactorPreset.desktop,
    );
    await _search(tester, sources, 'dune');
    await tester.pumpAndSettle();
    final first = 'search-${_zeta.id}.0';

    // The last query's rail, left on a card past its first.
    expect(_focusStop(tester, first), isTrue);
    await tester.pump();
    await press(tester, 'RRRRRR');
    expectFocus('search-${_zeta.id}.6');

    // Up by the provider's chip into the field, which opens the flyout, then
    // down into it, and a different recent picked.
    await press(tester, 'U');
    expectFocus(searchChipStop(_zeta.id));
    await press(tester, 'U');
    expectFocus('search-field');
    await tester.pumpAndSettle();
    expect(_flyout(), findsOne);
    expect(_recents(tester), ['dune', 'dune messiah', 'dune part two']);
    await press(tester, 'D');
    expectFocus('search-panel.recent.0');
    await press(tester, 'D');
    expectFocus('search-panel.recent.1');
    await press(tester, 'O');
    await tester.pump();
    expect(history.added, ['dune', 'dune messiah']);
    expect(_editable(tester).controller.text, 'dune messiah');
    expect(_flyout(), findsNothing);
    expectFocus('search-field');
    sources.searchOf(_zeta).answer([
      for (var n = 0; n < 10; n++) 'Dune Messiah $n',
    ]);
    await tester.pumpAndSettle();
    expect(_card('Dune Messiah 0'), findsOne);

    // The arrow keys by its chip and its heading, which stands over the cards,
    // into that provider's rail: its first card.
    await press(tester, 'D');
    expectFocus(searchChipStop(_zeta.id));
    await press(tester, 'D');
    expectFocus('search-${_zeta.id}.viewAll');
    await press(tester, 'D');
    expectFocus(first);
  });

  testWidgets('Clear asks Clear recent searches? with Cancel focused; '
      'confirmed it empties the store, and Cancel, Esc and Back keep it', (
    tester,
  ) async {
    const title = 'Clear recent searches?';
    const body = "They're cleared from Search and from Explore's search too.";
    // Hosted as the shell hosts it, and on a TV through the real router too,
    // where the confirm is a route over the shell and the tab's page stays its
    // own navigator's current route.
    for (final (preset, router) in [
      (FormFactorPreset.phonePortrait, false),
      (FormFactorPreset.tv, false),
      (FormFactorPreset.tv, true),
    ]) {
      final tv = preset == FormFactorPreset.tv;
      final when = 'on ${preset.name}${router ? ', routed' : ''}';
      final history = _Log(const ['nimbus drift', 'quartz bay']);
      if (router) {
        await _pumpRouter(
          tester,
          history: history,
          sources: FakeSearchSources(),
          preset: preset,
        );
        await tester.pumpAndSettle();
      } else {
        await _pump(tester, history: history, preset: preset);
      }

      // Clear from the panel, with focus in the field or on Clear itself: on
      // a TV the Clear row that ends the recents (Ruling 3T-9).
      Future<void> clear() async {
        if (tv) {
          expect(_focusStop(tester, 'search-panel.clear'), isTrue);
          await tester.pump();
          await press(tester, 'O');
        } else {
          await tester.showKeyboard(_field);
          await tester.pump();
          await tester.tap(findStop('search-panel.clear'));
        }
        await tester.pumpAndSettle();
        expect(find.text(title), findsOne, reason: when);
        expect(find.text(body), findsOne, reason: when);
        expectFocus('confirm.cancel');
      }

      // Kept: on a TV focus stays on the Clear row, where the confirm hands
      // it back; elsewhere it goes to the field (Ruling 3T-9).
      Future<void> kept(String how) async {
        await tester.pumpAndSettle();
        expect(find.text(title), findsNothing, reason: '$when: $how');
        expect(history.cleared, 0, reason: '$when: $how keeps the store');
        expect(_recents(tester), ['nimbus drift', 'quartz bay'], reason: how);
        expectFocus(tv ? 'search-panel.clear' : 'search-field');
      }

      await clear();
      if (tv) {
        await press(tester, 'O');
      } else {
        await tester.tap(findStop('confirm.cancel'));
      }
      await kept('Cancel');

      await clear();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await kept('Esc');

      await clear();
      await tester.binding.handlePopRoute();
      await kept('Back');

      await clear();
      if (tv) {
        await press(tester, 'RO');
      } else {
        await tester.tap(findStop('confirm.ok'));
      }
      await tester.pumpAndSettle();
      expect(history.cleared, 1, reason: when);
      expect(find.text('RECENT SEARCHES'), findsNothing, reason: when);
      expect(find.text('Search your providers'), findsOne, reason: when);
      // On a TV, the pills, never the row that went (Ruling 3T-9).
      expectFocus(tv ? 'search-provider' : 'search-field');
    }

    // Over the results on a phone, the panel stays open under the confirm,
    // and after it. Through the real router: the confirm is a route over the
    // shell, and the tab's page stays its own navigator's current route, so
    // its tap regions still hear taps outside them.
    final sources = FakeSearchSources();
    final history = _Log(const ['dune messiah']);
    await _pumpRouter(tester, history: history, sources: sources);
    await _search(tester, sources, 'dune');
    await tester.pumpAndSettle();
    await tester.tap(_field);
    await tester.pumpAndSettle();
    await tester.tap(findStop('search-field.clear'));
    await tester.pumpAndSettle();
    expect(_panel(), findsOne);
    expect(_results(), findsNothing);
    await tester.tap(findStop('search-panel.clear'));
    await tester.pumpAndSettle();
    expect(find.text(title), findsOne);
    expect(_panel(), findsOne, reason: 'the confirm keeps the panel open');
    // A tap on the confirm is outside the field and the panel, and keeps it
    // open all the same.
    final cancel = await tester.startGesture(
      tester.getCenter(findStop('confirm.cancel')),
    );
    await tester.pump();
    expect(_panel(), findsOne, reason: 'a tap on the confirm keeps it open');
    await cancel.up();
    await tester.pumpAndSettle();
    expect(_panel(), findsOne);
    expect(_results(), findsNothing);
    expectFocus('search-field');
  });

  testWidgets('on a TV the recents end with Clear recent searches, '
      'search-panel.clear, the line at index recents.length with that order, '
      'and the heading has no Clear', (tester) async {
    // Ruling 3T-9 (TVN-16): a row group of its own in the panel's lines,
    // after the recents', in either direction.
    const recents = ['nimbus drift', 'quartz bay', 'nimble fox'];
    for (final locale in const [null, Locale('ar')]) {
      final when = locale == null ? 'ltr' : 'rtl';
      await _pump(
        tester,
        history: _Log(recents),
        preset: FormFactorPreset.tv,
        locale: locale,
      );
      final l10n = AppLocalizations.of(
        tester.element(find.byType(SearchScreen)),
      )!;
      // RECENT SEARCHES, and no Clear beside it.
      expect(find.text(nfCaps(l10n.recentSearches)), findsOne, reason: when);
      expect(
        find.descendant(of: _panel(), matching: find.byType(NfButton)),
        findsNothing,
        reason: when,
      );
      final row = find.byWidgetPredicate(
        (widget) =>
            widget is NfMenuRow && widget.stopId == 'search-panel.clear',
      );
      expect(row, findsOne, reason: when);
      expect(
        tester.widget<NfMenuRow>(row).label,
        l10n.clearRecentSearches,
        reason: when,
      );
      expect(_lines(tester), [
        for (var i = 0; i < recents.length; i++)
          (id: 'search-panel.recent-line.$i', order: i),
        (id: 'search-panel.clear-line', order: recents.length),
      ], reason: when);
      // Under the last recent.
      expect(
        tester.getRect(findStop('search-panel.clear')).top,
        greaterThanOrEqualTo(
          tester.getRect(findStop('search-panel.recent.2')).bottom,
        ),
        reason: when,
      );
    }

    // With no recents, no row.
    await _pump(tester, history: _Log(), preset: FormFactorPreset.tv);
    expect(findStop('search-panel.clear'), findsNothing);
  });

  testWidgets("with suggestions too, a TV's lines go recents, "
      'search-panel.clear, then suggestions, and Up and Down follow that '
      'order', (tester) async {
    // Ruling 3T-9: the suggestions' lines follow the Clear row's, their order
    // recents.length + 1 + i.
    for (final locale in const [null, Locale('ar')]) {
      final when = locale == null ? 'ltr' : 'rtl';
      final tmdb = KeyedTmdb();
      await _pump(
        tester,
        history: _Log(_twelve),
        preset: FormFactorPreset.tv,
        locale: locale,
        tmdb: tmdb.override,
      );
      tmdb.titles(_nimAnswer);
      // Text in the field, as a fill writes it: the field's and the
      // controller's.
      _editable(tester).controller.text = 'nim';
      _container(tester)
          .read(searchScreenControllerProvider.notifier)
          .setText('nim');
      await _settleSuggestions(tester);
      await tester.pumpAndSettle();
      expect(_recents(tester), _nimRecents, reason: when);
      expect(_suggestions(tester), _nimSuggestions, reason: when);
      const count = 4;
      expect(_lines(tester), [
        for (var i = 0; i < count; i++)
          (id: 'search-panel.recent-line.$i', order: i),
        (id: 'search-panel.clear-line', order: count),
        for (var i = 0; i < _nimSuggestions.length; i++)
          (id: 'search-panel.suggestion-line.$i', order: count + 1 + i),
      ], reason: when);

      // From the provider pill: Down through the lines, then Up back, and Up
      // from the first to the pills (Ruling 3T-8).
      final stops = [
        for (var i = 0; i < count; i++) 'search-panel.recent.$i',
        'search-panel.clear',
        for (var i = 0; i < _nimSuggestions.length; i++)
          'search-panel.suggestion.$i',
      ];
      expect(_focusStop(tester, 'search-provider'), isTrue);
      await tester.pumpAndSettle();
      for (final stop in stops) {
        await press(tester, 'D');
        expectFocus(stop);
      }
      for (final stop in stops.reversed.skip(1)) {
        await press(tester, 'U');
        expectFocus(stop);
      }
      await press(tester, 'U');
      expectFocus('search-provider');
    }
  });

  testWidgets("Clear recent searches asks R3-58's confirm with Cancel "
      'focused; Cancel leaves focus on the row; Clear empties the recents and '
      'puts focus on the pills once the confirm has handed it back', (
    tester,
  ) async {
    // Ruling 3T-9, on a TV through the real router, where the confirm is a
    // route over the shell: before a query, then over held results. The
    // store is emptied only once focus is on the pills, so focus is never
    // left on the row that goes. The history answers a clear only once the
    // case lets it, as a store that answers late: a move to the pills that
    // the route's first focus took back to the row would leave focus on the
    // row until then, and on the grid once it goes.
    for (final direction in const [TextDirection.ltr, TextDirection.rtl]) {
      final when = direction.name;
      final l10n = lookupAppLocalizations(
        Locale(direction == TextDirection.rtl ? 'ar' : 'en'),
      );
      final title = l10n.searchClearRecentsTitle;
      final end = direction == TextDirection.ltr ? 'R' : 'L';
      final history = _Log(const ['nimbus drift', 'quartz bay']);
      final focusAtClear = <String?>[];
      history.onClear = () => focusAtClear.add(focusedStopId());
      final sources = FakeSearchSources();
      await _pumpRouter(
        tester,
        history: history,
        sources: sources,
        preset: FormFactorPreset.tv,
        textDirection: direction,
      );
      await tester.pumpAndSettle();

      // The confirm, from the row, Cancel focused.
      Future<void> ask() async {
        expect(_focusStop(tester, 'search-panel.clear'), isTrue);
        await tester.pumpAndSettle();
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(find.text(title), findsOne, reason: when);
        expectFocus('confirm.cancel');
      }

      // The confirm's Clear, the [cleared]th clear: focus is on the pills
      // while the history has not answered and the row still shows, and
      // stays there once it has, the row gone.
      Future<void> confirm({required int cleared}) async {
        final hold = Completer<void>();
        history.hold = hold;
        await ask();
        await press(tester, '${end}O');
        await tester.pumpAndSettle();
        expect(history.cleared, cleared, reason: when);
        expectFocus('search-provider');
        expect(findStop('search-panel.clear'), findsOne, reason: when);
        hold.complete();
        history.hold = null;
        await tester.pumpAndSettle();
        expectFocus('search-provider');
        expect(findStop('search-panel.clear'), findsNothing, reason: when);
      }

      // Before a query: Cancel, then Clear.
      await ask();
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.text(title), findsNothing, reason: when);
      expect(history.cleared, 0, reason: when);
      expectFocus('search-panel.clear');
      expect(_recents(tester), ['nimbus drift', 'quartz bay'], reason: when);
      await confirm(cleared: 1);
      expect(focusAtClear, [
        'search-provider',
      ], reason: '$when: the pills first');
      expect(find.text(l10n.searchIdleTitle), findsOne, reason: when);

      // Over held results, the grid's typing showing the panel: "nimbu",
      // which the query's recent matches.
      _editable(tester).controller.text = 'nimbus';
      _container(tester).read(searchScreenControllerProvider.notifier)
        ..setText('nimbus')
        ..submit('nimbus');
      await tester.pump();
      sources.searchOf(_zeta).answer([
        for (var n = 0; n < 10; n++) 'nimbus $n',
      ]);
      await tester.pumpAndSettle();
      expect(_focusStop(tester, 'search-grid.backspace'), isTrue);
      await tester.pumpAndSettle();
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(_recents(tester), ['nimbus'], reason: when);
      expect(_results(), findsNothing, reason: when);
      await ask();
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('search-panel.clear');
      await confirm(cleared: 2);
      expect(focusAtClear, [
        'search-provider',
        'search-provider',
      ], reason: when);
      // The edit holds the panel, its rows gone, over the results.
      expect(_panel(), findsOne, reason: when);
      expect(_recents(tester), isEmpty, reason: when);
      expect(_results(), findsNothing, reason: when);
    }
  });

  testWidgets('off a TV Clear stays beside the heading, and its confirm hands '
      "focus to the field, as 3G's does", (tester) async {
    const title = 'Clear recent searches?';
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
    ]) {
      final when = 'on ${preset.name}';
      final history = _Log(const ['nimbus drift', 'quartz bay']);
      await _pump(tester, history: history, preset: preset);
      final clear = find.byWidgetPredicate(
        (widget) => widget is NfButton && widget.stopId == 'search-panel.clear',
      );
      expect(clear, findsOne, reason: when);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is NfMenuRow && widget.stopId == 'search-panel.clear',
        ),
        findsNothing,
        reason: when,
      );
      expect(_lines(tester), [
        (id: 'search-panel.recent-line.0', order: 0),
        (id: 'search-panel.recent-line.1', order: 1),
      ], reason: when);
      // Beside the heading, on its line, above the first recent.
      final heading = tester.getRect(find.text('RECENT SEARCHES'));
      final button = tester.getRect(clear);
      expect(button.top, lessThanOrEqualTo(heading.center.dy), reason: when);
      expect(button.bottom, greaterThanOrEqualTo(heading.center.dy));
      expect(
        button.bottom,
        lessThanOrEqualTo(
          tester.getRect(findStop('search-panel.recent.0')).top,
        ),
        reason: when,
      );
      // Its confirm: Cancel, then Clear, each handing focus to the field.
      for (final confirmed in [false, true]) {
        await tester.showKeyboard(_field);
        await tester.pump();
        await tester.tap(clear);
        await tester.pumpAndSettle();
        expect(find.text(title), findsOne, reason: when);
        expectFocus('confirm.cancel');
        await tester.tap(findStop(confirmed ? 'confirm.ok' : 'confirm.cancel'));
        await tester.pumpAndSettle();
        expect(history.cleared, confirmed ? 1 : 0, reason: when);
        expectFocus('search-field');
      }
    }
  });

  testWidgets('after a query, focusing the field on a phone shows the panel '
      'in place of the results, which come back as they were when it closes', (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final entries = [
      for (var n = 0; n < 6; n++) skyEntry('com.p$n', name: 'Provider $n'),
    ];
    await _pump(
      tester,
      history: _Log(_twelve),
      sources: sources,
      providers: entries,
    );
    await _search(tester, sources, 'dune', entries: entries);
    expect(_panel(), findsNothing);
    _listOf(tester).jumpTo(200);
    await tester.pump();
    _railOf(tester, entries[1]).jumpTo(300);
    await tester.pump();
    final view = tester.state(_results());
    final card = find.byType(NfPosterCard).first;
    final cardElement = tester.element(card);
    // Each build of the results view from here on, by its parent or by its
    // own dependencies: opening and closing the panel builds it no more.
    var builds = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is SearchResultsView) builds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);

    // Focus in the field: the panel in place of the results, which stay
    // built, offstage, their tickers off.
    await tester.showKeyboard(_field);
    await tester.pump();
    expect(_panel(), findsOne);
    expect(_flyout(), findsNothing);
    expect(_recents(tester), ['dune']);
    expect(_results(), findsNothing);
    expect(_results(skipOffstage: false), findsOne);
    expect(tester.state(_results(skipOffstage: false)), same(view));
    expect(TickerMode.getValuesNotifier(cardElement).value.enabled, isFalse);
    expect(stopNode('search-${entries[0].id}.0')?.canRequestFocus, isFalse);

    // Back closes it: the results as they were, never built again. On a
    // phone it lets go of the field, so the keyboard goes (Ruling 3G-98(1)).
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(_panel(), findsNothing);
    expect(_results(), findsOne);
    expect(tester.state(_results()), same(view));
    expect(_listOf(tester).pixels, 200);
    expect(_railOf(tester, entries[1]).pixels, 300);
    expect(TickerMode.getValuesNotifier(cardElement).value.enabled, isTrue);
    expect(_fieldFocused(tester), isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(builds, 0, reason: 'the results are never built again');
    debugOnRebuildDirtyWidget = null;

    // Typing opens it again, and a submit closes it.
    await tester.enterText(_field, 'du');
    await tester.pump();
    expect(_panel(), findsOne);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(_panel(), findsNothing);
  });

  // The results stay laid out under the panel, so they have no new measures as
  // it closes, and the pill of a phone held sideways would stay as the panel's
  // own list left it (plan 3S, Task 3S-14). No keyboard shows here: one that
  // goes with the panel lays the results out anew.
  for (final (how, close) in <(String, Future<void> Function(WidgetTester))>[
    ('Back', (tester) => tester.binding.handlePopRoute()),
    (
      'a tap on the bar above them',
      (tester) => tester.tapAt(
        tester.getRect(findStop('search-field')).topCenter - const Offset(0, 8),
      ),
    ),
  ]) {
    testWidgets('on a phone held sideways, $how closes the recents, scrolled, '
        'over results at their top, and the pill is back', (tester) async {
      final sources = FakeSearchSources();
      await _pumpRouter(
        tester,
        history: _Log(_twelve),
        sources: sources,
        preset: FormFactorPreset.phoneLandscape,
      );
      await _search(tester, sources, 'dune');
      await tester.pumpAndSettle();
      await _openRecents(tester);
      await _scrollRecents(tester);
      await close(tester);
      await tester.pumpAndSettle();
      expect(_panel(), findsNothing);
      expect(_results(), findsOne);
      expect(_listOf(tester).pixels, 0);
      expect(_pillHidden(tester), isFalse);
    });
  }

  testWidgets('on a phone held sideways, recents that close over results '
      'further down leave the pill as it was', (tester) async {
    final sources = FakeSearchSources();
    final entries = [
      for (var n = 0; n < 6; n++) skyEntry('com.p$n', name: 'Provider $n'),
    ];
    await _pumpRouter(
      tester,
      history: _Log(_twelve),
      sources: sources,
      providers: entries,
      preset: FormFactorPreset.phoneLandscape,
      limits: _wide,
    );
    await _search(tester, sources, 'dune', entries: entries);
    await tester.pumpAndSettle();
    _listOf(tester).jumpTo(200);
    await tester.pumpAndSettle();
    expect(_pillHidden(tester), isTrue, reason: 'the results scrolled');
    for (final scrolled in [false, true]) {
      await _openRecents(tester);
      if (scrolled) await _scrollRecents(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_panel(), findsNothing);
      expect(_listOf(tester).pixels, 200);
      expect(
        _pillHidden(tester),
        scrolled,
        reason: 'recents ${scrolled ? 'scrolled' : 'at their top'}',
      );
    }
  });

  testWidgets("scrolling the flyout moves nothing of the shell: the wordmark "
      'stays, over results at their top, and after Esc', (tester) async {
    final sources = FakeSearchSources();
    await _pumpRouter(
      tester,
      history: _Log(_twelve),
      sources: sources,
      preset: FormFactorPreset.desktop,
    );
    // Too low for ten recents.
    tester.view.physicalSize =
        const Size(1280, 560) * FormFactorPreset.desktop.devicePixelRatio;
    await tester.pumpAndSettle();
    await _search(tester, sources, 'dune');
    await tester.pumpAndSettle();
    double wordmark() => shellWordmarkOf(tester)!.opacity;
    expect(wordmark(), 1);
    await tester.tap(_field, kind: PointerDeviceKind.mouse);
    await tester.enterText(_field, '');
    await tester.pumpAndSettle();
    expect(_flyout(), findsOne);
    final list = tester.state<ScrollableState>(
      find.descendant(of: _flyout(), matching: find.byType(Scrollable)).first,
    );
    expect(list.position.maxScrollExtent, greaterThan(24));
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(_flyout()),
        scrollDelta: const Offset(0, 200),
      ),
    );
    await tester.pumpAndSettle();
    expect(list.position.pixels, greaterThan(24));
    expect(wordmark(), 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_flyout(), findsNothing);
    expect(wordmark(), 1);
  });

  testWidgets('after a query, focusing the field on a tablet and a desktop '
      'opens the flyout under the field over the results, and a tap outside, '
      'Esc and a submit close it', (tester) async {
    for (final preset in [
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
    ]) {
      final when = 'on ${preset.name}';
      final kind = preset == FormFactorPreset.desktop
          ? PointerDeviceKind.mouse
          : PointerDeviceKind.touch;
      final sources = FakeSearchSources();
      final history = _Log(const ['dune messiah', 'dune part two', 'arrival']);
      final app = await _pumpRouter(
        tester,
        history: history,
        sources: sources,
        preset: preset,
      );
      await _search(tester, sources, 'dune');
      await tester.pumpAndSettle();
      expect(_flyout(), findsNothing, reason: when);

      Future<void> open() async {
        await tester.tap(_field, kind: kind);
        await tester.pumpAndSettle();
        expect(_flyout(), findsOne, reason: when);
      }

      // Under the field, as wide as it, over the results, which stay onstage
      // and take no focus while it shows.
      await open();
      _expectUnderField(tester, tester.getRect(_flyout()));
      expect(_results(), findsOne, reason: when);
      expect(
        tester.getRect(_flyout()).overlaps(tester.getRect(_card('dune 0'))),
        isTrue,
        reason: when,
      );
      expect(stopNode('search-${_zeta.id}.0')?.canRequestFocus, isFalse);
      expect(_recents(tester), ['dune', 'dune messiah', 'dune part two']);

      // A row's tap: the field keeps focus, and the flyout stays, until the
      // row hears it; then it picks.
      final gesture = await tester.startGesture(
        tester.getCenter(findStop('search-panel.recent.1')),
        kind: kind,
      );
      await tester.pump();
      expect(_fieldFocused(tester), isTrue, reason: when);
      expect(_flyout(), findsOne, reason: when);
      await gesture.up();
      await tester.pump();
      expect(history.added, ['dune', 'dune messiah'], reason: when);
      expect(_flyout(), findsNothing, reason: when);
      sources.searchOf(_zeta).answer([
        for (var n = 0; n < 10; n++) 'dune messiah $n',
      ]);
      await tester.pumpAndSettle();
      expect(_card('dune messiah 0'), findsOne, reason: when);

      // A tap outside, below the results. It lets go of the field: on a
      // tablet by Ruling 3G-98(1), and on a desktop by the platform's own
      // rule for a click.
      await open();
      final below = tester.getRect(_card('dune messiah 0')).bottom + 60;
      await tester.tapAt(
        Offset(preset.logicalSize.width / 2, below),
        kind: kind,
      );
      await tester.pumpAndSettle();
      expect(_flyout(), findsNothing, reason: '$when: a tap outside');
      expect(_fieldFocused(tester), isFalse, reason: '$when: a tap outside');

      // Esc, focus staying in the field.
      await open();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_flyout(), findsNothing, reason: '$when: Esc');
      expect(_fieldFocused(tester), isTrue, reason: when);
      expect(app.location, '/search', reason: when);

      // A submit.
      await open();
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(_flyout(), findsNothing, reason: '$when: a submit');
      await tester.pumpAndSettle();
    }

    // A desktop window too narrow for one line (Rulings 3G-77 and 3G-78):
    // still a flyout under the field, over the pills' line.
    final sources = FakeSearchSources();
    await _pumpRouter(
      tester,
      history: _Log(const ['dune messiah']),
      sources: sources,
      preset: FormFactorPreset.desktopNarrow,
    );
    await _search(tester, sources, 'dune');
    await tester.pumpAndSettle();
    final field = tester.getRect(findStop('search-field'));
    final scope = tester.getRect(findStop('search-provider'));
    expect(scope.top, greaterThan(field.bottom), reason: 'two lines');
    await tester.tap(_field, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(_flyout(), findsOne);
    final flyout = tester.getRect(_flyout());
    _expectUnderField(tester, flyout);
    expect(flyout.overlaps(scope), isTrue);

    // The pills under it take no tap through it and no focus while it shows,
    // so down from the field goes into it; closed, they take focus again.
    expect(flyout.contains(scope.center), isTrue);
    final pill = tester.renderObject(findStop('search-provider'));
    expect(
      tester.hitTestOnBinding(scope.center).path.map((hit) => hit.target),
      isNot(contains(pill)),
    );
    expect(stopNode('search-provider')?.canRequestFocus, isFalse);
    await press(tester, 'D');
    expect(inSearchPanel(FocusManager.instance.primaryFocus), isTrue);
    expect(_flyout(), findsOne);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_flyout(), findsNothing);
    expectFocus('search-field');
    expect(stopNode('search-provider')?.canRequestFocus, isTrue);
  });

  testWidgets("on macOS, Esc in the focused field is the platform's: the "
      'framework leaves the key, and the cancelOperation: that the text input '
      "then sends closes the flyout, focus kept, as flutter_test's own text "
      'input sends it for a key the framework leaves (Ruling 3G-136)', (
    tester,
  ) async {
    // Set and reset in the body: the binding checks it before the tear-downs
    // run. Set before the app is pumped, so that Flutter's text editing
    // shortcuts are built as macOS's (`_macDisablingTextShortcuts`).
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      final sources = FakeSearchSources();
      final app = await _pumpRouter(
        tester,
        history: _Log(const ['dune messiah']),
        sources: sources,
        preset: FormFactorPreset.desktop,
      );
      await _search(tester, sources, 'dune');
      await tester.pumpAndSettle();
      await tester.tap(_field, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(_flyout(), findsOne, reason: 'a click in the field opens it');
      expect(_fieldFocused(tester), isTrue);

      // (a) The key alone, as a device's live binding delivers a key a suite
      // sends: the framework's half, through KeyEventSimulator, with no text
      // input of flutter_test's behind it (`registerTestTextInput` is false
      // there). macOS's text editing shortcuts map Esc in a focused field to
      // DoNothingAndStopPropagationTextIntent, which the field answers by
      // leaving the key unhandled, for the platform's text input. Nothing
      // closes.
      final handled = await KeyEventSimulator.simulateKeyDownEvent(
        LogicalKeyboardKey.escape,
      );
      await KeyEventSimulator.simulateKeyUpEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        handled,
        isFalse,
        reason: 'the framework leaves Esc in a focused field to the platform',
      );
      expect(_flyout(), findsOne, reason: 'the key alone closes nothing');
      expect(_fieldFocused(tester), isTrue, reason: 'the key alone');

      // (b) The platform's half: macOS's text input sends cancelOperation: to
      // the field it serves, the one the primary focus is in. The field maps
      // it to DismissIntent and invokes it from the primary focus
      // (EditableTextState.performSelector): the flyout closes, focus kept,
      // and Search stays. That is all it checks: on a desktop, Search's own
      // action for the intent and the page's Back close the flyout alike.
      // Search's own is pinned by 'after Esc, the field keeps focus, and a
      // route that closes hands it back without the flyout', on a tablet
      // under touch, where the page's Back would let go of the field.
      final editable = FocusManager.instance.primaryFocus?.context
          ?.findAncestorStateOfType<EditableTextState>();
      expect(
        editable,
        same(tester.state<EditableTextState>(_field)),
        reason: 'the primary focus is in the field',
      );
      editable!.performSelector('cancelOperation:');
      await tester.pumpAndSettle();
      expect(_flyout(), findsNothing, reason: 'cancelOperation: closes it');
      expect(
        _fieldFocused(tester),
        isTrue,
        reason: 'Esc keeps focus in the field (Ruling 3G-98(2))',
      );
      expect(app.location, '/search', reason: 'Search stays');

      // (c) flutter_test's own text input, registered in a host test, is
      // macOS's there: it answers a key the framework leaves with the
      // platform's selectors (MacOSTestTextInputKeyHandler), so the whole key
      // closes the flyout here, as a real key does on a Mac.
      await tester.tap(_field, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(_flyout(), findsOne, reason: 'a click opens it again');
      expect(tester.testTextInput.isRegistered, isTrue);
      final whole = await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(whole, isFalse, reason: 'the framework leaves it still');
      expect(
        _flyout(),
        findsNothing,
        reason: "the test's text input closes it",
      );
      expect(_fieldFocused(tester), isTrue, reason: 'focus kept');
      expect(app.location, '/search');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('under a two-line bar, the flyout may reach to the room under '
      'the field', (tester) async {
    final sources = FakeSearchSources();
    final tmdb = KeyedTmdb();
    await _pump(
      tester,
      history: _Log(_twelve),
      sources: sources,
      preset: FormFactorPreset.desktopNarrow,
      tmdb: tmdb.override,
    );
    await _search(tester, sources, 'dune');

    // Four recents and ten suggestions: more lines than the room holds.
    tmdb.titles([for (var n = 1; n <= 10; n++) 'Starling Tale $n']);
    await tester.enterText(_field, 'ni');
    await _settleSuggestions(tester);
    await tester.pumpAndSettle();
    expect(_flyout(), findsOne);
    expect(_recents(tester), _niRecents);
    expect(_suggestions(tester), hasLength(10));
    final field = tester.getRect(findStop('search-field'));
    final scope = tester.getRect(findStop('search-provider'));
    expect(scope.top, greaterThan(field.bottom), reason: 'two lines');
    final flyout = tester.getRect(_flyout());
    _expectUnderField(tester, flyout);

    // It hangs from the field, over the pills' line, and reaches down to the
    // page's bottom in its overlay, less the page's inset and a margin of 16,
    // as the screen counts them; what it holds beyond that scrolls.
    final screen = tester.element(find.byType(SearchScreen));
    final inset = math.max(
      ShellInsets.of(screen).bottom,
      MediaQuery.viewPaddingOf(screen).bottom,
    );
    final overlay = tester.getRect(
      find.ancestor(of: _flyout(), matching: find.byType(Overlay)).first,
    );
    expect(
      flyout.bottom,
      moreOrLessEquals(overlay.bottom - inset - 16, epsilon: 0.5),
    );
    final scroll = tester
        .state<ScrollableState>(
          find.descendant(of: _flyout(), matching: find.byType(Scrollable)),
        )
        .position;
    expect(scroll.maxScrollExtent, greaterThan(0));
  });

  testWidgets('on a desktop, the scoped entry renamed under the open flyout '
      'widens the provider pill and narrows the field, and the flyout stays '
      'under the field, as wide as it, from the first frame', (tester) async {
    final renamed = StreamController<SearchableProviders>.broadcast();
    addTearDown(renamed.close);
    Stream<SearchableProviders> views() async* {
      yield viewOf([_zeta]);
      yield* renamed.stream;
    }

    final sources = FakeSearchSources();
    await _pumpRouter(
      tester,
      history: _Log(const ['dune messiah']),
      sources: sources,
      views: views,
      preset: FormFactorPreset.desktop,
    );
    await _search(tester, sources, 'dune');
    await tester.pumpAndSettle();
    await tester.tap(_field, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byType(SearchScreen)))
        .read(searchScreenControllerProvider.notifier)
        .chooseProvider(_zeta);
    await tester.pumpAndSettle();
    expect(_flyout(), findsOne);
    _expectUnderField(tester, tester.getRect(_flyout()));
    final before = tester.getRect(findStop('search-field'));

    // Only the bar draws the name, so only the bar would be built again: the
    // flyout is measured again as the screen is. The view comes through its
    // stream, and the first frame that draws its name is the one checked.
    const name = 'Zeta Prime of the Long Name';
    final named = find.descendant(
      of: findStop('search-provider'),
      matching: find.text('Only $name'),
    );
    renamed.add(viewOf([skyEntry('com.zeta', name: name)]));
    for (var frame = 0; named.evaluate().isEmpty; frame++) {
      expect(frame, lessThan(4), reason: 'the new name is drawn');
      await tester.pump();
    }
    final field = tester.getRect(findStop('search-field'));
    expect(field.right, lessThan(before.right - 100), reason: 'the field');
    _expectUnderField(tester, tester.getRect(_flyout()));
    await tester.pumpAndSettle();
    _expectUnderField(tester, tester.getRect(_flyout()));
  });

  testWidgets('in the flyout, a hovered or focused × or fill arrow shows its '
      'tooltip, and nothing throws', (tester) async {
    // A tooltip lays itself out from its paint transform, which no follower's
    // layer may lie under: the flyout is placed from the field's box (Ruling
    // 3G-100).
    const remove = 'Remove nimbus drift from search history';
    const fill = 'Put Nimbus Rising in the search field';

    // The flyout after a query, the recents and suggestions for `nim` in it.
    Future<void> open(FormFactorPreset preset) async {
      final when = 'on ${preset.name}';
      final sources = FakeSearchSources();
      final tmdb = KeyedTmdb();
      await _pump(
        tester,
        history: _Log(_twelve),
        sources: sources,
        preset: preset,
        tmdb: tmdb.override,
      );
      await _search(tester, sources, 'dune');
      await tester.pumpAndSettle();
      tmdb.titles(_nimAnswer);
      await tester.enterText(_field, 'nim');
      await _settleSuggestions(tester);
      await tester.pumpAndSettle();
      expect(_flyout(), findsOne, reason: when);
      expect(_recents(tester), _nimRecents, reason: when);
      expect(_suggestions(tester), _nimSuggestions, reason: when);
      expect(find.text(remove), findsNothing, reason: when);
      expect(find.text(fill), findsNothing, reason: when);
    }

    // Key focus, on a desktop and on a tablet: along the first recent to its
    // ×, then down to the first suggestion and along to its fill arrow.
    for (final preset in [
      FormFactorPreset.desktop,
      FormFactorPreset.tabletPortrait,
    ]) {
      final when = 'on ${preset.name}';
      await open(preset);
      await press(tester, 'DR');
      expectFocus('search-panel.recent.0.remove');
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$when: the ×');
      expect(find.text(remove), findsOne, reason: '$when: the ×');
      await press(tester, 'LDDDDR');
      expectFocus('search-panel.suggestion.0.fill');
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$when: the fill arrow');
      expect(find.text(fill), findsOne, reason: '$when: the fill arrow');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: when);
    }

    // A mouse's hover on a desktop: each shows 500 ms in.
    await open(FormFactorPreset.desktop);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(
      location: tester.getCenter(findStop('search-panel.recent.0.remove')),
    );
    addTearDown(mouse.removePointer);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull, reason: 'a hover on the ×');
    expect(find.text(remove), findsOne, reason: 'a hover on the ×');
    await mouse.moveTo(
      tester.getCenter(findStop('search-panel.suggestion.0.fill')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull, reason: 'a hover on the fill arrow');
    expect(find.text(fill), findsOne, reason: 'a hover on the fill arrow');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets("a TV shows the panel over results only while the grid's typing "
      'holds it, latched for each edit', (tester) async {
    // Ruling 3T-9: 3G's TV showed none. Focus alone shows none, and the
    // grid's typing shows it, from a text that isn't the query while the
    // panel holds a row, until the text is the query again.
    final sources = FakeSearchSources();
    await _pump(
      tester,
      history: _Log(const ['dune messiah']),
      sources: sources,
      preset: FormFactorPreset.tv,
    );
    expect(_panel(), findsOne, reason: 'before a query, the body');
    // The query in the field, as a submit writes it: the field's and the
    // controller's.
    _editable(tester).controller.text = 'dune';
    _container(tester).read(searchScreenControllerProvider.notifier)
      ..setText('dune')
      ..submit('dune');
    await tester.pump();
    sources.searchOf(_zeta).answer([for (var n = 0; n < 10; n++) 'dune $n']);
    await tester.pump();
    expect(_card('dune 0'), findsOne);

    expect(_focusStop(tester, 'search-field'), isTrue);
    await tester.pump();
    await tester.pumpAndSettle();
    expectFocus('search-field');
    expect(_state(tester).panel.recents, ['dune', 'dune messiah']);
    expect(_panel(), findsNothing);
    expect(_flyout(), findsNothing);
    expect(_results(), findsOne);
    // Down from the provider pill goes into the results: since plan 3T the
    // letter grid lies under the field, whose Down enters it (Rulings 3T-2
    // and 3T-8).
    expect(_focusStop(tester, 'search-provider'), isTrue);
    await tester.pumpAndSettle();
    await press(tester, 'D');
    expectFocus('search-${_zeta.id}.0');

    // OK on the grid's key [key], focused first.
    Future<void> key(String key) async {
      expect(_focusStop(tester, 'search-grid.$key'), isTrue);
      await tester.pumpAndSettle();
      await press(tester, 'O');
    }

    // Backspace: "dun", which both recents match, over the results, which
    // stay built offstage.
    await key('backspace');
    expect(_editable(tester).controller.text, 'dun');
    expect(_panel(), findsOne);
    expect(_recents(tester), ['dune', 'dune messiah']);
    expect(_flyout(), findsNothing);
    expect(_results(), findsNothing);
    expect(_results(skipOffstage: false), findsOne);
    // x: no recent matches "dunx", and the panel stays for the edit, empty.
    await key('x');
    expect(_editable(tester).controller.text, 'dunx');
    expect(_state(tester).panel.recents, isEmpty);
    expect(_panel(), findsOne, reason: 'latched for the edit');
    expect(_recents(tester), isEmpty);
    expect(_results(), findsNothing);
    // Backspace, then e: the query again, and the results as they were.
    await key('backspace');
    expect(_panel(), findsOne);
    await key('e');
    expect(_editable(tester).controller.text, 'dune');
    expect(_panel(), findsNothing);
    expect(_results(), findsOne);
    expect(_card('dune 0'), findsOne);
  });

  testWidgets("on a TV, Esc with nothing to undo is the page's Back", (
    tester,
  ) async {
    // The screen's Esc closes the panel only while it shows over the results,
    // which a TV's never does (Ruling 3G-98(2)). On a TV Esc reaches Search's
    // `PopScope` as a remote's Back does (plan 3T, Ruling 3T-10): with nothing
    // to undo it is the page's Back, which takes focus to the rail, from a
    // recent before a query; with a query held it clears the search first.
    final sources = FakeSearchSources();
    final app = await _pumpRouter(
      tester,
      history: _Log(const ['dune messiah', 'dune part two']),
      sources: sources,
      preset: FormFactorPreset.tv,
    );

    // Before a query, on the body's first recent, Down from the provider pill:
    // since plan 3T the letter grid lies under the field, whose Down enters
    // it (Rulings 3T-2 and 3T-8).
    expect(_focusStop(tester, 'search-provider'), isTrue);
    await tester.pumpAndSettle();
    await press(tester, 'D');
    expectFocus('search-panel.recent.0');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expectFocus('rail.search');
    expect((app.location, app.exits), ('/search', 0));

    // After one, on a card: the first Esc clears the search, and focus on the
    // card, which goes with it, moves to the field (Ruling 3T-10's rung 2).
    // The next, with nothing to undo, is the page's Back, to the rail.
    _container(tester)
        .read(searchScreenControllerProvider.notifier)
        .submit('dune');
    await tester.pump();
    sources.searchOf(_zeta).answer([for (var n = 0; n < 10; n++) 'dune $n']);
    await tester.pumpAndSettle();
    expect(_focusStop(tester, 'search-${_zeta.id}.0'), isTrue);
    await tester.pumpAndSettle();
    expectFocus('search-${_zeta.id}.0');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_state(tester).query, isEmpty, reason: 'cleared');
    expect(_editable(tester).controller.text, isEmpty);
    expectFocus('search-field');
    expect((app.location, app.exits), ('/search', 0));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expectFocus('rail.search');
    expect((app.location, app.exits), ('/search', 0));
  });

  testWidgets("Back closes the panel, and the shell's back sees nothing", (
    tester,
  ) async {
    final sources = FakeSearchSources();
    final app = await _pumpRouter(
      tester,
      history: _Log(const ['dune messiah']),
      sources: sources,
    );
    await _search(tester, sources, 'dune');
    await tester.pumpAndSettle();
    await tester.tap(_field);
    await tester.pumpAndSettle();
    expect(_panel(), findsOne);
    expect(_results(), findsNothing);
    final exits = app.exits;

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_panel(), findsNothing);
    expect(_results(), findsOne);
    expect(app.location, '/search');
    expect(app.exits, exits);

    // With the panel closed, Back is the shell's again.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(app.location, '/home');
  });

  testWidgets('on touch, a route over Search that closes brings back neither '
      'the panel nor the keyboard', (tester) async {
    // The review's paths (Ruling 3G-98): on a phone and a tablet, by touch,
    // the panel open over the results, then a route over Search and back.
    for (final (path, preset) in [
      ('Back, a card, Back', FormFactorPreset.phonePortrait),
      ('a card outside the flyout, Back', FormFactorPreset.tabletPortrait),
      ('Back, a card, Back', FormFactorPreset.tabletPortrait),
      ("the provider pill's menu, dismissed", FormFactorPreset.phonePortrait),
    ]) {
      final when = '${preset.name}, $path';
      final sources = FakeSearchSources();
      final app = await _pumpRouter(
        tester,
        history: _Log(const ['dune messiah']),
        sources: sources,
        preset: preset,
      );
      await _search(tester, sources, 'dune');
      await tester.pumpAndSettle();
      await tester.tap(_field);
      await tester.pumpAndSettle();
      expect(_panel(), findsOne, reason: when);
      final tablet = preset == FormFactorPreset.tabletPortrait;
      expect(_flyout(), tablet ? findsOne : findsNothing, reason: when);

      // A touch on [card] opens its title, and Back closes it. The title
      // page is left unsettled, as it may wait on its sources.
      Future<void> title(Finder card) async {
        await tester.tap(card);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(app.location, isNot('/search'), reason: '$when: the title');
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
      }

      switch (path) {
        case 'Back, a card, Back':
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(_panel(), findsNothing, reason: '$when: Back');
          expect(_fieldFocused(tester), isFalse, reason: '$when: Back');
          await title(_card('dune 0'));
        case 'a card outside the flyout, Back':
          final flyout = tester.getRect(_flyout());
          final window = Offset.zero & preset.logicalSize;
          final outside = [for (var n = 0; n < 10; n++) _card('dune $n')]
              .firstWhere((card) {
                if (card.evaluate().isEmpty) return false;
                final box = tester.getRect(card);
                return !box.overlaps(flyout) && window.contains(box.center);
              });
          await title(outside);
        default:
          await tester.tap(findStop('search-provider'));
          await tester.pumpAndSettle();
          expect(_panel(), findsNothing, reason: '$when: the menu');
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
      }

      expect(app.location, '/search', reason: when);
      expect(_panel(), findsNothing, reason: when);
      expect(_flyout(), findsNothing, reason: when);
      expect(_results(), findsOne, reason: when);
      expect(_fieldFocused(tester), isFalse, reason: when);
      expect(tester.testTextInput.isVisible, isFalse, reason: when);
    }
  });

  testWidgets('after Esc, the field keeps focus, and a route that closes hands '
      'it back without the flyout', (tester) async {
    final sources = FakeSearchSources();
    final app = await _pumpRouter(
      tester,
      history: _Log(const ['dune messiah']),
      sources: sources,
      preset: FormFactorPreset.tabletPortrait,
    );
    await _search(tester, sources, 'dune');
    await tester.pumpAndSettle();
    await tester.tap(_field);
    await tester.pumpAndSettle();
    expect(_flyout(), findsOne);

    // Esc closes it, and the field keeps focus (Ruling 3G-98(2)).
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_flyout(), findsNothing);
    expect(_fieldFocused(tester), isTrue);
    expect(app.location, '/search');

    // A touch on a card, the flyout closed, leaves the field its focus and
    // opens the title. Back from it hands focus back to the field, which
    // opens nothing (Ruling 3G-98(4)).
    await tester.tap(_card('dune 0'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(app.location, isNot('/search'));
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(app.location, '/search');
    expect(_fieldFocused(tester), isTrue);
    expect(_flyout(), findsNothing);
    expect(_results(), findsOne);

    // The mark lasted only through the hand-back: a key move away and back
    // into the field opens the flyout.
    await press(tester, 'D');
    expect(_fieldFocused(tester), isFalse);
    await press(tester, 'U');
    expectFocus('search-field');
    await tester.pumpAndSettle();
    expect(_flyout(), findsOne);
  });

  testWidgets('with keys on a phone or a tablet, Back closes the panel and '
      'keeps focus in the field, and Down enters the results on the card '
      'left', (tester) async {
    // Ruling 3G-99, from probe P4m: Back lets go of the field only under
    // touch. With keys in use it closes the panel and leaves focus in the
    // field, as before Ruling 3G-98.
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
    ]) {
      final when = 'on ${preset.name}';
      final sources = FakeSearchSources();
      final app = await _pumpRouter(
        tester,
        history: _Log(const ['dune messiah']),
        sources: sources,
        preset: preset,
      );
      await _search(tester, sources, 'dune');
      await tester.pumpAndSettle();
      final card = 'search-${_zeta.id}';

      // By keys along the rail, then up into the field, which opens the panel:
      // by the chips, and by the row's heading where it lies nearer. Keys are
      // in use.
      expect(_focusStop(tester, '$card.0'), isTrue, reason: when);
      await tester.pump();
      await press(tester, 'RRR');
      expectFocus('$card.3');
      for (var n = 0; n < 3 && focusedStopId() != 'search-field'; n++) {
        await press(tester, 'U');
      }
      expectFocus('search-field');
      await tester.pumpAndSettle();
      expect(_panel(), findsOne, reason: when);
      expect(
        FocusManager.instance.highlightMode,
        FocusHighlightMode.traditional,
        reason: when,
      );

      // Back closes it and leaves focus in the field.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(app.location, '/search', reason: when);
      expect(_panel(), findsNothing, reason: '$when: Back');
      expect(_results(), findsOne, reason: '$when: Back');
      expect(_fieldFocused(tester), isTrue, reason: '$when: Back');

      // Down enters the results: the chip under the field, then the rail on
      // the card left, by the row's heading where it lies nearer.
      await press(tester, 'D');
      expectFocus(searchChipStop(_zeta.id));
      for (var n = 0; n < 2 && focusedStopId() != '$card.3'; n++) {
        await press(tester, 'D');
      }
      expectFocus('$card.3');
    }
  });

  testWidgets(
    'with keys in use, Return closes the panel and keeps focus in the '
    'field, and Down goes on into the results; the search key of a keyboard on '
    'the screen lets go of the field',
    (tester) async {
      addTearDown(tester.view.resetViewInsets);
      for (final preset in [
        FormFactorPreset.desktop,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.phonePortrait,
      ]) {
        final when = 'on ${preset.name}';
        final sources = FakeSearchSources();
        final app = await _pumpRouter(
          tester,
          history: _Log(const ['dune messiah']),
          sources: sources,
          preset: preset,
        );
        await tester.tap(_field);
        await tester.pumpAndSettle();
        // A keyboard's Return is a key first, and then the field's action.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(
          FocusManager.instance.highlightMode,
          FocusHighlightMode.traditional,
          reason: when,
        );
        await _search(tester, sources, 'dune');
        final frames = _PanelFrames(tester);
        await tester.pumpAndSettle();
        expect(app.location, '/search', reason: when);
        expect(_fieldFocused(tester), isTrue, reason: '$when: Return keeps it');
        expect(_panel(), findsNothing, reason: when);
        expect(_results(), findsOne, reason: when);
        await press(tester, 'D');
        expectFocus(searchChipStop(_zeta.id));
        await tester.pumpAndSettle();
        frames.stop();
        expect(
          frames.panels,
          everyElement(0),
          reason: '$when: Down opens none',
        );

        // Typing goes on in the field, and opens the panel again.
        expect(_focusStop(tester, 'search-field'), isTrue, reason: when);
        await tester.enterText(_field, 'du');
        await tester.pumpAndSettle();
        expect(_panel(), findsOne, reason: '$when: typing');

        // With a keyboard on the screen, over the results, it goes with the
        // field's focus, though keys were in use.
        if (preset != FormFactorPreset.desktop) {
          tester.view.viewInsets = FakeViewPadding(
            bottom: 300 * tester.view.devicePixelRatio,
          );
          await tester.pump();
          await _search(tester, sources, 'dune part');
          await tester.pumpAndSettle();
          expect(
            _fieldFocused(tester),
            isFalse,
            reason: '$when: a touch search',
          );
          expect(_panel(), findsNothing, reason: when);
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
        }
      }
    },
  );

  // Ruling 3G-120 (the final review's lens B, I1 and its question 4; 3G-13's
  // N2): when a stop of the results goes under focus, the move that follows
  // opens neither the flyout nor the panel. Only the person's own focusing of
  // the field opens them (Rulings 3G-66(3) and 3G-98(4)). Each frame from the
  // press until the page settles is read once it is laid out and painted
  // ([_PanelFrames]).
  for (final (primary, stop) in [
    ("the only failed chip's Retry", searchChipStop(_zeta.id)),
    ("the failed state's Retry", 'search-again'),
  ]) {
    testWidgets('with keys in use, Enter on $primary leaves focus on the field '
        'and builds the panel in no frame, on a desktop and a phone; the '
        "person's own tap in the field, or key move into it, then opens it", (
      tester,
    ) async {
      for (final preset in [
        FormFactorPreset.desktop,
        FormFactorPreset.phonePortrait,
      ]) {
        final when = '$primary on ${preset.name}';
        final sources = FakeSearchSources();
        await _pumpRouter(
          tester,
          history: _Log(const ['dune messiah']),
          sources: sources,
          preset: preset,
        );
        await _failSearch(tester, sources, when);

        // By key from the field: the band's chip, then the state's Retry.
        await press(tester, 'D');
        if (stop == 'search-again') await press(tester, 'D');
        expect(focusedStopId(), stop, reason: when);
        final frames = _PanelFrames(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        frames.stop();
        expect(sources.searches, hasLength(2), reason: '$when: Zeta again');
        expect(focusedStopId(), 'search-field', reason: when);
        expect(frames.panels, isNotEmpty, reason: when);
        expect(
          frames.panels,
          everyElement(0),
          reason: '$when: no frame builds the panel',
        );
        expect(_results(), findsOne, reason: when);

        // The person's own tap in the field opens it, and Esc closes it.
        await _toFieldByEsc(tester, '$when, after');
        // So does a key move into the field, once the run gave Zeta's cards.
        sources.searchOf(_zeta).answer([
          for (var n = 0; n < 10; n++) 'dune $n',
        ]);
        await tester.pumpAndSettle();
        await press(tester, 'D');
        expect(_fieldFocused(tester), isFalse, reason: '$when: Down');
        await press(tester, 'U');
        expect(focusedStopId(), 'search-field', reason: '$when: Up');
        await tester.pumpAndSettle();
        expect(_panel(), findsOne, reason: '$when: a key move into the field');
        expect(
          _flyout(),
          preset == FormFactorPreset.desktop ? findsOne : findsNothing,
          reason: when,
        );
      }
    });
  }

  testWidgets('on a desktop, Enter on the scoped none state\'s Search all, '
      'which keys a new list, puts focus on the first card of its first '
      'section with hits, else on the field, and builds the flyout in no '
      'frame', (tester) async {
    final yew = skyEntry('com.yew', name: 'Yew');
    for (final hits in [true, false]) {
      final when = hits ? "with Yew's hits" : 'with none';
      final sources = FakeSearchSources();
      await _pumpRouter(
        tester,
        history: _Log(const ['dune messiah']),
        sources: sources,
        providers: [_zeta, yew],
        preset: FormFactorPreset.desktop,
      );
      await tester.enterText(_field, 'dune');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      sources.searchOf(_zeta).answer(const []);
      sources.searchOf(yew).answer([
        if (hits)
          for (var n = 0; n < 10; n++) 'dune $n',
      ]);
      await tester.pumpAndSettle();
      _container(tester)
          .read(searchScreenControllerProvider.notifier)
          .chooseProvider(_zeta);
      await tester.pumpAndSettle();
      expect(_state(tester).phase, SearchPhase.none, reason: when);
      expect(findStop('search-all'), findsOne, reason: when);
      await _toFieldByEsc(tester, when);

      await press(tester, 'D');
      expect(focusedStopId(), 'search-all', reason: when);
      final frames = _PanelFrames(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      frames.stop();
      expect(_state(tester).choice, const SearchChoice(), reason: when);
      expect(
        focusedStopId(),
        hits ? 'search-${yew.id}.0' : 'search-field',
        reason: when,
      );
      expect(frames.panels, isNotEmpty, reason: when);
      expect(
        frames.panels,
        everyElement(0),
        reason: '$when: no frame builds the flyout',
      );
    }
  });

  testWidgets('as the site that needs the person clears under focus, focus '
      "goes to the check section's chevron; no frame builds the panel, on a "
      'desktop and a phone', (tester) async {
    final yew = skyEntry('com.yew', name: 'Yew');
    const host = 'one.site.test';
    for (final preset in [
      FormFactorPreset.desktop,
      FormFactorPreset.phonePortrait,
    ]) {
      final when = 'on ${preset.name}';
      final checks = FakeSearchHostChecks()..put(hostCheckOf(host, [_zeta]));
      final sources = FakeSearchSources();
      await _pumpRouter(
        tester,
        history: _Log(const ['dune messiah']),
        sources: sources,
        providers: [_zeta, yew],
        preset: preset,
        checks: checks,
      );
      await submitCheckQuery(tester);
      sources.searchOf(_zeta).fail(ExtensionNeedsPerson(_zeta.plugin, host));
      sources.searchOf(yew).answer([for (var n = 0; n < 10; n++) 'dune $n']);
      await tester.pumpAndSettle();
      expect(findStop('search-checks.verify'), findsOne, reason: when);
      await _toFieldByEsc(tester, when);

      // By key from the field: Yew's chip, as Zeta's, which waits on its site's
      // check, is no stop; then the check section's Verify.
      await press(tester, 'D');
      expect(focusedStopId(), searchChipStop(yew.id), reason: when);
      await press(tester, 'D');
      expect(focusedStopId(), 'search-checks.verify', reason: when);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(checks.verifyCalls, [host], reason: when);

      // The host clears: Verify goes, and Zeta's section runs again.
      final frames = _PanelFrames(tester);
      checks
        ..put(
          hostCheckOf(host, [_zeta], state: HostCheckState.cleared, minutes: 2),
        )
        ..emit()
        ..answer(host, cleared: true);
      await tester.pumpAndSettle();
      expect(
        findStop('search-checks.verify', skipOffstage: false),
        findsNothing,
        reason: '$when: the site cleared',
      );
      frames.stop();
      expect(focusedStopId(), 'search-checks.sites', reason: when);
      expect(frames.panels, isNotEmpty, reason: when);
      expect(
        frames.panels,
        everyElement(0),
        reason: '$when: no frame builds the panel',
      );
    }
  });

  // A site keeps its row until the query ends, in every state, so the results
  // are held as the case gives them.
  testWidgets('as the whole check section goes under focus on its chevron, '
      'focus goes to the first card of the first section with hits; no frame '
      'builds the panel, on a desktop and a phone', (tester) async {
    final yew = skyEntry('com.yew', name: 'Yew');
    final sections = [
      heldSection(
        _zeta,
        SearchSectionStatus.failed,
        failure: FailureReason.needsCheck,
      ),
      ...landedSections([yew], hits: 10),
    ];
    for (final preset in [
      FormFactorPreset.desktop,
      FormFactorPreset.phonePortrait,
    ]) {
      final when = 'on ${preset.name}';
      await _pumpRouter(
        tester,
        history: _Log(const ['dune messiah']),
        sources: FakeSearchSources(),
        providers: [_zeta, yew],
        preset: preset,
        held: true,
      );
      await holdSearch(
        tester,
        heldQuery(
          sections,
          checks: [
            SearchCheck(
              host: 'one.site.test',
              state: HostCheckState.cleared,
              sectionIds: {_zeta.id},
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(findStop('search-checks.verify'), findsNothing, reason: when);
      await _toFieldByEsc(tester, when);

      // By key from the field, by Yew's chip, to the check section's chevron.
      await press(tester, 'DD');
      expect(focusedStopId(), 'search-checks.sites', reason: when);

      final frames = _PanelFrames(tester);
      await holdSearch(tester, heldQuery(sections));
      await tester.pumpAndSettle();
      frames.stop();
      expect(findCheckSection(skipOffstage: false), findsNothing, reason: when);
      expect(focusedStopId(), 'search-${yew.id}.0', reason: when);
      expect(frames.panels, isNotEmpty, reason: when);
      expect(
        frames.panels,
        everyElement(0),
        reason: '$when: no frame builds the panel',
      );
    }
  });

  // Ruling 3G-120's early return (Ruling 3G-133; part 1c's re-review, plant
  // A5): a move whose focus is not followed lets go of the hold all the same.
  // Here the person's touch on the focused chip's Retry hides focus as the
  // chip's stop goes, so the move acts on nothing. The person's own key move
  // into the field then opens the panel.
  testWidgets(
    "with keys in use, a tap on the focused chip's Retry hides focus, "
    "and the move that follows none lets go of the panel's hold: a key move "
    'into the field then opens the panel, on a desktop and a phone',
    (tester) async {
      for (final preset in [
        FormFactorPreset.desktop,
        FormFactorPreset.phonePortrait,
      ]) {
        final when = 'on ${preset.name}';
        final sources = FakeSearchSources();
        await _pumpRouter(
          tester,
          history: _Log(const ['dune messiah']),
          sources: sources,
          preset: preset,
        );
        await _failSearch(tester, sources, when);
        await press(tester, 'D');
        expect(focusedStopId(), searchChipStop(_zeta.id), reason: when);

        // The person's touch on the chip's Retry: Zeta runs again, and the
        // chip's stop goes with focus hidden.
        await tester.tap(findStop(searchChipStop(_zeta.id)));
        await tester.pumpAndSettle();
        expect(sources.searches, hasLength(2), reason: '$when: Zeta again');
        expect(
          FocusManager.instance.highlightMode,
          FocusHighlightMode.touch,
          reason: '$when: the touch hides focus',
        );

        // Once the run gives Zeta's cards, Down and Up by key: the field's
        // focus opens the panel, no hold left.
        sources.searchOf(_zeta).answer([
          for (var n = 0; n < 10; n++) 'dune $n',
        ]);
        await tester.pumpAndSettle();
        await press(tester, 'D');
        await press(tester, 'U');
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'search-field', reason: '$when: Up');
        expect(_panel(), findsOne, reason: '$when: a key move into the field');
      }
    },
  );

  // Ruling 3G-120's second step (Ruling 3G-133; part 1c's re-review, plant
  // A8): as the check section goes under focus, the first section with hits
  // lies past the list's cache, under four that run again in their places, so
  // the move brings its section into view, focuses its card once the next frame
  // has built it, and only then lets go of the hold. The person's own key move
  // into the field then opens the panel. The results are held as the case gives
  // them: sections that search for the first time stand below (plan 3I,
  // decision 6).
  testWidgets('as the check section goes under focus, with the first section '
      "with hits past the list's cache, the move's second step lets go of the "
      "panel's hold: a key move into the field then opens the panel, on a "
      'desktop and a phone', (tester) async {
    final yew = skyEntry('com.yew', name: 'Yew');
    final again = [
      for (var n = 1; n <= 4; n++) skyEntry('com.s$n', name: 'S$n'),
    ];
    final sections = [
      heldSection(
        _zeta,
        SearchSectionStatus.failed,
        failure: FailureReason.needsCheck,
      ),
      ...landedSections([...again, yew], again: {0, 1, 2, 3}, hits: 10),
    ];
    for (final preset in [
      FormFactorPreset.desktop,
      FormFactorPreset.phonePortrait,
    ]) {
      final when = 'on ${preset.name}';
      await _pumpRouter(
        tester,
        history: _Log(const ['dune messiah']),
        sources: FakeSearchSources(),
        providers: [_zeta, ...again, yew],
        preset: preset,
        held: true,
      );
      await holdSearch(
        tester,
        heldQuery(
          sections,
          checks: [
            SearchCheck(
              host: 'one.site.test',
              state: HostCheckState.needsPerson,
              sectionIds: {_zeta.id},
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(findStop('search-checks.verify'), findsOne, reason: when);
      await _toFieldByEsc(tester, when);

      // By key from the field, by Yew's chip, to the check section's Verify.
      await press(tester, 'DD');
      expect(focusedStopId(), 'search-checks.verify', reason: when);
      expect(
        findStop('search-${yew.id}.0', skipOffstage: false),
        findsNothing,
        reason: "$when: Yew's card lies past the list's cache",
      );

      // The check section goes, and focus lands on Yew's first card a frame
      // later.
      await holdSearch(tester, heldQuery(sections));
      await tester.pumpAndSettle();
      expect(findStop('search-checks.verify'), findsNothing, reason: when);
      expect(focusedStopId(), 'search-${yew.id}.0', reason: when);

      // Up by key into the field, by Yew's heading where it stands between:
      // the field's focus opens the panel, no hold left.
      for (var n = 0; n < 4 && focusedStopId() != 'search-field'; n++) {
        await press(tester, 'U');
      }
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'search-field', reason: '$when: Up');
      expect(_panel(), findsOne, reason: '$when: a key move into the field');
    }
  });

  testWidgets("on a phone the field's × over the results, the field without "
      'focus, puts the person into it: the keyboard and the recents', (
    tester,
  ) async {
    final sources = FakeSearchSources();
    await _pumpRouter(tester, history: _Log(_twelve), sources: sources);
    await _search(tester, sources, 'dune');
    await tester.pumpAndSettle();
    expect(_results(), findsOne);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(findStop('search-field.clear'));
    await tester.pumpAndSettle();
    expectFocus('search-field');
    expect(tester.testTextInput.isVisible, isTrue);
    expect(_panel(), findsOne);
    expect(_recents(tester), ['dune', ..._twelve.take(9)]);
    // Back's first step leaves the field, to the results as they were.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_results(), findsOne);
    expect(sources.asked, [_zeta.id]);
  });

  testWidgets(
    'on a phone with the keyboard up the bottom pill stays under it',
    (tester) async {
      final sources = FakeSearchSources();
      await _pumpRouter(tester, history: _Log(_twelve), sources: sources);
      await _search(tester, sources, 'dune');
      await tester.pumpAndSettle();
      await tester.tap(_field);
      await tester.pumpAndSettle();
      await tester.tap(findStop('search-field.clear'));
      await tester.pumpAndSettle();
      expect(_recents(tester), ['dune', ..._twelve.take(9)]);
      final pill = find.byKey(const ValueKey('nf.pill'));
      final resting = tester.getRect(pill);

      // Density 3: a keyboard of 300 dp.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getRect(pill), resting);
      expect(_panel(), findsOne);
      final window = FormFactorPreset.phonePortrait.logicalSize;
      final scroll = find
          .ancestor(of: _panel(), matching: find.byType(SingleChildScrollView))
          .first;
      expect(
        tester.getRect(scroll).bottom,
        lessThanOrEqualTo(window.height - 300 + 0.5),
        reason: "the panel scrolls in the room above the keyboard",
      );
    },
  );

  testWidgets('the panel\'s stops are search-panel.recent.<i>, '
      '.recent.<i>.remove, .clear, .suggestion.<i> and .suggestion.<i>.fill', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      final tmdb = KeyedTmdb();
      await _pump(
        tester,
        history: _Log(_twelve),
        preset: FormFactorPreset.desktop,
        tmdb: tmdb.override,
      );
      tmdb.titles(_nimAnswer);
      await tester.enterText(_field, 'nim');
      await _settleSuggestions(tester);

      // A panel, placed freely, of Clear and a list of the lines (Ruling
      // 3G-95).
      expect(_group('search-panel', FocusGroupKind.panel), findsOne);
      expect(_group('search-panel.lines', FocusGroupKind.list), findsOne);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is NfButton && widget.stopId == 'search-panel.clear',
        ),
        findsOne,
      );
      for (final (kind, count, icon, trailing) in [
        ('recent', _nimRecents.length, NfIcons.history, 'remove'),
        ('suggestion', _nimSuggestions.length, NfIcons.search, 'fill'),
      ]) {
        for (var i = 0; i < count; i++) {
          final id = 'search-panel.$kind.$i';
          expect(
            find.byWidgetPredicate(
              (widget) =>
                  widget is NfMenuRow &&
                  widget.stopId == id &&
                  widget.icon == icon,
            ),
            findsOne,
            reason: id,
          );
          expect(
            find.byWidgetPredicate(
              (widget) =>
                  widget is NfIconButton && widget.stopId == '$id.$trailing',
            ),
            findsOne,
            reason: '$id.$trailing',
          );
        }
        expect(findStop('search-panel.$kind.$count'), findsNothing);
      }
      expect(
        tester.getSemantics(findStop('search-panel.suggestion.0.fill')),
        isSemantics(
          label: 'Put Nimbus Rising in the search field',
          isButton: true,
          hasTapAction: true,
        ),
      );

      // By keys: down from the field into the panel, along a row and up it.
      await press(tester, 'D');
      expectFocus('search-panel.recent.0');
      await press(tester, 'R');
      expectFocus('search-panel.recent.0.remove');
      await press(tester, 'L');
      expectFocus('search-panel.recent.0');
      await press(tester, 'DDDD');
      expectFocus('search-panel.suggestion.0');
      await press(tester, 'R');
      expectFocus('search-panel.suggestion.0.fill');
      await press(tester, 'UUUUU');
      expectFocus('search-panel.clear');
      await press(tester, 'U');
      expectFocus('search-field');
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('Down enters the panel on its first row, and Up leaves it the '
      'way it came: by Clear to the field, on a TV to the provider pill', (
    tester,
  ) async {
    // After a query the panel over the results, a phone's in place and a
    // desktop's flyout under a bar of one line and of two; on a TV, before
    // one, the body (Ruling 3G-95).
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.desktopNarrow,
      FormFactorPreset.tv,
    ]) {
      final when = 'on ${preset.name}';
      final tv = preset == FormFactorPreset.tv;
      final sources = FakeSearchSources();
      await _pump(
        tester,
        history: _Log(const ['dune messiah', 'dune part two']),
        sources: sources,
        preset: preset,
      );
      if (!tv) await _search(tester, sources, 'dune');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      // A TV goes from the provider pill: since plan 3T the letter grid lies
      // under its field, whose Down enters it (Rulings 3T-2 and 3T-8).
      expect(
        _focusStop(tester, tv ? 'search-provider' : 'search-field'),
        isTrue,
        reason: when,
      );
      await tester.pumpAndSettle();
      expect(_panel(), findsOne, reason: when);
      expect(_recents(tester).first, tv ? 'dune messiah' : 'dune');
      expect(findStop('search-panel.clear'), findsOne, reason: when);

      await press(tester, 'D');
      expectFocus('search-panel.recent.0');
      await press(tester, 'D');
      expectFocus('search-panel.recent.1');
      if (tv) {
        // On a TV the Clear row ends the recents, and the heading has no
        // Clear, so Up from the first row is Up at the panel's top (Ruling
        // 3T-9).
        await press(tester, 'D');
        expectFocus('search-panel.clear');
        await press(tester, 'U');
        expectFocus('search-panel.recent.1');
      }
      await press(tester, 'U');
      expectFocus('search-panel.recent.0');
      if (!tv) {
        await press(tester, 'U');
        expectFocus('search-panel.clear');
      }
      // A TV's Up from the panel's top goes back to the pills, entered by
      // their own rule, never the field (Ruling 3T-8).
      await press(tester, 'U');
      expectFocus(tv ? 'search-provider' : 'search-field');
      expect(_panel(), findsOne, reason: when);
    }

    // With no recent, Down enters the first suggestion, and Up from it goes
    // back to the field.
    final tmdb = KeyedTmdb();
    await _pump(
      tester,
      history: _Log(),
      preset: FormFactorPreset.desktop,
      tmdb: tmdb.override,
    );
    tmdb.titles(const ['Nimbus Rising', 'Nimrod Gate']);
    await tester.enterText(_field, 'nim');
    await _settleSuggestions(tester);
    expect(_recents(tester), isEmpty);
    expect(_suggestions(tester), ['Nimbus Rising', 'Nimrod Gate']);
    expect(_fieldFocused(tester), isTrue);
    await press(tester, 'D');
    expectFocus('search-panel.suggestion.0');
    await press(tester, 'U');
    expectFocus('search-field');
  });

  testWidgets('right to left the panel mirrors; under Reduce Motion the '
      'flyout opens at once', (tester) async {
    final tmdb = KeyedTmdb();
    await _pump(
      tester,
      history: _Log(_twelve),
      locale: const Locale('ar'),
      tmdb: tmdb.override,
    );
    tmdb.titles(_nimAnswer);
    await tester.enterText(_field, 'nim');
    await _settleSuggestions(tester);
    for (final (row, trailing, icon) in [
      (
        'search-panel.recent.0',
        'search-panel.recent.0.remove',
        NfIcons.history,
      ),
      (
        'search-panel.suggestion.0',
        'search-panel.suggestion.0.fill',
        NfIcons.search,
      ),
    ]) {
      // The trailing button's slot is past the row's end, at the line's left.
      final box = tester.getRect(findStop(row));
      expect(tester.getCenter(findStop(trailing)).dx, lessThan(box.left));
      final glyph = tester.getRect(
        find.descendant(of: findStop(row), matching: find.byIcon(icon)),
      );
      expect(glyph.center.dx, greaterThan(box.center.dx), reason: row);
    }
    final ar = lookupAppLocalizations(const Locale('ar'));
    final heading = tester.getRect(find.text(ar.recentSearches.toUpperCase()));
    final clear = tester.getRect(findStop('search-panel.clear'));
    expect(clear.center.dx, lessThan(heading.center.dx));

    // The flyout right to left: under the field, from its start, the right.
    final sources = FakeSearchSources();
    await _pump(
      tester,
      history: _Log(const ['dune messiah']),
      sources: sources,
      preset: FormFactorPreset.desktop,
      locale: const Locale('ar'),
    );
    await _search(tester, sources, 'dune');
    await tester.tap(_field, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(_flyout(), findsOne);
    _expectUnderField(tester, tester.getRect(_flyout()));
    final row = tester.getRect(findStop('search-panel.recent.0'));
    final remove = tester.getRect(findStop('search-panel.recent.0.remove'));
    expect(remove.right, lessThanOrEqualTo(row.left + 0.5));

    // Under Reduce Motion the flyout's first frame is its last; without it,
    // it grows in.
    for (final reduceMotion in [true, false]) {
      final motion = FakeSearchSources();
      await _pump(
        tester,
        history: _Log(const ['dune messiah']),
        sources: motion,
        preset: FormFactorPreset.desktop,
        reduceMotion: reduceMotion,
      );
      await _search(tester, motion, 'dune');
      await tester.tap(_field, kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(_flyout(), findsOne);
      final opening = tester.getRect(findStop('search-panel.recent.0'));
      await tester.pumpAndSettle();
      final open = tester.getRect(findStop('search-panel.recent.0'));
      if (reduceMotion) {
        expect(opening, open, reason: 'at once under Reduce Motion');
      } else {
        expect(opening, isNot(open), reason: 'it grows in');
      }
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
  });

  testWidgets("a suggestion's fill arrow keeps its slot, unturned, and points "
      'to the start in either direction', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      for (final locale in [null, const Locale('ar')]) {
        final rtl = locale != null;
        final when = rtl ? 'right to left' : 'left to right';
        final tmdb = KeyedTmdb();
        await _pump(
          tester,
          history: _Log(_twelve),
          locale: locale,
          tmdb: tmdb.override,
        );
        tmdb.titles(_nimAnswer);
        await tester.enterText(_field, 'nim');
        await _settleSuggestions(tester);
        for (var i = 0; i < 2; i++) {
          final fill = findStop('search-panel.suggestion.$i.fill');
          final reason = '$when, $i';
          final line = tester.getRect(
            _group('search-panel.suggestion-line.$i', FocusGroupKind.row),
          );
          final row = tester.getRect(findStop('search-panel.suggestion.$i'));

          // The box the focus engine measures, through every transform
          // above it, is the button's slot: at the line's end, beside its
          // row, inside the line.
          final button = tester.renderObject<RenderBox>(fill);
          final measured = MatrixUtils.transformRect(
            button.getTransformTo(null),
            Offset.zero & button.size,
          );
          expect(measured.width, moreOrLessEquals(button.size.width));
          expect(measured.height, moreOrLessEquals(button.size.height));
          expect(measured.top, greaterThanOrEqualTo(line.top - 0.5));
          expect(measured.bottom, lessThanOrEqualTo(line.bottom + 0.5));
          if (rtl) {
            expect(measured.left, moreOrLessEquals(line.left, epsilon: 0.5));
            expect(measured.right, lessThanOrEqualTo(row.left + 0.5));
          } else {
            expect(measured.right, moreOrLessEquals(line.right, epsilon: 0.5));
            expect(measured.left, greaterThanOrEqualTo(row.right - 0.5));
          }

          // So is the box a screen reader highlights: no turn on its way.
          final node = tester.getSemantics(fill);
          expect(
            MatrixUtils.getAsTranslation(node.transform ?? Matrix4.identity()),
            isNotNull,
            reason: reason,
          );
          expect(node.rect.size, button.size, reason: reason);

          // The glyph is the catalogue's fill arrow, up and to the start:
          // drawn unturned, and mirrored right to left.
          final glyph = find.descendant(
            of: fill,
            matching: find.byIcon(NfIcons.fill),
          );
          expect(glyph, findsOne, reason: reason);
          final drawn = tester
              .renderObject<RenderBox>(
                find.descendant(of: glyph, matching: find.byType(RichText)),
              )
              .getTransformTo(null);
          expect(drawn.entry(0, 1), moreOrLessEquals(0), reason: reason);
          expect(drawn.entry(1, 0), moreOrLessEquals(0), reason: reason);
          expect(
            drawn.entry(0, 0),
            rtl ? lessThan(0) : greaterThan(0),
            reason: reason,
          );
        }
      }
    } finally {
      semantics.dispose();
    }
  });

  group('goldens', () {
    for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
      testWidgets('golden: search panel, phonePortrait, $dir', (tester) async {
        final tmdb = KeyedTmdb();
        await _pump(
          tester,
          history: _Log(_twelve),
          locale: locale,
          tmdb: tmdb.override,
        );
        tmdb.titles(_nimAnswer);
        await tester.enterText(_field, 'nim');
        await _settleSuggestions(tester);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/search_panel_phonePortrait_$dir.png'),
        );
      }, skip: skipGoldens);

      testWidgets('golden: search flyout, desktop, $dir', (tester) async {
        final sources = FakeSearchSources();
        await _pump(
          tester,
          history: _Log(_twelve),
          sources: sources,
          preset: FormFactorPreset.desktop,
          locale: locale,
        );
        await _search(tester, sources, 'nimbus');
        await tester.tap(_field, kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        expect(_flyout(), findsOne);
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/search_flyout_desktop_$dir.png'),
        );
      }, skip: skipGoldens);
    }

    testWidgets('golden: search flyout, tabletPortrait, ltr', (tester) async {
      final sources = FakeSearchSources();
      await _pump(
        tester,
        history: _Log(_twelve),
        sources: sources,
        preset: FormFactorPreset.tabletPortrait,
      );
      await _search(tester, sources, 'nimbus');
      await tester.tap(_field);
      await tester.pumpAndSettle();
      expect(_flyout(), findsOne);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/search_flyout_tabletPortrait_ltr.png'),
      );
    }, skip: skipGoldens);

    testWidgets('golden: search panel, phonePortrait, ltr, reduce motion', (
      tester,
    ) async {
      final sources = FakeSearchSources();
      await _pump(
        tester,
        history: _Log(_twelve),
        sources: sources,
        reduceMotion: true,
      );
      await _search(tester, sources, 'nimbus');
      await tester.showKeyboard(_field);
      await tester.pumpAndSettle();
      expect(_panel(), findsOne);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/search_panel_phonePortrait_ltr_reduce_motion.png',
        ),
      );
    }, skip: skipGoldens);

    testWidgets('golden: search clear confirm, desktop, ltr', (tester) async {
      final sources = FakeSearchSources();
      await _pump(
        tester,
        history: _Log(_twelve),
        sources: sources,
        preset: FormFactorPreset.desktop,
      );
      await _search(tester, sources, 'nimbus');
      await tester.tap(_field, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      await tester.tap(
        findStop('search-panel.clear'),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(find.text('Clear recent searches?'), findsOne);
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/search_clear_confirm_desktop_ltr.png'),
      );
    }, skip: skipGoldens);
  });
}
