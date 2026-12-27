import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

const List<NfLabelledFact> facts = [
  (label: 'Updates from', value: 'Nimbus Official'),
  (label: 'Also in', value: 'Community Picks (v3.1.0), Ferryman Collection'),
  (label: 'Package id', value: 'example.nimbus'),
];

void main() {
  testWidgets(
    'the values share a column beside their labels, and stand under them from 150 % text',
    (tester) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final scale in [1.0, 1.3, 1.5, 2.0]) {
          final under = scale >= 1.5 && preset != FormFactorPreset.tv;
          await pumpKit(
            tester,
            const Center(child: SizedBox(width: 300, child: NfFactList(facts))),
            preset: preset,
            textScale: scale,
          );
          expect(tester.takeException(), isNull);
          final start = tester.getRect(find.text('Updates from')).left;
          for (final fact in facts) {
            final label = tester.getRect(find.text(fact.label));
            final value = tester.getRect(find.text(fact.value));
            final reason = '${preset.name} $scale ${fact.label}';
            expect(label.left, start, reason: reason);
            if (under) {
              expect(value.left, start, reason: reason);
              expect(value.top, greaterThanOrEqualTo(label.bottom));
            } else {
              expect(value.top, label.top, reason: reason);
              expect(value.left, greaterThan(label.right), reason: reason);
              expect(
                value.left,
                tester.getRect(find.text(facts.first.value)).left,
                reason: reason,
              );
            }
          }
        }
      }
    },
  );

  testWidgets(
    'a long label and a long value wrap in Hindi and Kannada and none is cut, both ways',
    (tester) async {
      for (final (label, value) in [
        (
          'अपडेट कहाँ से आते हैं',
          'निंबस ऑफ़िशियल, कम्युनिटी पिक्स, फ़ेरीमैन कलेक्शन',
        ),
        (
          'ನವೀಕರಣಗಳು ಬರುವ ಸ್ಥಳ',
          'ನಿಂಬಸ್ ಅಫಿಶಿಯಲ್, ಕಮ್ಯುನಿಟಿ ಪಿಕ್ಸ್, ಫೆರಿಮನ್ ಸಂಗ್ರಹ',
        ),
      ]) {
        for (final scale in [1.0, 2.0]) {
          for (final direction in TextDirection.values) {
            await pumpKit(
              tester,
              Center(
                child: SizedBox(
                  width: 240,
                  child: NfFactList([(label: label, value: value)]),
                ),
              ),
              direction: direction,
              textScale: scale,
            );
            expect(tester.takeException(), isNull);
            for (final text in [label, value]) {
              final widget = tester.widget<Text>(find.text(text));
              expect([widget.maxLines, widget.overflow], [null, null]);
              expect(
                tester.getRect(find.byType(NfFactList)).inflate(.01),
                predicate<Rect>(
                  (list) => list.contains(
                    tester.getRect(find.text(text)).bottomRight,
                  ),
                ),
              );
            }
          }
        }
      }
    },
  );

  testWidgets('a screen reader hears a label and its value in one go', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpKit(tester, const NfFactList(facts));
    for (final fact in facts) {
      expect(
        find.bySemanticsLabel('${fact.label}\n${fact.value}'),
        findsOneWidget,
      );
    }
    handle.dispose();
  });

  kitGolden(
    'nf_fact_list',
    () => const SizedBox(width: 312, child: NfFactList(facts)),
  );
}
