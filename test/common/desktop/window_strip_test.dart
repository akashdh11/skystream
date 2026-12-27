// The strip at a window's top on Windows and Linux, and its buttons (the owner,
// 29 December 2026: they always stand in the corner).
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/desktop/window_strip.dart';

void main() {
  /// The least window (`kMinimumWindowSize`), and the first.
  const widths = [360.0, 1280.0];

  test('only Windows and Linux have one', () {
    expect(
      {
        for (final platform in TargetPlatform.values)
          platform: WindowStrip.of(platform)?.height,
      },
      {
        TargetPlatform.android: null,
        TargetPlatform.fuchsia: null,
        TargetPlatform.iOS: null,
        TargetPlatform.linux: 40,
        TargetPlatform.macOS: null,
        TargetPlatform.windows: 32,
      },
    );
  });

  test('on Windows the buttons are boxes of 46 by 32, flush in the corner', () {
    final places = WindowStrip.windows.placesIn(1280, mirrored: false);
    expect(
      {for (final MapEntry(:key, :value) in places.entries) key: value.target},
      {
        WindowButton.minimize: const Rect.fromLTRB(1142, 0, 1188, 32),
        WindowButton.maximize: const Rect.fromLTRB(1188, 0, 1234, 32),
        WindowButton.close: const Rect.fromLTRB(1234, 0, 1280, 32),
      },
    );
    for (final place in places.values) {
      expect(place.face, place.target);
    }
  });

  test('on Linux they are discs of 24, 10 from each other and from the side, '
      'pressed up to the edge', () {
    final places = WindowStrip.linux.placesIn(1280, mirrored: false);
    expect(
      {for (final MapEntry(:key, :value) in places.entries) key: value.face},
      {
        WindowButton.minimize: const Rect.fromLTRB(1178, 8, 1202, 32),
        WindowButton.maximize: const Rect.fromLTRB(1212, 8, 1236, 32),
        WindowButton.close: const Rect.fromLTRB(1246, 8, 1270, 32),
      },
    );
    expect(
      places[WindowButton.close]!.target,
      const Rect.fromLTRB(1241, 0, 1280, 40),
    );
  });

  test(
    'the other two come at the start of the three, which stay where they are; '
    'all five have room in the least window, side by side',
    () {
      for (final strip in WindowStrip.values) {
        for (final width in widths) {
          for (final mirrored in [false, true]) {
            final three = strip.placesIn(width, mirrored: mirrored);
            final five = strip.placesIn(
              width,
              mirrored: mirrored,
              shown: WindowButton.values.toSet(),
            );
            expect({
              for (final button in WindowButton.always) button: five[button],
            }, three);
            final targets = [for (final place in five.values) place.target];
            final order = mirrored ? targets.reversed.toList() : targets;
            for (final (index, target) in order.indexed) {
              expect(target.top, 0);
              expect(target.bottom, lessThanOrEqualTo(strip.height));
              expect(target.left, greaterThanOrEqualTo(0));
              expect(
                target.right,
                index + 1 < order.length ? order[index + 1].left : anything,
              );
            }
            final corner = five[WindowButton.close]!.target;
            expect(mirrored ? corner.left : corner.right, mirrored ? 0 : width);
          }
        }
      }
    },
  );

  test('each sign is lines within a square of 10, and says when a press would '
      'take something back', () {
    for (final button in WindowButton.values) {
      final off = WindowStrip.signOf(button, isOn: false);
      final on = WindowStrip.signOf(button, isOn: true);
      for (final (:lines, isFilled: _) in [off, on]) {
        for (final line in lines) {
          expect(line.length, greaterThan(1), reason: '$button');
          for (final point in line) {
            expect(point.dx, inInclusiveRange(0, 10), reason: '$button');
            expect(point.dy, inInclusiveRange(0, 10), reason: '$button');
          }
        }
      }
      expect(
        '${on.lines} ${on.isFilled}' == '${off.lines} ${off.isFilled}',
        button == WindowButton.minimize || button == WindowButton.close,
        reason: '$button',
      );
    }
  });
}
