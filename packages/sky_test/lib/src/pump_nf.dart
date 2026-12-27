import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FormFactorScope, InputModalityScope, nfAppShortcuts;

import 'form_factor_preset.dart';

/// Sizes the test view like [preset]: its physical size and its density.
///
/// Both go back to the view's defaults when the test ends.
void applyPreset(WidgetTester tester, FormFactorPreset preset) {
  final view = tester.view;
  view.physicalSize = preset.physicalSize;
  view.devicePixelRatio = preset.devicePixelRatio;
  addTearDown(view.resetPhysicalSize);
  addTearDown(view.resetDevicePixelRatio);
}

/// Pumps [child] as the home of an app laid out like [preset].
///
/// The test view takes the preset's size and density, and the app is a dark
/// [MaterialApp] unless [theme] says otherwise, under a [FormFactorScope] told
/// whether the preset is a TV or a desktop OS and a [Directionality] of
/// [textDirection]. Below those sits an [InputModalityScope] told whether the
/// preset is a TV, so a TV shows focus from the first frame and the other
/// presets hide it until a steering key. Inside it a [FocusEngine] sits above
/// the navigator, as in the app, so the arrows move between focus stops on
/// every route. [reduceMotion] turns the platform's Reduce Motion on or off,
/// and the other accessibility features stay as they are. The view and Reduce
/// Motion go back to their defaults when the test ends.
///
/// The preset's [FormFactorPreset.targetPlatform] is not applied:
/// `defaultTargetPlatform` stays flutter_test's own, Android, so a desktop
/// preset runs with Android's platform behaviours. The harness cannot set the
/// platform and put it back itself, because flutter_test checks that
/// `debugDefaultTargetPlatformOverride` is back to null right after the test's
/// body, before any tear-down runs. A test that needs the platform names it
/// with a `TargetPlatformVariant` (1E Ruling 50; 1E's d23).
///
/// [around] wraps the navigator, inside the [FocusEngine], for a harness that
/// puts scopes of its own where the app puts its own: it gets the navigator and
/// returns the widget that holds it. What it places is above every route, so a
/// route that is pushed sees it, as it would see a scope of the app's. Without
/// it the engine's child is the navigator.
///
/// [above] wraps the whole app, the [MaterialApp] included, for the scope that
/// the real app keeps at its root, a `ProviderScope` say: it gets the app and
/// returns the widget that holds it. A route that is pushed later is below it,
/// and so is everything [around] places. A scope that the page under test
/// brings itself, as the `home` of the app, would not be above a pushed route.
///
/// The app's shortcuts are `nfAppShortcuts()`, as the real app's are: an
/// activation key fires once, and its repeats activate nothing.
///
/// The Material and Widgets localizations are added after the
/// [localizationsDelegates], so a delegate that is given wins over them. So are
/// Cupertino's, because Flutter reports a [locale] that one of the app's
/// delegates lacks as an error, and its own Cupertino delegate has English
/// only. The app supports [supportedLocales], or only [locale] when that is
/// given, or else US English.
///
/// Every call starts from an empty tree: an empty widget is pumped first, so a
/// second call in one test gets a new tree, focus and focus memory. Flutter
/// drops an autofocus while its scope already has a focused child, and an
/// updated tree would keep the first call's focus.
///
/// An app whose pages come from a router is [pumpNfRouter]'s.
Future<void> pumpNf(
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
}) async {
  await _startFromAnEmptyTree(tester, preset, reduceMotion);
  final app = MaterialApp(
    debugShowCheckedModeBanner: false,
    shortcuts: nfAppShortcuts(),
    theme: _themeOrDark(theme),
    locale: locale,
    localizationsDelegates: _withMaterial(localizationsDelegates),
    supportedLocales: _localesOrEnglish(locale, supportedLocales),
    home: child,
    builder: _harnessChain(preset, textDirection, around),
  );
  await _mount(tester, app, above);
}

/// Pumps an app laid out like [preset] whose pages come from a router: the
/// harness of [pumpNf] around `MaterialApp.router`, with the same set-up and
/// the same builder chain.
///
/// Only the pages differ, so read [pumpNf] for the scopes the app has, for
/// [textDirection], [reduceMotion], [theme], [locale], [localizationsDelegates]
/// and [supportedLocales], and for what [above] and [around] are. The one
/// difference is that [around] gets the router's own widget, where [pumpNf]'s
/// gets the navigator: each inside the focus scope that Flutter puts around
/// the pages, which a router has too since Flutter 3.50 (#192601), as the
/// app's builder gets it. The app's shortcuts are `nfAppShortcuts()`, every
/// call starts from an empty tree, and the preset's platform is not applied,
/// as for [pumpNf].
///
/// [routerConfig] gives the router, as a `GoRouter` is one. It is called once
/// each time the app is mounted, and not again when what it read changes, with
/// a context below [above] and above the app, so it reads from [above] what the
/// real app reads from the scope at its root: the router comes from a provider
/// there. A restart (`WidgetTester.restartAndRestore`) mounts [above] and the
/// app again, so [routerConfig] is called again, and the router it gives is
/// built anew and handed the state that was saved, as the real app's is after a
/// restart.
///
/// That state is saved under [restorationScopeId], the app's, and a null one
/// saves none. [scrollBehavior] is the app's, and Material's when null.
Future<void> pumpNfRouter(
  WidgetTester tester,
  RouterConfig<Object> Function(BuildContext context) routerConfig, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection textDirection = TextDirection.ltr,
  bool reduceMotion = false,
  ThemeData? theme,
  Locale? locale,
  Iterable<LocalizationsDelegate<dynamic>> localizationsDelegates = const [],
  Iterable<Locale>? supportedLocales,
  String? restorationScopeId,
  ScrollBehavior? scrollBehavior,
  Widget Function(Widget app)? above,
  Widget Function(Widget navigator)? around,
}) async {
  await _startFromAnEmptyTree(tester, preset, reduceMotion);
  final app = _RouterApp(
    routerConfig: routerConfig,
    app: (config) => MaterialApp.router(
      debugShowCheckedModeBanner: false,
      shortcuts: nfAppShortcuts(),
      theme: _themeOrDark(theme),
      locale: locale,
      localizationsDelegates: _withMaterial(localizationsDelegates),
      supportedLocales: _localesOrEnglish(locale, supportedLocales),
      restorationScopeId: restorationScopeId,
      scrollBehavior: scrollBehavior,
      routerConfig: config,
      builder: _harnessChain(preset, textDirection, around),
    ),
  );
  await _mount(tester, app, above);
}

/// The app on the router that `routerConfig` gives, which it calls once for each
/// time it is mounted, with a context below whatever [pumpNfRouter]'s `above`
/// puts around it.
///
/// It is a State so that the call is once: a `Builder` would call it again
/// whenever a scope it read changed, and a router built again starts at its
/// first page, without the pages of the one it replaces. A restart mounts a new
/// State, so it still builds a new router, from the saved state.
class _RouterApp extends StatefulWidget {
  const _RouterApp({required this.routerConfig, required this.app});

  final RouterConfig<Object> Function(BuildContext context) routerConfig;

  /// The app, given the router's config.
  final Widget Function(RouterConfig<Object> config) app;

  @override
  State<_RouterApp> createState() => _RouterAppState();
}

class _RouterAppState extends State<_RouterApp> {
  /// Built when it is first read, in `build`, and not in `initState`, where a
  /// State may not depend on an inherited widget: `routerConfig` may look up a
  /// scope above, as the app's does to read its router from a provider.
  late final RouterConfig<Object> _config = widget.routerConfig(context);

  @override
  Widget build(BuildContext context) => widget.app(_config);
}

/// The set-up both harnesses start with: the view, Reduce Motion, and an empty
/// tree, so that a second call in one test gets a new tree, focus and focus
/// memory.
Future<void> _startFromAnEmptyTree(
  WidgetTester tester,
  FormFactorPreset preset,
  bool reduceMotion,
) async {
  applyPreset(tester, preset);
  _setReduceMotion(tester, reduceMotion);
  await tester.pumpWidget(const SizedBox.shrink());
}

/// Puts [app] in the tree, inside what [above] makes of it, and draws the
/// frame that the first one asks for.
Future<void> _mount(
  WidgetTester tester,
  Widget app,
  Widget Function(Widget app)? above,
) async {
  await tester.pumpWidget(above?.call(app) ?? app);
  await tester.pump();
}

/// The dark theme, unless the test gives one.
ThemeData _themeOrDark(ThemeData? theme) =>
    theme ?? ThemeData(brightness: Brightness.dark);

/// [given] and then the Material, Widgets and Cupertino localizations, so a
/// delegate that is given wins over them. Cupertino's are there because Flutter
/// reports a locale that one of the app's delegates lacks as an error, and its
/// own Cupertino delegate has English only.
List<LocalizationsDelegate<dynamic>> _withMaterial(
  Iterable<LocalizationsDelegate<dynamic>> given,
) => [...given, ...GlobalMaterialLocalizations.delegates];

/// [supported], or only [locale] when it is given, or else US English.
Iterable<Locale> _localesOrEnglish(
  Locale? locale,
  Iterable<Locale>? supported,
) => supported ?? [locale ?? const Locale('en', 'US')];

/// The scopes both harnesses put around the navigator, as `MaterialApp`'s
/// `builder`: the form factor, the text direction, the input modality and the
/// focus engine, with [around] between the engine and the navigator.
TransitionBuilder _harnessChain(
  FormFactorPreset preset,
  TextDirection textDirection,
  Widget Function(Widget navigator)? around,
) =>
    (context, navigator) => FormFactorScope(
      isTv: preset.isTv,
      isDesktopOs: preset.isDesktopOs,
      child: Directionality(
        textDirection: textDirection,
        child: InputModalityScope(
          television: preset.isTv,
          child: FocusEngine(child: around?.call(navigator!) ?? navigator!),
        ),
      ),
    );

/// Turns Reduce Motion on or off for the test and clears the change when the
/// test ends.
///
/// Android reports it as `disableAnimations`, which `MediaQuery` reads, and iOS
/// as `reduceMotion`, so both are set. Every other feature is copied from what
/// the platform reports now: a fake that started from nothing would also turn
/// off auto-play and announcements, which are on by default.
void _setReduceMotion(WidgetTester tester, bool on) {
  final now = tester.platformDispatcher.accessibilityFeatures;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(
        accessibleNavigation: now.accessibleNavigation,
        invertColors: now.invertColors,
        boldText: now.boldText,
        highContrast: now.highContrast,
        onOffSwitchLabels: now.onOffSwitchLabels,
        supportsAnnounce: now.supportsAnnounce,
        autoPlayAnimatedImages: now.autoPlayAnimatedImages,
        autoPlayVideos: now.autoPlayVideos,
        deterministicCursor: now.deterministicCursor,
        disableAnimations: on,
        reduceMotion: on,
      );
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}
