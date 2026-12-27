/// What the rows of Settings that the player brings itself offer, start at and
/// say under their titles. Which device has which is `app_settings_test`'s.
library;

import 'package:flutter/widgets.dart' show Locale, TargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show DecoderMode;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/features/player/settings/player_rows.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../app/support/test_preferences.dart';
import '../../../support/player_settings_store.dart';
import '../../../support/settings_tree_check.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = lookupAppLocalizations(const Locale('en'));

  Future<ContainerSettingsScope> scope([
    TargetPlatform platform = TargetPlatform.android,
  ]) async => ContainerSettingsScope(
    platform: platform,
    ProviderContainer.test(
      overrides: [
        preferencesProvider.overrideWithValue(await testPreferences()),
        ...playerSettingsInPreferences,
      ],
    ),
  );

  test('"Play next episode" says what happens when an episode ends', () async {
    final to = await scope();
    String line() => playerAutoplayNextRow.line(l10n, to);
    expect(line(), 'The next episode starts by itself when one ends');
    await playerAutoplayNextRow.value.save(to.container.read, false);
    await pumpEventQueue();
    expect(line(), "The next episode is offered, and doesn't start by itself");
  });

  test('passthrough says that it is not used while night mode is on', () async {
    final to = await scope();
    String line() => playerPassthroughRow.line(l10n, to);
    expect(line(), 'Auto (recommended)');
    await playerNightModeRow.value.save(to.container.read, true);
    await pumpEventQueue();
    expect(line(), 'Not used while night mode is on');
    await playerNightModeRow.value.save(to.container.read, false);
    await pumpEventQueue();
    expect(line(), 'Auto (recommended)');
  });

  test(
    'passthrough says that it is not used while the app decodes the sound',
    () async {
      final to = await scope();
      String line() => playerPassthroughRow.line(l10n, to);
      for (final (mode, says) in const [
        (DecoderMode.swPlusHw, 'Not used while the app decodes the sound'),
        (DecoderMode.hwPreferHwAudio, 'Auto (recommended)'),
        (
          DecoderMode.hwPreferSwAudio,
          'Not used while the app decodes the sound',
        ),
        (DecoderMode.auto, 'Auto (recommended)'),
      ]) {
        await playerDecoderModesRow.value.save(to.container.read, mode);
        await pumpEventQueue();
        expect(line(), says, reason: mode.name);
      }
    },
  );

  test('on an Apple device the rows say what does not hold for HLS', () async {
    for (final (platform, tenMinutes, halfAnHour, nightMode) in const [
      (
        TargetPlatform.android,
        'Up to 10 min',
        'Up to 30 min',
        'Makes quiet voices louder and loud scenes quieter',
      ),
      (
        TargetPlatform.iOS,
        'Up to 10 min, HLS videos up to 2 min',
        // As a backup from an Android device brings it.
        'Up to 10 min, HLS videos up to 2 min',
        'Makes quiet voices louder and loud scenes quieter, but not in HLS '
            'videos',
      ),
    ]) {
      final to = await scope(platform);
      Future<String> length(int? minutes) async {
        final seconds = minutes == null ? null : minutes * 60;
        await playerBufferLengthRow.value.save(to.container.read, seconds);
        await pumpEventQueue();
        return playerBufferLengthRow.line(l10n, to);
      }

      expect(await length(null), 'Auto (recommended)');
      expect(await length(2), 'Up to 2 min');
      expect(await length(10), tenMinutes);
      expect(await length(30), halfAnHour);
      expect(playerNightModeRow.line(l10n, to), nightMode);
    }
  });

  test('subtitles are looked for in the language picked, else in the app’s and '
      'then in English', () {
    expect(subtitleLanguagesFor(picked: 'ta', app: 'kn'), ['ta']);
    expect(subtitleLanguagesFor(picked: '', app: 'kn'), ['kn', 'en']);
    expect(subtitleLanguagesFor(picked: '', app: 'en'), ['en']);
  });

  test('it offers Auto and the 44 languages of the player', () {
    final options = subtitleLanguageRow.options;
    expect(options, hasLength(45));
    expect(options.first.value, isEmpty);
    expect(options.first.label(l10n), 'Auto');
    expect(
      {for (final option in options) option.value},
      hasLength(45),
      reason: 'none is there twice',
    );
  });

  test('each row starts at what the player did before there was one', () async {
    final container = ProviderContainer.test(
      overrides: [
        preferencesProvider.overrideWithValue(await testPreferences(const {})),
      ],
    );
    expect(container.read(preferredSubtitleLanguage.current), isEmpty);
    expect(container.read(playerSeekPictures.current), isTrue);
    expect(container.read(playerStatsShown.current), isFalse);
  });
}
