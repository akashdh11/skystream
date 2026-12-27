// ShellBackController and BackDispatcher apart from the app's real pages, which
// shell_back_test.dart has: the controller's table and rungs alone, the
// dispatcher alone, and the real AppShell over routers of its own, for what the
// real pages cannot show yet.
//
// - The controller: which Backs the shell lets the system have, where Back goes
//   off a TV for any Default Home Screen tab, and the three TV rungs with their
//   return values, the same-call park included.
// - The dispatcher: its source at rest, and a router that has shown nothing.
// - A mode at a tab root, a PopScope below the shell's: it takes Back before the
//   shell, the ladder resumes when it lets go, and it can tell the system's Back
//   from a keyboard's, even when its pop throws.
// - A page that scrolls: the TV ladder moves focus and nothing else.
// - A Default Home Screen tab that changes while the app runs (1G will).
//
// The routers of their own go through the app harness (pumpRouterApp, with
// appRouterProvider overridden), so the platform is recorded by the harness. The
// one test that changes the setting brings a scope of its own: the harness fixes
// the setting for the life of its scope.
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart'
    show GoRoute, GoRouter, StatefulShellBranch, StatefulShellRoute;
import 'package:nightfall/nightfall.dart' show FocusStop, FormFactor, NfTheme;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, TestStop, expectFocus, press, pumpNf, pumpNfRouter;
import 'package:skystream/app/router/app_router.dart' show appRouterProvider;
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/app/shell/current_tab_container.dart';
import 'package:skystream/app/shell/rail_focus.dart';
import 'package:skystream/app/shell/shell_back_controller.dart';
import 'package:skystream/common/navigation/default_home_provider.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/no_debrid.dart';
import '../../support/no_remote.dart';
import '../../support/pump_router_app.dart';

void main() {
  group('ShellBackController', () {
    late RailFocus rail;
    late List<AppDestination> goTabs;
    late int exits;
    late int left;
    late ShellBackController controller;

    setUp(() {
      rail = RailFocus();
      goTabs = [];
      exits = left = 0;
      controller = ShellBackController(
        rail: rail,
        goTab: goTabs.add,
        leaveFullScreen: () async => left++,
        exitApp: () async => exits++,
      );
    });

    tearDown(() => rail.dispose());

    BackLevel handle(
      FormFactor formFactor, {
      AppDestination current = AppDestination.library,
      AppDestination defaultHome = AppDestination.home,
      BackSource source = BackSource.system,
    }) => controller.handle(
      formFactor: formFactor,
      current: current,
      defaultHome: defaultHome,
      source: source,
    );

    // On every platform: only Android gives the system a Back to leave with.
    testWidgets(
      'systemCanPop is true only off a TV, on Android, at the default '
      'tab\'s root',
      (tester) async {
        final android = defaultTargetPlatform == TargetPlatform.android;
        bool can({
          FormFactor? formFactor,
          AppDestination current = AppDestination.library,
          AppDestination defaultHome = AppDestination.library,
          bool atBranchRoot = true,
          bool tabHoldsBack = false,
        }) => controller.systemCanPop(
          formFactor: formFactor ?? _phone,
          current: current,
          defaultHome: defaultHome,
          atBranchRoot: atBranchRoot,
          tabHoldsBack: tabHoldsBack,
        );
        expect(can(), android);
        expect(can(formFactor: _tablet), android);
        expect(can(formFactor: _tv), isFalse, reason: 'a TV');
        expect(
          can(current: AppDestination.home),
          isFalse,
          reason: 'not the default tab',
        );
        expect(can(atBranchRoot: false), isFalse, reason: 'a page is pushed');
        expect(can(tabHoldsBack: true), isFalse, reason: 'a selection, say');
      },
      variant: TargetPlatformVariant(TargetPlatform.values.toSet()),
    );

    testWidgets(
      "a Back that the default tab said it holds, and didn't take, leaves the "
      'app on Android, and elsewhere does nothing',
      (tester) async {
        final leaves = defaultTargetPlatform == TargetPlatform.android;
        for (final source in BackSource.values) {
          handle(_phone, defaultHome: AppDestination.library, source: source);
        }
        expect(exits, leaves ? 1 : 0);
        expect(goTabs, leaves ? isEmpty : [AppDestination.library]);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    test('off a TV, the system\'s Back goes to the Default Home Screen tab, '
        'whichever it is, and a keyboard\'s does nothing', () {
      for (final formFactor in [_phone, _tablet, _desktop]) {
        // Home is the control: a Back that always went there would pass it.
        for (final defaultHome in [
          AppDestination.home,
          AppDestination.explore,
        ]) {
          expect(handle(formFactor, defaultHome: defaultHome), BackLevel.rail);
          expect(goTabs, [defaultHome]);
          goTabs.clear();
          for (final source in [BackSource.keyboard, BackSource.escape]) {
            left = 0;
            expect(
              handle(formFactor, defaultHome: defaultHome, source: source),
              BackLevel.none,
            );
            expect(left, source == BackSource.escape ? 1 : 0);
          }
          expect(goTabs, isEmpty);
        }
      }
      expect(exits, 0);
    });

    testWidgets('on a TV: the page, then the rail\'s item, then the default '
        'tab, then out', (tester) async {
      await pumpNf(
        tester,
        Row(
          children: [
            for (final d in AppDestination.values)
              _RailItem('rail.${d.name}', rail.nodes[d]!),
            const TestStop('page', autofocus: true),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      expectFocus('page');
      expect(
        handle(_tv, current: AppDestination.settings),
        BackLevel.tabContent,
      );
      expect(goTabs, isEmpty);
      expect(rail.parkPending, isFalse);
      await tester.pump();
      await tester.pump();
      expectFocus('rail.settings');
      expect(handle(_tv, current: AppDestination.settings), BackLevel.rail);
      expect(goTabs, [AppDestination.home]);
      // The change of tab and the park are one call. The shell's first-focus
      // rule runs after the frame that shows the new tab, and sees the rail's
      // own park only if it was already asked for then.
      expect(
        rail.parkPending,
        isTrue,
        reason: 'asked in the same call as the change',
      );
      expect(exits, 0);
      await tester.pump();
      await tester.pump();
      expectFocus('rail.home');
      expect(rail.parkPending, isFalse);
      expect(handle(_tv, current: AppDestination.home), BackLevel.exit);
      expect(goTabs, [AppDestination.home]);
      expect(exits, 1);
      await _unmount(tester);
    });

    testWidgets('on a TV a keyboard\'s Back is the remote\'s', (tester) async {
      await pumpNf(
        tester,
        Row(
          children: [
            for (final d in AppDestination.values)
              _RailItem('rail.${d.name}', rail.nodes[d]!),
            const TestStop('page', autofocus: true),
          ],
        ),
        preset: FormFactorPreset.tv,
      );
      await tester.pumpAndSettle();
      expect(
        handle(_tv, current: AppDestination.home, source: BackSource.keyboard),
        BackLevel.tabContent,
      );
      await tester.pump();
      await tester.pump();
      expectFocus('rail.home');
      expect(
        handle(_tv, current: AppDestination.home, source: BackSource.keyboard),
        BackLevel.exit,
      );
      expect(exits, 1);
      await _unmount(tester);
    });

    testWidgets('on a TV a rail that cannot take focus does not stop the '
        'ladder: a Back that does nothing reads as an app that is stuck', (
      tester,
    ) async {
      // The rail is not in the tree: its items cannot take focus.
      await pumpNf(tester, const TestStop('page', autofocus: true));
      await tester.pumpAndSettle();
      expect(handle(_tv, current: AppDestination.settings), BackLevel.rail);
      expect(goTabs, [AppDestination.home]);
      expect(handle(_tv, current: AppDestination.home), BackLevel.exit);
      expect(exits, 1);
      await tester.pump();
      await tester.pump();
      expectFocus('page');
    });
  });

  group('BackDispatcher', () {
    test('the source is the system\'s at rest', () {
      expect(BackDispatcher().source, BackSource.system);
    });

    test('a router that has shown nothing has nothing to pop', () async {
      final router = GoRouter(
        routes: [GoRoute(path: '/', builder: (_, _) => const SizedBox())],
      );
      addTearDown(router.dispose);
      final back = BackDispatcher();
      expect(await back.keyboardBack(router), isFalse);
      expect(back.source, BackSource.system);
    });

    testWidgets('a router whose shell was mounted and then taken out has '
        'nothing to pop', (tester) async {
      // After a ready start whose database then fails, 1G's gate takes the
      // router out of the tree. The router still holds its location, whose last
      // match is the shell route's, and that match's navigator has no state:
      // go_router's _findCurrentNavigators then threw a null check on a Back of
      // a keyboard (1G-12's re-review).
      final router = GoRouter(
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, shell) => shell,
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(path: '/', builder: (_, _) => const SizedBox()),
                ],
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.isNotEmpty, isTrue);
      expect(router.routerDelegate.navigatorKey.currentState, isNotNull);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(router.routerDelegate.currentConfiguration.isNotEmpty, isTrue);
      expect(router.routerDelegate.navigatorKey.currentState, isNull);

      final back = BackDispatcher();
      expect(await back.keyboardBack(router), isFalse);
      expect(back.source, BackSource.system);
    });
  });

  // A mode of a page, and a pane of Settings, are a PopScope at a tab's root,
  // below the shell's. The real pages have neither yet.
  group('a mode at a tab root', () {
    testWidgets('on a phone it takes Back before the shell, and the shell has '
        'it once the mode lets go', (tester) async {
      final (app, mode) = await _pumpBare(
        tester,
        preset: FormFactorPreset.phonePortrait,
        location: '/search',
      );
      mode.on.value = true;
      await tester.pump();
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(mode.log, ['mode:system']);
      expect((app.location, app.exits), ('/search', 0));
      mode.on.value = false;
      await tester.pump();
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(mode.log, ['mode:system'], reason: 'the mode no longer sees Back');
      expect((app.location, app.exits), ('/home', 0));
    });

    testWidgets('on a TV it takes Back before the ladder, and focus stays', (
      tester,
    ) async {
      final (app, mode) = await _pumpBare(
        tester,
        preset: FormFactorPreset.tv,
        location: '/search',
      );
      expectFocus('search-stop');
      mode.on.value = true;
      await tester.pump();
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(mode.log, ['mode:system']);
      expectFocus('search-stop');
      mode.on.value = false;
      await tester.pump();
      await press(tester, 'B');
      expectFocus('rail.search');
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect((app.location, app.exits), ('/home', 0));
      expectFocus('rail.home');
      await press(tester, 'B');
      expect(app.exits, 1);
      expect(mode.log, ['mode:system']);
    });

    testWidgets('it can tell the system\'s Back from a keyboard\'s', (
      tester,
    ) async {
      final (app, mode) = await _pumpBare(
        tester,
        preset: FormFactorPreset.desktop,
        location: '/search',
      );
      final back = app.container.read(backDispatcherProvider);
      expect(back.source, BackSource.system);
      mode.on.value = true;
      await tester.pump();
      expect(await back.keyboardBack(app.router), isTrue);
      expect(back.source, BackSource.system, reason: 'the pop is over');
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(mode.log, ['mode:keyboard', 'mode:system']);
    });

    testWidgets('a pop that throws leaves the source as the system\'s', (
      tester,
    ) async {
      final (app, mode) = await _pumpBare(
        tester,
        preset: FormFactorPreset.desktop,
        location: '/search',
      );
      final back = app.container.read(backDispatcherProvider);
      mode.on.value = true;
      await tester.pump();
      mode.onTaken = () => throw StateError('the mode failed');
      await expectLater(
        back.keyboardBack(app.router),
        throwsA(isA<StateError>()),
      );
      expect(back.source, BackSource.system);
    });
  });

  group('on a TV, over a page that scrolls', () {
    testWidgets('Back moves focus to the rail and leaves the page where it '
        'is, and the end direction goes back to the stop', (tester) async {
      await _pumpBare(tester, preset: FormFactorPreset.tv, location: '/home');
      ScrollPosition position() => tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byType(SingleChildScrollView),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      expectFocus('home-stop');
      await press(tester, 'DDDDDDDDDDDD');
      expectFocus('home-12');
      final scrolled = position().pixels;
      expect(scrolled, greaterThan(0), reason: 'the list is scrolled to it');
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expectFocus('rail.home');
      expect(position().pixels, scrolled, reason: 'no scroll, no reset');
      await press(tester, 'R');
      await tester.pumpAndSettle();
      expectFocus('home-12');
      expect(position().pixels, scrolled);
    });
  });

  group('a Default Home Screen tab that changes while the app runs', () {
    testWidgets(
      'the shell reads it as it changes, not once: a root that has become the '
      'default tab lets Back through to the system',
      (tester) async {
        final setting = ValueNotifier<AppDestination>(AppDestination.home);
        addTearDown(setting.dispose);
        final router = await _pumpWithSetting(
          tester,
          setting,
          preset: FormFactorPreset.phonePortrait,
          location: '/search',
        );
        final back = ProviderScope.containerOf(
          tester.element(find.byType(AppShell)),
          listen: false,
        ).read(backDispatcherProvider);
        // Search is not the default tab: the shell keeps the Back, and a
        // keyboard's does nothing.
        expect(await back.keyboardBack(router), isTrue);
        expect(router.state.matchedLocation, '/search');
        setting.value = AppDestination.search;
        await tester.pumpAndSettle();
        // Now it is: the shell lets the system have the Back, and nothing else
        // takes it.
        expect(await back.keyboardBack(router), isFalse);
        expect(router.state.matchedLocation, '/search');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  });
}

final FormFactor _tv = FormFactor.resolve(
  isTv: true,
  isDesktopOs: false,
  windowSize: const Size(960, 540),
  hasPointer: false,
);

final FormFactor _phone = FormFactor.resolve(
  isTv: false,
  isDesktopOs: false,
  windowSize: const Size(390, 844),
  hasPointer: false,
);

final FormFactor _tablet = FormFactor.resolve(
  isTv: false,
  isDesktopOs: false,
  windowSize: const Size(834, 1194),
  hasPointer: false,
);

final FormFactor _desktop = FormFactor.resolve(
  isTv: false,
  isDesktopOs: true,
  windowSize: const Size(1440, 900),
  hasPointer: true,
);

/// Takes the tree down while the focus manager is still there, so that the rail
/// focus, disposed after the test, finds its nodes out of the tree.
Future<void> _unmount(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox());

/// The mode that the Search root of the router of their own can be in.
class _Mode {
  /// Whether the Search root is in a mode that takes Back.
  final ValueNotifier<bool> on = ValueNotifier<bool>(false);

  /// `mode:<source>` for each Back the mode took.
  final List<String> log = [];

  /// Runs when the mode takes a Back, after it is logged.
  void Function()? onTaken;
}

/// Two tabs under the real [AppShell], Home and Search, each with stops. Home is
/// a column of twenty, taller than a TV's window, so that it scrolls. The Search
/// root is in a mode while [mode] is on: a `PopScope` that takes Back, logs
/// where the Back came from and runs [_Mode.onTaken].
GoRouter _bareRouter(String location, _Mode mode) => GoRouter(
  initialLocation: location,
  routes: [
    StatefulShellRoute(
      navigatorContainerBuilder: (context, shell, children) =>
          CurrentTabContainer(navigationShell: shell, children: children),
      builder: (context, state, shell) => AppShell(navigationShell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppDestination.home.path,
              builder: (context, state) => SingleChildScrollView(
                child: Column(
                  children: [
                    for (var i = 0; i < 20; i++)
                      TestStop(i == 0 ? 'home-stop' : 'home-$i'),
                  ],
                ),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppDestination.search.path,
              builder: (context, state) => ValueListenableBuilder<bool>(
                valueListenable: mode.on,
                builder: (context, on, _) => PopScope(
                  canPop: !on,
                  onPopInvokedWithResult: (didPop, _) {
                    if (didPop) return;
                    final source = ProviderScope.containerOf(
                      context,
                      listen: false,
                    ).read(backDispatcherProvider).source;
                    mode.log.add('mode:${source.name}');
                    mode.onTaken?.call();
                  },
                  child: const Align(child: TestStop('search-stop')),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  ],
);

/// The app harness over [_bareRouter]: the harness's own chain and recorder, with
/// the router it reads from `appRouterProvider` swapped for the one of their own.
/// Home is the Default Home Screen tab.
Future<(RouterHarness, _Mode)> _pumpBare(
  WidgetTester tester, {
  required FormFactorPreset preset,
  required String location,
}) async {
  final mode = _Mode();
  addTearDown(mode.on.dispose);
  final router = _bareRouter(location, mode);
  addTearDown(router.dispose);
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    overrides: [appRouterProvider.overrideWithValue(router)],
  );
  return (app, mode);
}

/// [_bareRouter] with the Default Home Screen tab as [setting] says, and says
/// again whenever it changes. The harness fixes the setting for the life of its
/// scope, so this brings the scope of its own, with the app's theme and
/// localisations around the router and nothing else.
Future<GoRouter> _pumpWithSetting(
  WidgetTester tester,
  ValueNotifier<AppDestination> setting, {
  required FormFactorPreset preset,
  required String location,
}) async {
  final mode = _Mode();
  addTearDown(mode.on.dispose);
  final router = _bareRouter(location, mode);
  addTearDown(router.dispose);
  // The scope gets a variable and not a literal list (1E Ruling 35).
  final overrides = <Override>[
    defaultHomeDestinationProvider.overrideWith((ref) {
      void changed() => ref.invalidateSelf();
      setting.addListener(changed);
      ref.onDispose(() => setting.removeListener(changed));
      return setting.value;
    }),
  ];
  await pumpNfRouter(
    tester,
    (context) => router,
    preset: preset,
    theme: NfTheme.build(device: preset.device),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    above: (app) => ProviderScope(
      overrides: [noDebrid, noRemote, ...overrides],
      child: app,
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

/// A rail item as the kit makes one: the stop [id] on [node], which the rail
/// focus owns.
class _RailItem extends StatelessWidget {
  const _RailItem(this.id, this.node);

  final String id;
  final FocusNode node;

  @override
  Widget build(BuildContext context) => FocusStop(
    id: id,
    focusNode: node,
    child: Focus(focusNode: node, child: const SizedBox(width: 40, height: 40)),
  );
}
