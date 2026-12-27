import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

List<int> numbers(RuntimeLimits l) => [
  l.jsConcurrency,
  l.cs3Concurrency,
  l.jsHeapStartMb,
  l.botCheckPages,
  l.imageMemoryCacheMb,
];

/// The low class's numbers at 1 GB, each one open to change for a single-field test.
RuntimeLimits limitsWith({
  int js = 2,
  int cs3 = 1,
  int heap = 64,
  int pages = 1,
  int cache = 42,
}) => RuntimeLimits(
  jsConcurrency: js,
  cs3Concurrency: cs3,
  jsHeapStartMb: heap,
  jsHeapSafeMaxMb: 256,
  botCheckPages: pages,
  imageMemoryCacheMb: cache,
);

/// A 3 GB phone with neither OEM flag nor 32-bit userland, each fact open to change.
DeviceFacts factsWith({
  bool tv = false,
  bool desktop = false,
  bool lowRamFlag = false,
  bool is32Bit = false,
  int ramMb = 3072,
}) => DeviceFacts(
  isTv: tv,
  isDesktopOs: desktop,
  osLowRamFlag: lowRamFlag,
  is32BitUserland: is32Bit,
  totalRamMb: ramMb,
);

void main() {
  test('2 GB and under is low, up to 4 GB is mid, above is high', () {
    expect(RamClass.fromTotalMb(1024), RamClass.low);
    expect(RamClass.fromTotalMb(2048), RamClass.low);
    expect(RamClass.fromTotalMb(2049), RamClass.mid);
    expect(RamClass.fromTotalMb(4096), RamClass.mid);
    expect(RamClass.fromTotalMb(4097), RamClass.high);
  });
  test('JS calls, CloudStream calls, JS heap MB, bot-check pages and image cache MB per class', () {
    expect(
      numbers(
        RuntimeLimits.forDevice(ramClass: RamClass.low, totalRamMb: 1024),
      ),
      [2, 1, 64, 1, kLowClassImageCacheMb],
    );
    expect(
      numbers(
        RuntimeLimits.forDevice(ramClass: RamClass.mid, totalRamMb: 3072),
      ),
      [4, 2, 128, 2, 96],
    );
    expect(
      numbers(
        RuntimeLimits.forDevice(ramClass: RamClass.high, totalRamMb: 16384),
      ),
      [8, 4, 256, 2, 96],
    );
  });
  test('imageCacheMbForRam is RAM / 24, clamped to 32-96 MB', () {
    expect(
      [
        imageCacheMbForRam(512),
        imageCacheMbForRam(1536),
        imageCacheMbForRam(2048),
        imageCacheMbForRam(2304),
      ],
      [32, 64, 85, 96],
    );
  });
  test("the OEM's low-RAM flag makes a device low whatever its RAM", () {
    const facts = DeviceFacts(
      isTv: true,
      isDesktopOs: false,
      osLowRamFlag: true,
      is32BitUserland: true,
      totalRamMb: 3072,
    );
    expect(facts.ramClass, RamClass.low);
    expect(
      facts.limits,
      RuntimeLimits.forDevice(
        ramClass: RamClass.low,
        totalRamMb: 3072,
        isTv: true,
      ),
    );
    // The low class's limits, its image cache's cap included: a TV of the low
    // class has one figure whatever its RAM, TV-low's (plan 3E's N9), where
    // 3072 / 24 would give 96.
    expect(numbers(facts.limits), [2, 1, 64, 1, kTvLowImageCacheMb]);
  });
  // Plan 3E's lever 2 (Task 3E-13; N9): the facts hand forDevice whether the
  // device is a TV, so a TV of the low class gets TV-low's cap, and a phone of
  // the low class the low class's.
  test("a TV's limits are a TV's: its low-class cap is kTvLowImageCacheMb", () {
    final tv = factsWith(tv: true, ramMb: 1024);
    final phone = factsWith(ramMb: 1024);
    expect(
      tv.limits,
      RuntimeLimits.forDevice(
        ramClass: RamClass.low,
        totalRamMb: 1024,
        isTv: true,
      ),
    );
    expect(
      [tv.limits.imageMemoryCacheMb, phone.limits.imageMemoryCacheMb],
      [kTvLowImageCacheMb, kLowClassImageCacheMb],
    );
    expect(
      phone.limits,
      RuntimeLimits.forDevice(ramClass: RamClass.low, totalRamMb: 1024),
    );
    // A TV above the low class: a 24th of its RAM, as any device.
    expect(
      factsWith(tv: true).limits.imageMemoryCacheMb,
      imageCacheMbForRam(3072),
    );
  });
  // Plan 3G (Task 3G-10b; Ruling 3G-13): TV-low, a TV of the low RAM class,
  // was written three times (plan 3E's M3). isTvLow is its one predicate,
  // which Home's screen and its hero read.
  test('isTvLow is a TV of the low RAM class, and nothing else', () {
    for (final (facts, tvLow, why) in [
      (factsWith(tv: true, ramMb: 1024), true, 'a 1 GB TV stick'),
      (factsWith(tv: true, ramMb: 2048), true, "a 2 GB TV, the class's top"),
      (factsWith(tv: true, ramMb: 2049), false, 'a TV just above the class'),
      (factsWith(tv: true, lowRamFlag: true), true, 'an OEM-flagged 3 GB TV'),
      (factsWith(tv: true, is32Bit: true, ramMb: 1024), true, 'a 32-bit stick'),
      (factsWith(tv: true), false, 'a 3 GB TV, of the mid class'),
      (factsWith(tv: true, ramMb: 16384), false, 'a TV of the high class'),
      (factsWith(ramMb: 1024), false, 'a 1 GB phone'),
      (factsWith(lowRamFlag: true), false, 'an OEM-flagged 3 GB phone'),
      (factsWith(desktop: true, ramMb: 1024), false, 'a 1 GB desktop'),
    ]) {
      expect(facts.isTvLow, tvLow, reason: why);
    }
    // Every combination of the five facts, at each RAM class's ends: TV-low
    // whenever a TV is of the low class, and never otherwise.
    for (final ramMb in [512, 2048, 2049, 4096, 4097, 16384]) {
      for (final tv in [false, true]) {
        for (final desktop in [false, true]) {
          for (final lowRamFlag in [false, true]) {
            for (final is32Bit in [false, true]) {
              final facts = factsWith(
                tv: tv,
                desktop: desktop,
                lowRamFlag: lowRamFlag,
                is32Bit: is32Bit,
                ramMb: ramMb,
              );
              expect(
                facts.isTvLow,
                tv && facts.ramClass == RamClass.low,
                reason: '$facts',
              );
            }
          }
        }
      }
    }
  });
  test('isWeak is the low RAM class, on any kind of device', () {
    for (final (facts, weak, why) in [
      (factsWith(tv: true, ramMb: 1024), true, 'a 1 GB TV stick'),
      (factsWith(tv: true, lowRamFlag: true), true, 'an OEM-flagged 3 GB TV'),
      (factsWith(ramMb: 1024), true, 'a 1 GB phone'),
      (factsWith(ramMb: 2048), true, "a 2 GB phone, the class's top"),
      (factsWith(lowRamFlag: true), true, 'an OEM-flagged 3 GB phone'),
      (factsWith(desktop: true, ramMb: 1024), true, 'a 1 GB desktop'),
      (factsWith(tv: true, ramMb: 2049), false, 'a TV just above the class'),
      (factsWith(ramMb: 2049), false, 'a phone just above the class'),
      (factsWith(is32Bit: true), false, 'a 32-bit phone of the mid class'),
      (factsWith(desktop: true, ramMb: 16384), false, 'a 16 GB desktop'),
    ]) {
      expect(facts.isWeak, weak, reason: why);
    }
  });
  test('without the flag the RAM decides', () {
    const facts = DeviceFacts(
      isTv: false,
      isDesktopOs: false,
      osLowRamFlag: false,
      is32BitUserland: false,
      totalRamMb: 3072,
    );
    expect(facts.ramClass, RamClass.mid);
  });
  test('without the flag a 16 GB device gets the high class limits', () {
    final facts = factsWith(ramMb: 16384);
    expect(facts.ramClass, RamClass.high);
    expect(numbers(facts.limits), [8, 4, 256, 2, 96]);
  });

  group('RuntimeLimits as a value', () {
    test('limits with the same five numbers are equal and hash alike', () {
      expect(limitsWith(), limitsWith());
      expect(limitsWith().hashCode, limitsWith().hashCode);
    });
    test('a difference in any one number makes them unequal', () {
      final others = [
        limitsWith(js: 3),
        limitsWith(cs3: 2),
        limitsWith(heap: 65),
        limitsWith(pages: 2),
        limitsWith(cache: 43),
      ];
      for (final other in others) {
        expect(other, isNot(limitsWith()));
      }
    });
    test('toString names every number', () {
      expect(
        limitsWith().toString(),
        'RuntimeLimits(jsConcurrency: 2, cs3Concurrency: 1, jsHeapStartMb: 64, jsHeapSafeMaxMb: 256, botCheckPages: 1, imageMemoryCacheMb: 42)',
      );
    });
  });

  group('DeviceFacts as a value', () {
    test('facts with the same five values are equal and hash alike', () {
      expect(factsWith(), factsWith());
      expect(factsWith().hashCode, factsWith().hashCode);
    });
    test('a difference in any one value makes them unequal', () {
      final others = [
        factsWith(tv: true),
        factsWith(desktop: true),
        factsWith(lowRamFlag: true),
        factsWith(is32Bit: true),
        factsWith(ramMb: 3073),
      ];
      for (final other in others) {
        expect(other, isNot(factsWith()));
      }
    });
  });

  group('the DeviceFacts line for the session log', () {
    test(
      'a 1 GB TV stick with every flag set reads as the documented example',
      () {
        expect(
          factsWith(
            tv: true,
            lowRamFlag: true,
            is32Bit: true,
            ramMb: 1024,
          ).toString(),
          'TV · 1024 MB · low · 32-bit · low-RAM flag',
        );
      },
    );
    test('a flag that is false adds no part', () {
      expect(factsWith(tv: true, ramMb: 1024).toString(), 'TV · 1024 MB · low');
      expect(
        factsWith(tv: true, is32Bit: true, ramMb: 1024).toString(),
        'TV · 1024 MB · low · 32-bit',
      );
      expect(
        factsWith(tv: true, lowRamFlag: true, ramMb: 1024).toString(),
        'TV · 1024 MB · low · low-RAM flag',
      );
    });
    test('the kind is TV, else desktop, else mobile', () {
      expect(factsWith(tv: true).toString(), 'TV · 3072 MB · mid');
      expect(factsWith(desktop: true).toString(), 'desktop · 3072 MB · mid');
      expect(factsWith().toString(), 'mobile · 3072 MB · mid');
      expect(
        factsWith(tv: true, desktop: true).toString(),
        'TV · 3072 MB · mid',
      );
    });
    test(
      'the class shown is the one the facts decide, so the flag beats the RAM',
      () {
        expect(
          factsWith(lowRamFlag: true).toString(),
          'mobile · 3072 MB · low · low-RAM flag',
        );
        expect(
          factsWith(desktop: true, ramMb: 16384).toString(),
          'desktop · 16384 MB · high',
        );
      },
    );
  });
}
