// Plan 3F (Task 3F-13a; Rulings 3F-18, 3F-29, 3F-36 and 3F-40; carries C-B,
// C-D and C-F): Explore's screen, one scroll view of the shown mode's page.
//
// - The page: the hero with the header and the chips over its top, and the
//   rows, each at its fixed extent, in one CustomScrollView keyed by the
//   mode shown; no cache past the view on TV-low, and the framework's
//   elsewhere; nothing kept alive. An upright phone's header stays as the page
//   scrolls, over the page's colour before a word gets under it (plan 3S,
//   decision 11).
// - A row that came back empty is 0 high, and as one goes or comes back what a
//   person looks at stays where it is (plan 3S, Task 3S-7, decision 17).
// - A pull refreshes Movies & Shows, and Anime has none (decision 14).
// - The states under the header: the no-key state, which asks nothing and
//   offers Explore Anime, and the page's failure, whose Retry asks again.
// - The asks: a slot or the hero built afresh asks though the generation
//   hasn't moved (carry C-B); and over the real feed
//   (exploreClientOverrides), where a change in a build would be refused,
//   the hero asks once the page shows it, and every built row and the hero
//   again after an apply or a language change (Ruling 3F-36).
// - A card menu's add runs under the screen's BookmarkAdds.
// - The header and the chip row each watch their own parts of the view
//   (Ruling 3F-78, I1): a row's landing and the hero's build neither.
//   On a TV the source keeps its focus node through the change of mode its
//   picker makes (M5), and Down from the header reads the rows as they stand.
// - The arrows off a TV, from the hero through each row's heading and cards and
//   back, and the D-pad hold suite's ends there (exploreHoldEnds), on a phone at
//   CI's pixel_6 size and in wider windows: Right held along row 1, then Down
//   by its count (Ruling 3F-24).
// - hi and kn, right to left, and Reduce Motion; and the goldens of Ruling
//   3F-29, skipped off Linux: the page in the app's shell, captured there
//   (AppShell; Task 3F-13b; Ruling 3T-69; plan 3S), or at the app with a picker
//   open; its states at pumpAppScreen's Scaffold.
// - Over the real router (pumpRouterApp; Task 3F-13b): the page's scroll
//   shrinks the phone's bottom pill and hides the landscape top pill, and
//   a rail's sideways scroll does neither (Ruling 3F-33, I7); and what opens
//   from the phone's header, which stays, closes on the page where it was.
//
// Most cases run over the fixed feed (FixedExploreFeed), whose calls a case
// reads and whose next state it gives with `emit`. The controller shows the
// states of one turn in one view, so a case pumps between two states it
// reads apart. The TV's focus is Task 3F-14's, and the route and the tab
// return Task 3F-13b's. Nothing is fetched: the art's cache manager never
// answers (SilentCacheManager).
//
// Every title, id, host and address is made up.
import 'dart:async';

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart'
    show
        RenderAbstractViewport,
        RenderParagraph,
        RenderSliverMultiBoxAdaptor,
        RenderViewport,
        ScrollCacheExtent;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp, Scaffold;
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfArtworkScope,
        NfBottomPill,
        NfContext,
        NfEmptyState,
        NfHero,
        NfIcons,
        NfMenuRow,
        NfPagePill,
        NfPickerTitle,
        NfPosterCard,
        NfSectionHeader,
        NfTextField,
        NfToastHost,
        NfTopPill,
        PassThroughArtworkUrlResolver,
        tvPx;
import 'package:sky_core/sky_core.dart' show DeviceFacts, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart' show Bookmark, BookmarkStore, TmdbList;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        focusedStopId,
        hold,
        press,
        skipGoldens,
        stopNode;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/browse/bookmark_toggle.dart'
    show BookmarkToggle, bookmarkToggleProvider;
import 'package:skystream/common/browse/browse_item.dart' show BrowseItem;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/metadata/explore_feed.dart';
import 'package:skystream/common/metadata/explore_words.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/net/sign_in_probe.dart'
    show signInProbeProvider;
import 'package:skystream/common/widgets/band_sliver.dart';
import 'package:skystream/common/widgets/row_list.dart';
import 'package:skystream/features/explore/application/explore_controller.dart';
import 'package:skystream/features/explore/application/explore_view_state.dart';
import 'package:skystream/features/explore/presentation/explore_chip_row.dart';
import 'package:skystream/features/explore/presentation/explore_header.dart';
import 'package:skystream/features/explore/presentation/explore_header_layout.dart';
import 'package:skystream/features/explore/presentation/explore_hero.dart';
import 'package:skystream/features/explore/presentation/explore_hero_message.dart';
import 'package:skystream/features/explore/presentation/explore_rows.dart';
import 'package:skystream/features/explore/presentation/explore_screen.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;

import '../../../integration_test/perf/support/explore_hold_ends.dart';
import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../../support/fake_connection.dart';
import '../../support/fake_sign_in_probe.dart';
import '../../support/pump_router_app.dart';
import '../../support/silent_cache_manager.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/explore_fakes.dart';
import 'support/explore_header_stack.dart';

// -- Made-up states -------------------------------------------------------------

/// TMDB's genre the chips name, made up.
const _action = ExploreGenre('28', 'Made-up Action');

/// The filters the chips show: a genre, a year and a rating.
const _filters = ExploreFilters(genre: _action, year: 2020, rating: 7);

/// An Explore language other than en-US, which the Language chip names.
const _french = 'fr-FR';

/// TMDB mode's page at [generation], under [filters] in [language]: its hero
/// [hero], three slides unless given, and rows 0 and 1 shown with six films
/// each and every other row loading, unless [rows] gives them.
ExploreFeedLive _tmdbPage({
  ExploreFilters filters = const ExploreFilters(),
  String language = kExploreDefaultLanguage,
  int generation = 1,
  ExploreHeroLoad? hero,
  Map<int, ExploreRowLoad>? rows,
}) => exploreLive(
  language: language,
  tmdb: exploreModeFeed(
    ExploreMode.tmdb,
    filters: filters,
    generation: generation,
    hero: hero ?? exploreTmdbHero(3),
    every: const ExploreRowLoading(),
    rows: rows ?? {0: exploreTmdbRow(6), 1: exploreTmdbRow(6, from: 20)},
  ),
);

/// Anime mode's page: its hero of three slides, rows 0 and 1 shown with six
/// anime each, and every other row loading, its titles in English, so the
/// Title Lang chip shows.
ExploreFeedLive _animePage() => exploreLive(
  mode: ExploreMode.anime,
  anime: exploreModeFeed(
    ExploreMode.anime,
    generation: 2,
    hero: exploreAnimeHero(3),
    every: const ExploreRowLoading(),
    rows: {0: exploreAnimeRow(6), 1: exploreAnimeRow(6, from: 20)},
  ),
);

/// TMDB mode with its key [key]: missing or refused, under [filters] in
/// [language], every row and the hero idle.
ExploreFeedLive _needsKey(
  ExploreKeyState key, {
  ExploreFilters filters = const ExploreFilters(),
  String language = kExploreDefaultLanguage,
}) => exploreLive(
  language: language,
  tmdb: exploreModeFeed(ExploreMode.tmdb, filters: filters, key: key),
);

/// TMDB mode's page failed: every row failed for [reason], or, offline, row
/// 0 failed and every other row not asked yet (Ruling 3F-55), under
/// [filters].
ExploreFeedLive _failed(
  FailureReason reason, {
  ExploreFilters filters = const ExploreFilters(),
}) => exploreLive(
  tmdb: exploreModeFeed(
    ExploreMode.tmdb,
    filters: filters,
    every: reason == FailureReason.offline
        ? const ExploreRowIdle()
        : ExploreRowFailed(reason),
    rows: {0: ExploreRowFailed(reason)},
  ),
);

/// Both modes' pages, each with every row shown with four titles and its
/// hero idle, [mode] shown.
ExploreFeedLive _both(ExploreMode mode) => exploreLive(
  mode: mode,
  tmdb: exploreModeFeed(ExploreMode.tmdb, every: exploreTmdbRow(4)),
  anime: exploreModeFeed(
    ExploreMode.anime,
    generation: 2,
    every: exploreAnimeRow(4),
  ),
);

// -- The fakes ------------------------------------------------------------------

/// The bookmarks, faked: none was made from any address. A watch's cancel
/// hands back no future, so a menu's one read completes in fake time.
final class _Bookmarks extends Fake implements BookmarkStore {
  @override
  Stream<Bookmark?> watchMadeFrom(String address) {
    late final StreamController<Bookmark?> out;
    out = StreamController<Bookmark?>(onListen: () => out.add(null));
    return out.stream;
  }
}

/// One add a [_Toggle] was asked: the item, the address it is made from, and
/// the scope its load runs under.
typedef _Add = ({BrowseItem item, String madeFrom, CallScope scope});

/// [BookmarkToggle], faked: it notes each add, and answers it when the case
/// completes [pending], else at once.
final class _Toggle implements BookmarkToggle {
  final adds = <_Add>[];
  Completer<bool>? pending;

  @override
  Future<bool> add(
    BrowseItem item, {
    required String madeFrom,
    required CallScope scope,
  }) async {
    adds.add((item: item, madeFrom: madeFrom, scope: scope));
    return pending?.future ?? true;
  }

  @override
  Future<void> remove(Bookmark bookmark) async {}
}

// -- The harness ------------------------------------------------------------------

/// The screen as a case pumped it, with its fakes.
final class _Explore {
  _Explore(this.tester);

  final WidgetTester tester;

  /// What notes each title and grid the screen opens.
  final navigator = FakeNavigator();

  /// The bookmarks a card menu reads.
  final bookmarks = _Bookmarks();

  /// What a card menu's add goes through.
  final toggle = _Toggle();

  /// The feed, held at what the case gives.
  FixedExploreFeed get feed =>
      _feedOf(tester.element(find.byType(ExploreScreen)));
}

/// The fixed feed of the app [context] lies in.
FixedExploreFeed _feedOf(BuildContext context) => ProviderScope.containerOf(
  context,
  listen: false,
).read(exploreFeedProvider.notifier) as FixedExploreFeed;

/// The view Explore's controller shows, in the app [context] lies in.
ExploreViewState _viewOf(BuildContext context) => ProviderScope.containerOf(
  context,
  listen: false,
).read(exploreControllerProvider);

/// What the screen asked [feed] for, in order: each `slotBuilt`, which has the
/// feed ask that row, `wantHero`, `retryRow` and `retry`.
List<String> _asks(FixedExploreFeed feed) => [
  for (final call in feed.calls)
    if (call.startsWith('slotBuilt') ||
        call.startsWith('want') ||
        call.startsWith('retry'))
      call,
];

/// Pumps Explore's screen over [state] laid out like [preset], on a device of
/// [facts] (a TV's of the middle class on a TV, else a phone's, unless
/// given), in [locale], under Reduce Motion when [reduceMotion], with the
/// shell's chrome [insets] round it when given, and lets the controller's
/// state land.
Future<_Explore> _pump(
  WidgetTester tester, {
  required ExploreFeedState state,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  DeviceFacts? facts,
  Locale? locale,
  bool reduceMotion = false,
  EdgeInsetsDirectional? insets,
  List<Override> more = const [],
}) async {
  final explore = _Explore(tester);
  Widget screen = const ExploreScreen();
  if (insets != null) screen = ShellInsets(insets: insets, child: screen);
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: screen,
    ),
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    // A form opened from here says with a toast what became of it.
    around: (navigator) => NfToastHost(
      suppressed: const AlwaysStoppedAnimation<bool>(false),
      child: navigator,
    ),
    overrides: [
      ...exploreScreenOverrides(
        state: state,
        facts: facts ?? (preset.isTv ? exploreTvMidFacts : explorePhoneFacts),
        navigator: explore.navigator,
        locale: locale ?? const Locale('en'),
        bookmarks: explore.bookmarks,
      ),
      bookmarkToggleProvider.overrideWithValue(explore.toggle),
      ...more,
    ],
  );
  await _land(tester);
  return explore;
}

/// Pumps Explore's screen on a phone over the real feed, on the app's own
/// clients over [script]'s network and preferences in memory, in English,
/// and lets what it asks land.
Future<void> _pumpReal(WidgetTester tester, ExploreScript script) async {
  final preferences = await testPreferences();
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: const ExploreScreen(),
    ),
    overrides: [
      ...exploreClientOverrides(script),
      preferencesProvider.overrideWithValue(preferences),
      appNavigatorProvider.overrideWithValue(FakeNavigator()),
      appLocaleProvider.overrideWithBuild((ref, _) => const Locale('en')),
      deviceFactsProvider.overrideWithValue(explorePhoneFacts),
    ],
  );
  await _settle(tester);
}

/// Pumps the app on its real router at Explore, over the fixed feed's [state],
/// so the page has the shell's bars and their room, as on a device.
Future<void> _pumpInShell(
  WidgetTester tester, {
  required ExploreFeedState state,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection textDirection = TextDirection.ltr,
  bool reduceMotion = false,
}) async {
  await pumpRouterApp(
    tester,
    preset: preset,
    textDirection: textDirection,
    reduceMotion: reduceMotion,
    location: '/explore',
    overrides: [
      exploreFeedProvider.overrideWith(() => FixedExploreFeed(state)),
      deviceFactsProvider.overrideWithValue(
        preset.isTv ? exploreTvMidFacts : explorePhoneFacts,
      ),
    ],
  );
  await _land(tester);
  expect(find.byType(AppShell), findsOneWidget);
}

/// Opens what the header's [stop] opens, its picker or its panel, and lets it
/// come to rest: by OK on a TV, else by a tap.
Future<void> _open(
  WidgetTester tester,
  String stop, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
}) async {
  if (preset.isTv) {
    stopNode(stop)!.requestFocus();
    await tester.pump();
    await press(tester, 'O');
  } else {
    await tester.tap(exploreControlAt(stop));
  }
  await tester.pumpAndSettle();
}

/// Lets the controller's state land after a change, a microtask on, and
/// draws the frame it lands in.
Future<void> _land(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// Lets what is in flight land: the microtasks, the zero-time timers the
/// clients start their requests on, and the frames they ask for, a few
/// turns.
Future<void> _settle(WidgetTester tester) async {
  for (var turn = 0; turn < 10; turn++) {
    await tester.pump(Duration.zero);
  }
}

/// The page: the scroll view keyed by the mode shown.
final Finder _pageView = find.byWidgetPredicate(
  (widget) => widget is CustomScrollView && widget.key is PageStorageKey,
  description: "Explore's page",
);

/// The page's scroll position.
ScrollPosition _page(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.descendant(of: _pageView, matching: find.byType(Scrollable)).first,
    )
    .position;

/// The page's viewport, whose cache extent says how far past its view the
/// page builds (lever 1).
RenderViewport _pageViewport(WidgetTester tester) =>
    tester.renderObject<RenderViewport>(
      find.descendant(of: _pageView, matching: find.byType(Viewport)).first,
    );

/// The rows' list.
SliverRowList _rowsList(WidgetTester tester) => tester.widget<SliverRowList>(
  find.descendant(
    of: find.byKey(const ValueKey<String>('explore.rows')),
    matching: find.byType(SliverRowList),
  ),
);

/// The slot of row [k], built, in view or not.
Finder _slot(int k) => find.byWidgetPredicate(
  (widget) => widget is ExploreRowSlot && widget.index == k,
  description: 'the slot of row $k',
  skipOffstage: false,
);

/// The rows whose slots the page has built, in view or in its cache.
List<int> _builtRows(WidgetTester tester) => [
  for (final slot in tester.widgetList<ExploreRowSlot>(
    find.byType(ExploreRowSlot, skipOffstage: false),
  ))
    slot.index,
];

/// The no-key state's or the failure's empty state.
NfEmptyState _state(WidgetTester tester) =>
    tester.widget<NfEmptyState>(find.byType(NfEmptyState));

/// The empty state's button that says [label].
Finder _stateButton(String label) =>
    find.descendant(of: find.byType(NfEmptyState), matching: find.text(label));

/// How many times each of the header, the chip row, the hero and a row's
/// slot is built while [act] runs, as the framework notes each element it
/// builds (`debugOnRebuildDirtyWidget`).
Future<Map<Type, int>> _builds(Future<void> Function() act) async {
  final counts = <Type, int>{
    ExploreHeader: 0,
    ExplorePillBand: 0,
    ExploreChipRow: 0,
    ExploreHero: 0,
    ExploreRowSlot: 0,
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

/// Where the parts of Explore's page lie on the layout of [context], with its
/// filters' [chips] or without: the header and the chips by their layout, and
/// how high the hero is, how far its foot lies over the first row's gap, and how
/// high a row that isn't empty is.
({ExploreHeaderLayout header, double hero, double foot, double row}) _extentsOf(
  BuildContext context, {
  required bool chips,
}) {
  final header = ExploreHeaderLayout.of(context);
  return (
    header: header,
    hero: ExploreHero.heightOf(
      context,
      topInset: header.insetOf(
        context,
        chips: header.showsChips(any: chips, filtered: chips),
      ),
    ),
    foot: heroFootOf(context),
    row: exploreRowExtentOf(context, ExploreRowShape.posters),
  );
}

/// Fails unless the page lies as its bands' fixed extents lay it, [scrolled]
/// down: the header at the page's top, where an upright phone's stays; the
/// chips on their line, when [chips] and the form has them; the hero from the
/// page's top, under both, but on a TV under the header; and each built row's
/// slot at its place below, the first one's gap over the hero's foot, one that
/// came back empty 0 high. A header that scrolls and the hero may have scrolled
/// out of the tree.
void _expectLaidOut(
  WidgetTester tester, {
  required bool chips,
  double scrolled = 0,
  String why = '',
}) {
  final extents = _extentsOf(
    tester.element(find.byType(ExploreScreen)),
    chips: chips,
  );
  final layout = extents.header;
  final headerShown = find.byType(ExploreHeader).evaluate().isNotEmpty;
  expect(
    headerShown || (!layout.stays && scrolled > layout.extent),
    isTrue,
    reason: '$why: header',
  );
  if (headerShown) {
    final header = tester.getRect(find.byType(ExploreHeader));
    expect(
      header.top,
      closeTo(layout.stays ? 0 : -scrolled, 0.01),
      reason: '$why: header',
    );
    expect(header.height, layout.extent, reason: '$why: header');
  }
  if (layout.showsChips(any: chips, filtered: chips)) {
    final row = tester.getRect(find.byType(ExploreChipRow));
    expect(
      row.top,
      closeTo(layout.chipsTop - scrolled, 0.01),
      reason: '$why: chips',
    );
    expect(row.height, layout.chipsLine, reason: '$why: chips');
  } else {
    expect(find.byType(ExploreChipRow), findsNothing, reason: '$why: chips');
  }
  final heroTop = (layout.overHero ? 0.0 : layout.extent) - scrolled;
  if (find.byType(ExploreHero).evaluate().isEmpty) {
    expect(heroTop + extents.hero, lessThan(0), reason: '$why: hero');
  } else {
    final hero = tester.getRect(find.byType(ExploreHero));
    expect(hero.top, closeTo(heroTop, 0.01), reason: '$why: hero');
    expect(hero.height, extents.hero, reason: '$why: hero');
  }
  final built = _builtRows(tester);
  expect(built, isNotEmpty, reason: '$why: rows');
  final page =
      _viewOf(tester.element(find.byType(ExploreScreen))).body as ExplorePage;
  var top = heroTop + extents.hero - extents.foot;
  for (final (k, row) in page.rows.indexed) {
    final height = row.status == ExploreRowStatus.empty ? 0.0 : extents.row;
    if (built.contains(k)) {
      final slot = tester.getRect(_slot(k));
      expect(slot.top, closeTo(top, 0.01), reason: '$why: row $k');
      expect(slot.height, height, reason: '$why: row $k');
    }
    top += height;
  }
}

/// Card [i] of row 0's rail in TMDB mode, built.
Finder _rowCard(int i) => find.byWidgetPredicate(
  (widget) => widget is NfPosterCard && widget.stopId == 'explore-tmdb.0.$i',
  description: 'card explore-tmdb.0.$i',
  skipOffstage: false,
);

/// The scroll of row [k]'s rail: its horizontal scrollable's.
ScrollPosition _railScroll(WidgetTester tester, int k) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: _slot(k),
            matching: find.byType(Scrollable, skipOffstage: false),
            skipOffstage: false,
          )
          .first,
    )
    .position;

/// Whether the list of the rail that [card] lies in paints the place that
/// holds it, as a frame paints it: a list paints a place only while the place
/// crosses its view (Task 3F-13a's review, M2).
bool _drawn(WidgetTester tester, Finder card) {
  var place = tester.renderObject(card);
  while (place.parent is! RenderSliverMultiBoxAdaptor) {
    place = place.parent!;
  }
  final list = place.parent! as RenderSliverMultiBoxAdaptor;
  final context = _PaintedParts();
  list.paint(context, Offset.zero);
  return context.painted.contains(place);
}

/// A painting context that keeps the children it is asked to paint, and
/// paints none of them.
class _PaintedParts extends TestRecordingPaintingContext {
  _PaintedParts() : super(TestRecordingCanvas());

  /// The children asked for, in order.
  final List<RenderObject> painted = [];

  @override
  void paintChild(RenderObject child, Offset offset) => painted.add(child);
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('the page is the hero with the header and the chips over it, '
      'then the rows, each at its fixed extent; a TV has the header above the '
      'hero, and no chips', (tester) async {
    // On a phone with a 24 dp bar: the hero across the window from its very
    // top, over it the header under the bar and the chips of TMDB's filters,
    // and the rows.
    const preset = FormFactorPreset.phonePortrait;
    const bar = 24.0;
    tester.view.viewPadding = FakeViewPadding(
      top: bar * preset.devicePixelRatio,
    );
    tester.view.padding = FakeViewPadding(top: bar * preset.devicePixelRatio);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    final explore = await _pump(
      tester,
      state: _tmdbPage(filters: _filters, language: _french, generation: 7),
    );
    final context = tester.element(find.byType(ExploreScreen));
    final extents = _extentsOf(context, chips: true);
    // Its line of 48 in the middle of the 56 that every page's bar has.
    expect(extents.header.top, bar + 4, reason: 'under the status bar');
    _expectLaidOut(tester, chips: true, why: 'TMDB');
    final hero = tester.getRect(find.byType(ExploreHero));
    expect(hero.left, 0, reason: "the hero spans the window's width");
    expect(hero.width, tester.view.physicalSize.width / 3);

    // The page is keyed by the mode shown.
    expect(_pageView, findsOneWidget);
    expect(
      tester.widget<CustomScrollView>(_pageView).key,
      const PageStorageKey<String>('explore.tmdb'),
    );

    // The rows' list: each row's own height, 0 for the two that go while
    // filters narrow the mode; each slot the builder's index, the mode shown
    // and the page's generation, and nothing else of its own.
    final list = _rowsList(tester);
    expect(list.heights, [
      for (var k = 0; k < kExploreTmdbRows.length; k++)
        k == 1 || k == 4 ? 0.0 : extents.row,
    ]);
    final delegate = list.delegate as SliverChildBuilderDelegate;
    expect(delegate.childCount, kExploreTmdbRows.length);
    final page = _viewOf(context).body as ExplorePage;
    // A row keeps its element by its name, where rows come and go over it.
    final placeOf = delegate.findChildIndexCallback!;
    for (final (at, row) in page.rows.indexed) {
      expect(placeOf(ValueKey(row.id)), at, reason: row.id);
    }
    expect(placeOf(const ValueKey('another row')), isNull);
    final built = _builtRows(tester);
    expect(built, containsAll(<int>[0, 1]));
    for (final k in built) {
      final slot = tester.widget<ExploreRowSlot>(_slot(k));
      expect(slot.mode, ExploreMode.tmdb, reason: 'row $k');
      expect(slot.feedGeneration, 7, reason: 'row $k');
      expect(slot.row, page.rows[k], reason: 'row $k');
    }

    // The hero: the mode shown at the page's generation, its Up the
    // screen's rule (Task 3F-14; Ruling 3F-19; plan 3S, decision 13): the
    // header's entry on Search, past the chips.
    final heroWidget = tester.widget<ExploreHero>(find.byType(ExploreHero));
    expect(heroWidget.mode, ExploreMode.tmdb);
    expect(heroWidget.feedGeneration, 7);
    expect(heroWidget.hero, page.hero);
    expect(heroWidget.onUp(), isTrue);
    await tester.pump();
    expectFocus('explore-search');

    // The page's extent: the hero and every row that is there, and below them
    // the bottom's room alone, as Home's page keeps it. What lies over the hero
    // takes none.
    final position = _page(tester);
    expect(
      position.maxScrollExtent,
      closeTo(
        extents.hero -
            extents.foot +
            (kExploreTmdbRows.length - 2) * extents.row +
            context.nf.spacing.s24 -
            position.viewportDimension,
        0.01,
      ),
    );

    // Loading, shown or failed, a row's state moves no slot; and one that came
    // back empty takes no room. With no filter and TMDB's own language all eight
    // rows are there, and no chip.
    explore.feed.emit(_tmdbPage(generation: 7));
    await _land(tester);
    final before = {
      for (final k in _builtRows(tester)) k: tester.getRect(_slot(k)),
    };
    for (final (row, height) in [
      (const ExploreRowFailed(FailureReason.other), extents.row),
      (const ExploreRowEmpty(), 0.0),
    ]) {
      explore.feed.emit(
        _tmdbPage(
          generation: 7,
          rows: {0: const ExploreRowFailed(FailureReason.other), 1: row},
        ),
      );
      await _land(tester);
      final why = '${row.runtimeType}';
      expect(tester.getRect(_slot(0)), before[0], reason: why);
      expect(tester.getRect(_slot(1)).topLeft, before[1]!.topLeft);
      expect(tester.getSize(_slot(1)).height, height, reason: why);
      expect(
        tester.getRect(_slot(2)).top,
        before[1]!.top + height,
        reason: why,
      );
      _expectLaidOut(tester, chips: false, why: why);
    }

    // With no chip nothing else moves.
    explore.feed.emit(_tmdbPage(generation: 8));
    await _land(tester);
    _expectLaidOut(tester, chips: false, why: 'no chip');

    // On a TV the header has the board's 152 px above the hero's card, and
    // there are no chips for the same filters. The rows' slots run the page's
    // width, under the rail's room at the start, and each row keeps clear of
    // that room itself, so its gutter is the header's line (Task 3F-13c).
    tester.view.resetViewPadding();
    tester.view.resetPadding();
    const rail = 40.0;
    await _pump(
      tester,
      state: _tmdbPage(filters: _filters),
      preset: FormFactorPreset.tv,
      insets: const EdgeInsetsDirectional.only(start: rail),
    );
    _expectLaidOut(tester, chips: true, why: 'TV');
    expect(find.byType(ExploreChipRow), findsNothing);
    expect(tester.getRect(find.byType(ExploreHero)).top, tvPx(152));
    final tv = tester.element(find.byType(ExploreScreen));
    expect(
      exploreSidesOf(tv).start - tv.nf.spacing.gutter,
      rail,
      reason: "the header's line: the rail's room and the gutter",
    );
    final slot = tester.getRect(_slot(0));
    expect(slot.left, 0);
    expect(slot.right, tester.view.physicalSize.width / 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets("on a TV inside the shell's chrome, each row state's first stop "
      "sits on the header's line, in both directions", (tester) async {
    // The shell's chrome on a TV keeps the rail's room at the page's start
    // (ShellInsets). The rows' slots run the page's width, and each row
    // keeps clear of the room itself, whatever its state: a shown row's
    // first card, a loading row's first skeleton and a failed row's Retry, and
    // each row's title, start on the header's line, the source's, in both
    // directions (Task 3F-13c; Task 3F-13a's review, M4).
    const chrome = EdgeInsetsDirectional.only(start: 40);
    for (final locale in [const Locale('en'), const Locale('ar')]) {
      final why = locale.languageCode;
      await _pump(
        tester,
        state: _tmdbPage(
          rows: {
            0: exploreTmdbRow(6),
            1: const ExploreRowLoading(),
            2: const ExploreRowFailed(FailureReason.other),
          },
        ),
        preset: FormFactorPreset.tv,
        locale: locale,
        insets: chrome,
      );
      // A surface tall enough to lay the three rows out, the TV's width kept.
      final view = tester.view;
      final ratio = view.devicePixelRatio;
      final width = view.physicalSize.width / ratio;
      addTearDown(view.resetPhysicalSize);
      view.physicalSize = Size(width, 2400) * ratio;
      await tester.pumpAndSettle();
      final ltr = locale.languageCode == 'en';
      double fromStart(Finder finder) {
        final rect = tester.getRect(finder);
        return ltr ? rect.left : width - rect.right;
      }

      final context = tester.element(find.byType(ExploreScreen));
      final line = fromStart(exploreControlAt('explore-source'));
      expect(
        [line, exploreSidesOf(context).start],
        [chrome.start + context.nf.spacing.gutter, line],
        reason: "$why: the header's",
      );
      for (final (k, stop, what) in [
        (0, findStop('explore-tmdb.0.0'), 'a shown row'),
        (1, findStop('explore-tmdb.1.0'), 'a loading row'),
        (2, findStop('explore-tmdb.2.retry'), 'a failed row'),
      ]) {
        final slot = tester.getRect(_slot(k));
        final title = find
            .descendant(
              of: find.descendant(
                of: _slot(k),
                matching: find.byType(NfSectionHeader),
              ),
              matching: find.byType(Text),
            )
            .first;
        expect(
          [fromStart(stop), fromStart(title), slot.left, slot.right],
          [line, line, 0, width],
          reason: '$why: $what',
        );
      }
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  // Plan 3I, decision 17 (Task 3I-10b): the 48 dp round row 1's heading reach
  // up over the hero's foot.
  testWidgets("a tap a little above row 1's heading opens the row, and one "
      "over it the hero's title", (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
    ]) {
      final explore = await _pump(tester, state: _tmdbPage(), preset: preset);
      final heading = tester.getCenter(
        find.descendant(
          of: findStop('explore-tmdb.0.viewAll'),
          matching: find.byType(Text),
        ),
      );
      final hero = tester.getRect(find.byType(NfHero));
      await tester.tapAt(heading - const Offset(0, 23));
      await tester.pump();
      expect(heading.dy - 23, lessThan(hero.bottom), reason: 'over the foot');
      expect(explore.navigator.grids, hasLength(1), reason: preset.name);
      expect(explore.navigator.targets, isEmpty, reason: preset.name);
      await tester.tapAt(heading - const Offset(0, 26));
      await tester.pump();
      expect(explore.navigator.grids, hasLength(1), reason: preset.name);
      expect(explore.navigator.targets, hasLength(1), reason: preset.name);
    }
  });

  testWidgets("a scrolled rail's card is drawn under the chrome", (
    tester,
  ) async {
    // Task 3F-13a's review, M2: a rail's view runs the page's width, so a
    // card scrolled under the rail's room at the page's start is drawn on to
    // the window's edge, and not let go of at the room's line. A TV's focus
    // line is 30 % of the row's whole view, 288 dp of 960, as Home's is, and
    // no more 316 dp, the room and 30 % of the 920 dp past it (Task 3F-13c).
    const chrome = EdgeInsetsDirectional.only(start: 40);
    for (final locale in [const Locale('en'), const Locale('ar')]) {
      final why = locale.languageCode;
      final ltr = locale.languageCode == 'en';
      await _pump(
        tester,
        state: _tmdbPage(rows: {0: exploreTmdbRow(20)}),
        preset: FormFactorPreset.tv,
        locale: locale,
        insets: chrome,
      );
      final width =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      double fromStart(Finder finder) {
        final rect = tester.getRect(finder);
        return ltr ? rect.left : width - rect.right;
      }

      // 190 dp along, card 0's art ends 10 dp into the window, under the
      // room: it is drawn.
      await tester.pumpAndSettle();
      _railScroll(tester, 0).jumpTo(190);
      await tester.pump();
      final first = _rowCard(0);
      expect(
        fromStart(first) + tester.getSize(first).width,
        closeTo(10, 0.01),
        reason: why,
      );
      expect(_drawn(tester, first), isTrue, reason: why);
      // And nothing above the rail clips it at the chrome, which would hide
      // the card the list draws there (Ruling 3F-81; Task 3F-13c's review,
      // M2). The page's own overscroll stretch holds a ClipRect that clips
      // nothing at rest (Clip.none), and only while it stretches the page;
      // it is no clip at the chrome.
      expect(
        find.ancestor(
          of: find
              .ancestor(
                of: first,
                matching: find.byType(ListView, skipOffstage: false),
              )
              .first,
          matching: find.byWidgetPredicate(
            (w) =>
                (w is ClipRect && w.clipBehavior != Clip.none) ||
                (w is ClipRRect && w.clipBehavior != Clip.none) ||
                (w is ClipPath && w.clipBehavior != Clip.none) ||
                (w is ClipOval && w.clipBehavior != Clip.none),
            skipOffstage: false,
          ),
        ),
        findsNothing,
        reason: why,
      );
      // Back at the row's start, focus walks the row to its fifth card,
      // which the row moves to the line.
      _railScroll(tester, 0).jumpTo(0);
      await tester.pump();
      stopNode('explore-tmdb.0.0')!.requestFocus();
      await tester.pumpAndSettle();
      await press(tester, ltr ? 'R R R R' : 'L L L L');
      await tester.pumpAndSettle();
      expectFocus('explore-tmdb.0.4');
      expect(
        fromStart(_rowCard(4)),
        closeTo(0.30 * width, 0.01),
        reason: '$why: the focus line',
      );
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets("on TV-low the page builds no row past its view; elsewhere it has "
      "the framework's cache", (tester) async {
    /// The first row whose slot lies wholly below the view, at the page's
    /// top.
    int firstBelow() {
      final rows = tester.getRect(find.byType(ExploreHero)).bottom;
      final view = _page(tester).viewportDimension;
      final extent = exploreRowExtentOf(
        tester.element(find.byType(ExploreScreen)),
        ExploreRowShape.posters,
      );
      return ((view - rows) / extent).ceil();
    }

    // TV-low: nothing built past the view.
    await _pump(
      tester,
      state: _tmdbPage(),
      preset: FormFactorPreset.tv,
      facts: exploreTvLowFacts,
    );
    expect(
      _pageViewport(tester).scrollCacheExtent,
      const ScrollCacheExtent.pixels(0),
    );
    final below = firstBelow();
    expect(below, lessThan(kExploreTmdbRows.length));
    expect(_slot(below), findsNothing, reason: 'below the view: not built');
    final view = _page(tester).viewportDimension;
    expect(_builtRows(tester), isNotEmpty, reason: 'row 0 lies in the view');
    for (final k in _builtRows(tester)) {
      expect(tester.getRect(_slot(k)).top, lessThan(view), reason: 'row $k');
    }

    // A TV of 4 GB and a phone: Flutter's cache past the view.
    for (final (facts, preset) in const [
      (exploreTvMidFacts, FormFactorPreset.tv),
      (explorePhoneFacts, FormFactorPreset.phonePortrait),
    ]) {
      final why = preset.name;
      await _pump(tester, state: _tmdbPage(), preset: preset, facts: facts);
      expect(
        _pageViewport(tester).scrollCacheExtent,
        const ScrollCacheExtent.pixels(
          RenderAbstractViewport.defaultCacheExtent,
        ),
        reason: why,
      );
      final below = firstBelow();
      // Scrolled until that row starts 100 dp past the view: inside the cache.
      final view = _page(tester).viewportDimension;
      final past =
          tester.getRect(find.byType(ExploreHero)).bottom +
          below *
              exploreRowExtentOf(
                tester.element(find.byType(ExploreScreen)),
                ExploreRowShape.posters,
              ) -
          view;
      if (past > 100) {
        _page(tester).jumpTo(past - 100);
        await tester.pump();
      }
      expect(firstBelow(), below, reason: why);
      expect(_slot(below), findsOneWidget, reason: '$why: built');
      expect(tester.getRect(_slot(below)).top, greaterThan(view), reason: why);
    }
  });

  // The review of 3S-7: with the header's own room taken off, a sideways phone's
  // card had none for a word over its button.
  testWidgets('with no slide the card in the hero says why in full, and its '
      'button is whole, in every window and at 200 % text', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // A phone held sideways, with a status bar over the shell's pill and not, and
    // half of an upright phone's split screen.
    for (final (preset, size, bar) in const [
      (FormFactorPreset.phoneLandscape, Size(390, 400), 24.0),
      (FormFactorPreset.phoneLandscape, Size(568, 320), 0.0),
      (FormFactorPreset.phoneLandscape, Size(640, 360), 0.0),
      (FormFactorPreset.phoneLandscape, Size(640, 360), 24.0),
      (FormFactorPreset.phoneLandscape, Size(800, 360), 24.0),
      (FormFactorPreset.phoneLandscape, Size(844, 390), 0.0),
      (FormFactorPreset.phoneLandscape, Size(844, 390), 24.0),
      (FormFactorPreset.phoneLandscape, Size(915, 412), 24.0),
      (FormFactorPreset.phonePortrait, Size(320, 568), 0.0),
      (FormFactorPreset.phonePortrait, Size(360, 640), 0.0),
      (FormFactorPreset.phonePortrait, Size(390, 844), 0.0),
      (FormFactorPreset.tabletPortrait, Size(600, 960), 0.0),
      (FormFactorPreset.tabletLandscape, Size(960, 600), 0.0),
      (FormFactorPreset.desktop, Size(1200, 520), 0.0),
    ]) {
      for (final scale in [1.0, 2.0]) {
        for (final (none, filters, words, stop) in [
          (
            ExploreNoSlides.failed,
            const ExploreFilters(),
            "Couldn't load these titles",
            'explore-hero.retry',
          ),
          (
            ExploreNoSlides.nothingMatches,
            _filters,
            'Nothing matches these filters',
            'explore-hero.clear',
          ),
        ]) {
          final why = '$size, $bar, $scale, ${none.name}';
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await _pump(
            tester,
            state: _tmdbPage(filters: filters, hero: ExploreHeroNone(none)),
            preset: preset,
            insets: switch (preset) {
              FormFactorPreset.phonePortrait => null,
              FormFactorPreset.desktop => const EdgeInsetsDirectional.only(
                top: 80,
              ),
              _ => EdgeInsetsDirectional.only(top: 78 + bar),
            },
          );
          tester.view.physicalSize = size * preset.devicePixelRatio;
          await tester.pump();
          expect(tester.takeException(), isNull, reason: why);
          final text = tester.getRect(find.text(words));
          final button = tester.getRect(findStop(stop));
          expect(text.height, greaterThanOrEqualTo(24 * scale), reason: why);
          expect(text.overlaps(button), isFalse, reason: why);
          // Half of a split screen has the upright phone's header under the shell's
          // pill.
          final header = tester.getRect(
            find.byType(
              find.byType(NfPagePill).evaluate().isEmpty
                  ? ExploreHeader
                  : NfPagePill,
            ),
          );
          final card = tester.getRect(
            find
                .descendant(
                  of: find.byType(ExploreHeroMessage),
                  matching: find.byType(DecoratedBox),
                )
                .first,
          );
          expect(button.height, greaterThanOrEqualTo(32), reason: why);
          for (final part in [text, button]) {
            expect(part.top, greaterThanOrEqualTo(header.bottom), reason: why);
            expect(part.bottom, lessThanOrEqualTo(card.bottom), reason: why);
            expect(part.left, greaterThanOrEqualTo(0), reason: why);
            expect(part.right, lessThanOrEqualTo(size.width), reason: why);
          }
          // Whole on every phone but one as small as 320 dp in large text.
          if (scale == 1 ||
              size.height >= 800 ||
              preset == FormFactorPreset.phonePortrait && size.width >= 360) {
            final drawn = tester.renderObject<RenderParagraph>(
              find.descendant(
                of: find.text(words),
                matching: find.byType(RichText),
              ),
            );
            expect(drawn.didExceedMaxLines, isFalse, reason: '$why: whole');
          }
        }
      }
    }
  });

  // Under 480 dp high a window has the shell's pill at its top, and an upright
  // phone's split screen has no room beside it (the review of plan 3S, part A).
  testWidgets(
    "half of an upright phone's split screen has its header under the "
    "shell's pill, whole, and it goes with the page",
    (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      for (final filters in [const ExploreFilters(), _filters]) {
        await _pumpInShell(
          tester,
          state: _tmdbPage(filters: filters),
          preset: FormFactorPreset.phoneLandscape,
        );
        tester.view.physicalSize =
            const Size(390, 400) *
            FormFactorPreset.phoneLandscape.devicePixelRatio;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final pill = tester.getRect(find.byType(NfTopPill));
        double sourceTop() =>
            tester.getRect(exploreControlAt('explore-source')).top;
        final before = sourceTop();
        expect(before, greaterThanOrEqualTo(pill.bottom));
        for (final stop in ['explore-search', 'explore-filters']) {
          final control = tester.getRect(exploreControlAt(stop));
          expect(control.top, greaterThanOrEqualTo(pill.bottom), reason: stop);
          expect(control.right, lessThanOrEqualTo(390), reason: stop);
        }
        await tester.drag(
          find.byType(CustomScrollView).first,
          const Offset(0, -150),
        );
        await tester.pumpAndSettle();
        expect(sourceTop(), lessThan(before - 100));
      }
    },
  );

  testWidgets('nothing on the page keeps a widget alive', (tester) async {
    final explore = await _pump(
      tester,
      state: _tmdbPage(
        rows: {
          for (var k = 0; k < kExploreTmdbRows.length; k++)
            k: exploreTmdbRow(4, from: 10 * k + 1),
        },
      ),
    );
    final delegate = _rowsList(tester).delegate as SliverChildBuilderDelegate;
    expect(delegate.addAutomaticKeepAlives, isFalse);
    expect(
      find.descendant(
        of: _pageView,
        matching: find.byType(AutomaticKeepAlive, skipOffstage: false),
      ),
      findsNothing,
    );
    expect(
      tester
          .widgetList<KeepAlive>(
            find.descendant(
              of: _pageView,
              matching: find.byType(KeepAlive, skipOffstage: false),
            ),
          )
          .where((widget) => widget.keepAlive),
      isEmpty,
    );

    // At the page's end, row 0's slot, past the view and its cache, is let
    // go; as the page comes back it is built afresh, and asks again.
    expect(_slot(0), findsOneWidget);
    _page(tester).jumpTo(_page(tester).maxScrollExtent);
    await tester.pump();
    expect(_slot(0), findsNothing);
    final asked = _asks(explore.feed).length;
    _page(tester).jumpTo(0);
    await _land(tester);
    expect(_slot(0), findsOneWidget);
    expect(explore.feed.calls, contains('slotGone tmdb 0'));
    expect(_asks(explore.feed).sublist(asked), contains('slotBuilt tmdb 0'));
  });

  testWidgets('off a TV a row above the view goes and comes back in one frame '
      'with nothing in view moved, and one the view cuts gives its place to '
      'the next', (tester) async {
    // A phone's header stays at the top as the page scrolls, so what a person
    // looks at begins at its foot; sideways the header scrolls away.
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.desktop,
    ]) {
      final why = preset.name;
      ExploreFeedLive page(Map<int, ExploreRowLoad> rows) => _tmdbPage(
        rows: {
          for (var k = 0; k < kExploreTmdbRows.length; k++)
            k: exploreTmdbRow(4, from: 10 * k + 1),
          ...rows,
        },
      );
      const empty = ExploreRowEmpty();
      final explore = await _pump(tester, state: page({}), preset: preset);
      final extents = _extentsOf(
        tester.element(find.byType(ExploreScreen)),
        chips: false,
      );
      final top = extents.header.stays ? extents.header.extent : 0.0;
      double place(int k) => tester.getRect(_slot(k)).top;
      Future<void> show(Map<int, ExploreRowLoad> rows) async {
        explore.feed.emit(page(rows));
        // The view lands a microtask on, and is drawn in the frame after it.
        await tester.idle();
        await tester.pump();
      }

      // Rows 1 and 2 wholly above what is in view, which begins 40 dp down
      // row 3.
      _page(tester)
          .jumpTo(extents.hero - extents.foot + 2 * extents.row + 40 - top);
      await tester.pump();
      expect(place(2), closeTo(top - 40, 0.01), reason: why);
      final at = _page(tester).pixels;

      await show({0: empty});
      expect(place(2), closeTo(top - 40, 0.01), reason: '$why: row 1 went');
      expect(_page(tester).pixels, closeTo(at - extents.row, 0.01));
      _expectLaidOut(tester, chips: false, scrolled: _page(tester).pixels);
      await show({});
      expect(place(2), closeTo(top - 40, 0.01), reason: '$why: row 1 is back');
      expect(_page(tester).pixels, closeTo(at, 0.01), reason: why);

      // The row that is cut goes: the next one starts there, under none of it.
      await show({2: empty});
      expect(place(3), closeTo(top, 0.01), reason: '$why: row 3 went');
      // A row in the view goes: nothing above it moves.
      await show({2: empty, 4: empty});
      expect(place(3), closeTo(top, 0.01), reason: '$why: row 5 went');
      expect(place(5), closeTo(top + extents.row, 0.01), reason: why);

      // The page's end comes nearer than the offset: it goes no further.
      _page(tester).jumpTo(_page(tester).maxScrollExtent);
      await tester.pump();
      await show({
        for (final k in [0, 1, 2, 4, 5, 6, 7]) k: empty,
      });
      final position = _page(tester);
      expect(position.pixels, position.maxScrollExtent, reason: why);
      _expectLaidOut(tester, chips: false, scrolled: position.pixels);
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets(
    'a pull on Movies & Shows refreshes, over a page shorter than the '
    'view too, and what shows stays; so it does over the page that failed; '
    'Anime and a TV have no pull',
    (tester) async {
      Future<void> pull() async {
        await tester.fling(_pageView, const Offset(0, 400), 1000);
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }

      // Every row but one gone, as filters can leave it.
      for (final short in [false, true]) {
        final why = short ? 'a short page' : 'a long page';
        final explore = await _pump(
          tester,
          state: _tmdbPage(
            rows: {
              if (short)
                for (var k = 1; k < kExploreTmdbRows.length; k++)
                  k: const ExploreRowEmpty(),
              0: exploreTmdbRow(6),
            },
          ),
        );
        if (short) expect(_page(tester).maxScrollExtent, lessThan(300));
        await pull();
        expect(
          explore.feed.calls.where((call) => call == 'refresh'),
          hasLength(1),
          reason: why,
        );
        expect(_rowCard(0), findsOneWidget, reason: why);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: why);
      }
      for (final (state, preset, refreshes) in [
        // The feed asks for the page again there, as Retry does
        // (`explore_feed_refresh_test`).
        (_failed(FailureReason.other), FormFactorPreset.phonePortrait, 1),
        (_animePage(), FormFactorPreset.phonePortrait, 0),
        (_tmdbPage(), FormFactorPreset.tv, 0),
      ]) {
        final explore = await _pump(tester, state: state, preset: preset);
        await pull();
        expect(
          explore.feed.calls.where((call) => call == 'refresh'),
          hasLength(refreshes),
          reason: '${preset.name}: ${state.mode}',
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('with no key TMDB mode shows that Explore needs a TMDB key, '
      'offers Explore Anime, Explore Stremio and the form for a key, and asks '
      'nothing; with a '
      'refused key it says TMDB refused the key', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    // No key, though filters and a language are held: no chip, no hero, no
    // row, and in the header the source alone, the state under it.
    final explore = await _pump(
      tester,
      state: _needsKey(
        ExploreKeyState.missing,
        filters: _filters,
        language: _french,
      ),
    );
    var state = _state(tester);
    expect(state.title, l10n.exploreNeedsTmdbKey);
    expect(state.body, l10n.exploreNeedsTmdbKeyHint);
    expect(state.error, isFalse);
    expect(state.primary?.label, l10n.exploreAnime);
    expect(state.primary?.stopId, 'explore-state.anime');
    expect(state.secondary?.label, l10n.exploreStremio);
    expect(state.secondary?.stopId, 'explore-state.stremio');
    expect(state.tertiary?.label, l10n.accountTmdbEnter);
    expect(state.tertiary?.stopId, 'explore-state.key');
    expect(state.claimFocus, isFalse);
    expect(find.byType(ExploreChipRow), findsNothing);
    expect(find.byType(ExploreHero), findsNothing);
    expect(find.byType(ExploreRowSlot, skipOffstage: false), findsNothing);
    expect(exploreControlAt('explore-source'), findsOneWidget);
    expect(exploreControlAt('explore-search'), findsNothing);
    expect(exploreControlAt('explore-filters'), findsNothing);
    final header = tester.getRect(find.byType(ExploreHeader));
    final shown = tester.getRect(find.byType(NfEmptyState));
    expect(shown.top, greaterThan(header.bottom));
    expect(
      shown.center.dx,
      closeTo(tester.view.physicalSize.width / 6, 0.5),
      reason: 'centred',
    );
    // It asks nothing, frames later either.
    await tester.pump(const Duration(seconds: 2));
    expect(_asks(explore.feed), isEmpty);

    // A refused key: the state says so, with the same line and action.
    explore.feed.emit(_needsKey(ExploreKeyState.refused));
    await _land(tester);
    state = _state(tester);
    expect(state.title, l10n.titleTmdbKeyRefused);
    expect(state.body, l10n.exploreNeedsTmdbKeyHint);
    expect(state.error, isTrue);
    expect(state.primary?.label, l10n.exploreAnime);
    expect(state.primary?.stopId, 'explore-state.anime');
    expect(state.secondary?.stopId, 'explore-state.stremio');
    expect(state.tertiary?.stopId, 'explore-state.key');
    expect(state.claimFocus, isFalse);
    expect(find.byType(ExploreHero), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    expect(_asks(explore.feed), isEmpty);

    // And on a TV, where its button is a stop: the state claims no focus,
    // and the screen's first focus names its button (Task 3F-14; Ruling
    // 3F-19).
    final tv = await _pump(
      tester,
      state: _needsKey(ExploreKeyState.missing),
      preset: FormFactorPreset.tv,
    );
    expect(_state(tester).claimFocus, isFalse);
    expectFocus('explore-state.anime');
    expect(_asks(tv.feed), isEmpty);
    expect(tester.takeException(), isNull);
  });

  // Plan 6E, Ruling 6E-R11; the form itself is
  // test/features/settings/integration_rows_test.dart's.
  testWidgets('"Enter a TMDB key" on that state opens the form over the page', (
    tester,
  ) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    await _pump(
      tester,
      state: _needsKey(ExploreKeyState.missing),
      more: [preferencesProvider.overrideWithValue(await testPreferences())],
    );
    await tester.tap(_stateButton(l10n.accountTmdbEnter));
    await tester.pumpAndSettle();
    expect(find.byType(NfTextField), findsOneWidget);
    expect(find.text(l10n.accountTmdbHelp), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(NfTextField), findsNothing);
    expect(_state(tester).title, l10n.exploreNeedsTmdbKey);
  });

  testWidgets('Explore Anime on that state chooses Anime mode', (tester) async {
    for (final key in const [
      ExploreKeyState.missing,
      ExploreKeyState.refused,
    ]) {
      final explore = await _pump(tester, state: _needsKey(key));
      await tester.tap(findStop('explore-state.anime'));
      await tester.pump();
      expect(explore.feed.calls, ['setMode anime'], reason: key.name);

      // The feed shows Anime mode: its page, whose rows and hero ask as the
      // page builds them.
      explore.feed.emit(
        exploreLive(
          mode: ExploreMode.anime,
          tmdb: exploreModeFeed(ExploreMode.tmdb, key: key),
        ),
      );
      await _land(tester);
      expect(find.byType(NfEmptyState), findsNothing, reason: key.name);
      final built = _builtRows(tester);
      expect(built, isNotEmpty, reason: key.name);
      for (final k in built) {
        expect(
          tester.widget<ExploreRowSlot>(_slot(k)).mode,
          ExploreMode.anime,
          reason: '${key.name}: row $k',
        );
      }
      expect(
        _asks(explore.feed),
        unorderedEquals([
          for (final k in built) 'slotBuilt anime $k',
          'wantHero anime',
        ]),
        reason: key.name,
      );
    }
  });

  testWidgets('every row failed on a Wi-Fi that wants a sign-in says so, and '
      'asks again once that is done', (tester) async {
    FakeConnection().use();
    final l10n = lookupAppLocalizations(const Locale('en'));
    final wifi = FakeSignInProbe()..wanted = true;
    final explore = await _pump(
      tester,
      state: _failed(FailureReason.other),
      more: [signInProbeProvider.overrideWithValue(wifi)],
    );
    await tester.pump();
    final state = _state(tester);
    expect(state.title, l10n.wifiSignInTitle);
    expect(state.secondary?.stopId, 'explore-state.retry');
    await tester.tap(findStop('explore-state.retry.sign-in'));
    await tester.pump();
    expect(wifi.opened, 1);
    expect(_asks(explore.feed), isEmpty);

    wifi.wanted = false;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(_asks(explore.feed), ['retry tmdb']);
  });

  testWidgets("every row failed shows the page's failure, offline when the "
      'device is, and its Retry asks again', (tester) async {
    final device = FakeConnection()..use();
    final l10n = lookupAppLocalizations(const Locale('en'));
    // Every row failed, none offline: the page's failure, its chips above
    // it, as the filters are held.
    final explore = await _pump(
      tester,
      state: _failed(FailureReason.other, filters: _filters),
    );
    var state = _state(tester);
    expect(state.title, l10n.exploreLoadFailed);
    expect(state.body, l10n.catalogErrorUnexpected);
    expect(state.error, isTrue);
    expect(state.primary?.label, l10n.retry);
    expect(state.primary?.stopId, 'explore-state.retry');
    expect(state.secondary, isNull, reason: 'a key would change nothing');
    expect(state.claimFocus, isFalse);
    expect(find.byType(ExploreChipRow), findsOneWidget);
    expect(find.byType(ExploreHero), findsNothing);
    expect(find.byType(ExploreRowSlot, skipOffstage: false), findsNothing);
    expect(_asks(explore.feed), isEmpty);
    // Retry asks the mode again, the feed's retry: never a row's own.
    await tester.tap(findStop('explore-state.retry'));
    await tester.pump();
    expect(_asks(explore.feed), ['retry tmdb']);

    // Row 0 failed offline, the rest not asked yet (carry C-D): the page's
    // failure. One server out of reach is not the device offline (plan 3I,
    // decision 22); once it has no connection, asked again after a load, it is.
    explore.feed.emit(_failed(FailureReason.offline));
    await _land(tester);
    state = _state(tester);
    expect(state.title, l10n.exploreLoadFailed);
    expect(state.body, l10n.extensionFailedOffline);
    expect(state.icon, NfIcons.alert);
    device.offline = true;
    explore.feed.emit(_tmdbPage());
    await _land(tester);
    explore.feed.emit(_failed(FailureReason.offline));
    await _land(tester);
    state = _state(tester);
    expect(state.title, l10n.exploreLoadFailed);
    expect(state.body, l10n.youreOffline);
    expect(state.icon, NfIcons.wifiOff);
    expect(state.error, isTrue);
    expect(state.primary?.stopId, 'explore-state.retry');
    explore.feed.calls.clear();
    await tester.tap(findStop('explore-state.retry'));
    await tester.pump();
    expect(_asks(explore.feed), ['retry tmdb']);

    // Retry's own turn brings the page back, row 0 loading and the rest not
    // asked (carry C-F): each row the page builds asks as its slot is built,
    // and the hero.
    explore.feed.emit(
      exploreLive(
        tmdb: exploreModeFeed(
          ExploreMode.tmdb,
          rows: {0: const ExploreRowLoading()},
        ),
      ),
    );
    await _land(tester);
    expect(find.byType(NfEmptyState), findsNothing);
    final built = _builtRows(tester);
    expect(built, contains(0));
    expect(
      _asks(explore.feed).sublist(1),
      unorderedEquals([
        for (final k in built) 'slotBuilt tmdb $k',
        'wantHero tmdb',
      ]),
    );

    // Over the real feed: an outage fails the rows the page asked, the page
    // shows its failure, offline, and Retry, the outage over, brings the
    // page back, its rows landing.
    final script = ExploreScript(
      fail: (ask) => ask.path != '/trending/all/day',
    );
    await _pumpReal(tester, script);
    state = _state(tester);
    expect(state.title, l10n.exploreLoadFailed);
    expect(state.body, l10n.youreOffline);
    script.fail = null;
    await tester.tap(findStop('explore-state.retry'));
    await _settle(tester);
    expect(find.byType(NfEmptyState), findsNothing);
    expect(
      tester.widget<ExploreRowSlot>(_slot(0)).row.status,
      ExploreRowStatus.shown,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('each mode keeps its own offset, through a switch and back', (
    tester,
  ) async {
    final explore = await _pump(tester, state: _both(ExploreMode.tmdb));
    final header = tester.element(find.byType(ExploreHeader));
    expect(find.byKey(const PageStorageKey<String>('explore.tmdb')), findsOne);
    _page(tester).jumpTo(400);
    await tester.pump();

    // Anime mode: its own page, at its top the first time it shows.
    explore.feed.emit(_both(ExploreMode.anime));
    await _land(tester);
    expect(find.byKey(const PageStorageKey<String>('explore.anime')), findsOne);
    expect(
      find.byKey(const PageStorageKey<String>('explore.tmdb')),
      findsNothing,
    );
    // The header is one element through the change, so the source keeps its
    // focus.
    expect(tester.element(find.byType(ExploreHeader)), same(header));
    expect(_page(tester).pixels, 0);
    _page(tester).jumpTo(250);
    await tester.pump();

    // Back to TMDB mode: its offset kept; and Anime's.
    explore.feed.emit(_both(ExploreMode.tmdb));
    await _land(tester);
    expect(_page(tester).pixels, 400);
    explore.feed.emit(_both(ExploreMode.anime));
    await _land(tester);
    expect(_page(tester).pixels, 250);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'new filters, and another language, start the page at its top in '
    'the very frame that shows them; a row that lands leaves it where it is',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        final why = preset.name;
        final explore = await _pump(tester, state: _tmdbPage(), preset: preset);
        Future<double> show(ExploreFeedLive next) async {
          _page(tester).jumpTo(400);
          await tester.pump();
          explore.feed.emit(next);
          // The view lands a microtask on, and is drawn in the frame after it.
          await tester.idle();
          await tester.pump();
          return _page(tester).pixels;
        }

        expect(
          await show(
            _tmdbPage(
              rows: {
                for (var k = 0; k < 3; k++)
                  k: exploreTmdbRow(6, from: 10 * k + 1),
              },
            ),
          ),
          400,
          reason: why,
        );
        expect(
          await show(_tmdbPage(filters: _filters, generation: 2)),
          0,
          reason: why,
        );
        expect(
          await show(
            _tmdbPage(filters: _filters, language: _french, generation: 3),
          ),
          0,
          reason: why,
        );
        expect(tester.takeException(), isNull, reason: why);
      }
    },
  );

  testWidgets("a row's landing and the hero's build neither the header nor "
      'the chip row, which each build again as what it shows changes', (
    tester,
  ) async {
    // Each watches its own parts of the view, by value (Ruling 3F-78, I1).
    // Under a genre, a year, a rating and French, the hero and row 1 loading,
    // on a phone either way up and a desktop, whose chips have a line of their own,
    // and on TV-low, which has none. A window with the shell's pill at its top has
    // its header in a pill of the page's own.
    for (final (preset, facts) in const [
      (FormFactorPreset.phonePortrait, explorePhoneFacts),
      (FormFactorPreset.phoneLandscape, explorePhoneFacts),
      (FormFactorPreset.desktop, explorePhoneFacts),
      (FormFactorPreset.tv, exploreTvLowFacts),
    ]) {
      final why = preset.name;
      final chips = !preset.isTv;
      final header = switch (preset) {
        FormFactorPreset.phonePortrait || FormFactorPreset.tv => ExploreHeader,
        _ => ExplorePillBand,
      };
      ExploreFeedLive page({
        ExploreHeroLoad hero = const ExploreHeroLoading(),
        ExploreRowLoad row = const ExploreRowLoading(),
        ExploreFilters filters = _filters,
        String language = _french,
      }) => _tmdbPage(
        filters: filters,
        language: language,
        hero: hero,
        rows: {0: row, 1: exploreTmdbRow(6, from: 20)},
      );
      final explore = await _pump(
        tester,
        state: page(),
        preset: preset,
        facts: facts,
      );
      expect(
        find.byType(ExploreChipRow),
        chips ? findsOneWidget : findsNothing,
        reason: why,
      );
      expect(find.byType(header), findsOneWidget, reason: why);

      // Row 1 lands: its slot is built again, and neither the header nor
      // the chip row.
      var builds = await _builds(() async {
        explore.feed.emit(page(row: exploreTmdbRow(6)));
        await _land(tester);
      });
      expect(builds[ExploreRowSlot], greaterThan(0), reason: '$why: row 1');
      expect(builds[header], 0, reason: '$why: row 1, the header');
      expect(builds[ExploreChipRow], 0, reason: '$why: row 1, the chips');

      // The hero lands: the hero is built again, and neither of them.
      builds = await _builds(() async {
        explore.feed.emit(
          page(row: exploreTmdbRow(6), hero: exploreTmdbHero(3)),
        );
        await _land(tester);
      });
      expect(builds[ExploreHero], greaterThan(0), reason: '$why: the hero');
      expect(builds[header], 0, reason: '$why: the hero, the header');
      expect(builds[ExploreChipRow], 0, reason: '$why: the hero, the chips');

      // German in French's place: the chip row, for its Language chip,
      // and not the header.
      builds = await _builds(() async {
        explore.feed.emit(
          page(
            row: exploreTmdbRow(6),
            hero: exploreTmdbHero(3),
            language: 'de-DE',
          ),
        );
        await _land(tester);
      });
      expect(
        builds[ExploreChipRow],
        chips ? greaterThan(0) : 0,
        reason: '$why: German',
      );
      expect(builds[header], 0, reason: '$why: German, the header');
      expect(
        find.text('Language: German'),
        chips ? findsOneWidget : findsNothing,
        reason: why,
      );

      // The genre taken off: Filters' count, and the chips.
      builds = await _builds(() async {
        explore.feed.emit(
          page(
            row: exploreTmdbRow(6),
            hero: exploreTmdbHero(3),
            language: 'de-DE',
            filters: const ExploreFilters(year: 2020, rating: 7),
          ),
        );
        await _land(tester);
      });
      expect(builds[header], greaterThan(0), reason: '$why: 2 filters');
      expect(
        builds[ExploreChipRow],
        chips ? greaterThan(0) : 0,
        reason: '$why: 2 filters',
      );
      expect(find.text(_action.name), findsNothing, reason: why);
      expect(exploreFiltersShow(tester).$1, 2, reason: why);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a TV the source keeps its focus node through the change of '
      'mode its picker makes: the header is one element', (tester) async {
    // What the header's key is for (Ruling 3F-78, M5): the header's element
    // goes from one mode's page to the other's, and with it its stops' focus
    // nodes, while the picker still closes over them.
    for (final facts in const [exploreTvLowFacts, exploreTvMidFacts]) {
      final why = facts == exploreTvLowFacts ? 'TV-low' : 'a 4 GB TV';
      final explore = await _pump(
        tester,
        state: _both(ExploreMode.tmdb),
        preset: FormFactorPreset.tv,
        facts: facts,
      );
      await tester.pumpAndSettle();
      // The hero loads, and first focus waits on Search. Down past the hero's
      // skeleton to row 1's first card, Up past it again, then Left to the
      // source.
      expect(focusedStopId(), 'explore-search', reason: why);
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-tmdb.0.0', reason: why);
      await press(tester, 'U');
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-search', reason: why);
      await press(tester, 'L');
      await tester.pumpAndSettle();
      expect(focusedStopId(), 'explore-source', reason: why);
      final source = FocusManager.instance.primaryFocus;
      final header = tester.element(find.byType(ExploreHeader));

      // The picker, Anime and OK, then back again by Movies & Shows. The feed
      // shows the mode's page, a scroll view of its own, in the pick's turn.
      for (final (mode, key) in const [
        (ExploreMode.anime, 'D'),
        (ExploreMode.tmdb, 'U'),
      ]) {
        final to = '$why: to ${mode.name}';
        await press(tester, 'O');
        await tester.pumpAndSettle();
        await press(tester, key);
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'explore-sources.${mode.name}', reason: to);
        await press(tester, 'O');
        expect(
          explore.feed.calls,
          contains('setMode ${mode.name}'),
          reason: to,
        );
        explore.feed.emit(_both(mode));
        await _land(tester);
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is CustomScrollView &&
                widget.key == PageStorageKey<String>('explore.${mode.name}'),
          ),
          findsOneWidget,
          reason: to,
        );
        expect(focusedStopId(), 'explore-source', reason: to);
        expect(
          FocusManager.instance.primaryFocus,
          same(source),
          reason: '$to: the same focus node',
        );
        expect(
          tester.element(find.byType(ExploreHeader)),
          same(header),
          reason: to,
        );
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a TV no filter and no language brings a chip, and Down from '
      'the header reads the rows as they stand at the press', (tester) async {
    // Filters says there what a chip says elsewhere (plan 3S, decision 12). The
    // key rule reads the view as the key goes down (Task 3F-14), never one a
    // build kept: rows that land empty build neither the screen's frame nor the
    // header, and Down past them is the next row's.
    for (final facts in const [exploreTvLowFacts, exploreTvMidFacts]) {
      for (final mode in kExploreFeedModes) {
        final why =
            '${facts == exploreTvLowFacts ? 'TV-low' : 'a 4 GB TV'}, '
            '${mode.name}';
        ExploreFeedLive page({
          ExploreFilters filters = const ExploreFilters(),
          String language = kExploreDefaultLanguage,
          int generation = 1,
          bool landed = true,
        }) {
          final feed = exploreModeFeed(
            mode,
            filters: filters,
            generation: generation,
            hero: const ExploreHeroNone(),
            every: mode == ExploreMode.tmdb
                ? exploreTmdbRow(6)
                : exploreAnimeRow(6),
            rows: {
              for (final k in const [0, 1])
                k: landed ? const ExploreRowEmpty() : const ExploreRowLoading(),
            },
          );
          return mode == ExploreMode.tmdb
              ? exploreLive(language: language, tmdb: feed)
              : exploreLive(mode: mode, language: language, anime: feed);
        }

        final explore = await _pump(
          tester,
          state: page(landed: false),
          preset: FormFactorPreset.tv,
          facts: facts,
        );
        await tester.pumpAndSettle();
        // From first focus, row 1's first skeleton, Up to Search.
        expect(focusedStopId(), 'explore-${mode.name}.0.0', reason: why);
        await press(tester, 'U');
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'explore-search', reason: why);
        // A genre, a year, a rating and French, and rows 1 and 2 land empty.
        explore.feed.emit(
          page(filters: _filters, language: _french, generation: 3),
        );
        await _land(tester);
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'explore-search', reason: why);
        expect(find.byType(ExploreChipRow), findsNothing, reason: why);
        expect(exploreFiltersShow(tester).$1, 3, reason: why);
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'explore-${mode.name}.2.0', reason: why);
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('in hi and kn, right to left, and under Reduce Motion', (
    tester,
  ) async {
    (FakeConnection()..offline = true).use();
    for (final locale in const [Locale('hi'), Locale('kn')]) {
      final why = locale.languageCode;
      final l10n = lookupAppLocalizations(locale);
      final explore = await _pump(
        tester,
        state: _tmdbPage(
          filters: _filters,
          language: _french,
          rows: {
            0: const ExploreRowFailed(FailureReason.other),
            1: exploreTmdbRow(4),
            2: const ExploreRowEmpty(),
          },
        ),
        locale: locale,
      );
      _expectLaidOut(tester, chips: true, why: why);
      expect(find.text(l10n.exploreSourceMovies), findsOneWidget, reason: why);
      expect(find.text(l10n.exploreRowFailed), findsOneWidget, reason: why);
      expect(tester.takeException(), isNull, reason: why);

      // The no-key state, then the page's failure, in its words.
      explore.feed.emit(_needsKey(ExploreKeyState.missing));
      await _land(tester);
      expect(_state(tester).title, l10n.exploreNeedsTmdbKey, reason: why);
      expect(find.text(l10n.exploreNeedsTmdbKeyHint), findsOneWidget);
      expect(_stateButton(l10n.exploreAnime), findsOneWidget, reason: why);
      expect(_stateButton(l10n.accountTmdbEnter), findsOneWidget, reason: why);
      explore.feed.emit(_failed(FailureReason.offline));
      await _land(tester);
      expect(find.text(l10n.exploreLoadFailed), findsOneWidget, reason: why);
      expect(find.text(l10n.youreOffline), findsOneWidget, reason: why);
      expect(_stateButton(l10n.retry), findsOneWidget, reason: why);
      expect(tester.takeException(), isNull, reason: why);
    }

    // Right to left: the source at the right, the rows' first card on the
    // right gutter, the hero across the window, and the bands' extents kept.
    await _pump(
      tester,
      state: _tmdbPage(filters: _filters, language: _french),
      locale: const Locale('ar'),
    );
    _expectLaidOut(tester, chips: true, why: 'rtl');
    final context = tester.element(find.byType(ExploreScreen));
    expect(Directionality.of(context), TextDirection.rtl);
    final width = tester.view.physicalSize.width / 3;
    expect(
      find.text(lookupAppLocalizations(const Locale('ar')).exploreSourceMovies),
      findsOneWidget,
    );
    expect(
      tester.getRect(find.byType(NfPickerTitle)).right - NfPickerTitle.reach,
      closeTo(width - exploreSidesOf(context).start, 0.5),
    );
    final first = tester.getRect(
      find.descendant(of: _slot(0), matching: find.byType(NfPosterCard)).first,
    );
    expect(first.right, closeTo(width - context.nf.spacing.gutter, 0.5));
    final hero = tester.getRect(find.byType(ExploreHero));
    expect([hero.left, hero.width], [0, width]);
    expect(tester.takeException(), isNull);

    // Under Reduce Motion: the same page, and the hero holds still on its
    // first slide, where without it the hero turns to its second. The
    // slides have no art, so a turn waits for no picture.
    Finder slide(int n) => find.descendant(
      of: find.byType(NfHero),
      matching: find.text('Made-up film $n'),
    );
    for (final reduceMotion in [false, true]) {
      final why = reduceMotion ? 'reduced' : 'not reduced';
      await _pump(
        tester,
        state: _tmdbPage(filters: _filters, language: _french),
        reduceMotion: reduceMotion,
      );
      _expectLaidOut(tester, chips: true, why: why);
      expect(slide(1), findsWidgets, reason: why);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(slide(1), reduceMotion ? findsWidgets : findsNothing, reason: why);
      expect(slide(2), reduceMotion ? findsNothing : findsWidgets, reason: why);
      if (reduceMotion) {
        await tester.pump(const Duration(seconds: 12));
        expect(slide(1), findsWidgets, reason: why);
        expect(tester.hasRunningAnimations, isFalse, reason: why);
        expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
      }
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets('after a refused key the page builds its slots and its hero '
      'afresh, and each asks though the generation has not moved (carry '
      'C-B)', (tester) async {
    // The page at generation 1, its rows and hero asked.
    final explore = await _pump(tester, state: exploreLive());
    final first = _builtRows(tester);
    expect(
      _asks(explore.feed),
      unorderedEquals([
        for (final k in first) 'slotBuilt tmdb $k',
        'wantHero tmdb',
      ]),
    );
    final asked = _asks(explore.feed).length;

    // TMDB refused the key: the feed sets the rows idle with no new
    // generation, and the page shows the state, with no slot.
    explore.feed.emit(
      exploreLive(
        tmdb: exploreModeFeed(ExploreMode.tmdb, key: ExploreKeyState.refused),
      ),
    );
    await _land(tester);
    expect(_state(tester).title, 'TMDB refused the key');
    expect(find.byType(ExploreRowSlot, skipOffstage: false), findsNothing);
    expect(_asks(explore.feed), hasLength(asked));

    // The key usable again, the rows idle at the same generation: the slots
    // and the hero are built afresh, and each asks.
    explore.feed.emit(exploreLive());
    await _land(tester);
    final built = _builtRows(tester);
    expect(built, isNotEmpty);
    expect(
      _asks(explore.feed).sublist(asked),
      unorderedEquals([
        for (final k in built) 'slotBuilt tmdb $k',
        'wantHero tmdb',
      ]),
    );
  });

  testWidgets("a card menu's add runs under the screen's BookmarkAdds, whose "
      'scope the screen cancels as it goes', (tester) async {
    final explore = await _pump(
      tester,
      state: _tmdbPage(hero: const ExploreHeroIdle()),
    );
    await tester.longPress(
      find.byWidgetPredicate(
        (widget) =>
            widget is NfPosterCard && widget.stopId == 'explore-tmdb.0.1',
      ),
    );
    await tester.pumpAndSettle();
    final pending = explore.toggle.pending = Completer<bool>();
    await tester.tap(find.widgetWithText(NfMenuRow, 'Add to bookmarks'));
    await tester.pumpAndSettle();
    final add = explore.toggle.adds.single;
    expect(
      add.item.target,
      const TmdbTitle(TmdbKind.movie, 2, name: 'Made-up film 2'),
    );
    expect(add.scope.isCancelled, isFalse);

    // The screen goes: its scope, and the add's under it, are cancelled.
    await tester.pumpWidget(const SizedBox.shrink());
    expect(add.scope.isCancelled, isTrue);
    pending.complete(true);
    await tester.pump();
  });

  testWidgets('the hero asks once the page shows it', (tester) async {
    final script = ExploreScript();
    await _pumpReal(tester, script);
    // The day's trending once, then each of its five titles' details once.
    int trending() =>
        script.asked.where((ask) => ask.path == '/trending/all/day').length;
    int details() => script.asked
        .where((ask) => RegExp(r'^/(movie|tv)/\d+$').hasMatch(ask.path))
        .length;
    expect(trending(), 1);
    expect(details(), kExploreHeroSlides);
    expect(
      tester.widget<NfHero>(find.byType(NfHero)).slides,
      hasLength(kExploreHeroSlides),
    );

    // Frames, the rows' landings and a scroll ask it nothing more.
    _page(tester).jumpTo(300);
    await _settle(tester);
    _page(tester).jumpTo(0);
    await _settle(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(trending(), 1);
    expect(details(), kExploreHeroSlides);
    expect(tester.takeException(), isNull);
  });

  testWidgets('after an apply or a language change, every built row and the '
      'hero ask once again with the new filters, and an unbuilt row asks '
      'when it is built', (tester) async {
    final script = ExploreScript();
    await _pumpReal(tester, script);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ExploreScreen)),
    );
    ExploreModeFeed tmdb() =>
        (container.read(exploreFeedProvider) as ExploreFeedLive).tmdb;
    final controller = container.read(exploreControllerProvider.notifier);
    int details(int from) => script.asked
        .skip(from)
        .where((ask) => RegExp(r'^/(movie|tv)/\d+$').hasMatch(ask.path))
        .length;
    // While a filter narrows the page, rows 2 and 5 are gone, and the hero
    // reads the lists of rows 1 and 3, which it asks for if they aren't
    // built (plan 3S, decisions 16 and 18).
    const gone = {1, 4};
    const heroLists = {0, 2};

    /// Fails unless, since request [from], the list of each built row and
    /// each of the hero's were asked once, a list of both once in all, with
    /// what [asks] picks out, and no other row's: the feed's other rows idle.
    void expectAsked(int from, bool Function(ExploreAsk ask) asks, String why) {
      final built = _builtRows(tester);
      expect(built, isNotEmpty, reason: why);
      expect(built.length, lessThan(kExploreTmdbRows.length), reason: why);
      final lists = script.asked
          .skip(from)
          .where((ask) => ask.path.startsWith('/discover/'));
      expect(lists.every(asks), isTrue, reason: '$why: $lists');
      final asked = {...built, ...heroLists}.difference(gone);
      expect(lists, hasLength(asked.length), reason: '$why: $lists');
      expect(details(from), kExploreHeroSlides, reason: why);
      for (var k = 0; k < kExploreTmdbRows.length; k++) {
        expect(
          tmdb().rows[k] is ExploreRowIdle,
          !asked.contains(k),
          reason: '$why: row $k',
        );
      }
      expect(tmdb().hero, isA<ExploreHeroShown>(), reason: why);
    }

    // An apply: a new generation, each built row and the hero asked again,
    // with the genre, the year and the rating.
    final generation = tmdb().generation;
    var from = script.asked.length;
    controller.applyDraft(_filters);
    await _settle(tester);
    expect(tmdb().generation, isNot(generation));
    expectAsked(
      from,
      (ask) =>
          ask.query['with_genres'] == '28' &&
          ask.query['vote_average.gte'] == '7.0',
      'the apply',
    );

    // An unbuilt row that nothing has asked yet asks once it is built, with
    // the new filters.
    final unbuilt = [
      for (var k = 0; k < kExploreTmdbRows.length; k++)
        if (!{..._builtRows(tester), ...heroLists, ...gone}.contains(k)) k,
    ];
    from = script.asked.length;
    _page(tester).jumpTo(_page(tester).maxScrollExtent);
    await _settle(tester);
    final now = [
      for (final k in unbuilt)
        if (_builtRows(tester).contains(k)) k,
    ];
    expect(now, isNotEmpty);
    final asked = script.asked.skip(from).toList();
    expect(asked, hasLength(now.length));
    expect(
      asked.every((ask) => ask.query['with_genres'] == '28'),
      isTrue,
      reason: '$asked',
    );
    for (final k in now) {
      expect(tmdb().rows[k], isNot(isA<ExploreRowIdle>()), reason: 'row $k');
    }

    // Back at the top, the rows built afresh ask nothing: they landed.
    from = script.asked.length;
    _page(tester).jumpTo(0);
    await _settle(tester);
    expect(script.asked.skip(from), isEmpty);

    // A language change: a new generation again, each built row and the
    // hero asked once more, in French.
    final applied = tmdb().generation;
    from = script.asked.length;
    controller.applyDraft(_filters, language: _french);
    await _settle(tester);
    expect(tmdb().generation, isNot(applied));
    // The rows that landed after the apply are idle again at the new
    // generation unless built: the scroll above built the last ones.
    expectAsked(
      from,
      (ask) =>
          ask.query['with_original_language'] == 'fr' &&
          ask.query['with_genres'] == '28',
      'the language',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a row that came back with nothing is 0 high, and a pull asks it '
      'again with the rest: its titles come in at its place', (tester) async {
    // The slots tell the feed which rows are built, one that is 0 high too
    // (plan 3S, decision 14).
    const list = '/trending/tv/week';
    final script = ExploreScript()..empty = (ask) => ask.path == list;
    await _pumpReal(tester, script);
    int asked() => script.asked.where((ask) => ask.path == list).length;
    expect(kExploreTmdbRows[1], TmdbList.trendingTv);
    expect(asked(), 1);
    expect(tester.getSize(_slot(1)).height, 0);
    final rowTwo = tester.getTopLeft(_slot(2)).dy;
    expect(rowTwo, tester.getBottomLeft(_slot(0)).dy);

    // Frames alone ask it nothing more.
    await tester.pump(const Duration(seconds: 1));
    expect(asked(), 1);

    script.empty = null;
    await tester.fling(_pageView, const Offset(0, 400), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await _settle(tester);
    expect(asked(), 2);
    final height = tester.getSize(_slot(0)).height;
    expect(tester.getSize(_slot(1)).height, height);
    expect(tester.getTopLeft(_slot(2)).dy, moreOrLessEquals(rowTwo + height));
    expect(tester.takeException(), isNull);
  });

  // HOME-28, HOME-29 and R3-65 (Ruling 3F-33, I7): the page's own scroll
  // drives the shell's pills, as Home's does, over the real router; a
  // rail's sideways scroll, a scroll inside the page, is no scroll of the
  // page's, whichever way it goes. The router's harness has no artwork
  // scope, and no made-up title has art.
  testWidgets('phonePortrait: a scroll down Explore shrinks the bottom pill '
      "and a scroll up restores it; a rail's sideways scroll changes "
      'nothing; phoneLandscape: a scroll down hides the top pill', (
    tester,
  ) async {
    final overrides = [
      exploreFeedProvider.overrideWith(() => FixedExploreFeed(_tmdbPage())),
    ];

    /// Drags row 1's rail sideways by [dx].
    Future<void> slide(double dx) async {
      await tester.drag(
        find.descendant(of: _slot(0), matching: find.byType(Scrollable)).first,
        Offset(dx, 0),
      );
      await tester.pump();
    }

    // The phone's bottom pill (HOME-28, R3-65).
    await pumpRouterApp(tester, location: '/explore', overrides: overrides);
    await _land(tester);
    expect(find.byType(ExploreScreen), findsOneWidget);
    NfBottomPill bottom() => tester.widget(find.byType(NfBottomPill));
    expect(bottom().compact, isFalse);
    await tester.drag(_pageView, const Offset(0, -240));
    await tester.pump();
    expect(bottom().compact, isTrue);
    await tester.drag(_pageView, const Offset(0, 60));
    await tester.pump();
    expect(bottom().compact, isFalse);
    // Row 1's rail, in view: towards its end, a scroll the page's way
    // down would shrink the pill; and, the pill shrunk, back towards its
    // start, which the page's way up would restore. Neither does.
    var position = _page(tester).pixels;
    await slide(-200);
    expect(bottom().compact, isFalse, reason: 'a rail towards its end');
    expect(_page(tester).pixels, position, reason: 'the page stayed');
    await tester.drag(_pageView, const Offset(0, -60));
    await tester.pump();
    expect(bottom().compact, isTrue);
    position = _page(tester).pixels;
    await slide(150);
    expect(bottom().compact, isTrue, reason: 'a rail towards its start');
    expect(_page(tester).pixels, position, reason: 'the page stayed');

    // The landscape top pill (HOME-29, R3-65).
    await pumpRouterApp(
      tester,
      preset: FormFactorPreset.phoneLandscape,
      location: '/explore',
      overrides: overrides,
    );
    await _land(tester);
    NfTopPill top() => tester.widget(find.byType(NfTopPill));
    expect(top().hidden, isFalse);
    await tester.drag(_pageView, const Offset(0, -240));
    await tester.pump();
    expect(top().hidden, isTrue);
    await tester.drag(_pageView, const Offset(0, 60));
    await tester.pump();
    expect(top().hidden, isFalse);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets("an upright phone's header stays at the top as the page scrolls, "
      "on the page's colour before a word or a chip gets under it, and then "
      "nothing is touched through it; a tablet's pill stays with no ground, and "
      'what lies beside it is touched', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (size, scale) in const [
      (Size(390, 844), 1.0),
      (Size(360, 640), 2.0),
    ]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      for (final filters in const [ExploreFilters(), _filters]) {
        final why = '$size at $scale, ${filters.count} filters';
        final explore = await _pump(tester, state: _tmdbPage(filters: filters));
        tester.view.physicalSize =
            size * FormFactorPreset.phonePortrait.devicePixelRatio;
        await tester.pump();
        final band = tester.widget<PinnedBandSliver>(
          find.byType(PinnedBandSliver),
        );
        final header = tester.getRect(find.byType(ExploreHeader));
        final source = tester.getRect(exploreControlAt('explore-source'));
        final after = tester.getRect(exploreControlAt(exploreFiltersStop));

        // What scrolls under it first: the chips' pills, else the hero's words.
        final under = filters.isEmpty
            ? find.descendant(
                of: find.byType(ExploreHero),
                matching: find.byType(RichText),
              )
            : find.descendant(
                of: find.byType(ExploreChipRow),
                matching: find.byKey(const ValueKey<String>('nf.surface')),
              );
        final first = [
          for (final one in under.evaluate())
            tester.getTopLeft(find.byWidget(one.widget)).dy,
        ].reduce((a, b) => a < b ? a : b);
        expect(
          band.color,
          tester.element(find.byType(ExploreScreen)).nf.colors.base,
          reason: why,
        );
        expect(band.fade, greaterThan(0), reason: why);
        expect(
          first - header.bottom,
          greaterThanOrEqualTo(band.fade - precisionErrorTolerance),
          reason: why,
        );

        // Beside its controls the hero is touched, and then nothing is: at the
        // window's edge, since a title in large text reaches to Filters.
        final beside = Offset(source.left / 2, after.center.dy);
        expect(source.left, greaterThan(4), reason: why);
        await tester.tapAt(beside);
        await tester.pump();
        expect(explore.navigator.targets, hasLength(1), reason: why);
        for (final offset in [band.fade, 500.0]) {
          _page(tester).jumpTo(offset);
          await tester.pump();
          expect(tester.getRect(find.byType(ExploreHeader)), header);
          await tester.tapAt(beside);
          await tester.pump();
          expect(explore.navigator.targets, hasLength(1), reason: why);
        }
        expect(tester.takeException(), isNull, reason: why);
      }
    }
    tester.platformDispatcher.clearTextScaleFactorTestValue();

    final explore = await _pump(
      tester,
      state: _tmdbPage(),
      preset: FormFactorPreset.tabletPortrait,
    );
    final band = tester.widget<PinnedBandSliver>(find.byType(PinnedBandSliver));
    expect(band.color, isNull);
    final pill = tester.getRect(explorePill);
    for (final offset in [0.0, 60.0]) {
      _page(tester).jumpTo(offset);
      await tester.pump();
      expect(tester.getRect(explorePill), pill, reason: '$offset');
      expect(
        exploreControlAt('explore-source').hitTestable(),
        findsOneWidget,
        reason: '$offset',
      );
      // The hero, which lies beside it.
      explore.navigator.targets.clear();
      await tester.tapAt(Offset(pill.left - 60, pill.center.dy));
      await tester.pump();
      expect(explore.navigator.targets, hasLength(1), reason: '$offset');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets("the source's picker and Filters open over a scrolled phone page "
      'and close on it where it was, the header at its top', (tester) async {
    await _pumpInShell(tester, state: _tmdbPage(filters: _filters));
    final header = tester.getRect(find.byType(ExploreHeader));
    _page(tester).jumpTo(500);
    await tester.pumpAndSettle();
    for (final (stop, inside) in const [
      ('explore-source', 'explore-sources.tmdb'),
      (exploreFiltersStop, 'explore-filters-tabs.genre'),
    ]) {
      await _open(tester, stop);
      expect(findStop(inside), findsOneWidget, reason: stop);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(findStop(inside), findsNothing, reason: stop);
      expect(_page(tester).pixels, 500, reason: stop);
      expect(tester.getRect(find.byType(ExploreHeader)), header, reason: stop);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('off a TV arrow keys go from the header down into the hero it '
      'lies over, past the chips where they have a line of their own, and Up '
      'comes back', (tester) async {
    for (final (preset, filters, downs) in const [
      (FormFactorPreset.phonePortrait, ExploreFilters(), 1),
      (FormFactorPreset.phonePortrait, _filters, 2),
      (FormFactorPreset.phoneLandscape, ExploreFilters(), 1),
      (FormFactorPreset.tabletPortrait, ExploreFilters(), 1),
      (FormFactorPreset.tabletPortrait, _filters, 2),
      (FormFactorPreset.desktop, ExploreFilters(), 1),
      (FormFactorPreset.desktop, _filters, 2),
    ]) {
      final why = '${preset.name}, ${filters.count} filters';
      await _pump(
        tester,
        state: _tmdbPage(filters: filters),
        preset: preset,
      );
      stopNode('explore-search')!.requestFocus();
      await tester.pump();
      for (var down = 0; down < downs; down++) {
        expect(focusedStopId(), isNot(startsWith('explore-hero.')));
        await press(tester, 'D');
      }
      expect(focusedStopId(), startsWith('explore-hero.'), reason: why);
      expect(_page(tester).pixels, 0, reason: why);
      for (var ups = 0; ups < 4; ups++) {
        if (!focusedStopId()!.startsWith('explore-hero.')) break;
        await press(tester, 'U');
      }
      expect(
        focusedStopId(),
        anyOf(
          isIn(const ['explore-source', 'explore-search', exploreFiltersStop]),
          startsWith('explore-chips.'),
        ),
        reason: why,
      );
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  // -- The hold suite's ends off a TV (Ruling 3F-24) -----------------------

  // The arrows off a TV go through a row as it looks (`rowGroupOf`): its heading,
  // then its cards, then the next row's heading, and back up the same way.
  testWidgets(
    'on a desktop Down goes from the hero through the heading and the '
    'cards of each row, and Up back again',
    (tester) async {
      await _pump(
        tester,
        state: _tmdbPage(
          rows: {for (var k = 0; k < 8; k++) k: exploreTmdbRow(12)},
        ),
        preset: FormFactorPreset.desktop,
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(ExploreScreen));
      expect(
        FocusEngine.of(context)
            .focusStop(FocusMemory.routeKeyOf(context), 'explore-hero.art'),
        isTrue,
      );
      await tester.pumpAndSettle();
      // Every stop is read before any is judged, so a failure shows the whole way.
      final way = [
        ('D', 'explore-hero.info'),
        ('D', 'explore-hero.pause'),
        for (var row = 0; row < 3; row++) ...[
          ('D', 'explore-tmdb.$row.viewAll'),
          ('D', 'explore-tmdb.$row.0'),
        ],
        for (var row = 2; row >= 0; row--) ...[
          ('U', 'explore-tmdb.$row.viewAll'),
          ('U', row > 0 ? 'explore-tmdb.${row - 1}.0' : 'explore-hero.pause'),
        ],
        // From a card far from any heading Down enters the next row's cards.
        ('D', 'explore-tmdb.0.viewAll'),
        ('D', 'explore-tmdb.0.0'),
        for (var card = 1; card <= 5; card++) ('R', 'explore-tmdb.0.$card'),
        ('D', 'explore-tmdb.1.0'),
        ('U', 'explore-tmdb.1.viewAll'),
        ('U', 'explore-tmdb.0.5'),
      ];
      final met = <(String, String?)>[];
      for (final (key, _) in way) {
        await press(tester, key);
        await tester.pumpAndSettle();
        met.add((key, focusedStopId()));
      }
      expect(met, way);
      expect(tester.takeException(), isNull);
    },
  );

  // Ruling 3F-24: explore_dpad_hold_test's hold off a TV, on a phone at CI's
  // pixel_6 size, 411 × 914 dp, and in two wider windows, every row shown with
  // the 20 cards a row shows
  // at most. Off a TV first focus is nothing, so focus is put on row 1's
  // first card as the suite puts it, as code outside the focus engine asks.
  // Each press is drawn before the next, and where focus landed is read
  // after it. Where the engine lands is pinned here; the suite reads it from
  // exploreHoldEnds.
  for (final (window, pixelRatio, wide) in const [
    (Size(1080 / 2.625, 2400 / 2.625), 2.625, false),
    (Size(600, 960), 2.0, true),
    (Size(1280, 720), 2.0, true),
  ]) {
    testWidgets('${window.width.round()} dp wide, Right held 19 repeats from '
        'explore-tmdb.0.0 ends on explore-tmdb.0.19, and Down held 13 repeats '
        "from there on explore-tmdb.7.0, each row's heading and then its first "
        'card', (tester) async {
      await _pump(
        tester,
        state: exploreLive(
          tmdb: exploreModeFeed(
            ExploreMode.tmdb,
            hero: exploreTmdbHero(3),
            every: exploreTmdbRow(20),
          ),
        ),
      );
      tester.view
        ..physicalSize = window * pixelRatio
        ..devicePixelRatio = pixelRatio;
      await _land(tester);
      expect(
        focusedStopId(),
        isNull,
        reason: 'off a TV first focus is nothing',
      );
      final context = tester.element(find.byType(ExploreScreen));
      expect(
        FocusEngine.of(context)
            .focusStop(FocusMemory.routeKeyOf(context), 'explore-tmdb.0.0'),
        isTrue,
      );
      await _land(tester);
      expect(focusedStopId(), 'explore-tmdb.0.0');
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
      final ends = exploreHoldEnds.offTv;
      expect(landed, [
        for (var i = 1; i < 20; i++) 'explore-tmdb.0.$i',
        'explore-tmdb.0.19',
      ], reason: 'Right, press by press: the twentieth moves nothing');
      expect(
        'explore-tmdb.${ends.right.row}.${ends.right.kind}',
        'explore-tmdb.0.19',
        reason: "exploreHoldEnds' Right end off a TV",
      );
      expect(ends.downRepeats, 13, reason: "exploreHoldEnds' Down count");
      landed.clear();
      await hold(
        tester,
        'D',
        repeats: ends.downRepeats,
        initialDelay: const Duration(milliseconds: 400),
        wait: drawn,
      );
      expect(landed, [
        for (var k = 1; k <= 7; k++) ...[
          // In a wider window row 2's heading lies too far to the side of the
          // twentieth card: Down enters the row on its first card, and the last
          // press, under the last row, moves nothing.
          if (k > 1 || !wide) 'explore-tmdb.$k.viewAll',
          'explore-tmdb.$k.0',
        ],
        if (wide) 'explore-tmdb.7.0',
      ], reason: 'Down, press by press');
      expect(
        'explore-tmdb.${ends.down.row}.${ends.down.kind}',
        'explore-tmdb.7.0',
        reason: "exploreHoldEnds' Down end off a TV",
      );
      await tester.pump(const Duration(seconds: 1));
      expect(focusedStopId(), 'explore-tmdb.7.0');
      expect(tester.takeException(), isNull);
    });
  }

  // -- The goldens (Ruling 3F-29) --------------------------------------------

  // The pictures are drawn on Linux alone, so this checks on every host what
  // a TV's hold: each is taken once the card's ring, or the button, that has
  // focus has grown, as a person sees it (plan 3F's pictures' review, I2).
  testWidgets("a TV's pictures are taken once what has focus has grown, the "
      "failed row's on its Retry", (tester) async {
    // The pages with no shell first: the app's pump leaves its own address as
    // the one an app starts on.
    await _pump(
      tester,
      state: _needsKey(ExploreKeyState.missing),
      preset: FormFactorPreset.tv,
    );
    expect(tester.hasRunningAnimations, isTrue, reason: 'growing');
    await _showFocus(tester, 'explore-state.anime');
    final pairs = <String>[];
    await _showRowPairs(tester, (name) async => pairs.add(name));
    expect(pairs, ['shown_loading', 'failed_loading']);
    for (final (state, direction) in [
      (_tmdbPage(filters: _filters, language: _french), TextDirection.ltr),
      (_tmdbPage(filters: _filters, language: _french), TextDirection.rtl),
      (_animePage(), TextDirection.ltr),
    ]) {
      await _pumpInShell(
        tester,
        state: state,
        preset: FormFactorPreset.tv,
        textDirection: direction,
      );
      // The app's pump waits until nothing moves, so the card has grown here.
      await _showFocus(tester, 'explore-hero.art');
    }
    expect(tester.takeException(), isNull);
  });

  // TMDB mode with a genre, a year, a rating and a language chosen, in the
  // app's shell: the hero from the page's top, the header and the chips over
  // it, and the rows, the first of them on to its cards; on a TV the header
  // above the hero's card, Filters with its count, and no chip. The master
  // holds the app's black page and the shell's bars as a person sees them, and
  // the TV's content line past the rail. Both ways in one case: left to right,
  // then right to left.
  for (final (title, preset, name) in const [
    ('golden: TMDB mode on a phone', FormFactorPreset.phonePortrait, 'phone'),
    (
      'golden: TMDB mode on a phone held sideways',
      FormFactorPreset.phoneLandscape,
      'phone_sideways',
    ),
    (
      'golden: TMDB mode on a tablet',
      FormFactorPreset.tabletPortrait,
      'tablet',
    ),
    (
      'golden: TMDB mode on a desktop at 1,280 × 720',
      FormFactorPreset.desktop,
      'desktop',
    ),
    ('golden: TMDB mode on a TV', FormFactorPreset.tv, 'tv'),
  ]) {
    testWidgets(title, (tester) async {
      for (final direction in const [TextDirection.ltr, TextDirection.rtl]) {
        await _pumpInShell(
          tester,
          state: _tmdbPage(filters: _filters, language: _french),
          preset: preset,
          textDirection: direction,
        );
        if (preset == FormFactorPreset.desktop) {
          tester.view.physicalSize =
              const Size(1280, 720) * preset.devicePixelRatio;
          await tester.pump();
        }
        if (preset.isTv) await _showFocus(tester, 'explore-hero.art');
        await expectLater(
          find.byType(AppShell),
          matchesGoldenFile(
            'goldens/explore_screen_tmdb_${name}_${direction.name}.png',
          ),
        );
      }
    }, skip: skipGoldens);
  }

  // Large text (rule 7C-R5): the source on two lines with no EXPLORE over it, and
  // the rows' names whole, each beside View all's arrow alone.
  testWidgets('golden: TMDB mode on a phone at 200 % text', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    for (final direction in const [TextDirection.ltr, TextDirection.rtl]) {
      await _pumpInShell(tester, state: _tmdbPage(), textDirection: direction);
      await expectLater(
        find.byType(AppShell),
        matchesGoldenFile(
          'goldens/explore_screen_tmdb_phone_large_${direction.name}.png',
        ),
      );
      _page(tester).jumpTo(520);
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(AppShell),
        matchesGoldenFile(
          'goldens/explore_screen_rows_phone_large_${direction.name}.png',
        ),
      );
    }
  }, skip: skipGoldens);

  // The header keeps room for three lines, which the longest name of a source
  // needs. The tests have no font for Kannada: boxes stand for its letters, and
  // the first word is made smaller to stay whole, so two lines do here.
  testWidgets('golden: a source on three lines on a phone at 200 % text', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await _pump(tester, state: _tmdbPage(), locale: const Locale('kn'));
    final source = find.byType(NfPickerTitle);
    expect(tester.widget<NfPickerTitle>(source).lines, 3);
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/explore_screen_source_three_lines_phone.png'),
    );
  }, skip: skipGoldens);

  testWidgets("golden: a phone's page scrolled, its header on black over the "
      'rows', (tester) async {
    await _pumpInShell(
      tester,
      state: _tmdbPage(filters: _filters, language: _french),
    );
    _page(tester).jumpTo(420);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/explore_screen_tmdb_phone_scrolled.png'),
    );
  }, skip: skipGoldens);

  // The hero with no slide (plan 3S, decision 15): what its card says, with its
  // button, which has focus on a TV. Where nothing matches the filters no row is
  // left under it; where there is nothing here, a TV's focus is on row 1.
  for (final (title, preset, name) in const [
    (
      'golden: a hero with no slide on a phone',
      FormFactorPreset.phonePortrait,
      'phone',
    ),
    ('golden: a hero with no slide on a TV', FormFactorPreset.tv, 'tv'),
  ]) {
    testWidgets(title, (tester) async {
      for (final (none, said) in const [
        (ExploreNoSlides.failed, 'failed'),
        (ExploreNoSlides.nothingMatches, 'no_match'),
        (ExploreNoSlides.nothingHere, 'nothing'),
      ]) {
        final unmatched = none == ExploreNoSlides.nothingMatches;
        await _pumpInShell(
          tester,
          state: _tmdbPage(
            filters: unmatched ? _filters : const ExploreFilters(),
            hero: ExploreHeroNone(none),
            rows: unmatched
                ? {
                    for (var k = 0; k < kExploreTmdbRows.length; k++)
                      k: const ExploreRowEmpty(),
                  }
                : null,
          ),
          preset: preset,
        );
        if (preset.isTv) {
          await _showFocus(
            tester,
            none == ExploreNoSlides.nothingHere
                ? 'explore-tmdb.0.0'
                : 'explore-hero.art',
          );
        }
        await expectLater(
          find.byType(AppShell),
          matchesGoldenFile('goldens/explore_screen_hero_${said}_$name.png'),
        );
      }
    }, skip: skipGoldens);
  }

  for (final (title, preset, name) in const [
    (
      'golden: Anime mode on a phone, with the Title Lang chip',
      FormFactorPreset.phonePortrait,
      'phone',
    ),
    ('golden: Anime mode on a TV', FormFactorPreset.tv, 'tv'),
  ]) {
    testWidgets(title, (tester) async {
      await _pumpInShell(tester, state: _animePage(), preset: preset);
      if (preset.isTv) await _showFocus(tester, 'explore-hero.art');
      await expectLater(
        find.byType(AppShell),
        matchesGoldenFile('goldens/explore_screen_anime_$name.png'),
      );
    }, skip: skipGoldens);
  }

  for (final (title, preset, name) in const [
    (
      "golden: the source's picker on a phone, a sheet",
      FormFactorPreset.phonePortrait,
      'phone',
    ),
    (
      "golden: the source's picker on a tablet, a popover",
      FormFactorPreset.tabletPortrait,
      'tablet',
    ),
    (
      "golden: the source's picker on a TV, a side panel",
      FormFactorPreset.tv,
      'tv',
    ),
  ]) {
    testWidgets(title, (tester) async {
      await _pumpInShell(tester, state: _tmdbPage(), preset: preset);
      await _open(tester, 'explore-source', preset: preset);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/explore_screen_source_$name.png'),
      );
    }, skip: skipGoldens);
  }

  for (final (title, preset, name) in const [
    (
      'golden: the no-key state on a phone',
      FormFactorPreset.phonePortrait,
      'phone',
    ),
    ('golden: the no-key state on a TV', FormFactorPreset.tv, 'tv'),
  ]) {
    testWidgets(title, (tester) async {
      await _pump(
        tester,
        state: _needsKey(ExploreKeyState.missing),
        preset: preset,
      );
      if (preset.isTv) await _showFocus(tester, 'explore-state.anime');
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/explore_screen_needs_key_$name.png'),
      );
    }, skip: skipGoldens);
  }

  testWidgets("golden: the page's failure on a phone", (tester) async {
    await _pump(tester, state: _failed(FailureReason.offline));
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/explore_screen_failed_phone.png'),
    );
  }, skip: skipGoldens);

  testWidgets('golden: a row in each of its states on a TV', (tester) async {
    await _showRowPairs(
      tester,
      (name) => expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/explore_screen_rows_${name}_tv.png'),
      ),
    );
  }, skip: skipGoldens);

  for (final (title, preset, name) in const [
    (
      'golden: TMDB mode on a phone under Reduce Motion',
      FormFactorPreset.phonePortrait,
      'phone',
    ),
    (
      'golden: TMDB mode on a TV under Reduce Motion',
      FormFactorPreset.tv,
      'tv',
    ),
  ]) {
    testWidgets(title, (tester) async {
      await _pumpInShell(
        tester,
        state: _tmdbPage(filters: _filters, language: _french),
        preset: preset,
        reduceMotion: true,
      );
      await expectLater(
        find.byType(AppShell),
        matchesGoldenFile('goldens/explore_screen_tmdb_${name}_reduced.png'),
      );
    }, skip: skipGoldens);
  }
}

/// Lets what has focus on a TV grow to how a person sees it, a card's ring or
/// a button's larger size, which takes 150 ms, and checks that it has grown
/// and that it is [stop].
Future<void> _showFocus(WidgetTester tester, String stop) async {
  await tester.pump(const Duration(milliseconds: 200));
  expectFocus(stop);
  expect(tester.hasRunningAnimations, isFalse, reason: '$stop: grown');
}

/// Pumps a TV's page with rows 1 to 5 shown, loading, empty, failed and
/// loading, and calls [draw] with the name of each pair of those that are there,
/// `shown_loading` and then `failed_loading`, once the pair shows.
///
/// A TV's view holds two rows, so the page is scrolled to row 1's slot, and
/// then to the failed row's. Focus is where a person has it: on row 1's first
/// card, one Down from the hero, and then on the failed row's Retry, two Downs
/// on, past the empty row, which is gone (Ruling 3F-19; plan 3S, decision 17).
Future<void> _showRowPairs(
  WidgetTester tester,
  Future<void> Function(String name) draw,
) async {
  await _pump(
    tester,
    state: _tmdbPage(
      rows: {
        0: exploreTmdbRow(6),
        1: const ExploreRowLoading(),
        2: const ExploreRowEmpty(),
        3: const ExploreRowFailed(FailureReason.other),
      },
    ),
    preset: FormFactorPreset.tv,
  );
  final rows = tester.getRect(find.byType(ExploreHero)).bottom;
  final extent = exploreRowExtentOf(
    tester.element(find.byType(ExploreScreen)),
    ExploreRowShape.posters,
  );
  final view = tester.view.physicalSize / tester.view.devicePixelRatio;
  for (final (first, above, name, downs, stop) in const [
    (0, 0, 'shown_loading', 1, 'explore-tmdb.0.0'),
    (3, 2, 'failed_loading', 2, 'explore-tmdb.3.retry'),
  ]) {
    for (var down = 0; down < downs; down++) {
      await press(tester, 'D');
      await tester.pumpAndSettle();
    }
    _page(tester).jumpTo(rows + above * extent);
    await tester.pump();
    await _showFocus(tester, stop);
    // Both rows whole in the view, the page at rest there.
    final slots = {
      for (final slot in tester.widgetList<ExploreRowSlot>(
        find.byType(ExploreRowSlot),
      ))
        slot.index: tester.getRect(find.byWidget(slot)),
    };
    expect(slots[first]?.top, 0, reason: name);
    expect(
      slots[first + 1]?.bottom,
      lessThanOrEqualTo(view.height),
      reason: name,
    );
    await draw(name);
  }
}
