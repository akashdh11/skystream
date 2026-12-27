// neverRetry, the `retry` of a provider whose failure someone has to see at
// once: a provider given it fails once, stays failed, and has no retry waiting.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/riverpod/never_retry.dart';

void main() {
  testWidgets(
    'a provider with retry: neverRetry fails once, stays failed, and has no retry waiting',
    (tester) async {
      var runs = 0;
      final failing = FutureProvider<void>((ref) async {
        runs++;
        throw Exception('the data layer failed');
      }, retry: neverRetry);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.listen(failing, (_, _) {});
      await tester.pump();
      expect(container.read(failing), isA<AsyncError<void>>());
      // Riverpod's own retry would start in 200 ms and keep the provider
      // loading; with no retry waiting, a timer left over fails the test.
      await tester.pump(const Duration(seconds: 30));
      expect(runs, 1);
      expect(container.read(failing), isA<AsyncError<void>>());
    },
  );
}
