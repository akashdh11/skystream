// Plan 3E (Task 3E-3; Rulings 3E-5, 3E-13, 3E-14 and 3E-15; I4; 3D's rules
// for Home, OV3 §6 plan 3D "For 3E"): Home's screen, Continue watching's rail
// still to come (Task 3E-9a). Its hero is Task 3E-6's and its provider rails
// Task 3E-7's, whose own cases are home_hero_test.dart's and
// home_rails_test.dart's; here they are what the header lies over, or above,
// and the skeleton's rows hold the rails' places. Task 3E-6 adds the header
// over real art (Ruling 3E-37(b)), where its controls and the status's line
// stand on a see-through black (how they read is headers_over_art_test's); and
// the pill's name cut short of the shell's landscape pill, its width the kit's
// (NfTopPill.widthOf, Ruling 3E-43(a)). Home's pumps give the app's artwork
// scope, whose cache never answers, as the rails draw posters; the real router
// has none (Ruling 3B-33, M3), so its cases' rows carry no poster.
//
// - Its states, from first run to failed, each centred under the header; the
//   header, with the provider pill and the status over shown rows; the
//   static skeleton; the picker opener, which each case gives and which
//   records every call (Task 3E-4 wires the picker); and the TV's entry stop
//   (homeEntryStopOf) and first focus, the last over the real router.
// - The screen reads HomeController's state alone. The cases put Home in a
//   state through homeScreenOverrides (Task 3E-2b): the choice, the feed and
//   Continue watching held at what a case gives, the view at a value, and a
//   FakeNavigator. The controller's state lands a microtask after a change
//   (Ruling 3E-35), so a case lets microtasks run before it looks.
// - Right to left is Arabic (1E Ruling 30). Reduce Motion and 200 % text
//   have their cases. The goldens skip off Linux (skipGoldens); the
//   kit-goldens workflow and the Ubuntu VM draw them, and none is committed.
// - Task 3E-3's review fixes (Ruling 3E-38, landed in Task 3E-4): on a TV a
//   state that lands after the skeleton takes first focus on its primary and
//   keeps it; each state in Hindi and in Kannada; some goldens under Reduce
//   Motion.
//
// - startup.home_cached_ms's mark (Ruling 3E-22, M22): the raster end of the
//   frame that first built a rail of Home's snapshot, from that frame's own
//   FrameTiming, by its frame number (Ruling 3E-62), which a case gives
//   through the dispatcher's onReportTimings, as the engine gives its
//   batches; no mark when a later frame's timing comes first; and a pending
//   mark that outlives Home's screen.
//
// Every package, provider, title and host is made up.
import 'dart:async' show Completer, StreamController;
import 'dart:developer' show Timeline;
import 'dart:io' show File;
import 'dart:math' as math;
import 'dart:ui' show FrameTiming;

import 'package:analyzer/dart/analysis/utilities.dart' show parseString;
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart' show UnifyingAstVisitor;
import 'package:clock/clock.dart';
import 'package:flutter/rendering.dart'
    show
        RenderAbstractViewport,
        RenderParagraph,
        RenderSliverFixedExtentList,
        RenderViewport,
        ScrollCacheExtent;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        FocusStop,
        InitialFocus,
        NfButton,
        NfButtonSize,
        NfButtonStyle,
        NfContext,
        NfEmptyState,
        NfArtworkScope,
        NfHero,
        NfOverArt,
        NfPagePill,
        NfPickerPill,
        NfPullToRefresh,
        NfRail,
        NfRailArt,
        NfRailEndKind,
        NfIcons,
        NfNavItem,
        NfSpinner,
        NfTopPill,
        NfTopPillStyle,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart'
    show
        AppDestination,
        DeviceFacts,
        ExtensionId,
        ExtensionSystem,
        LibraryTab,
        SettingsPage;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        expectFocus,
        findStop,
        focusedStopId,
        press,
        skipGoldens;
import 'package:skystream/app/shell/shell_wordmark.dart';
import 'package:skystream/common/diagnostics/startup_timeline.dart'
    show StartupMarks, StartupTimeline;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/l10n/extension_failure_text.dart';
import 'package:skystream/common/extensions/searchable_providers.dart'
    show SearchableState;
import 'package:skystream/common/home/continue_watching.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/landscape_pill.dart'
    show afterTopPill, beforeTopPill;
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/net/sign_in_probe.dart'
    show signInProbeProvider;
import 'package:skystream/common/sync/sync.dart'
    show Sync, SyncState, syncProvider;
import 'package:skystream/common/tracking/synced_item.dart' show SyncedItem;
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show
        SyncedFailed,
        SyncedProgressState,
        SyncedShown,
        SyncedSignedOut,
        SyncedWaiting,
        syncedProgressFeedProvider;
import 'package:skystream/common/widgets/band_sliver.dart' show heroFootOf;
import 'package:skystream/common/widgets/row_list.dart';
import 'package:skystream/common/widgets/wordmark.dart';
import 'package:skystream/core/logger/app_logger.dart' show appLogRing, talker;
import 'package:skystream/features/home/application/home_entry.dart';
import 'package:skystream/features/home/application/home_view_state.dart';
import 'package:skystream/features/home/home.dart';
import 'package:skystream/features/home/presentation/home_header.dart'
    show HomeHeader;
import 'package:skystream/features/home/presentation/home_header_layout.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../common/home/support/home_fakes.dart'
    show FakeHostChecks, alphaBase, checkWanted, homeSection;
import '../../support/app_golden.dart';
import '../../support/fake_sign_in_probe.dart';
import '../../support/pump_router_app.dart';
import '../../support/shell_wordmark.dart';
import '../../support/silent_cache_manager.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/home_screen_fakes.dart';

final _l10n = AppLocalizationsEn();

/// A view listing `Alpha`, ready.
const _listed = AsyncData(HomeProviders([alphaBase]));

/// A view listing nothing: nothing installed.
const _empty = AsyncData(HomeProviders([]));

/// A view that lists nothing, since the person switched it all off.
const _allOff = AsyncData(HomeProviders([], allOff: true));

/// The view of extensions that have no page for Home.
const _noPage = AsyncData(HomeProviders([], hasOthers: true));

/// A view under safe start.
const _safeStart = AsyncData(HomeProviders([], safeStart: true));

/// `Alpha` chosen.
final _chosen = HomeChosen(alphaBase.id);

/// The host whose check wants a person.
const _host = 'check.home.test';

/// A provider whose name is longer than any pill or line has room for.
const _long = HomeProvider(
  id: 'skystream:dev.skystream.home.long',
  plugin: ExtensionId(ExtensionSystem.skystream, 'dev.skystream.home.long'),
  name: 'The Longest Provider Name Anyone Ever Gave to a Home of Its Own',
  registration: '1',
  state: SearchableState.ready,
);

/// What the off body says (an existing key's English).
const _offLine =
    "Extensions are off for this launch, because the app didn't start "
    'properly. They load again next time.';

/// A picker opener that records the choice of each call, and answers
/// [answer]: a pick, or null for a dismissal.
final class _Opener {
  _Opener([this.answer]);

  ProviderPick? answer;

  final choices = <HomeChoiceState>[];

  Future<ProviderPick?> open(
    BuildContext context, {
    required HomeChoiceState choice,
  }) async {
    choices.add(choice);
    return answer;
  }
}

/// Home as a case pumped it: its fakes, and the notifiers held at what the
/// case gave.
final class _Home {
  _Home(this.tester, this.navigator, this.opener, this.checks);

  final WidgetTester tester;
  final FakeNavigator navigator;
  final _Opener opener;
  final FakeHostChecks checks;

  ProviderContainer get _container => ProviderScope.containerOf(
    tester.element(find.byType(HomeScreen)),
    listen: false,
  );

  FixedHomeFeed get feed =>
      _container.read(homeFeedProvider.notifier) as FixedHomeFeed;

  FixedHomeChoice get choice =>
      _container.read(homeChoiceProvider.notifier) as FixedHomeChoice;

  FixedContinueWatching get history =>
      _container.read(continueWatchingProvider.notifier)
          as FixedContinueWatching;

  /// The synced feed (plan 3H), read while Home shows, whose controller
  /// listens to it, so the read resumes nothing.
  FixedSyncedProgress get synced =>
      _container.read(syncedProgressFeedProvider.notifier)
          as FixedSyncedProgress;
}

/// Pumps Home as the shell hosts it, in the state [choice], [view], [feed]
/// and [continueWatching] make (homeScreenOverrides: a null view or Continue
/// watching has no value yet), the synced feed at [synced] and Home's
/// synced-row hint at [syncedExpected] (plan 3H; signed out and false unless
/// given), with an opener that answers [answer], under the chrome's [insets]
/// when given, the launch's start-up [timeline] a new one unless given, on a
/// device of [facts], then lets the microtasks run.
Future<_Home> _pump(
  WidgetTester tester, {
  HomeChoiceState choice = const HomeUnchosen(),
  AsyncValue<HomeProviders>? view,
  HomeFeedState? feed,
  List<ContinueWatchingItem>? continueWatching,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
  EdgeInsetsDirectional? insets,
  ProviderPick? answer,
  StartupTimeline? timeline,
  DeviceFacts facts = homePhoneFacts,
  SyncedProgressState synced = const SyncedSignedOut(),
  bool syncedExpected = false,
  List<Override> overrides = const [],
}) async {
  final navigator = FakeNavigator();
  final opener = _Opener(answer);
  final checks = FakeHostChecks();
  Widget screen = HomeScreen(openPicker: opener.open);
  if (insets != null) screen = ShellInsets(insets: insets, child: screen);
  // The app's artwork scope, whose cache never answers: the rails draw their
  // cards' posters through it (Task 3E-7).
  screen = NfArtworkScope(
    resolver: const PassThroughArtworkUrlResolver(),
    cacheManager: SilentCacheManager(),
    child: screen,
  );
  await pumpAppScreen(
    tester,
    screen,
    preset: preset,
    locale: locale,
    reduceMotion: reduceMotion,
    overrides: [
      ...homeScreenOverrides(
        choice: choice,
        view: view,
        feed: feed,
        continueWatching: continueWatching,
        navigator: navigator,
        timeline: timeline,
        facts: facts,
        synced: synced,
        syncedExpected: syncedExpected,
      ),
      hostChecksProvider.overrideWithValue(checks),
      ...overrides,
    ],
  );
  await tester.pump();
  return _Home(tester, navigator, opener, checks);
}

/// A sync whose round is over once the test says so.
class _HeldSync extends Sync {
  _HeldSync(this._through, this._onAsked);

  final Completer<void> _through;
  final void Function() _onAsked;

  @override
  SyncState build() => const SyncState();

  @override
  Future<void> askNow() {
    _onAsked();
    return _through.future;
  }

  @override
  void opened() {}
}

/// Gathers every node of type [T] it visits, into [found].
final class _Gather<T extends AstNode> extends UnifyingAstVisitor<void> {
  _Gather(this.found);

  final List<T> found;

  @override
  void visitNode(AstNode node) {
    if (node is T) found.add(node);
    super.visitNode(node);
  }
}

/// A launch's start-up timeline that notes every [markAt] it is asked for,
/// in order, the repeats a timeline keeps no time of among them.
final class _MarkingTimeline extends StartupTimeline {
  _MarkingTimeline({required super.newStopwatch});

  /// Each [markAt] asked for: the mark's name, and the time it was given.
  final asked = <(String, Duration)>[];

  @override
  void markAt(String name, Duration since) {
    asked.add((name, since));
    super.markAt(name, since);
  }

  /// The times [StartupMarks.homeCached] was asked for at, in order.
  List<Duration> get homeCached => [
    for (final (name, since) in asked)
      if (name == StartupMarks.homeCached) since,
  ];
}

/// A frame's timing as the engine reports it, on Dart's timeline clock in
/// microseconds: begun building at [began], and rasterized by [rasterEnd]; the
/// frame numbered [frameNumber], -1 unless given, as the engine's own factory
/// has it.
FrameTiming _frameTiming({
  required int began,
  required int rasterEnd,
  int frameNumber = -1,
}) => FrameTiming(
  vsyncStart: began,
  buildStart: began,
  buildFinish: began + 1000,
  rasterStart: math.min(began + 1500, rasterEnd),
  rasterFinish: rasterEnd,
  rasterFinishWallTime: rasterEnd,
  frameNumber: frameNumber,
);

/// The number the engine names the frame being drawn by
/// (`FrameData.frameNumber`), which the frame's timing carries. A host test's
/// engine names every frame by one number, so a case gives the frames around
/// the one it means numbers of their own.
int _frameNumber(WidgetTester tester) =>
    tester.binding.platformDispatcher.frameData.frameNumber;

/// Gives [timings] to the scheduler as the engine gives a batch of them,
/// through the dispatcher's onReportTimings.
void _report(WidgetTester tester, List<FrameTiming> timings) =>
    tester.binding.platformDispatcher.onReportTimings!(timings);

/// The `Home cached:` lines talker's history holds, in the order they were
/// logged.
List<String> _homeCachedLines() => [
  for (final data in talker.history)
    if (data.message case final message?
        when message.startsWith('Home cached:'))
      message,
];

/// Lets the controller's state land after a change, a microtask on, and
/// draws the frame it lands in.
Future<void> _land(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

/// The ids of the focus stops on Home, in the tree's order.
List<String> _stops(WidgetTester tester) => [
  for (final stop in tester.widgetList<FocusStop>(
    find.descendant(
      of: find.byType(HomeScreen),
      matching: find.byType(FocusStop),
    ),
  ))
    stop.id,
];

/// The ids of the header's and the states' stops on Home, in the tree's
/// order: every stop but the hero's (Task 3E-6) and the provider rails'
/// (Task 3E-7), whose own are their tests'.
List<String> _ownStops(WidgetTester tester) => [
  for (final id in _stops(tester))
    if (!id.startsWith('home-hero.') && !id.startsWith('home-row.')) id,
];

/// The hero over rows (Task 3E-6): the box the header lies over, or above.
final _rowsHero = find.byType(NfHero);

/// The provider rail at [index] over rows (Task 3E-7), built, on screen or
/// in the page's cache.
Finder _rowsRail(int index) => find.byWidgetPredicate(
  (widget) => widget is NfRail && widget.id == 'home-row.$index',
  description: 'rail home-row.$index',
  skipOffstage: false,
);

/// The indices of the provider rails Home's page has built, on screen or
/// past it, in order.
List<int> _builtRails(WidgetTester tester) => [
  for (final rail in tester.widgetList<NfRail>(
    find.byWidgetPredicate(
      (widget) => widget is NfRail && widget.id.startsWith('home-row.'),
      skipOffstage: false,
    ),
  ))
    int.parse(rail.id.substring('home-row.'.length)),
]..sort();

/// The stops of the synced row's cards (plan 3H), built.
final Finder _syncedCards = find.byWidgetPredicate(
  (widget) => widget is FocusStop && widget.id.startsWith('home-synced.'),
  description: 'a card of home-synced',
  skipOffstage: false,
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

/// The viewport of Home's page, whose cache extent says how far past its
/// view the page builds (plan 3E's lever 1, Ruling 3E-24): the first under
/// the page, above its rails' own.
RenderViewport _pageViewport(WidgetTester tester) =>
    tester.renderObject<RenderViewport>(
      find
          .descendant(
            of: find.byKey(const PageStorageKey<String>('home')),
            matching: find.byType(Viewport),
          )
          .first,
    );

/// Where Home's page lays its provider rails out, in dp: where their list
/// starts on the page, each rail's slot (the rail and the gap above it), and
/// the height of the page's view.
typedef _RailsLayout = ({double start, double slot, double view});

extension on _RailsLayout {
  /// Where the slot of the rail at [index] starts on the page.
  double slotTop(int index) => start + index * slot;

  /// The first rail whose slot starts at the view's end or below it, with
  /// the page at its top.
  int get firstBelow => ((view - start) / slot - 1e-9).ceil();
}

/// The page's list of fixed extents keyed by the screen's GlobalKey named
/// [label]: the synced slot's, `home.synced`, or the provider rails',
/// `home.rails`, there whether its rows are built or not (plan 3H, Ruling
/// 3H-21; plan 3I, decision 24). A labelled
/// GlobalKey says its label in its text.
Finder _keyedList(String label) => find.byWidgetPredicate(
  (widget) =>
      (widget is SliverFixedExtentList || widget is SliverRowList) &&
      '${widget.key}'.endsWith(' $label]'),
  description: 'the list $label',
  skipOffstage: false,
);

/// Where the synced row's slot, its list of one, starts on Home's page, in
/// dp (plan 3H): its row gap, then its rail.
double _syncedStart(WidgetTester tester) => tester
    .renderObject<RenderSliverFixedExtentList>(_keyedList('home.synced'))
    .constraints
    .precedingScrollExtent;

/// Home's provider rails as its page lays them out ([_RailsLayout]), from
/// their list, there whether its rails are built or not.
_RailsLayout _railsLayout(WidgetTester tester) {
  final rails = tester.renderObject<RenderSliverRowList>(
    _keyedList('home.rails'),
  );
  return (
    start: rails.constraints.precedingScrollExtent,
    slot: rails.topOf(1),
    view: tester.state<ScrollableState>(_page).position.viewportDimension,
  );
}

/// Every text Home shows.
List<String> _shown(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(of: find.byType(HomeScreen), matching: find.byType(Text)),
  ))
    text.data ?? text.textSpan?.toPlainText() ?? '',
];

/// The button on Home that says [label].
Finder _button(String label) => find.descendant(
  of: find.byType(HomeScreen),
  matching: find.widgetWithText(NfButton, label),
);

/// The style of the button on Home that says [label].
NfButtonStyle _styleOf(WidgetTester tester, String label) =>
    tester.widget<NfButton>(_button(label)).style;

/// The stop of the button on Home that says [label].
String? _stopOf(WidgetTester tester, String label) =>
    tester.widget<NfButton>(_button(label)).stopId;

/// The skeleton's hero box, and its rows.
const _skeletonHero = ValueKey<String>('home.skeleton.hero');
ValueKey<String> _skeletonRow(int index) =>
    ValueKey<String>('home.skeleton.row.$index');

/// The status's line in the header.
const _line = ValueKey<String>('home.header.status.line');

/// What it stands on.
Color? _lineGround(WidgetTester tester) =>
    (tester.widget<DecoratedBox>(find.byKey(_line)).decoration
            as ShapeDecoration)
        .color;

/// The chrome's footprint on [preset], as the shell gives it.
EdgeInsetsDirectional _chromeOf(FormFactorPreset preset) => switch (preset) {
  FormFactorPreset.phonePortrait => const EdgeInsetsDirectional.only(
    bottom: 68,
  ),
  FormFactorPreset.phoneLandscape ||
  FormFactorPreset.tabletPortrait ||
  FormFactorPreset.tabletLandscape => const EdgeInsetsDirectional.only(top: 78),
  FormFactorPreset.desktop => const EdgeInsetsDirectional.only(top: 80),
  FormFactorPreset.desktopNarrow => const EdgeInsetsDirectional.only(
    bottom: 68,
  ),
  FormFactorPreset.tv => const EdgeInsetsDirectional.only(start: 40),
};

/// What holds the provider: the pill of the page's own, or on an upright phone and a
/// TV the picker's.
final _provider = find.byWidgetPredicate(
  (widget) => widget is NfPagePill || widget is NfPickerPill,
);

/// How wide the shell's landscape pill is on Home's layout (`NfTopPill` of
/// the landscape style, centred at the top of a phone on its side), as the
/// kit lays it out for the shell's four destinations and Search: it draws no
/// label and one glyph size, so its width is its items' count's.
double _landscapeTopPillWidth(WidgetTester tester) {
  NfNavItem item(String id) => NfNavItem(id: id, icon: NfIcons.home, label: id);
  return NfTopPill.widthOf(
    tester.element(find.byType(HomeScreen)),
    items: [
      for (final id in ['home', 'explore', 'library', 'settings']) item(id),
    ],
    search: item('search'),
    style: NfTopPillStyle.landscape,
  );
}

/// Puts focus on the stop [id] of Home's route.
void _focusOn(WidgetTester tester, String id) {
  final home = tester.element(find.byType(HomeScreen));
  expect(
    FocusEngine.of(home).focusStop(FocusMemory.routeKeyOf(home), id),
    isTrue,
    reason: 'focus on $id',
  );
}

/// Expects [label] heard whole in a live region, a node of the semantics tree
/// itself: the tree keeps no node without room, so a line laid out to
/// nothing isn't heard.
void _expectHeard(String label, String why) {
  final heard = find.semantics.byPredicate((node) => node.label == label);
  expect(heard, findsOne, reason: why);
  expect(
    heard.evaluate().single,
    isSemantics(label: label, isLiveRegion: true),
    reason: why,
  );
}

/// Pumps Home's screen in phone landscape (844 × 390, a 24 dp bar) at
/// [scale]× text in [locale], over rows, with the status a failed refresh
/// [failure] gives, and [host] for a check.
Future<_Home> _pumpLandscapeStatus(
  WidgetTester tester, {
  required double scale,
  required Locale locale,
  required FailureReason failure,
  String? host,
}) async {
  const preset = FormFactorPreset.phoneLandscape;
  const bar = 24.0;
  tester.view.viewPadding = FakeViewPadding(top: bar * preset.devicePixelRatio);
  tester.view.padding = FakeViewPadding(top: bar * preset.devicePixelRatio);
  addTearDown(tester.view.resetViewPadding);
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  return _pump(
    tester,
    preset: preset,
    locale: locale,
    insets: _chromeOf(preset),
    choice: _chosen,
    view: _listed,
    feed: rowsFeed(
      phase: HomeFeedPhase.failed,
      failure: failure,
      checkHost: host,
    ),
    continueWatching: const [],
  );
}

/// [provider]'s home with no section, at [phase], with [failure],
/// and with [checkHost]'s check, which wants a person.
HomeFeedShown _bare(
  HomeFeedPhase phase, {
  HomeProvider provider = alphaBase,
  FailureReason? failure,
  String? checkHost,
}) => HomeFeedShown(
  providerId: provider.id,
  name: provider.name,
  provider: provider,
  phase: phase,
  failure: failure,
  check: checkWanted(checkHost),
);

/// The rows of `Alpha`'s home and a rail of [count] titles, as a view state
/// gives them for homeEntryStopOf.
HomeRail _rail(String key, int count) => HomeRail(
  key: key,
  items: homeSection(key, count, of: alphaBase).items,
  live: true,
  generation: 0,
);

/// The synced row's rail on Home (plan 3H, Task 3H-6), built.
final Finder _syncedRail = find.byWidgetPredicate(
  (widget) => widget is NfRail && widget.id == 'home-synced',
  description: 'rail home-synced',
  skipOffstage: false,
);

/// The synced feed's list as it lands, fetched at 10:00 UTC on 2026-11-26:
/// [items], else two made-up films paused on another device.
SyncedShown _syncedList([List<SyncedItem>? items]) => SyncedShown(
  items:
      items ??
      [
        syncedItem(id: 101, title: 'Harbor Lights', progress: 0.62),
        syncedItem(id: 303, title: 'Night Ferry', progress: 0.25),
      ],
  fetchedAt: DateTime.utc(2026, 11, 26, 10),
);

/// The stop the TV's `InitialFocus` round Home's page names, or null for
/// none.
String? _entryStop(WidgetTester tester) {
  final entry = find.descendant(
    of: find.byType(HomeScreen),
    matching: find.byType(InitialFocus),
  );
  return entry.evaluate().isEmpty
      ? null
      : tester.widget<InitialFocus>(entry).stopId;
}

/// Fails unless the loading hero's box lies in the art's frame on Home's
/// page: from edge to edge with square corners, and on a TV, [tv], a card with
/// corners of 16 dp a gutter in from the rail's edge ([ShellInsets]) and from
/// the page's end (Ruling 3F-77; plan 3S, decisions 1 and 6).
void _expectHeroFrame(
  WidgetTester tester, {
  required bool tv,
  required String why,
}) {
  final context = tester.element(find.byType(HomeScreen));
  final gutter = tv ? 48.0 : 0.0;
  final start = tv ? ShellInsets.of(context).start + gutter : 0.0;
  final hero = tester.getRect(find.byKey(_skeletonHero));
  final page = tester.getRect(find.byType(HomeScreen));
  expect(hero.left - page.left, start, reason: '$why: the start');
  expect(page.right - hero.right, gutter, reason: '$why: the end');
  final box = tester.widget<DecoratedBox>(
    find
        .descendant(
          of: find.byKey(_skeletonHero),
          matching: find.byType(DecoratedBox),
        )
        .first,
  );
  expect(
    (box.decoration as BoxDecoration).borderRadius,
    BorderRadius.circular(tv ? 16 : 0),
    reason: '$why: the corners',
  );
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('first run shows its heading, its explainer, the two steps '
      'with no stop, Add repository and Go to Extensions, and no pill', (
    tester,
  ) async {
    final home = await _pump(tester, view: _empty, continueWatching: const []);
    final heading = find.text('Add a provider to start watching');
    final explainer = find.text(
      "SkyStream doesn't include any content. Providers bring it, from "
      'repositories you add.',
    );
    expect(heading, findsOneWidget);
    expect(explainer, findsOneWidget);
    // Home then shows the installed provider by itself (plan 7B, Task 1).
    const steps = ['Add a repository', 'Install a provider'];
    final tops = <double>[];
    for (final (index, step) in steps.indexed) {
      final line = find.text(step);
      expect(line, findsOneWidget, reason: step);
      expect(
        find.ancestor(of: line, matching: find.byType(FocusStop)),
        findsNothing,
        reason: 'a step is no stop: $step',
      );
      // Numbered from 1, its number at the line's start.
      final number = find.text('${index + 1}');
      expect(number, findsOneWidget, reason: step);
      expect(
        tester.getCenter(number).dx,
        lessThan(tester.getTopLeft(line).dx),
        reason: step,
      );
      tops.add(tester.getTopLeft(line).dy);
    }
    // In order, under the explainer and over the buttons.
    expect(tops, orderedEquals([...tops]..sort()));
    expect(tops.first, greaterThan(tester.getBottomLeft(explainer).dy));
    expect(
      tops.last,
      lessThan(tester.getTopLeft(_button(_l10n.addRepository)).dy),
    );
    // The two buttons are the state's only stops, the primary first.
    expect(_stops(tester), ['home-add-repository', 'home-go-extensions']);
    expect(_styleOf(tester, _l10n.addRepository), NfButtonStyle.filled);
    expect(_styleOf(tester, 'Go to Extensions'), NfButtonStyle.tonal);
    expect(find.byType(NfPickerPill), findsNothing);
    await tester.tap(_button(_l10n.addRepository));
    await tester.tap(_button('Go to Extensions'));
    await tester.pump();
    expect(home.navigator.pages, [
      SettingsPage.addRepository,
      SettingsPage.extensions,
    ]);
    expect(home.opener.choices, isEmpty);
  });

  testWidgets('first run keeps off the pill at the top of a phone held '
      'sideways, and scrolls to its last button', (tester) async {
    const insets = EdgeInsetsDirectional.only(top: 78);
    await _pump(
      tester,
      view: _empty,
      continueWatching: const [],
      preset: FormFactorPreset.phoneLandscape,
      insets: insets,
    );
    final state = find.byType(NfEmptyState);
    expect(tester.getTopLeft(state).dy, insets.top + 16);
    final last = _button('Go to Extensions');
    await tester.scrollUntilVisible(
      last,
      100,
      scrollable: find
          .byWidgetPredicate(
            (widget) => widget is Scrollable && widget.axis == Axis.vertical,
          )
          .first,
    );
    await tester.pump();
    expect(tester.getRect(last).bottom, lessThanOrEqualTo(390 - 16));
  });

  testWidgets('select says Select a provider to start watching, with Select '
      'provider, named and enabled, which calls the picker opener with the '
      'choice, and Go to Extensions', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      final home = await _pump(
        tester,
        view: _listed,
        continueWatching: const [],
      );
      expect(find.text('Select a provider to start watching'), findsOneWidget);
      expect(
        find.text(
          'Pick a provider to fill Home, or install one from Extensions.',
        ),
        findsOneWidget,
      );
      final select = _button(_l10n.selectProvider);
      expect(
        tester.getSemantics(select),
        isSemantics(
          label: _l10n.selectProvider,
          isButton: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      expect(_styleOf(tester, _l10n.selectProvider), NfButtonStyle.filled);
      expect(_stopOf(tester, _l10n.selectProvider), 'home-select-provider');
      await tester.tap(select);
      await tester.pump();
      expect(home.opener.choices, [const HomeUnchosen()]);
      await tester.tap(_button('Go to Extensions'));
      await tester.pump();
      expect(home.navigator.pages, [SettingsPage.extensions]);
      // The pill asks for a choice too, and is the header's stop.
      expect(_stops(tester), [
        'home-pill',
        'home-select-provider',
        'home-go-extensions',
      ]);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets("None with no Continue watching row says Nothing on Home, "
      'claims no choice, and offers Explore titles and Choose provider, which '
      "calls the picker opener; with Continue watching rows the None state "
      "isn't drawn", (tester) async {
    final home = await _pump(
      tester,
      choice: const HomeShowsNothing(),
      view: _listed,
      continueWatching: const [],
    );
    expect(find.text('Nothing on Home'), findsOneWidget);
    expect(
      find.text(
        'No provider is showing here. Choose one, or find something in '
        'Explore.',
      ),
      findsOneWidget,
    );
    // M16(a): None's copy claims no choice the person may never have made.
    expect(
      _shown(tester).where((text) => text.toLowerCase().contains('chose')),
      isEmpty,
    );
    expect(_styleOf(tester, 'Explore titles'), NfButtonStyle.filled);
    expect(_stopOf(tester, 'Explore titles'), 'home-explore-titles');
    expect(_stopOf(tester, 'Choose provider'), 'home-choose-provider');
    await tester.tap(_button('Explore titles'));
    await tester.pump();
    expect(home.navigator.tabs, [AppDestination.explore]);
    await tester.tap(_button('Choose provider'));
    await tester.pump();
    expect(home.opener.choices, [const HomeShowsNothing()]);

    // With Continue watching's rows, the rows alone (3E-9a draws them).
    await _pump(
      tester,
      choice: const HomeShowsNothing(),
      view: _listed,
      continueWatching: [continueItem()],
    );
    expect(find.text('Nothing on Home'), findsNothing);
    expect(_button('Explore titles'), findsNothing);
    expect(find.byType(NfEmptyState), findsNothing);
    // The pill still asks for a choice.
    expect(find.byType(NfPickerPill), findsOneWidget);
  });

  testWidgets('safe start says extensions are off for this launch, with no '
      'action and no pill', (tester) async {
    for (final choice in [
      const HomeUnchosen(),
      const HomeShowsNothing(),
      _chosen,
    ]) {
      await _pump(
        tester,
        choice: choice,
        view: _safeStart,
        continueWatching: const [],
      );
      expect(find.text(_offLine), findsOneWidget, reason: '$choice');
      expect(
        find.descendant(
          of: find.byType(HomeScreen),
          matching: find.byType(NfButton),
        ),
        findsNothing,
        reason: '$choice',
      );
      expect(find.byType(NfPickerPill), findsNothing, reason: '$choice');
      expect(_stops(tester), isEmpty, reason: '$choice');
    }
  });

  testWidgets('with every provider switched off Home says so, and leads to the '
      'extensions, whether one was chosen or not', (tester) async {
    for (final (choice, feed, stops) in [
      (const HomeUnchosen(), null, ['home-go-extensions']),
      (
        _chosen,
        HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
        ['home-pill', 'home-go-extensions'],
      ),
    ]) {
      final home = await _pump(
        tester,
        choice: choice,
        view: _allOff,
        feed: feed,
        continueWatching: const [],
      );
      expect(find.text('Your providers are switched off'), findsOneWidget);
      expect(find.text('Switch one on under Extensions.'), findsOneWidget);
      expect(_styleOf(tester, 'Go to Extensions'), NfButtonStyle.filled);
      expect(_stops(tester), stops, reason: '$choice, and no refresh');
      await tester.tap(_button('Go to Extensions'));
      await tester.pump();
      expect(home.navigator.pages, [SettingsPage.extensions]);
    }
  });

  testWidgets("a provider that isn't available is named, with Choose provider "
      'and Go to Extensions', (tester) async {
    final home = await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      feed: HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
      continueWatching: const [],
    );
    expect(find.text("Alpha isn't available"), findsOneWidget);
    expect(
      find.text(
        'It may have been removed or switched off, or it failed to load. '
        'Home keeps it chosen.',
      ),
      findsOneWidget,
    );
    expect(_styleOf(tester, 'Choose provider'), NfButtonStyle.filled);
    expect(_styleOf(tester, 'Go to Extensions'), NfButtonStyle.tonal);
    await tester.tap(_button('Choose provider'));
    await tester.pump();
    expect(home.opener.choices, [_chosen]);
    await tester.tap(_button('Go to Extensions'));
    await tester.pump();
    expect(home.navigator.pages, [SettingsPage.extensions]);
    expect(_stops(tester), [
      'home-pill',
      'home-choose-provider',
      'home-go-extensions',
    ]);

    // Refresh would have nobody to ask, so there is none where it otherwise is.
    await _pump(
      tester,
      preset: FormFactorPreset.desktop,
      insets: _chromeOf(FormFactorPreset.desktop),
      choice: _chosen,
      view: _listed,
      feed: HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
      continueWatching: const [],
    );
    expect(findStop('home-pill'), findsOneWidget);
    expect(findStop('home-refresh'), findsNothing);
    expect(findStop('home-search'), findsNothing);
  });

  testWidgets('an empty home names the provider, with Choose provider', (
    tester,
  ) async {
    final home = await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      feed: _bare(HomeFeedPhase.loaded),
      continueWatching: const [],
    );
    expect(find.text('Alpha has nothing to show'), findsOneWidget);
    expect(_styleOf(tester, 'Choose provider'), NfButtonStyle.filled);
    expect(_stops(tester), [
      'home-pill',
      'home-search',
      'home-choose-provider',
    ]);
    await tester.tap(_button('Choose provider'));
    await tester.pump();
    expect(home.opener.choices, [_chosen]);
  });

  testWidgets("a failure with nothing shown: offline says You're offline with "
      'Retry and Go to Downloads; a check names its host with Verify and '
      'Retry; another failure names the provider and its reason, with Retry '
      'and Choose provider', (tester) async {
    // Offline.
    var home = await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      feed: _bare(HomeFeedPhase.failed, failure: FailureReason.offline),
      continueWatching: const [],
    );
    expect(find.text("You're offline"), findsOneWidget);
    expect(_styleOf(tester, 'Retry'), NfButtonStyle.filled);
    expect(_styleOf(tester, 'Go to Downloads'), NfButtonStyle.tonal);
    expect(_button('Choose provider'), findsNothing);
    expect(_stops(tester), [
      'home-pill',
      'home-search',
      'home-retry',
      'home-go-downloads',
    ]);
    await tester.tap(_button('Retry'));
    await tester.pump();
    expect(home.feed.calls, ['retry']);
    // Downloads play with no network (plan 5A, 5A-R20).
    await tester.tap(_button('Go to Downloads'));
    await tester.pump();
    expect(home.navigator.libraryTabs, [LibraryTab.downloads]);
    expect(home.feed.calls, ['retry']);

    // A check, named by its host.
    home = await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      feed: _bare(
        HomeFeedPhase.failed,
        failure: FailureReason.needsCheck,
        checkHost: _host,
      ),
      continueWatching: const [],
    );
    expect(find.text('$_host needs a quick check'), findsOneWidget);
    expect(_styleOf(tester, 'Verify'), NfButtonStyle.filled);
    expect(_styleOf(tester, 'Retry'), NfButtonStyle.tonal);
    expect(_stops(tester), [
      'home-pill',
      'home-search',
      'home-verify',
      'home-retry',
    ]);
    await tester.tap(_button('Verify'));
    await tester.pump();
    expect(home.checks.verifyCalls, [_host]);
    await tester.tap(_button('Retry'));
    await tester.pump();
    expect(home.feed.calls, ['retry']);

    // Another failure: the provider and its reason's line.
    for (final (reason, line) in [
      (FailureReason.timeout, 'It took too long to answer'),
      (FailureReason.other, 'Something went wrong'),
      // A check with no host to verify is told as its reason.
      (FailureReason.needsCheck, 'Its site wants a check'),
    ]) {
      home = await _pump(
        tester,
        choice: _chosen,
        view: _listed,
        feed: _bare(HomeFeedPhase.failed, failure: reason),
        continueWatching: const [],
      );
      expect(find.text("Couldn't load Alpha"), findsOneWidget, reason: line);
      expect(find.text(line), findsOneWidget, reason: line);
      expect(_styleOf(tester, 'Retry'), NfButtonStyle.filled, reason: line);
      expect(_stops(tester), [
        'home-pill',
        'home-search',
        'home-retry',
        'home-choose-provider',
      ], reason: line);
      await tester.tap(_button('Retry'));
      await tester.tap(_button('Choose provider'));
      await tester.pump();
      expect(home.feed.calls, ['retry'], reason: line);
      expect(home.opener.choices, [_chosen], reason: line);
    }
  });

  testWidgets('a failure on a Wi-Fi that wants a sign-in says so, with Retry '
      'and Go to Downloads; offline, nobody is asked for one', (tester) async {
    final wifi = FakeSignInProbe()..wanted = true;
    Future<_Home> pump(FailureReason reason) => _pump(
      tester,
      choice: _chosen,
      view: _listed,
      feed: _bare(HomeFeedPhase.failed, failure: reason),
      continueWatching: const [],
      overrides: [signInProbeProvider.overrideWithValue(wifi)],
    );
    await pump(FailureReason.offline);
    await tester.pump();
    expect(wifi.asks, 0);
    expect(find.text("You're offline"), findsOneWidget);

    final home = await pump(FailureReason.other);
    await tester.pump();
    expect(wifi.asks, 1);
    expect(find.text('This Wi-Fi needs a sign-in'), findsOneWidget);
    expect(find.text("Couldn't load Alpha"), findsNothing);
    expect(_stops(tester), [
      'home-pill',
      'home-search',
      'home-retry.sign-in',
      'home-retry',
      'home-go-downloads',
    ]);
    await tester.tap(_button('Sign in to Wi-Fi'));
    await tester.pump();
    expect(wifi.opened, 1);
    await tester.tap(_button('Retry'));
    await tester.pump();
    expect(home.feed.calls, ['retry']);
  });

  testWidgets('a provider with nothing to show on such a Wi-Fi says so, and is '
      'asked again once the sign-in is done', (tester) async {
    final wifi = FakeSignInProbe()..wanted = true;
    final home = await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      feed: _bare(HomeFeedPhase.loaded),
      continueWatching: const [],
      overrides: [signInProbeProvider.overrideWithValue(wifi)],
    );
    await tester.pump();
    expect(find.text('This Wi-Fi needs a sign-in'), findsOneWidget);

    wifi.wanted = false;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(home.feed.calls, ['retry']);
  });

  // Plan 3H (Task 3H-6; Ruling 3H-10, M16): the synced row's rows show over
  // every body but loading, as Continue watching's do; None beside them, or
  // beside a slot reserved for them, draws no state.
  testWidgets('None with synced rows and no Continue watching shows the rows '
      "alone; with neither, None's state", (tester) async {
    final home = await _pump(
      tester,
      choice: const HomeShowsNothing(),
      view: _listed,
      continueWatching: const [],
      synced: _syncedList(),
    );
    await _land(tester);
    expect(_syncedRail, findsOneWidget);
    expect(find.text('Nothing on Home'), findsNothing);
    expect(_button('Explore titles'), findsNothing);
    expect(find.byType(NfEmptyState), findsNothing);
    // The pill still asks for a choice.
    expect(find.byType(NfPickerPill), findsOneWidget);
    // The list goes: None's state.
    home.synced.give(const SyncedSignedOut());
    await _land(tester);
    expect(_syncedRail, findsNothing);
    expect(find.text('Nothing on Home'), findsOneWidget);

    // With neither, signed out or a list of none: None's state, and no row.
    for (final synced in [const SyncedSignedOut(), _syncedList(const [])]) {
      final why = '$synced';
      await _pump(
        tester,
        choice: const HomeShowsNothing(),
        view: _listed,
        continueWatching: const [],
        synced: synced,
      );
      await _land(tester);
      expect(_syncedRail, findsNothing, reason: why);
      expect(find.text('Nothing on Home'), findsOneWidget, reason: why);
      expect(_button('Explore titles'), findsOneWidget, reason: why);
    }
  });

  testWidgets('None beside a reserved slot draws no state; the list landing '
      "with rows shows them alone, a TV's focus on home-synced.0; landing "
      "empty shows None's state, focus on Explore titles", (tester) async {
    // Home showed the row at its last showing, and the list is still to
    // come: the slot holds the skeleton's row, and None's state waits, its
    // entry the row's first card.
    Future<_Home> reserved(String why) async {
      final home = await _pump(
        tester,
        choice: const HomeShowsNothing(),
        view: _listed,
        continueWatching: const [],
        synced: const SyncedWaiting(),
        syncedExpected: true,
        preset: FormFactorPreset.tv,
      );
      await _land(tester);
      expect(find.byKey(_skeletonRow(0)), findsOneWidget, reason: why);
      expect(find.text('Nothing on Home'), findsNothing, reason: why);
      expect(_button('Explore titles'), findsNothing, reason: why);
      expect(find.byType(NfEmptyState), findsNothing, reason: why);
      expect(_entryStop(tester), 'home-synced.0', reason: why);
      expect(focusedStopId(), isNot('home-explore-titles'), reason: why);
      return home;
    }

    // The list lands with rows: they show alone, and InitialFocus takes the
    // first card as it mounts.
    var home = await reserved('rows');
    home.synced.give(_syncedList());
    await _land(tester);
    await tester.pumpAndSettle();
    expect(_syncedRail, findsOneWidget);
    expect(find.byKey(_skeletonRow(0)), findsNothing);
    expect(find.text('Nothing on Home'), findsNothing);
    expect(find.byType(NfEmptyState), findsNothing);
    expectFocus('home-synced.0');

    // It lands empty, or the feed signs out or fails: the slot goes, and
    // None's state shows, focus on Explore titles.
    for (final (why, landing) in [
      ('an empty list', _syncedList(const []) as SyncedProgressState),
      ('signed out', const SyncedSignedOut()),
      ('failed', const SyncedFailed()),
    ]) {
      home = await reserved(why);
      home.synced.give(landing);
      await _land(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(_skeletonRow(0)), findsNothing, reason: why);
      expect(_syncedRail, findsNothing, reason: why);
      expect(find.text('Nothing on Home'), findsOneWidget, reason: why);
      expect(_entryStop(tester), 'home-explore-titles', reason: why);
      expectFocus('home-explore-titles');
    }
  });

  testWidgets('under safe start the synced row stays above the off state', (
    tester,
  ) async {
    for (final choice in [
      const HomeUnchosen(),
      const HomeShowsNothing(),
      _chosen,
    ]) {
      final why = '$choice';
      await _pump(
        tester,
        choice: choice,
        view: _safeStart,
        continueWatching: const [],
        synced: _syncedList(),
      );
      await _land(tester);
      final off = find.text(_offLine);
      expect(off, findsOneWidget, reason: why);
      expect(_syncedRail, findsOneWidget, reason: why);
      expect(
        tester.getRect(_syncedRail).bottom,
        lessThanOrEqualTo(tester.getRect(off).top),
        reason: why,
      );
      expect(find.byType(NfPickerPill), findsNothing, reason: why);
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets("a failed provider's state sits under the synced row", (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final why = preset.name;
      await _pump(
        tester,
        choice: _chosen,
        view: _listed,
        feed: _bare(HomeFeedPhase.failed, failure: FailureReason.offline),
        continueWatching: const [],
        synced: _syncedList(),
        preset: preset,
      );
      await _land(tester);
      final state = find.text("You're offline");
      expect(state, findsOneWidget, reason: why);
      expect(_syncedRail, findsOneWidget, reason: why);
      expect(
        tester.getRect(_syncedRail).bottom,
        lessThanOrEqualTo(tester.getRect(state).top),
        reason: why,
      );
      expect(_button('Retry'), findsOneWidget, reason: why);
      expect(tester.takeException(), isNull, reason: why);
    }
  });

  testWidgets("loading is the static skeleton, the hero's box and three rows "
      "at NfRail.heightOf's extents, read as Loading, asking for no frame at "
      'rest', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final semantics = tester.ensureSemantics();
      try {
        await _pump(tester, preset: preset, view: _listed);
        final why = preset.name;
        final context = tester.element(find.byType(HomeScreen));
        final hero = tester.getRect(find.byKey(_skeletonHero));
        expect(hero.height, NfHero.heightOf(context), reason: why);
        // In the art's frame, as Explore's slot is (NfHero.artFrameOf;
        // Ruling 3F-77; Task 3F-11's re-review, N1).
        _expectHeroFrame(tester, tv: preset.isTv, why: why);
        final railHeight = NfRail.heightOf(
          context,
          art: NfRailArt.poster,
          captionLines: 1,
          end: NfRailEndKind.page,
          gap: context.nf.spacing.rowGap,
        );
        // The rows are the slots of the rails' own lazy list (Task 3E-7),
        // each built as it comes near the view: the page scrolls to each,
        // which is measured on the page. The first one's gap lies under the
        // hero's foot off a TV.
        var above = hero.bottom - heroFootOf(context);
        for (var row = 0; row < 3; row++) {
          final finder = find.byKey(_skeletonRow(row));
          await tester.dragUntilVisible(finder, _page, const Offset(0, -100));
          // Measured at rest, a drag's overscroll stretch gone.
          await tester.pumpAndSettle();
          final rect = tester
              .getRect(finder)
              .shift(Offset(0, _scrolled(tester)));
          expect(rect.height, railHeight, reason: '$why row $row');
          expect(rect.top, greaterThanOrEqualTo(above), reason: '$why $row');
          above = rect.bottom;
        }
        expect(
          find.byKey(_skeletonRow(3), skipOffstage: false),
          findsNothing,
          reason: why,
        );
        // Back at the page's top, as it first showed.
        tester.state<ScrollableState>(_page).position.jumpTo(0);
        await tester.pumpAndSettle();
        expect(find.byType(NfSpinner), findsNothing, reason: why);
        expect(find.byType(NfEmptyState), findsNothing, reason: why);
        expect(
          tester.getSemantics(find.byKey(const ValueKey('home.skeleton'))),
          isSemantics(label: 'Loading…', isLiveRegion: true),
          reason: why,
        );
        // Nothing moves at rest.
        expect(tester.hasRunningAnimations, isFalse, reason: why);
        expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
        await tester.binding.delayed(const Duration(seconds: 5));
        expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
      } finally {
        semantics.dispose();
      }
    }
    // A large window under 480 dp tall is no other (Ruling 3F-72, M1).
    await _pump(tester, preset: FormFactorPreset.desktop, view: _listed);
    tester.view.physicalSize =
        const Size(1440, 440) * FormFactorPreset.desktop.devicePixelRatio;
    await tester.pump();
    _expectHeroFrame(tester, tv: false, why: 'desktop at 1440 × 440');
  });

  testWidgets("the skeleton's hero box is as high as the hero that takes its "
      'place, on a sideways phone whose status bar, pill and 200 % text make '
      'the hero higher than its share of the window', (tester) async {
    const preset = FormFactorPreset.phoneLandscape;
    const bar = 47.0;
    tester.view.viewPadding = FakeViewPadding(
      top: bar * preset.devicePixelRatio,
    );
    tester.view.padding = FakeViewPadding(top: bar * preset.devicePixelRatio);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const window = Size(640, 360);
    Future<Rect> rectOf(Finder box, {HomeFeedState? feed}) async {
      await _pump(
        tester,
        preset: preset,
        // The shell's pill reaches 78 dp under the status bar, lower than the
        // provider's row.
        insets: const EdgeInsetsDirectional.only(top: bar + 78),
        choice: _chosen,
        view: _listed,
        feed: feed,
        continueWatching: feed == null ? null : const [],
      );
      tester.view.physicalSize = window * preset.devicePixelRatio;
      await tester.pump();
      expect(tester.takeException(), isNull);
      return tester.getRect(box);
    }

    final box = await rectOf(find.byKey(_skeletonHero));
    final hero = await rectOf(_rowsHero, feed: rowsFeed());
    // What lies over it, two title lines of 49, 10, the 48 dp buttons and 38
    // under them.
    expect(hero.height, bar + 78 + 2 * 49 + 10 + 48 + 38);
    expect(hero.height, greaterThan(window.height * 70 / 100));
    expect(box, hero);
  });

  testWidgets("on a TV the skeleton's card lies where the hero's art does, 76 "
      'dp down, clear of the rail, in both directions', (tester) async {
    for (final (locale, card) in const [
      (null, Rect.fromLTWH(88, 76, 824, 280)),
      (Locale('ar'), Rect.fromLTWH(48, 76, 824, 280)),
    ]) {
      for (final (box, feed) in [
        (_skeletonHero, null),
        (const ValueKey<String>('nf.hero.art'), rowsFeed()),
      ]) {
        await _pump(
          tester,
          preset: FormFactorPreset.tv,
          insets: _chromeOf(FormFactorPreset.tv),
          locale: locale,
          choice: _chosen,
          view: _listed,
          feed: feed,
          continueWatching: feed == null ? null : const [],
        );
        expect(
          tester.getRect(find.byKey(box)),
          rectMoreOrLessEquals(card),
          reason: '$locale $box',
        );
      }
    }
  });

  testWidgets("the header's status over rows: that Home loads is on Refresh "
      "itself, or on the pull's disc where there is none, and in no words; "
      'offline and update failed with Retry; a check with '
      'Verify and Retry; the line moves nothing below it', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      List<Rect>? below;
      for (final (phase, failure, host, line) in [
        (HomeFeedPhase.loaded, null, null, null),
        (HomeFeedPhase.waiting, null, null, null),
        (HomeFeedPhase.loading, null, null, null),
        (
          HomeFeedPhase.failed,
          FailureReason.offline,
          null,
          'Offline · showing saved titles',
        ),
        (
          HomeFeedPhase.failed,
          FailureReason.timeout,
          null,
          "Couldn't update · showing saved titles",
        ),
        (
          HomeFeedPhase.failed,
          FailureReason.other,
          null,
          "Couldn't update · showing saved titles",
        ),
        (
          HomeFeedPhase.failed,
          FailureReason.needsCheck,
          _host,
          '$_host needs a quick check',
        ),
      ]) {
        final why = '${preset.name} $phase $failure';
        final semantics = tester.ensureSemantics();
        try {
          final home = await _pump(
            tester,
            preset: preset,
            insets: _chromeOf(preset),
            choice: _chosen,
            view: _listed,
            feed: rowsFeed(phase: phase, failure: failure, checkHost: host),
            continueWatching: const [],
          );
          final loads = phase == HomeFeedPhase.loading;
          final upright = preset == FormFactorPreset.phonePortrait;
          expect(find.text('Loading…'), findsNothing, reason: why);
          expect(
            find.descendant(
              of: findStop('home-refresh'),
              matching: find.byType(NfSpinner),
            ),
            loads && !upright ? findsOneWidget : findsNothing,
            reason: why,
          );
          expect(
            find.byType(NfSpinner),
            loads && !upright ? findsOneWidget : findsNothing,
            reason: why,
          );
          if (preset != FormFactorPreset.tv) {
            expect(
              tester.widget<NfPullToRefresh>(find.byType(NfPullToRefresh)).busy,
              loads && upright,
              reason: why,
            );
          }
          expect(
            find.semantics.byLabel('Loading…'),
            loads ? isSemantics(isLiveRegion: true) : findsNothing,
            reason: '$why: a screen reader hears it once',
          );
          final verify = host != null;
          if (line == null) {
            expect(_ownStops(tester), [
              'home-pill',
              'home-search',
              if (preset != FormFactorPreset.phonePortrait) 'home-refresh',
            ], reason: why);
          } else {
            expect(find.text(line), findsOneWidget, reason: why);
            expect(
              tester.getSemantics(find.text(line)),
              isSemantics(isLiveRegion: true),
              reason: '$why: a live region reads the line',
            );
            expect(_ownStops(tester), [
              'home-pill',
              'home-search',
              if (preset != FormFactorPreset.phonePortrait) 'home-refresh',
              if (verify) 'home-status-verify',
              if (phase == HomeFeedPhase.failed) 'home-status-retry',
            ], reason: why);
            if (phase == HomeFeedPhase.failed) {
              await tester.tap(_button('Retry'));
              await tester.pump();
              expect(home.feed.calls, ['retry'], reason: why);
            }
            if (verify) {
              await tester.tap(_button('Verify'));
              await tester.pump();
              expect(home.checks.verifyCalls, [_host], reason: why);
            }
          }
          // The line takes no room: what lies under the header stays put,
          // the hero and every rail that is built, on screen or past it (Task
          // 3E-7): one at least, under a desktop's hero.
          final rects = [
            tester.getRect(_rowsHero),
            // Nor does a word of the hero.
            tester.getRect(find.byKey(const ValueKey<String>('nf.hero.title'))),
            for (final row in _builtRails(tester))
              tester.getRect(_rowsRail(row)),
          ];
          expect(rects, hasLength(greaterThan(2)), reason: why);
          below ??= rects;
          expect(rects, below, reason: why);
          expect(tester.takeException(), isNull, reason: why);
        } finally {
          semantics.dispose();
        }
      }
    }
  });

  testWidgets("the pill reads the provider's name, or Choose provider, is "
      'named and enabled, and calls the picker opener; an answer goes to '
      'HomeController.pick, a dismissal nowhere; under the status bar on a '
      'phone, in one pill with Refresh on the line of the shell\'s pill on a tablet '
      'and a desktop, at the keyline 28 dp from the top on a TV', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      // Named, and answered with another provider, then with None, then
      // dismissed.
      final beta = readyEntry('Beta');
      var home = await _pump(
        tester,
        choice: _chosen,
        view: _listed,
        feed: rowsFeed(),
        continueWatching: const [],
        answer: PickedProvider(beta),
      );
      final pill = find.byType(NfPickerPill);
      // The search sign stands in it too, with a press of its own.
      final name = findStop('home-pill');
      expect(tester.widget<NfPickerPill>(pill).label, 'Alpha');
      expect(tester.widget<NfPickerPill>(pill).stopId, 'home-pill');
      expect(
        tester.getSemantics(name),
        isSemantics(
          label: 'Alpha',
          isButton: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(name);
      await tester.pump();
      expect(home.opener.choices, [_chosen]);
      expect(home.choice.calls, ['choose ${beta.id}']);
      home.opener.answer = const PickedNothing();
      await tester.tap(name);
      await tester.pump();
      expect(home.choice.calls, ['choose ${beta.id}', 'chooseNothing']);
      // Each press hands the opener the choice it finds, and a dismissal
      // chooses nothing.
      await _land(tester);
      home.opener.answer = null;
      await tester.tap(name);
      await _land(tester);
      expect(home.opener.choices, [
        _chosen,
        HomeChosen(beta.id),
        const HomeShowsNothing(),
      ]);
      expect(home.choice.calls, ['choose ${beta.id}', 'chooseNothing']);

      // Choose provider, for nothing chosen.
      home = await _pump(tester, view: _listed, continueWatching: const []);
      expect(tester.widget<NfPickerPill>(pill).label, 'Choose provider');
      expect(
        tester.getSemantics(name),
        isSemantics(
          label: 'Choose provider',
          isButton: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(name);
      await tester.pump();
      expect(home.opener.choices, [const HomeUnchosen()]);
      expect(home.choice.calls, isEmpty, reason: 'a dismissal goes nowhere');
    } finally {
      semantics.dispose();
    }

    // Where it sits, over the rows' hero box.
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final why = preset.name;
      // A status bar of 24 dp off a TV, at the preset's density.
      final bar = preset.isTv ? 0.0 : 24.0;
      tester.view.viewPadding = FakeViewPadding(
        top: bar * preset.devicePixelRatio,
      );
      tester.view.padding = FakeViewPadding(top: bar * preset.devicePixelRatio);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      final insets = _chromeOf(preset);
      await _pump(
        tester,
        preset: preset,
        insets: insets,
        choice: _chosen,
        view: _listed,
        feed: rowsFeed(),
        continueWatching: const [],
      );
      final context = tester.element(find.byType(HomeScreen));
      final gutter = switch (preset) {
        FormFactorPreset.phonePortrait || FormFactorPreset.phoneLandscape => 20,
        FormFactorPreset.tabletPortrait => 32,
        _ => 48,
      };
      final at = tester.getRect(_provider);
      final hero = tester.getRect(_rowsHero);
      final width = tester.getSize(find.byType(HomeScreen)).width;
      // At the end of its line, on the page's own keyline.
      expect(at.right, width - gutter, reason: why);
      switch (preset) {
        case FormFactorPreset.tv:
          // 28 dp down, in a band of its own above the hero (plan 3S, decision
          // 9), clear of the ring round its card.
          expect(at.top, 28, reason: why);
          expect(hero.top, 76, reason: why);
          expect(at.bottom, lessThanOrEqualTo(hero.top - 5), reason: why);
        case FormFactorPreset.phonePortrait:
          // In the middle of the bar under the status bar, over the hero.
          expect(at.top, bar + 4, reason: why);
          expect(hero.top, 0, reason: why);
        default:
          // On the line of the shell's pill, over the hero: 52 dp high on a
          // sideways phone and a tablet and 56 on a desktop, to the foot of its
          // footprint.
          final pill = preset == FormFactorPreset.desktop ? 56 : 52;
          expect(at.center.dy, insets.top - pill / 2, reason: why);
          expect(hero.top, 0, reason: why);
      }
      // Refresh stands before it, but on an upright phone, where a finger pulls
      // and the wordmark takes the start.
      final refresh = findStop('home-refresh');
      if (preset == FormFactorPreset.phonePortrait) {
        expect(refresh, findsNothing, reason: why);
        final mark = tester.getRect(find.byType(Wordmark));
        expect(mark.left, gutter, reason: why);
        expect(mark.center.dy, at.center.dy, reason: why);
        expect(mark.right, lessThan(at.left), reason: why);
      } else {
        expect(find.byType(Wordmark), findsNothing, reason: why);
        // On a TV as a button of its own, else in one pill with the provider.
        final disc = tester.getRect(refresh);
        expect(
          disc.right,
          lessThanOrEqualTo(tester.getRect(findStop('home-pill')).left),
          reason: why,
        );
        expect(disc.center.dy, at.center.dy, reason: why);
        expect(
          at.contains(disc.center),
          preset != FormFactorPreset.tv,
          reason: why,
        );
      }
      expect(
        hero.height,
        NfHero.heightOf(
          context,
          contentTopInset: HomeHeaderLayout.of(context).contentTopInset,
        ),
        reason: '$why: the hero keeps its height',
      );
    }
  });

  testWidgets("over the hero's art, which starts at the window's top, the "
      "status's line stands on a see-through black, and the system's bar takes "
      'no tap', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletPortrait,
    ]) {
      // A status bar of 24 dp, at the preset's density.
      const bar = 24.0;
      tester.view.viewPadding = FakeViewPadding(
        top: bar * preset.devicePixelRatio,
      );
      tester.view.padding = FakeViewPadding(top: bar * preset.devicePixelRatio);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      for (final (failure, line) in [
        (null, null),
        (FailureReason.offline, 'Offline · showing saved titles'),
      ]) {
        final why = '${preset.name} ${failure?.name ?? 'no status'}';
        final home = await _pump(
          tester,
          preset: preset,
          insets: _chromeOf(preset),
          choice: _chosen,
          view: _listed,
          feed: rowsFeed(
            phase: failure == null
                ? HomeFeedPhase.loaded
                : HomeFeedPhase.failed,
            failure: failure,
          ),
          continueWatching: const [],
        );
        final tokens = tester.element(find.byType(HomeScreen)).nf;
        expect(tester.getRect(_rowsHero).top, 0, reason: why);
        // The bar over it takes no tap: one there, on the art, opens the title.
        final width = tester.getSize(find.byType(HomeScreen)).width;
        await tester.tapAt(Offset(width / 2, bar / 2));
        await tester.pump();
        expect(home.navigator.targets, hasLength(1), reason: why);
        // The status's line, while a status shows, and nothing under it in
        // the header.
        if (line == null) {
          expect(find.byKey(_line), findsNothing, reason: why);
        } else {
          // Over the art its words stand on a see-through black.
          final words = tester.widget<Text>(
            find.descendant(of: find.byKey(_line), matching: find.byType(Text)),
          );
          expect(words.data, line, reason: why);
          expect(words.style!.color, tokens.colors.text1, reason: why);
          expect(_lineGround(tester), NfOverArt.ground, reason: why);
        }
        expect(tester.takeException(), isNull, reason: why);
      }
    }
  });

  testWidgets("over the hero's art an upright phone's pill stands on a "
      "see-through black; the page's own pill has the navigation pill's ground "
      "on every other device but a TV, over art or not; the status's buttons "
      'stand on a see-through black off a TV; over the skeleton and on a TV all '
      'have their own look, and the line has no ground', (tester) async {
    Color? fillOf(WidgetTester tester, Finder control) =>
        (tester
                    .widget<DecoratedBox>(
                      find.descendant(
                        of: control,
                        matching: find.byKey(
                          const ValueKey<String>('nf.surface'),
                        ),
                      ),
                    )
                    .decoration
                as BoxDecoration)
            .color;
    HomeFeedState offline() =>
        rowsFeed(phase: HomeFeedPhase.failed, failure: FailureReason.offline);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (preset, scale) in const [
      (FormFactorPreset.phonePortrait, 1.0),
      (FormFactorPreset.phoneLandscape, 1.0),
      (FormFactorPreset.tabletPortrait, 1.0),
      (FormFactorPreset.tabletPortrait, 2.0),
      (FormFactorPreset.desktop, 1.0),
    ]) {
      final why = '${preset.name} at $scale';
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await _pump(
        tester,
        preset: preset,
        insets: _chromeOf(preset),
        choice: _chosen,
        view: _listed,
        feed: offline(),
        continueWatching: const [],
      );
      if (preset == FormFactorPreset.phonePortrait) {
        expect(
          fillOf(tester, find.byType(NfPickerPill)),
          NfOverArt.control,
          reason: why,
        );
      } else {
        // One ground for all of it, the kit's for a pill of navigation, and none of
        // their own.
        expect(find.byType(NfPickerPill), findsNothing, reason: why);
        final surface = find.byType(NfPagePill);
        expect(surface, findsOneWidget, reason: why);
        for (final stop in ['home-refresh', 'home-search', 'home-pill']) {
          expect(
            find.descendant(of: surface, matching: findStop(stop)),
            findsOneWidget,
            reason: '$why: $stop',
          );
          expect(
            find.descendant(
              of: findStop(stop),
              matching: find.byKey(const ValueKey<String>('nf.surface')),
            ),
            findsNothing,
            reason: '$why: $stop',
          );
        }
      }
      expect(fillOf(tester, _button('Retry')), NfOverArt.ground, reason: why);
      expect(tester.takeException(), isNull, reason: why);
    }
    // No art under the band: over the skeleton, and in a band of its own on a
    // TV.
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await _pump(tester, choice: _chosen, view: _listed);
    expect(find.byKey(_skeletonRow(0)), findsOneWidget);
    expect(find.byKey(_line), findsNothing, reason: 'loading');
    expect(fillOf(tester, find.byType(NfPickerPill))!.a, 1);
    await _pump(
      tester,
      preset: FormFactorPreset.tv,
      insets: _chromeOf(FormFactorPreset.tv),
      choice: _chosen,
      view: _listed,
      feed: offline(),
      continueWatching: const [],
    );
    expect(find.byType(NfHero), findsOneWidget);
    expect(_lineGround(tester)?.a ?? 0, 0);
    expect(fillOf(tester, find.byType(NfPickerPill))!.a, 1);
  });

  // Decision 9: over the real shell, whose pill the header's controls stand
  // beside or under, in the worst case for room: a long name and a check.
  testWidgets("the header's Refresh, provider pill and status lie clear of the "
      "shell's pill, of the hero's words, of each other and of the window's "
      'edges, at every window size, at 1× and 2× text and in both directions '
      '(plan 3S, decision 9)', (tester) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final longChosen = HomeChosen(_long.id);
    const long = AsyncData(HomeProviders([_long]));
    const phone = FormFactorPreset.phonePortrait;
    const sideways = FormFactorPreset.phoneLandscape;
    const tablet = FormFactorPreset.tabletPortrait;
    const desktop = FormFactorPreset.desktop;
    const none = EdgeInsets.zero;
    for (final (preset, size, cutout) in const [
      (phone, Size(320, 640), none),
      (phone, Size(390, 844), none),
      // Half of an upright phone's split screen.
      (sideways, Size(320, 300), none),
      (sideways, Size(390, 400), none),
      (sideways, Size(568, 320), none),
      (sideways, Size(640, 360), none),
      // The narrowest with a camera's hole, held either way.
      (sideways, Size(640, 360), EdgeInsets.only(left: 48)),
      (sideways, Size(640, 360), EdgeInsets.only(right: 48)),
      (sideways, Size(844, 390), none),
      (sideways, Size(932, 430), none),
      (tablet, Size(600, 960), none),
      (tablet, Size(744, 1133), none),
      (tablet, Size(960, 600), none),
      (tablet, Size(1194, 834), none),
      (desktop, Size(500, 700), none),
      (desktop, Size(1000, 600), none),
      (desktop, Size(1200, 700), none),
      (desktop, Size(1280, 520), none),
      (desktop, Size(1440, 900), none),
      (desktop, Size(1920, 1080), none),
    ]) {
      for (final (scale, direction) in const [
        (1.0, TextDirection.ltr),
        (1.0, TextDirection.rtl),
        (2.0, TextDirection.ltr),
      ]) {
        final why =
            '${preset.name} ${size.width}x${size.height} ${direction.name} '
            '$scale×, cutout ${cutout.left} and ${cutout.right}';
        final padding = FakeViewPadding(
          left: cutout.left * preset.devicePixelRatio,
          right: cutout.right * preset.devicePixelRatio,
        );
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await pumpRouterApp(
          tester,
          preset: preset,
          textDirection: direction,
          overrides: _routerOverrides(
            homeScreenOverrides(
              choice: longChosen,
              view: long,
              feed: rowsFeed(
                provider: _long,
                posters: false,
                phase: HomeFeedPhase.failed,
                failure: FailureReason.needsCheck,
                checkHost: _host,
              ),
              continueWatching: const [],
            ),
          ),
        );
        tester.view
          ..physicalSize = size * preset.devicePixelRatio
          ..padding = padding
          ..viewPadding = padding;
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: why);

        final l10n = lookupAppLocalizations(
          Locale(direction == TextDirection.rtl ? 'ar' : 'en'),
        );
        final pill = tester.getRect(_provider);
        final ownPill = find.byType(NfPagePill).evaluate().isNotEmpty;
        final parts = {
          'the pill': _provider,
          // It stands in the page's own pill where there is one.
          if (!ownPill) 'Refresh': findStop('home-refresh'),
          'the line': find.byKey(_line),
          'Verify': _button(l10n.clearanceVerify),
          'Retry': _button(l10n.retry),
          // Sideways the shell's gives way to the status, and in a split screen
          // to the header's own.
          'the wordmark': find.descendant(
            of: shellWordmarkOf(tester)?.opacity == 1
                ? find.byType(ShellWordmark)
                : find.byType(HomeHeader),
            matching: find.byType(Wordmark),
          ),
        };
        final rects = {
          for (final MapEntry(:key, :value) in parts.entries)
            if (value.evaluate().isNotEmpty) key: tester.getRect(value),
        };
        final others = {
          for (final key in const [
            'title',
            'meta',
            'actions',
            'queue',
            'discs',
          ])
            if (find.byKey(ValueKey<String>('nf.hero.$key')) case final finder
                when finder.evaluate().isNotEmpty)
              key: tester.getRect(finder),
          if (find.byType(NfTopPill) case final top
              when top.evaluate().isNotEmpty)
            "the shell's pill": tester.getRect(top).inflate(7.9),
        };
        if (find.byType(NfTopPill) case final top
            when top.evaluate().isNotEmpty) {
          // The hero's words and buttons may come close, but not under it.
          final shells = tester.getRect(top);
          for (final MapEntry(:key, :value) in others.entries) {
            if (key == "the shell's pill") continue;
            expect(
              value.deflate(.1).overlaps(shells),
              isFalse,
              reason: "$why: $key at $value and the shell's pill at $shells",
            );
          }
        }
        if (find.byType(NfTopPill) case final top
            when top.evaluate().isNotEmpty) {
          // What the page reckons the shell's pill leaves is what it leaves.
          final shells = tester.getRect(top);
          final before = shells.left - 8, after = size.width - shells.right - 8;
          final header = tester.element(find.byType(HomeHeader));
          final toRight = Directionality.of(header) == TextDirection.ltr;
          for (final (reckoned, left) in [
            (beforeTopPill(header), toRight ? before : after),
            (afterTopPill(header), toRight ? after : before),
          ]) {
            expect(reckoned, moreOrLessEquals(left, epsilon: .01), reason: why);
          }
        }
        final upright = size.width < 560;
        expect(ownPill, !upright, reason: why);
        // The name takes the room of a sign: Refresh stays where nothing pulls, else
        // Search has its place (home_search_sign_test.dart).
        expect(
          findStop('home-refresh'),
          preset == desktop ? findsOneWidget : findsNothing,
          reason: why,
        );
        if (preset != desktop) {
          expect(
            findStop('home-search'),
            upright ? findsNothing : findsOneWidget,
            reason: why,
          );
        }
        expect(
          rects.containsKey('the wordmark'),
          preset != sideways || upright,
          reason: why,
        );
        expect(rects, contains('Verify'), reason: why);
        final names = rects.keys.toList();
        for (final (i, name) in names.indexed) {
          final rect = rects[name]!;
          expect(
            [rect.left >= 12, rect.right <= size.width - 12, rect.top >= 0],
            [true, true, true],
            reason: '$why: $name at $rect',
          );
          for (final other in names.skip(i + 1)) {
            expect(
              rect.deflate(.1).overlaps(rects[other]!),
              isFalse,
              reason: '$why: $name and $other',
            );
          }
          for (final MapEntry(:key, :value) in others.entries) {
            expect(
              rect.deflate(.1).overlaps(value),
              isFalse,
              reason: '$why: $name at $rect and $key at $value',
            );
          }
        }
        // At the end of its line, and the name long enough to tell by.
        final side = direction == TextDirection.ltr
            ? cutout.right
            : cutout.left;
        expect(
          (direction == TextDirection.ltr
                  ? size.width - pill.right
                  : pill.left) -
              side,
          inInclusiveRange(20, 48),
          reason: why,
        );
        // From the smallest iPad's width on; in less room its signs stand alone,
        // with the name in the tooltip (page_pills_test).
        if (scale == 1 && preset != sideways && size.width >= 744) {
          expect(
            find.descendant(of: _provider, matching: find.text(_long.name)),
            findsOneWidget,
            reason: why,
          );
        }
      }
    }
  });

  testWidgets("on a low, wide window the status lies beside the hero's words, "
      'which keep every line: 960x600, as a small tablet on its side', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewPadding);
    for (final failure in [null, FailureReason.offline]) {
      await _pump(
        tester,
        preset: FormFactorPreset.tabletLandscape,
        insets: _chromeOf(FormFactorPreset.tabletLandscape),
        choice: _chosen,
        view: _listed,
        feed: rowsFeed(
          phase: failure == null ? HomeFeedPhase.loaded : HomeFeedPhase.failed,
          failure: failure,
        ),
        continueWatching: const [],
      );
      tester.view.physicalSize =
          const Size(960, 600) *
          FormFactorPreset.tabletLandscape.devicePixelRatio;
      await tester.pump();
      for (final key in ['title', 'meta']) {
        expect(
          find.byKey(ValueKey<String>('nf.hero.$key')),
          findsOneWidget,
          reason: '$key, ${failure?.name}',
        );
      }
      expect(
        find.byKey(_line),
        failure == null ? findsNothing : findsOneWidget,
      );
    }
  });

  testWidgets("a large tablet's status never lies on the hero's discs, nor in "
      'the room of its words or its queue, with a logo or without: the review '
      'of Tasks 3S-3 and 3S-4', (tester) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const preset = FormFactorPreset.tabletLandscape;
    for (final (window, scale) in const [
      (Size(1366, 688), 1.0),
      (Size(1366, 768), 1.5),
      (Size(1280, 720), 1.3),
      (Size(1280, 800), 1.0),
      (Size(1366, 1024), 1.3),
    ]) {
      final why = '$window at $scale';
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await pumpRouterApp(
        tester,
        preset: preset,
        overrides: _routerOverrides(
          homeScreenOverrides(
            choice: _chosen,
            view: _listed,
            feed: rowsFeed(
              posters: false,
              phase: HomeFeedPhase.failed,
              failure: FailureReason.offline,
            ),
            continueWatching: const [],
          ),
        ),
      );
      final bar = FakeViewPadding(top: 24 * preset.devicePixelRatio);
      tester.view
        ..physicalSize = window * preset.devicePixelRatio
        ..padding = bar
        ..viewPadding = bar;
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(HomeHeader));
      final header = HomeHeaderLayout.of(context);
      final retry = tester.getRect(_button('Retry'));
      final discs = find.byKey(const ValueKey<String>('nf.hero.discs'));
      expect(tester.getRect(discs).overlaps(retry), isFalse, reason: why);
      // As it is with slides that have a logo, or none.
      expect(
        header.statusTop + header.line,
        lessThanOrEqualTo(
          header.contentTopInset > header.statusTop
              ? header.contentTopInset
              : NfHero.clearEndOf(
                  context,
                  contentTopInset: header.contentTopInset,
                ).foot,
        ),
        reason: why,
      );
    }
  });

  testWidgets("in a desktop's least window the wordmark is its mark alone, so "
      "that the provider's name can be read beside Refresh", (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    const preset = FormFactorPreset.desktopNarrow;
    for (final (window, named) in const [
      (Size(360, 640), false),
      (Size(590, 700), true),
    ]) {
      final why = '$window';
      await _pump(
        tester,
        preset: preset,
        insets: _chromeOf(preset),
        choice: _chosen,
        view: _listed,
        feed: rowsFeed(),
        continueWatching: const [],
      );
      tester.view.physicalSize = window * preset.devicePixelRatio;
      await tester.pump();
      expect(tester.takeException(), isNull, reason: why);
      expect(
        find.text('SkyStream'),
        named ? findsOneWidget : findsNothing,
        reason: why,
      );
      expect(findStop('home-refresh'), findsOneWidget, reason: why);
      final pill = find.byType(NfPickerPill);
      expect(
        tester.getSize(pill).width,
        greaterThanOrEqualTo(
          NfPickerPill.widthOf(tester.element(pill), 'Alpha') - .1,
        ),
        reason: why,
      );
      final semantics = tester.ensureSemantics();
      expect(
        tester.getSemantics(find.byType(Wordmark)),
        isSemantics(label: 'SkyStream', isHeader: true),
        reason: why,
      );
      semantics.dispose();
    }
  });

  testWidgets("an upright phone's wordmark reads over any art, keeps its size "
      "in large text, and is heard as the app's name", (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();
    Size? size;
    for (final scale in [1.0, 2.0]) {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await _pump(
        tester,
        insets: _chromeOf(FormFactorPreset.phonePortrait),
        choice: _chosen,
        view: _listed,
        feed: rowsFeed(),
        continueWatching: const [],
      );
      final mark = tester.getRect(find.byType(Wordmark));
      expect(mark.size, size ??= mark.size);
      // The hero has a shade down to its foot, on which text-1 reads on any
      // picture (headers_over_art_test).
      final name = find.text('SkyStream');
      expect(
        tester.widget<Text>(name).style!.color,
        tester.element(find.byType(HomeScreen)).nf.colors.text1,
      );
      expect(
        tester.widget<NfHero>(find.byType(NfHero)).wordsAboveFoot,
        greaterThanOrEqualTo(tester.getRect(name).bottom - .01),
      );
      expect(
        tester.getSemantics(find.byType(Wordmark)),
        isSemantics(label: 'SkyStream', isHeader: true),
      );
    }
    semantics.dispose();
  });

  testWidgets(
    "in large text an upright phone's wordmark gives its name for the "
    "provider's: no pill that says Choose provider is cut",
    (tester) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final semantics = tester.ensureSemantics();
      for (final width in [360.0, 402.0]) {
        for (final (scale, code) in [
          (1.0, 'en'),
          (2.0, 'en'),
          // The tests have no font for it, and the boxes in its place are wider
          // than its letters: more than a narrower phone holds.
          if (width > 400) (2.0, 'hi'),
        ]) {
          final why = '$width, x$scale, $code';
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await _pump(
            tester,
            insets: _chromeOf(FormFactorPreset.phonePortrait),
            choice: const HomeUnchosen(),
            view: _listed,
            continueWatching: const [],
            locale: Locale(code),
          );
          tester.view.physicalSize =
              Size(width, 800) * tester.view.devicePixelRatio;
          await tester.pump();
          expect(tester.takeException(), isNull, reason: why);
          final pill = find.byType(NfPickerPill);
          final name = tester.widget<NfPickerPill>(pill).label;
          expect(
            tester
                .renderObject<RenderParagraph>(
                  find.descendant(of: pill, matching: find.text(name)),
                )
                .didExceedMaxLines,
            isFalse,
            reason: why,
          );
          if (scale == 1) {
            expect(find.text('SkyStream'), findsOneWidget, reason: why);
          } else if (code == 'en') {
            expect(find.text('SkyStream'), findsNothing, reason: why);
          }
          expect(
            tester.getSemantics(find.byType(Wordmark)),
            isSemantics(label: 'SkyStream', isHeader: true),
            reason: why,
          );
          expect(
            tester
                .getRect(find.byType(Wordmark))
                .overlaps(tester.getRect(pill)),
            isFalse,
            reason: why,
          );
        }
      }
      semantics.dispose();
    },
  );

  testWidgets('a pull down by finger asks for Home again, its disc out from '
      'under the header till the answer is there, with no word beside it; a TV has '
      'none (plan 3S, decision 14)', (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
      FormFactorPreset.tabletPortrait,
      FormFactorPreset.tv,
    ]) {
      final why = preset.name;
      final home = await _pump(
        tester,
        preset: preset,
        facts: preset == FormFactorPreset.tv ? tvMidFacts : homePhoneFacts,
        insets: _chromeOf(preset),
        choice: _chosen,
        view: _listed,
        feed: rowsFeed(),
        continueWatching: const [],
      );
      final pull = find.byType(NfPullToRefresh);
      if (preset == FormFactorPreset.tv) {
        expect(pull, findsNothing, reason: why);
        continue;
      }
      final answer = home.feed.holdRefresh();
      final size = tester.view.physicalSize / tester.view.devicePixelRatio;
      final finger = await tester.startGesture(size.center(Offset.zero));
      for (var step = 0; step < 12; step++) {
        await finger.moveBy(Offset(0, size.height / 24));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await finger.up();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(home.feed.calls, ['refresh'], reason: why);
      // One sign is enough: Refresh doesn't turn as well (30 December 2026).
      expect(find.byType(NfSpinner), findsNothing, reason: why);
      final word = find.bySemanticsLabel('Loading…');
      expect(find.text('Loading…'), findsNothing, reason: why);
      expect(word, findsOneWidget, reason: '$why: said once, on the disc');
      expect(
        tester.getRect(word).top,
        greaterThanOrEqualTo(tester.getRect(findStop('home-pill')).bottom),
        reason: why,
      );
      answer.complete();
      await tester.pumpAndSettle();
      expect(word, findsNothing, reason: why);
      home.feed.calls.clear();
    }
  });

  testWidgets('Refresh shows while a provider is chosen, and asks the '
      'controller for Home again', (tester) async {
    final semantics = tester.ensureSemantics();
    const desktop = FormFactorPreset.desktop;
    final home = await _pump(
      tester,
      preset: desktop,
      insets: _chromeOf(desktop),
      choice: _chosen,
      view: _listed,
      feed: rowsFeed(),
      continueWatching: const [],
    );
    final refresh = findStop('home-refresh');
    expect(
      tester.getSemantics(refresh),
      isSemantics(label: 'Refresh', isButton: true, hasTapAction: true),
    );
    final answer = home.feed.holdRefresh();
    final glyph = tester.getCenter(find.byIcon(NfIcons.refresh));
    await tester.tap(refresh);
    await tester.pump();
    expect(home.feed.calls, ['refresh']);
    // The button is the loader (the owner, 29 December 2026).
    final spinner = find.descendant(
      of: refresh,
      matching: find.byType(NfSpinner),
    );
    expect(tester.getCenter(spinner), glyph);
    expect(find.byIcon(NfIcons.refresh), findsNothing);
    expect(find.text('Loading…'), findsNothing);
    expect(
      find.semantics.byLabel('Loading…'),
      isSemantics(isLiveRegion: true),
      reason: 'heard once',
    );
    await tester.tap(refresh);
    await tester.pump(const Duration(seconds: 3));
    expect(home.feed.calls, ['refresh'], reason: 'while it turns');
    expect(spinner, findsOneWidget);
    answer.complete();
    await tester.pumpAndSettle();
    expect(spinner, findsNothing);
    expect(find.byIcon(NfIcons.refresh), findsOneWidget);
    expect(find.semantics.byLabel('Loading…'), findsNothing);
    // One that is done at once turns all the way round.
    await tester.tap(refresh);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(spinner, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 150));
    expect(spinner, findsNothing);
    // Nothing chosen, nobody to ask.
    await _pump(
      tester,
      preset: desktop,
      insets: _chromeOf(desktop),
      view: _listed,
      continueWatching: const [],
    );
    expect(_provider, findsOneWidget);
    expect(refresh, findsNothing);
    semantics.dispose();
  });

  testWidgets(
    'Refresh and a pull ask the other devices too, and turn until both are through',
    (tester) async {
      for (final pulled in [false, true]) {
        final through = Completer<void>();
        var asked = 0;
        final sync = _HeldSync(through, () => asked++);
        final home = await _pump(
          tester,
          preset: FormFactorPreset.tabletPortrait,
          insets: _chromeOf(FormFactorPreset.tabletPortrait),
          choice: _chosen,
          view: _listed,
          feed: rowsFeed(),
          continueWatching: const [],
          overrides: [syncProvider.overrideWith(() => sync)],
        );
        ProviderScope.containerOf(tester.element(find.byType(HomeScreen)))
            .read(syncProvider);
        if (pulled) {
          final finger = await tester.startGesture(const Offset(400, 500));
          for (var step = 0; step < 10; step++) {
            await finger.moveBy(const Offset(0, 30));
            await tester.pump(const Duration(milliseconds: 16));
          }
          await finger.up();
        } else {
          await tester.tap(findStop('home-refresh'));
        }
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        expect(home.feed.calls, ['refresh']);
        expect(asked, 1);
        final word = find.semantics.byLabel('Loading…');
        expect(
          find.byType(NfSpinner),
          pulled ? findsNothing : findsOneWidget,
          reason: 'the sync runs: on Refresh, or on the disc of the pull',
        );
        expect(word, findsOne);
        // Whoever asks again waits for the same.
        await tester.tap(findStop('home-refresh'));
        await tester.pump();
        expect([home.feed.calls.length, asked], [1, 1]);
        through.complete();
        await tester.pumpAndSettle();
        expect(find.byType(NfSpinner), findsNothing);
        expect(word, findsNothing);
      }
    },
    semanticsEnabled: true,
  );

  testWidgets(
    'the header is entered on the provider pill though Refresh stands before '
    'it, and Down from it reaches the hero under it: on a phone and a desktop '
    'by keyboard, on a TV by remote (plan 3S, decision 13)',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.phoneLandscape,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        final home = await _pump(
          tester,
          preset: preset,
          insets: _chromeOf(preset),
          choice: _chosen,
          view: _listed,
          feed: rowsFeed(),
          continueWatching: const [],
        );
        final why = preset.name;
        Future<String?> after(String keys) async {
          await press(tester, keys);
          await tester.pump();
          return focusedStopId();
        }

        _focusOn(tester, 'home-hero.art');
        await tester.pump();
        expect(await after('U'), 'home-pill', reason: '$why: Up');
        expect(
          await after('D'),
          startsWith('home-hero.'),
          reason: '$why: Down from the pill',
        );
        _focusOn(tester, 'home-pill');
        await tester.pump();
        if (preset != FormFactorPreset.phonePortrait) {
          expect(await after('L'), 'home-search', reason: why);
          expect(await after('L'), 'home-refresh', reason: why);
          expect(
            await after('D'),
            startsWith('home-hero.'),
            reason: '$why: Down from Refresh',
          );
          // Tab goes as one reads.
          _focusOn(tester, 'home-refresh');
          for (final stop in ['home-search', 'home-pill']) {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
            expect(focusedStopId(), stop, reason: '$why: Tab');
          }
        }
        // A status on a line of its own is one press on the way.
        home.feed.emit(
          rowsFeed(phase: HomeFeedPhase.failed, failure: FailureReason.offline),
        );
        await tester.pump();
        await tester.pump();
        expect(findStop('home-status-retry'), findsOneWidget, reason: why);
        _focusOn(tester, 'home-pill');
        await tester.pump();
        final first = await after('D');
        if (preset == FormFactorPreset.desktop) {
          expect(first, 'home-status-retry', reason: why);
        }
        expect(
          first == 'home-status-retry' ? await after('D') : first,
          startsWith('home-hero.'),
          reason: '$why: Down past the status, by way of $first',
        );
      }
    },
  );

  // Ruling 3E-50 (M1), turned round by plan 3S, decision 9: the status starts
  // the line whose end Refresh and the provider pill take, in the room the
  // shell's centred pill leaves. The test's fonts draw Devanagari and Kannada
  // as squares, wider than a device draws them, so hi and kn run out of room at
  // sizes a device wouldn't.
  testWidgets(
    "in phone landscape the header's status starts the pill's line, "
    "clear of the hero's words and of the shell's top pill, its buttons whole "
    'and working and its text heard whole, at 1×, 1.3× and 2× text, in en, '
    'hi, kn and ar, right to left mirrored; where its buttons '
    "can't fit there whole, a check has Verify alone, Refresh on the same "
    'line doing what Retry does (Rulings 3E-50 and 3E-55(d))',
    (tester) async {
      final alone = <String>[];
      final semantics = tester.ensureSemantics();
      try {
        for (final scale in [1.0, 1.3, 2.0]) {
          for (final locale in const [
            Locale('en'),
            Locale('hi'),
            Locale('kn'),
            Locale('ar'),
          ]) {
            final l10n = lookupAppLocalizations(locale);
            for (final (failure, host, line) in [
              (FailureReason.offline, null, l10n.homeOfflineSaved),
              (FailureReason.timeout, null, l10n.homeUpdateFailedSaved),
              (FailureReason.needsCheck, _host, l10n.checkLineNeedsYou(_host)),
            ]) {
              final why = '$scale× ${locale.languageCode} ${failure.name}';
              final home = await _pumpLandscapeStatus(
                tester,
                scale: scale,
                locale: locale,
                failure: failure,
                host: host,
              );
              final width =
                  tester.view.physicalSize.width / tester.view.devicePixelRatio;
              // Each box's edges from the page's start, in the reading
              // direction: Arabic's from the right.
              final rtl = locale.languageCode == 'ar';
              double startOf(Rect rect) => rtl ? width - rect.right : rect.left;
              double endOf(Rect rect) => rtl ? width - rect.left : rect.right;
              final pill = tester.getRect(_provider);
              final margin = width - endOf(pill);
              // What the shell's centred pill leaves at the start, 8 dp of air
              // beside it.
              final besideShell =
                  width / 2 - _landscapeTopPillWidth(tester) / 2 - 8;
              final room = besideShell - margin;
              double wants(String label) => NfButton.widthOf(
                tester.element(_provider),
                label,
                size: NfButtonSize.s,
              );
              final both =
                  wants(l10n.retry) +
                  (host == null ? 0 : wants(l10n.clearanceVerify) + 8);
              final retries = both <= room;
              if (!retries) alone.add(why);
              final buttons = {
                if (host != null)
                  l10n.clearanceVerify: _button(l10n.clearanceVerify),
                if (retries) l10n.retry: _button(l10n.retry),
              };
              expect(
                _button(l10n.retry),
                retries ? findsOneWidget : findsNothing,
                reason: why,
              );
              expect(findStop('home-refresh'), findsOneWidget, reason: why);
              final words = find.byKey(_line);
              final parts = [
                if (words.evaluate().isNotEmpty) tester.getRect(words),
                for (final button in buttons.values) tester.getRect(button),
              ];
              expect(
                parts.map(startOf).reduce(math.min),
                moreOrLessEquals(margin, epsilon: .01),
                reason: why,
              );
              for (final part in parts) {
                expect(
                  part.center.dy,
                  moreOrLessEquals(pill.center.dy, epsilon: .51),
                  reason: why,
                );
                expect(
                  endOf(part),
                  lessThanOrEqualTo(besideShell + 0.01),
                  reason: why,
                );
                expect(
                  part.overlaps(
                    tester.getRect(
                      find.byKey(const ValueKey<String>('nf.hero.title')),
                    ),
                  ),
                  isFalse,
                  reason: why,
                );
              }
              // Its buttons whole: their labels on one line, nothing cut.
              for (final MapEntry(key: label, value: button)
                  in buttons.entries) {
                expect(
                  tester
                      .renderObject<RenderParagraph>(
                        find.descendant(of: button, matching: find.text(label)),
                      )
                      .didExceedMaxLines,
                  isFalse,
                  reason: '$why: $label',
                );
              }
              // Heard whole, in its live region: a node of the semantics tree
              // itself, which keeps no node without room.
              _expectHeard(line, why);
              // And they work.
              if (retries) {
                await tester.tap(buttons[l10n.retry]!);
                await tester.pump();
                expect(home.feed.calls, ['retry'], reason: why);
              }
              if (host != null) {
                await tester.tap(buttons[l10n.clearanceVerify]!);
                await tester.pump();
                expect(home.checks.verifyCalls, [_host], reason: why);
              }
              expect(tester.takeException(), isNull, reason: why);
            }
          }
        }
        // English has both at every size.
        expect(alone.where((why) => why.contains(' en ')), isEmpty);
        expect(alone, isNotEmpty, reason: 'the case is met');
      } finally {
        semantics.dispose();
      }
    },
  );

  // Ruling 3E-59(b) (M10): the three em are measured in the text's own room,
  // the line's room less its ground's 12 dp at each side.
  testWidgets("in phone landscape the status's line is drawn only when its "
      "text's own room holds three em of it: below that the line shows the "
      'buttons alone, no empty stadium, and the text is heard whole; just '
      'above, it is drawn, cut (Rulings 3E-55(c) and 3E-59(b))', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      // The least room, in em, that shows the text, and the most that doesn't.
      var least = double.infinity, most = 0.0;
      for (final (scale, locale, failure, host) in [
        // A check's buttons leave its text less than three em.
        (2.0, const Locale('en'), FailureReason.needsCheck, _host),
        (1.4, const Locale('en'), FailureReason.needsCheck, _host),
        // Beside the pill for fingers (plan 7C) its two buttons don't fit: it has
        // Verify alone, and the text has Retry's room.
        (1.0, const Locale('kn'), FailureReason.needsCheck, _host),
        // From more than three em to less, in small steps.
        for (final scale in [1.15, 1.2, 1.25, 1.3, 1.35, 1.4, 1.5])
          for (final language in ['hi', 'kn'])
            (scale, Locale(language), FailureReason.offline, null),
      ]) {
        final l10n = lookupAppLocalizations(locale);
        final line = host == null
            ? l10n.homeOfflineSaved
            : l10n.checkLineNeedsYou(host);
        final why = '$scale× ${locale.languageCode} ${failure.name}';
        await _pumpLandscapeStatus(
          tester,
          scale: scale,
          locale: locale,
          failure: failure,
          host: host,
        );
        final width =
            tester.view.physicalSize.width / tester.view.devicePixelRatio;
        final besideShell = width / 2 - _landscapeTopPillWidth(tester) / 2 - 8;
        final buttons = [
          for (final label in [
            if (host != null) l10n.clearanceVerify,
            l10n.retry,
          ])
            if (_button(label).evaluate().isNotEmpty)
              tester.getSize(_button(label)).width,
        ];
        final text =
            besideShell -
            20 -
            buttons.reduce((a, b) => a + b) -
            8 * buttons.length -
            2 * 12;
        final body = tester.element(find.byType(HomeScreen)).nf.typography.body;
        final room = text / (body.fontSize! * scale);
        final drawn = room >= 3;
        if (drawn) {
          least = math.min(least, room);
        } else {
          most = math.max(most, room);
        }
        expect(
          find.byKey(_line),
          drawn ? findsOneWidget : findsNothing,
          reason: '$why: a room of $room em for the text',
        );
        if (drawn) {
          expect(
            tester
                .renderObject<RenderParagraph>(find.text(line))
                .didExceedMaxLines,
            isTrue,
            reason: '$why: cut',
          );
        }
        _expectHeard(line, why);
        expect(tester.takeException(), isNull, reason: why);
      }
      expect(least, lessThan(3.4), reason: 'just enough was looked at');
      expect(most, greaterThan(2.4), reason: 'and just too little');
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('TV: first focus is each state\'s primary: Add repository, '
      'Select provider, Explore titles, Choose provider, Verify, Retry; under '
      'safe start it parks on the rail\'s item', (tester) async {
    for (final (name, choice, view, feed, stop)
        in <
          (
            String,
            HomeChoiceState,
            AsyncValue<HomeProviders>,
            HomeFeedState?,
            String,
          )
        >[
          (
            'first run',
            const HomeUnchosen(),
            _empty,
            null,
            'home-add-repository',
          ),
          (
            'all off',
            const HomeUnchosen(),
            _allOff,
            null,
            'home-go-extensions',
          ),
          (
            'select',
            const HomeUnchosen(),
            _listed,
            null,
            'home-select-provider',
          ),
          (
            'None',
            const HomeShowsNothing(),
            _listed,
            null,
            'home-explore-titles',
          ),
          (
            'unavailable',
            _chosen,
            _listed,
            HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
            'home-choose-provider',
          ),
          (
            'empty',
            _chosen,
            _listed,
            _bare(HomeFeedPhase.loaded),
            'home-choose-provider',
          ),
          (
            'a check',
            _chosen,
            _listed,
            _bare(
              HomeFeedPhase.failed,
              failure: FailureReason.needsCheck,
              checkHost: _host,
            ),
            'home-verify',
          ),
          (
            'offline',
            _chosen,
            _listed,
            _bare(HomeFeedPhase.failed, failure: FailureReason.offline),
            'home-retry',
          ),
          (
            'another failure',
            _chosen,
            _listed,
            _bare(HomeFeedPhase.failed, failure: FailureReason.timeout),
            'home-retry',
          ),
          ('safe start', _chosen, _safeStart, null, 'rail.home'),
        ]) {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        overrides: _routerOverrides(
          homeScreenOverrides(
            choice: choice,
            view: view,
            feed: feed,
            continueWatching: const [],
          ),
        ),
      );
      expect(app.location, '/home', reason: name);
      expect(find.byType(HomeScreen), findsOneWidget, reason: name);
      expectFocus(stop);
    }
  });

  testWidgets('TV, a provider chosen: Home loads first, the pill its one '
      'stop, then a state lands, and first focus goes to its primary and '
      'stays: Choose provider, Retry, Verify, Retry (Ruling 3E-38, I1)', (
    tester,
  ) async {
    for (final (name, landed, stop) in <(String, HomeFeedState, String)>[
      (
        'unavailable',
        HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
        'home-choose-provider',
      ),
      (
        'offline',
        _bare(HomeFeedPhase.failed, failure: FailureReason.offline),
        'home-retry',
      ),
      (
        'a check',
        _bare(
          HomeFeedPhase.failed,
          failure: FailureReason.needsCheck,
          checkHost: _host,
        ),
        'home-verify',
      ),
      (
        'another failure',
        _bare(HomeFeedPhase.failed, failure: FailureReason.timeout),
        'home-retry',
      ),
    ]) {
      // The feed restoring and Continue watching not known yet: the skeleton,
      // with the named pill, which the shell's entry takes as Home's one
      // stop while the hero's art isn't there.
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        overrides: _routerOverrides(
          homeScreenOverrides(choice: _chosen, view: _listed),
        ),
      );
      expect(find.byKey(_skeletonHero), findsOneWidget, reason: name);
      expectFocus('home-pill');
      final seen = <String?>[];
      void note() {
        final id = focusedStopId();
        if (seen.isEmpty || seen.last != id) seen.add(id);
      }

      FocusManager.instance.addListener(note);
      addTearDown(() => FocusManager.instance.removeListener(note));
      (app.container.read(
        continueWatchingProvider.notifier,
      ) as FixedContinueWatching).give(const []);
      (app.container.read(homeFeedProvider.notifier) as FixedHomeFeed).emit(
        landed,
      );
      await _land(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(_skeletonHero), findsNothing, reason: name);
      // Straight to the primary, and never back to the pill.
      expect(seen, [stop], reason: name);
      await tester.pump(const Duration(seconds: 2));
      expectFocus(stop);
      FocusManager.instance.removeListener(note);
    }
  });

  // The chosen provider is off while its extension still loads. Then that is
  // there, and nothing else is on.
  testWidgets("TV: once nothing is left to choose, the focus goes from Choose "
      'provider to Go to Extensions', (tester) async {
    final views = StreamController<HomeProviders>();
    addTearDown(views.close);
    views.add(_listed.value);
    await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      overrides: _routerOverrides(
        homeScreenOverrides(
          choice: _chosen,
          views: views.stream,
          feed: HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
          continueWatching: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expectFocus('home-choose-provider');
    views.add(_allOff.value);
    await _land(tester);
    await tester.pumpAndSettle();
    expect(find.text('Your providers are switched off'), findsOneWidget);
    expect(_button('Choose provider'), findsNothing);
    expectFocus('home-go-extensions');
  });

  // Switched off, then to Extensions with Home's own button, and back by its
  // section, the rail and Home's item. The button pressed takes the focus while
  // it is there; else what Home shows now does.
  for (final (what, view, feed, stop, choose) in [
    ('everything is still off', _allOff, null, 'home-go-extensions', 0),
    ('only another one is on', _listed, null, 'home-go-extensions', 1),
    (
      'the chosen one is on again',
      _listed,
      rowsFeed(posters: false),
      'home-hero.art',
      0,
    ),
  ]) {
    testWidgets('TV: back from Extensions, $what', (tester) async {
      final views = StreamController<HomeProviders>();
      addTearDown(views.close);
      views.add(_allOff.value);
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        overrides: _routerOverrides(
          homeScreenOverrides(
            choice: _chosen,
            views: views.stream,
            feed: HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
            continueWatching: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expectFocus('home-go-extensions');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(app.location, startsWith('/settings'));

      views.add(view.value);
      if (feed != null) {
        (app.container.read(homeFeedProvider.notifier) as FixedHomeFeed).emit(
          feed,
        );
      }
      final way = <String?>[];
      while (app.location != '/home' && way.length < 5) {
        await press(tester, 'B');
        await tester.pumpAndSettle();
        way.add(focusedStopId());
      }
      expect(way.last, 'rail.home', reason: '$way');
      await _land(tester);
      await tester.pumpAndSettle();
      await press(tester, 'R');
      await tester.pumpAndSettle();
      expectFocus(stop);
      expect(findStop('home-choose-provider'), findsNWidgets(choose));
    });
  }

  test("homeEntryStopOf gives a remembered card past its rail's end that "
      "rail's first card, and each body's first stop", () {
    final rows = HomeViewState(
      body: HomeRowsBody(
        providerId: alphaBase.id,
        name: 'Alpha',
        hero: const HomeHero(sectionKey: 'Section 1', items: []),
        rails: [_rail('Section 1', 30), _rail('Section 2', 3)],
      ),
      pill: const HomePillNamed('Alpha'),
      continueWatching: [continueItem(at: 1), continueItem(at: 2)],
    );
    // A card past its rail's end: that rail's first card. A rail shows 20 of
    // its cards (kHomeRailMaxItems), and Continue watching all of its.
    for (final (remembered, stop) in [
      ('home-row.0.20', 'home-row.0.0'),
      ('home-row.0.25', 'home-row.0.0'),
      ('home-row.1.3', 'home-row.1.0'),
      ('home-row.1.7', 'home-row.1.0'),
      ('home-continue.2', 'home-continue.0'),
      ('home-continue.9', 'home-continue.0'),
    ]) {
      expect(
        homeEntryStopOf(rows, remembered: remembered),
        stop,
        reason: remembered,
      );
    }
    // A card still there is InitialFocus's to bring back, and anything else
    // leaves the body's own first stop: the hero's art over rows.
    for (final remembered in [
      null,
      'home-row.0.19',
      'home-row.1.2',
      'home-continue.1',
      'home-row.2.0',
      'home-row.1.end',
      'home-pill',
      'home-hero.play',
    ]) {
      expect(
        homeEntryStopOf(rows, remembered: remembered),
        'home-hero.art',
        reason: '$remembered',
      );
    }

    // Each body's first stop.
    const noRows = <ContinueWatchingItem>[];
    for (final (name, body, continueWatching, stop) in [
      ('loading', const HomeLoadingBody(), noRows, 'home-hero.art'),
      ('first run', const HomeFirstRunBody(), noRows, 'home-add-repository'),
      ('all off', const HomeAllOffBody(), noRows, 'home-go-extensions'),
      ('select', const HomeSelectBody(), noRows, 'home-select-provider'),
      ('None', const HomeNothingBody(), noRows, 'home-explore-titles'),
      ('no page', const HomeNoPageBody(), noRows, 'home-explore-titles'),
      (
        'no page with Continue watching',
        const HomeNoPageBody(),
        [continueItem()],
        'home-continue.0',
      ),
      (
        'None with Continue watching',
        const HomeNothingBody(),
        [continueItem()],
        'home-continue.0',
      ),
      (
        'unavailable',
        const HomeUnavailableBody('Alpha'),
        noRows,
        'home-choose-provider',
      ),
      ('empty', const HomeEmptyBody('Alpha'), noRows, 'home-choose-provider'),
      (
        'a check',
        HomeCheckBody('Alpha', checkWanted(_host)!),
        noRows,
        'home-verify',
      ),
      (
        'offline',
        const HomeFailedBody('Alpha', FailureReason.offline),
        noRows,
        'home-retry',
      ),
      (
        'timeout',
        const HomeFailedBody('Alpha', FailureReason.timeout),
        noRows,
        'home-retry',
      ),
      (
        'other',
        const HomeFailedBody('Alpha', FailureReason.other),
        noRows,
        'home-retry',
      ),
      ('off', const HomeOffBody(), noRows, null),
    ]) {
      final view = HomeViewState(
        body: body,
        continueWatching: continueWatching,
      );
      expect(homeEntryStopOf(view), stop, reason: name);
      // A card remembered from rows that aren't shown changes nothing.
      expect(
        homeEntryStopOf(view, remembered: 'home-row.0.25'),
        stop,
        reason: '$name, a rail not shown',
      );
    }
    // Continue watching above a state brings its card back the same way.
    expect(
      homeEntryStopOf(
        HomeViewState(
          body: const HomeOffBody(),
          continueWatching: [continueItem()],
        ),
        remembered: 'home-continue.3',
      ),
      'home-continue.0',
    );
  });

  testWidgets("in Hindi and in Kannada each state's title and body are that "
      "language's, not English (Ruling 3E-38, M2)", (tester) async {
    final en = lookupAppLocalizations(const Locale('en'));
    for (final language in ['hi', 'kn']) {
      final locale = Locale(language);
      final l10n = lookupAppLocalizations(locale);
      for (final (name, choice, view, feed, lines)
          in <
            (
              String,
              HomeChoiceState,
              AsyncValue<HomeProviders>,
              HomeFeedState?,
              List<String Function(AppLocalizations)>,
            )
          >[
            (
              'first run',
              const HomeUnchosen(),
              _empty,
              null,
              [(l) => l.homeFirstRunTitle, (l) => l.homeFirstRunBody],
            ),
            (
              'all off',
              const HomeUnchosen(),
              _allOff,
              null,
              [(l) => l.providersAllOff, (l) => l.providersAllOffBody],
            ),
            (
              'select',
              const HomeUnchosen(),
              _listed,
              null,
              [(l) => l.selectProviderToStart, (l) => l.homeSelectBody],
            ),
            (
              'None',
              const HomeShowsNothing(),
              _listed,
              null,
              [(l) => l.homeNothingTitle, (l) => l.homeNothingBody],
            ),
            (
              'no page',
              const HomeUnchosen(),
              _noPage,
              null,
              [(l) => l.homeNothingTitle, (l) => l.homeNoPageBody],
            ),
            (
              'off',
              _chosen,
              _safeStart,
              null,
              [(l) => l.extensionsOffThisLaunch],
            ),
            (
              'unavailable',
              _chosen,
              _listed,
              HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
              [
                (l) => l.homeUnavailableTitle('Alpha'),
                (l) => l.homeUnavailableBody,
              ],
            ),
            (
              'empty',
              _chosen,
              _listed,
              _bare(HomeFeedPhase.loaded),
              [(l) => l.homeProviderEmpty('Alpha')],
            ),
            (
              'offline',
              _chosen,
              _listed,
              _bare(HomeFeedPhase.failed, failure: FailureReason.offline),
              [(l) => l.youreOffline],
            ),
            (
              'a check',
              _chosen,
              _listed,
              _bare(
                HomeFeedPhase.failed,
                failure: FailureReason.needsCheck,
                checkHost: _host,
              ),
              [(l) => l.checkLineNeedsYou(_host)],
            ),
            (
              'another failure',
              _chosen,
              _listed,
              _bare(HomeFeedPhase.failed, failure: FailureReason.timeout),
              [
                (l) => l.homeLoadFailedTitle('Alpha'),
                (l) => extensionFailureText(l, FailureReason.timeout),
              ],
            ),
          ]) {
        await _pump(
          tester,
          choice: choice,
          view: view,
          feed: feed,
          continueWatching: const [],
          locale: locale,
        );
        final why = '$language $name';
        for (final line in lines) {
          expect(line(l10n), isNot(line(en)), reason: why);
          expect(find.text(line(l10n)), findsOneWidget, reason: why);
          expect(find.text(line(en)), findsNothing, reason: why);
        }
      }
    }
  });

  testWidgets('right to left, a state and the header mirror', (tester) async {
    const width = 960.0;
    // A state's two buttons side by side on a TV, the primary at the start,
    // and the pill at the start, with no Refresh where there is nothing to ask.
    await _pump(
      tester,
      preset: FormFactorPreset.tv,
      locale: const Locale('ar'),
      choice: _chosen,
      view: _listed,
      feed: HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
      continueWatching: const [],
    );
    expect(
      Directionality.of(tester.element(find.byType(HomeScreen))),
      TextDirection.rtl,
    );
    final pill = tester.getRect(find.byType(NfPickerPill));
    expect(pill.left, 48);
    expect(findStop('home-refresh'), findsNothing);
    final primary = tester.getRect(
      find.byWidgetPredicate(
        (widget) =>
            widget is NfButton && widget.stopId == 'home-choose-provider',
      ),
    );
    final secondary = tester.getRect(
      find.byWidgetPredicate(
        (widget) => widget is NfButton && widget.stopId == 'home-go-extensions',
      ),
    );
    expect(primary.left, greaterThan(secondary.right));
    expect(
      tester.getCenter(find.byType(NfEmptyState)).dx,
      closeTo(width / 2, 0.5),
    );

    // The pill at the end of its line, and Refresh before it. A TV's status at
    // the start of that line, and a desktop's under the pill, at the end.
    for (final preset in [FormFactorPreset.tv, FormFactorPreset.desktop]) {
      await _pump(
        tester,
        preset: preset,
        locale: const Locale('ar'),
        choice: _chosen,
        view: _listed,
        feed: rowsFeed(
          phase: HomeFeedPhase.failed,
          failure: FailureReason.needsCheck,
          checkHost: _host,
        ),
        continueWatching: const [],
      );
      final why = preset.name;
      final right = preset.logicalSize.width;
      final pillAt = tester.getRect(_provider);
      Rect stop(String id) => tester.getRect(
        find.byWidgetPredicate((w) => w is NfButton && w.stopId == id),
      );
      final verify = stop('home-status-verify');
      final retry = stop('home-status-retry');
      final refresh = tester.getRect(findStop('home-refresh'));
      expect(pillAt.left, 48, reason: why);
      expect(
        refresh.left,
        greaterThanOrEqualTo(tester.getRect(findStop('home-pill')).right),
        reason: why,
      );
      expect(retry.right, lessThan(verify.left), reason: why);
      if (preset.isTv) {
        final line = tester.getRect(
          find.text(
            lookupAppLocalizations(const Locale('ar')).checkLineNeedsYou(_host),
          ),
        );
        expect(line.right, right - 48, reason: why);
        expect(verify.right, lessThan(line.left), reason: why);
        expect(retry.left, greaterThan(refresh.right), reason: why);
      } else {
        expect(retry.left, 48, reason: '$why: Retry ends on the gutter');
        expect(retry.top, greaterThan(pillAt.bottom), reason: why);
      }
    }
  });

  testWidgets('under Reduce Motion a state shows at once', (tester) async {
    for (final reduceMotion in [false, true]) {
      final why = reduceMotion ? 'reduced' : 'not reduced';
      // Loading while Continue watching is not known, then not available.
      final home = await _pump(
        tester,
        choice: _chosen,
        view: _listed,
        feed: HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
        reduceMotion: reduceMotion,
      );
      expect(find.byKey(const ValueKey('home.skeleton')), findsOneWidget);
      home.history.give(const []);
      await _land(tester);
      expect(find.text("Alpha isn't available"), findsOneWidget, reason: why);
      expect(find.byKey(const ValueKey('home.skeleton')), findsNothing);
      double opacity() => tester
          .widgetList<FadeTransition>(
            find.descendant(
              of: find.byType(HomeScreen),
              matching: find.ancestor(
                of: find.byType(NfEmptyState),
                matching: find.byType(FadeTransition),
              ),
            ),
          )
          .fold(1.0, (shown, fade) => shown * fade.opacity.value);
      if (reduceMotion) {
        expect(opacity(), 1.0, reason: why);
        expect(tester.hasRunningAnimations, isFalse, reason: why);
      } else {
        // One fade of 150 ms, as content comes (NfSectionReveal).
        expect(opacity(), lessThan(1.0), reason: why);
        expect(tester.hasRunningAnimations, isTrue, reason: why);
        await tester.pump(const Duration(milliseconds: 160));
        expect(opacity(), 1.0, reason: why);
      }
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse, reason: why);
      // A state that follows another shows at once: content fades in once.
      home.feed.emit(
        _bare(HomeFeedPhase.failed, failure: FailureReason.offline),
      );
      await _land(tester);
      expect(find.text("You're offline"), findsOneWidget, reason: why);
      expect(opacity(), 1.0, reason: why);
      expect(tester.hasRunningAnimations, isFalse, reason: why);
    }
  });

  testWidgets('at 200 % text on phonePortrait and tv nothing overflows', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final longChosen = HomeChosen(_long.id);
    const long = AsyncData(HomeProviders([_long]));
    final cases =
        <
          (
            String,
            HomeChoiceState,
            AsyncValue<HomeProviders>,
            HomeFeedState?,
            List<ContinueWatchingItem>?,
          )
        >[
          ('first run', const HomeUnchosen(), _empty, null, const []),
          ('all off', const HomeUnchosen(), _allOff, null, const []),
          ('select', const HomeUnchosen(), long, null, const []),
          ('None', const HomeShowsNothing(), long, null, const []),
          ('off', longChosen, _safeStart, null, const []),
          ('loading', longChosen, long, null, null),
          (
            'unavailable',
            longChosen,
            long,
            HomeFeedUnavailable(providerId: _long.id, name: _long.name),
            const [],
          ),
          (
            'empty',
            longChosen,
            long,
            _bare(HomeFeedPhase.loaded, provider: _long),
            const [],
          ),
          for (final (reason, host) in [
            (FailureReason.offline, null),
            (FailureReason.needsCheck, 'a-very-long-host-name.check.home.test'),
            (FailureReason.timeout, null),
          ]) ...[
            (
              'failed ${reason.name}',
              longChosen,
              long,
              _bare(
                HomeFeedPhase.failed,
                provider: _long,
                failure: reason,
                checkHost: host,
              ),
              const [],
            ),
            (
              'rows, ${reason.name}',
              longChosen,
              long,
              rowsFeed(
                provider: _long,
                phase: HomeFeedPhase.failed,
                failure: reason,
                checkHost: host,
              ),
              const [],
            ),
          ],
          (
            'rows, loading',
            longChosen,
            long,
            rowsFeed(provider: _long, phase: HomeFeedPhase.loading),
            const [],
          ),
        ];
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      for (final (name, choice, view, feed, history) in cases) {
        await _pump(
          tester,
          preset: preset,
          insets: _chromeOf(preset),
          choice: choice,
          view: view,
          feed: feed,
          continueWatching: history,
        );
        expect(tester.takeException(), isNull, reason: '${preset.name} $name');
      }
    }
  });

  // Plan 3E's lever 1 (Rulings 3E-24 and 3E-69): on TV-low, a TV of the low
  // RAM class by the device's facts, Home's page builds no rail beyond its
  // view, its cache extent 0, so none is built or decoded before it scrolls
  // in. Every other device keeps the page's cache extent as it was, the
  // framework's default.
  testWidgets('on a TV of the low class, a rail below the viewport isn\'t '
      'built until it scrolls in', (tester) async {
    await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      feed: rowsFeed(sections: 6),
      continueWatching: const [],
      preset: FormFactorPreset.tv,
      facts: tvLowFacts,
    );
    await _land(tester);
    final rails = _railsLayout(tester);
    final below = rails.firstBelow;
    expect(below, inInclusiveRange(1, 4), reason: 'a rail lies below');
    expect(_rowsRail(below - 1), findsOneWidget, reason: 'in view, built');
    expect(
      _rowsRail(below),
      findsNothing,
      reason: 'below the viewport, not built',
    );
    // Scrolled until the rail's slot is a pixel inside the view: built.
    final page = tester.state<ScrollableState>(_page).position;
    page.jumpTo(rails.slotTop(below) - rails.view + 1);
    await tester.pump();
    expect(_rowsRail(below), findsOneWidget, reason: 'it scrolled in');
    expect(
      _rowsRail(below + 1),
      findsNothing,
      reason: 'the next is below the view, and not built',
    );
    expect(
      _pageViewport(tester).scrollCacheExtent,
      const ScrollCacheExtent.pixels(0),
      reason: 'the cache extent',
    );
  });

  testWidgets('on a TV of another class, and on a phone of the low class, it '
      'is built as today', (tester) async {
    for (final (facts, preset) in [
      (tvMidFacts, FormFactorPreset.tv),
      (phoneLowFacts, FormFactorPreset.phonePortrait),
    ]) {
      final why = '$facts on ${preset.name}';
      await _pump(
        tester,
        choice: _chosen,
        view: _listed,
        feed: rowsFeed(sections: 6),
        continueWatching: const [],
        preset: preset,
        facts: facts,
      );
      await _land(tester);
      expect(
        _pageViewport(tester).scrollCacheExtent,
        const ScrollCacheExtent.pixels(
          RenderAbstractViewport.defaultCacheExtent,
        ),
        reason: '$why: the framework\'s cache extent',
      );
      final rails = _railsLayout(tester);
      final below = rails.firstBelow;
      expect(
        rails.slotTop(below),
        lessThan(rails.view + RenderAbstractViewport.defaultCacheExtent),
        reason: '$why: the first rail below the view is in the cache extent',
      );
      expect(_rowsRail(below), findsOneWidget, reason: '$why: built');
    }
  });

  // Plan 3H (Task 3H-7a; Rulings 3H-20 and 3H-21; the pre-flight's C1):
  // Flutter's list of fixed extents builds its first child wherever it lies,
  // so a list the synced row pushed wholly past the view would hold its first
  // rail all the same. On TV-low Home's lists build nothing while they lie
  // wholly past the view. What TV-low builds is counted on a 1080p TV at the
  // page's top at rest, and after a walk, for 3E's provider rails as well as
  // the synced row, with skipOffstage false; every other device keeps the
  // framework's list.
  testWidgets('TV-low, signed out: with no Continue watching the first '
      'provider row alone is built; below Continue watching, which fills the '
      'first screen under the hero, none is', (tester) async {
    for (final (why, rows, built) in [
      ('no Continue watching', const <ContinueWatchingItem>[], const [0]),
      (
        'below Continue watching',
        [continueItem(at: 2), continueItem(at: 1)],
        const <int>[],
      ),
    ]) {
      await _pump(
        tester,
        choice: _chosen,
        view: _listed,
        feed: rowsFeed(sections: 6),
        continueWatching: rows,
        preset: FormFactorPreset.tv,
        facts: tvLowFacts,
      );
      await _land(tester);
      expect(_scrolled(tester), 0, reason: why);
      expect(
        find.byWidgetPredicate(
          (widget) => widget is NfRail && widget.id == 'home-continue',
        ),
        rows.isEmpty ? findsNothing : findsOneWidget,
        reason: why,
      );
      expect(_syncedRail, findsNothing, reason: '$why: signed out');
      expect(_builtRails(tester), built, reason: why);
      final rails = _railsLayout(tester);
      expect(
        rails.start < rails.view,
        built.isNotEmpty,
        reason: '$why: where its slot starts, the view ${rails.view} dp high',
      );
    }
  });

  testWidgets('TV-low: the synced row as row 1 is built, and no provider row '
      'is', (tester) async {
    await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      feed: rowsFeed(sections: 6),
      continueWatching: const [],
      synced: _syncedList(),
      preset: FormFactorPreset.tv,
      facts: tvLowFacts,
    );
    await _land(tester);
    final rails = _railsLayout(tester);
    expect(_scrolled(tester), 0);
    expect(_syncedRail, findsOneWidget);
    expect(
      _syncedStart(tester),
      lessThan(rails.view),
      reason: 'its slot starts inside the view',
    );
    expect(
      rails.start,
      greaterThanOrEqualTo(rails.view),
      reason: 'the provider rows lie wholly past the view',
    );
    expect(_builtRails(tester), isEmpty);
  });

  testWidgets('TV-low: the synced row below Continue watching, which fills the '
      'first screen under the hero, is not built, and no provider row is', (
    tester,
  ) async {
    await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      feed: rowsFeed(sections: 6),
      continueWatching: [continueItem(at: 2), continueItem(at: 1)],
      synced: _syncedList(),
      preset: FormFactorPreset.tv,
      facts: tvLowFacts,
    );
    await _land(tester);
    final rails = _railsLayout(tester);
    expect(_scrolled(tester), 0);
    expect(_syncedRail, findsNothing);
    expect(
      _syncedStart(tester),
      greaterThanOrEqualTo(rails.view),
      reason: 'its slot starts past the view, and the provider rows after it',
    );
    expect(_builtRails(tester), isEmpty);
  });

  testWidgets('TV-low: a reserved slot shows its skeleton row, and no '
      'provider row is built', (tester) async {
    await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      feed: rowsFeed(sections: 6),
      continueWatching: const [],
      synced: const SyncedWaiting(),
      syncedExpected: true,
      preset: FormFactorPreset.tv,
      facts: tvLowFacts,
    );
    await _land(tester);
    final rails = _railsLayout(tester);
    expect(_scrolled(tester), 0);
    // With Home's rows shown the rails' list has no skeleton row: row 0's
    // key is the slot's.
    expect(
      find.descendant(
        of: _keyedList('home.synced'),
        matching: find.byKey(_skeletonRow(0), skipOffstage: false),
      ),
      findsOneWidget,
      reason: "the slot's skeleton row",
    );
    expect(
      _syncedStart(tester),
      lessThan(rails.view),
      reason: 'its slot starts inside the view',
    );
    expect(_syncedRail, findsNothing, reason: 'its list is still to come');
    expect(
      rails.start,
      greaterThanOrEqualTo(rails.view),
      reason: 'the provider rows lie wholly past the view',
    );
    expect(_builtRails(tester), isEmpty);
  });

  testWidgets('TV-low: after a walk down the provider rows and back up to row '
      '1, and to the hero, nothing past the view is built; with focus two '
      'provider rows down, no synced card is', (tester) async {
    await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      feed: rowsFeed(sections: 6),
      continueWatching: const [],
      synced: _syncedList(),
      preset: FormFactorPreset.tv,
      facts: tvLowFacts,
    );
    await _land(tester);
    await tester.pumpAndSettle();
    expectFocus('home-hero.art');
    // Each press settled before the next.
    Future<void> step(String key, String stop) async {
      await press(tester, key);
      await tester.pumpAndSettle();
      expectFocus(stop);
    }

    await step('D', 'home-synced.0');
    // Down the provider rows.
    for (var row = 0; row < 4; row++) {
      await step('D', 'home-row.$row.0');
      if (row >= 1) {
        expect(
          _syncedCards,
          findsNothing,
          reason:
              'focus on home-row.$row.0: the synced row lies wholly '
              'above the view',
        );
      }
    }
    // Back up to row 1, the synced row.
    for (var row = 2; row >= 0; row--) {
      await step('U', 'home-row.$row.0');
    }
    await step('U', 'home-synced.0');
    expect(_syncedRail, findsOneWidget);
    // Row 1 leaves the head of the row below it in view, so that one is built
    // and no other (plan 3S, decision 13).
    expect(
      _railsLayout(tester).start - _scrolled(tester),
      lessThan(_railsLayout(tester).view),
      reason: 'the first provider row begins inside the view',
    );
    expect(_builtRails(tester), hasLength(1), reason: 'nothing past the view');
    await step('U', 'home-hero.art');
    expect(_scrolled(tester), 0, reason: 'the page at its top');
    expect(
      _railsLayout(tester).start,
      greaterThanOrEqualTo(_railsLayout(tester).view),
      reason: 'the provider rows lie wholly past the view',
    );
    expect(_builtRails(tester), isEmpty, reason: 'nothing past the view');
  });

  // The slot's list is the framework's off TV-low, and the rails' the pages'
  // own everywhere (plan 3I, decision 24).
  testWidgets(
    "off TV-low the slot is the framework's SliverFixedExtentList, and "
    "the rails' list a SliverRowList, on a 4 GB TV and on a phone of the low "
    'class',
    (tester) async {
      for (final (facts, preset) in [
        (tvMidFacts, FormFactorPreset.tv),
        (phoneLowFacts, FormFactorPreset.phonePortrait),
      ]) {
        final why = '$facts on ${preset.name}';
        await _pump(
          tester,
          choice: _chosen,
          view: _listed,
          feed: rowsFeed(sections: 6),
          continueWatching: const [],
          synced: _syncedList(),
          preset: preset,
          facts: facts,
        );
        await _land(tester);
        for (final (label, list) in [
          ('home.synced', SliverFixedExtentList),
          ('home.rails', SliverRowList),
        ]) {
          expect(
            tester.widget(_keyedList(label)).runtimeType,
            list,
            reason: '$why: $label',
          );
        }
      }
    },
  );

  // Plan 3E (Ruling 3E-22, M22): startup.home_cached_ms's mark. The frame
  // that first built a provider rail of Home's snapshot is named by its
  // number as it is drawn, and read in its post-frame callback, on the
  // timeline's clock and Dart's timeline clock together; its own FrameTiming,
  // the one with its number, gives its raster end (Ruling 3E-62). Fake time
  // holds the timeline's clock still across the frames, so the reading's
  // elapsed time is known, and readings of the timeline clock round them
  // bound the reading itself. The clock then moves on a second before the
  // rows' batch comes, and the frame after the rows' is rasterized a second
  // past them, so a mark read at the batch, or taken from a later frame, lies
  // well past the bound (the 3E-11b review's I1).
  testWidgets('Home marks homeCached once, at the raster end of the frame that first '
      "painted a rail of the snapshot, from that frame's FrameTiming (fed "
      "through the dispatcher's onReportTimings); a first live landing, and "
      'every later frame, mark nothing', (tester) async {
    // Talker's line kept off the console; its history read, then emptied.
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() {
      debugPrint = printing;
      talker.cleanHistory();
      appLogRing.clear();
    });
    talker.cleanHistory();
    // Made in the test's own zone, so fake time moves its clock.
    final timeline = _MarkingTimeline(newStopwatch: clock.stopwatch)
      ..sinceProcessStart = const Duration(milliseconds: 600);
    final home = await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      continueWatching: const [],
      timeline: timeline,
    );
    expect(_rowsRail(0), findsNothing, reason: 'Home loads');
    await tester.pump(const Duration(milliseconds: 300));
    final elapsed = timeline.elapsed;
    // The snapshot's rows land, in a frame of their own.
    final before = Timeline.now;
    home.feed.emit(rowsFeed(live: false));
    await _land(tester);
    final after = Timeline.now;
    expect(_rowsRail(0), findsOneWidget, reason: 'a rail of the snapshot');
    expect(timeline.homeCached, isEmpty, reason: 'no batch came yet');
    // The rows' frame's number, and the frames' before and after it.
    final frame = _frameNumber(tester);
    // A batch that ends with the frame before the rows': no mark yet.
    _report(tester, [
      _frameTiming(
        began: before - 50000,
        rasterEnd: before - 20000,
        frameNumber: frame - 1,
      ),
    ]);
    expect(timeline.homeCached, isEmpty, reason: "the rows' timing is to come");
    // The timeline's clock moves on before the rows' batch comes.
    await tester.pump(const Duration(seconds: 1));
    // The engine's batch: the rows' frame, and the next, rasterized a second
    // later.
    const raster = 400000;
    _report(tester, [
      _frameTiming(
        began: before,
        rasterEnd: after + raster,
        frameNumber: frame,
      ),
      _frameTiming(
        began: after + 1000,
        rasterEnd: after + raster + 1000000,
        frameNumber: frame + 1,
      ),
    ]);
    expect(timeline.homeCached, hasLength(1), reason: 'marked once');
    expect(
      timeline.homeCached.single,
      allOf(
        greaterThanOrEqualTo(elapsed + const Duration(microseconds: raster)),
        lessThanOrEqualTo(
          elapsed + Duration(microseconds: raster + after - before),
        ),
      ),
      reason:
          "the rows' raster end on the timeline: the reading's elapsed "
          'time, and how far the raster end lies past the reading',
    );
    expect(timeline[StartupMarks.homeCached], timeline.homeCached.single);
    // The process's age was known, so the mark logs the line.
    expect(_homeCachedLines(), [
      'Home cached: +${(timeline.sinceProcessStart! + timeline.homeCached.single).inMilliseconds} ms',
    ]);

    // Every later frame marks nothing: a batch more, the snapshot landing
    // again with a rail more, which builds the rails' list again, and the
    // live rows. Each later timing carries the number the host's engine
    // names every frame by, the rows' frame's among them, so a mark left
    // pending, or made again, would take it (Ruling 3E-65, I1).
    _report(tester, [
      _frameTiming(
        began: after + 2000,
        rasterEnd: after + 900000,
        frameNumber: frame,
      ),
    ]);
    for (final feed in [
      rowsFeed(sections: 4, live: false),
      rowsFeed(sections: 4),
    ]) {
      final landed = Timeline.now;
      home.feed.emit(feed);
      await _land(tester);
      final now = Timeline.now;
      _report(tester, [
        _frameTiming(began: landed, rasterEnd: now + 1000, frameNumber: frame),
        _frameTiming(
          began: now + 1000,
          rasterEnd: now + 2000,
          frameNumber: frame,
        ),
      ]);
    }
    expect(_rowsRail(0), findsOneWidget, reason: 'the live rows show');
    expect(timeline.homeCached, hasLength(1), reason: 'and no mark more');
    expect(_homeCachedLines(), hasLength(1));

    // A launch whose first rails land live marks nothing, then or later,
    // when a snapshot's rows show, as a pick of another provider shows its
    // own first.
    final live = _MarkingTimeline(newStopwatch: clock.stopwatch)
      ..sinceProcessStart = const Duration(milliseconds: 600);
    final again = await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      continueWatching: const [],
      timeline: live,
    );
    for (final feed in [rowsFeed(), rowsFeed(sections: 4, live: false)]) {
      final landed = Timeline.now;
      again.feed.emit(feed);
      await _land(tester);
      final now = Timeline.now;
      _report(tester, [
        _frameTiming(began: landed, rasterEnd: now + 1000, frameNumber: frame),
        _frameTiming(
          began: now + 1000,
          rasterEnd: now + 2000,
          frameNumber: frame,
        ),
      ]);
    }
    expect(_rowsRail(0), findsOneWidget, reason: "the snapshot's rows show");
    expect(live.homeCached, isEmpty);
    // Nor does another of Home's screens in the same launch, as a tab return
    // builds one, whose first rails are the snapshot's: the launch's first
    // rails decided.
    final back = await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      continueWatching: const [],
      timeline: live,
    );
    final landed = Timeline.now;
    back.feed.emit(rowsFeed(live: false));
    await _land(tester);
    final now = Timeline.now;
    _report(tester, [
      _frameTiming(began: landed, rasterEnd: now + 1000, frameNumber: frame),
      _frameTiming(
        began: now + 1000,
        rasterEnd: now + 2000,
        frameNumber: frame,
      ),
    ]);
    expect(_rowsRail(0), findsOneWidget, reason: "the snapshot's rows show");
    expect(live.homeCached, isEmpty, reason: 'once a launch');
    expect(_homeCachedLines(), hasLength(1), reason: "the first launch's");
  });

  // Ruling 3E-62 (the 3E-11b review's m2): the mark takes the rows' frame's
  // own timing alone. The engine reports its frames in their order, so a
  // later frame's timing that comes first says the rows' frame's never will,
  // as when the engine drops a layer tree: the mark then ends with none,
  // never the frame before the rows' in its place.
  testWidgets("Home's cached mark ends with none when a later frame's timing "
      "comes before the rows' frame's: never the frame before the rows'", (
    tester,
  ) async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() {
      debugPrint = printing;
      talker.cleanHistory();
      appLogRing.clear();
    });
    talker.cleanHistory();
    final timeline = _MarkingTimeline(newStopwatch: clock.stopwatch)
      ..sinceProcessStart = const Duration(milliseconds: 600);
    final home = await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      continueWatching: const [],
      timeline: timeline,
    );
    final before = Timeline.now;
    home.feed.emit(rowsFeed(live: false));
    await _land(tester);
    final after = Timeline.now;
    expect(_rowsRail(0), findsOneWidget, reason: 'a rail of the snapshot');
    final frame = _frameNumber(tester);
    // The frame before the rows', begun before the reading, then the frame
    // after theirs: the rows' frame's timing never comes.
    _report(tester, [
      _frameTiming(
        began: before - 50000,
        rasterEnd: before - 20000,
        frameNumber: frame - 1,
      ),
    ]);
    _report(tester, [
      _frameTiming(
        began: after + 1000,
        rasterEnd: after + 400000,
        frameNumber: frame + 1,
      ),
    ]);
    expect(
      timeline.homeCached,
      isEmpty,
      reason: "the rows' frame's timing never came: no other frame's mark",
    );
    // The wait has ended: a timing of the rows' frame that came now, which
    // the engine never sends after a later one, marks nothing either.
    _report(tester, [
      _frameTiming(
        began: before,
        rasterEnd: after + 400000,
        frameNumber: frame,
      ),
    ]);
    expect(timeline.homeCached, isEmpty, reason: 'the wait has ended');
    expect(_homeCachedLines(), isEmpty);
  });

  // Ruling 3E-62 (the 3E-11b review's m3): a pending mark outlives Home's
  // screen. It holds the launch's timeline alone, so a screen that goes
  // between its rows' frame and that frame's timing takes nothing with it.
  testWidgets("Home's cached mark outlives its screen: a screen gone between "
      "its rows' frame and that frame's timing still marks it, and logs its "
      'line once', (tester) async {
    final printing = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    addTearDown(() {
      debugPrint = printing;
      talker.cleanHistory();
      appLogRing.clear();
    });
    talker.cleanHistory();
    final timeline = _MarkingTimeline(newStopwatch: clock.stopwatch)
      ..sinceProcessStart = const Duration(milliseconds: 600);
    final home = await _pump(
      tester,
      choice: _chosen,
      view: _listed,
      continueWatching: const [],
      timeline: timeline,
    );
    await tester.pump(const Duration(milliseconds: 300));
    final elapsed = timeline.elapsed;
    final before = Timeline.now;
    home.feed.emit(rowsFeed(live: false));
    await _land(tester);
    final after = Timeline.now;
    expect(_rowsRail(0), findsOneWidget, reason: 'a rail of the snapshot');
    final frame = _frameNumber(tester);
    // Home's screen goes before its rows' frame's timing comes.
    await tester.pumpWidget(const SizedBox.shrink());
    expect(find.byType(HomeScreen), findsNothing, reason: 'the screen went');
    expect(timeline.homeCached, isEmpty, reason: 'no batch came yet');
    const raster = 400000;
    _report(tester, [
      _frameTiming(
        began: before,
        rasterEnd: after + raster,
        frameNumber: frame,
      ),
    ]);
    expect(timeline.homeCached, [
      allOf(
        greaterThanOrEqualTo(elapsed + const Duration(microseconds: raster)),
        lessThanOrEqualTo(
          elapsed + Duration(microseconds: raster + after - before),
        ),
      ),
    ], reason: "the pending mark outlived its screen: the rows' raster end");
    expect(_homeCachedLines(), [
      'Home cached: +${(timeline.sinceProcessStart! + timeline.homeCached.single).inMilliseconds} ms',
    ], reason: 'its line logged once');
  });

  // Ruling 3E-65 (the 3E-12 review's m2): the mark is exact only when the
  // frame's number is read in the rows' own frame, which the engine names as
  // it begins; read in the timings callback, a batch later, it names the
  // frame drawn last before the batch, and the reading grows by up to a
  // batch, 100 ms outside release. No host case can catch that: a host
  // test's engine names every frame by one number, and
  // `TestPlatformDispatcher.frameData` forwards to it. So the source is
  // pinned, as the runner's Kotlin is (`main_activity_diagnostics_test`).
  test("Home's cached mark reads the frame's number in the rows' own frame, "
      'as the rail is built or in that frame\'s post-frame callback, and '
      'never in the timings callback', () {
    const path = 'lib/features/home/presentation/home_screen.dart';
    final unit = parseString(content: File(path).readAsStringSync()).unit;
    List<T> within<T extends AstNode>(AstNode root) {
      final found = <T>[];
      root.accept(_Gather<T>(found));
      return found;
    }

    bool inside(AstNode node, AstNode? root) =>
        root != null && node.offset >= root.offset && node.end <= root.end;
    final reads = [
      for (final name in within<SimpleIdentifier>(unit))
        if (name.name == 'frameData') name,
    ];
    expect(reads, isNotEmpty, reason: "the mark reads the frame's number");
    // Where the rows' frame builds a rail: _railBuilt, before it hands the
    // reading to the frame's post-frame callback, or in that callback.
    final railBuilt = within<MethodDeclaration>(unit)
        .singleWhere((method) => method.name.lexeme == '_railBuilt');
    final posts = [
      for (final call in within<MethodInvocation>(railBuilt))
        if (call.methodName.name == 'addPostFrameCallback') call,
    ];
    expect(
      posts,
      hasLength(1),
      reason: "the rows' frame's post-frame callback",
    );
    final callback = posts.single.argumentList.arguments.first;
    for (final read in reads) {
      expect(
        inside(read, railBuilt) &&
            (read.end <= posts.single.offset || inside(read, callback)),
        isTrue,
        reason:
            '${read.parent?.toSource()} is read in the frame that builds the '
            "rail, or in that frame's post-frame callback",
      );
    }
    // The timings callback, and the mark that listens with it, read none.
    final mark = within<ClassDeclaration>(unit).singleWhere(
      (declaration) =>
          declaration.namePart.typeName.lexeme == '_CachedFrameMark',
    );
    final listened = [
      for (final call in within<MethodInvocation>(unit))
        if (call.methodName.name == 'addTimingsCallback')
          call.argumentList.arguments.single.toSource(),
    ];
    expect(listened, ['_heard'], reason: 'one timings callback, the mark\'s');
    final heard = within<MethodDeclaration>(mark)
        .singleWhere((method) => method.name.lexeme == '_heard');
    expect(
      [
        for (final read in reads)
          if (inside(read, heard)) read.toSource(),
      ],
      isEmpty,
      reason: 'the timings callback reads no frame number of its own',
    );
    expect(
      [
        for (final read in reads)
          if (inside(read, mark)) read.toSource(),
      ],
      isEmpty,
      reason: 'the mark reads none at all: it is given the frame',
    );
    // The frame the mark is given is that reading: _railBuilt's `frame`,
    // declared from the frame's number.
    final made = [
      for (final call in within<MethodInvocation>(railBuilt))
        if (call.methodName.name == '_CachedFrameMark')
          for (final argument in within<NamedArgument>(call))
            if (argument.name.lexeme == 'frame')
              argument.argumentExpression.toSource(),
    ];
    expect(made, ['frame'], reason: "the mark is given _railBuilt's frame");
    final frame = within<VariableDeclaration>(railBuilt)
        .singleWhere((declaration) => declaration.name.lexeme == 'frame');
    expect(
      frame.initializer?.toSource(),
      endsWith('.frameData.frameNumber'),
      reason: "the frame's own number, as the engine named it",
    );
  });

  // -- Goldens -----------------------------------------------------------------

  // Right to left is Arabic, as the app gets its direction from its locale
  // (1E Ruling 30).
  final states = <String, List<Override> Function()>{
    'first-run': () =>
        homeScreenOverrides(view: _empty, continueWatching: const []),
    'select': () =>
        homeScreenOverrides(view: _listed, continueWatching: const []),
    'nothing': () => homeScreenOverrides(
      choice: const HomeShowsNothing(),
      view: _listed,
      continueWatching: const [],
    ),
    'unavailable': () => homeScreenOverrides(
      choice: _chosen,
      view: _listed,
      feed: HomeFeedUnavailable(providerId: alphaBase.id, name: 'Alpha'),
      continueWatching: const [],
    ),
    'failed-offline': () => homeScreenOverrides(
      choice: _chosen,
      view: _listed,
      feed: _bare(HomeFeedPhase.failed, failure: FailureReason.offline),
      continueWatching: const [],
    ),
    'failed-check': () => homeScreenOverrides(
      choice: _chosen,
      view: _listed,
      feed: _bare(
        HomeFeedPhase.failed,
        failure: FailureReason.needsCheck,
        checkHost: _host,
      ),
      continueWatching: const [],
    ),
    'loading': () => homeScreenOverrides(choice: _chosen, view: _listed),
    'off': () =>
        homeScreenOverrides(view: _safeStart, continueWatching: const []),
  };
  final drawn = <(String, FormFactorPreset)>[
    for (final state in [
      'first-run',
      'select',
      'nothing',
      'unavailable',
      'failed-offline',
      'failed-check',
    ])
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ])
        (state, preset),
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ])
      ('loading', preset),
    ('off', FormFactorPreset.desktop),
  ];
  for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
    for (final (state, preset) in drawn) {
      testWidgets('golden: home, $state, ${preset.name}, $dir', (tester) async {
        await pumpAppScreen(
          tester,
          HomeScreen(openPicker: _Opener().open),
          preset: preset,
          locale: locale,
          overrides: [
            ...states[state]!(),
            hostChecksProvider.overrideWithValue(FakeHostChecks()),
          ],
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        await expectLater(
          find.byType(HomeScreen),
          matchesGoldenFile('goldens/home_${state}_${preset.name}_$dir.png'),
        );
      }, skip: skipGoldens);
    }
  }
  // Large text (rule 7C-R5): the mark alone beside "Choose provider".
  for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
    testWidgets('golden: home, select, phonePortrait, $dir, 200 % text', (
      tester,
    ) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await pumpAppScreen(
        tester,
        HomeScreen(openPicker: _Opener().open),
        locale: locale,
        overrides: [
          ...states['select']!(),
          hostChecksProvider.overrideWithValue(FakeHostChecks()),
        ],
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      await expectLater(
        find.byType(HomeScreen),
        matchesGoldenFile('goldens/home_select_phonePortrait_${dir}_large.png'),
      );
    }, skip: skipGoldens);
  }
  // Some under Reduce Motion (Ruling 3E-38, M4): first run, the skeleton and
  // a failure, on a phone and a TV, in both directions, the state shown at
  // once, with no fade.
  for (final (dir, locale) in [('ltr', null), ('rtl', const Locale('ar'))]) {
    for (final state in ['first-run', 'loading', 'failed-offline']) {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.tv,
      ]) {
        testWidgets('golden: home, $state, ${preset.name}, $dir, reduced', (
          tester,
        ) async {
          await pumpAppScreen(
            tester,
            HomeScreen(openPicker: _Opener().open),
            preset: preset,
            locale: locale,
            reduceMotion: true,
            overrides: [
              ...states[state]!(),
              hostChecksProvider.overrideWithValue(FakeHostChecks()),
            ],
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byType(HomeScreen),
            matchesGoldenFile(
              'goldens/home_${state}_${preset.name}_${dir}_reduced.png',
            ),
          );
        }, skip: skipGoldens);
      }
    }
  }
}

/// [overrides] without the app's navigator, which the router harness gives
/// itself (pumpRouterApp).
List<Override> _routerOverrides(List<Override> overrides) => [
  for (final override in overrides)
    if (override.origin != appNavigatorProvider) override,
];
