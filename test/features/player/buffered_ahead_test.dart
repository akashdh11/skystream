import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/buffered_ahead.dart';

/// What the seek bar draws of the buffer.
void main() {
  group('turning it into a bar', () {
    test('the segment ends where the buffer runs out', () {
      final fraction = bufferedFraction(
        duration: const Duration(minutes: 100),
        reach: const Duration(minutes: 15),
      );

      expect(fraction, closeTo(0.15, 1e-9));
    });

    test('a buffer past the end of the film stops at the end', () {
      final fraction = bufferedFraction(
        duration: const Duration(minutes: 100),
        reach: const Duration(minutes: 104),
      );

      expect(fraction, 1.0);
    });

    test('a live stream has no length to measure against', () {
      expect(
        bufferedFraction(
          duration: Duration.zero,
          reach: const Duration(minutes: 15),
        ),
        isNull,
      );
    });

    test('no estimate draws no segment', () {
      expect(
        bufferedFraction(duration: const Duration(minutes: 100), reach: null),
        isNull,
      );
    });
  });
}
