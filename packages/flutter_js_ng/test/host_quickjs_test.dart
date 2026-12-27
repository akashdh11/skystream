// QuickJS itself, built directly, which proves the host library is the QuickJS
// engine. getJavascriptRuntime builds the same on a Mac now (plan 2I).
import 'package:flutter_js_ng/quickjs/quickjs_runtime2.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late QuickJsRuntime2 runtime;

  setUp(() => runtime = QuickJsRuntime2());
  tearDown(() => runtime.dispose());

  test('evaluates arithmetic', () {
    expect(runtime.evaluate('1 + 1').rawResult, 2);
  });

  test('round-trips JSON', () {
    final result = runtime.evaluate("JSON.stringify({a: [1, 'x']})");
    expect(result.stringResult, '{"a":[1,"x"]}');
  });

  test(
    "reports the engine's own version string, for the bytecode cache key",
    () {
      final version = QuickJsRuntime2.engineVersion();
      expect(version, isNotEmpty);
      expect(version, matches(RegExp(r'^\d+\.\d+')));
    },
  );
}
