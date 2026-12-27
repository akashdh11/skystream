// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Marathi (`mr`).
class AppLocalizationsMr extends AppLocalizations {
  AppLocalizationsMr([String locale = 'mr']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'मराठी';

  @override
  String get home => 'मुख्यपृष्ठ';

  @override
  String get search => 'शोध';

  @override
  String get explore => 'शोध घ्या';

  @override
  String get exploreAnime => 'अ‍ॅनिमे शोधा';

  @override
  String get library => 'ग्रंथालय';

  @override
  String get settings => 'सेटिंग्ज';

  @override
  String get extensions => 'एक्सटेंशन्स';

  @override
  String get retry => 'पुन्हा प्रयत्न करा';

  @override
  String get factoryReset => 'पूर्ण रिसेट';

  @override
  String get startupError => 'प्रारंभ त्रुटी';

  @override
  String get general => 'सामान्य';

  @override
  String get recordWatchHistory => 'पाहिलेला इतिहास जतन करा';

  @override
  String get fullScreenMode => 'पूर्ण स्क्रीन';

  @override
  String get defaultHomeScreen => 'डीफॉल्ट मुख्यपृष्ठ स्क्रीन';

  @override
  String get player => 'प्लेअर';

  @override
  String get defaultPlayer => 'डीफॉल्ट प्लेअर';

  @override
  String get leftGesture => 'डावी हालचाल (Gesture)';

  @override
  String get rightGesture => 'उजवी हालचाल (Gesture)';

  @override
  String get doubleTapToSeek => 'पुढे-मागे जाण्यासाठी दोनदा टॅप करा';

  @override
  String get swipeToSeek => 'पुढे-मागे जाण्यासाठी स्वाइप करा';

  @override
  String get seekDuration => 'पुढे-मागे जाण्याचा कालावधी';

  @override
  String get defaultResizeMode => 'डीफॉल्ट रिसाइझ मोड';

  @override
  String get hardwareDecoding => 'हार्डवेअर डिकोडिंग';

  @override
  String get network => 'नेटवर्क';

  @override
  String get dnsOverHttps => 'HTTPS वर DNS';

  @override
  String get dohProvider => 'DoH प्रदाता';

  @override
  String get githubProxy => 'GitHub प्रॉक्सी';

  @override
  String get githubProxySubtitle =>
      'ISP अडथळे टाळण्यासाठी विस्तार डाउनलोड jsDelivr मार्गे पाठवा.';

  @override
  String get manageExtensions => 'एक्सटेंशन्स व्यवस्थापित करा';

  @override
  String get resetDataKeepExtensions => 'डेटा रिसेट करा (एक्सटेंशन्स ठेवा)';

  @override
  String get developer => 'डेव्हलपर';

  @override
  String get developerOptions => 'डेव्हलपर पर्याय';

  @override
  String get about => 'बद्दल';

  @override
  String get version => 'आवृत्ती';

  @override
  String get openSourceLicences => 'ओपन-सोर्स परवाने';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream हे GNU GPL v3 अंतर्गत मुक्त सॉफ्टवेअर आहे';

  @override
  String get appLegalese =>
      'कॉपीराइट © 2025–2026 SkyStream चे योगदानकर्ते.\nSkyStream हे मुक्त सॉफ्टवेअर आहे: GNU General Public License, आवृत्ती 3 च्या अटींनुसार तुम्ही ते पुन्हा वितरित करू शकता आणि त्यात बदल करू शकता. त्यासोबत कोणतीही हमी मिळत नाही. त्याचा सोर्स कोड github.com/akashdh11/skystream येथे आहे.';

  @override
  String get enabled => 'सक्षम';

  @override
  String get disabled => 'अक्षम';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'आमच्या सर्व्हरमध्ये सामील व्हा';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'आमच्या चॅनेलमध्ये सामील व्हा';

  @override
  String developedBy(String name) {
    return '$name द्वारे विकसित';
  }

  @override
  String get system => 'सिस्टम';

  @override
  String get dark => 'गडद';

  @override
  String get light => 'प्रकाशमय';

  @override
  String get later => 'नंतर';

  @override
  String get updateNow => 'आत्ता अपडेट करा';

  @override
  String get save => 'जतन करा';

  @override
  String get cancel => 'रद्द करा';

  @override
  String get close => 'बंद करा';

  @override
  String get delete => 'हटवा';

  @override
  String get viewDetails => 'तपशील पहा';

  @override
  String get clearAll => 'सर्व साफ करा';

  @override
  String get all => 'सर्व';

  @override
  String get none => 'काहीही नाही';

  @override
  String get confirmDownload => 'डाउनलोडची पुष्टी करा';

  @override
  String get downloadNow => 'आत्ता डाउनलोड करा';

  @override
  String get downloadUnavailable => 'डाउनलोड उपलब्ध नाही';

  @override
  String get selectAnotherSource => 'दुसरा स्रोत निवडा';

  @override
  String get watchHistoryCleared => 'इतिहास साफ केला';

  @override
  String get downloadingUpdate => 'अपडेट डाउनलोड होत आहे…';

  @override
  String updateAvailableTag(String tag) {
    return 'अपडेट उपलब्ध आहे: $tag';
  }

  @override
  String get selectProviderToStart => 'पाहणे सुरू करण्यासाठी प्रदाता निवडा';

  @override
  String get continueWatching => 'पाहणे सुरू ठेवा';

  @override
  String get noInternetConnection => 'इंटरनेट कनेक्शन नाही';

  @override
  String get goToDownloads => 'डाउनलोड्सवर जा';

  @override
  String get selectProvider => 'प्रदाता निवडा';

  @override
  String get searchHint => 'चित्रपट, मालिका शोधा…';

  @override
  String get recentSearches => 'अलीकडील शोध';

  @override
  String removeFromSearchHistory(String query) {
    return 'शोध इतिहासामधून “$query” हटवा';
  }

  @override
  String get noResultsFound => 'निकाल सापडले नाहीत.';

  @override
  String get popularMovies => 'लोकप्रिय चित्रपट';

  @override
  String get popularTVShows => 'लोकप्रिय टीव्ही शो';

  @override
  String get newMovies => 'नवीन चित्रपट';

  @override
  String get newTVShows => 'नवीन टीव्ही शो';

  @override
  String get featuredMovies => 'वैशिष्ट्यीकृत चित्रपट';

  @override
  String get featuredTVShows => 'वैशिष्ट्यीकृत टीव्ही शो';

  @override
  String get downloads => 'डाउनलोड्स';

  @override
  String get bookmarks => 'बुकमार्क्स';

  @override
  String get noDownloadsYet => 'अद्याप कोणतेही डाउनलोड नाहीत';

  @override
  String get deleteAll => 'सर्व हटवा';

  @override
  String get completed => 'पूर्ण झाले';

  @override
  String get statusFinished => 'पूर्ण झाले';

  @override
  String get statusFailed => 'अयशस्वी';

  @override
  String get statusCanceled => 'रद्द केले';

  @override
  String get statusPaused => 'थांबवले';

  @override
  String get language => 'भाषा';

  @override
  String get english => 'इंग्रजी';

  @override
  String get hindi => 'हिंदी';

  @override
  String get kannada => 'कन्नड';

  @override
  String get unknown => 'अज्ञात';

  @override
  String get on => 'सुरू';

  @override
  String get off => 'बंद';

  @override
  String get resetDataSubtitle =>
      'सेटिंग्ज, बुकमार्क्स आणि इतिहास साफ करा, एक्सटेंशन्स ठेवा';

  @override
  String get factoryResetSubtitle => 'सर्व डेटा, सेटिंग्ज आणि एक्सटेंशन्स हटवा';

  @override
  String get developerOptionsSubtitle => 'डीबग टूल्स आणि लोकल प्ले';

  @override
  String get loading => 'लोड होत आहे…';

  @override
  String get sec => 'सेकंद';

  @override
  String get min => 'मिनिट';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count सेकंद मागे',
      one: '1 सेकंद मागे',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count सेकंद पुढे',
      one: '1 सेकंद पुढे',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'बिल्ट-इन प्लेअर';

  @override
  String get customNotSet => 'सानुकूल (सेट नाही)';

  @override
  String get left => 'डावी';

  @override
  String get right => 'उजवी';

  @override
  String size(int size) {
    return 'आकार: $size';
  }

  @override
  String get background => 'पार्श्वभूमी';

  @override
  String get customDohUrlLabel => 'सानुकूल DoH URL';

  @override
  String get enterCustomDohUrl => 'तुमचे स्वतःचे DoH URL प्रविष्ट करा';

  @override
  String get resetDataDialogTitle => 'डेटा रिसेट करायचा?';

  @override
  String get resetDataDialogContent =>
      'यामुळे सेटिंग्ज, बुकमार्क्स आणि इतिहास साफ होईल. तुमची संस्थापित एक्सटेंशन्स हटवली जाणार नाहीत.';

  @override
  String get factoryResetDialogTitle => 'पूर्ण रिसेट करायचा?';

  @override
  String get factoryResetDialogContent =>
      'यामुळे सर्व काही हटवले जाईल: बुकमार्क्स, इतिहास, सेटिंग्ज आणि सर्व एक्सटेंशन्स. हे पूर्ववत करता येणार नाही.';

  @override
  String get synopsis => 'सारांश';

  @override
  String get noDescription => 'वर्णन उपलब्ध नाही.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'हा व्हिडिओ आधीच डाउनलोड झाला आहे. आपण काय करू इच्छिता?';

  @override
  String get playNow => 'आत्ता पहा';

  @override
  String get upNext => 'पुढे';

  @override
  String get no => 'नाही';

  @override
  String get downloadPaused => 'डाउनलोड थांबवले';

  @override
  String get downloading => 'डाउनलोड होत आहे';

  @override
  String get speed => 'वेग';

  @override
  String get remaining => 'शिल्लक';

  @override
  String get resume => 'सुरू ठेवा';

  @override
  String get pause => 'थांबवा';

  @override
  String get subtitles => 'उपशीर्षके';

  @override
  String get options => 'पर्याय';

  @override
  String get noSubtitlesFound => 'कोणतीही उपशीर्षके आढळली नाहीत';

  @override
  String get playbackSpeed => 'प्लेबॅक वेग';

  @override
  String get resetDelay => 'विलंब रिसेट करा';

  @override
  String get resetToDefault => 'डीफॉल्टवर रिसेट करा';

  @override
  String get fontSize => 'फॉन्ट आकार';

  @override
  String get textColor => 'मजकूर रंग';

  @override
  String get backgroundColor => 'पार्श्वभूमी रंग';

  @override
  String get searchSubtitleNameHint => 'उपशीर्षक नाव शोधा…';

  @override
  String removeRepoConfirm(String repoName) {
    return '$repoName हटवायचे?';
  }

  @override
  String get addRepository => 'रिपॉझिटरी जोडा';

  @override
  String get installed => 'संस्थापित';

  @override
  String get repositories => 'रिपॉझिटरीज';

  @override
  String get install => 'संस्थापित करा';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'या रिपॉझिटरीमधून $pluginName संस्थापित करायचे?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'तुमच्याकडील प्रत $source या पत्त्यावरून आली आहे. तिच्या जागी $repoName या रिपॉझिटरीमधील आवृत्ती $version संस्थापित होईल आणि यापुढे अपडेट फक्त याच रिपॉझिटरीमधून येतील.';
  }

  @override
  String get error => 'त्रुटी';

  @override
  String get ok => 'ठीक आहे';

  @override
  String get movies => 'चित्रपट';

  @override
  String get series => 'मालिका';

  @override
  String get anime => 'ॲनिमे';

  @override
  String get liveStreams => 'लाइव्ह टीव्ही';

  @override
  String get debug => 'डीबग';

  @override
  String get startOver => 'पुन्हा सुरू करा';

  @override
  String get goBack => 'परत जा';

  @override
  String get restartApp => 'ॲप रीस्टार्ट करा';

  @override
  String get resolving => 'सोडवत आहे…';

  @override
  String get downloaded => 'डाउनलोड केले';

  @override
  String get download => 'डाउनलोड';

  @override
  String get streamUrl => 'स्ट्रीम URL';

  @override
  String get play => 'सुरू करा';

  @override
  String pausedAt(String time) {
    return '$time वर थांबवले';
  }

  @override
  String get confirmClearHistory =>
      'तुम्हाला खात्री आहे की तुम्ही इतिहासामधून सर्व आयटम हटवू इच्छिता?';

  @override
  String seasonWithNumber(Object number) {
    return 'सीझन $number';
  }

  @override
  String get starting => 'सुरू होत आहे…';

  @override
  String percentWatched(int percent) {
    return '$percent% पाहिले';
  }

  @override
  String get sub => 'सब';

  @override
  String get dub => 'डब';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label S$season E$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label E$episode';
  }

  @override
  String get debugTools => 'डीबग टूल्स';

  @override
  String get playLocalVideo => 'स्थानिक व्हिडिओ फाइल सुरू करा';

  @override
  String get playLocalVideoSubtitle => 'साधनावरील कोणताही व्हिडिओ सुरू करा';

  @override
  String get streamUrlSubtitle => 'नेटवर्क URL वरून सुरू करा';

  @override
  String get streamTorrent => 'टॉरेंट स्ट्रीम करा';

  @override
  String get streamTorrentSubtitle =>
      'सुरू करण्यासाठी स्थानिक टॉरेंट फाइल निवडा';

  @override
  String get enterVideoUrlHint => 'व्हिडिओ URL प्रविष्ट करा (http, magnet इ.)';

  @override
  String get networkStream => 'नेटवर्क स्ट्रीम';

  @override
  String removedFromHistory(String title) {
    return 'इतिहासामधून $title हटवले';
  }

  @override
  String get custom => 'सानुकूल';

  @override
  String get removeFromHistory => 'इतिहासामधून हटवा';

  @override
  String get live => 'थेट';

  @override
  String get volume => 'आवाज';

  @override
  String get decrease => 'कमी करा';

  @override
  String get increase => 'वाढवा';

  @override
  String get brightness => 'ब्राइटनेस';

  @override
  String get fit => 'फिट';

  @override
  String get zoom => 'झूम';

  @override
  String get stretch => 'खेचा';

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
    return '$playerName साठी स्रोत निवडा';
  }

  @override
  String get goToExtensions => 'एक्सटेंशनवर जा';

  @override
  String get availableSources => 'उपलब्ध स्रोत';

  @override
  String get seasons => 'सीझन';

  @override
  String get episodes => 'भाग';

  @override
  String get selectSourceToPlay =>
      'सुरू करण्यासाठी “उपलब्ध स्रोत” यामधून स्रोत निवडा.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString भाग',
      one: '1 भाग',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'कोणतेही भाग आढळले नाहीत';

  @override
  String get local => 'स्थानिक';

  @override
  String get remote => 'रिमोट';

  @override
  String get torrent => 'टॉरेंट';

  @override
  String get unlock => 'अनलॉक';

  @override
  String get lock => 'लॉक';

  @override
  String get sources => 'स्रोत';

  @override
  String get tracks => 'ट्रॅक';

  @override
  String get content => 'साहित्य';

  @override
  String get stats => 'आकडेवारी';

  @override
  String get resize => 'आकार बदला';

  @override
  String get next => 'पुढील';

  @override
  String get previous => 'मागील';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'फिरवा';

  @override
  String get windowed => 'विंडोड';

  @override
  String get fullscreen => 'पूर्ण स्क्रीन';

  @override
  String get movieDetails => 'चित्रपट तपशील';

  @override
  String get showDetails => 'शो तपशील';

  @override
  String get tagline => 'टॅगलाईन';

  @override
  String get status => 'स्थिती';

  @override
  String get releaseDate => 'प्रकाशन तारीख';

  @override
  String get firstAirDate => 'पहिली प्रसारण तारीख';

  @override
  String get originalLanguage => 'मूळ भाषा';

  @override
  String get originCountry => 'मूळ देश';

  @override
  String get budgetLabel => 'बजेट';

  @override
  String get revenueLabel => 'उत्पन्न';

  @override
  String get paused => 'थांबवले';

  @override
  String get watched => 'पाहिले';

  @override
  String get watching => 'पाहत आहे';

  @override
  String get lastWatched => 'शेवटी पाहिलेले';

  @override
  String get movie => 'चित्रपट';

  @override
  String get director => 'दिग्दर्शक';

  @override
  String get creator => 'निर्माता';

  @override
  String get showMore => 'अधिक वाचा';

  @override
  String get showLess => 'कमी पहा';

  @override
  String get viewAll => 'सर्व पहा';

  @override
  String get serverError => 'सर्व्हर त्रुटी. कृपया थोड्या वेळाने प्रयत्न करा.';

  @override
  String get generalError => 'काहीतरी चूक झाली आहे.';

  @override
  String get skip => 'वगळा';

  @override
  String get skipIntro => 'प्रस्तावना वगळा';

  @override
  String get skipOutro => 'शेवट वगळा';

  @override
  String get skipRecap => 'सारांश वगळा';

  @override
  String get goLive => 'थेट सुरू करा';

  @override
  String get dismiss => 'काढून टाका';

  @override
  String get trying => 'प्रयत्न करत आहे';

  @override
  String get failed => 'अयशस्वी';

  @override
  String get selected => 'निवडले';

  @override
  String get playing => 'सुरू आहे';

  @override
  String get pending => 'प्रलंबित';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'वाय-फाय आणि वायर्ड गुणवत्ता प्राधान्य';

  @override
  String get mobileQualityPreference => 'मोबाईल गुणवत्ता प्राधान्य';

  @override
  String get anyNoPreference => 'काहीही प्राधान्य नाही';

  @override
  String get accounts => 'खाती';

  @override
  String get connectionFailed => 'कनेक्शन अयशस्वी';

  @override
  String get username => 'वापरकर्ता नाव';

  @override
  String get password => 'पासवर्ड';

  @override
  String get apiKey => 'API की';

  @override
  String get email => 'ईमेल';

  @override
  String get openSubtitlesAuthSubtitle =>
      'जास्त मर्यादा आणि जाहिरातमुक्त उपशीर्षकांसाठी तुमची साइन-इन माहिती टाका.';

  @override
  String get subDlAuthSubtitle =>
      'तुमची SubDL API की टाका, किंवा खाली तुमची साइन-इन माहिती देऊन API की मिळवा.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource काहीही सेट न करता चालते, पण अधिक भरवशासाठी तुम्ही डीफॉल्टऐवजी तुमची स्वतःची अधिकृत API की जोडू शकता.';

  @override
  String get qualityNotGuaranteed =>
      'गुणवत्तेची हमी नाही. स्रोत या प्राधान्यानुसार क्रमाने लावले जातात. एखाद्या स्रोतात अनेक गुणवत्ता असतील, तर हीच किंवा हिच्याखालील सर्वात जवळची गुणवत्ता वापरली जाते. प्रत्यक्षात काय मिळते हे प्रदात्यावर अवलंबून असते.';

  @override
  String get keepSourcesOriginalOrder => 'स्रोत मूळ क्रमाने ठेवा';

  @override
  String get openLink => 'लिंक उघडा';

  @override
  String get diagnostics => 'निदान (Diagnostics)';

  @override
  String get viewLogs => 'लॉग पहा';

  @override
  String get viewLogsSubtitle => 'अनुप्रयोग क्रियाकलाप आणि त्रुटी पहा';

  @override
  String get clearCache => 'चित्रे आणि व्हिडिओंचा कॅशे साफ करा';

  @override
  String get clearCacheSubtitle =>
      'कॅशे केलेल्या चित्रांनी आणि व्हिडिओंनी व्यापलेली जागा मोकळी होते';

  @override
  String get clearCacheDialogTitle => 'कॅशे साफ करायचा?';

  @override
  String get clearCacheDialogContent =>
      'यामुळे कॅशे केलेली चित्रे आणि व्हिडिओ फाइल्स हटवल्या जातील. डाउनलोड्स, सेटिंग्ज, इतिहास आणि एक्सटेंशन्स तसेच राहतील.';

  @override
  String get clearCacheNow => 'कॅशे साफ करा';

  @override
  String get cacheCleared => 'कॅशे साफ केला';

  @override
  String get calculating => 'मोजत आहे…';

  @override
  String get playerControls => 'प्लेअर नियंत्रणे';

  @override
  String get playerControlsSubtitle =>
      'प्लेअरची नियंत्रण बटणे दाखवा किंवा लपवा';

  @override
  String get showPip => 'पिक्चर-इन-पिक्चर बटण';

  @override
  String get showResize => 'आकार बदलण्याचे बटण';

  @override
  String get showRotate => 'फिरवण्याचे बटण';

  @override
  String get showPlaybackSpeed => 'प्लेबॅक वेगाचे बटण';

  @override
  String get showVolume => 'आवाजाचे बटण';

  @override
  String get showEpisodeNavigation => 'मागील / पुढील भागाची बटणे';

  @override
  String get playerNothingToPlay => 'सुरू करण्यासाठी काहीही नाही.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'स्रोत लोड झाले नाहीत: $error';
  }

  @override
  String get playerResolutionCancelled => 'रद्द केले.';

  @override
  String get playerNoStreamsFound => 'स्रोत सापडले नाहीत.';

  @override
  String get playerDrmWidevine =>
      'हा स्रोत Widevine DRM वापरतो. त्यासाठी लागणारे परवाना मॉड्यूल या प्लेअरमध्ये नाही.';

  @override
  String get playerDrmPlayReady =>
      'हा स्रोत PlayReady DRM वापरतो. त्यासाठी लागणारे परवाना मॉड्यूल या प्लेअरमध्ये नाही.';

  @override
  String get playerDrmLicenceServer =>
      'परवाना सर्व्हरने या स्रोतासाठी वापरण्याजोगी डिक्रिप्शन की दिली नाही.';

  @override
  String get playerDrmUnknown =>
      'हा स्रोत एन्क्रिप्ट केलेला आहे आणि वापरण्याजोगी डिक्रिप्शन की मिळाली नाही.';

  @override
  String playerPlaybackFailed(String error) {
    return 'प्लेबॅक अयशस्वी: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count पैकी एकही स्रोत सुरू झाला नाही.',
      one: 'एकमेव स्रोत सुरू झाला नाही.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count पैकी एकही स्रोत सुरू झाला नाही – $reason',
      one: 'एकमेव स्रोत सुरू झाला नाही – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'टॉरेंट तयार होत आहे…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total पीअर्स · $speed · $loaded लोड झाले';
  }

  @override
  String get playerReasonTorrentNotPrepared => 'टॉरेंट तयार करता आला नाही';

  @override
  String get playerReasonNoPlayableAddress =>
      'स्रोताला सुरू करण्याजोगा पत्ता नाही';

  @override
  String get playerReasonLiveFeedDropped => 'लाइव्ह प्रसारण वारंवार तुटले';

  @override
  String get playerReasonStreamEndedEarly => 'व्हिडिओ खूप लवकर संपला';

  @override
  String get playerReasonPlaybackError => 'प्लेबॅक त्रुटी';

  @override
  String get playerReasonSourceStoppedResponding =>
      'स्रोताकडून प्रतिसाद येणे थांबले';

  @override
  String get playerReasonSourceNeverStarted => 'स्रोत सुरूच झाला नाही';

  @override
  String get playerReasonNetworkDropped => 'नेटवर्क तुटले';

  @override
  String get playerSourceReachable => 'प्रतिसाद मिळाला';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'सुरू होण्यापूर्वीच व्हिडिओ संपला';

  @override
  String playerFinished(String title) {
    return '“$title” पाहून झाले';
  }

  @override
  String get playerReconnecting => 'पुन्हा कनेक्ट होत आहे…';

  @override
  String get playerWaitingForNetwork => 'नेटवर्कची वाट पाहत आहे…';

  @override
  String get torrentStats => 'टॉरेंट आकडेवारी';

  @override
  String get original => 'मूळ आकार';

  @override
  String playerTrackNumber(int id) {
    return 'ट्रॅक $id';
  }

  @override
  String get subtitleDelay => 'उपशीर्षक विलंब';

  @override
  String get playerSourceRestoredPrevious =>
      'तो स्रोत सुरू झाला नाही. आधीचा स्रोत परत आणला.';

  @override
  String get playerTorrentFileNotReady =>
      'ती फाइल अजून सुरू करण्यासाठी तयार नाही.';

  @override
  String get torrentFiles => 'टॉरेंट फाइल्स';

  @override
  String get audio => 'ऑडिओ';

  @override
  String get noAudioTracksReported => 'कोणतेही ऑडिओ ट्रॅक मिळाले नाहीत';

  @override
  String get loadSubtitleFile => 'उपशीर्षक फाइल लोड करा';

  @override
  String get searchSubtitlesOnline => 'ऑनलाइन शोधा';

  @override
  String get subtitleLanguage => 'उपशीर्षक भाषा';

  @override
  String subtitleSearchFailed(String error) {
    return 'शोध अयशस्वी: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'उपशीर्षके मिळवण्यासाठी एखादे शीर्षक शोधा.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'उपशीर्षके सापडली नाहीत. दुसरे शीर्षक किंवा भाषा वापरून पहा, किंवा कनेक्शन तपासा.';

  @override
  String get seedsPeers => 'सीड्स / पीअर्स';

  @override
  String get subtitleAppearanceNote =>
      'बदल लगेच दिसतात. व्हिडिओ सुरू असताना प्लेअरच्या “उपशीर्षके” टॅबमधील “उपशीर्षक स्टाईल” येथेही ते करता येतात.';

  @override
  String get textSize => 'मजकूर आकार';

  @override
  String get subtitleTextColour => 'मजकूर रंग';

  @override
  String get resetSubtitleAppearance => 'उपशीर्षकांचे स्वरूप रिसेट करा';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'पुन्हा 22 आकाराचा पांढरा मजकूर';

  @override
  String get subtitlePreviewSample => 'ये रे ये रे पावसा, तुला देतो पैसा';

  @override
  String get colorWhite => 'पांढरा';

  @override
  String get colorYellow => 'पिवळा';

  @override
  String get colorCyan => 'आकाशी';

  @override
  String get colorGreen => 'हिरवा';

  @override
  String get colorMagenta => 'मॅजेंटा';

  @override
  String get colorRed => 'लाल';

  @override
  String get colorBlack => 'काळा';

  @override
  String get colorDarkGrey => 'गडद राखाडी';

  @override
  String get subtitleStyle => 'उपशीर्षक स्टाईल';

  @override
  String get subtitleBackgroundOpacity => 'पार्श्वभूमीची अपारदर्शकता';

  @override
  String get subtitleOutline => 'बाह्यरेखा';

  @override
  String get subtitleOutlineNone => 'काहीही नाही';

  @override
  String get subtitleOutlineThin => 'बारीक';

  @override
  String get subtitleOutlineNormal => 'मध्यम';

  @override
  String get subtitleOutlineThick => 'जाड';

  @override
  String get subtitlePosition => 'स्थान';

  @override
  String get subtitlePositionBottom => 'तळाशी';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'ठळक';

  @override
  String get subtitleFont => 'फॉन्ट';

  @override
  String get subtitleFontDefault => 'डीफॉल्ट';

  @override
  String get subtitleFontSerif => 'सेरिफ';

  @override
  String get subtitleFontMonospace => 'मोनोस्पेस';

  @override
  String get subtitleTextOpacity => 'मजकुराची अपारदर्शकता';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'एन्कोडिंग';

  @override
  String get subtitleEncodingAuto => 'स्वयंचलित';

  @override
  String get subtitleEncodingCentralEuropean => 'मध्य युरोपीय';

  @override
  String get subtitleEncodingCyrillic => 'सिरिलिक';

  @override
  String get subtitleEncodingWestern => 'पाश्चात्त्य';

  @override
  String get subtitleEncodingGreek => 'ग्रीक';

  @override
  String get subtitleEncodingTurkish => 'तुर्की';

  @override
  String get subtitleEncodingHebrew => 'हिब्रू';

  @override
  String get subtitleEncodingArabic => 'अरबी';

  @override
  String get subtitleEncodingBaltic => 'बाल्टिक';

  @override
  String get subtitleEncodingVietnamese => 'व्हिएतनामी';

  @override
  String get stepperDecrease => 'कमी करा';

  @override
  String get stepperIncrease => 'वाढवा';

  @override
  String get playerNowPlaying => 'आता सुरू आहे';

  @override
  String get playerQualityFilterDropped =>
      'तुमच्या गुणवत्ता प्राधान्याशी काहीही जुळले नाही, म्हणून सर्व स्रोत दाखवले आहेत.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count सीडर्स',
      one: '$count सीडर',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'फाइल्स';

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
    return '$count मिनिट';
  }

  @override
  String get audioDelay => 'ऑडिओ विलंब';

  @override
  String get subtitleSearchTitleFallback =>
      'या शीर्षकाच्या आयडीशी काहीही जुळले नाही. त्याऐवजी शीर्षकाच्या नावाशी जुळणारे निकाल दाखवत आहे.';

  @override
  String get subtitleSearchSeasonFallback =>
      'या भागासाठी उपशीर्षके नाहीत. ही संपूर्ण सीझनची आहेत, म्हणून फाइलच्या नावातील भाग क्रमांक तपासा.';

  @override
  String get sourcesSearching => 'स्क्रॅपर शोधत आहे…';

  @override
  String get sourcesEmptyFiltered => 'सध्याच्या फिल्टरशी जुळणारे स्रोत नाहीत.';

  @override
  String get sourcesEmptyAllFailed =>
      'सर्व स्क्रॅपर अयशस्वी झाले. तुमचे कनेक्शन तपासा किंवा स्क्रॅपर अपडेट करा.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'स्रोत सापडले नाहीत. अयशस्वी स्क्रॅपर: $total पैकी $failed.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'तुमच्या कोणत्याही स्क्रॅपरकडे हे शीर्षक नाही.';

  @override
  String get subtitleDefault => 'डीफॉल्ट उपशीर्षके';

  @override
  String get subtitleDefaultAuto => 'स्वयंचलित';

  @override
  String get subtitleDefaultAutoDetail =>
      'व्हिडिओ त्याच्या स्रोताने निवडलेल्या उपशीर्षकासह सुरू होतो. स्रोतात तुमची उपशीर्षक भाषा असल्यास तिला प्राधान्य मिळते.';

  @override
  String get subtitleDefaultOffDetail =>
      'व्हिडिओ उपशीर्षकाशिवाय सुरू होतो. तरीही तुम्ही प्लेअरच्या “उपशीर्षके” मेनूमधून ते सुरू करू शकता.';

  @override
  String get audioLanguage => 'ऑडिओ भाषा';

  @override
  String get audioLanguageAuto => 'स्वयंचलित';

  @override
  String get audioLanguageAutoDetail =>
      'व्हिडिओ त्याच्या स्रोताने निवडलेल्या ऑडिओसह सुरू होतो.';

  @override
  String get networkBuffer => 'नेटवर्क बफर';

  @override
  String playerGettingLinks(String plugin) {
    return '$plugin: स्रोत मिळवत आहे…';
  }

  @override
  String get playerSourceChecking => 'तपासत आहे…';

  @override
  String get playerSourceOpening => 'उघडत आहे…';

  @override
  String get playerSourceNotChecked => 'तपासले नाही';

  @override
  String get playerReasonNoAnswer => 'लिंककडून उत्तर मिळाले नाही';

  @override
  String get playerSourceUnplayable => 'सुरू होत नाही';

  @override
  String get playerSourceCannotSeek => 'फक्त सुरुवातीपासून';

  @override
  String get playerSourceNotVideo => 'व्हिडिओ नाही';

  @override
  String get nuvioPlugins => 'Nuvio प्लगइन्स';

  @override
  String get stremioAddons => 'Stremio ॲड-ऑन्स';

  @override
  String get addonSourcesSearchTooltip => 'स्रोतांमध्ये शोधा';

  @override
  String get addonSourcesCloseSearchTooltip => 'शोध बंद करा';

  @override
  String get addonSourcesSearchHint => 'ॲड-ऑन, प्रदाता, गुणवत्ता…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'CloudStream एक्सटेंशन्स';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'CloudStream (.cs3) एक्सटेंशन्स संस्थापित आणि व्यवस्थापित करा';

  @override
  String get cloudStreamOn =>
      'संस्थापित एक्सटेंशन्सचे प्रदाते मुख्यपृष्ठावर, शोधामध्ये आणि प्रदात्यांच्या यादीत दिसतात.';

  @override
  String get cloudStreamOff =>
      'बंद: CloudStream ची एक्सटेंशन्स लोड होत नाहीत आणि त्यांचे प्रदाते सर्वत्र लपवले जातात. काहीही अनइन्स्टॉल होत नाही.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count अपडेट उपलब्ध',
      one: '$count अपडेट उपलब्ध',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'हटवा';

  @override
  String cloudStreamProviders(String names) {
    return 'प्रदाते: $names';
  }

  @override
  String get cloudStreamUpdate => 'अपडेट करा';

  @override
  String cloudStreamUninstalled(String name) {
    return '$name हटवले';
  }

  @override
  String get clearanceVerify => 'पडताळणी करा';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count साइट्सवर आपोआप पडताळणी होत आहे…',
      one: '$count साइटवर आपोआप पडताळणी होत आहे…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count साइट्सना तुमची गरज आहे',
      one: '$count साइटला तुमची गरज आहे',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return 'पडताळणी झाली: $count';
  }

  @override
  String checksChecking(int count) {
    return 'पडताळणी सुरू: $count';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'पडताळणी झाली नाही: $count',
      one: 'पडताळणी झाली नाही: $count',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return '$site: पडताळणी उघडत आहे…';
  }

  @override
  String get checksVerifyAll => 'सर्व पडताळण्या करा';

  @override
  String get checksShow => 'साइट्स दाखवा';

  @override
  String get checksHide => 'साइट्स लपवा';

  @override
  String get checkStateNeedsYou => 'तुमच्याकडून झटपट पडताळणी हवी आहे';

  @override
  String get checkStateCleared => 'पडताळणी झाली';

  @override
  String get checkStateSearchingAgain => 'पडताळणी झाली · पुन्हा शोधत आहे…';

  @override
  String get checkStateUnreachable => 'साइटशी संपर्क झाला नाही';

  @override
  String get checkStateBlocked => 'साइटने अडवले; VPN शिवाय प्रयत्न करा';

  @override
  String checkStateSentElsewhere(String host) {
    return 'साइट ब्राउझरला $host येथे पाठवते; एक्सटेंशन अपडेट करण्याची गरज असू शकते';
  }

  @override
  String get checkStateStillNotCleared => 'अजून पडताळणी झालेली नाही';

  @override
  String get checkStateOutdated =>
      'या साइटवरील पडताळणीसाठी Android System WebView अपडेट करा';

  @override
  String get checkStateTooOld =>
      'या साइटवरील पडताळणीसाठी या डिव्हाइसचा ब्राउझर खूप जुना आहे';

  @override
  String get checkStateIneffective =>
      'पडताळणी झाली, पण ही साइट अजूनही SkyStream ला नकार देत आहे. काही मिनिटांनी पुन्हा प्रयत्न करा.';

  @override
  String get checkStateKeepsAsking =>
      'ही साइट पुन्हा पुन्हा विचारत आहे. नंतर किंवा VPN शिवाय प्रयत्न करा.';

  @override
  String get checkUpdateWebView => 'अपडेट करा';

  @override
  String get checkAskAgain => 'आपोआप उघडा';

  @override
  String get checkQuietNote => 'आपोआप उघडणार नाही';

  @override
  String checkMovedFrom(String site) {
    return 'आधीची साइट: $site';
  }

  @override
  String get checkCloudStreamExtension => 'एक CloudStream एक्सटेंशन';

  @override
  String checkLineChecking(String site, int seconds) {
    return '$site: आपोआप पडताळणी होत आहे… $seconds सेकंद';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site: झटपट पडताळणी हवी आहे';
  }

  @override
  String get extensionSheetCantShow =>
      'येथील मजकूर SkyStream मध्ये अजून दाखवता येत नाही.';

  @override
  String get extensionSheetClose => 'बंद करा';

  @override
  String get extensionSheetForceClose => 'सक्तीने बंद करा';

  @override
  String get extensionSheetMore => 'अधिक';

  @override
  String extensionSheetError(String error) {
    return 'एक्सटेंशनला ते करता आले नाही: $error';
  }

  @override
  String get extensionSheetFieldHint => 'येथे टाइप करा';

  @override
  String get extensionCopied => 'कॉपी केले';

  @override
  String get extensionOpenLink => 'लिंक उघडा';

  @override
  String get swipeAgainToBoost =>
      '100% च्या पुढे जाण्यासाठी पुन्हा वर स्वाइप करा';

  @override
  String get showStatusOngoing => 'सुरू आहे';

  @override
  String get showStatusCompleted => 'पूर्ण';

  @override
  String get comingSoon => 'लवकरच येत आहे';

  @override
  String episodeAirsOn(String date) {
    return '$date रोजी प्रसारण';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'सीझन $number: $name';
  }

  @override
  String castLine(String names) {
    return 'कलाकार: $names';
  }

  @override
  String get actorRoleMain => 'मुख्य';

  @override
  String get actorRoleSupporting => 'सहाय्यक';

  @override
  String get actorRoleBackground => 'दुय्यम';

  @override
  String get playerQuality => 'गुणवत्ता';

  @override
  String get playerQualityAuto => 'स्वयंचलित';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'स्वयंचलित · $height';
  }

  @override
  String get networkBufferAuto => 'स्वयंचलित (शिफारस केलेले)';

  @override
  String get networkBufferAutoHint =>
      'प्रत्येक व्हिडिओसाठी त्याच्या बिटरेट आणि या डिव्हाइसच्या मेमरीनुसार आकार ठरतो.';

  @override
  String get devQoeLog => 'QoE लॉग';

  @override
  String get devQoeLogSubtitle => 'प्लेबॅकच्या वेळा अ‍ॅप लॉगमध्ये लिहिते';

  @override
  String get playerGoLive => 'लाइव्हवर जा';

  @override
  String playerBehindLive(String time) {
    return 'लाइव्हपेक्षा $time मागे';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'डिस्प्ले: $width × $height dp, $ratio×';
  }

  @override
  String get windowMinimize => 'लहान करा';

  @override
  String get windowMaximize => 'मोठे करा';

  @override
  String get windowRestore => 'मूळ आकारात आणा';

  @override
  String get windowStayOnTop => 'नेहमी वर ठेवा';

  @override
  String get menuWindow => 'विंडो';

  @override
  String get menuStayOnTop => 'नेहमी वर ठेवा';

  @override
  String get menuDisableStayOnTop => 'नेहमी वर ठेवणे बंद करा';

  @override
  String get migrationTitle => 'तुमचे ग्रंथालय अपडेट होत आहे';

  @override
  String get migrationBody =>
      'हे अपडेटनंतर एकदाच होते. तुमचा इतिहास, बुकमार्क्स, डाउनलोड्स आणि सेटिंग्ज नवीन आवृत्तीमध्येही राहतील.';

  @override
  String migrationProgress(int step, int steps) {
    return 'टप्पा $step, एकूण $steps';
  }

  @override
  String get migrationStalled =>
      'गेल्या दोन वेळा तुमच्या ग्रंथालयाचे अपडेट पूर्ण झाले नाही.';

  @override
  String get storageNewerTitle =>
      'हे ग्रंथालय SkyStream च्या नव्या आवृत्तीचे आहे';

  @override
  String get storageNewerBody =>
      'ते उघडण्यासाठी SkyStream ची सर्वात नवीन आवृत्ती संस्थापित करा. या डिव्हाइसवर काहीही बदललेले नाही.';

  @override
  String get safeStartNotice =>
      'दोन वेळा सुरू होता न आल्याने SkyStream यावेळी एक्सटेंशन्सशिवाय सुरू झाले.';

  @override
  String get extensionsOffThisLaunch =>
      'ॲप नीट सुरू झाले नाही, म्हणून या वेळी एक्सटेंशन्स बंद आहेत. पुढच्या वेळी ती पुन्हा लोड होतील.';

  @override
  String get checkForUpdates => 'अपडेट तपासा';

  @override
  String get addAddon => 'ॲड-ऑन जोडा';

  @override
  String get switchOn => 'सुरू करा';

  @override
  String get switchOff => 'बंद करा';

  @override
  String get catalogLastCheckFailed => 'मागील तपासणी अयशस्वी झाली';

  @override
  String get catalogErrorNotARepository => 'त्या पत्त्यावर रिपॉझिटरी नाही';

  @override
  String get catalogErrorUnreachable => 'संपर्क झाला नाही';

  @override
  String get catalogErrorNeedsPerson =>
      'साइटला पडताळणी हवी आहे: साइट उघडून ती पूर्ण करा';

  @override
  String get catalogErrorTooLarge => 'लोड करण्यासाठी आकार खूप मोठा आहे';

  @override
  String get catalogErrorBadArchive => 'डाउनलोडमध्ये वापरण्याजोगे प्लगइन नाही';

  @override
  String get catalogErrorIncompatible => 'ॲपच्या या आवृत्तीसोबत चालत नाही';

  @override
  String get catalogErrorAlreadyAdded => 'हा पत्ता आधीच जोडलेला आहे';

  @override
  String get catalogErrorSystemOff => 'आधी CloudStream सुरू करा';

  @override
  String get catalogErrorNotListed => 'रिपॉझिटरीच्या यादीत आता नाव नाही';

  @override
  String get catalogErrorNameClash =>
      'यातील दोन स्क्रॅपरच्या फाइलचे नाव एकच आहे';

  @override
  String get catalogErrorUnexpected => 'काहीतरी चूक झाली';

  @override
  String get repositoryGeneric => 'रिपॉझिटरी';

  @override
  String get addonGeneric => 'ॲड-ऑन';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count नवीन रिपॉझिटरीज',
      one: '$count नवीन रिपॉझिटरी',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'शोध घेण्यासाठी एक्सटेंशन्स जोडा';

  @override
  String get searchSectionLoadFailed => 'लोड झाले नाही';

  @override
  String get extensionFailedTimeout => 'उत्तर यायला खूप वेळ लागला';

  @override
  String get extensionFailedCheck => 'साइटला पडताळणी हवी आहे';

  @override
  String get extensionFailedOffline => 'कनेक्ट झाले नाही';

  @override
  String get extensionCutShort => 'उत्तर येण्यापूर्वीच काम थांबले';

  @override
  String get titleMissing =>
      'या शीर्षकाचे एक्सटेंशन संस्थापित नाही किंवा बंद आहे';

  @override
  String get titleExtensionFailed => 'या शीर्षकाचे एक्सटेंशन लोड झाले नाही';

  @override
  String get titleWaiting => 'या शीर्षकाचे एक्सटेंशन लोड होण्याची वाट पाहत आहे';

  @override
  String get titleNotDescribed => 'कोणत्याही ॲड-ऑनकडे या शीर्षकाची माहिती नाही';

  @override
  String get noStreamsFound => 'स्रोत सापडले नाहीत';

  @override
  String get checkingDebrid => 'debrid तपासत आहे…';

  @override
  String get titleNeedsTmdbKey => 'या शीर्षकासाठी TMDB API की लागते';

  @override
  String get titleTmdbKeyRefused => 'TMDB ने API की नाकारली';

  @override
  String get titleNoDetails => 'या शीर्षकाचा तपशील उपलब्ध नाही';

  @override
  String get titleNotLinked =>
      'हा ॲनिमे TMDB शी जोडलेला नाही, म्हणून स्रोत शोधता येत नाहीत';

  @override
  String get gridEmpty => 'येथे दाखवण्यासाठी काही नाही';

  @override
  String get gridLoadFailed => 'ही यादी लोड झाली नाही';

  @override
  String get gridMoreFailed => 'आणखी लोड झाले नाही';

  @override
  String get gridUnavailable => 'ही यादी उपलब्ध नाही';

  @override
  String get chooseProvider => 'प्रदाता निवडा';

  @override
  String get homeFirstRunTitle => 'पाहणे सुरू करण्यासाठी प्रदाता जोडा';

  @override
  String get homeFirstRunBody =>
      'SkyStream मध्ये स्वतःचे साहित्य नसते. तुम्ही जोडलेल्या रिपॉझिटरीजमधील प्रदाते ते आणतात.';

  @override
  String get homeStepAddRepository => 'रिपॉझिटरी जोडा';

  @override
  String get homeStepInstallProvider => 'प्रदाता संस्थापित करा';

  @override
  String get homeSelectBody =>
      'मुख्यपृष्ठावर दाखवण्यासाठी प्रदाता निवडा, किंवा एक्सटेंशन्समधून एक संस्थापित करा.';

  @override
  String get homeNothingTitle => 'मुख्यपृष्ठावर काही नाही';

  @override
  String get homeNothingBody =>
      'येथे कोणताही प्रदाता दिसत नाही. एक निवडा, किंवा “शोध घ्या” मध्ये काहीतरी शोधा.';

  @override
  String get exploreTitles => 'शीर्षके शोधा';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider उपलब्ध नाही';
  }

  @override
  String get homeUnavailableBody =>
      'हा प्रदाता हटवला किंवा बंद केला गेला असेल, किंवा लोड झाला नसेल. मुख्यपृष्ठासाठी त्याचीच निवड कायम आहे.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'प्रदाता लोड झाला नाही: $provider';
  }

  @override
  String get youreOffline => 'तुम्ही ऑफलाइन आहात';

  @override
  String get wifiSignInTitle => 'या वाय-फायवर आधी साइन इन करावे लागेल';

  @override
  String get wifiSignInBody =>
      'तुम्ही साइन इन करेपर्यंत काहीही लोड होणार नाही.';

  @override
  String get wifiSignInOpen => 'वाय-फायवर साइन इन करा';

  @override
  String get wifiSignInNotOpened =>
      'साइन-इन पेज उघडता आले नाही. तुमच्या डिव्हाइसच्या वाय-फाय सेटिंग्ज उघडा.';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider: दाखवण्यासाठी काही नाही';
  }

  @override
  String get homeOfflineSaved => 'ऑफलाइन · मागील वेळची शीर्षके';

  @override
  String get homeUpdateFailedSaved => 'अपडेट झाले नाही · मागील वेळची शीर्षके';

  @override
  String get homeOneProviderAtATime =>
      'मुख्यपृष्ठावर एका वेळी एकच प्रदाता दिसतो';

  @override
  String get homeShowNothing => 'मुख्यपृष्ठावर काहीही दाखवू नका';

  @override
  String get searchProviders => 'प्रदाते शोधा';

  @override
  String get addToBookmarks => 'बुकमार्क्समध्ये जोडा';

  @override
  String get removeFromBookmarks => 'बुकमार्क्समधून हटवा';

  @override
  String get bookmarkAddFailed => 'बुकमार्क्समध्ये जोडता आले नाही';

  @override
  String get moreOptions => 'अधिक पर्याय';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$count पैकी $number';
  }

  @override
  String get homePauseSlideshow => 'स्लाइड शो थांबवा';

  @override
  String get homePlaySlideshow => 'स्लाइड शो सुरू करा';

  @override
  String get homeMoreInfo => 'अधिक माहिती';

  @override
  String get viewDetailsAction => 'तपशील पहा';

  @override
  String get clearWatchHistoryTitle => 'पाहिलेला इतिहास साफ करायचा?';

  @override
  String get clearWatchHistoryBody =>
      'यामुळे तुम्ही पाहिलेले सर्व काही “इतिहास” आणि “पाहणे सुरू ठेवा” मधून हटवले जाईल. बुकमार्क्स आणि डाउनलोड्स तसेच राहतील.';

  @override
  String homeMinutesLeft(int minutes) {
    return '$minutes मिनिट शिल्लक';
  }

  @override
  String get homeLiveChannel => 'लाइव्ह चॅनेल';

  @override
  String get removeFromHistoryAction => 'इतिहासामधून हटवा';

  @override
  String get removeFromTraktAction => 'Trakt मधून हटवा';

  @override
  String get syncedFromTrakt => 'Trakt वरून सिंक केलेले';

  @override
  String removeFromTraktTitle(String title) {
    return 'Trakt मधून “$title” हटवायचे?';
  }

  @override
  String get removeFromTraktBody =>
      'यामुळे तुमच्या Trakt खात्यातून, आणि त्याच्याशी सिंक होणाऱ्या प्रत्येक डिव्हाइसवरून, या शीर्षकाची प्रगती हटवली जाईल. या डिव्हाइसवरील तुमचा इतिहास तसाच राहील.';

  @override
  String get syncedRemoveFailed => 'Trakt मधून हटवता आले नाही';

  @override
  String searchResultsFor(String query) {
    return '“$query” या शोधाचे निकाल';
  }

  @override
  String get searchScopeAll => 'सर्व प्रदाते';

  @override
  String searchOnlyProvider(String provider) {
    return 'फक्त $provider';
  }

  @override
  String get searchClearQuery => 'शोध साफ करा';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· काहीही नाही';

  @override
  String get searchChipFailed => 'अयशस्वी';

  @override
  String get searchChipFailedRetry => 'अयशस्वी · पुन्हा प्रयत्न';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · पुन्हा प्रयत्न';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count निकाल',
      one: '$count निकाल',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, शोधत आहे';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, काहीही सापडले नाही';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, शोधता आले नाही';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, शोधता आले नाही. पुन्हा प्रयत्न करा';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count निकाल',
      one: '$count निकाल',
    );
    return '$provider, आतापर्यंत $_temp0. पुन्हा प्रयत्न करा';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count निकाल',
      one: '$count निकाल',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'लाइव्ह';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'तुमच्या प्रदात्यांमध्ये शोधा';

  @override
  String searchNoResultsFor(String query) {
    return '“$query” या शोधासाठी निकाल नाहीत';
  }

  @override
  String get searchAllProviders => 'सर्व प्रदात्यांमध्ये शोधा';

  @override
  String get searchFailedTitle => 'शोध अयशस्वी झाला';

  @override
  String get searchSuggestions => 'सुचवलेली शीर्षके';

  @override
  String get searchClearRecents => 'साफ करा';

  @override
  String get searchClearRecentsTitle => 'अलीकडील शोध साफ करायचे?';

  @override
  String get searchClearRecentsBody =>
      'ते “शोध” आणि “शोध घ्या” या दोन्हींमधून साफ होतील.';

  @override
  String searchFillSuggestion(String title) {
    return 'शोध चौकटीत “$title” टाका';
  }

  @override
  String get clearRecentSearches => 'अलीकडील शोध साफ करा';

  @override
  String get searchBackClears => '“बॅक” बटणाने शोध साफ होतो';

  @override
  String get letterGridSpace => 'स्पेस';

  @override
  String get letterGridBackspace => 'बॅकस्पेस';

  @override
  String get letterGridKeyboard => 'सिस्टम कीबोर्ड';

  @override
  String get exploreFilters => 'फिल्टर';

  @override
  String exploreFiltersActive(int count) {
    return 'फिल्टर, $count सुरू';
  }

  @override
  String get exploreGenre => 'प्रकार';

  @override
  String get exploreYear => 'वर्ष';

  @override
  String get exploreRating => 'रेटिंग';

  @override
  String get exploreTitleLanguage => 'शीर्षकाची भाषा';

  @override
  String get exploreAnyGenre => 'कोणताही प्रकार';

  @override
  String get exploreAnyYear => 'कोणतेही वर्ष';

  @override
  String get exploreAnyRating => 'कोणतेही रेटिंग';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ स्टार';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'भाषा: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'शीर्षक भाषा: $language';
  }

  @override
  String get exploreClear => 'साफ करा';

  @override
  String get exploreDone => 'झाले';

  @override
  String get exploreRemoveFilter => 'फिल्टर काढा';

  @override
  String get exploreTitleRomaji => 'रोमाजी';

  @override
  String get exploreTitleNative => 'मूळ लिपी';

  @override
  String get exploreTrendingTvShows => 'ट्रेंडिंग टीव्ही शो';

  @override
  String get exploreAiringToday => 'आज प्रसारित होणारे';

  @override
  String get exploreAnimeTrending => 'सध्या ट्रेंडिंग';

  @override
  String get exploreAnimeAiredRecently => 'नुकतेच सुरू झालेले';

  @override
  String get exploreAnimeTopSeason => 'या हंगामातील सर्वोत्तम';

  @override
  String get exploreAnimeBestLastSeason => 'मागील हंगामातील सर्वोत्तम';

  @override
  String get exploreNeedsTmdbKey => '“शोध घ्या” साठी TMDB API की लागते';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'चित्रपट आणि मालिका TMDB वरून येतात. ॲनिमे आणि Stremio साठी API की लागत नाही.';

  @override
  String get exploreRowFailed => 'ही ओळ लोड झाली नाही';

  @override
  String get exploreLoadFailed => '“शोध घ्या” लोड झाले नाही';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'TMDB शी संपर्क झाला नाही, म्हणून स्रोत शोधता येत नाहीत';

  @override
  String get sourcesCached => 'कॅशे';

  @override
  String get sourcesOpensApp => 'दुसऱ्या ॲपमध्ये';

  @override
  String get libraryHistory => 'इतिहास';

  @override
  String get libraryNoDownloadsHint =>
      'तुम्ही डाउनलोड केलेले चित्रपट आणि भाग येथे पाहता येतात, ऑफलाइन असतानाही.';

  @override
  String get libraryNoBookmarks => 'अद्याप कोणतेही बुकमार्क नाहीत';

  @override
  String get libraryNoBookmarksHint =>
      'शीर्षकाच्या तपशील पेजवरून ते बुकमार्क करा, म्हणजे ते येथे दिसेल.';

  @override
  String get libraryNoHistory => 'अद्याप येथे काही नाही';

  @override
  String get libraryNoHistoryHint => 'तुम्ही जे पाहता ते येथे दिसते.';

  @override
  String get libraryDownloadsFailed => 'तुमची डाउनलोड्स लोड झाली नाहीत';

  @override
  String get libraryBookmarksFailed => 'तुमचे बुकमार्क्स लोड झाले नाहीत';

  @override
  String get libraryHistoryFailed => 'तुमचा इतिहास लोड झाला नाही';

  @override
  String get bookmark => 'बुकमार्क';

  @override
  String get settingsFullScreenLine =>
      'ॲप पूर्ण स्क्रीनवर दिसते आणि प्लेअर त्याची टीव्ही मांडणी वापरतो. टीव्हीला जोडलेल्या कॉम्प्युटरसाठी.';

  @override
  String get settingsGeneralLine => 'भाषा, सुरुवातीचा टॅब, पाहिलेला इतिहास';

  @override
  String get settingsSystemDefault => 'सिस्टम डीफॉल्ट';

  @override
  String get settingsWatchHistoryOn =>
      '“पाहणे सुरू ठेवा” ही ओळ यावरून तयार होते';

  @override
  String get searchChipSiteCheck => 'रोबोट पडताळणी';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, रोबोट पडताळणीची वाट पाहत आहे';
  }

  @override
  String get searchCheckStateChecking => 'आपोआप पडताळणी होत आहे…';

  @override
  String get searchCheckStateOpening => 'पडताळणी उघडत आहे…';

  @override
  String get sourcesOpen => 'उघडा';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host साइटने हे कनेक्शन अडवले; VPN शिवाय प्रयत्न करा';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host साइटकडून त्रुटी $status आली';
  }

  @override
  String get extensionNotHandled => 'या प्रकारच्या शीर्षकांसाठी नाही';

  @override
  String sourcesOfSystem(String system) {
    return '$system स्रोत';
  }

  @override
  String get sourcesAsking => 'ॲड-ऑन्समध्ये शोधत आहे…';

  @override
  String get sourcesSearchingLinks => 'स्रोत शोधत आहे…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons ॲड-ऑन्सकडून',
      one: '$addons ॲड-ऑनकडून',
    );
    String _temp1 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links स्रोत',
      one: '$links स्रोत',
    );
    return '$_temp0 $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count स्रोत सापडले',
      one: '$count स्रोत सापडला',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count स्रोत',
      one: '$count स्रोत',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count स्रोत',
      one: '$count स्रोत',
    );
    return '$_temp0, $unavailable अनुपलब्ध';
  }

  @override
  String sourcesWorking(int count) {
    return '$count उपलब्ध';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return '$working उपलब्ध, $unavailable अनुपलब्ध';
  }

  @override
  String sourcesUnavailable(int count) {
    return '$count अनुपलब्ध';
  }

  @override
  String get sourcesTopPick => 'सर्वोत्तम निवड';

  @override
  String sourcesReady(int count) {
    return 'सुरू करण्यासाठी तयार ($count)';
  }

  @override
  String get sourcesTested => 'तपासलेले';

  @override
  String get sourcesDirect => 'डायरेक्ट';

  @override
  String get sourcesNoneForTitle => 'या शीर्षकासाठी स्रोत नाहीत';

  @override
  String get sourcesWaiting => 'वाट पाहत आहे…';

  @override
  String sourcesBlocked(int status) {
    return 'अडवले ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'सापडले नाही ($status)';
  }

  @override
  String get sourcesUnreachable => 'प्रतिसाद नाही';

  @override
  String get sourcesTimedOut => 'वेळ संपली';

  @override
  String get sourcesClearFilters => 'फिल्टर साफ करा';

  @override
  String get sourcesEmptyNoneOn =>
      'स्रोत शोधणारे एकही ॲड-ऑन किंवा स्क्रॅपर सुरू नाही. एक्सटेंशन्समध्ये एक जोडा.';

  @override
  String get sourcesEmptyNoId =>
      'या शीर्षकाला TMDB किंवा IMDb आयडी नाही, म्हणून स्रोत शोधता येत नाहीत';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'तुमच्या कोणत्याही ॲड-ऑनकडे या प्रकारच्या शीर्षकासाठी स्रोत नाहीत.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'तुमच्या कोणत्याही स्क्रॅपरकडे या प्रकारच्या शीर्षकासाठी स्रोत नाहीत.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'तुमच्या कोणत्याही ॲड-ऑन किंवा स्क्रॅपरकडे या प्रकारच्या शीर्षकासाठी स्रोत नाहीत.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'कोणत्याही ॲड-ऑनने या शीर्षकासाठी स्रोत दिले नाहीत.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'कोणत्याही ॲड-ऑन किंवा स्क्रॅपरने या शीर्षकासाठी स्रोत दिले नाहीत.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'सर्व ॲड-ऑन्स अयशस्वी झाली. तुमचे कनेक्शन तपासा किंवा ॲड-ऑन्स अपडेट करा.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'सर्व ॲड-ऑन्स आणि स्क्रॅपर अयशस्वी झाले. तुमचे कनेक्शन तपासा किंवा एक्सटेंशन्स अपडेट करा.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'स्रोत सापडले नाहीत. अयशस्वी ॲड-ऑन्स: $total पैकी $failed.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'स्रोत सापडले नाहीत. अयशस्वी ॲड-ऑन्स आणि स्क्रॅपर: $total पैकी $failed.';
  }

  @override
  String get bookmarkRemoved => 'बुकमार्क्समधून हटवले';

  @override
  String get libraryUndo => 'पूर्ववत करा';

  @override
  String get libraryCantOpen => 'हे शीर्षक येथून उघडता येत नाही.';

  @override
  String get libraryRemoveFailed => 'हटवता आले नाही. पुन्हा प्रयत्न करा.';

  @override
  String get libraryStillLoading =>
      'एक्सटेंशन्स अजून लोड होत आहेत. थोड्या वेळाने पुन्हा प्रयत्न करा.';

  @override
  String get historyTitle => 'पाहिलेला इतिहास';

  @override
  String get historyOff =>
      'पाहिलेला इतिहास बंद आहे, म्हणून नवीन काहीही जोडले जात नाही.';

  @override
  String get libraryDownloadQueue => 'डाउनलोड रांग';

  @override
  String get libraryInProgress => 'सुरू असलेली';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString सुरू';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString रांगेत';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString प्रतीक्षेत';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString थांबवली',
      one: '$countString थांबवले',
    );
    return '$_temp0';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString अयशस्वी';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString पूर्ण';
  }

  @override
  String get libraryStatusQueued => 'रांगेत';

  @override
  String get libraryStatusStarting => 'सुरू होत आहे';

  @override
  String get libraryStatusWaiting => 'प्रतीक्षेत';

  @override
  String get libraryReasonNoSpace => 'पुरेशी जागा नाही';

  @override
  String get libraryReasonConnection => 'कनेक्शन तुटले';

  @override
  String get libraryReasonNoAccess => 'फोल्डर वापरण्याची परवानगी नाही';

  @override
  String get libraryReasonLink => 'लिंक आता चालत नाही';

  @override
  String get libraryReasonNoLink => 'स्रोत सापडला नाही';

  @override
  String get libraryFindsLink => 'नवीन लिंक शोधत आहे';

  @override
  String get libraryReasonUnsupported => 'हा प्रकार जतन करता येत नाही';

  @override
  String get libraryFileGone =>
      'फाइल सापडली नाही. ती हलवली किंवा हटवली गेली आहे.';

  @override
  String get libraryFileOutOfReach =>
      'फाइलच्या फोल्डरपर्यंत पोहोचता येत नाही. कार्ड किंवा ड्राइव्ह जोडलेला आहे का?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'भाग दाखवा';

  @override
  String get libraryHideEpisodes => 'भाग लपवा';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / अंदाजे $total';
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
    return 'अंदाजे $size';
  }

  @override
  String get settingsGroupPreferences => 'प्राधान्ये';

  @override
  String get settingsGroupApp => 'ॲप';

  @override
  String get settingsSkystreamLine => 'रिपॉझिटरीज आणि त्यांची एक्सटेंशन्स';

  @override
  String get settingsNuvioLine => 'स्रोत शोधणारे स्क्रॅपर';

  @override
  String get settingsStremioLine => 'कॅटलॉग, स्रोत आणि उपशीर्षके';

  @override
  String get settingsAppLine => 'डेव्हलपर पर्याय';

  @override
  String get settingsAboutLine => 'डेव्हलपर, समुदाय, आवृत्ती';

  @override
  String get settingsNotSaved =>
      'हे जतन करता आले नाही. ॲप बंद करेपर्यंत ते लागू राहील.';

  @override
  String get settingsSkystream => 'SkyStream प्रदाते';

  @override
  String get settingsApp => 'ॲप डेटा आणि डेव्हलपर';

  @override
  String sourceNumber(int number) {
    return 'स्रोत $number';
  }

  @override
  String get librarySelect => 'निवडा';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString निवडले';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString पैकी $selectedString निवडले';
  }

  @override
  String get librarySelectAll => 'सर्व निवडा';

  @override
  String get libraryDeselectAll => 'सर्वांची निवड काढा';

  @override
  String get libraryCancelSelection => 'निवड रद्द करा';

  @override
  String get librarySelectDone => 'झाले';

  @override
  String get libraryDeleteSelected => 'निवडलेली हटवा';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString हटवा';
  }

  @override
  String get libraryDeleteOne => 'हे डाउनलोड हटवायचे?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString भाग हटवायचे?',
      one: '$countString भाग हटवायचा?',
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
      other: '$countString डाउनलोड्स हटवायची?',
      one: '$countString डाउनलोड हटवायचे?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return 'या डिव्हाइसवरून हटवले जाईल: $name.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ती या डिव्हाइसवरून हटवली जातील.',
      one: 'ते या डिव्हाइसवरून हटवले जाईल.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'त्यामुळे $size जागा मोकळी होईल.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return '$name: याचा आतापर्यंत डाउनलोड झालेला डेटा हटवला जाईल.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'त्यांचा आतापर्यंत डाउनलोड झालेला डेटा हटवला जाईल.',
      one: 'त्याचा आतापर्यंत डाउनलोड झालेला डेटा हटवला जाईल.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'यादीमधून हटवायचे?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'त्यांच्या फाइल्स आता तेथे नाहीत.',
      one: 'त्याची फाइल आता तेथे नाही.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'त्यांच्या फाइल्सपर्यंत आत्ता पोहोचता येत नाही, म्हणून त्या आहेत तेथेच राहतील.',
      one: 'त्याच्या फाइलपर्यंत आत्ता पोहोचता येत नाही, म्हणून ती आहे तेथेच राहील.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'हटवता आले नाही: $name';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count डाउनलोड्स हटवता आली नाहीत',
      one: '$count डाउनलोड हटवता आले नाही',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'त्यांच्या फाइल्स आहेत तेथेच राहतील. फक्त यादीमधून हटवायचे?',
      one: 'त्याची फाइल आहे तेथेच राहील. फक्त यादीमधून हटवायचे?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'ठेवा';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count डाउनलोड्स यादीत राहतील. त्यांच्या फोल्डर्सपर्यंत आत्ता पोहोचता येत नाही.',
      one:
          '$count डाउनलोड यादीत राहील. त्याच्या फोल्डरपर्यंत आत्ता पोहोचता येत नाही.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count डाउनलोड्स हटवता आली नाहीत आणि ती यादीत राहतील.',
      one: '$count डाउनलोड हटवता आले नाही आणि ते यादीत राहील.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'हे अजून हटवता येत नाही. थोड्या वेळाने पुन्हा प्रयत्न करा.';

  @override
  String get libraryDeleted => 'हटवले';

  @override
  String get libraryCancelDownload => 'डाउनलोड रद्द करा';

  @override
  String get libraryCancelQuestion => 'हे डाउनलोड रद्द करायचे?';

  @override
  String libraryCancelBody(String size) {
    return 'डाउनलोड झालेला $size डेटा हटवला जाईल.';
  }

  @override
  String get libraryDownloadFailed => 'डाउनलोड अयशस्वी';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count डाउनलोड्स सुरू करता आली नाहीत. पुन्हा प्रयत्न करा.',
      one: 'डाउनलोड सुरू करता आले नाही. पुन्हा प्रयत्न करा.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'दुसरे डाउनलोड पूर्ण झाल्यावर हे सुरू होईल.';

  @override
  String get libraryWaits => 'आपोआप पुढे सुरू होईल.';

  @override
  String get libraryWaitsNetwork => 'कनेक्शन नाही. आपोआप पुढे सुरू होईल.';

  @override
  String get libraryWaitsBusy => 'साइट व्यस्त आहे. आपोआप पुढे सुरू होईल.';

  @override
  String get libraryOnlyWhileOpen =>
      'हे फक्त SkyStream उघडे असताना डाउनलोड होते.';

  @override
  String get libraryReasonTooLarge =>
      'या ड्राइव्हवर 4 GB पेक्षा मोठ्या फाइल्स ठेवता येत नाहीत';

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
    return '$hours तास $minutes मिनिट';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes मिनिट';
  }

  @override
  String get libraryTimeSoon => 'एका मिनिटापेक्षा कमी वेळ';

  @override
  String get libraryPauseAll => 'सर्व थांबवा';

  @override
  String get libraryResumeAll => 'सर्व सुरू ठेवा';

  @override
  String get libraryDownloadAgain => 'पुन्हा डाउनलोड करा';

  @override
  String get libraryWaitingNetwork => 'कनेक्शन नाही';

  @override
  String get libraryWaitingBusy => 'साइट व्यस्त आहे';

  @override
  String libraryTimeLeft(String time) {
    return '$time शिल्लक';
  }

  @override
  String get playerReasonUnsupported =>
      'या प्रकारचा स्रोत या डिव्हाइसवर चालत नाही';

  @override
  String get homePreviousSlide => 'मागील स्लाइड';

  @override
  String get homeNextSlide => 'पुढील स्लाइड';

  @override
  String get bookmarkAdded => 'बुकमार्क्समध्ये जोडले';

  @override
  String syncedRemoved(String title) {
    return 'Trakt मधून “$title” हटवले';
  }

  @override
  String get exploreSource => 'काय दाखवायचे';

  @override
  String get exploreSourceMovies => 'चित्रपट आणि शो';

  @override
  String get exploreSourceMoviesFrom => 'TMDB वरील चित्रपट आणि मालिका';

  @override
  String get exploreSourceAnimeFrom => 'AniList वरील ॲनिमे';

  @override
  String exploreSourceNamed(String source) {
    return 'काय दाखवायचे: $source';
  }

  @override
  String get exploreFilterOn => 'फिल्टर सुरू';

  @override
  String get searchProvidersNone => 'जुळणारा प्रदाता नाही';

  @override
  String get homeRefresh => 'रिफ्रेश करा';

  @override
  String get exploreHeroFailed => 'ही शीर्षके लोड झाली नाहीत';

  @override
  String get exploreNothingMatches => 'या फिल्टरशी काहीही जुळत नाही';

  @override
  String get exploreNothingHere => 'सध्या येथे काही नाही';

  @override
  String get settingsGroupAccounts => 'खाती आणि नेटवर्क';

  @override
  String get settingsLinkElsewhere =>
      'हा पत्ता तुमच्या फोनवर किंवा कॉम्प्युटरवर उघडा';

  @override
  String get settingsLinkNotOpened => 'हा पत्ता उघडता आला नाही';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'भाग $number';
  }

  @override
  String get titleEpisodeNoName => 'भाग';

  @override
  String titleEpisodesInRange(String range) {
    return 'भाग $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'रेटिंग $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count मिनिटे',
      one: '$count मिनिट',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count मिनिटे शिल्लक',
      one: '$count मिनिट शिल्लक',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player संस्थापित नाही, म्हणून हे बिल्ट-इन प्लेअरमध्ये सुरू झाले.';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player ॲपमध्ये हे उघडता आले नाही, म्हणून ते बिल्ट-इन प्लेअरमध्ये सुरू झाले.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return '$player ॲपमध्ये हे कदाचित चालणार नाही.';
  }

  @override
  String get sourcesRefresh => 'रिफ्रेश करा';

  @override
  String get sourcesDetails => 'तपशील';

  @override
  String get sourcesDetailsHide => 'लपवा';

  @override
  String sourcesStatusAddons(int count) {
    return 'ॲड-ऑन्सची स्थिती · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Nuvio स्क्रॅपर · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'ॲड-ऑन्स आणि स्क्रॅपर · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'वापरलेले आयडी: $ids';
  }

  @override
  String get sourcesCopy => 'कॉपी करा';

  @override
  String get sourcesCopied => 'निदान माहिती कॉपी केली';

  @override
  String get sourcesWhy => 'का?';

  @override
  String get sourcesNoLink => 'या स्रोताला वापरण्याजोगी लिंक नाही.';

  @override
  String sourcesOpenFailed(String name) {
    return 'उघडता आले नाही: $name.';
  }

  @override
  String get seasonSpecials => 'विशेष भाग';

  @override
  String get libraryNoticeRunning => 'डाउनलोड होत आहे';

  @override
  String get libraryNoticeFinished => 'डाउनलोड केले';

  @override
  String get libraryNoticeStopped =>
      'थांबले. पुढे सुरू ठेवण्यासाठी SkyStream उघडा.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'वॉच पार्टी';

  @override
  String get partyStart => 'वॉच पार्टी सुरू करा';

  @override
  String get partyAbout =>
      'चित्रपट प्रत्येकाच्या स्वतःच्या एक्सटेंशन्समधून चालतो. सर्वजण एकाच वेळी एकच दृश्य पाहतात. थांबवणे आणि चॅटही सर्वांसाठी एकच असते.';

  @override
  String get partyCode => 'सामील होण्याचा कोड';

  @override
  String get partyShare => 'शेअर करा';

  @override
  String partyInvitation(String title, String code) {
    return 'चला, SkyStream वर “$title” एकत्र पाहूया! सेटिंग्जमध्ये “कोडने सामील व्हा” निवडून हा कोड टाकला की झालं: $code';
  }

  @override
  String get partyHere => 'आता येथे आहेत';

  @override
  String get partyInvite => 'आमंत्रण द्या';

  @override
  String get partyChat => 'चॅट';

  @override
  String partyYou(String name) {
    return '$name (तुम्ही)';
  }

  @override
  String get partyGuest => 'पाहुणे';

  @override
  String get partyHost => 'होस्ट';

  @override
  String get partyReady => 'तयार';

  @override
  String get partyLooking => 'स्रोत शोधत आहे';

  @override
  String get partyNoSource => 'स्रोत सापडला नाही';

  @override
  String get partyAway => 'सध्या दूर आहेत';

  @override
  String get partyTogether => 'एकत्र सुरू करा';

  @override
  String get partyHostStarts => 'होस्ट चित्रपट सुरू करतील.';

  @override
  String get partyComeBack => 'चित्रपटावर परत जा';

  @override
  String get partyMissing =>
      'हे शीर्षक तुमच्या कोणत्याही एक्सटेंशनमध्ये नाही. स्वतः स्रोत निवडा, मग ते इतरांच्या बरोबरीने चालेल.';

  @override
  String get partyByHand =>
      'स्रोत निवडा, मग हे शीर्षक इतरांच्या बरोबरीने चालेल.';

  @override
  String get partyEveryone => 'सर्वजण चित्रपट थांबवू शकतात';

  @override
  String get partyLeave => 'पार्टी सोडा';

  @override
  String get partyName => 'तुमचे नाव';

  @override
  String get partyJoin => 'कोडने सामील व्हा';

  @override
  String get partyJoinLine => 'इतर कोणी सुरू केलेल्या वॉच पार्टीत एकत्र पहा';

  @override
  String get partyJoinNow => 'सामील व्हा';

  @override
  String get partyCodeWrong => 'कोडमध्ये अक्षरे आणि अंक मिळून एकूण आठ असतात.';

  @override
  String get partyConnecting => 'कनेक्ट होत आहे…';

  @override
  String get partyAgain => 'पुन्हा कनेक्ट होत आहे…';

  @override
  String get partyNotThere =>
      'या कोडची कोणतीही वॉच पार्टी नाही. ती कदाचित संपली असेल.';

  @override
  String get partyFull => 'या वॉच पार्टीत आता जागा नाही.';

  @override
  String get partyTooMany =>
      'खूप वेळा प्रयत्न झाले. एका तासाने पुन्हा प्रयत्न करा.';

  @override
  String get partyClosed =>
      'वॉच पार्टी सध्या उपलब्ध नाही. नंतर पुन्हा प्रयत्न करा.';

  @override
  String get partyOffline =>
      'वॉच पार्टीशी संपर्क होत नाही. तुमचे कनेक्शन तपासा.';

  @override
  String get partyOver => 'वॉच पार्टी संपली आहे.';

  @override
  String get partyMessage => 'संदेश';

  @override
  String get partySend => 'पाठवा';

  @override
  String get partyNoMessages => 'अजून संदेश नाहीत';

  @override
  String partyPaused(String name) {
    return '$name यांनी सर्वांसाठी थांबवले';
  }

  @override
  String get partyYouPaused => 'तुम्ही सर्वांसाठी थांबवले';

  @override
  String partyWaitingFor(String name) {
    return '$name यांची वाट पाहत आहे';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count जणांची वाट पाहत आहे',
      one: '$count व्यक्तीची वाट पाहत आहे',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'येथे $count जण आहेत',
      one: 'येथे $count व्यक्ती आहे',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'फक्त होस्ट थांबवू शकतात';

  @override
  String get partyOnlyHostJumps => 'फक्त होस्ट पुढे-मागे जाऊ शकतात';

  @override
  String get partyOnlyHostPicks => 'काय पाहायचे ते फक्त होस्ट निवडू शकतात';

  @override
  String get partyGoesOn => 'तुम्ही अजूनही वॉच पार्टीत आहात.';

  @override
  String partySwitch(String title) {
    return 'त्याऐवजी “$title” पहा';
  }

  @override
  String get partyNoSwitch => 'सध्या दुसरा चित्रपट निवडता येत नाही.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'पर्याय, उपशीर्षके: $track';
  }

  @override
  String get playerSeekBar => 'प्लेबॅक बार';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count तास',
      one: '$count तास',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count मिनिटे',
      one: '$count मिनिट',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count सेकंद',
      one: '$count सेकंद',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time, एकूण $length';
  }

  @override
  String get playerShowControls => 'नियंत्रणे दाखवा';

  @override
  String get playerNextEpisode => 'पुढील भाग';

  @override
  String playerNextEpisodeIn(int count) {
    return 'पुढील भाग $count सेकंदात';
  }

  @override
  String playerNextStartsAfter(int count) {
    return '$count सेकंदांनंतर आपोआप सुरू होईल';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count फिलर भाग वगळले जातील',
      one: '$count फिलर भाग वगळला जाईल',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'हे जतन करता आले नाही.';

  @override
  String get settingsPlayerLine => 'हालचाली, प्लेबॅक, गुणवत्ता, बटणे';

  @override
  String get settingsPlayerGestures => 'टच हालचाली';

  @override
  String get settingsPlayerPlayback => 'प्लेबॅक';

  @override
  String get settingsPlayerControls => 'नियंत्रणे';

  @override
  String get settingsMaximumVolume => 'कमाल आवाज';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · मूळ आवाजापेक्षा मोठा';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · आवाज वाढवलेला नाही';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      '100% च्या वर प्लेअर मूळ रेकॉर्डिंगपेक्षा आवाज मोठा करतो. कमी आवाजाचे चित्रपट मोठ्याने ऐकू येतात, पण मोठ्या आवाजाच्या चित्रपटांचा आवाज फाटू शकतो.';

  @override
  String get settingsQualityFilter => 'गुणवत्ता फिल्टर मोड';

  @override
  String get settingsQualityFilterAll => 'सर्व दाखवा (फक्त क्रम लावा)';

  @override
  String get settingsQualityFilterAllLine =>
      'स्रोत तुमच्या गुणवत्ता प्राधान्यानुसार लावले जातात, पण एकही लपवला जात नाही.';

  @override
  String get settingsQualityFilterHideBelow =>
      'प्राधान्यापेक्षा कमी गुणवत्ता लपवा';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'फक्त तुमच्या प्राधान्याच्या किंवा त्याहून जास्त गुणवत्तेचे स्रोत दिसतात. असे काहीही नसल्यास सर्व स्रोत दिसतात.';

  @override
  String get settingsQualityFilterHideAbove =>
      'प्राधान्यापेक्षा जास्त गुणवत्ता लपवा';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'फक्त तुमच्या प्राधान्याच्या किंवा त्याहून कमी गुणवत्तेचे स्रोत दिसतात (डेटा बचत मोड). असे काहीही नसल्यास सर्व स्रोत दिसतात.';

  @override
  String get settingsQualityFilterNote =>
      'या फिल्टरची मर्यादा गुणवत्ता प्राधान्यावरून (वाय-फाय / मोबाईल) ठरते.';

  @override
  String get settingsSubtitlesLine => 'डीफॉल्ट, आकार, रंग, स्थान';

  @override
  String get settingsSubtitlesAppearance => 'स्वरूप';

  @override
  String get settingsSubtitlesPreview => 'उपशीर्षकांचे पूर्वावलोकन';

  @override
  String get settingsNetworkLine => 'HTTPS वर DNS, GitHub प्रॉक्सी';

  @override
  String get settingsDnsLine =>
      'संपूर्ण ॲपमध्ये आणि त्याच्या एक्सटेंशन्समध्ये साइट्सचे पत्ते एन्क्रिप्ट केलेल्या कनेक्शनवरून शोधते.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · उत्तर मिळत नाही, म्हणून तुमच्या डिव्हाइसचे DNS वापरले जात आहे';
  }

  @override
  String get settingsDnsAddressNeeded => 'https:// ने सुरू होणारा पत्ता टाका';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host सर्व्हर उत्तर देत नाही.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host: उत्तर मिळते, पण हा HTTPS वर DNS सर्व्हर नाही.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host सर्व्हर या ॲपला उत्तर देण्यास नकार देत आहे.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · जाहिराती अडवते';
  }

  @override
  String get settingsSaveAnyway => 'तरीही जतन करा';

  @override
  String get libraryFolder => 'डाउनलोडचे स्थान';

  @override
  String get libraryFolderUsual => 'या डिव्हाइसचे डाउनलोड्स फोल्डर';

  @override
  String get libraryFolderOther => 'दुसरे फोल्डर';

  @override
  String get libraryFolderOtherHint => 'कार्डवर, ड्राइव्हवर किंवा इतरत्र';

  @override
  String get libraryFolderNote =>
      'व्हिडिओ तेथील Skystream नावाच्या फोल्डरमध्ये जातात. तुम्ही आधीच डाउनलोड केलेले आहे तेथेच राहते.';

  @override
  String get libraryFolderTrying => 'ॲपला तेथे जतन करता येते का ते तपासत आहे…';

  @override
  String get libraryFolderFull => 'त्या फोल्डरमध्ये जागा शिल्लक नाही.';

  @override
  String get libraryFolderNotAllowed =>
      'ॲपला तेथे जतन करण्याची परवानगी नाही. तुमच्या डिव्हाइसच्या सेटिंग्जमध्ये तुम्ही ते बदलू शकता.';

  @override
  String get libraryFolderUnwritable =>
      'ॲपला त्या फोल्डरमध्ये जतन करता येत नाही. कृपया दुसरे निवडा.';

  @override
  String get libraryFolderGone =>
      'त्या फोल्डरपर्यंत पोहोचता येत नाही. त्याचा ड्राइव्ह किंवा कार्ड अजून जोडलेले आहे का?';

  @override
  String get libraryFolderNoWindow =>
      'या डिव्हाइसवर फोल्डर निवडण्याची सोय नाही.';

  @override
  String get libraryParallel => 'एकाच वेळी डाउनलोड्स';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'एका वेळी $count',
      one: 'एका वेळी $count',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'प्रत्येक डाउनलोडसाठी कनेक्शन्स';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count कनेक्शन्स',
      one: '$count कनेक्शन',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'जास्त कनेक्शन्समुळे वेग वाढू शकतो. काही साइट्स फक्त एकाच कनेक्शनची परवानगी देतात.';

  @override
  String get searchMoviesAndShows => 'चित्रपट आणि शो';

  @override
  String searchIn(String what) {
    return 'यामध्ये शोधा: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count प्रदाते',
      one: '$count प्रदाता',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count उत्तरे मिळाली',
      one: '$count उत्तर मिळाले',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'सर्व उत्तरे मिळाली',
      one: 'उत्तर मिळाले',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count अयशस्वी',
      one: '$count अयशस्वी',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count रोबोट पडताळण्या',
      one: '$count रोबोट पडताळणी',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'शोधत आहे…';

  @override
  String get searchOneSiteCheck => 'रोबोट पडताळणीची वाट पाहत आहे';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'आतापर्यंत $count निकाल',
      one: 'आतापर्यंत $count निकाल',
    );
    return '$_temp0';
  }

  @override
  String get gridAddonGone => 'हे ॲड-ऑन बंद आहे किंवा आता संस्थापित नाही';

  @override
  String get gridManageAddons => 'ॲड-ऑन्स व्यवस्थापित करा';

  @override
  String get exploreSourceStremioFrom => 'तुमच्या ॲड-ऑन्सचे कॅटलॉग';

  @override
  String get exploreStremio => 'Stremio पहा';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ॲड-ऑन्स',
      one: '$count ॲड-ऑन',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count कॅटलॉग',
      one: '$count कॅटलॉग',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'तुमच्या कोणत्याही ॲड-ऑनकडे अद्याप स्रोत नाहीत. काहीही पाहण्यासाठी स्रोत देणारे ॲड-ऑन संस्थापित करा.';

  @override
  String get exploreNoAddons => 'अद्याप कोणतीही ॲड-ऑन्स नाहीत';

  @override
  String get exploreNoAddonsHint =>
      'कॅटलॉगसाठी Cinemeta संस्थापित करा, नंतर स्रोत देणारे एखादे ॲड-ऑन.';

  @override
  String get exploreNoCatalogs => 'दाखवण्यासाठी कॅटलॉग नाहीत';

  @override
  String get exploreNoCatalogsHint =>
      'तुमच्या कोणत्याही ॲड-ऑनकडे कॅटलॉग नाही. Cinemeta कडे आहेत.';

  @override
  String get exploreCatalogsEmpty => 'तुमचे कॅटलॉग सध्या रिकामे आहेत';

  @override
  String get exploreSearchNone => 'निकाल सापडले नाहीत';

  @override
  String get exploreSearchNoneHint =>
      'दुसरे शीर्षक वापरून पहा किंवा स्पेलिंग तपासा.';

  @override
  String homeCheckRunning(String site) {
    return '$site: आपोआप पडताळणी होत आहे…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'या स्रोतात पुढे-मागे जाता येत नाही. तो फक्त सुरुवातीपासून चालतो.';

  @override
  String get playerMinuteMissing =>
      'या व्हिडिओमधले सुमारे एका मिनिटाचे चित्रण गायब आहे.';

  @override
  String get playerSubtitlesNotLoaded => 'ही उपशीर्षके लोड करता आली नाहीत.';

  @override
  String get playerAudioNotPlayable => 'तो ऑडिओ ट्रॅक सुरू करता आला नाही.';

  @override
  String get playerReasonUndecodable =>
      'हे डिव्हाइस या फॉरमॅटचा व्हिडिओ चालवू शकत नाही';

  @override
  String get settingsDefaultPlayerNote =>
      'दुसरा प्लेअर आधीपासून संस्थापित असावा लागतो. तुम्ही तेथे जे पाहता ते तुमच्या इतिहासात जोडले जात नाही.';

  @override
  String get settingsLinkQrCode => 'या पत्त्याचा QR कोड';

  @override
  String get accountSubtitleServices => 'उपशीर्षक सेवा';

  @override
  String get accountBuiltIn => 'खात्याशिवाय चालते';

  @override
  String get accountOwnKey => 'तुमची स्वतःची API की';

  @override
  String get accountKeySaved => 'API की जतन केली';

  @override
  String get accountNotSet => 'सेट केलेले नाही';

  @override
  String accountSignedInAs(String name) {
    return '$name म्हणून साइन इन केले आहे';
  }

  @override
  String accountSetUp(String service) {
    return '$service सेट झाले आहे.';
  }

  @override
  String get accountKeyOptional => 'API की (पर्यायी)';

  @override
  String get accountKeyNeeded => 'तुमची API की टाका.';

  @override
  String get accountBothOrNeither =>
      'नाव आणि पासवर्ड दोन्ही भरा, किंवा दोन्ही रिकामे ठेवा.';

  @override
  String get accountShowPassword => 'पासवर्ड दाखवा';

  @override
  String get accountCreate => 'खाते तयार करा';

  @override
  String get accountGetKey => 'API की मिळवा';

  @override
  String get accountSubDlFetch =>
      'किंवा साइन इन करा, म्हणजे API की आपोआप मिळेल. तुमचा पासवर्ड ठेवला जात नाही.';

  @override
  String accountKeyUnknown(String service) {
    return '$service सेवेला ही API की माहीत नाही. तुमच्या खात्यातून ती पुन्हा कॉपी करा.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service सेवेला हे नाव किंवा पासवर्ड मान्य नाही.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'या $service खात्यात अजून API की तयार केलेली नाही. ती सेवेच्या वेबसाइटवर तयार करा.';
  }

  @override
  String accountNoAnswer(String service) {
    return '$service सेवेशी संपर्क होत नाही. तुमचे कनेक्शन तपासा.';
  }

  @override
  String accountPause(String service) {
    return '$service सेवेने थोडे थांबायला सांगितले आहे. नंतर पुन्हा प्रयत्न करा.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other:
          '$service सेवेने थोडे थांबायला सांगितले आहे. $minutes मिनिटांनंतर पुन्हा प्रयत्न करा.',
      one:
          '$service सेवेने थोडे थांबायला सांगितले आहे. $minutes मिनिटानंतर पुन्हा प्रयत्न करा.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service सेवेने डेटाऐवजी वेब पेज पाठवले. तुमचे नेटवर्क किंवा रोबोट पडताळणी ते अडवत असेल. दुसरे नेटवर्क वापरून पहा.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service सेवेने डेटाऐवजी वेब पेज पाठवले. तुमचे नेटवर्क किंवा रोबोट पडताळणी ते अडवत असेल. दुसरे नेटवर्क वापरून पहा, किंवा सेटिंग्ज › नेटवर्क येथे “HTTPS वर DNS” सुरू करा.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service सेवेचे उत्तर SkyStream ला समजले नाही.';
  }

  @override
  String get accountUnprotected =>
      'या कॉम्प्युटरचे सुरक्षित स्टोरेज SkyStream ची साइन-इन माहिती स्वीकारत नाही. ती ॲपच्या स्वतःच्या सेटिंग्ज फाइलमध्ये ठेवली जाते, जेथे इतर प्रोग्राम ती वाचू शकतात.';

  @override
  String get settingsIntegrations => 'जोडलेल्या सेवा आणि मेटाडेटा';

  @override
  String get settingsIntegrationsLine => 'TMDB API की, वगळण्याची बटणे';

  @override
  String get settingsMetadata => 'मेटाडेटा';

  @override
  String get settingsSkipping => 'वगळण्याची बटणे';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'ॲनिमेमधील प्रस्तावना आणि शेवट शोधते · बीटा';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'मालिकांमधील प्रस्तावना शोधते · बीटा';

  @override
  String get accountTmdbKey => 'TMDB API की';

  @override
  String get accountTmdbNuvio => 'Nuvio ची API की वापरत आहे';

  @override
  String get accountTmdbMissing =>
      'सेट केलेली नाही. “शोध घ्या” आणि पोस्टर्ससाठी ती लागते.';

  @override
  String get accountTmdbHelp =>
      '“शोध घ्या” मधील चित्रपट आणि मालिका, पोस्टर्स आणि वर्णने TMDB वरून येतात. तुमची स्वतःची API की मोफत मिळते.';

  @override
  String get accountTmdbLongToken =>
      'हे TMDB चे लांब ॲक्सेस टोकन आहे. त्याऐवजी त्याहून लहान असलेली API की कॉपी करा.';

  @override
  String get accountTmdbEnter => 'TMDB API की टाका';

  @override
  String get accountNuvioTmdbKey => 'Nuvio ची TMDB API की हटवा';

  @override
  String get accountNuvioTmdbKeyLine =>
      'Nuvio च्या प्लगइन्ससाठी पूर्वी जतन केलेली';

  @override
  String get accountNuvioTmdbRemove => 'Nuvio ची TMDB API की हटवायची?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'त्यानंतर Nuvio ची प्लगइन्स ॲपचीच API की वापरतील.';

  @override
  String accountSignInEnded(String service) {
    return 'तुमच्या $service साइन-इनची मुदत संपली आहे.';
  }

  @override
  String get accountSignInAgain => 'येथे पुन्हा साइन इन करा: सेटिंग्ज › खाती.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'ट्रॅकिंग';

  @override
  String get accountSectionLine => 'उपशीर्षके, ट्रॅकिंग, Debrid आणि इतर';

  @override
  String get accountConnected => 'कनेक्ट केले आहे';

  @override
  String get accountNotConnected => 'कनेक्ट केलेले नाही';

  @override
  String get accountEnded => 'या साइन-इनची मुदत संपली आहे. पुन्हा साइन इन करा.';

  @override
  String get accountStuck =>
      'SkyStream ला ही साइन-इन माहिती वाचता येत नाही. पुन्हा प्रयत्न करा किंवा पुन्हा साइन इन करा.';

  @override
  String get accountStuckKeyring =>
      'SkyStream ला ही साइन-इन माहिती वाचता येत नाही. तुमचे कीरिंग अनलॉक करा किंवा पुन्हा साइन इन करा.';

  @override
  String accountConnect(String service) {
    return '$service कनेक्ट करा';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return '$service सेवेचे पेज उघडा आणि तेथे SkyStream ला परवानगी द्या. कोड आपोआप भरला जातो.';
  }

  @override
  String get accountCodeHelpScan => 'किंवा QR कोड तुमच्या फोनने स्कॅन करा.';

  @override
  String get accountCodeHelpTv =>
      'QR कोड तुमच्या फोनने स्कॅन करा, किंवा कोणत्याही डिव्हाइसवर हा पत्ता उघडून कोड टाका. नंतर तेथे SkyStream ला परवानगी द्या.';

  @override
  String accountCodeOpen(String site) {
    return '$site उघडा';
  }

  @override
  String get accountCodeCopy => 'कोड कॉपी करा';

  @override
  String get accountCodeAsking => 'कोड मागवत आहे…';

  @override
  String accountCodeWaiting(String service) {
    return '$service: परवानगीची वाट पाहत आहे…';
  }

  @override
  String accountCodeTrying(String service) {
    return '$service सेवेशी संपर्क होत नाही. पुन्हा प्रयत्न करत आहे…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'ब्राउझर उघडला नाही. कोणत्याही डिव्हाइसवर $address हा पत्ता उघडा आणि कोड टाका.';
  }

  @override
  String get accountCodeExpired => 'कोडची मुदत संपली आहे.';

  @override
  String get accountCodeNew => 'नवीन कोड मिळवा';

  @override
  String accountDeclined(String service) {
    return '$service: तुम्ही परवानगी नाकारली.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service सेवेने फक्त वाचण्याची परवानगी दिली, म्हणून काहीही पाठवता आले नाही. SkyStream ला लिहिण्याचीही परवानगी द्या.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service सेवेला SkyStream ची ही आवृत्ती मान्य नाही. अपडेट केल्याने मदत होऊ शकते.';
  }

  @override
  String get accountNotKept =>
      'या डिव्हाइसवर साइन-इन माहिती जतन करता आली नाही, म्हणून खाते कनेक्ट झाले नाही.';

  @override
  String get accountNoOwnBrowser =>
      'SkyStream चा स्वतःचा ब्राउझर सुरू होत नाही.';

  @override
  String get accountNoOwnBrowserWindows =>
      'SkyStream चा स्वतःचा ब्राउझर सुरू होत नाही. Windows 10 वर त्यासाठी Microsoft चे WebView2 Runtime लागते.';

  @override
  String accountNotConnectedTitle(String service) {
    return '$service कनेक्ट झाले नाही';
  }

  @override
  String accountIsConnected(String service) {
    return '$service कनेक्ट झाले आहे.';
  }

  @override
  String get accountDisconnect => 'डिस्कनेक्ट करा';

  @override
  String accountDisconnectAsk(String service) {
    return '$service डिस्कनेक्ट करायचे?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'तुम्ही जे पाहिले ते $service सेवेवर तसेच राहील.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'तुम्ही पाहिलेल्या $count गोष्टी अजून पाठवलेल्या नाहीत. त्यांची नोंद नष्ट होईल.',
      one:
          'तुम्ही पाहिलेली $count गोष्ट अजून पाठवलेली नाही. तिची नोंद नष्ट होईल.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'तुमच्या $service साइन-इनची मुदत संपली आहे';
  }

  @override
  String accountStuckTitle(String service) {
    return '$service साइन-इन माहिती वाचता येत नाही';
  }

  @override
  String accountRenewBody(String service) {
    return 'तुम्ही जे पाहता ते सिंक करत राहण्यासाठी पुन्हा साइन इन करा. डिस्कनेक्ट केल्यास, तुम्ही जे पाहिले ते $service सेवेवर तसेच राहील.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'तुम्ही पाहिलेल्या $count गोष्टी अजून पाठवलेल्या नाहीत. डिस्कनेक्ट केल्यास त्यांची नोंद नष्ट होईल.',
      one:
          'तुम्ही पाहिलेली $count गोष्ट अजून पाठवलेली नाही. डिस्कनेक्ट केल्यास तिची नोंद नष्ट होईल.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'पुन्हा साइन इन करा';

  @override
  String get playerTooHeavy => 'हा व्हिडिओ या डिव्हाइससाठी खूप जड आहे.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'हा व्हिडिओ या डिव्हाइससाठी खूप जड आहे. हलका पर्याय: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'कनेक्शन सुरक्षित नाही, तुमच्या डिव्हाइसची तारीख आणि वेळ तपासा';

  @override
  String get playerReasonLinkGone => 'लिंक आता चालत नाही';

  @override
  String get playerPanelSourceSoftware => 'सॉफ्टवेअरने डिकोड होत आहे';

  @override
  String get playerPanelSourceChecked => 'रोबोट पडताळणी पूर्ण झाली';

  @override
  String get playerPanelAudioUnread => 'ऑडिओ ट्रॅक वाचता आले नाहीत';

  @override
  String get playerPanelAudioDelayKept => 'या शीर्षकासाठी लक्षात ठेवले';

  @override
  String get playerPanelTrackForced => 'फोर्स्ड';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'कॉमेंट्री';

  @override
  String get playerPanelSubtitleFailed => 'लोड झाले नाही · पुन्हा प्रयत्न करा';

  @override
  String get playerPanelSubtitleUnread => 'उपशीर्षके वाचता आली नाहीत';

  @override
  String get playerPanelSubtitleNoEpisode => 'हा भाग फाइलमध्ये नाही';

  @override
  String get playerPanelSubtitleNoPicker =>
      'या डिव्हाइसवर फाइल्स निवडण्यासाठी ॲप नाही';

  @override
  String get playerPanelSubtitleSecond => 'दुसरे उपशीर्षक';

  @override
  String get playerSearchAllLanguages => 'सर्व भाषा';

  @override
  String get playerStyleStyled => 'स्टाईल केलेली उपशीर्षके';

  @override
  String get playerStyleAsMade => 'मूळ स्टाईल';

  @override
  String get playerStyleMine => 'माझी स्टाईल';

  @override
  String get playerStatsEngine => 'इंजिन';

  @override
  String get playerStatsPicture => 'चित्र';

  @override
  String get playerStatsVideo => 'व्हिडिओ';

  @override
  String get playerStatsHardware => 'हार्डवेअर';

  @override
  String get playerStatsSoftware => 'सॉफ्टवेअर';

  @override
  String get playerStatsBuffer => 'बफर';

  @override
  String get playerStatsDropped => 'सुटलेल्या फ्रेम्स';

  @override
  String get playerStatsRow => 'प्लेबॅक आकडेवारी';

  @override
  String get playerStatsRowLine =>
      'चित्रपटावर डिकोडर, बिट रेट, बफर आणि सुटलेल्या फ्रेम्स दाखवते';

  @override
  String get playerSeekPicturesRow => 'प्लेबॅक बारवर चित्रे';

  @override
  String get playerSubtitleLanguageAuto =>
      'ॲपची भाषा, किंवा ती नसल्यास इंग्रजी';

  @override
  String playerStartupTrying(String source) {
    return 'प्रयत्न सुरू: $source';
  }

  @override
  String get playerStartupChecking => 'स्रोत तपासत आहे…';

  @override
  String get playerStartupHeld => 'स्रोत निवडा';

  @override
  String get playerStartupChooseFile => 'फाइल निवडा';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count फाइल्स',
      one: '$count फाइल',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'पुन्हा प्रयत्न करा';

  @override
  String get playerStartupElsewhere => 'दुसऱ्या प्लेअरमध्ये उघडा';

  @override
  String playerStartupElsewhereIn(String player) {
    return '$player ॲपमध्ये उघडा';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player ॲप $headers पाठवू शकत नाही. या स्रोताला ते लागू शकतात.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player ॲपमध्ये हे सुरुवातीपासून सुरू होते.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player या डिव्हाइसवर नाही.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player ॲपने लिंक उघडली नाही.';
  }

  @override
  String get nuvioSearchForStreams => 'स्रोत शोधा';

  @override
  String get stremioSearchAddons => 'ॲड-ऑन्समध्ये शोधा';

  @override
  String sourcesDebridSending(String service) {
    return '$service सेवेला मॅग्नेट पाठवत आहे…';
  }

  @override
  String get sourcesDebridReading => 'टॉरेंटमधील फाइल्स वाचत आहे…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: तयार करत आहे…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: डाउनलोड होत आहे $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'डायरेक्ट लिंक अनलॉक करत आहे…';

  @override
  String get titleForgetFailed => 'हे शीर्षक इतिहासामधून हटवता आले नाही';

  @override
  String get titleStillLoading =>
      'अजून लोड होत आहे. याला नेहमीपेक्षा जास्त वेळ लागत आहे.';

  @override
  String get titleOpening => 'उघडत आहे…';

  @override
  String get titleBookmarked => 'बुकमार्क केले';

  @override
  String get titleNameCopied => 'क्लिपबोर्डवर कॉपी केले';

  @override
  String titleRuntimeShort(int count) {
    return '$count मिनिट';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours तास';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours तास $minutes मिनिट';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'सीझन $season, भाग $number';
  }

  @override
  String get titleNextEpisode => 'पुढील भाग';

  @override
  String titleAirsIn(String episode) {
    return '$episode प्रसारित होण्यास अजून';
  }

  @override
  String get titleAiringNow => 'आता प्रसारित होत आहे';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days दिवस',
      one: '$days दिवस',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours तास';
  }

  @override
  String get titleSortAscending => 'भागांचा क्रम: चढता';

  @override
  String get titleSortDescending => 'भागांचा क्रम: उतरता';

  @override
  String titleSpokenRange(int from, int to) {
    return 'भाग $from ते $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, दुसरे भाग निवडा';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label: विशेष भाग $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'विशेष भाग $episode';
  }

  @override
  String get titleMarkWatched => '“पाहिले” अशी खूण करा';

  @override
  String get titleMarkUnwatched => '“पाहिले” ही खूण काढा';

  @override
  String get titleMarkUpTo => 'हा आणि आधीचे भाग “पाहिले” अशी खूण करा';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString भागांवर “पाहिले” अशी खूण केली',
      one: '$countString भागावर “पाहिले” अशी खूण केली',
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
      other: '$countString भागांची “पाहिले” ही खूण काढली',
      one: '$countString भागाची “पाहिले” ही खूण काढली',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'पूर्ववत करा: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. “पूर्ववत करा” बटण भागांच्या वर आहे.';
  }

  @override
  String get titleMarksUndone => 'पूर्ववत केले';

  @override
  String get titleUndoFailed => 'पूर्ववत करता आले नाही. पुन्हा प्रयत्न करा.';

  @override
  String titleMarkNoSeason(String season) {
    return 'लोड झाले नाही: $season. कशावरही खूण केलेली नाही.';
  }

  @override
  String get titleMarksNotSaved =>
      'जतन करता आले नाही. कशावरही खूण केलेली नाही.';

  @override
  String titleLoadingSeason(String season) {
    return '$season लोड होत आहे…';
  }

  @override
  String get titleSelectEpisodes => 'भाग निवडा';

  @override
  String get titleSelectThis => 'निवडा';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString निवडले';
  }

  @override
  String get titleSelectAll => 'सर्व निवडा';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'सर्व $countString';
  }

  @override
  String get titleSelectSeasons => 'सर्व सीझन';

  @override
  String get titleStopSelecting => 'निवडणे थांबवा';

  @override
  String get titleUnwatched => 'पाहिले नाही';

  @override
  String titleSelectNoSeason(String season) {
    return 'लोड झाले नाही: $season. आणखी काहीही निवडले नाही.';
  }

  @override
  String get titleFiller => 'फिलर';

  @override
  String get titleRecap => 'सारांश भाग';

  @override
  String get titleSkipFiller => 'फिलर भाग वगळा';

  @override
  String get titleSkipFillerLine => 'फिलर आणि सारांश';

  @override
  String get titleCast => 'कलाकार';

  @override
  String titleCastVoice(String name) {
    return 'आवाज: $name';
  }

  @override
  String get titleTrailers => 'ट्रेलर आणि इतर व्हिडिओ';

  @override
  String get titleTrailer => 'ट्रेलर';

  @override
  String titleTrailerNumber(int number) {
    return 'ट्रेलर $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked प्रदात्यांपैकी $having',
      one: '$asked प्रदात्यापैकी $having',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count प्रदात्यांमध्ये शोधले',
      one: '$count प्रदात्यामध्ये शोधले',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count प्रदात्यांनी उत्तर दिले नाही',
      one: '$count प्रदात्याने उत्तर दिले नाही',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'तुमच्या प्रदात्यांमध्ये शोधत आहे';

  @override
  String get titleMoreLikeThis => 'यासारखे आणखी';

  @override
  String get nuvioChooseEpisode => 'भाग निवडा';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count स्क्रॅपर',
      one: '$count स्क्रॅपर',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'ॲड-ऑन्समध्ये शोधा: S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ॲड-ऑन्स',
      one: '$count ॲड-ऑन',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count स्रोत',
      one: '$count स्रोत',
    );
    return '$_temp0, $others जतन करता येत नाहीत';
  }

  @override
  String get titleTorrentsStay =>
      'या डिव्हाइसवर टॉरेंट बिल्ट-इन प्लेअरमध्ये सुरू होतात.';

  @override
  String titleTorrentRefused(String player) {
    return 'SkyStream बॅकग्राउंडमध्ये सुरू ठेवण्यास सिस्टमने परवानगी दिली नाही, म्हणून $player ॲपऐवजी हे बिल्ट-इन प्लेअरमध्ये उघडले.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'या टॉरेंटमध्ये अनेक व्हिडिओ आहेत आणि त्यातील कोणता हवा हे $player ॲप विचारू शकत नाही, म्हणून हे बिल्ट-इन प्लेअरमध्ये उघडले.';
  }

  @override
  String get sourcesByHand => 'स्वतः शोधा';

  @override
  String get sourcesByHandHelp =>
      'शीर्षक किंवा TMDB आयडी टाइप करा. फक्त Nuvio स्क्रॅपरमध्ये पुन्हा शोधले जाते.';

  @override
  String get sourcesByHandField => 'शीर्षक किंवा TMDB आयडी';

  @override
  String get sourcesByHandNeedsKey =>
      'TMDB API की नसल्यास फक्त आयडी चालतो, जसे tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'IMDb आयडीसाठी TMDB API की लागते. TMDB आयडी तिच्याशिवाय चालतो.';

  @override
  String get sourcesByHandIsFilm =>
      'तो पत्ता चित्रपटाचा आहे, आणि ही मालिका आहे.';

  @override
  String get sourcesByHandIsSeries =>
      'तो पत्ता मालिकेचा आहे, आणि हा चित्रपट आहे.';

  @override
  String get sourcesByHandFailed => 'TMDB वर शोधता आले नाही. आयडी तरीही चालतो.';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB आयडी $id';
  }

  @override
  String get sourcesByHandReset => 'रिसेट करा';

  @override
  String sourcesSearchingFor(String title) {
    return 'शोधत आहे: $title';
  }

  @override
  String get titleFindStreams => 'स्रोत पहा';

  @override
  String get titleDirectLinks => 'आणखी स्रोत';

  @override
  String get titleDirectFromScrapers =>
      'TMDB आयडीवरून शोधलेले स्रोत, सर्वोत्तम आधी.';

  @override
  String get titleDirectFromAddons => 'तुमच्या ॲड-ऑन्सकडून, सर्वोत्तम आधी.';

  @override
  String get titleDirectFromBoth =>
      'तुमच्या ॲड-ऑन्स आणि स्क्रॅपरकडून, सर्वोत्तम आधी.';

  @override
  String get titleStreamsFromAddons => 'तुमच्या सुरू असलेल्या ॲड-ऑन्सचे स्रोत';

  @override
  String get titleNoAddonHasIt =>
      'तुमच्या कोणत्याही ॲड-ऑनकडे या शीर्षकासाठी स्रोत नाहीत.';

  @override
  String get titleNoDirectNotLinked =>
      'हा ॲनिमे TMDB शी जोडलेला नाही, म्हणून आणखी स्रोत शोधता येत नाहीत.';

  @override
  String get titleNoDirectNeedsKey =>
      'ॲपमध्ये TMDB API की सेट केलेली नाही, म्हणून आणखी स्रोत शोधता येत नाहीत.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB ने API की नाकारली, म्हणून आणखी स्रोत शोधता येत नाहीत.';

  @override
  String get titleNoDirectUnreachable =>
      'TMDB शी संपर्क झाला नाही, म्हणून आणखी स्रोत शोधता येत नाहीत.';

  @override
  String get titleDetailRelease => 'प्रदर्शन';

  @override
  String get titleDetailAwards => 'पुरस्कार';

  @override
  String get titleDetailAddon => 'ॲड-ऑन';

  @override
  String get titleDetailImdbId => 'IMDb आयडी';

  @override
  String get titleStatusRumored => 'चर्चेत';

  @override
  String get titleStatusPlanned => 'नियोजित';

  @override
  String get titleStatusInProduction => 'निर्मिती सुरू';

  @override
  String get titleStatusPostProduction => 'पोस्ट-प्रॉडक्शन';

  @override
  String get titleStatusReleased => 'प्रदर्शित';

  @override
  String get titleStatusReturning => 'मालिका पुढे सुरू राहणार';

  @override
  String get titleStatusEnded => 'समाप्त';

  @override
  String get titleStatusPilot => 'पायलट';

  @override
  String get titleStatusNotReleased => 'अजून प्रदर्शित नाही';

  @override
  String get titleStatusOnHiatus => 'काही काळ स्थगित';

  @override
  String titleCreditDirector(String names) {
    return 'दिग्दर्शक: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'निर्माता: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'लेखक: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names आणि इतर $count',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'डाउनलोड रांगेत';

  @override
  String get downloadIsStarting => 'डाउनलोड सुरू होत आहे';

  @override
  String downloadIsRunning(String percent) {
    return 'डाउनलोड होत आहे $percent';
  }

  @override
  String get downloadIsPaused => 'डाउनलोड थांबवले';

  @override
  String get downloadIsWaiting => 'डाउनलोड प्रतीक्षेत';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString टक्के';
  }

  @override
  String get titleDetailWriter => 'लेखक';

  @override
  String get titleProduction => 'निर्मिती';

  @override
  String titleTagline(String tagline) {
    return '“$tagline”';
  }

  @override
  String get titleSelectSource => 'स्रोत निवडा';

  @override
  String get titleDownloadChecking => 'तपासत आहे…';

  @override
  String get titleDownloadSizeUnknown => 'आकार अज्ञात';

  @override
  String get titleDownloadToUsual => 'तुमच्या डाउनलोड्स फोल्डरमध्ये जतन होईल';

  @override
  String titleDownloadToFolder(String folder) {
    return '$folder या फोल्डरमध्ये जतन होईल';
  }

  @override
  String get titleDownloadToApp =>
      'SkyStream च्या स्वतःच्या फाइल्समध्ये जतन होईल';

  @override
  String get titleDownloadNone => 'यातील एकही स्रोत जतन करता येत नाही.';

  @override
  String get titleDownloadBegun => 'डाउनलोड सुरू झाले';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'त्यानंतर आणखी $countString भाग, प्रत्येक अशाच स्रोतामधून',
      one: 'त्यानंतर आणखी $countString भाग, अशाच स्रोतामधून',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString पैकी पहिला';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString भाग डाउनलोड होत आहेत',
      one: '$countString भाग डाउनलोड होत आहे',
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

    return 'डाउनलोड्समध्ये जोडता आलेले भाग: $totalString पैकी फक्त $countString.';
  }

  @override
  String get titleDownloadOpenSettings => 'डिव्हाइस सेटिंग्ज उघडा';

  @override
  String get titleNoEpisodesNotLinked =>
      'हा ॲनिमे TMDB शी जोडलेला नाही, म्हणून त्याचे भाग दाखवता येत नाहीत.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'ॲपमध्ये TMDB API की सेट केलेली नाही, म्हणून भाग दाखवता येत नाहीत.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB ने API की नाकारली, म्हणून भाग दाखवता येत नाहीत.';

  @override
  String get titleNoEpisodesUnreachable =>
      'TMDB शी संपर्क झाला नाही, म्हणून भाग दाखवता येत नाहीत.';

  @override
  String get titleCopyOutOfReach =>
      'डाउनलोड केलेल्या फाइलपर्यंत पोहोचता येत नाही. कार्ड किंवा ड्राइव्ह जोडलेला आहे का?';

  @override
  String get titleSelectEpisode => 'भाग निवडा';

  @override
  String get playerReasonLinkNotRenewed =>
      'लिंकची मुदत संपली आहे आणि नवीन मिळाली नाही';

  @override
  String get extFilesMissing => 'फाइल्स गहाळ आहेत';

  @override
  String get extFaultEmpty => 'पत्ता किंवा कोड टाका';

  @override
  String get extFaultEmptyAddress => 'पत्ता टाका';

  @override
  String get extFaultBadAddress => 'हा वेब पत्ताही नाही आणि कोडही नाही';

  @override
  String get extFaultNoAddress => 'हा वेब पत्ता नाही';

  @override
  String get extFaultUnknownCode =>
      'हा कोड कोणत्याही रिपॉझिटरीचा नाही. तो बरोबर लिहिला आहे का ते तपासा.';

  @override
  String get extFaultCodeServiceBusy =>
      'कोड ओळखणारी सेवा व्यस्त आहे. एका मिनिटाने पुन्हा प्रयत्न करा, किंवा रिपॉझिटरीचा स्वतःचा पत्ता टाका.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'तो पत्ता वेब पेज दाखवतो. ॲड-ऑनचा स्वतःचा पत्ता एका फाइलकडे नेतो, बहुतेकदा manifest.json.',
      'other': 'तो पत्ता वेब पेज दाखवतो. रिपॉझिटरीचा स्वतःचा पत्ता एका फाइलकडे नेतो, जिच्या नावाच्या शेवटी बहुतेकदा .json असते.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'त्या पत्त्यावर फाइल आहे, पण ती ॲड-ऑन नाही',
      'other': 'त्या पत्त्यावर फाइल आहे, पण ती रिपॉझिटरी नाही',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'फाइल खराब झाली आहे आणि वाचता येत नाही. फक्त तिचा मालकच ती दुरुस्त करू शकतो.';

  @override
  String get extFaultChangedKind =>
      'या पत्त्यावर आता पूर्वीपेक्षा वेगळे काहीतरी आहे. तो हटवा आणि पुन्हा जोडा.';

  @override
  String get extFollowAgain =>
      'या पत्त्यावर आता रिपॉझिटरीजची यादी नाही, एकच रिपॉझिटरी आहे. त्याला फॉलो करणे थांबवा, मग पुन्हा जोडा.';

  @override
  String get extFaultEmptyList => 'यादीत संस्थापित करण्यासारखे काही नाही';

  @override
  String extFaultTooMany(String count) {
    return 'यादी या ॲपसाठी खूप मोठी आहे (जास्तीत जास्त $count)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host साइट सापडली नाही. तुमचे कनेक्शन आणि पत्ता तपासा.',
      'other': 'तो पत्ता सापडला नाही. पत्ता आणि तुमचे कनेक्शन तपासा.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          '$host साइटशी कनेक्ट झाले नाही. तुमचे कनेक्शन तपासा किंवा नंतर प्रयत्न करा.',
      'other': 'कनेक्ट झाले नाही. तुमचे कनेक्शन तपासा किंवा नंतर प्रयत्न करा.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          '$host साइटला उत्तर द्यायला खूप वेळ लागत आहे. नंतर पुन्हा प्रयत्न करा.',
      'other': 'उत्तर यायला खूप वेळ लागत आहे. नंतर पुन्हा प्रयत्न करा.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          '$host साइटचे कनेक्शन सुरक्षित नाही. तुमच्या डिव्हाइसची तारीख आणि वेळ तपासा.',
      'other': 'कनेक्शन सुरक्षित नाही. तुमच्या डिव्हाइसची तारीख आणि वेळ तपासा.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason तुमच्या भागात GitHub अडवलेले असल्यास, GitHub प्रॉक्सी सुरू करा.';
  }

  @override
  String get extFaultNotFound => 'त्या पत्त्यावर काहीही नाही';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host साइट या ॲपला उत्तर देण्यास नकार देत आहे',
      'other': 'या ॲपला उत्तर देण्यास नकार मिळत आहे',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          '$host साइटने थोडे थांबायला सांगितले आहे. काही मिनिटांनी पुन्हा प्रयत्न करा.',
      'other': 'साइटने थोडे थांबायला सांगितले आहे. काही मिनिटांनी पुन्हा प्रयत्न करा.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host साइटवर सध्या अडचण आहे (त्रुटी $number). नंतर प्रयत्न करा.',
      'other': 'सर्व्हरवर सध्या अडचण आहे (त्रुटी $number). नंतर प्रयत्न करा.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'लोड करण्यासाठी आकार खूप मोठा आहे (जास्तीत जास्त $size)';
  }

  @override
  String get extFaultNoRoom =>
      'तुमच्या रिपॉझिटरीजचा एकूण आकार खूप मोठा आहे. आधी एक हटवा.';

  @override
  String get extFaultBadDownload => 'डाउनलोड खराब झाले आहे';

  @override
  String get extFaultWrongPlugin =>
      'डाउनलोडमध्ये यादीतील नव्हे तर दुसरेच एक्सटेंशन आहे, म्हणून ते संस्थापित केले नाही';

  @override
  String get extFaultNameClash =>
      'संस्थापित असलेले एक एक्सटेंशन याच नावाचे फोल्डर वापरते';

  @override
  String get extFaultReservedName =>
      'हे नाव ॲपने स्वतःसाठी राखून ठेवले आहे, म्हणून संस्थापित करता येत नाही';

  @override
  String get extFaultNoSpace => 'या डिव्हाइसवर जागा शिल्लक नाही';

  @override
  String get extFaultMemory =>
      'हे डिव्हाइस देऊ शकते त्यापेक्षा जास्त मेमरी (RAM) लागते';

  @override
  String get extFaultHung =>
      'दोन वेळा उत्तर मिळणे थांबले. ॲप पुन्हा सुरू झाल्यावर आणखी एकदा प्रयत्न होईल.';

  @override
  String get extFaultLoadFailed => 'लोड करता येत नाही';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'लोड करता येत नाही: $words';
  }

  @override
  String get playerPipRowOn =>
      'तुम्ही ॲपमधून बाहेर पडल्यावरही व्हिडिओ छोट्या विंडोमध्ये सुरू राहतो';

  @override
  String get playerPictureInPicture => 'पिक्चर-इन-पिक्चर';

  @override
  String get playerInPictureInPicture => 'छोट्या विंडोमध्ये सुरू आहे';

  @override
  String get playerBringPictureBack => 'चित्र परत आणा';

  @override
  String playerSpokenLeft(String time, String length) {
    return '$time शिल्लक, एकूण $length';
  }

  @override
  String get playerShowTimeLeft => 'शिल्लक वेळ दाखवा';

  @override
  String get playerShowTimePlayed => 'झालेला वेळ दाखवा';

  @override
  String get playerAutoplayNextTitle => 'पुढील भाग सुरू करा';

  @override
  String get playerAutoplayNextOn =>
      'एक भाग संपल्यावर पुढील भाग आपोआप सुरू होतो';

  @override
  String get playerAutoplayNextOff =>
      'पुढील भाग सुचवला जातो, पण आपोआप सुरू होत नाही';

  @override
  String get settingsSkipFillerLine => 'ॲनिमेमधील फिलर आणि सारांश भाग वगळते';

  @override
  String get playerBufferLength => 'बफरची लांबी';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'कमाल $minutes मिनिट';
  }

  @override
  String get playerBufferLengthNote =>
      'मोठा बफर अधूनमधून तुटणारे कनेक्शन सांभाळून घेतो. पण मेमरीची (RAM) मर्यादा असते: चित्र जितके चांगले, तितकी कमी मिनिटे मावतात.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'कमाल $minutes मिनिट, HLS व्हिडिओंसाठी कमाल 2 मिनिट';
  }

  @override
  String get playerDecoder => 'डिकोडर';

  @override
  String get playerDecoderAutoLine => 'या डिव्हाइसला योग्य तो';

  @override
  String get playerDecoderDeviceFirst => 'आधी डिव्हाइस';

  @override
  String get playerDecoderDeviceFirstLine =>
      'डिव्हाइसला जे डिकोड करता येत नाही ते ॲप डिकोड करते';

  @override
  String get playerDecoderAppFirst => 'आधी ॲप';

  @override
  String get playerDecoderAppFirstLine =>
      'चित्र बिघडलेले दिसत असल्यास हे वापरून पहा. यासाठी जास्त वीज लागते';

  @override
  String get playerDecoderDeviceOnly => 'फक्त डिव्हाइस';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'डिव्हाइसला जे डिकोड करता येत नाही ते सुरू होत नाही';

  @override
  String get playerDecoderAppSound => 'चित्र डिव्हाइसकडून, आवाज ॲपकडून';

  @override
  String get playerDecoderAppSoundLine =>
      'आवाज येत नसल्यास किंवा तुटत असल्यास हे वापरून पहा';

  @override
  String get playerDecoderDeviceSound =>
      'चित्र डिव्हाइसकडून, आवाज आधी डिव्हाइसकडून';

  @override
  String get playerDecoderDeviceSoundLine =>
      'डिव्हाइसला डिकोड न करता येणारा आवाजच फक्त ॲप डिकोड करते';

  @override
  String get playerDecoderSwitchOn =>
      'ग्राफिक्स कार्ड व्हिडिओ डिकोड करते, त्यामुळे वीज वाचते';

  @override
  String get playerDecoderSwitchOff =>
      'प्रोसेसर व्हिडिओ डिकोड करतो. चित्र बिघडलेले दिसत असल्यास याने मदत होऊ शकते';

  @override
  String get playerNightMode => 'नाइट मोड';

  @override
  String get playerNightModeLine =>
      'कमी आवाजातील संवादांचा आवाज वाढतो, मोठ्या आवाजाच्या प्रसंगांचा कमी होतो';

  @override
  String get playerNightModeNotHls =>
      'कमी आवाजातील संवादांचा आवाज वाढतो, मोठ्या आवाजाच्या प्रसंगांचा कमी होतो, पण HLS व्हिडिओंमध्ये नाही';

  @override
  String get playerPassthrough => 'ऑडिओ पासथ्रू';

  @override
  String get playerPassthroughAutoLine =>
      'टीव्ही किंवा रिसीव्हरला चालवता येत असल्यास त्याला मूळ आवाज मिळतो, जसे Dolby';

  @override
  String get playerPassthroughOffLine =>
      'हे डिव्हाइस आवाज डिकोड करते. काहीच ऐकू येत नसल्यास हे वापरून पहा';

  @override
  String get playerPassthroughNightMode =>
      'नाइट मोड सुरू असताना वापरले जात नाही';

  @override
  String get playerPassthroughAppSound =>
      'ॲप आवाज डिकोड करत असताना वापरले जात नाही';

  @override
  String get playerAdvanced => 'प्रगत';

  @override
  String get playerToneMapping => 'टोन मॅपिंग';

  @override
  String get playerToneMappingNote =>
      'HDR नसलेल्या स्क्रीनवर HDR व्हिडिओ कसा दिसतो. चित्रपट खूप गडद किंवा खूप फिके दिसत असल्यास दुसरा पर्याय वापरून पहा.';

  @override
  String get playerDeinterlace => 'डीइंटरलेसिंग';

  @override
  String get playerDeinterlaceNote =>
      'टीव्ही रेकॉर्डिंगमध्ये काही हलताना दिसणाऱ्या बारीक रेषा काढून टाकते.';

  @override
  String get playerBackgroundAudio => 'बॅकग्राउंडमध्ये सुरू ठेवा';

  @override
  String get playerBackgroundAudioLine =>
      'दुसरे ॲप उघडल्यावर किंवा स्क्रीन बंद केल्यावरही व्हिडिओचा आवाज ऐकू येतो';

  @override
  String get settingsCrashNotice => 'SkyStream अनपेक्षितपणे बंद झाले.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'रिपोर्ट येथे जतन करता येतो: $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'रिपोर्ट शेअर करा';

  @override
  String get settingsCrashNoticeSave => 'रिपोर्ट जतन करा…';

  @override
  String get settingsResetAlso =>
      'डाउनलोड्स आणि तुमची ट्रॅकर व debrid साइन-इन माहिती हे सर्व तसेच राहील. उपशीर्षक सेवांची खाती आणि तुमच्या स्वतःच्या API की ॲपमधून काढून टाकल्या जातील.';

  @override
  String get settingsResetConfirm => 'रिसेट करा';

  @override
  String get settingsResetClearing => 'साफ करत आहे…';

  @override
  String get settingsResetDone =>
      'सेटिंग्ज, बुकमार्क्स आणि इतिहास साफ झाले आहेत.';

  @override
  String get settingsResetRefused =>
      'रिसेट करता आले नाही. काहीही बदललेले नाही.';

  @override
  String get settingsResetNeedsRoom => 'यासाठी थोडी मोकळी जागा लागू शकते.';

  @override
  String get settingsResetPartly => 'काही डेटा साफ करता आला नाही.';

  @override
  String get settingsResetAgain =>
      'SkyStream रीस्टार्ट करून पुन्हा प्रयत्न करा. यासाठी थोडी मोकळी जागा लागू शकते.';

  @override
  String get settingsFactoryStays =>
      'पूर्ण झालेली डाउनलोड्स या डिव्हाइसवर राहतात, पण SkyStream च्या यादीत दिसत नाहीत. काम पूर्ण झाल्यावर SkyStream बंद होते. नव्याने सुरुवात करण्यासाठी ते पुन्हा उघडा.';

  @override
  String get settingsFactorySure =>
      'हे पूर्ववत करता येणार नाही, हे मला समजले आहे';

  @override
  String get settingsFactoryStopped =>
      'रिसेट थांबले. अपूर्ण डाउनलोड्स हटवली गेली असू शकतात, बाकी सर्व जसेच्या तसे आहे. थोडी जागा मोकळी करून पुन्हा प्रयत्न करा.';

  @override
  String get settingsFactoryDownloads => 'अपूर्ण डाउनलोड्स हटवता आली नाहीत.';

  @override
  String get settingsFactoryDownloadsOff =>
      'SkyStream रीस्टार्ट केल्यावर डाउनलोड्स पुन्हा चालू लागतील.';

  @override
  String get settingsFactorySignIns =>
      'तुमची साइन-इन माहिती हटवता आली नाही: सिस्टमचे पासवर्ड स्टोरेज लॉक आहे किंवा प्रतिसाद देत नाही.';

  @override
  String get settingsFactoryRest => 'बाकीचे हटवा';

  @override
  String get settingsFactoryRefused =>
      'Android ने SkyStream ला ॲपचा डेटा हटवू दिला नाही. Android सेटिंग्जमधील ॲपच्या स्वतःच्या पेजवरून तो हटवता येतो: “स्टोरेज”, नंतर “डेटा साफ करा”.';

  @override
  String get settingsFactoryOpenSettings => 'Android सेटिंग्ज उघडा';

  @override
  String get settingsFactoryDone =>
      'झाले. नव्याने सुरुवात करण्यासाठी SkyStream पुन्हा उघडा.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream ला अजून सर्व काही हटवता आलेले नाही. दुसऱ्या एखाद्या ॲपमध्ये फाइल उघडी असू शकते.';

  @override
  String get settingsResetOnly => 'सेटिंग्ज रिसेट करा';

  @override
  String get settingsResetOnlyLine =>
      'तुमच्या सेटिंग्ज डीफॉल्टवर जातील आणि त्यांच्यासोबत जतन केलेली साइन-इन माहिती हटवली जाईल. बाकी सर्व तसेच राहील.';

  @override
  String get settingsSearch => 'सेटिंग्ज शोधा';

  @override
  String get settingsLogs => 'लॉग';

  @override
  String get settingsLogsNote =>
      'ॲपने अलीकडे काय केले, सर्वात नवीन आधी. रिपोर्टमध्ये हेही असते, सोबत अलीकडील क्रॅश आणि डिव्हाइसची माहिती. यात शीर्षके, साइट्स आणि फोल्डरची नावे असू शकतात; पासवर्ड आणि API की काढून टाकल्या जातात.';

  @override
  String get settingsLogsEmpty => 'अद्याप कशाचीही नोंद झालेली नाही.';

  @override
  String get settingsReportSaveAs => 'जतन करा…';

  @override
  String get settingsReportSave => 'रिपोर्ट जतन करा';

  @override
  String get settingsReportSaveLine =>
      'Download/Skystream मध्ये मजकूर फाइल म्हणून';

  @override
  String settingsReportSaved(String file) {
    return '$file या नावाने जतन केले';
  }

  @override
  String get settingsReportFailed => 'रिपोर्ट तयार करता आला नाही.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream ला येथे फाइल्स जतन करण्याची परवानगी नाही. डिव्हाइसच्या सेटिंग्जमध्ये परवानगी द्या.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count परवाने',
      one: '$count परवाना',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Flutter वर आधारित';

  @override
  String get settingsLicencesUnread => 'परवाने वाचता आले नाहीत.';

  @override
  String get settingsStorage => 'स्टोरेज आणि रिसेट';

  @override
  String get settingsCacheNotCleared => 'काही कॅशे साफ करता आला नाही.';

  @override
  String updateYouHave(String version) {
    return 'सध्याची आवृत्ती: $version';
  }

  @override
  String get updateWhatsNew => 'नवीन काय आहे';

  @override
  String get updateHide => 'लपवा';

  @override
  String get updateHideLine => '“बॅक” बटणाने हे लपते. डाउनलोड सुरू राहते.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version संस्थापित करण्यासाठी तयार आहे.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'संस्थापित करण्यासाठी: $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream ला अजून ॲप्स संस्थापित करण्याची परवानगी नाही. परवानगी द्या आणि पुन्हा प्रयत्न करा.';

  @override
  String get updateNotOpened => 'इन्स्टॉलर उघडला नाही. पुन्हा प्रयत्न करा.';

  @override
  String get updateGone =>
      'डाउनलोड केलेली फाइल आता नाही. ती पुन्हा डाउनलोड करा.';

  @override
  String get updateStopped => 'डाउनलोड थांबले. पुन्हा प्रयत्न करा.';

  @override
  String get updateNoNetwork => 'अपडेट डाउनलोड करता आले नाही: नेटवर्क नाही.';

  @override
  String get updateDamaged => 'फाइल खराब होऊन आली. पुन्हा प्रयत्न करा.';

  @override
  String updateNoRoom(String size) {
    return 'पुरेशी जागा नाही: अपडेटसाठी $size जागा लागते.';
  }

  @override
  String get updateNoFile => 'या आवृत्तीत तुमच्या डिव्हाइससाठी फाइल नाही.';

  @override
  String get updateOpenPage => 'आवृत्तीचे पेज उघडा';

  @override
  String updateUpToDate(String when) {
    return 'अप-टू-डेट · तपासले: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version उपलब्ध आहे';
  }

  @override
  String updateComing(String percent) {
    return 'डाउनलोड होत आहे · $percent';
  }

  @override
  String get updateReadyLine => 'संस्थापित करण्यासाठी तयार';

  @override
  String get updateChecking => 'तपासत आहे…';

  @override
  String get updateNeverChecked => 'अद्याप तपासले नाही';

  @override
  String get updateCheckNoNetwork => 'तपासता आले नाही: नेटवर्क नाही';

  @override
  String get updateCheckNoAnswer =>
      'तपासता आले नाही: GitHub कडून उत्तर मिळाले नाही';

  @override
  String get updateCheckTooMany =>
      'तपासता आले नाही: खूप जास्त विनंत्या. नंतर पुन्हा प्रयत्न करा.';

  @override
  String get updateCheckUnread =>
      'तपासता आले नाही: GitHub चे उत्तर वाचता आले नाही';

  @override
  String get providersAllOff => 'तुमचे प्रदाते बंद आहेत';

  @override
  String get providersAllOffBody => 'एक्सटेंशन्समध्ये एक सुरू करा.';

  @override
  String get playerKeepRunningChannel => 'दुसऱ्या प्लेअरमधील टॉरेंट';

  @override
  String get playerKeepRunningTitle => 'SkyStream सुरू आहे';

  @override
  String get playerKeepRunningText =>
      'दुसऱ्या प्लेअरला व्हिडिओ येथून मिळतो. “थांबवा” दाबल्यास तो तेथेही थांबतो.';

  @override
  String get playerKeepRunningStop => 'थांबवा';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'हे $system ॲड-ऑन आहे. ते येथे जोडा: $page.',
      'other': 'ही $system रिपॉझिटरी आहे. ती येथे जोडा: $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'तपासत आहे…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'रिपॉझिटरी $done / $total: तपासत आहे…',
      one: '$total रिपॉझिटरी तपासत आहे…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count प्रदाते अपडेट होत आहेत…',
      one: '$count प्रदाता अपडेट होत आहे…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'ऑफलाइन · संस्थापित असलेले चालते';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'लक्ष देणे आवश्यक: $count',
      one: 'लक्ष देणे आवश्यक: $count',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'तपासता आले नाही: $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count रिपॉझिटरीज तपासता आल्या नाहीत',
      one: '$count रिपॉझिटरी तपासता आली नाही',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return 'अपडेट केले: $count';
  }

  @override
  String get extHubUpToDate => 'अप-टू-डेट';

  @override
  String get extHubAutomatic => 'प्रदाते आपोआप अपडेट होतात';

  @override
  String get extNotChecked => 'अद्याप तपासले नाही';

  @override
  String extChecked(String when) {
    return 'तपासले: $when';
  }

  @override
  String get extAgoNow => 'आत्ताच';

  @override
  String extAgoMinutes(int count) {
    return '$count मिनिट आधी';
  }

  @override
  String extAgoHours(int count) {
    return '$count तास आधी';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count दिवस आधी',
      one: '$count दिवस आधी',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'संस्थापित होत आहे…';

  @override
  String extRowUpdatingTo(String version) {
    return '$version वर अपडेट होत आहे…';
  }

  @override
  String get extRowUpdating => 'अपडेट होत आहे…';

  @override
  String get extRowRemoving => 'हटवत आहे…';

  @override
  String get extRowLoading => 'लोड होत आहे…';

  @override
  String get extRowInstallFailed => 'संस्थापित करता आले नाही';

  @override
  String extRowUpdateFailedTo(String version) {
    return '$version वर अपडेट अयशस्वी';
  }

  @override
  String get extRowUpdateFailed => 'अपडेट अयशस्वी';

  @override
  String get extRowRemoveFailed => 'हटवता आले नाही';

  @override
  String extRowUpdatedTo(String version) {
    return '$version वर अपडेट केले';
  }

  @override
  String get extRowUpdated => 'अपडेट केले';

  @override
  String get extRowRemoved => 'हटवले';

  @override
  String extRowNewer(String version) {
    return 'आवृत्ती $version उपलब्ध आहे';
  }

  @override
  String extCheckRunning(String host) {
    return '$host: पडताळणी होत आहे…';
  }

  @override
  String extCheckUnreachable(String host) {
    return '$host: संपर्क झाला नाही';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host साइटने या ॲपला अडवले आहे';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host साइट दुसऱ्या साइटवर नेते';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host साइटला अजूनही पडताळणी हवी आहे';
  }

  @override
  String get extCheckOutdated => 'नवीन Android System WebView लागते';

  @override
  String extCheckRefused(String host) {
    return '$host साइट अजूनही या ॲपला नकार देत आहे';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host साइट पुन्हा पुन्हा पडताळणी मागत आहे';
  }

  @override
  String get extInstallCopy => 'ही प्रत संस्थापित करा';

  @override
  String extInstallNamed(String name) {
    return '$name संस्थापित करा';
  }

  @override
  String extInstallCopyNamed(String name) {
    return '$name: ही प्रत संस्थापित करा';
  }

  @override
  String get extNotInAnyRepository => 'कोणत्याही रिपॉझिटरीमध्ये नाही';

  @override
  String get extBadgeDown => 'ठप्प';

  @override
  String get extBadgeSlow => 'संथ';

  @override
  String get extBadgeBeta => 'बीटा';

  @override
  String get extBadgeNew => 'नवीन';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString प्रदाते',
      one: '$countString प्रदाता',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString संस्थापित';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString नवीन';
  }

  @override
  String get extRepoEmpty => 'यादी रिकामी आहे';

  @override
  String get extRepoFailed => 'लोड झाली नाही';

  @override
  String extRepoFrom(String name) {
    return 'संग्रह: $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString रिपॉझिटरीज फॉलो करतो',
      one: '$countString रिपॉझिटरी फॉलो करतो',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'रिपॉझिटरीजमध्ये';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString प्रदात्यांमध्ये शोधा',
      one: '$countString प्रदात्यामध्ये शोधा',
      zero: 'प्रदाते शोधा',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return '“$query” या शोधाशी जुळणारा प्रदाता नाही';
  }

  @override
  String get extNothingInstalled =>
      'अद्याप काहीही संस्थापित नाही. प्रदाते संस्थापित करण्यासाठी खाली एखादी रिपॉझिटरी उघडा.';

  @override
  String get extFirstRunTitle => 'प्रदाते मिळवण्यासाठी रिपॉझिटरी जोडा';

  @override
  String get extFirstRunBody =>
      'रिपॉझिटरीजमध्ये तुम्ही संस्थापित करू शकता अशा प्रदात्यांची यादी असते. पत्ता पेस्ट करा किंवा कोड टाइप करा.';

  @override
  String get extAddRepository => 'रिपॉझिटरी जोडा';

  @override
  String get refreshRepository => 'रिफ्रेश करा';

  @override
  String extensionSystemOff(String system) {
    return '$system बंद आहे';
  }

  @override
  String extFormSubtitle(String version) {
    return 'सेटिंग्ज · आवृत्ती $version';
  }

  @override
  String get extFormProviders => 'प्रदाते';

  @override
  String get extFormNoneOn => 'एकही प्रदाता सुरू नाही';

  @override
  String get extFormAddress => 'वेबसाइटचा पत्ता';

  @override
  String get extFormAddressOwn => 'एक्सटेंशनचा स्वतःचा';

  @override
  String get extFormAddressOther => 'दुसरा पत्ता…';

  @override
  String get extFormNothing => 'येथे सेट करण्यासाठी काहीही नाही.';

  @override
  String get extFormSwitchOn =>
      'सर्व सेटिंग्ज पाहण्यासाठी हे एक्सटेंशन सुरू करा.';

  @override
  String get extFormNotRunning => 'हे एक्सटेंशन सध्या चालत नाही';

  @override
  String get extFormReading => 'सेटिंग्ज वाचत आहे…';

  @override
  String extFormMissing(String reason) {
    return 'काही सेटिंग्ज दिसत नसतील: $reason';
  }

  @override
  String get extFormDiscardTitle => 'तुमचे बदल टाकून द्यायचे?';

  @override
  String get extFormDiscard => 'टाकून द्या';

  @override
  String get extFormKeepEditing => 'बदल करत राहा';

  @override
  String get extFormNotSaved =>
      'जतन करता आले नाही. तुम्ही केलेले बदल अजून येथे आहेत. पुन्हा प्रयत्न करा.';

  @override
  String get extFormNoRoom =>
      'जतन करता आले नाही: या डिव्हाइसवर जागा नाही. तुम्ही केलेले बदल अजून येथे आहेत. थोडी जागा मोकळी करा आणि पुन्हा जतन करा.';

  @override
  String get extFormSaved => 'सेटिंग्ज जतन केल्या';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$all पैकी $off प्रदाते बंद आहेत',
      one: '$all पैकी $off प्रदाता बंद आहे',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'तुमच्याकडील प्रतीच्या जागी $repoName या रिपॉझिटरीमधील आवृत्ती $version संस्थापित होईल आणि यापुढे अपडेट फक्त याच रिपॉझिटरीमधून येतील.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'या एक्सटेंशनमध्ये तुम्ही जे सेट केले आहे ते, पासवर्डसह, तुमच्या सध्याच्या प्रतीसोबतच राहील, आणि तुम्ही त्या प्रतीवर परत गेल्यास ते पुन्हा मिळेल. नवीन प्रतीत सर्व काही नव्याने सेट करावे लागेल. $repoName या रिपॉझिटरीवर विश्वास असेल तरच संस्थापित करा.';
  }

  @override
  String playerGoOnFrom(String time) {
    return '$time पासून पुढे पहा';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return '$time पासून पुढे पहा, जेथे तुम्ही दुसऱ्या डिव्हाइसवर पाहणे थांबवले होते';
  }

  @override
  String extInstallFrom(String name) {
    return 'येथून संस्थापित करा: $name';
  }

  @override
  String get extDetailUpdatesFrom => 'अपडेट येथून येतात';

  @override
  String get extDetailAlsoIn => 'इतर रिपॉझिटरीज';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version ($newer उपलब्ध)';
  }

  @override
  String get extDetailAuthors => 'डेव्हलपर';

  @override
  String get extDetailLanguages => 'भाषा';

  @override
  String get extDetailTypes => 'प्रकार';

  @override
  String get extDetailSize => 'आकार';

  @override
  String get extDetailPackage => 'पॅकेज आयडी';

  @override
  String get extDetailUnlisted =>
      'काम सुरू राहील, पण यापुढे अपडेट मिळणार नाहीत';

  @override
  String extDetailUndo(String name) {
    return 'पूर्ववत करण्यासाठी येथून पुन्हा संस्थापित करा: $name';
  }

  @override
  String extRemoveBody(String name) {
    return '$name या एक्सटेंशनमधून केलेले बुकमार्क्स राहतील. या एक्सटेंशनमध्ये तुम्ही जे सेट केले आहे ते, पासवर्डसह, तुम्ही हटवेपर्यंत या डिव्हाइसवर राहील.';
  }

  @override
  String get extForget => 'याच्या सेटिंग्ज हटवा';

  @override
  String extForgetTitle(String name) {
    return '$name: सेटिंग्ज हटवायच्या?';
  }

  @override
  String get extForgetBody =>
      'या एक्सटेंशनने या डिव्हाइसवर ठेवलेले सर्व काही, पासवर्डसह, हटवले जाईल. ते पुन्हा संस्थापित केल्यास सर्व काही नव्याने सेट करावे लागेल.';

  @override
  String extForgotten(String name) {
    return '$name: सेटिंग्ज हटवल्या';
  }

  @override
  String extToastInstalled(String name) {
    return '$name संस्थापित केले';
  }

  @override
  String extToastUpdated(String name) {
    return '$name अपडेट केले';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'संस्थापित करता आले नाही: $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'अपडेट करता आले नाही: $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'हटवता आले नाही: $name';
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
          'रिपॉझिटरी आणि तिच्यामधून संस्थापित केलेले $countString प्रदाते हटवले जातील.',
      one:
          'रिपॉझिटरी आणि तिच्यामधून संस्थापित केलेला $countString प्रदाता हटवला जाईल.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'रिपॉझिटरी हटवली जाईल.';

  @override
  String get extRemoveRepoNothing => 'तिच्यामधून काहीही संस्थापित केलेले नाही.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString प्रदाते राहतील आणि त्यांना $name या रिपॉझिटरीमधून अपडेट मिळतील.',
      one:
          '$countString प्रदाता राहील आणि त्याला $name या रिपॉझिटरीमधून अपडेट मिळतील.',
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
      other:
          '$countString प्रदाते राहतील, पण त्यांना यापुढे अपडेट मिळणार नाहीत.',
      one: '$countString प्रदाता राहील, पण त्याला यापुढे अपडेट मिळणार नाहीत.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'हटवल्या जाणाऱ्या एक्सटेंशन्सच्या सेटिंग्ज, पासवर्डसह, या डिव्हाइसवर राहतील.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return '$name या संग्रहाला फॉलो करणे थांबेल.';
  }

  @override
  String get extRemoveRepoChanged => 'दरम्यान काहीतरी बदलले आहे.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return '$repoName या रिपॉझिटरीमधील आवृत्ती $version संस्थापित होईल आणि यापुढे अपडेट फक्त याच रिपॉझिटरीमधून येतील.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'हटवलेल्या प्रतीने या डिव्हाइसवर जे ठेवले आहे ते, पासवर्डसह, तिचेच राहील आणि नवीन प्रतीला ते वाचता येणार नाही. $repoName या रिपॉझिटरीवर विश्वास असेल तरच संस्थापित करा.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'टॉरेंट तुमच्या debrid सेवेद्वारे डायरेक्ट लिंक म्हणून चालवते.';

  @override
  String get debridNotPremium => 'हे प्रीमियम खाते नाही';

  @override
  String debridCodeRefused(String service) {
    return '$service सेवेला हा कोड आता मान्य नाही';
  }

  @override
  String get debridCodeUnread => 'जतन केलेला कोड आत्ता वाचता येत नाही';

  @override
  String get debridStoreUnread => 'सुरक्षित स्टोरेज आत्ता वाचता येत नाही';

  @override
  String get debridService => 'सेवा';

  @override
  String get debridCode => 'कोड';

  @override
  String get debridShowCode => 'कोड दाखवा';

  @override
  String debridCodeFrom(String page) {
    return 'तो येथून कॉपी करा: $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'तुमचा $service कोड टाका.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'तुमचा $service कोड टाका. जतन केलेला कोड आत्ता वाचता येत नाही.';
  }

  @override
  String get debridCodeSaved => 'कोड जतन केलेला आहे.';

  @override
  String get debridReplace => 'बदला';

  @override
  String debridCodeWrong(String service) {
    return '$service सेवेनुसार हा कोड चुकीचा आहे. तुमच्या खात्याच्या पेजवरून तो पुन्हा कॉपी करा.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service सेवेने वेळेत उत्तर दिले नाही.';
  }

  @override
  String get debridOffline => 'तुम्ही ऑफलाइन आहात असे दिसते.';

  @override
  String debridTrouble(String service) {
    return '$service सेवेत सध्या अडचण आहे.';
  }

  @override
  String debridTooMany(String service) {
    return '$service सेवेला खूप जास्त विनंत्या मिळाल्या. एक मिनिट थांबा.';
  }

  @override
  String debridBlocked(String service) {
    return '$service सेवा या नेटवर्कला नकार देत आहे. VPN किंवा तुमची इंटरनेट कंपनी हे कारण असू शकते.';
  }

  @override
  String debridLocked(String service) {
    return '$service सेवेने हे खाते लॉक केले आहे.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service सेवेचा संदेश: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service सेवेचे उत्तर SkyStream ला वाचता येत नाही. नंतर पुन्हा प्रयत्न करा.';
  }

  @override
  String get debridNotSaved => 'कोड जतन करता आला नाही. स्टोरेज भरले आहे का?';

  @override
  String get debridNotDeleted => 'कोड हटवता आला नाही. स्टोरेज भरले आहे का?';

  @override
  String get debridCodeUnreadNote =>
      'जतन केलेला कोड आत्ता वाचता येत नाही. तो वाचता येईपर्यंत debrid बंद राहील.';

  @override
  String get debridStoreUnreadNote =>
      'सुरक्षित स्टोरेज आत्ता वाचता येत नाही. ते वाचता येईपर्यंत त्यात जतन केलेला कोड चालणार नाही.';

  @override
  String get debridDisconnectBody =>
      'जतन केलेला कोड हटवला जाईल. पुन्हा कनेक्ट करण्यासाठी तो पुन्हा टाकावा लागेल.';

  @override
  String get libraryReasonDebridSignIn => 'debrid सेवेत साइन इन करा';

  @override
  String get libraryReasonDebridAccount =>
      'debrid खाते सध्या आणखी काही घेत नाही';

  @override
  String get libraryReasonDebridFetch => 'debrid सेवेला हे मिळवता आले नाही';

  @override
  String get libraryDebridFetches => 'debrid सेवा हे मिळवत आहे';

  @override
  String get libraryNoticeOpen => 'पुढे सुरू ठेवण्यासाठी SkyStream उघडा.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString डाउनलोड्स',
      one: '$countString डाउनलोड',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count डाउनलोड्स पूर्ण झाली',
      one: '$count डाउनलोड पूर्ण झाले',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count डाउनलोड्स थांबली',
      one: '$count डाउनलोड थांबले',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'या डिव्हाइसवर आणखी मेमरी (RAM) मोकळी होण्याची वाट पाहत आहे';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'सर्व संस्थापित करा ($countString)';
  }

  @override
  String get extAllInstalled => 'सर्व संस्थापित झाले';

  @override
  String get extStop => 'थांबवा';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'संस्थापित होत आहे: $totalString पैकी $atString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString अयशस्वी';
  }

  @override
  String get extInstallStopped => 'थांबवले';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'दुसऱ्या रिपॉझिटरीमधून: $countString',
      one: 'दुसऱ्या रिपॉझिटरीमधून: $countString',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'संस्थापित प्रत येथून: $name';
  }

  @override
  String get extStopFollowing => 'फॉलो करणे थांबवा';

  @override
  String extStopFollowingAsk(String name) {
    return '$name: फॉलो करणे थांबवायचे?';
  }

  @override
  String get extStopFollowingBody =>
      'या संग्रहाने आणलेल्या रिपॉझिटरीज त्यांच्या एक्सटेंशन्ससह राहतील. संग्रहात नवीन आलेल्या रिपॉझिटरीज यापुढे जोडल्या जाणार नाहीत.';

  @override
  String get extCollectionBrought => 'आणलेल्या रिपॉझिटरीज';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'यादीतील इतर $count येथे नाहीत.',
      one: 'यादीतील इतर $count येथे नाही.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone =>
      'या संग्रहातील एकही रिपॉझिटरी येथे नाही.';

  @override
  String get extAddHelp => 'पत्ता पेस्ट करा किंवा कोड टाइप करा.';

  @override
  String get extAddField => 'रिपॉझिटरीचा पत्ता किंवा कोड';

  @override
  String get extAddPaste => 'पेस्ट करा';

  @override
  String get extAddNothingToPaste => 'पेस्ट करण्यासाठी मजकूर नाही';

  @override
  String get extAddAdd => 'जोडा';

  @override
  String get extAddAdding => 'जोडत आहे…';

  @override
  String extAddReading(int done, int total) {
    return 'रिपॉझिटरी $done / $total…';
  }

  @override
  String extAddOpenPage(String page) {
    return '$page उघडा';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'जोडले: $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'जोडले: $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$name या संग्रहातील $count रिपॉझिटरीज जोडल्या',
      one: '$name या संग्रहातील $count रिपॉझिटरी जोडली',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return '$name या संग्रहातून जोडलेल्या रिपॉझिटरीज: $total पैकी $count';
  }

  @override
  String extAddAlready(String name) {
    return 'आधीच जोडलेले आहे · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'सेटिंग्ज, लक्ष देणे आवश्यक';

  @override
  String extNewsUpdatedOne(String name) {
    return '$name अपडेट झाले';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return '$first आणि $second अपडेट झाले';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count प्रदाते अपडेट झाले',
      one: '$count प्रदाता अपडेट झाला',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'नवीन प्रदाता: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'नवीन प्रदाते: $first आणि $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count नवीन प्रदाते',
      one: '$count नवीन प्रदाता',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count एक्सटेंशन्स अपडेट झाली',
      one: '$count एक्सटेंशन अपडेट झाले',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'नवीन एक्सटेंशन: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'नवीन एक्सटेंशन्स: $first आणि $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count नवीन एक्सटेंशन्स',
      one: '$count नवीन एक्सटेंशन',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'या एक्सटेंशनच्या सेटिंग्ज कोणत्या रिपॉझिटरीसाठी आहेत हे माहीत नाही, म्हणून नवीन प्रत त्या, पासवर्डसह, वाचू शकते. $repoName या रिपॉझिटरीवर विश्वास असेल तरच संस्थापित करा.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'या एक्सटेंशनमध्ये तुम्ही जे सेट केले आहे ते, पासवर्डसह, $repoName या रिपॉझिटरीमधील प्रतीसाठी होते, म्हणून ते नवीन प्रतीला मिळेल. या रिपॉझिटरीवर विश्वास असेल तरच संस्थापित करा.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'या एक्सटेंशनमध्ये तुम्ही जे सेट केले आहे ते, पासवर्डसह, $source या रिपॉझिटरीमधील प्रतीसाठी ठेवले आहे. नवीन प्रतीला ते वाचता येणार नाही. $repoName या रिपॉझिटरीवर विश्वास असेल तरच संस्थापित करा.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'या एक्सटेंशनमध्ये तुम्ही जे सेट केले आहे ते, पासवर्डसह, तुमच्या सध्याच्या प्रतीसोबतच राहील. पूर्वी $repoName या रिपॉझिटरीमधील प्रत असताना तुम्ही जे सेट केले होते, ते नवीन प्रतीला पुन्हा मिळेल. या रिपॉझिटरीवर विश्वास असेल तरच संस्थापित करा.';
  }

  @override
  String extKeptFrom(String source) {
    return '$source या रिपॉझिटरीमधील प्रतीच्या सेटिंग्ज ठेवलेल्या आहेत. या प्रतीला त्या वाचता येत नाहीत.';
  }

  @override
  String get extKeptOld =>
      'पूर्वीच्या सेटिंग्ज ठेवलेल्या आहेत, पण त्या कोणत्या रिपॉझिटरीसाठी आहेत हे माहीत नाही. या प्रतीला त्या वाचता येत नाहीत.';

  @override
  String get extKeptUse => 'येथे वापरा';

  @override
  String extKeptUseFrom(String source) {
    return '$source या रिपॉझिटरीमधील प्रतीच्या सेटिंग्ज वापरा';
  }

  @override
  String get extKeptUseOld => 'पूर्वीच्या सेटिंग्ज वापरा';

  @override
  String extKeptTitle(String name) {
    return '$name: या सेटिंग्ज येथे वापरायच्या?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return '$name: या सेटिंग्ज येथे वापरल्यास, तुम्ही $source या रिपॉझिटरीसाठी जे सेट केले आहे ते, पासवर्डसह, ही प्रत वाचू शकेल, आणि या प्रतीमध्ये तुम्ही जे सेट केले आहे ते हटवले जाईल. $repoName या रिपॉझिटरीवर विश्वास असेल तरच हे करा.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return '$name: या सेटिंग्ज कोणत्या रिपॉझिटरीसाठी आहेत हे माहीत नाही. त्या येथे वापरल्यास, ही प्रत त्या, पासवर्डसह, वाचू शकेल, आणि या प्रतीमध्ये तुम्ही जे सेट केले आहे ते हटवले जाईल. $repoName या रिपॉझिटरीवर विश्वास असेल तरच हे करा.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name: सेटिंग्ज आता वापरात आहेत';
  }

  @override
  String get titleChannelDetails => 'चॅनेल तपशील';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'आता गुणवत्ता $quality आहे. या डिव्हाइससाठी $better खूप जड आहे.';
  }

  @override
  String get titleDownloadByDebrid => 'तुमची debrid सेवा हे मिळवून देईल';

  @override
  String get titleDownloadAllByDebrid => 'तुमची debrid सेवा हे भाग मिळवून देईल';

  @override
  String titleDebridRefused(String service) {
    return '$service सेवेला कोड मान्य नाही';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'तो येथे पुन्हा टाका: $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'आता अपडेट येथून येतात: $name';
  }

  @override
  String get extAboutProvider => 'या प्रदात्याबद्दल';

  @override
  String extHubPaused(String system) {
    return '$system बंद असताना अपडेट थांबतात';
  }

  @override
  String get extNuvioSwitch => 'Nuvio स्क्रॅपर';

  @override
  String get extNuvioOn =>
      'तुमच्या इतर एक्सटेंशन्ससोबत चित्रपट आणि मालिकांसाठी स्रोत शोधा.';

  @override
  String get extNuvioOff =>
      'बंद: कोणत्याही स्क्रॅपरमध्ये स्रोत शोधले जात नाहीत. काहीही हटवलेले नाही.';

  @override
  String get extLeftForgetOne => 'सेटिंग्ज हटवा';

  @override
  String get extLeftForget => 'सेटिंग्ज हटवा';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString प्रदात्यांच्या सेटिंग्ज शिल्लक आहेत',
      one: '$countString प्रदात्याच्या सेटिंग्ज शिल्लक आहेत',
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
      other: 'सेटिंग्ज शिल्लक असलेले: $countString',
      one: 'सेटिंग्ज शिल्लक असलेले: $countString',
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
      other: '$countString प्रदात्यांच्या सेटिंग्ज हटवायच्या?',
      one: '$countString प्रदात्याच्या सेटिंग्ज हटवायच्या?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody =>
      'पासवर्डही हटवले जातील. हे पूर्ववत करता येणार नाही.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString प्रदात्यांच्या सेटिंग्ज हटवल्या',
      one: '$countString प्रदात्याच्या सेटिंग्ज हटवल्या',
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
      other: '$countString प्रदात्यांच्या सेटिंग्ज हटवता आल्या नाहीत',
      one: '$countString प्रदात्याच्या सेटिंग्ज हटवता आल्या नाहीत',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'हटवण्यासाठी सेटिंग्ज शिल्लक नाहीत';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString एक्सटेंशन्स अपडेट होत आहेत…',
      one: '$countString एक्सटेंशन अपडेट होत आहे…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'ऑफलाइन · संस्थापित असलेले चालते';

  @override
  String get extHubAutomaticExtensions => 'एक्सटेंशन्स आपोआप अपडेट होतात';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString एक्सटेंशन्स',
      one: '$countString एक्सटेंशन',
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
      other: '$countString एक्सटेंशन्समध्ये शोधा',
      one: '$countString एक्सटेंशनमध्ये शोधा',
      zero: 'एक्सटेंशन्स शोधा',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return '“$query” या शोधाशी जुळणारे एक्सटेंशन नाही';
  }

  @override
  String get extNothingInstalledExtensions =>
      'अद्याप काहीही संस्थापित नाही. एक्सटेंशन्स संस्थापित करण्यासाठी खाली एखादी रिपॉझिटरी उघडा.';

  @override
  String get extFirstRunExtensionsTitle =>
      'एक्सटेंशन्स मिळवण्यासाठी रिपॉझिटरी जोडा';

  @override
  String get extFirstRunExtensionsBody =>
      'रिपॉझिटरीजमध्ये तुम्ही संस्थापित करू शकता अशा एक्सटेंशन्सची यादी असते. पत्ता पेस्ट करा किंवा कोड टाइप करा.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'रिपॉझिटरी आणि तिच्यामधून संस्थापित केलेली $countString एक्सटेंशन्स हटवली जातील.',
      one:
          'रिपॉझिटरी आणि तिच्यामधून संस्थापित केलेले $countString एक्सटेंशन हटवले जाईल.',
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
      other:
          '$countString एक्सटेंशन्स राहतील, पण त्यांना यापुढे अपडेट मिळणार नाहीत.',
      one: '$countString एक्सटेंशन राहील, पण त्याला यापुढे अपडेट मिळणार नाहीत.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'या एक्सटेंशनबद्दल';

  @override
  String get extAboutScraper => 'या स्क्रॅपरबद्दल';

  @override
  String extRemoveBodyBookmarks(String name) {
    return '$name या एक्सटेंशनमधून केलेले बुकमार्क्स राहतील.';
  }

  @override
  String get extAddHelpLink =>
      'पत्ता किंवा cloudstreamrepo:// लिंक पेस्ट करा, किंवा कोड टाइप करा.';

  @override
  String get extAddsRepositories => 'रिपॉझिटरीज जोडते';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names आणि आणखी $countString';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'आवृत्ती $version तयार आहे. $system सुरू केल्यावर ती संस्थापित होईल.';
  }

  @override
  String extAddedBy(String name) {
    return 'जोडणारे एक्सटेंशन: $name';
  }

  @override
  String extOpenSite(String host) {
    return '$host उघडा';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'सपोर्ट ($countString)';
  }

  @override
  String get extWindowOpening => 'सेटिंग्ज उघडत आहे…';

  @override
  String get extWindowOpeningMessages => 'संदेश उघडत आहे…';

  @override
  String get extWindowNone => 'आता सेटिंग्जची विंडो नाही';

  @override
  String get extWindowNoMessages => 'आता संदेश नाहीत';

  @override
  String get extWindowNotOpened => 'विंडो उघडता आली नाही';

  @override
  String get extWindowApplying => 'सेटिंग्ज लागू करत आहे…';

  @override
  String get extWindowApplied => 'सेटिंग्ज लागू केल्या';

  @override
  String get extWindowNotApplied => 'जतन केले, पण आता लोड होत नाही';

  @override
  String get extWindowStopped => 'विंडो बंद पडली';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'या डिव्हाइसमध्ये मेमरी (RAM) कमी आहे, म्हणून एकच वापरले जाते';

  @override
  String get extFormPassword => 'पासवर्ड जतन केलेला आहे';

  @override
  String get extFormPasswordShut =>
      'पासवर्ड जतन केलेला आहे, पण आत्ता वाचता येत नाही';

  @override
  String get extFormPasswordLost => 'जतन केलेला पासवर्ड आता वाचता येत नाही';

  @override
  String get extFormPasswordReplace => 'बदला';

  @override
  String get extFormPasswordRemove => 'हटवा';

  @override
  String get extFormPasswordGoes => 'जतन केल्यावर हटवला जाईल';

  @override
  String get extFormPasswordEmpty =>
      'जतन केलेला पासवर्ड ठेवण्यासाठी रिकामे सोडा.';

  @override
  String get extFormNoNumber => 'ही संख्या नाही';

  @override
  String get extFormNotChosen => 'निवडलेले नाही';

  @override
  String get extFormDefaults => 'डीफॉल्ट सेटिंग्ज वापरा';

  @override
  String get extFormShut =>
      'या डिव्हाइसचे सुरक्षित स्टोरेज प्रतिसाद देत नाही, म्हणून जतन केलेला पासवर्ड आत्ता वाचता येत नाही. तो वाचता येईपर्यंत हा स्क्रॅपर चालणार नाही.';

  @override
  String get extFormLost =>
      'जतन केलेल्या काही सेटिंग्ज या डिव्हाइसवर आता वाचता येत नाहीत. तुम्ही त्या पुन्हा टाकून जतन करेपर्यंत हा स्क्रॅपर चालणार नाही.';

  @override
  String get extFormKeyShut =>
      'जतन करता आले नाही: या डिव्हाइसचे सुरक्षित स्टोरेज प्रतिसाद देत नाही. तुम्ही केलेले बदल अजून येथे आहेत. पुन्हा प्रयत्न करा, किंवा “तरीही जतन करा” निवडा: मग स्क्रॅपरसाठी जतन केलेले बाकी सर्व पासवर्ड तुम्हाला पुन्हा टाकावे लागतील.';

  @override
  String get extFormUnread =>
      'जतन केलेल्या सेटिंग्ज आत्ता वाचता येत नाहीत. त्या तशाच ठेवल्या आहेत.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. जतन केलेल्या सेटिंग्ज तशाच ठेवल्या आहेत.';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString स्क्रॅपर',
      one: '$countString स्क्रॅपर',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString सुरू';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'हटवले: $countString';
  }

  @override
  String get extNotCheckedNow => 'तपासले नाही';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString स्क्रॅपरमध्ये शोधा',
      one: '$countString स्क्रॅपरमध्ये शोधा',
      zero: 'स्क्रॅपर शोधा',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return '“$query” या शोधाशी जुळणारा स्क्रॅपर नाही';
  }

  @override
  String get extNothingOn =>
      'एकही स्क्रॅपर सुरू नाही. काही सुरू करण्यासाठी खाली एखादी रिपॉझिटरी उघडा.';

  @override
  String get extFirstRunScrapersTitle => 'स्क्रॅपर मिळवण्यासाठी रिपॉझिटरी जोडा';

  @override
  String get extFirstRunScrapersBody =>
      'रिपॉझिटरीजमध्ये तुम्ही सुरू करू शकता अशा स्क्रॅपरची यादी असते. एखाद्या रिपॉझिटरीचा पत्ता पेस्ट करा.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString स्क्रॅपर अपडेट होत आहेत…',
      one: '$countString स्क्रॅपर अपडेट होत आहे…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'ऑफलाइन · स्क्रॅपर तसेच राहतील';

  @override
  String get extHubAutomaticScrapers => 'स्क्रॅपर आपोआप अपडेट होतात';

  @override
  String get extTest => 'चाचणी घ्या';

  @override
  String get extTesting => 'चाचणी सुरू आहे…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString स्रोत',
      one: '$countString स्रोत',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return '${height}p पर्यंत';
  }

  @override
  String get extTestNone => 'चाचणी शीर्षकासाठी स्रोत नाहीत';

  @override
  String get extTestNoneWhy =>
      'छोट्या किंवा प्रादेशिक साइटच्या स्क्रॅपरकडे ते शीर्षक नसणे शक्य आहे';

  @override
  String get extTestFailed => 'चाचणी अयशस्वी झाली';

  @override
  String extTestFailedWhy(String reason) {
    return 'चाचणी अयशस्वी झाली: $reason';
  }

  @override
  String get extPasswordMissing => 'पासवर्ड गहाळ आहे';

  @override
  String get extPasswordMissingWhy =>
      'जतन केलेला पासवर्ड या डिव्हाइसला वाचता येत नाही. तो स्क्रॅपरच्या सेटिंग्जमध्ये पुन्हा टाका.';

  @override
  String extLeftOut(String name) {
    return 'याच्यासोबत चालू शकत नाही: $name';
  }

  @override
  String get extLeftOutWhy =>
      'दोन्हींपैकी एकच सुरू राहू शकतो. हा वापरण्यासाठी दुसरा बंद असावा लागतो';

  @override
  String get extBadgeOffByDefault => 'डीफॉल्टनुसार बंद';

  @override
  String get extBadgeLimited => 'मर्यादित';

  @override
  String get extBadgeNotHere => 'या डिव्हाइससाठी नाही';

  @override
  String get extMarkOffByDefault =>
      'याच्या डेव्हलपरने हा तुम्ही सुरू करेपर्यंत बंद ठेवला आहे';

  @override
  String get extMarkLimited => 'याच्या डेव्हलपरच्या मते याला कमी स्रोत सापडतात';

  @override
  String get extMarkNotHere =>
      'याच्या डेव्हलपरने हा इतर प्रकारच्या डिव्हाइससाठी बनवला आहे, म्हणून येथे सुरू करता येत नाही';

  @override
  String get extDetailFormats => 'फॉरमॅट';

  @override
  String get extTurnAllOn => 'सर्व सुरू करा';

  @override
  String get extTurnAllOff => 'सर्व बंद करा';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString स्क्रॅपर सुरू केले',
      one: '$countString स्क्रॅपर सुरू केला',
      zero: 'सर्व आधीच सुरू होते',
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
      other: '$countString स्क्रॅपर बंद केले',
      one: '$countString स्क्रॅपर बंद केला',
      zero: 'सर्व आधीच बंद होते',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'या रिपॉझिटरीचे स्क्रॅपर त्यांच्या सेटिंग्ज आणि पासवर्डसह या डिव्हाइसवरून हटवले जातील. दुसऱ्या रिपॉझिटरीचा स्क्रॅपरही वापरत असलेल्या सेटिंग्ज राहतील.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'या रिपॉझिटरीचे $countString स्क्रॅपर सुरू आहेत.',
      one: 'या रिपॉझिटरीचा $countString स्क्रॅपर सुरू आहे.',
      zero: 'या रिपॉझिटरीचा एकही स्क्रॅपर सुरू नाही.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Nuvio रिपॉझिटरीच्या मॅनिफेस्टचा पत्ता पेस्ट करा.';

  @override
  String get extAddFieldAddress => 'रिपॉझिटरीचा पत्ता';

  @override
  String get libraryFolderLost =>
      'SkyStream च्या स्वतःच्या फाइल्समध्ये जतन होईल. तुमचे पूर्वीचे डाउनलोड फोल्डर ॲपला आता वापरता येत नाही.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'तुमच्या सेटिंग्ज आणता आल्या नाहीत.',
      'secrets': 'तुमची साइन-इन माहिती आणता आली नाही.',
      'history': 'तुमचा पाहिलेला इतिहास आणता आला नाही.',
      'library': 'तुमचे बुकमार्क्स आणता आले नाहीत.',
      'downloads': 'तुमची डाउनलोड्स आणता आली नाहीत.',
      'extensionData': 'तुमच्या एक्सटेंशन्सनी जतन केलेला डेटा आणता आला नाही.',
      'extensions': 'तुमची एक्सटेंशन्स आणता आली नाहीत.',
      'other': 'तुमच्या ग्रंथालयातील काही डेटा आणता आला नाही.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'पुन्हा प्रयत्न करा किंवा हे वगळा. हा डेटा या डिव्हाइसवर राहील.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'तुमच्या सेटिंग्ज आणताना ते थांबले.',
      'secrets': 'तुमची साइन-इन माहिती आणताना ते थांबले.',
      'history': 'तुमचा पाहिलेला इतिहास आणताना ते थांबले.',
      'library': 'तुमचे बुकमार्क्स आणताना ते थांबले.',
      'downloads': 'तुमची डाउनलोड्स आणताना ते थांबले.',
      'extensionData':
          'तुमच्या एक्सटेंशन्सनी जतन केलेला डेटा आणताना ते थांबले.',
      'extensions': 'तुमची एक्सटेंशन्स आणताना ते थांबले.',
      'other': 'तुमच्या ग्रंथालयातील काही डेटा आणताना ते थांबले.',
    });
    return '$_temp0 पुन्हा प्रयत्न करा किंवा हे वगळा. हा डेटा या डिव्हाइसवर राहील.';
  }

  @override
  String get migrationStoppedAgain =>
      'पुन्हा प्रयत्न करा किंवा बाकीचे वगळा. हा डेटा या डिव्हाइसवर राहील.';

  @override
  String get migrationNoRoom => 'या डिव्हाइसवर जागा शिल्लक नाही.';

  @override
  String get migrationNoRoomHint =>
      'थोडी जागा मोकळी करून पुन्हा प्रयत्न करा. किंवा SkyStream आत्ता उघडा: पुढच्या वेळी सुरू होताना ते पुन्हा प्रयत्न करेल.';

  @override
  String get migrationNoRoomOnly => 'थोडी जागा मोकळी करून पुन्हा प्रयत्न करा.';

  @override
  String get migrationNotRead => 'तुमच्या ग्रंथालयाचे अपडेट पूर्ण झाले नाही.';

  @override
  String get migrationNotReadHint =>
      'पुन्हा प्रयत्न करा. किंवा SkyStream आत्ता उघडा: पुढच्या वेळी सुरू होताना ते पुन्हा प्रयत्न करेल.';

  @override
  String get migrationTryAgain => 'पुन्हा प्रयत्न करा';

  @override
  String get migrationContinue => 'हे वगळा';

  @override
  String get migrationContinueRest => 'बाकीचे वगळा';

  @override
  String get migrationNotNow => 'आत्ता नको';

  @override
  String get importNewsTitle => 'जुन्या आवृत्तीमधील काही डेटा आणता आला नाही';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'सेटिंग्ज',
      'secrets': 'साइन-इन माहिती',
      'history': 'पाहिलेला इतिहास',
      'library': 'बुकमार्क्स',
      'downloads': 'डाउनलोड्स',
      'extensionData': 'एक्सटेंशन्सनी जतन केलेला डेटा',
      'extensions': 'एक्सटेंशन्स',
      'other': 'तुमच्या ग्रंथालयातील काही डेटा',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'जुन्या आवृत्तीचा डेटा अजून या डिव्हाइसवर आहे. आता पुन्हा प्रयत्न करा किंवा नंतर येथे करा: $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count एक्सटेंशन्स पुन्हा संस्थापित करावी लागतील',
      one: '$count एक्सटेंशन पुन्हा संस्थापित करावे लागेल',
    );
    return '$_temp0. येथे जा: $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'तुम्ही पूर्वी ट्रॅकरमध्ये साइन इन केले असल्यास, येथे पुन्हा साइन इन करा: $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'तुमच्या एक्सटेंशन्सकडे मुख्यपृष्ठासाठी पेज नाही. “शोध घ्या” किंवा “शोध” वापरून शीर्षके शोधा.';

  @override
  String get extAddonsTitle => 'तुमची ॲड-ऑन्स';

  @override
  String get extAddonsOrder =>
      'ॲड-ऑन्समध्ये याच क्रमाने शोधले जाते. शीर्षकाचा तपशील तो देणाऱ्या पहिल्या ॲड-ऑनकडून येतो.';

  @override
  String get extAddonsNone =>
      'अद्याप कोणतीही ॲड-ऑन्स नाहीत. पत्ता देऊन एक जोडा किंवा खालील यादीतून निवडा.';

  @override
  String get extAddonLink => 'ॲड-ऑनची लिंक';

  @override
  String get extAddonHelp =>
      'ॲड-ऑनचा पत्ता किंवा त्याची stremio:// लिंक पेस्ट करा. वेबसाइटवर ॲड-ऑन सेट केल्यानंतर, तेथील “Install” बटणामागची लिंक कॉपी करा.';

  @override
  String get extAddonCatalogs => 'कॅटलॉग';

  @override
  String extAddonAnswered(String when) {
    return 'उत्तर मिळाले: $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'उत्तर मिळाले नाही ($when): $reason';
  }

  @override
  String get extAddonNeedsSetup => 'सेट केलेले नाही';

  @override
  String get extAddonOffHelps =>
      'बंद. इतर ॲड-ऑन्सना तपशील आणि शोध देणे सुरू आहे.';

  @override
  String get extAddonSetUp => 'सेट करा';

  @override
  String extAddonSetUpNamed(String name) {
    return '$name सेट करा';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'फोनवर किंवा कॉम्प्युटरवर $host या साइटवर ते सेट करा, नंतर तेथे मिळालेली लिंक जोडा.';
  }

  @override
  String get extAddonConfigure => 'ब्राउझरमध्ये सेट करा';

  @override
  String get extAddonAgain => 'पुन्हा जोडा';

  @override
  String extAddonAgainNamed(String name) {
    return '$name पुन्हा जोडा';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'प्राधान्यक्रम $place, एकूण $count';
  }

  @override
  String get extAddonMoveUp => 'वर हलवा';

  @override
  String get extAddonMoveDown => 'खाली हलवा';

  @override
  String get extAddonCheck => 'हे ॲड-ऑन तपासा';

  @override
  String get extAddonHelps => 'इतर ॲड-ऑन्सना मदत करा';

  @override
  String get extAddonHelpsLine =>
      'इतर ॲड-ऑन्सकडे तपशील आणि शोध नसल्यास ते पुरवते. याशिवाय काही शीर्षके उघडणार नाहीत.';

  @override
  String get extAddonRemoveBody =>
      'या ॲड-ऑनचे कॅटलॉग आणि स्रोत हटवले जातील. त्यातून केलेले तुमचे बुकमार्क्स राहतील आणि ती शीर्षके दुसऱ्या ॲड-ऑनकडे असल्यास उघडतील.';

  @override
  String get extAddonRemoveHelps =>
      'इतर ॲड-ऑन्सना तपशील आणि शोध देणे सुरूच राहील.';

  @override
  String extAddonReplaced(String name) {
    return '$name अपडेट केले. जुन्या सेटअपची जागा नवीन सेटअपने घेतली.';
  }

  @override
  String get extAddonServer => 'सर्व्हर';

  @override
  String get extAddonGives => 'काय मिळते';

  @override
  String get extAddonAbout => 'या ॲड-ऑनबद्दल';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ॲड-ऑन्समध्ये शोधा',
      one: '$count ॲड-ऑनमध्ये शोधा',
      zero: 'ॲड-ऑन शोधा',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return '“$query” या शोधाशी जुळणारे ॲड-ऑन नाही';
  }

  @override
  String get extAboutCinemeta =>
      'चित्रपट आणि मालिकांच्या Stremio च्या स्वतःच्या याद्या, तपशिलासह';

  @override
  String get extAboutOpenSubtitles => 'अनेक भाषांमधील उपशीर्षके';

  @override
  String get extDiscoverTitle => 'आणखी ॲड-ऑन्स';

  @override
  String extDiscoverFailed(String reason) {
    return 'आणखी ॲड-ऑन्स लोड झाली नाहीत: $reason';
  }

  @override
  String get extDiscoverEmpty => 'Stremio ची यादी सध्या रिकामी आहे.';

  @override
  String get extDiscoverOffline =>
      'तुम्ही ऑफलाइन आहात. कनेक्ट झाल्यावर पुन्हा प्रयत्न करा.';

  @override
  String get extDiscoverUnread =>
      'Stremio ची यादी वाचता आली नाही. नंतर पुन्हा प्रयत्न करा.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'ॲड-ऑन $done / $total: तपासत आहे…',
      one: '$total ॲड-ऑन तपासत आहे…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'ऑफलाइन · कनेक्शन लागते';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ॲड-ऑन्स तपासता आली नाहीत',
      one: '$count ॲड-ऑन तपासता आले नाही',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'ॲड-ऑन्स आपोआप अपडेट होतात';

  @override
  String get extUpdateWebView => 'WebView अपडेट करा';

  @override
  String get libraryAllDownloads => 'सर्व डाउनलोड्स';

  @override
  String extHomeShows(String name) {
    return 'मुख्यपृष्ठावर आता $name दिसत आहे';
  }

  @override
  String get extAddonOnExplore => 'याचे कॅटलॉग “शोध घ्या” मध्ये आहेत';

  @override
  String get extensionPageAsks => 'एक वेब पेज';

  @override
  String get extListInstalled => 'संस्थापित केलेले सर्व';

  @override
  String get extReposInUse => 'वापरात';

  @override
  String get extReposMore => 'इतर रिपॉझिटरीज';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString रिपॉझिटरीजमध्ये शोधा',
      one: '$countString रिपॉझिटरीमध्ये शोधा',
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

    return '$totalString पैकी $countString संस्थापित';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$totalString पैकी $countString सुरू';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service सेवेला तुमची की मान्य नाही. ती येथे पुन्हा टाका: $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service सेवेला तुमचे नाव किंवा पासवर्ड मान्य नाही. ते येथे पुन्हा टाका: $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'फॉलो केलेल्या याद्या';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'आता गुणवत्ता $quality आहे. $better चालवण्यासाठी कनेक्शन खूप संथ आहे.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'आता $source या स्रोतावरून सुरू आहे. $before हा स्रोत खूप हळू लोड होत होता.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'हा स्रोत खूप हळू लोड होत आहे. इतर पर्याय: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return '$name या डिव्हाइसवर सुरू करा';
  }

  @override
  String playOnSent(String name) {
    return '$name या डिव्हाइसवर पाठवले';
  }

  @override
  String playOnNotReached(String name) {
    return '$name हे डिव्हाइस प्रतिसाद देत नाही. तेथे SkyStream उघडा. दोन्ही डिव्हाइस एकाच वाय-फायवर असणे आवश्यक आहे.';
  }

  @override
  String playOnRefused(String name) {
    return '$name या डिव्हाइसवर हे शीर्षक उघडता आले नाही.';
  }

  @override
  String get phoneRemote => 'फोन रिमोट';

  @override
  String get phoneRemoteLineHere => 'येथील SkyStream फोनने नियंत्रित करा';

  @override
  String get phoneRemoteLinePhone =>
      'तुमच्या टीव्हीवरील किंवा कॉम्प्युटरवरील SkyStream नियंत्रित करा';

  @override
  String get remoteAllow => 'फोनला SkyStream नियंत्रित करू द्या';

  @override
  String get remoteAllowLine => 'घरच्या नेटवर्कवरून चालते, इंटरनेट लागत नाही';

  @override
  String get remoteStepNetwork => 'फोन घरच्या त्याच नेटवर्कला कनेक्ट करा.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'फोनवर SkyStream उघडा, नंतर येथे जा: $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'तेथे $name निवडा आणि हा कोड टाका:';
  }

  @override
  String get remoteScan => 'किंवा फोनच्या कॅमेऱ्याने हे स्कॅन करा.';

  @override
  String get remoteQrCode => 'फोन कनेक्ट करण्याचा QR कोड';

  @override
  String remoteAddressHere(String address) {
    return 'फोनला हे डिव्हाइस सापडत नाही? तेथे हा पत्ता टाका: $address';
  }

  @override
  String get remoteCodeSpent => 'खूप वेळा चुकीचा कोड टाकला गेला.';

  @override
  String get remotePhones => 'फोन';

  @override
  String get remotePhoneUnnamed => 'एक फोन';

  @override
  String get remoteForgetPhone =>
      'तुम्ही पुन्हा कनेक्ट करेपर्यंत हा फोन येथील SkyStream नियंत्रित करू शकणार नाही.';

  @override
  String get remoteForgetDevice =>
      'तुम्ही पुन्हा कनेक्ट करेपर्यंत हा फोन ते डिव्हाइस नियंत्रित करू शकणार नाही.';

  @override
  String get remoteNotSeen =>
      'फोनला हे डिव्हाइस आपोआप सापडत नाही. फोनवर याचा पत्ता टाका.';

  @override
  String get remoteNotAllowed =>
      'तुमच्या नेटवर्कवरील डिव्हाइस शोधण्याची परवानगी SkyStream ला नाही. या डिव्हाइसच्या सेटिंग्जमध्ये “स्थानिक नेटवर्क” येथे परवानगी द्या.';

  @override
  String get remoteNotOpened => 'रिमोट सुरू करता आला नाही.';

  @override
  String get remoteNoNetwork => 'हे डिव्हाइस घरच्या नेटवर्कवर नाही.';

  @override
  String get remoteWindows =>
      'कोणताही फोन कनेक्ट होत नाही? Windows मध्ये हे नेटवर्क “खाजगी” (Private) करा. तरीही न झाल्यास, ॲडमिनिस्ट्रेटरने फायरवॉलमध्ये SkyStream ला परवानगी देणे आवश्यक आहे.';

  @override
  String get remoteYourDevices => 'तुमची डिव्हाइस';

  @override
  String get remoteNearby => 'या नेटवर्कवर';

  @override
  String get remoteLooking => 'टीव्ही आणि कॉम्प्युटर शोधत आहे…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'टीव्हीवर किंवा कॉम्प्युटरवर SkyStream उघडा, नंतर येथे जा: $settings › $page. तेथे हे सुरू करा. दोन्ही डिव्हाइस एकाच वाय-फायवर असणे आवश्यक आहे. डिव्हाइसना एकमेकांपासून वेगळे ठेवणाऱ्या नेटवर्कवर, जसे की हॉटेलमध्ये, हे चालत नाही.';
  }

  @override
  String get remoteTypeAddress => 'पत्ता टाका';

  @override
  String get remoteTypeAddressLine =>
      'तो टीव्हीवर किंवा कॉम्प्युटरवर कोडच्या खाली दिसतो';

  @override
  String get remoteAddress => 'पत्ता';

  @override
  String get remoteAddressWrong => 'हा घरच्या नेटवर्कवरचा पत्ता नाही';

  @override
  String get remoteNobodyThere => 'या पत्त्यावर SkyStream प्रतिसाद देत नाही';

  @override
  String remoteCodeHelp(String name) {
    return '$name या डिव्हाइसवर दिसणारे सहा अंक टाका.';
  }

  @override
  String get remoteConnect => 'कनेक्ट करा';

  @override
  String remoteInvite(String name) {
    return 'हा फोन $name या डिव्हाइसशी कनेक्ट करायचा?';
  }

  @override
  String get remoteInviteBody =>
      'त्यानंतर हा फोन तेथील SkyStream नियंत्रित करू शकेल.';

  @override
  String remoteInviteKnown(String name) {
    return '$name हे डिव्हाइस आधीच कनेक्ट केलेले आहे. त्याच्या स्क्रीनवरचा कोड तुम्ही आत्ताच स्कॅन केला असेल तरच पुन्हा कनेक्ट करा.';
  }

  @override
  String get remoteWrongCode => 'कोड चुकीचा आहे. स्क्रीन पाहून तो पुन्हा टाका.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '$name या डिव्हाइसवर सध्या कोड दिसत नाही. तेथे हे पेज उघडा: $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return '$name हे डिव्हाइस दुसऱ्या फोनसोबत व्यस्त आहे. थोड्या वेळाने पुन्हा प्रयत्न करा.';
  }

  @override
  String remoteForgotten(String name) {
    return '$name हे डिव्हाइस आता या फोनला ओळखत नाही. पुन्हा कनेक्ट करा.';
  }

  @override
  String remoteVersions(String name) {
    return 'या फोनवर आणि $name या डिव्हाइसवर SkyStream अपडेट करा.';
  }

  @override
  String remoteConnecting(String name) {
    return '$name या डिव्हाइसशी कनेक्ट होत आहे…';
  }

  @override
  String remotePlayingOn(String name) {
    return '$name या डिव्हाइसवर सुरू आहे';
  }

  @override
  String remoteTitleLooking(String title) {
    return '“$title” शोधत आहे…';
  }

  @override
  String remoteTitleMissing(String title) {
    return '“$title” तुमच्या कोणत्याही एक्सटेंशनमध्ये नाही.';
  }

  @override
  String get remoteButtons => 'बटणे';

  @override
  String get remoteKeyboard => 'कीबोर्ड';

  @override
  String remoteTypeOn(String name) {
    return '$name या डिव्हाइसवर टाइप करा';
  }

  @override
  String get remoteTypeHidden =>
      'तेथे आधीपासून असलेला मजकूर येथे दाखवला जात नाही.';

  @override
  String get remoteUp => 'वर';

  @override
  String get remoteDown => 'खाली';

  @override
  String get profiles => 'प्रोफाइल';

  @override
  String get profilesLine => 'प्रत्येकासाठी स्वतःचा इतिहास आणि बुकमार्क्स';

  @override
  String get profilesNote =>
      'प्रत्येक प्रोफाइलचा इतिहास, बुकमार्क्स आणि ट्रॅकर खाती वेगळी असतात.';

  @override
  String get profilesSwitch =>
      'प्रोफाइल बदलण्यासाठी मुख्यपृष्ठावर सर्वात वर असलेले चित्र दाबा.';

  @override
  String get profileSwitch => 'प्रोफाइल बदला';

  @override
  String get profileWho => 'कोण पाहत आहे?';

  @override
  String get profileAdd => 'प्रोफाइल जोडा';

  @override
  String get profilesEdit => 'प्रोफाइल संपादित करा';

  @override
  String get profileEdit => 'प्रोफाइल संपादित करा';

  @override
  String get profileFirst => 'प्रोफाइल 1';

  @override
  String profileLocked(String name) {
    return '$name, PIN विचारला जातो';
  }

  @override
  String get profileName => 'नाव';

  @override
  String get profileNameNeeded => 'नाव टाका';

  @override
  String profileNameLong(int count) {
    return 'जास्तीत जास्त $count अक्षरे';
  }

  @override
  String profilesFull(int count) {
    return 'या डिव्हाइसवर जास्तीत जास्त $count प्रोफाइल ठेवता येतात';
  }

  @override
  String get profilePin => 'PIN';

  @override
  String get profilePinAsked => 'हे प्रोफाइल उघडताना विचारला जातो';

  @override
  String get profilePinChange => 'PIN बदला';

  @override
  String profilePinOf(String name) {
    return '$name या प्रोफाइलचा PIN';
  }

  @override
  String get profilePinChoose => 'PIN निवडा';

  @override
  String get profilePinAgain => 'पुन्हा एकदा टाका';

  @override
  String get profilePinDiffers => 'दोन्ही PIN सारखे नाहीत. पुन्हा निवडा.';

  @override
  String get profilePinNote => 'चार अंक';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'PIN चुकीचा आहे. आणखी $count प्रयत्न करता येतील',
      one: 'PIN चुकीचा आहे. आणखी $count प्रयत्न करता येईल',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'खूप वेळा चुकीचा PIN टाकला. $time नंतर पुन्हा प्रयत्न करा';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$all पैकी $count अंक';
  }

  @override
  String get profilePinDelete => 'शेवटचा अंक हटवा';

  @override
  String get profilePinForgot => 'PIN विसरलात?';

  @override
  String profileForgetTitle(String name) {
    return '“$name” हे प्रोफाइल या डिव्हाइसवरून हटवायचे?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'या डिव्हाइसवरील “$name” हे प्रोफाइल रिकामे करायचे?';
  }

  @override
  String get profileForgetBody =>
      'विसरलेला PIN दाखवता किंवा वगळता येत नाही. असे केल्यास या प्रोफाइलचा इतिहास, बुकमार्क्स, “पाहिले” खुणा आणि ट्रॅकर खात्यांची साइन-इन माहिती या डिव्हाइसवरून हटवली जाईल.';

  @override
  String get profileForget => 'हटवा';

  @override
  String get profileEmpty => 'रिकामे करा';

  @override
  String get profileDelete => 'प्रोफाइल हटवा';

  @override
  String profileDeleteTitle(String name) {
    return '“$name” हे प्रोफाइल हटवायचे?';
  }

  @override
  String get profilesResetOthers =>
      'या डिव्हाइसवरील इतर प्रोफाइल, त्यांतील सर्व गोष्टींसह, हटवली जातील.';

  @override
  String get profileDeleteBody =>
      'असे केल्यास या प्रोफाइलचा इतिहास, बुकमार्क्स, “पाहिले” खुणा आणि ट्रॅकर खात्यांची साइन-इन माहिती हटवली जाईल. तुमची इतर डिव्हाइस सिंक केलेली असल्यास त्यांवरूनही हे सर्व हटवले जाईल.';

  @override
  String get profileKeptApart => 'वेगळे ठेवले जाते';

  @override
  String get profileOwnHistory => 'इतिहास, बुकमार्क्स, “पाहिले” खुणा';

  @override
  String get profileOwnHistoryNote => 'प्रत्येक प्रोफाइलचे स्वतःचे';

  @override
  String get profileOwnTrackers => 'ट्रॅकर खाती';

  @override
  String get profileShared =>
      'एक्सटेंशन्स, डाउनलोड्स आणि ॲपच्या सेटिंग्ज या डिव्हाइसवरील सर्वांसाठी एकच असतात.';

  @override
  String get profilePinIsALock =>
      'PIN मुळे इतरांना प्रोफाइल उघडता येत नाही, पण डेटा एन्क्रिप्ट होत नाही.';

  @override
  String get profileFaceSmile => 'हसरा चेहरा';

  @override
  String get profileFaceLaugh => 'खळखळून हसणे';

  @override
  String get profileFaceShades => 'सनग्लासेस';

  @override
  String get profileFaceSurprise => 'आश्चर्यचकित';

  @override
  String get profileFaceSquint => 'डोळे मिटून हसणे';

  @override
  String get profileFaceWink => 'डोळा मारणे';

  @override
  String get profileFaceSleep => 'झोपलेला चेहरा';

  @override
  String get profileFaceTongue => 'जीभ बाहेर काढणे';

  @override
  String get backupAndSync => 'बॅकअप आणि सिंक';

  @override
  String get backupAndSyncLine =>
      'तुमचा डेटा फाइलमध्ये जतन करा किंवा फाइलमधून परत आणा';

  @override
  String get backupAndSyncLineBoth =>
      'तुमचा डेटा सर्व डिव्हाइसवर किंवा एका फाइलमध्ये';

  @override
  String get backup => 'बॅकअप';

  @override
  String get backupSave => 'बॅकअप घ्या';

  @override
  String get backupSaveLine =>
      'इतिहास, बुकमार्क्स, एक्सटेंशन्स आणि सेटिंग्ज एकाच फाइलमध्ये';

  @override
  String get backupRestoreFrom => 'फाइलमधून रिस्टोअर करा';

  @override
  String get backupRestoreFromLine => 'त्यात काय आहे ते आधी पाहता येते';

  @override
  String get backupUndo => 'शेवटचे रिस्टोअर पूर्ववत करा';

  @override
  String get backupUndoLine => 'SkyStream बंद करेपर्यंत शक्य';

  @override
  String get backupProtect => 'पासवर्डने संरक्षित करा';

  @override
  String get backupOpenNote =>
      'ही फाइल ज्यांच्याकडे असेल ते ती वाचू शकतात. म्हणून तुमची साइन-इन माहिती, API की, ॲड-ऑन्सचे पत्ते आणि एक्सटेंशन्सनी जतन केलेला डेटा त्यात ठेवला जात नाही.';

  @override
  String get backupSealedNote =>
      'तुमच्या साइन-इन माहितीसह सर्व काही फाइलमध्ये जाते. पासवर्डशिवाय ती कोणीही उघडू शकत नाही. पासवर्ड रिसेट करण्याचा कोणताही मार्ग नाही.';

  @override
  String get backupPasswordAgain => 'पासवर्ड, पुन्हा एकदा';

  @override
  String backupPasswordShort(int count) {
    return 'किमान $count अक्षरे';
  }

  @override
  String get backupPasswordDiffers => 'दोन्ही पासवर्ड सारखे नाहीत';

  @override
  String get backupNobody => 'एखाद्या प्रोफाइलवर टिक करा';

  @override
  String get backupSaveShort =>
      'एक साइन-इन किंवा API की वाचता आली नाही, म्हणून ती फाइलमध्ये नाही.';

  @override
  String get backupSaved => 'बॅकअप घेतला';

  @override
  String get backupSaveFailed => 'बॅकअप घेता आला नाही';

  @override
  String backupNoneFound(String folder) {
    return '$folder या फोल्डरमध्ये SkyStream ला दिसणारा एकही बॅकअप नाही';
  }

  @override
  String get backupOtherFile => 'दुसरी फाइल निवडा';

  @override
  String get backupNoWindow => 'या डिव्हाइसवर फाइल निवडण्यासाठी विंडो नाही.';

  @override
  String get backupNotOne => 'ही फाइल SkyStream चा बॅकअप नाही.';

  @override
  String get backupNewer =>
      'हा बॅकअप अधिक नवीन SkyStream मधून घेतलेला आहे. आधी ॲप अपडेट करा.';

  @override
  String get backupDamaged => 'हा बॅकअप खराब झाला आहे किंवा अपूर्ण आहे.';

  @override
  String get backupTooLarge => 'बॅकअपसाठी हे खूप मोठे आहे.';

  @override
  String get backupOpenHelp =>
      'हा बॅकअप संरक्षित आहे. तो घेताना दिलेला पासवर्ड टाका.';

  @override
  String get backupOpen => 'बॅकअप उघडा';

  @override
  String get backupWrongPassword => 'हा या बॅकअपचा पासवर्ड नाही';

  @override
  String get backupRestore => 'रिस्टोअर करा';

  @override
  String backupFrom(String system, String date) {
    return 'SkyStream बॅकअप: $system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'SkyStream बॅकअप: $date';
  }

  @override
  String get backupTrust =>
      'फक्त तुम्ही घेतलेला किंवा तुमचा विश्वास असलेला बॅकअप रिस्टोअर करा.';

  @override
  String get backupHistory => 'इतिहास आणि “पाहिले” खुणा';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count शीर्षके',
      one: '$count शीर्षक',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count भाग',
      one: '$count भाग',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count रिपॉझिटरीज',
      one: '$count रिपॉझिटरी',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'प्लेअर, उपशीर्षके, नेटवर्क आणि बरेच काही';

  @override
  String get backupAccountsHold => 'साइन-इन माहिती, पासवर्ड आणि API की';

  @override
  String get backupAccountsNone => 'फक्त पासवर्ड असलेल्या बॅकअपमध्ये';

  @override
  String get backupNone => 'या बॅकअपमध्ये नाही';

  @override
  String get backupHere => 'या डिव्हाइसवर सध्या जे आहे ते';

  @override
  String get backupKeep => 'ठेवा आणि जोडा';

  @override
  String get backupKeepNote =>
      'येथील सर्व काही तसेच राहील. एखादी गोष्ट दोन्हीकडे असल्यास नवीन असलेली ठेवली जाईल.';

  @override
  String get backupReplace => 'बदला';

  @override
  String get backupNotWhole =>
      'या फाइलमधील काही डेटा गहाळ आहे किंवा वाचता येत नाही. म्हणून ती फक्त येथील डेटामध्ये जोडता येईल, काहीही बदलले जाणार नाही.';

  @override
  String get backupReplaceNote =>
      'तुम्ही ज्यावर टिक कराल ते अगदी बॅकअपमध्ये आहे तसे होईल. बॅकअपमध्ये जे नाही ते या डिव्हाइसवरून हटवले जाईल.';

  @override
  String get backupReplaceTitle => 'येथे जे आहे ते बदलायचे?';

  @override
  String get backupCanUndo =>
      'SkyStream बंद करेपर्यंत तुम्ही हे पूर्ववत करू शकता.';

  @override
  String get backupRestored => 'बॅकअप रिस्टोअर केला';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count नोंदी जोडल्या',
      one: '$count नोंद जोडली',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count बदलल्या',
      one: '$count बदलली',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count हटवल्या',
      one: '$count हटवली',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'सर्व काही येथे आधीपासूनच होते.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count नोंदी वाचता आल्या नाहीत.',
      one: '$count नोंद वाचता आली नाही.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'या रिपॉझिटरीज आणि ॲड-ऑन्स स्वतः पुन्हा जोडा, त्यांचे पत्ते फाइलमध्ये नाहीत: $names';
  }

  @override
  String get backupStartsAnew =>
      'साइन-इन माहिती लागू होण्यासाठी SkyStream आता आपोआप पुन्हा सुरू होईल.';

  @override
  String get backupRestoreFailed =>
      'सर्व काही परत आले नाही. पुन्हा प्रयत्न करा किंवा “बॅकअप आणि सिंक” मध्ये ते पूर्ववत करा.';

  @override
  String get backupUndoTitle => 'शेवटचे रिस्टोअर पूर्ववत करायचे?';

  @override
  String get backupUndoBody =>
      'बॅकअपने जे आणले किंवा बदलले ते पूर्वीसारखे होईल. त्यानंतर तुम्ही जे बदलले ते तसेच राहील. संस्थापित केलेली एक्सटेंशन्सही राहतील.';

  @override
  String get backupUndoKeepsAccounts =>
      'तुमची साइन-इन माहिती आता आहे तशीच राहील, कारण रिस्टोअर करण्यापूर्वी ती पूर्णपणे वाचता आली नव्हती.';

  @override
  String get backupUndone => 'रिस्टोअर पूर्ववत केले';

  @override
  String get collections => 'संग्रह';

  @override
  String get collectionsAllBookmarks => 'सर्व बुकमार्क्स';

  @override
  String get collectionNew => 'नवीन संग्रह';

  @override
  String get collectionAdd => 'संग्रहात जोडा';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count शीर्षके',
      one: '$count शीर्षक',
      zero: 'अजून शीर्षके नाहीत',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'नाव';

  @override
  String collectionNameFault(int count) {
    return 'जास्तीत जास्त $count अक्षरांचे नाव द्या.';
  }

  @override
  String get collectionRename => 'नाव बदला';

  @override
  String get collectionChangeOrder => 'क्रम बदला';

  @override
  String get collectionOrderByRemote =>
      'शीर्षक उचलण्यासाठी OK दाबा, बाणांनी ते हलवा, नंतर पुन्हा OK दाबा.';

  @override
  String get fieldPressOk => 'टाइप करण्यासाठी OK दाबा';

  @override
  String get collectionOrderByHand =>
      'शीर्षके ओढून तुम्हाला हव्या त्या क्रमाने लावा.';

  @override
  String collectionPlace(int number, int count) {
    return '$count पैकी $number';
  }

  @override
  String collectionDeleteAsk(String name) {
    return '“$name” हा संग्रह हटवायचा?';
  }

  @override
  String get collectionDeleteKeeps =>
      'त्यातील शीर्षके तुमच्या बुकमार्क्समध्ये राहतील.';

  @override
  String get collectionTakeOut => 'या संग्रहातून हटवा';

  @override
  String collectionAdded(String name) {
    return '“$name” या संग्रहात जोडले';
  }

  @override
  String collectionTakenOut(String name) {
    return '“$name” या संग्रहातून हटवले';
  }

  @override
  String get collectionEmpty =>
      'शीर्षक जोडण्यासाठी त्याच्या मेनूमध्ये “संग्रहात जोडा” निवडा.';

  @override
  String get sync => 'सिंक';

  @override
  String get syncLine =>
      'इतिहास, बुकमार्क्स, “पाहिले” खुणा, एक्सटेंशन्स आणि सेटिंग्ज. या डिव्हाइसवरून पाठवण्यापूर्वी सर्व काही एन्क्रिप्ट केले जाते.';

  @override
  String get syncLater =>
      'सर्व्हरशी सध्या संपर्क होत नाही. ॲप आपोआप पुन्हा प्रयत्न करेल.';

  @override
  String get syncWaiting =>
      'कनेक्ट झाले. तुमच्या दुसऱ्या डिव्हाइसवरही SkyStream उघडा, म्हणजे तेथील डेटा येथे येऊ शकेल.';

  @override
  String get syncGone =>
      'सिंक बंद झाले आहे: ते दुसऱ्या डिव्हाइसवरून बंद केले गेले किंवा हे डिव्हाइस बराच काळ वापरले गेले नाही. या डिव्हाइसवर जे आहे ते तसेच राहील. पुढे सुरू ठेवण्यासाठी सिंक पुन्हा सुरू करा किंवा कोड टाका.';

  @override
  String get syncTooOld =>
      'दुसऱ्या एका डिव्हाइसवर अधिक नवीन SkyStream आहे. सिंक सुरू ठेवण्यासाठी या डिव्हाइसवरही ॲप अपडेट करा.';

  @override
  String get syncStuck =>
      'सिंक पुढे सुरू राहू शकत नाही: या डिव्हाइसचे पासवर्ड स्टोरेज लॉक आहे किंवा डिव्हाइसवर जागा शिल्लक नाही. ॲप आपोआप पुन्हा प्रयत्न करेल.';

  @override
  String get syncHeld =>
      'सिंक सध्या थांबले आहे, कारण याआधी SkyStream नीट सुरू झाले नव्हते. ॲप बंद करून पुन्हा उघडा, नंतर आणखी एकदा प्रयत्न करा.';

  @override
  String get syncNotKept =>
      'या डिव्हाइसवर सिंकची एन्क्रिप्शन की जतन करता आली नाही. डिव्हाइसचे पासवर्ड स्टोरेज लॉक असू शकते: ते अनलॉक करा किंवा डिव्हाइस रीस्टार्ट करा, नंतर पुन्हा प्रयत्न करा.';

  @override
  String get syncKeyUnprotected =>
      'या डिव्हाइसचे सुरक्षित स्टोरेज SkyStream ची सिंकची एन्क्रिप्शन की स्वीकारत नाही, म्हणून ती ॲपच्या स्वतःच्या सेटिंग्ज फाइलमध्ये ठेवली जाते. जो कोणी ती फाइल वाचेल, जसे Mac वर इतर प्रोग्राम वाचू शकतात, तो तुमची डिव्हाइस जे शेअर करतात ते पाहू आणि बदलू शकतो.';

  @override
  String get syncYourDevices => 'तुमची डिव्हाइस';

  @override
  String syncSynced(String when) {
    return 'सिंक: $when';
  }

  @override
  String get syncThisDevice => 'हे डिव्हाइस';

  @override
  String get syncPhone => 'फोन';

  @override
  String get syncTablet => 'टॅबलेट';

  @override
  String get syncTv => 'टीव्ही';

  @override
  String get syncComputer => 'कॉम्प्युटर';

  @override
  String get syncAdd => 'डिव्हाइस जोडा';

  @override
  String get syncAddLine => 'स्कॅन किंवा टाइप करण्यासाठी कोड दाखवते';

  @override
  String get syncPicture => 'QR कोड, शेजारी तोच कोड अक्षरांत दिला आहे';

  @override
  String get syncScan => 'दुसऱ्या डिव्हाइसने हे स्कॅन करा';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'किंवा त्या डिव्हाइसवर $settings › $page › $enter उघडा आणि हा कोड टाका:';
  }

  @override
  String get syncOnce => 'एकदाच चालेल, पुढील 10 मिनिटांसाठी';

  @override
  String get syncRanOut => 'या कोडची मुदत संपली आहे.';

  @override
  String syncCame(String name) {
    return '$name हे डिव्हाइस कनेक्ट झाले';
  }

  @override
  String get syncEnter => 'कोड टाका';

  @override
  String get syncEnterLine => 'तुमचा डेटा असलेल्या डिव्हाइसवरून';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'तुमचा डेटा असलेल्या डिव्हाइसवर येथे जा: $settings › $page › $add. त्या डिव्हाइसवर दिसणारा कोड येथे टाका.';
  }

  @override
  String get syncConnecting => 'कनेक्ट होत आहे… याला काही सेकंद लागू शकतात.';

  @override
  String get syncCodeShort => 'कोडमध्ये अक्षरे आणि अंक मिळून एकूण 12 असतात';

  @override
  String get syncCodeWrong =>
      'हा कोड चुकीचा आहे किंवा आता चालत नाही. प्रत्येक कोड एकदाच चालतो, तोही 10 मिनिटांसाठी: दुसऱ्या डिव्हाइसवर नवीन कोड मिळवा.';

  @override
  String get syncTooMany =>
      'तुमच्या नेटवर्कवरून खूप वेळा प्रयत्न झाले. एक तास थांबा, नंतर पुन्हा प्रयत्न करा.';

  @override
  String get syncTooManyToday =>
      'तुमच्या नेटवर्कवरून आज खूप वेळा प्रयत्न झाले. उद्या पुन्हा प्रयत्न करा.';

  @override
  String get syncFull =>
      'सर्व्हरवर सध्या नवीन डिव्हाइससाठी जागा नाही. आणखी एखाद्या दिवशी पुन्हा प्रयत्न करा.';

  @override
  String get syncUnreachable =>
      'सर्व्हरशी संपर्क होत नाही. तुमचे कनेक्शन तपासा किंवा नंतर पुन्हा प्रयत्न करा. काहीही बदललेले नाही.';

  @override
  String get syncAskTitle =>
      'या कोडशी जोडलेल्या डिव्हाइससोबत डेटा शेअर करायचा?';

  @override
  String get syncAskShared =>
      'आतापासून हे डिव्हाइस आणि या कोडशी जोडलेली डिव्हाइस एकमेकांसोबत इतिहास, बुकमार्क्स, “पाहिले” खुणा, प्रोफाइल, एक्सटेंशन्स आणि सेटिंग्ज शेअर करतील.';

  @override
  String get syncAskHistories =>
      'या डिव्हाइसवरील इतिहास आणि त्या डिव्हाइसवरील इतिहास एकत्र होतील. नंतर ते पुन्हा वेगळे करता येणार नाहीत.';

  @override
  String syncAskProfile(String name) {
    return '“$name” हे प्रोफाइल आणि त्या डिव्हाइसवरील पहिले प्रोफाइल मिळून एकच प्रोफाइल होईल. दोन्हींचा इतिहास एकत्र होईल. नंतर तो पुन्हा वेगळा करता येणार नाही.';
  }

  @override
  String get syncAskStays =>
      'साइन-इन माहिती, API की, पासवर्ड आणि डाउनलोड्स फक्त याच डिव्हाइसवर राहतील.';

  @override
  String get syncAskOwn =>
      'हा कोड तुमच्या स्वतःच्या डिव्हाइसवर दिसत असेल आणि ते डिव्हाइस तुमच्यासमोर असेल तरच पुढे जा. हा कोड तुम्हाला दुसऱ्या कोणी पाठवला असेल, तर तुम्ही काय पाहता ते त्यांना दिसेल आणि ते त्यात बदल करू शकतील. त्यांची एक्सटेंशन्सही या डिव्हाइसवर येतील.';

  @override
  String get syncConnect => 'कनेक्ट करा';

  @override
  String get syncJoined =>
      'कनेक्ट झाले. तुमच्या इतर डिव्हाइसवर जे आहे ते बॅकग्राउंडमध्ये येथे येईल.';

  @override
  String get syncAlready => 'हे डिव्हाइस आधीच सिंक होत आहे';

  @override
  String syncAlreadyLine(String sync) {
    return 'हे डिव्हाइस इतर डिव्हाइसशी कनेक्ट करण्यासाठी आधी येथे “$sync” बंद करा.';
  }

  @override
  String get syncOffTitle => 'सिंक बंद करायचे?';

  @override
  String get syncOffLine =>
      'या डिव्हाइसवर जे आहे ते येथेच राहील आणि इतर डिव्हाइस त्याच्याशिवाय सिंक सुरू ठेवतील. किंवा सर्व डिव्हाइसवर सिंक बंद करा: मग सर्व्हरवर जे ठेवलेले आहे ते हटवले जाईल.';

  @override
  String get syncOffHere => 'फक्त येथे';

  @override
  String get syncOffAll => 'सर्व डिव्हाइसवर';

  @override
  String get syncAddons => 'स्वतः जोडावे लागेल';

  @override
  String syncAddonsBody(String page, String names) {
    return 'यांच्या पत्त्यांमध्ये तुमची वैयक्तिक API की असू शकते, म्हणून यांना सिंक केले जात नाही. “$page” या पेजवर यांना जोडा: $names';
  }

  @override
  String get backupOthersToo =>
      'या डिव्हाइसशी सिंक होणाऱ्या तुमच्या इतर डिव्हाइसवरही हाच बदल होईल.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'तुमचा डेटा दुसऱ्या डिव्हाइसवर नेण्यासाठी “$sync” अधिक सोपे आहे: त्यासाठी फाइल लागत नाही.';
  }

  @override
  String get settingsResetEndsSync =>
      'या डिव्हाइसवरील सिंक बंद होईल. तुमच्या इतर डिव्हाइसवर जे आहे ते तसेच राहील.';

  @override
  String get backupUndoConfirm => 'रिस्टोअर पूर्ववत करा';

  @override
  String get discordStatus => 'Discord स्टेटस';

  @override
  String get discordStatusLine =>
      'तुम्ही काय पाहत आहात ते Discord वर मित्रांना दाखवते';

  @override
  String get forYou => 'तुमच्यासाठी';

  @override
  String get forYouLine =>
      'मुख्यपृष्ठावरील ओळ, तुम्ही जे पाहता आणि बुकमार्क करता त्यावरून निवडलेली';

  @override
  String get notInterested => 'स्वारस्य नाही';

  @override
  String accountPageHelpOpen(String service) {
    return '$service सेवेचे पेज उघडा आणि तेथे SkyStream ला परवानगी द्या.';
  }

  @override
  String get accountPageHelpTv =>
      'QR कोड तुमच्या फोनने स्कॅन करा, किंवा कोणत्याही डिव्हाइसवर हा पत्ता उघडा. नंतर तेथे SkyStream ला परवानगी द्या.';

  @override
  String accountPageNoBrowser(String address) {
    return 'ब्राउझर उघडला नाही. कोणत्याही डिव्हाइसवर $address हा पत्ता उघडा.';
  }

  @override
  String get accountTmdbKeeps =>
      'तुमची वॉचलिस्ट आणि रेटिंग TMDB वर कायम राहतील.';

  @override
  String get tmdbWatchlist => 'TMDB वॉचलिस्ट';

  @override
  String get tmdbWatchlistAdd => 'TMDB वॉचलिस्टमध्ये जोडा';

  @override
  String get tmdbWatchlistRemove => 'TMDB वॉचलिस्टमधून हटवा';

  @override
  String get tmdbWatchlistEmpty =>
      'शीर्षक जोडण्यासाठी त्याच्या मेनूमध्ये “TMDB वॉचलिस्टमध्ये जोडा” निवडा.';

  @override
  String get tmdbRate => 'TMDB वर रेटिंग द्या';

  @override
  String get tmdbRatingRemove => 'रेटिंग हटवा';

  @override
  String get tmdbRatingRemoved => 'रेटिंग हटवले';

  @override
  String tmdbStars(int count) {
    return '10 पैकी $count स्टार';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'आता सर्व काही येथे आहे';

  @override
  String get importNewsNotThisTime => 'या वेळीही जमले नाही';

  @override
  String get importNewsStartsAnew =>
      'जे आले ते दाखवण्यासाठी SkyStream आता आपोआप पुन्हा सुरू होईल.';

  @override
  String get titleOfflineSaved => 'ऑफलाइन · तुमचे डाउनलोड्स दिसत आहेत';

  @override
  String get server => 'सर्व्हर';

  @override
  String get serverLineOurs =>
      'सिंक आणि वॉच पार्टी SkyStream च्या सर्व्हरद्वारे चालतात';

  @override
  String serverLineOwn(String server) {
    return 'सिंक आणि वॉच पार्टी $server द्वारे चालतात';
  }

  @override
  String get serverLineNone => 'सिंक आणि वॉच पार्टीसाठी: तुमचा स्वतःचा सर्व्हर';

  @override
  String get serverHelp =>
      'SkyStream सर्व काही या डिव्हाइसबाहेर पाठवण्याआधी एन्क्रिप्ट करते. तुम्हाला SkyStream चा सर्व्हर वापरायचा नसेल तर तुम्ही स्वतःचा सर्व्हर मोफत ऑनलाइन करू शकता.';

  @override
  String get serverGuide => 'सर्व्हर कसा सेट करायचा';

  @override
  String get serverUse => 'हा सर्व्हर वापरा';

  @override
  String get serverUseOurs => 'SkyStream चा सर्व्हर वापरा';

  @override
  String get serverWantsHttps =>
      'तुमच्या घरच्या नेटवर्कबाहेर पत्ता https:// ने सुरू झाला पाहिजे.';

  @override
  String get serverNotReached =>
      'सर्व्हर प्रतिसाद देत नाही. पत्ता आणि तुमचे कनेक्शन तपासा.';

  @override
  String get serverOther =>
      'या पत्त्यावर काहीतरी आहे, पण तो SkyStream साठीचा सर्व्हर नाही.';

  @override
  String get serverUnready =>
      'हा सर्व्हर पूर्णपणे सेट केलेला नाही किंवा खूप जुना आहे. तुमच्या कॉम्प्युटरवर त्याचा सेटअप पुन्हा चालवा.';

  @override
  String get serverMoveTitle => 'या डिव्हाइसचे सध्याचे सिंक सोडायचे?';

  @override
  String get serverMoveBody =>
      'हे डिव्हाइस दुसऱ्या सर्व्हरवर नवीन सिंक सुरू करेल. या डिव्हाइसवर जे आहे ते राहील. तुमची इतर डिव्हाइस त्याच्याशिवाय एकत्र सुरू राहतील. नंतर त्यांना नवीन सिंकमध्ये जोडा.';

  @override
  String syncAskServer(String server) {
    return 'इतर डिव्हाइसचे सिंक SkyStream च्या नाही, तर $server या सर्व्हरद्वारे चालते. त्यानंतर हे डिव्हाइसही तोच सर्व्हर वापरेल, वॉच पार्टीसाठीही.';
  }

  @override
  String get syncAskServerOurs =>
      'इतर डिव्हाइसचे सिंक SkyStream च्या सर्व्हरद्वारे चालते. त्यानंतर हे डिव्हाइस पुन्हा तोच वापरेल, वॉच पार्टीसाठीही.';

  @override
  String syncOtherServer(String server) {
    return 'तुमचे दुसरे डिव्हाइस वेगळा सर्व्हर वापरत असेल तर आधी येथे “$server” मध्ये तोच निवडा.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'तुम्ही कोड टाइप करणार असाल तर आधी तेथे “$row” मध्ये हा सर्व्हर टाका: $server';
  }

  @override
  String partyAskTitle(String server) {
    return '$server शी कनेक्ट करायचे?';
  }

  @override
  String get partyAskBody =>
      'ही वॉच पार्टी SkyStream च्या सर्व्हरवर नाही, तर कोणीतरी स्वतः चालवत असलेल्या सर्व्हरवर आहे. तो चालवणाऱ्याला तुमचा इंटरनेट पत्ता आणि तुम्ही कधी हजर आहात हे दिसते, पण शीर्षके, नावे किंवा संदेश दिसत नाहीत. तुम्हाला कोणी बोलावले आहे हे माहीत असेल तरच पुढे जा.';

  @override
  String partyOn(String server) {
    return 'ही वॉच पार्टी $server या सर्व्हरवर आहे.';
  }

  @override
  String get partyInviteLine =>
      'इतरांना आमंत्रण पाठवा किंवा त्यांना चित्र स्कॅन करू द्या. फक्त कोड पुरेसा नाही.';

  @override
  String get partyInviteCopy => 'आमंत्रण कॉपी करा';

  @override
  String partyInvitationLink(String title, String link) {
    return 'चला, SkyStream वर “$title” एकत्र पाहूया! ही लिंक उघडा, किंवा SkyStream मध्ये सेटिंग्ज उघडून “कोडने सामील व्हा” निवडा आणि ती तेथे पेस्ट करा: $link';
  }

  @override
  String get partyPasteInvitation =>
      'पार्टी स्वतंत्र सर्व्हरवर असेल तर संपूर्ण आमंत्रण येथे पेस्ट करा.';

  @override
  String get partyTryOurs => 'SkyStream च्या सर्व्हरवर शोधा';

  @override
  String get titleDownloadOnMobileData => 'तुम्ही मोबाईल डेटा वापरत आहात.';
}
