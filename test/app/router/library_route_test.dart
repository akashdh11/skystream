// Plan 5A, task 5A-5 (5A-R20): the ways into a tab of Library from outside it,
// AppNavigator.openLibrary and the link /library?tab=<tab>, over the real
// router (pumpRouterApp) and Library's own screen, which has nothing in it. Over a
// title page openLibrary is library_over_title_test.dart's.
import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show JSONMethodCodec, MethodCall;
import 'package:flutter/widgets.dart' show ModalRoute;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfTabs;
import 'package:sky_core/sky_core.dart'
    show AppDestination, LibraryTab, StremioTitle;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/library/library.dart';

import '../../support/library_page.dart' show tapLibraryTab;
import '../../support/pump_router_app.dart';

/// Sends [uri] to the app as the platform does, and draws frames until Library
/// is there, five at most.
Future<void> _link(WidgetTester tester, String uri) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': uri, 'state': null}),
    ),
    (_) {},
  );
  for (var i = 0; i < 5; i++) {
    await tester.pump();
    if (find.byType(LibraryScreen).evaluate().isNotEmpty) return;
  }
}

/// The name of the tab Library shows as selected.
String _selected(WidgetTester tester) =>
    tester.widget<NfTabs>(find.byType(NfTabs)).selected;

void main() {
  for (final preset in [FormFactorPreset.phonePortrait, FormFactorPreset.tv]) {
    testWidgets('${preset.name}: openLibrary goes to Library on the tab it '
        'names, from another tab and from Library', (tester) async {
      final app = await pumpRouterApp(tester, preset: preset);
      final navigator = app.container.read(appNavigatorProvider);
      expect(app.location, '/home');

      navigator.openLibrary(LibraryTab.bookmarks);
      await tester.pumpAndSettle();
      expect((app.location, _selected(tester)), ('/library', 'bookmarks'));

      navigator.openLibrary(LibraryTab.history);
      await tester.pumpAndSettle();
      expect((app.location, _selected(tester)), ('/library', 'history'));

      navigator.goTab(AppDestination.settings);
      await tester.pumpAndSettle();
      navigator.openLibrary(LibraryTab.downloads);
      await tester.pumpAndSettle();
      expect((app.location, _selected(tester)), ('/library', 'downloads'));
    });
  }

  testWidgets('what the person picks after openLibrary stays theirs', (
    tester,
  ) async {
    final app = await pumpRouterApp(tester);
    final navigator = app.container.read(appNavigatorProvider)
      ..openLibrary(LibraryTab.bookmarks);
    await tester.pumpAndSettle();
    await tapLibraryTab(tester, LibraryTab.history);
    navigator.goTab(AppDestination.home);
    await tester.pumpAndSettle();
    navigator.goTab(AppDestination.library);
    await tester.pumpAndSettle();
    expect(_selected(tester), 'history');
  });

  testWidgets('a link that starts the app opens Library on its tab, once: not '
      'again when the person comes back to it, nor when the app is brought '
      'back after a restart', (tester) async {
    final app = await pumpRouterApp(
      tester,
      location: 'skystreamapp://open/library?tab=bookmarks',
    );
    expect((app.location, _selected(tester)), ('/library', 'bookmarks'));
    expect(
      ModalRoute.of(tester.element(find.byType(LibraryScreen)))!
          .settings
          .arguments,
      <String, String>{},
      reason: 'the tab is no argument of the page',
    );

    await tapLibraryTab(tester, LibraryTab.history);
    final navigator = app.container.read(appNavigatorProvider)
      ..goTab(AppDestination.settings);
    await tester.pumpAndSettle();
    navigator.goTab(AppDestination.library);
    await tester.pumpAndSettle();
    expect(_selected(tester), 'history');

    await tester.restartAndRestore();
    await tester.pumpAndSettle();
    expect(app.location, '/library');
    expect(_selected(tester), 'downloads', reason: 'a run of its own');
  });

  testWidgets('a link to a running app shows its tab from the first frame, '
      'each time it is opened, and over a title page too', (tester) async {
    final app = await pumpRouterApp(tester);
    const link = 'skystreamapp://open/library?tab=bookmarks';
    await _link(tester, link);
    expect(_selected(tester), 'bookmarks');
    await tester.pumpAndSettle();
    expect((app.location, _selected(tester)), ('/library', 'bookmarks'));

    await tapLibraryTab(tester, LibraryTab.history);
    await _link(tester, link);
    await tester.pumpAndSettle();
    expect(_selected(tester), 'bookmarks');

    unawaited(
      app.container
          .read(appNavigatorProvider)
          .openTitle(const StremioTitle('movie', 'tt1')),
    );
    await tester.pumpAndSettle();
    await _link(tester, 'skystreamapp://open/library?tab=history');
    await tester.pumpAndSettle();
    expect((app.location, _selected(tester)), ('/library', 'history'));

    await tester.restartAndRestore();
    await tester.pumpAndSettle();
    expect((app.location, _selected(tester)), ('/library', 'downloads'));
  });

  testWidgets('a link whose tab is none of the three opens Library as it was '
      'left', (tester) async {
    final app = await pumpRouterApp(tester);
    app.container.read(appNavigatorProvider).openLibrary(LibraryTab.history);
    await tester.pumpAndSettle();
    for (final query in ['tab=nothing', 'tab=', 'tab', 'tab=Bookmarks', '']) {
      app.router.go('/home');
      await tester.pumpAndSettle();
      await _link(tester, 'skystreamapp://open/library?$query');
      await tester.pumpAndSettle();
      expect(
        (app.location, _selected(tester)),
        ('/library', 'history'),
        reason: query,
      );
    }
  });
}
