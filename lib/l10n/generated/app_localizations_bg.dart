// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Bulgarian (`bg`).
class AppLocalizationsBg extends AppLocalizations {
  AppLocalizationsBg([String locale = 'bg']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Български';

  @override
  String get home => 'Начало';

  @override
  String get search => 'Търсене';

  @override
  String get explore => 'Разгледайте';

  @override
  String get exploreAnime => 'Разгледай аниме';

  @override
  String get library => 'Библиотека';

  @override
  String get settings => 'Настройки';

  @override
  String get extensions => 'Разширения';

  @override
  String get retry => 'Повторение';

  @override
  String get factoryReset => 'Пълно нулиране';

  @override
  String get startupError => 'Грешка при стартиране';

  @override
  String get general => 'Общи';

  @override
  String get recordWatchHistory => 'История на гледане';

  @override
  String get fullScreenMode => 'Цял екран';

  @override
  String get defaultHomeScreen => 'Начален екран по подразбиране';

  @override
  String get player => 'Плейър';

  @override
  String get defaultPlayer => 'Плейър по подразбиране';

  @override
  String get leftGesture => 'Ляв жест';

  @override
  String get rightGesture => 'Десен жест';

  @override
  String get doubleTapToSeek => 'Двойно потупване за превъртане';

  @override
  String get swipeToSeek => 'Плъзгане за превъртане';

  @override
  String get seekDuration => 'Стъпка на превъртане';

  @override
  String get defaultResizeMode => 'Режим на преоразмеряване';

  @override
  String get hardwareDecoding => 'Хардуерно декодиране';

  @override
  String get network => 'Мрежа';

  @override
  String get dnsOverHttps => 'DNS върху HTTPS';

  @override
  String get dohProvider => 'DoH доставчик';

  @override
  String get githubProxy => 'GitHub прокси';

  @override
  String get githubProxySubtitle =>
      'Насочвайте изтеглянията на разширения през jsDelivr, за да заобиколите блокировки от доставчика.';

  @override
  String get manageExtensions => 'Управление на разширения';

  @override
  String get resetDataKeepExtensions =>
      'Нулиране на данни (запазване на разширения)';

  @override
  String get developer => 'Разработчик';

  @override
  String get developerOptions => 'Опции за разработчици';

  @override
  String get about => 'Относно';

  @override
  String get version => 'Версия';

  @override
  String get openSourceLicences => 'Лицензи за отворен код';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream е свободен софтуер с лиценз GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 Сътрудниците на SkyStream.\nSkyStream е свободен софтуер: можете да го разпространявате и променяте според условията на GNU General Public License, версия 3. Предоставя се БЕЗ НИКАКВА ГАРАНЦИЯ. Изходният код е на github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Активирано';

  @override
  String get disabled => 'Деактивирано';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Присъединете се към нашия сървър';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Присъединете се към нашия канал';

  @override
  String developedBy(String name) {
    return 'Разработено от $name';
  }

  @override
  String get system => 'Системна';

  @override
  String get dark => 'Тъмна';

  @override
  String get light => 'Светла';

  @override
  String get later => 'По-късно';

  @override
  String get updateNow => 'Актуализирай сега';

  @override
  String get save => 'Запази';

  @override
  String get cancel => 'Отказ';

  @override
  String get close => 'Затвори';

  @override
  String get delete => 'Изтрий';

  @override
  String get viewDetails => 'Виж детайли';

  @override
  String get clearAll => 'Изчисти всичко';

  @override
  String get all => 'Всички';

  @override
  String get none => 'Нищо';

  @override
  String get confirmDownload => 'Потвърди изтеглянето';

  @override
  String get downloadNow => 'Изтегли сега';

  @override
  String get downloadUnavailable => 'Недостъпно';

  @override
  String get selectAnotherSource => 'Избери друг';

  @override
  String get watchHistoryCleared => 'Историята е изчистена';

  @override
  String get downloadingUpdate => 'Изтегляне на актуализация…';

  @override
  String updateAvailableTag(String tag) {
    return 'Налична актуализация: $tag';
  }

  @override
  String get selectProviderToStart => 'Изберете доставчик, за да започнете';

  @override
  String get continueWatching => 'Продължи гледането';

  @override
  String get noInternetConnection => 'Няма интернет връзка';

  @override
  String get goToDownloads => 'Към изтеглянията';

  @override
  String get selectProvider => 'Избери доставчик';

  @override
  String get searchHint => 'Търсене на филми, сериали…';

  @override
  String get recentSearches => 'Последни търсения';

  @override
  String removeFromSearchHistory(String query) {
    return 'Премахни „$query“ от историята на търсене';
  }

  @override
  String get noResultsFound => 'Няма намерени резултати.';

  @override
  String get popularMovies => 'Популярни филми';

  @override
  String get popularTVShows => 'Популярни сериали';

  @override
  String get newMovies => 'Нови филми';

  @override
  String get newTVShows => 'Нови сериали';

  @override
  String get featuredMovies => 'Препоръчани филми';

  @override
  String get featuredTVShows => 'Препоръчани сериали';

  @override
  String get downloads => 'Изтегляния';

  @override
  String get bookmarks => 'Отметки';

  @override
  String get noDownloadsYet => 'Все още няма изтегляния';

  @override
  String get deleteAll => 'Изтрий всичко';

  @override
  String get completed => 'Завършено';

  @override
  String get statusFinished => 'Завършено';

  @override
  String get statusFailed => 'Неуспешно';

  @override
  String get statusCanceled => 'Отказано';

  @override
  String get statusPaused => 'Пауза';

  @override
  String get language => 'Език';

  @override
  String get english => 'Английски';

  @override
  String get hindi => 'Хинди';

  @override
  String get kannada => 'Каннада';

  @override
  String get unknown => 'Неизвестен';

  @override
  String get on => 'Вкл';

  @override
  String get off => 'Изкл';

  @override
  String get resetDataSubtitle => 'Изчисти настройки и БД, запази плъгини';

  @override
  String get factoryResetSubtitle =>
      'Изтрий всички данни, настройки и разширения';

  @override
  String get developerOptionsSubtitle => 'Инструменти за разработка';

  @override
  String get loading => 'Зареждане…';

  @override
  String get sec => 'сек';

  @override
  String get min => 'мин';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Назад с $count секунди',
      one: 'Назад с $count секунда',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Напред с $count секунди',
      one: 'Напред с $count секунда',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Вграден плейър';

  @override
  String get customNotSet => 'Персонализиран (не е зададен)';

  @override
  String get left => 'ляв';

  @override
  String get right => 'десен';

  @override
  String size(int size) {
    return 'Размер: $size';
  }

  @override
  String get background => 'Фон';

  @override
  String get customDohUrlLabel => 'Персонализиран DoH URL';

  @override
  String get enterCustomDohUrl => 'Въведете ваш DoH URL';

  @override
  String get resetDataDialogTitle => 'Нулиране на данни?';

  @override
  String get resetDataDialogContent =>
      'Това ще изчисти Настройки, Отметки и История. Инсталираните разширения НЯМА да бъдат изтрити.';

  @override
  String get factoryResetDialogTitle => 'Пълно нулиране?';

  @override
  String get factoryResetDialogContent =>
      'Това ще изтрие ВСИЧКО: отметки, история, настройки и ВСИЧКИ разширения. Не може да бъде отменено.';

  @override
  String get synopsis => 'Синопсис';

  @override
  String get noDescription => 'Няма описание.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Това видео вече е изтеглено. Какво искате да направите?';

  @override
  String get playNow => 'Гледай сега';

  @override
  String get upNext => 'Следва';

  @override
  String get no => 'Не';

  @override
  String get downloadPaused => 'Изтеглянето е на пауза';

  @override
  String get downloading => 'Изтегляне';

  @override
  String get speed => 'Скорост';

  @override
  String get remaining => 'Оставащо';

  @override
  String get resume => 'Продължи';

  @override
  String get pause => 'Пауза';

  @override
  String get subtitles => 'Субтитри';

  @override
  String get options => 'Опции';

  @override
  String get noSubtitlesFound => 'Няма субтитри';

  @override
  String get playbackSpeed => 'Скорост на възпроизвеждане';

  @override
  String get resetDelay => 'Нулирай закъснението';

  @override
  String get resetToDefault => 'По подразбиране';

  @override
  String get fontSize => 'Размер на шрифта';

  @override
  String get textColor => 'Цвят на текста';

  @override
  String get backgroundColor => 'Цвят на фона';

  @override
  String get searchSubtitleNameHint => 'Име на субтитри…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Премахване на $repoName?';
  }

  @override
  String get addRepository => 'Добави хранилище';

  @override
  String get installed => 'Инсталирано';

  @override
  String get repositories => 'Хранилища';

  @override
  String get install => 'Инсталирай';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Инсталиране на $pluginName от това хранилище?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'Сегашното ви копие е от $source. На негово място ще се инсталира версия $version от хранилището $repoName и след това актуализациите ще идват само от $repoName.';
  }

  @override
  String get error => 'Грешка';

  @override
  String get ok => 'ОК';

  @override
  String get movies => 'Филми';

  @override
  String get series => 'Сериали';

  @override
  String get anime => 'Аниме';

  @override
  String get liveStreams => 'ТВ на живо';

  @override
  String get debug => 'ДЕБЪГ';

  @override
  String get startOver => 'Започни отначало';

  @override
  String get goBack => 'Назад';

  @override
  String get restartApp => 'Рестартиране на приложението';

  @override
  String get resolving => 'Разрешаване…';

  @override
  String get downloaded => 'Изтеглено';

  @override
  String get download => 'Изтегли';

  @override
  String get streamUrl => 'URL на стрийм';

  @override
  String get play => 'Пуснете';

  @override
  String pausedAt(String time) {
    return 'Пауза на $time';
  }

  @override
  String get confirmClearHistory => 'Изчистване на цялата история?';

  @override
  String seasonWithNumber(Object number) {
    return 'Сезон $number';
  }

  @override
  String get starting => 'Стартиране…';

  @override
  String percentWatched(int percent) {
    return '$percent% изгледани';
  }

  @override
  String get sub => 'Суб';

  @override
  String get dub => 'Дуб';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label С$season Е$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label Е$episode';
  }

  @override
  String get debugTools => 'Инструменти за дебъг';

  @override
  String get playLocalVideo => 'Локално видео';

  @override
  String get playLocalVideoSubtitle => 'Пуснете файл от устройството';

  @override
  String get streamUrlSubtitle => 'Пуснете от URL';

  @override
  String get streamTorrent => 'Торент стрийм';

  @override
  String get streamTorrentSubtitle => 'Изберете торент файл';

  @override
  String get enterVideoUrlHint => 'URL (http, magnet и т.н.)';

  @override
  String get networkStream => 'Мрежов стрийм';

  @override
  String removedFromHistory(String title) {
    return 'Премахнато: $title';
  }

  @override
  String get custom => 'Персонализирано';

  @override
  String get removeFromHistory => 'Премахни от историята';

  @override
  String get live => 'НА ЖИВО';

  @override
  String get volume => 'Сила на звука';

  @override
  String get decrease => 'Намали';

  @override
  String get increase => 'Увеличи';

  @override
  String get brightness => 'Яркост';

  @override
  String get fit => 'Побиране';

  @override
  String get zoom => 'Увеличение';

  @override
  String get stretch => 'Разтягане';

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
    return 'Източник за $playerName';
  }

  @override
  String get goToExtensions => 'Отидете на разширения';

  @override
  String get availableSources => 'Налични източници';

  @override
  String get seasons => 'Сезони';

  @override
  String get episodes => 'Епизоди';

  @override
  String get selectSourceToPlay =>
      'Изберете източник от „Налични източници“, за да гледате.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString епизода',
      one: '1 епизод',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Няма открити епизоди';

  @override
  String get local => 'Локален';

  @override
  String get remote => 'отдалечен';

  @override
  String get torrent => 'Торент';

  @override
  String get unlock => 'Отключване';

  @override
  String get lock => 'Заключване';

  @override
  String get sources => 'Източници';

  @override
  String get tracks => 'Записи';

  @override
  String get content => 'Съдържание';

  @override
  String get stats => 'Статистика';

  @override
  String get resize => 'Размер';

  @override
  String get next => 'Следващ';

  @override
  String get previous => 'Предишен';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Завъртане';

  @override
  String get windowed => 'Прозорец';

  @override
  String get fullscreen => 'Цял екран';

  @override
  String get movieDetails => 'Детайли';

  @override
  String get showDetails => 'Детайли за сериала';

  @override
  String get tagline => 'Таглайн';

  @override
  String get status => 'Статус';

  @override
  String get releaseDate => 'Премиера';

  @override
  String get firstAirDate => 'Първо излъчване';

  @override
  String get originalLanguage => 'Оригинален език';

  @override
  String get originCountry => 'Държава';

  @override
  String get budgetLabel => 'Бюджет';

  @override
  String get revenueLabel => 'Приходи';

  @override
  String get paused => 'Пауза';

  @override
  String get watched => 'Гледано';

  @override
  String get watching => 'Гледане';

  @override
  String get lastWatched => 'Последно';

  @override
  String get movie => 'Филм';

  @override
  String get director => 'Режисьор';

  @override
  String get creator => 'Създател';

  @override
  String get showMore => 'Още';

  @override
  String get showLess => 'По-малко';

  @override
  String get viewAll => 'Всички';

  @override
  String get serverError => 'Грешка в сървъра.';

  @override
  String get generalError => 'Грешка.';

  @override
  String get skip => 'Пропусни';

  @override
  String get skipIntro => 'Пропусни началото';

  @override
  String get skipOutro => 'Пропусни финала';

  @override
  String get skipRecap => 'Пропусни резюмето';

  @override
  String get goLive => 'На живо';

  @override
  String get dismiss => 'Затвори';

  @override
  String get trying => 'Опитване';

  @override
  String get failed => 'Неуспешно';

  @override
  String get selected => 'Избрано';

  @override
  String get playing => 'Възпроизвеждане';

  @override
  String get pending => 'Изчакване';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'Предпочитание за качество при Wi-Fi и кабелна мрежа';

  @override
  String get mobileQualityPreference =>
      'Предпочитание за качество при мобилни данни';

  @override
  String get anyNoPreference => 'Без предпочитание';

  @override
  String get accounts => 'Акаунти';

  @override
  String get connectionFailed => 'Връзката неуспешна';

  @override
  String get username => 'Потребителско име';

  @override
  String get password => 'Парола';

  @override
  String get apiKey => 'API ключ';

  @override
  String get email => 'Имейл';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Въведете данните от акаунта си за по-високи лимити и субтитри без реклами.';

  @override
  String get subDlAuthSubtitle =>
      'Въведете своя SubDL API ключ или го вземете чрез акаунта си по-долу.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource работи веднага, но за по-голяма надеждност можете да добавите собствен официален API ключ вместо вградения.';

  @override
  String get qualityNotGuaranteed =>
      'Качеството не е гарантирано. Източниците се подреждат според това предпочитание, а източник с няколко качества се възпроизвежда в него или в най-близкото по-ниско. Възпроизвеждането зависи от това, което доставчикът реално предлага.';

  @override
  String get keepSourcesOriginalOrder =>
      'Запази първоначалния ред на източниците';

  @override
  String get openLink => 'Отвори линка';

  @override
  String get diagnostics => 'Диагностика';

  @override
  String get viewLogs => 'Преглед на логове';

  @override
  String get viewLogsSubtitle =>
      'Преглед на активността на приложението и грешки';

  @override
  String get clearCache => 'Изчисти кеша за изображения и видео';

  @override
  String get clearCacheSubtitle =>
      'Освобождава мястото, заето от кеширани изображения и видеа';

  @override
  String get clearCacheDialogTitle => 'Изчистване на кеша?';

  @override
  String get clearCacheDialogContent =>
      'Това ще изтрие кешираните изображения и видеофайлове. Изтеглянията, настройките, историята и разширенията ви остават.';

  @override
  String get clearCacheNow => 'Изчисти кеша';

  @override
  String get cacheCleared => 'Кешът е изчистен';

  @override
  String get calculating => 'Изчисляване…';

  @override
  String get playerControls => 'Контроли на плейъра';

  @override
  String get playerControlsSubtitle =>
      'Показване или скриване на бутоните в плейъра';

  @override
  String get showPip => 'Бутон за картина в картината';

  @override
  String get showResize => 'Бутон за размер';

  @override
  String get showRotate => 'Бутон за завъртане';

  @override
  String get showPlaybackSpeed => 'Бутон за скорост на възпроизвеждане';

  @override
  String get showVolume => 'Бутон за сила на звука';

  @override
  String get showEpisodeNavigation => 'Бутони за предишен и следващ епизод';

  @override
  String get playerNothingToPlay => 'Няма нищо за възпроизвеждане.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Източниците не можаха да се заредят: $error';
  }

  @override
  String get playerResolutionCancelled => 'Отказано.';

  @override
  String get playerNoStreamsFound => 'Няма намерени източници.';

  @override
  String get playerDrmWidevine =>
      'Този източник използва Widevine DRM и изисква лицензен модул, какъвто този плейър няма.';

  @override
  String get playerDrmPlayReady =>
      'Този източник използва PlayReady DRM и изисква лицензен модул, какъвто този плейър няма.';

  @override
  String get playerDrmLicenceServer =>
      'Този източник изисква ключ за декриптиране от лицензен сървър, но сървърът не даде използваем ключ.';

  @override
  String get playerDrmUnknown =>
      'Този източник е криптиран и няма използваем ключ за декриптиране.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Неуспешно възпроизвеждане: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Нито един от $count източника не се възпроизвежда.',
      one: 'Единственият източник не се възпроизвежда.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Нито един от $count източника не се възпроизвежда – $reason',
      one: 'Единственият източник не се възпроизвежда – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Подготовка на торента…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return 'Пиъри: $connected/$total · $speed · изтеглени $loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared =>
      'торентът не можа да се подготви';

  @override
  String get playerReasonNoPlayableAddress =>
      'източникът няма адрес за възпроизвеждане';

  @override
  String get playerReasonLiveFeedDropped =>
      'предаването на живо прекъсна няколко пъти';

  @override
  String get playerReasonStreamEndedEarly => 'видеото свърши твърде рано';

  @override
  String get playerReasonPlaybackError => 'грешка при възпроизвеждане';

  @override
  String get playerReasonSourceStoppedResponding =>
      'източникът спря да отговаря';

  @override
  String get playerReasonSourceNeverStarted => 'източникът така и не започна';

  @override
  String get playerReasonNetworkDropped => 'мрежата прекъсна';

  @override
  String get playerSourceReachable => 'Достъпен';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'видеото свърши, преди да започне';

  @override
  String playerFinished(String title) {
    return 'Изгледахте „$title“';
  }

  @override
  String get playerReconnecting => 'Повторно свързване…';

  @override
  String get playerWaitingForNetwork => 'Изчакване на мрежата…';

  @override
  String get torrentStats => 'Статистика на торента';

  @override
  String get original => 'Оригинален';

  @override
  String playerTrackNumber(int id) {
    return 'Запис $id';
  }

  @override
  String get subtitleDelay => 'Закъснение на субтитрите';

  @override
  String get playerSourceRestoredPrevious =>
      'Този източник не се възпроизвежда. Върнат е предишният.';

  @override
  String get playerTorrentFileNotReady =>
      'Този файл още не е готов за възпроизвеждане.';

  @override
  String get torrentFiles => 'Файлове в торента';

  @override
  String get audio => 'Аудио';

  @override
  String get noAudioTracksReported => 'Няма данни за аудио записи';

  @override
  String get loadSubtitleFile => 'Зареди файл със субтитри';

  @override
  String get searchSubtitlesOnline => 'Търсене онлайн';

  @override
  String get subtitleLanguage => 'Език на субтитрите';

  @override
  String subtitleSearchFailed(String error) {
    return 'Неуспешно търсене: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Потърсете заглавие, за да намерите субтитри за него.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Няма намерени субтитри. Опитайте с друго заглавие или език или проверете връзката си.';

  @override
  String get seedsPeers => 'Сийдъри / пиъри';

  @override
  String get subtitleAppearanceNote =>
      'Промените се виждат веднага. Докато върви видео, можете да ги правите и от „Стил на субтитрите“ в раздела „Субтитри“ на плейъра.';

  @override
  String get textSize => 'Размер на текста';

  @override
  String get subtitleTextColour => 'Цвят на текста';

  @override
  String get resetSubtitleAppearance => 'Нулирай вида на субтитрите';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Обратно към бял текст с размер 22';

  @override
  String get subtitlePreviewSample => 'Жълтата дюля беше щастлива';

  @override
  String get colorWhite => 'Бял';

  @override
  String get colorYellow => 'Жълт';

  @override
  String get colorCyan => 'Циан';

  @override
  String get colorGreen => 'Зелен';

  @override
  String get colorMagenta => 'Магента';

  @override
  String get colorRed => 'Червен';

  @override
  String get colorBlack => 'Черен';

  @override
  String get colorDarkGrey => 'Тъмносив';

  @override
  String get subtitleStyle => 'Стил на субтитрите';

  @override
  String get subtitleBackgroundOpacity => 'Плътност на фона';

  @override
  String get subtitleOutline => 'Контур';

  @override
  String get subtitleOutlineNone => 'Без';

  @override
  String get subtitleOutlineThin => 'Тънък';

  @override
  String get subtitleOutlineNormal => 'Нормален';

  @override
  String get subtitleOutlineThick => 'Дебел';

  @override
  String get subtitlePosition => 'Позиция';

  @override
  String get subtitlePositionBottom => 'Долу';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Получер';

  @override
  String get subtitleFont => 'Шрифт';

  @override
  String get subtitleFontDefault => 'По подразбиране';

  @override
  String get subtitleFontSerif => 'Серифен';

  @override
  String get subtitleFontMonospace => 'Моноширинен';

  @override
  String get subtitleTextOpacity => 'Плътност на текста';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Кодиране';

  @override
  String get subtitleEncodingAuto => 'Авто';

  @override
  String get subtitleEncodingCentralEuropean => 'Централноевропейско';

  @override
  String get subtitleEncodingCyrillic => 'Кирилица';

  @override
  String get subtitleEncodingWestern => 'Западноевропейско';

  @override
  String get subtitleEncodingGreek => 'Гръцко';

  @override
  String get subtitleEncodingTurkish => 'Турско';

  @override
  String get subtitleEncodingHebrew => 'Иврит';

  @override
  String get subtitleEncodingArabic => 'Арабско';

  @override
  String get subtitleEncodingBaltic => 'Балтийско';

  @override
  String get subtitleEncodingVietnamese => 'Виетнамско';

  @override
  String get stepperDecrease => 'Намали';

  @override
  String get stepperIncrease => 'Увеличи';

  @override
  String get playerNowPlaying => 'Възпроизвежда се';

  @override
  String get playerQualityFilterDropped =>
      'Нищо не отговаря на предпочитаното качество, затова са показани всички източници.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count сийдъра',
      one: '$count сийдър',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Файлове';

  @override
  String playerSeasonEpisode(int season, int episode) {
    return 'С$season Е$episode';
  }

  @override
  String playerEpisodeNumber(int episode) {
    return 'Е$episode';
  }

  @override
  String playerRuntimeMinutes(int count) {
    return '$count мин';
  }

  @override
  String get audioDelay => 'Закъснение на звука';

  @override
  String get subtitleSearchTitleFallback =>
      'Няма нищо по ID на това заглавие. Показани са съвпадения по име.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Няма субтитри за този епизод. Тези са за целия сезон, затова проверете номера на епизода в името на файла.';

  @override
  String get sourcesSearching => 'Търсене в скрейпърите…';

  @override
  String get sourcesEmptyFiltered =>
      'Няма източници, отговарящи на текущите филтри.';

  @override
  String get sourcesEmptyAllFailed =>
      'Всички скрейпъри се провалиха. Проверете връзката си или ги обновете.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Няма намерени източници. Скрейпъри с грешка: $failed от $total.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Никой от вашите скрейпъри няма това заглавие.';

  @override
  String get subtitleDefault => 'Субтитри по подразбиране';

  @override
  String get subtitleDefaultAuto => 'Авто';

  @override
  String get subtitleDefaultAutoDetail =>
      'Видеото започва със субтитрите, които избира източникът, по възможност на вашия език за субтитри.';

  @override
  String get subtitleDefaultOffDetail =>
      'Видеото започва без субтитри. Пак можете да ги включите от менюто „Субтитри“ в плейъра.';

  @override
  String get audioLanguage => 'Език на звука';

  @override
  String get audioLanguageAuto => 'Авто';

  @override
  String get audioLanguageAutoDetail =>
      'Видеото започва със звука, който избира източникът.';

  @override
  String get networkBuffer => 'Мрежов буфер';

  @override
  String playerGettingLinks(String plugin) {
    return 'Търсене на източници от $plugin…';
  }

  @override
  String get playerSourceChecking => 'Проверка…';

  @override
  String get playerSourceOpening => 'Отваряне…';

  @override
  String get playerSourceNotChecked => 'Непроверен';

  @override
  String get playerReasonNoAnswer => 'линкът не отговаря';

  @override
  String get playerSourceUnplayable => 'Не се пуска';

  @override
  String get playerSourceCannotSeek => 'Без превъртане';

  @override
  String get playerSourceNotVideo => 'Не е видео';

  @override
  String get nuvioPlugins => 'Плъгини за Nuvio';

  @override
  String get stremioAddons => 'Добавки Stremio';

  @override
  String get addonSourcesSearchTooltip => 'Търсене в източниците';

  @override
  String get addonSourcesCloseSearchTooltip => 'Затвори търсенето';

  @override
  String get addonSourcesSearchHint => 'Добавка, доставчик, качество…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'Разширения за CloudStream';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Инсталиране и управление на разширения за CloudStream (.cs3)';

  @override
  String get cloudStreamOn =>
      'Доставчиците от инсталираните разширения се показват в „Начало“, в търсенето и в списъка с доставчици.';

  @override
  String get cloudStreamOff =>
      'Изключено: разширенията за CloudStream не се зареждат, а доставчиците им са скрити навсякъде. Нищо не се деинсталира.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count налични актуализации',
      one: '$count налична актуализация',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Премахни';

  @override
  String cloudStreamProviders(String names) {
    return 'Доставчици: $names';
  }

  @override
  String get cloudStreamUpdate => 'Актуализирай';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Премахнато: $name';
  }

  @override
  String get clearanceVerify => 'Потвърди';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Автоматична проверка в $count сайта…',
      one: 'Автоматична проверка в $count сайт…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count сайта ви чакат',
      one: '$count сайт ви чака',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count потвърдени',
      one: '$count потвърден',
    );
    return '$_temp0';
  }

  @override
  String checksChecking(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count се проверяват',
      one: '$count се проверява',
    );
    return '$_temp0';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count не можаха да се проверят',
      one: '$count не можа да се провери',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'Отваряне на проверката в сайта $site…';
  }

  @override
  String get checksVerifyAll => 'Потвърди всички';

  @override
  String get checksShow => 'Покажи сайтовете';

  @override
  String get checksHide => 'Скрий сайтовете';

  @override
  String get checkStateNeedsYou => 'Нужна е кратка проверка от вас';

  @override
  String get checkStateCleared => 'Потвърдено';

  @override
  String get checkStateSearchingAgain => 'Потвърдено · търси се отново…';

  @override
  String get checkStateUnreachable => 'Сайтът не отговаря';

  @override
  String get checkStateBlocked => 'Блокирано от сайта; опитайте без VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Сайтът препраща към $host; може би разширението трябва да се актуализира';
  }

  @override
  String get checkStateStillNotCleared => 'Още не е потвърдено';

  @override
  String get checkStateOutdated =>
      'Актуализирайте Android System WebView, за да преминете проверката в този сайт';

  @override
  String get checkStateTooOld =>
      'Браузърът на това устройство е твърде стар за проверката в този сайт';

  @override
  String get checkStateIneffective =>
      'Проверката е премината, но сайтът още отказва достъп на приложението SkyStream. Опитайте отново след няколко минути.';

  @override
  String get checkStateKeepsAsking =>
      'Този сайт продължава да иска проверка. Опитайте по-късно или без VPN.';

  @override
  String get checkUpdateWebView => 'Актуализирай';

  @override
  String get checkAskAgain => 'Отваряй автоматично';

  @override
  String get checkQuietNote => 'Не се отваря автоматично';

  @override
  String checkMovedFrom(String site) {
    return 'преместен от $site';
  }

  @override
  String get checkCloudStreamExtension => 'Разширение за CloudStream';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Автоматична проверка в сайта $site… $seconds сек';
  }

  @override
  String checkLineNeedsYou(String site) {
    return 'Сайтът $site иска кратка проверка';
  }

  @override
  String get extensionSheetCantShow =>
      'Тази част още не може да се покаже в SkyStream.';

  @override
  String get extensionSheetClose => 'Затвори';

  @override
  String get extensionSheetForceClose => 'Затвори принудително';

  @override
  String get extensionSheetMore => 'Още';

  @override
  String extensionSheetError(String error) {
    return 'Грешка в разширението: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Въведете текст тук';

  @override
  String get extensionCopied => 'Копирано';

  @override
  String get extensionOpenLink => 'Отвори линка';

  @override
  String get swipeAgainToBoost =>
      'Плъзнете отново нагоре, за да минете над 100%';

  @override
  String get showStatusOngoing => 'Излъчва се';

  @override
  String get showStatusCompleted => 'Завършен';

  @override
  String get comingSoon => 'Очаквайте скоро';

  @override
  String episodeAirsOn(String date) {
    return 'Излъчване на $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Сезон $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Актьорски състав: $names';
  }

  @override
  String get actorRoleMain => 'Главна';

  @override
  String get actorRoleSupporting => 'Поддържаща';

  @override
  String get actorRoleBackground => 'Епизодична';

  @override
  String get playerQuality => 'Качество';

  @override
  String get playerQualityAuto => 'Авто';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Авто · $height';
  }

  @override
  String get networkBufferAuto => 'Автоматично (препоръчително)';

  @override
  String get networkBufferAutoHint =>
      'Размерът се определя за всяко видео според битрейта му и паметта на това устройство.';

  @override
  String get devQoeLog => 'Журнал за QoE';

  @override
  String get devQoeLogSubtitle =>
      'Записва времената на възпроизвеждане в журнала на приложението';

  @override
  String get playerGoLive => 'Към предаването на живо';

  @override
  String playerBehindLive(String time) {
    return '$time зад живото предаване';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Екран: $width × $height dp при $ratio×';
  }

  @override
  String get windowMinimize => 'Минимизиране';

  @override
  String get windowMaximize => 'Максимизиране';

  @override
  String get windowRestore => 'Възстановяване';

  @override
  String get windowStayOnTop => 'Винаги отгоре';

  @override
  String get menuWindow => 'Прозорец';

  @override
  String get menuStayOnTop => 'Винаги отгоре';

  @override
  String get menuDisableStayOnTop => 'Изключи „Винаги отгоре“';

  @override
  String get migrationTitle => 'Библиотеката ви се актуализира';

  @override
  String get migrationBody =>
      'Това става веднъж след актуализация. Историята, отметките, изтеглянията и настройките ви се пренасят.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Стъпка $step от $steps';
  }

  @override
  String get migrationStalled =>
      'Актуализирането на библиотеката ви не завърши последните два пъти.';

  @override
  String get storageNewerTitle =>
      'Тази библиотека е от по-нова версия на SkyStream';

  @override
  String get storageNewerBody =>
      'Инсталирайте най-новата версия на SkyStream, за да я отворите. Нищо на това устройство не е променено.';

  @override
  String get safeStartNotice =>
      'SkyStream стартира без разширения след два неуспешни старта.';

  @override
  String get extensionsOffThisLaunch =>
      'При този старт разширенията са изключени, защото приложението не стартира правилно. Следващия път ще се заредят отново.';

  @override
  String get checkForUpdates => 'Провери за актуализации';

  @override
  String get addAddon => 'Добави добавка';

  @override
  String get switchOn => 'Включи';

  @override
  String get switchOff => 'Изключи';

  @override
  String get catalogLastCheckFailed =>
      'Последната проверка за актуализации е неуспешна';

  @override
  String get catalogErrorNotARepository => 'На този адрес няма хранилище';

  @override
  String get catalogErrorUnreachable => 'Няма отговор от адреса';

  @override
  String get catalogErrorNeedsPerson =>
      'Сайтът иска проверка: отворете го и я преминете';

  @override
  String get catalogErrorTooLarge => 'Твърде голям размер за зареждане';

  @override
  String get catalogErrorBadArchive =>
      'Изтегленият файл не е използваем плъгин';

  @override
  String get catalogErrorIncompatible =>
      'Не работи с тази версия на приложението';

  @override
  String get catalogErrorAlreadyAdded => 'Вече е в списъка';

  @override
  String get catalogErrorSystemOff => 'Първо включете CloudStream';

  @override
  String get catalogErrorNotListed => 'Вече не е в списъка на хранилището';

  @override
  String get catalogErrorNameClash =>
      'Два от скрейпърите имат еднакво име на файл';

  @override
  String get catalogErrorUnexpected => 'Нещо се обърка';

  @override
  String get repositoryGeneric => 'Хранилище';

  @override
  String get addonGeneric => 'Добавка';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count нови хранилища',
      one: '$count ново хранилище',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'Добавете разширения, за да търсите в тях';

  @override
  String get searchSectionLoadFailed => 'Неуспешно зареждане';

  @override
  String get extensionFailedTimeout => 'Отговорът се забави твърде много';

  @override
  String get extensionFailedCheck => 'Сайтът иска проверка';

  @override
  String get extensionFailedOffline => 'Неуспешно свързване';

  @override
  String get extensionCutShort => 'Спря, преди да отговори';

  @override
  String get titleMissing =>
      'Разширението за това заглавие не е инсталирано или е изключено';

  @override
  String get titleExtensionFailed => 'Разширението не можа да се зареди';

  @override
  String get titleWaiting => 'Изчаква се зареждането на разширението';

  @override
  String get titleNotDescribed => 'Никоя добавка няма данни за това заглавие';

  @override
  String get noStreamsFound => 'Няма намерени източници';

  @override
  String get checkingDebrid => 'Проверка в debrid…';

  @override
  String get titleNeedsTmdbKey => 'Това заглавие изисква TMDB ключ';

  @override
  String get titleTmdbKeyRefused => 'TMDB отказа ключа';

  @override
  String get titleNoDetails => 'Няма данни за това заглавие';

  @override
  String get titleNotLinked =>
      'Това аниме няма съответствие в TMDB, затова не могат да се намерят източници';

  @override
  String get gridEmpty => 'Няма нищо за показване';

  @override
  String get gridLoadFailed => 'Този списък не можа да се зареди';

  @override
  String get gridMoreFailed => 'Останалите не можаха да се заредят';

  @override
  String get gridUnavailable => 'Този списък не е достъпен';

  @override
  String get chooseProvider => 'Избери доставчик';

  @override
  String get homeFirstRunTitle =>
      'Добавете доставчик, за да започнете да гледате';

  @override
  String get homeFirstRunBody =>
      'SkyStream не включва съдържание. То идва от доставчиците в хранилищата, които добавяте.';

  @override
  String get homeStepAddRepository => 'Добавете хранилище';

  @override
  String get homeStepInstallProvider => 'Инсталирайте доставчик';

  @override
  String get homeSelectBody =>
      'Изберете доставчик за „Начало“ или инсталирайте нов от „Разширения“.';

  @override
  String get homeNothingTitle => 'Няма нищо в „Начало“';

  @override
  String get homeNothingBody =>
      'Тук не се показва доставчик. Изберете някой или намерете нещо в „Разгледайте“.';

  @override
  String get exploreTitles => 'Разгледай заглавия';

  @override
  String homeUnavailableTitle(String provider) {
    return 'Доставчикът $provider не е достъпен';
  }

  @override
  String get homeUnavailableBody =>
      'Може да е премахнат или изключен, или да не се е заредил. В „Начало“ той остава избран.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Доставчикът $provider не можа да се зареди';
  }

  @override
  String get youreOffline => 'Офлайн сте';

  @override
  String get wifiSignInTitle => 'Тази Wi-Fi мрежа изисква вход';

  @override
  String get wifiSignInBody => 'Нищо няма да се зареди, докато не влезете.';

  @override
  String get wifiSignInOpen => 'Вход в Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'Страницата за вход не можа да се отвори. Отворете настройките за Wi-Fi на устройството си.';

  @override
  String homeProviderEmpty(String provider) {
    return 'Доставчикът $provider няма какво да покаже';
  }

  @override
  String get homeOfflineSaved => 'Офлайн · заглавия от последния път';

  @override
  String get homeUpdateFailedSaved =>
      'Неуспешно обновяване · заглавия от последния път';

  @override
  String get homeOneProviderAtATime => '„Начало“ показва по един доставчик';

  @override
  String get homeShowNothing => '„Начало“ остава празно';

  @override
  String get searchProviders => 'Търсене на доставчик';

  @override
  String get addToBookmarks => 'Добави в отметките';

  @override
  String get removeFromBookmarks => 'Премахни от отметките';

  @override
  String get bookmarkAddFailed => 'Неуспешно добавяне в отметките';

  @override
  String get moreOptions => 'Още опции';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number от $count';
  }

  @override
  String get homePauseSlideshow => 'Пауза на слайдшоуто';

  @override
  String get homePlaySlideshow => 'Пусни слайдшоуто';

  @override
  String get homeMoreInfo => 'Още информация';

  @override
  String get viewDetailsAction => 'Виж детайли';

  @override
  String get clearWatchHistoryTitle => 'Изчистване на историята на гледане?';

  @override
  String get clearWatchHistoryBody =>
      'Това премахва всичко гледано от „История“ и „Продължи гледането“. Отметките и изтеглянията остават.';

  @override
  String homeMinutesLeft(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Остават $minutes мин',
      one: 'Остава $minutes мин',
    );
    return '$_temp0';
  }

  @override
  String get homeLiveChannel => 'Канал на живо';

  @override
  String get removeFromHistoryAction => 'Премахни от историята';

  @override
  String get removeFromTraktAction => 'Премахни от Trakt';

  @override
  String get syncedFromTrakt => 'Синхронизирано от Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'Премахване на „$title“ от Trakt?';
  }

  @override
  String get removeFromTraktBody =>
      'Това премахва напредъка от акаунта ви в Trakt и от всяко устройство, което се синхронизира с него. Историята на това устройство остава.';

  @override
  String get syncedRemoveFailed => 'Неуспешно премахване от Trakt';

  @override
  String searchResultsFor(String query) {
    return 'Резултати за „$query“';
  }

  @override
  String get searchScopeAll => 'Всички доставчици';

  @override
  String searchOnlyProvider(String provider) {
    return 'Само $provider';
  }

  @override
  String get searchClearQuery => 'Изчисти търсенето';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· няма';

  @override
  String get searchChipFailed => 'неуспешно';

  @override
  String get searchChipFailedRetry => 'неуспешно · Повторение';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Повторение';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count резултата',
      one: '$count резултат',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, търси се';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, няма намерени резултати';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, неуспешно търсене';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, неуспешно търсене. Повторение';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count резултата',
      one: '$count резултат',
    );
    return '$provider, $_temp0 досега. Повторение';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count резултата',
      one: '$count резултат',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'На живо';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Търсете при доставчиците си';

  @override
  String searchNoResultsFor(String query) {
    return 'Няма резултати за „$query“';
  }

  @override
  String get searchAllProviders => 'Търси навсякъде';

  @override
  String get searchFailedTitle => 'Търсенето е неуспешно';

  @override
  String get searchSuggestions => 'Предложения';

  @override
  String get searchClearRecents => 'Изчисти';

  @override
  String get searchClearRecentsTitle => 'Изчистване на последните търсения?';

  @override
  String get searchClearRecentsBody =>
      'Те ще се изчистят и от „Търсене“, и от търсенето в „Разгледайте“.';

  @override
  String searchFillSuggestion(String title) {
    return 'Постави „$title“ в полето за търсене';
  }

  @override
  String get clearRecentSearches => 'Изчисти последните търсения';

  @override
  String get searchBackClears => '„Назад“ изчиства търсенето';

  @override
  String get letterGridSpace => 'Интервал';

  @override
  String get letterGridBackspace => 'Изтрий последния знак';

  @override
  String get letterGridKeyboard => 'Системна клавиатура';

  @override
  String get exploreFilters => 'Филтри';

  @override
  String exploreFiltersActive(int count) {
    return 'Филтри, активни: $count';
  }

  @override
  String get exploreGenre => 'Жанр';

  @override
  String get exploreYear => 'Година';

  @override
  String get exploreRating => 'Оценка';

  @override
  String get exploreTitleLanguage => 'Език на заглавията';

  @override
  String get exploreAnyGenre => 'Всички жанрове';

  @override
  String get exploreAnyYear => 'Всички години';

  @override
  String get exploreAnyRating => 'Всички оценки';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ звезди';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Език: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Език на загл.: $language';
  }

  @override
  String get exploreClear => 'Изчисти';

  @override
  String get exploreDone => 'Готово';

  @override
  String get exploreRemoveFilter => 'Премахни филтъра';

  @override
  String get exploreTitleRomaji => 'Ромаджи';

  @override
  String get exploreTitleNative => 'Оригинален';

  @override
  String get exploreTrendingTvShows => 'Нашумели сериали';

  @override
  String get exploreAiringToday => 'Излъчват се днес';

  @override
  String get exploreAnimeTrending => 'Нашумели в момента';

  @override
  String get exploreAnimeAiredRecently => 'Скорошни премиери';

  @override
  String get exploreAnimeTopSeason => 'Най-доброто от сезона';

  @override
  String get exploreAnimeBestLastSeason => 'Най-доброто от миналия сезон';

  @override
  String get exploreNeedsTmdbKey => '„Разгледайте“ изисква TMDB ключ';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Филмите и сериалите идват от TMDB. За аниме и Stremio не е нужен ключ.';

  @override
  String get exploreRowFailed => 'Тази секция не можа да се зареди';

  @override
  String get exploreLoadFailed => '„Разгледайте“ не можа да се зареди';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'TMDB не отговаря, затова не могат да се намерят източници';

  @override
  String get sourcesCached => 'Кеширан';

  @override
  String get sourcesOpensApp => 'Друго приложение';

  @override
  String get libraryHistory => 'История';

  @override
  String get libraryNoDownloadsHint =>
      'Изтеглените филми и епизоди се гледат тук, дори офлайн.';

  @override
  String get libraryNoBookmarks => 'Все още няма отметки';

  @override
  String get libraryNoBookmarksHint =>
      'Добавете заглавие в отметките от страницата му и ще се появи тук.';

  @override
  String get libraryNoHistory => 'Тук още няма нищо';

  @override
  String get libraryNoHistoryHint => 'Това, което гледате, се появява тук.';

  @override
  String get libraryDownloadsFailed =>
      'Изтеглянията ви не можаха да се заредят';

  @override
  String get libraryBookmarksFailed => 'Отметките ви не можаха да се заредят';

  @override
  String get libraryHistoryFailed => 'Историята ви не можа да се зареди';

  @override
  String get bookmark => 'Отметка';

  @override
  String get settingsFullScreenLine =>
      'Приложението изпълва екрана, а плейърът преминава в изглед за телевизор. За компютър, свързан към телевизор.';

  @override
  String get settingsGeneralLine => 'Език, начален екран, история на гледане';

  @override
  String get settingsSystemDefault => 'Според системата';

  @override
  String get settingsWatchHistoryOn => 'Използва се за „Продължи гледането“';

  @override
  String get searchChipSiteCheck => 'проверка';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, изчаква се проверка в сайта';
  }

  @override
  String get searchCheckStateChecking => 'Автоматична проверка…';

  @override
  String get searchCheckStateOpening => 'Отваряне на проверката…';

  @override
  String get sourcesOpen => 'Отвори';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return 'Сайтът $host блокира тази връзка; опитайте без VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return 'Сайтът $host отговори с грешка $status';
  }

  @override
  String get extensionNotHandled => 'Не поддържа такива заглавия';

  @override
  String sourcesOfSystem(String system) {
    return 'Източници от $system';
  }

  @override
  String get sourcesAsking => 'Търсене в добавките…';

  @override
  String get sourcesSearchingLinks => 'Търсене на източници…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links източника',
      one: '$links източник',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons добавки',
      one: '$addons добавка',
    );
    return '$_temp0 от $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Намерени са $count източника',
      one: 'Намерен е $count източник',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count източника',
      one: '$count източник',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count източника',
      one: '$count източник',
    );
    String _temp1 = intl.Intl.pluralLogic(
      unavailable,
      locale: localeName,
      other: '$unavailable недостъпни',
      one: '$unavailable недостъпен',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String sourcesWorking(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count работещи',
      one: '$count работещ',
    );
    return '$_temp0';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      working,
      locale: localeName,
      other: '$working работещи',
      one: '$working работещ',
    );
    String _temp1 = intl.Intl.pluralLogic(
      unavailable,
      locale: localeName,
      other: '$unavailable недостъпни',
      one: '$unavailable недостъпен',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String sourcesUnavailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count недостъпни',
      one: '$count недостъпен',
    );
    return '$_temp0';
  }

  @override
  String get sourcesTopPick => 'Най-добър избор';

  @override
  String sourcesReady(int count) {
    return 'Готови за гледане ($count)';
  }

  @override
  String get sourcesTested => 'Тествани';

  @override
  String get sourcesDirect => 'Директни';

  @override
  String get sourcesNoneForTitle => 'Няма източници за това заглавие';

  @override
  String get sourcesWaiting => 'Изчакване…';

  @override
  String sourcesBlocked(int status) {
    return 'Блокиран ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Не е намерен ($status)';
  }

  @override
  String get sourcesUnreachable => 'Не отговаря';

  @override
  String get sourcesTimedOut => 'Времето изтече';

  @override
  String get sourcesClearFilters => 'Изчисти филтрите';

  @override
  String get sourcesEmptyNoneOn =>
      'Няма включена добавка или скрейпър, които намират източници. Добавете от „Разширения“.';

  @override
  String get sourcesEmptyNoId =>
      'Това заглавие няма TMDB или IMDb ID, затова не могат да се намерят източници';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Никоя от добавките ви няма източници за такива заглавия.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Никой от скрейпърите ви няма източници за такива заглавия.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Добавките и скрейпърите ви нямат източници за такива заглавия.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Никоя добавка не намери източници за това заглавие.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Нито добавките, нито скрейпърите намериха източници за това заглавие.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Всички добавки се провалиха. Проверете връзката си или актуализирайте добавките.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Всички добавки и скрейпъри се провалиха. Проверете връзката си или актуализирайте разширенията.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'Няма намерени източници. Добавки с грешка: $failed от $total.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'Няма намерени източници. Добавки и скрейпъри с грешка: $failed от $total.';
  }

  @override
  String get bookmarkRemoved => 'Премахнато от отметките';

  @override
  String get libraryUndo => 'Отмени';

  @override
  String get libraryCantOpen => 'Това заглавие не може да се отвори оттук.';

  @override
  String get libraryRemoveFailed => 'Неуспешно премахване. Опитайте отново.';

  @override
  String get libraryStillLoading =>
      'Разширенията още се зареждат. Опитайте отново след малко.';

  @override
  String get historyTitle => 'История на гледане';

  @override
  String get historyOff =>
      'Историята на гледане е изключена, затова не се добавя нищо ново.';

  @override
  String get libraryDownloadQueue => 'Опашка за изтегляне';

  @override
  String get libraryInProgress => 'В процес';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString се изтеглят',
      one: '$countString се изтегля',
    );
    return '$_temp0';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString в опашка';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString изчакват',
      one: '$countString изчаква',
    );
    return '$_temp0';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString на пауза';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString с грешка';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString готови',
      one: '$countString готов',
    );
    return '$_temp0';
  }

  @override
  String get libraryStatusQueued => 'В опашка';

  @override
  String get libraryStatusStarting => 'Стартира';

  @override
  String get libraryStatusWaiting => 'Изчаква';

  @override
  String get libraryReasonNoSpace => 'Няма достатъчно място';

  @override
  String get libraryReasonConnection => 'Връзката прекъсна';

  @override
  String get libraryReasonNoAccess => 'Няма достъп до папката';

  @override
  String get libraryReasonLink => 'Линкът вече не работи';

  @override
  String get libraryReasonNoLink => 'Няма намерен източник';

  @override
  String get libraryFindsLink => 'Търси се нов линк';

  @override
  String get libraryReasonUnsupported => 'Този вид не може да се запази';

  @override
  String get libraryFileGone =>
      'Файлът не е намерен. Преместен е или е изтрит.';

  @override
  String get libraryFileOutOfReach =>
      'Папката не е достъпна. Свързана ли е картата или дискът?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Покажи епизодите';

  @override
  String get libraryHideEpisodes => 'Скрий епизодите';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / около $total';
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
    return 'Около $size';
  }

  @override
  String get settingsGroupPreferences => 'Предпочитания';

  @override
  String get settingsGroupApp => 'Приложение';

  @override
  String get settingsSkystreamLine => 'Хранилища и техните разширения';

  @override
  String get settingsNuvioLine => 'Скрейпъри, които намират източници';

  @override
  String get settingsStremioLine => 'Каталози, източници и субтитри';

  @override
  String get settingsAppLine => 'Опции за разработчици';

  @override
  String get settingsAboutLine => 'Разработчик, общност, версия';

  @override
  String get settingsNotSaved =>
      'Това не можа да се запише. Важи, докато не затворите приложението.';

  @override
  String get settingsSkystream => 'Доставчици за SkyStream';

  @override
  String get settingsApp => 'Данни и разработка';

  @override
  String sourceNumber(int number) {
    return 'Източник $number';
  }

  @override
  String get librarySelect => 'Избери';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Избрани: $countString';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Избрани: $selectedString от $countString';
  }

  @override
  String get librarySelectAll => 'Избери всички';

  @override
  String get libraryDeselectAll => 'Изчисти избора';

  @override
  String get libraryCancelSelection => 'Отказ от избора';

  @override
  String get librarySelectDone => 'Готово';

  @override
  String get libraryDeleteSelected => 'Изтрий избраните';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Изтрий $countString';
  }

  @override
  String get libraryDeleteOne => 'Изтриване на това изтегляне?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Изтриване на $countString епизода?',
      one: 'Изтриване на $countString епизод?',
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
      other: 'Изтриване на $countString изтегляния?',
      one: 'Изтриване на $countString изтегляне?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return 'Това ще изтрие „$name“ от устройството.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Файловете ще бъдат изтрити от това устройство.',
      one: 'Файлът ще бъде изтрит от това устройство.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Ще се освободи място: $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'Изтегленото досега от „$name“ ще бъде изтрито.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Изтегленото досега от тях ще бъде изтрито.',
      one: 'Изтегленото досега от него ще бъде изтрито.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Премахване от списъка?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Файловете вече не са там.',
      one: 'Файлът вече не е там.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Файловете не са достъпни в момента, затова остават на местата си.',
      one: 'Файлът не е достъпен в момента, затова остава на мястото си.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Неуспешно изтриване: $name';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count изтегляния не можаха да се изтрият',
      one: '$count изтегляне не можа да се изтрие',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Файловете остават на местата си. Да се премахнат ли само от списъка?',
      one: 'Файлът остава на мястото си. Да се премахне ли само от списъка?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Остави';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count изтегляния остават в списъка. Папките им не са достъпни в момента.',
      one:
          '$count изтегляне остава в списъка. Папката му не е достъпна в момента.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count изтегляния не можаха да се изтрият и остават в списъка.',
      one: '$count изтегляне не можа да се изтрие и остава в списъка.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'Това още не може да се премахне. Опитайте отново след малко.';

  @override
  String get libraryDeleted => 'Изтрито';

  @override
  String get libraryCancelDownload => 'Прекрати изтеглянето';

  @override
  String get libraryCancelQuestion => 'Прекратяване на това изтегляне?';

  @override
  String libraryCancelBody(String size) {
    return 'Ще се изтрие изтегленото досега: $size.';
  }

  @override
  String get libraryDownloadFailed => 'Неуспешно изтегляне';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count изтегляния не можаха да започнат. Опитайте отново.',
      one: 'Изтеглянето не можа да започне. Опитайте отново.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'Започва, когато друго изтегляне завърши.';

  @override
  String get libraryWaits => 'Продължава автоматично.';

  @override
  String get libraryWaitsNetwork => 'Няма връзка. Продължава автоматично.';

  @override
  String get libraryWaitsBusy => 'Сайтът е зает. Продължава автоматично.';

  @override
  String get libraryOnlyWhileOpen =>
      'Изтегля се само докато приложението SkyStream е отворено.';

  @override
  String get libraryReasonTooLarge => 'Този диск не поддържа файлове над 4 GB';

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
    return '$hours ч $minutes мин';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes мин';
  }

  @override
  String get libraryTimeSoon => 'Под минута';

  @override
  String get libraryPauseAll => 'Пауза за всички';

  @override
  String get libraryResumeAll => 'Продължи всички';

  @override
  String get libraryDownloadAgain => 'Изтегли отново';

  @override
  String get libraryWaitingNetwork => 'Няма връзка';

  @override
  String get libraryWaitingBusy => 'Сайтът е зает';

  @override
  String libraryTimeLeft(String time) {
    return '$time до края';
  }

  @override
  String get playerReasonUnsupported =>
      'това устройство не възпроизвежда такива източници';

  @override
  String get homePreviousSlide => 'Предишен слайд';

  @override
  String get homeNextSlide => 'Следващ слайд';

  @override
  String get bookmarkAdded => 'Добавено в отметките';

  @override
  String syncedRemoved(String title) {
    return 'Премахнато от Trakt: $title';
  }

  @override
  String get exploreSource => 'Източник за „Разгледайте“';

  @override
  String get exploreSourceMovies => 'Филми и сериали';

  @override
  String get exploreSourceMoviesFrom => 'Филми и сериали от TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Аниме от AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Източник за „Разгледайте“: $source';
  }

  @override
  String get exploreFilterOn => 'включен филтър';

  @override
  String get searchProvidersNone => 'Няма намерен доставчик';

  @override
  String get homeRefresh => 'Презареди';

  @override
  String get exploreHeroFailed => 'Тези заглавия не можаха да се заредят';

  @override
  String get exploreNothingMatches => 'Нищо не отговаря на тези филтри';

  @override
  String get exploreNothingHere => 'В момента тук няма нищо';

  @override
  String get settingsGroupAccounts => 'Акаунти и мрежа';

  @override
  String get settingsLinkElsewhere =>
      'Отворете този адрес на телефона или компютъра си';

  @override
  String get settingsLinkNotOpened => 'Този адрес не можа да се отвори';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'Епизод $number';
  }

  @override
  String get titleEpisodeNoName => 'Епизод';

  @override
  String titleEpisodesInRange(String range) {
    return 'Епизоди $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Оценка $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count минути',
      one: '$count минута',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Остават $count минути',
      one: 'Остава $count минута',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return 'Плейърът $player не е инсталиран, затова видеото се пусна във вградения плейър.';
  }

  @override
  String titlePlayerFailed(String player) {
    return 'Плейърът $player не можа да отвори видеото, затова то се пусна във вградения плейър.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return 'Плейърът $player може да не успее да пусне това видео.';
  }

  @override
  String get sourcesRefresh => 'Презареди';

  @override
  String get sourcesDetails => 'Детайли';

  @override
  String get sourcesDetailsHide => 'Скрий';

  @override
  String sourcesStatusAddons(int count) {
    return 'Състояние на добавките · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Скрейпъри за Nuvio · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Добавки и скрейпъри · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'Търсено по ID: $ids';
  }

  @override
  String get sourcesCopy => 'Копирай';

  @override
  String get sourcesCopied => 'Диагностиката е копирана';

  @override
  String get sourcesWhy => 'Защо?';

  @override
  String get sourcesNoLink => 'Този източник няма използваем линк.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Неуспешно отваряне: $name.';
  }

  @override
  String get seasonSpecials => 'Специални';

  @override
  String get libraryNoticeRunning => 'Изтегляне';

  @override
  String get libraryNoticeFinished => 'Изтеглено';

  @override
  String get libraryNoticeStopped =>
      'Спряно. Отворете SkyStream, за да продължи.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Съвместно гледане';

  @override
  String get partyStart => 'Започни съвместно гледане';

  @override
  String get partyAbout =>
      'Всеки гледа през своите разширения. Мястото във филма, паузата и чатът са общи.';

  @override
  String get partyCode => 'Код за покана';

  @override
  String get partyShare => 'Сподели';

  @override
  String partyInvitation(String title, String code) {
    return 'Хайде да гледаме „$title“ заедно в SkyStream. Отвори „Настройки“, избери „Присъедини се с код“ и въведи $code.';
  }

  @override
  String get partyHere => 'В момента тук';

  @override
  String get partyInvite => 'Покани';

  @override
  String get partyChat => 'Чат';

  @override
  String partyYou(String name) {
    return '$name (вие)';
  }

  @override
  String get partyGuest => 'Гост';

  @override
  String get partyHost => 'Организатор';

  @override
  String get partyReady => 'Готово';

  @override
  String get partyLooking => 'Търси източник';

  @override
  String get partyNoSource => 'Няма източник';

  @override
  String get partyAway => 'Отсъства';

  @override
  String get partyTogether => 'Пусни за всички';

  @override
  String get partyHostStarts => 'Организаторът пуска филма.';

  @override
  String get partyComeBack => 'Обратно към филма';

  @override
  String get partyMissing =>
      'Филма го няма в разширенията ви. Изберете сами източник и той ще тръгне от мястото, на което са останалите.';

  @override
  String get partyByHand =>
      'Изберете източник и филмът ще тръгне от мястото, на което са останалите.';

  @override
  String get partyEveryone => 'Всеки може да поставя на пауза';

  @override
  String get partyLeave => 'Напусни гледането';

  @override
  String get partyName => 'Вашето име';

  @override
  String get partyJoin => 'Присъедини се с код';

  @override
  String get partyJoinLine =>
      'Гледане заедно с човек, който е започнал съвместно гледане';

  @override
  String get partyJoinNow => 'Присъедини се';

  @override
  String get partyCodeWrong => 'Кодът има осем знака: букви и цифри.';

  @override
  String get partyConnecting => 'Свързване…';

  @override
  String get partyAgain => 'Повторно свързване…';

  @override
  String get partyNotThere =>
      'Няма съвместно гледане с този код. Може вече да е приключило.';

  @override
  String get partyFull => 'В това гледане няма повече места.';

  @override
  String get partyTooMany =>
      'Твърде много опити. Опитайте отново след един час.';

  @override
  String get partyClosed =>
      'Съвместното гледане не е достъпно в момента. Опитайте по-късно.';

  @override
  String get partyOffline =>
      'Няма връзка със съвместното гледане. Проверете връзката си.';

  @override
  String get partyOver => 'Съвместното гледане приключи.';

  @override
  String get partyMessage => 'Съобщение';

  @override
  String get partySend => 'Изпрати';

  @override
  String get partyNoMessages => 'Още няма съобщения';

  @override
  String partyPaused(String name) {
    return 'Пауза за всички: $name';
  }

  @override
  String get partyYouPaused => 'Поставихте на пауза за всички';

  @override
  String partyWaitingFor(String name) {
    return 'Изчаква се: $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Изчакват се $count души',
      one: 'Изчаква се $count човек',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Тук са $count души',
      one: 'Тук е $count човек',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses =>
      'Само организаторът може да поставя на пауза';

  @override
  String get partyOnlyHostJumps => 'Само организаторът може да превърта';

  @override
  String get partyOnlyHostPicks =>
      'Само организаторът може да избира какво се гледа';

  @override
  String get partyGoesOn => 'Още сте в съвместното гледане.';

  @override
  String partySwitch(String title) {
    return 'Пусни за всички: $title';
  }

  @override
  String get partyNoSwitch => 'В момента не може да се избере друг филм.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Опции, субтитри: $track';
  }

  @override
  String get playerSeekBar => 'Лента за превъртане';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count часа',
      one: '$count час',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count минути',
      one: '$count минута',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count секунди',
      one: '$count секунда',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time от $length';
  }

  @override
  String get playerShowControls => 'Покажи контролите';

  @override
  String get playerNextEpisode => 'Следващ епизод';

  @override
  String playerNextEpisodeIn(int count) {
    return 'Следва след $count сек';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'Започва автоматично след $count секунди';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Пропускат се $count филър епизода',
      one: 'Пропуска се $count филър епизод',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Това не можа да се запише.';

  @override
  String get settingsPlayerLine => 'Жестове, възпроизвеждане, качество, бутони';

  @override
  String get settingsPlayerGestures => 'Жестове с докосване';

  @override
  String get settingsPlayerPlayback => 'Възпроизвеждане';

  @override
  String get settingsPlayerControls => 'Контроли';

  @override
  String get settingsMaximumVolume => 'Максимална сила на звука';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · по-силно от оригинала';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · без усилване';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Над 100% плейърът прави звука по-силен, отколкото е записан. Тихите филми се чуват по-добре, но силните може да се изкривят.';

  @override
  String get settingsQualityFilter => 'Режим на филтъра за качество';

  @override
  String get settingsQualityFilterAll => 'Покажи всички (само подреждане)';

  @override
  String get settingsQualityFilterAllLine =>
      'Източниците се подреждат според предпочитаното качество, но нито един не се скрива.';

  @override
  String get settingsQualityFilterHideBelow =>
      'Скрий източниците под предпочитаното';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Показват се само източници с предпочитаното качество или по-високо. Ако няма такива, се показват всички.';

  @override
  String get settingsQualityFilterHideAbove =>
      'Скрий източниците над предпочитаното';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Показват се само източници с предпочитаното качество или по-ниско (пестене на данни). Ако няма такива, се показват всички.';

  @override
  String get settingsQualityFilterNote =>
      'Предпочитанието за качество (Wi-Fi / мобилни данни) определя границата за този филтър.';

  @override
  String get settingsSubtitlesLine => 'По подразбиране, размер, цвят, позиция';

  @override
  String get settingsSubtitlesAppearance => 'Външен вид';

  @override
  String get settingsSubtitlesPreview => 'Преглед на субтитрите';

  @override
  String get settingsNetworkLine => 'DNS върху HTTPS, GitHub прокси';

  @override
  String get settingsDnsLine =>
      'Адресите на сайтовете се търсят през криптирана връзка в цялото приложение и разширенията му.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · не отговаря, затова се използва DNS на устройството';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Въведете адрес, който започва с https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return 'Сървърът $host не отговаря.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return 'Сървърът $host отговаря, но не като DNS върху HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return 'Сървърът $host отказва да отговаря на това приложение.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · блокира реклами';
  }

  @override
  String get settingsSaveAnyway => 'Запази въпреки това';

  @override
  String get libraryFolder => 'Папка за изтегляния';

  @override
  String get libraryFolderUsual => 'Папката „Изтегляния“ на устройството';

  @override
  String get libraryFolderOther => 'Друга папка';

  @override
  String get libraryFolderOtherHint => 'На карта, диск или другаде';

  @override
  String get libraryFolderNote =>
      'Видеата отиват там в папка с име Skystream. Вече изтегленото остава, където е.';

  @override
  String get libraryFolderTrying =>
      'Проверява се дали приложението може да записва там…';

  @override
  String get libraryFolderFull => 'В тази папка няма повече място.';

  @override
  String get libraryFolderNotAllowed =>
      'Приложението няма право да записва там. Можете да промените това в настройките на устройството.';

  @override
  String get libraryFolderUnwritable =>
      'Приложението не може да записва в тази папка. Изберете друга.';

  @override
  String get libraryFolderGone =>
      'Папката не е достъпна. Свързана ли е още картата или дискът?';

  @override
  String get libraryFolderNoWindow =>
      'На това устройство няма начин да се избере папка.';

  @override
  String get libraryParallel => 'Едновременни изтегляния';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'По $count наведнъж',
      one: 'Едно по едно',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Връзки на изтегляне';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count връзки',
      one: 'Една връзка',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'С повече връзки може да е по-бързо. Някои сайтове позволяват само една.';

  @override
  String get searchMoviesAndShows => 'Филми и сериали';

  @override
  String searchIn(String what) {
    return 'Търсене в: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count доставчика',
      one: '$count доставчик',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count отговора',
      one: '$count отговор',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'всички отговориха',
      one: 'има отговор',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count с грешка',
      one: '$count с грешка',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count проверки в сайтове',
      one: '$count проверка в сайт',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Търсене…';

  @override
  String get searchOneSiteCheck => 'Изчаква се проверка в сайта';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count резултата',
      one: '$count резултат',
    );
    return '$_temp0 досега';
  }

  @override
  String get gridAddonGone =>
      'Тази добавка е изключена или вече не е инсталирана';

  @override
  String get gridManageAddons => 'Към добавките';

  @override
  String get exploreSourceStremioFrom => 'Каталози от добавките ви';

  @override
  String get exploreStremio => 'Разгледай Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count добавки',
      one: '$count добавка',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count каталога',
      one: '$count каталог',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Никоя от добавките ви още няма източници. За да гледате, инсталирайте добавка с източници.';

  @override
  String get exploreNoAddons => 'Все още няма добавки';

  @override
  String get exploreNoAddonsHint =>
      'Инсталирайте Cinemeta за каталози, а после и добавка с източници.';

  @override
  String get exploreNoCatalogs => 'Няма каталози за разглеждане';

  @override
  String get exploreNoCatalogsHint =>
      'Никоя от добавките ви няма каталог. Cinemeta има.';

  @override
  String get exploreCatalogsEmpty => 'В момента каталозите ви са празни';

  @override
  String get exploreSearchNone => 'Няма намерени резултати';

  @override
  String get exploreSearchNoneHint =>
      'Опитайте с друго заглавие или проверете правописа.';

  @override
  String homeCheckRunning(String site) {
    return 'Автоматична проверка в сайта $site…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'Този източник не може да се превърта. Пуска се само от началото.';

  @override
  String get playerMinuteMissing => 'В това видео липсва около една минута.';

  @override
  String get playerSubtitlesNotLoaded =>
      'Тези субтитри не можаха да се заредят.';

  @override
  String get playerAudioNotPlayable =>
      'Този аудио запис не може да се възпроизведе.';

  @override
  String get playerReasonUndecodable =>
      'това устройство не може да възпроизведе този видеоформат';

  @override
  String get settingsDefaultPlayerNote =>
      'Другият плейър трябва вече да е инсталиран. Гледаното в него не се добавя в историята ви.';

  @override
  String get settingsLinkQrCode => 'QR код за този адрес';

  @override
  String get accountSubtitleServices => 'Услуги за субтитри';

  @override
  String get accountBuiltIn => 'Вграден достъп';

  @override
  String get accountOwnKey => 'Ваш собствен API ключ';

  @override
  String get accountKeySaved => 'API ключът е запазен';

  @override
  String get accountNotSet => 'Не е настроено';

  @override
  String accountSignedInAs(String name) {
    return 'Влезли сте като $name';
  }

  @override
  String accountSetUp(String service) {
    return 'Услугата $service е настроена.';
  }

  @override
  String get accountKeyOptional => 'API ключ (по избор)';

  @override
  String get accountKeyNeeded => 'Въведете API ключа си.';

  @override
  String get accountBothOrNeither =>
      'Попълнете и името, и паролата, или нито едно от двете.';

  @override
  String get accountShowPassword => 'Покажи паролата';

  @override
  String get accountCreate => 'Създай акаунт';

  @override
  String get accountGetKey => 'Вземи ключ';

  @override
  String get accountSubDlFetch =>
      'Или влезте, за да се вземе ключът. Паролата ви не се запазва.';

  @override
  String accountKeyUnknown(String service) {
    return 'Услугата $service не разпознава този ключ. Копирайте го отново от акаунта си.';
  }

  @override
  String accountSignInRefused(String service) {
    return 'Услугата $service не приема това име или тази парола.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Този акаунт в $service още няма ключ. Създайте си ключ в сайта на услугата.';
  }

  @override
  String accountNoAnswer(String service) {
    return 'Услугата $service не отговаря. Проверете връзката си.';
  }

  @override
  String accountPause(String service) {
    return 'Услугата $service иска пауза. Опитайте отново по-късно.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other:
          'Услугата $service иска пауза. Опитайте отново след $minutes минути.',
      one: 'Услугата $service иска пауза. Опитайте отново след минута.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return 'Услугата $service отговори с уеб страница вместо с данни. Може да я блокира мрежата ви или проверка за ботове. Опитайте през друга мрежа.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return 'Услугата $service отговори с уеб страница вместо с данни. Може да я блокира мрежата ви или проверка за ботове. Опитайте през друга мрежа или включете „DNS върху HTTPS“ от Настройки › Мрежа.';
  }

  @override
  String accountUnreadable(String service) {
    return 'SkyStream не разбира отговора на $service.';
  }

  @override
  String get accountUnprotected =>
      'Защитената памет на този компютър не приема данните за вход на SkyStream. Те се пазят във файла с настройки на приложението, където други програми могат да ги прочетат.';

  @override
  String get settingsIntegrations => 'Интеграции и метаданни';

  @override
  String get settingsIntegrationsLine => 'TMDB ключ, бутони за пропускане';

  @override
  String get settingsMetadata => 'Метаданни';

  @override
  String get settingsSkipping => 'Бутони за пропускане';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Открива началните и крайните надписи в аниме · Бета';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine =>
      'Открива началните надписи в сериали · Бета';

  @override
  String get accountTmdbKey => 'TMDB API ключ';

  @override
  String get accountTmdbNuvio => 'Използва се ключът за Nuvio';

  @override
  String get accountTmdbMissing =>
      'Не е зададен. Нужен е за „Разгледайте“ и постерите.';

  @override
  String get accountTmdbHelp =>
      'Филмите и сериалите в „Разгледайте“, постерите и описанията идват от TMDB. Собственият ключ е безплатен.';

  @override
  String get accountTmdbLongToken =>
      'Това е дългият токен за достъп на TMDB. Вместо него копирайте по-краткия API ключ.';

  @override
  String get accountTmdbEnter => 'Въведи TMDB ключ';

  @override
  String get accountNuvioTmdbKey => 'Премахни TMDB ключа за Nuvio';

  @override
  String get accountNuvioTmdbKeyLine => 'Запазен по-рано за плъгините за Nuvio';

  @override
  String get accountNuvioTmdbRemove => 'Премахване на TMDB ключа за Nuvio?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Тогава плъгините за Nuvio ще използват същия ключ като останалата част от приложението.';

  @override
  String accountSignInEnded(String service) {
    return 'Сесията ви в $service приключи.';
  }

  @override
  String get accountSignInAgain => 'Влезте отново от Настройки › Акаунти.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Проследяване на гледаното';

  @override
  String get accountSectionLine => 'Субтитри, проследяване, Debrid и още';

  @override
  String get accountConnected => 'Свързано';

  @override
  String get accountNotConnected => 'Не е свързано';

  @override
  String get accountEnded => 'Тази сесия приключи. Влезте отново.';

  @override
  String get accountStuck =>
      'SkyStream не може да прочете данните за вход. Опитайте пак или влезте отново.';

  @override
  String get accountStuckKeyring =>
      'SkyStream не може да прочете данните за вход. Отключете ключодържателя си или влезте отново.';

  @override
  String accountConnect(String service) {
    return 'Свързване на $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Отворете страницата на $service и разрешете достъп на SkyStream. Кодът вече е попълнен.';
  }

  @override
  String get accountCodeHelpScan => 'Или сканирайте QR кода с телефона си.';

  @override
  String get accountCodeHelpTv =>
      'Сканирайте QR кода с телефона си или отворете адреса на друго устройство и въведете кода. После разрешете достъп на SkyStream.';

  @override
  String accountCodeOpen(String site) {
    return 'Отвори $site';
  }

  @override
  String get accountCodeCopy => 'Копирай кода';

  @override
  String get accountCodeAsking => 'Получаване на код…';

  @override
  String accountCodeWaiting(String service) {
    return 'Изчаква се $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return 'Услугата $service не отговаря. Нов опит…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Не се отвори браузър. Отворете $address на друго устройство и въведете кода.';
  }

  @override
  String get accountCodeExpired => 'Срокът на кода изтече.';

  @override
  String get accountCodeNew => 'Вземи нов код';

  @override
  String accountDeclined(String service) {
    return 'Отказахте достъп в $service.';
  }

  @override
  String accountReadOnly(String service) {
    return 'Услугата $service даде право само за четене, затова нищо не можа да се изпрати. Разрешете на SkyStream и да записва.';
  }

  @override
  String accountWrongApp(String service) {
    return 'Услугата $service не приема тази версия на SkyStream. Може да помогне актуализация.';
  }

  @override
  String get accountNotKept =>
      'Това устройство не можа да запази данните за вход, затова услугата не е свързана.';

  @override
  String get accountNoOwnBrowser =>
      'Вграденият браузър на SkyStream не може да стартира.';

  @override
  String get accountNoOwnBrowserWindows =>
      'Вграденият браузър на SkyStream не може да стартира. В Windows 10 му е нужна програмата WebView2 Runtime на Microsoft.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Услугата $service не можа да се свърже';
  }

  @override
  String accountIsConnected(String service) {
    return 'Услугата $service е свързана.';
  }

  @override
  String get accountDisconnect => 'Прекъсни връзката';

  @override
  String accountDisconnectAsk(String service) {
    return 'Прекъсване на връзката с услугата $service?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'Гледаното остава в $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count гледания още не са изпратени и ще се загубят.',
      one: 'Едно гледане още не е изпратено и ще се загуби.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Сесията ви в $service приключи';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream не може да прочете данните ви за вход в $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'Влезте отново, за да продължи синхронизирането на гледаното. Ако прекъснете връзката, гледаното остава в $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count гледания още не са изпратени. Ако прекъснете връзката, ще се загубят.',
      one: 'Едно гледане още не е изпратено. Ако прекъснете връзката, ще се загуби.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Влез отново';

  @override
  String get playerTooHeavy => 'Това видео е твърде тежко за това устройство.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Това видео е твърде тежко за това устройство. По-леко: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'връзката не е сигурна, проверете датата и часа на устройството си';

  @override
  String get playerReasonLinkGone => 'линкът вече не работи';

  @override
  String get playerPanelSourceSoftware => 'Декодира се софтуерно';

  @override
  String get playerPanelSourceChecked => 'Проверката в сайта е премината';

  @override
  String get playerPanelAudioUnread =>
      'Аудио записите не можаха да се прочетат';

  @override
  String get playerPanelAudioDelayKept => 'Запомнено за това заглавие';

  @override
  String get playerPanelTrackForced => 'Форсирани';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'С коментар';

  @override
  String get playerPanelSubtitleFailed => 'Неуспешно зареждане · Повторение';

  @override
  String get playerPanelSubtitleUnread => 'Субтитрите не можаха да се прочетат';

  @override
  String get playerPanelSubtitleNoEpisode => 'Този епизод го няма във файла';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Това устройство няма приложение за избор на файлове';

  @override
  String get playerPanelSubtitleSecond => 'Втори субтитри';

  @override
  String get playerSearchAllLanguages => 'Всички езици';

  @override
  String get playerStyleStyled => 'Стилизирани субтитри';

  @override
  String get playerStyleAsMade => 'Както са създадени';

  @override
  String get playerStyleMine => 'По моя стил';

  @override
  String get playerStatsEngine => 'Плейър';

  @override
  String get playerStatsPicture => 'Картина';

  @override
  String get playerStatsVideo => 'Видео';

  @override
  String get playerStatsHardware => 'хардуерно';

  @override
  String get playerStatsSoftware => 'софтуерно';

  @override
  String get playerStatsBuffer => 'Буфер';

  @override
  String get playerStatsDropped => 'Изпуснати кадри';

  @override
  String get playerStatsRow => 'Статистика на възпроизвеждането';

  @override
  String get playerStatsRowLine =>
      'Показва декодер, битрейт, буфер и изпуснати кадри върху филма';

  @override
  String get playerSeekPicturesRow => 'Кадри над лентата за превъртане';

  @override
  String get playerSubtitleLanguageAuto =>
      'Езикът на приложението или английски, ако няма субтитри на него';

  @override
  String playerStartupTrying(String source) {
    return 'Опитване: $source';
  }

  @override
  String get playerStartupChecking => 'Проверка на източниците…';

  @override
  String get playerStartupHeld => 'Изберете източник';

  @override
  String get playerStartupChooseFile => 'Изберете файл';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count файла',
      one: '$count файл',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Повторение';

  @override
  String get playerStartupElsewhere => 'Друг плейър';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Отвори чрез $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player не може да изпрати $headers, а този източник може да ги изисква.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player го пуска от началото.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player липсва на това устройство.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player не отвори линка.';
  }

  @override
  String get nuvioSearchForStreams => 'Потърси източници';

  @override
  String get stremioSearchAddons => 'Потърси в добавките';

  @override
  String sourcesDebridSending(String service) {
    return 'Изпращане на magnet към $service…';
  }

  @override
  String get sourcesDebridReading => 'Прочитане на съдържанието на торента…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: подготовка…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: изтеглени $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'Отключване на директния линк…';

  @override
  String get titleForgetFailed =>
      'Заглавието не можа да се премахне от историята';

  @override
  String get titleStillLoading => 'Още се зарежда – по-бавно от обичайното.';

  @override
  String get titleOpening => 'Отваряне…';

  @override
  String get titleBookmarked => 'В отметките';

  @override
  String get titleNameCopied => 'Копирано в клипборда';

  @override
  String titleRuntimeShort(int count) {
    return '$count мин';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours ч';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours ч $minutes мин';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'Епизод $number от сезон $season';
  }

  @override
  String get titleNextEpisode => 'Следващият епизод';

  @override
  String titleAirsIn(String episode) {
    return '$episode се излъчва след';
  }

  @override
  String get titleAiringNow => 'Излъчва се сега';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days дни',
      one: '$days ден',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours ч';
  }

  @override
  String get titleSortAscending => 'Подреждане на епизодите, възходящо';

  @override
  String get titleSortDescending => 'Подреждане на епизодите, низходящо';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Епизоди от $from до $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, смяна на обхвата';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label специален епизод $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'Специален епизод $episode';
  }

  @override
  String get titleMarkWatched => 'Отбележи като гледан';

  @override
  String get titleMarkUnwatched => 'Отбележи като негледан';

  @override
  String get titleMarkUpTo => 'Отбележи този и предишните като гледани';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString епизода са отбелязани като гледани',
      one: '$countString епизод е отбелязан като гледан',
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
      other: '$countString епизода са отбелязани като негледани',
      one: '$countString епизод е отбелязан като негледан',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Отмени: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. „Отмени“ е над епизодите.';
  }

  @override
  String get titleMarksUndone => 'Отменено';

  @override
  String get titleUndoFailed => 'Неуспешна отмяна. Опитайте отново.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Неуспешно зареждане: $season. Нищо не е отбелязано.';
  }

  @override
  String get titleMarksNotSaved => 'Неуспешно запазване. Нищо не е отбелязано.';

  @override
  String titleLoadingSeason(String season) {
    return 'Зареждане: $season…';
  }

  @override
  String get titleSelectEpisodes => 'Избери епизоди';

  @override
  String get titleSelectThis => 'Избери';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Избрани: $countString';
  }

  @override
  String get titleSelectAll => 'Избери всички';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Всички $countString';
  }

  @override
  String get titleSelectSeasons => 'Всички сезони';

  @override
  String get titleStopSelecting => 'Край на избора';

  @override
  String get titleUnwatched => 'Негледано';

  @override
  String titleSelectNoSeason(String season) {
    return 'Неуспешно зареждане: $season. Не е избрано нищо повече.';
  }

  @override
  String get titleFiller => 'Филър';

  @override
  String get titleRecap => 'Епизод-резюме';

  @override
  String get titleSkipFiller => 'Пропускай филър епизодите';

  @override
  String get titleSkipFillerLine => 'Филър епизоди и резюмета';

  @override
  String get titleCast => 'Актьорски състав';

  @override
  String titleCastVoice(String name) {
    return 'Глас: $name';
  }

  @override
  String get titleTrailers => 'Трейлъри и екстри';

  @override
  String get titleTrailer => 'Трейлър';

  @override
  String titleTrailerNumber(int number) {
    return 'Трейлър $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked доставчика',
      one: '$asked доставчик',
    );
    return '$having от $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Търсено при $count доставчика',
      one: 'Търсено при $count доставчик',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count доставчика не отговориха',
      one: '$count доставчик не отговори',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Търсене при доставчиците ви';

  @override
  String get titleMoreLikeThis => 'Подобни заглавия';

  @override
  String get nuvioChooseEpisode => 'Избери епизод';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count скрейпъра',
      one: '$count скрейпър',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'Потърси в добавките: С$season Е$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count добавки',
      one: '$count добавка',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count източника',
      one: '$count източник',
    );
    String _temp1 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other: '$others не могат да се запазят',
      one: '$others не може да се запази',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String get titleTorrentsStay =>
      'На това устройство торентите се пускат във вградения плейър.';

  @override
  String titleTorrentRefused(String player) {
    return 'Системата не позволи на SkyStream да работи на заден план за $player, затова видеото се отвори във вградения плейър.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'В този торент има няколко видеа, а $player не може да попита кое, затова се отвори вграденият плейър.';
  }

  @override
  String get sourcesByHand => 'Ръчно търсене';

  @override
  String get sourcesByHandHelp =>
      'Въведете заглавие или TMDB ID. Търси се отново само в скрейпърите за Nuvio.';

  @override
  String get sourcesByHandField => 'Заглавие или TMDB ID';

  @override
  String get sourcesByHandNeedsKey =>
      'Без TMDB ключ работи само ID, например tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'За IMDb ID е нужен TMDB ключ. TMDB ID работи и без него.';

  @override
  String get sourcesByHandIsFilm => 'Този адрес е на филм, а това е сериал.';

  @override
  String get sourcesByHandIsSeries => 'Този адрес е на сериал, а това е филм.';

  @override
  String get sourcesByHandFailed =>
      'TMDB не отговаря, но с ID може да се търси.';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB ID $id';
  }

  @override
  String get sourcesByHandReset => 'Нулирай';

  @override
  String sourcesSearchingFor(String title) {
    return 'Търсене: $title';
  }

  @override
  String get titleFindStreams => 'Към източниците';

  @override
  String get titleDirectLinks => 'Още източници';

  @override
  String get titleDirectFromScrapers =>
      'Източници по TMDB ID, най-добрите са първи.';

  @override
  String get titleDirectFromAddons => 'От добавките ви, най-добрите са първи.';

  @override
  String get titleDirectFromBoth =>
      'От добавките и скрейпърите ви, най-добрите са първи.';

  @override
  String get titleStreamsFromAddons => 'Източници от включените ви добавки';

  @override
  String get titleNoAddonHasIt =>
      'Никоя от добавките ви няма източници за това заглавие.';

  @override
  String get titleNoDirectNotLinked =>
      'Това аниме няма съответствие в TMDB, затова не могат да се намерят още източници.';

  @override
  String get titleNoDirectNeedsKey =>
      'Приложението няма TMDB ключ, затова не могат да се намерят още източници.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB отказа ключа, затова не могат да се намерят още източници.';

  @override
  String get titleNoDirectUnreachable =>
      'TMDB не отговаря, затова не могат да се намерят още източници.';

  @override
  String get titleDetailRelease => 'Година';

  @override
  String get titleDetailAwards => 'Награди';

  @override
  String get titleDetailAddon => 'Добавка';

  @override
  String get titleDetailImdbId => 'IMDb ID';

  @override
  String get titleStatusRumored => 'Слухове';

  @override
  String get titleStatusPlanned => 'Планиран';

  @override
  String get titleStatusInProduction => 'В продукция';

  @override
  String get titleStatusPostProduction => 'Постпродукция';

  @override
  String get titleStatusReleased => 'Излязъл';

  @override
  String get titleStatusReturning => 'Очаква се продължение';

  @override
  String get titleStatusEnded => 'Приключил';

  @override
  String get titleStatusPilot => 'Пилотен епизод';

  @override
  String get titleStatusNotReleased => 'Още не е излязло';

  @override
  String get titleStatusOnHiatus => 'Временно прекъснато';

  @override
  String titleCreditDirector(String names) {
    return 'Режисьор: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Създател: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Сценарист: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names и още $count',
      one: '$names и още $count',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'Изтеглянето е в опашката';

  @override
  String get downloadIsStarting => 'Изтеглянето стартира';

  @override
  String downloadIsRunning(String percent) {
    return 'Изтегляне $percent';
  }

  @override
  String get downloadIsPaused => 'Изтеглянето е на пауза';

  @override
  String get downloadIsWaiting => 'Изтеглянето изчаква';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    String _temp0 = intl.Intl.pluralLogic(
      percent,
      locale: localeName,
      other: '$percentString процента',
      one: '$percentString процент',
    );
    return '$_temp0';
  }

  @override
  String get titleDetailWriter => 'Сценарист';

  @override
  String get titleProduction => 'Продукция';

  @override
  String titleTagline(String tagline) {
    return '„$tagline“';
  }

  @override
  String get titleSelectSource => 'Избери източник';

  @override
  String get titleDownloadChecking => 'Проверка…';

  @override
  String get titleDownloadSizeUnknown => 'Неизвестен размер';

  @override
  String get titleDownloadToUsual => 'Ще се запази в папката „Изтегляния“';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Ще се запази в папката $folder';
  }

  @override
  String get titleDownloadToApp => 'Ще се запази сред файловете на SkyStream';

  @override
  String get titleDownloadNone =>
      'Никой от тези източници не може да се запази.';

  @override
  String get titleDownloadBegun => 'Изтеглянето започна';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'После още $countString епизода, всеки от подобен източник',
      one: 'После още $countString епизод от подобен източник',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Първи от $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Изтеглят се $countString епизода',
      one: 'Изтегля се $countString епизод',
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

    return 'Добавени в изтеглянията епизоди: само $countString от $totalString.';
  }

  @override
  String get titleDownloadOpenSettings => 'Системни настройки';

  @override
  String get titleNoEpisodesNotLinked =>
      'Това аниме няма съответствие в TMDB, затова епизодите му не могат да се покажат.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'Приложението няма TMDB ключ, затова епизодите не могат да се покажат.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB отказа ключа, затова епизодите не могат да се покажат.';

  @override
  String get titleNoEpisodesUnreachable =>
      'TMDB не отговаря, затова епизодите не могат да се покажат.';

  @override
  String get titleCopyOutOfReach =>
      'Изтегленото копие не е достъпно. Свързана ли е картата или дискът?';

  @override
  String get titleSelectEpisode => 'Избери епизод';

  @override
  String get playerReasonLinkNotRenewed =>
      'линкът е изтекъл и не можа да се поднови';

  @override
  String get extFilesMissing => 'Файловете липсват';

  @override
  String get extFaultEmpty => 'Въведете адрес или код';

  @override
  String get extFaultEmptyAddress => 'Въведете адрес';

  @override
  String get extFaultBadAddress => 'Това не е нито уеб адрес, нито код';

  @override
  String get extFaultNoAddress => 'Това не е уеб адрес';

  @override
  String get extFaultUnknownCode =>
      'Няма хранилище с този код. Проверете как е изписан.';

  @override
  String get extFaultCodeServiceBusy =>
      'Услугата, която разпознава кодовете, е заета. Опитайте отново след минута или въведете адреса на самото хранилище.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'На този адрес има уеб страница. Адресът на самата добавка води към файл, често manifest.json.',
      'other': 'На този адрес има уеб страница. Адресът на самото хранилище води към файл, чието име често завършва на .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'На този адрес има файл, но той не е добавка',
      'other': 'На този адрес има файл, но той не е хранилище',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Файлът е повреден и не може да се прочете. Само собственикът му може да го поправи.';

  @override
  String get extFaultChangedKind =>
      'На този адрес вече има нещо друго. Премахнете адреса и после го добавете отново.';

  @override
  String get extFollowAgain =>
      'На този адрес вече има едно хранилище, а не списък. Отпишете се от колекцията и добавете адреса отново.';

  @override
  String get extFaultEmptyList => 'В списъка няма нищо за инсталиране';

  @override
  String extFaultTooMany(String count) {
    return 'Списъкът е по-дълъг, отколкото приложението може да следи (най-много $count)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Сайтът $host не е намерен. Проверете връзката си и адреса.',
      'other': 'Адресът не е намерен. Проверете него и връзката си.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Неуспешно свързване: $host. Проверете връзката си или опитайте по-късно.',
      'other':
          'Неуспешно свързване. Проверете връзката си или опитайте по-късно.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Сайтът $host се бави твърде много с отговора. Опитайте отново по-късно.',
      'other': 'Отговорът се бави твърде много. Опитайте отново по-късно.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Връзката към $host не е сигурна. Проверете датата и часа на устройството си.',
      'other':
          'Връзката не е сигурна. Проверете датата и часа на устройството си.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Ако GitHub е блокиран при вас, включете „GitHub прокси“.';
  }

  @override
  String get extFaultNotFound => 'На този адрес няма нищо';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Сайтът $host отказва да отговаря на това приложение',
      'other': 'Сайтът отказва да отговаря на това приложение',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Сайтът $host иска пауза. Опитайте отново след няколко минути.',
      'other': 'Сайтът иска пауза. Опитайте отново след няколко минути.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Сайтът $host има проблем в момента (грешка $number). Опитайте по-късно.',
      'other':
          'Сървърът има проблем в момента (грешка $number). Опитайте по-късно.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Твърде голям размер за зареждане (най-много $size)';
  }

  @override
  String get extFaultNoRoom =>
      'Хранилищата ви са твърде големи, взети заедно. Първо премахнете някое.';

  @override
  String get extFaultBadDownload => 'Изтегленият файл е повреден';

  @override
  String get extFaultWrongPlugin =>
      'Изтегленото е друго разширение, а не това от списъка, затова не е инсталирано';

  @override
  String get extFaultNameClash =>
      'Инсталирано разширение използва същото име на папка';

  @override
  String get extFaultReservedName =>
      'Името е запазено за приложението, затова инсталирането не е възможно';

  @override
  String get extFaultNoSpace => 'На това устройство няма свободно място';

  @override
  String get extFaultMemory =>
      'Нужна е повече оперативна памет, отколкото това устройство може да даде';

  @override
  String get extFaultHung =>
      'Спря да отговаря два пъти. Нов опит ще има при следващото стартиране на приложението.';

  @override
  String get extFaultLoadFailed => 'Не може да се зареди';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Не може да се зареди: $words';
  }

  @override
  String get playerPipRowOn =>
      'Видеото продължава в малък прозорец и когато излезете от приложението';

  @override
  String get playerPictureInPicture => 'Картина в картината';

  @override
  String get playerInPictureInPicture =>
      'Възпроизвежда се като картина в картината';

  @override
  String get playerBringPictureBack => 'Върни картината тук';

  @override
  String playerSpokenLeft(String time, String length) {
    return '$time до края, общо $length';
  }

  @override
  String get playerShowTimeLeft => 'Показване на оставащото време';

  @override
  String get playerShowTimePlayed => 'Показване на изминалото време';

  @override
  String get playerAutoplayNextTitle => 'Пускай следващия епизод';

  @override
  String get playerAutoplayNextOn =>
      'Следващият епизод започва автоматично, когато предишният свърши';

  @override
  String get playerAutoplayNextOff =>
      'Следващият епизод се предлага, но не започва автоматично';

  @override
  String get settingsSkipFillerLine =>
      'Пропуска филър епизодите и резюметата в анимето';

  @override
  String get playerBufferLength => 'Дължина на буфера';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'До $minutes мин';
  }

  @override
  String get playerBufferLengthNote =>
      'По-дългият буфер помага, когато връзката прекъсва. Ограничението идва от оперативната памет: колкото по-добра е картината, толкова по-малко минути се събират.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'До $minutes мин, HLS видеа до 2 мин';
  }

  @override
  String get playerDecoder => 'Декодер';

  @override
  String get playerDecoderAutoLine =>
      'Каквото е най-подходящо за това устройство';

  @override
  String get playerDecoderDeviceFirst => 'Първо устройството';

  @override
  String get playerDecoderDeviceFirstLine =>
      'Приложението декодира това, което устройството не може';

  @override
  String get playerDecoderAppFirst => 'Първо приложението';

  @override
  String get playerDecoderAppFirstLine =>
      'Пробвайте го, когато картината е развалена. Изисква повече енергия';

  @override
  String get playerDecoderDeviceOnly => 'Само устройството';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'Каквото устройството не може да декодира, не се възпроизвежда';

  @override
  String get playerDecoderAppSound =>
      'Картина от устройството, звук от приложението';

  @override
  String get playerDecoderAppSoundLine =>
      'Пробвайте го, когато звукът липсва или прекъсва';

  @override
  String get playerDecoderDeviceSound =>
      'Картина от устройството, звук първо от устройството';

  @override
  String get playerDecoderDeviceSoundLine =>
      'Приложението декодира само звука, който устройството не може';

  @override
  String get playerDecoderSwitchOn =>
      'Видеата се декодират от видеокартата, което пести енергия';

  @override
  String get playerDecoderSwitchOff =>
      'Видеата се декодират от процесора. Може да помогне, когато картината е развалена';

  @override
  String get playerNightMode => 'Нощен режим';

  @override
  String get playerNightModeLine =>
      'Прави тихите гласове по-силни, а шумните сцени – по-тихи';

  @override
  String get playerNightModeNotHls =>
      'Прави тихите гласове по-силни, а шумните сцени – по-тихи, но не и в HLS видеа';

  @override
  String get playerPassthrough => 'Препращане на звука';

  @override
  String get playerPassthroughAutoLine =>
      'Телевизорът или ресийвърът получава оригиналния звук, например Dolby, когато го поддържа';

  @override
  String get playerPassthroughOffLine =>
      'Това устройство декодира звука. Пробвайте го, когато не чувате нищо';

  @override
  String get playerPassthroughNightMode =>
      'Не се използва, докато нощният режим е включен';

  @override
  String get playerPassthroughAppSound =>
      'Не се използва, докато приложението декодира звука';

  @override
  String get playerAdvanced => 'За напреднали';

  @override
  String get playerToneMapping => 'Тонално преобразуване';

  @override
  String get playerToneMappingNote =>
      'Как изглежда HDR видео на екран без HDR. Опитайте с друг вариант, когато филмите са твърде тъмни или твърде бледи.';

  @override
  String get playerDeinterlace => 'Деинтерлейсинг';

  @override
  String get playerDeinterlaceNote =>
      'Премахва тънките линии, които се виждат при движение в телевизионни записи.';

  @override
  String get playerBackgroundAudio => 'Възпроизвеждане на заден план';

  @override
  String get playerBackgroundAudioLine =>
      'Видеото се чува и когато отворите друго приложение или изключите екрана';

  @override
  String get settingsCrashNotice => 'SkyStream се затвори неочаквано.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Запазете отчет от $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Сподели отчет';

  @override
  String get settingsCrashNoticeSave => 'Запази отчет…';

  @override
  String get settingsResetAlso =>
      'Изтеглянията и данните за вход в услугите за проследяване и debrid остават. Акаунтите за субтитри и собствените ви API ключове се премахват от приложението.';

  @override
  String get settingsResetConfirm => 'Нулирай';

  @override
  String get settingsResetClearing => 'Изчистване…';

  @override
  String get settingsResetDone =>
      'Настройките, отметките и историята са изчистени.';

  @override
  String get settingsResetRefused => 'Неуспешно нулиране. Нищо не е променено.';

  @override
  String get settingsResetNeedsRoom => 'Може да е нужно свободно място.';

  @override
  String get settingsResetPartly => 'Част от данните не можа да се изчисти.';

  @override
  String get settingsResetAgain =>
      'Рестартирайте SkyStream и опитайте отново. Може да е нужно свободно място.';

  @override
  String get settingsFactoryStays =>
      'Завършените изтегляния остават на това устройство, но SkyStream вече няма да ги показва. Накрая SkyStream ще се затвори. Отворете приложението отново, за да започнете начисто.';

  @override
  String get settingsFactorySure => 'Разбирам, че това не може да се отмени';

  @override
  String get settingsFactoryStopped =>
      'Нулирането спря. Незавършените изтегляния може да са изтрити, а всичко останало е както преди. Освободете място и опитайте отново.';

  @override
  String get settingsFactoryDownloads =>
      'Незавършените изтегляния не можаха да се изтрият.';

  @override
  String get settingsFactoryDownloadsOff =>
      'Изтеглянията ще работят отново, след като рестартирате SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'Данните ви за вход не можаха да се изтрият: системният ключодържател е заключен или не отговаря.';

  @override
  String get settingsFactoryRest => 'Изтрий останалото';

  @override
  String get settingsFactoryRefused =>
      'Android не позволи на SkyStream да изтрие данните си. Можете да го направите от страницата на приложението в Android: „Хранилище“, после „Изчистване на данните“.';

  @override
  String get settingsFactoryOpenSettings => 'Настройки на Android';

  @override
  String get settingsFactoryDone =>
      'Готово. Отворете SkyStream отново, за да започнете начисто.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream още не можа да изтрие всичко. Може би друго приложение държи някой файл отворен.';

  @override
  String get settingsResetOnly => 'Нулирай настройките';

  @override
  String get settingsResetOnlyLine =>
      'Настройките ви се връщат към стойностите по подразбиране, а данните за вход, запазени с тях, се премахват. Всичко друго остава.';

  @override
  String get settingsSearch => 'Търсене в настройките';

  @override
  String get settingsLogs => 'Логове';

  @override
  String get settingsLogsNote =>
      'Какво е правило приложението наскоро, най-новото е отгоре. Отчетът съдържа и това, а също скорошните сривове и вида на устройството. В него може да има заглавия, сайтове и имена на папки; паролите и ключовете са премахнати.';

  @override
  String get settingsLogsEmpty => 'Още нищо не е записано.';

  @override
  String get settingsReportSaveAs => 'Запази…';

  @override
  String get settingsReportSave => 'Запази отчет';

  @override
  String get settingsReportSaveLine => 'Като текстов файл в Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Запазено като $file';
  }

  @override
  String get settingsReportFailed => 'Отчетът не можа да се запише.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream няма право да записва файлове тук. Разрешете го в настройките на устройството.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count лиценза',
      one: '$count лиценз',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Създадено с Flutter';

  @override
  String get settingsLicencesUnread => 'Лицензите не можаха да се прочетат.';

  @override
  String get settingsStorage => 'Памет и нулиране';

  @override
  String get settingsCacheNotCleared => 'Част от кеша не можа да се изчисти.';

  @override
  String updateYouHave(String version) {
    return 'Вашата версия: $version';
  }

  @override
  String get updateWhatsNew => 'Какво ново';

  @override
  String get updateHide => 'Скрий';

  @override
  String get updateHideLine => '„Назад“ скрива това. Изтеглянето продължава.';

  @override
  String updateReady(String version) {
    return 'Версия $version на SkyStream е готова за инсталиране.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Инсталирайте я от $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream още няма право да инсталира приложения. Разрешете го и опитайте отново.';

  @override
  String get updateNotOpened => 'Инсталаторът не се отвори. Опитайте отново.';

  @override
  String get updateGone => 'Изтегленият файл вече липсва. Изтеглете го отново.';

  @override
  String get updateStopped => 'Изтеглянето спря. Опитайте отново.';

  @override
  String get updateNoNetwork =>
      'Актуализацията не можа да се изтегли: няма мрежа.';

  @override
  String get updateDamaged => 'Файлът пристигна повреден. Опитайте отново.';

  @override
  String updateNoRoom(String size) {
    return 'Няма достатъчно място: за актуализацията са нужни $size.';
  }

  @override
  String get updateNoFile => 'В тази версия няма файл за вашето устройство.';

  @override
  String get updateOpenPage => 'Страница на версията';

  @override
  String updateUpToDate(String when) {
    return 'Най-нова версия · проверено: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'Налична е версия $version на SkyStream';
  }

  @override
  String updateComing(String percent) {
    return 'Изтегляне · $percent';
  }

  @override
  String get updateReadyLine => 'Готово за инсталиране';

  @override
  String get updateChecking => 'Проверка…';

  @override
  String get updateNeverChecked => 'Още не е проверено';

  @override
  String get updateCheckNoNetwork => 'Неуспешна проверка: няма мрежа';

  @override
  String get updateCheckNoAnswer => 'Неуспешна проверка: GitHub не отговаря';

  @override
  String get updateCheckTooMany =>
      'Неуспешна проверка: твърде много заявки. Опитайте отново по-късно.';

  @override
  String get updateCheckUnread =>
      'Неуспешна проверка: отговорът на GitHub не може да се прочете';

  @override
  String get providersAllOff => 'Доставчиците ви са изключени';

  @override
  String get providersAllOffBody => 'Включете някой в „Разширения“.';

  @override
  String get playerKeepRunningChannel => 'Торенти в друг плейър';

  @override
  String get playerKeepRunningTitle => 'SkyStream продължава да работи';

  @override
  String get playerKeepRunningText =>
      'Другият плейър получава видеото оттук. „Спри“ го спира и там.';

  @override
  String get playerKeepRunningStop => 'Спри';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Това е добавка за $system. Добавете я в „$page“.',
      'other': 'Това е хранилище за $system. Добавете го в „$page“.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Проверка…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Хранилище $done/$total: проверка…',
      one: 'Проверка на $total хранилище…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Актуализиране на $count доставчика…',
      one: 'Актуализиране на $count доставчик…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Офлайн · инсталираното работи';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count изискват внимание',
      one: '$count изисква внимание',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Неуспешна проверка: $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Неуспешна проверка на $count хранилища',
      one: 'Неуспешна проверка на $count хранилище',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return 'актуализирани: $count';
  }

  @override
  String get extHubUpToDate => 'Всичко е актуално';

  @override
  String get extHubAutomatic => 'Автоматични актуализации';

  @override
  String get extNotChecked => 'Още не е проверено';

  @override
  String extChecked(String when) {
    return 'проверено $when';
  }

  @override
  String get extAgoNow => 'току-що';

  @override
  String extAgoMinutes(int count) {
    return 'преди $count мин';
  }

  @override
  String extAgoHours(int count) {
    return 'преди $count ч';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'преди $count дни',
      one: 'преди $count ден',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Инсталиране…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Актуализиране до $version…';
  }

  @override
  String get extRowUpdating => 'Актуализиране…';

  @override
  String get extRowRemoving => 'Премахване…';

  @override
  String get extRowLoading => 'Зареждане…';

  @override
  String get extRowInstallFailed => 'Неуспешно инсталиране';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Неуспешно актуализиране до $version';
  }

  @override
  String get extRowUpdateFailed => 'Неуспешно актуализиране';

  @override
  String get extRowRemoveFailed => 'Неуспешно премахване';

  @override
  String extRowUpdatedTo(String version) {
    return 'Актуализирано до $version';
  }

  @override
  String get extRowUpdated => 'Актуализирано';

  @override
  String get extRowRemoved => 'Премахнато';

  @override
  String extRowNewer(String version) {
    return 'Налична е версия $version';
  }

  @override
  String extCheckRunning(String host) {
    return 'Проверка в сайта $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'Сайтът $host не отговаря';
  }

  @override
  String extCheckBlocked(String host) {
    return 'Сайтът $host блокира това приложение';
  }

  @override
  String extCheckElsewhere(String host) {
    return 'Сайтът $host води към друг сайт';
  }

  @override
  String extCheckNotCleared(String host) {
    return 'Сайтът $host още иска проверка';
  }

  @override
  String get extCheckOutdated =>
      'Нужна е по-нова версия на Android System WebView';

  @override
  String extCheckRefused(String host) {
    return 'Сайтът $host още отказва достъп на приложението';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return 'Сайтът $host продължава да иска проверка';
  }

  @override
  String get extInstallCopy => 'Инсталирай оттук';

  @override
  String extInstallNamed(String name) {
    return 'Инсталирай $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Инсталирай $name оттук';
  }

  @override
  String get extNotInAnyRepository => 'Не е в нито едно хранилище';

  @override
  String get extBadgeDown => 'Не работи';

  @override
  String get extBadgeSlow => 'Бавно';

  @override
  String get extBadgeBeta => 'Бета';

  @override
  String get extBadgeNew => 'Ново';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString доставчика',
      one: '$countString доставчик',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'инсталирани: $countString';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'нови: $countString';
  }

  @override
  String get extRepoEmpty => 'Празен списък';

  @override
  String get extRepoFailed => 'Неуспешно зареждане';

  @override
  String extRepoFrom(String name) {
    return 'От колекцията $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Абонамент за $countString хранилища',
      one: 'Абонамент за $countString хранилище',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'В хранилищата';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Търсене сред $countString доставчика',
      one: 'Търсене сред $countString доставчик',
      zero: 'Търсене на доставчици',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Няма намерен доставчик за „$query“';
  }

  @override
  String get extNothingInstalled =>
      'Още няма нищо инсталирано. Отворете хранилище по-долу, за да инсталирате доставчици.';

  @override
  String get extFirstRunTitle => 'Добавете хранилище, за да имате доставчици';

  @override
  String get extFirstRunBody =>
      'В хранилищата са доставчиците, които можете да инсталирате. Поставете адрес или въведете код.';

  @override
  String get extAddRepository => 'Добави хранилище';

  @override
  String get refreshRepository => 'Презареди';

  @override
  String extensionSystemOff(String system) {
    return 'Поддръжката на $system е изключена';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Настройки · версия $version';
  }

  @override
  String get extFormProviders => 'Доставчици';

  @override
  String get extFormNoneOn => 'Нито един от доставчиците не е включен';

  @override
  String get extFormAddress => 'Адрес на сайта';

  @override
  String get extFormAddressOwn => 'Адресът от разширението';

  @override
  String get extFormAddressOther => 'Друг адрес…';

  @override
  String get extFormNothing => 'Тук няма нищо за настройване.';

  @override
  String get extFormSwitchOn =>
      'Включете разширението, за да видите всички настройки.';

  @override
  String get extFormNotRunning => 'Разширението не работи в момента';

  @override
  String get extFormReading => 'Прочитане на настройките…';

  @override
  String extFormMissing(String reason) {
    return 'Може да липсват някои настройки: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Отхвърляне на промените?';

  @override
  String get extFormDiscard => 'Отхвърли';

  @override
  String get extFormKeepEditing => 'Продължи редактирането';

  @override
  String get extFormNotSaved =>
      'Неуспешно запазване. Промените ви са още тук. Опитайте отново.';

  @override
  String get extFormNoRoom =>
      'Неуспешно запазване: на устройството няма място. Промените ви са още тук. Освободете място и запазете отново.';

  @override
  String get extFormSaved => 'Настройките са запазени';

  @override
  String extFormProvidersOff(int off, int all) {
    return 'Изключени доставчици: $off от $all';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'Това ще инсталира версия $version от хранилището $repoName на мястото на сегашното копие и след това актуализациите ще идват само от $repoName.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Настройките ви в разширението, включително паролите, остават при сегашното копие и се връщат, ако се върнете към него. Новото копие започва начисто. Инсталирайте го само ако имате доверие на хранилището $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Продължи от $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Продължи от $time, където сте спрели на друго устройство';
  }

  @override
  String extInstallFrom(String name) {
    return 'Инсталирай от $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Актуализации от';

  @override
  String get extDetailAlsoIn => 'Също и в';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version (налична е $newer)';
  }

  @override
  String get extDetailAuthors => 'Автори';

  @override
  String get extDetailLanguages => 'Езици';

  @override
  String get extDetailTypes => 'Видове';

  @override
  String get extDetailSize => 'Размер';

  @override
  String get extDetailPackage => 'ID на пакета';

  @override
  String get extDetailUnlisted =>
      'Продължава да работи, но вече без актуализации';

  @override
  String extDetailUndo(String name) {
    return 'За да отмените това, инсталирайте отново от хранилището $name';
  }

  @override
  String extRemoveBody(String name) {
    return 'Отметките от разширението $name остават. Настройките ви в него, включително паролите, остават на това устройство, докато не ги изтриете.';
  }

  @override
  String get extForget => 'Изтрий настройките';

  @override
  String extForgetTitle(String name) {
    return 'Изтриване на настройките на $name?';
  }

  @override
  String get extForgetBody =>
      'Всичко, което разширението пази на това устройство, ще се изтрие, включително паролите. Ако го инсталирате отново, ще започне начисто.';

  @override
  String extForgotten(String name) {
    return 'Настройките на $name са изтрити';
  }

  @override
  String extToastInstalled(String name) {
    return 'Инсталирано: $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'Актуализирано: $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Неуспешно инсталиране: $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Неуспешно актуализиране: $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Неуспешно премахване: $name';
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
          'Това премахва хранилището и $countString доставчика, инсталирани от него.',
      one:
          'Това премахва хранилището и $countString доставчик, инсталиран от него.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Това премахва хранилището.';

  @override
  String get extRemoveRepoNothing => 'Нищо не е инсталирано от него.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString доставчика остават и ще се актуализират от хранилището $name.',
      one:
          '$countString доставчик остава и ще се актуализира от хранилището $name.',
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
      other: '$countString доставчика остават, но вече без актуализации.',
      one: '$countString доставчик остава, но вече без актуализации.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'Настройките на премахнатите разширения, включително паролите, остават на това устройство.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'Абонаментът за колекцията $name се прекратява.';
  }

  @override
  String get extRemoveRepoChanged => 'Междувременно нещо се промени.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'Това ще инсталира версия $version от хранилището $repoName и след това актуализациите ще идват само от $repoName.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'Каквото премахнатото копие е оставило на това устройство, включително паролите, остава негово и новото копие не може да го прочете. Инсталирайте новото копие само ако имате доверие на хранилището $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Възпроизвежда торенти през вашата debrid услуга, чрез директни линкове.';

  @override
  String get debridNotPremium => 'Акаунтът не е премиум';

  @override
  String debridCodeRefused(String service) {
    return 'Услугата $service вече не приема кода';
  }

  @override
  String get debridCodeUnread =>
      'Запазеният код не може да се прочете в момента';

  @override
  String get debridStoreUnread =>
      'Защитената памет не може да се прочете в момента';

  @override
  String get debridService => 'Услуга';

  @override
  String get debridCode => 'Код';

  @override
  String get debridShowCode => 'Покажи кода';

  @override
  String debridCodeFrom(String page) {
    return 'Копирайте го от $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Въведете кода си от $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Въведете кода си от $service. Ако има запазен, той не може да се прочете в момента.';
  }

  @override
  String get debridCodeSaved => 'Има запазен код.';

  @override
  String get debridReplace => 'Замени';

  @override
  String debridCodeWrong(String service) {
    return 'Според $service този код е грешен. Копирайте го отново от страницата на акаунта си.';
  }

  @override
  String debridNoAnswer(String service) {
    return 'Услугата $service не отговори навреме.';
  }

  @override
  String get debridOffline => 'Изглежда, че сте офлайн.';

  @override
  String debridTrouble(String service) {
    return 'Услугата $service има проблем в момента.';
  }

  @override
  String debridTooMany(String service) {
    return 'Твърде много заявки към $service. Изчакайте една минута.';
  }

  @override
  String debridBlocked(String service) {
    return 'Услугата $service отказва тази мрежа. Причината може да е VPN или вашият интернет доставчик.';
  }

  @override
  String debridLocked(String service) {
    return 'Услугата $service е заключила този акаунт.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service съобщава: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return 'SkyStream не може да прочете отговора на $service. Опитайте отново по-късно.';
  }

  @override
  String get debridNotSaved => 'Кодът не можа да се запази. Пълен ли е дискът?';

  @override
  String get debridNotDeleted =>
      'Кодът не можа да се изтрие. Пълен ли е дискът?';

  @override
  String get debridCodeUnreadNote =>
      'Запазеният код не може да се прочете в момента. Докато е така, debrid не работи.';

  @override
  String get debridStoreUnreadNote =>
      'Защитената памет не може да се прочете в момента. Ако в нея има запазен код, той не работи, докато е така.';

  @override
  String get debridDisconnectBody =>
      'Запазеният код ще се изтрие. За да се свържете отново, ще трябва пак да го въведете.';

  @override
  String get libraryReasonDebridSignIn => 'Влезте в debrid услугата си';

  @override
  String get libraryReasonDebridAccount => 'Лимитът за debrid е изчерпан';

  @override
  String get libraryReasonDebridFetch =>
      'Debrid услугата не можа да изтегли файла';

  @override
  String get libraryDebridFetches => 'Debrid услугата изтегля файла';

  @override
  String get libraryNoticeOpen =>
      'Отворете SkyStream, за да продължи изтеглянето.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString изтегляния',
      one: '$countString изтегляне',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count изтегляния завършиха',
      one: '$count изтегляне завърши',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count изтегляния спряха',
      one: '$count изтегляне спря',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'Изчаква се свободна оперативна памет на устройството';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Инсталирай всички ($countString)';
  }

  @override
  String get extAllInstalled => 'Всички са инсталирани';

  @override
  String get extStop => 'Спри';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Инсталиране: $atString от $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'с грешка: $countString';
  }

  @override
  String get extInstallStopped => 'Спряно';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString са от друго хранилище',
      one: '$countString е от друго хранилище',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Инсталирано от хранилището $name';
  }

  @override
  String get extStopFollowing => 'Отпиши се';

  @override
  String extStopFollowingAsk(String name) {
    return 'Отписване от колекцията $name?';
  }

  @override
  String get extStopFollowingBody =>
      'Хранилищата от нея остават заедно с разширенията си. Новите в списъка ѝ вече няма да се добавят.';

  @override
  String get extCollectionBrought => 'Хранилища от тази колекция';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Липсват още $count хранилища от списъка ѝ.',
      one: 'Липсва още $count хранилище от списъка ѝ.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone => 'Нито едно от хранилищата ѝ не е тук.';

  @override
  String get extAddHelp => 'Поставете адрес или въведете код.';

  @override
  String get extAddField => 'Адрес или код на хранилище';

  @override
  String get extAddPaste => 'Постави';

  @override
  String get extAddNothingToPaste => 'Няма текст за поставяне';

  @override
  String get extAddAdd => 'Добави';

  @override
  String get extAddAdding => 'Добавяне…';

  @override
  String extAddReading(int done, int total) {
    return 'Хранилище $done/$total…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Отвори „$page“';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'Добавено: $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'Добавено: $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Добавени са $count хранилища от колекцията $name',
      one: 'Добавено е $count хранилище от колекцията $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return 'Добавени хранилища от колекцията $name: $count от $total';
  }

  @override
  String extAddAlready(String name) {
    return 'Вече е добавено · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Настройки, изисква се внимание';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Актуализирано: $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Актуализирано: $first и $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Актуализирани са $count доставчика',
      one: 'Актуализиран е $count доставчик',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Нов доставчик: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Нови доставчици: $first и $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count нови доставчика',
      one: '$count нов доставчик',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Актуализирани са $count разширения',
      one: 'Актуализирано е $count разширение',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Ново разширение: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Нови разширения: $first и $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count нови разширения',
      one: '$count ново разширение',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Не се знае за кое хранилище са настройките на това разширение, затова новото копие може да ги прочете, включително паролите. Инсталирайте го само ако имате доверие на хранилището $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Настройките ви в разширението, включително паролите, са за копието от хранилището $repoName, затова новото копие ги получава. Инсталирайте го само ако имате доверие на хранилището $repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Настройките ви в разширението, включително паролите, се пазят за копието от хранилището $source. Новото копие не може да ги прочете. Инсталирайте го само ако имате доверие на хранилището $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Настройките ви в разширението, включително паролите, остават при сегашното копие. Новото копие получава обратно настройките ви от времето, когато разширението беше от хранилището $repoName. Инсталирайте го само ако имате доверие на това хранилище.';
  }

  @override
  String extKeptFrom(String source) {
    return 'Запазени са настройки за хранилището $source. Това копие не може да ги прочете.';
  }

  @override
  String get extKeptOld =>
      'Запазени са по-ранни настройки, но не се знае за кое хранилище са. Това копие не може да ги прочете.';

  @override
  String get extKeptUse => 'Използвай ги тук';

  @override
  String extKeptUseFrom(String source) {
    return 'Използвай настройките за $source';
  }

  @override
  String get extKeptUseOld => 'Използвай по-ранните настройки';

  @override
  String extKeptTitle(String name) {
    return 'Използване на тези настройки на $name тук?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Тогава това копие на $name ще може да прочете настройките ви за хранилището $source, включително паролите, а настройките ви в това копие ще се изтрият. Направете го само ако имате доверие на хранилището $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Не се знае за кое хранилище са тези настройки. Ако ги използвате, това копие на $name ще може да ги прочете, включително паролите, а настройките ви в това копие ще се изтрият. Направете го само ако имате доверие на хранилището $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name вече ги използва';
  }

  @override
  String get titleChannelDetails => 'Детайли за канала';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Качеството вече е $quality. $better е твърде тежко за това устройство.';
  }

  @override
  String get titleDownloadByDebrid => 'Debrid услугата ви изтегля това';

  @override
  String get titleDownloadAllByDebrid =>
      'Debrid услугата ви изтегля тези епизоди';

  @override
  String titleDebridRefused(String service) {
    return '$service отказва кода';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Въведете го отново от $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Актуализациите вече са от $name';
  }

  @override
  String get extAboutProvider => 'Относно доставчика';

  @override
  String extHubPaused(String system) {
    return '$system: изключено · актуализациите чакат';
  }

  @override
  String get extNuvioSwitch => 'Скрейпъри за Nuvio';

  @override
  String get extNuvioOn =>
      'Намират източници за филми и сериали заедно с другите ви разширения.';

  @override
  String get extNuvioOff =>
      'Изключено: в скрейпърите не се търсят източници. Нищо не се премахва.';

  @override
  String get extLeftForgetOne => 'Изтрий настройките';

  @override
  String get extLeftForget => 'Изтрий настройките';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Останаха настройки от $countString доставчика',
      one: 'Останаха настройки от $countString доставчик',
    );
    return '$_temp0';
  }

  @override
  String extLeftRow(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'останали настройки: $countString';
  }

  @override
  String extLeftTitle(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Изтриване на настройките на $countString доставчика?',
      one: 'Изтриване на настройките на $countString доставчик?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody =>
      'Изтриват се и паролите. Това не може да се отмени.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Изтрити са настройките на $countString доставчика',
      one: 'Изтрити са настройките на $countString доставчик',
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
      other: 'Неуспешно изтриване на настройките на $countString доставчика',
      one: 'Неуспешно изтриване на настройките на $countString доставчик',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Няма останали настройки за изтриване';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Актуализиране на $countString разширения…',
      one: 'Актуализиране на $countString разширение…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Офлайн · инсталираното работи';

  @override
  String get extHubAutomaticExtensions => 'Автоматични актуализации';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString разширения',
      one: '$countString разширение',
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
      other: 'Търсене сред $countString разширения',
      one: 'Търсене сред $countString разширение',
      zero: 'Търсене на разширения',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Няма намерено разширение за „$query“';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Още няма нищо инсталирано. Отворете хранилище по-долу, за да инсталирате разширения.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Добавете хранилище, за да имате разширения';

  @override
  String get extFirstRunExtensionsBody =>
      'В хранилищата са разширенията, които можете да инсталирате. Поставете адрес или въведете код.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Това премахва хранилището и $countString разширения, инсталирани от него.',
      one:
          'Това премахва хранилището и $countString разширение, инсталирано от него.',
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
      other: '$countString разширения остават, но вече без актуализации.',
      one: '$countString разширение остава, но вече без актуализации.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'Относно разширението';

  @override
  String get extAboutScraper => 'Относно скрейпъра';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Отметките от разширението $name остават.';
  }

  @override
  String get extAddHelpLink =>
      'Поставете адрес или линк cloudstreamrepo://, или въведете код.';

  @override
  String get extAddsRepositories => 'Добавя хранилища';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names и още $countString';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'Версия $version е готова. Ще се инсталира, когато поддръжката на $system е включена.';
  }

  @override
  String extAddedBy(String name) {
    return 'Добавено от $name';
  }

  @override
  String extOpenSite(String host) {
    return 'Отвори $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Поддръжка ($countString)';
  }

  @override
  String get extWindowOpening => 'Отваряне на настройките…';

  @override
  String get extWindowOpeningMessages => 'Отваряне на съобщенията…';

  @override
  String get extWindowNone => 'Вече няма прозорец с настройки';

  @override
  String get extWindowNoMessages => 'Вече няма съобщения';

  @override
  String get extWindowNotOpened => 'Прозорецът не можа да се отвори';

  @override
  String get extWindowApplying => 'Прилагане на настройките…';

  @override
  String get extWindowApplied => 'Настройките са приложени';

  @override
  String get extWindowNotApplied => 'Запазено, но сега не се зарежда';

  @override
  String get extWindowStopped => 'Прозорецът спря';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Това устройство има малко оперативна памет: едно изтегляне и една връзка';

  @override
  String get extFormPassword => 'Има запазена парола';

  @override
  String get extFormPasswordShut =>
      'Има запазена парола, но в момента не може да се прочете';

  @override
  String get extFormPasswordLost =>
      'Запазената парола вече не може да се прочете';

  @override
  String get extFormPasswordReplace => 'Замени';

  @override
  String get extFormPasswordRemove => 'Премахни';

  @override
  String get extFormPasswordGoes => 'Ще се премахне, когато запазите';

  @override
  String get extFormPasswordEmpty =>
      'Оставете полето празно, за да се пази сегашната парола.';

  @override
  String get extFormNoNumber => 'Това не е число';

  @override
  String get extFormNotChosen => 'Не е избрано';

  @override
  String get extFormDefaults => 'Стойности по подразбиране';

  @override
  String get extFormShut =>
      'Запазената парола не може да се прочете в момента, защото защитената памет на това устройство не отговаря. Докато е така, този скрейпър не работи.';

  @override
  String get extFormLost =>
      'Част от запазените настройки вече не може да се прочете на това устройство. Този скрейпър няма да работи, докато не ги въведете отново и не ги запазите.';

  @override
  String get extFormKeyShut =>
      'Неуспешно запазване: защитената памет на това устройство не отговаря. Промените ви са още тук. Опитайте отново или изберете „Запази въпреки това“: тогава ще трябва да въведете отново всички други пароли, които сте запазили за скрейпъри.';

  @override
  String get extFormUnread =>
      'Запазените настройки не могат да се прочетат в момента. Те не са изтрити.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. Запазените настройки не са изтрити.';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString скрейпъра',
      one: '$countString скрейпър',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'включени: $countString';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'премахнати: $countString';
  }

  @override
  String get extNotCheckedNow => 'непроверено';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Търсене сред $countString скрейпъра',
      one: 'Търсене сред $countString скрейпър',
      zero: 'Търсене на скрейпъри',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Няма намерен скрейпър за „$query“';
  }

  @override
  String get extNothingOn =>
      'Няма включен скрейпър. Отворете хранилище по-долу, за да включите.';

  @override
  String get extFirstRunScrapersTitle =>
      'Добавете хранилище, за да имате скрейпъри';

  @override
  String get extFirstRunScrapersBody =>
      'В хранилищата са скрейпърите, които можете да включите. Поставете адрес на хранилище.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Актуализиране на $countString скрейпъра…',
      one: 'Актуализиране на $countString скрейпър…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Офлайн · скрейпъри без промяна';

  @override
  String get extHubAutomaticScrapers => 'Автоматични актуализации';

  @override
  String get extTest => 'Тест';

  @override
  String get extTesting => 'Тестване…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString източника',
      one: '$countString източник',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'до ${height}p';
  }

  @override
  String get extTestNone => 'Няма източници за тестовото заглавие';

  @override
  String get extTestNoneWhy =>
      'Скрейпър за малък или регионален сайт може просто да няма това заглавие';

  @override
  String get extTestFailed => 'Неуспешен тест';

  @override
  String extTestFailedWhy(String reason) {
    return 'Неуспешен тест: $reason';
  }

  @override
  String get extPasswordMissing => 'Паролата липсва';

  @override
  String get extPasswordMissingWhy =>
      'Това устройство не може да прочете запазената парола. Въведете я отново в настройките на скрейпъра.';

  @override
  String extLeftOut(String name) {
    return 'Не работи заедно със скрейпъра $name';
  }

  @override
  String get extLeftOutWhy =>
      'Само един от двата може да е включен. За да използвате този, другият трябва да е изключен';

  @override
  String get extBadgeOffByDefault => 'Изкл по подразбиране';

  @override
  String get extBadgeLimited => 'Ограничен';

  @override
  String get extBadgeNotHere => 'Не работи тук';

  @override
  String get extMarkOffByDefault =>
      'Авторът го оставя изключен, докато не го включите';

  @override
  String get extMarkLimited => 'Според автора намира малко източници';

  @override
  String get extMarkNotHere =>
      'Авторът го е направил за други видове устройства, затова тук не може да се включи';

  @override
  String get extDetailFormats => 'Формати';

  @override
  String get extTurnAllOn => 'Включи всички';

  @override
  String get extTurnAllOff => 'Изключи всички';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Включени са $countString скрейпъра',
      one: 'Включен е $countString скрейпър',
      zero: 'Всички вече бяха включени',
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
      other: 'Изключени са $countString скрейпъра',
      one: 'Изключен е $countString скрейпър',
      zero: 'Всички вече бяха изключени',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Скрейпърите от това хранилище ще се премахнат от устройството заедно с настройките и паролите си. Остават само настройките, които използва и скрейпър от друго хранилище.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString от скрейпърите в това хранилище са включени.',
      one: '$countString от скрейпърите в това хранилище е включен.',
      zero: 'Нито един скрейпър от това хранилище не е включен.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Поставете адреса на манифеста на хранилище за Nuvio.';

  @override
  String get extAddFieldAddress => 'Адрес на хранилището';

  @override
  String get libraryFolderLost =>
      'Ще се запази сред файловете на SkyStream. Приложението вече не може да използва предишната ви папка за изтегляния.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Настройките ви не можаха да се пренесат.',
      'secrets': 'Данните ви за вход не можаха да се пренесат.',
      'history': 'Историята ви на гледане не можа да се пренесе.',
      'library': 'Отметките ви не можаха да се пренесат.',
      'downloads': 'Изтеглянията ви не можаха да се пренесат.',
      'extensionData': 'Запазеното от разширенията ви не можа да се пренесе.',
      'extensions': 'Разширенията ви не можаха да се пренесат.',
      'other': 'Част от библиотеката ви не можа да се пренесе.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Опитайте отново или пропуснете тази част. Тя остава на това устройство.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Пренасянето спря при настройките ви.',
      'secrets': 'Пренасянето спря при данните ви за вход.',
      'history': 'Пренасянето спря при историята ви на гледане.',
      'library': 'Пренасянето спря при отметките ви.',
      'downloads': 'Пренасянето спря при изтеглянията ви.',
      'extensionData': 'Пренасянето спря при запазеното от разширенията ви.',
      'extensions': 'Пренасянето спря при разширенията ви.',
      'other': 'Пренасянето спря при част от библиотеката ви.',
    });
    return '$_temp0 Опитайте отново или пропуснете тази част. Тя остава на това устройство.';
  }

  @override
  String get migrationStoppedAgain =>
      'Опитайте отново или пропуснете всичко останало. То остава на това устройство.';

  @override
  String get migrationNoRoom => 'На това устройство няма повече място.';

  @override
  String get migrationNoRoomHint =>
      'Освободете място и опитайте отново. Или отворете SkyStream сега: нов опит ще има при следващото стартиране.';

  @override
  String get migrationNoRoomOnly => 'Освободете място и опитайте отново.';

  @override
  String get migrationNotRead =>
      'Актуализирането на библиотеката ви не завърши.';

  @override
  String get migrationNotReadHint =>
      'Опитайте отново. Или отворете SkyStream сега: нов опит ще има при следващото стартиране.';

  @override
  String get migrationTryAgain => 'Повторение';

  @override
  String get migrationContinue => 'Пропусни частта';

  @override
  String get migrationContinueRest => 'Пропусни всичко';

  @override
  String get migrationNotNow => 'Не сега';

  @override
  String get importNewsTitle =>
      'Част от данните от старата версия не се пренесе';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Настройки',
      'secrets': 'Данни за вход',
      'history': 'История на гледане',
      'library': 'Отметки',
      'downloads': 'Изтегляния',
      'extensionData': 'Запазено от разширенията',
      'extensions': 'Разширения',
      'other': 'Част от библиотеката ви',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'Данните от старата версия са още на това устройство. Опитайте отново сега или по-късно от $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count разширения трябва да се инсталират отново',
      one: '$count разширение трябва да се инсталира отново',
    );
    return '$_temp0 от „$settings“.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Ако преди сте влезли в услуги за проследяване, влезте отново от $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Разширенията ви нямат страница за „Начало“. Намерете заглавия в „Разгледайте“ или чрез „Търсене“.';

  @override
  String get extAddonsTitle => 'Вашите добавки';

  @override
  String get extAddonsOrder =>
      'Търси се в тях в този ред. Детайлите за заглавието идват от първата, която ги има.';

  @override
  String get extAddonsNone =>
      'Все още няма добавки. Добавете по адрес или изберете от списъка по-долу.';

  @override
  String get extAddonLink => 'Линк на добавката';

  @override
  String get extAddonHelp =>
      'Поставете адреса на добавка или линка ѝ stremio://. Ако сте я настроили в сайта ѝ, копирайте линка от бутона Install там.';

  @override
  String get extAddonCatalogs => 'Каталози';

  @override
  String extAddonAnswered(String when) {
    return 'Последен отговор: $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Без отговор ($when): $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Не е настроено';

  @override
  String get extAddonOffHelps =>
      'Изключено. Още помага на другите добавки с детайли и търсене.';

  @override
  String get extAddonSetUp => 'Настрой';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Настрой $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Настройте добавката на телефон или компютър в сайта $host, после добавете линка, който ще получите.';
  }

  @override
  String get extAddonConfigure => 'Настрой в браузъра';

  @override
  String get extAddonAgain => 'Добави отново';

  @override
  String extAddonAgainNamed(String name) {
    return 'Добави отново $name';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Приоритет $place от $count';
  }

  @override
  String get extAddonMoveUp => 'Премести нагоре';

  @override
  String get extAddonMoveDown => 'Премести надолу';

  @override
  String get extAddonCheck => 'Провери тази добавка';

  @override
  String get extAddonHelps => 'Помага на другите добавки';

  @override
  String get extAddonHelpsLine =>
      'Дава детайли и търсене там, където другите добавки ги нямат. Без това някои заглавия няма да се отварят.';

  @override
  String get extAddonRemoveBody =>
      'Каталозите и източниците на добавката ще изчезнат. Отметките ви от нея остават и се отварят, ако заглавията ги има в друга добавка.';

  @override
  String get extAddonRemoveHelps =>
      'Премахнатата добавка продължава да дава детайли и търсене на другите.';

  @override
  String extAddonReplaced(String name) {
    return 'Актуализирано: $name. Новата настройка замени старата.';
  }

  @override
  String get extAddonServer => 'Сървър';

  @override
  String get extAddonGives => 'Какво дава';

  @override
  String get extAddonAbout => 'Относно добавката';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Търсене сред $count добавки',
      one: 'Търсене сред $count добавка',
      zero: 'Търсене на добавка',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Няма намерена добавка за „$query“';
  }

  @override
  String get extAboutCinemeta =>
      'Списъци с филми и сериали от самото Stremio, с детайли за тях';

  @override
  String get extAboutOpenSubtitles => 'Субтитри на много езици';

  @override
  String get extDiscoverTitle => 'Списък на Stremio';

  @override
  String extDiscoverFailed(String reason) {
    return 'Списъкът на Stremio не се зареди: $reason';
  }

  @override
  String get extDiscoverEmpty => 'Списъкът на Stremio е празен в момента.';

  @override
  String get extDiscoverOffline =>
      'Офлайн сте. Опитайте отново, когато имате връзка.';

  @override
  String get extDiscoverUnread =>
      'Списъкът на Stremio не можа да се прочете. Опитайте отново по-късно.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Добавка $done/$total: проверка…',
      one: 'Проверка на $total добавка…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Офлайн · нужна е връзка';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Неуспешна проверка на $count добавки',
      one: 'Неуспешна проверка на $count добавка',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Автоматични актуализации';

  @override
  String get extUpdateWebView => 'Актуализирай WebView';

  @override
  String get libraryAllDownloads => 'Всички изтегляния';

  @override
  String extHomeShows(String name) {
    return '„Начало“ вече показва $name';
  }

  @override
  String get extAddonOnExplore => 'Каталозите ѝ са в „Разгледайте“';

  @override
  String get extensionPageAsks => 'Уеб страница';

  @override
  String get extListInstalled => 'Всички инсталирани';

  @override
  String get extReposInUse => 'Използвани';

  @override
  String get extReposMore => 'Други хранилища';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Търсене сред $countString хранилища',
      one: 'Търсене сред $countString хранилище',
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

    return 'Инсталирани: $countString от $totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Включени: $countString от $totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return 'Услугата $service не приема ключа ви. Въведете го отново от $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return 'Услугата $service не приема името или паролата ви. Въведете ги отново от $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Абонаменти за списъци';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Качеството вече е $quality. Връзката е твърде бавна за $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Източникът вече е $source. $before се зареждаше твърде бавно.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Този източник се зарежда твърде бавно. Други: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Пусни на устройството $name';
  }

  @override
  String playOnSent(String name) {
    return 'Изпратено на устройството $name';
  }

  @override
  String playOnNotReached(String name) {
    return 'Устройството $name не отговаря. Отворете SkyStream на него; двете устройства трябва да са в една и съща Wi-Fi мрежа.';
  }

  @override
  String playOnRefused(String name) {
    return 'Заглавието не можа да се отвори на устройството $name.';
  }

  @override
  String get phoneRemote => 'Телефон като дистанционно';

  @override
  String get phoneRemoteLineHere => 'Управление на SkyStream тук от телефон';

  @override
  String get phoneRemoteLinePhone =>
      'Управление на SkyStream на телевизора или компютъра';

  @override
  String get remoteAllow => 'Позволи на телефони да управляват SkyStream';

  @override
  String get remoteAllowLine => 'През домашната мрежа, без интернет';

  @override
  String get remoteStepNetwork => 'Свържете телефона към същата домашна мрежа.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'На телефона отворете SkyStream, после $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Изберете там устройството $name и въведете този код:';
  }

  @override
  String get remoteScan => 'Или сканирайте този QR код с камерата на телефона.';

  @override
  String get remoteQrCode => 'QR код за свързване на телефон';

  @override
  String remoteAddressHere(String address) {
    return 'Телефонът не намира това устройство? Въведете на телефона този адрес: $address';
  }

  @override
  String get remoteCodeSpent => 'Твърде много пъти е въведен грешен код.';

  @override
  String get remotePhones => 'Телефони';

  @override
  String get remotePhoneUnnamed => 'Телефон';

  @override
  String get remoteForgetPhone =>
      'Телефонът няма да може да управлява SkyStream тук, докато не го свържете отново.';

  @override
  String get remoteForgetDevice =>
      'Този телефон няма да може да управлява устройството, докато не ги свържете отново.';

  @override
  String get remoteNotSeen =>
      'Телефоните не могат сами да намерят това устройство. Въведете адреса му на телефона.';

  @override
  String get remoteNotAllowed =>
      'SkyStream няма разрешение да търси устройства в мрежата ви. Дайте го в настройките на това устройство, в „Локална мрежа“.';

  @override
  String get remoteNotOpened => 'Управлението от телефон не можа да се включи.';

  @override
  String get remoteNoNetwork => 'Това устройство не е в домашна мрежа.';

  @override
  String get remoteWindows =>
      'Телефоните не могат да се свържат? Изберете за тази мрежа „Частна мрежа“ в Windows. Ако това не е достатъчно, администратор трябва да разреши SkyStream в защитната стена.';

  @override
  String get remoteYourDevices => 'Вашите устройства';

  @override
  String get remoteNearby => 'В тази мрежа';

  @override
  String get remoteLooking => 'Търсене на телевизори и компютри…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'На телевизора или компютъра отворете SkyStream, после $settings › $page и включете управлението. Двете устройства трябва да са в една и съща Wi-Fi мрежа. Не стават мрежи, в които устройствата са отделени едно от друго, например в хотели.';
  }

  @override
  String get remoteTypeAddress => 'Въведи адрес';

  @override
  String get remoteTypeAddressLine =>
      'Показан е на телевизора или компютъра, под кода';

  @override
  String get remoteAddress => 'Адрес';

  @override
  String get remoteAddressWrong => 'Това не е адрес в домашна мрежа';

  @override
  String get remoteNobodyThere => 'SkyStream не отговаря на този адрес';

  @override
  String remoteCodeHelp(String name) {
    return 'Въведете шестте цифри от екрана на устройството $name.';
  }

  @override
  String get remoteConnect => 'Свържи';

  @override
  String remoteInvite(String name) {
    return 'Свързване на този телефон с устройството $name?';
  }

  @override
  String get remoteInviteBody =>
      'Телефонът ще може да управлява SkyStream там.';

  @override
  String remoteInviteKnown(String name) {
    return 'Устройството $name вече е свързано. Свържете го отново само ако току-що сте сканирали кода от екрана му.';
  }

  @override
  String get remoteWrongCode =>
      'Грешен код. Погледнете екрана и въведете кода отново.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return 'Устройството $name не показва код в момента. Отворете там $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return 'Устройството $name е заето с друг телефон. Опитайте отново след малко.';
  }

  @override
  String remoteForgotten(String name) {
    return 'Устройството $name вече не разпознава този телефон. Свържете ги отново.';
  }

  @override
  String remoteVersions(String name) {
    return 'Актуализирайте SkyStream на този телефон и на устройството $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Свързване с устройството $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Възпроизвежда се на устройството $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Търсене на „$title“…';
  }

  @override
  String remoteTitleMissing(String title) {
    return '„$title“ го няма в разширенията ви.';
  }

  @override
  String get remoteButtons => 'Бутони';

  @override
  String get remoteKeyboard => 'Клавиатура';

  @override
  String remoteTypeOn(String name) {
    return 'Текст за устройството $name';
  }

  @override
  String get remoteTypeHidden => 'Вече въведеното там не се показва тук.';

  @override
  String get remoteUp => 'Нагоре';

  @override
  String get remoteDown => 'Надолу';

  @override
  String get profiles => 'Профили';

  @override
  String get profilesLine => 'Всеки със своя история и отметки';

  @override
  String get profilesNote =>
      'Всеки профил има своя история, отметки и данни за вход в услугите за проследяване.';

  @override
  String get profilesSwitch =>
      'За да смените профила, натиснете картинката горе в „Начало“.';

  @override
  String get profileSwitch => 'Смени профила';

  @override
  String get profileWho => 'Кой гледа?';

  @override
  String get profileAdd => 'Добави профил';

  @override
  String get profilesEdit => 'Редактирай профилите';

  @override
  String get profileEdit => 'Редактирай профила';

  @override
  String get profileFirst => 'Профил 1';

  @override
  String profileLocked(String name) {
    return '$name, изисква PIN код';
  }

  @override
  String get profileName => 'Име';

  @override
  String get profileNameNeeded => 'Въведете име';

  @override
  String profileNameLong(int count) {
    return 'Най-много $count знака';
  }

  @override
  String profilesFull(int count) {
    return 'На това устройство има място за $count профила';
  }

  @override
  String get profilePin => 'PIN код';

  @override
  String get profilePinAsked => 'Изисква се при отваряне на този профил';

  @override
  String get profilePinChange => 'Смени PIN кода';

  @override
  String profilePinOf(String name) {
    return 'PIN код за профила $name';
  }

  @override
  String get profilePinChoose => 'Изберете PIN код';

  @override
  String get profilePinAgain => 'Въведете го още веднъж';

  @override
  String get profilePinDiffers =>
      'Двата PIN кода не съвпадат. Изберете отново.';

  @override
  String get profilePinNote => 'Четири цифри';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Грешен PIN код. Остават $count опита',
      one: 'Грешен PIN код. Остава $count опит',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Твърде много грешни PIN кодове. Опитайте отново след $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$count от $all цифри';
  }

  @override
  String get profilePinDelete => 'Изтрий последната цифра';

  @override
  String get profilePinForgot => 'Забравен PIN код?';

  @override
  String profileForgetTitle(String name) {
    return 'Премахване на профила $name от това устройство?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Изчистване на профила $name на това устройство?';
  }

  @override
  String get profileForgetBody =>
      'Забравен PIN код не може да се покаже или заобиколи. От това устройство ще се изтрият историята, отметките и маркировките „гледано“ на този профил, както и данните му за вход в услугите за проследяване.';

  @override
  String get profileForget => 'Премахни';

  @override
  String get profileEmpty => 'Изчисти';

  @override
  String get profileDelete => 'Изтрий профила';

  @override
  String profileDeleteTitle(String name) {
    return 'Изтриване на профила $name?';
  }

  @override
  String get profilesResetOthers =>
      'Другите профили на това устройство ще се изтрият заедно с всичко в тях.';

  @override
  String get profileDeleteBody =>
      'Ще се изтрият историята, отметките и маркировките „гледано“ на този профил, както и данните му за вход в услугите за проследяване, а ако се синхронизират – и от другите ви устройства.';

  @override
  String get profileKeptApart => 'Пази се отделно';

  @override
  String get profileOwnHistory => 'История, отметки, маркировки „гледано“';

  @override
  String get profileOwnHistoryNote => 'Всеки профил има свои';

  @override
  String get profileOwnTrackers => 'Вход в услуги за проследяване';

  @override
  String get profileShared =>
      'Разширенията, изтеглянията и настройките на приложението са общи за всички на това устройство.';

  @override
  String get profilePinIsALock =>
      'PIN кодът не позволява на други да отворят профила. Той не шифрова нищо.';

  @override
  String get profileFaceSmile => 'Усмивка';

  @override
  String get profileFaceLaugh => 'Смях';

  @override
  String get profileFaceShades => 'Слънчеви очила';

  @override
  String get profileFaceSurprise => 'Изненада';

  @override
  String get profileFaceSquint => 'Стиснати очи';

  @override
  String get profileFaceWink => 'Намигване';

  @override
  String get profileFaceSleep => 'Сън';

  @override
  String get profileFaceTongue => 'Изплезен език';

  @override
  String get backupAndSync => 'Резервно копие и синхронизиране';

  @override
  String get backupAndSyncLine =>
      'Запазване на данните ви във файл или връщането им';

  @override
  String get backupAndSyncLineBoth =>
      'Данните ви на всички устройства или във файл';

  @override
  String get backup => 'Резервно копие';

  @override
  String get backupSave => 'Запази копие';

  @override
  String get backupSaveLine =>
      'История, отметки, разширения и настройки в един файл';

  @override
  String get backupRestoreFrom => 'Възстановяване от файл';

  @override
  String get backupRestoreFromLine => 'Първо виждате какво има в него';

  @override
  String get backupUndo => 'Отмени последното възстановяване';

  @override
  String get backupUndoLine => 'Възможно е, докато SkyStream не се затвори';

  @override
  String get backupProtect => 'Защити с парола';

  @override
  String get backupOpenNote =>
      'Всеки, който има файла, може да го прочете. Затова данните ви за вход, API ключовете, адресите на добавките и запазеното от разширенията не влизат в него.';

  @override
  String get backupSealedNote =>
      'Всичко влиза във файла, включително данните ви за вход. Без паролата никой не може да го отвори. Няма начин тя да се нулира.';

  @override
  String get backupPasswordAgain => 'Паролата още веднъж';

  @override
  String backupPasswordShort(int count) {
    return 'Поне $count знака';
  }

  @override
  String get backupPasswordDiffers => 'Двете пароли не съвпадат';

  @override
  String get backupNobody => 'Маркирайте поне един профил';

  @override
  String get backupSaveShort =>
      'Някои данни за вход или ключове не можаха да се прочетат и липсват във файла.';

  @override
  String get backupSaved => 'Резервното копие е запазено';

  @override
  String get backupSaveFailed => 'Резервното копие не можа да се запази';

  @override
  String backupNoneFound(String folder) {
    return 'SkyStream не вижда резервно копие в $folder';
  }

  @override
  String get backupOtherFile => 'Избери друг файл';

  @override
  String get backupNoWindow =>
      'Това устройство няма прозорец за избор на файл.';

  @override
  String get backupNotOne => 'Този файл не е резервно копие на SkyStream.';

  @override
  String get backupNewer =>
      'Това резервно копие е от по-нова версия на SkyStream. Първо актуализирайте приложението.';

  @override
  String get backupDamaged => 'Това резервно копие е повредено или непълно.';

  @override
  String get backupTooLarge => 'Файлът е твърде голям за резервно копие.';

  @override
  String get backupOpenHelp =>
      'Това резервно копие е защитено. Въведете паролата, с която е запазено.';

  @override
  String get backupOpen => 'Отваряне на резервно копие';

  @override
  String get backupWrongPassword => 'Това не е паролата на копието';

  @override
  String get backupRestore => 'Възстановяване';

  @override
  String backupFrom(String system, String date) {
    return 'Резервно копие на SkyStream от $system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'Резервно копие на SkyStream, $date';
  }

  @override
  String get backupTrust =>
      'Възстановявайте само копие, което вие сте направили или на което имате доверие.';

  @override
  String get backupHistory => 'История и маркировки „гледано“';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count заглавия',
      one: '$count заглавие',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count епизода',
      one: '$count епизод',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count хранилища',
      one: '$count хранилище',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Плейър, субтитри, мрежа и още';

  @override
  String get backupAccountsHold => 'Данни за вход, пароли и API ключове';

  @override
  String get backupAccountsNone => 'Само в резервно копие с парола';

  @override
  String get backupNone => 'Няма в това копие';

  @override
  String get backupHere => 'Текущите данни на това устройство';

  @override
  String get backupKeep => 'Остави и добави';

  @override
  String get backupKeepNote =>
      'Всичко тук остава. Ако нещо го има и на двете места, важи по-новото.';

  @override
  String get backupReplace => 'Замени';

  @override
  String get backupNotWhole =>
      'Част от този файл липсва или не може да се прочете. Затова данните от него могат само да се добавят към това, което е тук, без да се заменя нищо.';

  @override
  String get backupReplaceNote =>
      'Каквото маркирате, става същото като в резервното копие. Каквото го няма в копието, се изтрива от това устройство.';

  @override
  String get backupReplaceTitle => 'Замяна на това, което е тук?';

  @override
  String get backupCanUndo =>
      'Можете да отмените това, докато SkyStream не се затвори.';

  @override
  String get backupRestored => 'Резервното копие е възстановено';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count добавени елемента',
      one: '$count добавен елемент',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count променени',
      one: '$count променен',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count изтрити',
      one: '$count изтрит',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Всичко вече беше тук.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count елемента не можаха да се прочетат.',
      one: '$count елемент не можа да се прочете.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Добавете сами отново тези хранилища и добавки, адресите им не са във файла: $names';
  }

  @override
  String get backupStartsAnew =>
      'Сега SkyStream ще се рестартира, за да влязат в сила възстановените данни за вход.';

  @override
  String get backupRestoreFailed =>
      'Не всичко се върна. Опитайте отново или отменете възстановяването от „Резервно копие и синхронизиране“.';

  @override
  String get backupUndoTitle => 'Отмяна на последното възстановяване?';

  @override
  String get backupUndoBody =>
      'Всичко, което резервното копие добави или промени, става каквото беше преди възстановяването. Каквото сте променили след него, остава. Инсталираните разширения също остават.';

  @override
  String get backupUndoKeepsAccounts =>
      'Данните ви за вход остават каквито са сега, защото преди възстановяването не всички можаха да се прочетат.';

  @override
  String get backupUndone => 'Възстановяването е отменено';

  @override
  String get collections => 'Подборки';

  @override
  String get collectionsAllBookmarks => 'Всички отметки';

  @override
  String get collectionNew => 'Нова подборка';

  @override
  String get collectionAdd => 'Добави в подборка';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count заглавия',
      one: '$count заглавие',
      zero: 'Още няма заглавия',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Име';

  @override
  String collectionNameFault(int count) {
    return 'Въведете име до $count знака.';
  }

  @override
  String get collectionRename => 'Преименувай';

  @override
  String get collectionChangeOrder => 'Промени реда';

  @override
  String get collectionOrderByRemote =>
      'Натиснете OK, за да вземете заглавие, преместете го със стрелките и пак натиснете OK.';

  @override
  String get fieldPressOk => 'Натиснете OK за въвеждане';

  @override
  String get collectionOrderByHand => 'Плъзнете заглавията в желания ред.';

  @override
  String collectionPlace(int number, int count) {
    return '$number от $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Изтриване на подборката „$name“?';
  }

  @override
  String get collectionDeleteKeeps =>
      'Заглавията в нея остават в отметките ви.';

  @override
  String get collectionTakeOut => 'Премахни от тази подборка';

  @override
  String collectionAdded(String name) {
    return 'Добавено в подборката „$name“';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Премахнато от подборката „$name“';
  }

  @override
  String get collectionEmpty =>
      'За да добавите заглавие, изберете „Добави в подборка“ в менюто му.';

  @override
  String get sync => 'Синхронизиране';

  @override
  String get syncLine =>
      'История, отметки, маркировки „гледано“, разширения и настройки. Всичко се шифрова, преди да напусне това устройство.';

  @override
  String get syncLater =>
      'Сървърът не е достъпен в момента. Приложението само ще опита отново.';

  @override
  String get syncWaiting =>
      'Свързано. Отворете SkyStream и на другото си устройство, за да дойдат данните му тук.';

  @override
  String get syncGone =>
      'Синхронизирането е прекратено: от друго устройство или защото това не е използвано дълго време. Всичко, което е тук, остава. За да продължите, включете синхронизирането отново или въведете код.';

  @override
  String get syncTooOld =>
      'Друго устройство е с по-нова версия на SkyStream. Актуализирайте приложението и тук, за да продължи синхронизирането.';

  @override
  String get syncStuck =>
      'Синхронизирането не може да продължи: ключодържателят на това устройство е заключен или паметта на устройството е пълна. Приложението само ще опита отново.';

  @override
  String get syncHeld =>
      'Синхронизирането е на пауза, защото предния път SkyStream не стартира правилно. Затворете приложението, отворете го отново и опитайте пак.';

  @override
  String get syncNotKept =>
      'Това устройство не можа да запази ключа за синхронизиране. Ключодържателят му може да е заключен: отключете го или рестартирайте устройството, после опитайте отново.';

  @override
  String get syncKeyUnprotected =>
      'Защитената памет на това устройство не приема ключа за синхронизиране на SkyStream, затова той се пази във файла с настройки на приложението. Който прочете този файл, както могат други програми на Mac, може да вижда и променя това, което устройствата ви споделят.';

  @override
  String get syncYourDevices => 'Вашите устройства';

  @override
  String syncSynced(String when) {
    return 'Синхронизирано $when';
  }

  @override
  String get syncThisDevice => 'Това устройство';

  @override
  String get syncPhone => 'Телефон';

  @override
  String get syncTablet => 'Таблет';

  @override
  String get syncTv => 'Телевизор';

  @override
  String get syncComputer => 'Компютър';

  @override
  String get syncAdd => 'Добави устройство';

  @override
  String get syncAddLine => 'Покажи код за сканиране или въвеждане';

  @override
  String get syncPicture => 'QR код, а до него същият код с букви и цифри';

  @override
  String get syncScan => 'Сканирайте този QR код с другото устройство';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Или отворете там $settings › $page › $enter и въведете този код:';
  }

  @override
  String get syncOnce => 'Работи само веднъж, през следващите 10 минути';

  @override
  String get syncRanOut => 'Срокът на този код изтече.';

  @override
  String syncCame(String name) {
    return 'Устройството $name е свързано';
  }

  @override
  String get syncEnter => 'Въведи код';

  @override
  String get syncEnterLine => 'От устройство, на което са данните ви';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'На устройството, на което са данните ви, отворете $settings › $page › $add. После въведете тук кода от екрана му.';
  }

  @override
  String get syncConnecting => 'Свързване… Може да отнеме няколко секунди.';

  @override
  String get syncCodeShort => 'Кодът има 12 знака: букви и цифри';

  @override
  String get syncCodeWrong =>
      'Този код не работи или вече не е валиден. Всеки код работи само веднъж и важи 10 минути: вземете нов от другото устройство.';

  @override
  String get syncTooMany =>
      'Твърде много опити от вашата мрежа. Изчакайте един час и опитайте отново.';

  @override
  String get syncTooManyToday =>
      'Твърде много опити от вашата мрежа за днес. Опитайте отново утре.';

  @override
  String get syncFull =>
      'В момента на сървъра няма място за нови устройства. Опитайте друг ден.';

  @override
  String get syncUnreachable =>
      'Няма връзка със сървъра. Проверете връзката си или опитайте по-късно. Нищо не е променено.';

  @override
  String get syncAskTitle =>
      'Споделяне на данни с устройствата, свързани с този код?';

  @override
  String get syncAskShared =>
      'Отсега нататък това устройство и устройствата, свързани с кода, ще споделят помежду си история, отметки, маркировки „гледано“, профили, разширения и настройки.';

  @override
  String get syncAskHistories =>
      'Историята на това устройство и историята на другите се обединяват и не могат да се разделят отново.';

  @override
  String syncAskProfile(String name) {
    return 'Профилът $name и първият профил на другите устройства стават един профил. Историите им се обединяват и не могат да се разделят отново.';
  }

  @override
  String get syncAskStays =>
      'Данните за вход, ключовете, паролите и изтеглянията остават само на това устройство.';

  @override
  String get syncAskOwn =>
      'Продължете само ако този код е показан на ваше собствено устройство, което е пред вас. Ако някой ви го е изпратил, този човек ще вижда какво гледате и ще може да променя тези данни, а разширенията му ще се появят на това устройство.';

  @override
  String get syncConnect => 'Свържи';

  @override
  String get syncJoined =>
      'Свързано. Данните от другите ви устройства се изтеглят на заден план.';

  @override
  String get syncAlready => 'Това устройство вече се синхронизира';

  @override
  String syncAlreadyLine(String sync) {
    return 'За да го свържете с други устройства, първо изключете „$sync“ тук.';
  }

  @override
  String get syncOffTitle => 'Изключване на синхронизирането?';

  @override
  String get syncOffLine =>
      'Всичко на това устройство остава тук, а другите продължават да се синхронизират без него. Или можете да спрете синхронизирането на всички устройства: тогава се изтрива това, което пази сървърът.';

  @override
  String get syncOffHere => 'Само тук';

  @override
  String get syncOffAll => 'На всички устройства';

  @override
  String get syncAddons => 'За ръчно добавяне';

  @override
  String syncAddonsBody(String page, String names) {
    return 'Адресите им може да съдържат личен ключ, затова не се синхронизират. Добавете ги в „$page“: $names';
  }

  @override
  String get backupOthersToo =>
      'Същото се променя и на другите ви устройства, които се синхронизират с това.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'За да прехвърлите данните си на друго устройство, по-лесно е да включите „$sync“: не е нужен файл.';
  }

  @override
  String get settingsResetEndsSync =>
      'Синхронизирането спира на това устройство. Другите ви устройства запазват всичко, което имат.';

  @override
  String get backupUndoConfirm => 'Отмени възстановяването';

  @override
  String get discordStatus => 'Статус в Discord';

  @override
  String get discordStatusLine =>
      'Показва на приятелите ви в Discord какво гледате';

  @override
  String get forYou => 'За вас';

  @override
  String get forYouLine =>
      'Секция в „Начало“, подбрана според това, което гледате и отбелязвате';

  @override
  String get notInterested => 'Не ме интересува';

  @override
  String accountPageHelpOpen(String service) {
    return 'Отворете страницата на $service и разрешете достъп на SkyStream.';
  }

  @override
  String get accountPageHelpTv =>
      'Сканирайте QR кода с телефона си или отворете адреса на което и да е устройство. После разрешете достъп на SkyStream.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Не се отвори браузър. Отворете $address на което и да е устройство.';
  }

  @override
  String get accountTmdbKeeps =>
      'Списъкът за гледане и оценките ви остават в TMDB.';

  @override
  String get tmdbWatchlist => 'Списък за гледане в TMDB';

  @override
  String get tmdbWatchlistAdd => 'Добави в списъка за гледане в TMDB';

  @override
  String get tmdbWatchlistRemove => 'Премахни от списъка за гледане в TMDB';

  @override
  String get tmdbWatchlistEmpty =>
      'За да добавите заглавие, изберете „Добави в списъка за гледане в TMDB“ в менюто му.';

  @override
  String get tmdbRate => 'Оцени в TMDB';

  @override
  String get tmdbRatingRemove => 'Премахни оценката';

  @override
  String get tmdbRatingRemoved => 'Оценката е премахната';

  @override
  String tmdbStars(int count) {
    return '$count от 10 звезди';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Вече всичко е тук';

  @override
  String get importNewsNotThisTime => 'И този път не се получи';

  @override
  String get importNewsStartsAnew =>
      'Сега SkyStream ще се рестартира, за да покаже пренесеното.';

  @override
  String get titleOfflineSaved => 'Офлайн · показани са изтеглените';

  @override
  String get server => 'Сървър';

  @override
  String get serverLineOurs =>
      'Синхронизирането и съвместното гледане минават през сървъра на SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'Синхронизирането и съвместното гледане минават през $server';
  }

  @override
  String get serverLineNone =>
      'За синхронизиране и съвместно гледане: собствен сървър';

  @override
  String get serverHelp =>
      'SkyStream шифрова всички данни, преди да напуснат това устройство. Ако не искате да ползвате сървъра на SkyStream, можете безплатно да пуснете свой собствен.';

  @override
  String get serverGuide => 'Как да пуснете свой';

  @override
  String get serverUse => 'Използване на този сървър';

  @override
  String get serverUseOurs => 'Използване на сървъра на SkyStream';

  @override
  String get serverWantsHttps =>
      'Извън домашната мрежа адресът трябва да започва с https://.';

  @override
  String get serverNotReached =>
      'Сървърът не отговаря. Проверете адреса и връзката си.';

  @override
  String get serverOther =>
      'На този адрес има нещо, но не е сървър за SkyStream.';

  @override
  String get serverUnready =>
      'Този сървър не е настроен докрай или е твърде стар. Стартирайте отново настройването му на компютъра си.';

  @override
  String get serverMoveTitle =>
      'Напускане на сегашното синхронизиране на това устройство?';

  @override
  String get serverMoveBody =>
      'Това устройство започва ново синхронизиране през другия сървър. Всичко на това устройство остава. Другите ви устройства продължават заедно без него. След това ги добавете към новото синхронизиране.';

  @override
  String syncAskServer(String server) {
    return 'Синхронизирането на другите устройства минава през сървъра $server, а не през този на SkyStream. Тогава и това устройство ще използва същия сървър, също и за съвместно гледане.';
  }

  @override
  String get syncAskServerOurs =>
      'Синхронизирането на другите устройства минава през сървъра на SkyStream. Тогава това устройство отново ще го използва, също и за съвместно гледане.';

  @override
  String syncOtherServer(String server) {
    return 'Ако другото ви устройство използва друг сървър, първо изберете тук същия от „$server“.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Ако въвеждате кода на ръка, първо въведете там в „$row“ този сървър: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Свързване със сървъра $server?';
  }

  @override
  String get partyAskBody =>
      'Това съвместно гледане не е на сървъра на SkyStream, а на сървър, който някой поддържа сам. Който го поддържа, вижда интернет адреса ви и кога участвате, но не и заглавия, имена или съобщения. Продължете само ако знаете кой ви е поканил.';

  @override
  String partyOn(String server) {
    return 'Това съвместно гледане е на сървъра $server.';
  }

  @override
  String get partyInviteLine =>
      'Изпратете на другите поканата или ги оставете да сканират картинката. Само кодът не е достатъчен.';

  @override
  String get partyInviteCopy => 'Копирай поканата';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Хайде да гледаме „$title“ заедно в SkyStream. Отвори този линк или отвори „Настройки“ в SkyStream, избери „Присъедини се с код“ и го постави там: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Ако гледането е на собствен сървър, поставете тук цялата покана.';

  @override
  String get partyTryOurs => 'Потърси на сървъра на SkyStream';

  @override
  String get titleDownloadOnMobileData => 'Използвате мобилни данни.';
}
