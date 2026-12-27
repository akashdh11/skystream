// Plan 5D (Task 5D-4; R3, R4): what is saved of a film that a site has in several
// sizes and languages.
import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show MethodChannel, PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts, StreamResult;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/downloads/stream_choice.dart';
import 'package:skystream/common/playback/picture_decoders.dart';

import '../../app/support/test_preferences.dart';

const _tv = DeviceFacts(
  isTv: true,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 2048,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('as high as the setting for the network in use says', () async {
    final prefs = await testPreferences();
    int? height({bool isMetered = false}) =>
        streamChoiceOf(prefs, isMetered: isMetered).atMost;
    // The owner, 26 December 2026: "go upto 4k", but not on mobile data.
    expect((height(), height(isMetered: true)), (null, 1080));
    await prefs.set(PrefKeys.playerWifiQuality, 'automatic');
    await prefs.set(PrefKeys.playerMobileQuality, 'automatic');
    expect((height(), height(isMetered: true)), (null, 1080));
    await prefs.set(PrefKeys.playerWifiQuality, 'q4k');
    await prefs.set(PrefKeys.playerMobileQuality, 'q480');
    expect((height(), height(isMetered: true)), (2160, 480));
    await prefs.set(PrefKeys.playerWifiQuality, 'any');
    await prefs.set(PrefKeys.playerMobileQuality, 'any');
    expect((height(), height(isMetered: true)), (null, null));
    for (final (said, height) in [('q360', 360), ('q720', 720)]) {
      for (final isMetered in [false, true]) {
        expect(heightOf(said, isMetered: isMetered), height);
      }
    }
  });

  test('mobile data is what the system calls so. An iPhone names neither '
      'while a VPN runs: that counts as mobile data', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('dev.fluttercommunity.plus/connectivity');
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });
    Future<bool> says(TargetPlatform system, List<String> kinds) {
      debugDefaultTargetPlatformOverride = system;
      messenger.setMockMethodCallHandler(channel, (_) async => kinds);
      return isOnMobileData();
    }

    for (final system in TargetPlatform.values) {
      expect(await says(system, ['mobile']), isTrue, reason: '$system');
      expect(await says(system, ['wifi']), isFalse, reason: '$system');
      expect(await says(system, ['ethernet']), isFalse, reason: '$system');
      expect(
        await says(system, ['other']),
        system == TargetPlatform.iOS,
        reason: '$system',
      );
    }
    const android = TargetPlatform.android;
    expect(await says(android, ['mobile', 'vpn']), isTrue);
    expect(await says(android, ['wifi', 'vpn']), isFalse);
    expect(await says(android, ['satellite']), isTrue);
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'none'),
    );
    expect(await isOnMobileData(), isTrue);
  });

  test("in the person's language, when they have chosen one", () async {
    final prefs = await testPreferences();
    List<String> languages() =>
        streamChoiceOf(prefs, isMetered: false).languages;
    expect(languages(), isEmpty);
    await prefs.set(PrefKeys.playerAudioLanguage, 'hi');
    expect(languages(), ['hi']);
    await prefs.set(PrefKeys.playerAudioLanguage, ' ');
    expect(languages(), isEmpty);
  });

  group('with what this device can show', () {
    Future<Map<String, int>> shown([
      Future<Map<PictureFormat, PictureDecoder>?> Function()? decoders,
    ]) async {
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(await testPreferences()),
          deviceFactsProvider.overrideWithValue(_tv),
          if (decoders != null)
            pictureDecodersProvider.overrideWith((ref) => decoders()),
        ],
        retry: (_, _) => null,
      );
      addTearDown(container.dispose);
      return (await container.read(streamChoiceProvider)()).showsAtMost;
    }

    test('as the system says it', () async {
      final most = await shown(
        () async => const {
          PictureFormat.hevc: PictureDecoder(
            isHardware: true,
            hasTenBits: true,
            maxHeight: 1080,
          ),
          PictureFormat.av1: PictureDecoder(
            isHardware: false,
            hasTenBits: true,
          ),
        },
      );
      expect((most['hvc1'], most['av01'], most['dvh1.05']), (1080, 0, 0));
    });

    test('and without an answer nothing is left out', () async {
      expect(await shown(), isEmpty);
      expect(await shown(() async => null), isEmpty);
      expect(
        await shown(() async => throw PlatformException(code: 'none')),
        isEmpty,
      );
      // It never comes. The person has pressed Download, and doesn't wait.
      expect(
        await shown(
          () => Completer<Map<PictureFormat, PictureDecoder>?>().future,
        ).timeout(const Duration(seconds: 10)),
        isEmpty,
      );
    });
  });

  test('a link says how high it is, by its number or its label', () {
    int? of(String source, {int? quality}) => heightOfLink(
      StreamResult(url: 'https://a.test/1', source: source, quality: quality),
    );
    expect(of('Server', quality: 1072), 1072);
    expect(of('Server 720p'), 720);
    expect(of('4K HDR'), 2160);
    expect(of('Server'), isNull);
    // One that adapts itself.
    expect(of('Server 1080p', quality: 0), isNull);
  });
}
