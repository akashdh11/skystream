// Plan 3H (Task 3H-6; Rulings 3H-8, 3H-10, 3H-11, 3H-13 and 3H-14; R3-31 to
// R3-35, HOME-17; the pre-flight's I5, M14, M15, M16, M22 and M23): Home's
// synced row on screen, HomeSyncedView over the kit's NfRail.
//
// - Its rail, `home-synced`, "Synced from Trakt", between Continue watching
//   and the provider rails on every form factor: a poster card per item,
//   newest first, with no chevron, no View all and no TV end tile (R3-33), and
//   no generation, so a title added at the front shifts every card.
// - A card (R3-34): its poster, else the kit's placeholder with its title; its
//   bar at the item's progress; its caption, "S2 E5" for an episode, else
//   "62% watched"; heard as its title, its caption and an episode's
//   percentage. A tap opens its TMDB title without auto-play, as View details
//   does (Ruling 3H-8, M22).
// - Its menu (the shared showCardActions), headed by the title and the
//   caption, for every input, offers View details and Remove from Trakt
//   (R3-35). Remove asks first, in the kit's destructive alert with its own
//   Cancel (M23), and a remove that fails says so in a toast through Home's
//   screen, once.
// - Its slot (Ruling 3H-11): a fixed-extent list of one after Continue
//   watching's, NfRail.heightOf high for a poster rail of two caption lines
//   with no end, and the row gap above it; made while Home loads, 0 high and
//   holding nothing, so a list kept across a pick fades in once with the hero
//   and the rails (M15); a reserved slot's skeleton row, which the row fades
//   into in its place, and which goes when its list lands empty; a row with no
//   reservation shows at once.
// - On a TV it is row 1 when Continue watching shows none, the page at its
//   top, and the first provider row takes the browse keyline (Ruling 3H-13,
//   I5). A page pushed over Home and popped builds it 0 times (M14), and the
//   feed's one listener is Home's controller: a page over Home and a tab
//   switch away leave the feed no active listener (Ruling 3H-6).
// - Right to left, Reduce Motion, 2× text, and the goldens.
//
// Home is pumped as the shell hosts it (pumpAppScreen), in the state
// homeScreenOverrides makes (Task 3E-2b), the synced feed and the hint held at
// what a case gives (FixedSyncedProgress, FixedSyncedRowHint; Task 3H-5),
// under an NfArtworkScope whose cache manager never answers
// (SilentCacheManager), so every picture stays loading, and under a toast
// host, as the app's. The cases of the push, the tab and the feed's listener
// run over the real router (pumpRouterApp), which has no artwork scope, so
// their titles carry no poster. Right to left is Arabic (1E Ruling 30). The
// goldens skip off Linux (skipGoldens); the Ubuntu round draws them, and none
// is committed.
//
// Every title, id and address is made up.
import 'dart:async';
import 'dart:io' show Directory, File;

import 'package:analyzer/dart/analysis/utilities.dart' show parseString;
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart' show RecursiveAstVisitor;
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:flutter/rendering.dart'
    show RenderSliverFixedExtentBoxAdaptor, RenderSliverFixedExtentList;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show MaterialApp, MaterialLocalizations;
import 'package:nightfall/nightfall.dart'
    show
        ArtworkKind,
        FocusGroup,
        FormFactor,
        NfArtwork,
        NfArtworkScope,
        NfButton,
        NfButtonStyle,
        NfContext,
        NfDialogSurface,
        NfEmptyState,
        NfHero,
        NfIcons,
        NfMenuRow,
        NfPopoverSurface,
        NfPosterCard,
        NfRail,
        NfRailArt,
        NfRailEndKind,
        NfSheetSurface,
        NfSkeleton,
        NfToastHost,
        NfTvPanelSurface,
        PassThroughArtworkUrlResolver,
        RevealPolicy,
        tvPx;
import 'package:sky_core/sky_core.dart'
    show AppDestination, DeviceFacts, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart' show Bookmark, BookmarkStore;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        MaterialUiFinders,
        expectFocus,
        findStop,
        focusedStopId,
        hold,
        press,
        skipGoldens,
        stopNode;
import 'package:skystream/common/browse/title_seeds.dart' show TitleSeed;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/home/continue_watching.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/tracking/synced_item.dart';
import 'package:skystream/features/browse/browse.dart' show GridPage;
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show
        SyncedDropped,
        SyncedFailed,
        SyncedProgressState,
        SyncedShown,
        SyncedSignedOut,
        SyncedWaiting,
        syncedProgressFeedProvider;
import 'package:skystream/common/widgets/row_list.dart';
import 'package:skystream/features/home/application/home_view_state.dart'
    show ProviderPick;
import 'package:skystream/features/home/home.dart';
import 'package:skystream/features/home/presentation/home_skeleton.dart'
    show HomeSkeletonRow;
import 'package:skystream/features/home/presentation/home_synced.dart'
    show HomeSyncedView;
import 'package:skystream/features/title/title.dart' show TitleScreen;

import '../../common/home/support/home_fakes.dart'
    show FakeHostChecks, alphaBase;
import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';
import '../../support/silent_cache_manager.dart';
import '../../support/title_seed_of.dart' show takeTitleSeed;
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/home_screen_fakes.dart';

/// `Alpha` chosen, and the view listing it, ready.
final _chosen = HomeChosen(alphaBase.id);
const _listed = AsyncData(HomeProviders([alphaBase]));

/// None chosen: Home shows its rows alone (R3-67).
const _none = HomeShowsNothing();

/// Alpha's home as it shows: two sections of six titles, the first the
/// hero's.
final _home = rowsFeed(sections: 2, items: 6);

/// Alpha's home restoring, with no section yet: Home loads.
final _restoring = HomeFeedShown(
  providerId: alphaBase.id,
  name: alphaBase.name,
  provider: alphaBase,
  phase: HomeFeedPhase.restoring,
);

/// Glass Coast, a series paused at S2 E5, 40 % in, its poster known, two
/// episodes paused.
final _glassCoast = syncedItem(
  id: 202,
  kind: TmdbKind.tv,
  title: 'Glass Coast',
  progress: 0.4,
  season: 2,
  episode: 5,
  playbackIds: const [2021, 2020],
  posterUrl: 'https://img.synced.test/poster/202.jpg',
);

/// Harbor Lights, a film 62 % in, its poster known.
final _harborLights = syncedItem(
  id: 101,
  title: 'Harbor Lights',
  progress: 0.62,
  playbackIds: const [1010],
  posterUrl: 'https://img.synced.test/poster/101.jpg',
);

/// Night Ferry, a film a quarter in, with no poster.
final _nightFerry = syncedItem(
  id: 303,
  title: 'Night Ferry',
  progress: 0.25,
  playbackIds: const [3030],
);

/// Low Tide, a series whose newest entry names its season alone, 80 % in,
/// its poster known.
final _lowTide = syncedItem(
  id: 404,
  kind: TmdbKind.tv,
  title: 'Low Tide',
  progress: 0.8,
  season: 3,
  playbackIds: const [4040],
  posterUrl: 'https://img.synced.test/poster/404.jpg',
);

/// Salt Marsh, a series whose newest entry names its episode alone, its
/// season unreadable, half watched, its poster known (Task 3H-6's review,
/// Ruling 3H-36).
final _saltMarsh = syncedItem(
  id: 606,
  kind: TmdbKind.tv,
  title: 'Salt Marsh',
  progress: 0.5,
  episode: 5,
  playbackIds: const [6060],
  posterUrl: 'https://img.synced.test/poster/606.jpg',
);

/// The items most cases and the goldens draw, newest paused first: a series'
/// episode, a film, a film with no poster, and a series with a season alone.
final _golden = [_glassCoast, _harborLights, _nightFerry, _lowTide];

/// The items the router's cases draw: the router has no artwork scope, so
/// none carries a poster (Ruling 3B-33, M3).
final _unposted = [
  syncedItem(
    id: 202,
    kind: TmdbKind.tv,
    title: 'Glass Coast',
    progress: 0.4,
    season: 2,
    episode: 5,
  ),
  _nightFerry,
];

/// The list [items] as the feed shows it, fetched at 10:00 UTC on
/// 2026-11-26.
SyncedShown _listOf(List<SyncedItem> items) =>
    SyncedShown(items: items, fetchedAt: DateTime.utc(2026, 11, 26, 10));

/// The bookmarks, faked, which the hero reads over rows: none made from any
/// address, given as it is listened to, in fake time.
final class _Bookmarks extends Fake implements BookmarkStore {
  @override
  Stream<Bookmark?> watchMadeFrom(String address) {
    late final StreamController<Bookmark?> out;
    out = StreamController<Bookmark?>(onListen: () => out.add(null));
    return out.stream;
  }
}

/// Home as a case pumped it, with its fakes.
final class _Home {
  _Home(this.tester, this.navigator);

  final WidgetTester tester;
  final FakeNavigator navigator;

  ProviderContainer get _container => ProviderScope.containerOf(
    tester.element(find.byType(NfToastHost)),
    listen: false,
  );

  /// The synced feed, held at what the case gives. Read while Home shows,
  /// whose controller listens to it, so the read resumes nothing.
  FixedSyncedProgress get synced =>
      _container.read(syncedProgressFeedProvider.notifier)
          as FixedSyncedProgress;

  /// Home's feed, held at what the case gives.
  FixedHomeFeed get feed =>
      _container.read(homeFeedProvider.notifier) as FixedHomeFeed;
}

/// Pumps Home as the shell hosts it, laid out like [preset], in [locale],
/// under Reduce Motion when [reduceMotion], on a device of [facts]: the
/// synced feed at [synced], the four golden items listed unless given, and
/// the hint at [expected]; Continue watching holding [rows], none unless
/// given; with [choice] and [feed] as given, or Alpha chosen and its home
/// shown when neither is. Its art is fetched through a cache that never
/// answers, under a toast host, and under the shell's chrome [insets] when
/// given; then the controller's state lands.
Future<_Home> _pump(
  WidgetTester tester, {
  SyncedProgressState? synced,
  bool expected = false,
  List<ContinueWatchingItem> rows = const [],
  HomeChoiceState? choice,
  HomeFeedState? feed,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
  DeviceFacts facts = homePhoneFacts,
  EdgeInsetsDirectional? insets,
}) async {
  final navigator = FakeNavigator();
  Widget screen = NfArtworkScope(
    resolver: const PassThroughArtworkUrlResolver(),
    cacheManager: SilentCacheManager(),
    child: const NfToastHost(
      suppressed: AlwaysStoppedAnimation<bool>(false),
      child: HomeScreen(openPicker: _dismissed),
    ),
  );
  // The shell's chrome round Home's page, as the shell keeps it (Task 3F-13c).
  if (insets != null) screen = ShellInsets(insets: insets, child: screen);
  await pumpAppScreen(
    tester,
    screen,
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ...homeScreenOverrides(
        choice: choice ?? _chosen,
        view: _listed,
        feed: feed ?? (choice == null ? _home : null),
        continueWatching: rows,
        navigator: navigator,
        bookmarks: _Bookmarks(),
        facts: facts,
        synced: synced ?? _listOf(_golden),
        syncedExpected: expected,
      ),
      hostChecksProvider.overrideWithValue(FakeHostChecks()),
    ],
  );
  await _land(tester);
  return _Home(tester, navigator);
}

/// Pumps the app on its real router, laid out like [preset], under Reduce
/// Motion when [reduceMotion], Home in the state [choice], [feed] and
/// [synced] make, the hint at [expected], with no Continue watching row, the
/// app's own navigator, and its home's titles and the synced items carrying
/// no art; then lets the controller's state land.
Future<RouterHarness> _pumpRouted(
  WidgetTester tester, {
  required HomeChoiceState choice,
  HomeFeedState? feed,
  required SyncedProgressState synced,
  bool expected = false,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  bool reduceMotion = false,
}) async {
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    reduceMotion: reduceMotion,
    overrides: [
      for (final override in homeScreenOverrides(
        choice: choice,
        view: _listed,
        feed: feed,
        continueWatching: const [],
        synced: synced,
        syncedExpected: expected,
      ))
        // The harness gives the app's own navigator.
        if (override.origin != appNavigatorProvider) override,
      hostChecksProvider.overrideWithValue(FakeHostChecks()),
    ],
  );
  await _land(tester);
  return app;
}

/// A picker opener whose picker the person dismisses.
Future<ProviderPick?> _dismissed(
  BuildContext context, {
  required HomeChoiceState choice,
}) async => null;

/// Lets the controller's state land after a change, a microtask on, and
/// draws the frame it lands in.
Future<void> _land(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// The synced row's rail on Home: built, on screen or in the page's cache,
/// unless [onstage], on screen alone.
Finder _rail({bool onstage = false}) => find.byWidgetPredicate(
  (widget) => widget is NfRail && widget.id == 'home-synced',
  description: 'rail home-synced',
  skipOffstage: onstage,
);

/// Continue watching's rail on Home, built.
final Finder _continueRail = find.byWidgetPredicate(
  (widget) => widget is NfRail && widget.id == 'home-continue',
  description: 'rail home-continue',
  skipOffstage: false,
);

/// The provider rail at [index] on Home, built.
Finder _providerRail(int index) => find.byWidgetPredicate(
  (widget) => widget is NfRail && widget.id == 'home-row.$index',
  description: 'rail home-row.$index',
  skipOffstage: false,
);

/// The synced row's card [i], built.
Finder _card(int i) => find.byWidgetPredicate(
  (widget) => widget is NfPosterCard && widget.stopId == 'home-synced.$i',
  description: 'card home-synced.$i',
  skipOffstage: false,
);

/// How far what [finder] finds starts from the start edge of Home's window:
/// from its left in left-to-right, and from its right in right-to-left.
double _fromStart(WidgetTester tester, Finder finder) {
  final home = tester.element(find.byType(HomeScreen));
  final rect = tester.getRect(finder);
  return Directionality.of(home) == TextDirection.ltr
      ? rect.left
      : MediaQuery.sizeOf(home).width - rect.right;
}

/// The synced row's card [i] as built.
NfPosterCard _cardOf(WidgetTester tester, int i) =>
    tester.widget<NfPosterCard>(_card(i));

/// The cards the synced row's rail has built, in their order.
List<NfPosterCard> _cards(WidgetTester tester) =>
    tester
        .widgetList<NfPosterCard>(
          find.descendant(
            of: _rail(),
            matching: find.byType(NfPosterCard, skipOffstage: false),
            skipOffstage: false,
          ),
        )
        .toList()
      ..sort((a, b) => a.order!.compareTo(b.order!));

/// The titles of the cards the synced row's rail has built, in their order.
List<String> _titles(WidgetTester tester) => [
  for (final card in _cards(tester)) card.title,
];

/// [finder] inside the synced row's card [i].
Finder _inCard(int i, Finder finder) =>
    find.descendant(of: _card(i), matching: finder);

/// Any card's ⋯ on Home, while it shows.
final Finder _anyMore = find.byIcon(NfIcons.more);

/// The ⋯ of the synced row's card [i], while it shows.
Finder _more(int i) => _inCard(i, _anyMore);

/// The labels of the open menu's rows, in order.
List<String> _menuRows(WidgetTester tester) => [
  for (final row in tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)))
    row.label,
];

/// The row of the open menu that says [label]: what takes its tap.
Finder _menuRow(String label) => find.widgetWithText(NfMenuRow, label);

/// The button of the open alert whose stop is [stopId]: `confirm.cancel` or
/// `confirm.ok`.
Finder _alertButton(String stopId) => find.byWidgetPredicate(
  (widget) => widget is NfButton && widget.stopId == stopId,
  description: 'the alert button $stopId',
);

/// The texts [surface] holds, in the tree's order.
List<String> _textsIn(WidgetTester tester, Finder surface) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(of: surface, matching: find.byType(Text)),
  ))
    ?text.data,
];

/// The focus group [id] on Home, built.
FocusGroup _group(WidgetTester tester, String id) => tester.widget<FocusGroup>(
  find.byWidgetPredicate(
    (widget) => widget is FocusGroup && widget.id == id,
    description: 'group $id',
    skipOffstage: false,
  ),
);

/// Home's page: its vertical scrollable.
Finder get _page => find
    .descendant(
      of: find.byKey(const PageStorageKey<String>('home')),
      matching: find.byType(Scrollable),
    )
    .first;

/// How far Home's page has scrolled.
double _scrolled(WidgetTester tester) =>
    tester.state<ScrollableState>(_page).position.pixels;

/// The page's list of fixed extents keyed by the screen's GlobalKey named
/// [label]: the synced slot's, `home.synced`, or the provider rails',
/// `home.rails`. A labelled GlobalKey says its label in its text.
Finder _keyedList(String label) => find.byWidgetPredicate(
  (widget) =>
      (widget is SliverFixedExtentList || widget is SliverRowList) &&
      '${widget.key}'.endsWith(' $label]'),
  description: 'the list $label',
  skipOffstage: false,
);

/// The synced row's slot: its list of one.
final Finder _slot = _keyedList('home.synced');

/// The synced slot's list as the page lays it out.
RenderSliverFixedExtentList _slotList(WidgetTester tester) =>
    tester.renderObject<RenderSliverFixedExtentList>(_slot);

/// Where the provider rails' list starts on the page, in dp.
double _railsStart(WidgetTester tester) => tester
    .renderObject<RenderSliverRowList>(_keyedList('home.rails'))
    .constraints
    .precedingScrollExtent;

/// The reserved slot's skeleton row: with Home's rows shown, the rails' list
/// has no skeleton row, so row 0's key is the slot's.
final Finder _skeletonRow = find.byKey(
  const ValueKey<String>('home.skeleton.row.0'),
  skipOffstage: false,
);

/// The synced row's height on Home's layout: NfRail.heightOf for a poster
/// rail of two caption lines with no end, and the row gap above it, which is
/// its own (plan 3I, decision 17).
double _rowHeight(WidgetTester tester) {
  final context = tester.element(find.byType(HomeScreen));
  return NfRail.heightOf(
    context,
    art: NfRailArt.poster,
    captionLines: 2,
    end: NfRailEndKind.none,
    gap: context.nf.spacing.rowGap,
  );
}

/// How much of [finder] shows through every fade above it, on Home: on
/// screen, or in the page's cache, where a rail the row pushed down may lie.
double _shown(WidgetTester tester, Finder finder) {
  var shown = 1.0;
  for (final fade in tester.widgetList<FadeTransition>(
    find.ancestor(
      of: finder,
      matching: find.byType(FadeTransition, skipOffstage: false),
    ),
  )) {
    shown *= fade.opacity.value;
  }
  return shown;
}

/// Grows the test's surface, keeping its width, until the page's first
/// provider rail, else the synced slot, shows whole, with the room of a
/// gap under it; the test's end puts the preset's back.
Future<void> _tall(WidgetTester tester) async {
  final view = tester.view;
  final ratio = view.devicePixelRatio;
  addTearDown(view.resetPhysicalSize);
  // Twice at most: a window grown may grow what its layout reads of it.
  for (var i = 0; i < 3; i++) {
    final size = view.physicalSize / ratio;
    final rails = _keyedList('home.rails');
    final list = tester.renderObject<RenderSliverFixedExtentBoxAdaptor>(
      rails.evaluate().isNotEmpty ? rails : _slot,
    );
    final foot =
        list.constraints.precedingScrollExtent +
        (list is RenderSliverRowList ? list.topOf(1) : list.itemExtent!) +
        tester.element(find.byType(HomeScreen)).nf.spacing.s24;
    if (foot <= size.height) break;
    view.physicalSize = Size(size.width, foot) * ratio;
    await tester.pumpAndSettle();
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
  await tester.pumpAndSettle();
}

/// Presses Shift+F10, and lets the menu it opens open.
Future<void> _shiftF10(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.f10);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.pumpAndSettle();
}

/// Opens the menu of the synced row's card [i] with a long press, and picks
/// [action] in it; then lets what it opens open.
Future<void> _pick(WidgetTester tester, int i, String action) async {
  await tester.longPress(_card(i));
  await tester.pumpAndSettle();
  await tester.tap(_menuRow(action));
  await tester.pumpAndSettle();
}

/// The `confirmNf` calls the synced row's file makes, read from its syntax
/// tree.
List<MethodInvocation> _confirmCalls() {
  final unit = parseString(
    content: File('lib/features/home/presentation/home_synced.dart')
        .readAsStringSync(),
  ).unit;
  final calls = <MethodInvocation>[];
  unit.accept(_Calls(calls));
  return [
    for (final call in calls)
      if (call.methodName.name == 'confirmNf') call,
  ];
}

/// Gathers every method call it visits, into [found].
final class _Calls extends RecursiveAstVisitor<void> {
  _Calls(this.found);

  final List<MethodInvocation> found;

  @override
  void visitMethodInvocation(MethodInvocation node) {
    found.add(node);
    super.visitMethodInvocation(node);
  }
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('the row sits between Continue watching and the provider '
      'rails, titled Synced from Trakt, a card per item, with no chevron, '
      'View all or end tile on any form factor', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final why = preset.name;
      await _pump(tester, rows: [continueItem(at: 2)], preset: preset);
      await _tall(tester);
      final rail = tester.widget<NfRail>(_rail());
      expect(
        [
          rail.title,
          rail.art,
          rail.itemCount,
          rail.maxItems,
          rail.captionLines,
          rail.end,
          rail.generation,
        ],
        ['Synced from Trakt', NfRailArt.poster, 4, 20, 2, null, null],
        reason: why,
      );
      // Between Continue watching and the first provider rail.
      final drawn = tester.getRect(_rail());
      expect(
        drawn.top,
        greaterThanOrEqualTo(tester.getRect(_continueRail).bottom),
        reason: why,
      );
      expect(
        tester.getRect(_providerRail(0)).top,
        greaterThanOrEqualTo(drawn.bottom),
        reason: why,
      );
      // A card per item, newest first.
      final cards = _cards(tester);
      expect(cards, isNotEmpty, reason: why);
      for (final card in cards) {
        final i = card.order!;
        expect(
          [card.title, card.stopId],
          [_golden[i].title, 'home-synced.$i'],
          reason: '$why card $i',
        );
      }
      // No chevron, no View all and no TV end tile (R3-33).
      expect(
        find.descendant(
          of: _rail(),
          matching: find.byIcon(NfIcons.chevronForward, skipOffstage: false),
        ),
        findsNothing,
        reason: why,
      );
      expect(
        find.descendant(
          of: _rail(),
          matching: find.byKey(
            const ValueKey<String>('nf.endTile'),
            skipOffstage: false,
          ),
        ),
        findsNothing,
        reason: why,
      );
      expect(
        find.descendant(
          of: _rail(),
          matching: find.byKey(
            const ValueKey<String>('nf.viewAll'),
            skipOffstage: false,
          ),
        ),
        findsNothing,
        reason: why,
      );
      for (final stop in [
        'home-synced.viewAll',
        'home-synced.action',
        'home-synced.end',
      ]) {
        expect(
          findStop(stop, skipOffstage: false),
          findsNothing,
          reason: '$why $stop',
        );
      }
      expect(tester.takeException(), isNull, reason: why);
    }

    // In Hindi and Kannada, the row's title in their words, "Trakt" in
    // Latin letters (Ruling 3H-14).
    for (final (locale, title) in const [
      (Locale('hi'), 'Trakt से सिंक किया गया'),
      (Locale('kn'), 'Trakt ನಿಂದ ಸಿಂಕ್ ಮಾಡಲಾಗಿದೆ'),
    ]) {
      await _pump(tester, choice: _none, locale: locale);
      expect(tester.widget<NfRail>(_rail()).title, title, reason: '$locale');
    }
  });

  testWidgets("a card shows its poster, its bar at the item's progress, S2 E5 "
      'for an episode, else 62% watched, and is heard as its title, its '
      "caption and an episode's percentage", (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await _pump(
        tester,
        synced: _listOf([_glassCoast, _harborLights, _lowTide, _saltMarsh]),
        choice: _none,
        preset: FormFactorPreset.desktop,
      );
      for (final (i, item, caption, label) in [
        (0, _glassCoast, 'S2 E5', 'Glass Coast, S2 E5, 40% watched'),
        (1, _harborLights, '62% watched', 'Harbor Lights, 62% watched'),
        // A season with no episode reads as a film does, and so does an
        // episode with no season.
        (2, _lowTide, '80% watched', 'Low Tide, 80% watched'),
        (3, _saltMarsh, '50% watched', 'Salt Marsh, 50% watched'),
      ]) {
        final why = 'card $i';
        final card = _cardOf(tester, i);
        final art = card.artwork as NfArtwork;
        expect(
          [art.url, art.kind, art.fallbackTitle],
          [item.posterUrl, ArtworkKind.poster, item.title],
          reason: why,
        );
        expect(
          [
            card.title,
            card.subtitle,
            card.progress,
            card.semanticLabel,
            card.moreLabel,
            card.order,
          ],
          [item.title, caption, item.progress, label, 'More options', i],
          reason: why,
        );
        // No badge: the row's title names the tracker (R3-34).
        expect(card.badges, isEmpty, reason: why);
        // Its bar, drawn at the item's progress.
        final track = tester.getRect(
          _inCard(i, find.byKey(const ValueKey<String>('nf.bar'))),
        );
        final fill = tester.getRect(
          _inCard(i, find.byKey(const ValueKey<String>('nf.barFill'))),
        );
        expect(
          fill.width,
          moreOrLessEquals(track.width * item.progress, epsilon: 0.5),
          reason: why,
        );
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: why);
      }
    } finally {
      semantics.dispose();
    }

    // In Hindi and Kannada, the caption in their words.
    for (final (locale, percent) in const [
      (Locale('hi'), '62% देखा गया'),
      (Locale('kn'), '62% ನೋಡಲಾಗಿದೆ'),
    ]) {
      await _pump(
        tester,
        synced: _listOf([_glassCoast, _harborLights]),
        choice: _none,
        locale: locale,
      );
      expect(_cardOf(tester, 0).subtitle, 'S2 E5', reason: '$locale');
      expect(_cardOf(tester, 1).subtitle, percent, reason: '$locale');
      expect(
        _cardOf(tester, 1).semanticLabel,
        'Harbor Lights, $percent',
        reason: '$locale',
      );
    }
  });

  testWidgets("a card with no poster shows the kit's placeholder with its "
      'title', (tester) async {
    await _pump(
      tester,
      synced: _listOf([_nightFerry, _harborLights]),
      choice: _none,
    );
    final art = _cardOf(tester, 0).artwork as NfArtwork;
    expect(
      [art.url, art.kind, art.fallbackTitle],
      [null, ArtworkKind.poster, 'Night Ferry'],
    );
    // The kit's placeholder for no address: its title, in capitals, and no
    // picture asked for.
    expect(_inCard(0, find.text('NIGHT FERRY')), findsOneWidget);
    expect(_inCard(0, find.byType(Image)), findsNothing);
    // A card with a poster draws no title over its art while it loads.
    expect(_inCard(1, find.text('HARBOR LIGHTS')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap opens its TmdbTitle without auto-play, a film\'s and a '
      "series' alike, and so does View details", (tester) async {
    final items = [_glassCoast, _harborLights];
    final home = await _pump(tester, synced: _listOf(items), choice: _none);
    await tester.tap(_card(0));
    await tester.pump();
    await tester.tap(_card(1));
    await tester.pump();
    expect(home.navigator.targets, [_glassCoast.target, _harborLights.target]);
    expect(home.navigator.targets, everyElement(isA<TmdbTitle>()));
    expect(home.navigator.autoPlays, [false, false]);
    // The last one's card is there for its page, with Trakt's episode.
    expect(takeTitleSeed(tester, HomeScreen, _glassCoast.target), isNull);
    expect(
      takeTitleSeed(tester, HomeScreen, _harborLights.target),
      TitleSeed.ofSynced(_harborLights),
    );
    // View details opens it the same way.
    await _pick(tester, 1, 'View details');
    expect(
      takeTitleSeed(tester, HomeScreen, _harborLights.target),
      TitleSeed.ofSynced(_harborLights),
    );
    expect(home.navigator.targets, [
      _glassCoast.target,
      _harborLights.target,
      _harborLights.target,
    ]);
    expect(home.navigator.autoPlays, [false, false, false]);

    // On a TV, OK on the film's card.
    final tv = await _pump(
      tester,
      synced: _listOf(items),
      choice: _none,
      preset: FormFactorPreset.tv,
    );
    expectFocus('home-synced.0');
    await press(tester, 'R O');
    expect(tv.navigator.targets, [_harborLights.target]);
    expect(tv.navigator.autoPlays, [false]);
  });

  testWidgets('its menu, headed by its title and caption, opens on a long '
      'press, a right click at the pointer, Shift+F10, the Menu key, OK held '
      'on a TV and the ⋯, which a phone always shows and a TV never', (
    tester,
  ) async {
    final items = [_glassCoast, _harborLights, _nightFerry];
    const rows = ['View details', 'Remove from Trakt'];
    // Touch: a tap on the ⋯ beside the title, which is always there, and a long
    // press open the sheet, headed by the title and the caption, then its two
    // rows, and nothing else.
    final phone = await _pump(tester, synced: _listOf(items), choice: _none);
    expect(FormFactor.of(tester.element(_card(0))).hasPointer, isFalse);
    expect(
      tester.getRect(_more(0)).top,
      greaterThan(
        tester
            .getRect(_inCard(0, find.byKey(const ValueKey<String>('nf.art'))))
            .bottom,
      ),
      reason: 'beside the title, not on the poster',
    );
    for (final open in [
      () => tester.tap(_more(0)),
      () => tester.longPress(_card(0)),
    ]) {
      await open();
      await tester.pumpAndSettle();
      final sheet = find.byType(NfSheetSurface);
      expect(sheet, findsOneWidget);
      expect(_textsIn(tester, sheet), [
        'Glass Coast',
        'S2 E5 · 40% watched',
        ...rows,
      ]);
      expect(_menuRows(tester), rows);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    expect(phone.navigator.targets, isEmpty, reason: 'neither opens the title');

    // A desktop: the ⋯ a pointer over a card shows, More options, opens the
    // popover, headed by the title and the caption.
    await _pump(
      tester,
      synced: _listOf(items),
      choice: _none,
      preset: FormFactorPreset.desktop,
    );
    final popover = find.byType(NfPopoverSurface);
    void expectHeader(String title, String caption) {
      expect(popover, findsOneWidget, reason: title);
      for (final text in [title, caption]) {
        expect(
          find.descendant(of: popover, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(_menuRows(tester), rows, reason: title);
    }

    expect(_cardOf(tester, 1).moreLabel, 'More options');
    expect(_more(1), findsNothing, reason: 'at rest');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(_card(1)));
    await tester.pump();
    expect(_more(1), findsOneWidget, reason: 'a pointer over the card');
    expect(_inCard(1, find.byMaterialTooltip('More options')), findsOneWidget);
    await mouse.moveTo(tester.getCenter(_more(1)));
    await tester.pump();
    await mouse.down(tester.getCenter(_more(1)));
    await mouse.up();
    await tester.pumpAndSettle();
    expectHeader('Harbor Lights', '62% watched');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await mouse.removePointer();
    await tester.pump();
    // A right click, at the pointer.
    final at = tester.getCenter(_card(2));
    await _rightClick(tester, at);
    expect(tester.getTopLeft(popover), at);
    expectHeader('Night Ferry', '25% watched');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    // Shift+F10 and the Menu key, with keyboard focus on a card: under it,
    // focus on its first row; Esc brings focus back to the card.
    stopNode('home-synced.0')!.requestFocus();
    await tester.pump();
    final card = tester.getRect(_card(0));
    await _shiftF10(tester);
    expectHeader('Glass Coast', 'S2 E5 · 40% watched');
    expect(tester.getRect(popover).top, greaterThanOrEqualTo(card.top));
    expect(focusedStopId(), 'menu.0');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expectFocus('home-synced.0');
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    expectHeader('Glass Coast', 'S2 E5 · 40% watched');
    expect(focusedStopId(), 'menu.0');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    // A TV: OK held opens the side panel, titled, and opens no title as it
    // comes up; the Menu key opens it too. No ⋯, not for an air mouse.
    final tv = await _pump(
      tester,
      synced: _listOf(items),
      choice: _none,
      preset: FormFactorPreset.tv,
    );
    expectFocus('home-synced.0');
    final air = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await air.addPointer(location: tester.getCenter(_card(1)));
    await tester.pump();
    expect(FormFactor.of(tester.element(_card(1))).hasPointer, isTrue);
    expect(_anyMore, findsNothing, reason: 'a TV shows no ⋯');
    await air.removePointer();
    await tester.pump();
    await hold(
      tester,
      'O',
      repeats: 1,
      initialDelay: const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();
    final panel = find.byType(NfTvPanelSurface);
    expect(panel, findsOneWidget);
    expect(
      find.descendant(of: panel, matching: find.text('Glass Coast')),
      findsOneWidget,
    );
    expect(_menuRows(tester), rows);
    expect(focusedStopId(), 'menu.0');
    expect(tv.navigator.targets, isEmpty, reason: 'the hold opened no title');
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    expectFocus('home-synced.0');
    await press(tester, 'M');
    await tester.pumpAndSettle();
    expect(panel, findsOneWidget);
    expect(_menuRows(tester), rows);
  });

  testWidgets("Remove from Trakt asks 'Remove <title> from Trakt?', Cancel "
      'focused and Remove in danger; confirmed, it asks removeSynced; Cancel, '
      'Esc and Back remove nothing', (tester) async {
    const body =
        'This removes its progress from your Trakt account, on every device '
        'that syncs with it. Your history on this device stays.';
    final items = [_glassCoast, _harborLights];
    final home = await _pump(tester, synced: _listOf(items), choice: _none);
    final feed = home.synced;
    await _pick(tester, 1, 'Remove from Trakt');
    // Asked first: nothing sent yet.
    expect(feed.removeCalls, isEmpty);
    expect(find.byType(NfDialogSurface), findsOneWidget);
    expect(find.text('Remove Harbor Lights from Trakt?'), findsOneWidget);
    expect(find.text(body), findsOneWidget);
    expect(focusedStopId(), 'confirm.cancel');
    final confirm = tester.widget<NfButton>(_alertButton('confirm.ok'));
    expect(
      [confirm.label, confirm.danger, confirm.style],
      ['Remove', true, NfButtonStyle.text],
    );
    // The kit's own Cancel (M23).
    expect(
      tester.widget<NfButton>(_alertButton('confirm.cancel')).label,
      MaterialLocalizations.of(tester.element(find.byType(HomeScreen)))
          .cancelButtonLabel,
    );
    // Cancel removes nothing.
    await tester.tap(_alertButton('confirm.cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Remove Harbor Lights from Trakt?'), findsNothing);
    expect(feed.removeCalls, isEmpty);
    // Nor does Back.
    await _pick(tester, 1, 'Remove from Trakt');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Remove Harbor Lights from Trakt?'), findsNothing);
    expect(feed.removeCalls, isEmpty);
    // Remove asks removeSynced, once, for the card's item; Trakt removes
    // it, and the title leaves the row.
    await _pick(tester, 1, 'Remove from Trakt');
    await tester.tap(_alertButton('confirm.ok'));
    await tester.pumpAndSettle();
    expect(feed.removeCalls, [_harborLights]);
    expect(_titles(tester), ['Glass Coast']);
    expect(home.navigator.targets, isEmpty);
    expect(find.text("Couldn't remove from Trakt"), findsNothing);

    // A desktop: Delete picks Remove from Trakt, wherever focus is in the
    // menu, which asks first too; Esc and Enter on Cancel remove nothing.
    final desk = await _pump(
      tester,
      synced: _listOf(items),
      choice: _none,
      preset: FormFactorPreset.desktop,
    );
    await _rightClick(tester, tester.getCenter(_card(0)));
    expect(find.text('Del'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(find.byType(NfPopoverSurface), findsNothing);
    expect(find.text('Remove Glass Coast from Trakt?'), findsOneWidget);
    expect(desk.synced.removeCalls, isEmpty);
    expect(focusedStopId(), 'confirm.cancel');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Remove Glass Coast from Trakt?'), findsNothing);
    expect(desk.synced.removeCalls, isEmpty);
    await _rightClick(tester, tester.getCenter(_card(0)));
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Remove Glass Coast from Trakt?'), findsNothing);
    expect(desk.synced.removeCalls, isEmpty);

    // In Hindi and Kannada, in their words: the menu's action, the title,
    // the body and Remove, one key for one string (Ruling 2J-13).
    for (final (locale, action, title, words, remove) in const [
      (
        Locale('hi'),
        'Trakt से हटाएं',
        'Harbor Lights को Trakt से हटाएं?',
        'इससे आपके Trakt खाते से इसकी प्रगति हट जाएगी, उससे सिंक होने वाले हर '
            'डिवाइस पर। इस डिवाइस पर आपका इतिहास बना रहेगा।',
        'हटाएं',
      ),
      (
        Locale('kn'),
        'Trakt ನಿಂದ ತೆಗೆದುಹಾಕಿ',
        'Harbor Lights ಅನ್ನು Trakt ನಿಂದ ತೆಗೆದುಹಾಕುವುದೇ?',
        'ಇದು ನಿಮ್ಮ Trakt ಖಾತೆಯಿಂದ ಇದರ ಪ್ರಗತಿಯನ್ನು ತೆಗೆದುಹಾಕುತ್ತದೆ, ಅದರೊಂದಿಗೆ '
            'ಸಿಂಕ್ ಆಗುವ ಪ್ರತಿ ಸಾಧನದಲ್ಲೂ. ಈ ಸಾಧನದಲ್ಲಿನ ನಿಮ್ಮ ಇತಿಹಾಸ '
            'ಉಳಿಯುತ್ತದೆ.',
        'ತೆಗೆದುಹಾಕಿ',
      ),
    ]) {
      final why = '$locale';
      await _pump(
        tester,
        synced: _listOf(items),
        choice: _none,
        locale: locale,
      );
      await _pick(tester, 1, action);
      expect(find.text(title), findsOneWidget, reason: why);
      expect(find.text(words), findsOneWidget, reason: why);
      expect(
        tester.widget<NfButton>(_alertButton('confirm.ok')).label,
        remove,
        reason: why,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });

  test('the confirm passes no cancelLabel, so the kit\'s own Cancel stands '
      '(M23)', () {
    final calls = _confirmCalls();
    expect(calls, hasLength(1));
    expect(
      [
        for (final argument in calls.single.argumentList.arguments)
          if (argument is NamedArgument) argument.name.lexeme,
      ],
      ['title', 'body', 'confirmLabel', 'danger'],
    );
  });

  testWidgets("a remove that answers false says Couldn't remove from Trakt in "
      "a toast, once, through Home's screen", (tester) async {
    const failed = "Couldn't remove from Trakt";
    final items = [_glassCoast, _harborLights];
    var home = await _pump(tester, synced: _listOf(items), choice: _none);
    var feed = home.synced..removeAnswers.add(false);
    Future<void> remove(int card) async {
      await _pick(tester, card, 'Remove from Trakt');
      await tester.tap(_alertButton('confirm.ok'));
      await tester.pumpAndSettle();
    }

    await remove(0);
    expect(feed.removeCalls, [_glassCoast]);
    expect(find.text(failed), findsOneWidget);
    // The kit's error toast: its alert glyph.
    expect(find.byIcon(NfIcons.alert), findsOneWidget);
    // Trakt kept the title: its card stays.
    expect(_titles(tester), ['Glass Coast', 'Harbor Lights']);
    // It goes after its time, and no second toast follows it.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsNothing, reason: 'once');

    // Through Home's screen: a remove held open while the row goes, its
    // list emptied, still says so as it fails.
    final held = Completer<bool>();
    feed.removeAnswers.add(held.future);
    await remove(1);
    expect(feed.removeCalls, [_glassCoast, _harborLights]);
    feed.give(_listOf(const []));
    await _land(tester);
    expect(_rail(), findsNothing, reason: 'the row went');
    held.complete(false);
    await tester.pumpAndSettle();
    expect(find.text(failed), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsNothing);

    // One that worked says so too (plan 3I, decision 21), once, and through
    // Home's screen when its row went meanwhile.
    const done = 'Removed Glass Coast from Trakt';
    home = await _pump(tester, synced: _listOf(items), choice: _none);
    feed = home.synced;
    final works = Completer<bool>();
    feed.removeAnswers.add(works.future);
    await remove(0);
    expect(feed.removeCalls, [_glassCoast]);
    expect(find.text(done), findsNothing, reason: 'not done yet');
    works.complete(true);
    await tester.pumpAndSettle();
    expect(find.text(failed), findsNothing);
    expect(find.text(done), findsOneWidget);
    expect(find.byIcon(NfIcons.check), findsOneWidget);
    expect(_titles(tester), ['Harbor Lights']);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 10));
    expect(find.text(done), findsNothing, reason: 'once');

    // In Hindi and Kannada, the toast in their words (Ruling 3H-14).
    for (final (locale, action, words, worked) in const [
      (
        Locale('hi'),
        'Trakt से हटाएं',
        'Trakt से नहीं हटाया जा सका',
        'Trakt से Harbor Lights हटा दिया गया',
      ),
      (
        Locale('kn'),
        'Trakt ನಿಂದ ತೆಗೆದುಹಾಕಿ',
        'Trakt ನಿಂದ ತೆಗೆದುಹಾಕಲಾಗಲಿಲ್ಲ',
        'Trakt ನಿಂದ Harbor Lights ಅನ್ನು ತೆಗೆದುಹಾಕಲಾಗಿದೆ',
      ),
    ]) {
      home = await _pump(
        tester,
        synced: _listOf(items),
        choice: _none,
        locale: locale,
      );
      home.synced.removeAnswers.add(false);
      await _pick(tester, 0, action);
      await tester.tap(_alertButton('confirm.ok'));
      await tester.pumpAndSettle();
      expect(find.text(words), findsOneWidget, reason: '$locale');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await _pick(tester, 1, action);
      await tester.tap(_alertButton('confirm.ok'));
      await tester.pumpAndSettle();
      expect(find.text(worked), findsOneWidget, reason: '$locale');
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    }

    // Over the real router, whose toast host lives on at the app's root:
    // a tab switch takes Home away before the answer, and nothing is said on
    // the tab that shows (Task 3H-6's review, Ruling 3H-36).
    final app = await _pumpRouted(
      tester,
      choice: _none,
      synced: _listOf(_unposted),
    );
    final routed = app.container.read(
      syncedProgressFeedProvider.notifier,
    ) as FixedSyncedProgress;
    final away = Completer<bool>();
    routed.removeAnswers.add(away.future);
    await remove(0);
    expect(routed.removeCalls, [_unposted[0]]);
    app.container.read(appNavigatorProvider).goTab(AppDestination.search);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsNothing, reason: 'Home went');
    away.complete(false);
    await tester.pumpAndSettle();
    expect(find.text(failed), findsNothing, reason: 'nothing on Search');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsNothing);
    expect(tester.takeException(), isNull);

    // Home gone before the answer: nothing is said, and nothing throws.
    home = await _pump(tester, synced: _listOf(items), choice: _none);
    final late = Completer<bool>();
    home.synced.removeAnswers.add(late.future);
    await remove(0);
    await tester.pumpWidget(const SizedBox());
    late.complete(false);
    await tester.pumpAndSettle();
    expect(find.text(failed), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets("a reserved slot shows the skeleton row at the row's extent, "
      'and the row fades in once in its place: nothing below it moves', (
    tester,
  ) async {
    final home = await _pump(
      tester,
      synced: const SyncedWaiting(),
      expected: true,
      preset: FormFactorPreset.desktop,
    );
    await _tall(tester);
    final height = _rowHeight(tester);
    // The slot: the skeleton row, as high as the row with the gap above it, and
    // no rail yet.
    expect(_rail(), findsNothing);
    expect(_slotList(tester).itemExtent, height);
    final skeleton = tester.getRect(_skeletonRow);
    expect(skeleton.height, height);
    expect(
      find.descendant(of: _slot, matching: _skeletonRow),
      findsOneWidget,
      reason: "the slot's own",
    );
    // The row's own skeleton, not a provider rail's in the row's slot: under
    // each card's box a bar for its title and one for its caption, as the
    // row's cards draw two lines, and its boxes where the row's posters land.
    NfSkeleton skeletonOf(Widget w) => w as NfSkeleton;
    final shapes = find.descendant(
      of: _skeletonRow,
      matching: find.byType(NfSkeleton, skipOffstage: false),
    );
    final boxes = shapes.evaluate().where(
      (e) => skeletonOf(e.widget).height != null,
    );
    final bars = shapes.evaluate().where(
      (e) => skeletonOf(e.widget).height == null,
    );
    expect(boxes, isNotEmpty);
    expect(
      bars.length,
      1 + 2 * boxes.length,
      reason: "the row title's bar, then two under each card's box",
    );
    final firstBox = tester.getRect(
      find.byElementPredicate(
        (e) => e == boxes.first,
        description: "the skeleton's first box",
        skipOffstage: false,
      ),
    );
    final below = tester.getRect(_providerRail(0)).top;
    final start = _railsStart(tester);
    // The list lands: the row fades in, in the skeleton's place.
    home.synced.give(_listOf([_glassCoast, _harborLights]));
    await _land(tester);
    expect(_rail(), findsOneWidget);
    expect(_skeletonRow, findsNothing);
    expect(_shown(tester, _rail()), lessThan(1.0), reason: 'fading in');
    expect(tester.getRect(_rail()).top, skeleton.top);
    expect(tester.getRect(_rail()).height, height);
    expect(
      tester.getRect(
        find.descendant(of: _rail(), matching: find.byType(NfArtwork)).first,
      ),
      firstBox,
      reason: "the row's first poster where the skeleton's first box was",
    );
    expect(tester.getRect(_providerRail(0)).top, below, reason: 'unmoved');
    expect(_railsStart(tester), start);
    await tester.pump(const Duration(milliseconds: 160));
    expect(_shown(tester, _rail()), 1.0);
    await tester.pumpAndSettle();
    expect(tester.getRect(_providerRail(0)).top, below);
    // Once: a later landing fades nothing.
    home.synced.give(_listOf([_harborLights]));
    await _land(tester);
    expect(_titles(tester), ['Harbor Lights']);
    expect(_shown(tester, _rail()), 1.0);
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a reserved slot whose list lands empty goes', (tester) async {
    for (final (name, landing) in [
      ('an empty list', _listOf(const []) as SyncedProgressState),
      ('signed out', const SyncedSignedOut()),
      ('failed', const SyncedFailed()),
    ]) {
      final home = await _pump(
        tester,
        synced: const SyncedWaiting(),
        expected: true,
        preset: FormFactorPreset.desktop,
      );
      await _tall(tester);
      expect(_skeletonRow, findsOneWidget, reason: name);
      final slot = _slotList(tester).itemExtent;
      final start = _railsStart(tester);
      home.synced.give(landing);
      await _land(tester);
      expect(_slot, findsNothing, reason: '$name: the slot went');
      expect(_skeletonRow, findsNothing, reason: name);
      expect(_rail(), findsNothing, reason: name);
      expect(
        _railsStart(tester),
        start - slot,
        reason: '$name: the rails come up by the slot',
      );
      expect(tester.takeException(), isNull, reason: name);
    }
  });

  // Ruling 3H-35 (Task 3H-6's concern 1), with the cautions of Task 3H-6's
  // review (Ruling 3H-36): a reveal never goes back to its skeleton once it
  // has shown, so the slot's reveal key turns each time the slot goes from
  // its rows to reserved within a showing. The feed drops its list at a
  // critical warning once Home has left it, as while a page covers Home; the
  // hint still true, the slot comes back reserved.
  testWidgets('a slot reserved again after its rows showed, its list dropped '
      "while a page covered Home, shows the skeleton row at the row's extent "
      'again, and the row fades in once more as its list lands: nothing below '
      'it moves, and a later landing fades nothing; at once under Reduce '
      'Motion', (tester) async {
    for (final reduceMotion in [false, true]) {
      final why = reduceMotion ? 'Reduce Motion' : 'with motion';
      final app = await _pumpRouted(
        tester,
        choice: _chosen,
        feed: rowsFeed(sections: 3, items: 6, posters: false),
        synced: _listOf(_unposted),
        expected: true,
        reduceMotion: reduceMotion,
      );
      // Read while Home shows, whose controller listens: the read resumes
      // nothing.
      final feed = app.container.read(
        syncedProgressFeedProvider.notifier,
      ) as FixedSyncedProgress;
      await tester.ensureVisible(_card(0));
      await tester.pumpAndSettle();
      expect(_rail(), findsOneWidget, reason: why);
      final row = tester.getRect(_rail());
      final below = tester.getRect(_providerRail(0)).top;
      // A page over Home: the first card's title page. The feed drops its
      // list meanwhile.
      await tester.tap(_card(0));
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsOneWidget, reason: why);
      feed.give(const SyncedDropped());
      await tester.pumpAndSettle();
      // Back on Home: the slot reserved again, the skeleton row in the row's
      // place, at its extent.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsNothing, reason: why);
      expect(_rail(), findsNothing, reason: '$why: its list dropped');
      expect(_skeletonRow, findsOneWidget, reason: '$why: the skeleton again');
      final skeleton = tester.getRect(_skeletonRow);
      expect(skeleton.top, row.top, reason: "$why: in the row's place");
      expect(skeleton.height, _rowHeight(tester), reason: why);
      expect(
        tester.getRect(_providerRail(0)).top,
        below,
        reason: '$why: unmoved',
      );
      // The list lands: the row in the skeleton's place, fading in once.
      feed.give(_listOf(_unposted));
      await _land(tester);
      expect(_rail(), findsOneWidget, reason: why);
      expect(_skeletonRow, findsNothing, reason: why);
      expect(tester.getRect(_rail()).top, row.top, reason: why);
      expect(
        tester.getRect(_providerRail(0)).top,
        below,
        reason: '$why: unmoved as it lands',
      );
      if (reduceMotion) {
        expect(_shown(tester, _rail()), 1.0, reason: '$why: at once');
        expect(tester.hasRunningAnimations, isFalse, reason: why);
      } else {
        expect(_shown(tester, _rail()), lessThan(1.0), reason: 'fading in');
        await tester.pump(const Duration(milliseconds: 160));
        expect(_shown(tester, _rail()), 1.0, reason: why);
      }
      await tester.pumpAndSettle();
      expect(
        tester.getRect(_providerRail(0)).top,
        below,
        reason: '$why: unmoved once it has landed',
      );
      // A later landing fades nothing.
      feed.give(_listOf([_nightFerry]));
      await _land(tester);
      expect(_titles(tester), ['Night Ferry'], reason: why);
      expect(_shown(tester, _rail()), 1.0, reason: '$why: a later landing');
      expect(tester.hasRunningAnimations, isFalse, reason: why);
      expect(
        tester.getRect(_providerRail(0)).top,
        below,
        reason: '$why: unmoved',
      );
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets('a row with no reservation shows at once as its list lands', (
    tester,
  ) async {
    final home = await _pump(
      tester,
      synced: const SyncedWaiting(),
      preset: FormFactorPreset.desktop,
    );
    await _tall(tester);
    expect(_slot, findsNothing);
    expect(_skeletonRow, findsNothing);
    home.synced.give(_listOf([_glassCoast, _harborLights]));
    await _land(tester);
    expect(_rail(), findsOneWidget);
    expect(_shown(tester, _rail()), 1.0, reason: 'on its landing frame');
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'off a TV a row that lands above what is in view moves nothing, in '
    'the middle of a scroll too; one that lands in view pushes down what is '
    'under it',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
      ]) {
        Future<(_Home, ScrollPosition)> open({required bool isAbove}) async {
          await tester.pumpWidget(const SizedBox());
          final home = await _pump(
            tester,
            synced: const SyncedWaiting(),
            feed: rowsFeed(sections: 8, items: 6),
            preset: preset,
          );
          final page = Scrollable.of(tester.element(_providerRail(0))).position;
          if (isAbove) {
            // The first provider row's top is under the header.
            page.jumpTo(
              page.pixels + tester.getTopLeft(_providerRail(0)).dy + 40,
            );
            await tester.pump();
            expect(
              page.pixels,
              inExclusiveRange(200, page.maxScrollExtent - 60),
              reason: 'there is room',
            );
          }
          return (home, page);
        }

        double top([int row = 1]) => tester.getTopLeft(_providerRail(row)).dy;

        var (home, page) = await open(isAbove: true);
        var was = top();
        final pixels = page.pixels;
        home.synced.give(_listOf([_glassCoast, _harborLights]));
        await tester.pump();
        await tester.pump();
        expect(top(), was, reason: '${preset.name}, at rest');
        expect(page.pixels, greaterThan(pixels));

        (home, page) = await open(isAbove: true);
        page.jumpTo(page.pixels + 60);
        await tester.pump();
        await tester.fling(
          find.byType(HomeScreen),
          const Offset(0, 40),
          600,
          warnIfMissed: false,
        );
        await tester.pump(const Duration(milliseconds: 16));
        final way = [top()];
        home.synced.give(_listOf([_glassCoast, _harborLights]));
        for (var frame = 0; frame < 10; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          way.add(top());
        }
        expect(
          [for (var at = 1; at < way.length; at++) way[at] - way[at - 1]],
          everyElement(inInclusiveRange(-.01, 30)),
          reason: '${preset.name}, on its way down: $way',
        );
        await tester.pumpAndSettle();

        (home, page) = await open(isAbove: false);
        was = top(0);
        home.synced.give(_listOf([_glassCoast, _harborLights]));
        await _land(tester);
        expect(top(0), greaterThan(was), reason: '${preset.name}, at its top');
        expect(page.pixels, 0);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('while Home loads the slot is 0 high and holds nothing; a list '
      "kept across a pick fades in once with the hero and the rails as Home's "
      'rows show', (tester) async {
    // Home loads, the list landed already: the slot is there, 0 high.
    final home = await _pump(
      tester,
      choice: _chosen,
      feed: _restoring,
      preset: FormFactorPreset.desktop,
    );
    void expectEmptySlot(String why) {
      expect(
        find.byKey(const ValueKey<String>('home.skeleton.hero')),
        findsOneWidget,
        reason: '$why: Home loads',
      );
      expect(_slot, findsOneWidget, reason: why);
      final list = _slotList(tester);
      expect(list.itemExtent, 0, reason: why);
      expect(list.geometry!.scrollExtent, 0, reason: why);
      expect(
        find.descendant(
          of: _slot,
          matching: find.byType(HomeSkeletonRow, skipOffstage: false),
        ),
        findsNothing,
        reason: '$why: no skeleton row',
      );
      expect(_rail(), findsNothing, reason: why);
      expect(findStop('home-synced.0', skipOffstage: false), findsNothing);
    }

    Future<void> expectFadesTogether(String why) async {
      await _land(tester);
      expect(_rail(), findsOneWidget, reason: why);
      final rail = _shown(tester, _providerRail(0));
      expect(rail, lessThan(1.0), reason: why);
      expect(_shown(tester, _rail()), rail, reason: why);
      expect(_shown(tester, find.byType(NfHero)), rail, reason: why);
      await tester.pump(const Duration(milliseconds: 160));
      expect(_shown(tester, _rail()), 1.0, reason: why);
      expect(_shown(tester, _providerRail(0)), 1.0, reason: why);
      await tester.pumpAndSettle();
    }

    expectEmptySlot('a cold start');
    await _tall(tester);
    home.feed.emit(_home);
    await expectFadesTogether('Home first shows');
    // A pick: Home loads again, and the feed keeps its list; then the new
    // rows show.
    home.feed.emit(_restoring);
    await _land(tester);
    expectEmptySlot('a pick');
    home.feed.emit(_home);
    await expectFadesTogether('after the pick');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the synced row alone builds no Continue watching sliver '
      '(home.continue); on a TV it is row 1, the page scrolled the least that '
      'shows it whole with the hero in view, and the first provider row is row '
      '2, on the keyline', (tester) async {
    const continueSliver = ValueKey<String>('home.continue');
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
    ]) {
      await _pump(tester, preset: preset);
      expect(_slot, findsOneWidget, reason: preset.name);
      expect(
        find.byKey(continueSliver, skipOffstage: false),
        findsNothing,
        reason: preset.name,
      );
    }
    // A TV of 4 GB.
    await _pump(
      tester,
      feed: rowsFeed(sections: 4, items: 6),
      choice: _chosen,
      preset: FormFactorPreset.tv,
      facts: tvMidFacts,
    );
    expect(find.byKey(continueSliver, skipOffstage: false), findsNothing);
    final keyline = tvPx(96);
    final rowOne = RevealPolicy.nearPageStart(tvPx(54));
    expect(_group(tester, 'home-synced.band').bandReveal, rowOne);
    expect(
      _group(tester, 'home-row.0.band').bandReveal,
      RevealPolicy.browseKeyline(keyline),
    );
    expectFocus('home-hero.art');
    // Down from the hero into the synced row, row 1: the row whole, its foot
    // tvPx(54) over the view's, and the hero in view over it (plan 3S, decision
    // 13).
    void expectByTheHero() {
      expectFocus('home-synced.0');
      expect(_scrolled(tester), greaterThan(0));
      expect(tester.getRect(_rail()).bottom, moreOrLessEquals(540 - tvPx(54)));
      expect(tester.getRect(find.byType(NfHero)).bottom, greaterThan(200));
    }

    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectByTheHero();
    final byTheHero = _scrolled(tester);
    // Down into the first provider row, row 2: the page scrolls, its slot on
    // the browse keyline.
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus('home-row.0.0');
    expect(_scrolled(tester), greaterThan(byTheHero));
    expect(tester.getRect(_providerRail(0)).top, moreOrLessEquals(keyline));
    // Up into the synced row: back where it was.
    await press(tester, 'U');
    await tester.pumpAndSettle();
    expectByTheHero();
    expect(_scrolled(tester), byTheHero);
    expect(tester.takeException(), isNull);

    // With Continue watching's row above it, Continue watching is row 1, and
    // the synced row takes the browse keyline.
    await _pump(
      tester,
      rows: [continueItem(at: 2)],
      feed: rowsFeed(sections: 4, items: 6),
      choice: _chosen,
      preset: FormFactorPreset.tv,
      facts: tvMidFacts,
    );
    expect(_group(tester, 'home-continue.band').bandReveal, rowOne);
    expect(
      _group(tester, 'home-synced.band').bandReveal,
      RevealPolicy.browseKeyline(keyline),
    );
  });

  testWidgets('a push over Home and its pop build the synced row 0 times', (
    tester,
  ) async {
    await _pumpRouted(
      tester,
      choice: _chosen,
      feed: rowsFeed(sections: 3, items: 12, posters: false),
      synced: _listOf(_unposted),
      preset: FormFactorPreset.tv,
    );
    // The builds of the synced row, as the framework builds each element
    // (`debugOnRebuildDirtyWidget`): the probe is the test's, and lib has
    // none (Ruling 3E-58).
    var builds = 0;
    final before = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      before?.call(element, builtOnce);
      if (element.widget is HomeSyncedView) builds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = before);
    expectFocus('home-hero.art');
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus('home-synced.0');
    expect(_rail(), findsOneWidget);
    final shown = builds;
    // OK on the card: its title page over Home; then Back.
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.byType(TitleScreen), findsOneWidget);
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(find.byType(TitleScreen), findsNothing);
    expectFocus('home-synced.0');
    expect(builds - shown, 0, reason: 'a push and its pop');
    // A title page lies over the shell, on the root navigator. A page pushed
    // in Home's own tab, which changes the status of Home's route, builds it
    // 0 times too: the first provider row's page, then Back.
    await press(tester, 'D');
    expectFocus('home-row.0.0');
    await press(tester, 'R' * 12);
    expectFocus('home-row.0.end');
    final inTab = builds;
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(find.byType(GridPage), findsOneWidget);
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expect(find.byType(GridPage), findsNothing);
    expectFocus('home-row.0.end');
    expect(builds - inTab, 0, reason: "a push in Home's tab and its pop");
    expect(tester.takeException(), isNull);
  });

  testWidgets("the synced feed's one listener is Home's controller: a page "
      'over Home and a tab switch away from it leave the feed no active '
      'listener, and a Remove adds none (Ruling 3H-6)', (tester) async {
    final app = await _pumpRouted(
      tester,
      choice: _none,
      synced: _listOf(_unposted),
    );
    // Read while Home shows, whose controller listens: the read resumes
    // nothing. Kept, so no later read listens.
    final feed = app.container.read(
      syncedProgressFeedProvider.notifier,
    ) as FixedSyncedProgress;
    final navigator = app.container.read(appNavigatorProvider);
    expect(_rail(), findsOneWidget);
    expect(feed.builds, 1);
    expect(feed.life, isEmpty, reason: 'listened to from its build');
    // A Remove while Home shows: the controller reads the feed, and nothing
    // listens to it more.
    await _pick(tester, 1, 'Remove from Trakt');
    await tester.tap(_alertButton('confirm.ok'));
    await tester.pumpAndSettle();
    expect(feed.removeCalls, [_unposted[1]]);
    expect(_titles(tester), ['Glass Coast']);
    expect(feed.life, isEmpty);
    // A page over Home: the card's title page. The feed has no active
    // listener until it pops.
    await tester.tap(_card(0));
    await tester.pumpAndSettle();
    expect(find.byType(TitleScreen), findsOneWidget);
    expect(feed.life, ['cancel']);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TitleScreen), findsNothing);
    expect(feed.life, ['cancel', 'resume']);
    // A tab switch away from Home: Home goes, and no listener is left.
    navigator.goTab(AppDestination.search);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsNothing);
    expect(feed.life, ['cancel', 'resume', 'cancel']);
    // Back on Home: its controller listens again.
    navigator.goTab(AppDestination.home);
    await tester.pumpAndSettle();
    await _land(tester);
    expect(_titles(tester), ['Glass Coast']);
    expect(feed.life, ['cancel', 'resume', 'cancel', 'resume']);
    expect(feed.builds, 1, reason: 'kept alive, never built again');
    expect(tester.takeException(), isNull);
  });

  test("no widget, and no provider but Home's controller, watches or listens "
      'to the synced feed: its listen is the one in lib (Ruling 3H-6)', () {
    // Every call in lib whose first argument names the feed's provider and
    // that watches it or listens to it; a read of its notifier, as a remove
    // makes, is a momentary listen the feed ignores. So is the feed's own
    // priming (Ruling 3G-119): a listen of itself, closed at once, taken a
    // microtask after a build made while Home doesn't show, never while it
    // does.
    const subscribes = {'watch', 'listen', 'listenManual'};
    final found = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      final path = file.path;
      if (file is! File ||
          !path.endsWith('.dart') ||
          path.endsWith('.g.dart')) {
        continue;
      }
      final source = file.readAsStringSync();
      if (!source.contains('syncedProgressFeedProvider')) continue;
      final calls = <MethodInvocation>[];
      parseString(content: source, path: path).unit.accept(_Calls(calls));
      for (final call in calls) {
        final arguments = call.argumentList.arguments;
        if (subscribes.contains(call.methodName.name) &&
            arguments.isNotEmpty &&
            arguments.first.toSource().contains('syncedProgressFeedProvider')) {
          found.add('$path: ${call.methodName.name}');
        }
      }
    }
    // In any order: the order of a directory's listing is the platform's.
    expect(
      found,
      unorderedEquals([
        'lib/features/home/application/home_controller.dart: listen',
        'lib/common/tracking/synced_progress_feed.dart: listen',
      ]),
    );
  });

  testWidgets("the slot's extent is NfRail.heightOf for a poster rail of two "
      'caption lines with no end, at 1× and 2× text, and nothing overflows', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final long = [
      syncedItem(
        id: 505,
        kind: TmdbKind.tv,
        title: 'A series title far longer than any poster card holds whole',
        progress: 0.33,
        season: 12,
        episode: 104,
      ),
      _harborLights,
      _nightFerry,
    ];
    for (final scale in [1.0, 2.0]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.tabletPortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final reserved in [false, true]) {
          final why =
              '${preset.name} ×$scale ${reserved ? 'reserved' : 'shown'}';
          await _pump(
            tester,
            synced: reserved ? const SyncedWaiting() : _listOf(long),
            expected: reserved,
            preset: preset,
          );
          expect(tester.takeException(), isNull, reason: why);
          await _tall(tester);
          final height = _rowHeight(tester);
          expect(_slotList(tester).itemExtent, height, reason: why);
          expect(
            tester.getSize(reserved ? _skeletonRow : _rail()).height,
            height,
            reason: why,
          );
          expect(tester.takeException(), isNull, reason: why);
        }
      }
    }
  });

  // Task 3H-6's review (Ruling 3H-36): the slot lays its child out at a
  // tight extent, so the skeleton row's own height decides nothing on Home;
  // under loose constraints it still holds its rail's place.
  testWidgets("HomeSkeletonRow is NfRail.heightOf high for its rail's caption "
      'lines and end, the synced row\'s and the default, under loose '
      'constraints, at 1× and 2× text', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final scale in [1.0, 2.0]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      for (final (row, captionLines, end) in const [
        // The synced row's.
        (
          HomeSkeletonRow(index: 0, captionLines: 2, end: NfRailEndKind.none),
          2,
          NfRailEndKind.none,
        ),
        // The default: a provider rail's.
        (HomeSkeletonRow(index: 0), 1, NfRailEndKind.page),
      ]) {
        final why = '×$scale, $captionLines caption lines, ${end.name}';
        await pumpAppScreen(
          tester,
          Align(alignment: AlignmentDirectional.topStart, child: row),
        );
        final shown = find.byKey(const ValueKey<String>('home.skeleton.row.0'));
        final context = tester.element(shown);
        expect(
          tester.getSize(shown).height,
          NfRail.heightOf(
            context,
            art: NfRailArt.poster,
            captionLines: captionLines,
            end: end,
            gap: context.nf.spacing.rowGap,
          ),
          reason: why,
        );
        expect(tester.takeException(), isNull, reason: why);
      }
    }
  });

  testWidgets('a title added at the front while Home shows comes first, each '
      'card showing its own item', (tester) async {
    final first = [_glassCoast, _harborLights, _nightFerry];
    final home = await _pump(
      tester,
      synced: _listOf(first),
      choice: _none,
      preset: FormFactorPreset.tabletPortrait,
    );
    final element = tester.element(_rail());
    expect(_titles(tester), ['Glass Coast', 'Harbor Lights', 'Night Ferry']);
    // A title paused on another device lands first; every card after it
    // moves on one place.
    final second = [_lowTide, ...first];
    home.synced.give(_listOf(second));
    await _land(tester);
    expect(tester.element(_rail()), same(element));
    final cards = _cards(tester);
    expect(cards, hasLength(4));
    const captions = ['80% watched', 'S2 E5', '62% watched', '25% watched'];
    for (final card in cards) {
      final i = card.order!;
      final item = second[i];
      expect(
        [
          card.title,
          (card.artwork as NfArtwork).url,
          card.subtitle,
          card.progress,
          card.stopId,
        ],
        [
          item.title,
          item.posterUrl,
          captions[i],
          item.progress,
          'home-synced.$i',
        ],
        reason: 'card $i',
      );
    }
    // Each card opens its own item's title.
    await tester.tap(_card(0));
    await tester.pump();
    await tester.tap(_card(3));
    await tester.pump();
    expect(home.navigator.targets, [_lowTide.target, _nightFerry.target]);
    expect(tester.takeException(), isNull);
  });

  testWidgets("the row watches its items alone: a landing that changes Home's "
      'rails alone, or a list equal item by item, builds it 0 times', (
    tester,
  ) async {
    final home = await _pump(tester, preset: FormFactorPreset.desktop);
    // The builds of the synced row, as the framework builds each element.
    var builds = 0;
    final before = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      before?.call(element, builtOnce);
      if (element.widget is HomeSyncedView) builds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = before);
    // Alpha's home lands again with a section more: the rails change.
    home.feed.emit(rowsFeed(sections: 3, items: 6));
    await _land(tester);
    // The list lands again, equal item by item, in a list of its own.
    home.synced.give(_listOf([..._golden]));
    await _land(tester);
    expect(builds, 0);
    // A list that changes builds it.
    home.synced.give(_listOf(_golden.sublist(1)));
    await _land(tester);
    expect(builds, greaterThan(0));
    expect(_titles(tester), ['Harbor Lights', 'Night Ferry', 'Low Tide']);
  });

  testWidgets('right to left, the row and its cards mirror', (tester) async {
    for (final rtl in [false, true]) {
      final why = rtl ? 'rtl' : 'ltr';
      await _pump(
        tester,
        synced: _listOf(_golden),
        choice: _none,
        locale: rtl ? const Locale('ar') : const Locale('en'),
      );
      final width = tester.getSize(find.byType(HomeScreen)).width;
      final gutter = tester.element(find.byType(HomeScreen)).nf.spacing.gutter;
      final first = tester.getRect(_card(0));
      final second = tester.getRect(_card(1));
      final track = tester.getRect(
        _inCard(0, find.byKey(const ValueKey<String>('nf.bar'))),
      );
      final fill = tester.getRect(
        _inCard(0, find.byKey(const ValueKey<String>('nf.barFill'))),
      );
      final title = tester.getRect(
        find.descendant(of: _rail(), matching: find.byType(Text)).first,
      );
      if (rtl) {
        // From the right: the first card on the gutter, the next to its
        // left; the bar filling from the right; the title at the right.
        expect(first.right, moreOrLessEquals(width - gutter), reason: why);
        expect(second.right, lessThan(first.left), reason: why);
        expect(fill.right, moreOrLessEquals(track.right), reason: why);
        expect(title.right, moreOrLessEquals(width - gutter), reason: why);
      } else {
        expect(first.left, moreOrLessEquals(gutter), reason: why);
        expect(second.left, greaterThan(first.right), reason: why);
        expect(fill.left, moreOrLessEquals(track.left), reason: why);
        expect(title.left, moreOrLessEquals(gutter), reason: why);
      }
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets("on a TV inside the shell's chrome, each row's first card and "
      "title sit on the page's line, as the skeleton's row does, in both "
      'directions', (tester) async {
    // The synced row on a TV inside the shell's chrome, which keeps the
    // rail's room at the page's start: its reserved slot's skeleton row, and
    // then the row in its place, start their first card and their title past
    // that room and the gutter, and the row's view runs the page's width (Task
    // 3F-13c, Ruling 3F-79).
    const chrome = EdgeInsetsDirectional.only(start: 40);
    for (final locale in [const Locale('en'), const Locale('ar')]) {
      final why = locale.languageCode;
      final home = await _pump(
        tester,
        synced: const SyncedWaiting(),
        expected: true,
        preset: FormFactorPreset.tv,
        locale: locale,
        facts: tvMidFacts,
        insets: chrome,
      );
      final gutter = tester.element(find.byType(HomeScreen)).nf.spacing.gutter;
      final line = chrome.start + gutter;
      // The skeleton row: its title's bar, the first of its shapes with no
      // height of its own, and its first card's box.
      final shapes = find
          .descendant(
            of: _skeletonRow,
            matching: find.byType(NfSkeleton, skipOffstage: false),
            skipOffstage: false,
          )
          .evaluate();
      Finder shape({required bool box}) {
        final found = shapes.firstWhere(
          (element) => ((element.widget as NfSkeleton).height != null) == box,
        );
        return find.byElementPredicate(
          (element) => element == found,
          skipOffstage: false,
        );
      }

      expect(
        [
          _fromStart(tester, shape(box: false)),
          _fromStart(tester, shape(box: true)),
        ],
        [line, line],
        reason: "$why: the skeleton's row",
      );
      // The list lands: the row in the skeleton's place.
      home.synced.give(_listOf([_glassCoast, _harborLights]));
      await _land(tester);
      await tester.pumpAndSettle();
      final width = tester.getSize(find.byType(HomeScreen)).width;
      final view = tester.getRect(
        find
            .descendant(
              of: _rail(),
              matching: find.byType(Scrollable, skipOffstage: false),
              skipOffstage: false,
            )
            .first,
      );
      final title = find
          .descendant(
            of: _rail(),
            matching: find.byType(Text, skipOffstage: false),
            skipOffstage: false,
          )
          .first;
      expect(
        [
          _fromStart(tester, _card(0)),
          _fromStart(tester, title),
          view.left,
          view.right,
        ],
        [line, line, 0, width],
        reason: '$why: the synced row',
      );
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets('under Reduce Motion the row shows at once and nothing moves', (
    tester,
  ) async {
    // A reserved slot's list lands: the row at once.
    final home = await _pump(
      tester,
      synced: const SyncedWaiting(),
      expected: true,
      preset: FormFactorPreset.desktop,
      reduceMotion: true,
    );
    await _tall(tester);
    expect(_skeletonRow, findsOneWidget);
    home.synced.give(_listOf(_golden));
    await _land(tester);
    expect(_shown(tester, _rail()), 1.0);
    expect(tester.hasRunningAnimations, isFalse);
    // Home's rows show with a list kept: the row at once, with the rails.
    home.feed.emit(_restoring);
    await _land(tester);
    home.feed.emit(_home);
    await _land(tester);
    expect(_shown(tester, _rail()), 1.0);
    expect(_shown(tester, _providerRail(0)), 1.0);
    expect(tester.hasRunningAnimations, isFalse);
    // A pointer over a card grows nothing: its art keeps its size and
    // place, every scale in the card at 1, and its ⋯ shows at once.
    final art = _inCard(0, find.byKey(const ValueKey<String>('nf.art')));
    final resting = tester.getRect(art);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(_card(0)));
    await tester.pump();
    expect(_more(0), findsOneWidget);
    expect(
      {
        for (final scale in tester.widgetList<AnimatedScale>(
          _inCard(0, find.byType(AnimatedScale)),
        ))
          scale.scale,
      },
      {1.0},
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(art), resting);
    await mouse.removePointer();
    await tester.pumpAndSettle();
    // The menu and the alert open at their size and place from their first
    // frame: a fade, no growth.
    Future<void> opensAtOnce(
      Future<void> Function() open,
      Finder surface,
    ) async {
      await open();
      await tester.pumpAndSettle();
      final settled = tester.getRect(surface);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await open();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.getRect(surface), settled, reason: '$surface');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }

    Future<void> rightClick() async {
      final click = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await click.down(tester.getCenter(_card(1)));
      await click.up();
      await click.removePointer();
    }

    await opensAtOnce(rightClick, find.byType(NfPopoverSurface));
    await opensAtOnce(() async {
      await rightClick();
      await tester.pumpAndSettle();
      await tester.tap(_menuRow('Remove from Trakt'));
    }, find.byType(NfDialogSurface));
    expect(home.synced.removeCalls, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the goldens hold the hero, Continue watching and the synced '
      "row whole on a phone, a desktop and a TV, a TV's once its first "
      "focus's ring has drawn", (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final why = preset.name;
      await _pump(tester, rows: _goldenRows, preset: preset);
      await _showSynced(tester);
      final surface = tester.view.physicalSize / tester.view.devicePixelRatio;
      final rail = tester.getRect(_rail());
      expect(
        rail.top,
        greaterThanOrEqualTo(tester.getRect(_continueRail).bottom),
        reason: why,
      );
      expect(
        rail.bottom,
        lessThanOrEqualTo(surface.height),
        reason: '$why: the synced row whole',
      );
      if (preset.isTv) {
        expectFocus('home-hero.art');
        expect(tester.hasRunningAnimations, isFalse, reason: '$why: drawn');
      }
      expect(tester.takeException(), isNull, reason: why);
    }
    // The reserved slot's: the skeleton row whole.
    await _pump(
      tester,
      synced: const SyncedWaiting(),
      expected: true,
      preset: FormFactorPreset.tv,
    );
    await _showSynced(tester);
    final surface = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(
      tester.getRect(_skeletonRow).bottom,
      lessThanOrEqualTo(surface.height),
    );
    expect(find.byType(NfEmptyState), findsNothing);
  });

  // -- Goldens -----------------------------------------------------------------

  // Home with Alpha's rows: the header, the hero, Continue watching's row,
  // the synced row and the provider rails, the synced row's four cards a
  // series' episode, a film, a film with no poster and a series with its
  // season alone, their art loading, as the cache never answers. The surface
  // is grown to hold the synced row whole where the preset's window doesn't.
  // Right to left is Arabic, as the app gets its direction from its locale
  // (1E Ruling 30).
  for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      testWidgets('golden: home synced, ${preset.name}, $dir', (tester) async {
        await _pump(tester, rows: _goldenRows, preset: preset, locale: locale);
        await _showSynced(tester);
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(HomeScreen),
          matchesGoldenFile('goldens/home_synced_${preset.name}_$dir.png'),
        );
      }, skip: skipGoldens);
    }
  }
  // A reserved slot on a TV: the skeleton row in the synced row's place.
  testWidgets('golden: home synced reserved, tv, ltr', (tester) async {
    await _pump(
      tester,
      synced: const SyncedWaiting(),
      expected: true,
      rows: _goldenRows,
      preset: FormFactorPreset.tv,
    );
    await _showSynced(tester);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(HomeScreen),
      matchesGoldenFile('goldens/home_synced_reserved_tv_ltr.png'),
    );
  }, skip: skipGoldens);
  // Under Reduce Motion, the row shown at once.
  testWidgets('golden: home synced, phonePortrait, ltr, reduce motion', (
    tester,
  ) async {
    await _pump(tester, rows: _goldenRows, reduceMotion: true);
    await _showSynced(tester);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(HomeScreen),
      matchesGoldenFile('goldens/home_synced_phonePortrait_ltr_reduced.png'),
    );
  }, skip: skipGoldens);
  // Glass Coast's menu on a phone: the sheet with its header.
  testWidgets('golden: home synced menu, phonePortrait, ltr', (tester) async {
    await _pump(tester, rows: _goldenRows);
    await _showSynced(tester);
    await tester.longPress(_card(0));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/home_synced_menu_phonePortrait_ltr.png'),
    );
  }, skip: skipGoldens);
  // Remove from Trakt's confirm on a desktop, over Home.
  testWidgets('golden: home synced confirm, desktop, ltr', (tester) async {
    await _pump(tester, rows: _goldenRows, preset: FormFactorPreset.desktop);
    await _showSynced(tester);
    await _rightClick(tester, tester.getCenter(_card(1)));
    await tester.tap(_menuRow('Remove from Trakt'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/home_synced_confirm_desktop_ltr.png'),
    );
  }, skip: skipGoldens);
}

/// Continue watching's rows the goldens draw: two of Alpha's films.
final _goldenRows = [continueItem(at: 2), continueItem(at: 1)];

/// Grows the test's surface, keeping its width, until the synced slot shows
/// whole under the hero and Continue watching, as the goldens promise, where
/// the preset's window holds its top alone; then lets a TV's first focus draw
/// its ring on the hero's art. The test's end puts the preset's back.
Future<void> _showSynced(WidgetTester tester) async {
  final view = tester.view;
  final ratio = view.devicePixelRatio;
  addTearDown(view.resetPhysicalSize);
  for (var i = 0; i < 3; i++) {
    final size = view.physicalSize / ratio;
    final list = _slotList(tester);
    final foot =
        list.constraints.precedingScrollExtent +
        list.itemExtent +
        tester.element(find.byType(HomeScreen)).nf.spacing.s24;
    if (foot <= size.height) break;
    view.physicalSize = Size(size.width, foot) * ratio;
    await tester.pumpAndSettle();
  }
  await tester.pumpAndSettle();
}
