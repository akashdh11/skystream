// Task 1E-14: a link sent to a running app, on every form factor. On Android the
// embedding sends the intent's URI to the framework as a `pushRouteInformation`
// message from `onNewIntent`, and so does iOS for a URL that arrives while the
// app runs. This test sends that message and reads where the real router lands.
//
// The registration of the scheme with the two systems is
// deep_link_config_test.dart's. A link that starts the app is
// app_router_test.dart's and routes_test.dart's, except the bare
// skystreamapp://open and a link that does not parse, which are the last tests
// here.
//
// The platform is not set per preset (1E Ruling 50): the router that receives
// the message is the same on every platform, and the OS registers the scheme
// only on Android and iOS, so the presets differ here only in the chrome around
// the page.
import 'package:flutter/foundation.dart' show FlutterErrorDetails;
import 'package:flutter/services.dart' show JSONMethodCodec, MethodCall;
import 'package:flutter/widgets.dart'
    show BuildContext, Key, ModalRoute, SizedBox, ValueKey, Widget;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart'
    show GoRoute, GoRouteData, GoRouter, GoRouterState;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, pumpNfRouter;
import 'package:skystream/app/router/routes.dart' show NfRoutePage;
import 'package:skystream/app/router/settings_location.dart'
    show settingsPlaceIn;
import 'package:skystream/features/library/library.dart' show LibraryScreen;
import 'package:skystream/features/search/search.dart' show SearchScreen;

import '../../support/link_reports.dart';
import '../../support/pump_router_app.dart';

/// Sends [uri] to the app as the platform does, and settles: the pages of the
/// route table animate (1E Ruling 34).
Future<void> _link(WidgetTester tester, String uri) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': uri, 'state': null}),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final preset in FormFactorPreset.values) {
    testWidgets(
      '${preset.name}: a link to a running app opens its location; a bad one lands on the default tab',
      (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: preset,
          defaultHome: AppDestination.search,
        );
        await _link(tester, 'skystreamapp://open/settings/dev-play');
        // Where the page is now (plan 6A, R2), over the list or beside it (R1).
        expect('${settingsPlaceIn(app.router.state.uri)}', 'app/developer');
        await _link(tester, 'skystreamapp://open/player');
        expect(app.location, '/search');
        // From another tab, so that "handled" differs from "ignored" (1E-14
        // review): a router that did nothing would stay on the default tab.
        app.router.go('/settings');
        await tester.pumpAndSettle();
        expect(app.location, '/settings');
        await _link(tester, 'skystreamapp://open/no/such/page');
        expect(app.location, '/search');
        app.router.go('/settings');
        await tester.pumpAndSettle();
        expect(app.location, '/settings');
        // the bare link, with no location
        await _link(tester, 'skystreamapp://open');
        expect(app.location, '/search');
      },
    );
  }

  // Beyond the ones above: the same bare link when it starts the app, which
  // MainActivity hands over as the initial route. It has no path, which no
  // other test of a start from a link has. go_router takes
  // `skystreamapp://open` and `skystreamapp://open/` for one string, so the
  // second is one with a query.
  testWidgets('the bare link that starts the app lands on the default tab, '
      'not on an error page', (tester) async {
    for (final link in ['skystreamapp://open', 'skystreamapp://open?x=1']) {
      final app = await pumpRouterApp(
        tester,
        defaultHome: AppDestination.search,
        location: link,
      );
      expect(app.location, '/search', reason: link);
      expect(find.byType(SearchScreen), findsOneWidget);
    }
  });

  // A link that does not parse never stops the app (1E Ruling 55). One can reach
  // it: an explicit intent carries any URI, and iOS may hand over whatever URL
  // opened the app. go_router's constructor reads the platform's initial route
  // with Uri.parse, which throws on these; MainActivity passes only its own
  // link, and this is the other side, which also covers iOS.
  testWidgets('a link that does not parse starts the app on the default tab, '
      'and nothing is thrown', (tester) async {
    for (final link in ['skystreamapp://open:abc/x', 'skystreamapp://[::1/x']) {
      final app = await pumpRouterApp(
        tester,
        defaultHome: AppDestination.search,
        location: link,
      );
      expect(tester.takeException(), isNull, reason: link);
      expect(app.location, '/search', reason: link);
      expect(find.byType(SearchScreen), findsOneWidget);
    }
  });

  testWidgets('a link that does not parse, sent to a running app, throws '
      'nothing and leaves it taking the next link', (tester) async {
    final app = await pumpRouterApp(tester, defaultHome: AppDestination.search);
    await _link(tester, 'skystreamapp://open/library');
    await _link(tester, 'skystreamapp://open:abc/x');
    expect(tester.takeException(), isNull);
    await _link(tester, 'skystreamapp://open/explore');
    expect(app.location, '/explore');
  });

  // A link that parses but whose query does not decode never stops the app
  // either (1E Ruling 55, backlog e25): a percent-escape that is not UTF-8,
  // `%FF`, or the overlong `%C0%AF`. Android's filter admits such a link, so a
  // web page can send one. Every route page reads the query for its arguments,
  // as go_router's own Material builder does, and Dart throws a FormatException
  // as it decodes these; the page then takes the path parameters alone. Cold
  // and warm, from the default tab, so that a link that was ignored would show.
  //
  // Two readers of the query that are not the app's report the same
  // FormatException through FlutterError.onError and carry on, so the test
  // reads the reports and not only `takeException`: go_router 18.1.3, whose
  // information provider compares the link's query with the router's after the
  // frame (`_valueHasChanged`), cold and warm; and, warm, the framework's own
  // binding observers that take no links, which inherit a
  // `didPushRouteInformation` that decodes the query. Neither stops the app.
  for (final query in ['x=%FF', 'x=%C0%AF']) {
    final link = 'skystreamapp://open/library?$query';
    testWidgets('a link whose query does not decode starts the app on its '
        'page, and the app throws nothing: ?$query', (tester) async {
      late final RouterHarness app;
      final reports = await reportsDuring(() async {
        app = await pumpRouterApp(
          tester,
          defaultHome: AppDestination.search,
          location: link,
        );
      });
      _expectLibraryWithNoArguments(tester, app, reports);
    });

    testWidgets('a link whose query does not decode, sent to a running app, '
        'opens its page, and the app throws nothing: ?$query', (tester) async {
      final app = await pumpRouterApp(
        tester,
        defaultHome: AppDestination.search,
      );
      final reports = await reportsDuring(() => _link(tester, link));
      _expectLibraryWithNoArguments(tester, app, reports);
      // And the app takes the next link.
      await _link(tester, 'skystreamapp://open/explore');
      expect(app.location, '/explore');
    });
  }

  // The table has no route with a path parameter yet, so a route of its kind
  // with one shows that such a page keeps them when the query does not decode,
  // and has the query's after them when it does.
  testWidgets('a page whose query does not decode keeps its path parameters', (
    tester,
  ) async {
    final router = GoRouter(
      initialLocation: '/item/7?x=%FF',
      routes: [
        GoRoute(
          path: '/item/:id',
          pageBuilder: (context, state) =>
              const _Item().buildPage(context, state),
        ),
      ],
    );
    addTearDown(router.dispose);
    final reports = await reportsDuring(
      () => pumpNfRouter(tester, (_) => router),
    );
    Object? arguments() =>
        ModalRoute.of(tester.element(find.byKey(_Item.key)))!
            .settings
            .arguments;
    expect(reports.where((report) => !outsideTheApp(report)), isEmpty);
    expect(arguments(), <String, String>{'id': '7'});
    router.go('/item/8?x=1');
    await tester.pumpAndSettle();
    expect(arguments(), <String, String>{'id': '8', 'x': '1'});
  });
}

/// A route data class made as the table's are: its page is [NfRoutePage]'s.
class _Item extends GoRouteData with NfRoutePage {
  const _Item();

  static const Key key = ValueKey<String>('item');

  @override
  Widget build(BuildContext context, GoRouterState state) =>
      const SizedBox(key: key);
}

/// What a link to the Library tab whose query does not decode leaves: the app
/// on that tab, no error of the app's among [reports] and nothing else thrown,
/// and the page's arguments the path parameters alone, of which `/library` has
/// none.
void _expectLibraryWithNoArguments(
  WidgetTester tester,
  RouterHarness app,
  List<FlutterErrorDetails> reports,
) {
  expect(
    [
      for (final report in reports)
        if (!outsideTheApp(report)) '${report.context}: ${report.exception}',
    ],
    isEmpty,
    reason: 'the app threw on the query',
  );
  expect(tester.takeException(), isNull);
  expect(app.location, '/library');
  final library = find.byType(LibraryScreen);
  expect(library, findsOneWidget);
  expect(
    ModalRoute.of(tester.element(library))!.settings.arguments,
    <String, String>{},
  );
}
