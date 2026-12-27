import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show SynchronousFuture, TargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

/// A way into the harness: `pumpNf`, or `pumpNfRouter` over a router whose only
/// page is the child. The harness's set-up and builder chain are the same for
/// both, so the tests of them run once for each.
typedef _Pump = Future<void> Function(
  WidgetTester tester,
  Widget child, {
  FormFactorPreset preset,
  TextDirection textDirection,
  bool reduceMotion,
  ThemeData? theme,
  Locale? locale,
  Iterable<LocalizationsDelegate<dynamic>> localizationsDelegates,
  Iterable<Locale>? supportedLocales,
  Widget Function(Widget app)? above,
  Widget Function(Widget navigator)? around,
});

/// `pumpNfRouter` over a router whose page, at every location, is [child].
Future<void> _viaRouter(
  WidgetTester tester,
  Widget child, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection textDirection = TextDirection.ltr,
  bool reduceMotion = false,
  ThemeData? theme,
  Locale? locale,
  Iterable<LocalizationsDelegate<dynamic>> localizationsDelegates = const [],
  Iterable<Locale>? supportedLocales,
  Widget Function(Widget app)? above,
  Widget Function(Widget navigator)? around,
}) => pumpNfRouter(
  tester,
  _only(child),
  preset: preset,
  textDirection: textDirection,
  reduceMotion: reduceMotion,
  theme: theme,
  locale: locale,
  localizationsDelegates: localizationsDelegates,
  supportedLocales: supportedLocales,
  above: above,
  around: around,
);

/// The ways into the harness, each with the widget its app puts the pages in:
/// the `Navigator` of a `MaterialApp`, or the `Router` of a `MaterialApp.router`.
final _ways = <String, ({_Pump pump, Type inner})>{
  'pumpNf': (pump: pumpNf, inner: Navigator),
  'pumpNfRouter': (pump: _viaRouter, inner: Router<Object>),
};

void main() {
  // The presets and applyPreset need no app.
  test('the TV preset is a 1920 × 1080 panel at density 2', () {
    expect(FormFactorPreset.tv.physicalSize, const Size(1920, 1080));
    expect(FormFactorPreset.tv.devicePixelRatio, 2);
  });
  test('each preset names the device class FormFactor.resolve gives it', () {
    for (final p in FormFactorPreset.values) {
      expect(
        p.device,
        FormFactor.resolve(
          isTv: p.isTv,
          isDesktopOs: p.isDesktopOs,
          windowSize: p.logicalSize,
          hasPointer: p.hasPointer,
        ).device,
        reason: p.name,
      );
    }
    expect(
      [
        FormFactorPreset.tabletPortrait.device,
        FormFactorPreset.desktopNarrow.device,
        FormFactorPreset.tv.hasPointer,
      ],
      [DeviceClass.tablet, DeviceClass.desktop, false],
    );
  });
  testWidgets('applyPreset sets the view for the test', (tester) async {
    applyPreset(tester, FormFactorPreset.tv);
    expect(
      [tester.view.physicalSize, tester.view.devicePixelRatio],
      [const Size(1920, 1080), 2.0],
    );
  });
  test('the presets are the contract sizes, densities and platforms', () {
    // The table is data, one preset to a line. `dart format` would break every
    // row into several.
    // dart format off
    const android = TargetPlatform.android, linux = TargetPlatform.linux;
    final table = {
      FormFactorPreset.phonePortrait: (const Size(390, 844), 3.0, const Size(1170, 2532), android, false, false),
      FormFactorPreset.phoneLandscape: (const Size(844, 390), 3.0, const Size(2532, 1170), android, false, false),
      FormFactorPreset.tabletPortrait: (const Size(834, 1194), 2.0, const Size(1668, 2388), android, false, false),
      FormFactorPreset.tabletLandscape: (const Size(1194, 834), 2.0, const Size(2388, 1668), android, false, false),
      FormFactorPreset.desktop: (const Size(1440, 900), 1.0, const Size(1440, 900), linux, false, true),
      FormFactorPreset.desktopNarrow: (const Size(500, 700), 1.0, const Size(500, 700), linux, false, true),
      FormFactorPreset.tv: (const Size(960, 540), 2.0, const Size(1920, 1080), android, true, false),
    };
    // dart format on
    expect({
      for (final p in FormFactorPreset.values)
        p: (
          p.logicalSize,
          p.devicePixelRatio,
          p.physicalSize,
          p.targetPlatform,
          p.isTv,
          p.isDesktopOs,
        ),
    }, table);
    expect(FormFactorPreset.values.where((p) => p.hasPointer), [
      FormFactorPreset.desktop,
      FormFactorPreset.desktopNarrow,
    ]);
  });

  // What pumpNf and pumpNfRouter share, the set-up and the builder chain, once
  // for each of them. Only the widget that holds the pages differs: `inner`.
  for (final way in _ways.entries) {
    group(way.key, () {
      final pump = way.value.pump;
      final inner = way.value.inner;
      testWidgets('each preset lays out at its logical size with its chrome', (
        tester,
      ) async {
        const chrome = {
          FormFactorPreset.phonePortrait: NavChrome.bottomPill,
          FormFactorPreset.phoneLandscape: NavChrome.landscapeTopPill,
          FormFactorPreset.tabletPortrait: NavChrome.iconTopPill,
          FormFactorPreset.tabletLandscape: NavChrome.iconTopPill,
          FormFactorPreset.desktop: NavChrome.labelledTopPill,
          FormFactorPreset.desktopNarrow: NavChrome.bottomPill,
          FormFactorPreset.tv: NavChrome.tvRail,
        };
        for (final preset in FormFactorPreset.values) {
          late FormFactor ff;
          late Size size;
          await pump(
            tester,
            Builder(
              builder: (c) {
                ff = FormFactor.of(c);
                size = MediaQuery.sizeOf(c);
                return const SizedBox();
              },
            ),
            preset: preset,
          );
          expect(size, preset.logicalSize, reason: preset.name);
          expect(ff.navChrome, chrome[preset], reason: preset.name);
        }
      });

      testWidgets('right-to-left and Reduce Motion reach the child', (
        tester,
      ) async {
        late BuildContext ctx;
        await pump(
          tester,
          Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
          textDirection: TextDirection.rtl,
          reduceMotion: true,
        );
        expect(Directionality.of(ctx), TextDirection.rtl);
        expect(MediaQuery.disableAnimationsOf(ctx), isTrue);
      });

      testWidgets(
        'the scope gets the device class and the pointer of each preset',
        (tester) async {
          for (final preset in FormFactorPreset.values) {
            await pump(tester, const _Spy(), preset: preset);
            final ff = FormFactor.of(_Spy.context);
            expect(ff.device, preset.device, reason: preset.name);
            expect(ff.hasPointer, preset.hasPointer, reason: preset.name);
          }
        },
      );

      testWidgets(
        'the input scope is told whether the preset is a TV, so only a TV shows focus from the first frame',
        (tester) async {
          for (final preset in FormFactorPreset.values) {
            await pump(tester, const _Spy(), preset: preset);
            final modality = InputModality.of(_Spy.context);
            expect(modality.television, preset.isTv, reason: preset.name);
            expect(modality.focusVisible, preset.isTv, reason: preset.name);
            expect(
              FocusManager.instance.highlightStrategy,
              preset.isTv
                  ? FocusHighlightStrategy.alwaysTraditional
                  : FocusHighlightStrategy.alwaysTouch,
              reason: preset.name,
            );
          }
        },
      );

      testWidgets(
        'the input scope sits below the harness Directionality and the form factor scope',
        (tester) async {
          await pump(tester, const _Spy(), textDirection: TextDirection.rtl);
          final scope = tester.element(find.byType(InputModalityScope));
          // The locale is English, which is left to right: only the harness's own
          // Directionality says right to left.
          expect(Directionality.of(scope), TextDirection.rtl);
          expect(FormFactor.maybeOf(scope), isNotNull);
        },
      );

      testWidgets(
        'a focus engine sits inside the input scope, above the navigator, so the child has one',
        (tester) async {
          await pump(tester, const _Spy());
          expect(
            find.descendant(
              of: find.byType(InputModalityScope),
              matching: find.byType(FocusEngine),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byType(FocusEngine),
              matching: find.byType(inner),
            ),
            findsOneWidget,
          );
          expect(FocusEngine.of(_Spy.context), isA<FocusEngineController>());
        },
      );

      testWidgets(
        'around wraps the navigator inside the focus engine, so a route pushed under it sees its scope',
        (tester) async {
          await pump(
            tester,
            const _Spy(),
            around: (navigator) => _Scope(name: 'around', child: navigator),
          );
          expect(
            _Scope.nameOf(_Spy.context),
            'around',
            reason: 'the home route',
          );
          late BuildContext pushed;
          unawaited(
            Navigator.of(_Spy.context).push(
              MaterialPageRoute<void>(
                builder: (context) {
                  pushed = context;
                  return const SizedBox();
                },
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(_Scope.nameOf(pushed), 'around', reason: 'a pushed route');
          expect(
            find.ancestor(
              of: find.byType(_Scope),
              matching: find.byType(FocusEngine),
            ),
            findsOneWidget,
            reason: 'inside the focus engine',
          );
          expect(
            find.descendant(
              of: find.byType(_Scope),
              matching: find.byType(inner),
            ),
            findsOneWidget,
            reason: 'around the navigator',
          );
        },
      );

      testWidgets(
        'above wraps the whole app, so the home route and a pushed route both see its scope',
        (tester) async {
          await pump(
            tester,
            const _Spy(),
            above: (app) => _Scope(name: 'above', child: app),
          );
          expect(
            _Scope.nameOf(_Spy.context),
            'above',
            reason: 'the home route',
          );
          late BuildContext pushed;
          unawaited(
            Navigator.of(_Spy.context).push(
              MaterialPageRoute<void>(
                builder: (context) {
                  pushed = context;
                  return const SizedBox();
                },
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(_Scope.nameOf(pushed), 'above', reason: 'a pushed route');
          expect(
            find.descendant(
              of: find.byType(_Scope),
              matching: find.byType(MaterialApp),
            ),
            findsOneWidget,
            reason: 'above the app, as a ProviderScope is above it in the app',
          );
        },
      );

      testWidgets(
        'above is outside the focus engine and around inside it, and both reach a pushed route',
        (tester) async {
          await pump(
            tester,
            const _Spy(),
            above: (app) => _Scope(name: 'above', child: app),
            around: (navigator) => _Inner(child: navigator),
          );
          expect(
            find.ancestor(
              of: find.byType(FocusEngine),
              matching: find.byType(_Scope),
            ),
            findsOneWidget,
          );
          expect(
            find.ancestor(
              of: find.byType(_Inner),
              matching: find.byType(FocusEngine),
            ),
            findsOneWidget,
          );
          late BuildContext pushed;
          unawaited(
            Navigator.of(_Spy.context).push(
              MaterialPageRoute<void>(
                builder: (context) {
                  pushed = context;
                  return const SizedBox();
                },
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(_Scope.nameOf(pushed), 'above');
          expect(
            pushed.findAncestorWidgetOfExactType<_Inner>(),
            isNotNull,
            reason: 'around',
          );
        },
      );

      testWidgets(
        'the work a first frame leaves for the next is drawn when it returns',
        (tester) async {
          await pump(tester, const _SettlesAfterOneFrame());
          expect(_SettlesAfterOneFrame.builds, 2);
        },
      );

      testWidgets(
        'the view and Reduce Motion are put back when the test ends',
        (tester) async {
          (Size, double, bool) now() => (
            tester.view.physicalSize,
            tester.view.devicePixelRatio,
            tester.platformDispatcher.accessibilityFeatures.disableAnimations,
          );
          final before = now();
          // Tear-downs run last-in first-out, so this one runs after pumpNf's own.
          addTearDown(() => expect(now(), before));
          await pump(
            tester,
            const SizedBox(),
            preset: FormFactorPreset.tv,
            reduceMotion: true,
          );
          expect(now(), isNot(before));
        },
      );

      testWidgets(
        'each call decides Reduce Motion afresh, as both platform flags',
        (tester) async {
          (bool, bool) motion() => (
            MediaQuery.disableAnimationsOf(_Spy.context),
            tester.platformDispatcher.accessibilityFeatures.reduceMotion,
          );
          await pump(tester, const _Spy(), reduceMotion: true);
          expect(motion(), (true, true));
          await pump(tester, const _Spy());
          expect(motion(), (false, false));
        },
      );

      testWidgets(
        'Reduce Motion leaves every other accessibility feature as it was',
        (tester) async {
          (bool, bool, bool, bool, bool) others() {
            final f = tester.platformDispatcher.accessibilityFeatures;
            return (
              f.supportsAnnounce,
              f.autoPlayAnimatedImages,
              f.autoPlayVideos,
              f.boldText,
              f.highContrast,
            );
          }

          final platform = others();
          await pump(tester, const _Spy(), reduceMotion: true);
          expect(others(), platform, reason: 'as the platform reports them');
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(
                boldText: true,
                highContrast: true,
              );
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
          await pump(tester, const _Spy(), reduceMotion: true);
          expect(others(), (
            false,
            false,
            false,
            true,
            true,
          ), reason: 'as the test faked them');
        },
      );

      testWidgets(
        'without arguments the app is left to right, dark and in English, and shows no debug banner',
        (tester) async {
          await pump(tester, const _Spy());
          final context = _Spy.context;
          expect(Directionality.of(context), TextDirection.ltr);
          expect(Theme.of(context).brightness, Brightness.dark);
          expect(Localizations.localeOf(context).languageCode, 'en');
          expect(MediaQuery.disableAnimationsOf(context), isFalse);
          expect(find.byType(CheckedModeBanner), findsNothing);
        },
      );

      testWidgets('a given theme replaces the dark default', (tester) async {
        await pump(
          tester,
          const _Spy(),
          theme: ThemeData(brightness: Brightness.light),
        );
        expect(Theme.of(_Spy.context).brightness, Brightness.light);
      });

      testWidgets(
        'a locale other than English gets its own Material and Widgets localizations',
        (tester) async {
          await pump(tester, const _Spy(), locale: const Locale('ar'));
          final context = _Spy.context;
          expect(Localizations.localeOf(context), const Locale('ar'));
          expect(
            WidgetsLocalizations.of(context).textDirection,
            TextDirection.rtl,
            reason: 'the Widgets delegate has Arabic',
          );
          expect(
            MaterialLocalizations.of(context).okButtonLabel,
            isNot('OK'),
            reason: 'the Material delegate has Arabic',
          );
        },
      );

      testWidgets('a locale is picked from the supportedLocales it is in', (
        tester,
      ) async {
        await pump(
          tester,
          const _Spy(),
          locale: const Locale('hi'),
          supportedLocales: const [Locale('en'), Locale('hi')],
        );
        expect(Localizations.localeOf(_Spy.context), const Locale('hi'));
      });

      testWidgets(
        'supportedLocales is passed through, so a locale outside it is not used',
        (tester) async {
          await pump(
            tester,
            const _Spy(),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('en')],
          );
          expect(Localizations.localeOf(_Spy.context), const Locale('en'));
        },
      );

      testWidgets('given delegates are kept, and win over the Material ones', (
        tester,
      ) async {
        await pump(
          tester,
          const _Spy(),
          localizationsDelegates: const [
            _GreetingDelegate(),
            _MarkedMaterialDelegate(),
          ],
        );
        final context = _Spy.context;
        expect(Localizations.of<_Greeting>(context, _Greeting), isNotNull);
        expect(MaterialLocalizations.of(context).okButtonLabel, 'marked');
        expect(WidgetsLocalizations.of(context), isNotNull);
      });

      testWidgets(
        'the app fires an activation key once: its shortcuts do not repeat',
        (tester) async {
          await pump(tester, const SizedBox());
          final shortcuts = tester
              .widget<MaterialApp>(find.byType(MaterialApp))
              .shortcuts;
          expect(shortcuts, isNotNull, reason: 'the app has its own shortcuts');
          final activation = [
            for (final activator in shortcuts!.keys)
              if (activator is SingleActivator &&
                  isActivationKey(activator.trigger))
                activator,
          ];
          expect(activation, isNotEmpty);
          expect(
            activation.where((activator) => activator.includeRepeats),
            isEmpty,
            reason: 'every one of them fires on the key going down only',
          );
          // The rest of the framework's own stay as they are: Tab and the arrows
          // keep repeating.
          expect(
            shortcuts.keys
                .whereType<SingleActivator>()
                .where(
                  (activator) => activator.trigger == LogicalKeyboardKey.tab,
                )
                .map((activator) => activator.includeRepeats),
            everyElement(isTrue),
          );
        },
      );
    });
  }

  // A second call starts from a fresh tree. pumpNfRouter's test of it needs one
  // router and one navigator for both calls, so it is with the router's below.
  group('pumpNf', () {
    testWidgets(
      'a second call starts from a fresh tree, so its autofocus takes effect',
      (tester) async {
        final first = FocusNode(), second = FocusNode();
        addTearDown(first.dispose);
        addTearDown(second.dispose);
        await pumpNf(
          tester,
          Focus(focusNode: first, autofocus: true, child: const SizedBox()),
        );
        expect(first.hasPrimaryFocus, isTrue);
        await pumpNf(
          tester,
          Focus(focusNode: second, autofocus: true, child: const SizedBox()),
        );
        expect(second.hasPrimaryFocus, isTrue);
        expect(first.hasFocus, isFalse);
      },
    );
  });

  // What only pumpNfRouter has: where `routerConfig` is called and for how long,
  // a restart, and the router's own settings. The router is one of Flutter's own
  // (sky_test does not depend on go_router).
  group('pumpNfRouter', () {
    testWidgets(
      'routerConfig is called once, below above and above the app, so it can read what above puts there',
      (tester) async {
        final calls = <(String?, bool)>[];
        RouterConfig<Object> config(BuildContext context) {
          calls.add((
            _Scope.nameOf(context),
            context.findAncestorWidgetOfExactType<MaterialApp>() != null,
          ));
          return _Locations((_) => const _Spy()).config;
        }

        await pumpNfRouter(
          tester,
          config,
          above: (app) => _Scope(name: 'above', child: app),
        );
        expect(calls, [('above', false)]);
        await pumpNfRouter(tester, config);
        expect(calls, [('above', false), (null, false)], reason: 'no above');
      },
    );

    testWidgets(
      'routerConfig is built once for each mount: a change in what it read builds no other router',
      (tester) async {
        final routers = <_Locations>[];
        final scope = ValueNotifier<String>('one');
        addTearDown(scope.dispose);
        await pumpNfRouter(
          tester,
          (context) {
            // Reading the scope makes the app depend on it.
            _Scope.nameOf(context);
            final router = _Locations((location) => Text(location));
            routers.add(router);
            return router.config;
          },
          above: (app) => ValueListenableBuilder<String>(
            valueListenable: scope,
            builder: (_, name, _) => _Scope(name: name, child: app),
          ),
        );
        routers.single.go('/deep');
        await tester.pumpAndSettle();
        expect(find.text('/deep'), findsOneWidget);

        scope.value = 'two';
        await tester.pumpAndSettle();
        expect(routers, hasLength(1), reason: 'the one router of this mount');
        expect(routers.single.location, '/deep');
        expect(find.text('/deep'), findsOneWidget);
      },
    );

    testWidgets(
      'a resize of the view reaches the page, which is kept, and does not call routerConfig again',
      (tester) async {
        var calls = 0;
        await pumpNfRouter(tester, (_) {
          calls++;
          return _Locations((_) => const _Spy()).config;
        });
        final page = tester.element(find.byType(_Spy));
        expect(
          MediaQuery.sizeOf(page),
          FormFactorPreset.phonePortrait.logicalSize,
        );

        // A window dragged across a breakpoint.
        applyPreset(tester, FormFactorPreset.desktop);
        await tester.pumpAndSettle();
        expect(MediaQuery.sizeOf(page), FormFactorPreset.desktop.logicalSize);
        expect(
          tester.element(find.byType(_Spy)),
          same(page),
          reason: 'the page is kept',
        );
        expect(calls, 1, reason: 'a router built again would lose its pages');
      },
    );

    testWidgets(
      'a restart mounts above again, and routerConfig builds a new router from the saved state',
      (tester) async {
        final routers = <_Locations>[];
        final scopes = <String?>[];
        await pumpNfRouter(
          tester,
          (context) {
            scopes.add(_Scope.nameOf(context));
            final router = _Locations((location) => Text(location));
            routers.add(router);
            return router.config;
          },
          restorationScopeId: 'app',
          above: (app) => _Scope(name: 'above', child: app),
        );
        expect(find.text('/'), findsOneWidget);
        routers.single.go('/other');
        await tester.pumpAndSettle();
        expect(find.text('/other'), findsOneWidget);

        await tester.restartAndRestore();
        expect(routers, hasLength(2), reason: 'routerConfig ran again');
        expect(routers.last, isNot(same(routers.first)));
        expect(scopes, [
          'above',
          'above',
        ], reason: 'below the above that was mounted again');
        expect(
          routers.last.location,
          '/other',
          reason: 'the new router was given the saved location',
        );
        expect(find.text('/other'), findsOneWidget);
        expect(find.text('/'), findsNothing);
      },
    );

    testWidgets(
      'scrollBehavior reaches the pages, and Material\'s is the default',
      (tester) async {
        await pumpNfRouter(tester, _only(const _Spy()));
        expect(
          ScrollConfiguration.of(_Spy.context),
          isA<MaterialScrollBehavior>(),
        );
        await pumpNfRouter(
          tester,
          _only(const _Spy()),
          scrollBehavior: const _MarkedScrollBehavior(),
        );
        expect(
          ScrollConfiguration.of(_Spy.context),
          isA<_MarkedScrollBehavior>(),
        );
      },
    );

    testWidgets(
      'a second call starts from a fresh tree, so its autofocus takes effect',
      (tester) async {
        final first = FocusNode(), second = FocusNode();
        addTearDown(first.dispose);
        addTearDown(second.dispose);
        // One router serves both calls, with the same navigator: only the empty
        // tree between the calls keeps the second from updating the first's
        // page in place, where its autofocus would be dropped.
        var page = Focus(
          focusNode: first,
          autofocus: true,
          child: const SizedBox(),
        );
        final router = _Locations((_) => page);
        await pumpNfRouter(tester, (_) => router.config);
        expect(first.hasPrimaryFocus, isTrue);
        page = Focus(
          focusNode: second,
          autofocus: true,
          child: const SizedBox(),
        );
        await pumpNfRouter(tester, (_) => router.config);
        expect(second.hasPrimaryFocus, isTrue);
        expect(first.hasFocus, isFalse);
      },
    );

    // Since Flutter 3.50 the app puts a router, as it always put a navigator,
    // inside a focus scope of its own that takes focus as the app starts, and
    // hands its builder that scope (#192601).
    testWidgets(
      'around gets the router widget that shows the pages, inside the focus scope of the pages',
      (tester) async {
        Widget? given;
        await pumpNfRouter(
          tester,
          _only(const _Spy()),
          around: (navigator) {
            given = navigator;
            return navigator;
          },
        );
        expect(
          given,
          isA<FocusScope>()
              .having((scope) => scope.autofocus, 'autofocus', isTrue)
              .having((scope) => scope.child, 'child', isA<Router<Object>>()),
        );
      },
    );
  });
}

/// The `routerConfig` of a router whose page, at every location, is [page].
RouterConfig<Object> Function(BuildContext context) _only(Widget page) =>
    (_) => _Locations((_) => page).config;

/// A router of Flutter's own, for testing the harness without go_router: its
/// location is a string, and [pageFor] builds the page that shows it.
///
/// It disposes itself when the test ends.
class _Locations extends RouterDelegate<String>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<String> {
  _Locations(this.pageFor) {
    addTearDown(dispose);
  }

  final Widget Function(String location) pageFor;

  String _location = '/';

  /// The location that is showing.
  String get location => _location;

  /// What `pumpNfRouter` takes: this delegate with the parser and the provider
  /// that make it a router, starting at `/`.
  late final RouterConfig<Object> config = RouterConfig<String>(
    routerDelegate: this,
    routeInformationParser: const _LocationParser(),
    routeInformationProvider: PlatformRouteInformationProvider(
      initialRouteInformation: RouteInformation(uri: Uri.parse(_location)),
    ),
    backButtonDispatcher: RootBackButtonDispatcher(),
  );

  /// Shows [location], as a call to `go` does.
  void go(String location) {
    _location = location;
    notifyListeners();
  }

  @override
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  String get currentConfiguration => _location;

  @override
  Future<void> setNewRoutePath(String configuration) {
    _location = configuration;
    return SynchronousFuture<void>(null);
  }

  @override
  Widget build(BuildContext context) => Navigator(
    key: navigatorKey,
    pages: [
      MaterialPage<void>(
        key: ValueKey<String>(_location),
        child: pageFor(_location),
      ),
    ],
    onDidRemovePage: (_) {},
  );
}

/// Reads a route's location as the string it is.
class _LocationParser extends RouteInformationParser<String> {
  const _LocationParser();

  @override
  Future<String> parseRouteInformation(RouteInformation routeInformation) =>
      SynchronousFuture<String>(routeInformation.uri.toString());

  @override
  RouteInformation? restoreRouteInformation(String configuration) =>
      RouteInformation(uri: Uri.parse(configuration));
}

/// A scroll behavior that is not Material's, to tell it was the one passed.
class _MarkedScrollBehavior extends ScrollBehavior {
  const _MarkedScrollBehavior();
}

/// A child that keeps the context it is built with.
class _Spy extends StatelessWidget {
  const _Spy();

  static late BuildContext context;

  @override
  Widget build(BuildContext context) {
    _Spy.context = context;
    return const SizedBox();
  }
}

/// A scope that a test puts above the navigator through `around`.
class _Scope extends InheritedWidget {
  const _Scope({required this.name, required super.child});

  final String name;

  static String? nameOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_Scope>()?.name;

  @override
  bool updateShouldNotify(_Scope old) => name != old.name;
}

/// A widget that a test puts around the navigator, to tell where it sits.
class _Inner extends StatelessWidget {
  const _Inner({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// A child that asks for one more frame after its first.
class _SettlesAfterOneFrame extends StatefulWidget {
  const _SettlesAfterOneFrame();

  static int builds = 0;

  @override
  State<_SettlesAfterOneFrame> createState() => _SettlesAfterOneFrameState();
}

class _SettlesAfterOneFrameState extends State<_SettlesAfterOneFrame> {
  bool _settled = false;

  @override
  void initState() {
    super.initState();
    _SettlesAfterOneFrame.builds = 0;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => setState(() => _settled = true),
    );
  }

  @override
  Widget build(BuildContext context) {
    _SettlesAfterOneFrame.builds++;
    return SizedBox(width: _settled ? 2 : 1);
  }
}

class _Greeting {
  const _Greeting();
}

class _GreetingDelegate extends LocalizationsDelegate<_Greeting> {
  const _GreetingDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<_Greeting> load(Locale locale) =>
      SynchronousFuture<_Greeting>(const _Greeting());

  @override
  bool shouldReload(_GreetingDelegate old) => false;
}

/// Material localizations that Flutter's own would not give, to tell which
/// delegate won.
class _MarkedMaterialLocalizations extends DefaultMaterialLocalizations {
  const _MarkedMaterialLocalizations();

  @override
  String get okButtonLabel => 'marked';
}

class _MarkedMaterialDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _MarkedMaterialDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture<MaterialLocalizations>(
        const _MarkedMaterialLocalizations(),
      );

  @override
  bool shouldReload(_MarkedMaterialDelegate old) => false;
}
