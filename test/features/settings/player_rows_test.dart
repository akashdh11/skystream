/// The player's rows of Settings: what each offers and says, that a pick
/// reaches the player's settings and the store as v2 wrote it, and what becomes
/// of a value that nobody offers any more. Which rows a device has is
/// app_settings_test.dart's.
library;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/player_settings_store.dart';
import '../../support/settings_tree_check.dart' show ContainerSettingsScope;

final _l10n = AppLocalizationsEn();

const _phone = DeviceFacts(
  isTv: false,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4096,
);

final _buffer = playerNetworkBufferRow(sizes: const [64, 128, 1024]);
final _audio = playerAudioLanguageRow(
  languages: const {'English': 'en', 'Hindi': 'hi'},
  nameOf: (code) => const {'lv': 'Latvian'}[code],
);

/// The switches on the page Player Controls, by what their ids end in.
final _buttons = {
  for (final row in playerControlsRow.page.groups.single.rows)
    row.id.substring('player.show-'.length): row as SwitchRow,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Preferences prefs;
  late ContainerSettingsScope scope;

  Future<void> open([Map<String, Object> stored = const {}]) async {
    prefs = await testPreferences(stored);
    scope = ContainerSettingsScope(
      ProviderContainer.test(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          deviceFactsProvider.overrideWithValue(_phone),
          ...playerSettingsInPreferences,
        ],
      ),
    );
  }

  String line(SettingsRow row) => row.line(_l10n, scope)!;

  String? chosen(ChoiceRow<Object?> row) {
    final choices = row.choices(_l10n, scope);
    return choices.chosen == null
        ? null
        : choices.options[choices.chosen!].label;
  }

  Future<void> pick(ChoiceRow<Object?> row, String label) => row.value.save(
    scope.container.read,
    row
        .choices(_l10n, scope)
        .options
        .singleWhere((option) => option.label == label)
        .value,
  );

  test('say this while nobody has picked anything', () async {
    await open();
    expect(
      [
        for (final SettingsRow row in [
          playerDefaultPlayerRow,
          playerLeftGestureRow,
          playerRightGestureRow,
          playerDoubleTapRow,
          playerSwipeSeekRow,
          playerSeekDurationRow,
          _buffer,
          playerResizeModeRow,
          _audio,
          playerMaximumVolumeRow,
          playerUnmeteredQualityRow,
          playerMeteredQualityRow,
          playerQualityFilterRow,
          playerControlsRow,
        ])
          line(row),
      ],
      [
        'Built-in player',
        'Brightness',
        'Volume',
        'Enabled',
        'Enabled',
        '10 sec',
        'Auto (recommended)',
        'Fit',
        'Auto',
        '200% · louder than the original',
        'Auto',
        '1080p (FHD)',
        'Show all (sort only)',
        'Show or hide player control buttons',
      ],
    );
    expect(_buttons.keys, [
      'volume',
      'pip',
      'resize',
      'rotate',
      'speed',
      'episodes',
    ]);
    expect(_buttons.values.map(line), [
      'Enabled',
      // On this phone the film goes there by itself, too.
      _l10n.playerPipRowOn,
      for (var i = 0; i < 4; i++) 'Enabled',
    ]);
  });

  test('offer what v2 offered, in its order', () async {
    await open();
    List<(String, String?)> offered(ChoiceRow<Object?> row) => [
      for (final option in row.choices(_l10n, scope).options)
        (option.label, option.line),
    ];
    const gestures = [('Brightness', null), ('Volume', null), ('None', null)];
    expect(offered(playerLeftGestureRow), gestures);
    expect(offered(playerRightGestureRow), gestures);
    expect(offered(playerSeekDurationRow).map((option) => option.$1), [
      '5 sec',
      '10 sec',
      '15 sec',
      '20 sec',
      '30 sec',
      '1 min',
      '2 min',
    ]);
    expect(offered(_buffer), [
      (
        'Auto (recommended)',
        "Sized for each video from its bitrate and this device's memory.",
      ),
      ('64 MB', null),
      ('128 MB', null),
      ('1024 MB', null),
    ]);
    expect(offered(playerResizeModeRow).map((option) => option.$1), [
      'Fit',
      'Zoom',
      'Stretch',
    ]);
    expect(offered(_audio), [
      ('Auto', 'A video starts with the audio its source selects.'),
      ('English', null),
      ('Hindi', null),
    ]);
    for (final row in [playerUnmeteredQualityRow, playerMeteredQualityRow]) {
      expect(offered(row), [
        ('Auto', null),
        ('Any (no preference)', 'Keep sources in original order'),
        ('360p', null),
        ('480p (SD)', null),
        ('720p (HD)', null),
        ('1080p (FHD)', null),
        ('4K (UHD)', null),
      ]);
      expect(row.note!(_l10n), startsWith('Quality is not guaranteed.'));
    }
    expect(offered(playerQualityFilterRow), [
      (
        'Show all (sort only)',
        'Sources are sorted by your quality preference but none are hidden.',
      ),
      (
        'Hide sources below preference',
        'Only sources at or above your preferred quality are shown. Falls back '
            'to all sources if nothing qualifies.',
      ),
      (
        'Hide sources above preference',
        'Only sources at or below your preferred quality are shown (data-saver '
            'mode). Falls back to all sources if nothing qualifies.',
      ),
    ]);
  });

  test('keep a pick where the player reads it, under the name and in the form '
      'v2 stored it', () async {
    await open();
    PlayerSettings settings() =>
        scope.container.read(playerSettingsProvider).requireValue;
    for (final (row, label, name, stored, read) in [
      (
        playerDefaultPlayerRow,
        'MX Player',
        'player_preferred',
        'mx_player',
        (PlayerSettings s) => s.preferredPlayer == 'mx_player',
      ),
      (
        playerDefaultPlayerRow,
        'Built-in player',
        'player_preferred',
        null,
        (PlayerSettings s) => s.preferredPlayer == null,
      ),
      (
        playerLeftGestureRow,
        'None',
        'player_gesture_left',
        'none',
        (PlayerSettings s) => s.leftGesture == PlayerGesture.none,
      ),
      (
        playerRightGestureRow,
        'Brightness',
        'player_gesture_right',
        'brightness',
        (PlayerSettings s) => s.rightGesture == PlayerGesture.brightness,
      ),
      (
        playerSeekDurationRow,
        '2 min',
        'player_seek_duration',
        120,
        (PlayerSettings s) => s.seekDuration == 120,
      ),
      (
        _buffer,
        '128 MB',
        'player_buffer_override_mb',
        128,
        (PlayerSettings s) => s.bufferOverrideMb == 128,
      ),
      (
        _buffer,
        'Auto (recommended)',
        'player_buffer_override_mb',
        null,
        (PlayerSettings s) => s.bufferOverrideMb == null,
      ),
      (
        playerResizeModeRow,
        'Stretch',
        'player_default_resize',
        'Stretch',
        (PlayerSettings s) => s.defaultResizeMode == 'Stretch',
      ),
      (
        _audio,
        'Hindi',
        'player_audio_language',
        'hi',
        (PlayerSettings s) => s.preferredAudioLanguage == 'hi',
      ),
      (
        playerUnmeteredQualityRow,
        '4K (UHD)',
        'player_wifi_quality',
        'q4k',
        (PlayerSettings s) => s.wifiQuality == QualityPreference.q4k,
      ),
      (
        playerMeteredQualityRow,
        '480p (SD)',
        'player_mobile_quality',
        'q480',
        (PlayerSettings s) => s.mobileQuality == QualityPreference.q480,
      ),
      (
        playerQualityFilterRow,
        'Hide sources above preference',
        'player_quality_filter_mode',
        'atOrBelow',
        (PlayerSettings s) =>
            s.qualityFilterMode == QualityFilterMode.atOrBelow,
      ),
    ]) {
      await pick(row, label);
      final reason = '${row.id}: $label';
      expect(prefs.peekRaw(name), stored, reason: reason);
      expect(read(settings()), isTrue, reason: reason);
      expect((line(row), chosen(row)), (label, label), reason: reason);
      expect(row.value.names, {name}, reason: reason);
    }
  });

  test(
    'Default Player offers what exists for the system, and one that '
    'does not counts as the built-in one, as it does when a title plays',
    () async {
      await open({'player_preferred': 'iina'});
      final row = playerDefaultPlayerRow;
      List<String> on(TargetPlatform platform) => [
        for (final option
            in row
                .choices(
                  _l10n,
                  ContainerSettingsScope(scope.container, platform: platform),
                )
                .options)
          option.label,
      ];
      expect(on(TargetPlatform.iOS), [
        'Built-in player',
        'VLC',
        'Infuse',
        'Movento',
        'nPlayer',
      ]);
      expect(on(TargetPlatform.macOS), [
        'Built-in player',
        'VLC',
        'mpv',
        'IINA',
      ]);
      expect(on(TargetPlatform.android), isNot(contains('IINA')));
      // The scope here is an Android phone's.
      expect(line(row), 'Built-in player');
      expect(chosen(row), isNull);
      await pick(row, 'VLC');
      expect(prefs.peekRaw('player_preferred'), 'vlc');
      expect(chosen(row), 'VLC');
      expect(row.note!(_l10n), contains('installed'));
    },
  );

  test('switch what v2 switched', () async {
    await open();
    for (final (row, name) in [
      (playerDoubleTapRow, 'player_double_tap'),
      (playerSwipeSeekRow, 'player_swipe_seek'),
      (_buttons['volume']!, 'player_show_volume'),
      (_buttons['pip']!, 'player_show_pip'),
      (_buttons['resize']!, 'player_show_resize'),
      (_buttons['rotate']!, 'player_show_rotate'),
      (_buttons['speed']!, 'player_show_playback_speed'),
      (_buttons['episodes']!, 'player_show_episodes'),
    ]) {
      await row.value.save(scope.container.read, false);
      expect(prefs.peekRaw(name), isFalse, reason: row.id);
      expect(scope.watch(row.value.current), isFalse, reason: row.id);
      expect(line(row), 'Disabled', reason: row.id);
      expect(row.value.names, {name}, reason: row.id);
    }
  });

  test(
    'Maximum volume goes from 100 to 200 % by 10, and says when it boosts',
    () async {
      await open({'player_max_volume': 100});
      final row = playerMaximumVolumeRow;
      expect(line(row), '100% · no boost');
      expect(row.steps(_l10n, scope).less, isNull);
      final more = row.steps(_l10n, scope).more!;
      expect((more.value, more.label), (110, '110%'));

      await row.value.save(scope.container.read, 110);
      expect(prefs.peekRaw('player_max_volume'), 110);
      expect(line(row), '110% · louder than the original');
      // What a stepper shows, whose figures are all as wide: one is measured.
      expect(row.stepTexts(_l10n, scope), ['100%']);
    },
  );

  test("follow what the player's own panel changes", () async {
    await open();
    final player = scope.container.read(playerSettingsProvider.notifier);
    await player.setSeekDuration(30);
    await player.setDefaultResizeMode('Zoom');
    expect(
      [line(playerSeekDurationRow), line(playerResizeModeRow)],
      ['30 sec', 'Zoom'],
    );
  });

  test('show a stored value that nobody offers as what it is, with none '
      'chosen, until somebody picks', () async {
    const stored = <String, Object>{
      'player_seek_duration': 45,
      'player_buffer_override_mb': 96,
      'player_default_resize': 'Crop',
      'player_audio_language': 'lv',
      'player_max_volume': 135,
    };
    await open(stored);
    for (final (row, text) in [
      (playerSeekDurationRow, '45 sec'),
      (_buffer, '96 MB'),
      (playerResizeModeRow, 'Crop'),
      (_audio, 'Latvian'),
    ]) {
      expect((line(row), chosen(row)), (text, null), reason: row.id);
    }
    expect(line(playerMaximumVolumeRow), '135% · louder than the original');
    expect({for (final name in stored.keys) name: prefs.peekRaw(name)}, stored);

    // The remote's steps go to the nearest that are offered.
    final seek = playerSeekDurationRow.steps(_l10n, scope);
    expect((seek.less!.label, seek.more!.label), ('30 sec', '1 min'));
    final volume = playerMaximumVolumeRow.steps(_l10n, scope);
    expect((volume.less!.label, volume.more!.label), ('130%', '140%'));
  });

  test('a save that fails says so and leaves the old value', () async {
    await open();
    final container = ProviderContainer.test(
      overrides: [
        preferencesProvider.overrideWithValue(prefs),
        ...playerSettingsInPreferences,
        playerSettingsProvider.overrideWith(_Full.new),
      ],
    );
    final seek = playerSeekDurationRow.value;
    expect(container.read(seek.current), 10);
    await expectLater(seek.save(container.read, 30), throwsStateError);
    expect(container.read(seek.current), 10);
  });
}

/// A store with no room left.
final class _Full extends PlayerSettingsNotifier {
  @override
  PlayerSettings build() => const PlayerSettings();

  @override
  Future<void> setSeekDuration(int seconds) async => throw StateError('full');
}
