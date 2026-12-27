// Task 1E-1, a spike: pins the go_router 18.1.3 behaviour the navigation shell
// relies on, so that 1E-5 could choose its branch container.
//
// - The first test alone decides the container: one that mounts only the
//   current branch keeps every branch's stack, and a branch that is switched
//   back to is built again with all of its pages.
// - The router, the shell and the branches carry restoration ids (`router`,
//   `shell`, `branch-a` and `branch-b`) for the next two: a restart brings back
//   the current location and its pages, and the current tab only. The third
//   notices when go_router starts to restore the other tabs too, and says to
//   update 1E-1 and the plan's Global Constraints.
// - The last pins the order Back takes at a branch root: a `PopScope` of the
//   page before the shell's own.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

final created = <String>[];

class _Page extends StatefulWidget {
  const _Page(this.label);
  final String label;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  @override
  void initState() {
    super.initState();
    created.add(widget.label);
  }

  @override
  Widget build(BuildContext context) => Text(widget.label);
}

GoRouter _router() => GoRouter(
  initialLocation: '/a',
  restorationScopeId: 'router',
  routes: [
    StatefulShellRoute(
      restorationScopeId: 'shell',
      navigatorContainerBuilder: (context, shell, children) =>
          children[shell.currentIndex],
      builder: (context, state, shell) => shell,
      branches: [
        StatefulShellBranch(
          restorationScopeId: 'branch-a',
          routes: [
            GoRoute(
              path: '/a',
              builder: (_, _) => const _Page('a'),
              routes: [
                GoRoute(path: 'sub', builder: (_, _) => const _Page('a-sub')),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          restorationScopeId: 'branch-b',
          routes: [GoRoute(path: '/b', builder: (_, _) => const _Page('b'))],
        ),
      ],
    ),
  ],
);

Future<GoRouter> _pump(WidgetTester tester) async {
  final router = _router();
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(restorationScopeId: 'app', routerConfig: router),
  );
  return router;
}

StatefulNavigationShellState _shell(WidgetTester tester) =>
    tester.state(find.byType(StatefulNavigationShell));

class _App extends StatefulWidget {
  const _App();
  @override
  State<_App> createState() => _AppState();
}

class _AppState extends State<_App> {
  late final GoRouter router = _router();
  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      MaterialApp.router(restorationScopeId: 'app', routerConfig: router);
}

GoRouter _routerOf(WidgetTester t) =>
    t.state<_AppState>(find.byType(_App)).router;

void main() {
  setUp(created.clear);
  testWidgets(
    'switching away unmounts the branch; switching back rebuilds its whole stack',
    (tester) async {
      final router = await _pump(tester);
      unawaited(router.push('/a/sub'));
      await tester.pumpAndSettle();
      _shell(tester).goBranch(1);
      await tester.pumpAndSettle();
      expect(find.text('a', skipOffstage: false), findsNothing);
      expect(find.text('a-sub', skipOffstage: false), findsNothing);
      _shell(tester).goBranch(0);
      await tester.pumpAndSettle();
      expect(find.text('a-sub'), findsOneWidget);
      expect(
        created.where((c) => c == 'a-sub'),
        hasLength(2),
        reason: 'a new State: the branch was really unmounted',
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('a'), findsOneWidget);
    },
  );
  testWidgets('a restart brings back the current location and its pages', (
    tester,
  ) async {
    await tester.pumpWidget(const _App());
    _routerOf(tester).go('/a/sub');
    await tester.pumpAndSettle();
    await tester.restartAndRestore();
    expect(find.text('a-sub'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('a'), findsOneWidget);
  });
  testWidgets(
    'known limitation: a restart does not bring back another tab\'s pages',
    (tester) async {
      await tester.pumpWidget(const _App());
      _routerOf(tester).go('/a/sub');
      await tester.pumpAndSettle();
      _shell(tester).goBranch(1);
      await tester.pumpAndSettle();
      await tester.restartAndRestore();
      expect(find.text('b'), findsOneWidget);
      _shell(tester).goBranch(0);
      await tester.pumpAndSettle();
      expect(
        find.text('a'),
        findsOneWidget,
        reason:
            'go_router 18.1.3 brings back only the current tab. Its shell page is keyed by _ShellRoutePageKey '
            '(match.dart:177) and its branch state by each branch\'s navigator key (route.dart:1395); the current '
            'branch\'s state is taken at route.dart:1468, and a restore at :1624. If this fails, go_router now '
            'restores other tabs: update 1E-1 and the Global Constraints',
      );
    },
  );
  testWidgets(
    'a PopScope at a branch root takes Back before the shell\'s own PopScope',
    (tester) async {
      final calls = <String>[];
      final router = GoRouter(
        initialLocation: '/m',
        routes: [
          StatefulShellRoute(
            navigatorContainerBuilder: (c, s, children) =>
                children[s.currentIndex],
            builder: (c, s, shell) => PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) calls.add('shell');
              },
              child: shell,
            ),
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/m',
                    builder: (_, _) => PopScope(
                      canPop: false,
                      onPopInvokedWithResult: (didPop, _) {
                        if (!didPop) calls.add('mode');
                      },
                      child: const Text('m'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(
        calls,
        ['mode'],
        reason: 'a selection mode or a Settings pane at a tab root is left before any shell level',
      );
    },
  );
}
