/// What Backup & sync says over its rows on a Mac: a long text, which has to leave
/// the sync's switch in reach on a phone's width at twice the text size too.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfInfoNote, NfToastHost;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/settings/app_settings.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/settings/settings.dart' show SettingsPlace;
import 'package:skystream/features/settings/settings.dart'
    show SettingsPlacePage;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../features/sync/support/stand_in_sync.dart';
import '../../support/app_golden.dart';
import '../../support/memory_preferences.dart';

void main() {
  setUpAll(loadAppTestFonts);

  /// The language that says it with the most letters.
  final longest = AppLocalizations.supportedLocales.reduce(
    (a, b) =>
        lookupAppLocalizations(a).syncKeyUnprotected.length >=
            lookupAppLocalizations(b).syncKeyUnprotected.length
        ? a
        : b,
  );

  for (final (locale, scale, preset) in [
    (const Locale('en'), 2.0, FormFactorPreset.phonePortrait),
    (longest, 2.0, FormFactorPreset.phonePortrait),
    (longest, 1.0, FormFactorPreset.desktop),
  ]) {
    testWidgets(
      'on a Mac it is said whole, and the switch is in reach: $locale, '
      '${scale * 100} %, ${preset.name}',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final l10n = lookupAppLocalizations(locale);
        final sync = StandInSync();
        await pumpAppScreen(
          tester,
          SettingsPlacePage(
            tree: appSettings,
            place: SettingsPlace.tryParse('backup')!,
            onGo: (_) {},
          ),
          preset: preset,
          locale: locale,
          around: (navigator) => NfToastHost(
            suppressed: const AlwaysStoppedAnimation<bool>(false),
            child: navigator,
          ),
          overrides: [
            ...standInSync(sync),
            preferencesProvider.overrideWithValue(MemoryPreferences()),
          ],
        );
        await tester.pumpAndSettle();
        final note = find.widgetWithText(NfInfoNote, l10n.syncKeyUnprotected);
        expect(note, findsOneWidget);
        final text = tester.renderObject<RenderBox>(
          find.text(l10n.syncKeyUnprotected),
        );
        expect(
          tester.getRect(note).height,
          greaterThanOrEqualTo(text.size.height),
        );
        await tester.ensureVisible(find.text(l10n.syncLine));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.syncLine));
        await tester.pumpAndSettle();
        expect(sync.asked, hasLength(1));
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  }
}
