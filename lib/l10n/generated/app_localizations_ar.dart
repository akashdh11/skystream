// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'العربية';

  @override
  String get home => 'الرئيسية';

  @override
  String get search => 'بحث';

  @override
  String get explore => 'استكشاف';

  @override
  String get exploreAnime => 'استكشاف الأنمي';

  @override
  String get library => 'المكتبة';

  @override
  String get settings => 'الإعدادات';

  @override
  String get extensions => 'الإضافات';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get factoryReset => 'إعادة ضبط كاملة';

  @override
  String get startupError => 'خطأ في بدء التشغيل';

  @override
  String get general => 'عام';

  @override
  String get recordWatchHistory => 'سجل المشاهدة';

  @override
  String get fullScreenMode => 'ملء الشاشة';

  @override
  String get defaultHomeScreen => 'الشاشة الرئيسية الافتراضية';

  @override
  String get player => 'المشغل';

  @override
  String get defaultPlayer => 'المشغل الافتراضي';

  @override
  String get leftGesture => 'إيماءة اليسار';

  @override
  String get rightGesture => 'إيماءة اليمين';

  @override
  String get doubleTapToSeek => 'النقر المزدوج للتقديم/التأخير';

  @override
  String get swipeToSeek => 'السحب للتقديم/التأخير';

  @override
  String get seekDuration => 'مدة القفز';

  @override
  String get defaultResizeMode => 'وضع تغيير الحجم الافتراضي';

  @override
  String get hardwareDecoding => 'فك ترميز العتاد';

  @override
  String get network => 'الشبكة';

  @override
  String get dnsOverHttps => 'DNS عبر HTTPS';

  @override
  String get dohProvider => 'مزود DoH';

  @override
  String get githubProxy => 'وكيل GitHub';

  @override
  String get githubProxySubtitle =>
      'توجيه تنزيلات الإضافات عبر jsDelivr لتجاوز حظر مزوّد الخدمة.';

  @override
  String get manageExtensions => 'إدارة الإضافات';

  @override
  String get resetDataKeepExtensions =>
      'إعادة ضبط البيانات (مع الاحتفاظ بالإضافات)';

  @override
  String get developer => 'المطور';

  @override
  String get developerOptions => 'خيارات المطور';

  @override
  String get about => 'حول';

  @override
  String get version => 'الإصدار';

  @override
  String get openSourceLicences => 'تراخيص البرمجيات مفتوحة المصدر';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream برنامج حر بموجب رخصة GNU GPL v3';

  @override
  String get appLegalese =>
      'حقوق النشر © 2025–2026 للمساهمين في SkyStream.\nSkyStream برنامج حر: يمكنك إعادة توزيعه وتعديله بموجب شروط رخصة GNU العمومية العامة، الإصدار 3. وهو يأتي دون أي ضمان على الإطلاق. وشفرته المصدرية على github.com/akashdh11/skystream.';

  @override
  String get enabled => 'مفعل';

  @override
  String get disabled => 'معطل';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'انضم إلى خادمنا';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'انضم إلى قناتنا';

  @override
  String developedBy(String name) {
    return 'تم التطوير بواسطة $name';
  }

  @override
  String get system => 'النظام';

  @override
  String get dark => 'داكن';

  @override
  String get light => 'فاتح';

  @override
  String get later => 'لاحقاً';

  @override
  String get updateNow => 'التحديث الآن';

  @override
  String get save => 'حفظ';

  @override
  String get cancel => 'إلغاء';

  @override
  String get close => 'إغلاق';

  @override
  String get delete => 'حذف';

  @override
  String get viewDetails => 'عرض التفاصيل';

  @override
  String get clearAll => 'مسح الكل';

  @override
  String get all => 'الكل';

  @override
  String get none => 'لا شيء';

  @override
  String get confirmDownload => 'تأكيد التنزيل';

  @override
  String get downloadNow => 'تنزيل الآن';

  @override
  String get downloadUnavailable => 'التنزيل غير متاح';

  @override
  String get selectAnotherSource => 'اختر مصدراً آخر';

  @override
  String get watchHistoryCleared => 'تم مسح سجل المشاهدة';

  @override
  String get downloadingUpdate => 'جارٍ تنزيل التحديث…';

  @override
  String updateAvailableTag(String tag) {
    return 'التحديث متاح: $tag';
  }

  @override
  String get selectProviderToStart => 'اختر مزوداً لبدء المشاهدة';

  @override
  String get continueWatching => 'مواصلة المشاهدة';

  @override
  String get noInternetConnection => 'لا يوجد اتصال بالإنترنت';

  @override
  String get goToDownloads => 'الانتقال إلى التنزيلات';

  @override
  String get selectProvider => 'اختر المزود';

  @override
  String get searchHint => 'ابحث عن أفلام ومسلسلات…';

  @override
  String get recentSearches => 'عمليات البحث الأخيرة';

  @override
  String removeFromSearchHistory(String query) {
    return 'إزالة $query من سجل البحث';
  }

  @override
  String get noResultsFound => 'لم يتم العثور على نتائج.';

  @override
  String get popularMovies => 'أفلام شعبية';

  @override
  String get popularTVShows => 'مسلسلات تلفزيونية شعبية';

  @override
  String get newMovies => 'أفلام جديدة';

  @override
  String get newTVShows => 'مسلسلات تلفزيونية جديدة';

  @override
  String get featuredMovies => 'أفلام مختارة';

  @override
  String get featuredTVShows => 'مسلسلات تلفزيونية مختارة';

  @override
  String get downloads => 'التنزيلات';

  @override
  String get bookmarks => 'الإشارات المرجعية';

  @override
  String get noDownloadsYet => 'لا توجد تنزيلات بعد';

  @override
  String get deleteAll => 'حذف الكل';

  @override
  String get completed => 'مكتمل';

  @override
  String get statusFinished => 'انتهى';

  @override
  String get statusFailed => 'فشل';

  @override
  String get statusCanceled => 'ملغى';

  @override
  String get statusPaused => 'متوقف مؤقتاً';

  @override
  String get language => 'اللغة';

  @override
  String get english => 'الإنجليزية';

  @override
  String get hindi => 'الهندية';

  @override
  String get kannada => 'الكانادية';

  @override
  String get unknown => 'غير معروف';

  @override
  String get on => 'تشغيل';

  @override
  String get off => 'إيقاف';

  @override
  String get resetDataSubtitle =>
      'مسح الإعدادات والإشارات المرجعية والسجل، مع الاحتفاظ بالإضافات';

  @override
  String get factoryResetSubtitle => 'حذف جميع البيانات والإعدادات والإضافات';

  @override
  String get developerOptionsSubtitle => 'أدوات التصحيح والتشغيل المحلي';

  @override
  String get loading => 'جارٍ التحميل…';

  @override
  String get sec => 'ثانية';

  @override
  String get min => 'دقيقة';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تأخير $count ثانية',
      many: 'تأخير $count ثانية',
      few: 'تأخير $count ثوانٍ',
      two: 'تأخير ثانيتين',
      one: 'تأخير ثانية واحدة',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تقديم $count ثانية',
      many: 'تقديم $count ثانية',
      few: 'تقديم $count ثوانٍ',
      two: 'تقديم ثانيتين',
      one: 'تقديم ثانية واحدة',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'المشغل المدمج';

  @override
  String get customNotSet => 'مخصص (غير محدد)';

  @override
  String get left => 'اليسار';

  @override
  String get right => 'اليمين';

  @override
  String size(int size) {
    return 'الحجم: $size';
  }

  @override
  String get background => 'الخلفية';

  @override
  String get customDohUrlLabel => 'رابط DoH مخصص';

  @override
  String get enterCustomDohUrl => 'أدخل رابط DoH الخاص بك';

  @override
  String get resetDataDialogTitle => 'إعادة ضبط البيانات؟';

  @override
  String get resetDataDialogContent =>
      'سيؤدي هذا إلى مسح الإعدادات والإشارات المرجعية والسجل. ولن تُحذف الإضافات المثبتة.';

  @override
  String get factoryResetDialogTitle => 'إعادة ضبط كاملة؟';

  @override
  String get factoryResetDialogContent =>
      'سيؤدي هذا إلى حذف كل شيء: الإشارات المرجعية والسجل والإعدادات وجميع الإضافات. لا يمكن التراجع عن ذلك.';

  @override
  String get synopsis => 'ملخص';

  @override
  String get noDescription => 'لا يوجد وصف متاح.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'هذا الفيديو تم تنزيله بالفعل. ماذا تريد أن تفعل؟';

  @override
  String get playNow => 'تشغيل الآن';

  @override
  String get upNext => 'التالي';

  @override
  String get no => 'لا';

  @override
  String get downloadPaused => 'التنزيل متوقف مؤقتاً';

  @override
  String get downloading => 'جارٍ التنزيل';

  @override
  String get speed => 'السرعة';

  @override
  String get remaining => 'المتبقي';

  @override
  String get resume => 'استئناف';

  @override
  String get pause => 'إيقاف مؤقت';

  @override
  String get subtitles => 'الترجمات';

  @override
  String get options => 'خيارات';

  @override
  String get noSubtitlesFound => 'لم يتم العثور على مسارات ترجمة';

  @override
  String get playbackSpeed => 'سرعة التشغيل';

  @override
  String get resetDelay => 'إعادة ضبط التأخير';

  @override
  String get resetToDefault => 'إعادة الضبط للافتراضي';

  @override
  String get fontSize => 'حجم الخط';

  @override
  String get textColor => 'لون النص';

  @override
  String get backgroundColor => 'لون الخلفية';

  @override
  String get searchSubtitleNameHint => 'ابحث عن اسم الترجمة…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'إزالة $repoName؟';
  }

  @override
  String get addRepository => 'إضافة مستودع';

  @override
  String get installed => 'مثبت';

  @override
  String get repositories => 'المستودعات';

  @override
  String get install => 'تثبيت';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'تثبيت $pluginName من هذا المستودع؟';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'النسخة التي لديك جاءت من $source. سيُثبَّت مكانها الإصدار $version من $repoName، وبعدها تأتي تحديثاتها من $repoName وحده.';
  }

  @override
  String get error => 'خطأ';

  @override
  String get ok => 'موافق';

  @override
  String get movies => 'الأفلام';

  @override
  String get series => 'المسلسلات';

  @override
  String get anime => 'الأنمي';

  @override
  String get liveStreams => 'قنوات مباشرة';

  @override
  String get debug => 'تصحيح';

  @override
  String get startOver => 'البدء من جديد';

  @override
  String get goBack => 'العودة';

  @override
  String get restartApp => 'إعادة تشغيل التطبيق';

  @override
  String get resolving => 'جارٍ الحل…';

  @override
  String get downloaded => 'تم التنزيل';

  @override
  String get download => 'تنزيل';

  @override
  String get streamUrl => 'رابط البث';

  @override
  String get play => 'تشغيل';

  @override
  String pausedAt(String time) {
    return 'توقف عند $time';
  }

  @override
  String get confirmClearHistory =>
      'هل أنت متأكد أنك تريد إزالة جميع العناصر من سجل المشاهدة؟';

  @override
  String seasonWithNumber(Object number) {
    return 'الموسم $number';
  }

  @override
  String get starting => 'جارٍ البدء…';

  @override
  String percentWatched(int percent) {
    return '$percent% تمت مشاهدته';
  }

  @override
  String get sub => 'ترجمة';

  @override
  String get dub => 'دبلجة';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label م$season ح$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label ح$episode';
  }

  @override
  String get debugTools => 'أدوات التصحيح';

  @override
  String get playLocalVideo => 'تشغيل فيديو محلي';

  @override
  String get playLocalVideoSubtitle => 'تشغيل أي فيديو من الجهاز';

  @override
  String get streamUrlSubtitle => 'التشغيل من رابط شبكة';

  @override
  String get streamTorrent => 'بث تورنت';

  @override
  String get streamTorrentSubtitle => 'اختر ملف تورنت محلي للتشغيل';

  @override
  String get enterVideoUrlHint =>
      'أدخل رابط الفيديو (http أو magnet أو غيرهما)';

  @override
  String get networkStream => 'بث الشبكة';

  @override
  String removedFromHistory(String title) {
    return 'تمت إزالة $title من السجل';
  }

  @override
  String get custom => 'مخصص';

  @override
  String get removeFromHistory => 'إزالة من السجل';

  @override
  String get live => 'مباشر';

  @override
  String get volume => 'الصوت';

  @override
  String get decrease => 'تقليل';

  @override
  String get increase => 'زيادة';

  @override
  String get brightness => 'السطوع';

  @override
  String get fit => 'ملاءمة';

  @override
  String get zoom => 'تكبير';

  @override
  String get stretch => 'تمطيط';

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
    return 'اختر المصدر لـ $playerName';
  }

  @override
  String get goToExtensions => 'الذهاب إلى الإضافات';

  @override
  String get availableSources => 'المصادر المتاحة';

  @override
  String get seasons => 'المواسم';

  @override
  String get episodes => 'الحلقات';

  @override
  String get selectSourceToPlay => 'اختر مصدراً من «المصادر المتاحة» للتشغيل.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString حلقة',
      many: '$countString حلقة',
      few: '$countString حلقات',
      two: 'حلقتان',
      one: 'حلقة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'لم يتم العثور على حلقات';

  @override
  String get local => 'محلي';

  @override
  String get remote => 'عن بعد';

  @override
  String get torrent => 'تورنت';

  @override
  String get unlock => 'فتح القفل';

  @override
  String get lock => 'قفل';

  @override
  String get sources => 'المصادر';

  @override
  String get tracks => 'المسارات';

  @override
  String get content => 'المحتوى';

  @override
  String get stats => 'الإحصائيات';

  @override
  String get resize => 'تغيير الحجم';

  @override
  String get next => 'التالي';

  @override
  String get previous => 'السابق';

  @override
  String get pip => 'صورة داخل صورة';

  @override
  String get rotate => 'تدوير';

  @override
  String get windowed => 'نوافذ';

  @override
  String get fullscreen => 'ملء الشاشة';

  @override
  String get movieDetails => 'تفاصيل الفيلم';

  @override
  String get showDetails => 'تفاصيل المسلسل';

  @override
  String get tagline => 'شعار';

  @override
  String get status => 'الحالة';

  @override
  String get releaseDate => 'تاريخ الإصدار';

  @override
  String get firstAirDate => 'تاريخ أول عرض';

  @override
  String get originalLanguage => 'اللغة الأصلية';

  @override
  String get originCountry => 'بلد المنشأ';

  @override
  String get budgetLabel => 'الميزانية';

  @override
  String get revenueLabel => 'الإيرادات';

  @override
  String get paused => 'متوقف';

  @override
  String get watched => 'تمت مشاهدته';

  @override
  String get watching => 'مشاهدة الآن';

  @override
  String get lastWatched => 'آخر مشاهدة';

  @override
  String get movie => 'فيلم';

  @override
  String get director => 'المخرج';

  @override
  String get creator => 'المبتكر';

  @override
  String get showMore => 'قراءة المزيد';

  @override
  String get showLess => 'عرض أقل';

  @override
  String get viewAll => 'عرض الكل';

  @override
  String get serverError => 'خطأ في الخادم. يرجى المحاولة مرة أخرى لاحقاً.';

  @override
  String get generalError => 'حدث خطأ ما. يرجى المحاولة مرة أخرى.';

  @override
  String get skip => 'تخطي';

  @override
  String get skipIntro => 'تخطي المقدمة';

  @override
  String get skipOutro => 'تخطي النهاية';

  @override
  String get skipRecap => 'تخطي الملخص';

  @override
  String get goLive => 'البث المباشر';

  @override
  String get dismiss => 'إغلاق';

  @override
  String get trying => 'محاولة';

  @override
  String get failed => 'فشل';

  @override
  String get selected => 'مختار';

  @override
  String get playing => 'قيد التشغيل';

  @override
  String get pending => 'قيد الانتظار';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'تفضيل الجودة عبر Wi-Fi والشبكة السلكية';

  @override
  String get mobileQualityPreference => 'تفضيل جودة الهاتف المحمول';

  @override
  String get anyNoPreference => 'أي نوع (لا يوجد تفضيل)';

  @override
  String get accounts => 'الحسابات';

  @override
  String get connectionFailed => 'فشل الاتصال';

  @override
  String get username => 'اسم المستخدم';

  @override
  String get password => 'كلمة المرور';

  @override
  String get apiKey => 'مفتاح API';

  @override
  String get email => 'البريد الإلكتروني';

  @override
  String get openSubtitlesAuthSubtitle =>
      'أدخل بيانات اعتماد حسابك للحصول على حدود أعلى وترجمات خالية من الإعلانات.';

  @override
  String get subDlAuthSubtitle =>
      'أدخل مفتاح SubDL API الخاص بك مباشرة، أو احصل عليه باستخدام بيانات اعتماد حسابك أدناه.';

  @override
  String get subSourceAuthSubtitle =>
      'يعمل SubSource تلقائياً، ولكن يمكنك إضافة مفتاح API رسمي شخصي لتجاوز الافتراضي للحصول على موثوقية أفضل.';

  @override
  String get qualityNotGuaranteed =>
      'الجودة غير مضمونة. تُرتَّب المصادر حسب هذا التفضيل، والمصدر الذي يوفر عدة جودات يعمل بالجودة المفضلة أو بأقرب جودة أدنى منها. ويعتمد التشغيل على ما يوفره المزود فعلاً.';

  @override
  String get keepSourcesOriginalOrder => 'الحفاظ على المصادر في ترتيبها الأصلي';

  @override
  String get openLink => 'فتح الرابط';

  @override
  String get diagnostics => 'التشخيصات';

  @override
  String get viewLogs => 'عرض السجلات';

  @override
  String get viewLogsSubtitle => 'عرض نشاط التطبيق والأخطاء';

  @override
  String get clearCache => 'مسح ذاكرة التخزين المؤقت للصور والفيديو';

  @override
  String get clearCacheSubtitle =>
      'يحرر المساحة التي تشغلها الصور والفيديوهات المخزنة مؤقتاً';

  @override
  String get clearCacheDialogTitle => 'مسح ذاكرة التخزين المؤقت؟';

  @override
  String get clearCacheDialogContent =>
      'سيؤدي هذا إلى حذف ملفات الصور والفيديو المخزنة مؤقتاً. وتبقى تنزيلاتك وإعداداتك وسجلك وإضافاتك.';

  @override
  String get clearCacheNow => 'مسح ذاكرة التخزين المؤقت';

  @override
  String get cacheCleared => 'تم مسح ذاكرة التخزين المؤقت';

  @override
  String get calculating => 'جارٍ الحساب…';

  @override
  String get playerControls => 'أزرار التحكم في المشغل';

  @override
  String get playerControlsSubtitle =>
      'إظهار أزرار التحكم في المشغل أو إخفاؤها';

  @override
  String get showPip => 'زر صورة داخل صورة';

  @override
  String get showResize => 'زر تغيير الحجم';

  @override
  String get showRotate => 'زر التدوير';

  @override
  String get showPlaybackSpeed => 'زر سرعة التشغيل';

  @override
  String get showVolume => 'زر الصوت';

  @override
  String get showEpisodeNavigation => 'زرّا الحلقة السابقة / التالية';

  @override
  String get playerNothingToPlay => 'لا يوجد ما يمكن تشغيله.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'تعذّر تحميل المصادر: $error';
  }

  @override
  String get playerResolutionCancelled => 'تم الإلغاء.';

  @override
  String get playerNoStreamsFound => 'لم يتم العثور على مصادر.';

  @override
  String get playerDrmWidevine =>
      'يستخدم هذا المصدر حماية Widevine DRM، وهي تحتاج إلى وحدة ترخيص غير موجودة في هذا المشغل.';

  @override
  String get playerDrmPlayReady =>
      'يستخدم هذا المصدر حماية PlayReady DRM، وهي تحتاج إلى وحدة ترخيص غير موجودة في هذا المشغل.';

  @override
  String get playerDrmLicenceServer =>
      'يحتاج هذا المصدر إلى مفتاح فك تشفير من خادم تراخيص، ولم يقدّم الخادم مفتاحاً صالحاً.';

  @override
  String get playerDrmUnknown =>
      'هذا المصدر مشفر، ولا يتوفر مفتاح صالح لفك تشفيره.';

  @override
  String playerPlaybackFailed(String error) {
    return 'فشل التشغيل: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'لم يعمل أي من $count مصدر.',
      many: 'لم يعمل أي من $count مصدراً.',
      few: 'لم يعمل أي من $count مصادر.',
      two: 'لم يعمل أي من المصدرين.',
      one: 'المصدر الوحيد لم يعمل.',
      zero: 'لم يعمل أي من $count مصدر.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'لم يعمل أي من $count مصدر – $reason',
      many: 'لم يعمل أي من $count مصدراً – $reason',
      few: 'لم يعمل أي من $count مصادر – $reason',
      two: 'لم يعمل أي من المصدرين – $reason',
      one: 'المصدر الوحيد لم يعمل – $reason',
      zero: 'لم يعمل أي من $count مصدر – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'جارٍ تجهيز التورنت…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return 'النظراء: $connected/$total · $speed · تم تحميل $loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared => 'تعذّر تجهيز التورنت';

  @override
  String get playerReasonNoPlayableAddress => 'المصدر بلا رابط قابل للتشغيل';

  @override
  String get playerReasonLiveFeedDropped => 'انقطع البث المباشر مراراً';

  @override
  String get playerReasonStreamEndedEarly => 'انتهى الفيديو قبل أوانه';

  @override
  String get playerReasonPlaybackError => 'خطأ في التشغيل';

  @override
  String get playerReasonSourceStoppedResponding => 'توقف المصدر عن الاستجابة';

  @override
  String get playerReasonSourceNeverStarted => 'لم يبدأ المصدر أصلاً';

  @override
  String get playerReasonNetworkDropped => 'انقطع الاتصال بالشبكة';

  @override
  String get playerSourceReachable => 'متاح';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'انتهى الفيديو قبل أن يبدأ عرضه';

  @override
  String playerFinished(String title) {
    return 'انتهيت من «$title»';
  }

  @override
  String get playerReconnecting => 'جارٍ إعادة الاتصال…';

  @override
  String get playerWaitingForNetwork => 'في انتظار الشبكة…';

  @override
  String get torrentStats => 'إحصائيات التورنت';

  @override
  String get original => 'الحجم الأصلي';

  @override
  String playerTrackNumber(int id) {
    return 'المسار $id';
  }

  @override
  String get subtitleDelay => 'تأخير الترجمة';

  @override
  String get playerSourceRestoredPrevious =>
      'لم يعمل ذلك المصدر. تمت العودة إلى المصدر السابق.';

  @override
  String get playerTorrentFileNotReady => 'هذا الملف ليس جاهزاً للتشغيل بعد.';

  @override
  String get torrentFiles => 'ملفات التورنت';

  @override
  String get audio => 'الصوت';

  @override
  String get noAudioTracksReported => 'لا توجد مسارات صوتية معروفة';

  @override
  String get loadSubtitleFile => 'تحميل ملف ترجمة';

  @override
  String get searchSubtitlesOnline => 'البحث عبر الإنترنت';

  @override
  String get subtitleLanguage => 'لغة الترجمة';

  @override
  String subtitleSearchFailed(String error) {
    return 'فشل البحث: $error';
  }

  @override
  String get subtitleSearchPrompt => 'ابحث عن عنوان للعثور على ترجمات له.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'لم يتم العثور على ترجمات. جرّب عنواناً آخر أو لغة أخرى، أو تحقق من الاتصال.';

  @override
  String get seedsPeers => 'النظراء / البذور';

  @override
  String get subtitleAppearanceNote =>
      'تظهر التغييرات فوراً. وأثناء تشغيل الفيديو يمكنك إجراؤها أيضاً من «نمط الترجمة» في تبويب «الترجمات» في المشغل.';

  @override
  String get textSize => 'حجم النص';

  @override
  String get subtitleTextColour => 'لون النص';

  @override
  String get resetSubtitleAppearance => 'إعادة ضبط مظهر الترجمة';

  @override
  String get resetSubtitleAppearanceSubtitle => 'العودة إلى نص أبيض بحجم 22';

  @override
  String get subtitlePreviewSample => 'نص حكيم له سر قاطع';

  @override
  String get colorWhite => 'أبيض';

  @override
  String get colorYellow => 'أصفر';

  @override
  String get colorCyan => 'سماوي';

  @override
  String get colorGreen => 'أخضر';

  @override
  String get colorMagenta => 'أرجواني';

  @override
  String get colorRed => 'أحمر';

  @override
  String get colorBlack => 'أسود';

  @override
  String get colorDarkGrey => 'رمادي داكن';

  @override
  String get subtitleStyle => 'نمط الترجمة';

  @override
  String get subtitleBackgroundOpacity => 'عتامة الخلفية';

  @override
  String get subtitleOutline => 'حدود الحروف';

  @override
  String get subtitleOutlineNone => 'بدون';

  @override
  String get subtitleOutlineThin => 'رفيعة';

  @override
  String get subtitleOutlineNormal => 'عادية';

  @override
  String get subtitleOutlineThick => 'سميكة';

  @override
  String get subtitlePosition => 'الموضع';

  @override
  String get subtitlePositionBottom => 'الأسفل';

  @override
  String subtitlePositionRaised(int percent) {
    return 'أعلى بنسبة $percent%';
  }

  @override
  String get subtitleBold => 'خط عريض';

  @override
  String get subtitleFont => 'الخط';

  @override
  String get subtitleFontDefault => 'الافتراضي';

  @override
  String get subtitleFontSerif => 'بزوائد (Serif)';

  @override
  String get subtitleFontMonospace => 'ثابت العرض';

  @override
  String get subtitleTextOpacity => 'عتامة النص';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'الترميز';

  @override
  String get subtitleEncodingAuto => 'تلقائي';

  @override
  String get subtitleEncodingCentralEuropean => 'أوروبا الوسطى';

  @override
  String get subtitleEncodingCyrillic => 'سيريلي';

  @override
  String get subtitleEncodingWestern => 'غربي';

  @override
  String get subtitleEncodingGreek => 'يوناني';

  @override
  String get subtitleEncodingTurkish => 'تركي';

  @override
  String get subtitleEncodingHebrew => 'عبري';

  @override
  String get subtitleEncodingArabic => 'عربي';

  @override
  String get subtitleEncodingBaltic => 'بلطيقي';

  @override
  String get subtitleEncodingVietnamese => 'فيتنامي';

  @override
  String get stepperDecrease => 'تقليل';

  @override
  String get stepperIncrease => 'زيادة';

  @override
  String get playerNowPlaying => 'قيد التشغيل الآن';

  @override
  String get playerQualityFilterDropped =>
      'لا يطابق أي مصدر تفضيل الجودة لديك، لذلك تظهر جميع المصادر.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count بذرة',
      many: '$count بذرة',
      few: '$count بذور',
      two: 'بذرتان',
      one: 'بذرة واحدة',
      zero: 'لا بذور',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'الملفات';

  @override
  String playerSeasonEpisode(int season, int episode) {
    return 'م$season ح$episode';
  }

  @override
  String playerEpisodeNumber(int episode) {
    return 'ح$episode';
  }

  @override
  String playerRuntimeMinutes(int count) {
    return '$count د';
  }

  @override
  String get audioDelay => 'تأخير الصوت';

  @override
  String get subtitleSearchTitleFallback =>
      'لا نتائج لمعرّف هذا العنوان. تظهر بدلاً منها نتائج تطابق الاسم.';

  @override
  String get subtitleSearchSeasonFallback =>
      'لا توجد ترجمات لهذه الحلقة. هذه ترجمات الموسم كله، فتأكد من رقم الحلقة في اسم الملف.';

  @override
  String get sourcesSearching => 'جارٍ البحث في أدوات الاستخراج…';

  @override
  String get sourcesEmptyFiltered =>
      'لا توجد مصادر تطابق عوامل التصفية الحالية.';

  @override
  String get sourcesEmptyAllFailed =>
      'فشلت جميع أدوات الاستخراج. تحقّق من اتصالك أو حدّث أدواتك.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'لم يتم العثور على مصادر. فشل $failed من أصل $total من أدوات الاستخراج.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'لا تحتوي أي من أدواتك على هذا العنوان.';

  @override
  String get subtitleDefault => 'الترجمة افتراضياً';

  @override
  String get subtitleDefaultAuto => 'تلقائي';

  @override
  String get subtitleDefaultAutoDetail =>
      'يبدأ الفيديو بالترجمة التي يحددها مصدره، مع تفضيل لغة الترجمة التي اخترتها إن توفرت فيه.';

  @override
  String get subtitleDefaultOffDetail =>
      'يبدأ الفيديو بلا ترجمة. ويمكنك تشغيلها من قائمة «الترجمات» في المشغل.';

  @override
  String get audioLanguage => 'لغة الصوت';

  @override
  String get audioLanguageAuto => 'تلقائي';

  @override
  String get audioLanguageAutoDetail => 'يبدأ الفيديو بالصوت الذي يحدده مصدره.';

  @override
  String get networkBuffer => 'التحميل المسبق من الشبكة';

  @override
  String playerGettingLinks(String plugin) {
    return 'جارٍ جلب المصادر من $plugin…';
  }

  @override
  String get playerSourceChecking => 'جارٍ الفحص…';

  @override
  String get playerSourceOpening => 'جارٍ الفتح…';

  @override
  String get playerSourceNotChecked => 'لم يُفحص';

  @override
  String get playerReasonNoAnswer => 'لا رد من الرابط';

  @override
  String get playerSourceUnplayable => 'غير قابل للتشغيل';

  @override
  String get playerSourceCannotSeek => 'بلا تقديم';

  @override
  String get playerSourceNotVideo => 'ليس فيديو';

  @override
  String get nuvioPlugins => 'إضافات Nuvio';

  @override
  String get stremioAddons => 'ملحقات Stremio';

  @override
  String get addonSourcesSearchTooltip => 'البحث في المصادر';

  @override
  String get addonSourcesCloseSearchTooltip => 'إغلاق البحث';

  @override
  String get addonSourcesSearchHint => 'ملحق، مزود، جودة…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'إضافات CloudStream';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'تثبيت إضافات CloudStream (.cs3) وإدارتها';

  @override
  String get cloudStreamOn =>
      'يظهر مزودو الإضافات المثبتة في «الرئيسية» وفي البحث وفي قائمة المزودين.';

  @override
  String get cloudStreamOff =>
      'معطل: لا تُحمَّل إضافات CloudStream، ويختفي مزودوها من كل مكان. ولا يُلغى تثبيت أي شيء.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count تحديث متاح',
      many: '$count تحديثاً متاحاً',
      few: '$count تحديثات متاحة',
      two: 'تحديثان متاحان',
      one: 'تحديث واحد متاح',
      zero: '$count تحديث متاح',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'إزالة';

  @override
  String cloudStreamProviders(String names) {
    return 'المزودون: $names';
  }

  @override
  String get cloudStreamUpdate => 'تحديث';

  @override
  String cloudStreamUninstalled(String name) {
    return 'تمت إزالة $name';
  }

  @override
  String get clearanceVerify => 'تحقق';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'جارٍ التحقق لدى $count موقع تلقائياً…',
      many: 'جارٍ التحقق لدى $count موقعاً تلقائياً…',
      few: 'جارٍ التحقق لدى $count مواقع تلقائياً…',
      two: 'جارٍ التحقق لدى موقعين تلقائياً…',
      one: 'جارٍ التحقق لدى موقع واحد تلقائياً…',
      zero: 'جارٍ التحقق لدى $count موقع تلقائياً…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count موقع بحاجة إليك',
      many: '$count موقعاً بحاجة إليك',
      few: '$count مواقع بحاجة إليك',
      two: 'موقعان بحاجة إليك',
      one: 'موقع واحد بحاجة إليك',
      zero: 'لا مواقع بحاجة إليك',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return 'تم التحقق: $count';
  }

  @override
  String checksChecking(int count) {
    return 'قيد التحقق: $count';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تعذّر التحقق لدى $count موقع',
      many: 'تعذّر التحقق لدى $count موقعاً',
      few: 'تعذّر التحقق لدى $count مواقع',
      two: 'تعذّر التحقق لدى موقعين',
      one: 'تعذّر التحقق لدى موقع واحد',
      zero: 'تعذّر التحقق لدى $count موقع',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'جارٍ فتح صفحة التحقق في $site…';
  }

  @override
  String get checksVerifyAll => 'التحقق لدى الكل';

  @override
  String get checksShow => 'إظهار المواقع';

  @override
  String get checksHide => 'إخفاء المواقع';

  @override
  String get checkStateNeedsYou => 'يحتاج إلى تحقق سريع منك';

  @override
  String get checkStateCleared => 'تم التحقق';

  @override
  String get checkStateSearchingAgain => 'تم التحقق · جارٍ البحث من جديد…';

  @override
  String get checkStateUnreachable => 'تعذّر الوصول إلى الموقع';

  @override
  String get checkStateBlocked => 'الموقع يحظر الاتصال؛ جرّب دون VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'يحوّل المتصفح إلى $host؛ قد تحتاج الإضافة إلى تحديث';
  }

  @override
  String get checkStateStillNotCleared => 'لم يتم التحقق بعد';

  @override
  String get checkStateOutdated =>
      'حدّث Android System WebView لاجتياز تحقق هذا الموقع';

  @override
  String get checkStateTooOld =>
      'متصفح هذا الجهاز أقدم من أن يجتاز تحقق هذا الموقع';

  @override
  String get checkStateIneffective =>
      'تم اجتياز التحقق، لكن هذا الموقع ما زال يرفض SkyStream. حاول مرة أخرى بعد بضع دقائق.';

  @override
  String get checkStateKeepsAsking =>
      'يكرر هذا الموقع طلب التحقق. حاول دون VPN أو في وقت لاحق.';

  @override
  String get checkUpdateWebView => 'تحديث';

  @override
  String get checkAskAgain => 'السؤال من جديد';

  @override
  String get checkQuietNote => 'لن يُفتح من تلقاء نفسه';

  @override
  String checkMovedFrom(String site) {
    return 'انتقل من $site';
  }

  @override
  String get checkCloudStreamExtension => 'إضافة من CloudStream';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'جارٍ التحقق لدى $site تلقائياً… $seconds ث';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site يحتاج إلى تحقق سريع';
  }

  @override
  String get extensionSheetCantShow =>
      'لا يمكن عرض هذا الجزء في SkyStream بعد.';

  @override
  String get extensionSheetClose => 'إغلاق';

  @override
  String get extensionSheetForceClose => 'فرض الإغلاق';

  @override
  String get extensionSheetMore => 'المزيد';

  @override
  String extensionSheetError(String error) {
    return 'حدث خطأ في الإضافة: $error';
  }

  @override
  String get extensionSheetFieldHint => 'اكتب هنا';

  @override
  String get extensionCopied => 'تم النسخ';

  @override
  String get extensionOpenLink => 'فتح الرابط';

  @override
  String get swipeAgainToBoost => 'اسحب لأعلى مرة أخرى لتجاوز 100%';

  @override
  String get showStatusOngoing => 'مستمر';

  @override
  String get showStatusCompleted => 'مكتمل';

  @override
  String get comingSoon => 'قريبًا';

  @override
  String episodeAirsOn(String date) {
    return 'يُعرض في $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'الموسم $number: $name';
  }

  @override
  String castLine(String names) {
    return 'طاقم التمثيل: $names';
  }

  @override
  String get actorRoleMain => 'رئيسي';

  @override
  String get actorRoleSupporting => 'ثانوي';

  @override
  String get actorRoleBackground => 'هامشي';

  @override
  String get playerQuality => 'الجودة';

  @override
  String get playerQualityAuto => 'تلقائي';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'تلقائي · $height';
  }

  @override
  String get networkBufferAuto => 'تلقائي (موصى به)';

  @override
  String get networkBufferAutoHint =>
      'يُحدَّد لكل فيديو حسب معدل البت وذاكرة هذا الجهاز.';

  @override
  String get devQoeLog => 'سجل QoE';

  @override
  String get devQoeLogSubtitle => 'يكتب توقيتات التشغيل في سجل التطبيق';

  @override
  String get playerGoLive => 'الانتقال إلى البث المباشر';

  @override
  String playerBehindLive(String time) {
    return 'متأخر $time عن البث المباشر';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return '$width × $height dp · $ratio× — الشاشة';
  }

  @override
  String get windowMinimize => 'تصغير';

  @override
  String get windowMaximize => 'تكبير';

  @override
  String get windowRestore => 'استعادة';

  @override
  String get windowStayOnTop => 'البقاء في المقدمة';

  @override
  String get menuWindow => 'نافذة';

  @override
  String get menuStayOnTop => 'البقاء في المقدمة';

  @override
  String get menuDisableStayOnTop => 'إلغاء البقاء في المقدمة';

  @override
  String get migrationTitle => 'جارٍ تحديث مكتبتك';

  @override
  String get migrationBody =>
      'يحدث هذا مرة واحدة بعد التحديث. وينتقل معك سجلك وإشاراتك المرجعية وتنزيلاتك وإعداداتك.';

  @override
  String migrationProgress(int step, int steps) {
    return 'الخطوة $step من $steps';
  }

  @override
  String get migrationStalled => 'لم يكتمل تحديث مكتبتك في آخر مرتين.';

  @override
  String get storageNewerTitle => 'هذه المكتبة من إصدار أحدث من SkyStream';

  @override
  String get storageNewerBody =>
      'ثبّت أحدث إصدار من SkyStream لفتحها. لم يتغير أي شيء على هذا الجهاز.';

  @override
  String get safeStartNotice =>
      'بدأ SkyStream بلا إضافات بعد فشل بدء تشغيله مرتين.';

  @override
  String get extensionsOffThisLaunch =>
      'الإضافات معطلة في هذا التشغيل لأن التطبيق لم يبدأ كما يجب. وستُحمَّل من جديد في المرة القادمة.';

  @override
  String get checkForUpdates => 'البحث عن تحديثات';

  @override
  String get addAddon => 'إضافة ملحق';

  @override
  String get switchOn => 'تفعيل';

  @override
  String get switchOff => 'تعطيل';

  @override
  String get catalogLastCheckFailed => 'فشل الفحص الأخير';

  @override
  String get catalogErrorNotARepository => 'هذا الرابط لا يؤدي إلى مستودع';

  @override
  String get catalogErrorUnreachable => 'تعذّر الوصول';

  @override
  String get catalogErrorNeedsPerson =>
      'الموقع يطلب التحقق: افتحه وأكمل التحقق';

  @override
  String get catalogErrorTooLarge => 'الحجم أكبر من أن يُحمَّل';

  @override
  String get catalogErrorBadArchive => 'الملف المنزَّل ليس إضافة صالحة';

  @override
  String get catalogErrorIncompatible => 'هذا الإصدار من التطبيق لا يدعم ذلك';

  @override
  String get catalogErrorAlreadyAdded => 'مضاف بالفعل';

  @override
  String get catalogErrorSystemOff => 'فعّل CloudStream أولاً';

  @override
  String get catalogErrorNotListed => 'لم يعد المستودع يوفر ذلك';

  @override
  String get catalogErrorNameClash =>
      'لأداتين من أدوات الاستخراج فيه اسم الملف نفسه';

  @override
  String get catalogErrorUnexpected => 'حدث خطأ ما';

  @override
  String get repositoryGeneric => 'مستودع';

  @override
  String get addonGeneric => 'ملحق';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مستودع جديد',
      many: '$count مستودعاً جديداً',
      few: '$count مستودعات جديدة',
      two: 'مستودعان جديدان',
      one: 'مستودع جديد واحد',
      zero: 'لا مستودعات جديدة',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'ثبّت إضافات للبحث فيها';

  @override
  String get searchSectionLoadFailed => 'تعذّر التحميل';

  @override
  String get extensionFailedTimeout => 'تأخر الرد أكثر من اللازم';

  @override
  String get extensionFailedCheck => 'الموقع يطلب التحقق';

  @override
  String get extensionFailedOffline => 'تعذّر الاتصال';

  @override
  String get extensionCutShort => 'توقف العمل قبل وصول الرد';

  @override
  String get titleMissing => 'إضافة هذا العنوان معطلة أو غير مثبتة';

  @override
  String get titleExtensionFailed => 'تعذّر تحميل إضافة هذا العنوان';

  @override
  String get titleWaiting => 'في انتظار تحميل إضافة هذا العنوان';

  @override
  String get titleNotDescribed => 'لم يقدّم أي ملحق تفاصيل هذا العنوان';

  @override
  String get noStreamsFound => 'لم يتم العثور على مصادر';

  @override
  String get checkingDebrid => 'جارٍ الاستعلام من debrid…';

  @override
  String get titleNeedsTmdbKey => 'هذا العنوان يحتاج إلى مفتاح TMDB';

  @override
  String get titleTmdbKeyRefused => 'رفض TMDB المفتاح';

  @override
  String get titleNoDetails => 'لا تتوفر تفاصيل لهذا العنوان';

  @override
  String get titleNotLinked =>
      'هذا الأنمي غير مرتبط بـ TMDB، لذا لا يمكن العثور على مصادر';

  @override
  String get gridEmpty => 'لا يوجد ما يُعرض هنا';

  @override
  String get gridLoadFailed => 'تعذّر تحميل هذه القائمة';

  @override
  String get gridMoreFailed => 'تعذّر تحميل المزيد';

  @override
  String get gridUnavailable => 'هذه القائمة غير متاحة';

  @override
  String get chooseProvider => 'اختر مزوداً';

  @override
  String get homeFirstRunTitle => 'أضف مزوداً لبدء المشاهدة';

  @override
  String get homeFirstRunBody =>
      'لا يتضمن SkyStream أي محتوى. المحتوى يأتي من المزودين، والمزودون من مستودعات تضيفها.';

  @override
  String get homeStepAddRepository => 'أضف مستودعاً';

  @override
  String get homeStepInstallProvider => 'ثبّت مزوداً';

  @override
  String get homeSelectBody =>
      'اختر مزوداً لملء «الرئيسية»، أو ثبّت واحداً من «الإضافات».';

  @override
  String get homeNothingTitle => 'لا شيء في «الرئيسية»';

  @override
  String get homeNothingBody =>
      'لا يُعرض أي مزود هنا. اختر واحداً، أو ابحث عما تشاهده في «استكشاف».';

  @override
  String get exploreTitles => 'استكشاف العناوين';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider غير متاح';
  }

  @override
  String get homeUnavailableBody =>
      'ربما أُزيل أو عُطّل، أو فشل تحميله. ويبقى هو المختار في «الرئيسية».';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'تعذّر تحميل $provider';
  }

  @override
  String get youreOffline => 'أنت غير متصل بالإنترنت';

  @override
  String get wifiSignInTitle => 'شبكة Wi-Fi هذه تتطلب تسجيل الدخول';

  @override
  String get wifiSignInBody => 'لن يُحمَّل أي شيء حتى تسجّل الدخول.';

  @override
  String get wifiSignInOpen => 'الدخول إلى Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'تعذّر فتح صفحة تسجيل الدخول. افتح إعدادات Wi-Fi في جهازك.';

  @override
  String homeProviderEmpty(String provider) {
    return 'ليس لدى $provider ما يعرضه';
  }

  @override
  String get homeOfflineSaved => 'غير متصل · عناوين المرة السابقة';

  @override
  String get homeUpdateFailedSaved => 'تعذّر التحديث · عناوين المرة السابقة';

  @override
  String get homeOneProviderAtATime =>
      'تعرض «الرئيسية» مزوداً واحداً في كل مرة';

  @override
  String get homeShowNothing => 'عدم عرض أي شيء في «الرئيسية»';

  @override
  String get searchProviders => 'البحث عن مزود';

  @override
  String get addToBookmarks => 'إضافة إلى الإشارات المرجعية';

  @override
  String get removeFromBookmarks => 'إزالة من الإشارات المرجعية';

  @override
  String get bookmarkAddFailed => 'تعذّرت الإضافة إلى الإشارات المرجعية';

  @override
  String get moreOptions => 'المزيد من الخيارات';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number من $count';
  }

  @override
  String get homePauseSlideshow => 'إيقاف عرض الشرائح مؤقتاً';

  @override
  String get homePlaySlideshow => 'تشغيل عرض الشرائح';

  @override
  String get homeMoreInfo => 'مزيد من المعلومات';

  @override
  String get viewDetailsAction => 'عرض التفاصيل';

  @override
  String get clearWatchHistoryTitle => 'مسح سجل المشاهدة؟';

  @override
  String get clearWatchHistoryBody =>
      'سيؤدي هذا إلى إزالة كل ما شاهدته من «السجل» ومن «مواصلة المشاهدة». وتبقى الإشارات المرجعية والتنزيلات.';

  @override
  String homeMinutesLeft(int minutes) {
    return 'بقي $minutes د';
  }

  @override
  String get homeLiveChannel => 'قناة مباشرة';

  @override
  String get removeFromHistoryAction => 'إزالة من السجل';

  @override
  String get removeFromTraktAction => 'إزالة من Trakt';

  @override
  String get syncedFromTrakt => 'مُزامَن من Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'إزالة «$title» من Trakt؟';
  }

  @override
  String get removeFromTraktBody =>
      'سيؤدي هذا إلى إزالة موضع التوقف من حسابك في Trakt على كل جهاز يتزامن معه. ويبقى سجلك على هذا الجهاز.';

  @override
  String get syncedRemoveFailed => 'تعذّرت الإزالة من Trakt';

  @override
  String searchResultsFor(String query) {
    return 'نتائج البحث عن «$query»';
  }

  @override
  String get searchScopeAll => 'جميع المزودين';

  @override
  String searchOnlyProvider(String provider) {
    return '$provider فقط';
  }

  @override
  String get searchClearQuery => 'مسح البحث';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· لا شيء';

  @override
  String get searchChipFailed => 'فشل';

  @override
  String get searchChipFailedRetry => 'فشل · إعادة المحاولة';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · إعادة المحاولة';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نتيجة',
      many: '$count نتيجة',
      few: '$count نتائج',
      two: 'نتيجتان',
      one: 'نتيجة واحدة',
      zero: 'لا نتائج',
    );
    return '$provider، $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider، جارٍ البحث';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider، لا نتائج';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider، تعذّر البحث';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider، تعذّر البحث. إعادة المحاولة';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نتيجة',
      many: '$count نتيجة',
      few: '$count نتائج',
      two: 'نتيجتان',
      one: 'نتيجة واحدة',
      zero: 'لا نتائج',
    );
    return '$provider، $_temp0 حتى الآن. إعادة المحاولة';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نتيجة',
      many: '$count نتيجة',
      few: '$count نتائج',
      two: 'نتيجتان',
      one: 'نتيجة واحدة',
      zero: 'لا نتائج',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'مباشر';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'ابحث لدى مزوديك';

  @override
  String searchNoResultsFor(String query) {
    return 'لا نتائج للبحث عن «$query»';
  }

  @override
  String get searchAllProviders => 'البحث في الكل';

  @override
  String get searchFailedTitle => 'لم ينجح البحث';

  @override
  String get searchSuggestions => 'اقتراحات';

  @override
  String get searchClearRecents => 'مسح';

  @override
  String get searchClearRecentsTitle => 'مسح عمليات البحث الأخيرة؟';

  @override
  String get searchClearRecentsBody =>
      'ستُمسح من «بحث» ومن البحث في «استكشاف» أيضاً.';

  @override
  String searchFillSuggestion(String title) {
    return 'وضع «$title» في حقل البحث';
  }

  @override
  String get clearRecentSearches => 'مسح عمليات البحث الأخيرة';

  @override
  String get searchBackClears => 'زر الرجوع يمسح البحث';

  @override
  String get letterGridSpace => 'مسافة';

  @override
  String get letterGridBackspace => 'حذف الحرف الأخير';

  @override
  String get letterGridKeyboard => 'لوحة مفاتيح النظام';

  @override
  String get exploreFilters => 'عوامل التصفية';

  @override
  String exploreFiltersActive(int count) {
    return 'عوامل التصفية، المفعل منها $count';
  }

  @override
  String get exploreGenre => 'التصنيف';

  @override
  String get exploreYear => 'السنة';

  @override
  String get exploreRating => 'التقييم';

  @override
  String get exploreTitleLanguage => 'لغة العنوان';

  @override
  String get exploreAnyGenre => 'أي تصنيف';

  @override
  String get exploreAnyYear => 'أي سنة';

  @override
  String get exploreAnyRating => 'أي تقييم';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating نجوم فأكثر';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'اللغة: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'لغة العنوان: $language';
  }

  @override
  String get exploreClear => 'مسح';

  @override
  String get exploreDone => 'تم';

  @override
  String get exploreRemoveFilter => 'إزالة عامل التصفية';

  @override
  String get exploreTitleRomaji => 'روماجي';

  @override
  String get exploreTitleNative => 'الأصلية';

  @override
  String get exploreTrendingTvShows => 'مسلسلات تلفزيونية رائجة';

  @override
  String get exploreAiringToday => 'يُعرض اليوم';

  @override
  String get exploreAnimeTrending => 'الرائج الآن';

  @override
  String get exploreAnimeAiredRecently => 'بدأ عرضه مؤخراً';

  @override
  String get exploreAnimeTopSeason => 'الأفضل هذا الموسم';

  @override
  String get exploreAnimeBestLastSeason => 'أفضل الموسم الماضي';

  @override
  String get exploreNeedsTmdbKey => 'يحتاج «استكشاف» إلى مفتاح TMDB';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'تأتي الأفلام والمسلسلات من TMDB. أما الأنمي وStremio فلا يحتاجان إلى مفتاح.';

  @override
  String get exploreRowFailed => 'تعذّر تحميل هذا الصف';

  @override
  String get exploreLoadFailed => 'تعذّر تحميل «استكشاف»';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'تعذّر الوصول إلى TMDB، لذا لا يمكن العثور على مصادر';

  @override
  String get sourcesCached => 'مخزّن';

  @override
  String get sourcesOpensApp => 'يفتح تطبيقاً';

  @override
  String get libraryHistory => 'السجل';

  @override
  String get libraryNoDownloadsHint =>
      'تعمل هنا الأفلام والحلقات التي تنزّلها، حتى دون اتصال.';

  @override
  String get libraryNoBookmarks => 'لا توجد إشارات مرجعية بعد';

  @override
  String get libraryNoBookmarksHint =>
      'أضف إشارة مرجعية من صفحة تفاصيل العنوان فيظهر هنا.';

  @override
  String get libraryNoHistory => 'لا شيء هنا بعد';

  @override
  String get libraryNoHistoryHint => 'يظهر هنا ما تشاهده.';

  @override
  String get libraryDownloadsFailed => 'تعذّر تحميل تنزيلاتك';

  @override
  String get libraryBookmarksFailed => 'تعذّر تحميل إشاراتك المرجعية';

  @override
  String get libraryHistoryFailed => 'تعذّر تحميل سجلك';

  @override
  String get bookmark => 'إشارة مرجعية';

  @override
  String get settingsFullScreenLine =>
      'يملأ التطبيق الشاشة ويستخدم المشغل تخطيط التلفزيون. مناسب لكمبيوتر موصول بتلفزيون.';

  @override
  String get settingsGeneralLine => 'اللغة، تبويب البداية، سجل المشاهدة';

  @override
  String get settingsSystemDefault => 'لغة النظام';

  @override
  String get settingsWatchHistoryOn => 'تعتمد عليه «مواصلة المشاهدة»';

  @override
  String get searchChipSiteCheck => 'تحقق الموقع';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider، في انتظار تحقق الموقع';
  }

  @override
  String get searchCheckStateChecking => 'جارٍ التحقق تلقائياً…';

  @override
  String get searchCheckStateOpening => 'جارٍ فتح صفحة التحقق…';

  @override
  String get sourcesOpen => 'فتح';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return 'حظر $host هذا الاتصال؛ جرّب دون VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return 'رد $host بالخطأ $status';
  }

  @override
  String get extensionNotHandled => 'هذا النوع من العناوين غير مدعوم';

  @override
  String sourcesOfSystem(String system) {
    return 'مصادر $system';
  }

  @override
  String get sourcesAsking => 'جارٍ البحث في الملحقات…';

  @override
  String get sourcesSearchingLinks => 'جارٍ البحث عن مصادر…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links مصدر',
      many: '$links مصدراً',
      few: '$links مصادر',
      two: 'مصدران',
      one: 'مصدر واحد',
      zero: 'لا مصادر',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons ملحق',
      many: '$addons ملحقاً',
      few: '$addons ملحقات',
      two: 'ملحقين',
      one: 'ملحق واحد',
      zero: '$addons ملحق',
    );
    return '$_temp0 من $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم العثور على $count مصدر',
      many: 'تم العثور على $count مصدراً',
      few: 'تم العثور على $count مصادر',
      two: 'تم العثور على مصدرين',
      one: 'تم العثور على مصدر واحد',
      zero: 'لم يتم العثور على مصادر',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مصدر',
      many: '$count مصدراً',
      few: '$count مصادر',
      two: 'مصدران',
      one: 'مصدر واحد',
      zero: 'لا مصادر',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مصدر',
      many: '$count مصدراً',
      few: '$count مصادر',
      two: 'مصدران',
      one: 'مصدر واحد',
      zero: 'لا مصادر',
    );
    return '$_temp0، غير متاح: $unavailable';
  }

  @override
  String sourcesWorking(int count) {
    return 'يعمل: $count';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return 'يعمل: $working، غير متاح: $unavailable';
  }

  @override
  String sourcesUnavailable(int count) {
    return 'غير متاح: $count';
  }

  @override
  String get sourcesTopPick => 'الخيار الأفضل';

  @override
  String sourcesReady(int count) {
    return 'جاهز للتشغيل ($count)';
  }

  @override
  String get sourcesTested => 'مفحوص';

  @override
  String get sourcesDirect => 'رابط مباشر';

  @override
  String get sourcesNoneForTitle => 'لا مصادر لهذا العنوان';

  @override
  String get sourcesWaiting => 'في الانتظار…';

  @override
  String sourcesBlocked(int status) {
    return 'محظور ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'غير موجود ($status)';
  }

  @override
  String get sourcesUnreachable => 'تعذّر الوصول';

  @override
  String get sourcesTimedOut => 'انتهت المهلة';

  @override
  String get sourcesClearFilters => 'مسح عوامل التصفية';

  @override
  String get sourcesEmptyNoneOn =>
      'لا يوجد ملحق مفعل ولا أداة استخراج مفعلة للعثور على مصادر. أضف ما يلزم من «الإضافات».';

  @override
  String get sourcesEmptyNoId =>
      'ليس لهذا العنوان معرّف TMDB أو IMDb، لذا لا يمكن العثور على مصادر';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'لا يوفر أي من ملحقاتك مصادر لهذا النوع من العناوين.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'لا توفر أي من أدوات الاستخراج لديك مصادر لهذا النوع من العناوين.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'لا يوفر أي من ملحقاتك أو أدوات الاستخراج لديك مصادر لهذا النوع من العناوين.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'لم يجد أي ملحق مصادر لهذا العنوان.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'لم يجد أي ملحق ولا أي أداة استخراج مصادر لهذا العنوان.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'فشلت جميع الملحقات. تحقق من اتصالك أو حدّث ملحقاتك.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'فشلت جميع الملحقات وأدوات الاستخراج. تحقق من اتصالك أو حدّث إضافاتك.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'لم يتم العثور على مصادر. فشل $failed من أصل $total من الملحقات.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'لم يتم العثور على مصادر. فشل $failed من أصل $total من الملحقات وأدوات الاستخراج.';
  }

  @override
  String get bookmarkRemoved => 'تمت الإزالة من الإشارات المرجعية';

  @override
  String get libraryUndo => 'تراجع';

  @override
  String get libraryCantOpen => 'لا يمكن فتح هذا العنوان من هنا.';

  @override
  String get libraryRemoveFailed => 'تعذّرت الإزالة. حاول مرة أخرى.';

  @override
  String get libraryStillLoading =>
      'ما زال تحميل الإضافات جارياً. حاول مرة أخرى بعد لحظات.';

  @override
  String get historyTitle => 'سجل المشاهدة';

  @override
  String get historyOff => 'سجل المشاهدة معطل، لذا لا يُضاف أي جديد.';

  @override
  String get libraryDownloadQueue => 'قائمة التنزيل';

  @override
  String get libraryInProgress => 'غير مكتمل';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'جارٍ التنزيل: $countString';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'في قائمة الانتظار: $countString';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'بالانتظار: $countString';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'متوقف مؤقتاً: $countString';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'فشل: $countString';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'اكتمل: $countString';
  }

  @override
  String get libraryStatusQueued => 'في قائمة الانتظار';

  @override
  String get libraryStatusStarting => 'جارٍ البدء';

  @override
  String get libraryStatusWaiting => 'بالانتظار';

  @override
  String get libraryReasonNoSpace => 'المساحة غير كافية';

  @override
  String get libraryReasonConnection => 'انقطع الاتصال';

  @override
  String get libraryReasonNoAccess => 'لا إذن للوصول إلى المجلد';

  @override
  String get libraryReasonLink => 'لم يعد الرابط يعمل';

  @override
  String get libraryReasonNoLink => 'لم يتم العثور على مصدر';

  @override
  String get libraryFindsLink => 'جارٍ البحث عن رابط جديد';

  @override
  String get libraryReasonUnsupported => 'لا يمكن حفظ هذا النوع';

  @override
  String get libraryFileGone => 'الملف غير موجود. نُقل أو حُذف.';

  @override
  String get libraryFileOutOfReach =>
      'يتعذّر الوصول إلى مجلده. هل البطاقة أو القرص موصول؟';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'إظهار الحلقات';

  @override
  String get libraryHideEpisodes => 'إخفاء الحلقات';

  @override
  String libraryArrived(String received, String total) {
    return '$received من $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received من نحو $total';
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
    return 'نحو $size';
  }

  @override
  String get settingsGroupPreferences => 'التفضيلات';

  @override
  String get settingsGroupApp => 'التطبيق';

  @override
  String get settingsSkystreamLine => 'المستودعات وإضافاتها';

  @override
  String get settingsNuvioLine => 'أدوات استخراج تعثر على المصادر';

  @override
  String get settingsStremioLine => 'كتالوجات ومصادر وترجمات';

  @override
  String get settingsAppLine => 'خيارات المطور';

  @override
  String get settingsAboutLine => 'المطور، المجتمع، الإصدار';

  @override
  String get settingsNotSaved => 'تعذّر حفظ هذا. يبقى سارياً حتى تغلق التطبيق.';

  @override
  String get settingsSkystream => 'مزودو SkyStream';

  @override
  String get settingsApp => 'بيانات التطبيق والمطور';

  @override
  String sourceNumber(int number) {
    return 'المصدر $number';
  }

  @override
  String get librarySelect => 'تحديد';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'تم تحديد $countString';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'تم تحديد $selectedString من $countString';
  }

  @override
  String get librarySelectAll => 'تحديد الكل';

  @override
  String get libraryDeselectAll => 'إلغاء تحديد الكل';

  @override
  String get libraryCancelSelection => 'إلغاء التحديد';

  @override
  String get librarySelectDone => 'تم';

  @override
  String get libraryDeleteSelected => 'حذف المحدد';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'حذف $countString';
  }

  @override
  String get libraryDeleteOne => 'حذف هذا التنزيل؟';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'حذف $countString حلقة؟',
      many: 'حذف $countString حلقة؟',
      few: 'حذف $countString حلقات؟',
      two: 'حذف حلقتين؟',
      one: 'حذف حلقة واحدة؟',
      zero: 'حذف $countString حلقة؟',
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
      other: 'حذف $countString تنزيل؟',
      many: 'حذف $countString تنزيلاً؟',
      few: 'حذف $countString تنزيلات؟',
      two: 'حذف تنزيلين؟',
      one: 'حذف تنزيل واحد؟',
      zero: 'حذف $countString تنزيل؟',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return 'سيتم حذف «$name» من هذا الجهاز.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'سيتم حذفها من هذا الجهاز.',
      many: 'سيتم حذفها من هذا الجهاز.',
      few: 'سيتم حذفها من هذا الجهاز.',
      two: 'سيتم حذفهما من هذا الجهاز.',
      one: 'سيتم حذفه من هذا الجهاز.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'سيوفر ذلك $size من المساحة.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'ما تم تنزيله من «$name» سيُحذف.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ما تم تنزيله منها سيُحذف.',
      many: 'ما تم تنزيله منها سيُحذف.',
      few: 'ما تم تنزيله منها سيُحذف.',
      two: 'ما تم تنزيله منهما سيُحذف.',
      one: 'ما تم تنزيله منه سيُحذف.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'إزالة من القائمة؟';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'لم تعد ملفاتها موجودة.',
      many: 'لم تعد ملفاتها موجودة.',
      few: 'لم تعد ملفاتها موجودة.',
      two: 'لم يعد ملفاهما موجودين.',
      one: 'لم يعد ملفه موجوداً.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'يتعذّر الوصول إلى ملفاتها الآن، لذا تبقى في مكانها.',
      many: 'يتعذّر الوصول إلى ملفاتها الآن، لذا تبقى في مكانها.',
      few: 'يتعذّر الوصول إلى ملفاتها الآن، لذا تبقى في مكانها.',
      two: 'يتعذّر الوصول إلى ملفيهما الآن، لذا يبقيان في مكانهما.',
      one: 'يتعذّر الوصول إلى ملفه الآن، لذا يبقى في مكانه.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'تعذّر حذف «$name»';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تعذّر حذف $count تنزيل',
      many: 'تعذّر حذف $count تنزيلاً',
      few: 'تعذّر حذف $count تنزيلات',
      two: 'تعذّر حذف تنزيلين',
      one: 'تعذّر حذف تنزيل واحد',
      zero: 'تعذّر حذف $count تنزيل',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تبقى ملفاتها في مكانها. هل تريد إزالتها من القائمة فقط؟',
      many: 'تبقى ملفاتها في مكانها. هل تريد إزالتها من القائمة فقط؟',
      few: 'تبقى ملفاتها في مكانها. هل تريد إزالتها من القائمة فقط؟',
      two: 'يبقى ملفاهما في مكانهما. هل تريد إزالتهما من القائمة فقط؟',
      one: 'يبقى ملفه في مكانه. هل تريد إزالته من القائمة فقط؟',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'الإبقاء';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'يبقى $count تنزيل في القائمة. يتعذّر الوصول إلى مجلداتها الآن.',
      many: 'يبقى $count تنزيلاً في القائمة. يتعذّر الوصول إلى مجلداتها الآن.',
      few: 'تبقى $count تنزيلات في القائمة. يتعذّر الوصول إلى مجلداتها الآن.',
      two: 'يبقى تنزيلان في القائمة. يتعذّر الوصول إلى مجلديهما الآن.',
      one: 'يبقى تنزيل واحد في القائمة. يتعذّر الوصول إلى مجلده الآن.',
      zero: 'يبقى $count تنزيل في القائمة. يتعذّر الوصول إلى مجلداتها الآن.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تعذّر حذف $count تنزيل، وستبقى في القائمة.',
      many: 'تعذّر حذف $count تنزيلاً، وستبقى في القائمة.',
      few: 'تعذّر حذف $count تنزيلات، وستبقى في القائمة.',
      two: 'تعذّر حذف تنزيلين، وسيبقيان في القائمة.',
      one: 'تعذّر حذف تنزيل واحد، وسيبقى في القائمة.',
      zero: 'تعذّر حذف $count تنزيل، وستبقى في القائمة.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'لا يمكن إزالة ذلك بعد. حاول مرة أخرى بعد لحظات.';

  @override
  String get libraryDeleted => 'تم الحذف';

  @override
  String get libraryCancelDownload => 'إلغاء التنزيل';

  @override
  String get libraryCancelQuestion => 'إلغاء هذا التنزيل؟';

  @override
  String libraryCancelBody(String size) {
    return 'سيتم حذف $size منه.';
  }

  @override
  String get libraryDownloadFailed => 'فشل التنزيل';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تعذّر بدء $count تنزيل. حاول مرة أخرى.',
      many: 'تعذّر بدء $count تنزيلاً. حاول مرة أخرى.',
      few: 'تعذّر بدء $count تنزيلات. حاول مرة أخرى.',
      two: 'تعذّر بدء تنزيلين. حاول مرة أخرى.',
      one: 'تعذّر بدء التنزيل. حاول مرة أخرى.',
      zero: 'تعذّر بدء $count تنزيل. حاول مرة أخرى.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'يبدأ عند اكتمال تنزيل آخر.';

  @override
  String get libraryWaits => 'يُستأنف التنزيل من تلقاء نفسه.';

  @override
  String get libraryWaitsNetwork =>
      'لا يوجد اتصال. يُستأنف التنزيل من تلقاء نفسه.';

  @override
  String get libraryWaitsBusy => 'الموقع مشغول. يُستأنف التنزيل من تلقاء نفسه.';

  @override
  String get libraryOnlyWhileOpen =>
      'لا يستمر التنزيل إلا إذا كان SkyStream مفتوحاً.';

  @override
  String get libraryReasonTooLarge => 'هذا القرص لا يقبل ملفات أكبر من 4 GB';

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
    return '$hours س $minutes د';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes د';
  }

  @override
  String get libraryTimeSoon => 'أقل من دقيقة';

  @override
  String get libraryPauseAll => 'إيقاف الكل مؤقتاً';

  @override
  String get libraryResumeAll => 'استئناف الكل';

  @override
  String get libraryDownloadAgain => 'التنزيل من جديد';

  @override
  String get libraryWaitingNetwork => 'لا يوجد اتصال';

  @override
  String get libraryWaitingBusy => 'الموقع مشغول';

  @override
  String libraryTimeLeft(String time) {
    return 'بقي $time';
  }

  @override
  String get playerReasonUnsupported =>
      'هذا النوع من المصادر لا يعمل على هذا الجهاز';

  @override
  String get homePreviousSlide => 'الشريحة السابقة';

  @override
  String get homeNextSlide => 'الشريحة التالية';

  @override
  String get bookmarkAdded => 'تمت الإضافة إلى الإشارات المرجعية';

  @override
  String syncedRemoved(String title) {
    return 'تمت إزالة «$title» من Trakt';
  }

  @override
  String get exploreSource => 'مصدر «استكشاف»';

  @override
  String get exploreSourceMovies => 'الأفلام والمسلسلات';

  @override
  String get exploreSourceMoviesFrom => 'أفلام ومسلسلات من TMDB';

  @override
  String get exploreSourceAnimeFrom => 'أنمي من AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'مصدر «استكشاف»: $source';
  }

  @override
  String get exploreFilterOn => 'عامل التصفية مفعل';

  @override
  String get searchProvidersNone => 'لا يوجد مزود مطابق';

  @override
  String get homeRefresh => 'إعادة التحميل';

  @override
  String get exploreHeroFailed => 'تعذّر تحميل هذه العناوين';

  @override
  String get exploreNothingMatches => 'لا شيء يطابق عوامل التصفية هذه';

  @override
  String get exploreNothingHere => 'لا شيء هنا الآن';

  @override
  String get settingsGroupAccounts => 'الحسابات والشبكة';

  @override
  String get settingsLinkElsewhere => 'افتح هذا الرابط على هاتفك أو الكمبيوتر';

  @override
  String get settingsLinkNotOpened => 'تعذّر فتح هذا الرابط';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'الحلقة $number';
  }

  @override
  String get titleEpisodeNoName => 'حلقة';

  @override
  String titleEpisodesInRange(String range) {
    return 'الحلقات $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'التقييم $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count دقيقة',
      many: '$count دقيقة',
      few: '$count دقائق',
      two: 'دقيقتان',
      one: 'دقيقة واحدة',
      zero: '$count دقيقة',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'بقيت $count دقيقة',
      many: 'بقيت $count دقيقة',
      few: 'بقيت $count دقائق',
      two: 'بقيت دقيقتان',
      one: 'بقيت دقيقة واحدة',
      zero: 'بقيت $count دقيقة',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player غير مثبت، لذا تم التشغيل في المشغل المدمج.';
  }

  @override
  String titlePlayerFailed(String player) {
    return 'تعذّر على $player فتح هذا المصدر، لذا تم التشغيل في المشغل المدمج.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return 'قد لا يشغّل $player هذا المصدر.';
  }

  @override
  String get sourcesRefresh => 'إعادة التحميل';

  @override
  String get sourcesDetails => 'التفاصيل';

  @override
  String get sourcesDetailsHide => 'إخفاء';

  @override
  String sourcesStatusAddons(int count) {
    return 'حالة الملحقات · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'أدوات استخراج Nuvio · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'الملحقات وأدوات الاستخراج · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'المعرّفات المجرَّبة: $ids';
  }

  @override
  String get sourcesCopy => 'نسخ';

  @override
  String get sourcesCopied => 'تم نسخ التشخيصات';

  @override
  String get sourcesWhy => 'لماذا؟';

  @override
  String get sourcesNoLink => 'ليس لهذا المصدر رابط صالح.';

  @override
  String sourcesOpenFailed(String name) {
    return 'تعذّر فتح $name.';
  }

  @override
  String get seasonSpecials => 'حلقات خاصة';

  @override
  String get libraryNoticeRunning => 'جارٍ التنزيل';

  @override
  String get libraryNoticeFinished => 'تم التنزيل';

  @override
  String get libraryNoticeStopped => 'توقف التنزيل. افتح SkyStream للمتابعة.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'مشاهدة جماعية';

  @override
  String get partyStart => 'بدء مشاهدة جماعية';

  @override
  String get partyAbout =>
      'يشغّل كل شخص الفيديو من إضافاته. تشاهدون اللحظة نفسها معاً، والإيقاف المؤقت والدردشة مشتركان بينكم.';

  @override
  String get partyCode => 'رمز الانضمام';

  @override
  String get partyShare => 'مشاركة';

  @override
  String partyInvitation(String title, String code) {
    return 'لنشاهد $title معاً على SkyStream. افتح الإعدادات، واختر «الانضمام برمز»، واكتب $code.';
  }

  @override
  String get partyHere => 'الحاضرون الآن';

  @override
  String get partyInvite => 'دعوة';

  @override
  String get partyChat => 'الدردشة';

  @override
  String partyYou(String name) {
    return '$name (أنت)';
  }

  @override
  String get partyGuest => 'ضيف';

  @override
  String get partyHost => 'المضيف';

  @override
  String get partyReady => 'المصدر جاهز';

  @override
  String get partyLooking => 'جارٍ البحث عن مصدر';

  @override
  String get partyNoSource => 'لم يُعثر على مصدر';

  @override
  String get partyAway => 'غياب مؤقت';

  @override
  String get partyTogether => 'البدء معاً';

  @override
  String get partyHostStarts => 'المضيف هو من يبدأ الفيلم.';

  @override
  String get partyComeBack => 'العودة إلى الفيلم';

  @override
  String get partyMissing =>
      'لا يتوفر الفيلم في أي من إضافاتك. اختر مصدراً بنفسك، ليُعرض الفيلم متزامناً مع الآخرين.';

  @override
  String get partyByHand => 'اختر مصدراً، ليُعرض الفيلم متزامناً مع الآخرين.';

  @override
  String get partyEveryone => 'السماح للجميع بالإيقاف المؤقت';

  @override
  String get partyLeave => 'مغادرة المشاهدة';

  @override
  String get partyName => 'اسمك';

  @override
  String get partyJoin => 'الانضمام برمز';

  @override
  String get partyJoinLine => 'للمشاهدة مع شخص بدأ مشاهدة جماعية';

  @override
  String get partyJoinNow => 'انضمام';

  @override
  String get partyCodeWrong => 'يتكوّن الرمز من ثماني خانات، أحرف وأرقام.';

  @override
  String get partyConnecting => 'جارٍ الاتصال…';

  @override
  String get partyAgain => 'جارٍ إعادة الاتصال…';

  @override
  String get partyNotThere => 'لا توجد مشاهدة جماعية بهذا الرمز. ربما انتهت.';

  @override
  String get partyFull => 'اكتمل العدد في هذه المشاهدة الجماعية.';

  @override
  String get partyTooMany => 'محاولات كثيرة جداً. حاول مرة أخرى بعد ساعة.';

  @override
  String get partyClosed =>
      'المشاهدة الجماعية غير متاحة حالياً. حاول مرة أخرى لاحقاً.';

  @override
  String get partyOffline =>
      'تعذّر الوصول إلى المشاهدة الجماعية. تحقق من اتصالك.';

  @override
  String get partyOver => 'انتهت المشاهدة الجماعية.';

  @override
  String get partyMessage => 'رسالة';

  @override
  String get partySend => 'إرسال';

  @override
  String get partyNoMessages => 'لا رسائل بعد';

  @override
  String partyPaused(String name) {
    return 'إيقاف مؤقت للجميع: $name';
  }

  @override
  String get partyYouPaused => 'أنت أوقفت الفيديو مؤقتاً للجميع';

  @override
  String partyWaitingFor(String name) {
    return 'في انتظار $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'في انتظار $count شخص',
      many: 'في انتظار $count شخصاً',
      few: 'في انتظار $count أشخاص',
      two: 'في انتظار شخصين',
      one: 'في انتظار شخص واحد',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count شخص هنا',
      many: '$count شخصاً هنا',
      few: '$count أشخاص هنا',
      two: 'شخصان هنا',
      one: 'شخص واحد هنا',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'المضيف وحده يمكنه الإيقاف المؤقت';

  @override
  String get partyOnlyHostJumps => 'المضيف وحده يمكنه التقديم والتأخير';

  @override
  String get partyOnlyHostPicks => 'المضيف وحده يختار ما يُعرض';

  @override
  String get partyGoesOn => 'ما زلت في المشاهدة الجماعية.';

  @override
  String partySwitch(String title) {
    return 'التبديل إلى $title';
  }

  @override
  String get partyNoSwitch => 'لا يمكن اختيار فيلم آخر حالياً.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'خيارات، الترجمة: $track';
  }

  @override
  String get playerSeekBar => 'شريط التقدم';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ساعة',
      many: '$count ساعة',
      few: '$count ساعات',
      two: 'ساعتان',
      one: 'ساعة واحدة',
      zero: '$count ساعة',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count دقيقة',
      many: '$count دقيقة',
      few: '$count دقائق',
      two: 'دقيقتان',
      one: 'دقيقة واحدة',
      zero: '$count دقيقة',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ثانية',
      many: '$count ثانية',
      few: '$count ثوانٍ',
      two: 'ثانيتان',
      one: 'ثانية واحدة',
      zero: '$count ثانية',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time من $length';
  }

  @override
  String get playerShowControls => 'إظهار أزرار التحكم';

  @override
  String get playerNextEpisode => 'الحلقة التالية';

  @override
  String playerNextEpisodeIn(int count) {
    return 'الحلقة التالية بعد $count ث';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'تبدأ من تلقاء نفسها بعد $count ثانية';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'يتم تخطي $count حلقة فلر',
      many: 'يتم تخطي $count حلقة فلر',
      few: 'يتم تخطي $count حلقات فلر',
      two: 'يتم تخطي حلقات فلر: $count',
      one: 'يتم تخطي حلقات فلر: $count',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'تعذّر حفظ هذا.';

  @override
  String get settingsPlayerLine => 'الإيماءات، التشغيل، الجودة، الأزرار';

  @override
  String get settingsPlayerGestures => 'إيماءات اللمس';

  @override
  String get settingsPlayerPlayback => 'التشغيل';

  @override
  String get settingsPlayerControls => 'أزرار التحكم';

  @override
  String get settingsMaximumVolume => 'أقصى مستوى للصوت';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · أعلى من الأصل';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · دون تضخيم';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'فوق 100% يجعل المشغل الصوت أعلى مما سُجّل. ترتفع أصوات الأفلام الخافتة، وقد تتشوه أصوات الأفلام العالية.';

  @override
  String get settingsQualityFilter => 'وضع تصفية الجودة';

  @override
  String get settingsQualityFilterAll => 'عرض الكل (ترتيب فقط)';

  @override
  String get settingsQualityFilterAllLine =>
      'تُرتَّب المصادر حسب تفضيل الجودة لديك دون إخفاء أي منها.';

  @override
  String get settingsQualityFilterHideBelow =>
      'إخفاء المصادر الأدنى من التفضيل';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'لا تظهر إلا المصادر بجودتك المفضلة أو أعلى منها. وإن لم يوجد ما يناسب، تظهر جميع المصادر.';

  @override
  String get settingsQualityFilterHideAbove =>
      'إخفاء المصادر الأعلى من التفضيل';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'لا تظهر إلا المصادر بجودتك المفضلة أو أدنى منها (وضع توفير البيانات). وإن لم يوجد ما يناسب، تظهر جميع المصادر.';

  @override
  String get settingsQualityFilterNote =>
      'تفضيل الجودة (Wi-Fi / الهاتف المحمول) هو الحد الذي تعتمده هذه التصفية.';

  @override
  String get settingsSubtitlesLine => 'الافتراضي، الحجم، اللون، الموضع';

  @override
  String get settingsSubtitlesAppearance => 'المظهر';

  @override
  String get settingsSubtitlesPreview => 'معاينة الترجمة';

  @override
  String get settingsNetworkLine => 'DNS عبر HTTPS، وكيل GitHub';

  @override
  String get settingsDnsLine =>
      'يستعلم عن عناوين المواقع عبر اتصال مشفر، في التطبيق كله وفي إضافاته.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · لا يرد، لذا يُستخدم DNS الخاص بجهازك';
  }

  @override
  String get settingsDnsAddressNeeded => 'أدخل رابطاً يبدأ بـ https';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host لا يرد.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return 'يرد $host، لكنه ليس خادم DNS عبر HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host يرفض الرد على هذا التطبيق.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · يحجب الإعلانات';
  }

  @override
  String get settingsSaveAnyway => 'الحفظ على أي حال';

  @override
  String get libraryFolder => 'مكان التنزيل';

  @override
  String get libraryFolderUsual => 'مجلد التنزيلات على هذا الجهاز';

  @override
  String get libraryFolderOther => 'مجلد آخر';

  @override
  String get libraryFolderOtherHint => 'على بطاقة أو قرص أو في مكان آخر';

  @override
  String get libraryFolderNote =>
      'تُحفظ الفيديوهات هناك في مجلد اسمه Skystream. وما نزّلته من قبل يبقى في مكانه.';

  @override
  String get libraryFolderTrying => 'جارٍ التأكد من إمكانية الحفظ هناك…';

  @override
  String get libraryFolderFull => 'لم تبقَ مساحة في هذا المجلد.';

  @override
  String get libraryFolderNotAllowed =>
      'لا يُسمح للتطبيق بالحفظ هناك. يمكنك تغيير ذلك من إعدادات جهازك.';

  @override
  String get libraryFolderUnwritable =>
      'لا يستطيع التطبيق الحفظ في هذا المجلد. اختر مجلداً آخر.';

  @override
  String get libraryFolderGone =>
      'يتعذّر الوصول إلى هذا المجلد. هل ما زال القرص أو البطاقة في الجهاز؟';

  @override
  String get libraryFolderNoWindow => 'لا يوفر هذا الجهاز طريقة لاختيار مجلد.';

  @override
  String get libraryParallel => 'التنزيلات المتزامنة';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count في كل مرة',
      many: '$count في كل مرة',
      few: '$count في كل مرة',
      two: 'اثنان في كل مرة',
      one: 'واحد في كل مرة',
      zero: '$count في كل مرة',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'الاتصالات لكل تنزيل';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count اتصال',
      many: '$count اتصالاً',
      few: '$count اتصالات',
      two: 'اتصالان',
      one: 'اتصال واحد',
      zero: 'لا اتصالات',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'قد تزيد الاتصالات الإضافية السرعة. وبعض المواقع لا تسمح إلا باتصال واحد.';

  @override
  String get searchMoviesAndShows => 'الأفلام والمسلسلات';

  @override
  String searchIn(String what) {
    return 'البحث في: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مزود',
      many: '$count مزوداً',
      few: '$count مزودين',
      two: 'مزودان',
      one: 'مزود واحد',
      zero: 'لا مزودين',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count رد',
      many: '$count رداً',
      few: '$count ردود',
      two: 'ردّان',
      one: 'رد واحد',
      zero: 'لا ردود',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'وصلت كل الردود',
      many: 'وصلت كل الردود',
      few: 'وصلت كل الردود',
      two: 'وصل الردّان',
      one: 'وصل الرد',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'فشل $count',
      many: 'فشل $count',
      few: 'فشل $count',
      two: 'فشل اثنان',
      one: 'فشل واحد',
      zero: 'فشل $count',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count طلب تحقق',
      many: '$count طلب تحقق',
      few: '$count طلبات تحقق',
      two: 'طلبا تحقق',
      one: 'طلب تحقق واحد',
      zero: 'لا طلبات تحقق',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'جارٍ البحث…';

  @override
  String get searchOneSiteCheck => 'في انتظار تحقق الموقع';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نتيجة',
      many: '$count نتيجة',
      few: '$count نتائج',
      two: 'نتيجتان',
      one: 'نتيجة واحدة',
      zero: 'لا نتائج',
    );
    return '$_temp0 حتى الآن';
  }

  @override
  String get gridAddonGone => 'هذا الملحق معطل أو لم يعد مثبتاً';

  @override
  String get gridManageAddons => 'إدارة الملحقات';

  @override
  String get exploreSourceStremioFrom => 'كتالوجات من ملحقاتك';

  @override
  String get exploreStremio => 'استكشاف Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ملحق',
      many: '$count ملحقاً',
      few: '$count ملحقات',
      two: 'ملحقان',
      one: 'ملحق واحد',
      zero: 'لا ملحقات',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count كتالوج',
      many: '$count كتالوجاً',
      few: '$count كتالوجات',
      two: 'كتالوجان',
      one: 'كتالوج واحد',
      zero: 'لا كتالوجات',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'لا يوفر أي من ملحقاتك مصادر بعد. ثبّت ملحقاً يوفرها لتتمكن من التشغيل.';

  @override
  String get exploreNoAddons => 'لا توجد ملحقات بعد';

  @override
  String get exploreNoAddonsHint =>
      'ثبّت Cinemeta للكتالوجات، ثم ملحقاً يوفر المصادر.';

  @override
  String get exploreNoCatalogs => 'لا كتالوجات لتصفحها';

  @override
  String get exploreNoCatalogsHint =>
      'لا يوفر أي من ملحقاتك كتالوجاً. أما Cinemeta فيوفره.';

  @override
  String get exploreCatalogsEmpty => 'كتالوجاتك فارغة الآن';

  @override
  String get exploreSearchNone => 'لم يتم العثور على نتائج';

  @override
  String get exploreSearchNoneHint => 'جرّب عنواناً آخر، أو تحقق من الإملاء.';

  @override
  String homeCheckRunning(String site) {
    return 'جارٍ التحقق لدى $site تلقائياً…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'لا يمكن التنقل في هذا المصدر. يعمل من البداية فقط.';

  @override
  String get playerMinuteMissing =>
      'جزء مدته دقيقة تقريباً مفقود من هذا الفيديو.';

  @override
  String get playerSubtitlesNotLoaded => 'تعذّر تحميل هذه الترجمة.';

  @override
  String get playerAudioNotPlayable => 'لا يمكن تشغيل هذا المسار الصوتي.';

  @override
  String get playerReasonUndecodable =>
      'لا يستطيع هذا الجهاز تشغيل صيغة الفيديو هذه';

  @override
  String get settingsDefaultPlayerNote =>
      'يجب أن يكون المشغل الآخر مثبتاً من قبل. ولا يُضاف ما تشاهده فيه إلى سجلك.';

  @override
  String get settingsLinkQrCode => 'رمز QR لهذا الرابط';

  @override
  String get accountSubtitleServices => 'خدمات الترجمة';

  @override
  String get accountBuiltIn => 'يعمل دون حساب';

  @override
  String get accountOwnKey => 'مفتاح API خاص بك';

  @override
  String get accountKeySaved => 'مفتاح API محفوظ';

  @override
  String get accountNotSet => 'لم يتم الإعداد';

  @override
  String accountSignedInAs(String name) {
    return 'تم تسجيل الدخول باسم $name';
  }

  @override
  String accountSetUp(String service) {
    return '$service جاهز للاستخدام.';
  }

  @override
  String get accountKeyOptional => 'مفتاح API (اختياري)';

  @override
  String get accountKeyNeeded => 'أدخل مفتاح API الخاص بك.';

  @override
  String get accountBothOrNeither =>
      'املأ الاسم وكلمة المرور معاً، أو اتركهما فارغين.';

  @override
  String get accountShowPassword => 'إظهار كلمة المرور';

  @override
  String get accountCreate => 'إنشاء حساب';

  @override
  String get accountGetKey => 'الحصول على مفتاح';

  @override
  String get accountSubDlFetch =>
      'أو سجّل الدخول لجلب المفتاح. ولا تُحفظ كلمة مرورك.';

  @override
  String accountKeyUnknown(String service) {
    return '$service لا يعرف هذا المفتاح. انسخه من حسابك مرة أخرى.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service لا يقبل هذا الاسم أو كلمة المرور هذه.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'لا يوجد مفتاح في حساب $service هذا بعد. أنشئ واحداً على موقعه.';
  }

  @override
  String accountNoAnswer(String service) {
    return 'يتعذّر الوصول إلى $service. تحقق من اتصالك.';
  }

  @override
  String accountPause(String service) {
    return '$service يطلب التمهل. حاول مرة أخرى لاحقاً.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service يطلب التمهل. حاول مرة أخرى بعد $minutes دقيقة.',
      many: '$service يطلب التمهل. حاول مرة أخرى بعد $minutes دقيقة.',
      few: '$service يطلب التمهل. حاول مرة أخرى بعد $minutes دقائق.',
      two: '$service يطلب التمهل. حاول مرة أخرى بعد دقيقتين.',
      one: '$service يطلب التمهل. حاول مرة أخرى بعد دقيقة.',
      zero: '$service يطلب التمهل. حاول مرة أخرى بعد $minutes دقيقة.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return 'رد $service بصفحة ويب بدلاً من البيانات. ربما تمنعه شبكتك أو صفحة تتحقق من أنك لست روبوتاً. جرّب شبكة أخرى.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return 'رد $service بصفحة ويب بدلاً من البيانات. ربما تمنعه شبكتك أو صفحة تتحقق من أنك لست روبوتاً. جرّب شبكة أخرى، أو فعّل «DNS عبر HTTPS» من الإعدادات › الشبكة.';
  }

  @override
  String accountUnreadable(String service) {
    return 'أرسل $service رداً غير مفهوم.';
  }

  @override
  String get accountUnprotected =>
      'التخزين المحمي في هذا الكمبيوتر لا يقبل بيانات تسجيل الدخول من SkyStream. لذا تُحفظ في ملف إعدادات التطبيق، حيث يمكن لبرامج أخرى قراءتها.';

  @override
  String get settingsIntegrations => 'التكاملات والبيانات الوصفية';

  @override
  String get settingsIntegrationsLine => 'مفتاح TMDB، أزرار التخطي';

  @override
  String get settingsMetadata => 'البيانات الوصفية';

  @override
  String get settingsSkipping => 'أزرار التخطي';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine => 'يحدد مقدمة الأنمي ونهايته · تجريبي';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'يحدد مقدمة المسلسلات · تجريبي';

  @override
  String get accountTmdbKey => 'مفتاح TMDB API';

  @override
  String get accountTmdbNuvio => 'يُستخدم مفتاح Nuvio';

  @override
  String get accountTmdbMissing =>
      'لا يوجد مفتاح. يحتاج إليه «استكشاف» والملصقات.';

  @override
  String get accountTmdbHelp =>
      'تأتي الأفلام والمسلسلات في «استكشاف» والملصقات والأوصاف من TMDB. والحصول على مفتاح خاص بك مجاني.';

  @override
  String get accountTmdbLongToken =>
      'هذا رمز الوصول الطويل من TMDB. انسخ مفتاح API الأقصر بدلاً منه.';

  @override
  String get accountTmdbEnter => 'إدخال مفتاح TMDB';

  @override
  String get accountNuvioTmdbKey => 'إزالة مفتاح TMDB الخاص بـ Nuvio';

  @override
  String get accountNuvioTmdbKeyLine => 'محفوظ سابقاً لإضافات Nuvio';

  @override
  String get accountNuvioTmdbRemove => 'إزالة مفتاح TMDB الخاص بـ Nuvio؟';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'عندها تستخدم إضافات Nuvio المفتاح نفسه الذي يستخدمه باقي التطبيق.';

  @override
  String accountSignInEnded(String service) {
    return 'تسجيل دخولك إلى $service انتهى.';
  }

  @override
  String get accountSignInAgain =>
      'سجّل الدخول من جديد من الإعدادات › الحسابات.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'تتبع المشاهدة';

  @override
  String get accountSectionLine => 'الترجمات وتتبع المشاهدة وDebrid والمزيد';

  @override
  String get accountConnected => 'مرتبط';

  @override
  String get accountNotConnected => 'غير مرتبط';

  @override
  String get accountEnded => 'انتهى تسجيل الدخول هذا. سجّل الدخول من جديد.';

  @override
  String get accountStuck =>
      'يتعذّر على SkyStream قراءة بيانات تسجيل الدخول هذه. حاول مرة أخرى، أو سجّل الدخول من جديد.';

  @override
  String get accountStuckKeyring =>
      'يتعذّر على SkyStream قراءة بيانات تسجيل الدخول هذه. افتح قفل حلقة المفاتيح، أو سجّل الدخول من جديد.';

  @override
  String accountConnect(String service) {
    return 'ربط $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'افتح صفحة $service واسمح لـ SkyStream بالوصول. يُملأ الرمز تلقائياً.';
  }

  @override
  String get accountCodeHelpScan => 'أو امسح رمز QR بهاتفك.';

  @override
  String get accountCodeHelpTv =>
      'امسح رمز QR بهاتفك، أو افتح الرابط على أي جهاز واكتب الرمز. ثم اسمح لـ SkyStream بالوصول.';

  @override
  String accountCodeOpen(String site) {
    return 'فتح $site';
  }

  @override
  String get accountCodeCopy => 'نسخ الرمز';

  @override
  String get accountCodeAsking => 'جارٍ طلب رمز…';

  @override
  String accountCodeWaiting(String service) {
    return 'في انتظار $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return 'يتعذّر الوصول إلى $service. جارٍ إعادة المحاولة…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'لم يُفتح أي متصفح. افتح $address على أي جهاز واكتب الرمز.';
  }

  @override
  String get accountCodeExpired => 'انتهت صلاحية الرمز.';

  @override
  String get accountCodeNew => 'الحصول على رمز جديد';

  @override
  String accountDeclined(String service) {
    return 'رفضتَ السماح بالوصول في صفحة $service.';
  }

  @override
  String accountReadOnly(String service) {
    return 'منح $service إذن القراءة فقط، لذا تعذّر إرسال أي شيء. اسمح لـ SkyStream بالكتابة أيضاً.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service لا يقبل هذا الإصدار من SkyStream. قد يفيد التحديث.';
  }

  @override
  String get accountNotKept =>
      'تعذّر على هذا الجهاز حفظ بيانات تسجيل الدخول، لذا لم يتم الربط.';

  @override
  String get accountNoOwnBrowser => 'تعذّر بدء متصفح SkyStream المدمج.';

  @override
  String get accountNoOwnBrowserWindows =>
      'تعذّر بدء متصفح SkyStream المدمج. وعلى Windows 10 يجب أن يكون WebView2 Runtime من Microsoft مثبتاً.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'تعذّر ربط $service';
  }

  @override
  String accountIsConnected(String service) {
    return '$service مرتبط الآن.';
  }

  @override
  String get accountDisconnect => 'إلغاء الربط';

  @override
  String accountDisconnectAsk(String service) {
    return 'إلغاء ربط $service؟';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'يبقى لدى $service كل ما شاهدته.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'لك $count مشاهدة لم تُرسل بعد، وستُفقد.',
      many: 'لك $count مشاهدة لم تُرسل بعد، وستُفقد.',
      few: 'لك $count مشاهدات لم تُرسل بعد، وستُفقد.',
      two: 'لك مشاهدتان لم تُرسلا بعد، وستُفقدان.',
      one: 'لك مشاهدة واحدة لم تُرسل بعد، وستُفقد.',
      zero: 'لك $count مشاهدة لم تُرسل بعد، وستُفقد.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'انتهى تسجيل دخولك إلى $service';
  }

  @override
  String accountStuckTitle(String service) {
    return 'يتعذّر على SkyStream قراءة بيانات دخولك إلى $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'سجّل الدخول من جديد لمتابعة مزامنة ما تشاهده. وإن ألغيت الربط، يبقى لدى $service كل ما شاهدته.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'لك $count مشاهدة لم تُرسل بعد. وستُفقد إن ألغيت الربط.',
      many: 'لك $count مشاهدة لم تُرسل بعد. وستُفقد إن ألغيت الربط.',
      few: 'لك $count مشاهدات لم تُرسل بعد. وستُفقد إن ألغيت الربط.',
      two: 'لك مشاهدتان لم تُرسلا بعد. وستُفقدان إن ألغيت الربط.',
      one: 'لك مشاهدة واحدة لم تُرسل بعد. وستُفقد إن ألغيت الربط.',
      zero: 'لك $count مشاهدة لم تُرسل بعد. وستُفقد إن ألغيت الربط.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'تسجيل الدخول';

  @override
  String get playerTooHeavy => 'هذا الفيديو ثقيل جداً على هذا الجهاز.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'هذا الفيديو ثقيل جداً على هذا الجهاز. الأخف: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'الاتصال غير آمن، تحقق من التاريخ والوقت على جهازك';

  @override
  String get playerReasonLinkGone => 'لم يعد الرابط يعمل';

  @override
  String get playerPanelSourceSoftware => 'فك الترميز بالبرمجيات';

  @override
  String get playerPanelSourceChecked => 'اجتاز تحقق الموقع';

  @override
  String get playerPanelAudioUnread => 'تعذّرت قراءة المسارات الصوتية';

  @override
  String get playerPanelAudioDelayKept => 'محفوظ لهذا العنوان';

  @override
  String get playerPanelTrackForced => 'إجبارية';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'تعليق صوتي';

  @override
  String get playerPanelSubtitleFailed => 'تعذّر التحميل · إعادة المحاولة';

  @override
  String get playerPanelSubtitleUnread => 'تعذّرت قراءة الترجمات';

  @override
  String get playerPanelSubtitleNoEpisode => 'هذه الحلقة غير موجودة في الملف';

  @override
  String get playerPanelSubtitleNoPicker =>
      'لا يوجد على هذا الجهاز تطبيق لاختيار الملفات';

  @override
  String get playerPanelSubtitleSecond => 'ترجمة ثانية';

  @override
  String get playerSearchAllLanguages => 'جميع اللغات';

  @override
  String get playerStyleStyled => 'الترجمات المنسقة';

  @override
  String get playerStyleAsMade => 'كما صُمّمت';

  @override
  String get playerStyleMine => 'نمطي الخاص';

  @override
  String get playerStatsEngine => 'المحرك';

  @override
  String get playerStatsPicture => 'الصورة';

  @override
  String get playerStatsVideo => 'الفيديو';

  @override
  String get playerStatsHardware => 'عتاد';

  @override
  String get playerStatsSoftware => 'برمجيات';

  @override
  String get playerStatsBuffer => 'التحميل المسبق';

  @override
  String get playerStatsDropped => 'الإطارات المفقودة';

  @override
  String get playerStatsRow => 'إحصائيات التشغيل';

  @override
  String get playerStatsRowLine =>
      'تعرض فوق الفيلم وحدة فك الترميز ومعدل البت والتحميل المسبق والإطارات المفقودة';

  @override
  String get playerSeekPicturesRow => 'صور على شريط التقدم';

  @override
  String get playerSubtitleLanguageAuto =>
      'لغة التطبيق، أو الإنجليزية إن لم تتوفر';

  @override
  String playerStartupTrying(String source) {
    return 'جارٍ تجربة $source';
  }

  @override
  String get playerStartupChecking => 'جارٍ فحص المصادر…';

  @override
  String get playerStartupHeld => 'اختر مصدراً';

  @override
  String get playerStartupChooseFile => 'اختر ملفاً';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ملف',
      many: '$count ملفاً',
      few: '$count ملفات',
      two: 'ملفان',
      one: 'ملف واحد',
      zero: 'لا ملفات',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'إعادة المحاولة';

  @override
  String get playerStartupElsewhere => 'فتح في مشغل آخر';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'فتح في $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return 'لا يستطيع $player إرسال $headers، وقد يحتاج إليها هذا المصدر.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player يبدأ التشغيل من البداية.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player غير موجود على هذا الجهاز.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return 'لم يفتح $player الرابط.';
  }

  @override
  String get nuvioSearchForStreams => 'البحث عن مصادر';

  @override
  String get stremioSearchAddons => 'البحث في الملحقات';

  @override
  String sourcesDebridSending(String service) {
    return 'جارٍ إرسال رابط magnet إلى $service…';
  }

  @override
  String get sourcesDebridReading => 'جارٍ قراءة محتويات التورنت…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: جارٍ التجهيز…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: جارٍ التنزيل $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'جارٍ إنشاء الرابط المباشر…';

  @override
  String get titleForgetFailed => 'تعذّرت إزالة هذا العنوان من السجل';

  @override
  String get titleStillLoading => 'ما زال التحميل جارياً، وهو أطول من المعتاد.';

  @override
  String get titleOpening => 'جارٍ الفتح…';

  @override
  String get titleBookmarked => 'تمت الإضافة';

  @override
  String get titleNameCopied => 'تم النسخ إلى الحافظة';

  @override
  String titleRuntimeShort(int count) {
    return '$count د';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours س';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours س $minutes د';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'الحلقة $number من الموسم $season';
  }

  @override
  String get titleNextEpisode => 'الحلقة التالية';

  @override
  String titleAirsIn(String episode) {
    return 'تُعرض $episode بعد';
  }

  @override
  String get titleAiringNow => 'تُعرض الآن';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days يوم',
      many: '$days يوماً',
      few: '$days أيام',
      two: 'يومين',
      one: 'يوم واحد',
      zero: '$days يوم',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours س';
  }

  @override
  String get titleSortAscending => 'ترتيب الحلقات، تصاعدي';

  @override
  String get titleSortDescending => 'ترتيب الحلقات، تنازلي';

  @override
  String titleSpokenRange(int from, int to) {
    return 'الحلقات من $from إلى $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes، تغيير النطاق';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label الحلقة الخاصة $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'الحلقة الخاصة $episode';
  }

  @override
  String get titleMarkWatched => 'تمييز كمُشاهَدة';

  @override
  String get titleMarkUnwatched => 'تمييز كغير مُشاهَدة';

  @override
  String get titleMarkUpTo => 'تمييز هذه وما قبلها كمُشاهَدة';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم تمييز $countString حلقة كمُشاهَدة',
      many: 'تم تمييز $countString حلقة كمُشاهَدة',
      few: 'تم تمييز $countString حلقات كمُشاهَدة',
      two: 'تم تمييز حلقتين كمُشاهَدتين',
      one: 'تم تمييز حلقة واحدة كمُشاهَدة',
      zero: 'تم تمييز $countString حلقة كمُشاهَدة',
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
      other: 'تم تمييز $countString حلقة كغير مُشاهَدة',
      many: 'تم تمييز $countString حلقة كغير مُشاهَدة',
      few: 'تم تمييز $countString حلقات كغير مُشاهَدة',
      two: 'تم تمييز حلقتين كغير مُشاهَدتين',
      one: 'تم تمييز حلقة واحدة كغير مُشاهَدة',
      zero: 'تم تمييز $countString حلقة كغير مُشاهَدة',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'تراجع: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. زر التراجع فوق الحلقات.';
  }

  @override
  String get titleMarksUndone => 'تم التراجع';

  @override
  String get titleUndoFailed => 'تعذّر التراجع. حاول مرة أخرى.';

  @override
  String titleMarkNoSeason(String season) {
    return 'تعذّر تحميل $season. لم يتم تمييز أي حلقة.';
  }

  @override
  String get titleMarksNotSaved => 'تعذّر الحفظ. لم يتم تمييز أي حلقة.';

  @override
  String titleLoadingSeason(String season) {
    return 'جارٍ تحميل $season…';
  }

  @override
  String get titleSelectEpisodes => 'تحديد الحلقات';

  @override
  String get titleSelectThis => 'تحديد';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'تم تحديد $countString';
  }

  @override
  String get titleSelectAll => 'تحديد الكل';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'الكل $countString';
  }

  @override
  String get titleSelectSeasons => 'كل المواسم';

  @override
  String get titleStopSelecting => 'إنهاء التحديد';

  @override
  String get titleUnwatched => 'لم تتم مشاهدته';

  @override
  String titleSelectNoSeason(String season) {
    return 'تعذّر تحميل $season. لم يتم تحديد المزيد.';
  }

  @override
  String get titleFiller => 'فلر';

  @override
  String get titleRecap => 'حلقة تلخيصية';

  @override
  String get titleSkipFiller => 'تخطي حلقات الفلر';

  @override
  String get titleSkipFillerLine => 'حلقات الفلر والملخصات';

  @override
  String get titleCast => 'طاقم التمثيل';

  @override
  String titleCastVoice(String name) {
    return 'بصوت $name';
  }

  @override
  String get titleTrailers => 'الإعلانات الدعائية والمزيد';

  @override
  String get titleTrailer => 'إعلان دعائي';

  @override
  String titleTrailerNumber(int number) {
    return 'الإعلان الدعائي $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked مزود',
      many: '$asked مزوداً',
      few: '$asked مزودين',
      two: 'مزودين اثنين',
      one: 'مزود واحد',
      zero: '$asked مزود',
    );
    return '$having من $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم البحث لدى $count مزود',
      many: 'تم البحث لدى $count مزوداً',
      few: 'تم البحث لدى $count مزودين',
      two: 'تم البحث لدى مزودين اثنين',
      one: 'تم البحث لدى مزود واحد',
      zero: 'تم البحث لدى $count مزود',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'لم يرد $count مزود',
      many: 'لم يرد $count مزوداً',
      few: 'لم يرد $count مزودين',
      two: 'لم يرد مزودان',
      one: 'لم يرد مزود واحد',
      zero: 'لم يرد $count مزود',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'جارٍ البحث لدى مزوديك';

  @override
  String get titleMoreLikeThis => 'عناوين مشابهة';

  @override
  String get nuvioChooseEpisode => 'اختر حلقة';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count أداة استخراج',
      many: '$count أداة استخراج',
      few: '$count أدوات استخراج',
      two: 'أداتا استخراج',
      one: 'أداة استخراج واحدة',
      zero: 'لا أدوات استخراج',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'البحث في الملحقات: م$season ح$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ملحق',
      many: '$count ملحقاً',
      few: '$count ملحقات',
      two: 'ملحقان',
      one: 'ملحق واحد',
      zero: 'لا ملحقات',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مصدر',
      many: '$count مصدراً',
      few: '$count مصادر',
      two: 'مصدران',
      one: 'مصدر واحد',
      zero: 'لا مصادر',
    );
    return '$_temp0، ويتعذّر حفظ $others غيرها';
  }

  @override
  String get titleTorrentsStay =>
      'يعمل التورنت في المشغل المدمج على هذا الجهاز.';

  @override
  String titleTorrentRefused(String player) {
    return 'لم يسمح النظام لـ SkyStream بالعمل في الخلفية مع $player، لذا تم الفتح في المشغل المدمج.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'في هذا التورنت عدة فيديوهات، ولا يستطيع $player أن يسألك أيها تريد، لذا تم الفتح في المشغل المدمج.';
  }

  @override
  String get sourcesByHand => 'البحث يدوياً';

  @override
  String get sourcesByHandHelp =>
      'اكتب عنواناً أو معرّف TMDB. يُعاد البحث في أدوات استخراج Nuvio وحدها.';

  @override
  String get sourcesByHandField => 'العنوان أو معرّف TMDB';

  @override
  String get sourcesByHandNeedsKey =>
      'دون مفتاح TMDB لا يعمل إلا المعرّف، مثل tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'يحتاج معرّف IMDb إلى مفتاح TMDB. أما معرّف TMDB فيعمل دونه.';

  @override
  String get sourcesByHandIsFilm => 'هذا رابط فيلم، بينما هذا العنوان مسلسل.';

  @override
  String get sourcesByHandIsSeries => 'هذا رابط مسلسل، بينما هذا العنوان فيلم.';

  @override
  String get sourcesByHandFailed =>
      'تعذّر الاستعلام من TMDB. لكن المعرّف يعمل رغم ذلك.';

  @override
  String sourcesByHandId(String id) {
    return 'معرّف TMDB $id';
  }

  @override
  String get sourcesByHandReset => 'إعادة الضبط';

  @override
  String sourcesSearchingFor(String title) {
    return 'جارٍ البحث عن: $title';
  }

  @override
  String get titleFindStreams => 'عرض المصادر';

  @override
  String get titleDirectLinks => 'مزيد من المصادر';

  @override
  String get titleDirectFromScrapers => 'مصادر حسب معرّف TMDB، الأفضل أولاً.';

  @override
  String get titleDirectFromAddons => 'من ملحقاتك، الأفضل أولاً.';

  @override
  String get titleDirectFromBoth =>
      'من ملحقاتك وأدوات الاستخراج لديك، الأفضل أولاً.';

  @override
  String get titleStreamsFromAddons => 'مصادر من ملحقاتك المفعلة';

  @override
  String get titleNoAddonHasIt => 'لا يوفر أي من ملحقاتك مصادر لهذا العنوان.';

  @override
  String get titleNoDirectNotLinked =>
      'هذا الأنمي غير مرتبط بـ TMDB، لذا لا يمكن العثور على مزيد من المصادر.';

  @override
  String get titleNoDirectNeedsKey =>
      'لا يوجد مفتاح TMDB في التطبيق، لذا لا يمكن العثور على مزيد من المصادر.';

  @override
  String get titleNoDirectKeyRefused =>
      'رفض TMDB المفتاح، لذا لا يمكن العثور على مزيد من المصادر.';

  @override
  String get titleNoDirectUnreachable =>
      'تعذّر الوصول إلى TMDB، لذا لا يمكن العثور على مزيد من المصادر.';

  @override
  String get titleDetailRelease => 'تاريخ الصدور';

  @override
  String get titleDetailAwards => 'الجوائز';

  @override
  String get titleDetailAddon => 'الملحق';

  @override
  String get titleDetailImdbId => 'معرّف IMDb';

  @override
  String get titleStatusRumored => 'شائعة';

  @override
  String get titleStatusPlanned => 'مخطط له';

  @override
  String get titleStatusInProduction => 'قيد الإنتاج';

  @override
  String get titleStatusPostProduction => 'ما بعد الإنتاج';

  @override
  String get titleStatusReleased => 'صدر';

  @override
  String get titleStatusReturning => 'مسلسل مستمر';

  @override
  String get titleStatusEnded => 'انتهى';

  @override
  String get titleStatusPilot => 'حلقة تجريبية';

  @override
  String get titleStatusNotReleased => 'لم يصدر بعد';

  @override
  String get titleStatusOnHiatus => 'متوقف مؤقتاً';

  @override
  String titleCreditDirector(String names) {
    return 'إخراج: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'ابتكار: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'تأليف: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names و$count آخرون',
      many: '$names و$count آخرون',
      few: '$names و$count آخرون',
      two: '$names واثنان آخران',
      one: '$names وشخص آخر',
      zero: '$names و$count آخرون',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'التنزيل في قائمة الانتظار';

  @override
  String get downloadIsStarting => 'جارٍ بدء التنزيل';

  @override
  String downloadIsRunning(String percent) {
    return 'جارٍ التنزيل $percent';
  }

  @override
  String get downloadIsPaused => 'التنزيل متوقف مؤقتاً';

  @override
  String get downloadIsWaiting => 'التنزيل بالانتظار';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString بالمئة';
  }

  @override
  String get titleDetailWriter => 'المؤلف';

  @override
  String get titleProduction => 'الإنتاج';

  @override
  String titleTagline(String tagline) {
    return '«$tagline»';
  }

  @override
  String get titleSelectSource => 'اختر المصدر';

  @override
  String get titleDownloadChecking => 'جارٍ الفحص…';

  @override
  String get titleDownloadSizeUnknown => 'الحجم غير معروف';

  @override
  String get titleDownloadToUsual => 'سيُحفظ في مجلد التنزيلات';

  @override
  String titleDownloadToFolder(String folder) {
    return 'سيُحفظ في $folder';
  }

  @override
  String get titleDownloadToApp => 'سيُحفظ ضمن ملفات SkyStream الخاصة';

  @override
  String get titleDownloadNone => 'لا يمكن حفظ أي من هذه المصادر.';

  @override
  String get titleDownloadBegun => 'بدأ التنزيل';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ثم $countString حلقة أخرى، كل منها من مصدر مشابه',
      many: 'ثم $countString حلقة أخرى، كل منها من مصدر مشابه',
      few: 'ثم $countString حلقات أخرى، كل منها من مصدر مشابه',
      two: 'ثم حلقتان أخريان، كل منهما من مصدر مشابه',
      one: 'ثم حلقة واحدة أخرى من مصدر مشابه',
      zero: 'ثم $countString حلقة أخرى، كل منها من مصدر مشابه',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'الأولى من $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'جارٍ تنزيل $countString حلقة',
      many: 'جارٍ تنزيل $countString حلقة',
      few: 'جارٍ تنزيل $countString حلقات',
      two: 'جارٍ تنزيل حلقتين',
      one: 'جارٍ تنزيل حلقة واحدة',
      zero: 'جارٍ تنزيل $countString حلقة',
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

    return 'لم تُضَف إلى تنزيلاتك إلا $countString من أصل $totalString من الحلقات.';
  }

  @override
  String get titleDownloadOpenSettings => 'إعدادات الجهاز';

  @override
  String get titleNoEpisodesNotLinked =>
      'هذا الأنمي غير مرتبط بـ TMDB، لذا لا يمكن عرض حلقاته.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'لا يوجد مفتاح TMDB في التطبيق، لذا لا يمكن عرض الحلقات.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'رفض TMDB المفتاح، لذا لا يمكن عرض الحلقات.';

  @override
  String get titleNoEpisodesUnreachable =>
      'تعذّر الوصول إلى TMDB، لذا لا يمكن عرض الحلقات.';

  @override
  String get titleCopyOutOfReach =>
      'يتعذّر الوصول إلى النسخة المنزَّلة. هل البطاقة أو القرص موصول؟';

  @override
  String get titleSelectEpisode => 'اختر الحلقة';

  @override
  String get playerReasonLinkNotRenewed => 'انتهت صلاحية الرابط وتعذّر تجديده';

  @override
  String get extFilesMissing => 'الملفات مفقودة';

  @override
  String get extFaultEmpty => 'أدخل رابطاً أو رمزاً';

  @override
  String get extFaultEmptyAddress => 'أدخل رابطاً';

  @override
  String get extFaultBadAddress => 'هذا ليس رابط ويب ولا رمزاً';

  @override
  String get extFaultNoAddress => 'هذا ليس رابط ويب';

  @override
  String get extFaultUnknownCode =>
      'لا يوجد مستودع بهذا الرمز. تحقق من كتابته.';

  @override
  String get extFaultCodeServiceBusy =>
      'الخدمة التي تعرف الرموز مشغولة. حاول مرة أخرى بعد دقيقة، أو أدخل رابط المستودع نفسه.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'هذا الرابط يفتح صفحة ويب. أما رابط الملحق نفسه فيؤدي إلى ملف، وهو manifest.json غالباً.',
      'other': 'هذا الرابط يفتح صفحة ويب. أما رابط المستودع نفسه فيؤدي إلى ملف، وهو بصيغة JSON (.json) غالباً.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'يوجد ملف في هذا الرابط، لكنه ليس ملحقاً',
      'other': 'يوجد ملف في هذا الرابط، لكنه ليس مستودعاً',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'الملف تالف ولا يمكن قراءته. لا يستطيع إصلاحه إلا صاحبه.';

  @override
  String get extFaultChangedKind =>
      'لم يعد محتوى هذا الرابط كما كان. أزله، ثم أضفه من جديد.';

  @override
  String get extFollowAgain =>
      'هذا الرابط يضم الآن مستودعاً واحداً، لا قائمة مستودعات. ألغِ متابعته ثم أضفه من جديد.';

  @override
  String get extFaultEmptyList => 'لا شيء فيه للتثبيت';

  @override
  String extFaultTooMany(String count) {
    return 'فيه أكثر مما يستطيع هذا التطبيق قراءته ($count كحد أقصى)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'تعذّر العثور على $host. تحقق من اتصالك ومن الرابط.',
      'other': 'تعذّر العثور على هذا الرابط. تحقق منه ومن اتصالك.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'تعذّر الاتصال بـ $host. تحقق من اتصالك، أو حاول لاحقاً.',
      'other': 'تعذّر الاتصال. تحقق من اتصالك، أو حاول لاحقاً.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host يتأخر كثيراً في الرد. حاول مرة أخرى لاحقاً.',
      'other': 'الرد يتأخر كثيراً. حاول مرة أخرى لاحقاً.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'الاتصال بـ $host غير آمن. تحقق من التاريخ والوقت على جهازك.',
      'other': 'الاتصال غير آمن. تحقق من التاريخ والوقت على جهازك.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason إذا كان GitHub محظوراً لديك، ففعّل «وكيل GitHub».';
  }

  @override
  String get extFaultNotFound => 'لا يوجد شيء في هذا الرابط';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host يرفض الرد على هذا التطبيق',
      'other': 'الموقع يرفض الرد على هذا التطبيق',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host يطلب التمهل. حاول مرة أخرى بعد بضع دقائق.',
      'other': 'الموقع يطلب التمهل. حاول مرة أخرى بعد بضع دقائق.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'لدى $host مشكلة الآن (الخطأ $number). حاول لاحقاً.',
      'other': 'لدى الخادم مشكلة الآن (الخطأ $number). حاول لاحقاً.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'الحجم أكبر من أن يُحمَّل ($size كحد أقصى)';
  }

  @override
  String get extFaultNoRoom =>
      'حجم مستودعاتك معاً أكبر من المسموح. أزل واحداً أولاً.';

  @override
  String get extFaultBadDownload => 'الملف المنزَّل تالف';

  @override
  String get extFaultWrongPlugin =>
      'الملف المنزَّل إضافة أخرى غير المدرجة، لذا لم تُثبَّت';

  @override
  String get extFaultNameClash => 'تستخدم إضافة مثبتة اسم المجلد نفسه';

  @override
  String get extFaultReservedName =>
      'الاسم محجوز لهذا التطبيق، لذا لا يمكن التثبيت';

  @override
  String get extFaultNoSpace => 'لم تبقَ مساحة على هذا الجهاز';

  @override
  String get extFaultMemory =>
      'يلزم قدر من ذاكرة RAM أكبر مما يوفره هذا الجهاز';

  @override
  String get extFaultHung =>
      'توقف الرد مرتين. ستُجرى محاولة أخرى عند بدء التطبيق من جديد.';

  @override
  String get extFaultLoadFailed => 'يتعذّر التحميل';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'يتعذّر التحميل: $words';
  }

  @override
  String get playerPipRowOn =>
      'يستمر الفيديو أيضاً في نافذة صغيرة عند مغادرة التطبيق';

  @override
  String get playerPictureInPicture => 'صورة داخل صورة';

  @override
  String get playerInPictureInPicture => 'قيد التشغيل في وضع صورة داخل صورة';

  @override
  String get playerBringPictureBack => 'إعادة الصورة إلى هنا';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'بقي $time من $length';
  }

  @override
  String get playerShowTimeLeft => 'إظهار الوقت المتبقي';

  @override
  String get playerShowTimePlayed => 'إظهار الوقت المنقضي';

  @override
  String get playerAutoplayNextTitle => 'تشغيل الحلقة التالية';

  @override
  String get playerAutoplayNextOn =>
      'تبدأ الحلقة التالية من تلقاء نفسها عند انتهاء الحالية';

  @override
  String get playerAutoplayNextOff =>
      'تُعرض عليك الحلقة التالية ولا تبدأ من تلقاء نفسها';

  @override
  String get settingsSkipFillerLine => 'يتخطى حلقات الفلر والملخصات في الأنمي';

  @override
  String get playerBufferLength => 'مدة التحميل المسبق';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'حتى $minutes د';
  }

  @override
  String get playerBufferLengthNote =>
      'التحميل المسبق الأطول يتحمل الاتصال المتقطع. لكن ذاكرة RAM هي الحد: كلما كانت الصورة أفضل، قلّت الدقائق التي تتسع لها.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'حتى $minutes د، وفيديوهات HLS حتى 2 د';
  }

  @override
  String get playerDecoder => 'وحدة فك الترميز';

  @override
  String get playerDecoderAutoLine => 'ما يناسب هذا الجهاز';

  @override
  String get playerDecoderDeviceFirst => 'الجهاز أولاً';

  @override
  String get playerDecoderDeviceFirstLine =>
      'يفك التطبيق ترميز ما لا يستطيعه الجهاز';

  @override
  String get playerDecoderAppFirst => 'التطبيق أولاً';

  @override
  String get playerDecoderAppFirstLine =>
      'جرّبه عند تشوّه الصورة. يستهلك طاقة أكبر';

  @override
  String get playerDecoderDeviceOnly => 'الجهاز فقط';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'ما لا يستطيع الجهاز فك ترميزه لا يعمل';

  @override
  String get playerDecoderAppSound => 'الصورة من الجهاز، والصوت من التطبيق';

  @override
  String get playerDecoderAppSoundLine => 'جرّبه عند غياب الصوت أو تقطعه';

  @override
  String get playerDecoderDeviceSound =>
      'الصورة من الجهاز، والصوت من الجهاز أولاً';

  @override
  String get playerDecoderDeviceSoundLine =>
      'لا يفك التطبيق إلا ترميز الصوت الذي لا يستطيعه الجهاز';

  @override
  String get playerDecoderSwitchOn =>
      'تفك بطاقة الرسومات ترميز الفيديو، وهذا يوفر الطاقة';

  @override
  String get playerDecoderSwitchOff =>
      'يفك المعالج ترميز الفيديو. قد يفيد ذلك عند تشوّه الصورة';

  @override
  String get playerNightMode => 'الوضع الليلي للصوت';

  @override
  String get playerNightModeLine =>
      'يرفع الأصوات الهادئة ويخفض صوت المشاهد الصاخبة';

  @override
  String get playerNightModeNotHls =>
      'يرفع الأصوات الهادئة ويخفض صوت المشاهد الصاخبة، إلا في فيديوهات HLS';

  @override
  String get playerPassthrough => 'تمرير الصوت';

  @override
  String get playerPassthroughAutoLine =>
      'يصل الصوت الأصلي، مثل Dolby، إلى التلفزيون أو جهاز الاستقبال إن كان يستطيع تشغيله';

  @override
  String get playerPassthroughOffLine =>
      'يفك هذا الجهاز ترميز الصوت. جرّبه إذا لم تسمع شيئاً';

  @override
  String get playerPassthroughNightMode =>
      'لا يُستخدم أثناء تفعيل الوضع الليلي للصوت';

  @override
  String get playerPassthroughAppSound =>
      'لا يُستخدم ما دام التطبيق يفك ترميز الصوت';

  @override
  String get playerAdvanced => 'خيارات متقدمة';

  @override
  String get playerToneMapping => 'تعيين درجات الألوان';

  @override
  String get playerToneMappingNote =>
      'كيف يظهر فيديو HDR على شاشة بلا HDR. جرّب نوعاً آخر إذا بدت الأفلام داكنة أو باهتة أكثر من اللازم.';

  @override
  String get playerDeinterlace => 'إزالة التشابك';

  @override
  String get playerDeinterlaceNote =>
      'تزيل الخطوط الدقيقة التي تظهر في تسجيلات التلفزيون عند الحركة.';

  @override
  String get playerBackgroundAudio => 'متابعة التشغيل في الخلفية';

  @override
  String get playerBackgroundAudioLine =>
      'تسمع الفيديو عند فتح تطبيق آخر أو إطفاء الشاشة';

  @override
  String get settingsCrashNotice => 'أُغلق SkyStream بشكل غير متوقع.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'لحفظ تقرير: $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'مشاركة التقرير';

  @override
  String get settingsCrashNoticeSave => 'حفظ التقرير…';

  @override
  String get settingsResetAlso =>
      'تبقى التنزيلات وبيانات تسجيل دخولك إلى خدمات تتبع المشاهدة وخدمة debrid. وتُزال من التطبيق حسابات الترجمة ومفاتيح API الخاصة بك.';

  @override
  String get settingsResetConfirm => 'إعادة الضبط';

  @override
  String get settingsResetClearing => 'جارٍ المسح…';

  @override
  String get settingsResetDone => 'تم مسح الإعدادات والإشارات المرجعية والسجل.';

  @override
  String get settingsResetRefused => 'تعذّرت إعادة الضبط. لم يتغير أي شيء.';

  @override
  String get settingsResetNeedsRoom => 'قد يلزم توفر بعض المساحة.';

  @override
  String get settingsResetPartly => 'لم يُمسح كل شيء.';

  @override
  String get settingsResetAgain =>
      'أعد تشغيل SkyStream وحاول مرة أخرى. قد يلزم توفر بعض المساحة.';

  @override
  String get settingsFactoryStays =>
      'تبقى التنزيلات المكتملة على هذا الجهاز، لكن SkyStream لن يعرضها بعد ذلك. ويُغلق SkyStream عند الانتهاء. افتحه من جديد للبدء من الصفر.';

  @override
  String get settingsFactorySure => 'أفهم أنه لا يمكن التراجع عن هذا';

  @override
  String get settingsFactoryStopped =>
      'توقفت إعادة الضبط. ربما حُذفت التنزيلات غير المكتملة، وبقي كل شيء آخر كما كان. حرّر بعض المساحة وحاول مرة أخرى.';

  @override
  String get settingsFactoryDownloads => 'تعذّر حذف التنزيلات غير المكتملة.';

  @override
  String get settingsFactoryDownloadsOff =>
      'بعد إعادة تشغيل SkyStream تعمل التنزيلات من جديد.';

  @override
  String get settingsFactorySignIns =>
      'تعذّر حذف بيانات تسجيل الدخول: مخزن كلمات المرور في النظام مقفل أو لا يستجيب.';

  @override
  String get settingsFactoryRest => 'حذف الباقي';

  @override
  String get settingsFactoryRefused =>
      'لم يسمح Android لـ SkyStream بحذف بياناته. احذفها من صفحة التطبيق في إعدادات Android: مساحة التخزين، ثم محو البيانات.';

  @override
  String get settingsFactoryOpenSettings => 'إعدادات Android';

  @override
  String get settingsFactoryDone =>
      'تم. افتح SkyStream من جديد للبدء من الصفر.';

  @override
  String get settingsFactoryUnfinished =>
      'لم يتمكن SkyStream من حذف كل شيء بعد. ربما يستخدم تطبيق آخر أحد الملفات.';

  @override
  String get settingsResetOnly => 'إعادة ضبط الإعدادات';

  @override
  String get settingsResetOnlyLine =>
      'تعود إعداداتك إلى قيمها الافتراضية، وتُزال بيانات تسجيل الدخول المحفوظة معها. ويبقى كل شيء آخر.';

  @override
  String get settingsSearch => 'البحث في الإعدادات';

  @override
  String get settingsLogs => 'السجلات';

  @override
  String get settingsLogsNote =>
      'ما فعله التطبيق مؤخراً، الأحدث أولاً. ويرد هذا في التقرير أيضاً، مع الأعطال الأخيرة ونوع الجهاز. وقد تظهر فيه عناوين ومواقع وأسماء مجلدات؛ أما كلمات المرور والمفاتيح فتُزال منه.';

  @override
  String get settingsLogsEmpty => 'لا توجد سجلات بعد.';

  @override
  String get settingsReportSaveAs => 'حفظ…';

  @override
  String get settingsReportSave => 'حفظ التقرير';

  @override
  String get settingsReportSaveLine => 'كملف نصي في Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'تم الحفظ باسم $file';
  }

  @override
  String get settingsReportFailed => 'تعذّرت كتابة التقرير.';

  @override
  String get settingsReportNotAllowed =>
      'لا يُسمح لـ SkyStream بكتابة الملفات هنا. اسمح بذلك من إعدادات الجهاز.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ترخيص',
      many: '$count ترخيصاً',
      few: '$count تراخيص',
      two: 'ترخيصان',
      one: 'ترخيص واحد',
      zero: 'لا تراخيص',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'مبني باستخدام Flutter';

  @override
  String get settingsLicencesUnread => 'تعذّرت قراءة التراخيص.';

  @override
  String get settingsStorage => 'التخزين وإعادة الضبط';

  @override
  String get settingsCacheNotCleared =>
      'تعذّر مسح جزء من ذاكرة التخزين المؤقت.';

  @override
  String updateYouHave(String version) {
    return 'لديك الإصدار $version';
  }

  @override
  String get updateWhatsNew => 'ما الجديد';

  @override
  String get updateHide => 'إخفاء';

  @override
  String get updateHideLine => 'زر الرجوع يخفي هذا. ويستمر التنزيل.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version جاهز للتثبيت.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'ثبّته من $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'لا يُسمح لـ SkyStream بتثبيت التطبيقات بعد. اسمح بذلك، ثم حاول مرة أخرى.';

  @override
  String get updateNotOpened => 'لم تُفتح أداة التثبيت. حاول مرة أخرى.';

  @override
  String get updateGone => 'لم يعد الملف المنزَّل موجوداً. نزّله من جديد.';

  @override
  String get updateStopped => 'توقف التنزيل. حاول مرة أخرى.';

  @override
  String get updateNoNetwork => 'تعذّر تنزيل التحديث: لا توجد شبكة.';

  @override
  String get updateDamaged => 'وصل الملف تالفاً. حاول مرة أخرى.';

  @override
  String updateNoRoom(String size) {
    return 'المساحة غير كافية: يحتاج التحديث إلى $size.';
  }

  @override
  String get updateNoFile => 'لا يتضمن هذا الإصدار ملفاً لجهازك.';

  @override
  String get updateOpenPage => 'فتح صفحة الإصدار';

  @override
  String updateUpToDate(String when) {
    return 'محدَّث · آخر فحص: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'يتوفر SkyStream $version';
  }

  @override
  String updateComing(String percent) {
    return 'جارٍ التنزيل · $percent';
  }

  @override
  String get updateReadyLine => 'جاهز للتثبيت';

  @override
  String get updateChecking => 'جارٍ الفحص…';

  @override
  String get updateNeverChecked => 'لم يتم الفحص بعد';

  @override
  String get updateCheckNoNetwork => 'تعذّر الفحص: لا توجد شبكة';

  @override
  String get updateCheckNoAnswer => 'تعذّر الفحص: لم يرد GitHub';

  @override
  String get updateCheckTooMany =>
      'تعذّر الفحص: طلبات كثيرة جداً. حاول مرة أخرى لاحقاً.';

  @override
  String get updateCheckUnread => 'تعذّر الفحص: لا يمكن قراءة رد GitHub';

  @override
  String get providersAllOff => 'مزودوك معطلون';

  @override
  String get providersAllOffBody => 'فعّل مزوداً من «الإضافات».';

  @override
  String get playerKeepRunningChannel => 'التورنت في مشغل آخر';

  @override
  String get playerKeepRunningTitle => 'يستمر SkyStream في العمل';

  @override
  String get playerKeepRunningText =>
      'فيديو المشغل الآخر يأتي من هنا. زر «إيقاف» ينهيه هناك أيضاً.';

  @override
  String get playerKeepRunningStop => 'إيقاف';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'هذا ملحق $system. أضفه من «$page».',
      'other': 'هذا مستودع $system. أضفه من «$page».',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'جارٍ الفحص…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'جارٍ فحص $done من $total مستودع…',
      many: 'جارٍ فحص $done من $total مستودعاً…',
      few: 'جارٍ فحص $done من $total مستودعات…',
      two: 'جارٍ فحص $done من مستودعين…',
      one: 'جارٍ فحص مستودع واحد…',
      zero: 'جارٍ فحص $done من $total مستودع…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'جارٍ تحديث $count مزود…',
      many: 'جارٍ تحديث $count مزوداً…',
      few: 'جارٍ تحديث $count مزودين…',
      two: 'جارٍ تحديث مزودين اثنين…',
      one: 'جارٍ تحديث مزود واحد…',
      zero: 'جارٍ تحديث $count مزود…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'غير متصل · ما هو مثبت يعمل';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count عنصر تتطلب انتباهك',
      many: '$count عنصراً تتطلب انتباهك',
      few: '$count عناصر تتطلب انتباهك',
      two: 'عنصران يتطلبان انتباهك',
      one: 'عنصر واحد يتطلب انتباهك',
      zero: 'لا شيء يتطلب انتباهك',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'تعذّر فحص $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تعذّر فحص $count مستودع',
      many: 'تعذّر فحص $count مستودعاً',
      few: 'تعذّر فحص $count مستودعات',
      two: 'تعذّر فحص مستودعين',
      one: 'تعذّر فحص مستودع واحد',
      zero: 'تعذّر فحص $count مستودع',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return 'تم تحديث $count';
  }

  @override
  String get extHubUpToDate => 'محدَّث';

  @override
  String get extHubAutomatic => 'يُحدَّث المزودون تلقائياً';

  @override
  String get extNotChecked => 'لم يتم الفحص بعد';

  @override
  String extChecked(String when) {
    return 'تم الفحص $when';
  }

  @override
  String get extAgoNow => 'الآن';

  @override
  String extAgoMinutes(int count) {
    return 'قبل $count د';
  }

  @override
  String extAgoHours(int count) {
    return 'قبل $count س';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'قبل $count يوم',
      many: 'قبل $count يوماً',
      few: 'قبل $count أيام',
      two: 'قبل يومين',
      one: 'قبل يوم واحد',
      zero: 'قبل $count يوم',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'جارٍ التثبيت…';

  @override
  String extRowUpdatingTo(String version) {
    return 'جارٍ التحديث إلى $version…';
  }

  @override
  String get extRowUpdating => 'جارٍ التحديث…';

  @override
  String get extRowRemoving => 'جارٍ الإزالة…';

  @override
  String get extRowLoading => 'جارٍ التحميل…';

  @override
  String get extRowInstallFailed => 'تعذّر التثبيت';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'فشل التحديث إلى $version';
  }

  @override
  String get extRowUpdateFailed => 'فشل التحديث';

  @override
  String get extRowRemoveFailed => 'تعذّرت الإزالة';

  @override
  String extRowUpdatedTo(String version) {
    return 'تم التحديث إلى $version';
  }

  @override
  String get extRowUpdated => 'تم التحديث';

  @override
  String get extRowRemoved => 'تمت الإزالة';

  @override
  String extRowNewer(String version) {
    return 'يتوفر الإصدار $version';
  }

  @override
  String extCheckRunning(String host) {
    return 'جارٍ التحقق لدى $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'تعذّر الوصول إلى $host';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host يحظر هذا التطبيق';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host يحوّل إلى موقع آخر';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host ما زال يطلب التحقق';
  }

  @override
  String get extCheckOutdated => 'يلزم إصدار أحدث من Android System WebView';

  @override
  String extCheckRefused(String host) {
    return '$host ما زال يرفض هذا التطبيق';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host يكرر طلب التحقق';
  }

  @override
  String get extInstallCopy => 'تثبيت هذه النسخة';

  @override
  String extInstallNamed(String name) {
    return 'تثبيت $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'تثبيت هذه النسخة من $name';
  }

  @override
  String get extNotInAnyRepository => 'بلا مستودع';

  @override
  String get extBadgeDown => 'لا يعمل';

  @override
  String get extBadgeSlow => 'بطيء';

  @override
  String get extBadgeBeta => 'تجريبي';

  @override
  String get extBadgeNew => 'جديد';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString مزود',
      many: '$countString مزوداً',
      few: '$countString مزودين',
      two: 'مزودان',
      one: 'مزود واحد',
      zero: 'لا مزودين',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'تم تثبيت $countString';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'الجديد: $countString';
  }

  @override
  String get extRepoEmpty => 'لا شيء فيه';

  @override
  String get extRepoFailed => 'تعذّر التحميل';

  @override
  String extRepoFrom(String name) {
    return 'من $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'مجموعة تتابع $countString مستودع',
      many: 'مجموعة تتابع $countString مستودعاً',
      few: 'مجموعة تتابع $countString مستودعات',
      two: 'مجموعة تتابع مستودعين',
      one: 'مجموعة تتابع مستودعاً واحداً',
      zero: 'مجموعة لا تتابع أي مستودع',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'في المستودعات';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'البحث في $countString مزود',
      many: 'البحث في $countString مزوداً',
      few: 'البحث في $countString مزودين',
      two: 'البحث في مزودين اثنين',
      one: 'البحث في مزود واحد',
      zero: 'البحث عن مزود',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'لا يوجد مزود يطابق «$query»';
  }

  @override
  String get extNothingInstalled =>
      'لا شيء مثبت بعد. افتح مستودعاً أدناه لتثبيت مزودين.';

  @override
  String get extFirstRunTitle => 'أضف مستودعاً للحصول على مزودين';

  @override
  String get extFirstRunBody =>
      'تجد في المستودعات المزودين الذين يمكنك تثبيتهم. الصق رابطاً أو اكتب رمزاً.';

  @override
  String get extAddRepository => 'إضافة مستودع';

  @override
  String get refreshRepository => 'إعادة التحميل';

  @override
  String extensionSystemOff(String system) {
    return '$system معطل';
  }

  @override
  String extFormSubtitle(String version) {
    return 'الإعدادات · الإصدار $version';
  }

  @override
  String get extFormProviders => 'المزودون';

  @override
  String get extFormNoneOn => 'جميع المزودين معطلون';

  @override
  String get extFormAddress => 'رابط الموقع';

  @override
  String get extFormAddressOwn => 'الرابط الأصلي للإضافة';

  @override
  String get extFormAddressOther => 'رابط آخر…';

  @override
  String get extFormNothing => 'لا يوجد ما يمكن ضبطه هنا.';

  @override
  String get extFormSwitchOn => 'تظهر جميع الإعدادات بعد التفعيل.';

  @override
  String get extFormNotRunning => 'الإضافة ليست قيد التشغيل الآن';

  @override
  String get extFormReading => 'جارٍ قراءة الإعدادات…';

  @override
  String extFormMissing(String reason) {
    return 'قد تكون بعض الإعدادات ناقصة: $reason';
  }

  @override
  String get extFormDiscardTitle => 'تجاهل التغييرات؟';

  @override
  String get extFormDiscard => 'تجاهل';

  @override
  String get extFormKeepEditing => 'متابعة التعديل';

  @override
  String get extFormNotSaved =>
      'تعذّر الحفظ. ما غيّرته ما زال هنا. حاول مرة أخرى.';

  @override
  String get extFormNoRoom =>
      'تعذّر الحفظ: لا مساحة على هذا الجهاز. ما غيّرته ما زال هنا. حرّر بعض المساحة، ثم احفظ مرة أخرى.';

  @override
  String get extFormSaved => 'تم حفظ الإعدادات';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$off مزود معطلون من أصل $all',
      many: '$off مزوداً معطلون من أصل $all',
      few: '$off مزودين معطلون من أصل $all',
      two: 'مزودان معطلان من أصل $all',
      one: 'مزود واحد معطل من أصل $all',
      zero: 'لا مزود معطل من أصل $all',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'سيُثبَّت الإصدار $version من $repoName مكان النسخة التي لديك، وبعدها تأتي تحديثاتها من $repoName وحده.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'ما ضبطته في هذه الإضافة، ومنه كلمات المرور، يبقى مع النسخة التي لديك الآن، ويعود إن عدت إليها. أما النسخة الجديدة فتبدأ من الصفر. لا تثبّتها إلا إن كان $repoName محل ثقتك.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'المتابعة من $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'المتابعة من $time، حيث توقفت على جهاز آخر';
  }

  @override
  String extInstallFrom(String name) {
    return 'التثبيت من $name';
  }

  @override
  String get extDetailUpdatesFrom => 'التحديثات من';

  @override
  String get extDetailAlsoIn => 'أيضاً في';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version (يتوفر $newer)';
  }

  @override
  String get extDetailAuthors => 'المؤلفون';

  @override
  String get extDetailLanguages => 'اللغات';

  @override
  String get extDetailTypes => 'الأنواع';

  @override
  String get extDetailSize => 'الحجم';

  @override
  String get extDetailPackage => 'معرّف الحزمة';

  @override
  String get extDetailUnlisted => 'يستمر العمل، لكن دون مزيد من التحديثات';

  @override
  String extDetailUndo(String name) {
    return 'للتراجع، أعد التثبيت من $name';
  }

  @override
  String extRemoveBody(String name) {
    return 'تبقى الإشارات المرجعية من $name. وما ضبطته في الإضافة، ومنه كلمات المرور، يبقى على هذا الجهاز حتى تحذفه.';
  }

  @override
  String get extForget => 'حذف إعدادات الإضافة';

  @override
  String extForgetTitle(String name) {
    return 'حذف إعدادات $name؟';
  }

  @override
  String get extForgetBody =>
      'سيُحذف كل ما حفظته الإضافة على هذا الجهاز، ومنه كلمات المرور. وإن ثُبّتت من جديد، تبدأ من الصفر.';

  @override
  String extForgotten(String name) {
    return 'تم حذف إعدادات $name';
  }

  @override
  String extToastInstalled(String name) {
    return 'تم تثبيت $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'تم تحديث $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'تعذّر تثبيت $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'تعذّر تحديث $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'تعذّرت إزالة $name';
  }

  @override
  String extRemoveRepoGoes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'سيُزال المستودع و$countString مزود مثبت منه.',
      many: 'سيُزال المستودع و$countString مزوداً مثبتاً منه.',
      few: 'سيُزال المستودع و$countString مزودين مثبتين منه.',
      two: 'سيُزال المستودع والمزودان المثبتان منه.',
      one: 'سيُزال المستودع والمزود المثبت منه.',
      zero: 'سيُزال المستودع و$countString مزود مثبت منه.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'سيُزال المستودع.';

  @override
  String get extRemoveRepoNothing => 'لا شيء مثبت منه.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'يبقى $countString مزود، ومن $name تأتي تحديثاتهم.',
      many: 'يبقى $countString مزوداً، ومن $name تأتي تحديثاتهم.',
      few: 'يبقى $countString مزودين، ومن $name تأتي تحديثاتهم.',
      two: 'يبقى مزودان، ومن $name تأتي تحديثاتهما.',
      one: 'يبقى مزود واحد، ومن $name تأتي تحديثاته.',
      zero: 'يبقى $countString مزود، ومن $name تأتي تحديثاتهم.',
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
      other: 'يبقى $countString مزود، لكن دون مزيد من التحديثات.',
      many: 'يبقى $countString مزوداً، لكن دون مزيد من التحديثات.',
      few: 'يبقى $countString مزودين، لكن دون مزيد من التحديثات.',
      two: 'يبقى مزودان، لكن دون مزيد من التحديثات.',
      one: 'يبقى مزود واحد، لكن دون مزيد من التحديثات.',
      zero: 'يبقى $countString مزود، لكن دون مزيد من التحديثات.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'تبقى إعدادات ما سيُزال، ومنها كلمات المرور، على هذا الجهاز.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'متابعة $name ستُلغى.';
  }

  @override
  String get extRemoveRepoChanged => 'تغيّر شيء في هذه الأثناء.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'سيُثبَّت الإصدار $version من $repoName، وبعدها تأتي التحديثات من $repoName وحده.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'ما تركته النسخة المُزالة على هذا الجهاز، ومنه كلمات المرور، يبقى لها وحدها، ولا يمكن للنسخة الجديدة قراءته. لا تثبّتها إلا إن كان $repoName محل ثقتك.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'لتشغيل التورنت عبر خدمة debrid لديك، كروابط مباشرة.';

  @override
  String get debridNotPremium => 'الحساب ليس مدفوعاً';

  @override
  String debridCodeRefused(String service) {
    return 'لم يعد $service يقبل الرمز';
  }

  @override
  String get debridCodeUnread => 'تتعذّر قراءة الرمز المحفوظ الآن';

  @override
  String get debridStoreUnread => 'تتعذّر قراءة التخزين المحمي الآن';

  @override
  String get debridService => 'الخدمة';

  @override
  String get debridCode => 'الرمز';

  @override
  String get debridShowCode => 'إظهار الرمز';

  @override
  String debridCodeFrom(String page) {
    return 'انسخه من $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'أدخل رمز $service الخاص بك.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'أدخل رمز $service الخاص بك. إن كان هناك رمز محفوظ، فلا يمكن قراءته الآن.';
  }

  @override
  String get debridCodeSaved => 'يوجد رمز محفوظ.';

  @override
  String get debridReplace => 'استبدال';

  @override
  String debridCodeWrong(String service) {
    return 'يقول $service إن هذا الرمز خاطئ. انسخه مرة أخرى من صفحة حسابك.';
  }

  @override
  String debridNoAnswer(String service) {
    return 'لم يرد $service في الوقت المناسب.';
  }

  @override
  String get debridOffline => 'يبدو أنك غير متصل بالإنترنت.';

  @override
  String debridTrouble(String service) {
    return 'لدى $service مشكلة الآن.';
  }

  @override
  String debridTooMany(String service) {
    return 'وصلت إلى $service طلبات كثيرة جداً. انتظر دقيقة.';
  }

  @override
  String debridBlocked(String service) {
    return '$service يرفض هذه الشبكة. قد يكون السبب VPN أو مزود الإنترنت لديك.';
  }

  @override
  String debridLocked(String service) {
    return 'قفل $service هذا الحساب.';
  }

  @override
  String debridSays(String service, String message) {
    return 'يقول $service: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return 'أرسل $service رداً غير مفهوم. حاول مرة أخرى لاحقاً.';
  }

  @override
  String get debridNotSaved => 'تعذّر حفظ الرمز. هل القرص ممتلئ؟';

  @override
  String get debridNotDeleted => 'تعذّر حذف الرمز. هل القرص ممتلئ؟';

  @override
  String get debridCodeUnreadNote =>
      'تتعذّر قراءة الرمز المحفوظ الآن. تبقى خدمة debrid معطلة حتى تصبح قراءته ممكنة.';

  @override
  String get debridStoreUnreadNote =>
      'تتعذّر قراءة التخزين المحمي الآن. ولن يعمل أي رمز محفوظ فيه حتى تصبح قراءته ممكنة.';

  @override
  String get debridDisconnectBody =>
      'سيُحذف الرمز المحفوظ. وللربط من جديد عليك إدخاله مرة أخرى.';

  @override
  String get libraryReasonDebridSignIn => 'سجّل الدخول إلى خدمة debrid لديك';

  @override
  String get libraryReasonDebridAccount =>
      'حساب debrid لديك لا يقبل المزيد الآن';

  @override
  String get libraryReasonDebridFetch => 'تعذّر على خدمة debrid لديك جلب هذا';

  @override
  String get libraryDebridFetches => 'خدمة debrid لديك تجلب هذا الآن';

  @override
  String get libraryNoticeOpen => 'افتح SkyStream للمتابعة.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString تنزيل',
      many: '$countString تنزيلاً',
      few: '$countString تنزيلات',
      two: 'تنزيلان',
      one: 'تنزيل واحد',
      zero: 'لا تنزيلات',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'اكتمل $count تنزيل',
      many: 'اكتمل $count تنزيلاً',
      few: 'اكتملت $count تنزيلات',
      two: 'اكتمل تنزيلان',
      one: 'اكتمل تنزيل واحد',
      zero: 'لم يكتمل أي تنزيل',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'توقف $count تنزيل',
      many: 'توقف $count تنزيلاً',
      few: 'توقفت $count تنزيلات',
      two: 'توقف تنزيلان',
      one: 'توقف تنزيل واحد',
      zero: 'لم يتوقف أي تنزيل',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'في انتظار توفر مزيد من ذاكرة RAM على هذا الجهاز';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'تثبيت الكل ($countString)';
  }

  @override
  String get extAllInstalled => 'تم تثبيت الكل';

  @override
  String get extStop => 'إيقاف';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'جارٍ تثبيت $atString من $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'فشل $countString';
  }

  @override
  String get extInstallStopped => 'توقف التثبيت';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString إضافة من مستودع آخر',
      many: '$countString إضافة من مستودع آخر',
      few: '$countString إضافات من مستودع آخر',
      two: 'إضافتان من مستودع آخر',
      one: 'إضافة واحدة من مستودع آخر',
      zero: 'لا إضافات من مستودع آخر',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'النسخة المثبتة من $name';
  }

  @override
  String get extStopFollowing => 'إلغاء المتابعة';

  @override
  String extStopFollowingAsk(String name) {
    return 'إلغاء متابعة $name؟';
  }

  @override
  String get extStopFollowingBody =>
      'تبقى المستودعات التي جاءت منها، ومعها إضافاتها. ولن تُضاف بعد الآن المستودعات الجديدة المدرجة فيها.';

  @override
  String get extCollectionBrought => 'المستودعات التي جلبتها';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مستودع آخر مدرج فيها ليست هنا.',
      many: '$count مستودعاً آخر مدرجاً فيها ليست هنا.',
      few: '$count مستودعات أخرى مدرجة فيها ليست هنا.',
      two: 'مستودعان آخران مدرجان فيها ليسا هنا.',
      one: 'مستودع واحد آخر مدرج فيها ليس هنا.',
      zero: '$count مستودع آخر مدرج فيها ليست هنا.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone => 'لا يوجد أي من مستودعاتها هنا.';

  @override
  String get extAddHelp => 'الصق رابطاً، أو اكتب رمزاً.';

  @override
  String get extAddField => 'رابط المستودع أو رمزه';

  @override
  String get extAddPaste => 'لصق';

  @override
  String get extAddNothingToPaste => 'لا يوجد نص للصقه';

  @override
  String get extAddAdd => 'إضافة';

  @override
  String get extAddAdding => 'جارٍ الإضافة…';

  @override
  String extAddReading(int done, int total) {
    return 'المستودع $done من $total…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'فتح $page';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'تمت إضافة $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'تمت إضافة $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تمت إضافة $count مستودع من $name',
      many: 'تمت إضافة $count مستودعاً من $name',
      few: 'تمت إضافة $count مستودعات من $name',
      two: 'تمت إضافة مستودعين من $name',
      one: 'تمت إضافة مستودع واحد من $name',
      zero: 'تمت إضافة $count مستودع من $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return 'تمت إضافة $count من أصل $total من مستودعات $name';
  }

  @override
  String extAddAlready(String name) {
    return 'مضاف بالفعل · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'الإعدادات، تتطلب انتباهك';

  @override
  String extNewsUpdatedOne(String name) {
    return 'تم تحديث $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'تم تحديث $first و$second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم تحديث $count مزود',
      many: 'تم تحديث $count مزوداً',
      few: 'تم تحديث $count مزودين',
      two: 'تم تحديث مزودين اثنين',
      one: 'تم تحديث مزود واحد',
      zero: 'تم تحديث $count مزود',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'مزود جديد: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'مزودان جديدان: $first و$second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مزود جديد',
      many: '$count مزوداً جديداً',
      few: '$count مزودين جدد',
      two: 'مزودان جديدان',
      one: 'مزود جديد واحد',
      zero: 'لا مزودين جدد',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم تحديث $count إضافة',
      many: 'تم تحديث $count إضافة',
      few: 'تم تحديث $count إضافات',
      two: 'تم تحديث إضافتين',
      one: 'تم تحديث إضافة واحدة',
      zero: 'تم تحديث $count إضافة',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'إضافة جديدة: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'إضافتان جديدتان: $first و$second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count إضافة جديدة',
      many: '$count إضافة جديدة',
      few: '$count إضافات جديدة',
      two: 'إضافتان جديدتان',
      one: 'إضافة جديدة واحدة',
      zero: 'لا إضافات جديدة',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'لا يُعرف إلى أي مستودع تعود إعدادات هذه الإضافة، لذا قد تقرؤها النسخة الجديدة، ومنها كلمات المرور. لا تثبّتها إلا إن كان $repoName محل ثقتك.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'ما ضبطته في هذه الإضافة، ومنه كلمات المرور، كان للنسخة من $repoName، لذا تحصل عليه النسخة الجديدة. لا تثبّتها إلا إن كان $repoName محل ثقتك.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'ما ضبطته في هذه الإضافة، ومنه كلمات المرور، محفوظ للنسخة من $source. ولا يمكن للنسخة الجديدة قراءته. لا تثبّتها إلا إن كان $repoName محل ثقتك.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'ما ضبطته في هذه الإضافة، ومنه كلمات المرور، يبقى مع النسخة التي لديك الآن. وتستعيد النسخة الجديدة ما ضبطته حين كانت من $repoName. لا تثبّتها إلا إن كان $repoName محل ثقتك.';
  }

  @override
  String extKeptFrom(String source) {
    return 'إعدادات النسخة من $source محفوظة. ولا يمكن لهذه النسخة قراءتها.';
  }

  @override
  String get extKeptOld =>
      'توجد إعدادات سابقة محفوظة، لكن لا يُعرف إلى أي مستودع تعود. ولا يمكن لهذه النسخة قراءتها.';

  @override
  String get extKeptUse => 'استخدامها هنا';

  @override
  String extKeptUseFrom(String source) {
    return 'استخدام الإعدادات من $source';
  }

  @override
  String get extKeptUseOld => 'استخدام الإعدادات السابقة';

  @override
  String extKeptTitle(String name) {
    return 'استخدام إعدادات $name هذه هنا؟';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'عندها يمكن لهذه النسخة من $name قراءة ما ضبطته لنسخة $source، ومنه كلمات المرور، ويُحذف ما ضبطته في هذه النسخة. لا تفعل ذلك إلا إن كان $repoName محل ثقتك.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'لا يُعرف إلى أي مستودع تعود هذه الإعدادات. وإن استخدمتها هنا، يمكن لهذه النسخة من $name قراءتها، ومنها كلمات المرور، ويُحذف ما ضبطته في هذه النسخة. لا تفعل ذلك إلا إن كان $repoName محل ثقتك.';
  }

  @override
  String extKeptUsed(String name) {
    return 'صارت الإعدادات متاحة لـ $name';
  }

  @override
  String get titleChannelDetails => 'تفاصيل القناة';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'الجودة الآن $quality. أما $better فثقيلة جداً على هذا الجهاز.';
  }

  @override
  String get titleDownloadByDebrid => 'ستجلبه خدمة debrid لديك';

  @override
  String get titleDownloadAllByDebrid => 'ستجلب خدمة debrid لديك هذه الحلقات';

  @override
  String titleDebridRefused(String service) {
    return '$service يرفض الرمز';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'أدخله من جديد من $settings › $accounts، في خانة $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'تأتي التحديثات الآن من $name';
  }

  @override
  String get extAboutProvider => 'حول هذا المزود';

  @override
  String extHubPaused(String system) {
    return 'التحديثات متوقفة: $system معطل';
  }

  @override
  String get extNuvioSwitch => 'أدوات استخراج Nuvio';

  @override
  String get extNuvioOn =>
      'تعثر على مصادر للأفلام والمسلسلات إلى جانب إضافاتك الأخرى.';

  @override
  String get extNuvioOff =>
      'معطلة: لا يجري البحث في أي أداة استخراج. ولا يُزال أي شيء.';

  @override
  String get extLeftForgetOne => 'حذف الإعدادات';

  @override
  String get extLeftForget => 'حذف الإعدادات';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'بقيت إعدادات $countString مزود',
      many: 'بقيت إعدادات $countString مزوداً',
      few: 'بقيت إعدادات $countString مزودين',
      two: 'بقيت إعدادات مزودين اثنين',
      one: 'بقيت إعدادات مزود واحد',
      zero: 'لم تبقَ إعدادات',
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
      other: 'بقيت إعدادات $countString مزود',
      many: 'بقيت إعدادات $countString مزوداً',
      few: 'بقيت إعدادات $countString مزودين',
      two: 'بقيت إعدادات مزودين اثنين',
      one: 'بقيت إعدادات مزود واحد',
      zero: 'لم تبقَ إعدادات',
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
      other: 'حذف إعدادات $countString مزود؟',
      many: 'حذف إعدادات $countString مزوداً؟',
      few: 'حذف إعدادات $countString مزودين؟',
      two: 'حذف إعدادات مزودين اثنين؟',
      one: 'حذف إعدادات مزود واحد؟',
      zero: 'حذف إعدادات $countString مزود؟',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => 'تُحذف كلمات المرور أيضاً. لا يمكن التراجع عن هذا.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم حذف إعدادات $countString مزود',
      many: 'تم حذف إعدادات $countString مزوداً',
      few: 'تم حذف إعدادات $countString مزودين',
      two: 'تم حذف إعدادات مزودين اثنين',
      one: 'تم حذف إعدادات مزود واحد',
      zero: 'تم حذف إعدادات $countString مزود',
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
      other: 'تعذّر حذف إعدادات $countString مزود',
      many: 'تعذّر حذف إعدادات $countString مزوداً',
      few: 'تعذّر حذف إعدادات $countString مزودين',
      two: 'تعذّر حذف إعدادات مزودين اثنين',
      one: 'تعذّر حذف إعدادات مزود واحد',
      zero: 'تعذّر حذف إعدادات $countString مزود',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'لم تبقَ إعدادات لحذفها';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'جارٍ تحديث $countString إضافة…',
      many: 'جارٍ تحديث $countString إضافة…',
      few: 'جارٍ تحديث $countString إضافات…',
      two: 'جارٍ تحديث إضافتين…',
      one: 'جارٍ تحديث إضافة واحدة…',
      zero: 'جارٍ تحديث $countString إضافة…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'غير متصل · ما هو مثبت يعمل';

  @override
  String get extHubAutomaticExtensions => 'تُحدَّث الإضافات تلقائياً';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString إضافة',
      many: '$countString إضافة',
      few: '$countString إضافات',
      two: 'إضافتان',
      one: 'إضافة واحدة',
      zero: 'لا إضافات',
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
      other: 'البحث في $countString إضافة',
      many: 'البحث في $countString إضافة',
      few: 'البحث في $countString إضافات',
      two: 'البحث في إضافتين',
      one: 'البحث في إضافة واحدة',
      zero: 'البحث عن إضافة',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'لا توجد إضافة تطابق «$query»';
  }

  @override
  String get extNothingInstalledExtensions =>
      'لا شيء مثبت بعد. افتح مستودعاً أدناه لتثبيت إضافات.';

  @override
  String get extFirstRunExtensionsTitle => 'أضف مستودعاً للحصول على إضافات';

  @override
  String get extFirstRunExtensionsBody =>
      'تجد في المستودعات الإضافات التي يمكنك تثبيتها. الصق رابطاً أو اكتب رمزاً.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'سيُزال المستودع و$countString إضافة مثبتة منه.',
      many: 'سيُزال المستودع و$countString إضافة مثبتة منه.',
      few: 'سيُزال المستودع و$countString إضافات مثبتة منه.',
      two: 'سيُزال المستودع والإضافتان المثبتتان منه.',
      one: 'سيُزال المستودع والإضافة المثبتة منه.',
      zero: 'سيُزال المستودع و$countString إضافة مثبتة منه.',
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
      other: 'تبقى $countString إضافة، لكن دون مزيد من التحديثات.',
      many: 'تبقى $countString إضافة، لكن دون مزيد من التحديثات.',
      few: 'تبقى $countString إضافات، لكن دون مزيد من التحديثات.',
      two: 'تبقى إضافتان، لكن دون مزيد من التحديثات.',
      one: 'تبقى إضافة واحدة، لكن دون مزيد من التحديثات.',
      zero: 'تبقى $countString إضافة، لكن دون مزيد من التحديثات.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'حول هذه الإضافة';

  @override
  String get extAboutScraper => 'حول أداة الاستخراج هذه';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'الإشارات المرجعية من $name تبقى محفوظة.';
  }

  @override
  String get extAddHelpLink =>
      'الصق رابطاً عادياً أو رابط CloudStream (cloudstreamrepo://)، أو اكتب رمزاً.';

  @override
  String get extAddsRepositories => 'تضيف مستودعات';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names و$countString غيرها';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'الإصدار $version جاهز، ويُثبَّت متى كان $system مفعلاً.';
  }

  @override
  String extAddedBy(String name) {
    return 'أضافته $name';
  }

  @override
  String extOpenSite(String host) {
    return 'فتح $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'الدعم ($countString)';
  }

  @override
  String get extWindowOpening => 'جارٍ فتح الإعدادات…';

  @override
  String get extWindowOpeningMessages => 'جارٍ فتح الرسائل…';

  @override
  String get extWindowNone => 'لم تعد هناك نافذة إعدادات';

  @override
  String get extWindowNoMessages => 'لم تعد هناك رسائل';

  @override
  String get extWindowNotOpened => 'تعذّر فتح النافذة';

  @override
  String get extWindowApplying => 'جارٍ تطبيق الإعدادات…';

  @override
  String get extWindowApplied => 'تم تطبيق الإعدادات';

  @override
  String get extWindowNotApplied => 'تم الحفظ، لكن التحميل يفشل الآن';

  @override
  String get extWindowStopped => 'توقفت النافذة عن العمل';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'ذاكرة RAM في هذا الجهاز قليلة، لذا لا يستخدم إلا واحداً';

  @override
  String get extFormPassword => 'توجد كلمة مرور محفوظة';

  @override
  String get extFormPasswordShut =>
      'توجد كلمة مرور محفوظة، لكن لا يمكن قراءتها الآن';

  @override
  String get extFormPasswordLost => 'لم تعد قراءة كلمة المرور المحفوظة ممكنة';

  @override
  String get extFormPasswordReplace => 'استبدال';

  @override
  String get extFormPasswordRemove => 'إزالة';

  @override
  String get extFormPasswordGoes => 'ستُزال عند الحفظ';

  @override
  String get extFormPasswordEmpty =>
      'اترك الحقل فارغاً للإبقاء على كلمة المرور المحفوظة.';

  @override
  String get extFormNoNumber => 'هذا ليس رقماً';

  @override
  String get extFormNotChosen => 'لم يتم الاختيار';

  @override
  String get extFormDefaults => 'استخدام القيم الافتراضية';

  @override
  String get extFormShut =>
      'تتعذّر قراءة كلمة المرور المحفوظة الآن لأن التخزين المحمي في هذا الجهاز لا يستجيب. ولن تعمل أداة الاستخراج هذه حتى يستجيب.';

  @override
  String get extFormLost =>
      'لم تعد قراءة بعض الإعدادات المحفوظة ممكنة على هذا الجهاز. ولن تعمل أداة الاستخراج هذه حتى تُدخلها من جديد وتحفظها.';

  @override
  String get extFormKeyShut =>
      'تعذّر الحفظ: التخزين المحمي في هذا الجهاز لا يستجيب. ما غيّرته ما زال هنا. حاول مرة أخرى، أو اختر «الحفظ على أي حال»: وعندها عليك أن تُدخل من جديد جميع كلمات المرور الأخرى التي حفظتها لأدوات الاستخراج.';

  @override
  String get extFormUnread =>
      'تتعذّر قراءة الإعدادات المحفوظة الآن. لكنها لم تُحذف.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. لم تُحذف الإعدادات المحفوظة.';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString أداة استخراج',
      many: '$countString أداة استخراج',
      few: '$countString أدوات استخراج',
      two: 'أداتا استخراج',
      one: 'أداة استخراج واحدة',
      zero: 'لا أدوات استخراج',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString مفعلة';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'تمت إزالة $countString';
  }

  @override
  String get extNotCheckedNow => 'لم يُفحص';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'البحث في $countString أداة استخراج',
      many: 'البحث في $countString أداة استخراج',
      few: 'البحث في $countString أدوات استخراج',
      two: 'البحث في أداتي استخراج',
      one: 'البحث في أداة استخراج واحدة',
      zero: 'البحث عن أداة استخراج',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'لا توجد أداة استخراج تطابق «$query»';
  }

  @override
  String get extNothingOn =>
      'لا توجد أداة استخراج مفعلة. افتح مستودعاً أدناه لتفعيل بعضها.';

  @override
  String get extFirstRunScrapersTitle =>
      'أضف مستودعاً للحصول على أدوات استخراج';

  @override
  String get extFirstRunScrapersBody =>
      'تجد في المستودعات أدوات الاستخراج التي يمكنك تفعيلها. الصق رابط أحدها.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'جارٍ تحديث $countString أداة استخراج…',
      many: 'جارٍ تحديث $countString أداة استخراج…',
      few: 'جارٍ تحديث $countString أدوات استخراج…',
      two: 'جارٍ تحديث أداتي استخراج…',
      one: 'جارٍ تحديث أداة استخراج واحدة…',
      zero: 'جارٍ تحديث $countString أداة استخراج…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'غير متصل · تبقى أدواتك كما هي';

  @override
  String get extHubAutomaticScrapers => 'تحديث تلقائي للأدوات';

  @override
  String get extTest => 'اختبار';

  @override
  String get extTesting => 'جارٍ الاختبار…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString مصدر',
      many: '$countString مصدراً',
      few: '$countString مصادر',
      two: 'مصدران',
      one: 'مصدر واحد',
      zero: 'لا مصادر',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'حتى ${height}p';
  }

  @override
  String get extTestNone => 'لا مصادر لعنوان الاختبار';

  @override
  String get extTestNoneWhy =>
      'قد لا يتوفر العنوان أصلاً لدى أداة مخصصة لموقع صغير أو محلي';

  @override
  String get extTestFailed => 'فشل الاختبار';

  @override
  String extTestFailedWhy(String reason) {
    return 'فشل الاختبار: $reason';
  }

  @override
  String get extPasswordMissing => 'كلمة المرور مفقودة';

  @override
  String get extPasswordMissingWhy =>
      'لا يستطيع هذا الجهاز قراءة كلمة المرور المحفوظة. أدخلها من جديد في إعدادات أداة الاستخراج.';

  @override
  String extLeftOut(String name) {
    return 'لا تعمل إلى جانب $name';
  }

  @override
  String get extLeftOutWhy =>
      'يمكن تفعيل واحدة فقط من الاثنتين. لاستخدام هذه يجب تعطيل الأخرى';

  @override
  String get extBadgeOffByDefault => 'معطلة افتراضياً';

  @override
  String get extBadgeLimited => 'محدودة';

  @override
  String get extBadgeNotHere => 'ليست لهذا الجهاز';

  @override
  String get extMarkOffByDefault => 'يتركها مؤلفها معطلة حتى تفعّلها';

  @override
  String get extMarkLimited => 'يقول مؤلفها إنها تعثر على مصادر قليلة';

  @override
  String get extMarkNotHere =>
      'صنعها مؤلفها لأنواع أخرى من الأجهزة، لذا لا يمكن تفعيلها هنا';

  @override
  String get extDetailFormats => 'الصيغ';

  @override
  String get extTurnAllOn => 'تفعيل الكل';

  @override
  String get extTurnAllOff => 'تعطيل الكل';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم تفعيل $countString أداة استخراج',
      many: 'تم تفعيل $countString أداة استخراج',
      few: 'تم تفعيل $countString أدوات استخراج',
      two: 'تم تفعيل أداتي استخراج',
      one: 'تم تفعيل أداة استخراج واحدة',
      zero: 'كلها مفعلة بالفعل',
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
      other: 'تم تعطيل $countString أداة استخراج',
      many: 'تم تعطيل $countString أداة استخراج',
      few: 'تم تعطيل $countString أدوات استخراج',
      two: 'تم تعطيل أداتي استخراج',
      one: 'تم تعطيل أداة استخراج واحدة',
      zero: 'كلها معطلة بالفعل',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'ستُزال أدوات الاستخراج التابعة له من هذا الجهاز، مع إعداداتها وكلمات مرورها. وتبقى الإعدادات التي تستخدمها أيضاً أداة من مستودع آخر.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString من أدوات هذا المستودع مفعلة.',
      many: '$countString من أدوات هذا المستودع مفعلة.',
      few: '$countString من أدوات هذا المستودع مفعلة.',
      two: 'اثنتان من أدوات هذا المستودع مفعلتان.',
      one: 'واحدة من أدوات هذا المستودع مفعلة.',
      zero: 'لا شيء من أدوات هذا المستودع مفعل.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'الصق رابط ملف manifest الخاص بمستودع Nuvio هنا.';

  @override
  String get extAddFieldAddress => 'رابط المستودع';

  @override
  String get libraryFolderLost =>
      'سيُحفظ ضمن ملفات SkyStream الخاصة. لم يعد بإمكان التطبيق استخدام مجلد التنزيل السابق.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'تعذّر نقل إعداداتك.',
      'secrets': 'تعذّر نقل بيانات تسجيل الدخول.',
      'history': 'تعذّر نقل سجل المشاهدة.',
      'library': 'تعذّر نقل إشاراتك المرجعية.',
      'downloads': 'تعذّر نقل تنزيلاتك.',
      'extensionData': 'تعذّر نقل ما حفظته إضافاتك.',
      'extensions': 'تعذّر نقل إضافاتك.',
      'other': 'تعذّر نقل جزء من مكتبتك.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'حاول مرة أخرى، أو تخطَّ هذا الجزء. سيبقى على هذا الجهاز.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'توقف التحديث عند إعداداتك.',
      'secrets': 'توقف التحديث عند بيانات تسجيل الدخول.',
      'history': 'توقف التحديث عند سجل المشاهدة.',
      'library': 'توقف التحديث عند إشاراتك المرجعية.',
      'downloads': 'توقف التحديث عند تنزيلاتك.',
      'extensionData': 'توقف التحديث عند ما حفظته إضافاتك.',
      'extensions': 'توقف التحديث عند إضافاتك.',
      'other': 'توقف التحديث عند جزء من مكتبتك.',
    });
    return '$_temp0 حاول مرة أخرى، أو تخطَّ هذا الجزء. سيبقى على هذا الجهاز.';
  }

  @override
  String get migrationStoppedAgain =>
      'حاول مرة أخرى، أو تخطَّ الباقي. سيبقى على هذا الجهاز.';

  @override
  String get migrationNoRoom => 'لم تبقَ مساحة على هذا الجهاز.';

  @override
  String get migrationNoRoomHint =>
      'حرّر بعض المساحة، ثم حاول مرة أخرى. أو افتح SkyStream الآن: سيحاول من جديد عند بدء تشغيله القادم.';

  @override
  String get migrationNoRoomOnly => 'حرّر بعض المساحة، ثم حاول مرة أخرى.';

  @override
  String get migrationNotRead => 'لم يكتمل تحديث مكتبتك.';

  @override
  String get migrationNotReadHint =>
      'حاول مرة أخرى. أو افتح SkyStream الآن: سيحاول من جديد عند بدء تشغيله القادم.';

  @override
  String get migrationTryAgain => 'إعادة المحاولة';

  @override
  String get migrationContinue => 'تخطي هذا الجزء';

  @override
  String get migrationContinueRest => 'تخطي الباقي';

  @override
  String get migrationNotNow => 'ليس الآن';

  @override
  String get importNewsTitle => 'لم يُنقل كل شيء من الإصدار القديم';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'الإعدادات',
      'secrets': 'بيانات تسجيل الدخول',
      'history': 'سجل المشاهدة',
      'library': 'الإشارات المرجعية',
      'downloads': 'التنزيلات',
      'extensionData': 'ما حفظته الإضافات',
      'extensions': 'الإضافات',
      'other': 'جزء من مكتبتك',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'ما زالت بيانات الإصدار القديم على هذا الجهاز. حاول مرة أخرى الآن، أو لاحقًا من $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'يجب تثبيت $count إضافة من جديد',
      many: 'يجب تثبيت $count إضافة من جديد',
      few: 'يجب تثبيت $count إضافات من جديد',
      two: 'يجب تثبيت إضافتين من جديد',
      one: 'يجب تثبيت إضافة واحدة من جديد',
      zero: 'يجب تثبيت $count إضافة من جديد',
    );
    return '$_temp0، من «$settings».';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'إن كنت قد سجّلت الدخول إلى خدمات تتبع المشاهدة، فسجّل الدخول من جديد من $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'ليس لدى إضافاتك صفحة تعرضها «الرئيسية». ابحث عن العناوين في «استكشاف» أو من «بحث».';

  @override
  String get extAddonsTitle => 'ملحقاتك';

  @override
  String get extAddonsOrder =>
      'يجري البحث في الملحقات بهذا الترتيب. وتأتي تفاصيل العنوان من أول ملحق يوفرها.';

  @override
  String get extAddonsNone =>
      'لا توجد ملحقات بعد. أضف واحداً برابطه، أو اختر واحداً أدناه.';

  @override
  String get extAddonLink => 'رابط الملحق';

  @override
  String get extAddonHelp =>
      'الصق رابط الملحق أو رابط Stremio (stremio://). وبعد إعداد ملحق على موقعه، انسخ الرابط من زر Install هناك.';

  @override
  String get extAddonCatalogs => 'الكتالوجات';

  @override
  String extAddonAnswered(String when) {
    return 'وصل الرد $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'فشل الفحص $when: $reason';
  }

  @override
  String get extAddonNeedsSetup => 'لم يتم الإعداد';

  @override
  String get extAddonOffHelps =>
      'معطل. ما زال يوفر التفاصيل والبحث للملحقات الأخرى.';

  @override
  String get extAddonSetUp => 'إعداد';

  @override
  String extAddonSetUpNamed(String name) {
    return 'إعداد $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'أعدّه على هاتف أو كمبيوتر من $host، ثم أضف الرابط الذي تحصل عليه.';
  }

  @override
  String get extAddonConfigure => 'الإعداد في المتصفح';

  @override
  String get extAddonAgain => 'الإضافة من جديد';

  @override
  String extAddonAgainNamed(String name) {
    return 'إضافة $name من جديد';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'الأولوية $place من $count';
  }

  @override
  String get extAddonMoveUp => 'نقل لأعلى';

  @override
  String get extAddonMoveDown => 'نقل لأسفل';

  @override
  String get extAddonCheck => 'فحص هذا الملحق';

  @override
  String get extAddonHelps => 'مساعدة الملحقات الأخرى';

  @override
  String get extAddonHelpsLine =>
      'يوفر التفاصيل والبحث حين لا توفرهما الملحقات الأخرى. ومن دونه لن تُفتح بعض العناوين.';

  @override
  String get extAddonRemoveBody =>
      'ستُزال كتالوجاته ومصادره. وتبقى إشاراتك المرجعية منه، وتُفتح إن توفرت لدى ملحق آخر.';

  @override
  String get extAddonRemoveHelps =>
      'سيظل يوفر التفاصيل والبحث للملحقات الأخرى.';

  @override
  String extAddonReplaced(String name) {
    return 'تم تحديث $name. حلّ الإعداد الجديد محل القديم.';
  }

  @override
  String get extAddonServer => 'الخادم';

  @override
  String get extAddonGives => 'ما يوفره';

  @override
  String get extAddonAbout => 'حول هذا الملحق';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'البحث في $count ملحق',
      many: 'البحث في $count ملحقاً',
      few: 'البحث في $count ملحقات',
      two: 'البحث في ملحقين',
      one: 'البحث في ملحق واحد',
      zero: 'البحث عن ملحق',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'لا يوجد ملحق يطابق «$query»';
  }

  @override
  String get extAboutCinemeta =>
      'قوائم الأفلام والمسلسلات من Stremio نفسه، مع تفاصيلها';

  @override
  String get extAboutOpenSubtitles => 'ترجمات بلغات كثيرة';

  @override
  String get extDiscoverTitle => 'اكتشف ملحقات';

  @override
  String extDiscoverFailed(String reason) {
    return 'تعذّر تحميل قائمة الملحقات: $reason';
  }

  @override
  String get extDiscoverEmpty => 'قائمة Stremio فارغة الآن.';

  @override
  String get extDiscoverOffline =>
      'أنت غير متصل بالإنترنت. حاول مرة أخرى عند عودة الاتصال.';

  @override
  String get extDiscoverUnread =>
      'تعذّرت قراءة قائمة Stremio. حاول مرة أخرى لاحقاً.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'جارٍ فحص $done من $total ملحق…',
      many: 'جارٍ فحص $done من $total ملحقاً…',
      few: 'جارٍ فحص $done من $total ملحقات…',
      two: 'جارٍ فحص $done من ملحقين…',
      one: 'جارٍ فحص ملحق واحد…',
      zero: 'جارٍ فحص $done من $total ملحق…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'غير متصل · يلزم وجود اتصال';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تعذّر فحص $count ملحق',
      many: 'تعذّر فحص $count ملحقاً',
      few: 'تعذّر فحص $count ملحقات',
      two: 'تعذّر فحص ملحقين',
      one: 'تعذّر فحص ملحق واحد',
      zero: 'تعذّر فحص $count ملحق',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'تُحدَّث الملحقات تلقائياً';

  @override
  String get extUpdateWebView => 'تحديث WebView';

  @override
  String get libraryAllDownloads => 'جميع التنزيلات';

  @override
  String extHomeShows(String name) {
    return 'تعرض «الرئيسية» الآن $name';
  }

  @override
  String get extAddonOnExplore => 'كتالوجاته في «استكشاف»';

  @override
  String get extensionPageAsks => 'صفحة ويب';

  @override
  String get extListInstalled => 'كل ما هو مثبت';

  @override
  String get extReposInUse => 'قيد الاستخدام';

  @override
  String get extReposMore => 'مستودعات أخرى';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'البحث في $countString مستودع',
      many: 'البحث في $countString مستودعاً',
      few: 'البحث في $countString مستودعات',
      two: 'البحث في مستودعين',
      one: 'البحث في مستودع واحد',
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

    return 'تم تثبيت $countString من $totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'تم تفعيل $countString من $totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service لا يقبل مفتاحك. أدخله من جديد من $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service لا يقبل اسمك أو كلمة مرورك. أدخلهما من جديد من $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'قوائم تتابعها';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'الجودة الآن $quality. الاتصال بطيء جداً لجودة $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'المصدر الآن $source. كان المصدر $before بطيئاً جداً.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'هذا المصدر بطيء جداً. البدائل: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'تشغيل على $name';
  }

  @override
  String playOnSent(String name) {
    return 'تم الإرسال إلى $name';
  }

  @override
  String playOnNotReached(String name) {
    return 'الجهاز $name لا يستجيب. افتح SkyStream عليه، ويجب أن يكون الجهازان على شبكة Wi-Fi نفسها.';
  }

  @override
  String playOnRefused(String name) {
    return 'تعذّر فتح هذا العنوان على $name.';
  }

  @override
  String get phoneRemote => 'التحكم عبر الهاتف';

  @override
  String get phoneRemoteLineHere => 'استخدم هاتفاً للتحكم في SkyStream هنا';

  @override
  String get phoneRemoteLinePhone =>
      'تحكّم في SkyStream على التلفزيون أو الكمبيوتر';

  @override
  String get remoteAllow => 'السماح للهواتف بالتحكم في SkyStream';

  @override
  String get remoteAllowLine => 'عبر شبكتك المنزلية، من دون إنترنت';

  @override
  String get remoteStepNetwork => 'صِل الهاتف بالشبكة المنزلية نفسها.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'افتح SkyStream على الهاتف، ثم انتقل إلى $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'اختر $name هناك واكتب هذا الرمز:';
  }

  @override
  String get remoteScan => 'أو امسح رمز QR هذا بكاميرا الهاتف.';

  @override
  String get remoteQrCode => 'رمز QR لربط هاتف';

  @override
  String remoteAddressHere(String address) {
    return 'الهاتف لا يعثر على هذا الجهاز؟ اكتب عنوانه في الهاتف: $address';
  }

  @override
  String get remoteCodeSpent => 'أُدخلت رموز خاطئة كثيرة جداً.';

  @override
  String get remotePhones => 'الهواتف';

  @override
  String get remotePhoneUnnamed => 'هاتف';

  @override
  String get remoteForgetPhone =>
      'لن يتمكن الهاتف من التحكم في SkyStream هنا حتى تربطه من جديد.';

  @override
  String get remoteForgetDevice =>
      'لن يتمكن هذا الهاتف من التحكم في الجهاز حتى تربطهما من جديد.';

  @override
  String get remoteNotSeen =>
      'لا تستطيع الهواتف العثور على هذا الجهاز تلقائياً. اكتب عنوانه في الهاتف.';

  @override
  String get remoteNotAllowed =>
      'لا يُسمح لـ SkyStream بالبحث عن أجهزة على شبكتك. اسمح له بذلك من إعدادات هذا الجهاز، ضمن «الشبكة المحلية».';

  @override
  String get remoteNotOpened => 'تعذّر تفعيل التحكم عبر الهاتف.';

  @override
  String get remoteNoNetwork => 'هذا الجهاز ليس على شبكة منزلية.';

  @override
  String get remoteWindows =>
      'لا يتمكن أي هاتف من الاتصال؟ اضبط هذه الشبكة على «شبكة خاصة» في Windows. وإن لم يكفِ ذلك، فيجب أن يسمح مسؤول الجهاز لـ SkyStream بالمرور عبر جدار الحماية.';

  @override
  String get remoteYourDevices => 'أجهزتك';

  @override
  String get remoteNearby => 'على هذه الشبكة';

  @override
  String get remoteLooking => 'جارٍ البحث عن أجهزة تلفزيون وكمبيوتر…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'افتح SkyStream على التلفزيون أو الكمبيوتر، ثم انتقل إلى $settings › $page وفعّل التحكم. يجب أن يكون الجهازان على شبكة Wi-Fi نفسها. ولا يعمل ذلك على الشبكات التي تعزل الأجهزة بعضها عن بعض، كما في الفنادق.';
  }

  @override
  String get remoteTypeAddress => 'كتابة عنوان الجهاز';

  @override
  String get remoteTypeAddressLine =>
      'يظهر على التلفزيون أو الكمبيوتر، تحت الرمز';

  @override
  String get remoteAddress => 'عنوان الجهاز';

  @override
  String get remoteAddressWrong => 'هذا ليس عنوان جهاز على شبكة منزلية';

  @override
  String get remoteNobodyThere => 'لا يستجيب SkyStream على هذا العنوان';

  @override
  String remoteCodeHelp(String name) {
    return 'اكتب الأرقام الستة الظاهرة على $name.';
  }

  @override
  String get remoteConnect => 'ربط';

  @override
  String remoteInvite(String name) {
    return 'ربط هذا الهاتف بالجهاز $name؟';
  }

  @override
  String get remoteInviteBody => 'سيتمكن بعدها من التحكم في SkyStream هناك.';

  @override
  String remoteInviteKnown(String name) {
    return 'الجهاز $name مرتبط بالفعل. لا تربطه من جديد إلا إذا مسحت للتو الرمز الظاهر على شاشته.';
  }

  @override
  String get remoteWrongCode =>
      'هذا الرمز خاطئ. انظر إلى الشاشة واكتبه من جديد.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return 'الجهاز $name لا يعرض رمزاً الآن. افتح عليه $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return 'الجهاز $name مشغول بهاتف آخر. حاول مرة أخرى بعد لحظات.';
  }

  @override
  String remoteForgotten(String name) {
    return 'الجهاز $name لم يعد يعرف هذا الهاتف. اربطه من جديد.';
  }

  @override
  String remoteVersions(String name) {
    return 'حدّث SkyStream على هذا الهاتف وعلى $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'جارٍ الاتصال بالجهاز $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'قيد التشغيل على $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'جارٍ البحث عن $title…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'لم يُعثر في أي من إضافاتك على $title.';
  }

  @override
  String get remoteButtons => 'الأزرار';

  @override
  String get remoteKeyboard => 'لوحة المفاتيح';

  @override
  String remoteTypeOn(String name) {
    return 'الكتابة على $name';
  }

  @override
  String get remoteTypeHidden => 'النص الموجود هناك مسبقاً لا يظهر هنا.';

  @override
  String get remoteUp => 'أعلى';

  @override
  String get remoteDown => 'أسفل';

  @override
  String get profiles => 'الملفات الشخصية';

  @override
  String get profilesLine => 'لكل شخص سجله وإشاراته المرجعية';

  @override
  String get profilesNote =>
      'لكل ملف شخصي سجله وإشاراته المرجعية وحسابات تتبع المشاهدة الخاصة به.';

  @override
  String get profilesSwitch => 'للتبديل، اضغط على الصورة أعلى صفحة «الرئيسية».';

  @override
  String get profileSwitch => 'تبديل الملف الشخصي';

  @override
  String get profileWho => 'من يشاهد الآن؟';

  @override
  String get profileAdd => 'إضافة ملف شخصي';

  @override
  String get profilesEdit => 'تعديل الملفات الشخصية';

  @override
  String get profileEdit => 'تعديل الملف الشخصي';

  @override
  String get profileFirst => 'الملف الشخصي 1';

  @override
  String profileLocked(String name) {
    return 'الملف الشخصي $name، يتطلب رمز PIN';
  }

  @override
  String get profileName => 'الاسم';

  @override
  String get profileNameNeeded => 'اكتب اسماً';

  @override
  String profileNameLong(int count) {
    return 'الحد الأقصى للأحرف: $count';
  }

  @override
  String profilesFull(int count) {
    return 'الحد الأقصى للملفات الشخصية على هذا الجهاز: $count';
  }

  @override
  String get profilePin => 'رمز PIN';

  @override
  String get profilePinAsked => 'يُطلب عند فتح هذا الملف الشخصي';

  @override
  String get profilePinChange => 'تغيير رمز PIN';

  @override
  String profilePinOf(String name) {
    return 'رمز PIN للملف الشخصي $name';
  }

  @override
  String get profilePinChoose => 'اختر رمز PIN';

  @override
  String get profilePinAgain => 'اكتبه مرة أخرى';

  @override
  String get profilePinDiffers => 'رمزا PIN غير متطابقين. اختر من جديد.';

  @override
  String get profilePinNote => 'أربعة أرقام';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'رمز PIN خاطئ. بقيت $count محاولة',
      many: 'رمز PIN خاطئ. بقيت $count محاولة',
      few: 'رمز PIN خاطئ. بقيت $count محاولات',
      two: 'رمز PIN خاطئ. بقيت محاولتان',
      one: 'رمز PIN خاطئ. بقيت محاولة واحدة',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'أُدخل رمز PIN خاطئ مرات كثيرة. حاول مرة أخرى بعد $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return 'الأرقام المُدخلة: $count من $all';
  }

  @override
  String get profilePinDelete => 'حذف آخر رقم';

  @override
  String get profilePinForgot => 'هل نسيت رمز PIN؟';

  @override
  String profileForgetTitle(String name) {
    return 'إزالة الملف الشخصي $name من هذا الجهاز؟';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'مسح بيانات الملف الشخصي $name على هذا الجهاز؟';
  }

  @override
  String get profileForgetBody =>
      'لا يمكن عرض رمز PIN منسي أو تخطيه. سيؤدي هذا إلى حذف سجل الملف الشخصي وإشاراته المرجعية وعلامات المشاهدة فيه وبيانات تسجيل دخوله إلى خدمات تتبع المشاهدة على هذا الجهاز.';

  @override
  String get profileForget => 'إزالة';

  @override
  String get profileEmpty => 'مسح البيانات';

  @override
  String get profileDelete => 'حذف الملف الشخصي';

  @override
  String profileDeleteTitle(String name) {
    return 'حذف الملف الشخصي $name؟';
  }

  @override
  String get profilesResetOthers =>
      'ستُحذف الملفات الشخصية الأخرى على هذا الجهاز، مع كل ما فيها.';

  @override
  String get profileDeleteBody =>
      'سيؤدي هذا إلى حذف سجل الملف الشخصي وإشاراته المرجعية وعلامات المشاهدة فيه وبيانات تسجيل دخوله إلى خدمات تتبع المشاهدة، وعلى أجهزتك الأخرى أيضاً إن كانت متزامنة.';

  @override
  String get profileKeptApart => 'بيانات منفصلة';

  @override
  String get profileOwnHistory => 'السجل والإشارات المرجعية وعلامات المشاهدة';

  @override
  String get profileOwnHistoryNote => 'خاصة بكل ملف شخصي';

  @override
  String get profileOwnTrackers => 'حسابات تتبع المشاهدة';

  @override
  String get profileShared =>
      'الإضافات والتنزيلات وإعدادات التطبيق مشتركة بين كل من يستخدم هذا الجهاز.';

  @override
  String get profilePinIsALock =>
      'يمنع رمز PIN الآخرين من فتح الملف الشخصي. لكنه لا يشفّر أي شيء.';

  @override
  String get profileFaceSmile => 'وجه مبتسم';

  @override
  String get profileFaceLaugh => 'وجه ضاحك';

  @override
  String get profileFaceShades => 'وجه بنظارة شمسية';

  @override
  String get profileFaceSurprise => 'وجه متفاجئ';

  @override
  String get profileFaceSquint => 'وجه مبتسم بعينين مغمضتين بشدة';

  @override
  String get profileFaceWink => 'وجه غامز';

  @override
  String get profileFaceSleep => 'وجه نائم';

  @override
  String get profileFaceTongue => 'وجه يُخرج لسانه';

  @override
  String get backupAndSync => 'النسخ الاحتياطي والمزامنة';

  @override
  String get backupAndSyncLine => 'احفظ بياناتك في ملف، أو استعدها منه';

  @override
  String get backupAndSyncLineBoth => 'بياناتك على كل أجهزتك، أو في ملف';

  @override
  String get backup => 'النسخ الاحتياطي';

  @override
  String get backupSave => 'حفظ نسخة احتياطية';

  @override
  String get backupSaveLine =>
      'السجل والإشارات المرجعية والإضافات والإعدادات في ملف واحد';

  @override
  String get backupRestoreFrom => 'استعادة من ملف';

  @override
  String get backupRestoreFromLine => 'يُعرض عليك محتواه أولاً';

  @override
  String get backupUndo => 'التراجع عن آخر استعادة';

  @override
  String get backupUndoLine => 'متاح حتى إغلاق SkyStream';

  @override
  String get backupProtect => 'الحماية بكلمة مرور';

  @override
  String get backupOpenNote =>
      'كل من لديه الملف يمكنه قراءته. لذلك لا تُحفظ فيه بيانات تسجيل دخولك، ولا مفاتيح API، ولا روابط الملحقات، ولا ما حفظته الإضافات.';

  @override
  String get backupSealedNote =>
      'يُحفظ كل شيء في الملف، ومنه بيانات تسجيل دخولك. لا يمكن لأحد فتحه من دون كلمة المرور، ولا سبيل إلى إعادة تعيينها.';

  @override
  String get backupPasswordAgain => 'كلمة المرور مرة أخرى';

  @override
  String backupPasswordShort(int count) {
    return 'الحد الأدنى للأحرف: $count';
  }

  @override
  String get backupPasswordDiffers => 'كلمتا المرور غير متطابقتين';

  @override
  String get backupNobody => 'حدّد ملفاً شخصياً';

  @override
  String get backupSaveShort =>
      'تعذّرت قراءة بيانات تسجيل دخول أو مفتاح، فلم تُحفظ في الملف.';

  @override
  String get backupSaved => 'تم حفظ النسخة الاحتياطية';

  @override
  String get backupSaveFailed => 'تعذّر حفظ النسخة الاحتياطية';

  @override
  String backupNoneFound(String folder) {
    return 'لا توجد في $folder نسخة احتياطية يمكن لـ SkyStream رؤيتها';
  }

  @override
  String get backupOtherFile => 'اختر ملفاً آخر';

  @override
  String get backupNoWindow => 'لا توجد على هذا الجهاز نافذة لاختيار الملفات.';

  @override
  String get backupNotOne => 'هذا الملف ليس نسخة احتياطية من SkyStream.';

  @override
  String get backupNewer =>
      'هذه النسخة الاحتياطية من إصدار أحدث من SkyStream. حدّث التطبيق أولاً.';

  @override
  String get backupDamaged => 'هذه النسخة الاحتياطية تالفة أو غير مكتملة.';

  @override
  String get backupTooLarge => 'الحجم أكبر من المسموح لنسخة احتياطية.';

  @override
  String get backupOpenHelp =>
      'هذه النسخة الاحتياطية محمية. اكتب كلمة المرور التي حُفظت بها.';

  @override
  String get backupOpen => 'فتح النسخة الاحتياطية';

  @override
  String get backupWrongPassword => 'هذه ليست كلمة مرور النسخة الاحتياطية';

  @override
  String get backupRestore => 'استعادة';

  @override
  String backupFrom(String system, String date) {
    return 'نسخة SkyStream الاحتياطية من $system، $date';
  }

  @override
  String backupFromDate(String date) {
    return 'نسخة SkyStream الاحتياطية، $date';
  }

  @override
  String get backupTrust =>
      'لا تُجرِ الاستعادة إلا من نسخة احتياطية أنشأتها بنفسك أو تثق بها.';

  @override
  String get backupHistory => 'السجل وعلامات المشاهدة';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count عنوان',
      many: '$count عنواناً',
      few: '$count عناوين',
      two: 'عنوانان',
      one: 'عنوان واحد',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count حلقة',
      many: '$count حلقة',
      few: '$count حلقات',
      two: 'حلقتان',
      one: 'حلقة واحدة',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مستودع',
      many: '$count مستودعاً',
      few: '$count مستودعات',
      two: 'مستودعان',
      one: 'مستودع واحد',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'المشغل والترجمة والشبكة وغيرها';

  @override
  String get backupAccountsHold =>
      'بيانات تسجيل الدخول وكلمات المرور ومفاتيح API';

  @override
  String get backupAccountsNone => 'فقط في نسخة احتياطية محمية بكلمة مرور';

  @override
  String get backupNone => 'غير موجود في هذه النسخة الاحتياطية';

  @override
  String get backupHere => 'البيانات الموجودة على هذا الجهاز الآن';

  @override
  String get backupKeep => 'الإبقاء والإضافة';

  @override
  String get backupKeepNote =>
      'يبقى كل ما هو هنا. وإن وُجد شيء هنا وفي النسخة الاحتياطية معاً، يُعتمد الأحدث.';

  @override
  String get backupReplace => 'استبدال';

  @override
  String get backupNotWhole =>
      'جزء من هذا الملف مفقود أو تتعذّر قراءته. لذا لا يمكن إلا إضافته إلى ما هو هنا، ولن يُستبدل شيء.';

  @override
  String get backupReplaceNote =>
      'كل ما تحدده يصبح كما هو في النسخة الاحتياطية. وما لا يوجد في النسخة الاحتياطية يُحذف من هذا الجهاز.';

  @override
  String get backupReplaceTitle => 'استبدال ما هو موجود هنا؟';

  @override
  String get backupCanUndo => 'يمكنك التراجع عن ذلك حتى إغلاق SkyStream.';

  @override
  String get backupRestored => 'تمت استعادة النسخة الاحتياطية';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تمت إضافة $count عنصر',
      many: 'تمت إضافة $count عنصراً',
      few: 'تمت إضافة $count عناصر',
      two: 'تمت إضافة عنصرين',
      one: 'تمت إضافة عنصر واحد',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم تغيير $count عنصر',
      many: 'تم تغيير $count عنصراً',
      few: 'تم تغيير $count عناصر',
      two: 'تم تغيير عنصرين',
      one: 'تم تغيير عنصر واحد',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم حذف $count عنصر',
      many: 'تم حذف $count عنصراً',
      few: 'تم حذف $count عناصر',
      two: 'تم حذف عنصرين',
      one: 'تم حذف عنصر واحد',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'كل شيء كان موجوداً هنا بالفعل.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تعذّرت قراءة $count عنصر.',
      many: 'تعذّرت قراءة $count عنصراً.',
      few: 'تعذّرت قراءة $count عناصر.',
      two: 'تعذّرت قراءة عنصرين.',
      one: 'تعذّرت قراءة عنصر واحد.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'أضف هذه المستودعات والملحقات من جديد بنفسك، فروابطها ليست في الملف: $names';
  }

  @override
  String get backupStartsAnew =>
      'سيُعاد الآن تشغيل SkyStream حتى يسري مفعول بيانات تسجيل الدخول.';

  @override
  String get backupRestoreFailed =>
      'لم تكتمل الاستعادة. حاول مرة أخرى، أو تراجع عنها من «النسخ الاحتياطي والمزامنة».';

  @override
  String get backupUndoTitle => 'التراجع عن آخر استعادة؟';

  @override
  String get backupUndoBody =>
      'كل ما جلبته النسخة الاحتياطية أو غيّرته يعود كما كان من قبل. ويبقى ما غيّرته أنت بعد ذلك. وتبقى أيضاً الإضافات التي ثُبّتت.';

  @override
  String get backupUndoKeepsAccounts =>
      'تبقى بيانات تسجيل دخولك كما هي الآن، لأن قراءتها كلها لم تكن ممكنة قبل الاستعادة.';

  @override
  String get backupUndone => 'تم التراجع عن الاستعادة';

  @override
  String get collections => 'المجموعات';

  @override
  String get collectionsAllBookmarks => 'كل الإشارات المرجعية';

  @override
  String get collectionNew => 'مجموعة جديدة';

  @override
  String get collectionAdd => 'الإضافة إلى مجموعة';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count عنوان',
      many: '$count عنواناً',
      few: '$count عناوين',
      two: 'عنوانان',
      one: 'عنوان واحد',
      zero: 'لا عناوين بعد',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'الاسم';

  @override
  String collectionNameFault(int count) {
    return 'اكتب اسماً. الحد الأقصى للأحرف: $count.';
  }

  @override
  String get collectionRename => 'إعادة التسمية';

  @override
  String get collectionChangeOrder => 'تغيير الترتيب';

  @override
  String get collectionOrderByRemote =>
      'اضغط OK لتحديد عنوان، ثم حرّكه بالأسهم، ثم اضغط OK مرة أخرى.';

  @override
  String get fieldPressOk => 'اضغط OK للكتابة';

  @override
  String get collectionOrderByHand => 'اسحب العناوين لترتيبها كما تريد.';

  @override
  String collectionPlace(int number, int count) {
    return '$number من $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'حذف «$name»؟';
  }

  @override
  String get collectionDeleteKeeps => 'ستبقى عناوينها في إشاراتك المرجعية.';

  @override
  String get collectionTakeOut => 'الإزالة من هذه المجموعة';

  @override
  String collectionAdded(String name) {
    return 'تمت الإضافة إلى «$name»';
  }

  @override
  String collectionTakenOut(String name) {
    return 'تمت الإزالة من «$name»';
  }

  @override
  String get collectionEmpty =>
      'لإضافة عنوان، اختر «الإضافة إلى مجموعة» من قائمته.';

  @override
  String get sync => 'المزامنة';

  @override
  String get syncLine =>
      'السجل والإشارات المرجعية وعلامات المشاهدة والإضافات والإعدادات. تُشفَّر كلها قبل أن تغادر هذا الجهاز.';

  @override
  String get syncLater =>
      'الخادم غير متاح حالياً. سيعيد التطبيق المحاولة تلقائياً.';

  @override
  String get syncWaiting =>
      'تم الربط. افتح SkyStream على جهازك الآخر أيضاً، حتى تصل بياناته إلى هنا.';

  @override
  String get syncGone =>
      'لم تعد المزامنة مفعّلة: إما أُنهيت من جهاز آخر، أو لم يُستخدم هذا الجهاز منذ مدة طويلة. كل ما هو موجود هنا يبقى. للمتابعة، فعّل المزامنة من جديد أو أدخل رمزاً.';

  @override
  String get syncTooOld =>
      'على جهاز آخر إصدار أحدث من SkyStream. حدّث التطبيق على هذا الجهاز لمتابعة المزامنة.';

  @override
  String get syncStuck =>
      'لا يمكن متابعة المزامنة: مخزن كلمات المرور في هذا الجهاز مقفل، أو مساحة التخزين فيه ممتلئة. سيعيد التطبيق المحاولة تلقائياً.';

  @override
  String get syncHeld =>
      'المزامنة متوقفة مؤقتاً، لأن SkyStream لم يبدأ كما يجب في المرة السابقة. أغلق التطبيق وافتحه من جديد، ثم حاول مرة أخرى.';

  @override
  String get syncNotKept =>
      'تعذّر على هذا الجهاز حفظ مفتاح المزامنة. ربما كان مخزن كلمات المرور فيه مقفلاً: افتح قفله أو أعد تشغيل الجهاز، ثم حاول مرة أخرى.';

  @override
  String get syncKeyUnprotected =>
      'التخزين المحمي في هذا الجهاز لا يقبل مفتاح المزامنة من SkyStream، لذا يُحفظ في ملف إعدادات التطبيق. ومن يقرأ هذا الملف، وهو ما تستطيعه برامج أخرى على جهاز Mac، يمكنه رؤية ما تتشاركه أجهزتك وتغييره.';

  @override
  String get syncYourDevices => 'أجهزتك';

  @override
  String syncSynced(String when) {
    return 'آخر مزامنة: $when';
  }

  @override
  String get syncThisDevice => 'هذا الجهاز';

  @override
  String get syncPhone => 'هاتف';

  @override
  String get syncTablet => 'جهاز لوحي';

  @override
  String get syncTv => 'تلفزيون';

  @override
  String get syncComputer => 'كمبيوتر';

  @override
  String get syncAdd => 'إضافة جهاز';

  @override
  String get syncAddLine => 'إظهار رمز لمسحه أو كتابته';

  @override
  String get syncPicture => 'رمز QR، وبجانبه الرمز نفسه مكتوباً';

  @override
  String get syncScan => 'امسح رمز QR هذا بالجهاز الآخر';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'أو انتقل هناك إلى $settings › $page › $enter واكتب هذا الرمز:';
  }

  @override
  String get syncOnce => 'يعمل مرة واحدة فقط، خلال 10 دقائق من الآن';

  @override
  String get syncRanOut => 'انتهت صلاحية هذا الرمز.';

  @override
  String syncCame(String name) {
    return 'تم ربط الجهاز $name';
  }

  @override
  String get syncEnter => 'إدخال رمز';

  @override
  String get syncEnterLine => 'من جهاز عليه بياناتك';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'على الجهاز الذي عليه بياناتك، انتقل إلى $settings › $page › $add. ثم اكتب هنا الرمز الظاهر على شاشته.';
  }

  @override
  String get syncConnecting => 'جارٍ الربط… قد يستغرق ذلك بضع ثوانٍ.';

  @override
  String get syncCodeShort => 'يتكوّن الرمز من 12 خانة، أحرف وأرقام';

  @override
  String get syncCodeWrong =>
      'هذا الرمز لا يعمل، أو لم يعد صالحاً. كل رمز يعمل مرة واحدة فقط ولمدة 10 دقائق: أظهر رمزاً جديداً على الجهاز الآخر.';

  @override
  String get syncTooMany =>
      'محاولات كثيرة جداً من شبكتك. انتظر ساعة، ثم حاول مرة أخرى.';

  @override
  String get syncTooManyToday =>
      'محاولات كثيرة جداً من شبكتك اليوم. حاول مرة أخرى غداً.';

  @override
  String get syncFull =>
      'لا مكان حالياً لأجهزة جديدة على الخادم. حاول مرة أخرى في يوم آخر.';

  @override
  String get syncUnreachable =>
      'تعذّر الوصول إلى الخادم. تحقق من اتصالك، أو حاول مرة أخرى لاحقاً. لم يتغير أي شيء.';

  @override
  String get syncAskTitle => 'مشاركة بياناتك مع الأجهزة المرتبطة بهذا الرمز؟';

  @override
  String get syncAskShared =>
      'من الآن فصاعداً، يتشارك هذا الجهاز والأجهزة المرتبطة بالرمز السجل والإشارات المرجعية وعلامات المشاهدة والملفات الشخصية والإضافات والإعدادات.';

  @override
  String get syncAskHistories =>
      'يندمج السجل الموجود هنا مع السجل الموجود هناك، ولا يمكن الفصل بينهما بعد ذلك.';

  @override
  String syncAskProfile(String name) {
    return 'يندمج الملف الشخصي $name مع أول ملف شخصي هناك ليصبحا ملفاً واحداً. ويندمج سجلاهما أيضاً، ولا يمكن الفصل بينهما بعد ذلك.';
  }

  @override
  String get syncAskStays =>
      'تبقى بيانات تسجيل الدخول والمفاتيح وكلمات المرور والتنزيلات على هذا الجهاز فقط.';

  @override
  String get syncAskOwn =>
      'لا تتابع إلا إذا كان هذا الرمز ظاهراً على جهاز تملكه وهو أمامك الآن. أما إن أرسله إليك شخص ما، فسيرى هذا الشخص ما تشاهده ويمكنه تغييره، وستصل إضافاته إلى هذا الجهاز.';

  @override
  String get syncConnect => 'ربط';

  @override
  String get syncJoined => 'تم الربط. بيانات أجهزتك الأخرى تصل في الخلفية.';

  @override
  String get syncAlready => 'هذا الجهاز متزامن بالفعل';

  @override
  String syncAlreadyLine(String sync) {
    return 'لربطه بأجهزة أخرى، أوقف «$sync» هنا أولاً.';
  }

  @override
  String get syncOffTitle => 'إيقاف المزامنة؟';

  @override
  String get syncOffLine =>
      'يبقى كل ما على هذا الجهاز هنا، وتتابع الأجهزة الأخرى المزامنة من دونه. ويمكنك بدلاً من ذلك إنهاء المزامنة على كل الأجهزة: عندها يُحذف ما يحتفظ به الخادم.';

  @override
  String get syncOffHere => 'هنا فقط';

  @override
  String get syncOffAll => 'على كل الأجهزة';

  @override
  String get syncAddons => 'تلزم إضافتها يدوياً';

  @override
  String syncAddonsBody(String page, String names) {
    return 'قد تحتوي روابطها على مفتاح شخصي، لذلك لا تُزامَن. أضفها من «$page»: $names';
  }

  @override
  String get backupOthersToo =>
      'كل ما يتغير هنا يتغير أيضاً على أجهزتك الأخرى المتزامنة مع هذا الجهاز.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'لنقل بياناتك إلى جهاز آخر، من الأسهل تفعيل «$sync»: لا حاجة عندها إلى ملف.';
  }

  @override
  String get settingsResetEndsSync =>
      'ستتوقف المزامنة على هذا الجهاز. وتحتفظ أجهزتك الأخرى بكل ما لديها.';

  @override
  String get backupUndoConfirm => 'التراجع عن الاستعادة';

  @override
  String get discordStatus => 'الحالة على Discord';

  @override
  String get discordStatusLine => 'تعرض لأصدقائك على Discord مشاهداتك الحالية';

  @override
  String get forYou => 'مختارات لك';

  @override
  String get forYouLine =>
      'صف في «الرئيسية» يُختار حسب مشاهداتك وإشاراتك المرجعية';

  @override
  String get notInterested => 'لا يهمني';

  @override
  String accountPageHelpOpen(String service) {
    return 'افتح صفحة $service واسمح لـ SkyStream بالوصول.';
  }

  @override
  String get accountPageHelpTv =>
      'امسح رمز QR بهاتفك، أو افتح الرابط على أي جهاز. ثم اسمح لـ SkyStream بالوصول.';

  @override
  String accountPageNoBrowser(String address) {
    return 'لم يُفتح أي متصفح. افتح $address على أي جهاز.';
  }

  @override
  String get accountTmdbKeeps => 'تبقى قائمة مشاهدتك وتقييماتك لدى TMDB.';

  @override
  String get tmdbWatchlist => 'قائمة مشاهدة TMDB';

  @override
  String get tmdbWatchlistAdd => 'الإضافة إلى قائمة مشاهدة TMDB';

  @override
  String get tmdbWatchlistRemove => 'الإزالة من قائمة مشاهدة TMDB';

  @override
  String get tmdbWatchlistEmpty =>
      'لإضافة عنوان، اختر «الإضافة إلى قائمة مشاهدة TMDB» من قائمته.';

  @override
  String get tmdbRate => 'التقييم على TMDB';

  @override
  String get tmdbRatingRemove => 'إزالة التقييم';

  @override
  String get tmdbRatingRemoved => 'تمت إزالة التقييم';

  @override
  String tmdbStars(int count) {
    return '$count من 10 نجوم';
  }

  @override
  String get debridServiceNames => 'Real-Debrid، AllDebrid، TorBox';

  @override
  String get importNewsDone => 'كل شيء هنا الآن';

  @override
  String get importNewsNotThisTime => 'لم تنجح المحاولة هذه المرة أيضًا';

  @override
  String get importNewsStartsAnew =>
      'سيُعاد الآن تشغيل SkyStream ليظهر ما تم نقله.';

  @override
  String get titleOfflineSaved => 'غير متصل · تظهر تنزيلاتك';

  @override
  String get server => 'الخادم';

  @override
  String get serverLineOurs =>
      'تمر المزامنة والمشاهدات الجماعية عبر خادم SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'تمر المزامنة والمشاهدات الجماعية عبر $server';
  }

  @override
  String get serverLineNone => 'للمزامنة والمشاهدات الجماعية: خادم خاص بك';

  @override
  String get serverHelp =>
      'يشفّر SkyStream كل شيء قبل أن يغادر هذا الجهاز. إذا كنت لا تريد استخدام خادم SkyStream، يمكنك تشغيل خادم خاص بك على الإنترنت مجاناً.';

  @override
  String get serverGuide => 'كيفية إعداد خادم';

  @override
  String get serverUse => 'استخدام هذا الخادم';

  @override
  String get serverUseOurs => 'استخدام خادم SkyStream';

  @override
  String get serverWantsHttps =>
      'خارج شبكتك المنزلية يجب أن يبدأ العنوان بـ https.';

  @override
  String get serverNotReached =>
      'الخادم لا يستجيب. تحقق من العنوان ومن اتصالك.';

  @override
  String get serverOther =>
      'يوجد شيء في هذا العنوان، لكنه ليس خادماً لـ SkyStream.';

  @override
  String get serverUnready =>
      'لم يكتمل إعداد هذا الخادم، أو أنه قديم جداً. شغّل إعداده على الكمبيوتر مرة أخرى.';

  @override
  String get serverMoveTitle => 'هل تريد مغادرة المزامنة الحالية لهذا الجهاز؟';

  @override
  String get serverMoveBody =>
      'يبدأ هذا الجهاز مزامنة جديدة عبر الخادم الآخر. ويبقى كل ما على هذا الجهاز. وتتابع أجهزتك الأخرى معاً من دونه. أضفها بعد ذلك إلى المزامنة الجديدة.';

  @override
  String syncAskServer(String server) {
    return 'تمر مزامنة الأجهزة الأخرى عبر الخادم $server، وليس عبر خادم SkyStream. سيستخدم هذا الجهاز عندها ذلك الخادم أيضاً، وكذلك للمشاهدات الجماعية.';
  }

  @override
  String get syncAskServerOurs =>
      'تمر مزامنة الأجهزة الأخرى عبر خادم SkyStream. سيعود هذا الجهاز عندها إلى استخدامه، وكذلك للمشاهدات الجماعية.';

  @override
  String syncOtherServer(String server) {
    return 'إذا كان جهازك الآخر يستخدم خادماً آخر، فاختر الخادم نفسه هنا أولاً ضمن «$server».';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'إذا كنت ستكتب الرمز، فأدخل هذا الخادم هناك أولاً ضمن «$row»: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'هل تريد الاتصال بـ $server؟';
  }

  @override
  String get partyAskBody =>
      'هذه المشاهدة الجماعية ليست على خادم SkyStream، بل على خادم يديره شخص بنفسه. يرى من يديره عنوانك على الإنترنت ووقت وجودك، لكنه لا يرى عناوين ما تشاهده أو الأسماء أو الرسائل. تابع فقط إذا كنت تعرف من دعاك.';

  @override
  String partyOn(String server) {
    return 'هذه المشاهدة الجماعية على الخادم $server.';
  }

  @override
  String get partyInviteLine =>
      'أرسل الدعوة إلى الآخرين، أو دعهم يمسحون الصورة بالكاميرا. الرمز وحده لا يكفي.';

  @override
  String get partyInviteCopy => 'نسخ الدعوة';

  @override
  String partyInvitationLink(String title, String link) {
    return 'لنشاهد $title معاً على SkyStream. افتح هذا الرابط، أو افتح الإعدادات في SkyStream، واختر «الانضمام برمز»، والصقه هناك: $link';
  }

  @override
  String get partyPasteInvitation =>
      'إذا كانت على خادم خاص بها، فالصق الدعوة كاملة هنا.';

  @override
  String get partyTryOurs => 'البحث على خادم SkyStream';

  @override
  String get titleDownloadOnMobileData => 'أنت تستخدم بيانات الهاتف المحمول.';
}

/// The translations for Arabic (`ar_apc`).
class AppLocalizationsArApc extends AppLocalizationsAr {
  AppLocalizationsArApc() : super('ar_apc');

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'العربية (الشامية)';

  @override
  String get home => 'الرئيسية';

  @override
  String get search => 'بحث';

  @override
  String get explore => 'استكشاف';

  @override
  String get exploreAnime => 'استكشاف الأنمي';

  @override
  String get library => 'المكتبة';

  @override
  String get settings => 'الإعدادات';

  @override
  String get extensions => 'الإضافات';

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get factoryReset => 'تصفير كامل';

  @override
  String get startupError => 'مشكلة بالتشغيل';

  @override
  String get general => 'عام';

  @override
  String get recordWatchHistory => 'حفظ سجل المشاهدة';

  @override
  String get fullScreenMode => 'شاشة كاملة';

  @override
  String get defaultHomeScreen => 'الشاشة الرئيسية الافتراضية';

  @override
  String get player => 'المشغل';

  @override
  String get defaultPlayer => 'المشغل الافتراضي';

  @override
  String get leftGesture => 'حركة اليسار';

  @override
  String get rightGesture => 'حركة اليمين';

  @override
  String get doubleTapToSeek => 'نقر مزدوج للتقديم/التأخير';

  @override
  String get swipeToSeek => 'سحب للتقديم/التأخير';

  @override
  String get seekDuration => 'مدة القفز';

  @override
  String get defaultResizeMode => 'وضع القياس الافتراضي';

  @override
  String get hardwareDecoding => 'فك التشفير العتادي';

  @override
  String get network => 'الشبكة';

  @override
  String get dnsOverHttps => 'DNS عبر HTTPS';

  @override
  String get dohProvider => 'مزود DoH';

  @override
  String get githubProxy => 'وكيل GitHub';

  @override
  String get githubProxySubtitle =>
      'مرّر تنزيلات الإضافات عبر jsDelivr لتخطي حظر مزوّد الإنترنت.';

  @override
  String get manageExtensions => 'إدارة الإضافات';

  @override
  String get resetDataKeepExtensions => 'تصفير البيانات (خلي الإضافات)';

  @override
  String get developer => 'المطور';

  @override
  String get developerOptions => 'خيارات المطور';

  @override
  String get about => 'عن التطبيق';

  @override
  String get version => 'الإصدار';

  @override
  String get openSourceLicences => 'تراخيص البرامج مفتوحة المصدر';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream برنامج حر برخصة GNU GPL v3';

  @override
  String get appLegalese =>
      'حقوق النشر © 2025–2026 للمساهمين بـ SkyStream.\nSkyStream برنامج حر: فيك تعيد توزيعه وتعدّل عليه حسب شروط رخصة GNU العمومية العامة، الإصدار 3. وبيجي بلا أي ضمان أبداً. والكود المصدري موجود على github.com/akashdh11/skystream.';

  @override
  String get enabled => 'شغال';

  @override
  String get disabled => 'معطل';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'انضم لسيرفرنا';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'انضم لقناتنا';

  @override
  String developedBy(String name) {
    return 'تم التطوير بواسطة $name';
  }

  @override
  String get system => 'النظام';

  @override
  String get dark => 'ليلي';

  @override
  String get light => 'نهاري';

  @override
  String get later => 'بعدين';

  @override
  String get updateNow => 'حدث هلق';

  @override
  String get save => 'حفظ';

  @override
  String get cancel => 'إلغاء';

  @override
  String get close => 'إغلاق';

  @override
  String get delete => 'حذف';

  @override
  String get viewDetails => 'عرض التفاصيل';

  @override
  String get clearAll => 'مسح الكل';

  @override
  String get all => 'الكل';

  @override
  String get none => 'ولا شي';

  @override
  String get confirmDownload => 'تأكيد التحميل';

  @override
  String get downloadNow => 'حمل هلق';

  @override
  String get downloadUnavailable => 'مو متاح';

  @override
  String get selectAnotherSource => 'اختار غيرو';

  @override
  String get watchHistoryCleared => 'تم مسح سجل المشاهدة';

  @override
  String get downloadingUpdate => 'عم يحمل التحديث…';

  @override
  String updateAvailableTag(String tag) {
    return 'في تحديث: $tag';
  }

  @override
  String get selectProviderToStart => 'اختار مزود لتبلش';

  @override
  String get continueWatching => 'كمل مشاهدة';

  @override
  String get noInternetConnection => 'ما في اتصال إنترنت';

  @override
  String get goToDownloads => 'روح للتحميلات';

  @override
  String get selectProvider => 'اختار المزود';

  @override
  String get searchHint => 'دور على أفلام، مسلسلات…';

  @override
  String get recentSearches => 'آخر عمليات البحث';

  @override
  String removeFromSearchHistory(String query) {
    return 'حذف $query من سجل البحث';
  }

  @override
  String get noResultsFound => 'ما لقينا شي.';

  @override
  String get popularMovies => 'أفلام مشهورة';

  @override
  String get popularTVShows => 'مسلسلات مشهورة';

  @override
  String get newMovies => 'أفلام جديدة';

  @override
  String get newTVShows => 'مسلسلات جديدة';

  @override
  String get featuredMovies => 'أفلام مميزة';

  @override
  String get featuredTVShows => 'مسلسلات مميزة';

  @override
  String get downloads => 'التحميلات';

  @override
  String get bookmarks => 'الإشارات';

  @override
  String get noDownloadsYet => 'لسه ما حملت شي';

  @override
  String get deleteAll => 'حذف الكل';

  @override
  String get completed => 'تم';

  @override
  String get statusFinished => 'خلص';

  @override
  String get statusFailed => 'فشل';

  @override
  String get statusCanceled => 'ملغي';

  @override
  String get statusPaused => 'موقف مؤقتاً';

  @override
  String get language => 'اللغة';

  @override
  String get english => 'إنكليزي';

  @override
  String get hindi => 'هندي';

  @override
  String get kannada => 'كانادا';

  @override
  String get unknown => 'غير معروف';

  @override
  String get on => 'شغال';

  @override
  String get off => 'مطفى';

  @override
  String get resetDataSubtitle =>
      'مسح الإعدادات والإشارات والسجل، وخلي الإضافات';

  @override
  String get factoryResetSubtitle => 'مسح كل شي: داتا، إعدادات، وإضافات';

  @override
  String get developerOptionsSubtitle => 'أدوات المطورين';

  @override
  String get loading => 'عم يحمل…';

  @override
  String get sec => 'ثانية';

  @override
  String get min => 'دقيقة';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ترجيع $count ثانية',
      many: 'ترجيع $count ثانية',
      few: 'ترجيع $count ثواني',
      two: 'ترجيع ثانيتين',
      one: 'ترجيع ثانية',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تقديم $count ثانية',
      many: 'تقديم $count ثانية',
      few: 'تقديم $count ثواني',
      two: 'تقديم ثانيتين',
      one: 'تقديم ثانية',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'مشغل مدمج';

  @override
  String get customNotSet => 'مخصص (مو محدد)';

  @override
  String get left => 'يسار';

  @override
  String get right => 'يمين';

  @override
  String size(int size) {
    return 'الحجم: $size';
  }

  @override
  String get background => 'الخلفية';

  @override
  String get customDohUrlLabel => 'رابط DoH مخصص';

  @override
  String get enterCustomDohUrl => 'حط رابط DoH تبعك';

  @override
  String get resetDataDialogTitle => 'تصفير البيانات؟';

  @override
  String get resetDataDialogContent =>
      'هاد حيمسح الإعدادات والإشارات والسجل. الإضافات المثبتة ما حتنحذف.';

  @override
  String get factoryResetDialogTitle => 'تصفير كامل؟';

  @override
  String get factoryResetDialogContent =>
      'هاد حيحذف كل شي: الإشارات والسجل والإعدادات وكل الإضافات. وما فيك ترجع عنها بعدين.';

  @override
  String get synopsis => 'القصة';

  @override
  String get noDescription => 'ما في وصف.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'هاد الفيديو محمل أصلاً. شو بدك تعمل؟';

  @override
  String get playNow => 'شغل هلق';

  @override
  String get upNext => 'اللي جاي';

  @override
  String get no => 'لأ';

  @override
  String get downloadPaused => 'التحميل موقف';

  @override
  String get downloading => 'عم يحمل';

  @override
  String get speed => 'السرعة';

  @override
  String get remaining => 'باقي';

  @override
  String get resume => 'كمل';

  @override
  String get pause => 'توقف';

  @override
  String get subtitles => 'الترجمة';

  @override
  String get options => 'خيارات';

  @override
  String get noSubtitlesFound => 'ما لقينا ترجمات';

  @override
  String get playbackSpeed => 'سرعة التشغيل';

  @override
  String get resetDelay => 'تصفير التأخير';

  @override
  String get resetToDefault => 'الافتراضي';

  @override
  String get fontSize => 'حجم الخط';

  @override
  String get textColor => 'لون الخط';

  @override
  String get backgroundColor => 'لون الخلفية';

  @override
  String get searchSubtitleNameHint => 'اسم الترجمة…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'حذف $repoName؟';
  }

  @override
  String get addRepository => 'إضافة مستودع';

  @override
  String get installed => 'مثبت';

  @override
  String get repositories => 'المستودعات';

  @override
  String get install => 'تثبيت';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'تثبيت $pluginName من هالمستودع؟';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'النسخة اللي عندك إجت من $source. هاد حيثبت محلها الإصدار $version من $repoName، وبعدها بتيجي تحديثاتها من $repoName بس.';
  }

  @override
  String get error => 'خطأ';

  @override
  String get ok => 'تمام';

  @override
  String get movies => 'أفلام';

  @override
  String get series => 'مسلسلات';

  @override
  String get anime => 'أنمي';

  @override
  String get liveStreams => 'قنوات مباشرة';

  @override
  String get debug => 'ديباغ';

  @override
  String get startOver => 'عيد من الأول';

  @override
  String get goBack => 'رجوع';

  @override
  String get restartApp => 'عيد تشغيل التطبيق';

  @override
  String get resolving => 'عم يفك الروابط…';

  @override
  String get downloaded => 'محمل';

  @override
  String get download => 'تحميل';

  @override
  String get streamUrl => 'رابط البث';

  @override
  String get play => 'شغل';

  @override
  String pausedAt(String time) {
    return 'توقف عند $time';
  }

  @override
  String get confirmClearHistory => 'مسح السجل؟';

  @override
  String seasonWithNumber(Object number) {
    return 'الموسم $number';
  }

  @override
  String get starting => 'عم يبلش…';

  @override
  String percentWatched(int percent) {
    return 'شفت $percent%';
  }

  @override
  String get sub => 'مترجم';

  @override
  String get dub => 'مدبلج';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label م$season ح$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label ح$episode';
  }

  @override
  String get debugTools => 'أدوات الديباغ';

  @override
  String get playLocalVideo => 'فيديو من الجهاز';

  @override
  String get playLocalVideoSubtitle => 'شغل ملف من عندك';

  @override
  String get streamUrlSubtitle => 'شغل من رابط';

  @override
  String get streamTorrent => 'بث تورنت';

  @override
  String get streamTorrentSubtitle => 'اختار ملف تورنت';

  @override
  String get enterVideoUrlHint => 'رابط الفيديو';

  @override
  String get networkStream => 'بث شبكي';

  @override
  String removedFromHistory(String title) {
    return 'انحذف: $title';
  }

  @override
  String get custom => 'مخصص';

  @override
  String get removeFromHistory => 'حذف من السجل';

  @override
  String get live => 'مباشر';

  @override
  String get volume => 'الصوت';

  @override
  String get decrease => 'تنقيص';

  @override
  String get increase => 'زيادة';

  @override
  String get brightness => 'السطوع';

  @override
  String get fit => 'قياس';

  @override
  String get zoom => 'زووم';

  @override
  String get stretch => 'مط';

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
    return 'المصدر لـ $playerName';
  }

  @override
  String get goToExtensions => 'الذهاب إلى الإضافات';

  @override
  String get availableSources => 'المصادر المتاحة';

  @override
  String get seasons => 'مواسم';

  @override
  String get episodes => 'حلقات';

  @override
  String get selectSourceToPlay => 'اختار مصدر من «المصادر المتاحة» لتشغّل.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString حلقة',
      many: '$countString حلقة',
      few: '$countString حلقات',
      two: 'حلقتين',
      one: 'حلقة وحدة',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'ما في حلقات';

  @override
  String get local => 'محلي';

  @override
  String get remote => 'عن بعد';

  @override
  String get torrent => 'تورنت';

  @override
  String get unlock => 'فك القفل';

  @override
  String get lock => 'قفل';

  @override
  String get sources => 'مصادر';

  @override
  String get tracks => 'مسارات';

  @override
  String get content => 'محتوى';

  @override
  String get stats => 'إحصائيات';

  @override
  String get resize => 'تعديل القياس';

  @override
  String get next => 'التالي';

  @override
  String get previous => 'السابق';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'تدوير';

  @override
  String get windowed => 'نافذة';

  @override
  String get fullscreen => 'شاشة كاملة';

  @override
  String get movieDetails => 'التفاصيل';

  @override
  String get showDetails => 'تفاصيل المسلسل';

  @override
  String get tagline => 'شعار';

  @override
  String get status => 'الحالة';

  @override
  String get releaseDate => 'تاريخ الإصدار';

  @override
  String get firstAirDate => 'أول عرض';

  @override
  String get originalLanguage => 'اللغة الأصلية';

  @override
  String get originCountry => 'البلد';

  @override
  String get budgetLabel => 'الميزانية';

  @override
  String get revenueLabel => 'الأرباح';

  @override
  String get paused => 'موقف';

  @override
  String get watched => 'تمت المشاهدة';

  @override
  String get watching => 'جاري المشاهدة';

  @override
  String get lastWatched => 'آخر مشاهدة';

  @override
  String get movie => 'فيلم';

  @override
  String get director => 'المخرج';

  @override
  String get creator => 'المؤلف';

  @override
  String get showMore => 'اقرأ أكتر';

  @override
  String get showLess => 'أقل';

  @override
  String get viewAll => 'الكل';

  @override
  String get serverError => 'خطأ بالسيرفر.';

  @override
  String get generalError => 'صار خطأ.';

  @override
  String get skip => 'تخطي';

  @override
  String get skipIntro => 'تخطي المقدمة';

  @override
  String get skipOutro => 'تخطي النهاية';

  @override
  String get skipRecap => 'تخطي الملخص';

  @override
  String get goLive => 'مباشر';

  @override
  String get dismiss => 'تجاهل';

  @override
  String get trying => 'عم يجرب';

  @override
  String get failed => 'فشل';

  @override
  String get selected => 'مختار';

  @override
  String get playing => 'عم يشتغل';

  @override
  String get pending => 'ناطر';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'تفضيل الجودة على Wi-Fi والشبكة السلكية';

  @override
  String get mobileQualityPreference => 'تفضيل جودة الهاتف المحمول';

  @override
  String get anyNoPreference => 'أي نوع (لا يوجد تفضيل)';

  @override
  String get accounts => 'الحسابات';

  @override
  String get connectionFailed => 'فشل الاتصال';

  @override
  String get username => 'اسم المستخدم';

  @override
  String get password => 'كلمة المرور';

  @override
  String get apiKey => 'مفتاح API';

  @override
  String get email => 'البريد الإلكتروني';

  @override
  String get openSubtitlesAuthSubtitle =>
      'أدخل بيانات اعتماد حسابك للحصول على حدود أعلى وترجمات خالية من الإعلانات.';

  @override
  String get subDlAuthSubtitle =>
      'أدخل مفتاح SubDL API الخاص بك مباشرة، أو احصل عليه باستخدام بيانات اعتماد حسابك أدناه.';

  @override
  String get subSourceAuthSubtitle =>
      'يعمل SubSource تلقائياً، ولكن يمكنك إضافة مفتاح API رسمي شخصي لتجاوز الافتراضي للحصول على موثوقية أفضل.';

  @override
  String get qualityNotGuaranteed =>
      'الجودة مو مضمونة. المصادر بتترتب حسب هالتفضيل، والمصدر اللي فيه كذا جودة بيشتغل عليها أو على أقرب جودة أقل منها. والتشغيل بيعتمد على شو بيقدّم المزود فعلاً.';

  @override
  String get keepSourcesOriginalOrder => 'الحفاظ على المصادر في ترتيبها الأصلي';

  @override
  String get openLink => 'فتح الرابط';

  @override
  String get diagnostics => 'التشخيصات';

  @override
  String get viewLogs => 'عرض السجلات';

  @override
  String get viewLogsSubtitle => 'عرض نشاط التطبيق والأخطاء';

  @override
  String get clearCache => 'مسح كاش الصور والفيديو';

  @override
  String get clearCacheSubtitle =>
      'بيفضّي المساحة اللي آخدها كاش الصور والفيديوهات';

  @override
  String get clearCacheDialogTitle => 'مسح الكاش؟';

  @override
  String get clearCacheDialogContent =>
      'هاد حيحذف ملفات الصور والفيديو من الكاش. تحميلاتك وإعداداتك وسجلك وإضافاتك بيضلوا.';

  @override
  String get clearCacheNow => 'مسح الكاش';

  @override
  String get cacheCleared => 'تم مسح الكاش';

  @override
  String get calculating => 'عم يحسب…';

  @override
  String get playerControls => 'أزرار المشغل';

  @override
  String get playerControlsSubtitle => 'إظهار أو إخفاء أزرار المشغل';

  @override
  String get showPip => 'زر صورة داخل صورة';

  @override
  String get showResize => 'زر تعديل القياس';

  @override
  String get showRotate => 'زر التدوير';

  @override
  String get showPlaybackSpeed => 'زر سرعة التشغيل';

  @override
  String get showVolume => 'زر الصوت';

  @override
  String get showEpisodeNavigation => 'أزرار الحلقة السابقة / التالية';

  @override
  String get playerNothingToPlay => 'ما في شي يتشغّل.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'ما قدرنا نجيب المصادر: $error';
  }

  @override
  String get playerResolutionCancelled => 'ملغي.';

  @override
  String get playerNoStreamsFound => 'ما لقينا مصادر.';

  @override
  String get playerDrmWidevine =>
      'هالمصدر بيستخدم حماية Widevine DRM، وهي بدها وحدة ترخيص مو موجودة بهالمشغل.';

  @override
  String get playerDrmPlayReady =>
      'هالمصدر بيستخدم حماية PlayReady DRM، وهي بدها وحدة ترخيص مو موجودة بهالمشغل.';

  @override
  String get playerDrmLicenceServer =>
      'هالمصدر بدو مفتاح فك تشفير من سيرفر تراخيص، والسيرفر ما عطى مفتاح صالح.';

  @override
  String get playerDrmUnknown =>
      'هالمصدر مشفّر، وما وصلنا مفتاح صالح لفك تشفيره.';

  @override
  String playerPlaybackFailed(String error) {
    return 'فشل التشغيل: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ولا واحد من الـ $count مصدر اشتغل.',
      many: 'ولا واحد من الـ $count مصدر اشتغل.',
      few: 'ولا واحد من الـ $count مصادر اشتغل.',
      two: 'ولا واحد من المصدرين اشتغل.',
      one: 'المصدر الوحيد ما اشتغل.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ولا واحد من الـ $count مصدر اشتغل – $reason',
      many: 'ولا واحد من الـ $count مصدر اشتغل – $reason',
      few: 'ولا واحد من الـ $count مصادر اشتغل – $reason',
      two: 'ولا واحد من المصدرين اشتغل – $reason',
      one: 'المصدر الوحيد ما اشتغل – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'عم نجهّز التورنت…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return 'النظراء: $connected/$total · $speed · محمل $loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared => 'ما قدرنا نجهّز التورنت';

  @override
  String get playerReasonNoPlayableAddress => 'المصدر ما إلو رابط بيشتغل';

  @override
  String get playerReasonLiveFeedDropped => 'البث المباشر انقطع كذا مرة';

  @override
  String get playerReasonStreamEndedEarly => 'الفيديو خلص قبل وقته';

  @override
  String get playerReasonPlaybackError => 'خطأ بالتشغيل';

  @override
  String get playerReasonSourceStoppedResponding => 'المصدر بطّل يرد';

  @override
  String get playerReasonSourceNeverStarted => 'المصدر ما بلش أبداً';

  @override
  String get playerReasonNetworkDropped => 'انقطعت الشبكة';

  @override
  String get playerSourceReachable => 'متاح';

  @override
  String get playerReasonStreamEndedBeforePlaying => 'الفيديو خلص قبل ما يبلش';

  @override
  String playerFinished(String title) {
    return 'خلّصت «$title»';
  }

  @override
  String get playerReconnecting => 'عم نرجع نتصل…';

  @override
  String get playerWaitingForNetwork => 'ناطرين الشبكة…';

  @override
  String get torrentStats => 'إحصائيات التورنت';

  @override
  String get original => 'الحجم الأصلي';

  @override
  String playerTrackNumber(int id) {
    return 'المسار $id';
  }

  @override
  String get subtitleDelay => 'تأخير الترجمة';

  @override
  String get playerSourceRestoredPrevious =>
      'هداك المصدر ما اشتغل. رجعنا للي قبلو.';

  @override
  String get playerTorrentFileNotReady => 'هالملف لسه مو جاهز للتشغيل.';

  @override
  String get torrentFiles => 'ملفات التورنت';

  @override
  String get audio => 'الصوت';

  @override
  String get noAudioTracksReported => 'ما في مسارات صوت معروفة';

  @override
  String get loadSubtitleFile => 'فتح ملف ترجمة';

  @override
  String get searchSubtitlesOnline => 'بحث أونلاين';

  @override
  String get subtitleLanguage => 'لغة الترجمة';

  @override
  String subtitleSearchFailed(String error) {
    return 'فشل البحث: $error';
  }

  @override
  String get subtitleSearchPrompt => 'دوّر على عنوان لتلاقي ترجمة إلو.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'ما لقينا ترجمة. جرب عنوان تاني أو لغة تانية، أو تأكد من الاتصال.';

  @override
  String get seedsPeers => 'النظراء / البذور';

  @override
  String get subtitleAppearanceNote =>
      'التغييرات بتبيّن فوراً. ولما يكون في فيديو شغال، فيك تعملها كمان من «ستايل الترجمة» بقسم «الترجمة» بالمشغل.';

  @override
  String get textSize => 'حجم الخط';

  @override
  String get subtitleTextColour => 'لون الخط';

  @override
  String get resetSubtitleAppearance => 'تصفير شكل الترجمة';

  @override
  String get resetSubtitleAppearanceSubtitle => 'بيرجع الخط أبيض وحجمه 22';

  @override
  String get subtitlePreviewSample => 'نص حكيم له سر قاطع';

  @override
  String get colorWhite => 'أبيض';

  @override
  String get colorYellow => 'أصفر';

  @override
  String get colorCyan => 'سماوي';

  @override
  String get colorGreen => 'أخضر';

  @override
  String get colorMagenta => 'فوشيا';

  @override
  String get colorRed => 'أحمر';

  @override
  String get colorBlack => 'أسود';

  @override
  String get colorDarkGrey => 'رمادي غامق';

  @override
  String get subtitleStyle => 'ستايل الترجمة';

  @override
  String get subtitleBackgroundOpacity => 'شفافية الخلفية';

  @override
  String get subtitleOutline => 'حدود الحروف';

  @override
  String get subtitleOutlineNone => 'بلا';

  @override
  String get subtitleOutlineThin => 'رفيعة';

  @override
  String get subtitleOutlineNormal => 'عادية';

  @override
  String get subtitleOutlineThick => 'سميكة';

  @override
  String get subtitlePosition => 'الموضع';

  @override
  String get subtitlePositionBottom => 'تحت';

  @override
  String subtitlePositionRaised(int percent) {
    return 'أعلى بـ $percent%';
  }

  @override
  String get subtitleBold => 'خط عريض';

  @override
  String get subtitleFont => 'الخط';

  @override
  String get subtitleFontDefault => 'الافتراضي';

  @override
  String get subtitleFontSerif => 'بزوايد (Serif)';

  @override
  String get subtitleFontMonospace => 'عرض ثابت';

  @override
  String get subtitleTextOpacity => 'شفافية الخط';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'الترميز';

  @override
  String get subtitleEncodingAuto => 'تلقائي';

  @override
  String get subtitleEncodingCentralEuropean => 'أوروبا الوسطى';

  @override
  String get subtitleEncodingCyrillic => 'سيريلي';

  @override
  String get subtitleEncodingWestern => 'غربي';

  @override
  String get subtitleEncodingGreek => 'يوناني';

  @override
  String get subtitleEncodingTurkish => 'تركي';

  @override
  String get subtitleEncodingHebrew => 'عبري';

  @override
  String get subtitleEncodingArabic => 'عربي';

  @override
  String get subtitleEncodingBaltic => 'بلطيقي';

  @override
  String get subtitleEncodingVietnamese => 'فيتنامي';

  @override
  String get stepperDecrease => 'تنقيص';

  @override
  String get stepperIncrease => 'زيادة';

  @override
  String get playerNowPlaying => 'عم يشتغل هلق';

  @override
  String get playerQualityFilterDropped =>
      'ما في شي بيطابق تفضيل الجودة تبعك، لهيك كل المصادر ظاهرة.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count بذرة',
      many: '$count بذرة',
      few: '$count بذور',
      two: 'بذرتين',
      one: 'بذرة وحدة',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'الملفات';

  @override
  String playerSeasonEpisode(int season, int episode) {
    return 'م$season ح$episode';
  }

  @override
  String playerEpisodeNumber(int episode) {
    return 'ح$episode';
  }

  @override
  String playerRuntimeMinutes(int count) {
    return '$count د';
  }

  @override
  String get audioDelay => 'تأخير الصوت';

  @override
  String get subtitleSearchTitleFallback =>
      'ما لقينا شي بمعرّف هالعنوان. هدول نتائج حسب الاسم.';

  @override
  String get subtitleSearchSeasonFallback =>
      'ما في ترجمة لهالحلقة. هدول للموسم كله، فتأكد من رقم الحلقة باسم الملف.';

  @override
  String get sourcesSearching => 'عم ندوّر بأدوات الاستخراج…';

  @override
  String get sourcesEmptyFiltered => 'ما في مصادر بتطابق الفلاتر الحالية.';

  @override
  String get sourcesEmptyAllFailed =>
      'كل أدوات الاستخراج فشلت. تأكد من الإنترنت أو حدّث أدواتك.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'ما لقينا مصادر. فشلت $failed من أصل $total من أدوات الاستخراج.';
  }

  @override
  String get sourcesEmptyNothingFound => 'ولا وحدة من أدواتك عندها هالعنوان.';

  @override
  String get subtitleDefault => 'الترجمة افتراضياً';

  @override
  String get subtitleDefaultAuto => 'تلقائي';

  @override
  String get subtitleDefaultAutoDetail =>
      'الفيديو بيبلش بالترجمة اللي بيختارها مصدره، والأفضلية للغة الترجمة اللي اخترتها إذا كانت موجودة.';

  @override
  String get subtitleDefaultOffDetail =>
      'الفيديو بيبلش بلا ترجمة. وفيك تشغّلها من قائمة «الترجمة» بالمشغل.';

  @override
  String get audioLanguage => 'لغة الصوت';

  @override
  String get audioLanguageAuto => 'تلقائي';

  @override
  String get audioLanguageAutoDetail =>
      'الفيديو بيبلش بالصوت اللي بيختاره مصدره.';

  @override
  String get networkBuffer => 'التحميل المسبق من الشبكة';

  @override
  String playerGettingLinks(String plugin) {
    return 'عم نجيب المصادر من $plugin…';
  }

  @override
  String get playerSourceChecking => 'عم نفحص…';

  @override
  String get playerSourceOpening => 'عم يفتح…';

  @override
  String get playerSourceNotChecked => 'مو مفحوص';

  @override
  String get playerReasonNoAnswer => 'ما في رد من الرابط';

  @override
  String get playerSourceUnplayable => 'ما بيشتغل';

  @override
  String get playerSourceCannotSeek => 'بلا تقديم';

  @override
  String get playerSourceNotVideo => 'مو فيديو';

  @override
  String get nuvioPlugins => 'إضافات Nuvio';

  @override
  String get stremioAddons => 'ملحقات Stremio';

  @override
  String get addonSourcesSearchTooltip => 'بحث بالمصادر';

  @override
  String get addonSourcesCloseSearchTooltip => 'إغلاق البحث';

  @override
  String get addonSourcesSearchHint => 'ملحق، مزود، جودة…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'إضافات CloudStream';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'تثبيت وإدارة إضافات CloudStream (.cs3)';

  @override
  String get cloudStreamOn =>
      'مزودين الإضافات المثبتة بيظهروا بـ «الرئيسية» وبالبحث وبقائمة المزودين.';

  @override
  String get cloudStreamOff =>
      'مطفى: إضافات CloudStream ما بتتشغّل، ومزودينها مخفيين من كل مكان. وما بينحذف شي.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'في $count تحديث',
      many: 'في $count تحديث',
      few: 'في $count تحديثات',
      two: 'في تحديثين',
      one: 'في تحديث واحد',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'شيل';

  @override
  String cloudStreamProviders(String names) {
    return 'المزودين: $names';
  }

  @override
  String get cloudStreamUpdate => 'تحديث';

  @override
  String cloudStreamUninstalled(String name) {
    return 'انحذف: $name';
  }

  @override
  String get clearanceVerify => 'تحقق';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'عم نتحقق عند $count موقع تلقائياً…',
      many: 'عم نتحقق عند $count موقع تلقائياً…',
      few: 'عم نتحقق عند $count مواقع تلقائياً…',
      two: 'عم نتحقق عند موقعين تلقائياً…',
      one: 'عم نتحقق عند موقع واحد تلقائياً…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count موقع ناطرينك',
      many: '$count موقع ناطرينك',
      few: '$count مواقع ناطرينك',
      two: 'موقعين ناطرينك',
      one: 'موقع واحد ناطرك',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return 'تم التحقق: $count';
  }

  @override
  String checksChecking(int count) {
    return 'عم نتحقق: $count';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ما قدرنا نتحقق عند $count موقع',
      many: 'ما قدرنا نتحقق عند $count موقع',
      few: 'ما قدرنا نتحقق عند $count مواقع',
      two: 'ما قدرنا نتحقق عند موقعين',
      one: 'ما قدرنا نتحقق عند موقع واحد',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'عم نفتح صفحة التحقق تبع $site…';
  }

  @override
  String get checksVerifyAll => 'التحقق من الكل';

  @override
  String get checksShow => 'إظهار المواقع';

  @override
  String get checksHide => 'إخفاء المواقع';

  @override
  String get checkStateNeedsYou => 'بدو تحقق سريع منك';

  @override
  String get checkStateCleared => 'تم التحقق';

  @override
  String get checkStateSearchingAgain => 'تم التحقق · عم ندوّر من جديد…';

  @override
  String get checkStateUnreachable => 'ما قدرنا نوصل للموقع';

  @override
  String get checkStateBlocked => 'الموقع حاجب الاتصال؛ جرب بلا VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'بيحوّل المتصفح على $host؛ يمكن الإضافة بدها تحديث';
  }

  @override
  String get checkStateStillNotCleared => 'لسه ما تم التحقق';

  @override
  String get checkStateOutdated =>
      'حدّث Android System WebView ليمشي تحقق هالموقع';

  @override
  String get checkStateTooOld => 'متصفح هالجهاز قديم كتير على تحقق هالموقع';

  @override
  String get checkStateIneffective =>
      'مشي التحقق، بس هالموقع لسه عم يرفض SkyStream. جرب مرة تانية بعد كم دقيقة.';

  @override
  String get checkStateKeepsAsking =>
      'هالموقع بيضل يطلب التحقق. جرب بعدين، أو بلا VPN.';

  @override
  String get checkUpdateWebView => 'تحديث';

  @override
  String get checkAskAgain => 'اسألني من جديد';

  @override
  String get checkQuietNote => 'ما حيفتح لحالو';

  @override
  String checkMovedFrom(String site) {
    return 'انتقل من $site';
  }

  @override
  String get checkCloudStreamExtension => 'إضافة من CloudStream';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'عم نتحقق عند $site تلقائياً… $seconds ث';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site بدو تحقق سريع';
  }

  @override
  String get extensionSheetCantShow => 'لسه ما فينا نعرض هالجزء بـ SkyStream.';

  @override
  String get extensionSheetClose => 'إغلاق';

  @override
  String get extensionSheetForceClose => 'إغلاق إجباري';

  @override
  String get extensionSheetMore => 'المزيد';

  @override
  String extensionSheetError(String error) {
    return 'صار خطأ بالإضافة: $error';
  }

  @override
  String get extensionSheetFieldHint => 'اكتب هون';

  @override
  String get extensionCopied => 'تم النسخ';

  @override
  String get extensionOpenLink => 'فتح الرابط';

  @override
  String get swipeAgainToBoost => 'اسحب لفوق مرة تانية لتتجاوز 100%';

  @override
  String get showStatusOngoing => 'مستمر';

  @override
  String get showStatusCompleted => 'مكتمل';

  @override
  String get comingSoon => 'قريبًا';

  @override
  String episodeAirsOn(String date) {
    return 'بيتعرض بـ $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'الموسم $number: $name';
  }

  @override
  String castLine(String names) {
    return 'الممثلين: $names';
  }

  @override
  String get actorRoleMain => 'رئيسي';

  @override
  String get actorRoleSupporting => 'ثانوي';

  @override
  String get actorRoleBackground => 'هامشي';

  @override
  String get playerQuality => 'الجودة';

  @override
  String get playerQualityAuto => 'تلقائي';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'تلقائي · $height';
  }

  @override
  String get networkBufferAuto => 'تلقائي (منصوح فيه)';

  @override
  String get networkBufferAutoHint =>
      'بيتحدد لكل فيديو حسب معدل البت وذاكرة هالجهاز.';

  @override
  String get devQoeLog => 'سجل QoE';

  @override
  String get devQoeLogSubtitle => 'بيكتب توقيتات التشغيل بسجل التطبيق';

  @override
  String get playerGoLive => 'روح عالبث المباشر';

  @override
  String playerBehindLive(String time) {
    return 'متأخر $time عن البث المباشر';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return '$width × $height dp · $ratio× — الشاشة';
  }

  @override
  String get windowMinimize => 'تصغير';

  @override
  String get windowMaximize => 'تكبير';

  @override
  String get windowRestore => 'استعادة';

  @override
  String get windowStayOnTop => 'خليها قدام';

  @override
  String get menuWindow => 'نافذة';

  @override
  String get menuStayOnTop => 'خليها قدام';

  @override
  String get menuDisableStayOnTop => 'ما تخليها قدام';

  @override
  String get migrationTitle => 'عم نحدّث مكتبتك';

  @override
  String get migrationBody =>
      'هالشي بيصير مرة وحدة بعد التحديث. وسجلك وإشاراتك وتحميلاتك وإعداداتك بينتقلوا معك.';

  @override
  String migrationProgress(int step, int steps) {
    return 'الخطوة $step من $steps';
  }

  @override
  String get migrationStalled => 'تحديث مكتبتك ما خلص بآخر مرتين.';

  @override
  String get storageNewerTitle => 'هالمكتبة من نسخة SkyStream أحدث';

  @override
  String get storageNewerBody =>
      'ثبّت آخر إصدار من SkyStream لتفتحها. ما تغيّر شي على هالجهاز.';

  @override
  String get safeStartNotice =>
      'SkyStream اشتغل بلا إضافات بعد ما فشل تشغيله مرتين.';

  @override
  String get extensionsOffThisLaunch =>
      'الإضافات معطلة هالمرة، لأن التطبيق ما اشتغل متل ما لازم. وحترجع تشتغل المرة الجاية.';

  @override
  String get checkForUpdates => 'فحص التحديثات';

  @override
  String get addAddon => 'إضافة ملحق';

  @override
  String get switchOn => 'تشغيل';

  @override
  String get switchOff => 'تعطيل';

  @override
  String get catalogLastCheckFailed => 'فشل آخر فحص';

  @override
  String get catalogErrorNotARepository => 'هالرابط مو لمستودع';

  @override
  String get catalogErrorUnreachable => 'ما قدرنا نوصل';

  @override
  String get catalogErrorNeedsPerson => 'الموقع بدو تحقق: افتحه وكمّل التحقق';

  @override
  String get catalogErrorTooLarge => 'الحجم أكبر من المسموح';

  @override
  String get catalogErrorBadArchive => 'الملف المحمل مو إضافة صالحة';

  @override
  String get catalogErrorIncompatible => 'هالإصدار من التطبيق ما بيدعم هالشي';

  @override
  String get catalogErrorAlreadyAdded => 'موجود من قبل';

  @override
  String get catalogErrorSystemOff => 'أول شي شغّل CloudStream';

  @override
  String get catalogErrorNotListed => 'ما عاد المستودع يقدّم هالشي';

  @override
  String get catalogErrorNameClash => 'فيه أداتين استخراج إلهم نفس اسم الملف';

  @override
  String get catalogErrorUnexpected => 'صار خطأ';

  @override
  String get repositoryGeneric => 'مستودع';

  @override
  String get addonGeneric => 'ملحق';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مستودع جديد',
      many: '$count مستودع جديد',
      few: '$count مستودعات جديدة',
      two: 'مستودعين جداد',
      one: 'مستودع جديد',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'ضيف إضافات لتدوّر فيها';

  @override
  String get searchSectionLoadFailed => 'ما قدرنا نشغّل الإضافة';

  @override
  String get extensionFailedTimeout => 'الرد تأخر كتير';

  @override
  String get extensionFailedCheck => 'الموقع بدو تحقق';

  @override
  String get extensionFailedOffline => 'ما قدرنا نتصل';

  @override
  String get extensionCutShort => 'وقف الشغل قبل ما يوصل الرد';

  @override
  String get titleMissing => 'إضافة هالعنوان معطلة أو مو مثبتة';

  @override
  String get titleExtensionFailed => 'ما قدرنا نشغّل إضافة هالعنوان';

  @override
  String get titleWaiting => 'ناطرين إضافة هالعنوان لتشتغل';

  @override
  String get titleNotDescribed => 'ولا ملحق عطى تفاصيل عن هالعنوان';

  @override
  String get noStreamsFound => 'ما لقينا مصادر';

  @override
  String get checkingDebrid => 'عم نفحص debrid…';

  @override
  String get titleNeedsTmdbKey => 'هالعنوان بدو مفتاح TMDB';

  @override
  String get titleTmdbKeyRefused => 'رفض TMDB المفتاح';

  @override
  String get titleNoDetails => 'ما في تفاصيل عن هالعنوان';

  @override
  String get titleNotLinked =>
      'هالأنمي مو مربوط بـ TMDB، لهيك ما فينا نلاقي مصادر';

  @override
  String get gridEmpty => 'ما في شي ينعرض هون';

  @override
  String get gridLoadFailed => 'ما قدرنا نجيب هالقائمة';

  @override
  String get gridMoreFailed => 'ما قدرنا نجيب المزيد';

  @override
  String get gridUnavailable => 'هالقائمة مو متاحة';

  @override
  String get chooseProvider => 'اختار مزود';

  @override
  String get homeFirstRunTitle => 'ضيف مزود لتبلش تتفرج';

  @override
  String get homeFirstRunBody =>
      'SkyStream ما فيه محتوى من عنده. المحتوى بيجي من المزودين، والمزودين من مستودعات إنت بتضيفها.';

  @override
  String get homeStepAddRepository => 'ضيف مستودع';

  @override
  String get homeStepInstallProvider => 'ثبّت مزود';

  @override
  String get homeSelectBody =>
      'اختار مزود ليعبّي «الرئيسية»، أو ثبّت واحد من «الإضافات».';

  @override
  String get homeNothingTitle => 'ما في شي بـ «الرئيسية»';

  @override
  String get homeNothingBody =>
      'ما في مزود معروض هون. اختار واحد، أو لاقي شي تشوفه بـ «استكشاف».';

  @override
  String get exploreTitles => 'استكشاف العناوين';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider مو متاح';
  }

  @override
  String get homeUnavailableBody =>
      'يمكن انحذف أو تعطّل، أو ما قدرنا نشغّله. وبيضل هو المختار بـ «الرئيسية».';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'ما قدرنا نفتح $provider';
  }

  @override
  String get youreOffline => 'ما عندك نت';

  @override
  String get wifiSignInTitle => 'شبكة Wi-Fi هاي بدها تسجيل دخول';

  @override
  String get wifiSignInBody => 'ما بيفتح شي لحتى تسجّل دخولك.';

  @override
  String get wifiSignInOpen => 'الدخول على Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'ما قدرنا نفتح صفحة تسجيل الدخول. افتح إعدادات Wi-Fi بجهازك.';

  @override
  String homeProviderEmpty(String provider) {
    return 'ما عند $provider شي يعرضه';
  }

  @override
  String get homeOfflineSaved => 'ما في نت · عناوين آخر مرة';

  @override
  String get homeUpdateFailedSaved => 'ما قدرنا نحدّث · عناوين آخر مرة';

  @override
  String get homeOneProviderAtATime => '«الرئيسية» بتعرض مزود واحد كل مرة';

  @override
  String get homeShowNothing => 'ما تعرض شي بـ «الرئيسية»';

  @override
  String get searchProviders => 'دوّر على مزود';

  @override
  String get addToBookmarks => 'إضافة للإشارات';

  @override
  String get removeFromBookmarks => 'حذف من الإشارات';

  @override
  String get bookmarkAddFailed => 'ما قدرنا نضيفه للإشارات';

  @override
  String get moreOptions => 'خيارات أكتر';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number من $count';
  }

  @override
  String get homePauseSlideshow => 'وقّف عرض الشرائح';

  @override
  String get homePlaySlideshow => 'شغّل عرض الشرائح';

  @override
  String get homeMoreInfo => 'معلومات أكتر';

  @override
  String get viewDetailsAction => 'عرض التفاصيل';

  @override
  String get clearWatchHistoryTitle => 'مسح سجل المشاهدة؟';

  @override
  String get clearWatchHistoryBody =>
      'هاد حيمسح كل شي شفته من «السجل» ومن «كمل مشاهدة». الإشارات والتحميلات بيضلوا.';

  @override
  String homeMinutesLeft(int minutes) {
    return 'باقي $minutes د';
  }

  @override
  String get homeLiveChannel => 'قناة مباشرة';

  @override
  String get removeFromHistoryAction => 'حذف من السجل';

  @override
  String get removeFromTraktAction => 'شيل من Trakt';

  @override
  String get syncedFromTrakt => 'متزامن من Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'تشيل «$title» من Trakt؟';
  }

  @override
  String get removeFromTraktBody =>
      'هاد حيشيل المحل اللي وقفت عنده من حسابك بـ Trakt، على كل جهاز متزامن معه. سجلك على هالجهاز بيضل.';

  @override
  String get syncedRemoveFailed => 'ما قدرنا نشيله من Trakt';

  @override
  String searchResultsFor(String query) {
    return 'نتائج البحث عن «$query»';
  }

  @override
  String get searchScopeAll => 'كل المزودين';

  @override
  String searchOnlyProvider(String provider) {
    return 'بس $provider';
  }

  @override
  String get searchClearQuery => 'مسح البحث';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· ولا شي';

  @override
  String get searchChipFailed => 'فشل';

  @override
  String get searchChipFailedRetry => 'فشل · إعادة المحاولة';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · إعادة المحاولة';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نتيجة',
      many: '$count نتيجة',
      few: '$count نتائج',
      two: 'نتيجتين',
      one: 'نتيجة وحدة',
    );
    return '$provider، $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider، عم ندوّر';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider، ما لقينا شي';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider، ما قدرنا ندوّر';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider، ما قدرنا ندوّر. إعادة المحاولة';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نتيجة',
      many: '$count نتيجة',
      few: '$count نتائج',
      two: 'نتيجتين',
      one: 'نتيجة وحدة',
    );
    return '$provider، $_temp0 لهلق. إعادة المحاولة';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نتيجة',
      many: '$count نتيجة',
      few: '$count نتائج',
      two: 'نتيجتين',
      one: 'نتيجة وحدة',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'مباشر';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'دوّر عند مزودينك';

  @override
  String searchNoResultsFor(String query) {
    return 'ما لقينا شي عن «$query»';
  }

  @override
  String get searchAllProviders => 'دوّر عند الكل';

  @override
  String get searchFailedTitle => 'ما زبط البحث';

  @override
  String get searchSuggestions => 'اقتراحات';

  @override
  String get searchClearRecents => 'مسح';

  @override
  String get searchClearRecentsTitle => 'مسح آخر عمليات البحث؟';

  @override
  String get searchClearRecentsBody =>
      'حينمسحوا من «بحث» ومن البحث بـ «استكشاف» كمان.';

  @override
  String searchFillSuggestion(String title) {
    return 'حط «$title» بخانة البحث';
  }

  @override
  String get clearRecentSearches => 'مسح آخر عمليات البحث';

  @override
  String get searchBackClears => 'زر الرجوع بيمسح البحث';

  @override
  String get letterGridSpace => 'مسافة';

  @override
  String get letterGridBackspace => 'حذف آخر حرف';

  @override
  String get letterGridKeyboard => 'كيبورد النظام';

  @override
  String get exploreFilters => 'الفلاتر';

  @override
  String exploreFiltersActive(int count) {
    return 'الفلاتر، الشغال منهم $count';
  }

  @override
  String get exploreGenre => 'التصنيف';

  @override
  String get exploreYear => 'السنة';

  @override
  String get exploreRating => 'التقييم';

  @override
  String get exploreTitleLanguage => 'لغة العنوان';

  @override
  String get exploreAnyGenre => 'أي تصنيف';

  @override
  String get exploreAnyYear => 'أي سنة';

  @override
  String get exploreAnyRating => 'أي تقييم';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating نجوم وأكتر';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'اللغة: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'لغة العنوان: $language';
  }

  @override
  String get exploreClear => 'مسح';

  @override
  String get exploreDone => 'تم';

  @override
  String get exploreRemoveFilter => 'شيل الفلتر';

  @override
  String get exploreTitleRomaji => 'روماجي';

  @override
  String get exploreTitleNative => 'الأصلية';

  @override
  String get exploreTrendingTvShows => 'مسلسلات تريند';

  @override
  String get exploreAiringToday => 'بيتعرض اليوم';

  @override
  String get exploreAnimeTrending => 'تريند هلق';

  @override
  String get exploreAnimeAiredRecently => 'بلش عرضه من قريب';

  @override
  String get exploreAnimeTopSeason => 'الأحسن بهالموسم';

  @override
  String get exploreAnimeBestLastSeason => 'أحسن الموسم الماضي';

  @override
  String get exploreNeedsTmdbKey => '«استكشاف» بدو مفتاح TMDB';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'الأفلام والمسلسلات بتيجي من TMDB. الأنمي وStremio ما بدهم مفتاح.';

  @override
  String get exploreRowFailed => 'ما قدرنا نجيب هالصف';

  @override
  String get exploreLoadFailed => 'ما قدرنا نفتح «استكشاف»';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'ما قدرنا نوصل لـ TMDB، لهيك ما فينا نلاقي مصادر';

  @override
  String get sourcesCached => 'مخزّن';

  @override
  String get sourcesOpensApp => 'بيفتح تطبيق';

  @override
  String get libraryHistory => 'السجل';

  @override
  String get libraryNoDownloadsHint =>
      'الأفلام والحلقات اللي بتحمّلها بتشتغل من هون، حتى بلا نت.';

  @override
  String get libraryNoBookmarks => 'لسه ما في إشارات';

  @override
  String get libraryNoBookmarksHint =>
      'ضيف إشارة من صفحة تفاصيل العنوان وبيظهر هون.';

  @override
  String get libraryNoHistory => 'لسه ما في شي هون';

  @override
  String get libraryNoHistoryHint => 'اللي بتشوفه بيظهر هون.';

  @override
  String get libraryDownloadsFailed => 'ما قدرنا نعرض تحميلاتك';

  @override
  String get libraryBookmarksFailed => 'ما قدرنا نعرض إشاراتك';

  @override
  String get libraryHistoryFailed => 'ما قدرنا نعرض سجلك';

  @override
  String get bookmark => 'إشارة';

  @override
  String get settingsFullScreenLine =>
      'التطبيق بيعبّي الشاشة والمشغل بيستخدم واجهة التلفزيون. مناسب لكمبيوتر موصول بتلفزيون.';

  @override
  String get settingsGeneralLine => 'اللغة، شاشة البداية، سجل المشاهدة';

  @override
  String get settingsSystemDefault => 'لغة النظام';

  @override
  String get settingsWatchHistoryOn => '«كمل مشاهدة» بيعتمد عليه';

  @override
  String get searchChipSiteCheck => 'تحقق الموقع';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider، ناطرين تحقق الموقع';
  }

  @override
  String get searchCheckStateChecking => 'عم نتحقق تلقائياً…';

  @override
  String get searchCheckStateOpening => 'عم نفتح صفحة التحقق…';

  @override
  String get sourcesOpen => 'فتح';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host حجب هالاتصال؛ جرب بلا VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host رد بالخطأ $status';
  }

  @override
  String get extensionNotHandled => 'هالنوع من العناوين مو مدعوم';

  @override
  String sourcesOfSystem(String system) {
    return 'مصادر $system';
  }

  @override
  String get sourcesAsking => 'عم ندوّر بالملحقات…';

  @override
  String get sourcesSearchingLinks => 'عم ندوّر على مصادر…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links مصدر',
      many: '$links مصدر',
      few: '$links مصادر',
      two: 'مصدرين',
      one: 'مصدر واحد',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons ملحق',
      many: '$addons ملحق',
      few: '$addons ملحقات',
      two: 'ملحقين',
      one: 'ملحق واحد',
    );
    return '$_temp0 من $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'لقينا $count مصدر',
      many: 'لقينا $count مصدر',
      few: 'لقينا $count مصادر',
      two: 'لقينا مصدرين',
      one: 'لقينا مصدر واحد',
      zero: 'ما لقينا مصادر',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مصدر',
      many: '$count مصدر',
      few: '$count مصادر',
      two: 'مصدرين',
      one: 'مصدر واحد',
      zero: 'ما في مصادر',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مصدر',
      many: '$count مصدر',
      few: '$count مصادر',
      two: 'مصدرين',
      one: 'مصدر واحد',
      zero: 'ما في مصادر',
    );
    return '$_temp0، مو متاح: $unavailable';
  }

  @override
  String sourcesWorking(int count) {
    return 'شغال: $count';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return 'شغال: $working، مو متاح: $unavailable';
  }

  @override
  String sourcesUnavailable(int count) {
    return 'مو متاح: $count';
  }

  @override
  String get sourcesTopPick => 'أحسن خيار';

  @override
  String sourcesReady(int count) {
    return 'جاهز للتشغيل ($count)';
  }

  @override
  String get sourcesTested => 'مفحوص';

  @override
  String get sourcesDirect => 'رابط مباشر';

  @override
  String get sourcesNoneForTitle => 'ما في مصادر لهالعنوان';

  @override
  String get sourcesWaiting => 'ناطرين…';

  @override
  String sourcesBlocked(int status) {
    return 'محجوب ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'مو موجود ($status)';
  }

  @override
  String get sourcesUnreachable => 'ما قدرنا نوصل';

  @override
  String get sourcesTimedOut => 'خلص الوقت';

  @override
  String get sourcesClearFilters => 'مسح الفلاتر';

  @override
  String get sourcesEmptyNoneOn =>
      'ما في ملحق شغال ولا أداة استخراج شغالة لنلاقي مصادر. ضيف اللي بيلزم من «الإضافات».';

  @override
  String get sourcesEmptyNoId =>
      'هالعنوان ما إلو معرّف TMDB أو IMDb، لهيك ما فينا نلاقي مصادر';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'ولا واحد من ملحقاتك عنده مصادر لهالنوع من العناوين.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'ولا وحدة من أدواتك عندها مصادر لهالنوع من العناوين.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'لا ملحقاتك ولا أدواتك عندهم مصادر لهالنوع من العناوين.';

  @override
  String get sourcesEmptyNothingFoundAddons => 'ولا ملحق لقى مصادر لهالعنوان.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'ولا ملحق ولا أداة استخراج لقوا مصادر لهالعنوان.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'كل الملحقات فشلت. تأكد من الإنترنت أو حدّث ملحقاتك.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'كل الملحقات وأدوات الاستخراج فشلت. تأكد من الإنترنت أو حدّث إضافاتك.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'ما لقينا مصادر. فشل $failed من أصل $total من الملحقات.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'ما لقينا مصادر. فشل $failed من أصل $total من الملحقات وأدوات الاستخراج.';
  }

  @override
  String get bookmarkRemoved => 'انحذف من الإشارات';

  @override
  String get libraryUndo => 'تراجع';

  @override
  String get libraryCantOpen => 'ما فيك تفتح هالعنوان من هون.';

  @override
  String get libraryRemoveFailed => 'ما قدرنا نحذفه. جرب مرة تانية.';

  @override
  String get libraryStillLoading => 'الإضافات لسه عم تجهز. جرب كمان شوي.';

  @override
  String get historyTitle => 'سجل المشاهدة';

  @override
  String get historyOff => 'سجل المشاهدة معطل، لهيك ما عم ينضاف شي جديد.';

  @override
  String get libraryDownloadQueue => 'قائمة التحميل';

  @override
  String get libraryInProgress => 'لسه ما خلصوا';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'عم يحمل: $countString';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'بالانتظار: $countString';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'ناطر: $countString';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'موقف: $countString';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'فشل: $countString';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'خلص: $countString';
  }

  @override
  String get libraryStatusQueued => 'بالانتظار';

  @override
  String get libraryStatusStarting => 'عم يبلش';

  @override
  String get libraryStatusWaiting => 'ناطر';

  @override
  String get libraryReasonNoSpace => 'ما في مساحة كافية';

  @override
  String get libraryReasonConnection => 'انقطع الاتصال';

  @override
  String get libraryReasonNoAccess => 'ما في إذن للوصول للمجلد';

  @override
  String get libraryReasonLink => 'الرابط ما عاد يشتغل';

  @override
  String get libraryReasonNoLink => 'ما لقينا مصدر';

  @override
  String get libraryFindsLink => 'عم ندوّر على رابط جديد';

  @override
  String get libraryReasonUnsupported => 'هالنوع ما فينا نحفظه';

  @override
  String get libraryFileGone => 'الملف مو موجود. انتقل لمكان تاني أو انحذف.';

  @override
  String get libraryFileOutOfReach =>
      'ما قدرنا نوصل لمجلده. البطاقة أو الهارد موصول؟';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'إظهار الحلقات';

  @override
  String get libraryHideEpisodes => 'إخفاء الحلقات';

  @override
  String libraryArrived(String received, String total) {
    return '$received من $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received من حوالي $total';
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
    return 'حوالي $size';
  }

  @override
  String get settingsGroupPreferences => 'التفضيلات';

  @override
  String get settingsGroupApp => 'التطبيق';

  @override
  String get settingsSkystreamLine => 'المستودعات وإضافاتها';

  @override
  String get settingsNuvioLine => 'أدوات استخراج بتلاقي المصادر';

  @override
  String get settingsStremioLine => 'كتالوجات ومصادر وترجمة';

  @override
  String get settingsAppLine => 'خيارات المطور';

  @override
  String get settingsAboutLine => 'المطور، المجتمع، الإصدار';

  @override
  String get settingsNotSaved =>
      'ما قدرنا نحفظ هالشي. بيضل ماشي لحتى تسكّر التطبيق.';

  @override
  String get settingsSkystream => 'مزودين SkyStream';

  @override
  String get settingsApp => 'بيانات التطبيق والمطور';

  @override
  String sourceNumber(int number) {
    return 'المصدر $number';
  }

  @override
  String get librarySelect => 'اختيار';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'المختار: $countString';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'المختار: $selectedString من $countString';
  }

  @override
  String get librarySelectAll => 'اختار الكل';

  @override
  String get libraryDeselectAll => 'إلغاء اختيار الكل';

  @override
  String get libraryCancelSelection => 'إلغاء الاختيار';

  @override
  String get librarySelectDone => 'تم';

  @override
  String get libraryDeleteSelected => 'حذف المختار';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'حذف $countString';
  }

  @override
  String get libraryDeleteOne => 'حذف هالتحميل؟';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'حذف $countString حلقة؟',
      many: 'حذف $countString حلقة؟',
      few: 'حذف $countString حلقات؟',
      two: 'حذف حلقتين؟',
      one: 'حذف حلقة وحدة؟',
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
      other: 'حذف $countString تحميل؟',
      many: 'حذف $countString تحميل؟',
      few: 'حذف $countString تحميلات؟',
      two: 'حذف تحميلين؟',
      one: 'حذف تحميل واحد؟',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return 'حينحذف «$name» من هالجهاز.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'حينحذفوا من هالجهاز.',
      many: 'حينحذفوا من هالجهاز.',
      few: 'حينحذفوا من هالجهاز.',
      two: 'حينحذفوا من هالجهاز.',
      one: 'حينحذف من هالجهاز.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'هيك بيفضى $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'اللي تحمّل من «$name» حينحذف.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'اللي تحمّل منهم حينحذف.',
      many: 'اللي تحمّل منهم حينحذف.',
      few: 'اللي تحمّل منهم حينحذف.',
      two: 'اللي تحمّل منهم حينحذف.',
      one: 'اللي تحمّل منه حينحذف.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'شيل من القائمة؟';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ملفاتهم ما عادت موجودة.',
      many: 'ملفاتهم ما عادت موجودة.',
      few: 'ملفاتهم ما عادت موجودة.',
      two: 'ملفاتهم ما عادت موجودة.',
      one: 'ملفه ما عاد موجود.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ما فينا نوصل لملفاتهم هلق، لهيك بتضل محلها.',
      many: 'ما فينا نوصل لملفاتهم هلق، لهيك بتضل محلها.',
      few: 'ما فينا نوصل لملفاتهم هلق، لهيك بتضل محلها.',
      two: 'ما فينا نوصل لملفاتهم هلق، لهيك بتضل محلها.',
      one: 'ما فينا نوصل لملفه هلق، لهيك بيضل محله.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'ما قدرنا نحذف «$name»';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ما قدرنا نحذف $count تحميل',
      many: 'ما قدرنا نحذف $count تحميل',
      few: 'ما قدرنا نحذف $count تحميلات',
      two: 'ما قدرنا نحذف تحميلين',
      one: 'ما قدرنا نحذف تحميل واحد',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ملفاتهم بتضل محلها. بدك تشيلهم من القائمة بس؟',
      many: 'ملفاتهم بتضل محلها. بدك تشيلهم من القائمة بس؟',
      few: 'ملفاتهم بتضل محلها. بدك تشيلهم من القائمة بس؟',
      two: 'ملفاتهم بتضل محلها. بدك تشيلهم من القائمة بس؟',
      one: 'ملفه بيضل محله. بدك تشيله من القائمة بس؟',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'خليه';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'بيضلوا $count تحميل بالقائمة. ما فينا نوصل لمجلداتهم هلق.',
      many: 'بيضلوا $count تحميل بالقائمة. ما فينا نوصل لمجلداتهم هلق.',
      few: 'بيضلوا $count تحميلات بالقائمة. ما فينا نوصل لمجلداتهم هلق.',
      two: 'بيضلوا تحميلين بالقائمة. ما فينا نوصل لمجلداتهم هلق.',
      one: 'بيضل تحميل واحد بالقائمة. ما فينا نوصل لمجلده هلق.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ما قدرنا نحذف $count تحميل، وحيضلوا بالقائمة.',
      many: 'ما قدرنا نحذف $count تحميل، وحيضلوا بالقائمة.',
      few: 'ما قدرنا نحذف $count تحميلات، وحيضلوا بالقائمة.',
      two: 'ما قدرنا نحذف تحميلين، وحيضلوا بالقائمة.',
      one: 'ما قدرنا نحذف تحميل واحد، وحيضل بالقائمة.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater => 'لسه ما فينا نشيل هالشي. جرب كمان شوي.';

  @override
  String get libraryDeleted => 'تم الحذف';

  @override
  String get libraryCancelDownload => 'إلغاء التحميل';

  @override
  String get libraryCancelQuestion => 'إلغاء هالتحميل؟';

  @override
  String libraryCancelBody(String size) {
    return 'حينحذف منه $size.';
  }

  @override
  String get libraryDownloadFailed => 'فشل التحميل';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ما قدرنا نبلش $count تحميل. جرب مرة تانية.',
      many: 'ما قدرنا نبلش $count تحميل. جرب مرة تانية.',
      few: 'ما قدرنا نبلش $count تحميلات. جرب مرة تانية.',
      two: 'ما قدرنا نبلش تحميلين. جرب مرة تانية.',
      one: 'ما قدرنا نبلش التحميل. جرب مرة تانية.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'بيبلش لما يخلص تحميل تاني.';

  @override
  String get libraryWaits => 'بيكمل لحالو.';

  @override
  String get libraryWaitsNetwork => 'ما في اتصال. بيكمل لحالو.';

  @override
  String get libraryWaitsBusy => 'الموقع مشغول. بيكمل لحالو.';

  @override
  String get libraryOnlyWhileOpen => 'بيحمل بس لما يكون SkyStream مفتوح.';

  @override
  String get libraryReasonTooLarge => 'هالهارد ما بيقبل ملفات أكبر من 4 GB';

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
    return '$hours س $minutes د';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes د';
  }

  @override
  String get libraryTimeSoon => 'أقل من دقيقة';

  @override
  String get libraryPauseAll => 'وقّف الكل';

  @override
  String get libraryResumeAll => 'كمل الكل';

  @override
  String get libraryDownloadAgain => 'حمل من جديد';

  @override
  String get libraryWaitingNetwork => 'ما في اتصال';

  @override
  String get libraryWaitingBusy => 'الموقع مشغول';

  @override
  String libraryTimeLeft(String time) {
    return 'باقي $time';
  }

  @override
  String get playerReasonUnsupported =>
      'هالنوع من المصادر ما بيشتغل على هالجهاز';

  @override
  String get homePreviousSlide => 'الشريحة السابقة';

  @override
  String get homeNextSlide => 'الشريحة التالية';

  @override
  String get bookmarkAdded => 'انضاف للإشارات';

  @override
  String syncedRemoved(String title) {
    return 'شلنا «$title» من Trakt';
  }

  @override
  String get exploreSource => 'مصدر «استكشاف»';

  @override
  String get exploreSourceMovies => 'أفلام ومسلسلات';

  @override
  String get exploreSourceMoviesFrom => 'أفلام ومسلسلات من TMDB';

  @override
  String get exploreSourceAnimeFrom => 'أنمي من AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'مصدر «استكشاف»: $source';
  }

  @override
  String get exploreFilterOn => 'الفلتر شغال';

  @override
  String get searchProvidersNone => 'ما لقينا ولا مزود';

  @override
  String get homeRefresh => 'تحديث الصفحة';

  @override
  String get exploreHeroFailed => 'ما قدرنا نجيب هالعناوين';

  @override
  String get exploreNothingMatches => 'ما في شي بيطابق هالفلاتر';

  @override
  String get exploreNothingHere => 'ما في شي هون هلق';

  @override
  String get settingsGroupAccounts => 'الحسابات والشبكة';

  @override
  String get settingsLinkElsewhere => 'افتح هالرابط على موبايلك أو الكمبيوتر';

  @override
  String get settingsLinkNotOpened => 'ما قدرنا نفتح هالرابط';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'الحلقة $number';
  }

  @override
  String get titleEpisodeNoName => 'حلقة';

  @override
  String titleEpisodesInRange(String range) {
    return 'الحلقات $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'التقييم $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count دقيقة',
      many: '$count دقيقة',
      few: '$count دقايق',
      two: 'دقيقتين',
      one: 'دقيقة وحدة',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'باقي $count دقيقة',
      many: 'باقي $count دقيقة',
      few: 'باقي $count دقايق',
      two: 'باقي دقيقتين',
      one: 'باقي دقيقة وحدة',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player مو مثبت، لهيك اشتغل بالمشغل المدمج.';
  }

  @override
  String titlePlayerFailed(String player) {
    return 'ما قدر $player يفتح هالمصدر، لهيك اشتغل بالمشغل المدمج.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return 'يمكن $player ما يشغّل هالمصدر.';
  }

  @override
  String get sourcesRefresh => 'تحديث القائمة';

  @override
  String get sourcesDetails => 'التفاصيل';

  @override
  String get sourcesDetailsHide => 'إخفاء';

  @override
  String sourcesStatusAddons(int count) {
    return 'حالة الملحقات · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'أدوات استخراج Nuvio · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'الملحقات وأدوات الاستخراج · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'المعرّفات اللي جربناها: $ids';
  }

  @override
  String get sourcesCopy => 'نسخ';

  @override
  String get sourcesCopied => 'تم نسخ التشخيصات';

  @override
  String get sourcesWhy => 'ليش؟';

  @override
  String get sourcesNoLink => 'هالمصدر ما إلو رابط بيشتغل.';

  @override
  String sourcesOpenFailed(String name) {
    return 'ما قدرنا نفتح $name.';
  }

  @override
  String get seasonSpecials => 'حلقات خاصة';

  @override
  String get libraryNoticeRunning => 'عم يحمل';

  @override
  String get libraryNoticeFinished => 'محمل';

  @override
  String get libraryNoticeStopped => 'وقف التحميل. افتح SkyStream ليكمل.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'مشاهدة جماعية';

  @override
  String get partyStart => 'بلش مشاهدة جماعية';

  @override
  String get partyAbout =>
      'كل واحد بيشغّل الفيديو من إضافاته. بتشوفوا نفس اللحظة سوا، والإيقاف المؤقت والدردشة مشتركين بينكم.';

  @override
  String get partyCode => 'كود الانضمام';

  @override
  String get partyShare => 'مشاركة';

  @override
  String partyInvitation(String title, String code) {
    return 'خلينا نشوف $title سوا على SkyStream. افتح الإعدادات، واختار «الانضمام بكود»، واكتب $code.';
  }

  @override
  String get partyHere => 'الموجودين هلق';

  @override
  String get partyInvite => 'دعوة';

  @override
  String get partyChat => 'الدردشة';

  @override
  String partyYou(String name) {
    return '$name (أنت)';
  }

  @override
  String get partyGuest => 'ضيف';

  @override
  String get partyHost => 'المضيف';

  @override
  String get partyReady => 'المصدر جاهز';

  @override
  String get partyLooking => 'جاري البحث عن مصدر';

  @override
  String get partyNoSource => 'ما في مصدر';

  @override
  String get partyAway => 'غياب مؤقت';

  @override
  String get partyTogether => 'نبلش سوا';

  @override
  String get partyHostStarts => 'المضيف هو اللي بيبلش الفيلم.';

  @override
  String get partyComeBack => 'رجوع للفيلم';

  @override
  String get partyMissing =>
      'الفيلم مو موجود بأي إضافة من إضافاتك. اختار مصدر بنفسك، والفيلم بيمشي مع الباقيين بنفس اللحظة.';

  @override
  String get partyByHand =>
      'اختار مصدر، والفيلم بيمشي مع الباقيين بنفس اللحظة.';

  @override
  String get partyEveryone => 'السماح للكل بالإيقاف المؤقت';

  @override
  String get partyLeave => 'اطلع من المشاهدة';

  @override
  String get partyName => 'اسمك';

  @override
  String get partyJoin => 'الانضمام بكود';

  @override
  String get partyJoinLine => 'للمشاهدة سوا مع حدا بلش مشاهدة جماعية';

  @override
  String get partyJoinNow => 'انضمام';

  @override
  String get partyCodeWrong => 'الكود من تمن خانات، أحرف وأرقام.';

  @override
  String get partyConnecting => 'عم نتصل…';

  @override
  String get partyAgain => 'عم نرجع نتصل…';

  @override
  String get partyNotThere => 'ما في مشاهدة جماعية بهالكود. يمكن تكون خلصت.';

  @override
  String get partyFull => 'اكتمل العدد بهالمشاهدة الجماعية.';

  @override
  String get partyTooMany => 'صارت المحاولات كتيرة. جرب مرة تانية بعد ساعة.';

  @override
  String get partyClosed =>
      'المشاهدة الجماعية مو متاحة هلق. جرب مرة تانية بعدين.';

  @override
  String get partyOffline => 'ما قدرنا نوصل للمشاهدة الجماعية. تأكد من اتصالك.';

  @override
  String get partyOver => 'خلصت المشاهدة الجماعية.';

  @override
  String get partyMessage => 'رسالة';

  @override
  String get partySend => 'إرسال';

  @override
  String get partyNoMessages => 'لسه ما في رسائل';

  @override
  String partyPaused(String name) {
    return 'إيقاف مؤقت للكل: $name';
  }

  @override
  String get partyYouPaused => 'أنت وقّفت الفيديو مؤقتاً للكل';

  @override
  String partyWaitingFor(String name) {
    return 'بانتظار $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'بانتظار $count شخص',
      many: 'بانتظار $count شخص',
      few: 'بانتظار $count أشخاص',
      two: 'بانتظار شخصين',
      one: 'بانتظار شخص واحد',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count شخص هون',
      many: '$count شخص هون',
      few: '$count أشخاص هون',
      two: 'شخصين هون',
      one: 'شخص واحد هون',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'بس المضيف فيه يوقّف مؤقتاً';

  @override
  String get partyOnlyHostJumps => 'بس المضيف فيه يقدّم ويأخّر';

  @override
  String get partyOnlyHostPicks => 'بس المضيف فيه يختار شو بيشتغل';

  @override
  String get partyGoesOn => 'لساتك بالمشاهدة الجماعية.';

  @override
  String partySwitch(String title) {
    return 'التبديل لـ $title';
  }

  @override
  String get partyNoSwitch => 'ما فيك تختار فيلم تاني هلق.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'خيارات، الترجمة: $track';
  }

  @override
  String get playerSeekBar => 'شريط التقدم';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ساعة',
      many: '$count ساعة',
      few: '$count ساعات',
      two: 'ساعتين',
      one: 'ساعة وحدة',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count دقيقة',
      many: '$count دقيقة',
      few: '$count دقايق',
      two: 'دقيقتين',
      one: 'دقيقة وحدة',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ثانية',
      many: '$count ثانية',
      few: '$count ثواني',
      two: 'ثانيتين',
      one: 'ثانية وحدة',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time من $length';
  }

  @override
  String get playerShowControls => 'إظهار أزرار المشغل';

  @override
  String get playerNextEpisode => 'الحلقة التالية';

  @override
  String playerNextEpisodeIn(int count) {
    return 'الحلقة التالية بعد $count ث';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'بتبلش لحالها بعد $count ثانية';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'حنتخطى $count حلقة فلر',
      many: 'حنتخطى $count حلقة فلر',
      few: 'حنتخطى $count حلقات فلر',
      two: 'حنتخطى حلقات فلر: $count',
      one: 'حنتخطى حلقات فلر: $count',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'ما قدرنا نحفظ هالشي.';

  @override
  String get settingsPlayerLine => 'الحركات، التشغيل، الجودة، الأزرار';

  @override
  String get settingsPlayerGestures => 'حركات اللمس';

  @override
  String get settingsPlayerPlayback => 'التشغيل';

  @override
  String get settingsPlayerControls => 'الأزرار';

  @override
  String get settingsMaximumVolume => 'أعلى مستوى للصوت';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · أعلى من الأصل';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · بلا تضخيم';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'فوق 100% المشغل بيعلّي الصوت أكتر من الأصل. الأفلام اللي صوتها واطي بتعلى، واللي صوتها عالي يمكن يتشوّه صوتها.';

  @override
  String get settingsQualityFilter => 'وضع فلتر الجودة';

  @override
  String get settingsQualityFilterAll => 'عرض الكل (ترتيب بس)';

  @override
  String get settingsQualityFilterAllLine =>
      'المصادر بتترتب حسب تفضيل الجودة تبعك، وما بينخفى منها شي.';

  @override
  String get settingsQualityFilterHideBelow => 'إخفاء المصادر الأقل من التفضيل';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'بتبيّن بس المصادر اللي بجودتك المفضلة أو أعلى منها. وإذا ما في شي مناسب، بتبيّن كل المصادر.';

  @override
  String get settingsQualityFilterHideAbove =>
      'إخفاء المصادر الأعلى من التفضيل';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'بتبيّن بس المصادر اللي بجودتك المفضلة أو أقل منها (وضع توفير البيانات). وإذا ما في شي مناسب، بتبيّن كل المصادر.';

  @override
  String get settingsQualityFilterNote =>
      'تفضيل الجودة (Wi-Fi / الهاتف المحمول) هو الحد اللي بيمشي عليه هالفلتر.';

  @override
  String get settingsSubtitlesLine => 'الافتراضي، الحجم، اللون، الموضع';

  @override
  String get settingsSubtitlesAppearance => 'الشكل';

  @override
  String get settingsSubtitlesPreview => 'معاينة الترجمة';

  @override
  String get settingsNetworkLine => 'DNS عبر HTTPS، وكيل GitHub';

  @override
  String get settingsDnsLine =>
      'بيسأل عن عناوين المواقع باتصال مشفّر، بالتطبيق كله وبإضافاته.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · ما عم يرد، لهيك عم نستخدم DNS تبع جهازك';
  }

  @override
  String get settingsDnsAddressNeeded => 'حط رابط بيبلش بـ https';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host ما عم يرد.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host عم يرد، بس مو سيرفر DNS عبر HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host رافض يرد على هالتطبيق.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · بيحجب الإعلانات';
  }

  @override
  String get settingsSaveAnyway => 'حفظ على كل حال';

  @override
  String get libraryFolder => 'مكان التحميل';

  @override
  String get libraryFolderUsual => 'مجلد التحميلات على هالجهاز';

  @override
  String get libraryFolderOther => 'مجلد تاني';

  @override
  String get libraryFolderOtherHint => 'على بطاقة أو هارد أو محل تاني';

  @override
  String get libraryFolderNote =>
      'الفيديوهات بتنحفظ هونيك بمجلد اسمه Skystream. واللي حملته من قبل بيضل محله.';

  @override
  String get libraryFolderTrying => 'عم نتأكد إذا التطبيق بيقدر يحفظ هونيك…';

  @override
  String get libraryFolderFull => 'ما ضل مساحة بهالمجلد.';

  @override
  String get libraryFolderNotAllowed =>
      'مو مسموح للتطبيق يحفظ هونيك. فيك تغيّر هالشي من إعدادات جهازك.';

  @override
  String get libraryFolderUnwritable =>
      'التطبيق ما بيقدر يحفظ بهالمجلد. اختار مجلد تاني.';

  @override
  String get libraryFolderGone =>
      'ما قدرنا نوصل لهالمجلد. لسه الهارد أو البطاقة موصول؟';

  @override
  String get libraryFolderNoWindow => 'هالجهاز ما فيه طريقة لاختيار مجلد.';

  @override
  String get libraryParallel => 'التحميلات بنفس الوقت';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count كل مرة',
      many: '$count كل مرة',
      few: '$count كل مرة',
      two: 'اتنين كل مرة',
      one: 'واحد كل مرة',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'الاتصالات لكل تحميل';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count اتصال',
      many: '$count اتصال',
      few: '$count اتصالات',
      two: 'اتصالين',
      one: 'اتصال واحد',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'اتصالات أكتر ممكن تسرّع التحميل. وفي مواقع بتسمح باتصال واحد بس.';

  @override
  String get searchMoviesAndShows => 'أفلام ومسلسلات';

  @override
  String searchIn(String what) {
    return 'البحث بـ: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مزود',
      many: '$count مزود',
      few: '$count مزودين',
      two: 'مزودين اتنين',
      one: 'مزود واحد',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count رد',
      many: '$count رد',
      few: '$count ردود',
      two: 'ردين',
      one: 'رد واحد',
      zero: 'ما في ردود',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'وصلوا كل الردود',
      many: 'وصلوا كل الردود',
      few: 'وصلوا كل الردود',
      two: 'وصلوا الردين',
      one: 'وصل الرد',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'فشلوا $count',
      many: 'فشلوا $count',
      few: 'فشلوا $count',
      two: 'فشلوا اتنين',
      one: 'فشل واحد',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count طلب تحقق',
      many: '$count طلب تحقق',
      few: '$count طلبات تحقق',
      two: 'طلبين تحقق',
      one: 'طلب تحقق واحد',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'عم ندوّر…';

  @override
  String get searchOneSiteCheck => 'ناطرين تحقق الموقع';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نتيجة',
      many: '$count نتيجة',
      few: '$count نتائج',
      two: 'نتيجتين',
      one: 'نتيجة وحدة',
    );
    return '$_temp0 لهلق';
  }

  @override
  String get gridAddonGone => 'هالملحق معطل أو ما عاد مثبت';

  @override
  String get gridManageAddons => 'إدارة الملحقات';

  @override
  String get exploreSourceStremioFrom => 'كتالوجات من ملحقاتك';

  @override
  String get exploreStremio => 'استكشاف Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ملحق',
      many: '$count ملحق',
      few: '$count ملحقات',
      two: 'ملحقين',
      one: 'ملحق واحد',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count كتالوج',
      many: '$count كتالوج',
      few: '$count كتالوجات',
      two: 'كتالوجين',
      one: 'كتالوج واحد',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'لسه ولا واحد من ملحقاتك عنده مصادر. ثبّت ملحق عنده مصادر لتقدر تشغّل شي.';

  @override
  String get exploreNoAddons => 'لسه ما في ملحقات';

  @override
  String get exploreNoAddonsHint =>
      'ثبّت Cinemeta للكتالوجات، وبعدها ملحق عنده مصادر.';

  @override
  String get exploreNoCatalogs => 'ما في كتالوجات تتصفحها';

  @override
  String get exploreNoCatalogsHint =>
      'ولا واحد من ملحقاتك عنده كتالوج. بس Cinemeta عنده.';

  @override
  String get exploreCatalogsEmpty => 'كتالوجاتك فاضية هلق';

  @override
  String get exploreSearchNone => 'ما لقينا شي';

  @override
  String get exploreSearchNoneHint => 'جرب عنوان تاني، أو تأكد من الكتابة.';

  @override
  String homeCheckRunning(String site) {
    return 'عم نتحقق عند $site تلقائياً…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'هالمصدر ما فيه تقديم وتأخير. بيشتغل من الأول بس.';

  @override
  String get playerMinuteMissing => 'ناقص من هالفيديو جزء مدته دقيقة تقريباً.';

  @override
  String get playerSubtitlesNotLoaded => 'ما قدرنا نفتح هالترجمة.';

  @override
  String get playerAudioNotPlayable => 'ما قدرنا نشغّل هالمسار الصوتي.';

  @override
  String get playerReasonUndecodable => 'هالجهاز ما بيقدر يشغّل صيغة هالفيديو';

  @override
  String get settingsDefaultPlayerNote =>
      'لازم المشغل التاني يكون مثبت من قبل. واللي بتشوفه فيه ما بينضاف لسجلك.';

  @override
  String get settingsLinkQrCode => 'رمز QR لهالرابط';

  @override
  String get accountSubtitleServices => 'خدمات الترجمة';

  @override
  String get accountBuiltIn => 'بيشتغل بلا حساب';

  @override
  String get accountOwnKey => 'مفتاح API تبعك';

  @override
  String get accountKeySaved => 'مفتاح API محفوظ';

  @override
  String get accountNotSet => 'بدو إعداد';

  @override
  String accountSignedInAs(String name) {
    return 'تم تسجيل الدخول باسم $name';
  }

  @override
  String accountSetUp(String service) {
    return '$service صار جاهز.';
  }

  @override
  String get accountKeyOptional => 'مفتاح API (اختياري)';

  @override
  String get accountKeyNeeded => 'حط مفتاح API تبعك.';

  @override
  String get accountBothOrNeither =>
      'عبّي الاسم وكلمة المرور، أو خليهم فاضيين.';

  @override
  String get accountShowPassword => 'إظهار كلمة المرور';

  @override
  String get accountCreate => 'إنشاء حساب';

  @override
  String get accountGetKey => 'جيب مفتاحك';

  @override
  String get accountSubDlFetch =>
      'أو سجّل دخولك لنجيب المفتاح. كلمة مرورك ما بتنحفظ.';

  @override
  String accountKeyUnknown(String service) {
    return '$service ما بيعرف هالمفتاح. انسخه من حسابك مرة تانية.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service ما قبل هالاسم أو كلمة المرور.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'حساب $service هاد لسه ما فيه مفتاح. اعمل واحد من موقعه.';
  }

  @override
  String accountNoAnswer(String service) {
    return 'ما قدرنا نوصل لـ $service. تأكد من الاتصال.';
  }

  @override
  String accountPause(String service) {
    return '$service طالب ننطر شوي. جرب بعدين.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service طالب ننطر شوي. جرب مرة تانية بعد $minutes دقيقة.',
      many: '$service طالب ننطر شوي. جرب مرة تانية بعد $minutes دقيقة.',
      few: '$service طالب ننطر شوي. جرب مرة تانية بعد $minutes دقايق.',
      two: '$service طالب ننطر شوي. جرب مرة تانية بعد دقيقتين.',
      one: '$service طالب ننطر شوي. جرب مرة تانية بعد دقيقة.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service رد بصفحة ويب بدل البيانات. يمكن شبكتك أو صفحة بتتأكد إنك مو روبوت عم تمنع الرد. جرب شبكة تانية.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service رد بصفحة ويب بدل البيانات. يمكن شبكتك أو صفحة بتتأكد إنك مو روبوت عم تمنع الرد. جرب شبكة تانية، أو شغّل «DNS عبر HTTPS» من الإعدادات › الشبكة.';
  }

  @override
  String accountUnreadable(String service) {
    return 'SkyStream ما فهم رد $service.';
  }

  @override
  String get accountUnprotected =>
      'التخزين المحمي بهالكمبيوتر ما عم يقبل بيانات تسجيل الدخول من SkyStream. لهيك محفوظة بملف إعدادات التطبيق، وفي برامج تانية فيها تقراها هونيك.';

  @override
  String get settingsIntegrations => 'التكاملات والبيانات الوصفية';

  @override
  String get settingsIntegrationsLine => 'مفتاح TMDB، أزرار التخطي';

  @override
  String get settingsMetadata => 'البيانات الوصفية';

  @override
  String get settingsSkipping => 'أزرار التخطي';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine => 'بيلاقي مقدمة الأنمي ونهايته · تجريبي';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'بيلاقي مقدمة المسلسلات · تجريبي';

  @override
  String get accountTmdbKey => 'مفتاح TMDB API';

  @override
  String get accountTmdbNuvio => 'عم نستخدم مفتاح Nuvio';

  @override
  String get accountTmdbMissing =>
      'ما في مفتاح. «استكشاف» والملصقات بدهم واحد.';

  @override
  String get accountTmdbHelp =>
      'الأفلام والمسلسلات بـ «استكشاف» والملصقات والأوصاف بتيجي من TMDB. وفيك تعمل مفتاح خاص فيك ببلاش.';

  @override
  String get accountTmdbLongToken =>
      'هاد رمز الوصول الطويل تبع TMDB. انسخ مفتاح API الأقصر بداله.';

  @override
  String get accountTmdbEnter => 'حط مفتاح TMDB';

  @override
  String get accountNuvioTmdbKey => 'شيل مفتاح TMDB تبع Nuvio';

  @override
  String get accountNuvioTmdbKeyLine => 'محفوظ من قبل لإضافات Nuvio';

  @override
  String get accountNuvioTmdbRemove => 'تشيل مفتاح TMDB تبع Nuvio؟';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'بعدها إضافات Nuvio بتستخدم نفس مفتاح باقي التطبيق.';

  @override
  String accountSignInEnded(String service) {
    return 'خلص تسجيل دخولك لـ $service.';
  }

  @override
  String get accountSignInAgain =>
      'سجّل دخولك من جديد من الإعدادات › الحسابات.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'تتبع المشاهدة';

  @override
  String get accountSectionLine => 'الترجمة وتتبع المشاهدة وDebrid وغيرها';

  @override
  String get accountConnected => 'مربوط';

  @override
  String get accountNotConnected => 'مو مربوط';

  @override
  String get accountEnded => 'خلص تسجيل الدخول هاد. سجّل دخولك من جديد.';

  @override
  String get accountStuck =>
      'SkyStream ما قدر يقرا بيانات تسجيل الدخول هاي. جرب مرة تانية، أو سجّل دخولك من جديد.';

  @override
  String get accountStuckKeyring =>
      'SkyStream ما قدر يقرا بيانات تسجيل الدخول هاي. فك قفل حلقة المفاتيح، أو سجّل دخولك من جديد.';

  @override
  String accountConnect(String service) {
    return 'ربط $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'افتح صفحة $service واسمح لـ SkyStream هونيك. الكود بيتعبّى لحالو.';
  }

  @override
  String get accountCodeHelpScan => 'أو صوّر رمز QR بموبايلك.';

  @override
  String get accountCodeHelpTv =>
      'صوّر رمز QR بموبايلك، أو افتح الرابط على أي جهاز واكتب الكود. وبعدها اسمح لـ SkyStream هونيك.';

  @override
  String accountCodeOpen(String site) {
    return 'فتح $site';
  }

  @override
  String get accountCodeCopy => 'نسخ الكود';

  @override
  String get accountCodeAsking => 'عم نطلب كود…';

  @override
  String accountCodeWaiting(String service) {
    return 'ناطرين $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return 'ما قدرنا نوصل لـ $service. عم نجرب من جديد…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'ما فتح ولا متصفح. افتح $address على أي جهاز واكتب الكود.';
  }

  @override
  String get accountCodeExpired => 'خلصت مدة الكود.';

  @override
  String get accountCodeNew => 'جيب كود جديد';

  @override
  String accountDeclined(String service) {
    return 'رفضت السماح بصفحة $service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service عطى إذن قراءة بس، لهيك ما انبعت شي. اسمح لـ SkyStream بالكتابة كمان.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service ما بيقبل هالإصدار من SkyStream. يمكن التحديث يفيد.';
  }

  @override
  String get accountNotKept =>
      'هالجهاز ما قدر يحفظ بيانات تسجيل الدخول، لهيك ما صار الربط.';

  @override
  String get accountNoOwnBrowser => 'متصفح SkyStream المدمج ما قدر يشتغل.';

  @override
  String get accountNoOwnBrowserWindows =>
      'متصفح SkyStream المدمج ما قدر يشتغل. على Windows 10 بدو WebView2 Runtime من Microsoft.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'ما قدرنا نربط $service';
  }

  @override
  String accountIsConnected(String service) {
    return '$service صار مربوط.';
  }

  @override
  String get accountDisconnect => 'فك الربط';

  @override
  String accountDisconnectAsk(String service) {
    return 'فك ربط $service؟';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'اللي شفته بيضل عند $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'في $count مشاهدة لسه ما انبعتوا، وحيضيعوا.',
      many: 'في $count مشاهدة لسه ما انبعتوا، وحيضيعوا.',
      few: 'في $count مشاهدات لسه ما انبعتوا، وحيضيعوا.',
      two: 'في مشاهدتين لسه ما انبعتوا، وحيضيعوا.',
      one: 'في مشاهدة وحدة لسه ما انبعتت، وحتضيع.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'خلص تسجيل دخولك لـ $service';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream ما قدر يقرا بيانات دخولك لـ $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'سجّل دخولك من جديد لتكمل مزامنة اللي بتشوفه. وإذا فكيت الربط، اللي شفته بيضل عند $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'في $count مشاهدة لسه ما انبعتوا. إذا فكيت الربط بيضيعوا.',
      many: 'في $count مشاهدة لسه ما انبعتوا. إذا فكيت الربط بيضيعوا.',
      few: 'في $count مشاهدات لسه ما انبعتوا. إذا فكيت الربط بيضيعوا.',
      two: 'في مشاهدتين لسه ما انبعتوا. إذا فكيت الربط بيضيعوا.',
      one: 'في مشاهدة وحدة لسه ما انبعتت. إذا فكيت الربط بتضيع.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'تسجيل الدخول';

  @override
  String get playerTooHeavy => 'هالفيديو تقيل كتير على هالجهاز.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'هالفيديو تقيل كتير على هالجهاز. الأخف: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'الاتصال مو آمن، تأكد من التاريخ والوقت على جهازك';

  @override
  String get playerReasonLinkGone => 'الرابط ما عاد يشتغل';

  @override
  String get playerPanelSourceSoftware => 'فك التشفير البرمجي';

  @override
  String get playerPanelSourceChecked => 'نجح بتحقق الموقع';

  @override
  String get playerPanelAudioUnread => 'ما قدرنا نقرا مسارات الصوت';

  @override
  String get playerPanelAudioDelayKept => 'محفوظ لهالعنوان';

  @override
  String get playerPanelTrackForced => 'إجبارية';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'تعليق صوتي';

  @override
  String get playerPanelSubtitleFailed => 'ما فتح الملف · إعادة المحاولة';

  @override
  String get playerPanelSubtitleUnread => 'ما قدرنا نقرا الترجمة';

  @override
  String get playerPanelSubtitleNoEpisode => 'هالحلقة مو موجودة بالملف';

  @override
  String get playerPanelSubtitleNoPicker =>
      'ما في تطبيق على هالجهاز لاختيار الملفات';

  @override
  String get playerPanelSubtitleSecond => 'ترجمة تانية';

  @override
  String get playerSearchAllLanguages => 'كل اللغات';

  @override
  String get playerStyleStyled => 'الترجمات المنسّقة';

  @override
  String get playerStyleAsMade => 'متل ما انعملت';

  @override
  String get playerStyleMine => 'ستايلي أنا';

  @override
  String get playerStatsEngine => 'المحرك';

  @override
  String get playerStatsPicture => 'الصورة';

  @override
  String get playerStatsVideo => 'الفيديو';

  @override
  String get playerStatsHardware => 'عتادي';

  @override
  String get playerStatsSoftware => 'برمجي';

  @override
  String get playerStatsBuffer => 'التحميل المسبق';

  @override
  String get playerStatsDropped => 'الإطارات الضايعة';

  @override
  String get playerStatsRow => 'إحصائيات التشغيل';

  @override
  String get playerStatsRowLine =>
      'بتعرض فوق الفيلم فك التشفير ومعدل البت والتحميل المسبق والإطارات الضايعة';

  @override
  String get playerSeekPicturesRow => 'صور على شريط التقدم';

  @override
  String get playerSubtitleLanguageAuto =>
      'لغة التطبيق، أو الإنكليزي إذا ما كانت موجودة';

  @override
  String playerStartupTrying(String source) {
    return 'عم نجرب $source';
  }

  @override
  String get playerStartupChecking => 'عم نفحص المصادر…';

  @override
  String get playerStartupHeld => 'اختار مصدر';

  @override
  String get playerStartupChooseFile => 'اختار ملف';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ملف',
      many: '$count ملف',
      few: '$count ملفات',
      two: 'ملفين',
      one: 'ملف واحد',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'إعادة المحاولة';

  @override
  String get playerStartupElsewhere => 'فتح بمشغل تاني';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'فتح بـ $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player ما بيقدر يبعت $headers، ويمكن هالمصدر بدو ياهم.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player بيبلش من الأول.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player مو موجود على هالجهاز.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player ما فتح الرابط.';
  }

  @override
  String get nuvioSearchForStreams => 'دوّر على مصادر';

  @override
  String get stremioSearchAddons => 'دوّر بملحقات Stremio';

  @override
  String sourcesDebridSending(String service) {
    return 'عم نبعت رابط magnet لـ $service…';
  }

  @override
  String get sourcesDebridReading => 'عم نقرا محتوى التورنت…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: عم يجهّز…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: عم يحمل $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'عم نجهّز الرابط المباشر…';

  @override
  String get titleForgetFailed => 'ما قدرنا نحذف هالعنوان من السجل';

  @override
  String get titleStillLoading =>
      'لسه عم نجيبه. هالعنوان عم ياخد وقت أكتر من العادة.';

  @override
  String get titleOpening => 'عم يفتح…';

  @override
  String get titleBookmarked => 'انضاف';

  @override
  String get titleNameCopied => 'تم النسخ للحافظة';

  @override
  String titleRuntimeShort(int count) {
    return '$count د';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours س';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours س $minutes د';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'الحلقة $number من الموسم $season';
  }

  @override
  String get titleNextEpisode => 'الحلقة التالية';

  @override
  String titleAirsIn(String episode) {
    return '$episode بتتعرض بعد';
  }

  @override
  String get titleAiringNow => 'عم تتعرض هلق';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days يوم',
      many: '$days يوم',
      few: '$days أيام',
      two: 'يومين',
      one: 'يوم واحد',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours س';
  }

  @override
  String get titleSortAscending => 'ترتيب الحلقات، تصاعدي';

  @override
  String get titleSortDescending => 'ترتيب الحلقات، تنازلي';

  @override
  String titleSpokenRange(int from, int to) {
    return 'الحلقات من $from لـ $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes، تغيير النطاق';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label الحلقة الخاصة $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'الحلقة الخاصة $episode';
  }

  @override
  String get titleMarkWatched => 'علّم إني شفتها';

  @override
  String get titleMarkUnwatched => 'علّم إني ما شفتها';

  @override
  String get titleMarkUpTo => 'علّم إني شفت هالحلقة واللي قبلها';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'علّمنا على $countString حلقة إنك شفتهم',
      many: 'علّمنا على $countString حلقة إنك شفتهم',
      few: 'علّمنا على $countString حلقات إنك شفتهم',
      two: 'علّمنا على حلقتين إنك شفتهم',
      one: 'علّمنا على حلقة وحدة إنك شفتها',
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
      other: 'علّمنا على $countString حلقة إنك ما شفتهم',
      many: 'علّمنا على $countString حلقة إنك ما شفتهم',
      few: 'علّمنا على $countString حلقات إنك ما شفتهم',
      two: 'علّمنا على حلقتين إنك ما شفتهم',
      one: 'علّمنا على حلقة وحدة إنك ما شفتها',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'تراجع: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. زر التراجع فوق الحلقات.';
  }

  @override
  String get titleMarksUndone => 'تم التراجع';

  @override
  String get titleUndoFailed => 'ما قدرنا نتراجع. جرب مرة تانية.';

  @override
  String titleMarkNoSeason(String season) {
    return 'ما قدرنا نجيب $season. ما علّمنا على ولا حلقة.';
  }

  @override
  String get titleMarksNotSaved => 'ما قدرنا نحفظ. ما علّمنا على ولا حلقة.';

  @override
  String titleLoadingSeason(String season) {
    return 'عم نجيب $season…';
  }

  @override
  String get titleSelectEpisodes => 'اختيار الحلقات';

  @override
  String get titleSelectThis => 'اختيار';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'المختار: $countString';
  }

  @override
  String get titleSelectAll => 'اختار الكل';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'الكل $countString';
  }

  @override
  String get titleSelectSeasons => 'كل المواسم';

  @override
  String get titleStopSelecting => 'إنهاء الاختيار';

  @override
  String get titleUnwatched => 'ما تمت المشاهدة';

  @override
  String titleSelectNoSeason(String season) {
    return 'ما قدرنا نجيب $season. ما اخترنا شي زيادة.';
  }

  @override
  String get titleFiller => 'فلر';

  @override
  String get titleRecap => 'حلقة تلخيصية';

  @override
  String get titleSkipFiller => 'تخطي حلقات الفلر';

  @override
  String get titleSkipFillerLine => 'حلقات الفلر والملخصات';

  @override
  String get titleCast => 'الممثلين';

  @override
  String titleCastVoice(String name) {
    return 'بصوت $name';
  }

  @override
  String get titleTrailers => 'التريلرات والمزيد';

  @override
  String get titleTrailer => 'تريلر';

  @override
  String titleTrailerNumber(int number) {
    return 'التريلر $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked مزود',
      many: '$asked مزود',
      few: '$asked مزودين',
      two: 'مزودين اتنين',
      one: 'مزود واحد',
    );
    return '$having من $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'دوّرنا عند $count مزود',
      many: 'دوّرنا عند $count مزود',
      few: 'دوّرنا عند $count مزودين',
      two: 'دوّرنا عند مزودين اتنين',
      one: 'دوّرنا عند مزود واحد',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مزود ما ردوا',
      many: '$count مزود ما ردوا',
      few: '$count مزودين ما ردوا',
      two: 'مزودين اتنين ما ردوا',
      one: 'مزود واحد ما رد',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'عم ندوّر عند مزودينك';

  @override
  String get titleMoreLikeThis => 'عناوين بتشبهه';

  @override
  String get nuvioChooseEpisode => 'اختار حلقة';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count أداة استخراج',
      many: '$count أداة استخراج',
      few: '$count أدوات استخراج',
      two: 'أداتين استخراج',
      one: 'أداة استخراج وحدة',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'دوّر بالملحقات: م$season ح$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ملحق',
      many: '$count ملحق',
      few: '$count ملحقات',
      two: 'ملحقين',
      one: 'ملحق واحد',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مصدر',
      many: '$count مصدر',
      few: '$count مصادر',
      two: 'مصدرين',
      one: 'مصدر واحد',
    );
    return '$_temp0، وما فينا نحفظ $others غيرهم';
  }

  @override
  String get titleTorrentsStay => 'التورنت بيشتغل بالمشغل المدمج على هالجهاز.';

  @override
  String titleTorrentRefused(String player) {
    return 'النظام ما سمح لـ SkyStream يشتغل بالخلفية مع $player، لهيك فتح بالمشغل المدمج.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'بهالتورنت في كذا فيديو، و$player ما بيقدر يسألك أي واحد بدك، لهيك فتح بالمشغل المدمج.';
  }

  @override
  String get sourcesByHand => 'بحث يدوي';

  @override
  String get sourcesByHandHelp =>
      'اكتب عنوان أو معرّف TMDB. منرجع ندوّر بأدوات استخراج Nuvio بس.';

  @override
  String get sourcesByHandField => 'العنوان أو معرّف TMDB';

  @override
  String get sourcesByHandNeedsKey =>
      'بلا مفتاح TMDB بيمشي المعرّف بس، متل tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'معرّف IMDb بدو مفتاح TMDB. معرّف TMDB بيمشي بلاه.';

  @override
  String get sourcesByHandIsFilm => 'هالرابط لفيلم، وهاد مسلسل.';

  @override
  String get sourcesByHandIsSeries => 'هالرابط لمسلسل، وهاد فيلم.';

  @override
  String get sourcesByHandFailed =>
      'ما قدرنا نوصل لـ TMDB. بس المعرّف بيمشي عادي.';

  @override
  String sourcesByHandId(String id) {
    return 'معرّف TMDB $id';
  }

  @override
  String get sourcesByHandReset => 'تصفير';

  @override
  String sourcesSearchingFor(String title) {
    return 'عم ندوّر على: $title';
  }

  @override
  String get titleFindStreams => 'عرض المصادر';

  @override
  String get titleDirectLinks => 'مصادر أكتر';

  @override
  String get titleDirectFromScrapers => 'مصادر حسب معرّف TMDB، الأحسن بالأول.';

  @override
  String get titleDirectFromAddons => 'من ملحقاتك، الأحسن بالأول.';

  @override
  String get titleDirectFromBoth => 'من ملحقاتك وأدواتك، الأحسن بالأول.';

  @override
  String get titleStreamsFromAddons => 'مصادر من ملحقاتك الشغالة';

  @override
  String get titleNoAddonHasIt => 'ولا واحد من ملحقاتك عنده مصادر لهالعنوان.';

  @override
  String get titleNoDirectNotLinked =>
      'هالأنمي مو مربوط بـ TMDB، لهيك ما فينا نلاقي مصادر أكتر.';

  @override
  String get titleNoDirectNeedsKey =>
      'ما في مفتاح TMDB بالتطبيق، لهيك ما فينا نلاقي مصادر أكتر.';

  @override
  String get titleNoDirectKeyRefused =>
      'رفض TMDB المفتاح، لهيك ما فينا نلاقي مصادر أكتر.';

  @override
  String get titleNoDirectUnreachable =>
      'ما قدرنا نوصل لـ TMDB، لهيك ما فينا نلاقي مصادر أكتر.';

  @override
  String get titleDetailRelease => 'تاريخ العرض';

  @override
  String get titleDetailAwards => 'الجوائز';

  @override
  String get titleDetailAddon => 'الملحق';

  @override
  String get titleDetailImdbId => 'معرّف IMDb';

  @override
  String get titleStatusRumored => 'إشاعة';

  @override
  String get titleStatusPlanned => 'مخطط له';

  @override
  String get titleStatusInProduction => 'قيد الإنتاج';

  @override
  String get titleStatusPostProduction => 'ما بعد الإنتاج';

  @override
  String get titleStatusReleased => 'صدر';

  @override
  String get titleStatusReturning => 'مسلسل مستمر';

  @override
  String get titleStatusEnded => 'خلص';

  @override
  String get titleStatusPilot => 'حلقة تجريبية';

  @override
  String get titleStatusNotReleased => 'لسه ما صدر';

  @override
  String get titleStatusOnHiatus => 'موقف مؤقتاً';

  @override
  String titleCreditDirector(String names) {
    return 'المخرج: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'المؤلف: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'الكاتب: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names و$count غيرهم',
      many: '$names و$count غيرهم',
      few: '$names و$count غيرهم',
      two: '$names واتنين غيرهم',
      one: '$names وواحد غيرهم',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'التحميل بالانتظار';

  @override
  String get downloadIsStarting => 'عم يبلش التحميل';

  @override
  String downloadIsRunning(String percent) {
    return 'عم يحمل $percent';
  }

  @override
  String get downloadIsPaused => 'التحميل موقف';

  @override
  String get downloadIsWaiting => 'التحميل ناطر';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString بالمية';
  }

  @override
  String get titleDetailWriter => 'الكاتب';

  @override
  String get titleProduction => 'الإنتاج';

  @override
  String titleTagline(String tagline) {
    return '«$tagline»';
  }

  @override
  String get titleSelectSource => 'اختار المصدر';

  @override
  String get titleDownloadChecking => 'عم نفحص…';

  @override
  String get titleDownloadSizeUnknown => 'الحجم غير معروف';

  @override
  String get titleDownloadToUsual => 'حينحفظ بمجلد التحميلات';

  @override
  String titleDownloadToFolder(String folder) {
    return 'حينحفظ بـ $folder';
  }

  @override
  String get titleDownloadToApp => 'حينحفظ بملفات SkyStream الخاصة';

  @override
  String get titleDownloadNone => 'ما فينا نحفظ ولا واحد من هالمصادر.';

  @override
  String get titleDownloadBegun => 'بلش التحميل';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'وبعدها $countString حلقة كمان، كل وحدة من مصدر متل هاد',
      many: 'وبعدها $countString حلقة كمان، كل وحدة من مصدر متل هاد',
      few: 'وبعدها $countString حلقات كمان، كل وحدة من مصدر متل هاد',
      two: 'وبعدها حلقتين كمان، كل وحدة من مصدر متل هاد',
      one: 'وبعدها حلقة وحدة كمان، من مصدر متل هاد',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'الأولى من $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'عم نحمل $countString حلقة',
      many: 'عم نحمل $countString حلقة',
      few: 'عم نحمل $countString حلقات',
      two: 'عم نحمل حلقتين',
      one: 'عم نحمل حلقة وحدة',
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

    return 'انضاف لتحميلاتك بس $countString من أصل $totalString من الحلقات.';
  }

  @override
  String get titleDownloadOpenSettings => 'إعدادات الجهاز';

  @override
  String get titleNoEpisodesNotLinked =>
      'هالأنمي مو مربوط بـ TMDB، لهيك ما فينا نعرض حلقاته.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'ما في مفتاح TMDB بالتطبيق، لهيك ما فينا نعرض الحلقات.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'رفض TMDB المفتاح، لهيك ما فينا نعرض الحلقات.';

  @override
  String get titleNoEpisodesUnreachable =>
      'ما قدرنا نوصل لـ TMDB، لهيك ما فينا نعرض الحلقات.';

  @override
  String get titleCopyOutOfReach =>
      'ما قدرنا نوصل للنسخة المحملة. البطاقة أو الهارد موصول؟';

  @override
  String get titleSelectEpisode => 'اختار الحلقة';

  @override
  String get playerReasonLinkNotRenewed => 'خلصت مدة الرابط وما قدرنا نجدده';

  @override
  String get extFilesMissing => 'الملفات مو موجودة';

  @override
  String get extFaultEmpty => 'حط رابط أو كود';

  @override
  String get extFaultEmptyAddress => 'حط رابط';

  @override
  String get extFaultBadAddress => 'هاد لا رابط ويب ولا كود';

  @override
  String get extFaultNoAddress => 'هاد مو رابط ويب';

  @override
  String get extFaultUnknownCode => 'ما في مستودع بهالكود. تأكد من كتابته.';

  @override
  String get extFaultCodeServiceBusy =>
      'الخدمة اللي بتعرف الأكواد مشغولة. جرب مرة تانية بعد دقيقة، أو حط رابط المستودع نفسه.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'هالرابط بيفتح صفحة ويب. رابط الملحق نفسه بيوصل لملف، وغالباً بيكون manifest.json.',
      'other': 'هالرابط بيفتح صفحة ويب. رابط المستودع نفسه بيوصل لملف، وغالباً بيكون بصيغة JSON (.json).',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'في ملف بهالرابط، بس مو ملحق',
      'other': 'في ملف بهالرابط، بس مو مستودع',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken => 'الملف خربان وما بينقرا. بس صاحبه فيه يصلّحه.';

  @override
  String get extFaultChangedKind =>
      'اللي بهالرابط ما عاد متل قبل. شيله، وبعدها ضيفه من جديد.';

  @override
  String get extFollowAgain =>
      'هالرابط صار فيه مستودع واحد، مو قائمة مستودعات. وقّف متابعته وبعدين ضيفه من جديد.';

  @override
  String get extFaultEmptyList => 'ما فيه شي يتثبّت';

  @override
  String extFaultTooMany(String count) {
    return 'فيه أكتر من اللي بيقدر هالتطبيق يقراه ($count بالكتير)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'ما لقينا $host. تأكد من الاتصال ومن الرابط.',
      'other': 'ما لقينا هالرابط. تأكد منه ومن الاتصال.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'ما قدرنا نتصل بـ $host. تأكد من الاتصال، أو جرب بعدين.',
      'other': 'ما قدرنا نتصل. تأكد من الاتصال، أو جرب بعدين.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host عم يتأخر كتير بالرد. جرب مرة تانية بعدين.',
      'other': 'الرد عم يتأخر كتير. جرب مرة تانية بعدين.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'الاتصال بـ $host مو آمن. تأكد من التاريخ والوقت على جهازك.',
      'other': 'الاتصال مو آمن. تأكد من التاريخ والوقت على جهازك.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason إذا GitHub محجوب عندك، شغّل «وكيل GitHub».';
  }

  @override
  String get extFaultNotFound => 'ما في شي بهالرابط';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host رافض يرد على هالتطبيق',
      'other': 'الموقع رافض يرد على هالتطبيق',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host طالب ننطر شوي. جرب مرة تانية بعد كم دقيقة.',
      'other': 'الموقع طالب ننطر شوي. جرب مرة تانية بعد كم دقيقة.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host عنده مشكلة هلق (الخطأ $number). جرب بعدين.',
      'other': 'السيرفر عنده مشكلة هلق (الخطأ $number). جرب بعدين.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'الحجم أكبر من المسموح ($size بالكتير)';
  }

  @override
  String get extFaultNoRoom =>
      'مستودعاتك كلها سوا أكبر من المسموح. أول شي احذف واحد.';

  @override
  String get extFaultBadDownload => 'الملف المحمل خربان';

  @override
  String get extFaultWrongPlugin =>
      'الملف المحمل إضافة تانية غير اللي بالقائمة، لهيك ما تثبّتت';

  @override
  String get extFaultNameClash => 'في إضافة مثبتة بنفس اسم المجلد';

  @override
  String get extFaultReservedName =>
      'الاسم محجوز لهالتطبيق، لهيك التثبيت مو ممكن';

  @override
  String get extFaultNoSpace => 'ما ضل مساحة على هالجهاز';

  @override
  String get extFaultMemory =>
      'لازم ذاكرة RAM أكتر من اللي بيقدر هالجهاز يعطيه';

  @override
  String get extFaultHung =>
      'وقف الرد مرتين. حنجرب من جديد لما يشتغل التطبيق المرة الجاية.';

  @override
  String get extFaultLoadFailed => 'فشل التشغيل';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'فشل التشغيل: $words';
  }

  @override
  String get playerPipRowOn =>
      'الفيديو بيكمل كمان بنافذة صغيرة لما تطلع من التطبيق';

  @override
  String get playerPictureInPicture => 'صورة داخل صورة';

  @override
  String get playerInPictureInPicture => 'عم يشتغل كصورة داخل صورة';

  @override
  String get playerBringPictureBack => 'رجّع الصورة لهون';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'باقي $time من $length';
  }

  @override
  String get playerShowTimeLeft => 'إظهار الوقت الباقي';

  @override
  String get playerShowTimePlayed => 'إظهار الوقت يلي مضى';

  @override
  String get playerAutoplayNextTitle => 'تشغيل الحلقة التالية';

  @override
  String get playerAutoplayNextOn =>
      'الحلقة التالية بتبلش لحالها لما تخلص الحالية';

  @override
  String get playerAutoplayNextOff =>
      'الحلقة التالية بتنعرض عليك، وما بتبلش لحالها';

  @override
  String get settingsSkipFillerLine => 'بيتخطى حلقات الفلر والملخصات بالأنمي';

  @override
  String get playerBufferLength => 'مدة التحميل المسبق';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'لحد $minutes د';
  }

  @override
  String get playerBufferLengthNote =>
      'التحميل المسبق الأطول بيتحمّل الاتصال اللي بيقطع وبيرجع. بس ذاكرة RAM إلها حد: كل ما كانت الصورة أحسن، بتساع دقايق أقل.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'لحد $minutes د، وفيديوهات HLS لحد 2 د';
  }

  @override
  String get playerDecoder => 'فك التشفير';

  @override
  String get playerDecoderAutoLine => 'اللي بيناسب هالجهاز';

  @override
  String get playerDecoderDeviceFirst => 'الجهاز أول';

  @override
  String get playerDecoderDeviceFirstLine =>
      'التطبيق بيفك تشفير اللي ما بيقدر عليه الجهاز';

  @override
  String get playerDecoderAppFirst => 'التطبيق أول';

  @override
  String get playerDecoderAppFirstLine =>
      'جربه إذا الصورة خربانة. بيصرف طاقة أكتر';

  @override
  String get playerDecoderDeviceOnly => 'الجهاز بس';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'اللي ما بيقدر الجهاز يفك تشفيره ما بيشتغل';

  @override
  String get playerDecoderAppSound => 'الصورة من الجهاز، والصوت من التطبيق';

  @override
  String get playerDecoderAppSoundLine => 'جربه إذا الصوت مو موجود أو عم يقطّع';

  @override
  String get playerDecoderDeviceSound =>
      'الصورة من الجهاز، والصوت من الجهاز أول';

  @override
  String get playerDecoderDeviceSoundLine =>
      'التطبيق بيفك تشفير بس الصوت اللي ما بيقدر عليه الجهاز';

  @override
  String get playerDecoderSwitchOn =>
      'كرت الشاشة بيفك تشفير الفيديو، وهالشي بيوفّر طاقة';

  @override
  String get playerDecoderSwitchOff =>
      'المعالج بيفك تشفير الفيديو. ممكن يفيد إذا الصورة خربانة';

  @override
  String get playerNightMode => 'الوضع الليلي للصوت';

  @override
  String get playerNightModeLine =>
      'بيعلّي الأصوات الواطية وبيوطّي صوت المشاهد العالية';

  @override
  String get playerNightModeNotHls =>
      'بيعلّي الأصوات الواطية وبيوطّي صوت المشاهد العالية، بس مو بفيديوهات HLS';

  @override
  String get playerPassthrough => 'تمرير الصوت';

  @override
  String get playerPassthroughAutoLine =>
      'الصوت الأصلي، متل Dolby، بيوصل للتلفزيون أو الريسيفر إذا كان بيقدر يشغّله';

  @override
  String get playerPassthroughOffLine =>
      'هالجهاز بيفك تشفير الصوت. جربه إذا ما عم تسمع شي';

  @override
  String get playerPassthroughNightMode =>
      'ما منستخدمه والوضع الليلي للصوت شغال';

  @override
  String get playerPassthroughAppSound =>
      'ما منستخدمه لما التطبيق يفك تشفير الصوت';

  @override
  String get playerAdvanced => 'خيارات متقدمة';

  @override
  String get playerToneMapping => 'تحويل ألوان HDR';

  @override
  String get playerToneMappingNote =>
      'كيف بيطلع فيديو HDR على شاشة بلا HDR. جرب نوع تاني إذا كانت الأفلام غامقة كتير أو باهتة كتير.';

  @override
  String get playerDeinterlace => 'إزالة التشابك';

  @override
  String get playerDeinterlaceNote =>
      'بتشيل الخطوط الرفيعة اللي بتبيّن بتسجيلات التلفزيون لما يتحرك شي.';

  @override
  String get playerBackgroundAudio => 'كمل التشغيل بالخلفية';

  @override
  String get playerBackgroundAudioLine =>
      'بتضل تسمع الفيديو لما تفتح تطبيق تاني أو تطفي الشاشة';

  @override
  String get settingsCrashNotice => 'تسكّر SkyStream فجأة.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'لحفظ تقرير: $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'مشاركة التقرير';

  @override
  String get settingsCrashNoticeSave => 'حفظ التقرير…';

  @override
  String get settingsResetAlso =>
      'بيضل كل شي حملته، وبتضل بيانات تسجيل دخولك لخدمات تتبع المشاهدة ولخدمة debrid. وبتنشال من التطبيق حسابات الترجمة ومفاتيح API تبعك.';

  @override
  String get settingsResetConfirm => 'تصفير';

  @override
  String get settingsResetClearing => 'عم نمسح…';

  @override
  String get settingsResetDone => 'تم مسح الإعدادات والإشارات والسجل.';

  @override
  String get settingsResetRefused => 'ما قدرنا نصفّر. ما تغيّر شي.';

  @override
  String get settingsResetNeedsRoom => 'يمكن بدها شوية مساحة فاضية.';

  @override
  String get settingsResetPartly => 'ما انمسح كل شي.';

  @override
  String get settingsResetAgain =>
      'عيد تشغيل SkyStream وجرب مرة تانية. يمكن بدها شوية مساحة فاضية.';

  @override
  String get settingsFactoryStays =>
      'التحميلات اللي خلصت بتضل على هالجهاز، بس SkyStream ما عاد يعرضها. والتطبيق بيسكّر لما يخلص الحذف. افتح SkyStream من جديد لتبلش من الصفر.';

  @override
  String get settingsFactorySure => 'فهمت إنه ما فيني أرجع عن هالشي';

  @override
  String get settingsFactoryStopped =>
      'وقفت إعادة الضبط. يمكن التحميلات اللي ما خلصت انحذفت، وكل شي تاني ضل متل ما كان. فضّي شوية مساحة وجرب مرة تانية.';

  @override
  String get settingsFactoryDownloads =>
      'ما قدرنا نحذف التحميلات اللي ما خلصت.';

  @override
  String get settingsFactoryDownloadsOff =>
      'التحميلات بترجع تشتغل بعد ما تعيد تشغيل SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'ما قدرنا نحذف بيانات تسجيل دخولك: مخزن كلمات المرور بالنظام مقفول أو ما عم يرد.';

  @override
  String get settingsFactoryRest => 'حذف الباقي';

  @override
  String get settingsFactoryRefused =>
      'ما سمح Android لـ SkyStream يحذف بياناته. احذفها من صفحة التطبيق بإعدادات Android: مساحة التخزين، وبعدها محو البيانات.';

  @override
  String get settingsFactoryOpenSettings => 'إعدادات Android';

  @override
  String get settingsFactoryDone =>
      'تم. افتح SkyStream من جديد لتبلش من الصفر.';

  @override
  String get settingsFactoryUnfinished =>
      'لسه ما قدر SkyStream يحذف كل شي. يمكن في تطبيق تاني فاتح ملف منهم.';

  @override
  String get settingsResetOnly => 'تصفير الإعدادات';

  @override
  String get settingsResetOnlyLine =>
      'إعداداتك بترجع للافتراضي، وبيانات تسجيل الدخول المحفوظة معها بتنحذف. وكل شي تاني بيضل.';

  @override
  String get settingsSearch => 'بحث بالإعدادات';

  @override
  String get settingsLogs => 'السجلات';

  @override
  String get settingsLogsNote =>
      'شو عمل التطبيق مؤخراً، الأحدث بالأول. وهالشي بيكون بالتقرير كمان، مع آخر الأعطال ونوع الجهاز. يمكن يكون فيه عناوين ومواقع وأسماء مجلدات، بس كلمات المرور والمفاتيح منشيلها منه.';

  @override
  String get settingsLogsEmpty => 'لسه ما في سجلات.';

  @override
  String get settingsReportSaveAs => 'حفظ…';

  @override
  String get settingsReportSave => 'حفظ التقرير';

  @override
  String get settingsReportSaveLine => 'كملف نصي بـ Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'انحفظ باسم $file';
  }

  @override
  String get settingsReportFailed => 'ما قدرنا نكتب التقرير.';

  @override
  String get settingsReportNotAllowed =>
      'مو مسموح لـ SkyStream يكتب ملفات هون. اسمح بهالشي من إعدادات الجهاز.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ترخيص',
      many: '$count ترخيص',
      few: '$count تراخيص',
      two: 'ترخيصين',
      one: 'ترخيص واحد',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'معمول بـ Flutter';

  @override
  String get settingsLicencesUnread => 'ما قدرنا نقرا التراخيص.';

  @override
  String get settingsStorage => 'التخزين والتصفير';

  @override
  String get settingsCacheNotCleared => 'ما قدرنا نمسح جزء من الكاش.';

  @override
  String updateYouHave(String version) {
    return 'عندك الإصدار $version';
  }

  @override
  String get updateWhatsNew => 'شو الجديد';

  @override
  String get updateHide => 'إخفاء';

  @override
  String get updateHideLine => 'زر الرجوع بيخفي هالشي. والتحميل بيكمل.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version جاهز للتثبيت.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'ثبّته من $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'لسه مو مسموح لـ SkyStream يثبّت تطبيقات. اسمح بهالشي، وبعدها جرب مرة تانية.';

  @override
  String get updateNotOpened => 'ما فتح برنامج التثبيت. جرب مرة تانية.';

  @override
  String get updateGone => 'الملف المحمل ما عاد موجود. حمله من جديد.';

  @override
  String get updateStopped => 'وقف التحميل. جرب مرة تانية.';

  @override
  String get updateNoNetwork => 'ما قدرنا نحمل التحديث: ما في نت.';

  @override
  String get updateDamaged => 'وصل الملف خربان. جرب مرة تانية.';

  @override
  String updateNoRoom(String size) {
    return 'ما في مساحة كافية: التحديث بدو $size.';
  }

  @override
  String get updateNoFile => 'هالإصدار ما فيه ملف لجهازك.';

  @override
  String get updateOpenPage => 'فتح صفحة الإصدار';

  @override
  String updateUpToDate(String when) {
    return 'محدّث · آخر فحص: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'صار في SkyStream $version';
  }

  @override
  String updateComing(String percent) {
    return 'عم يحمل · $percent';
  }

  @override
  String get updateReadyLine => 'جاهز للتثبيت';

  @override
  String get updateChecking => 'عم نفحص…';

  @override
  String get updateNeverChecked => 'لسه ما انفحص';

  @override
  String get updateCheckNoNetwork => 'ما قدرنا نفحص: ما في نت';

  @override
  String get updateCheckNoAnswer => 'ما قدرنا نفحص: GitHub ما رد';

  @override
  String get updateCheckTooMany =>
      'ما قدرنا نفحص: الطلبات كتيرة. جرب مرة تانية بعدين.';

  @override
  String get updateCheckUnread => 'ما قدرنا نفحص: ما فهمنا رد GitHub';

  @override
  String get providersAllOff => 'مزودينك معطلين';

  @override
  String get providersAllOffBody => 'شغّل واحد من «الإضافات».';

  @override
  String get playerKeepRunningChannel => 'التورنت بمشغل تاني';

  @override
  String get playerKeepRunningTitle => 'بيضل SkyStream شغال';

  @override
  String get playerKeepRunningText =>
      'فيديو المشغل التاني عم يجي من هون. زر «وقّف» بيوقفه هونيك كمان.';

  @override
  String get playerKeepRunningStop => 'وقّف';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'هاد ملحق $system. ضيفه من «$page».',
      'other': 'هاد مستودع $system. ضيفه من «$page».',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'عم نفحص…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'عم نفحص $done من $total مستودع…',
      many: 'عم نفحص $done من $total مستودع…',
      few: 'عم نفحص $done من $total مستودعات…',
      two: 'عم نفحص $done من مستودعين…',
      one: 'عم نفحص مستودع واحد…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'عم نحدّث $count مزود…',
      many: 'عم نحدّث $count مزود…',
      few: 'عم نحدّث $count مزودين…',
      two: 'عم نحدّث مزودين اتنين…',
      one: 'عم نحدّث مزود واحد…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'ما في نت · اللي مثبّت بيشتغل';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count شي بدهم انتباهك',
      many: '$count شي بدهم انتباهك',
      few: '$count أشيا بدهم انتباهك',
      two: 'شيين بدهم انتباهك',
      one: 'شي واحد بدو انتباهك',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'ما قدرنا نفحص $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ما قدرنا نفحص $count مستودع',
      many: 'ما قدرنا نفحص $count مستودع',
      few: 'ما قدرنا نفحص $count مستودعات',
      two: 'ما قدرنا نفحص مستودعين',
      one: 'ما قدرنا نفحص مستودع واحد',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return 'تم تحديث $count';
  }

  @override
  String get extHubUpToDate => 'محدّث';

  @override
  String get extHubAutomatic => 'المزودين بيتحدثوا تلقائياً';

  @override
  String get extNotChecked => 'لسه ما انفحص';

  @override
  String extChecked(String when) {
    return 'انفحص $when';
  }

  @override
  String get extAgoNow => 'هلق';

  @override
  String extAgoMinutes(int count) {
    return 'قبل $count د';
  }

  @override
  String extAgoHours(int count) {
    return 'قبل $count س';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'قبل $count يوم',
      many: 'قبل $count يوم',
      few: 'قبل $count أيام',
      two: 'قبل يومين',
      one: 'قبل يوم',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'عم نثبّت…';

  @override
  String extRowUpdatingTo(String version) {
    return 'عم نحدّث لـ $version…';
  }

  @override
  String get extRowUpdating => 'عم نحدّث…';

  @override
  String get extRowRemoving => 'عم نحذف…';

  @override
  String get extRowLoading => 'عم يحمل…';

  @override
  String get extRowInstallFailed => 'فشل التثبيت';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'فشل التحديث لـ $version';
  }

  @override
  String get extRowUpdateFailed => 'فشل التحديث';

  @override
  String get extRowRemoveFailed => 'فشل الحذف';

  @override
  String extRowUpdatedTo(String version) {
    return 'تم التحديث لـ $version';
  }

  @override
  String get extRowUpdated => 'تم التحديث';

  @override
  String get extRowRemoved => 'تم الحذف';

  @override
  String extRowNewer(String version) {
    return 'صار في إصدار $version';
  }

  @override
  String extCheckRunning(String host) {
    return 'عم نتحقق عند $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'ما قدرنا نوصل لـ $host';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host حاجب هالتطبيق';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host بيحوّل لموقع تاني';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host لسه طالب التحقق';
  }

  @override
  String get extCheckOutdated => 'لازم نسخة أحدث من Android System WebView';

  @override
  String extCheckRefused(String host) {
    return '$host لسه رافض هالتطبيق';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host بيضل يطلب التحقق';
  }

  @override
  String get extInstallCopy => 'تثبيت هالنسخة';

  @override
  String extInstallNamed(String name) {
    return 'تثبيت $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'تثبيت هالنسخة من $name';
  }

  @override
  String get extNotInAnyRepository => 'بلا مستودع';

  @override
  String get extBadgeDown => 'خارج الخدمة';

  @override
  String get extBadgeSlow => 'بطيء';

  @override
  String get extBadgeBeta => 'تجريبي';

  @override
  String get extBadgeNew => 'جديد';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString مزود',
      many: '$countString مزود',
      few: '$countString مزودين',
      two: 'مزودين اتنين',
      one: 'مزود واحد',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'المثبت: $countString';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'الجديد: $countString';
  }

  @override
  String get extRepoEmpty => 'ما فيه شي';

  @override
  String get extRepoFailed => 'ما قدرنا نجيبه';

  @override
  String extRepoFrom(String name) {
    return 'من $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'مجموعة بتتابع $countString مستودع',
      many: 'مجموعة بتتابع $countString مستودع',
      few: 'مجموعة بتتابع $countString مستودعات',
      two: 'مجموعة بتتابع مستودعين',
      one: 'مجموعة بتتابع مستودع واحد',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'بالمستودعات';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'دوّر بـ $countString مزود',
      many: 'دوّر بـ $countString مزود',
      few: 'دوّر بـ $countString مزودين',
      two: 'دوّر بمزودين اتنين',
      one: 'دوّر بمزود واحد',
      zero: 'دوّر على مزود',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'ما في مزود بيطابق «$query»';
  }

  @override
  String get extNothingInstalled =>
      'لسه ما في شي مثبت. افتح مستودع من تحت لتثبّت مزودين.';

  @override
  String get extFirstRunTitle => 'ضيف مستودع ليصير عندك مزودين';

  @override
  String get extFirstRunBody =>
      'بالمستودعات بتلاقي المزودين اللي فيك تثبّتهم. الصق رابط أو اكتب كود.';

  @override
  String get extAddRepository => 'إضافة مستودع';

  @override
  String get refreshRepository => 'فحص المستودع';

  @override
  String extensionSystemOff(String system) {
    return '$system معطل';
  }

  @override
  String extFormSubtitle(String version) {
    return 'الإعدادات · الإصدار $version';
  }

  @override
  String get extFormProviders => 'المزودين';

  @override
  String get extFormNoneOn => 'كل المزودين معطلين';

  @override
  String get extFormAddress => 'رابط الموقع';

  @override
  String get extFormAddressOwn => 'الرابط الأصلي للإضافة';

  @override
  String get extFormAddressOther => 'رابط تاني…';

  @override
  String get extFormNothing => 'ما في شي ينضبط هون.';

  @override
  String get extFormSwitchOn => 'كل الإعدادات بتظهر بعد التشغيل.';

  @override
  String get extFormNotRunning => 'الإضافة ما عم تشتغل هلق';

  @override
  String get extFormReading => 'عم نقرا الإعدادات…';

  @override
  String extFormMissing(String reason) {
    return 'يمكن في إعدادات ناقصة: $reason';
  }

  @override
  String get extFormDiscardTitle => 'تجاهل التغييرات؟';

  @override
  String get extFormDiscard => 'تجاهل';

  @override
  String get extFormKeepEditing => 'كمل التعديل';

  @override
  String get extFormNotSaved =>
      'ما قدرنا نحفظ. اللي غيّرته لسه هون. جرب مرة تانية.';

  @override
  String get extFormNoRoom =>
      'ما قدرنا نحفظ: ما ضل مساحة على هالجهاز. اللي غيّرته لسه هون. فضّي شوية مساحة، وبعدها احفظ مرة تانية.';

  @override
  String get extFormSaved => 'تم حفظ الإعدادات';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$off مزود معطلين من أصل $all',
      many: '$off مزود معطلين من أصل $all',
      few: '$off مزودين معطلين من أصل $all',
      two: 'مزودين اتنين معطلين من أصل $all',
      one: 'مزود واحد معطل من أصل $all',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'هاد حيثبت الإصدار $version من $repoName محل النسخة اللي عندك، وبعدها بتيجي تحديثاتها من $repoName بس.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'اللي ضبطته بهالإضافة، وكلمات المرور كمان، بيضل مع النسخة اللي عندك هلق، وبيرجع إذا رجعت إلها. النسخة الجديدة بتبلش من الصفر. ثبّتها بس إذا كنت واثق بـ $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'كمل من $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'كمل من $time، من محل ما وقفت على جهاز تاني';
  }

  @override
  String extInstallFrom(String name) {
    return 'تثبيت من $name';
  }

  @override
  String get extDetailUpdatesFrom => 'التحديثات من';

  @override
  String get extDetailAlsoIn => 'كمان بـ';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version (متوفر $newer)';
  }

  @override
  String get extDetailAuthors => 'المؤلفين';

  @override
  String get extDetailLanguages => 'اللغات';

  @override
  String get extDetailTypes => 'الأنواع';

  @override
  String get extDetailSize => 'الحجم';

  @override
  String get extDetailPackage => 'معرّف الحزمة';

  @override
  String get extDetailUnlisted =>
      'بيضل كل شي شغال متل ما هو، بس بلا تحديثات جديدة';

  @override
  String extDetailUndo(String name) {
    return 'لترجع عن هالشي، عيد التثبيت من $name';
  }

  @override
  String extRemoveBody(String name) {
    return 'الإشارات من $name بتضل. واللي ضبطته بالإضافة، وكلمات المرور كمان، بيضل على هالجهاز لحتى تحذفه.';
  }

  @override
  String get extForget => 'حذف إعدادات الإضافة';

  @override
  String extForgetTitle(String name) {
    return 'حذف إعدادات $name؟';
  }

  @override
  String get extForgetBody =>
      'كل شي حفظته الإضافة على هالجهاز حينحذف، وكلمات المرور كمان. وإذا رجعت ثبّتها، بتبلش من الصفر.';

  @override
  String extForgotten(String name) {
    return 'تم حذف إعدادات $name';
  }

  @override
  String extToastInstalled(String name) {
    return 'تم تثبيت $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'تم تحديث $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'ما قدرنا نثبّت $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'ما قدرنا نحدّث $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'ما قدرنا نحذف $name';
  }

  @override
  String extRemoveRepoGoes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'حينحذف المستودع و$countString مزود مثبتين منه.',
      many: 'حينحذف المستودع و$countString مزود مثبتين منه.',
      few: 'حينحذف المستودع و$countString مزودين مثبتين منه.',
      two: 'حينحذف المستودع والمزودين الاتنين المثبتين منه.',
      one: 'حينحذف المستودع والمزود المثبت منه.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'حينحذف المستودع.';

  @override
  String get extRemoveRepoNothing => 'ما في شي مثبت منه.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'بيضلوا $countString مزود، وتحديثاتهم بتيجي من $name.',
      many: 'بيضلوا $countString مزود، وتحديثاتهم بتيجي من $name.',
      few: 'بيضلوا $countString مزودين، وتحديثاتهم بتيجي من $name.',
      two: 'بيضلوا مزودين اتنين، وتحديثاتهم بتيجي من $name.',
      one: 'بيضل مزود واحد، وتحديثاته بتيجي من $name.',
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
      other: 'بيضلوا $countString مزود، بس بلا تحديثات جديدة.',
      many: 'بيضلوا $countString مزود، بس بلا تحديثات جديدة.',
      few: 'بيضلوا $countString مزودين، بس بلا تحديثات جديدة.',
      two: 'بيضلوا مزودين اتنين، بس بلا تحديثات جديدة.',
      one: 'بيضل مزود واحد، بس بلا تحديثات جديدة.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'إعدادات اللي حينحذف، وكلمات المرور كمان، بتضل على هالجهاز.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'متابعة $name حتوقف.';
  }

  @override
  String get extRemoveRepoChanged => 'في شي تغيّر بهالوقت.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'هاد حيثبت الإصدار $version من $repoName، وبعدها بتيجي التحديثات من $repoName بس.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'اللي تركته النسخة المحذوفة على هالجهاز، وكلمات المرور كمان، بيضل إلها لحالها، والنسخة الجديدة ما فيها تقراه. ثبّتها بس إذا كنت واثق بـ $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'بيشغّل التورنت عبر خدمة debrid تبعك، كروابط مباشرة.';

  @override
  String get debridNotPremium => 'الحساب مو مدفوع';

  @override
  String debridCodeRefused(String service) {
    return '$service ما عاد يقبل الكود';
  }

  @override
  String get debridCodeUnread => 'ما فينا نقرا الكود المحفوظ هلق';

  @override
  String get debridStoreUnread => 'ما فينا نقرا التخزين المحمي هلق';

  @override
  String get debridService => 'الخدمة';

  @override
  String get debridCode => 'الكود';

  @override
  String get debridShowCode => 'إظهار الكود';

  @override
  String debridCodeFrom(String page) {
    return 'انسخه من $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'حط كود $service تبعك.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'حط كود $service تبعك. إذا في كود محفوظ، ما فينا نقراه هلق.';
  }

  @override
  String get debridCodeSaved => 'في كود محفوظ.';

  @override
  String get debridReplace => 'تبديل';

  @override
  String debridCodeWrong(String service) {
    return '$service عم يقول إن هالكود غلط. انسخه مرة تانية من صفحة حسابك.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service تأخر كتير وما رد.';
  }

  @override
  String get debridOffline => 'شكله ما عندك نت.';

  @override
  String debridTrouble(String service) {
    return '$service عنده مشكلة هلق.';
  }

  @override
  String debridTooMany(String service) {
    return '$service وصلته طلبات كتيرة. انطر دقيقة.';
  }

  @override
  String debridBlocked(String service) {
    return '$service رافض هالشبكة. يمكن السبب VPN أو مزوّد الإنترنت تبعك.';
  }

  @override
  String debridLocked(String service) {
    return '$service قفل هالحساب.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service عم يقول: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return 'SkyStream ما فهم رد $service. جرب مرة تانية بعدين.';
  }

  @override
  String get debridNotSaved => 'ما قدرنا نحفظ الكود. التخزين مليان؟';

  @override
  String get debridNotDeleted => 'ما قدرنا نحذف الكود. التخزين مليان؟';

  @override
  String get debridCodeUnreadNote =>
      'ما فينا نقرا الكود المحفوظ هلق. خدمة debrid معطلة لحتى نقدر نقراه.';

  @override
  String get debridStoreUnreadNote =>
      'ما فينا نقرا التخزين المحمي هلق. وإذا في كود محفوظ فيه، ما بيشتغل لحتى نقدر نقراه.';

  @override
  String get debridDisconnectBody =>
      'الكود المحفوظ حينحذف. ولترجع تربط، لازم تحطه مرة تانية.';

  @override
  String get libraryReasonDebridSignIn => 'سجّل دخولك لخدمة debrid تبعك';

  @override
  String get libraryReasonDebridAccount =>
      'حساب debrid تبعك ما بيقبل زيادة هلق';

  @override
  String get libraryReasonDebridFetch => 'خدمة debrid تبعك ما قدرت تجيب هالشي';

  @override
  String get libraryDebridFetches => 'خدمة debrid تبعك عم تجيب هالشي';

  @override
  String get libraryNoticeOpen => 'افتح SkyStream ليكمل.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString تحميل',
      many: '$countString تحميل',
      few: '$countString تحميلات',
      two: 'تحميلين',
      one: 'تحميل واحد',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'خلصوا $count تحميل',
      many: 'خلصوا $count تحميل',
      few: 'خلصوا $count تحميلات',
      two: 'خلصوا تحميلين',
      one: 'خلص تحميل واحد',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'وقفوا $count تحميل',
      many: 'وقفوا $count تحميل',
      few: 'وقفوا $count تحميلات',
      two: 'وقفوا تحميلين',
      one: 'وقف تحميل واحد',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory => 'ناطرين تفضى ذاكرة RAM أكتر على هالجهاز';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'تثبيت الكل ($countString)';
  }

  @override
  String get extAllInstalled => 'الكل مثبت';

  @override
  String get extStop => 'وقّف';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'عم نثبّت $atString من $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'فشل: $countString';
  }

  @override
  String get extInstallStopped => 'وقف التثبيت';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString إضافة من مستودع تاني',
      many: '$countString إضافة من مستودع تاني',
      few: '$countString إضافات من مستودع تاني',
      two: 'إضافتين من مستودع تاني',
      one: 'إضافة وحدة من مستودع تاني',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'النسخة المثبتة من $name';
  }

  @override
  String get extStopFollowing => 'وقّف المتابعة';

  @override
  String extStopFollowingAsk(String name) {
    return 'وقّف متابعة $name؟';
  }

  @override
  String get extStopFollowingBody =>
      'المستودعات اللي جابتها بتضل مع إضافاتها. بس المستودعات الجديدة اللي بتطلع بقائمتها ما عاد تنضاف.';

  @override
  String get extCollectionBrought => 'المستودعات اللي جابتها';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'في $count مستودع كمان بقائمتها مو موجودين هون.',
      many: 'في $count مستودع كمان بقائمتها مو موجودين هون.',
      few: 'في $count مستودعات كمان بقائمتها مو موجودين هون.',
      two: 'في مستودعين كمان بقائمتها مو موجودين هون.',
      one: 'في مستودع واحد كمان بقائمتها مو موجود هون.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone => 'ولا واحد من مستودعاتها موجود هون.';

  @override
  String get extAddHelp => 'الصق رابط، أو اكتب كود.';

  @override
  String get extAddField => 'رابط المستودع أو كوده';

  @override
  String get extAddPaste => 'لصق';

  @override
  String get extAddNothingToPaste => 'ما في نص يتلصق';

  @override
  String get extAddAdd => 'إضافة';

  @override
  String get extAddAdding => 'عم نضيف…';

  @override
  String extAddReading(int done, int total) {
    return 'المستودع $done من $total…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'فتح $page';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'تمت إضافة $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'تمت إضافة $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تمت إضافة $count مستودع من $name',
      many: 'تمت إضافة $count مستودع من $name',
      few: 'تمت إضافة $count مستودعات من $name',
      two: 'تمت إضافة مستودعين من $name',
      one: 'تمت إضافة مستودع واحد من $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return 'تمت إضافة $count من أصل $total من مستودعات $name';
  }

  @override
  String extAddAlready(String name) {
    return 'موجود من قبل · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'الإعدادات، بدها انتباهك';

  @override
  String extNewsUpdatedOne(String name) {
    return 'تم تحديث $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'تم تحديث $first و$second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تحدثوا $count مزود',
      many: 'تحدثوا $count مزود',
      few: 'تحدثوا $count مزودين',
      two: 'تحدثوا مزودين اتنين',
      one: 'تحدث مزود واحد',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'مزود جديد: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'مزودين جداد: $first و$second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مزود جديد',
      many: '$count مزود جديد',
      few: '$count مزودين جداد',
      two: 'مزودين اتنين جداد',
      one: 'مزود جديد',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تحدثوا $count إضافة',
      many: 'تحدثوا $count إضافة',
      few: 'تحدثوا $count إضافات',
      two: 'تحدثوا إضافتين',
      one: 'تحدثت إضافة وحدة',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'إضافة جديدة: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'إضافتين جداد: $first و$second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count إضافة جديدة',
      many: '$count إضافة جديدة',
      few: '$count إضافات جديدة',
      two: 'إضافتين جداد',
      one: 'إضافة جديدة',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'ما منعرف إعدادات هالإضافة لأي مستودع، لهيك يمكن النسخة الجديدة تقراها، وكلمات المرور كمان. ثبّتها بس إذا كنت واثق بـ $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'اللي ضبطته بهالإضافة، وكلمات المرور كمان، كان للنسخة من $repoName، لهيك النسخة الجديدة بتاخده. ثبّتها بس إذا كنت واثق بـ $repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'اللي ضبطته بهالإضافة، وكلمات المرور كمان، محفوظ للنسخة من $source. النسخة الجديدة ما فيها تقراه. ثبّتها بس إذا كنت واثق بـ $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'اللي ضبطته بهالإضافة، وكلمات المرور كمان، بيضل مع النسخة اللي عندك هلق. وبيرجع للنسخة الجديدة اللي ضبطته لما كانت من $repoName. ثبّتها بس إذا كنت واثق بـ $repoName.';
  }

  @override
  String extKeptFrom(String source) {
    return 'إعدادات النسخة من $source محفوظة. هالنسخة ما فيها تقراها.';
  }

  @override
  String get extKeptOld =>
      'في إعدادات قديمة محفوظة، بس ما منعرف لأي مستودع. هالنسخة ما فيها تقراها.';

  @override
  String get extKeptUse => 'استخدمها هون';

  @override
  String extKeptUseFrom(String source) {
    return 'استخدم الإعدادات من $source';
  }

  @override
  String get extKeptUseOld => 'استخدم الإعدادات القديمة';

  @override
  String extKeptTitle(String name) {
    return 'بدك تستخدم هالإعدادات لـ $name هون؟';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'بعدها هالنسخة من $name فيها تقرا اللي ضبطته لنسخة $source، وكلمات المرور كمان، واللي ضبطته بهالنسخة بينحذف. اعمل هالشي بس إذا كنت واثق بـ $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'ما منعرف هالإعدادات لأي مستودع. إذا استخدمتها هون، هالنسخة من $name فيها تقراها، وكلمات المرور كمان، واللي ضبطته بهالنسخة بينحذف. اعمل هالشي بس إذا كنت واثق بـ $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return 'الإعدادات صارت متاحة لـ $name';
  }

  @override
  String get titleChannelDetails => 'تفاصيل القناة';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'الجودة هلق $quality. $better تقيلة كتير على هالجهاز.';
  }

  @override
  String get titleDownloadByDebrid => 'خدمة debrid تبعك حتجيب هالشي';

  @override
  String get titleDownloadAllByDebrid => 'خدمة debrid تبعك حتجيب هالحلقات';

  @override
  String titleDebridRefused(String service) {
    return '$service رفض الكود';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'حطه من جديد من $settings › $accounts، بخانة $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'التحديثات صارت تيجي من $name';
  }

  @override
  String get extAboutProvider => 'عن هالمزود';

  @override
  String extHubPaused(String system) {
    return 'التحديثات واقفة لحتى تشغّل $system';
  }

  @override
  String get extNuvioSwitch => 'أدوات استخراج Nuvio';

  @override
  String get extNuvioOn =>
      'بتلاقي مصادر للأفلام والمسلسلات جنب إضافاتك التانية.';

  @override
  String get extNuvioOff => 'مطفى: ما مندوّر بأي أداة استخراج. وما بينحذف شي.';

  @override
  String get extLeftForgetOne => 'حذف الإعدادات';

  @override
  String get extLeftForget => 'حذف الإعدادات';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ضلت إعدادات $countString مزود',
      many: 'ضلت إعدادات $countString مزود',
      few: 'ضلت إعدادات $countString مزودين',
      two: 'ضلت إعدادات مزودين اتنين',
      one: 'ضلت إعدادات مزود واحد',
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
      other: 'ضلت إعدادات $countString مزود',
      many: 'ضلت إعدادات $countString مزود',
      few: 'ضلت إعدادات $countString مزودين',
      two: 'ضلت إعدادات مزودين اتنين',
      one: 'ضلت إعدادات مزود واحد',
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
      other: 'حذف إعدادات $countString مزود؟',
      many: 'حذف إعدادات $countString مزود؟',
      few: 'حذف إعدادات $countString مزودين؟',
      two: 'حذف إعدادات مزودين اتنين؟',
      one: 'حذف إعدادات مزود واحد؟',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => 'كلمات المرور حتنحذف كمان. وما فيك ترجع عن هالشي.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تم حذف إعدادات $countString مزود',
      many: 'تم حذف إعدادات $countString مزود',
      few: 'تم حذف إعدادات $countString مزودين',
      two: 'تم حذف إعدادات مزودين اتنين',
      one: 'تم حذف إعدادات مزود واحد',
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
      other: 'ما قدرنا نحذف إعدادات $countString مزود',
      many: 'ما قدرنا نحذف إعدادات $countString مزود',
      few: 'ما قدرنا نحذف إعدادات $countString مزودين',
      two: 'ما قدرنا نحذف إعدادات مزودين اتنين',
      one: 'ما قدرنا نحذف إعدادات مزود واحد',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'ما ضل إعدادات للحذف';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'عم نحدّث $countString إضافة…',
      many: 'عم نحدّث $countString إضافة…',
      few: 'عم نحدّث $countString إضافات…',
      two: 'عم نحدّث إضافتين…',
      one: 'عم نحدّث إضافة وحدة…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'ما في نت · اللي مثبّت بيشتغل';

  @override
  String get extHubAutomaticExtensions => 'الإضافات بتتحدث تلقائياً';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString إضافة',
      many: '$countString إضافة',
      few: '$countString إضافات',
      two: 'إضافتين',
      one: 'إضافة وحدة',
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
      other: 'دوّر بـ $countString إضافة',
      many: 'دوّر بـ $countString إضافة',
      few: 'دوّر بـ $countString إضافات',
      two: 'دوّر بإضافتين',
      one: 'دوّر بإضافة وحدة',
      zero: 'دوّر على إضافة',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'ما في إضافة بتطابق «$query»';
  }

  @override
  String get extNothingInstalledExtensions =>
      'لسه ما في شي مثبت. افتح مستودع من تحت لتثبّت إضافات.';

  @override
  String get extFirstRunExtensionsTitle => 'ضيف مستودع ليصير عندك إضافات';

  @override
  String get extFirstRunExtensionsBody =>
      'بالمستودعات بتلاقي الإضافات اللي فيك تثبّتها. الصق رابط أو اكتب كود.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'حينحذف المستودع و$countString إضافة مثبتة منه.',
      many: 'حينحذف المستودع و$countString إضافة مثبتة منه.',
      few: 'حينحذف المستودع و$countString إضافات مثبتة منه.',
      two: 'حينحذف المستودع والإضافتين المثبتين منه.',
      one: 'حينحذف المستودع والإضافة المثبتة منه.',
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
      other: 'بيضلوا $countString إضافة، بس بلا تحديثات جديدة.',
      many: 'بيضلوا $countString إضافة، بس بلا تحديثات جديدة.',
      few: 'بيضلوا $countString إضافات، بس بلا تحديثات جديدة.',
      two: 'بيضلوا إضافتين، بس بلا تحديثات جديدة.',
      one: 'بتضل إضافة وحدة، بس بلا تحديثات جديدة.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'عن هالإضافة';

  @override
  String get extAboutScraper => 'عن أداة الاستخراج هاي';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'الإشارات من $name بتضل.';
  }

  @override
  String get extAddHelpLink =>
      'الصق رابط عادي أو رابط CloudStream (cloudstreamrepo://)، أو اكتب كود.';

  @override
  String get extAddsRepositories => 'بتضيف مستودعات';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names و$countString غيرهم';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'الإصدار $version جاهز. بيتثبّت لما يكون $system شغال.';
  }

  @override
  String extAddedBy(String name) {
    return 'ضافته $name';
  }

  @override
  String extOpenSite(String host) {
    return 'فتح $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'الدعم ($countString)';
  }

  @override
  String get extWindowOpening => 'عم نفتح الإعدادات…';

  @override
  String get extWindowOpeningMessages => 'عم نفتح الرسائل…';

  @override
  String get extWindowNone => 'ما عاد في نافذة إعدادات';

  @override
  String get extWindowNoMessages => 'ما عاد في رسائل';

  @override
  String get extWindowNotOpened => 'ما قدرنا نفتح النافذة';

  @override
  String get extWindowApplying => 'عم نطبّق الإعدادات…';

  @override
  String get extWindowApplied => 'تم تطبيق الإعدادات';

  @override
  String get extWindowNotApplied => 'تم الحفظ، بس التشغيل عم يفشل هلق';

  @override
  String get extWindowStopped => 'النافذة وقفت';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'ذاكرة RAM بهالجهاز قليلة، لهيك ما بيستخدم إلا واحد';

  @override
  String get extFormPassword => 'في كلمة مرور محفوظة';

  @override
  String get extFormPasswordShut =>
      'في كلمة مرور محفوظة، بس ما فينا نقراها هلق';

  @override
  String get extFormPasswordLost => 'ما عاد فينا نقرا كلمة المرور المحفوظة';

  @override
  String get extFormPasswordReplace => 'تبديل';

  @override
  String get extFormPasswordRemove => 'شيل';

  @override
  String get extFormPasswordGoes => 'بتنشال لما تحفظ';

  @override
  String get extFormPasswordEmpty =>
      'خلي الخانة فاضية لتضل كلمة المرور المحفوظة.';

  @override
  String get extFormNoNumber => 'هاد مو رقم';

  @override
  String get extFormNotChosen => 'مو مختار';

  @override
  String get extFormDefaults => 'استخدم الافتراضي';

  @override
  String get extFormShut =>
      'ما فينا نقرا كلمة المرور المحفوظة هلق، لأن التخزين المحمي بهالجهاز ما عم يرد. ولحتى يرد، أداة الاستخراج هاي ما بتشتغل.';

  @override
  String get extFormLost =>
      'في إعدادات محفوظة ما عاد فينا نقراها على هالجهاز. أداة الاستخراج هاي ما بتشتغل لحتى تحطها من جديد وتحفظ.';

  @override
  String get extFormKeyShut =>
      'ما قدرنا نحفظ: التخزين المحمي بهالجهاز ما عم يرد. اللي غيّرته لسه هون. جرب مرة تانية، أو اختار «حفظ على كل حال»: بس وقتها لازم تحط من جديد كل كلمات المرور التانية اللي حفظتها لأدوات الاستخراج.';

  @override
  String get extFormUnread =>
      'ما فينا نقرا الإعدادات المحفوظة هلق. بس ما انحذفت.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. الإعدادات المحفوظة ما انحذفت.';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString أداة استخراج',
      many: '$countString أداة استخراج',
      few: '$countString أدوات استخراج',
      two: 'أداتين استخراج',
      one: 'أداة استخراج وحدة',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'الشغال: $countString';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'المحذوف: $countString';
  }

  @override
  String get extNotCheckedNow => 'مو مفحوص';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'دوّر بـ $countString أداة استخراج',
      many: 'دوّر بـ $countString أداة استخراج',
      few: 'دوّر بـ $countString أدوات استخراج',
      two: 'دوّر بأداتين استخراج',
      one: 'دوّر بأداة استخراج وحدة',
      zero: 'دوّر على أداة استخراج',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'ما في أداة استخراج بتطابق «$query»';
  }

  @override
  String get extNothingOn =>
      'ولا أداة استخراج شغالة. افتح مستودع من تحت لتشغّل منهم.';

  @override
  String get extFirstRunScrapersTitle => 'ضيف مستودع ليصير عندك أدوات استخراج';

  @override
  String get extFirstRunScrapersBody =>
      'بالمستودعات بتلاقي أدوات الاستخراج اللي فيك تشغّلها. الصق رابط مستودع.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'عم نحدّث $countString أداة استخراج…',
      many: 'عم نحدّث $countString أداة استخراج…',
      few: 'عم نحدّث $countString أدوات استخراج…',
      two: 'عم نحدّث أداتين استخراج…',
      one: 'عم نحدّث أداة استخراج وحدة…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'ما في نت · أدواتك متل ما هي';

  @override
  String get extHubAutomaticScrapers => 'الأدوات بتتحدث تلقائياً';

  @override
  String get extTest => 'اختبار';

  @override
  String get extTesting => 'عم نختبر…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString مصدر',
      many: '$countString مصدر',
      few: '$countString مصادر',
      two: 'مصدرين',
      one: 'مصدر واحد',
      zero: 'ما في مصادر',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'لحد ${height}p';
  }

  @override
  String get extTestNone => 'ما في مصادر لعنوان الاختبار';

  @override
  String get extTestNoneWhy =>
      'أداة لموقع صغير أو محلي يمكن ما يكون عندها هالعنوان من الأساس';

  @override
  String get extTestFailed => 'فشل الاختبار';

  @override
  String extTestFailedWhy(String reason) {
    return 'فشل الاختبار: $reason';
  }

  @override
  String get extPasswordMissing => 'كلمة المرور ناقصة';

  @override
  String get extPasswordMissingWhy =>
      'هالجهاز ما بيقدر يقرا كلمة المرور المحفوظة. حطها من جديد بإعدادات أداة الاستخراج.';

  @override
  String extLeftOut(String name) {
    return 'ما بتشتغل مع $name';
  }

  @override
  String get extLeftOutWhy =>
      'وحدة بس من التنتين فيها تكون شغالة. لتستخدم هاي، لازم التانية تكون معطلة';

  @override
  String get extBadgeOffByDefault => 'معطلة افتراضياً';

  @override
  String get extBadgeLimited => 'محدودة';

  @override
  String get extBadgeNotHere => 'مو لهالجهاز';

  @override
  String get extMarkOffByDefault => 'مؤلفها بيتركها معطلة لحتى تشغّلها إنت';

  @override
  String get extMarkLimited => 'مؤلفها بيقول إنها بتلاقي مصادر قليلة';

  @override
  String get extMarkNotHere =>
      'مؤلفها عملها لأنواع تانية من الأجهزة، لهيك ما فيك تشغّلها هون';

  @override
  String get extDetailFormats => 'الصيغ';

  @override
  String get extTurnAllOn => 'تشغيل الكل';

  @override
  String get extTurnAllOff => 'تعطيل الكل';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'شغّلنا $countString أداة استخراج',
      many: 'شغّلنا $countString أداة استخراج',
      few: 'شغّلنا $countString أدوات استخراج',
      two: 'شغّلنا أداتين استخراج',
      one: 'شغّلنا أداة استخراج وحدة',
      zero: 'كلهم شغالين من قبل',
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
      other: 'عطّلنا $countString أداة استخراج',
      many: 'عطّلنا $countString أداة استخراج',
      few: 'عطّلنا $countString أدوات استخراج',
      two: 'عطّلنا أداتين استخراج',
      one: 'عطّلنا أداة استخراج وحدة',
      zero: 'كلهم معطلين من قبل',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'أدوات الاستخراج تبعه حتنحذف من هالجهاز، مع إعداداتها وكلمات مرورها. والإعدادات اللي بتستخدمها كمان أداة من مستودع تاني بتضل.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString من أدوات هالمستودع شغالين.',
      many: '$countString من أدوات هالمستودع شغالين.',
      few: '$countString من أدوات هالمستودع شغالين.',
      two: 'تنتين من أدوات هالمستودع شغالين.',
      one: 'وحدة من أدوات هالمستودع شغالة.',
      zero: 'ولا وحدة من أدوات هالمستودع شغالة.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'الصق هون رابط ملف manifest تبع مستودع Nuvio.';

  @override
  String get extAddFieldAddress => 'رابط المستودع';

  @override
  String get libraryFolderLost =>
      'حينحفظ بملفات SkyStream الخاصة. التطبيق ما عاد فيه يستخدم مجلد التحميل القديم تبعك.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'ما قدرنا ننقل إعداداتك.',
      'secrets': 'ما قدرنا ننقل بيانات تسجيل دخولك.',
      'history': 'ما قدرنا ننقل سجل المشاهدة تبعك.',
      'library': 'ما قدرنا ننقل إشاراتك.',
      'downloads': 'ما قدرنا ننقل تحميلاتك.',
      'extensionData': 'ما قدرنا ننقل اللي حفظته إضافاتك.',
      'extensions': 'ما قدرنا ننقل إضافاتك.',
      'other': 'ما قدرنا ننقل جزء من مكتبتك.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'جرب مرة تانية، أو تخطى هالجزء. بيضل على هالجهاز.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'وقف التحديث عند إعداداتك.',
      'secrets': 'وقف التحديث عند بيانات تسجيل دخولك.',
      'history': 'وقف التحديث عند سجل المشاهدة تبعك.',
      'library': 'وقف التحديث عند إشاراتك.',
      'downloads': 'وقف التحديث عند تحميلاتك.',
      'extensionData': 'وقف التحديث عند اللي حفظته إضافاتك.',
      'extensions': 'وقف التحديث عند إضافاتك.',
      'other': 'وقف التحديث عند جزء من مكتبتك.',
    });
    return '$_temp0 جرب مرة تانية، أو تخطى هالجزء. بيضل على هالجهاز.';
  }

  @override
  String get migrationStoppedAgain =>
      'جرب مرة تانية، أو تخطى الباقي. بيضل على هالجهاز.';

  @override
  String get migrationNoRoom => 'ما ضل مساحة على هالجهاز.';

  @override
  String get migrationNoRoomHint =>
      'فضّي شوية مساحة، وبعدها جرب مرة تانية. أو افتح SkyStream هلق: حيجرب من جديد لما يشتغل المرة الجاية.';

  @override
  String get migrationNoRoomOnly => 'فضّي شوية مساحة، وبعدها جرب مرة تانية.';

  @override
  String get migrationNotRead => 'تحديث مكتبتك ما خلص.';

  @override
  String get migrationNotReadHint =>
      'جرب مرة تانية. أو افتح SkyStream هلق: حيجرب من جديد لما يشتغل المرة الجاية.';

  @override
  String get migrationTryAgain => 'إعادة المحاولة';

  @override
  String get migrationContinue => 'تخطي هالجزء';

  @override
  String get migrationContinueRest => 'تخطي الباقي';

  @override
  String get migrationNotNow => 'مو هلق';

  @override
  String get importNewsTitle => 'ما انتقل كل شي من الإصدار القديم';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'الإعدادات',
      'secrets': 'بيانات تسجيل الدخول',
      'history': 'سجل المشاهدة',
      'library': 'الإشارات',
      'downloads': 'التحميلات',
      'extensionData': 'اللي حفظته الإضافات',
      'extensions': 'الإضافات',
      'other': 'جزء من مكتبتك',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'بيانات الإصدار القديم لسه على هالجهاز. جرب مرة تانية هلق، أو بعدين من $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'في $count إضافة لازم يتثبّتوا من جديد',
      many: 'في $count إضافة لازم يتثبّتوا من جديد',
      few: 'في $count إضافات لازم يتثبّتوا من جديد',
      two: 'في إضافتين لازم يتثبّتوا من جديد',
      one: 'في إضافة وحدة لازم تتثبّت من جديد',
    );
    return '$_temp0، من «$settings».';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'إذا كنت مسجّل دخولك بخدمات تتبع المشاهدة، سجّل دخولك من جديد من $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'إضافاتك ما عندها صفحة لـ «الرئيسية». لاقي العناوين بـ «استكشاف» أو من «بحث».';

  @override
  String get extAddonsTitle => 'ملحقاتك';

  @override
  String get extAddonsOrder =>
      'مندوّر بالملحقات بهالترتيب. وتفاصيل العنوان بتيجي من أول واحد عنده ياها.';

  @override
  String get extAddonsNone =>
      'لسه ما في ملحقات. ضيف واحد برابطه، أو اختار واحد من تحت.';

  @override
  String get extAddonLink => 'رابط الملحق';

  @override
  String get extAddonHelp =>
      'الصق رابط الملحق أو رابط Stremio (stremio://). وبعد ما تخلص إعداد الملحق على موقعه، انسخ الرابط من زر Install هونيك.';

  @override
  String get extAddonCatalogs => 'الكتالوجات';

  @override
  String extAddonAnswered(String when) {
    return 'رد $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'فشل الفحص $when: $reason';
  }

  @override
  String get extAddonNeedsSetup => 'بدو إعداد';

  @override
  String get extAddonOffHelps =>
      'معطل. لسه بيعطي التفاصيل والبحث للملحقات التانية.';

  @override
  String get extAddonSetUp => 'إعداد';

  @override
  String extAddonSetUpNamed(String name) {
    return 'إعداد $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'اعمل إعداده على موبايل أو كمبيوتر من $host، وبعدها ضيف الرابط اللي بيعطيك ياه.';
  }

  @override
  String get extAddonConfigure => 'إعداد بالمتصفح';

  @override
  String get extAddonAgain => 'ضيفه من جديد';

  @override
  String extAddonAgainNamed(String name) {
    return 'ضيف $name من جديد';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'الأولوية $place من $count';
  }

  @override
  String get extAddonMoveUp => 'نقل لفوق';

  @override
  String get extAddonMoveDown => 'نقل لتحت';

  @override
  String get extAddonCheck => 'فحص هالملحق';

  @override
  String get extAddonHelps => 'مساعدة الملحقات التانية';

  @override
  String get extAddonHelpsLine =>
      'بيعطي التفاصيل والبحث لما ما يكونوا عند الملحقات التانية. وبلاه في عناوين ما بتفتح.';

  @override
  String get extAddonRemoveBody =>
      'كتالوجاته ومصادره حتنحذف. والإشارات منه بتضل، وبتفتح إذا كانت عند ملحق تاني.';

  @override
  String get extAddonRemoveHelps =>
      'بيضل يعطي التفاصيل والبحث للملحقات التانية.';

  @override
  String extAddonReplaced(String name) {
    return 'تم تحديث $name. الإعداد الجديد أخد محل القديم.';
  }

  @override
  String get extAddonServer => 'السيرفر';

  @override
  String get extAddonGives => 'شو بيعطي';

  @override
  String get extAddonAbout => 'عن هالملحق';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'دوّر بـ $count ملحق',
      many: 'دوّر بـ $count ملحق',
      few: 'دوّر بـ $count ملحقات',
      two: 'دوّر بملحقين',
      one: 'دوّر بملحق واحد',
      zero: 'دوّر على ملحق',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'ما في ملحق بيطابق «$query»';
  }

  @override
  String get extAboutCinemeta =>
      'قوائم الأفلام والمسلسلات من Stremio نفسه، مع تفاصيلها';

  @override
  String get extAboutOpenSubtitles => 'ترجمة بلغات كتيرة';

  @override
  String get extDiscoverTitle => 'اكتشف ملحقات';

  @override
  String extDiscoverFailed(String reason) {
    return 'ما قدرنا نجيب قائمة الملحقات: $reason';
  }

  @override
  String get extDiscoverEmpty => 'قائمة Stremio فاضية هلق.';

  @override
  String get extDiscoverOffline =>
      'ما عندك نت. جرب مرة تانية لما يرجع الاتصال.';

  @override
  String get extDiscoverUnread =>
      'ما قدرنا نقرا قائمة Stremio. جرب مرة تانية بعدين.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'عم نفحص $done من $total ملحق…',
      many: 'عم نفحص $done من $total ملحق…',
      few: 'عم نفحص $done من $total ملحقات…',
      two: 'عم نفحص $done من ملحقين…',
      one: 'عم نفحص ملحق واحد…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'ما في نت · الملحقات بدها اتصال';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ما قدرنا نفحص $count ملحق',
      many: 'ما قدرنا نفحص $count ملحق',
      few: 'ما قدرنا نفحص $count ملحقات',
      two: 'ما قدرنا نفحص ملحقين',
      one: 'ما قدرنا نفحص ملحق واحد',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'الملحقات بتتحدث تلقائياً';

  @override
  String get extUpdateWebView => 'تحديث WebView';

  @override
  String get libraryAllDownloads => 'كل التحميلات';

  @override
  String extHomeShows(String name) {
    return '«الرئيسية» هلق بتعرض $name';
  }

  @override
  String get extAddonOnExplore => 'كتالوجاته بـ «استكشاف»';

  @override
  String get extensionPageAsks => 'صفحة ويب';

  @override
  String get extListInstalled => 'كل اللي مثبت';

  @override
  String get extReposInUse => 'مستودعات عم تستخدمها';

  @override
  String get extReposMore => 'مستودعات تانية';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'دوّر بـ $countString مستودع',
      many: 'دوّر بـ $countString مستودع',
      few: 'دوّر بـ $countString مستودعات',
      two: 'دوّر بمستودعين',
      one: 'دوّر بمستودع واحد',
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

    return 'المثبت: $countString من $totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'الشغال: $countString من $totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service ما قبل مفتاحك. حطه من جديد من $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service ما قبل اسمك أو كلمة المرور. حطهم من جديد من $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'قوائم بتتابعها';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'الجودة هلق $quality. الاتصال بطيء كتير لجودة $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'المصدر هلق $source. المصدر $before كان بطيء كتير.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'هالمصدر بطيء كتير. البدائل: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'تشغيل على $name';
  }

  @override
  String playOnSent(String name) {
    return 'تم الإرسال لـ $name';
  }

  @override
  String playOnNotReached(String name) {
    return 'الجهاز $name ما عم يرد. افتح SkyStream عليه، ولازم يكون الجهازين على نفس شبكة Wi-Fi.';
  }

  @override
  String playOnRefused(String name) {
    return 'ما قدرنا نفتح هالعنوان على $name.';
  }

  @override
  String get phoneRemote => 'التحكم من الموبايل';

  @override
  String get phoneRemoteLineHere => 'استعمل موبايل للتحكم بـ SkyStream هون';

  @override
  String get phoneRemoteLinePhone =>
      'تحكّم بـ SkyStream على التلفزيون أو الكمبيوتر';

  @override
  String get remoteAllow => 'السماح للموبايلات بالتحكم بـ SkyStream';

  @override
  String get remoteAllowLine => 'على شبكة البيت، بدون إنترنت';

  @override
  String get remoteStepNetwork => 'وصّل الموبايل بنفس شبكة البيت.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'افتح SkyStream على الموبايل، وبعدها روح على $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'اختار $name هونيك واكتب هالكود:';
  }

  @override
  String get remoteScan => 'أو صوّر رمز QR هاد بكاميرا الموبايل.';

  @override
  String get remoteQrCode => 'رمز QR لربط موبايل';

  @override
  String remoteAddressHere(String address) {
    return 'الموبايل ما عم يلاقي هالجهاز؟ اكتب عنوانه بالموبايل: $address';
  }

  @override
  String get remoteCodeSpent => 'انكتبت أكواد غلط كتيرة.';

  @override
  String get remotePhones => 'الموبايلات';

  @override
  String get remotePhoneUnnamed => 'موبايل';

  @override
  String get remoteForgetPhone =>
      'الموبايل ما بيقدر يتحكم بـ SkyStream هون لحتى ترجع تربطه.';

  @override
  String get remoteForgetDevice =>
      'هالموبايل ما بيقدر يتحكم بالجهاز لحتى ترجع تربطهم.';

  @override
  String get remoteNotSeen =>
      'الموبايلات ما فيها تلاقي هالجهاز لحالها. اكتب عنوانه بالموبايل.';

  @override
  String get remoteNotAllowed =>
      'مو مسموح لـ SkyStream يلاقي أجهزة على شبكتك. اسمح بهالشي من إعدادات هالجهاز، تحت «الشبكة المحلية».';

  @override
  String get remoteNotOpened => 'ما قدرنا نشغّل التحكم من الموبايل.';

  @override
  String get remoteNoNetwork => 'هالجهاز مو على شبكة بيت.';

  @override
  String get remoteWindows =>
      'ما في موبايل عم يوصل؟ خلي هالشبكة «شبكة خاصة» بـ Windows. وإذا ما كفى هالشي، لازم مسؤول الجهاز يسمح لـ SkyStream يمرق من جدار الحماية.';

  @override
  String get remoteYourDevices => 'أجهزتك';

  @override
  String get remoteNearby => 'على هالشبكة';

  @override
  String get remoteLooking => 'عم ندوّر على تلفزيونات وكمبيوترات…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'افتح SkyStream على التلفزيون أو الكمبيوتر، وبعدها روح على $settings › $page وشغّل التحكم. لازم يكون الجهازين على نفس شبكة Wi-Fi. وما بيزبط على الشبكات اللي بتعزل الأجهزة عن بعضها، متل شبكات الفنادق.';
  }

  @override
  String get remoteTypeAddress => 'كتابة عنوان الجهاز';

  @override
  String get remoteTypeAddressLine =>
      'بتلاقيه على التلفزيون أو الكمبيوتر، تحت الكود';

  @override
  String get remoteAddress => 'عنوان الجهاز';

  @override
  String get remoteAddressWrong => 'هاد مو عنوان جهاز على شبكة بيت';

  @override
  String get remoteNobodyThere => 'ما عم يرد SkyStream على هالعنوان';

  @override
  String remoteCodeHelp(String name) {
    return 'اكتب الأرقام الستة اللي طالعة على $name.';
  }

  @override
  String get remoteConnect => 'ربط';

  @override
  String remoteInvite(String name) {
    return 'ربط هالموبايل بالجهاز $name؟';
  }

  @override
  String get remoteInviteBody => 'وقتها بيصير فيه يتحكم بـ SkyStream هونيك.';

  @override
  String remoteInviteKnown(String name) {
    return 'الجهاز $name مربوط من قبل. لا ترجع تربطه إلا إذا صوّرت هلق الكود اللي على شاشته.';
  }

  @override
  String get remoteWrongCode => 'هالكود غلط. شوف الشاشة واكتبه من جديد.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return 'الجهاز $name ما عم يعرض كود هلق. افتح عليه $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return 'الجهاز $name مشغول مع موبايل تاني. جرب مرة تانية بعد شوي.';
  }

  @override
  String remoteForgotten(String name) {
    return 'الجهاز $name ما عاد يعرف هالموبايل. اربطه من جديد.';
  }

  @override
  String remoteVersions(String name) {
    return 'حدّث SkyStream على هالموبايل وعلى $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'عم نتصل بالجهاز $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'شغال على $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'عم ندوّر على $title…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'ما لقينا $title بأي إضافة من إضافاتك.';
  }

  @override
  String get remoteButtons => 'الأزرار';

  @override
  String get remoteKeyboard => 'الكيبورد';

  @override
  String remoteTypeOn(String name) {
    return 'الكتابة على $name';
  }

  @override
  String get remoteTypeHidden => 'اللي مكتوب هونيك من قبل ما بيبين هون.';

  @override
  String get remoteUp => 'فوق';

  @override
  String get remoteDown => 'تحت';

  @override
  String get profiles => 'الملفات الشخصية';

  @override
  String get profilesLine => 'لكل شخص سجله وإشاراته';

  @override
  String get profilesNote =>
      'لكل ملف شخصي سجله وإشاراته وحسابات تتبع المشاهدة تبعه.';

  @override
  String get profilesSwitch => 'للتبديل، اضغط على الصورة فوق بصفحة «الرئيسية».';

  @override
  String get profileSwitch => 'تبديل الملف الشخصي';

  @override
  String get profileWho => 'مين عم يشوف؟';

  @override
  String get profileAdd => 'إضافة ملف شخصي';

  @override
  String get profilesEdit => 'تعديل الملفات الشخصية';

  @override
  String get profileEdit => 'تعديل الملف الشخصي';

  @override
  String get profileFirst => 'الملف الشخصي 1';

  @override
  String profileLocked(String name) {
    return 'الملف الشخصي $name، بيطلب رمز PIN';
  }

  @override
  String get profileName => 'الاسم';

  @override
  String get profileNameNeeded => 'اكتب اسم';

  @override
  String profileNameLong(int count) {
    return 'أقصى عدد أحرف: $count';
  }

  @override
  String profilesFull(int count) {
    return 'أقصى عدد ملفات شخصية على هالجهاز: $count';
  }

  @override
  String get profilePin => 'رمز PIN';

  @override
  String get profilePinAsked => 'بينطلب لما ينفتح هالملف الشخصي';

  @override
  String get profilePinChange => 'تغيير رمز PIN';

  @override
  String profilePinOf(String name) {
    return 'رمز PIN للملف الشخصي $name';
  }

  @override
  String get profilePinChoose => 'اختار رمز PIN';

  @override
  String get profilePinAgain => 'اكتبه مرة تانية';

  @override
  String get profilePinDiffers => 'رمز PIN مو نفسه بالمرتين. اختار من جديد.';

  @override
  String get profilePinNote => 'أربع أرقام';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'رمز PIN غلط. باقي $count محاولة',
      many: 'رمز PIN غلط. باقي $count محاولة',
      few: 'رمز PIN غلط. باقي $count محاولات',
      two: 'رمز PIN غلط. باقي محاولتين',
      one: 'رمز PIN غلط. باقي محاولة وحدة',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'انكتب رمز PIN غلط مرات كتيرة. جرب مرة تانية بعد $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return 'الأرقام المكتوبة: $count من $all';
  }

  @override
  String get profilePinDelete => 'حذف آخر رقم';

  @override
  String get profilePinForgot => 'نسيت رمز PIN؟';

  @override
  String profileForgetTitle(String name) {
    return 'نشيل الملف الشخصي $name من هالجهاز؟';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'نمسح بيانات الملف الشخصي $name على هالجهاز؟';
  }

  @override
  String get profileForgetBody =>
      'ما فينا نعرض رمز PIN منسي ولا نتخطاه. هاد حيحذف سجل الملف الشخصي وإشاراته وعلامات المشاهدة فيه وبيانات تسجيل دخوله لخدمات تتبع المشاهدة على هالجهاز.';

  @override
  String get profileForget => 'شيل';

  @override
  String get profileEmpty => 'مسح البيانات';

  @override
  String get profileDelete => 'حذف الملف الشخصي';

  @override
  String profileDeleteTitle(String name) {
    return 'حذف الملف الشخصي $name؟';
  }

  @override
  String get profilesResetOthers =>
      'الملفات الشخصية التانية على هالجهاز حينحذفوا، مع كل شي فيهم.';

  @override
  String get profileDeleteBody =>
      'هاد حيحذف سجل الملف الشخصي وإشاراته وعلامات المشاهدة فيه وبيانات تسجيل دخوله لخدمات تتبع المشاهدة، وعلى أجهزتك التانية كمان إذا كانت متزامنة.';

  @override
  String get profileKeptApart => 'بيانات منفصلة';

  @override
  String get profileOwnHistory => 'السجل والإشارات وعلامات المشاهدة';

  @override
  String get profileOwnHistoryNote => 'خاصة بكل ملف شخصي';

  @override
  String get profileOwnTrackers => 'حسابات تتبع المشاهدة';

  @override
  String get profileShared =>
      'الإضافات والتحميلات وإعدادات التطبيق مشتركة بين كل اللي بيستعملوا هالجهاز.';

  @override
  String get profilePinIsALock =>
      'رمز PIN بيمنع غيرك يفتح الملف الشخصي. بس ما بيشفّر شي.';

  @override
  String get profileFaceSmile => 'وجه عم يبتسم';

  @override
  String get profileFaceLaugh => 'وجه عم يضحك';

  @override
  String get profileFaceShades => 'وجه بنظارات شمسية';

  @override
  String get profileFaceSurprise => 'وجه متفاجئ';

  @override
  String get profileFaceSquint => 'وجه عم يبتسم ومغمّض عيونه بقوة';

  @override
  String get profileFaceWink => 'وجه عم يغمز';

  @override
  String get profileFaceSleep => 'وجه نايم';

  @override
  String get profileFaceTongue => 'وجه مطلّع لسانه';

  @override
  String get backupAndSync => 'النسخ الاحتياطي والمزامنة';

  @override
  String get backupAndSyncLine => 'احفظ بياناتك بملف، أو رجّعها منه';

  @override
  String get backupAndSyncLineBoth => 'بياناتك على كل أجهزتك، أو بملف';

  @override
  String get backup => 'النسخ الاحتياطي';

  @override
  String get backupSave => 'حفظ نسخة احتياطية';

  @override
  String get backupSaveLine => 'السجل والإشارات والإضافات والإعدادات بملف واحد';

  @override
  String get backupRestoreFrom => 'استعادة من ملف';

  @override
  String get backupRestoreFromLine => 'بتشوف أول شي شو فيه';

  @override
  String get backupUndo => 'التراجع عن آخر استعادة';

  @override
  String get backupUndoLine => 'متاح لحتى يتسكّر SkyStream';

  @override
  String get backupProtect => 'الحماية بكلمة مرور';

  @override
  String get backupOpenNote =>
      'أي حدا عنده الملف فيه يقراه. لهيك ما منحفظ فيه بيانات تسجيل دخولك، ولا مفاتيح API، ولا روابط الملحقات، ولا اللي حفظته الإضافات.';

  @override
  String get backupSealedNote =>
      'كل شي بينحفظ بالملف، وبيانات تسجيل دخولك كمان. ما حدا فيه يفتحه بدون كلمة المرور، وما في طريقة لإعادة تعيينها.';

  @override
  String get backupPasswordAgain => 'كلمة المرور مرة تانية';

  @override
  String backupPasswordShort(int count) {
    return 'أقل عدد أحرف: $count';
  }

  @override
  String get backupPasswordDiffers => 'كلمة المرور مو نفسها بالمرتين';

  @override
  String get backupNobody => 'اختار ملف شخصي';

  @override
  String get backupSaveShort =>
      'في بيانات تسجيل دخول أو مفتاح ما قدرنا نقراهم، لهيك مو موجودين بالملف.';

  @override
  String get backupSaved => 'تم حفظ النسخة الاحتياطية';

  @override
  String get backupSaveFailed => 'ما قدرنا نحفظ النسخة الاحتياطية';

  @override
  String backupNoneFound(String folder) {
    return 'ما في بـ $folder نسخة احتياطية يقدر SkyStream يشوفها';
  }

  @override
  String get backupOtherFile => 'اختار ملف تاني';

  @override
  String get backupNoWindow => 'هالجهاز ما فيه نافذة لاختيار الملفات.';

  @override
  String get backupNotOne => 'هالملف مو نسخة احتياطية من SkyStream.';

  @override
  String get backupNewer =>
      'هالنسخة الاحتياطية من إصدار SkyStream أحدث. حدّث التطبيق أول شي.';

  @override
  String get backupDamaged => 'هالنسخة الاحتياطية خربانة أو مو كاملة.';

  @override
  String get backupTooLarge => 'الحجم أكبر من المسموح لنسخة احتياطية.';

  @override
  String get backupOpenHelp =>
      'هالنسخة الاحتياطية محمية. اكتب كلمة المرور اللي انحفظت فيها.';

  @override
  String get backupOpen => 'فتح النسخة الاحتياطية';

  @override
  String get backupWrongPassword => 'هاي مو كلمة مرور النسخة الاحتياطية';

  @override
  String get backupRestore => 'استعادة';

  @override
  String backupFrom(String system, String date) {
    return 'نسخة SkyStream الاحتياطية من $system، $date';
  }

  @override
  String backupFromDate(String date) {
    return 'نسخة SkyStream الاحتياطية، $date';
  }

  @override
  String get backupTrust =>
      'لا تعمل استعادة إلا من نسخة احتياطية عملتها بنفسك أو بتوثق فيها.';

  @override
  String get backupHistory => 'السجل وعلامات المشاهدة';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count عنوان',
      many: '$count عنوان',
      few: '$count عناوين',
      two: 'عنوانين',
      one: 'عنوان واحد',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count حلقة',
      many: '$count حلقة',
      few: '$count حلقات',
      two: 'حلقتين',
      one: 'حلقة وحدة',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count مستودع',
      many: '$count مستودع',
      few: '$count مستودعات',
      two: 'مستودعين',
      one: 'مستودع واحد',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'المشغل والترجمة والشبكة وغيرهم';

  @override
  String get backupAccountsHold =>
      'بيانات تسجيل الدخول وكلمات المرور ومفاتيح API';

  @override
  String get backupAccountsNone => 'بس بنسخة احتياطية محمية بكلمة مرور';

  @override
  String get backupNone => 'مو موجود بهالنسخة الاحتياطية';

  @override
  String get backupHere => 'البيانات الموجودة هلق على هالجهاز';

  @override
  String get backupKeep => 'خلي الموجود وضيف';

  @override
  String get backupKeepNote =>
      'كل شي هون بيضل. وإذا في شي موجود هون وبالنسخة الاحتياطية كمان، منعتمد الأحدث.';

  @override
  String get backupReplace => 'استبدال';

  @override
  String get backupNotWhole =>
      'في جزء من هالملف ناقص أو ما بينقرا. لهيك فيك بس تضيفه على اللي هون، وما بينستبدل شي.';

  @override
  String get backupReplaceNote =>
      'كل شي بتختاره بيصير متل ما هو بالنسخة الاحتياطية. واللي مو موجود بالنسخة الاحتياطية بينحذف من هالجهاز.';

  @override
  String get backupReplaceTitle => 'استبدال اللي موجود هون؟';

  @override
  String get backupCanUndo => 'فيك تتراجع عن هالشي لحتى يتسكّر SkyStream.';

  @override
  String get backupRestored => 'تمت استعادة النسخة الاحتياطية';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'انضافوا $count عنصر',
      many: 'انضافوا $count عنصر',
      few: 'انضافوا $count عناصر',
      two: 'انضافوا عنصرين',
      one: 'انضاف عنصر واحد',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'تغيّروا $count عنصر',
      many: 'تغيّروا $count عنصر',
      few: 'تغيّروا $count عناصر',
      two: 'تغيّروا عنصرين',
      one: 'تغيّر عنصر واحد',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'انحذفوا $count عنصر',
      many: 'انحذفوا $count عنصر',
      few: 'انحذفوا $count عناصر',
      two: 'انحذفوا عنصرين',
      one: 'انحذف عنصر واحد',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'كل شي كان موجود هون من قبل.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ما قدرنا نقرا $count عنصر.',
      many: 'ما قدرنا نقرا $count عنصر.',
      few: 'ما قدرنا نقرا $count عناصر.',
      two: 'ما قدرنا نقرا عنصرين.',
      one: 'ما قدرنا نقرا عنصر واحد.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'ضيف هالمستودعات والملحقات من جديد بنفسك، لأن روابطهم مو بالملف: $names';
  }

  @override
  String get backupStartsAnew =>
      'هلق حيسكّر SkyStream ويفتح من جديد، لتشتغل بيانات تسجيل الدخول.';

  @override
  String get backupRestoreFailed =>
      'ما رجع كل شي. جرب مرة تانية، أو تراجع عن الاستعادة من «النسخ الاحتياطي والمزامنة».';

  @override
  String get backupUndoTitle => 'التراجع عن آخر استعادة؟';

  @override
  String get backupUndoBody =>
      'كل شي جابته النسخة الاحتياطية أو غيّرته بيرجع متل ما كان قبل. واللي غيّرته أنت من وقتها بيضل. والإضافات اللي تثبّتت بتضل كمان.';

  @override
  String get backupUndoKeepsAccounts =>
      'بيانات تسجيل دخولك بتضل متل ما هي هلق، لأننا ما قدرنا نقراها كلها قبل الاستعادة.';

  @override
  String get backupUndone => 'تم التراجع عن الاستعادة';

  @override
  String get collections => 'المجموعات';

  @override
  String get collectionsAllBookmarks => 'كل الإشارات';

  @override
  String get collectionNew => 'مجموعة جديدة';

  @override
  String get collectionAdd => 'الإضافة لمجموعة';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count عنوان',
      many: '$count عنوان',
      few: '$count عناوين',
      two: 'عنوانين',
      one: 'عنوان واحد',
      zero: 'لسه ما في عناوين',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'الاسم';

  @override
  String collectionNameFault(int count) {
    return 'اكتب اسم. أقصى عدد أحرف: $count.';
  }

  @override
  String get collectionRename => 'تغيير الاسم';

  @override
  String get collectionChangeOrder => 'تغيير الترتيب';

  @override
  String get collectionOrderByRemote =>
      'اضغط OK لتختار عنوان، وحرّكه بالأسهم، وبعدها اضغط OK مرة تانية.';

  @override
  String get fieldPressOk => 'اضغط OK لتكتب';

  @override
  String get collectionOrderByHand => 'اسحب العناوين ورتّبها متل ما بدك.';

  @override
  String collectionPlace(int number, int count) {
    return '$number من $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'حذف «$name»؟';
  }

  @override
  String get collectionDeleteKeeps => 'العناوين اللي فيها بتضل بإشاراتك.';

  @override
  String get collectionTakeOut => 'شيله من هالمجموعة';

  @override
  String collectionAdded(String name) {
    return 'انضاف لـ «$name»';
  }

  @override
  String collectionTakenOut(String name) {
    return 'انشال من «$name»';
  }

  @override
  String get collectionEmpty =>
      'لتضيف عنوان، اختار «الإضافة لمجموعة» من قائمته.';

  @override
  String get sync => 'المزامنة';

  @override
  String get syncLine =>
      'السجل والإشارات وعلامات المشاهدة والإضافات والإعدادات. كلها بتتشفّر قبل ما تطلع من هالجهاز.';

  @override
  String get syncLater => 'السيرفر مو متاح هلق. التطبيق حيرجع يجرب لحالو.';

  @override
  String get syncWaiting =>
      'تم الربط. افتح SkyStream على جهازك التاني كمان، لتوصل بياناته لهون.';

  @override
  String get syncGone =>
      'المزامنة ما عادت شغالة: يا إما توقفت من جهاز تاني، يا إما هالجهاز ما حدا استعمله من زمان. كل شي موجود هون بيضل. لتكمل، شغّل المزامنة من جديد أو اكتب كود.';

  @override
  String get syncTooOld =>
      'في جهاز تاني عليه إصدار أحدث من SkyStream. حدّث التطبيق على هالجهاز لتكمل المزامنة.';

  @override
  String get syncStuck =>
      'المزامنة ما فيها تكمل: مخزن كلمات المرور بهالجهاز مقفول، أو مساحة التخزين فيه مليانة. التطبيق حيرجع يجرب لحالو.';

  @override
  String get syncHeld =>
      'المزامنة موقفة مؤقتاً، لأن SkyStream ما اشتغل متل ما لازم المرة الماضية. سكّر التطبيق وافتحه من جديد، وبعدها جرب مرة تانية.';

  @override
  String get syncNotKept =>
      'هالجهاز ما قدر يحفظ مفتاح المزامنة. يمكن مخزن كلمات المرور فيه مقفول: فك قفله أو عيد تشغيل الجهاز، وبعدها جرب مرة تانية.';

  @override
  String get syncKeyUnprotected =>
      'التخزين المحمي بهالجهاز ما عم يقبل مفتاح المزامنة من SkyStream، لهيك محفوظ بملف إعدادات التطبيق. واللي بيقرا هالملف (وعلى Mac في برامج تانية فيها تقراه) فيه يشوف شو عم تتشارك أجهزتك ويغيّره.';

  @override
  String get syncYourDevices => 'أجهزتك';

  @override
  String syncSynced(String when) {
    return 'آخر مزامنة: $when';
  }

  @override
  String get syncThisDevice => 'هالجهاز';

  @override
  String get syncPhone => 'موبايل';

  @override
  String get syncTablet => 'تابلت';

  @override
  String get syncTv => 'تلفزيون';

  @override
  String get syncComputer => 'كمبيوتر';

  @override
  String get syncAdd => 'ضيف جهاز';

  @override
  String get syncAddLine => 'اعرض كود لتصوّره أو تكتبه';

  @override
  String get syncPicture => 'رمز QR، وجنبه نفس الكود مكتوب';

  @override
  String get syncScan => 'صوّر رمز QR هاد بالجهاز التاني';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'أو روح هونيك على $settings › $page › $enter واكتب هالكود:';
  }

  @override
  String get syncOnce => 'بيشتغل مرة وحدة بس، خلال 10 دقايق من هلق';

  @override
  String get syncRanOut => 'خلصت مدة هالكود.';

  @override
  String syncCame(String name) {
    return 'تم ربط الجهاز $name';
  }

  @override
  String get syncEnter => 'اكتب كود';

  @override
  String get syncEnterLine => 'من جهاز عليه بياناتك';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'على الجهاز اللي عليه بياناتك، روح على $settings › $page › $add. وبعدها اكتب هون الكود اللي بيطلع على شاشته.';
  }

  @override
  String get syncConnecting => 'عم نربط… ممكن ياخد كم ثانية.';

  @override
  String get syncCodeShort => 'الكود من 12 خانة، أحرف وأرقام';

  @override
  String get syncCodeWrong =>
      'هالكود ما عم يشتغل، أو ما عاد صالح. كل كود بيشتغل مرة وحدة بس ولمدة 10 دقايق: جيب كود جديد من الجهاز التاني.';

  @override
  String get syncTooMany =>
      'صارت المحاولات كتيرة من شبكتك. انطر ساعة، وبعدها جرب مرة تانية.';

  @override
  String get syncTooManyToday =>
      'صارت المحاولات كتيرة من شبكتك اليوم. جرب مرة تانية بكرا.';

  @override
  String get syncFull =>
      'ما في محل لأجهزة جديدة على السيرفر هلق. جرب مرة تانية بغير يوم.';

  @override
  String get syncUnreachable =>
      'ما قدرنا نوصل للسيرفر. تأكد من اتصالك، أو جرب مرة تانية بعدين. ما تغيّر شي.';

  @override
  String get syncAskTitle => 'نشارك بياناتك مع الأجهزة المربوطة بهالكود؟';

  @override
  String get syncAskShared =>
      'من هلق ورايح، هالجهاز والأجهزة المربوطة بالكود بيتشاركوا السجل والإشارات وعلامات المشاهدة والملفات الشخصية والإضافات والإعدادات.';

  @override
  String get syncAskHistories =>
      'السجل اللي هون والسجل اللي هونيك بيصيروا سجل واحد، وما فيك ترجع تفصلهم.';

  @override
  String syncAskProfile(String name) {
    return 'الملف الشخصي $name وأول ملف شخصي هونيك بيصيروا ملف واحد. وسجلاتهم بتصير سجل واحد، وما فيك ترجع تفصلهم.';
  }

  @override
  String get syncAskStays =>
      'بيانات تسجيل الدخول والمفاتيح وكلمات المرور والتحميلات بتضل على هالجهاز بس.';

  @override
  String get syncAskOwn =>
      'كمّل بس إذا كان هالكود طالع على جهاز إلك وهو قدامك هلق. إذا حدا بعتلك ياه، هالشخص حيشوف اللي بتشوفه وبيقدر يغيّره، وإضافاته حتوصل لهالجهاز.';

  @override
  String get syncConnect => 'ربط';

  @override
  String get syncJoined => 'تم الربط. بيانات أجهزتك التانية عم توصل بالخلفية.';

  @override
  String get syncAlready => 'هالجهاز متزامن من قبل';

  @override
  String syncAlreadyLine(String sync) {
    return 'لتربطه بأجهزة تانية، وقّف «$sync» هون أول شي.';
  }

  @override
  String get syncOffTitle => 'نوقّف المزامنة؟';

  @override
  String get syncOffLine =>
      'كل شي على هالجهاز بيضل هون، والأجهزة التانية بتكمل المزامنة بدونه. أو فيك تنهي المزامنة على كل الأجهزة: وقتها بينحذف كل شي محفوظ على السيرفر.';

  @override
  String get syncOffHere => 'هون بس';

  @override
  String get syncOffAll => 'على كل الأجهزة';

  @override
  String get syncAddons => 'لازم تضيفها بنفسك';

  @override
  String syncAddonsBody(String page, String names) {
    return 'روابطها ممكن يكون فيها مفتاح شخصي، لهيك ما منزامنها. ضيفها من «$page»: $names';
  }

  @override
  String get backupOthersToo =>
      'كل شي بيتغيّر هون بيتغيّر كمان على أجهزتك التانية المتزامنة مع هالجهاز.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'لتنقل بياناتك لجهاز تاني، أسهل تشغّل «$sync»: وقتها ما بتحتاج ملف.';
  }

  @override
  String get settingsResetEndsSync =>
      'المزامنة حتوقف على هالجهاز. أجهزتك التانية بيضل عليها كل شي.';

  @override
  String get backupUndoConfirm => 'التراجع عن الاستعادة';

  @override
  String get discordStatus => 'الحالة على Discord';

  @override
  String get discordStatusLine => 'بتعرض لرفقاتك على Discord شو شغّال عندك';

  @override
  String get forYou => 'مختارات إلك';

  @override
  String get forYouLine => 'صف بـ «الرئيسية» مختار حسب مشاهداتك وإشاراتك';

  @override
  String get notInterested => 'ما بيهمني';

  @override
  String accountPageHelpOpen(String service) {
    return 'افتح صفحة $service واسمح لـ SkyStream هونيك.';
  }

  @override
  String get accountPageHelpTv =>
      'صوّر رمز QR بموبايلك، أو افتح الرابط على أي جهاز. وبعدها اسمح لـ SkyStream هونيك.';

  @override
  String accountPageNoBrowser(String address) {
    return 'ما فتح ولا متصفح. افتح $address على أي جهاز.';
  }

  @override
  String get accountTmdbKeeps => 'قائمة مشاهدتك وتقييماتك بيضلوا عند TMDB.';

  @override
  String get tmdbWatchlist => 'قائمة مشاهدة TMDB';

  @override
  String get tmdbWatchlistAdd => 'الإضافة لقائمة مشاهدة TMDB';

  @override
  String get tmdbWatchlistRemove => 'الحذف من قائمة مشاهدة TMDB';

  @override
  String get tmdbWatchlistEmpty =>
      'لتضيف عنوان، اختار «الإضافة لقائمة مشاهدة TMDB» من قائمته.';

  @override
  String get tmdbRate => 'التقييم على TMDB';

  @override
  String get tmdbRatingRemove => 'شيل التقييم';

  @override
  String get tmdbRatingRemoved => 'انشال التقييم';

  @override
  String tmdbStars(int count) {
    return '$count من 10 نجوم';
  }

  @override
  String get debridServiceNames => 'Real-Debrid، AllDebrid، TorBox';

  @override
  String get importNewsDone => 'هلق صار كل شي هون';

  @override
  String get importNewsNotThisTime => 'ما زبطت هالمرة كمان';

  @override
  String get importNewsStartsAnew =>
      'هلق حيسكّر SkyStream ويفتح من جديد، ليبيّن يلي انتقل.';

  @override
  String get titleOfflineSaved => 'ما في نت · عم تظهر تحميلاتك';

  @override
  String get server => 'السيرفر';

  @override
  String get serverLineOurs =>
      'المزامنة والمشاهدات الجماعية بتمر عبر سيرفر SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'المزامنة والمشاهدات الجماعية بتمر عبر $server';
  }

  @override
  String get serverLineNone => 'للمزامنة والمشاهدات الجماعية: سيرفر خاص فيك';

  @override
  String get serverHelp =>
      'SkyStream بيشفّر كل شي قبل ما يطلع من هالجهاز. إذا ما بدك تستخدم سيرفر SkyStream، فيك تشغّل سيرفر خاص فيك على الإنترنت ببلاش.';

  @override
  String get serverGuide => 'كيف بتجهّز سيرفر';

  @override
  String get serverUse => 'استخدم هالسيرفر';

  @override
  String get serverUseOurs => 'استخدم سيرفر SkyStream';

  @override
  String get serverWantsHttps => 'برّا شبكة البيت لازم العنوان يبدا بـ https.';

  @override
  String get serverNotReached =>
      'السيرفر ما عم يرد. تأكد من العنوان ومن اتصالك.';

  @override
  String get serverOther => 'في شي على هالعنوان، بس مو سيرفر لـ SkyStream.';

  @override
  String get serverUnready =>
      'هالسيرفر مو جاهز بالكامل، أو قديم كتير. شغّل تجهيزه على كمبيوترك مرة تانية.';

  @override
  String get serverMoveTitle => 'بدك تترك المزامنة الحالية لهالجهاز؟';

  @override
  String get serverMoveBody =>
      'هالجهاز بيبلش مزامنة جديدة عبر السيرفر التاني. كل شي على هالجهاز بيضل. وأجهزتك التانية بتكمل سوا بدونه. ضيفها بعدين على المزامنة الجديدة.';

  @override
  String syncAskServer(String server) {
    return 'مزامنة الأجهزة التانية بتمر عبر السيرفر $server، مو عبر سيرفر SkyStream. وقتها هالجهاز كمان بيستخدم هداك السيرفر، وللمشاهدات الجماعية كمان.';
  }

  @override
  String get syncAskServerOurs =>
      'مزامنة الأجهزة التانية بتمر عبر سيرفر SkyStream. وقتها هالجهاز بيرجع يستخدمه، وللمشاهدات الجماعية كمان.';

  @override
  String syncOtherServer(String server) {
    return 'إذا جهازك التاني بيستخدم سيرفر تاني، اختار نفس السيرفر هون أول شي من «$server».';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'إذا بدك تكتب الكود، دخّل هالسيرفر هونيك أول شي بـ «$row»: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'بدك تتصل بـ $server؟';
  }

  @override
  String get partyAskBody =>
      'هالمشاهدة الجماعية مو على سيرفر SkyStream، على سيرفر حدا مشغّله بنفسه. اللي مشغّله بيشوف عنوانك على الإنترنت وإيمتى بتكون موجود، بس ما بيشوف عناوين اللي عم تشوفه ولا الأسماء ولا الرسائل. كمّل بس إذا بتعرف مين عزمك.';

  @override
  String partyOn(String server) {
    return 'هالمشاهدة الجماعية على السيرفر $server.';
  }

  @override
  String get partyInviteLine =>
      'ابعت الدعوة للباقيين، أو خليهم يصوّروا رمز QR. الكود لحاله ما بيكفي.';

  @override
  String get partyInviteCopy => 'نسخ الدعوة';

  @override
  String partyInvitationLink(String title, String link) {
    return 'خلينا نشوف $title سوا على SkyStream. افتح هالرابط، أو افتح الإعدادات بـ SkyStream، واختار «الانضمام بكود»، والصقه هونيك: $link';
  }

  @override
  String get partyPasteInvitation =>
      'إذا كانت على سيرفر خاص فيها، الصق الدعوة كلها هون.';

  @override
  String get partyTryOurs => 'دوّر على سيرفر SkyStream';

  @override
  String get titleDownloadOnMobileData => 'عم تستعمل بيانات الموبايل.';
}
