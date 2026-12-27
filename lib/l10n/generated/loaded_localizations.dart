// Written by tool/texts.dart from the arb files. Never edit it: change those,
// then run `flutter gen-l10n` and `dart tool/texts.dart`.
// dart format off
// ignore_for_file: type=lint

import 'package:skystream/common/l10n/fill_text.dart' show fillText;

import 'app_localizations.dart';

/// The languages of the app, each by the name of its file, with what it calls
/// itself.
const Map<String, String> kLanguageNames = {
  'ar': 'العربية',
  'ar_apc': 'العربية (الشامية)',
  'as': 'অসমীয়া',
  'az': 'Azərbaycan dili',
  'be': 'Беларуская',
  'bg': 'Български',
  'bn': 'বাংলা',
  'cs': 'Čeština',
  'de': 'Deutsch',
  'el': 'Ελληνικά',
  'en': 'English',
  'es': 'Español',
  'fr': 'Français',
  'gu': 'ગુજરાતી',
  'he': 'עברית',
  'hi': 'हिन्दी',
  'hr': 'Hrvatski',
  'hu': 'Magyar',
  'id': 'Bahasa Indonesia',
  'it': 'Italiano',
  'ja': '日本語',
  'kn': 'ಕನ್ನಡ',
  'ko': '한국어',
  'lv': 'Latviešu',
  'mk': 'Македонски',
  'ml': 'മലയാളം',
  'mr': 'मराठी',
  'nl': 'Nederlands',
  'pa': 'ਪੰਜਾਬੀ',
  'pl': 'Polski',
  'pt': 'Português',
  'pt_BR': 'Português (Brasil)',
  'ro': 'Română',
  'ru': 'Русский',
  'sv': 'Svenska',
  'ta': 'தமிழ்',
  'te': 'తెలుగు',
  'tr': 'Türkçe',
  'uk': 'Українська',
  'ur': 'اردو',
  'vi': 'Tiếng Việt',
  'zh': '简体中文',
  'zh_Hant': '繁體中文',
};

/// How many texts each file has.
const int kTextCount = 2071;

/// What stands after them in each file of this version of the app.
const String kTextsMark = 'cf22211a';

/// The app in the language of one file, `texts/<name>.json`: each text by its
/// number there.
class LoadedLocalizations extends AppLocalizations {
  LoadedLocalizations(super.locale, this._texts);

  final List<Object?> _texts;

  @pragma('vm:never-inline')
  String _say(int text) => _texts[text]! as String;

  @pragma('vm:never-inline')
  String _fill(int text, List<Object> places) =>
      fillText(_texts[text]!, places, localeName);

  @override
  String get appTitle => _say(0);

  @override
  String get languageName => _say(1);

  @override
  String get home => _say(2);

  @override
  String get search => _say(3);

  @override
  String get explore => _say(4);

  @override
  String get exploreAnime => _say(5);

  @override
  String get library => _say(6);

  @override
  String get settings => _say(7);

  @override
  String get extensions => _say(8);

  @override
  String get retry => _say(9);

  @override
  String get factoryReset => _say(10);

  @override
  String get startupError => _say(11);

  @override
  String get general => _say(12);

  @override
  String get recordWatchHistory => _say(13);

  @override
  String get fullScreenMode => _say(14);

  @override
  String get defaultHomeScreen => _say(15);

  @override
  String get player => _say(16);

  @override
  String get defaultPlayer => _say(17);

  @override
  String get leftGesture => _say(18);

  @override
  String get rightGesture => _say(19);

  @override
  String get doubleTapToSeek => _say(20);

  @override
  String get swipeToSeek => _say(21);

  @override
  String get seekDuration => _say(22);

  @override
  String get defaultResizeMode => _say(23);

  @override
  String get hardwareDecoding => _say(24);

  @override
  String get network => _say(25);

  @override
  String get dnsOverHttps => _say(26);

  @override
  String get dohProvider => _say(27);

  @override
  String get githubProxy => _say(28);

  @override
  String get githubProxySubtitle => _say(29);

  @override
  String get manageExtensions => _say(30);

  @override
  String get resetDataKeepExtensions => _say(31);

  @override
  String get developer => _say(32);

  @override
  String get developerOptions => _say(33);

  @override
  String get about => _say(34);

  @override
  String get version => _say(35);

  @override
  String get openSourceLicences => _say(36);

  @override
  String get openSourceLicencesSubtitle => _say(37);

  @override
  String get appLegalese => _say(38);

  @override
  String get enabled => _say(39);

  @override
  String get disabled => _say(40);

  @override
  String get discord => _say(41);

  @override
  String get discordSubtitle => _say(42);

  @override
  String get telegram => _say(43);

  @override
  String get telegramSubtitle => _say(44);

  @override
  String developedBy(String name) => _fill(45, [name]);

  @override
  String get system => _say(46);

  @override
  String get dark => _say(47);

  @override
  String get light => _say(48);

  @override
  String get later => _say(49);

  @override
  String get updateNow => _say(50);

  @override
  String get save => _say(51);

  @override
  String get cancel => _say(52);

  @override
  String get close => _say(53);

  @override
  String get delete => _say(54);

  @override
  String get viewDetails => _say(55);

  @override
  String get clearAll => _say(56);

  @override
  String get all => _say(57);

  @override
  String get none => _say(58);

  @override
  String get confirmDownload => _say(59);

  @override
  String get downloadNow => _say(60);

  @override
  String get downloadUnavailable => _say(61);

  @override
  String get selectAnotherSource => _say(62);

  @override
  String get watchHistoryCleared => _say(63);

  @override
  String get downloadingUpdate => _say(64);

  @override
  String updateAvailableTag(String tag) => _fill(65, [tag]);

  @override
  String get selectProviderToStart => _say(66);

  @override
  String get continueWatching => _say(67);

  @override
  String get noInternetConnection => _say(68);

  @override
  String get goToDownloads => _say(69);

  @override
  String get selectProvider => _say(70);

  @override
  String get searchHint => _say(71);

  @override
  String get recentSearches => _say(72);

  @override
  String removeFromSearchHistory(String query) => _fill(73, [query]);

  @override
  String get noResultsFound => _say(74);

  @override
  String get popularMovies => _say(75);

  @override
  String get popularTVShows => _say(76);

  @override
  String get newMovies => _say(77);

  @override
  String get newTVShows => _say(78);

  @override
  String get featuredMovies => _say(79);

  @override
  String get featuredTVShows => _say(80);

  @override
  String get downloads => _say(81);

  @override
  String get bookmarks => _say(82);

  @override
  String get noDownloadsYet => _say(83);

  @override
  String get deleteAll => _say(84);

  @override
  String get completed => _say(85);

  @override
  String get statusFinished => _say(86);

  @override
  String get statusFailed => _say(87);

  @override
  String get statusCanceled => _say(88);

  @override
  String get statusPaused => _say(89);

  @override
  String get language => _say(90);

  @override
  String get english => _say(91);

  @override
  String get hindi => _say(92);

  @override
  String get kannada => _say(93);

  @override
  String get unknown => _say(94);

  @override
  String get on => _say(95);

  @override
  String get off => _say(96);

  @override
  String get resetDataSubtitle => _say(97);

  @override
  String get factoryResetSubtitle => _say(98);

  @override
  String get developerOptionsSubtitle => _say(99);

  @override
  String get loading => _say(100);

  @override
  String get sec => _say(101);

  @override
  String get min => _say(102);

  @override
  String playerRewindSeconds(int count) => _fill(103, [count]);

  @override
  String playerForwardSeconds(int count) => _fill(104, [count]);

  @override
  String get builtInPlayer => _say(105);

  @override
  String get customNotSet => _say(106);

  @override
  String get left => _say(107);

  @override
  String get right => _say(108);

  @override
  String size(int size) => _fill(109, [size]);

  @override
  String get background => _say(110);

  @override
  String get customDohUrlLabel => _say(111);

  @override
  String get enterCustomDohUrl => _say(112);

  @override
  String get resetDataDialogTitle => _say(113);

  @override
  String get resetDataDialogContent => _say(114);

  @override
  String get factoryResetDialogTitle => _say(115);

  @override
  String get factoryResetDialogContent => _say(116);

  @override
  String get synopsis => _say(117);

  @override
  String get noDescription => _say(118);

  @override
  String get videoAlreadyDownloadedPrompt => _say(119);

  @override
  String get playNow => _say(120);

  @override
  String get upNext => _say(121);

  @override
  String get no => _say(122);

  @override
  String get downloadPaused => _say(123);

  @override
  String get downloading => _say(124);

  @override
  String get speed => _say(125);

  @override
  String get remaining => _say(126);

  @override
  String get resume => _say(127);

  @override
  String get pause => _say(128);

  @override
  String get subtitles => _say(129);

  @override
  String get options => _say(130);

  @override
  String get noSubtitlesFound => _say(131);

  @override
  String get playbackSpeed => _say(132);

  @override
  String get resetDelay => _say(133);

  @override
  String get resetToDefault => _say(134);

  @override
  String get fontSize => _say(135);

  @override
  String get textColor => _say(136);

  @override
  String get backgroundColor => _say(137);

  @override
  String get searchSubtitleNameHint => _say(138);

  @override
  String removeRepoConfirm(String repoName) => _fill(139, [repoName]);

  @override
  String get addRepository => _say(140);

  @override
  String get installed => _say(141);

  @override
  String get repositories => _say(142);

  @override
  String get install => _say(143);

  @override
  String installFromThisRepositoryTitle(String pluginName) => _fill(144, [pluginName]);

  @override
  String installFromThisRepositoryMessage(String source, String version, String repoName) => _fill(145, [source, version, repoName]);

  @override
  String get error => _say(146);

  @override
  String get ok => _say(147);

  @override
  String get movies => _say(148);

  @override
  String get series => _say(149);

  @override
  String get anime => _say(150);

  @override
  String get liveStreams => _say(151);

  @override
  String get debug => _say(152);

  @override
  String get startOver => _say(153);

  @override
  String get goBack => _say(154);

  @override
  String get restartApp => _say(155);

  @override
  String get resolving => _say(156);

  @override
  String get downloaded => _say(157);

  @override
  String get download => _say(158);

  @override
  String get streamUrl => _say(159);

  @override
  String get play => _say(160);

  @override
  String pausedAt(String time) => _fill(161, [time]);

  @override
  String get confirmClearHistory => _say(162);

  @override
  String seasonWithNumber(Object number) => _fill(163, [number]);

  @override
  String get starting => _say(164);

  @override
  String percentWatched(int percent) => _fill(165, [percent]);

  @override
  String get sub => _say(166);

  @override
  String get dub => _say(167);

  @override
  String playEpisode(String label, Object season, Object episode) => _fill(168, [label, season, episode]);

  @override
  String playEpisodeOnly(String label, int episode) => _fill(169, [label, episode]);

  @override
  String get debugTools => _say(170);

  @override
  String get playLocalVideo => _say(171);

  @override
  String get playLocalVideoSubtitle => _say(172);

  @override
  String get streamUrlSubtitle => _say(173);

  @override
  String get streamTorrent => _say(174);

  @override
  String get streamTorrentSubtitle => _say(175);

  @override
  String get enterVideoUrlHint => _say(176);

  @override
  String get networkStream => _say(177);

  @override
  String removedFromHistory(String title) => _fill(178, [title]);

  @override
  String get custom => _say(179);

  @override
  String get removeFromHistory => _say(180);

  @override
  String get live => _say(181);

  @override
  String get volume => _say(182);

  @override
  String get decrease => _say(183);

  @override
  String get increase => _say(184);

  @override
  String get brightness => _say(185);

  @override
  String get fit => _say(186);

  @override
  String get zoom => _say(187);

  @override
  String get stretch => _say(188);

  @override
  String get cloudflare => _say(189);

  @override
  String get google => _say(190);

  @override
  String get adguard => _say(191);

  @override
  String get dnsWatch => _say(192);

  @override
  String get quad9 => _say(193);

  @override
  String get dnsSb => _say(194);

  @override
  String get canadianShield => _say(195);

  @override
  String get tmdb => _say(196);

  @override
  String selectSourceForPlayer(String playerName) => _fill(197, [playerName]);

  @override
  String get goToExtensions => _say(198);

  @override
  String get availableSources => _say(199);

  @override
  String get seasons => _say(200);

  @override
  String get episodes => _say(201);

  @override
  String get selectSourceToPlay => _say(202);

  @override
  String episodeCountOnly(int count) => _fill(203, [count]);

  @override
  String get noEpisodesFound => _say(204);

  @override
  String get local => _say(205);

  @override
  String get remote => _say(206);

  @override
  String get torrent => _say(207);

  @override
  String get unlock => _say(208);

  @override
  String get lock => _say(209);

  @override
  String get sources => _say(210);

  @override
  String get tracks => _say(211);

  @override
  String get content => _say(212);

  @override
  String get stats => _say(213);

  @override
  String get resize => _say(214);

  @override
  String get next => _say(215);

  @override
  String get previous => _say(216);

  @override
  String get pip => _say(217);

  @override
  String get rotate => _say(218);

  @override
  String get windowed => _say(219);

  @override
  String get fullscreen => _say(220);

  @override
  String get movieDetails => _say(221);

  @override
  String get showDetails => _say(222);

  @override
  String get tagline => _say(223);

  @override
  String get status => _say(224);

  @override
  String get releaseDate => _say(225);

  @override
  String get firstAirDate => _say(226);

  @override
  String get originalLanguage => _say(227);

  @override
  String get originCountry => _say(228);

  @override
  String get budgetLabel => _say(229);

  @override
  String get revenueLabel => _say(230);

  @override
  String get paused => _say(231);

  @override
  String get watched => _say(232);

  @override
  String get watching => _say(233);

  @override
  String get lastWatched => _say(234);

  @override
  String get movie => _say(235);

  @override
  String get director => _say(236);

  @override
  String get creator => _say(237);

  @override
  String get showMore => _say(238);

  @override
  String get showLess => _say(239);

  @override
  String get viewAll => _say(240);

  @override
  String get serverError => _say(241);

  @override
  String get generalError => _say(242);

  @override
  String get skip => _say(243);

  @override
  String get skipIntro => _say(244);

  @override
  String get skipOutro => _say(245);

  @override
  String get skipRecap => _say(246);

  @override
  String get goLive => _say(247);

  @override
  String get dismiss => _say(248);

  @override
  String get trying => _say(249);

  @override
  String get failed => _say(250);

  @override
  String get selected => _say(251);

  @override
  String get playing => _say(252);

  @override
  String get pending => _say(253);

  @override
  String get openSubtitles => _say(254);

  @override
  String get subDl => _say(255);

  @override
  String get subSource => _say(256);

  @override
  String get unmeteredQualityPreference => _say(257);

  @override
  String get mobileQualityPreference => _say(258);

  @override
  String get anyNoPreference => _say(259);

  @override
  String get accounts => _say(260);

  @override
  String get connectionFailed => _say(261);

  @override
  String get username => _say(262);

  @override
  String get password => _say(263);

  @override
  String get apiKey => _say(264);

  @override
  String get email => _say(265);

  @override
  String get openSubtitlesAuthSubtitle => _say(266);

  @override
  String get subDlAuthSubtitle => _say(267);

  @override
  String get subSourceAuthSubtitle => _say(268);

  @override
  String get qualityNotGuaranteed => _say(269);

  @override
  String get keepSourcesOriginalOrder => _say(270);

  @override
  String get openLink => _say(271);

  @override
  String get diagnostics => _say(272);

  @override
  String get viewLogs => _say(273);

  @override
  String get viewLogsSubtitle => _say(274);

  @override
  String get clearCache => _say(275);

  @override
  String get clearCacheSubtitle => _say(276);

  @override
  String get clearCacheDialogTitle => _say(277);

  @override
  String get clearCacheDialogContent => _say(278);

  @override
  String get clearCacheNow => _say(279);

  @override
  String get cacheCleared => _say(280);

  @override
  String get calculating => _say(281);

  @override
  String get playerControls => _say(282);

  @override
  String get playerControlsSubtitle => _say(283);

  @override
  String get showPip => _say(284);

  @override
  String get showResize => _say(285);

  @override
  String get showRotate => _say(286);

  @override
  String get showPlaybackSpeed => _say(287);

  @override
  String get showVolume => _say(288);

  @override
  String get showEpisodeNavigation => _say(289);

  @override
  String get playerNothingToPlay => _say(290);

  @override
  String playerCouldNotLoadSources(String error) => _fill(291, [error]);

  @override
  String get playerResolutionCancelled => _say(292);

  @override
  String get playerNoStreamsFound => _say(293);

  @override
  String get playerDrmWidevine => _say(294);

  @override
  String get playerDrmPlayReady => _say(295);

  @override
  String get playerDrmLicenceServer => _say(296);

  @override
  String get playerDrmUnknown => _say(297);

  @override
  String playerPlaybackFailed(String error) => _fill(298, [error]);

  @override
  String playerNoSourcesPlayable(int count) => _fill(299, [count]);

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) => _fill(300, [count, reason]);

  @override
  String get playerPreparingTorrent => _say(301);

  @override
  String playerTorrentPeers(int connected, int total, String speed, String loaded) => _fill(302, [connected, total, speed, loaded]);

  @override
  String get playerReasonTorrentNotPrepared => _say(303);

  @override
  String get playerReasonNoPlayableAddress => _say(304);

  @override
  String get playerReasonLiveFeedDropped => _say(305);

  @override
  String get playerReasonStreamEndedEarly => _say(306);

  @override
  String get playerReasonPlaybackError => _say(307);

  @override
  String get playerReasonSourceStoppedResponding => _say(308);

  @override
  String get playerReasonSourceNeverStarted => _say(309);

  @override
  String get playerReasonNetworkDropped => _say(310);

  @override
  String get playerSourceReachable => _say(311);

  @override
  String get playerReasonStreamEndedBeforePlaying => _say(312);

  @override
  String playerFinished(String title) => _fill(313, [title]);

  @override
  String get playerReconnecting => _say(314);

  @override
  String get playerWaitingForNetwork => _say(315);

  @override
  String get torrentStats => _say(316);

  @override
  String get original => _say(317);

  @override
  String playerTrackNumber(int id) => _fill(318, [id]);

  @override
  String get subtitleDelay => _say(319);

  @override
  String get playerSourceRestoredPrevious => _say(320);

  @override
  String get playerTorrentFileNotReady => _say(321);

  @override
  String get torrentFiles => _say(322);

  @override
  String get audio => _say(323);

  @override
  String get noAudioTracksReported => _say(324);

  @override
  String get loadSubtitleFile => _say(325);

  @override
  String get searchSubtitlesOnline => _say(326);

  @override
  String get subtitleLanguage => _say(327);

  @override
  String subtitleSearchFailed(String error) => _fill(328, [error]);

  @override
  String get subtitleSearchPrompt => _say(329);

  @override
  String get noSubtitlesFoundTryAnother => _say(330);

  @override
  String get seedsPeers => _say(331);

  @override
  String get subtitleAppearanceNote => _say(332);

  @override
  String get textSize => _say(333);

  @override
  String get subtitleTextColour => _say(334);

  @override
  String get resetSubtitleAppearance => _say(335);

  @override
  String get resetSubtitleAppearanceSubtitle => _say(336);

  @override
  String get subtitlePreviewSample => _say(337);

  @override
  String get colorWhite => _say(338);

  @override
  String get colorYellow => _say(339);

  @override
  String get colorCyan => _say(340);

  @override
  String get colorGreen => _say(341);

  @override
  String get colorMagenta => _say(342);

  @override
  String get colorRed => _say(343);

  @override
  String get colorBlack => _say(344);

  @override
  String get colorDarkGrey => _say(345);

  @override
  String get subtitleStyle => _say(346);

  @override
  String get subtitleBackgroundOpacity => _say(347);

  @override
  String get subtitleOutline => _say(348);

  @override
  String get subtitleOutlineNone => _say(349);

  @override
  String get subtitleOutlineThin => _say(350);

  @override
  String get subtitleOutlineNormal => _say(351);

  @override
  String get subtitleOutlineThick => _say(352);

  @override
  String get subtitlePosition => _say(353);

  @override
  String get subtitlePositionBottom => _say(354);

  @override
  String subtitlePositionRaised(int percent) => _fill(355, [percent]);

  @override
  String get subtitleBold => _say(356);

  @override
  String get subtitleFont => _say(357);

  @override
  String get subtitleFontDefault => _say(358);

  @override
  String get subtitleFontSerif => _say(359);

  @override
  String get subtitleFontMonospace => _say(360);

  @override
  String get subtitleTextOpacity => _say(361);

  @override
  String subtitlePercent(int percent) => _fill(362, [percent]);

  @override
  String get subtitleEncoding => _say(363);

  @override
  String get subtitleEncodingAuto => _say(364);

  @override
  String get subtitleEncodingCentralEuropean => _say(365);

  @override
  String get subtitleEncodingCyrillic => _say(366);

  @override
  String get subtitleEncodingWestern => _say(367);

  @override
  String get subtitleEncodingGreek => _say(368);

  @override
  String get subtitleEncodingTurkish => _say(369);

  @override
  String get subtitleEncodingHebrew => _say(370);

  @override
  String get subtitleEncodingArabic => _say(371);

  @override
  String get subtitleEncodingBaltic => _say(372);

  @override
  String get subtitleEncodingVietnamese => _say(373);

  @override
  String get stepperDecrease => _say(374);

  @override
  String get stepperIncrease => _say(375);

  @override
  String get playerNowPlaying => _say(376);

  @override
  String get playerQualityFilterDropped => _say(377);

  @override
  String playerSeeders(int count) => _fill(378, [count]);

  @override
  String get playerFiles => _say(379);

  @override
  String playerSeasonEpisode(int season, int episode) => _fill(380, [season, episode]);

  @override
  String playerEpisodeNumber(int episode) => _fill(381, [episode]);

  @override
  String playerRuntimeMinutes(int count) => _fill(382, [count]);

  @override
  String get audioDelay => _say(383);

  @override
  String get subtitleSearchTitleFallback => _say(384);

  @override
  String get subtitleSearchSeasonFallback => _say(385);

  @override
  String get sourcesSearching => _say(386);

  @override
  String get sourcesEmptyFiltered => _say(387);

  @override
  String get sourcesEmptyAllFailed => _say(388);

  @override
  String sourcesEmptySomeFailed(int failed, int total) => _fill(389, [failed, total]);

  @override
  String get sourcesEmptyNothingFound => _say(390);

  @override
  String get subtitleDefault => _say(391);

  @override
  String get subtitleDefaultAuto => _say(392);

  @override
  String get subtitleDefaultAutoDetail => _say(393);

  @override
  String get subtitleDefaultOffDetail => _say(394);

  @override
  String get audioLanguage => _say(395);

  @override
  String get audioLanguageAuto => _say(396);

  @override
  String get audioLanguageAutoDetail => _say(397);

  @override
  String get networkBuffer => _say(398);

  @override
  String playerGettingLinks(String plugin) => _fill(399, [plugin]);

  @override
  String get playerSourceChecking => _say(400);

  @override
  String get playerSourceOpening => _say(401);

  @override
  String get playerSourceNotChecked => _say(402);

  @override
  String get playerReasonNoAnswer => _say(403);

  @override
  String get playerSourceUnplayable => _say(404);

  @override
  String get playerSourceCannotSeek => _say(405);

  @override
  String get playerSourceNotVideo => _say(406);

  @override
  String get nuvioPlugins => _say(407);

  @override
  String get stremioAddons => _say(408);

  @override
  String get addonSourcesSearchTooltip => _say(409);

  @override
  String get addonSourcesCloseSearchTooltip => _say(410);

  @override
  String get addonSourcesSearchHint => _say(411);

  @override
  String get cloudStream => _say(412);

  @override
  String get searchTagSkyStream => _say(413);

  @override
  String get searchTagStremio => _say(414);

  @override
  String get searchTagNuvio => _say(415);

  @override
  String get cloudStreamExtensions => _say(416);

  @override
  String get cloudStreamExtensionsSubtitle => _say(417);

  @override
  String get cloudStreamOn => _say(418);

  @override
  String get cloudStreamOff => _say(419);

  @override
  String cloudStreamUpdatesAvailable(int count) => _fill(420, [count]);

  @override
  String get cloudStreamRemove => _say(421);

  @override
  String cloudStreamProviders(String names) => _fill(422, [names]);

  @override
  String get cloudStreamUpdate => _say(423);

  @override
  String cloudStreamUninstalled(String name) => _fill(424, [name]);

  @override
  String get clearanceVerify => _say(425);

  @override
  String checksCheckingAll(int count) => _fill(426, [count]);

  @override
  String checksNeedYou(int count) => _fill(427, [count]);

  @override
  String checksCleared(int count) => _fill(428, [count]);

  @override
  String checksChecking(int count) => _fill(429, [count]);

  @override
  String checksFailed(int count) => _fill(430, [count]);

  @override
  String checksOpening(String site) => _fill(431, [site]);

  @override
  String get checksVerifyAll => _say(432);

  @override
  String get checksShow => _say(433);

  @override
  String get checksHide => _say(434);

  @override
  String get checkStateNeedsYou => _say(435);

  @override
  String get checkStateCleared => _say(436);

  @override
  String get checkStateSearchingAgain => _say(437);

  @override
  String get checkStateUnreachable => _say(438);

  @override
  String get checkStateBlocked => _say(439);

  @override
  String checkStateSentElsewhere(String host) => _fill(440, [host]);

  @override
  String get checkStateStillNotCleared => _say(441);

  @override
  String get checkStateOutdated => _say(442);

  @override
  String get checkStateTooOld => _say(443);

  @override
  String get checkStateIneffective => _say(444);

  @override
  String get checkStateKeepsAsking => _say(445);

  @override
  String get checkUpdateWebView => _say(446);

  @override
  String get checkAskAgain => _say(447);

  @override
  String get checkQuietNote => _say(448);

  @override
  String checkMovedFrom(String site) => _fill(449, [site]);

  @override
  String get checkCloudStreamExtension => _say(450);

  @override
  String checkLineChecking(String site, int seconds) => _fill(451, [site, seconds]);

  @override
  String checkLineNeedsYou(String site) => _fill(452, [site]);

  @override
  String get extensionSheetCantShow => _say(453);

  @override
  String get extensionSheetClose => _say(454);

  @override
  String get extensionSheetForceClose => _say(455);

  @override
  String get extensionSheetMore => _say(456);

  @override
  String extensionSheetError(String error) => _fill(457, [error]);

  @override
  String get extensionSheetFieldHint => _say(458);

  @override
  String get extensionCopied => _say(459);

  @override
  String get extensionOpenLink => _say(460);

  @override
  String get swipeAgainToBoost => _say(461);

  @override
  String get showStatusOngoing => _say(462);

  @override
  String get showStatusCompleted => _say(463);

  @override
  String get comingSoon => _say(464);

  @override
  String episodeAirsOn(String date) => _fill(465, [date]);

  @override
  String seasonNumberAndName(Object number, String name) => _fill(466, [number, name]);

  @override
  String castLine(String names) => _fill(467, [names]);

  @override
  String get actorRoleMain => _say(468);

  @override
  String get actorRoleSupporting => _say(469);

  @override
  String get actorRoleBackground => _say(470);

  @override
  String get playerQuality => _say(471);

  @override
  String get playerQualityAuto => _say(472);

  @override
  String playerQualityAutoPlaying(String height) => _fill(473, [height]);

  @override
  String get networkBufferAuto => _say(474);

  @override
  String get networkBufferAutoHint => _say(475);

  @override
  String get devQoeLog => _say(476);

  @override
  String get devQoeLogSubtitle => _say(477);

  @override
  String get playerGoLive => _say(478);

  @override
  String playerBehindLive(String time) => _fill(479, [time]);

  @override
  String devDisplayReadout(int width, int height, String ratio) => _fill(480, [width, height, ratio]);

  @override
  String get windowMinimize => _say(481);

  @override
  String get windowMaximize => _say(482);

  @override
  String get windowRestore => _say(483);

  @override
  String get windowStayOnTop => _say(484);

  @override
  String get menuWindow => _say(485);

  @override
  String get menuStayOnTop => _say(486);

  @override
  String get menuDisableStayOnTop => _say(487);

  @override
  String get migrationTitle => _say(488);

  @override
  String get migrationBody => _say(489);

  @override
  String migrationProgress(int step, int steps) => _fill(490, [step, steps]);

  @override
  String get migrationStalled => _say(491);

  @override
  String get storageNewerTitle => _say(492);

  @override
  String get storageNewerBody => _say(493);

  @override
  String get safeStartNotice => _say(494);

  @override
  String get extensionsOffThisLaunch => _say(495);

  @override
  String get checkForUpdates => _say(496);

  @override
  String get addAddon => _say(497);

  @override
  String get switchOn => _say(498);

  @override
  String get switchOff => _say(499);

  @override
  String get catalogLastCheckFailed => _say(500);

  @override
  String get catalogErrorNotARepository => _say(501);

  @override
  String get catalogErrorUnreachable => _say(502);

  @override
  String get catalogErrorNeedsPerson => _say(503);

  @override
  String get catalogErrorTooLarge => _say(504);

  @override
  String get catalogErrorBadArchive => _say(505);

  @override
  String get catalogErrorIncompatible => _say(506);

  @override
  String get catalogErrorAlreadyAdded => _say(507);

  @override
  String get catalogErrorSystemOff => _say(508);

  @override
  String get catalogErrorNotListed => _say(509);

  @override
  String get catalogErrorNameClash => _say(510);

  @override
  String get catalogErrorUnexpected => _say(511);

  @override
  String get repositoryGeneric => _say(512);

  @override
  String get addonGeneric => _say(513);

  @override
  String extensionsNewRepositoriesCount(int count) => _fill(514, [count]);

  @override
  String get searchNoExtensions => _say(515);

  @override
  String get searchSectionLoadFailed => _say(516);

  @override
  String get extensionFailedTimeout => _say(517);

  @override
  String get extensionFailedCheck => _say(518);

  @override
  String get extensionFailedOffline => _say(519);

  @override
  String get extensionCutShort => _say(520);

  @override
  String get titleMissing => _say(521);

  @override
  String get titleExtensionFailed => _say(522);

  @override
  String get titleWaiting => _say(523);

  @override
  String get titleNotDescribed => _say(524);

  @override
  String get noStreamsFound => _say(525);

  @override
  String get checkingDebrid => _say(526);

  @override
  String get titleNeedsTmdbKey => _say(527);

  @override
  String get titleTmdbKeyRefused => _say(528);

  @override
  String get titleNoDetails => _say(529);

  @override
  String get titleNotLinked => _say(530);

  @override
  String get gridEmpty => _say(531);

  @override
  String get gridLoadFailed => _say(532);

  @override
  String get gridMoreFailed => _say(533);

  @override
  String get gridUnavailable => _say(534);

  @override
  String get chooseProvider => _say(535);

  @override
  String get homeFirstRunTitle => _say(536);

  @override
  String get homeFirstRunBody => _say(537);

  @override
  String get homeStepAddRepository => _say(538);

  @override
  String get homeStepInstallProvider => _say(539);

  @override
  String get homeSelectBody => _say(540);

  @override
  String get homeNothingTitle => _say(541);

  @override
  String get homeNothingBody => _say(542);

  @override
  String get exploreTitles => _say(543);

  @override
  String homeUnavailableTitle(String provider) => _fill(544, [provider]);

  @override
  String get homeUnavailableBody => _say(545);

  @override
  String homeLoadFailedTitle(String provider) => _fill(546, [provider]);

  @override
  String get youreOffline => _say(547);

  @override
  String get wifiSignInTitle => _say(548);

  @override
  String get wifiSignInBody => _say(549);

  @override
  String get wifiSignInOpen => _say(550);

  @override
  String get wifiSignInNotOpened => _say(551);

  @override
  String homeProviderEmpty(String provider) => _fill(552, [provider]);

  @override
  String get homeOfflineSaved => _say(553);

  @override
  String get homeUpdateFailedSaved => _say(554);

  @override
  String get homeOneProviderAtATime => _say(555);

  @override
  String get homeShowNothing => _say(556);

  @override
  String get searchProviders => _say(557);

  @override
  String get addToBookmarks => _say(558);

  @override
  String get removeFromBookmarks => _say(559);

  @override
  String get bookmarkAddFailed => _say(560);

  @override
  String get moreOptions => _say(561);

  @override
  String get keyHintEnter => _say(562);

  @override
  String get keyHintDelete => _say(563);

  @override
  String homeSlidePosition(int number, int count) => _fill(564, [number, count]);

  @override
  String get homePauseSlideshow => _say(565);

  @override
  String get homePlaySlideshow => _say(566);

  @override
  String get homeMoreInfo => _say(567);

  @override
  String get viewDetailsAction => _say(568);

  @override
  String get clearWatchHistoryTitle => _say(569);

  @override
  String get clearWatchHistoryBody => _say(570);

  @override
  String homeMinutesLeft(int minutes) => _fill(571, [minutes]);

  @override
  String get homeLiveChannel => _say(572);

  @override
  String get removeFromHistoryAction => _say(573);

  @override
  String get removeFromTraktAction => _say(574);

  @override
  String get syncedFromTrakt => _say(575);

  @override
  String removeFromTraktTitle(String title) => _fill(576, [title]);

  @override
  String get removeFromTraktBody => _say(577);

  @override
  String get syncedRemoveFailed => _say(578);

  @override
  String searchResultsFor(String query) => _fill(579, [query]);

  @override
  String get searchScopeAll => _say(580);

  @override
  String searchOnlyProvider(String provider) => _fill(581, [provider]);

  @override
  String get searchClearQuery => _say(582);

  @override
  String get searchChipPending => _say(583);

  @override
  String get searchChipNone => _say(584);

  @override
  String get searchChipFailed => _say(585);

  @override
  String get searchChipFailedRetry => _say(586);

  @override
  String searchChipCutShortRetry(int count) => _fill(587, [count]);

  @override
  String searchChipLabelResults(String provider, int count) => _fill(588, [provider, count]);

  @override
  String searchChipLabelSearching(String provider) => _fill(589, [provider]);

  @override
  String searchChipLabelNone(String provider) => _fill(590, [provider]);

  @override
  String searchChipLabelFailed(String provider) => _fill(591, [provider]);

  @override
  String searchChipLabelFailedRetry(String provider) => _fill(592, [provider]);

  @override
  String searchChipLabelCutShortRetry(String provider, int count) => _fill(593, [provider, count]);

  @override
  String searchSectionResults(int count) => _fill(594, [count]);

  @override
  String get searchTypeLive => _say(595);

  @override
  String searchHitCaption(String type, String year) => _fill(596, [type, year]);

  @override
  String get searchIdleTitle => _say(597);

  @override
  String searchNoResultsFor(String query) => _fill(598, [query]);

  @override
  String get searchAllProviders => _say(599);

  @override
  String get searchFailedTitle => _say(600);

  @override
  String get searchSuggestions => _say(601);

  @override
  String get searchClearRecents => _say(602);

  @override
  String get searchClearRecentsTitle => _say(603);

  @override
  String get searchClearRecentsBody => _say(604);

  @override
  String searchFillSuggestion(String title) => _fill(605, [title]);

  @override
  String get clearRecentSearches => _say(606);

  @override
  String get searchBackClears => _say(607);

  @override
  String get letterGridSpace => _say(608);

  @override
  String get letterGridBackspace => _say(609);

  @override
  String get letterGridKeyboard => _say(610);

  @override
  String get exploreFilters => _say(611);

  @override
  String exploreFiltersActive(int count) => _fill(612, [count]);

  @override
  String get exploreGenre => _say(613);

  @override
  String get exploreYear => _say(614);

  @override
  String get exploreRating => _say(615);

  @override
  String get exploreTitleLanguage => _say(616);

  @override
  String get exploreAnyGenre => _say(617);

  @override
  String get exploreAnyYear => _say(618);

  @override
  String get exploreAnyRating => _say(619);

  @override
  String exploreRatingAtLeast(int rating) => _fill(620, [rating]);

  @override
  String exploreLanguageChip(String language) => _fill(621, [language]);

  @override
  String exploreTitleLanguageChip(String language) => _fill(622, [language]);

  @override
  String get exploreClear => _say(623);

  @override
  String get exploreDone => _say(624);

  @override
  String get exploreRemoveFilter => _say(625);

  @override
  String get exploreTitleRomaji => _say(626);

  @override
  String get exploreTitleNative => _say(627);

  @override
  String get exploreTrendingTvShows => _say(628);

  @override
  String get exploreAiringToday => _say(629);

  @override
  String get exploreAnimeTrending => _say(630);

  @override
  String get exploreAnimeAiredRecently => _say(631);

  @override
  String get exploreAnimeTopSeason => _say(632);

  @override
  String get exploreAnimeBestLastSeason => _say(633);

  @override
  String get exploreNeedsTmdbKey => _say(634);

  @override
  String get exploreNeedsTmdbKeyHint => _say(635);

  @override
  String get exploreRowFailed => _say(636);

  @override
  String get exploreLoadFailed => _say(637);

  @override
  String exploreRated(String score) => _fill(638, [score]);

  @override
  String get titleTmdbUnreachable => _say(639);

  @override
  String get sourcesCached => _say(640);

  @override
  String get sourcesOpensApp => _say(641);

  @override
  String get libraryHistory => _say(642);

  @override
  String get libraryNoDownloadsHint => _say(643);

  @override
  String get libraryNoBookmarks => _say(644);

  @override
  String get libraryNoBookmarksHint => _say(645);

  @override
  String get libraryNoHistory => _say(646);

  @override
  String get libraryNoHistoryHint => _say(647);

  @override
  String get libraryDownloadsFailed => _say(648);

  @override
  String get libraryBookmarksFailed => _say(649);

  @override
  String get libraryHistoryFailed => _say(650);

  @override
  String get bookmark => _say(651);

  @override
  String get settingsFullScreenLine => _say(652);

  @override
  String get settingsGeneralLine => _say(653);

  @override
  String get settingsSystemDefault => _say(654);

  @override
  String get settingsWatchHistoryOn => _say(655);

  @override
  String get searchChipSiteCheck => _say(656);

  @override
  String searchChipLabelSiteCheck(String provider) => _fill(657, [provider]);

  @override
  String get searchCheckStateChecking => _say(658);

  @override
  String get searchCheckStateOpening => _say(659);

  @override
  String get sourcesOpen => _say(660);

  @override
  String get sourcesPeerToPeer => _say(661);

  @override
  String extensionFailedBlocked(String host) => _fill(662, [host]);

  @override
  String extensionFailedHttp(String host, String status) => _fill(663, [host, status]);

  @override
  String get extensionNotHandled => _say(664);

  @override
  String sourcesOfSystem(String system) => _fill(665, [system]);

  @override
  String get sourcesAsking => _say(666);

  @override
  String get sourcesSearchingLinks => _say(667);

  @override
  String sourcesFromAddons(int links, int addons) => _fill(668, [links, addons]);

  @override
  String sourcesFound(int count) => _fill(669, [count]);

  @override
  String sourcesCount(int count) => _fill(670, [count]);

  @override
  String sourcesCountUnavailable(int count, int unavailable) => _fill(671, [count, unavailable]);

  @override
  String sourcesWorking(int count) => _fill(672, [count]);

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) => _fill(673, [working, unavailable]);

  @override
  String sourcesUnavailable(int count) => _fill(674, [count]);

  @override
  String get sourcesTopPick => _say(675);

  @override
  String sourcesReady(int count) => _fill(676, [count]);

  @override
  String get sourcesTested => _say(677);

  @override
  String get sourcesDirect => _say(678);

  @override
  String get sourcesNoneForTitle => _say(679);

  @override
  String get sourcesWaiting => _say(680);

  @override
  String sourcesBlocked(int status) => _fill(681, [status]);

  @override
  String sourcesNotFound(int status) => _fill(682, [status]);

  @override
  String get sourcesUnreachable => _say(683);

  @override
  String get sourcesTimedOut => _say(684);

  @override
  String get sourcesClearFilters => _say(685);

  @override
  String get sourcesEmptyNoneOn => _say(686);

  @override
  String get sourcesEmptyNoId => _say(687);

  @override
  String get sourcesEmptyNotHandledAddons => _say(688);

  @override
  String get sourcesEmptyNotHandledScrapers => _say(689);

  @override
  String get sourcesEmptyNotHandledBoth => _say(690);

  @override
  String get sourcesEmptyNothingFoundAddons => _say(691);

  @override
  String get sourcesEmptyNothingFoundBoth => _say(692);

  @override
  String get sourcesEmptyAllFailedAddons => _say(693);

  @override
  String get sourcesEmptyAllFailedBoth => _say(694);

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) => _fill(695, [failed, total]);

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) => _fill(696, [failed, total]);

  @override
  String get bookmarkRemoved => _say(697);

  @override
  String get libraryUndo => _say(698);

  @override
  String get libraryCantOpen => _say(699);

  @override
  String get libraryRemoveFailed => _say(700);

  @override
  String get libraryStillLoading => _say(701);

  @override
  String get historyTitle => _say(702);

  @override
  String get historyOff => _say(703);

  @override
  String get libraryDownloadQueue => _say(704);

  @override
  String get libraryInProgress => _say(705);

  @override
  String libraryCountDownloading(int count) => _fill(706, [count]);

  @override
  String libraryCountQueued(int count) => _fill(707, [count]);

  @override
  String libraryCountWaiting(int count) => _fill(708, [count]);

  @override
  String libraryCountPaused(int count) => _fill(709, [count]);

  @override
  String libraryCountFailed(int count) => _fill(710, [count]);

  @override
  String libraryCountDone(int count) => _fill(711, [count]);

  @override
  String get libraryStatusQueued => _say(712);

  @override
  String get libraryStatusStarting => _say(713);

  @override
  String get libraryStatusWaiting => _say(714);

  @override
  String get libraryReasonNoSpace => _say(715);

  @override
  String get libraryReasonConnection => _say(716);

  @override
  String get libraryReasonNoAccess => _say(717);

  @override
  String get libraryReasonLink => _say(718);

  @override
  String get libraryReasonNoLink => _say(719);

  @override
  String get libraryFindsLink => _say(720);

  @override
  String get libraryReasonUnsupported => _say(721);

  @override
  String get libraryFileGone => _say(722);

  @override
  String get libraryFileOutOfReach => _say(723);

  @override
  String libraryEpisodeNamed(String number, String name) => _fill(724, [number, name]);

  @override
  String get libraryShowEpisodes => _say(725);

  @override
  String get libraryHideEpisodes => _say(726);

  @override
  String libraryArrived(String received, String total) => _fill(727, [received, total]);

  @override
  String libraryArrivedAbout(String received, String total) => _fill(728, [received, total]);

  @override
  String librarySizeGb(String size) => _fill(729, [size]);

  @override
  String librarySizeMb(String size) => _fill(730, [size]);

  @override
  String librarySizeAbout(String size) => _fill(731, [size]);

  @override
  String get settingsGroupPreferences => _say(732);

  @override
  String get settingsGroupApp => _say(733);

  @override
  String get settingsSkystreamLine => _say(734);

  @override
  String get settingsNuvioLine => _say(735);

  @override
  String get settingsStremioLine => _say(736);

  @override
  String get settingsAppLine => _say(737);

  @override
  String get settingsAboutLine => _say(738);

  @override
  String get settingsNotSaved => _say(739);

  @override
  String get settingsSkystream => _say(740);

  @override
  String get settingsApp => _say(741);

  @override
  String sourceNumber(int number) => _fill(742, [number]);

  @override
  String get librarySelect => _say(743);

  @override
  String librarySelectedCount(int count) => _fill(744, [count]);

  @override
  String librarySelectedOf(int selected, int count) => _fill(745, [selected, count]);

  @override
  String get librarySelectAll => _say(746);

  @override
  String get libraryDeselectAll => _say(747);

  @override
  String get libraryCancelSelection => _say(748);

  @override
  String get librarySelectDone => _say(749);

  @override
  String get libraryDeleteSelected => _say(750);

  @override
  String libraryDeleteCount(int count) => _fill(751, [count]);

  @override
  String get libraryDeleteOne => _say(752);

  @override
  String libraryDeleteEpisodes(int count) => _fill(753, [count]);

  @override
  String libraryDeleteDownloads(int count) => _fill(754, [count]);

  @override
  String libraryDeleteOneBody(String name) => _fill(755, [name]);

  @override
  String libraryDeleteManyBody(int count) => _fill(756, [count]);

  @override
  String libraryDeleteFrees(String size) => _fill(757, [size]);

  @override
  String libraryDeletePartBody(String name) => _fill(758, [name]);

  @override
  String libraryDeletePartsBody(int count) => _fill(759, [count]);

  @override
  String get libraryRemoveQuestion => _say(760);

  @override
  String libraryRemoveGone(int count) => _fill(761, [count]);

  @override
  String libraryRemoveOutOfReach(int count) => _fill(762, [count]);

  @override
  String libraryRefusedOne(String name) => _fill(763, [name]);

  @override
  String libraryRefusedMany(int count) => _fill(764, [count]);

  @override
  String libraryRefusedBody(int count) => _fill(765, [count]);

  @override
  String get libraryKeep => _say(766);

  @override
  String libraryStayOutOfReach(int count) => _fill(767, [count]);

  @override
  String libraryStayRefused(int count) => _fill(768, [count]);

  @override
  String get libraryRemoveLater => _say(769);

  @override
  String get libraryDeleted => _say(770);

  @override
  String get libraryCancelDownload => _say(771);

  @override
  String get libraryCancelQuestion => _say(772);

  @override
  String libraryCancelBody(String size) => _fill(773, [size]);

  @override
  String get libraryDownloadFailed => _say(774);

  @override
  String libraryStartFailed(int count) => _fill(775, [count]);

  @override
  String get libraryQueuedHint => _say(776);

  @override
  String get libraryWaits => _say(777);

  @override
  String get libraryWaitsNetwork => _say(778);

  @override
  String get libraryWaitsBusy => _say(779);

  @override
  String get libraryOnlyWhileOpen => _say(780);

  @override
  String get libraryReasonTooLarge => _say(781);

  @override
  String librarySpeedKb(String size) => _fill(782, [size]);

  @override
  String librarySpeedMb(String size) => _fill(783, [size]);

  @override
  String libraryTimeHours(String hours, String minutes) => _fill(784, [hours, minutes]);

  @override
  String libraryTimeMinutes(String minutes) => _fill(785, [minutes]);

  @override
  String get libraryTimeSoon => _say(786);

  @override
  String get libraryPauseAll => _say(787);

  @override
  String get libraryResumeAll => _say(788);

  @override
  String get libraryDownloadAgain => _say(789);

  @override
  String get libraryWaitingNetwork => _say(790);

  @override
  String get libraryWaitingBusy => _say(791);

  @override
  String libraryTimeLeft(String time) => _fill(792, [time]);

  @override
  String get playerReasonUnsupported => _say(793);

  @override
  String get homePreviousSlide => _say(794);

  @override
  String get homeNextSlide => _say(795);

  @override
  String get bookmarkAdded => _say(796);

  @override
  String syncedRemoved(String title) => _fill(797, [title]);

  @override
  String get exploreSource => _say(798);

  @override
  String get exploreSourceMovies => _say(799);

  @override
  String get exploreSourceMoviesFrom => _say(800);

  @override
  String get exploreSourceAnimeFrom => _say(801);

  @override
  String exploreSourceNamed(String source) => _fill(802, [source]);

  @override
  String get exploreFilterOn => _say(803);

  @override
  String get searchProvidersNone => _say(804);

  @override
  String get homeRefresh => _say(805);

  @override
  String get exploreHeroFailed => _say(806);

  @override
  String get exploreNothingMatches => _say(807);

  @override
  String get exploreNothingHere => _say(808);

  @override
  String get settingsGroupAccounts => _say(809);

  @override
  String get settingsLinkElsewhere => _say(810);

  @override
  String get settingsLinkNotOpened => _say(811);

  @override
  String libraryEpisodeVoice(String episode, String voice) => _fill(812, [episode, voice]);

  @override
  String titleEpisodeNumber(int number) => _fill(813, [number]);

  @override
  String get titleEpisodeNoName => _say(814);

  @override
  String titleEpisodesInRange(String range) => _fill(815, [range]);

  @override
  String titleSpokenRating(String score) => _fill(816, [score]);

  @override
  String titleSpokenMinutes(int count) => _fill(817, [count]);

  @override
  String titleSpokenMinutesLeft(int count) => _fill(818, [count]);

  @override
  String titlePlayerNotInstalled(String player) => _fill(819, [player]);

  @override
  String titlePlayerFailed(String player) => _fill(820, [player]);

  @override
  String titlePlayerMayFail(String player) => _fill(821, [player]);

  @override
  String get sourcesRefresh => _say(822);

  @override
  String get sourcesDetails => _say(823);

  @override
  String get sourcesDetailsHide => _say(824);

  @override
  String sourcesStatusAddons(int count) => _fill(825, [count]);

  @override
  String sourcesStatusScrapers(int count) => _fill(826, [count]);

  @override
  String sourcesStatusBoth(int count) => _fill(827, [count]);

  @override
  String sourcesTriedIds(String ids) => _fill(828, [ids]);

  @override
  String get sourcesCopy => _say(829);

  @override
  String get sourcesCopied => _say(830);

  @override
  String get sourcesWhy => _say(831);

  @override
  String get sourcesNoLink => _say(832);

  @override
  String sourcesOpenFailed(String name) => _fill(833, [name]);

  @override
  String get seasonSpecials => _say(834);

  @override
  String get libraryNoticeRunning => _say(835);

  @override
  String get libraryNoticeFinished => _say(836);

  @override
  String get libraryNoticeStopped => _say(837);

  @override
  String playerNameAndState(String name, String state) => _fill(838, [name, state]);

  @override
  String get watchParty => _say(839);

  @override
  String get partyStart => _say(840);

  @override
  String get partyAbout => _say(841);

  @override
  String get partyCode => _say(842);

  @override
  String get partyShare => _say(843);

  @override
  String partyInvitation(String title, String code) => _fill(844, [title, code]);

  @override
  String get partyHere => _say(845);

  @override
  String get partyInvite => _say(846);

  @override
  String get partyChat => _say(847);

  @override
  String partyYou(String name) => _fill(848, [name]);

  @override
  String get partyGuest => _say(849);

  @override
  String get partyHost => _say(850);

  @override
  String get partyReady => _say(851);

  @override
  String get partyLooking => _say(852);

  @override
  String get partyNoSource => _say(853);

  @override
  String get partyAway => _say(854);

  @override
  String get partyTogether => _say(855);

  @override
  String get partyHostStarts => _say(856);

  @override
  String get partyComeBack => _say(857);

  @override
  String get partyMissing => _say(858);

  @override
  String get partyByHand => _say(859);

  @override
  String get partyEveryone => _say(860);

  @override
  String get partyLeave => _say(861);

  @override
  String get partyName => _say(862);

  @override
  String get partyJoin => _say(863);

  @override
  String get partyJoinLine => _say(864);

  @override
  String get partyJoinNow => _say(865);

  @override
  String get partyCodeWrong => _say(866);

  @override
  String get partyConnecting => _say(867);

  @override
  String get partyAgain => _say(868);

  @override
  String get partyNotThere => _say(869);

  @override
  String get partyFull => _say(870);

  @override
  String get partyTooMany => _say(871);

  @override
  String get partyClosed => _say(872);

  @override
  String get partyOffline => _say(873);

  @override
  String get partyOver => _say(874);

  @override
  String get partyMessage => _say(875);

  @override
  String get partySend => _say(876);

  @override
  String get partyNoMessages => _say(877);

  @override
  String partyPaused(String name) => _fill(878, [name]);

  @override
  String get partyYouPaused => _say(879);

  @override
  String partyWaitingFor(String name) => _fill(880, [name]);

  @override
  String partyWaitingForMany(int count) => _fill(881, [count]);

  @override
  String partyPeople(int count) => _fill(882, [count]);

  @override
  String get partyOnlyHostPauses => _say(883);

  @override
  String get partyOnlyHostJumps => _say(884);

  @override
  String get partyOnlyHostPicks => _say(885);

  @override
  String get partyGoesOn => _say(886);

  @override
  String partySwitch(String title) => _fill(887, [title]);

  @override
  String get partyNoSwitch => _say(888);

  @override
  String playerOptionsSubtitles(String track) => _fill(889, [track]);

  @override
  String get playerSeekBar => _say(890);

  @override
  String playerSpokenHours(int count) => _fill(891, [count]);

  @override
  String playerSpokenMinutes(int count) => _fill(892, [count]);

  @override
  String playerSpokenSeconds(int count) => _fill(893, [count]);

  @override
  String playerSpokenPlace(String time, String length) => _fill(894, [time, length]);

  @override
  String get playerShowControls => _say(895);

  @override
  String get playerNextEpisode => _say(896);

  @override
  String playerNextEpisodeIn(int count) => _fill(897, [count]);

  @override
  String playerNextStartsAfter(int count) => _fill(898, [count]);

  @override
  String playerNextSkips(int count) => _fill(899, [count]);

  @override
  String get settingsNotSavedUndone => _say(900);

  @override
  String get settingsPlayerLine => _say(901);

  @override
  String get settingsPlayerGestures => _say(902);

  @override
  String get settingsPlayerPlayback => _say(903);

  @override
  String get settingsPlayerControls => _say(904);

  @override
  String get settingsMaximumVolume => _say(905);

  @override
  String settingsVolumeLouder(int percent) => _fill(906, [percent]);

  @override
  String settingsVolumeNoBoost(int percent) => _fill(907, [percent]);

  @override
  String get settingsMaximumVolumeHelp => _say(908);

  @override
  String get settingsQualityFilter => _say(909);

  @override
  String get settingsQualityFilterAll => _say(910);

  @override
  String get settingsQualityFilterAllLine => _say(911);

  @override
  String get settingsQualityFilterHideBelow => _say(912);

  @override
  String get settingsQualityFilterHideBelowLine => _say(913);

  @override
  String get settingsQualityFilterHideAbove => _say(914);

  @override
  String get settingsQualityFilterHideAboveLine => _say(915);

  @override
  String get settingsQualityFilterNote => _say(916);

  @override
  String get settingsSubtitlesLine => _say(917);

  @override
  String get settingsSubtitlesAppearance => _say(918);

  @override
  String get settingsSubtitlesPreview => _say(919);

  @override
  String get settingsNetworkLine => _say(920);

  @override
  String get settingsDnsLine => _say(921);

  @override
  String settingsDnsSilent(String service) => _fill(922, [service]);

  @override
  String get settingsDnsAddressNeeded => _say(923);

  @override
  String settingsDnsNoAnswer(String host) => _fill(924, [host]);

  @override
  String settingsDnsNotDns(String host) => _fill(925, [host]);

  @override
  String settingsDnsRefused(String host) => _fill(926, [host]);

  @override
  String settingsDnsBlocksAds(String host) => _fill(927, [host]);

  @override
  String get settingsSaveAnyway => _say(928);

  @override
  String get libraryFolder => _say(929);

  @override
  String get libraryFolderUsual => _say(930);

  @override
  String get libraryFolderOther => _say(931);

  @override
  String get libraryFolderOtherHint => _say(932);

  @override
  String get libraryFolderNote => _say(933);

  @override
  String get libraryFolderTrying => _say(934);

  @override
  String get libraryFolderFull => _say(935);

  @override
  String get libraryFolderNotAllowed => _say(936);

  @override
  String get libraryFolderUnwritable => _say(937);

  @override
  String get libraryFolderGone => _say(938);

  @override
  String get libraryFolderNoWindow => _say(939);

  @override
  String get libraryParallel => _say(940);

  @override
  String libraryParallelCount(int count) => _fill(941, [count]);

  @override
  String get libraryConnections => _say(942);

  @override
  String libraryConnectionsCount(int count) => _fill(943, [count]);

  @override
  String get libraryConnectionsNote => _say(944);

  @override
  String get searchMoviesAndShows => _say(945);

  @override
  String searchIn(String what) => _fill(946, [what]);

  @override
  String searchStatusProviders(int count) => _fill(947, [count]);

  @override
  String searchStatusAnswered(int count) => _fill(948, [count]);

  @override
  String searchStatusAllAnswered(int count) => _fill(949, [count]);

  @override
  String searchStatusFailed(int count) => _fill(950, [count]);

  @override
  String searchStatusSiteChecks(int count) => _fill(951, [count]);

  @override
  String get searchOneSearching => _say(952);

  @override
  String get searchOneSiteCheck => _say(953);

  @override
  String searchOneSoFar(int count) => _fill(954, [count]);

  @override
  String get gridAddonGone => _say(955);

  @override
  String get gridManageAddons => _say(956);

  @override
  String get exploreSourceStremioFrom => _say(957);

  @override
  String get exploreStremio => _say(958);

  @override
  String exploreAddonCount(int count) => _fill(959, [count]);

  @override
  String exploreCatalogCount(int count) => _fill(960, [count]);

  @override
  String get exploreNoStreams => _say(961);

  @override
  String get exploreNoAddons => _say(962);

  @override
  String get exploreNoAddonsHint => _say(963);

  @override
  String get exploreNoCatalogs => _say(964);

  @override
  String get exploreNoCatalogsHint => _say(965);

  @override
  String get exploreCatalogsEmpty => _say(966);

  @override
  String get exploreSearchNone => _say(967);

  @override
  String get exploreSearchNoneHint => _say(968);

  @override
  String homeCheckRunning(String site) => _fill(969, [site]);

  @override
  String get playerPlaysFromStartOnly => _say(970);

  @override
  String get playerMinuteMissing => _say(971);

  @override
  String get playerSubtitlesNotLoaded => _say(972);

  @override
  String get playerAudioNotPlayable => _say(973);

  @override
  String get playerReasonUndecodable => _say(974);

  @override
  String get settingsDefaultPlayerNote => _say(975);

  @override
  String get settingsLinkQrCode => _say(976);

  @override
  String get accountSubtitleServices => _say(977);

  @override
  String get accountBuiltIn => _say(978);

  @override
  String get accountOwnKey => _say(979);

  @override
  String get accountKeySaved => _say(980);

  @override
  String get accountNotSet => _say(981);

  @override
  String accountSignedInAs(String name) => _fill(982, [name]);

  @override
  String accountSetUp(String service) => _fill(983, [service]);

  @override
  String get accountKeyOptional => _say(984);

  @override
  String get accountKeyNeeded => _say(985);

  @override
  String get accountBothOrNeither => _say(986);

  @override
  String get accountShowPassword => _say(987);

  @override
  String get accountCreate => _say(988);

  @override
  String get accountGetKey => _say(989);

  @override
  String get accountSubDlFetch => _say(990);

  @override
  String accountKeyUnknown(String service) => _fill(991, [service]);

  @override
  String accountSignInRefused(String service) => _fill(992, [service]);

  @override
  String accountWithoutKey(String service) => _fill(993, [service]);

  @override
  String accountNoAnswer(String service) => _fill(994, [service]);

  @override
  String accountPause(String service) => _fill(995, [service]);

  @override
  String accountPauseMinutes(String service, int minutes) => _fill(996, [service, minutes]);

  @override
  String accountBlocked(String service) => _fill(997, [service]);

  @override
  String accountBlockedTryDns(String service) => _fill(998, [service]);

  @override
  String accountUnreadable(String service) => _fill(999, [service]);

  @override
  String get accountUnprotected => _say(1000);

  @override
  String get settingsIntegrations => _say(1001);

  @override
  String get settingsIntegrationsLine => _say(1002);

  @override
  String get settingsMetadata => _say(1003);

  @override
  String get settingsSkipping => _say(1004);

  @override
  String get settingsAnimeSkip => _say(1005);

  @override
  String get settingsAnimeSkipLine => _say(1006);

  @override
  String get settingsIntroDb => _say(1007);

  @override
  String get settingsIntroDbLine => _say(1008);

  @override
  String get accountTmdbKey => _say(1009);

  @override
  String get accountTmdbNuvio => _say(1010);

  @override
  String get accountTmdbMissing => _say(1011);

  @override
  String get accountTmdbHelp => _say(1012);

  @override
  String get accountTmdbLongToken => _say(1013);

  @override
  String get accountTmdbEnter => _say(1014);

  @override
  String get accountNuvioTmdbKey => _say(1015);

  @override
  String get accountNuvioTmdbKeyLine => _say(1016);

  @override
  String get accountNuvioTmdbRemove => _say(1017);

  @override
  String get accountNuvioTmdbRemoveBody => _say(1018);

  @override
  String accountSignInEnded(String service) => _fill(1019, [service]);

  @override
  String get accountSignInAgain => _say(1020);

  @override
  String get accountTrakt => _say(1021);

  @override
  String get accountSimkl => _say(1022);

  @override
  String get accountMyAnimeList => _say(1023);

  @override
  String get accountAniList => _say(1024);

  @override
  String get accountTracking => _say(1025);

  @override
  String get accountSectionLine => _say(1026);

  @override
  String get accountConnected => _say(1027);

  @override
  String get accountNotConnected => _say(1028);

  @override
  String get accountEnded => _say(1029);

  @override
  String get accountStuck => _say(1030);

  @override
  String get accountStuckKeyring => _say(1031);

  @override
  String accountConnect(String service) => _fill(1032, [service]);

  @override
  String accountCodeHelpOpen(String service) => _fill(1033, [service]);

  @override
  String get accountCodeHelpScan => _say(1034);

  @override
  String get accountCodeHelpTv => _say(1035);

  @override
  String accountCodeOpen(String site) => _fill(1036, [site]);

  @override
  String get accountCodeCopy => _say(1037);

  @override
  String get accountCodeAsking => _say(1038);

  @override
  String accountCodeWaiting(String service) => _fill(1039, [service]);

  @override
  String accountCodeTrying(String service) => _fill(1040, [service]);

  @override
  String accountCodeNoBrowser(String address) => _fill(1041, [address]);

  @override
  String get accountCodeExpired => _say(1042);

  @override
  String get accountCodeNew => _say(1043);

  @override
  String accountDeclined(String service) => _fill(1044, [service]);

  @override
  String accountReadOnly(String service) => _fill(1045, [service]);

  @override
  String accountWrongApp(String service) => _fill(1046, [service]);

  @override
  String get accountNotKept => _say(1047);

  @override
  String get accountNoOwnBrowser => _say(1048);

  @override
  String get accountNoOwnBrowserWindows => _say(1049);

  @override
  String accountNotConnectedTitle(String service) => _fill(1050, [service]);

  @override
  String accountIsConnected(String service) => _fill(1051, [service]);

  @override
  String get accountDisconnect => _say(1052);

  @override
  String accountDisconnectAsk(String service) => _fill(1053, [service]);

  @override
  String accountDisconnectBody(String service) => _fill(1054, [service]);

  @override
  String accountDisconnectWaiting(int count) => _fill(1055, [count]);

  @override
  String accountEndedTitle(String service) => _fill(1056, [service]);

  @override
  String accountStuckTitle(String service) => _fill(1057, [service]);

  @override
  String accountRenewBody(String service) => _fill(1058, [service]);

  @override
  String accountRenewWaiting(int count) => _fill(1059, [count]);

  @override
  String get accountRenew => _say(1060);

  @override
  String get playerTooHeavy => _say(1061);

  @override
  String playerTooHeavyLighter(String options, String tab) => _fill(1062, [options, tab]);

  @override
  String get playerReasonNotSafe => _say(1063);

  @override
  String get playerReasonLinkGone => _say(1064);

  @override
  String get playerPanelSourceSoftware => _say(1065);

  @override
  String get playerPanelSourceChecked => _say(1066);

  @override
  String get playerPanelAudioUnread => _say(1067);

  @override
  String get playerPanelAudioDelayKept => _say(1068);

  @override
  String get playerPanelTrackForced => _say(1069);

  @override
  String get playerPanelTrackSdh => _say(1070);

  @override
  String get playerPanelTrackCommentary => _say(1071);

  @override
  String get playerPanelSubtitleFailed => _say(1072);

  @override
  String get playerPanelSubtitleUnread => _say(1073);

  @override
  String get playerPanelSubtitleNoEpisode => _say(1074);

  @override
  String get playerPanelSubtitleNoPicker => _say(1075);

  @override
  String get playerPanelSubtitleSecond => _say(1076);

  @override
  String get playerSearchAllLanguages => _say(1077);

  @override
  String get playerStyleStyled => _say(1078);

  @override
  String get playerStyleAsMade => _say(1079);

  @override
  String get playerStyleMine => _say(1080);

  @override
  String get playerStatsEngine => _say(1081);

  @override
  String get playerStatsPicture => _say(1082);

  @override
  String get playerStatsVideo => _say(1083);

  @override
  String get playerStatsHardware => _say(1084);

  @override
  String get playerStatsSoftware => _say(1085);

  @override
  String get playerStatsBuffer => _say(1086);

  @override
  String get playerStatsDropped => _say(1087);

  @override
  String get playerStatsRow => _say(1088);

  @override
  String get playerStatsRowLine => _say(1089);

  @override
  String get playerSeekPicturesRow => _say(1090);

  @override
  String get playerSubtitleLanguageAuto => _say(1091);

  @override
  String playerStartupTrying(String source) => _fill(1092, [source]);

  @override
  String get playerStartupChecking => _say(1093);

  @override
  String get playerStartupHeld => _say(1094);

  @override
  String get playerStartupChooseFile => _say(1095);

  @override
  String playerStartupFiles(int count) => _fill(1096, [count]);

  @override
  String get playerStartupTryAgain => _say(1097);

  @override
  String get playerStartupElsewhere => _say(1098);

  @override
  String playerStartupElsewhereIn(String player) => _fill(1099, [player]);

  @override
  String playerStartupElsewhereLost(String player, String headers) => _fill(1100, [player, headers]);

  @override
  String playerStartupElsewhereOver(String player) => _fill(1101, [player]);

  @override
  String playerStartupElsewhereMissing(String player) => _fill(1102, [player]);

  @override
  String playerStartupElsewhereFailed(String player) => _fill(1103, [player]);

  @override
  String get nuvioSearchForStreams => _say(1104);

  @override
  String get stremioSearchAddons => _say(1105);

  @override
  String sourcesDebridSending(String service) => _fill(1106, [service]);

  @override
  String get sourcesDebridReading => _say(1107);

  @override
  String sourcesDebridPreparing(String service) => _fill(1108, [service]);

  @override
  String sourcesDebridFetching(String service, int percent) => _fill(1109, [service, percent]);

  @override
  String get sourcesDebridUnlocking => _say(1110);

  @override
  String get titleForgetFailed => _say(1111);

  @override
  String get titleStillLoading => _say(1112);

  @override
  String get titleOpening => _say(1113);

  @override
  String get titleBookmarked => _say(1114);

  @override
  String get titleNameCopied => _say(1115);

  @override
  String titleRuntimeShort(int count) => _fill(1116, [count]);

  @override
  String titleRuntimeHours(int hours) => _fill(1117, [hours]);

  @override
  String titleRuntimeLong(int hours, int minutes) => _fill(1118, [hours, minutes]);

  @override
  String titleEpisodeOfSeason(int number, int season) => _fill(1119, [number, season]);

  @override
  String get titleNextEpisode => _say(1120);

  @override
  String titleAirsIn(String episode) => _fill(1121, [episode]);

  @override
  String get titleAiringNow => _say(1122);

  @override
  String titleDays(int days) => _fill(1123, [days]);

  @override
  String titleHours(int hours) => _fill(1124, [hours]);

  @override
  String get titleSortAscending => _say(1125);

  @override
  String get titleSortDescending => _say(1126);

  @override
  String titleSpokenRange(int from, int to) => _fill(1127, [from, to]);

  @override
  String titleChangeRange(String episodes) => _fill(1128, [episodes]);

  @override
  String titlePlaySpecial(String label, int episode) => _fill(1129, [label, episode]);

  @override
  String titleSpecialNumber(int episode) => _fill(1130, [episode]);

  @override
  String get titleMarkWatched => _say(1131);

  @override
  String get titleMarkUnwatched => _say(1132);

  @override
  String get titleMarkUpTo => _say(1133);

  @override
  String titleMarkedWatched(int count) => _fill(1134, [count]);

  @override
  String titleMarkedUnwatched(int count) => _fill(1135, [count]);

  @override
  String titleUndoMarks(String what) => _fill(1136, [what]);

  @override
  String titleUndoIsAbove(String what) => _fill(1137, [what]);

  @override
  String get titleMarksUndone => _say(1138);

  @override
  String get titleUndoFailed => _say(1139);

  @override
  String titleMarkNoSeason(String season) => _fill(1140, [season]);

  @override
  String get titleMarksNotSaved => _say(1141);

  @override
  String titleLoadingSeason(String season) => _fill(1142, [season]);

  @override
  String get titleSelectEpisodes => _say(1143);

  @override
  String get titleSelectThis => _say(1144);

  @override
  String titleSelectedCount(int count) => _fill(1145, [count]);

  @override
  String get titleSelectAll => _say(1146);

  @override
  String titleSelectWhole(int count) => _fill(1147, [count]);

  @override
  String get titleSelectSeasons => _say(1148);

  @override
  String get titleStopSelecting => _say(1149);

  @override
  String get titleUnwatched => _say(1150);

  @override
  String titleSelectNoSeason(String season) => _fill(1151, [season]);

  @override
  String get titleFiller => _say(1152);

  @override
  String get titleRecap => _say(1153);

  @override
  String get titleSkipFiller => _say(1154);

  @override
  String get titleSkipFillerLine => _say(1155);

  @override
  String get titleCast => _say(1156);

  @override
  String titleCastVoice(String name) => _fill(1157, [name]);

  @override
  String get titleTrailers => _say(1158);

  @override
  String get titleTrailer => _say(1159);

  @override
  String titleTrailerNumber(int number) => _fill(1160, [number]);

  @override
  String titleSourcesHaving(int having, int asked) => _fill(1161, [having, asked]);

  @override
  String titleSourcesSearched(int count) => _fill(1162, [count]);

  @override
  String titleSourcesUnanswered(int count) => _fill(1163, [count]);

  @override
  String get titleSourcesSearching => _say(1164);

  @override
  String get titleMoreLikeThis => _say(1165);

  @override
  String get nuvioChooseEpisode => _say(1166);

  @override
  String nuvioScraperCount(int count) => _fill(1167, [count]);

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) => _fill(1168, [season, episode]);

  @override
  String stremioAddonCount(int count) => _fill(1169, [count]);

  @override
  String sourcesCountNotSaved(int count, int others) => _fill(1170, [count, others]);

  @override
  String get titleTorrentsStay => _say(1171);

  @override
  String titleTorrentRefused(String player) => _fill(1172, [player]);

  @override
  String titleTorrentUnclear(String player) => _fill(1173, [player]);

  @override
  String get sourcesByHand => _say(1174);

  @override
  String get sourcesByHandHelp => _say(1175);

  @override
  String get sourcesByHandField => _say(1176);

  @override
  String get sourcesByHandNeedsKey => _say(1177);

  @override
  String get sourcesByHandImdbNeedsKey => _say(1178);

  @override
  String get sourcesByHandIsFilm => _say(1179);

  @override
  String get sourcesByHandIsSeries => _say(1180);

  @override
  String get sourcesByHandFailed => _say(1181);

  @override
  String sourcesByHandId(String id) => _fill(1182, [id]);

  @override
  String get sourcesByHandReset => _say(1183);

  @override
  String sourcesSearchingFor(String title) => _fill(1184, [title]);

  @override
  String get titleFindStreams => _say(1185);

  @override
  String get titleDirectLinks => _say(1186);

  @override
  String get titleDirectFromScrapers => _say(1187);

  @override
  String get titleDirectFromAddons => _say(1188);

  @override
  String get titleDirectFromBoth => _say(1189);

  @override
  String get titleStreamsFromAddons => _say(1190);

  @override
  String get titleNoAddonHasIt => _say(1191);

  @override
  String get titleNoDirectNotLinked => _say(1192);

  @override
  String get titleNoDirectNeedsKey => _say(1193);

  @override
  String get titleNoDirectKeyRefused => _say(1194);

  @override
  String get titleNoDirectUnreachable => _say(1195);

  @override
  String get titleDetailRelease => _say(1196);

  @override
  String get titleDetailAwards => _say(1197);

  @override
  String get titleDetailAddon => _say(1198);

  @override
  String get titleDetailImdbId => _say(1199);

  @override
  String get titleStatusRumored => _say(1200);

  @override
  String get titleStatusPlanned => _say(1201);

  @override
  String get titleStatusInProduction => _say(1202);

  @override
  String get titleStatusPostProduction => _say(1203);

  @override
  String get titleStatusReleased => _say(1204);

  @override
  String get titleStatusReturning => _say(1205);

  @override
  String get titleStatusEnded => _say(1206);

  @override
  String get titleStatusPilot => _say(1207);

  @override
  String get titleStatusNotReleased => _say(1208);

  @override
  String get titleStatusOnHiatus => _say(1209);

  @override
  String titleCreditDirector(String names) => _fill(1210, [names]);

  @override
  String titleCreditCreator(String names) => _fill(1211, [names]);

  @override
  String titleCreditWriter(String names) => _fill(1212, [names]);

  @override
  String titleNamesAndOthers(String names, int count) => _fill(1213, [names, count]);

  @override
  String get downloadIsQueued => _say(1214);

  @override
  String get downloadIsStarting => _say(1215);

  @override
  String downloadIsRunning(String percent) => _fill(1216, [percent]);

  @override
  String get downloadIsPaused => _say(1217);

  @override
  String get downloadIsWaiting => _say(1218);

  @override
  String downloadPercentSpoken(int percent) => _fill(1219, [percent]);

  @override
  String get titleDetailWriter => _say(1220);

  @override
  String get titleProduction => _say(1221);

  @override
  String titleTagline(String tagline) => _fill(1222, [tagline]);

  @override
  String get titleSelectSource => _say(1223);

  @override
  String get titleDownloadChecking => _say(1224);

  @override
  String get titleDownloadSizeUnknown => _say(1225);

  @override
  String get titleDownloadToUsual => _say(1226);

  @override
  String titleDownloadToFolder(String folder) => _fill(1227, [folder]);

  @override
  String get titleDownloadToApp => _say(1228);

  @override
  String get titleDownloadNone => _say(1229);

  @override
  String get titleDownloadBegun => _say(1230);

  @override
  String titleDownloadMore(int count) => _fill(1231, [count]);

  @override
  String titleDownloadFirstOf(int count) => _fill(1232, [count]);

  @override
  String titleDownloadsBegun(int count) => _fill(1233, [count]);

  @override
  String titleDownloadsBegunSome(int count, int total) => _fill(1234, [count, total]);

  @override
  String get titleDownloadOpenSettings => _say(1235);

  @override
  String get titleNoEpisodesNotLinked => _say(1236);

  @override
  String get titleNoEpisodesNeedsKey => _say(1237);

  @override
  String get titleNoEpisodesKeyRefused => _say(1238);

  @override
  String get titleNoEpisodesUnreachable => _say(1239);

  @override
  String get titleCopyOutOfReach => _say(1240);

  @override
  String get titleSelectEpisode => _say(1241);

  @override
  String get playerReasonLinkNotRenewed => _say(1242);

  @override
  String get extFilesMissing => _say(1243);

  @override
  String get extFaultEmpty => _say(1244);

  @override
  String get extFaultEmptyAddress => _say(1245);

  @override
  String get extFaultBadAddress => _say(1246);

  @override
  String get extFaultNoAddress => _say(1247);

  @override
  String get extFaultUnknownCode => _say(1248);

  @override
  String get extFaultCodeServiceBusy => _say(1249);

  @override
  String extFaultWebPage(String what) => _fill(1250, [what]);

  @override
  String extFaultNotARepository(String what) => _fill(1251, [what]);

  @override
  String get extFaultBroken => _say(1252);

  @override
  String get extFaultChangedKind => _say(1253);

  @override
  String get extFollowAgain => _say(1254);

  @override
  String get extFaultEmptyList => _say(1255);

  @override
  String extFaultTooMany(String count) => _fill(1256, [count]);

  @override
  String extFaultNoHost(String known, String host) => _fill(1257, [known, host]);

  @override
  String extFaultNoConnection(String known, String host) => _fill(1258, [known, host]);

  @override
  String extFaultTimeout(String known, String host) => _fill(1259, [known, host]);

  @override
  String extFaultInsecure(String known, String host) => _fill(1260, [known, host]);

  @override
  String extFaultGithubProxy(String reason) => _fill(1261, [reason]);

  @override
  String get extFaultNotFound => _say(1262);

  @override
  String extFaultRefused(String known, String host) => _fill(1263, [known, host]);

  @override
  String extFaultRateLimited(String known, String host) => _fill(1264, [known, host]);

  @override
  String extFaultServerError(String known, String host, String number) => _fill(1265, [known, host, number]);

  @override
  String extFaultTooLarge(String size) => _fill(1266, [size]);

  @override
  String get extFaultNoRoom => _say(1267);

  @override
  String get extFaultBadDownload => _say(1268);

  @override
  String get extFaultWrongPlugin => _say(1269);

  @override
  String get extFaultNameClash => _say(1270);

  @override
  String get extFaultReservedName => _say(1271);

  @override
  String get extFaultNoSpace => _say(1272);

  @override
  String get extFaultMemory => _say(1273);

  @override
  String get extFaultHung => _say(1274);

  @override
  String get extFaultLoadFailed => _say(1275);

  @override
  String extFaultLoadFailedWhy(String words) => _fill(1276, [words]);

  @override
  String get playerPipRowOn => _say(1277);

  @override
  String get playerPictureInPicture => _say(1278);

  @override
  String get playerInPictureInPicture => _say(1279);

  @override
  String get playerBringPictureBack => _say(1280);

  @override
  String playerSpokenLeft(String time, String length) => _fill(1281, [time, length]);

  @override
  String get playerShowTimeLeft => _say(1282);

  @override
  String get playerShowTimePlayed => _say(1283);

  @override
  String get playerAutoplayNextTitle => _say(1284);

  @override
  String get playerAutoplayNextOn => _say(1285);

  @override
  String get playerAutoplayNextOff => _say(1286);

  @override
  String get settingsSkipFillerLine => _say(1287);

  @override
  String get playerBufferLength => _say(1288);

  @override
  String playerBufferLengthUpTo(int minutes) => _fill(1289, [minutes]);

  @override
  String get playerBufferLengthNote => _say(1290);

  @override
  String playerBufferLengthUpToHls(int minutes) => _fill(1291, [minutes]);

  @override
  String get playerDecoder => _say(1292);

  @override
  String get playerDecoderAutoLine => _say(1293);

  @override
  String get playerDecoderDeviceFirst => _say(1294);

  @override
  String get playerDecoderDeviceFirstLine => _say(1295);

  @override
  String get playerDecoderAppFirst => _say(1296);

  @override
  String get playerDecoderAppFirstLine => _say(1297);

  @override
  String get playerDecoderDeviceOnly => _say(1298);

  @override
  String get playerDecoderDeviceOnlyLine => _say(1299);

  @override
  String get playerDecoderAppSound => _say(1300);

  @override
  String get playerDecoderAppSoundLine => _say(1301);

  @override
  String get playerDecoderDeviceSound => _say(1302);

  @override
  String get playerDecoderDeviceSoundLine => _say(1303);

  @override
  String get playerDecoderSwitchOn => _say(1304);

  @override
  String get playerDecoderSwitchOff => _say(1305);

  @override
  String get playerNightMode => _say(1306);

  @override
  String get playerNightModeLine => _say(1307);

  @override
  String get playerNightModeNotHls => _say(1308);

  @override
  String get playerPassthrough => _say(1309);

  @override
  String get playerPassthroughAutoLine => _say(1310);

  @override
  String get playerPassthroughOffLine => _say(1311);

  @override
  String get playerPassthroughNightMode => _say(1312);

  @override
  String get playerPassthroughAppSound => _say(1313);

  @override
  String get playerAdvanced => _say(1314);

  @override
  String get playerToneMapping => _say(1315);

  @override
  String get playerToneMappingNote => _say(1316);

  @override
  String get playerDeinterlace => _say(1317);

  @override
  String get playerDeinterlaceNote => _say(1318);

  @override
  String get playerBackgroundAudio => _say(1319);

  @override
  String get playerBackgroundAudioLine => _say(1320);

  @override
  String get settingsCrashNotice => _say(1321);

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) => _fill(1322, [settings, section, page]);

  @override
  String get settingsCrashNoticeShare => _say(1323);

  @override
  String get settingsCrashNoticeSave => _say(1324);

  @override
  String get settingsResetAlso => _say(1325);

  @override
  String get settingsResetConfirm => _say(1326);

  @override
  String get settingsResetClearing => _say(1327);

  @override
  String get settingsResetDone => _say(1328);

  @override
  String get settingsResetRefused => _say(1329);

  @override
  String get settingsResetNeedsRoom => _say(1330);

  @override
  String get settingsResetPartly => _say(1331);

  @override
  String get settingsResetAgain => _say(1332);

  @override
  String get settingsFactoryStays => _say(1333);

  @override
  String get settingsFactorySure => _say(1334);

  @override
  String get settingsFactoryStopped => _say(1335);

  @override
  String get settingsFactoryDownloads => _say(1336);

  @override
  String get settingsFactoryDownloadsOff => _say(1337);

  @override
  String get settingsFactorySignIns => _say(1338);

  @override
  String get settingsFactoryRest => _say(1339);

  @override
  String get settingsFactoryRefused => _say(1340);

  @override
  String get settingsFactoryOpenSettings => _say(1341);

  @override
  String get settingsFactoryDone => _say(1342);

  @override
  String get settingsFactoryUnfinished => _say(1343);

  @override
  String get settingsResetOnly => _say(1344);

  @override
  String get settingsResetOnlyLine => _say(1345);

  @override
  String get settingsSearch => _say(1346);

  @override
  String get settingsLogs => _say(1347);

  @override
  String get settingsLogsNote => _say(1348);

  @override
  String get settingsLogsEmpty => _say(1349);

  @override
  String get settingsReportSaveAs => _say(1350);

  @override
  String get settingsReportSave => _say(1351);

  @override
  String get settingsReportSaveLine => _say(1352);

  @override
  String settingsReportSaved(String file) => _fill(1353, [file]);

  @override
  String get settingsReportFailed => _say(1354);

  @override
  String get settingsReportNotAllowed => _say(1355);

  @override
  String settingsLicenceCount(int count) => _fill(1356, [count]);

  @override
  String get settingsPoweredByFlutter => _say(1357);

  @override
  String get settingsLicencesUnread => _say(1358);

  @override
  String get settingsStorage => _say(1359);

  @override
  String get settingsCacheNotCleared => _say(1360);

  @override
  String updateYouHave(String version) => _fill(1361, [version]);

  @override
  String get updateWhatsNew => _say(1362);

  @override
  String get updateHide => _say(1363);

  @override
  String get updateHideLine => _say(1364);

  @override
  String updateReady(String version) => _fill(1365, [version]);

  @override
  String updateReadyWay(String settings, String about) => _fill(1366, [settings, about]);

  @override
  String get updateNotAllowed => _say(1367);

  @override
  String get updateNotOpened => _say(1368);

  @override
  String get updateGone => _say(1369);

  @override
  String get updateStopped => _say(1370);

  @override
  String get updateNoNetwork => _say(1371);

  @override
  String get updateDamaged => _say(1372);

  @override
  String updateNoRoom(String size) => _fill(1373, [size]);

  @override
  String get updateNoFile => _say(1374);

  @override
  String get updateOpenPage => _say(1375);

  @override
  String updateUpToDate(String when) => _fill(1376, [when]);

  @override
  String updateIsAvailable(String version) => _fill(1377, [version]);

  @override
  String updateComing(String percent) => _fill(1378, [percent]);

  @override
  String get updateReadyLine => _say(1379);

  @override
  String get updateChecking => _say(1380);

  @override
  String get updateNeverChecked => _say(1381);

  @override
  String get updateCheckNoNetwork => _say(1382);

  @override
  String get updateCheckNoAnswer => _say(1383);

  @override
  String get updateCheckTooMany => _say(1384);

  @override
  String get updateCheckUnread => _say(1385);

  @override
  String get providersAllOff => _say(1386);

  @override
  String get providersAllOffBody => _say(1387);

  @override
  String get playerKeepRunningChannel => _say(1388);

  @override
  String get playerKeepRunningTitle => _say(1389);

  @override
  String get playerKeepRunningText => _say(1390);

  @override
  String get playerKeepRunningStop => _say(1391);

  @override
  String extFaultOtherSystem(String what, String system, String page) => _fill(1392, [what, system, page]);

  @override
  String get extHubChecking => _say(1393);

  @override
  String extHubCheckingOf(int done, int total) => _fill(1394, [done, total]);

  @override
  String extHubUpdating(int count) => _fill(1395, [count]);

  @override
  String get extHubOffline => _say(1396);

  @override
  String extHubAttention(int count) => _fill(1397, [count]);

  @override
  String extHubNotCheckedOne(String name) => _fill(1398, [name]);

  @override
  String extHubNotCheckedMany(int count) => _fill(1399, [count]);

  @override
  String extHubUpdated(int count) => _fill(1400, [count]);

  @override
  String get extHubUpToDate => _say(1401);

  @override
  String get extHubAutomatic => _say(1402);

  @override
  String get extNotChecked => _say(1403);

  @override
  String extChecked(String when) => _fill(1404, [when]);

  @override
  String get extAgoNow => _say(1405);

  @override
  String extAgoMinutes(int count) => _fill(1406, [count]);

  @override
  String extAgoHours(int count) => _fill(1407, [count]);

  @override
  String extAgoDays(int count) => _fill(1408, [count]);

  @override
  String get extRowInstalling => _say(1409);

  @override
  String extRowUpdatingTo(String version) => _fill(1410, [version]);

  @override
  String get extRowUpdating => _say(1411);

  @override
  String get extRowRemoving => _say(1412);

  @override
  String get extRowLoading => _say(1413);

  @override
  String get extRowInstallFailed => _say(1414);

  @override
  String extRowUpdateFailedTo(String version) => _fill(1415, [version]);

  @override
  String get extRowUpdateFailed => _say(1416);

  @override
  String get extRowRemoveFailed => _say(1417);

  @override
  String extRowUpdatedTo(String version) => _fill(1418, [version]);

  @override
  String get extRowUpdated => _say(1419);

  @override
  String get extRowRemoved => _say(1420);

  @override
  String extRowNewer(String version) => _fill(1421, [version]);

  @override
  String extCheckRunning(String host) => _fill(1422, [host]);

  @override
  String extCheckUnreachable(String host) => _fill(1423, [host]);

  @override
  String extCheckBlocked(String host) => _fill(1424, [host]);

  @override
  String extCheckElsewhere(String host) => _fill(1425, [host]);

  @override
  String extCheckNotCleared(String host) => _fill(1426, [host]);

  @override
  String get extCheckOutdated => _say(1427);

  @override
  String extCheckRefused(String host) => _fill(1428, [host]);

  @override
  String extCheckKeepsAsking(String host) => _fill(1429, [host]);

  @override
  String get extInstallCopy => _say(1430);

  @override
  String extInstallNamed(String name) => _fill(1431, [name]);

  @override
  String extInstallCopyNamed(String name) => _fill(1432, [name]);

  @override
  String get extNotInAnyRepository => _say(1433);

  @override
  String get extBadgeDown => _say(1434);

  @override
  String get extBadgeSlow => _say(1435);

  @override
  String get extBadgeBeta => _say(1436);

  @override
  String get extBadgeNew => _say(1437);

  @override
  String extCountProviders(int count) => _fill(1438, [count]);

  @override
  String extCountInstalled(int count) => _fill(1439, [count]);

  @override
  String extCountNew(int count) => _fill(1440, [count]);

  @override
  String get extRepoEmpty => _say(1441);

  @override
  String get extRepoFailed => _say(1442);

  @override
  String extRepoFrom(String name) => _fill(1443, [name]);

  @override
  String extCollectionFollows(int count) => _fill(1444, [count]);

  @override
  String get extSectionListed => _say(1445);

  @override
  String extSearchHint(int count) => _fill(1446, [count]);

  @override
  String extNoMatch(String query) => _fill(1447, [query]);

  @override
  String get extNothingInstalled => _say(1448);

  @override
  String get extFirstRunTitle => _say(1449);

  @override
  String get extFirstRunBody => _say(1450);

  @override
  String get extAddRepository => _say(1451);

  @override
  String get refreshRepository => _say(1452);

  @override
  String extensionSystemOff(String system) => _fill(1453, [system]);

  @override
  String extFormSubtitle(String version) => _fill(1454, [version]);

  @override
  String get extFormProviders => _say(1455);

  @override
  String get extFormNoneOn => _say(1456);

  @override
  String get extFormAddress => _say(1457);

  @override
  String get extFormAddressOwn => _say(1458);

  @override
  String get extFormAddressOther => _say(1459);

  @override
  String get extFormNothing => _say(1460);

  @override
  String get extFormSwitchOn => _say(1461);

  @override
  String get extFormNotRunning => _say(1462);

  @override
  String get extFormReading => _say(1463);

  @override
  String extFormMissing(String reason) => _fill(1464, [reason]);

  @override
  String get extFormDiscardTitle => _say(1465);

  @override
  String get extFormDiscard => _say(1466);

  @override
  String get extFormKeepEditing => _say(1467);

  @override
  String get extFormNotSaved => _say(1468);

  @override
  String get extFormNoRoom => _say(1469);

  @override
  String get extFormSaved => _say(1470);

  @override
  String extFormProvidersOff(int off, int all) => _fill(1471, [off, all]);

  @override
  String extSwapUnknown(String version, String repoName) => _fill(1472, [version, repoName]);

  @override
  String extSwapKeeps(String repoName) => _fill(1473, [repoName]);

  @override
  String playerGoOnFrom(String time) => _fill(1474, [time]);

  @override
  String playerGoOnFromOtherDevice(String time) => _fill(1475, [time]);

  @override
  String extInstallFrom(String name) => _fill(1476, [name]);

  @override
  String get extDetailUpdatesFrom => _say(1477);

  @override
  String get extDetailAlsoIn => _say(1478);

  @override
  String extDetailVersionNewer(String version, String newer) => _fill(1479, [version, newer]);

  @override
  String get extDetailAuthors => _say(1480);

  @override
  String get extDetailLanguages => _say(1481);

  @override
  String get extDetailTypes => _say(1482);

  @override
  String get extDetailSize => _say(1483);

  @override
  String get extDetailPackage => _say(1484);

  @override
  String get extDetailUnlisted => _say(1485);

  @override
  String extDetailUndo(String name) => _fill(1486, [name]);

  @override
  String extRemoveBody(String name) => _fill(1487, [name]);

  @override
  String get extForget => _say(1488);

  @override
  String extForgetTitle(String name) => _fill(1489, [name]);

  @override
  String get extForgetBody => _say(1490);

  @override
  String extForgotten(String name) => _fill(1491, [name]);

  @override
  String extToastInstalled(String name) => _fill(1492, [name]);

  @override
  String extToastUpdated(String name) => _fill(1493, [name]);

  @override
  String extToastInstallFailed(String name) => _fill(1494, [name]);

  @override
  String extToastUpdateFailed(String name) => _fill(1495, [name]);

  @override
  String extToastRemoveFailed(String name) => _fill(1496, [name]);

  @override
  String extRemoveRepoGoes(int count) => _fill(1497, [count]);

  @override
  String get extRemoveRepoOnly => _say(1498);

  @override
  String get extRemoveRepoNothing => _say(1499);

  @override
  String extRemoveRepoMoves(int count, String name) => _fill(1500, [count, name]);

  @override
  String extRemoveRepoStays(int count) => _fill(1501, [count]);

  @override
  String get extRemoveRepoSettings => _say(1502);

  @override
  String extRemoveRepoUnfollows(String name) => _fill(1503, [name]);

  @override
  String get extRemoveRepoChanged => _say(1504);

  @override
  String extSwapRemoved(String version, String repoName) => _fill(1505, [version, repoName]);

  @override
  String extSwapLeft(String repoName) => _fill(1506, [repoName]);

  @override
  String get debrid => _say(1507);

  @override
  String get debridAbout => _say(1508);

  @override
  String get debridNotPremium => _say(1509);

  @override
  String debridCodeRefused(String service) => _fill(1510, [service]);

  @override
  String get debridCodeUnread => _say(1511);

  @override
  String get debridStoreUnread => _say(1512);

  @override
  String get debridService => _say(1513);

  @override
  String get debridCode => _say(1514);

  @override
  String get debridShowCode => _say(1515);

  @override
  String debridCodeFrom(String page) => _fill(1516, [page]);

  @override
  String debridCodeNeeded(String service) => _fill(1517, [service]);

  @override
  String debridCodeNeededUnread(String service) => _fill(1518, [service]);

  @override
  String get debridCodeSaved => _say(1519);

  @override
  String get debridReplace => _say(1520);

  @override
  String debridCodeWrong(String service) => _fill(1521, [service]);

  @override
  String debridNoAnswer(String service) => _fill(1522, [service]);

  @override
  String get debridOffline => _say(1523);

  @override
  String debridTrouble(String service) => _fill(1524, [service]);

  @override
  String debridTooMany(String service) => _fill(1525, [service]);

  @override
  String debridBlocked(String service) => _fill(1526, [service]);

  @override
  String debridLocked(String service) => _fill(1527, [service]);

  @override
  String debridSays(String service, String message) => _fill(1528, [service, message]);

  @override
  String debridAnswerUnread(String service) => _fill(1529, [service]);

  @override
  String get debridNotSaved => _say(1530);

  @override
  String get debridNotDeleted => _say(1531);

  @override
  String get debridCodeUnreadNote => _say(1532);

  @override
  String get debridStoreUnreadNote => _say(1533);

  @override
  String get debridDisconnectBody => _say(1534);

  @override
  String get libraryReasonDebridSignIn => _say(1535);

  @override
  String get libraryReasonDebridAccount => _say(1536);

  @override
  String get libraryReasonDebridFetch => _say(1537);

  @override
  String get libraryDebridFetches => _say(1538);

  @override
  String get libraryNoticeOpen => _say(1539);

  @override
  String libraryNoticeCount(int count) => _fill(1540, [count]);

  @override
  String libraryNoticeFinishedMany(int count) => _fill(1541, [count]);

  @override
  String libraryNoticeStoppedMany(int count) => _fill(1542, [count]);

  @override
  String get libraryNoticeNoMemory => _say(1543);

  @override
  String extInstallAll(int count) => _fill(1544, [count]);

  @override
  String get extAllInstalled => _say(1545);

  @override
  String get extStop => _say(1546);

  @override
  String extInstallingOf(int at, int total) => _fill(1547, [at, total]);

  @override
  String extCountFailed(int count) => _fill(1548, [count]);

  @override
  String get extInstallStopped => _say(1549);

  @override
  String extCountElsewhere(int count) => _fill(1550, [count]);

  @override
  String extInstalledFrom(String name) => _fill(1551, [name]);

  @override
  String get extStopFollowing => _say(1552);

  @override
  String extStopFollowingAsk(String name) => _fill(1553, [name]);

  @override
  String get extStopFollowingBody => _say(1554);

  @override
  String get extCollectionBrought => _say(1555);

  @override
  String extCollectionMissing(int count) => _fill(1556, [count]);

  @override
  String get extCollectionBroughtNone => _say(1557);

  @override
  String get extAddHelp => _say(1558);

  @override
  String get extAddField => _say(1559);

  @override
  String get extAddPaste => _say(1560);

  @override
  String get extAddNothingToPaste => _say(1561);

  @override
  String get extAddAdd => _say(1562);

  @override
  String get extAddAdding => _say(1563);

  @override
  String extAddReading(int done, int total) => _fill(1564, [done, total]);

  @override
  String extAddOpenPage(String page) => _fill(1565, [page]);

  @override
  String extAddAdded(String name, String what) => _fill(1566, [name, what]);

  @override
  String extAddAddedNamed(String name) => _fill(1567, [name]);

  @override
  String extAddFollowed(int count, String name) => _fill(1568, [count, name]);

  @override
  String extAddFollowedSome(int count, int total, String name) => _fill(1569, [count, total, name]);

  @override
  String extAddAlready(String name) => _fill(1570, [name]);

  @override
  String get extSettingsNeedsAttention => _say(1571);

  @override
  String extNewsUpdatedOne(String name) => _fill(1572, [name]);

  @override
  String extNewsUpdatedTwo(String first, String second) => _fill(1573, [first, second]);

  @override
  String extNewsUpdated(int count) => _fill(1574, [count]);

  @override
  String extNewsFreshOne(String name) => _fill(1575, [name]);

  @override
  String extNewsFreshTwo(String first, String second) => _fill(1576, [first, second]);

  @override
  String extNewsFresh(int count) => _fill(1577, [count]);

  @override
  String extNewsUpdatedExtensions(int count) => _fill(1578, [count]);

  @override
  String extNewsFreshOneExtension(String name) => _fill(1579, [name]);

  @override
  String extNewsFreshTwoExtensions(String first, String second) => _fill(1580, [first, second]);

  @override
  String extNewsFreshExtensions(int count) => _fill(1581, [count]);

  @override
  String extSwapMayKeep(String repoName) => _fill(1582, [repoName]);

  @override
  String extSwapGets(String repoName) => _fill(1583, [repoName]);

  @override
  String extSwapKeepsFor(String source, String repoName) => _fill(1584, [source, repoName]);

  @override
  String extSwapGoesBack(String repoName) => _fill(1585, [repoName]);

  @override
  String extKeptFrom(String source) => _fill(1586, [source]);

  @override
  String get extKeptOld => _say(1587);

  @override
  String get extKeptUse => _say(1588);

  @override
  String extKeptUseFrom(String source) => _fill(1589, [source]);

  @override
  String get extKeptUseOld => _say(1590);

  @override
  String extKeptTitle(String name) => _fill(1591, [name]);

  @override
  String extKeptBody(String name, String source, String repoName) => _fill(1592, [name, source, repoName]);

  @override
  String extKeptBodyOld(String name, String repoName) => _fill(1593, [name, repoName]);

  @override
  String extKeptUsed(String name) => _fill(1594, [name]);

  @override
  String get titleChannelDetails => _say(1595);

  @override
  String playerQualityLowered(String quality, String better) => _fill(1596, [quality, better]);

  @override
  String get titleDownloadByDebrid => _say(1597);

  @override
  String get titleDownloadAllByDebrid => _say(1598);

  @override
  String titleDebridRefused(String service) => _fill(1599, [service]);

  @override
  String titleDebridRefusedWay(String settings, String accounts, String debrid) => _fill(1600, [settings, accounts, debrid]);

  @override
  String extRowMoved(String name) => _fill(1601, [name]);

  @override
  String get extAboutProvider => _say(1602);

  @override
  String extHubPaused(String system) => _fill(1603, [system]);

  @override
  String get extNuvioSwitch => _say(1604);

  @override
  String get extNuvioOn => _say(1605);

  @override
  String get extNuvioOff => _say(1606);

  @override
  String get extLeftForgetOne => _say(1607);

  @override
  String get extLeftForget => _say(1608);

  @override
  String extLeftBehind(int count) => _fill(1609, [count]);

  @override
  String extLeftRow(int count) => _fill(1610, [count]);

  @override
  String extLeftTitle(int count) => _fill(1611, [count]);

  @override
  String get extLeftBody => _say(1612);

  @override
  String extLeftForgotten(int count) => _fill(1613, [count]);

  @override
  String extLeftFailed(int count) => _fill(1614, [count]);

  @override
  String get extLeftNone => _say(1615);

  @override
  String extHubUpdatingExtensions(int count) => _fill(1616, [count]);

  @override
  String get extHubOfflineExtensions => _say(1617);

  @override
  String get extHubAutomaticExtensions => _say(1618);

  @override
  String extCountExtensions(int count) => _fill(1619, [count]);

  @override
  String extSearchHintExtensions(int count) => _fill(1620, [count]);

  @override
  String extNoMatchExtensions(String query) => _fill(1621, [query]);

  @override
  String get extNothingInstalledExtensions => _say(1622);

  @override
  String get extFirstRunExtensionsTitle => _say(1623);

  @override
  String get extFirstRunExtensionsBody => _say(1624);

  @override
  String extRemoveRepoGoesExtensions(int count) => _fill(1625, [count]);

  @override
  String extRemoveRepoStaysExtensions(int count) => _fill(1626, [count]);

  @override
  String get extAboutExtension => _say(1627);

  @override
  String get extAboutScraper => _say(1628);

  @override
  String extRemoveBodyBookmarks(String name) => _fill(1629, [name]);

  @override
  String get extAddHelpLink => _say(1630);

  @override
  String get extAddsRepositories => _say(1631);

  @override
  String extNamesAndMore(String names, int count) => _fill(1632, [names, count]);

  @override
  String extRowNewerPaused(String version, String system) => _fill(1633, [version, system]);

  @override
  String extAddedBy(String name) => _fill(1634, [name]);

  @override
  String extOpenSite(String host) => _fill(1635, [host]);

  @override
  String extSupportCount(int count) => _fill(1636, [count]);

  @override
  String get extWindowOpening => _say(1637);

  @override
  String get extWindowOpeningMessages => _say(1638);

  @override
  String get extWindowNone => _say(1639);

  @override
  String get extWindowNoMessages => _say(1640);

  @override
  String get extWindowNotOpened => _say(1641);

  @override
  String get extWindowApplying => _say(1642);

  @override
  String get extWindowApplied => _say(1643);

  @override
  String get extWindowNotApplied => _say(1644);

  @override
  String get extWindowStopped => _say(1645);

  @override
  String extWhy(String what, String why) => _fill(1646, [what, why]);

  @override
  String get libraryOnlyOneHere => _say(1647);

  @override
  String get extFormPassword => _say(1648);

  @override
  String get extFormPasswordShut => _say(1649);

  @override
  String get extFormPasswordLost => _say(1650);

  @override
  String get extFormPasswordReplace => _say(1651);

  @override
  String get extFormPasswordRemove => _say(1652);

  @override
  String get extFormPasswordGoes => _say(1653);

  @override
  String get extFormPasswordEmpty => _say(1654);

  @override
  String get extFormNoNumber => _say(1655);

  @override
  String get extFormNotChosen => _say(1656);

  @override
  String get extFormDefaults => _say(1657);

  @override
  String get extFormShut => _say(1658);

  @override
  String get extFormLost => _say(1659);

  @override
  String get extFormKeyShut => _say(1660);

  @override
  String get extFormUnread => _say(1661);

  @override
  String extFormNoFields(String reason) => _fill(1662, [reason]);

  @override
  String extCountScrapers(int count) => _fill(1663, [count]);

  @override
  String extCountOn(int count) => _fill(1664, [count]);

  @override
  String extCountGone(int count) => _fill(1665, [count]);

  @override
  String get extNotCheckedNow => _say(1666);

  @override
  String extSearchHintScrapers(int count) => _fill(1667, [count]);

  @override
  String extNoMatchScrapers(String query) => _fill(1668, [query]);

  @override
  String get extNothingOn => _say(1669);

  @override
  String get extFirstRunScrapersTitle => _say(1670);

  @override
  String get extFirstRunScrapersBody => _say(1671);

  @override
  String extHubUpdatingScrapers(int count) => _fill(1672, [count]);

  @override
  String get extHubOfflineScrapers => _say(1673);

  @override
  String get extHubAutomaticScrapers => _say(1674);

  @override
  String get extTest => _say(1675);

  @override
  String get extTesting => _say(1676);

  @override
  String extTestSources(int count) => _fill(1677, [count]);

  @override
  String extTestHeight(String height) => _fill(1678, [height]);

  @override
  String get extTestNone => _say(1679);

  @override
  String get extTestNoneWhy => _say(1680);

  @override
  String get extTestFailed => _say(1681);

  @override
  String extTestFailedWhy(String reason) => _fill(1682, [reason]);

  @override
  String get extPasswordMissing => _say(1683);

  @override
  String get extPasswordMissingWhy => _say(1684);

  @override
  String extLeftOut(String name) => _fill(1685, [name]);

  @override
  String get extLeftOutWhy => _say(1686);

  @override
  String get extBadgeOffByDefault => _say(1687);

  @override
  String get extBadgeLimited => _say(1688);

  @override
  String get extBadgeNotHere => _say(1689);

  @override
  String get extMarkOffByDefault => _say(1690);

  @override
  String get extMarkLimited => _say(1691);

  @override
  String get extMarkNotHere => _say(1692);

  @override
  String get extDetailFormats => _say(1693);

  @override
  String get extTurnAllOn => _say(1694);

  @override
  String get extTurnAllOff => _say(1695);

  @override
  String extTurnedOn(int count) => _fill(1696, [count]);

  @override
  String extTurnedOff(int count) => _fill(1697, [count]);

  @override
  String get extRemoveScrapers => _say(1698);

  @override
  String extRemoveScrapersOn(int count) => _fill(1699, [count]);

  @override
  String get extAddHelpAddress => _say(1700);

  @override
  String get extAddFieldAddress => _say(1701);

  @override
  String get libraryFolderLost => _say(1702);

  @override
  String migrationPartFailed(String part) => _fill(1703, [part]);

  @override
  String get migrationPartHint => _say(1704);

  @override
  String migrationStoppedAt(String part) => _fill(1705, [part]);

  @override
  String get migrationStoppedAgain => _say(1706);

  @override
  String get migrationNoRoom => _say(1707);

  @override
  String get migrationNoRoomHint => _say(1708);

  @override
  String get migrationNoRoomOnly => _say(1709);

  @override
  String get migrationNotRead => _say(1710);

  @override
  String get migrationNotReadHint => _say(1711);

  @override
  String get migrationTryAgain => _say(1712);

  @override
  String get migrationContinue => _say(1713);

  @override
  String get migrationContinueRest => _say(1714);

  @override
  String get migrationNotNow => _say(1715);

  @override
  String get importNewsTitle => _say(1716);

  @override
  String importNewsPart(String part) => _fill(1717, [part]);

  @override
  String importNewsStays(String settings, String app) => _fill(1718, [settings, app]);

  @override
  String importNewsExtensions(int count, String settings) => _fill(1719, [count, settings]);

  @override
  String importNewsSignIns(String settings, String accounts) => _fill(1720, [settings, accounts]);

  @override
  String get homeNoPageBody => _say(1721);

  @override
  String get extAddonsTitle => _say(1722);

  @override
  String get extAddonsOrder => _say(1723);

  @override
  String get extAddonsNone => _say(1724);

  @override
  String get extAddonLink => _say(1725);

  @override
  String get extAddonHelp => _say(1726);

  @override
  String get extAddonCatalogs => _say(1727);

  @override
  String extAddonAnswered(String when) => _fill(1728, [when]);

  @override
  String extAddonNoAnswer(String when, String reason) => _fill(1729, [when, reason]);

  @override
  String get extAddonNeedsSetup => _say(1730);

  @override
  String get extAddonOffHelps => _say(1731);

  @override
  String get extAddonSetUp => _say(1732);

  @override
  String extAddonSetUpNamed(String name) => _fill(1733, [name]);

  @override
  String extAddonSetUpElsewhere(String host) => _fill(1734, [host]);

  @override
  String get extAddonConfigure => _say(1735);

  @override
  String get extAddonAgain => _say(1736);

  @override
  String extAddonAgainNamed(String name) => _fill(1737, [name]);

  @override
  String extAddonPriority(int place, int count) => _fill(1738, [place, count]);

  @override
  String get extAddonMoveUp => _say(1739);

  @override
  String get extAddonMoveDown => _say(1740);

  @override
  String get extAddonCheck => _say(1741);

  @override
  String get extAddonHelps => _say(1742);

  @override
  String get extAddonHelpsLine => _say(1743);

  @override
  String get extAddonRemoveBody => _say(1744);

  @override
  String get extAddonRemoveHelps => _say(1745);

  @override
  String extAddonReplaced(String name) => _fill(1746, [name]);

  @override
  String get extAddonServer => _say(1747);

  @override
  String get extAddonGives => _say(1748);

  @override
  String get extAddonAbout => _say(1749);

  @override
  String extAddonSearchHint(int count) => _fill(1750, [count]);

  @override
  String extAddonNoMatch(String query) => _fill(1751, [query]);

  @override
  String get extAboutCinemeta => _say(1752);

  @override
  String get extAboutOpenSubtitles => _say(1753);

  @override
  String get extDiscoverTitle => _say(1754);

  @override
  String extDiscoverFailed(String reason) => _fill(1755, [reason]);

  @override
  String get extDiscoverEmpty => _say(1756);

  @override
  String get extDiscoverOffline => _say(1757);

  @override
  String get extDiscoverUnread => _say(1758);

  @override
  String extHubCheckingAddons(int done, int total) => _fill(1759, [done, total]);

  @override
  String get extHubOfflineAddons => _say(1760);

  @override
  String extHubNotCheckedAddons(int count) => _fill(1761, [count]);

  @override
  String get extHubAutomaticAddons => _say(1762);

  @override
  String get extUpdateWebView => _say(1763);

  @override
  String get libraryAllDownloads => _say(1764);

  @override
  String extHomeShows(String name) => _fill(1765, [name]);

  @override
  String get extAddonOnExplore => _say(1766);

  @override
  String get extensionPageAsks => _say(1767);

  @override
  String get extListInstalled => _say(1768);

  @override
  String get extReposInUse => _say(1769);

  @override
  String get extReposMore => _say(1770);

  @override
  String extSearchRepositories(int count) => _fill(1771, [count]);

  @override
  String extInstalledOfTotal(int count, int total) => _fill(1772, [count, total]);

  @override
  String extOnOfTotal(int count, int total) => _fill(1773, [count, total]);

  @override
  String playerSubtitleKeyRefused(String service, String settings, String accounts) => _fill(1774, [service, settings, accounts]);

  @override
  String playerSubtitleSignInRefused(String service, String settings, String accounts) => _fill(1775, [service, settings, accounts]);

  @override
  String get extReposFollowed => _say(1776);

  @override
  String playerQualityLoweredSlow(String quality, String better) => _fill(1777, [quality, better]);

  @override
  String playerSourceChangedSlow(String source, String before) => _fill(1778, [source, before]);

  @override
  String playerTooSlowOffer(String options, String tab) => _fill(1779, [options, tab]);

  @override
  String playOnDevice(String name) => _fill(1780, [name]);

  @override
  String playOnSent(String name) => _fill(1781, [name]);

  @override
  String playOnNotReached(String name) => _fill(1782, [name]);

  @override
  String playOnRefused(String name) => _fill(1783, [name]);

  @override
  String get phoneRemote => _say(1784);

  @override
  String get phoneRemoteLineHere => _say(1785);

  @override
  String get phoneRemoteLinePhone => _say(1786);

  @override
  String get remoteAllow => _say(1787);

  @override
  String get remoteAllowLine => _say(1788);

  @override
  String get remoteStepNetwork => _say(1789);

  @override
  String remoteStepOpen(String settings, String page) => _fill(1790, [settings, page]);

  @override
  String remoteStepChoose(String name) => _fill(1791, [name]);

  @override
  String get remoteScan => _say(1792);

  @override
  String get remoteQrCode => _say(1793);

  @override
  String remoteAddressHere(String address) => _fill(1794, [address]);

  @override
  String get remoteCodeSpent => _say(1795);

  @override
  String get remotePhones => _say(1796);

  @override
  String get remotePhoneUnnamed => _say(1797);

  @override
  String get remoteForgetPhone => _say(1798);

  @override
  String get remoteForgetDevice => _say(1799);

  @override
  String get remoteNotSeen => _say(1800);

  @override
  String get remoteNotAllowed => _say(1801);

  @override
  String get remoteNotOpened => _say(1802);

  @override
  String get remoteNoNetwork => _say(1803);

  @override
  String get remoteWindows => _say(1804);

  @override
  String get remoteYourDevices => _say(1805);

  @override
  String get remoteNearby => _say(1806);

  @override
  String get remoteLooking => _say(1807);

  @override
  String remoteHowTo(String settings, String page) => _fill(1808, [settings, page]);

  @override
  String get remoteTypeAddress => _say(1809);

  @override
  String get remoteTypeAddressLine => _say(1810);

  @override
  String get remoteAddress => _say(1811);

  @override
  String get remoteAddressWrong => _say(1812);

  @override
  String get remoteNobodyThere => _say(1813);

  @override
  String remoteCodeHelp(String name) => _fill(1814, [name]);

  @override
  String get remoteConnect => _say(1815);

  @override
  String remoteInvite(String name) => _fill(1816, [name]);

  @override
  String get remoteInviteBody => _say(1817);

  @override
  String remoteInviteKnown(String name) => _fill(1818, [name]);

  @override
  String get remoteWrongCode => _say(1819);

  @override
  String remoteShowsNone(String name, String settings, String page) => _fill(1820, [name, settings, page]);

  @override
  String remoteBusy(String name) => _fill(1821, [name]);

  @override
  String remoteForgotten(String name) => _fill(1822, [name]);

  @override
  String remoteVersions(String name) => _fill(1823, [name]);

  @override
  String remoteConnecting(String name) => _fill(1824, [name]);

  @override
  String remotePlayingOn(String name) => _fill(1825, [name]);

  @override
  String remoteTitleLooking(String title) => _fill(1826, [title]);

  @override
  String remoteTitleMissing(String title) => _fill(1827, [title]);

  @override
  String get remoteButtons => _say(1828);

  @override
  String get remoteKeyboard => _say(1829);

  @override
  String remoteTypeOn(String name) => _fill(1830, [name]);

  @override
  String get remoteTypeHidden => _say(1831);

  @override
  String get remoteUp => _say(1832);

  @override
  String get remoteDown => _say(1833);

  @override
  String get profiles => _say(1834);

  @override
  String get profilesLine => _say(1835);

  @override
  String get profilesNote => _say(1836);

  @override
  String get profilesSwitch => _say(1837);

  @override
  String get profileSwitch => _say(1838);

  @override
  String get profileWho => _say(1839);

  @override
  String get profileAdd => _say(1840);

  @override
  String get profilesEdit => _say(1841);

  @override
  String get profileEdit => _say(1842);

  @override
  String get profileFirst => _say(1843);

  @override
  String profileLocked(String name) => _fill(1844, [name]);

  @override
  String get profileName => _say(1845);

  @override
  String get profileNameNeeded => _say(1846);

  @override
  String profileNameLong(int count) => _fill(1847, [count]);

  @override
  String profilesFull(int count) => _fill(1848, [count]);

  @override
  String get profilePin => _say(1849);

  @override
  String get profilePinAsked => _say(1850);

  @override
  String get profilePinChange => _say(1851);

  @override
  String profilePinOf(String name) => _fill(1852, [name]);

  @override
  String get profilePinChoose => _say(1853);

  @override
  String get profilePinAgain => _say(1854);

  @override
  String get profilePinDiffers => _say(1855);

  @override
  String get profilePinNote => _say(1856);

  @override
  String profilePinWrong(int count) => _fill(1857, [count]);

  @override
  String profilePinWait(String time) => _fill(1858, [time]);

  @override
  String profilePinDigits(int count, int all) => _fill(1859, [count, all]);

  @override
  String get profilePinDelete => _say(1860);

  @override
  String get profilePinForgot => _say(1861);

  @override
  String profileForgetTitle(String name) => _fill(1862, [name]);

  @override
  String profileEmptyTitle(String name) => _fill(1863, [name]);

  @override
  String get profileForgetBody => _say(1864);

  @override
  String get profileForget => _say(1865);

  @override
  String get profileEmpty => _say(1866);

  @override
  String get profileDelete => _say(1867);

  @override
  String profileDeleteTitle(String name) => _fill(1868, [name]);

  @override
  String get profilesResetOthers => _say(1869);

  @override
  String get profileDeleteBody => _say(1870);

  @override
  String get profileKeptApart => _say(1871);

  @override
  String get profileOwnHistory => _say(1872);

  @override
  String get profileOwnHistoryNote => _say(1873);

  @override
  String get profileOwnTrackers => _say(1874);

  @override
  String get profileShared => _say(1875);

  @override
  String get profilePinIsALock => _say(1876);

  @override
  String get profileFaceSmile => _say(1877);

  @override
  String get profileFaceLaugh => _say(1878);

  @override
  String get profileFaceShades => _say(1879);

  @override
  String get profileFaceSurprise => _say(1880);

  @override
  String get profileFaceSquint => _say(1881);

  @override
  String get profileFaceWink => _say(1882);

  @override
  String get profileFaceSleep => _say(1883);

  @override
  String get profileFaceTongue => _say(1884);

  @override
  String get backupAndSync => _say(1885);

  @override
  String get backupAndSyncLine => _say(1886);

  @override
  String get backupAndSyncLineBoth => _say(1887);

  @override
  String get backup => _say(1888);

  @override
  String get backupSave => _say(1889);

  @override
  String get backupSaveLine => _say(1890);

  @override
  String get backupRestoreFrom => _say(1891);

  @override
  String get backupRestoreFromLine => _say(1892);

  @override
  String get backupUndo => _say(1893);

  @override
  String get backupUndoLine => _say(1894);

  @override
  String get backupProtect => _say(1895);

  @override
  String get backupOpenNote => _say(1896);

  @override
  String get backupSealedNote => _say(1897);

  @override
  String get backupPasswordAgain => _say(1898);

  @override
  String backupPasswordShort(int count) => _fill(1899, [count]);

  @override
  String get backupPasswordDiffers => _say(1900);

  @override
  String get backupNobody => _say(1901);

  @override
  String get backupSaveShort => _say(1902);

  @override
  String get backupSaved => _say(1903);

  @override
  String get backupSaveFailed => _say(1904);

  @override
  String backupNoneFound(String folder) => _fill(1905, [folder]);

  @override
  String get backupOtherFile => _say(1906);

  @override
  String get backupNoWindow => _say(1907);

  @override
  String get backupNotOne => _say(1908);

  @override
  String get backupNewer => _say(1909);

  @override
  String get backupDamaged => _say(1910);

  @override
  String get backupTooLarge => _say(1911);

  @override
  String get backupOpenHelp => _say(1912);

  @override
  String get backupOpen => _say(1913);

  @override
  String get backupWrongPassword => _say(1914);

  @override
  String get backupRestore => _say(1915);

  @override
  String backupFrom(String system, String date) => _fill(1916, [system, date]);

  @override
  String backupFromDate(String date) => _fill(1917, [date]);

  @override
  String get backupTrust => _say(1918);

  @override
  String get backupHistory => _say(1919);

  @override
  String backupTitles(int count) => _fill(1920, [count]);

  @override
  String backupEpisodes(int count) => _fill(1921, [count]);

  @override
  String backupRepositories(int count) => _fill(1922, [count]);

  @override
  String get backupSettingsHold => _say(1923);

  @override
  String get backupAccountsHold => _say(1924);

  @override
  String get backupAccountsNone => _say(1925);

  @override
  String get backupNone => _say(1926);

  @override
  String get backupHere => _say(1927);

  @override
  String get backupKeep => _say(1928);

  @override
  String get backupKeepNote => _say(1929);

  @override
  String get backupReplace => _say(1930);

  @override
  String get backupNotWhole => _say(1931);

  @override
  String get backupReplaceNote => _say(1932);

  @override
  String get backupReplaceTitle => _say(1933);

  @override
  String get backupCanUndo => _say(1934);

  @override
  String get backupRestored => _say(1935);

  @override
  String backupAdded(int count) => _fill(1936, [count]);

  @override
  String backupChanged(int count) => _fill(1937, [count]);

  @override
  String backupRemoved(int count) => _fill(1938, [count]);

  @override
  String get backupNothingNew => _say(1939);

  @override
  String backupUnread(int count) => _fill(1940, [count]);

  @override
  String backupAddonsByHand(String names) => _fill(1941, [names]);

  @override
  String get backupStartsAnew => _say(1942);

  @override
  String get backupRestoreFailed => _say(1943);

  @override
  String get backupUndoTitle => _say(1944);

  @override
  String get backupUndoBody => _say(1945);

  @override
  String get backupUndoKeepsAccounts => _say(1946);

  @override
  String get backupUndone => _say(1947);

  @override
  String get collections => _say(1948);

  @override
  String get collectionsAllBookmarks => _say(1949);

  @override
  String get collectionNew => _say(1950);

  @override
  String get collectionAdd => _say(1951);

  @override
  String collectionTitles(int count) => _fill(1952, [count]);

  @override
  String get collectionName => _say(1953);

  @override
  String collectionNameFault(int count) => _fill(1954, [count]);

  @override
  String get collectionRename => _say(1955);

  @override
  String get collectionChangeOrder => _say(1956);

  @override
  String get collectionOrderByRemote => _say(1957);

  @override
  String get fieldPressOk => _say(1958);

  @override
  String get collectionOrderByHand => _say(1959);

  @override
  String collectionPlace(int number, int count) => _fill(1960, [number, count]);

  @override
  String collectionDeleteAsk(String name) => _fill(1961, [name]);

  @override
  String get collectionDeleteKeeps => _say(1962);

  @override
  String get collectionTakeOut => _say(1963);

  @override
  String collectionAdded(String name) => _fill(1964, [name]);

  @override
  String collectionTakenOut(String name) => _fill(1965, [name]);

  @override
  String get collectionEmpty => _say(1966);

  @override
  String get sync => _say(1967);

  @override
  String get syncLine => _say(1968);

  @override
  String get syncLater => _say(1969);

  @override
  String get syncWaiting => _say(1970);

  @override
  String get syncGone => _say(1971);

  @override
  String get syncTooOld => _say(1972);

  @override
  String get syncStuck => _say(1973);

  @override
  String get syncHeld => _say(1974);

  @override
  String get syncNotKept => _say(1975);

  @override
  String get syncKeyUnprotected => _say(1976);

  @override
  String get syncYourDevices => _say(1977);

  @override
  String syncSynced(String when) => _fill(1978, [when]);

  @override
  String get syncThisDevice => _say(1979);

  @override
  String get syncPhone => _say(1980);

  @override
  String get syncTablet => _say(1981);

  @override
  String get syncTv => _say(1982);

  @override
  String get syncComputer => _say(1983);

  @override
  String get syncAdd => _say(1984);

  @override
  String get syncAddLine => _say(1985);

  @override
  String get syncPicture => _say(1986);

  @override
  String get syncScan => _say(1987);

  @override
  String syncOrType(String settings, String page, String enter) => _fill(1988, [settings, page, enter]);

  @override
  String get syncOnce => _say(1989);

  @override
  String get syncRanOut => _say(1990);

  @override
  String syncCame(String name) => _fill(1991, [name]);

  @override
  String get syncEnter => _say(1992);

  @override
  String get syncEnterLine => _say(1993);

  @override
  String syncEnterHelp(String settings, String page, String add) => _fill(1994, [settings, page, add]);

  @override
  String get syncConnecting => _say(1995);

  @override
  String get syncCodeShort => _say(1996);

  @override
  String get syncCodeWrong => _say(1997);

  @override
  String get syncTooMany => _say(1998);

  @override
  String get syncTooManyToday => _say(1999);

  @override
  String get syncFull => _say(2000);

  @override
  String get syncUnreachable => _say(2001);

  @override
  String get syncAskTitle => _say(2002);

  @override
  String get syncAskShared => _say(2003);

  @override
  String get syncAskHistories => _say(2004);

  @override
  String syncAskProfile(String name) => _fill(2005, [name]);

  @override
  String get syncAskStays => _say(2006);

  @override
  String get syncAskOwn => _say(2007);

  @override
  String get syncConnect => _say(2008);

  @override
  String get syncJoined => _say(2009);

  @override
  String get syncAlready => _say(2010);

  @override
  String syncAlreadyLine(String sync) => _fill(2011, [sync]);

  @override
  String get syncOffTitle => _say(2012);

  @override
  String get syncOffLine => _say(2013);

  @override
  String get syncOffHere => _say(2014);

  @override
  String get syncOffAll => _say(2015);

  @override
  String get syncAddons => _say(2016);

  @override
  String syncAddonsBody(String page, String names) => _fill(2017, [page, names]);

  @override
  String get backupOthersToo => _say(2018);

  @override
  String backupSyncIsEasier(String sync) => _fill(2019, [sync]);

  @override
  String get settingsResetEndsSync => _say(2020);

  @override
  String get backupUndoConfirm => _say(2021);

  @override
  String get discordStatus => _say(2022);

  @override
  String get discordStatusLine => _say(2023);

  @override
  String get forYou => _say(2024);

  @override
  String get forYouLine => _say(2025);

  @override
  String get notInterested => _say(2026);

  @override
  String accountPageHelpOpen(String service) => _fill(2027, [service]);

  @override
  String get accountPageHelpTv => _say(2028);

  @override
  String accountPageNoBrowser(String address) => _fill(2029, [address]);

  @override
  String get accountTmdbKeeps => _say(2030);

  @override
  String get tmdbWatchlist => _say(2031);

  @override
  String get tmdbWatchlistAdd => _say(2032);

  @override
  String get tmdbWatchlistRemove => _say(2033);

  @override
  String get tmdbWatchlistEmpty => _say(2034);

  @override
  String get tmdbRate => _say(2035);

  @override
  String get tmdbRatingRemove => _say(2036);

  @override
  String get tmdbRatingRemoved => _say(2037);

  @override
  String tmdbStars(int count) => _fill(2038, [count]);

  @override
  String get debridServiceNames => _say(2039);

  @override
  String get importNewsDone => _say(2040);

  @override
  String get importNewsNotThisTime => _say(2041);

  @override
  String get importNewsStartsAnew => _say(2042);

  @override
  String get titleOfflineSaved => _say(2043);

  @override
  String get server => _say(2044);

  @override
  String get serverLineOurs => _say(2045);

  @override
  String serverLineOwn(String server) => _fill(2046, [server]);

  @override
  String get serverLineNone => _say(2047);

  @override
  String get serverHelp => _say(2048);

  @override
  String get serverGuide => _say(2049);

  @override
  String get serverUse => _say(2050);

  @override
  String get serverUseOurs => _say(2051);

  @override
  String get serverWantsHttps => _say(2052);

  @override
  String get serverNotReached => _say(2053);

  @override
  String get serverOther => _say(2054);

  @override
  String get serverUnready => _say(2055);

  @override
  String get serverMoveTitle => _say(2056);

  @override
  String get serverMoveBody => _say(2057);

  @override
  String syncAskServer(String server) => _fill(2058, [server]);

  @override
  String get syncAskServerOurs => _say(2059);

  @override
  String syncOtherServer(String server) => _fill(2060, [server]);

  @override
  String syncAddServer(String row, String server) => _fill(2061, [row, server]);

  @override
  String partyAskTitle(String server) => _fill(2062, [server]);

  @override
  String get partyAskBody => _say(2063);

  @override
  String partyOn(String server) => _fill(2064, [server]);

  @override
  String get partyInviteLine => _say(2065);

  @override
  String get partyInviteCopy => _say(2066);

  @override
  String partyInvitationLink(String title, String link) => _fill(2067, [title, link]);

  @override
  String get partyPasteInvitation => _say(2068);

  @override
  String get partyTryOurs => _say(2069);

  @override
  String get titleDownloadOnMobileData => _say(2070);
}
