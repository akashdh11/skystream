/// What the viewer picked for the engine, from the store to the player: on each
/// platform, and what a switch of v2's still says.
library;

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/player/player_row_facts.dart';
import 'package:skystream/features/player/application/engine_choices.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart'
    show playerSettingsProvider;

import '../../../app/support/test_preferences.dart';
import '../../../support/new_engines.dart';
import '../../../support/player_settings_store.dart';

/// Everything a row of the new engines can store, none of it a default.
const _everything = <String, Object>{
  'player_buffer_seconds': 1800,
  'player_decoder_mode': 'swPlusHw',
  'player_audio_passthrough': 'off',
  'player_tone_mapping': 'hable',
  'player_deinterlace': 'on',
  'player_night_mode': true,
  'player_background_audio': true,
};

/// Each device by its name, with its system and whether it is a TV.
const _devices = <(String, TargetPlatform, bool tv)>[
  ('an Android phone or tablet', TargetPlatform.android, false),
  ('an Android TV', TargetPlatform.android, true),
  ('an iPhone or iPad', TargetPlatform.iOS, false),
  ('a Mac', TargetPlatform.macOS, false),
  ('Windows', TargetPlatform.windows, false),
  ('Linux', TargetPlatform.linux, false),
];

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  /// A device with [platform], and its engine, over [preferences].
  Future<ProviderContainer> over(
    Preferences preferences,
    TargetPlatform platform, {
    bool tv = false,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    final device = DeviceFacts(
      isTv: tv,
      isDesktopOs: switch (platform) {
        TargetPlatform.android || TargetPlatform.iOS => false,
        _ => true,
      },
      osLowRamFlag: false,
      is32BitUserland: false,
      totalRamMb: 4096,
    );
    final container = ProviderContainer.test(
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        ...playerSettingsInPreferences,
        playerRowFactsProvider.overrideWithValue(
          PlayerRowFacts.of(
            newEngineOn(platform),
            device,
            platform,
            turns: true,
          ),
        ),
      ],
    );
    await container.read(playerSettingsProvider.future);
    return container;
  }

  /// All that is picked, to compare at once.
  Object of(EngineChoices choices) => (
    length: choices.bufferLength,
    decoder: choices.decoderMode,
    passthrough: choices.passthrough,
    toneMapping: choices.toneMapping,
    deinterlace: choices.deinterlace,
    night: choices.nightMode,
    background: choices.backgroundAudio,
  );

  const nothing = EngineChoices();

  for (final (name, platform, tv) in _devices) {
    test(
      'on $name nothing is picked at first, and reading writes nothing',
      () async {
        final preferences = await testPreferences();
        final container = await over(preferences, platform, tv: tv);
        expect(of(container.read(engineChoicesProvider)), of(nothing));
        expect([
          for (final key in _everything.keys) preferences.peekRaw(key),
        ], everyElement(isNull));
      },
    );

    test(
      'on $name a choice counts where its row shows, and nowhere else',
      () async {
        final container = await over(
          await testPreferences(_everything),
          platform,
          tv: tv,
        );
        final android = platform == TargetPlatform.android;
        final mpv =
            platform == TargetPlatform.windows ||
            platform == TargetPlatform.linux;
        expect(
          of(container.read(engineChoicesProvider)),
          of(
            EngineChoices(
              bufferLength: const Duration(minutes: 30),
              decoderMode: android || mpv
                  ? DecoderMode.swPlusHw
                  : DecoderMode.auto,
              passthrough: tv ? PassthroughMode.off : PassthroughMode.auto,
              toneMapping: mpv ? ToneMapping.hable : ToneMapping.auto,
              deinterlace: mpv ? DeinterlaceMode.on : DeinterlaceMode.auto,
              nightMode: true,
              backgroundAudio:
                  !tv && (android || platform == TargetPlatform.iOS),
            ),
          ),
        );
      },
    );

    test(
      "on $name v2's hardware decoding, switched off, counts for nothing",
      () async {
        final preferences = await testPreferences({'player_hw_dec': false});
        final container = await over(preferences, platform, tv: tv);
        expect(
          container.read(engineChoicesProvider).decoderMode,
          DecoderMode.auto,
        );
        // The row says what holds, too.
        expect(container.read(decoderModeSetting.current), DecoderMode.auto);
        expect(container.read(hardwareDecoderSetting.current), isTrue);
      },
    );
  }

  test('the switch of a computer goes off and on again', () async {
    final preferences = await testPreferences();
    final container = await over(preferences, TargetPlatform.windows);
    for (final on in [false, true]) {
      await hardwareDecoderSetting.save(container.read, on);
      await pumpEventQueue();
      expect(container.read(hardwareDecoderSetting.current), on);
      expect(
        container.read(engineChoicesProvider).decoderMode,
        on ? DecoderMode.auto : DecoderMode.swPlusHw,
      );
    }
  });

  test('a name that this version does not know is Auto, and stays', () async {
    final preferences = await testPreferences({
      'player_decoder_mode': 'quantum',
      'player_audio_passthrough': 'quantum',
    });
    final container = await over(preferences, TargetPlatform.android, tv: true);
    expect(of(container.read(engineChoicesProvider)), of(nothing));
    expect(preferences.peekRaw('player_decoder_mode'), 'quantum');
  });
}
