import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

void main() {
  test('the lanes follow the RAM class: js and cloudstream from the limits, http 4, 8, 16', () {
    for (final (ramClass, js, cs, http) in [
      (RamClass.low, 2, 1, 4),
      (RamClass.mid, 4, 2, 8),
      (RamClass.high, 8, 4, 16),
    ]) {
      final limits = RuntimeLimits.forDevice(
        ramClass: ramClass,
        totalRamMb: 2048,
      );
      final lanes = LaneLimits.forDevice(limits, ramClass);
      expect(
        lanes,
        LaneLimits(js: js, cloudstream: cs, http: http),
        reason: '$ramClass',
      );
      expect(lanes[ExtensionLane.js], js);
      expect(lanes[ExtensionLane.cloudstream], cs);
      expect(lanes[ExtensionLane.http], http);
    }
  });

  test('a lane of zero is refused', () {
    expect(
      () => LaneLimits(js: 0, cloudstream: 1, http: 1),
      throwsA(isA<AssertionError>()),
    );
  });
}
