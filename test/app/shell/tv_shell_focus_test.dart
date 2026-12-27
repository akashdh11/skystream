// How the shell moves focus between its page and the TV rail, over the real
// router (pumpRouterApp): how focus crosses between the page and the rail, which
// stop it comes back to, where it goes when the first frame is drawn and
// whenever another tab is on show, and what happens under a pushed page, a
// dialog and a player restored over a page. `RailFocus` on its own is
// rail_focus_test.dart's.
//
// The first five tests are the headline behaviours. The real pages cannot show
// everything (a placeholder has one stop, or none), so some tests run the real
// shell over a router whose pages have no stop.
//
// Every tab of the app has a focus stop, the last of them Library since plan
// 5A (Task 5A-5). The cases here and in shell_back_test.dart about a tab that
// has none, as while its page loads, put a made-up page in Library's place
// (`libraryWithoutStop`). Since plan 3F (Task 3F-13b; Ruling 3F-21) Explore,
// over the harness's defaults, with no TMDB key, has its header's source and
// Explore Anime, where it starts; one case enters it by a link. Since plan
// 3E (Task 3E-3) Home, over the harness's defaults, is its first-run state and
// starts on Add repository, so the assertions about its start name
// home-add-repository. None of them shows the real Search tab on a TV, which
// since plan 2J (Task 2J-7) starts on its field: they walk past its rail item,
// or run a router of their own. test/support/pump_router_app_test.dart guards
// it.
import 'dart:async' show unawaited;

import 'package:flutter/services.dart'
    show LogicalKeyboardKey, MethodCall, SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart'
    show GoRoute, GoRouter, StatefulShellBranch, StatefulShellRoute;
import 'package:nightfall/nightfall.dart'
    show
        FocusGroup,
        FocusGroupKind,
        NfBottomPill,
        NfInteractive,
        NfTheme,
        NfTvRail;
import 'package:sky_core/sky_core.dart'
    show AppDestination, MultimediaItem, PlayerLaunch, ProviderSectionGrid;
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        TestStop,
        expectFocus,
        focusedStopId,
        press,
        pumpNfRouter;
import 'package:skystream/app/router/routes.dart' show kGridPath, kPlayerPath;
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/app/shell/current_tab_container.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/grid_fakes.dart';
import '../../support/library_page.dart';
import '../../support/no_debrid.dart';
import '../../support/no_remote.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_stops.dart';

/// A grid of the start tab: a page that lies over the tab's own on a TV too.
const _grid = ProviderSectionGrid(
  'home-providers',
  'trending',
  name: 'Trending',
);

void main() {
  testWidgets(
    'Left from the content edge enters the rail on the current item; Right returns to that stop',
    (tester) async {
      await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings',
      );
      expectFocus(settingsFirstStop);
      await press(tester, 'L');
      expectFocus('rail.settings');
      await press(tester, 'R');
      expectFocus(settingsFirstStop);
    },
  );
  testWidgets(
    'Up and Down move along the rail without switching; OK switches and moves into the content',
    (tester) async {
      final app = await pumpRouterApp(tester, preset: FormFactorPreset.tv);
      // Home starts on its first-run state's primary (plan 3E); Left from it
      // enters the rail on Home's item.
      expectFocus('home-add-repository');
      await press(tester, 'L');
      expectFocus('rail.home');
      await press(tester, 'UU');
      expectFocus('rail.search');
      await press(tester, 'DDDDD');
      expectFocus('rail.settings');
      expect(app.location, '/home');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(app.location, '/settings');
      expectFocus(settingsFirstStop);
    },
  );
  testWidgets(
    'right-to-left: the rail is at the start, on the right; Right enters it and Left returns',
    (tester) async {
      await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings',
        textDirection: TextDirection.rtl,
      );
      expect(
        tester.getCenter(find.byKey(const ValueKey('nf.railBody'))).dx,
        greaterThan(480),
      );
      await press(tester, 'R');
      expectFocus('rail.settings');
      await press(tester, 'L');
      expectFocus(settingsFirstStop);
    },
  );
  testWidgets(
    'a pushed page has no rail: Left at its edge stays; Back brings the rail and the opener back',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpGridRouterApp(
        tester,
        source,
        preset: FormFactorPreset.tv,
      );
      expectFocus('home-add-repository');
      unawaited(app.container.read(appNavigatorProvider).openGrid(_grid));
      await tester.pump();
      await tester.pump();
      source.fetches.single.answer(gridItems(3));
      await tester.pumpAndSettle();
      expect(app.location, '/home/$kGridPath');
      expect(find.byType(NfTvRail), findsNothing);
      expectFocus('grid.0');
      await press(tester, 'L');
      expectFocus('grid.0');
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(app.location, '/home');
      expect(find.byType(NfTvRail), findsOneWidget);
      expectFocus('home-add-repository');
    },
  );
  testWidgets(
    'TV: a restore into the player over a page of Settings lands on its section, and Back goes on to the rail',
    (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: settingsSecondPage,
      );
      unawaited(app.router.push(kPlayerPath, extra: _launch));
      await tester.pumpAndSettle();
      await tester.restartAndRestore();
      await tester.pumpAndSettle();
      expect(app.location, '/settings');
      expectFocus(settingsSecondStop);
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expectFocus('rail.settings');
    },
  );

  group('in the app', () {
    testWidgets(
      'TV: a restore into the player over a tab root lands on the page, and not on the rail behind the player',
      (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: FormFactorPreset.tv,
          location: '/settings',
        );
        unawaited(app.router.push(kPlayerPath, extra: _launch));
        await tester.pumpAndSettle();
        await tester.restartAndRestore();
        await tester.pumpAndSettle();
        expect(app.location, '/settings');
        expectFocus(settingsFirstStop);
        // The rail is where it is for any tab root, one press away.
        await press(tester, 'L');
        expectFocus('rail.settings');
      },
    );

    // A tab with no stop has its focus on its rail item, and a route over the
    // shell that closes must give it back there: the player
    // opened over the tab and closed, with the rail kept under it, and a player
    // restored over the tab, which closes itself. Focus would otherwise be on
    // the shell's route and on no stop, with the arrows moving nothing (1E
    // Ruling 57).
    testWidgets(
      'TV: with focus parked on a tab\'s rail item, the player opening and closing over the tab leaves it there',
      (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: FormFactorPreset.tv,
          location: '/library',
          overrides: [libraryWithoutStop()],
        );
        expectFocus('rail.library');
        unawaited(app.container.read(appNavigatorProvider).openPlayer(_launch));
        await tester.pumpAndSettle();
        expectFocus('player-probe');
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expect(app.location, '/library');
        expectFocus('rail.library');
        await press(tester, 'D');
        expectFocus('rail.settings');
      },
    );

    // Only focus that is on no stop is moved: a route over the shell that
    // closes gives focus back to the stop it had, the rail's item here, over a
    // tab whose page has stops of its own to take it.
    testWidgets(
      'TV: with focus on the rail over a tab with stops, the player opening and closing leaves it on the rail',
      (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: FormFactorPreset.tv,
          location: '/settings',
        );
        await press(tester, 'L');
        expectFocus('rail.settings');
        unawaited(app.container.read(appNavigatorProvider).openPlayer(_launch));
        await tester.pumpAndSettle();
        expectFocus('player-probe');
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expect(app.location, '/settings');
        expectFocus('rail.settings');
      },
    );

    testWidgets(
      'TV: a restore into the player over a tab with no stop lands on the tab\'s rail item, and the arrows move it',
      (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: FormFactorPreset.tv,
          location: '/library',
          overrides: [libraryWithoutStop()],
        );
        unawaited(app.router.push(kPlayerPath, extra: _launch));
        await tester.pumpAndSettle();
        await tester.restartAndRestore();
        await tester.pumpAndSettle();
        expect(app.location, '/library');
        expectFocus('rail.library');
        await press(tester, 'D');
        expectFocus('rail.settings');
      },
    );

    testWidgets(
      'OK on the current item goes back into the page and leaves the tab alone',
      (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: FormFactorPreset.tv,
          location: '/settings',
        );
        await press(tester, 'L');
        expectFocus('rail.settings');
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expectFocus(settingsFirstStop);
        expect(app.location, '/settings');
      },
    );

    // The new tab's navigator asks for focus for its route in the frame that
    // draws it. Were the park to wait for a frame of its own, the item would lose
    // its look for one, and its label hint would be torn down and fade in again;
    // so the item has focus in every frame after OK, whether the page fades in or
    // (under Reduce Motion) is there at once. The tab has no stop, so once it is
    // up the press stays and the rail walks on.
    for (final reduceMotion in [false, true]) {
      testWidgets(
        'OK on an item whose tab has no stop parks focus on that item through '
        'every frame, and Right stays${reduceMotion ? ', under Reduce Motion' : ''}',
        (tester) async {
          final app = await pumpRouterApp(
            tester,
            preset: FormFactorPreset.tv,
            location: '/settings',
            reduceMotion: reduceMotion,
            overrides: [libraryWithoutStop()],
          );
          await press(tester, 'L');
          await press(tester, 'U');
          expectFocus('rail.library');
          final item = tester
              .widget<NfInteractive>(
                find.byKey(const ValueKey('nf.item.library')),
              )
              .focusNode!;
          await tester.sendKeyEvent(
            LogicalKeyboardKey.select,
            platform: 'android',
          );
          expect(item.hasFocus, isTrue);
          for (var frame = 1; frame <= 6; frame++) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(item.hasFocus, isTrue, reason: 'frame $frame after OK');
          }
          await tester.pumpAndSettle();
          expect(app.location, '/library');
          expectFocus('rail.library');
          // The page has nothing to take it, so the press stays and the rail
          // walks on.
          await press(tester, 'R');
          expectFocus('rail.library');
          await press(tester, 'D');
          expectFocus('rail.settings');
        },
      );
    }

    for (final rtl in [false, true]) {
      testWidgets(
        'only the start direction crosses to the rail at the page\'s edge, and '
        'only the end direction leaves it${rtl ? ', right-to-left' : ''}',
        (tester) async {
          await pumpRouterApp(
            tester,
            preset: FormFactorPreset.tv,
            location: '/settings',
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          );
          final start = rtl ? 'R' : 'L';
          final end = rtl ? 'L' : 'R';
          expectFocus(settingsFirstStop);
          await press(tester, 'U');
          expectFocus(settingsFirstStop);
          // Down goes along the list to its last row, where it stays, and Up
          // returns.
          for (final stop in settingsListStops.skip(1)) {
            await press(tester, 'D');
            expectFocus(stop);
          }
          await press(tester, 'D');
          expectFocus(settingsListStops.last);
          for (final stop in settingsListStops.reversed.skip(1)) {
            await press(tester, 'U');
            expectFocus(stop);
          }
          // The end direction goes into the page beside the list, where it has
          // nowhere left to go, and the start direction comes back.
          for (var i = 0; i < 2; i++) {
            await press(tester, end);
            expectFocus(settingsFirstPageStops.first);
          }
          await press(tester, start);
          expectFocus(settingsFirstStop);
          await press(tester, start);
          expectFocus('rail.settings');
          // Settings is the last item: the start edge and the end of the list
          // keep focus on it.
          for (final key in [start, 'D']) {
            await press(tester, key);
            expectFocus('rail.settings');
          }
          await press(tester, end);
          expectFocus(settingsFirstStop);
        },
      );
    }

    testWidgets(
      'a dialog that opens in the frame of the switch is not parked behind, and the page is entered once it is closed',
      (tester) async {
        final app = await pumpRouterApp(tester, preset: FormFactorPreset.tv);
        final navigator = Navigator.of(
          tester.element(find.byType(AppShell)),
          rootNavigator: true,
        );
        final seen = <String?>[];
        void note() => seen.add(focusedStopId());
        FocusManager.instance.addListener(note);
        addTearDown(() => FocusManager.instance.removeListener(note));
        // The tab changes, and a dialog opens over the shell once the frame has
        // built the new tab (a post-frame callback of the app's own, say). The
        // shell is covered by then: focus on its rail would sit behind the
        // dialog, and the request to enter the page must not be dropped for it.
        app.container.read(appNavigatorProvider).goTab(AppDestination.settings);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(
            navigator.push(
              RawDialogRoute<void>(
                pageBuilder: (context, _, _) => const SizedBox.expand(),
              ),
            ),
          );
        });
        await tester.pumpAndSettle();
        expect(app.location, '/settings');
        navigator.pop();
        await tester.pumpAndSettle();
        expectFocus(settingsFirstStop);
        expect(seen, isNot(contains('rail.settings')));
      },
    );

    testWidgets(
      'a dialog that closes in the frame of the switch leaves the request to land on the page',
      (tester) async {
        final app = await pumpRouterApp(tester, preset: FormFactorPreset.tv);
        final navigator = Navigator.of(
          tester.element(find.byType(AppShell)),
          rootNavigator: true,
        );
        unawaited(
          navigator.push(
            RawDialogRoute<void>(
              pageBuilder: (context, _, _) => const SizedBox.expand(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        // The dialog is on show, and the shell's route has given up traversal.
        // The tab changes, and the dialog goes once the frame has built the new
        // tab: the shell's route is current, and its scope does not know it yet,
        // so the page's stops cannot be entered yet. They are the next frame's.
        app.container.read(appNavigatorProvider).goTab(AppDestination.settings);
        WidgetsBinding.instance.addPostFrameCallback((_) => navigator.pop());
        await tester.pumpAndSettle();
        expect(app.location, '/settings');
        expectFocus(settingsFirstStop);
      },
    );

    testWidgets(
      'off a TV nothing takes focus on the first frame, and the arrows stay in the page but for the side that the pill is at',
      (tester) async {
        // The search stands over the sections there.
        const stops = [settingsSearchStop, ...settingsListStops];
        for (final preset in FormFactorPreset.values.where((p) => !p.isTv)) {
          await pumpRouterApp(
            tester,
            preset: preset,
            location: '/settings',
            overrides: [settingsInOnePane],
          );
          expect(focusedStopId(), isNull, reason: preset.name);
          await press(tester, 'D');
          expectFocus(stops.first);
          final isAtBottom = tester.any(find.byType(NfBottomPill));
          // The pill's own side is pill_focus_test.dart's.
          for (final key in ['L', 'R', if (isAtBottom) 'U']) {
            await press(tester, key);
            expectFocus(stops.first);
          }
          // Down goes along the page to its last row, where Left and Right stay,
          // and Up returns.
          for (final stop in stops.skip(1)) {
            await press(tester, 'D');
            expectFocus(stop);
          }
          for (final key in ['L', 'R', if (!isAtBottom) 'D']) {
            await press(tester, key);
            expectFocus(stops.last);
          }
          for (final stop in stops.reversed.skip(1)) {
            await press(tester, 'U');
            expectFocus(stop);
          }
        }
      },
    );

    testWidgets(
      'a stop that mounts after focus parked on the rail item does not take focus from it',
      (tester) async {
        await pumpRouterApp(
          tester,
          preset: FormFactorPreset.tv,
          location: '/library',
          overrides: [libraryWithoutStop()],
        );
        expectFocus('rail.library');
        // The page's content arrives later, as a stop in the tab's navigator.
        final overlay = Overlay.of(
          tester.element(find.byType(PageWithoutStop)),
        );
        final arrived = OverlayEntry(
          builder: (context) => const Align(child: TestStop('arrived')),
        );
        overlay.insert(arrived);
        addTearDown(() {
          if (arrived.mounted) arrived.remove();
        });
        await tester.pump();
        await tester.pump();
        await tester.pump();
        expectFocus('rail.library');
        // It is the viewer's to ask for: Right enters the page.
        await press(tester, 'R');
        expectFocus('arrived');
      },
    );

    testWidgets('the rail focus goes with the shell: its nodes are disposed', (
      tester,
    ) async {
      await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings',
      );
      final node = tester
          .widget<NfInteractive>(find.byKey(const ValueKey('nf.item.settings')))
          .focusNode!;
      expect(() => node.addListener(() {}), returnsNormally);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(() => node.addListener(() {}), throwsFlutterError);
    });
  });

  // Whatever changes the tab on show runs the first-focus rule: the router, a
  // link from outside, the app navigator, and the rail's OK.
  group('a change of tab', () {
    testWidgets('by the router, into a tab with no stop, parks on its item', (
      tester,
    ) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings',
        overrides: [libraryWithoutStop()],
      );
      expectFocus(settingsFirstStop);
      app.router.go('/library');
      await tester.pumpAndSettle();
      expect(app.location, '/library');
      expectFocus('rail.library');
    });

    testWidgets('by a link from outside, into a tab with no stop, parks on its '
        'item', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings',
        overrides: [libraryWithoutStop()],
      );
      await _pushRouteInformation(tester, '/library');
      await tester.pumpAndSettle();
      expect(app.location, '/library');
      expectFocus('rail.library');
    });

    // Plan 3F (Ruling 3F-21): Explore over the harness's defaults, TMDB mode
    // with no key, shows its no-key state, whose Explore Anime is where it
    // starts.
    testWidgets('by a link from outside, into Explore with no key, enters its '
        'content on explore-state.anime', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings',
      );
      expectFocus(settingsFirstStop);
      await _pushRouteInformation(tester, '/explore');
      await tester.pumpAndSettle();
      expect(app.location, '/explore');
      expectFocus('explore-state.anime');
    });

    testWidgets('by the app navigator, from the rail into a tab with stops, '
        'enters its content', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/library',
        overrides: [libraryWithoutStop()],
      );
      expectFocus('rail.library');
      app.container.read(appNavigatorProvider).goTab(AppDestination.settings);
      await tester.pumpAndSettle();
      expect(app.location, '/settings');
      expectFocus(settingsFirstStop);
    });

    testWidgets('is not a change of location: a location of the same tab '
        'leaves focus where it is', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings',
      );
      await press(tester, 'L');
      expectFocus('rail.settings');
      app.router.go('/settings?again=1');
      await tester.pumpAndSettle();
      expect(app.location, '/settings');
      expectFocus('rail.settings');
    });

    testWidgets(
      'that the rail parks itself keeps that park, and only that change',
      (tester) async {
        // Settings is the Default Home Screen tab, and it has a stop, which the
        // rule would have entered. The app is on a tab that has none, with
        // focus on its item.
        final app = await pumpRouterApp(
          tester,
          preset: FormFactorPreset.tv,
          location: '/library',
          defaultHome: AppDestination.settings,
          overrides: [libraryWithoutStop()],
        );
        expectFocus('rail.library');
        // Back from the rail on another tab changes the tab and parks on the
        // default tab's item, in one go.
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expect(app.location, '/settings');
        expectFocus('rail.settings');
        // The next change of tab runs the rule again.
        await press(tester, 'U');
        expectFocus('rail.library');
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(app.location, '/library');
        expectFocus('rail.library');
        await press(tester, 'D');
        await press(tester, 'O');
        await tester.pumpAndSettle();
        expect(app.location, '/settings');
        expectFocus(settingsFirstStop);
      },
    );
  });

  group('on a shell whose pages have no stop', () {
    testWidgets(
      'under a pushed page the request stays, and lands when the page has a stop',
      (tester) async {
        await _pumpBareShell(tester, location: '/home/sub');
        expect(focusedStopId(), isNull);
        // The page's content arrives later, as a stop in the tab's navigator.
        final overlay = Overlay.of(
          tester.element(find.byKey(const ValueKey('sub'))),
        );
        final arrived = OverlayEntry(
          builder: (context) => const Align(child: TestStop('arrived')),
        );
        overlay.insert(arrived);
        addTearDown(() {
          if (arrived.mounted) arrived.remove();
        });
        await tester.pump();
        await tester.pump();
        await tester.pump();
        expectFocus('arrived');
      },
    );
  });

  // Flutter 3.50 puts the router in a focus scope of its own, which takes focus
  // as the app starts (#192601). On a TV the first focus is the shell's rule
  // (1E Ruling 49), and stays what it was.
  group('under the router\'s own focus scope', () {
    testWidgets(
      'TV: the home opens on its first tile, and one press moves along the row',
      (tester) async {
        await _pumpBareShell(
          tester,
          location: '/home',
          home: Center(
            child: FocusGroup(
              id: 'home.row',
              kind: FocusGroupKind.row,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 3; i++)
                    TestStop('tile$i', order: i, size: const Size(200, 120)),
                ],
              ),
            ),
          ),
        );
        expect([
          for (final node in FocusManager.instance.primaryFocus!.ancestors)
            if (node is FocusScopeNode) node.debugLabel,
        ], contains('Navigator Scope'));
        expectFocus('tile0');
        await press(tester, 'R');
        expectFocus('tile1');
      },
    );
  });
}

final _launch = PlayerLaunch(
  item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
  videoUrl: 'u',
);

/// Sends the app a link, as the platform does to a running app: a route
/// information push.
Future<void> _pushRouteInformation(WidgetTester tester, String location) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.navigation.name,
      SystemChannels.navigation.codec.encodeMethodCall(
        MethodCall('pushRouteInformation', <String, dynamic>{
          'location': location,
        }),
      ),
      (_) {},
    );

/// The real [AppShell] on a TV over a router of its own: one tab, Home, whose
/// root is [home] and whose pushed page `/home/sub` has no stop. The app's
/// pages always have one, and a test of what the shell does while a page has
/// none needs a page that has not; [home] has none unless a test gives it one.
Future<GoRouter> _pumpBareShell(
  WidgetTester tester, {
  required String location,
  Widget home = const SizedBox.expand(),
}) async {
  final router = GoRouter(
    initialLocation: location,
    routes: [
      StatefulShellRoute(
        navigatorContainerBuilder: (context, shell, children) =>
            CurrentTabContainer(navigationShell: shell, children: children),
        builder: (context, state, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => home,
                routes: [
                  GoRoute(
                    path: 'sub',
                    builder: (context, state) =>
                        const SizedBox.expand(key: ValueKey('sub')),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpNfRouter(
    tester,
    (context) => router,
    preset: FormFactorPreset.tv,
    theme: NfTheme.build(device: FormFactorPreset.tv.device),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    above: (app) => ProviderScope(overrides: [noDebrid, noRemote], child: app),
  );
  await tester.pumpAndSettle();
  return router;
}
