/// What the rest of the app may import from the player: its screen, which the
/// route table opens, the film's window and the app's own when either fills the
/// screen, the torrents that another player can be handed, the log of how films
/// play, what the subtitle services answer, and the rows that Settings shows of
/// it with what they are made from.
library;

export 'application/film_window.dart'
    show FilmWindow, FilmWindowKeeper, filmWindowProvider;
export 'application/player_small_window.dart' show playerSmallWindowProvider;
export 'data/player_platform_service.dart'
    show PlayerPlatformService, fullScreenModeActive;
export 'data/subtitle_service_checks.dart' show PlayerSubtitleServiceChecks;
export 'data/torrent_service_provider.dart' show torrentServiceProvider;
export 'domain/network_buffer.dart' show kNetworkBufferChoicesMb;
export 'domain/qoe_log.dart' show QoeLog;
export 'domain/stream_resolver.dart' show isTorrentSource, playableUrlFor;
export 'domain/subtitle_style.dart'
    show
        sideCarLookFrom,
        subtitleFontSize,
        subtitleFrameHeight,
        subtitleOutlineWidth,
        subtitleWeight;
export 'domain/torrent_files.dart' show TorrentFile, fileToPlay;
export 'domain/track_language.dart'
    show languageNameForCode, languageNameOf, playerLanguages;
export 'presentation/screen/player_screen.dart' show PlayerScreen;
export 'settings/player_rows.dart'
    show
        playerAutoplayNextRow,
        playerBackgroundAudioRow,
        playerBufferLengthRow,
        playerDecoderModesRow,
        playerDecoderSwitchRow,
        playerDeinterlaceRow,
        playerNightModeRow,
        playerPassthroughRow,
        playerSeekPicturesRow,
        playerSkipFillerRow,
        playerStatsRow,
        playerToneMappingRow,
        subtitleLanguageRow;
