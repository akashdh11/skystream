import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';
import 'package:nightfall/src/kit/text/nf_eyebrow.dart';
import 'package:sky_test/sky_test.dart';

import '../../support/kit_harness.dart';

// The small line in capitals over something: a picker's title, the hero's queue.

final Finder _line = find.byType(NfEyebrow);

/// Pumps [text] in [width] dp on [preset]'s device.
Future<void> _pump(
  WidgetTester tester,
  String text, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  double textScale = 1,
  double width = 350,
}) => pumpKit(
  tester,
  Align(
    alignment: AlignmentDirectional.topStart,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: NfEyebrow(text),
    ),
  ),
  preset: preset,
  textScale: textScale,
);

void main() {
  testWidgets(
    'in large text it is drawn smaller before it is cut, down to its size at 100 %, on a line as high as before',
    (tester) async {
      for (final (scale, text, drawn, cut) in [
        (2.0, 'Trending', 2.0, false),
        (1.94, 'Trending on Walk Three', null, false),
        (2.0, 'Trending on the Nimbus Documentaries Channel', 1.0, true),
        (1.0, 'Trending on Walk Three', 1.0, false),
      ]) {
        final why = '$text at $scale';
        await _pump(tester, 'On', textScale: scale);
        final asHigh = tester.getSize(_line).height;
        await _pump(tester, text, textScale: scale);
        expect(tester.takeException(), isNull, reason: why);
        final line = tester.renderObject<RenderParagraph>(
          find.descendant(of: _line, matching: find.byType(RichText)),
        );
        expect(
          line.textScaler.scale(1) * line.getTransformTo(null).entry(0, 0),
          drawn == null ? inExclusiveRange(1, scale) : closeTo(drawn, .001),
          reason: why,
        );
        expect(line.didExceedMaxLines, cut, reason: why);
        expect(tester.getSize(_line).height, asHigh, reason: why);
      }
    },
  );

  testWidgets(
    'it is drawn through nfCaps in text-1, tracked by 0.14 em; a script with no capitals is not tracked',
    (tester) async {
      for (final (preset, textScale, tracking) in const [
        (FormFactorPreset.phonePortrait, 1.0, .14 * 12),
        (FormFactorPreset.phonePortrait, 2.0, .14 * 24),
        (FormFactorPreset.desktop, 1.0, .14 * 13),
        (FormFactorPreset.tv, 1.0, .14 * 10),
      ]) {
        await _pump(tester, 'Up next', preset: preset, textScale: textScale);
        final line = tester.widget<Text>(
          find.descendant(of: _line, matching: find.byType(Text)),
        );
        expect(
          [
            line.data,
            line.maxLines,
            line.style!.fontWeight,
            line.style!.color,
            line.style!.letterSpacing,
            line.style!.fontSize,
          ],
          [
            nfCaps('Up next'),
            1,
            FontWeight.w600,
            const Color(0xFFF5F5F5),
            moreOrLessEquals(tracking),
            NfType.forDevice(preset.device).caption.fontSize,
          ],
          reason: '${preset.name} at $textScale',
        );
      }
      for (final (text, tracked) in const [
        ('Tendances aujourd\'hui', true),
        ('В тренде сегодня', true),
        ('आज ट्रेंडिंग', false),
        ('ಇಂದು ಟ್ರೆಂಡಿಂಗ್', false),
      ]) {
        await _pump(tester, text);
        final line = tester.widget<Text>(
          find.descendant(of: _line, matching: find.byType(Text)),
        );
        expect(
          line.style!.letterSpacing,
          moreOrLessEquals(tracked ? 1.68 : 0),
          reason: text,
        );
      }
    },
  );

  testWidgets(
    'leastWidthOf is the least room that leaves it whole, in large text at its size at 100 %',
    (tester) async {
      for (final scale in [1.0, 1.5, 2.0]) {
        for (final (more, cut) in [(0.0, false), (-1.0, true)]) {
          late double least;
          await pumpKit(
            tester,
            Builder(
              builder: (context) {
                least = NfEyebrow.leastWidthOf(context, 'Trending on Nimbus');
                return const SizedBox.shrink();
              },
            ),
            textScale: scale,
          );
          await _pump(
            tester,
            'Trending on Nimbus',
            textScale: scale,
            width: least + more,
          );
          expect(
            tester
                .renderObject<RenderParagraph>(
                  find.descendant(of: _line, matching: find.byType(RichText)),
                )
                .didExceedMaxLines,
            cut,
            reason: '$least $more at $scale',
          );
        }
      }
    },
  );
}
