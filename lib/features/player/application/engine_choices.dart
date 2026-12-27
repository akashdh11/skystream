/// What the viewer picked for the player's engine: each setting, as its row in
/// Settings shows and saves it, and all of them as the player reads them.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sky_data/sky_data.dart' show PrefKey, PrefKeys;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show DecoderMode, DeinterlaceMode, PassthroughMode, ToneMapping;
import 'package:skystream/common/player/player_row_facts.dart'
    show DecodingChoice, playerRowFactsProvider;
import 'package:skystream/common/settings/setting_value.dart';

/// How far ahead a video may be loaded, in seconds. Null is Auto.
const bufferSecondsSetting = PrefValue(PrefKeys.playerBufferSeconds);

/// How a video is decoded. Version 2's switch for it counts for nothing: it was
/// there for the player of that time.
final decoderModeSetting = _named(
  PrefKeys.playerDecoderMode,
  DecoderMode.values,
  DecoderMode.auto,
);

/// The same as a switch: whether the device's own decoder is used.
final hardwareDecoderSetting = MappedPref<String?, bool>(
  PrefKeys.playerDecoderMode,
  decode: (name) => name != DecoderMode.swPlusHw.name,
  encode: (value) => (value ? DecoderMode.auto : DecoderMode.swPlusHw).name,
);

/// Whether sound goes to a receiver as it was recorded.
final audioPassthroughSetting = _named(
  PrefKeys.playerAudioPassthrough,
  PassthroughMode.values,
  PassthroughMode.auto,
);

/// How HDR is shown on an SDR screen.
final toneMappingSetting = _named(
  PrefKeys.playerToneMapping,
  ToneMapping.values,
  ToneMapping.auto,
);

/// Whether an interlaced picture is smoothed.
final deinterlaceSetting = _named(
  PrefKeys.playerDeinterlace,
  DeinterlaceMode.values,
  DeinterlaceMode.auto,
);

/// Whether loud and quiet sound are evened out.
const nightModeSetting = PrefValue(PrefKeys.playerNightMode);

/// Whether a video plays on while the phone shows another app.
const backgroundAudioSetting = PrefValue(PrefKeys.playerBackgroundAudio);

/// One of [values], stored under [key] by its name. A name this version doesn't
/// know reads as [initial], and stays until somebody picks.
MappedPref<String?, T> _named<T extends Enum>(
  PrefKey<String?> key,
  List<T> values,
  T initial,
) => MappedPref(
  key,
  decode: (name) => values.asNameMap()[name] ?? initial,
  encode: (value) => value.name,
);

/// What the viewer picked for the engine.
@immutable
final class EngineChoices {
  const EngineChoices({
    this.bufferLength,
    this.decoderMode = DecoderMode.auto,
    this.passthrough = PassthroughMode.auto,
    this.toneMapping = ToneMapping.auto,
    this.deinterlace = DeinterlaceMode.auto,
    this.nightMode = false,
    this.backgroundAudio = false,
  });

  /// How far ahead a video may be loaded; null is Auto.
  final Duration? bufferLength;
  final DecoderMode decoderMode;
  final PassthroughMode passthrough;
  final ToneMapping toneMapping;
  final DeinterlaceMode deinterlace;
  final bool nightMode;
  final bool backgroundAudio;
}

/// The viewer's choices as they stand now. The player reads them for each video
/// it opens, so a change holds from the next one.
///
/// A choice counts only where its row shows. A backup can bring one from
/// another device, and nobody could take it back on a device without the row.
final engineChoicesProvider = Provider.autoDispose<EngineChoices>((ref) {
  final facts = ref.watch(playerRowFactsProvider);
  T where<T>(bool shown, SettingValue<T> setting) =>
      shown ? ref.watch(setting.current) : setting.initial;

  final seconds = ref.watch(bufferSecondsSetting.current);
  return EngineChoices(
    bufferLength: seconds == null ? null : Duration(seconds: seconds),
    decoderMode: switch (facts.decoding) {
      DecodingChoice.none => DecoderMode.auto,
      DecodingChoice.onOff ||
      DecodingChoice.modes => ref.watch(decoderModeSetting.current),
    },
    passthrough: where(facts.audioPassthrough, audioPassthroughSetting),
    toneMapping: where(facts.toneMapping, toneMappingSetting),
    deinterlace: where(facts.deinterlace, deinterlaceSetting),
    nightMode: where(facts.nightMode, nightModeSetting),
    backgroundAudio: where(facts.backgroundAudio, backgroundAudioSetting),
  );
});
