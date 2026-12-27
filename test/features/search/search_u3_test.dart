// Plan 3T (Task 3T-6; Rulings 3T-2, 3T-3, 3T-11, 3T-12, 3T-14 and 3T-20):
// Search on a TV is U3, Appendix A's layout (AA:172), in native dp on a
// 960 × 540 TV.
//
// - **The layout:** the band 24 dp under the view's top, 44 dp high; the
//   keyboard column, the field over the letter grid, 276 dp wide from 88 dp,
//   which never scrolls, with the caption's line kept under the grid while the
//   caption is hidden; the results column, its box from the page's start,
//   padded 312 dp, so its cards, chips, summary and headers stand at 400 dp,
//   and clipped by a rect clip 340 dp into its box, at 380 dp on the screen,
//   so a rail scrolled along never draws under a key. Right to left mirrors
//   it all but the grid's keys, a to f left to right.
// - **The grid in the page:** a key writes the screen's field and tells
//   `setText` once, and builds neither the screen's frame nor the results
//   again; its Search submits through the screen's submit, trimmed, and a
//   blank text searches nothing; a pick or a fill writes the field the keys go
//   on from; typing asks for no text input connection; nothing draws at rest.
// - **The Keyboard key** asks the field's entry, the system keyboard's
//   (`SystemImeEntry`, since no `TvTextEntryScope` is put under lib/), with
//   the field's text, the search hint and the search action. Its answer
//   replaces the text, as the field's own confirm does, is told to `setText`
//   and submitted, and focus comes back to the key.
// - **TV-low** keeps lever 1 on the results column.
// - **Off a TV** no U3 is built.
// - **The panel on a TV** (Task 3T-8a; Rulings 3T-9, 3T-13(a) and 3T-41):
//   it shows in the results column while the grid's typing holds it,
//   `typing`, latched for each edit: from a text that isn't the query while
//   the panel holds a row and focus is in the keyboard column or the band,
//   until the text is the query again. Rows that come while focus is in the
//   results wait for focus to come back. Before a query it stays the idle
//   body meanwhile, showing the rows the controller holds, none while the
//   next suggestions come; after one it lies over the results, which stay
//   built offstage, ticking nothing and taking no focus, and show again as
//   they were. A pick, a submit, a restore and focus alone never show it.
//   The screen's frame reads `typing`, so a key builds it only as an edit
//   starts and as it ends; and a jump builds the screen not at all.
// - **The goldens** of Ruling 3T-20, `typed over results` Task 3T-8a's.
// - **Back on the mode rung** (Task 3T-8b; Rulings 3T-10, 3T-22 and 3T-43):
//   Search's `PopScope` holds Back while there is something to undo, the
//   field's text or a held query, and focus is in Search's content, never on
//   the rail. Its ladder closes the panel over held results first, then
//   clears the search, and else leaves Back to the shell's rung, focus to the
//   rail's item. Back comes as a remote's comes, a bare `popRoute`; as
//   Android 16 delivers it, the `goBack` key going down and up around the
//   pop, which no widget takes; and as Esc. Overlays close first. A clear
//   writes no history and asks nothing. The caption "Back clears the search"
//   shows exactly while Back would clear, and a key or a D-pad move that
//   flips `canPop` rebuilds the `PopScope` and the caption alone. Off a TV
//   Back and Esc are 3G's.
//
// Every case runs the app's real router (`pumpRouterApp`) at Search, so the
// shell's TV rail and its insets lay the page out as on a device, over fake
// sources the case answers (`searchOverrides`), a recording history, TMDB's
// client with no key (`KeylessTmdb`) or with a made-up one (`KeyedTmdb`), and
// the real controller, which notes each `setText` and each submit before it
// does it. Each TV case runs on TV-low and on a TV of 4 GB, in both
// directions where it draws. Every provider, host, query and title is made
// up.
import 'package:flutter/rendering.dart'
    show
        BackdropFilterLayer,
        ClipPathLayer,
        ClipRRectLayer,
        ClipRectLayer,
        ColorFilterLayer,
        ContainerLayer,
        Layer,
        OpacityLayer,
        RenderClipRect,
        ShaderMaskLayer;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncData, ProviderContainer, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusGroup,
        FocusMemory,
        NfLetterGrid,
        NfMenuRow,
        NfSectionHeader,
        NfTextField;
import 'package:sky_core/sky_core.dart'
    show AppDestination, DeviceFacts, MemoryPressureLevel;
import 'package:sky_extensions/sky_extensions.dart'
    show ExtensionNeedsPerson, ExtensionTimedOut, LaneLimits;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        focusedStopId,
        letterGridPath,
        letterGridPresses,
        press,
        skipGoldens,
        stopNode;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/app/shell/shell_back_controller.dart'
    show BackDispatcher, backDispatcherProvider;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/metadata/search_suggestions.dart'
    show kSearchSuggestionDelay;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/common/search/search_u3.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/search/application/search_screen_controller.dart';
import 'package:skystream/features/search/application/search_view_state.dart'
    show SearchPhase, SearchViewState;
import 'package:skystream/features/search/presentation/search_bar.dart'
    show SearchQueryBar;
import 'package:skystream/features/search/presentation/search_chips.dart'
    show SearchChipsBand;
import 'package:skystream/features/search/presentation/search_panel.dart'
    show SearchPanel;
import 'package:skystream/features/search/presentation/search_one_view.dart'
    show SearchOneView;
import 'package:skystream/features/search/presentation/search_results_view.dart'
    show SearchResultsView;
import 'package:skystream/features/search/presentation/search_section_view.dart'
    show SearchSectionView;
import 'package:skystream/features/search/presentation/search_status.dart'
    show SearchStatusLine;
import 'package:skystream/features/search/search.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';
import '../../support/search_fakes.dart';
import '../../support/test_logging.dart' show expectLogHoldsNone;
import '../home/support/home_screen_fakes.dart'
    show homePhoneFacts, tvLowFacts, tvMidFacts;
import 'support/held_search.dart';

/// The TV preset's width, in dp.
const double _width = 960;

/// The grid's group: each key's stop is `search-grid.<key>`.
const String _grid = 'search-grid';

/// Lanes wide enough that every section is asked at once.
const _wide = LaneLimits(js: 64, cloudstream: 64, http: 64);

/// A TV a case runs on: its device facts, and the direction the page reads
/// in.
typedef _Tv = ({DeviceFacts facts, TextDirection direction});

/// The TVs a case runs on, each named by its class and its direction.
final class _Tvs extends ValueVariant<_Tv> {
  _Tvs(super.values);

  @override
  String describeValue(_Tv value) =>
      '${identical(value.facts, tvLowFacts) ? 'TV-low' : 'a 4 GB TV'}, '
      '${value.direction.name}';
}

/// TV-low and a TV of 4 GB, each in both directions.
final _tvs = _Tvs({
  for (final facts in const [tvLowFacts, tvMidFacts])
    for (final direction in const [TextDirection.ltr, TextDirection.rtl])
      (facts: facts, direction: direction),
});

/// TV-low and a TV of 4 GB, right to left.
final _rtlTvs = _Tvs({
  for (final facts in const [tvLowFacts, tvMidFacts])
    (facts: facts, direction: TextDirection.rtl),
});

/// TV-low and a TV of 4 GB, left to right: the device round's, which runs
/// in English (`integration_test/search/search_screen_test.dart`).
final _ltrTvs = _Tvs({
  for (final facts in const [tvLowFacts, tvMidFacts])
    (facts: facts, direction: TextDirection.ltr),
});

/// TV-low, in both directions: lever 1's.
final _tvLow = _Tvs({
  for (final direction in const [TextDirection.ltr, TextDirection.rtl])
    (facts: tvLowFacts, direction: direction),
});

/// The history's entries, newest first, and [added] each query added,
/// trimmed, in order; [removed] each query removed, and [cleared] how many
/// times every one was.
final class _Log {
  _Log([List<String> entries = const []]) : entries = [...entries];

  final List<String> entries;
  final added = <String>[];
  final removed = <String>[];
  var cleared = 0;
}

/// The search history over a [_Log]: it adds as the store does, and notes
/// each add, each removal and each clear, which change nothing.
final class _History extends SearchHistory {
  _History(this._log);

  final _Log _log;

  @override
  Stream<List<String>> build() => Stream.value(List.unmodifiable(_log.entries));

  @override
  Future<void> add(String query) async {
    final trimmed = query.trim();
    _log.added.add(trimmed);
    if (trimmed.isEmpty) return;
    _log.entries
      ..removeWhere((entry) => entry.toLowerCase() == trimmed.toLowerCase())
      ..insert(0, trimmed);
    state = AsyncData(List.unmodifiable(_log.entries));
  }

  @override
  Future<void> remove(String query) async => _log.removed.add(query);

  @override
  Future<void> clear() async => _log.cleared++;
}

/// What the search's controller was told, in order: each `setText`'s text,
/// each submit's and each `endEdit`'s query, Back's rung 1 on a TV, and how
/// many clears, its rung 2.
final class _Told {
  final texts = <String>[];
  final submits = <String>[];
  final ends = <String>[];
  var clears = 0;
}

/// The real controller, which notes each `setText`, each submit, each
/// `endEdit` and each clear in [_told] before it does it.
final class _Spy extends SearchScreenController {
  _Spy(this._told);

  final _Told _told;

  @override
  void setText(String text) {
    _told.texts.add(text);
    super.setText(text);
  }

  @override
  void endEdit(String query) {
    _told.ends.add(query);
    super.endEdit(query);
  }

  @override
  void submit(String text) {
    _told.submits.add(text);
    super.submit(text);
  }

  @override
  void clear() {
    _told.clears++;
    super.clear();
  }
}

/// The app's Back dispatcher, which counts the keyboard's Backs it pops:
/// Esc's, through `BackShortcuts` or the page's `BackOnDismiss`.
final class _Dispatcher extends BackDispatcher {
  var pops = 0;

  @override
  Future<bool> keyboardBack(GoRouter router, {bool byEsc = false}) {
    pops++;
    return super.keyboardBack(router, byEsc: byEsc);
  }
}

/// The app on its real router at Search, with what a case reads and answers.
final class _Rig {
  _Rig._(
    this.tester,
    this.app,
    this.sources,
    this.told,
    this.log,
    this.direction,
  );

  final WidgetTester tester;
  final RouterHarness app;
  final FakeSearchSources sources;
  final _Told told;
  final _Log log;

  /// The direction the page reads in.
  final TextDirection direction;

  ProviderContainer get container => app.container;

  /// Goes to the tab [destination], as the app's navigator does, and lets it
  /// settle.
  Future<void> goTab(AppDestination destination) async {
    container.read(appNavigatorProvider).goTab(destination);
    await tester.pumpAndSettle();
  }

  /// A critical memory warning, as the platform gives one, with talker's
  /// line for it kept off the console: Search's results drop while nothing
  /// watches them.
  void warn() {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    try {
      container
          .read(memoryPressureBusProvider)
          .emit(MemoryPressureLevel.critical);
    } finally {
      debugPrint = printing;
      talker.cleanHistory();
    }
  }

  /// The edge of [rect] on the page's start side, measured from the screen's
  /// start: its left in left to right, and the screen's width less its right
  /// in right to left.
  double startOf(Rect rect) =>
      direction == TextDirection.ltr ? rect.left : _width - rect.right;

  /// The edge of [rect] on the page's end side, measured from the screen's
  /// start, as [startOf] measures.
  double endOf(Rect rect) =>
      direction == TextDirection.ltr ? rect.right : _width - rect.left;

  /// The arrow of the page's end side, as `press` names it: Right left to
  /// right, Left right to left.
  String get end => direction == TextDirection.ltr ? 'R' : 'L';

  /// The arrow of the page's start side.
  String get start => direction == TextDirection.ltr ? 'L' : 'R';

  /// The grid's key at the page's end side of its fourth row, `s` to `x`: x
  /// left to right, s right to left, as the grid's keys run left to right
  /// in either direction (Ruling 3T-3). End from it enters the results
  /// column (Ruling 3T-8).
  String get endKey => direction == TextDirection.ltr ? 'x' : 's';

  /// The grid's key at the page's start side of its first row, `a` to `f`:
  /// a left to right, f right to left. Start from it enters the rail (Ruling
  /// 3T-8).
  String get startKey => direction == TextDirection.ltr ? 'a' : 'f';

  /// The screen's strings.
  AppLocalizations get l10n =>
      AppLocalizations.of(tester.element(find.byType(SearchScreen)))!;

  /// Answers the search of [entry] with [count] titles, `<query> <name> <n>`.
  void answer(SearchableProvider entry, {int count = 10}) {
    final search = sources.searchOf(entry);
    search.answer([
      for (var n = 0; n < count; n++) '${search.query} ${entry.name} $n',
    ]);
  }
}

/// Pumps the app on its real router at Search, laid out like [preset] in
/// [direction], over fake sources, a view of [providers], lanes of [limits],
/// wide enough for all unless the case gives its own, a device of [facts],
/// the history's recording with [recents], the host checks [checks] where
/// the case gives them, TMDB's client [tmdb] or one with no key, the Back
/// [dispatcher] where the case gives one, and the real controller, spied.
Future<_Rig> _start(
  WidgetTester tester, {
  required List<SearchableProvider> providers,
  DeviceFacts facts = tvLowFacts,
  TextDirection direction = TextDirection.ltr,
  FormFactorPreset preset = FormFactorPreset.tv,
  bool reduceMotion = false,
  List<String> recents = const [],
  LaneLimits limits = _wide,
  FakeSearchHostChecks? checks,
  KeyedTmdb? tmdb,
  BackDispatcher? dispatcher,
  bool held = false,
}) async {
  final sources = FakeSearchSources();
  final told = _Told();
  final log = _Log(recents);
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    textDirection: direction,
    reduceMotion: reduceMotion,
    location: '/search',
    overrides: [
      ...searchOverrides(
        sources: sources,
        views: Stream.value(viewOf(providers)),
        limits: limits,
        facts: facts,
      ),
      if (checks != null) hostChecksProvider.overrideWithValue(checks),
      searchHistoryProvider.overrideWith(() => _History(log)),
      tmdb?.override ?? KeylessTmdb().override,
      searchScreenControllerProvider.overrideWith(() => _Spy(told)),
      if (dispatcher != null)
        backDispatcherProvider.overrideWithValue(dispatcher),
      if (held) heldSearch,
    ],
  );
  return _Rig._(tester, app, sources, told, log, direction);
}

/// [count] SkyStream entries, `com.<prefix><i>` named `<PREFIX><i>`.
List<SearchableProvider> _entries(int count, {String prefix = 's'}) => [
  for (var i = 0; i < count; i++)
    skyEntry('com.$prefix$i', name: '${prefix.toUpperCase()}$i'),
];

/// The made-up host whose check the [index]th section waits on.
String _host(int index) => 'h$index.site.test';

/// The field: the bar's, U3's on a TV.
final Finder _field = find.descendant(
  of: find.byType(SearchQueryBar),
  matching: find.byType(NfTextField),
);

/// The field's editable text, over the screen's controller.
EditableText _editable(WidgetTester tester) => tester.widget<EditableText>(
  find.descendant(of: _field, matching: find.byType(EditableText)),
);

/// The field of the system keyboard's panel, `ime.field`.
final Finder _entryField = find.byWidgetPredicate(
  (widget) => widget is NfTextField && widget.stopId == 'ime.field',
  description: "the system entry's field",
  skipOffstage: false,
);

/// The results' scroll view.
final Finder _sectionsView = find.byKey(
  const ValueKey<String>('search-sections'),
);

/// U3's clip of the results column: the `ClipRect` between U3 and the
/// results' view.
final Finder _resultsClip = find.descendant(
  of: find.byType(SearchU3),
  matching: find.ancestor(of: _results(), matching: find.byType(ClipRect)),
);

/// [root] and every layer under it, depth first.
Iterable<Layer> _layersUnder(Layer root) sync* {
  yield root;
  if (root is ContainerLayer) {
    for (
      var child = root.firstChild;
      child != null;
      child = child.nextSibling
    ) {
      yield* _layersUnder(child);
    }
  }
}

/// The results' scroll position.
ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(of: _sectionsView, matching: find.byType(Scrollable))
          .first,
    )
    .position;

/// The rail of [entry]'s section: its scroll position.
ScrollPosition _railOf(WidgetTester tester, SearchableProvider entry) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byWidgetPredicate(
              (widget) =>
                  widget is SearchSectionView &&
                  widget.section.provider.id == entry.id,
            ),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position;

/// The stop of [entry]'s section's card at [index].
String _card(SearchableProvider entry, int index) =>
    'search-${entry.id}.$index';

/// The slot of the section of the provider [id] in the list, built.
Finder _slot(String id) => find.byWidgetPredicate(
  (widget) => widget is Padding && widget.key == ValueKey<String>(id),
  description: 'the slot of $id',
  skipOffstage: false,
);

/// The sections built, by their providers' names, top to bottom.
List<String> _built(WidgetTester tester) => [
  for (final view in tester.widgetList<SearchSectionView>(
    find.byType(SearchSectionView, skipOffstage: false),
  ))
    view.section.provider.name,
];

/// The sections built whose slot lies at least in part in the results'
/// view.
List<String> _inView(WidgetTester tester) {
  final view = tester.getRect(_sectionsView);
  return [
    for (final section in tester.widgetList<SearchSectionView>(
      find.byType(SearchSectionView, skipOffstage: false),
    ))
      if (tester.getRect(_slot(section.section.provider.id)).overlaps(view))
        section.section.provider.name,
  ];
}

/// Where U3's clip of the results column clips, on the screen: its clipper's
/// rect for its box.
Rect _clipOnScreen(WidgetTester tester) {
  final clip = tester.renderObject<RenderClipRect>(_resultsClip);
  return MatrixUtils.transformRect(
    clip.getTransformTo(null),
    clip.clipper!.getClip(clip.size),
  );
}

/// The caption's kept line: the box U3 holds the caption in.
Finder _captionLine(WidgetTester tester) => find
    .ancestor(
      of: find.byWidget(tester.widget<SearchU3>(find.byType(SearchU3)).caption),
      matching: find.byType(SizedBox),
    )
    .first;

/// Focuses the stop [stop] on Search's route, as the focus engine does, and
/// lets it settle.
Future<void> _focus(WidgetTester tester, String stop) async {
  final screen = tester.element(find.byType(SearchScreen));
  expect(
    FocusEngine.of(screen).focusStop(FocusMemory.routeKeyOf(screen), stop),
    isTrue,
    reason: stop,
  );
  await tester.pumpAndSettle();
  expectFocus(stop);
}

/// Types [text] on the grid with the D-pad, from its key a, which takes focus
/// first ([letterGridPresses]). Focus ends on the last character's key.
Future<void> _type(WidgetTester tester, String text) async {
  await _focus(tester, '$_grid.a');
  await press(tester, letterGridPresses(text));
}

/// Presses OK on the grid's key [key], focused first.
Future<void> _key(WidgetTester tester, String key) async {
  await _focus(tester, '$_grid.$key');
  await press(tester, 'O');
}

/// Types [query] on the grid, then presses its Search key.
Future<void> _searchFor(WidgetTester tester, String query) async {
  await _type(tester, query);
  await _key(tester, 'submit');
}

/// Answers the system keyboard's open panel with [text], as the person types
/// it there and confirms it with the keyboard's search key, then lets the
/// panel go.
Future<void> _answerEntry(WidgetTester tester, String text) async {
  expectFocus('ime.field');
  await tester.enterText(
    find.descendant(of: _entryField, matching: find.byType(EditableText)),
    text,
  );
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await tester.pump();
  // The panel's exit: `NfMotion.exit`, 120 ms at most.
  await tester.pump(const Duration(milliseconds: 150));
  expect(_entryField, findsNothing, reason: 'the panel has gone');
}

/// Waits out the suggestions' 350 ms, and lets their answer land.
Future<void> _settleSuggestions(WidgetTester tester) async {
  await tester.pump(kSearchSuggestionDelay);
  await tester.pump();
  await tester.pump();
}

/// How many times each of the screen's frame, U3, the results' view and a
/// section's view is built again while [act] runs, as the framework notes
/// each element it builds (`debugOnRebuildDirtyWidget`).
Future<Map<Type, int>> _builds(Future<void> Function() act) async {
  final counts = <Type, int>{
    SearchScreen: 0,
    SearchU3: 0,
    SearchResultsView: 0,
    SearchSectionView: 0,
  };
  final kept = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (element, builtOnce) {
    kept?.call(element, builtOnce);
    final type = element.widget.runtimeType;
    if (counts.containsKey(type)) counts[type] = counts[type]! + 1;
  };
  try {
    await act();
  } finally {
    debugOnRebuildDirtyWidget = kept;
  }
  return counts;
}

/// The panel, shown: on a TV in U3's results column.
final Finder _panel = find.byType(SearchPanel);

/// The results' view, shown, or, with [skipOffstage] false, built offstage
/// too.
Finder _results({bool skipOffstage = true}) => find.byWidgetPredicate(
  (widget) => widget is SearchResultsView || widget is SearchOneView,
  description: "the results, every provider's or one's",
  skipOffstage: skipOffstage,
);

/// The view state as it stands.
SearchViewState _state(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(SearchScreen)),
  listen: false,
).read(searchScreenControllerProvider);

/// The rows the panel shows, top to bottom: its recents' labels, then its
/// suggestions'.
List<String> _panelRows(WidgetTester tester) => [
  for (final row in tester.widgetList<NfMenuRow>(
    find.descendant(of: _panel, matching: find.byType(NfMenuRow)),
  ))
    if (row.stopId case final stop?
        when stop.startsWith('search-panel.recent.') ||
            stop.startsWith('search-panel.suggestion.'))
      row.label,
];

/// The rows the controller holds: its recents, then its suggestions.
List<String> _heldRows(WidgetTester tester) {
  final panel = _state(tester).panel;
  return [...panel.recents, ...panel.suggestions];
}

/// TMDB's client with a made-up key, whose network answers each request it
/// is sent with the one film [title], whatever the text: [count] answers
/// queued, more than a case sends.
KeyedTmdb _suggesting({String title = 'Dune Express', int count = 40}) {
  final tmdb = KeyedTmdb();
  for (var n = 0; n < count; n++) {
    tmdb.titles([title]);
  }
  return tmdb;
}

/// Focuses the stop [stop] as [_focus] does, then draws one frame, letting
/// no time pass.
Future<void> _focusNow(WidgetTester tester, String stop) async {
  final screen = tester.element(find.byType(SearchScreen));
  expect(
    FocusEngine.of(screen).focusStop(FocusMemory.routeKeyOf(screen), stop),
    isTrue,
    reason: stop,
  );
  await tester.pump();
  expectFocus(stop);
}

/// Presses OK on each of [keys]' keys on the grid in turn, each focused
/// first and its suggestions let come, and gives how many times the screen's
/// frame, U3, the results' view and a section's view were built again over
/// the presses and the suggestions ([_builds]).
Future<Map<Type, int>> _typeEach(WidgetTester tester, String keys) async {
  final total = <Type, int>{
    SearchScreen: 0,
    SearchU3: 0,
    SearchResultsView: 0,
    SearchSectionView: 0,
  };
  for (final key in keys.split('')) {
    await _focus(tester, '$_grid.$key');
    final builds = await _builds(() async {
      await press(tester, 'O');
      await _settleSuggestions(tester);
    });
    for (final type in total.keys) {
      total[type] = total[type]! + builds[type]!;
    }
  }
  return total;
}

/// The results column's group, `search-column`.
final Finder _columnGroup = find.byWidgetPredicate(
  (widget) => widget is FocusGroup && widget.id == searchColumnGroup,
  description: 'the results column',
  skipOffstage: false,
);

/// What each frame drew, from its making on, read once the frame is laid
/// out and painted, from a persistent frame callback registered after the
/// renderer's: whether it drew the panel, the results shown, and the idle
/// body's message, [idle]. It stops at [stop], and at the case's end.
final class _Drawn {
  _Drawn(WidgetTester tester, this.idle) {
    addTearDown(stop);
    tester.binding.addPersistentFrameCallback((_) {
      if (!_noting) return;
      frames.add((
        panel: _panel.evaluate().isNotEmpty,
        results: _results().evaluate().isNotEmpty,
        idle: find.text(idle).evaluate().isNotEmpty,
      ));
    });
  }

  /// The idle body's message.
  final String idle;

  /// What each frame drew, in order.
  final frames = <({bool panel, bool results, bool idle})>[];

  var _noting = true;

  /// Stops noting.
  void stop() => _noting = false;

  /// The frames that drew the panel.
  Iterable<({bool panel, bool results, bool idle})> get withPanel =>
      frames.where((frame) => frame.panel);
}

/// The goldens' states (Ruling 3T-20): each named as its test names it, and
/// as its image does.
enum _Shot {
  idle('idle', 'idle'),
  typed('typed', 'typed'),
  results('results', 'results'),
  scoped('scoped', 'scoped'),
  noExtensions('no extensions', 'no_extensions'),
  typedOverResults('typed over results', 'typed_over_results');

  const _Shot(this.label, this.file);

  /// The state's name in the test's name.
  final String label;

  /// The state's name in the image's.
  final String file;
}

/// Draws the golden's [shot] on a TV of 4 GB in [direction], under
/// [reduceMotion]:
/// - idle: the screen as it opens, focus on the field;
/// - typed: "dune" typed on the grid, focus on its e;
/// - results: "dune" searched from the grid, focus on its Search key: one
///   section with four titles, one with two, one still searching and one
///   that timed out;
/// - scoped: the results narrowed to the first section's provider;
/// - no extensions: nothing to search, Go to Extensions in the results
///   column;
/// - typed over results: the results, then Backspace on the grid, which
///   leaves "dun": three recents match it, and the panel shows them over the
///   results, the Clear recent searches line under them, focus on Backspace
///   (Task 3T-8a; Ruling 3T-9).
Future<void> _draw(
  WidgetTester tester,
  _Shot shot, {
  required TextDirection direction,
  bool reduceMotion = false,
}) async {
  final template = skyEntry('com.results', name: 'Template');
  final more = skyEntry('com.more', name: 'Second Site');
  final searching = csEntry('Searching', provider: 'Big Catalog');
  final failed = skyEntry('com.failed', name: 'Slow Site');
  final rig = await _start(
    tester,
    providers: shot == _Shot.noExtensions
        ? const []
        : [template, more, searching, failed],
    facts: tvMidFacts,
    direction: direction,
    reduceMotion: reduceMotion,
    recents: shot == _Shot.typedOverResults
        ? const ['dune messiah', 'dunkirk']
        : const [],
  );
  switch (shot) {
    case _Shot.idle || _Shot.noExtensions:
      break;
    case _Shot.typed:
      await _type(tester, 'dune');
    case _Shot.results || _Shot.scoped || _Shot.typedOverResults:
      await _searchFor(tester, 'dune');
      rig.sources.searchOf(template).answer([
        'Dune',
        'Dune: Part Two',
        'Dune Drifter',
        'Dunes of Mars',
      ]);
      rig.sources.searchOf(more).answer(['Dune Road', 'Dune Lights']);
      rig.sources
          .searchOf(failed)
          .fail(ExtensionTimedOut(failed.plugin, const Duration(seconds: 60)));
      await tester.pump();
      if (shot == _Shot.scoped) {
        ProviderScope.containerOf(
              tester.element(find.byType(SearchScreen)),
              listen: false,
            )
            .read(searchScreenControllerProvider.notifier)
            .chooseProvider(template);
      }
      if (shot == _Shot.typedOverResults) {
        await tester.pumpAndSettle();
        await _key(tester, 'backspace');
      }
  }
  await tester.pumpAndSettle();
}

/// Search's `PopScope`, the tab's mode rung (Ruling 3T-10): the one under
/// the screen, below the shell's own.
final Finder _popScope = find.descendant(
  of: find.byType(SearchScreen),
  matching: find.byWidgetPredicate(
    (widget) => widget is PopScope,
    description: "Search's PopScope",
  ),
);

/// Whether Search's `PopScope` lets a Back go on to the shell: its `canPop`.
bool _canPop(WidgetTester tester) =>
    (tester.widget(_popScope) as PopScope).canPop;

/// The caption "Back clears the search", drawn in U3.
Finder _caption(WidgetTester tester) => find.descendant(
  of: find.byType(SearchU3),
  matching: find.text(
    AppLocalizations.of(tester.element(find.byType(SearchScreen)))!
        .searchBackClears,
  ),
);

/// Back as a remote's comes to the app, a bare `popRoute` (Ruling 3T-10),
/// let settle.
Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Back with an overlay open, a panel or a confirm: a bare `popRoute`, then
/// the overlay's exit, `NfMotion.exit`, 120 ms at most, let end.
Future<void> _backOverOverlay(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 150));
  await tester.pumpAndSettle();
}

/// The query kept in the page's storage (`search-query`), which the screen
/// reads on entry, or null while none was ever written.
Object? _keptQuery(WidgetTester tester) {
  final screen = tester.element(find.byType(SearchScreen));
  return PageStorage.maybeOf(screen)
      ?.readState(screen, identifier: 'search-query');
}

/// Search's route's focus memory, and the key it names the route by.
(FocusMemory, Object) _memoryOf(WidgetTester tester) {
  final screen = tester.element(find.byType(SearchScreen));
  return (FocusMemory.of(screen), FocusMemory.routeKeyOf(screen));
}

/// Narrows the query to [entry]'s section alone, as the picker does: the
/// controller's scope.
void _narrow(WidgetTester tester, SearchableProvider entry) =>
    ProviderScope.containerOf(
      tester.element(find.byType(SearchScreen)),
      listen: false,
    ).read(searchScreenControllerProvider.notifier).chooseProvider(entry);

/// What the screen built again while an act ran, Back's value among it
/// (Rulings 3T-10 and 3T-43): the screen's frame, U3, the results' view, a
/// section's view, Search's `PopScope`, and the caption's `Visibility`,
/// which shows or hides it.
typedef _BackBuilds = ({
  int frame,
  int u3,
  int results,
  int sections,
  int popScope,
  int caption,
});

/// How many times each of [_BackBuilds]' was built again while [act] ran,
/// as the framework notes each element it builds
/// (`debugOnRebuildDirtyWidget`).
Future<_BackBuilds> _backBuilds(
  WidgetTester tester,
  Future<void> Function() act,
) async {
  final caption = AppLocalizations.of(
    tester.element(find.byType(SearchScreen)),
  )!.searchBackClears;
  var frame = 0;
  var u3 = 0;
  var results = 0;
  var sections = 0;
  var popScope = 0;
  var captions = 0;
  final kept = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (element, builtOnce) {
    kept?.call(element, builtOnce);
    switch (element.widget) {
      case SearchScreen():
        frame++;
      case SearchU3():
        u3++;
      case SearchResultsView():
        results++;
      case SearchSectionView():
        sections++;
      case PopScope()
          when element.findAncestorWidgetOfExactType<SearchScreen>() != null:
        popScope++;
      case Visibility(child: Text(:final data)) when data == caption:
        captions++;
    }
  };
  try {
    await act();
  } finally {
    debugOnRebuildDirtyWidget = kept;
  }
  return (
    frame: frame,
    u3: u3,
    results: results,
    sections: sections,
    popScope: popScope,
    caption: captions,
  );
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets("on a TV Search is U3: the field and the grid in a 276 dp column "
      "from 88 dp that never scrolls, and the results column's cards, chips "
      'and headers at 400 dp', (tester) async {
    final tv = _tvs.currentValue!;
    final entries = _entries(6);
    final rig = await _start(
      tester,
      providers: entries,
      facts: tv.facts,
      direction: tv.direction,
    );

    // The band: 24 dp under the view's top, 44 dp high, the field in it at
    // the keyboard column's width, centred, and the pills from 400 dp.
    final band = tester.getRect(find.byType(SearchQueryBar));
    expect(band.top, 24, reason: "the band's top");
    expect(band.height, 44, reason: "the band's height");
    final field = tester.getRect(_field);
    expect(rig.startOf(field), 88, reason: "the field's start");
    expect(field.width, 276, reason: "the field's width");
    expect(field.center.dy, band.center.dy, reason: 'centred in the band');
    expect(rig.startOf(tester.getRect(findStop('search-provider'))), 400);

    // The keyboard column: the grid 12 dp under the band, as wide as the
    // field and from the same start.
    final grid = tester.getRect(find.byType(NfLetterGrid));
    expect(rig.startOf(grid), 88, reason: "the grid's start");
    expect(grid.size, const Size(276, 372), reason: "the grid's size");
    expect(grid.top, band.bottom + 12, reason: "the grid's top");
    expect(tester.widget<NfLetterGrid>(find.byType(NfLetterGrid)).id, _grid);
    // No scrollable holds either.
    expect(
      find.ancestor(
        of: find.byType(NfLetterGrid),
        matching: find.byType(Scrollable),
      ),
      findsNothing,
      reason: 'the grid never scrolls',
    );
    expect(
      find.ancestor(of: _field, matching: find.byType(Scrollable)),
      findsNothing,
      reason: 'the field never scrolls',
    );

    // A search from the grid: the results column's body runs from the
    // grid's top to the view's bottom, its box from the page's start.
    await _searchFor(tester, 'dune');
    for (final entry in entries) {
      rig.answer(entry);
    }
    await tester.pump();
    await tester.pump();
    final view = tester.getRect(_sectionsView);
    expect(view.top, grid.top, reason: "the body's top");
    expect(view.bottom, 540, reason: "the body's bottom");
    expect(rig.startOf(view), 40, reason: "the body's box starts at s");
    expect(rig.endOf(view), _width, reason: "the body's box ends at the end");

    // Card 1 of each section in view, the first chip, the status and the
    // headers at 400 dp.
    final first = entries.first;
    final chip = find.descendant(
      of: find.byType(SearchChipsBand),
      matching: find.byKey(ValueKey<String>(first.id)),
    );
    expect(rig.startOf(tester.getRect(chip)), 400, reason: 'the first chip');
    final status = tester.getRect(find.byType(SearchStatusLine));
    expect(rig.startOf(status), 400, reason: 'the status');
    final shown = _inView(tester);
    expect(shown, isNotEmpty);
    for (final entry in entries) {
      if (!shown.contains(entry.name)) continue;
      expect(
        rig.startOf(tester.getRect(findStop(_card(entry, 0)))),
        400,
        reason: "${entry.name}'s card 1",
      );
      // A header leads with the name, then its system's tag, a badge.
      final header = find.byWidgetPredicate(
        (widget) => widget is NfSectionHeader && widget.title == entry.name,
      );
      expect(
        rig.startOf(
          tester.getRect(
            find.descendant(of: header, matching: find.text(entry.name)),
          ),
        ),
        400,
        reason: "${entry.name}'s header",
      );
    }

    // The results scrolled to their end: the keyboard column stays.
    final position = _position(tester);
    expect(position.maxScrollExtent, greaterThan(0));
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    expect(tester.getRect(find.byType(NfLetterGrid)), grid);
    expect(tester.getRect(_field), field);
    expect(tester.takeException(), isNull);
  }, variant: _tvs);

  testWidgets('in right-to-left U3 mirrors, the keyboard column on the start '
      'side, its keys still a to f left to right', (tester) async {
    final tv = _rtlTvs.currentValue!;
    final entry = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [entry],
      facts: tv.facts,
      direction: tv.direction,
    );

    // The keyboard column on the right, the start side.
    final field = tester.getRect(_field);
    expect(field.right, _width - 88, reason: "the field's start");
    final grid = tester.getRect(find.byType(NfLetterGrid));
    expect(grid.right, _width - 88, reason: "the grid's start");
    expect(grid.left, _width - 88 - 276, reason: "the grid's end");
    // The pills on its left, the results column's start at 400 dp from the
    // right.
    expect(tester.getRect(findStop('search-provider')).right, _width - 400);

    // The keys still a to f, left to right, a at the grid's left; the action
    // row from Space to Keyboard; and Search under it, as wide as the grid.
    double leftOf(String key) => tester.getRect(findStop('$_grid.$key')).left;
    for (final row in NfLetterGrid.letterRows) {
      final lefts = [for (final key in row.split('')) leftOf(key)];
      expect(lefts.first, grid.left, reason: '$row from the left');
      for (var i = 1; i < lefts.length; i++) {
        expect(lefts[i], greaterThan(lefts[i - 1]), reason: row);
      }
    }
    final actions = [
      for (final key in ['space', 'backspace', 'clear', 'keyboard'])
        leftOf(key),
    ];
    expect(actions.first, grid.left, reason: 'Space on the left');
    for (var i = 1; i < actions.length; i++) {
      expect(actions[i], greaterThan(actions[i - 1]), reason: 'action row');
    }
    final submit = tester.getRect(findStop('$_grid.submit'));
    expect([submit.left, submit.right], [grid.left, grid.right]);

    // A search: card 1 at 400 dp from the right, and the clip 380 dp from
    // it, on the keyboard column's side.
    await _searchFor(tester, 'dune');
    rig.answer(entry);
    await tester.pump();
    await tester.pump();
    expect(tester.getRect(findStop(_card(entry, 0))).right, _width - 400);
    expect(_clipOnScreen(tester).right, _width - 380);
    expect(tester.takeException(), isNull);
  }, variant: _rtlTvs);

  testWidgets('a rail scrolled along is clipped 16 dp past the keyboard column '
      'and never draws under a key', (tester) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
    );
    await _searchFor(tester, 'dune');
    rig.answer(template);
    await tester.pump();
    await tester.pump();

    // The rail scrolled along: its cards slide toward the page's start,
    // under the keyboard column.
    _railOf(tester, template).jumpTo(300);
    await tester.pump();
    final grid = tester.getRect(find.byType(NfLetterGrid));
    final clip = _clipOnScreen(tester);
    expect(rig.startOf(clip), 380, reason: "the clip's edge");
    expect(
      rig.startOf(clip) - rig.endOf(grid),
      16,
      reason: '16 dp past the keyboard column',
    );
    final cards = [
      for (var index = 0; index < 10; index++)
        if (findStop(_card(template, index)).evaluate().isNotEmpty)
          (
            _card(template, index),
            tester.getRect(findStop(_card(template, index))),
          ),
    ];
    final under = [
      for (final (stop, rect) in cards)
        if (rect.overlaps(grid)) (stop, rect),
    ];
    expect(under, isNotEmpty, reason: 'cards slide under the keys');
    for (final (stop, rect) in under) {
      expect(
        rig.startOf(rect),
        lessThan(rig.startOf(clip)),
        reason: '$stop: its part over the keys is outside the clip',
      );
    }

    // A focused key's ×1.1 growth ends short of the clip, Search's too, which
    // is as wide as the grid.
    for (final row in [...NfLetterGrid.letterRows.map((r) => r[5]), 'submit']) {
      final key = tester.getRect(findStop('$_grid.$row'));
      expect(
        rig.endOf(key) + key.width * 0.05,
        lessThan(rig.startOf(clip)),
        reason: '$row grown',
      );
    }

    // Where a card lies under a key, a hit is the key's, never the card's.
    var hits = 0;
    for (final (stop, rect) in under) {
      for (final letters in NfLetterGrid.letterRows) {
        for (final letter in letters.split('')) {
          final key = tester.getRect(findStop('$_grid.$letter'));
          if (!key.overlaps(rect)) continue;
          final point = key.intersect(rect).center;
          final path = [
            for (final entry in tester.hitTestOnBinding(point).path)
              entry.target,
          ];
          expect(
            path,
            contains(tester.renderObject(findStop('$_grid.$letter'))),
            reason: '$letter over $stop',
          );
          expect(
            path,
            isNot(contains(tester.renderObject(findStop(stop)))),
            reason: '$stop under $letter',
          );
          hits++;
        }
      }
    }
    expect(hits, greaterThan(0), reason: 'a card lies under a key');
    expect(tester.takeException(), isNull);
  }, variant: _tvs);

  testWidgets("the results column's clip is a ClipRect of Clip.hardEdge, and "
      'no saveLayer', (tester) async {
    final tv = _tvs.currentValue!;
    final entries = _entries(3);
    final rig = await _start(
      tester,
      providers: entries,
      facts: tv.facts,
      direction: tv.direction,
    );
    await _searchFor(tester, 'dune');
    for (final entry in entries) {
      rig.answer(entry);
    }
    await tester.pump();
    await tester.pump();
    _railOf(tester, entries.first).jumpTo(300);
    await tester.pump();

    expect(_resultsClip, findsOneWidget);
    final clip = tester.widget<ClipRect>(_resultsClip);
    expect(clip.clipBehavior, Clip.hardEdge);
    expect(clip.clipper, isNotNull, reason: 'a directional clipper');
    // The layers under the clip's own (Ruling 3T-41; Task 3T-6's review,
    // Minor 2): a layer that blends or filters what the column draws costs
    // what a saveLayer does, on the compositor, where the canvas's count
    // never sees it; and every clip under it is hard-edged. Read before the
    // canvas's count below, whose recording paint lets the layer go.
    final layer = tester.renderObject<RenderClipRect>(_resultsClip).debugLayer;
    expect(layer, isA<ClipRectLayer>(), reason: "the clip's own layer");
    final layers = _layersUnder(layer!).toList();
    expect(
      [
        for (final layer in layers)
          if (layer is OpacityLayer ||
              layer is ColorFilterLayer ||
              layer is ShaderMaskLayer ||
              layer is BackdropFilterLayer)
            layer.runtimeType,
      ],
      isEmpty,
      reason: 'no layer under the clip blends or filters',
    );
    expect(
      [
        for (final layer in layers)
          if (layer
              case ClipRectLayer(:final clipBehavior) ||
                  ClipRRectLayer(:final clipBehavior) ||
                  ClipPathLayer(:final clipBehavior))
            clipBehavior,
      ],
      allOf(isNotEmpty, everyElement(Clip.hardEdge)),
      reason: 'every clip layer under it hard-edged',
    );
    expect(_resultsClip, paintsExactlyCountTimes(#saveLayer, 0));
    expect(find.byType(SearchU3), paintsExactlyCountTimes(#saveLayer, 0));
  }, variant: _tvs);

  testWidgets('a key on the grid writes the field, tells setText once, and '
      "rebuilds neither the screen's frame nor the results", (tester) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    // A recent that every text typed here matches, so each edit's first key
    // starts the grid's typing (Ruling 3T-9). On a TV the screen's frame reads
    // `typing`, latched for each edit, and never whether the panel holds a
    // row, so it builds only as an edit starts and as it ends: Ruling 3T-9's
    // latch settles it before a query and after one (Ruling 3T-41). Each key
    // measured here goes on with an edit the key before it began.
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      recents: ['dunes'],
    );

    // Before a query: d begins the edit, u goes on with it.
    await _key(tester, 'd');
    await _focus(tester, '$_grid.u');
    rig.told.texts.clear();
    var builds = await _builds(() => press(tester, 'O'));
    expect(
      _editable(tester).controller.value,
      const TextEditingValue(
        text: 'du',
        selection: TextSelection.collapsed(offset: 2),
      ),
    );
    expect(rig.told.texts, ['du']);
    expect(builds[SearchScreen], 0, reason: "idle: the screen's frame");
    expect(builds[SearchU3], 0, reason: 'idle: U3');

    // With results: s begins the edit, Space goes on with it.
    await _type(tester, 'ne');
    await _key(tester, 'submit');
    rig.answer(template);
    await tester.pumpAndSettle();
    expect(find.byType(SearchSectionView), findsOneWidget);
    await _key(tester, 's');
    await _focus(tester, '$_grid.space');
    rig.told.texts.clear();
    builds = await _builds(() => press(tester, 'O'));
    expect(
      _editable(tester).controller.value,
      const TextEditingValue(
        text: 'dunes ',
        selection: TextSelection.collapsed(offset: 6),
      ),
    );
    expect(rig.told.texts, ['dunes ']);
    expect(builds, {
      SearchScreen: 0,
      SearchU3: 0,
      SearchResultsView: 0,
      SearchSectionView: 0,
    }, reason: 'with results');
  }, variant: _tvs);

  testWidgets(
    "Search on the grid submits the trimmed text through the screen's "
    'submit, writing one history row; a blank text, Space alone included, '
    'searches nothing',
    (tester) async {
      final tv = _tvs.currentValue!;
      final template = skyEntry('com.template', name: 'Template');
      final rig = await _start(
        tester,
        providers: [template],
        facts: tv.facts,
        direction: tv.direction,
      );

      await _type(tester, ' du ');
      expect(_editable(tester).controller.text, ' du ');
      await _key(tester, 'submit');
      expect(rig.told.submits, ['du'], reason: 'trimmed by the screen');
      expect(rig.log.added, ['du'], reason: 'one history row');
      expect([for (final search in rig.sources.searches) search.query], ['du']);
      final screen = tester.element(find.byType(SearchScreen));
      expect(
        PageStorage.maybeOf(screen)
            ?.readState(screen, identifier: 'search-query'),
        'du',
        reason: 'kept as the committed query',
      );

      // Cleared, then Search: nothing.
      await _key(tester, 'clear');
      expect(_editable(tester).controller.text, isEmpty);
      await _key(tester, 'submit');
      // Space alone, then Search: nothing.
      await _key(tester, 'space');
      expect(_editable(tester).controller.text, ' ');
      await _key(tester, 'submit');
      await tester.pumpAndSettle();
      expect(rig.told.submits, ['du']);
      expect(rig.log.added, ['du']);
      expect(rig.sources.searches, hasLength(1));
    },
    variant: _tvs,
  );

  testWidgets('a submit from the grid while a search runs cancels it and runs '
      'the new one', (tester) async {
    final tv = _tvs.currentValue!;
    final entries = _entries(2);
    final rig = await _start(
      tester,
      providers: entries,
      facts: tv.facts,
      direction: tv.direction,
    );

    await _searchFor(tester, 'du');
    final first = [...rig.sources.searches];
    expect([for (final search in first) search.query], ['du', 'du']);
    expect(first.any((search) => search.scope.isCancelled), isFalse);

    await _key(tester, 'n');
    await _key(tester, 'submit');
    expect(
      [for (final search in first) search.scope.isCancelled],
      [true, true],
      reason: "the running search's calls are cancelled",
    );
    final next = rig.sources.searches.skip(first.length).toList();
    expect([for (final search in next) search.query], ['dun', 'dun']);
    expect(next.any((search) => search.scope.isCancelled), isFalse);
    expect(rig.told.submits, ['du', 'dun']);
    expect(rig.log.added, ['du', 'dun']);
  }, variant: _tvs);

  testWidgets("after a pick or a fill, the grid's keys go on from the field's "
      'text', (tester) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');

    // A fill: a suggestion's arrow writes its title into the field.
    final tmdb = KeyedTmdb();
    final filling = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      tmdb: tmdb,
    );
    tmdb.titles(const ['Dune', 'Dune Messiah']);
    await _type(tester, 'du');
    await _settleSuggestions(tester);
    await tester.tap(findStop('search-panel.suggestion.0.fill'));
    await tester.pumpAndSettle();
    expect(_editable(tester).controller.text, 'Dune');
    await _key(tester, 's');
    expect(
      _editable(tester).controller.value,
      const TextEditingValue(
        text: 'Dunes',
        selection: TextSelection.collapsed(offset: 5),
      ),
      reason: 'after a fill',
    );
    expect(filling.told.texts.last, 'Dunes');

    // A pick: a recent runs and writes the field.
    final picking = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      recents: const ['arrival'],
    );
    await tester.tap(findStop('search-panel.recent.0'));
    await tester.pumpAndSettle();
    expect(_editable(tester).controller.text, 'arrival');
    expect(picking.told.submits, ['arrival']);
    await _key(tester, '2');
    expect(
      _editable(tester).controller.value,
      const TextEditingValue(
        text: 'arrival2',
        selection: TextSelection.collapsed(offset: 8),
      ),
      reason: 'after a pick',
    );
    expect(picking.told.texts.last, 'arrival2');
  }, variant: _tvs);

  testWidgets("typed text then the Keyboard key's answer: the answer replaces "
      "the text, as the field's own confirm does", (tester) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
    );

    await _type(tester, 'du');
    await _key(tester, 'keyboard');
    await _answerEntry(tester, 'dune');
    expect(_editable(tester).controller.text, 'dune', reason: 'the Keyboard');
    expect(rig.told.submits, ['dune']);

    // The field's own confirm, from text typed on the grid since.
    await _key(tester, 'x');
    expect(_editable(tester).controller.text, 'dunex');
    await _focus(tester, 'search-field');
    await press(tester, 'O');
    await _answerEntry(tester, 'arrival');
    await tester.pumpAndSettle();
    expect(_editable(tester).controller.text, 'arrival', reason: 'the field');
    expect(rig.told.submits, ['dune', 'arrival']);
  }, variant: _tvs);

  testWidgets("the Keyboard key asks the field's entry with its text, the "
      'search hint and the search action; its answer is written, told and '
      'submitted, and focus comes back to the Keyboard key', (tester) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
    );

    await _type(tester, 'du');
    rig.told.texts.clear();
    await _key(tester, 'keyboard');
    // The system keyboard's panel: the app's entry, with no scope under lib/.
    expectFocus('ime.field');
    final asked = tester.widget<NfTextField>(_entryField);
    expect(asked.controller.text, 'du', reason: "the field's text");
    expect(asked.hint, rig.l10n.searchHint, reason: 'the search hint');
    expect(asked.textInputAction, TextInputAction.search);

    await _answerEntry(tester, 'dune');
    expect(
      _editable(tester).controller.value,
      const TextEditingValue(
        text: 'dune',
        selection: TextSelection.collapsed(offset: 4),
      ),
      reason: 'written, the caret at its end',
    );
    expect(rig.told.texts, ['dune'], reason: 'told');
    expect(rig.told.submits, ['dune'], reason: 'submitted');
    expect(rig.log.added, ['dune'], reason: 'one history row');
    expect([for (final search in rig.sources.searches) search.query], ['dune']);
    expectFocus('$_grid.keyboard');
    // The search's own frames move it nowhere.
    rig.answer(template);
    await tester.pumpAndSettle();
    expectFocus('$_grid.keyboard');
  }, variant: _tvs);

  testWidgets('OK twice on the Keyboard key in the frame its entry opens asks '
      'the entry once: one entry, one submit and one history row', (
    tester,
  ) async {
    // Task 3T-6's review, Minor 3 (Ruling 3T-41): the screen's `_asking`, as
    // the field's own guards its entry (`NfTextField`). A second OK that
    // reaches the key before its entry's panel is built asks nothing.
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
    );

    await _type(tester, 'du');
    await _focus(tester, '$_grid.keyboard');
    // OK as `press` sends it, twice, with no frame between.
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey.select,
        platform: 'android',
        physicalKey: PhysicalKeyboardKey.enter,
      );
    }
    await tester.pumpAndSettle();
    expect(_entryField, findsOneWidget, reason: 'one entry');
    await _answerEntry(tester, 'dune');
    await tester.pumpAndSettle();
    expect(_entryField, findsNothing, reason: 'no other entry asks');
    expect(rig.told.submits, ['dune'], reason: 'one submit');
    expect(rig.log.added, ['dune'], reason: 'one history row');
    expectFocus('$_grid.keyboard');
  }, variant: _tvs);

  testWidgets('typing on the grid opens no text input connection', (
    tester,
  ) async {
    final tv = _tvs.currentValue!;
    await _start(
      tester,
      providers: [skyEntry('com.template', name: 'Template')],
      facts: tv.facts,
      direction: tv.direction,
    );
    final input = tester.testTextInput;
    expectFocus('search-field');
    expect(input.hasAnyClients, isFalse, reason: 'none on the field at rest');

    input.log.clear();
    await _type(tester, 'dune 2');
    await _key(tester, 'backspace');
    await tester.pumpAndSettle();
    expect(_editable(tester).controller.text, 'dune ');
    expect([for (final call in input.log) call.method], isEmpty);
    expect(input.hasAnyClients, isFalse);
    expect(input.isVisible, isFalse);
  }, variant: _tvs);

  testWidgets('the grid and the field draw nothing at rest', (tester) async {
    final tv = _tvs.currentValue!;
    await _start(
      tester,
      providers: [skyEntry('com.template', name: 'Template')],
      facts: tv.facts,
      direction: tv.direction,
    );

    Future<void> expectRest(String why) async {
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 10),
      );
      await tester.binding.delayed(const Duration(seconds: 5));
      expect(
        [tester.binding.hasScheduledFrame, tester.takeException()],
        [false, null],
        reason: '$why: [scheduled, exception]',
      );
    }

    expectFocus('search-field');
    await expectRest('the field focused, empty');
    await _focus(tester, '$_grid.a');
    await expectRest('on a');
    await press(tester, 'O');
    await expectRest('after a key');
    await _focus(tester, '$_grid.submit');
    await expectRest('on Search');
    await _focus(tester, 'search-field');
    await expectRest('the field focused, with text');
  }, variant: _tvs);

  testWidgets("the band, the grid and the caption's line keep their size from "
      'the first build, the caption shown or hidden', (tester) async {
    // Amended by Ruling 3T-10 (Task 3T-8b): the caption "Back clears the
    // search" now shows while Back would clear, so it shows in some frames
    // and hides in others, where 3T-6 kept it hidden in every frame. Its
    // line keeps its size either way.
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    // Each frame's sizes, from the first that builds U3, and whether the
    // caption showed in it.
    final seen = <(Size, Size, Size)>{};
    var frames = 0;
    var captions = 0;
    var watching = true;
    addTearDown(() => watching = false);
    void watch(Duration _) {
      if (!watching) return;
      if (find.byType(SearchU3).evaluate().isNotEmpty) {
        frames++;
        seen.add((
          tester.getSize(find.byType(SearchQueryBar)),
          tester.getSize(find.byType(NfLetterGrid)),
          tester.getSize(_captionLine(tester)),
        ));
        final l10n = AppLocalizations.of(
          tester.element(find.byType(SearchScreen)),
        )!;
        if (find.text(l10n.searchBackClears).evaluate().isNotEmpty) {
          captions++;
        }
      }
      SchedulerBinding.instance.addPostFrameCallback(watch);
    }

    SchedulerBinding.instance.addPostFrameCallback(watch);
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
    );
    expect(frames, greaterThan(0), reason: 'seen from the first build');
    final caption = find.text(rig.l10n.searchBackClears);
    expect(caption, findsNothing, reason: 'nothing to undo at rest');

    // Typed, searching, answered, the Keyboard key's panel and its answer;
    // then Clear, the query still held.
    await _type(tester, 'du');
    await _key(tester, 'submit');
    rig.answer(template);
    await tester.pumpAndSettle();
    await _key(tester, 'keyboard');
    await _answerEntry(tester, 'dune');
    rig.answer(template);
    await tester.pumpAndSettle();
    await _key(tester, 'clear');
    await tester.pumpAndSettle();

    expect(seen, {
      (
        const Size(_width - 40 - 2 * 48, 44),
        const Size(276, 372),
        const Size(276, 14),
      ),
    }, reason: 'one size in every frame: the band, the grid, the line');
    expect(captions, greaterThan(0), reason: 'shown in some frames');
    expect(captions, lessThan(frames), reason: 'hidden in others');
    expect(caption, findsOneWidget, reason: 'the query held, on Clear');
    // The line 12 dp under the grid, at the keyboard column's start.
    final grid = tester.getRect(find.byType(NfLetterGrid));
    final line = tester.getRect(_captionLine(tester));
    expect(line.top, grid.bottom + 12);
    expect(rig.startOf(line), rig.startOf(grid));
  }, variant: _tvs);

  testWidgets('on TV-low the results column builds nothing past its view, a '
      'tall check section included', (tester) async {
    final tv = _tvLow.currentValue!;
    // Twelve sections with titles: those in the column's view alone are
    // built, at rest and with the list scrolled.
    final entries = _entries(12);
    final rig = await _start(
      tester,
      providers: entries,
      facts: tv.facts,
      direction: tv.direction,
    );
    await _searchFor(tester, 'dune');
    for (final entry in entries) {
      rig.answer(entry);
    }
    await tester.pump();
    await tester.pump();
    final atRest = _built(tester);
    expect(atRest, isNotEmpty);
    expect(atRest.length, lessThan(entries.length));
    expect(atRest, _inView(tester), reason: 'at rest: none past the view');
    final position = _position(tester);
    position.jumpTo(position.maxScrollExtent / 2);
    await tester.pump();
    expect(_built(tester), _inView(tester), reason: 'scrolled');
    position.jumpTo(0);
    await tester.pump();
    expect(_built(tester), atRest, reason: 'back at the top');

    // A tall check section, twelve sites' rows open: the sections under it
    // are built only as far as they lie in the view.
    final checks = FakeSearchHostChecks();
    final answered = _entries(4);
    final needing = _entries(12, prefix: 'c');
    for (final (index, entry) in needing.indexed) {
      checks.put(hostCheckOf(_host(index), [entry]));
    }
    final checking = await _start(
      tester,
      providers: [...answered, ...needing],
      facts: tv.facts,
      direction: tv.direction,
      checks: checks,
    );
    await submitCheckQuery(tester);
    for (final entry in answered) {
      checking.answer(entry);
    }
    for (final (index, entry) in needing.indexed) {
      checking.sources
          .searchOf(entry)
          .fail(ExtensionNeedsPerson(entry.plugin, _host(index)));
    }
    await tester.pump();
    await tester.pump();
    final closed = tester.getSize(findCheckSection()).height;
    expect(_built(tester), _inView(tester), reason: 'closed');
    checking.container
        .read(searchScreenControllerProvider.notifier)
        .setChecksOpen(open: true);
    await tester.pump();
    await tester.pump();
    expect(
      tester.getSize(findCheckSection()).height,
      greaterThan(3 * closed),
      reason: 'open',
    );
    expect(_built(tester), _inView(tester), reason: 'nothing past the view');
  }, variant: _tvLow);

  // The panel on a TV (Task 3T-8a; Rulings 3T-9, 3T-13(a) and 3T-41).

  testWidgets("on a TV the panel shows in the results column once the grid's "
      "typing holds a text that isn't the query and the panel holds a row, "
      'focus in the keyboard column or the band; the results stay built '
      'offstage, ticking nothing and taking no focus', (tester) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      recents: ['dune messiah'],
      tmdb: _suggesting(),
    );
    await _searchFor(tester, 'dune');
    rig.answer(template);
    await tester.pumpAndSettle();
    await _settleSuggestions(tester);
    expect(_panel, findsNothing);
    expect(_results(), findsOneWidget);
    final column = _clipOnScreen(tester);

    // Space: the panel holds rows, but the text, trimmed, is the query.
    await _key(tester, 'space');
    expect(_heldRows(tester), isNotEmpty);
    expect(_panel, findsNothing, reason: 'the query, trimmed');
    // Backspace back to the query, then once more: "dun", which two recents
    // match, typed with focus on the grid.
    await _key(tester, 'backspace');
    expect(_panel, findsNothing, reason: 'the query');
    await _key(tester, 'backspace');
    expect(_editable(tester).controller.text, 'dun');
    expectFocus('$_grid.backspace');
    expect(_panel, findsOneWidget);
    expect(_panelRows(tester), ['dune', 'dune messiah']);
    expect(_panelRows(tester), _heldRows(tester));
    // In the results column, in the results' place, outside their group.
    final panel = tester.getRect(_panel);
    expect(rig.startOf(panel), greaterThanOrEqualTo(rig.startOf(column)));
    expect(rig.endOf(panel), lessThanOrEqualTo(_width));
    expect(
      find.descendant(of: _columnGroup, matching: _panel),
      findsNothing,
      reason: 'outside search-column (Ruling 3T-8)',
    );
    // The results, built offstage: no ticker runs under them, and none of
    // their stops can take focus.
    expect(_results(), findsNothing);
    expect(_results(skipOffstage: false), findsOneWidget);
    final section = tester.element(
      find.byType(SearchSectionView, skipOffstage: false),
    );
    expect(TickerMode.getValuesNotifier(section).value.enabled, isFalse);
    final card = stopNode(_card(template, 0));
    expect(card, isNotNull);
    expect(card!.canRequestFocus, isFalse);
    // The query's text again: the results show, and take focus again.
    await _key(tester, 'e');
    expect(_panel, findsNothing);
    expect(_results(), findsOneWidget);
    expect(TickerMode.getValuesNotifier(section).value.enabled, isTrue);
    expect(stopNode(_card(template, 0))!.canRequestFocus, isTrue);

    // The band: a key whose text no recent matches leaves the panel empty, so
    // it doesn't show; the suggestions come with focus on a pill, and it
    // shows.
    await _key(tester, 'r');
    expect(_heldRows(tester), isEmpty);
    expect(_panel, findsNothing, reason: 'no row');
    await _focusNow(tester, 'search-provider');
    await _settleSuggestions(tester);
    await tester.pumpAndSettle();
    expectFocus('search-provider');
    expect(_panel, findsOneWidget);
    expect(_panelRows(tester), ['Dune Express']);
    expect(_results(), findsNothing);
  }, variant: _tvs);

  testWidgets('suggestions arriving after End into the results leave focus on '
      'its card and the results shown', (tester) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      tmdb: _suggesting(),
    );
    await _searchFor(tester, 'dune');
    rig.answer(template);
    await tester.pumpAndSettle();
    await _settleSuggestions(tester);

    // The end-most key of its row, whose text no recent matches: no row yet.
    await _key(tester, rig.endKey);
    expect(_heldRows(tester), isEmpty);
    expect(_panel, findsNothing);
    // End into the results before the suggestions come.
    await press(tester, rig.end);
    expectFocus(_card(template, 0));
    // They come with focus on the card: they wait.
    await _settleSuggestions(tester);
    await tester.pumpAndSettle();
    expect(_heldRows(tester), ['Dune Express']);
    expectFocus(_card(template, 0));
    expect(_panel, findsNothing);
    expect(_results(), findsOneWidget);

    // Focus back in the keyboard column, at the card's height: they show.
    await press(tester, rig.start);
    await tester.pumpAndSettle();
    expect(focusedStopId(), startsWith('$_grid.'));
    expect(_panel, findsOneWidget);
    expect(_panelRows(tester), ['Dune Express']);
    expect(_results(), findsNothing);
  }, variant: _tvs);

  testWidgets('typing five keys that match no recent flips typing once', (
    tester,
  ) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    // A recent that nothing typed here matches: only the suggestions fill the
    // panel, and each key empties it until its own come (Ruling 3T-9).
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      recents: ['arrival'],
      tmdb: _suggesting(),
    );

    // Before a query: d asks no suggestion, du's start the edit, and n, e and
    // s go on with it.
    var builds = await _typeEach(tester, 'dunes');
    expect(builds[SearchScreen], 1, reason: 'before a query: the frame');
    expect(builds[SearchU3], 1, reason: 'before a query: U3');
    expect(_panel, findsOneWidget);

    // After one: r's suggestions start the edit, and i, v, e and r go on.
    await _key(tester, 'submit');
    rig.answer(template);
    await tester.pumpAndSettle();
    await _settleSuggestions(tester);
    expect(_panel, findsNothing);
    builds = await _typeEach(tester, 'river');
    expect(builds, {
      SearchScreen: 1,
      SearchU3: 1,
      SearchResultsView: 0,
      SearchSectionView: 0,
    }, reason: 'after a query');
    expect(_panel, findsOneWidget);
  }, variant: _tvs);

  testWidgets('before a query, with a keyed TMDB and no recent that matches, '
      'typing five keys flips typing once and never shows the idle message '
      'between them', (tester) async {
    // Ruling 3T-41 (3T-6's review): with suggestions shown for "du", each key
    // empties them at once (`setText`), and 3G's idle body would show its
    // message until the next came. While the grid's typing holds, the panel
    // stays the idle body instead, empty meanwhile.
    final tv = _tvs.currentValue!;
    final rig = await _start(
      tester,
      providers: [skyEntry('com.template', name: 'Template')],
      facts: tv.facts,
      direction: tv.direction,
      tmdb: _suggesting(),
    );
    final drawn = _Drawn(tester, rig.l10n.searchIdleTitle);
    final builds = await _typeEach(tester, 'dunes');
    drawn.stop();
    expect(builds[SearchScreen], 1, reason: "the frame: typing's one flip");
    // At rest, and as d's text matches nothing and asks no suggestion, the
    // idle body is 3G's message until du's suggestions start the edit; from
    // them on, every frame draws the panel, and none the message.
    final first = drawn.frames.indexWhere((frame) => frame.panel);
    expect(first, isNonNegative, reason: 'the panel shows');
    expect(
      drawn.frames.take(first).every((frame) => frame.idle),
      isTrue,
      reason: 'before the edit: ${drawn.frames.take(first)}',
    );
    final edit = drawn.frames.skip(first);
    expect(
      edit.every((frame) => frame.panel && !frame.idle),
      isTrue,
      reason: 'the edit: $edit',
    );
    expect(_editable(tester).controller.text, 'dunes');
    expect(_panelRows(tester), ['Dune Express']);
  }, variant: _tvs);

  testWidgets('once shown, the panel stays for the edit while the next '
      'suggestions come, with the rows the controller holds, none if none', (
    tester,
  ) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      recents: ['dunes of mars'],
      tmdb: _suggesting(),
    );
    final idle = rig.l10n.searchIdleTitle;

    // Before a query, the panel the idle body.
    await _key(tester, 'd');
    await _key(tester, 'u');
    expect(_panelRows(tester), ['dunes of mars'], reason: 'the recent, now');
    await _settleSuggestions(tester);
    expect(_panelRows(tester), ['dunes of mars', 'Dune Express']);
    await _key(tester, 'x');
    expect(_heldRows(tester), isEmpty);
    expect(_panel, findsOneWidget, reason: 'idle: it stays');
    expect(_panelRows(tester), isEmpty);
    expect(find.text(idle), findsNothing);
    await _settleSuggestions(tester);
    expect(_panelRows(tester), ['Dune Express']);

    // After a query, over the results.
    await _key(tester, 'clear');
    await _searchFor(tester, 'dune');
    rig.answer(template);
    await tester.pumpAndSettle();
    await _settleSuggestions(tester);
    expect(_panel, findsNothing);
    await _key(tester, 's');
    expect(_panel, findsOneWidget);
    expect(_panelRows(tester), ['dunes of mars'], reason: 'the recent, now');
    await _settleSuggestions(tester);
    expect(_panelRows(tester), ['dunes of mars', 'Dune Express']);
    expect(_panelRows(tester), _heldRows(tester));
    await _key(tester, 'x');
    expect(_heldRows(tester), isEmpty);
    expect(_panel, findsOneWidget, reason: 'over the results: it stays');
    expect(_panelRows(tester), isEmpty);
    expect(_results(), findsNothing);
    await _settleSuggestions(tester);
    expect(_panelRows(tester), ['Dune Express']);
    expect(_panelRows(tester), _heldRows(tester));
  }, variant: _tvs);

  testWidgets('the results show again as they were, at their place, once the '
      'text is the query again: a submit, a pick, or Backspace back to it', (
    tester,
  ) async {
    final tv = _tvs.currentValue!;
    final entries = _entries(4);
    final rig = await _start(
      tester,
      providers: entries,
      facts: tv.facts,
      direction: tv.direction,
      recents: ['dune messiah'],
    );
    await _searchFor(tester, 'dune');
    for (final entry in entries) {
      rig.answer(entry);
    }
    await tester.pumpAndSettle();
    // The list and the first section's rail moved along.
    _position(tester).jumpTo(120);
    _railOf(tester, entries[0]).jumpTo(150);
    await tester.pumpAndSettle();
    final list = _position(tester).pixels;
    final rail = _railOf(tester, entries[0]).pixels;
    expect(list, 120);
    expect(rail, 150);

    // Backspace back to it: as they were, built not again.
    final builds = await _builds(() async {
      await _key(tester, 'backspace');
      expect(_panel, findsOneWidget, reason: '"dun"');
      expect(_results(), findsNothing);
      await _key(tester, 'e');
      await tester.pumpAndSettle();
    });
    expect(_editable(tester).controller.text, 'dune');
    expect(_panel, findsNothing);
    expect(_results(), findsOneWidget);
    expect(_position(tester).pixels, list);
    expect(_railOf(tester, entries[0]).pixels, rail);
    expect(builds[SearchResultsView], 0);
    expect(builds[SearchSectionView], 0);

    // A submit: the new query's results show, focus on the Search key.
    await _key(tester, 'backspace');
    expect(_panel, findsOneWidget, reason: '"dun"');
    await _key(tester, 'submit');
    for (final entry in entries) {
      rig.answer(entry);
    }
    await tester.pumpAndSettle();
    expect(_state(tester).query, 'dun');
    expect(_panel, findsNothing);
    expect(_results(), findsOneWidget);
    expectFocus('$_grid.submit');

    // A pick: the picked query's results show, focus on the field.
    await _key(tester, 'backspace');
    expect(_panel, findsOneWidget, reason: '"du"');
    expect(_panelRows(tester), ['dun', 'dune', 'dune messiah']);
    await _focus(tester, 'search-panel.recent.2');
    await press(tester, 'O');
    for (final entry in entries) {
      rig.answer(entry);
    }
    await tester.pumpAndSettle();
    expect(_state(tester).query, 'dune messiah');
    expect(_editable(tester).controller.text, 'dune messiah');
    expect(_panel, findsNothing);
    expect(_results(), findsOneWidget);
    expectFocus('search-field');
  }, variant: _tvs);

  testWidgets('a pick, a submit or a restore never puts the panel over '
      'results, and focus alone never does', (tester) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      recents: ['dune messiah', 'dunkirk'],
    );
    await _searchFor(tester, 'dune');
    rig.answer(template);
    await tester.pumpAndSettle();
    final idle = rig.l10n.searchIdleTitle;

    // Focus alone, the text the query: on the field, its ×, a pill, keys
    // and a card, the panel holding rows.
    expect(_heldRows(tester), isNotEmpty);
    var drawn = _Drawn(tester, idle);
    final builds = await _builds(() async {
      for (final stop in [
        'search-field',
        'search-field.clear',
        'search-provider',
        '$_grid.a',
        '$_grid.backspace',
        _card(template, 0),
        '$_grid.submit',
      ]) {
        await _focus(tester, stop);
      }
    });
    drawn.stop();
    expect(drawn.withPanel, isEmpty, reason: 'focus alone');
    expect(builds[SearchScreen], 0, reason: 'focus alone');

    // A submit: the Keyboard key's answer, a text two recents match, written
    // into the field and submitted once focus is back on the key.
    drawn = _Drawn(tester, idle);
    await _key(tester, 'keyboard');
    await _answerEntry(tester, 'dunkirk');
    await tester.pumpAndSettle();
    drawn.stop();
    expect(_state(tester).query, 'dunkirk');
    expectFocus('$_grid.keyboard');
    expect(drawn.withPanel, isEmpty, reason: "the Keyboard key's submit");
    rig.answer(template);
    await tester.pumpAndSettle();

    // A submit from the grid, and a pick, each ending an edit: from the
    // submit, and from the pick, no frame draws the panel. Focus goes to
    // each first, while the edit still shows it.
    await _key(tester, 'backspace');
    expect(_panel, findsOneWidget, reason: '"dunkir"');
    await _focus(tester, '$_grid.submit');
    drawn = _Drawn(tester, idle);
    await press(tester, 'O');
    rig.answer(template);
    await tester.pumpAndSettle();
    drawn.stop();
    expect(_state(tester).query, 'dunkir');
    expect(drawn.withPanel, isEmpty, reason: "the grid's submit");
    await _key(tester, 'backspace');
    expect(_panel, findsOneWidget, reason: '"dunki"');
    await _focus(tester, 'search-panel.recent.1');
    drawn = _Drawn(tester, idle);
    await press(tester, 'O');
    rig.answer(template);
    await tester.pumpAndSettle();
    drawn.stop();
    expect(_state(tester).query, 'dunkirk');
    expect(drawn.withPanel, isEmpty, reason: 'a pick');

    // A restore: a switch of tabs and back.
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SearchScreen)),
      listen: false,
    );
    drawn = _Drawn(tester, idle);
    container.read(appNavigatorProvider).goTab(AppDestination.home);
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsNothing);
    container.read(appNavigatorProvider).goTab(AppDestination.search);
    await tester.pumpAndSettle();
    drawn.stop();
    expect(_editable(tester).controller.text, 'dunkirk');
    expect(_results(), findsOneWidget);
    expect(drawn.withPanel, isEmpty, reason: 'a restore');
  }, variant: _tvs);

  testWidgets("a key rebuilds the screen's frame only as an edit starts and "
      'as it ends', (tester) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    // No suggestions: a recent alone fills the panel, so x empties it.
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      recents: ['dunes'],
    );

    // The frame's builds for each key, and nothing of the results' built.
    Future<List<int>> frames(List<String> keys) async => [
      for (final key in keys)
        await () async {
          await _focus(tester, '$_grid.$key');
          final builds = await _builds(() => press(tester, 'O'));
          expect(builds[SearchResultsView], 0, reason: key);
          expect(builds[SearchSectionView], 0, reason: key);
          expect(builds[SearchU3], builds[SearchScreen], reason: key);
          return builds[SearchScreen]!;
        }(),
    ];

    // Before a query: d starts the edit; u, x, which empties the panel, and
    // Backspace go on; Clear ends it, its blank text the query again.
    expect(await frames(['d', 'u', 'x', 'backspace', 'clear']), [
      1,
      0,
      0,
      0,
      1,
    ], reason: 'before a query');
    // After one: s starts the edit; x and Backspace go on; Backspace back to
    // the query ends it.
    await _searchFor(tester, 'dune');
    rig.answer(template);
    await tester.pumpAndSettle();
    expect(await frames(['s', 'x', 'backspace', 'backspace']), [
      1,
      0,
      0,
      1,
    ], reason: 'after a query');
    expect(_panel, findsNothing);
  }, variant: _tvs);

  testWidgets('on a TV a jump builds the screen not at all', (tester) async {
    // Ruling 3T-13(a) (Task 3G-15b's M4): Down from the first section's
    // card over three that run again jumps the list, which lets the card's
    // section go. Flutter lands focus on the scope's stop before it, the
    // field, until the entry lands on the next section's card; the field's
    // gain opens nothing on a TV, so the screen is built not at all.
    final tv = _tvs.currentValue!;
    final entries = _entries(8);
    await _start(
      tester,
      providers: entries,
      facts: tv.facts,
      direction: tv.direction,
      recents: ['du lac'],
      held: true,
    );
    await holdSearch(
      tester,
      heldQuery(landedSections(entries, again: {1, 2, 3}, hits: 10)),
    );
    await _focus(tester, 'search-field');
    await _focus(tester, _card(entries[0], 0));
    final landed = <String?>[];
    void note() => landed.add(focusedStopId());
    FocusManager.instance.addListener(note);
    addTearDown(() => FocusManager.instance.removeListener(note));
    final builds = await _builds(() async {
      await press(tester, 'D');
      await tester.pumpAndSettle();
    });
    FocusManager.instance.removeListener(note);
    expectFocus(_card(entries[4], 0));
    expect(
      _built(tester),
      isNot(contains(entries[0].name)),
      reason: "the card's section went",
    );
    expect(landed, contains('search-field'), reason: 'landed on $landed');
    expect(builds[SearchScreen], 0);
    expect(builds[SearchU3], 0);
    expect(_panel, findsNothing);
  }, variant: _tvs);

  // Plan 3T (Task 3T-8b; Rulings 3T-10, 3T-22 and 3T-43): Back on the mode
  // rung. On a TV, Search's `PopScope` holds Back while there is something to
  // undo, the field's text or a held query, and focus is in Search's content;
  // its ladder closes the panel over held results, else clears the search,
  // and else leaves Back to the shell. Back is sent as a remote's comes, a
  // bare `popRoute`, unless a case names Esc or Android 16's whole order.

  // The ladder, named by the state each starts from.
  testWidgets('with the panel over held results, Back closes the panel: the '
      'field shows the query again and the results come back as they were, at '
      'their place, with no history row written and nothing asked', (
    tester,
  ) async {
    final tv = _tvs.currentValue!;
    final entries = _entries(4);
    final tmdb = _suggesting();
    final rig = await _start(
      tester,
      providers: entries,
      facts: tv.facts,
      direction: tv.direction,
      recents: ['dune messiah'],
      tmdb: tmdb,
    );
    await _searchFor(tester, 'dune');
    for (final entry in entries) {
      rig.answer(entry);
    }
    await tester.pumpAndSettle();
    // The query's suggestions come, as its typing asked them.
    await _settleSuggestions(tester);
    // The list and the first section's rail moved along.
    _position(tester).jumpTo(120);
    _railOf(tester, entries[0]).jumpTo(150);
    await tester.pumpAndSettle();
    final list = _position(tester).pixels;
    final rail = _railOf(tester, entries[0]).pixels;
    final searches = rig.sources.searches.length;
    final added = [...rig.log.added];

    // Backspace: "dun", which the recents match, so the panel lies over the
    // results, and its suggestions come.
    Future<void> over() async {
      await _key(tester, 'backspace');
      await _settleSuggestions(tester);
      expect(_editable(tester).controller.text, 'dun');
      expect(_panel, findsOneWidget);
      expect(_results(), findsNothing);
      expect(_canPop(tester), isFalse);
    }

    // No request of TMDB's once a Back is done, the suggestions' wait let
    // run out: [asked] is what was asked before it.
    Future<void> askedNothing(List<String?> asked, String why) async {
      await _settleSuggestions(tester);
      await tester.pumpAndSettle();
      expect(tmdb.asked, asked, reason: '$why: no request');
    }

    // Each Back runs with TMDB's memo warm, then emptied as a critical
    // warning empties it (Ruling 3A-11). The controller's `endEdit` follows
    // no suggestion, so neither asks TMDB anything (Ruling 3T-45).
    for (final memo in ['a warm memo', 'a cold memo']) {
      if (memo == 'a cold memo') {
        // The app's provider registers the client on the memory bus; this
        // rig's override does not, so the warning's effect is sent directly.
        tmdb.client.onMemoryPressure(MemoryPressureLevel.critical);
      }

      // From the key: the panel closes, and focus stays on the key.
      await over();
      var asked = [...tmdb.asked];
      final texts = rig.told.texts.length;
      final ends = rig.told.ends.length;
      final builds = await _builds(() => _back(tester));
      final field = _editable(tester).controller;
      expect(field.text, 'dune', reason: memo);
      expect(
        field.selection,
        const TextSelection.collapsed(offset: 4),
        reason: memo,
      );
      expect(rig.told.ends.skip(ends), [
        'dune',
      ], reason: '$memo: endEdit is told');
      expect(rig.told.texts.skip(texts), isEmpty, reason: '$memo: no setText');
      expect(_state(tester).panel.text, 'dune', reason: memo);
      expect(_panel, findsNothing, reason: memo);
      expect(_results(), findsOneWidget, reason: memo);
      expect(_position(tester).pixels, list, reason: '$memo: at their place');
      expect(
        _railOf(tester, entries[0]).pixels,
        rail,
        reason: '$memo: at their place',
      );
      expect(builds[SearchResultsView], 0, reason: '$memo: as they were');
      expect(builds[SearchSectionView], 0, reason: '$memo: as they were');
      expectFocus('$_grid.backspace');
      expect(_state(tester).query, 'dune', reason: memo);
      await askedNothing(asked, memo);

      // From a line of the panel: focus goes to the field.
      await over();
      await _focus(tester, 'search-panel.recent.0');
      asked = [...tmdb.asked];
      await _back(tester);
      expect(_editable(tester).controller.text, 'dune', reason: memo);
      expect(_panel, findsNothing, reason: memo);
      expect(_results(), findsOneWidget, reason: memo);
      expectFocus('search-field');
      await askedNothing(asked, '$memo, from a line');
    }

    // Nothing written, nor searched, nor cleared.
    expect(rig.log.added, added, reason: 'no history row');
    expect(rig.log.removed, isEmpty);
    expect(rig.sources.searches, hasLength(searches), reason: 'no search');
    expect(rig.told.clears, 0, reason: 'nothing cleared');
    expect((rig.app.location, rig.app.exits), ('/search', 0));
  }, variant: _tvs);

  testWidgets('with a query held and focus on a card, Back clears the field, '
      "the query and the results, forgets the route's focus memory and puts "
      'focus on the field; the next Back goes to the rail', (tester) async {
    final tv = _tvs.currentValue!;
    final entries = _entries(3);
    final rig = await _start(
      tester,
      providers: entries,
      facts: tv.facts,
      direction: tv.direction,
    );
    await _searchFor(tester, 'dune');
    for (final entry in entries) {
      rig.answer(entry);
    }
    await tester.pumpAndSettle();
    final card = _card(entries[1], 2);
    await _focus(tester, card);
    final (memory, route) = _memoryOf(tester);
    final section = 'search-${entries[1].id}';
    expect(memory.lastStop(route, searchColumnGroup), card);
    expect(memory.lastStop(route, section), card);
    expect(_keptQuery(tester), 'dune');
    expect(_canPop(tester), isFalse);

    await tester.binding.handlePopRoute();
    // Forgotten as Back clears, before a frame builds the cleared view.
    expect(memory.lastStop(route, searchColumnGroup), isNull);
    expect(memory.lastStop(route, section), isNull);
    await tester.pumpAndSettle();
    expect(_editable(tester).controller.text, isEmpty, reason: 'the field');
    expect(_state(tester).query, isEmpty, reason: 'the query');
    expect(_state(tester).sections, isEmpty, reason: 'the results');
    expect(_results(skipOffstage: false), findsNothing);
    expect(_keptQuery(tester), '', reason: "'' kept as the query");
    expect(rig.told.clears, 1);
    expectFocus('search-field');
    expect(_canPop(tester), isTrue, reason: 'nothing more to undo');
    expect((rig.app.location, rig.app.exits), ('/search', 0));

    // The next Back is the shell's: focus to the rail's item.
    await _back(tester);
    expectFocus('rail.search');
    expect((rig.app.location, rig.app.exits), ('/search', 0));
    expect(rig.told.clears, 1);
  }, variant: _tvs);

  testWidgets('with a query held, Back from a key, a pill or the field clears '
      'and leaves focus where it is', (tester) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
    );

    // A query held, its results in.
    Future<void> held() async {
      await _searchFor(tester, 'dune');
      rig.answer(template);
      await tester.pumpAndSettle();
      expect(_state(tester).query, 'dune');
      expect(_results(), findsOneWidget);
    }

    // Back from [stop]: the search cleared, and focus on [after].
    var clears = 0;
    Future<void> backFrom(String stop, {String? after}) async {
      await _focus(tester, stop);
      expect(_canPop(tester), isFalse, reason: stop);
      await _back(tester);
      expect(rig.told.clears, ++clears, reason: stop);
      expect(_editable(tester).controller.text, isEmpty, reason: stop);
      expect(_state(tester).query, isEmpty, reason: stop);
      expect(_results(skipOffstage: false), findsNothing, reason: stop);
      expect(focusedStopId(), after ?? stop, reason: stop);
    }

    for (final stop in [
      '$_grid.k',
      '$_grid.submit',
      'search-provider',
      'search-field',
    ]) {
      await held();
      await backFrom(stop);
    }
    // The provider pill, narrowed: the last scope stays, and the pill with
    // it.
    await held();
    _narrow(tester, template);
    await tester.pumpAndSettle();
    await backFrom('search-provider');
    expect(_state(tester).choice, onlyOf(template));
    // The field's ×, which goes with the text: focus moves to the field.
    await held();
    await backFrom('search-field.clear', after: 'search-field');
  }, variant: _tvs);

  testWidgets('with typed text and no query, Back clears the text', (
    tester,
  ) async {
    final tv = _tvs.currentValue!;
    final rig = await _start(
      tester,
      providers: [skyEntry('com.template', name: 'Template')],
      facts: tv.facts,
      direction: tv.direction,
      recents: ['dune messiah'],
    );
    await _type(tester, 'du');
    expect(_editable(tester).controller.text, 'du');
    expect(_state(tester).query, isEmpty);
    expect(_panelRows(tester), ['dune messiah']);
    expect(_canPop(tester), isFalse);

    await _back(tester);
    expect(_editable(tester).controller.text, isEmpty);
    expect(_state(tester).panel.text, isEmpty);
    expect(rig.told.clears, 1);
    expect(_keptQuery(tester), '');
    expectFocus('$_grid.u');
    // The idle body: the panel with an empty field's recents.
    expect(_panelRows(tester), ['dune messiah']);
    expect(_canPop(tester), isTrue, reason: 'nothing more to undo');
    await _back(tester);
    expectFocus('rail.search');
    expect(rig.told.clears, 1);
  }, variant: _tvs);

  testWidgets('with a query still searching, Back cancels its calls and asks '
      'nothing more', (tester) async {
    final tv = _tvs.currentValue!;
    final entries = _entries(3);
    // One lane: one section asked at a time, the others waiting for it.
    final rig = await _start(
      tester,
      providers: entries,
      facts: tv.facts,
      direction: tv.direction,
      limits: const LaneLimits(js: 1, cloudstream: 1, http: 1),
    );
    await _searchFor(tester, 'dune');
    expect(rig.sources.asked, [entries[0].id]);
    final asked = rig.sources.searchOf(entries[0]);
    expect(_state(tester).phase, SearchPhase.searching);
    expectFocus('$_grid.submit');

    await _back(tester);
    expect(asked.scope.isCancelled, isTrue, reason: 'its call cancelled');
    expect(_state(tester).query, isEmpty);
    expect(rig.told.clears, 1);
    expectFocus('$_grid.submit');
    // Its answer lands on nothing, and those waiting are never asked.
    asked.answer(['dune 0']);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(rig.sources.asked, [entries[0].id], reason: 'nothing more asked');
    expect(_state(tester).sections, isEmpty);
    expect(_results(skipOffstage: false), findsNothing);
    expect(rig.log.added, ['dune'], reason: "the submit's alone");
  }, variant: _tvs);

  testWidgets('after a drop, Back clears, owing no run', (tester) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
    );
    await _searchFor(tester, 'dune');
    rig.answer(template);
    await tester.pumpAndSettle();
    // A critical warning while away drops the results: the return runs the
    // kept query again, once.
    await rig.goTab(AppDestination.home);
    rig.warn();
    await tester.pump();
    await rig.goTab(AppDestination.search);
    expect(rig.sources.searches, hasLength(2), reason: 'run again');
    rig.answer(template);
    await tester.pumpAndSettle();
    expect(_state(tester).query, 'dune');

    await _focus(tester, _card(template, 0));
    await _back(tester);
    expect(rig.told.clears, 1);
    expect(_editable(tester).controller.text, isEmpty);
    expect(_state(tester).query, isEmpty);
    expect(_keptQuery(tester), '');
    expectFocus('search-field');

    // Owing no run: a drop while away again, and the return runs nothing.
    await rig.goTab(AppDestination.home);
    rig.warn();
    await tester.pump();
    await rig.goTab(AppDestination.search);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(rig.sources.searches, hasLength(2), reason: 'nothing run');
    expect(_editable(tester).controller.text, isEmpty);
    expect(_state(tester).query, isEmpty);
    expect(_results(skipOffstage: false), findsNothing);
    expect(rig.log.added, ['dune'], reason: "the submit's alone");
  }, variant: _tvs);

  testWidgets("from the rail Back is the shell's, whatever the query", (
    tester,
  ) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
    );

    // Out to the rail from the grid's start-most key, then Back: the shell's
    // rung, which leaves Search, not the default tab, for Home.
    Future<void> fromTheRail(String why) async {
      await _focus(tester, '$_grid.${rig.startKey}');
      await press(tester, rig.start);
      expectFocus('rail.search');
      expect(_canPop(tester), isTrue, reason: why);
      await _back(tester);
      expect(rig.app.location, '/home', reason: why);
      expect(rig.told.clears, 0, reason: why);
      await rig.goTab(AppDestination.search);
    }

    // Typed text, no query.
    await _type(tester, 'du');
    await fromTheRail('typed text');
    // A query held: it stands, with its results.
    await _searchFor(tester, 'dune');
    rig.answer(template);
    await tester.pumpAndSettle();
    await fromTheRail('a query held');
    expect(_editable(tester).controller.text, 'dune');
    expect(_state(tester).query, 'dune');
    expect(_results(), findsOneWidget);
  }, variant: _tvs);

  testWidgets('a key that moves focus to the rail and a Back handled in one '
      'turn, before canPop is built again, undo nothing: focus stays on the '
      'rail, the query is kept, and so is the panel over held results', (
    tester,
  ) async {
    // Ruling 3T-46: the ladder runs only while focus is in Search's content.
    // A key and a Back queued behind a long frame are handled back to back,
    // so the pop finds the PopScope's canPop still false, built while focus
    // was in the content, with focus already on the rail. That Back is
    // swallowed, and the next is the shell's: over a held query, rung 2's
    // state, and over the panel on held results, rung 1's (Ruling 3T-49).
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
    );
    await _searchFor(tester, 'dune');
    rig.answer(template);
    await tester.pumpAndSettle();
    await _focus(tester, '$_grid.${rig.startKey}');
    expect(_canPop(tester), isFalse);

    // The start arrow out to the rail, then the pop, with no frame between.
    await tester.sendKeyEvent(
      rig.start == 'L'
          ? LogicalKeyboardKey.arrowLeft
          : LogicalKeyboardKey.arrowRight,
    );
    expect(focusedStopId(), 'rail.search', reason: 'the key moved focus');
    expect(_canPop(tester), isFalse, reason: 'canPop not built again yet');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expectFocus('rail.search');
    expect(_editable(tester).controller.text, 'dune');
    expect(_state(tester).query, 'dune');
    expect(_keptQuery(tester), 'dune', reason: 'the kept query stands');
    expect(_results(), findsOneWidget);
    expect(rig.told.clears, 0, reason: 'nothing cleared');
    expect((rig.app.location, rig.app.exits), ('/search', 0));

    // The next Back is the shell's: from the rail, to Home.
    expect(_canPop(tester), isTrue);
    await _back(tester);
    expect(rig.app.location, '/home', reason: "the next is the shell's");
    expect(rig.told.clears, 0, reason: 'nor then');

    // Rung 1's state: the panel over held results, Backspace's 'dun' under
    // the query 'dune', which a recent holds. The same turn ends no edit.
    final typed = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      recents: const ['dune messiah'],
    );
    await _searchFor(tester, 'dune');
    typed.answer(template);
    await tester.pumpAndSettle();
    await _key(tester, 'backspace');
    await tester.pumpAndSettle();
    expect(_panel, findsOneWidget, reason: 'the panel over held results');
    await _focus(tester, '$_grid.${typed.startKey}');
    expect(_panel, findsOneWidget, reason: 'still up');
    expect(_canPop(tester), isFalse);
    final ends = typed.told.ends.length;

    await tester.sendKeyEvent(
      typed.start == 'L'
          ? LogicalKeyboardKey.arrowLeft
          : LogicalKeyboardKey.arrowRight,
    );
    expect(focusedStopId(), 'rail.search', reason: 'the key moved focus');
    expect(_canPop(tester), isFalse, reason: 'canPop not built again yet');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expectFocus('rail.search');
    expect(_editable(tester).controller.text, 'dun', reason: 'the edit stands');
    expect(_panel, findsOneWidget, reason: 'the panel stays up');
    expect(_state(tester).query, 'dune');
    expect(typed.told.ends.length, ends, reason: 'no edit ended');
    expect(typed.told.clears, 0, reason: 'nothing cleared');
    expect((typed.app.location, typed.app.exits), ('/search', 0));

    // The next Back is the shell's.
    await _back(tester);
    expect(typed.app.location, '/home', reason: "the next is the shell's");
  }, variant: _tvs);

  testWidgets("with nothing to undo, Back is the shell's", (tester) async {
    final tv = _tvs.currentValue!;
    final rig = await _start(
      tester,
      providers: [skyEntry('com.template', name: 'Template')],
      facts: tv.facts,
      direction: tv.direction,
      recents: ['dune messiah'],
    );
    for (final stop in [
      'search-field',
      '$_grid.k',
      'search-provider',
      'search-panel.recent.0',
    ]) {
      await _focus(tester, stop);
      expect(_canPop(tester), isTrue, reason: stop);
      await _back(tester);
      expectFocus('rail.search');
      expect((rig.app.location, rig.app.exits), ('/search', 0), reason: stop);
    }
    expect(rig.told.clears, 0);
  }, variant: _tvs);

  // The rung itself.
  testWidgets('Back as Android 16 delivers it, goBack\'s down that no widget '
      'takes, then popRoute, then the up, clears once: focus on the field, '
      'never the rail; a second reaches the rail', (tester) async {
    // Rulings 3T-10, 3T-31 and 3T-35 (N15): the up comes before the pop
    // with no keyboard (IME) session, and after it while one delays the
    // keys. Each order runs from the same held state, a query held, then
    // from the panel over held results, whose recent the text matches.
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      recents: ['dune messiah'],
    );
    final card = _card(template, 1);

    // A query held, focus on a card.
    Future<void> held() async {
      await _searchFor(tester, 'dune');
      rig.answer(template);
      await tester.pumpAndSettle();
      await _focus(tester, card);
    }

    // Go Back's down and up, Android's keys, as sky_test's `press` sends its
    // B: flutter_test knows no physical Go Back key, so the key the remote's
    // comes from on a keyboard, Esc's, is named. Each says whether a widget
    // took it.
    Future<bool> goBackDown() => tester.sendKeyDownEvent(
      LogicalKeyboardKey.goBack,
      platform: 'android',
      physicalKey: PhysicalKeyboardKey.escape,
    );
    Future<bool> goBackUp() => tester.sendKeyUpEvent(
      LogicalKeyboardKey.goBack,
      platform: 'android',
      physicalKey: PhysicalKeyboardKey.escape,
    );

    // The down, which no widget takes, and nothing acts on.
    Future<void> down(String why) async {
      final text = _editable(tester).controller.text;
      expect(await goBackDown(), isFalse, reason: why);
      expect(_editable(tester).controller.text, text, reason: why);
    }

    // The up while the pop is pending.
    Future<void> upWhilePending(String why) async {
      await down(why);
      final pop = tester.binding.handlePopRoute();
      expect(await goBackUp(), isFalse, reason: why);
      await pop;
      await tester.pump();
    }

    // The up after the pop.
    Future<void> upAfter(String why) async {
      await down(why);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(await goBackUp(), isFalse, reason: why);
    }

    var clears = 0;
    for (final (why, order) in [
      ('the up while the pop is pending', upWhilePending),
      ('the up after the pop', upAfter),
    ]) {
      await held();
      await order(why);
      await tester.pumpAndSettle();
      expect(rig.told.clears, ++clears, reason: '$why: one clear');
      expect(_editable(tester).controller.text, isEmpty, reason: why);
      expect(_state(tester).query, isEmpty, reason: why);
      expect(focusedStopId(), 'search-field', reason: '$why: not the rail');
      expect((rig.app.location, rig.app.exits), ('/search', 0), reason: why);
      // A second press, nothing left to undo: the shell's, to the rail.
      expect(await goBackDown(), isFalse, reason: why);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(await goBackUp(), isFalse, reason: why);
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'rail.search', reason: '$why: a second');
      expect(rig.told.clears, clears, reason: '$why: a second clears not');
      expect((rig.app.location, rig.app.exits), ('/search', 0), reason: why);
    }

    // From the panel over held results, each order from the same held state:
    // the press closes the panel alone and gives the query back, which a
    // second run of the ladder, as a handler acting on either key would
    // make, would clear (Task 3T-8b's review, Minor 1).
    await held();
    for (final (why, order) in [
      ('over held results, the up while the pop is pending', upWhilePending),
      ('over held results, the up after the pop', upAfter),
    ]) {
      await _key(tester, 'backspace');
      expect(_panel, findsOneWidget, reason: why);
      expect(_editable(tester).controller.text, 'dun', reason: why);
      final ends = rig.told.ends.length;
      await order(why);
      await tester.pumpAndSettle();
      expect(_editable(tester).controller.text, 'dune', reason: why);
      expect(_state(tester).query, 'dune', reason: '$why: kept');
      expect(rig.told.ends.skip(ends), [
        'dune',
      ], reason: '$why: the edit ended once');
      expect(rig.told.clears, clears, reason: '$why: no clear');
      expect(_panel, findsNothing, reason: why);
      expect(_results(), findsOneWidget, reason: why);
      expect(focusedStopId(), '$_grid.backspace', reason: '$why: on the key');
      expect((rig.app.location, rig.app.exits), ('/search', 0), reason: why);
    }
  }, variant: _tvs);

  testWidgets('canPop is false exactly while there is something to undo and '
      "focus is in Search's content, and a key or a D-pad move rebuilds only "
      "the PopScope and the caption, only as it flips, never the screen's "
      'frame', (tester) async {
    // Ruling 3T-43: canPop is a listenable of the screen's, which builds the
    // PopScope and the caption alone. No recent and no TMDB key, so the
    // panel holds no row, no key starts an edit, and `typing` never flips.
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
    );

    // [act], a key or a D-pad move: canPop after it is [canPop], and it built
    // the PopScope and the caption [flips] times each, and nothing else.
    Future<void> step(
      String why,
      Future<void> Function() act, {
      required bool canPop,
      required int flips,
    }) async {
      final builds = await _backBuilds(tester, act);
      expect(_canPop(tester), canPop, reason: why);
      expect(builds, (
        frame: 0,
        u3: 0,
        results: 0,
        sections: 0,
        popScope: flips,
        caption: flips,
      ), reason: why);
    }

    expectFocus('search-field');
    expect(_canPop(tester), isTrue, reason: 'at rest');
    await step(
      'Down into the grid',
      () => press(tester, 'D'),
      canPop: true,
      flips: 0,
    );
    expectFocus('$_grid.a');
    await step(
      'a, the first text',
      () => press(tester, 'O'),
      canPop: false,
      flips: 1,
    );
    await step('to b', () => press(tester, 'R'), canPop: false, flips: 0);
    await step('b', () => press(tester, 'O'), canPop: false, flips: 0);
    expect(_editable(tester).controller.text, 'ab');
    await step(
      'along to the start-most key',
      () async {
        while (focusedStopId() != '$_grid.${rig.startKey}') {
          await press(tester, rig.start);
        }
      },
      canPop: false,
      flips: 0,
    );
    await step(
      'start to the rail',
      () => press(tester, rig.start),
      canPop: true,
      flips: 1,
    );
    expectFocus('rail.search');
    await step(
      'end back into the content',
      () => press(tester, rig.end),
      canPop: false,
      flips: 1,
    );
    expect(focusedStopId(), startsWith('$_grid.'));
    await _focus(tester, '$_grid.backspace');
    await step(
      'Backspace, "a"',
      () => press(tester, 'O'),
      canPop: false,
      flips: 0,
    );
    await step(
      'Backspace, no text',
      () => press(tester, 'O'),
      canPop: true,
      flips: 1,
    );
    await step(
      'along the grid',
      () => press(tester, 'U'),
      canPop: true,
      flips: 0,
    );

    // A query held: moves between the grid, the results and the pills, and
    // Clear, which leaves the query, flip nothing.
    await _searchFor(tester, 'dune');
    rig.answer(template);
    await tester.pumpAndSettle();
    expect(_canPop(tester), isFalse);
    await _focus(tester, '$_grid.${rig.endKey}');
    await step(
      'end into the results',
      () => press(tester, rig.end),
      canPop: false,
      flips: 0,
    );
    expectFocus(_card(template, 0));
    await step(
      'along the rail',
      () => press(tester, rig.end),
      canPop: false,
      flips: 0,
    );
    await step(
      'up to the pills',
      () => press(tester, 'U'),
      canPop: false,
      flips: 0,
    );
    expect(focusedStopId(), 'search-provider');
    await _focus(tester, '$_grid.clear');
    await step(
      'Clear, the query held',
      () => press(tester, 'O'),
      canPop: false,
      flips: 0,
    );
    expect(_editable(tester).controller.text, isEmpty);
  }, variant: _tvs);

  testWidgets('Esc on a TV takes the same ladder, through BackShortcuts, '
      'keyboardBack and popRoute', (tester) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final dispatcher = _Dispatcher();
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      recents: ['dune messiah'],
      dispatcher: dispatcher,
    );
    await _searchFor(tester, 'dune');
    rig.answer(template);
    await tester.pumpAndSettle();

    Future<void> esc() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }

    // The panel over held results: it closes.
    await _key(tester, 'backspace');
    expect(_panel, findsOneWidget);
    await esc();
    expect(dispatcher.pops, 1, reason: "the keyboard's Back, popped");
    expect(_editable(tester).controller.text, 'dune');
    expect(_panel, findsNothing);
    expect(_results(), findsOneWidget);
    expectFocus('$_grid.backspace');
    expect(rig.told.clears, 0);
    // The query held: it clears, and focus on the card that goes moves to
    // the field.
    await _focus(tester, _card(template, 0));
    await esc();
    expect(dispatcher.pops, 2);
    expect(rig.told.clears, 1);
    expect(_editable(tester).controller.text, isEmpty);
    expect(_state(tester).query, isEmpty);
    expectFocus('search-field');
    // Nothing to undo: the shell's, to the rail's item.
    await esc();
    expect(dispatcher.pops, 3);
    expectFocus('rail.search');
    expect(rig.told.clears, 1);
    expect((rig.app.location, rig.app.exits), ('/search', 0));
  }, variant: _tvs);

  testWidgets("with the system keyboard's panel or a confirm open, Back closes "
      'it and clears nothing', (tester) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      recents: ['dune messiah'],
    );
    await _searchFor(tester, 'dune');
    rig.answer(template);
    await tester.pumpAndSettle();

    // The system keyboard's panel, from the field's OK: focus comes back to
    // the field.
    await _focus(tester, 'search-field');
    await press(tester, 'O');
    expectFocus('ime.field');
    await _backOverOverlay(tester);
    expect(_entryField, findsNothing);
    expectFocus('search-field');
    expect(_editable(tester).controller.text, 'dune');
    expect(_state(tester).query, 'dune');
    expect(_results(), findsOneWidget);
    // And from the Keyboard key: focus comes back to the key.
    await _key(tester, 'keyboard');
    expectFocus('ime.field');
    await _backOverOverlay(tester);
    expect(_entryField, findsNothing);
    expectFocus('$_grid.keyboard');
    expect(_editable(tester).controller.text, 'dune');
    expect(_state(tester).query, 'dune');
    expect(_results(), findsOneWidget);

    // The confirm of Clear recent searches, from its line in the panel over
    // the results: Back closes it, and focus comes back to the line.
    await _key(tester, 'backspace');
    expect(_panel, findsOneWidget);
    await _focus(tester, 'search-panel.clear');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expectFocus('confirm.cancel');
    await _backOverOverlay(tester);
    expect(findStop('confirm.cancel', skipOffstage: false), findsNothing);
    expectFocus('search-panel.clear');
    expect(_editable(tester).controller.text, 'dun');
    expect(_state(tester).query, 'dune');
    expect(_panel, findsOneWidget);
    expect(rig.log.cleared, 0, reason: 'the recents kept');
    expect(rig.told.clears, 0, reason: 'nothing cleared');
    expect((rig.app.location, rig.app.exits), ('/search', 0));
  }, variant: _tvs);

  // What it leaves.
  testWidgets('a clear by Back writes no history row and deletes none', (
    tester,
  ) async {
    // Ruling 3T-22: and asks nothing, and leaves no key in a log line.
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final tmdb = _suggesting();
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      recents: ['arrival', 'dune messiah'],
      tmdb: tmdb,
    );
    await _searchFor(tester, 'dune');
    rig.answer(template);
    await tester.pumpAndSettle();
    await _settleSuggestions(tester);
    expect(rig.log.added, ['dune']);
    final asked = [...tmdb.asked];
    talker.cleanHistory();

    // A query held, from a card.
    await _focus(tester, _card(template, 0));
    await _back(tester);
    expect(rig.told.clears, 1);
    await _settleSuggestions(tester);
    expect(tmdb.asked, asked, reason: 'no request follows the first');
    // Typed text with no query, its own suggestions let come first.
    await _type(tester, 'ar');
    await _settleSuggestions(tester);
    final typed = [...tmdb.asked];
    expect(typed.skip(asked.length), ['ar'], reason: "the typed text's own");
    await _back(tester);
    expect(rig.told.clears, 2);
    expect(_editable(tester).controller.text, isEmpty);

    await _settleSuggestions(tester);
    await tester.pumpAndSettle();
    expect(rig.log.added, ['dune'], reason: 'no row written');
    expect(rig.log.removed, isEmpty, reason: 'none deleted');
    expect(rig.log.cleared, 0, reason: 'nor every one');
    // The recents stand, an empty field's, newest first.
    expect(_panelRows(tester), ['dune', 'arrival', 'dune messiah']);
    // Nothing asked of the sources, and no request of TMDB's follows the
    // second either (Ruling 3T-22).
    expect(rig.sources.searches, hasLength(1));
    expect(tmdb.asked, typed, reason: 'no request follows the second');
    // No key in a log line, nor in the view state the clear left.
    expectLogHoldsNone([tmdb.key]);
    expect(
      _state(tester).toString().contains(tmdb.key),
      isFalse,
      reason: "the view state's toString",
    );
  }, variant: _tvs);

  testWidgets("the device round's Back and Clear recent searches under Only "
      'one provider, by the D-pad: Back closes the panel, clears, then is '
      "the shell's; the confirmed Clear puts focus on the provider pill", (
    tester,
  ) async {
    // Ruling 3T-55 (Task 3T-10's review, Minor 1): `search_screen_test`'s
    // steps 5 and 6 in Search's state after its drop, a query held under
    // Only one provider and focus on the field. Every move is the D-pad's and
    // every Back a bare popRoute, as its `_tvLadder` and `_tvClear` send
    // them, left to right as the round runs in English.
    final tv = _ltrTvs.currentValue!;
    final entries = _entries(3);
    final tmdb = _suggesting();
    final rig = await _start(
      tester,
      providers: entries,
      facts: tv.facts,
      direction: tv.direction,
      recents: ['dune messiah', for (var i = 1; i < 10; i++) 'recent $i'],
      tmdb: tmdb,
    );
    await _searchFor(tester, 'dune');
    for (final entry in entries) {
      rig.answer(entry);
    }
    await tester.pumpAndSettle();
    await _settleSuggestions(tester);
    // Only one provider: the query's second section alone.
    final searched = rig.sources.searches.length;
    _narrow(tester, entries[1]);
    await tester.pumpAndSettle();
    if (rig.sources.searches.length > searched) {
      rig.answer(entries[1]);
      await tester.pumpAndSettle();
    }
    expect(_state(tester).choice, onlyOf(entries[1]));
    expect(
      [for (final section in _state(tester).shown) section.provider.id],
      [entries[1].id],
    );
    expect(_state(tester).query, 'dune');
    final added = [...rig.log.added];

    // Step 5, rung 1: from the field, Down onto a, along to Backspace, OK.
    // "dun", which the query, a recent, holds: the panel over the held
    // results, with its suggestions. Back closes it, asking nothing and
    // writing nothing.
    await _focus(tester, 'search-field');
    await press(tester, 'D');
    expectFocus('$_grid.a');
    await press(tester, letterGridPath('a', 'backspace'));
    expectFocus('$_grid.backspace');
    await press(tester, 'O');
    await _settleSuggestions(tester);
    expect(_editable(tester).controller.text, 'dun');
    expect(_panel, findsOneWidget, reason: 'the panel over held results');
    expect(
      findStop('search-panel.suggestion.0'),
      findsOneWidget,
      reason: 'its suggestions come while scoped',
    );
    final asked = [...tmdb.asked];
    final ends = rig.told.ends.length;
    await _back(tester);
    expect(_editable(tester).controller.text, 'dune');
    expect(_panel, findsNothing);
    expect(_results(), findsOneWidget);
    expect(rig.told.ends.skip(ends), ['dune']);
    expectFocus('$_grid.backspace');
    await _settleSuggestions(tester);
    await tester.pumpAndSettle();
    expect(tmdb.asked, asked, reason: 'rung 1 asks nothing');
    expect(rig.log.added, added, reason: 'rung 1 writes nothing');

    // Rung 2: along the action row to Search, end into the section, Back.
    await press(tester, letterGridPath('backspace', 'submit'));
    expectFocus('$_grid.submit');
    await press(tester, 'R');
    await tester.pumpAndSettle();
    expect(focusedStopId(), startsWith('search-one.'), reason: 'on a card');
    await _back(tester);
    expect(_editable(tester).controller.text, isEmpty);
    expect(_state(tester).query, isEmpty);
    expect(_state(tester).sections, isEmpty);
    expectFocus('search-field');
    final recents = _state(tester).panel.recents;
    expect(recents, hasLength(10));
    expect(recents.first, 'dune');
    expect(findStop('search-panel.recent.9'), findsOneWidget);
    expect(rig.log.added, added, reason: 'rung 2 writes nothing');
    expect(rig.told.clears, 1);

    // Rung 3: the shell's.
    await _back(tester);
    expectFocus('rail.search');
    expect(rig.app.location, '/search');

    // Step 6: Right from the rail back to the field, Down onto a, along to
    // f, end onto the panel's line, and Down to Clear's row. Its confirm
    // opens on Cancel, which keeps the recents; then Clear empties them, and
    // focus goes back to the pills: scoped, the provider pill (Ruling
    // 3T-44).
    await press(tester, 'R');
    expectFocus('search-field');
    await press(tester, 'D');
    expectFocus('$_grid.a');
    await press(tester, letterGridPath('a', 'f'));
    expectFocus('$_grid.f');
    await press(tester, 'R');
    expect(focusedStopId(), startsWith('search-panel.'));
    var downs = 0;
    while (focusedStopId() != 'search-panel.clear' && downs < 11) {
      await press(tester, 'D');
      downs++;
    }
    expectFocus('search-panel.clear');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expectFocus('confirm.cancel');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expectFocus('search-panel.clear');
    expect(rig.log.cleared, 0);
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expectFocus('confirm.cancel');
    await press(tester, 'R');
    expectFocus('confirm.ok');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(rig.log.cleared, 1);
    expectFocus('search-provider');
    expect(_state(tester).choice, onlyOf(entries[1]));
  }, variant: _ltrTvs);

  testWidgets('the caption Back clears the search shows exactly while Back '
      'would clear, on its kept line', (tester) async {
    final tv = _tvs.currentValue!;
    final template = skyEntry('com.template', name: 'Template');
    final rig = await _start(
      tester,
      providers: [template],
      facts: tv.facts,
      direction: tv.direction,
      recents: ['dune messiah'],
    );
    final line = tester.getRect(_captionLine(tester));

    // The caption shows as [shows] says, which is where Back would clear: so
    // canPop is false wherever it shows. Its line stays where it was.
    void expectCaption(bool shows, String why) {
      expect(_caption(tester).evaluate().isNotEmpty, shows, reason: why);
      expect(tester.getRect(_captionLine(tester)), line, reason: why);
      if (!shows) return;
      expect(_canPop(tester), isFalse, reason: why);
      final caption = tester.getRect(_caption(tester));
      expect(caption.top, greaterThanOrEqualTo(line.top), reason: why);
      expect(caption.bottom, lessThanOrEqualTo(line.bottom), reason: why);
      expect(rig.startOf(caption), rig.startOf(line), reason: why);
    }

    expectCaption(false, 'at rest: nothing to undo');
    await _type(tester, 'du');
    expectCaption(true, 'typed text');
    await _focus(tester, '$_grid.${rig.startKey}');
    await press(tester, rig.start);
    expectFocus('rail.search');
    expectCaption(false, 'focus on the rail');
    await press(tester, rig.end);
    expect(focusedStopId(), startsWith('$_grid.'));
    expectCaption(true, 'back in the content');
    await _key(tester, 'submit');
    rig.answer(template);
    await tester.pumpAndSettle();
    expectCaption(true, 'a query held');
    // "dun", which the recent matches: the panel over held results, which
    // Back would close.
    await _key(tester, 'n');
    expect(_panel, findsOneWidget);
    expectCaption(false, 'the panel over held results');
    await _key(tester, 'backspace');
    expect(_panel, findsNothing);
    expectCaption(true, 'the query again');
    // The system keyboard's panel, which Back would close.
    await _key(tester, 'keyboard');
    expectFocus('ime.field');
    expectCaption(false, "the system keyboard's panel");
    await _backOverOverlay(tester);
    expectFocus('$_grid.keyboard');
    expectCaption(true, 'its panel closed');
    // Back clears: nothing more to undo.
    await _back(tester);
    expect(_state(tester).query, isEmpty);
    expectCaption(false, 'cleared');
  }, variant: _tvs);

  testWidgets("off a TV Back and Esc are 3G's: a phone's PopScope keeps "
      'canPop: !over', (tester) async {
    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
    ]) {
      for (final direction in const [TextDirection.ltr, TextDirection.rtl]) {
        final why = '${preset.name}, ${direction.name}';
        final template = skyEntry('com.template', name: 'Template');
        final rig = await _start(
          tester,
          providers: [template],
          facts: homePhoneFacts,
          direction: direction,
          preset: preset,
          recents: ['dune messiah'],
        );
        // A query held, typed and submitted as the field does.
        final editable = find.descendant(
          of: _field,
          matching: find.byType(EditableText),
        );
        await tester.enterText(editable, 'dune');
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pump();
        rig.answer(template);
        await tester.pumpAndSettle();
        expect(_state(tester).query, 'dune', reason: why);
        expect(_panel, findsNothing, reason: why);
        expect(_canPop(tester), isTrue, reason: '$why: not over');

        // Over the results, Back closes the panel and clears nothing.
        await tester.tap(_field);
        await tester.pumpAndSettle();
        expect(_panel, findsOneWidget, reason: why);
        expect(_canPop(tester), isFalse, reason: '$why: over');
        await _back(tester);
        expect(_panel, findsNothing, reason: '$why: Back');
        expect(_canPop(tester), isTrue, reason: '$why: Back');
        expect(_editable(tester).controller.text, 'dune', reason: why);
        expect(_state(tester).query, 'dune', reason: why);
        expect(rig.app.location, '/search', reason: why);
        // And Esc.
        await tester.tap(_field);
        await tester.pumpAndSettle();
        expect(_panel, findsOneWidget, reason: why);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(_panel, findsNothing, reason: '$why: Esc');
        expect(_canPop(tester), isTrue, reason: '$why: Esc');
        expect(_state(tester).query, 'dune', reason: why);
        expect(rig.told.clears, 0, reason: why);
        expect(find.byType(SearchU3), findsNothing, reason: why);
      }
    }
  });

  testWidgets('off a TV no SearchU3 is built', (tester) async {
    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
    ]) {
      for (final direction in const [TextDirection.ltr, TextDirection.rtl]) {
        final why = '${preset.name}, ${direction.name}';
        await _start(
          tester,
          providers: [skyEntry('com.template', name: 'Template')],
          facts: homePhoneFacts,
          direction: direction,
          preset: preset,
        );
        expect(find.byType(SearchQueryBar), findsOneWidget, reason: why);
        expect(find.byType(SearchU3), findsNothing, reason: why);
        expect(find.byType(NfLetterGrid), findsNothing, reason: why);
      }
    }
  });

  // Beyond the brief: the goldens' states, which a Mac cannot compare, drawn
  // here as the goldens draw them.
  testWidgets("the goldens' states draw on a TV in both directions with "
      'nothing thrown, and rest', (tester) async {
    for (final direction in const [TextDirection.ltr, TextDirection.rtl]) {
      for (final shot in _Shot.values) {
        final why = '${shot.label}, ${direction.name}';
        await _draw(tester, shot, direction: direction);
        expect(tester.takeException(), isNull, reason: why);
        expect(find.byType(SearchU3), findsOneWidget, reason: why);
        expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
        if (shot == _Shot.typedOverResults) {
          // The panel over the results, the Clear row ending its recents
          // (Ruling 3T-9).
          expect(_panel, findsOneWidget, reason: why);
          expect(findStop('search-panel.clear'), findsOneWidget, reason: why);
        }
      }
    }
    await _draw(
      tester,
      _Shot.results,
      direction: TextDirection.ltr,
      reduceMotion: true,
    );
    expect(tester.takeException(), isNull, reason: 'reduce motion');
    // The panel over the results under Reduce Motion (Ruling 3T-9): drawn
    // with nothing thrown, its Clear row shown, at rest.
    await _draw(
      tester,
      _Shot.typedOverResults,
      direction: TextDirection.ltr,
      reduceMotion: true,
    );
    const why = 'typed over results, reduce motion';
    expect(tester.takeException(), isNull, reason: why);
    expect(_panel, findsOneWidget, reason: why);
    expect(findStop('search-panel.clear'), findsOneWidget, reason: why);
    expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
  });

  for (final direction in const [TextDirection.ltr, TextDirection.rtl]) {
    final dir = direction.name;
    for (final shot in _Shot.values) {
      testWidgets('golden: search u3, ${shot.label}, tv, $dir', (tester) async {
        await _draw(tester, shot, direction: direction);
        expect(tester.takeException(), isNull);
        // It captures the shell, not `SearchScreen`, whose own capture lies
        // inside the shell's `Scaffold`: so the master holds the app's black
        // page and the TV shell as a person sees it (1E Ruling 27).
        expect(find.byType(AppShell), findsOneWidget);
        await expectLater(
          find.byType(AppShell),
          matchesGoldenFile('goldens/search_u3_${shot.file}_$dir.png'),
        );
      }, skip: skipGoldens);
    }
  }

  testWidgets('golden: search u3, results, tv, ltr, reduce motion', (
    tester,
  ) async {
    await _draw(
      tester,
      _Shot.results,
      direction: TextDirection.ltr,
      reduceMotion: true,
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(AppShell), findsOneWidget);
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/search_u3_results_ltr_reduce_motion.png'),
    );
  }, skip: skipGoldens);
}
