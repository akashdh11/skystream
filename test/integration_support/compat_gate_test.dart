// The device compatibility suite's gate (plan 2K, Task 2K-8's fix round;
// Ruling 2K-41, m1: integration_test/compat/compat_set.dart and
// compat_rig.dart). The suite runs only under --dart-define=COMPAT_E2E=true,
// so CI's smoke, which builds and starts every device suite, skips it and
// sets nothing up: no rig, no server, no probe of a real host.
//
// A host run takes no define. So here the gate is shut, the reason each of
// the entry's cases skips with names the define, and the rig's gated open
// sets nothing up. An always-on gate, or a gated open that opens anyway,
// fails it.

import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/compat/compat_rig.dart';
import '../../integration_test/compat/compat_set.dart';

void main() {
  test('the device suite runs only under COMPAT_E2E: without it the gate is '
      'shut, each case skips naming the define, and the rig opens '
      'nothing', () async {
    expect(compatDefine, 'COMPAT_E2E');
    expect(compatTests, isFalse, reason: 'a host run takes no define');
    expect(
      compatSkip,
      'the compatibility suite runs with --dart-define=COMPAT_E2E=true',
    );

    // Whatever the gated open makes is taken back, should a fault open it.
    final undo = <Future<void> Function()>[];
    addTearDown(() async {
      for (final step in undo.reversed) {
        await step();
      }
    });
    final plain = <String>{};
    expect(await CompatRig.openUnderGate(undo, plain: plain), isNull);
    expect(undo, isEmpty, reason: 'nothing was set up, so nothing to undo');
    expect(plain, isEmpty, reason: 'no server was started');
  });
}
