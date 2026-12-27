import 'package:flutter/widgets.dart' show BuildContext, IconData, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderListenableSelect;
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_core/sky_core.dart' show ExtensionSystem;
import 'package:skystream/app/desktop/window_state.dart' show StayOnTop;
import 'package:skystream/app/discord/discord_app.dart' show kDiscordAppId;
import 'package:skystream/app/settings/account_providers.dart'
    show secretsUnprotectedProvider, subtitleServiceChecksProvider;
import 'package:skystream/app/settings/subtitle_preview.dart'
    show SubtitlePreview;
import 'package:skystream/app/shell/desktop_platform.dart' show staysOnTopWorks;
import 'package:skystream/app/shell/import_news.dart'
    show askImportAgain, importPartsLeftProvider;
import 'package:skystream/app/storage/app_caches.dart'
    show appCacheBytesProvider, appCachesProvider;
import 'package:skystream/app/storage/app_reset.dart' show appResetProvider;
import 'package:skystream/app/storage/factory_reset.dart'
    show factoryResetProvider;
import 'package:skystream/app/storage/factory_reset_dialog.dart'
    show askFactoryReset;
import 'package:skystream/common/extensions/debrid_settings.dart'
    show debridWaits;
import 'package:skystream/common/extensions/extension_attention.dart'
    show extensionAttentionProvider;
import 'package:skystream/common/remote/remote_icons.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/common/sync/sync.dart' show syncOfferedProvider;
import 'package:skystream/common/tracking/tracker.dart'
    show TitleAccount, Tracker;
import 'package:skystream/features/accounts/accounts.dart' show trackerRow;
import 'package:skystream/features/backup/backup.dart'
    show backupRestoreRow, backupSaveRow, backupUndoRow;
import 'package:skystream/features/developer/developer.dart'
    show
        DevDisplayReadout,
        playAddressRow,
        playFileRow,
        playTorrentRow,
        qoeLogRow;
import 'package:skystream/features/extensions/extensions.dart'
    show
        ExtensionPages,
        HubSystem,
        RepositoryPage,
        StremioPage,
        debridRow,
        hubHead,
        repositoryTitle;
import 'package:skystream/features/party/party.dart' show partyJoinRow;
import 'package:skystream/features/player/player.dart'
    show
        kNetworkBufferChoicesMb,
        languageNameForCode,
        playerAutoplayNextRow,
        playerBackgroundAudioRow,
        playerBufferLengthRow,
        playerDecoderModesRow,
        playerDecoderSwitchRow,
        playerDeinterlaceRow,
        playerLanguages,
        playerNightModeRow,
        playerPassthroughRow,
        playerSeekPicturesRow,
        playerSkipFillerRow,
        playerStatsRow,
        playerToneMappingRow,
        subtitleLanguageRow;
import 'package:skystream/features/profiles/profiles.dart' show ProfilesPage;
import 'package:skystream/features/remote/remote.dart'
    show RemotePage, isSteeredProvider;
import 'package:skystream/features/settings/settings.dart'
    show
        animeSkipRow,
        clearCacheRow,
        defaultHomeScreenRow,
        developerRow,
        discordRow,
        discordStatusRow,
        dnsRow,
        dnsServiceRow,
        downloadConnectionsRow,
        downloadFolderRow,
        factoryResetRow,
        importAgainRow,
        forYouRow,
        fullScreenModeRow,
        githubProxyRow,
        introDbRow,
        languageRow,
        licencesRow,
        logsRow,
        nuvioTmdbKeyRow,
        openSubtitlesRow,
        parallelDownloadsRow,
        playerAudioLanguageRow,
        playerControlsRow,
        playerDefaultPlayerRow,
        playerDoubleTapRow,
        playerLeftGestureRow,
        playerMaximumVolumeRow,
        playerMeteredQualityRow,
        playerNetworkBufferRow,
        playerQualityFilterRow,
        playerResizeModeRow,
        playerRightGestureRow,
        playerSeekDurationRow,
        playerSwipeSeekRow,
        playerUnmeteredQualityRow,
        recordWatchHistoryRow,
        resetDataRow,
        saveReportRow,
        stayOnTopRow,
        subDlRow,
        subSourceRow,
        subtitleBackgroundOpacityRow,
        subtitleBackgroundRow,
        subtitleBoldRow,
        subtitleColourRow,
        subtitleDefaultRow,
        subtitleEncodingRow,
        subtitleFontRow,
        subtitleOutlineRow,
        subtitlePositionRow,
        subtitleResetRow,
        subtitleSizeRow,
        subtitleTextOpacityRow,
        telegramRow,
        tmdbKeyRow,
        updatesRow,
        versionRow;
import 'package:skystream/features/sync/sync.dart'
    show syncGroups, syncKeyInTheOpenProvider;

/// Settings as the app has it (contract 1): the sections, and which rows stand
/// in which group of their pages.
///
/// A row is declared beside the code that reads its setting, in a feature, and
/// exported by the feature's barrel. A line here puts it on its page. Only
/// `lib/app` may know several features, so this is where they meet.
///
/// The tree and its rows are made when this is first read, which is when
/// Settings first opens. Nothing that runs at start-up may read it.
final SettingsTree appSettings = SettingsTree([
  // How the app looks and plays.
  [_general, _player, _subtitles],
  // Accounts, integrations and the network.
  [_profiles, _accounts, _backup, _remote, _integrations, _network],
  // The extension systems.
  [_skystream, _cloudstream, _nuvio, _stremio],
  // The app itself.
  [_app, _about],
]);

final SettingsSection _general = SettingsSection(
  id: 'general',
  title: (l10n) => l10n.general,
  line: (l10n, _) => l10n.settingsGeneralLine,
  icon: NfIcons.settings,
  page: SettingsPageSpec(
    id: 'general',
    title: (l10n) => l10n.general,
    groups: [
      SettingsGroup(
        id: 'default',
        rows: [
          languageRow,
          defaultHomeScreenRow,
          forYouRow,
          recordWatchHistoryRow,
          fullScreenModeRow,
          stayOnTopRow(value: const StayOnTop(), works: staysOnTopWorks),
        ],
      ),
      SettingsGroup(
        id: 'party',
        title: (l10n) => l10n.watchParty,
        rows: [partyJoinRow],
      ),
    ],
  ),
);

/// The sizes and the languages are the player's, which a feature may not ask.
final SettingsSection _player = SettingsSection(
  id: 'player',
  title: (l10n) => l10n.player,
  line: (l10n, _) => l10n.settingsPlayerLine,
  icon: NfIcons.playCircle,
  page: SettingsPageSpec(
    id: 'player',
    title: (l10n) => l10n.player,
    groups: [
      SettingsGroup(id: 'default', rows: [playerDefaultPlayerRow]),
      SettingsGroup(
        id: 'gestures',
        title: (l10n) => l10n.settingsPlayerGestures,
        rows: [
          playerLeftGestureRow,
          playerRightGestureRow,
          playerDoubleTapRow,
          playerSwipeSeekRow,
        ],
      ),
      SettingsGroup(
        id: 'playback',
        title: (l10n) => l10n.settingsPlayerPlayback,
        rows: [
          playerSeekDurationRow,
          playerSeekPicturesRow,
          playerNetworkBufferRow(sizes: kNetworkBufferChoicesMb),
          playerBufferLengthRow,
          playerResizeModeRow,
          playerAudioLanguageRow(
            languages: playerLanguages,
            nameOf: languageNameForCode,
          ),
          playerAutoplayNextRow,
          playerSkipFillerRow,
          // One of the two, or none, by what decodes on this device.
          playerDecoderModesRow,
          playerDecoderSwitchRow,
          playerMaximumVolumeRow,
          playerNightModeRow,
          playerPassthroughRow,
          playerBackgroundAudioRow,
        ],
      ),
      SettingsGroup(
        id: 'quality',
        title: (l10n) => l10n.playerQuality,
        rows: [
          playerUnmeteredQualityRow,
          playerMeteredQualityRow,
          playerQualityFilterRow,
        ],
      ),
      SettingsGroup(
        id: 'controls',
        title: (l10n) => l10n.settingsPlayerControls,
        rows: [playerControlsRow],
      ),
      SettingsGroup(
        id: 'advanced',
        title: (l10n) => l10n.playerAdvanced,
        rows: [playerToneMappingRow, playerDeinterlaceRow],
      ),
    ],
  ),
);

/// The preview stays in sight over the rows, and stands over the slider of the
/// two that have one. It draws with the player's functions, which a feature may
/// not ask.
final SettingsSection _subtitles = SettingsSection(
  id: 'subtitles',
  title: (l10n) => l10n.subtitles,
  line: (l10n, _) => l10n.settingsSubtitlesLine,
  icon: NfIcons.captions,
  page: SettingsPageSpec(
    id: 'subtitles',
    title: (l10n) => l10n.subtitles,
    pinned: _subtitlePreview,
    groups: [
      SettingsGroup(
        id: 'default',
        rows: [subtitleDefaultRow, subtitleLanguageRow],
      ),
      SettingsGroup(
        id: 'appearance',
        title: (l10n) => l10n.settingsSubtitlesAppearance,
        note: (l10n) => l10n.subtitleAppearanceNote,
        rows: [
          subtitleSizeRow(preview: _subtitlePreview),
          subtitleColourRow,
          subtitleBackgroundRow,
          subtitleBackgroundOpacityRow(preview: _subtitlePreview),
          subtitleOutlineRow,
          subtitlePositionRow,
        ],
      ),
      SettingsGroup(
        id: 'text',
        rows: [
          subtitleBoldRow,
          subtitleFontRow,
          subtitleTextOpacityRow,
          subtitleEncodingRow,
        ],
      ),
      SettingsGroup(id: 'reset', rows: [subtitleResetRow]),
    ],
  ),
);

Widget _subtitlePreview(BuildContext context) => const SubtitlePreview();

final SettingsSection _profiles = SettingsSection(
  id: 'profiles',
  title: (l10n) => l10n.profiles,
  line: (l10n, _) => l10n.profilesLine,
  icon: NfIcons.face,
  page: SettingsPageSpec.body(
    id: 'profiles',
    title: (l10n) => l10n.profiles,
    body: (_) => const ProfilesPage(group: 'settings-profiles'),
  ),
);

/// Whether a service takes a key is asked by the player's own search, which a
/// feature may not ask.
final SettingsSection _accounts = SettingsSection(
  id: 'accounts',
  title: (l10n) => l10n.accounts,
  // As the extension systems say it: a debrid code that its service refuses
  // waits for the person.
  line: (l10n, scope) => scope.watch(debridWaits)
      ? l10n.extHubAttention(1)
      : l10n.accountSectionLine,
  attention: (scope) => scope.watch(debridWaits) ? 1 : 0,
  searchText: (l10n) => l10n.accountSectionLine,
  icon: NfIcons.person,
  page: SettingsPageSpec(
    id: 'accounts',
    title: (l10n) => l10n.accounts,
    // On a phone and on a TV no other app can read the file.
    notice: (l10n, scope) =>
        onDesktop(scope) && scope.watch(secretsUnprotectedProvider)
        ? l10n.accountUnprotected
        : null,
    groups: [
      SettingsGroup(
        id: 'subtitle-services',
        title: (l10n) => l10n.accountSubtitleServices,
        rows: [
          openSubtitlesRow(checks: subtitleServiceChecksProvider),
          subDlRow(checks: subtitleServiceChecksProvider),
          subSourceRow(checks: subtitleServiceChecksProvider),
        ],
      ),
      SettingsGroup(
        id: 'tracking',
        title: (l10n) => l10n.accountTracking,
        rows: [
          for (final tracker in Tracker.values) trackerRow(tracker),
          trackerRow(TitleAccount.tmdb),
        ],
      ),
      SettingsGroup(
        id: 'debrid',
        title: (l10n) => l10n.debrid,
        rows: [debridRow],
      ),
      SettingsGroup(
        id: 'discord',
        rows: [discordStatusRow(available: kDiscordAppId != '')],
      ),
    ],
  ),
);

/// The phone as the remote of a TV or a computer. The page is another one on
/// the two sides, and so is the line.
final SettingsSection _remote = SettingsSection(
  id: 'remote',
  title: (l10n) => l10n.phoneRemote,
  line: (l10n, scope) => scope.watch(isSteeredProvider)
      ? l10n.phoneRemoteLineHere
      : l10n.phoneRemoteLinePhone,
  icon: RemoteIcons.phone,
  page: SettingsPageSpec.body(
    id: 'remote',
    title: (l10n) => l10n.phoneRemote,
    body: (_) => const RemotePage(group: 'settings-remote'),
  ),
);

/// AnimeSkip's id for this app, which a build may lack.
const String _animeSkipId = String.fromEnvironment('ANIMESKIP_CLIENT_ID');

/// The sync's groups come first. A build without a server shows none of them, and
/// says nothing of a sync.
final SettingsSection _backup = SettingsSection(
  id: 'backup',
  title: (l10n) => l10n.backupAndSync,
  line: (l10n, scope) => scope.watch(syncOfferedProvider)
      ? l10n.backupAndSyncLineBoth
      : l10n.backupAndSyncLine,
  icon: NfIcons.sync,
  page: SettingsPageSpec(
    id: 'backup',
    title: (l10n) => l10n.backupAndSync,
    notice: (l10n, scope) =>
        scope.watch(syncOfferedProvider) &&
            scope.watch(syncKeyInTheOpenProvider)
        ? l10n.syncKeyUnprotected
        : null,
    groups: [
      ...syncGroups,
      SettingsGroup(
        id: 'backup',
        title: (l10n) => l10n.backup,
        rows: [backupSaveRow, backupRestoreRow, backupUndoRow],
      ),
    ],
  ),
);

final SettingsSection _integrations = SettingsSection(
  id: 'integrations',
  title: (l10n) => l10n.settingsIntegrations,
  line: (l10n, _) => l10n.settingsIntegrationsLine,
  icon: NfIcons.nodes,
  page: SettingsPageSpec(
    id: 'integrations',
    title: (l10n) => l10n.settingsIntegrations,
    groups: [
      SettingsGroup(
        id: 'metadata',
        title: (l10n) => l10n.settingsMetadata,
        rows: [tmdbKeyRow, nuvioTmdbKeyRow],
      ),
      SettingsGroup(
        id: 'skipping',
        title: (l10n) => l10n.settingsSkipping,
        rows: [
          animeSkipRow(available: _animeSkipId != ''),
          introDbRow,
        ],
      ),
    ],
  ),
);

final SettingsSection _network = SettingsSection(
  id: 'network',
  title: (l10n) => l10n.network,
  line: (l10n, _) => l10n.settingsNetworkLine,
  icon: NfIcons.globe,
  page: SettingsPageSpec(
    id: 'network',
    title: (l10n) => l10n.network,
    groups: [
      SettingsGroup(
        id: 'default',
        rows: [dnsRow, dnsServiceRow, githubProxyRow],
      ),
      SettingsGroup(
        id: 'downloads',
        title: (l10n) => l10n.downloads,
        rows: [downloadFolderRow, parallelDownloadsRow, downloadConnectionsRow],
      ),
    ],
  ),
);

final SettingsSection _skystream = _system(
  ExtensionSystem.skystream,
  title: (l10n) => l10n.settingsSkystream,
  line: (l10n) => l10n.settingsSkystreamLine,
  icon: NfIcons.puzzle,
  hub: HubSystem.skystream,
);

final SettingsSection _cloudstream = _system(
  ExtensionSystem.cloudstream,
  title: (l10n) => l10n.cloudStreamExtensions,
  // What is inside is the same as in SkyStream's.
  line: (l10n) => l10n.settingsSkystreamLine,
  // People look for its files by their ending, ".cs3", too.
  searchText: (l10n) => [
    l10n.settingsSkystreamLine,
    l10n.cloudStreamExtensionsSubtitle,
  ].join(' '),
  icon: NfIcons.cloud,
  switched: HubSystem.cloudstream.switched,
  hub: HubSystem.cloudstream,
  isBeta: true,
);

final SettingsSection _nuvio = _system(
  ExtensionSystem.nuvio,
  title: (l10n) => l10n.nuvioPlugins,
  line: (l10n) => l10n.settingsNuvioLine,
  icon: NfIcons.nodes,
  switched: HubSystem.nuvio.switched,
  hub: HubSystem.nuvio,
);

final SettingsSection _stremio = _system(
  ExtensionSystem.stremio,
  title: (l10n) => l10n.stremioAddons,
  line: (l10n) => l10n.settingsStremioLine,
  icon: NfIcons.addons,
);

/// The section of an extension [system], which goes by the system's name and
/// whose page draws itself: its [hub], or, without one, Stremio's own (plans 6C,
/// 6D and 6G). In the list it says how much of it waits for the person, else what
/// is inside, or that the system is off when it is [switched] off: SkyStream and
/// Stremio have no switch. One that [isBeta] says that too. A search finds it by
/// its [line], or by [searchText] in its place.
SettingsSection _system(
  ExtensionSystem system, {
  required SettingsText title,
  required SettingsText line,
  required IconData icon,
  SettingsText? searchText,
  SettingValue<bool>? switched,
  HubSystem? hub,
  bool isBeta = false,
}) => SettingsSection(
  id: system.name,
  title: title,
  line: (l10n, scope) => [
    if (_waitingIn(system, scope) case final count when count > 0)
      l10n.extHubAttention(count)
    else if (switched != null && !scope.watch(switched.current))
      l10n.off
    else
      line(l10n),
    if (isBeta) l10n.extBadgeBeta,
  ].join(' · '),
  attention: (scope) => _waitingIn(system, scope),
  searchText: searchText ?? line,
  icon: icon,
  page: hub != null
      ? _hub(hub, title: title)
      : SettingsPageSpec.body(
          id: system.name,
          title: title,
          wide: true,
          head: StremioPage.head,
          body: (_) => const StremioPage(),
        ),
);

/// The hub of [hub]'s system and, under it, a page for each of its repositories,
/// whose place holds the repository's token (plan 6C-8), and one for all that is
/// installed.
SettingsPageSpec _hub(HubSystem hub, {required SettingsText title}) =>
    SettingsPageSpec.body(
      id: hub.system.name,
      title: title,
      body: (_) => ExtensionPages(hub: hub),
      head: (context, ref) => hubHead(context, ref, hub),
      wide: true,
      beside: ExtensionPages.standBeside,
      hasPage: RepositoryPage.isPage,
      pageTitle: (l10n, scope, token) =>
          repositoryTitle(l10n, scope.watch, hub: hub, token: token),
    );

/// How much of [system] waits for the person, by the count its hub shows.
int _waitingIn(ExtensionSystem system, SettingsScope scope) => scope.watch(
  extensionAttentionProvider.select((waits) => waits[system] ?? 0),
);

final SettingsSection _app = SettingsSection(
  id: 'app',
  title: (l10n) => l10n.settingsApp,
  line: (l10n, _) => l10n.settingsAppLine,
  icon: NfIcons.storage,
  page: SettingsPageSpec(
    id: 'app',
    title: (l10n) => l10n.settingsApp,
    groups: [
      SettingsGroup(
        id: 'import',
        rows: [
          importAgainRow(left: importPartsLeftProvider, ask: askImportAgain),
        ],
      ),
      SettingsGroup(
        id: 'storage',
        title: (l10n) => l10n.settingsStorage,
        rows: [
          clearCacheRow(caches: appCachesProvider, size: appCacheBytesProvider),
          resetDataRow(
            clear: (ref, locale) =>
                ref.read(appResetProvider).clearData(locale),
          ),
          factoryResetRow(
            ask: (context, ref) =>
                askFactoryReset(context, ref.read(factoryResetProvider)),
          ),
        ],
      ),
      SettingsGroup(
        id: 'developer',
        title: (l10n) => l10n.developer,
        rows: [_developerOptions, playerStatsRow],
      ),
    ],
  ),
);

/// What a tester needs, and a person who is asked for a report (plan 6F, R6).
final PageRow _developerOptions = PageRow(
  id: 'app.developer',
  icon: NfIcons.code,
  title: (l10n) => l10n.developerOptions,
  line: (l10n, _) => l10n.developerOptionsSubtitle,
  page: SettingsPageSpec(
    id: 'developer',
    title: (l10n) => l10n.developerOptions,
    pinned: (_) => const DevDisplayReadout(),
    groups: [
      SettingsGroup(
        id: 'tools',
        title: (l10n) => l10n.debugTools,
        rows: [playFileRow, playAddressRow, playTorrentRow],
      ),
      SettingsGroup(
        id: 'diagnostics',
        title: (l10n) => l10n.diagnostics,
        rows: [logsRow, saveReportRow, qoeLogRow],
      ),
    ],
  ),
);

final SettingsSection _about = SettingsSection(
  id: 'about',
  title: (l10n) => l10n.about,
  line: (l10n, _) => l10n.settingsAboutLine,
  icon: NfIcons.info,
  page: SettingsPageSpec(
    id: 'about',
    title: (l10n) => l10n.about,
    groups: [
      SettingsGroup(
        id: 'default',
        rows: [
          developerRow,
          discordRow,
          telegramRow,
          licencesRow,
          updatesRow,
          versionRow,
        ],
      ),
    ],
  ),
);
