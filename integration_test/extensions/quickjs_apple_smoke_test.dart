/// QuickJS runs on iOS and macOS (plan 2D, Ruling 2D-2).
///
/// The flutter_js_ng pods compile QuickJS into the plugin's framework, and
/// `DynamicLibrary.process()` finds its symbols there. Each check builds
/// [QuickJsRuntime2] directly, as the extension runtime's JS pool does.
///
/// ```
/// flutter test integration_test/extensions/quickjs_apple_smoke_test.dart \
///   -d DEVICE --flavor preview
/// ```
library;

import 'dart:io';
import 'dart:isolate';

import 'package:flutter_js_ng/quickjs/quickjs_runtime2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late QuickJsRuntime2 runtime;
  setUp(() => runtime = QuickJsRuntime2());
  tearDown(() => runtime.dispose());

  testWidgets('evaluates', (tester) async {
    expect(runtime.evaluate('1 + 1').rawResult, 2);
  });

  testWidgets('a 200 ms deadline interrupts a loop', (tester) async {
    runtime.setDeadline(const Duration(milliseconds: 200));
    final watch = Stopwatch()..start();
    final result = runtime.evaluate('while (true) {}');
    expect(result.isError, isTrue);
    expect(result.stringResult, contains('interrupted'));
    expect(watch.elapsed, greaterThan(const Duration(milliseconds: 100)));
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });

  testWidgets('a kill from another isolate interrupts a loop', (tester) async {
    runtime.evaluate('1');
    final address = runtime.killFlagAddress;
    expect(address, isNot(0));
    final up = ReceivePort();
    await Isolate.spawn(_killLater, (address, up.sendPort));
    await up.first;
    // A kill that never lands fails on the time below instead of hanging.
    runtime.setDeadline(const Duration(seconds: 10));
    final watch = Stopwatch()..start();
    final result = runtime.evaluate('while (true) {}');
    expect(result.isError, isTrue);
    expect(result.stringResult, contains('interrupted'));
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });

  testWidgets('a 16 MB limit refuses a 64 MB array', (tester) async {
    const limit = 16 * 1024 * 1024;
    final limited = QuickJsRuntime2(memoryLimit: limit);
    addTearDown(limited.dispose);
    final result = limited.evaluate('new Uint8Array(64 * 1024 * 1024)');
    expect(result.isError, isTrue);
    expect(result.stringResult, contains('out of memory'));
    expect(limited.memoryUsedBytes, inInclusiveRange(1, limit));
  });

  testWidgets('bytecode round-trips into another runtime', (tester) async {
    final bytes = runtime.compileToBytes('6 * 7');
    expect(bytes, isNotNull);
    expect(bytes, isNotEmpty);
    final other = QuickJsRuntime2();
    addTearDown(other.dispose);
    expect(other.evalBytes(bytes!).rawResult, 42);
  });
}

/// Runs on another isolate: reports in, waits 300 ms, then kills.
void _killLater((int, SendPort) args) {
  final (address, up) = args;
  up.send(null);
  sleep(const Duration(milliseconds: 300));
  QuickJsRuntime2.killAt(address);
}
