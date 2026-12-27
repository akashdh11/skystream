// Where Back and Play/Pause stand in a window too small for the bars.
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/small_window.dart';

PlayerMetrics _of(
  Size window, {
  DeviceClass device = DeviceClass.phone,
  EdgeInsets insets = EdgeInsets.zero,
}) => PlayerMetrics(device: device, window: window, safeArea: insets);

void main() {
  test('a window is small once either side is', () {
    expect(SmallWindow.holds(const Size(280, 200)), isFalse);
    expect(SmallWindow.holds(const Size(279, 200)), isTrue);
    expect(SmallWindow.holds(const Size(280, 199)), isTrue);
    expect(SmallWindow.holds(const Size(1280, 120)), isTrue);
  });

  test('Back is in the corner where a line starts and Play in the middle', () {
    const window = Size(270, 190);
    final (:back, :play) = _of(window).smallPlaces(TextDirection.ltr);
    expect(back!.topLeft, const Offset(8, 8));
    expect(play.center, window.center(Offset.zero));
    final other = _of(window).smallPlaces(TextDirection.rtl);
    expect(other.back!.topRight, const Offset(262, 8));
    expect(other.play, play);
  });

  test('the two are as large as a finger needs, in the window, and apart, in '
      'every window with room for them', () {
    for (final device in DeviceClass.values) {
      for (final insets in [
        EdgeInsets.zero,
        const EdgeInsets.only(top: 24),
        const EdgeInsets.fromLTRB(30, 0, 30, 21),
      ]) {
        for (var width = 48.0; width <= 1200; width += 11) {
          for (var height = 48.0; height <= 700; height += 11) {
            final window = Size(width, height);
            if (!SmallWindow.holds(window)) continue;
            final metrics = _of(window, device: device, insets: insets);
            if (metrics.button > width || metrics.button > height) continue;
            for (final direction in TextDirection.values) {
              final (:back, :play) = metrics.smallPlaces(direction);
              final reason = '$device $window $insets $direction';
              final all = (Offset.zero & window).inflate(0.01);
              // A mouse needs less: WCAG 2.2 asks for 24.
              final touched =
                  device == DeviceClass.phone || device == DeviceClass.tablet;
              expect(
                play.shortestSide,
                greaterThanOrEqualTo(touched ? 48 : 24),
              );
              expect(all.expandToInclude(play), all, reason: reason);
              if (back == null) {
                // Whatever the notch takes, there is no room for two.
                final room = insets.deflateSize(window);
                final given =
                    room.width < metrics.button || room.height < metrics.button
                    ? window
                    : room;
                expect(
                  given.longestSide,
                  lessThan(2 * metrics.button),
                  reason: reason,
                );
                continue;
              }
              expect(back.size, play.size, reason: reason);
              expect(all.expandToInclude(back), all, reason: reason);
              expect(
                back.deflate(0.01).overlaps(play),
                isFalse,
                reason: reason,
              );
            }
          }
        }
      }
    }
  });

  test('neither is under a notch where there is room beside it', () {
    const insets = EdgeInsets.fromLTRB(30, 24, 30, 21);
    const window = Size(270, 190);
    final (:back, :play) = _of(
      window,
      insets: insets,
    ).smallPlaces(TextDirection.ltr);
    final safe = insets.deflateRect(Offset.zero & window);
    expect(safe.expandToInclude(back!), safe);
    expect(safe.expandToInclude(play), safe);
  });
}
