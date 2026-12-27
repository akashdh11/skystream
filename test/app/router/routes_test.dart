// Task 1E-6: the typed route table and the app built on it: its shape, where
// the app starts, a platform deep link, an unknown path or a player without
// data, a process restore with a pushed page and with the player, and Ruling
// 34's two (every page is a MaterialPage, so a TV's pages fade and iOS swipes
// back). Plan 3B adds the grid routes (Ruling 3B-3) and which pages are a
// tab's root (Ruling 3B-15), and plan 6A the pages of Settings (R1), whose
// behaviour is settings_routes_test.dart's.
import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TitleCollection;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/router/app_router.dart';
import 'package:skystream/app/router/library_links.dart'
    show kLibraryOverTitlePath;
import 'package:skystream/app/router/routes.dart';
import 'package:skystream/app/router/settings_location.dart'
    show kSettingsOverTitlePath;
import 'package:skystream/app/settings/settings_tree_provider.dart';
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/app/shell/tab_memory.dart' show TabPage;
import 'package:skystream/common/browse/grid_sources.dart'
    show gridSourceProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/settings/settings.dart' show SettingsTree;
import 'package:skystream/features/library/application/library_collections.dart'
    show collectionTitlesProvider, libraryCollectionsProvider;
import 'package:skystream/features/developer/developer.dart';
import 'package:skystream/features/search/search.dart';
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/features/title/title.dart' show TitleScreen;

import '../../support/grid_fakes.dart';
import '../../support/player_probe.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_fakes.dart';
import '../../support/settings_stops.dart';

void main() {
  test('every route sits at its path, branches in AppDestination order', () {
    expect(kTitlePath, '/title');
    final shell = $appRoutes.whereType<StatefulShellRoute>().single;
    expect(
      [for (final b in shell.branches) (b.routes.single as GoRoute).path],
      [for (final d in AppDestination.values) d.path],
    );
    // Settings holds the pages of its tree, one path a level (plan 6A, R1). A
    // new page needs no route.
    List<String> paths(GoRoute route) => [
      for (final child in route.routes) (child as GoRoute).path,
    ];
    final settings = shell.branches[4].routes.single as GoRoute;
    expect(paths(settings), [kSettingsSectionPath]);
    final section = settings.routes.single as GoRoute;
    expect(paths(section), [kSettingsPagePath]);
    final page = section.routes.single as GoRoute;
    expect(paths(page), [kSettingsSubPath]);
    expect(paths(page.routes.single as GoRoute), isEmpty);
    expect(
      [
        const SettingsSectionRoute(section: 'app').location,
        const SettingsPageRoute(section: 'app', page: 'developer').location,
        const SettingsSubRoute(
          section: 'app',
          page: 'developer',
          sub: 'logs',
        ).location,
      ],
      [
        '/settings/app',
        '/settings/app/developer',
        '/settings/app/developer/logs',
      ],
    );
    // The root routes beside the shell: the player, a title (plan 2J), and a page
    // of Settings, Library and a collection of it over one.
    expect(
      $appRoutes.whereType<GoRoute>().map((r) => r.path),
      unorderedEquals([
        kPlayerPath,
        kTitlePath,
        kSettingsOverTitlePath,
        kLibraryOverTitlePath,
        '$kLibraryOverTitlePath/collection/:id',
      ]),
    );
    expect(const TitleRoute().location, kTitlePath);
    expect(const SettingsOverTitleRoute().location, kSettingsOverTitlePath);
    expect(const LibraryOverTitleRoute().location, kLibraryOverTitlePath);
    expect(
      const CollectionOverTitleRoute(id: 'a b').location,
      '$kLibraryOverTitlePath/collection/a%20b',
    );
    expect(
      PlayerRoute(
        $extra: PlayerLaunch(
          item: MultimediaItem(title: 't', url: 'u', posterUrl: ''),
          videoUrl: 'u',
        ),
      ).location,
      kPlayerPath,
    );
  });

  // Plan 3B (Ruling 3B-3): a grid page is pushed inside its tab, so each tab
  // that has one holds a route for it under its root. go_router_builder writes
  // one mixin per route class, so each tab has a class of its own.
  test('Home, Search and Explore each have one grid route at <tab>/grid, and '
      'Library and Settings none', () {
    expect(kGridPath, 'grid');
    final shell = $appRoutes.whereType<StatefulShellRoute>().single;
    GoRoute root(AppDestination tab) =>
        shell.branches[tab.branchIndex].routes.single as GoRoute;
    expect(
      {
        for (final tab in AppDestination.values)
          tab: [for (final child in root(tab).routes) (child as GoRoute).path],
      },
      {
        AppDestination.home: [kGridPath],
        AppDestination.search: [kGridPath],
        AppDestination.explore: [kGridPath, kExploreSearchPath],
        AppDestination.library: ['$kCollectionsPath/:id'],
        AppDestination.settings: [kSettingsSectionPath],
      },
    );
    // A grid page, and Explore's search, push nothing of their own under them.
    for (final tab in [
      AppDestination.home,
      AppDestination.search,
      AppDestination.explore,
    ]) {
      for (final child in root(tab).routes) {
        expect((child as GoRoute).routes, isEmpty, reason: tab.name);
      }
    }
  });

  test('HomeGridRoute is at /home/grid, and so for Search and Explore', () {
    const routes = <GridRoute>[
      HomeGridRoute(),
      SearchGridRoute(),
      ExploreGridRoute(),
    ];
    expect(
      [for (final route in routes) route.location],
      ['/home/grid', '/search/grid', '/explore/grid'],
    );
  });

  // Plan 3B (Ruling 3B-15): a page pushed on a tab puts zero insets over the
  // shell's, so only a tab's root is a root TabPage. Every route under the
  // shell is visited, read from the table, so a route added later is too: a
  // grid by openGrid, its one way in, and every other page by `go`. A page of
  // Settings is one of a tree given here, three deep.
  testWidgets(
    'the five tab roots build root TabPages, and every other page a pushed one',
    (tester) async {
      final source = FakeGridSource();
      final app = await pumpRouterApp(
        tester,
        overrides: [
          gridSourceProvider.overrideWith((ref, target) => source),
          // One whose id is what stands in the route's path.
          libraryCollectionsProvider.overrideWith(
            (ref) => Stream.value([
              TitleCollection(
                id: ':id',
                name: 'Weekend',
                count: 0,
                first: const [],
              ),
            ]),
          ),
          collectionTitlesProvider.overrideWith(
            (ref, id) => Stream.value(const []),
          ),
          settingsTreeProvider.overrideWithValue(
            SettingsTree([
              [
                fakeSection('one', [
                  fakePageRow(
                    'one',
                    fakePage('two', [
                      fakePageRow('one', fakePage('three', fakeRows('one', 1))),
                    ]),
                  ),
                ]),
              ],
            ]),
          ),
        ],
      );
      Iterable<String> paths(RouteBase route, String parent) sync* {
        final path = switch ((route as GoRoute).path) {
          kSettingsSectionPath => 'one',
          kSettingsPagePath => 'two',
          kSettingsSubPath => 'three',
          final path => path,
        };
        final full = path.startsWith('/') ? path : '$parent/$path';
        yield full;
        for (final child in route.routes) {
          yield* paths(child, full);
        }
      }

      final shell = $appRoutes.whereType<StatefulShellRoute>().single;
      final all = [
        for (final branch in shell.branches)
          for (final route in branch.routes) ...paths(route, ''),
      ];
      final roots = {for (final tab in AppDestination.values) tab.path};
      expect(all, containsAll(roots));
      expect(all, hasLength(greaterThan(roots.length)));
      for (final path in all) {
        if (path.endsWith('/$kGridPath')) {
          app.router.go(AppDestination.fromPath(path).path);
          await tester.pumpAndSettle();
          unawaited(
            app.container
                .read(appNavigatorProvider)
                .openGrid(const ProviderSectionGrid('home-providers', 'top')),
          );
        } else {
          app.router.go(path);
        }
        await tester.pumpAndSettle();
        expect(app.location, path);
        // The page on show; the pages under it are offstage.
        final page = tester.widget<TabPage>(find.byType(TabPage));
        expect(page.root, roots.contains(path), reason: path);
      }
    },
  );

  testWidgets('the app starts on the Default Home Screen tab', (tester) async {
    final app = await pumpRouterApp(tester, defaultHome: AppDestination.search);
    expect(app.location, '/search');
    expect(find.byType(SearchScreen), findsOneWidget);
  });

  testWidgets('a platform deep link wins over the default tab', (tester) async {
    tester.platformDispatcher.defaultRouteNameTestValue =
        'skystreamapp://open/settings/dev-play';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final app = await pumpRouterApp(tester);
    // An old address, which leads to the page's place now (plan 6A, R2).
    expect(app.location, '/settings/app/developer');
    expect(find.byType(DevDisplayReadout), findsOneWidget);
  });

  testWidgets(
    'an unknown path or a player without data lands on the default tab, and '
    'an unknown page of Settings on its list',
    (tester) async {
      final app = await pumpRouterApp(
        tester,
        defaultHome: AppDestination.library,
      );
      for (final (where, to) in [
        ('/nowhere', '/library'),
        ('/player', '/library'),
        // Plan 6A, R2: Settings has the nearest page to it.
        ('/settings/nope', '/settings'),
      ]) {
        app.router.go(where);
        await tester.pumpAndSettle();
        expect(app.location, to, reason: where);
      }
    },
  );

  testWidgets('a process restore brings back a pushed page and its Back', (
    tester,
  ) async {
    final app = await pumpRouterApp(
      tester,
    ); // starts on Home: only restoration can bring the page back
    app.router.go(settingsPage);
    await tester.pumpAndSettle();
    await tester.restartAndRestore(); // a new ProviderContainer and a new router, from the saved state
    expect(find.byType(SettingsPlacePage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final router = ProviderScope.containerOf(
      tester.element(find.byType(AppShell)),
    ).read(appRouterProvider);
    expect(router.state.matchedLocation, '/settings');
  });

  testWidgets(
    'a restored player route returns to the page under it, without building the player',
    (tester) async {
      final app = await pumpRouterApp(tester);
      app.router.go(settingsPage);
      await tester.pumpAndSettle();
      unawaited(
        app.router.push(
          kPlayerPath,
          extra: PlayerLaunch(
            item: MultimediaItem(
              title: 'Clip',
              url: 'u',
              posterUrl: '',
              provider: 'X',
            ),
            videoUrl: 'v',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PlayerProbe), findsOneWidget);
      await tester.restartAndRestore();
      await tester.pumpAndSettle();
      expect(find.byType(PlayerProbe), findsNothing);
      expect(find.byType(SettingsPlacePage), findsOneWidget);
    },
  );

  testWidgets('TV: every page but the player is a MaterialPage, so the incoming page fades '
      'in over 200 ms', (tester) async {
    // 1E Ruling 34
    final app = await pumpRouterApp(tester, preset: FormFactorPreset.tv);
    expect(
      ModalRoute.of(tester.element(find.byType(AppShell))),
      isA<MaterialRouteTransitionMixin<void>>(),
    );
    unawaited(
      app.container
          .read(appNavigatorProvider)
          .openTitle(const StremioTitle('movie', 'tt1')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final fade = tester.widget<FadeTransition>(
      find
          .ancestor(
            of: find.byType(TitleScreen),
            matching: find.byType(FadeTransition),
          )
          .first,
    );
    expect(
      fade.opacity.value,
      inExclusiveRange(0.0, 1.0),
      reason: 'half-way through the fade',
    );
    await tester.pumpAndSettle();
    expect(
      ModalRoute.of(tester.element(find.byType(TitleScreen))),
      isA<MaterialRouteTransitionMixin<void>>(),
    );
  });

  // The owner, 27 December 2026: from a title's page into its film everything stays
  // where it is.
  group('the player', () {
    /// The title's page with the player on its way over it, half a fade in.
    Future<RouterHarness> opening(
      WidgetTester tester, {
      bool reduceMotion = false,
    }) async {
      final app = await pumpRouterApp(tester, reduceMotion: reduceMotion);
      unawaited(
        app.container
            .read(appNavigatorProvider)
            .openTitle(const StremioTitle('movie', 'tt1')),
      );
      await tester.pumpAndSettle();
      unawaited(
        app.router.push(
          kPlayerPath,
          extra: PlayerLaunch(
            item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
            videoUrl: 'v',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      return app;
    }

    double shown(WidgetTester tester) => tester
        .widgetList<FadeTransition>(
          find.ancestor(
            of: find.byType(PlayerProbe),
            matching: find.byType(FadeTransition),
          ),
        )
        .fold(1, (all, fade) => all * fade.opacity.value);

    testWidgets('fades in and out within 200 ms, and neither it nor the page '
        'under it moves', (tester) async {
      final app = await opening(tester);
      void expectStill() {
        for (final page in [PlayerProbe, TitleScreen]) {
          expect(
            tester.getTopLeft(find.byType(page, skipOffstage: false)),
            Offset.zero,
            reason: '$page',
          );
        }
      }

      expect(shown(tester), inExclusiveRange(0, 1));
      expectStill();
      await tester.pump(const Duration(milliseconds: 101));
      expect(shown(tester), 1);
      expect(find.byType(TitleScreen), findsNothing, reason: 'it is covered');

      app.router.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(shown(tester), inExclusiveRange(0, 1));
      expectStill();
      await tester.pump(const Duration(milliseconds: 101));
      await tester.pump();
      expect(find.byType(PlayerProbe), findsNothing);
    }, variant: TargetPlatformVariant.all(excluding: {TargetPlatform.fuchsia}));

    testWidgets('is there at once with less motion, and gone at once', (
      tester,
    ) async {
      final app = await opening(tester, reduceMotion: true);
      expect(shown(tester), 1);
      expect(find.byType(TitleScreen), findsNothing);
      app.router.pop();
      await tester.pump();
      await tester.pump();
      expect(find.byType(PlayerProbe), findsNothing);
    });

    testWidgets("keeps go_router's name, key and restoration id", (
      tester,
    ) async {
      await opening(tester);
      await tester.pumpAndSettle();
      final player = tester.element(find.byType(PlayerProbe));
      final page = ModalRoute.of(player)!.settings as Page<void>;
      final state = GoRouterState.of(player);
      expect(page.key, state.pageKey);
      expect(page.name, kPlayerPath);
      expect(page.arguments, isEmpty);
      expect(page.restorationId, state.pageKey.value);
    });
  });

  testWidgets('iOS: a pushed page has the native swipe-back', (tester) async {
    // spec §6: "swipe-back keeps working"
    final app = await pumpRouterApp(tester);
    app.router.go(settingsPage);
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(4, 300), const Offset(300, 0));
    await tester.pumpAndSettle();
    expect(app.location, '/settings');
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
