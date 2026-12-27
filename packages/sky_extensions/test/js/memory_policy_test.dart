import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';

void main() {
  const policy = JsMemoryPolicy(startMb: 64, safeMaxMb: 512);

  test('raised doubles the limit and stops at the safe maximum', () {
    expect(policy.raised(64), 128);
    expect(policy.raised(256), 512);
    expect(policy.raised(384), 512);
    expect(policy.raised(512), 512);
  });

  test('canRaise is true only below the safe maximum', () {
    expect(policy.canRaise(64), isTrue);
    expect(policy.canRaise(256), isTrue);
    expect(policy.canRaise(511), isTrue);
    expect(policy.canRaise(512), isFalse);
    expect(policy.canRaise(600), isFalse);
  });

  test('forLimits takes the start and safe maximum, the start never above the maximum', () {
    for (final ramClass in RamClass.values) {
      for (final totalMb in [512, 1024, 2048, 8192]) {
        final limits = RuntimeLimits.forDevice(
          ramClass: ramClass,
          totalRamMb: totalMb,
        );
        final p = JsMemoryPolicy.forLimits(limits);
        expect(p.safeMaxMb, limits.jsHeapSafeMaxMb);
        expect(
          p.startMb,
          lessThanOrEqualTo(p.safeMaxMb),
          reason: '$ramClass $totalMb',
        );
        expect(p.startMb, lessThanOrEqualTo(limits.jsHeapStartMb));
      }
    }
    final p = JsMemoryPolicy.forLimits(
      RuntimeLimits.forDevice(ramClass: RamClass.high, totalRamMb: 8192),
    );
    expect(p.startMb, 256);
  });

  test('forLimits clamps a start that is above the safe maximum', () {
    final p = JsMemoryPolicy.forLimits(
      RuntimeLimits.forDevice(ramClass: RamClass.high, totalRamMb: 512),
    );
    expect(p.safeMaxMb, 128);
    expect(p.startMb, 128);
  });
}
