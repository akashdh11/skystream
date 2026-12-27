/// The `PlayerSettingsNotifier` group of the storage contract: what `build` makes
/// of the stored values, field by field, and what each setter writes: its key,
/// its value, the secure-store entry of a password, and the state it changes.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/storage/secure_token_storage.dart';
import 'package:skystream/core/storage/storage_service.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../../../support/v2/v2_storage_service.dart';
import 'support.dart';

/// The 36 settings `PlayerSettingsNotifier.build` reads from storage, each with
/// a value that is not its default.
const Map<String, Object> _storedPlayerSettings = <String, Object>{
  'player_gesture_left': 'volume',
  'player_gesture_right': 'none',
  'player_double_tap': false,
  'player_swipe_seek': false,
  'player_seek_duration': 15,
  'player_default_resize': 'Zoom',
  'player_sub_size': 28.0,
  'player_sub_color': 0xFFFFEB3B,
  'player_sub_bg': 0x80000000,
  'player_sub_bg_opacity': 0.6,
  'player_sub_outline': 'thick',
  'player_sub_raise': 0.1,
  'player_sub_bold': true,
  'player_sub_font': 'serif',
  'player_sub_text_opacity': 0.75,
  'player_sub_encoding': 'Windows-1251',
  'player_subtitle_default': 'off',
  'player_audio_language': 'ja',
  'player_preferred': 'sample-player',
  'player_wifi_quality': 'q720',
  'player_mobile_quality': 'q480',
  'player_quality_filter_mode': 'atOrAbove',
  'player_buffer_override_mb': 256,
  'player_max_volume': 150,
  'player_show_remaining': true,
  'player_show_volume': false,
  'player_show_pip': false,
  'player_show_resize': false,
  'player_show_rotate': false,
  'player_show_playback_speed': false,
  'player_show_episodes': false,
  'player_os_user': 'fixture-os-user',
  'player_os_key': 'fixture-os-api-key',
  'player_subdl_email': 'fixture@example.test',
  'player_subdl_key': 'fixture-subdl-api-key',
  'player_ss_key': 'fixture-subsource-api-key',
};

/// What [_storedPlayerSettings] and the two stored passwords make.
const PlayerSettings _expectedFromStored = PlayerSettings(
  leftGesture: PlayerGesture.volume,
  rightGesture: PlayerGesture.none,
  doubleTapEnabled: false,
  swipeSeekEnabled: false,
  seekDuration: 15,
  defaultResizeMode: 'Zoom',
  subtitleSize: 28.0,
  subtitleColor: 0xFFFFEB3B,
  subtitleBackgroundColor: 0x80000000,
  subtitleBackgroundOpacity: 0.6,
  subtitleOutline: SubtitleOutline.thick,
  subtitleRaise: 0.1,
  subtitleBold: true,
  subtitleFont: SubtitleFont.serif,
  subtitleTextOpacity: 0.75,
  subtitleEncoding: 'Windows-1251',
  subtitleDefault: SubtitleDefault.off,
  preferredAudioLanguage: 'ja',
  preferredPlayer: 'sample-player',
  wifiQuality: QualityPreference.q720,
  mobileQuality: QualityPreference.q480,
  qualityFilterMode: QualityFilterMode.atOrAbove,
  bufferOverrideMb: 256,
  maxVolumePercent: 150,
  showRemainingTime: true,
  showVolume: false,
  showPip: false,
  showResize: false,
  showRotate: false,
  showPlaybackSpeed: false,
  showEpisodes: false,
  osUsername: 'fixture-os-user',
  osPassword: 'fixture-os-password',
  osApiKey: 'fixture-os-api-key',
  subdlEmail: 'fixture@example.test',
  subdlPassword: 'fixture-subdl-password',
  subdlApiKey: 'fixture-subdl-api-key',
  subsourceApiKey: 'fixture-subsource-api-key',
);

/// The fields of [after] that differ from [before], with their new values.
Map<String, Object?> _changed(
  Map<String, Object?> before,
  Map<String, Object?> after,
) => {
  for (final MapEntry(:key, :value) in after.entries)
    if (value != before[key]) key: value,
};

/// The 36 player keys as storage answers them, and whether a plaintext copy of
/// either account password exists (it never should).
Map<String, Object?> _playerKeys(V2StorageService storage) => {
  for (final key in _storedPlayerSettings.keys)
    key: storage.getPlayerSetting<Object>(key),
  for (final key in [kOsPasswordKey, kSubDlPasswordKey])
    key: storage.getString(key),
};

/// The settings once [test] holds for them. The two account passwords arrive
/// from the secure store after `build` has returned, so a test that needs them
/// waits for them here.
Future<PlayerSettings> _settingsWhere(
  ProviderContainer container,
  bool Function(PlayerSettings settings) test,
) {
  final done = Completer<PlayerSettings>();
  final subscription = container.listen<AsyncValue<PlayerSettings>>(
    playerSettingsProvider,
    (_, next) {
      final value = next.value;
      if (value != null && test(value) && !done.isCompleted) {
        done.complete(value);
      }
    },
    fireImmediately: true,
  );
  return done.future
      .timeout(const Duration(seconds: 10))
      .whenComplete(subscription.close);
}

/// One `PlayerSettingsNotifier` setter, called with the arguments given: the
/// storage keys it writes (null: removed), the secure-store entries it writes,
/// and the fields of the settings it changes.
class _Setter {
  _Setter(
    this.name,
    this.call, {
    this.prepare,
    this.stores = const <String, Object?>{},
    this.secure = const <String, String?>{},
    this.changes = const <String, Object?>{},
  });

  /// What the case checks. It begins with the name of the method it calls.
  final String name;
  final Future<void> Function(PlayerSettingsNotifier notifier) call;

  /// Puts the state the call starts from in place.
  final Future<void> Function(PlayerSettingsNotifier notifier)? prepare;
  final Map<String, Object?> stores;
  final Map<String, String?> secure;
  final Map<String, Object?> changes;

  /// The method the case calls: the first word of [name].
  String get method => RegExp(r'^\w+').firstMatch(name)![0]!;
}

final List<_Setter> _setters = [
  _Setter(
    'setLeftGesture writes player_gesture_left',
    (n) => n.setLeftGesture(PlayerGesture.volume),
    stores: {'player_gesture_left': 'volume'},
    changes: {'leftGesture': PlayerGesture.volume},
  ),
  _Setter(
    'setRightGesture writes player_gesture_right',
    (n) => n.setRightGesture(PlayerGesture.none),
    stores: {'player_gesture_right': 'none'},
    changes: {'rightGesture': PlayerGesture.none},
  ),
  _Setter(
    'setDoubleTapEnabled writes player_double_tap',
    (n) => n.setDoubleTapEnabled(false),
    stores: {'player_double_tap': false},
    changes: {'doubleTapEnabled': false},
  ),
  _Setter(
    'setSwipeSeekEnabled writes player_swipe_seek',
    (n) => n.setSwipeSeekEnabled(false),
    stores: {'player_swipe_seek': false},
    changes: {'swipeSeekEnabled': false},
  ),
  _Setter(
    'setSeekDuration writes player_seek_duration',
    (n) => n.setSeekDuration(30),
    stores: {'player_seek_duration': 30},
    changes: {'seekDuration': 30},
  ),
  _Setter(
    'setDefaultResizeMode writes player_default_resize',
    (n) => n.setDefaultResizeMode('Zoom'),
    stores: {'player_default_resize': 'Zoom'},
    changes: {'defaultResizeMode': 'Zoom'},
  ),
  _Setter(
    'setSubtitleDefault writes player_subtitle_default',
    (n) => n.setSubtitleDefault(SubtitleDefault.off),
    stores: {'player_subtitle_default': 'off'},
    changes: {'subtitleDefault': SubtitleDefault.off},
  ),
  _Setter(
    'setPreferredAudioLanguage writes the language code',
    (n) => n.setPreferredAudioLanguage('Hindi'),
    stores: {'player_audio_language': 'hi'},
    changes: {'preferredAudioLanguage': 'hi'},
  ),
  _Setter(
    'setPreferredAudioLanguage writes empty for a name it does not know',
    (n) => n.setPreferredAudioLanguage('Klingon'),
    stores: {'player_audio_language': ''},
  ),
  _Setter(
    'setBufferOverrideMb writes player_buffer_override_mb',
    (n) => n.setBufferOverrideMb(512),
    stores: {'player_buffer_override_mb': 512},
    changes: {'bufferOverrideMb': 512},
  ),
  _Setter(
    'setBufferOverrideMb holds a small size to 64',
    (n) => n.setBufferOverrideMb(8),
    stores: {'player_buffer_override_mb': 64},
    changes: {'bufferOverrideMb': 64},
  ),
  _Setter(
    'setBufferOverrideMb holds a large size to 1024',
    (n) => n.setBufferOverrideMb(4096),
    stores: {'player_buffer_override_mb': 1024},
    changes: {'bufferOverrideMb': 1024},
  ),
  _Setter(
    'setBufferOverrideMb(null) removes player_buffer_override_mb',
    (n) => n.setBufferOverrideMb(null),
    prepare: (n) => n.setBufferOverrideMb(512),
    stores: {'player_buffer_override_mb': null},
    changes: {'bufferOverrideMb': null},
  ),
  _Setter(
    'setMaxVolumePercent writes player_max_volume',
    (n) => n.setMaxVolumePercent(150),
    stores: {'player_max_volume': 150},
    changes: {'maxVolumePercent': 150},
  ),
  _Setter(
    'setMaxVolumePercent holds a low value to 100',
    (n) => n.setMaxVolumePercent(50),
    stores: {'player_max_volume': 100},
    changes: {'maxVolumePercent': 100},
  ),
  _Setter(
    'setMaxVolumePercent holds a high value to 200',
    (n) => n.setMaxVolumePercent(300),
    stores: {'player_max_volume': 200},
  ),
  _Setter(
    'setShowVolume writes player_show_volume',
    (n) => n.setShowVolume(false),
    stores: {'player_show_volume': false},
    changes: {'showVolume': false},
  ),
  _Setter(
    'setShowPip writes player_show_pip',
    (n) => n.setShowPip(false),
    stores: {'player_show_pip': false},
    changes: {'showPip': false},
  ),
  _Setter(
    'setShowResize writes player_show_resize',
    (n) => n.setShowResize(false),
    stores: {'player_show_resize': false},
    changes: {'showResize': false},
  ),
  _Setter(
    'setShowRotate writes player_show_rotate',
    (n) => n.setShowRotate(false),
    stores: {'player_show_rotate': false},
    changes: {'showRotate': false},
  ),
  _Setter(
    'setShowPlaybackSpeed writes player_show_playback_speed',
    (n) => n.setShowPlaybackSpeed(false),
    stores: {'player_show_playback_speed': false},
    changes: {'showPlaybackSpeed': false},
  ),
  _Setter(
    'setShowEpisodes writes player_show_episodes',
    (n) => n.setShowEpisodes(false),
    stores: {'player_show_episodes': false},
    changes: {'showEpisodes': false},
  ),
  _Setter(
    'setSubtitleSettings writes size, colour and background',
    (n) => n.setSubtitleSettings(28.0, 0xFFFFEB3B, 0x80000000),
    stores: {
      'player_sub_size': 28.0,
      'player_sub_color': 0xFFFFEB3B,
      'player_sub_bg': 0x80000000,
    },
    changes: {
      'subtitleSize': 28.0,
      'subtitleColor': 0xFFFFEB3B,
      'subtitleBackgroundColor': 0x80000000,
    },
  ),
  _Setter(
    'setSubtitleSettings writes the opacity too when it is given',
    (n) => n.setSubtitleSettings(28.0, 0xFFFFEB3B, 0x80000000, 0.6),
    stores: {
      'player_sub_size': 28.0,
      'player_sub_color': 0xFFFFEB3B,
      'player_sub_bg': 0x80000000,
      'player_sub_bg_opacity': 0.6,
    },
    changes: {
      'subtitleSize': 28.0,
      'subtitleColor': 0xFFFFEB3B,
      'subtitleBackgroundColor': 0x80000000,
      'subtitleBackgroundOpacity': 0.6,
    },
  ),
  _Setter(
    'setSubtitleSize writes player_sub_size',
    (n) => n.setSubtitleSize(30),
    stores: {'player_sub_size': 30.0},
    changes: {'subtitleSize': 30.0},
  ),
  _Setter(
    'setSubtitleSize holds a small size to 10',
    (n) => n.setSubtitleSize(7),
    stores: {'player_sub_size': 10.0},
    changes: {'subtitleSize': 10.0},
  ),
  _Setter(
    'setSubtitleSize holds a large size to 80',
    (n) => n.setSubtitleSize(95),
    stores: {'player_sub_size': 80.0},
    changes: {'subtitleSize': 80.0},
  ),
  _Setter(
    'setSubtitleSize rounds to a whole size',
    (n) => n.setSubtitleSize(22.6),
    stores: {'player_sub_size': 23.0},
    changes: {'subtitleSize': 23.0},
  ),
  _Setter(
    'setSubtitleColor writes player_sub_color',
    (n) => n.setSubtitleColor(0xFFFFEB3B),
    stores: {'player_sub_color': 0xFFFFEB3B},
    changes: {'subtitleColor': 0xFFFFEB3B},
  ),
  _Setter(
    'setSubtitleBackground writes colour and opacity',
    (n) => n.setSubtitleBackground(0x80000000, 0.6),
    stores: {'player_sub_bg': 0x80000000, 'player_sub_bg_opacity': 0.6},
    changes: {
      'subtitleBackgroundColor': 0x80000000,
      'subtitleBackgroundOpacity': 0.6,
    },
  ),
  _Setter(
    'setSubtitleBackgroundOpacity writes player_sub_bg_opacity',
    (n) => n.setSubtitleBackgroundOpacity(0.25),
    stores: {'player_sub_bg_opacity': 0.25},
    changes: {'subtitleBackgroundOpacity': 0.25},
  ),
  _Setter(
    'setSubtitleOutline writes player_sub_outline',
    (n) => n.setSubtitleOutline(SubtitleOutline.thick),
    stores: {'player_sub_outline': 'thick'},
    changes: {'subtitleOutline': SubtitleOutline.thick},
  ),
  _Setter(
    'setSubtitleRaise writes player_sub_raise',
    (n) => n.setSubtitleRaise(0.1),
    stores: {'player_sub_raise': 0.1},
    changes: {'subtitleRaise': 0.1},
  ),
  _Setter(
    'setSubtitleRaise holds a high lift to 0.2',
    (n) => n.setSubtitleRaise(0.5),
    stores: {'player_sub_raise': 0.2},
    changes: {'subtitleRaise': 0.2},
  ),
  _Setter(
    'setSubtitleRaise holds a negative lift to 0',
    (n) => n.setSubtitleRaise(-1),
    stores: {'player_sub_raise': 0.0},
  ),
  _Setter(
    'setSubtitleBold writes player_sub_bold',
    (n) => n.setSubtitleBold(true),
    stores: {'player_sub_bold': true},
    changes: {'subtitleBold': true},
  ),
  _Setter(
    'setSubtitleFont writes player_sub_font',
    (n) => n.setSubtitleFont(SubtitleFont.serif),
    stores: {'player_sub_font': 'serif'},
    changes: {'subtitleFont': SubtitleFont.serif},
  ),
  _Setter(
    'setSubtitleTextOpacity writes player_sub_text_opacity',
    (n) => n.setSubtitleTextOpacity(0.75),
    stores: {'player_sub_text_opacity': 0.75},
    changes: {'subtitleTextOpacity': 0.75},
  ),
  _Setter(
    'setSubtitleTextOpacity holds a faint text to 0.25',
    (n) => n.setSubtitleTextOpacity(0.1),
    stores: {'player_sub_text_opacity': 0.25},
    changes: {'subtitleTextOpacity': 0.25},
  ),
  _Setter(
    'setSubtitleTextOpacity holds an over-opaque text to 1',
    (n) => n.setSubtitleTextOpacity(2),
    stores: {'player_sub_text_opacity': 1.0},
  ),
  _Setter(
    'setSubtitleEncoding writes player_sub_encoding',
    (n) => n.setSubtitleEncoding('Windows-1251'),
    stores: {'player_sub_encoding': 'Windows-1251'},
    changes: {'subtitleEncoding': 'Windows-1251'},
  ),
  _Setter(
    'setSubtitleEncoding writes Auto for a code page it has no table for',
    (n) => n.setSubtitleEncoding('Klingon-1'),
    stores: {'player_sub_encoding': ''},
  ),
  _Setter(
    'resetSubtitleSettings writes the ten subtitle keys and no other, and '
    'leaves no outline chosen',
    (n) => n.resetSubtitleSettings(),
    prepare: (n) async {
      await n.setSubtitleSettings(30.0, 0xFF000000, 0x80FFFFFF, 0.9);
      await n.setSubtitleOutline(SubtitleOutline.thick);
      await n.setSubtitleRaise(0.2);
      await n.setSubtitleBold(true);
      await n.setSubtitleFont(SubtitleFont.serif);
      await n.setSubtitleTextOpacity(0.5);
      await n.setSubtitleEncoding('Windows-1251');
      // Not subtitle appearance: the reset must leave these.
      await n.setSubtitleDefault(SubtitleDefault.off);
      await n.setPreferredAudioLanguage('ja');
    },
    stores: {
      'player_sub_size': 22.0,
      'player_sub_color': 0xFFFFFFFF,
      'player_sub_bg': 0,
      'player_sub_bg_opacity': 0.75,
      'player_sub_outline': null,
      'player_sub_raise': 0.0,
      'player_sub_bold': false,
      'player_sub_font': 'standard',
      'player_sub_text_opacity': 1.0,
      'player_sub_encoding': '',
    },
    changes: {
      'subtitleSize': 22.0,
      'subtitleColor': 0xFFFFFFFF,
      'subtitleBackgroundColor': 0,
      'subtitleBackgroundOpacity': 0.75,
      'subtitleOutline': SubtitleOutline.none,
      'subtitleRaise': 0.0,
      'subtitleBold': false,
      'subtitleFont': SubtitleFont.standard,
      'subtitleTextOpacity': 1.0,
      'subtitleEncoding': '',
    },
  ),
  _Setter(
    'setPreferredPlayer writes player_preferred',
    (n) => n.setPreferredPlayer('vlc'),
    stores: {'player_preferred': 'vlc'},
    changes: {'preferredPlayer': 'vlc'},
  ),
  _Setter(
    'setPreferredPlayer(null) removes player_preferred',
    (n) => n.setPreferredPlayer(null),
    prepare: (n) => n.setPreferredPlayer('vlc'),
    stores: {'player_preferred': null},
    changes: {'preferredPlayer': null},
  ),
  _Setter(
    'setWifiQuality writes player_wifi_quality',
    (n) => n.setWifiQuality(QualityPreference.q720),
    stores: {'player_wifi_quality': 'q720'},
    changes: {'wifiQuality': QualityPreference.q720},
  ),
  _Setter(
    'setMobileQuality writes player_mobile_quality',
    (n) => n.setMobileQuality(QualityPreference.q480),
    stores: {'player_mobile_quality': 'q480'},
    changes: {'mobileQuality': QualityPreference.q480},
  ),
  _Setter(
    'setQualityFilterMode writes player_quality_filter_mode',
    (n) => n.setQualityFilterMode(QualityFilterMode.atOrBelow),
    stores: {'player_quality_filter_mode': 'atOrBelow'},
    changes: {'qualityFilterMode': QualityFilterMode.atOrBelow},
  ),
  _Setter(
    'setShowRemainingTime writes player_show_remaining',
    (n) => n.setShowRemainingTime(true),
    stores: {'player_show_remaining': true},
    changes: {'showRemainingTime': true},
  ),
  _Setter(
    'setOpenSubtitlesCredentials writes the user, and the password securely',
    (n) => n.setOpenSubtitlesCredentials('fixture-user', 'fixture-password'),
    stores: {'player_os_user': 'fixture-user'},
    secure: {kOsPasswordKey: 'fixture-password'},
    changes: {'osUsername': 'fixture-user', 'osPassword': 'fixture-password'},
  ),
  _Setter(
    'setOpenSubtitlesCredentials writes the key too when it is given',
    (n) => n.setOpenSubtitlesCredentials(
      'fixture-user',
      'fixture-password',
      'fixture-key',
    ),
    stores: {'player_os_user': 'fixture-user', 'player_os_key': 'fixture-key'},
    secure: {kOsPasswordKey: 'fixture-password'},
    changes: {
      'osUsername': 'fixture-user',
      'osPassword': 'fixture-password',
      'osApiKey': 'fixture-key',
    },
  ),
  _Setter(
    'setSubDlAuth writes the key',
    (n) => n.setSubDlAuth(apiKey: 'fixture-key'),
    stores: {'player_subdl_key': 'fixture-key'},
    changes: {'subdlApiKey': 'fixture-key'},
  ),
  _Setter(
    'setSubDlAuth writes the email, and the password securely, when given',
    (n) => n.setSubDlAuth(
      apiKey: 'fixture-key',
      email: 'fixture@example.test',
      pass: 'fixture-password',
    ),
    stores: {
      'player_subdl_key': 'fixture-key',
      'player_subdl_email': 'fixture@example.test',
    },
    secure: {kSubDlPasswordKey: 'fixture-password'},
    changes: {
      'subdlApiKey': 'fixture-key',
      'subdlEmail': 'fixture@example.test',
      'subdlPassword': 'fixture-password',
    },
  ),
  _Setter(
    'setSubDlApiKey writes the key, and drops the sign-in kept beside it',
    (n) => n.setSubDlApiKey('fixture-key'),
    prepare: (n) => n.setSubDlAuth(
      apiKey: 'fixture-old-key',
      email: 'someone@fixture.test',
      pass: 'fixture-password',
    ),
    stores: {'player_subdl_key': 'fixture-key', 'player_subdl_email': ''},
    secure: {kSubDlPasswordKey: null},
    changes: {
      'subdlApiKey': 'fixture-key',
      'subdlEmail': '',
      'subdlPassword': '',
    },
  ),
  _Setter(
    'setOpenSubtitlesCredentials with an empty password leaves none behind',
    (n) => n.setOpenSubtitlesCredentials('', '', ''),
    prepare: (n) => n.setOpenSubtitlesCredentials(
      'fixture-user',
      'fixture-password',
      'fixture-key',
    ),
    stores: {'player_os_user': '', 'player_os_key': ''},
    secure: {kOsPasswordKey: null},
    changes: {'osUsername': '', 'osPassword': '', 'osApiKey': ''},
  ),
  _Setter(
    'setSubSourceApiKey writes player_ss_key',
    (n) => n.setSubSourceApiKey('fixture-key'),
    stores: {'player_ss_key': 'fixture-key'},
    changes: {'subsourceApiKey': 'fixture-key'},
  ),
  _Setter(
    'clearCredentials removes both passwords and keeps the rest',
    (n) => n.clearCredentials(),
    prepare: (n) async {
      await n.setOpenSubtitlesCredentials('fixture-user', 'fixture-password');
      await n.setSubDlAuth(
        apiKey: 'fixture-key',
        email: 'fixture@example.test',
        pass: 'fixture-password-2',
      );
    },
    secure: {kOsPasswordKey: null, kSubDlPasswordKey: null},
    changes: {'osPassword': '', 'subdlPassword': ''},
  ),
];

/// The `PlayerSettingsNotifier` methods that have a case in this group, once
/// each however many cases a method has. `adapter_api_pin_test.dart` compares
/// it with the setters the class has, read from its source, so a setter added
/// without a case fails there.
Set<String> playerSettingsSettersWithCases() => {
  for (final setter in _setters) setter.method,
};

void playerSettingsContract(ContractBackend backend) {
  V2StorageService storage() => backend.storage;
  ProviderContainer container() => backend.container;
  PlayerSettings state() =>
      container().read(playerSettingsProvider).requireValue;

  group('PlayerSettingsNotifier', () {
    group('build', () {
      test('a fresh install builds the defaults', () async {
        container().read(playerSettingsProvider);
        await pumpEventQueue();

        expect(
          describePlayerSettings(state()),
          describePlayerSettings(const PlayerSettings()),
        );
        expect(
          describePlayerSettings(const PlayerSettings()),
          hasLength(38),
          reason: 'describePlayerSettings names every field',
        );
      });

      test('it builds from every stored value', () async {
        for (final MapEntry(:key, :value) in _storedPlayerSettings.entries) {
          await storage().setPlayerSetting(key, value);
        }
        final secrets = container().read(secureTokenStorageProvider);
        await secrets.write(kOsPasswordKey, 'fixture-os-password');
        await secrets.write(kSubDlPasswordKey, 'fixture-subdl-password');

        final built = await _settingsWhere(
          container(),
          (s) => s.osPassword.isNotEmpty && s.subdlPassword.isNotEmpty,
        );

        expect(
          describePlayerSettings(built),
          describePlayerSettings(_expectedFromStored),
        );
        // Every field is checked against a value that is not its default, so
        // a field `build` stopped reading would show.
        final defaults = describePlayerSettings(const PlayerSettings());
        for (final MapEntry(:key, :value) in describePlayerSettings(
          _expectedFromStored,
        ).entries) {
          expect(value, isNot(defaults[key]), reason: '$key is not a default');
        }
      });

      test('a double stored as an int builds as a double', () async {
        final s = storage();
        await s.setPlayerSetting('player_sub_size', 26);
        await s.setPlayerSetting('player_sub_bg_opacity', 1);
        await s.setPlayerSetting('player_sub_raise', 0);
        await s.setPlayerSetting('player_sub_text_opacity', 1);
        container().read(playerSettingsProvider);
        await pumpEventQueue();

        expect(state().subtitleSize, 26.0);
        expect(state().subtitleBackgroundOpacity, 1.0);
        expect(state().subtitleRaise, 0.0);
        expect(state().subtitleTextOpacity, 1.0);
      });

      test('a name this build does not know builds as its fallback', () async {
        final s = storage();
        await s.setPlayerSetting('player_gesture_left', 'swirl');
        await s.setPlayerSetting('player_gesture_right', 'swirl');
        await s.setPlayerSetting('player_sub_outline', 'swirl');
        await s.setPlayerSetting('player_sub_font', 'swirl');
        await s.setPlayerSetting('player_subtitle_default', 'swirl');
        await s.setPlayerSetting('player_wifi_quality', 'swirl');
        await s.setPlayerSetting('player_mobile_quality', 'swirl');
        await s.setPlayerSetting('player_quality_filter_mode', 'swirl');
        await s.setPlayerSetting('player_sub_encoding', 'Klingon-1');
        await s.setPlayerSetting('player_audio_language', 'Klingon');
        container().read(playerSettingsProvider);
        await pumpEventQueue();

        expect(state().leftGesture, PlayerGesture.none);
        expect(state().rightGesture, PlayerGesture.none);
        expect(state().subtitleOutline, SubtitleOutline.none);
        expect(state().subtitleFont, SubtitleFont.standard);
        expect(state().subtitleDefault, SubtitleDefault.auto);
        expect(state().wifiQuality, QualityPreference.automatic);
        expect(state().mobileQuality, QualityPreference.q1080);
        expect(state().qualityFilterMode, QualityFilterMode.any);
        expect(state().subtitleEncoding, '');
        expect(state().preferredAudioLanguage, '');
      });

      test('a language is stored by name and built as its code', () async {
        await storage().setPlayerSetting('player_audio_language', 'Hindi');
        container().read(playerSettingsProvider);
        await pumpEventQueue();
        expect(state().preferredAudioLanguage, 'hi');
      });

      test('Auto stays Auto and the keys no build reads are ignored', () async {
        final s = storage();
        // The keys an older build wrote and no build reads.
        await s.setPlayerSetting('player_network_buffer_mb', 128);
        await s.setPlayerSetting('player_readahead', 30);
        await s.setPlayerSetting('player_hdr_mode', 'auto');
        await s.setPlayerSetting('player_hdr_compute_peak', true);
        await s.setPlayerSetting('player_hdr_target_peak', 400);
        await s.setPlayerSetting('player_tone_map', 'bt.2390');
        await s.setPlayerSetting('player_inverse_tone_map', false);
        container().read(playerSettingsProvider);
        await pumpEventQueue();

        expect(state().bufferOverrideMb, isNull);
        expect(state().preferredPlayer, isNull);
        expect(
          describePlayerSettings(state()),
          describePlayerSettings(const PlayerSettings()),
        );
      });

      test('both account passwords come from the secure store', () async {
        final secrets = container().read(secureTokenStorageProvider);
        await secrets.write(kOsPasswordKey, 'fixture-os-password');
        await secrets.write(kSubDlPasswordKey, 'fixture-subdl-password');

        final built = await _settingsWhere(
          container(),
          (s) => s.osPassword.isNotEmpty && s.subdlPassword.isNotEmpty,
        );

        expect(built.osPassword, 'fixture-os-password');
        expect(built.subdlPassword, 'fixture-subdl-password');
        expect(storage().getString(kOsPasswordKey), isNull);
        expect(storage().getString(kSubDlPasswordKey), isNull);
      });

      test('a password a v2 install left in plaintext moves to the secure '
          'store', () async {
        await storage().setString(kOsPasswordKey, 'legacy-os-password');

        final built = await _settingsWhere(
          container(),
          (s) => s.osPassword.isNotEmpty,
        );

        expect(built.osPassword, 'legacy-os-password');
        await untilNoPlainCopy(storage(), kOsPasswordKey);
        expect(
          storage().getString(kOsPasswordKey),
          isNull,
          reason: 'the plaintext copy is gone',
        );
        expect(
          await container()
              .read(secureTokenStorageProvider)
              .read(kOsPasswordKey),
          'legacy-os-password',
        );
      });
    });

    group('setters', () {
      for (final setter in _setters) {
        test(setter.name, () async {
          final notifier = container().read(playerSettingsProvider.notifier);
          await pumpEventQueue(); // the passwords are folded in by now
          await setter.prepare?.call(notifier);
          final keysBefore = _playerKeys(storage());
          final stateBefore = describePlayerSettings(state());

          await setter.call(notifier);

          expect(_playerKeys(storage()), {
            ...keysBefore,
            ...setter.stores,
          }, reason: 'it writes these keys and no others');
          expect(
            _changed(stateBefore, describePlayerSettings(state())),
            setter.changes,
            reason: 'the state follows',
          );
          for (final MapEntry(:key, :value) in setter.secure.entries) {
            expect(
              await container().read(secureTokenStorageProvider).read(key),
              value,
              reason: '$key in the secure store',
            );
          }
        });
      }
    });
  });
}
