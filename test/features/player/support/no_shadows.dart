import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// No word and no sign on the screen has a shadow or an outline: what they stand
/// on is dark enough.
void expectNoShadows() {
  final texts = find.byType(RichText).evaluate();
  expect(texts, isNotEmpty);
  for (final element in texts) {
    (element.widget as RichText).text.visitChildren((span) {
      expect(span.style?.shadows ?? const <Shadow>[], isEmpty, reason: '$span');
      return true;
    });
  }
}
