/// The Android player engine: Media3, for phones, tablets and TVs.
library;

import 'package:flutter/services.dart';
import 'package:sky_player_platform_interface/pigeon.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'src/android_capabilities.dart';
import 'src/picture_decoder.dart';
import 'src/sky_player_surface.dart';

export 'src/android_capabilities.dart';
export 'src/picture_decoder.dart';
export 'src/sky_player_surface.dart';

/// Makes the Android engine the one `SkyPlayerPlatform.create` gives.
abstract final class SkyPlayerAndroid {
  /// Flutter calls this at start-up, before `main`.
  static void registerWith() => SkyPlayerPlatform.register(
    () => PigeonPlayerEngine(
      initialCapabilities: kAndroidInitialCapabilities,
      surfaceBuilder: (_, playerId) => SkyPlayerSurface(playerId: playerId),
    ),
    capabilities: kAndroidInitialCapabilities,
  );

  /// No part of the port: no other engine has this cache.
  static const _diskCache = MethodChannel('dev.akash.skyplayer/disk_cache');

  /// How many bytes of films the engine's cache holds on the disk. It empties
  /// itself at the first film after each start of the app.
  static Future<int> diskCacheBytes() async =>
      (await _diskCache.invokeMethod<int>('bytes'))!;

  /// Empties that cache. A film that plays from it goes on, and fetches again
  /// what it still needs.
  static Future<void> clearDiskCache() => _diskCache.invokeMethod('clear');

  /// Lets go of what is loaded of the film that was closed last. On phones and
  /// tablets that stays for ten minutes, for whoever opens the film again, and
  /// counts in [diskCacheBytes]. For when nobody is to find it any more: another
  /// person takes the device, or the history is deleted.
  static Future<void> forgetLastFilm() => _diskCache.invokeMethod('forget');

  /// No part of the port either: only Android's devices differ so much.
  static const _decoders = MethodChannel('dev.akash.skyplayer/decoders');

  /// The formats that this device has a decoder of its own for. One that isn't
  /// in the map has none: the engine then decodes H.264, HEVC and AV1 on the
  /// processor, which a weak TV can't do in time, and a film in Dolby Vision's
  /// profile 5 has wrong colours or doesn't play.
  ///
  /// It needs no engine. Throws a [PlatformException] when Android doesn't name
  /// its decoders: then nothing is known, which isn't the same as none.
  static Future<Map<PictureFormat, PictureDecoder>> pictureDecoders() async {
    final all = (await _decoders.invokeMapMethod<String, Map<Object?, Object?>>(
      'pictures',
    ))!;
    return {
      for (final format in PictureFormat.values)
        if (all[format.name] case {
          'isHardware': final bool isHardware,
          'hasTenBits': final bool hasTenBits,
          'height': final int? height,
        })
          format: PictureDecoder(
            isHardware: isHardware,
            hasTenBits: hasTenBits,
            maxHeight: height,
          ),
    };
  }

  /// No part of the port: elsewhere Flutter's own size is the true one.
  static const _display = MethodChannel('dev.akash.skyplayer/display');

  /// How many pixels the display shows in the mode that it is in. Automatic
  /// quality goes by the same size.
  ///
  /// It is more than Flutter says on many TVs with 4K: their menus are drawn in
  /// 1080 lines, and the picture of a film still gets all 2160. On a phone or a
  /// tablet it doesn't turn with the device, so compare `shortestSide`.
  ///
  /// It needs no engine. Ask again when it matters: a TV can change its mode.
  static Future<Size> displaySize() async {
    final size = (await _display.invokeMapMethod<String, int>('size'))!;
    return Size(size['width']!.toDouble(), size['height']!.toDouble());
  }
}
