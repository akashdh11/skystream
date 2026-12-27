import 'package:flutter_test/flutter_test.dart';

/// Matches the [StateError] a store's `peek` method throws before `warm()` has
/// completed. Its message names the store, as in `HistoryStore.warm() has not
/// completed`, so a test that passes the store's own name also pins which name
/// the store gives.
Matcher throwsNotWarm(String storeName) => throwsA(
  isA<StateError>().having(
    (error) => error.message,
    'message',
    '$storeName.warm() has not completed',
  ),
);
