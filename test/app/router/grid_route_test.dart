// Plan 3B (Rulings 3B-3 to 3B-5): the grid routes, `<tab>/grid?…`, one under
// each of Home, Search and Explore. `openGrid` pushes a grid page on the tab
// showing, with its target in the location and the push's marker
// (`GridPushed`) as its extra, and refuses where no grid belongs: on Library
// or Settings, and under a title page or the player. A grid location reached
// without the marker, by a link or a stray `go`, lands on its tab's root with
// nothing pushed. A process restore and a tab switch bring a pushed grid back
// from its location, and a pushed location that names no grid leaves.
//
// Every case runs over pumpGridRouterApp, with a FakeGridSource the source of
// every grid, whose pages the test answers. Its items carry no poster, since
// pumpRouterApp has no NfArtworkScope (Ruling 3B-33, M3).
//
// Plan 3E (Task 3E-1a) keeps a loaded grid's list across a tab return, and
// the grid comes back from it with no fetch. The two cases here that pin the
// reload clear the kept lists before each return, and keep their
// expectations. Task 3E-1b's cases beside them (Rulings 3E-2 and 3E-3; I5)
// pin the return itself: at the kept offset from the switch's first frame,
// with its items and filter, and on a TV with its remembered card focused;
// after a critical memory warning, the reload; and a grid popped and pushed
// again starts afresh. Task 3E-8's case (Ruling 3E-16, M6) opens a provider
// section from the real Home, over its real source and Home's sources
// faked (FakeHomeSources): the seed shows at once, and the next page reads
// the section once.
//
// Plan 3G (Task 3G-9; Ruling 3G-11): a Search section's grid location,
// pushed as `openGrid` pushes it, opens the Search-section grid over its
// real source and the search fakes (FakeSearchSources), which searches the
// section alone.
import 'dart:async' show unawaited;

import 'package:clock/clock.dart' show Clock, withClock;
import 'package:flutter/services.dart'
    show JSONMethodCodec, LogicalKeyboardKey, MethodCall;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart'
    show GoRouterState, StatefulNavigationShell;
import 'package:nightfall/nightfall.dart'
    show
        InputModality,
        NfBottomPill,
        NfChip,
        NfPageHeader,
        NfPosterCard,
        NfTvRail;
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart' show CallPriority;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press, tabTo;
import 'package:skystream/app/router/grid_links.dart'
    show gridLocation, gridTargetOf;
import 'package:skystream/app/router/grid_route_host.dart';
import 'package:skystream/app/router/library_links.dart'
    show kLibraryOverTitlePath;
import 'package:skystream/app/router/route_extra_codec.dart'
    show GridPushed, TitlePushed;
import 'package:skystream/app/router/routes.dart';
import 'package:skystream/app/router/settings_location.dart'
    show kSettingsOverTitlePath;
import 'package:skystream/app/router/title_links.dart' show titleLocation;
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/app/shell/tab_memory.dart' show TabPage;
import 'package:skystream/common/browse/grid_source.dart'
    show GridBatch, GridFetchFailed, GridFilter, GridRequest;
import 'package:skystream/common/browse/grid_sources.dart'
    show gridSourceProvider;
import 'package:skystream/common/browse/kept_lists.dart'
    show kKeptListMaxAge, keptListsProvider;
import 'package:skystream/common/extensions/failure_reason.dart'
    show FailureReason;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/home/home_choice.dart' show HomeChosen;
import 'package:skystream/common/home/home_feed.dart'
    show HomeFeedPhase, HomeFeedShown, HomeSection;
import 'package:skystream/common/home/home_providers.dart' show HomeProviders;
import 'package:skystream/common/home/home_sources.dart'
    show homeSourcesProvider;
import 'package:skystream/common/l10n/app_locale.dart' show appLocaleProvider;
import 'package:skystream/common/lifecycle/memory_pressure.dart'
    show memoryPressureBusProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/root_navigator_key.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/browse/browse.dart';
import 'package:skystream/features/title/title.dart' show TitleScreen;
import 'package:talker/talker.dart' as tk show LogLevel, TalkerData;

import '../../common/home/support/home_fakes.dart'
    show FakeHomeSources, FakeHostChecks, alphaBase;
import '../../features/home/support/home_screen_fakes.dart'
    show homeScreenOverrides;
import '../../support/grid_fakes.dart';
import '../../support/player_probe.dart';
import '../../support/pump_router_app.dart';
import '../../support/search_fakes.dart'
    show FakeSearchSources, searchOverrides, skyEntry, viewOf;
import '../../support/test_logging.dart';

/// A section's View all, as a screen names one. None of its values is in a
/// reason or a log line the tests expect, so a line that held one would show.
const _target = ProviderSectionGrid(
  'home-providers',
  'trending',
  name: 'Trending Now',
);

/// The tabs that have a grid, in the shell's order.
const _gridTabs = [
  AppDestination.home,
  AppDestination.search,
  AppDestination.explore,
];

/// A title opened over the shell.
const _title = StremioTitle('movie', 'tt1');

/// What the player is opened with.
PlayerLaunch _launch() => PlayerLaunch(
  item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
  videoUrl: 'u',
);

/// The app's navigator.
AppNavigator _nav(RouterHarness app) =>
    app.container.read(appNavigatorProvider);

/// The tab the shell shows, under whatever is over it.
AppDestination _shellTab(WidgetTester tester) => AppDestination.fromBranchIndex(
  tester
      .widget<StatefulNavigationShell>(
        find.byType(StatefulNavigationShell, skipOffstage: false),
      )
      .currentIndex,
);

/// The card of item [i], by its stop.
Finder _card(int i) => find.byWidgetPredicate(
  (widget) => widget is NfPosterCard && widget.stopId == 'grid.$i',
  description: 'card $i',
);

/// Two genres.
const _filters = [
  GridFilter(id: 'drama', label: 'Drama'),
  GridFilter(id: 'comedy', label: 'Comedy'),
];

/// What [request] asked for: its page, how many items came before it, and
/// its filter.
(int, int, String?) _asked(GridRequest request) =>
    (request.page, request.loaded, request.filter);

/// The labels of the chips selected on the grid page on show, its filter row
/// scrolled out of view or not.
List<String> _selected(WidgetTester tester) => [
  for (final chip in tester.widgetList<NfChip>(
    find.descendant(
      of: find.byType(GridPage),
      matching: find.byType(NfChip, skipOffstage: false),
      skipOffstage: false,
    ),
  ))
    if (chip.selected) chip.label,
];

/// The vertical scroll position of the grid page on show.
ScrollPosition _gridPosition(WidgetTester tester) => tester
    .stateList<ScrollableState>(
      find.descendant(
        of: find.byType(GridPage),
        matching: find.byType(Scrollable),
      ),
    )
    .firstWhere((state) => state.widget.axisDirection == AxisDirection.down)
    .position;

/// The grid page on show.
GridPage _page(WidgetTester tester) =>
    tester.widget<GridPage>(find.byType(GridPage));

/// Every grid page and grid host, on show or under another page.
final Finder _anyPage = find.byType(GridPage, skipOffstage: false);
final Finder _anyHost = find.byType(GridRouteHost, skipOffstage: false);

/// Whether [future] has completed once the microtasks queued now have run: a
/// future that was complete already has, and a push's, which completes when
/// its page pops, has not.
Future<bool> _completesAtOnce(Future<void> future) async {
  var done = false;
  unawaited(future.then((_) => done = true));
  await Future<void>.value();
  return done;
}

/// Checks that talker logged one warning since its history was cleaned,
/// `openGrid refused: [why] (ProviderSectionGrid)`: the reason and the
/// target's kind, no field of [_target], and no exception, error or stack
/// handed over, which talker would print.
void _expectRefusal(String why, {required String reason}) {
  final warnings = loggedData(tk.LogLevel.warning);
  expect(warnings, hasLength(1), reason: reason);
  final data = warnings.single;
  final line = data.message ?? '';
  expect(line, 'openGrid refused: $why (ProviderSectionGrid)', reason: reason);
  for (final field in [_target.provider, _target.section, _target.name!]) {
    expect(line, isNot(contains(field)), reason: '$reason: $field');
  }
  _expectNothingHandedOver(data, reason: reason);
}

/// Checks that [data] carries no exception, error or stack.
void _expectNothingHandedOver(tk.TalkerData data, {required String reason}) {
  expect(data.exception, isNull, reason: '$reason: an exception handed over');
  expect(data.error, isNull, reason: '$reason: an error handed over');
  expect(data.stackTrace, isNull, reason: '$reason: a stack handed over');
}

/// The info lines talker logged since its history was cleaned for a grid
/// location that was not pushed.
List<tk.TalkerData> _gridLinkLines() => [
  for (final data in loggedData(tk.LogLevel.info))
    if ((data.message ?? '').contains('grid location that was not pushed'))
      data,
];

/// Checks that talker logged one line for a grid location of [tab] that was
/// not pushed, naming [type], the decoded target's type or `none`, and none
/// of [values], the query's.
void _expectGridLinkLine(
  AppDestination tab,
  String type, {
  required Iterable<String> values,
  required String reason,
}) {
  final lines = _gridLinkLines();
  expect(lines, hasLength(1), reason: reason);
  final line = lines.single.message ?? '';
  expect(
    line,
    'A ${tab.name} grid location that was not pushed lands on the tab ($type)',
    reason: reason,
  );
  for (final value in values) {
    expect(line, isNot(contains(value)), reason: '$reason: $value');
  }
  _expectNothingHandedOver(lines.single, reason: reason);
}

/// Pumps the frame a tab switch asked for, and gives the offset that frame
/// laid the grid page out at: read as soon as the frame is laid out, before
/// any work after it, a jump of the page's own or a focus's reveal.
Future<double> _laidOutAt(WidgetTester tester) async {
  double? offset;
  // Added before the frame builds the page, so it runs before what the
  // page's build and its focus add after the frame.
  tester.binding.addPostFrameCallback(
    (_) => offset = _gridPosition(tester).pixels,
  );
  await tester.pump();
  return offset!;
}

/// Opens the grid on Home over [source], which the test answers with pages
/// of 40, and puts focus on card 38 by the D-pad: row 7, then [next], the
/// press to column 2 (`R`, or `L` in right to left). The pager asks for page
/// 1 on the way down, and it lands. Gives the grid's offset there.
Future<double> _toCard38(
  WidgetTester tester,
  RouterHarness app,
  FakeGridSource source, {
  String next = 'R',
}) async {
  unawaited(_nav(app).openGrid(_target));
  await tester.pumpAndSettle();
  expect(app.location, '/home/$kGridPath');
  source.fetches.single.answer(gridItems(40), more: true);
  await settleGridPage(tester);
  expectFocus('grid.0');
  await press(tester, 'DDDDDD');
  expect(_asked(source.requests.last), (1, 40, null), reason: 'the pager');
  source.fetches.last.answer(gridItems(40, from: 40), more: true);
  await settleGridPage(tester);
  await press(tester, next);
  await tester.pumpAndSettle();
  expectFocus('grid.37');
  final offset = _gridPosition(tester).pixels;
  expect(offset, greaterThan(0));
  return offset;
}

/// Tells the app's memory-pressure bus a critical warning, as Android's trim
/// or iOS's warning does, with talker's line for it kept off the console.
void _criticalWarning(RouterHarness app) {
  final printing = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {};
  try {
    app.container
        .read(memoryPressureBusProvider)
        .emit(MemoryPressureLevel.critical, source: 'test');
  } finally {
    debugPrint = printing;
    talker.cleanHistory();
  }
}

/// Sends [uri] to the app as the platform does, and settles.
Future<void> _link(WidgetTester tester, String uri) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': uri, 'state': null}),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'openGrid on Home, Search and Explore pushes the grid page on that tab, '
    'its target in the location, and completes when it pops',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(tester, source);
      final nav = _nav(app);
      final shellPage = ModalRoute.of(tester.element(find.byType(AppShell)));
      for (final tab in _gridTabs) {
        final reason = tab.name;
        nav.goTab(tab);
        await tester.pumpAndSettle();
        var done = false;
        unawaited(nav.openGrid(_target).then((_) => done = true));
        await tester.pumpAndSettle();
        final state = app.router.state;
        expect(state.matchedLocation, '${tab.path}/$kGridPath', reason: reason);
        expect(state.uri.path, '${tab.path}/$kGridPath', reason: reason);
        expect(state.uri.queryParameters, _target.toQuery(), reason: reason);
        expect(
          state.uri.toString(),
          gridLocation(tab, _target),
          reason: reason,
        );
        expect(gridTargetOf(state), _target, reason: reason);
        expect(state.extra, isA<GridPushed>(), reason: reason);
        // The page, on the tab's own navigator inside the shell.
        expect(_page(tester).target, _target, reason: reason);
        expect(_shellTab(tester), tab, reason: reason);
        final page = tester.element(find.byType(GridPage));
        expect(
          Navigator.of(page),
          isNot(same(rootNavigatorKey.currentState)),
          reason: reason,
        );
        for (final around in [TabPage, AppShell]) {
          expect(
            find.ancestor(
              of: find.byType(GridPage),
              matching: find.byType(around),
            ),
            findsOneWidget,
            reason: '$reason: $around',
          );
        }
        expect(source.requests, hasLength(1), reason: reason);
        source.fetches.single.answer(gridItems(3));
        await tester.pumpAndSettle();
        expect(_card(2), findsOneWidget, reason: reason);
        expect(done, isFalse, reason: '$reason: the page is still up');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(done, isTrue, reason: reason);
        expect(app.location, tab.path, reason: reason);
        expect(_anyPage, findsNothing, reason: reason);
        expect(
          ModalRoute.of(tester.element(find.byType(AppShell))),
          same(shellPage),
          reason: '$reason: the shell was never replaced',
        );
        source.fetches.clear();
      }
    },
  );

  // Ruling 3B-66 (the final review's M5, probe P4): a target whose location
  // can't carry it back, as one with a blank provider or section, would open
  // a page that reads its location as no grid and leaves at once. openGrid
  // refuses it, logged by its reason and kind, and never a field.
  testLogging(
    "openGrid refuses a target its location can't carry back, a blank "
    'provider or section, logs a warning naming the kind and no field, and '
    'completes at once',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(tester, source);
      final nav = _nav(app);
      for (final target in [
        const ProviderSectionGrid('home-providers', ''),
        const ProviderSectionGrid('', 'trending', name: 'Trending Now'),
        const ProviderSectionGrid('home-providers', '  ', name: 'Trending Now'),
      ]) {
        final reason = '$target';
        expect(GridTarget.fromQuery(target.toQuery()), isNull, reason: reason);
        talker.cleanHistory();
        expect(
          await _completesAtOnce(nav.openGrid(target)),
          isTrue,
          reason: reason,
        );
        await tester.pump();
        expect(app.location, '/home', reason: reason);
        expect(_anyHost, findsNothing, reason: reason);
        await tester.pumpAndSettle();
        _expectRefusal('its location names no grid', reason: reason);
      }
      expect(source.requests, isEmpty);
      // A valid target is pushed as before.
      unawaited(nav.openGrid(_target));
      await tester.pumpAndSettle();
      expect(app.location, '/home/$kGridPath');
    },
  );

  testLogging(
    'openGrid on Library or Settings refuses, logs a warning naming the kind '
    'and no field, and completes at once',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(tester, source);
      final nav = _nav(app);
      for (final (where, why) in [
        ('/library', 'library has no grid'),
        ('/settings', 'settings has no grid'),
        ('/settings/app/developer', 'settings has no grid'),
        ('/settings/skystream', 'settings has no grid'),
      ]) {
        app.router.go(where);
        await tester.pumpAndSettle();
        talker.cleanHistory();
        expect(
          await _completesAtOnce(nav.openGrid(_target)),
          isTrue,
          reason: where,
        );
        await tester.pumpAndSettle();
        expect(app.location, where, reason: where);
        expect(_anyHost, findsNothing, reason: where);
        _expectRefusal(why, reason: where);
      }
      expect(source.requests, isEmpty);
    },
  );

  testLogging(
    'openGrid under a title page or the player refuses, logs and completes at '
    'once',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(tester, source);
      final nav = _nav(app);
      // A grid on Home first, so that the tab under the route has a grid of
      // its own: the route over the shell still refuses.
      unawaited(nav.openGrid(_target));
      await tester.pumpAndSettle();
      expect(app.location, '/home/$kGridPath');
      source.fetches.single.answer(gridItems(3));
      await tester.pumpAndSettle();
      for (final (why, open, over) in [
        (
          'a title page covers the shell',
          () async => unawaited(nav.openTitle(_title)),
          kTitlePath,
        ),
        (
          'the player covers the shell',
          () async => unawaited(nav.openPlayer(_launch())),
          kPlayerPath,
        ),
        (
          'a page of Settings covers the shell',
          () async {
            unawaited(nav.openTitle(_title));
            await tester.pumpAndSettle();
            nav.openSettings(SettingsPage.network);
          },
          kSettingsOverTitlePath,
        ),
        (
          'Library covers the shell',
          () async {
            unawaited(nav.openTitle(_title));
            await tester.pumpAndSettle();
            nav.openLibrary(LibraryTab.downloads);
          },
          kLibraryOverTitlePath,
        ),
      ]) {
        await open();
        await tester.pumpAndSettle();
        expect(app.location, over, reason: why);
        talker.cleanHistory();
        expect(
          await _completesAtOnce(nav.openGrid(_target)),
          isTrue,
          reason: why,
        );
        await tester.pumpAndSettle();
        expect(app.location, over, reason: why);
        expect(_anyHost, findsOneWidget, reason: '$why: the grid under it');
        _expectRefusal(why, reason: why);
        if (over case kSettingsOverTitlePath || kLibraryOverTitlePath) {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(app.location, '/home/$kGridPath', reason: why);
      }
      expect(find.byType(PlayerProbe, skipOffstage: false), findsNothing);
      expect(source.requests, hasLength(1));
    },
  );

  // A push keys each page anew, where a `go` would key both by the route's
  // path, as one page (1E Ruling 40). Each page owns its list: the controller
  // is keyed by the target and the page's route key (Rulings 3B-48 and
  // 3B-67), so the second page asks for its own page 0, and a filter picked
  // there leaves the first page as it was, its scroll and its focus too.
  testWidgets(
    'the same target opened twice is two pages with two keys, each with its '
    'own list: a filter on the top page leaves the lower one its filter and '
    "items, and the lower page's scroll and focus come back after the pop",
    (tester) async {
      final source = FakeGridSource(filters: _filters);
      final app = await pumpGridRouterApp(
        tester,
        source,
        preset: FormFactorPreset.tv,
        location: '/explore',
      );
      final nav = _nav(app);
      unawaited(nav.openGrid(_target));
      await tester.pumpAndSettle();
      expect(app.location, '/explore/$kGridPath');
      source.fetches.single.answer(gridItems(40));
      await settleGridPage(tester);
      expectFocus('grid.0');
      // Three rows down: the reveal scrolls the page.
      await press(tester, 'DDD');
      await tester.pumpAndSettle();
      final focused = focusedStopId()!;
      final offset = _gridPosition(tester).pixels;
      expect([focused, offset], [isNot('grid.0'), greaterThan(0)]);
      final first = ModalRoute.of(tester.element(find.byType(GridPage)));

      unawaited(nav.openGrid(_target));
      await tester.pumpAndSettle();
      expect(_anyPage, findsNWidgets(2));
      expect(app.location, '/explore/$kGridPath');
      final top = ModalRoute.of(tester.element(find.byType(GridPage)));
      expect(top, isNot(same(first)));
      expect(
        (top!.settings as Page<Object?>).key,
        isNot((first!.settings as Page<Object?>).key),
      );
      expect(_page(tester).target, _target);
      // Its own list: its own page 0, and no card until that lands.
      expect(source.requests.map(_asked), [(0, 0, null), (0, 0, null)]);
      expect(find.byType(NfPosterCard), findsNothing);
      source.fetches.last.answer(gridItems(4, from: 100));
      await settleGridPage(tester);
      // Comedy on the top page: only the top page's list reloads.
      await tester.tap(find.widgetWithText(NfChip, 'Comedy'));
      await tester.pump();
      expect(_asked(source.requests.last), (0, 0, 'comedy'));
      source.fetches.last.answer(gridItems(3, from: 200));
      await settleGridPage(tester);
      expect(_selected(tester), ['Comedy']);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_anyPage, findsOneWidget);
      expect(
        ModalRoute.of(tester.element(find.byType(GridPage))),
        same(first),
        reason: 'the first page, as it was',
      );
      expect(app.location, '/explore/$kGridPath');
      expect(source.requests, hasLength(3), reason: 'it asks for nothing');
      expect(_selected(tester), ['All']);
      final index = int.parse(focused.substring('grid.'.length));
      expect(
        tester.widget<NfPosterCard>(_card(index)).title,
        'Title $index',
        reason: 'its own items',
      );
      expect(
        [focusedStopId(), _gridPosition(tester).pixels],
        [focused, offset],
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(app.location, '/explore');
      expect(_anyPage, findsNothing);
    },
  );

  // Ruling 3B-48 (the final review's M2, probe P2): one target on two tabs is
  // two pages, each with its own list. A switch builds the new tab's page
  // before the old tab's goes, so a list kept by the target alone would hand
  // Home's page Search's filter and items, with no request.
  testWidgets(
    "one target open on two tabs: each tab's grid page keeps its own filter "
    'and items across a switch, so Home comes back under its own filter and '
    'asks for its own page 0',
    (tester) async {
      final source = FakeGridSource(filters: _filters);
      final app = await pumpGridRouterApp(tester, source);
      final nav = _nav(app);
      // Home's grid, under All.
      unawaited(nav.openGrid(_target));
      await tester.pumpAndSettle();
      source.fetches.last.answer(gridItems(4));
      await settleGridPage(tester);
      // Search's grid of the same target, with Comedy picked there.
      nav.goTab(AppDestination.search);
      await tester.pumpAndSettle();
      unawaited(nav.openGrid(_target));
      await tester.pumpAndSettle();
      source.fetches.last.answer(gridItems(4, from: 100));
      await settleGridPage(tester);
      await tester.tap(find.widgetWithText(NfChip, 'Comedy'));
      await tester.pump();
      source.fetches.last.answer(gridItems(4, from: 200));
      await settleGridPage(tester);
      expect(_selected(tester), ['Comedy']);
      final asked = source.requests.length;

      // Back on Home: Home's own list, under Home's own filter. The kept
      // lists are cleared first, so the return reloads it (plan 3E).
      app.container.read(keptListsProvider).clear();
      nav.goTab(AppDestination.home);
      await tester.pumpAndSettle();
      expect(app.location, '/home/$kGridPath');
      expect(source.requests, hasLength(asked + 1));
      expect(_asked(source.requests.last), (0, 0, null));
      expect(_selected(tester), ['All']);
      expect(find.byType(NfPosterCard), findsNothing, reason: "not Search's");
      source.fetches.last.answer(gridItems(4, from: 300));
      await settleGridPage(tester);
      expect(tester.widget<NfPosterCard>(_card(0)).title, 'Title 300');
    },
  );

  testWidgets(
    'a process restore brings the grid page back from its location and its '
    'marker',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(tester, source, location: '/search');
      unawaited(_nav(app).openGrid(_target));
      await tester.pumpAndSettle();
      expect(app.location, '/search/$kGridPath');
      source.fetches.single.answer(gridItems(3));
      await tester.pumpAndSettle();
      await tester.restartAndRestore(); // a new container and a new router
      await tester.pumpAndSettle();
      expect(app.location, '/search/$kGridPath');
      expect(
        app.router.state.uri.toString(),
        gridLocation(AppDestination.search, _target),
      );
      expect(_shellTab(tester), AppDestination.search);
      expect(_anyPage, findsOneWidget);
      expect(_page(tester).target, _target);
      expect(
        GoRouterState.of(tester.element(find.byType(GridPage))).extra,
        isA<GridPushed>(),
        reason: 'the marker comes back as the marker',
      );
      // The new container's controller asks for page 0 again.
      expect(source.requests, hasLength(2));
      source.fetches.last.answer(gridItems(2, from: 10));
      await tester.pumpAndSettle();
      expect(_card(1), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(app.location, '/search');
      expect(_anyPage, findsNothing);
    },
  );

  // Ruling 3B-33, M2 (F§1.4): `goBranch` restores the branch's saved match
  // list. The redirect runs on its base location, `/home`, which passes, and
  // the pushed grid comes back inside the restored list: the redirect never
  // sees the grid's own location, so it neither sends it away nor logs it.
  testLogging(
    'a tab switch away from a grid page and back brings it back on top of its '
    'tab',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(tester, source);
      final nav = _nav(app);
      unawaited(nav.openGrid(_target));
      await tester.pumpAndSettle();
      expect(app.location, '/home/$kGridPath');
      source.fetches.single.answer(gridItems(3));
      await tester.pumpAndSettle();
      talker.cleanHistory();
      nav.goTab(AppDestination.search);
      await tester.pumpAndSettle();
      expect(app.location, '/search');
      expect(_anyPage, findsNothing, reason: 'the tab left is unmounted');
      nav.goTab(AppDestination.home);
      await tester.pumpAndSettle();
      expect(app.location, '/home/$kGridPath');
      expect(
        app.router.state.uri.toString(),
        gridLocation(AppDestination.home, _target),
      );
      expect(app.router.state.extra, isA<GridPushed>());
      expect(_anyPage, findsOneWidget);
      expect(_page(tester).target, _target);
      expect(_gridLinkLines(), isEmpty);
      expect(loggedData(tk.LogLevel.warning), isEmpty);
      // The grid is a page over Home's root, as before the switch.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(app.location, '/home');
      expect(_anyPage, findsNothing);
    },
  );

  // Ruling 3B-66 (the final review's M1 (b), probe P1): a tab return loads
  // page 0 again (Ruling 3B-10). The page keeps its own offset in its page
  // storage, with the filter it was under, and jumps back to it once page 0
  // has laid out, up to page 0's extent; past page 0, or under another
  // filter, the grid comes back at its top. Until page 0 lands, its skeleton
  // shows at the top.
  testWidgets(
    "a grid page's scroll comes back on a tab return once page 0 lands, up "
    "to page 0's extent; past page 0, or kept under another filter, it comes "
    'back at its top',
    (tester) async {
      final source = FakeGridSource(filters: _filters);
      final app = await pumpGridRouterApp(tester, source);
      final nav = _nav(app);
      Future<void> away() async {
        nav.goTab(AppDestination.library);
        await tester.pumpAndSettle();
        // The kept lists are cleared, so the return reloads page 0 (plan 3E).
        app.container.read(keptListsProvider).clear();
        nav.goTab(AppDestination.home);
        await tester.pump();
      }

      unawaited(nav.openGrid(_target));
      await tester.pumpAndSettle();
      source.fetches.single.answer(gridItems(30), more: true);
      await settleGridPage(tester);
      final extent = _gridPosition(tester).maxScrollExtent;
      expect(extent, greaterThan(400));
      _gridPosition(tester).jumpTo(400);
      await tester.pumpAndSettle();

      // P1: page 0 again, its skeleton at the top, then back at 400. Page 0
      // comes from the source's caches a moment later.
      await away();
      expect(source.requests, hasLength(2));
      expect(_gridPosition(tester).pixels, 0, reason: 'the skeleton');
      await tester.pump(const Duration(milliseconds: 100));
      source.fetches.last.answer(gridItems(30), more: true);
      await settleGridPage(tester);
      expect(_gridPosition(tester).pixels, 400);

      // Away while the skeleton shows: the offset kept stays.
      await away();
      await away();
      expect(source.requests, hasLength(4));
      source.fetches.last.answer(gridItems(30), more: true);
      await settleGridPage(tester);
      expect(_gridPosition(tester).pixels, 400);

      // Past page 0: page 1 loaded and the grid scrolled into it.
      _gridPosition(tester).jumpTo(extent);
      await tester.pump();
      expect(_asked(source.requests.last), (1, 30, null));
      source.fetches.last.answer(gridItems(30, from: 30));
      await settleGridPage(tester);
      _gridPosition(tester).jumpTo(extent + 400);
      await tester.pumpAndSettle();
      await away();
      source.fetches.last.answer(gridItems(30), more: true);
      await settleGridPage(tester);
      expect(_gridPosition(tester).pixels, 0, reason: 'past page 0');

      // Under another filter: the return is under the source's own.
      await tester.tap(find.widgetWithText(NfChip, 'Comedy'));
      await tester.pump();
      source.fetches.last.answer(gridItems(30, from: 100), more: true);
      await settleGridPage(tester);
      _gridPosition(tester).jumpTo(400);
      await tester.pumpAndSettle();
      await away();
      expect(_asked(source.requests.last), (0, 0, null));
      source.fetches.last.answer(gridItems(30), more: true);
      await settleGridPage(tester);
      expect(_gridPosition(tester).pixels, 0, reason: 'kept under Comedy');
    },
  );

  // Plan 3E (Task 3E-1b; Rulings 3E-2 and 3E-3; I5): a tab return brings the
  // grid back from its kept list, with no fetch, and its scroll view is made
  // at the offset the page kept, so the switch's first frame lays the grid
  // out there. A TV's remembered card is then mounted when the shell's entry
  // and InitialFocus look, after that frame, and focus comes back to it. The
  // two cases above clear the kept lists before each return: they pin the
  // reload, as after a critical memory warning.
  testWidgets(
    'phonePortrait: a grid scrolled past page 0 comes back on a tab return at '
    'its offset, with its items and filter, and asks nothing',
    (tester) async {
      final source = FakeGridSource(filters: _filters);
      final app = await pumpGridRouterApp(tester, source);
      final nav = _nav(app);
      unawaited(nav.openGrid(_target));
      await tester.pumpAndSettle();
      source.fetches.single.answer(gridItems(40), more: true);
      await settleGridPage(tester);
      await tester.tap(find.widgetWithText(NfChip, 'Comedy'));
      await tester.pump();
      source.fetches.last.answer(gridItems(40, from: 100), more: true);
      await settleGridPage(tester);
      // Comedy's page 1, and the grid scrolled into it, past page 0's
      // extent, with more than a view below: no page is asked there.
      final page0 = _gridPosition(tester).maxScrollExtent;
      _gridPosition(tester).jumpTo(page0);
      await tester.pump();
      expect(_asked(source.requests.last), (1, 40, 'comedy'));
      source.fetches.last.answer(gridItems(40, from: 140), more: true);
      await settleGridPage(tester);
      final offset = page0 + 400;
      _gridPosition(tester).jumpTo(offset);
      await tester.pumpAndSettle();
      final position = _gridPosition(tester);
      expect(position.extentAfter, greaterThan(position.viewportDimension));
      final asked = source.requests.length;

      nav.goTab(AppDestination.search);
      await tester.pumpAndSettle();
      expect(_anyPage, findsNothing);
      nav.goTab(AppDestination.home);
      expect(await _laidOutAt(tester), offset, reason: "the switch's frame");
      await tester.pumpAndSettle();
      expect(app.location, '/home/$kGridPath');
      expect(_gridPosition(tester).pixels, offset);
      expect(_selected(tester), ['Comedy']);
      // Comedy's items, page 1's among them.
      final shown = [
        for (final card in tester.widgetList<NfPosterCard>(
          find.byType(NfPosterCard),
        ))
          (int.parse(card.stopId!.substring('grid.'.length)), card.title),
      ];
      expect(shown, isNotEmpty);
      for (final (index, title) in shown) {
        expect(title, 'Title ${100 + index}');
      }
      expect(shown.any((card) => card.$1 >= 40), isTrue, reason: 'page 1');
      expect(source.requests, hasLength(asked), reason: 'it asks nothing');
    },
  );

  testWidgets(
    'TV: a tab return brings the remembered card back with focus, at the '
    "grid's kept offset, from the first frame",
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(
        tester,
        source,
        preset: FormFactorPreset.tv,
      );
      final nav = _nav(app);
      final offset = await _toCard38(tester, app, source);
      final asked = source.requests.length;

      nav.goTab(AppDestination.search);
      await tester.pumpAndSettle();
      expect(_anyPage, findsNothing);
      nav.goTab(AppDestination.home);
      expect(await _laidOutAt(tester), offset, reason: "the switch's frame");
      // Card 1 is never built on the return: neither look can take it.
      final card1 = findStop('grid.0', skipOffstage: false);
      expect(card1, findsNothing);
      for (var frame = 1; frame <= 10; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(card1, findsNothing, reason: 'frame $frame');
      }
      await tester.pumpAndSettle();
      expect(card1, findsNothing);
      expectFocus('grid.37');
      expect(_gridPosition(tester).pixels, offset);
      expect(source.requests, hasLength(asked), reason: 'it asks nothing');
    },
  );

  testWidgets(
    'TV: after a critical memory warning a tab return reloads page 0 at the '
    'top, focus on card 1',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(
        tester,
        source,
        preset: FormFactorPreset.tv,
      );
      final nav = _nav(app);
      await _toCard38(tester, app, source);
      final asked = source.requests.length;
      nav.goTab(AppDestination.search);
      await tester.pumpAndSettle();
      _criticalWarning(app);
      expect(app.container.read(keptListsProvider).length, 0);

      nav.goTab(AppDestination.home);
      await tester.pump();
      expect(source.requests, hasLength(asked + 1));
      expect(_asked(source.requests.last), (0, 0, null));
      expect(source.requests.last.background, isFalse, reason: 'a reload');
      expect(find.byType(NfPosterCard), findsNothing, reason: 'the skeleton');
      expect(_gridPosition(tester).pixels, 0);
      source.fetches.last.answer(gridItems(40), more: true);
      await settleGridPage(tester);
      await tester.pumpAndSettle();
      expectFocus('grid.0');
      expect(_gridPosition(tester).pixels, 0);
      expect(source.requests, hasLength(asked + 1));
    },
  );

  // Ruling 3E-33(a) (Task 3E-2a's concern 8): a TV return whose remembered
  // stop is gone, as the footer's Retry is, which a kept list doesn't draw,
  // focuses the card now at that place, the last card at the end: the
  // owner's fallback, never no stop, and never the shell's first stop.
  for (final (button, host, way) in [
    ('retry', null, 'DDD'),
    ('verify', 'site.test', 'DDDR'),
  ]) {
    testWidgets("TV: a tab return to a grid left on its footer's $button "
        'focuses its last card, at its end', (tester) async {
      final source = FakeGridSource();
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        overrides: [
          gridSourceProvider.overrideWith((ref, target) => source),
          hostChecksProvider.overrideWithValue(FakeHostChecks()),
        ],
      );
      final nav = _nav(app);
      unawaited(nav.openGrid(_target));
      await tester.pumpAndSettle();
      source.fetches.single.answer(gridItems(30), more: true);
      await settleGridPage(tester);
      expectFocus('grid.0');
      // Down into the grid asks page 1, which fails: "Couldn't load more".
      await press(tester, 'DD');
      expect(_asked(source.requests.last), (1, 30, null), reason: 'the pager');
      source.fetches.last.fail(
        GridFetchFailed(FailureReason.offline, host: host),
      );
      await settleGridPage(tester);
      // Down from the last row reaches the footer's Retry, at the very end, and
      // Verify is beside it.
      await press(tester, way);
      expectFocus('grid-more-$button');
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load more"), findsOneWidget);
      expect(
        _gridPosition(tester).pixels,
        _gridPosition(tester).maxScrollExtent,
        reason: 'the page is at its very end',
      );
      final asked = source.requests.length;

      nav.goTab(AppDestination.search);
      await tester.pumpAndSettle();
      expect(_anyPage, findsNothing);
      nav.goTab(AppDestination.home);
      final first = await _laidOutAt(tester);
      final end = _gridPosition(tester).maxScrollExtent;
      expect(first, end, reason: "the switch's frame lays it out at its end");
      // The return's frames: page 1 is asked again, and its spinner turns,
      // so frames, and no settle.
      for (var frame = 1; frame <= 10; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(focusedStopId(), 'grid.29', reason: 'frame $frame');
      }
      await tester.pump(const Duration(seconds: 2));
      expect(focusedStopId(), 'grid.29', reason: '2 s on');
      expect(_gridPosition(tester).pixels, end, reason: 'it stays at its end');
      expect(source.requests, hasLength(asked + 1));
      expect(_asked(source.requests.last), (1, 30, null), reason: 'page 1');
    });
  }

  // Ruling 3E-31 (Task 3E-1a's review, I1), over the page: a stale grid that
  // comes back at its end asks for its next page as it shows, while its
  // background refresh runs. That page is asked once the refresh ends,
  // whatever it ends in, so the grid pages on. (The review's probe, adapted.)
  for (final how in ['an equal list', 'a new list', 'a failure']) {
    testLogging(
      'a stale grid that comes back at its end pages on once its refresh '
      'ends in $how',
      (tester) async {
        var now = DateTime(2026, 11, 27, 10);
        await withClock(Clock(() => now), () async {
          final source = FakeGridSource();
          final app = await pumpGridRouterApp(tester, source);
          final nav = _nav(app);
          unawaited(nav.openGrid(_target));
          await tester.pumpAndSettle();
          source.fetches.single.answer(gridItems(30), more: true);
          await settleGridPage(tester);
          final extent = _gridPosition(tester).maxScrollExtent;
          _gridPosition(tester).jumpTo(extent);
          await tester.pump();
          expect(_asked(source.requests.last), (
            1,
            30,
            null,
          ), reason: 'its end');

          // Away while page 1 loads, which is kept as more to come; back 31
          // minutes later, at the grid's end.
          nav.goTab(AppDestination.library);
          await tester.pumpAndSettle();
          now = now.add(const Duration(minutes: 31));
          nav.goTab(AppDestination.home);
          await tester.pumpAndSettle();
          final refresh = source.fetches.last;
          expect(refresh.request.background, isTrue, reason: 'the refresh');
          expect(_gridPosition(tester).pixels, extent, reason: 'at its end');
          final asked = source.requests.length;

          switch (how) {
            case 'a failure':
              refresh.fail(StateError('offline'));
            case 'an equal list':
              refresh.answer(gridItems(30), more: true);
            default:
              refresh.answer(gridItems(30, from: 500), more: true);
          }
          await settleGridPage(tester);
          await tester.pump(const Duration(milliseconds: 500));
          expect(source.requests, hasLength(asked + 1), reason: 'once');
          expect(_asked(source.requests.last), (1, 30, null));
          expect(source.requests.last.background, isFalse);
        });
      },
    );
  }

  // Ruling 3E-32(c), carried to plan 3S (Task 3S-9): a source that answers
  // from memory lands the refresh before the return's focus has landed.
  testWidgets(
    "TV: back by the rail to a list 30 minutes old, its refresh answered at "
    "once, focus is on the title's new place",
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(
        tester,
        source,
        preset: FormFactorPreset.tv,
      );
      final nav = _nav(app);
      unawaited(nav.openGrid(_target));
      await tester.pumpAndSettle();
      source.fetches.single.answer(gridItems(48));
      await settleGridPage(tester);
      await press(tester, 'DDRRRRR');
      expectFocus('grid.17');

      nav.goTab(AppDestination.search);
      await tester.pumpAndSettle();
      await tester.pump(kKeptListMaxAge + const Duration(minutes: 1));
      await press(tester, 'LD');
      expectFocus('rail.home');
      // Far more ahead of it than the grid builds.
      source.ready = GridBatch(
        items: [...gridItems(60, from: 100), ...gridItems(24)],
        more: false,
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(source.requests, hasLength(2));
      expect(source.requests.last.background, isTrue);
      expectFocus('grid.77');
      expect(tester.widget<NfPosterCard>(_card(77)).title, 'Title 17');
    },
  );

  testWidgets('a grid popped and pushed again starts afresh', (tester) async {
    final source = FakeGridSource(filters: _filters);
    final app = await pumpGridRouterApp(tester, source);
    final nav = _nav(app);
    unawaited(nav.openGrid(_target));
    await tester.pumpAndSettle();
    source.fetches.single.answer(gridItems(40), more: true);
    await settleGridPage(tester);
    await tester.tap(find.widgetWithText(NfChip, 'Comedy'));
    await tester.pump();
    source.fetches.last.answer(gridItems(40, from: 100), more: true);
    await settleGridPage(tester);
    _gridPosition(tester).jumpTo(600);
    await tester.pumpAndSettle();
    final lists = app.container.read(keptListsProvider);
    expect(lists.length, 1);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(app.location, '/home');
    expect(lists.length, 0, reason: 'its page ended, and its list with it');

    // A new push: its own page 0, under the source's own filter, at the top.
    unawaited(nav.openGrid(_target));
    await tester.pumpAndSettle();
    expect(source.requests, hasLength(3));
    expect(_asked(source.requests.last), (0, 0, null));
    expect(find.byType(NfPosterCard), findsNothing, reason: 'the skeleton');
    source.fetches.last.answer(gridItems(40, from: 300), more: true);
    await settleGridPage(tester);
    expect(_selected(tester), ['All']);
    expect(_gridPosition(tester).pixels, 0);
    expect(tester.widget<NfPosterCard>(_card(0)).title, 'Title 300');
  });

  testWidgets(
    'TV, right to left: the remembered card and the offset come back',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(
        tester,
        source,
        preset: FormFactorPreset.tv,
        textDirection: TextDirection.rtl,
      );
      final nav = _nav(app);
      // Column 2 is left of column 1.
      final offset = await _toCard38(tester, app, source, next: 'L');
      expect(
        tester.getRect(_card(37)).right,
        lessThanOrEqualTo(tester.getRect(_card(36)).left),
      );
      final asked = source.requests.length;

      nav.goTab(AppDestination.search);
      await tester.pumpAndSettle();
      nav.goTab(AppDestination.home);
      expect(await _laidOutAt(tester), offset, reason: "the switch's frame");
      await tester.pumpAndSettle();
      expect(findStop('grid.0', skipOffstage: false), findsNothing);
      expectFocus('grid.37');
      expect(_gridPosition(tester).pixels, offset);
      expect(source.requests, hasLength(asked), reason: 'it asks nothing');
    },
  );

  // The final re-review's concern 4 (Ruling 3B-71, R1; probe P8): M3's rule
  // is for focus parked on no stop. On a TV tab return, InitialFocus brings
  // back the stop the viewer left, a chip, before page 0 lands: that is the
  // viewer's place, which an empty page 0 leaves as it is. The first push,
  // with focus on no stop, still lands on the chip in force (probe P3).
  testWidgets(
    'TV: a first page 0 that lands empty puts focus on the chip in force, '
    'but on a tab return onto a remembered chip, an empty page 0 leaves '
    'focus there',
    (tester) async {
      final source = FakeGridSource(filters: _filters, initialFilter: 'comedy');
      final app = await pumpGridRouterApp(
        tester,
        source,
        preset: FormFactorPreset.tv,
      );
      final nav = _nav(app);
      unawaited(nav.openGrid(_target));
      await tester.pumpAndSettle();
      expect(focusedStopId(), isNull, reason: 'while page 0 loads');
      source.fetches.last.answer(const []);
      await settleGridPage(tester);
      expectFocus('grid-filters.2');
      // The viewer goes to All, and leaves it there for Library.
      await press(tester, 'LL');
      expectFocus('grid-filters.0');
      nav.goTab(AppDestination.library);
      await tester.pumpAndSettle();
      nav.goTab(AppDestination.home);
      await tester.pump();
      await tester.pump();
      expect(source.requests, hasLength(2));
      expectFocus('grid-filters.0');
      source.fetches.last.answer(const []);
      await settleGridPage(tester);
      await tester.pumpAndSettle();
      expect(find.text('Nothing to show here'), findsOneWidget);
      expectFocus('grid-filters.0');
    },
  );

  testWidgets(
    "a card on the grid page opens its title page over the shell, its "
    "marker's autoPlay false",
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(tester, source);
      final shellPage = ModalRoute.of(tester.element(find.byType(AppShell)));
      unawaited(_nav(app).openGrid(_target));
      await tester.pumpAndSettle();
      expect(app.location, '/home/$kGridPath');
      final items = gridItems(3);
      source.fetches.single.answer(items);
      await tester.pumpAndSettle();
      await tester.tap(_card(1));
      await tester.pumpAndSettle();
      expect(app.location, kTitlePath);
      final state = app.router.state;
      expect(state.uri.toString(), titleLocation(items[1].target));
      expect(
        state.extra,
        isA<TitlePushed>().having((m) => m.autoPlay, 'autoPlay', isFalse),
      );
      expect(
        tester.widget<TitleScreen>(find.byType(TitleScreen)).target,
        items[1].target,
      );
      expect(
        Navigator.of(tester.element(find.byType(TitleScreen))),
        same(rootNavigatorKey.currentState),
        reason: 'over the shell, on the root navigator',
      );
      expect(_shellTab(tester), AppDestination.home);
      expect(_anyPage, findsOneWidget, reason: 'the grid stays under it');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(app.location, '/home/$kGridPath');
      expect(_card(1), findsOneWidget);
      expect(
        ModalRoute.of(tester.element(find.byType(AppShell))),
        same(shellPage),
        reason: 'the shell was never replaced',
      );
    },
  );

  // Ruling 3B-4 and 3B-33, M9: a `go` keys a page by its path pattern (1E
  // Ruling 40), so a grid is pushed only. The log says what happened by the
  // decoded target's type, or "none", and holds no value of the query, which a
  // later kind may fill with a provider's own ids (rule 3).
  testLogging(
    "a go to a grid location lands on its tab's root, with nothing pushed, "
    "and the log names the decoded target's type and no value of the query",
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(tester, source, location: '/library');
      for (final tab in _gridTabs) {
        for (final (location, type, values) in [
          (
            gridLocation(tab, _target),
            'ProviderSectionGrid',
            _target.toQuery().values,
          ),
          (
            '${tab.path}/$kGridPath?kind=nope&provider=secret-feed'
                '&section=secret-row&name=Hidden',
            'none',
            const ['nope', 'secret-feed', 'secret-row', 'Hidden'],
          ),
        ]) {
          final reason = '${tab.name}: $type';
          app.router.go('/library');
          await tester.pumpAndSettle();
          talker.cleanHistory();
          app.router.go(location);
          await tester.pumpAndSettle();
          expect(app.location, tab.path, reason: reason);
          expect(_shellTab(tester), tab, reason: reason);
          expect(_anyHost, findsNothing, reason: reason);
          expect(_anyPage, findsNothing, reason: reason);
          _expectGridLinkLine(tab, type, values: values, reason: reason);
        }
      }
      expect(source.requests, isEmpty);
    },
  );

  // Review Focus 4: a link reaches the router as a `go` does, warm or cold.
  testLogging(
    "a link to a grid location, warm or cold, lands on its tab's root with "
    'nothing pushed',
    (tester) async {
      final source = FakeGridSource();
      final cold =
          'skystreamapp://open${gridLocation(AppDestination.search, _target)}';
      final app = await pumpGridRouterApp(tester, source, location: cold);
      expect(app.location, '/search');
      expect(_anyHost, findsNothing);
      _expectGridLinkLine(
        AppDestination.search,
        'ProviderSectionGrid',
        values: _target.toQuery().values,
        reason: 'cold',
      );
      talker.cleanHistory();
      await _link(
        tester,
        'skystreamapp://open${gridLocation(AppDestination.explore, _target)}',
      );
      expect(app.location, '/explore');
      expect(_shellTab(tester), AppDestination.explore);
      expect(_anyHost, findsNothing);
      _expectGridLinkLine(
        AppDestination.explore,
        'ProviderSectionGrid',
        values: _target.toQuery().values,
        reason: 'warm',
      );
      expect(source.requests, isEmpty);
    },
  );

  testWidgets(
    'a pushed grid location whose query names no grid leaves after its first '
    'frame',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(tester, source, location: '/explore');
      for (final query in [
        'kind=nope&provider=p&section=s',
        'kind=section&provider=p',
        'kind=section&provider=%20&section=s',
        // No UTF-8: the query does not decode, and the page's build must not
        // throw (1E Ruling 55).
        'kind=section&provider=p&section=s&x=%FF',
      ]) {
        unawaited(
          app.router.push<void>(
            '/explore/$kGridPath?$query',
            extra: const GridPushed(),
          ),
        );
        await tester.pump();
        // A pushed page's first frame is built offstage: the app's
        // HeroController measures it there.
        expect(
          _anyHost,
          findsOneWidget,
          reason: 'the marker lets it through to its host: $query',
        );
        expect(_anyPage, findsNothing, reason: query);
        await tester.pumpAndSettle();
        expect(app.location, '/explore', reason: query);
        expect(_anyHost, findsNothing, reason: query);
      }
      expect(source.requests, isEmpty);
    },
  );

  // Ruling 2J-26 (1), for a grid: `pop` takes the router's top page. A grid
  // sits in its tab's navigator, where it stays current while a title page
  // covers the shell, so a host that left on its own navigator's word would
  // pop the title instead. It waits until it is the router's top page.
  testWidgets(
    'a restored grid under a title, whose query names no grid, waits until it '
    'is on top, and never pops the page over it',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(tester, source, location: '/search');
      // Two pushes before a frame: the grid is never on top, so it is still
      // there to be saved, as a page from another version would be.
      unawaited(
        app.router.push<void>(
          '/search/$kGridPath?kind=nope',
          extra: const GridPushed(),
        ),
      );
      unawaited(_nav(app).openTitle(_title));
      await tester.pumpAndSettle();
      expect(app.location, kTitlePath);
      expect(_anyHost, findsOneWidget, reason: 'it waits under the title');
      expect(find.byType(TitleScreen), findsOneWidget);
      await tester.restartAndRestore(); // a new container and a new router
      await tester.pumpAndSettle();
      expect(app.location, kTitlePath);
      expect(_anyHost, findsOneWidget, reason: 'it waits under the title');
      expect(find.byType(TitleScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(app.location, '/search');
      expect(_anyHost, findsNothing);
      expect(find.byType(TitleScreen, skipOffstage: false), findsNothing);
      expect(source.requests, isEmpty);
    },
  );

  // The host asks the router again once its frame is done: a page pushed over
  // it after its build, in that frame, puts it back to waiting.
  testWidgets(
    'a grid with no target that a title covers before it leaves waits for the '
    'title to go',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(tester, source, location: '/explore');
      unawaited(
        app.router.push<void>(
          '/explore/$kGridPath?kind=nope',
          extra: const GridPushed(),
        ),
      );
      // Runs after the frame that builds the host on top, and before the
      // host's own look after it.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_nav(app).openTitle(_title)),
      );
      await tester.pump();
      await tester.pumpAndSettle();
      expect(app.location, kTitlePath);
      expect(_anyHost, findsOneWidget, reason: 'it waits under the title');
      expect(find.byType(TitleScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(app.location, '/explore');
      expect(_anyHost, findsNothing);
      expect(find.byType(TitleScreen, skipOffstage: false), findsNothing);
    },
  );

  testWidgets(
    'TV: Back from a grid page returns focus to the stop that opened it, and '
    'the rail comes back',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(
        tester,
        source,
        preset: FormFactorPreset.tv,
        location: '/search',
      );
      expectFocus('search-field');
      expect(find.byType(NfTvRail), findsOneWidget);
      unawaited(_nav(app).openGrid(_target));
      await tester.pumpAndSettle();
      expect(app.location, '/search/$kGridPath');
      expect(find.byType(NfTvRail), findsNothing, reason: 'a pushed page');
      source.fetches.single.answer(gridItems(8));
      await tester.pumpAndSettle();
      expectFocus('grid.0');
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(app.location, '/search');
      expect(_anyPage, findsNothing);
      expect(find.byType(NfTvRail), findsOneWidget);
      expectFocus('search-field');
    },
  );

  // IX-18 and Ruling 3B-33, M12: off a TV, a keyboard's focus comes back to
  // the control that opened the page, still shown.
  testWidgets(
    'desktop: Back from a grid page returns focus to the stop that opened it',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(
        tester,
        source,
        preset: FormFactorPreset.desktop,
        location: '/search',
      );
      // The cursor stands in the field as Search opens; a key shows focus, and
      // goes on from there.
      expectFocus('search-field');
      await press(tester, 'D');
      expectFocus('search-extensions');
      final opener = tester.element(find.byType(AppShell));
      expect(InputModality.focusVisibleOf(opener), isTrue);
      unawaited(_nav(app).openGrid(_target));
      await tester.pumpAndSettle();
      expect(app.location, '/search/$kGridPath');
      source.fetches.single.answer(gridItems(8));
      await tester.pumpAndSettle();
      // Focus moves into the grid page.
      await press(tester, 'D');
      expect(focusedStopId(), isNot(anyOf(isNull, 'search-extensions')));
      // Esc, the keyboard's Back.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(app.location, '/search');
      expect(_anyPage, findsNothing);
      expectFocus('search-extensions');
      expect(
        InputModality.focusVisibleOf(tester.element(find.byType(AppShell))),
        isTrue,
      );
    },
  );

  // Ruling 3B-18 and 3B-33, M12: Esc has no dead end on the grid page. Off a
  // TV, each of its controls passes Esc on to the page's own BackOnDismiss,
  // which pops it: there is no Scaffold, DropdownMenu or hand-made route in
  // its way. The footer's Retry comes after the cards in the Tab order, as
  // the grid page's own tests pin it (3B-5's M5).
  testWidgets(
    'desktop: Esc pops the grid page with focus on its Back, a filter chip, a '
    "card, the failed state's Retry, and the Couldn't load more footer's Retry",
    (tester) async {
      final source = FakeGridSource(
        filters: const [GridFilter(id: 'drama', label: 'Drama')],
      );
      final app = await pumpGridRouterApp(
        tester,
        source,
        preset: FormFactorPreset.desktop,
        location: '/search',
      );
      void loaded() => source.fetches.last.answer(gridItems(3));
      void failed() => source.fetches.last.fail(
        const GridFetchFailed(FailureReason.offline),
      );
      void moreToCome() => source.fetches.last.answer(gridItems(3), more: true);
      void page1Failed() {
        expect(source.requests.last.page, 1, reason: 'the pager asked');
        failed();
      }

      for (final (stop, land) in <(String, List<void Function()>)>[
        ('grid-back', [loaded]),
        ('grid-filters.1', [loaded]),
        ('grid.1', [loaded]),
        ('grid-retry', [failed]),
        // Page 0 says more is to come, and its three cards leave the view
        // short, so the pager asks for page 1 at once, which fails.
        ('grid-more-retry', [moreToCome, page1Failed]),
      ]) {
        unawaited(_nav(app).openGrid(_target));
        await tester.pumpAndSettle();
        expect(app.location, '/search/$kGridPath', reason: stop);
        expect(source.requests.last.page, 0, reason: stop);
        for (final answer in land) {
          answer();
          await settleGridPage(tester);
        }
        await tabTo(tester, stop);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(app.location, '/search', reason: stop);
        expect(_anyPage, findsNothing, reason: stop);
        expect(_shellTab(tester), AppDestination.search, reason: stop);
      }
    },
  );

  // Ruling 3B-18 and 3B-33, M12: on a TV, Esc is the remote's Back. On a
  // pushed grid page it pops the page, focus going back to the stop that
  // opened it, and the next Esc climbs the ladder's next rung, as the
  // remote's does: from the tab's content to its item on the rail.
  testWidgets(
    "TV: Esc follows the remote's ladder: with focus on a card, it pops the "
    'grid page',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(
        tester,
        source,
        preset: FormFactorPreset.tv,
        location: '/search',
      );
      expectFocus('search-field');
      unawaited(_nav(app).openGrid(_target));
      await tester.pumpAndSettle();
      expect(app.location, '/search/$kGridPath');
      source.fetches.single.answer(gridItems(8));
      await tester.pumpAndSettle();
      expectFocus('grid.0');
      await press(tester, 'R');
      expectFocus('grid.1');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(app.location, '/search');
      expect(_anyPage, findsNothing);
      expect(find.byType(NfTvRail), findsOneWidget);
      expectFocus('search-field');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expectFocus('rail.search');
      expect((app.location, app.exits), ('/search', 0));
    },
  );

  testWidgets(
    'phonePortrait: the grid page shows no chrome, and Back pops it',
    (tester) async {
      for (final (direction, reduceMotion) in [
        (TextDirection.ltr, false),
        (TextDirection.rtl, true),
      ]) {
        final source = FakeGridSource();
        final app = await pumpGridRouterApp(
          tester,
          source,
          textDirection: direction,
          reduceMotion: reduceMotion,
        );
        expect(find.byType(NfBottomPill), findsOneWidget);
        // The page's own Back, then the system's.
        for (final back in ['the page', 'the system']) {
          final reason = '${direction.name}: Back by $back';
          unawaited(_nav(app).openGrid(_target));
          await tester.pumpAndSettle();
          expect(app.location, '/home/$kGridPath', reason: reason);
          expect(find.byType(NfBottomPill), findsNothing, reason: reason);
          expect(
            ShellInsets.of(tester.element(find.byType(GridPage))),
            EdgeInsetsDirectional.zero,
            reason: reason,
          );
          source.fetches.last.answer(gridItems(4));
          await tester.pumpAndSettle();
          expect(_card(3), findsOneWidget, reason: reason);
          if (back == 'the page') {
            await tester.tap(findStop('grid-back'));
          } else {
            await tester.binding.handlePopRoute();
          }
          await tester.pumpAndSettle();
          expect(app.location, '/home', reason: reason);
          expect(_anyPage, findsNothing, reason: reason);
          expect(find.byType(NfBottomPill), findsOneWidget, reason: reason);
        }
      }
    },
  );

  // Plan 3E (Task 3E-8; Ruling 3E-16, M6): Home's View all opens the
  // section's grid with the rail's titles seeded under its target, the mark
  // taken off its section and name, so the grid shows them at once, asking
  // nothing. Its source is the real one, over Home's sources, which answer
  // the section by the key exactly as asked: its next page reads the section
  // once, and the pages after ask nothing more. The section has changed since
  // the feed held it, so page 0's titles tell the seed from a read.
  testWidgets(
    'a provider section opened from Home shows its seed at once, its key\'s '
    'leading U+FEFF taken off, and its next page reads the section once',
    (tester) async {
      final seed = gridItems(40);
      final sources = FakeHomeSources()
        ..sectionItems['Trending'] = gridItems(100, from: 1000);
      final app = await pumpRouterApp(
        tester,
        overrides: [
          for (final override in homeScreenOverrides(
            choice: HomeChosen(alphaBase.id),
            view: const AsyncData(HomeProviders([alphaBase])),
            feed: HomeFeedShown(
              providerId: alphaBase.id,
              name: alphaBase.name,
              provider: alphaBase,
              sections: [HomeSection('\uFEFFTrending', seed, live: true)],
              phase: HomeFeedPhase.loaded,
            ),
            continueWatching: const [],
          ))
            // The harness gives the app's own navigator.
            if (override.origin != appNavigatorProvider) override,
          homeSourcesProvider.overrideWithValue(sources),
        ],
      );
      await tester.pump();
      await tester.pump();

      // The rail's heading.
      final heading = findStop('home-row.0.viewAll');
      await tester.ensureVisible(heading);
      await tester.pumpAndSettle();
      await tester.tap(heading);
      await tester.pumpAndSettle();
      const target = ProviderSectionGrid(
        'skystream:dev.skystream.home.alpha',
        'Trending',
        name: 'Trending',
      );
      expect(app.location, '/home/$kGridPath');
      expect(gridTargetOf(app.router.state), target);
      expect(_page(tester).target, target);
      expect(
        tester.widget<NfPageHeader>(find.byType(NfPageHeader)).title,
        'Trending',
      );
      // The seed, at once: the feed's copy, where a read would have given
      // the section as it is now.
      expect(tester.widget<NfPosterCard>(_card(0)).title, 'Title 0');
      expect(tester.widget<NfPosterCard>(_card(1)).title, 'Title 1');

      // Its next page reads the section once, by the key the location keeps,
      // and slices it after the seed's 40; the pages after ask nothing more.
      // The page asks its next page itself while less than a view of the
      // grid lies below, else as it is scrolled to its end.
      for (var page = 1; page <= 3; page++) {
        _gridPosition(tester).jumpTo(_gridPosition(tester).maxScrollExtent);
        await settleGridPage(tester);
      }
      await tester.pumpAndSettle();
      final read = sources.sectionReads.single;
      expect(read.provider, alphaBase);
      expect(read.key, 'Trending');
      expect(read.priority, CallPriority.onScreen);
      expect(tester.widget<NfPosterCard>(_card(99)).title, 'Title 1099');
    },
  );

  // Plan 3G (Task 3G-9; Ruling 3G-11): a Search section's View all, its
  // location as openGrid pushes it, with the push's marker. The grid's source
  // is the real one: the holder under Search holds no query, so the section
  // is searched alone, for the location's query, and nothing else is asked,
  // before the pop or after it.
  testWidgets(
    'a location /search/grid?kind=search… opens the Search-section grid',
    (tester) async {
      final fake = FakeSearchSources();
      final alpha = skyEntry('pkg-a', name: 'Alpha');
      final app = await pumpRouterApp(
        tester,
        location: '/search',
        overrides: [
          ...searchOverrides(
            sources: fake,
            views: Stream.value(viewOf([alpha])),
          ),
          appLocaleProvider.overrideWithBuild((ref, _) => const Locale('en')),
        ],
      );
      final target = SearchSectionGrid('dune', alpha.id, name: 'Alpha films');
      const location =
          '/search/$kGridPath?kind=search&q=dune&section=skystream%3Apkg-a'
          '&name=Alpha+films';
      expect(location, gridLocation(AppDestination.search, target));

      unawaited(app.router.push<void>(location, extra: const GridPushed()));
      await tester.pumpAndSettle();
      expect(app.location, '/search/$kGridPath');
      expect(app.router.state.uri.queryParameters, target.toQuery());
      expect(gridTargetOf(app.router.state), target);
      expect(_page(tester).target, target);
      expect(_shellTab(tester), AppDestination.search);
      final header = tester.widget<NfPageHeader>(find.byType(NfPageHeader));
      expect(header.title, 'Alpha films');
      expect(header.subtitle, 'Results for “dune”');

      // The section alone, for the location's query, as a person asked.
      expect(fake.asked, [alpha.id]);
      final search = fake.searches.single;
      expect(search.query, 'dune');
      expect(search.priority, CallPriority.onScreen);
      search.answer(['Dune', 'Dune: Part Two']);
      await tester.pumpAndSettle();
      expect(tester.widget<NfPosterCard>(_card(0)).title, 'Dune');
      expect(tester.widget<NfPosterCard>(_card(1)).title, 'Dune: Part Two');
      expect(_card(2), findsNothing);

      // Back on Search, which asked nothing of its own.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(app.location, '/search');
      expect(_anyPage, findsNothing);
      expect(fake.asked, [alpha.id]);
      expect(fake.tmdb, isEmpty);
    },
  );
}
