import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sky_player_android/sky_player_android.dart'
    show SkyPlayerAndroid;
import 'package:skystream/app/storage/app_caches.dart' show forgetLastFilm;
import 'package:skystream/common/device/screen_quality.dart'
    show androidDisplaySizeProvider;
import 'package:skystream/common/playback/film_party.dart'
    show filmPartyProvider;
import 'package:skystream/common/playback/last_film.dart'
    show forgetLastFilmProvider;
import 'package:skystream/common/playback/picture_decoders.dart';
import 'package:skystream/common/playback/title_party.dart'
    show titlePartyProvider;
import 'package:skystream/common/playback/window_party.dart'
    show windowPartyProvider;
import 'package:skystream/features/party/party.dart'
    show appPartyOf, titlePartyOf, windowPartyOf;

/// The overrides around playing. What Android's engine knows of the device, beside
/// playing on it:
/// - `androidDisplaySizeProvider`, how large the screen really is;
/// - `pictureDecodersProvider`, what the device decodes.
///
/// What each engine keeps of the last film, for those who delete it:
/// `forgetLastFilmProvider`. And the watch party, for the player and for a title's
/// page.
///
/// None needs a player. The root `ProviderScope` takes them before the first
/// frame.
List<Override> playbackOverrides() => [
  androidDisplaySizeProvider.overrideWithValue(SkyPlayerAndroid.displaySize),
  pictureDecodersProvider.overrideWith((_) => _decoders()),
  forgetLastFilmProvider.overrideWithValue(forgetLastFilm),
  filmPartyProvider.overrideWith(appPartyOf),
  windowPartyProvider.overrideWith(windowPartyOf),
  titlePartyProvider.overrideWith(titlePartyOf),
];

Future<Map<PictureFormat, PictureDecoder>?> _decoders() async {
  if (defaultTargetPlatform != TargetPlatform.android) return null;
  try {
    return {
      for (final MapEntry(key: format, value: decoder)
          in (await SkyPlayerAndroid.pictureDecoders()).entries)
        PictureFormat.values.byName(format.name): PictureDecoder(
          isHardware: decoder.isHardware,
          hasTenBits: decoder.hasTenBits,
          maxHeight: decoder.maxHeight,
        ),
    };
  } on Object {
    // Android doesn't name them, and that isn't the same as having none.
    return null;
  }
}
