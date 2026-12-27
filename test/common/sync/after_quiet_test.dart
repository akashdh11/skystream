import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/sync/after_quiet.dart';

void main() {
  test('only the first press after five minutes without any is told of', () {
    fakeAsync((async) {
      var told = 0;
      final presses = AfterQuiet(() => told++);

      /// Whether a press [time] after the last one is told of.
      bool isTold(Duration time) {
        async.elapse(time);
        final before = told;
        presses.press();
        return told > before;
      }

      expect(isTold(const Duration(minutes: 4)), isFalse);
      expect(isTold(const Duration(minutes: 4)), isFalse);
      expect(isTold(const Duration(minutes: 5)), isTrue);
      expect(isTold(Duration.zero), isFalse);
      expect(isTold(const Duration(seconds: 299)), isFalse);
      expect(isTold(const Duration(hours: 8)), isTrue);
      expect(async.pendingTimers, isEmpty);
    });
  });
}
