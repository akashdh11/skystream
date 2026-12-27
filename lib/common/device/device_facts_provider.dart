import 'dart:ffi' show IntPtr, sizeOf;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/core/providers/device_memory.dart';

part 'device_facts_provider.g.dart';

/// The device facts for a device whose [profile] and [memory] have been read.
///
/// - [DeviceFacts.isTv] and [DeviceFacts.isDesktopOs] come from [profile].
/// - [DeviceFacts.osLowRamFlag] is the OEM's low-RAM verdict in [memory].
/// - [DeviceFacts.is32BitUserland] is [is32BitProcess].
/// - [DeviceFacts.totalRamMb] is the RAM the profile reports, else the RAM the
///   memory reading reports. When neither has any, a desktop OS counts as
///   8,192 MB and everything else as 2,048 MB: a desktop that cannot say is
///   not taken for a weak one, and a TV stick or a phone is not taken for a
///   strong one.
DeviceFacts deviceFactsFrom({
  required DeviceProfile profile,
  required DeviceMemory memory,
  required bool is32BitProcess,
}) => DeviceFacts(
  isTv: profile.isTv,
  isDesktopOs: profile.isDesktopOS,
  osLowRamFlag: memory.lowRam,
  is32BitUserland: is32BitProcess,
  totalRamMb:
      profile.physicalRamMb ??
      memory.totalMb ??
      (profile.isDesktopOS ? 8192 : 2048),
);

/// Reads the device's profile and memory, in parallel, and builds its facts.
///
/// Start-up calls this before the first frame and overrides
/// [deviceFactsProvider] with the result. The reads go through platform
/// channels on most platforms, so the Flutter bindings have to be initialised
/// first.
///
/// [readProfile] and [readMemory] are for tests. They read the device with
/// [readDeviceProfile] and [readDeviceMemory] unless given. On Android the
/// profile read also reads the memory, to set its tier, so the memory is read
/// twice there; the total and the low-RAM flag, the two answers used here, do
/// not change between the reads.
///
/// If a read fails, this throws a [ParallelWaitError] once both reads have
/// finished, not the read's own error: that one is among its `errors`.
///
/// [is32BitProcess] is whether the app runs as a 32-bit process. It is true
/// for the armeabi-v7a build even on a 64-bit OS: the app runs as a 32-bit
/// process, so the size of a pointer is read, not the OS's word size. It is
/// read that way unless given.
Future<DeviceFacts> readDeviceFacts({
  Future<DeviceProfile> Function()? readProfile,
  Future<DeviceMemory> Function()? readMemory,
  bool? is32BitProcess,
}) async {
  final (profile, memory) = await (
    (readProfile ?? readDeviceProfile)(),
    (readMemory ?? readDeviceMemory)(),
  ).wait;
  return deviceFactsFrom(
    profile: profile,
    memory: memory,
    is32BitProcess: is32BitProcess ?? (sizeOf<IntPtr>() == 4),
  );
}

/// What the app knows about the device it runs on: its RAM class and the
/// limits that follow from it.
///
/// Start-up reads the facts with [readDeviceFacts] and overrides this provider
/// with them. Until then the provider throws an [UnimplementedError], which a
/// reader gets wrapped in Riverpod's `ProviderException`.
@Riverpod(keepAlive: true)
DeviceFacts deviceFacts(Ref ref) =>
    throw UnimplementedError('deviceFactsProvider is overridden at start-up');
