import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

void main() {
  test('jsHeapSafeMaxMb follows the RAM: a quarter between 256 and 512, 128 under 1 GB', () {
    for (final (totalMb, safeMax) in [
      (512, 128),
      (1023, 128),
      (1024, 256),
      (2048, 512),
      (4096, 512),
      (8192, 512),
    ]) {
      final limits = RuntimeLimits.forDevice(
        ramClass: RamClass.mid,
        totalRamMb: totalMb,
      );
      expect(limits.jsHeapSafeMaxMb, safeMax, reason: '$totalMb MB');
    }
  });

  test('jsHeapSafeMaxMb takes part in equality, hashing and toString', () {
    RuntimeLimits limits(int safeMax) => RuntimeLimits(
      jsConcurrency: 2,
      cs3Concurrency: 1,
      jsHeapStartMb: 64,
      jsHeapSafeMaxMb: safeMax,
      botCheckPages: 1,
      imageMemoryCacheMb: 42,
    );
    expect(limits(256), limits(256));
    expect(limits(256).hashCode, limits(256).hashCode);
    expect(limits(256), isNot(limits(512)));
    expect(limits(256).toString(), contains('jsHeapSafeMaxMb: 256'));
  });

  // The low class has one figure, the cap at a 1080p display, which the app
  // scales to its display (Ruling 3B-21): its RAM bounds it there, and does not
  // size it here. A TV of the low class has a figure of its own (plan 3E's N9),
  // below.
  test("the low class's cap is kLowClassImageCacheMb whatever its RAM, an OEM-flagged 3 GB device's included", () {
    for (final totalMb in [512, 1024, 1536, 2048, 3072]) {
      expect(
        RuntimeLimits.forDevice(
          ramClass: RamClass.low,
          totalRamMb: totalMb,
        ).imageMemoryCacheMb,
        kLowClassImageCacheMb,
        reason: '$totalMb MB',
      );
    }
    const flagged = DeviceFacts(
      isTv: false,
      isDesktopOs: false,
      osLowRamFlag: true,
      is32BitUserland: true,
      totalRamMb: 3072,
    );
    expect(
      [flagged.ramClass, flagged.limits.imageMemoryCacheMb],
      [RamClass.low, kLowClassImageCacheMb],
    );
  });

  // Plan 3E's lever 2 (Task 3E-13; Rulings 3E-24 and 3E-28, N9): TV-low, a TV
  // of the low class, decodes its hero's backdrops at ¾, so its cap is its
  // own, measured with them; a phone of the low class keeps whole backdrops
  // and the low class's cap, whose floors were measured with whole ones.
  test('kTvLowBackdropDecodeScale is ¾', () {
    expect(kTvLowBackdropDecodeScale, 0.75);
  });

  test('a TV of the low class gets kTvLowImageCacheMb, and every other device of the low class kLowClassImageCacheMb', () {
    for (final totalMb in [512, 1024, 1536, 2048, 3072]) {
      final tv = RuntimeLimits.forDevice(
        ramClass: RamClass.low,
        totalRamMb: totalMb,
        isTv: true,
      );
      final other = RuntimeLimits.forDevice(
        ramClass: RamClass.low,
        totalRamMb: totalMb,
        isTv: false,
      );
      expect(
        [
          tv.imageMemoryCacheMb,
          other.imageMemoryCacheMb,
          RuntimeLimits.forDevice(
            ramClass: RamClass.low,
            totalRamMb: totalMb,
          ).imageMemoryCacheMb,
        ],
        [kTvLowImageCacheMb, kLowClassImageCacheMb, kLowClassImageCacheMb],
        reason: '$totalMb MB: a TV, a device that is none, and one not said',
      );
      // The cap alone differs.
      expect(
        [
          tv.jsConcurrency,
          tv.cs3Concurrency,
          tv.jsHeapStartMb,
          tv.jsHeapSafeMaxMb,
          tv.botCheckPages,
        ],
        [
          other.jsConcurrency,
          other.cs3Concurrency,
          other.jsHeapStartMb,
          other.jsHeapSafeMaxMb,
          other.botCheckPages,
        ],
        reason: '$totalMb MB',
      );
    }
    // An OEM-flagged 3 GB TV is TV-low, by its flag.
    const flaggedTv = DeviceFacts(
      isTv: true,
      isDesktopOs: false,
      osLowRamFlag: true,
      is32BitUserland: true,
      totalRamMb: 3072,
    );
    expect(
      [flaggedTv.ramClass, flaggedTv.limits.imageMemoryCacheMb],
      [RamClass.low, kTvLowImageCacheMb],
    );
    // Above the low class a TV is any device: a 24th of its RAM.
    for (final (ramClass, totalMb) in [
      (RamClass.mid, 3072),
      (RamClass.high, 8192),
    ]) {
      expect(
        RuntimeLimits.forDevice(
          ramClass: ramClass,
          totalRamMb: totalMb,
          isTv: true,
        ).imageMemoryCacheMb,
        imageCacheMbForRam(totalMb),
        reason: '${ramClass.name} TV',
      );
    }
  });

  // Plan 3G (Task 3G-10b; Ruling 3G-13): DeviceFacts.isTvLow is TV-low's one
  // predicate. forDevice keeps its parameters, the class, the RAM and whether
  // the device is a TV, and reads TV-low from them itself: this case holds its
  // reading to the predicate's, the facts handing forDevice their own values,
  // as DeviceFacts.limits does.
  test("forDevice gives TV-low's cap exactly when the matching DeviceFacts reads isTvLow, for every RAM class, TV or not, the OS's low-RAM flag on and off", () {
    // The case tells TV-low's cap by its figure, which no other device of
    // the low class gets.
    expect(
      kTvLowImageCacheMb,
      isNot(kLowClassImageCacheMb),
      reason: "TV-low's cap is its own",
    );
    // Each RAM class's ends.
    const ramsMb = [512, 2048, 2049, 4096, 4097, 16384];
    expect(
      {for (final totalMb in ramsMb) RamClass.fromTotalMb(totalMb)},
      RamClass.values.toSet(),
      reason: 'every RAM class',
    );
    final tvLow = <String>[];
    for (final totalMb in ramsMb) {
      for (final isTv in [false, true]) {
        for (final osLowRamFlag in [false, true]) {
          final facts = DeviceFacts(
            isTv: isTv,
            isDesktopOs: false,
            osLowRamFlag: osLowRamFlag,
            is32BitUserland: false,
            totalRamMb: totalMb,
          );
          final limits = RuntimeLimits.forDevice(
            ramClass: facts.ramClass,
            totalRamMb: facts.totalRamMb,
            isTv: facts.isTv,
          );
          expect(
            limits.imageMemoryCacheMb == kTvLowImageCacheMb,
            facts.isTvLow,
            reason: '$facts: ${limits.imageMemoryCacheMb} MB',
          );
          if (facts.isTvLow) tvLow.add('$facts');
        }
      }
    }
    // TV-low by its RAM, and by the flag whatever its RAM; never a device
    // that is no TV, nor a TV of the mid or high class.
    expect(tvLow, [
      'TV · 512 MB · low',
      'TV · 512 MB · low · low-RAM flag',
      'TV · 2048 MB · low',
      'TV · 2048 MB · low · low-RAM flag',
      'TV · 2049 MB · low · low-RAM flag',
      'TV · 4096 MB · low · low-RAM flag',
      'TV · 4097 MB · low · low-RAM flag',
      'TV · 16384 MB · low · low-RAM flag',
    ]);
  });

  // `forDevice` takes the class and the RAM apart, so the clamp's two ends show
  // on a mid device too.
  test(
    'mid and high keep imageCacheMbForRam: a 24th of the RAM, 32 to 96 MB',
    () {
      for (final (ramClass, totalMb, cacheMb) in [
        (RamClass.mid, 512, 32),
        (RamClass.mid, 1536, 64),
        (RamClass.mid, 2049, 85),
        (RamClass.mid, 4096, 96),
        (RamClass.high, 4097, 96),
        (RamClass.high, 16384, 96),
      ]) {
        expect(
          [
            RuntimeLimits.forDevice(
              ramClass: ramClass,
              totalRamMb: totalMb,
            ).imageMemoryCacheMb,
            imageCacheMbForRam(totalMb),
          ],
          [cacheMb, cacheMb],
          reason: '${ramClass.name}, $totalMb MB',
        );
      }
    },
  );
}
