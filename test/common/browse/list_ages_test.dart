// Plan 3S (Task 3S-8; decision 14): when a page's lists are asked again by
// themselves. A list is due once it is as old as Home lets its own grow
// (kHomeFeedMaxAge), or was answered before a person's refresh; one with no
// answer is no old one. Time is package:clock's.
import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/browse/list_ages.dart';
import 'package:skystream/common/home/home_feed.dart' show kHomeFeedMaxAge;

final _start = DateTime.utc(2026, 12, 22, 20);

/// Runs [body] with the clock at [_start] and [after] more.
T _at<T>(Duration after, T Function() body) =>
    withClock(Clock.fixed(_start.add(after)), body);

void main() {
  test("a list is due from Home's age on, and no longer once it is answered "
      'again', () {
    final ages = ListAges<String>();
    _at(Duration.zero, () => ages.answered('a'));

    const justUnder = Duration(milliseconds: 1);
    expect(_at(kHomeFeedMaxAge - justUnder, () => ages.isDue('a')), isFalse);
    expect(_at(kHomeFeedMaxAge, () => ages.isDue('a')), isTrue);

    _at(kHomeFeedMaxAge, () {
      ages.answered('a');
      expect(ages.isDue('a'), isFalse);
    });
    expect(_at(kHomeFeedMaxAge * 2, () => ages.isDue('a')), isTrue);
  });

  test('a refresh makes every list answered before it due, at that very '
      'moment too, and none answered after it', () {
    final ages = ListAges<int>();
    _at(Duration.zero, () {
      ages
        ..answered(0)
        ..answered(1)
        ..refreshed()
        ..answered(1);
      expect(ages.isDue(0), isTrue);
      expect(ages.isDue(1), isFalse);
      ages.answered(0);
      expect(ages.isDue(0), isFalse);
    });
  });

  test('a list never answered, or forgotten, is not due', () {
    final ages = ListAges<String>();
    _at(Duration.zero, () {
      ages
        ..answered('gone')
        ..forget('gone')
        ..refreshed();
      expect(ages.isDue('gone'), isFalse);
      expect(ages.isDue('never'), isFalse);
    });
    expect(_at(kHomeFeedMaxAge, () => ages.isDue('gone')), isFalse);
  });
}
