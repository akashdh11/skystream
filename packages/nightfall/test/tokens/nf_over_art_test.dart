import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart';

import '../support/contrast.dart';

void main() {
  const black = Color(0xFF000000), white = Color(0xFFFFFFFF);
  Color on(Color picture) => Color.alphaBlend(NfOverArt.control, picture);
  final sign = const NfColors().text1;

  test(
    "a sign on its ground reads on white, and a small label under a fifth of "
    'a shade',
    () {
      expect(contrastRatio(sign, on(white)), greaterThanOrEqualTo(3));
      final shaded = Color.alphaBlend(black.withValues(alpha: .2), white);
      expect(contrastRatio(sign, on(shaded)), greaterThanOrEqualTo(4.5));
    },
  );

  test('that ground can be seen on black, and is still a dark one', () {
    final ground = on(black);
    expect(contrastRatio(ground, black), greaterThan(1.1));
    expect(contrastRatio(sign, ground), greaterThan(15));
  });
}
