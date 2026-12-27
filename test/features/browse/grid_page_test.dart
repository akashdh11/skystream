// Plan 3B (Task 3B-5; Rulings 3B-11 to 3B-14, 3B-13 amended by Ruling 3B-33's
// I1, and Ruling 3B-39): the grid page, which every View all and the add-on
// catalog push.
//
// - **The header:** the source's title, else the target's name, else View All,
//   with the source's subtitle; off a TV a Back named as Material names it,
//   the stop grid-back, which pops the page; none on a TV.
// - **The filters:** All, then each of the source's, as chips over the grid;
//   the one in force selected, and a tap on another reloads page 0 under it.
// - **The grid:** an NfPosterCard for each item, at the grid's cell width, its
//   poster through NfArtwork, its stop grid.<index>; a tap opens its title.
// - **The frame:** the app's base colour, clear of the system's bars, and the
//   page's and the filter row's offsets kept apart in the page's storage.
// - **The pager:** pages load until the view is full, an empty first page and
//   pages that fit the view included, then as the person nears the end, one at
//   a time; a later page that fails shows "Couldn't load more" with Retry; a
//   page landing moves nothing above it; a page covered by another asks for
//   nothing until it is shown again.
// - **The states,** and page 0's one fade of 150 ms.
// - **A TV's focus,** a filter change starting the grid's focus memory afresh
//   (Ruling 3B-39), right to left, Reduce Motion, 200 % text, and the goldens.
// - **A tab return** (plan 3E, Task 3E-1b; Rulings 3E-3 and 3E-4; I5): a list
//   that comes back from the kept lists is laid out at its kept offset in its
//   first frame, under its kept filter, with no fade; a stale list's
//   background refresh moves focus to the focused card's place in the new
//   list, unless a key has gone down since or focus doesn't show. The page
//   leaves the tree and is built anew on its route (_pumpReturning), its
//   controller going and coming with it, as on a tab switch.
// - **A card's menu** (plan 3E, Task 3E-5; Ruling 3E-11; R3-35 to R3-38,
//   IX-20): a long press, a right click, the ⋯, Shift+F10, the Menu key and
//   OK held each open it, a sheet on a phone, a popover at the pointer on a
//   desktop and the side panel on a TV: View details, which opens the title,
//   then Add to bookmarks, or Remove from bookmarks when a bookmark was made
//   from the card's address. Its cases run over a real BookmarkStore on a
//   database in memory and a toggle that notes each add and remove
//   (_Bookmarks), under a toast host, as the app's.
//
// The page is hosted as the shell hosts a screen (pumpAppScreen), under an
// NfArtworkScope whose cache manager never answers (SilentCacheManager), with
// gridSourceProvider giving a FakeGridSource whose pages the test answers
// (test/support/grid_fakes.dart, with settleGridPage, which lets an answer
// land), and the app navigator a FakeNavigator. Right to left is
// Arabic (1E Ruling 30). The goldens skip off Linux (skipGoldens); the
// kit-goldens workflow and the Ubuntu round draw their masters, and none is
// committed. Every address is synthetic.
import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart' show NativeDatabase;
import 'package:flutter/foundation.dart' show debugPrint, mapEquals;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        FocusEngine,
        FocusGroup,
        FocusGroupKind,
        FocusMemory,
        InitialFocus,
        NfArtwork,
        NfArtworkScope,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfChip,
        NfContext,
        NfEmptyState,
        NfIconButton,
        NfIcons,
        NfMenuRow,
        NfPageHeader,
        NfPopoverSurface,
        NfPosterCard,
        NfPosterGrid,
        NfSheetSurface,
        NfSkeleton,
        NfSpinner,
        NfSpinnerSize,
        NfToastHost,
        NfTokens,
        NfTvPanelSurface,
        PassThroughArtworkUrlResolver,
        tvPx;
import 'package:sky_core/sky_core.dart'
    show
        AniListTitle,
        DeviceFacts,
        GridTarget,
        ProviderSectionGrid,
        ProviderTitle;
import 'package:sky_data/sky_data.dart'
    show AppDatabase, Bookmark, BookmarkStore;
import 'package:sky_extensions/sky_extensions.dart' show CallScope;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        MaterialUiFinders,
        TestStop,
        expectFocus,
        findStop,
        focusedStopId,
        hold,
        press,
        recordOffsets,
        skipGoldens,
        tabTo;
import 'package:skystream/common/browse/bookmark_toggle.dart';
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/grid_page_controller.dart';
import 'package:skystream/common/browse/grid_page_state.dart'
    show GridPageState, GridPhase;
import 'package:skystream/common/browse/grid_source.dart';
import 'package:skystream/common/browse/grid_sources.dart';
import 'package:skystream/common/browse/kept_lists.dart'
    show KeptList, KeptLists, kKeptListMaxAge, keptListsProvider;
import 'package:skystream/common/browse/provider_section_seeds.dart'
    show ProviderSectionSeeds, providerSectionSeedsProvider;
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/data/data_providers.dart'
    show bookmarkStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/browse/browse.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;
import 'package:skystream/l10n/generated/app_localizations_en.dart';
import 'package:talker/talker.dart' as tk show LogLevel;

import '../../support/app_golden.dart';
import '../../support/title_seed_of.dart' show takeTitleSeed;
import '../developer/support/fakes.dart';
import '../../support/fake_connection.dart';
import '../../support/grid_fakes.dart';
import '../../support/page_names.dart';
import '../../support/silent_cache_manager.dart';
import '../home/support/home_screen_fakes.dart'
    show homePhoneFacts, tvLowFacts, tvMidFacts;

final _l10n = AppLocalizationsEn();

/// A section's View all, named as the screen that opened it named it.
const _target = ProviderSectionGrid(
  'home-providers',
  'trending',
  name: 'Trending',
);

/// The same section, opened with no name.
const _nameless = ProviderSectionGrid('home-providers', 'trending');

/// Two genres.
const _filters = [
  GridFilter(id: 'drama', label: 'Drama'),
  GridFilter(id: 'comedy', label: 'Comedy'),
];

/// The key of the page a pushed grid page is pushed over.
const _openerKey = ValueKey<String>('opener');

/// What a pumped page runs over: the source of its grid, the navigator it
/// opens titles through, and the cache its posters are asked of.
typedef _Page = ({
  FakeGridSource source,
  FakeNavigator navigator,
  SilentCacheManager cache,
});

_Page _page(FakeGridSource? source) => (
  source: source ?? FakeGridSource(),
  navigator: FakeNavigator(),
  cache: SilentCacheManager(),
);

/// [child] under an artwork scope whose cache is [cache].
Widget _scoped(SilentCacheManager cache, Widget child) => NfArtworkScope(
  resolver: const PassThroughArtworkUrlResolver(),
  cacheManager: cache,
  child: child,
);

/// The overrides a page of [page] runs under: its source for every target,
/// its navigator, and the device's [facts].
List<Override> _overrides(_Page page, {DeviceFacts facts = homePhoneFacts}) => [
  gridSourceProvider.overrideWith((ref, target) => page.source),
  appNavigatorProvider.overrideWithValue(page.navigator),
  deviceFactsProvider.overrideWithValue(facts),
];

/// One add a [_Toggle] was asked: the item, the address it is made from, and
/// the scope its load runs under.
typedef _Add = ({BrowseItem item, String madeFrom, CallScope scope});

/// [BookmarkToggle], faked: it notes each add and remove, and answers each
/// add with [answer], or, while [pending] is set, when the case completes
/// it. The toggle's own tests are its rules'.
final class _Toggle implements BookmarkToggle {
  /// Every add asked, in order.
  final adds = <_Add>[];

  /// Every bookmark removed, in order.
  final removes = <Bookmark>[];

  /// What each add answers: whether it added.
  bool answer = true;

  /// What an add answers instead, once the case completes it, while set: an
  /// add still running.
  Completer<bool>? pending;

  @override
  Future<bool> add(
    BrowseItem item, {
    required String madeFrom,
    required CallScope scope,
  }) async {
    adds.add((item: item, madeFrom: madeFrom, scope: scope));
    return pending?.future ?? answer;
  }

  @override
  Future<void> remove(Bookmark bookmark) async => removes.add(bookmark);
}

/// The bookmarks a case's pages read and write: a real store on a database
/// in memory, its streams closing at once, closed at the case's end, which
/// each card's menu reads its state from; and a [_Toggle]. One for a case,
/// whatever it pumps, so one database is open at a time.
final class _Bookmarks {
  _Bookmarks() {
    addTearDown(db.close);
  }

  final db = AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );

  late final store = BookmarkStore(db);

  final toggle = _Toggle();

  /// The overrides that put the store and the toggle under the page.
  List<Override> get overrides => [
    bookmarkStoreProvider.overrideWithValue(store),
    bookmarkToggleProvider.overrideWithValue(toggle),
  ];

  /// Bookmarks the title at [url] as made from [madeFrom].
  Future<Bookmark> save(String url, {required String madeFrom}) async {
    final bookmark = Bookmark(
      url: url,
      title: url,
      posterUrl: '',
      contentType: 'movie',
      addedAtMs: 1,
      madeFrom: madeFrom,
    );
    await store.add(bookmark);
    return bookmark;
  }
}

/// Pumps the grid page of [target] as the shell hosts a screen, over
/// [source], or a FakeGridSource of its defaults: no title, no subtitle, no
/// filter and two caption lines. Page 0 is asked for, and not answered.
///
/// [nested] puts the page on a navigator of its own inside the app's, as a
/// tab's navigator holds it in the shell. With [bookmarks], the page's
/// cards' menus read and write them, and a toast host is above the page, as
/// the app's is above its navigator.
Future<_Page> _pump(
  WidgetTester tester, {
  FakeGridSource? source,
  GridTarget target = _target,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  DeviceFacts facts = homePhoneFacts,
  Locale? locale,
  bool reduceMotion = false,
  bool nested = false,
  _Bookmarks? bookmarks,
  List<Override> more = const [],
}) async {
  final page = _page(source);
  final grid = _scoped(page.cache, GridPage(target: target));
  final screen = bookmarks == null
      ? grid
      : NfToastHost(
          suppressed: const AlwaysStoppedAnimation<bool>(false),
          child: grid,
        );
  await pumpAppScreen(
    tester,
    nested
        ? Navigator(
            onGenerateRoute: (_) =>
                MaterialPageRoute<void>(builder: (_) => screen),
          )
        : screen,
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ..._overrides(page, facts: facts),
      ...?bookmarks?.overrides,
      ...more,
    ],
  );
  return page;
}

/// The open menu's row that says [label].
Finder _menuRow(String label) => find.widgetWithText(NfMenuRow, label);

/// The labels of the rows of the menu that is open, top down.
List<String> _menuRows(WidgetTester tester) => [
  for (final row in tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)))
    row.label,
];

/// Lets a card's menu open, and settle.
///
/// The menu reads its card's bookmark state first, from a query stream of
/// the database in memory (`BookmarkStore.watchMadeFrom`), which answers on
/// the real event loop and never in the test's fake time. So real time
/// passes, a little at a time, until the menu has built its rows, and then
/// the frames that open it are drawn.
Future<void> _menuOpens(WidgetTester tester) async {
  for (var i = 0; i < 100 && find.byType(NfMenuRow).evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// Right-clicks at [at] with a mouse, and lets the menu it opens open.
Future<void> _rightClick(WidgetTester tester, Offset at) async {
  final mouse = await tester.createGesture(
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await mouse.down(at);
  await mouse.up();
  await mouse.removePointer();
  await _menuOpens(tester);
}

/// Presses Shift+F10, and lets the menu it opens open.
Future<void> _shiftF10(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.f10);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await _menuOpens(tester);
}

/// Pumps the page as [_pump] does, with [bookmarks], and answers page 0 with
/// [items], or six [gridItems]; then lets it land.
Future<_Page> _pumpCards(
  WidgetTester tester,
  _Bookmarks bookmarks, {
  List<BrowseItem>? items,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
}) async {
  final page = await _pump(
    tester,
    preset: preset,
    locale: locale,
    bookmarks: bookmarks,
  );
  page.source.fetches.single.answer(items ?? gridItems(6));
  await settleGridPage(tester);
  return page;
}

/// Pumps a page of its own, and the grid page of [_target] pushed over it, as
/// a View all pushes it, and lets the push end.
Future<_Page> _pumpPushed(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
}) async {
  final page = _page(null);
  await pumpAppScreen(
    tester,
    const SizedBox.expand(key: _openerKey),
    preset: preset,
    overrides: _overrides(page),
  );
  unawaited(
    Navigator.of(tester.element(find.byKey(_openerKey))).push(
      MaterialPageRoute<void>(
        builder: (_) => _scoped(page.cache, const GridPage(target: _target)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return page;
}

/// Lets what an answer changed land: the answer resumes the page's controller
/// in a microtask, at the end of the first pump, and the second draws the
/// frame that builds it; that frame's own work after it, the pager's look
/// below the grid included, runs at its end.
Future<void> _land(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// What [request] asked for: its page, how many items came before it, and
/// its filter.
(int, int, String?) _asked(GridRequest request) =>
    (request.page, request.loaded, request.filter);

/// What [source] has been asked for, in order.
List<(int, int, String?)> _askedOf(FakeGridSource source) => [
  for (final request in source.requests) _asked(request),
];

/// The card of item [i], by its stop.
Finder _card(int i) => find.byWidgetPredicate(
  (widget) => widget is NfPosterCard && widget.stopId == 'grid.$i',
  description: 'card $i',
);

/// The focus group whose id is [id].
Finder _group(String id) => find.byWidgetPredicate(
  (widget) => widget is FocusGroup && widget.id == id,
  description: 'the group $id',
);

/// The chip that says [label].
Finder _chip(String label) => find.widgetWithText(NfChip, label);

/// The [k]th chip, All being the 0th, by its stop.
Finder _chipAt(int k) => find.byWidgetPredicate(
  (widget) => widget is NfChip && widget.stopId == 'grid-filters.$k',
  description: 'chip $k',
);

/// The pager's spinner, wherever it is built: on screen, or below it.
final Finder _spinner = find.byType(NfSpinner, skipOffstage: false);

/// The opacity the content's fade holds now.
Animation<double> _opacity(WidgetTester tester) => tester
    .widget<SliverFadeTransition>(find.byType(SliverFadeTransition))
    .opacity;

/// A context of the page, under its theme, form factor and text scale.
BuildContext _context(WidgetTester tester) =>
    tester.element(find.byType(GridPage));

NfTokens _tokens(WidgetTester tester) => _context(tester).nf;

/// The window in dp.
Size _window(WidgetTester tester) =>
    tester.view.physicalSize / tester.view.devicePixelRatio;

/// The grid's layout across the whole window, as the page lays it out.
({int columns, double cellWidth, double rowExtent}) _layout(
  WidgetTester tester, {
  int captionLines = 2,
}) => NfPosterGrid.layoutOf(
  _context(tester),
  _window(tester).width,
  captionLines: captionLines,
);

/// The page's vertical scroll position.
ScrollPosition _position(WidgetTester tester) => tester
    .stateList<ScrollableState>(find.byType(Scrollable))
    .firstWhere((state) => state.widget.axisDirection == AxisDirection.down)
    .position;

/// Which way the header's Back glyph is drawn: the sign of its horizontal
/// scale on the screen, 1 as the glyph is and -1 mirrored.
double _way(WidgetTester tester) => tester
    .renderObject<RenderBox>(
      find.descendant(
        of: find.descendant(
          of: find.byType(NfIconButton),
          matching: find.byType(Icon),
        ),
        matching: find.byType(RichText),
      ),
    )
    .getTransformTo(null)
    .entry(0, 0)
    .sign;

/// The disc of the header's Back.
final Finder _disc = find.descendant(
  of: find.byType(NfIconButton),
  matching: find.byKey(const ValueKey('nf.surface')),
);

/// The skeleton boxes, in the order they were built.
Finder get _skeletonBoxes => find.byWidgetPredicate(
  (widget) => widget is NfSkeleton && widget.height != null,
  description: 'skeleton boxes',
);

/// The empty state the page shows.
NfEmptyState _state(WidgetTester tester) =>
    tester.widget<NfEmptyState>(find.byType(NfEmptyState));

/// The page's controller, which a test drives as the app may, with no key and
/// no tap.
GridPageController _controllerOf(WidgetTester tester) {
  final context = _context(tester);
  return ProviderScope.containerOf(context, listen: false).read(
    gridPageControllerProvider(
      _target,
      FocusMemory.routeKeyOf(context),
    ).notifier,
  );
}

/// The footer's Retry, wherever it is built: on screen, or below it.
final Finder _moreRetry = findStop('grid-more-retry', skipOffstage: false);

/// Pumps the page on a TV, over [count] cards with more to come, whose page 1
/// failed: "Couldn't load more" and its Retry under the grid, the page at its
/// top, focus on card 1 (Ruling 3B-44).
Future<_Page> _failedFooter(WidgetTester tester, int count) async {
  final page = await _pump(tester, preset: FormFactorPreset.tv);
  page.source.fetches.single.answer(gridItems(count), more: true);
  await settleGridPage(tester);
  if (page.source.requests.length < 2) {
    // A view and more below: a scroll to the end asks for page 1.
    final position = _position(tester);
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    await tester.pump();
  }
  expect(_askedOf(page.source).last, (1, count, null));
  page.source.fetches.last.fail(const GridFetchFailed(FailureReason.offline));
  await settleGridPage(tester);
  _position(tester).jumpTo(0);
  await tester.pump();
  final context = _context(tester);
  expect(
    FocusEngine.of(context)
        .focusStop(FocusMemory.routeKeyOf(context), 'grid.0'),
    isTrue,
  );
  await settleGridPage(tester);
  expectFocus('grid.0');
  expect(_moreRetry, findsOneWidget);
  return page;
}

/// Pumps the page on a TV whose page 0 failed, focus on its Retry, over a
/// source of [filters] with [initialFilter] in force; [nested] as for
/// [_pump].
Future<_Page> _failedPage0(
  WidgetTester tester, {
  List<GridFilter> filters = const [],
  String? initialFilter,
  bool nested = false,
}) async {
  final page = await _pump(
    tester,
    preset: FormFactorPreset.tv,
    source: FakeGridSource(filters: filters, initialFilter: initialFilter),
    nested: nested,
  );
  page.source.fetches.single.fail(const GridFetchFailed(FailureReason.offline));
  await settleGridPage(tester);
  expectFocus('grid-retry');
  return page;
}

/// Records which stop has focus after each event of a hold of Down at
/// Android's cadence: a first repeat 400 ms after the key goes down, then one
/// each 50 ms, each event followed by a frame.
Future<List<String?>> _holdDown(WidgetTester tester, {int repeats = 12}) async {
  final seen = <String?>[];
  await hold(
    tester,
    'D',
    repeats: repeats,
    initialDelay: const Duration(milliseconds: 400),
    wait: (time) async {
      await tester.pump();
      seen.add(focusedStopId());
      await tester.pump(time);
    },
  );
  return seen;
}

/// Ends [fetch], a page 0's, as [outcome] names: `loaded` with 12 cards,
/// `failed` again, `empty` or `unavailable`.
void _endAs(FakeGridFetch fetch, String outcome) => switch (outcome) {
  'loaded' => fetch.answer(gridItems(12)),
  'failed' => fetch.fail(const GridFetchFailed(FailureReason.timeout)),
  'empty' => fetch.answer(const []),
  _ => fetch.fail(const GridUnavailable()),
};

/// Pushes a page whose one stop is `over` on [navigator] with no key, as a
/// link or an intent opens one, and pumps the frame that builds it: focus is
/// on `over` (Ruling 3B-50).
Future<void> _cover(WidgetTester tester, NavigatorState navigator) async {
  unawaited(
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => const Center(child: TestStop('over', autofocus: true)),
      ),
    ),
  );
  await tester.pump();
  expectFocus('over');
}

/// A page whose grid page leaves the tree and comes back: what it runs over,
/// and the switch that shows the grid page or takes it away.
typedef _Return = ({_Page page, ValueNotifier<bool> shown});

/// Pumps the grid page of [_target] as [_pump] does, over [source], under a
/// switch that takes it out of the tree and builds it anew on its route, as
/// a tab switch unmounts a tab's page and its return builds it again: under
/// the same page storage, route key and kept lists (plan 3E).
///
/// With [rail] the page is on a navigator of its own, beside the stop `rail`,
/// as the shell has a tab beside its rail.
Future<_Return> _pumpReturning(
  WidgetTester tester, {
  FakeGridSource? source,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  bool reduceMotion = false,
  bool rail = false,
}) async {
  final page = _page(source);
  final shown = ValueNotifier<bool>(true);
  addTearDown(shown.dispose);
  final tab = _scoped(
    page.cache,
    ValueListenableBuilder<bool>(
      valueListenable: shown,
      builder: (_, on, _) =>
          on ? const GridPage(target: _target) : const SizedBox.expand(),
    ),
  );
  await pumpAppScreen(
    tester,
    rail
        ? Row(
            children: [
              const TestStop('rail'),
              Expanded(
                child: Navigator(
                  onGenerateRoute: (_) =>
                      MaterialPageRoute<void>(builder: (_) => tab),
                ),
              ),
            ],
          )
        : tab,
    preset: preset,
    reduceMotion: reduceMotion,
    overrides: _overrides(page),
  );
  return (page: page, shown: shown);
}

/// The app's kept lists, which the page under [tester] keeps its list in.
KeptLists _keptLists(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(Scaffold)),
  listen: false,
).read(keptListsProvider);

/// The key of the route the page is on, which its list is kept by.
Object _routeKey(WidgetTester tester) =>
    FocusMemory.routeKeyOf(tester.element(find.byType(Scaffold)));

/// Takes the grid page of [page] out of the tree, as a tab switch away does:
/// it keeps its offset in its route's page storage, its list stays in the
/// kept lists, and its controller goes with it. With [stale], the list is let
/// grow past `kKeptListMaxAge` meanwhile, so its return refreshes it.
Future<void> _away(
  WidgetTester tester,
  _Return page, {
  bool stale = false,
}) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(Scaffold)),
    listen: false,
  );
  final controller = gridPageControllerProvider(_target, _routeKey(tester));
  page.shown.value = false;
  await tester.pump();
  expect(find.byType(GridPage), findsNothing);
  expect(container.read(controller.exists), isFalse, reason: 'it went with it');
  expect(_keptLists(tester).read(_routeKey(tester)), isNotNull);
  if (stale) {
    await tester.pump(kKeptListMaxAge + const Duration(minutes: 1));
  }
}

/// Builds the grid page of [page] anew on its route, as a tab return does,
/// and pumps the frame that first lays it out. Gives the grid's offset in
/// that frame, read as soon as it is laid out, before any work the page
/// does after it.
Future<double> _back(WidgetTester tester, _Return page) async {
  page.shown.value = true;
  double? laidOut;
  // Added before the frame builds the page, so it runs before what the
  // page's build adds after the frame, a jump of its own included.
  tester.binding.addPostFrameCallback(
    (_) => laidOut = _position(tester).pixels,
  );
  await tester.pump();
  return laidOut!;
}

/// Item [index]'s title as a refresh may bring it back: the same title at
/// the same address, which its listing now calls something else.
BrowseItem _renamed(int index) {
  final target = gridItem(index).target as ProviderTitle;
  return BrowseItem(
    title: 'Title $index, renamed',
    target: ProviderTitle(
      target.plugin,
      target.address,
      name: 'Title $index, renamed',
    ),
  );
}

/// The index of the first card wholly in the page's view.
int _firstWholeCard(WidgetTester tester) {
  final view = tester.getRect(find.byType(CustomScrollView));
  int? first;
  for (final element in find.byType(NfPosterCard).evaluate()) {
    final box = element.renderObject! as RenderBox;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final stop = (element.widget as NfPosterCard).stopId!;
    final index = int.parse(stop.substring('grid.'.length));
    if (rect.top >= view.top && rect.bottom <= view.bottom) {
      if (first == null || index < first) first = index;
    }
  }
  expect(first, isNotNull, reason: 'a card wholly in view');
  return first!;
}

/// The cards the grid has built, in view or in its cache, by their index:
/// each the widget its element holds, which a card built again replaces.
Map<int, NfPosterCard> _cardsBuilt(WidgetTester tester) => {
  for (final card in tester.widgetList<NfPosterCard>(
    find.byType(NfPosterCard, skipOffstage: false),
  ))
    card.order!: card,
};

/// Checks that the grid kept [grid], its element, and built each card of
/// [before] again, each now the new list's item `from + index`.
void _expectBuiltAgain(
  WidgetTester tester,
  Element grid,
  Map<int, NfPosterCard> before, {
  required int from,
  required String why,
}) {
  expect(
    tester.element(find.byType(NfPosterGrid)),
    same(grid),
    reason: '$why: the grid keeps its element',
  );
  final after = _cardsBuilt(tester);
  expect(after.keys, containsAll(before.keys), reason: why);
  for (final MapEntry(key: i, value: card) in before.entries) {
    expect(after[i], isNot(same(card)), reason: '$why: card $i');
    expect(after[i]!.title, 'Title ${from + i}', reason: '$why: card $i');
  }
}

/// Takes the grid page of [page] away from its list's very end, and brings it
/// back (Ruling 3E-32). Checks that its first frame lays it out at the list's
/// end, short of where it left, as the kept list draws no footer, with no
/// error; that nothing was asked inside that layout, and [asking] once after
/// it; and that the offset then holds, with nothing springing back.
Future<void> _expectBackAtEnd(
  WidgetTester tester,
  _Return page, {
  required (int, int, String?) asking,
}) async {
  final source = page.page.source;
  final left = _position(tester).pixels;
  await _away(tester, page);
  final asked = source.requests.length;
  int? askedInLayout;
  // Read after the first frame, before the frame's own work after it.
  tester.binding.addPostFrameCallback(
    (_) => askedInLayout = source.requests.length,
  );
  final first = await _back(tester, page);
  expect(tester.takeException(), isNull, reason: 'its first frame');
  final end = _position(tester).maxScrollExtent;
  expect(first, end, reason: 'its first frame lays it out at its end');
  expect(left, greaterThan(end), reason: 'it left past that end');
  expect(askedInLayout, asked, reason: 'nothing asked inside the layout');
  expect(_askedOf(source).skip(asked).toList(), [
    asking,
  ], reason: 'asked once, after the frame');
  // Nothing springs back: the offset holds over the frames after it.
  final offsets = recordOffsets(_position(tester));
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  expect(tester.takeException(), isNull);
  expect([offsets, _position(tester).pixels], [isEmpty, first]);
  expect(source.requests, hasLength(asked + 1));
}

/// Pumps the grid page of [_target] on a TV over [source], 30 titles with
/// more, puts focus on the footer's Retry once page 1 fails, at the very end,
/// takes the page away and brings it back (Ruling 3E-33(a)): the kept list
/// draws no footer. Gives the grid's offset in the return's first frame.
Future<(_Return, double)> _backFromFooterRetry(
  WidgetTester tester, {
  FakeGridSource? source,
}) async {
  final page = await _pumpReturning(
    tester,
    source: source,
    preset: FormFactorPreset.tv,
  );
  final fetches = page.page.source.fetches;
  fetches.single.answer(gridItems(30), more: true);
  await settleGridPage(tester);
  await press(tester, 'DDDD');
  expectFocus('grid.24');
  fetches.last.fail(const GridFetchFailed(FailureReason.offline));
  await settleGridPage(tester);
  await press(tester, 'D');
  expectFocus('grid-more-retry');
  await tester.pumpAndSettle();
  await _away(tester, page);
  return (page, await _back(tester, page));
}

/// The stop the grid page's InitialFocus names for its route's entry, which
/// the shell's entry into the tab reads too.
String _entryNamed(WidgetTester tester) => tester
    .widget<InitialFocus>(
      find.descendant(
        of: find.byType(GridPage),
        matching: find.byType(InitialFocus),
      ),
    )
    .stopId;

/// Pumps the grid page of [_target] on a TV over 24 titles with focus on card
/// 6, takes it away for longer than a list stays fresh, and brings it back:
/// card 6 has focus again, and the background refresh's page 0 is asked, not
/// yet answered.
Future<_Return> _returnedAtCard6(WidgetTester tester) async {
  final page = await _pumpReturning(tester, preset: FormFactorPreset.tv);
  final source = page.page.source;
  source.fetches.single.answer(gridItems(24));
  await settleGridPage(tester);
  await press(tester, 'RRRRR');
  expectFocus('grid.5');
  await _away(tester, page, stale: true);
  await _back(tester, page);
  await tester.pumpAndSettle();
  expectFocus('grid.5');
  expect(source.requests.last.background, isTrue);
  return page;
}

/// The page's state, as its controller holds it.
GridPageState _stateOf(WidgetTester tester) {
  final context = _context(tester);
  return ProviderScope.containerOf(
    context,
    listen: false,
  ).read(gridPageControllerProvider(_target, FocusMemory.routeKeyOf(context)));
}

void main() {
  setUpAll(loadAppTestFonts);

  // -- The header ------------------------------------------------------------

  testWidgets(
    "the title is the source's, else the target's name, else View all, and the subtitle the source's",
    (tester) async {
      NfPageHeader header() =>
          tester.widget<NfPageHeader>(find.byType(NfPageHeader));

      await _pump(
        tester,
        source: FakeGridSource(title: 'Popular movies', subtitle: 'Cinemeta'),
      );
      expect(
        [header().title, header().subtitle],
        ['Popular movies', 'Cinemeta'],
      );
      expect(find.text('Popular movies'), findsOneWidget);
      expect(find.text('Cinemeta'), findsOneWidget);
      expect(find.text('Trending'), findsNothing);

      await _pump(tester);
      expect([header().title, header().subtitle], ['Trending', null]);
      expect(find.text('Trending'), findsOneWidget);

      await _pump(
        tester,
        source: FakeGridSource(subtitle: 'Cinemeta'),
        target: _nameless,
      );
      expect([header().title, header().subtitle], [_l10n.viewAll, 'Cinemeta']);
      expect(find.text(_l10n.viewAll), findsOneWidget);

      // The fallback is the app's View all, in the person's language.
      await _pump(tester, target: _nameless, locale: const Locale('hi'));
      expect(header().title, 'सभी देखें');
    },
  );

  testWidgets(
    "off a TV, Back is named by MaterialLocalizations' back tooltip, registers grid-back, and pops the page",
    (tester) async {
      final semantics = tester.ensureSemantics();
      // Disposed in a finally block and not with addTearDown: the framework's
      // end-of-test check runs before the tear-downs (1E Ruling 26).
      try {
        for (final preset in [
          FormFactorPreset.phonePortrait,
          FormFactorPreset.desktop,
        ]) {
          final why = preset.name;
          final page = await _pumpPushed(tester, preset: preset);
          final context = _context(tester);
          final name = MaterialLocalizations.of(context).backButtonTooltip;
          expect(name, 'Back', reason: why);
          final back = find.ancestor(
            of: findStop('grid-back'),
            matching: find.byType(NfIconButton),
          );
          expect(back, findsOneWidget, reason: why);
          // Its touch target in the middle of the bar (`NfSizes.barMiddle`).
          expect(
            tester.getRect(back).center.dy,
            closeTo(preset == FormFactorPreset.desktop ? 52 : 28, 0.01),
            reason: why,
          );
          expect(find.byMaterialTooltip(name), findsOneWidget, reason: why);
          expect(
            tester.getSemantics(back),
            isSemantics(label: name, isButton: true, hasTapAction: true),
            reason: why,
          );
          // A stop of the page's route: the engine focuses it by its id.
          final route = FocusMemory.routeKeyOf(context);
          expect(
            FocusEngine.of(context).focusStop(route, 'grid-back'),
            isTrue,
            reason: why,
          );
          await tester.pump();
          expectFocus('grid-back');

          await tester.tap(back);
          await tester.pumpAndSettle();
          expect(find.byType(GridPage), findsNothing, reason: why);
          expect(find.byKey(_openerKey), findsOneWidget, reason: why);
          // Leaving cancels the page in flight, and its late answer is
          // dropped.
          final fetch = page.source.fetches.single;
          expect(fetch.request.scope.isCancelled, isTrue, reason: why);
          fetch.answer(gridItems(3));
          await _land(tester);
          expect(tester.takeException(), isNull, reason: why);
        }
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets('a weak TV builds no row past the view, and a stronger one the '
      'next', (tester) async {
    for (final facts in [tvLowFacts, tvMidFacts]) {
      await tester.pumpWidget(const SizedBox.shrink());
      final page = await _pump(
        tester,
        preset: FormFactorPreset.tv,
        facts: facts,
      );
      page.source.fetches.single.answer(gridItems(40));
      await settleGridPage(tester);
      final past = [
        for (final card
            in find.byType(NfPosterCard, skipOffstage: false).evaluate())
          if (tester
                  .getRect(find.byWidget(card.widget, skipOffstage: false))
                  .top >=
              540)
            card,
      ];
      expect(past, facts == tvLowFacts ? isEmpty : isNotEmpty);
    }
  });

  testWidgets("its title is the page's name for a screen reader", (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, source: FakeGridSource(title: 'Trending'));
    await settleGridPage(tester);
    expect(routeNames(), ['Trending']);
    semantics.dispose();
  });

  testWidgets('on a TV the header has no Back', (tester) async {
    await _pump(tester, preset: FormFactorPreset.tv);
    expect(find.byType(NfIconButton), findsNothing);
    expect(findStop('grid-back'), findsNothing);
    expect(find.byMaterialTooltip('Back'), findsNothing);
    // The title alone heads the page: on the gutter, the board's 56 px down.
    final title = tester.getRect(find.text('Trending'));
    expect(title.left, closeTo(_tokens(tester).spacing.gutter, 0.01));
    expect(title.top, closeTo(tvPx(56), 0.01));
  });

  // -- The filters -----------------------------------------------------------

  testWidgets(
    'a source with filters shows All then each filter as a chip over the grid, the one in force selected; a tap selects another, which reloads page 0',
    (tester) async {
      final page = await _pump(
        tester,
        source: FakeGridSource(filters: _filters, initialFilter: 'comedy'),
      );
      expect(_askedOf(page.source), [(0, 0, 'comedy')]);
      await settleGridPage(tester);
      page.source.fetches.single.answer(gridItems(6));
      await settleGridPage(tester);

      List<(String, String?, int?, bool)> chips() => [
        for (final chip in tester.widgetList<NfChip>(find.byType(NfChip)))
          (chip.label, chip.stopId, chip.order, chip.selected),
      ];
      expect(chips(), [
        ('All', 'grid-filters.0', 0, false),
        ('Drama', 'grid-filters.1', 1, false),
        ('Comedy', 'grid-filters.2', 2, true),
      ]);
      expect(
        tester.widget<FocusGroup>(_group('grid-filters')).kind,
        FocusGroupKind.chips,
      );
      // In a row from the gutter, start to end, over the grid, with the
      // header's gap to the cards between them.
      final tokens = _tokens(tester);
      final rects = [
        for (final label in ['All', 'Drama', 'Comedy'])
          tester.getRect(_chip(label)),
      ];
      expect(rects.first.left, closeTo(tokens.spacing.gutter, 0.01));
      expect(rects[1].left - rects[0].right, closeTo(8, 0.01));
      expect(rects[2].left - rects[1].right, closeTo(8, 0.01));
      expect({for (final rect in rects) rect.top}, hasLength(1));
      final card = tester.getRect(_card(0));
      expect(
        card.top - rects.first.bottom,
        closeTo(tokens.spacing.headerToCards, 0.01),
      );
      expect(
        rects.first.top - tester.getRect(find.byType(NfPageHeader)).bottom,
        closeTo(tokens.spacing.headerToCards, 0.01),
      );

      // A tap on Drama cancels the page shown, and asks for page 0 under
      // Drama: the grid empties, and its skeleton shows meanwhile.
      final shown = page.source.fetches.single.request.scope;
      await tester.tap(_chip('Drama'));
      await tester.pump();
      expect(_askedOf(page.source), [(0, 0, 'comedy'), (0, 0, 'drama')]);
      expect(shown.isCancelled, isTrue);
      await tester.pump();
      expect(_card(0), findsNothing);
      expect(_skeletonBoxes, findsWidgets);
      expect([for (final chip in chips()) chip.$4], [false, true, false]);

      // All is no filter.
      await tester.tap(_chip('All'));
      await tester.pump();
      expect(_askedOf(page.source).last, (0, 0, null));
      await tester.pump();
      expect([for (final chip in chips()) chip.$4], [true, false, false]);
      // The filter in force asks for nothing.
      await tester.tap(_chip('All'));
      await tester.pump();
      expect(page.source.requests, hasLength(3));
    },
  );

  testWidgets(
    'a source with none shows no row, and the grid sits directly under the header',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        final why = preset.name;
        final page = await _pump(tester, preset: preset);
        page.source.fetches.single.answer(gridItems(6));
        await settleGridPage(tester);
        expect(find.byType(NfChip), findsNothing, reason: why);
        expect(_group('grid-filters'), findsNothing, reason: why);
        final tokens = _tokens(tester);
        final header = tester.getRect(find.byType(NfPageHeader));
        final card = tester.getRect(_card(0));
        expect(
          card.top - header.bottom,
          closeTo(tokens.spacing.headerToCards, 0.01),
          reason: why,
        );
        expect(card.left, closeTo(tokens.spacing.gutter, 0.01), reason: why);
        expect(_position(tester).pixels, 0, reason: why);
      }
    },
  );

  // -- The grid ----------------------------------------------------------------

  testWidgets(
    "each card is an NfPosterCard at the grid's cell width, its poster through NfArtwork.expand with the item's headers and its title as the fallback, stop grid.<index> with order index",
    (tester) async {
      const headers = {'Referer': 'https://site.test'};
      final items = [
        for (var i = 0; i < 6; i++)
          BrowseItem(
            title: 'Title $i',
            target: gridItem(i).target,
            posterUrl: 'https://img.test/poster/$i.jpg',
            artHeaders: headers,
            year: 2000 + i,
          ),
      ];
      final page = await _pump(tester);
      page.source.fetches.single.answer(items);
      await settleGridPage(tester);

      final grid = tester.widget<NfPosterGrid>(find.byType(NfPosterGrid));
      expect([grid.id, grid.itemCount, grid.captionLines], ['grid', 6, 2]);
      final layout = _layout(tester);
      for (var i = 0; i < items.length; i++) {
        final card = tester.widget<NfPosterCard>(_card(i));
        expect(
          [card.width, card.title, card.stopId, card.order],
          [layout.cellWidth, 'Title $i', 'grid.$i', i],
          reason: 'card $i',
        );
        final art = card.artwork as NfArtwork;
        expect(
          [
            art.url,
            art.kind,
            art.headers,
            art.fallbackTitle,
            art.width,
            art.height,
          ],
          [
            'https://img.test/poster/$i.jpg',
            ArtworkKind.poster,
            headers,
            'Title $i',
            null,
            null,
          ],
          reason: 'card $i',
        );
        // The card's box is its cell: its width, and the row's extent.
        expect(
          tester.getSize(_card(i)),
          Size(layout.cellWidth, layout.rowExtent),
          reason: 'card $i',
        );
      }
      // A menu, opened by its options and by its ⋯, named More options
      // (plan 3E, Task 3E-5; R3-35); no badge or hover line yet.
      final first = tester.widget<NfPosterCard>(_card(0));
      expect(
        [
          first.onOptions != null,
          first.moreLabel,
          first.badges,
          first.hoverLine,
        ],
        [true, 'More options', isEmpty, null],
      );
      // The posters are fetched with the item's headers.
      expect(
        {for (final asked in page.cache.asked) asked.url},
        {for (final item in items) item.posterUrl},
      );
      expect(
        page.cache.asked.every((asked) => mapEquals(asked.headers, headers)),
        isTrue,
      );
    },
  );

  testWidgets(
    "a card's subtitle is its year at two caption lines, and none at one",
    (tester) async {
      for (final lines in [2, 1]) {
        final page = await _pump(
          tester,
          source: FakeGridSource(captionLines: lines),
        );
        page.source.fetches.single.answer(gridItems(3));
        await settleGridPage(tester);
        expect(
          tester.widget<NfPosterGrid>(find.byType(NfPosterGrid)).captionLines,
          lines,
        );
        for (var i = 0; i < 3; i++) {
          expect(
            tester.widget<NfPosterCard>(_card(i)).subtitle,
            lines == 2 ? '${2000 + i}' : isNull,
            reason: '$lines lines, card $i',
          );
        }
        expect(find.text('2001'), lines == 2 ? findsOneWidget : findsNothing);
      }
    },
  );

  testWidgets('a tap on a card opens its title through the app navigator', (
    tester,
  ) async {
    final page = await _pump(tester);
    final items = gridItems(6);
    page.source.fetches.single.answer(items);
    await settleGridPage(tester);
    await tester.tap(_card(4));
    await tester.pump();
    expect(page.navigator.targets, [items[4].target]);
    expect(
      takeTitleSeed(tester, GridPage, items[4].target),
      TitleSeed(items[4]),
      reason: 'the page starts with the card (plan 4A, contract 4)',
    );
  });

  // Beyond the brief: the page's frame (Ruling 3B-11), and its offsets.

  testWidgets(
    "the page paints the app's base colour, keeps clear of the system's bars at the top and both sides, and ends above the bottom bar",
    (tester) async {
      // A phone with a notch at the top and at each side, and a home
      // indicator: 47, 10 and 34 dp, at its density of 3.
      const bars = FakeViewPadding(left: 30, top: 141, right: 30, bottom: 102);
      tester.view.viewPadding = bars;
      tester.view.padding = bars;
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      final page = await _pump(tester);
      page.source.fetches.single.answer(gridItems(30));
      await settleGridPage(tester);
      final tokens = _tokens(tester);
      final gutter = tokens.spacing.gutter;
      final width = _window(tester).width;
      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(GridPage),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color, tokens.colors.base);
      final back = find.ancestor(
        of: findStop('grid-back'),
        matching: find.byType(NfIconButton),
      );
      expect(tester.getRect(back).center.dy, closeTo(47 + 28, 0.01));
      expect(tester.getRect(_disc).left, closeTo(10 + gutter, 0.01));
      expect(tester.getRect(_card(0)).left, closeTo(10 + gutter, 0.01));
      expect(
        tester.getRect(_card(2)).right,
        closeTo(width - 10 - gutter, 0.01),
      );
      // At the end, the last row ends 24 dp above the home indicator.
      final position = _position(tester);
      position.jumpTo(position.maxScrollExtent);
      await tester.pump();
      expect(
        tester.getRect(_card(29)).bottom,
        closeTo(_window(tester).height - 34 - 24, 0.01),
      );

      // The skeleton the same, on a view too short for it.
      await _pump(tester, preset: FormFactorPreset.phoneLandscape);
      final loading = _position(tester);
      expect(loading.maxScrollExtent, greaterThan(0));
      loading.jumpTo(loading.maxScrollExtent);
      await tester.pump();
      final lowest = [
        for (final element in _skeletonBoxes.evaluate())
          tester.getRect(find.byWidget(element.widget)).top,
      ].reduce((a, b) => a > b ? a : b);
      // The grid's width is the window's less the bars at its sides.
      final layout = NfPosterGrid.layoutOf(
        _context(tester),
        _window(tester).width - 20,
      );
      expect(
        lowest + layout.rowExtent,
        closeTo(_window(tester).height - 34 - 24, 0.01),
      );
    },
  );

  testWidgets(
    'the page and its filter row keep their offsets apart: a page built again starts where it was, and its chips where they were',
    (tester) async {
      final key = ValueNotifier<Key>(const ValueKey<int>(1));
      addTearDown(key.dispose);
      final page = _page(
        FakeGridSource(
          filters: const [
            GridFilter(id: 'scifi', label: 'Science fiction'),
            GridFilter(id: 'docs', label: 'Documentary'),
            GridFilter(id: 'animation', label: 'Animation'),
            GridFilter(id: 'thriller', label: 'Thriller'),
            GridFilter(id: 'romance', label: 'Romance'),
          ],
        ),
      );
      await pumpAppScreen(
        tester,
        _scoped(
          page.cache,
          ValueListenableBuilder<Key>(
            valueListenable: key,
            builder: (_, built, _) => GridPage(key: built, target: _target),
          ),
        ),
        overrides: _overrides(page),
      );
      page.source.fetches.single.answer(gridItems(30));
      await settleGridPage(tester);
      ScrollPosition along() => tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byType(SingleChildScrollView),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      // The chips along, then the page down: each keeps its offset.
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(-150, 0),
      );
      await tester.pumpAndSettle();
      final across = along().pixels;
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();
      final down = _position(tester).pixels;
      expect([down, across], everyElement(greaterThan(0)));
      expect(down, isNot(across));

      // Built again, as a tab's page is under the same storage: each scroll
      // view starts at its own offset.
      key.value = const ValueKey<int>(2);
      await tester.pump();
      expect(page.source.requests, hasLength(1), reason: 'the same list');
      expect(_position(tester).pixels, down);
      // The chips are scrolled out of view with the page: read where they are.
      final chips = tester
          .stateList<ScrollableState>(
            find.byType(Scrollable, skipOffstage: false),
          )
          .firstWhere(
            (state) => state.widget.axisDirection == AxisDirection.right,
          );
      expect(chips.position.pixels, across);
    },
  );

  // -- The pager ---------------------------------------------------------------

  testWidgets(
    'pages load until the view is full: while less than one view of the grid lies below, loadMore is called',
    (tester) async {
      // A desktop has seven columns: a page of seven items is one row, and
      // the view takes several to fill.
      final page = await _pump(tester, preset: FormFactorPreset.desktop);
      final source = page.source;
      expect(_layout(tester).columns, 7);
      for (var n = 0; ; n++) {
        expect(_askedOf(source), [
          for (var p = 0; p <= n; p++) (p, p * 7, null),
        ], reason: 'page $n');
        source.fetches[n].answer(gridItems(7, from: n * 7), more: true);
        // The page lands and is laid out; the pager looks after the frame,
        // before the spinner's row is added.
        await tester.pump();
        final position = _position(tester);
        final short = position.extentAfter < position.viewportDimension;
        await tester.pump();
        expect(
          source.requests,
          hasLength(short ? n + 2 : n + 1),
          reason:
              'page $n landed with ${position.extentAfter} dp below, in a '
              'view of ${position.viewportDimension}',
        );
        await tester.pump(const Duration(milliseconds: 300));
        if (!short) break;
        expect(n, lessThan(12), reason: 'the view never filled');
      }
      expect(
        source.requests.length,
        greaterThan(3),
        reason: 'the first pages fit the view',
      );
      // At rest with a view below, the pager asks for nothing more.
      final asked = source.requests.length;
      await tester.pump(const Duration(seconds: 1));
      expect(source.requests, hasLength(asked));
    },
  );

  testWidgets(
    'a page 0 with no items but more asks for page 1 at once: an empty grid still pages',
    (tester) async {
      final page = await _pump(tester);
      page.source.fetches.single.answer(const [], more: true);
      await _land(tester);
      expect(_askedOf(page.source), [(0, 0, null), (1, 0, null)]);
      page.source.fetches[1].answer(gridItems(4));
      await settleGridPage(tester);
      expect(find.byType(NfPosterCard), findsNWidgets(4));
      expect(page.source.requests, hasLength(2));
    },
  );

  // Ruling 3B-46 (the 3B-5 review's M3): an empty later page ends the list,
  // so a source that answers empty pages with more is asked once, not after
  // every frame, and nothing draws at rest.
  testWidgets(
    'a source that answers its later pages empty with more is asked for one, then no more: the list ends, and nothing draws at rest',
    (tester) async {
      // A grid that leaves the view short, then an empty page 1 with more.
      final page = await _pump(tester);
      page.source.fetches.single.answer(gridItems(3), more: true);
      await _land(tester);
      expect(_askedOf(page.source), [(0, 0, null), (1, 3, null)]);
      page.source.fetches[1].answer(const [], more: true);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(_askedOf(page.source), [(0, 0, null), (1, 3, null)]);
      expect(find.byType(NfPosterCard), findsNWidgets(3));
      expect(_spinner, findsNothing, reason: 'no next page loads');
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);

      // The same from an empty page 0: the list is empty.
      final empty = await _pump(tester);
      empty.source.fetches.single.answer(const [], more: true);
      await _land(tester);
      empty.source.fetches[1].answer(const [], more: true);
      await settleGridPage(tester);
      expect(_askedOf(empty.source), [(0, 0, null), (1, 0, null)]);
      expect(_state(tester).title, 'Nothing to show here');
    },
  );

  testWidgets(
    'a view made taller loads more once less than a view of the grid lies below it',
    (tester) async {
      final page = await _pump(tester, preset: FormFactorPreset.desktop);
      page.source.fetches.single.answer(gridItems(42), more: true);
      await settleGridPage(tester);
      final position = _position(tester);
      expect(
        position.extentAfter,
        greaterThanOrEqualTo(position.viewportDimension),
      );
      expect(page.source.requests, hasLength(1));
      // The window grows taller, with no scroll and no page landing.
      tester.view.physicalSize = const Size(1440, 1700);
      await tester.pump();
      await tester.pump();
      expect(position.extentAfter, lessThan(position.viewportDimension));
      expect(_askedOf(page.source), [(0, 0, null), (1, 42, null)]);
    },
  );

  // Beyond the brief: a page covered by another is not laid out, so its
  // metrics are those it had as it was covered.
  testWidgets(
    'a page that lands while the grid is covered asks for no next one; shown again, the pager looks below the grid',
    (tester) async {
      final page = await _pump(tester);
      final source = page.source;
      // Two cards, one short row: page 1 is asked for.
      source.fetches.single.answer(gridItems(2), more: true);
      await settleGridPage(tester);
      expect(_askedOf(source), [(0, 0, null), (1, 2, null)]);
      // A page over the grid, as a title opens over it.
      final navigator = Navigator.of(_context(tester));
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const SizedBox.expand()),
        ),
      );
      await tester.pumpAndSettle();
      // Page 1 lands under it and fills the row, with more to come: the grid
      // asks for nothing while it is covered.
      source.fetches[1].answer(gridItems(1, from: 2), more: true);
      await _land(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(source.requests, hasLength(2));
      // Back to the grid: three cards in the one row, so no extent changed,
      // and the view is still short, so page 2 is asked for.
      navigator.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(_askedOf(source).last, (2, 3, null));
      expect(find.byType(NfPosterCard), findsNWidgets(3));
    },
  );

  testWidgets(
    'pages that fit the view stop when the source has no more, the view still short',
    (tester) async {
      final page = await _pump(tester, preset: FormFactorPreset.desktop);
      page.source.fetches.single.answer(gridItems(3), more: true);
      await _land(tester);
      expect(_askedOf(page.source), [(0, 0, null), (1, 3, null)]);
      page.source.fetches[1].answer(gridItems(3, from: 3));
      await settleGridPage(tester);
      final position = _position(tester);
      expect(position.extentAfter, lessThan(position.viewportDimension));
      await tester.pump(const Duration(seconds: 1));
      expect(page.source.requests, hasLength(2));
      expect(_spinner, findsNothing);
      expect(find.text("Couldn't load more"), findsNothing);
      expect(find.byType(NfPosterCard), findsNWidgets(6));
    },
  );

  testWidgets('a scroll toward the end loads the next page, one at a time', (
    tester,
  ) async {
    final page = await _pump(tester);
    final source = page.source;
    source.fetches.single.answer(gridItems(30), more: true);
    await settleGridPage(tester);
    expect(source.requests, hasLength(1), reason: 'views of the grid below');

    final position = _position(tester);
    // Drags, and tells whether that left less than a view below, and how much
    // was asked for by then. The pager hears the drag's own scroll
    // notifications, and asks as it moves, before a frame lays the page out:
    // the spinner of the page that loads makes room of its own below, a view
    // again perhaps.
    Future<({bool short, int asked})> dragTowardTheEnd() async {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      final end = (
        short: position.extentAfter < position.viewportDimension,
        asked: source.requests.length,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      return end;
    }

    // Drags until one leaves less than a view below, each before it asking for
    // nothing, and that one for a page as it moves.
    Future<void> dragUntilItAsks({required int asked}) async {
      var drag = await dragTowardTheEnd();
      while (!drag.short) {
        expect(
          source.requests,
          hasLength(asked),
          reason: 'a view below at ${position.pixels}',
        );
        drag = await dragTowardTheEnd();
      }
      expect(drag.asked, asked + 1, reason: 'asked for during the drag');
    }

    await dragUntilItAsks(asked: 1);
    expect(_askedOf(source), [(0, 0, null), (1, 30, null)]);
    // More scrolling while page 1 loads asks for nothing more.
    for (var i = 0; i < 3; i++) {
      await dragTowardTheEnd();
    }
    expect(source.requests, hasLength(2));

    // Page 1 lands below; the next drags toward the new end ask for page 2.
    source.fetches[1].answer(gridItems(30, from: 30), more: true);
    await settleGridPage(tester);
    expect(source.requests, hasLength(2), reason: 'views of the grid below');
    await dragUntilItAsks(asked: 2);
    expect(_askedOf(source).last, (2, 60, null));
    for (var i = 0; i < 3; i++) {
      await dragTowardTheEnd();
    }
    expect(source.requests, hasLength(3));
  });

  testWidgets(
    "a later page that failed shows Couldn't load more and Retry at the grid's end, and Retry fetches it again",
    (tester) async {
      final page = await _pump(tester);
      final source = page.source;
      source.fetches.single.answer(gridItems(3), more: true);
      await settleGridPage(tester);
      // Three cards leave the view short, so page 1 is asked for, and a
      // spinner named Loading shows under the grid while it loads.
      expect(_askedOf(source), [(0, 0, null), (1, 3, null)]);
      final spinner = tester.widget<NfSpinner>(_spinner);
      expect(
        [spinner.size, spinner.semanticLabel],
        [NfSpinnerSize.m, 'Loading…'],
      );
      final tokens = _tokens(tester);
      final row = find.ancestor(
        of: _spinner,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is SizedBox && widget.height == tokens.sizes.buttonM,
        ),
      );
      expect(row, findsOneWidget);
      expect(
        tester.getCenter(_spinner).dx,
        closeTo(_window(tester).width / 2, 0.01),
      );
      // A row gap, 16 dp, under the grid's last row.
      expect(
        tester.getRect(row.first).top - tester.getRect(_card(2)).bottom,
        closeTo(16, 0.01),
      );

      source.fetches[1].fail(const GridFetchFailed(FailureReason.timeout));
      await settleGridPage(tester);
      // The cards stay, and the line and Retry show at the grid's end, on
      // the gutter, 12 dp apart.
      expect(find.byType(NfPosterCard), findsNWidgets(3));
      expect(_spinner, findsNothing);
      final line = find.text("Couldn't load more");
      expect(line, findsOneWidget);
      final text = tester.widget<Text>(line);
      expect(
        [text.style?.color, text.style?.fontSize],
        [tokens.colors.text2, tokens.typography.body.fontSize],
      );
      final retry = find.ancestor(
        of: findStop('grid-more-retry'),
        matching: find.byType(NfButton),
      );
      final button = tester.widget<NfButton>(retry);
      expect(
        [button.label, button.style, button.size],
        ['Retry', NfButtonStyle.tonal, NfButtonSize.m],
      );
      final lastCard = tester.getRect(_card(2));
      expect(tester.getRect(line).top, greaterThan(lastCard.bottom));
      expect(tester.getRect(retry).top - lastCard.bottom, closeTo(16, 0.01));
      expect(tester.getRect(line).left, closeTo(tokens.spacing.gutter, 0.01));
      expect(
        tester.getRect(retry).left - tester.getRect(line).right,
        closeTo(12, 0.01),
      );

      await tester.tap(retry);
      await tester.pump();
      expect(_askedOf(source), [(0, 0, null), (1, 3, null), (1, 3, null)]);
      await tester.pump();
      expect(find.text("Couldn't load more"), findsNothing);
      expect(_spinner, findsOneWidget);
      expect(find.byType(NfPosterCard), findsNWidgets(3));
    },
  );

  testWidgets(
    'a page landing adds rows below and moves nothing above: every extent is final at the first build',
    (tester) async {
      final page = await _pump(
        tester,
        source: FakeGridSource(
          title: 'Popular movies',
          subtitle: 'Cinemeta',
          filters: _filters,
        ),
      );
      final source = page.source;
      Rect header() => tester.getRect(find.byType(NfPageHeader));
      Rect chips() => tester.getRect(_group('grid-filters'));
      final above = (header(), chips());
      // The skeleton's first row is where the grid's first row will be.
      final skeletonTop = tester.getRect(_skeletonBoxes.first).top;

      source.fetches.single.answer(gridItems(12), more: true);
      await tester.pump();
      await tester.pump();
      final layout = _layout(tester);
      expect((header(), chips()), above, reason: 'page 0 landed');
      expect(tester.getRect(_card(0)).top, skeletonTop);
      final cards = <int, Rect>{
        for (var i = 0; i < 12; i++)
          if (_card(i).evaluate().isNotEmpty) i: tester.getRect(_card(i)),
      };
      expect(cards.keys, containsAll([0, 1, 2, 3, 4, 5]));
      // Every card is its cell from the frame it is first built in.
      for (final rect in cards.values) {
        expect(rect.size, Size(layout.cellWidth, layout.rowExtent));
      }
      // The view is short, so page 1 is asked for; its spinner's row goes
      // below the grid, and moves nothing above.
      expect(_askedOf(source), [(0, 0, null), (1, 12, null)]);
      await tester.pump(const Duration(milliseconds: 300));
      expect(_spinner, findsOneWidget);
      expect((header(), chips()), above, reason: 'page 1 loads');
      for (final MapEntry(key: i, value: rect) in cards.entries) {
        expect(tester.getRect(_card(i)), rect, reason: 'card $i, loading');
      }

      source.fetches[1].answer(gridItems(12, from: 12));
      await tester.pump();
      await tester.pump();
      expect((header(), chips()), above, reason: 'page 1 landed');
      for (final MapEntry(key: i, value: rect) in cards.entries) {
        expect(tester.getRect(_card(i)), rect, reason: 'card $i, landed');
      }
      // Page 1's first card starts row 5, under row 4, the rows 16 dp apart.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final row4 = tester.getRect(_card(9));
      final row5 = tester.getRect(_card(12));
      expect(row5.top - row4.bottom, closeTo(16, 0.01));
      expect(row5.size, Size(layout.cellWidth, layout.rowExtent));
    },
  );

  // -- The states --------------------------------------------------------------

  // Plan 3I, decision 24.
  testWidgets("a section opened from a wide row loads as wide boxes, and one "
      'from a row of posters as posters', (tester) async {
    for (final (shape, aspect) in [
      (RowShape.wide, 16 / 9),
      (RowShape.posters, 2 / 3),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await _pump(
        tester,
        more: [
          providerSectionSeedsProvider.overrideWithValue(
            ProviderSectionSeeds()..put(_target, const [], shape: shape),
          ),
        ],
      );
      for (var frame = 0; frame < 2; frame++) {
        final boxes = _skeletonBoxes.evaluate().toList();
        expect(boxes, isNotEmpty);
        for (final box in boxes) {
          expect(box.size!.aspectRatio, closeTo(aspect, 0.01));
        }
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets(
    'loading shows two rows of static skeleton cells and asks for no frame at rest',
    (tester) async {
      for (final (preset, lines) in [
        (FormFactorPreset.phonePortrait, 2),
        (FormFactorPreset.desktop, 2),
        (FormFactorPreset.tv, 1),
      ]) {
        final why = '${preset.name}, $lines lines';
        await _pump(
          tester,
          preset: preset,
          source: FakeGridSource(captionLines: lines),
        );
        // Static from the first frame: nothing runs, not even once (the
        // review's M2).
        expect(tester.hasRunningAnimations, isFalse, reason: why);
        await tester.pumpAndSettle();
        // Nothing asks for a frame, not even a timer's later on.
        await tester.binding.delayed(const Duration(seconds: 5));
        expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
        expect(_spinner, findsNothing, reason: why);
        expect(find.byType(NfPosterCard), findsNothing, reason: why);

        final layout = _layout(tester, captionLines: lines);
        final columns = layout.columns, width = layout.cellWidth;
        final skeletons = tester
            .widgetList<NfSkeleton>(find.byType(NfSkeleton))
            .toList();
        final boxes = [
          for (final s in skeletons)
            if (s.height != null) (s.width, s.height),
        ];
        final titles = [
          for (final s in skeletons)
            if (s.height == null && !s.caption) s.width,
        ];
        final captions = [
          for (final s in skeletons)
            if (s.height == null && s.caption) s.width,
        ];
        expect(
          boxes,
          List.filled(2 * columns, (width, width * 1.5)),
          reason: why,
        );
        expect(titles, List.filled(2 * columns, 0.8 * width), reason: why);
        expect(
          captions,
          lines == 2 ? List.filled(2 * columns, 0.5 * width) : isEmpty,
          reason: why,
        );

        // Two rows at the grid's places: inside the gutters, the rows 16 dp
        // apart, a row the grid's extent, under the header's gap.
        final tokens = _tokens(tester);
        final rects = [
          for (final element in _skeletonBoxes.evaluate())
            tester.getRect(find.byWidget(element.widget)),
        ];
        final tops = {for (final rect in rects) rect.top}.toList()..sort();
        expect(tops, hasLength(2), reason: why);
        expect(
          tops[1] - tops[0],
          closeTo(layout.rowExtent + 16, 0.01),
          reason: why,
        );
        final lefts = {for (final rect in rects) rect.left}.toList()..sort();
        expect(lefts.first, closeTo(tokens.spacing.gutter, 0.01), reason: why);
        final right = rects
            .map((rect) => rect.right)
            .reduce((a, b) => a > b ? a : b);
        expect(
          right,
          closeTo(_window(tester).width - tokens.spacing.gutter, 0.01),
          reason: why,
        );
        expect(
          tops[0] - tester.getRect(find.byType(NfPageHeader)).bottom,
          closeTo(tokens.spacing.headerToCards, 0.01),
          reason: why,
        );
      }
    },
  );

  // Ruling 3B-66 (the final review's M4, probe P5): page 0's loading is said
  // to a screen reader, as the footer's spinner says a later page's, and
  // nothing drawn changes. The skeleton's shapes say nothing of their own
  // (NfSkeleton): what is loading is for the page to say.
  testWidgets(
    'while page 0 loads a screen reader finds Loading, a live region, where the skeleton is, and nothing once page 0 lands',
    (tester) async {
      final semantics = tester.ensureSemantics();
      // Disposed in a finally block: the end-of-test check runs before the
      // tear-downs (1E Ruling 26).
      try {
        final page = await _pump(tester);
        final loading = find.bySemanticsLabel('Loading…');
        expect(loading, findsOneWidget);
        expect(
          tester.getSemantics(loading),
          isSemantics(label: 'Loading…', isLiveRegion: true),
        );
        // Where the skeleton is: its first box lies inside the label's node.
        final node = tester.getSemantics(loading);
        final box = tester.getRect(_skeletonBoxes.first);
        final area = MatrixUtils.transformRect(
          node.transform ?? Matrix4.identity(),
          node.rect,
        );
        expect(area.contains(box.center), isTrue, reason: '$area, $box');
        page.source.fetches.single.answer(gridItems(6));
        await settleGridPage(tester);
        expect(find.bySemanticsLabel('Loading…'), findsNothing);
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets('empty says Nothing to show here', (tester) async {
    final page = await _pump(tester);
    page.source.fetches.single.answer(const []);
    await settleGridPage(tester);
    expect(find.text('Nothing to show here'), findsOneWidget);
    final state = _state(tester);
    expect(
      [state.icon, state.title, state.body, state.primary, state.error],
      [NfIcons.grid, 'Nothing to show here', null, null, false],
    );
    expect(find.byType(NfButton), findsNothing);
    expect(find.byType(NfPosterCard), findsNothing);
    // Under the header, which stays.
    expect(find.text('Trending'), findsOneWidget);
    // Centred in the room left under the header and its gap, 24 dp kept
    // under it, inside the gutters.
    final tokens = _tokens(tester);
    final top =
        tester.getRect(find.byType(NfPageHeader)).bottom +
        tokens.spacing.headerToCards;
    final block = tester.getRect(find.byType(NfEmptyState));
    expect(
      block.center.dy,
      closeTo((top + _window(tester).height - 24) / 2, 0.01),
    );
    expect(block.center.dx, closeTo(_window(tester).width / 2, 0.01));
    expect(
      tester
          .renderObject<RenderBox>(find.byType(NfEmptyState))
          .constraints
          .maxWidth,
      closeTo(_window(tester).width - 2 * tokens.spacing.gutter, 0.01),
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets(
    "failed says Couldn't load this list, the reason's line, and Retry, which loads page 0 again",
    (tester) async {
      final page = await _pump(
        tester,
        source: FakeGridSource(filters: _filters, initialFilter: 'drama'),
      );
      page.source.fetches.single.fail(
        const GridFetchFailed(FailureReason.offline),
      );
      await settleGridPage(tester);
      var state = _state(tester);
      expect(
        [
          state.icon,
          state.title,
          state.body,
          state.error,
          state.primary?.label,
          state.primary?.stopId,
          state.secondary,
        ],
        [
          NfIcons.alert,
          "Couldn't load this list",
          "Couldn't connect",
          true,
          'Retry',
          'grid-retry',
          null,
        ],
      );
      expect(find.text("Couldn't load this list"), findsOneWidget);
      expect(find.text("Couldn't connect"), findsOneWidget);
      // The header and the filters stay over it.
      expect(find.byType(NfChip), findsNWidgets(3));

      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await tester.pump();
      expect(_askedOf(page.source), [(0, 0, 'drama'), (0, 0, 'drama')]);
      await tester.pump();
      expect(find.byType(NfEmptyState), findsNothing);
      expect(_skeletonBoxes, findsWidgets);

      // Another reason: its own line, under the same glyph.
      page.source.fetches.last.fail(
        const GridFetchFailed(FailureReason.timeout),
      );
      await settleGridPage(tester);
      state = _state(tester);
      expect(
        [state.icon, state.body],
        [NfIcons.alert, 'It took too long to answer'],
      );
      // With no connection it says that, whatever the source said (plan 3I,
      // decision 22).
      final device = FakeConnection()..use();
      device.offline = true;
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await tester.pump();
      page.source.fetches.last.answer(const []);
      await settleGridPage(tester);
      state = _state(tester);
      expect(
        [state.icon, state.title, state.body, state.primary?.label],
        [NfIcons.wifiOff, "Couldn't load this list", "You're offline", 'Retry'],
      );
      device.offline = false;
      // A failure no source should throw is told as "Something went wrong",
      // and logged by its type alone. talker prints outside a release build:
      // its printing is kept out of the run, and its record read instead. A
      // testWidgets checks its debug variables before its tear-downs, so the
      // printing is put back here.
      final printing = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      try {
        talker.cleanHistory();
        await tester.tap(find.widgetWithText(NfButton, 'Retry'));
        await tester.pump();
        page.source.fetches.last.fail(StateError('a scraper bug'));
        await settleGridPage(tester);
      } finally {
        debugPrint = printing;
      }
      state = _state(tester);
      expect([state.icon, state.body], [NfIcons.alert, 'Something went wrong']);
      expect(find.textContaining('scraper'), findsNothing);
      final warnings = [
        for (final data in talker.history)
          if (data.logLevel == tk.LogLevel.warning) data.message ?? '',
      ];
      expect(warnings, [
        'Grid page: page 0 of a ProviderSectionGrid failed (StateError)',
      ]);
    },
  );

  testWidgets('unavailable says This list isn\'t available, with no action', (
    tester,
  ) async {
    final page = await _pump(tester);
    page.source.fetches.single.fail(const GridUnavailable());
    await settleGridPage(tester);
    expect(find.text("This list isn't available"), findsOneWidget);
    final state = _state(tester);
    expect(
      [state.icon, state.title, state.body, state.primary, state.secondary],
      [NfIcons.puzzle, "This list isn't available", null, null, null],
    );
    expect(state.error, isFalse);
    expect(find.byType(NfButton), findsNothing);
    expect(findStop('grid-retry'), findsNothing);
  });

  // -- Page 0's fade (Ruling 3B-13, amended by Ruling 3B-33, I1) -------------

  testWidgets(
    "page 0's content fades in once over 150 ms, and nothing animates after it",
    (tester) async {
      final page = await _pump(tester);
      // The skeleton shows at once, still.
      expect(_opacity(tester).value, 1);
      page.source.fetches.single.answer(gridItems(6));
      final semantics = tester.ensureSemantics();
      await _land(tester);
      // The frame that builds the grid starts the fade, and a screen reader
      // has the cards from it, while they are still clear.
      expect(find.byType(NfPosterCard), findsNWidgets(6));
      expect(_opacity(tester).value, 0);
      expect(find.bySemanticsLabel(RegExp('Title 4')), findsOneWidget);
      semantics.dispose();
      // Half way, on the standard curve.
      await tester.pump(const Duration(milliseconds: 75));
      expect(
        _opacity(tester).value,
        moreOrLessEquals(_tokens(tester).motion.standardCurve.transform(0.5)),
      );
      expect(_opacity(tester).value, allOf(greaterThan(0), lessThan(1)));
      await tester.pump(const Duration(milliseconds: 74));
      expect(_opacity(tester).value, lessThan(1));
      await tester.pump(const Duration(milliseconds: 1));
      expect(_opacity(tester).value, 1);
      // Done: the fade is let go at the next frame, and the transition
      // holds a full opacity.
      await tester.pump(const Duration(milliseconds: 1));
      expect(_opacity(tester), same(kAlwaysCompleteAnimation));
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.binding.delayed(const Duration(seconds: 5));
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets(
    'a later page, and a page 0 after a retry or a filter change, show at once',
    (tester) async {
      // A later page.
      var page = await _pump(tester);
      page.source.fetches.single.answer(gridItems(3), more: true);
      await settleGridPage(tester);
      expect(page.source.requests, hasLength(2));
      page.source.fetches[1].answer(gridItems(3, from: 3));
      await _land(tester);
      expect(find.byType(NfPosterCard), findsNWidgets(6));
      expect(
        _opacity(tester),
        same(kAlwaysCompleteAnimation),
        reason: 'page 1',
      );
      expect(tester.hasRunningAnimations, isFalse, reason: 'page 1');

      // Page 0 after a retry: the skeleton, then the grid, at once.
      page = await _pump(tester);
      page.source.fetches.single.fail(
        const GridFetchFailed(FailureReason.offline),
      );
      await settleGridPage(tester);
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      // The skeleton shows at once; the ink of the tap runs out meanwhile.
      await tester.pump();
      expect(_opacity(tester), same(kAlwaysCompleteAnimation), reason: 'retry');
      await tester.pumpAndSettle();
      page.source.fetches.last.answer(gridItems(3));
      await _land(tester);
      expect(find.byType(NfPosterCard), findsNWidgets(3));
      expect(_opacity(tester), same(kAlwaysCompleteAnimation), reason: 'retry');
      expect(tester.hasRunningAnimations, isFalse, reason: 'retry');

      // Page 0 after a filter change.
      page = await _pump(tester, source: FakeGridSource(filters: _filters));
      page.source.fetches.single.answer(gridItems(3));
      await settleGridPage(tester);
      await tester.tap(_chip('Drama'));
      await tester.pump();
      expect(
        _opacity(tester),
        same(kAlwaysCompleteAnimation),
        reason: 'filter',
      );
      await tester.pumpAndSettle();
      page.source.fetches.last.answer(gridItems(3, from: 10));
      await _land(tester);
      expect(find.byType(NfPosterCard), findsNWidgets(3));
      expect(
        _opacity(tester),
        same(kAlwaysCompleteAnimation),
        reason: 'filter',
      );
      expect(tester.hasRunningAnimations, isFalse, reason: 'filter');
    },
  );

  testWidgets('a failed or empty page 0 fades in the same way', (tester) async {
    for (final outcome in ['failed', 'empty', 'unavailable']) {
      final page = await _pump(tester);
      final fetch = page.source.fetches.single;
      switch (outcome) {
        case 'failed':
          fetch.fail(const GridFetchFailed(FailureReason.offline));
        case 'empty':
          fetch.answer(const []);
        case _:
          fetch.fail(const GridUnavailable());
      }
      await _land(tester);
      expect(find.byType(NfEmptyState), findsOneWidget, reason: outcome);
      expect(_opacity(tester).value, 0, reason: outcome);
      await tester.pump(const Duration(milliseconds: 75));
      expect(
        _opacity(tester).value,
        allOf(greaterThan(0), lessThan(1)),
        reason: outcome,
      );
      await tester.pump(const Duration(milliseconds: 75));
      expect(_opacity(tester).value, 1, reason: outcome);
      await tester.pump(const Duration(milliseconds: 1));
      expect(_opacity(tester), same(kAlwaysCompleteAnimation), reason: outcome);
      expect(tester.binding.hasScheduledFrame, isFalse, reason: outcome);
    }
  });

  // Beyond the brief: one visit, one fade, for a page built over a list that
  // has landed already, as a grid pushed over a grid of the same list is, and
  // for a page given another list in place.

  testWidgets(
    'a page built again over a page 0 that has landed shows it at once, and a filter change later at once too',
    (tester) async {
      // The page's state is built anew on its route, as an element can be:
      // its own list, under the same route key, whose page 0 has landed
      // (Ruling 3B-48: a second page of the target has a list of its own).
      final key = ValueNotifier<Key>(const ValueKey<int>(1));
      addTearDown(key.dispose);
      final page = _page(FakeGridSource(filters: _filters));
      await pumpAppScreen(
        tester,
        _scoped(
          page.cache,
          ValueListenableBuilder<Key>(
            valueListenable: key,
            builder: (_, built, _) => GridPage(key: built, target: _target),
          ),
        ),
        overrides: _overrides(page),
      );
      page.source.fetches.single.answer(gridItems(3));
      await settleGridPage(tester);
      key.value = const ValueKey<int>(2);
      await tester.pump();
      expect(_opacity(tester), same(kAlwaysCompleteAnimation));
      await tester.pumpAndSettle();
      expect(page.source.requests, hasLength(1), reason: 'the same list');
      await tester.tap(_chip('Comedy'));
      await tester.pumpAndSettle();
      page.source.fetches.last.answer(gridItems(3, from: 10));
      await _land(tester);
      expect(_opacity(tester), same(kAlwaysCompleteAnimation));
      expect(tester.hasRunningAnimations, isFalse);
    },
  );

  testWidgets(
    "a page given another list in place starts that list's visit: its page 0 fades in, and the grid's focus memory starts afresh",
    (tester) async {
      final target = ValueNotifier<GridTarget>(_target);
      addTearDown(target.dispose);
      final page = _page(null);
      await pumpAppScreen(
        tester,
        _scoped(
          page.cache,
          ValueListenableBuilder<GridTarget>(
            valueListenable: target,
            builder: (_, shown, _) => GridPage(target: shown),
          ),
        ),
        preset: FormFactorPreset.tv,
        overrides: _overrides(page),
      );
      page.source.fetches.single.answer(gridItems(12));
      await settleGridPage(tester);
      await press(tester, 'DR');
      expectFocus('grid.7');
      final context = _context(tester);
      final memory = FocusMemory.of(context);
      final route = FocusMemory.routeKeyOf(context);
      expect(memory.lastStop(route, 'grid'), 'grid.7');

      target.value = const ProviderSectionGrid(
        'home-providers',
        'popular',
        name: 'Popular',
      );
      await tester.pump();
      expect(memory.lastStop(route, 'grid'), isNull);
      expect(find.text('Popular'), findsOneWidget);
      expect(page.source.requests, hasLength(2));
      page.source.fetches.last.answer(gridItems(12, from: 50));
      await _land(tester);
      expect(_opacity(tester).value, 0);
      await tester.pump(const Duration(milliseconds: 75));
      expect(_opacity(tester).value, allOf(greaterThan(0), lessThan(1)));
      await tester.pump(const Duration(milliseconds: 100));
      expect(_opacity(tester), same(kAlwaysCompleteAnimation));
    },
  );

  testWidgets(
    'the grid is built again only when its items change: the footer changing alone builds the same grid',
    (tester) async {
      final page = await _pump(tester);
      final source = page.source;
      NfPosterGrid grid() => tester.widget<NfPosterGrid>(
        find.byType(NfPosterGrid, skipOffstage: false),
      );
      source.fetches.single.answer(gridItems(3), more: true);
      await settleGridPage(tester);
      // Page 1 is on its way: the spinner shows under the same grid.
      expect(_spinner, findsOneWidget);
      final first = grid();
      source.fetches[1].fail(const GridFetchFailed(FailureReason.offline));
      await settleGridPage(tester);
      expect(find.text("Couldn't load more"), findsOneWidget);
      expect(grid(), same(first));
      await tester.tap(find.widgetWithText(NfButton, 'Retry'));
      await tester.pump();
      await tester.pump();
      expect(_spinner, findsOneWidget);
      expect(grid(), same(first));
      // Page 1 lands: a grid of six.
      source.fetches[2].answer(gridItems(3, from: 3));
      await _land(tester);
      expect(grid(), isNot(same(first)));
      expect(grid().itemCount, 6);
    },
  );

  // -- A TV ----------------------------------------------------------------------

  testWidgets(
    'first focus lands on card 1, Down keeps the column, and the remembered card comes back on return',
    (tester) async {
      final page = await _pump(tester, preset: FormFactorPreset.tv);
      page.source.fetches.single.answer(gridItems(36));
      await settleGridPage(tester);
      expectFocus('grid.0');
      // Six columns on a TV: Down from card 1 is card 7, in its column.
      expect(_layout(tester).columns, 6);
      await press(tester, 'D');
      expectFocus('grid.6');
      expect(tester.getRect(_card(6)).left, tester.getRect(_card(0)).left);
      await press(tester, 'RRDD');
      await tester.pumpAndSettle();
      expectFocus('grid.20');
      final position = _position(tester);
      final offset = position.pixels;
      expect(offset, greaterThan(0), reason: 'row 4 is past the first view');

      // A page over the grid, then Back to it: focus comes back to card 21,
      // where the page was left.
      final navigator = Navigator.of(_context(tester));
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) =>
                const Center(child: TestStop('over', autofocus: true)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expectFocus('over');
      navigator.pop();
      await tester.pumpAndSettle();
      expectFocus('grid.20');
      expect(_position(tester).pixels, offset);
    },
  );

  testWidgets('with filters, Up from row 1 enters the chips', (tester) async {
    final page = await _pump(
      tester,
      preset: FormFactorPreset.tv,
      source: FakeGridSource(filters: _filters),
    );
    page.source.fetches.single.answer(gridItems(12));
    await settleGridPage(tester);
    expectFocus('grid.0');
    await press(tester, 'U');
    expectFocus('grid-filters.0');
    await press(tester, 'R');
    expectFocus('grid-filters.1');
    // Down goes back into the grid, on the card it left.
    await press(tester, 'D');
    expectFocus('grid.0');
    // From another column of row 1 the same: into the chips, on the chip
    // focused last there, and back.
    await press(tester, 'RRR');
    expectFocus('grid.3');
    await press(tester, 'U');
    expectFocus('grid-filters.1');
    await press(tester, 'D');
    expectFocus('grid.3');
    // The header has no stop on a TV: Up from the chips stays.
    await press(tester, 'UU');
    expectFocus('grid-filters.1');
    // A focused chip grows past the row, which clips nothing.
    final row = find.ancestor(
      of: _chipAt(0),
      matching: find.byType(SingleChildScrollView),
    );
    expect(tester.widget<SingleChildScrollView>(row).clipBehavior, Clip.none);
    // The chips keep a TV's gap between controls, so the focused one's growth
    // never touches the next.
    expect(
      tester.getRect(_chipAt(1)).left - tester.getRect(_chipAt(0)).right,
      closeTo(_tokens(tester).spacing.tvControlGap, 0.01),
    );
  });

  testWidgets('in a failed state focus starts on Retry', (tester) async {
    final page = await _pump(
      tester,
      preset: FormFactorPreset.tv,
      source: FakeGridSource(filters: _filters),
    );
    page.source.fetches.single.fail(
      const GridFetchFailed(FailureReason.timeout),
    );
    await settleGridPage(tester);
    expectFocus('grid-retry');
  });

  // Ruling 3B-66 (the final review's M3, probe P3): a first page 0 that lands
  // empty or unavailable on a TV, with filters, focuses the chip in force, as
  // page 0's Retry does (Ruling 3B-44 (c)): the filter row is a control to be
  // on, and the grid's first card, which InitialFocus names, never mounts.
  testWidgets(
    'on a TV a first page 0 that lands empty or unavailable, with filters, puts focus on the chip in force; not after a key, off a TV, without filters, or under a cover',
    (tester) async {
      FakeGridSource comedy() =>
          FakeGridSource(filters: _filters, initialFilter: 'comedy');
      for (final outcome in ['empty', 'unavailable']) {
        // Comedy is chip 2, after All and Drama.
        var page = await _pump(
          tester,
          preset: FormFactorPreset.tv,
          source: comedy(),
        );
        expect(focusedStopId(), isNull, reason: outcome);
        _endAs(page.source.fetches.single, outcome);
        await settleGridPage(tester);
        expect(focusedStopId(), 'grid-filters.2', reason: outcome);

        // A key first: the viewer has acted, and focus stays where it went.
        page = await _pump(
          tester,
          preset: FormFactorPreset.tv,
          source: comedy(),
        );
        await press(tester, 'D');
        final keyed = focusedStopId();
        _endAs(page.source.fetches.single, outcome);
        await settleGridPage(tester);
        expect(focusedStopId(), keyed, reason: '$outcome, after a key');

        // Off a TV, and without filters: nothing is focused.
        page = await _pump(
          tester,
          preset: FormFactorPreset.desktop,
          source: comedy(),
        );
        _endAs(page.source.fetches.single, outcome);
        await settleGridPage(tester);
        expect(focusedStopId(), isNull, reason: '$outcome, off a TV');
        page = await _pump(tester, preset: FormFactorPreset.tv);
        _endAs(page.source.fetches.single, outcome);
        await settleGridPage(tester);
        expect(focusedStopId(), isNull, reason: '$outcome, no filters');

        // Under a page pushed over it with no key: the cover keeps focus.
        page = await _pump(
          tester,
          preset: FormFactorPreset.tv,
          source: comedy(),
        );
        await _cover(tester, Navigator.of(_context(tester)));
        await tester.pumpAndSettle();
        _endAs(page.source.fetches.single, outcome);
        await settleGridPage(tester);
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'over', reason: '$outcome, covered');
      }
    },
  );

  // The final re-review's N1 (Ruling 3B-71, R3; probe P7): Ruling 3B-46's
  // two-step empty, a page 0 with no items but more and then an empty page 1,
  // is what the first page 0 led to. M3's rule waits through the loaded grid
  // with no card yet, as page 0's Retry does, for the state that settles it.
  testWidgets(
    'on a TV a page 0 with no items but more, then an empty page 1, with filters, puts focus on the chip in force',
    (tester) async {
      final page = await _pump(
        tester,
        preset: FormFactorPreset.tv,
        source: FakeGridSource(filters: _filters, initialFilter: 'comedy'),
      );
      expect(focusedStopId(), isNull);
      page.source.fetches.single.answer(const [], more: true);
      await _land(tester);
      expect(_askedOf(page.source), [(0, 0, 'comedy'), (1, 0, 'comedy')]);
      expect(focusedStopId(), isNull, reason: 'a loaded grid with no card');
      page.source.fetches[1].answer(const []);
      await settleGridPage(tester);
      expect(_state(tester).title, 'Nothing to show here');
      expect(focusedStopId(), 'grid-filters.2');
    },
  );

  // Ruling 3B-39: d20 brings a remembered card back by its order, so after a
  // filter change a memory of the old list would land on that order of the
  // new one, or jump the page down to it.
  testWidgets(
    "a filter change starts the grid's focus memory afresh: Down from the chips lands on card 1, from a card far down with no jump, and from row 1",
    (tester) async {
      final page = await _pump(
        tester,
        preset: FormFactorPreset.tv,
        source: FakeGridSource(
          filters: const [
            ..._filters,
            GridFilter(id: 'horror', label: 'Horror'),
          ],
        ),
      );
      page.source.fetches.single.answer(gridItems(60));
      await settleGridPage(tester);
      expectFocus('grid.0');
      // Card 41: row 7, column 5.
      await press(tester, 'DDDDDDRRRR');
      await tester.pumpAndSettle();
      expectFocus('grid.40');
      final context = _context(tester);
      final memory = FocusMemory.of(context);
      final route = FocusMemory.routeKeyOf(context);
      expect(
        [memory.lastStop(route, 'grid'), memory.lastOrder(route, 'grid')],
        ['grid.40', 40],
      );

      // Focus goes straight to Comedy, as a pointer puts it, and OK picks it.
      expect(
        FocusEngine.of(context).focusStop(route, 'grid-filters.2'),
        isTrue,
      );
      await tester.pumpAndSettle();
      expectFocus('grid-filters.2');
      await press(tester, 'O');
      expect(_askedOf(page.source).last, (0, 0, 'comedy'));
      expect(memory.lastStop(route, 'grid'), isNull);
      expect(memory.lastStop(route, 'grid-filters'), 'grid-filters.2');
      page.source.fetches.last.answer(gridItems(60, from: 100));
      await settleGridPage(tester);
      expectFocus('grid-filters.2');
      final position = _position(tester);
      final before = position.pixels;
      final offsets = recordOffsets(position);
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('grid.0');
      expect(offsets.where((offset) => offset > before), isEmpty);
      expect(position.pixels, 0);

      // Row 1's card left for the chips is not entered again either: Up from
      // card 5, Drama, and Down lands on card 1.
      await press(tester, 'RRRR');
      expectFocus('grid.4');
      await press(tester, 'U');
      expectFocus('grid-filters.2');
      await press(tester, 'L');
      expectFocus('grid-filters.1');
      await press(tester, 'O');
      expect(_askedOf(page.source).last, (0, 0, 'drama'));
      page.source.fetches.last.answer(gridItems(60, from: 200));
      await settleGridPage(tester);
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('grid.0');
    },
  );

  // -- Both Retries on a TV (Ruling 3B-44) -------------------------------------

  testWidgets(
    "on a TV after Couldn't load more, Down from any card of a full or a short last row focuses grid-more-retry, and Up returns to that card",
    (tester) async {
      // Two rows of six, and a row of six over a row of three.
      for (final (count, last) in [
        (12, [6, 7, 8, 9, 10, 11]),
        (9, [6, 7, 8]),
      ]) {
        await _failedFooter(tester, count);
        await press(tester, 'D');
        expectFocus('grid.6');
        for (final card in last) {
          if (card > 6) {
            await press(tester, 'R');
            expectFocus('grid.$card');
          }
          await press(tester, 'D');
          expectFocus('grid-more-retry');
          await press(tester, 'U');
          expectFocus('grid.$card');
        }
      }
    },
  );

  testWidgets(
    "OK on the footer's Retry puts focus on the card it was reached from; after a second failure Retry is a Down away, and once the page lands Down goes on into its row",
    (tester) async {
      final page = await _failedFooter(tester, 12);
      final source = page.source;
      await press(tester, 'DRD');
      expectFocus('grid-more-retry');
      // Focus goes to the card as OK is pressed, before the frame that takes
      // Retry away: no frame shows focus on nothing.
      await tester.sendKeyEvent(LogicalKeyboardKey.select, platform: 'android');
      expectFocus('grid.7');
      await tester.pump();
      expectFocus('grid.7');
      expect(_askedOf(source).last, (1, 12, null));
      expect(_spinner, findsOneWidget);
      // It fails again: the card keeps focus, and Retry is a Down away.
      source.fetches.last.fail(const GridFetchFailed(FailureReason.timeout));
      await settleGridPage(tester);
      expectFocus('grid.7');
      await press(tester, 'D');
      expectFocus('grid-more-retry');
      await press(tester, 'O');
      expectFocus('grid.7');
      // The page lands below: Down goes on into its row.
      source.fetches.last.answer(gridItems(6, from: 12));
      await settleGridPage(tester);
      expectFocus('grid.7');
      await press(tester, 'D');
      expectFocus('grid.13');
    },
  );

  testWidgets(
    "page 0's Retry, pressed with focus, puts focus on card 1 as page 0 lands, with filters and without; a page 0 that fails again on its new Retry; an empty or unavailable one on the chip in force, else nowhere",
    (tester) async {
      // Without filters, no stop has focus while page 0 loads.
      var page = await _failedPage0(tester);
      await press(tester, 'O');
      expect(focusedStopId(), isNull);
      page.source.fetches.last.answer(gridItems(12));
      await settleGridPage(tester);
      expectFocus('grid.0');

      // With filters, the focus recovery puts focus on All meanwhile.
      page = await _failedPage0(
        tester,
        filters: _filters,
        initialFilter: 'drama',
      );
      await press(tester, 'O');
      expectFocus('grid-filters.0');
      page.source.fetches.last.answer(gridItems(12));
      await settleGridPage(tester);
      expectFocus('grid.0');

      // A page 0 that fails again: its new Retry, with filters and without.
      for (final filters in [_filters, const <GridFilter>[]]) {
        page = await _failedPage0(
          tester,
          filters: filters,
          initialFilter: filters.isEmpty ? null : 'drama',
        );
        await press(tester, 'O');
        page.source.fetches.last.fail(
          const GridFetchFailed(FailureReason.timeout),
        );
        await settleGridPage(tester);
        expect(focusedStopId(), 'grid-retry', reason: '${filters.length}');
      }

      // An empty or unavailable page 0: the chip in force, Drama, chip 1 after
      // All, with filters; with none, no stop.
      for (final outcome in ['empty', 'unavailable']) {
        for (final filters in [_filters, const <GridFilter>[]]) {
          page = await _failedPage0(
            tester,
            filters: filters,
            initialFilter: filters.isEmpty ? null : 'drama',
          );
          await press(tester, 'O');
          final fetch = page.source.fetches.last;
          outcome == 'empty'
              ? fetch.answer(const [])
              : fetch.fail(const GridUnavailable());
          await settleGridPage(tester);
          expect(
            focusedStopId(),
            filters.isEmpty ? isNull : 'grid-filters.1',
            reason: '$outcome, ${filters.length} filters',
          );
        }
      }
    },
  );

  testWidgets(
    "a key between OK on page 0's Retry and the landing drops the wait, and so does a state with no grid",
    (tester) async {
      // A key while page 0 loads: neither a grid that lands nor a page 0 that
      // fails again moves focus from where the key put it.
      for (final again in [false, true]) {
        final page = await _failedPage0(tester, filters: _filters);
        await press(tester, 'O');
        expectFocus('grid-filters.0');
        await press(tester, 'R');
        expectFocus('grid-filters.1');
        again
            ? page.source.fetches.last.fail(
                const GridFetchFailed(FailureReason.timeout),
              )
            : page.source.fetches.last.answer(gridItems(12));
        await settleGridPage(tester);
        expect(focusedStopId(), 'grid-filters.1', reason: 'again: $again');
      }

      // A key in the frame between a page 0 that failed again and its new
      // Retry taking focus: focus stays where the key put it.
      var page = await _failedPage0(tester, filters: _filters);
      await press(tester, 'O');
      // At rest first, so the landing's frame is the second pump's.
      await tester.pumpAndSettle();
      page.source.fetches.last.fail(
        const GridFetchFailed(FailureReason.timeout),
      );
      await _land(tester);
      expectFocus('grid-filters.0');
      await press(tester, 'R');
      await settleGridPage(tester);
      expectFocus('grid-filters.1');

      // A page 0 that lands empty takes the wait with it: focus goes to the
      // chip in force, All, and a page 0 asked for later, with no key, lands
      // a grid that takes no focus.
      page = await _failedPage0(tester, filters: _filters);
      await press(tester, 'O');
      page.source.fetches.last.answer(const []);
      await settleGridPage(tester);
      expectFocus('grid-filters.0');
      _controllerOf(tester).selectFilter('comedy');
      await tester.pump();
      page.source.fetches.last.answer(gridItems(12));
      await settleGridPage(tester);
      expectFocus('grid-filters.0');

      // The same after a page 0 that fails again, its new Retry focused: a
      // retry with no key lands a grid that takes no focus.
      page = await _failedPage0(tester);
      await press(tester, 'O');
      page.source.fetches.last.fail(
        const GridFetchFailed(FailureReason.timeout),
      );
      await settleGridPage(tester);
      expectFocus('grid-retry');
      _controllerOf(tester).retry();
      await tester.pump();
      page.source.fetches.last.answer(gridItems(12));
      await settleGridPage(tester);
      expect(focusedStopId(), isNull);
    },
  );

  testWidgets('a tap on either Retry moves no focus', (tester) async {
    // Page 0's: the tap hides focus, and the grid that lands takes none. A
    // key first: a page that opened on a failure still owes its first focus,
    // card 1, until a key goes down (InitialFocus; 1D Ruling 42), so the key
    // leaves the landing to the tap alone.
    var page = await _failedPage0(tester);
    await press(tester, 'U');
    expectFocus('grid-retry');
    await tester.tap(find.widgetWithText(NfButton, 'Retry'));
    await tester.pump();
    expect(_askedOf(page.source), [(0, 0, null), (0, 0, null)]);
    page.source.fetches.last.answer(gridItems(12));
    await settleGridPage(tester);
    expect(focusedStopId(), isNull);

    // The footer's: the tap hides focus and moves none, though Retry had it.
    // (When Retry goes in the next frame, Flutter's own landing takes focus
    // back to the node its scope had before, the card, still hidden.)
    page = await _failedFooter(tester, 12);
    await press(tester, 'DD');
    expectFocus('grid-more-retry');
    await tester.tap(
      find.ancestor(of: _moreRetry, matching: find.byType(NfButton)),
    );
    expect(_askedOf(page.source).last, (1, 12, null));
    expectFocus('grid-more-retry');
    expect(
      FocusManager.instance.highlightMode,
      isNot(FocusHighlightMode.traditional),
      reason: 'a tap hides focus',
    );
  });

  testWidgets(
    "a hold of Down at Android's cadence over a long grid with the failed footer visits every row before Retry",
    (tester) async {
      await _failedFooter(tester, 60);
      // Ten rows of six: the cards below card 1 are grid.6 to grid.54.
      final seen = await _holdDown(tester);
      expect(seen, [
        for (var row = 1; row < 10; row++) 'grid.${row * 6}',
        for (var i = 0; i < 4; i++) 'grid-more-retry',
      ]);
    },
  );

  // Off a TV, Tab reaches the failed footer's Retry after the cards (Ruling
  // 3B-11's order; the review's M5).
  testWidgets(
    "off a TV, Tab goes from Back to the chips, then the grid's cards, then the failed footer's Retry",
    (tester) async {
      final page = await _pump(
        tester,
        preset: FormFactorPreset.desktop,
        source: FakeGridSource(filters: _filters),
      );
      page.source.fetches.single.answer(gridItems(3), more: true);
      await settleGridPage(tester);
      page.source.fetches.last.fail(
        const GridFetchFailed(FailureReason.offline),
      );
      await settleGridPage(tester);
      final order = <String?>[];
      for (var i = 0; i < 9; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        order.add(focusedStopId());
      }
      expect(order, [
        'grid-back',
        'grid-filters.0',
        'grid-filters.1',
        'grid-filters.2',
        'grid.0',
        'grid.1',
        'grid.2',
        'grid-more-retry',
        'grid-back',
      ]);
    },
  );

  // -- The wait's edges (Ruling 3B-50) -----------------------------------------

  testWidgets(
    "a page pushed over the grid page with no key while page 0's Retry waits keeps focus, whatever page 0 lands as: once the push has ended, and while it runs",
    (tester) async {
      for (final ended in [true, false]) {
        for (final outcome in ['empty', 'unavailable', 'failed', 'loaded']) {
          final why =
              '$outcome, ${ended ? 'the push ended' : 'while the push runs'}';
          final page = await _failedPage0(
            tester,
            filters: _filters,
            initialFilter: 'drama',
          );
          await press(tester, 'O');
          await _cover(tester, Navigator.of(_context(tester)));
          // Once the push has ended, the page is covered and its ticker mode
          // off. While it runs, the page shows under the incoming one, and
          // only its route tells it is not current.
          if (ended) await tester.pumpAndSettle();
          _endAs(page.source.fetches.last, outcome);
          await _land(tester);
          expect(focusedStopId(), 'over', reason: why);
          await tester.pumpAndSettle();
          expect(focusedStopId(), 'over', reason: '$why, at rest');
        }
      }
    },
  );

  testWidgets(
    "a page pushed with no key between a page 0 that fails again and its new Retry's focus keeps focus",
    (tester) async {
      final page = await _failedPage0(tester, filters: _filters);
      await press(tester, 'O');
      // At rest first, so the landing's frame is the second pump's.
      await tester.pumpAndSettle();
      page.source.fetches.last.fail(
        const GridFetchFailed(FailureReason.timeout),
      );
      await _land(tester);
      // The new Retry is built, and takes focus after the next frame: the push
      // comes first.
      expectFocus('grid-filters.0');
      await _cover(tester, Navigator.of(_context(tester)));
      await tester.pumpAndSettle();
      expectFocus('over');
    },
  );

  testWidgets(
    "a page pushed over the whole app with no key, under which the grid page's route stays current on its own navigator, keeps focus as page 0 lands",
    (tester) async {
      for (final outcome in ['empty', 'unavailable']) {
        final page = await _failedPage0(
          tester,
          filters: _filters,
          initialFilter: 'drama',
          nested: true,
        );
        await press(tester, 'O');
        final context = _context(tester);
        // As the player covers the shell from the app's own navigator.
        await _cover(tester, Navigator.of(context, rootNavigator: true));
        await tester.pumpAndSettle();
        expect(ModalRoute.of(context)!.isCurrent, isTrue, reason: outcome);
        _endAs(page.source.fetches.last, outcome);
        await _land(tester);
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'over', reason: outcome);
      }
    },
  );

  // Ruling 3B-54 (the 3B-5 re-review's R2-M1, as Ruling 3B-67 rules it): the
  // page reads its route as the kit's own waits do, current and so is every
  // route around it (FocusEngineController.isShown). A dialog from the app's
  // own navigator leaves the page's route current on its navigator and its
  // ticker mode on, and so does a page from there while it slides in.
  testWidgets(
    "a dialog opened over the whole app with no key, or a page sliding in over it, while page 0's Retry waits keeps focus, page 0 landing empty or failed",
    (tester) async {
      for (final cover in ['dialog', 'page']) {
        for (final outcome in ['empty', 'failed']) {
          final why = '$cover, $outcome';
          final page = await _failedPage0(
            tester,
            filters: _filters,
            initialFilter: 'drama',
            nested: true,
          );
          await press(tester, 'O');
          final root = Navigator.of(_context(tester), rootNavigator: true);
          const over = Center(child: TestStop('over', autofocus: true));
          if (cover == 'dialog') {
            unawaited(
              root.push(RawDialogRoute<void>(pageBuilder: (_, _, _) => over)),
            );
            await tester.pumpAndSettle();
          } else {
            unawaited(root.push(MaterialPageRoute<void>(builder: (_) => over)));
            // Page 0 lands 50 ms into the page's slide.
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 50));
          }
          expect(focusedStopId(), 'over', reason: why);
          _endAs(page.source.fetches.last, outcome);
          await _land(tester);
          expect(focusedStopId(), 'over', reason: '$why, as it lands');
          await tester.pumpAndSettle();
          expect(focusedStopId(), 'over', reason: '$why, at rest');
        }
      }
    },
  );

  testWidgets(
    "a page 0 that lands under a cover ends the wait: once the cover goes with no key, a page 0 that lands later moves no focus",
    (tester) async {
      final page = await _failedPage0(tester, filters: _filters);
      await press(tester, 'O');
      final navigator = Navigator.of(_context(tester));
      await _cover(tester, navigator);
      await tester.pumpAndSettle();
      page.source.fetches.last.fail(
        const GridFetchFailed(FailureReason.timeout),
      );
      await _land(tester);
      await tester.pumpAndSettle();
      expectFocus('over');
      // The cover goes with no key: focus goes back to where the page had it,
      // the chip the recovery put it on as Retry went.
      navigator.pop();
      await tester.pumpAndSettle();
      expectFocus('grid-filters.0');
      _controllerOf(tester).retry();
      await tester.pump();
      page.source.fetches.last.answer(gridItems(12));
      await settleGridPage(tester);
      expectFocus('grid-filters.0');
    },
  );

  testWidgets(
    "with semantics off, a page 0 that fails again asks for the frame after which its new Retry takes focus",
    (tester) async {
      final page = await _failedPage0(tester, filters: _filters);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('grid-filters.0');
      // At rest before the landing, nothing has asked for a frame (Ruling
      // 3B-54, R2-M2).
      expect(tester.binding.hasScheduledFrame, isFalse);
      page.source.fetches.last.fail(
        const GridFetchFailed(FailureReason.timeout),
      );
      await _land(tester);
      // The landing's frame built the new Retry. Nothing else asks for a
      // frame: with semantics off, no semantics update follows the change,
      // a test pumps only a frame it is asked for, and no animation runs
      // after that frame, which would ask for the next one itself.
      expectFocus('grid-filters.0');
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pump();
      expectFocus('grid-retry');
    },
    semanticsEnabled: false,
  );

  testWidgets(
    "a chip tapped while page 0's Retry waits ends the wait: the new list's page 0 moves no focus",
    (tester) async {
      final page = await _failedPage0(tester, filters: _filters);
      await press(tester, 'O');
      expectFocus('grid-filters.0');
      await tester.tap(find.widgetWithText(NfChip, 'Comedy'));
      await tester.pump();
      expect(_askedOf(page.source).last, (0, 0, 'comedy'));
      // The tap hides focus and moves none: it stays on All.
      expect(
        FocusManager.instance.highlightMode,
        isNot(FocusHighlightMode.traditional),
      );
      expect(focusedStopId(), 'grid-filters.0');
      page.source.fetches.last.answer(gridItems(12));
      await settleGridPage(tester);
      expect(focusedStopId(), 'grid-filters.0');
    },
  );

  // -- Right to left -------------------------------------------------------------

  testWidgets(
    'column 1 is at the right, and the Back at the right with its arrow mirrored',
    (tester) async {
      final page = await _pump(
        tester,
        locale: const Locale('ar'),
        source: FakeGridSource(filters: _filters),
      );
      page.source.fetches.single.answer(gridItems(6));
      await settleGridPage(tester);
      final width = _window(tester).width;
      final gutter = _tokens(tester).spacing.gutter;
      final cards = [for (var i = 0; i < 4; i++) tester.getRect(_card(i))];
      expect(width - cards[0].right, closeTo(gutter, 0.01));
      expect(cards[1].right, lessThan(cards[0].left));
      expect(cards[2].right, lessThan(cards[1].left));
      expect(cards[2].left, closeTo(gutter, 0.01));
      // Card 4 starts row 2, at the right again.
      expect(cards[3].right, closeTo(cards[0].right, 0.01));
      expect(cards[3].top, greaterThan(cards[0].bottom));

      // The Back's disc on the gutter at the right, the title 12 dp to its
      // left, and its arrow mirrored.
      final disc = tester.getRect(_disc);
      final title = tester.getRect(find.text('Trending'));
      expect(width - disc.right, closeTo(gutter, 0.01));
      expect(disc.left - title.right, closeTo(12, 0.01));
      expect(_way(tester), -1);
      // The chips run from the right too, All first.
      final all = tester.getRect(_chipAt(0));
      expect(width - all.right, closeTo(gutter, 0.01));
      expect(tester.getRect(_chipAt(1)).right, lessThan(all.left));
    },
  );

  // -- A tab return (plan 3E; Rulings 3E-3 and 3E-4; I5) ---------------------
  //
  // The page leaves the tree and is built anew on its route, as a tab switch
  // and its return do (_pumpReturning): its list comes back from the kept
  // lists, its offset from its page storage.

  testWidgets(
    'a list that came back from the kept lists is laid out at its kept offset in its first frame, with no fade, and asks for no frame at rest',
    (tester) async {
      final page = await _pumpReturning(tester);
      final source = page.page.source;
      source.fetches.single.answer(gridItems(30));
      await settleGridPage(tester);
      // Down past the first rows: card 1's row is let go of.
      _position(tester).jumpTo(1000);
      await tester.pumpAndSettle();
      expect(findStop('grid.0', skipOffstage: false), findsNothing);

      await _away(tester, page);
      expect(await _back(tester, page), 1000, reason: 'its first frame');
      expect(source.requests, hasLength(1), reason: 'the kept list, no fetch');
      expect(_card(15), findsOneWidget);
      expect(
        findStop('grid.0', skipOffstage: false),
        findsNothing,
        reason: 'the top of the grid is never built',
      );
      // Shown at once: no fade, and nothing runs.
      expect(_opacity(tester), same(kAlwaysCompleteAnimation));
      expect(tester.hasRunningAnimations, isFalse);
      // The scroll view's new extent asks for one frame, for its semantics,
      // and then nothing does.
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.binding.delayed(const Duration(seconds: 5));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(_position(tester).pixels, 1000);
      expect(_opacity(tester), same(kAlwaysCompleteAnimation));
    },
  );

  testWidgets(
    "a kept list under another filter than its offset's starts at the top",
    (tester) async {
      final page = await _pumpReturning(
        tester,
        source: FakeGridSource(filters: _filters),
      );
      final source = page.page.source;
      source.fetches.single.answer(gridItems(30));
      await settleGridPage(tester);
      _position(tester).jumpTo(1000);
      await tester.pumpAndSettle();
      await _away(tester, page);
      // The offset was kept under All, and so was the list: kept under Drama
      // now, as a list of another filter than its offset's.
      final lists = _keptLists(tester);
      final key = _routeKey(tester);
      final kept = lists.read(key)!;
      expect(kept.filter, isNull);
      lists.keep(
        key,
        KeptList(
          target: kept.target,
          items: kept.items,
          pages: kept.pages,
          more: kept.more,
          filter: 'drama',
          fetchedAt: kept.fetchedAt,
        ),
      );

      expect(await _back(tester, page), 0, reason: 'its first frame');
      await tester.pumpAndSettle();
      expect(_position(tester).pixels, 0, reason: 'nor after it');
      expect(tester.widget<NfChip>(_chip('Drama')).selected, isTrue);
      expect(_card(0), findsOneWidget);
      expect(source.requests, hasLength(1), reason: 'the kept list, no fetch');
    },
  );

  testWidgets(
    "a background refresh that lands moves focus to the focused card's new place",
    (tester) async {
      final page = await _pumpReturning(tester, preset: FormFactorPreset.tv);
      final source = page.page.source;
      source.fetches.single.answer(gridItems(24));
      await settleGridPage(tester);
      await press(tester, 'RRRRR');
      expectFocus('grid.5');

      await _away(tester, page, stale: true);
      await _back(tester, page);
      await tester.pumpAndSettle();
      // Card 6 comes back with focus, and the list is asked again behind it.
      expectFocus('grid.5');
      expect(_askedOf(source), [(0, 0, null), (0, 0, null)]);
      expect(source.requests.last.background, isTrue);
      // Four titles ahead of the old ones: card 6's, which its listing now
      // calls something else, is card 10.
      source.fetches.last.answer([
        ...gridItems(4, from: 100),
        for (var i = 0; i < 20; i++) i == 5 ? _renamed(5) : gridItem(i),
      ]);
      await tester.pump();
      expectFocus('grid.5');
      // Once the frame has laid the new list out.
      await tester.pump();
      expectFocus('grid.9');
      expect(tester.widget<NfPosterCard>(_card(9)).title, 'Title 5, renamed');
      expect(tester.widget<NfPosterCard>(_card(5)).title, 'Title 1');
    },
  );

  // Beyond the brief: a card the grid has let go of is brought back as an
  // entry brings back a remembered card (Ruling 3B-31).
  testWidgets(
    'a background refresh that moves the focused card past what the grid has built brings its row in, and focus lands on it',
    (tester) async {
      final page = await _pumpReturning(tester, preset: FormFactorPreset.tv);
      final source = page.page.source;
      source.fetches.single.answer(gridItems(48));
      await settleGridPage(tester);
      await press(tester, 'RRRRR');
      expectFocus('grid.5');
      await _away(tester, page, stale: true);
      await _back(tester, page);
      await tester.pumpAndSettle();
      expectFocus('grid.5');
      expect(findStop('grid.41', skipOffstage: false), findsNothing);
      // Thirty-six titles ahead: card 6's is card 42, six rows down.
      source.fetches.last.answer([
        ...gridItems(36, from: 100),
        ...gridItems(12),
      ]);
      await settleGridPage(tester);
      await tester.pumpAndSettle();
      expectFocus('grid.41');
      expect(tester.widget<NfPosterCard>(_card(41)).title, 'Title 5');
      expect(_position(tester).pixels, greaterThan(0));
    },
  );

  testWidgets(
    "when the focused card went, focus stays at its place, or goes to card 1 past the new list's end",
    (tester) async {
      final page = await _pumpReturning(tester, preset: FormFactorPreset.tv);
      final source = page.page.source;
      source.fetches.single.answer(gridItems(24));
      await settleGridPage(tester);
      await press(tester, 'RRRRR');
      expectFocus('grid.5');

      // Gone, from a list as long: the card now at its place.
      await _away(tester, page, stale: true);
      await _back(tester, page);
      await tester.pumpAndSettle();
      expectFocus('grid.5');
      source.fetches.last.answer(gridItems(24, from: 100));
      await settleGridPage(tester);
      await tester.pumpAndSettle();
      expectFocus('grid.5');
      expect(tester.widget<NfPosterCard>(_card(5)).title, 'Title 105');

      // Gone, past the end of a shorter list: card 1, and the page at its
      // top, as row 1 keeps it.
      await press(tester, 'DDD');
      expectFocus('grid.23');
      await _away(tester, page, stale: true);
      await _back(tester, page);
      await tester.pumpAndSettle();
      expectFocus('grid.23');
      expect(_position(tester).pixels, greaterThan(0));
      source.fetches.last.answer(gridItems(8, from: 200));
      await settleGridPage(tester);
      await tester.pumpAndSettle();
      expectFocus('grid.0');
      expect(tester.widget<NfPosterCard>(_card(0)).title, 'Title 200');
      expect(_position(tester).pixels, 0);
    },
  );

  testWidgets(
    'a key pressed while the refresh runs leaves focus where the key put it',
    (tester) async {
      final page = await _pumpReturning(tester, preset: FormFactorPreset.tv);
      final source = page.page.source;
      source.fetches.single.answer(gridItems(24));
      await settleGridPage(tester);
      await press(tester, 'RRRRR');
      expectFocus('grid.5');
      await _away(tester, page, stale: true);
      await _back(tester, page);
      await tester.pumpAndSettle();
      expectFocus('grid.5');
      // Down while the refresh runs: card 12.
      await press(tester, 'D');
      expectFocus('grid.11');
      // Four titles ahead: card 6's title is card 10 now, and card 12's card
      // 16. Focus stays on card 12.
      source.fetches.last.answer([
        ...gridItems(4, from: 100),
        ...gridItems(20),
      ]);
      await settleGridPage(tester);
      await tester.pumpAndSettle();
      expectFocus('grid.11');
      expect(tester.widget<NfPosterCard>(_card(11)).title, 'Title 7');
    },
  );

  testWidgets('with no focus shown, a refresh keeps the offset, clamped', (
    tester,
  ) async {
    final page = await _pumpReturning(tester);
    final source = page.page.source;
    source.fetches.single.answer(gridItems(30));
    await settleGridPage(tester);
    _position(tester).jumpTo(1000);
    await tester.pumpAndSettle();
    await _away(tester, page, stale: true);
    expect(await _back(tester, page), 1000);
    await tester.pumpAndSettle();
    // A touch hides focus; then focus goes onto a card wholly in view with
    // no key, as the app may put it: it doesn't show.
    await tester.tapAt(
      tester.getTopLeft(find.byType(CustomScrollView)) + const Offset(4, 400),
    );
    await tester.pumpAndSettle();
    final card = _firstWholeCard(tester);
    final context = _context(tester);
    expect(
      FocusEngine.of(context)
          .focusStop(FocusMemory.routeKeyOf(context), 'grid.$card'),
      isTrue,
    );
    await tester.pumpAndSettle();
    expectFocus('grid.$card');
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
    expect(_position(tester).pixels, 1000);
    // Its title far down the new list: nothing moves, the page included.
    source.fetches.last.answer([
      for (var i = 0; i < 30; i++) i == 28 ? gridItem(card) : gridItem(100 + i),
    ]);
    await settleGridPage(tester);
    await tester.pumpAndSettle();
    expectFocus('grid.$card');
    expect(
      tester.widget<NfPosterCard>(_card(card)).title,
      'Title ${100 + card}',
    );
    expect(_position(tester).pixels, 1000);

    // A list too short for the offset: clamped to its extent.
    await _away(tester, page, stale: true);
    expect(await _back(tester, page), 1000);
    await tester.pumpAndSettle();
    source.fetches.last.answer(gridItems(12, from: 200));
    await settleGridPage(tester);
    await tester.pumpAndSettle();
    final position = _position(tester);
    expect(position.maxScrollExtent, allOf(greaterThan(0), lessThan(1000)));
    expect(position.pixels, position.maxScrollExtent);
  });

  testWidgets('the filter kept with the list comes back selected', (
    tester,
  ) async {
    final page = await _pumpReturning(
      tester,
      source: FakeGridSource(filters: _filters),
    );
    final source = page.page.source;
    source.fetches.single.answer(gridItems(12));
    await settleGridPage(tester);
    await tester.tap(_chip('Comedy'));
    await tester.pump();
    source.fetches.last.answer(gridItems(12, from: 100));
    await settleGridPage(tester);
    expect(tester.widget<NfChip>(_chip('Comedy')).selected, isTrue);

    await _away(tester, page);
    await _back(tester, page);
    expect(tester.widget<NfChip>(_chip('Comedy')).selected, isTrue);
    expect(tester.widget<NfChip>(_chip('All')).selected, isFalse);
    expect(tester.widget<NfPosterCard>(_card(0)).title, 'Title 100');
    expect(_askedOf(source), [(0, 0, null), (0, 0, 'comedy')]);
  });

  testWidgets('under Reduce Motion a return shows at once', (tester) async {
    final page = await _pumpReturning(tester, reduceMotion: true);
    page.page.source.fetches.single.answer(gridItems(30));
    await settleGridPage(tester);
    _position(tester).jumpTo(1000);
    await tester.pumpAndSettle();
    await _away(tester, page);
    expect(await _back(tester, page), 1000);
    // In the frame it comes back: no fade, and nothing runs.
    expect(_card(15), findsOneWidget);
    expect(_opacity(tester), same(kAlwaysCompleteAnimation));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(_position(tester).pixels, 1000);
  });

  // -- Task 3E-1b's review fixes (plan 3E, Ruling 3E-32) ---------------------
  //
  // I1: an offset kept past the list's end, as a footer the kept list doesn't
  // draw leaves one, starts at the end in the return's first frame, nothing
  // springs back, and no page is asked from inside a layout. M1: the place
  // rule looks again after the frame, at a key, a touch and a page over it.

  for (final reduceMotion in [false, true]) {
    testWidgets(
      'a list left at its very end while its next page loaded comes back at its end at once, with no error, and asks that page again once, after the frame${reduceMotion ? ', under Reduce Motion' : ''}',
      (tester) async {
        final page = await _pumpReturning(tester, reduceMotion: reduceMotion);
        final source = page.page.source;
        source.fetches.single.answer(gridItems(30), more: true);
        await settleGridPage(tester);
        // At the grid's end page 1 is asked, and its spinner shows under it.
        _position(tester).jumpTo(_position(tester).maxScrollExtent);
        await tester.pump();
        expect(_askedOf(source).last, (1, 30, null));
        await tester.pump();
        expect(_spinner, findsOneWidget);
        // Down to the very end, the spinner's row and all.
        _position(tester).jumpTo(_position(tester).maxScrollExtent);
        await tester.pump();
        await _expectBackAtEnd(tester, page, asking: (1, 30, null));
      },
    );
  }

  testWidgets(
    'a list left at its very end under "Couldn\'t load more" comes back at its end at once, with no error, and asks that page again once, after the frame',
    (tester) async {
      final page = await _pumpReturning(tester);
      final source = page.page.source;
      source.fetches.single.answer(gridItems(30), more: true);
      await settleGridPage(tester);
      _position(tester).jumpTo(_position(tester).maxScrollExtent);
      await tester.pump();
      expect(_askedOf(source).last, (1, 30, null));
      source.fetches.last.fail(const GridFetchFailed(FailureReason.offline));
      await settleGridPage(tester);
      expect(find.text("Couldn't load more"), findsOneWidget);
      _position(tester).jumpTo(_position(tester).maxScrollExtent);
      await tester.pump();
      await _expectBackAtEnd(tester, page, asking: (1, 30, null));
    },
  );

  testWidgets(
    "TV: a list left with focus on the footer's Retry comes back at its end at once, with no error, and asks that page again once, after the frame",
    (tester) async {
      final page = await _pumpReturning(tester, preset: FormFactorPreset.tv);
      final source = page.page.source;
      source.fetches.single.answer(gridItems(30), more: true);
      await settleGridPage(tester);
      expectFocus('grid.0');
      // Down to the last row asks page 1, which fails.
      await press(tester, 'DDDD');
      expectFocus('grid.24');
      expect(_askedOf(source).last, (1, 30, null));
      source.fetches.last.fail(const GridFetchFailed(FailureReason.offline));
      await settleGridPage(tester);
      // Down from the last row reaches the footer's Retry, at the very end.
      await press(tester, 'D');
      expectFocus('grid-more-retry');
      await tester.pumpAndSettle();
      expect(
        _position(tester).pixels,
        _position(tester).maxScrollExtent,
        reason: 'the page is at its very end',
      );
      await _expectBackAtEnd(tester, page, asking: (1, 30, null));
    },
  );

  // Ruling 3E-33(a) (Task 3E-2a's concern 8): the stop a TV return remembers
  // is gone, as the footer's Retry is, which the kept list doesn't draw. Its
  // place is the end, so the page's InitialFocus names the last card, which
  // the first frame lays out there; card 1 isn't mounted at the end, so
  // naming it would leave no stop focused, and a TV with none answers no key.
  testWidgets(
    "TV: a return to a list left with focus on the footer's Retry focuses its last card, the card now at that place, and never no stop",
    (tester) async {
      final (_, first) = await _backFromFooterRetry(tester);
      expect(first, _position(tester).maxScrollExtent, reason: 'at its end');
      expect(_entryNamed(tester), 'grid.29');
      // Page 1 is asked again after the frame, and its spinner turns: so
      // frames, and no settle.
      for (var frame = 1; frame <= 10; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(focusedStopId(), 'grid.29', reason: 'frame $frame');
      }
      await tester.pump(const Duration(seconds: 2));
      expect(focusedStopId(), 'grid.29', reason: '2 s on');
      expect(_position(tester).pixels, first, reason: 'it stays at its end');
      expect(_spinner, findsOneWidget, reason: 'page 1 asked again');
      // The viewer is on the grid: Up moves within it.
      await press(tester, 'U');
      expectFocus('grid.23');
    },
  );

  testWidgets(
    "TV: a return that names its last card for its entry names card 1 again once another list replaces the grid's",
    (tester) async {
      final (page, _) = await _backFromFooterRetry(
        tester,
        source: FakeGridSource(filters: _filters),
      );
      await tester.pump(const Duration(milliseconds: 16));
      expectFocus('grid.29');
      expect(_entryNamed(tester), 'grid.29');
      _controllerOf(tester).selectFilter('drama');
      await tester.pump();
      expect(_askedOf(page.page.source).last, (0, 0, 'drama'));
      expect(_entryNamed(tester), 'grid.0', reason: 'another list');
      page.page.source.fetches.last.answer(gridItems(12));
      await settleGridPage(tester);
      expect(_entryNamed(tester), 'grid.0');
    },
  );

  // Ruling 3E-34 (Task 3E-2a's review, M2), amending Ruling 3E-33(c): the
  // pager's deferral is needed, not merely defensive. A jump in the old
  // layout, as a D-pad's reveal makes one, past the new end of a shorter
  // list in the frame that lays it out: the pixels changed since the last
  // layout, so the range-keeping physics leaves the position out of range,
  // the idle activity starts a ballistic inside that layout, and its scroll
  // notification reaches the pager there.
  for (final preset in [FormFactorPreset.phonePortrait, FormFactorPreset.tv]) {
    testWidgets(
      "a jump past a shrinking list's new end, in the frame its refresh lands, asks the next page once, after the frame, and nothing throws, ${preset.name}",
      (tester) async {
        final page = await _pumpReturning(tester, preset: preset);
        final source = page.page.source;
        source.fetches.single.answer(gridItems(60));
        await settleGridPage(tester);
        _position(tester).jumpTo(_position(tester).maxScrollExtent);
        await tester.pumpAndSettle();
        await _away(tester, page, stale: true);
        await _back(tester, page);
        await tester.pumpAndSettle();
        expect(source.requests.last.background, isTrue);
        final asked = source.requests.length;
        final oldMax = _position(tester).maxScrollExtent;
        final view = _position(tester).viewportDimension;
        // Twelve titles and more land; the frame that lays them out is next.
        source.fetches.last.answer(gridItems(12, from: 100), more: true);
        await tester.pump();
        expect(_stateOf(tester).items, hasLength(12), reason: 'not laid out');
        // A jump in the old layout, far enough from its end to ask nothing.
        final target = oldMax - view - 1;
        _position(tester).jumpTo(target);
        expect(source.requests, hasLength(asked), reason: 'the jump asks none');
        // The frame's phase at each change of the page's state from now on.
        final phases = <SchedulerPhase>[];
        final changes =
            ProviderScope.containerOf(
              tester.element(find.byType(GridPage)),
              listen: false,
            ).listen(
              gridPageControllerProvider(_target, _routeKey(tester)),
              (_, _) => phases.add(SchedulerBinding.instance.schedulerPhase),
            );
        addTearDown(changes.close);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(
          target,
          greaterThan(_position(tester).maxScrollExtent),
          reason: 'the jump lies past the new end',
        );
        expect(
          phases,
          isNot(contains(SchedulerPhase.persistentCallbacks)),
          reason: "no change inside the frame's build or layout",
        );
        expect(_askedOf(source).skip(asked).toList(), [
          (1, 12, null),
        ], reason: 'asked once, after the frame');
        // Flutter's correction brings the view back within the list, page
        // 1's spinner under it, which turns meanwhile: so frames, no settle.
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(tester.takeException(), isNull);
        expect(source.requests, hasLength(asked + 1));
      },
    );
  }

  testWidgets(
    'a background refresh that lands a shorter list with more under a view at its end asks the next page once, after the frame, and nothing throws',
    (tester) async {
      final page = await _pumpReturning(tester);
      final source = page.page.source;
      source.fetches.single.answer(gridItems(30));
      await settleGridPage(tester);
      _position(tester).jumpTo(_position(tester).maxScrollExtent);
      await tester.pumpAndSettle();
      await _away(tester, page, stale: true);
      await _back(tester, page);
      await tester.pumpAndSettle();
      expect(source.requests.last.background, isTrue);
      final asked = source.requests.length;
      // Twelve titles and more: the view, at the old list's end, lies past
      // the new one's, and the scroll view corrects it inside the layout of
      // the frame that lays the new list out.
      source.fetches.last.answer(gridItems(12, from: 100), more: true);
      int? askedInLayout;
      // Read after that frame, before the frame's own work after it.
      tester.binding.addPostFrameCallback(
        (_) => askedInLayout = source.requests.length,
      );
      await _land(tester);
      expect(tester.takeException(), isNull);
      expect(askedInLayout, asked, reason: 'nothing asked inside the layout');
      expect(source.requests, hasLength(asked + 1));
      expect(_askedOf(source).last, (1, 12, null));
      // The view goes back within the new list, page 1's spinner under it,
      // which turns meanwhile: so frames, and no settle.
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(tester.takeException(), isNull);
      expect(source.requests, hasLength(asked + 1));
      expect(
        _position(tester).pixels,
        lessThanOrEqualTo(_position(tester).maxScrollExtent),
      );
    },
  );

  testWidgets(
    'a key pressed after a refresh lands, before the frame that lays it out, leaves focus where the key put it',
    (tester) async {
      final page = await _returnedAtCard6(tester);
      // Four titles ahead: card 6's title is card 10 now.
      page.page.source.fetches.last.answer([
        ...gridItems(4, from: 100),
        ...gridItems(20),
      ]);
      // It lands; the frame that lays the new list out is still to come.
      await tester.pump();
      expectFocus('grid.5');
      // Down, in the old list's layout: card 12. Its frame lays out the new.
      await press(tester, 'D');
      expectFocus('grid.11');
      await tester.pumpAndSettle();
      expectFocus('grid.11');
      expect(tester.widget<NfPosterCard>(_card(11)).title, 'Title 7');
    },
  );

  testWidgets(
    'a touch after a refresh lands, before the frame that lays it out, moves no focus',
    (tester) async {
      final page = await _returnedAtCard6(tester);
      page.page.source.fetches.last.answer([
        ...gridItems(4, from: 100),
        ...gridItems(20),
      ]);
      await tester.pump();
      expectFocus('grid.5');
      // A touch in the gutter hides focus, and moves it nowhere.
      await tester.tapAt(
        tester.getTopLeft(find.byType(CustomScrollView)) + const Offset(4, 4),
      );
      expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
      await tester.pump();
      await tester.pumpAndSettle();
      expectFocus('grid.5');
      expect(tester.widget<NfPosterCard>(_card(5)).title, 'Title 1');
    },
  );

  testWidgets(
    'a page pushed over the grid after a refresh lands, before the frame that lays it out, keeps its focus',
    (tester) async {
      final page = await _returnedAtCard6(tester);
      page.page.source.fetches.last.answer([
        ...gridItems(4, from: 100),
        ...gridItems(20),
      ]);
      await tester.pump();
      expectFocus('grid.5');
      // A page opened over it, as a link opens one, in the frame that lays
      // the new list out under it: focus is the new page's.
      await _cover(tester, Navigator.of(tester.element(find.byType(GridPage))));
      await tester.pumpAndSettle();
      expectFocus('over');
    },
  );

  // As a title that a link opens, while it loads (the review of Task 3S-9).
  testWidgets(
    'a page with no focus stop pushed over the grid as a refresh lands: focus never goes to a card under it',
    (tester) async {
      final page = await _returnedAtCard6(tester);
      page.page.source.fetches.last.answer([
        ...gridItems(4, from: 100),
        ...gridItems(20),
      ]);
      await tester.pump();
      expectFocus('grid.5');
      final navigator = Navigator.of(tester.element(find.byType(GridPage)));
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(builder: (_) => const SizedBox.expand()),
        ),
      );
      for (var frame = 0; frame < 4; frame++) {
        await tester.pump();
        expect(focusedStopId(), isNull, reason: 'frame $frame');
      }
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNull);
    },
  );

  // Ruling 3E-32(c), carried to plan 3S (Task 3S-9): a source that answers from
  // memory lands the refresh right after the return's first frame, before the
  // return's focus has looked.
  testWidgets(
    "a refresh answered at once, before the return's focus has landed, takes focus to the card's new place",
    (tester) async {
      final page = await _pumpReturning(tester, preset: FormFactorPreset.tv);
      final source = page.page.source;
      source.fetches.single.answer(gridItems(48));
      await settleGridPage(tester);
      await press(tester, 'DDRRRRR');
      expectFocus('grid.17');
      await tester.pumpAndSettle();
      final offset = _position(tester).pixels;
      expect(offset, greaterThan(0));

      // Takes the page away for long enough, and back to [items] at once.
      // They have landed as its first frame ends, that frame the old list's.
      Future<void> comeBackTo(List<BrowseItem> items) async {
        source.ready = GridBatch(items: items, more: false);
        await _away(tester, page, stale: true);
        final asked = source.requests.length;
        await _back(tester, page);
        expect(source.requests, hasLength(asked + 1));
        expect(_stateOf(tester).items, items);
        await settleGridPage(tester);
        await tester.pumpAndSettle();
      }

      // The same titles: the same card, and the page where it was.
      await comeBackTo(gridItems(48));
      expectFocus('grid.17');
      expect(_position(tester).pixels, offset);

      // Four titles ahead of them.
      await comeBackTo([...gridItems(4, from: 100), ...gridItems(44)]);
      expectFocus('grid.21');
      expect(tester.widget<NfPosterCard>(_card(21)).title, 'Title 17');

      // Far more than the grid has built.
      await comeBackTo([...gridItems(60, from: 200), ...gridItems(24)]);
      expectFocus('grid.77');
      expect(tester.widget<NfPosterCard>(_card(77)).title, 'Title 17');

      // Gone, from a list too short for its place: card 1, the page at its
      // top.
      await comeBackTo(gridItems(8, from: 300));
      expectFocus('grid.0');
      expect(_position(tester).pixels, 0);
    },
  );

  testWidgets(
    'a key pressed after such a refresh, before the frame that lays it out, leaves focus where the key put it',
    (tester) async {
      final page = await _pumpReturning(tester, preset: FormFactorPreset.tv);
      final source = page.page.source;
      source.fetches.single.answer(gridItems(24));
      await settleGridPage(tester);
      await press(tester, 'RRRRR');
      expectFocus('grid.5');
      source.ready = GridBatch(
        items: [...gridItems(4, from: 100), ...gridItems(20)],
        more: false,
      );
      await _away(tester, page, stale: true);
      await _back(tester, page);
      expect(_stateOf(tester).items, hasLength(24));
      await press(tester, 'D');
      await settleGridPage(tester);
      await tester.pumpAndSettle();
      expectFocus('grid.11');
      expect(tester.widget<NfPosterCard>(_card(11)).title, 'Title 7');
    },
  );

  testWidgets(
    "such a refresh leaves focus on the shell's rail, where the return left it",
    (tester) async {
      final page = await _pumpReturning(
        tester,
        preset: FormFactorPreset.tv,
        rail: true,
      );
      final source = page.page.source;
      source.fetches.single.answer(gridItems(24));
      await settleGridPage(tester);
      await press(tester, 'RRRRR');
      expectFocus('grid.5');
      source.ready = GridBatch(
        items: [...gridItems(4, from: 100), ...gridItems(20)],
        more: false,
      );
      page.shown.value = false;
      await tester.pump();
      await tester.pump(kKeptListMaxAge + const Duration(minutes: 1));
      Focus.of(tester.element(find.byKey(TestStop.boxKey('rail'))))
          .requestFocus();
      await tester.pump();
      expectFocus('rail');
      await _back(tester, page);
      await settleGridPage(tester);
      await tester.pumpAndSettle();
      expect(tester.widget<NfPosterCard>(_card(0)).title, 'Title 100');
      expectFocus('rail');
    },
  );

  // -- The grid's generation (plan 3E, Task 3E-2a; Ruling 3E-9; I2, N1) -----
  //
  // The page passes its state's generation to its grid, which keeps the cards
  // it built while the generation stays and its count only grows, and builds
  // them again when a list replaces its own.

  testWidgets("a page that lands keeps the grid's built cards", (tester) async {
    final page = await _pump(tester);
    final source = page.source;
    source.fetches.single.answer(gridItems(12), more: true);
    await settleGridPage(tester);
    // The view is short, so page 1 is asked for.
    expect(_askedOf(source), [(0, 0, null), (1, 12, null)]);
    final before = _cardsBuilt(tester);
    expect(before.keys, containsAll([0, 1, 2, 3, 4, 5]));

    source.fetches[1].answer(gridItems(12, from: 12));
    await _land(tester);
    expect(
      tester.widget<NfPosterGrid>(find.byType(NfPosterGrid)).itemCount,
      24,
    );
    // Every card page 0 built is the widget it was: none was built again.
    final after = _cardsBuilt(tester);
    for (final MapEntry(key: i, value: card) in before.entries) {
      expect(after[i], same(card), reason: 'card $i');
    }
    // Page 1's cards are built as they come into view.
    _position(tester).jumpTo(_position(tester).maxScrollExtent);
    await tester.pump();
    expect(tester.widget<NfPosterCard>(_card(23)).title, 'Title 23');
  });

  testWidgets(
    "a background refresh's landing, a filter's list and a retried page 0 build the grid's cards again",
    (tester) async {
      // Each new list lands in the frame after the grid's last, so the grid
      // keeps its element, and has as many items as the list it replaces:
      // only the generation tells the grid that its cards are another list's.
      // States that differ in it alone are equal (N1), so the page reads it.

      // A background refresh's landing: a stale kept list, replaced in place.
      final returning = await _pumpReturning(tester);
      var source = returning.page.source;
      source.fetches.single.answer(gridItems(12));
      await settleGridPage(tester);
      await _away(tester, returning, stale: true);
      await _back(tester, returning);
      await tester.pump();
      expect(source.requests.last.background, isTrue);
      var grid = tester.element(find.byType(NfPosterGrid));
      var before = _cardsBuilt(tester);
      source.fetches.last.answer(gridItems(12, from: 100));
      await _land(tester);
      _expectBuiltAgain(tester, grid, before, from: 100, why: 'refresh');

      // A filter's list.
      final page = await _pump(
        tester,
        source: FakeGridSource(filters: _filters),
      );
      source = page.source;
      source.fetches.single.answer(gridItems(12));
      await settleGridPage(tester);
      grid = tester.element(find.byType(NfPosterGrid));
      before = _cardsBuilt(tester);
      _controllerOf(tester).selectFilter('drama');
      source.fetches.last.answer(gridItems(12, from: 200));
      await _land(tester);
      _expectBuiltAgain(tester, grid, before, from: 200, why: 'filter');

      // A retried page 0: the next filter's page 0 fails, and its retry lands,
      // each before the next frame.
      grid = tester.element(find.byType(NfPosterGrid));
      before = _cardsBuilt(tester);
      _controllerOf(tester).selectFilter('comedy');
      source.fetches.last.fail(const GridFetchFailed(FailureReason.offline));
      // The failure lands, and no frame is drawn.
      await tester.idle();
      expect(_stateOf(tester).phase, GridPhase.failed);
      _controllerOf(tester).retry();
      source.fetches.last.answer(gridItems(12, from: 300));
      await _land(tester);
      _expectBuiltAgain(tester, grid, before, from: 300, why: 'retry');
      expect(_askedOf(source), [
        (0, 0, null),
        (0, 0, 'drama'),
        (0, 0, 'comedy'),
        (0, 0, 'comedy'),
      ]);
    },
  );

  // -- A card's menu (plan 3E, Task 3E-5; Ruling 3E-11) ----------------------

  testWidgets(
    "a card's long press, right click and ⋯ open its menu: View details opens its title, Add to bookmarks adds it made from its address, and a bookmarked card offers Remove from bookmarks",
    (tester) async {
      final bookmarks = _Bookmarks();
      final items = gridItems(6);
      // Card 3's title is bookmarked, made from the address it lists it by.
      await bookmarks.save(
        'https://site.test/details/3',
        madeFrom: 'https://site.test/title/3',
      );

      // A phone: a long press opens a sheet headed by the card's title.
      var page = await _pumpCards(tester, bookmarks, items: items);
      await tester.longPress(_card(0));
      await _menuOpens(tester);
      final sheet = find.byType(NfSheetSurface);
      expect(sheet, findsOneWidget);
      expect(
        find.descendant(of: sheet, matching: find.text('Title 0')),
        findsOneWidget,
      );
      expect(_menuRows(tester), [
        'View details',
        'Add to a collection',
        'Add to bookmarks',
      ]);
      await tester.tap(_menuRow('View details'));
      await tester.pumpAndSettle();
      expect(page.navigator.targets, [items[0].target]);
      expect(
        takeTitleSeed(tester, GridPage, items[0].target),
        TitleSeed(items[0]),
      );
      expect(bookmarks.toggle.adds, isEmpty);

      // A desktop: a right click opens a popover at the pointer, and Add to
      // bookmarks adds the card's item made from its address, under a scope
      // of its own that the page cancels as it goes.
      page = await _pumpCards(
        tester,
        bookmarks,
        items: items,
        preset: FormFactorPreset.desktop,
      );
      final at = tester.getCenter(_card(1));
      await _rightClick(tester, at);
      expect(tester.getTopLeft(find.byType(NfPopoverSurface)), at);
      expect(_menuRows(tester), [
        'View details',
        'Add to a collection',
        'Add to bookmarks',
      ]);
      await tester.tap(_menuRow('Add to bookmarks'));
      await tester.pumpAndSettle();
      final add = bookmarks.toggle.adds.single;
      expect(add.item, items[1]);
      expect(add.madeFrom, 'https://site.test/title/1');
      expect(add.scope.isCancelled, isFalse);
      expect(page.navigator.targets, isEmpty);

      // The ⋯, which a pointer over the card shows, named More options.
      expect(tester.widget<NfPosterCard>(_card(2)).moreLabel, 'More options');
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(_card(2)));
      await tester.pump();
      final more = find.descendant(
        of: _card(2),
        matching: find.byMaterialTooltip('More options'),
      );
      expect(more, findsOneWidget);
      await mouse.moveTo(tester.getCenter(more));
      await tester.pump();
      await mouse.down(tester.getCenter(more));
      await mouse.up();
      await _menuOpens(tester);
      expect(find.byType(NfPopoverSurface), findsOneWidget);
      expect(_menuRows(tester), [
        'View details',
        'Add to a collection',
        'Add to bookmarks',
      ]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await mouse.removePointer();

      // A bookmarked card offers Remove from bookmarks in its place.
      await _rightClick(tester, tester.getCenter(_card(3)));
      expect(_menuRows(tester), [
        'View details',
        'Add to a collection',
        'Remove from bookmarks',
      ]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      // An add still running as the page goes is no longer wanted: its
      // scope is cancelled, and its answer says nothing.
      final running = bookmarks.toggle.pending = Completer<bool>();
      await _rightClick(tester, tester.getCenter(_card(4)));
      await tester.tap(_menuRow('Add to bookmarks'));
      await tester.pumpAndSettle();
      final last = bookmarks.toggle.adds.last;
      expect(last.item, items[4]);
      expect(last.scope.isCancelled, isFalse);
      await pumpAppScreen(tester, const SizedBox());
      expect(last.scope.isCancelled, isTrue);
      running.complete(false);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      bookmarks.toggle.pending = null;

      // An AniList card is listed by anilist:<id> (plan 3F, Ruling 3F-6), so
      // its menu offers the bookmark, as a TMDB card's does; a blank card
      // names no address: View details alone.
      await _pumpCards(
        tester,
        bookmarks,
        items: [
          ...gridItems(2),
          const BrowseItem(
            title: 'An Anime',
            target: AniListTitle(21, name: 'An Anime'),
          ),
          BrowseItem(
            title: 'No Address',
            target: ProviderTitle(
              (items[0].target as ProviderTitle).plugin,
              '   ',
              name: 'No Address',
            ),
          ),
        ],
        preset: FormFactorPreset.desktop,
      );
      for (final (card, rows) in [
        (2, ['View details', 'Add to a collection', 'Add to bookmarks']),
        (3, ['View details']),
      ]) {
        await _rightClick(tester, tester.getCenter(_card(card)));
        expect(_menuRows(tester), rows, reason: 'card $card');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    "a second request while a card reads its bookmark state opens no second menu, and once the menu is gone a request opens it again (Ruling 3E-42, M1)",
    (tester) async {
      final bookmarks = _Bookmarks();
      await _pumpCards(tester, bookmarks);
      // Two requests before the card's read has answered: its options,
      // twice, as a second long press or Menu press can come.
      final options = tester.widget<NfPosterCard>(_card(0)).onOptions!;
      options(null);
      options(null);
      await _menuOpens(tester);
      // Both reads answer while the first menu is open.
      for (var turn = 0; turn < 10; turn++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.byType(NfSheetSurface), findsOneWidget);
      expect(_menuRows(tester), [
        'View details',
        'Add to a collection',
        'Add to bookmarks',
      ]);
      // One dismissal leaves nothing standing.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(NfSheetSurface), findsNothing);
      expect(find.byType(NfMenuRow), findsNothing);
      // A request after it opens one again.
      tester.widget<NfPosterCard>(_card(0)).onOptions!(null);
      await _menuOpens(tester);
      expect(find.byType(NfSheetSurface), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(bookmarks.toggle.adds, isEmpty);
    },
  );

  testWidgets(
    'Enter in the menu opens the title, and Delete removes the bookmark',
    (tester) async {
      final bookmarks = _Bookmarks();
      final items = gridItems(6);
      final saved = await bookmarks.save(
        'https://site.test/details/3',
        madeFrom: 'https://site.test/title/3',
      );
      final page = await _pumpCards(
        tester,
        bookmarks,
        items: items,
        preset: FormFactorPreset.desktop,
      );
      // Enter straight after a right click picks the focused first row, View
      // details.
      await _rightClick(tester, tester.getCenter(_card(3)));
      expect(focusedStopId(), 'menu.0');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(NfPopoverSurface), findsNothing);
      expect(page.navigator.targets, [items[3].target]);
      // Delete picks Remove from bookmarks, wherever focus is in the menu.
      await _rightClick(tester, tester.getCenter(_card(3)));
      expect(find.text('Del'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(find.byType(NfPopoverSurface), findsNothing);
      expect(bookmarks.toggle.removes, [saved]);
      // On a card with no bookmark, Delete picks nothing.
      await _rightClick(tester, tester.getCenter(_card(1)));
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(find.byType(NfPopoverSurface), findsOneWidget);
      expect(bookmarks.toggle.removes, [saved]);
    },
  );

  testWidgets(
    "Shift+F10 and the Menu key open a focused card's menu, focused on its first row",
    (tester) async {
      final bookmarks = _Bookmarks();
      await _pumpCards(tester, bookmarks, preset: FormFactorPreset.desktop);
      await tabTo(tester, 'grid.2');
      // Under the focused card, as a key asks, with focus on View details.
      final card = tester.getRect(_card(2));
      await _shiftF10(tester);
      final popover = tester.getRect(find.byType(NfPopoverSurface));
      expect(popover.top, greaterThanOrEqualTo(card.top));
      expect(popover.left, moreOrLessEquals(card.left, epsilon: 8));
      expect(_menuRows(tester), [
        'View details',
        'Add to a collection',
        'Add to bookmarks',
      ]);
      expect(focusedStopId(), 'menu.0');
      // Esc closes it, and focus comes back to the card.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(NfPopoverSurface), findsNothing);
      expectFocus('grid.2');
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await _menuOpens(tester);
      expect(find.byType(NfPopoverSurface), findsOneWidget);
      expect(_menuRows(tester), [
        'View details',
        'Add to a collection',
        'Add to bookmarks',
      ]);
      expect(focusedStopId(), 'menu.0');

      // A TV's Menu key opens the same menu as the side panel.
      await _pumpCards(tester, bookmarks, preset: FormFactorPreset.tv);
      expectFocus('grid.0');
      await press(tester, 'M');
      await _menuOpens(tester);
      expect(find.byType(NfTvPanelSurface), findsOneWidget);
      expect(focusedStopId(), 'menu.0');
    },
  );

  testWidgets("a failed add says Couldn't add to bookmarks", (tester) async {
    final bookmarks = _Bookmarks()..toggle.answer = false;
    await _pumpCards(tester, bookmarks);
    await tester.longPress(_card(0));
    await _menuOpens(tester);
    await tester.tap(_menuRow('Add to bookmarks'));
    await tester.pumpAndSettle();
    expect(bookmarks.toggle.adds, hasLength(1));
    expect(find.text("Couldn't add to bookmarks"), findsOneWidget);
    // It goes after its time; an add that worked says nothing.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't add to bookmarks"), findsNothing);
    bookmarks.toggle.answer = true;
    await tester.longPress(_card(1));
    await _menuOpens(tester);
    await tester.tap(_menuRow('Add to bookmarks'));
    await tester.pumpAndSettle();
    expect(bookmarks.toggle.adds, hasLength(2));
    expect(find.text("Couldn't add to bookmarks"), findsNothing);
  });

  testWidgets('TV: OK held on a card opens its menu as a side panel', (
    tester,
  ) async {
    final bookmarks = _Bookmarks();
    final items = gridItems(6);
    final page = await _pumpCards(
      tester,
      bookmarks,
      items: items,
      preset: FormFactorPreset.tv,
    );
    expectFocus('grid.0');
    // OK held to its first repeat, at Android's cadence.
    await hold(
      tester,
      'O',
      repeats: 1,
      initialDelay: const Duration(milliseconds: 400),
    );
    await _menuOpens(tester);
    final panel = find.byType(NfTvPanelSurface);
    expect(panel, findsOneWidget);
    expect(tester.getSize(panel).width, 360);
    expect(
      find.descendant(of: panel, matching: find.text('Title 0')),
      findsOneWidget,
    );
    expect(_menuRows(tester), [
      'View details',
      'Add to a collection',
      'Add to bookmarks',
    ]);
    expect(focusedStopId(), 'menu.0');
    // The hold opened the menu, and opened no title as it came up.
    expect(page.navigator.targets, isEmpty);
    await press(tester, 'DDO');
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    expect(bookmarks.toggle.adds.single.madeFrom, 'https://site.test/title/0');
  });

  testWidgets(
    'right to left, the menu at the pointer opens on its mirrored side',
    (tester) async {
      final bookmarks = _Bookmarks();
      await _pumpCards(
        tester,
        bookmarks,
        preset: FormFactorPreset.desktop,
        locale: const Locale('ar'),
      );
      // Its start corner, the right one, at the pointer: it reaches left.
      final at = tester.getCenter(_card(1));
      await _rightClick(tester, at);
      final popover = tester.getRect(find.byType(NfPopoverSurface));
      expect([popover.right, popover.top], [at.dx, at.dy]);
      // View details, Add to a collection and Add to bookmarks.
      expect(_menuRows(tester), hasLength(3));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      // Left to right, its left corner.
      await _pumpCards(tester, bookmarks, preset: FormFactorPreset.desktop);
      final ltr = tester.getCenter(_card(1));
      await _rightClick(tester, ltr);
      expect(tester.getRect(find.byType(NfPopoverSurface)).topLeft, ltr);
    },
  );

  testWidgets(
    "at 200 % text and under Reduce Motion a card's menu opens where it ends, with nothing overflowing",
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final bookmarks = _Bookmarks();
      for (final (preset, surface) in <(FormFactorPreset, Type)>[
        (FormFactorPreset.phonePortrait, NfSheetSurface),
        (FormFactorPreset.desktop, NfPopoverSurface),
      ]) {
        final reason = preset.name;
        final page = await _pump(
          tester,
          preset: preset,
          reduceMotion: true,
          bookmarks: bookmarks,
        );
        page.source.fetches.single.answer(gridItems(6));
        await settleGridPage(tester);
        // A long press on a phone, a right click on a desktop.
        if (preset == FormFactorPreset.desktop) {
          final mouse = await tester.createGesture(
            kind: PointerDeviceKind.mouse,
            buttons: kSecondaryMouseButton,
          );
          await mouse.down(tester.getCenter(_card(0)));
          await mouse.up();
          await mouse.removePointer();
        } else {
          await tester.longPress(_card(0));
        }
        // The frame the menu first shows in, once its state is read: it
        // stands where it ends, and fades alone, as the kit's overlays do
        // under Reduce Motion.
        for (
          var i = 0;
          i < 100 && find.byType(surface).evaluate().isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
          await tester.pump();
        }
        final first = tester.getRect(find.byType(surface));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: reason);
        expect(tester.getRect(find.byType(surface)), first, reason: reason);
        expect(_menuRows(tester), [
          'View details',
          'Add to a collection',
          'Add to bookmarks',
        ], reason: reason);
      }
    },
  );

  // -- Reduce Motion -------------------------------------------------------------

  testWidgets(
    "under Reduce Motion a reveal in the grid jumps, page 0's content shows at once with no controller made, and nothing animates at rest",
    (tester) async {
      final page = await _pump(
        tester,
        preset: FormFactorPreset.desktop,
        reduceMotion: true,
      );
      page.source.fetches.single.answer(gridItems(35));
      await _land(tester);
      // The content shows in the frame it lands: no fade, and nothing runs.
      expect(find.byType(NfPosterCard), findsWidgets);
      expect(_opacity(tester), same(kAlwaysCompleteAnimation));
      expect(tester.hasRunningAnimations, isFalse);
      // The scroll view's new extent asks for one frame, for its semantics,
      // and then nothing does.
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);

      // The keyboard's first Down lands on the route's first stop, the Back,
      // and the next enters the grid; Down then keeps the column, and the
      // reveal jumps.
      await press(tester, 'D');
      expectFocus('grid-back');
      await press(tester, 'D');
      expectFocus('grid.0');
      final position = _position(tester);
      await press(tester, 'D');
      await press(tester, 'D', between: const Duration(milliseconds: 400));
      expectFocus('grid.14');
      await tester.pump();
      expect(position.pixels, greaterThan(0));
      expect(position.activity, isA<IdleScrollActivity>());
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.binding.delayed(const Duration(seconds: 5));
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  // -- 200 % text ----------------------------------------------------------------

  testWidgets(
    'at 200 % text on phonePortrait and desktop nothing overflows, header and filters included',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const title =
          'The most popular movies on the service this week, and then some more';
      FakeGridSource source() => FakeGridSource(
        title: title,
        subtitle: 'Cinemeta, the catalog of every film and series',
        filters: const [
          GridFilter(id: 'scifi', label: 'Science fiction'),
          GridFilter(id: 'docs', label: 'Documentary'),
          GridFilter(id: 'animation', label: 'Animation'),
          GridFilter(id: 'thriller', label: 'Thriller'),
        ],
      );
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        final why = preset.name;
        // Loading, a page, and a later page that failed.
        var page = await _pump(tester, preset: preset, source: source());
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$why, loading');
        page.source.fetches.single.answer(gridItems(3), more: true);
        await settleGridPage(tester);
        expect(tester.takeException(), isNull, reason: '$why, loaded');
        expect(page.source.requests, hasLength(2), reason: why);
        page.source.fetches.last.fail(
          const GridFetchFailed(FailureReason.needsCheck),
        );
        await settleGridPage(tester);
        expect(tester.takeException(), isNull, reason: '$why, more failed');
        // The header has three lines for its title, no more, and the chips
        // scroll.
        final heading = tester.widget<Text>(find.text(title));
        expect(
          [heading.maxLines, heading.overflow],
          [3, TextOverflow.ellipsis],
          reason: why,
        );
        expect(find.byType(NfChip), findsNWidgets(5), reason: why);
        final grid = tester
            .stateList<ScrollableState>(find.byType(Scrollable))
            .firstWhere((list) => list.widget.axis == Axis.vertical)
            .position;
        grid.jumpTo(grid.maxScrollExtent);
        await settleGridPage(tester);
        expect(tester.takeException(), isNull, reason: '$why, at its end');
        expect(find.text("Couldn't load more"), findsOneWidget, reason: why);

        // A failed page 0, then an empty one.
        page = await _pump(tester, preset: preset, source: source());
        page.source.fetches.single.fail(
          const GridFetchFailed(FailureReason.needsCheck),
        );
        await settleGridPage(tester);
        expect(tester.takeException(), isNull, reason: '$why, failed');
        page = await _pump(tester, preset: preset, source: source());
        page.source.fetches.single.answer(const []);
        await settleGridPage(tester);
        expect(tester.takeException(), isNull, reason: '$why, empty');
      }
    },
  );

  // -- Goldens -------------------------------------------------------------------

  // Right to left is Arabic, as the app gets its direction from its locale
  // (1E Ruling 30).
  for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets('golden: grid page, loaded, ${preset.name}, $dir', (
        tester,
      ) async {
        final page = await _pump(
          tester,
          preset: preset,
          locale: locale,
          source: FakeGridSource(
            title: 'Popular movies',
            subtitle: 'Cinemeta',
            filters: _filters,
          ),
        );
        page.source.fetches.single.answer(
          gridItems(preset == FormFactorPreset.phonePortrait ? 8 : 11),
        );
        await settleGridPage(tester);
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(GridPage),
          matchesGoldenFile('goldens/grid_loaded_${preset.name}_$dir.png'),
        );
      }, skip: skipGoldens);
    }

    for (final state in ['loading', 'empty', 'failed', 'unavailable']) {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        testWidgets('golden: grid page, $state, ${preset.name}, $dir', (
          tester,
        ) async {
          final page = await _pump(
            tester,
            preset: preset,
            locale: locale,
            source: state == 'unavailable'
                ? FakeGridSource(captionLines: 1)
                : FakeGridSource(
                    title: 'Popular movies',
                    subtitle: 'Cinemeta',
                    filters: _filters,
                  ),
          );
          final fetch = page.source.fetches.single;
          switch (state) {
            case 'empty':
              fetch.answer(const []);
            case 'failed':
              fetch.fail(const GridFetchFailed(FailureReason.offline));
            case 'unavailable':
              fetch.fail(const GridUnavailable());
          }
          await settleGridPage(tester);
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byType(GridPage),
            matchesGoldenFile('goldens/grid_${state}_${preset.name}_$dir.png'),
          );
        }, skip: skipGoldens);
      }
    }

    testWidgets('golden: grid page, more-failed, desktop, $dir', (
      tester,
    ) async {
      final page = await _pump(
        tester,
        preset: FormFactorPreset.desktop,
        locale: locale,
        source: FakeGridSource(
          title: 'Popular movies',
          subtitle: 'Cinemeta',
          filters: _filters,
        ),
      );
      page.source.fetches.single.answer(gridItems(11), more: true);
      await settleGridPage(tester);
      page.source.fetches.last.fail(
        const GridFetchFailed(FailureReason.timeout),
      );
      await settleGridPage(tester);
      expect(tester.takeException(), isNull);
      final l10n = lookupAppLocalizations(locale ?? const Locale('en'));
      expect(find.text(l10n.gridMoreFailed), findsOneWidget);
      await expectLater(
        find.byType(GridPage),
        matchesGoldenFile('goldens/grid_more-failed_desktop_$dir.png'),
      );
    }, skip: skipGoldens);
  }
}
