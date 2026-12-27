/// The player's settings on the disk: a store as v2.9.1 wrote it reads as it
/// always did, and what a setter writes is what v2.9.1 wrote, down to the name
/// and the kind of the value.
///
/// Every name and value here is written out, and none is taken from the code
/// under test: about 109,000 installs hold these entries, and a renamed one
/// would silently put that setting back to its default.
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../../core/storage/contract/support.dart' show describePlayerSettings;
import '../../support/memory_secure_store.dart';

/// One setting: its [name] on the disk, a value v2.9.1 [wrote] that is not the
/// default, a value of [another] kind than it ever held, and the [field] of
/// [PlayerSettings] that shows it, with what that [reads] then.
typedef _Setting = ({
  String name,
  Object wrote,
  Object another,
  String field,
  Object reads,
});

const List<_Setting> _settings = [
  (
    name: 'player_gesture_left',
    wrote: 'volume',
    another: 3,
    field: 'leftGesture',
    reads: PlayerGesture.volume,
  ),
  (
    name: 'player_gesture_right',
    wrote: 'brightness',
    another: 3,
    field: 'rightGesture',
    reads: PlayerGesture.brightness,
  ),
  (
    name: 'player_double_tap',
    wrote: false,
    another: 'no',
    field: 'doubleTapEnabled',
    reads: false,
  ),
  (
    name: 'player_swipe_seek',
    wrote: false,
    another: 0,
    field: 'swipeSeekEnabled',
    reads: false,
  ),
  (
    name: 'player_seek_duration',
    wrote: 30,
    another: '30',
    field: 'seekDuration',
    reads: 30,
  ),
  (
    name: 'player_default_resize',
    wrote: 'Zoom',
    another: true,
    field: 'defaultResizeMode',
    reads: 'Zoom',
  ),
  (
    name: 'player_sub_size',
    wrote: 28.0,
    another: 'big',
    field: 'subtitleSize',
    reads: 28.0,
  ),
  (
    name: 'player_sub_color',
    wrote: 0xFFFFEB3B,
    another: 'yellow',
    field: 'subtitleColor',
    reads: 0xFFFFEB3B,
  ),
  (
    name: 'player_sub_bg',
    wrote: 0x80000000,
    another: 'black',
    field: 'subtitleBackgroundColor',
    reads: 0x80000000,
  ),
  (
    name: 'player_sub_bg_opacity',
    wrote: 0.6,
    another: 'half',
    field: 'subtitleBackgroundOpacity',
    reads: 0.6,
  ),
  (
    name: 'player_sub_outline',
    wrote: 'thick',
    another: 2,
    field: 'subtitleOutline',
    reads: SubtitleOutline.thick,
  ),
  (
    name: 'player_sub_raise',
    wrote: 0.1,
    another: true,
    field: 'subtitleRaise',
    reads: 0.1,
  ),
  (
    name: 'player_sub_bold',
    wrote: true,
    another: 1,
    field: 'subtitleBold',
    reads: true,
  ),
  (
    name: 'player_sub_font',
    wrote: 'serif',
    another: 1,
    field: 'subtitleFont',
    reads: SubtitleFont.serif,
  ),
  (
    name: 'player_sub_text_opacity',
    wrote: 0.5,
    another: 'half',
    field: 'subtitleTextOpacity',
    reads: 0.5,
  ),
  (
    name: 'player_sub_encoding',
    wrote: 'Windows-1251',
    another: 1251,
    field: 'subtitleEncoding',
    reads: 'Windows-1251',
  ),
  (
    name: 'player_subtitle_default',
    wrote: 'off',
    another: false,
    field: 'subtitleDefault',
    reads: SubtitleDefault.off,
  ),
  (
    name: 'player_audio_language',
    wrote: 'ja',
    another: 7,
    field: 'preferredAudioLanguage',
    reads: 'ja',
  ),
  (
    name: 'player_preferred',
    wrote: 'sample-player',
    another: 4,
    field: 'preferredPlayer',
    reads: 'sample-player',
  ),
  (
    name: 'player_wifi_quality',
    wrote: 'q720',
    another: 720,
    field: 'wifiQuality',
    reads: QualityPreference.q720,
  ),
  (
    name: 'player_mobile_quality',
    wrote: 'q480',
    another: 480,
    field: 'mobileQuality',
    reads: QualityPreference.q480,
  ),
  (
    name: 'player_quality_filter_mode',
    wrote: 'atOrAbove',
    another: 1,
    field: 'qualityFilterMode',
    reads: QualityFilterMode.atOrAbove,
  ),
  (
    name: 'player_buffer_override_mb',
    wrote: 256,
    another: '256',
    field: 'bufferOverrideMb',
    reads: 256,
  ),
  (
    name: 'player_max_volume',
    wrote: 150,
    another: 'loud',
    field: 'maxVolumePercent',
    reads: 150,
  ),
  (
    name: 'player_show_remaining',
    wrote: true,
    another: 1,
    field: 'showRemainingTime',
    reads: true,
  ),
  (
    name: 'player_show_volume',
    wrote: false,
    another: 0,
    field: 'showVolume',
    reads: false,
  ),
  (
    name: 'player_show_pip',
    wrote: false,
    another: 0,
    field: 'showPip',
    reads: false,
  ),
  (
    name: 'player_show_resize',
    wrote: false,
    another: 0,
    field: 'showResize',
    reads: false,
  ),
  (
    name: 'player_show_rotate',
    wrote: false,
    another: 0,
    field: 'showRotate',
    reads: false,
  ),
  (
    name: 'player_show_playback_speed',
    wrote: false,
    another: 0,
    field: 'showPlaybackSpeed',
    reads: false,
  ),
  (
    name: 'player_show_episodes',
    wrote: false,
    another: 0,
    field: 'showEpisodes',
    reads: false,
  ),
  (
    name: 'player_os_user',
    wrote: 'viewer',
    another: 1,
    field: 'osUsername',
    reads: 'viewer',
  ),
  (
    name: 'player_os_key',
    wrote: 'made-up-1',
    another: 1,
    field: 'osApiKey',
    reads: 'made-up-1',
  ),
  (
    name: 'player_subdl_email',
    wrote: 'viewer@example.test',
    another: 1,
    field: 'subdlEmail',
    reads: 'viewer@example.test',
  ),
  (
    name: 'player_subdl_key',
    wrote: 'made-up-2',
    another: 1,
    field: 'subdlApiKey',
    reads: 'made-up-2',
  ),
  (
    name: 'player_ss_key',
    wrote: 'made-up-3',
    another: 1,
    field: 'subsourceApiKey',
    reads: 'made-up-3',
  ),
];

/// The two fields that are never in this store: the accounts' passwords.
const _elsewhere = {'osPassword', 'subdlPassword'};

final Map<String, Object?> _defaults = describePlayerSettings(
  const PlayerSettings(),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemorySharedPreferencesAsync disk;

  /// The settings over a store that holds [stored] and nothing else.
  Future<ProviderContainer> over(Map<String, Object> stored) async {
    disk = InMemorySharedPreferencesAsync.withData(stored);
    SharedPreferencesAsyncPlatform.instance = disk;
    final directory = Directory.systemTemp.createTempSync('player_settings_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final container = ProviderContainer(
      overrides: [
        appSupportDirectoryProvider.overrideWithValue(directory),
        preferencesProvider.overrideWithValue(await Preferences.open()),
        secureStoreProvider.overrideWithValue(MemorySecureStore()),
      ],
      retry: (_, _) => null,
    );
    addTearDown(container.dispose);
    container.listen(playerSettingsProvider, (_, _) {}, onError: (_, _) {});
    await pumpEventQueue();
    return container;
  }

  /// What the player goes by, field by field: it takes the defaults for
  /// settings that can't be read.
  Map<String, Object?> read(ProviderContainer container) =>
      describePlayerSettings(
        container.read(playerSettingsProvider).value ?? const PlayerSettings(),
      );

  /// All that is on the disk, each value with its kind: 28 and 28.0 are equal
  /// in Dart and two different entries on a disk.
  Future<Map<String, String>> written() async {
    final all = await disk.getPreferences(
      const GetPreferencesParameters(filter: PreferencesFilters()),
      const SharedPreferencesOptions(),
    );
    return {
      for (final MapEntry(:key, :value) in all.entries)
        key: '${value.runtimeType} $value',
    };
  }

  test(
    'a store as v2.9.1 wrote it reads as it did, and stays as it is',
    () async {
      final container = await over({
        for (final s in _settings) s.name: s.wrote,
      });
      expect(read(container), {
        for (final field in _elsewhere) field: '',
        for (final s in _settings) s.field: s.reads,
      });
      for (final s in _settings) {
        expect(
          s.reads,
          isNot(_defaults[s.field]),
          reason: '${s.name} is not its default',
        );
      }
      expect(
        {..._elsewhere, for (final s in _settings) s.field},
        _defaults.keys.toSet(),
        reason: 'every field of PlayerSettings',
      );
      expect(await written(), {
        for (final s in _settings) s.name: '${s.wrote.runtimeType} ${s.wrote}',
      }, reason: 'reading writes nothing');
    },
  );

  // Many of them hold the same value above, where one could be read from
  // another's entry unseen.
  test('each of them alone changes its own field and no other', () async {
    for (final s in _settings) {
      final container = await over({s.name: s.wrote});
      expect(read(container), {..._defaults, s.field: s.reads}, reason: s.name);
    }
  });

  test(
    'a number the platform hands back as the other kind reads the same',
    () async {
      final container = await over({
        'player_sub_size': 28,
        'player_sub_bg_opacity': 1,
        'player_sub_raise': 0,
        'player_sub_text_opacity': 1,
        'player_sub_color': 4294961979.0,
        'player_sub_bg': 2147483648.0,
        'player_seek_duration': 30.0,
        'player_buffer_override_mb': 256.0,
        'player_max_volume': 150.0,
      });
      expect(read(container), {
        ..._defaults,
        'subtitleSize': 28.0,
        'subtitleBackgroundOpacity': 1.0,
        'subtitleColor': 0xFFFFEB3B,
        'subtitleBackgroundColor': 0x80000000,
        'seekDuration': 30,
        'bufferOverrideMb': 256,
        'maxVolumePercent': 150,
      });
    },
  );

  test('a word no build knows reads as it did', () async {
    final container = await over({
      for (final s in _settings)
        if (s.wrote is String) s.name: 'swirl',
    });
    expect(read(container), {
      ..._defaults,
      // An unknown gesture is no gesture, and not the default one.
      'leftGesture': PlayerGesture.none,
      'rightGesture': PlayerGesture.none,
      // These four are kept as they are written.
      'defaultResizeMode': 'swirl',
      'preferredPlayer': 'swirl',
      'osUsername': 'swirl',
      'osApiKey': 'swirl',
      'subdlEmail': 'swirl',
      'subdlApiKey': 'swirl',
      'subsourceApiKey': 'swirl',
    });
  });

  test('a store with another kind of value in each setting plays by the '
      'defaults, and stays as it is', () async {
    final container = await over({
      for (final s in _settings) s.name: s.another,
    });
    expect(read(container), _defaults);
    expect(await written(), {
      for (final s in _settings)
        s.name: '${s.another.runtimeType} ${s.another}',
    });
  });

  test(
    'one setting of another kind costs no other setting its value',
    () async {
      final container = await over({
        for (final s in _settings) s.name: s.wrote,
        'player_seek_duration': 'thirty',
      });
      expect(read(container), {
        for (final field in _elsewhere) field: '',
        for (final s in _settings) s.field: s.reads,
        'seekDuration': 10,
      });
    },
  );

  test(
    'every setter writes the name and the kind of value v2.9.1 wrote',
    () async {
      final container = await over({
        // Not the player's, and not a setter's to touch.
        'theme_mode': 'dark',
      });
      final n = container.read(playerSettingsProvider.notifier);
      await n.setLeftGesture(PlayerGesture.volume);
      await n.setRightGesture(PlayerGesture.none);
      await n.setDoubleTapEnabled(false);
      await n.setSwipeSeekEnabled(false);
      await n.setSeekDuration(30);
      await n.setDefaultResizeMode('Zoom');
      await n.setSubtitleSettings(28, 0xFFFFEB3B, 0x80000000, 0.75);
      await n.setSubtitleOutline(SubtitleOutline.thick);
      await n.setSubtitleRaise(0.1);
      await n.setSubtitleBold(true);
      await n.setSubtitleFont(SubtitleFont.serif);
      await n.setSubtitleTextOpacity(0.5);
      await n.setSubtitleEncoding('Windows-1251');
      await n.setSubtitleDefault(SubtitleDefault.off);
      await n.setPreferredAudioLanguage('Japanese');
      await n.setPreferredPlayer('sample-player');
      await n.setWifiQuality(QualityPreference.q720);
      await n.setMobileQuality(QualityPreference.q480);
      await n.setQualityFilterMode(QualityFilterMode.atOrAbove);
      await n.setBufferOverrideMb(256);
      await n.setMaxVolumePercent(150);
      await n.setShowRemainingTime(true);
      await n.setShowVolume(false);
      await n.setShowPip(false);
      await n.setShowResize(false);
      await n.setShowRotate(false);
      await n.setShowPlaybackSpeed(false);
      await n.setShowEpisodes(false);
      await n.setOpenSubtitlesCredentials('viewer', 'word-1', 'made-up-1');
      await n.setSubDlAuth(
        apiKey: 'made-up-2',
        email: 'viewer@example.test',
        pass: 'word-2',
      );
      await n.setSubSourceApiKey('made-up-3');

      // No password among them, and no name that is new.
      expect(await written(), {
        'theme_mode': 'String dark',
        'player_gesture_left': 'String volume',
        'player_gesture_right': 'String none',
        'player_double_tap': 'bool false',
        'player_swipe_seek': 'bool false',
        'player_seek_duration': 'int 30',
        'player_default_resize': 'String Zoom',
        'player_sub_size': 'double 28.0',
        'player_sub_color': 'int 4294961979',
        'player_sub_bg': 'int 2147483648',
        'player_sub_bg_opacity': 'double 0.75',
        'player_sub_outline': 'String thick',
        'player_sub_raise': 'double 0.1',
        'player_sub_bold': 'bool true',
        'player_sub_font': 'String serif',
        'player_sub_text_opacity': 'double 0.5',
        'player_sub_encoding': 'String Windows-1251',
        'player_subtitle_default': 'String off',
        'player_audio_language': 'String ja',
        'player_preferred': 'String sample-player',
        'player_wifi_quality': 'String q720',
        'player_mobile_quality': 'String q480',
        'player_quality_filter_mode': 'String atOrAbove',
        'player_buffer_override_mb': 'int 256',
        'player_max_volume': 'int 150',
        'player_show_remaining': 'bool true',
        'player_show_volume': 'bool false',
        'player_show_pip': 'bool false',
        'player_show_resize': 'bool false',
        'player_show_rotate': 'bool false',
        'player_show_playback_speed': 'bool false',
        'player_show_episodes': 'bool false',
        'player_os_user': 'String viewer',
        'player_os_key': 'String made-up-1',
        'player_subdl_email': 'String viewer@example.test',
        'player_subdl_key': 'String made-up-2',
        'player_ss_key': 'String made-up-3',
      });
    },
  );

  test('what a setter takes back, empties or resets is written as v2.9.1 '
      'wrote it', () async {
    final container = await over({for (final s in _settings) s.name: s.wrote});
    final n = container.read(playerSettingsProvider.notifier);
    // Null takes the entry away: that is how "the app's own" and Auto are kept.
    await n.setPreferredPlayer(null);
    await n.setBufferOverrideMb(null);
    // A word nobody knows is kept as an empty one, and not as none.
    await n.setPreferredAudioLanguage('Klingon');
    await n.setSubDlApiKey('made-up-4');
    await n.resetSubtitleSettings();

    final after = await written();
    expect(after.keys, isNot(contains('player_preferred')));
    expect(after.keys, isNot(contains('player_buffer_override_mb')));
    // And nobody has chosen an outline after a reset.
    expect(after.keys, isNot(contains('player_sub_outline')));
    expect(after, hasLength(_settings.length - 3));
    expect(
      {
        for (final name in [
          'player_audio_language',
          'player_subdl_key',
          'player_subdl_email',
        ])
          name: after[name],
      },
      {
        'player_audio_language': 'String ',
        'player_subdl_key': 'String made-up-4',
        'player_subdl_email': 'String ',
      },
    );
    expect(
      {
        for (final MapEntry(:key, :value) in after.entries)
          if (key.startsWith('player_sub_')) key: value,
      },
      {
        'player_sub_size': 'double 22.0',
        'player_sub_color': 'int 4294967295',
        'player_sub_bg': 'int 0',
        'player_sub_bg_opacity': 'double 0.75',
        'player_sub_raise': 'double 0.0',
        'player_sub_bold': 'bool false',
        'player_sub_font': 'String standard',
        'player_sub_text_opacity': 'double 1.0',
        'player_sub_encoding': 'String ',
      },
    );
  });
}
