/// The rows of Settings whose values the player itself reads.
///
/// Those of v2's settings are in `lib/features/settings/rows/player_rows.dart`.
/// `lib/app/settings/app_settings.dart` puts them on their pages.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show DecoderMode, DeinterlaceMode, PassthroughMode, ToneMapping;
import 'package:skystream/common/playback/filler_marks.dart'
    show skipFillerSetting;
import 'package:skystream/common/player/player_row_facts.dart'
    show DecodingChoice, PlayerRowFacts, playerRowFactsProvider;
import 'package:skystream/common/settings/settings.dart'
    show
        ChoiceRow,
        PrefValue,
        SettingsCondition,
        SettingsOption,
        SettingsScope,
        SwitchRow;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../application/engine_choices.dart';
import '../domain/track_language.dart'
    show languageNameForCode, playerLanguages;

/// Player: whether the next episode starts by itself when one ends.
final playerAutoplayNextRow = SwitchRow(
  id: 'player.autoplay-next',
  icon: NfIcons.skipNext,
  title: (l10n) => l10n.playerAutoplayNextTitle,
  value: _autoplayNext,
  line: (l10n, scope) => scope.watch(_autoplayNext.shown)
      ? l10n.playerAutoplayNextOn
      : l10n.playerAutoplayNextOff,
);

const _autoplayNext = PrefValue(PrefKeys.playerAutoplayNext);

/// Player: whether the next episode of an anime passes filler and recaps. The
/// title's page has the same switch, where its episodes are known to have some.
final playerSkipFillerRow = SwitchRow(
  id: 'player.skip-filler',
  icon: NfIcons.skipNext,
  title: (l10n) => l10n.titleSkipFiller,
  value: skipFillerSetting,
  line: (l10n, _) => l10n.settingsSkipFillerLine,
);

/// Whether a row shows by what the player can do on this device.
SettingsCondition _where(bool Function(PlayerRowFacts facts) can) =>
    (scope) => can(scope.watch(playerRowFactsProvider));

/// Player: how far ahead a video is loaded, at most. An Apple device loads no
/// further than ten minutes.
final playerBufferLengthRow = ChoiceRow<int?>(
  id: 'player.buffer-length',
  icon: NfIcons.clock,
  title: (l10n) => l10n.playerBufferLength,
  value: bufferSecondsSetting,
  options: [
    SettingsOption(
      null,
      (l10n) => l10n.networkBufferAuto,
      line: (l10n, _) => l10n.networkBufferAutoHint,
    ),
    for (final minutes in const [1, 2, 5, 10, 30])
      SettingsOption(
        minutes * 60,
        (l10n) => l10n.playerBufferLengthUpTo(minutes),
        shownWhen: minutes > _onAppleAtMost ? _offApple : null,
      ),
  ],
  other: (l10n, seconds) => l10n.playerBufferLengthUpTo((seconds ?? 0) ~/ 60),
  line: _bufferLengthLine,
  note: (l10n) => l10n.playerBufferLengthNote,
);

/// How far an Apple device loads a video at most, and an HLS stream, which
/// the system's own player has there. In minutes.
const _onAppleAtMost = 10, _hlsOnAppleAtMost = 2;

String _bufferLengthLine(AppLocalizations l10n, SettingsScope scope) {
  final seconds = scope.watch(bufferSecondsSetting.shown);
  if (seconds == null) return l10n.networkBufferAuto;
  final minutes = seconds ~/ 60;
  if (_offApple(scope) || minutes <= _hlsOnAppleAtMost) {
    return l10n.playerBufferLengthUpTo(minutes);
  }
  // More comes with a backup from another device.
  return l10n.playerBufferLengthUpToHls(math.min(minutes, _onAppleAtMost));
}

bool _offApple(SettingsScope scope) =>
    scope.platform != TargetPlatform.iOS &&
    scope.platform != TargetPlatform.macOS;

/// Player: which decoder an engine with several modes uses, the device's or the
/// app's.
final playerDecoderModesRow = ChoiceRow<DecoderMode>(
  id: 'player.decoder',
  icon: NfIcons.chip,
  title: (l10n) => l10n.playerDecoder,
  shownWhen: _where((facts) => facts.decoding == DecodingChoice.modes),
  value: decoderModeSetting,
  options: [
    SettingsOption(
      DecoderMode.auto,
      (l10n) => l10n.networkBufferAuto,
      line: (l10n, _) => l10n.playerDecoderAutoLine,
    ),
    SettingsOption(
      DecoderMode.hwPlusSw,
      (l10n) => l10n.playerDecoderDeviceFirst,
      line: (l10n, _) => l10n.playerDecoderDeviceFirstLine,
    ),
    SettingsOption(
      DecoderMode.swPlusHw,
      (l10n) => l10n.playerDecoderAppFirst,
      line: (l10n, _) => l10n.playerDecoderAppFirstLine,
    ),
    SettingsOption(
      DecoderMode.hwOnly,
      (l10n) => l10n.playerDecoderDeviceOnly,
      line: (l10n, _) => l10n.playerDecoderDeviceOnlyLine,
    ),
    SettingsOption(
      DecoderMode.hwPreferSwAudio,
      (l10n) => l10n.playerDecoderAppSound,
      line: (l10n, _) => l10n.playerDecoderAppSoundLine,
    ),
    SettingsOption(
      DecoderMode.hwPreferHwAudio,
      (l10n) => l10n.playerDecoderDeviceSound,
      line: (l10n, _) => l10n.playerDecoderDeviceSoundLine,
    ),
  ],
);

/// Player: the same as a switch, for an engine that has the device's decoder or
/// software, and nothing between.
final playerDecoderSwitchRow = SwitchRow(
  id: 'player.hardware-decoder',
  icon: NfIcons.chip,
  title: (l10n) => l10n.hardwareDecoding,
  shownWhen: _where((facts) => facts.decoding == DecodingChoice.onOff),
  value: hardwareDecoderSetting,
  line: (l10n, scope) => scope.watch(hardwareDecoderSetting.shown)
      ? l10n.playerDecoderSwitchOn
      : l10n.playerDecoderSwitchOff,
);

/// Player: whether loud and quiet sound are evened out.
final playerNightModeRow = SwitchRow(
  id: 'player.night-mode',
  icon: NfIcons.contrast,
  title: (l10n) => l10n.playerNightMode,
  shownWhen: _where((facts) => facts.nightMode),
  value: nightModeSetting,
  // The system plays HLS streams on an Apple device, and lets nobody in.
  line: (l10n, scope) =>
      _offApple(scope) ? l10n.playerNightModeLine : l10n.playerNightModeNotHls,
);

/// Player: whether a TV or its receiver gets the sound as it was recorded.
///
/// Night mode needs decoded sound, and where the app decodes the sound a
/// receiver gets it decoded: there is no passthrough with either. The row
/// stays then and says so: one that went would move what is under the focus,
/// and leave the viewer to find out why the receiver no longer shows Dolby.
final playerPassthroughRow = ChoiceRow<PassthroughMode>(
  id: 'player.audio-passthrough',
  icon: NfIcons.send,
  title: (l10n) => l10n.playerPassthrough,
  shownWhen: _where((facts) => facts.audioPassthrough),
  value: audioPassthroughSetting,
  options: [
    SettingsOption(
      PassthroughMode.auto,
      (l10n) => l10n.networkBufferAuto,
      line: (l10n, _) => l10n.playerPassthroughAutoLine,
    ),
    SettingsOption(
      PassthroughMode.off,
      (l10n) => l10n.off,
      line: (l10n, _) => l10n.playerPassthroughOffLine,
    ),
  ],
  line: (l10n, scope) {
    if (scope.watch(nightModeSetting.shown)) {
      return l10n.playerPassthroughNightMode;
    }
    return switch ((
      scope.watch(audioPassthroughSetting.shown),
      scope.watch(decoderModeSetting.shown),
    )) {
      (PassthroughMode.off, _) => l10n.off,
      (_, DecoderMode.swPlusHw || DecoderMode.hwPreferSwAudio) =>
        l10n.playerPassthroughAppSound,
      (PassthroughMode.auto, _) => l10n.networkBufferAuto,
    };
  },
);

/// Player: whether a video plays on while the phone shows another app.
final playerBackgroundAudioRow = SwitchRow(
  id: 'player.background-audio',
  icon: NfIcons.music,
  title: (l10n) => l10n.playerBackgroundAudio,
  shownWhen: _where((facts) => facts.backgroundAudio),
  value: backgroundAudioSetting,
  line: (l10n, _) => l10n.playerBackgroundAudioLine,
);

// Advanced.

/// Player: how HDR is shown on an SDR screen. All but Auto are the names of the
/// methods, the same in every language.
final playerToneMappingRow = ChoiceRow<ToneMapping>(
  id: 'player.tone-mapping',
  icon: NfIcons.gradient,
  title: (l10n) => l10n.playerToneMapping,
  shownWhen: _where((facts) => facts.toneMapping),
  value: toneMappingSetting,
  options: [
    for (final method in ToneMapping.values)
      SettingsOption(
        method,
        (l10n) => switch (method) {
          ToneMapping.auto => l10n.networkBufferAuto,
          ToneMapping.bt2390 => 'BT.2390',
          ToneMapping.spline => 'Spline',
          ToneMapping.hable => 'Hable',
          ToneMapping.mobius => 'Mobius',
          ToneMapping.reinhard => 'Reinhard',
          ToneMapping.bt2446a => 'BT.2446a',
        },
      ),
  ],
  note: (l10n) => l10n.playerToneMappingNote,
);

/// Player: whether an interlaced picture is smoothed.
final playerDeinterlaceRow = ChoiceRow<DeinterlaceMode>(
  id: 'player.deinterlace',
  icon: NfIcons.layers,
  title: (l10n) => l10n.playerDeinterlace,
  shownWhen: _where((facts) => facts.deinterlace),
  value: deinterlaceSetting,
  options: [
    for (final mode in DeinterlaceMode.values)
      SettingsOption(
        mode,
        (l10n) => switch (mode) {
          DeinterlaceMode.auto => l10n.networkBufferAuto,
          DeinterlaceMode.on => l10n.on,
          DeinterlaceMode.off => l10n.off,
        },
      ),
  ],
  note: (l10n) => l10n.playerDeinterlaceNote,
);

/// Player: whether the film shows in small over the seek bar while a finger
/// drags it.
final playerSeekPicturesRow = SwitchRow(
  id: 'player.seek-pictures',
  icon: NfIcons.film,
  title: (l10n) => l10n.playerSeekPicturesRow,
  shownWhen: _where((facts) => facts.seekPictures),
  value: playerSeekPictures,
);

/// Whether it does.
const playerSeekPictures = PrefValue(PrefKeys.playerSeekPictures);

/// App, beside the developer options: whether the player shows the film's
/// numbers over it.
final playerStatsRow = SwitchRow(
  id: 'app.player-stats',
  icon: NfIcons.monitor,
  title: (l10n) => l10n.playerStatsRow,
  shownWhen: _where((facts) => facts.stats),
  value: playerStatsShown,
  line: (l10n, _) => l10n.playerStatsRowLine,
);

/// Whether it does.
const playerStatsShown = PrefValue(PrefKeys.playerStatsOverlay);

/// Subtitles: the language that a video's subtitle starts in, where the video
/// has one in it. Its languages are the audio's.
final subtitleLanguageRow = ChoiceRow<String>(
  id: 'subtitles.language',
  icon: NfIcons.translate,
  title: (l10n) => l10n.subtitleLanguage,
  value: preferredSubtitleLanguage,
  options: [
    SettingsOption(
      '',
      (l10n) => l10n.subtitleDefaultAuto,
      line: (l10n, _) => l10n.playerSubtitleLanguageAuto,
    ),
    for (final MapEntry(key: name, value: code) in playerLanguages.entries)
      SettingsOption(code, (_) => name),
  ],
  other: (_, code) => languageNameForCode(code) ?? code,
);

/// Its code, or empty for Auto.
const preferredSubtitleLanguage = PrefValue(PrefKeys.playerSubtitleLanguage);

/// The languages that a subtitle is looked for in, by their codes, the best one
/// first: the one that was [picked], else the [app]'s own and then English.
///
/// Before there was a choice it was English for everybody.
List<String> subtitleLanguagesFor({
  required String picked,
  required String app,
}) => picked.isNotEmpty ? [picked] : [app, if (app != 'en') 'en'];
