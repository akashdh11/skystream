import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size, TextDirection;

import 'player_metrics.dart';

/// A window too small for the bars, beside another app or pulled small on a
/// desktop: it shows Back and Play/Pause, and nothing else.
///
/// Not picture-in-picture, which shows the picture alone.
extension SmallWindow on PlayerMetrics {
  /// The smallest window with the bars.
  static const least = Size(280, 200);

  static bool holds(Size window) =>
      window.width < least.width || window.height < least.height;

  /// Where the two stand, each as large as a button of the bars: Back in the
  /// corner where a line starts, Play/Pause in the middle. Where they would
  /// touch there they stand side by side, along the longer side of the window.
  /// In one that has no room for two there is Play/Pause alone: Back is the
  /// system's as well.
  ({Rect? back, Rect play}) smallPlaces(TextDirection direction) {
    const gap = 8.0;
    final all = Offset.zero & window;
    final safe = safeArea.deflateRect(all);
    // A notch takes no more than there is.
    final room = safe.width < button || safe.height < button ? all : safe;
    Rect at(Offset center) =>
        Rect.fromCenter(center: center, width: button, height: button);

    final ltr = direction == TextDirection.ltr;
    final in_ = Offset(
      math.min(gap, (room.width - button) / 2) + button / 2,
      math.min(gap, (room.height - button) / 2) + button / 2,
    );
    final corner = at(
      Offset(ltr ? room.left + in_.dx : room.right - in_.dx, room.top + in_.dy),
    );
    final middle = at(room.center);
    if (!corner.inflate(gap).overlaps(middle)) {
      return (back: corner, play: middle);
    }

    final wide = room.width >= room.height;
    final long = wide ? room.width : room.height;
    if (long < 2 * button) return (back: null, play: middle);
    // Halfway between the middle and each end.
    final apart = math.min(long / 4, long / 2 - button / 2);
    final way = wide ? Offset(ltr ? apart : -apart, 0) : Offset(0, apart);
    return (back: at(room.center - way), play: at(room.center + way));
  }
}
