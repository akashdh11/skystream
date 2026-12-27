// Library's screen over the app's own router (pumpRouterApp): another page in
// its place, and a tap on its tabs.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' show WidgetTester;
import 'package:go_router/go_router.dart';
import 'package:sky_core/sky_core.dart' show AppDestination, LibraryTab;
import 'package:sky_test/sky_test.dart' show findStop;
import 'package:skystream/app/router/app_router.dart'
    show appRouterProvider, buildAppRouter;
import 'package:skystream/app/router/routes.dart' show $appRoutes, NfRoutePage;
import 'package:skystream/app/shell/tab_memory.dart' show TabPage;

/// Taps [tab] on Library's tabs, brought into view first where they scroll.
Future<void> tapLibraryTab(WidgetTester tester, LibraryTab tab) async {
  final stop = findStop('library-tabs.${tab.name}');
  await tester.ensureVisible(stop);
  await tester.pumpAndSettle();
  await tester.tap(stop);
  await tester.pumpAndSettle();
}

/// Puts [page] in the place of Library's screen, for `pumpRouterApp`'s
/// `overrides`: a tab made up for a test, or Library's own screen over made-up
/// rows. The rest of the router is the app's.
Override libraryPage(Widget page) => appRouterProvider.overrideWith((ref) {
  final router = buildAppRouter(ref, routes: _routesWith(page));
  ref.onDispose(router.dispose);
  return router;
});

/// [libraryPage] with a [PageWithoutStop]. Every tab of the app has a focus
/// stop, and the shell's rules for one that has none, as while its page loads,
/// are still tested.
Override libraryWithoutStop() => libraryPage(const PageWithoutStop());

/// A tab's page with nothing on it, and so no focus stop.
class PageWithoutStop extends StatelessWidget {
  const PageWithoutStop({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

/// The app's routes, with [page] as the root of the Library tab.
List<RouteBase> _routesWith(Widget page) => [
  for (final route in $appRoutes)
    if (route is StatefulShellRoute)
      StatefulShellRoute(
        restorationScopeId: route.restorationScopeId,
        builder: route.builder,
        pageBuilder: route.pageBuilder,
        navigatorContainerBuilder: route.navigatorContainerBuilder,
        branches: [
          for (final (index, branch) in route.branches.indexed)
            if (index == AppDestination.library.branchIndex)
              StatefulShellBranch(
                restorationScopeId: branch.restorationScopeId,
                routes: [
                  GoRoute(
                    path: AppDestination.library.path,
                    pageBuilder: _MadeUpRoute(page).buildPage,
                  ),
                ],
              )
            else
              branch,
        ],
      )
    else
      route,
];

/// The route of a made-up tab, whose page is built as the app's own are.
class _MadeUpRoute extends GoRouteData with NfRoutePage {
  const _MadeUpRoute(this.page);

  final Widget page;

  @override
  Widget build(BuildContext context, GoRouterState state) => TabPage(
    pageKey: state.pageKey,
    root: true,
    tab: AppDestination.library,
    child: page,
  );
}
