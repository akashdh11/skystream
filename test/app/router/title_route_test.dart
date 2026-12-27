// Plan 2J (Rulings 2J-2 and 2J-3): the title route, `/title?…`, a root route
// beside the shell. `openTitle` pushes it over the shell with its marker. A
// link or a stray `go` never replaces the shell: it lands on the Default Home
// Screen tab, and the title is pushed over that tab after the frame. A restore
// brings a pushed title back from its location. Each of these leaves exactly
// one title page over the tab (Ruling 2J-23, M19).
//
// The default tab here is Search, so a link from another tab shows the switch.
// A link is sent as the embedding sends it, a `pushRouteInformation` on
// `flutter/navigation`, as deep_link_test.dart does.
//
// Every case runs over pumpRouterApp's defaults, under which a title waits
// for its extension and loads nothing (Ruling 2J-23, I1), but the last, whose
// plugin registers after its link has come (Task 2J-8, Review Focus 3).
import 'dart:async' show StreamController, unawaited;

import 'package:flutter/foundation.dart' show FlutterErrorDetails;
import 'package:flutter/services.dart' show JSONMethodCodec, MethodCall;
import 'package:flutter/widgets.dart' show ModalRoute, Page, Text;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart'
    show GoRoute, GoRouter, GoRouterState, StatefulNavigationShell;
import 'package:nightfall/nightfall.dart' show DeviceClass, FocusStop, NfTheme;
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart' show pumpNfRouter;
import 'package:skystream/app/router/route_extra_codec.dart' show TitlePushed;
import 'package:skystream/app/router/routes.dart' show kTitlePath;
import 'package:skystream/app/router/title_links.dart'
    show titleLocation, titleTargetOf;
import 'package:skystream/app/router/title_route_host.dart';
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/common/extensions/searchable_providers.dart';
import 'package:skystream/common/extensions/title_service.dart'
    show ResolutionReady, titleServiceProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/default_home_provider.dart';
import 'package:skystream/features/settings/settings.dart'
    show SettingsPlacePage;
import 'package:skystream/features/title/title.dart' show TitleScreen;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../features/title/support/title_fakes.dart';
import '../../support/link_reports.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_stops.dart';

/// A Stremio title, as a link names one.
const _stremio = StremioTitle('movie', 'tt1');

/// A provider title with every optional, whose address holds a key.
const _provider = ProviderTitle(
  ExtensionId(ExtensionSystem.skystream, 'com.example.plugin'),
  'https://h.test/k3y/title/1',
  provider: 'sub',
  name: 'Arrival',
);

/// The link that names [_stremio].
const _link = 'skystreamapp://open/title?kind=stremio&type=movie&id=tt1';

/// The title page's Back button, by its stop.
final Finder _back = find.byWidgetPredicate(
  (widget) => widget is FocusStop && widget.id == 'title-back',
);

/// Sends [uri] to the app as the platform does. The router parses it at once,
/// and draws nothing until a frame is pumped.
Future<void> _deliver(WidgetTester tester, String uri) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMethodCodec().encodeMethodCall(
        MethodCall('pushRouteInformation', {'location': uri, 'state': null}),
      ),
      (_) {},
    );

/// Sends [uri] to the app as the platform does, and settles.
Future<void> _send(WidgetTester tester, String uri) async {
  await _deliver(tester, uri);
  await tester.pumpAndSettle();
}

/// Pumps the app on its real router with Search as the default tab, started
/// at [location] as a link would start it.
Future<RouterHarness> _pump(WidgetTester tester, {String? location}) =>
    pumpRouterApp(
      tester,
      defaultHome: AppDestination.search,
      location: location,
    );

/// Opens [target] through the app's navigator and settles.
Future<void> _open(
  WidgetTester tester,
  RouterHarness app,
  TitleTarget target,
) async {
  unawaited(app.container.read(appNavigatorProvider).openTitle(target));
  await tester.pumpAndSettle();
}

/// The tab the shell shows, under whatever is over it.
AppDestination _shellTab(WidgetTester tester) => AppDestination.fromBranchIndex(
  tester
      .widget<StatefulNavigationShell>(
        find.byType(StatefulNavigationShell, skipOffstage: false),
      )
      .currentIndex,
);

/// Checks that one title page is up, for [target], over the shell, which shows
/// the tab of [under], and that one Back shows [under].
///
/// The pages are counted offstage too: a second title page under the top one
/// would count, and so would stay after the Back (Ruling 2J-23, M19).
Future<void> _expectOneTitleOver(
  WidgetTester tester,
  RouterHarness app, {
  required TitleTarget target,
  required String under,
}) async {
  expect(app.location, kTitlePath);
  expect(find.byType(TitleScreen, skipOffstage: false), findsOneWidget);
  expect(tester.widget<TitleScreen>(find.byType(TitleScreen)).target, target);
  expect(
    find.byType(AppShell, skipOffstage: false),
    findsOneWidget,
    reason: 'the shell stays under the title',
  );
  expect(_shellTab(tester), AppDestination.fromPath(under));
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
  expect(app.location, under);
  expect(find.byType(TitleScreen, skipOffstage: false), findsNothing);
}

/// Checks that the title page on top was pushed with the push's marker, which
/// does not ask it to play: the redirect's push for a link never sets the
/// flag, which Phase 4's page reads (Ruling 3B-6; Ruling 3B-49, as Ruling
/// 3B-67 rules it).
void _expectPushedNotPlaying(RouterHarness app) {
  final extra = app.router.state.extra;
  expect(extra, isA<TitlePushed>());
  expect((extra! as TitlePushed).autoPlay, isFalse);
}

/// Checks that the app is on the default tab alone, with no title page and no
/// host ever built for one, and that none of [reports] is the app's.
void _expectTabAlone(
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
    reason: 'the app reported an error',
  );
  expect(tester.takeException(), isNull);
  expect(app.location, '/search');
  expect(find.byType(TitleRouteHost, skipOffstage: false), findsNothing);
  expect(find.byType(TitleScreen, skipOffstage: false), findsNothing);
}

void main() {
  testWidgets('openTitle pushes the title over the shell, and Back returns to '
      'the page that opened it', (tester) async {
    for (final from in ['/search', settingsPage]) {
      final app = await _pump(tester, location: from);
      final shellPage = ModalRoute.of(tester.element(find.byType(AppShell)));
      await _open(tester, app, _provider);
      expect(app.location, kTitlePath, reason: from);
      expect(
        tester.widget<TitleScreen>(find.byType(TitleScreen)).target,
        _provider,
      );
      // The harness's title waits for its extension, and loads nothing.
      expect(find.text('Waiting for its extension to load'), findsOneWidget);
      expect(_shellTab(tester), AppDestination.fromPath(from));
      // The system's Back from the tab, the page's own Back from the page.
      if (from == '/search') {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(_back);
      }
      await tester.pumpAndSettle();
      expect(app.location, from);
      expect(find.byType(TitleScreen, skipOffstage: false), findsNothing);
      if (from != '/search') {
        expect(find.byType(SettingsPlacePage), findsOneWidget);
      }
      expect(
        ModalRoute.of(tester.element(find.byType(AppShell))),
        same(shellPage),
        reason: 'the shell was never replaced',
      );
    }
  });

  testWidgets("openTitle's future completes when the page is popped", (
    tester,
  ) async {
    final app = await _pump(tester);
    var done = false;
    unawaited(
      app.container
          .read(appNavigatorProvider)
          .openTitle(_stremio)
          .then((_) => done = true),
    );
    await tester.pumpAndSettle();
    expect(app.location, kTitlePath);
    expect(done, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect(app.location, '/search');
  });

  testWidgets(
    'a warm link lands on the default tab with the title over it, its '
    "marker's autoPlay false, and Back leaves the tab",
    (tester) async {
      final app = await _pump(tester, location: '/settings');
      await _send(tester, _link);
      _expectPushedNotPlaying(app);
      await _expectOneTitleOver(
        tester,
        app,
        target: _stremio,
        under: '/search',
      );
    },
  );

  testWidgets('a cold link starts on the default tab with the title over it, '
      "its marker's autoPlay false", (tester) async {
    final app = await _pump(tester, location: _link);
    _expectPushedNotPlaying(app);
    await _expectOneTitleOver(tester, app, target: _stremio, under: '/search');
  });

  testWidgets('a stray go does the same', (tester) async {
    final app = await _pump(tester, location: '/settings');
    app.router.go(titleLocation(_provider));
    await tester.pumpAndSettle();
    _expectPushedNotPlaying(app);
    await _expectOneTitleOver(tester, app, target: _provider, under: '/search');
  });

  // Ruling 2J-27 (2): a refresh of the router, `refresh()` or a
  // `refreshListenable` tick, makes it parse its information again, and until
  // the frame ends that is still the link itself. So the redirect sees the
  // link twice, and its title, queued once, is pushed once.
  testWidgets('a link parsed again before its frame ends pushes its title '
      'once', (tester) async {
    final app = await _pump(tester, location: '/settings');
    await _deliver(tester, _link);
    expect(
      app.location,
      '/search',
      reason: 'the link is parsed, and its title waits for the frame',
    );
    app.router.refresh();
    await tester.pumpAndSettle();
    await _expectOneTitleOver(tester, app, target: _stremio, under: '/search');
  });

  // Ruling 2J-30: the queue holds a title only until it is pushed
  // (`buildAppRouter`), so the same link later in the session opens it again.
  testWidgets('the same link twice in one session, with a Back between, opens '
      'the title both times', (tester) async {
    final app = await _pump(tester, location: '/settings');
    await _send(tester, _link);
    await _expectOneTitleOver(tester, app, target: _stremio, under: '/search');
    await _send(tester, _link);
    await _expectOneTitleOver(tester, app, target: _stremio, under: '/search');
  });

  // Each query spoils one key of one that parses, so a reader that let the
  // key through would push a title. `%FF` is no UTF-8: the query does not
  // decode, and go_router and the framework report that outside the app.
  for (final (what, query) in [
    ('kind=nope', 'kind=nope&type=movie&id=tt1'),
    (
      'system=nuvio',
      'kind=provider&system=nuvio&plugin=com.example.plugin&address=a',
    ),
    ('x=%FF', 'kind=stremio&type=movie&id=tt1&x=%FF'),
  ]) {
    testWidgets('a link whose query does not parse lands on the tab alone: '
        '$what', (tester) async {
      final link = 'skystreamapp://open/title?$query';
      late RouterHarness app;
      final cold = await reportsDuring(() async {
        app = await _pump(tester, location: link);
      });
      _expectTabAlone(tester, app, cold);
      app = await _pump(tester, location: '/settings');
      final warm = await reportsDuring(() => _send(tester, link));
      _expectTabAlone(tester, app, warm);
    });
  }

  testWidgets('a process restore brings the title back from its location, '
      'with Back to the page under it', (tester) async {
    final app = await _pump(tester, location: settingsPage);
    await _open(tester, app, _provider);
    await tester.restartAndRestore(); // a new container and a new router
    await tester.pumpAndSettle();
    expect(
      GoRouterState.of(tester.element(find.byType(TitleScreen))).extra,
      isA<TitlePushed>(),
      reason: 'the marker comes back as the marker',
    );
    await _expectOneTitleOver(
      tester,
      app,
      target: _provider,
      under: settingsPage,
    );
    expect(find.byType(SettingsPlacePage), findsOneWidget);
  });

  testWidgets('a pushed title whose query does not parse leaves to the page '
      'under it', (tester) async {
    final app = await _pump(tester, location: settingsPage);
    for (final query in [
      'kind=nope&type=movie&id=tt1',
      'kind=provider&system=nuvio&plugin=com.example.plugin&address=a',
      // No UTF-8: the query does not decode, and the page's build must not
      // throw (1E Ruling 55).
      'kind=stremio&type=movie&id=tt1&x=%FF',
    ]) {
      unawaited(
        app.router.push<void>('$kTitlePath?$query', extra: const TitlePushed()),
      );
      await tester.pump();
      // A pushed page's first frame is built offstage: the app's
      // HeroController measures it there.
      expect(
        find.byType(TitleRouteHost, skipOffstage: false),
        findsOneWidget,
        reason: 'the marker lets it through to its host: $query',
      );
      await tester.pumpAndSettle();
      expect(app.location, settingsPage, reason: query);
      expect(find.byType(TitleRouteHost, skipOffstage: false), findsNothing);
      expect(find.byType(TitleScreen, skipOffstage: false), findsNothing);
      expect(find.byType(SettingsPlacePage), findsOneWidget);
    }
  });

  // Ruling 2J-26 (1): a host with no target leaves only once its page is on
  // top, since `pop` takes the router's top page. A title under another whose
  // query does not parse, which a restored stack can hold after the query
  // changed between versions, waits under the page over it, and goes once
  // Back has taken that page.
  testWidgets('a restored title under another, whose query does not parse, '
      'waits until it is on top, and never pops the page over it', (
    tester,
  ) async {
    final app = await _pump(tester, location: settingsPage);
    // Two pushes before a frame: the lower page is never on top, so it is
    // still there to be saved, as a page from another version would be.
    unawaited(
      app.router.push<void>(
        '$kTitlePath?kind=nope&type=movie&id=tt1',
        extra: const TitlePushed(),
      ),
    );
    unawaited(app.container.read(appNavigatorProvider).openTitle(_provider));
    await tester.pumpAndSettle();
    expect(find.byType(TitleRouteHost, skipOffstage: false), findsNWidgets(2));
    await tester.restartAndRestore(); // a new container and a new router
    await tester.pumpAndSettle();
    expect(app.location, kTitlePath);
    expect(
      find.byType(TitleRouteHost, skipOffstage: false),
      findsNWidgets(2),
      reason: 'the lower page waits, and the page over it stays',
    );
    expect(
      tester.widget<TitleScreen>(find.byType(TitleScreen)).target,
      _provider,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(app.location, settingsPage);
    expect(find.byType(TitleRouteHost, skipOffstage: false), findsNothing);
    expect(find.byType(SettingsPlacePage), findsOneWidget);
  });

  testWidgets('two titles opened in turn stack, each its own page', (
    tester,
  ) async {
    const second = StremioTitle('series', 'tt2', name: 'Severance');
    final app = await _pump(tester);
    await _open(tester, app, _stremio);
    final first = ModalRoute.of(tester.element(find.byType(TitleScreen)));
    await _open(tester, app, second);
    expect(find.byType(TitleScreen, skipOffstage: false), findsNWidgets(2));
    expect(tester.widget<TitleScreen>(find.byType(TitleScreen)).target, second);
    final top = ModalRoute.of(tester.element(find.byType(TitleScreen)));
    expect(top, isNot(same(first)));
    // A push keys each page anew, where a `go` would key both by the route's
    // path, as one page (1E Ruling 40).
    expect(
      (top!.settings as Page<Object?>).key,
      isNot((first!.settings as Page<Object?>).key),
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TitleScreen, skipOffstage: false), findsOneWidget);
    expect(
      ModalRoute.of(tester.element(find.byType(TitleScreen))),
      same(first),
      reason: 'the first page, as it was',
    );
    expect(
      tester.widget<TitleScreen>(find.byType(TitleScreen)).target,
      _stremio,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(app.location, '/search');
    expect(find.byType(TitleScreen, skipOffstage: false), findsNothing);
  });

  testWidgets(
    'a title opened to play has a page that plays, and one that comes '
    'back with the app does not',
    (tester) async {
      final app = await _pump(tester);
      unawaited(
        app.container
            .read(appNavigatorProvider)
            .openTitle(_stremio, autoPlay: true),
      );
      await tester.pumpAndSettle();
      TitleScreen screen() =>
          tester.widget<TitleScreen>(find.byType(TitleScreen));
      expect(screen().autoPlay, isTrue);
      await tester.restartAndRestore();
      await tester.pumpAndSettle();
      expect(screen().target, _stremio);
      expect(screen().autoPlay, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await _open(tester, app, _stremio);
      expect(screen().autoPlay, isFalse);
    },
  );

  // The host on a router of its own, for the way out that the app's router
  // never takes: no page under the title. A link or a `go` without the marker
  // is redirected before it gets this far.
  testWidgets('a host with no target and nothing under it goes to the Default '
      'Home Screen tab', (tester) async {
    final router = GoRouter(
      initialLocation: '$kTitlePath?kind=nope',
      routes: [
        GoRoute(path: '/library', builder: (_, _) => const Text('Library')),
        GoRoute(
          path: kTitlePath,
          builder: (_, state) => TitleRouteHost(target: titleTargetOf(state)),
        ),
      ],
    );
    addTearDown(router.dispose);
    // The root scope in fact, so its list is a variable, as
    // pump_router_app.dart's is (1E Ruling 35).
    final overrides = <Override>[
      defaultHomeDestinationProvider.overrideWithValue(AppDestination.library),
    ];
    await pumpNfRouter(
      tester,
      (_) => router,
      theme: NfTheme.build(device: DeviceClass.phone),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      above: (app) => ProviderScope(overrides: overrides, child: app),
    );
    await tester.pumpAndSettle();
    expect(router.state.matchedLocation, '/library');
    expect(find.text('Library'), findsOneWidget);
    expect(find.byType(TitleRouteHost, skipOffstage: false), findsNothing);
  });

  // Task 2J-8 (Review Focus 3): at launch, a link can come before the join
  // has registered its plugin. The page waits, and loads once it has.
  testWidgets('a link to a title whose plugin registers late shows waiting, '
      'then the title', (tester) async {
    final views = StreamController<SearchableProviders>.broadcast();
    // Not awaited: a close waits for its done event to reach the view's
    // subscription, made in the test's fake time, which nothing drives once
    // the body has ended, as when a check fails before the tree goes.
    addTearDown(() => unawaited(views.close()));
    final service = FakeTitleService();
    final late = skyEntry('com.late');
    final app = await pumpRouterApp(
      tester,
      defaultHome: AppDestination.search,
      location:
          'skystreamapp://open/title?kind=provider&system=skystream'
          '&plugin=com.late&address=https%3A%2F%2Fsite.test%2Flate&name=Late',
      overrides: [
        searchableProvidersProvider.overrideWith((ref) => views.stream),
        titleServiceProvider.overrideWithValue(service),
      ],
    );
    expect(app.location, kTitlePath);
    expect(
      tester.widget<TitleScreen>(find.byType(TitleScreen)).target,
      const ProviderTitle(
        ExtensionId(ExtensionSystem.skystream, 'com.late'),
        'https://site.test/late',
        name: 'Late',
      ),
    );

    // Installed and switched on, and not registered yet.
    views.add(viewOf([skyEntry('com.late', state: SearchableState.pending)]));
    await tester.pumpAndSettle();
    expect(find.text('Waiting for its extension to load'), findsOneWidget);
    expect(service.loads, isEmpty);

    // The join registers it: the page loads it, once.
    views.add(viewOf([late]));
    await tester.pumpAndSettle();
    expect(service.loads, hasLength(1));
    expect(service.loads.single.ready, ResolutionReady(provider: late));
    views.add(viewOf([late, skyEntry('com.other')]));
    await tester.pumpAndSettle();
    expect(service.loads, hasLength(1));

    service.loads.single.answer(
      loadedTitle(title: 'Late Arrival', entry: late, episodes: episodesOf(1)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Waiting for its extension to load'), findsNothing);
    expect(find.text('Late Arrival'), findsOneWidget);
    expect(find.text('Play'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
