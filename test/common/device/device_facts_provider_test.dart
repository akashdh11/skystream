import 'dart:async';
import 'dart:ffi' show IntPtr, sizeOf;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/providers/device_memory.dart';

void main() {
  test('a 1 GB Android TV stick with the low-RAM flag in a 32-bit process', () {
    final facts = deviceFactsFrom(
      profile: const DeviceProfile(
        isTv: true,
        physicalRamMb: 1024,
        tier: DeviceTier.low,
      ),
      memory: const DeviceMemory(totalMb: 1000, lowRam: true),
      is32BitProcess: true,
    );
    expect(
      facts,
      const DeviceFacts(
        isTv: true,
        isDesktopOs: false,
        osLowRamFlag: true,
        is32BitUserland: true,
        totalRamMb: 1024,
      ),
    );
    expect(facts.limits.jsConcurrency, 2);
    // A TV of the low class: TV-low's cap (plan 3E, N9).
    expect(facts.limits.imageMemoryCacheMb, kTvLowImageCacheMb);
  });
  test('a 1 GB Android phone keeps the low class\'s cap', () {
    final facts = deviceFactsFrom(
      profile: const DeviceProfile(physicalRamMb: 1024, tier: DeviceTier.low),
      memory: const DeviceMemory(totalMb: 1000),
      is32BitProcess: false,
    );
    expect([facts.isTv, facts.ramClass], [false, RamClass.low]);
    expect(facts.limits.imageMemoryCacheMb, kLowClassImageCacheMb);
  });
  test('the memory reading fills in RAM the profile does not have', () {
    final facts = deviceFactsFrom(
      profile: const DeviceProfile(isDesktopOS: true, tier: DeviceTier.high),
      memory: const DeviceMemory(totalMb: 16384),
      is32BitProcess: false,
    );
    expect(facts.totalRamMb, 16384);
  });
  test(
    'a desktop that reports no RAM counts as 8 GB; anything else as 2 GB',
    () {
      expect(
        deviceFactsFrom(
          profile: const DeviceProfile(isDesktopOS: true),
          memory: const DeviceMemory(),
          is32BitProcess: false,
        ).ramClass,
        RamClass.high,
      );
      expect(
        deviceFactsFrom(
          profile: const DeviceProfile(),
          memory: const DeviceMemory(),
          is32BitProcess: false,
        ).ramClass,
        RamClass.low,
      );
    },
  );
  test('readDeviceFacts reads the profile and the memory once each', () async {
    var profiles = 0, memories = 0;
    final facts = await readDeviceFacts(
      readProfile: () async {
        profiles++;
        return const DeviceProfile(isTv: true, physicalRamMb: 2048);
      },
      readMemory: () async {
        memories++;
        return const DeviceMemory();
      },
      is32BitProcess: false,
    );
    expect([profiles, memories], [1, 1]);
    expect(facts.isTv, isTrue);
  });
  test('deviceFactsProvider throws until start-up overrides it', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(() => container.read(deviceFactsProvider), throwsA(anything));
  });

  // Beyond the five above. Each test pins a clause they leave unchecked.
  test('the stand-ins for unknown RAM are exactly 8,192 MB and 2,048 MB', () {
    int ramOf(DeviceProfile profile) => deviceFactsFrom(
      profile: profile,
      memory: const DeviceMemory(),
      is32BitProcess: false,
    ).totalRamMb;
    expect(ramOf(const DeviceProfile(isDesktopOS: true)), 8192);
    // A TV is not a desktop: it gets the small stand-in.
    expect(ramOf(const DeviceProfile(isTv: true)), 2048);
    expect(ramOf(const DeviceProfile()), 2048);
  });
  test('a desktop with 16 GB is a desktop OS in the high class', () {
    final facts = deviceFactsFrom(
      profile: const DeviceProfile(isDesktopOS: true, tier: DeviceTier.high),
      memory: const DeviceMemory(totalMb: 16384),
      is32BitProcess: false,
    );
    expect(
      facts,
      const DeviceFacts(
        isTv: false,
        isDesktopOs: true,
        osLowRamFlag: false,
        is32BitUserland: false,
        totalRamMb: 16384,
      ),
    );
    expect(facts.ramClass, RamClass.high);
  });
  test('the low-RAM flag is the OEM verdict in the memory reading, not the tier', () {
    // Low by its RAM alone: the tier says low, but the OEM has not flagged it.
    final small = deviceFactsFrom(
      profile: const DeviceProfile(physicalRamMb: 1536, tier: DeviceTier.low),
      memory: const DeviceMemory(totalMb: 1536),
      is32BitProcess: false,
    );
    expect(small.osLowRamFlag, isFalse);
    expect(small.ramClass, RamClass.low);
    // Mid by its RAM, low because the OEM flagged it.
    final flagged = deviceFactsFrom(
      profile: const DeviceProfile(physicalRamMb: 3072, tier: DeviceTier.low),
      memory: const DeviceMemory(totalMb: 3072, lowRam: true),
      is32BitProcess: false,
    );
    expect(flagged.osLowRamFlag, isTrue);
    expect(flagged.ramClass, RamClass.low);
  });
  test(
    'readDeviceFacts starts both reads before either one finishes',
    () async {
      final profile = Completer<DeviceProfile>();
      final memory = Completer<DeviceMemory>();
      final started = <String>[];
      final facts = readDeviceFacts(
        readProfile: () {
          started.add('profile');
          return profile.future;
        },
        readMemory: () {
          started.add('memory');
          return memory.future;
        },
        is32BitProcess: false,
      );
      // Let any step that is queued run: a sequential read is still waiting for
      // the first one to finish, whichever it started with.
      await pumpEventQueue();
      expect(started, unorderedEquals(['profile', 'memory']));
      profile.complete(const DeviceProfile(isTv: true));
      memory.complete(const DeviceMemory());
      expect((await facts).isTv, isTrue);
    },
  );
  test('readDeviceFacts passes on the bitness it is given', () async {
    final facts = await readDeviceFacts(
      readProfile: () async => const DeviceProfile(),
      readMemory: () async => const DeviceMemory(),
      is32BitProcess: true,
    );
    expect(facts.is32BitUserland, isTrue);
  });
  test(
    'a read that fails fails readDeviceFacts once the other has finished',
    () async {
      final memory = Completer<DeviceMemory>();
      Object? failure;
      final facts = readDeviceFacts(
        readProfile: () async => throw StateError('no device info'),
        readMemory: () => memory.future,
        is32BitProcess: false,
      ).then<void>((_) {}, onError: (Object e) => failure = e);
      await pumpEventQueue();
      expect(failure, isNull, reason: 'the memory read has not finished');
      memory.complete(const DeviceMemory());
      await facts;
      expect(failure, isA<ParallelWaitError<Object?, Object?>>());
    },
  );
  test('with no readers and no bitness given, it reads this machine and this process', () async {
    final facts = await readDeviceFacts();
    // The tests run on a desktop host: Linux or macOS in CI.
    expect(facts.isDesktopOs, isTrue);
    expect(facts.isTv, isFalse);
    expect(facts.totalRamMb, greaterThan(0));
    expect(facts.is32BitUserland, sizeOf<IntPtr>() == 4);
  });
  test('the start-up error names the provider', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      () => container.read(deviceFactsProvider),
      throwsA(
        predicate<Object>(
          (e) => '$e'.contains('deviceFactsProvider is overridden at start-up'),
        ),
      ),
    );
  });
  test('overridden with a value, it returns that value', () {
    const facts = DeviceFacts(
      isTv: true,
      isDesktopOs: false,
      osLowRamFlag: true,
      is32BitUserland: true,
      totalRamMb: 1024,
    );
    final container = ProviderContainer(
      overrides: [deviceFactsProvider.overrideWithValue(facts)],
    );
    addTearDown(container.dispose);
    expect(container.read(deviceFactsProvider), same(facts));
  });
  test('the provider is kept alive when nobody listens', () async {
    // Not overridden: a provider that start-up overrides with a value is kept
    // whatever its own setting is. It throws, so it is listened to with an
    // error handler, so that the error is not reported as unhandled.
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container
        .listen(deviceFactsProvider, (_, _) {}, onError: (_, _) {})
        .close();
    await container.pump();
    expect(container.read(deviceFactsProvider.exists), isTrue);
  });
}
