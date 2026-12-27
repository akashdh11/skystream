import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/probes.dart';

void main() {
  final check = find.byType(NfCheck);

  testWidgets(
    'the round check: a ring in text-3, the accent with a check in #0D0D0D, the accent with a dash; 24 dp and 18 on a TV',
    (tester) async {
      for (final preset in FormFactorPreset.values) {
        final tv = preset.device == DeviceClass.tv;
        for (final (value, glyph) in [
          (NfCheckValue.off, null),
          (NfCheckValue.on, NfIcons.check),
          (NfCheckValue.mixed, NfIcons.dash),
        ]) {
          await pumpKit(
            tester,
            Center(child: NfCheck(value: value)),
            preset: preset,
          );
          final reason = '${preset.name} ${value.name}';
          expect(
            tester.getSize(check),
            Size.square(tv ? 18 : 24),
            reason: reason,
          );
          final box =
              tester
                      .widget<DecoratedBox>(
                        find.byKey(const ValueKey('nf.surface')),
                      )
                      .decoration
                  as BoxDecoration;
          expect(box.shape, BoxShape.circle, reason: reason);
          if (glyph == null) {
            expect(surfaceColor(tester, check), isNull, reason: reason);
            expect(
              surfaceBorder(tester, check),
              Border.all(color: const Color(0xFF808080), width: tv ? 1.5 : 2),
              reason: reason,
            );
            expect(find.byType(Icon), findsNothing, reason: reason);
          } else {
            expect(
              surfaceColor(tester, check),
              const Color(0xFFE6E6E6),
              reason: reason,
            );
            expect(surfaceBorder(tester, check), isNull, reason: reason);
            final icon = tester.widget<Icon>(find.byType(Icon));
            expect(
              [icon.icon, icon.size, icon.color],
              [glyph, tv ? 11.0 : 15.0, const Color(0xFF0D0D0D)],
              reason: reason,
            );
          }
        }
      }
    },
  );

  testWidgets(
    'it is a picture: no stop, nothing to press, nothing to hear, and a new value is one frame',
    (tester) async {
      final handle = tester.ensureSemantics();
      final value = ValueNotifier(NfCheckValue.off);
      addTearDown(value.dispose);
      await pumpKit(
        tester,
        Center(
          child: Semantics(
            container: true,
            label: 'row',
            child: ValueListenableBuilder(
              valueListenable: value,
              builder: (_, value, _) => NfCheck(value: value),
            ),
          ),
        ),
      );
      for (final next in [...NfCheckValue.values, NfCheckValue.off]) {
        value.value = next;
        await tester.pump();
        expect(
          tester.getSemantics(find.bySemanticsLabel('row')),
          matchesSemantics(label: 'row', textDirection: TextDirection.ltr),
          reason: next.name,
        );
        expect(tester.binding.hasScheduledFrame, isFalse, reason: next.name);
      }
      for (final control in [Focus, GestureDetector, MouseRegion, Listener]) {
        expect(
          find.descendant(of: check, matching: find.byType(control)),
          findsNothing,
          reason: '$control',
        );
      }
      handle.dispose();
    },
  );

  kitGolden(
    'nf_check',
    () => Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          for (final value in NfCheckValue.values) NfCheck(value: value),
        ],
      ),
    ),
  );

  group('NfCheckRow', () {
    const label = "I understand this can't be undone";
    final row = find.byType(NfCheckRow);

    /// A row that keeps what it is told, and says it in [told].
    Widget kept(List<bool> told, {String label = label, bool start = false}) {
      var value = start;
      return Align(
        alignment: Alignment.topCenter,
        child: StatefulBuilder(
          builder: (context, setState) => NfCheckRow(
            label: label,
            value: value,
            autofocus: true,
            stopId: 'sure',
            onChanged: (now) {
              told.add(now);
              setState(() => value = now);
            },
          ),
        ),
      );
    }

    testWidgets(
      'a press anywhere on it ticks it, and the next one unticks it',
      (tester) async {
        final told = <bool>[];
        await pumpKit(tester, kept(told));
        expect(tester.widget<NfCheck>(check).value, NfCheckValue.off);
        await tester.tapAt(tester.getTopRight(row) + const Offset(-6, 6));
        await tester.pumpAndSettle();
        expect(tester.widget<NfCheck>(check).value, NfCheckValue.on);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(tester.widget<NfCheck>(check).value, NfCheckValue.off);
        expect(told, [true, false]);
      },
    );

    testWidgets('on a TV it is white under the focus, and the tick is black', (
      tester,
    ) async {
      final told = <bool>[];
      await pumpKit(tester, kept(told), preset: FormFactorPreset.tv);
      await tester.pumpAndSettle();
      expectFocus('sure');
      expect(surfaceBorder(tester, check)!.top.color, const Color(0xFF5C5C5C));
      await press(tester, 'O');
      expect(told, [true]);
      expect(surfaceColor(tester, check), const Color(0xFF000000));
      expect(
        tester.widget<Icon>(find.byType(Icon)).color,
        const Color(0xFFF5F5F5),
      );
      expect(
        tester.widget<Text>(find.text(label)).style!.color,
        const Color(0xFF000000),
      );
    });

    testWidgets('one line and its tick stand in the middle of the row', (
      tester,
    ) async {
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        await pumpKit(tester, kept([], label: 'Maya'), preset: preset);
        final middle = tester.getCenter(row).dy;
        for (final part in [check, find.text('Maya')]) {
          expect(
            tester.getCenter(part).dy,
            moreOrLessEquals(middle, epsilon: 1),
            reason: preset.name,
          );
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('a long sentence at twice the size wraps, with the tick at its '
        'first line', (tester) async {
      await pumpKit(
        tester,
        SizedBox(width: 280, child: kept([])),
        textScale: 2,
      );
      final lines = tester.renderObject<RenderBox>(find.text(label));
      final style = tester.widget<Text>(find.text(label)).style!;
      final line = 2 * style.fontSize! * style.height!;
      expect(lines.size.height, greaterThan(line * 1.5));
      expect(
        tester.getCenter(check).dy,
        moreOrLessEquals(
          lines.localToGlobal(Offset(0, line / 2)).dy,
          epsilon: 1,
        ),
      );
    });

    testWidgets('a screen reader hears a check box, on and off', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpKit(tester, kept([], start: true));
      expect(
        tester.getSemantics(row),
        isSemantics(
          label: label,
          hasCheckedState: true,
          isChecked: true,
          isButton: false,
          hasTapAction: true,
        ),
      );
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(row),
        isSemantics(label: label, hasCheckedState: true, isChecked: false),
      );
      handle.dispose();
    });
  });
}
