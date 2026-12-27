/// A label is as long as whoever wrote it likes, and it is read on the UI's
/// isolate. Its cases are in the app's `stream_quality_sorter_test.dart`; here
/// is only how long the reading takes.
library;

import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

// By path: sky_core cannot depend on sky_test, which needs Flutter.
// ignore: avoid_relative_lib_imports
import '../../../sky_test/lib/thread_time.dart';

void main() {
  for (final (what, label, tier) in [
    ('100,000 digits', '1' * 100000, StreamQualityTier.unknown),
    // A pattern that starts anew at every digit takes the square of the
    // length: minutes for the first label, and seconds for these.
    ('digits and a dot', '${'1' * 20000}.', StreamQualityTier.unknown),
    (
      'digits and blanks',
      '${'1' * 20000}${' ' * 20000}',
      StreamQualityTier.unknown,
    ),
    ('seeds and blanks', 'seeds${' ' * 20000}', StreamQualityTier.unknown),
    ('a long count', '720p ${'1' * 20000} seeds', StreamQualityTier.q720),
  ]) {
    test('a label of $what is read in well under a second', () {
      final used = threadTime(
        () => expect(detectStreamQualityTier(label), tier),
      );
      expect(used.inMilliseconds, lessThan(1000));
    });
  }
}
