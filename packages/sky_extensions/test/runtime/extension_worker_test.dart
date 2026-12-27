// The package's one way to start a worker (Ruling 2H-81): runExtensionWorker
// counts each worker while it is out, so a test driving the package on fake
// time can hold its clock until the worker answers.

import 'dart:io' show sleep;
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/src/runtime/extension_worker.dart';

/// Sleeps 200 ms on the worker, then answers its name.
String? _slow() {
  sleep(const Duration(milliseconds: 200));
  return Isolate.current.debugName;
}

/// Throws on the worker.
String _throwing() => throw StateError('the computation failed');

void main() {
  test('a worker is counted while it is out, under its debug name, and not '
      'once its answer is back', () async {
    expect(debugExtensionWorkersOut, 0);

    final answer = runExtensionWorker(_slow, debugName: 'counted worker');

    expect(debugExtensionWorkersOut, 1);
    expect(await answer, 'counted worker');
    expect(debugExtensionWorkersOut, 0);
  });

  test("a worker's throw comes back as its own, and the worker is counted "
      'out', () async {
    final answer = runExtensionWorker(_throwing, debugName: 'failing worker');

    expect(debugExtensionWorkersOut, 1);
    await expectLater(answer, throwsA(isA<StateError>()));
    expect(debugExtensionWorkersOut, 0);
  });
}
