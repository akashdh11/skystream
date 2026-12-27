// Test support for the app's own screens: the fonts a screen needs to draw as
// it does in the app, and a host that gives it what the shell gives it. The
// goldens of the screens under lib/features/ are drawn through it (1E Ruling
// 27), so that a master looks like the app: the app's black page, no
// underlined text, the wordmark's icon and the glyphs in place. The glyphs are Latin and Material's;
// Arabic draws as squares in the right-to-left masters (1E Ruling 44, below).
import 'dart:async' show Completer;

import 'package:material_ui/material_ui.dart' show Scaffold;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope, UncontrolledProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfTheme, loadNfFonts;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, pumpNf;
import 'package:skystream/common/l10n/app_field_prompt.dart';
import 'package:skystream/common/widgets/wordmark.dart' show Wordmark;
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Loads the fonts the app's screens draw with: Nightfall's Instrument Sans
/// ([loadNfFonts]) and the Material Icons, which the root package's tests do
/// not load (test/flutter_test_config.dart loads no font), so a Material glyph
/// would draw as a hollow box.
///
/// It loads the wordmark's icon too, which would else stay empty: a picture
/// needs real time, and a widget test has none.
///
/// Call it from `setUpAll`. Never from inside a test body.
///
/// ## Arabic draws as squares
///
/// The faces are Latin, Instrument Sans, and Material's icons. The repo bundles
/// no Arabic face, so in a test Arabic text draws as solid squares, where a
/// device falls back to its system Arabic font. The right-to-left masters (the
/// locale `ar`) are layout masters: they check mirroring and placement, not
/// glyphs. No Arabic face is added to the test fonts (1E Ruling 44).
Future<void> loadAppTestFonts() async {
  await loadNfFonts();
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
  await _loadWordmark();
}

/// Holds the wordmark's icon for the whole file. The listener stays on it, so a
/// test that empties the image cache doesn't lose it.
Future<void> _loadWordmark() {
  final loaded = Completer<void>();
  Wordmark.mark
      .resolve(ImageConfiguration.empty)
      .addListener(
        ImageStreamListener((image, _) {
          image.dispose();
          if (!loaded.isCompleted) loaded.complete();
        }, onError: loaded.completeError),
      );
  return loaded.future;
}

/// Pumps [screen] as the home of an app laid out like [preset], hosted as the
/// shell hosts a screen: in a `Scaffold(body: screen)`.
///
/// That puts Nightfall's black scaffold and a `Material` behind the screen, so
/// a golden has the app's page and not a transparent canvas, and text below it
/// takes the theme's style and not Flutter's fallback, which underlines it.
///
/// It is [pumpNf] with the theme of the preset's device class
/// (`NfTheme.build`) and the app's localisations, so a screen that reads its
/// strings finds them.
///
/// [locale] is the app's language, and right to left is `Locale('ar')`, as the
/// real app gets its direction from its locale: a test never sets a direction
/// of its own (1E Ruling 30). Without a locale the app is in English.
///
/// [overrides] go to the one `ProviderScope` that holds the whole app, as the
/// real app's root scope does, so a route that the screen pushes reads them
/// too. A screen never brings a scope of its own as part of [screen]. A test
/// that made its own [container] gives it in their place, and disposes of it.
///
/// [around] puts a scope above every route, where the app has its own, as
/// [pumpNf]'s does: that of the pictures, say, for a card with a photo.
Future<void> pumpAppScreen(
  WidgetTester tester,
  Widget screen, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Locale? locale,
  bool reduceMotion = false,
  List<Override> overrides = const [],
  ProviderContainer? container,
  Widget Function(Widget navigator)? around,
}) async {
  assert(container == null || overrides.isEmpty, 'a container has its own');
  // The app's direction is its locale's, from the table the framework's own
  // Widgets delegate reads.
  const widgets = GlobalWidgetsLocalizations.delegate;
  final direction = locale == null || !widgets.isSupported(locale)
      ? TextDirection.ltr
      : (await widgets.load(locale)).textDirection;
  await pumpNf(
    tester,
    Scaffold(body: screen),
    preset: preset,
    locale: locale,
    textDirection: direction,
    reduceMotion: reduceMotion,
    theme: NfTheme.build(device: preset.device),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    above: (app) => container == null
        ? ProviderScope(overrides: overrides, child: app)
        : UncontrolledProviderScope(container: container, child: app),
    // As in the app, where it stands above every route.
    around: (navigator) =>
        AppFieldPrompt(child: around?.call(navigator) ?? navigator),
  );
}
