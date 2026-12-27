// The extension hub's pictures (plan 6C-6, §8): a quiet day, the first run, and
// one that needs the person, on a phone, a tablet, a desktop and a TV, and on a
// phone in Arabic. The masters are drawn on ARM Linux alone (`tool/goldens.sh`); a
// Mac skips them.
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset, skipGoldens;

import '../../../support/app_golden.dart';
import '../../../support/settings_frame.dart';
import '../domain/support/hub_shelf.dart';
import '../support/hub_fakes.dart';
import '../support/hub_pump.dart';
import '../support/hub_showcase.dart';

void main() {
  setUpAll(loadAppTestFonts);

  for (final (preset, locale) in [
    (FormFactorPreset.phonePortrait, null),
    (FormFactorPreset.phonePortrait, const Locale('ar')),
    (FormFactorPreset.tabletPortrait, null),
    (FormFactorPreset.desktop, null),
    (FormFactorPreset.tv, null),
  ]) {
    final where = [preset.name, ?locale?.languageCode].join('_');
    for (final (name, stageOf) in <(String, HubStage Function())>[
      ('full', () => HubStage(shelf: showcase())),
      ('first_run', () => HubStage(shelf: shelfOf())),
      (
        'attention',
        () {
          final stage = HubStage();
          needsAttention(stage);
          return stage;
        },
      ),
    ]) {
      testWidgets('golden: hub, $where, $name', (tester) async {
        final stage = stageOf();
        await pumpHub(tester, stage, preset: preset, locale: locale);
        await endPasses(tester, stage);
        await tester.pump(const Duration(seconds: 1));
        await expectLater(
          findSettingsPage(preset),
          matchesGoldenFile('goldens/hub_${where}_$name.png'),
        );
      }, skip: skipGoldens);
    }
  }
}
