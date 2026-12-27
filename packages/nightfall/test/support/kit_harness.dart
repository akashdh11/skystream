import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

/// The page a kit widget sits on: the app's base colour.
const Color _page = Color(0xFF000000);

/// Pumps [child] as the home of a Nightfall app laid out like [preset]: the
/// kit's own harness, `pumpNf` plus the scopes the real app puts around its
/// navigator.
///
/// The app is themed with `NfTheme.build` for the preset's device class. Its
/// navigator is inside a `ScrollConfiguration` of [NfScrollBehavior] and an
/// [NfTextScaling], and [around], when given, is inside those. A scope that
/// [around] places is above every route, so a route that is pushed sees it:
/// 1F's `NfArtworkScope` goes there.
///
/// The page is a plain black `ColoredBox` and not a `Material`: a kit widget
/// that needs a `Material` provides its own, as it must in the app (1D-8).
/// [child] is laid out with the whole window as its constraints, so a test
/// that wants a control at its own size wraps it in a `Center`.
///
/// [direction] is the text direction, [reduceMotion] turns the platform's
/// Reduce Motion on, and [textScale] is the font size the system reports. A TV
/// ignores it and any other device follows it up to 200 %, as in the app. The
/// scale goes back to the platform's when the test ends, as the view and
/// Reduce Motion do.
///
/// Every call starts from an empty tree, with the app's shortcuts
/// (`nfAppShortcuts()`), both Reduce Motion flags set and the localizations
/// added, because it is `pumpNf` underneath (1D Rulings 1, 8 and 13).
///
/// Like `pumpNf`, it does not apply `preset.targetPlatform`, so a test of
/// platform behaviour adds
/// `variant: TargetPlatformVariant.only(preset.targetPlatform)`.
///
/// On a phone or a tablet preset focus stays hidden until a steering key
/// (1D-3), so a test of a ring sends an arrow first, or uses the desktop or the
/// TV preset with a key.
Future<void> pumpKit(
  WidgetTester tester,
  Widget child, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
  bool reduceMotion = false,
  double textScale = 1.0,
  Widget Function(Widget navigator)? around,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await pumpNf(
    tester,
    ColoredBox(color: _page, child: child),
    preset: preset,
    textDirection: direction,
    reduceMotion: reduceMotion,
    theme: NfTheme.build(device: preset.device),
    around: (navigator) => ScrollConfiguration(
      behavior: const NfScrollBehavior(),
      child: NfTextScaling(child: around?.call(navigator) ?? navigator),
    ),
  );
}

/// Turns the platform's Reduce Motion [on] or off in the middle of a test, as
/// [pumpKit] sets it at its start, and leaves the other features as they are.
///
/// Android reports Reduce Motion as `disableAnimations` and iOS as
/// `reduceMotion`, so both are set. The features go back to the platform's
/// when the test ends. The kit's tests share this one (plan 3C, Ruling 3C-67);
/// `sky_test`'s `pumpNf` keeps a private one of its own.
void setReduceMotion(WidgetTester tester, bool on) {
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

/// How long a golden waits after the specimen's first frame before it takes the
/// picture, in fake time (1C Ruling 56).
const Duration _goldenSettle = Duration(milliseconds: 500);

/// The length of the frames that [_goldenSettle] passes in.
const Duration _settleFrame = Duration(milliseconds: 50);

/// Pumps [specimen] as [kitGolden] draws it, and returns the finder of what a
/// golden compares: a `RepaintBoundary` around it.
///
/// The specimen is drawn at its own size, in the middle of the page, over the
/// page's black. A transparent `Material` sits between them, as the app's own
/// page gives every screen one, so a bare `Text` is set in the theme's text
/// style and not in the debug style that a `WidgetsApp` uses where there is no
/// `Material`: a double yellow underline.
///
/// The picture is of the specimen 500 ms of fake time after its first frame
/// (1C Ruling 56). An entrance animation has finished by then: a focus ring has
/// grown in its 150 ms, and a section has faded in. A looping animation, such as
/// a spinner, stands at the angle it has after exactly that long, which is the
/// same on every run because the time is fake. The time passes in ten frames of
/// 50 ms and not in one, so an animation that starts a frame or two after the
/// first, as a reveal does when its content arrives, finishes too.
Future<Finder> pumpSpecimen(
  WidgetTester tester,
  Widget specimen, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection direction = TextDirection.ltr,
}) async {
  final shot = GlobalKey();
  await pumpKit(
    tester,
    Center(
      child: RepaintBoundary(
        key: shot,
        child: ColoredBox(
          color: _page,
          child: Material(type: MaterialType.transparency, child: specimen),
        ),
      ),
    ),
    preset: preset,
    direction: direction,
  );
  final frames = _goldenSettle.inMilliseconds ~/ _settleFrame.inMilliseconds;
  for (var frame = 0; frame < frames; frame++) {
    await tester.pump(_settleFrame);
  }
  return find.byKey(shot);
}

/// Declares the golden tests of one kit specimen: a test for each of [presets]
/// in each text direction, compared with
/// `goldens/<name>.<preset>.<ltr|rtl>.png` beside the test file.
///
/// [specimen] builds the widget to draw, and it is built afresh for every test.
/// It is pumped by [pumpSpecimen], and the picture is taken 500 ms of fake time
/// after its first frame, so an entrance animation has finished and a loop
/// stands at a fixed angle (1C Ruling 56).
///
/// The tests carry the `nf-golden` tag, and skip everywhere but on ARM Linux
/// ([skipGoldens]), where our VM and CI's golden job draw and compare them with
/// `tool/goldens.sh`. A golden test that has no master yet fails there until
/// one is drawn.
void kitGolden(
  String name,
  Widget Function() specimen, {
  List<FormFactorPreset> presets = const [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ],
}) {
  for (final preset in presets) {
    for (final direction in const [TextDirection.ltr, TextDirection.rtl]) {
      final side = direction == TextDirection.ltr ? 'ltr' : 'rtl';
      testWidgets(
        '$name golden: ${preset.name} $side',
        (tester) async {
          final shot = await pumpSpecimen(
            tester,
            specimen(),
            preset: preset,
            direction: direction,
          );
          await expectLater(
            shot,
            matchesGoldenFile('goldens/$name.${preset.name}.$side.png'),
          );
        },
        tags: 'nf-golden',
        skip: skipGoldens,
      );
    }
  }
}
