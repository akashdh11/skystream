import 'package:flutter/widgets.dart' show TextScaler;

/// How Android from 14 on sets text at its size of 200 %: small text twice as
/// large, larger text by less and less, and 100 dp stay as they are. So a width
/// can't be scaled as if it were a text's size.
class AndroidText extends TextScaler {
  const AndroidText.at200();

  static const _dp = [
    (8.0, 16.0), (10.0, 20.0), (12.0, 24.0), (14.0, 26.0), (18.0, 30.0), //
    (20.0, 34.0), (24.0, 36.0), (30.0, 38.0), (100.0, 100.0),
  ];

  @override
  double scale(double fontSize) {
    if (fontSize <= _dp.first.$1) return 2 * fontSize;
    if (fontSize >= _dp.last.$1) return fontSize;
    final above = _dp.indexWhere((size) => size.$1 >= fontSize);
    final (fromSize, from) = _dp[above - 1];
    final (toSize, to) = _dp[above];
    return from + (fontSize - fromSize) / (toSize - fromSize) * (to - from);
  }

  @override
  double get textScaleFactor => 2;
}
