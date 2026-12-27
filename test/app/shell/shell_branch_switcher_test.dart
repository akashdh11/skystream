// Task 1E-7: the switcher before any shell is attached, and long after one was.
// With the shell attached, a choice of tab is a tap on it, which
// go_router_app_navigator_test.dart pins through the real shell.
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/widgets.dart' show Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' show GoRoute, GoRouter;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:skystream/app/shell/shell_branch_switcher.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';

import '../../support/pump_router_app.dart';
import '../../support/settings_stops.dart';

void main() {
  testWidgets('with no shell attached, goTab goes to the tab\'s own location', (
    tester,
  ) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (context, state) => const Text('start')),
        GoRoute(
          path: AppDestination.library.path,
          builder: (context, state) => const Text('library'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    expect(find.text('start'), findsOneWidget);
    ShellBranchSwitcher().goTab(AppDestination.library, router);
    await tester.pumpAndSettle();
    expect(router.state.matchedLocation, '/library');
    expect(find.text('library'), findsOneWidget);
  });

  testWidgets('the switcher the shell attached to is the one the app '
      'navigator reaches, however long after the shell was built', (
    tester,
  ) async {
    final app = await pumpRouterApp(tester, location: settingsPage);
    app.router.go(AppDestination.home.path);
    await tester.pumpAndSettle();
    expect(app.location, '/home');
    // Read for the first time only now, long after the shell built: the
    // switcher it attached to has to be alive still, or the choice of Settings
    // would find no shell and open the tab at its first page.
    app.container.read(appNavigatorProvider).goTab(AppDestination.settings);
    await tester.pumpAndSettle();
    expect(app.location, settingsPage);
  });
}
