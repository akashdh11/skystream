import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/engine/film_quality.dart';
import 'package:sky_player_mpv/src/engine/mpv_quality.dart';

void main() {
  // mpv goes by the two numbers, and the engine by the quality.
  test('mpv takes the same pictures for large enough as the engine does', () {
    for (final screen in const [
      Size(1920, 1080),
      Size(2560, 1440),
      Size(3840, 2160),
      Size(1366, 768),
      Size(3456, 1924),
      Size(1080, 1920),
      Size(1024.5, 768.25),
    ]) {
      final (width, height) = enoughFor(screen);
      for (var lines = 90; lines <= 2400; lines += 6) {
        for (final wide in [lines * 4 ~/ 3, lines * 16 ~/ 9, lines * 12 ~/ 5]) {
          final quality = Quality(id: 'v:1', width: wide, height: lines);
          expect(
            wide >= width || lines >= height,
            quality.covers(screen),
            reason: '$wide x $lines on $screen',
          );
        }
      }
    }
  });
}
