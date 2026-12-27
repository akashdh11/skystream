// Task 1E-6: the router that the app is built on, and the provider that keeps
// it: its key, the ids its navigators save their state under, what it saves of
// a player launch, and what it sends to the default tab (1E Ruling 43). Where it
// starts and the unknown paths that reach a running app are routes_test.dart's.
import 'dart:async' show unawaited;
import 'dart:convert' show jsonEncode;

import 'package:flutter/widgets.dart'
    show BuildContext, Builder, ModalRoute, Navigator, Route, SizedBox;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart'
    show StatefulNavigationShell, StatefulNavigationShellState;
import 'package:sky_core/sky_core.dart'
    show AppDestination, MultimediaItem, PlayerLaunch;
import 'package:skystream/app/router/app_router.dart';
import 'package:skystream/app/router/player_route_host.dart';
import 'package:skystream/app/router/routes.dart';
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/app/shell/current_tab_container.dart';
import 'package:skystream/common/navigation/default_home_provider.dart';
import 'package:skystream/common/navigation/root_navigator_key.dart';
import 'package:skystream/features/explore/explore.dart';
import 'package:skystream/features/settings/settings.dart';

import '../../support/pump_router_app.dart';
import '../../support/settings_stops.dart';

void main() {
  testWidgets('the router is built on the root navigator key, so code outside '
      'lib/app reaches the root navigator through it', (tester) async {
    final app = await pumpRouterApp(tester);
    expect(app.router.routerDelegate.navigatorKey, same(rootNavigatorKey));
    expect(rootNavigatorKey.currentState, isNotNull);
  });

  testWidgets('the root navigator, the shell and each tab\'s navigator save '
      'their state under router, shell and branch-<tab>', (tester) async {
    final app = await pumpRouterApp(tester);
    expect(
      (rootNavigatorKey.currentWidget! as Navigator).restorationScopeId,
      'router',
    );
    expect(
      tester
          .state<StatefulNavigationShellState>(
            find.byType(StatefulNavigationShell),
          )
          .restorationId,
      'shell',
    );
    for (final destination in AppDestination.values) {
      app.router.go(destination.path);
      await tester.pumpAndSettle();
      final tab = tester.widget<Navigator>(
        find
            .descendant(
              of: find.byType(CurrentTabContainer),
              matching: find.byType(Navigator),
            )
            .first,
      );
      expect(
        tab.restorationScopeId,
        'branch-${destination.name}',
        reason: destination.path,
      );
    }
  });

  testWidgets('the state the router saves holds the marker of a player '
      'launch and none of its data', (tester) async {
    final app = await pumpRouterApp(tester);
    unawaited(
      app.router.push(
        kPlayerPath,
        extra: PlayerLaunch(
          item: MultimediaItem(title: 'A long series', url: 'u', posterUrl: ''),
          videoUrl: 'https://example.com/stream.m3u8',
        ),
      ),
    );
    await tester.pumpAndSettle();
    final saved = jsonEncode(
      app.router.routeInformationParser
          .restoreRouteInformation(
            app.router.routerDelegate.currentConfiguration,
          )!
          .state,
    );
    expect(saved, contains('"_type":"PlayerLaunch"'));
    expect(saved, isNot(contains('A long series')));
    expect(saved, isNot(contains('stream.m3u8')));
  });

  testWidgets('the provider keeps one router and disposes it with its '
      'container', (tester) async {
    final container = ProviderContainer();
    final router = container.read(appRouterProvider);
    expect(container.read(appRouterProvider), same(router));
    container.dispose();
    expect(() => router.routerDelegate.addListener(() {}), throwsFlutterError);
  });

  testWidgets('the Default Home Screen tab is read, not watched: a change of '
      'it does not replace the router', (tester) async {
    final container = ProviderContainer(
      overrides: [
        defaultHomeDestinationProvider.overrideWithValue(AppDestination.home),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(appRouterProvider);
    container.updateOverrides([
      defaultHomeDestinationProvider.overrideWithValue(AppDestination.search),
    ]);
    expect(container.read(appRouterProvider), same(router));
  });

  testWidgets('an unknown location that starts the app lands on the default '
      'tab, and an unknown page of Settings on its list, not on an error '
      'page', (tester) async {
    for (final (link, location, screen) in [
      ('skystreamapp://open/nowhere', '/explore', ExploreScreen),
      // Plan 6A, R2: Settings has the nearest page to it.
      ('skystreamapp://open/settings/nope', '/settings', SettingsScreen),
    ]) {
      final app = await pumpRouterApp(
        tester,
        defaultHome: AppDestination.explore,
        location: link,
      );
      expect(app.location, location, reason: link);
      expect(find.byType(screen), findsOneWidget, reason: link);
    }
  });

  group('a /player without a launch (1E Ruling 43)', () {
    testWidgets('is sent to the default tab before the host is built, whether '
        'the link starts the app or reaches it while it runs', (tester) async {
      final started = await pumpRouterApp(
        tester,
        defaultHome: AppDestination.explore,
        location: 'skystreamapp://open/player',
      );
      expect(started.location, '/explore');
      expect(find.byType(PlayerRouteHost, skipOffstage: false), findsNothing);
      final running = await pumpRouterApp(
        tester,
        defaultHome: AppDestination.explore,
        location: '/settings',
      );
      running.router.go(kPlayerPath);
      await tester.pump();
      expect(
        find.byType(PlayerRouteHost, skipOffstage: false),
        findsNothing,
        reason: 'the redirect resolves before any page is built',
      );
      await tester.pumpAndSettle();
      expect(running.location, '/explore');
    });

    testWidgets('keeps every tab\'s stack: the shell and its page are not '
        'replaced, and a tab that had a page open comes back with it', (
      tester,
    ) async {
      final app = await pumpRouterApp(tester, location: settingsPage);
      StatefulNavigationShellState shell() =>
          tester.state(find.byType(StatefulNavigationShell));
      Route<Object?>? shellPage() =>
          ModalRoute.of(tester.element(find.byType(AppShell)));
      final stateBefore = shell();
      final pageBefore = shellPage();
      app.router.go(kPlayerPath);
      await tester.pumpAndSettle();
      expect(app.location, '/home');
      shell().goBranch(AppDestination.settings.branchIndex);
      await tester.pumpAndSettle();
      expect(app.location, settingsPage);
      expect(find.byType(SettingsPlacePage), findsOneWidget);
      expect(shell(), same(stateBefore), reason: 'the shell is the same');
      expect(
        shellPage(),
        same(pageBefore),
        reason: 'its page was never replaced',
      );
    });

    testWidgets('is all the redirect sends: from another tab, whatever the '
        'extra that is not a launch, and with a query; a tab\'s page is left '
        'alone', (tester) async {
      final app = await pumpRouterApp(
        tester,
        defaultHome: AppDestination.library,
      );
      for (final (where, extra, lands) in [
        (kPlayerPath, null, '/library'),
        (kPlayerPath, 'a title', '/library'),
        ('$kPlayerPath?from=link', null, '/library'),
        (settingsPage, null, settingsPage),
      ]) {
        app.router.go('/search');
        await tester.pumpAndSettle();
        app.router.go(where, extra: extra);
        await tester.pumpAndSettle();
        expect(app.location, lands, reason: '$where, extra: $extra');
      }
    });

    testWidgets('is sent to the default tab as the setting stands when it is '
        'sent, not as it stood when the router was built', (tester) async {
      final container = ProviderContainer(
        overrides: [
          defaultHomeDestinationProvider.overrideWithValue(AppDestination.home),
        ],
      );
      addTearDown(container.dispose);
      final router = container.read(appRouterProvider);
      // go_router's own hooks, called directly: the harness fixes the setting.
      final configuration = router.configuration;
      container.updateOverrides([
        defaultHomeDestinationProvider.overrideWithValue(AppDestination.search),
      ]);
      late BuildContext context;
      await tester.pumpWidget(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      );
      final player = configuration.buildTopLevelGoRouterState(
        configuration.findMatch(Uri.parse(kPlayerPath)),
      );
      expect(await configuration.topRedirect(context, player), '/search');
      // An unknown location is sent there by the exception handler.
      router.routeInformationParser.onParserException!(
        context,
        configuration.findMatch(Uri.parse('/nowhere')),
      );
      expect(router.routeInformationProvider.value.uri.path, '/search');
    });
  });
}
