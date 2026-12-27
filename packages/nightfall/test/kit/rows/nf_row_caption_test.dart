import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';
import '../../support/overlay_support.dart' show nodesWhere, withSemantics;
import '../../support/probes.dart';

/// A page's list, with [caption] over a row.
Widget _group(Widget caption) => Align(
  alignment: Alignment.topCenter,
  child: SizedBox(
    width: 358,
    child: ListView(
      padding: EdgeInsets.zero,
      children: [
        caption,
        NfRow(title: 'Language', onTap: () {}, stopId: 'row'),
      ],
    ),
  ),
);

/// The caption over a group of settings rows (plan 6A §4; KC-SETTINGS).
void main() {
  for (final (preset, size, line, side, under) in const [
    (FormFactorPreset.phonePortrait, 13.0, 18.0, 4.0, 8.0),
    (FormFactorPreset.tabletLandscape, 14.0, 20.0, 4.0, 8.0),
    (FormFactorPreset.desktop, 14.0, 20.0, 4.0, 8.0),
    (FormFactorPreset.tv, 11.0, 14.0, 3.0, 6.0),
  ]) {
    testWidgets(
      '${preset.name}: $size dp in the accent, $side in from the group and $under over it',
      (tester) async {
        await pumpKit(
          tester,
          _group(const NfRowCaption('Appearance')),
          preset: preset,
        );
        final style = tester.widget<Text>(find.text('Appearance')).style!;
        expect(style.fontSize, size);
        expect(style.fontWeight, FontWeight.w600);
        expectColor(style.color!, 0xFFE6E6E6);
        final text = tester.getRect(find.text('Appearance'));
        final group = tester.getRect(find.byType(NfRow));
        expect(text.height, line);
        expect(text.left, group.left + side);
        expect(text.bottom, group.top - under);
        expect(tester.getRect(find.byType(NfRowCaption)).top, text.top);
      },
    );
  }

  testWidgets(
    'it is a heading to a screen reader, on its own, and no stop for a remote',
    (tester) async {
      await withSemantics(tester, () async {
        await pumpKit(
          tester,
          _group(const NfRowCaption('Appearance')),
          preset: FormFactorPreset.tv,
        );
        final heading = tester.getSemantics(find.text('Appearance'));
        expect(
          heading,
          isSemantics(
            label: 'Appearance',
            isHeader: true,
            isButton: false,
            hasTapAction: false,
            isFocusable: false,
          ),
        );
        // Linux tells a heading by that flag, and Android and iOS by its level
        // alone.
        expect(heading.getSemanticsData().headingLevel, 2);
        expect(nodesWhere(tester, (label) => label.contains('Appearance')), 1);
        await press(tester, 'D');
        expectFocus('row');
        await press(tester, 'U');
        expectFocus('row');

        // By itself, in a parent that is one node and joins the texts in it.
        await pumpKit(
          tester,
          Semantics(
            container: true,
            child: const Column(
              children: [NfRowCaption('Appearance'), Text('Beside')],
            ),
          ),
        );
        expect(nodesWhere(tester, (label) => label == 'Appearance'), 1);
        expect(
          tester.getSemantics(find.text('Beside')),
          isSemantics(isHeader: false),
        );
      });
    },
  );

  testWidgets(
    'with the pages above it, it is the way to a page: those first, in grey, and one heading',
    (tester) async {
      await withSemantics(tester, () async {
        await pumpKit(
          tester,
          _group(
            const NfRowCaption(
              'Logs',
              parents: ['App data', 'Developer options'],
            ),
          ),
          preset: FormFactorPreset.tv,
        );
        const said = 'App data › Developer options › Logs';
        final text = tester.widget<Text>(find.text(said));
        final parts = [
          for (final part in (text.textSpan! as TextSpan).children!)
            part as TextSpan,
        ];
        expect(parts.last.text, 'Logs');
        expectColor((parts.last.style ?? text.style)!.color!, 0xFFE6E6E6);
        for (final part in parts.take(parts.length - 1)) {
          expectColor(part.style!.color!, 0xFF808080);
        }
        expect(text.style!.fontSize, 11);
        expect(tester.getSize(find.text(said)).height, 14);
        expect(
          tester.getSemantics(find.text(said)),
          isSemantics(label: said, isHeader: true),
        );
        expect(nodesWhere(tester, (label) => label.contains('Logs')), 1);
      });
    },
  );

  testWidgets(
    'a few words stand at the end of its line, or under it, and are no '
    'part of the heading',
    (tester) async {
      await withSemantics(tester, () async {
        for (final (scale, isBeside) in [(1.0, true), (2.0, false)]) {
          for (final direction in TextDirection.values) {
            await pumpKit(
              tester,
              _group(
                const NfRowCaption(
                  'Your devices and theirs',
                  aside: 'Synced just now, by all of them',
                ),
              ),
              direction: direction,
              textScale: scale,
            );
            final text = tester.getRect(find.text('Your devices and theirs'));
            final aside = tester.getRect(
              find.text('Synced just now, by all of them'),
            );
            final row = tester.getRect(find.byType(NfRow));
            final isLeft = direction == TextDirection.ltr;
            if (isBeside) {
              expect(aside.center.dy, text.center.dy);
              expect(
                isLeft ? row.right - aside.right : aside.left - row.left,
                4,
              );
            } else {
              expect(aside.top, greaterThanOrEqualTo(text.bottom));
            }
            expect(aside.bottom, lessThan(row.top));
            expect(
              tester.getSemantics(find.text('Your devices and theirs')),
              isSemantics(label: 'Your devices and theirs', isHeader: true),
            );
            expect(
              tester.getSemantics(find.text('Synced just now, by all of them')),
              isSemantics(isHeader: false),
            );
          }
        }
      });
    },
  );

  testWidgets(
    'at 200 % text a long one wraps and is never cut, and in right-to-left it starts at the right',
    (tester) async {
      const long = 'Netzwerkgeschwindigkeitsbegrenzung und Datenverbrauch';
      for (final direction in TextDirection.values) {
        await pumpKit(
          tester,
          _group(const NfRowCaption(long)),
          direction: direction,
          textScale: 2,
        );
        final text = tester.renderObject<RenderParagraph>(find.text(long));
        expect(text.maxLines, isNull);
        expect(text.size.height, greaterThan(2 * 18 * 2 - 1));
        final rect = tester.getRect(find.text(long));
        final caption = tester.getRect(find.byType(NfRowCaption));
        expect(rect.expandToInclude(caption), caption);
        expect(
          direction == TextDirection.ltr
              ? rect.left - caption.left
              : caption.right - rect.right,
          4,
          reason: direction.name,
        );
      }
    },
  );
}
