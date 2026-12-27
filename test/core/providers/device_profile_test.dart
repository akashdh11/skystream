/// Which handsets and tablets turn when the app asks them to.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/providers/device_info_provider.dart';

void main() {
  test('an Android has the small window from 8 on, where it says so', () {
    const says = [
      'android.hardware.wifi',
      'android.software.picture_in_picture',
    ];
    expect(hasPip(androidSdk: 26, systemFeatures: says), isTrue);
    expect(hasPip(androidSdk: 25, systemFeatures: says), isFalse);
    expect(
      hasPip(androidSdk: 34, systemFeatures: ['android.hardware.wifi']),
      isFalse,
      reason: 'Android Go',
    );
  });

  // Measured on 2026-10-11 with the player's rotate button: both phones and
  // the API 35 tablet emulator turned; the iPad Pro 11-inch (M5) simulator on
  // iPadOS 26.5 and the API 36 emulator at 1600x2560 / 320 dpi stayed put.
  group('obeysOrientationRequests', () {
    test('a phone turns, on either platform', () {
      expect(
        obeysOrientationRequests(isIOS: false, isTablet: false, androidSdk: 36),
        isTrue,
      );
      expect(obeysOrientationRequests(isIOS: true, isTablet: false), isTrue);
    });

    test('an Android tablet turns before Android 16, and not from it', () {
      expect(
        obeysOrientationRequests(isIOS: false, isTablet: true, androidSdk: 35),
        isTrue,
      );
      expect(
        obeysOrientationRequests(isIOS: false, isTablet: true, androidSdk: 36),
        isFalse,
      );
      expect(
        obeysOrientationRequests(isIOS: false, isTablet: true, androidSdk: 37),
        isFalse,
      );
    });

    test('an iPad does not', () {
      expect(obeysOrientationRequests(isIOS: true, isTablet: true), isFalse);
    });
  });

  group('androidTier', () {
    test("the OEM's low-RAM verdict makes a device low, whatever its RAM", () {
      expect(androidTier(lowRam: true, physicalRamMb: 4096), DeviceTier.low);
    });

    test('without it, the RAM decides', () {
      expect(androidTier(lowRam: false, physicalRamMb: 1536), DeviceTier.low);
      expect(
        androidTier(lowRam: false, physicalRamMb: 4096),
        DeviceTier.standard,
      );
      expect(androidTier(lowRam: false, physicalRamMb: 8192), DeviceTier.high);
    });
  });

  // `flutter test` runs on the host, which CI keeps on Linux or macOS. The
  // Android and iOS branches read the OS and cannot run here.
  group('readDeviceProfile', () {
    test('on a desktop host is a desktop OS at the high tier', () async {
      final profile = await readDeviceProfile();
      expect(profile.isDesktopOS, isTrue);
      expect(profile.tier, DeviceTier.high);
    });

    // Most tests override the provider, so nothing else notices a provider
    // that stops reading the device.
    test('deviceProfileProvider answers what it reads', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final profile = await container.read(deviceProfileProvider.future);
      expect(profile.isDesktopOS, isTrue);
      expect(profile.tier, DeviceTier.high);
    });
  });
}
