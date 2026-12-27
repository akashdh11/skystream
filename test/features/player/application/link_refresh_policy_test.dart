import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/application/link_refresh_policy.dart';

void main() {
  late DateTime now;
  setUp(() => now = DateTime.utc(2026, 12, 22, 20));

  void onTheClock(void Function() body) => withClock(Clock(() => now), body);

  test('a mirror may be asked for twice in ten minutes, and a third time once '
      'the first is ten minutes old', () {
    onTheClock(() {
      final policy = LinkRefreshPolicy();
      expect(policy.take(0), isTrue);
      now = now.add(const Duration(minutes: 4));
      expect(policy.take(0), isTrue);
      now = now.add(const Duration(minutes: 5, seconds: 59));
      expect(policy.take(0), isFalse);
      now = now.add(const Duration(seconds: 1));
      expect(policy.take(0), isTrue);
      expect(policy.take(0), isFalse, reason: 'the second still counts');
    });
  });

  test('each mirror has its own two, and another list starts anew', () {
    onTheClock(() {
      final policy = LinkRefreshPolicy();
      expect(
        [policy.take(0), policy.take(0), policy.take(0)],
        [true, true, false],
      );
      expect(policy.take(1), isTrue);
      policy.forget();
      expect(policy.take(0), isTrue);
    });
  });

  test('a mirror for which something has changed has its two again, and it '
      'alone', () {
    onTheClock(() {
      final policy = LinkRefreshPolicy();
      for (final row in [0, 0, 1, 1]) {
        policy.take(row);
      }
      policy.forgetRow(0);
      expect(policy.take(0), isTrue);
      expect(policy.take(1), isFalse);
    });
  });
}
