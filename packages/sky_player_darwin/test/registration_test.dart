import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_darwin/src/surface.dart';
import 'package:sky_player_platform_interface/pigeon.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => SkyPlayerPlatform.factory = null);

  test('once registered it is the engine that plays, with its own surface', () {
    expect(SkyPlayerPlatform.isRegistered, isFalse);

    SkyPlayerDarwin.registerWith();
    // For the settings page, before a player is there.
    expect(SkyPlayerPlatform.capabilities, darwinGeneralCapabilities);

    final engine = SkyPlayerPlatform.create();
    expect(engine, isA<PigeonPlayerEngine>());
    expect(engine.capabilities, darwinGeneralCapabilities);
    expect((engine as PigeonPlayerEngine).surfaceBuilder, buildDarwinSurface);
    // Each player is another one.
    expect(SkyPlayerPlatform.create(), isNot(same(engine)));
  });

  testWidgets('shows and empties its disk cache', (tester) async {
    const channel = MethodChannel('dev.akash.skyplayer/disk_cache');
    final messenger = tester.binding.defaultBinaryMessenger;
    final asked = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked.add(call.method);
      return call.method == 'bytes' ? 1234 : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    expect(await SkyPlayerDarwin.diskCacheBytes(), 1234);
    await SkyPlayerDarwin.clearDiskCache();
    await SkyPlayerDarwin.forgetLastFilm();
    expect(asked, ['bytes', 'clear', 'forget']);
  });
}
