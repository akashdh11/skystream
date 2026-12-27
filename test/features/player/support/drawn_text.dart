import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart' show RichText, TextSelection;
import 'package:flutter_test/flutter_test.dart';

/// The letters of the text at [finder] as somebody sees them, from left to right:
/// what a line in Arabic makes of a figure in it.
String drawnText(WidgetTester tester, Finder finder) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(
      of: finder,
      matching: find.byWidgetPredicate((widget) => widget is RichText),
      matchRoot: true,
    ),
  );
  final text = paragraph.text.toPlainText();
  final letters = <(double, String)>[
    for (var i = 0; i < text.length; i++)
      // What holds them together isn't seen.
      if (!RegExp('[\u2066-\u2069]').hasMatch(text[i]))
        (
          paragraph
              .getBoxesForSelection(
                TextSelection(baseOffset: i, extentOffset: i + 1),
              )
              .first
              .left,
          text[i],
        ),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return letters.map((letter) => letter.$2).join();
}
