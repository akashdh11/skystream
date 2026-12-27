import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/testing.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  tearDown(() {
    SkyPlayerPlatform.factory = null;
    SkyPlayerMpv.config = const MpvEngineConfig();
  });

  test('what it can do is known before there is an engine', () async {
    for (final platform in MpvPlatform.values) {
      final fake = FakeMpvClient();
      SkyPlayerMpv.config = MpvEngineConfig(
        host: MpvHostInfo(platform: platform, programFolder: '/app'),
        clientFactory: fake.factory,
      );
      SkyPlayerMpv.registerWith();
      final capabilities = SkyPlayerPlatform.capabilities!;
      expect(capabilities.ownsWindow, platform != MpvPlatform.macos);
      if (platform != MpvPlatform.macos) continue;
      final engine = SkyPlayerPlatform.create();
      expect(engine.capabilities, capabilities);
      await engine.dispose();
    }
  });

  test('registerWith registers a factory that builds this engine', () async {
    final fake = FakeMpvClient();
    SkyPlayerMpv.registerWith();
    expect(SkyPlayerPlatform.isRegistered, isTrue);

    // What the app sets after that still counts.
    SkyPlayerMpv.config = MpvEngineConfig(clientFactory: fake.factory);
    final engine = SkyPlayerPlatform.create();
    expect(engine, isA<MpvPlayerEngine>());
    expect(engine.capabilities.name, 'mpv');
    await pumpEventQueue();
    expect(fake.initialOptions, isNotEmpty);
    await engine.dispose();
    expect(fake.isDestroyed, isTrue);
  });
}
