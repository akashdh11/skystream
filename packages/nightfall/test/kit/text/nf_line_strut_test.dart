import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/kit/text/nf_eyebrow.dart';
import 'package:nightfall/src/tokens/nf_type.dart'
    show lineStrut, scaledLineHeight;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;

import '../../flutter_test_config.dart' show findMaterialIconsFont;
import '../../support/kit_harness.dart';

// Plan 7C, R5. Letters from a second font, as Hindi and Kannada have them, stand
// lower than the kit's own and make a line up to a sixth higher. A control that
// is as high as one line of its label cut them at the foot: seen in Kannada at
// 200 %, on every small button.

void _none() {}
void _pick(String _) {}

/// [letters] in each control of the kit that keeps its label on one line, and on
/// its cards.
Widget _controls(String letters, {String? value}) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    NfSectionHeader(
      title: letters,
      maxLines: 1,
      opens: NfAction(label: letters, onPressed: _none),
    ),
    NfSectionHeader(
      title: letters,
      maxLines: 1,
      action: NfAction(label: letters, onPressed: _none),
    ),
    NfSectionHeader(title: letters, tag: letters, note: letters),
    // One with room for what stands after its title.
    NfSectionHeader(title: 'Row', maxLines: 1, note: letters),
    NfCardBadge(label: letters),
    for (final size in NfButtonSize.values)
      NfButton(label: letters, size: size, onPressed: _none),
    NfButton(label: letters, style: NfButtonStyle.text, onPressed: _none),
    NfChip(label: letters, onSelected: (_) {}),
    NfInputChip(label: letters),
    NfStatusChip(
      label: letters,
      kind: NfStatusChipKind.empty,
      value: value ?? letters,
    ),
    NfPickerPill(label: letters, onPressed: _none),
    NfFieldButton(hint: letters, stopId: 'field', onPressed: _none),
    NfBadge(label: letters),
    NfFactsRow(children: [NfFact(letters), NfFact(letters, strong: true)]),
    NfRowCaption(letters),
    NfPosterCard(
      artwork: const SizedBox.expand(),
      title: letters,
      subtitle: letters,
      onTap: _none,
    ),
    NfWideCard(
      artwork: const SizedBox.expand(),
      title: letters,
      subtitle: letters,
      onTap: _none,
    ),
    NfEyebrow(letters),
    NfTags([letters]),
    for (final style in NfTabsStyle.values)
      NfTabs(
        id: style.name,
        style: style,
        tabs: [
          NfTab(id: 'a', label: letters),
          NfTab(id: 'b', label: letters),
        ],
        selected: 'a',
        onSelected: _pick,
      ),
  ],
);

void main() {
  testWidgets(
    'a label on one line is as high in letters of a second font as in the kit\'s own, and none is cut at the foot',
    (tester) async {
      // Its letters stand lower than the kit's. It takes the name of the font
      // that every style of the kit falls back on.
      await tester.runAsync(() async {
        final font = await findMaterialIconsFont()!.readAsBytes();
        final loader = FontLoader(NfFonts.fallback.first)
          ..addFont(Future.value(ByteData.sublistView(font)));
        await loader.load();
      });
      // A digit of the kit's own beside them: only a line of two fonts is higher.
      final low = '${String.fromCharCode(NfIcons.check.codePoint) * 3} 1';
      for (final preset in [
        FormFactorPreset.phonePortrait,
        FormFactorPreset.desktop,
        FormFactorPreset.tv,
      ]) {
        for (final scale in [
          1.0,
          if (preset != FormFactorPreset.tv) ...[1.3, 2.0],
        ]) {
          Future<List<RenderParagraph>> labelsIn(String letters) async {
            await pumpKit(
              tester,
              SingleChildScrollView(child: _controls(letters)),
              preset: preset,
              textScale: scale,
            );
            expect(tester.takeException(), isNull);
            return tester
                .renderObjectList<RenderParagraph>(
                  find.byWidgetPredicate(
                    (it) =>
                        it is RichText &&
                        it.text.toPlainText().contains(letters),
                  ),
                )
                .toList();
          }

          // In capitals, as a badge and an eyebrow draw them.
          final own = [
            for (final it in await labelsIn('ABC 1')) it.size.height,
          ];
          final others = await labelsIn(low);
          expect(others.length, own.length);
          expect(others.length, greaterThan(14));
          for (final (index, it) in others.indexed) {
            final reason =
                '${preset.name} x$scale, label $index at ${it.text.style!.fontSize}';
            expect(
              it.textSize.height,
              lessThanOrEqualTo(it.size.height),
              reason: reason,
            );
            expect(it.size.height, own[index], reason: reason);
          }
        }
      }
    },
  );

  testWidgets('a label that ends in dots has room under its letters', (
    tester,
  ) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      await pumpKit(
        tester,
        // The page is as wide as the window: at its side, not in all of it.
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 220,
            child: SingleChildScrollView(
              child: _controls(
                // A comma under a letter, which reaches out of the line.
                'The Long Way Round the Ķeizarmežs Lighthouse in Winter',
                value: '1',
              ),
            ),
          ),
        ),
        preset: preset,
      );
      final cut = tester
          .renderObjectList<RenderParagraph>(find.byType(RichText))
          // A section's header lays out no part that it has no room for.
          .where((it) => !it.debugNeedsLayout && it.didExceedMaxLines)
          .toList();
      expect(cut.length, greaterThan(12));
      for (final it in cut) {
        expect(
          it.size.height,
          closeTo(1.5 * it.textSize.height, .01),
          reason: '${preset.name}, ${it.text.style!.fontSize}',
        );
      }
    }
  });

  testWidgets(
    'the strut moves nothing in the kit\'s own letters: a line is as high, and stands where it stood',
    (tester) async {
      for (final scale in [1.0, 1.15, 1.3, 1.5, 2.0]) {
        await pumpKit(
          tester,
          Builder(
            builder: (context) {
              final type = context.nf.typography;
              final scaler = MediaQuery.textScalerOf(context);
              for (final style in [
                type.titleL,
                type.titleM,
                type.body,
                type.label,
                type.caption,
                type.buttonL,
                type.buttonM,
                type.buttonS,
              ]) {
                (double, double) lineOf(StrutStyle? strut) {
                  final painter = TextPainter(
                    text: TextSpan(text: 'Popular', style: style),
                    textDirection: TextDirection.ltr,
                    textScaler: scaler,
                    strutStyle: strut,
                  )..layout();
                  final line = (
                    painter.height,
                    painter.computeDistanceToActualBaseline(
                      TextBaseline.alphabetic,
                    ),
                  );
                  painter.dispose();
                  return line;
                }

                final reason = '${style.fontSize} x$scale';
                final (height, baseline) = lineOf(lineStrut(style));
                final (plainHeight, plainBaseline) = lineOf(null);
                expect(height, plainHeight, reason: reason);
                expect(baseline, closeTo(plainBaseline, .01), reason: reason);
                expect(
                  height,
                  lessThanOrEqualTo(scaledLineHeight(scaler, style)),
                  reason: reason,
                );
              }
              return const SizedBox();
            },
          ),
          textScale: scale,
        );
      }
    },
  );
}
