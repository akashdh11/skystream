import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, immutable, setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts, RamClass;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineCapabilities, SkyPlayerPlatform, SubtitleStyleField;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/core/providers/device_info_provider.dart'
    show deviceProfileProvider;

part 'player_row_facts.g.dart';

/// How a person may choose the way a video is decoded.
enum DecodingChoice {
  /// Not at all.
  none,

  /// The device's decoder, or software.
  onOff,

  /// Each mode the engine has.
  modes,
}

/// What the player can do on this device, as far as a row of its settings has to
/// know, with no video open (contract 2).
///
/// Plain data. A row that asks nothing here is shown with every player on every
/// device.
@immutable
final class PlayerRowFacts {
  const PlayerRowFacts._({
    required this.gestures,
    required this.boost,
    required this.bufferSize,
    required this.largeBuffers,
    required this.decoding,
    required this.volumeButton,
    required this.pipButton,
    required this.rotateButton,
    required this.seekPictures,
    required this.stats,
    required this.subtitleStyle,
    this.audioPassthrough = false,
    this.toneMapping = false,
    this.deinterlace = false,
    this.nightMode = false,
    this.backgroundAudio = false,
  });

  /// The player with this [engine], on a [device] with [platform]. [turns] is
  /// whether the system turns the screen when the app asks, which matters on a
  /// phone or a tablet alone. [hasSmallWindow] is whether this Android has
  /// picture-in-picture.
  ///
  /// A flag alone would give a wrong row here and there: an engine that can
  /// choose its decoder on an Apple device has nothing to gain from it, and
  /// Android's picture-in-picture is the app's and not the engine's.
  factory PlayerRowFacts.of(
    EngineCapabilities engine,
    DeviceFacts device,
    TargetPlatform platform, {
    required bool turns,
    bool hasSmallWindow = true,
  }) {
    final touch = !device.isTv && !device.isDesktopOs;
    final apple =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
    return PlayerRowFacts._(
      gestures: touch,
      boost: engine.maxVolume > 1,
      bufferSize: engine.byteBudget,
      largeBuffers: device.ramClass != RamClass.low,
      decoding: apple || engine.decoderModes.length < 2
          ? DecodingChoice.none
          : platform == TargetPlatform.android && engine.decoderModes.length > 2
          ? DecodingChoice.modes
          : DecodingChoice.onOff,
      volumeButton: !device.isTv,
      pipButton:
          !device.isTv &&
          (engine.pip ||
              touch && platform == TargetPlatform.android && hasSmallWindow),
      rotateButton: touch && turns,
      seekPictures: touch && engine.seekPreviews,
      stats: engine.stats,
      // Where the engine only sends the lines, the app draws them itself.
      subtitleStyle: engine.rendersTextSubtitles
          ? engine.subtitleStyleFields
          : _everyField,
      // Only a TV has a receiver behind it.
      audioPassthrough: device.isTv && engine.audioPassthrough,
      toneMapping: engine.toneMapping,
      deinterlace: engine.deinterlace,
      nightMode: engine.audioCompressor,
      // Without the system's controls nobody could pause what they only hear.
      backgroundAudio: touch && engine.backgroundAudio && engine.mediaSession,
    );
  }

  static final Set<SubtitleStyleField> _everyField = SubtitleStyleField.values
      .toSet();

  /// Whether a finger on the picture does something: slides, taps twice, swipes.
  final bool gestures;

  /// Whether the player can be louder than what was recorded.
  final bool boost;

  /// Whether a person may choose how much is read ahead.
  final bool bufferSize;

  /// Whether the device has the memory for more than 128 MB of that.
  final bool largeBuffers;

  /// How a person may choose the way a video is decoded.
  final DecodingChoice decoding;

  /// Whether the player has a volume button that could be hidden.
  final bool volumeButton;

  /// Whether the player has a picture-in-picture button that could be hidden.
  final bool pipButton;

  /// Whether it has a button that turns the screen.
  final bool rotateButton;

  /// Whether a film goes on in its small window when its viewer leaves the app,
  /// unless they have hidden that button: where the app fills the screen.
  bool get pipOnLeaving => pipButton && gestures;

  /// Whether it can show pictures of the film while a finger drags its seek bar.
  final bool seekPictures;

  /// Whether it can say in numbers how the film plays.
  final bool stats;

  /// What of a subtitle's looks the player can change.
  final Set<SubtitleStyleField> subtitleStyle;

  /// Whether sound can go to a receiver as it was recorded.
  final bool audioPassthrough;

  /// Whether a person may choose how HDR is shown on an SDR screen.
  final bool toneMapping;

  /// Whether a person may choose if an interlaced picture is smoothed.
  final bool deinterlace;

  /// Whether the player can even out loud and quiet sound.
  final bool nightMode;

  /// Whether a video can play on while the phone shows another app.
  final bool backgroundAudio;

  @override
  bool operator ==(Object other) =>
      other is PlayerRowFacts &&
      other.gestures == gestures &&
      other.boost == boost &&
      other.bufferSize == bufferSize &&
      other.largeBuffers == largeBuffers &&
      other.decoding == decoding &&
      other.volumeButton == volumeButton &&
      other.pipButton == pipButton &&
      other.rotateButton == rotateButton &&
      other.seekPictures == seekPictures &&
      other.stats == stats &&
      other.audioPassthrough == audioPassthrough &&
      other.toneMapping == toneMapping &&
      other.deinterlace == deinterlace &&
      other.nightMode == nightMode &&
      other.backgroundAudio == backgroundAudio &&
      setEquals(other.subtitleStyle, subtitleStyle);

  @override
  int get hashCode => Object.hash(
    gestures,
    boost,
    bufferSize,
    largeBuffers,
    decoding,
    volumeButton,
    pipButton,
    rotateButton,
    seekPictures,
    stats,
    audioPassthrough,
    toneMapping,
    deinterlace,
    nightMode,
    backgroundAudio,
    Object.hashAllUnordered(subtitleStyle),
  );
}

/// The facts for the player this build opens a film with: the engine that is
/// registered for this platform. A build without one plays nothing, and has no
/// row for what an engine would have to be able to do.
///
/// Whether the system turns the screen is read from the device a moment after
/// start-up. Until then, and if it can't be read, there is no Rotate row.
@riverpod
PlayerRowFacts playerRowFacts(Ref ref) {
  final engine =
      SkyPlayerPlatform.capabilities ?? const EngineCapabilities(name: 'none');
  final device = ref.watch(deviceFactsProvider);
  final turns = ref.watch(
    deviceProfileProvider.select(
      (profile) => profile.value?.obeysOrientationRequests ?? false,
    ),
  );
  final hasSmallWindow = ref.watch(
    deviceProfileProvider.select(
      (profile) => profile.value?.hasSmallWindow ?? true,
    ),
  );
  return PlayerRowFacts.of(
    engine,
    device,
    defaultTargetPlatform,
    turns: turns,
    hasSmallWindow: hasSmallWindow,
  );
}
