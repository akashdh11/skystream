// A text the page's language did not write, in its own direction.
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/l10n/own_direction.dart';

void main() {
  /// Where each character of [text] is drawn, read from left to right, in a page
  /// that goes [page].
  Future<String> drawn(
    WidgetTester tester,
    String text,
    TextDirection page,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: page,
        child: Center(
          child: Builder(
            builder: (context) => Text(inOwnDirection(context, text)),
          ),
        ),
      ),
    );
    final paragraph = tester.renderObject<RenderParagraph>(
      find.byType(RichText),
    );
    final shown = paragraph.text.toPlainText();
    final at = <(double, String)>[
      for (var i = 0; i < shown.length; i++)
        if (text.contains(shown[i]))
          (
            paragraph
                .getBoxesForSelection(
                  TextSelection(baseOffset: i, extentOffset: i + 1),
                )
                .first
                .left,
            shown[i],
          ),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, letter) in at) letter].join();
  }

  testWidgets('a size, a quality and a name keep their order in a page that '
      'goes from right to left', (tester) async {
    for (final text in ['18.4 GB', '1080p+', 'Film 1 (2024)']) {
      expect(await drawn(tester, text, TextDirection.rtl), text);
    }
  });

  testWidgets('a name from right to left keeps its own in one that goes from '
      'left to right', (tester) async {
    // From its first letter, at the right, to the year at the left.
    expect(
      await drawn(tester, '\u0641\u064A (2024)', TextDirection.ltr),
      ')2024( \u064A\u0641',
    );
  });

  testWidgets("in a page that goes from right to left the page's own sentence "
      'does too where a name in Latin letters begins it; a name that is mostly '
      'in Latin letters keeps their direction', (tester) async {
    // "k.test" is read first, at the right, and the words after it.
    expect(
      await drawn(
        tester,
        'k.test \u0641\u064A \u0645\u0646',
        TextDirection.rtl,
      ),
      '\u0646\u0645 \u064A\u0641 k.test',
    );
    expect(
      await drawn(tester, 'Big Film \u0641\u064A', TextDirection.rtl),
      'Big Film \u064A\u0641',
    );
  });

  testWidgets('a text that goes with the page stays as it is', (tester) async {
    late BuildContext context;
    for (final (page, texts) in [
      (TextDirection.ltr, ['18.4 GB', '212', '']),
      (TextDirection.rtl, ['\u0641\u064A (2024)', '212', '']),
    ]) {
      await tester.pumpWidget(
        Directionality(
          textDirection: page,
          child: Builder(
            builder: (it) {
              context = it;
              return const SizedBox();
            },
          ),
        ),
      );
      for (final text in texts) {
        expect(inOwnDirection(context, text), text);
      }
    }
  });
}
