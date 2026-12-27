import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:skystream/common/playback/external_players.dart'
    show externalPlayersOn, kExternalPlayers;
import 'package:skystream/common/player/player_row_facts.dart'
    show PlayerRowFacts, playerRowFactsProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/core/utils/stream_quality_sorter.dart'
    show qualityPreferenceLabel;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show PlayerGesture, QualityFilterMode, QualityPreference;
import 'package:skystream/features/settings/rows/player_setting_value.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// Whether a row shows by what the player can do on this device.
SettingsCondition _where(bool Function(PlayerRowFacts facts) can) =>
    (scope) => can(scope.watch(playerRowFactsProvider));

bool _gestures(PlayerRowFacts facts) => facts.gestures;

// Which player.

/// Player: which one a title plays in: the app's own, or another that exists for
/// this system.
///
/// Whether another one is installed isn't known here. When it isn't, the app's
/// own plays, and says why afterwards (plan 4E, Ruling 4E-R12). A stored one that
/// this system never has, as after a backup from another device, counts as none
/// there, so the row says the same.
final playerDefaultPlayerRow = ChoiceRow<String?>(
  id: 'player.default-player',
  icon: NfIcons.playCircle,
  title: (l10n) => l10n.defaultPlayer,
  value: _defaultPlayer,
  line: (l10n, scope) {
    final id = scope.watch(_defaultPlayer.shown);
    final chosen = externalPlayersOn(scope.platform)
        .where((player) => player.id == id)
        .firstOrNull;
    return chosen?.name ?? l10n.builtInPlayer;
  },
  options: [
    SettingsOption(null, (l10n) => l10n.builtInPlayer),
    for (final player in kExternalPlayers)
      SettingsOption(
        player.id,
        (_) => player.name,
        shownWhen: (scope) => player.starts.containsKey(scope.platform),
      ),
  ],
  note: (l10n) => l10n.settingsDefaultPlayerNote,
);

final _defaultPlayer = PlayerSettingValue<String?>(
  'player_preferred',
  of: (settings) => settings.preferredPlayer,
  save: (settings, id) => settings.setPreferredPlayer(id),
);

// Touch gestures.

/// Player: what a finger does that slides up and down the left half of the
/// picture.
final playerLeftGestureRow = ChoiceRow<PlayerGesture>(
  id: 'player.left-gesture',
  icon: NfIcons.slideVertical,
  title: (l10n) => l10n.leftGesture,
  shownWhen: _where(_gestures),
  value: PlayerSettingValue(
    'player_gesture_left',
    of: (settings) => settings.leftGesture,
    save: (settings, gesture) => settings.setLeftGesture(gesture),
  ),
  options: _gestureOptions,
);

/// Player: the same on the right half.
final playerRightGestureRow = ChoiceRow<PlayerGesture>(
  id: 'player.right-gesture',
  icon: NfIcons.slideVertical,
  title: (l10n) => l10n.rightGesture,
  shownWhen: _where(_gestures),
  value: PlayerSettingValue(
    'player_gesture_right',
    of: (settings) => settings.rightGesture,
    save: (settings, gesture) => settings.setRightGesture(gesture),
  ),
  options: _gestureOptions,
);

final _gestureOptions = [
  SettingsOption(PlayerGesture.brightness, (l10n) => l10n.brightness),
  SettingsOption(PlayerGesture.volume, (l10n) => l10n.volume),
  SettingsOption(PlayerGesture.none, (l10n) => l10n.none),
];

/// Player: whether two taps beside the middle jump back or on.
final playerDoubleTapRow = SwitchRow(
  id: 'player.double-tap',
  icon: NfIcons.tap,
  title: (l10n) => l10n.doubleTapToSeek,
  shownWhen: _where(_gestures),
  value: PlayerSettingValue(
    'player_double_tap',
    of: (settings) => settings.doubleTapEnabled,
    save: (settings, on) => settings.setDoubleTapEnabled(on),
  ),
);

/// Player: whether a finger that slides from side to side seeks.
final playerSwipeSeekRow = SwitchRow(
  id: 'player.swipe-seek',
  icon: NfIcons.swipe,
  title: (l10n) => l10n.swipeToSeek,
  shownWhen: _where(_gestures),
  value: PlayerSettingValue(
    'player_swipe_seek',
    of: (settings) => settings.swipeSeekEnabled,
    save: (settings, on) => settings.setSwipeSeekEnabled(on),
  ),
);

// Playback.

/// Player: how far one jump goes, in seconds.
final playerSeekDurationRow = ChoiceRow<int>(
  id: 'player.seek-duration',
  icon: NfIcons.timer,
  title: (l10n) => l10n.seekDuration,
  value: PlayerSettingValue(
    'player_seek_duration',
    of: (settings) => settings.seekDuration,
    save: (settings, seconds) => settings.setSeekDuration(seconds),
  ),
  options: [
    for (final seconds in const [5, 10, 15, 20, 30, 60, 120])
      SettingsOption(seconds, (l10n) => _duration(l10n, seconds)),
  ],
  other: _duration,
  onTv: OnTv.steps,
);

/// [seconds] in words: whole minutes as minutes.
String _duration(AppLocalizations l10n, int seconds) =>
    seconds >= 60 && seconds % 60 == 0
    ? '${seconds ~/ 60} ${l10n.min}'
    : '$seconds ${l10n.sec}';

/// Player: how much of a video is read ahead, one of [sizes] in megabytes. A
/// device with little memory is offered the small ones.
///
/// Null is Auto, which the player works out for each video. A size of an older
/// version stays, and shows as what it is, until somebody picks.
ChoiceRow<int?> playerNetworkBufferRow({required List<int> sizes}) =>
    ChoiceRow<int?>(
      id: 'player.network-buffer',
      icon: NfIcons.cloudDownload,
      title: (l10n) => l10n.networkBuffer,
      shownWhen: _where((facts) => facts.bufferSize),
      value: PlayerSettingValue(
        'player_buffer_override_mb',
        of: (settings) => settings.bufferOverrideMb,
        save: (settings, size) => settings.setBufferOverrideMb(size),
      ),
      options: [
        SettingsOption(
          null,
          (l10n) => l10n.networkBufferAuto,
          line: (l10n, _) => l10n.networkBufferAutoHint,
        ),
        for (final size in sizes)
          SettingsOption(
            size,
            (_) => _megabytes(size),
            shownWhen: size > 128
                ? _where((facts) => facts.largeBuffers)
                : null,
          ),
      ],
      other: (_, size) => _megabytes(size),
    );

String _megabytes(int? size) => '$size MB';

/// Player: how a picture of another shape than the screen starts.
final playerResizeModeRow = ChoiceRow<String>(
  id: 'player.resize-mode',
  icon: NfIcons.corners,
  title: (l10n) => l10n.defaultResizeMode,
  value: PlayerSettingValue(
    'player_default_resize',
    of: (settings) => settings.defaultResizeMode,
    save: (settings, mode) => settings.setDefaultResizeMode(mode),
  ),
  options: [
    SettingsOption('Fit', (l10n) => l10n.fit),
    SettingsOption('Zoom', (l10n) => l10n.zoom),
    SettingsOption('Stretch', (l10n) => l10n.stretch),
  ],
);

/// Player: the language a video starts in, if it has it.
///
/// [languages] are those on offer, their names to their codes, and [nameOf]
/// knows the name of a code that isn't among them. An empty code is Auto.
ChoiceRow<String> playerAudioLanguageRow({
  required Map<String, String> languages,
  required String? Function(String code) nameOf,
}) => ChoiceRow<String>(
  id: 'player.audio-language',
  icon: NfIcons.music,
  title: (l10n) => l10n.audioLanguage,
  value: PlayerSettingValue(
    'player_audio_language',
    of: (settings) => settings.preferredAudioLanguage,
    save: (settings, code) => settings.setPreferredAudioLanguage(code),
  ),
  options: [
    SettingsOption(
      '',
      (l10n) => l10n.audioLanguageAuto,
      line: (l10n, _) => l10n.audioLanguageAutoDetail,
    ),
    for (final MapEntry(key: name, value: code) in languages.entries)
      SettingsOption(code, (_) => name),
  ],
  other: (_, code) => nameOf(code) ?? code,
);

/// Player: how loud its own volume goes, in percent of what was recorded.
final playerMaximumVolumeRow = RangeRow(
  id: 'player.maximum-volume',
  icon: NfIcons.volume,
  title: (l10n) => l10n.settingsMaximumVolume,
  shownWhen: _where((facts) => facts.boost),
  value: _maximumVolume,
  min: 100,
  max: 200,
  step: 10,
  describe: (_, percent) => '$percent%',
  line: (l10n, scope) {
    final percent = scope.watch(_maximumVolume.shown);
    return percent > 100
        ? l10n.settingsVolumeLouder(percent)
        : l10n.settingsVolumeNoBoost(percent);
  },
  help: (l10n) => l10n.settingsMaximumVolumeHelp,
);

final _maximumVolume = PlayerSettingValue(
  'player_max_volume',
  of: (settings) => settings.maxVolumePercent,
  save: (settings, percent) => settings.setMaxVolumePercent(percent),
);

// Quality.

/// Player: the quality looked for first on Wi-Fi and by cable.
final playerUnmeteredQualityRow = ChoiceRow<QualityPreference>(
  id: 'player.quality-unmetered',
  icon: NfIcons.wifi,
  title: (l10n) => l10n.unmeteredQualityPreference,
  value: PlayerSettingValue(
    'player_wifi_quality',
    of: (settings) => settings.wifiQuality,
    save: (settings, quality) => settings.setWifiQuality(quality),
  ),
  options: _qualityOptions,
  note: (l10n) => l10n.qualityNotGuaranteed,
);

/// Player: the same on a mobile network.
final playerMeteredQualityRow = ChoiceRow<QualityPreference>(
  id: 'player.quality-metered',
  icon: NfIcons.signal,
  title: (l10n) => l10n.mobileQualityPreference,
  value: PlayerSettingValue(
    'player_mobile_quality',
    of: (settings) => settings.mobileQuality,
    save: (settings, quality) => settings.setMobileQuality(quality),
  ),
  options: _qualityOptions,
  note: (l10n) => l10n.qualityNotGuaranteed,
);

final _qualityOptions = [
  for (final quality in {
    QualityPreference.automatic,
    ...QualityPreference.values,
  })
    SettingsOption(
      quality,
      (l10n) => qualityPreferenceLabel(quality, l10n),
      line: quality == QualityPreference.any
          ? (l10n, _) => l10n.keepSourcesOriginalOrder
          : null,
    ),
];

/// Player: whether links of another quality than the one asked for are hidden.
final playerQualityFilterRow = ChoiceRow<QualityFilterMode>(
  id: 'player.quality-filter',
  icon: NfIcons.funnel,
  title: (l10n) => l10n.settingsQualityFilter,
  value: PlayerSettingValue(
    'player_quality_filter_mode',
    of: (settings) => settings.qualityFilterMode,
    save: (settings, mode) => settings.setQualityFilterMode(mode),
  ),
  options: [
    SettingsOption(
      QualityFilterMode.any,
      (l10n) => l10n.settingsQualityFilterAll,
      line: (l10n, _) => l10n.settingsQualityFilterAllLine,
    ),
    SettingsOption(
      QualityFilterMode.atOrAbove,
      (l10n) => l10n.settingsQualityFilterHideBelow,
      line: (l10n, _) => l10n.settingsQualityFilterHideBelowLine,
    ),
    SettingsOption(
      QualityFilterMode.atOrBelow,
      (l10n) => l10n.settingsQualityFilterHideAbove,
      line: (l10n, _) => l10n.settingsQualityFilterHideAboveLine,
    ),
  ],
  note: (l10n) => l10n.settingsQualityFilterNote,
);

// Controls.

final _showPip = PlayerSettingValue(
  'player_show_pip',
  of: (settings) => settings.showPip,
  save: (settings, on) => settings.setShowPip(on),
);

/// Player: the page of the buttons over the picture, each of which can be
/// hidden.
final playerControlsRow = PageRow(
  id: 'player.controls',
  icon: NfIcons.filter,
  title: (l10n) => l10n.playerControls,
  line: (l10n, _) => l10n.playerControlsSubtitle,
  page: SettingsPageSpec(
    id: 'controls',
    title: (l10n) => l10n.playerControls,
    groups: [
      SettingsGroup(
        id: 'default',
        rows: [
          // On a TV too while its player has the button, so that whoever hid it
          // can bring it back (6B-R2).
          SwitchRow(
            id: 'player.show-volume',
            icon: NfIcons.volume,
            title: (l10n) => l10n.showVolume,
            shownWhen: _where((facts) => facts.volumeButton),
            value: PlayerSettingValue(
              'player_show_volume',
              of: (settings) => settings.showVolume,
              save: (settings, on) => settings.setShowVolume(on),
            ),
          ),
          SwitchRow(
            id: 'player.show-pip',
            icon: NfIcons.pictureInPicture,
            title: (l10n) => l10n.showPip,
            shownWhen: _where((facts) => facts.pipButton),
            value: _showPip,
            line: (l10n, scope) {
              if (!scope.watch(_showPip.shown)) return l10n.disabled;
              return scope.watch(playerRowFactsProvider).pipOnLeaving
                  ? l10n.playerPipRowOn
                  : l10n.enabled;
            },
          ),
          SwitchRow(
            id: 'player.show-resize',
            icon: NfIcons.aspectRatio,
            title: (l10n) => l10n.showResize,
            value: PlayerSettingValue(
              'player_show_resize',
              of: (settings) => settings.showResize,
              save: (settings, on) => settings.setShowResize(on),
            ),
          ),
          SwitchRow(
            id: 'player.show-rotate',
            icon: NfIcons.rotate,
            title: (l10n) => l10n.showRotate,
            shownWhen: _where((facts) => facts.rotateButton),
            value: PlayerSettingValue(
              'player_show_rotate',
              of: (settings) => settings.showRotate,
              save: (settings, on) => settings.setShowRotate(on),
            ),
          ),
          SwitchRow(
            id: 'player.show-speed',
            icon: NfIcons.speed,
            title: (l10n) => l10n.showPlaybackSpeed,
            value: PlayerSettingValue(
              'player_show_playback_speed',
              of: (settings) => settings.showPlaybackSpeed,
              save: (settings, on) => settings.setShowPlaybackSpeed(on),
            ),
          ),
          SwitchRow(
            id: 'player.show-episodes',
            icon: NfIcons.skipNext,
            title: (l10n) => l10n.showEpisodeNavigation,
            value: PlayerSettingValue(
              'player_show_episodes',
              of: (settings) => settings.showEpisodes,
              save: (settings, on) => settings.setShowEpisodes(on),
            ),
          ),
        ],
      ),
    ],
  ),
);
