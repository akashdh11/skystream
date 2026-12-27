/// What the rest of the app may import from the Settings feature: the player's
/// settings, its screens, which the route table hands the tree, what the app
/// leaves for them when it opens a page from elsewhere, the rows the feature
/// owns, which `lib/app/settings/app_settings.dart` puts in their sections, and
/// the view that draws one of them on a page of another feature (the player's
/// subtitle style).
library;

export 'presentation/player_settings_provider.dart'
    show
        PlayerGesture,
        PlayerSettings,
        QualityPreference,
        SubtitleDefault,
        SubtitleFont,
        SubtitleOutline,
        playerSettingsProvider;
export 'presentation/setting_saver.dart' show settingSaver;
export 'presentation/settings_list.dart'
    show settingsGroupOf, settingsListGroup;
export 'presentation/settings_note.dart' show SettingsNote;
export 'presentation/settings_over_page.dart' show SettingsOverPage;
export 'presentation/settings_place_page.dart' show SettingsPlacePage;
export 'presentation/settings_row_view.dart' show SettingsRowView;
export 'presentation/settings_scope_of.dart' show settingsScopeOf;
export 'presentation/settings_screen.dart' show SettingsScreen;
export 'rows/about_rows.dart'
    show
        developerRow,
        discordRow,
        licencesRow,
        telegramRow,
        updatesRow,
        versionRow;
export 'rows/app_rows.dart'
    show clearCacheRow, factoryResetRow, importAgainRow, resetDataRow;
export 'rows/diagnostic_rows.dart' show logsRow, saveReportRow;
export 'rows/discord_row.dart' show discordStatusRow;
export 'rows/download_rows.dart'
    show downloadConnectionsRow, downloadFolderRow, parallelDownloadsRow;
export 'rows/general_rows.dart'
    show
        defaultHomeScreenRow,
        forYouRow,
        fullScreenModeRow,
        languageRow,
        recordWatchHistoryRow,
        stayOnTopRow;
export 'presentation/tmdb_key_form.dart' show showTmdbKeyForm;
export 'rows/integration_rows.dart'
    show animeSkipRow, introDbRow, nuvioTmdbKeyRow, tmdbKeyRow;
export 'rows/network_rows.dart' show dnsRow, dnsServiceRow, githubProxyRow;
export 'rows/player_rows.dart'
    show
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
        playerUnmeteredQualityRow;
export 'rows/subtitle_service_rows.dart'
    show openSubtitlesRow, subDlRow, subSourceRow;
export 'rows/subtitle_rows.dart'
    show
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
        subtitleSettingsShown,
        subtitleSizeRow,
        subtitleTextOpacityRow;
