// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hebrew (`he`).
class AppLocalizationsHe extends AppLocalizations {
  AppLocalizationsHe([String locale = 'he']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'עברית';

  @override
  String get home => 'בית';

  @override
  String get search => 'חיפוש';

  @override
  String get explore => 'חקירה';

  @override
  String get exploreAnime => 'גילוי אנימה';

  @override
  String get library => 'ספרייה';

  @override
  String get settings => 'הגדרות';

  @override
  String get extensions => 'הרחבות';

  @override
  String get retry => 'נסה שוב';

  @override
  String get factoryReset => 'איפוס מלא';

  @override
  String get startupError => 'שגיאת הפעלה';

  @override
  String get general => 'כללי';

  @override
  String get recordWatchHistory => 'תעד היסטוריית צפייה';

  @override
  String get fullScreenMode => 'מסך מלא';

  @override
  String get defaultHomeScreen => 'מסך הבית המחדל';

  @override
  String get player => 'נגן';

  @override
  String get defaultPlayer => 'נגן ברירת מחדל';

  @override
  String get leftGesture => 'מחווה שמאלית';

  @override
  String get rightGesture => 'מחווה ימנית';

  @override
  String get doubleTapToSeek => 'הקשה כפולה להרצה';

  @override
  String get swipeToSeek => 'החלקה להרצה';

  @override
  String get seekDuration => 'משך ההרצה';

  @override
  String get defaultResizeMode => 'מצב שינוי גודל ברירת מחדל';

  @override
  String get hardwareDecoding => 'פענוח חומרה';

  @override
  String get network => 'רשת';

  @override
  String get dnsOverHttps => 'DNS מעל HTTPS';

  @override
  String get dohProvider => 'ספק DoH';

  @override
  String get githubProxy => 'פרוקסי GitHub';

  @override
  String get githubProxySubtitle =>
      'ניתוב הורדות של הרחבות דרך jsDelivr כדי לעקוף חסימות של הספק.';

  @override
  String get manageExtensions => 'ניהול הרחבות';

  @override
  String get resetDataKeepExtensions => 'איפוס נתונים (שמור הרחבות)';

  @override
  String get developer => 'מפתח';

  @override
  String get developerOptions => 'אפשרויות מפתח';

  @override
  String get about => 'אודות';

  @override
  String get version => 'גרסה';

  @override
  String get openSourceLicences => 'רישיונות קוד פתוח';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream היא תוכנה חופשית ברישיון GNU GPL v3';

  @override
  String get appLegalese =>
      'זכויות יוצרים © 2025–2026 התורמים ל-SkyStream.\nSkyStream היא תוכנה חופשית: אפשר להפיץ אותה מחדש ולשנות אותה לפי תנאי הרישיון GNU General Public License, גרסה 3. היא מגיעה ללא אחריות כלשהי. קוד המקור נמצא ב-github.com/akashdh11/skystream.';

  @override
  String get enabled => 'מופעל';

  @override
  String get disabled => 'מושבת';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'הצטרפו לשרת שלנו';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'הצטרפו לערוץ שלנו';

  @override
  String developedBy(String name) {
    return 'פותח על ידי $name';
  }

  @override
  String get system => 'מערכת';

  @override
  String get dark => 'כהה';

  @override
  String get light => 'בהיר';

  @override
  String get later => 'מאוחר יותר';

  @override
  String get updateNow => 'עדכן עכשיו';

  @override
  String get save => 'שמור';

  @override
  String get cancel => 'ביטול';

  @override
  String get close => 'סגור';

  @override
  String get delete => 'מחק';

  @override
  String get viewDetails => 'צפה בפרטים';

  @override
  String get clearAll => 'נקה הכל';

  @override
  String get all => 'הכל';

  @override
  String get none => 'ללא';

  @override
  String get confirmDownload => 'אשר הורדה';

  @override
  String get downloadNow => 'הורד עכשיו';

  @override
  String get downloadUnavailable => 'לא זמין';

  @override
  String get selectAnotherSource => 'בחר מקור אחר';

  @override
  String get watchHistoryCleared => 'היסטוריית צפייה נמחקה';

  @override
  String get downloadingUpdate => 'מוריד עדכון…';

  @override
  String updateAvailableTag(String tag) {
    return 'עדכון זמין: $tag';
  }

  @override
  String get selectProviderToStart => 'בחר ספק כדי להתחיל';

  @override
  String get continueWatching => 'המשך צפייה';

  @override
  String get noInternetConnection => 'אין חיבור לאינטרנט';

  @override
  String get goToDownloads => 'עבור להורדות';

  @override
  String get selectProvider => 'בחר ספק';

  @override
  String get searchHint => 'חפש סרטים, סדרות…';

  @override
  String get recentSearches => 'חיפושים אחרונים';

  @override
  String removeFromSearchHistory(String query) {
    return 'הסר את $query מהיסטוריית החיפוש';
  }

  @override
  String get noResultsFound => 'לא נמצאו תוצאות.';

  @override
  String get popularMovies => 'סרטים פופולריים';

  @override
  String get popularTVShows => 'סדרות פופולריות';

  @override
  String get newMovies => 'סרטים חדשים';

  @override
  String get newTVShows => 'סדרות חדשות';

  @override
  String get featuredMovies => 'סרטים מומלצים';

  @override
  String get featuredTVShows => 'סדרות מומלצות';

  @override
  String get downloads => 'הורדות';

  @override
  String get bookmarks => 'סימניות';

  @override
  String get noDownloadsYet => 'אין הורדות עדיין';

  @override
  String get deleteAll => 'מחק הכל';

  @override
  String get completed => 'הושלם';

  @override
  String get statusFinished => 'הסתיים';

  @override
  String get statusFailed => 'נכשל';

  @override
  String get statusCanceled => 'בוטל';

  @override
  String get statusPaused => 'מושהה';

  @override
  String get language => 'שפה';

  @override
  String get english => 'אנגלית';

  @override
  String get hindi => 'הינדי';

  @override
  String get kannada => 'קנאדה';

  @override
  String get unknown => 'לא ידוע';

  @override
  String get on => 'פעיל';

  @override
  String get off => 'כבוי';

  @override
  String get resetDataSubtitle => 'נקה הגדרות, סימניות והיסטוריה, שמור הרחבות';

  @override
  String get factoryResetSubtitle => 'מחק את כל הנתונים, ההגדרות וההרחבות';

  @override
  String get developerOptionsSubtitle => 'כלי ניפוי שגיאות והפעלה מקומית';

  @override
  String get loading => 'טוען…';

  @override
  String get sec => 'שנ\'';

  @override
  String get min => 'דק\'';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'אחורה $count שניות',
      two: 'אחורה שתי שניות',
      one: 'אחורה שנייה אחת',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'קדימה $count שניות',
      two: 'קדימה שתי שניות',
      one: 'קדימה שנייה אחת',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'נגן מובנה';

  @override
  String get customNotSet => 'מותאם אישית (לא הוגדר)';

  @override
  String get left => 'שמאלית';

  @override
  String get right => 'ימנית';

  @override
  String size(int size) {
    return 'גודל: $size';
  }

  @override
  String get background => 'רקע';

  @override
  String get customDohUrlLabel => 'כתובת DoH מותאמת אישית';

  @override
  String get enterCustomDohUrl => 'הזן כתובת DoH משלך';

  @override
  String get resetDataDialogTitle => 'לאפס נתונים?';

  @override
  String get resetDataDialogContent =>
      'פעולה זו תמחק את ההגדרות, הסימניות וההיסטוריה. ההרחבות המותקנות שלך לא יימחקו.';

  @override
  String get factoryResetDialogTitle => 'איפוס מלא?';

  @override
  String get factoryResetDialogContent =>
      'פעולה זו תמחק הכל: סימניות, היסטוריה, הגדרות ואת כל ההרחבות. אי אפשר לבטל אותה.';

  @override
  String get synopsis => 'תקציר';

  @override
  String get noDescription => 'אין תיאור זמין.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'הווידאו הזה כבר הורד. מה ברצונך לעשות?';

  @override
  String get playNow => 'נגן עכשיו';

  @override
  String get upNext => 'הבא בתור';

  @override
  String get no => 'לא';

  @override
  String get downloadPaused => 'הורדה הושהתה';

  @override
  String get downloading => 'מוריד';

  @override
  String get speed => 'מהירות';

  @override
  String get remaining => 'נותר';

  @override
  String get resume => 'המשך';

  @override
  String get pause => 'השהה';

  @override
  String get subtitles => 'כתוביות';

  @override
  String get options => 'אפשרויות';

  @override
  String get noSubtitlesFound => 'לא נמצאו כתוביות';

  @override
  String get playbackSpeed => 'מהירות הפעלה';

  @override
  String get resetDelay => 'אפס השהיה';

  @override
  String get resetToDefault => 'חזור לברירת מחדל';

  @override
  String get fontSize => 'גודל גופן';

  @override
  String get textColor => 'צבע טקסט';

  @override
  String get backgroundColor => 'צבע רקע';

  @override
  String get searchSubtitleNameHint => 'שם כתוביות…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'להסיר את $repoName?';
  }

  @override
  String get addRepository => 'הוסף מאגר';

  @override
  String get installed => 'מותקן';

  @override
  String get repositories => 'מאגרים';

  @override
  String get install => 'התקן';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'להתקין את $pluginName מהמאגר הזה?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'העותק שלך הגיע מ-$source. במקומו תותקן גרסה $version מ-$repoName, ומאותו רגע העדכונים יגיעו רק מ-$repoName.';
  }

  @override
  String get error => 'שגיאה';

  @override
  String get ok => 'אישור';

  @override
  String get movies => 'סרטים';

  @override
  String get series => 'סדרות';

  @override
  String get anime => 'אנימה';

  @override
  String get liveStreams => 'שידורים חיים';

  @override
  String get debug => 'ניפוי שגיאות';

  @override
  String get startOver => 'התחל מחדש';

  @override
  String get goBack => 'חזור';

  @override
  String get restartApp => 'הפעלה מחדש של האפליקציה';

  @override
  String get resolving => 'מפענח קישורים…';

  @override
  String get downloaded => 'הורד';

  @override
  String get download => 'הורדה';

  @override
  String get streamUrl => 'כתובת הזרמה';

  @override
  String get play => 'נגן';

  @override
  String pausedAt(String time) {
    return 'הושהה ב-$time';
  }

  @override
  String get confirmClearHistory => 'לנקות את כל ההיסטוריה?';

  @override
  String seasonWithNumber(Object number) {
    return 'עונה $number';
  }

  @override
  String get starting => 'מפעיל…';

  @override
  String percentWatched(int percent) {
    return '$percent% נצפו';
  }

  @override
  String get sub => 'תרגום';

  @override
  String get dub => 'דיבוב';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label ע$season פ$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label פ$episode';
  }

  @override
  String get debugTools => 'כלי ניפוי שגיאות';

  @override
  String get playLocalVideo => 'וידאו מקומי';

  @override
  String get playLocalVideoSubtitle => 'נגן קובץ מהמכשיר';

  @override
  String get streamUrlSubtitle => 'נגן מכתובת URL';

  @override
  String get streamTorrent => 'הזרם טורנט';

  @override
  String get streamTorrentSubtitle => 'בחר קובץ טורנט';

  @override
  String get enterVideoUrlHint => 'הזן כתובת וידאו';

  @override
  String get networkStream => 'הזרמת רשת';

  @override
  String removedFromHistory(String title) {
    return 'הוסר מההיסטוריה: $title';
  }

  @override
  String get custom => 'מותאם אישית';

  @override
  String get removeFromHistory => 'הסר מההיסטוריה';

  @override
  String get live => 'חי';

  @override
  String get volume => 'עוצמת שמע';

  @override
  String get decrease => 'הפחתה';

  @override
  String get increase => 'הגברה';

  @override
  String get brightness => 'בהירות';

  @override
  String get fit => 'התאמה';

  @override
  String get zoom => 'זום';

  @override
  String get stretch => 'מתיחה';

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
    return 'מקור עבור $playerName';
  }

  @override
  String get goToExtensions => 'עבור להרחבות';

  @override
  String get availableSources => 'מקורות זמינים';

  @override
  String get seasons => 'עונות';

  @override
  String get episodes => 'פרקים';

  @override
  String get selectSourceToPlay => 'בחר מקור תחת \"מקורות זמינים\" כדי לנגן.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString פרקים',
      one: 'פרק אחד',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'לא נמצאו פרקים';

  @override
  String get local => 'מקומי';

  @override
  String get remote => 'מרוחק';

  @override
  String get torrent => 'טורנט';

  @override
  String get unlock => 'שחרר נעילה';

  @override
  String get lock => 'נעל';

  @override
  String get sources => 'מקורות';

  @override
  String get tracks => 'רצועות';

  @override
  String get content => 'תוכן';

  @override
  String get stats => 'סטטיסטיקה';

  @override
  String get resize => 'גודל';

  @override
  String get next => 'הבא';

  @override
  String get previous => 'הקודם';

  @override
  String get pip => 'תמונה בתוך תמונה';

  @override
  String get rotate => 'סובב';

  @override
  String get windowed => 'חלון';

  @override
  String get fullscreen => 'מסך מלא';

  @override
  String get movieDetails => 'פרטי סרט';

  @override
  String get showDetails => 'פרטי סדרה';

  @override
  String get tagline => 'שורת מחץ';

  @override
  String get status => 'סטטוס';

  @override
  String get releaseDate => 'תאריך יציאה';

  @override
  String get firstAirDate => 'שידור ראשון';

  @override
  String get originalLanguage => 'שפה מקורית';

  @override
  String get originCountry => 'מדינת מקור';

  @override
  String get budgetLabel => 'תקציב';

  @override
  String get revenueLabel => 'הכנסות';

  @override
  String get paused => 'מושהה';

  @override
  String get watched => 'נצפה';

  @override
  String get watching => 'צופה';

  @override
  String get lastWatched => 'נצפה לאחרונה';

  @override
  String get movie => 'סרט';

  @override
  String get director => 'במאי';

  @override
  String get creator => 'יוצר';

  @override
  String get showMore => 'קרא עוד';

  @override
  String get showLess => 'פחות';

  @override
  String get viewAll => 'צפה בהכל';

  @override
  String get serverError => 'שגיאת שרת.';

  @override
  String get generalError => 'משהו השתבש.';

  @override
  String get skip => 'דלג';

  @override
  String get skipIntro => 'דלג על הפתיח';

  @override
  String get skipOutro => 'דלג על הסיום';

  @override
  String get skipRecap => 'דלג על התקציר';

  @override
  String get goLive => 'לשידור חי';

  @override
  String get dismiss => 'סגור';

  @override
  String get trying => 'מנסה';

  @override
  String get failed => 'נכשל';

  @override
  String get selected => 'נבחר';

  @override
  String get playing => 'מנגן';

  @override
  String get pending => 'ממתין';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference => 'העדפת איכות ב-Wi-Fi ובחיבור קווי';

  @override
  String get mobileQualityPreference => 'העדפת איכות נתונים ניידים';

  @override
  String get anyNoPreference => 'ללא העדפה';

  @override
  String get accounts => 'חשבונות';

  @override
  String get connectionFailed => 'החיבור נכשל';

  @override
  String get username => 'שם משתמש';

  @override
  String get password => 'סיסמה';

  @override
  String get apiKey => 'מפתח API';

  @override
  String get email => 'אימייל';

  @override
  String get openSubtitlesAuthSubtitle =>
      'הזן את פרטי החשבון שלך כדי לקבל מכסה גבוהה יותר וכתוביות ללא פרסומות.';

  @override
  String get subDlAuthSubtitle =>
      'הזן כאן את מפתח ה-API שלך מ-SubDL, או קבל אותו בעזרת פרטי החשבון שלמטה.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource עובד מיד, אבל אפשר להוסיף מפתח API רשמי משלך במקום ברירת המחדל, לאמינות גבוהה יותר.';

  @override
  String get qualityNotGuaranteed =>
      'האיכות לא מובטחת. המקורות ממוינים לפי ההעדפה הזו, ומקור שמציע כמה איכויות יתנגן באיכות הזו או בקרובה ביותר מתחתיה. ההפעלה תלויה במה שהספק מציע בפועל.';

  @override
  String get keepSourcesOriginalOrder => 'שמור על הסדר המקורי של המקורות';

  @override
  String get openLink => 'פתח קישור';

  @override
  String get diagnostics => 'אבחון';

  @override
  String get viewLogs => 'הצגת יומנים';

  @override
  String get viewLogsSubtitle => 'הצגת פעילות האפליקציה ושגיאות';

  @override
  String get clearCache => 'נקה מטמון תמונות וסרטונים';

  @override
  String get clearCacheSubtitle => 'מפנה שטח שתופסים תמונות וסרטונים במטמון';

  @override
  String get clearCacheDialogTitle => 'לנקות את המטמון?';

  @override
  String get clearCacheDialogContent =>
      'התמונות וקובצי הווידאו שבמטמון יימחקו. ההורדות, ההגדרות, ההיסטוריה וההרחבות שלך יישארו.';

  @override
  String get clearCacheNow => 'נקה מטמון';

  @override
  String get cacheCleared => 'המטמון נוקה';

  @override
  String get calculating => 'מחשב…';

  @override
  String get playerControls => 'פקדי הנגן';

  @override
  String get playerControlsSubtitle => 'הצגה או הסתרה של כפתורי הנגן';

  @override
  String get showPip => 'כפתור תמונה בתוך תמונה';

  @override
  String get showResize => 'כפתור שינוי גודל';

  @override
  String get showRotate => 'כפתור סיבוב';

  @override
  String get showPlaybackSpeed => 'כפתור מהירות הפעלה';

  @override
  String get showVolume => 'כפתור עוצמת שמע';

  @override
  String get showEpisodeNavigation => 'כפתורי פרק קודם / הבא';

  @override
  String get playerNothingToPlay => 'אין מה לנגן.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'לא ניתן לטעון מקורות: $error';
  }

  @override
  String get playerResolutionCancelled => 'בוטל.';

  @override
  String get playerNoStreamsFound => 'לא נמצאו מקורות.';

  @override
  String get playerDrmWidevine =>
      'המקור הזה מוגן ב-Widevine DRM, שדורש מודול רישוי שאין לנגן הזה.';

  @override
  String get playerDrmPlayReady =>
      'המקור הזה מוגן ב-PlayReady DRM, שדורש מודול רישוי שאין לנגן הזה.';

  @override
  String get playerDrmLicenceServer =>
      'המקור הזה דורש מפתח פענוח משרת רישוי, והשרת לא סיפק מפתח שמיש.';

  @override
  String get playerDrmUnknown => 'המקור הזה מוצפן, ולא סופק מפתח פענוח שמיש.';

  @override
  String playerPlaybackFailed(String error) {
    return 'ההפעלה נכשלה: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'אף אחד מ-$count המקורות לא התנגן.',
      one: 'המקור היחיד לא התנגן.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'אף אחד מ-$count המקורות לא התנגן – $reason',
      one: 'המקור היחיד לא התנגן – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'מכין את הטורנט…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total עמיתים · $speed · נטענו $loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared => 'לא ניתן להכין את הטורנט';

  @override
  String get playerReasonNoPlayableAddress => 'למקור אין כתובת שאפשר לנגן';

  @override
  String get playerReasonLiveFeedDropped => 'השידור החי נותק שוב ושוב';

  @override
  String get playerReasonStreamEndedEarly => 'הסרטון הסתיים מוקדם מדי';

  @override
  String get playerReasonPlaybackError => 'שגיאת ניגון';

  @override
  String get playerReasonSourceStoppedResponding => 'המקור הפסיק להגיב';

  @override
  String get playerReasonSourceNeverStarted => 'המקור לא התחיל להתנגן';

  @override
  String get playerReasonNetworkDropped => 'החיבור לרשת נותק';

  @override
  String get playerSourceReachable => 'זמין';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'הסרטון הסתיים לפני שהתנגן';

  @override
  String playerFinished(String title) {
    return 'סיימת את \"$title\"';
  }

  @override
  String get playerReconnecting => 'מתחבר מחדש…';

  @override
  String get playerWaitingForNetwork => 'ממתין לרשת…';

  @override
  String get torrentStats => 'סטטיסטיקת טורנט';

  @override
  String get original => 'מקורי';

  @override
  String playerTrackNumber(int id) {
    return 'רצועה $id';
  }

  @override
  String get subtitleDelay => 'השהיית כתוביות';

  @override
  String get playerSourceRestoredPrevious =>
      'המקור הזה לא התנגן. המקור הקודם הוחזר.';

  @override
  String get playerTorrentFileNotReady => 'הקובץ הזה עדיין לא מוכן לניגון.';

  @override
  String get torrentFiles => 'קובצי הטורנט';

  @override
  String get audio => 'שמע';

  @override
  String get noAudioTracksReported => 'לא דווח על רצועות שמע';

  @override
  String get loadSubtitleFile => 'טען קובץ כתוביות';

  @override
  String get searchSubtitlesOnline => 'חפש באינטרנט';

  @override
  String get subtitleLanguage => 'שפת הכתוביות';

  @override
  String subtitleSearchFailed(String error) {
    return 'החיפוש נכשל: $error';
  }

  @override
  String get subtitleSearchPrompt => 'חפש כותר כדי למצוא לו כתוביות.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'לא נמצאו כתוביות. כדאי לנסות כותר אחר או שפה אחרת, או לבדוק את החיבור.';

  @override
  String get seedsPeers => 'עמיתים / זורעים';

  @override
  String get subtitleAppearanceNote =>
      'השינויים מופיעים מיד. בזמן צפייה בסרטון אפשר לבצע אותם גם תחת \"סגנון כתוביות\" בלשונית הכתוביות של הנגן.';

  @override
  String get textSize => 'גודל טקסט';

  @override
  String get subtitleTextColour => 'צבע טקסט';

  @override
  String get resetSubtitleAppearance => 'אפס את מראה הכתוביות';

  @override
  String get resetSubtitleAppearanceSubtitle => 'חזרה לטקסט לבן בגודל 22';

  @override
  String get subtitlePreviewSample => 'דג סקרן שט בים מאוכזב';

  @override
  String get colorWhite => 'לבן';

  @override
  String get colorYellow => 'צהוב';

  @override
  String get colorCyan => 'ציאן';

  @override
  String get colorGreen => 'ירוק';

  @override
  String get colorMagenta => 'מג\'נטה';

  @override
  String get colorRed => 'אדום';

  @override
  String get colorBlack => 'שחור';

  @override
  String get colorDarkGrey => 'אפור כהה';

  @override
  String get subtitleStyle => 'סגנון כתוביות';

  @override
  String get subtitleBackgroundOpacity => 'אטימות הרקע';

  @override
  String get subtitleOutline => 'קו מתאר';

  @override
  String get subtitleOutlineNone => 'ללא';

  @override
  String get subtitleOutlineThin => 'דק';

  @override
  String get subtitleOutlineNormal => 'רגיל';

  @override
  String get subtitleOutlineThick => 'עבה';

  @override
  String get subtitlePosition => 'מיקום';

  @override
  String get subtitlePositionBottom => 'למטה';

  @override
  String subtitlePositionRaised(int percent) {
    return 'גבוה ב-$percent%';
  }

  @override
  String get subtitleBold => 'מודגש';

  @override
  String get subtitleFont => 'גופן';

  @override
  String get subtitleFontDefault => 'ברירת מחדל';

  @override
  String get subtitleFontSerif => 'סריף';

  @override
  String get subtitleFontMonospace => 'רוחב קבוע';

  @override
  String get subtitleTextOpacity => 'אטימות הטקסט';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'קידוד';

  @override
  String get subtitleEncodingAuto => 'אוטומטי';

  @override
  String get subtitleEncodingCentralEuropean => 'מרכז אירופי';

  @override
  String get subtitleEncodingCyrillic => 'קירילי';

  @override
  String get subtitleEncodingWestern => 'מערבי';

  @override
  String get subtitleEncodingGreek => 'יווני';

  @override
  String get subtitleEncodingTurkish => 'טורקי';

  @override
  String get subtitleEncodingHebrew => 'עברי';

  @override
  String get subtitleEncodingArabic => 'ערבי';

  @override
  String get subtitleEncodingBaltic => 'בלטי';

  @override
  String get subtitleEncodingVietnamese => 'וייטנאמי';

  @override
  String get stepperDecrease => 'הפחתה';

  @override
  String get stepperIncrease => 'הגדלה';

  @override
  String get playerNowPlaying => 'מתנגן עכשיו';

  @override
  String get playerQualityFilterDropped =>
      'אף מקור לא תאם להעדפת האיכות שלך, ולכן כל המקורות מוצגים.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count זורעים',
      one: 'זורע אחד',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'קבצים';

  @override
  String playerSeasonEpisode(int season, int episode) {
    return 'ע$season פ$episode';
  }

  @override
  String playerEpisodeNumber(int episode) {
    return 'פ$episode';
  }

  @override
  String playerRuntimeMinutes(int count) {
    return '$count דק\'';
  }

  @override
  String get audioDelay => 'השהיית שמע';

  @override
  String get subtitleSearchTitleFallback =>
      'לא נמצאה התאמה למזהה של הכותר הזה. במקומה מוצגות התאמות לפי השם.';

  @override
  String get subtitleSearchSeasonFallback =>
      'אין כתוביות לפרק הזה. אלה כתוביות לכל העונה, ולכן כדאי לבדוק את מספר הפרק בשם הקובץ.';

  @override
  String get sourcesSearching => 'מחפש בסקרייפרים…';

  @override
  String get sourcesEmptyFiltered => 'אין מקורות שמתאימים למסננים הנוכחיים.';

  @override
  String get sourcesEmptyAllFailed =>
      'כל הסקרייפרים נכשלו. בדוק את החיבור או עדכן את הסקרייפרים.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'לא נמצאו מקורות. $failed מתוך $total סקרייפרים נכשלו.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'לאף אחד מהסקרייפרים שלך אין את הכותר הזה.';

  @override
  String get subtitleDefault => 'כתוביות כברירת מחדל';

  @override
  String get subtitleDefaultAuto => 'אוטומטי';

  @override
  String get subtitleDefaultAutoDetail =>
      'סרטון מתחיל עם הכתוביות שהמקור בוחר, ואם אפשר בשפת הכתוביות שלך.';

  @override
  String get subtitleDefaultOffDetail =>
      'סרטון מתחיל בלי כתוביות. עדיין אפשר להפעיל אותן בתפריט הכתוביות של הנגן.';

  @override
  String get audioLanguage => 'שפת השמע';

  @override
  String get audioLanguageAuto => 'אוטומטי';

  @override
  String get audioLanguageAutoDetail => 'סרטון מתחיל עם השמע שהמקור בוחר.';

  @override
  String get networkBuffer => 'טעינה מראש מהרשת';

  @override
  String playerGettingLinks(String plugin) {
    return 'מקבל מקורות מ-$plugin…';
  }

  @override
  String get playerSourceChecking => 'בודק…';

  @override
  String get playerSourceOpening => 'פותח…';

  @override
  String get playerSourceNotChecked => 'לא נבדק';

  @override
  String get playerReasonNoAnswer => 'אין תשובה מהקישור';

  @override
  String get playerSourceUnplayable => 'לא מתנגן';

  @override
  String get playerSourceCannotSeek => 'אין הרצה';

  @override
  String get playerSourceNotVideo => 'לא סרטון';

  @override
  String get nuvioPlugins => 'פלאגיני Nuvio';

  @override
  String get stremioAddons => 'תוספי Stremio';

  @override
  String get addonSourcesSearchTooltip => 'חפש במקורות';

  @override
  String get addonSourcesCloseSearchTooltip => 'סגור חיפוש';

  @override
  String get addonSourcesSearchHint => 'תוסף, ספק, איכות…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'הרחבות CloudStream';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'התקנה וניהול של הרחבות CloudStream (.cs3)';

  @override
  String get cloudStreamOn =>
      'הספקים מההרחבות המותקנות מופיעים במסך הבית, בחיפוש וברשימת הספקים.';

  @override
  String get cloudStreamOff =>
      'כבוי: הרחבות CloudStream לא נטענות, והספקים שלהן מוסתרים בכל מקום. שום הרחבה לא הוסרה.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count עדכונים זמינים',
      one: 'עדכון אחד זמין',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'הסר';

  @override
  String cloudStreamProviders(String names) {
    return 'ספקים: $names';
  }

  @override
  String get cloudStreamUpdate => 'עדכן';

  @override
  String cloudStreamUninstalled(String name) {
    return 'הוסר: $name';
  }

  @override
  String get clearanceVerify => 'אימות';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'עובר אימות ב-$count אתרים אוטומטית…',
      one: 'עובר אימות באתר אחד אוטומטית…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count אתרים מחכים לך',
      one: 'אתר אחד מחכה לך',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return 'אומתו: $count';
  }

  @override
  String checksChecking(int count) {
    return 'באימות: $count';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count לא אומתו',
      one: 'אתר אחד לא אומת',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'פותח את האימות של $site…';
  }

  @override
  String get checksVerifyAll => 'אמת את כולם';

  @override
  String get checksShow => 'הצג את האתרים';

  @override
  String get checksHide => 'הסתר את האתרים';

  @override
  String get checkStateNeedsYou => 'נדרש ממך אימות קצר';

  @override
  String get checkStateCleared => 'אומת';

  @override
  String get checkStateSearchingAgain => 'אומת · מחפש שוב…';

  @override
  String get checkStateUnreachable => 'לא ניתן להגיע לאתר';

  @override
  String get checkStateBlocked => 'האתר חסם את הגישה; כדאי לנסות בלי VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'מעביר את הדפדפן אל $host; אולי צריך לעדכן את ההרחבה';
  }

  @override
  String get checkStateStillNotCleared => 'עדיין לא אומת';

  @override
  String get checkStateOutdated =>
      'צריך לעדכן את Android System WebView כדי לעבור את האימות של האתר';

  @override
  String get checkStateTooOld => 'הדפדפן של המכשיר ישן מדי לאימות של האתר הזה';

  @override
  String get checkStateIneffective =>
      'האימות עבר, אבל האתר עדיין חוסם את SkyStream. כדאי לנסות שוב בעוד כמה דקות.';

  @override
  String get checkStateKeepsAsking =>
      'האתר הזה מבקש אימות שוב ושוב. כדאי לנסות מאוחר יותר, או בלי VPN.';

  @override
  String get checkUpdateWebView => 'עדכן';

  @override
  String get checkAskAgain => 'שאל שוב';

  @override
  String get checkQuietNote => 'לא ייפתח מעצמו';

  @override
  String checkMovedFrom(String site) {
    return 'עבר מ-$site';
  }

  @override
  String get checkCloudStreamExtension => 'הרחבת CloudStream';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'עובר אימות ב-$site אוטומטית… $seconds שנ\'';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site מבקש אימות קצר';
  }

  @override
  String get extensionSheetCantShow =>
      'עדיין אי אפשר להציג את החלק הזה ב-SkyStream.';

  @override
  String get extensionSheetClose => 'סגור';

  @override
  String get extensionSheetForceClose => 'אלץ סגירה';

  @override
  String get extensionSheetMore => 'עוד';

  @override
  String extensionSheetError(String error) {
    return 'שגיאה בהרחבה: $error';
  }

  @override
  String get extensionSheetFieldHint => 'הקלד כאן';

  @override
  String get extensionCopied => 'הועתק';

  @override
  String get extensionOpenLink => 'פתח קישור';

  @override
  String get swipeAgainToBoost => 'החלק שוב למעלה כדי לעבור את 100%';

  @override
  String get showStatusOngoing => 'משודרת';

  @override
  String get showStatusCompleted => 'הסתיימה';

  @override
  String get comingSoon => 'בקרוב';

  @override
  String episodeAirsOn(String date) {
    return 'משודר ב-$date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'עונה $number: $name';
  }

  @override
  String castLine(String names) {
    return 'שחקנים: $names';
  }

  @override
  String get actorRoleMain => 'ראשי';

  @override
  String get actorRoleSupporting => 'משנה';

  @override
  String get actorRoleBackground => 'ניצב';

  @override
  String get playerQuality => 'איכות';

  @override
  String get playerQualityAuto => 'אוטומטי';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'אוטומטי · $height';
  }

  @override
  String get networkBufferAuto => 'אוטומטי (מומלץ)';

  @override
  String get networkBufferAutoHint =>
      'הגודל נקבע לכל סרטון לפי קצב הסיביות שלו והזיכרון של מכשיר זה.';

  @override
  String get devQoeLog => 'יומן QoE';

  @override
  String get devQoeLogSubtitle => 'כותב את זמני הניגון ביומן האפליקציה';

  @override
  String get playerGoLive => 'מעבר לשידור החי';

  @override
  String playerBehindLive(String time) {
    return '$time מאחורי השידור החי';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return '$width × $height dp, $ratio× (תצוגה)';
  }

  @override
  String get windowMinimize => 'מזער';

  @override
  String get windowMaximize => 'הגדל';

  @override
  String get windowRestore => 'שחזר';

  @override
  String get windowStayOnTop => 'תמיד למעלה';

  @override
  String get menuWindow => 'חלון';

  @override
  String get menuStayOnTop => 'תמיד למעלה';

  @override
  String get menuDisableStayOnTop => 'בטל \"תמיד למעלה\"';

  @override
  String get migrationTitle => 'מעדכן את הספרייה שלך';

  @override
  String get migrationBody =>
      'זה קורה פעם אחת אחרי עדכון. ההיסטוריה, הסימניות, ההורדות וההגדרות שלך עוברות לגרסה החדשה.';

  @override
  String migrationProgress(int step, int steps) {
    return 'שלב $step מתוך $steps';
  }

  @override
  String get migrationStalled =>
      'עדכון הספרייה שלך לא הסתיים בפעמיים האחרונות.';

  @override
  String get storageNewerTitle =>
      'הספרייה הזו היא מגרסה חדשה יותר של SkyStream';

  @override
  String get storageNewerBody =>
      'כדי לפתוח אותה צריך להתקין את הגרסה האחרונה של SkyStream. שום דבר במכשיר הזה לא השתנה.';

  @override
  String get safeStartNotice =>
      'SkyStream נפתחה בלי הרחבות אחרי שתי הפעלות שנכשלו.';

  @override
  String get extensionsOffThisLaunch =>
      'ההרחבות כבויות בהפעלה הזו, כי האפליקציה לא נפתחה כמו שצריך. הן ייטענו שוב בפעם הבאה.';

  @override
  String get checkForUpdates => 'בדוק אם יש עדכונים';

  @override
  String get addAddon => 'הוסף תוסף';

  @override
  String get switchOn => 'הפעל';

  @override
  String get switchOff => 'השבת';

  @override
  String get catalogLastCheckFailed => 'הבדיקה האחרונה נכשלה';

  @override
  String get catalogErrorNotARepository => 'הכתובת הזו היא לא כתובת של מאגר';

  @override
  String get catalogErrorUnreachable => 'לא התקבלה תשובה';

  @override
  String get catalogErrorNeedsPerson =>
      'האתר דורש אימות: צריך לפתוח אותו ולעבור את האימות';

  @override
  String get catalogErrorTooLarge => 'הקובץ גדול מדי לטעינה';

  @override
  String get catalogErrorBadArchive => 'הקובץ שהורד הוא לא פלאגין תקין';

  @override
  String get catalogErrorIncompatible => 'אין התאמה לגרסה הזו של האפליקציה';

  @override
  String get catalogErrorAlreadyAdded => 'כבר נוסף';

  @override
  String get catalogErrorSystemOff => 'צריך קודם להפעיל את CloudStream';

  @override
  String get catalogErrorNotListed => 'המאגר כבר לא מציע את זה';

  @override
  String get catalogErrorNameClash => 'לשניים מהסקרייפרים שלו יש אותו שם קובץ';

  @override
  String get catalogErrorUnexpected => 'משהו השתבש';

  @override
  String get repositoryGeneric => 'מאגר';

  @override
  String get addonGeneric => 'תוסף';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count מאגרים חדשים',
      one: 'מאגר חדש אחד',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'הוסף הרחבות כדי לחפש בהן';

  @override
  String get searchSectionLoadFailed => 'הטעינה נכשלה';

  @override
  String get extensionFailedTimeout => 'לא התקבלה תשובה בזמן';

  @override
  String get extensionFailedCheck => 'האתר דורש אימות';

  @override
  String get extensionFailedOffline => 'לא ניתן להתחבר';

  @override
  String get extensionCutShort => 'הפעולה נעצרה לפני שהגיעה תשובה';

  @override
  String get titleMissing => 'ההרחבה של הכותר הזה לא מותקנת, או שהיא מושבתת';

  @override
  String get titleExtensionFailed => 'לא ניתן לטעון את ההרחבה שלו';

  @override
  String get titleWaiting => 'ממתין לטעינת ההרחבה שלו';

  @override
  String get titleNotDescribed => 'לאף תוסף אין פרטים על הכותר הזה';

  @override
  String get noStreamsFound => 'לא נמצאו מקורות';

  @override
  String get checkingDebrid => 'בודק ב-Debrid…';

  @override
  String get titleNeedsTmdbKey => 'הכותר הזה דורש מפתח TMDB';

  @override
  String get titleTmdbKeyRefused => 'TMDB דחה את המפתח';

  @override
  String get titleNoDetails => 'אין פרטים על הכותר הזה';

  @override
  String get titleNotLinked =>
      'האנימה הזו לא מקושרת ל-TMDB, ולכן אי אפשר למצוא לה מקורות';

  @override
  String get gridEmpty => 'אין כאן מה להציג';

  @override
  String get gridLoadFailed => 'לא ניתן לטעון את הרשימה הזו';

  @override
  String get gridMoreFailed => 'לא ניתן לטעון את ההמשך';

  @override
  String get gridUnavailable => 'הרשימה הזו לא זמינה';

  @override
  String get chooseProvider => 'בחר ספק';

  @override
  String get homeFirstRunTitle => 'הוסף ספק כדי להתחיל לצפות';

  @override
  String get homeFirstRunBody =>
      'SkyStream לא כוללת תוכן. הספקים מביאים אותו, ממאגרים שאפשר להוסיף.';

  @override
  String get homeStepAddRepository => 'הוסף מאגר';

  @override
  String get homeStepInstallProvider => 'התקן ספק';

  @override
  String get homeSelectBody =>
      'בחר ספק שימלא את מסך הבית, או התקן אחד תחת \"הרחבות\".';

  @override
  String get homeNothingTitle => 'אין כלום במסך הבית';

  @override
  String get homeNothingBody =>
      'כאן לא מוצג אף ספק. אפשר לבחור ספק, או למצוא משהו בלשונית \"חקירה\".';

  @override
  String get exploreTitles => 'גלה כותרים';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider לא זמין';
  }

  @override
  String get homeUnavailableBody =>
      'אולי הוא הוסר או הושבת, או שהטעינה שלו נכשלה. הוא נשאר הספק שנבחר למסך הבית.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'לא ניתן לטעון את $provider';
  }

  @override
  String get youreOffline => 'אין חיבור לאינטרנט';

  @override
  String get wifiSignInTitle => 'רשת ה-Wi-Fi הזו דורשת כניסה';

  @override
  String get wifiSignInBody => 'שום דבר לא ייטען לפני הכניסה לרשת.';

  @override
  String get wifiSignInOpen => 'כניסה ל-Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'לא ניתן לפתוח את דף הכניסה. אפשר לפתוח את הגדרות ה-Wi-Fi של המכשיר.';

  @override
  String homeProviderEmpty(String provider) {
    return 'אין מה להציג מ-$provider';
  }

  @override
  String get homeOfflineSaved => 'אין חיבור · כותרים מהפעם הקודמת';

  @override
  String get homeUpdateFailedSaved => 'העדכון נכשל · כותרים מהפעם הקודמת';

  @override
  String get homeOneProviderAtATime => 'מסך הבית מציג ספק אחד בכל פעם';

  @override
  String get homeShowNothing => 'לא להציג כלום במסך הבית';

  @override
  String get searchProviders => 'חפש ספקים';

  @override
  String get addToBookmarks => 'הוסף לסימניות';

  @override
  String get removeFromBookmarks => 'הסר מהסימניות';

  @override
  String get bookmarkAddFailed => 'לא ניתן להוסיף לסימניות';

  @override
  String get moreOptions => 'אפשרויות נוספות';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number מתוך $count';
  }

  @override
  String get homePauseSlideshow => 'השהה מצגת';

  @override
  String get homePlaySlideshow => 'הפעל מצגת';

  @override
  String get homeMoreInfo => 'מידע נוסף';

  @override
  String get viewDetailsAction => 'צפה בפרטים';

  @override
  String get clearWatchHistoryTitle => 'לנקות את היסטוריית הצפייה?';

  @override
  String get clearWatchHistoryBody =>
      'כל מה שצפית בו יוסר מההיסטוריה ומהשורה \"המשך צפייה\". הסימניות וההורדות נשארות.';

  @override
  String homeMinutesLeft(int minutes) {
    return 'נותרו $minutes דק\'';
  }

  @override
  String get homeLiveChannel => 'ערוץ חי';

  @override
  String get removeFromHistoryAction => 'הסר מההיסטוריה';

  @override
  String get removeFromTraktAction => 'הסר מ-Trakt';

  @override
  String get syncedFromTrakt => 'סונכרן מ-Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'להסיר את \"$title\" מ-Trakt?';
  }

  @override
  String get removeFromTraktBody =>
      'ההתקדמות בכותר תוסר מחשבון ה-Trakt שלך, בכל מכשיר שמסתנכרן איתו. ההיסטוריה שלך במכשיר הזה נשארת.';

  @override
  String get syncedRemoveFailed => 'לא ניתן להסיר מ-Trakt';

  @override
  String searchResultsFor(String query) {
    return 'תוצאות עבור \"$query\"';
  }

  @override
  String get searchScopeAll => 'כל הספקים';

  @override
  String searchOnlyProvider(String provider) {
    return 'רק $provider';
  }

  @override
  String get searchClearQuery => 'נקה חיפוש';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· אין';

  @override
  String get searchChipFailed => 'נכשל';

  @override
  String get searchChipFailedRetry => 'נכשל · נסה שוב';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · נסה שוב';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count תוצאות',
      one: 'תוצאה אחת',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, מחפש';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, לא נמצא כלום';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, החיפוש נכשל';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, החיפוש נכשל. נסה שוב';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count תוצאות',
      one: 'תוצאה אחת',
    );
    return '$provider, $_temp0 עד עכשיו. נסה שוב';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count תוצאות',
      one: 'תוצאה אחת',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'שידור חי';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'חפש בספקים שלך';

  @override
  String searchNoResultsFor(String query) {
    return 'אין תוצאות עבור \"$query\"';
  }

  @override
  String get searchAllProviders => 'חפש בכל הספקים';

  @override
  String get searchFailedTitle => 'החיפוש לא הצליח';

  @override
  String get searchSuggestions => 'הצעות';

  @override
  String get searchClearRecents => 'נקה';

  @override
  String get searchClearRecentsTitle => 'לנקות את החיפושים האחרונים?';

  @override
  String get searchClearRecentsBody =>
      'הם יימחקו גם מהחיפוש בלשונית \"חקירה\".';

  @override
  String searchFillSuggestion(String title) {
    return 'העבר את \"$title\" לשדה החיפוש';
  }

  @override
  String get clearRecentSearches => 'נקה חיפושים אחרונים';

  @override
  String get searchBackClears => 'כפתור החזרה מנקה את החיפוש';

  @override
  String get letterGridSpace => 'רווח';

  @override
  String get letterGridBackspace => 'מחק אות אחרונה';

  @override
  String get letterGridKeyboard => 'מקלדת המערכת';

  @override
  String get exploreFilters => 'מסננים';

  @override
  String exploreFiltersActive(int count) {
    return 'מסננים, פעילים: $count';
  }

  @override
  String get exploreGenre => 'ז\'אנר';

  @override
  String get exploreYear => 'שנה';

  @override
  String get exploreRating => 'דירוג';

  @override
  String get exploreTitleLanguage => 'שפת הכותרים';

  @override
  String get exploreAnyGenre => 'כל ז\'אנר';

  @override
  String get exploreAnyYear => 'כל שנה';

  @override
  String get exploreAnyRating => 'כל דירוג';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating כוכבים ומעלה';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'שפה: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'כותרים: $language';
  }

  @override
  String get exploreClear => 'נקה';

  @override
  String get exploreDone => 'סיום';

  @override
  String get exploreRemoveFilter => 'הסר מסנן';

  @override
  String get exploreTitleRomaji => 'רומאג\'י';

  @override
  String get exploreTitleNative => 'שפת המקור';

  @override
  String get exploreTrendingTvShows => 'סדרות חמות';

  @override
  String get exploreAiringToday => 'משודרות היום';

  @override
  String get exploreAnimeTrending => 'הכי חם עכשיו';

  @override
  String get exploreAnimeAiredRecently => 'התחילו לאחרונה';

  @override
  String get exploreAnimeTopSeason => 'מיטב העונה';

  @override
  String get exploreAnimeBestLastSeason => 'מיטב העונה הקודמת';

  @override
  String get exploreNeedsTmdbKey => 'הלשונית \"חקירה\" דורשת מפתח TMDB';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'סרטים וסדרות מגיעים מ-TMDB. אנימה ו-Stremio לא דורשים מפתח.';

  @override
  String get exploreRowFailed => 'לא ניתן לטעון את השורה הזו';

  @override
  String get exploreLoadFailed => 'לא ניתן לטעון את הלשונית \"חקירה\"';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'לא ניתן להגיע ל-TMDB, ולכן אי אפשר למצוא מקורות';

  @override
  String get sourcesCached => 'במטמון';

  @override
  String get sourcesOpensApp => 'פותח אפליקציה';

  @override
  String get libraryHistory => 'היסטוריה';

  @override
  String get libraryNoDownloadsHint =>
      'סרטים ופרקים שהורדת מתנגנים כאן, גם בלי אינטרנט.';

  @override
  String get libraryNoBookmarks => 'אין סימניות עדיין';

  @override
  String get libraryNoBookmarksHint =>
      'כותר שהוספת לסימניות מדף הפרטים שלו יופיע כאן.';

  @override
  String get libraryNoHistory => 'אין כאן כלום עדיין';

  @override
  String get libraryNoHistoryHint => 'מה שצפית בו יופיע כאן.';

  @override
  String get libraryDownloadsFailed => 'לא ניתן לטעון את ההורדות שלך';

  @override
  String get libraryBookmarksFailed => 'לא ניתן לטעון את הסימניות שלך';

  @override
  String get libraryHistoryFailed => 'לא ניתן לטעון את ההיסטוריה שלך';

  @override
  String get bookmark => 'סימנייה';

  @override
  String get settingsFullScreenLine =>
      'האפליקציה ממלאת את המסך והנגן עובר לתצוגת טלוויזיה. מתאים למחשב שמחובר לטלוויזיה.';

  @override
  String get settingsGeneralLine => 'שפה, לשונית פתיחה, היסטוריית צפייה';

  @override
  String get settingsSystemDefault => 'ברירת המחדל של המערכת';

  @override
  String get settingsWatchHistoryOn => 'ממלאת את השורה \"המשך צפייה\"';

  @override
  String get searchChipSiteCheck => 'אימות באתר';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, ממתין לאימות באתר';
  }

  @override
  String get searchCheckStateChecking => 'מאמת אוטומטית…';

  @override
  String get searchCheckStateOpening => 'פותח את האימות…';

  @override
  String get sourcesOpen => 'פתח';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host חסם את החיבור; כדאי לנסות בלי VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host החזיר שגיאה $status';
  }

  @override
  String get extensionNotHandled => 'אין תמיכה בכותרים מהסוג הזה';

  @override
  String sourcesOfSystem(String system) {
    return 'מקורות של $system';
  }

  @override
  String get sourcesAsking => 'מחפש בתוספים…';

  @override
  String get sourcesSearchingLinks => 'מחפש מקורות…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links מקורות',
      one: 'מקור אחד',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: 'מ-$addons תוספים',
      one: 'מתוסף אחד',
    );
    return '$_temp0 $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'נמצאו $count מקורות',
      one: 'נמצא מקור אחד',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count מקורות',
      one: 'מקור אחד',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count מקורות',
      one: 'מקור אחד',
    );
    return '$_temp0, לא זמינים: $unavailable';
  }

  @override
  String sourcesWorking(int count) {
    return 'תקינים: $count';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return 'תקינים: $working, לא זמינים: $unavailable';
  }

  @override
  String sourcesUnavailable(int count) {
    return 'לא זמינים: $count';
  }

  @override
  String get sourcesTopPick => 'הבחירה המומלצת';

  @override
  String sourcesReady(int count) {
    return 'מוכנים לניגון ($count)';
  }

  @override
  String get sourcesTested => 'נבדקו';

  @override
  String get sourcesDirect => 'ישיר';

  @override
  String get sourcesNoneForTitle => 'אין מקורות לכותר הזה';

  @override
  String get sourcesWaiting => 'ממתין…';

  @override
  String sourcesBlocked(int status) {
    return 'נחסם ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'לא נמצא ($status)';
  }

  @override
  String get sourcesUnreachable => 'לא נגיש';

  @override
  String get sourcesTimedOut => 'לא ענה בזמן';

  @override
  String get sourcesClearFilters => 'נקה מסננים';

  @override
  String get sourcesEmptyNoneOn =>
      'אין תוסף או סקרייפר פעיל שמוצא מקורות. אפשר להוסיף אחד תחת \"הרחבות\".';

  @override
  String get sourcesEmptyNoId =>
      'לכותר הזה אין מזהה TMDB או IMDb, ולכן אי אפשר למצוא לו מקורות';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'לאף אחד מהתוספים שלך אין מקורות לכותרים מהסוג הזה.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'לאף אחד מהסקרייפרים שלך אין מקורות לכותרים מהסוג הזה.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'לאף אחד מהתוספים או מהסקרייפרים שלך אין מקורות לכותרים מהסוג הזה.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'אף תוסף לא החזיר מקורות לכותר הזה.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'אף תוסף או סקרייפר לא החזיר מקורות לכותר הזה.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'כל התוספים נכשלו. בדוק את החיבור או עדכן את התוספים.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'כל התוספים והסקרייפרים נכשלו. בדוק את החיבור או עדכן את ההרחבות.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'לא נמצאו מקורות. $failed מתוך $total תוספים נכשלו.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'לא נמצאו מקורות. $failed מתוך $total תוספים וסקרייפרים נכשלו.';
  }

  @override
  String get bookmarkRemoved => 'הוסר מהסימניות';

  @override
  String get libraryUndo => 'בטל';

  @override
  String get libraryCantOpen => 'אי אפשר לפתוח את הכותר הזה מכאן.';

  @override
  String get libraryRemoveFailed => 'לא ניתן להסיר. כדאי לנסות שוב.';

  @override
  String get libraryStillLoading =>
      'ההרחבות עדיין נטענות. כדאי לנסות שוב בעוד רגע.';

  @override
  String get historyTitle => 'היסטוריית צפייה';

  @override
  String get historyOff => 'היסטוריית הצפייה כבויה, ולכן לא נוסף שום דבר חדש.';

  @override
  String get libraryDownloadQueue => 'תור ההורדות';

  @override
  String get libraryInProgress => 'בתהליך';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'בהורדה: $countString';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'בתור: $countString';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'בהמתנה: $countString';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'מושהות: $countString';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'נכשלו: $countString';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'הושלמו: $countString';
  }

  @override
  String get libraryStatusQueued => 'בתור';

  @override
  String get libraryStatusStarting => 'מתחיל';

  @override
  String get libraryStatusWaiting => 'ממתין';

  @override
  String get libraryReasonNoSpace => 'אין מספיק מקום';

  @override
  String get libraryReasonConnection => 'החיבור נותק';

  @override
  String get libraryReasonNoAccess => 'אין גישה לתיקייה';

  @override
  String get libraryReasonLink => 'הקישור כבר לא עובד';

  @override
  String get libraryReasonNoLink => 'לא נמצא מקור';

  @override
  String get libraryFindsLink => 'מחפש קישור חדש';

  @override
  String get libraryReasonUnsupported => 'אי אפשר לשמור את הסוג הזה';

  @override
  String get libraryFileGone => 'הקובץ לא נמצא. הוא הועבר או נמחק.';

  @override
  String get libraryFileOutOfReach =>
      'אי אפשר להגיע לתיקייה. האם הכרטיס או הכונן מחוברים?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'הצג פרקים';

  @override
  String get libraryHideEpisodes => 'הסתר פרקים';

  @override
  String libraryArrived(String received, String total) {
    return '$received מתוך $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received מתוך כ-$total';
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
    return 'בערך $size';
  }

  @override
  String get settingsGroupPreferences => 'העדפות';

  @override
  String get settingsGroupApp => 'אפליקציה';

  @override
  String get settingsSkystreamLine => 'מאגרים וההרחבות שלהם';

  @override
  String get settingsNuvioLine => 'סקרייפרים שמוצאים מקורות';

  @override
  String get settingsStremioLine => 'קטלוגים, מקורות וכתוביות';

  @override
  String get settingsAppLine => 'אפשרויות מפתח';

  @override
  String get settingsAboutLine => 'מפתח, קהילה, גרסה';

  @override
  String get settingsNotSaved =>
      'לא ניתן לשמור את השינוי. הוא יישאר עד לסגירת האפליקציה.';

  @override
  String get settingsSkystream => 'ספקי SkyStream';

  @override
  String get settingsApp => 'נתוני אפליקציה ופיתוח';

  @override
  String sourceNumber(int number) {
    return 'מקור $number';
  }

  @override
  String get librarySelect => 'בחר';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'נבחרו: $countString';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'נבחרו $selectedString מתוך $countString';
  }

  @override
  String get librarySelectAll => 'בחר הכל';

  @override
  String get libraryDeselectAll => 'נקה את הבחירה';

  @override
  String get libraryCancelSelection => 'ביטול הבחירה';

  @override
  String get librarySelectDone => 'סיום';

  @override
  String get libraryDeleteSelected => 'מחק את הנבחרות';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'מחק $countString';
  }

  @override
  String get libraryDeleteOne => 'למחוק את ההורדה הזו?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'למחוק $countString פרקים?',
      one: 'למחוק פרק אחד?',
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
      other: 'למחוק $countString הורדות?',
      one: 'למחוק הורדה אחת?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return 'הקובץ של \"$name\" יימחק מהמכשיר הזה.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'הקבצים יימחקו מהמכשיר הזה.',
      one: 'הקובץ יימחק מהמכשיר הזה.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'זה יפנה $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'מה שכבר הורד מתוך \"$name\" יימחק.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'מה שכבר הורד מהן יימחק.',
      one: 'מה שכבר הורד ממנה יימחק.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'להסיר מהרשימה?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'הקבצים כבר לא קיימים.',
      one: 'הקובץ כבר לא קיים.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'אי אפשר להגיע לקבצים עכשיו, ולכן הם נשארים במקומם.',
      one: 'אי אפשר להגיע לקובץ עכשיו, ולכן הוא נשאר במקומו.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'לא ניתן למחוק את \"$name\"';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'לא ניתן למחוק $count הורדות',
      one: 'לא ניתן למחוק הורדה אחת',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'הקבצים נשארים במקומם. להסיר אותם רק מהרשימה?',
      one: 'הקובץ נשאר במקומו. להסיר אותו רק מהרשימה?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'השאר ברשימה';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count הורדות נשארות ברשימה. אי אפשר להגיע לתיקיות שלהן עכשיו.',
      one: 'הורדה אחת נשארת ברשימה. אי אפשר להגיע לתיקייה שלה עכשיו.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count הורדות לא נמחקו והן נשארות ברשימה.',
      one: 'הורדה אחת לא נמחקה והיא נשארת ברשימה.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'עדיין אי אפשר להסיר את זה. כדאי לנסות שוב בעוד רגע.';

  @override
  String get libraryDeleted => 'נמחק';

  @override
  String get libraryCancelDownload => 'בטל הורדה';

  @override
  String get libraryCancelQuestion => 'לבטל את ההורדה הזו?';

  @override
  String libraryCancelBody(String size) {
    return 'מה שכבר הורד יימחק ($size).';
  }

  @override
  String get libraryDownloadFailed => 'ההורדה נכשלה';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'לא ניתן להתחיל $count הורדות. כדאי לנסות שוב.',
      one: 'לא ניתן להתחיל את ההורדה. כדאי לנסות שוב.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'ההורדה תתחיל כשהורדה אחרת תסתיים.';

  @override
  String get libraryWaits => 'ההורדה תמשיך מעצמה.';

  @override
  String get libraryWaitsNetwork => 'אין חיבור. ההורדה תמשיך מעצמה.';

  @override
  String get libraryWaitsBusy => 'האתר עמוס. ההורדה תמשיך מעצמה.';

  @override
  String get libraryOnlyWhileOpen => 'ההורדה פועלת רק כש-SkyStream פתוחה.';

  @override
  String get libraryReasonTooLarge => 'הכונן הזה לא תומך בקבצים מעל 4 GB';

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
    return '$hours שע\' $minutes דק\'';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes דק\'';
  }

  @override
  String get libraryTimeSoon => 'פחות מדקה';

  @override
  String get libraryPauseAll => 'השהה הכל';

  @override
  String get libraryResumeAll => 'המשך הכל';

  @override
  String get libraryDownloadAgain => 'הורד שוב';

  @override
  String get libraryWaitingNetwork => 'אין חיבור';

  @override
  String get libraryWaitingBusy => 'האתר עמוס';

  @override
  String libraryTimeLeft(String time) {
    return 'עוד $time';
  }

  @override
  String get playerReasonUnsupported => 'המכשיר הזה לא מנגן מקורות מהסוג הזה';

  @override
  String get homePreviousSlide => 'השקופית הקודמת';

  @override
  String get homeNextSlide => 'השקופית הבאה';

  @override
  String get bookmarkAdded => 'נוסף לסימניות';

  @override
  String syncedRemoved(String title) {
    return 'הוסר מ-Trakt: $title';
  }

  @override
  String get exploreSource => 'מה להציג';

  @override
  String get exploreSourceMovies => 'סרטים וסדרות';

  @override
  String get exploreSourceMoviesFrom => 'סרטים וסדרות מ-TMDB';

  @override
  String get exploreSourceAnimeFrom => 'אנימה מ-AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'מוצג כאן: $source';
  }

  @override
  String get exploreFilterOn => 'מסנן פעיל';

  @override
  String get searchProvidersNone => 'אין ספק מתאים';

  @override
  String get homeRefresh => 'רענן';

  @override
  String get exploreHeroFailed => 'לא ניתן לטעון את הכותרים האלה';

  @override
  String get exploreNothingMatches => 'שום דבר לא מתאים למסננים האלה';

  @override
  String get exploreNothingHere => 'אין כאן כלום כרגע';

  @override
  String get settingsGroupAccounts => 'חשבונות ורשת';

  @override
  String get settingsLinkElsewhere => 'פתח את הכתובת הזו בטלפון או במחשב';

  @override
  String get settingsLinkNotOpened => 'לא ניתן לפתוח את הכתובת הזו';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'פרק $number';
  }

  @override
  String get titleEpisodeNoName => 'פרק';

  @override
  String titleEpisodesInRange(String range) {
    return 'פרקים $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'דירוג $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count דקות',
      two: 'שתי דקות',
      one: 'דקה אחת',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'נותרו $count דקות',
      two: 'נותרו שתי דקות',
      one: 'נותרה דקה אחת',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player לא מותקן, ולכן הנגן המובנה ניגן את זה.';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player לא הצליח לפתוח את זה, ולכן הנגן המובנה ניגן במקומו.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return 'ייתכן ש-$player לא ינגן את זה.';
  }

  @override
  String get sourcesRefresh => 'רענן';

  @override
  String get sourcesDetails => 'פרטים';

  @override
  String get sourcesDetailsHide => 'הסתר';

  @override
  String sourcesStatusAddons(int count) {
    return 'מצב התוספים · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'הסקרייפרים של Nuvio · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'תוספים וסקרייפרים · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'מזהים שנוסו: $ids';
  }

  @override
  String get sourcesCopy => 'העתק';

  @override
  String get sourcesCopied => 'האבחון הועתק';

  @override
  String get sourcesWhy => 'למה?';

  @override
  String get sourcesNoLink => 'למקור הזה אין קישור שמיש.';

  @override
  String sourcesOpenFailed(String name) {
    return 'לא ניתן לפתוח את $name.';
  }

  @override
  String get seasonSpecials => 'פרקים מיוחדים';

  @override
  String get libraryNoticeRunning => 'מוריד';

  @override
  String get libraryNoticeFinished => 'ההורדה הושלמה';

  @override
  String get libraryNoticeStopped =>
      'ההורדה נעצרה. צריך לפתוח את SkyStream כדי להמשיך.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'צפייה משותפת';

  @override
  String get partyStart => 'התחל צפייה משותפת';

  @override
  String get partyAbout =>
      'כולם מנגנים מההרחבות שלהם. הרגע בסרט, ההשהיה והצ\'אט משותפים.';

  @override
  String get partyCode => 'קוד להצטרפות';

  @override
  String get partyShare => 'שתף';

  @override
  String partyInvitation(String title, String code) {
    return 'רוצה לראות איתי את $title ב-SkyStream? פותחים את ההגדרות, בוחרים \"הצטרפות עם קוד\" ומקלידים $code.';
  }

  @override
  String get partyHere => 'כאן עכשיו';

  @override
  String get partyInvite => 'הזמנה';

  @override
  String get partyChat => 'צ\'אט';

  @override
  String partyYou(String name) {
    return '$name (אני)';
  }

  @override
  String get partyGuest => 'אורח';

  @override
  String get partyHost => 'מארח';

  @override
  String get partyReady => 'המקור מוכן';

  @override
  String get partyLooking => 'בחיפוש מקור';

  @override
  String get partyNoSource => 'לא נמצא מקור';

  @override
  String get partyAway => 'לא ליד המסך';

  @override
  String get partyTogether => 'מתחילים ביחד';

  @override
  String get partyHostStarts => 'הסרט יתחיל כשהמארח יפעיל אותו.';

  @override
  String get partyComeBack => 'חזרה לסרט';

  @override
  String get partyMissing =>
      'הסרט לא נמצא באף אחת מההרחבות שלך. אפשר לבחור מקור ידנית, והסרט ימשיך מאותו מקום כמו אצל כולם.';

  @override
  String get partyByHand =>
      'צריך לבחור מקור, והסרט ימשיך מאותו מקום כמו אצל כולם.';

  @override
  String get partyEveryone => 'כולם יכולים להשהות';

  @override
  String get partyLeave => 'צא מהצפייה המשותפת';

  @override
  String get partyName => 'השם שלך';

  @override
  String get partyJoin => 'הצטרפות עם קוד';

  @override
  String get partyJoinLine => 'צפייה ביחד עם מי שהתחיל צפייה משותפת';

  @override
  String get partyJoinNow => 'הצטרף';

  @override
  String get partyCodeWrong => 'בקוד יש שמונה תווים, אותיות ומספרים.';

  @override
  String get partyConnecting => 'מתחבר…';

  @override
  String get partyAgain => 'מתחבר שוב…';

  @override
  String get partyNotThere =>
      'אין צפייה משותפת עם הקוד הזה. ייתכן שהיא הסתיימה.';

  @override
  String get partyFull => 'הצפייה המשותפת הזו מלאה.';

  @override
  String get partyTooMany => 'יותר מדי ניסיונות. כדאי לנסות שוב בעוד שעה.';

  @override
  String get partyClosed =>
      'צפייה משותפת לא זמינה כרגע. כדאי לנסות שוב מאוחר יותר.';

  @override
  String get partyOffline =>
      'לא ניתן להגיע לצפייה המשותפת. כדאי לבדוק את החיבור.';

  @override
  String get partyOver => 'הצפייה המשותפת הסתיימה.';

  @override
  String get partyMessage => 'הודעה';

  @override
  String get partySend => 'שלח';

  @override
  String get partyNoMessages => 'עדיין אין הודעות';

  @override
  String partyPaused(String name) {
    return 'השהיה לכולם: $name';
  }

  @override
  String get partyYouPaused => 'השהית לכולם';

  @override
  String partyWaitingFor(String name) {
    return 'ממתינים ל-$name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ממתינים ל-$count אנשים',
      one: 'ממתינים לאדם אחד',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count אנשים כאן',
      two: 'שני אנשים כאן',
      one: 'אדם אחד כאן',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'רק המארח יכול להשהות';

  @override
  String get partyOnlyHostJumps => 'רק המארח יכול להריץ קדימה או אחורה';

  @override
  String get partyOnlyHostPicks => 'רק המארח יכול לבחור מה מתנגן';

  @override
  String get partyGoesOn => 'נשארת בצפייה המשותפת.';

  @override
  String partySwitch(String title) {
    return 'עבור ל-$title';
  }

  @override
  String get partyNoSwitch => 'לא ניתן לבחור סרט אחר כרגע.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'אפשרויות, כתוביות: $track';
  }

  @override
  String get playerSeekBar => 'ציר הזמן';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count שעות',
      two: 'שעתיים',
      one: 'שעה אחת',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count דקות',
      two: 'שתי דקות',
      one: 'דקה אחת',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count שניות',
      two: 'שתי שניות',
      one: 'שנייה אחת',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time מתוך $length';
  }

  @override
  String get playerShowControls => 'הצג פקדים';

  @override
  String get playerNextEpisode => 'הפרק הבא';

  @override
  String playerNextEpisodeIn(int count) {
    return 'הפרק הבא בעוד $count שנ\'';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'מתחיל מעצמו בעוד $count שניות';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'מדלג על $count פרקי פילר',
      two: 'מדלג על $count פרקי פילר',
      one: 'מדלג על פרקי פילר: $count',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'לא ניתן לשמור את זה.';

  @override
  String get settingsPlayerLine => 'מחוות, הפעלה, איכות, כפתורים';

  @override
  String get settingsPlayerGestures => 'מחוות מגע';

  @override
  String get settingsPlayerPlayback => 'הפעלה';

  @override
  String get settingsPlayerControls => 'פקדים';

  @override
  String get settingsMaximumVolume => 'עוצמת שמע מרבית';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · חזק יותר מהמקור';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · ללא הגברה';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'מעל 100% הנגן מגביר את הצליל מעבר לעוצמה שבה הוקלט. סרטים שקטים יישמעו חזק יותר, אבל בסרטים רועשים הצליל עלול להתעוות.';

  @override
  String get settingsQualityFilter => 'מצב סינון לפי איכות';

  @override
  String get settingsQualityFilterAll => 'הצג הכל (מיון בלבד)';

  @override
  String get settingsQualityFilterAllLine =>
      'המקורות ממוינים לפי העדפת האיכות שלך, אבל שום מקור לא מוסתר.';

  @override
  String get settingsQualityFilterHideBelow => 'הסתר מקורות מתחת להעדפה';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'מוצגים רק מקורות באיכות המועדפת או מעליה. אם אין כאלה, מוצגים כל המקורות.';

  @override
  String get settingsQualityFilterHideAbove => 'הסתר מקורות מעל ההעדפה';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'מוצגים רק מקורות באיכות המועדפת או מתחתיה (חיסכון בנתונים). אם אין כאלה, מוצגים כל המקורות.';

  @override
  String get settingsQualityFilterNote =>
      'העדפת האיכות (Wi-Fi / נתונים ניידים) קובעת את הסף של המסנן הזה.';

  @override
  String get settingsSubtitlesLine => 'ברירת מחדל, גודל, צבע, מיקום';

  @override
  String get settingsSubtitlesAppearance => 'מראה';

  @override
  String get settingsSubtitlesPreview => 'תצוגה מקדימה של הכתוביות';

  @override
  String get settingsNetworkLine => 'DNS מעל HTTPS, פרוקסי GitHub';

  @override
  String get settingsDnsLine =>
      'כתובות של אתרים מאותרות בחיבור מוצפן, בכל האפליקציה ובהרחבות שלה.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · לא עונה, ולכן נעשה שימוש ב-DNS של המכשיר';
  }

  @override
  String get settingsDnsAddressNeeded => 'הזן כתובת שמתחילה ב-https';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host לא עונה.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host עונה, אבל לא כשרת DNS מעל HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host מסרב לענות לאפליקציה הזו.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · חוסם פרסומות';
  }

  @override
  String get settingsSaveAnyway => 'שמור בכל זאת';

  @override
  String get libraryFolder => 'מיקום ההורדות';

  @override
  String get libraryFolderUsual => 'תיקיית ההורדות של המכשיר';

  @override
  String get libraryFolderOther => 'תיקייה אחרת';

  @override
  String get libraryFolderOtherHint => 'בכרטיס, בכונן או במקום אחר';

  @override
  String get libraryFolderNote =>
      'הסרטונים נשמרים שם בתיקייה בשם Skystream. מה שכבר הורדת נשאר במקומו.';

  @override
  String get libraryFolderTrying => 'בודק אם האפליקציה יכולה לשמור שם…';

  @override
  String get libraryFolderFull => 'לא נשאר מקום בתיקייה הזו.';

  @override
  String get libraryFolderNotAllowed =>
      'לאפליקציה אין הרשאה לשמור שם. אפשר לשנות את זה בהגדרות המכשיר.';

  @override
  String get libraryFolderUnwritable =>
      'האפליקציה לא יכולה לשמור בתיקייה הזו. צריך לבחור תיקייה אחרת.';

  @override
  String get libraryFolderGone =>
      'אי אפשר להגיע לתיקייה הזו. האם הכונן או הכרטיס עדיין מחוברים?';

  @override
  String get libraryFolderNoWindow => 'במכשיר הזה אין דרך לבחור תיקייה.';

  @override
  String get libraryParallel => 'הורדות במקביל';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count בכל פעם',
      one: 'אחת בכל פעם',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'חיבורים לכל הורדה';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count חיבורים',
      one: 'חיבור אחד',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'יותר חיבורים יכולים להאיץ את ההורדה. יש אתרים שמאפשרים רק אחד.';

  @override
  String get searchMoviesAndShows => 'סרטים וסדרות';

  @override
  String searchIn(String what) {
    return 'חיפוש בתוך: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ספקים',
      one: 'ספק אחד',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ענו',
      one: 'אחד ענה',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'כולם ענו',
      one: 'ענה',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count נכשלו',
      one: 'אחד נכשל',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ממתינים לאימות',
      one: 'אחד ממתין לאימות',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'מחפש…';

  @override
  String get searchOneSiteCheck => 'ממתין לאימות באתר';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count תוצאות עד עכשיו',
      one: 'תוצאה אחת עד עכשיו',
    );
    return '$_temp0';
  }

  @override
  String get gridAddonGone => 'התוסף הזה מושבת או כבר לא מותקן';

  @override
  String get gridManageAddons => 'נהל תוספים';

  @override
  String get exploreSourceStremioFrom => 'קטלוגים מהתוספים שלך';

  @override
  String get exploreStremio => 'גילוי Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count תוספים',
      one: 'תוסף אחד',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count קטלוגים',
      one: 'קטלוג אחד',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'לאף אחד מהתוספים שלך אין עדיין מקורות. כדי לנגן משהו צריך להתקין תוסף שיש לו.';

  @override
  String get exploreNoAddons => 'אין תוספים עדיין';

  @override
  String get exploreNoAddonsHint =>
      'התקן את Cinemeta בשביל קטלוגים, ואחר כך תוסף שיש לו מקורות.';

  @override
  String get exploreNoCatalogs => 'אין קטלוגים להצגה';

  @override
  String get exploreNoCatalogsHint =>
      'לאף אחד מהתוספים שלך אין קטלוג. ל-Cinemeta יש.';

  @override
  String get exploreCatalogsEmpty => 'הקטלוגים שלך ריקים כרגע';

  @override
  String get exploreSearchNone => 'לא נמצאו תוצאות';

  @override
  String get exploreSearchNoneHint => 'כדאי לנסות כותר אחר, או לבדוק את האיות.';

  @override
  String homeCheckRunning(String site) {
    return 'עובר אימות ב-$site אוטומטית…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'אי אפשר להריץ קדימה במקור הזה. הוא מתנגן רק מההתחלה.';

  @override
  String get playerMinuteMissing => 'בסרטון הזה חסרה בערך דקה.';

  @override
  String get playerSubtitlesNotLoaded => 'לא ניתן לטעון את הכתוביות האלה.';

  @override
  String get playerAudioNotPlayable => 'לא ניתן לנגן את רצועת השמע הזו.';

  @override
  String get playerReasonUndecodable =>
      'המכשיר הזה לא יכול לנגן את פורמט הווידאו הזה';

  @override
  String get settingsDefaultPlayerNote =>
      'נגן אחר צריך להיות מותקן מראש. מה שצפית בו שם לא נוסף להיסטוריה שלך.';

  @override
  String get settingsLinkQrCode => 'קוד QR לכתובת הזו';

  @override
  String get accountSubtitleServices => 'שירותי כתוביות';

  @override
  String get accountBuiltIn => 'עובד בלי חשבון';

  @override
  String get accountOwnKey => 'מפתח API משלך';

  @override
  String get accountKeySaved => 'מפתח ה-API נשמר';

  @override
  String get accountNotSet => 'לא הוגדר';

  @override
  String accountSignedInAs(String name) {
    return 'התחברת בתור $name';
  }

  @override
  String accountSetUp(String service) {
    return '$service מוגדר.';
  }

  @override
  String get accountKeyOptional => 'מפתח API (לא חובה)';

  @override
  String get accountKeyNeeded => 'הזן את מפתח ה-API שלך.';

  @override
  String get accountBothOrNeither =>
      'צריך למלא גם שם וגם סיסמה, או להשאיר את שניהם ריקים.';

  @override
  String get accountShowPassword => 'הצג סיסמה';

  @override
  String get accountCreate => 'צור חשבון';

  @override
  String get accountGetKey => 'קבל מפתח';

  @override
  String get accountSubDlFetch =>
      'אפשר גם להתחבר, והמפתח יתקבל מעצמו. הסיסמה שלך לא נשמרת.';

  @override
  String accountKeyUnknown(String service) {
    return '$service לא מזהה את המפתח הזה. כדאי להעתיק אותו שוב מהחשבון שלך.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service דחה את השם או את הסיסמה.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'בחשבון $service הזה אין עדיין מפתח. אפשר ליצור אחד באתר שלו.';
  }

  @override
  String accountNoAnswer(String service) {
    return 'לא ניתן להגיע אל $service. כדאי לבדוק את החיבור.';
  }

  @override
  String accountPause(String service) {
    return '$service מבקש הפסקה. כדאי לנסות שוב מאוחר יותר.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service מבקש הפסקה. כדאי לנסות שוב בעוד $minutes דקות.',
      two: '$service מבקש הפסקה. כדאי לנסות שוב בעוד שתי דקות.',
      one: '$service מבקש הפסקה. כדאי לנסות שוב בעוד דקה.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service ענה בדף אינטרנט במקום בנתונים. אולי הרשת שלך או אימות נגד בוטים חוסמים אותו. כדאי לנסות רשת אחרת.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service ענה בדף אינטרנט במקום בנתונים. אולי הרשת שלך או אימות נגד בוטים חוסמים אותו. כדאי לנסות רשת אחרת, או להפעיל DNS מעל HTTPS תחת הגדרות › רשת.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service שלח תשובה ש-SkyStream לא מבינה.';
  }

  @override
  String get accountUnprotected =>
      'האחסון המוגן של המחשב הזה לא מקבל את פרטי ההתחברות של SkyStream. הם נשמרים בקובץ ההגדרות של האפליקציה, שתוכנות אחרות יכולות לקרוא.';

  @override
  String get settingsIntegrations => 'שילובים ומטא-נתונים';

  @override
  String get settingsIntegrationsLine => 'מפתח TMDB, כפתורי דילוג';

  @override
  String get settingsMetadata => 'מטא-נתונים';

  @override
  String get settingsSkipping => 'כפתורי דילוג';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine => 'מוצא את הפתיח והסיום של אנימה · בטא';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'מוצא את הפתיח של סדרות · בטא';

  @override
  String get accountTmdbKey => 'מפתח API של TMDB';

  @override
  String get accountTmdbNuvio => 'בשימוש: המפתח של Nuvio';

  @override
  String get accountTmdbMissing =>
      'לא הוגדר. הוא דרוש ללשונית \"חקירה\" ולפוסטרים.';

  @override
  String get accountTmdbHelp =>
      'הסרטים והסדרות בלשונית \"חקירה\", הפוסטרים והתיאורים מגיעים מ-TMDB. מפתח משלך הוא בחינם.';

  @override
  String get accountTmdbLongToken =>
      'זה אסימון הגישה הארוך של TMDB. צריך להעתיק במקומו את מפתח ה-API הקצר יותר.';

  @override
  String get accountTmdbEnter => 'הזן מפתח TMDB';

  @override
  String get accountNuvioTmdbKey => 'הסר את מפתח ה-TMDB של Nuvio';

  @override
  String get accountNuvioTmdbKeyLine => 'נשמר בעבר בשביל הפלאגינים של Nuvio';

  @override
  String get accountNuvioTmdbRemove => 'להסיר את מפתח ה-TMDB של Nuvio?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'הפלאגינים של Nuvio ישתמשו אז באותו מפתח כמו שאר האפליקציה.';

  @override
  String accountSignInEnded(String service) {
    return 'ההתחברות שלך ל-$service פגה.';
  }

  @override
  String get accountSignInAgain => 'אפשר להתחבר שוב תחת הגדרות › חשבונות.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'מעקב צפייה';

  @override
  String get accountSectionLine => 'כתוביות, מעקב צפייה, Debrid ועוד';

  @override
  String get accountConnected => 'מחובר';

  @override
  String get accountNotConnected => 'לא מחובר';

  @override
  String get accountEnded => 'ההתחברות פגה. צריך להתחבר שוב.';

  @override
  String get accountStuck =>
      'SkyStream לא יכולה לקרוא את פרטי ההתחברות האלה. כדאי לנסות שוב, או להתחבר מחדש.';

  @override
  String get accountStuckKeyring =>
      'SkyStream לא יכולה לקרוא את פרטי ההתחברות האלה. צריך לפתוח את צרור המפתחות, או להתחבר מחדש.';

  @override
  String accountConnect(String service) {
    return 'חיבור ל-$service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'צריך לפתוח את הדף של $service ולאשר שם את SkyStream. הקוד ימולא מעצמו.';
  }

  @override
  String get accountCodeHelpScan => 'אפשר גם לסרוק את קוד ה-QR בטלפון.';

  @override
  String get accountCodeHelpTv =>
      'אפשר לסרוק את קוד ה-QR בטלפון, או להיכנס לכתובת בכל מכשיר ולהקליד את הקוד. אחר כך צריך לאשר שם את SkyStream.';

  @override
  String accountCodeOpen(String site) {
    return 'פתח את $site';
  }

  @override
  String get accountCodeCopy => 'העתק קוד';

  @override
  String get accountCodeAsking => 'מבקש קוד…';

  @override
  String accountCodeWaiting(String service) {
    return 'ממתין ל-$service…';
  }

  @override
  String accountCodeTrying(String service) {
    return 'לא ניתן להגיע אל $service. מנסה שוב…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'לא נפתח דפדפן. אפשר להיכנס אל $address בכל מכשיר ולהקליד את הקוד.';
  }

  @override
  String get accountCodeExpired => 'תוקף הקוד פג.';

  @override
  String get accountCodeNew => 'קבל קוד חדש';

  @override
  String accountDeclined(String service) {
    return 'סירבת לבקשה ב-$service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service נתן הרשאת קריאה בלבד, ולכן אי אפשר היה לשלוח כלום. צריך לאשר ל-SkyStream גם לכתוב.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service לא מקבל את הגרסה הזו של SkyStream. אולי עדכון יעזור.';
  }

  @override
  String get accountNotKept =>
      'המכשיר הזה לא הצליח לשמור את פרטי ההתחברות, ולכן השירות לא מחובר.';

  @override
  String get accountNoOwnBrowser => 'הדפדפן של SkyStream לא נפתח.';

  @override
  String get accountNoOwnBrowserWindows =>
      'הדפדפן של SkyStream לא נפתח. ב-Windows 10 הוא דורש את WebView2 Runtime של Microsoft.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'לא ניתן לחבר את $service';
  }

  @override
  String accountIsConnected(String service) {
    return '$service מחובר.';
  }

  @override
  String get accountDisconnect => 'נתק';

  @override
  String accountDisconnectAsk(String service) {
    return 'לנתק את $service?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'מה שצפית בו נשאר ב-$service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count צפיות שלך עדיין לא נשלחו ויאבדו.',
      one: 'צפייה אחת שלך עדיין לא נשלחה ותאבד.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'ההתחברות שלך ל-$service פגה';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream לא יכולה לקרוא את פרטי ההתחברות ל-$service';
  }

  @override
  String accountRenewBody(String service) {
    return 'צריך להתחבר שוב כדי להמשיך לסנכרן את הצפייה שלך. גם אחרי ניתוק, מה שצפית בו נשאר ב-$service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count צפיות שלך עדיין לא נשלחו. בניתוק הן יאבדו.',
      one: 'צפייה אחת שלך עדיין לא נשלחה. בניתוק היא תאבד.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'התחבר שוב';

  @override
  String get playerTooHeavy => 'הסרטון הזה כבד מדי למכשיר הזה.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'הסרטון הזה כבד מדי למכשיר הזה. קל יותר: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'החיבור לא מאובטח, כדאי לבדוק את התאריך והשעה במכשיר';

  @override
  String get playerReasonLinkGone => 'הקישור כבר לא עובד';

  @override
  String get playerPanelSourceSoftware => 'הפענוח נעשה בתוכנה';

  @override
  String get playerPanelSourceChecked => 'עבר אימות באתר';

  @override
  String get playerPanelAudioUnread => 'לא ניתן לקרוא את רצועות השמע';

  @override
  String get playerPanelAudioDelayKept => 'נשמר עבור הכותר הזה';

  @override
  String get playerPanelTrackForced => 'כפויות';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'פרשנות קולית';

  @override
  String get playerPanelSubtitleFailed => 'הטעינה נכשלה · נסה שוב';

  @override
  String get playerPanelSubtitleUnread => 'לא ניתן לקרוא את הכתוביות';

  @override
  String get playerPanelSubtitleNoEpisode => 'הפרק הזה לא נמצא בקובץ';

  @override
  String get playerPanelSubtitleNoPicker =>
      'במכשיר הזה אין אפליקציה לבחירת קבצים';

  @override
  String get playerPanelSubtitleSecond => 'כתובית שנייה';

  @override
  String get playerSearchAllLanguages => 'כל השפות';

  @override
  String get playerStyleStyled => 'כתוביות מעוצבות';

  @override
  String get playerStyleAsMade => 'כמו במקור';

  @override
  String get playerStyleMine => 'הסגנון שלי';

  @override
  String get playerStatsEngine => 'מנוע';

  @override
  String get playerStatsPicture => 'תמונה';

  @override
  String get playerStatsVideo => 'וידאו';

  @override
  String get playerStatsHardware => 'חומרה';

  @override
  String get playerStatsSoftware => 'תוכנה';

  @override
  String get playerStatsBuffer => 'טעינה מראש';

  @override
  String get playerStatsDropped => 'פריימים שאבדו';

  @override
  String get playerStatsRow => 'סטטיסטיקת הפעלה';

  @override
  String get playerStatsRowLine =>
      'מפענח, קצב סיביות, טעינה מראש ופריימים שאבדו מוצגים על גבי הסרט';

  @override
  String get playerSeekPicturesRow => 'תמונות על ציר הזמן';

  @override
  String get playerSubtitleLanguageAuto =>
      'שפת האפליקציה, או אנגלית אם אין כתוביות בשפה הזו';

  @override
  String playerStartupTrying(String source) {
    return 'מנסה את $source';
  }

  @override
  String get playerStartupChecking => 'בודק את המקורות…';

  @override
  String get playerStartupHeld => 'בחר מקור';

  @override
  String get playerStartupChooseFile => 'בחר קובץ';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count קבצים',
      one: 'קובץ אחד',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'נסה שוב';

  @override
  String get playerStartupElsewhere => 'פתח בנגן אחר';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'פתח ב-$player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player לא יכול לשלוח $headers, שאולי נחוצים למקור הזה.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player יתחיל מההתחלה.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player לא נמצא במכשיר הזה.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player לא פתח את הקישור.';
  }

  @override
  String get nuvioSearchForStreams => 'חפש מקורות';

  @override
  String get stremioSearchAddons => 'חפש בתוספי Stremio';

  @override
  String sourcesDebridSending(String service) {
    return 'שולח קישור מגנט ל-$service…';
  }

  @override
  String get sourcesDebridReading => 'קורא את תוכן הטורנט…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: מכין…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: מוריד $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'יוצר קישור ישיר…';

  @override
  String get titleForgetFailed => 'לא ניתן להסיר את הכותר הזה מההיסטוריה';

  @override
  String get titleStillLoading => 'עדיין בטעינה. הפעם זה לוקח יותר זמן מהרגיל.';

  @override
  String get titleOpening => 'פותח…';

  @override
  String get titleBookmarked => 'בסימניות';

  @override
  String get titleNameCopied => 'הועתק ללוח';

  @override
  String titleRuntimeShort(int count) {
    return '$count דק\'';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours שע\'';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours שע\' $minutes דק\'';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'פרק $number בעונה $season';
  }

  @override
  String get titleNextEpisode => 'הפרק הבא';

  @override
  String titleAirsIn(String episode) {
    return '$episode ישודר בעוד';
  }

  @override
  String get titleAiringNow => 'משודר עכשיו';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days ימים',
      two: 'יומיים',
      one: 'יום אחד',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours שע\'';
  }

  @override
  String get titleSortAscending => 'מיון פרקים, סדר עולה';

  @override
  String get titleSortDescending => 'מיון פרקים, סדר יורד';

  @override
  String titleSpokenRange(int from, int to) {
    return 'פרקים $from עד $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, שנה טווח';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label פרק מיוחד $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'פרק מיוחד $episode';
  }

  @override
  String get titleMarkWatched => 'סמן כנצפה';

  @override
  String get titleMarkUnwatched => 'סמן כלא נצפה';

  @override
  String get titleMarkUpTo => 'סמן כנצפה, כולל כל הקודמים';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString פרקים סומנו כנצפו',
      one: 'פרק אחד סומן כנצפה',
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
      other: '$countString פרקים סומנו כלא נצפו',
      one: 'פרק אחד סומן כלא נצפה',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'בטל: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. אפשר לבטל בכפתור שמעל הפרקים.';
  }

  @override
  String get titleMarksUndone => 'בוטל';

  @override
  String get titleUndoFailed => 'לא ניתן לבטל. כדאי לנסות שוב.';

  @override
  String titleMarkNoSeason(String season) {
    return 'לא ניתן לטעון את $season. שום דבר לא סומן.';
  }

  @override
  String get titleMarksNotSaved => 'לא ניתן לשמור. שום דבר לא סומן.';

  @override
  String titleLoadingSeason(String season) {
    return 'טוען את $season…';
  }

  @override
  String get titleSelectEpisodes => 'בחר פרקים';

  @override
  String get titleSelectThis => 'בחר';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'נבחרו: $countString';
  }

  @override
  String get titleSelectAll => 'בחר הכל';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'כל ה-$countString';
  }

  @override
  String get titleSelectSeasons => 'כל העונות';

  @override
  String get titleStopSelecting => 'סיום הבחירה';

  @override
  String get titleUnwatched => 'לא נצפה';

  @override
  String titleSelectNoSeason(String season) {
    return 'לא ניתן לטעון את $season. לא נבחר שום דבר נוסף.';
  }

  @override
  String get titleFiller => 'פילר';

  @override
  String get titleRecap => 'פרק סיכום';

  @override
  String get titleSkipFiller => 'דלג על פרקי פילר';

  @override
  String get titleSkipFillerLine => 'פרקי פילר וסיכום';

  @override
  String get titleCast => 'שחקנים';

  @override
  String titleCastVoice(String name) {
    return 'קול: $name';
  }

  @override
  String get titleTrailers => 'טריילרים ותוספות';

  @override
  String get titleTrailer => 'טריילר';

  @override
  String titleTrailerNumber(int number) {
    return 'טריילר $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked ספקים',
      one: 'ספק אחד',
    );
    return '$having מתוך $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'החיפוש נעשה ב-$count ספקים',
      one: 'החיפוש נעשה בספק אחד',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ספקים לא ענו',
      one: 'ספק אחד לא ענה',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'מחפש בספקים שלך';

  @override
  String get titleMoreLikeThis => 'כותרים דומים';

  @override
  String get nuvioChooseEpisode => 'בחר פרק';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count סקרייפרים',
      one: 'סקרייפר אחד',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'חפש בתוספים: ע$season פ$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count תוספים',
      one: 'תוסף אחד',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count מקורות',
      one: 'מקור אחד',
    );
    return '$_temp0, ועוד $others שאי אפשר לשמור';
  }

  @override
  String get titleTorrentsStay => 'במכשיר הזה טורנטים מתנגנים בנגן המובנה.';

  @override
  String titleTorrentRefused(String player) {
    return 'המערכת לא אפשרה ל-SkyStream לפעול ברקע לצד $player, ולכן זה נפתח בנגן המובנה.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'בטורנט הזה יש כמה סרטונים, ו-$player לא יכול לשאול איזה מהם לנגן, ולכן הוא נפתח בנגן המובנה.';
  }

  @override
  String get sourcesByHand => 'חיפוש ידני';

  @override
  String get sourcesByHandHelp =>
      'הקלד שם או מזהה TMDB. החיפוש החדש הוא רק בסקרייפרים של Nuvio.';

  @override
  String get sourcesByHandField => 'שם או מזהה TMDB';

  @override
  String get sourcesByHandNeedsKey =>
      'בלי מפתח TMDB רק מזהה עובד, למשל tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'מזהה IMDb דורש מפתח TMDB. מזהה TMDB עובד בלעדיו.';

  @override
  String get sourcesByHandIsFilm => 'הכתובת הזו היא של סרט, וכאן מדובר בסדרה.';

  @override
  String get sourcesByHandIsSeries =>
      'הכתובת הזו היא של סדרה, וכאן מדובר בסרט.';

  @override
  String get sourcesByHandFailed => 'לא ניתן להגיע ל-TMDB. מזהה יעבוד בכל זאת.';

  @override
  String sourcesByHandId(String id) {
    return 'מזהה TMDB $id';
  }

  @override
  String get sourcesByHandReset => 'איפוס';

  @override
  String sourcesSearchingFor(String title) {
    return 'מחפש: $title';
  }

  @override
  String get titleFindStreams => 'עבור למקורות';

  @override
  String get titleDirectLinks => 'עוד מקורות';

  @override
  String get titleDirectFromScrapers =>
      'מקורות שנמצאו לפי מזהה TMDB, הטוב ביותר ראשון.';

  @override
  String get titleDirectFromAddons => 'מהתוספים שלך, הטוב ביותר ראשון.';

  @override
  String get titleDirectFromBoth =>
      'מהתוספים ומהסקרייפרים שלך, הטוב ביותר ראשון.';

  @override
  String get titleStreamsFromAddons => 'מקורות מהתוספים הפעילים שלך';

  @override
  String get titleNoAddonHasIt => 'לאף אחד מהתוספים שלך אין מקורות לכותר הזה.';

  @override
  String get titleNoDirectNotLinked =>
      'האנימה הזו לא מקושרת ל-TMDB, ולכן אי אפשר למצוא לה עוד מקורות.';

  @override
  String get titleNoDirectNeedsKey =>
      'לאפליקציה אין מפתח TMDB, ולכן אי אפשר למצוא עוד מקורות.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB דחה את המפתח, ולכן אי אפשר למצוא עוד מקורות.';

  @override
  String get titleNoDirectUnreachable =>
      'לא ניתן להגיע ל-TMDB, ולכן אי אפשר למצוא עוד מקורות.';

  @override
  String get titleDetailRelease => 'מועד יציאה';

  @override
  String get titleDetailAwards => 'פרסים';

  @override
  String get titleDetailAddon => 'תוסף';

  @override
  String get titleDetailImdbId => 'מזהה IMDb';

  @override
  String get titleStatusRumored => 'שמועה';

  @override
  String get titleStatusPlanned => 'בתכנון';

  @override
  String get titleStatusInProduction => 'בהפקה';

  @override
  String get titleStatusPostProduction => 'בפוסט-פרודקשן';

  @override
  String get titleStatusReleased => 'יצא';

  @override
  String get titleStatusReturning => 'סדרה ממשיכה';

  @override
  String get titleStatusEnded => 'הסתיימה';

  @override
  String get titleStatusPilot => 'פיילוט';

  @override
  String get titleStatusNotReleased => 'עדיין לא יצאה';

  @override
  String get titleStatusOnHiatus => 'בהפסקה';

  @override
  String titleCreditDirector(String names) {
    return 'בימוי: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'יצירה: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'תסריט: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names ועוד $count',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'ההורדה בתור';

  @override
  String get downloadIsStarting => 'ההורדה מתחילה';

  @override
  String downloadIsRunning(String percent) {
    return 'מוריד $percent';
  }

  @override
  String get downloadIsPaused => 'ההורדה מושהית';

  @override
  String get downloadIsWaiting => 'ההורדה ממתינה';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString אחוז';
  }

  @override
  String get titleDetailWriter => 'תסריט';

  @override
  String get titleProduction => 'הפקה';

  @override
  String titleTagline(String tagline) {
    return '\"$tagline\"';
  }

  @override
  String get titleSelectSource => 'בחר מקור';

  @override
  String get titleDownloadChecking => 'בודק…';

  @override
  String get titleDownloadSizeUnknown => 'גודל לא ידוע';

  @override
  String get titleDownloadToUsual => 'יישמר בתיקיית ההורדות שלך';

  @override
  String titleDownloadToFolder(String folder) {
    return 'יישמר בתיקייה $folder';
  }

  @override
  String get titleDownloadToApp => 'יישמר בקבצים של SkyStream';

  @override
  String get titleDownloadNone => 'אי אפשר לשמור אף אחד מהמקורות האלה.';

  @override
  String get titleDownloadBegun => 'ההורדה התחילה';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ואחריו עוד $countString פרקים, כל אחד ממקור דומה',
      one: 'ואחריו עוד פרק אחד, ממקור דומה',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'ראשון מתוך $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'מוריד $countString פרקים',
      one: 'מוריד פרק אחד',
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

    return 'רק $countString מתוך $totalString פרקים נוספו להורדות שלך.';
  }

  @override
  String get titleDownloadOpenSettings => 'הגדרות המכשיר';

  @override
  String get titleNoEpisodesNotLinked =>
      'האנימה הזו לא מקושרת ל-TMDB, ולכן אי אפשר להציג את הפרקים שלה.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'לאפליקציה אין מפתח TMDB, ולכן אי אפשר להציג את הפרקים.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB דחה את המפתח, ולכן אי אפשר להציג את הפרקים.';

  @override
  String get titleNoEpisodesUnreachable =>
      'לא ניתן להגיע ל-TMDB, ולכן אי אפשר להציג את הפרקים.';

  @override
  String get titleCopyOutOfReach =>
      'אי אפשר להגיע לעותק שהורדת. האם הכרטיס או הכונן מחוברים?';

  @override
  String get titleSelectEpisode => 'בחר פרק';

  @override
  String get playerReasonLinkNotRenewed =>
      'תוקף הקישור פג ולא ניתן היה לחדש אותו';

  @override
  String get extFilesMissing => 'הקבצים חסרים';

  @override
  String get extFaultEmpty => 'הזן כתובת או קוד';

  @override
  String get extFaultEmptyAddress => 'הזן כתובת';

  @override
  String get extFaultBadAddress => 'זו לא כתובת אינטרנט וגם לא קוד';

  @override
  String get extFaultNoAddress => 'זו לא כתובת אינטרנט';

  @override
  String get extFaultUnknownCode =>
      'לאף מאגר אין קוד כזה. כדאי לבדוק איך הוא כתוב.';

  @override
  String get extFaultCodeServiceBusy =>
      'השירות שמכיר את הקודים עמוס. כדאי לנסות שוב בעוד דקה, או להזין את הכתובת של המאגר עצמו.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'הכתובת הזו מציגה דף אינטרנט. כתובת של תוסף מובילה לקובץ, לרוב manifest.json.',
      'other': 'הכתובת הזו מציגה דף אינטרנט. כתובת של מאגר מובילה לקובץ, לרוב קובץ JSON (.json).',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'יש קובץ בכתובת הזו, אבל הוא לא תוסף',
      'other': 'יש קובץ בכתובת הזו, אבל הוא לא מאגר',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'הקובץ שלו פגום ואי אפשר לקרוא אותו. רק הבעלים שלו יכולים לתקן אותו.';

  @override
  String get extFaultChangedKind =>
      'הכתובת הזו מכילה עכשיו משהו אחר מבעבר. צריך להסיר אותה ואז להוסיף אותה שוב.';

  @override
  String get extFollowAgain =>
      'בכתובת הזו יש עכשיו מאגר אחד, לא רשימת מאגרים. הפסק לעקוב אחריה והוסף אותה שוב.';

  @override
  String get extFaultEmptyList => 'אין ברשימה שלו מה להתקין';

  @override
  String extFaultTooMany(String count) {
    return 'הרשימה שלו ארוכה מדי לאפליקציה הזו (לכל היותר $count)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'לא ניתן למצוא את $host. כדאי לבדוק את החיבור ואת הכתובת.',
      'other': 'לא ניתן למצוא את הכתובת הזו. כדאי לבדוק אותה ואת החיבור.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'לא ניתן להתחבר אל $host. כדאי לבדוק את החיבור, או לנסות מאוחר יותר.',
      'other': 'לא ניתן להתחבר. כדאי לבדוק את החיבור, או לנסות מאוחר יותר.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'התשובה מ-$host מתעכבת יותר מדי. כדאי לנסות שוב מאוחר יותר.',
      'other': 'התשובה מתעכבת יותר מדי. כדאי לנסות שוב מאוחר יותר.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'החיבור אל $host לא מאובטח. כדאי לבדוק את התאריך והשעה במכשיר.',
      'other': 'החיבור לא מאובטח. כדאי לבדוק את התאריך והשעה במכשיר.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason אם GitHub חסום אצלך, אפשר להפעיל את \"פרוקסי GitHub\".';
  }

  @override
  String get extFaultNotFound => 'אין כלום בכתובת הזו';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host מסרב לענות לאפליקציה הזו',
      'other': 'האתר מסרב לענות לאפליקציה הזו',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host מבקש הפסקה. כדאי לנסות שוב בעוד כמה דקות.',
      'other': 'האתר מבקש הפסקה. כדאי לנסות שוב בעוד כמה דקות.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'ל-$host יש תקלה כרגע (שגיאה $number). כדאי לנסות מאוחר יותר.',
      'other': 'לשרת יש תקלה כרגע (שגיאה $number). כדאי לנסות מאוחר יותר.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'הקובץ גדול מדי לטעינה (לכל היותר $size)';
  }

  @override
  String get extFaultNoRoom =>
      'המאגרים שלך גדולים מדי ביחד. צריך להסיר קודם אחד מהם.';

  @override
  String get extFaultBadDownload => 'הקובץ שהורד פגום';

  @override
  String get extFaultWrongPlugin =>
      'מה שהורד הוא הרחבה אחרת מזו שברשימה, ולכן היא לא הותקנה';

  @override
  String get extFaultNameClash => 'הרחבה מותקנת אחרת משתמשת באותו שם תיקייה';

  @override
  String get extFaultReservedName =>
      'השם הזה שייך לאפליקציה, ולכן אי אפשר להתקין';

  @override
  String get extFaultNoSpace => 'לא נשאר מקום במכשיר הזה';

  @override
  String get extFaultMemory => 'נדרש יותר זיכרון RAM ממה שהמכשיר הזה יכול לתת';

  @override
  String get extFaultHung =>
      'ההרחבה הפסיקה להגיב פעמיים. היא תקבל עוד ניסיון כשהאפליקציה תיפתח שוב.';

  @override
  String get extFaultLoadFailed => 'לא ניתן לטעון';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'לא ניתן לטעון: $words';
  }

  @override
  String get playerPipRowOn =>
      'הסרטון ממשיך בחלון קטן גם אחרי יציאה מהאפליקציה';

  @override
  String get playerPictureInPicture => 'תמונה בתוך תמונה';

  @override
  String get playerInPictureInPicture => 'מתנגן בתמונה בתוך תמונה';

  @override
  String get playerBringPictureBack => 'החזר את התמונה';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'עוד $time מתוך $length';
  }

  @override
  String get playerShowTimeLeft => 'הצגת הזמן שנותר';

  @override
  String get playerShowTimePlayed => 'הצגת הזמן שעבר';

  @override
  String get playerAutoplayNextTitle => 'נגן את הפרק הבא';

  @override
  String get playerAutoplayNextOn => 'הפרק הבא מתחיל מעצמו כשפרק מסתיים';

  @override
  String get playerAutoplayNextOff => 'הפרק הבא מוצע, ולא מתחיל מעצמו';

  @override
  String get settingsSkipFillerLine => 'מדלג על פרקי פילר וסיכום באנימה';

  @override
  String get playerBufferLength => 'משך הטעינה מראש';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'עד $minutes דק\'';
  }

  @override
  String get playerBufferLengthNote =>
      'טעינה מראש ארוכה יותר מגשרת על חיבור לא יציב. זיכרון ה-RAM קובע: ככל שהתמונה טובה יותר, נכנסות בו פחות דקות.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'עד $minutes דק\', ובסרטוני HLS עד 2 דק\'';
  }

  @override
  String get playerDecoder => 'מפענח';

  @override
  String get playerDecoderAutoLine => 'מה שמתאים למכשיר הזה';

  @override
  String get playerDecoderDeviceFirst => 'קודם המכשיר';

  @override
  String get playerDecoderDeviceFirstLine =>
      'האפליקציה מפענחת את מה שהמכשיר לא יכול';

  @override
  String get playerDecoderAppFirst => 'קודם האפליקציה';

  @override
  String get playerDecoderAppFirstLine =>
      'כדאי לנסות כשהתמונה משובשת. צורך יותר אנרגיה';

  @override
  String get playerDecoderDeviceOnly => 'רק המכשיר';

  @override
  String get playerDecoderDeviceOnlyLine => 'מה שהמכשיר לא יכול לפענח לא מתנגן';

  @override
  String get playerDecoderAppSound => 'תמונה מהמכשיר, צליל מהאפליקציה';

  @override
  String get playerDecoderAppSoundLine => 'כדאי לנסות כשהצליל חסר או נקטע';

  @override
  String get playerDecoderDeviceSound => 'תמונה מהמכשיר, צליל קודם מהמכשיר';

  @override
  String get playerDecoderDeviceSoundLine =>
      'האפליקציה מפענחת רק צליל שהמכשיר לא יכול';

  @override
  String get playerDecoderSwitchOn =>
      'כרטיס המסך מפענח את הסרטונים, וזה חוסך באנרגיה';

  @override
  String get playerDecoderSwitchOff =>
      'המעבד מפענח את הסרטונים. זה יכול לעזור כשהתמונה משובשת';

  @override
  String get playerNightMode => 'מצב לילה';

  @override
  String get playerNightModeLine => 'מגביר קולות שקטים ומחליש סצנות רועשות';

  @override
  String get playerNightModeNotHls =>
      'מגביר קולות שקטים ומחליש סצנות רועשות, אבל לא בסרטוני HLS';

  @override
  String get playerPassthrough => 'העברת שמע ישירה';

  @override
  String get playerPassthroughAutoLine =>
      'הטלוויזיה או הרסיבר מקבלים את הצליל המקורי, כמו Dolby, אם הם יכולים לנגן אותו';

  @override
  String get playerPassthroughOffLine =>
      'המכשיר הזה מפענח את הצליל. כדאי לנסות כשלא שומעים כלום';

  @override
  String get playerPassthroughNightMode => 'לא בשימוש כשמצב לילה פעיל';

  @override
  String get playerPassthroughAppSound =>
      'לא בשימוש כשהאפליקציה מפענחת את הצליל';

  @override
  String get playerAdvanced => 'מתקדם';

  @override
  String get playerToneMapping => 'מיפוי גוונים';

  @override
  String get playerToneMappingNote =>
      'איך סרטון HDR נראה במסך בלי HDR. כדאי לנסות אפשרות אחרת כשסרטים כהים או חיוורים מדי.';

  @override
  String get playerDeinterlace => 'ביטול שזירה';

  @override
  String get playerDeinterlaceNote =>
      'מסיר את הקווים הדקים שמופיעים בהקלטות טלוויזיה כשמשהו זז.';

  @override
  String get playerBackgroundAudio => 'המשך לנגן ברקע';

  @override
  String get playerBackgroundAudioLine =>
      'הסרטון ממשיך להישמע כשאפליקציה אחרת פתוחה או כשהמסך כבוי';

  @override
  String get settingsCrashNotice => 'SkyStream נסגרה באופן לא צפוי.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'אפשר לשמור דוח תחת $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'שתף דוח';

  @override
  String get settingsCrashNoticeSave => 'שמור דוח…';

  @override
  String get settingsResetAlso =>
      'ההורדות ופרטי ההתחברות שלך לשירותי מעקב הצפייה ול-Debrid נשארים. חשבונות הכתוביות ומפתחות ה-API שלך מוסרים מהאפליקציה.';

  @override
  String get settingsResetConfirm => 'איפוס';

  @override
  String get settingsResetClearing => 'מנקה…';

  @override
  String get settingsResetDone => 'ההגדרות, הסימניות וההיסטוריה נמחקו.';

  @override
  String get settingsResetRefused => 'לא ניתן לאפס. שום דבר לא השתנה.';

  @override
  String get settingsResetNeedsRoom => 'אולי נדרש קצת מקום פנוי.';

  @override
  String get settingsResetPartly => 'לא ניתן היה לנקות הכל.';

  @override
  String get settingsResetAgain =>
      'צריך להפעיל מחדש את SkyStream ולנסות שוב. אולי נדרש קצת מקום פנוי.';

  @override
  String get settingsFactoryStays =>
      'הורדות שהסתיימו נשארות במכשיר הזה, אבל SkyStream כבר לא תציג אותן. SkyStream נסגרת בסיום. אחרי פתיחה מחדש הכל מתחיל מהתחלה.';

  @override
  String get settingsFactorySure => 'ברור לי שאי אפשר לבטל את זה';

  @override
  String get settingsFactoryStopped =>
      'האיפוס נעצר. ייתכן שהורדות שלא הסתיימו נמחקו, וכל השאר נשאר כמו שהיה. צריך לפנות קצת מקום ולנסות שוב.';

  @override
  String get settingsFactoryDownloads => 'לא ניתן למחוק הורדות שלא הסתיימו.';

  @override
  String get settingsFactoryDownloadsOff =>
      'ההורדות יחזרו לעבוד אחרי הפעלה מחדש של SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'לא ניתן למחוק את פרטי ההתחברות שלך: אחסון הסיסמאות של המערכת נעול או לא עונה.';

  @override
  String get settingsFactoryRest => 'מחק את השאר';

  @override
  String get settingsFactoryRefused =>
      'Android לא אפשר ל-SkyStream למחוק את הנתונים שלה. אפשר למחוק אותם בדף האפליקציה בהגדרות של Android: אחסון, ואז ניקוי נתונים.';

  @override
  String get settingsFactoryOpenSettings => 'פתח את דף האפליקציה';

  @override
  String get settingsFactoryDone =>
      'זהו. אפשר לפתוח שוב את SkyStream ולהתחיל מהתחלה.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream עדיין לא הצליחה למחוק הכל. אולי אפליקציה אחרת מחזיקה קובץ פתוח.';

  @override
  String get settingsResetOnly => 'אפס הגדרות';

  @override
  String get settingsResetOnlyLine =>
      'ההגדרות שלך חוזרות לברירת המחדל, ופרטי ההתחברות שנשמרו איתן מוסרים. כל השאר נשאר.';

  @override
  String get settingsSearch => 'חפש בהגדרות';

  @override
  String get settingsLogs => 'יומנים';

  @override
  String get settingsLogsNote =>
      'מה שהאפליקציה עשתה לאחרונה, מהחדש לישן. גם הדוח כולל את זה, יחד עם קריסות אחרונות וסוג המכשיר. ייתכן שיופיעו בו כותרים, אתרים ושמות של תיקיות; סיסמאות ומפתחות מוסרים.';

  @override
  String get settingsLogsEmpty => 'עדיין לא נרשם כלום.';

  @override
  String get settingsReportSaveAs => 'שמור…';

  @override
  String get settingsReportSave => 'שמור דוח';

  @override
  String get settingsReportSaveLine => 'כקובץ טקסט בתיקייה Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'נשמר בשם $file';
  }

  @override
  String get settingsReportFailed => 'לא ניתן לכתוב את הדוח.';

  @override
  String get settingsReportNotAllowed =>
      'ל-SkyStream אין הרשאה לכתוב כאן קבצים. אפשר לאשר את זה בהגדרות המכשיר.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count רישיונות',
      one: 'רישיון אחד',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'מבוסס על Flutter';

  @override
  String get settingsLicencesUnread => 'לא ניתן לקרוא את הרישיונות.';

  @override
  String get settingsStorage => 'אחסון ואיפוס';

  @override
  String get settingsCacheNotCleared => 'לא ניתן היה לנקות חלק מהמטמון.';

  @override
  String updateYouHave(String version) {
    return 'הגרסה שלך: $version';
  }

  @override
  String get updateWhatsNew => 'מה חדש';

  @override
  String get updateHide => 'הסתר';

  @override
  String get updateHideLine => 'כפתור החזרה מסתיר את זה. ההורדה ממשיכה.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version מוכנה להתקנה.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'אפשר להתקין תחת $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'ל-SkyStream עדיין אין הרשאה להתקין אפליקציות. צריך לאשר את זה ולנסות שוב.';

  @override
  String get updateNotOpened => 'תוכנית ההתקנה לא נפתחה. כדאי לנסות שוב.';

  @override
  String get updateGone => 'הקובץ שהורד כבר לא קיים. צריך להוריד אותו שוב.';

  @override
  String get updateStopped => 'ההורדה נעצרה. כדאי לנסות שוב.';

  @override
  String get updateNoNetwork => 'לא ניתן להוריד את העדכון: אין רשת.';

  @override
  String get updateDamaged => 'הקובץ הגיע פגום. כדאי לנסות שוב.';

  @override
  String updateNoRoom(String size) {
    return 'אין מספיק מקום: העדכון דורש $size.';
  }

  @override
  String get updateNoFile => 'בגרסה הזו אין קובץ למכשיר שלך.';

  @override
  String get updateOpenPage => 'פתח את דף הגרסה';

  @override
  String updateUpToDate(String when) {
    return 'מעודכן · נבדק: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version זמינה';
  }

  @override
  String updateComing(String percent) {
    return 'מוריד · $percent';
  }

  @override
  String get updateReadyLine => 'מוכן להתקנה';

  @override
  String get updateChecking => 'בודק…';

  @override
  String get updateNeverChecked => 'עדיין לא נבדק';

  @override
  String get updateCheckNoNetwork => 'הבדיקה נכשלה: אין רשת';

  @override
  String get updateCheckNoAnswer => 'הבדיקה נכשלה: GitHub לא ענה';

  @override
  String get updateCheckTooMany =>
      'הבדיקה נכשלה: יותר מדי בקשות. כדאי לנסות שוב מאוחר יותר.';

  @override
  String get updateCheckUnread =>
      'הבדיקה נכשלה: לא ניתן לקרוא את התשובה של GitHub';

  @override
  String get providersAllOff => 'הספקים שלך מושבתים';

  @override
  String get providersAllOffBody => 'אפשר להפעיל אחד תחת \"הרחבות\".';

  @override
  String get playerKeepRunningChannel => 'טורנטים בנגן אחר';

  @override
  String get playerKeepRunningTitle => 'האפליקציה SkyStream ממשיכה לפעול';

  @override
  String get playerKeepRunningText =>
      'הנגן השני מקבל מכאן את הסרטון. \"עצור\" מפסיק אותו גם שם.';

  @override
  String get playerKeepRunningStop => 'עצור';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'זה תוסף של $system. אפשר להוסיף אותו תחת $page.',
      'other': 'זה מאגר של $system. אפשר להוסיף אותו תחת $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'בודק…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'בודק $done מתוך $total מאגרים…',
      one: 'בודק מאגר אחד…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'מעדכן $count ספקים…',
      one: 'מעדכן ספק אחד…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'אין חיבור · מה שהותקן עובד';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count פריטים דורשים טיפול',
      one: 'פריט אחד דורש טיפול',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'לא ניתן לבדוק את $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'לא ניתן לבדוק $count מאגרים',
      one: 'לא ניתן לבדוק מאגר אחד',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return 'עודכנו: $count';
  }

  @override
  String get extHubUpToDate => 'מעודכן';

  @override
  String get extHubAutomatic => 'הספקים מתעדכנים אוטומטית';

  @override
  String get extNotChecked => 'עדיין לא נבדק';

  @override
  String extChecked(String when) {
    return 'נבדק $when';
  }

  @override
  String get extAgoNow => 'ממש עכשיו';

  @override
  String extAgoMinutes(int count) {
    return 'לפני $count דק\'';
  }

  @override
  String extAgoHours(int count) {
    return 'לפני $count שע\'';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'לפני $count ימים',
      two: 'לפני יומיים',
      one: 'לפני יום',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'מתקין…';

  @override
  String extRowUpdatingTo(String version) {
    return 'מעדכן ל-$version…';
  }

  @override
  String get extRowUpdating => 'מעדכן…';

  @override
  String get extRowRemoving => 'מסיר…';

  @override
  String get extRowLoading => 'טוען…';

  @override
  String get extRowInstallFailed => 'ההתקנה נכשלה';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'העדכון ל-$version נכשל';
  }

  @override
  String get extRowUpdateFailed => 'העדכון נכשל';

  @override
  String get extRowRemoveFailed => 'ההסרה נכשלה';

  @override
  String extRowUpdatedTo(String version) {
    return 'העדכון ל-$version הושלם';
  }

  @override
  String get extRowUpdated => 'העדכון הושלם';

  @override
  String get extRowRemoved => 'ההסרה הושלמה';

  @override
  String extRowNewer(String version) {
    return 'גרסה $version זמינה';
  }

  @override
  String extCheckRunning(String host) {
    return 'עובר אימות ב-$host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'לא ניתן להגיע אל $host';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host חוסם את האפליקציה הזו';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host מוביל לאתר אחר';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host עדיין דורש אימות';
  }

  @override
  String get extCheckOutdated =>
      'נדרשת גרסה חדשה יותר של Android System WebView';

  @override
  String extCheckRefused(String host) {
    return '$host עדיין מסרב לאפליקציה הזו';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host מבקש אימות שוב ושוב';
  }

  @override
  String get extInstallCopy => 'התקן את העותק הזה';

  @override
  String extInstallNamed(String name) {
    return 'התקן את $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'התקן את העותק הזה של $name';
  }

  @override
  String get extNotInAnyRepository => 'ללא מאגר';

  @override
  String get extBadgeDown => 'תקלה';

  @override
  String get extBadgeSlow => 'איטי';

  @override
  String get extBadgeBeta => 'בטא';

  @override
  String get extBadgeNew => 'חדש';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString ספקים',
      one: 'ספק אחד',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'הותקנו: $countString';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'חדש: $countString';
  }

  @override
  String get extRepoEmpty => 'הרשימה ריקה';

  @override
  String get extRepoFailed => 'הטעינה נכשלה';

  @override
  String extRepoFrom(String name) {
    return 'מהאוסף $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'עוקב אחרי $countString מאגרים',
      one: 'עוקב אחרי מאגר אחד',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'במאגרים';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'חפש ב-$countString ספקים',
      one: 'חפש בספק אחד',
      zero: 'חפש ספקים',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'אין ספק שמתאים לחיפוש \"$query\"';
  }

  @override
  String get extNothingInstalled =>
      'עדיין לא הותקן כלום. אפשר לפתוח מאגר למטה ולהתקין ממנו ספקים.';

  @override
  String get extFirstRunTitle => 'הוסף מאגר כדי לקבל ספקים';

  @override
  String get extFirstRunBody =>
      'במאגרים מופיעים הספקים שאפשר להתקין. הדבק כתובת או הקלד קוד.';

  @override
  String get extAddRepository => 'הוסף מאגר';

  @override
  String get refreshRepository => 'רענן';

  @override
  String extensionSystemOff(String system) {
    return '$system מושבת';
  }

  @override
  String extFormSubtitle(String version) {
    return 'הגדרות · גרסה $version';
  }

  @override
  String get extFormProviders => 'ספקים';

  @override
  String get extFormNoneOn => 'אף אחד מהספקים לא פעיל';

  @override
  String get extFormAddress => 'כתובת האתר';

  @override
  String get extFormAddressOwn => 'הכתובת של ההרחבה';

  @override
  String get extFormAddressOther => 'כתובת אחרת…';

  @override
  String get extFormNothing => 'אין כאן מה להגדיר.';

  @override
  String get extFormSwitchOn => 'כל ההגדרות יופיעו אחרי ההפעלה.';

  @override
  String get extFormNotRunning => 'ההרחבה לא פועלת כרגע';

  @override
  String get extFormReading => 'קורא את ההגדרות…';

  @override
  String extFormMissing(String reason) {
    return 'ייתכן שחלק מההגדרות חסרות: $reason';
  }

  @override
  String get extFormDiscardTitle => 'לוותר על השינויים?';

  @override
  String get extFormDiscard => 'אל תשמור';

  @override
  String get extFormKeepEditing => 'המשך לערוך';

  @override
  String get extFormNotSaved =>
      'לא ניתן לשמור. השינויים שלך עדיין כאן. כדאי לנסות שוב.';

  @override
  String get extFormNoRoom =>
      'לא ניתן לשמור: אין מקום במכשיר הזה. השינויים שלך עדיין כאן. צריך לפנות קצת מקום ולשמור שוב.';

  @override
  String get extFormSaved => 'ההגדרות נשמרו';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$off מתוך $all ספקים מושבתים',
      one: 'ספק אחד מתוך $all מושבת',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'כך תותקן גרסה $version מ-$repoName במקום העותק שלך, ומאותו רגע העדכונים יגיעו רק מ-$repoName.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'מה שהגדרת בהרחבה הזו, כולל סיסמאות, נשאר עם העותק שיש לך עכשיו, וחוזר אם חוזרים אליו. העותק החדש מתחיל מאפס. יש להתקין אותו רק אם יש לך אמון ב-$repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'המשך מ-$time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'המשך מ-$time, המקום שבו עצרת במכשיר אחר';
  }

  @override
  String extInstallFrom(String name) {
    return 'התקן מ-$name';
  }

  @override
  String get extDetailUpdatesFrom => 'מקור העדכונים';

  @override
  String get extDetailAlsoIn => 'מאגרים נוספים';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version ($newer זמינה)';
  }

  @override
  String get extDetailAuthors => 'יוצרים';

  @override
  String get extDetailLanguages => 'שפות';

  @override
  String get extDetailTypes => 'סוגים';

  @override
  String get extDetailSize => 'גודל';

  @override
  String get extDetailPackage => 'מזהה חבילה';

  @override
  String get extDetailUnlisted =>
      'אפשר להמשיך להשתמש, אבל לא יהיו יותר עדכונים';

  @override
  String extDetailUndo(String name) {
    return 'התקנה מחדש מ-$name תבטל את זה';
  }

  @override
  String extRemoveBody(String name) {
    return 'הסימניות מ-$name נשארות. מה שהגדרת בהרחבה, כולל סיסמאות, נשאר במכשיר הזה עד שיימחק.';
  }

  @override
  String get extForget => 'מחק את הגדרות ההרחבה';

  @override
  String extForgetTitle(String name) {
    return 'למחוק את ההגדרות של $name?';
  }

  @override
  String get extForgetBody =>
      'כל מה שההרחבה שמרה במכשיר הזה יימחק, כולל סיסמאות. אחרי התקנה מחדש הכל מתחיל מאפס.';

  @override
  String extForgotten(String name) {
    return 'ההגדרות של $name נמחקו';
  }

  @override
  String extToastInstalled(String name) {
    return 'הותקן: $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'עודכן: $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'לא ניתן להתקין את $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'לא ניתן לעדכן את $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'לא ניתן להסיר את $name';
  }

  @override
  String extRemoveRepoGoes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'המאגר יוסר, ואיתו $countString הספקים שהותקנו ממנו.',
      one: 'המאגר יוסר, ואיתו הספק שהותקן ממנו.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'המאגר יוסר.';

  @override
  String get extRemoveRepoNothing => 'שום דבר לא הותקן ממנו.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString ספקים נשארים ומקבלים את העדכונים שלהם מ-$name.',
      one: 'ספק אחד נשאר ומקבל את העדכונים שלו מ-$name.',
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
      other: '$countString ספקים נשארים, אבל לא יקבלו יותר עדכונים.',
      one: 'ספק אחד נשאר, אבל לא יקבל יותר עדכונים.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'ההגדרות של מה שיוסר, כולל סיסמאות, נשארות במכשיר הזה.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'המעקב אחרי $name ייפסק.';
  }

  @override
  String get extRemoveRepoChanged => 'משהו השתנה בינתיים.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'כך תותקן גרסה $version מ-$repoName, ומאותו רגע העדכונים יגיעו רק מ-$repoName.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'מה שהעותק שהוסר השאיר במכשיר הזה, כולל סיסמאות, נשאר שלו, והעותק החדש לא יכול לקרוא אותו. יש להתקין אותו רק אם יש לך אמון ב-$repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'מנגן טורנטים דרך שירות ה-Debrid שלך, כקישורים ישירים.';

  @override
  String get debridNotPremium => 'לא חשבון פרימיום';

  @override
  String debridCodeRefused(String service) {
    return '$service כבר לא מקבל את הקוד';
  }

  @override
  String get debridCodeUnread => 'לא ניתן לקרוא את הקוד השמור כרגע';

  @override
  String get debridStoreUnread => 'לא ניתן לקרוא את האחסון המוגן כרגע';

  @override
  String get debridService => 'שירות';

  @override
  String get debridCode => 'קוד';

  @override
  String get debridShowCode => 'הצג קוד';

  @override
  String debridCodeFrom(String page) {
    return 'אפשר להעתיק אותו מ-$page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'הזן את הקוד שלך מ-$service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'הזן את הקוד שלך מ-$service. לא ניתן לקרוא כרגע קוד שמור.';
  }

  @override
  String get debridCodeSaved => 'יש קוד שמור.';

  @override
  String get debridReplace => 'החלף';

  @override
  String debridCodeWrong(String service) {
    return 'לפי $service הקוד הזה שגוי. כדאי להעתיק אותו שוב מדף החשבון שלך.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service לא ענה בזמן.';
  }

  @override
  String get debridOffline => 'נראה שאין חיבור לאינטרנט.';

  @override
  String debridTrouble(String service) {
    return 'ל-$service יש תקלה כרגע.';
  }

  @override
  String debridTooMany(String service) {
    return '$service קיבל יותר מדי בקשות. צריך לחכות דקה.';
  }

  @override
  String debridBlocked(String service) {
    return '$service חוסם את הרשת הזו. הסיבה יכולה להיות VPN או ספק האינטרנט שלך.';
  }

  @override
  String debridLocked(String service) {
    return '$service נעל את החשבון הזה.';
  }

  @override
  String debridSays(String service, String message) {
    return 'הודעה מ-$service: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service שלח תשובה ש-SkyStream לא יכולה לקרוא. כדאי לנסות שוב מאוחר יותר.';
  }

  @override
  String get debridNotSaved => 'לא ניתן לשמור את הקוד. אולי הדיסק מלא?';

  @override
  String get debridNotDeleted => 'לא ניתן למחוק את הקוד. אולי הדיסק מלא?';

  @override
  String get debridCodeUnreadNote =>
      'לא ניתן לקרוא את הקוד השמור כרגע. Debrid כבוי עד שזה יתאפשר.';

  @override
  String get debridStoreUnreadNote =>
      'לא ניתן לקרוא את האחסון המוגן כרגע. קוד ששמור בו לא יעבוד עד שזה יתאפשר.';

  @override
  String get debridDisconnectBody =>
      'הקוד השמור יימחק. כדי להתחבר שוב צריך להזין אותו מחדש.';

  @override
  String get libraryReasonDebridSignIn => 'צריך להתחבר לשירות ה-Debrid שלך';

  @override
  String get libraryReasonDebridAccount =>
      'חשבון ה-Debrid שלך לא מקבל עוד כרגע';

  @override
  String get libraryReasonDebridFetch => 'שירות ה-Debrid לא הצליח להוריד את זה';

  @override
  String get libraryDebridFetches => 'שירות ה-Debrid שלך מוריד את זה';

  @override
  String get libraryNoticeOpen => 'צריך לפתוח את SkyStream כדי להמשיך.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString הורדות',
      one: 'הורדה אחת',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count הורדות הסתיימו',
      one: 'הורדה אחת הסתיימה',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count הורדות נעצרו',
      one: 'הורדה אחת נעצרה',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory => 'ממתין עד שיתפנה זיכרון RAM במכשיר הזה';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'התקן הכל ($countString)';
  }

  @override
  String get extAllInstalled => 'הכל מותקן';

  @override
  String get extStop => 'עצור';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'מתקין $atString מתוך $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'נכשלו: $countString';
  }

  @override
  String get extInstallStopped => 'ההתקנה נעצרה';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString ממאגר אחר',
      one: '$countString ממאגר אחר',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'מותקן עותק מ-$name';
  }

  @override
  String get extStopFollowing => 'הפסק לעקוב';

  @override
  String extStopFollowingAsk(String name) {
    return 'להפסיק לעקוב אחרי $name?';
  }

  @override
  String get extStopFollowingBody =>
      'המאגרים שהוא הביא נשארים, יחד עם ההרחבות שלהם. מאגרים חדשים שיופיעו בו כבר לא יתווספו.';

  @override
  String get extCollectionBrought => 'הביא את המאגרים האלה';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'עוד $count מאגרים מהרשימה שלו לא נמצאים כאן.',
      one: 'מאגר נוסף מהרשימה שלו לא נמצא כאן.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone => 'אף אחד מהמאגרים שלו לא נמצא כאן.';

  @override
  String get extAddHelp => 'הדבק כתובת, או הקלד קוד.';

  @override
  String get extAddField => 'כתובת מאגר או קוד';

  @override
  String get extAddPaste => 'הדבק';

  @override
  String get extAddNothingToPaste => 'אין טקסט להדבקה';

  @override
  String get extAddAdd => 'הוסף';

  @override
  String get extAddAdding => 'מוסיף…';

  @override
  String extAddReading(int done, int total) {
    return '$done מתוך $total מאגרים…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'פתח את $page';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'נוסף: $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'נוסף: $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'נוספו $count מאגרים מ-$name',
      one: 'נוסף מאגר אחד מ-$name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return 'נוספו $count מתוך $total מאגרים מ-$name';
  }

  @override
  String extAddAlready(String name) {
    return 'כבר נוסף · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'הגדרות, נדרש טיפול';

  @override
  String extNewsUpdatedOne(String name) {
    return 'עודכן: $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'עודכנו: $first ו-$second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ספקים עודכנו',
      one: 'ספק אחד עודכן',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'ספק חדש: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'ספקים חדשים: $first ו-$second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ספקים חדשים',
      one: 'ספק חדש אחד',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count הרחבות עודכנו',
      one: 'הרחבה אחת עודכנה',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'הרחבה חדשה: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'הרחבות חדשות: $first ו-$second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count הרחבות חדשות',
      one: 'הרחבה חדשה אחת',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'לא ידוע לאיזה מאגר שייכות ההגדרות של ההרחבה הזו, ולכן ייתכן שהעותק החדש יקרא אותן, כולל סיסמאות. יש להתקין אותו רק אם יש לך אמון ב-$repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'מה שהגדרת בהרחבה הזו, כולל סיסמאות, נועד לעותק מ-$repoName, ולכן העותק החדש יקבל אותו. יש להתקין אותו רק אם יש לך אמון ב-$repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'מה שהגדרת בהרחבה הזו, כולל סיסמאות, שמור עבור העותק מ-$source. העותק החדש לא יכול לקרוא אותו. יש להתקין אותו רק אם יש לך אמון ב-$repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'מה שהגדרת בהרחבה הזו, כולל סיסמאות, נשאר עם העותק שיש לך עכשיו. העותק החדש מקבל בחזרה את מה שהגדרת כשהוא היה מ-$repoName. יש להתקין אותו רק אם יש לך אמון ב-$repoName.';
  }

  @override
  String extKeptFrom(String source) {
    return 'ההגדרות של העותק מ-$source שמורות. העותק הזה לא יכול לקרוא אותן.';
  }

  @override
  String get extKeptOld =>
      'הגדרות קודמות שמורות, אבל לא ידוע לאיזה מאגר הן שייכות. העותק הזה לא יכול לקרוא אותן.';

  @override
  String get extKeptUse => 'השתמש בהן כאן';

  @override
  String extKeptUseFrom(String source) {
    return 'השתמש בהגדרות מ-$source';
  }

  @override
  String get extKeptUseOld => 'השתמש בהגדרות הקודמות';

  @override
  String extKeptTitle(String name) {
    return 'להשתמש כאן בהגדרות האלה של $name?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'אם משתמשים בהגדרות האלה, העותק הזה של $name יוכל לקרוא את מה שהגדרת עבור $source, כולל סיסמאות, ומה שהגדרת בעותק הזה יימחק. יש לעשות את זה רק אם יש לך אמון ב-$repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'לא ידוע לאיזה מאגר ההגדרות האלה שייכות. אם משתמשים בהן, העותק הזה של $name יוכל לקרוא אותן, כולל סיסמאות, ומה שהגדרת בעותק הזה יימחק. יש לעשות את זה רק אם יש לך אמון ב-$repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return 'ההגדרות פעילות עכשיו ב-$name';
  }

  @override
  String get titleChannelDetails => 'פרטי ערוץ';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'עכשיו ב-$quality. איכות $better כבדה מדי למכשיר הזה.';
  }

  @override
  String get titleDownloadByDebrid => 'שירות ה-Debrid שלך יוריד את זה';

  @override
  String get titleDownloadAllByDebrid =>
      'שירות ה-Debrid שלך יוריד את הפרקים האלה';

  @override
  String titleDebridRefused(String service) {
    return '$service דוחה את הקוד';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'אפשר להזין אותו שוב תחת $settings › $accounts, בשורה $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'העדכונים מגיעים עכשיו מ-$name';
  }

  @override
  String get extAboutProvider => 'על הספק הזה';

  @override
  String extHubPaused(String system) {
    return 'העדכונים מושהים כש-$system מושבת';
  }

  @override
  String get extNuvioSwitch => 'הסקרייפרים של Nuvio';

  @override
  String get extNuvioOn => 'מוצאים מקורות לסרטים ולסדרות לצד שאר ההרחבות שלך.';

  @override
  String get extNuvioOff => 'כבוי: לא מחפשים באף סקרייפר. שום דבר לא הוסר.';

  @override
  String get extLeftForgetOne => 'מחק הגדרות';

  @override
  String get extLeftForget => 'מחק הגדרות';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString ספקים השאירו הגדרות',
      one: 'ספק אחד השאיר הגדרות',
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
      other: 'נשארו הגדרות ($countString)',
      one: 'נשארו הגדרות ($countString)',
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
      other: 'למחוק את ההגדרות של $countString ספקים?',
      one: 'למחוק את ההגדרות של ספק אחד?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => 'גם הסיסמאות נמחקות. אי אפשר לבטל את זה.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ההגדרות של $countString ספקים נמחקו',
      one: 'ההגדרות של ספק אחד נמחקו',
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
      other: 'לא ניתן למחוק את ההגדרות של $countString ספקים',
      one: 'לא ניתן למחוק את ההגדרות של ספק אחד',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'לא נשארו הגדרות למחיקה';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'מעדכן $countString הרחבות…',
      one: 'מעדכן הרחבה אחת…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'אין חיבור · מה שהותקן עובד';

  @override
  String get extHubAutomaticExtensions => 'ההרחבות מתעדכנות אוטומטית';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString הרחבות',
      one: 'הרחבה אחת',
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
      other: 'חפש ב-$countString הרחבות',
      one: 'חפש בהרחבה אחת',
      zero: 'חפש הרחבות',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'אין הרחבה שמתאימה לחיפוש \"$query\"';
  }

  @override
  String get extNothingInstalledExtensions =>
      'עדיין לא הותקן כלום. אפשר לפתוח מאגר למטה ולהתקין ממנו הרחבות.';

  @override
  String get extFirstRunExtensionsTitle => 'הוסף מאגר כדי לקבל הרחבות';

  @override
  String get extFirstRunExtensionsBody =>
      'במאגרים מופיעות ההרחבות שאפשר להתקין. הדבק כתובת או הקלד קוד.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'המאגר יוסר, ואיתו $countString ההרחבות שהותקנו ממנו.',
      one: 'המאגר יוסר, ואיתו ההרחבה שהותקנה ממנו.',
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
      other: '$countString הרחבות נשארות, אבל לא יקבלו יותר עדכונים.',
      one: 'הרחבה אחת נשארת, אבל לא תקבל יותר עדכונים.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'על ההרחבה הזו';

  @override
  String get extAboutScraper => 'על הסקרייפר הזה';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'הסימניות מ-$name נשארות.';
  }

  @override
  String get extAddHelpLink =>
      'הדבק כתובת או קישור CloudStream (cloudstreamrepo://), או הקלד קוד.';

  @override
  String get extAddsRepositories => 'מוסיפה מאגרים';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names ועוד $countString';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'גרסה $version מוכנה. היא תותקן כש-$system יופעל.';
  }

  @override
  String extAddedBy(String name) {
    return 'נוסף על ידי $name';
  }

  @override
  String extOpenSite(String host) {
    return 'פתח את $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'תמיכה ($countString)';
  }

  @override
  String get extWindowOpening => 'פותח הגדרות…';

  @override
  String get extWindowOpeningMessages => 'פותח הודעות…';

  @override
  String get extWindowNone => 'כבר אין לה חלון הגדרות';

  @override
  String get extWindowNoMessages => 'כבר אין הודעות';

  @override
  String get extWindowNotOpened => 'לא ניתן לפתוח את החלון שלה';

  @override
  String get extWindowApplying => 'מחיל הגדרות…';

  @override
  String get extWindowApplied => 'ההגדרות הוחלו';

  @override
  String get extWindowNotApplied => 'נשמר, אבל היא לא נטענת עכשיו';

  @override
  String get extWindowStopped => 'החלון שלה נעצר';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'למכשיר הזה יש מעט זיכרון RAM: הורדה אחת וחיבור אחד בכל פעם';

  @override
  String get extFormPassword => 'יש סיסמה שמורה';

  @override
  String get extFormPasswordShut =>
      'יש סיסמה שמורה, אבל לא ניתן לקרוא אותה כרגע';

  @override
  String get extFormPasswordLost => 'כבר לא ניתן לקרוא את הסיסמה השמורה';

  @override
  String get extFormPasswordReplace => 'החלף';

  @override
  String get extFormPasswordRemove => 'הסר';

  @override
  String get extFormPasswordGoes => 'היא תימחק בשמירה';

  @override
  String get extFormPasswordEmpty =>
      'אפשר להשאיר ריק כדי לשמור על הסיסמה הקיימת.';

  @override
  String get extFormNoNumber => 'זה לא מספר';

  @override
  String get extFormNotChosen => 'לא נבחר';

  @override
  String get extFormDefaults => 'חזור לברירת מחדל';

  @override
  String get extFormShut =>
      'לא ניתן לקרוא את הסיסמה השמורה כרגע, כי האחסון המוגן של המכשיר הזה לא עונה. עד שיענה, הסקרייפר הזה לא יפעל.';

  @override
  String get extFormLost =>
      'כבר לא ניתן לקרוא במכשיר הזה חלק מההגדרות השמורות שלו. כדי שהסקרייפר הזה יפעל צריך להזין אותן מחדש ולשמור.';

  @override
  String get extFormKeyShut =>
      'לא ניתן לשמור: האחסון המוגן של המכשיר הזה לא עונה. השינויים שלך עדיין כאן. כדאי לנסות שוב, או לבחור \"שמור בכל זאת\": אז צריך להזין מחדש את כל שאר הסיסמאות ששמרת לסקרייפרים.';

  @override
  String get extFormUnread =>
      'לא ניתן לקרוא את ההגדרות השמורות שלו כרגע. הן לא נמחקו.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. ההגדרות השמורות לא נמחקו.';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString סקרייפרים',
      one: 'סקרייפר אחד',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'פעילים: $countString';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'הוסרו: $countString';
  }

  @override
  String get extNotCheckedNow => 'לא נבדק';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'חפש ב-$countString סקרייפרים',
      one: 'חפש בסקרייפר אחד',
      zero: 'חפש סקרייפרים',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'אין סקרייפר שמתאים לחיפוש \"$query\"';
  }

  @override
  String get extNothingOn =>
      'אף סקרייפר לא פעיל. אפשר לפתוח מאגר למטה ולהפעיל כמה.';

  @override
  String get extFirstRunScrapersTitle => 'הוסף מאגר כדי לקבל סקרייפרים';

  @override
  String get extFirstRunScrapersBody =>
      'במאגרים מופיעים הסקרייפרים שאפשר להפעיל. הדבק כתובת של מאגר.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'מעדכן $countString סקרייפרים…',
      one: 'מעדכן סקרייפר אחד…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'אין חיבור · הסקרייפרים ללא שינוי';

  @override
  String get extHubAutomaticScrapers => 'עדכון אוטומטי לסקרייפרים';

  @override
  String get extTest => 'בדוק';

  @override
  String get extTesting => 'בודק…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString מקורות',
      one: 'מקור אחד',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'עד ${height}p';
  }

  @override
  String get extTestNone => 'אין מקורות לכותר הבדיקה';

  @override
  String get extTestNoneWhy =>
      'ייתכן שלסקרייפר של אתר קטן או מקומי פשוט אין אותו';

  @override
  String get extTestFailed => 'הבדיקה נכשלה';

  @override
  String extTestFailedWhy(String reason) {
    return 'הבדיקה נכשלה: $reason';
  }

  @override
  String get extPasswordMissing => 'הסיסמה שלו חסרה';

  @override
  String get extPasswordMissingWhy =>
      'המכשיר הזה לא יכול לקרוא את הסיסמה השמורה. צריך להזין אותה שוב בהגדרות של הסקרייפר.';

  @override
  String extLeftOut(String name) {
    return 'לא יכול לפעול לצד $name';
  }

  @override
  String get extLeftOutWhy =>
      'רק אחד מהשניים יכול להיות פעיל. כדי להשתמש בזה, צריך להשבית את השני';

  @override
  String get extBadgeOffByDefault => 'כבוי כברירת מחדל';

  @override
  String get extBadgeLimited => 'מוגבל';

  @override
  String get extBadgeNotHere => 'לא למכשיר הזה';

  @override
  String get extMarkOffByDefault => 'היוצר שלו משאיר אותו כבוי עד להפעלה ידנית';

  @override
  String get extMarkLimited => 'לפי היוצר שלו, הוא מוצא מעט מקורות';

  @override
  String get extMarkNotHere =>
      'היוצר שלו התאים אותו לסוגים אחרים של מכשירים, ולכן אי אפשר להפעיל אותו כאן';

  @override
  String get extDetailFormats => 'פורמטים';

  @override
  String get extTurnAllOn => 'הפעל הכל';

  @override
  String get extTurnAllOff => 'השבת הכל';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString סקרייפרים הופעלו',
      one: 'סקרייפר אחד הופעל',
      zero: 'הכל כבר היה פעיל',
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
      other: '$countString סקרייפרים הושבתו',
      one: 'סקרייפר אחד הושבת',
      zero: 'הכל כבר היה מושבת',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'הסקרייפרים שלו יוסרו מהמכשיר הזה, יחד עם ההגדרות והסיסמאות שלהם. הגדרות שמשמשות גם סקרייפר ממאגר אחר נשארות.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString מהסקרייפרים של המאגר הזה פעילים.',
      one: 'אחד מהסקרייפרים של המאגר הזה פעיל.',
      zero: 'אף אחד מהסקרייפרים של המאגר הזה לא פעיל.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress => 'הדבק את כתובת המניפסט של מאגר Nuvio.';

  @override
  String get extAddFieldAddress => 'כתובת המאגר';

  @override
  String get libraryFolderLost =>
      'יישמר בקבצים של SkyStream. האפליקציה כבר לא יכולה להשתמש בתיקיית ההורדות הקודמת שלך.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'לא ניתן היה להעביר את ההגדרות שלך.',
      'secrets': 'לא ניתן היה להעביר את פרטי ההתחברות שלך.',
      'history': 'לא ניתן היה להעביר את היסטוריית הצפייה שלך.',
      'library': 'לא ניתן היה להעביר את הסימניות שלך.',
      'downloads': 'לא ניתן היה להעביר את ההורדות שלך.',
      'extensionData': 'לא ניתן היה להעביר את מה שההרחבות שלך שמרו.',
      'extensions': 'לא ניתן היה להעביר את ההרחבות שלך.',
      'other': 'לא ניתן היה להעביר חלק מהספרייה שלך.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'אפשר לנסות שוב, או לדלג על החלק הזה. הוא נשאר במכשיר הזה.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'העדכון נעצר בהגדרות שלך.',
      'secrets': 'העדכון נעצר בפרטי ההתחברות שלך.',
      'history': 'העדכון נעצר בהיסטוריית הצפייה שלך.',
      'library': 'העדכון נעצר בסימניות שלך.',
      'downloads': 'העדכון נעצר בהורדות שלך.',
      'extensionData': 'העדכון נעצר במה שההרחבות שלך שמרו.',
      'extensions': 'העדכון נעצר בהרחבות שלך.',
      'other': 'העדכון נעצר בחלק מהספרייה שלך.',
    });
    return '$_temp0 אפשר לנסות שוב, או לדלג על החלק הזה. הוא נשאר במכשיר הזה.';
  }

  @override
  String get migrationStoppedAgain =>
      'אפשר לנסות שוב, או לדלג על השאר. הוא נשאר במכשיר הזה.';

  @override
  String get migrationNoRoom => 'לא נשאר מקום במכשיר הזה.';

  @override
  String get migrationNoRoomHint =>
      'צריך לפנות קצת מקום ולנסות שוב. אפשר גם לפתוח את SkyStream עכשיו: היא תנסה שוב בהפעלה הבאה.';

  @override
  String get migrationNoRoomOnly => 'צריך לפנות קצת מקום ולנסות שוב.';

  @override
  String get migrationNotRead => 'עדכון הספרייה שלך לא הסתיים.';

  @override
  String get migrationNotReadHint =>
      'אפשר לנסות שוב, או לפתוח את SkyStream עכשיו: היא תנסה שוב בהפעלה הבאה.';

  @override
  String get migrationTryAgain => 'נסה שוב';

  @override
  String get migrationContinue => 'דלג על החלק הזה';

  @override
  String get migrationContinueRest => 'דלג על השאר';

  @override
  String get migrationNotNow => 'לא עכשיו';

  @override
  String get importNewsTitle => 'לא הכל עבר מהגרסה הישנה';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'הגדרות',
      'secrets': 'פרטי התחברות',
      'history': 'היסטוריית צפייה',
      'library': 'סימניות',
      'downloads': 'הורדות',
      'extensionData': 'מה שההרחבות שמרו',
      'extensions': 'הרחבות',
      'other': 'חלק מהספרייה שלך',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'הנתונים של הגרסה הישנה עדיין במכשיר הזה. אפשר לנסות שוב עכשיו, או מאוחר יותר תחת $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'צריך להתקין מחדש $count הרחבות',
      one: 'צריך להתקין מחדש הרחבה אחת',
    );
    return '$_temp0, תחת $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'אם התחברת לשירותי מעקב צפייה, צריך להתחבר שוב תחת $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'להרחבות שלך אין דף למסך הבית. אפשר למצוא כותרים בלשונית \"חקירה\" או בלשונית \"חיפוש\".';

  @override
  String get extAddonsTitle => 'התוספים שלך';

  @override
  String get extAddonsOrder =>
      'החיפוש בתוספים הוא לפי הסדר הזה. הפרטים של כותר מגיעים מהראשון שיש לו אותם.';

  @override
  String get extAddonsNone =>
      'אין תוספים עדיין. אפשר להוסיף אחד לפי הכתובת שלו, או לבחור אחד למטה.';

  @override
  String get extAddonLink => 'קישור לתוסף';

  @override
  String get extAddonHelp =>
      'הדבק כתובת של תוסף או קישור Stremio (stremio://). אחרי הגדרה באתר של התוסף, העתק את הקישור שמאחורי הכפתור Install.';

  @override
  String get extAddonCatalogs => 'קטלוגים';

  @override
  String extAddonAnswered(String when) {
    return 'ענה $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'אין תשובה ($when): $reason';
  }

  @override
  String get extAddonNeedsSetup => 'לא הוגדר';

  @override
  String get extAddonOffHelps => 'כבוי. עדיין נותן פרטים וחיפוש לתוספים אחרים.';

  @override
  String get extAddonSetUp => 'הגדר';

  @override
  String extAddonSetUpNamed(String name) {
    return 'הגדר את $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'צריך להגדיר אותו בטלפון או במחשב בכתובת $host, ואז להוסיף את הקישור שמתקבל שם.';
  }

  @override
  String get extAddonConfigure => 'הגדר בדפדפן';

  @override
  String get extAddonAgain => 'הוסף שוב';

  @override
  String extAddonAgainNamed(String name) {
    return 'הוסף שוב את $name';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'עדיפות $place מתוך $count';
  }

  @override
  String get extAddonMoveUp => 'הזז למעלה';

  @override
  String get extAddonMoveDown => 'הזז למטה';

  @override
  String get extAddonCheck => 'בדוק את התוסף הזה';

  @override
  String get extAddonHelps => 'עזרה לתוספים אחרים';

  @override
  String get extAddonHelpsLine =>
      'נותן פרטים וחיפוש כשאין אותם בתוספים אחרים. בלעדיו, חלק מהכותרים לא ייפתחו.';

  @override
  String get extAddonRemoveBody =>
      'הקטלוגים והמקורות שלו יוסרו. הסימניות ממנו נשארות, וייפתחו אם הכותרים קיימים בתוסף אחר.';

  @override
  String get extAddonRemoveHelps => 'הוא ימשיך לתת פרטים וחיפוש לתוספים אחרים.';

  @override
  String extAddonReplaced(String name) {
    return 'עודכן: $name. ההגדרה החדשה החליפה את הישנה.';
  }

  @override
  String get extAddonServer => 'שרת';

  @override
  String get extAddonGives => 'מה הוא נותן';

  @override
  String get extAddonAbout => 'על התוסף הזה';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'חפש ב-$count תוספים',
      one: 'חפש בתוסף אחד',
      zero: 'חפש תוסף',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'אין תוסף שמתאים לחיפוש \"$query\"';
  }

  @override
  String get extAboutCinemeta =>
      'הרשימות של Stremio לסרטים ולסדרות, עם הפרטים שלהם';

  @override
  String get extAboutOpenSubtitles => 'כתוביות בשפות רבות';

  @override
  String get extDiscoverTitle => 'גילוי תוספים';

  @override
  String extDiscoverFailed(String reason) {
    return 'לא ניתן לטעון את \"גילוי תוספים\": $reason';
  }

  @override
  String get extDiscoverEmpty => 'הרשימה של Stremio ריקה כרגע.';

  @override
  String get extDiscoverOffline =>
      'אין חיבור לאינטרנט. כדאי לנסות שוב כשיהיה חיבור.';

  @override
  String get extDiscoverUnread =>
      'לא ניתן לקרוא את הרשימה של Stremio. כדאי לנסות שוב מאוחר יותר.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'בודק $done מתוך $total תוספים…',
      one: 'בודק תוסף אחד…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'אין חיבור · תוספים דורשים חיבור';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'לא ניתן לבדוק $count תוספים',
      one: 'לא ניתן לבדוק תוסף אחד',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'התוספים מתעדכנים אוטומטית';

  @override
  String get extUpdateWebView => 'עדכן את WebView';

  @override
  String get libraryAllDownloads => 'כל ההורדות';

  @override
  String extHomeShows(String name) {
    return 'מסך הבית מציג עכשיו את $name';
  }

  @override
  String get extAddonOnExplore => 'הקטלוגים שלו נמצאים בלשונית \"חקירה\"';

  @override
  String get extensionPageAsks => 'דף אינטרנט';

  @override
  String get extListInstalled => 'כל מה שמותקן';

  @override
  String get extReposInUse => 'בשימוש';

  @override
  String get extReposMore => 'מאגרים נוספים';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'חפש ב-$countString מאגרים',
      one: 'חפש במאגר אחד',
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

    return 'הותקנו: $countString מתוך $totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'הופעלו: $countString מתוך $totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service דחה את המפתח שלך. אפשר להזין אותו שוב תחת $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service דחה את השם או את הסיסמה שלך. אפשר להזין אותם שוב תחת $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'רשימות במעקב';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'עכשיו ב-$quality. החיבור איטי מדי לאיכות $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'עכשיו מ-$source. המקור $before היה איטי מדי.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'המקור הזה איטי מדי. חלופות: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'נגן ב-$name';
  }

  @override
  String playOnSent(String name) {
    return 'נשלח ל-$name';
  }

  @override
  String playOnNotReached(String name) {
    return 'המכשיר $name לא עונה. צריך לפתוח בו את SkyStream, ושני המכשירים צריכים להיות באותה רשת Wi-Fi.';
  }

  @override
  String playOnRefused(String name) {
    return 'לא ניתן היה לפתוח את הכותר הזה ב-$name.';
  }

  @override
  String get phoneRemote => 'הטלפון כשלט';

  @override
  String get phoneRemoteLineHere => 'שליטה ב-SkyStream כאן באמצעות טלפון';

  @override
  String get phoneRemoteLinePhone => 'שליטה ב-SkyStream בטלוויזיה או במחשב';

  @override
  String get remoteAllow => 'טלפונים יכולים לשלוט ב-SkyStream';

  @override
  String get remoteAllowLine => 'דרך הרשת הביתית, בלי אינטרנט';

  @override
  String get remoteStepNetwork => 'צריך לחבר את הטלפון לאותה רשת ביתית.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'בטלפון צריך לפתוח את SkyStream, ואז לעבור אל $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'בטלפון צריך לבחור ב-$name ולהקליד את הקוד הזה:';
  }

  @override
  String get remoteScan => 'אפשר גם לסרוק את קוד ה-QR הזה במצלמת הטלפון.';

  @override
  String get remoteQrCode => 'קוד QR לחיבור טלפון';

  @override
  String remoteAddressHere(String address) {
    return 'הטלפון לא מוצא את המכשיר הזה? אפשר להקליד בטלפון את הכתובת: $address';
  }

  @override
  String get remoteCodeSpent => 'הוקלדו יותר מדי קודים שגויים.';

  @override
  String get remotePhones => 'טלפונים';

  @override
  String get remotePhoneUnnamed => 'טלפון';

  @override
  String get remoteForgetPhone =>
      'הטלפון לא יוכל לשלוט ב-SkyStream כאן עד שיחובר שוב.';

  @override
  String get remoteForgetDevice =>
      'הטלפון הזה לא יוכל לשלוט במכשיר עד ששניהם יחוברו שוב.';

  @override
  String get remoteNotSeen =>
      'טלפונים לא יכולים למצוא את המכשיר הזה בעצמם. צריך להקליד את הכתובת שלו בטלפון.';

  @override
  String get remoteNotAllowed =>
      'אין ל-SkyStream הרשאה למצוא מכשירים ברשת שלך. אפשר לאשר זאת בהגדרות של המכשיר הזה, תחת \"רשת מקומית\".';

  @override
  String get remoteNotOpened => 'לא ניתן היה להפעיל את השליטה מהטלפון.';

  @override
  String get remoteNoNetwork => 'המכשיר הזה לא נמצא ברשת ביתית.';

  @override
  String get remoteWindows =>
      'אף טלפון לא מצליח להתחבר? צריך להגדיר את הרשת הזו כרשת פרטית ב-Windows. אם זה לא מספיק, מנהל המערכת צריך לאשר את SkyStream בחומת האש.';

  @override
  String get remoteYourDevices => 'המכשירים שלך';

  @override
  String get remoteNearby => 'ברשת הזו';

  @override
  String get remoteLooking => 'מחפש טלוויזיות ומחשבים…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'בטלוויזיה או במחשב צריך לפתוח את SkyStream, לעבור אל $settings › $page ולהפעיל שם את השליטה. שני המכשירים צריכים להיות באותה רשת Wi-Fi. ברשתות שמפרידות בין מכשירים, כמו בבתי מלון, זה לא עובד.';
  }

  @override
  String get remoteTypeAddress => 'הקלד כתובת';

  @override
  String get remoteTypeAddressLine =>
      'הכתובת מופיעה בטלוויזיה או במחשב, מתחת לקוד';

  @override
  String get remoteAddress => 'כתובת';

  @override
  String get remoteAddressWrong => 'זו לא כתובת ברשת ביתית';

  @override
  String get remoteNobodyThere => 'אין תשובה מ-SkyStream בכתובת הזו';

  @override
  String remoteCodeHelp(String name) {
    return 'צריך להקליד את שש הספרות שמופיעות ב-$name.';
  }

  @override
  String get remoteConnect => 'חיבור';

  @override
  String remoteInvite(String name) {
    return 'לחבר את הטלפון הזה ל-$name?';
  }

  @override
  String get remoteInviteBody => 'אחר כך הטלפון יוכל לשלוט שם ב-SkyStream.';

  @override
  String remoteInviteKnown(String name) {
    return 'המכשיר $name כבר מחובר. כדאי לחבר אותו שוב רק אם סרקת עכשיו את הקוד שעל המסך שלו.';
  }

  @override
  String get remoteWrongCode =>
      'הקוד הזה שגוי. כדאי להסתכל על המסך ולהקליד אותו שוב.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return 'המכשיר $name לא מציג קוד כרגע. צריך לפתוח בו את $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return 'המכשיר $name עסוק עם טלפון אחר. כדאי לנסות שוב עוד רגע.';
  }

  @override
  String remoteForgotten(String name) {
    return 'המכשיר $name כבר לא מכיר את הטלפון הזה. צריך לחבר אותם שוב.';
  }

  @override
  String remoteVersions(String name) {
    return 'צריך לעדכן את SkyStream בטלפון הזה וב-$name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'מתחבר ל-$name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'מתנגן ב-$name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'מחפש את $title…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'הכותר $title לא נמצא באף אחת מההרחבות שלך.';
  }

  @override
  String get remoteButtons => 'כפתורים';

  @override
  String get remoteKeyboard => 'מקלדת';

  @override
  String remoteTypeOn(String name) {
    return 'הקלדה ב-$name';
  }

  @override
  String get remoteTypeHidden => 'מה שכבר כתוב שם לא מוצג כאן.';

  @override
  String get remoteUp => 'למעלה';

  @override
  String get remoteDown => 'למטה';

  @override
  String get profiles => 'פרופילים';

  @override
  String get profilesLine => 'היסטוריה וסימניות נפרדות לכל אחד';

  @override
  String get profilesNote =>
      'לכל פרופיל יש היסטוריה, סימניות וחשבונות מעקב צפייה משלו.';

  @override
  String get profilesSwitch =>
      'כדי להחליף פרופיל, צריך ללחוץ על התמונה בראש מסך הבית.';

  @override
  String get profileSwitch => 'החלף פרופיל';

  @override
  String get profileWho => 'מי צופה?';

  @override
  String get profileAdd => 'הוסף פרופיל';

  @override
  String get profilesEdit => 'ערוך פרופילים';

  @override
  String get profileEdit => 'ערוך פרופיל';

  @override
  String get profileFirst => 'פרופיל 1';

  @override
  String profileLocked(String name) {
    return 'הפרופיל $name, נדרש קוד PIN';
  }

  @override
  String get profileName => 'שם';

  @override
  String get profileNameNeeded => 'הקלד שם';

  @override
  String profileNameLong(int count) {
    return 'עד $count תווים';
  }

  @override
  String profilesFull(int count) {
    return 'במכשיר הזה יש מקום ל-$count פרופילים';
  }

  @override
  String get profilePin => 'קוד PIN';

  @override
  String get profilePinAsked => 'נדרש בפתיחת הפרופיל הזה';

  @override
  String get profilePinChange => 'שנה קוד PIN';

  @override
  String profilePinOf(String name) {
    return 'קוד PIN לפרופיל $name';
  }

  @override
  String get profilePinChoose => 'בחר קוד PIN';

  @override
  String get profilePinAgain => 'הקלד אותו שוב';

  @override
  String get profilePinDiffers => 'שני הקודים לא זהים. צריך לבחור שוב.';

  @override
  String get profilePinNote => 'ארבע ספרות';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'קוד PIN שגוי. נשארו $count ניסיונות',
      one: 'קוד PIN שגוי. נשאר ניסיון אחד',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'יותר מדי קודי PIN שגויים. אפשר לנסות שוב בעוד $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$count מתוך $all ספרות';
  }

  @override
  String get profilePinDelete => 'מחק את הספרה האחרונה';

  @override
  String get profilePinForgot => 'שכחת את קוד ה-PIN?';

  @override
  String profileForgetTitle(String name) {
    return 'להסיר את הפרופיל $name מהמכשיר הזה?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'לנקות את הנתונים של הפרופיל $name במכשיר הזה?';
  }

  @override
  String get profileForgetBody =>
      'אי אפשר להציג קוד PIN שנשכח או לדלג עליו. הפעולה הזו מוחקת מהמכשיר הזה את ההיסטוריה של הפרופיל, את הסימניות שלו, את סימוני הצפייה שלו ואת פרטי ההתחברות שלו לשירותי מעקב הצפייה.';

  @override
  String get profileForget => 'הסר';

  @override
  String get profileEmpty => 'נקה נתונים';

  @override
  String get profileDelete => 'מחק פרופיל';

  @override
  String profileDeleteTitle(String name) {
    return 'למחוק את הפרופיל $name?';
  }

  @override
  String get profilesResetOthers =>
      'שאר הפרופילים במכשיר הזה יימחקו, עם כל מה שיש בהם.';

  @override
  String get profileDeleteBody =>
      'הפעולה הזו מוחקת את ההיסטוריה של הפרופיל, את הסימניות שלו, את סימוני הצפייה שלו ואת פרטי ההתחברות שלו לשירותי מעקב הצפייה, גם במכשירים האחרים שלך אם הם מסונכרנים.';

  @override
  String get profileKeptApart => 'נשמר בנפרד';

  @override
  String get profileOwnHistory => 'היסטוריה, סימניות, סימוני צפייה';

  @override
  String get profileOwnHistoryNote => 'לכל פרופיל משלו';

  @override
  String get profileOwnTrackers => 'חשבונות מעקב צפייה';

  @override
  String get profileShared =>
      'ההרחבות, ההורדות והגדרות האפליקציה משותפות לכל מי שמשתמש במכשיר הזה.';

  @override
  String get profilePinIsALock =>
      'קוד PIN מונע מאחרים לפתוח פרופיל. הוא לא מצפין שום דבר.';

  @override
  String get profileFaceSmile => 'פרצוף מחייך';

  @override
  String get profileFaceLaugh => 'פרצוף צוחק';

  @override
  String get profileFaceShades => 'פרצוף עם משקפי שמש';

  @override
  String get profileFaceSurprise => 'פרצוף מופתע';

  @override
  String get profileFaceSquint => 'פרצוף מחייך בעיניים עצומות חזק';

  @override
  String get profileFaceWink => 'פרצוף קורץ';

  @override
  String get profileFaceSleep => 'פרצוף מנמנם';

  @override
  String get profileFaceTongue => 'פרצוף מוציא לשון';

  @override
  String get backupAndSync => 'גיבוי וסנכרון';

  @override
  String get backupAndSyncLine => 'שמירת הנתונים שלך בקובץ, או שחזור מקובץ';

  @override
  String get backupAndSyncLineBoth => 'הנתונים שלך בכל המכשירים, או בקובץ';

  @override
  String get backup => 'גיבוי';

  @override
  String get backupSave => 'שמור גיבוי';

  @override
  String get backupSaveLine => 'היסטוריה, סימניות, הרחבות והגדרות בקובץ אחד';

  @override
  String get backupRestoreFrom => 'שחזור מקובץ';

  @override
  String get backupRestoreFromLine => 'קודם רואים מה יש בו';

  @override
  String get backupUndo => 'בטל את השחזור האחרון';

  @override
  String get backupUndoLine => 'אפשרי עד לסגירת SkyStream';

  @override
  String get backupProtect => 'הגנה בסיסמה';

  @override
  String get backupOpenNote =>
      'כל מי שהקובץ אצלו יכול לקרוא אותו. לכן פרטי ההתחברות שלך, מפתחות API, כתובות של תוספים ומה שהרחבות שמרו לא נכללים בו.';

  @override
  String get backupSealedNote =>
      'הכל נכנס לקובץ, גם פרטי ההתחברות שלך. בלי הסיסמה אף אחד לא יכול לפתוח אותו, ואין שום דרך לאפס אותה.';

  @override
  String get backupPasswordAgain => 'הסיסמה, פעם נוספת';

  @override
  String backupPasswordShort(int count) {
    return 'לפחות $count תווים';
  }

  @override
  String get backupPasswordDiffers => 'שתי הסיסמאות לא זהות';

  @override
  String get backupNobody => 'סמן פרופיל';

  @override
  String get backupSaveShort =>
      'לא ניתן היה לקרוא פרטי התחברות או מפתח, והם חסרים בקובץ.';

  @override
  String get backupSaved => 'הגיבוי נשמר';

  @override
  String get backupSaveFailed => 'לא ניתן היה לשמור את הגיבוי';

  @override
  String backupNoneFound(String folder) {
    return 'אין ב-$folder גיבוי ש-SkyStream יכולה לראות';
  }

  @override
  String get backupOtherFile => 'בחר קובץ אחר';

  @override
  String get backupNoWindow => 'במכשיר הזה אין חלון לבחירת קובץ.';

  @override
  String get backupNotOne => 'הקובץ הזה הוא לא גיבוי של SkyStream.';

  @override
  String get backupNewer =>
      'הגיבוי הזה הוא מגרסה חדשה יותר של SkyStream. צריך לעדכן קודם את האפליקציה.';

  @override
  String get backupDamaged => 'הגיבוי הזה פגום או לא שלם.';

  @override
  String get backupTooLarge => 'הקובץ גדול מדי לגיבוי.';

  @override
  String get backupOpenHelp =>
      'הגיבוי הזה מוגן. צריך להקליד את הסיסמה שאיתה הוא נשמר.';

  @override
  String get backupOpen => 'פתיחת גיבוי';

  @override
  String get backupWrongPassword => 'זו לא הסיסמה של הגיבוי';

  @override
  String get backupRestore => 'שחזר';

  @override
  String backupFrom(String system, String date) {
    return 'גיבוי SkyStream מ-$system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'גיבוי SkyStream, $date';
  }

  @override
  String get backupTrust => 'יש לשחזר רק גיבוי שיצרת או שיש לך אמון בו.';

  @override
  String get backupHistory => 'היסטוריה וסימוני צפייה';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count כותרים',
      one: 'כותר אחד',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count פרקים',
      one: 'פרק אחד',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count מאגרים',
      one: 'מאגר אחד',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'נגן, כתוביות, רשת ועוד';

  @override
  String get backupAccountsHold => 'פרטי התחברות, סיסמאות ומפתחות API';

  @override
  String get backupAccountsNone => 'רק בגיבוי עם סיסמה';

  @override
  String get backupNone => 'אין בגיבוי הזה';

  @override
  String get backupHere => 'מה שנמצא עכשיו במכשיר הזה';

  @override
  String get backupKeep => 'השאר והוסף';

  @override
  String get backupKeepNote =>
      'כל מה שכאן נשאר. אם משהו נמצא גם כאן וגם בגיבוי, החדש יותר קובע.';

  @override
  String get backupReplace => 'החלף';

  @override
  String get backupNotWhole =>
      'חלק מהקובץ הזה חסר או לא ניתן לקריאה. לכן אפשר רק להוסיף אותו למה שכאן, ושום דבר לא יוחלף.';

  @override
  String get backupReplaceNote =>
      'מה שמסומן יהיה בדיוק כמו בגיבוי. מה שאין בגיבוי יימחק מהמכשיר הזה.';

  @override
  String get backupReplaceTitle => 'להחליף את מה שנמצא כאן?';

  @override
  String get backupCanUndo => 'אפשר לבטל את זה עד לסגירת SkyStream.';

  @override
  String get backupRestored => 'הגיבוי שוחזר';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count רשומות נוספו',
      one: 'רשומה אחת נוספה',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count השתנו',
      one: 'אחת השתנתה',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count נמחקו',
      one: 'אחת נמחקה',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'הכל כבר היה כאן.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'לא ניתן היה לקרוא $count רשומות.',
      one: 'לא ניתן היה לקרוא רשומה אחת.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'את המאגרים והתוספים האלה צריך להוסיף שוב ידנית, כי הכתובות שלהם לא נמצאות בקובץ: $names';
  }

  @override
  String get backupStartsAnew =>
      'עכשיו SkyStream תופעל מחדש, כדי שפרטי ההתחברות ייכנסו לתוקף.';

  @override
  String get backupRestoreFailed =>
      'לא הכל חזר. כדאי לנסות שוב, או לבטל את השחזור תחת \"גיבוי וסנכרון\".';

  @override
  String get backupUndoTitle => 'לבטל את השחזור האחרון?';

  @override
  String get backupUndoBody =>
      'מה שהגיבוי הוסיף או שינה חוזר למצב שהיה קודם. מה ששינית מאז נשאר. גם הרחבות שהותקנו נשארות.';

  @override
  String get backupUndoKeepsAccounts =>
      'פרטי ההתחברות שלך נשארים כפי שהם עכשיו, כי לא ניתן היה לקרוא את כולם לפני השחזור.';

  @override
  String get backupUndone => 'השחזור בוטל';

  @override
  String get collections => 'אוספים';

  @override
  String get collectionsAllBookmarks => 'כל הסימניות';

  @override
  String get collectionNew => 'אוסף חדש';

  @override
  String get collectionAdd => 'הוסף לאוסף';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count כותרים',
      one: 'כותר אחד',
      zero: 'עדיין אין כותרים',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'שם';

  @override
  String collectionNameFault(int count) {
    return 'צריך לתת לאוסף שם של עד $count תווים.';
  }

  @override
  String get collectionRename => 'שנה שם';

  @override
  String get collectionChangeOrder => 'שנה סדר';

  @override
  String get collectionOrderByRemote =>
      'לוחצים OK כדי להרים כותר, מזיזים אותו עם החיצים ולוחצים שוב OK.';

  @override
  String get fieldPressOk => 'לוחצים OK כדי להקליד';

  @override
  String get collectionOrderByHand => 'אפשר לגרור את הכותרים לסדר הרצוי.';

  @override
  String collectionPlace(int number, int count) {
    return '$number מתוך $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'למחוק את \"$name\"?';
  }

  @override
  String get collectionDeleteKeeps => 'הכותרים שבו נשארים בסימניות שלך.';

  @override
  String get collectionTakeOut => 'הסר מהאוסף הזה';

  @override
  String collectionAdded(String name) {
    return 'נוסף לאוסף \"$name\"';
  }

  @override
  String collectionTakenOut(String name) {
    return 'הוסר מהאוסף \"$name\"';
  }

  @override
  String get collectionEmpty =>
      'כדי להוסיף כותר, צריך לבחור \"הוסף לאוסף\" בתפריט שלו.';

  @override
  String get sync => 'סנכרון';

  @override
  String get syncLine =>
      'היסטוריה, סימניות, סימוני צפייה, הרחבות והגדרות. הכל מוצפן לפני שהוא יוצא מהמכשיר הזה.';

  @override
  String get syncLater => 'השרת לא זמין כרגע. האפליקציה תנסה שוב בעצמה.';

  @override
  String get syncWaiting =>
      'מחובר. כדאי לפתוח את SkyStream גם במכשיר השני שלך, כדי שהנתונים שלו יגיעו לכאן.';

  @override
  String get syncGone =>
      'הסנכרון כבר לא פעיל: הוא הופסק במכשיר אחר, או שהמכשיר הזה לא היה בשימוש זמן רב. כל מה שיש כאן נשאר. כדי להמשיך, צריך להפעיל שוב את הסנכרון או להקליד קוד.';

  @override
  String get syncTooOld =>
      'במכשיר אחר יש גרסה חדשה יותר של SkyStream. כדי להמשיך לסנכרן, צריך לעדכן את האפליקציה גם במכשיר הזה.';

  @override
  String get syncStuck =>
      'הסנכרון לא יכול להימשך: אחסון הסיסמאות של המכשיר הזה נעול, או שאין במכשיר מקום פנוי. האפליקציה תנסה שוב בעצמה.';

  @override
  String get syncHeld =>
      'הסנכרון מושהה, כי SkyStream לא נפתחה כמו שצריך בפעם הקודמת. צריך לסגור את האפליקציה, לפתוח אותה מחדש ואז לנסות שוב.';

  @override
  String get syncNotKept =>
      'המכשיר הזה לא הצליח לשמור את מפתח הסנכרון. אולי אחסון הסיסמאות שלו נעול: צריך לפתוח את הנעילה או להפעיל מחדש את המכשיר, ואז לנסות שוב.';

  @override
  String get syncKeyUnprotected =>
      'האחסון המוגן של המכשיר הזה לא מקבל את מפתח הסנכרון של SkyStream, ולכן הוא נשמר בקובץ ההגדרות של האפליקציה. מי שקורא את הקובץ הזה, כפי שתוכנות אחרות יכולות לעשות ב-Mac, יכול לראות ולשנות את מה שהמכשירים שלך משתפים.';

  @override
  String get syncYourDevices => 'המכשירים שלך';

  @override
  String syncSynced(String when) {
    return 'סונכרן $when';
  }

  @override
  String get syncThisDevice => 'המכשיר הזה';

  @override
  String get syncPhone => 'טלפון';

  @override
  String get syncTablet => 'טאבלט';

  @override
  String get syncTv => 'טלוויזיה';

  @override
  String get syncComputer => 'מחשב';

  @override
  String get syncAdd => 'הוסף מכשיר';

  @override
  String get syncAddLine => 'הצגת קוד לסריקה או להקלדה';

  @override
  String get syncPicture => 'קוד QR, ולידו אותו קוד באותיות ובספרות';

  @override
  String get syncScan => 'צריך לסרוק את קוד ה-QR הזה במכשיר השני';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'אפשר גם לעבור שם אל $settings › $page › $enter ולהקליד את הקוד הזה:';
  }

  @override
  String get syncOnce => 'פועל פעם אחת בלבד, ב-10 הדקות הקרובות';

  @override
  String get syncRanOut => 'תוקף הקוד הזה פג.';

  @override
  String syncCame(String name) {
    return 'המכשיר $name מחובר';
  }

  @override
  String get syncEnter => 'הקלד קוד';

  @override
  String get syncEnterLine => 'ממכשיר שהנתונים שלך נמצאים בו';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'במכשיר שהנתונים שלך נמצאים בו צריך לעבור אל $settings › $page › $add. אחר כך צריך להקליד כאן את הקוד שמופיע על המסך שלו.';
  }

  @override
  String get syncConnecting => 'מתחבר… זה יכול לקחת כמה שניות.';

  @override
  String get syncCodeShort => 'בקוד יש 12 תווים, אותיות וספרות';

  @override
  String get syncCodeWrong =>
      'הקוד הזה לא פועל, או שהוא כבר לא בתוקף. כל קוד פועל פעם אחת בלבד, במשך 10 דקות: אפשר לקבל קוד חדש במכשיר השני.';

  @override
  String get syncTooMany =>
      'יותר מדי ניסיונות מהרשת שלך. צריך לחכות שעה ואז לנסות שוב.';

  @override
  String get syncTooManyToday =>
      'יותר מדי ניסיונות מהרשת שלך להיום. כדאי לנסות שוב מחר.';

  @override
  String get syncFull =>
      'בשרת אין כרגע מקום למכשירים חדשים. כדאי לנסות שוב ביום אחר.';

  @override
  String get syncUnreachable =>
      'לא ניתן להגיע לשרת. כדאי לבדוק את החיבור, או לנסות שוב מאוחר יותר. שום דבר לא השתנה.';

  @override
  String get syncAskTitle => 'לשתף נתונים עם המכשירים שמחוברים לקוד הזה?';

  @override
  String get syncAskShared =>
      'מעכשיו, המכשיר הזה והמכשירים שמחוברים לקוד ישתפו ביניהם היסטוריה, סימניות, סימוני צפייה, פרופילים, הרחבות והגדרות.';

  @override
  String get syncAskHistories =>
      'ההיסטוריה שכאן וההיסטוריה שבמכשירים האחרים יתאחדו, ואי אפשר יהיה להפריד ביניהן שוב.';

  @override
  String syncAskProfile(String name) {
    return 'הפרופיל $name והפרופיל הראשון במכשירים האחרים יהפכו לפרופיל אחד. ההיסטוריות שלהם יתאחדו, ואי אפשר יהיה להפריד ביניהן שוב.';
  }

  @override
  String get syncAskStays =>
      'פרטי ההתחברות, המפתחות, הסיסמאות וההורדות נשארים רק במכשיר הזה.';

  @override
  String get syncAskOwn =>
      'יש להמשיך רק אם הקוד הזה מופיע במכשיר ששייך לך ונמצא עכשיו מולך. אם קיבלת את הקוד ממישהו אחר, האדם הזה יוכל לראות במה צפית ולשנות את זה, וההרחבות שלו יגיעו למכשיר הזה.';

  @override
  String get syncConnect => 'חיבור';

  @override
  String get syncJoined => 'מחובר. הנתונים מהמכשירים האחרים שלך מגיעים ברקע.';

  @override
  String get syncAlready => 'המכשיר הזה כבר מסתנכרן';

  @override
  String syncAlreadyLine(String sync) {
    return 'כדי לחבר אותו למכשירים אחרים, צריך קודם לכבות כאן את \"$sync\".';
  }

  @override
  String get syncOffTitle => 'לכבות את הסנכרון?';

  @override
  String get syncOffLine =>
      'כל מה שיש במכשיר הזה נשאר כאן, והמכשירים האחרים ממשיכים להסתנכרן בלעדיו. אפשר גם להפסיק את הסנכרון בכל המכשירים, ואז יימחק מה ששמור בשרת.';

  @override
  String get syncOffHere => 'רק כאן';

  @override
  String get syncOffAll => 'בכל המכשירים';

  @override
  String get syncAddons => 'להוספה ידנית';

  @override
  String syncAddonsBody(String page, String names) {
    return 'הכתובות שלהם יכולות לכלול מפתח אישי, ולכן הם לא מסונכרנים. אפשר להוסיף אותם תחת $page: $names';
  }

  @override
  String get backupOthersToo =>
      'מה שמשתנה כאן ישתנה גם במכשירים האחרים שלך שמסתנכרנים עם המכשיר הזה.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'כדי להעביר את הנתונים שלך למכשיר אחר, קל יותר להפעיל את \"$sync\": לא צריך קובץ.';
  }

  @override
  String get settingsResetEndsSync =>
      'הסנכרון יופסק במכשיר הזה. במכשירים האחרים שלך נשאר כל מה שיש בהם.';

  @override
  String get backupUndoConfirm => 'בטל את השחזור';

  @override
  String get discordStatus => 'סטטוס ב-Discord';

  @override
  String get discordStatusLine => 'מציג לחברים ב-Discord את הצפייה הנוכחית שלך';

  @override
  String get forYou => 'בשבילך';

  @override
  String get forYouLine => 'שורה במסך הבית לפי הצפייה והסימניות שלך';

  @override
  String get notInterested => 'לא מעניין אותי';

  @override
  String accountPageHelpOpen(String service) {
    return 'צריך לפתוח את הדף של $service ולאשר שם את SkyStream.';
  }

  @override
  String get accountPageHelpTv =>
      'אפשר לסרוק את קוד ה-QR בטלפון, או להיכנס לכתובת בכל מכשיר. אחר כך צריך לאשר שם את SkyStream.';

  @override
  String accountPageNoBrowser(String address) {
    return 'לא נפתח דפדפן. אפשר להיכנס אל $address בכל מכשיר.';
  }

  @override
  String get accountTmdbKeeps => 'רשימת הצפייה והדירוגים שלך נשארים ב-TMDB.';

  @override
  String get tmdbWatchlist => 'רשימת הצפייה ב-TMDB';

  @override
  String get tmdbWatchlistAdd => 'הוסף לרשימת הצפייה ב-TMDB';

  @override
  String get tmdbWatchlistRemove => 'הסר מרשימת הצפייה ב-TMDB';

  @override
  String get tmdbWatchlistEmpty =>
      'כדי להוסיף כותר, צריך לבחור \"הוסף לרשימת הצפייה ב-TMDB\" בתפריט שלו.';

  @override
  String get tmdbRate => 'דרג ב-TMDB';

  @override
  String get tmdbRatingRemove => 'הסר דירוג';

  @override
  String get tmdbRatingRemoved => 'הדירוג הוסר';

  @override
  String tmdbStars(int count) {
    return '$count מתוך 10 כוכבים';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'עכשיו הכל כאן';

  @override
  String get importNewsNotThisTime => 'גם הפעם זה לא הצליח';

  @override
  String get importNewsStartsAnew =>
      'עכשיו SkyStream תופעל מחדש, כדי להציג את מה שעבר.';

  @override
  String get titleOfflineSaved => 'אין חיבור · מוצגות ההורדות שלך';

  @override
  String get server => 'שרת';

  @override
  String get serverLineOurs =>
      'הסנכרון והצפיות המשותפות עוברים דרך השרת של SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'הסנכרון והצפיות המשותפות עוברים דרך $server';
  }

  @override
  String get serverLineNone => 'לסנכרון ולצפיות משותפות: שרת משלך';

  @override
  String get serverHelp =>
      'SkyStream מצפינה הכל לפני שזה יוצא מהמכשיר הזה. אם לא רוצים להשתמש בשרת של SkyStream, אפשר להעלות לרשת שרת משלך בחינם.';

  @override
  String get serverGuide => 'איך מקימים שרת';

  @override
  String get serverUse => 'להשתמש בשרת הזה';

  @override
  String get serverUseOurs => 'להשתמש בשרת של SkyStream';

  @override
  String get serverWantsHttps =>
      'מחוץ לרשת הביתית הכתובת חייבת להתחיל ב-https.';

  @override
  String get serverNotReached =>
      'השרת לא עונה. כדאי לבדוק את הכתובת ואת החיבור.';

  @override
  String get serverOther => 'יש משהו בכתובת הזו, אבל זה לא שרת ל-SkyStream.';

  @override
  String get serverUnready =>
      'השרת הזה לא הוגדר עד הסוף, או שהוא ישן מדי. צריך להריץ שוב את ההתקנה שלו במחשב.';

  @override
  String get serverMoveTitle => 'לצאת מהסנכרון הנוכחי של המכשיר הזה?';

  @override
  String get serverMoveBody =>
      'המכשיר הזה מתחיל סנכרון חדש דרך השרת האחר. כל מה שיש במכשיר הזה נשאר. המכשירים האחרים שלך ממשיכים יחד בלעדיו. אחר כך אפשר להוסיף אותם לסנכרון החדש.';

  @override
  String syncAskServer(String server) {
    return 'הסנכרון של המכשירים האחרים עובר דרך השרת $server, ולא דרך השרת של SkyStream. אז גם המכשיר הזה ישתמש בשרת ההוא, גם לצפיות משותפות.';
  }

  @override
  String get syncAskServerOurs =>
      'הסנכרון של המכשירים האחרים עובר דרך השרת של SkyStream. אז המכשיר הזה ישתמש בו שוב, גם לצפיות משותפות.';

  @override
  String syncOtherServer(String server) {
    return 'אם המכשיר האחר שלך משתמש בשרת אחר, צריך קודם לבחור כאן את אותו שרת ב\"$server\".';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'אם מקלידים את הקוד, צריך קודם להזין שם ב\"$row\" את השרת הזה: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'להתחבר אל $server?';
  }

  @override
  String get partyAskBody =>
      'הצפייה המשותפת הזו לא נמצאת בשרת של SkyStream, אלא בשרת שמישהו מפעיל בעצמו. מי שמפעיל אותו רואה את כתובת האינטרנט שלך ומתי השתתפת, אבל לא כותרים, שמות או הודעות. כדאי להמשיך רק אם ברור לך מי שלח את ההזמנה.';

  @override
  String partyOn(String server) {
    return 'הצפייה המשותפת הזו נמצאת בשרת $server.';
  }

  @override
  String get partyInviteLine =>
      'אפשר לשלוח לאחרים את ההזמנה, או לתת להם לסרוק את התמונה. הקוד לבדו לא מספיק.';

  @override
  String get partyInviteCopy => 'העתק הזמנה';

  @override
  String partyInvitationLink(String title, String link) {
    return 'רוצה לראות איתי את $title ב-SkyStream? פותחים את הקישור הזה, או פותחים את ההגדרות ב-SkyStream, בוחרים \"הצטרפות עם קוד\" ומדביקים אותו שם: $link';
  }

  @override
  String get partyPasteInvitation =>
      'אם היא בשרת משלה, צריך להדביק כאן את ההזמנה המלאה.';

  @override
  String get partyTryOurs => 'לחפש בשרת של SkyStream';

  @override
  String get titleDownloadOnMobileData => 'המכשיר משתמש בנתונים ניידים.';
}
