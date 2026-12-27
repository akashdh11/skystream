import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/overlay_support.dart' show nodesWhere, withSemantics;
import '../../support/probes.dart';

final Finder _box = find.byType(NfCodeBox);

/// Where the letters of the code are drawn, on the screen.
Rect _letters(WidgetTester tester, String code) {
  final text = tester.renderObject<RenderParagraph>(find.text(code));
  return MatrixUtils.transformRect(
    text.getTransformTo(null),
    Offset.zero & text.size,
  );
}

/// The box of the code that signs one in (plan 6E §5).
void main() {
  for (final (preset, height, size) in const [
    (FormFactorPreset.phonePortrait, 56.0, 26.0),
    (FormFactorPreset.tabletLandscape, 56.0, 26.0),
    (FormFactorPreset.desktop, 56.0, 26.0),
    (FormFactorPreset.tv, 42.0, 24.0),
  ]) {
    testWidgets('${preset.name}: its card and its letters, all as wide', (
      tester,
    ) async {
      await pumpKit(
        tester,
        const Center(child: NfCodeBox(code: 'EXAMPLE')),
        preset: preset,
      );
      expect(tester.getSize(_box).height, height);
      expectColor(surfaceColor(tester, _box)!, 0xFF232323);
      final style = tester.widget<Text>(find.text('EXAMPLE')).style!;
      expect(style.fontSize, size);
      expect(style.fontWeight, FontWeight.w700);
      expect(
        [style.fontFamily, ...?style.fontFamilyFallback],
        ['monospace', 'Menlo', 'Consolas'],
      );
      expect(find.byIcon(NfIcons.copy), findsNothing);
    });
  }

  testWidgets('with something to do it is one button that copies', (
    tester,
  ) async {
    var copied = 0;
    await withSemantics(tester, () async {
      await pumpKit(
        tester,
        Center(
          child: NfCodeBox(
            code: 'EX-12',
            copyLabel: 'Copy code',
            onCopy: () => copied++,
            stopId: 'code',
          ),
        ),
        preset: FormFactorPreset.desktop,
      );
      expect(find.byIcon(NfIcons.copy), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Copy code: E X - 1 2')),
        isSemantics(
          label: 'Copy code: E X - 1 2',
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(nodesWhere(tester, (label) => label.contains('EX-12')), 0);
      await tester.tap(find.text('EX-12'));
      expect(copied, 1);
      await press(tester, 'D');
      expect(focusedStopId(), 'code');
      await press(tester, 'O');
      expect(copied, 2);
    });
  });

  testWidgets(
    'without it, as on a TV, it is a stop on which OK does nothing, read letter by letter and as no button',
    (tester) async {
      await withSemantics(tester, () async {
        await pumpKit(
          tester,
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const NfCodeBox(code: 'EX-12', stopId: 'code', autofocus: true),
              NfButton(label: 'Cancel', stopId: 'cancel', onPressed: () {}),
            ],
          ),
          preset: FormFactorPreset.tv,
        );
        await tester.pumpAndSettle();
        expect(focusedStopId(), 'code');
        expectColor(surfaceColor(tester, _box)!, 0xFFF5F5F5);
        expectColor(
          tester.widget<Text>(find.text('EX-12')).style!.color!,
          0xFF000000,
        );
        final node = find.bySemanticsLabel('E X - 1 2');
        expect(node, findsOneWidget);
        expect(
          tester.getSemantics(node),
          isSemantics(
            isButton: false,
            isFocusable: true,
            isFocused: true,
            hasTapAction: false,
          ),
        );
        await press(tester, 'O');
        expect(focusedStopId(), 'code');
        await press(tester, 'D');
        expect(focusedStopId(), 'cancel');
        await tester.pumpAndSettle();
        expect(
          tester.getSemantics(node),
          isSemantics(isFocusable: true, isFocused: false),
        );
        expectColor(surfaceColor(tester, _box)!, 0xFF232323);
      });
    },
  );

  for (final copies in [false, true]) {
    testWidgets(
      'it waits for its code as large, has the focus from the start, '
      'and keeps it as the code comes, ${copies ? 'to be copied' : 'on a TV'}',
      (tester) async {
        await withSemantics(tester, () async {
          final code = ValueNotifier<String?>(null);
          addTearDown(code.dispose);
          var pressed = 0;
          await pumpKit(
            tester,
            ValueListenableBuilder(
              valueListenable: code,
              builder: (_, code, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (code == null)
                    const NfCodeBox.waiting(
                      waitingLabel: 'Asking for a code…',
                      stopId: 'code',
                      autofocus: true,
                    )
                  else
                    NfCodeBox(
                      code: code,
                      copyLabel: copies ? 'Copy code' : null,
                      onCopy: copies ? () => pressed++ : null,
                      stopId: 'code',
                      autofocus: true,
                    ),
                  NfButton(
                    label: 'Cancel',
                    stopId: 'cancel',
                    onPressed: () => pressed--,
                  ),
                ],
              ),
            ),
            preset: copies ? FormFactorPreset.desktop : FormFactorPreset.tv,
          );
          await tester.pump(const Duration(seconds: 1));
          expect(focusedStopId(), 'code');
          expect(find.byType(NfSpinner), findsOneWidget);
          expect(
            tester.getSemantics(find.bySemanticsLabel('Asking for a code…')),
            isSemantics(isButton: false, isFocused: true, hasTapAction: false),
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pump(const Duration(milliseconds: 100));
          expect(pressed, 0);
          final height = tester.getSize(_box).height;

          code.value = 'EX-12';
          await tester.pumpAndSettle();
          expect(focusedStopId(), 'code');
          expect(find.byType(NfSpinner), findsNothing);
          expect(
            find.bySemanticsLabel(
              copies ? 'Copy code: E X - 1 2' : 'E X - 1 2',
            ),
            findsOneWidget,
          );
          expect(tester.getSize(_box).height, height);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
          expect(pressed, copies ? 1 : 0);
        });
      },
    );
  }

  testWidgets('with neither it is a text', (tester) async {
    await withSemantics(tester, () async {
      await pumpKit(tester, const Center(child: NfCodeBox(code: 'EX-12')));
      expect(
        tester.getSemantics(_box),
        isSemantics(
          label: 'E X - 1 2',
          isButton: false,
          isFocusable: false,
          hasTapAction: false,
        ),
      );
    });
  });

  testWidgets(
    'fifteen wide letters at 200 % stay on one line in their box, and from left to right in every language',
    (tester) async {
      const code = 'WWWWWWWWWWWWWWM';
      for (final direction in TextDirection.values) {
        for (final (preset, room) in const [
          (FormFactorPreset.phonePortrait, 310.0),
          (FormFactorPreset.desktop, 512.0),
          (FormFactorPreset.tv, 300.0),
        ]) {
          await pumpKit(
            tester,
            Center(
              child: SizedBox(
                width: room,
                child: NfCodeBox(
                  code: code,
                  copyLabel: 'Copy code',
                  onCopy: () {},
                ),
              ),
            ),
            preset: preset,
            direction: direction,
            textScale: 2,
          );
          final why = '${preset.name} ${direction.name}';
          expect(tester.takeException(), isNull, reason: why);
          final box = tester.getRect(_box);
          final letters = _letters(tester, code);
          expect(box.width, room, reason: why);
          expect(letters.expandToInclude(box), box, reason: why);
          final text = tester.renderObject<RenderParagraph>(find.text(code));
          final first = text
              .getBoxesForSelection(
                const TextSelection(baseOffset: 0, extentOffset: 1),
              )
              .single;
          final last = text
              .getBoxesForSelection(
                const TextSelection(baseOffset: 14, extentOffset: 15),
              )
              .single;
          expect(first.top, last.top, reason: '$why: one line');
          expect(first.left, lessThan(last.left), reason: why);
        }
      }
    },
  );

  testWidgets('a short code keeps its size at 200 %', (tester) async {
    await pumpKit(
      tester,
      const Center(
        child: SizedBox(width: 350, child: NfCodeBox(code: 'EX12')),
      ),
      textScale: 2,
    );
    final text = tester.renderObject<RenderParagraph>(find.text('EX12'));
    expect(_letters(tester, 'EX12').width, moreOrLessEquals(text.size.width));
    expect(text.textScaler.scale(26), 52);
  });

  kitGolden(
    'nf_code_box',
    () => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const NfCodeBox(code: 'EXAMPLE'),
        const SizedBox(height: 16),
        NfCodeBox(code: 'EXAMPLE', copyLabel: 'Copy code', onCopy: () {}),
      ],
    ),
  );
}
