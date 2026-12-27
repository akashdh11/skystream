import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// What the engine of [platform] says of itself, as far as Settings asks.
///
/// Written off by hand from `kAndroidInitialCapabilities`,
/// `darwinGeneralCapabilities` and `mpvCapabilities`: the app may name no
/// engine's package.
EngineCapabilities newEngineOn(TargetPlatform platform) => switch (platform) {
  TargetPlatform.android || TargetPlatform.fuchsia => EngineCapabilities(
    name: 'media3',
    byteBudget: true,
    maxVolume: 2,
    audioPassthrough: true,
    audioCompressor: true,
    decoderModes: DecoderMode.values.toSet(),
    backgroundAudio: true,
    mediaSession: true,
    rendersTextSubtitles: true,
    subtitleStyleFields: SubtitleStyleField.values.toSet(),
  ),
  // It sends the lines, and the app draws them.
  TargetPlatform.iOS || TargetPlatform.macOS => const EngineCapabilities(
    name: 'aether',
    audioCompressor: true,
    decoderModes: {DecoderMode.auto, DecoderMode.swPlusHw},
    pip: true,
    backgroundAudio: true,
    mediaSession: true,
  ),
  TargetPlatform.windows || TargetPlatform.linux => EngineCapabilities(
    name: 'mpv',
    byteBudget: true,
    stats: true,
    maxVolume: 2,
    decoderModes: const {
      DecoderMode.auto,
      DecoderMode.hwPlusSw,
      DecoderMode.swPlusHw,
    },
    audioCompressor: true,
    toneMapping: true,
    deinterlace: true,
    // With a screen, which every computer that runs the app has.
    mediaSession: true,
    rendersTextSubtitles: true,
    subtitleStyleFields: SubtitleStyleField.values.toSet().difference(const {
      SubtitleStyleField.backgroundRadius,
      SubtitleStyleField.window,
    }),
  ),
};
