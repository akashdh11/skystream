import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Expects that each text that says [name], a name in Latin letters on a page
/// from right to left, runs in its own direction, so that a long one is cut at
/// its own end: at the page's start, or in the middle of its room where it is
/// [centred].
void expectOwnWay(WidgetTester tester, String name, {bool centred = false}) {
  final drawn = tester.renderObjectList<RenderParagraph>(
    find.descendant(
      of: find.textContaining(name),
      matching: find.byType(RichText),
    ),
  );
  expect(drawn, isNotEmpty, reason: '"$name" is on the page');
  for (final text in drawn) {
    expect(text.textDirection, TextDirection.ltr, reason: name);
    expect(
      text.textAlign,
      centred ? TextAlign.center : TextAlign.end,
      reason: name,
    );
  }
}
