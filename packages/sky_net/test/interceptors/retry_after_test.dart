// The one reading of `Retry-After`, which RetryInterceptor and plan 3A's
// clients share (Ruling 3A-3): seconds, or an HTTP date measured against
// `clock.now()`. A past date is zero, an unreadable value null, and too many
// digits a year. The player's own `retryAfterOf` reads a past date and `0` as
// null, and is another rule.
import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_net/sky_net.dart';

/// A 429 whose `Retry-After` holds [values], or that has none when there are
/// none.
Response<dynamic> _answer(List<String> values) => Response<dynamic>(
  requestOptions: RequestOptions(path: '/x'),
  statusCode: 429,
  headers: Headers.fromMap({if (values.isNotEmpty) 'retry-after': values}),
);

Duration? _waitOf(String value) => retryAfterOfResponse(_answer([value]));

void main() {
  test('seconds are read as seconds', () {
    expect(_waitOf('3'), const Duration(seconds: 3));
    expect(_waitOf('120'), const Duration(minutes: 2));
    expect(_waitOf(' 7 '), const Duration(seconds: 7), reason: 'trimmed');
    expect(_waitOf('0'), Duration.zero, reason: 'no wait, not no answer');
    expect(
      retryAfterOfResponse(_answer(['3', '9'])),
      const Duration(seconds: 3),
      reason: 'a repeated header is read by its first value',
    );
  });

  test('an HTTP date is its distance from now, and a past one is zero', () {
    withClock(Clock.fixed(DateTime.utc(2026, 5, 4, 12)), () {
      expect(
        _waitOf('Mon, 04 May 2026 12:01:30 GMT'),
        const Duration(seconds: 90),
      );
      expect(_waitOf('Mon, 04 May 2026 12:00:00 GMT'), Duration.zero);
      expect(
        _waitOf('Mon, 04 May 2026 11:59:00 GMT'),
        Duration.zero,
        reason: 'a minute ago',
      );
    });
  });

  test('an unreadable value, an empty one and no header are null', () {
    // `Sun Nov ` is a date cut short after a space, on which `HttpDate.parse`
    // throws a RangeError unless the value is trimmed first.
    for (final value in [
      'soon',
      '-1',
      '+3',
      '1.5',
      '3 seconds',
      'Sun Nov ',
      '',
      '   ',
    ]) {
      expect(_waitOf(value), isNull, reason: '"$value"');
    }
    expect(retryAfterOfResponse(_answer(const [])), isNull, reason: 'none');
    expect(retryAfterOfResponse(null), isNull, reason: 'no response');
  });

  test('more digits than an int holds is a year', () {
    const year = Duration(days: 365);
    expect(_waitOf('99999999999999999999'), year);
    // 18446744073710 s fits an int, but not as microseconds in a Duration:
    // uncapped, it would wrap round to under half a second.
    expect(_waitOf('18446744073710'), year);
  });
}
