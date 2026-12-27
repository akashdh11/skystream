// The pictures of the form with an extension's own settings (plan 6D-3): one
// each on a phone, a tablet, a desktop and a TV. The masters are drawn on ARM
// Linux alone (`tool/goldens.sh`); a Mac skips them.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:sky_test/sky_test.dart' show FormFactorPreset, skipGoldens;

import '../../../support/app_golden.dart';
import '../support/form_stage.dart';

void main() {
  setUpAll(loadAppTestFonts);

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ]) {
    testWidgets('golden: extension form, ${preset.name}', (tester) async {
      await openForm(
        tester,
        FormStage(
          wholeForm(providers: twoProviders, fields: everyField),
          stored: const {'user': 'made-up', 'pass': storedHidden},
        ),
        preset: preset,
      );
      await tester.pump(const Duration(seconds: 1));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/extension_form_${preset.name}.png'),
      );
    }, skip: skipGoldens);
  }
}
