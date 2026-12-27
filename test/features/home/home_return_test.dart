// Plan 3E (Task 3E-9b; Rulings 3E-4, 3E-5, 3E-14 and 3E-28; the pre-flight's
// M5, M10 and M21, its re-review's N4 and N5; and four TV focus rules gathered
// from earlier reviews, Rulings 3E-37(a), 3E-40(c) and 3E-43(b), with M10 and
// N5): Home's tab return, and its bands on a TV.
//
// - The bands (Ruling 3E-14; plan 3S, Task 3S-1b): the header's pill, the
//   hero, one stop, Continue watching, then each provider row, entered on its
//   remembered card, its end tile last; first focus on the hero. The start
//   direction from a row's first card enters the rail. The page stays at its
//   top while focus is in the header or the hero; row 1 scrolls it by the least
//   that shows the row whole, so the hero stays in view (plan 3S, decision 13);
//   and a row after it takes the browse keyline (M21). A held Down, and presses
//   faster than the frames, count one row each.
// - The return (the owner's decision of 2026-11-25; Ruling 3E-5): a tab
//   return keeps Home with no fetch, its page's and each rail's offsets, its
//   hero's slide and, on a TV, its remembered card; a stale return refreshes
//   in place, and the focused card's place follows its title as its section
//   lands (Ruling 3E-4). Continue watching's card is remembered by its title
//   too (Ruling 3E-64(a)), over the real history: Back from a title played
//   from it, and a return after a title played from Search, by the tab and
//   by the Back ladder and the rail, come back to the title; a title gone
//   leaves the card now at its place, else the first.
// - The drop (M10, N5): when Home's feed drops, by any of its three ways, the
//   shell forgets Home's place, and Home comes back fresh, on the hero's art
//   at the page's top; Continue watching's rail never lands above shown rows
//   (M5). Under a title page, which opens over the shell, the shell builds
//   Home afresh as the feed drops, so Home comes back fresh from under it
//   too, and a tab return keeps the place reached after Back (Ruling 3F-82,
//   I3).
// - Home's own entry after it loaded: a TV cold start's parked focus and a
//   Retry that fails again (Rulings 3E-37(a) and 3E-40(c)); a key pressed
//   while a slow provider answers, a Retry that loads, and a return to a Home
//   that loads anew with the stop focused last gone (plan 3S, decision 13).
// - On a TV, Back from the title page the hero opened (plan 3S, decision 6).
// - Leaving Home: a View all covering it cuts its fetch, and Back resumes
//   it; the picker over it leaves the fetch running (3D's rules for 3E).
//
// Every case runs the app's real router (pumpRouterApp) over 3D's real feed
// (homeOverrides): FakeHomeSources, which the case answers, a real snapshot
// store and history over a database in memory, the data layer ready once the
// case has written what Home finds, and Alpha chosen, through the real choice
// over the preferences. Continue watching is the real one, over the history.
// The clock is fixed at 2026-11-26 10:00 unless a case moves it; the focus
// engine times presses by it, so each press after a case's first is part of
// a run, whose reveal jumps, unless the case moves the clock between them.
// The router's harness has no artwork scope, so no title carries a picture
// (Ruling 3B-33, M3). Right to left is Arabic (1E Ruling 30). The TV is
// TV-low, a TV stick of 1 GB, where Home builds no rail beyond its view (plan
// 3E's lever 1, Rulings 3E-24 and 3E-69): its cases walk the rows as they
// build, Down into a row the page hasn't built among them, and Up into one
// while the page still glides, the clock moved between the presses (Ruling
// 3E-70). One case sets a TV of 4 GB beside it, for its place for a row:
// TV-low's jump into the row takes the page there, and draws no frame further
// down (Ruling 3E-71).
//
// Every package, provider, title and address is made up.

import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusMemory,
        NfBottomPill,
        NfHero,
        NfInteractive,
        NfPosterCard,
        NfRail,
        NfWideCard,
        tvPx;
import 'package:sky_core/sky_core.dart'
    show
        AppDestination,
        DeviceFacts,
        MemoryPressureLevel,
        MultimediaContentType,
        ProviderTitle;
import 'package:sky_data/sky_data.dart'
    show Bookmark, BookmarkStore, HistoryEntry, HistoryStore;
import 'package:sky_extensions/sky_extensions.dart'
    show CallScope, ExtensionNetworkFailed;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, hold, press;
import 'package:skystream/common/browse/bookmark_toggle.dart'
    show BookmarkToggle, bookmarkToggleProvider;
import 'package:skystream/common/browse/browse_item.dart';
import 'package:skystream/common/browse/row_shape.dart';
import 'package:skystream/common/data/data_providers.dart'
    show
        appDatabaseProvider,
        bookmarkStoreProvider,
        historyStoreProvider,
        homeSnapshotStoreProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/home/continue_watching.dart'
    show ContinueWatching, continueWatchingProvider;
import 'package:skystream/common/home/home_choice.dart'
    show HomeChoice, homeChoiceProvider;
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/home/home_sources.dart' show HomeAnswer;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/tracking/synced_item.dart' show SyncedItem;
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show
        SyncedDropped,
        SyncedProgressState,
        SyncedShown,
        SyncedSignedOut,
        SyncedWaiting,
        syncedProgressFeedProvider;
import 'package:skystream/common/widgets/row_list.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/browse/browse.dart' show GridPage;
import 'package:skystream/features/home/application/home_controller.dart'
    show homeControllerProvider;
import 'package:skystream/features/home/application/home_synced_hint.dart'
    show homeSyncedRowHintProvider;
import 'package:skystream/features/home/home.dart' show HomeScreen;
import 'package:skystream/features/home/presentation/home_continue.dart'
    show HomeContinueView;
import 'package:skystream/features/home/presentation/home_hero.dart'
    show HomeHeroView;
import 'package:skystream/features/home/presentation/home_rails.dart'
    show HomeRailView;
import 'package:skystream/features/title/title.dart' show TitleScreen;

import '../../app/support/test_preferences.dart';
import '../../common/home/support/feed_helpers.dart'
    show chosen, homeViews, settle, snapshotOf, ten;
import '../../common/home/support/home_fakes.dart';
import '../../support/fake_connection.dart';
import '../../support/pump_router_app.dart';
import 'support/home_screen_fakes.dart'
    show
        FixedSyncedProgress,
        FixedSyncedRowHint,
        syncedItem,
        tvLowFacts,
        tvMidFacts;

/// The [i]th title of the section [key]: `<key> <i>` at
/// `https://home.test/<key>/<i>`, a movie of Alpha's unless [of] names
/// another provider, with no picture, or with [suffix] after its name, as a
/// later landing names it.
BrowseItem _title(
  String key,
  int i, {
  String suffix = '',
  HomeProvider of = alphaBase,
}) => BrowseItem(
  title: '$key $i$suffix',
  target: ProviderTitle(
    of.plugin,
    'https://home.test/$key/$i',
    provider: of.provider,
    name: '$key $i$suffix',
  ),
  type: MultimediaContentType.movie,
);

/// The section [key] of the titles [numbers] (1 to [count] unless given),
/// live, each named with [suffix], of Alpha's unless [of] names another
/// provider.
HomeSection _section(
  String key,
  int count, {
  List<int>? numbers,
  String suffix = '',
  HomeProvider of = alphaBase,
}) => HomeSection(key, [
  for (final i in numbers ?? [for (var i = 1; i <= count; i++) i])
    _title(key, i, suffix: suffix, of: of),
], live: true);

/// Alpha's home of [sections] sections, `Section 1` up, of [items] titles
/// each, live, each title named with [suffix].
List<HomeSection> _home(int sections, int items, {String suffix = ''}) => [
  for (var s = 1; s <= sections; s++)
    _section('Section $s', items, suffix: suffix),
];

/// A row of the history, a movie of Alpha's played [at] minutes past 10:00,
/// `Watched <at>`, with no picture; or, given [playedAt], played again that
/// many minutes past 10:00, as the player saves a title played once more.
HistoryEntry _watched(int at, {int? playedAt}) => HistoryEntry(
  titleUrl: 'https://home.test/watched/$at',
  title: 'Watched $at',
  posterUrl: '',
  contentType: 'movie',
  provider: alphaBase.plugin.id,
  positionMs: 600000,
  durationMs: 3600000,
  updatedAtMs: ten
      .add(Duration(minutes: playedAt ?? at))
      .millisecondsSinceEpoch,
);

/// The real history over the case's database, whose list reads
/// ([watchRecent], what Continue watching reads) wait while a case holds
/// them ([hold], then [release]): Continue watching has no rows until then,
/// as a slow read would leave it (M5).
final class _HeldHistory extends HistoryStore {
  _HeldHistory(super.db);

  Completer<void>? _held;

  /// Holds the list reads made from now on.
  void hold() => _held ??= Completer<void>();

  /// Lets the held reads, and every later one, read.
  void release() {
    _held?.complete();
    _held = null;
  }

  @override
  Stream<List<HistoryEntry>> watchRecent({int limit = 20}) {
    final held = _held;
    if (held == null) return super.watchRecent(limit: limit);
    return Stream.fromFuture(held.future)
        .asyncExpand((_) => super.watchRecent(limit: limit));
  }
}

/// Bookmarks that hold none, said at once. A poster's menu asks them as it
/// opens, and the real ones answer on the real event loop alone, never in a
/// case's fake time.
final class _NoBookmarks extends Fake implements BookmarkStore {
  @override
  Stream<Bookmark?> watchMadeFrom(String address) => Stream.value(null);
}

/// A bookmark toggle whose every add is done at once: the real one loads a
/// provider's title first, and the harness's titles never load.
final class _AddsAtOnce extends Fake implements BookmarkToggle {
  @override
  Future<bool> add(
    BrowseItem item, {
    required String madeFrom,
    required CallScope scope,
  }) async => true;
}

/// Home as a case runs it: the app over the real router, the sources the feed
/// asks, every state the feed gives, and the clock's hand.
final class _Home {
  _Home(this.tester, this.app, this.sources, this._at) {
    // Heard through a weak listener, which neither builds the feed nor keeps
    // it listened to, as the shell's own (Ruling 3E-28).
    app.container.listen<HomeFeedState>(
      homeFeedProvider,
      (_, next) => feed.add(next),
      weak: true,
    );
  }

  final WidgetTester tester;
  final RouterHarness app;
  final FakeHomeSources sources;
  final void Function(Duration) _at;

  /// Every state the feed gave after the case began to listen.
  final feed = <HomeFeedState>[];

  ProviderContainer get container => app.container;

  /// The synced feed a case started with `synced` holds ([FixedSyncedProgress]):
  /// what it gives, and how often it was built (plan 3H).
  FixedSyncedProgress get synced =>
      container.read(syncedProgressFeedProvider.notifier)
          as FixedSyncedProgress;

  /// Moves the clock on by [by].
  void wait(Duration by) => _at(by);

  /// Holds Continue watching's history reads, until [releaseHistory].
  void holdHistory() =>
      (container.read(historyStoreProvider) as _HeldHistory).hold();

  /// Lets Continue watching's held history reads read.
  void releaseHistory() =>
      (container.read(historyStoreProvider) as _HeldHistory).release();

  /// Answers the feed's last fetch with [sections], whole, as a SkyStream
  /// home answers, and ends it; then lets what lands land.
  Future<void> answer(List<HomeSection> sections) async {
    sources
      ..answer(HomeAnswer(0, sections))
      ..close();
    await settle(tester);
    await tester.pumpAndSettle();
  }

  /// Ends the feed's last fetch failed offline, as a home that couldn't reach
  /// the network ends.
  Future<void> failOffline() async {
    sources.fail(ExtensionNetworkFailed(alphaBase.plugin, 'unreachable'));
    await settle(tester);
    await tester.pumpAndSettle();
  }

  /// A critical memory warning, as the platform gives one, with talker's line
  /// for it kept off the console.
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

  /// Goes to the tab [d], as the app's navigator does, and lets the feed's
  /// return decide, a microtask on (Ruling 3D-37(a)).
  Future<void> goTab(AppDestination d) async {
    container.read(appNavigatorProvider).goTab(d);
    await tester.pumpAndSettle();
    await settle(tester);
    await tester.pumpAndSettle();
  }
}

/// Pumps the app on a [preset] in [textDirection], Home its first tab, as a
/// cold start: the data layer not ready until the history holds [history]
/// rows and, when given, Alpha's [snapshot] is stored, and [whileLoading]
/// has run on the frames drawn meanwhile; then Home's choice, [provider]
/// (Alpha unless given) unless [none] (None), and the view, listing [listed]
/// ready, Alpha alone unless given. When [live] is given, the feed's first
/// fetch is answered with it.
/// The history is the real one, its reads held only when a case holds them
/// ([_HeldHistory]). The launch's start-up timeline is a new one, the
/// harness's own.
///
/// The TV is TV-low, a TV stick of 1 GB ([tvLowFacts]), the class the TV
/// emulator and the budget sticks are of: Home builds no rail beyond its
/// view there (plan 3E's lever 1, Ruling 3E-24), so each TV case walks the
/// rows as they build. A case that sets a TV of another class beside it
/// gives that TV's facts as [tv]. Any other preset is the harness's phone of
/// 4 GB.
///
/// The synced feed is the harness's, signed out, unless a case gives it as
/// [synced], held there ([FixedSyncedProgress]); and Home's synced-row hint
/// is false, a fresh install's, unless a case gives [syncedExpected], held
/// there ([FixedSyncedRowHint]), as a Home that showed the row last has it
/// (plan 3H, Task 3H-7a).
///
/// The bookmarks are the harness's, unless a case has [fakeBookmarks]: none,
/// and an add that is done at once.
Future<_Home> _start(
  WidgetTester tester,
  void Function(Duration) at, {
  FormFactorPreset preset = FormFactorPreset.tv,
  DeviceFacts tv = tvLowFacts,
  TextDirection textDirection = TextDirection.ltr,
  int history = 0,
  List<HomeSection>? snapshot,
  List<HomeSection>? live,
  bool none = false,
  HomeProvider provider = alphaBase,
  List<HomeProvider> listed = const [alphaBase],
  Future<void> Function()? whileLoading,
  SyncedProgressState? synced,
  bool syncedExpected = false,
  bool fakeBookmarks = false,
}) async {
  _allowSecondDatabase();
  final sources = FakeHomeSources();
  final ready = Completer<void>();
  final views = homeViews();
  final preferences = none
      ? await testPreferences({'active_provider_id': '__NONE__'})
      : await chosen(provider);
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    textDirection: textDirection,
    overrides: [
      ...homeOverrides(
        preferences: preferences,
        sources: sources,
        providers: views.stream,
        dataReady: ready.future,
      ),
      homeChoiceProvider.overrideWith(HomeChoice.new),
      continueWatchingProvider.overrideWith(ContinueWatching.new),
      historyStoreProvider.overrideWith(
        (ref) => _HeldHistory(ref.watch(appDatabaseProvider)),
      ),
      if (preset.isTv) deviceFactsProvider.overrideWithValue(tv),
      if (synced != null)
        syncedProgressFeedProvider.overrideWith(
          () => FixedSyncedProgress(synced),
        ),
      if (syncedExpected)
        homeSyncedRowHintProvider.overrideWith(() => FixedSyncedRowHint(true)),
      if (fakeBookmarks) ...[
        bookmarkStoreProvider.overrideWithValue(_NoBookmarks()),
        bookmarkToggleProvider.overrideWithValue(_AddsAtOnce()),
      ],
    ],
  );
  final home = _Home(tester, app, sources, at);
  for (var row = 1; row <= history; row++) {
    await app.container.read(historyStoreProvider).saveProgress(_watched(row));
  }
  if (snapshot != null) {
    await app.container
        .read(homeSnapshotStoreProvider)
        .save(snapshotOf(alphaBase, snapshot));
  }
  if (whileLoading != null) {
    await tester.pumpAndSettle();
    await whileLoading();
  }
  ready.complete();
  views.add(HomeProviders(listed));
  await settle(tester);
  await tester.pumpAndSettle();
  if (live != null) await home.answer(live);
  return home;
}

/// Lets a case start Home twice, as its phone and TV halves do, without
/// drift's warning of a second database: each start's database is its own,
/// in memory, and closes at the case's end. The option is put back after the
/// case, so it never hides another test's second database.
void _allowSecondDatabase() {
  final before = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  addTearDown(
    () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = before,
  );
}

/// A case [description], its clock at 2026-11-26 10:00 until [body] moves it
/// on with its `at`.
void _homeTest(
  String description,
  Future<void> Function(WidgetTester tester, void Function(Duration) at) body,
) => testWidgets(description, (tester) {
  var now = ten;
  return withClock(
    Clock(() => now),
    () => body(tester, (by) => now = now.add(by)),
  );
});

/// Home's page: its vertical scrollable.
Finder get _page => find
    .descendant(
      of: find.byKey(const PageStorageKey<String>('home')),
      matching: find.byType(Scrollable),
    )
    .first;

/// Home's page's offset.
double _pageOffset(WidgetTester tester) =>
    tester.state<ScrollableState>(_page).position.pixels;

/// Whether the phone's pill is shrunk.
bool _pillShrunk(WidgetTester tester) =>
    tester.widget<NfBottomPill>(find.byType(NfBottomPill)).compact;

/// Each offset Home's page takes from [press]'s key until it settles, in
/// order: each place it moves to, and where the first frame after the key
/// finds it. A frame draws the page where it last was, so each frame drawn
/// after the key draws it at one of these.
Future<List<double>> _pageMoves(
  WidgetTester tester,
  Future<void> Function() press,
) async {
  final page = tester.state<ScrollableState>(_page).position;
  final offsets = <double>[];
  void moved() => offsets.add(page.pixels);
  page.addListener(moved);
  tester.binding.scheduleFrameCallback((_) => offsets.add(page.pixels));
  try {
    await press();
    await tester.pumpAndSettle();
  } finally {
    page.removeListener(moved);
  }
  return offsets;
}

/// The NfRail [id] on Home, built.
Finder _rail(String id) => find.byWidgetPredicate(
  (widget) => widget is NfRail && widget.id == id,
  description: 'rail $id',
  skipOffstage: false,
);

/// The offset of the provider rail at [index]'s row, on screen or in the
/// page's cache.
double _railOffset(WidgetTester tester, int index) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: _rail('home-row.$index'),
            matching: find.byType(Scrollable, skipOffstage: false),
            skipOffstage: false,
          )
          .first,
    )
    .position
    .pixels;

/// The offset of the provider rail at [index]'s row once Home's page has
/// built it: the page is scrolled to it, as a wheel would, with no focus
/// moved, so a rail built anew reads its offset from Home's page storage.
Future<double> _builtRailOffset(WidgetTester tester, int index) async {
  final page = tester.state<ScrollableState>(_page).position;
  while (_rail('home-row.$index').evaluate().isEmpty &&
      page.pixels < page.maxScrollExtent) {
    page.jumpTo(math.min(page.pixels + 100, page.maxScrollExtent));
    await tester.pump();
  }
  return _railOffset(tester, index);
}

/// What a screen reader hears of the hero's art: the slide shown and its
/// place.
String? _art(WidgetTester tester) => tester
    .widget<NfInteractive>(
      find.byWidgetPredicate(
        (w) => w is NfInteractive && w.stopId == 'home-hero.art',
        skipOffstage: false,
      ),
    )
    .semanticLabel;

/// The titles of the cards of the provider rail at [index], built, in their
/// order.
List<String> _cardTitles(WidgetTester tester, int index) {
  final cards =
      tester
          .widgetList<NfPosterCard>(
            find.descendant(
              of: _rail('home-row.$index'),
              matching: find.byType(NfPosterCard, skipOffstage: false),
              skipOffstage: false,
            ),
          )
          .toList()
        ..sort((a, b) => a.order!.compareTo(b.order!));
  return [for (final card in cards) card.title];
}

/// The title on the card whose stop is [stop], as its caption reads it.
String _titleIn(WidgetTester tester, String stop) => tester
    .widget<NfPosterCard>(
      find.byWidgetPredicate(
        (w) => w is NfPosterCard && w.stopId == stop,
        description: 'card $stop',
        skipOffstage: false,
      ),
    )
    .title;

/// The title on Continue watching's card whose stop is [stop].
String _continueTitleIn(WidgetTester tester, String stop) => tester
    .widget<NfWideCard>(
      find.byWidgetPredicate(
        (w) => w is NfWideCard && w.stopId == stop,
        description: 'card $stop',
        skipOffstage: false,
      ),
    )
    .title;

/// The builds of Home's screen, of its provider rails, of its hero and of
/// Continue watching, as the framework builds each element
/// (`debugOnRebuildDirtyWidget`), counted from the probe's making to the
/// case's end: the probe is the test's, and lib has none (Ruling 3E-58).
final class _Builds {
  _Builds() {
    final before = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      before?.call(element, builtOnce);
      switch (element.widget) {
        case HomeScreen():
          _screen++;
        case HomeRailView():
          _rails++;
        case HomeHeroView():
          _hero++;
        case HomeContinueView():
          _watching++;
      }
    };
    addTearDown(() => debugOnRebuildDirtyWidget = before);
  }

  int _screen = 0;
  int _rails = 0;
  int _hero = 0;
  int _watching = 0;

  /// The builds [body] makes.
  Future<({int screen, int rails, int hero, int watching})> during(
    Future<void> Function() body,
  ) async {
    final (screen, rails, hero, watching) = (_screen, _rails, _hero, _watching);
    await body();
    return (
      screen: _screen - screen,
      rails: _rails - rails,
      hero: _hero - hero,
      watching: _watching - watching,
    );
  }
}

/// With focus on a row's end tile, its View all pushed over Home, then Back.
Future<void> _coverAndBack(WidgetTester tester) async {
  await press(tester, 'O');
  await tester.pumpAndSettle();
  expect(find.byType(GridPage), findsOneWidget);
  await press(tester, 'B');
  await tester.pumpAndSettle();
  await settle(tester);
  await tester.pumpAndSettle();
  expect(find.byType(GridPage), findsNothing);
}

/// Whether Home shows provider rows with no Continue watching rail above
/// them: what M5 rules out after a drop while the history holds rows.
bool _rowsWithoutContinue() =>
    _rail('home-row.0').evaluate().isNotEmpty &&
    _rail('home-continue').evaluate().isEmpty;

/// The synced feed's list as it lands (plan 3H): two made-up films paused on
/// another device, with no picture, as the router's harness draws none.
final _syncedList = SyncedShown(
  items: [
    syncedItem(id: 101, title: 'Harbor Lights', progress: 0.62),
    syncedItem(id: 303, title: 'Night Ferry', progress: 0.25),
  ],
  fetchedAt: DateTime.utc(2026, 11, 26, 10),
);

/// A reserved synced slot's skeleton row (plan 3H): with Home's rows shown,
/// the rails' list has no skeleton row, so row 0's key is the slot's.
final Finder _slotSkeleton = find.byKey(
  const ValueKey<String>('home.skeleton.row.0'),
  skipOffstage: false,
);

/// Where a case's keys left focus and Home's page: the stop focused, and the
/// page's offset.
typedef _Landing = ({String? stop, double offset});

/// Home's page's offset with focus in its row 1 on a TV: the least that shows
/// the row whole with its foot tvPx(54) over the view's, so the hero stays in
/// view over it (plan 3S, decision 13; `rowRevealOf`). [_providerRowOne] for a
/// provider row; [_syncedRowOne] for the synced row, whose cards say more under
/// their posters; [_continueRowOne] for Continue watching, whose wide pictures
/// are lower.
const double _providerRowOne = 97;
const double _syncedRowOne = 111;
const double _continueRowOne = 55.5;

/// Where focus and Home's page are now ([_Landing]).
_Landing _landing(WidgetTester tester) =>
    (stop: focusedStopId(), offset: _pageOffset(tester));

/// Where the card focused now puts its top: its distance below the top of
/// Home's page's view, by the focus node's rect (plan 3H, Ruling 3H-43).
double _focusedTop(WidgetTester tester) =>
    FocusManager.instance.primaryFocus!.rect.top - tester.getRect(_page).top;

/// Where [_railTop] is for a row after row 1 that focus has entered: its slot
/// starts on the browse keyline, 48 dp down, with the row gap, 28, at its top,
/// which is the rail's own (plan 3I, decision 17).
const double _onKeyline = 48;

/// Where the NfRail [id] puts its top: its distance below the top of Home's
/// page's view.
double _railTop(WidgetTester tester, String id) =>
    tester.getRect(_rail(id)).top - tester.getRect(_page).top;

/// Pumps the frame that a change given just before lands in, then each frame
/// after it until the page settles, and runs [check] after each, with the
/// frame's number, 0 for the frame the change lands in: so [check] reads
/// what each frame drew (plan 3H, Ruling 3H-43).
Future<void> _eachFrame(
  WidgetTester tester,
  void Function(int frame) check,
) async {
  for (var frame = 0; ; frame++) {
    await tester.pump(const Duration(milliseconds: 16));
    check(frame);
    if (!tester.binding.hasScheduledFrame) return;
    expect(frame, lessThan(100), reason: 'the page settles');
  }
}

/// What a TV case of the synced row going and coming back leaves (plan 3H,
/// Ruling 3H-43), each with the focused card's top in the view
/// ([_focusedTop]): where focus and the page were before the row went; once
/// it has gone; once Right has moved focus along the row, for home-row.2
/// alone; and once the row is back.
typedef _GoneAndBack = ({
  _Landing before,
  double beforeTop,
  _Landing gone,
  double goneTop,
  _Landing? right,
  double? rightTop,
  _Landing back,
  double backTop,
});

/// On the TV [tv], the synced list of two over five provider rows, focus
/// walked down onto home-row.[row].0, on the keyline below the synced row;
/// then the row going as the feed gives [gone], and coming back as a sync
/// lands the list again (plan 3H, Ruling 3H-43; the final review's I2).
///
/// In every frame from the going until the page settles, focus stays on the
/// card and its top stays in the view; in the frame the row goes, the card
/// keeps its top. For home-row.2, Right then moves focus along the row. The
/// list landing again takes the landing's own path (N1; Ruling 3H-45, A2):
/// in every frame focus stays on the card and its top in the view, and in
/// the frame the row lands the card keeps its top.
Future<_GoneAndBack> _goneAndBack(
  WidgetTester tester,
  void Function(Duration) at, {
  required DeviceFacts tv,
  required int row,
  required SyncedProgressState gone,
}) async {
  final home = await _start(
    tester,
    at,
    tv: tv,
    synced: _syncedList,
    live: _home(5, 8),
  );
  final why = '${tv == tvLowFacts ? 'TV-low' : 'a 4 GB TV'}, home-row.$row';
  await press(tester, 'D');
  expectFocus('home-synced.0');
  for (var k = 0; k <= row; k++) {
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus('home-row.$k.0');
  }
  final view = tester.getRect(_page).height;
  final before = _landing(tester);
  final beforeTop = _focusedTop(tester);
  expect(beforeTop, inExclusiveRange(0, view), reason: '$why: in view');
  final inView = allOf(greaterThanOrEqualTo(0), lessThan(view));

  // The row goes.
  var card = FocusManager.instance.primaryFocus;
  home.synced.give(gone);
  await _eachFrame(tester, (frame) {
    final reason = '$why, the row going, frame $frame';
    expect(FocusManager.instance.primaryFocus, same(card), reason: reason);
    final top = _focusedTop(tester);
    if (frame == 0) {
      expect(
        top,
        moreOrLessEquals(beforeTop),
        reason: '$reason: the card keeps its top in the frame the row goes',
      );
    }
    expect(top, inView, reason: '$reason: the card in view');
  });
  await tester.pumpAndSettle();
  expect(
    home.container.read(homeControllerProvider).synced,
    isEmpty,
    reason: '$why: the row went',
  );
  final goneLanding = _landing(tester);
  final goneTop = _focusedTop(tester);

  // Right, along the row.
  _Landing? right;
  double? rightTop;
  if (row == 2) {
    await press(tester, 'R');
    await tester.pumpAndSettle();
    right = _landing(tester);
    rightTop = _focusedTop(tester);
  }

  // The list lands again.
  card = FocusManager.instance.primaryFocus;
  final landingTop = _focusedTop(tester);
  home.synced.give(_syncedList);
  await _eachFrame(tester, (frame) {
    final reason = '$why, the row back, frame $frame';
    expect(FocusManager.instance.primaryFocus, same(card), reason: reason);
    final top = _focusedTop(tester);
    if (frame == 0) {
      expect(
        top,
        moreOrLessEquals(landingTop),
        reason: '$reason: the card keeps its top in the frame the row lands',
      );
    }
    expect(top, inView, reason: '$reason: the card in view');
  });
  await tester.pumpAndSettle();
  expect(
    home.container.read(homeControllerProvider).synced,
    isNotEmpty,
    reason: '$why: the row is back',
  );
  return (
    before: before,
    beforeTop: beforeTop,
    gone: goneLanding,
    goneTop: goneTop,
    right: right,
    rightTop: rightTop,
    back: _landing(tester),
    backTop: _focusedTop(tester),
  );
}

/// The synced row going while a TV's focus is on a provider row below it
/// (plan 3H, Ruling 3H-43; the final review's I2), the feed giving [gone]:
/// on a 4 GB TV, then on TV-low, which lands where it does at each step
/// ([_goneAndBack]).
///
/// - home-row.2.0, on the keyline: in the frame the row goes, the page moves
///   up by the row's slot, so the card keeps its top, on the keyline, where
///   the engine's refocus leaves it; Right reveals home-row.2.1 on the same
///   keyline, the page where it was; the list landing again puts the page
///   back where it was before the row went, the card on the keyline.
/// - home-row.0.0, on the keyline below the synced row as row 1: it is row 1
///   once the synced row has gone, and whole in the view, so it keeps its top
///   and nothing moves (plan 3S, decision 13); the list landing again leaves
///   it on the keyline, where it was (N1).
Future<void> _expectGoingKeepsFocusedRow(
  WidgetTester tester,
  void Function(Duration) at, {
  required SyncedProgressState gone,
}) async {
  for (final row in [2, 0]) {
    final mid = await _goneAndBack(
      tester,
      at,
      tv: tvMidFacts,
      row: row,
      gone: gone,
    );
    final why = 'home-row.$row';
    if (row == 2) {
      expect(mid.gone.stop, 'home-row.2.0', reason: why);
      expect(
        mid.goneTop,
        moreOrLessEquals(mid.beforeTop),
        reason: '$why: on the keyline, where it sat',
      );
      expect(
        mid.gone.offset,
        lessThan(mid.before.offset),
        reason: '$why: the page moved up by the slot',
      );
      expect(mid.right, (
        stop: 'home-row.2.1',
        offset: mid.gone.offset,
      ), reason: '$why: Right, the page where it was');
      expect(
        mid.rightTop,
        moreOrLessEquals(mid.beforeTop),
        reason: '$why: Right, on the keyline',
      );
      expect(mid.back, (stop: 'home-row.2.1', offset: mid.before.offset));
      expect(
        mid.backTop,
        moreOrLessEquals(mid.beforeTop),
        reason: '$why: back, on the keyline',
      );
    } else {
      expect(mid.gone.stop, 'home-row.0.0', reason: why);
      expect(
        mid.goneTop,
        moreOrLessEquals(mid.beforeTop),
        reason: '$why: row 1 now, whole where it sat',
      );
      expect(mid.back, (stop: 'home-row.0.0', offset: mid.before.offset));
    }
    final low = await _goneAndBack(
      tester,
      at,
      tv: tvLowFacts,
      row: row,
      gone: gone,
    );
    expect(low, mid, reason: '$why: TV-low lands where a 4 GB TV lands');
  }
}

/// The extent the synced row's slot was last laid out at, or null while the
/// page holds no slot: the page's one list of fixed extents, since the rails'
/// is a list of rows each as high as its shape says (plan 3H, Ruling 3H-45, A2;
/// plan 3I, decision 24).
double? _syncedSlotExtent(WidgetTester tester) {
  final lists = find
      .descendant(
        of: _page,
        matching: find.byWidgetPredicate(
          (w) => w is SliverFixedExtentList,
          skipOffstage: false,
        ),
        skipOffstage: false,
      )
      .evaluate()
      .toList();
  if (lists.isEmpty) return null;
  return (lists.single.renderObject! as RenderSliver).geometry!.scrollExtent;
}

/// What a TV's synced row landing with no reservation leaves (plan 3H,
/// Ruling 3H-45, A2): the page's offset and the focused card's top at each
/// frame from the landing's until the page settles, where focus and the page
/// settle, and Home as the case runs it.
typedef _Lands = ({
  List<(double, double)> frames,
  _Landing settled,
  _Home home,
});

/// On the TV [tv], the synced feed waiting with no reservation above five
/// provider rows, no Continue watching, and focus walked down onto
/// home-row.[row].0: by the hero for row 0, row 1, else on the keyline; then
/// the synced list lands (plan 3H, Ruling 3H-45, A2).
///
/// In every frame from the landing until the page settles, focus stays on
/// the card and its top stays in the view. In the landing's frame the card
/// keeps its top: the page drawn moved by the slot's extent as that frame
/// laid the slot out.
Future<_Lands> _lands(
  WidgetTester tester,
  void Function(Duration) at, {
  required DeviceFacts tv,
  required int row,
}) async {
  final home = await _start(
    tester,
    at,
    tv: tv,
    synced: const SyncedWaiting(),
    live: _home(5, 8),
  );
  final why = '${tv == tvLowFacts ? 'TV-low' : 'a 4 GB TV'}, home-row.$row';
  expect(_slotSkeleton, findsNothing, reason: '$why: no reservation');
  for (var k = 0; k <= row; k++) {
    await press(tester, 'D');
    await tester.pumpAndSettle();
    expectFocus('home-row.$k.0');
  }
  if (row == 0) {
    expect(_pageOffset(tester), _providerRowOne, reason: '$why: row 1');
  }
  final view = tester.getRect(_page).height;
  final inView = allOf(greaterThanOrEqualTo(0), lessThan(view));
  final offset = _pageOffset(tester);
  final top = _focusedTop(tester);
  expect(top, inView, reason: '$why: in view');
  final card = FocusManager.instance.primaryFocus;
  final frames = <(double, double)>[];
  // The offset each frame drew: read once the frame is done, before the
  // engine's refocus, a microtask after the frame, can move the page.
  var drawn = offset;
  var noting = true;
  // A callback left after a failure reads nothing in the next case.
  addTearDown(() => noting = false);
  void noteNextFrame() => tester.binding.addPostFrameCallback((_) {
    if (noting) drawn = _pageOffset(tester);
  });
  noteNextFrame();
  home.synced.give(_syncedList);
  await _eachFrame(tester, (frame) {
    final reason = '$why, the row landing, frame $frame';
    expect(FocusManager.instance.primaryFocus, same(card), reason: reason);
    frames.add((drawn, _focusedTop(tester)));
    noteNextFrame();
    if (frame == 0) {
      expect(
        frames.last.$2,
        moreOrLessEquals(top),
        reason: '$reason: the card keeps its top in the frame the row lands',
      );
      expect(
        frames.last.$1 - offset,
        moreOrLessEquals(_syncedSlotExtent(tester)!),
        reason:
            "$reason: the page moved by the slot's extent, as the frame laid "
            'the slot out',
      );
    }
    expect(frames.last.$2, inView, reason: '$reason: the card in view');
  });
  noting = false;
  await tester.pumpAndSettle();
  expect(
    home.container.read(homeControllerProvider).synced,
    isNotEmpty,
    reason: '$why: the row landed',
  );
  return (frames: frames, settled: _landing(tester), home: home);
}

/// Each offset Home's page is drawn at while [body] runs and until the page
/// settles: read once each frame is done, before the engine's focus, a
/// microtask after the frame, can move the page. A frame with no page reads
/// none (plan 3H, Ruling 3H-45, A4).
Future<List<double>> _drawnOffsets(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  final offsets = <double>[];
  var noting = true;
  // A callback left after a failure reads nothing in the next case.
  addTearDown(() => noting = false);
  void noteNextFrame() => tester.binding.addPostFrameCallback((_) {
    if (!noting) return;
    if (_page.evaluate().isNotEmpty) offsets.add(_pageOffset(tester));
    noteNextFrame();
  });
  noteNextFrame();
  await body();
  await tester.pumpAndSettle();
  noting = false;
  return offsets;
}

/// On the TV [tv], Continue watching's two titles above the synced row of
/// [synced] above five provider rows, so the synced row is row 2: focus
/// walked down onto home-synced.0, on the keyline; then the row goes, as a
/// sync lands an empty list or, with [remove], as the card's Remove from
/// Trakt, through its menu and the confirm, empties the row; or, with
/// [cover], as a sync lands an empty list while the card's `menu`, or
/// Remove's `confirm`, is over Home with focus (plan 3H, Ruling 3H-45, A3).
///
/// In every frame from the change until the page settles, the page's offset
/// is the one before the going, and no frame draws a focused card out of
/// view. In the going's frame, the first without the synced rail, the first
/// provider row's rail takes the synced rail's top. Once settled, focus is on
/// home-row.0.0, on the keyline where the synced card sat. Under a cover,
/// focus stays in it; Back then closes it, and Home's entry rule, the card
/// it remembered gone, gives focus to Continue watching, by the hero.
Future<void> _goesWithFocusInRow(
  WidgetTester tester,
  void Function(Duration) at, {
  required DeviceFacts tv,
  required SyncedShown synced,
  bool remove = false,
  String? cover,
}) async {
  final home = await _start(
    tester,
    at,
    tv: tv,
    history: 2,
    synced: synced,
    live: _home(5, 8),
  );
  final why = [tv == tvLowFacts ? 'TV-low' : 'a 4 GB TV', ?cover].join(', ');
  await press(tester, 'D');
  await tester.pumpAndSettle();
  expectFocus('home-continue.0');
  await press(tester, 'D');
  await tester.pumpAndSettle();
  expectFocus('home-synced.0');
  final view = tester.getRect(_page).height;
  final inView = allOf(greaterThanOrEqualTo(0), lessThan(view));
  final offset = _pageOffset(tester);
  expect(offset, greaterThan(0), reason: '$why: row 2, on the keyline');
  final top = _focusedTop(tester);
  final railTop = _railTop(tester, 'home-synced');
  if (remove || cover != null) {
    // The menu; then Remove from Trakt, and the confirm's Cancel focused;
    // then its Remove.
    await press(tester, 'M');
    await tester.pumpAndSettle();
    expectFocus('menu.0');
    if (cover != 'menu') {
      await press(tester, 'D');
      expectFocus('menu.1');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('confirm.cancel');
    }
    if (remove) {
      await press(tester, 'R');
      expectFocus('confirm.ok');
    }
  }
  // The offset each frame drew: read once the frame is done, before the
  // engine's focus, a microtask after the frame, can move the page.
  var drawn = offset;
  var noting = true;
  // A callback left after a failure reads nothing in the next case.
  addTearDown(() => noting = false);
  void noteNextFrame() => tester.binding.addPostFrameCallback((_) {
    if (noting) drawn = _pageOffset(tester);
  });
  noteNextFrame();
  if (remove) {
    // OK on the confirm's Remove, each frame after it read.
    await tester.sendKeyEvent(
      LogicalKeyboardKey.select,
      platform: 'android',
      physicalKey: PhysicalKeyboardKey.enter,
    );
  } else {
    home.synced.give(_syncedOf(const []));
  }
  int? gone;
  await _eachFrame(tester, (frame) {
    final reason = '$why, frame $frame';
    expect(
      drawn,
      moreOrLessEquals(offset),
      reason: "$reason: the page's offset before the going",
    );
    noteNextFrame();
    if (gone == null && _rail('home-synced').evaluate().isEmpty) {
      gone = frame;
      expect(
        _railTop(tester, 'home-row.0'),
        moreOrLessEquals(railTop),
        reason:
            "$reason, the row going: the first provider row takes the synced "
            "row's place",
      );
    }
    final stop = focusedStopId();
    if (stop != null && stop.startsWith('home-')) {
      expect(_focusedTop(tester), inView, reason: '$reason: $stop in view');
    }
  });
  noting = false;
  await tester.pumpAndSettle();
  if (remove) expect(home.synced.removeCalls, [synced.items.single]);
  expect(gone, isNotNull, reason: '$why: the row went');
  expect(_rail('home-synced'), findsNothing, reason: '$why: the row went');
  if (cover != null) {
    expectFocus(cover == 'menu' ? 'menu.0' : 'confirm.cancel');
    expect(_pageOffset(tester), moreOrLessEquals(offset), reason: why);
    await press(tester, 'B');
    await tester.pumpAndSettle();
    expectFocus('home-continue.0');
    expect(_pageOffset(tester), _continueRowOne, reason: '$why: row 1');
    return;
  }
  expectFocus('home-row.0.0');
  expect(
    _focusedTop(tester),
    moreOrLessEquals(top),
    reason: '$why: on the keyline where the synced card sat',
  );
  expect(_pageOffset(tester), moreOrLessEquals(offset), reason: why);
}

/// Made-up films paused on another device (plan 3H, Task 3H-7b), with no
/// picture: Harbor Lights and Night Ferry are [_syncedList]'s, and Salt Road
/// is a title paused since, which a later sync puts at the front.
final _harbor = syncedItem(id: 101, title: 'Harbor Lights', progress: 0.62);
final _night = syncedItem(id: 303, title: 'Night Ferry', progress: 0.25);
final _glass = syncedItem(id: 202, title: 'Glass Coast', progress: 0.4);
final _paper = syncedItem(id: 404, title: 'Paper Moon', progress: 0.7);
final _copper = syncedItem(id: 505, title: 'Copper Hill', progress: 0.3);
final _amber = syncedItem(id: 707, title: 'Amber Gate', progress: 0.55);
final _salt = syncedItem(id: 606, title: 'Salt Road', progress: 0.1);

/// Twelve made-up films paused on another device, `Stand-in 0` to `Stand-in
/// 11`, with no picture (Task 3H-7b's review, Important 1): enough that the
/// synced rail, scrolled to its tenth card, builds no card at its front.
final _twelve = [
  for (var i = 0; i < 12; i++)
    syncedItem(id: 800 + i, title: 'Stand-in $i', progress: 0.5),
];

/// The synced feed's list of [items], newest paused first, as a sync lands
/// it.
SyncedShown _syncedOf(List<SyncedItem> items) =>
    SyncedShown(items: items, fetchedAt: DateTime.utc(2026, 11, 26, 10));

/// The offset of the synced row's rail, on screen or in the page's cache.
double _syncedOffset(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: _rail('home-synced'),
            matching: find.byType(Scrollable, skipOffstage: false),
            skipOffstage: false,
          )
          .first,
    )
    .position
    .pixels;

/// With focus on a synced card on a TV: its menu opened by the Menu key,
/// Remove from Trakt picked, its confirm's Remove pressed, and the remove
/// let land.
Future<void> _removeFromTrakt(WidgetTester tester) async {
  await press(tester, 'M');
  await tester.pumpAndSettle();
  expectFocus('menu.0');
  await press(tester, 'D');
  expectFocus('menu.1');
  await press(tester, 'O');
  await tester.pumpAndSettle();
  // Cancel focused (M23); Remove beside it.
  expectFocus('confirm.cancel');
  await press(tester, 'R');
  expectFocus('confirm.ok');
  await press(tester, 'O');
  await tester.pumpAndSettle();
  await settle(tester);
  await tester.pumpAndSettle();
}

void main() {
  // 3E's TV bands (Ruling 3E-14; Ruling 3E-43(b), the gathered rule 3).
  _homeTest(
    "TV: Home's bands are the pill, the hero, Continue watching, then each "
    'row entered on its remembered card, end tiles last; first focus on the '
    'hero, which is one stop',
    (tester, at) async {
      await _start(tester, at, history: 3, live: _home(4, 8));
      expectFocus('home-hero.art');
      // The header band, over the hero's band.
      await press(tester, 'U');
      expectFocus('home-pill');
      await press(tester, 'D');
      expectFocus('home-hero.art');
      // Continue watching, then the provider rows.
      await press(tester, 'D');
      expectFocus('home-continue.0');
      await press(tester, 'R');
      expectFocus('home-continue.1');
      await press(tester, 'D');
      expectFocus('home-row.0.0');
      // The row's end tile is its last stop: Right on it stays.
      await press(tester, 'RRRRRRRR');
      expectFocus('home-row.0.end');
      await press(tester, 'R');
      expectFocus('home-row.0.end');
      await press(tester, 'D');
      expectFocus('home-row.1.0');
      await press(tester, 'RR');
      expectFocus('home-row.1.2');
      // Each row is entered on its remembered card.
      await press(tester, 'U');
      expectFocus('home-row.0.end');
      await press(tester, 'U');
      expectFocus('home-continue.1');
      await press(tester, 'D');
      expectFocus('home-row.0.end');
      await press(tester, 'D');
      expectFocus('home-row.1.2');
      // Up through the rows to the hero, then the pill.
      await press(tester, 'UUU');
      expectFocus('home-hero.art');
      await press(tester, 'U');
      expectFocus('home-pill');
    },
  );

  // Plan 3H (Task 3H-7b; Ruling 3H-13): the synced row is a band of its own,
  // between Continue watching and the provider rows, entered on its
  // remembered card. Continue watching is row 1, by the hero; the synced row
  // after it takes the browse keyline.
  _homeTest(
    'TV: the bands are the pill, the hero, Continue watching, the synced row, '
    'then each provider row, each entered on its remembered card',
    (tester, at) async {
      await _start(
        tester,
        at,
        history: 2,
        synced: _syncedList,
        live: _home(4, 8),
      );
      expectFocus('home-hero.art');
      await press(tester, 'U');
      expectFocus('home-pill');
      await press(tester, 'D');
      expectFocus('home-hero.art');
      // Continue watching, row 1: the least that shows it whole.
      await press(tester, 'D');
      expectFocus('home-continue.0');
      await press(tester, 'R');
      expectFocus('home-continue.1');
      await tester.pumpAndSettle();
      expect(_pageOffset(tester), _continueRowOne);
      // The synced row, row 2: on the keyline.
      await press(tester, 'D');
      expectFocus('home-synced.0');
      await press(tester, 'R');
      expectFocus('home-synced.1');
      await tester.pumpAndSettle();
      expect(_railTop(tester, 'home-synced'), _onKeyline);
      // Then the provider rows.
      await press(tester, 'D');
      expectFocus('home-row.0.0');
      await press(tester, 'RR');
      expectFocus('home-row.0.2');
      await press(tester, 'D');
      expectFocus('home-row.1.0');
      // Each row is entered on its remembered card.
      await press(tester, 'U');
      expectFocus('home-row.0.2');
      await press(tester, 'U');
      expectFocus('home-synced.1');
      await press(tester, 'U');
      expectFocus('home-continue.1');
      await press(tester, 'D');
      expectFocus('home-synced.1');
      await press(tester, 'D');
      expectFocus('home-row.0.2');
      // Up through the rows to the hero, then the pill.
      await press(tester, 'UUU');
      expectFocus('home-hero.art');
      await press(tester, 'U');
      expectFocus('home-pill');
    },
  );

  _homeTest('TV: Down from the pill enters the hero, and Down from it Continue '
      "watching; Left from a row's first card enters the rail", (
    tester,
    at,
  ) async {
    await _start(tester, at, history: 2, live: _home(3, 6));
    await press(tester, 'U');
    expectFocus('home-pill');
    await press(tester, 'D');
    expectFocus('home-hero.art');
    await press(tester, 'D');
    expectFocus('home-continue.0');
    await press(tester, 'L');
    expectFocus('rail.home');
    await press(tester, 'R');
    expectFocus('home-continue.0');
    await press(tester, 'D');
    expectFocus('home-row.0.0');
    await press(tester, 'L');
    expectFocus('rail.home');
    await press(tester, 'R');
    expectFocus('home-row.0.0');
  });

  _homeTest('TV: with focus in row 1 the page scrolls the least that shows the row '
      'whole, with the hero in view; with Continue watching present the first '
      'provider row is row 2, on the keyline', (tester, at) async {
    // The row [id] whole, its foot tvPx(54) over the view's, and the hero, the
    // greater part of its 280 dp, over it.
    void rowOne(String id, double offset) {
      expect(_pageOffset(tester), offset, reason: id);
      expect(
        tester.getRect(_page).bottom - tester.getRect(_rail(id)).bottom,
        moreOrLessEquals(tvPx(54)),
        reason: '$id whole over the foot',
      );
      expect(
        tester.getRect(find.byType(NfHero)).bottom,
        greaterThan(tester.getRect(_page).top + 200),
        reason: '$id: the hero in view',
      );
    }

    // No Continue watching: row 1 is the first provider row.
    await _start(tester, at, live: _home(4, 10));
    await press(tester, 'D');
    expectFocus('home-row.0.0');
    await tester.pumpAndSettle();
    rowOne('home-row.0', _providerRowOne);
    await press(tester, 'RRRR');
    expect(_pageOffset(tester), _providerRowOne);
    await press(tester, 'D');
    expectFocus('home-row.1.0');
    await tester.pumpAndSettle();
    final rowTwo = _pageOffset(tester);
    expect(rowTwo, greaterThan(_providerRowOne), reason: 'row 2 scrolls it');
    expect(_railTop(tester, 'home-row.1'), _onKeyline);
    await press(tester, 'U');
    expectFocus('home-row.0.4');
    await tester.pumpAndSettle();
    rowOne('home-row.0', _providerRowOne);

    // With Continue watching, it is row 1, and the first provider row is
    // row 2 (M21).
    await _start(tester, at, history: 2, live: _home(4, 10));
    await press(tester, 'D');
    expectFocus('home-continue.0');
    await tester.pumpAndSettle();
    rowOne('home-continue', _continueRowOne);
    await press(tester, 'D');
    expectFocus('home-row.0.0');
    await tester.pumpAndSettle();
    expect(_railTop(tester, 'home-row.0'), _onKeyline);
    expect(
      tester.getRect(findStop('home-row.0.0')).bottom,
      lessThanOrEqualTo(tester.getRect(_page).bottom),
      reason: 'the focused row in view',
    );
  });

  // Plan 3E's lever 1 (Rulings 3E-24 and 3E-69): on TV-low the page builds
  // no rail beyond its view, so a row below the one focused may not be built
  // yet: the second provider row, below the view until row 1 has brought its
  // head in. Two Downs with no frame between them, from the hero, go there
  // before that, and enter it as the engine would, on its remembered card, else
  // its first. A held Down walks every row.
  _homeTest(
    'TV-low: two Downs at once from the hero enter the second provider row '
    'as it builds, on its remembered card; with focus in row 1 its head shows, '
    'built; a held Down walks every row',
    (tester, at) async {
      Future<void> twoDowns() async {
        expectFocus('home-hero.art');
        expect(_pageOffset(tester), 0, reason: 'the page at its top');
        expect(_rail('home-row.1'), findsNothing, reason: 'below the view');
        for (var i = 0; i < 2; i++) {
          await hold(tester, 'D', repeats: 0, wait: (_) async {});
        }
        await tester.pumpAndSettle();
      }

      await _start(tester, at, live: _home(5, 8));
      await twoDowns();
      expectFocus('home-row.1.0');
      final rowTwo = _pageOffset(tester);
      expect(rowTwo, greaterThan(_providerRowOne), reason: 'on the keyline');
      await press(tester, 'RR');
      expectFocus('home-row.1.2');
      // Back in row 1, whose place leaves the head of row 2 in view.
      await press(tester, 'U');
      await tester.pumpAndSettle();
      expectFocus('home-row.0.0');
      expect(_pageOffset(tester), _providerRowOne);
      expect(_rail('home-row.1'), findsOneWidget, reason: 'its head in view');
      await press(tester, 'D');
      expectFocus('home-row.1.2');
      // On the hero row 2 goes again, and is built anew on the card it
      // remembers.
      await press(tester, 'UU');
      await tester.pumpAndSettle();
      await twoDowns();
      expectFocus('home-row.1.2');
      expect(_pageOffset(tester), rowTwo);
      // A held Down from row 1 walks every row, to the last.
      await press(tester, 'U');
      expectFocus('home-row.0.0');
      await hold(tester, 'D', repeats: 3);
      expectFocus('home-row.4.0');
    },
  );

  // Plan 3S, Task 3S-1b: a held key outruns the frames that build the rows on
  // any TV, and a press into a row not built yet was lost there (plan 3F's
  // host probe). Home goes by the rule Explore has (`RowWalk`), on both TV
  // classes: each repeat counts one row, and so does each press.
  _homeTest(
    'TV: a Down and an Up held with no frame between their repeats, and '
    'presses faster than the frames, count one row each, past a reserved '
    'slot too, and land where presses a frame apart do',
    (tester, at) async {
      Future<void> none(Duration _) async {}
      for (final tv in [tvLowFacts, tvMidFacts]) {
        for (final reserved in [false, true]) {
          final why = '$tv, ${reserved ? 'a reserved slot' : 'the synced row'}';
          await _start(
            tester,
            at,
            tv: tv,
            history: 2,
            synced: reserved ? const SyncedWaiting() : _syncedList,
            syncedExpected: reserved,
            live: _home(8, 8),
          );
          await press(tester, 'DDDDDD');
          await tester.pumpAndSettle();
          final landing = _landing(tester);
          expect(
            landing.stop,
            reserved ? 'home-row.4.0' : 'home-row.3.0',
            reason: why,
          );

          await hold(tester, 'U', repeats: 5, wait: none);
          await tester.pumpAndSettle();
          expect(_landing(tester), (
            stop: 'home-hero.art',
            offset: 0.0,
          ), reason: '$why: up');
          await hold(tester, 'D', repeats: 5, wait: none);
          await tester.pumpAndSettle();
          expect(_landing(tester), landing, reason: '$why: down');
          for (final key in 'UUUUUU'.split('')) {
            await hold(tester, key, repeats: 0, wait: none);
          }
          await tester.pumpAndSettle();
          expect(_landing(tester), (
            stop: 'home-hero.art',
            offset: 0.0,
          ), reason: '$why: six Ups');
          for (final key in 'DDDUDDDD'.split('')) {
            await hold(tester, key, repeats: 0, wait: none);
          }
          await tester.pumpAndSettle();
          expect(_landing(tester), landing, reason: '$why: there and back');
        }
      }
    },
  );

  // I1 (Ruling 3E-70): on TV-low a single Up glides, over 240 ms, and the row
  // above the one it brings in enters the view only near the glide's end. A
  // second Up before then leads into a row the page hasn't built: it lands on
  // that row, as a 4 GB TV's does, whose cache extent holds the row, with the
  // page where that row's reveal puts it. The clock moves between the
  // presses, as a person's taps lie apart: the first Up comes more than
  // kRepeatWindow after the press before it, so it glides, and the second
  // 50 ms after the first, part of a run, so its reveal jumps.
  _homeTest(
    'TV-low: a second Up while the first still glides lands where a 4 GB '
    "TV's does, on the row it leads to: from row 6, and from row 3 into row 1, "
    "by the hero",
    (tester, at) async {
      await _start(tester, at, live: _home(12, 8));
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('home-row.0.0');
      // Down to row 6, each press settled, noting the page's offset on each
      // row.
      final offsets = [_pageOffset(tester)];
      for (var row = 1; row <= 5; row++) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('home-row.$row.0');
        offsets.add(_pageOffset(tester));
      }

      // Up, then Up again 50 ms later, while the first glides: the row the
      // second leads to, [unbuilt], isn't built yet.
      Future<void> twoUps({
        required String gliding,
        required String unbuilt,
      }) async {
        at(const Duration(seconds: 1));
        await press(tester, 'U', between: const Duration(milliseconds: 50));
        expectFocus(gliding);
        expect(
          _rail(unbuilt),
          findsNothing,
          reason: 'the glide has not brought it in yet',
        );
        at(const Duration(milliseconds: 50));
        await press(tester, 'U');
        await tester.pumpAndSettle();
      }

      // From row 6: row 5, then row 4, on the keyline.
      await twoUps(gliding: 'home-row.4.0', unbuilt: 'home-row.3');
      expectFocus('home-row.3.0');
      expect(_pageOffset(tester), offsets[3], reason: 'row 4 on the keyline');

      // From row 3: row 2, then row 1, where the Down from the hero put it.
      await press(tester, 'U');
      await tester.pumpAndSettle();
      expectFocus('home-row.2.0');
      await twoUps(gliding: 'home-row.1.0', unbuilt: 'home-row.0');
      expectFocus('home-row.0.0');
      expect(offsets.first, _providerRowOne);
      expect(_pageOffset(tester), offsets.first, reason: 'row 1 by the hero');
    },
  );

  // Task 3S-1b's review: the rule keeps the row a held key goes to until focus
  // lands there. When the provider's answer holds fewer rows than the saved ones
  // that show, that row may be gone.
  _homeTest(
    'TV-low: a Down held through the saved rows as the answer brings fewer '
    'leaves no press dead',
    (tester, at) async {
      for (final landed in [false, true]) {
        final home = await _start(tester, at, snapshot: _home(9, 8));
        expectFocus('home-hero.art');
        await hold(tester, 'D', repeats: 7, wait: (_) async {});
        if (landed) await tester.pumpAndSettle();
        await home.answer(_home(4, 8));
        await tester.pumpAndSettle();
        const bands = [
          'home-hero.art',
          'home-row.0.0',
          'home-row.1.0',
          'home-row.2.0',
          'home-row.3.0',
        ];
        var band = bands.indexOf(focusedStopId() ?? '');
        final why = landed ? 'after it landed' : 'while it waits';
        expect(band, isNonNegative, reason: '$why: ${focusedStopId()}');
        // Down to the last row, and up to the hero.
        for (final key in 'DDDDUUUU'.split('')) {
          await press(tester, key);
          await tester.pumpAndSettle();
          band = (band + (key == 'U' ? -1 : 1)).clamp(0, bands.length - 1);
          expect(focusedStopId(), bands[band], reason: '$why: $key');
          if (band == 0) break;
        }
      }
    },
  );

  // N1 (Ruling 3E-71): the rule's jump takes the page where a 4 GB TV, whose
  // cache extent holds the row, puts the row it leads to: the row's slot, the
  // row gap at its top included, on the keyline, as the engine's reveal puts
  // it, or by the hero for row 1. No frame of the jump draws the page further
  // down than that place, and the page ends there. The rule jumps on two Downs
  // at once from the hero, and on a quick Up into row 1: a second Up 50 ms
  // after the first, while the first still glides, as in I1's case. A Down from
  // row 1 at rest, which has the head of row 2 in view, is the engine's.
  _homeTest(
    'TV-low: the first Down from row 1, two at once from the hero, and a quick '
    "Up into row 1, take the page to a 4 GB TV's place for the row, with no "
    'frame past it',
    (tester, at) async {
      // A 4 GB TV: the page's place for row 1, and for row 2.
      await _start(tester, at, tv: tvMidFacts, live: _home(5, 8));
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('home-row.0.0');
      final rowOne = _pageOffset(tester);
      expect(
        _rail('home-row.1'),
        findsOneWidget,
        reason: 'its cache extent holds it',
      );
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('home-row.1.0');
      final rowTwo = _pageOffset(tester);
      expect(rowTwo, greaterThan(rowOne), reason: 'row 2 scrolls the page');

      // TV-low: the first Down from row 1, into row 2, whose head it has built;
      // then two at once from the hero, into row 2, which isn't built.
      for (final atOnce in [false, true]) {
        final why = atOnce ? 'at once' : 'from row 1 at rest';
        await _start(tester, at, live: _home(5, 8));
        if (!atOnce) {
          await press(tester, 'D');
          await tester.pumpAndSettle();
          expectFocus('home-row.0.0');
          expect(_pageOffset(tester), rowOne);
        }
        expect(
          _rail('home-row.1'),
          atOnce ? findsNothing : findsOneWidget,
          reason: why,
        );
        final down = await _pageMoves(tester, () async {
          if (atOnce) await hold(tester, 'D', repeats: 0, wait: (_) async {});
          await hold(tester, 'D', repeats: 0, wait: (_) async {});
        });
        expectFocus('home-row.1.0');
        expect(
          down,
          everyElement(lessThanOrEqualTo(rowTwo)),
          reason: "$why: never further down than a 4 GB TV's place",
        );
        expect(_pageOffset(tester), rowTwo, reason: "$why: a 4 GB TV's place");
      }

      // A quick Up into row 1, from row 3: Up, and Up again 50 ms later,
      // while the first glides and row 1 isn't built.
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('home-row.2.0');
      at(const Duration(seconds: 1));
      await press(tester, 'U', between: const Duration(milliseconds: 50));
      expectFocus('home-row.1.0');
      expect(
        _rail('home-row.0'),
        findsNothing,
        reason: 'the glide has not brought it in yet',
      );
      at(const Duration(milliseconds: 50));
      final up = await _pageMoves(tester, () => press(tester, 'U'));
      expectFocus('home-row.0.0');
      expect(
        up,
        everyElement(lessThanOrEqualTo(rowOne)),
        reason: "never further down than a 4 GB TV's place",
      );
      expect(_pageOffset(tester), rowOne, reason: "a 4 GB TV's place");
    },
  );

  // Plan 3H (Task 3H-7a; Rulings 3H-13 and 3H-21; the pre-flight's C1, I5,
  // N2 and M9): on TV-low Home's lists build nothing while they lie wholly
  // past the view, so with the synced row showing the first provider row
  // below it isn't built at the page's top, only once the synced row, as row 1,
  // has brought its head in. The key rule covers every row of
  // Home's: an Up or a Down into the next row that holds a stop, past a
  // reserved slot's skeleton, which holds none, takes the page where the
  // engine's reveal puts that row when the page hasn't built it, and enters
  // it; the hero and Continue watching, which the page always builds, take it
  // for Down alone. Each landing is compared with a 4 GB TV's, whose cache
  // extent holds the row and whose engine goes past a skeleton: the stop
  // focused, and the page's offset.
  _homeTest(
    'TV-low: Down from the synced row as row 1 enters the first provider row '
    "on the keyline, and so do two Downs at once from the hero, which the page "
    "hasn't built it for; below Continue watching, two Downs a frame apart, and "
    'three at once, do',
    (tester, at) async {
      // [downs] Downs with no frame between them, from the hero at the page's
      // top.
      Future<_Landing> atOnce(
        DeviceFacts tv,
        int downs, {
        required int history,
      }) async {
        await _start(
          tester,
          at,
          tv: tv,
          history: history,
          synced: _syncedList,
          live: _home(5, 8),
        );
        expectFocus('home-hero.art');
        if (tv == tvLowFacts) {
          expect(_rail('home-row.0'), findsNothing, reason: 'not built yet');
        }
        for (var i = 0; i < downs; i++) {
          await hold(tester, 'D', repeats: 0, wait: (_) async {});
        }
        await tester.pumpAndSettle();
        return _landing(tester);
      }

      // The synced row as row 1.
      Future<_Landing> rowOne(DeviceFacts tv) async {
        await _start(
          tester,
          at,
          tv: tv,
          synced: _syncedList,
          live: _home(5, 8),
        );
        expectFocus('home-hero.art');
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('home-synced.0');
        expect(_pageOffset(tester), _syncedRowOne);
        expect(_rail('home-row.0'), findsOneWidget, reason: 'its head in view');
        await press(tester, 'D');
        await tester.pumpAndSettle();
        return _landing(tester);
      }

      final asRowOne = await rowOne(tvMidFacts);
      expect(asRowOne.stop, 'home-row.0.0');
      expect(asRowOne.offset, greaterThan(_syncedRowOne), reason: 'keyline');
      for (final tv in [tvLowFacts, tvMidFacts]) {
        expect(await rowOne(tv), asRowOne, reason: '$tv');
        expect(await atOnce(tv, 2, history: 0), asRowOne, reason: '$tv');
      }

      // Below Continue watching, row 1: Down into the synced row, whose head
      // shows, and Down again a frame later, 16 ms, the clock moved past the
      // repeat window, while the page glides to it.
      Future<_Landing> secondDown(DeviceFacts tv) async {
        await _start(
          tester,
          at,
          tv: tv,
          history: 2,
          synced: _syncedList,
          live: _home(5, 8),
        );
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('home-continue.0');
        expect(_rail('home-synced'), findsOneWidget, reason: 'its head shows');
        at(const Duration(seconds: 1));
        await press(tester, 'D', between: const Duration(milliseconds: 16));
        expectFocus('home-synced.0');
        if (tv == tvLowFacts) {
          expect(_rail('home-row.0'), findsNothing, reason: 'not built yet');
        }
        at(const Duration(milliseconds: 16));
        await press(tester, 'D');
        await tester.pumpAndSettle();
        return _landing(tester);
      }

      final belowContinue = await secondDown(tvMidFacts);
      expect(belowContinue.stop, 'home-row.0.0');
      expect(await secondDown(tvLowFacts), belowContinue);
      expect(await atOnce(tvLowFacts, 3, history: 2), belowContinue);
    },
  );

  _homeTest('TV-low: Up from the first provider row into a synced row the page '
      "hasn't built, by a second Up while the first glides, enters it: as "
      'row 1 by the hero, as row 2 on the keyline', (tester, at) async {
    // From the second provider row: Up glides to the first, and Up again
    // 50 ms later, while it glides, leads into the synced row before the
    // glide has brought it in. The landing, and each offset the page takes
    // from the second Up on.
    Future<(_Landing, List<double>)> twoUps(
      DeviceFacts tv, {
      required int history,
    }) async {
      await _start(
        tester,
        at,
        tv: tv,
        history: history,
        synced: _syncedList,
        live: _home(5, 8),
      );
      await press(tester, history == 0 ? 'D' : 'DD');
      await tester.pumpAndSettle();
      expectFocus('home-synced.0');
      for (var row = 0; row <= 1; row++) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('home-row.$row.0');
      }
      at(const Duration(seconds: 1));
      await press(tester, 'U', between: const Duration(milliseconds: 50));
      expectFocus('home-row.0.0');
      if (tv == tvLowFacts) {
        expect(
          _rail('home-synced'),
          findsNothing,
          reason: 'the glide has not brought it in yet',
        );
      }
      at(const Duration(milliseconds: 50));
      final moves = await _pageMoves(tester, () => press(tester, 'U'));
      return (_landing(tester), moves);
    }

    // Row 1, with no Continue watching: by the hero. Row 2, below Continue
    // watching: on the keyline. On TV-low the second Up draws
    // every frame with the page at a 4 GB TV's place, its landing's, and
    // nowhere else (Ruling 3H-37: equal, not M9's bound).
    for (final history in [0, 2]) {
      final why = history == 0 ? 'as row 1' : 'as row 2';
      final (mid, _) = await twoUps(tvMidFacts, history: history);
      expect(mid.stop, 'home-synced.0', reason: why);
      expect(
        mid.offset,
        history == 0 ? _syncedRowOne : greaterThan(_syncedRowOne),
        reason: why,
      );
      final (low, moves) = await twoUps(tvLowFacts, history: history);
      expect(low, mid, reason: why);
      expect(
        moves,
        allOf(isNotEmpty, everyElement(mid.offset)),
        reason: "$why: every frame at a 4 GB TV's place",
      );
    }
  });

  _homeTest(
    "TV-low: Down from the hero past a reserved slot's skeleton, and from "
    'Continue watching past one, enters the first provider row',
    (tester, at) async {
      // Home showed the row last, and its list is still to come: the slot is
      // reserved, its skeleton row holding no stop.
      Future<_Landing> pastSkeleton(
        DeviceFacts tv, {
        required int history,
      }) async {
        await _start(
          tester,
          at,
          tv: tv,
          history: history,
          synced: const SyncedWaiting(),
          syncedExpected: true,
          live: _home(5, 8),
        );
        expectFocus('home-hero.art');
        // Below Continue watching the slot lies past the view, and TV-low
        // builds nothing of it.
        expect(
          _slotSkeleton,
          tv == tvLowFacts && history > 0 ? findsNothing : findsOneWidget,
          reason: 'the reserved slot',
        );
        if (history > 0) {
          await press(tester, 'D');
          await tester.pumpAndSettle();
          expectFocus('home-continue.0');
        }
        if (tv == tvLowFacts) {
          expect(
            _rail('home-row.0'),
            findsNothing,
            reason: "the page hasn't built it",
          );
        }
        await press(tester, 'D');
        await tester.pumpAndSettle();
        return _landing(tester);
      }

      final fromHero = await pastSkeleton(tvMidFacts, history: 0);
      expect(fromHero.stop, 'home-row.0.0');
      expect(await pastSkeleton(tvLowFacts, history: 0), fromHero);
      // From Continue watching.
      final fromContinue = await pastSkeleton(tvMidFacts, history: 2);
      expect(fromContinue.stop, 'home-row.0.0');
      expect(await pastSkeleton(tvLowFacts, history: 2), fromContinue);
    },
  );

  // M9: 3E's place for the first provider row with a row above it, reached by
  // a second Up while the first glides, from the second provider row. The
  // page goes there in one jump: no frame draws it anywhere above that place,
  // as at its top, where row 1 alone puts it.
  _homeTest(
    'TV-low: with Continue watching above, from home-row.2.0 an Up and a '
    'second Up while the first glides, from home-row.1.0 into a first '
    'provider row not built, land it on the keyline; the same with the '
    'synced row above',
    (tester, at) async {
      // The landing, and each offset the page takes from the second Up on.
      Future<(_Landing, List<double>)> twoUps(
        DeviceFacts tv, {
        required bool synced,
      }) async {
        await _start(
          tester,
          at,
          tv: tv,
          history: synced ? 0 : 2,
          synced: synced ? _syncedList : null,
          live: _home(5, 8),
        );
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus(synced ? 'home-synced.0' : 'home-continue.0');
        for (var row = 0; row <= 2; row++) {
          await press(tester, 'D');
          await tester.pumpAndSettle();
          expectFocus('home-row.$row.0');
        }
        at(const Duration(seconds: 1));
        await press(tester, 'U', between: const Duration(milliseconds: 50));
        expectFocus('home-row.1.0');
        if (tv == tvLowFacts) {
          expect(
            _rail('home-row.0'),
            findsNothing,
            reason: 'the glide has not brought it in yet',
          );
        }
        at(const Duration(milliseconds: 50));
        final moves = await _pageMoves(tester, () => press(tester, 'U'));
        return (_landing(tester), moves);
      }

      for (final synced in [false, true]) {
        final above = synced ? 'the synced row' : 'Continue watching';
        final (mid, _) = await twoUps(tvMidFacts, synced: synced);
        expect(mid.stop, 'home-row.0.0', reason: '$above above');
        expect(mid.offset, greaterThan(0), reason: '$above above: keyline');
        final (low, moves) = await twoUps(tvLowFacts, synced: synced);
        expect(low, mid, reason: '$above above');
        expect(
          moves,
          everyElement(greaterThanOrEqualTo(mid.offset)),
          reason: "$above above: never above a 4 GB TV's place",
        );
      }
    },
  );

  // Ruling 3H-37 (Task 3H-7a's review, I1): a CloudStream home answers one
  // section a request, and the feed shows each as it lands, so the rails'
  // list's count changes while the synced row as row 1 holds it wholly past
  // the view on TV-low. The list reports each count's extent as it lands, so
  // the page's extent is a 4 GB TV's, and Down from the synced row into the
  // first provider row draws the page where a 4 GB TV does, frame by frame.
  _homeTest(
    'TV-low: sections landing one a request below the synced row as row 1, '
    "then Down: the frames are a 4 GB TV's",
    (tester, at) async {
      // The landing, and each offset the page takes from the Down on.
      Future<(_Landing, List<double>)> oneByOne(DeviceFacts tv) async {
        final home = await _start(
          tester,
          at,
          tv: tv,
          provider: homeCs,
          listed: const [homeCs],
          synced: _syncedList,
        );
        for (var request = 0; request < 5; request++) {
          home.sources.answer(
            HomeAnswer(request, [
              _section('Section ${request + 1}', 8, of: homeCs),
            ]),
          );
          await settle(tester);
          // Refresh turns as long as sections come.
          await tester.pump(const Duration(seconds: 1));
          expect(
            _rail('home-row.0'),
            tv == tvLowFacts ? findsNothing : findsOneWidget,
            reason:
                'section ${request + 1} landed: the page builds it on a '
                '4 GB TV alone',
          );
        }
        home.sources.close();
        await settle(tester);
        await tester.pumpAndSettle();
        expectFocus('home-hero.art');
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('home-synced.0');
        expect(_pageOffset(tester), _syncedRowOne);
        final moves = await _pageMoves(tester, () => press(tester, 'D'));
        return (_landing(tester), moves);
      }

      final (mid, midMoves) = await oneByOne(tvMidFacts);
      expect(mid.stop, 'home-row.0.0');
      expect(mid.offset, greaterThan(_syncedRowOne), reason: 'on the keyline');
      expect(midMoves, isNotEmpty);
      final (low, moves) = await oneByOne(tvLowFacts);
      expect(low, mid);
      expect(moves, midMoves, reason: "every frame a 4 GB TV's");
    },
  );

  // Ruling 3H-37 (Task 3H-7a's review, Minor 1): a row the page has built is
  // the engine's on TV-low too. With the synced row on the keyline, below
  // Continue watching, the page builds the first provider row: a single Down
  // onto it glides, as a 4 GB TV's does, through the same frames.
  _homeTest(
    'TV-low: a single Down from the synced row on the keyline onto the first '
    "provider row, which the page builds below it, glides as a 4 GB TV's "
    'does, through the same frames',
    (tester, at) async {
      // The landing, and each offset the page takes from the Down on.
      Future<(_Landing, List<double>)> down(DeviceFacts tv) async {
        await _start(
          tester,
          at,
          tv: tv,
          history: 2,
          synced: _syncedList,
          live: _home(5, 8),
        );
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('home-continue.0');
        expect(_pageOffset(tester), _continueRowOne);
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('home-synced.0');
        expect(_rail('home-row.0'), findsOneWidget, reason: 'built below it');
        // Past the repeat window: a single press, whose reveal glides.
        at(const Duration(seconds: 1));
        final moves = await _pageMoves(tester, () => press(tester, 'D'));
        return (_landing(tester), moves);
      }

      final (mid, midMoves) = await down(tvMidFacts);
      expect(mid.stop, 'home-row.0.0');
      expect(mid.offset, greaterThan(0), reason: 'row 3 on the keyline');
      final (low, moves) = await down(tvLowFacts);
      expect(low, mid);
      expect(moves.toSet(), hasLength(greaterThan(1)), reason: 'it glides');
      expect(moves, midMoves, reason: "every frame a 4 GB TV's");
    },
  );

  // Plan 3H (Task 3H-7b; Rulings 3H-13, 3H-21 and 3H-22; the pre-flight's I6,
  // M8, M10 and N1, and the second fix re-review's S1): the synced row's
  // remembered card is its title. While the row is built, the route's memory
  // of its card follows the title as its rows change, and focus shown on a
  // card follows it once the frame has laid the rows out; its view notes the
  // title as it goes and, built again, at its first build and at a Home built
  // anew, points the memory at the title's place, else the card now at its
  // place, else the first. A title the person removed is left to the kit's
  // recovery (TVN-41). Going back to loading forgets the row's card. A row
  // that lands with no reservation while a TV's focus is on a provider row
  // leaves focus on that card, and the engine's refocus reveals it on the
  // keyline; on TV-low the slot's list is made with `anchor`, so the focused
  // row keeps its place and stays built through the landing, and lands where
  // a 4 GB TV lands (N1). The rail's way back goes to the title the row left
  // (R1).
  _homeTest(
    'TV: a sync lands while Home shows with focus on a synced card: focus '
    'follows its title',
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        synced: _syncedOf([_harbor, _night, _glass]),
        live: _home(3, 6),
      );
      await press(tester, 'D');
      expectFocus('home-synced.0');
      await press(tester, 'R');
      expectFocus('home-synced.1');
      expect(_titleIn(tester, 'home-synced.1'), 'Night Ferry');
      // A title paused since lands at the front: Night Ferry moves on one.
      home.synced.give(_syncedOf([_salt, _harbor, _night, _glass]));
      await tester.pumpAndSettle();
      expect(_titleIn(tester, 'home-synced.2'), 'Night Ferry');
      expectFocus('home-synced.2');
      // Two titles before it finished elsewhere: it moves back to the first
      // card, its old place gone.
      home.synced.give(_syncedOf([_night, _glass]));
      await tester.pumpAndSettle();
      expect(_titleIn(tester, 'home-synced.0'), 'Night Ferry');
      expectFocus('home-synced.0');
      // The row remembers it there.
      await press(tester, 'D');
      expectFocus('home-row.0.0');
      await press(tester, 'U');
      expectFocus('home-synced.0');
    },
  );

  // I6: the row isn't built with focus two provider rows down, so the sync
  // lands while it isn't; the title rule then runs at the view's first build.
  _homeTest(
    'TV: focus on the third provider row, a sync lands a new title at the '
    'front, then Up into the synced row: focus on the remembered title',
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        synced: _syncedOf([_harbor, _night]),
        live: _home(5, 8),
      );
      await press(tester, 'D');
      expectFocus('home-synced.0');
      await press(tester, 'R');
      expectFocus('home-synced.1');
      expect(_titleIn(tester, 'home-synced.1'), 'Night Ferry');
      for (var row = 0; row <= 2; row++) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('home-row.$row.0');
      }
      expect(_rail('home-synced'), findsNothing, reason: 'not built there');
      home.synced.give(_syncedOf([_salt, _harbor, _night]));
      await tester.pumpAndSettle();
      expect(
        _rail('home-synced'),
        findsNothing,
        reason: 'not built as the sync landed',
      );
      await press(tester, 'UU');
      await tester.pumpAndSettle();
      expectFocus('home-row.0.0');
      await press(tester, 'U');
      await tester.pumpAndSettle();
      expect(_titleIn(tester, 'home-synced.2'), 'Night Ferry');
      expectFocus('home-synced.2');
    },
  );

  // N1 (Rulings 3H-13, 3H-21 and 3H-22): the row lands with no reservation,
  // the hint false, while focus is on a provider row's card. Each landing is
  // compared with a 4 GB TV's, whose list builds the row wherever it lies
  // and holds it in its cache extent: the stop focused, and the page's
  // offset.
  _homeTest(
    'TV-low, no Continue watching: the synced row landing with no reservation '
    'while focus is on home-row.0.0, row 1: focus stays on that card, the row '
    'built through the landing, then revealed on the keyline, where a 4 GB TV '
    'lands; with focus on a deeper provider row, the same',
    (tester, at) async {
      Future<_Landing> landing(DeviceFacts tv, {required int row}) async {
        final home = await _start(
          tester,
          at,
          tv: tv,
          synced: const SyncedWaiting(),
          live: _home(5, 8),
        );
        expect(_slotSkeleton, findsNothing, reason: 'no reservation');
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('home-row.0.0');
        for (var k = 1; k <= row; k++) {
          await press(tester, 'D');
          await tester.pumpAndSettle();
          expectFocus('home-row.$k.0');
        }
        if (row == 0) expect(_pageOffset(tester), _providerRowOne);
        final card = FocusManager.instance.primaryFocus;
        home.synced.give(_syncedList);
        // Frame by frame through the landing: focus stays on the card, and
        // its row stays built.
        for (var frame = 0; frame < 12; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(
            FocusManager.instance.primaryFocus,
            same(card),
            reason: 'frame $frame',
          );
          expect(
            _rail('home-row.$row'),
            findsOneWidget,
            reason: 'frame $frame',
          );
        }
        await tester.pumpAndSettle();
        expect(
          home.container.read(homeControllerProvider).synced,
          isNotEmpty,
          reason: 'it landed',
        );
        return _landing(tester);
      }

      for (final row in [0, 2]) {
        final mid = await landing(tvMidFacts, row: row);
        expect(mid.stop, 'home-row.$row.0', reason: 'row $row');
        expect(mid.offset, greaterThan(_syncedRowOne), reason: 'row $row');
        expect(await landing(tvLowFacts, row: row), mid, reason: 'row $row');
      }
    },
  );

  // N1's limit (Ruling 3H-21): `anchor` is for a provider row's card alone.
  // With focus on the hero's art, or on Continue watching, the page stays where
  // it is as the row lands below, as on a 4 GB TV.
  _homeTest(
    'TV-low: the synced row landing with no reservation while focus is on the '
    "hero's art, or on Continue watching, leaves the page where a 4 GB TV "
    'leaves it',
    (tester, at) async {
      Future<_Landing> landing(DeviceFacts tv, {required int history}) async {
        final home = await _start(
          tester,
          at,
          tv: tv,
          history: history,
          synced: const SyncedWaiting(),
          live: _home(5, 8),
        );
        if (history > 0) {
          await press(tester, 'D');
          await tester.pumpAndSettle();
        }
        expectFocus(history > 0 ? 'home-continue.0' : 'home-hero.art');
        home.synced.give(_syncedList);
        await tester.pumpAndSettle();
        expect(
          home.container.read(homeControllerProvider).synced,
          isNotEmpty,
          reason: 'it landed',
        );
        return _landing(tester);
      }

      for (final history in [0, 2]) {
        final on = history > 0 ? 'Continue watching' : "the hero's art";
        final mid = await landing(tvMidFacts, history: history);
        expect(mid.offset, history > 0 ? _continueRowOne : 0, reason: on);
        expect(await landing(tvLowFacts, history: history), mid, reason: on);
      }
    },
  );

  // S1 (Ruling 3H-23): the row lands with no reservation while the page
  // glides. Up from the second provider row into the first, row 1, glides
  // the page to its top, the clock moved past the repeat window; the list
  // lands 16 ms in, and the engine's refocus takes the page from the glide.
  _homeTest(
    'TV-low, no Continue watching: Up from home-row.1.0 into home-row.0.0, and '
    'the synced row landing with no reservation while the page glides: focus '
    'stays on that card, revealed on the keyline, where a 4 GB TV lands',
    (tester, at) async {
      Future<_Landing> midGlide(DeviceFacts tv) async {
        final home = await _start(
          tester,
          at,
          tv: tv,
          synced: const SyncedWaiting(),
          live: _home(5, 8),
        );
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('home-row.0.0');
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expectFocus('home-row.1.0');
        final start = _pageOffset(tester);
        expect(start, greaterThan(0), reason: 'on the keyline');
        at(const Duration(seconds: 1));
        await press(tester, 'U', between: const Duration(milliseconds: 16));
        expectFocus('home-row.0.0');
        expect(
          _pageOffset(tester),
          allOf(greaterThan(0), lessThan(start)),
          reason: 'the page glides',
        );
        home.synced.give(_syncedList);
        await tester.pumpAndSettle();
        return _landing(tester);
      }

      final mid = await midGlide(tvMidFacts);
      expect(mid.stop, 'home-row.0.0');
      expect(mid.offset, greaterThan(0), reason: 'on the keyline');
      expect(await midGlide(tvLowFacts), mid);
    },
  );

  // Ruling 3H-43 (the final review's I2): the synced row going while Home
  // shows rows. In the frame its slot goes, the page moves up by the slot, as
  // far as its offset allows, so the rows below keep their place on screen;
  // with a TV's focus on a provider row's stop, the engine focuses that stop
  // again once the frame is done, which reveals it by its band's rule, where
  // a 4 GB TV puts it. The list landing again takes the landing's own path
  // (N1). Without the move, the focused card's top went from 108 dp to
  // -160 dp in the frame the row went, on both TV classes.
  _homeTest(
    'TV: the synced row going as a sync lands an empty list, with focus on '
    'home-row.2.0 on the keyline below it: no frame draws the card out of '
    'view, it stays on the keyline, the same on TV-low and a 4 GB TV, and '
    'Right reveals home-row.2.1 on the keyline; with focus on home-row.0.0, '
    'row 1 once the row has gone, nothing moves',
    (tester, at) =>
        _expectGoingKeepsFocusedRow(tester, at, gone: _syncedOf(const [])),
  );

  _homeTest(
    'TV: the synced row going as the feed signs out, with focus on a provider '
    'row below it: as with an empty list',
    (tester, at) =>
        _expectGoingKeepsFocusedRow(tester, at, gone: const SyncedSignedOut()),
  );

  // Ruling 3H-45 (A2): the synced row landing with no reservation while a
  // TV's focus is on a provider row's stop, as TV-low's `anchor` keeps that
  // row, moves a 4 GB TV's page by the slot in the landing's frame too. Both
  // classes then draw the same frames. Before, a 4 GB TV pushed the row
  // down in that frame: home-row.0.0's card, at the page's top, to 628 in a
  // 540 view.
  _homeTest(
    'TV: the synced row landing with no reservation, focus on home-row.0.0, '
    'row 1, or on home-row.2.0 on the keyline: no frame draws the card out of '
    'view, it keeps its top in the frame the row lands, and every frame TV-low '
    "draws is a 4 GB TV's",
    (tester, at) async {
      for (final (row, settled) in [
        (0, (stop: 'home-row.0.0', offset: 576.0)),
        (2, (stop: 'home-row.2.0', offset: 1084.0)),
      ]) {
        final why = 'home-row.$row';
        final mid = await _lands(tester, at, tv: tvMidFacts, row: row);
        expect(mid.settled, settled, reason: '$why: where it settled before');
        final low = await _lands(tester, at, tv: tvLowFacts, row: row);
        expect(
          low.frames,
          mid.frames,
          reason: "$why: each frame TV-low draws is a 4 GB TV's",
        );
        expect(low.settled, settled, reason: why);
      }
    },
  );

  // Ruling 3H-45 (A4, with A2): the landing's move reaches the page's
  // listeners as well, on both TV classes, once its frame is done, and so
  // the page storage, which the end of a scroll writes: a tab return after a
  // landing that no later move saved draws the page where the landing left
  // it. Before, its first frame drew the offset from before the landing,
  // 816 for 1084, until the remembered card's reveal.
  _homeTest(
    'TV: the synced row landing with no reservation, focus on home-row.2.0 on '
    'the keyline, then a tab return: every frame draws the page where the '
    'landing left it, on TV-low and a 4 GB TV',
    (tester, at) async {
      for (final tv in [tvMidFacts, tvLowFacts]) {
        final why = tv == tvLowFacts ? 'TV-low' : 'a 4 GB TV';
        final lands = await _lands(tester, at, tv: tv, row: 2);
        final settled = lands.settled;
        expect(settled, (stop: 'home-row.2.0', offset: 1084.0), reason: why);
        await lands.home.goTab(AppDestination.search);
        final drawn = await _drawnOffsets(
          tester,
          () => lands.home.goTab(AppDestination.home),
        );
        expect(drawn, isNotEmpty, reason: why);
        expect(
          drawn,
          everyElement(moreOrLessEquals(settled.offset)),
          reason: '$why: each frame of the return',
        );
        expect(_landing(tester), settled, reason: why);
      }
    },
  );

  // Ruling 3H-45 (A3): with a TV's focus in the synced row as its slot goes,
  // on a card, or with its menu or Remove's confirm over Home, nothing is
  // corrected. The first provider row takes the row's place in the going's
  // frame, and the kit's recovery hands it focus there (Ruling 3H-13, M10).
  // Before, the page moved up by the slot in that frame, holding that row
  // below, and the recovery's reveal moved it again.
  _homeTest(
    'TV: the synced row going as a sync lands an empty list, with focus on its '
    'card and Continue watching above it: the page keeps its offset, and the '
    "first provider row takes the row's place and focus, on the keyline",
    (tester, at) async {
      for (final tv in [tvMidFacts, tvLowFacts]) {
        await _goesWithFocusInRow(tester, at, tv: tv, synced: _syncedList);
      }
    },
  );

  _homeTest(
    "TV: the synced row's last card removed through its menu and the confirm, "
    'Continue watching above it: the page keeps its offset, and the first '
    "provider row takes the row's place and focus, on the keyline",
    (tester, at) async {
      for (final tv in [tvMidFacts, tvLowFacts]) {
        await _goesWithFocusInRow(
          tester,
          at,
          tv: tv,
          synced: _syncedOf([_harbor]),
          remove: true,
        );
      }
    },
  );

  // A3's covers: the row's menu, or Remove's confirm, over Home with focus,
  // the stop Home's route had focused last in the row. Back from the cover
  // gives focus by Home's entry rule, as the card it remembered went.
  _homeTest(
    "TV: the synced row going as a sync lands an empty list while its card's "
    "menu, or Remove's confirm, is over Home: the page keeps its offset, and "
    "the first provider row takes the row's place",
    (tester, at) async {
      for (final cover in ['menu', 'confirm']) {
        for (final tv in [tvMidFacts, tvLowFacts]) {
          await _goesWithFocusInRow(
            tester,
            at,
            tv: tv,
            synced: _syncedList,
            cover: cover,
          );
        }
      }
    },
  );

  _homeTest(
    'a phone: the synced row going with the page scrolled past it, and landing '
    'there again: the first provider row in view keeps its top both times',
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        preset: FormFactorPreset.phonePortrait,
        synced: _syncedList,
        live: _home(5, 8),
      );
      final slot =
          _railTop(tester, 'home-row.0') - _railTop(tester, 'home-synced');
      // Row 0's rail 16 dp below the view's top, the synced slot above it.
      tester
          .state<ScrollableState>(_page)
          .position
          .jumpTo(_pageOffset(tester) + _railTop(tester, 'home-row.0') - 16);
      await tester.pumpAndSettle();
      final scrolled = _pageOffset(tester);
      expect(scrolled, greaterThan(slot), reason: 'past the slot');
      expect(_railTop(tester, 'home-row.0'), moreOrLessEquals(16));

      home.synced.give(_syncedOf(const []));
      await _eachFrame(tester, (frame) {
        expect(
          _railTop(tester, 'home-row.0'),
          moreOrLessEquals(16),
          reason: 'frame $frame: row 0 keeps its top',
        );
      });
      await tester.pumpAndSettle();
      expect(_rail('home-synced'), findsNothing, reason: 'the row went');
      expect(_pageOffset(tester), moreOrLessEquals(scrolled - slot));

      home.synced.give(_syncedList);
      await _eachFrame(tester, (frame) {
        expect(
          _railTop(tester, 'home-row.0'),
          moreOrLessEquals(16),
          reason: 'frame $frame: row 0 keeps its top as the row comes back',
        );
      });
      await tester.pumpAndSettle();
      expect(_rail('home-synced'), findsOneWidget, reason: 'the row is back');
      expect(_pageOffset(tester), moreOrLessEquals(scrolled));
    },
  );

  _homeTest(
    "a phone: the synced row going with the page's offset less than its "
    "slot: the page goes to its top and never past it, nothing drawn above "
    'it, and the rows below move up by what the offset lacked',
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        preset: FormFactorPreset.phonePortrait,
        synced: _syncedList,
        live: _home(5, 8),
      );
      final heroTop = tester.getRect(find.byType(NfHero)).top;
      final slot =
          _railTop(tester, 'home-row.0') - _railTop(tester, 'home-synced');
      expect(slot, greaterThan(100));
      tester.state<ScrollableState>(_page).position.jumpTo(100);
      await tester.pumpAndSettle();
      final row = _railTop(tester, 'home-row.0');
      expect(
        row,
        lessThan(tester.getRect(_page).height),
        reason: 'row 0 in view',
      );

      home.synced.give(_syncedOf(const []));
      await _eachFrame(tester, (frame) {
        final reason = 'frame $frame';
        expect(_pageOffset(tester), 0, reason: '$reason: the page at its top');
        expect(
          tester.getRect(find.byType(NfHero)).top,
          heroTop,
          reason: '$reason: the hero where the page at its top puts it',
        );
        expect(
          _railTop(tester, 'home-row.0'),
          moreOrLessEquals(row - (slot - 100)),
          reason: reason,
        );
      });
    },
  );

  // Ruling 3H-45 (A4): the going's move reaches the page's scroll listeners
  // once its frame is done, as a jump reports one, so the shell's chrome
  // applies its rule: with the page at its top, the pill comes back.
  _homeTest(
    "a phone: the pill shrunk by a scroll down less than the synced row's "
    'slot, then the row going takes the page to its top: once the frame is '
    'done, the pill is back',
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        preset: FormFactorPreset.phonePortrait,
        synced: _syncedList,
        live: _home(5, 8),
      );
      bool compact() => _pillShrunk(tester);
      expect(compact(), isFalse, reason: 'at rest');
      final slot =
          _railTop(tester, 'home-row.0') - _railTop(tester, 'home-synced');
      expect(slot, greaterThan(100));
      tester.state<ScrollableState>(_page).position.jumpTo(100);
      await tester.pumpAndSettle();
      expect(compact(), isTrue, reason: 'shrunk by the scroll down');

      final pills = <bool>[];
      home.synced.give(_syncedOf(const []));
      await _eachFrame(tester, (frame) {
        expect(_pageOffset(tester), 0, reason: 'frame $frame: at its top');
        pills.add(compact());
      });
      await tester.pumpAndSettle();
      expect(
        pills.first,
        isTrue,
        reason: "the going's frame: the pill as the scroll left it",
      );
      expect(compact(), isFalse, reason: 'once the frame is done, it is back');
      expect(
        pills.skip(1),
        everyElement(isFalse),
        reason: "each frame after the going's",
      );
    },
  );

  // No row below the slot in view: the page keeps its offset, so nothing
  // above the slot moves (plan 3H, Ruling 3H-43, as this wave reads it).
  _homeTest(
    "a phone: the synced row going at the view's foot, no provider row in "
    'view below it: the page keeps its offset, Continue watching its place',
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        preset: FormFactorPreset.phonePortrait,
        history: 2,
        synced: _syncedList,
        live: _home(5, 8),
      );
      tester.state<ScrollableState>(_page).position.jumpTo(100);
      await tester.pumpAndSettle();
      final view = tester.getRect(_page).height;
      expect(_railTop(tester, 'home-synced'), lessThan(view));
      expect(
        _railTop(tester, 'home-row.0'),
        greaterThan(view),
        reason: 'no provider row in view',
      );
      final watching = _railTop(tester, 'home-continue');

      home.synced.give(_syncedOf(const []));
      await _eachFrame(tester, (frame) {
        expect(_pageOffset(tester), 100, reason: 'frame $frame');
        expect(
          _railTop(tester, 'home-continue'),
          watching,
          reason: 'frame $frame',
        );
      });
      await tester.pumpAndSettle();
      expect(_rail('home-synced'), findsNothing, reason: 'the row went');
    },
  );

  // The page's new offset is the one its page storage keeps, so a tab
  // return brings it back where the going left it (Ruling 3E-5).
  _homeTest(
    'a phone: the synced row going with the page scrolled past it, then a '
    'tab return: the page comes back where the going left it',
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        preset: FormFactorPreset.phonePortrait,
        synced: _syncedList,
        live: _home(5, 8),
      );
      tester
          .state<ScrollableState>(_page)
          .position
          .jumpTo(_pageOffset(tester) + _railTop(tester, 'home-row.0') - 16);
      await tester.pumpAndSettle();
      home.synced.give(_syncedOf(const []));
      await tester.pumpAndSettle();
      final gone = _pageOffset(tester);
      expect(_railTop(tester, 'home-row.0'), moreOrLessEquals(16));

      await home.goTab(AppDestination.search);
      await home.goTab(AppDestination.home);
      expect(_rail('home-synced'), findsNothing);
      expect(_pageOffset(tester), gone);
      expect(_railTop(tester, 'home-row.0'), moreOrLessEquals(16));
    },
  );

  // The title noted as the view goes comes from the rows it last built: the
  // slot reserved again after its rows showed turns its reveal's key (Ruling
  // 3H-35), which takes the view away while Home's list is already empty.
  // The kit's recovery takes focus down to the first provider row as the view
  // goes, on TV-low too, which has built its head below row 1; Up then enters
  // the row on the title focused last. The synced list never drops alone in the
  // app as wired: both feeds drop on one critical warning, under one rule, and
  // with Home's own drop beside it focus lands on home-hero.art (3E's case, "TV:
  // focus on a card, its View all opened, a critical warning, then Back").
  _homeTest(
    'TV: the row shown with focus on a card, its list dropped while a page '
    'covers Home, the page gone, then the list landing again with a title at '
    'the front: the row is entered on the title focused last',
    (tester, at) async {
      for (final tv in [tvLowFacts, tvMidFacts]) {
        final home = await _start(
          tester,
          at,
          tv: tv,
          synced: _syncedOf([_harbor, _night]),
          syncedExpected: true,
          live: _home(3, 6),
        );
        final feed = home.synced;
        await press(tester, 'D');
        expectFocus('home-synced.0');
        await press(tester, 'R');
        expectFocus('home-synced.1');
        expect(_titleIn(tester, 'home-synced.1'), 'Night Ferry');
        // OK opens its title over Home, and the list drops under it: Home,
        // covered, hears it as the page goes.
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(find.byType(TitleScreen), findsOneWidget);
        feed.give(const SyncedDropped());
        await tester.pumpAndSettle();
        await press(tester, 'B');
        await tester.pumpAndSettle();
        await settle(tester);
        await tester.pumpAndSettle();
        expect(find.byType(TitleScreen), findsNothing);
        // The slot reserved again, its view gone with its cards (Ruling
        // 3H-35): the kit's recovery took focus down to the first provider
        // row's card, the page on its keyline.
        expect(_slotSkeleton, findsOneWidget, reason: 'reserved again');
        expect(_rail('home-synced'), findsNothing);
        final why = '$tv';
        expect(_landing(tester), (
          stop: 'home-row.0.0',
          offset: 576.0,
        ), reason: why);
        // The list lands again, a title paused since at the front, and Up enters
        // the row on the title focused last.
        feed.give(_syncedOf([_salt, _harbor, _night]));
        await tester.pumpAndSettle();
        expect(_rail('home-synced'), findsOneWidget);
        expectFocus('home-row.0.0');
        await press(tester, 'U');
        await tester.pumpAndSettle();
        expect(_titleIn(tester, 'home-synced.2'), 'Night Ferry');
        expectFocus('home-synced.2');
      }
    },
  );

  _homeTest(
    'TV: the synced title remembered moved while Home was hidden: back on '
    'Home, focus on its new place, else the card now at its place, else the '
    'first',
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        synced: _syncedOf([_harbor, _night, _glass]),
        live: _home(3, 6),
      );
      final feed = home.synced;
      await press(tester, 'D');
      expectFocus('home-synced.0');
      await press(tester, 'R');
      expectFocus('home-synced.1');
      expect(_titleIn(tester, 'home-synced.1'), 'Night Ferry');
      // A title paused since lands at the front while Home is hidden.
      await home.goTab(AppDestination.search);
      feed.give(_syncedOf([_salt, _harbor, _night, _glass]));
      await home.goTab(AppDestination.home);
      expect(_titleIn(tester, 'home-synced.2'), 'Night Ferry');
      expectFocus('home-synced.2');
      // Night Ferry finished elsewhere: the card now at its place.
      await home.goTab(AppDestination.search);
      feed.give(_syncedOf([_salt, _harbor, _glass]));
      await home.goTab(AppDestination.home);
      expect(_titleIn(tester, 'home-synced.2'), 'Glass Coast');
      expectFocus('home-synced.2');
      // Glass Coast, the last card, finished too: no card at its place, so
      // the first.
      await home.goTab(AppDestination.search);
      feed.give(_syncedOf([_salt, _harbor]));
      await home.goTab(AppDestination.home);
      expect(
        find.byWidgetPredicate(
          (w) => w is NfPosterCard && w.stopId == 'home-synced.2',
          skipOffstage: false,
        ),
        findsNothing,
        reason: 'two cards',
      );
      expect(_titleIn(tester, 'home-synced.0'), 'Salt Road');
      expectFocus('home-synced.0');
    },
  );

  // M10 (TVN-41): the title the person removed is left to the kit's
  // recovery, through the menu and the confirm, the feed answering true. The
  // last card's remove answers as Trakt's does over the network, once the
  // confirm has closed and focus is back on the card: the rows change under
  // focus, where the title rule would take focus to the first card, its
  // place for a title gone past the row's end.
  _homeTest(
    'TV: Remove from Trakt on a card moves focus to the card now at its '
    'place; on the last card, to the previous; on the only card, to the first '
    "provider row's card",
    (tester, at) async {
      var home = await _start(
        tester,
        at,
        synced: _syncedOf([_harbor, _night, _glass, _paper]),
        live: _home(3, 6),
      );
      var feed = home.synced;
      await press(tester, 'D');
      expectFocus('home-synced.0');
      await press(tester, 'R');
      expectFocus('home-synced.1');
      expect(_titleIn(tester, 'home-synced.1'), 'Night Ferry');
      await _removeFromTrakt(tester);
      expect(feed.removeCalls, [_night]);
      // The card now at its place.
      expect(_titleIn(tester, 'home-synced.1'), 'Glass Coast');
      expectFocus('home-synced.1');
      // The last card: the previous, its remove answered once focus is back
      // on the card.
      await press(tester, 'R');
      expectFocus('home-synced.2');
      expect(_titleIn(tester, 'home-synced.2'), 'Paper Moon');
      final answer = Completer<bool>();
      feed.removeAnswers.add(answer.future);
      await _removeFromTrakt(tester);
      expect(feed.removeCalls, [_night, _paper]);
      expectFocus('home-synced.2');
      expect(_titleIn(tester, 'home-synced.2'), 'Paper Moon', reason: 'asked');
      answer.complete(true);
      await settle(tester);
      await tester.pumpAndSettle();
      expect(_titleIn(tester, 'home-synced.1'), 'Glass Coast');
      expectFocus('home-synced.1');
      // The only card: the row goes, its slot with it, and the recovery
      // climbs to the next row, the first provider row.
      home = await _start(
        tester,
        at,
        synced: _syncedOf([_harbor]),
        live: _home(3, 6),
      );
      feed = home.synced;
      await press(tester, 'D');
      expectFocus('home-synced.0');
      await _removeFromTrakt(tester);
      expect(feed.removeCalls, [_harbor]);
      expect(_rail('home-synced'), findsNothing, reason: 'the row went');
      expectFocus('home-row.0.0');
    },
  );

  // M10's note goes with a Remove that answers false (Task 3H-7b's review,
  // Minor 2; Ruling 3H-39): the title Trakt kept is any title again, so a
  // later sync that takes it off the row with focus on its card, the last,
  // takes focus by the title rule, to the first card, its place for a title
  // gone past the row's end, where the kit's recovery would take the
  // previous card.
  _homeTest(
    'TV: Remove from Trakt answering false on the last of three cards, then a '
    'sync that drops that title: focus on the first card, by the title rule',
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        synced: _syncedOf([_harbor, _night, _glass]),
        live: _home(3, 6),
      );
      final feed = home.synced..removeAnswers.add(false);
      await press(tester, 'D');
      expectFocus('home-synced.0');
      await press(tester, 'RR');
      expectFocus('home-synced.2');
      expect(_titleIn(tester, 'home-synced.2'), 'Glass Coast');
      await _removeFromTrakt(tester);
      expect(feed.removeCalls, [_glass]);
      // Trakt kept the title: its card stays, focused.
      expect(_titleIn(tester, 'home-synced.2'), 'Glass Coast');
      expectFocus('home-synced.2');
      // Glass Coast finished on another device: a sync drops it.
      feed.give(_syncedOf([_harbor, _night]));
      await tester.pumpAndSettle();
      expect(
        findStop('home-synced.2', skipOffstage: false),
        findsNothing,
        reason: 'two cards',
      );
      expect(_titleIn(tester, 'home-synced.0'), 'Harbor Lights');
      expectFocus('home-synced.0');
      // The failed remove's toast goes after its time.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    },
  );

  // R1: the stop the rail's way back leads to follows the title. OK on the
  // rail's item for the tab on show goes back the same way as Right, through
  // the rail's select (Task 3H-7b's review, Minor 1; Ruling 3H-39).
  _homeTest(
    "TV: on the synced row's first card, Left to the rail, a sync lands a new "
    'title at the front, then Right: focus on the title it left',
    (tester, at) async {
      for (final back in ['R', 'O']) {
        final home = await _start(
          tester,
          at,
          synced: _syncedOf([_harbor, _night]),
          live: _home(3, 6),
        );
        await press(tester, 'D');
        expectFocus('home-synced.0');
        expect(_titleIn(tester, 'home-synced.0'), 'Harbor Lights');
        await press(tester, 'L');
        expectFocus('rail.home');
        home.synced.give(_syncedOf([_salt, _harbor, _night]));
        await tester.pumpAndSettle();
        expectFocus('rail.home');
        await press(tester, back);
        await tester.pumpAndSettle();
        expect(
          _titleIn(tester, 'home-synced.1'),
          'Harbor Lights',
          reason: 'back by $back',
        );
        expectFocus('home-synced.1');
      }
    },
  );

  // R1's way back to a card the rail hasn't built (Task 3H-7b's review,
  // Important 1; Ruling 3H-39): the title moved past the cards the rail
  // builds, so the way back enters the synced row, whose memory names the
  // card at its new place with its order, and the row brings it back.
  _homeTest(
    "TV: on the synced row's tenth card, Back to the rail, a sync lands that "
    'title at the front, then Right: focus on that title at home-synced.0',
    (tester, at) async {
      // Where Right lands on each class: the stop, and its card's title.
      final landed = <String, (String?, String?)>{};
      for (final tv in [tvLowFacts, tvMidFacts]) {
        final device = tv == tvLowFacts ? 'TV-low' : 'a 4 GB TV';
        final home = await _start(
          tester,
          at,
          tv: tv,
          synced: _syncedOf(_twelve),
          live: _home(3, 6),
        );
        await press(tester, 'D');
        expectFocus('home-synced.0');
        await press(tester, 'RRRRRRRRR');
        expectFocus('home-synced.9');
        expect(_titleIn(tester, 'home-synced.9'), 'Stand-in 9');
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expectFocus('rail.home');
        // Stand-in 9 played on another device: the sync puts it at the front.
        home.synced.give(
          _syncedOf([
            _twelve[9],
            for (final item in _twelve)
              if (item != _twelve[9]) item,
          ]),
        );
        await tester.pumpAndSettle();
        expectFocus('rail.home');
        expect(
          findStop('home-synced.0', skipOffstage: false),
          findsNothing,
          reason: 'on $device the rail builds no card at its front',
        );
        await press(tester, 'R');
        await tester.pumpAndSettle();
        final stop = focusedStopId();
        landed[device] = (
          stop,
          stop != null && stop.startsWith('home-synced.')
              ? _titleIn(tester, stop)
              : null,
        );
      }
      expect(landed, {
        'TV-low': ('home-synced.0', 'Stand-in 9'),
        'a 4 GB TV': ('home-synced.0', 'Stand-in 9'),
      });
    },
  );

  // Ruling 3E-55(a), widened: a pick from the pill's picker sends Home back
  // to loading with the pill focused, which keeps the pill's note and forgets
  // each row's card, the synced row's with them (Ruling 3E-59(a)).
  _homeTest("Home going back to loading forgets the synced row's card", (
    tester,
    at,
  ) async {
    final home = await _start(
      tester,
      at,
      listed: const [alphaBase, alphaSub],
      synced: _syncedOf([_harbor, _night]),
      live: _home(3, 6),
    );
    await press(tester, 'D');
    expectFocus('home-synced.0');
    await press(tester, 'R');
    expectFocus('home-synced.1');
    // The row's band remembers the card too, as each group around a focused
    // stop does: the forget has the band's to forget as well as the rail's
    // (Task 3H-7b's review, Minor 3).
    final page = tester.element(find.byType(HomeScreen));
    final memory = FocusMemory.of(page);
    final route = FocusMemory.routeKeyOf(page);
    expect(memory.lastStop(route, 'home-synced.band'), 'home-synced.1');
    // Up to the pill, through the hero's band.
    await press(tester, 'UUU');
    expectFocus('home-pill');
    await _pickAlphaOne(tester);
    await home.answer(_home(3, 6, suffix: ', one'));
    expectFocus('home-pill');
    expect(_rail('home-synced'), findsOneWidget, reason: 'its list kept');
    expect(
      memory.lastStop(route, 'home-synced.band'),
      isNull,
      reason: "the band's card forgotten",
    );
    // The synced row is entered on its first card.
    await press(tester, 'D');
    expectFocus('home-hero.art');
    await press(tester, 'D');
    expectFocus('home-synced.0');
  });

  // The drop (M10, N5), with the synced row: the shell forgets Home's place
  // as its feed drops, and the synced feed drops its list too, as its own
  // life does at a critical warning while Home is hidden (Ruling 3H-6).
  _homeTest(
    'TV: a critical warning while Home is hidden: back on Home, the slot '
    "reserved by the hint, then the row as its sync lands, focus on the hero's "
    'art',
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        synced: _syncedOf([_harbor, _night]),
        live: _home(4, 8),
      );
      final feed = home.synced;
      await press(tester, 'D');
      expectFocus('home-synced.0');
      await press(tester, 'R');
      expectFocus('home-synced.1');
      await home.goTab(AppDestination.search);
      final heard = home.feed.length;
      home.warn();
      feed.give(const SyncedDropped());
      await tester.pump();
      expect(home.feed.sublist(heard), [
        const HomeFeedDropped(),
      ], reason: 'dropped at once, Home hidden');
      await home.goTab(AppDestination.home);
      // The hint, noted as the row showed, reserves the slot: its skeleton
      // row, which holds no stop.
      expect(_slotSkeleton, findsOneWidget, reason: 'reserved by the hint');
      expect(_rail('home-synced'), findsNothing);
      expectFocus('home-hero.art');
      expect(_pageOffset(tester), 0);
      await home.answer(_home(4, 8, suffix: ', fresh'));
      expect(_art(tester), startsWith('Section 1 1, fresh,'), reason: 'live');
      expect(_slotSkeleton, findsOneWidget, reason: 'still reserved');
      expectFocus('home-hero.art');
      // Its sync lands: the row into its slot, focus where it was.
      feed.give(_syncedOf([_harbor, _night]));
      await tester.pumpAndSettle();
      expect(_rail('home-synced'), findsOneWidget);
      expect(_slotSkeleton, findsNothing);
      expectFocus('home-hero.art');
      expect(_pageOffset(tester), 0);
      // Home's memory went with the drop: the row is entered on its first
      // card.
      await press(tester, 'D');
      expectFocus('home-synced.0');
    },
  );

  // The return (the owner's decision of 2026-11-25; Ruling 3E-5).
  _homeTest('a tab return keeps Home: no sections call, the page\'s and each '
      "rail's offsets, the hero's slide, and on a TV the remembered card", (
    tester,
    at,
  ) async {
    // A phone: the page and a rail dragged, the hero flung to another
    // slide.
    var home = await _start(
      tester,
      at,
      preset: FormFactorPreset.phonePortrait,
      history: 2,
      live: _home(5, 12),
    );
    await tester.fling(
      find.byWidgetPredicate(
        (w) => w is NfInteractive && w.stopId == 'home-hero.art',
      ),
      const Offset(-300, 0),
      1500,
    );
    await tester.pumpAndSettle();
    await tester.drag(_page, const Offset(0, -500));
    await tester.pumpAndSettle();
    final rail = _rail('home-row.1');
    await tester.drag(
      find.descendant(of: rail, matching: find.byType(Scrollable)).first,
      const Offset(-400, 0),
    );
    await tester.pumpAndSettle();
    final page = _pageOffset(tester);
    final row = _railOffset(tester, 1);
    final slide = _art(tester);
    expect([page, row], everyElement(isPositive));
    expect(slide, isNot(startsWith('Section 1 1,')), reason: 'paged on');
    final calls = home.sources.calls.length;
    await home.goTab(AppDestination.search);
    expect(find.byKey(const PageStorageKey<String>('home')), findsNothing);
    await home.goTab(AppDestination.home);
    expect(home.sources.calls, hasLength(calls), reason: 'no sections call');
    expect(_pageOffset(tester), page);
    expect(_railOffset(tester, 1), row);
    expect(_art(tester), slide);

    // A TV: the remembered card, the offsets it moved, and the slide.
    home = await _start(tester, at, history: 2, live: _home(5, 12));
    await press(tester, 'R');
    final tvSlide = _art(tester);
    expect(tvSlide, startsWith('Section 1 2,'));
    await press(tester, 'DDDD');
    expectFocus('home-row.2.0');
    await press(tester, 'RRRRRR');
    expectFocus('home-row.2.6');
    final tvPage = _pageOffset(tester);
    final tvRow = _railOffset(tester, 2);
    expect([tvPage, tvRow], everyElement(isPositive));
    final tvCalls = home.sources.calls.length;
    await home.goTab(AppDestination.search);
    await home.goTab(AppDestination.home);
    expect(home.sources.calls, hasLength(tvCalls), reason: 'no sections call');
    expectFocus('home-row.2.6');
    expect(_pageOffset(tester), tvPage);
    expect(_railOffset(tester, 2), tvRow);
    expect(_art(tester), tvSlide, reason: 'the slide, kept while hidden');
  });

  // Plan 3H (Task 3H-7b; M8): the synced feed outlives Home's screen, so a
  // tab return shows the list it kept in Home's first frame, with no
  // reservation, and builds no feed; whether a sync runs is the floor's,
  // Task 3H-3b's. On a TV the row's remembered card is its title, which a
  // sync landed while Home was hidden may have moved.
  _homeTest(
    'a tab return keeps the synced row: the kept list shows at once and '
    "FixedSyncedProgress isn't built again; the page's and the row's "
    'offsets; on a TV its remembered card by its title',
    (tester, at) async {
      // Home's first frame back: the kept list, and no skeleton.
      Future<void> backAtOnce(_Home home) async {
        home.container.read(appNavigatorProvider).goTab(AppDestination.home);
        await tester.pump();
        expect(_rail('home-synced'), findsOneWidget, reason: 'at once');
        expect(_slotSkeleton, findsNothing, reason: 'no reservation');
        await tester.pumpAndSettle();
        await settle(tester);
        await tester.pumpAndSettle();
      }

      // A phone: the page and the synced row dragged.
      final home = await _start(
        tester,
        at,
        preset: FormFactorPreset.phonePortrait,
        synced: _syncedOf([_harbor, _night, _glass, _paper, _copper, _amber]),
        live: _home(5, 12),
      );
      final feed = home.synced;
      expect(feed.builds, 1);
      await tester.drag(_page, const Offset(0, -200));
      await tester.pumpAndSettle();
      await tester.drag(
        find
            .descendant(
              of: _rail('home-synced'),
              matching: find.byType(Scrollable),
            )
            .first,
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      final page = _pageOffset(tester);
      final row = _syncedOffset(tester);
      expect([page, row], everyElement(isPositive));
      await home.goTab(AppDestination.search);
      expect(find.byKey(const PageStorageKey<String>('home')), findsNothing);
      await backAtOnce(home);
      expect(feed.builds, 1, reason: "the feed isn't built again");
      expect(feed.life, ['cancel', 'resume'], reason: 'left, then back');
      expect(_pageOffset(tester), page);
      expect(_syncedOffset(tester), row);

      // A TV: the remembered card, its title moved on one by a sync landed
      // while Home was hidden.
      final tv = await _start(
        tester,
        at,
        synced: _syncedOf([_harbor, _glass, _night]),
        live: _home(5, 12),
      );
      final tvFeed = tv.synced;
      await press(tester, 'D');
      expectFocus('home-synced.0');
      await press(tester, 'RR');
      expectFocus('home-synced.2');
      expect(_titleIn(tester, 'home-synced.2'), 'Night Ferry');
      final tvPage = _pageOffset(tester);
      await tv.goTab(AppDestination.search);
      tvFeed.give(_syncedOf([_salt, _harbor, _glass, _night]));
      await tester.pumpAndSettle();
      await backAtOnce(tv);
      expect(tvFeed.builds, 1, reason: "the feed isn't built again");
      expect(_titleIn(tester, 'home-synced.3'), 'Night Ferry');
      expectFocus('home-synced.3');
      expect(_pageOffset(tester), tvPage);
    },
  );

  _homeTest(
    "a remembered card past its rail's end after a refresh: focus goes to "
    "that rail's first card",
    (tester, at) async {
      final home = await _start(tester, at, live: _home(3, 12));
      await press(tester, 'D');
      await press(tester, 'RRRRRRRRR');
      expectFocus('home-row.0.9');
      await home.goTab(AppDestination.search);
      home.wait(const Duration(minutes: 31));
      await home.goTab(AppDestination.home);
      // The kept rows, the card remembered; the stale feed refreshes.
      expectFocus('home-row.0.9');
      expect(home.sources.calls, hasLength(2), reason: 'a stale refresh');
      // Its first section lands with five other titles: card 9 is past the
      // rail's end.
      await home.answer([
        _section('Section 1', 5, numbers: [21, 22, 23, 24, 25]),
        ..._home(3, 12).skip(1),
      ]);
      expect(_cardTitles(tester, 0), hasLength(5));
      expectFocus('home-row.0.0');
    },
  );

  _homeTest(
    'a return after 31 minutes refreshes in place, and the focused card\'s '
    'new place takes focus as its section lands',
    (tester, at) async {
      final home = await _start(tester, at, live: _home(3, 12));
      await press(tester, 'DD');
      await press(tester, 'RRRR');
      expectFocus('home-row.1.4');
      expect(_titleIn(tester, 'home-row.1.4'), 'Section 2 5');
      await home.goTab(AppDestination.search);
      home.wait(const Duration(minutes: 31));
      await home.goTab(AppDestination.home);
      expectFocus('home-row.1.4');
      expect(home.sources.calls, hasLength(2), reason: 'a stale refresh');
      // In place: the rows stay while the refresh runs.
      expect(_rail('home-row.1'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('home.skeleton')), findsNothing);
      // Two titles land at the front of the second section: the focused
      // title is now its seventh card.
      await home.answer([
        _section('Section 1', 12),
        _section(
          'Section 2',
          14,
          numbers: [101, 102, for (var i = 1; i <= 12; i++) i],
        ),
        _section('Section 3', 12),
      ]);
      expect(_titleIn(tester, 'home-row.1.6'), 'Section 2 5');
      expectFocus('home-row.1.6');
      // Another stale return, twenty titles landing before it: the focused
      // title is now past the twenty cards the rail shows, so focus stays on
      // the card now at its place.
      await home.goTab(AppDestination.search);
      home.wait(const Duration(minutes: 31));
      await home.goTab(AppDestination.home);
      expectFocus('home-row.1.6');
      expect(home.sources.calls, hasLength(3), reason: 'a stale refresh');
      await home.answer([
        _section('Section 1', 12),
        _section(
          'Section 2',
          34,
          numbers: [
            for (var i = 201; i <= 220; i++) i,
            101,
            102,
            for (var i = 1; i <= 12; i++) i,
          ],
        ),
        _section('Section 3', 12),
      ]);
      expect(_titleIn(tester, 'home-row.1.6'), 'Section 2 207');
      expectFocus('home-row.1.6');
    },
  );

  _homeTest("a key pressed while a stale return's refresh runs: as the section "
      'lands, focus follows the focused title to its new place all the same '
      '(Ruling 3E-55(b))', (tester, at) async {
    final home = await _start(tester, at, live: _home(3, 12));
    await press(tester, 'DD');
    await press(tester, 'RRRR');
    expectFocus('home-row.1.4');
    await home.goTab(AppDestination.search);
    home.wait(const Duration(minutes: 31));
    await home.goTab(AppDestination.home);
    expectFocus('home-row.1.4');
    expect(home.sources.calls, hasLength(2), reason: 'a stale refresh');
    // The viewer moves on while the refresh runs.
    await press(tester, 'R');
    expectFocus('home-row.1.5');
    expect(_titleIn(tester, 'home-row.1.5'), 'Section 2 6');
    // Two titles land at the front of the second section: the focused
    // title is now its eighth card, and focus goes with it.
    await home.answer([
      _section('Section 1', 12),
      _section(
        'Section 2',
        14,
        numbers: [101, 102, for (var i = 1; i <= 12; i++) i],
      ),
      _section('Section 3', 12),
    ]);
    expect(_titleIn(tester, 'home-row.1.7'), 'Section 2 6');
    expectFocus('home-row.1.7');
  });

  // Ruling 3E-64(a), the final review's I1, over the real history: a TV's
  // place on Continue watching is its title, not its slot. A title played
  // becomes the newest row, so the cards before its old place move on one.
  _homeTest(
    'TV: a Continue watching card played, its title saved the newest row '
    'while its title page covers Home, then Back: focus on that title, now '
    'the first card (Ruling 3E-64(a))',
    (tester, at) async {
      final home = await _start(tester, at, history: 3, live: _home(3, 6));
      // Newest first: Watched 3, 2, 1.
      await press(tester, 'D');
      expectFocus('home-continue.0');
      await press(tester, 'RR');
      expectFocus('home-continue.2');
      expect(_continueTitleIn(tester, 'home-continue.2'), 'Watched 1');
      // OK plays it: its title page over Home, and the player saves its
      // progress, the newest row.
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsOneWidget);
      await home.container
          .read(historyStoreProvider)
          .saveProgress(_watched(1, playedAt: 30));
      await tester.pumpAndSettle();
      await press(tester, 'B');
      await tester.pumpAndSettle();
      await settle(tester);
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsNothing);
      expect(_continueTitleIn(tester, 'home-continue.0'), 'Watched 1');
      expectFocus('home-continue.0');
    },
  );

  _homeTest(
    'TV: on Continue watching card 2, Search, a title played there, then '
    'Home, by the tab, or by the Back ladder and then the rail: focus on the '
    "card focused last, at its title's new place (Ruling 3E-64(a))",
    (tester, at) async {
      final home = await _start(tester, at, history: 3, live: _home(3, 6));
      final history = home.container.read(historyStoreProvider);
      await press(tester, 'D');
      await press(tester, 'RR');
      expectFocus('home-continue.2');
      expect(_continueTitleIn(tester, 'home-continue.2'), 'Watched 1');
      // Search, where a title is played: the newest row. Then Home, by the
      // tab.
      await home.goTab(AppDestination.search);
      await history.saveProgress(_watched(9));
      await tester.pumpAndSettle();
      await home.goTab(AppDestination.home);
      expect(_continueTitleIn(tester, 'home-continue.3'), 'Watched 1');
      expectFocus('home-continue.3');
      // Search again, another title played there; Back to the rail, and Back
      // again to Home, which the ladder parks on its rail item; then Right
      // enters Home by the route's memory.
      await home.goTab(AppDestination.search);
      await history.saveProgress(_watched(10));
      await tester.pumpAndSettle();
      await press(tester, 'B');
      expectFocus('rail.search');
      await press(tester, 'B');
      await tester.pumpAndSettle();
      await settle(tester);
      await tester.pumpAndSettle();
      expectFocus('rail.home');
      await press(tester, 'R');
      await tester.pumpAndSettle();
      expect(_continueTitleIn(tester, 'home-continue.4'), 'Watched 1');
      expectFocus('home-continue.4');
    },
  );

  _homeTest(
    'TV: the title focused last on Continue watching gone while Home was '
    'hidden: back on Home, focus on the card now at its place, else on the '
    'first card (Ruling 3E-64(a))',
    (tester, at) async {
      final home = await _start(tester, at, history: 3, live: _home(3, 6));
      final history = home.container.read(historyStoreProvider);
      // Watched 2, the second card.
      await press(tester, 'D');
      await press(tester, 'R');
      expectFocus('home-continue.1');
      expect(_continueTitleIn(tester, 'home-continue.1'), 'Watched 2');
      // Watched 2 finished, gone from the history, and a title played.
      await home.goTab(AppDestination.search);
      await history.remove('https://home.test/watched/2');
      await history.saveProgress(_watched(9));
      await tester.pumpAndSettle();
      await home.goTab(AppDestination.home);
      // Watched 9, 3 and 1: the card now at its place, Watched 3.
      expect(_continueTitleIn(tester, 'home-continue.1'), 'Watched 3');
      expectFocus('home-continue.1');
      // The last card, Watched 1, gone in turn: no card at its place, so
      // the first card.
      await press(tester, 'R');
      expectFocus('home-continue.2');
      expect(_continueTitleIn(tester, 'home-continue.2'), 'Watched 1');
      await home.goTab(AppDestination.search);
      await history.remove('https://home.test/watched/1');
      await tester.pumpAndSettle();
      await home.goTab(AppDestination.home);
      expect(
        find.byWidgetPredicate(
          (w) => w is NfWideCard && w.stopId == 'home-continue.2',
          skipOffstage: false,
        ),
        findsNothing,
        reason: 'two cards',
      );
      expectFocus('home-continue.0');
    },
  );

  // The drop (M10, N5): the gathered rule 4, by each of its three ways.
  _homeTest(
    'TV: focus on a card of row 3, Search, a critical warning, then Home: the '
    "snapshot's rows, then live, focus on the hero's art and the page at its "
    "top, and Continue watching's rail never lands above shown rows",
    (tester, at) async {
      final home = await _start(tester, at, history: 2, live: _home(4, 10));
      // The hero paged on, which Home's page storage keeps.
      await press(tester, 'R');
      final paged = _art(tester);
      expect(paged, isNot(startsWith('Section 1 1,')));
      // Row 3, Continue watching being row 1, its rail scrolled on.
      await press(tester, 'DDD');
      await press(tester, 'RRRRRR');
      expectFocus('home-row.1.6');
      expect(_pageOffset(tester), greaterThan(0));
      expect(_railOffset(tester, 1), greaterThan(0));
      await home.goTab(AppDestination.search);
      final heard = home.feed.length;
      home.warn();
      await tester.pump();
      expect(home.feed.sublist(heard), [
        const HomeFeedDropped(),
      ], reason: 'dropped at once, Home hidden');
      // Home again, Continue watching's history read held while the
      // snapshot's rows are there to show: frame by frame, no provider row
      // shows without Continue watching's rail above it (M5).
      home.holdHistory();
      home.container.read(appNavigatorProvider).goTab(AppDestination.home);
      for (var frame = 0; frame < 30; frame++) {
        await tester.pump(const Duration(milliseconds: 20));
        expect(_rowsWithoutContinue(), isFalse, reason: 'frame $frame');
      }
      expect(
        home.feed.last,
        isA<HomeFeedShown>(),
        reason: "the snapshot's rows are there to show",
      );
      expect(_rail('home-continue'), findsNothing, reason: 'its read held');
      home.releaseHistory();
      await tester.pumpAndSettle();
      expect(_rowsWithoutContinue(), isFalse);
      expect(_rail('home-continue'), findsOneWidget);
      // The snapshot's rows, as the first load saved them, then live: the
      // hero's first slide is the first provider row's first title, and that
      // row lies past the view, where TV-low builds nothing. Home's place went
      // with the feed, so the hero starts on that slide.
      expect(
        _art(tester),
        startsWith('Section 1 1, 1 of'),
        reason: 'not $paged',
      );
      expectFocus('home-hero.art');
      expect(_pageOffset(tester), 0, reason: 'at its top');
      expect(home.sources.calls, hasLength(2), reason: 'the live load');
      await home.answer(_home(4, 10, suffix: ', fresh'));
      expect(_art(tester), startsWith('Section 1 1, fresh,'));
      expect(_rail('home-continue'), findsOneWidget);
      expectFocus('home-hero.art');
      expect(_pageOffset(tester), 0);
      // And row 3's rail, built again as the page brings it in with the row
      // above it, starts at its start.
      expect(await _builtRailOffset(tester, 0), 0);
      expect(_titleIn(tester, 'home-row.0.0'), 'Section 1 1, fresh');
      expect(await _builtRailOffset(tester, 1), 0);
    },
  );

  _homeTest(
    'TV: a critical warning while Home shows changes nothing on screen; then '
    'Search and back: the feed dropped as Home was left, and Home comes back '
    "on the hero's art, at its top",
    (tester, at) async {
      final home = await _start(tester, at, live: _home(4, 10));
      // The hero paged on, and row 2's rail scrolled on: Home's page storage
      // keeps both.
      await press(tester, 'R');
      final paged = _art(tester);
      expect(paged, isNot(startsWith('Section 1 1,')));
      await press(tester, 'DD');
      await press(tester, 'RRRRRR');
      expectFocus('home-row.1.6');
      final offset = _pageOffset(tester);
      final rail = _railOffset(tester, 1);
      expect(offset, greaterThan(0));
      expect(rail, greaterThan(0));
      final heard = home.feed.length;
      home.warn();
      await tester.pumpAndSettle();
      expect(home.feed.sublist(heard), isEmpty, reason: 'Home shows: no drop');
      expectFocus('home-row.1.6');
      expect(_pageOffset(tester), offset);
      expect(_railOffset(tester, 1), rail);
      expect(_art(tester), paged);
      expect(_titleIn(tester, 'home-row.1.6'), 'Section 2 7');
      await home.goTab(AppDestination.search);
      expect(home.feed.sublist(heard), [
        const HomeFeedDropped(),
      ], reason: 'dropped as Home was left');
      await home.goTab(AppDestination.home);
      expectFocus('home-hero.art');
      expect(_pageOffset(tester), 0);
      expect(_titleIn(tester, 'home-row.0.0'), 'Section 1 1');
      // Home's place went with the feed: the hero on its first slide, and
      // row 2's rail, built again as the page brings it in, at its start.
      expect(_art(tester), startsWith('Section 1 1,'), reason: 'not $paged');
      expect(await _builtRailOffset(tester, 1), 0);
    },
  );

  _homeTest(
    "TV: focus on a card, its View all opened, a critical warning, then "
    "Back: the feed dropped at once, and Home comes back on the hero's art, "
    'at its top',
    (tester, at) async {
      final home = await _start(tester, at, live: _home(4, 10));
      // The hero paged on, which Home's page storage keeps.
      await press(tester, 'R');
      final paged = _art(tester);
      expect(paged, isNot(startsWith('Section 1 1,')));
      await press(tester, 'DD');
      await press(tester, 'RRR');
      expectFocus('home-row.1.3');
      expect(_pageOffset(tester), greaterThan(0));
      // Its View all, the row's end tile.
      await press(tester, 'RRRRRRR');
      expectFocus('home-row.1.end');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.byType(GridPage), findsOneWidget);
      final heard = home.feed.length;
      home.warn();
      await tester.pump();
      // Dropped at once; Home's root, built afresh under the View all, then
      // builds the feed again from its snapshot (Ruling 3F-82, I3).
      expect(home.feed[heard], const HomeFeedDropped());
      expect(
        home.feed.sublist(heard).whereType<HomeFeedDropped>(),
        hasLength(1),
        reason: 'dropped at once, Home covered',
      );
      await press(tester, 'B');
      await tester.pumpAndSettle();
      await settle(tester);
      await tester.pumpAndSettle();
      expect(find.byType(GridPage), findsNothing);
      expectFocus('home-hero.art');
      expect(_pageOffset(tester), 0, reason: "the art's page start");
      expect(_titleIn(tester, 'home-row.0.0'), 'Section 1 1');
      // Home was built afresh under the View all, its place gone with the
      // feed (Ruling 3F-82, I3): the hero starts on its first slide.
      expect(_art(tester), startsWith('Section 1 1,'), reason: 'not $paged');
      // And the row that opened View all is entered on its first card, its
      // rail at its start, as on a fresh Home (Ruling 3E-55(a)).
      await press(tester, 'DD');
      expectFocus('home-row.1.0');
      expect(_railOffset(tester, 1), 0);
    },
  );

  // Ruling 3E-64(c), the final review's M1: off a TV too, Home comes back
  // fresh at its top after its feed dropped while a page covered it, by the
  // third way (the warning while the page covers Home) and the second (the
  // warning while Home shows, the drop as the page covers it). The shell
  // builds Home's root afresh under the page at the drop, on the bucket it
  // forgot Home's place into (Ruling 3F-82, I3).
  _homeTest(
    'phone: scrolled down, a View all opened and a critical warning, by '
    "either order, then Back: Home's rows land at its top, fresh",
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        preset: FormFactorPreset.phonePortrait,
        live: _home(6, 10),
      );
      for (final warnFirst in [false, true]) {
        final way = warnFirst ? 'the second way' : 'the third way';
        // Read at each way: a drop under the page builds a new Home.
        final page = tester.state<ScrollableState>(_page).position;
        page.jumpTo(math.min(600, page.maxScrollExtent));
        await tester.pumpAndSettle();
        expect(_pageOffset(tester), greaterThan(400), reason: way);
        expect(_pillShrunk(tester), isTrue, reason: way);
        final heard = home.feed.length;
        if (warnFirst) {
          home.warn();
          await tester.pumpAndSettle();
          expect(home.feed.sublist(heard), isEmpty, reason: '$way: Home shows');
        }
        // The heading of a rail on screen.
        final heading = [
          for (var k = 0; k < 6; k++) findStop('home-row.$k.viewAll'),
        ].firstWhere((it) => it.hitTestable().evaluate().isNotEmpty);
        await tester.tap(heading);
        await tester.pumpAndSettle();
        expect(find.byType(GridPage), findsOneWidget, reason: way);
        if (!warnFirst) {
          home.warn();
          await tester.pump();
        }
        // Dropped; Home's root, built afresh under the View all, then builds
        // the feed again from its snapshot (Ruling 3F-82, I3).
        expect(home.feed[heard], const HomeFeedDropped(), reason: way);
        expect(
          home.feed.sublist(heard).whereType<HomeFeedDropped>(),
          hasLength(1),
          reason: '$way: dropped with the View all over Home',
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await settle(tester);
        await tester.pumpAndSettle();
        expect(find.byType(GridPage), findsNothing, reason: way);
        // At once, with no scroll to say so (plan 3S, Task 3S-14).
        expect(_pillShrunk(tester), isFalse, reason: '$way: the pill is back');
        await home.answer(_home(6, 10, suffix: warnFirst ? ', 2' : ', 3'));
        expect(
          _titleIn(tester, 'home-row.0.0'),
          'Section 1 1, ${warnFirst ? 2 : 3}',
          reason: '$way: live again',
        );
        expect(_pageOffset(tester), 0, reason: "$way: Home's rows at its top");
      }
    },
  );

  // Ruling 3F-82 (I3; Rulings 3E-5 and 3E-64(c)): a title page opens over
  // the shell, on the app's own navigator, so Home's tab's route doesn't
  // change under it; the shell's forget at the drop reaches Home's root
  // page itself, which builds Home afresh under the page, on its new page
  // storage. Back shows a fresh Home at its top, the hero on its first
  // slide; and what the viewer does then is Home's own again, which a tab
  // return keeps.
  _homeTest(
    'phone: a title page over Home, a critical warning, then Back: Home '
    'fresh at its top, the hero on its first slide; a scroll and a tab '
    'return then keep the place',
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        preset: FormFactorPreset.phonePortrait,
        live: _home(6, 10),
      );
      // The hero paged on, and the page scrolled down.
      await tester.fling(
        find.byWidgetPredicate(
          (w) => w is NfInteractive && w.stopId == 'home-hero.art',
        ),
        const Offset(-300, 0),
        1500,
      );
      await tester.pumpAndSettle();
      final paged = _art(tester);
      expect(paged, isNot(startsWith('Section 1 1,')), reason: 'paged on');
      tester.state<ScrollableState>(_page).position.jumpTo(500);
      await tester.pumpAndSettle();
      expect(_pageOffset(tester), 500);
      expect(_pillShrunk(tester), isTrue);
      // A title opened from a card on screen: a page over the shell.
      final card = [
        for (var k = 0; k < 6; k++)
          for (var j = 0; j < 10; j++) findStop('home-row.$k.$j'),
      ].firstWhere((card) => card.hitTestable().evaluate().isNotEmpty);
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsOneWidget);
      final heard = home.feed.length;
      home.warn();
      await tester.pump();
      expect(home.feed[heard], const HomeFeedDropped());
      expect(
        home.feed.sublist(heard).whereType<HomeFeedDropped>(),
        hasLength(1),
        reason: 'dropped at once, Home covered',
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await settle(tester);
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsNothing);
      // At once, with no scroll to say so (plan 3S, Task 3S-14).
      expect(_pillShrunk(tester), isFalse, reason: 'the pill is back');
      await home.answer(_home(6, 10, suffix: ', 2'));
      expect(_titleIn(tester, 'home-row.0.0'), 'Section 1 1, 2');
      expect(_pageOffset(tester), 0, reason: 'fresh, at its top');
      expect(_art(tester), startsWith('Section 1 1,'), reason: 'not $paged');

      // A scroll, then away on Search, and back: the place kept.
      tester.state<ScrollableState>(_page).position.jumpTo(300);
      await tester.pumpAndSettle();
      expect(_pageOffset(tester), 300);
      await home.goTab(AppDestination.search);
      await home.goTab(AppDestination.home);
      expect(_pageOffset(tester), 300, reason: 'kept by the return');
      expect(tester.takeException(), isNull);
    },
  );

  _homeTest(
    'TV: focus on a card, its title page opened, a critical warning, then '
    "Back: Home fresh on the hero's art at its top, the hero on its first "
    'slide; a walk and a tab return then keep the card and the place',
    (tester, at) async {
      final home = await _start(tester, at, live: _home(4, 10));
      // The hero paged on; then row 2's card 4 opens its title page, over
      // the shell.
      await press(tester, 'R');
      final paged = _art(tester);
      expect(paged, isNot(startsWith('Section 1 1,')));
      await press(tester, 'DD');
      await press(tester, 'RRR');
      expectFocus('home-row.1.3');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsOneWidget);
      final heard = home.feed.length;
      home.warn();
      await tester.pump();
      expect(home.feed[heard], const HomeFeedDropped());
      expect(
        home.feed.sublist(heard).whereType<HomeFeedDropped>(),
        hasLength(1),
        reason: 'dropped at once, Home covered',
      );
      await press(tester, 'B');
      await tester.pumpAndSettle();
      await settle(tester);
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsNothing);
      await home.answer(_home(4, 10, suffix: ', 2'));
      expect(_titleIn(tester, 'home-row.0.0'), 'Section 1 1, 2');
      expectFocus('home-hero.art');
      expect(_pageOffset(tester), 0, reason: 'at its top');
      expect(_art(tester), startsWith('Section 1 1,'), reason: 'not $paged');

      // A walk to row 2's card 7, then away on Search, and back: the card
      // and the place kept.
      await press(tester, 'DD');
      await press(tester, 'RRRRRR');
      expectFocus('home-row.1.6');
      final page = _pageOffset(tester);
      final rail = _railOffset(tester, 1);
      expect([page, rail], everyElement(greaterThan(0)));
      await home.goTab(AppDestination.search);
      await home.goTab(AppDestination.home);
      expectFocus('home-row.1.6');
      expect(_pageOffset(tester), page, reason: 'the place kept');
      expect(_railOffset(tester, 1), rail, reason: "the row's rail kept");
      expect(tester.takeException(), isNull);
    },
  );

  // Ruling 3E-67 (the final re-review's N1), as changed on 27 December 2026: a
  // pick of another provider from the pill's picker starts Home at its top.
  // The pill went away with the page when the ruling was made; it stays on a
  // phone now, so a pick comes from anywhere, and the new provider's hero lay
  // out of sight. A Retry still keeps the page where it was. (A stale return's
  // refresh never goes back to loading, nor does a Retry over shown rows.)
  _homeTest(
    'phone: the page scrolled down, then a pick of another provider: it loads '
    'at the top of the page, and its rows land there',
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        preset: FormFactorPreset.phonePortrait,
        listed: const [alphaBase, alphaSub],
        live: _home(6, 10),
      );
      tester.state<ScrollableState>(_page).position.jumpTo(600);
      await tester.pump();
      expect(_pageOffset(tester), 600);
      await tester.tap(findStop('home-pill'));
      await tester.pumpAndSettle();
      expect(findStop('home-picker.1'), findsOneWidget, reason: 'it opened');
      expect(_pageOffset(tester), 600, reason: 'under its picker');
      // Alpha One, the row after Alpha's.
      await tester.tap(findStop('home-picker.1'));
      await tester.pumpAndSettle();
      await settle(tester);
      await tester.pumpAndSettle();
      expect(findStop('home-picker.1'), findsNothing, reason: 'it closed');
      expect(home.sources.calls.last.provider, alphaSub);
      expect(
        find.byKey(
          const ValueKey<String>('home.skeleton'),
          skipOffstage: false,
        ),
        findsOneWidget,
        reason: 'Alpha One loads',
      );
      expect(_pageOffset(tester), 0, reason: 'while it loads');
      await home.answer(_home(6, 10, suffix: ', one'));
      expect(_titleIn(tester, 'home-row.0.0'), 'Section 1 1, one');
      expect(_pageOffset(tester), 0, reason: "Alpha One's rows there");
    },
  );

  _homeTest(
    'phone on its side: Home failed offline with Continue watching above its '
    'state, the page scrolled to its end, then Retry: the rows land with the '
    'page where it was, not at its top',
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        preset: FormFactorPreset.phoneLandscape,
        history: 2,
      );
      await home.failOffline();
      expect(_rail('home-continue'), findsOneWidget);
      // Continue watching's rail above the state: on a phone on its side the
      // page is longer than the window.
      final page = tester.state<ScrollableState>(_page).position;
      expect(page.maxScrollExtent, isPositive, reason: 'it scrolls');
      page.jumpTo(page.maxScrollExtent);
      await tester.pump();
      final before = _pageOffset(tester);
      expect(before, isPositive);
      await tester.tap(findStop('home-retry'));
      await tester.pumpAndSettle();
      await settle(tester);
      await tester.pumpAndSettle();
      expect(home.sources.calls, hasLength(2), reason: 'Retry loads again');
      expect(
        find.byKey(
          const ValueKey<String>('home.skeleton'),
          skipOffstage: false,
        ),
        findsOneWidget,
        reason: 'Home loads',
      );
      // The skeleton reaches further than the state did.
      expect(_pageOffset(tester), before, reason: 'where it was');
      await home.answer(_home(6, 10));
      expect(_titleIn(tester, 'home-row.0.0'), 'Section 1 1');
      expect(_pageOffset(tester), before, reason: 'the rows there');
    },
  );

  // Ruling 3E-58: Home's screen, its rails, its hero and Continue watching
  // read their route without depending on it. Continue watching reads its
  // route to keep its card by the title (Ruling 3E-64(a)), through the note
  // round its rail, and its builds are counted too (Ruling 3E-67, the final
  // re-review's N2).
  _homeTest(
    "a page pushed over Home and popped builds Home's screen no more often "
    'after a reload than before any, and neither builds it, its rails, its '
    "hero nor Continue watching at all: after a TV load, the header's Down, "
    "the art's Up, a reload and a rail's landing (Ruling 3E-58)",
    (tester, at) async {
      final builds = _Builds();
      // No build of any of them.
      const none = (screen: 0, rails: 0, hero: 0, watching: 0);
      final home = await _start(tester, at, history: 2, live: _home(3, 12));
      // Home's entry after loading has run. Up from the art to the pill,
      // and the header's Down back to the art.
      expectFocus('home-hero.art');
      await press(tester, 'U');
      expectFocus('home-pill');
      await press(tester, 'D');
      expectFocus('home-hero.art');
      // The first provider row's View all, under Continue watching, pushed
      // and popped before any reload.
      await press(tester, 'DD');
      await press(tester, 'R' * 12);
      expectFocus('home-row.0.end');
      expect(_rail('home-continue'), findsOneWidget, reason: 'its rows');
      final first = await builds.during(() => _coverAndBack(tester));
      expect(first, none, reason: 'before a reload');
      // A reload: a critical warning while the View all covers Home, then
      // Back, and the live load answered.
      await press(tester, 'O');
      await tester.pumpAndSettle();
      home.warn();
      await tester.pump();
      await press(tester, 'B');
      await tester.pumpAndSettle();
      await settle(tester);
      await tester.pumpAndSettle();
      await home.answer(_home(3, 12));
      expectFocus('home-hero.art');
      await press(tester, 'DD');
      await press(tester, 'R' * 12);
      expectFocus('home-row.0.end');
      expect(_rail('home-continue'), findsOneWidget, reason: 'its rows again');
      final reloaded = await builds.during(() => _coverAndBack(tester));
      expect(
        reloaded.screen,
        lessThanOrEqualTo(first.screen),
        reason: 'no more often after a reload',
      );
      expect(reloaded, none, reason: 'after it');
      // A rail's landing, focus on its card: a stale return, two titles
      // landing in front of the focused one.
      await press(tester, 'D');
      expectFocus('home-row.1.0');
      await press(tester, 'RRR');
      expectFocus('home-row.1.3');
      await home.goTab(AppDestination.search);
      home.wait(const Duration(minutes: 31));
      await home.goTab(AppDestination.home);
      expectFocus('home-row.1.3');
      await home.answer([
        _section('Section 1', 12),
        _section(
          'Section 2',
          14,
          numbers: [101, 102, for (var i = 1; i <= 12; i++) i],
        ),
        _section('Section 3', 12),
      ]);
      expectFocus('home-row.1.5');
      await press(tester, 'R' * 9);
      expectFocus('home-row.1.end');
      expect(_rail('home-continue'), findsOneWidget, reason: 'its rows still');
      final landed = await builds.during(() => _coverAndBack(tester));
      expect(landed, none, reason: 'after a landing');
    },
  );

  // The toast looks whether Home is on show, and asked Home's own context for
  // its route, which tied the whole screen to it (the review of Task 3I-9).
  _homeTest(
    "after a toast says that a card's action is done, a page pushed over Home "
    'and popped still builds none of it (Ruling 3E-58)',
    (tester, at) async {
      final builds = _Builds();
      await _start(tester, at, history: 3, live: _home(3, 12));
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('home-continue.0');
      await press(tester, 'M');
      await tester.pumpAndSettle();
      await press(tester, 'D');
      expectFocus('menu.1');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.textContaining('from history'), findsOneWidget);
      await press(tester, 'D');
      await press(tester, 'R' * 12);
      expectFocus('home-row.0.end');
      expect(await builds.during(() => _coverAndBack(tester)), (
        screen: 0,
        rails: 0,
        hero: 0,
        watching: 0,
      ));
    },
  );

  // The same from a poster's menu, which asks its rail for the route.
  _homeTest(
    "after a poster's Add to bookmarks says that it is done, a page pushed over "
    'Home and popped still builds none of it (Ruling 3E-58)',
    (tester, at) async {
      final builds = _Builds();
      await _start(tester, at, live: _home(3, 12), fakeBookmarks: true);
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('home-row.0.0');
      await press(tester, 'M');
      await tester.pumpAndSettle();
      await press(tester, 'DD');
      expectFocus('menu.2');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.text('Added to bookmarks'), findsOneWidget);
      await press(tester, 'R' * 12);
      expectFocus('home-row.0.end');
      expect(await builds.during(() => _coverAndBack(tester)), (
        screen: 0,
        rails: 0,
        hero: 0,
        watching: 0,
      ));
    },
  );

  // Leaving Home (3D's rules for 3E): a page covering it, not an overlay.
  _homeTest('a View all covering Home cuts its fetch, and Back resumes it', (
    tester,
    at,
  ) async {
    final home = await _start(
      tester,
      at,
      preset: FormFactorPreset.phonePortrait,
      snapshot: _home(3, 6),
    );
    // The snapshot's rows show while the live load runs.
    expect(_titleIn(tester, 'home-row.0.0'), 'Section 1 1');
    final load = home.sources.calls.single;
    await tester.tap(findStop('home-row.0.viewAll'));
    await tester.pumpAndSettle();
    expect(find.byType(GridPage), findsOneWidget);
    expect(load.cancelled, isTrue, reason: 'cut once the page covers Home');
    expect(home.sources.calls, hasLength(1));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await settle(tester);
    expect(home.sources.calls, hasLength(2), reason: 'resumed at Back');
    expect(home.sources.calls.last.cancelled, isFalse);
    await home.answer(_home(3, 6, suffix: ', fresh'));
    expect(_titleIn(tester, 'home-row.0.0'), 'Section 1 1, fresh');
  });

  _homeTest('the picker over Home leaves its fetch running', (
    tester,
    at,
  ) async {
    final home = await _start(
      tester,
      at,
      preset: FormFactorPreset.phonePortrait,
      snapshot: _home(3, 6),
    );
    final load = home.sources.calls.single;
    await tester.tap(findStop('home-pill'));
    await tester.pumpAndSettle();
    expect(findStop('home-picker.none'), findsOneWidget, reason: 'it opened');
    expect(load.cancelled, isFalse, reason: 'the picker leaves Home shown');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(findStop('home-picker.none'), findsNothing);
    expect(load.cancelled, isFalse);
    expect(home.sources.calls, hasLength(1), reason: 'the same load runs');
    await home.answer(_home(3, 6, suffix: ', fresh'));
    expect(_titleIn(tester, 'home-row.0.0'), 'Section 1 1, fresh');
  });

  _homeTest("right to left, the bands' keys mirror", (tester, at) async {
    await _start(
      tester,
      at,
      textDirection: TextDirection.rtl,
      history: 2,
      synced: _syncedList,
      live: _home(3, 6),
    );
    expectFocus('home-hero.art');
    // The end direction is Left: it pages on; the start direction, Right,
    // pages back, and on slide 1 enters the rail, at the right.
    await press(tester, 'L');
    await tester.pumpAndSettle();
    expect(_art(tester), contains('2'));
    await press(tester, 'R');
    await tester.pumpAndSettle();
    expectFocus('home-hero.art');
    await press(tester, 'R');
    expectFocus('rail.home');
    await press(tester, 'L');
    expectFocus('home-hero.art');
    await press(tester, 'U');
    expectFocus('home-pill');
    await press(tester, 'D');
    expectFocus('home-hero.art');
    await press(tester, 'D');
    expectFocus('home-continue.0');
    await press(tester, 'L');
    expectFocus('home-continue.1');
    // The synced row (plan 3H): its cards run from the right too, and the
    // start direction from its first card enters the rail, whose way back
    // leads to that card.
    await press(tester, 'D');
    expectFocus('home-synced.0');
    await press(tester, 'L');
    expectFocus('home-synced.1');
    await press(tester, 'R');
    expectFocus('home-synced.0');
    await press(tester, 'R');
    expectFocus('rail.home');
    await press(tester, 'L');
    expectFocus('home-synced.0');
    await press(tester, 'D');
    expectFocus('home-row.0.0');
    await press(tester, 'R');
    expectFocus('rail.home');
    await press(tester, 'L');
    expectFocus('home-row.0.0');
  });

  // The gathered rule 1 (Ruling 3E-37(a)): a TV cold start.
  _homeTest(
    'TV cold start: once Home\'s rows show, Home takes first focus by its own '
    'entry rule, from the pill the shell entered or from the rail it parked: '
    "with a provider chosen the hero's art, with None Continue watching's "
    'first card (Ruling 3E-37(a))',
    (tester, at) async {
      // Alpha chosen: Home loads with the pill its one stop, and the shell's
      // entry takes it.
      final home = await _start(tester, at, history: 1);
      expectFocus('home-pill');
      expect(find.byType(NfHero), findsNothing, reason: 'still loading');
      await home.answer(_home(3, 6));
      expectFocus('home-hero.art');

      // None: Home loads with no stop until the view says what it holds, so
      // the shell parks focus on the rail's item; Continue watching's rows
      // then show, and Home takes first focus from the rail.
      await _start(tester, at, history: 2, none: true);
      expect(_rail('home-continue'), findsOneWidget);
      expectFocus('home-continue.0');
    },
  );

  // Plan 3I, decision 24: rows of wide pictures.
  List<HomeSection> shaped(List<HomeSection> sections, Set<int> wide) => [
    for (final (row, section) in sections.indexed)
      HomeSection(
        section.key,
        section.items,
        live: section.live,
        shape: wide.contains(row) ? RowShape.wide : RowShape.posters,
      ),
  ];
  RenderSliverRowList rowsOf(WidgetTester tester) =>
      tester.renderObject<RenderSliverRowList>(
        find.byType(SliverRowList, skipOffstage: false),
      );

  _homeTest(
    'a start with saved rows shows each in its saved shape from their first '
    'frame, and an answer that tells no shape changes none',
    (tester, at) async {
      for (final (preset, tv) in [
        (FormFactorPreset.phonePortrait, tvLowFacts),
        (FormFactorPreset.tv, tvLowFacts),
        (FormFactorPreset.tv, tvMidFacts),
      ]) {
        final why = '${preset.name}, ${tv.totalRamMb} MB';
        final seen = <List<double>>[];
        final first = <bool>[];
        var watching = true;
        void watch(Duration _) {
          if (!watching) return;
          tester.binding.addPostFrameCallback(watch);
          if (_rail('home-row.0').evaluate().isEmpty) return;
          seen.add(rowsOf(tester).heights);
          first.add(
            tester
                .widgetList<NfPosterCard>(
                  find.descendant(
                    of: _rail('home-row.0'),
                    matching: find.byType(NfPosterCard, skipOffstage: false),
                    skipOffstage: false,
                  ),
                )
                .every((card) => card.wide),
          );
        }

        final home = await _start(
          tester,
          at,
          preset: preset,
          tv: tv,
          snapshot: shaped(_home(4, 6), {0, 2}),
          whileLoading: () async => tester.binding.addPostFrameCallback(watch),
        );
        await home.answer(_home(4, 6, suffix: ', live'));
        watching = false;

        expect(seen, isNotEmpty, reason: why);
        final heights = seen.first;
        expect(heights[0], lessThan(heights[1]), reason: why);
        expect(heights, [
          heights[0],
          heights[1],
          heights[0],
          heights[1],
        ], reason: why);
        expect(seen, everyElement(heights), reason: '$why: in every frame');
        expect(first, everyElement(isTrue), reason: '$why: no poster in row 1');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  _homeTest('a tab switch and back shows Home with wide rows where it was, in its first '
      'frame, on the card it was on', (tester, at) async {
    for (final (preset, tv) in [
      (FormFactorPreset.phonePortrait, tvLowFacts),
      (FormFactorPreset.tv, tvLowFacts),
      (FormFactorPreset.tv, tvMidFacts),
    ]) {
      final why = '${preset.name}, ${tv.totalRamMb} MB';
      final home = await _start(
        tester,
        at,
        preset: preset,
        tv: tv,
        live: shaped(_home(6, 8), {0, 2, 3}),
      );
      if (preset.isTv) {
        for (final key in ['D', 'D', 'D', 'R', 'R', 'D']) {
          await press(tester, key);
          await tester.pumpAndSettle();
        }
        expect(focusedStopId(), startsWith('home-row.3.'), reason: why);
      } else {
        final page = tester.state<ScrollableState>(_page).position;
        page.jumpTo(
          rowsOf(tester).constraints.precedingScrollExtent +
              rowsOf(tester).topOf(3) -
              60,
        );
        await tester.pumpAndSettle();
      }
      final offset = _pageOffset(tester);
      final stop = focusedStopId();
      final top = _railTop(tester, 'home-row.3');
      expect(offset, greaterThan(200), reason: why);

      await home.goTab(AppDestination.search);
      expect(find.byType(HomeScreen), findsNothing);
      home.container.read(appNavigatorProvider).goTab(AppDestination.home);
      await _eachFrame(tester, (frame) {
        if (_rail('home-row.3').evaluate().isEmpty) {
          expect(frame, lessThan(3), reason: '$why: Home is back');
          return;
        }
        expect(_pageOffset(tester), offset, reason: '$why, frame $frame');
        expect(
          _railTop(tester, 'home-row.3'),
          moreOrLessEquals(top),
          reason: '$why, frame $frame',
        );
      });
      await settle(tester);
      await tester.pumpAndSettle();
      expect(_pageOffset(tester), offset, reason: why);
      if (preset.isTv) expect(focusedStopId(), stop, reason: why);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  _homeTest(
    "TV cold start: a key pressed on the rail's item while Home loads keeps "
    "focus there as Home's rows show: Home's entry after loading takes no "
    'focus the viewer moved (Rulings 3E-37(a) and 3E-40(c))',
    (tester, at) async {
      // None: Home loads with no stop, so the shell parks focus on the
      // rail's item; the data layer held, the viewer presses a key there.
      await _start(
        tester,
        at,
        history: 2,
        none: true,
        whileLoading: () async {
          expectFocus('rail.home');
          await press(tester, 'L');
          expectFocus('rail.home');
        },
      );
      expect(_rail('home-continue'), findsOneWidget);
      expectFocus('rail.home');
    },
  );

  // Plan 3S, decision 13: a provider that answers slowly, and a person who
  // doesn't wait for it, in both directions.
  _homeTest(
    'TV cold start, a provider chosen: a key pressed on the pill while Home '
    'loads, one that moves nothing, one to Search, two to Refresh or three '
    'into the rail, keeps '
    'focus where it is as the rows land; from there one Down reaches the hero',
    (tester, at) async {
      for (final rtl in [false, true]) {
        for (final (keys, stop) in [
          ('D', 'home-pill'),
          (rtl ? 'R' : 'L', 'home-search'),
          (rtl ? 'RR' : 'LL', 'home-refresh'),
          (rtl ? 'RRR' : 'LLL', 'rail.home'),
        ]) {
          final why = '$keys, ${rtl ? 'right to left' : 'left to right'}';
          final home = await _start(
            tester,
            at,
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          );
          expect(focusedStopId(), 'home-pill', reason: why);
          await press(tester, keys);
          await tester.pumpAndSettle();
          expect(focusedStopId(), stop, reason: '$why: while Home loads');
          await home.answer(_home(3, 6));
          expect(focusedStopId(), stop, reason: '$why: the rows landed');
          expect(find.byType(NfHero), findsOneWidget, reason: why);
          if (stop == 'rail.home') {
            await press(tester, rtl ? 'L' : 'R');
            expect(
              focusedStopId(),
              'home-refresh',
              reason: '$why: the way back',
            );
          }
          await press(tester, 'D');
          expect(focusedStopId(), 'home-hero.art', reason: why);
        }
      }
    },
  );

  // Plan 3S, decisions 6 and 13: a title page opened from the hero.
  _homeTest(
    "TV: OK on the hero opens its slide's title page, and Back lands on the "
    'hero, on that slide, at the top of the page',
    (tester, at) async {
      await _start(tester, at, live: _home(3, 6));
      expectFocus('home-hero.art');
      await press(tester, 'R');
      await tester.pumpAndSettle();
      final slide = _art(tester);
      expect(slide, startsWith('Section 1 2, 2 of'));
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsOneWidget);
      await press(tester, 'B');
      await tester.pumpAndSettle();
      await settle(tester);
      expect(find.byType(TitleScreen), findsNothing);
      expectFocus('home-hero.art');
      expect(_art(tester), slide);
      expect(_pageOffset(tester), 0);
      // It rests under focus: past a slide's dwell, the slide is still there.
      await tester.pump(const Duration(seconds: 12));
      expect(_art(tester), slide);
    },
  );

  // The remembered stop is gone, the provider another: Home loads anew.
  _homeTest(
    'TV: another provider chosen while Home was hidden with focus last on a '
    "card: back on Home, focus waits on the pill and goes to the hero as the "
    "new provider's rows land; a key pressed meanwhile keeps it",
    (tester, at) async {
      for (final pressed in [false, true]) {
        final why = pressed ? 'a key pressed' : 'no key';
        final home = await _start(
          tester,
          at,
          listed: const [alphaBase, alphaSub],
          live: _home(3, 6),
        );
        await press(tester, 'DD');
        await tester.pumpAndSettle();
        await press(tester, 'RR');
        expect(focusedStopId(), 'home-row.1.2', reason: why);
        await home.goTab(AppDestination.search);
        await home.container.read(homeChoiceProvider.notifier).choose(alphaSub);
        await settle(tester);
        await home.goTab(AppDestination.home);
        expect(find.byType(NfHero), findsNothing, reason: '$why: it loads');
        expect(focusedStopId(), 'home-pill', reason: why);
        if (pressed) await press(tester, 'D');
        await home.answer(_home(3, 6, suffix: ', one'));
        expect(_titleIn(tester, 'home-row.0.0'), 'Section 1 1, one');
        expect(
          focusedStopId(),
          pressed ? 'home-pill' : 'home-hero.art',
          reason: why,
        );
        expect(_pageOffset(tester), 0, reason: '$why: at its top');
      }
    },
  );

  // The gathered rule 2 (Ruling 3E-40(c)): a Retry that fails again.
  _homeTest(
    'TV: offline, Retry, offline again: focus goes back to Retry, never the '
    'pill, and OK retries (Ruling 3E-40(c)); once its rows land, focus is on '
    'the hero',
    (tester, at) async {
      final home = await _start(tester, at);
      await home.failOffline();
      expectFocus('home-retry');
      await press(tester, 'O');
      await settle(tester);
      expect(home.sources.calls, hasLength(2), reason: 'Retry loads again');
      await home.failOffline();
      expectFocus('home-retry');
      await press(tester, 'O');
      await settle(tester);
      expect(home.sources.calls, hasLength(3), reason: 'a second OK retries');
      expectFocus('home-pill');
      await home.answer(_home(3, 6));
      expectFocus('home-hero.art');
    },
  );

  // The same over rows, where Retry stands beside the header's line.
  _homeTest(
    "TV: over saved rows a Retry that fails again gives focus back to the "
    "line's Retry, unless a key went down meanwhile; one with no connection "
    'keeps it all through',
    (tester, at) async {
      const retry = 'home-status-retry';
      final device = FakeConnection()..use();
      final home = await _start(tester, at, snapshot: _home(3, 6));
      Future<void> fails() => home.failOffline();
      // Up from the hero to the pill, and past Search and Refresh.
      Future<void> toRetry() async {
        await press(tester, 'U');
        expectFocus('home-pill');
        await press(tester, 'LLL');
        expectFocus(retry);
      }

      await fails();
      await toRetry();

      await press(tester, 'O');
      await settle(tester);
      expect(home.sources.calls, hasLength(2));
      expect(findStop(retry), findsNothing, reason: 'nothing to retry');
      await fails();
      expectFocus(retry);

      await press(tester, 'O');
      await settle(tester);
      await press(tester, 'D');
      expectFocus('home-hero.art');
      await fails();
      expectFocus('home-hero.art');

      await toRetry();
      device.offline = true;
      await press(tester, 'O');
      await settle(tester);
      expectFocus(retry);
      await fails();
      final seen = <String?>[];
      void note() => seen.add(focusedStopId());
      FocusManager.instance.addListener(note);
      addTearDown(() => FocusManager.instance.removeListener(note));
      await press(tester, 'O');
      await settle(tester);
      await fails();
      expect(home.sources.calls, hasLength(5));
      expect(seen, isEmpty, reason: 'focus never left Retry');
      expectFocus(retry);
    },
  );

  // Ruling 3E-59(a) (M9): a pick from the pill's picker gives focus back to
  // the pill, where it stays as the new provider's rows land (3E-9b's
  // Deviation 7); Home's forget as it goes back to loading keeps the pill's
  // memory, a header stop that outlives the reload, and still forgets every
  // row's.
  _homeTest(
    "TV: a pick from the pill's picker keeps focus on the pill as the new "
    "provider's rows land",
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        listed: const [alphaBase, alphaSub],
        live: _home(3, 6),
      );
      await press(tester, 'U');
      expectFocus('home-pill');
      await _pickAlphaOne(tester);
      expectFocus('home-pill');
      expect(find.byType(NfHero), findsNothing, reason: 'Alpha One loads');
      expect(home.sources.calls.last.provider, alphaSub);
      await home.answer(_home(3, 6, suffix: ', one'));
      expect(_titleIn(tester, 'home-row.0.0'), 'Section 1 1, one');
      expectFocus('home-pill');
    },
  );

  _homeTest(
    'TV: after a pick, leaving Home from the pill and coming back lands on '
    "the pill, and each row is entered on its first card, the old "
    "provider's remembered card forgotten",
    (tester, at) async {
      final home = await _start(
        tester,
        at,
        listed: const [alphaBase, alphaSub],
        live: _home(3, 6),
      );
      // A card of Alpha's first row, remembered, before the pick.
      await press(tester, 'D');
      expectFocus('home-row.0.0');
      await press(tester, 'RRR');
      expectFocus('home-row.0.3');
      await press(tester, 'UUU');
      expectFocus('home-pill');
      await _pickAlphaOne(tester);
      await home.answer(_home(3, 6, suffix: ', one'));
      expectFocus('home-pill');
      // Away from the pill, and back.
      await home.goTab(AppDestination.search);
      await home.goTab(AppDestination.home);
      expectFocus('home-pill');
      // Alpha One's first row, entered on its first card.
      await press(tester, 'D');
      expectFocus('home-hero.art');
      await press(tester, 'D');
      expectFocus('home-row.0.0');
      expect(_titleIn(tester, 'home-row.0.0'), 'Section 1 1, one');
    },
  );
}

/// With focus on the pill, its picker opened, Alpha One picked from it, and
/// what the pick starts let run: the picker gone, and focus back on the pill.
Future<void> _pickAlphaOne(WidgetTester tester) async {
  await press(tester, 'O');
  await tester.pumpAndSettle();
  // The current row first, Alpha's; Alpha One is the next.
  expectFocus('home-picker.0');
  await press(tester, 'D');
  expectFocus('home-picker.1');
  await press(tester, 'O');
  await tester.pumpAndSettle();
  await settle(tester);
  await tester.pumpAndSettle();
  expect(findStop('home-picker.1'), findsNothing, reason: 'the picker closed');
}
