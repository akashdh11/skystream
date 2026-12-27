import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/core/logger/app_logger.dart' show talker;
import 'package:skystream/features/player/data/engine/missing_engine.dart';
import 'package:skystream/features/player/data/engine/player_engine_provider.dart';

void main() {
  tearDown(() => SkyPlayerPlatform.factory = null);

  /// What a player that opens on this platform gets.
  Future<PlayerEngine> played() async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final build = container.read(playerEngineBuilderProvider);
    final engine = build();
    await engine.dispose();
    return engine;
  }

  testWidgets(
    'the engine that registered itself plays',
    variant: TargetPlatformVariant.all(),
    (tester) async {
      SkyPlayerPlatform.register(FakePlayerEngine.new);
      expect(await played(), isA<FakePlayerEngine>());
    },
  );

  testWidgets(
    'without one nothing plays, and the log says why',
    variant: TargetPlatformVariant.all(),
    (tester) async {
      talker.cleanHistory();
      addTearDown(talker.cleanHistory);
      expect(await played(), isA<MissingEngine>());
      expect(
        talker.history.single.message,
        contains('No engine is registered on ${defaultTargetPlatform.name}'),
      );
    },
  );

  testWidgets('each player asks what is registered as it opens', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final build = container.read(playerEngineBuilderProvider);
    // Registered after the provider was read, as a package may be.
    SkyPlayerPlatform.register(FakePlayerEngine.new);
    final engines = [build(), build()];
    expect(engines, everyElement(isA<FakePlayerEngine>()));
    expect(engines.first, isNot(same(engines.last)));
    for (final engine in engines) {
      await engine.dispose();
    }
  });
}
