// `routeTakesBack`, the QoE suites' gate on another Back (plan 2A; the final
// review's note): true while the page's route is on its navigator, a dialog
// over it included, and false from the moment it pops, through its exit
// animation. A Back sent then would reach the page under it, which at the
// shell's root leaves the app.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../integration_test/cloudstream/support.dart' show routeTakesBack;

void main() {
  Future<GoRouter> pumpRouter(WidgetTester tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('home')),
        // A MaterialPage, as the app's routes build (1E Ruling 34), so the page
        // leaves with an exit animation to test, whatever page go_router would
        // make of a plain builder route.
        GoRoute(
          path: '/page',
          pageBuilder: (_, state) =>
              MaterialPage<void>(key: state.pageKey, child: const _Page()),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    return router;
  }

  final page = find.byType(_Page, skipOffstage: false);

  testWidgets('a pushed page takes Back until its pop, and not while it '
      'animates out', (tester) async {
    final router = await pumpRouter(tester);
    expect(routeTakesBack(page), isFalse, reason: 'nothing is found');

    unawaited(router.push<void>('/page'));
    await tester.pumpAndSettle();
    expect(routeTakesBack(page), isTrue);

    router.pop();
    // go_router's page-based pop has run: the route is popping before a frame.
    expect(routeTakesBack(page), isFalse);
    await tester.pump(const Duration(milliseconds: 50));
    expect(page, findsOneWidget, reason: 'the page is still animating out');
    expect(routeTakesBack(page), isFalse);
    await tester.pumpAndSettle();
    expect(page, findsNothing);
    expect(routeTakesBack(page), isFalse);
  });

  testWidgets('a dialog over the page leaves it taking Back', (tester) async {
    final router = await pumpRouter(tester);
    unawaited(router.push<void>('/page'));
    await tester.pumpAndSettle();

    unawaited(
      Navigator.of(tester.element(page)).push<void>(
        DialogRoute<void>(
          context: tester.element(page),
          builder: (_) => const Text('dialog'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('dialog'), findsOneWidget);
    expect(
      ModalRoute.of(tester.element(page))!.isCurrent,
      isFalse,
      reason: 'the dialog is on top',
    );
    expect(routeTakesBack(page), isTrue);
  });

  testWidgets('a widget on no route takes Back while it is there', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(textDirection: TextDirection.ltr, child: _Page()),
    );
    expect(routeTakesBack(page), isTrue);
  });
}

class _Page extends StatelessWidget {
  const _Page();

  @override
  Widget build(BuildContext context) => const Text('page');
}
