import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

/// What `flutter test` runs around the test files of this folder, in place of
/// the package's own `test/flutter_test_config.dart`, which is not run for them:
/// a config file is the nearest one above a test.
///
/// It loads no font. Each test file here makes its isolate's first call to
/// `loadNfFonts` itself, with the defaults an app has or with another prefix,
/// which the package's own config would have made already with the prefix its
/// own test bundle needs.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await testMain();
}
