import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  tearDown(() {
    SkyPlayerMpv.config = const MpvEngineConfig();
    SkyPlayerPlatform.factory = null;
  });

  void runOn(MpvPlatform platform) => SkyPlayerMpv.config = MpvEngineConfig(
    host: MpvHostInfo(platform: platform, programFolder: '/opt/app'),
  );

  test('registerForDevelopment registers the engine on macOS', () {
    runOn(MpvPlatform.macos);
    SkyPlayerMpv.registerForDevelopment();
    expect(SkyPlayerPlatform.isRegistered, isTrue);
  });

  for (final platform in [MpvPlatform.windows, MpvPlatform.linux]) {
    test('registerForDevelopment refuses ${platform.name}, and says why', () {
      runOn(platform);
      expect(
        SkyPlayerMpv.registerForDevelopment,
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            allOf(contains('macOS'), contains(platform.name)),
          ),
        ),
      );
      expect(SkyPlayerPlatform.isRegistered, isFalse);
    });
  }

  test('registerForDevelopment goes by this computer if told of no other', () {
    if (Platform.isMacOS) {
      SkyPlayerMpv.registerForDevelopment();
    } else {
      expect(SkyPlayerMpv.registerForDevelopment, throwsStateError);
    }
    expect(SkyPlayerPlatform.isRegistered, Platform.isMacOS);
  });
}
