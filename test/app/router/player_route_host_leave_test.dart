// When the player route host does not build the player: the black wait for the
// data, and the ways out when there is nothing to play, either no launch (a
// restored player route has none; a link or a `go` without one is redirected
// before it reaches the host, 1E Ruling 43) or data that failed. The host goes
// back to the page under it when the router can pop, and otherwise to the
// Default Home Screen tab; it never builds the player, asks to leave only once,
// and does not take a failure that is being tried again for an answer.
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, InputModalityScope, NfSpinner, NfSpinnerSize, NfTheme;
import 'package:sky_core/sky_core.dart' show AppDestination, PlayerLaunch;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/router/player_route_host.dart';
import 'package:skystream/app/router/player_screen_builder.dart';
import 'package:skystream/common/navigation/default_home_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/app_golden.dart';
import 'support/player_host_harness.dart';

/// An app over the real go_router with a few pages, the player route and the
/// host on it as the route table builds it: `PlayerRouteHost(launch: extra)`.
///
/// Every launch the player builder is asked for lands in [built].
Future<GoRouter> _pumpRouted(
  WidgetTester tester, {
  required List<PlayerLaunch> built,
  String initialLocation = '/',
  Object? initialExtra,
  List<Override> overrides = const [],
  bool settle = true,
}) async {
  final router = GoRouter(
    initialLocation: initialLocation,
    initialExtra: initialExtra,
    routes: [
      for (final path in ['/', '/under', '/home', '/library'])
        GoRoute(path: path, builder: (_, _) => Text('page $path')),
      GoRoute(
        path: '/player',
        // A page that fades for 200 ms, as a pushed page does in the app
        // (NfMotion.pageFade): the host is in the tree while it goes. It is
        // built here, so the fade does not hang on what page go_router 18.1.3
        // makes of a builder route, which is a NoTransitionPage, gone in the
        // frame after the pop, under any app but material_ui's MaterialApp.
        pageBuilder: (_, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: const Duration(milliseconds: 200),
          reverseTransitionDuration: const Duration(milliseconds: 200),
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
          child: PlayerRouteHost(launch: state.extra as PlayerLaunch?),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        playerScreenBuilderProvider.overrideWithValue((launch) {
          built.add(launch);
          return const SizedBox.expand();
        }),
        ...overrides,
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: NfTheme.build(device: DeviceClass.phone),
        localizationsDelegates: hostL10n.delegates,
        supportedLocales: hostL10n.locales,
        builder: (context, child) =>
            InputModalityScope(television: false, child: child!),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return router;
}

/// Pumps what a host needs to be gone after a failure: a frame for it to see
/// the failure, then three seconds in three steps: one for the host to leave,
/// one for the page's exit to start (its clock starts at the next frame) and
/// one for it to end.
///
/// Not [WidgetTester.pumpAndSettle]: the spinner keeps frames coming, so that
/// would wait out any time at all, and Riverpod's own retry of a failure (ten
/// tries, the first after 200 ms and the last after about 38 s) would look like
/// a host that leaves, only late. Bounded, a retry shows.
Future<void> _pumpOut(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets(
    'right to left, Reduce Motion: the wait is a black page with a labelled spinner in its middle',
    (tester) async {
      final semantics = tester.ensureSemantics();
      // The handle is disposed in a finally block and not with addTearDown: the
      // framework's end-of-test check runs before the tear-downs (Flutter
      // 3.47.7; 1E Ruling 26).
      try {
        final never = Completer<void>();
        await pumpAppScreen(
          tester,
          PlayerRouteHost(launch: hostLaunch),
          preset: FormFactorPreset.tv,
          locale: const Locale('ar'),
          reduceMotion: true,
          overrides: [
            playerDataReadyProvider.overrideWith((ref) => never.future),
          ],
        );
        final label = AppLocalizations.of(
          tester.element(find.byType(PlayerRouteHost)),
        )!.loading;
        final view = tester.view.physicalSize / tester.view.devicePixelRatio;
        final page = find.byKey(const Key('player-wait'));
        expect(tester.widget<ColoredBox>(page).color, Colors.black);
        expect(tester.getSize(page), view);
        final spinner = find.byType(NfSpinner);
        expect(tester.widget<NfSpinner>(spinner).size, NfSpinnerSize.l);
        expect(tester.getCenter(spinner), view.center(Offset.zero));
        expect(tester.getSemantics(spinner), isSemantics(label: label));
      } finally {
        semantics.dispose();
      }
    },
  );

  group('with nothing to play', () {
    testWidgets(
      'with a launch and the data ready, the player is built and the host stays',
      (tester) async {
        final built = <PlayerLaunch>[];
        final router = await _pumpRouted(tester, built: built);
        unawaited(router.push<void>('/player', extra: hostLaunch));
        await tester.pumpAndSettle();
        expect(built, hasLength(1));
        expect(built.single, same(hostLaunch));
        expect(find.byType(PlayerRouteHost), findsOneWidget);
        expect(find.byType(NfSpinner), findsNothing);
        expect(router.state.matchedLocation, '/player');
      },
    );
    testWidgets(
      'without a launch it goes back to the page under it and never builds the player',
      (tester) async {
        final built = <PlayerLaunch>[];
        final router = await _pumpRouted(tester, built: built);
        unawaited(router.push<void>('/under'));
        await tester.pumpAndSettle();
        unawaited(router.push<void>('/player'));
        await _pumpOut(tester);
        expect(router.state.matchedLocation, '/under');
        expect(find.text('page /under'), findsOneWidget);
        expect(find.byType(PlayerRouteHost), findsNothing);
        expect(built, isEmpty);
      },
    );
    testWidgets(
      'without a launch and with nothing under it, it goes to the Default Home Screen tab',
      (tester) async {
        final built = <PlayerLaunch>[];
        final router = await _pumpRouted(
          tester,
          built: built,
          initialLocation: '/player',
          overrides: [
            defaultHomeDestinationProvider.overrideWithValue(
              AppDestination.library,
            ),
          ],
        );
        expect(router.state.matchedLocation, '/library');
        expect(find.text('page /library'), findsOneWidget);
        expect(find.byType(PlayerRouteHost), findsNothing);
        expect(built, isEmpty);
      },
    );
    for (final underneath in [true, false]) {
      testWidgets(
        'when the data fails ${underneath ? 'it goes back to the page under it' : 'with nothing under it it goes to the Default Home Screen tab'}, and the player is never built',
        (tester) async {
          final built = <PlayerLaunch>[];
          // An Exception and not an Error: Riverpod tries an exception again,
          // up to ten times, unless the provider says it never does.
          final failing = playerDataReadyProvider.overrideWith(
            (ref) => Future<void>.error(Exception('the data layer failed')),
          );
          final router = await _pumpRouted(
            tester,
            built: built,
            initialLocation: underneath ? '/' : '/player',
            initialExtra: underneath ? null : hostLaunch,
            settle: underneath,
            overrides: [
              failing,
              defaultHomeDestinationProvider.overrideWithValue(
                AppDestination.library,
              ),
            ],
          );
          if (underneath) {
            unawaited(router.push<void>('/under'));
            await tester.pumpAndSettle();
            unawaited(router.push<void>('/player', extra: hostLaunch));
          }
          await _pumpOut(tester);
          expect(
            router.state.matchedLocation,
            underneath ? '/under' : '/library',
          );
          expect(find.byType(PlayerRouteHost), findsNothing);
          expect(built, isEmpty);
        },
      );
    }
    testWidgets(
      'a failure that is being tried again is not an answer yet: it waits for the new one',
      (tester) async {
        final built = <PlayerLaunch>[];
        var tries = 0;
        final second = Completer<void>();
        final router = await _pumpRouted(
          tester,
          built: built,
          overrides: [
            playerDataReadyProvider.overrideWith((ref) async {
              tries++;
              if (tries == 1) throw Exception('the data layer failed');
              await second.future;
            }),
          ],
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(MaterialApp)),
        );
        await expectLater(
          container.read(playerDataReadyProvider.future),
          throwsException,
        );
        // "Try again" computes it once more: the failure of the first time is
        // still the state, and it is loading.
        container.invalidate(playerDataReadyProvider);
        expect(
          container.read(playerDataReadyProvider),
          isA<AsyncError<void>>().having(
            (v) => v.isLoading,
            'isLoading',
            isTrue,
          ),
        );
        unawaited(router.push<void>('/player', extra: hostLaunch));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(find.byType(NfSpinner), findsOneWidget);
        expect(router.state.matchedLocation, '/player');
        expect(built, isEmpty);
        second.complete();
        await tester.pump();
        await tester.pump();
        expect(built, hasLength(1));
        expect(find.byType(NfSpinner), findsNothing);
      },
    );
    testWidgets('a rebuild before it has left does not pop a second page', (
      tester,
    ) async {
      final ready = Completer<void>();
      final router = await _pumpRouted(
        tester,
        built: [],
        overrides: [
          playerDataReadyProvider.overrideWith((ref) => ready.future),
        ],
      );
      unawaited(router.push<void>('/under'));
      await tester.pumpAndSettle();
      unawaited(router.push<void>('/player', extra: hostLaunch));
      // The page is well on its way in, waiting, when the data fails: popped
      // now, it takes time to go, and the host is in the tree while it does.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      ready.completeError(Exception('the data layer failed'));
      await tester.pump(); // the host sees it, and asks to leave
      // Built once more before it is gone.
      tester.element(find.byType(PlayerRouteHost)).markNeedsBuild();
      await tester.pump();
      expect(
        find.byType(PlayerRouteHost),
        findsOneWidget,
        reason: 'still on its way out',
      );
      await tester.pumpAndSettle();
      expect(router.state.matchedLocation, '/under');
      expect(find.text('page /under'), findsOneWidget);
    });
  });
}
