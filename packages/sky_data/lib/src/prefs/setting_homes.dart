import 'package:meta/meta.dart';

import 'pref_key.dart';
import 'pref_keys.dart';

/// Whose a setting is, and where it goes (batch 1, part 0).
@immutable
final class SettingHome {
  const SettingHome._({required this.isPersonal, required this.travel});

  /// A person's own: each profile has its value. It goes everywhere.
  static const SettingHome person = SettingHome._(
    isPersonal: true,
    travel: SettingTravel.everywhere,
  );

  /// A person's own, that only this device remembers.
  static const SettingHome personHere = SettingHome._(
    isPersonal: true,
    travel: SettingTravel.nowhere,
  );

  /// One for all the profiles. It goes everywhere.
  static const SettingHome everybody = SettingHome._(
    isPersonal: false,
    travel: SettingTravel.everywhere,
  );

  /// One for all the profiles of a device, and another device may well want
  /// something else: into a backup, and not to the other devices.
  static const SettingHome device = SettingHome._(
    isPersonal: false,
    travel: SettingTravel.files,
  );

  /// About this very device, or a note the app keeps for itself.
  static const SettingHome deviceOnly = SettingHome._(
    isPersonal: false,
    travel: SettingTravel.nowhere,
  );

  /// A key, or something that one can stand in.
  static const SettingHome key = SettingHome._(
    isPersonal: false,
    travel: SettingTravel.sealedFile,
  );

  final bool isPersonal;
  final SettingTravel travel;
}

/// Where a setting goes.
enum SettingTravel { everywhere, files, sealedFile, nowhere }

/// The home of each setting. A test fails for one that has none.
///
/// Those of an extension's own address, whose names begin with
/// [PrefKeys.customBaseUrlPrefix], are [SettingHome.everybody].
const Map<PrefKey<Object?>, SettingHome> settingHomes = {
  // A person's own.
  PrefKeys.activeProviderId: SettingHome.person,
  PrefKeys.activeProviderName: SettingHome.person,
  PrefKeys.playerSubtitleLanguage: SettingHome.person,
  PrefKeys.playerSubtitleDefault: SettingHome.person,
  PrefKeys.playerAudioLanguage: SettingHome.person,
  PrefKeys.partyName: SettingHome.person,
  PrefKeys.skipFiller: SettingHome.person,
  PrefKeys.forYou: SettingHome.person,
  PrefKeys.forYouNot: SettingHome.person,
  // What Home and the search for subtitles remember of them.
  PrefKeys.homeCategoryFilter: SettingHome.personHere,
  PrefKeys.homeSyncedRowShown: SettingHome.personHere,
  PrefKeys.playerSubtitleSearchLanguages: SettingHome.personHere,
  // Discord runs on this computer, with one person's account.
  PrefKeys.discordStatus: SettingHome.personHere,

  // One for all, everywhere.
  PrefKeys.themeMode: SettingHome.everybody,
  PrefKeys.language: SettingHome.everybody,
  PrefKeys.defaultHomeScreen: SettingHome.everybody,
  PrefKeys.exploreLanguage: SettingHome.everybody,
  PrefKeys.exploreAnimeTitleLanguage: SettingHome.everybody,
  PrefKeys.watchHistoryEnabled: SettingHome.everybody,
  PrefKeys.introDbIntegrationEnabled: SettingHome.everybody,
  PrefKeys.animeSkipIntegrationEnabled: SettingHome.everybody,
  PrefKeys.episodeSortAscending: SettingHome.everybody,
  PrefKeys.playerGestureLeft: SettingHome.everybody,
  PrefKeys.playerGestureRight: SettingHome.everybody,
  PrefKeys.playerDoubleTap: SettingHome.everybody,
  PrefKeys.playerSwipeSeek: SettingHome.everybody,
  PrefKeys.playerSeekDuration: SettingHome.everybody,
  PrefKeys.playerSubSize: SettingHome.everybody,
  PrefKeys.playerSubColor: SettingHome.everybody,
  PrefKeys.playerSubBg: SettingHome.everybody,
  PrefKeys.playerSubBgOpacity: SettingHome.everybody,
  PrefKeys.playerSubOutline: SettingHome.everybody,
  PrefKeys.playerSubRaise: SettingHome.everybody,
  PrefKeys.playerSubBold: SettingHome.everybody,
  PrefKeys.playerSubFont: SettingHome.everybody,
  PrefKeys.playerSubTextOpacity: SettingHome.everybody,
  PrefKeys.playerSubEncoding: SettingHome.everybody,
  PrefKeys.playerStyledSubtitlesMine: SettingHome.everybody,
  PrefKeys.playerShowRemaining: SettingHome.everybody,
  PrefKeys.playerShowVolume: SettingHome.everybody,
  PrefKeys.playerShowPip: SettingHome.everybody,
  PrefKeys.playerShowResize: SettingHome.everybody,
  PrefKeys.playerShowRotate: SettingHome.everybody,
  PrefKeys.playerShowPlaybackSpeed: SettingHome.everybody,
  PrefKeys.playerShowEpisodes: SettingHome.everybody,
  PrefKeys.playerAutoplayNext: SettingHome.everybody,
  PrefKeys.cloudStreamEnabled: SettingHome.everybody,
  PrefKeys.nuvioEnabled: SettingHome.everybody,
  PrefKeys.stremioCinemetaHelps: SettingHome.everybody,

  // One for all, and each device its own: the line, the screen, the sound.
  PrefKeys.downloadConcurrency: SettingHome.device,
  PrefKeys.downloadChunks: SettingHome.device,
  PrefKeys.githubProxyEnabled: SettingHome.device,
  PrefKeys.playerDefaultResize: SettingHome.device,
  PrefKeys.playerWifiQuality: SettingHome.device,
  PrefKeys.playerMobileQuality: SettingHome.device,
  PrefKeys.playerQualityFilterMode: SettingHome.device,
  PrefKeys.playerMaxVolume: SettingHome.device,
  PrefKeys.playerNightMode: SettingHome.device,
  PrefKeys.playerBackgroundAudio: SettingHome.device,
  PrefKeys.playerSeekPictures: SettingHome.device,
  PrefKeys.dohEnabled: SettingHome.device,
  PrefKeys.dohProvider: SettingHome.device,

  // Keys.
  PrefKeys.tmdbApiKey: SettingHome.key,
  PrefKeys.nuvioTmdbApiKey: SettingHome.key,
  PrefKeys.playerOsUser: SettingHome.key,
  PrefKeys.playerOsKey: SettingHome.key,
  PrefKeys.playerSubdlEmail: SettingHome.key,
  PrefKeys.playerSubdlKey: SettingHome.key,
  PrefKeys.playerSsKey: SettingHome.key,
  PrefKeys.dohCustomUrl: SettingHome.key,

  // This device's alone: its window, its folder, its decoder, its notes.
  PrefKeys.sidebarExpanded: SettingHome.deviceOnly,
  PrefKeys.fullScreenMode: SettingHome.deviceOnly,
  PrefKeys.alwaysOnTop: SettingHome.deviceOnly,
  PrefKeys.downloadDirectory: SettingHome.deviceOnly,
  PrefKeys.exploreMode: SettingHome.deviceOnly,
  PrefKeys.playerPreferred: SettingHome.deviceOnly,
  PrefKeys.playerHwDec: SettingHome.deviceOnly,
  PrefKeys.playerDecoderMode: SettingHome.deviceOnly,
  PrefKeys.playerAudioPassthrough: SettingHome.deviceOnly,
  PrefKeys.playerToneMapping: SettingHome.deviceOnly,
  PrefKeys.playerDeinterlace: SettingHome.deviceOnly,
  PrefKeys.playerBufferOverrideMb: SettingHome.deviceOnly,
  PrefKeys.playerBufferSeconds: SettingHome.deviceOnly,
  // By the sound's own way out of this device, and it names what was watched.
  PrefKeys.playerAudioDelays: SettingHome.deviceOnly,
  PrefKeys.playerStatsOverlay: SettingHome.deviceOnly,
  // What a server did on this device's line.
  PrefKeys.playerKnownServers: SettingHome.deviceOnly,
  // It names what was watched.
  PrefKeys.playerKnownChannels: SettingHome.deviceOnly,
  PrefKeys.devLoadAssets: SettingHome.deviceOnly,
  PrefKeys.devQoeLog: SettingHome.deviceOnly,
  PrefKeys.declinedUpdateTag: SettingHome.deviceOnly,
  PrefKeys.updateCheckedAt: SettingHome.deviceOnly,
  PrefKeys.updateFoundTag: SettingHome.deviceOnly,
  PrefKeys.lastDeviceIsTv: SettingHome.deviceOnly,
  PrefKeys.lastDeviceIsDesktopOs: SettingHome.deviceOnly,
  PrefKeys.lastDeviceTotalRamMb: SettingHome.deviceOnly,
  // v2's own note of the provider, read once for the first profile.
  PrefKeys.cloudStreamHomeProvider: SettingHome.deviceOnly,
  // Whether there is a debrid code, which lies in the secure store.
  PrefKeys.debridMark: SettingHome.deviceOnly,
  PrefKeys.v2ImportInterruptedLaunches: SettingHome.deviceOnly,
  PrefKeys.v2ImportVersion: SettingHome.deviceOnly,
  PrefKeys.v2SettingsBrought: SettingHome.deviceOnly,
  PrefKeys.v2ImportTold: SettingHome.deviceOnly,
  PrefKeys.hasLaunched: SettingHome.deviceOnly,
  PrefKeys.openProfile: SettingHome.deviceOnly,
  // Whether anybody may steer a device is said on that device alone.
  PrefKeys.phoneRemote: SettingHome.deviceOnly,
  PrefKeys.profilesToErase: SettingHome.deviceOnly,
  PrefKeys.syncState: SettingHome.deviceOnly,
  // Each device is told of a server on that device, or as it joins one there.
  PrefKeys.syncServer: SettingHome.deviceOnly,
  PrefKeys.extensionsWanted: SettingHome.deviceOnly,
};

final Map<String, SettingHome> _byName = {
  for (final MapEntry(:key, :value) in settingHomes.entries) key.name: value,
};

/// The home of the setting stored under [name]. One that nobody knows, as what
/// v2 left among ours, stays on its device.
SettingHome settingHomeOf(String name) =>
    _byName[name] ??
    (name.startsWith(PrefKeys.customBaseUrlPrefix)
        ? SettingHome.everybody
        : SettingHome.deviceOnly);
