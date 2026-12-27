import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:skystream/common/l10n/app_locale.dart'
    show kFallbackLocale, localeOfSavedTag;
import 'package:skystream/common/l10n/app_texts.dart' show languageNameIn;
import 'package:skystream/common/l10n/device_locale.dart'
    show deviceLocaleProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// General: the app's language. Null is the device's.
///
/// What is stored is the tag of a language, as v2 wrote it. Read as the app
/// reads it, `en-US` is English, and so is an empty one; a tag of no language of
/// the app is shown as it is, while the app speaks English.
final languageRow = ChoiceRow<String?>(
  id: 'general.language',
  icon: NfIcons.globe,
  title: (l10n) => l10n.language,
  value: MappedPref(
    PrefKeys.language,
    decode: (stored) => switch (stored) {
      null => null,
      '' => kFallbackLocale.toLanguageTag(),
      final tag => localeOfSavedTag(tag)?.toLanguageTag() ?? tag,
    },
    encode: (tag) => tag,
  ),
  options: [
    SettingsOption(
      null,
      (l10n) => l10n.settingsSystemDefault,
      line: (_, scope) => _ownName(scope.watch(deviceLocaleProvider)),
    ),
    for (final locale in AppLocalizations.supportedLocales)
      SettingsOption(locale.toLanguageTag(), (_) => _ownName(locale)),
  ],
  changesWholeApp: true,
);

/// What [locale], one of the app's, calls itself.
String _ownName(Locale locale) => languageNameIn(locale);

/// General: the tab the app starts in.
final defaultHomeScreenRow = ChoiceRow<AppDestination>(
  id: 'general.default-home-screen',
  icon: NfIcons.home,
  title: (l10n) => l10n.defaultHomeScreen,
  value: MappedPref(
    PrefKeys.defaultHomeScreen,
    decode: AppDestination.fromPath,
    encode: (tab) => tab.path,
  ),
  options: [
    SettingsOption(AppDestination.home, (l10n) => l10n.home),
    SettingsOption(AppDestination.explore, (l10n) => l10n.explore),
    SettingsOption(AppDestination.search, (l10n) => l10n.search),
    SettingsOption(AppDestination.library, (l10n) => l10n.library),
  ],
  // The one tab that isn't offered. The app does start there when an import
  // brings it.
  other: (l10n, _) => l10n.settings,
);

/// General: whether Home has the row "For you". Off, TMDB isn't asked for it
/// either.
final forYouRow = SwitchRow(
  id: 'general.for-you',
  icon: NfIcons.star,
  title: (l10n) => l10n.forYou,
  value: const PrefValue(PrefKeys.forYou),
  line: (l10n, _) => l10n.forYouLine,
);

/// General: whether what is watched is recorded.
final recordWatchHistoryRow = SwitchRow(
  id: 'general.watch-history',
  icon: NfIcons.history,
  title: (l10n) => l10n.recordWatchHistory,
  searchText: (l10n) => l10n.settingsWatchHistoryOn,
  value: _watchHistory,
  line: (l10n, scope) => scope.watch(_watchHistory.shown)
      ? l10n.settingsWatchHistoryOn
      : l10n.disabled,
);

const _watchHistory = PrefValue(PrefKeys.watchHistoryEnabled);

/// General, on desktops: whether the app fills the screen, as a computer plugged
/// into a television wants it. Never set is off.
final fullScreenModeRow = SwitchRow(
  id: 'general.full-screen',
  icon: NfIcons.monitor,
  title: (l10n) => l10n.fullScreenMode,
  shownWhen: onDesktop,
  value: MappedPref(
    PrefKeys.fullScreenMode,
    decode: (stored) => stored ?? false,
    encode: (on) => on,
  ),
  line: (l10n, _) => l10n.settingsFullScreenLine,
);

/// General, on a desktop that lets an app do it, as [works] says: whether the
/// window stays above all others. The pin of the title bar does the same, under
/// a mouse alone. [value] asks the window too.
SwitchRow stayOnTopRow({
  required SettingValue<bool> value,
  required bool Function(TargetPlatform platform) works,
}) => SwitchRow(
  id: 'general.stay-on-top',
  icon: NfIcons.layers,
  title: (l10n) => l10n.windowStayOnTop,
  shownWhen: (scope) => onDesktop(scope) && works(scope.platform),
  value: value,
);
