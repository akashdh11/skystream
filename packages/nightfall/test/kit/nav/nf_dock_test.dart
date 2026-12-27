import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// The bar at a window's bottom, under what scrolls.

const _page = ValueKey<String>('page');
const _child = ValueKey<String>('child');

Widget _docked({double maxWidth = 640}) => Column(
  children: [
    const Expanded(child: SizedBox.expand(key: _page)),
    NfDock(
      maxWidth: maxWidth,
      child: const SizedBox(key: _child, height: 48, width: double.infinity),
    ),
  ],
);

void main() {
  testWidgets(
    'it covers nothing, and keeps clear of the bottom inset and those '
    'at the sides',
    (tester) async {
      const preset = FormFactorPreset.phoneLandscape;
      await pumpKit(tester, _docked(), preset: preset);
      final plain = tester.getRect(find.byType(NfDock));
      expect(plain.bottom, preset.logicalSize.height);
      expect(plain.width, preset.logicalSize.width);
      expect(tester.getRect(find.byKey(_page)).bottom, plain.top);
      final height = plain.height;

      await pumpKit(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              viewPadding: const EdgeInsets.fromLTRB(44, 30, 60, 21),
              padding: const EdgeInsets.fromLTRB(44, 30, 60, 21),
            ),
            child: _docked(maxWidth: 2000),
          ),
        ),
        preset: preset,
      );
      final dock = tester.getRect(find.byType(NfDock));
      final child = tester.getRect(find.byKey(_child));
      expect(dock.height, height + 21, reason: 'and none of the top inset');
      expect(dock.bottom - child.bottom, greaterThanOrEqualTo(21));
      expect(child.left, greaterThanOrEqualTo(44));
      expect(preset.logicalSize.width - child.right, greaterThanOrEqualTo(60));
    },
  );

  testWidgets('what it holds is in the middle, no wider than it is told', (
    tester,
  ) async {
    await pumpKit(tester, _docked(), preset: FormFactorPreset.desktop);
    final child = tester.getRect(find.byKey(_child));
    expect(child.width, 640);
    expect(child.center.dx, FormFactorPreset.desktop.logicalSize.width / 2);
  });
}
