// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'English';

  @override
  String get home => 'Home';

  @override
  String get search => 'Search';

  @override
  String get explore => 'Explore';

  @override
  String get exploreAnime => 'Explore anime';

  @override
  String get library => 'Library';

  @override
  String get settings => 'Settings';

  @override
  String get extensions => 'Extensions';

  @override
  String get retry => 'Retry';

  @override
  String get factoryReset => 'Full reset';

  @override
  String get startupError => 'Startup error';

  @override
  String get general => 'General';

  @override
  String get recordWatchHistory => 'Record watch history';

  @override
  String get fullScreenMode => 'Full screen mode';

  @override
  String get defaultHomeScreen => 'Default home screen';

  @override
  String get player => 'Player';

  @override
  String get defaultPlayer => 'Default player';

  @override
  String get leftGesture => 'Left gesture';

  @override
  String get rightGesture => 'Right gesture';

  @override
  String get doubleTapToSeek => 'Double tap to seek';

  @override
  String get swipeToSeek => 'Swipe to seek';

  @override
  String get seekDuration => 'Seek duration';

  @override
  String get defaultResizeMode => 'Default resize mode';

  @override
  String get hardwareDecoding => 'Hardware decoding';

  @override
  String get network => 'Network';

  @override
  String get dnsOverHttps => 'DNS over HTTPS';

  @override
  String get dohProvider => 'DoH provider';

  @override
  String get githubProxy => 'GitHub proxy';

  @override
  String get githubProxySubtitle =>
      'Route extension downloads through jsDelivr to bypass ISP blocks.';

  @override
  String get manageExtensions => 'Manage extensions';

  @override
  String get resetDataKeepExtensions => 'Reset data (keep extensions)';

  @override
  String get developer => 'Developer';

  @override
  String get developerOptions => 'Developer options';

  @override
  String get about => 'About';

  @override
  String get version => 'Version';

  @override
  String get openSourceLicences => 'Open-source licences';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream is free software under the GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 SkyStream contributors.\nSkyStream is free software: you can redistribute it and modify it under the terms of the GNU General Public License, version 3. It comes with ABSOLUTELY NO WARRANTY. Its source code is at github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Enabled';

  @override
  String get disabled => 'Disabled';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Join our server';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Join our channel';

  @override
  String developedBy(String name) {
    return 'Developed by $name';
  }

  @override
  String get system => 'System';

  @override
  String get dark => 'Dark';

  @override
  String get light => 'Light';

  @override
  String get later => 'Later';

  @override
  String get updateNow => 'Update now';

  @override
  String get save => 'Save';

  @override
  String get cancel => 'Cancel';

  @override
  String get close => 'Close';

  @override
  String get delete => 'Delete';

  @override
  String get viewDetails => 'View details';

  @override
  String get clearAll => 'Clear all';

  @override
  String get all => 'All';

  @override
  String get none => 'None';

  @override
  String get confirmDownload => 'Confirm download';

  @override
  String get downloadNow => 'Download now';

  @override
  String get downloadUnavailable => 'Download unavailable';

  @override
  String get selectAnotherSource => 'Select another source';

  @override
  String get watchHistoryCleared => 'Watch history cleared';

  @override
  String get downloadingUpdate => 'Downloading update…';

  @override
  String updateAvailableTag(String tag) {
    return 'Update available: $tag';
  }

  @override
  String get selectProviderToStart => 'Select a provider to start watching';

  @override
  String get continueWatching => 'Continue watching';

  @override
  String get noInternetConnection => 'No internet connection';

  @override
  String get goToDownloads => 'Go to Downloads';

  @override
  String get selectProvider => 'Select provider';

  @override
  String get searchHint => 'Search movies, series…';

  @override
  String get recentSearches => 'Recent searches';

  @override
  String removeFromSearchHistory(String query) {
    return 'Remove $query from search history';
  }

  @override
  String get noResultsFound => 'No results found.';

  @override
  String get popularMovies => 'Popular movies';

  @override
  String get popularTVShows => 'Popular TV shows';

  @override
  String get newMovies => 'New movies';

  @override
  String get newTVShows => 'New TV shows';

  @override
  String get featuredMovies => 'Featured movies';

  @override
  String get featuredTVShows => 'Featured TV shows';

  @override
  String get downloads => 'Downloads';

  @override
  String get bookmarks => 'Bookmarks';

  @override
  String get noDownloadsYet => 'No downloads yet';

  @override
  String get deleteAll => 'Delete all';

  @override
  String get completed => 'Completed';

  @override
  String get statusFinished => 'Finished';

  @override
  String get statusFailed => 'Failed';

  @override
  String get statusCanceled => 'Canceled';

  @override
  String get statusPaused => 'Paused';

  @override
  String get language => 'Language';

  @override
  String get english => 'English';

  @override
  String get hindi => 'Hindi (हिंदी)';

  @override
  String get kannada => 'Kannada (ಕನ್ನಡ)';

  @override
  String get unknown => 'Unknown';

  @override
  String get on => 'On';

  @override
  String get off => 'Off';

  @override
  String get resetDataSubtitle =>
      'Clear settings, bookmarks, and history, keep extensions';

  @override
  String get factoryResetSubtitle =>
      'Delete all data, settings, and extensions';

  @override
  String get developerOptionsSubtitle => 'Debug tools & local play';

  @override
  String get loading => 'Loading…';

  @override
  String get sec => 'sec';

  @override
  String get min => 'min';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Rewind $count seconds',
      one: 'Rewind $count second',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Forward $count seconds',
      one: 'Forward $count second',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Built-in player';

  @override
  String get customNotSet => 'Custom (not set)';

  @override
  String get left => 'Left';

  @override
  String get right => 'Right';

  @override
  String size(int size) {
    return 'Size: $size';
  }

  @override
  String get background => 'Background';

  @override
  String get customDohUrlLabel => 'Custom DoH URL';

  @override
  String get enterCustomDohUrl => 'Enter your own DoH URL';

  @override
  String get resetDataDialogTitle => 'Reset data?';

  @override
  String get resetDataDialogContent =>
      'This will clear settings, bookmarks, and history. Your installed extensions will not be deleted.';

  @override
  String get factoryResetDialogTitle => 'Full reset?';

  @override
  String get factoryResetDialogContent =>
      'This will delete everything: bookmarks, history, settings, and all extensions. This cannot be undone.';

  @override
  String get synopsis => 'Synopsis';

  @override
  String get noDescription => 'No description available.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'This video is already downloaded. What would you like to do?';

  @override
  String get playNow => 'Play now';

  @override
  String get upNext => 'Up next';

  @override
  String get no => 'No';

  @override
  String get downloadPaused => 'Download paused';

  @override
  String get downloading => 'Downloading';

  @override
  String get speed => 'Speed';

  @override
  String get remaining => 'Remaining';

  @override
  String get resume => 'Resume';

  @override
  String get pause => 'Pause';

  @override
  String get subtitles => 'Subtitles';

  @override
  String get options => 'Options';

  @override
  String get noSubtitlesFound => 'No subtitle tracks found';

  @override
  String get playbackSpeed => 'Playback speed';

  @override
  String get resetDelay => 'Reset delay';

  @override
  String get resetToDefault => 'Reset to default';

  @override
  String get fontSize => 'Font size';

  @override
  String get textColor => 'Text color';

  @override
  String get backgroundColor => 'Background color';

  @override
  String get searchSubtitleNameHint => 'Search subtitle name…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Remove $repoName?';
  }

  @override
  String get addRepository => 'Add repository';

  @override
  String get installed => 'Installed';

  @override
  String get repositories => 'Repositories';

  @override
  String get install => 'Install';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Install $pluginName from this repository?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'The copy you have came from $source. This installs version $version from $repoName in its place, and from then on its updates come from $repoName only.';
  }

  @override
  String get error => 'Error';

  @override
  String get ok => 'OK';

  @override
  String get movies => 'Movies';

  @override
  String get series => 'Series';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'Live TV';

  @override
  String get debug => 'DEBUG';

  @override
  String get startOver => 'Start over';

  @override
  String get goBack => 'Go back';

  @override
  String get restartApp => 'Restart app';

  @override
  String get resolving => 'Resolving…';

  @override
  String get downloaded => 'Downloaded';

  @override
  String get download => 'Download';

  @override
  String get streamUrl => 'Stream URL';

  @override
  String get play => 'Play';

  @override
  String pausedAt(String time) {
    return 'Paused at $time';
  }

  @override
  String get confirmClearHistory =>
      'Are you sure you want to remove all items from your watch history?';

  @override
  String seasonWithNumber(Object number) {
    return 'Season $number';
  }

  @override
  String get starting => 'Starting…';

  @override
  String percentWatched(int percent) {
    return '$percent% watched';
  }

  @override
  String get sub => 'Sub';

  @override
  String get dub => 'Dub';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label S$season E$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label E$episode';
  }

  @override
  String get debugTools => 'Debug tools';

  @override
  String get playLocalVideo => 'Play local video file';

  @override
  String get playLocalVideoSubtitle => 'Play any video from device';

  @override
  String get streamUrlSubtitle => 'Play from network URL';

  @override
  String get streamTorrent => 'Stream torrent';

  @override
  String get streamTorrentSubtitle => 'Select a local torrent file to play';

  @override
  String get enterVideoUrlHint => 'Enter video URL (http, magnet, etc.)';

  @override
  String get networkStream => 'Network stream';

  @override
  String removedFromHistory(String title) {
    return 'Removed $title from history';
  }

  @override
  String get custom => 'Custom';

  @override
  String get removeFromHistory => 'Remove from history';

  @override
  String get live => 'LIVE';

  @override
  String get volume => 'Volume';

  @override
  String get decrease => 'Decrease';

  @override
  String get increase => 'Increase';

  @override
  String get brightness => 'Brightness';

  @override
  String get fit => 'Fit';

  @override
  String get zoom => 'Zoom';

  @override
  String get stretch => 'Stretch';

  @override
  String get cloudflare => 'Cloudflare';

  @override
  String get google => 'Google';

  @override
  String get adguard => 'AdGuard';

  @override
  String get dnsWatch => 'DNS.Watch';

  @override
  String get quad9 => 'Quad9';

  @override
  String get dnsSb => 'DNS.SB';

  @override
  String get canadianShield => 'Canadian Shield';

  @override
  String get tmdb => 'TMDB';

  @override
  String selectSourceForPlayer(String playerName) {
    return 'Select source for $playerName';
  }

  @override
  String get goToExtensions => 'Go to Extensions';

  @override
  String get availableSources => 'Available sources';

  @override
  String get seasons => 'Seasons';

  @override
  String get episodes => 'Episodes';

  @override
  String get selectSourceToPlay =>
      'Pick a source in \'Available sources\' to play.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString Episodes',
      one: '$countString Episode',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'No episodes found';

  @override
  String get local => 'Local';

  @override
  String get remote => 'Remote';

  @override
  String get torrent => 'Torrent';

  @override
  String get unlock => 'Unlock';

  @override
  String get lock => 'Lock';

  @override
  String get sources => 'Sources';

  @override
  String get tracks => 'Tracks';

  @override
  String get content => 'Content';

  @override
  String get stats => 'Stats';

  @override
  String get resize => 'Resize';

  @override
  String get next => 'Next';

  @override
  String get previous => 'Previous';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Rotate';

  @override
  String get windowed => 'Windowed';

  @override
  String get fullscreen => 'Fullscreen';

  @override
  String get movieDetails => 'Movie details';

  @override
  String get showDetails => 'Show details';

  @override
  String get tagline => 'Tagline';

  @override
  String get status => 'Status';

  @override
  String get releaseDate => 'Release date';

  @override
  String get firstAirDate => 'First air date';

  @override
  String get originalLanguage => 'Original language';

  @override
  String get originCountry => 'Origin country';

  @override
  String get budgetLabel => 'Budget';

  @override
  String get revenueLabel => 'Revenue';

  @override
  String get paused => 'Paused';

  @override
  String get watched => 'Watched';

  @override
  String get watching => 'Watching';

  @override
  String get lastWatched => 'Last watched';

  @override
  String get movie => 'Movie';

  @override
  String get director => 'Director';

  @override
  String get creator => 'Creator';

  @override
  String get showMore => 'Read more';

  @override
  String get showLess => 'Show less';

  @override
  String get viewAll => 'View all';

  @override
  String get serverError => 'Server error. Please try again later.';

  @override
  String get generalError => 'Something went wrong. Please try again.';

  @override
  String get skip => 'Skip';

  @override
  String get skipIntro => 'Skip intro';

  @override
  String get skipOutro => 'Skip outro';

  @override
  String get skipRecap => 'Skip recap';

  @override
  String get goLive => 'Go live';

  @override
  String get dismiss => 'Dismiss';

  @override
  String get trying => 'Trying';

  @override
  String get failed => 'Failed';

  @override
  String get selected => 'Selected';

  @override
  String get playing => 'Playing';

  @override
  String get pending => 'Pending';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference => 'Wi-Fi & wired quality preference';

  @override
  String get mobileQualityPreference => 'Mobile quality preference';

  @override
  String get anyNoPreference => 'Any (no preference)';

  @override
  String get accounts => 'Accounts';

  @override
  String get connectionFailed => 'Connection failed';

  @override
  String get username => 'Username';

  @override
  String get password => 'Password';

  @override
  String get apiKey => 'API key';

  @override
  String get email => 'Email';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Enter your account credentials for higher limits and ad-free subtitles.';

  @override
  String get subDlAuthSubtitle =>
      'Enter your SubDL API key directly, or fetch it using your account credentials below.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource works out-of-the-box, but you can add a personal official API key to override the default for better reliability.';

  @override
  String get qualityNotGuaranteed =>
      'Quality is not guaranteed. Sources are sorted by this preference, and a source that offers several qualities plays at it, or the nearest below. Playback depends on what the provider actually offers.';

  @override
  String get keepSourcesOriginalOrder => 'Keep sources in original order';

  @override
  String get openLink => 'Open link';

  @override
  String get diagnostics => 'Diagnostics';

  @override
  String get viewLogs => 'View logs';

  @override
  String get viewLogsSubtitle => 'View application activity & errors';

  @override
  String get clearCache => 'Clear image and video cache';

  @override
  String get clearCacheSubtitle =>
      'Frees up storage used by cached images and videos';

  @override
  String get clearCacheDialogTitle => 'Clear cache?';

  @override
  String get clearCacheDialogContent =>
      'This deletes cached images and video files. Your downloads, settings, history and extensions stay.';

  @override
  String get clearCacheNow => 'Clear cache';

  @override
  String get cacheCleared => 'Cache cleared';

  @override
  String get calculating => 'Calculating…';

  @override
  String get playerControls => 'Player controls';

  @override
  String get playerControlsSubtitle => 'Show or hide player control buttons';

  @override
  String get showPip => 'Picture-in-Picture button';

  @override
  String get showResize => 'Resize button';

  @override
  String get showRotate => 'Rotate button';

  @override
  String get showPlaybackSpeed => 'Playback speed button';

  @override
  String get showVolume => 'Volume button';

  @override
  String get showEpisodeNavigation => 'Previous / next episode buttons';

  @override
  String get playerNothingToPlay => 'Nothing to play.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Could not load sources: $error';
  }

  @override
  String get playerResolutionCancelled => 'Cancelled.';

  @override
  String get playerNoStreamsFound => 'No sources found.';

  @override
  String get playerDrmWidevine =>
      'This source uses Widevine DRM, which needs a licence module this player does not have.';

  @override
  String get playerDrmPlayReady =>
      'This source uses PlayReady DRM, which needs a licence module this player does not have.';

  @override
  String get playerDrmLicenceServer =>
      'This source needs a decryption key from a licence server, and the server did not provide a usable one.';

  @override
  String get playerDrmUnknown =>
      'This source is encrypted and no usable decryption key was provided.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Playback failed: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'None of the $count sources would play.',
      one: 'The only source would not play.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'None of the $count sources would play – $reason',
      one: 'The only source would not play – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Preparing torrent…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total peers · $speed · $loaded loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared => 'torrent could not be prepared';

  @override
  String get playerReasonNoPlayableAddress => 'source has no playable address';

  @override
  String get playerReasonLiveFeedDropped => 'live feed dropped repeatedly';

  @override
  String get playerReasonStreamEndedEarly => 'the video ended too early';

  @override
  String get playerReasonPlaybackError => 'playback error';

  @override
  String get playerReasonSourceStoppedResponding =>
      'the source stopped responding';

  @override
  String get playerReasonSourceNeverStarted => 'the source never started';

  @override
  String get playerReasonNetworkDropped => 'the network dropped';

  @override
  String get playerSourceReachable => 'Reachable';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'the video ended before it played';

  @override
  String playerFinished(String title) {
    return 'You\'ve finished $title';
  }

  @override
  String get playerReconnecting => 'Reconnecting…';

  @override
  String get playerWaitingForNetwork => 'Waiting for network…';

  @override
  String get torrentStats => 'Torrent stats';

  @override
  String get original => 'Original';

  @override
  String playerTrackNumber(int id) {
    return 'Track $id';
  }

  @override
  String get subtitleDelay => 'Subtitle delay';

  @override
  String get playerSourceRestoredPrevious =>
      'That source would not play. Restored the previous one.';

  @override
  String get playerTorrentFileNotReady => 'That file is not ready to play yet.';

  @override
  String get torrentFiles => 'Torrent files';

  @override
  String get audio => 'Audio';

  @override
  String get noAudioTracksReported => 'No audio tracks reported';

  @override
  String get loadSubtitleFile => 'Load subtitle file';

  @override
  String get searchSubtitlesOnline => 'Search online';

  @override
  String get subtitleLanguage => 'Subtitle language';

  @override
  String subtitleSearchFailed(String error) {
    return 'Search failed: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Search for a title to find subtitles for it.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'No subtitles found. Try another title or language, or check the connection.';

  @override
  String get seedsPeers => 'Seeds / peers';

  @override
  String get subtitleAppearanceNote =>
      'Changes show at once. While a video plays, Subtitle style in the player\'s Subtitles tab changes them too.';

  @override
  String get textSize => 'Text size';

  @override
  String get subtitleTextColour => 'Text colour';

  @override
  String get resetSubtitleAppearance => 'Reset subtitle appearance';

  @override
  String get resetSubtitleAppearanceSubtitle => 'Back to white text at size 22';

  @override
  String get subtitlePreviewSample => 'The quick brown fox';

  @override
  String get colorWhite => 'White';

  @override
  String get colorYellow => 'Yellow';

  @override
  String get colorCyan => 'Cyan';

  @override
  String get colorGreen => 'Green';

  @override
  String get colorMagenta => 'Magenta';

  @override
  String get colorRed => 'Red';

  @override
  String get colorBlack => 'Black';

  @override
  String get colorDarkGrey => 'Dark grey';

  @override
  String get subtitleStyle => 'Subtitle style';

  @override
  String get subtitleBackgroundOpacity => 'Background opacity';

  @override
  String get subtitleOutline => 'Outline';

  @override
  String get subtitleOutlineNone => 'None';

  @override
  String get subtitleOutlineThin => 'Thin';

  @override
  String get subtitleOutlineNormal => 'Normal';

  @override
  String get subtitleOutlineThick => 'Thick';

  @override
  String get subtitlePosition => 'Position';

  @override
  String get subtitlePositionBottom => 'Bottom';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Bold';

  @override
  String get subtitleFont => 'Font';

  @override
  String get subtitleFontDefault => 'Default';

  @override
  String get subtitleFontSerif => 'Serif';

  @override
  String get subtitleFontMonospace => 'Monospace';

  @override
  String get subtitleTextOpacity => 'Text opacity';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Encoding';

  @override
  String get subtitleEncodingAuto => 'Auto';

  @override
  String get subtitleEncodingCentralEuropean => 'Central European';

  @override
  String get subtitleEncodingCyrillic => 'Cyrillic';

  @override
  String get subtitleEncodingWestern => 'Western';

  @override
  String get subtitleEncodingGreek => 'Greek';

  @override
  String get subtitleEncodingTurkish => 'Turkish';

  @override
  String get subtitleEncodingHebrew => 'Hebrew';

  @override
  String get subtitleEncodingArabic => 'Arabic';

  @override
  String get subtitleEncodingBaltic => 'Baltic';

  @override
  String get subtitleEncodingVietnamese => 'Vietnamese';

  @override
  String get stepperDecrease => 'Decrease';

  @override
  String get stepperIncrease => 'Increase';

  @override
  String get playerNowPlaying => 'Now playing';

  @override
  String get playerQualityFilterDropped =>
      'Nothing matched your quality preference, so every source is listed.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seeders',
      one: '$count seeder',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Files';

  @override
  String playerSeasonEpisode(int season, int episode) {
    return 'S$season E$episode';
  }

  @override
  String playerEpisodeNumber(int episode) {
    return 'E$episode';
  }

  @override
  String playerRuntimeMinutes(int count) {
    return '$count min';
  }

  @override
  String get audioDelay => 'Audio delay';

  @override
  String get subtitleSearchTitleFallback =>
      'Nothing matched this title\'s ID. Showing title matches instead.';

  @override
  String get subtitleSearchSeasonFallback =>
      'No subtitles for this episode. These are for the whole season, so check the episode number in the file name.';

  @override
  String get sourcesSearching => 'Searching scrapers…';

  @override
  String get sourcesEmptyFiltered => 'No sources match the current filters.';

  @override
  String get sourcesEmptyAllFailed =>
      'Every scraper failed. Check your connection or update your scrapers.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'No sources found. $failed of $total scrapers failed.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'None of your scrapers have this title.';

  @override
  String get subtitleDefault => 'Subtitles by default';

  @override
  String get subtitleDefaultAuto => 'Auto';

  @override
  String get subtitleDefaultAutoDetail =>
      'A video starts with the subtitle its source selects, preferring your subtitle language when the source offers it.';

  @override
  String get subtitleDefaultOffDetail =>
      'A video starts with no subtitle. You can still turn one on from the Subtitles menu in the player.';

  @override
  String get audioLanguage => 'Audio language';

  @override
  String get audioLanguageAuto => 'Auto';

  @override
  String get audioLanguageAutoDetail =>
      'A video starts with the audio its source selects.';

  @override
  String get networkBuffer => 'Network buffer';

  @override
  String playerGettingLinks(String plugin) {
    return 'Getting sources from $plugin…';
  }

  @override
  String get playerSourceChecking => 'Checking…';

  @override
  String get playerSourceOpening => 'Opening…';

  @override
  String get playerSourceNotChecked => 'Not checked';

  @override
  String get playerReasonNoAnswer => 'no answer from the link';

  @override
  String get playerSourceUnplayable => 'Unplayable';

  @override
  String get playerSourceCannotSeek => 'Can\'t seek';

  @override
  String get playerSourceNotVideo => 'Not a video';

  @override
  String get nuvioPlugins => 'Nuvio plugins';

  @override
  String get stremioAddons => 'Stremio add-ons';

  @override
  String get addonSourcesSearchTooltip => 'Search sources';

  @override
  String get addonSourcesCloseSearchTooltip => 'Close search';

  @override
  String get addonSourcesSearchHint => 'Add-on, provider, quality…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'CloudStream extensions';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Install and manage CloudStream (.cs3) extensions';

  @override
  String get cloudStreamOn =>
      'Providers from installed extensions appear on Home, in search and in the provider list.';

  @override
  String get cloudStreamOff =>
      'Off: no CloudStream extension is loaded, and their providers are hidden everywhere. Nothing is uninstalled.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count updates available',
      one: '$count update available',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Remove';

  @override
  String cloudStreamProviders(String names) {
    return 'Providers: $names';
  }

  @override
  String get cloudStreamUpdate => 'Update';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Removed $name';
  }

  @override
  String get clearanceVerify => 'Verify';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Checking $count sites automatically…',
      one: 'Checking $count site automatically…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sites need you',
      one: '$count site needs you',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return '$count cleared';
  }

  @override
  String checksChecking(int count) {
    return '$count checking';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count couldn\'t be checked',
      one: '$count couldn\'t be checked',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'Opening $site\'s check…';
  }

  @override
  String get checksVerifyAll => 'Verify all';

  @override
  String get checksShow => 'Show the sites';

  @override
  String get checksHide => 'Hide the sites';

  @override
  String get checkStateNeedsYou => 'Needs a quick check from you';

  @override
  String get checkStateCleared => 'Cleared';

  @override
  String get checkStateSearchingAgain => 'Cleared · searching again…';

  @override
  String get checkStateUnreachable => 'Couldn\'t reach the site';

  @override
  String get checkStateBlocked => 'Blocked by the site; try without a VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Sends the browser to $host; the extension may need updating';
  }

  @override
  String get checkStateStillNotCleared => 'Still not cleared';

  @override
  String get checkStateOutdated =>
      'Update Android System WebView to clear this site\'s check';

  @override
  String get checkStateTooOld =>
      'This device\'s browser is too old for this site\'s check';

  @override
  String get checkStateIneffective =>
      'The check passed, but this site still refuses SkyStream. Try again in a few minutes.';

  @override
  String get checkStateKeepsAsking =>
      'This site keeps asking. Try later, or without a VPN.';

  @override
  String get checkUpdateWebView => 'Update';

  @override
  String get checkAskAgain => 'Ask again';

  @override
  String get checkQuietNote => 'Won\'t open by itself';

  @override
  String checkMovedFrom(String site) {
    return 'moved from $site';
  }

  @override
  String get checkCloudStreamExtension => 'A CloudStream extension';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Checking $site automatically… $seconds s';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site needs a quick check';
  }

  @override
  String get extensionSheetCantShow =>
      'This part can\'t be shown in SkyStream yet.';

  @override
  String get extensionSheetClose => 'Close';

  @override
  String get extensionSheetForceClose => 'Force close';

  @override
  String get extensionSheetMore => 'More';

  @override
  String extensionSheetError(String error) {
    return 'The extension didn\'t take that: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Type here';

  @override
  String get extensionCopied => 'Copied';

  @override
  String get extensionOpenLink => 'Open link';

  @override
  String get swipeAgainToBoost => 'Swipe up again to go past 100%';

  @override
  String get showStatusOngoing => 'Ongoing';

  @override
  String get showStatusCompleted => 'Completed';

  @override
  String get comingSoon => 'Coming soon';

  @override
  String episodeAirsOn(String date) {
    return 'Airs $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Season $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Cast: $names';
  }

  @override
  String get actorRoleMain => 'Main';

  @override
  String get actorRoleSupporting => 'Supporting';

  @override
  String get actorRoleBackground => 'Background';

  @override
  String get playerQuality => 'Quality';

  @override
  String get playerQualityAuto => 'Auto';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Auto · $height';
  }

  @override
  String get networkBufferAuto => 'Auto (recommended)';

  @override
  String get networkBufferAutoHint =>
      'Sized for each video from its bitrate and this device\'s memory.';

  @override
  String get devQoeLog => 'QoE log';

  @override
  String get devQoeLogSubtitle => 'Writes playback timings to the app log';

  @override
  String get playerGoLive => 'Go to live';

  @override
  String playerBehindLive(String time) {
    return '$time behind live';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Display: $width × $height dp at $ratio×';
  }

  @override
  String get windowMinimize => 'Minimize';

  @override
  String get windowMaximize => 'Maximize';

  @override
  String get windowRestore => 'Restore';

  @override
  String get windowStayOnTop => 'Stay on top';

  @override
  String get menuWindow => 'Window';

  @override
  String get menuStayOnTop => 'Stay on Top';

  @override
  String get menuDisableStayOnTop => 'Disable Stay on Top';

  @override
  String get migrationTitle => 'Updating your library';

  @override
  String get migrationBody =>
      'This happens once after an update. Your history, bookmarks, downloads and settings come with you.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Step $step of $steps';
  }

  @override
  String get migrationStalled =>
      'Updating your library didn\'t finish the last two times.';

  @override
  String get storageNewerTitle =>
      'This library is from a newer version of SkyStream';

  @override
  String get storageNewerBody =>
      'Install the latest SkyStream to open it. Nothing on this device has been changed.';

  @override
  String get safeStartNotice =>
      'SkyStream started without extensions after two failed starts.';

  @override
  String get extensionsOffThisLaunch =>
      'Extensions are off for this launch, because the app didn\'t start properly. They load again next time.';

  @override
  String get checkForUpdates => 'Check for updates';

  @override
  String get addAddon => 'Add add-on';

  @override
  String get switchOn => 'Switch on';

  @override
  String get switchOff => 'Switch off';

  @override
  String get catalogLastCheckFailed => 'Its last check failed';

  @override
  String get catalogErrorNotARepository => 'That address isn\'t a repository';

  @override
  String get catalogErrorUnreachable => 'Couldn\'t reach it';

  @override
  String get catalogErrorNeedsPerson =>
      'Its site wants a check: open it and pass the check';

  @override
  String get catalogErrorTooLarge => 'It\'s too large to load';

  @override
  String get catalogErrorBadArchive => 'The download isn\'t a usable plugin';

  @override
  String get catalogErrorIncompatible =>
      'It doesn\'t work with this version of the app';

  @override
  String get catalogErrorAlreadyAdded => 'It\'s already added';

  @override
  String get catalogErrorSystemOff => 'Switch CloudStream on first';

  @override
  String get catalogErrorNotListed => 'Its repository no longer lists it';

  @override
  String get catalogErrorNameClash => 'Two of its scrapers share a file name';

  @override
  String get catalogErrorUnexpected => 'Something went wrong';

  @override
  String get repositoryGeneric => 'Repository';

  @override
  String get addonGeneric => 'Add-on';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new repositories',
      one: '$count new repository',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'Add extensions to search them';

  @override
  String get searchSectionLoadFailed => 'It couldn\'t load';

  @override
  String get extensionFailedTimeout => 'It took too long to answer';

  @override
  String get extensionFailedCheck => 'Its site wants a check';

  @override
  String get extensionFailedOffline => 'Couldn\'t connect';

  @override
  String get extensionCutShort => 'It stopped before answering';

  @override
  String get titleMissing =>
      'This title\'s extension isn\'t installed, or it\'s switched off';

  @override
  String get titleExtensionFailed => 'Its extension couldn\'t load';

  @override
  String get titleWaiting => 'Waiting for its extension to load';

  @override
  String get titleNotDescribed => 'No add-on could describe this title';

  @override
  String get noStreamsFound => 'No sources found';

  @override
  String get checkingDebrid => 'Checking debrid…';

  @override
  String get titleNeedsTmdbKey => 'This title needs a TMDB key';

  @override
  String get titleTmdbKeyRefused => 'TMDB refused the key';

  @override
  String get titleNoDetails => 'There are no details for this title';

  @override
  String get titleNotLinked =>
      'This anime isn\'t linked to TMDB, so no sources can be found';

  @override
  String get gridEmpty => 'Nothing to show here';

  @override
  String get gridLoadFailed => 'Couldn\'t load this list';

  @override
  String get gridMoreFailed => 'Couldn\'t load more';

  @override
  String get gridUnavailable => 'This list isn\'t available';

  @override
  String get chooseProvider => 'Choose provider';

  @override
  String get homeFirstRunTitle => 'Add a provider to start watching';

  @override
  String get homeFirstRunBody =>
      'SkyStream doesn\'t include any content. Providers bring it, from repositories you add.';

  @override
  String get homeStepAddRepository => 'Add a repository';

  @override
  String get homeStepInstallProvider => 'Install a provider';

  @override
  String get homeSelectBody =>
      'Pick a provider to fill Home, or install one from Extensions.';

  @override
  String get homeNothingTitle => 'Nothing on Home';

  @override
  String get homeNothingBody =>
      'No provider is showing here. Choose one, or find something in Explore.';

  @override
  String get exploreTitles => 'Explore titles';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider isn\'t available';
  }

  @override
  String get homeUnavailableBody =>
      'It may have been removed or switched off, or it failed to load. Home keeps it chosen.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Couldn\'t load $provider';
  }

  @override
  String get youreOffline => 'You\'re offline';

  @override
  String get wifiSignInTitle => 'This Wi-Fi needs a sign-in';

  @override
  String get wifiSignInBody => 'Nothing loads until you have signed in.';

  @override
  String get wifiSignInOpen => 'Sign in to Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'Couldn\'t open the sign-in page. Open your device\'s Wi-Fi settings.';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider has nothing to show';
  }

  @override
  String get homeOfflineSaved => 'Offline · showing saved titles';

  @override
  String get homeUpdateFailedSaved => 'Couldn\'t update · showing saved titles';

  @override
  String get homeOneProviderAtATime => 'Home shows one provider at a time';

  @override
  String get homeShowNothing => 'Show nothing on Home';

  @override
  String get searchProviders => 'Search providers';

  @override
  String get addToBookmarks => 'Add to bookmarks';

  @override
  String get removeFromBookmarks => 'Remove from bookmarks';

  @override
  String get bookmarkAddFailed => 'Couldn\'t add to bookmarks';

  @override
  String get moreOptions => 'More options';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number of $count';
  }

  @override
  String get homePauseSlideshow => 'Pause slideshow';

  @override
  String get homePlaySlideshow => 'Play slideshow';

  @override
  String get homeMoreInfo => 'More info';

  @override
  String get viewDetailsAction => 'View details';

  @override
  String get clearWatchHistoryTitle => 'Clear watch history?';

  @override
  String get clearWatchHistoryBody =>
      'This removes everything you\'ve watched from History and Continue watching. Bookmarks and downloads stay.';

  @override
  String homeMinutesLeft(int minutes) {
    return '$minutes min left';
  }

  @override
  String get homeLiveChannel => 'Live channel';

  @override
  String get removeFromHistoryAction => 'Remove from history';

  @override
  String get removeFromTraktAction => 'Remove from Trakt';

  @override
  String get syncedFromTrakt => 'Synced from Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'Remove $title from Trakt?';
  }

  @override
  String get removeFromTraktBody =>
      'This removes its progress from your Trakt account, on every device that syncs with it. Your history on this device stays.';

  @override
  String get syncedRemoveFailed => 'Couldn\'t remove from Trakt';

  @override
  String searchResultsFor(String query) {
    return 'Results for “$query”';
  }

  @override
  String get searchScopeAll => 'All providers';

  @override
  String searchOnlyProvider(String provider) {
    return 'Only $provider';
  }

  @override
  String get searchClearQuery => 'Clear search';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· none';

  @override
  String get searchChipFailed => 'failed';

  @override
  String get searchChipFailedRetry => 'failed · Retry';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Retry';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '$count result',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, searching';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, nothing found';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, couldn\'t search';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, couldn\'t search. Retry';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '$count result',
    );
    return '$provider, $_temp0 so far. Retry';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '$count result',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'Live';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Search your providers';

  @override
  String searchNoResultsFor(String query) {
    return 'No results for “$query”';
  }

  @override
  String get searchAllProviders => 'Search all providers';

  @override
  String get searchFailedTitle => 'Search didn\'t work';

  @override
  String get searchSuggestions => 'Suggestions';

  @override
  String get searchClearRecents => 'Clear';

  @override
  String get searchClearRecentsTitle => 'Clear recent searches?';

  @override
  String get searchClearRecentsBody =>
      'They\'re cleared from Search and from Explore\'s search too.';

  @override
  String searchFillSuggestion(String title) {
    return 'Put $title in the search field';
  }

  @override
  String get clearRecentSearches => 'Clear recent searches';

  @override
  String get searchBackClears => 'Back clears the search';

  @override
  String get letterGridSpace => 'Space';

  @override
  String get letterGridBackspace => 'Backspace';

  @override
  String get letterGridKeyboard => 'System keyboard';

  @override
  String get exploreFilters => 'Filters';

  @override
  String exploreFiltersActive(int count) {
    return 'Filters, $count active';
  }

  @override
  String get exploreGenre => 'Genre';

  @override
  String get exploreYear => 'Year';

  @override
  String get exploreRating => 'Rating';

  @override
  String get exploreTitleLanguage => 'Title language';

  @override
  String get exploreAnyGenre => 'Any genre';

  @override
  String get exploreAnyYear => 'Any year';

  @override
  String get exploreAnyRating => 'Any rating';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ stars';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Language: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Title lang: $language';
  }

  @override
  String get exploreClear => 'Clear';

  @override
  String get exploreDone => 'Done';

  @override
  String get exploreRemoveFilter => 'Remove filter';

  @override
  String get exploreTitleRomaji => 'Romaji';

  @override
  String get exploreTitleNative => 'Native';

  @override
  String get exploreTrendingTvShows => 'Trending TV shows';

  @override
  String get exploreAiringToday => 'Airing today';

  @override
  String get exploreAnimeTrending => 'Trending right now';

  @override
  String get exploreAnimeAiredRecently => 'Recently started';

  @override
  String get exploreAnimeTopSeason => 'Top of the season';

  @override
  String get exploreAnimeBestLastSeason => 'Best of last season';

  @override
  String get exploreNeedsTmdbKey => 'Explore needs a TMDB key';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Movies and series come from TMDB. Anime and Stremio need no key.';

  @override
  String get exploreRowFailed => 'Couldn\'t load this row';

  @override
  String get exploreLoadFailed => 'Couldn\'t load Explore';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'Couldn\'t reach TMDB, so no sources can be found';

  @override
  String get sourcesCached => 'Cached';

  @override
  String get sourcesOpensApp => 'Opens app';

  @override
  String get libraryHistory => 'History';

  @override
  String get libraryNoDownloadsHint =>
      'Movies and episodes you download play here, even offline.';

  @override
  String get libraryNoBookmarks => 'No bookmarks yet';

  @override
  String get libraryNoBookmarksHint =>
      'Bookmark a title from its details page and it shows up here.';

  @override
  String get libraryNoHistory => 'Nothing here yet';

  @override
  String get libraryNoHistoryHint => 'What you watch shows up here.';

  @override
  String get libraryDownloadsFailed => 'Couldn\'t load your downloads';

  @override
  String get libraryBookmarksFailed => 'Couldn\'t load your bookmarks';

  @override
  String get libraryHistoryFailed => 'Couldn\'t load your history';

  @override
  String get bookmark => 'Bookmark';

  @override
  String get settingsFullScreenLine =>
      'The app fills the screen and the player uses its TV layout, for a computer plugged into a television.';

  @override
  String get settingsGeneralLine => 'Language, start tab, watch history';

  @override
  String get settingsSystemDefault => 'System default';

  @override
  String get settingsWatchHistoryOn => 'Powers Continue watching';

  @override
  String get searchChipSiteCheck => 'site check';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, waiting for a site check';
  }

  @override
  String get searchCheckStateChecking => 'Checking automatically…';

  @override
  String get searchCheckStateOpening => 'Opening the check…';

  @override
  String get sourcesOpen => 'Open';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host blocked this connection; try without a VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host answered with error $status';
  }

  @override
  String get extensionNotHandled => 'It doesn\'t handle this kind of title';

  @override
  String sourcesOfSystem(String system) {
    return '$system Sources';
  }

  @override
  String get sourcesAsking => 'Asking add-ons…';

  @override
  String get sourcesSearchingLinks => 'Searching for sources…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links sources',
      one: '$links source',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons add-ons',
      one: '$addons add-on',
    );
    return '$_temp0 from $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sources found',
      one: '$count source found',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sources',
      one: '$count source',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sources',
      one: '$count source',
    );
    return '$_temp0, $unavailable unavailable';
  }

  @override
  String sourcesWorking(int count) {
    return '$count working';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return '$working working, $unavailable unavailable';
  }

  @override
  String sourcesUnavailable(int count) {
    return '$count unavailable';
  }

  @override
  String get sourcesTopPick => 'Top pick';

  @override
  String sourcesReady(int count) {
    return 'Ready to play ($count)';
  }

  @override
  String get sourcesTested => 'Tested';

  @override
  String get sourcesDirect => 'Direct';

  @override
  String get sourcesNoneForTitle => 'No sources for this title';

  @override
  String get sourcesWaiting => 'Waiting…';

  @override
  String sourcesBlocked(int status) {
    return 'Blocked ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Not found ($status)';
  }

  @override
  String get sourcesUnreachable => 'Unreachable';

  @override
  String get sourcesTimedOut => 'Timed out';

  @override
  String get sourcesClearFilters => 'Clear filters';

  @override
  String get sourcesEmptyNoneOn =>
      'No add-on or scraper that finds sources is switched on. Add one in Extensions.';

  @override
  String get sourcesEmptyNoId =>
      'This title has no TMDB or IMDb ID, so no sources can be found';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'None of your add-ons have sources for this kind of title.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'None of your scrapers have sources for this kind of title.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'None of your add-ons or scrapers have sources for this kind of title.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'No add-on returned sources for this title.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'No add-on or scraper returned sources for this title.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Every add-on failed. Check your connection or update your add-ons.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Every add-on and scraper failed. Check your connection or update your extensions.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'No sources found. $failed of $total add-ons failed.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'No sources found. $failed of $total add-ons and scrapers failed.';
  }

  @override
  String get bookmarkRemoved => 'Removed from bookmarks';

  @override
  String get libraryUndo => 'Undo';

  @override
  String get libraryCantOpen => 'This title can\'t be opened from here.';

  @override
  String get libraryRemoveFailed => 'Couldn\'t remove it. Try again.';

  @override
  String get libraryStillLoading =>
      'Extensions are still loading. Try again in a moment.';

  @override
  String get historyTitle => 'Watch history';

  @override
  String get historyOff => 'Watch history is off, so nothing new is added.';

  @override
  String get libraryDownloadQueue => 'Download queue';

  @override
  String get libraryInProgress => 'In progress';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString downloading';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString queued';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString waiting';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString paused';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString failed';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString done';
  }

  @override
  String get libraryStatusQueued => 'Queued';

  @override
  String get libraryStatusStarting => 'Starting';

  @override
  String get libraryStatusWaiting => 'Waiting';

  @override
  String get libraryReasonNoSpace => 'Not enough space';

  @override
  String get libraryReasonConnection => 'The connection was lost';

  @override
  String get libraryReasonNoAccess => 'No access to the folder';

  @override
  String get libraryReasonLink => 'The link no longer works';

  @override
  String get libraryReasonNoLink => 'No source found';

  @override
  String get libraryFindsLink => 'Finding a new link';

  @override
  String get libraryReasonUnsupported => 'This kind can\'t be saved';

  @override
  String get libraryFileGone => 'File not found. It was moved or deleted.';

  @override
  String get libraryFileOutOfReach =>
      'Can\'t reach its folder. Is the card or drive connected?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Show episodes';

  @override
  String get libraryHideEpisodes => 'Hide episodes';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / about $total';
  }

  @override
  String librarySizeGb(String size) {
    return '$size GB';
  }

  @override
  String librarySizeMb(String size) {
    return '$size MB';
  }

  @override
  String librarySizeAbout(String size) {
    return 'About $size';
  }

  @override
  String get settingsGroupPreferences => 'Preferences';

  @override
  String get settingsGroupApp => 'App';

  @override
  String get settingsSkystreamLine => 'Repositories and their extensions';

  @override
  String get settingsNuvioLine => 'Scrapers that find sources';

  @override
  String get settingsStremioLine => 'Catalogs, sources and subtitles';

  @override
  String get settingsAppLine => 'Developer options';

  @override
  String get settingsAboutLine => 'Developer, community, version';

  @override
  String get settingsNotSaved =>
      'Couldn\'t save this. It stays until you close the app.';

  @override
  String get settingsSkystream => 'SkyStream providers';

  @override
  String get settingsApp => 'App data & developer';

  @override
  String sourceNumber(int number) {
    return 'Source $number';
  }

  @override
  String get librarySelect => 'Select';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString selected';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$selectedString of $countString selected';
  }

  @override
  String get librarySelectAll => 'Select all';

  @override
  String get libraryDeselectAll => 'Deselect all';

  @override
  String get libraryCancelSelection => 'Cancel selection';

  @override
  String get librarySelectDone => 'Done';

  @override
  String get libraryDeleteSelected => 'Delete selected';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Delete $countString';
  }

  @override
  String get libraryDeleteOne => 'Delete this download?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $countString episodes?',
      one: 'Delete $countString episode?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteDownloads(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $countString downloads?',
      one: 'Delete $countString download?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return '$name will be deleted from this device.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'They will be deleted from this device.',
      one: 'It will be deleted from this device.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'That frees $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'What has arrived of $name will be deleted.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'What has arrived of them will be deleted.',
      one: 'What has arrived of it will be deleted.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Remove from the list?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Their files aren\'t there any more.',
      one: 'Its file isn\'t there any more.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Their files can\'t be reached now, so they stay where they are.',
      one: 'Its file can\'t be reached now, so it stays where it is.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Couldn\'t delete $name';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Couldn\'t delete $count downloads',
      one: 'Couldn\'t delete $count download',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Their files stay where they are. Remove them from the list only?',
      one: 'Its file stays where it is. Remove it from the list only?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Keep';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count downloads stay in the list. Their folders can\'t be reached now.',
      one:
          '$count download stays in the list. Its folder can\'t be reached now.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count downloads couldn\'t be deleted and stay in the list.',
      one: '$count download couldn\'t be deleted and stays in the list.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'That can\'t be removed yet. Try again in a moment.';

  @override
  String get libraryDeleted => 'Deleted';

  @override
  String get libraryCancelDownload => 'Cancel download';

  @override
  String get libraryCancelQuestion => 'Cancel this download?';

  @override
  String libraryCancelBody(String size) {
    return '$size of it will be deleted.';
  }

  @override
  String get libraryDownloadFailed => 'Download failed';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Couldn\'t start $count downloads. Try again.',
      one: 'Couldn\'t start the download. Try again.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'It starts when another download is done.';

  @override
  String get libraryWaits => 'It goes on by itself.';

  @override
  String get libraryWaitsNetwork => 'No connection. It goes on by itself.';

  @override
  String get libraryWaitsBusy => 'The site is busy. It goes on by itself.';

  @override
  String get libraryOnlyWhileOpen =>
      'It downloads only while SkyStream is open.';

  @override
  String get libraryReasonTooLarge => 'This drive can\'t hold files over 4 GB';

  @override
  String librarySpeedKb(String size) {
    return '$size KB/s';
  }

  @override
  String librarySpeedMb(String size) {
    return '$size MB/s';
  }

  @override
  String libraryTimeHours(String hours, String minutes) {
    return '$hours h $minutes min';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes min';
  }

  @override
  String get libraryTimeSoon => 'Under a minute';

  @override
  String get libraryPauseAll => 'Pause all';

  @override
  String get libraryResumeAll => 'Resume all';

  @override
  String get libraryDownloadAgain => 'Download again';

  @override
  String get libraryWaitingNetwork => 'No connection';

  @override
  String get libraryWaitingBusy => 'The site is busy';

  @override
  String libraryTimeLeft(String time) {
    return '$time left';
  }

  @override
  String get playerReasonUnsupported =>
      'this kind of source doesn\'t play on this device';

  @override
  String get homePreviousSlide => 'Previous slide';

  @override
  String get homeNextSlide => 'Next slide';

  @override
  String get bookmarkAdded => 'Added to bookmarks';

  @override
  String syncedRemoved(String title) {
    return 'Removed $title from Trakt';
  }

  @override
  String get exploreSource => 'Explore source';

  @override
  String get exploreSourceMovies => 'Movies & shows';

  @override
  String get exploreSourceMoviesFrom => 'Movies and series from TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Anime from AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Explore source: $source';
  }

  @override
  String get exploreFilterOn => 'filter on';

  @override
  String get searchProvidersNone => 'No provider matches';

  @override
  String get homeRefresh => 'Refresh';

  @override
  String get exploreHeroFailed => 'Couldn\'t load these titles';

  @override
  String get exploreNothingMatches => 'Nothing matches these filters';

  @override
  String get exploreNothingHere => 'Nothing here right now';

  @override
  String get settingsGroupAccounts => 'Accounts & network';

  @override
  String get settingsLinkElsewhere =>
      'Open this address on your phone or computer';

  @override
  String get settingsLinkNotOpened => 'Couldn\'t open this address';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'Episode $number';
  }

  @override
  String get titleEpisodeNoName => 'Episode';

  @override
  String titleEpisodesInRange(String range) {
    return 'Episodes $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Rated $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '$count minute',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes left',
      one: '$count minute left',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player isn\'t installed, so the built-in player played this.';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player couldn\'t open this, so the built-in player played it.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return '$player may not play this one.';
  }

  @override
  String get sourcesRefresh => 'Refresh';

  @override
  String get sourcesDetails => 'Details';

  @override
  String get sourcesDetailsHide => 'Hide';

  @override
  String sourcesStatusAddons(int count) {
    return 'Add-on status · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Nuvio scrapers · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Add-ons and scrapers · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'Tried ids: $ids';
  }

  @override
  String get sourcesCopy => 'Copy';

  @override
  String get sourcesCopied => 'Diagnostics copied';

  @override
  String get sourcesWhy => 'Why?';

  @override
  String get sourcesNoLink => 'This source has no usable link.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Could not open $name.';
  }

  @override
  String get seasonSpecials => 'Specials';

  @override
  String get libraryNoticeRunning => 'Downloading';

  @override
  String get libraryNoticeFinished => 'Downloaded';

  @override
  String get libraryNoticeStopped => 'Stopped. Open SkyStream to go on.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Watch party';

  @override
  String get partyStart => 'Start a watch party';

  @override
  String get partyAbout =>
      'Everyone plays it from their own extensions. You share the moment, the pause and the chat.';

  @override
  String get partyCode => 'Code to join';

  @override
  String get partyShare => 'Share';

  @override
  String partyInvitation(String title, String code) {
    return 'Watch $title with me in SkyStream. Open Settings, choose Join with a code, and type $code.';
  }

  @override
  String get partyHere => 'Here now';

  @override
  String get partyInvite => 'Invite';

  @override
  String get partyChat => 'Chat';

  @override
  String partyYou(String name) {
    return '$name (you)';
  }

  @override
  String get partyGuest => 'Guest';

  @override
  String get partyHost => 'Host';

  @override
  String get partyReady => 'Ready';

  @override
  String get partyLooking => 'Looking for a source';

  @override
  String get partyNoSource => 'No source found';

  @override
  String get partyAway => 'Away';

  @override
  String get partyTogether => 'Start together';

  @override
  String get partyHostStarts => 'The host starts the film.';

  @override
  String get partyComeBack => 'Back to the film';

  @override
  String get partyMissing =>
      'None of your extensions has it. Pick a source yourself, and it joins the others.';

  @override
  String get partyByHand => 'Pick a source, and it joins the others.';

  @override
  String get partyEveryone => 'Everyone can pause';

  @override
  String get partyLeave => 'Leave the party';

  @override
  String get partyName => 'Your name';

  @override
  String get partyJoin => 'Join with a code';

  @override
  String get partyJoinLine =>
      'Watch together with somebody who started a watch party';

  @override
  String get partyJoinNow => 'Join';

  @override
  String get partyCodeWrong => 'A code has eight letters and numbers.';

  @override
  String get partyConnecting => 'Connecting…';

  @override
  String get partyAgain => 'Connecting again…';

  @override
  String get partyNotThere => 'No party has this code. It may be over.';

  @override
  String get partyFull => 'This party is full.';

  @override
  String get partyTooMany => 'Too many tries. Try again in an hour.';

  @override
  String get partyClosed =>
      'Watch parties aren\'t available right now. Try again later.';

  @override
  String get partyOffline =>
      'The party can\'t be reached. Check your connection.';

  @override
  String get partyOver => 'The party is over.';

  @override
  String get partyMessage => 'Message';

  @override
  String get partySend => 'Send';

  @override
  String get partyNoMessages => 'No messages yet';

  @override
  String partyPaused(String name) {
    return '$name paused for everyone';
  }

  @override
  String get partyYouPaused => 'You paused for everyone';

  @override
  String partyWaitingFor(String name) {
    return 'Waiting for $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Waiting for $count people',
      one: 'Waiting for one person',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people here',
      one: 'One person here',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Only the host can pause';

  @override
  String get partyOnlyHostJumps => 'Only the host can skip back or ahead';

  @override
  String get partyOnlyHostPicks => 'Only the host can pick what plays';

  @override
  String get partyGoesOn => 'You\'re still in the watch party.';

  @override
  String partySwitch(String title) {
    return 'Switch to $title';
  }

  @override
  String get partyNoSwitch => 'Another film can\'t be chosen right now.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Options, subtitles: $track';
  }

  @override
  String get playerSeekBar => 'Seek bar';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours',
      one: '$count hour',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '$count minute',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seconds',
      one: '$count second',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time of $length';
  }

  @override
  String get playerShowControls => 'Show controls';

  @override
  String get playerNextEpisode => 'Next episode';

  @override
  String playerNextEpisodeIn(int count) {
    return 'Next episode in $count s';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'Starts by itself after $count seconds';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Skips $count filler episodes',
      one: 'Skips $count filler episode',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Couldn\'t save this.';

  @override
  String get settingsPlayerLine => 'Gestures, playback, quality, buttons';

  @override
  String get settingsPlayerGestures => 'Touch gestures';

  @override
  String get settingsPlayerPlayback => 'Playback';

  @override
  String get settingsPlayerControls => 'Controls';

  @override
  String get settingsMaximumVolume => 'Maximum volume';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · louder than the original';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · no boost';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Above 100% the player makes the sound louder than it was recorded. Quiet films get louder, loud ones can distort.';

  @override
  String get settingsQualityFilter => 'Quality filter mode';

  @override
  String get settingsQualityFilterAll => 'Show all (sort only)';

  @override
  String get settingsQualityFilterAllLine =>
      'Sources are sorted by your quality preference but none are hidden.';

  @override
  String get settingsQualityFilterHideBelow => 'Hide sources below preference';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Only sources at or above your preferred quality are shown. Falls back to all sources if nothing qualifies.';

  @override
  String get settingsQualityFilterHideAbove => 'Hide sources above preference';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Only sources at or below your preferred quality are shown (data-saver mode). Falls back to all sources if nothing qualifies.';

  @override
  String get settingsQualityFilterNote =>
      'The quality preference (Wi-Fi / Mobile) controls which tier is used as the threshold for this filter.';

  @override
  String get settingsSubtitlesLine => 'Default, size, colour, position';

  @override
  String get settingsSubtitlesAppearance => 'Appearance';

  @override
  String get settingsSubtitlesPreview => 'Subtitle preview';

  @override
  String get settingsNetworkLine => 'DNS over HTTPS, GitHub proxy';

  @override
  String get settingsDnsLine =>
      'Looks up site addresses over an encrypted connection, in the whole app and its extensions.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · doesn\'t answer, so your device\'s DNS is used';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Enter an address that starts with https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host doesn\'t answer.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host answers, but not as a DNS over HTTPS server.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host refuses to answer this app.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · blocks ads';
  }

  @override
  String get settingsSaveAnyway => 'Save anyway';

  @override
  String get libraryFolder => 'Download location';

  @override
  String get libraryFolderUsual => 'This device\'s Downloads folder';

  @override
  String get libraryFolderOther => 'Another folder';

  @override
  String get libraryFolderOtherHint => 'On a card, a drive or elsewhere';

  @override
  String get libraryFolderNote =>
      'Videos go into a folder called Skystream there. What you have already downloaded stays where it is.';

  @override
  String get libraryFolderTrying => 'Checking whether the app can save there…';

  @override
  String get libraryFolderFull => 'There is no room left in that folder.';

  @override
  String get libraryFolderNotAllowed =>
      'The app isn\'t allowed to save there. You can change that in your device\'s settings.';

  @override
  String get libraryFolderUnwritable =>
      'The app can\'t save in that folder. Please choose another one.';

  @override
  String get libraryFolderGone =>
      'That folder can\'t be reached. Is its drive or card still in?';

  @override
  String get libraryFolderNoWindow =>
      'This device has no way to choose a folder.';

  @override
  String get libraryParallel => 'Parallel downloads';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count at a time',
      one: 'One at a time',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Connections per download';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count connections',
      one: 'One connection',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'More connections can be faster. Some sites allow only one.';

  @override
  String get searchMoviesAndShows => 'Movies & shows';

  @override
  String searchIn(String what) {
    return 'Search in: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count providers',
      one: '$count provider',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count answered',
      one: '$count answered',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'all answered',
      one: 'answered',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count failed',
      one: '$count failed',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count site checks',
      one: '$count site check',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Searching…';

  @override
  String get searchOneSiteCheck => 'Waiting for a site check';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '$count result',
    );
    return '$_temp0 so far';
  }

  @override
  String get gridAddonGone => 'This add-on is off or no longer installed';

  @override
  String get gridManageAddons => 'Manage add-ons';

  @override
  String get exploreSourceStremioFrom => 'Catalogs from your add-ons';

  @override
  String get exploreStremio => 'Explore Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count add-ons',
      one: '$count add-on',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count catalogs',
      one: '$count catalog',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'None of your add-ons has sources yet. Install one that does to play anything.';

  @override
  String get exploreNoAddons => 'No add-ons yet';

  @override
  String get exploreNoAddonsHint =>
      'Install Cinemeta for catalogs, then an add-on that has sources.';

  @override
  String get exploreNoCatalogs => 'No catalogs to browse';

  @override
  String get exploreNoCatalogsHint =>
      'None of your add-ons has one. Cinemeta does.';

  @override
  String get exploreCatalogsEmpty => 'Your catalogs are empty right now';

  @override
  String get exploreSearchNone => 'No results found';

  @override
  String get exploreSearchNoneHint =>
      'Try another title, or check the spelling.';

  @override
  String homeCheckRunning(String site) {
    return 'Checking $site automatically…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'This source can\'t jump. It only plays from the start.';

  @override
  String get playerMinuteMissing => 'About a minute of this video is missing.';

  @override
  String get playerSubtitlesNotLoaded => 'These subtitles couldn\'t be loaded.';

  @override
  String get playerAudioNotPlayable => 'That audio track can\'t be played.';

  @override
  String get playerReasonUndecodable =>
      'this device can\'t play this video format';

  @override
  String get settingsDefaultPlayerNote =>
      'Another player has to be installed already. What you watch there isn\'t added to your history.';

  @override
  String get settingsLinkQrCode => 'QR code for this address';

  @override
  String get accountSubtitleServices => 'Subtitle services';

  @override
  String get accountBuiltIn => 'Built-in access';

  @override
  String get accountOwnKey => 'Your own API key';

  @override
  String get accountKeySaved => 'API key saved';

  @override
  String get accountNotSet => 'Not set up';

  @override
  String accountSignedInAs(String name) {
    return 'Signed in as $name';
  }

  @override
  String accountSetUp(String service) {
    return '$service is set up.';
  }

  @override
  String get accountKeyOptional => 'API key (optional)';

  @override
  String get accountKeyNeeded => 'Enter your API key.';

  @override
  String get accountBothOrNeither =>
      'Fill in the name and the password, or neither.';

  @override
  String get accountShowPassword => 'Show password';

  @override
  String get accountCreate => 'Create an account';

  @override
  String get accountGetKey => 'Get your key';

  @override
  String get accountSubDlFetch =>
      'Or sign in to have the key fetched. Your password is not kept.';

  @override
  String accountKeyUnknown(String service) {
    return '$service doesn\'t know this key. Copy it again from your account.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service doesn\'t accept this name or password.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'This $service account has no key yet. Make one on its website.';
  }

  @override
  String accountNoAnswer(String service) {
    return 'Can\'t reach $service. Check your connection.';
  }

  @override
  String accountPause(String service) {
    return '$service asks for a pause. Try again later.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service asks for a pause. Try again in $minutes minutes.',
      one: '$service asks for a pause. Try again in a minute.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service answered with a web page instead of data. Your network or a bot check may be blocking it. Try another network.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service answered with a web page instead of data. Your network or a bot check may be blocking it. Try another network, or turn on DNS over HTTPS in Settings, Network.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service gave an answer SkyStream doesn\'t understand.';
  }

  @override
  String get accountUnprotected =>
      'This computer\'s protected storage doesn\'t take SkyStream\'s sign-ins. They are kept in the app\'s own settings file, where other programs can read them.';

  @override
  String get settingsIntegrations => 'Integrations & metadata';

  @override
  String get settingsIntegrationsLine => 'TMDB key, skip buttons';

  @override
  String get settingsMetadata => 'Metadata';

  @override
  String get settingsSkipping => 'Skip buttons';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Finds the intro and credits of anime · Beta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Finds the intro of series · Beta';

  @override
  String get accountTmdbKey => 'TMDB API key';

  @override
  String get accountTmdbNuvio => 'Using Nuvio\'s key';

  @override
  String get accountTmdbMissing => 'Not set. Explore and posters need one.';

  @override
  String get accountTmdbHelp =>
      'Movies and series in Explore, posters and descriptions come from TMDB. A key of your own is free.';

  @override
  String get accountTmdbLongToken =>
      'This is TMDB\'s long access token. Copy the shorter API key instead.';

  @override
  String get accountTmdbEnter => 'Enter a TMDB key';

  @override
  String get accountNuvioTmdbKey => 'Remove Nuvio\'s TMDB key';

  @override
  String get accountNuvioTmdbKeyLine => 'Saved earlier for Nuvio\'s plugins';

  @override
  String get accountNuvioTmdbRemove => 'Remove Nuvio\'s TMDB key?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Nuvio\'s plugins then use the same key as the rest of the app.';

  @override
  String accountSignInEnded(String service) {
    return 'Your sign-in to $service has ended.';
  }

  @override
  String get accountSignInAgain => 'Sign in again under Settings, Accounts.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Tracking';

  @override
  String get accountSectionLine => 'Subtitles, tracking, debrid and more';

  @override
  String get accountConnected => 'Connected';

  @override
  String get accountNotConnected => 'Not connected';

  @override
  String get accountEnded => 'This sign-in has ended. Sign in again.';

  @override
  String get accountStuck =>
      'SkyStream can\'t read this sign-in. Try again, or sign in again.';

  @override
  String get accountStuckKeyring =>
      'SkyStream can\'t read this sign-in. Unlock your keyring, or sign in again.';

  @override
  String accountConnect(String service) {
    return 'Connect $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Open $service\'s page and allow SkyStream there. The code is filled in for you.';
  }

  @override
  String get accountCodeHelpScan => 'Or scan the QR code with your phone.';

  @override
  String get accountCodeHelpTv =>
      'Scan the QR code with your phone, or go to the address on any device and type the code. Then allow SkyStream there.';

  @override
  String accountCodeOpen(String site) {
    return 'Open $site';
  }

  @override
  String get accountCodeCopy => 'Copy code';

  @override
  String get accountCodeAsking => 'Asking for a code…';

  @override
  String accountCodeWaiting(String service) {
    return 'Waiting for $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return 'Can\'t reach $service. Trying again…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'No browser opened. Go to $address on any device and type the code.';
  }

  @override
  String get accountCodeExpired => 'The code has expired.';

  @override
  String get accountCodeNew => 'Get a new code';

  @override
  String accountDeclined(String service) {
    return 'You declined at $service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service gave the right to read only, so nothing could be sent. Allow SkyStream to write, too.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service doesn\'t accept this version of SkyStream. An update may help.';
  }

  @override
  String get accountNotKept =>
      'This device couldn\'t store the sign-in, so you aren\'t connected.';

  @override
  String get accountNoOwnBrowser => 'SkyStream\'s own browser can\'t start.';

  @override
  String get accountNoOwnBrowserWindows =>
      'SkyStream\'s own browser can\'t start. On Windows 10 it needs Microsoft\'s WebView2 Runtime.';

  @override
  String accountNotConnectedTitle(String service) {
    return '$service isn\'t connected';
  }

  @override
  String accountIsConnected(String service) {
    return '$service is connected.';
  }

  @override
  String get accountDisconnect => 'Disconnect';

  @override
  String accountDisconnectAsk(String service) {
    return 'Disconnect $service?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'What you watched stays on $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count things you watched haven\'t been sent yet and will be lost.',
      one: 'One thing you watched hasn\'t been sent yet and will be lost.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Your $service sign-in has ended';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream can\'t read your $service sign-in';
  }

  @override
  String accountRenewBody(String service) {
    return 'Sign in again to go on syncing what you watch. If you disconnect, what you watched stays on $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count things you watched haven\'t been sent yet. Disconnecting loses them.',
      one: 'One thing you watched hasn\'t been sent yet. Disconnecting loses it.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Sign in again';

  @override
  String get playerTooHeavy => 'This video is too heavy for this device.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'This video is too heavy for this device. Lighter: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'the connection isn\'t safe, check your device\'s date and time';

  @override
  String get playerReasonLinkGone => 'the link no longer works';

  @override
  String get playerPanelSourceSoftware => 'Decoded in software';

  @override
  String get playerPanelSourceChecked => 'Passed a site check';

  @override
  String get playerPanelAudioUnread => 'The audio tracks couldn\'t be read';

  @override
  String get playerPanelAudioDelayKept => 'Remembered for this title';

  @override
  String get playerPanelTrackForced => 'Forced';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'Commentary';

  @override
  String get playerPanelSubtitleFailed => 'Couldn\'t load · Try again';

  @override
  String get playerPanelSubtitleUnread => 'The subtitles couldn\'t be read';

  @override
  String get playerPanelSubtitleNoEpisode => 'This episode isn\'t in the file';

  @override
  String get playerPanelSubtitleNoPicker =>
      'This device has no app to choose files with';

  @override
  String get playerPanelSubtitleSecond => 'Second subtitle';

  @override
  String get playerSearchAllLanguages => 'All languages';

  @override
  String get playerStyleStyled => 'Styled subtitles';

  @override
  String get playerStyleAsMade => 'As made';

  @override
  String get playerStyleMine => 'My style';

  @override
  String get playerStatsEngine => 'Engine';

  @override
  String get playerStatsPicture => 'Picture';

  @override
  String get playerStatsVideo => 'Video';

  @override
  String get playerStatsHardware => 'hardware';

  @override
  String get playerStatsSoftware => 'software';

  @override
  String get playerStatsBuffer => 'Buffer';

  @override
  String get playerStatsDropped => 'Dropped frames';

  @override
  String get playerStatsRow => 'Playback stats';

  @override
  String get playerStatsRowLine =>
      'Shows decoder, bit rate, buffer and dropped frames over the film';

  @override
  String get playerSeekPicturesRow => 'Pictures on the seek bar';

  @override
  String get playerSubtitleLanguageAuto =>
      'The app\'s language, or English if there is none in it';

  @override
  String playerStartupTrying(String source) {
    return 'Trying $source';
  }

  @override
  String get playerStartupChecking => 'Checking the sources…';

  @override
  String get playerStartupHeld => 'Choose a source';

  @override
  String get playerStartupChooseFile => 'Choose a file';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '$count file',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Try again';

  @override
  String get playerStartupElsewhere => 'Open in another player';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Open in $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player can\'t send $headers, which this source may need.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player starts it from the beginning.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player isn\'t on this device.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player didn\'t open the link.';
  }

  @override
  String get nuvioSearchForStreams => 'Search for sources';

  @override
  String get stremioSearchAddons => 'Search Stremio add-ons';

  @override
  String sourcesDebridSending(String service) {
    return 'Sending magnet to $service…';
  }

  @override
  String get sourcesDebridReading => 'Reading torrent contents…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: preparing…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: downloading $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'Unlocking direct link…';

  @override
  String get titleForgetFailed => 'Couldn\'t remove this title from history';

  @override
  String get titleStillLoading =>
      'Still loading. This one takes longer than usual.';

  @override
  String get titleOpening => 'Opening…';

  @override
  String get titleBookmarked => 'Bookmarked';

  @override
  String get titleNameCopied => 'Copied to clipboard';

  @override
  String titleRuntimeShort(int count) {
    return '${count}m';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '${hours}h';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'Episode $number of Season $season';
  }

  @override
  String get titleNextEpisode => 'Next episode';

  @override
  String titleAirsIn(String episode) {
    return '$episode airs in';
  }

  @override
  String get titleAiringNow => 'Airing now';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '$days day',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours h';
  }

  @override
  String get titleSortAscending => 'Sort episodes, ascending';

  @override
  String get titleSortDescending => 'Sort episodes, descending';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Episodes $from to $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, change range';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label Special $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'Special $episode';
  }

  @override
  String get titleMarkWatched => 'Mark as watched';

  @override
  String get titleMarkUnwatched => 'Mark as unwatched';

  @override
  String get titleMarkUpTo => 'Mark as watched up to here';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString episodes marked as watched',
      one: '$countString episode marked as watched',
    );
    return '$_temp0';
  }

  @override
  String titleMarkedUnwatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString episodes marked as unwatched',
      one: '$countString episode marked as unwatched',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Undo: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. Undo is above the episodes.';
  }

  @override
  String get titleMarksUndone => 'Undone';

  @override
  String get titleUndoFailed => 'Couldn\'t undo. Try again.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Couldn\'t load $season. Nothing was marked.';
  }

  @override
  String get titleMarksNotSaved => 'Couldn\'t save. Nothing was marked.';

  @override
  String titleLoadingSeason(String season) {
    return 'Loading $season…';
  }

  @override
  String get titleSelectEpisodes => 'Select episodes';

  @override
  String get titleSelectThis => 'Select';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString selected';
  }

  @override
  String get titleSelectAll => 'Select all';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'All $countString';
  }

  @override
  String get titleSelectSeasons => 'All seasons';

  @override
  String get titleStopSelecting => 'Stop selecting';

  @override
  String get titleUnwatched => 'Unwatched';

  @override
  String titleSelectNoSeason(String season) {
    return 'Couldn\'t load $season. Nothing more was selected.';
  }

  @override
  String get titleFiller => 'Filler';

  @override
  String get titleRecap => 'Recap';

  @override
  String get titleSkipFiller => 'Skip filler episodes';

  @override
  String get titleSkipFillerLine => 'Filler and recaps';

  @override
  String get titleCast => 'Cast';

  @override
  String titleCastVoice(String name) {
    return 'Voice: $name';
  }

  @override
  String get titleTrailers => 'Trailers & extras';

  @override
  String get titleTrailer => 'Trailer';

  @override
  String titleTrailerNumber(int number) {
    return 'Trailer $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked providers',
      one: '$asked provider',
    );
    return '$having of $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Searched $count providers',
      one: 'Searched $count provider',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count providers didn\'t answer',
      one: '$count provider didn\'t answer',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Searching your providers';

  @override
  String get titleMoreLikeThis => 'More like this';

  @override
  String get nuvioChooseEpisode => 'Choose an episode';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scrapers',
      one: '$count scraper',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'Search add-ons: S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count add-ons',
      one: '$count add-on',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sources',
      one: '$count source',
    );
    return '$_temp0, $others can\'t be saved';
  }

  @override
  String get titleTorrentsStay =>
      'Torrents play in the built-in player on this device.';

  @override
  String titleTorrentRefused(String player) {
    return 'The system didn\'t let SkyStream run behind $player, so this opened in the built-in player.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'This torrent has several videos, and $player can\'t ask which one, so it opened in the built-in player.';
  }

  @override
  String get sourcesByHand => 'Search manually';

  @override
  String get sourcesByHandHelp =>
      'Type a title or a TMDB ID. Only the Nuvio scrapers are asked again.';

  @override
  String get sourcesByHandField => 'Title or TMDB ID';

  @override
  String get sourcesByHandNeedsKey =>
      'Without a TMDB key only an ID works, such as tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'An IMDb ID needs a TMDB key. A TMDB ID works without one.';

  @override
  String get sourcesByHandIsFilm =>
      'That address is a movie\'s, and this is a series.';

  @override
  String get sourcesByHandIsSeries =>
      'That address is a series\', and this is a movie.';

  @override
  String get sourcesByHandFailed =>
      'TMDB couldn\'t be asked. An ID works all the same.';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB ID $id';
  }

  @override
  String get sourcesByHandReset => 'Reset';

  @override
  String sourcesSearchingFor(String title) {
    return 'Searching: $title';
  }

  @override
  String get titleFindStreams => 'Find sources';

  @override
  String get titleDirectLinks => 'More sources';

  @override
  String get titleDirectFromScrapers => 'Sources found by TMDB ID, best first.';

  @override
  String get titleDirectFromAddons => 'From your add-ons, best first.';

  @override
  String get titleDirectFromBoth =>
      'From your add-ons and scrapers, best first.';

  @override
  String get titleStreamsFromAddons => 'Sources from your enabled add-ons';

  @override
  String get titleNoAddonHasIt =>
      'None of your add-ons have sources for this title.';

  @override
  String get titleNoDirectNotLinked =>
      'This anime isn\'t linked to TMDB, so no more sources can be found.';

  @override
  String get titleNoDirectNeedsKey =>
      'The app has no TMDB key, so no more sources can be found.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB refused the key, so no more sources can be found.';

  @override
  String get titleNoDirectUnreachable =>
      'Couldn\'t reach TMDB, so no more sources can be found.';

  @override
  String get titleDetailRelease => 'Released';

  @override
  String get titleDetailAwards => 'Awards';

  @override
  String get titleDetailAddon => 'Add-on';

  @override
  String get titleDetailImdbId => 'IMDb ID';

  @override
  String get titleStatusRumored => 'Rumored';

  @override
  String get titleStatusPlanned => 'Planned';

  @override
  String get titleStatusInProduction => 'In production';

  @override
  String get titleStatusPostProduction => 'Post-production';

  @override
  String get titleStatusReleased => 'Released';

  @override
  String get titleStatusReturning => 'Returning series';

  @override
  String get titleStatusEnded => 'Ended';

  @override
  String get titleStatusPilot => 'Pilot';

  @override
  String get titleStatusNotReleased => 'Not out yet';

  @override
  String get titleStatusOnHiatus => 'On hiatus';

  @override
  String titleCreditDirector(String names) {
    return 'Director: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Creator: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Writer: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names and $count others',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'Download queued';

  @override
  String get downloadIsStarting => 'Download starting';

  @override
  String downloadIsRunning(String percent) {
    return 'Downloading $percent';
  }

  @override
  String get downloadIsPaused => 'Download paused';

  @override
  String get downloadIsWaiting => 'Download waiting';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString percent';
  }

  @override
  String get titleDetailWriter => 'Writer';

  @override
  String get titleProduction => 'Production';

  @override
  String titleTagline(String tagline) {
    return '“$tagline”';
  }

  @override
  String get titleSelectSource => 'Select source';

  @override
  String get titleDownloadChecking => 'Checking…';

  @override
  String get titleDownloadSizeUnknown => 'Size unknown';

  @override
  String get titleDownloadToUsual => 'Will be saved in your Downloads folder';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Will be saved in $folder';
  }

  @override
  String get titleDownloadToApp => 'Will be saved in SkyStream\'s own files';

  @override
  String get titleDownloadNone => 'None of these sources can be saved.';

  @override
  String get titleDownloadBegun => 'Download started';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Then $countString more episodes, each from a source like this one',
      one: 'Then $countString more episode, from a source like this one',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'First of $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Downloading $countString episodes',
      one: 'Downloading $countString episode',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadsBegunSome(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Only $countString of $totalString episodes could be added to your downloads.';
  }

  @override
  String get titleDownloadOpenSettings => 'Open settings';

  @override
  String get titleNoEpisodesNotLinked =>
      'This anime isn\'t linked to TMDB, so its episodes can\'t be listed.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'The app has no TMDB key, so the episodes can\'t be listed.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB refused the key, so the episodes can\'t be listed.';

  @override
  String get titleNoEpisodesUnreachable =>
      'Couldn\'t reach TMDB, so the episodes can\'t be listed.';

  @override
  String get titleCopyOutOfReach =>
      'Can\'t reach the downloaded copy. Is the card or drive connected?';

  @override
  String get titleSelectEpisode => 'Select episode';

  @override
  String get playerReasonLinkNotRenewed =>
      'the link has expired and couldn\'t be renewed';

  @override
  String get extFilesMissing => 'Its files are missing';

  @override
  String get extFaultEmpty => 'Enter an address or a code';

  @override
  String get extFaultEmptyAddress => 'Enter an address';

  @override
  String get extFaultBadAddress => 'That\'s neither a web address nor a code';

  @override
  String get extFaultNoAddress => 'That isn\'t a web address';

  @override
  String get extFaultUnknownCode =>
      'No repository has that code. Check how it\'s written.';

  @override
  String get extFaultCodeServiceBusy =>
      'The service that knows the codes is busy. Try again in a minute, or enter the repository\'s own address.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'That address shows a web page. An add-on\'s own address leads to a file, often manifest.json.',
      'other': 'That address shows a web page. A repository\'s own address leads to a file, often ending in .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'There is a file at that address, but it isn\'t an add-on',
      'other': 'There is a file at that address, but it isn\'t a repository',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Its file is damaged and can\'t be read. Only its owner can repair it.';

  @override
  String get extFaultChangedKind =>
      'This address holds something else than before. Remove it, then add it again.';

  @override
  String get extFollowAgain =>
      'This address holds one repository now, not a list of them. Stop following it, then add it again.';

  @override
  String get extFaultEmptyList => 'It lists nothing to install';

  @override
  String extFaultTooMany(String count) {
    return 'It lists more than this app can follow ($count at most)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Couldn\'t find $host. Check your connection and the address.',
      'other': 'Couldn\'t find that address. Check it, and your connection.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Couldn\'t connect to $host. Check your connection, or try later.',
      'other': 'Couldn\'t connect. Check your connection, or try later.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host takes too long to answer. Try again later.',
      'other': 'It takes too long to answer. Try again later.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'The connection to $host isn\'t safe. Check your device\'s date and time.',
      'other':
          'The connection isn\'t safe. Check your device\'s date and time.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason If GitHub is blocked where you are, turn on GitHub proxy.';
  }

  @override
  String get extFaultNotFound => 'There is nothing at that address';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host refuses to answer this app',
      'other': 'It refuses to answer this app',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host asks for a pause. Try again in a few minutes.',
      'other': 'It asks for a pause. Try again in a few minutes.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host has a problem right now (error $number). Try later.',
      'other': 'Its server has a problem right now (error $number). Try later.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'It\'s too large to load ($size at most)';
  }

  @override
  String get extFaultNoRoom =>
      'Your repositories are too large together. Remove one first.';

  @override
  String get extFaultBadDownload => 'The download is damaged';

  @override
  String get extFaultWrongPlugin =>
      'The download is another extension than the one listed, so it wasn\'t installed';

  @override
  String get extFaultNameClash =>
      'An installed extension uses the same folder name';

  @override
  String get extFaultReservedName =>
      'Its name belongs to this app, so it can\'t be installed';

  @override
  String get extFaultNoSpace => 'This device has no space left';

  @override
  String get extFaultMemory =>
      'It needs more memory than this device can give it';

  @override
  String get extFaultHung =>
      'It stopped answering twice. It gets another try when the app starts again.';

  @override
  String get extFaultLoadFailed => 'It can\'t be loaded';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'It can\'t be loaded: $words';
  }

  @override
  String get playerPipRowOn =>
      'A video also goes on in a small window when you leave the app';

  @override
  String get playerPictureInPicture => 'Picture-in-picture';

  @override
  String get playerInPictureInPicture => 'Playing in picture-in-picture';

  @override
  String get playerBringPictureBack => 'Bring the picture back';

  @override
  String playerSpokenLeft(String time, String length) {
    return '$time left of $length';
  }

  @override
  String get playerShowTimeLeft => 'Show time left';

  @override
  String get playerShowTimePlayed => 'Show time played';

  @override
  String get playerAutoplayNextTitle => 'Play next episode';

  @override
  String get playerAutoplayNextOn =>
      'The next episode starts by itself when one ends';

  @override
  String get playerAutoplayNextOff =>
      'The next episode is offered, and doesn\'t start by itself';

  @override
  String get settingsSkipFillerLine => 'Goes past filler and recaps in anime';

  @override
  String get playerBufferLength => 'Buffer length';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'Up to $minutes min';
  }

  @override
  String get playerBufferLengthNote =>
      'A longer buffer rides out a connection that comes and goes. Memory comes first: the better the picture, the fewer minutes fit.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'Up to $minutes min, HLS videos up to 2 min';
  }

  @override
  String get playerDecoder => 'Decoder';

  @override
  String get playerDecoderAutoLine => 'What suits this device';

  @override
  String get playerDecoderDeviceFirst => 'Device first';

  @override
  String get playerDecoderDeviceFirstLine =>
      'The app decodes what the device can\'t';

  @override
  String get playerDecoderAppFirst => 'App first';

  @override
  String get playerDecoderAppFirstLine =>
      'Try it when the picture is broken. It needs more power';

  @override
  String get playerDecoderDeviceOnly => 'Device only';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'What the device can\'t decode doesn\'t play';

  @override
  String get playerDecoderAppSound => 'Picture by the device, sound by the app';

  @override
  String get playerDecoderAppSoundLine =>
      'Try it when the sound is missing or breaks up';

  @override
  String get playerDecoderDeviceSound =>
      'Picture by the device, sound by the device first';

  @override
  String get playerDecoderDeviceSoundLine =>
      'The app decodes only sound that the device can\'t';

  @override
  String get playerDecoderSwitchOn =>
      'The graphics card decodes videos, which saves power';

  @override
  String get playerDecoderSwitchOff =>
      'The processor decodes videos. This can help when the picture is broken';

  @override
  String get playerNightMode => 'Night mode';

  @override
  String get playerNightModeLine =>
      'Makes quiet voices louder and loud scenes quieter';

  @override
  String get playerNightModeNotHls =>
      'Makes quiet voices louder and loud scenes quieter, but not in HLS videos';

  @override
  String get playerPassthrough => 'Audio passthrough';

  @override
  String get playerPassthroughAutoLine =>
      'The TV or receiver gets the original sound, such as Dolby, where it can play it';

  @override
  String get playerPassthroughOffLine =>
      'This device decodes the sound. Try it when you hear nothing';

  @override
  String get playerPassthroughNightMode => 'Not used while night mode is on';

  @override
  String get playerPassthroughAppSound =>
      'Not used while the app decodes the sound';

  @override
  String get playerAdvanced => 'Advanced';

  @override
  String get playerToneMapping => 'Tone mapping';

  @override
  String get playerToneMappingNote =>
      'How an HDR video looks on a screen without HDR. Try another one when films are too dark or too pale.';

  @override
  String get playerDeinterlace => 'Deinterlacing';

  @override
  String get playerDeinterlaceNote =>
      'Takes away the fine lines that TV recordings show when something moves.';

  @override
  String get playerBackgroundAudio => 'Keep playing in the background';

  @override
  String get playerBackgroundAudioLine =>
      'You hear a video when you open another app or turn the screen off';

  @override
  String get settingsCrashNotice => 'SkyStream closed unexpectedly.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'You can save a report under $settings, $section, $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Share report';

  @override
  String get settingsCrashNoticeSave => 'Save report…';

  @override
  String get settingsResetAlso =>
      'Downloads and your tracker and debrid sign-ins stay. Subtitle accounts and your own API keys go.';

  @override
  String get settingsResetConfirm => 'Reset';

  @override
  String get settingsResetClearing => 'Clearing…';

  @override
  String get settingsResetDone =>
      'Settings, bookmarks and history are cleared.';

  @override
  String get settingsResetRefused => 'Couldn\'t reset. Nothing was changed.';

  @override
  String get settingsResetNeedsRoom => 'It may need some free space.';

  @override
  String get settingsResetPartly => 'Not everything could be cleared.';

  @override
  String get settingsResetAgain =>
      'Restart SkyStream and try again. It may need some free space.';

  @override
  String get settingsFactoryStays =>
      'Finished downloads stay on this device, but SkyStream no longer lists them. SkyStream closes when it\'s done. Open it again to start fresh.';

  @override
  String get settingsFactorySure => 'I understand this can\'t be undone';

  @override
  String get settingsFactoryStopped =>
      'The reset stopped. Unfinished downloads may be gone, and everything else is as it was. Free some space and try again.';

  @override
  String get settingsFactoryDownloads =>
      'Unfinished downloads couldn\'t be deleted.';

  @override
  String get settingsFactoryDownloadsOff =>
      'Downloads work again once you restart SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'Your sign-ins couldn\'t be deleted: the system\'s password store is locked or isn\'t answering.';

  @override
  String get settingsFactoryRest => 'Delete the rest';

  @override
  String get settingsFactoryRefused =>
      'Android didn\'t let SkyStream delete its data. Its own settings page can: Storage, then Clear data.';

  @override
  String get settingsFactoryOpenSettings => 'Open app settings';

  @override
  String get settingsFactoryDone =>
      'Done. Open SkyStream again to start fresh.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream couldn\'t delete everything yet. Another app may still have a file open.';

  @override
  String get settingsResetOnly => 'Reset settings';

  @override
  String get settingsResetOnlyLine =>
      'Your settings go back to their defaults, and sign-ins saved with them are removed. Everything else stays.';

  @override
  String get settingsSearch => 'Search settings';

  @override
  String get settingsLogs => 'Logs';

  @override
  String get settingsLogsNote =>
      'What the app did lately, the newest first. A report has this too, with recent crashes and what device it is. Titles, sites and folder names may be in it; passwords and keys are taken out.';

  @override
  String get settingsLogsEmpty => 'Nothing has been logged yet.';

  @override
  String get settingsReportSaveAs => 'Save…';

  @override
  String get settingsReportSave => 'Save report';

  @override
  String get settingsReportSaveLine => 'As a text file in Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Saved as $file';
  }

  @override
  String get settingsReportFailed => 'Couldn\'t write the report.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream may not write files here. Allow it in the device\'s settings.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count licences',
      one: '$count licence',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Powered by Flutter';

  @override
  String get settingsLicencesUnread => 'The licences couldn\'t be read.';

  @override
  String get settingsStorage => 'Storage & reset';

  @override
  String get settingsCacheNotCleared =>
      'Some of the cache couldn\'t be cleared.';

  @override
  String updateYouHave(String version) {
    return 'You have $version';
  }

  @override
  String get updateWhatsNew => 'What\'s new';

  @override
  String get updateHide => 'Hide';

  @override
  String get updateHideLine => 'Back hides this. The download goes on.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version is ready to install.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Install it under $settings, $about.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream isn\'t allowed to install apps yet. Allow it, then try again.';

  @override
  String get updateNotOpened => 'The installer didn\'t open. Try again.';

  @override
  String get updateGone => 'The downloaded file is gone. Download it again.';

  @override
  String get updateStopped => 'The download stopped. Try again.';

  @override
  String get updateNoNetwork =>
      'The update couldn\'t be downloaded: no network.';

  @override
  String get updateDamaged => 'The file came damaged. Try again.';

  @override
  String updateNoRoom(String size) {
    return 'There isn\'t enough room: the update needs $size.';
  }

  @override
  String get updateNoFile => 'This release has no file for your device.';

  @override
  String get updateOpenPage => 'Open release page';

  @override
  String updateUpToDate(String when) {
    return 'Up to date · checked $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version is available';
  }

  @override
  String updateComing(String percent) {
    return 'Downloading · $percent';
  }

  @override
  String get updateReadyLine => 'Ready to install';

  @override
  String get updateChecking => 'Checking…';

  @override
  String get updateNeverChecked => 'Not checked yet';

  @override
  String get updateCheckNoNetwork => 'Couldn\'t check: no network';

  @override
  String get updateCheckNoAnswer => 'Couldn\'t check: GitHub didn\'t answer';

  @override
  String get updateCheckTooMany =>
      'Couldn\'t check: too many requests. Try again later.';

  @override
  String get updateCheckUnread =>
      'Couldn\'t check: GitHub\'s answer couldn\'t be read';

  @override
  String get providersAllOff => 'Your providers are switched off';

  @override
  String get providersAllOffBody => 'Switch one on under Extensions.';

  @override
  String get playerKeepRunningChannel => 'Torrents in another player';

  @override
  String get playerKeepRunningTitle => 'SkyStream keeps running';

  @override
  String get playerKeepRunningText =>
      'The other player gets its video from here. Stop ends it there too.';

  @override
  String get playerKeepRunningStop => 'Stop';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'This is a $system add-on. Add it under $page.',
      'other': 'This is a $system repository. Add it under $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Checking…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Checking $done of $total repositories…',
      one: 'Checking $total repository…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Updating $count providers…',
      one: 'Updating $count provider…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Offline · installed providers still work';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count need attention',
      one: '$count needs attention',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Couldn\'t check $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Couldn\'t check $count repositories',
      one: 'Couldn\'t check $count repository',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return '$count updated';
  }

  @override
  String get extHubUpToDate => 'Up to date';

  @override
  String get extHubAutomatic => 'Providers update automatically';

  @override
  String get extNotChecked => 'Not checked yet';

  @override
  String extChecked(String when) {
    return 'checked $when';
  }

  @override
  String get extAgoNow => 'just now';

  @override
  String extAgoMinutes(int count) {
    return '$count min ago';
  }

  @override
  String extAgoHours(int count) {
    return '$count h ago';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: '$count day ago',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Installing…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Updating to $version…';
  }

  @override
  String get extRowUpdating => 'Updating…';

  @override
  String get extRowRemoving => 'Removing…';

  @override
  String get extRowLoading => 'Loading…';

  @override
  String get extRowInstallFailed => 'Couldn\'t install';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Update to $version failed';
  }

  @override
  String get extRowUpdateFailed => 'Update failed';

  @override
  String get extRowRemoveFailed => 'Couldn\'t remove';

  @override
  String extRowUpdatedTo(String version) {
    return 'Updated to $version';
  }

  @override
  String get extRowUpdated => 'Updated';

  @override
  String get extRowRemoved => 'Removed';

  @override
  String extRowNewer(String version) {
    return 'Version $version is available';
  }

  @override
  String extCheckRunning(String host) {
    return 'Checking $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'Couldn\'t reach $host';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host blocks this app';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host leads to another site';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host still wants its check';
  }

  @override
  String get extCheckOutdated => 'Needs a newer Android System WebView';

  @override
  String extCheckRefused(String host) {
    return '$host still refuses this app';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host keeps asking for a check';
  }

  @override
  String get extInstallCopy => 'Install this copy';

  @override
  String extInstallNamed(String name) {
    return 'Install $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Install this copy of $name';
  }

  @override
  String get extNotInAnyRepository => 'Not in any repository';

  @override
  String get extBadgeDown => 'Down';

  @override
  String get extBadgeSlow => 'Slow';

  @override
  String get extBadgeBeta => 'Beta';

  @override
  String get extBadgeNew => 'New';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString providers',
      one: '$countString provider',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString installed';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString new';
  }

  @override
  String get extRepoEmpty => 'Lists nothing';

  @override
  String get extRepoFailed => 'Couldn\'t load';

  @override
  String extRepoFrom(String name) {
    return 'From $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Follows $countString repositories',
      one: 'Follows $countString repository',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'In repositories';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Search $countString providers',
      one: 'Search $countString provider',
      zero: 'Search providers',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'No provider matches “$query”';
  }

  @override
  String get extNothingInstalled =>
      'Nothing installed yet. Open a repository below to install providers.';

  @override
  String get extFirstRunTitle => 'Add a repository to get providers';

  @override
  String get extFirstRunBody =>
      'Repositories list the providers you can install. Paste an address or type a code.';

  @override
  String get extAddRepository => 'Add repository';

  @override
  String get refreshRepository => 'Refresh';

  @override
  String extensionSystemOff(String system) {
    return '$system is switched off';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Settings · version $version';
  }

  @override
  String get extFormProviders => 'Providers';

  @override
  String get extFormNoneOn => 'None of its providers is on';

  @override
  String get extFormAddress => 'Website address';

  @override
  String get extFormAddressOwn => 'The extension\'s own';

  @override
  String get extFormAddressOther => 'Another address…';

  @override
  String get extFormNothing => 'There is nothing to set here.';

  @override
  String get extFormSwitchOn => 'Switch it on to see all its settings.';

  @override
  String get extFormNotRunning => 'It isn\'t running right now';

  @override
  String get extFormReading => 'Reading its settings…';

  @override
  String extFormMissing(String reason) {
    return 'Some of its settings may be missing: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Discard your changes?';

  @override
  String get extFormDiscard => 'Discard';

  @override
  String get extFormKeepEditing => 'Keep editing';

  @override
  String get extFormNotSaved =>
      'Couldn\'t save. What you changed is still here. Try again.';

  @override
  String get extFormNoRoom =>
      'Couldn\'t save: this device is out of space. What you changed is still here. Free some space, then save again.';

  @override
  String get extFormSaved => 'Settings saved';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$off of $all providers are off',
      one: '$off of $all providers is off',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'This installs version $version from $repoName in place of the copy you have, and from then on its updates come from $repoName only.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'What you set in it, passwords too, stays with the copy you have now, and comes back if you go back. The new copy starts from scratch. Install it only if you trust $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Go on from $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Go on from $time, where you stopped on another device';
  }

  @override
  String extInstallFrom(String name) {
    return 'Install from $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Updates from';

  @override
  String get extDetailAlsoIn => 'Also in';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version ($newer available)';
  }

  @override
  String get extDetailAuthors => 'Authors';

  @override
  String get extDetailLanguages => 'Languages';

  @override
  String get extDetailTypes => 'Types';

  @override
  String get extDetailSize => 'Size';

  @override
  String get extDetailPackage => 'Package id';

  @override
  String get extDetailUnlisted => 'It keeps working, but gets no more updates';

  @override
  String extDetailUndo(String name) {
    return 'Install it again from $name to undo that';
  }

  @override
  String extRemoveBody(String name) {
    return 'Bookmarks from $name stay. What you set in it, passwords too, stays on this device until you delete it.';
  }

  @override
  String get extForget => 'Delete its settings';

  @override
  String extForgetTitle(String name) {
    return 'Delete the settings of $name?';
  }

  @override
  String get extForgetBody =>
      'Everything it kept on this device goes, passwords too. If you install it again, it starts from scratch.';

  @override
  String extForgotten(String name) {
    return 'Deleted the settings of $name';
  }

  @override
  String extToastInstalled(String name) {
    return 'Installed $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'Updated $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Couldn\'t install $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Couldn\'t update $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Couldn\'t remove $name';
  }

  @override
  String extRemoveRepoGoes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Removes the repository and the $countString providers installed from it.',
      one:
          'Removes the repository and the $countString provider installed from it.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Removes the repository.';

  @override
  String get extRemoveRepoNothing => 'Nothing is installed from it.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString providers stay and get their updates from $name.',
      one: '$countString provider stays and gets its updates from $name.',
    );
    return '$_temp0';
  }

  @override
  String extRemoveRepoStays(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString providers stay, but get no more updates.',
      one: '$countString provider stays, but gets no more updates.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'The settings, passwords too, stay on this device.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'Stops following $name.';
  }

  @override
  String get extRemoveRepoChanged => 'Something has changed meanwhile.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'This installs version $version from $repoName, and from then on its updates come from $repoName only.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'What the removed copy left on this device, passwords too, stays its own, and the new copy can\'t read it. Install it only if you trust $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Plays torrents through your debrid service, as direct links.';

  @override
  String get debridNotPremium => 'Not a premium account';

  @override
  String debridCodeRefused(String service) {
    return '$service doesn\'t accept the code any more';
  }

  @override
  String get debridCodeUnread => 'The saved code can\'t be read right now';

  @override
  String get debridStoreUnread =>
      'The protected storage can\'t be read right now';

  @override
  String get debridService => 'Service';

  @override
  String get debridCode => 'Code';

  @override
  String get debridShowCode => 'Show code';

  @override
  String debridCodeFrom(String page) {
    return 'Copy it from $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Enter your code from $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Enter your code from $service. A saved one can\'t be read right now.';
  }

  @override
  String get debridCodeSaved => 'A code is saved.';

  @override
  String get debridReplace => 'Replace';

  @override
  String debridCodeWrong(String service) {
    return '$service says this code is wrong. Copy it again from your account page.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service didn\'t answer in time.';
  }

  @override
  String get debridOffline => 'You seem to be offline.';

  @override
  String debridTrouble(String service) {
    return '$service has trouble right now.';
  }

  @override
  String debridTooMany(String service) {
    return '$service got too many requests. Wait a minute.';
  }

  @override
  String debridBlocked(String service) {
    return '$service refuses this network. A VPN or your provider can be the reason.';
  }

  @override
  String debridLocked(String service) {
    return '$service has locked this account.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service says: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service gave an answer SkyStream can\'t read. Try again later.';
  }

  @override
  String get debridNotSaved => 'The code couldn\'t be saved. Is the disk full?';

  @override
  String get debridNotDeleted =>
      'The code couldn\'t be deleted. Is the disk full?';

  @override
  String get debridCodeUnreadNote =>
      'The saved code can\'t be read right now. Debrid is off until it can.';

  @override
  String get debridStoreUnreadNote =>
      'The protected storage can\'t be read right now. A code that is saved in it doesn\'t work until it can.';

  @override
  String get debridDisconnectBody =>
      'The saved code is deleted. To connect again, you need to enter it again.';

  @override
  String get libraryReasonDebridSignIn => 'Sign in to your debrid service';

  @override
  String get libraryReasonDebridAccount =>
      'Your debrid account takes no more right now';

  @override
  String get libraryReasonDebridFetch =>
      'Your debrid service couldn\'t fetch this';

  @override
  String get libraryDebridFetches => 'Your debrid service is fetching this';

  @override
  String get libraryNoticeOpen => 'Open SkyStream to go on.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString downloads',
      one: '$countString download',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count downloads finished',
      one: '$count download finished',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count downloads stopped',
      one: '$count download stopped',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'Waiting until this device has more memory free';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Install all ($countString)';
  }

  @override
  String get extAllInstalled => 'All installed';

  @override
  String get extStop => 'Stop';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Installing $atString of $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString failed';
  }

  @override
  String get extInstallStopped => 'Stopped';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString come from another repository',
      one: '$countString comes from another repository',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Installed from $name';
  }

  @override
  String get extStopFollowing => 'Stop following';

  @override
  String extStopFollowingAsk(String name) {
    return 'Stop following $name?';
  }

  @override
  String get extStopFollowingBody =>
      'The repositories it brought stay, with their extensions. New ones it lists are no longer added.';

  @override
  String get extCollectionBrought => 'Brought these repositories';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more that it lists aren\'t here.',
      one: '$count more that it lists isn\'t here.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone => 'None of its repositories is here.';

  @override
  String get extAddHelp => 'Paste an address, or type a code.';

  @override
  String get extAddField => 'Repository address or code';

  @override
  String get extAddPaste => 'Paste';

  @override
  String get extAddNothingToPaste => 'There is no text to paste';

  @override
  String get extAddAdd => 'Add';

  @override
  String get extAddAdding => 'Adding…';

  @override
  String extAddReading(int done, int total) {
    return '$done of $total repositories…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Open $page';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'Added $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'Added $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Added $count repositories from $name',
      one: 'Added $count repository from $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return 'Added $count of $total repositories from $name';
  }

  @override
  String extAddAlready(String name) {
    return 'Already added · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Settings, needs attention';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Updated $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Updated $first and $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count providers updated',
      one: '$count provider updated',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'New provider: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'New providers: $first and $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new providers',
      one: '$count new provider',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions updated',
      one: '$count extension updated',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'New extension: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'New extensions: $first and $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new extensions',
      one: '$count new extension',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'It isn\'t known which repository its settings are for, so the new copy may read them, passwords too. Install it only if you trust $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'What you set in it, passwords too, was for the copy from $repoName, so the new copy gets it. Install it only if you trust $repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'What you set in it, passwords too, is kept for the copy from $source. The new copy can\'t read it. Install it only if you trust $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'What you set in it, passwords too, stays with the copy you have now. The new copy gets back what you set when it was from $repoName. Install it only if you trust $repoName.';
  }

  @override
  String extKeptFrom(String source) {
    return 'Its settings from $source are kept. This copy can\'t read them.';
  }

  @override
  String get extKeptOld =>
      'Earlier settings of it are kept, but it isn\'t known which repository they are for. This copy can\'t read them.';

  @override
  String get extKeptUse => 'Use them here';

  @override
  String extKeptUseFrom(String source) {
    return 'Use its settings from $source';
  }

  @override
  String get extKeptUseOld => 'Use its earlier settings';

  @override
  String extKeptTitle(String name) {
    return 'Use these settings of $name here?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'This copy of $name can then read what you set for $source, passwords too, and what you set in this copy goes. Do it only if you trust $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'It isn\'t known which repository these settings are for. This copy of $name can read them then, passwords too, and what you set in this copy goes. Do it only if you trust $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name uses them now';
  }

  @override
  String get titleChannelDetails => 'Channel details';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Now in $quality. $better is too heavy for this device.';
  }

  @override
  String get titleDownloadByDebrid => 'Your debrid service fetches this';

  @override
  String get titleDownloadAllByDebrid =>
      'Your debrid service fetches these episodes';

  @override
  String titleDebridRefused(String service) {
    return '$service refuses the code';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Enter it again under $settings, $accounts, $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Updates now come from $name';
  }

  @override
  String get extAboutProvider => 'About this provider';

  @override
  String extHubPaused(String system) {
    return 'Updates pause while $system is off';
  }

  @override
  String get extNuvioSwitch => 'Nuvio scrapers';

  @override
  String get extNuvioOn =>
      'Find sources for films and series beside your other extensions.';

  @override
  String get extNuvioOff =>
      'Off: no scraper is asked for sources. Nothing is removed.';

  @override
  String get extLeftForgetOne => 'Delete its settings';

  @override
  String get extLeftForget => 'Delete their settings';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString providers left settings behind',
      one: '$countString provider left settings behind',
    );
    return '$_temp0';
  }

  @override
  String extLeftRow(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString left settings behind',
      one: '$countString left settings behind',
    );
    return '$_temp0';
  }

  @override
  String extLeftTitle(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete the settings of $countString providers?',
      one: 'Delete the settings of $countString provider?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => 'Passwords go too. This can\'t be undone.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Deleted the settings of $countString providers',
      one: 'Deleted the settings of $countString provider',
    );
    return '$_temp0';
  }

  @override
  String extLeftFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Couldn\'t delete the settings of $countString providers',
      one: 'Couldn\'t delete the settings of $countString provider',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'There are no settings left to delete';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Updating $countString extensions…',
      one: 'Updating $countString extension…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions =>
      'Offline · installed extensions still work';

  @override
  String get extHubAutomaticExtensions => 'Extensions update automatically';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString extensions',
      one: '$countString extension',
    );
    return '$_temp0';
  }

  @override
  String extSearchHintExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Search $countString extensions',
      one: 'Search $countString extension',
      zero: 'Search extensions',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'No extension matches “$query”';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Nothing installed yet. Open a repository below to install extensions.';

  @override
  String get extFirstRunExtensionsTitle => 'Add a repository to get extensions';

  @override
  String get extFirstRunExtensionsBody =>
      'Repositories list the extensions you can install. Paste an address or type a code.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Removes the repository and the $countString extensions installed from it.',
      one:
          'Removes the repository and the $countString extension installed from it.',
    );
    return '$_temp0';
  }

  @override
  String extRemoveRepoStaysExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString extensions stay, but get no more updates.',
      one: '$countString extension stays, but gets no more updates.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'About this extension';

  @override
  String get extAboutScraper => 'About this scraper';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Bookmarks from $name stay.';
  }

  @override
  String get extAddHelpLink =>
      'Paste an address or a cloudstreamrepo:// link, or type a code.';

  @override
  String get extAddsRepositories => 'Adds repositories';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names and $countString more';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'Version $version is ready. It installs when $system is on.';
  }

  @override
  String extAddedBy(String name) {
    return 'Added by $name';
  }

  @override
  String extOpenSite(String host) {
    return 'Open $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Support ($countString)';
  }

  @override
  String get extWindowOpening => 'Opening settings…';

  @override
  String get extWindowOpeningMessages => 'Opening messages…';

  @override
  String get extWindowNone => 'It has no settings window any more';

  @override
  String get extWindowNoMessages => 'No messages any more';

  @override
  String get extWindowNotOpened => 'Its window couldn\'t be opened';

  @override
  String get extWindowApplying => 'Applying settings…';

  @override
  String get extWindowApplied => 'Settings applied';

  @override
  String get extWindowNotApplied => 'Saved, but it doesn\'t load now';

  @override
  String get extWindowStopped => 'Its window stopped';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'This device has little memory and uses only one';

  @override
  String get extFormPassword => 'A password is saved';

  @override
  String get extFormPasswordShut =>
      'A password is saved, but it can\'t be read right now';

  @override
  String get extFormPasswordLost =>
      'The saved password can\'t be read any more';

  @override
  String get extFormPasswordReplace => 'Replace';

  @override
  String get extFormPasswordRemove => 'Remove';

  @override
  String get extFormPasswordGoes => 'It goes when you save';

  @override
  String get extFormPasswordEmpty => 'Leave it empty to keep the saved one.';

  @override
  String get extFormNoNumber => 'This isn\'t a number';

  @override
  String get extFormNotChosen => 'Not chosen';

  @override
  String get extFormDefaults => 'Use the defaults';

  @override
  String get extFormShut =>
      'The saved password can\'t be read right now, because this device\'s protected storage isn\'t answering. Until it can, this scraper doesn\'t run.';

  @override
  String get extFormLost =>
      'Some of its saved settings can\'t be read on this device any more. This scraper doesn\'t run until you enter them again and save.';

  @override
  String get extFormKeyShut =>
      'Couldn\'t save: this device\'s protected storage isn\'t answering. What you changed is still here. Try again, or save anyway: then you have to enter all the other passwords you saved for scrapers again.';

  @override
  String get extFormUnread =>
      'Its saved settings can\'t be read right now. They are kept.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. Its saved settings are kept.';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers',
      one: '$countString scraper',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString on';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString removed';
  }

  @override
  String get extNotCheckedNow => 'not checked';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Search $countString scrapers',
      one: 'Search $countString scraper',
      zero: 'Search scrapers',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'No scraper matches “$query”';
  }

  @override
  String get extNothingOn =>
      'No scraper is on. Open a repository below to switch some on.';

  @override
  String get extFirstRunScrapersTitle => 'Add a repository to get scrapers';

  @override
  String get extFirstRunScrapersBody =>
      'Repositories list the scrapers you can switch on. Paste the address of one.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Updating $countString scrapers…',
      one: 'Updating $countString scraper…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers =>
      'Offline · your scrapers stay as they are';

  @override
  String get extHubAutomaticScrapers => 'Scrapers update automatically';

  @override
  String get extTest => 'Test';

  @override
  String get extTesting => 'Testing…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString sources',
      one: '$countString source',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'up to ${height}p';
  }

  @override
  String get extTestNone => 'No sources for the test title';

  @override
  String get extTestNoneWhy =>
      'A scraper for a small or regional site may simply not have it';

  @override
  String get extTestFailed => 'The test failed';

  @override
  String extTestFailedWhy(String reason) {
    return 'The test failed: $reason';
  }

  @override
  String get extPasswordMissing => 'Its password is missing';

  @override
  String get extPasswordMissingWhy =>
      'This device can\'t read the one that was saved. Enter it again in its settings.';

  @override
  String extLeftOut(String name) {
    return 'Can\'t run beside $name';
  }

  @override
  String get extLeftOutWhy =>
      'Only one of the two can be on. To use this one, the other has to be off';

  @override
  String get extBadgeOffByDefault => 'Off by default';

  @override
  String get extBadgeLimited => 'Limited';

  @override
  String get extBadgeNotHere => 'Not for this device';

  @override
  String get extMarkOffByDefault =>
      'Its maker leaves it off until you switch it on';

  @override
  String get extMarkLimited => 'Its maker says that it finds few sources';

  @override
  String get extMarkNotHere =>
      'Its maker made it for other kinds of devices, so it can\'t be switched on here';

  @override
  String get extDetailFormats => 'Formats';

  @override
  String get extTurnAllOn => 'Turn all on';

  @override
  String get extTurnAllOff => 'Turn all off';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers switched on',
      one: '$countString scraper switched on',
      zero: 'All were on already',
    );
    return '$_temp0';
  }

  @override
  String extTurnedOff(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers switched off',
      one: '$countString scraper switched off',
      zero: 'All were off already',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Its scrapers leave this device, with their settings and passwords. Settings that a scraper of another repository uses too stay.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString of its scrapers are on.',
      one: '$countString of its scrapers is on.',
      zero: 'None of its scrapers is on.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Paste the address of a Nuvio repository\'s manifest.';

  @override
  String get extAddFieldAddress => 'Repository address';

  @override
  String get libraryFolderLost =>
      'Will be saved in SkyStream\'s own files. The app can\'t use your earlier download folder any more.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Couldn\'t bring over your settings.',
      'secrets': 'Couldn\'t bring over your sign-ins.',
      'history': 'Couldn\'t bring over your watch history.',
      'library': 'Couldn\'t bring over your bookmarks.',
      'downloads': 'Couldn\'t bring over your downloads.',
      'extensionData': 'Couldn\'t bring over what your extensions had saved.',
      'extensions': 'Couldn\'t bring over your extensions.',
      'other': 'Couldn\'t bring over part of your library.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Try again, or skip this part. It stays on this device.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'It stopped at your settings.',
      'secrets': 'It stopped at your sign-ins.',
      'history': 'It stopped at your watch history.',
      'library': 'It stopped at your bookmarks.',
      'downloads': 'It stopped at your downloads.',
      'extensionData': 'It stopped at what your extensions had saved.',
      'extensions': 'It stopped at your extensions.',
      'other': 'It stopped at part of your library.',
    });
    return '$_temp0 Try again, or skip this part. It stays on this device.';
  }

  @override
  String get migrationStoppedAgain =>
      'Try again, or skip the rest. It stays on this device.';

  @override
  String get migrationNoRoom => 'There\'s no room left on this device.';

  @override
  String get migrationNoRoomHint =>
      'Free some space, then try again. Or open SkyStream now: it tries again the next time it starts.';

  @override
  String get migrationNoRoomOnly => 'Free some space, then try again.';

  @override
  String get migrationNotRead => 'Updating your library didn\'t finish.';

  @override
  String get migrationNotReadHint =>
      'Try again. Or open SkyStream now: it tries again the next time it starts.';

  @override
  String get migrationTryAgain => 'Try again';

  @override
  String get migrationContinue => 'Skip this part';

  @override
  String get migrationContinueRest => 'Skip the rest';

  @override
  String get migrationNotNow => 'Not now';

  @override
  String get importNewsTitle => 'Not everything came over from the old version';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Settings',
      'secrets': 'Sign-ins',
      'history': 'Watch history',
      'library': 'Bookmarks',
      'downloads': 'Downloads',
      'extensionData': 'What extensions had saved',
      'extensions': 'Extensions',
      'other': 'Part of your library',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'The old version\'s data is still on this device. Try again now, or later under $settings, $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions have to be installed again',
      one: '$count extension has to be installed again',
    );
    return '$_temp0, under $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'If you were signed in to trackers, sign in again under $settings, $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Your extensions have no page for Home. Find titles in Explore or with Search.';

  @override
  String get extAddonsTitle => 'Your add-ons';

  @override
  String get extAddonsOrder =>
      'Asked in this order. A title\'s details come from the first one that has them.';

  @override
  String get extAddonsNone =>
      'No add-ons yet. Add one by its address, or pick one below.';

  @override
  String get extAddonLink => 'Add-on link';

  @override
  String get extAddonHelp =>
      'Paste an add-on\'s address or its stremio:// link. After setting one up on its website, copy the link behind its Install button.';

  @override
  String get extAddonCatalogs => 'Catalogs';

  @override
  String extAddonAnswered(String when) {
    return 'Answered $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Didn\'t answer $when: $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Not set up';

  @override
  String get extAddonOffHelps =>
      'Off. Still gives details and search to other add-ons.';

  @override
  String get extAddonSetUp => 'Set up';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Set up $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Set it up on a phone or computer at $host, then add the link it gives you.';
  }

  @override
  String get extAddonConfigure => 'Configure in browser';

  @override
  String get extAddonAgain => 'Add again';

  @override
  String extAddonAgainNamed(String name) {
    return 'Add $name again';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Priority $place of $count';
  }

  @override
  String get extAddonMoveUp => 'Move up';

  @override
  String get extAddonMoveDown => 'Move down';

  @override
  String get extAddonCheck => 'Check this add-on';

  @override
  String get extAddonHelps => 'Help other add-ons';

  @override
  String get extAddonHelpsLine =>
      'Gives details and search where other add-ons have none. Without it, some titles won\'t open.';

  @override
  String get extAddonRemoveBody =>
      'Its catalogs and sources go. Titles you saved from it stay, and open if another add-on has them.';

  @override
  String get extAddonRemoveHelps =>
      'It still gives details and search to other add-ons.';

  @override
  String extAddonReplaced(String name) {
    return 'Updated $name. The new setup replaced the old one.';
  }

  @override
  String get extAddonServer => 'Server';

  @override
  String get extAddonGives => 'What it gives';

  @override
  String get extAddonAbout => 'About this add-on';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Search $count add-ons',
      one: 'Search $count add-on',
      zero: 'Search for an add-on',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'No add-on matches “$query”';
  }

  @override
  String get extAboutCinemeta =>
      'Stremio\'s own lists of movies and series, with their details';

  @override
  String get extAboutOpenSubtitles => 'Subtitles in many languages';

  @override
  String get extDiscoverTitle => 'Discover';

  @override
  String extDiscoverFailed(String reason) {
    return 'Discover didn\'t load: $reason';
  }

  @override
  String get extDiscoverEmpty => 'Stremio\'s list is empty right now.';

  @override
  String get extDiscoverOffline =>
      'You\'re offline. Try again when you\'re connected.';

  @override
  String get extDiscoverUnread =>
      'Stremio\'s list couldn\'t be read. Try again later.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Checking $done of $total add-ons…',
      one: 'Checking $total add-on…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Offline · add-ons need a connection';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Couldn\'t check $count add-ons',
      one: 'Couldn\'t check $count add-on',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Add-ons update automatically';

  @override
  String get extUpdateWebView => 'Update WebView';

  @override
  String get libraryAllDownloads => 'All downloads';

  @override
  String extHomeShows(String name) {
    return 'Home now shows $name';
  }

  @override
  String get extAddonOnExplore => 'Its catalogs are in Explore';

  @override
  String get extensionPageAsks => 'A web page';

  @override
  String get extListInstalled => 'All installed';

  @override
  String get extReposInUse => 'In use';

  @override
  String get extReposMore => 'More repositories';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Search $countString repositories',
      one: 'Search $countString repository',
    );
    return '$_temp0';
  }

  @override
  String extInstalledOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$countString of $totalString installed';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$countString of $totalString on';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service doesn\'t accept your key. Enter it again under $settings, $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service doesn\'t accept your name or password. Enter them again under $settings, $accounts.';
  }

  @override
  String get extReposFollowed => 'Followed lists';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Now in $quality. The connection is too slow for $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Now from $source. $before came too slowly.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'This source comes too slowly. Others: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Play on $name';
  }

  @override
  String playOnSent(String name) {
    return 'Sent to $name';
  }

  @override
  String playOnNotReached(String name) {
    return '$name doesn\'t answer. Open SkyStream there; both have to be on the same Wi-Fi.';
  }

  @override
  String playOnRefused(String name) {
    return '$name couldn\'t open this title.';
  }

  @override
  String get phoneRemote => 'Phone remote';

  @override
  String get phoneRemoteLineHere => 'Use a phone to control SkyStream here';

  @override
  String get phoneRemoteLinePhone => 'Control SkyStream on your TV or computer';

  @override
  String get remoteAllow => 'Let phones control SkyStream';

  @override
  String get remoteAllowLine => 'Over your home network, without the internet';

  @override
  String get remoteStepNetwork => 'Connect the phone to the same home network.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'On the phone, open SkyStream, then $settings, $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Choose $name there and type this code:';
  }

  @override
  String get remoteScan => 'Or scan this with the phone\'s camera.';

  @override
  String get remoteQrCode => 'QR code that connects a phone';

  @override
  String remoteAddressHere(String address) {
    return 'The phone doesn\'t find it? Type this address there: $address';
  }

  @override
  String get remoteCodeSpent => 'Too many wrong codes came in.';

  @override
  String get remotePhones => 'Phones';

  @override
  String get remotePhoneUnnamed => 'A phone';

  @override
  String get remoteForgetPhone =>
      'It can\'t control SkyStream here until you connect it again.';

  @override
  String get remoteForgetDevice =>
      'This phone can\'t control it until you connect them again.';

  @override
  String get remoteNotSeen =>
      'Phones can\'t find this device by themselves. Type its address on the phone.';

  @override
  String get remoteNotAllowed =>
      'SkyStream isn\'t allowed to find devices on your network. Allow it in this device\'s settings, under Local Network.';

  @override
  String get remoteNotOpened => 'The remote couldn\'t be switched on.';

  @override
  String get remoteNoNetwork => 'This device isn\'t on a home network.';

  @override
  String get remoteWindows =>
      'No phone gets through? Set this network to private in Windows. If that isn\'t enough, an administrator has to allow SkyStream in the firewall.';

  @override
  String get remoteYourDevices => 'Your devices';

  @override
  String get remoteNearby => 'On this network';

  @override
  String get remoteLooking => 'Looking for TVs and computers…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'On the TV or computer, open SkyStream, then $settings, $page, and switch it on. Both have to be on the same Wi-Fi. Networks that keep devices apart, as in hotels, don\'t work.';
  }

  @override
  String get remoteTypeAddress => 'Type an address';

  @override
  String get remoteTypeAddressLine =>
      'It stands on the TV or computer, under the code';

  @override
  String get remoteAddress => 'Address';

  @override
  String get remoteAddressWrong => 'That isn\'t an address on a home network';

  @override
  String get remoteNobodyThere => 'SkyStream doesn\'t answer at this address';

  @override
  String remoteCodeHelp(String name) {
    return 'Type the six digits that $name shows.';
  }

  @override
  String get remoteConnect => 'Connect';

  @override
  String remoteInvite(String name) {
    return 'Connect this phone to $name?';
  }

  @override
  String get remoteInviteBody => 'It can then control SkyStream there.';

  @override
  String remoteInviteKnown(String name) {
    return '$name is already connected. Connect it again only if you just scanned the code on its screen.';
  }

  @override
  String get remoteWrongCode =>
      'That code is wrong. Look at the screen and type it again.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '$name shows no code now. Open $settings, $page there.';
  }

  @override
  String remoteBusy(String name) {
    return '$name is busy with another phone. Try again in a moment.';
  }

  @override
  String remoteForgotten(String name) {
    return '$name doesn\'t know this phone any more. Connect it again.';
  }

  @override
  String remoteVersions(String name) {
    return 'Update SkyStream on this phone and on $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Connecting to $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Playing on $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Looking for $title…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'None of your extensions has $title.';
  }

  @override
  String get remoteButtons => 'Buttons';

  @override
  String get remoteKeyboard => 'Keyboard';

  @override
  String remoteTypeOn(String name) {
    return 'Type on $name';
  }

  @override
  String get remoteTypeHidden => 'What stands there already isn\'t shown here.';

  @override
  String get remoteUp => 'Up';

  @override
  String get remoteDown => 'Down';

  @override
  String get profiles => 'Profiles';

  @override
  String get profilesLine => 'Everyone with their own history and bookmarks';

  @override
  String get profilesNote =>
      'Every profile has its own history, bookmarks and tracker accounts.';

  @override
  String get profilesSwitch =>
      'To switch, press the picture at the top of Home.';

  @override
  String get profileSwitch => 'Switch profile';

  @override
  String get profileWho => 'Who\'s watching?';

  @override
  String get profileAdd => 'Add profile';

  @override
  String get profilesEdit => 'Edit profiles';

  @override
  String get profileEdit => 'Edit profile';

  @override
  String get profileFirst => 'Profile 1';

  @override
  String profileLocked(String name) {
    return '$name, asks for a PIN';
  }

  @override
  String get profileName => 'Name';

  @override
  String get profileNameNeeded => 'Type a name';

  @override
  String profileNameLong(int count) {
    return 'At most $count characters';
  }

  @override
  String profilesFull(int count) {
    return 'There is room for $count profiles on this device';
  }

  @override
  String get profilePin => 'PIN';

  @override
  String get profilePinAsked => 'Asked when this profile opens';

  @override
  String get profilePinChange => 'Change PIN';

  @override
  String profilePinOf(String name) {
    return 'PIN for $name';
  }

  @override
  String get profilePinChoose => 'Choose a PIN';

  @override
  String get profilePinAgain => 'Type it once more';

  @override
  String get profilePinDiffers =>
      'The two PINs are not the same. Choose again.';

  @override
  String get profilePinNote => 'Four digits';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wrong PIN. $count tries left',
      one: 'Wrong PIN. $count try left',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Too many wrong PINs. Try again in $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$count of $all digits';
  }

  @override
  String get profilePinDelete => 'Delete the last digit';

  @override
  String get profilePinForgot => 'Forgot PIN?';

  @override
  String profileForgetTitle(String name) {
    return 'Remove $name from this device?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Clear $name on this device?';
  }

  @override
  String get profileForgetBody =>
      'A forgotten PIN can\'t be shown or skipped. This deletes the profile\'s history, bookmarks, watched marks and tracker sign-ins on this device.';

  @override
  String get profileForget => 'Remove';

  @override
  String get profileEmpty => 'Clear';

  @override
  String get profileDelete => 'Delete profile';

  @override
  String profileDeleteTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String get profilesResetOthers =>
      'The other profiles on this device are deleted, with everything in them.';

  @override
  String get profileDeleteBody =>
      'This deletes the profile\'s history, bookmarks, watched marks and tracker sign-ins, also on your other devices if they are synced.';

  @override
  String get profileKeptApart => 'Kept apart';

  @override
  String get profileOwnHistory => 'History, bookmarks, watched marks';

  @override
  String get profileOwnHistoryNote => 'Every profile has its own';

  @override
  String get profileOwnTrackers => 'Tracker accounts';

  @override
  String get profileShared =>
      'Extensions, downloads and app settings are shared by everyone on this device.';

  @override
  String get profilePinIsALock =>
      'A PIN keeps others out of a profile. It doesn\'t encrypt anything.';

  @override
  String get profileFaceSmile => 'Smiling';

  @override
  String get profileFaceLaugh => 'Laughing';

  @override
  String get profileFaceShades => 'Sunglasses';

  @override
  String get profileFaceSurprise => 'Surprised';

  @override
  String get profileFaceSquint => 'Eyes squeezed shut';

  @override
  String get profileFaceWink => 'Winking';

  @override
  String get profileFaceSleep => 'Sleeping';

  @override
  String get profileFaceTongue => 'Tongue out';

  @override
  String get backupAndSync => 'Backup & sync';

  @override
  String get backupAndSyncLine => 'Save your data to a file, or bring it back';

  @override
  String get backupAndSyncLineBoth =>
      'Your data on all your devices, or in a file';

  @override
  String get backup => 'Backup';

  @override
  String get backupSave => 'Save a backup';

  @override
  String get backupSaveLine =>
      'History, bookmarks, extensions and settings in one file';

  @override
  String get backupRestoreFrom => 'Restore from a file';

  @override
  String get backupRestoreFromLine => 'You see what is in it first';

  @override
  String get backupUndo => 'Undo the last restore';

  @override
  String get backupUndoLine => 'Possible until SkyStream is closed';

  @override
  String get backupProtect => 'Protect with a password';

  @override
  String get backupOpenNote =>
      'Anyone who has the file can read it. So your sign-ins, API keys, add-on addresses and what extensions have stored stay out of it.';

  @override
  String get backupSealedNote =>
      'Everything goes into the file, your sign-ins too. Without the password nobody can open it. There is no way to reset it.';

  @override
  String get backupPasswordAgain => 'Password, once more';

  @override
  String backupPasswordShort(int count) {
    return 'At least $count characters';
  }

  @override
  String get backupPasswordDiffers => 'The two passwords are not the same';

  @override
  String get backupNobody => 'Tick a profile';

  @override
  String get backupSaveShort =>
      'A sign-in or a key couldn\'t be read and is missing in the file.';

  @override
  String get backupSaved => 'Backup saved';

  @override
  String get backupSaveFailed => 'The backup couldn\'t be saved';

  @override
  String backupNoneFound(String folder) {
    return 'No backup in $folder that SkyStream can see';
  }

  @override
  String get backupOtherFile => 'Choose another file';

  @override
  String get backupNoWindow => 'This device has no window to choose a file in.';

  @override
  String get backupNotOne => 'This file isn\'t a SkyStream backup.';

  @override
  String get backupNewer =>
      'This backup is from a newer SkyStream. Update the app first.';

  @override
  String get backupDamaged => 'This backup is damaged or not complete.';

  @override
  String get backupTooLarge => 'This is too large for a backup.';

  @override
  String get backupOpenHelp =>
      'This backup is protected. Type the password it was saved with.';

  @override
  String get backupOpen => 'Open backup';

  @override
  String get backupWrongPassword => 'That\'s not its password';

  @override
  String get backupRestore => 'Restore';

  @override
  String backupFrom(String system, String date) {
    return 'SkyStream backup from $system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'SkyStream backup, $date';
  }

  @override
  String get backupTrust =>
      'Restore only a backup that you made or that you trust.';

  @override
  String get backupHistory => 'History and watched marks';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titles',
      one: '$count title',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodes',
      one: '$count episode',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repositories',
      one: '$count repository',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Player, subtitles, network and more';

  @override
  String get backupAccountsHold => 'Sign-ins, passwords and API keys';

  @override
  String get backupAccountsNone => 'Only in a backup with a password';

  @override
  String get backupNone => 'None in this backup';

  @override
  String get backupHere => 'What is on this device now';

  @override
  String get backupKeep => 'Keep and add';

  @override
  String get backupKeepNote =>
      'Everything here stays. Where something is in both, the newer one counts.';

  @override
  String get backupReplace => 'Replace';

  @override
  String get backupNotWhole =>
      'Part of this file is missing or can\'t be read. So it can only be added to what is here, and nothing is replaced.';

  @override
  String get backupReplaceNote =>
      'What you tick becomes as it is in the backup. What the backup doesn\'t have is deleted here.';

  @override
  String get backupReplaceTitle => 'Replace what is here?';

  @override
  String get backupCanUndo => 'You can undo this until SkyStream is closed.';

  @override
  String get backupRestored => 'Backup restored';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries added',
      one: '$count entry added',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changed',
      one: '$count changed',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count deleted',
      one: '$count deleted',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Everything was here already.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries couldn\'t be read.',
      one: '$count entry couldn\'t be read.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Add these repositories and add-ons again yourself, their addresses are not in the file: $names';
  }

  @override
  String get backupStartsAnew =>
      'SkyStream now starts anew, so that the sign-ins count.';

  @override
  String get backupRestoreFailed =>
      'Not everything came back. Try again, or undo it under Backup & sync.';

  @override
  String get backupUndoTitle => 'Undo the last restore?';

  @override
  String get backupUndoBody =>
      'What the backup brought or changed goes back to how it was before. What you have changed since then stays. Extensions that were installed stay too.';

  @override
  String get backupUndoKeepsAccounts =>
      'Your sign-ins stay as they are now, because not all of them could be read before the restore.';

  @override
  String get backupUndone => 'Restore undone';

  @override
  String get collections => 'Collections';

  @override
  String get collectionsAllBookmarks => 'All bookmarks';

  @override
  String get collectionNew => 'New collection';

  @override
  String get collectionAdd => 'Add to a collection';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titles',
      one: '$count title',
      zero: 'No titles yet',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Name';

  @override
  String collectionNameFault(int count) {
    return 'Give it a name of up to $count characters.';
  }

  @override
  String get collectionRename => 'Rename';

  @override
  String get collectionChangeOrder => 'Change order';

  @override
  String get collectionOrderByRemote =>
      'Press OK to pick a title up, move it with the arrows, then press OK again.';

  @override
  String get fieldPressOk => 'Press OK to type';

  @override
  String get collectionOrderByHand =>
      'Drag the titles into the order you like.';

  @override
  String collectionPlace(int number, int count) {
    return '$number of $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Delete “$name”?';
  }

  @override
  String get collectionDeleteKeeps =>
      'The titles in it stay in your bookmarks.';

  @override
  String get collectionTakeOut => 'Remove from this collection';

  @override
  String collectionAdded(String name) {
    return 'Added to $name';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Removed from $name';
  }

  @override
  String get collectionEmpty =>
      'To add a title, choose “Add to a collection” in its menu.';

  @override
  String get sync => 'Sync';

  @override
  String get syncLine =>
      'History, bookmarks, watched marks, extensions and settings. Encrypted before it leaves this device.';

  @override
  String get syncLater =>
      'The server can\'t be reached right now. The app tries again by itself.';

  @override
  String get syncWaiting =>
      'Connected. Open SkyStream on your other device too, so that what it has can come here.';

  @override
  String get syncGone =>
      'Sync has ended: on another device, or because this one wasn\'t used for a long time. What is here stays. To go on, turn it on again or enter a code.';

  @override
  String get syncTooOld =>
      'Another device has a newer SkyStream. Update it on this one to go on syncing.';

  @override
  String get syncStuck =>
      'Sync can\'t go on: this device\'s password store is locked, or its storage is full. The app tries again by itself.';

  @override
  String get syncHeld =>
      'Sync rests, because SkyStream didn\'t start properly before. Close the app and open it again, then try once more.';

  @override
  String get syncNotKept =>
      'This device couldn\'t keep the key for Sync. Its password store may be locked: unlock it, or restart the device, then try again.';

  @override
  String get syncKeyUnprotected =>
      'This device\'s protected storage doesn\'t take SkyStream\'s key for Sync, so it is kept in the app\'s own settings file. Whoever reads that file, as other programs on a Mac can, can see and change what your devices share.';

  @override
  String get syncYourDevices => 'Your devices';

  @override
  String syncSynced(String when) {
    return 'Synced $when';
  }

  @override
  String get syncThisDevice => 'This device';

  @override
  String get syncPhone => 'Phone';

  @override
  String get syncTablet => 'Tablet';

  @override
  String get syncTv => 'TV';

  @override
  String get syncComputer => 'Computer';

  @override
  String get syncAdd => 'Add a device';

  @override
  String get syncAddLine => 'Show a code to scan or type';

  @override
  String get syncPicture => 'QR code with the code beside it';

  @override
  String get syncScan => 'Scan this with the other device';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Or open $settings, $page, $enter there and type this code:';
  }

  @override
  String get syncOnce => 'Works once, for the next 10 minutes';

  @override
  String get syncRanOut => 'This code has run out.';

  @override
  String syncCame(String name) {
    return '$name is connected';
  }

  @override
  String get syncEnter => 'Enter a code';

  @override
  String get syncEnterLine => 'From a device that has your data';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'On the device that has your data, open $settings, $page, $add. Type the code that it shows.';
  }

  @override
  String get syncConnecting => 'Connecting… This can take a few seconds.';

  @override
  String get syncCodeShort => 'A code has 12 letters and digits';

  @override
  String get syncCodeWrong =>
      'This code doesn\'t work, or not any more. Each works once, for 10 minutes: show a new one on the other device.';

  @override
  String get syncTooMany =>
      'Too many tries from your network. Wait an hour, then try again.';

  @override
  String get syncTooManyToday =>
      'Too many tries from your network for today. Try again tomorrow.';

  @override
  String get syncFull =>
      'The server has no room for new devices right now. Try again another day.';

  @override
  String get syncUnreachable =>
      'The server can\'t be reached. Check your connection, or try again later. Nothing was changed.';

  @override
  String get syncAskTitle => 'Share with the devices behind this code?';

  @override
  String get syncAskShared =>
      'From now on, this device and the ones behind the code share history, bookmarks, watched marks, profiles, extensions and settings.';

  @override
  String get syncAskHistories =>
      'The history here and the one there go together, and can\'t be parted again.';

  @override
  String syncAskProfile(String name) {
    return 'The profile $name becomes one with the first profile there. Their histories go together, and can\'t be parted again.';
  }

  @override
  String get syncAskStays =>
      'Sign-ins, keys, passwords and downloads stay on this device.';

  @override
  String get syncAskOwn =>
      'Only go on if you have this code on a device of your own in front of you. If somebody sent it to you, they would see what you watch and could change it, and their extensions would come onto this device.';

  @override
  String get syncConnect => 'Connect';

  @override
  String get syncJoined =>
      'Connected. What your other devices have comes in the background.';

  @override
  String get syncAlready => 'This device syncs already';

  @override
  String syncAlreadyLine(String sync) {
    return 'To connect it with other devices, turn off $sync here first.';
  }

  @override
  String get syncOffTitle => 'Turn off sync?';

  @override
  String get syncOffLine =>
      'What is on this device stays here, and the others go on without it. Or end it on all devices: what the server keeps is deleted then.';

  @override
  String get syncOffHere => 'Only here';

  @override
  String get syncOffAll => 'On all devices';

  @override
  String get syncAddons => 'To add by hand';

  @override
  String syncAddonsBody(String page, String names) {
    return 'Their addresses can hold a personal key, so they aren\'t synced. Add them under $page: $names';
  }

  @override
  String get backupOthersToo =>
      'Your other devices that sync with this one change too.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'To take your data to another device, $sync is easier: it needs no file.';
  }

  @override
  String get settingsResetEndsSync =>
      'Sync ends on this device. Your other devices keep what they have.';

  @override
  String get backupUndoConfirm => 'Undo restore';

  @override
  String get discordStatus => 'Discord status';

  @override
  String get discordStatusLine =>
      'Shows friends on Discord what you\'re watching';

  @override
  String get forYou => 'For you';

  @override
  String get forYouLine =>
      'A row on Home, picked from what you watch and bookmark';

  @override
  String get notInterested => 'Not interested';

  @override
  String accountPageHelpOpen(String service) {
    return 'Open $service\'s page and allow SkyStream there.';
  }

  @override
  String get accountPageHelpTv =>
      'Scan the QR code with your phone, or go to the address on any device. Then allow SkyStream there.';

  @override
  String accountPageNoBrowser(String address) {
    return 'No browser opened. Go to $address on any device.';
  }

  @override
  String get accountTmdbKeeps => 'Your watchlist and ratings stay on TMDB.';

  @override
  String get tmdbWatchlist => 'TMDB watchlist';

  @override
  String get tmdbWatchlistAdd => 'Add to TMDB watchlist';

  @override
  String get tmdbWatchlistRemove => 'Remove from TMDB watchlist';

  @override
  String get tmdbWatchlistEmpty =>
      'To add a title, choose “Add to TMDB watchlist” in its menu.';

  @override
  String get tmdbRate => 'Rate on TMDB';

  @override
  String get tmdbRatingRemove => 'Remove rating';

  @override
  String get tmdbRatingRemoved => 'Rating removed';

  @override
  String tmdbStars(int count) {
    return '$count of 10 stars';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Everything is here now';

  @override
  String get importNewsNotThisTime => 'It didn\'t work this time either';

  @override
  String get importNewsStartsAnew =>
      'SkyStream now starts anew to show what came over.';

  @override
  String get titleOfflineSaved => 'Offline · showing your downloads';

  @override
  String get server => 'Server';

  @override
  String get serverLineOurs =>
      'Sync and watch parties go over SkyStream\'s server';

  @override
  String serverLineOwn(String server) {
    return 'Sync and watch parties go over $server';
  }

  @override
  String get serverLineNone =>
      'For sync and watch parties: a server of your own';

  @override
  String get serverHelp =>
      'SkyStream encrypts everything before it leaves this device. If you don\'t want to use SkyStream\'s server, you can put one of your own online for free.';

  @override
  String get serverGuide => 'How to set one up';

  @override
  String get serverUse => 'Use this server';

  @override
  String get serverUseOurs => 'Use SkyStream\'s server';

  @override
  String get serverWantsHttps =>
      'Outside your home network the address has to begin with https://.';

  @override
  String get serverNotReached =>
      'The server doesn\'t answer. Check the address and your connection.';

  @override
  String get serverOther =>
      'There is something at this address, but no server for SkyStream.';

  @override
  String get serverUnready =>
      'This server isn\'t set up completely, or it is too old. Run its setup on your computer again.';

  @override
  String get serverMoveTitle => 'Leave the sync this device is in?';

  @override
  String get serverMoveBody =>
      'This device begins a new sync over the other server. What is on this device stays. Your other devices go on together without it. Add them to the new sync afterwards.';

  @override
  String syncAskServer(String server) {
    return 'Their sync goes over the server $server, not over SkyStream\'s. This device then uses that server too, for watch parties as well.';
  }

  @override
  String get syncAskServerOurs =>
      'Their sync goes over SkyStream\'s server. This device then uses that one again, for watch parties as well.';

  @override
  String syncOtherServer(String server) {
    return 'If your other device uses another server, first choose the same one here under $server.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'If you type the code, first enter this server there under $row: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Connect to $server?';
  }

  @override
  String get partyAskBody =>
      'This watch party isn\'t on SkyStream\'s server, but on one that somebody runs themselves. Whoever runs it sees your internet address and when you are there, but no titles, names or messages. Go on only if you know who invited you.';

  @override
  String partyOn(String server) {
    return 'This watch party is on the server $server.';
  }

  @override
  String get partyInviteLine =>
      'Send the others the invitation, or let them scan the picture. The code alone isn\'t enough.';

  @override
  String get partyInviteCopy => 'Copy invitation';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Watch $title with me in SkyStream. Open this link, or open Settings in SkyStream, choose Join with a code, and paste it there: $link';
  }

  @override
  String get partyPasteInvitation =>
      'If it is on a server of its own, paste the whole invitation here.';

  @override
  String get partyTryOurs => 'Look on SkyStream\'s server';

  @override
  String get titleDownloadOnMobileData => 'You\'re on mobile data.';
}
