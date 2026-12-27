import 'dart:io' show HttpDate, HttpException;
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';

/// A year in seconds. A `Retry-After` of more is read as this: far past any
/// wait a policy allows, and small enough that a [Duration] built from it
/// cannot overflow.
const int _farOffSeconds = 365 * 24 * 60 * 60;

/// A `Retry-After` in seconds (`delay-seconds` in RFC 9110): digits only.
final RegExp _delaySeconds = RegExp(r'^\d+$');

/// The wait [response] asks for with `Retry-After`, or `null` if it asks for
/// none or in a form that cannot be read. See [readRetryAfter]; it is the
/// header's first value that counts.
Duration? retryAfterOfResponse(Response<dynamic>? response) =>
    readRetryAfter(response?.headers['retry-after']?.firstOrNull);

/// The wait that [value], a `Retry-After`, asks for, or `null` if there is none
/// or it cannot be read.
///
/// The header is read in either of its forms:
///
/// * **seconds,** digits only. More than a year, or more digits than an `int`
///   holds, is a year: a very long wait, not a bad header.
/// * **an HTTP date,** measured against `clock.now()` from `package:clock`, so
///   tests can drive it. A date that has passed asks for no wait: zero, not
///   `null`.
///
/// Anything else is `null`: an empty value, a sign, a fraction or words.
///
/// It is the one reading `RetryInterceptor`, the metadata clients and the
/// download engine share, for a retry's wait and for a 429's.
Duration? readRetryAfter(String? value) {
  // Trimmed because `HttpDate.parse` throws a `RangeError`, not an
  // `HttpException`, on a date cut short after a space, such as `Sun Nov `.
  final raw = value?.trim();
  if (raw == null || raw.isEmpty) {
    return null;
  }
  if (_delaySeconds.hasMatch(raw)) {
    // Too many digits for an int is a very long wait, not a bad header. The
    // cap keeps the Duration below from wrapping round to a short one.
    final seconds = int.tryParse(raw) ?? _farOffSeconds;
    return Duration(seconds: math.min(seconds, _farOffSeconds));
  }
  final date = _tryParseHttpDate(raw);
  if (date == null) {
    return null;
  }
  final wait = date.difference(clock.now());
  return wait.isNegative ? Duration.zero : wait;
}

/// [value] as an HTTP date, or `null` if it is not one.
DateTime? _tryParseHttpDate(String value) {
  try {
    return HttpDate.parse(value);
  } on HttpException {
    return null;
  }
}
