import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';

void main() {
  tearDown(() => SkyPlayerPlatform.factory = null);

  test('no engine is registered at first', () {
    expect(SkyPlayerPlatform.isRegistered, isFalse);
    expect(SkyPlayerPlatform.capabilities, isNull);
    expect(SkyPlayerPlatform.create, throwsStateError);
  });

  test('a registered factory builds the engine', () {
    SkyPlayerPlatform.register(FakePlayerEngine.new);
    expect(SkyPlayerPlatform.isRegistered, isTrue);
    expect(SkyPlayerPlatform.create(), isA<FakePlayerEngine>());
  });

  test('what the engine can do is known without making one', () {
    const flags = EngineCapabilities(name: 'test', maxVolume: 2);
    var made = 0;
    SkyPlayerPlatform.register(() {
      made++;
      return FakePlayerEngine();
    }, capabilities: flags);
    expect(SkyPlayerPlatform.capabilities, flags);
    expect(made, 0);
  });

  test('a registration replaces the one before as a whole', () {
    SkyPlayerPlatform.register(
      FakePlayerEngine.new,
      capabilities: const EngineCapabilities(name: 'first'),
    );
    SkyPlayerPlatform.register(FakePlayerEngine.new);
    expect(
      SkyPlayerPlatform.capabilities,
      isNull,
      reason: "the first engine's flags say nothing of the second",
    );
  });

  test('taking the engine away takes its flags away', () {
    SkyPlayerPlatform.register(
      FakePlayerEngine.new,
      capabilities: const EngineCapabilities(name: 'test'),
    );
    SkyPlayerPlatform.factory = null;
    expect(SkyPlayerPlatform.isRegistered, isFalse);
    expect(SkyPlayerPlatform.capabilities, isNull);
  });
}
