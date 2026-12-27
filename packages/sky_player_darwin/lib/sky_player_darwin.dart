/// The iOS and macOS player engine.
library;

import 'package:flutter/services.dart' show MethodChannel;
import 'package:sky_player_platform_interface/pigeon.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'src/capabilities.dart';
import 'src/surface.dart';

export 'src/capabilities.dart';
export 'src/diagnostics.dart';

/// Makes this package's engine the one that plays on iOS and macOS.
abstract final class SkyPlayerDarwin {
  /// Flutter calls it when the app starts.
  static void registerWith() => SkyPlayerPlatform.register(
    () => PigeonPlayerEngine(
      initialCapabilities: darwinGeneralCapabilities,
      surfaceBuilder: buildDarwinSurface,
    ),
    capabilities: darwinGeneralCapabilities,
  );

  /// No part of the port: not every engine has this cache.
  static const _diskCache = MethodChannel('dev.akash.skyplayer/disk_cache');

  /// How many bytes the films hold on the disk. Most of a film's part goes ten
  /// minutes after the film is over, see [forgetLastFilm]. The rest is what the
  /// app has left there because it was ended in the middle of one.
  static Future<int> diskCacheBytes() async =>
      (await _diskCache.invokeMethod<int>('bytes'))!;

  /// Removes that. A film that plays keeps its part until it is over.
  static Future<void> clearDiskCache() => _diskCache.invokeMethod('clear');

  /// What is loaded of a film is kept for ten minutes after it is closed: who
  /// opens it again goes on from there. This removes it earlier, for when
  /// nobody is to find it any more.
  static Future<void> forgetLastFilm() => _diskCache.invokeMethod('forget');
}
