// The engine getJavascriptRuntime builds (plan 2I, Task 2I-9; Ruling 2I-23,
// M6): QuickJS on macOS, as on Linux and Windows. JavaScriptCore is left only
// to Android with forceJavascriptCoreOnAndroid, which no host test can reach.
// So on a Mac this pins the Apple branch, and on CI's Linux the Linux one.
// Needs LIBQUICKJSC_TEST_PATH, which tool/check.sh sets.
import 'package:flutter_js_ng/flutter_js.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('builds QuickJsRuntime2 on this host', () {
    final runtime = getJavascriptRuntime(xhr: false);
    addTearDown(runtime.dispose);
    expect(runtime, isA<QuickJsRuntime2>());
  });
}
