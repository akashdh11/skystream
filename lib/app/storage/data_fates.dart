import 'dart:io' show Directory, File;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:path/path.dart' as p;
import 'package:sky_data/sky_data.dart'
    show
        PrefKey,
        PrefKeys,
        Profile,
        ProfileNames,
        SecretCopies,
        SecureKeys,
        SettingsFileStore,
        V2Box;

/// What becomes of something the app stores when a person starts over (plan 6F,
/// R9 and §3).
///
/// Everything stored has one, here: each table, each setting, each sign-in and
/// each file or folder. `test/app/storage/data_fates_test.dart` fails for one
/// that has none, so whoever stores something new decides it then, and not the
/// person who loses it, or finds it again, later.
enum Fate {
  /// It goes with Reset Data, and with a Factory Reset.
  cleared,

  /// The app can get it again. "Clear cache" empties it (`appCaches`), and so do
  /// both resets.
  cache,

  /// It stays through Reset Data. Only a Factory Reset takes it.
  kept,

  /// It stays through both: nothing of the person's is in it.
  always,
}

/// The tables of the database, by their names in it. `clearUserData` of
/// `sky_data` deletes those that are [Fate.cleared].
const Map<String, Fate> tableFates = {
  'bookmarks': Fate.cleared,
  'history_entries': Fate.cleared,
  'episode_progress': Fate.cleared,
  'episode_watch_overrides': Fate.cleared,
  'search_history': Fate.cleared,
  'collections': Fate.cleared,
  'collection_titles': Fate.cleared,
  // The other profiles go whole, files and sign-ins with them. A sync ends with
  // them, so nobody needs the marks of what was changed.
  'profiles': Fate.cleared,
  'change_marks': Fate.cleared,
  // What waits to be sent goes. The marks of the sign-ins stay with them.
  'tracker_sync': Fate.kept,
  'home_snapshots': Fate.cache,
  'http_cache_entries': Fate.cache,
  'extension_repositories': Fate.kept,
  'extension_repository_notes': Fate.kept,
  'extension_plugins': Fate.kept,
  'extension_data': Fate.kept,
  'extension_failures': Fate.kept,
  // Finished films stay, and the app has to know them.
  'download_titles': Fate.kept,
  'download_records': Fate.kept,
  // Without them v2's data would come back at the next start.
  'import_checkpoints': Fate.kept,
};

/// The settings that go with Reset Data.
const List<PrefKey<Object?>> clearedSettings = [
  PrefKeys.themeMode,
  PrefKeys.sidebarExpanded,
  PrefKeys.fullScreenMode,
  PrefKeys.declinedUpdateTag,
  PrefKeys.updateCheckedAt,
  PrefKeys.updateFoundTag,
  PrefKeys.defaultHomeScreen,
  PrefKeys.downloadConcurrency,
  PrefKeys.downloadChunks,
  PrefKeys.devLoadAssets,
  PrefKeys.devQoeLog,
  PrefKeys.activeProviderId,
  PrefKeys.activeProviderName,
  PrefKeys.homeCategoryFilter,
  PrefKeys.homeSyncedRowShown,
  PrefKeys.language,
  PrefKeys.exploreLanguage,
  PrefKeys.exploreMode,
  PrefKeys.exploreAnimeTitleLanguage,
  PrefKeys.partyName,
  PrefKeys.skipFiller,
  PrefKeys.watchHistoryEnabled,
  PrefKeys.alwaysOnTop,
  PrefKeys.phoneRemote,
  PrefKeys.discordStatus,
  PrefKeys.githubProxyEnabled,
  PrefKeys.introDbIntegrationEnabled,
  PrefKeys.animeSkipIntegrationEnabled,
  PrefKeys.tmdbApiKey,
  PrefKeys.nuvioTmdbApiKey,
  PrefKeys.episodeSortAscending,
  PrefKeys.playerGestureLeft,
  PrefKeys.playerGestureRight,
  PrefKeys.playerDoubleTap,
  PrefKeys.playerSwipeSeek,
  PrefKeys.playerSeekDuration,
  PrefKeys.playerDefaultResize,
  PrefKeys.playerSubSize,
  PrefKeys.playerSubColor,
  PrefKeys.playerSubBg,
  PrefKeys.playerSubBgOpacity,
  PrefKeys.playerSubOutline,
  PrefKeys.playerSubRaise,
  PrefKeys.playerSubBold,
  PrefKeys.playerSubFont,
  PrefKeys.playerSubTextOpacity,
  PrefKeys.playerSubEncoding,
  PrefKeys.playerSubtitleDefault,
  PrefKeys.playerAudioLanguage,
  PrefKeys.playerHwDec,
  PrefKeys.playerPreferred,
  PrefKeys.playerWifiQuality,
  PrefKeys.playerMobileQuality,
  PrefKeys.playerQualityFilterMode,
  PrefKeys.playerBufferOverrideMb,
  PrefKeys.playerMaxVolume,
  PrefKeys.playerShowRemaining,
  PrefKeys.playerShowVolume,
  PrefKeys.playerShowPip,
  PrefKeys.playerShowResize,
  PrefKeys.playerShowRotate,
  PrefKeys.playerShowPlaybackSpeed,
  PrefKeys.playerShowEpisodes,
  PrefKeys.playerAutoplayNext,
  PrefKeys.playerAudioDelays,
  PrefKeys.playerKnownServers,
  PrefKeys.playerKnownChannels,
  PrefKeys.playerSubtitleSearchLanguages,
  PrefKeys.playerStyledSubtitlesMine,
  PrefKeys.playerSubtitleLanguage,
  PrefKeys.playerSeekPictures,
  PrefKeys.playerStatsOverlay,
  PrefKeys.playerBufferSeconds,
  PrefKeys.playerDecoderMode,
  PrefKeys.playerAudioPassthrough,
  PrefKeys.playerToneMapping,
  PrefKeys.playerDeinterlace,
  PrefKeys.playerNightMode,
  PrefKeys.playerBackgroundAudio,
  PrefKeys.playerOsUser,
  PrefKeys.playerOsKey,
  PrefKeys.playerSubdlEmail,
  PrefKeys.playerSubdlKey,
  PrefKeys.playerSsKey,
  // There is the first profile alone afterwards.
  PrefKeys.openProfile,
  // The sync ends here, and what it asked for with it.
  PrefKeys.syncState,
  PrefKeys.syncServer,
  PrefKeys.extensionsWanted,
  PrefKeys.forYou,
  PrefKeys.forYouNot,
  // By name, and one of them written: `settingsAfterReset`.
  PrefKeys.dohEnabled,
  PrefKeys.dohProvider,
  PrefKeys.dohCustomUrl,
];

/// The settings that stay through Reset Data.
const List<PrefKey<Object?>> keptSettings = [
  // Finished films are looked for in the folder that is set now, and the
  // question promises that downloads stay.
  PrefKeys.downloadDirectory,
  // The extensions stay, and with them which systems are on, and whether
  // Cinemeta helps.
  PrefKeys.cloudStreamEnabled,
  PrefKeys.nuvioEnabled,
  PrefKeys.stremioCinemetaHelps,
  PrefKeys.cloudStreamHomeProvider,
  // The code for debrid stays, and this says whether there is one. "Off" also
  // keeps out a code whose deletion the secure store still owes.
  PrefKeys.debridMark,
  // The other profiles go with the data. Should the reset be cut off after that,
  // the next start finishes them by this.
  PrefKeys.profilesToErase,
  // Facts about the device, for a start that can't ask it in time.
  PrefKeys.lastDeviceIsTv,
  PrefKeys.lastDeviceIsDesktopOs,
  PrefKeys.lastDeviceTotalRamMb,
  // What v2 left behind is told once, and Reset Data changes nothing about it.
  PrefKeys.v2ImportTold,
  // The app has started before, whatever is cleared.
  PrefKeys.hasLaunched,
  // Without them v2's data would come back at the next start.
  PrefKeys.v2ImportInterruptedLaunches,
  PrefKeys.v2SettingsBrought,
  PrefKeys.v2ImportVersion,
];

/// The names of DNS over HTTPS' settings, ours and v2's alike.
final Set<String> _doh = {
  PrefKeys.dohEnabled.name,
  PrefKeys.dohProvider.name,
  PrefKeys.dohCustomUrl.name,
};

/// What v2's plugin puts before its names on iOS and macOS, where they lie among
/// ours.
const String _v2Prefix = 'flutter.';

/// What Reset Data writes over [names], everything the settings hold on
/// [platform]: null for what goes, and nothing for what stays.
///
/// - DNS over HTTPS is written as switched off. Without the entry the next start
///   would copy what v2 had once more.
/// - Plain copies of sign-ins stay, the empty ones too, each of which is a
///   deletion that the secure store still owes. The two passwords among
///   [secretFates] go through `AppSecrets` afterwards, and never by name here.
/// - Another profile's settings than the first one's go, everywhere. The plain
///   copies of its sign-ins are left to `AppSecrets`, which has deleted them: an
///   empty one is a deletion that the store still owes.
/// - A name nobody knows goes where the store is the app's own. On iOS and macOS
///   the system and v2 write into the same place, so there it stays.
Map<String, Object?> settingsAfterReset(
  Iterable<String> names, {
  required TargetPlatform platform,
}) {
  final apple =
      platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
  final cleared = {for (final key in clearedSettings) key.name};
  final kept = {
    for (final key in keptSettings) key.name,
    ...secretFates.keys,
    SecretCopies.overtakenName,
  };
  bool goes(String name) {
    if (_isOfAnother(name)) return !SecureKeys.isOne(name);
    if (kept.contains(name)) return false;
    if (cleared.contains(name)) return true;
    if (name.startsWith(PrefKeys.customBaseUrlPrefix)) return true;
    if (!apple) return true;
    return name.startsWith(_v2Prefix) &&
        _doh.contains(name.substring(_v2Prefix.length));
  }

  return {
    for (final name in names)
      if (goes(name)) name: null,
    PrefKeys.dohEnabled.name: false,
  };
}

/// Whether the setting or the secret [name] is that of a profile beside the first.
bool _isOfAnother(String name) =>
    ProfileNames.read(name).profile != Profile.firstId;

/// The names in the secure store, as the first profile has them: another one's go
/// with it. Those that are [Fate.cleared] are deleted through `AppSecrets`, which
/// sees to their plain copies.
const Map<String, Fate> secretFates = {
  SecureKeys.traktAccessToken: Fate.kept,
  SecureKeys.traktRefreshToken: Fate.kept,
  SecureKeys.traktTokenExpiresAt: Fate.kept,
  SecureKeys.simklAccessToken: Fate.kept,
  SecureKeys.simklRefreshToken: Fate.kept,
  SecureKeys.simklTokenExpiresAt: Fate.kept,
  SecureKeys.malAccessToken: Fate.kept,
  SecureKeys.malRefreshToken: Fate.kept,
  SecureKeys.anilistAccessToken: Fate.kept,
  SecureKeys.debridProvider: Fate.kept,
  SecureKeys.debridApiKey: Fate.kept,
  SecureKeys.debridUsername: Fate.kept,
  SecureKeys.playerOsPass: Fate.cleared,
  SecureKeys.playerSubdlPass: Fate.cleared,
  // Reset Data ends the sync on this device.
  SecureKeys.syncSecret: Fate.cleared,
  // With the extensions' settings, which it reads.
  SecureKeys.extensionValuesKey: Fate.kept,
  // As a sign-in. With the switch off it lets nobody in.
  SecureKeys.remotePairings: Fate.kept,
  SecureKeys.tmdbSession: Fate.kept,
};

/// Whether [name] is that of a plain copy which stays, or of the note about them:
/// outside Android they lie among the settings, and a sign-in that is renewed
/// while those are held must not get lost, nor a deletion that is still owed.
bool isKeptCopy(String name) =>
    secretFates[name] == Fate.kept ||
    name == SecretCopies.overtakenName ||
    _isOfAnother(name) && SecureKeys.isOne(name);

/// The boxes that v2 left. Those with what a person has watched, searched and set
/// go with it, once the import is done: they would tell it all, and an importer
/// that had to run again would bring it back.
const Map<V2Box, Fate> v2BoxFates = {
  V2Box.library: Fate.cleared,
  V2Box.history: Fate.cleared,
  V2Box.settings: Fate.cleared,
  V2Box.extensionData: Fate.kept,
  V2Box.downloads: Fate.kept,
};

/// The folders of the app that something of its lies in.
enum AppFolder {
  /// `getApplicationSupportDirectory`.
  support,

  /// `getApplicationCacheDirectory`.
  cache,

  /// `getTemporaryDirectory`. On Linux, macOS and Windows every program writes
  /// there, so nothing in it goes but what is named here.
  temp,

  /// `no_backup`, beside Android's support folder.
  noBackup,

  /// `databases`, beside it too.
  databases,
}

/// The name of the note that a Factory Reset leaves, for the next start to finish
/// it by (`ResetNoteFile`).
const String kResetNoteFile = 'factory_reset.json';

/// Something the app keeps as a file or a folder: where, by which name, and what
/// becomes of it. `*` stands for any text.
typedef StoredFile = ({AppFolder folder, String name, Fate fate});

/// Every file and folder of the app's. Where two fit a name, the first counts.
///
/// What a person has saved for themselves isn't here: finished downloads, saved
/// logs and subtitles stay, whatever is reset. The parts of downloads that
/// aren't finished lie beside the finished ones, and a Factory Reset has
/// `eraseUnfinishedDownloads` delete those.
const List<StoredFile> storedFiles = [
  // How a second start finds the first one.
  (folder: AppFolder.support, name: 'instance.lock', fate: Fate.always),
  (folder: AppFolder.support, name: 'focus.request', fate: Fate.always),
  // A Factory Reset's own note, by which the next start finishes it.
  (folder: AppFolder.support, name: kResetNoteFile, fate: Fate.always),
  // Where the app was, for the seconds in which it starts itself again
  // (`ComeBack`): a page and a profile.
  (folder: AppFolder.support, name: 'come_back.json*', fate: Fate.cleared),

  // There while the import of v2's data runs, or was cut off (`ImportMark`).
  (folder: AppFolder.support, name: 'v2_import_running', fate: Fate.kept),

  // The database, whose tables have fates of their own. Its log and its index
  // lie beside it.
  (folder: AppFolder.support, name: 'skystream.db*', fate: Fate.kept),
  // Another profile's than the first, which nobody has after a reset.
  (folder: AppFolder.support, name: 'skystream-*.db*', fate: Fate.cleared),
  // The settings on Windows and Linux, v3's file and v2's: by name, as above.
  // Beside v3's there may be the new one that a cut has left.
  (
    folder: AppFolder.support,
    name: 'skystream_preferences.json*',
    fate: Fate.kept,
  ),
  (folder: AppFolder.support, name: 'shared_preferences.json', fate: Fate.kept),
  // The secure store's on Windows, and the plain copies on Android: as
  // [secretFates] has it.
  (
    folder: AppFolder.support,
    name: 'flutter_secure_storage.dat*',
    fate: Fate.kept,
  ),
  (folder: AppFolder.support, name: '*.secure', fate: Fate.kept),
  (folder: AppFolder.noBackup, name: 'skystream_plain_copies', fate: Fate.kept),
  // What v2 left, which is read once and never written: as [v2BoxFates] says.
  (folder: AppFolder.support, name: 'library_box.hive*', fate: Fate.cleared),
  (folder: AppFolder.support, name: 'history_box.hive*', fate: Fate.cleared),
  (folder: AppFolder.support, name: 'settings_box.hive*', fate: Fate.cleared),
  (folder: AppFolder.support, name: '*.hive', fate: Fate.kept),
  (folder: AppFolder.support, name: '*.hivec', fate: Fate.kept),
  (folder: AppFolder.support, name: '*.lock', fate: Fate.kept),

  // The log names titles, and so can the message of a crash. What else is known
  // of the last end doesn't.
  (folder: AppFolder.support, name: 'diagnostics/app.log', fate: Fate.cleared),
  (
    folder: AppFolder.support,
    name: 'diagnostics/app.1.log',
    fate: Fate.cleared,
  ),
  (
    folder: AppFolder.support,
    name: 'diagnostics/crashes.jsonl',
    fate: Fate.cleared,
  ),
  (folder: AppFolder.support, name: 'diagnostics', fate: Fate.kept),

  // Extensions, and what they keep.
  (folder: AppFolder.support, name: 'extensions/cache/js', fate: Fate.cache),
  (folder: AppFolder.support, name: 'extensions/plugin', fate: Fate.kept),
  (folder: AppFolder.support, name: 'extensions/cloudstream', fate: Fate.kept),
  (folder: AppFolder.support, name: 'nuvio_plugins', fate: Fate.kept),
  // The site checks that were passed.
  (folder: AppFolder.support, name: 'clearance', fate: Fate.kept),

  // Downloads: what our engine and the package have written down of those that
  // aren't finished, v2's records of the finished ones, and v2's parts until our
  // engine has them. On Android the first and the last lie where no backup gets
  // at them.
  (folder: AppFolder.support, name: 'download_engine', fate: Fate.kept),
  (folder: AppFolder.noBackup, name: 'download_engine', fate: Fate.kept),
  // What Android's side goes by when it brings the engine back (`KeptFile.kt`).
  (folder: AppFolder.noBackup, name: 'downloads_kept.json*', fate: Fate.kept),
  (folder: AppFolder.support, name: 'v2_parts', fate: Fate.kept),
  (folder: AppFolder.noBackup, name: 'v2_parts', fate: Fate.kept),
  (folder: AppFolder.support, name: 'backgroundDownloader*', fate: Fate.kept),

  // TorrServer's program and its databases.
  (folder: AppFolder.support, name: 'TorrServer*', fate: Fate.kept),
  (folder: AppFolder.support, name: 'config.db', fate: Fate.kept),

  // Pictures and their records.
  (folder: AppFolder.temp, name: 'libCachedImageData', fate: Fate.cache),
  (folder: AppFolder.support, name: 'libCachedImageData.*', fate: Fate.cache),
  // Subtitles, and plugins on their way in, where the system's own temporary
  // folder is everybody's. Elsewhere they lie right in that one.
  (folder: AppFolder.cache, name: 'temp', fate: Fate.cache),
  (folder: AppFolder.temp, name: 'subtitles-*', fate: Fate.cache),
  // The report that was shared last, which names titles: ours, and the copy that
  // the plugin keeps on Android.
  (folder: AppFolder.temp, name: 'shared-report', fate: Fate.cache),
  (folder: AppFolder.temp, name: 'share_plus', fate: Fate.cache),
  // A backup or a report on its way to where the person keeps it, if the app has
  // ended over it.
  (folder: AppFolder.temp, name: 'user-file-*', fate: Fate.cache),
  // The torrent file behind a link, while TorrServer takes it.
  (folder: AppFolder.temp, name: 'torrent-link-*', fate: Fate.cache),
  // What TorrServer has loaded on a phone. It sees to that itself.
  (folder: AppFolder.temp, name: 'torrent_tmp', fate: Fate.kept),

  // The file of a newer version, until it is installed.
  (folder: AppFolder.cache, name: 'update', fate: Fate.cache),

  // The pieces of films that v2.9.1 left.
  (folder: AppFolder.cache, name: 'loader', fate: Fate.cache),

  // What Android's player has loaded of a film, and the index of it, which holds
  // every address in full.
  (folder: AppFolder.cache, name: 'sky_player_media', fate: Fate.cache),
  (
    folder: AppFolder.databases,
    name: 'exoplayer_internal.db*',
    fate: Fate.cache,
  ),
];

/// The files the settings are in, with the plain copies of the sign-ins that
/// belong to them: what "Reset settings" deletes when they can't be opened, with
/// the app's support folder in [support]. None on iOS and macOS, where they lie
/// among the system's own.
///
/// Android has the copies in a file of their own, and the note of those that are
/// overtaken in the settings. Left behind, an old one would undo a sign-out. So
/// would the new file on Windows and Linux ([SettingsFileStore]).
List<File> settingsFiles(
  Directory support, {
  required TargetPlatform platform,
}) => switch (platform) {
  TargetPlatform.iOS || TargetPlatform.macOS => const [],
  TargetPlatform.android => [
    File(
      p.join(
        support.path,
        'datastore',
        'FlutterSharedPreferences.preferences_pb',
      ),
    ),
    SecretCopies.androidFile(support),
  ],
  _ => [
    for (final ending in ['', SettingsFileStore.newEnding])
      File(p.join(support.path, 'skystream_preferences.json$ending')),
  ],
};
