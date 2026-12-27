// expectLogHoldsNone (plan 3A, Task 3A-8): the check that nothing talker has
// logged holds a key or an address. It reads every entry's message,
// exception, error and stack, and names what it finds without quoting it.
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/logger/app_logger.dart'
    show kAppLogHistoryLimit, talker;

import 'test_logging.dart';

/// A made-up value, planted in one field of one entry.
const _needle = 'needle-3a8-x9';

/// An exception whose text holds [text].
final class _Thrown implements Exception {
  const _Thrown(this.text);

  final String text;

  @override
  String toString() => 'thrown: $text';
}

/// The failure [check] ends in.
TestFailure _failureOf(void Function() check) {
  try {
    check();
  } on TestFailure catch (failure) {
    return failure;
  }
  fail('the check passed');
}

void main() {
  testLogging('expectLogHoldsNone passes when no entry holds a needle', (
    tester,
  ) async {
    talker
      ..warning('tmdb: list failed (refused)')
      ..error(
        'a failure',
        const _Thrown('nothing to see'),
        StackTrace.fromString('#0      main (file:///a.dart:1:1)'),
      )
      ..handle(StateError('nothing to see'));
    expectLogHoldsNone(['api_key', _needle]);
  });

  testLogging(
    'expectLogHoldsNone finds a needle in a message, an exception, an error '
    'and a stack, and quotes none',
    (tester) async {
      // Each logs the needle in one field of one entry, and nowhere else: the
      // middle one of three, so that neither the first entry nor the last is
      // all the check reads.
      final plants = <String, void Function()>{
        'message': () => talker.warning('a line holding $_needle'),
        'exception': () => talker.warning('a line', const _Thrown(_needle)),
        'error': () => talker.handle(StateError(_needle)),
        'stack': () => talker.warning(
          'a line',
          null,
          StackTrace.fromString('#0      main (file:///$_needle.dart:1:1)'),
        ),
      };
      // The field a plant's needle is found in, where it is not the planted
      // one: talker's history keeps an error's text, never the error, in the
      // field a TalkerLog shows, its exception (Ruling 3H-31).
      const foundIn = {'error': 'exception'};
      for (final MapEntry(key: field, value: plant) in plants.entries) {
        talker
          ..cleanHistory()
          ..info('a clean line before');
        plant();
        talker.info('a clean line after');
        final failure = _failureOf(
          () => expectLogHoldsNone(['api_key', _needle]),
        );
        expect(
          failure.message,
          contains(
            'entry 1 (${field == 'error' ? 'error' : 'warning'}): '
            'its ${foundIn[field] ?? field} holds needle 1',
          ),
          reason: field,
        );
        expect(failure.message, isNot(contains(_needle)), reason: field);
      }
    },
  );

  testLogging('expectLogHoldsNone fails at once on an empty needle', (
    tester,
  ) async {
    final failure = _failureOf(() => expectLogHoldsNone(['api_key', '']));
    expect(failure.message, contains('needle 1 is empty'));
  });

  // Ruling 3A-50 (M5): talker's history keeps its newest entries alone, so a
  // full one may have dropped the very entry that held a needle.
  testLogging("expectLogHoldsNone fails once talker's history is full, since "
      'an entry it dropped cannot be read', (tester) async {
    for (var i = 1; i < kAppLogHistoryLimit; i++) {
      talker.info('a clean line, $i');
    }
    expectLogHoldsNone(['api_key', _needle]);
    talker.info('the line that fills it');
    final failure = _failureOf(() => expectLogHoldsNone(['api_key', _needle]));
    expect(failure.message, contains('full, at $kAppLogHistoryLimit entries'));
  });
}
