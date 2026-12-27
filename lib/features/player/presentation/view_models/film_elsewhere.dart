import 'dart:math' as math;
import 'dart:ui' show Rect, TextDirection;

import 'package:flutter/painting.dart' show Alignment;

import '../../../../common/widgets/scaled_line_height.dart';
import 'player_metrics.dart';

/// Where the note stands that is there in the picture's place while that is in a
/// small window beside the app: a line that says so, and under it the button that
/// brings it back.
extension FilmElsewherePlace on PlayerMetrics {
  /// Its room, and where in that it stands. It is the same whether the controls
  /// are up or not, and clear of the discs one touches.
  ///
  /// Over the discs in the middle of the window. Where there is no room for that,
  /// or where the card of the next episode would lie on it, as on a phone held
  /// sideways, under the title and beside the discs.
  ({Rect room, Alignment at}) notePlace(TextDirection direction) {
    final all = cardRoom;
    final width = math.min(280.0, all.width);
    final bottom = discs.isEmpty ? all.bottom : playDisc.top - 2 * discGap;
    final high = 2 * scaledLineHeight(textScaler, name) + cardInset + answer;
    final besideCard =
        window.width / 2 + width / 2 + discGap <=
        window.width - side - cardWidth;
    final upright = window.height > window.width;
    if ((upright || besideCard) && bottom - all.top >= high) {
      return (
        room: Rect.fromLTRB(
          (window.width - width) / 2,
          all.top,
          (window.width + width) / 2,
          bottom,
        ),
        at: discs.isEmpty ? Alignment.center : Alignment.bottomCenter,
      );
    }
    final narrow = discs.isEmpty
        ? width
        : math.max(0.0, math.min(width, backDisc.left - discGap - side));
    final ltr = direction == TextDirection.ltr;
    return (
      room: Rect.fromLTWH(
        ltr ? side : window.width - side - narrow,
        all.top,
        narrow,
        all.height,
      ),
      at: ltr ? Alignment.topLeft : Alignment.topRight,
    );
  }
}
