/// Settings as the app shows it, with the shell round it: its list, a page, and
/// a page opened from another, on each kind of device and in both directions
/// (plan 6A, §4 and §8).
library;

import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/widgets.dart'
    show Builder, Center, Locale, TextDirection;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        NfArtworkScope,
        NfButton,
        NfDialogSurface,
        NfTvPanelSurface,
        PassThroughArtworkUrlResolver;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, press, skipGoldens;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/features/settings/presentation/developer_card.dart'
    show showDeveloperCard;

import '../../features/extensions/support/extension_page_fakes.dart';
import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';
import '../../support/silent_cache_manager.dart';

void main() {
  setUpAll(loadAppTestFonts);

  /// The app at [location], after [keys], ready to be drawn. The picture is
  /// taken in the test's own body, where `goldens_test.dart` looks for it.
  Future<void> open(
    WidgetTester tester, {
    required String location,
    required FormFactorPreset preset,
    TextDirection direction = TextDirection.ltr,
    Locale? locale,
    double textScale = 1,
    String keys = '',
  }) async {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpRouterApp(
      tester,
      preset: preset,
      location: location,
      textDirection: direction,
      locale: locale == null ? null : ValueNotifier(locale),
      overrides: pageOverrides(),
    );
    await tester.pumpAndSettle();
    if (keys.isNotEmpty) {
      await press(tester, keys);
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  }

  for (final preset in const [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tabletLandscape,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    for (final direction in const [TextDirection.ltr, TextDirection.rtl]) {
      // On a TV the keys go into the page, to its first row.
      final into = preset.device != DeviceClass.tv
          ? ''
          : direction == TextDirection.ltr
          ? 'R'
          : 'L';
      for (final (page, location, keys) in [
        ('list', '/settings', ''),
        ('general', '/settings/general', into),
        ('developer', '/settings/app/developer', into),
        ('cloudstream', '/settings/cloudstream', ''),
      ]) {
        testWidgets('golden: $page, ${preset.name}, ${direction.name}', (
          tester,
        ) async {
          await open(
            tester,
            location: location,
            preset: preset,
            direction: direction,
            keys: keys,
          );
          await expectLater(
            find.byType(AppShell),
            matchesGoldenFile(
              'goldens/settings_${page}_${preset.name}_${direction.name}.png',
            ),
          );
        }, skip: skipGoldens);
      }
    }

    // The largest text of a phone's settings, in the language of the app with
    // the longest names among those a test can draw.
    testWidgets('golden: General, ${preset.name}, German at 200 % text', (
      tester,
    ) async {
      await open(
        tester,
        location: '/settings/general',
        preset: preset,
        locale: const Locale('de'),
        textScale: 2,
      );
      await expectLater(
        find.byType(AppShell),
        matchesGoldenFile('goldens/settings_general_${preset.name}_de_200.png'),
      );
    }, skip: skipGoldens);
  }

  // About's card, and what a TV shows for a link on it.
  for (final preset in const [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    testWidgets("golden: the developer's card, ${preset.name}", (tester) async {
      await pumpAppScreen(
        tester,
        Center(
          child: Builder(
            builder: (context) => NfButton(
              label: 'Go',
              autofocus: true,
              onPressed: () => unawaited(showDeveloperCard(context)),
            ),
          ),
        ),
        preset: preset,
        around: (navigator) => NfArtworkScope(
          resolver: const PassThroughArtworkUrlResolver(),
          cacheManager: SilentCacheManager(),
          child: navigator,
        ),
      );
      await press(tester, 'O');
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(NfDialogSurface),
        matchesGoldenFile('goldens/settings_developer_card_${preset.name}.png'),
      );
      if (preset.device != DeviceClass.tv) return;
      await press(tester, 'UO');
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(NfTvPanelSurface),
        matchesGoldenFile('goldens/settings_link_${preset.name}.png'),
      );
    }, skip: skipGoldens);
  }
}
