// Whether a player is there, which the features read as playerUpProvider
// before they open one (4A-4's review, finding 2): true from the push until
// the player's page has gone from the tree, however it goes, since its engine
// lives as long. A pop and a `go` leave the page in the tree for its exit,
// and so does a host that has nothing to open and leaves again; and of two
// pages at once, one that goes leaves the other there. What the toasts and the
// Back keys read, playerOnTopProvider, is false as soon as the player leaves.
// And a change is told once the code that made it has returned, never in the
// middle of a build, where a page comes and goes.
import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:nightfall/nightfall.dart' show DeviceClass, NfTheme;
import 'package:skystream/app/router/app_router.dart' show appRouterProvider;
import 'package:skystream/app/router/navigation_overrides.dart';
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/router/player_presence.dart'
    show PlayerPages, playerPagesProvider;
import 'package:skystream/app/router/player_route_host.dart';
import 'package:skystream/app/router/player_screen_builder.dart';
import 'package:skystream/app/router/routes.dart' show kPlayerPath;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/navigation/player_up_provider.dart';
import 'package:skystream/common/playback/player_gate.dart'
    show playerGateProvider;

import '../../support/pump_router_app.dart';
import 'support/player_host_harness.dart' show hostL10n, hostLaunch;

/// The player's pages in the tree, one that comes or leaves among them.
final _hosts = find.byType(PlayerRouteHost, skipOffstage: false);

/// Opens a player on [app]'s router as a feature does, and does not wait for
/// it to close.
void _open(RouterHarness app) =>
    unawaited(app.container.read(appNavigatorProvider).openPlayer(hostLaunch));

/// The answers [app]'s features hear of the player from now on, in order.
List<bool> _heardBy(RouterHarness app) {
  final up = app.container.read(playerUpProvider);
  final heard = <bool>[];
  up.addListener(() => heard.add(up.value));
  return heard;
}

/// A router that starts at [at], a page or the player's, which is [player], and
/// the overrides that make it the app's.
(GoRouter, List<Override>) _routerWith(Widget player, {required String at}) {
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(path: '/', builder: (_, _) => const SizedBox()),
      GoRoute(
        path: kPlayerPath,
        builder: (_, _) => PlayerRouteHost(launch: hostLaunch),
      ),
    ],
  );
  addTearDown(router.dispose);
  return (
    router,
    [
      appRouterProvider.overrideWithValue(router),
      playerScreenBuilderProvider.overrideWithValue((_) => player),
      ...navigationOverrides(),
    ],
  );
}

/// The app on [router].
Widget _appOn(GoRouter router) => MaterialApp.router(
  routerConfig: router,
  theme: NfTheme.build(device: DeviceClass.phone),
  localizationsDelegates: hostL10n.delegates,
  supportedLocales: hostL10n.locales,
);

/// A player that fails as it closes.
class _FailsToClose extends StatefulWidget {
  const _FailsToClose();

  @override
  State<_FailsToClose> createState() => _FailsToCloseState();
}

class _FailsToCloseState extends State<_FailsToClose> {
  @override
  void dispose() {
    super.dispose();
    throw StateError('the player could not close');
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

void main() {
  for (final (how, leave) in <(String, void Function(GoRouter))>[
    ('a pop', (router) => router.pop()),
    ('a go that removes it', (router) => router.go('/library')),
  ]) {
    testWidgets('it is true from the push until the page has gone from the '
        'tree, by $how, and its listeners hear of those two changes '
        'only', (tester) async {
      final app = await pumpRouterApp(tester);
      final up = app.container.read(playerUpProvider);
      final onTop = app.container.read(playerOnTopProvider);
      final heard = _heardBy(app);
      expect(up.value, isFalse);

      _open(app);
      await tester.idle(); // the push, and no frame
      expect(_hosts, findsNothing, reason: 'its page is not built yet');
      expect(up.value, isTrue);
      await tester.pumpAndSettle();
      expect(up.value, isTrue);

      leave(app.router);
      await tester.pump(); // the exit begins
      await tester.pump(const Duration(milliseconds: 60));
      expect(_hosts, findsOneWidget, reason: 'it is leaving');
      expect(onTop.value, isFalse);
      expect(up.value, isTrue);

      await tester.pumpAndSettle();
      expect(_hosts, findsNothing);
      expect(up.value, isFalse);
      expect(heard, [true, false]);
    });
  }

  testWidgets('a player that a go removes before its page was built is there '
      'no longer', (tester) async {
    final app = await pumpRouterApp(tester);
    final heard = _heardBy(app);
    _open(app);
    await tester.idle();
    app.router.go('/library');
    await tester.pumpAndSettle();
    expect(_hosts, findsNothing);
    expect(heard, [true, false]);
  });

  testWidgets('a host that has nothing to open, as a restored player has not, '
      'is there until it has left', (tester) async {
    final app = await pumpRouterApp(tester);
    _open(app);
    await tester.pumpAndSettle();
    // A new container and a new router. The launch is saved as a marker only,
    // so the host asks to leave after its first frame, which this has drawn.
    await tester.restartAndRestore();
    final up = app.container.read(playerUpProvider);
    expect(_hosts, findsOneWidget);
    expect(up.value, isTrue);
    await tester.pumpAndSettle();
    expect(_hosts, findsNothing);
    expect(up.value, isFalse);
  });

  testWidgets('one page that leaves as another comes leaves it true, until '
      'the other has gone too', (tester) async {
    final app = await pumpRouterApp(tester);
    final heard = _heardBy(app);
    _open(app);
    await tester.pumpAndSettle();
    app.router.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    // Opened past the gate, as a device suite opens it.
    _open(app);
    await tester.pump();
    expect(_hosts, findsNWidgets(2));
    await tester.pumpAndSettle();
    expect(_hosts, findsOneWidget, reason: 'the first has gone');
    expect(heard, [true]);

    // The other leaves in its turn: the page that went before it does not
    // stand for it.
    app.router.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(_hosts, findsOneWidget, reason: 'it is leaving');
    expect(heard, [true]);
    await tester.pumpAndSettle();
    expect(_hosts, findsNothing);
    expect(heard, [true, false]);
  });

  // As the toast host stands: above the router, listening and rebuilding. A
  // setState while the router's first page is being built, or while a page
  // that has gone is being disposed, is an error, which the test reports.
  testWidgets('a widget above the router that listens is told of a page that '
      'comes, and of one that goes, once the frame is done', (tester) async {
    final (router, overrides) = _routerWith(
      const SizedBox.expand(),
      at: kPlayerPath,
    );
    final built = <bool>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: Consumer(
          builder: (_, ref, _) => ValueListenableBuilder<bool>(
            valueListenable: ref.watch(playerUpProvider),
            builder: (_, up, _) {
              built.add(up);
              return _appOn(router);
            },
          ),
        ),
      ),
    );
    expect(_hosts, findsOneWidget);
    await tester.pumpAndSettle();
    expect(built, [false, true]);

    router.go('/');
    await tester.pumpAndSettle();
    expect(_hosts, findsNothing);
    expect(built, [false, true, false]);
  });

  // An error in a player's own dispose keeps Flutter from its page's, in a
  // release build too. The page has gone all the same: were it still counted,
  // nothing would play until the app is started again (4A-4's second look).
  for (final (how, leave) in <(String, void Function(GoRouter))>[
    ('a pop', (router) => router.pop()),
    ('a go that removes it', (router) => router.go('/')),
  ]) {
    testWidgets(
      'a player that fails as it closes, by $how, is there no longer, '
      'and the next one can open',
      (tester) async {
        final (router, overrides) = _routerWith(const _FailsToClose(), at: '/');
        await tester.pumpWidget(
          ProviderScope(overrides: overrides, child: _appOn(router)),
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(MaterialApp)),
        );
        final gate = container.read(playerGateProvider);
        const play = (by: 'A page', what: 'a play request');
        unawaited(router.push(kPlayerPath));
        await tester.pumpAndSettle();
        expect(_hosts, findsOneWidget);
        expect(gate.mayOpen(play), isFalse);

        leave(router);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isStateError);
        expect(_hosts, findsNothing);
        expect(gate.mayOpen(play), isTrue);
      },
    );
  }

  testWidgets('a page that moves in the tree is still one page', (
    tester,
  ) async {
    final pages = PlayerPages();
    addTearDown(pages.dispose);
    final heard = <bool>[];
    pages.addListener(() => heard.add(pages.value));
    final host = PlayerRouteHost(key: GlobalKey(), launch: hostLaunch);
    Future<void> show(Widget home) => tester.pumpWidget(
      ProviderScope(
        overrides: [
          playerPagesProvider.overrideWithValue(pages),
          playerScreenBuilderProvider.overrideWithValue(
            (_) => const SizedBox.expand(),
          ),
        ],
        child: MaterialApp(
          theme: NfTheme.build(device: DeviceClass.phone),
          localizationsDelegates: hostL10n.delegates,
          supportedLocales: hostL10n.locales,
          home: home,
        ),
      ),
    );
    await show(host);
    await show(Center(child: host));
    await show(host);
    expect(_hosts, findsOneWidget);
    expect(heard, [true]);
    await show(const SizedBox());
    expect(heard, [true, false]);
  });

  testWidgets('a player that goes with the whole app is told to nobody', (
    tester,
  ) async {
    final app = await pumpRouterApp(tester);
    _open(app);
    await tester.pumpAndSettle();
    final heard = _heardBy(app);
    // The app's root goes, as the error panel's Restart takes it: the page and
    // the container in one frame.
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
    expect(heard, isEmpty);
  });
}
