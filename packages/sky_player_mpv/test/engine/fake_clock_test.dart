import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_clock.dart';

void main() {
  // Flutter holds back what comes after 12 KB in one second, with a timer. That
  // second is a real one: only a fast computer gets there.
  test('a long log leaves no timer', () {
    final print = debugPrint;
    final lines = <String>[];
    runZoned(
      () => onFakeClock((clock) {
        for (var i = 0; i < 400; i++) {
          debugPrint('mpv: [vd] warn: Error while decoding frame! $i');
        }
        expect(clock.timers, 0);
      }),
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => lines.add(line),
      ),
    );
    expect(lines, hasLength(400));
    expect(debugPrint, same(print));
  });
}
