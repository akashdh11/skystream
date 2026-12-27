// Search on a TV in plan 3G (Task 3G-15b; Rulings 3G-20, 3G-68, 3G-83,
// 3G-106, 3G-107, 3G-108 and 3G-112): lever 1 on TV-low, a TV of the low RAM
// class, where the results build nothing past their view, a tall check
// section included, and the anchor and the kept place hold over the lazy
// list; the entry rule on every TV, where Up or Down into a section the list
// hasn't built jumps the list to where the engine's reveal would put it,
// within the list's extents, and enters it once a frame has built it, past
// sections that search, which have no stop; a TV's order of the screen's
// stops, which Down from the bar keeps wherever the list stands, a section
// that starts above the view included, entering each group on the stop last
// left there, the check section on its first line, and which a cleared site's
// row keeps; the bar's hooks, a TV's alone; the idle body's stops; where the D-pad held on the results ends, as
// search_dpad_hold_test holds it, Down by its count on a TV
// (search_hold_ends.dart; plan 3T, Rulings 3T-17 and 3T-51); the first frames
// of that suite's OKs over held results with its planted recent, OK 1's
// starting the edit's panel and Backspace 5's ending it (Ruling 3T-53); and
// the TV's goldens.
//
// Every provider, host and title is made up.

import 'package:flutter/services.dart'
    show
        LogicalKeyboardKey,
        PhysicalKeyboardKey,
        TextInputAction,
        TextInputType;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusMemory, NfToastHost, TvTextEntry, TvTextEntryScope;
import 'package:sky_core/sky_core.dart' show AppDestination, DeviceFacts;
import 'package:sky_extensions/sky_extensions.dart'
    show ExtensionNeedsPerson, ExtensionTimedOut, LaneLimits;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        focusedStopId,
        hold,
        letterGridPath,
        press,
        skipGoldens;
import 'package:skystream/common/browse/grid_sources.dart'
    show gridSourceProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState, hostChecksProvider;
import 'package:skystream/common/extensions/search_fan_out.dart'
    show SearchSection, SearchSectionStatus;
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableProvider;
import 'package:skystream/common/metadata/search_suggestions.dart'
    show kSearchSuggestionDelay;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/search/search_checks.dart' show SearchCheck;
import 'package:skystream/common/search/search_history.dart';
import 'package:skystream/common/widgets/lazy_fixed_extent_list.dart';
import 'package:skystream/features/search/application/search_screen_controller.dart'
    show searchScreenControllerProvider;
import 'package:skystream/features/search/presentation/search_chips.dart'
    show SearchChipsBand, searchChipStop;
import 'package:skystream/features/search/presentation/search_section_view.dart';
import 'package:skystream/features/search/search.dart';

import '../../../integration_test/perf/support/search_hold_ends.dart';
import '../../support/app_golden.dart';
import '../../support/grid_fakes.dart' show FakeGridSource;
import '../../support/pump_router_app.dart';
import '../../support/search_fakes.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import '../home/support/home_screen_fakes.dart'
    show homePhoneFacts, phoneLowFacts, tvLowFacts, tvMidFacts;
import 'support/held_search.dart';

/// Lanes wide enough that every section is asked at once.
const _wide = LaneLimits(js: 64, cloudstream: 64, http: 64);

/// A desktop of 8 GB: no TV, so not TV-low.
const _desktopFacts = DeviceFacts(
  isTv: false,
  isDesktopOs: true,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 8192,
);

/// A history that holds [_entries], newest first, and takes nothing.
final class _History extends SearchHistory {
  _History(this._entries);

  final List<String> _entries;

  @override
  Stream<List<String>> build() => Stream.value(List.unmodifiable(_entries));

  @override
  Future<void> add(String query) async {}

  @override
  Future<void> remove(String query) async {}

  @override
  Future<void> clear() async {}
}

/// A TV's text entry that gives [value].
class _Entry implements TvTextEntry {
  _Entry(this.value);

  final String value;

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
  }) async => value;
}

/// [count] SkyStream entries, `com.<prefix><i>` named `<PREFIX><i>`.
List<SearchableProvider> _entries(int count, {String prefix = 's'}) => [
  for (var i = 0; i < count; i++)
    skyEntry('com.$prefix$i', name: '${prefix.toUpperCase()}$i'),
];

/// The made-up host whose check the [index]th section waits on.
String _host(int index) => 'h$index.site.test';

/// Pumps the search screen on [preset] as a device of [facts], under a toast
/// host and a TV's text entry that gives "dune", over the view of [entries]
/// and wide lanes, with [checks], a history of [recents] and [tmdb] (fresh
/// fakes, no recent and TMDB of no key where not given), and lets the view
/// arrive.
///
/// With [held], what the search holds is the case's own ([holdSearch]).
Future<FakeSearchSources> _pump(
  WidgetTester tester, {
  required List<SearchableProvider> entries,
  bool held = false,
  DeviceFacts facts = tvLowFacts,
  FormFactorPreset preset = FormFactorPreset.tv,
  Locale? locale,
  FakeSearchHostChecks? checks,
  List<String> recents = const [],
  KeyedTmdb? tmdb,
}) async {
  final sources = FakeSearchSources();
  await pumpAppScreen(
    tester,
    NfToastHost(
      suppressed: const AlwaysStoppedAnimation<bool>(false),
      child: TvTextEntryScope(
        entry: _Entry('dune'),
        child: const SearchScreen(),
      ),
    ),
    preset: preset,
    locale: locale,
    overrides: [
      ...searchOverrides(
        sources: sources,
        views: Stream.value(viewOf(entries)),
        limits: _wide,
        facts: facts,
      ),
      hostChecksProvider.overrideWithValue(checks ?? FakeSearchHostChecks()),
      appNavigatorProvider.overrideWithValue(FakeNavigator()),
      searchHistoryProvider.overrideWith(() => _History(recents)),
      tmdb?.override ?? KeylessTmdb().override,
      if (held) heldSearch,
    ],
  );
  await tester.pump();
  return sources;
}

/// Holds [entries]' sections, each landed in its place with [hits] titles, but
/// for those at the places [again], which run again there, with no stop, and
/// those that [changed] has another for, with [checks]' rows. So a section
/// without a stop stands between or above others with titles: one that searches
/// for the first time stands below them (plan 3I, decision 6).
Future<void> _holdLanded(
  WidgetTester tester,
  List<SearchableProvider> entries, {
  Set<int> again = const {},
  Map<SearchableProvider, SearchSection> changed = const {},
  List<SearchCheck> checks = const [],
  bool checksOpen = false,
  int hits = 10,
}) => holdSearch(
  tester,
  heldQuery(
    landedSections(entries, again: again, changed: changed, hits: hits),
    checks: checks,
    checksOpen: checksOpen,
  ),
);

/// Submits "dune" ([submitCheckQuery]), then answers each of [answer] with
/// [titles] titles, `Dune <name> <n>`, fails the [i]th of [needing] for its
/// host's check ([_host]) and each of [timedOut] for its time, and draws it.
/// The rest search on.
Future<void> _search(
  WidgetTester tester,
  FakeSearchSources sources, {
  List<SearchableProvider> answer = const [],
  List<SearchableProvider> needing = const [],
  List<SearchableProvider> timedOut = const [],
  int titles = 10,
}) async {
  await submitCheckQuery(tester);
  for (final entry in answer) {
    sources.searchOf(entry).answer([
      for (var n = 0; n < titles; n++) 'Dune ${entry.name} $n',
    ]);
  }
  for (final (index, entry) in needing.indexed) {
    sources
        .searchOf(entry)
        .fail(ExtensionNeedsPerson(entry.plugin, _host(index)));
  }
  for (final entry in timedOut) {
    sources
        .searchOf(entry)
        .fail(ExtensionTimedOut(entry.plugin, const Duration(seconds: 60)));
  }
  await tester.pump();
  await tester.pump();
}

/// The results' scroll view, keyed `search-sections`.
final Finder _sectionsView = find.byKey(
  const ValueKey<String>('search-sections'),
);

/// The results' scroll position: the outermost scrollable in their view,
/// round the band's and the rails'.
ScrollPosition _position(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(of: _sectionsView, matching: find.byType(Scrollable))
          .first,
    )
    .position;

/// The results' view on screen.
Rect _view(WidgetTester tester) => tester.getRect(_sectionsView);

/// The slot of the section of the provider [id] in the list, built: the
/// section with the gap after it.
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

/// The sections built whose slot lies at least in part in the view.
List<String> _inView(WidgetTester tester) {
  final view = _view(tester);
  return [
    for (final section in tester.widgetList<SearchSectionView>(
      find.byType(SearchSectionView, skipOffstage: false),
    ))
      if (tester.getRect(_slot(section.section.provider.id)).overlaps(view))
        section.section.provider.name,
  ];
}

/// The stop of [entry]'s section's card at [index].
String _card(SearchableProvider entry, int index) =>
    'search-${entry.id}.$index';

/// The stop of [entry]'s section's end tile, a TV's View all.
String _end(SearchableProvider entry) => 'search-${entry.id}.end';

/// The stop of [entry]'s chip, a stop while it offers Retry.
String _chip(SearchableProvider entry) => 'search-chips.${entry.id}';

/// Where the engine's reveal puts the slot of the section at [index] on a
/// TV: U3's keyline (plan 3T, Ruling 3T-13(e), which amends Ruling 3G-106's
/// centred reveal there), the slot's top on the view's top, the results
/// column's top, within the list's extents; and the list's start for the
/// first section while its slot lies whole in the view there. [first] is the
/// offset in the list of the first section's slot, and [extent] each slot's.
double _revealed(
  ScrollPosition position, {
  required double first,
  required double extent,
  required int index,
}) {
  final top = first + index * extent;
  final keepsStart = index == 0 && top + extent <= position.viewportDimension;
  return (keepsStart ? 0.0 : top).clamp(
    position.minScrollExtent,
    position.maxScrollExtent,
  );
}

/// The offset in the list of the slot of the section of [entry], and its
/// extent, read from its slot on screen.
({double first, double extent}) _slotOf(
  WidgetTester tester,
  SearchableProvider entry,
) {
  final rect = tester.getRect(_slot(entry.id));
  return (
    first: rect.top - _view(tester).top + _position(tester).pixels,
    extent: rect.height,
  );
}

/// Each offset the list takes from [act]'s key until it settles, in order,
/// and where the first frame after the key finds it. A frame draws the list
/// where it last was, so each frame drawn after the key draws it at one of
/// these (Home's way, `home_return_test.dart`).
Future<List<double>> _moves(
  WidgetTester tester,
  Future<void> Function() act,
) async {
  final position = _position(tester);
  final offsets = <double>[];
  void moved() => offsets.add(position.pixels);
  position.addListener(moved);
  tester.binding.scheduleFrameCallback((_) => offsets.add(position.pixels));
  try {
    await act();
    await tester.pumpAndSettle();
  } finally {
    position.removeListener(moved);
  }
  return offsets;
}

/// Presses [key], lets the list settle and expects focus on [stop].
Future<void> _step(WidgetTester tester, String key, String stop) async {
  await press(tester, key);
  await tester.pumpAndSettle();
  expectFocus(stop);
}

/// Moves focus from the field to the bar's provider pill, Down from which is
/// the results' entry, as Down from the field was: since plan 3T the letter
/// grid lies under a TV's field (Ruling 3T-2), and Down from the field goes
/// into it, as U3's order has it (Ruling 3T-8).
Future<void> _toScope(WidgetTester tester) =>
    _step(tester, 'R', 'search-provider');

/// Where focus and the list are: the focused stop and the list's offset.
(String?, double) _landing(WidgetTester tester) =>
    (focusedStopId(), _position(tester).pixels);

/// The box on screen of the stop [id], built, in view or not.
Rect _rectOf(WidgetTester tester, String id) =>
    tester.getRect(findStop(id, skipOffstage: false));

/// Whether the stop [id], built, lies wholly above the results' view.
bool _aboveTheView(WidgetTester tester, String id) =>
    _rectOf(tester, id).bottom <= _view(tester).top;

/// The check rows as the screen's controller holds them: each one's host and
/// where its check stands.
List<(String, HostCheckState)> _rows(WidgetTester tester) => [
  for (final row in ProviderScope.containerOf(
    tester.element(find.byType(SearchScreen)),
    listen: false,
  ).read(searchScreenControllerProvider).checks)
    (row.host, row.state),
];

/// Puts focus on [stop] through the engine, on the screen's route, and lets
/// it settle: a way to the bar from a group that leaves the group's memory on
/// the stop it left.
Future<void> _focusStop(WidgetTester tester, String stop) async {
  final context = tester.element(find.byType(SearchScreen));
  expect(
    FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), stop),
    isTrue,
    reason: stop,
  );
  await tester.pumpAndSettle();
  expectFocus(stop);
}

/// Shows the sites' rows with OK on the check section's chevron, which keeps
/// focus.
Future<void> _openChecks(WidgetTester tester) async {
  await _focusStop(tester, 'search-checks.sites');
  await press(tester, 'O');
  await tester.pumpAndSettle();
  expectFocus('search-checks.sites');
  expect(
    ProviderScope.containerOf(
      tester.element(find.byType(SearchScreen)),
      listen: false,
    ).read(searchScreenControllerProvider).checksOpen,
    isTrue,
  );
}

/// [entry]'s section, whose provider took too long.
SearchSection _timedOutOf(SearchableProvider entry) => heldSection(
  entry,
  SearchSectionStatus.failed,
  failure: FailureReason.timeout,
);

/// [entry]'s section, failed for its site's check.
SearchSection _needingOf(SearchableProvider entry) => heldSection(
  entry,
  SearchSectionStatus.failed,
  failure: FailureReason.needsCheck,
);

/// The [index]th site's row, for the section of [entry], at [state].
SearchCheck _checkOf(
  int index,
  SearchableProvider entry, [
  HostCheckState state = HostCheckState.needsPerson,
]) => SearchCheck(host: _host(index), state: state, sectionIds: {entry.id});

/// S0 to S4 and [extra] on a TV of [facts]: S3 and S4 have three titles each,
/// S0 to S2 run again above them and [extra] search on. Focus goes Down into
/// S3's first card from the provider pill and Up back to the pill, which leaves
/// the list where S3 put it, scrolled past the band and the check section
/// (3G-15b's review, probes C and C2). Since plan 3T the field's Down enters
/// the letter grid, and Up from the results goes to the pills, never the field
/// (Ruling 3T-8). What it returns ends some of [extra] as the sections it is
/// given, with the rows of their sites' checks.
Future<Future<void> Function(List<SearchSection>, [List<SearchCheck>])>
_backOnTheBar(
  WidgetTester tester, {
  required DeviceFacts facts,
  required List<SearchableProvider> extra,
}) async {
  final entries = _entries(5);
  final s3 = entries[3];
  await _pump(
    tester,
    entries: [...entries, ...extra],
    facts: facts,
    held: true,
  );
  Future<void> ends(
    List<SearchSection> ended, [
    List<SearchCheck> checks = const [],
  ]) => _holdLanded(
    tester,
    [...entries, ...extra],
    again: {0, 1, 2},
    changed: {
      for (final entry in extra)
        entry: heldSection(entry, SearchSectionStatus.searching),
      for (final section in ended) section.provider: section,
    },
    checks: checks,
    hits: 3,
  );
  await ends(const []);
  expectFocus('search-field');
  await _toScope(tester);
  await _step(tester, 'D', _card(s3, 0));
  await _step(tester, 'U', 'search-provider');
  return ends;
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('on TV-low the results build nothing past the view: at rest '
      'with 12 sections only those in view are built, and none past it after '
      'a walk back', (tester) async {
    final entries = _entries(12);
    final sources = await _pump(tester, entries: entries);
    await _search(tester, sources, answer: entries);
    final position = _position(tester);

    void expectInViewAlone(String when) {
      final built = _built(tester);
      expect(built, isNotEmpty, reason: when);
      expect(built, _inView(tester), reason: '$when: none past the view');
    }

    expect(position.pixels, 0);
    expectInViewAlone('at rest');
    final atRest = _built(tester);
    expect(atRest.length, lessThan(entries.length));

    // Down to the sixth section, then back up to the first, each press let
    // settle; from the provider pill, as the field's Down enters the grid
    // (Rulings 3T-2 and 3T-8).
    await _toScope(tester);
    await _step(tester, 'D', _card(entries[0], 0));
    for (var index = 1; index < 6; index++) {
      await _step(tester, 'D', _card(entries[index], 0));
      expectInViewAlone('down at ${entries[index].name}');
    }
    for (var index = 4; index >= 0; index--) {
      await _step(tester, 'U', _card(entries[index], 0));
      expectInViewAlone('back up at ${entries[index].name}');
    }
    expect(position.pixels, 0);
    expect(_built(tester), atRest, reason: 'after the walk back');
  });

  testWidgets('on TV-low a tall check section puts no section past the view '
      'into the build', (tester) async {
    // Ruling 3G-68 (3), with the check section at its tallest (plan 3I,
    // decision 13): at 200 % text the rows of twelve sites, open, take
    // two fifths of the window and scroll there, and the first section starts
    // near the view's end. Flutter's list would still build the ones after it
    // (Ruling 3H-21's C1).
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final checks = FakeSearchHostChecks();
    final answered = _entries(4);
    final needing = _entries(12, prefix: 'c');
    for (final (index, entry) in needing.indexed) {
      checks.put(hostCheckOf(_host(index), [entry]));
    }
    final sources = await _pump(
      tester,
      entries: [...answered, ...needing],
      checks: checks,
    );
    await _search(tester, sources, answer: answered, needing: needing);
    expect(findCheckSection(), findsOneWidget);
    expect(_built(tester), _inView(tester), reason: 'closed');

    await _openChecks(tester);
    _position(tester).jumpTo(0);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(findStop('search-checks.0')).top,
      lessThan(_view(tester).bottom),
      reason: 'the rows show',
    );
    expect(
      findStop('search-checks.11'),
      findsNothing,
      reason: 'the last of them scrolled out of their view',
    );
    expect(_inView(tester).length, lessThan(2), reason: 'it is tall');
    expect(_built(tester), _inView(tester), reason: 'open');

    // Down the rows to the last of them: what is built is in the view. No
    // chip is a stop: each says "site check".
    await _focusStop(tester, 'search-field');
    await _toScope(tester);
    await _step(tester, 'D', 'search-checks.verify');
    for (var index = 0; index < needing.length; index++) {
      await _step(tester, 'D', 'search-checks.$index');
      expect(_built(tester), _inView(tester), reason: 'on row $index');
    }
    await _step(tester, 'D', _card(answered.first, 0));
    expect(_built(tester), _inView(tester), reason: 'on the first card');
  });

  // Ruling 3G-121 (the final review's lens B, I2): the results keep the
  // band's widget while its chips are the same, so an answer that collapses
  // its section, which builds the results again, builds its own chip again
  // and none of the 59 others (the screen's doc; Ruling 2J-11).
  testWidgets('on TV-low with 60 sections an answer builds its own chip again '
      'and no other, an answer that collapses its section included', (
    tester,
  ) async {
    final entries = _entries(60);
    final sources = await _pump(tester, entries: entries);
    await submitCheckQuery(tester);
    await tester.pump();
    expect(find.byType(SearchChipsBand), findsOneWidget);
    expect(_built(tester), contains(entries[1].name), reason: 'searching');

    // Each chip built again, by its key: its section's id.
    final rebuilt = <Key?>[];
    final previous = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      if (element.widget.runtimeType.toString() == '_Chip') {
        rebuilt.add(element.widget.key);
      }
    };
    addTearDown(() => debugOnRebuildDirtyWidget = previous);

    // An answer with hits: its section stands.
    sources.searchOf(entries[0]).answer([
      for (var n = 0; n < 10; n++) 'Dune ${entries[0].name} $n',
    ]);
    await tester.pump();
    expect(rebuilt, [
      ValueKey<String>(entries[0].id),
    ], reason: 'hits: ${rebuilt.length} chips built again');

    // An answer of none: its section collapses to its chip, and the results
    // are built again for the sections that stand.
    rebuilt.clear();
    sources.searchOf(entries[1]).answer(const []);
    await tester.pump();
    expect(
      _built(tester),
      isNot(contains(entries[1].name)),
      reason: 'the section collapsed',
    );
    expect(rebuilt, [
      ValueKey<String>(entries[1].id),
    ], reason: 'collapse: ${rebuilt.length} chips built again');
  });

  testWidgets("on TV-low the anchor's correction and the kept place hold over "
      'the lazy list', (tester) async {
    // The anchor (Ruling 3G-89) and 3G-15a's kept place count the list's
    // extents, not what it has built: a section above the view, not built,
    // leaving the list moves nothing in view, and a tab away and back puts
    // the list at its offset, nothing built past the view, focus on its card.
    // On the app's real router, as the return's cases have it.
    final entries = _entries(8);
    final sources = FakeSearchSources();
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      location: '/search',
      overrides: [
        ...searchOverrides(
          sources: sources,
          views: Stream.value(viewOf(entries)),
          limits: _wide,
          facts: tvLowFacts,
        ),
        searchHistoryProvider.overrideWith(() => _History(const [])),
        KeylessTmdb().override,
        gridSourceProvider.overrideWith((ref, target) => FakeGridSource()),
        heldSearch,
      ],
    );
    await tester.pump();
    // S0 runs again above the rest.
    await _holdLanded(tester, entries, again: {0});
    expectFocus('search-field');
    // Down the sections from the provider pill, S0's searching slot passed
    // over: the field's Down enters the letter grid since plan 3T, and the
    // pill's is the results' entry (Ruling 3T-8).
    await _toScope(tester);
    for (var index = 1; index <= 4; index++) {
      await _step(tester, 'D', _card(entries[index], 0));
    }
    await _step(tester, 'R', _card(entries[4], 1));
    expect(_built(tester), isNot(contains('S0')));
    expect(_built(tester), _inView(tester));
    final top = tester.getRect(_slot(entries[4].id)).top;
    final extent = _slotOf(tester, entries[4]).extent;
    final pixels = _position(tester).pixels;

    // S0 answers none and leaves the list, above the view: the list moves up
    // by its slot, and S4 stays where it was.
    await _holdLanded(
      tester,
      entries,
      changed: {entries[0]: heldSection(entries[0], SearchSectionStatus.none)},
    );
    await tester.pumpAndSettle();
    expect(_position(tester).pixels, pixels - extent, reason: 'corrected');
    expect(tester.getRect(_slot(entries[4].id)).top, top, reason: 'anchored');
    expectFocus(_card(entries[4], 1));
    expect(_built(tester), _inView(tester), reason: 'after the correction');
    final kept = _position(tester).pixels;
    final built = _built(tester);

    // A tab away and back.
    app.container.read(appNavigatorProvider).goTab(AppDestination.home);
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen, skipOffstage: false), findsNothing);
    app.container.read(appNavigatorProvider).goTab(AppDestination.search);
    await tester.pumpAndSettle();
    expect(_position(tester).pixels, kept, reason: 'the kept place');
    expect(_built(tester), built, reason: 'none past the view');
    expect(tester.getRect(_slot(entries[4].id)).top, top);
    expectFocus(_card(entries[4], 1));
  });

  // The review of 3I-6, by the program lead's word on plan 3I: what somebody
  // has focused stays where it is. With one section the list is too short to
  // scroll as far as the box is high.
  for (final (device, facts) in [
    ('TV-low', tvLowFacts),
    ('a 4 GB TV', tvMidFacts),
  ]) {
    for (final count in [1, 3]) {
      testWidgets('on $device a check that comes in above the first of $count '
          'leaves its focused card where it is, and so do presses along it '
          'and a page over it; entered again it goes by its own rule', (
        tester,
      ) async {
        final checks = FakeSearchHostChecks();
        final sections = _entries(count);
        final first = sections.first;
        final needing = skyEntry('com.c0', name: 'C0');
        final sources = await _pump(
          tester,
          entries: [...sections, needing],
          facts: facts,
          checks: checks,
        );
        // C0 searches on.
        await _search(tester, sources, answer: sections, titles: 3);
        await _toScope(tester);
        await _step(tester, 'D', _card(first, 0));
        final position = _position(tester);
        expect(position.pixels, 0, reason: 'at its start');
        final place = _rectOf(tester, _card(first, 0));

        // C0 ends on its site's check: the box lands above the sections, in
        // the same frame.
        sources
            .searchOf(needing)
            .fail(ExtensionNeedsPerson(needing.plugin, _host(0)));
        checks
          ..put(hostCheckOf(_host(0), [needing]))
          ..emit();
        await tester.pumpAndSettle();
        final box = tester.getSize(findCheckSection(skipOffstage: false));
        expect(position.pixels, box.height + 16);
        expectFocus(_card(first, 0));
        expect(_rectOf(tester, _card(first, 0)), place);
        await _step(tester, 'R', _card(first, 1));
        expect(_rectOf(tester, _card(first, 1)).top, place.top);
        await _step(tester, 'L', _card(first, 0));
        expect(_rectOf(tester, _card(first, 0)), place);

        // A page over Search, and back.
        final navigator = Navigator.of(
          tester.element(find.byType(SearchScreen)),
        );
        final over = navigator.push<void>(
          PageRouteBuilder(
            pageBuilder: (_, _, _) =>
                const Focus(autofocus: true, child: SizedBox.expand()),
          ),
        );
        await tester.pumpAndSettle();
        expect(focusedStopId(), isNull);
        navigator.pop();
        await tester.pumpAndSettle();
        await over;
        expectFocus(_card(first, 0));
        expect(_rectOf(tester, _card(first, 0)), place);

        // Up into the box, which brings the list to its start, as at any time;
        // Down again, and the section goes by its own rule.
        await _step(tester, 'U', 'search-checks.verify');
        expect(position.pixels, 0);
        await _step(tester, 'D', _card(first, 0));
        final slot = _slotOf(tester, first);
        expect(
          position.pixels,
          _revealed(position, first: slot.first, extent: slot.extent, index: 0),
        );
      });
    }
  }

  testWidgets("Down into a section not built jumps the list to the reveal's "
      'place and enters it on its remembered card, else its first, and a 4 GB '
      'TV lands on the same card with the list in the same place', (
    tester,
  ) async {
    final landings = <DeviceFacts, List<(String?, double)>>{};
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final tvLow = facts == tvLowFacts;
      final when = tvLow ? 'TV-low' : 'a 4 GB TV';
      // S1 and S3 run again, with no stop: S2 lies two slots below S0.
      final entries = _entries(8);
      await _pump(tester, entries: entries, facts: facts, held: true);
      await _holdLanded(tester, entries, again: {1, 3});
      final position = _position(tester);
      final (:first, :extent) = _slotOf(tester, entries[0]);
      // The reveal's place is U3's keyline (Ruling 3T-13(e)): the slot's top
      // on the view's top, and the list's start for S0.
      double revealed(int index) =>
          _revealed(position, first: first, extent: extent, index: index);
      final walk = landings[facts] = [];

      // From the provider pill: the field's Down enters the grid (Rulings 3T-2
      // and 3T-8).
      await _toScope(tester);
      await _step(tester, 'D', _card(entries[0], 0));
      expect(position.pixels, 0, reason: when);
      // TV-low hasn't built S2, below the view; a 4 GB TV holds it in its
      // cache, and its engine enters it.
      expect(_built(tester).contains('S2'), !tvLow, reason: when);
      await _step(tester, 'D', _card(entries[2], 0));
      expect(position.pixels, revealed(2), reason: '$when: S2 on its first');
      walk.add(_landing(tester));

      await _step(tester, 'R', _card(entries[2], 1));
      await _step(tester, 'R', _card(entries[2], 2));
      await _step(tester, 'R', _card(entries[2], 3));
      // S2's top on the view's top, U3's keyline, leaves S0's slot ending
      // where a 4 GB TV's cache begins, a slot above the view: neither class
      // holds it now, where 3G's centred S2 left it in that cache, and Up's
      // jump enters it on each (Ruling 3T-13(e)).
      expect(_built(tester), isNot(contains('S0')), reason: when);
      await _step(tester, 'U', _card(entries[0], 0));
      expect(position.pixels, revealed(0), reason: '$when: back on S0');
      walk.add(_landing(tester));

      expect(_built(tester).contains('S2'), !tvLow, reason: when);
      await _step(tester, 'D', _card(entries[2], 3));
      expect(position.pixels, revealed(2), reason: '$when: S2 remembered');
      walk.add(_landing(tester));
    }
    expect(landings[tvLowFacts], landings[tvMidFacts]);
  });

  testWidgets('the jump draws no frame with the list anywhere else', (
    tester,
  ) async {
    final entries = _entries(8);
    await _pump(tester, entries: entries, held: true);
    await _holdLanded(tester, entries, again: {1, 3});
    final position = _position(tester);
    final (:first, :extent) = _slotOf(tester, entries[0]);
    // The reveal's places, U3's keyline (Ruling 3T-13(e)): S2's top on the
    // view's top, and the list's start for S0.
    final s2 = _revealed(position, first: first, extent: extent, index: 2);
    final s0 = _revealed(position, first: first, extent: extent, index: 0);
    // From the provider pill: the field's Down enters the grid (Rulings 3T-2
    // and 3T-8).
    await _toScope(tester);
    await _step(tester, 'D', _card(entries[0], 0));

    // Down into S2, which TV-low hasn't built.
    expect(_built(tester), isNot(contains('S2')));
    var moves = await _moves(tester, () => press(tester, 'D'));
    expectFocus(_card(entries[2], 0));
    expect(moves, isNotEmpty);
    expect(moves.toSet(), {s2}, reason: 'down: $moves');

    // Up into S0, gone from the build, from S2's fourth card.
    await _step(tester, 'R', _card(entries[2], 1));
    await _step(tester, 'R', _card(entries[2], 2));
    await _step(tester, 'R', _card(entries[2], 3));
    expect(_built(tester), isNot(contains('S0')));
    moves = await _moves(tester, () => press(tester, 'U'));
    expectFocus(_card(entries[0], 0));
    expect(moves.toSet(), {s0}, reason: 'up: $moves');

    // And down again, onto S2's remembered card.
    moves = await _moves(tester, () => press(tester, 'D'));
    expectFocus(_card(entries[2], 3));
    expect(moves.toSet(), {s2}, reason: 'down again: $moves');
  });

  // Plan 3T (Rulings 3T-17 and 3T-51): search_dpad_hold_test's end stops on a
  // TV, which its device run fails on any other. Seven sections of 20 hits,
  // focus put on the first section's first card as the suite puts it
  // (focusStop). Right held 19 repeats is twenty moves: the section's 20
  // cards, then its View all tile, since every section with hits ends in
  // one. Down held from the tile by holdEnds' count on a TV, 5 repeats, is
  // six: each onto the next section's first card, the entry rule's, a jump
  // on TV-low. Each key event is drawn as a remote's come, two frames apart,
  // and where focus landed is read after it.
  testWidgets('Right held 19 repeats from the first card ends on the first '
      "section's View all tile, and Down held 5 repeats from there on the "
      "seventh section's first card, every press moving", (tester) async {
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final when = facts == tvLowFacts ? 'TV-low' : 'a 4 GB TV';
      final entries = _entries(7);
      final sources = await _pump(tester, entries: entries, facts: facts);
      await _search(tester, sources, answer: entries, titles: 20);
      await _focusStop(tester, _card(entries[0], 0));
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
        for (var j = 1; j < 20; j++) _card(entries[0], j),
        _end(entries[0]),
      ], reason: '$when: Right, press by press');
      landed.clear();
      await hold(
        tester,
        'D',
        repeats: holdEnds.tv.downRepeats,
        initialDelay: const Duration(milliseconds: 400),
        wait: drawn,
      );
      expect(landed, [
        for (var k = 1; k < 7; k++) _card(entries[k], 0),
      ], reason: '$when: Down, press by press');
      await tester.pumpAndSettle();
      expectFocus(_card(entries[6], 0));
    }
  });

  // Plan 3T (Ruling 3T-53): search_dpad_hold_test's ten OKs on a TV of each
  // class, over results held for the query with the recent the suite plants
  // in the history, the query and five a's, which each text the OKs make
  // holds as the panel's one row. The query is confirmed as the suite
  // confirms it, through the field's entry, and the results held at a place
  // of their own. Each key is sent as the suite sends it, then one frame is
  // drawn, the first built after it: the frame the suite times. OK 1's starts
  // the edit's panel over the held results: the field draws the new text,
  // the panel's row is mounted, and the results are offstage. Every frame
  // after it keeps the panel over the results, through OKs 2 to 5, the walk
  // to Backspace and Backspaces 1 to 4. Backspace 5's, the query's text
  // again, ends it: the field draws the query, and the results are back
  // onstage at their place.
  testWidgets("the hold suite's OKs over held results with the planted "
      "recent: OK 1's first frame starts the edit's panel over the results, "
      "and Backspace 5's first frame ends it, the results back at their "
      'place', (tester) async {
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final when = facts == tvLowFacts ? 'TV-low' : 'a 4 GB TV';
      // The query the TV's entry gives (_pump), and the recent the suite
      // plants after its hold.
      const query = 'dune';
      const planted = '${query}aaaaa';
      final entries = _entries(7);
      final sources = await _pump(
        tester,
        entries: entries,
        facts: facts,
        recents: const [planted, query],
      );
      // OK on the field: its entry's text, written into the field and
      // submitted, then every section's 20 hits.
      expectFocus('search-field');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      for (final entry in entries) {
        sources.searchOf(entry).answer([
          for (var n = 0; n < 20; n++) 'Dune ${entry.name} $n',
        ]);
      }
      await tester.pumpAndSettle();
      final state = ProviderScope.containerOf(
        tester.element(find.byType(SearchScreen)),
        listen: false,
      ).read(searchScreenControllerProvider);
      expect(
        (state.query, state.panel.text, state.shown.length),
        (query, query, 7),
        reason: '$when: the query held, the field its text',
      );
      // The list moved by focus, three sections down, then focus on the
      // grid's a, where the suite's OKs start.
      await _focusStop(tester, _card(entries[0], 0));
      for (var k = 1; k <= 3; k++) {
        await _step(tester, 'D', _card(entries[k], 0));
      }
      await _focusStop(tester, 'search-grid.a');
      final offset = _position(tester).pixels;
      final inView = _inView(tester);
      expect(offset, greaterThan(0), reason: '$when: the list moved');
      expect(findStop('search-panel.recent.0'), findsNothing);

      // What each frame drew from OK 1's on: the panel's row, and the
      // results onstage.
      final frames = <({bool row, bool results})>[];
      var noting = true;
      addTearDown(() => noting = false);
      tester.binding.addPersistentFrameCallback((_) {
        if (!noting) return;
        frames.add((
          row: findStop('search-panel.recent.0').evaluate().isNotEmpty,
          results: _sectionsView.evaluate().isNotEmpty,
        ));
      });
      // OK as the suite sends it, then the first frame built after it.
      Future<void> ok() async {
        await tester.sendKeyEvent(
          LogicalKeyboardKey.select,
          platform: 'android',
          physicalKey: PhysicalKeyboardKey.enter,
        );
        await tester.pump();
      }

      // The text the field's render object holds: what the frame drew.
      String drawn() => tester
          .state<EditableTextState>(find.byType(EditableText))
          .renderEditable
          .text!
          .toPlainText();

      await ok();
      expect(frames, [
        (row: true, results: false),
      ], reason: "$when: OK 1's first frame starts the edit's panel");
      expect(drawn(), '${query}a', reason: "$when: OK 1's first frame");
      expect(
        find.byKey(
          const ValueKey<String>('search-sections'),
          skipOffstage: false,
        ),
        findsOneWidget,
        reason: '$when: the results built still, offstage',
      );
      await tester.pumpAndSettle();
      for (var k = 2; k <= 5; k++) {
        await ok();
        expect(drawn(), '$query${'a' * k}', reason: '$when: OK $k');
        await tester.pumpAndSettle();
      }
      await press(tester, letterGridPath('a', 'backspace'));
      await tester.pumpAndSettle();
      expectFocus('search-grid.backspace');
      for (var k = 1; k <= 4; k++) {
        await ok();
        expect(
          drawn(),
          '$query${'a' * (5 - k)}',
          reason: '$when: Backspace $k',
        );
        await tester.pumpAndSettle();
      }
      final kept = frames.length;
      await ok();
      noting = false;
      expect(
        frames.take(kept),
        everyElement((row: true, results: false)),
        reason:
            '$when: the panel over the results in every frame from OK 1 to '
            'Backspace 4',
      );
      expect(frames.skip(kept), [
        (row: false, results: true),
      ], reason: "$when: Backspace 5's first frame ends the edit's panel");
      expect(drawn(), query, reason: "$when: Backspace 5's first frame");
      expect(
        _position(tester).pixels,
        offset,
        reason: '$when: the results back at their place',
      );
      expect(_inView(tester), inView, reason: '$when: the same sections');
    }
  });

  testWidgets("a TV of another class keeps the framework's cache extent", (
    tester,
  ) async {
    // Ruling 3G-68 (1): one section past each edge (2J's), on every device
    // but TV-low, which alone gets 0 and the list that builds nothing past
    // the view.
    for (final (facts, preset, device) in [
      (tvMidFacts, FormFactorPreset.tv, 'a 4 GB TV'),
      (homePhoneFacts, FormFactorPreset.phonePortrait, 'a 4 GB phone'),
      (phoneLowFacts, FormFactorPreset.phonePortrait, 'a 1 GB phone'),
      (_desktopFacts, FormFactorPreset.desktop, 'a desktop'),
      (tvLowFacts, FormFactorPreset.tv, 'TV-low'),
    ]) {
      final tvLow = facts == tvLowFacts;
      final entries = _entries(4);
      final sources = await _pump(
        tester,
        entries: entries,
        facts: facts,
        preset: preset,
      );
      await _search(tester, sources, answer: entries);
      final extent = tester.getSize(_slot(entries.first.id)).height;
      final view = tester.widget<CustomScrollView>(_sectionsView);
      expect(
        view.scrollCacheExtent,
        ScrollCacheExtent.pixels(tvLow ? 0 : extent),
        reason: device,
      );
      expect(
        find.byType(LazyFixedExtentList, skipOffstage: false),
        tvLow ? findsOneWidget : findsNothing,
        reason: device,
      );
      expect(
        find.byType(SliverFixedExtentList, skipOffstage: false),
        tvLow ? findsNothing : findsOneWidget,
        reason: device,
      );
    }
  });

  testWidgets("a TV's order: the field, the grid, the pills, the chips' Retry "
      'stops, the check section, then the sections, each row ending on its end '
      'tile', (tester) async {
    // Ruling 3G-68 (4), on a TV of each class, with the check section of plan
    // 3I (decision 13; TVN-15): it is entered from above on its Verify, with
    // the chevron to its right, and from below where it was left. Since plan
    // 3T U3's order leads it (Ruling 3T-8): the field's Down enters the letter
    // grid, a pill's the results, and Up out of the results lands on the
    // pills, never the field.
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final checks = FakeSearchHostChecks();
      final answered = _entries(2);
      final failed = skyEntry('com.f', name: 'F');
      final needing = _entries(12, prefix: 'c');
      for (final (index, entry) in needing.indexed) {
        checks.put(hostCheckOf(_host(index), [entry]));
      }
      final sources = await _pump(
        tester,
        entries: [...answered, failed, ...needing],
        facts: facts,
        checks: checks,
      );
      await _search(
        tester,
        sources,
        answer: answered,
        needing: needing,
        timedOut: [failed],
        // One more than a row has in sight, so each has its end tile.
        titles: 7,
      );
      final [a, b] = answered;
      expectFocus('search-field');

      // Down: the field into the grid, on a, and Up back (Ruling 3T-8). Then
      // from the provider pill: the chips' one Retry stop, as a chip whose site
      // needs you has none, the closed check section on Verify and its chevron,
      // then each section along its row to its end tile.
      await _step(tester, 'D', 'search-grid.a');
      await _step(tester, 'U', 'search-field');
      await _toScope(tester);
      await _step(tester, 'D', _chip(failed));
      await _step(tester, 'R', _chip(failed));
      await _step(tester, 'D', 'search-checks.verify');
      await _step(tester, 'R', 'search-checks.sites');
      await _step(tester, 'R', 'search-checks.sites');
      for (final entry in [a, b]) {
        await _step(tester, 'D', _card(entry, 0));
        for (var n = 1; n < 7; n++) {
          await _step(tester, 'R', _card(entry, n));
        }
        await _step(tester, 'R', _end(entry));
        await _step(tester, 'R', _end(entry));
      }
      final position = _position(tester);
      final pixels = position.pixels;
      await _step(tester, 'D', _end(b));
      expect(position.pixels, pixels, reason: 'nothing below the last');

      // Up: back by the same order, each group on the stop it was left on,
      // and out of the chips to the pills (Ruling 3T-8).
      await _step(tester, 'U', _end(a));
      await _step(tester, 'U', 'search-checks.sites');
      await _step(tester, 'L', 'search-checks.verify');
      await _step(tester, 'U', _chip(failed));
      await _step(tester, 'U', 'search-provider');

      // Open: from either stop of its first line down each site's row, then
      // the sections, and back up the same way, the first row's Up on Verify.
      await _openChecks(tester);
      for (var index = 0; index < needing.length; index++) {
        await _step(tester, 'D', 'search-checks.$index');
      }
      await _step(tester, 'D', _end(a));
      for (var index = needing.length - 1; index >= 0; index--) {
        await _step(tester, 'U', 'search-checks.$index');
      }
      await _step(tester, 'U', 'search-checks.verify');
      await _step(tester, 'D', 'search-checks.0');
      await _step(tester, 'U', 'search-checks.verify');
      await _step(tester, 'U', _chip(failed));
      await _step(tester, 'U', 'search-provider');
    }

    // With no check section, Up from the first section with hits goes to the
    // chips' Retry stops, though the band lies out of view above three
    // sections that run again (3G-12a's concern 3), then to the pills (Ruling
    // 3T-8).
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final when = facts == tvLowFacts ? 'TV-low' : 'a 4 GB TV';
      final entries = _entries(5);
      final a = entries[3];
      final failed = skyEntry('com.f', name: 'F');
      await _pump(
        tester,
        entries: [...entries, failed],
        facts: facts,
        held: true,
      );
      await _holdLanded(
        tester,
        [...entries, failed],
        again: {0, 1, 2},
        changed: {failed: _timedOutOf(failed)},
        hits: 3,
      );
      expectFocus('search-field');
      await _toScope(tester);
      await _step(tester, 'D', _chip(failed));
      await _step(tester, 'D', _card(a, 0));
      expect(
        tester.getRect(findStop(_chip(failed), skipOffstage: false)).bottom,
        lessThanOrEqualTo(_view(tester).top),
        reason: '$when: the band out of view',
      );
      await _step(tester, 'U', _chip(failed));
      await _step(tester, 'U', 'search-provider');
    }
  });

  testWidgets("the idle body's recents and suggestions are stops on a TV", (
    tester,
  ) async {
    final tmdb = KeyedTmdb();
    await _pump(
      tester,
      entries: _entries(2),
      recents: const ['nimbus drift', 'quartz bay', 'nimble fox'],
      tmdb: tmdb,
    );
    expectFocus('search-field');
    // Before a query the panel is the body (Ruling 3G-95): the recents, in
    // the results column, entered from the provider pill above it, as the
    // field's Down enters the grid (Rulings 3T-2 and 3T-8).
    await _toScope(tester);
    await _step(tester, 'D', 'search-panel.recent.0');
    await _step(tester, 'R', 'search-panel.recent.0.remove');
    await _step(tester, 'L', 'search-panel.recent.0');
    await _step(tester, 'D', 'search-panel.recent.1');
    await _step(tester, 'D', 'search-panel.recent.2');
    // The Clear row ends the recents on a TV, and the heading has no Clear
    // (Ruling 3T-9).
    await _step(tester, 'D', 'search-panel.clear');
    await _step(tester, 'U', 'search-panel.recent.2');
    await _step(tester, 'U', 'search-panel.recent.1');
    await _step(tester, 'U', 'search-panel.recent.0');
    // Up from the panel's top lands on the pills, never the field (Ruling
    // 3T-8).
    await _step(tester, 'U', 'search-provider');

    // Text in the field, as a fill writes it, the field's text and the
    // controller's (`search_panel.dart`): the recents that match it, then its
    // suggestions.
    tmdb.titles(const ['Nimbus Rising', 'Nimrod Gate']);
    tester.widget<EditableText>(find.byType(EditableText)).controller.text =
        'nim';
    ProviderScope.containerOf(
      tester.element(find.byType(SearchScreen)),
      listen: false,
    ).read(searchScreenControllerProvider.notifier).setText('nim');
    await tester.pump(kSearchSuggestionDelay);
    await tester.pump();
    await tester.pump();
    for (final stop in [
      'search-panel.recent.0',
      'search-panel.recent.1',
      'search-panel.clear',
      'search-panel.suggestion.0',
      'search-panel.suggestion.1',
    ]) {
      expect(findStop(stop), findsOneWidget, reason: stop);
    }
    expect(findStop('search-panel.recent.2'), findsNothing);
    // From the provider pill again, past the field's ×, which its text shows
    // (Rulings 3T-2 and 3T-8): the recents, the Clear row, then the
    // suggestions (Ruling 3T-9).
    await _focusStop(tester, 'search-provider');
    await _step(tester, 'D', 'search-panel.recent.0');
    await _step(tester, 'D', 'search-panel.recent.1');
    await _step(tester, 'D', 'search-panel.clear');
    await _step(tester, 'D', 'search-panel.suggestion.0');
    await _step(tester, 'R', 'search-panel.suggestion.0.fill');
    await _step(tester, 'L', 'search-panel.suggestion.0');
    await _step(tester, 'D', 'search-panel.suggestion.1');
    await _step(tester, 'U', 'search-panel.suggestion.0');
    await _step(tester, 'U', 'search-panel.clear');
    await _step(tester, 'U', 'search-panel.recent.1');
  });

  testWidgets('Down skips searching sections to the next section with hits, '
      'on a TV of each class', (tester) async {
    // Ruling 3G-83: three sections that run again, with no stop, between two
    // with hits leave the next stop past what a 4 GB TV holds too. Two more
    // search below the last with hits.
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final when = facts == tvLowFacts ? 'TV-low' : 'a 4 GB TV';
      final entries = _entries(8);
      final [s0, _, _, _, s4, s5, s6, s7] = entries;
      await _pump(tester, entries: entries, facts: facts, held: true);
      await _holdLanded(
        tester,
        entries,
        again: {1, 2, 3},
        changed: {
          for (final entry in [s6, s7])
            entry: heldSection(entry, SearchSectionStatus.searching),
        },
      );
      final position = _position(tester);
      final (:first, :extent) = _slotOf(tester, s0);
      // The reveal's place is U3's keyline (Ruling 3T-13(e)): the slot's top
      // on the view's top, and the list's start for S0.
      double revealed(int index) =>
          _revealed(position, first: first, extent: extent, index: index);

      // From the provider pill: the field's Down enters the grid (Rulings 3T-2
      // and 3T-8).
      await _toScope(tester);
      await _step(tester, 'D', _card(s0, 0));
      expect(_built(tester), isNot(contains('S4')), reason: when);
      await _step(tester, 'D', _card(s4, 0));
      expect(position.pixels, revealed(4), reason: '$when: down past three');
      expect(_built(tester), isNot(contains('S0')), reason: when);
      await _step(tester, 'U', _card(s0, 0));
      expect(position.pixels, revealed(0), reason: '$when: up past three');
      await _step(tester, 'D', _card(s4, 0));
      await _step(tester, 'D', _card(s5, 0));
      // Below S5 only sections that search: no target, so focus stays and
      // the list doesn't move.
      final pixels = position.pixels;
      await _step(tester, 'D', _card(s5, 0));
      expect(position.pixels, pixels, reason: '$when: no target');
    }

    // From the bar too: three sections that run again above the first with
    // hits, and no chip's Retry or check section between. From the provider
    // pill, as the field's Down enters the grid, and back up to the pills,
    // never the field (Ruling 3T-8).
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final when = facts == tvLowFacts ? 'TV-low' : 'a 4 GB TV';
      final entries = _entries(5, prefix: 't');
      final [t0, _, _, t3, _] = entries;
      await _pump(tester, entries: entries, facts: facts, held: true);
      await _holdLanded(tester, entries, again: {0, 1, 2});
      final position = _position(tester);
      final (:first, :extent) = _slotOf(tester, t0);
      expectFocus('search-field');
      await _toScope(tester);
      expect(_built(tester), isNot(contains('T3')), reason: when);
      await _step(tester, 'D', _card(t3, 0));
      // T3's top on the view's top, U3's keyline (Ruling 3T-13(e)).
      expect(
        position.pixels,
        _revealed(position, first: first, extent: extent, index: 3),
        reason: '$when: from the provider pill',
      );
      // Up from the first with hits, with no check section and no Retry: the
      // pills.
      await _step(tester, 'U', 'search-provider');
    }
  });

  testWidgets("Down from the bar goes by a TV's order with the band or the "
      'check section above the view', (tester) async {
    // Ruling 3G-108 (1), on a TV of each class (3G-15b's review, I1). A
    // section times out, or fails for its host's check, while focus sits on
    // the bar with the list scrolled past the band and the check section: the
    // engine, which looks below the bar, would enter S3. The bar's stop is
    // the provider pill since plan 3T (`_backOnTheBar`), as the field's Down
    // enters the letter grid (Ruling 3T-8).
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final when = facts == tvLowFacts ? 'TV-low' : 'a 4 GB TV';

      // F's chip comes to offer Retry: the chips first.
      final failed = skyEntry('com.f', name: 'F');
      var ends = await _backOnTheBar(tester, facts: facts, extra: [failed]);
      await ends([_timedOutOf(failed)]);
      await tester.pumpAndSettle();
      expect(_aboveTheView(tester, _chip(failed)), isTrue, reason: when);
      await _step(tester, 'D', _chip(failed));
      expect(_aboveTheView(tester, _chip(failed)), isFalse, reason: when);

      // N fails for its host's check: its chip says so, with no Retry, and
      // the check section stands. The box, on its Verify.
      final needing = skyEntry('com.n', name: 'N');
      ends = await _backOnTheBar(tester, facts: facts, extra: [needing]);
      await ends([_needingOf(needing)], [_checkOf(0, needing)]);
      await tester.pumpAndSettle();
      expect(
        findStop(_chip(needing), skipOffstage: false),
        findsNothing,
        reason: '$when: no Retry',
      );
      const verify = 'search-checks.verify';
      expect(_aboveTheView(tester, verify), isTrue, reason: when);
      await _step(tester, 'D', verify);
      expect(_aboveTheView(tester, verify), isFalse, reason: when);

      // F times out as well: the chips, then the box.
      ends = await _backOnTheBar(
        tester,
        facts: facts,
        extra: [failed, needing],
      );
      await ends(
        [_timedOutOf(failed), _needingOf(needing)],
        [_checkOf(0, needing)],
      );
      await tester.pumpAndSettle();
      expect(_aboveTheView(tester, _chip(failed)), isTrue, reason: when);
      await _step(tester, 'D', _chip(failed));
      await _step(tester, 'D', verify);
    }
  });

  testWidgets('Down from the bar enters the first section with hits where '
      'TV-low does, on a TV of each class', (tester) async {
    // Ruling 3G-108 (2) (3G-15b's review, I2, probe H): T1, running again,
    // answers above the view while focus sits on the bar. TV-low hasn't built
    // it; a 4 GB TV holds it in its cache above the view, where the engine,
    // which looks below the bar, would miss it and enter T3. Since plan 3T Down
    // into T3 puts its top on the view's top, U3's keyline (Ruling 3T-13(e)),
    // so a 4 GB TV's cache holds the one slot above, T2's, where 3G's centred
    // T3 left T1's in it too: T2 answers here.
    final landings = <DeviceFacts, (String?, double)>{};
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final tvLow = facts == tvLowFacts;
      final when = tvLow ? 'TV-low' : 'a 4 GB TV';
      final entries = _entries(6, prefix: 't');
      final [t0, _, t2, t3, _, _] = entries;
      await _pump(tester, entries: entries, facts: facts, held: true);
      await _holdLanded(tester, entries, again: {0, 1, 2});
      final position = _position(tester);
      final (:first, :extent) = _slotOf(tester, t0);
      // From the provider pill, and back up to the pills, never the field: the
      // field's Down enters the letter grid (Ruling 3T-8).
      await _toScope(tester);
      await _step(tester, 'D', _card(t3, 0));
      await _step(tester, 'U', 'search-provider');
      await _holdLanded(tester, entries, again: {0, 1});
      await tester.pumpAndSettle();
      expect(_inView(tester), isNot(contains('T2')), reason: when);
      expect(_built(tester).contains('T2'), !tvLow, reason: when);
      await _step(tester, 'D', _card(t2, 0));
      // T2's top on the view's top, U3's keyline (Ruling 3T-13(e)).
      expect(
        position.pixels,
        _revealed(position, first: first, extent: extent, index: 2),
        reason: when,
      );
      landings[facts] = _landing(tester);
    }
    expect(landings[tvLowFacts], landings[tvMidFacts]);
  });

  testWidgets("Down from the bar's pills hands on to the entry rule: from the "
      'provider pill into the first section with hits, which TV-low has not '
      'built', (tester) async {
    // 3G-15b's review, M3 (probe H's state): the bar's Focus round the pills
    // is a hook of its own, beside the field's. Since plan 3T a TV's bar has
    // no search button (Ruling 3T-7): Right from the field reaches the scope
    // pill. And the field's Down enters the letter grid, so the pills' alone
    // hands on to the entry rule, and Up from the results lands on the pills,
    // never the field (Ruling 3T-8).
    final entries = _entries(6, prefix: 't');
    final [t0, t1, _, t3, _, _] = entries;
    await _pump(tester, entries: entries, held: true);
    await _holdLanded(tester, entries, again: {0, 1, 2});
    final position = _position(tester);
    final (:first, :extent) = _slotOf(tester, t0);
    await _toScope(tester);
    await _step(tester, 'D', _card(t3, 0));
    await _step(tester, 'U', 'search-provider');
    await _holdLanded(tester, entries, again: {0, 2});
    await tester.pumpAndSettle();
    expect(_built(tester), isNot(contains('T1')));
    await _step(tester, 'D', _card(t1, 0));
    // T1's top on the view's top, U3's keyline (Ruling 3T-13(e)).
    expect(
      position.pixels,
      _revealed(position, first: first, extent: extent, index: 1),
    );
  });

  testWidgets('off a TV, Down from the bar is the engine\'s: on a desktop '
      'with keys, Down in the field and on a pill goes to a chip and leaves the '
      'list in place', (tester) async {
    // 3G-15b's review, M3 (probe G): both of the bar's hooks are a TV's
    // alone. T3, the first section with hits, lies past what the desktop's
    // list has built, where a TV's entry rule would jump.
    final entries = _entries(5, prefix: 't');
    await _pump(
      tester,
      entries: entries,
      facts: _desktopFacts,
      preset: FormFactorPreset.desktop,
      held: true,
    );
    await _holdLanded(tester, entries, again: {0, 1, 2});
    final position = _position(tester);
    expect(_built(tester), isNot(contains('T3')));
    await tester.tap(find.byType(EditableText));
    await tester.pumpAndSettle();
    expectFocus('search-field');
    // T3's chip is the first that has titles to go to (plan 3I, decision 9).
    await _step(tester, 'D', searchChipStop(entries[3].id));
    expect(position.pixels, 0, reason: 'Down in the field');

    final context = tester.element(find.byType(SearchScreen));
    expect(
      FocusEngine.of(context)
          .focusStop(FocusMemory.routeKeyOf(context), 'search-provider'),
      isTrue,
    );
    await tester.pump();
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expect(focusedStopId(), startsWith('search-chips.'));
    expect(position.pixels, 0, reason: 'Down on the pill');
  });

  testWidgets("the jump stays within the list's extents: Down past six "
      'searching sections into the last section ends at the end, and Up back '
      'at the start, with no frame past them, on a TV of each class', (
    tester,
  ) async {
    // 3G-15b's review, M3 (probe D): the reveal's place lies past the end
    // for S7. A 4 GB TV's glide ends at the extents, so TV-low's jump lands
    // there too (Ruling 3G-106). Since plan 3T the place is U3's keyline
    // (Ruling 3T-13(e)), the slot's top on the view's top, where 3G's was the
    // slot centred, which lay before the start for S0 too: S0's slot lies
    // whole in the view from the list's start, its place.
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final when = facts == tvLowFacts ? 'TV-low' : 'a 4 GB TV';
      final entries = _entries(8);
      final [s0, _, _, _, _, _, _, s7] = entries;
      await _pump(tester, entries: entries, facts: facts, held: true);
      await _holdLanded(tester, entries, again: {1, 2, 3, 4, 5, 6});
      final position = _position(tester);
      final (:first, :extent) = _slotOf(tester, s0);
      double top(int index) => first + index * extent;
      // From the provider pill: the field's Down enters the grid (Rulings 3T-2
      // and 3T-8).
      await _toScope(tester);
      await _step(tester, 'D', _card(s0, 0));
      final start = position.minScrollExtent;
      final end = position.maxScrollExtent;
      expect(top(7), greaterThan(end), reason: when);
      expect(
        top(0) + extent,
        lessThanOrEqualTo(position.viewportDimension),
        reason: when,
      );
      expect(
        _revealed(position, first: first, extent: extent, index: 0),
        start,
        reason: when,
      );

      var moves = await _moves(tester, () => press(tester, 'D'));
      expectFocus(_card(s7, 0));
      expect(moves, isNotEmpty, reason: when);
      expect(moves.toSet(), {end}, reason: '$when, down: $moves');

      moves = await _moves(tester, () => press(tester, 'U'));
      expectFocus(_card(s0, 0));
      expect(moves, isNotEmpty, reason: when);
      expect(moves.toSet(), {start}, reason: '$when, up: $moves');
    }
  });

  testWidgets('with a cleared row ahead of a live one, Down from the live '
      "row's stop goes into the first section with hits, which TV-low has not "
      'built', (tester) async {
    // 3G-15b's review, M1, on a TV of each class. h0 clears, and its row has
    // no stop from then on, while c0's section is asked again. So the live
    // row's stop, `search-checks.1`, is the last check stop
    // ([searchCheckStops]), and S0 and S1, which run again, lie between it and
    // S2.
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final when = facts == tvLowFacts ? 'TV-low' : 'a 4 GB TV';
      final timedOut = _entries(2, prefix: 'f');
      final needing = _entries(2, prefix: 'c');
      final sections = _entries(3);
      final s2 = sections.last;
      final all = [...sections, ...timedOut, ...needing];
      await _pump(tester, entries: all, facts: facts, held: true);
      Future<void> holds({required bool cleared}) => _holdLanded(
        tester,
        all,
        again: {0, 1},
        changed: {
          for (final entry in timedOut) entry: _timedOutOf(entry),
          for (final entry in needing) entry: _needingOf(entry),
          if (cleared)
            needing.first: heldSection(
              needing.first,
              SearchSectionStatus.searching,
            ),
        },
        checks: [
          _checkOf(
            0,
            needing.first,
            cleared ? HostCheckState.cleared : HostCheckState.needsPerson,
          ),
          _checkOf(1, needing.last),
        ],
        checksOpen: true,
        hits: 3,
      );
      await holds(cleared: false);
      expectFocus('search-field');
      await _focusStop(tester, 'search-checks.0');

      // h0 clears, and c0's section is asked again. The next row's Verify
      // takes the focus of the one that goes.
      await holds(cleared: true);
      await tester.pumpAndSettle();
      expect(_rows(tester), [
        (_host(0), HostCheckState.cleared),
        (_host(1), HostCheckState.needsPerson),
      ], reason: when);
      expect(
        findStop('search-checks.0', skipOffstage: false),
        findsNothing,
        reason: when,
      );
      expectFocus('search-checks.1');

      expect(_built(tester), isNot(contains('S2')), reason: when);
      await _step(tester, 'D', _card(s2, 0));
    }
  });

  testWidgets('rows that have no stop are read with Down on its way through '
      'the check section, and Up is one press from the first stop to its '
      'line, then the chips, on the chip they were left on', (tester) async {
    // Plan 3I, decision 13, on a TV of each class: h0 to h10 cleared, so the
    // live row's stop, `search-checks.11`, is the first of the rows', far
    // below the view of them. Down moves the rows, not focus, until it is
    // near. Back up from S2 the list stands past the band, which the engine
    // would miss out of view (Task 3G-12a's concern 3).
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final when = facts == tvLowFacts ? 'TV-low' : 'a 4 GB TV';
      final checks = FakeSearchHostChecks();
      final timedOut = _entries(2, prefix: 'f');
      final needing = _entries(12, prefix: 'c');
      for (final (index, entry) in needing.indexed) {
        checks.put(
          hostCheckOf(
            _host(index),
            [entry],
            state: index < 11
                ? HostCheckState.cleared
                : HostCheckState.needsPerson,
          ),
        );
      }
      final sections = _entries(3);
      final s2 = sections.last;
      final sources = await _pump(
        tester,
        entries: [...timedOut, ...sections, ...needing],
        facts: facts,
        checks: checks,
      );
      await _search(
        tester,
        sources,
        answer: [...sections, ...needing.take(11)],
        needing: const [],
        timedOut: [...timedOut, needing.last],
        titles: 3,
      );
      await tester.pumpAndSettle();
      expectFocus('search-field');

      // The chips, left on their second; the box, on Verify; its rows shown.
      // Opened, the row that needs you is the first: closed and opened by the
      // next search's order it would stay so, so it is opened while h11 is
      // being checked, and needs you from then on.
      checks
        ..put(
          hostCheckOf(_host(11), [
            needing.last,
          ], state: HostCheckState.checking),
        )
        ..emit();
      await tester.pumpAndSettle();
      await _openChecks(tester);
      checks
        ..put(hostCheckOf(_host(11), [needing.last]))
        ..emit();
      await tester.pumpAndSettle();
      expect(_rows(tester).last, (
        _host(11),
        HostCheckState.needsPerson,
      ), reason: when);
      await _step(tester, 'U', _chip(timedOut.first));
      await _step(tester, 'R', _chip(timedOut.last));
      await _step(tester, 'D', 'search-checks.verify');

      var reads = 0;
      while (true) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
        if (focusedStopId() == 'search-checks.11') break;
        expectFocus('search-checks.verify');
        expect(++reads, lessThan(12), reason: '$when: it gets there');
      }
      expect(reads, greaterThan(0), reason: '$when: the rows between are read');
      await _step(tester, 'D', _card(sections.first, 0));
      await _step(tester, 'D', _card(sections[1], 0));
      await _step(tester, 'D', _card(s2, 0));
      await _step(tester, 'U', _card(sections[1], 0));
      await _step(tester, 'U', _card(sections.first, 0));
      await _step(tester, 'U', 'search-checks.11');
      await _step(tester, 'U', 'search-checks.verify');
      await _step(tester, 'U', _chip(timedOut.last));
    }
  });

  testWidgets('Down from the bar enters the first section with hits when it '
      'lies partly above the view, on a TV of each class', (tester) async {
    // Ruling 3G-112 (3G-15b's re-review, N1, probes J and J2). Down into T3
    // centres it, and Up back to the bar leaves the list there; then T2
    // answers, its slot partly above the view, built on each class. Its first
    // card starts above the bar's stop, where the engine, which takes only a
    // box whose top lies below that of the stop it leaves, would miss it and
    // enter T3. The bar's stop is the provider pill, as the field's Down enters
    // the grid since plan 3T (Rulings 3T-2 and 3T-8), and Up from the results
    // goes back to the stop the bar left, that pill. Since plan 3T the
    // reveal's place is U3's keyline (Ruling 3T-13(e)): Down into T3 puts its
    // top on the view's top, which leaves T2 wholly above the view, so the
    // list is put back where 3G's centred reveal put T3, T2's slot partly
    // above the view; and T2 is entered with its top on the view's top.
    final landings = <DeviceFacts, (String?, double)>{};
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final when = facts == tvLowFacts ? 'TV-low' : 'a 4 GB TV';
      final entries = _entries(6, prefix: 't');
      final [t0, _, t2, t3, _, _] = entries;
      await _pump(tester, entries: entries, facts: facts, held: true);
      await _holdLanded(tester, entries, again: {0, 1, 2});
      final position = _position(tester);
      final (:first, :extent) = _slotOf(tester, t0);
      final keyline = _revealed(
        position,
        first: first,
        extent: extent,
        index: 2,
      );
      await _toScope(tester);
      await _step(tester, 'D', _card(t3, 0));
      await _step(tester, 'U', 'search-provider');
      // Where 3G's reveal centred T3 (Ruling 3G-106).
      position.jumpTo(
        first + 3 * extent + (extent - position.viewportDimension) / 2,
      );
      await tester.pumpAndSettle();
      await _holdLanded(tester, entries, again: {0, 1});
      await tester.pumpAndSettle();
      final slot = tester.getRect(_slot(t2.id));
      final view = _view(tester);
      expect(_built(tester), contains('T2'), reason: when);
      expect(slot.top, lessThan(view.top), reason: when);
      expect(slot.bottom, greaterThan(view.top), reason: when);
      expect(
        _rectOf(tester, _card(t2, 0)).top,
        lessThan(_rectOf(tester, 'search-provider').top),
        reason: when,
      );
      final moves = await _moves(tester, () => press(tester, 'D'));
      expectFocus(_card(t2, 0));
      expect(moves, isNotEmpty, reason: when);
      expect(moves.toSet(), {keyline}, reason: '$when: $moves');
      landings[facts] = _landing(tester);

      // Probe J2's offsets, and 1 px, the boundary's nearest: T2's top that
      // far above the view, with focus on the provider pill. At the view's top,
      // Down is the engine's, which enters T2 in place; any further up, the
      // list jumps to T2's top on the view's top, U3's keyline (Ruling
      // 3T-13(e)), that same place. Either way the list moves once, to one
      // place, with no frame of a glide (3G-15b's second re-review, M1).
      final top = first + 2 * extent;
      expect(keyline, top, reason: when);
      for (final above in const [0, 1, 20, 40, 50, 60, 80, 120, 166, 200]) {
        await _step(tester, 'U', 'search-provider');
        position.jumpTo(top + above);
        await tester.pumpAndSettle();
        expect(position.pixels, top + above, reason: '$when, $above px');
        expect(_built(tester), contains('T2'), reason: '$when, $above px');
        final moves = await _moves(tester, () => press(tester, 'D'));
        final place = top;
        expect(_landing(tester), (
          _card(t2, 0),
          place,
        ), reason: '$when: T2 $above px above the view');
        expect(moves.toSet(), {place}, reason: '$when, $above px: $moves');
      }
    }
    expect(landings[tvLowFacts], landings[tvMidFacts]);
  });

  testWidgets('Down from the bar enters the chips on the stop last left there, '
      'and the check section on Verify, else on its chevron, on a TV of each '
      'class', (tester) async {
    // Ruling 3G-108 (1) (3G-15b's re-review, N2, probes C4 and C5): the bar's
    // Down enters the chips as Up does, on their remembered stop, else their
    // first. The check section it enters on its first line, whatever stop of
    // it was left (plan 3I, decision 13; TVN-15).
    for (final facts in [tvLowFacts, tvMidFacts]) {
      final when = facts == tvLowFacts ? 'TV-low' : 'a 4 GB TV';

      // Eight chips offer Retry: entered on F0, the first, and left on F3.
      final timedOut = _entries(8, prefix: 'f');
      final answered = _entries(2);
      var sources = await _pump(
        tester,
        entries: [...timedOut, ...answered],
        facts: facts,
      );
      await _search(
        tester,
        sources,
        answer: answered,
        timedOut: timedOut,
        titles: 3,
      );
      expectFocus('search-field');
      // From the provider pill, as the field's Down enters the letter grid, and
      // Up from the chips to the pills, never the field (Ruling 3T-8). Since
      // plan 3T's bar has no Go on a TV (Ruling 3T-7), the provider pill's Down
      // alone is the bar's: F3.
      await _toScope(tester);
      await _step(tester, 'D', _chip(timedOut[0]));
      for (final entry in timedOut.sublist(1, 4)) {
        await _step(tester, 'R', _chip(entry));
      }
      await _step(tester, 'U', 'search-provider');
      await _step(tester, 'D', _chip(timedOut[3]));

      // Three sites that need you: no chip offers Retry. Entered on Verify
      // all, and left on the chevron, then on the second row's Verify.
      final checks = FakeSearchHostChecks();
      final needing = _entries(3, prefix: 'c');
      for (final (index, entry) in needing.indexed) {
        checks.put(hostCheckOf(_host(index), [entry]));
      }
      sources = await _pump(
        tester,
        entries: [...needing, ...answered],
        facts: facts,
        checks: checks,
      );
      await _search(
        tester,
        sources,
        answer: answered,
        needing: needing,
        titles: 3,
      );
      for (final entry in needing) {
        expect(
          findStop(_chip(entry), skipOffstage: false),
          findsNothing,
          reason: '$when: no Retry on ${entry.name}',
        );
      }
      expectFocus('search-field');
      await _toScope(tester);
      await _step(tester, 'D', 'search-checks.verify');
      await _openChecks(tester);
      await _focusStop(tester, 'search-provider');
      await _step(tester, 'D', 'search-checks.verify');
      await _step(tester, 'D', 'search-checks.0');
      await _step(tester, 'D', 'search-checks.1');
      await _focusStop(tester, 'search-provider');
      await _step(tester, 'D', 'search-checks.verify');

      // None of them clears, and nobody can help: the chevron alone, entered
      // so too, and past the rows, which have no stop, the first card.
      for (var index = 0; index < needing.length; index++) {
        checks.put(
          hostCheckOf(_host(index), [
            needing[index],
          ], state: HostCheckState.unreachable),
        );
      }
      checks.emit();
      await tester.pumpAndSettle();
      expectFocus('search-checks.sites');
      expect(findStop('search-checks.verify'), findsNothing, reason: when);
      // Each chip offers its Retry again.
      await _step(tester, 'U', _chip(needing.first));
      await _step(tester, 'D', 'search-checks.sites');
    }
  });

  for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
    testWidgets('golden: search results, tv, $dir', (tester) async {
      // Redrawn as U3 (plan 3T, Ruling 3T-20). Ruling 3T-13(i): the query is
      // written into the field, as a person's is, by OK on the field and its
      // entry's "dune", not handed to the controller, so the field shows the
      // query its results are for.
      final results = skyEntry('com.results', name: 'Template');
      final more = skyEntry('com.more', name: 'Second Site');
      final searching = csEntry('Searching', provider: 'Big Catalog');
      final failed = skyEntry('com.failed', name: 'Slow Site');
      final sources = await _pump(
        tester,
        entries: [results, more, searching, failed],
        locale: locale,
      );
      expectFocus('search-field');
      await press(tester, 'O');
      await tester.pump();
      expect(find.text('dune'), findsOneWidget, reason: 'the field');
      sources.searchOf(results).answer([
        'Dune',
        'Dune: Part Two',
        'Dune Drifter',
        'Dunes of Mars',
      ]);
      sources.searchOf(more).answer(['Dune Road', 'Dune Lights']);
      sources
          .searchOf(failed)
          .fail(ExtensionTimedOut(failed.plugin, const Duration(seconds: 60)));
      await tester.pump();
      // The TV's focus on the first card, through the band's Retry, entered
      // from the provider pill, as the field's Down enters the letter grid
      // (Ruling 3T-8). The pill lies past the field's ×, end-ward: Right, or
      // Left right to left.
      final end = dir == 'rtl' ? 'L' : 'R';
      await _step(tester, end, 'search-field.clear');
      await _step(tester, end, 'search-provider');
      await _step(tester, 'D', _chip(failed));
      await _step(tester, 'D', _card(results, 0));
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(SearchScreen),
        matchesGoldenFile('goldens/search_results_tv_$dir.png'),
      );
    }, skip: skipGoldens);
  }
}
