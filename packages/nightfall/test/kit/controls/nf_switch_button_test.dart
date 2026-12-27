import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

void main() {
  Widget button({bool value = true, ValueChanged<bool>? onChanged}) => Center(
    child: NfSwitchButton(
      name: 'Use Nimbus extensions',
      value: value,
      onChanged: onChanged,
      stopId: 'switch',
    ),
  );

  testWidgets(
    "is as big as its switch, and lies in a finger's target on a phone and a "
    'tablet',
    (tester) async {
      for (final (preset, height) in const [
        (FormFactorPreset.phonePortrait, 48.0),
        (FormFactorPreset.tabletLandscape, 48.0),
        (FormFactorPreset.desktop, 32.0),
      ]) {
        await pumpKit(tester, button(onChanged: (_) {}), preset: preset);
        expect(tester.getSize(find.byType(NfSwitch)), const Size(52, 32));
        expect(
          tester.getSize(find.byType(NfSwitchButton)),
          Size(52, height),
          reason: preset.name,
        );
      }
    },
  );

  testWidgets(
    'asks for the other one at a press and at a key, and moves once it is told',
    (tester) async {
      final asked = <bool>[];
      await pumpKit(
        tester,
        button(onChanged: asked.add),
        preset: FormFactorPreset.desktop,
      );
      await tester.tap(find.byType(NfSwitchButton));
      await tester.pump();
      expect(asked, [false]);
      expect(tester.widget<NfSwitch>(find.byType(NfSwitch)).value, isTrue);

      await pumpKit(
        tester,
        button(value: false, onChanged: asked.add),
        preset: FormFactorPreset.desktop,
      );
      expect(tester.widget<NfSwitch>(find.byType(NfSwitch)).value, isFalse);
      await press(tester, 'D');
      expectFocus('switch');
      await press(tester, 'O');
      expect(asked, [false, true]);
    },
  );

  testWidgets(
    'is read by its name as on or off, and is no stop while it cannot '
    'be used',
    (tester) async {
      final semantics = tester.ensureSemantics();
      for (final value in [true, false]) {
        await pumpKit(tester, button(value: value, onChanged: (_) {}));
        final data = tester
            .getSemantics(find.bySemanticsLabel('Use Nimbus extensions'))
            .getSemanticsData();
        expect(
          data.flagsCollection.isToggled,
          value ? Tristate.isTrue : Tristate.isFalse,
        );
      }
      await pumpKit(tester, button(), preset: FormFactorPreset.desktop);
      expect(tester.widget<NfSwitch>(find.byType(NfSwitch)).enabled, isFalse);
      await press(tester, 'D');
      expect(FocusManager.instance.primaryFocus?.debugLabel, isNot('switch'));
      semantics.dispose();
    },
  );
}
