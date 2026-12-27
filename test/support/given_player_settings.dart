import 'dart:async' show unawaited;

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

/// The player's settings as a test gives them, over the store that the test runs
/// on.
///
/// They are put into the store and the app's own `build` runs, so that a change
/// comes back from the store as it does in the app: with nothing but a fixed
/// answer for `build`, a setter would store its value and nobody would hear of it.
///
/// That `build` looks for two passwords as well: the test needs a
/// `secureStoreProvider` of its own.
Override givenPlayerSettings(PlayerSettings given) =>
    playerSettingsProvider.overrideWithBuild((ref, notifier) {
      _store(given, ref.read(preferencesProvider));
      notifier.build();
      return given;
    });

/// Puts what [given] has other than a fresh install into [prefs]. What a test
/// has stored itself stays.
void _store(PlayerSettings given, Preferences prefs) {
  const fresh = PlayerSettings();
  void put(String name, Object? value, Object? usual) {
    if (value != usual) unawaited(prefs.setRaw(name, value));
  }

  put(
    PrefKeys.playerGestureLeft.name,
    given.leftGesture.name,
    fresh.leftGesture.name,
  );
  put(
    PrefKeys.playerGestureRight.name,
    given.rightGesture.name,
    fresh.rightGesture.name,
  );
  put(
    PrefKeys.playerDoubleTap.name,
    given.doubleTapEnabled,
    fresh.doubleTapEnabled,
  );
  put(
    PrefKeys.playerSwipeSeek.name,
    given.swipeSeekEnabled,
    fresh.swipeSeekEnabled,
  );
  put(PrefKeys.playerSeekDuration.name, given.seekDuration, fresh.seekDuration);
  put(
    PrefKeys.playerDefaultResize.name,
    given.defaultResizeMode,
    fresh.defaultResizeMode,
  );
  put(PrefKeys.playerSubSize.name, given.subtitleSize, fresh.subtitleSize);
  put(PrefKeys.playerSubColor.name, given.subtitleColor, fresh.subtitleColor);
  put(
    PrefKeys.playerSubBg.name,
    given.subtitleBackgroundColor,
    fresh.subtitleBackgroundColor,
  );
  put(
    PrefKeys.playerSubBgOpacity.name,
    given.subtitleBackgroundOpacity,
    fresh.subtitleBackgroundOpacity,
  );
  put(
    PrefKeys.playerSubOutline.name,
    given.subtitleOutline.name,
    PlayerSettings.usualOutline(boxOpacity: given.subtitleBackgroundOpacity)
        .name,
  );
  put(PrefKeys.playerSubRaise.name, given.subtitleRaise, fresh.subtitleRaise);
  put(PrefKeys.playerSubBold.name, given.subtitleBold, fresh.subtitleBold);
  put(
    PrefKeys.playerSubFont.name,
    given.subtitleFont.name,
    fresh.subtitleFont.name,
  );
  put(
    PrefKeys.playerSubTextOpacity.name,
    given.subtitleTextOpacity,
    fresh.subtitleTextOpacity,
  );
  put(
    PrefKeys.playerSubEncoding.name,
    given.subtitleEncoding,
    fresh.subtitleEncoding,
  );
  put(
    PrefKeys.playerSubtitleDefault.name,
    given.subtitleDefault.name,
    fresh.subtitleDefault.name,
  );
  put(
    PrefKeys.playerAudioLanguage.name,
    given.preferredAudioLanguage,
    fresh.preferredAudioLanguage,
  );
  put(
    PrefKeys.playerPreferred.name,
    given.preferredPlayer,
    fresh.preferredPlayer,
  );
  put(
    PrefKeys.playerWifiQuality.name,
    given.wifiQuality.name,
    fresh.wifiQuality.name,
  );
  put(
    PrefKeys.playerMobileQuality.name,
    given.mobileQuality.name,
    fresh.mobileQuality.name,
  );
  put(
    PrefKeys.playerQualityFilterMode.name,
    given.qualityFilterMode.name,
    fresh.qualityFilterMode.name,
  );
  put(
    PrefKeys.playerBufferOverrideMb.name,
    given.bufferOverrideMb,
    fresh.bufferOverrideMb,
  );
  put(
    PrefKeys.playerMaxVolume.name,
    given.maxVolumePercent,
    fresh.maxVolumePercent,
  );
  put(
    PrefKeys.playerShowRemaining.name,
    given.showRemainingTime,
    fresh.showRemainingTime,
  );
  put(PrefKeys.playerShowVolume.name, given.showVolume, fresh.showVolume);
  put(PrefKeys.playerShowPip.name, given.showPip, fresh.showPip);
  put(PrefKeys.playerShowResize.name, given.showResize, fresh.showResize);
  put(PrefKeys.playerShowRotate.name, given.showRotate, fresh.showRotate);
  put(
    PrefKeys.playerShowPlaybackSpeed.name,
    given.showPlaybackSpeed,
    fresh.showPlaybackSpeed,
  );
  put(PrefKeys.playerShowEpisodes.name, given.showEpisodes, fresh.showEpisodes);
  put(PrefKeys.playerOsUser.name, given.osUsername, fresh.osUsername);
  put(PrefKeys.playerOsKey.name, given.osApiKey, fresh.osApiKey);
  put(PrefKeys.playerSubdlEmail.name, given.subdlEmail, fresh.subdlEmail);
  put(PrefKeys.playerSubdlKey.name, given.subdlApiKey, fresh.subdlApiKey);
  put(PrefKeys.playerSsKey.name, given.subsourceApiKey, fresh.subsourceApiKey);
}
