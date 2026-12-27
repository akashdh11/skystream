// Task 1E-6: what the route table builds, beyond the shape and the behaviour
// that routes_test.dart pins: the screens it puts in the shell and how, the
// player route's hand-off, and the page that every route builds for itself (1E
// Ruling 34). The ids the navigators save their state under are pinned on the mounted
// navigators, in app_router_test.dart.
import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nightfall/nightfall.dart' show NfPageHeader, NfRow;
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart'
    show
        FormFactorPreset,
        MaterialUiFinders,
        expectFocus,
        focusedStopId,
        press,
        pumpNfRouter;
import 'package:skystream/app/router/routes.dart';
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/app/shell/current_tab_container.dart';
import 'package:skystream/app/shell/tab_memory.dart';
import 'package:skystream/common/desktop/window_strip.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/navigation/root_navigator_key.dart';
import 'package:skystream/features/developer/developer.dart';
import 'package:skystream/features/explore/explore.dart';
import 'package:skystream/features/extensions/extensions.dart'
    show ExtensionHubPage, RepositoryPage, StremioPage;
import 'package:skystream/features/home/home.dart';
import 'package:skystream/features/library/library.dart';
import 'package:skystream/features/search/search.dart';
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/player_probe.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_stops.dart';

final _l10n = AppLocalizationsEn();

/// Every screen of the table, with the location that shows it.
const List<(String, Type)> _screens = [
  ('/home', HomeScreen),
  ('/search', SearchScreen),
  ('/explore', ExploreScreen),
  ('/library', LibraryScreen),
  ('/settings', SettingsScreen),
  ('/settings/general', SettingsPlacePage),
  ('/settings/player', SettingsPlacePage),
  ('/settings/player/controls', SettingsPlacePage),
  ('/settings/subtitles', SettingsPlacePage),
  ('/settings/skystream', ExtensionHubPage),
  ('/settings/cloudstream', ExtensionHubPage),
  ('/settings/nuvio', ExtensionHubPage),
  ('/settings/stremio', StremioPage),
  ('/settings/app', SettingsPlacePage),
  ('/settings/app/developer', DevDisplayReadout),
];

/// The extension systems' sections of Settings: each one's place, what it is
/// called there and on its page, and the stop a TV's focus starts on.
const List<(String, String, String)> _systems = [
  ('skystream', 'SkyStream providers', 'settings-skystream.add'),
  ('cloudstream', 'CloudStream extensions', 'settings-cloudstream.add'),
  ('nuvio', 'Nuvio plugins', 'settings-nuvio.add'),
  ('stremio', 'Stremio add-ons', 'settings-stremio.addons-add'),
];

/// A route data class made as the table's are, to see what its `build` is given.
class _Seen extends GoRouteData with NfRoutePage {
  _Seen(this.onBuild);

  final void Function(BuildContext context) onBuild;

  @override
  Widget build(BuildContext context, GoRouterState state) {
    onBuild(context);
    return const SizedBox();
  }
}

/// Taps [name] in Settings' list, once it is scrolled there.
Future<void> _tapInList(WidgetTester tester, String name) async {
  final row = find.widgetWithText(NfRow, name);
  await tester.scrollUntilVisible(
    row,
    200,
    scrollable: find
        .descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the shell is the app\'s Scaffold around the container, which '
      'mounts the current tab only', (tester) async {
    final app = await pumpRouterApp(tester);
    expect(find.byType(AppShell), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppShell),
        matching: find.byType(CurrentTabContainer),
      ),
      findsOneWidget,
    );
    expect(
      find.ancestor(
        of: find.byType(CurrentTabContainer),
        matching: find.byType(Scaffold),
      ),
      findsOneWidget,
    );
    app.router.go('/search');
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsOneWidget);
    expect(
      find.byType(HomeScreen, skipOffstage: false),
      findsNothing,
      reason: 'the tab that is not showing holds no widgets',
    );
  });

  testWidgets('every screen is built inside a TabPage with its page key', (
    tester,
  ) async {
    final app = await pumpRouterApp(tester);
    for (final (location, screen) in _screens) {
      app.router.go(location);
      await tester.pumpAndSettle();
      final page = tester.widget<TabPage>(
        find.ancestor(of: find.byType(screen), matching: find.byType(TabPage)),
      );
      expect(
        page.pageKey,
        // A page of Settings goes by its own place: one path stands for many.
        location.startsWith('/settings/')
            ? ValueKey<String>(location)
            : GoRouterState.of(tester.element(find.byType(screen))).pageKey,
        reason: location,
      );
    }
  });

  testWidgets('the Settings tab opens the developer page, two pages down, and '
      'Back climbs a page at a time', (tester) async {
    final app = await pumpRouterApp(tester, location: '/settings');
    await _tapInList(tester, _l10n.settingsApp);
    expect(app.location, '/settings/app');
    await tester.tap(find.widgetWithText(NfRow, _l10n.developerOptions));
    await tester.pumpAndSettle();
    expect(app.location, '/settings/app/developer');
    expect(find.byType(DevDisplayReadout), findsOneWidget);
    for (final location in ['/settings/app', '/settings']) {
      await tester.tap(find.byMaterialTooltip('Back'));
      await tester.pumpAndSettle();
      expect(app.location, location);
    }
  });

  // Plan 6A (Task 6A-5): the four systems are sections of Settings, where a
  // list of them stood between (plan 2J, Ruling 2J-3).
  testWidgets("each extension system's page opens from its row in Settings, "
      'under its name, and Back returns to Settings', (tester) async {
    final app = await pumpRouterApp(tester, location: '/settings');
    for (final (system, name, _) in _systems) {
      await _tapInList(tester, name);
      expect(app.location, '/settings/$system');
      final page = find.byType(
        system == 'stremio' ? StremioPage : ExtensionHubPage,
      );
      expect(switch (tester.widget(page)) {
        ExtensionHubPage(:final hub) => hub.system.name,
        StremioPage() => 'stremio',
        _ => null,
      }, system);
      expect(find.widgetWithText(NfPageHeader, name), findsOneWidget);
      await tester.tap(find.byMaterialTooltip('Back'));
      await tester.pumpAndSettle();
      expect(app.location, '/settings', reason: system);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(page, findsNothing);
    }
  });

  // Plan 6C (6C-8): a repository's page has its token for the last part of its
  // place.
  testWidgets("a repository's place opens the hub when nothing has its token, "
      'and so does one that can be no token', (tester) async {
    for (final part in ['0123456789abcdef', 'not-a-token']) {
      final app = await pumpRouterApp(
        tester,
        location: '/settings/skystream/$part',
      );
      await tester.pumpAndSettle();
      expect(find.byType(ExtensionHubPage), findsOneWidget, reason: part);
      expect(find.byType(RepositoryPage), findsNothing, reason: part);
      expect(app.location, '/settings/skystream', reason: part);
    }
  });

  testWidgets('on a TV Down walks to every section and OK goes into its page, '
      'to its first stop, and Back returns to its section', (tester) async {
    final tv = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      location: '/settings',
      // The hubs have a band for a remote on a TV alone.
      overrides: [
        deviceFactsProvider.overrideWithValue(
          const DeviceFacts(
            isTv: true,
            isDesktopOs: false,
            osLowRamFlag: false,
            is32BitUserland: false,
            totalRamMb: 4096,
          ),
        ),
      ],
    );
    expectFocus(settingsFirstStop);
    for (final (index, stop) in settingsListStops.indexed) {
      if (index > 0) await press(tester, 'D');
      expectFocus(stop);
      final section = stop.substring(stop.lastIndexOf('.') + 1);
      final first = {
        'general': 'settings-general.language',
        'player': 'settings-player.default-player',
        'subtitles': 'settings-subtitles.default',
        'profiles': 'settings-profiles.faces.first',
        'accounts': 'settings-accounts.open-subtitles',
        'backup': 'settings-backup.sync-server',
        'remote': 'settings-remote.allow',
        'integrations': 'settings-integrations.tmdb',
        'network': 'settings-network.dns',
        'app': 'settings-app.clear-cache',
        'about': 'settings-about.developer',
        for (final (system, _, first) in _systems) system: first,
      }[section]!;
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect('${tv.router.state.uri}', '/settings?at=$section');
      expectFocus(first);
      expect(find.byMaterialTooltip('Back'), findsNothing);
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expectFocus(stop);
    }
  });

  testWidgets('the player route hands the host the launch it was pushed with, '
      'the player holds focus, and Back closes it', (tester) async {
    final app = await pumpRouterApp(tester);
    final launch = PlayerLaunch(
      item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
      videoUrl: 'v',
    );
    unawaited(app.router.push(kPlayerPath, extra: launch));
    await tester.pumpAndSettle();
    expect(app.location, kPlayerPath);
    expect(
      tester.widget<PlayerProbe>(find.byType(PlayerProbe)).launch,
      same(launch),
    );
    expect(focusedStopId(), 'player-probe');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(PlayerProbe), findsNothing);
    expect(app.location, '/home');
  });

  group('1E Ruling 34: every route builds its page itself', () {
    testWidgets('the five tab roots and the developer page are MaterialPages '
        'too, so they fade and swipe back as the theme says', (tester) async {
      final app = await pumpRouterApp(tester);
      for (final (location, screen) in _screens) {
        app.router.go(location);
        await tester.pumpAndSettle();
        expect(
          ModalRoute.of(tester.element(find.byType(screen))),
          isA<MaterialRouteTransitionMixin<void>>(),
          reason: location,
        );
      }
    });

    testWidgets('a page has go_router\'s own key, name, arguments and '
        'restoration id, and the shell an id of its own', (tester) async {
      final app = await pumpRouterApp(tester);
      app.router.go('/home?q=dune');
      await tester.pumpAndSettle();
      final home = tester.element(find.byType(HomeScreen));
      final page = ModalRoute.of(home)!.settings as MaterialPage<void>;
      final state = GoRouterState.of(home);
      expect(page.key, state.pageKey);
      expect(page.name, '/home');
      expect(page.arguments, <String, String>{'q': 'dune'});
      expect(page.restorationId, state.pageKey.value);
      final shell = tester.element(find.byType(AppShell));
      final shellPage = ModalRoute.of(shell)!.settings as MaterialPage<void>;
      expect(shellPage.key, GoRouterState.of(shell).pageKey);
      // Its key is made of its route's hashCode, which is another one each time
      // the app starts, so nothing below it would be restored (plan 6A).
      expect(shellPage.restorationId, AppShellRouteData.$restorationScopeId);
    });

    testWidgets('a route\'s build runs inside its page, with the page\'s '
        'context', (tester) async {
      late BuildContext seen;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            pageBuilder: (context, state) =>
                _Seen((c) => seen = c).buildPage(context, state),
          ),
        ],
      );
      addTearDown(router.dispose);
      await pumpNfRouter(tester, (_) => router);
      expect(ModalRoute.of(seen)?.settings, isA<MaterialPage<void>>());
    });
  });

  // On Windows and Linux the strip with the window's buttons is to a page what a
  // phone's status bar is, and so it is to an overlay on the root navigator, which
  // is no route page. The platform is the test's (1E Ruling 50).
  group("what is taken at the window's top", () {
    // A desktop's view has no top inset. One with a top inset of its own shows that
    // the strip comes on top of it.
    for (final top in [0.0, 10.0]) {
      testWidgets(
        'on Windows and Linux, with a view top inset of $top, a page and a dialog '
        'have the strip more there, and a header stands 70 dp down the window',
        (tester) async {
          // Insets on every edge, so that "as it is" has something to keep.
          // The desktop preset's density is 1.
          _viewPadding(
            tester,
            FakeViewPadding(left: 8, top: top, right: 12, bottom: 20),
          );
          final strip = WindowStrip.here!.height;
          final taken = EdgeInsets.fromLTRB(8, top + strip, 12, 20);
          final app = await pumpRouterApp(
            tester,
            preset: FormFactorPreset.desktop,
            overrides: [settingsInOnePane],
          );
          for (final (location, screen) in [
            ('/home', HomeScreen),
            ('/settings/app/developer', DevDisplayReadout),
          ]) {
            app.router.go(location);
            await tester.pumpAndSettle();
            for (final page in [find.byType(screen), find.byType(AppShell)]) {
              final context = tester.element(page);
              expect(MediaQuery.paddingOf(context), taken, reason: '$page');
              expect(MediaQuery.viewPaddingOf(context), taken, reason: '$page');
            }
          }
          // The bar at a page's top begins 42 dp down the window on both, or right
          // under what is taken where that is more. Its middle is 28 further.
          expect(
            tester.getCenter(find.byMaterialTooltip('Back')).dy,
            math.max(42, top + strip) + 28,
          );
          late BuildContext dialog;
          unawaited(
            rootNavigatorKey.currentState!.push(
              RawDialogRoute<void>(
                pageBuilder: (context, _, _) {
                  dialog = context;
                  return const SizedBox();
                },
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(MediaQuery.paddingOf(dialog), taken);
          expect(MediaQuery.viewPaddingOf(dialog), taken);
        },
        variant: const TargetPlatformVariant({
          TargetPlatform.windows,
          TargetPlatform.linux,
        }),
      );
    }

    testWidgets('on Android a page keeps the padding the view gives it', (
      tester,
    ) async {
      // A status bar and a home indicator, at the phone's density of 3.
      _viewPadding(tester, const FakeViewPadding(top: 72, bottom: 102));
      const bars = EdgeInsets.only(top: 24, bottom: 34);
      final app = await pumpRouterApp(tester);
      for (final (location, screen) in [
        ('/home', HomeScreen),
        ('/settings/app/developer', DevDisplayReadout),
      ]) {
        app.router.go(location);
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(screen));
        expect(MediaQuery.paddingOf(context), bars, reason: location);
        expect(MediaQuery.viewPaddingOf(context), bars, reason: location);
      }
    });

    // Where there is no strip a page reads nothing of the media for it. The
    // shell's own page lies above the Scaffold, which hands the keyboard to the
    // pages below as room, so reading the media there would rebuild the whole
    // shell at each frame of the keyboard, and a TV's rail does not move for
    // the keyboard.
    testWidgets('on a TV a frame of the keyboard does not rebuild the shell', (
      tester,
    ) async {
      await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings',
      );
      var shells = 0;
      debugOnRebuildDirtyWidget = (element, _) {
        if (element.widget is AppShell) shells++;
      };
      addTearDown(tester.view.resetViewInsets);
      try {
        tester.view.viewInsets = const FakeViewPadding(bottom: 600);
        await tester.pump();
      } finally {
        debugOnRebuildDirtyWidget = null;
      }
      expect(shells, 0);
    });
  });
}

/// Gives the test's view [padding] as both its padding and its view padding,
/// as a system bar is, until the test ends.
void _viewPadding(WidgetTester tester, FakeViewPadding padding) {
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.resetPadding);
  addTearDown(tester.view.resetViewPadding);
}
