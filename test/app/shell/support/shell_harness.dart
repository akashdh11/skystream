// What the tests of the shell's container and of its page memory share: a router
// over the real CurrentTabContainer, and switching its tabs.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:skystream/app/shell/current_tab_container.dart';

/// A router over the real container, starting at [initialLocation]: the tabs
/// [branches], and [over], routes on the root navigator, which [rootKey] names.
GoRouter shellRouter(
  List<StatefulShellBranch> branches, {
  String initialLocation = '/a',
  GlobalKey<NavigatorState>? rootKey,
  List<RouteBase> over = const [],
}) => GoRouter(
  navigatorKey: rootKey,
  initialLocation: initialLocation,
  routes: [
    StatefulShellRoute(
      navigatorContainerBuilder: (c, shell, children) =>
          CurrentTabContainer(navigationShell: shell, children: children),
      builder: (c, s, shell) => shell,
      branches: branches,
    ),
    ...over,
  ],
);

/// A tab whose root route is [path], showing what [page] makes of its state.
StatefulShellBranch shellTab(
  String path,
  Widget Function(GoRouterState state) page, {
  List<RouteBase> routes = const [],
}) => StatefulShellBranch(
  routes: [GoRoute(path: path, builder: (c, s) => page(s), routes: routes)],
);

/// The state of the shell that is on show.
StatefulNavigationShellState shellState(WidgetTester tester) =>
    tester.state(find.byType(StatefulNavigationShell));

/// Switches to the tab at [index], as the shell's chrome does, and settles.
Future<void> goBranch(WidgetTester tester, int index) async {
  shellState(tester).goBranch(index);
  await tester.pumpAndSettle();
}
