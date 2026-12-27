/// Which engine plays: the one that registered itself with [SkyPlayerPlatform]
/// for this platform, or none ([MissingEngine]).
library;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../../../../core/logger/app_logger.dart' show talker;
import 'missing_engine.dart';

part 'player_engine_provider.g.dart';

/// Makes the engine that one player session owns.
typedef PlayerEngineBuilder = PlayerEngine Function();

/// The registered engine. A platform without one can't play: the log says why,
/// and the viewer that it is so.
PlayerEngine buildPlayerEngine() {
  if (SkyPlayerPlatform.isRegistered) return SkyPlayerPlatform.create();
  talker.error(
    '[Player] No engine is registered on ${defaultTargetPlatform.name}: '
    'nothing can be played.',
  );
  return MissingEngine();
}

/// How a player session gets its engine. A test overrides it to hand the
/// player a fake one.
@Riverpod(keepAlive: true)
PlayerEngineBuilder playerEngineBuilder(Ref ref) => buildPlayerEngine;
