// `labelWidthOf` (plan 3I, Task 3I-7b): a label's width, counted before it is
// laid out, is the one its `Text` takes.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfContext;
import 'package:skystream/common/widgets/label_width.dart';

import '../../support/app_golden.dart';

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('a label is as wide as its Text, in each language, at each text '
      'scale, in bold and with a spacing of the platform\'s', (tester) async {
    for (final (code, label) in [
      ('en', '12 providers · 0 answered'),
      ('hi', '12 प्रदाता · 0 ने जवाब दिया'),
      ('kn', '12 ಪ್ರೊವೈಡರ್‌ಗಳು · 0 ಉತ್ತರಿಸಿವೆ'),
      ('ar', '\u206812 providers\u2069 · \u20680 answered\u2069'),
    ]) {
      for (final scale in [1.0, 2.0]) {
        for (final (bold, letterSpacing) in [
          (false, null),
          (true, null),
          (false, 2.0),
        ]) {
          final why = '$code, $scale×, bold: $bold, $letterSpacing apart';
          await pumpAppScreen(
            tester,
            Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(
                      textScaler: TextScaler.linear(scale),
                      boldText: bold,
                    )
                    .applyTextStyleOverrides(
                      lineHeightScaleFactorOverride: null,
                      letterSpacingOverride: letterSpacing,
                      wordSpacingOverride: null,
                      paragraphSpacingOverride: null,
                    ),
                // As wide as it wants to be, past the page's edge too.
                child: OverflowBox(
                  maxWidth: double.infinity,
                  child: Builder(
                    builder: (context) => Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      style: context.nf.typography.caption,
                    ),
                  ),
                ),
              ),
            ),
            locale: Locale(code),
          );
          final text = find.text(label);
          final context = tester.element(text);
          final counted = labelWidthOf(
            context,
            label,
            context.nf.typography.caption,
          );
          final drawn = tester.getSize(text).width;
          expect(counted, greaterThanOrEqualTo(drawn), reason: why);
          expect(counted - drawn, lessThan(1), reason: why);
        }
      }
    }
  });
}
