import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

/// A search field that stands on the line of a pill is as high as the pill, and grows
/// with its text as every field does.
void main() {
  for (final preset in [
    FormFactorPreset.phoneLandscape,
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.desktop,
  ]) {
    testWidgets(
      'a field is as high as it is told, its text and signs in its middle: '
      '${preset.name}',
      (tester) async {
        final text = TextEditingController(text: 'harbor');
        addTearDown(text.dispose);
        Future<Rect> field(double? height, {double textScale = 1}) async {
          await pumpKit(
            tester,
            Center(
              child: SizedBox(
                width: 400,
                child: NfTextField(
                  controller: text,
                  search: true,
                  pillHeight: height,
                  leading: NfIcons.search,
                  clearLabel: 'Clear',
                  stopId: 'field',
                ),
              ),
            ),
            preset: preset,
            textScale: textScale,
          );
          final box = tester.getRect(findStop('field'));
          final words = tester.getRect(find.byType(EditableText));
          expect(words.center.dy, closeTo(box.center.dy, 1), reason: '$height');
          expect(
            tester.getCenter(find.byIcon(NfIcons.search)).dy,
            closeTo(box.center.dy, 1),
            reason: '$height',
          );
          return box;
        }

        final own = await field(null);
        expect((await field(56)).height, 56);
        expect((await field(52)).height, 52);

        // The pill's faint line, with focus as without.
        Color line() => switch (tester
            .widgetList<DecoratedBox>(
              find.descendant(
                of: find.byType(NfTextField),
                matching: find.byType(DecoratedBox),
              ),
            )
            .map((box) => box.decoration)
            .whereType<BoxDecoration>()
            .firstWhere((box) => box.border != null)
            .border) {
          Border(:final top) => top.color,
          _ => throw StateError('no outline'),
        };
        final hairline = tester
            .element(find.byType(NfTextField))
            .nf
            .colors
            .hairline;
        expect(line(), hairline);
        await tester.tap(find.byType(EditableText));
        await tester.pump();
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .focusNode
              .hasFocus,
          isTrue,
        );
        expect(line(), hairline);
        final grown = (await field(56, textScale: 2)).height - 56;
        expect(grown, greaterThan(0));
        expect(grown, (await field(null, textScale: 2)).height - own.height);
      },
    );
  }
}
