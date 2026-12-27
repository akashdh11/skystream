// Plan 2J's final review, M4: the plain screens' one reading of a line's
// height, by which Search's sections and the sources panel's rows are sized.
// A line is its size times its height at the text scale, rounded up to a
// whole dp, so a box sized by it never cuts its text, and a line that is whole
// already stays as it is, however the multiplication rounds.
import 'package:flutter/widgets.dart' show TextScaler, TextStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/widgets/scaled_line_height.dart';

void main() {
  test('a line is its size times its height at the scale, rounded up to a '
      'whole dp', () {
    // Nightfall's body: 15 at a line of 1.4 (21 dp), and its caption: 12 at
    // 1.4 (16.8 dp).
    const body = TextStyle(fontSize: 15, height: 1.4);
    const caption = TextStyle(fontSize: 12, height: 1.4);
    for (final (scale, bodyLine, captionLine) in [
      (1.0, 21.0, 17.0),
      (1.1, 24.0, 19.0),
      (1.5, 32.0, 26.0),
      (2.0, 42.0, 34.0),
    ]) {
      final scaler = TextScaler.linear(scale);
      expect(scaledLineHeight(scaler, body), bodyLine, reason: '$scale');
      expect(scaledLineHeight(scaler, caption), captionLine, reason: '$scale');
    }
  });

  test('a line whole already stays whole, though the product is a hair over '
      'it', () {
    // 12 at 160 % is 19.2, and 19.2 × 1.25 is 24.000000000000004 in doubles:
    // a line of 24, not 25.
    const style = TextStyle(fontSize: 12, height: 1.25);
    expect(12 * 1.6 * 1.25, greaterThan(24));
    expect(scaledLineHeight(const TextScaler.linear(1.6), style), 24);
  });

  test('a width grows as the letters in it do, also where the system leaves '
      'large sizes as they are', () {
    const style = TextStyle(fontSize: 12);
    expect(scaledWidth(TextScaler.noScaling, 84, style), 84);
    expect(scaledWidth(const TextScaler.linear(2), 84, style), 168);
    expect(scaledWidth(const _SmallOnly(), 84, style), 168);
  });
}

/// Twice as large up to 20 dp, and no larger above.
class _SmallOnly extends TextScaler {
  const _SmallOnly();

  @override
  double scale(double fontSize) => fontSize <= 20 ? 2 * fontSize : fontSize;

  @override
  double get textScaleFactor => 2;
}
