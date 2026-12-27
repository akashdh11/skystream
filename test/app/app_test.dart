// The app's root (task 1G-11): `SkyStreamApp`, the chain of scopes it puts
// around the router, the theme it builds once for the device's class, and the
// providers it reads that start-up fills. The app is pumped by `pumpApp`, over
// a router with one route, a phone's facts and an in-memory image cache.
import 'dart:async' show unawaited;
import 'dart:io' show Directory;
import 'dart:ui' show Display;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'
    show MethodCall, MethodChannel, SystemChannels;
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show MemoryCacheSystem, NonStoringObjectProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncValueExtensions, ProviderContainer, ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_core/sky_core.dart'
    show
        AppChannel,
        DeviceFacts,
        MultimediaItem,
        PlayerLaunch,
        SafeStartDecision;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_test/sky_test.dart' show MaterialUiFinders;
import 'package:skystream/app/app.dart';
import 'package:skystream/app/app_providers.dart';
import 'package:skystream/app/background/app_idle_scheduler_provider.dart'
    show appIdleSchedulerProvider, networkCostProbeProvider;
import 'package:skystream/app/desktop/player_window_guard.dart'
    show playerWindowGuardProvider;
import 'package:skystream/app/diagnostics/app_diagnostics.dart'
    show appDiagnosticsProvider;
import 'package:skystream/app/background/idle_signals.dart'
    show IdleActivityScope;
import 'package:skystream/app/keyboard_inset_guard.dart';
import 'package:skystream/app/router/app_router.dart' show appRouterProvider;
import 'package:skystream/app/router/go_router_app_navigator.dart'
    show GoRouterAppNavigator;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/router/player_presence.dart'
    show playerPresenceProvider;
import 'package:skystream/app/shell/back_shortcuts.dart' show BackShortcuts;
import 'package:skystream/app/shell/desktop_title_bar.dart'
    show DesktopTitleBar;
import 'package:skystream/app/shell/page_top.dart';
import 'package:skystream/common/artwork/artwork_providers.dart'
    show artworkUrlResolverProvider, skyImageCacheManagerProvider;
import 'package:skystream/common/artwork/sky_image_cache_manager.dart'
    show SkyImageCacheManager;
import 'package:skystream/common/data/data_providers.dart'
    show appSupportDirectoryProvider, preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/background/idle_scheduler_provider.dart'
    show idleSchedulerProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart'
    show crashStoreProvider, safeStartDecisionProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/app/router/routes.dart' show kPlayerPath;
import 'package:skystream/core/providers/device_info_provider.dart'
    show deviceProfileProvider;
import 'package:skystream/common/navigation/player_up_provider.dart'
    show playerUpProvider;
import 'package:skystream/l10n/generated/app_localizations.dart'
    show AppLocalizations;

import '../support/player_probe.dart';
import '../support/test_logging.dart' show testWidgetsWithoutStartupSummary;
import 'support/app_test_overrides.dart';
import 'support/fake_network_cost_probe.dart';

const _tvFacts = DeviceFacts(
  isTv: true,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 2048,
);

const _phoneLikeFacts = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

const _desktopFacts = DeviceFacts(
  isTv: false,
  isDesktopOs: true,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 8192,
);

/// A screen of [size] physical pixels at [devicePixelRatio], for
/// `deviceClassFor`: the engine's `Display` has no public constructor, and the
/// function reads two of its fields.
class _Screen implements Display {
  const _Screen(this.size, this.devicePixelRatio);

  @override
  final Size size;

  @override
  final double devicePixelRatio;

  @override
  int get id => 0;

  @override
  double get refreshRate => 60;
}

/// The tokens the page of the test router reads: the theme below the chain.
NfTokens _pageTokens(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Navigator))).extension<NfTokens>()!;

/// The tokens of the theme `MaterialApp` is given.
NfTokens _appTokens(WidgetTester tester) => tester
    .widget<MaterialApp>(find.byType(MaterialApp))
    .theme!
    .extension<NfTokens>()!;

/// Makes the screen [size] physical pixels, and puts it back when the test
/// ends. The window stays as it is: the test view's 2400 x 1800 at 3x, which is
/// 800 x 600 dp.
void _setScreen(WidgetTester tester, Size size) {
  tester.view.display.size = size;
  addTearDown(tester.view.display.reset);
}

void main() {
  group('SkyStreamApp', () {
    testWidgets(
      'the chain runs StatusBarPageTop, KeyboardInsetGuard, FormFactorScope, NfTextScaling, InputModalityScope, FocusEngine, NfToastHost, NfArtworkScope, BackShortcuts, DesktopTitleBar down to the router',
      (tester) async {
        await pumpApp(tester);
        final order = [
          StatusBarPageTop,
          KeyboardInsetGuard,
          FormFactorScope,
          NfTextScaling,
          InputModalityScope,
          FocusEngine,
          NfToastHost,
          NfArtworkScope,
          BackShortcuts,
          DesktopTitleBar,
          Navigator,
        ];
        for (var i = 0; i + 1 < order.length; i++) {
          expect(
            find.descendant(
              of: find.byType(order[i]),
              matching: find.byType(order[i + 1]),
            ),
            findsWidgets,
            reason: '${order[i]} wraps ${order[i + 1]}',
          );
        }
        expect(
          tester
              .widget<MaterialApp>(find.byType(MaterialApp))
              .restorationScopeId,
          'app',
        );
      },
    );

    testWidgets(
      'IdleActivityScope is the last link: it wraps the router child, inside DesktopTitleBar',
      (tester) async {
        await pumpApp(tester);
        expect(
          find.descendant(
            of: find.byType(DesktopTitleBar),
            matching: find.byType(IdleActivityScope),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(IdleActivityScope),
            matching: find.byType(Navigator),
          ),
          findsWidgets,
        );
      },
    );

    testWidgets(
      'on macOS the menu bar is sent once: a SkyStreamApp rebuild sends no new menu',
      (tester) async {
        // 1G-9's review: PlatformMenuItem has no ==, so every MacMenuBar rebuild
        // re-sends the whole menu
        final sends = <MethodCall>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.menu,
          (call) async {
            sends.add(call);
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.menu,
            null,
          ),
        );
        // const MacMenuBar(child: SkyStreamApp()), as 1G-14 mounts it
        await pumpApp(tester, wrapInMenuBar: true);
        final before = sends.where((c) => c.method == 'Menu.setMenus').length;
        expect(before, greaterThan(0), reason: 'the menu was sent at all');
        // An unrelated rebuild: what State.setState does, which a test may not
        // call (it is protected).
        tester.element(find.byType(SkyStreamApp)).markNeedsBuild();
        await tester.pump();
        expect(sends.where((c) => c.method == 'Menu.setMenus').length, before);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      "a scroll inside a route's page reaches the app scheduler as activity",
      (tester) async {
        // 1G-3's review: if the scope's link were missed, nothing else would fail
        final reports = <void>[];
        await pumpApp(tester, onIdleActivity: () => reports.add(null));
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
        await tester.pump();
        expect(reports, isNotEmpty);
      },
    );

    testWidgets('the theme is built once and never animates', (tester) async {
      await pumpApp(tester);
      final first = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(first.themeAnimationStyle, AnimationStyle.noAnimation);
      expect(
        [first.title, first.scrollBehavior.runtimeType],
        [AppChannel.current.displayName, NfScrollBehavior],
      );
      await pumpApp(tester, locale: const Locale('hi'));
      expect(
        identical(
          tester.widget<MaterialApp>(find.byType(MaterialApp)).theme,
          first.theme,
        ),
        isTrue,
      );
      expect(
        Localizations.localeOf(tester.element(find.byType(Navigator))),
        const Locale('hi'),
      );
    });

    testWidgets(
      'a TV gets the TV tokens and visible focus from the first frame',
      (tester) async {
        await pumpApp(tester, facts: _tvFacts);
        final context = tester.element(find.byType(Navigator));
        expect(Theme.of(context).extension<NfTokens>()!.device, DeviceClass.tv);
        expect(InputModality.of(context).focusVisible, isTrue);
      },
    );

    testWidgets('toasts stand down while the player is on top', (tester) async {
      await pumpApp(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(Navigator)),
      );
      expect(
        identical(
          tester.widget<NfToastHost>(find.byType(NfToastHost)).suppressed,
          container.read(playerOnTopProvider),
        ),
        isTrue,
      );
    });

    testWidgets(
      'a phone-sized window on a tablet gets phone tokens below FormFactorScope',
      (tester) async {
        tester.view
          ..physicalSize = const Size(1000, 1600)
          ..devicePixelRatio = 2; // 500 x 800 dp
        addTearDown(tester.view.reset);
        await pumpApp(tester);
        expect(
          Theme.of(tester.element(find.byType(Navigator)))
              .extension<NfTokens>()!
              .device,
          DeviceClass.phone,
        );
        // The chain's Theme link: the window's theme is put in right below
        // FormFactorScope, so the toast host, high in the chain, reads it too
        // (backlog g28).
        expect(
          Theme.of(tester.element(find.byType(NfToastHost)))
              .extension<NfTokens>()!
              .device,
          DeviceClass.phone,
        );
        expect(_appTokens(tester).device, DeviceClass.tablet);
      },
    );

    testWidgets('setPhoneScreen gives a phone a phone\'s theme above the chain '
        'and below it', (tester) async {
      setPhoneScreen(tester);
      await pumpApp(tester);
      expect(_appTokens(tester).device, DeviceClass.phone);
      expect(_pageTokens(tester).device, DeviceClass.phone);
    });

    testWidgets("the system's long-press timeout reaches the input scope", (
      tester,
    ) async {
      await pumpApp(
        tester,
        longPressTimeout: const Duration(milliseconds: 700),
      );
      expect(
        InputModality.of(tester.element(find.byType(Navigator)))
            .longPressTimeout,
        const Duration(milliseconds: 700),
      );
    });

    testWidgets(
      'a held OK never repeats an activation: the app takes its shortcuts from nfAppShortcuts()',
      (tester) async {
        await pumpApp(tester);
        final shortcuts = tester
            .widget<MaterialApp>(find.byType(MaterialApp))
            .shortcuts!;
        final activations = [
          for (final a in shortcuts.keys)
            if (a is SingleActivator && isActivationKey(a.trigger)) a,
        ];
        expect(activations, isNotEmpty);
        expect(activations.where((a) => a.includeRepeats), isEmpty);
      },
    );
  });

  group('what the app is built from', () {
    testWidgets('the shortcuts are built once: a rebuild keeps the same map', (
      tester,
    ) async {
      await pumpApp(tester);
      final before = tester.widget<MaterialApp>(find.byType(MaterialApp));
      tester.element(find.byType(SkyStreamApp)).markNeedsBuild();
      await tester.pump();
      final after = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(identical(after, before), isFalse, reason: 'it was rebuilt');
      expect(identical(after.shortcuts, before.shortcuts), isTrue);
    });

    testWidgetsWithoutStartupSummary(
      "the app builds its idle scheduler with the first frame, and a tap is activity to it",
      (tester) async {
        await pumpApp(tester);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(Navigator)),
        );
        // Built by the chain, not by the first reader: its pointer and key
        // signals are on from the start.
        expect(container.read(appIdleSchedulerProvider.exists), isTrue);
        final scheduler = container.read(appIdleSchedulerProvider);
        await tester.pump(const Duration(seconds: 3));
        expect(scheduler.isIdle, isTrue, reason: 'still for the quiet period');
        await tester.tapAt(const Offset(10, 10));
        expect(scheduler.isIdle, isFalse);
      },
    );

    testWidgets(
      "the player's window has its guard for as long as the app runs",
      (tester) async {
        await pumpApp(tester);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(Navigator)),
        );
        expect(container.read(playerWindowGuardProvider.exists), isTrue);
      },
    );

    testWidgetsWithoutStartupSummary(
      "a scroll with no pointer or key is activity to the app's own idle scheduler",
      (tester) async {
        await pumpApp(tester);
        final scheduler = ProviderScope.containerOf(
          tester.element(find.byType(Navigator)),
        ).read(appIdleSchedulerProvider);
        await tester.pump(const Duration(seconds: 3));
        expect(scheduler.isIdle, isTrue, reason: 'still for the quiet period');
        // A jump from code: scroll notifications, and no pointer or key event
        // for the scheduler's own signals to see. Only the scope can.
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .jumpTo(300);
        await tester.pump();
        expect(scheduler.isIdle, isFalse);
      },
    );

    testWidgets(
      'a toast from a page is drawn over the router, and gone while the player is on top',
      (tester) async {
        await pumpApp(tester);
        final context = tester.element(find.byType(Navigator));
        final player = ProviderScope.containerOf(
          context,
        ).read(playerOnTopProvider) as ValueNotifier<bool>;
        NfToasts.of(context).show(const NfToast('Saved'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Saved'), findsOneWidget);
        player.value = true;
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Saved'), findsNothing);
      },
    );

    testWidgets('the app shows no debug banner', (tester) async {
      await pumpApp(tester);
      expect(
        tester
            .widget<MaterialApp>(find.byType(MaterialApp))
            .debugShowCheckedModeBanner,
        isFalse,
      );
    });

    testWidgets("artwork gets the app's one resolver and one cache manager", (
      tester,
    ) async {
      await pumpApp(tester);
      final context = tester.element(find.byType(Navigator));
      final container = ProviderScope.containerOf(context);
      final scope = NfArtworkScope.of(context);
      expect(
        identical(scope.resolver, container.read(artworkUrlResolverProvider)),
        isTrue,
      );
      expect(
        identical(
          scope.cacheManager,
          container.read(skyImageCacheManagerProvider),
        ),
        isTrue,
      );
    });

    testWidgets("a TV's text fields get their words in the app's language", (
      tester,
    ) async {
      await pumpApp(tester, locale: const Locale('de'));
      final context = tester.element(find.byType(Navigator));
      expect(TvFieldPrompt.maybeOf(context), 'Zum Eingeben OK drücken');
    });

    testWidgets(
      "the delegates give the app its own strings and the framework's, in the saved language",
      (tester) async {
        await pumpApp(tester, locale: const Locale('hi'));
        final context = tester.element(find.byType(Navigator));
        expect(AppLocalizations.of(context)!.localeName, 'hi');
        expect(
          MaterialLocalizations.of(context).cancelButtonLabel,
          isNot(contains('Cancel')),
          reason: "Material's own strings are Hindi too",
        );
      },
    );

    testWidgets('a right-to-left language lays the app out right to left', (
      tester,
    ) async {
      await pumpApp(tester, locale: const Locale('ar'));
      final context = tester.element(find.byType(Navigator));
      expect(Localizations.localeOf(context), const Locale('ar'));
      expect(Directionality.of(context), TextDirection.rtl);
    });

    testWidgets(
      'on Windows the strip with the window\'s buttons is over the router, and the scope is inside it',
      (tester) async {
        // The bar asks the window manager how the window stands.
        const window = MethodChannel('window_manager');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          window,
          (call) async => call.method.startsWith('is') ? false : null,
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            window,
            null,
          ),
        );
        await pumpApp(tester);
        expect(find.byKey(DesktopTitleBar.stripKey), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(DesktopTitleBar),
            matching: find.byType(IdleActivityScope),
          ),
          findsOneWidget,
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );

    // The final review's Declined 4: start-up restores the saved Stay on Top,
    // so the pin must save what it sets.
    testWidgets(
      "on Windows the title bar's pin sets the window and saves Stay on Top",
      (tester) async {
        final calls = <MethodCall>[];
        const window = MethodChannel('window_manager');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(window, (
          call,
        ) async {
          calls.add(call);
          return call.method.startsWith('is') ? false : null;
        });
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            window,
            null,
          ),
        );
        await pumpApp(tester);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        addTearDown(mouse.removePointer);
        await mouse.addPointer(location: const Offset(400, 4));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        await tester.tap(find.byMaterialTooltip('Stay on top'));
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(Navigator)),
        );
        expect(
          calls.where((c) => c.method == 'setAlwaysOnTop').single.arguments,
          containsPair('isAlwaysOnTop', true),
        );
        expect(
          container.read(preferencesProvider).peek(PrefKeys.alwaysOnTop),
          isTrue,
          reason: 'saved, so the next launch restores it',
        );
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  });

  group('the theme follows the screen above the chain and the window below it', () {
    // The screens are 3x, like the test view's: 1200 x 2400 px is 400 x 800 dp.
    const phoneScreen = Size(1200, 2400);
    const tabletScreen = Size(1800, 2880); // 600 x 960 dp

    // The window is the test view's 800 x 600 dp, a tablet's, throughout.
    for (final (name, facts, screen, app, page)
        in <(String, DeviceFacts?, Size, DeviceClass, DeviceClass)>[
          (
            'a phone screen',
            null,
            phoneScreen,
            DeviceClass.phone,
            DeviceClass.tablet,
          ),
          (
            'a tablet screen',
            null,
            tabletScreen,
            DeviceClass.tablet,
            DeviceClass.tablet,
          ),
          (
            'a TV, whatever its screen',
            _tvFacts,
            phoneScreen,
            DeviceClass.tv,
            DeviceClass.tv,
          ),
          (
            'a desktop OS, whatever its screen',
            _desktopFacts,
            phoneScreen,
            DeviceClass.desktop,
            DeviceClass.desktop,
          ),
        ]) {
      testWidgets('$name: MaterialApp is $app and the page is $page', (
        tester,
      ) async {
        _setScreen(tester, screen);
        await pumpApp(tester, facts: facts);
        expect(
          [_appTokens(tester).device, _pageTokens(tester).device],
          [app, page],
        );
      });
    }

    testWidgets(
      'a window that changes class changes the tokens below the scope, and never builds MaterialApp again',
      (tester) async {
        await pumpApp(tester); // 800 x 600 dp: a tablet's window
        final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
        final tablet = Theme.of(tester.element(find.byType(Navigator)));
        expect(_pageTokens(tester).device, DeviceClass.tablet);

        // Still a tablet's window: the theme is the same object.
        tester.view.physicalSize = const Size(2700, 2100); // 900 x 700 dp
        addTearDown(tester.view.resetPhysicalSize);
        await tester.pump();
        expect(
          identical(Theme.of(tester.element(find.byType(Navigator))), tablet),
          isTrue,
        );

        // A phone's window: another class, below the scope.
        tester.view.physicalSize = const Size(1200, 2400); // 400 x 800 dp
        await tester.pump();
        expect(_pageTokens(tester).device, DeviceClass.phone);
        expect(
          identical(tester.widget<MaterialApp>(find.byType(MaterialApp)), app),
          isTrue,
          reason: 'resizing the window builds nothing above the chain',
        );
      },
    );
  });

  group('deviceClassFor', () {
    test('a TV is a TV, on any screen and whatever else the facts say', () {
      expect(
        deviceClassFor(_tvFacts, const _Screen(Size(3840, 2160), 2)),
        DeviceClass.tv,
      );
      expect(
        deviceClassFor(
          const DeviceFacts(
            isTv: true,
            isDesktopOs: true,
            osLowRamFlag: false,
            is32BitUserland: false,
            totalRamMb: 2048,
          ),
          const _Screen(Size(1080, 2400), 3),
        ),
        DeviceClass.tv,
      );
    });

    test('a desktop OS is a desktop, on any screen', () {
      expect(
        deviceClassFor(_desktopFacts, const _Screen(Size(1080, 1920), 3)),
        DeviceClass.desktop,
      );
      expect(
        deviceClassFor(_desktopFacts, const _Screen(Size(3840, 2160), 1)),
        DeviceClass.desktop,
      );
    });

    test('else the shortest side of the screen in dp is the line at 600', () {
      DeviceClass of(Size size, double ratio) => deviceClassFor(
        const DeviceFacts(
          isTv: false,
          isDesktopOs: false,
          osLowRamFlag: false,
          is32BitUserland: false,
          totalRamMb: 4096,
        ),
        _Screen(size, ratio),
      );
      expect(of(const Size(1198, 2400), 2), DeviceClass.phone); // 599 dp
      expect(of(const Size(1200, 2400), 2), DeviceClass.tablet); // 600 dp
      // The shortest side, whichever way the screen is held.
      expect(of(const Size(2400, 1198), 2), DeviceClass.phone);
      expect(of(const Size(2400, 1200), 2), DeviceClass.tablet);
      // In dp, not in pixels.
      expect(of(const Size(1200, 2400), 3), DeviceClass.phone); // 400 dp
      expect(of(const Size(1200, 2400), 1.5), DeviceClass.tablet); // 800 dp
    });

    // Backlog g28(5): one rule, the form factor's, so the screen's class and
    // the window's class cannot drift apart.
    test(
      "is the form factor's device for the screen in dp, whatever the facts",
      () {
        for (final facts in [_tvFacts, _desktopFacts, _phoneLikeFacts]) {
          for (final (size, ratio) in [
            (const Size(1080, 2400), 3.0),
            (const Size(1199, 2400), 2.0),
            (const Size(1200, 2400), 2.0),
            (const Size(2560, 1600), 2.0),
            (const Size(3840, 2160), 1.0),
          ]) {
            expect(
              deviceClassFor(facts, _Screen(size, ratio)),
              FormFactor.resolve(
                isTv: facts.isTv,
                isDesktopOs: facts.isDesktopOs,
                windowSize: size / ratio,
                hasPointer: false,
              ).device,
              reason: '$facts on $size at $ratio',
            );
          }
        }
      },
    );
  });

  // The final review's I1: v2's root watched deviceProfileProvider, which is
  // auto-dispose, for the whole session, and the player reads it once as it
  // opens. Start-up keeps it alive now.
  group("the player's device profile", () {
    testWidgets(
      'is resolved once the app has settled, and still when the player opens',
      (tester) async {
        await pumpApp(tester, realRouter: true);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(Navigator).first),
        );
        expect(container.read(deviceProfileProvider).hasValue, isTrue);
        unawaited(
          container
              .read(appRouterProvider)
              .push(
                kPlayerPath,
                extra: PlayerLaunch(
                  item: MultimediaItem(
                    title: 'Clip',
                    url: 'u',
                    posterUrl: '',
                    provider: 'X',
                  ),
                  videoUrl: 'v',
                ),
              ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(PlayerProbe), findsOneWidget);
        expect(
          container.read(deviceProfileProvider).hasValue,
          isTrue,
          reason: "what the player's initState reads",
        );
      },
    );
  });

  group('the providers start-up fills', () {
    test('the long-press timeout is null, the platform default, until start-up '
        'overrides it', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(systemLongPressTimeoutProvider), isNull);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(systemLongPressTimeoutProvider.exists), isTrue);
    });

    test('the memory-pressure observer is one object for the life of the '
        'container, whoever listens', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final observer = container.read(artworkMemoryPressureObserverProvider);
      // A provider that nothing listens to is disposed at the end of the turn
      // unless it is kept alive.
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(artworkMemoryPressureObserverProvider),
        same(observer),
      );
    });
  });

  group('appTestOverrides', () {
    testWidgets(
      'gives the app what start-up gives it: the import done, the language saved, a normal start, a phone',
      (tester) async {
        final container = ProviderContainer(
          overrides: await appTestOverrides(locale: const Locale('hi')),
        );
        addTearDown(container.dispose);
        final prefs = container.read(preferencesProvider);
        expect(
          [prefs.peek(PrefKeys.v2ImportVersion), prefs.peek(PrefKeys.language)],
          [1, 'hi'],
        );
        expect(
          container.read(safeStartDecisionProvider),
          same(SafeStartDecision.normal),
        );
        final facts = container.read(deviceFactsProvider);
        expect([facts.isTv, facts.isDesktopOs], [false, false]);
        expect(container.read(systemLongPressTimeoutProvider), isNull);
      },
    );

    testWidgets(
      "carries navigationOverrides() whole: the navigator is the router's, and the player-up signal is the router's playerPresenceProvider",
      (tester) async {
        await pumpApp(tester);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(Navigator)),
        );
        expect(
          container.read(appNavigatorProvider),
          isA<GoRouterAppNavigator>(),
        );
        expect(
          identical(
            container.read(playerUpProvider),
            container.read(playerPresenceProvider),
          ),
          isTrue,
        );
      },
    );

    // The final review's M5: the harness mirrors appOverrides.
    testWidgets(
      "mirrors appOverrides: the support folder, the diagnostics' crash store and the features' idle scheduler are there to read",
      (tester) async {
        await pumpApp(tester);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(Navigator)),
        );
        expect(container.read(appSupportDirectoryProvider), isA<Directory>());
        expect(
          identical(
            container.read(crashStoreProvider),
            container.read(appDiagnosticsProvider).crashStore,
          ),
          isTrue,
        );
        expect(
          identical(
            container.read(idleSchedulerProvider),
            container.read(appIdleSchedulerProvider),
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      'stands in for the platform: the network probe is the fake, and the '
      'image cache manager a real one over memory',
      (tester) async {
        await pumpApp(tester);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(Navigator)),
        );
        expect(
          container.read(networkCostProbeProvider),
          isA<FakeNetworkCostProbe>(),
        );
        final manager = container.read(skyImageCacheManagerProvider);
        expect(manager, isA<SkyImageCacheManager>());
        expect(manager.config.repo, isA<NonStoringObjectProvider>());
        expect(manager.config.fileSystem, isA<MemoryCacheSystem>());
      },
    );

    testWidgets('carries the facts and the long-press timeout it is given', (
      tester,
    ) async {
      final container = ProviderContainer(
        overrides: await appTestOverrides(
          facts: _tvFacts,
          longPressTimeout: const Duration(milliseconds: 650),
        ),
      );
      addTearDown(container.dispose);
      expect(container.read(deviceFactsProvider), _tvFacts);
      expect(
        container.read(systemLongPressTimeoutProvider),
        const Duration(milliseconds: 650),
      );
    });
  });
}
