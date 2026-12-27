import 'dart:ui' show Size;

import '../engine/host_info.dart';
import '../sky_player_mpv.dart';

/// Has each engine that is made from now on count with a screen of [size], as if
/// one hung on this computer. Automatic quality goes by that; the film itself is
/// drawn where the window really is. What comes back ends it.
void Function() withScreen(Size size) {
  final config = SkyPlayerMpv.config;
  final host = config.host ?? MpvHostInfo.current();
  final screen = (size: size, scale: 1.0);
  SkyPlayerMpv.config = config.copyWith(
    host: MpvHostInfo(
      platform: host.platform,
      programFolder: host.programFolder,
      environment: host.environment,
      fileExists: host.fileExists,
      hasNetwork: host.hasNetwork,
      addresses: host.addresses,
      time: host.time,
      memory: host.memory,
      // Twice: of a single one mpv would say how big it really is.
      screens: () => [screen, screen],
    ),
  );
  return () => SkyPlayerMpv.config = config;
}
