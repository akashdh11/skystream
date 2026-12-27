/// When a service may be asked again (Ruling 6E-R16).
library;

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_data/sky_data.dart'
    show
        TrackerAlreadyThere,
        TrackerBlocked,
        TrackerEnded,
        TrackerNotFound,
        TrackerOffline,
        TrackerRateLimited,
        TrackerRefused,
        TrackerUnreadable,
        TrackerWrongApp;
import 'package:skystream/features/accounts/application/tracker_pace.dart';

void main() {
  late DateTime now;
  late TrackerPace pace;

  void paceTest(String description, void Function() body) =>
      test(description, () {
        now = DateTime.utc(2026, 12, 23);
        withClock(Clock(() => now), () {
          pace = TrackerPace();
          body();
        });
      });

  Duration? left() => pace.next?.difference(now);

  test('the wait doubles from half a minute to two hours', () {
    expect(
      [for (var count = 1; count <= 10; count++) trackerBackoff(count)],
      [
        const Duration(seconds: 30),
        const Duration(minutes: 1),
        const Duration(minutes: 2),
        const Duration(minutes: 4),
        const Duration(minutes: 8),
        const Duration(minutes: 16),
        const Duration(minutes: 32),
        const Duration(minutes: 64),
        const Duration(hours: 2),
        const Duration(hours: 2),
      ],
    );
    expect(trackerBackoff(1 << 40), const Duration(hours: 2));
  });

  paceTest('without an answer it waits longer each time, and an answer starts '
      'it over', () {
    expect(pace.next, isNull);
    for (final (why, wait) in [
      (const TrackerOffline(), const Duration(seconds: 30)),
      (const TrackerBlocked(), const Duration(minutes: 1)),
      (const TrackerWrongApp(), const Duration(minutes: 2)),
      (const TrackerEnded(), const Duration(minutes: 4)),
      (const TrackerRefused(), const Duration(minutes: 8)),
    ]) {
      pace.failed(why);
      expect(left(), wait, reason: why.kind);
      expect(pace.isQuiet, isFalse);
      now = now.add(wait);
      expect(pace.next, isNull);
    }

    pace
      ..failed(const TrackerOffline())
      ..answered();
    expect(pace.next, isNull);
    pace.failed(const TrackerOffline());
    expect(left(), const Duration(seconds: 30));
  });

  paceTest('what fails while the wait runs makes it no longer', () {
    for (var i = 0; i < 9; i++) {
      pace.failed(const TrackerOffline());
    }
    expect(left(), const Duration(seconds: 30));
    now = now.add(const Duration(seconds: 30));
    pace.failed(const TrackerOffline());
    expect(left(), const Duration(minutes: 1));
  });

  paceTest('a no to what was asked is an answer', () {
    for (final why in const [
      TrackerNotFound(),
      TrackerAlreadyThere(),
      TrackerUnreadable(),
    ]) {
      pace
        ..failed(const TrackerOffline())
        ..failed(why);
      expect(pace.next, isNull, reason: why.kind);
    }
  });

  paceTest('the quiet it asks for lasts, whatever else happens', () {
    pace.failed(const TrackerRateLimited(retryAfter: Duration(hours: 1)));
    pace
      ..networkBack()
      ..answered();
    expect(pace.isQuiet, isTrue);
    expect(left(), const Duration(hours: 1));
    expect(pace.quietLeft, const Duration(hours: 1));
    now = now.add(const Duration(hours: 1));
    expect(pace.isQuiet, isFalse);
    expect(pace.quietLeft, Duration.zero);

    // One that names no time, and one that names too much.
    pace.failed(const TrackerRateLimited());
    expect(left(), const Duration(seconds: 30));
    now = now.add(const Duration(minutes: 1));
    pace.failed(const TrackerRateLimited(retryAfter: Duration(days: 400)));
    expect(left(), const Duration(days: 1));
  });

  // It would be asked again at once, and again.
  paceTest(
    'a quiet of no time, or until one that is over, is not believed',
    () {
      const none = TrackerRateLimited(retryAfter: Duration.zero);
      pace.failed(none);
      expect(left(), const Duration(seconds: 30));
      expect(pace.isQuiet, isTrue);
      now = now.add(const Duration(seconds: 30));
      pace.failed(none);
      expect(left(), const Duration(minutes: 1));
    },
  );

  paceTest("a clock that is put back doesn't hold it for good", () {
    pace.failed(const TrackerRateLimited(retryAfter: Duration(hours: 1)));
    pace.failed(const TrackerOffline());
    now = now.subtract(const Duration(days: 30));
    expect(pace.next, isNull);
    expect(pace.isQuiet, isFalse);
  });
}
