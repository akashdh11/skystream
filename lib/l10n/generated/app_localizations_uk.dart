// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Ukrainian (`uk`).
class AppLocalizationsUk extends AppLocalizations {
  AppLocalizationsUk([String locale = 'uk']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Українська';

  @override
  String get home => 'Головна';

  @override
  String get search => 'Пошук';

  @override
  String get explore => 'Дослідити';

  @override
  String get exploreAnime => 'Огляд аніме';

  @override
  String get library => 'Бібліотека';

  @override
  String get settings => 'Налаштування';

  @override
  String get extensions => 'Розширення';

  @override
  String get retry => 'Повторити';

  @override
  String get factoryReset => 'Повне скидання';

  @override
  String get startupError => 'Помилка запуску';

  @override
  String get general => 'Загальні';

  @override
  String get recordWatchHistory => 'Записувати історію переглядів';

  @override
  String get fullScreenMode => 'На весь екран';

  @override
  String get defaultHomeScreen => 'Головний екран за замовчуванням';

  @override
  String get player => 'Плеєр';

  @override
  String get defaultPlayer => 'Плеєр за замовчуванням';

  @override
  String get leftGesture => 'Лівий жест';

  @override
  String get rightGesture => 'Правий жест';

  @override
  String get doubleTapToSeek => 'Подвійне натискання для перемотування';

  @override
  String get swipeToSeek => 'Свайп для перемотування';

  @override
  String get seekDuration => 'Тривалість перемотування';

  @override
  String get defaultResizeMode => 'Режим масштабування за замовчуванням';

  @override
  String get hardwareDecoding => 'Апаратне декодування';

  @override
  String get network => 'Мережа';

  @override
  String get dnsOverHttps => 'DNS через HTTPS';

  @override
  String get dohProvider => 'Провайдер DoH';

  @override
  String get githubProxy => 'Проксі GitHub';

  @override
  String get githubProxySubtitle =>
      'Спрямовувати завантаження розширень через jsDelivr, щоб обійти блокування провайдера.';

  @override
  String get manageExtensions => 'Керування розширеннями';

  @override
  String get resetDataKeepExtensions => 'Скинути дані (зберегти розширення)';

  @override
  String get developer => 'Розробник';

  @override
  String get developerOptions => 'Параметри розробника';

  @override
  String get about => 'Про додаток';

  @override
  String get version => 'Версія';

  @override
  String get openSourceLicences => 'Ліцензії відкритого коду';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream — вільне програмне забезпечення за ліцензією GNU GPL v3';

  @override
  String get appLegalese =>
      'Авторське право © 2025–2026, учасники проєкту SkyStream.\nSkyStream — вільне програмне забезпечення: ви можете поширювати та змінювати його на умовах GNU General Public License версії 3. БЕЗ ЖОДНИХ ГАРАНТІЙ. Вихідний код: github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Увімкнено';

  @override
  String get disabled => 'Вимкнено';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Приєднуйтесь до нашого сервера';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Приєднуйтесь до нашого каналу';

  @override
  String developedBy(String name) {
    return 'Розроблено $name';
  }

  @override
  String get system => 'Система';

  @override
  String get dark => 'Темна';

  @override
  String get light => 'Світла';

  @override
  String get later => 'Пізніше';

  @override
  String get updateNow => 'Оновити зараз';

  @override
  String get save => 'Зберегти';

  @override
  String get cancel => 'Скасувати';

  @override
  String get close => 'Закрити';

  @override
  String get delete => 'Видалити';

  @override
  String get viewDetails => 'Детальніше';

  @override
  String get clearAll => 'Очистити все';

  @override
  String get all => 'Все';

  @override
  String get none => 'Нічого';

  @override
  String get confirmDownload => 'Підтвердження завантаження';

  @override
  String get downloadNow => 'Завантажити зараз';

  @override
  String get downloadUnavailable => 'Недоступно';

  @override
  String get selectAnotherSource => 'Обрати інше';

  @override
  String get watchHistoryCleared => 'Історію переглядів очищено';

  @override
  String get downloadingUpdate => 'Завантаження оновлення…';

  @override
  String updateAvailableTag(String tag) {
    return 'Доступне оновлення: $tag';
  }

  @override
  String get selectProviderToStart => 'Оберіть провайдера, щоб почати перегляд';

  @override
  String get continueWatching => 'Продовжити перегляд';

  @override
  String get noInternetConnection => 'Немає підключення до Інтернету';

  @override
  String get goToDownloads => 'Перейти до завантажень';

  @override
  String get selectProvider => 'Оберіть провайдера';

  @override
  String get searchHint => 'Пошук фільмів, серіалів…';

  @override
  String get recentSearches => 'Останні запити';

  @override
  String removeFromSearchHistory(String query) {
    return 'Видалити «$query» з історії пошуку';
  }

  @override
  String get noResultsFound => 'Нічого не знайдено.';

  @override
  String get popularMovies => 'Популярні фільми';

  @override
  String get popularTVShows => 'Популярні серіали';

  @override
  String get newMovies => 'Нові фільми';

  @override
  String get newTVShows => 'Нові серіали';

  @override
  String get featuredMovies => 'Рекомендовані фільми';

  @override
  String get featuredTVShows => 'Рекомендовані серіали';

  @override
  String get downloads => 'Завантаження';

  @override
  String get bookmarks => 'Закладки';

  @override
  String get noDownloadsYet => 'Завантажень поки немає';

  @override
  String get deleteAll => 'Видалити все';

  @override
  String get completed => 'Завершено';

  @override
  String get statusFinished => 'Завершено';

  @override
  String get statusFailed => 'Помилка';

  @override
  String get statusCanceled => 'Скасовано';

  @override
  String get statusPaused => 'Призупинено';

  @override
  String get language => 'Мова';

  @override
  String get english => 'Англійська';

  @override
  String get hindi => 'Гінді';

  @override
  String get kannada => 'Каннада';

  @override
  String get unknown => 'Невідомо';

  @override
  String get on => 'Увімк.';

  @override
  String get off => 'Вимк.';

  @override
  String get resetDataSubtitle =>
      'Очистити налаштування, закладки та історію, зберегти розширення';

  @override
  String get factoryResetSubtitle =>
      'Видалити всі дані, налаштування та розширення';

  @override
  String get developerOptionsSubtitle =>
      'Інструменти відладки та локальне відтворення';

  @override
  String get loading => 'Завантаження…';

  @override
  String get sec => 'сек';

  @override
  String get min => 'хв';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Назад на $count секунди',
      many: 'Назад на $count секунд',
      few: 'Назад на $count секунди',
      one: 'Назад на $count секунду',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Вперед на $count секунди',
      many: 'Вперед на $count секунд',
      few: 'Вперед на $count секунди',
      one: 'Вперед на $count секунду',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Вбудований плеєр';

  @override
  String get customNotSet => 'Користувацький (не задано)';

  @override
  String get left => 'ліворуч';

  @override
  String get right => 'праворуч';

  @override
  String size(int size) {
    return 'Розмір: $size';
  }

  @override
  String get background => 'Фон';

  @override
  String get customDohUrlLabel => 'Свій DoH URL';

  @override
  String get enterCustomDohUrl => 'Введіть свій DoH URL';

  @override
  String get resetDataDialogTitle => 'Скинути дані?';

  @override
  String get resetDataDialogContent =>
      'Буде очищено налаштування, закладки та історію. Встановлені розширення НЕ буде видалено.';

  @override
  String get factoryResetDialogTitle => 'Повне скидання?';

  @override
  String get factoryResetDialogContent =>
      'Буде видалено ВСЕ: закладки, історію, налаштування та ВСІ розширення. Цю дію не можна скасувати.';

  @override
  String get synopsis => 'Синопсис';

  @override
  String get noDescription => 'Опис відсутній.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Це відео вже завантажено. Що ви хочете зробити?';

  @override
  String get playNow => 'Дивитися зараз';

  @override
  String get upNext => 'Далі';

  @override
  String get no => 'Ні';

  @override
  String get downloadPaused => 'Завантаження призупинено';

  @override
  String get downloading => 'Завантаження';

  @override
  String get speed => 'Швидкість';

  @override
  String get remaining => 'Залишилося';

  @override
  String get resume => 'Продовжити';

  @override
  String get pause => 'Пауза';

  @override
  String get subtitles => 'Субтитри';

  @override
  String get options => 'Опції';

  @override
  String get noSubtitlesFound => 'Субтитри не знайдено';

  @override
  String get playbackSpeed => 'Швидкість відтворення';

  @override
  String get resetDelay => 'Скинути затримку';

  @override
  String get resetToDefault => 'Скинути за замовчуванням';

  @override
  String get fontSize => 'Розмір шрифту';

  @override
  String get textColor => 'Колір тексту';

  @override
  String get backgroundColor => 'Колір фону';

  @override
  String get searchSubtitleNameHint => 'Назва субтитрів…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Видалити $repoName?';
  }

  @override
  String get addRepository => 'Додати репозиторій';

  @override
  String get installed => 'Встановлено';

  @override
  String get repositories => 'Репозиторії';

  @override
  String get install => 'Встановити';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Встановити $pluginName із цього репозиторію?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'Ваша копія — з адреси $source. Замість неї буде встановлено версію $version з репозиторію $repoName, і надалі оновлення надходитимуть лише з нього.';
  }

  @override
  String get error => 'Помилка';

  @override
  String get ok => 'ОК';

  @override
  String get movies => 'Фільми';

  @override
  String get series => 'Серіали';

  @override
  String get anime => 'Аніме';

  @override
  String get liveStreams => 'Телеканали';

  @override
  String get debug => 'ВІДЛАДКА';

  @override
  String get startOver => 'Почати спочатку';

  @override
  String get goBack => 'Назад';

  @override
  String get restartApp => 'Перезапустити застосунок';

  @override
  String get resolving => 'Розв\'язання посилань…';

  @override
  String get downloaded => 'Завантажено';

  @override
  String get download => 'Завантажити';

  @override
  String get streamUrl => 'URL потоку';

  @override
  String get play => 'Дивитися';

  @override
  String pausedAt(String time) {
    return 'Пауза на $time';
  }

  @override
  String get confirmClearHistory => 'Ви впевнені, що хочете очистити історію?';

  @override
  String seasonWithNumber(Object number) {
    return 'Сезон $number';
  }

  @override
  String get starting => 'Запуск…';

  @override
  String percentWatched(int percent) {
    return 'переглянуто $percent%';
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
  String get debugTools => 'Інструменти відладки';

  @override
  String get playLocalVideo => 'Локальне відео';

  @override
  String get playLocalVideoSubtitle => 'Відтворити файл з пристрою';

  @override
  String get streamUrlSubtitle => 'Відтворити з мережі (URL)';

  @override
  String get streamTorrent => 'Торрент-потік';

  @override
  String get streamTorrentSubtitle => 'Оберіть торрент-файл';

  @override
  String get enterVideoUrlHint => 'Введіть URL відео (http, magnet тощо)';

  @override
  String get networkStream => 'Мережевий потік';

  @override
  String removedFromHistory(String title) {
    return 'Видалено з історії: $title';
  }

  @override
  String get custom => 'Свій';

  @override
  String get removeFromHistory => 'Видалити з історії';

  @override
  String get live => 'ПРЯМИЙ ЕФІР';

  @override
  String get volume => 'Гучність';

  @override
  String get decrease => 'Зменшити';

  @override
  String get increase => 'Збільшити';

  @override
  String get brightness => 'Яскравість';

  @override
  String get fit => 'Вписати';

  @override
  String get zoom => 'Зум';

  @override
  String get stretch => 'Розтягнути';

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
    return 'Джерело для $playerName';
  }

  @override
  String get goToExtensions => 'Перейти до розширень';

  @override
  String get availableSources => 'Доступні джерела';

  @override
  String get seasons => 'Сезони';

  @override
  String get episodes => 'Серії';

  @override
  String get selectSourceToPlay =>
      'Оберіть джерело в розділі «Доступні джерела», щоб почати перегляд.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString серій',
      few: '$countString серії',
      one: '$countString серія',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Серії не знайдено';

  @override
  String get local => 'Локальне';

  @override
  String get remote => 'Віддалене';

  @override
  String get torrent => 'Торрент';

  @override
  String get unlock => 'Розблокувати';

  @override
  String get lock => 'Блокування';

  @override
  String get sources => 'Джерела';

  @override
  String get tracks => 'Доріжки';

  @override
  String get content => 'Контент';

  @override
  String get stats => 'Статистика';

  @override
  String get resize => 'Розмір';

  @override
  String get next => 'Наст.';

  @override
  String get previous => 'Попередня серія';

  @override
  String get pip => 'Картинка в картинці';

  @override
  String get rotate => 'Поворот';

  @override
  String get windowed => 'У вікні';

  @override
  String get fullscreen => 'На весь екран';

  @override
  String get movieDetails => 'Про фільм';

  @override
  String get showDetails => 'Про серіал';

  @override
  String get tagline => 'Слоган';

  @override
  String get status => 'Статус';

  @override
  String get releaseDate => 'Дата виходу';

  @override
  String get firstAirDate => 'Перший вихід';

  @override
  String get originalLanguage => 'Мова оригіналу';

  @override
  String get originCountry => 'Країна';

  @override
  String get budgetLabel => 'Бюджет';

  @override
  String get revenueLabel => 'Збори';

  @override
  String get paused => 'Пауза';

  @override
  String get watched => 'Переглянуто';

  @override
  String get watching => 'Перегляд';

  @override
  String get lastWatched => 'Останній перегляд';

  @override
  String get movie => 'Фільм';

  @override
  String get director => 'Режисер';

  @override
  String get creator => 'Творець';

  @override
  String get showMore => 'Показати більше';

  @override
  String get showLess => 'Показати менше';

  @override
  String get viewAll => 'Все';

  @override
  String get serverError => 'Помилка сервера.';

  @override
  String get generalError => 'Сталася помилка.';

  @override
  String get skip => 'Пропустити';

  @override
  String get skipIntro => 'Пропустити заставку';

  @override
  String get skipOutro => 'Пропустити титри';

  @override
  String get skipRecap => 'Пропустити огляд';

  @override
  String get goLive => 'В ефір';

  @override
  String get dismiss => 'Закрити';

  @override
  String get trying => 'Пробуємо';

  @override
  String get failed => 'Помилка';

  @override
  String get selected => 'Обрано';

  @override
  String get playing => 'Грає';

  @override
  String get pending => 'Очікування';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference => 'Якість через Wi-Fi та кабель';

  @override
  String get mobileQualityPreference => 'Якість через мобільну мережу';

  @override
  String get anyNoPreference => 'Без переваг';

  @override
  String get accounts => 'Облікові записи';

  @override
  String get connectionFailed => 'З\'єднання не вдалося';

  @override
  String get username => 'Ім\'я користувача';

  @override
  String get password => 'Пароль';

  @override
  String get apiKey => 'API ключ';

  @override
  String get email => 'Електронна пошта';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Введіть дані облікового запису, щоб мати вищі ліміти й субтитри без реклами.';

  @override
  String get subDlAuthSubtitle =>
      'Введіть свій API-ключ SubDL або отримайте його за даними облікового запису нижче.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource працює й без налаштувань, але з власним офіційним API-ключем надійніше.';

  @override
  String get qualityNotGuaranteed =>
      'Якість не гарантовано. Джерела впорядковано за цим вибором, а джерело з кількома якостями відтворюється в обраній або найближчій нижчій. Усе залежить від того, що пропонує провайдер.';

  @override
  String get keepSourcesOriginalOrder => 'Зберігати початковий порядок джерел';

  @override
  String get openLink => 'Відкрити посилання';

  @override
  String get diagnostics => 'Діагностика';

  @override
  String get viewLogs => 'Перегляд логів';

  @override
  String get viewLogsSubtitle => 'Перегляд активності програми та помилок';

  @override
  String get clearCache => 'Очистити кеш зображень і відео';

  @override
  String get clearCacheSubtitle =>
      'Звільняє місце, яке займають кешовані зображення та відео';

  @override
  String get clearCacheDialogTitle => 'Очистити кеш?';

  @override
  String get clearCacheDialogContent =>
      'Буде видалено кешовані зображення та відеофайли. Завантаження, налаштування, історія та розширення залишаться.';

  @override
  String get clearCacheNow => 'Очистити кеш';

  @override
  String get cacheCleared => 'Кеш очищено';

  @override
  String get calculating => 'Обчислення…';

  @override
  String get playerControls => 'Керування плеєром';

  @override
  String get playerControlsSubtitle =>
      'Показати або приховати кнопки керування плеєра';

  @override
  String get showPip => 'Кнопка «Картинка в картинці»';

  @override
  String get showResize => 'Кнопка розміру';

  @override
  String get showRotate => 'Кнопка повороту';

  @override
  String get showPlaybackSpeed => 'Кнопка швидкості відтворення';

  @override
  String get showVolume => 'Кнопка гучності';

  @override
  String get showEpisodeNavigation => 'Кнопки попередньої та наступної серії';

  @override
  String get playerNothingToPlay => 'Немає що відтворювати.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Не вдалося завантажити джерела: $error';
  }

  @override
  String get playerResolutionCancelled => 'Скасовано.';

  @override
  String get playerNoStreamsFound => 'Джерел не знайдено.';

  @override
  String get playerDrmWidevine =>
      'Це джерело захищено Widevine DRM: потрібен модуль ліцензій, якого немає в цьому плеєрі.';

  @override
  String get playerDrmPlayReady =>
      'Це джерело захищено PlayReady DRM: потрібен модуль ліцензій, якого немає в цьому плеєрі.';

  @override
  String get playerDrmLicenceServer =>
      'Для цього джерела потрібен ключ розшифрування від сервера ліцензій, але придатного ключа сервер не надав.';

  @override
  String get playerDrmUnknown =>
      'Це джерело зашифровано, а придатного ключа розшифрування не надано.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Помилка відтворення: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    return 'Жодне джерело не відтворюється (перевірено: $count).';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    return 'Жодне джерело не відтворюється (перевірено: $count) — $reason';
  }

  @override
  String get playerPreparingTorrent => 'Підготовка торрента…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return 'Піри: $connected/$total · $speed · завантажено $loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared => 'не вдалося підготувати торрент';

  @override
  String get playerReasonNoPlayableAddress =>
      'джерело не має адреси для відтворення';

  @override
  String get playerReasonLiveFeedDropped => 'прямий ефір раз у раз переривався';

  @override
  String get playerReasonStreamEndedEarly => 'відео закінчилося зарано';

  @override
  String get playerReasonPlaybackError => 'помилка відтворення';

  @override
  String get playerReasonSourceStoppedResponding =>
      'джерело перестало відповідати';

  @override
  String get playerReasonSourceNeverStarted => 'джерело так і не запустилося';

  @override
  String get playerReasonNetworkDropped => 'зник зв\'язок із мережею';

  @override
  String get playerSourceReachable => 'Доступне';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'відео закінчилося, не почавшись';

  @override
  String playerFinished(String title) {
    return 'Переглянуто: $title';
  }

  @override
  String get playerReconnecting => 'Відновлення з\'єднання…';

  @override
  String get playerWaitingForNetwork => 'Очікування мережі…';

  @override
  String get torrentStats => 'Статистика торрента';

  @override
  String get original => 'Оригінал';

  @override
  String playerTrackNumber(int id) {
    return 'Доріжка $id';
  }

  @override
  String get subtitleDelay => 'Затримка субтитрів';

  @override
  String get playerSourceRestoredPrevious =>
      'Це джерело не відтворюється. Повернуто попереднє.';

  @override
  String get playerTorrentFileNotReady =>
      'Цей файл ще не готовий до відтворення.';

  @override
  String get torrentFiles => 'Файли торрента';

  @override
  String get audio => 'Аудіо';

  @override
  String get noAudioTracksReported => 'Аудіодоріжок не виявлено';

  @override
  String get loadSubtitleFile => 'Відкрити файл субтитрів';

  @override
  String get searchSubtitlesOnline => 'Шукати онлайн';

  @override
  String get subtitleLanguage => 'Мова субтитрів';

  @override
  String subtitleSearchFailed(String error) {
    return 'Помилка пошуку: $error';
  }

  @override
  String get subtitleSearchPrompt => 'Введіть назву, щоб знайти субтитри.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Субтитрів не знайдено. Спробуйте іншу назву чи мову або перевірте з\'єднання.';

  @override
  String get seedsPeers => 'Сіди / піри';

  @override
  String get subtitleAppearanceNote =>
      'Зміни видно одразу. Під час перегляду це саме можна змінити в плеєрі: «Субтитри» › «Стиль субтитрів».';

  @override
  String get textSize => 'Розмір тексту';

  @override
  String get subtitleTextColour => 'Колір тексту';

  @override
  String get resetSubtitleAppearance => 'Скинути вигляд субтитрів';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Повернути білий текст розміру 22';

  @override
  String get subtitlePreviewSample => 'Чуєш їх, доцю, га?';

  @override
  String get colorWhite => 'Білий';

  @override
  String get colorYellow => 'Жовтий';

  @override
  String get colorCyan => 'Блакитний';

  @override
  String get colorGreen => 'Зелений';

  @override
  String get colorMagenta => 'Пурпуровий';

  @override
  String get colorRed => 'Червоний';

  @override
  String get colorBlack => 'Чорний';

  @override
  String get colorDarkGrey => 'Темно-сірий';

  @override
  String get subtitleStyle => 'Стиль субтитрів';

  @override
  String get subtitleBackgroundOpacity => 'Непрозорість фону';

  @override
  String get subtitleOutline => 'Контур';

  @override
  String get subtitleOutlineNone => 'Немає';

  @override
  String get subtitleOutlineThin => 'Тонкий';

  @override
  String get subtitleOutlineNormal => 'Звичайний';

  @override
  String get subtitleOutlineThick => 'Товстий';

  @override
  String get subtitlePosition => 'Розташування';

  @override
  String get subtitlePositionBottom => 'Унизу';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Жирний шрифт';

  @override
  String get subtitleFont => 'Шрифт';

  @override
  String get subtitleFontDefault => 'За замовчуванням';

  @override
  String get subtitleFontSerif => 'Із засічками';

  @override
  String get subtitleFontMonospace => 'Моноширинний';

  @override
  String get subtitleTextOpacity => 'Непрозорість тексту';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Кодування';

  @override
  String get subtitleEncodingAuto => 'Авто';

  @override
  String get subtitleEncodingCentralEuropean => 'Центральноєвропейське';

  @override
  String get subtitleEncodingCyrillic => 'Кирилиця';

  @override
  String get subtitleEncodingWestern => 'Західноєвропейське';

  @override
  String get subtitleEncodingGreek => 'Грецьке';

  @override
  String get subtitleEncodingTurkish => 'Турецьке';

  @override
  String get subtitleEncodingHebrew => 'Іврит';

  @override
  String get subtitleEncodingArabic => 'Арабське';

  @override
  String get subtitleEncodingBaltic => 'Балтійське';

  @override
  String get subtitleEncodingVietnamese => 'В\'єтнамське';

  @override
  String get stepperDecrease => 'Зменшити';

  @override
  String get stepperIncrease => 'Збільшити';

  @override
  String get playerNowPlaying => 'Зараз відтворюється';

  @override
  String get playerQualityFilterDropped =>
      'Джерел бажаної якості немає, тому показано всі.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count сіда',
      many: '$count сідів',
      few: '$count сіди',
      one: '$count сід',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Файли';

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
    return '$count хв';
  }

  @override
  String get audioDelay => 'Затримка звуку';

  @override
  String get subtitleSearchTitleFallback =>
      'За ID нічого не знайдено. Показано збіги за назвою.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Для цієї серії субтитрів немає. Це субтитри до всього сезону, тож звіряйте номер серії в назві файлу.';

  @override
  String get sourcesSearching => 'Пошук у скрейперах…';

  @override
  String get sourcesEmptyFiltered =>
      'Жодне джерело не відповідає поточним фільтрам.';

  @override
  String get sourcesEmptyAllFailed =>
      'Усі скрейпери не спрацювали. Перевірте з\'єднання або оновіть їх.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Джерел не знайдено. Не спрацювало скрейперів: $failed з $total.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Жоден із ваших скрейперів не має цієї назви.';

  @override
  String get subtitleDefault => 'Субтитри за замовчуванням';

  @override
  String get subtitleDefaultAuto => 'Авто';

  @override
  String get subtitleDefaultAutoDetail =>
      'Відео починається із субтитрами, які обирає джерело. Перевагу мають субтитри вашою мовою, якщо вони є.';

  @override
  String get subtitleDefaultOffDetail =>
      'Відео починається без субтитрів. Їх можна ввімкнути в меню «Субтитри» плеєра.';

  @override
  String get audioLanguage => 'Мова аудіо';

  @override
  String get audioLanguageAuto => 'Авто';

  @override
  String get audioLanguageAutoDetail =>
      'Відео починається з аудіо, яке обирає джерело.';

  @override
  String get networkBuffer => 'Мережевий буфер';

  @override
  String playerGettingLinks(String plugin) {
    return 'Отримання джерел: $plugin…';
  }

  @override
  String get playerSourceChecking => 'Перевірка…';

  @override
  String get playerSourceOpening => 'Відкриття…';

  @override
  String get playerSourceNotChecked => 'Не перевірено';

  @override
  String get playerReasonNoAnswer => 'посилання не відповідає';

  @override
  String get playerSourceUnplayable => 'Не відтворюється';

  @override
  String get playerSourceCannotSeek => 'Без перемотування';

  @override
  String get playerSourceNotVideo => 'Не відео';

  @override
  String get nuvioPlugins => 'Плагіни Nuvio';

  @override
  String get stremioAddons => 'Доповнення Stremio';

  @override
  String get addonSourcesSearchTooltip => 'Пошук серед джерел';

  @override
  String get addonSourcesCloseSearchTooltip => 'Закрити пошук';

  @override
  String get addonSourcesSearchHint => 'Доповнення, провайдер, якість…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'Розширення CloudStream';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Встановлення розширень CloudStream (.cs3) і керування ними';

  @override
  String get cloudStreamOn =>
      'Провайдери встановлених розширень з\'являються на головній, у пошуку та в списку провайдерів.';

  @override
  String get cloudStreamOff =>
      'Вимкнено: розширення CloudStream не завантажуються, а їхніх провайдерів ніде не видно. Нічого не видалено.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Доступно $count оновлення',
      many: 'Доступно $count оновлень',
      few: 'Доступні $count оновлення',
      one: 'Доступне $count оновлення',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Видалити';

  @override
  String cloudStreamProviders(String names) {
    return 'Провайдери: $names';
  }

  @override
  String get cloudStreamUpdate => 'Оновити';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Видалено: $name';
  }

  @override
  String get clearanceVerify => 'Пройти';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Автоматична перевірка на $count сайту…',
      many: 'Автоматична перевірка на $count сайтах…',
      few: 'Автоматична перевірка на $count сайтах…',
      one: 'Автоматична перевірка на $count сайті…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count сайту чекають на вас',
      many: '$count сайтів чекають на вас',
      few: '$count сайти чекають на вас',
      one: '$count сайт чекає на вас',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return 'пройдено: $count';
  }

  @override
  String checksChecking(int count) {
    return 'на перевірці: $count';
  }

  @override
  String checksFailed(int count) {
    return 'не вдалося перевірити: $count';
  }

  @override
  String checksOpening(String site) {
    return 'Відкриття перевірки на сайті $site…';
  }

  @override
  String get checksVerifyAll => 'Пройти всі';

  @override
  String get checksShow => 'Показати сайти';

  @override
  String get checksHide => 'Приховати сайти';

  @override
  String get checkStateNeedsYou => 'Потрібно пройти швидку перевірку';

  @override
  String get checkStateCleared => 'Пройдено';

  @override
  String get checkStateSearchingAgain => 'Пройдено · новий пошук…';

  @override
  String get checkStateUnreachable => 'Сайт недоступний';

  @override
  String get checkStateBlocked => 'Заблоковано сайтом; спробуйте без VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Перенаправляє на $host; можливо, розширення потрібно оновити';
  }

  @override
  String get checkStateStillNotCleared => 'Перевірку ще не пройдено';

  @override
  String get checkStateOutdated =>
      'Оновіть Android System WebView, щоб пройти перевірку на цьому сайті';

  @override
  String get checkStateTooOld =>
      'Браузер цього пристрою застарий для перевірки на цьому сайті';

  @override
  String get checkStateIneffective =>
      'Перевірку пройдено, але сайт усе одно відмовляє SkyStream. Спробуйте ще раз за кілька хвилин.';

  @override
  String get checkStateKeepsAsking =>
      'Сайт знову й знову вимагає перевірки. Спробуйте пізніше або без VPN.';

  @override
  String get checkUpdateWebView => 'Оновити';

  @override
  String get checkAskAgain => 'Запитувати знову';

  @override
  String get checkQuietNote => 'Не відкривається автоматично';

  @override
  String checkMovedFrom(String site) {
    return 'раніше $site';
  }

  @override
  String get checkCloudStreamExtension => 'Розширення CloudStream';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Автоматична перевірка на сайті $site… $seconds сек';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site: потрібна швидка перевірка';
  }

  @override
  String get extensionSheetCantShow =>
      'SkyStream ще не може показати цю частину.';

  @override
  String get extensionSheetClose => 'Закрити';

  @override
  String get extensionSheetForceClose => 'Закрити примусово';

  @override
  String get extensionSheetMore => 'Більше';

  @override
  String extensionSheetError(String error) {
    return 'Помилка розширення: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Введіть текст';

  @override
  String get extensionCopied => 'Скопійовано';

  @override
  String get extensionOpenLink => 'Відкрити посилання';

  @override
  String get swipeAgainToBoost => 'Проведіть угору ще раз, щоб перевищити 100%';

  @override
  String get showStatusOngoing => 'Виходить';

  @override
  String get showStatusCompleted => 'Завершено';

  @override
  String get comingSoon => 'Незабаром';

  @override
  String episodeAirsOn(String date) {
    return 'Вийде $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Сезон $number: $name';
  }

  @override
  String castLine(String names) {
    return 'У ролях: $names';
  }

  @override
  String get actorRoleMain => 'Головна';

  @override
  String get actorRoleSupporting => 'Другорядна';

  @override
  String get actorRoleBackground => 'Епізодична';

  @override
  String get playerQuality => 'Якість';

  @override
  String get playerQualityAuto => 'Авто';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Авто · $height';
  }

  @override
  String get networkBufferAuto => 'Авто (рекомендовано)';

  @override
  String get networkBufferAutoHint =>
      'Розмір добирається для кожного відео за його бітрейтом і пам\'яттю цього пристрою.';

  @override
  String get devQoeLog => 'Журнал QoE';

  @override
  String get devQoeLogSubtitle => 'Записує час відтворення в журнал застосунку';

  @override
  String get playerGoLive => 'До прямого ефіру';

  @override
  String playerBehindLive(String time) {
    return '$time від прямого ефіру';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Екран: $width × $height dp, $ratio×';
  }

  @override
  String get windowMinimize => 'Згорнути';

  @override
  String get windowMaximize => 'Розгорнути';

  @override
  String get windowRestore => 'Відновити';

  @override
  String get windowStayOnTop => 'Поверх інших вікон';

  @override
  String get menuWindow => 'Вікно';

  @override
  String get menuStayOnTop => 'Поверх інших вікон';

  @override
  String get menuDisableStayOnTop => 'Не тримати поверх інших вікон';

  @override
  String get migrationTitle => 'Оновлення бібліотеки';

  @override
  String get migrationBody =>
      'Це відбувається один раз після оновлення. Історія, закладки, завантаження та налаштування залишаться з вами.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Крок $step з $steps';
  }

  @override
  String get migrationStalled =>
      'Останні два рази оновлення бібліотеки не завершилося.';

  @override
  String get storageNewerTitle => 'Ця бібліотека — з новішої версії SkyStream';

  @override
  String get storageNewerBody =>
      'Щоб відкрити її, встановіть найновішу версію SkyStream. На цьому пристрої нічого не змінено.';

  @override
  String get safeStartNotice =>
      'SkyStream запущено без розширень після двох невдалих запусків.';

  @override
  String get extensionsOffThisLaunch =>
      'Цього разу розширення вимкнено, бо застосунок не запустився належним чином. Наступного разу вони знову завантажаться.';

  @override
  String get checkForUpdates => 'Перевірити оновлення';

  @override
  String get addAddon => 'Додати доповнення';

  @override
  String get switchOn => 'Увімкнути';

  @override
  String get switchOff => 'Вимкнути';

  @override
  String get catalogLastCheckFailed => 'Остання перевірка оновлень не вдалася';

  @override
  String get catalogErrorNotARepository => 'За цією адресою немає репозиторію';

  @override
  String get catalogErrorUnreachable => 'Адреса не відповідає';

  @override
  String get catalogErrorNeedsPerson =>
      'Сайт вимагає перевірки: відкрийте його та пройдіть її';

  @override
  String get catalogErrorTooLarge => 'Завеликий розмір для завантаження';

  @override
  String get catalogErrorBadArchive =>
      'Завантажений файл не є придатним плагіном';

  @override
  String get catalogErrorIncompatible => 'Не працює з цією версією застосунку';

  @override
  String get catalogErrorAlreadyAdded => 'Уже додано';

  @override
  String get catalogErrorSystemOff => 'Спочатку ввімкніть CloudStream';

  @override
  String get catalogErrorNotListed => 'Репозиторій цього більше не пропонує';

  @override
  String get catalogErrorNameClash =>
      'Два скрейпери мають однакову назву файлу';

  @override
  String get catalogErrorUnexpected => 'Сталася помилка';

  @override
  String get repositoryGeneric => 'Репозиторій';

  @override
  String get addonGeneric => 'Доповнення';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count нового репозиторію',
      many: '$count нових репозиторіїв',
      few: '$count нові репозиторії',
      one: '$count новий репозиторій',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'Додайте розширення, щоб шукати в них';

  @override
  String get searchSectionLoadFailed => 'Не вдалося завантажити';

  @override
  String get extensionFailedTimeout => 'Надто довго немає відповіді';

  @override
  String get extensionFailedCheck => 'Сайт вимагає перевірки';

  @override
  String get extensionFailedOffline => 'Не вдалося підключитися';

  @override
  String get extensionCutShort => 'Зупинено до отримання відповіді';

  @override
  String get titleMissing =>
      'Розширення для цієї назви не встановлено або вимкнено';

  @override
  String get titleExtensionFailed =>
      'Не вдалося завантажити розширення для цієї назви';

  @override
  String get titleWaiting => 'Очікування, доки завантажиться розширення';

  @override
  String get titleNotDescribed => 'Жодне доповнення не має опису цієї назви';

  @override
  String get noStreamsFound => 'Джерел не знайдено';

  @override
  String get checkingDebrid => 'Перевірка debrid…';

  @override
  String get titleNeedsTmdbKey => 'Для цієї назви потрібен ключ TMDB';

  @override
  String get titleTmdbKeyRefused => 'TMDB не приймає ключ';

  @override
  String get titleNoDetails => 'Про цю назву немає відомостей';

  @override
  String get titleNotLinked =>
      'Це аніме не пов\'язано з TMDB, тому знайти джерела неможливо';

  @override
  String get gridEmpty => 'Тут нічого немає';

  @override
  String get gridLoadFailed => 'Не вдалося завантажити цей список';

  @override
  String get gridMoreFailed => 'Не вдалося завантажити більше';

  @override
  String get gridUnavailable => 'Цей список недоступний';

  @override
  String get chooseProvider => 'Оберіть провайдера';

  @override
  String get homeFirstRunTitle => 'Додайте провайдера, щоб почати перегляд';

  @override
  String get homeFirstRunBody =>
      'SkyStream не містить жодного контенту. Його дають провайдери з репозиторіїв, які ви додаєте.';

  @override
  String get homeStepAddRepository => 'Додайте репозиторій';

  @override
  String get homeStepInstallProvider => 'Встановіть провайдера';

  @override
  String get homeSelectBody =>
      'Оберіть провайдера для головної або встановіть його в розділі «Розширення».';

  @override
  String get homeNothingTitle => 'На головній порожньо';

  @override
  String get homeNothingBody =>
      'Тут не показано жодного провайдера. Оберіть його або знайдіть щось у розділі «Дослідити».';

  @override
  String get exploreTitles => 'Відкрити «Дослідити»';

  @override
  String homeUnavailableTitle(String provider) {
    return 'Провайдер $provider недоступний';
  }

  @override
  String get homeUnavailableBody =>
      'Можливо, провайдера видалено чи вимкнено або його не вдалося завантажити. Ваш вибір збережено.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Не вдалося завантажити: $provider';
  }

  @override
  String get youreOffline => 'Ви не в мережі';

  @override
  String get wifiSignInTitle => 'Ця мережа Wi-Fi потребує входу';

  @override
  String get wifiSignInBody => 'Доки ви не ввійдете, нічого не завантажиться.';

  @override
  String get wifiSignInOpen => 'Увійти в Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'Не вдалося відкрити сторінку входу. Відкрийте налаштування Wi-Fi на пристрої.';

  @override
  String homeProviderEmpty(String provider) {
    return 'У провайдера $provider нічого немає';
  }

  @override
  String get homeOfflineSaved => 'Офлайн · дані з минулого разу';

  @override
  String get homeUpdateFailedSaved =>
      'Не вдалося оновити · дані з минулого разу';

  @override
  String get homeOneProviderAtATime => 'На головній — один провайдер за раз';

  @override
  String get homeShowNothing => 'Нічого не показувати на головній';

  @override
  String get searchProviders => 'Пошук провайдерів';

  @override
  String get addToBookmarks => 'Додати до закладок';

  @override
  String get removeFromBookmarks => 'Видалити із закладок';

  @override
  String get bookmarkAddFailed => 'Не вдалося додати до закладок';

  @override
  String get moreOptions => 'Інші опції';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number з $count';
  }

  @override
  String get homePauseSlideshow => 'Призупинити слайд-шоу';

  @override
  String get homePlaySlideshow => 'Запустити слайд-шоу';

  @override
  String get homeMoreInfo => 'Докладніше';

  @override
  String get viewDetailsAction => 'Детальніше';

  @override
  String get clearWatchHistoryTitle => 'Очистити історію переглядів?';

  @override
  String get clearWatchHistoryBody =>
      'Усе переглянуте зникне з розділів «Історія» та «Продовжити перегляд». Закладки й завантаження залишаться.';

  @override
  String homeMinutesLeft(int minutes) {
    return 'Ще $minutes хв';
  }

  @override
  String get homeLiveChannel => 'Телеканал';

  @override
  String get removeFromHistoryAction => 'Видалити з історії';

  @override
  String get removeFromTraktAction => 'Видалити з Trakt';

  @override
  String get syncedFromTrakt => 'Синхронізовано з Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'Видалити «$title» з Trakt?';
  }

  @override
  String get removeFromTraktBody =>
      'Прогрес перегляду буде видалено з вашого облікового запису Trakt на всіх пристроях, які з ним синхронізуються. Історія на цьому пристрої залишиться.';

  @override
  String get syncedRemoveFailed => 'Не вдалося видалити з Trakt';

  @override
  String searchResultsFor(String query) {
    return 'Результати за запитом «$query»';
  }

  @override
  String get searchScopeAll => 'Усі провайдери';

  @override
  String searchOnlyProvider(String provider) {
    return 'Лише $provider';
  }

  @override
  String get searchClearQuery => 'Очистити пошук';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· немає';

  @override
  String get searchChipFailed => 'помилка';

  @override
  String get searchChipFailedRetry => 'помилка · Повторити';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Повторити';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count результату',
      many: '$count результатів',
      few: '$count результати',
      one: '$count результат',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, триває пошук';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, нічого не знайдено';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, пошук не вдався';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, пошук не вдався. Повторити';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count результату',
      many: '$count результатів',
      few: '$count результати',
      one: '$count результат',
    );
    return '$provider, поки що $_temp0. Повторити';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count результату',
      many: '$count результатів',
      few: '$count результати',
      one: '$count результат',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'Прямий ефір';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Шукайте серед своїх провайдерів';

  @override
  String searchNoResultsFor(String query) {
    return 'За запитом «$query» нічого не знайдено';
  }

  @override
  String get searchAllProviders => 'Шукати всюди';

  @override
  String get searchFailedTitle => 'Пошук не вдався';

  @override
  String get searchSuggestions => 'Підказки';

  @override
  String get searchClearRecents => 'Очистити';

  @override
  String get searchClearRecentsTitle => 'Очистити останні запити?';

  @override
  String get searchClearRecentsBody =>
      'Вони зникнуть і з пошуку, і з розділу «Дослідити».';

  @override
  String searchFillSuggestion(String title) {
    return 'Вставити «$title» у поле пошуку';
  }

  @override
  String get clearRecentSearches => 'Очистити останні запити';

  @override
  String get searchBackClears => '«Назад» очищує пошук';

  @override
  String get letterGridSpace => 'Пробіл';

  @override
  String get letterGridBackspace => 'Стерти літеру';

  @override
  String get letterGridKeyboard => 'Системна клавіатура';

  @override
  String get exploreFilters => 'Фільтри';

  @override
  String exploreFiltersActive(int count) {
    return 'Фільтри, активних: $count';
  }

  @override
  String get exploreGenre => 'Жанр';

  @override
  String get exploreYear => 'Рік';

  @override
  String get exploreRating => 'Рейтинг';

  @override
  String get exploreTitleLanguage => 'Мова назв';

  @override
  String get exploreAnyGenre => 'Будь-який жанр';

  @override
  String get exploreAnyYear => 'Будь-який рік';

  @override
  String get exploreAnyRating => 'Будь-який рейтинг';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ зірок';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Мова: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Мова назв: $language';
  }

  @override
  String get exploreClear => 'Очистити';

  @override
  String get exploreDone => 'Готово';

  @override
  String get exploreRemoveFilter => 'Прибрати фільтр';

  @override
  String get exploreTitleRomaji => 'Ромадзі';

  @override
  String get exploreTitleNative => 'Оригінальна';

  @override
  String get exploreTrendingTvShows => 'Серіали в тренді';

  @override
  String get exploreAiringToday => 'Сьогодні в ефірі';

  @override
  String get exploreAnimeTrending => 'Зараз у тренді';

  @override
  String get exploreAnimeAiredRecently => 'Нещодавно стартували';

  @override
  String get exploreAnimeTopSeason => 'Найкраще цього сезону';

  @override
  String get exploreAnimeBestLastSeason => 'Найкраще минулого сезону';

  @override
  String get exploreNeedsTmdbKey => 'Розділу «Дослідити» потрібен ключ TMDB';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Фільми й серіали беруться з TMDB. Для аніме та Stremio ключ не потрібен.';

  @override
  String get exploreRowFailed => 'Не вдалося завантажити цю добірку';

  @override
  String get exploreLoadFailed => 'Не вдалося завантажити «Дослідити»';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'Немає доступу до TMDB, тому знайти джерела неможливо';

  @override
  String get sourcesCached => 'У кеші';

  @override
  String get sourcesOpensApp => 'Інший застосунок';

  @override
  String get libraryHistory => 'Історія';

  @override
  String get libraryNoDownloadsHint =>
      'Завантажені фільми та серії можна дивитися тут навіть офлайн.';

  @override
  String get libraryNoBookmarks => 'Закладок поки немає';

  @override
  String get libraryNoBookmarksHint =>
      'Додайте закладку на сторінці фільму чи серіалу, і вона з\'явиться тут.';

  @override
  String get libraryNoHistory => 'Тут поки порожньо';

  @override
  String get libraryNoHistoryHint => 'Тут з\'являтиметься все, що ви дивитеся.';

  @override
  String get libraryDownloadsFailed => 'Не вдалося відкрити список завантажень';

  @override
  String get libraryBookmarksFailed => 'Не вдалося відкрити закладки';

  @override
  String get libraryHistoryFailed => 'Не вдалося відкрити історію';

  @override
  String get bookmark => 'Закладка';

  @override
  String get settingsFullScreenLine =>
      'Застосунок займає весь екран, а плеєр має вигляд як на телевізорі. Для комп\'ютера, підключеного до телевізора.';

  @override
  String get settingsGeneralLine =>
      'Мова, початкова вкладка, історія переглядів';

  @override
  String get settingsSystemDefault => 'Мова системи';

  @override
  String get settingsWatchHistoryOn =>
      'Потрібно для розділу «Продовжити перегляд»';

  @override
  String get searchChipSiteCheck => 'перевірка';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, очікування перевірки на сайті';
  }

  @override
  String get searchCheckStateChecking => 'Автоматична перевірка…';

  @override
  String get searchCheckStateOpening => 'Відкриття перевірки…';

  @override
  String get sourcesOpen => 'Відкрити';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host блокує це з\'єднання; спробуйте без VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host повертає помилку $status';
  }

  @override
  String get extensionNotHandled => 'Такий тип контенту не підтримується';

  @override
  String sourcesOfSystem(String system) {
    return 'Джерела $system';
  }

  @override
  String get sourcesAsking => 'Пошук у доповненнях…';

  @override
  String get sourcesSearchingLinks => 'Пошук джерел…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links джерела',
      many: '$links джерел',
      few: '$links джерела',
      one: '$links джерело',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons доповнення',
      many: '$addons доповнень',
      few: '$addons доповнень',
      one: '$addons доповнення',
    );
    return '$_temp0 від $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Знайдено $count джерела',
      many: 'Знайдено $count джерел',
      few: 'Знайдено $count джерела',
      one: 'Знайдено $count джерело',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count джерела',
      many: '$count джерел',
      few: '$count джерела',
      one: '$count джерело',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count джерела',
      many: '$count джерел',
      few: '$count джерела',
      one: '$count джерело',
    );
    return '$_temp0, недоступно: $unavailable';
  }

  @override
  String sourcesWorking(int count) {
    return 'Працює: $count';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return 'Працює: $working, недоступно: $unavailable';
  }

  @override
  String sourcesUnavailable(int count) {
    return 'Недоступно: $count';
  }

  @override
  String get sourcesTopPick => 'Найкращий вибір';

  @override
  String sourcesReady(int count) {
    return 'Готові до перегляду ($count)';
  }

  @override
  String get sourcesTested => 'Перевірені';

  @override
  String get sourcesDirect => 'Напряму';

  @override
  String get sourcesNoneForTitle => 'Немає джерел для цієї назви';

  @override
  String get sourcesWaiting => 'Очікування…';

  @override
  String sourcesBlocked(int status) {
    return 'Заблоковано ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Не знайдено ($status)';
  }

  @override
  String get sourcesUnreachable => 'Недоступно';

  @override
  String get sourcesTimedOut => 'Час вичерпано';

  @override
  String get sourcesClearFilters => 'Очистити фільтри';

  @override
  String get sourcesEmptyNoneOn =>
      'Не ввімкнено жодного доповнення чи скрейпера, що шукає джерела. Додайте їх у розділі «Розширення».';

  @override
  String get sourcesEmptyNoId =>
      'Ця назва не має ID у TMDB чи IMDb, тому знайти джерела неможливо';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Жодне з ваших доповнень не має джерел для такого типу контенту.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Жоден із ваших скрейперів не має джерел для такого типу контенту.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Ваші доповнення та скрейпери не мають джерел для такого типу контенту.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Жодне доповнення не знайшло джерел для цієї назви.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Доповнення та скрейпери не знайшли джерел для цієї назви.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Жодне доповнення не спрацювало. Перевірте з\'єднання або оновіть доповнення.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Жодне доповнення й жоден скрейпер не спрацювали. Перевірте з\'єднання або оновіть розширення.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'Джерел не знайдено. Не спрацювало доповнень: $failed з $total.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'Джерел не знайдено. Не спрацювало доповнень і скрейперів: $failed з $total.';
  }

  @override
  String get bookmarkRemoved => 'Видалено із закладок';

  @override
  String get libraryUndo => 'Повернути';

  @override
  String get libraryCantOpen => 'Звідси це не можна відкрити.';

  @override
  String get libraryRemoveFailed => 'Не вдалося видалити. Спробуйте ще раз.';

  @override
  String get libraryStillLoading =>
      'Розширення ще завантажуються. Спробуйте за мить.';

  @override
  String get historyTitle => 'Історія переглядів';

  @override
  String get historyOff =>
      'Історію переглядів вимкнено, тому нове не додається.';

  @override
  String get libraryDownloadQueue => 'Черга завантажень';

  @override
  String get libraryInProgress => 'Незавершені';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'завантажується: $countString';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'у черзі: $countString';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'очікує: $countString';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'призупинено: $countString';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'з помилкою: $countString';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'готово: $countString';
  }

  @override
  String get libraryStatusQueued => 'У черзі';

  @override
  String get libraryStatusStarting => 'Запуск';

  @override
  String get libraryStatusWaiting => 'Очікування';

  @override
  String get libraryReasonNoSpace => 'Недостатньо місця';

  @override
  String get libraryReasonConnection => 'З\'єднання втрачено';

  @override
  String get libraryReasonNoAccess => 'Немає доступу до папки';

  @override
  String get libraryReasonLink => 'Посилання більше не працює';

  @override
  String get libraryReasonNoLink => 'Джерело не знайдено';

  @override
  String get libraryFindsLink => 'Пошук нового посилання';

  @override
  String get libraryReasonUnsupported => 'Цей тип не можна зберегти';

  @override
  String get libraryFileGone =>
      'Файл не знайдено. Його переміщено або видалено.';

  @override
  String get libraryFileOutOfReach =>
      'Папка недоступна. Чи під\'єднано карту пам\'яті або диск?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Показати серії';

  @override
  String get libraryHideEpisodes => 'Приховати серії';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / близько $total';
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
    return 'Близько $size';
  }

  @override
  String get settingsGroupPreferences => 'Уподобання';

  @override
  String get settingsGroupApp => 'Застосунок';

  @override
  String get settingsSkystreamLine => 'Репозиторії та їхні розширення';

  @override
  String get settingsNuvioLine => 'Скрейпери, що шукають джерела';

  @override
  String get settingsStremioLine => 'Каталоги, джерела та субтитри';

  @override
  String get settingsAppLine => 'Параметри розробника';

  @override
  String get settingsAboutLine => 'Розробник, спільнота, версія';

  @override
  String get settingsNotSaved =>
      'Не вдалося зберегти. Зміна діятиме, доки ви не закриєте застосунок.';

  @override
  String get settingsSkystream => 'Провайдери SkyStream';

  @override
  String get settingsApp => 'Дані та розробка';

  @override
  String sourceNumber(int number) {
    return 'Джерело $number';
  }

  @override
  String get librarySelect => 'Обрати';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Обрано: $countString';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Обрано $selectedString з $countString';
  }

  @override
  String get librarySelectAll => 'Обрати все';

  @override
  String get libraryDeselectAll => 'Зняти вибір з усіх';

  @override
  String get libraryCancelSelection => 'Скасувати вибір';

  @override
  String get librarySelectDone => 'Готово';

  @override
  String get libraryDeleteSelected => 'Видалити обрані';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Видалити ($countString)';
  }

  @override
  String get libraryDeleteOne => 'Видалити це завантаження?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Видалити $countString серії?',
      many: 'Видалити $countString серій?',
      few: 'Видалити $countString серії?',
      one: 'Видалити $countString серію?',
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
      other: 'Видалити $countString завантаження?',
      many: 'Видалити $countString завантажень?',
      few: 'Видалити $countString завантаження?',
      one: 'Видалити $countString завантаження?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return 'З цього пристрою буде видалено: $name.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ці відео буде видалено з цього пристрою.',
      many: 'Ці відео буде видалено з цього пристрою.',
      few: 'Ці відео буде видалено з цього пристрою.',
      one: 'Відео буде видалено з цього пристрою.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Звільниться $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'Буде видалено вже завантажену частину: $name.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Уже завантажену частину буде видалено.',
      many: 'Уже завантажену частину буде видалено.',
      few: 'Уже завантажену частину буде видалено.',
      one: 'Уже завантажену частину буде видалено.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Видалити зі списку?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Файлів уже немає на місці.',
      many: 'Файлів уже немає на місці.',
      few: 'Файлів уже немає на місці.',
      one: 'Файлів уже немає на місці.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Файли зараз недоступні, тому залишаться на місці.',
      many: 'Файли зараз недоступні, тому залишаться на місці.',
      few: 'Файли зараз недоступні, тому залишаться на місці.',
      one: 'Файли зараз недоступні, тому залишаться на місці.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Не вдалося видалити: $name';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не вдалося видалити $count завантаження',
      many: 'Не вдалося видалити $count завантажень',
      few: 'Не вдалося видалити $count завантаження',
      one: 'Не вдалося видалити $count завантаження',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Файли залишаться на місці. Видалити лише зі списку?',
      many: 'Файли залишаться на місці. Видалити лише зі списку?',
      few: 'Файли залишаться на місці. Видалити лише зі списку?',
      one: 'Файли залишаться на місці. Видалити лише зі списку?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Залишити';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count завантаження залишаються в списку. Їхні папки зараз недоступні.',
      many:
          '$count завантажень залишаються в списку. Їхні папки зараз недоступні.',
      few:
          '$count завантаження залишаються в списку. Їхні папки зараз недоступні.',
      one: '$count завантаження залишається в списку. Папка зараз недоступна.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не вдалося видалити $count завантаження: залишено в списку.',
      many: 'Не вдалося видалити $count завантажень: залишено в списку.',
      few: 'Не вдалося видалити $count завантаження: залишено в списку.',
      one: 'Не вдалося видалити $count завантаження: залишено в списку.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'Поки що це не можна видалити. Спробуйте за мить.';

  @override
  String get libraryDeleted => 'Видалено';

  @override
  String get libraryCancelDownload => 'Скасувати завантаження';

  @override
  String get libraryCancelQuestion => 'Скасувати це завантаження?';

  @override
  String libraryCancelBody(String size) {
    return 'Буде видалено $size.';
  }

  @override
  String get libraryDownloadFailed => 'Помилка завантаження';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не вдалося почати $count завантаження. Спробуйте ще раз.',
      many: 'Не вдалося почати $count завантажень. Спробуйте ще раз.',
      few: 'Не вдалося почати $count завантаження. Спробуйте ще раз.',
      one: 'Не вдалося почати $count завантаження. Спробуйте ще раз.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint =>
      'Почнеться, коли завершиться інше завантаження.';

  @override
  String get libraryWaits => 'Продовжиться автоматично.';

  @override
  String get libraryWaitsNetwork =>
      'Немає з\'єднання. Продовжиться автоматично.';

  @override
  String get libraryWaitsBusy =>
      'Сайт перевантажено. Продовжиться автоматично.';

  @override
  String get libraryOnlyWhileOpen =>
      'Завантажується, лише поки SkyStream відкрито.';

  @override
  String get libraryReasonTooLarge => 'Цей диск не підтримує файли понад 4 GB';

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
    return '$hours год $minutes хв';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes хв';
  }

  @override
  String get libraryTimeSoon => 'менше хвилини';

  @override
  String get libraryPauseAll => 'Призупинити всі';

  @override
  String get libraryResumeAll => 'Продовжити всі';

  @override
  String get libraryDownloadAgain => 'Завантажити знову';

  @override
  String get libraryWaitingNetwork => 'Немає з\'єднання';

  @override
  String get libraryWaitingBusy => 'Сайт перевантажено';

  @override
  String libraryTimeLeft(String time) {
    return 'лишилося $time';
  }

  @override
  String get playerReasonUnsupported =>
      'цей тип джерела не відтворюється на цьому пристрої';

  @override
  String get homePreviousSlide => 'Попередній слайд';

  @override
  String get homeNextSlide => 'Наступний слайд';

  @override
  String get bookmarkAdded => 'Додано до закладок';

  @override
  String syncedRemoved(String title) {
    return 'Видалено з Trakt: $title';
  }

  @override
  String get exploreSource => 'Що показувати';

  @override
  String get exploreSourceMovies => 'Фільми й серіали';

  @override
  String get exploreSourceMoviesFrom => 'Фільми й серіали з TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Аніме з AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Що показувати: $source';
  }

  @override
  String get exploreFilterOn => 'фільтр увімкнено';

  @override
  String get searchProvidersNone => 'Провайдерів не знайдено';

  @override
  String get homeRefresh => 'Оновити';

  @override
  String get exploreHeroFailed => 'Не вдалося завантажити цю добірку';

  @override
  String get exploreNothingMatches => 'Цим фільтрам нічого не відповідає';

  @override
  String get exploreNothingHere => 'Зараз тут нічого немає';

  @override
  String get settingsGroupAccounts => 'Облікові записи та мережа';

  @override
  String get settingsLinkElsewhere =>
      'Відкрийте цю адресу на телефоні чи комп\'ютері';

  @override
  String get settingsLinkNotOpened => 'Не вдалося відкрити цю адресу';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'Серія $number';
  }

  @override
  String get titleEpisodeNoName => 'Серія';

  @override
  String titleEpisodesInRange(String range) {
    return 'Серії $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Рейтинг $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count хвилини',
      many: '$count хвилин',
      few: '$count хвилини',
      one: '$count хвилина',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Залишилося $count хвилини',
      many: 'Залишилося $count хвилин',
      few: 'Залишилося $count хвилини',
      one: 'Залишилася $count хвилина',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player не встановлено, тому відтворено у вбудованому плеєрі.';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player не може це відкрити, тому відтворено у вбудованому плеєрі.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return '$player може цього не відтворити.';
  }

  @override
  String get sourcesRefresh => 'Оновити';

  @override
  String get sourcesDetails => 'Деталі';

  @override
  String get sourcesDetailsHide => 'Сховати';

  @override
  String sourcesStatusAddons(int count) {
    return 'Стан доповнень · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Скрейпери Nuvio · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Доповнення та скрейпери · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'Запити за ID: $ids';
  }

  @override
  String get sourcesCopy => 'Копіювати';

  @override
  String get sourcesCopied => 'Діагностику скопійовано';

  @override
  String get sourcesWhy => 'Чому?';

  @override
  String get sourcesNoLink => 'Це джерело не має придатного посилання.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Не вдалося відкрити: $name.';
  }

  @override
  String get seasonSpecials => 'Спецвипуски';

  @override
  String get libraryNoticeRunning => 'Завантажується';

  @override
  String get libraryNoticeFinished => 'Завантажено';

  @override
  String get libraryNoticeStopped =>
      'Зупинено. Відкрийте SkyStream, щоб продовжити.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Спільний перегляд';

  @override
  String get partyStart => 'Почати спільний перегляд';

  @override
  String get partyAbout =>
      'Кожен дивиться через власні розширення. Місце у фільмі, пауза й чат у вас спільні.';

  @override
  String get partyCode => 'Код запрошення';

  @override
  String get partyShare => 'Поділитися';

  @override
  String partyInvitation(String title, String code) {
    return 'Давай подивимося «$title» разом у SkyStream. Відкрий Налаштування, обери «Приєднатися за кодом» і введи $code.';
  }

  @override
  String get partyHere => 'Зараз тут';

  @override
  String get partyInvite => 'Запросити';

  @override
  String get partyChat => 'Чат';

  @override
  String partyYou(String name) {
    return '$name (ви)';
  }

  @override
  String get partyGuest => 'Гість';

  @override
  String get partyHost => 'Організатор';

  @override
  String get partyReady => 'Готово';

  @override
  String get partyLooking => 'Шукає джерело';

  @override
  String get partyNoSource => 'Джерело не знайдено';

  @override
  String get partyAway => 'Немає на місці';

  @override
  String get partyTogether => 'Почати разом';

  @override
  String get partyHostStarts => 'Фільм запустить організатор.';

  @override
  String get partyComeBack => 'Назад до фільму';

  @override
  String get partyMissing =>
      'У ваших розширеннях цього фільму немає. Оберіть джерело самі, і фільм піде з того самого місця, що й у решти.';

  @override
  String get partyByHand =>
      'Оберіть джерело, і фільм піде з того самого місця, що й у решти.';

  @override
  String get partyEveryone => 'Усі можуть ставити на паузу';

  @override
  String get partyLeave => 'Вийти з перегляду';

  @override
  String get partyName => 'Ваше ім\'я';

  @override
  String get partyJoin => 'Приєднатися за кодом';

  @override
  String get partyJoinLine =>
      'Подивитися разом із тим, хто почав спільний перегляд';

  @override
  String get partyJoinNow => 'Приєднатися';

  @override
  String get partyCodeWrong => 'Код складається з восьми літер і цифр.';

  @override
  String get partyConnecting => 'Підключення…';

  @override
  String get partyAgain => 'Повторне підключення…';

  @override
  String get partyNotThere =>
      'Перегляду з таким кодом немає. Можливо, він уже закінчився.';

  @override
  String get partyFull => 'У цьому перегляді більше немає місць.';

  @override
  String get partyTooMany => 'Забагато спроб. Спробуйте знову через годину.';

  @override
  String get partyClosed =>
      'Спільний перегляд зараз недоступний. Спробуйте пізніше.';

  @override
  String get partyOffline =>
      'Немає зв\'язку зі спільним переглядом. Перевірте з\'єднання.';

  @override
  String get partyOver => 'Спільний перегляд закінчився.';

  @override
  String get partyMessage => 'Повідомлення';

  @override
  String get partySend => 'Надіслати';

  @override
  String get partyNoMessages => 'Повідомлень поки немає';

  @override
  String partyPaused(String name) {
    return 'Пауза для всіх: $name';
  }

  @override
  String get partyYouPaused => 'Ви поставили на паузу для всіх';

  @override
  String partyWaitingFor(String name) {
    return 'Чекаємо: $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Чекаємо: $count людини',
      many: 'Чекаємо: $count людей',
      few: 'Чекаємо: $count людини',
      one: 'Чекаємо: $count людина',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Зараз тут $count людини',
      many: 'Зараз тут $count людей',
      few: 'Зараз тут $count людини',
      one: 'Зараз тут $count людина',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Ставити на паузу може лише організатор';

  @override
  String get partyOnlyHostJumps => 'Перемотувати може лише організатор';

  @override
  String get partyOnlyHostPicks =>
      'Обирати, що дивитися, може лише організатор';

  @override
  String get partyGoesOn => 'Ви досі у спільному перегляді.';

  @override
  String partySwitch(String title) {
    return 'Увімкнути для всіх: $title';
  }

  @override
  String get partyNoSwitch => 'Зараз не можна обрати інший фільм.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Опції, субтитри: $track';
  }

  @override
  String get playerSeekBar => 'Смуга перемотування';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count години',
      many: '$count годин',
      few: '$count години',
      one: '$count година',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count хвилини',
      many: '$count хвилин',
      few: '$count хвилини',
      one: '$count хвилина',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count секунди',
      many: '$count секунд',
      few: '$count секунди',
      one: '$count секунда',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time, усього $length';
  }

  @override
  String get playerShowControls => 'Показати кнопки керування';

  @override
  String get playerNextEpisode => 'Наступна серія';

  @override
  String playerNextEpisodeIn(int count) {
    return 'Далі через $count сек';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'Почнеться автоматично за $count секунд';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Пропускається $count філерної серії',
      many: 'Пропускається $count філерних серій',
      few: 'Пропускаються $count філерні серії',
      one: 'Пропускається $count філерна серія',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Не вдалося зберегти.';

  @override
  String get settingsPlayerLine => 'Жести, відтворення, якість, кнопки';

  @override
  String get settingsPlayerGestures => 'Сенсорні жести';

  @override
  String get settingsPlayerPlayback => 'Відтворення';

  @override
  String get settingsPlayerControls => 'Керування';

  @override
  String get settingsMaximumVolume => 'Максимальна гучність';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · гучніше за оригінал';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · без підсилення';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Понад 100% плеєр робить звук гучнішим, ніж у записі. Тихі фільми стають гучнішими, а гучні можуть спотворюватися.';

  @override
  String get settingsQualityFilter => 'Фільтр якості';

  @override
  String get settingsQualityFilterAll => 'Показувати всі (лише впорядкувати)';

  @override
  String get settingsQualityFilterAllLine =>
      'Джерела впорядковано за бажаною якістю, жодне не приховано.';

  @override
  String get settingsQualityFilterHideBelow =>
      'Приховувати джерела нижчої якості';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Показано лише джерела бажаної або вищої якості. Якщо таких немає, показано всі.';

  @override
  String get settingsQualityFilterHideAbove =>
      'Приховувати джерела вищої якості';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Показано лише джерела бажаної або нижчої якості (економія трафіку). Якщо таких немає, показано всі.';

  @override
  String get settingsQualityFilterNote =>
      'Межею для цього фільтра є бажана якість для Wi-Fi або мобільної мережі.';

  @override
  String get settingsSubtitlesLine => 'Увімкнення, розмір, колір, розташування';

  @override
  String get settingsSubtitlesAppearance => 'Вигляд';

  @override
  String get settingsSubtitlesPreview => 'Зразок субтитрів';

  @override
  String get settingsNetworkLine => 'DNS через HTTPS, проксі GitHub';

  @override
  String get settingsDnsLine =>
      'Шукає адреси сайтів через зашифроване з\'єднання в усьому застосунку та його розширеннях.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · не відповідає, тому діє DNS пристрою';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Введіть адресу, що починається з https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host не відповідає.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host відповідає, але це не сервер DNS через HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host відмовляється відповідати цьому застосунку.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · блокує рекламу';
  }

  @override
  String get settingsSaveAnyway => 'Усе одно зберегти';

  @override
  String get libraryFolder => 'Папка для завантажень';

  @override
  String get libraryFolderUsual => 'Папка «Завантаження» пристрою';

  @override
  String get libraryFolderOther => 'Інша папка';

  @override
  String get libraryFolderOtherHint => 'На карті пам\'яті, диску або деінде';

  @override
  String get libraryFolderNote =>
      'Відео зберігатимуться там у папці Skystream. Уже завантажене залишиться на місці.';

  @override
  String get libraryFolderTrying => 'Перевірка, чи можна там зберігати…';

  @override
  String get libraryFolderFull => 'У цій папці немає вільного місця.';

  @override
  String get libraryFolderNotAllowed =>
      'Застосунку не дозволено там зберігати. Це можна змінити в налаштуваннях пристрою.';

  @override
  String get libraryFolderUnwritable =>
      'Застосунок не може зберігати в цю папку. Оберіть іншу.';

  @override
  String get libraryFolderGone =>
      'Ця папка недоступна. Чи під\'єднано карту пам\'яті або диск?';

  @override
  String get libraryFolderNoWindow =>
      'На цьому пристрої не можна обрати папку.';

  @override
  String get libraryParallel => 'Одночасні завантаження';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'По $count за раз',
      many: 'По $count за раз',
      few: 'По $count за раз',
      one: 'По $count за раз',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'З\'єднань на завантаження';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count з\'єднання',
      many: '$count з\'єднань',
      few: '$count з\'єднання',
      one: '$count з\'єднання',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Більше з\'єднань може пришвидшити завантаження. Деякі сайти дозволяють лише одне з\'єднання.';

  @override
  String get searchMoviesAndShows => 'Фільми й серіали';

  @override
  String searchIn(String what) {
    return 'Пошук: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count провайдера',
      many: '$count провайдерів',
      few: '$count провайдери',
      one: '$count провайдер',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count відповіді',
      many: '$count відповідей',
      few: '$count відповіді',
      one: '$count відповідь',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'пошук завершено',
      many: 'пошук завершено',
      few: 'пошук завершено',
      one: 'пошук завершено',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count помилки',
      many: '$count помилок',
      few: '$count помилки',
      one: '$count помилка',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count перевірки на сайтах',
      many: '$count перевірок на сайтах',
      few: '$count перевірки на сайтах',
      one: '$count перевірка на сайті',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Пошук…';

  @override
  String get searchOneSiteCheck => 'Очікування перевірки на сайті';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count результату',
      many: '$count результатів',
      few: '$count результати',
      one: '$count результат',
    );
    return 'Поки що $_temp0';
  }

  @override
  String get gridAddonGone => 'Це доповнення вимкнено або видалено';

  @override
  String get gridManageAddons => 'До доповнень';

  @override
  String get exploreSourceStremioFrom => 'Каталоги з ваших доповнень';

  @override
  String get exploreStremio => 'Огляд Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count доповнення',
      many: '$count доповнень',
      few: '$count доповнення',
      one: '$count доповнення',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count каталогу',
      many: '$count каталогів',
      few: '$count каталоги',
      one: '$count каталог',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Ваші доповнення поки не дають джерел. Щоб щось дивитися, встановіть доповнення з джерелами.';

  @override
  String get exploreNoAddons => 'Доповнень поки немає';

  @override
  String get exploreNoAddonsHint =>
      'Встановіть Cinemeta для каталогів, а потім доповнення з джерелами.';

  @override
  String get exploreNoCatalogs => 'Немає каталогів для огляду';

  @override
  String get exploreNoCatalogsHint =>
      'У ваших доповненнях їх немає, а в Cinemeta є.';

  @override
  String get exploreCatalogsEmpty => 'Зараз ваші каталоги порожні';

  @override
  String get exploreSearchNone => 'Нічого не знайдено';

  @override
  String get exploreSearchNoneHint =>
      'Спробуйте іншу назву або перевірте правопис.';

  @override
  String homeCheckRunning(String site) {
    return 'Автоматична перевірка на сайті $site…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'Це джерело не можна перемотувати. Воно відтворюється лише з початку.';

  @override
  String get playerMinuteMissing => 'У цьому відео бракує приблизно хвилини.';

  @override
  String get playerSubtitlesNotLoaded => 'Не вдалося завантажити ці субтитри.';

  @override
  String get playerAudioNotPlayable => 'Цю аудіодоріжку неможливо відтворити.';

  @override
  String get playerReasonUndecodable =>
      'цей пристрій не може відтворити такий формат відео';

  @override
  String get settingsDefaultPlayerNote =>
      'Інший плеєр має бути вже встановлено. Переглянуте в ньому не додається до вашої історії.';

  @override
  String get settingsLinkQrCode => 'QR-код цієї адреси';

  @override
  String get accountSubtitleServices => 'Сервіси субтитрів';

  @override
  String get accountBuiltIn => 'Вбудований доступ';

  @override
  String get accountOwnKey => 'Ваш власний API-ключ';

  @override
  String get accountKeySaved => 'API-ключ збережено';

  @override
  String get accountNotSet => 'Не налаштовано';

  @override
  String accountSignedInAs(String name) {
    return 'Виконано вхід: $name';
  }

  @override
  String accountSetUp(String service) {
    return '$service налаштовано.';
  }

  @override
  String get accountKeyOptional => 'API-ключ (необов\'язково)';

  @override
  String get accountKeyNeeded => 'Введіть свій API-ключ.';

  @override
  String get accountBothOrNeither =>
      'Заповніть ім\'я та пароль або залиште обидва поля порожніми.';

  @override
  String get accountShowPassword => 'Показати пароль';

  @override
  String get accountCreate => 'Реєстрація';

  @override
  String get accountGetKey => 'Отримати ключ';

  @override
  String get accountSubDlFetch =>
      'Або увійдіть, щоб отримати ключ. Пароль не зберігається.';

  @override
  String accountKeyUnknown(String service) {
    return '$service не знає цього ключа. Скопіюйте його ще раз зі свого облікового запису.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service не приймає це ім\'я або пароль.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Цей обліковий запис $service ще не має ключа. Створіть його на сайті сервісу.';
  }

  @override
  String accountNoAnswer(String service) {
    return 'Немає зв\'язку із сервісом $service. Перевірте з\'єднання.';
  }

  @override
  String accountPause(String service) {
    return '$service просить зачекати. Спробуйте пізніше.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service просить зачекати. Спробуйте за $minutes хвилини.',
      many: '$service просить зачекати. Спробуйте за $minutes хвилин.',
      few: '$service просить зачекати. Спробуйте за $minutes хвилини.',
      one: '$service просить зачекати. Спробуйте за $minutes хвилину.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service надсилає вебсторінку замість даних. Можливо, заважає ваша мережа або перевірка на ботів. Спробуйте іншу мережу.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service надсилає вебсторінку замість даних. Можливо, заважає ваша мережа або перевірка на ботів. Спробуйте іншу мережу або ввімкніть DNS через HTTPS: Налаштування › Мережа.';
  }

  @override
  String accountUnreadable(String service) {
    return 'SkyStream не розуміє відповіді від $service.';
  }

  @override
  String get accountUnprotected =>
      'Захищене сховище цього комп\'ютера не приймає дані входу SkyStream. Вони зберігаються у файлі налаштувань застосунку, де їх можуть прочитати інші програми.';

  @override
  String get settingsIntegrations => 'Інтеграції та метадані';

  @override
  String get settingsIntegrationsLine => 'Ключ TMDB, кнопки «Пропустити»';

  @override
  String get settingsMetadata => 'Метадані';

  @override
  String get settingsSkipping => 'Кнопки «Пропустити»';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Знаходить заставку й титри в аніме · Бета';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Знаходить заставку в серіалах · Бета';

  @override
  String get accountTmdbKey => 'API-ключ TMDB';

  @override
  String get accountTmdbNuvio => 'Використовується ключ Nuvio';

  @override
  String get accountTmdbMissing =>
      'Не задано. Ключ потрібен для розділу «Дослідити» та постерів.';

  @override
  String get accountTmdbHelp =>
      'Фільми й серіали в розділі «Дослідити», постери та описи беруться з TMDB. Власний ключ безкоштовний.';

  @override
  String get accountTmdbLongToken =>
      'Це довгий токен доступу TMDB. Скопіюйте натомість коротший API-ключ.';

  @override
  String get accountTmdbEnter => 'Ввести ключ TMDB';

  @override
  String get accountNuvioTmdbKey => 'Видалити ключ TMDB для Nuvio';

  @override
  String get accountNuvioTmdbKeyLine => 'Збережено раніше для плагінів Nuvio';

  @override
  String get accountNuvioTmdbRemove => 'Видалити ключ TMDB для Nuvio?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Тоді плагіни Nuvio використовуватимуть той самий ключ, що й решта застосунку.';

  @override
  String accountSignInEnded(String service) {
    return 'Сеанс у $service завершено.';
  }

  @override
  String get accountSignInAgain =>
      'Увійдіть знову: Налаштування › Облікові записи.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Облік переглядів';

  @override
  String get accountSectionLine => 'Субтитри, облік переглядів, Debrid та інше';

  @override
  String get accountConnected => 'Підключено';

  @override
  String get accountNotConnected => 'Не підключено';

  @override
  String get accountEnded => 'Сеанс завершено. Увійдіть знову.';

  @override
  String get accountStuck =>
      'SkyStream не може прочитати дані входу. Спробуйте ще раз або увійдіть знову.';

  @override
  String get accountStuckKeyring =>
      'SkyStream не може прочитати дані входу. Розблокуйте сховище ключів або увійдіть знову.';

  @override
  String accountConnect(String service) {
    return 'Підключити $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Відкрийте сторінку $service і надайте там доступ SkyStream. Код уже вписано.';
  }

  @override
  String get accountCodeHelpScan => 'Або відскануйте QR-код телефоном.';

  @override
  String get accountCodeHelpTv =>
      'Відскануйте QR-код телефоном або відкрийте адресу на будь-якому пристрої та введіть код. Потім надайте там доступ SkyStream.';

  @override
  String accountCodeOpen(String site) {
    return 'Відкрити $site';
  }

  @override
  String get accountCodeCopy => 'Копіювати код';

  @override
  String get accountCodeAsking => 'Отримання коду…';

  @override
  String accountCodeWaiting(String service) {
    return 'Очікування на $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return '$service не відповідає. Повторна спроба…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Браузер не відкрився. Відкрийте $address на будь-якому пристрої та введіть код.';
  }

  @override
  String get accountCodeExpired => 'Термін дії коду минув.';

  @override
  String get accountCodeNew => 'Отримати новий код';

  @override
  String accountDeclined(String service) {
    return 'Ви відмовили в доступі на сторінці $service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service надає лише право читання, тому нічого не вдалося надіслати. Дозвольте SkyStream також записувати.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service не приймає цю версію SkyStream. Може допомогти оновлення.';
  }

  @override
  String get accountNotKept =>
      'Пристрій не зміг зберегти дані входу, тому сервіс не підключено.';

  @override
  String get accountNoOwnBrowser =>
      'Власний браузер SkyStream не запускається.';

  @override
  String get accountNoOwnBrowserWindows =>
      'Власний браузер SkyStream не запускається. У Windows 10 для нього потрібен WebView2 Runtime від Microsoft.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Не вдалося підключити $service';
  }

  @override
  String accountIsConnected(String service) {
    return '$service підключено.';
  }

  @override
  String get accountDisconnect => 'Відключити';

  @override
  String accountDisconnectAsk(String service) {
    return 'Відключити $service?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'Переглянуте залишиться в $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count перегляду ще не надіслано, ці дані буде втрачено.',
      many: '$count переглядів ще не надіслано, ці дані буде втрачено.',
      few: '$count перегляди ще не надіслано, ці дані буде втрачено.',
      one: '$count перегляд ще не надіслано, ці дані буде втрачено.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Сеанс у $service завершено';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream не може прочитати дані входу в $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'Увійдіть знову, щоб і далі синхронізувати перегляди. Якщо відключити сервіс, переглянуте залишиться в $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count перегляду ще не надіслано. Якщо відключити сервіс, ці дані буде втрачено.',
      many:
          '$count переглядів ще не надіслано. Якщо відключити сервіс, ці дані буде втрачено.',
      few:
          '$count перегляди ще не надіслано. Якщо відключити сервіс, ці дані буде втрачено.',
      one:
          '$count перегляд ще не надіслано. Якщо відключити сервіс, ці дані буде втрачено.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Увійти знову';

  @override
  String get playerTooHeavy => 'Це відео заважке для цього пристрою.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Це відео заважке для цього пристрою. Легше: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'з\'єднання небезпечне, перевірте дату й час на пристрої';

  @override
  String get playerReasonLinkGone => 'посилання більше не працює';

  @override
  String get playerPanelSourceSoftware => 'Декодується програмно';

  @override
  String get playerPanelSourceChecked => 'Перевірку на сайті пройдено';

  @override
  String get playerPanelAudioUnread => 'Не вдалося прочитати аудіодоріжки';

  @override
  String get playerPanelAudioDelayKept => 'Запам\'ятовано для цієї назви';

  @override
  String get playerPanelTrackForced => 'Форсовані';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'З коментарями';

  @override
  String get playerPanelSubtitleFailed => 'Не вдалося завантажити · Повторити';

  @override
  String get playerPanelSubtitleUnread => 'Не вдалося прочитати субтитри';

  @override
  String get playerPanelSubtitleNoEpisode => 'Цієї серії немає у файлі';

  @override
  String get playerPanelSubtitleNoPicker =>
      'На цьому пристрої немає застосунку для вибору файлів';

  @override
  String get playerPanelSubtitleSecond => 'Другі субтитри';

  @override
  String get playerSearchAllLanguages => 'Усі мови';

  @override
  String get playerStyleStyled => 'Стилізовані субтитри';

  @override
  String get playerStyleAsMade => 'Авторський стиль';

  @override
  String get playerStyleMine => 'Мій стиль';

  @override
  String get playerStatsEngine => 'Рушій';

  @override
  String get playerStatsPicture => 'Зображення';

  @override
  String get playerStatsVideo => 'Відео';

  @override
  String get playerStatsHardware => 'апаратно';

  @override
  String get playerStatsSoftware => 'програмно';

  @override
  String get playerStatsBuffer => 'Буфер';

  @override
  String get playerStatsDropped => 'Пропущені кадри';

  @override
  String get playerStatsRow => 'Статистика відтворення';

  @override
  String get playerStatsRowLine =>
      'Показує поверх відео декодер, бітрейт, буфер і пропущені кадри';

  @override
  String get playerSeekPicturesRow => 'Кадри на смузі перемотування';

  @override
  String get playerSubtitleLanguageAuto =>
      'Мова застосунку або англійська, якщо такої немає';

  @override
  String playerStartupTrying(String source) {
    return 'Пробуємо $source';
  }

  @override
  String get playerStartupChecking => 'Перевірка джерел…';

  @override
  String get playerStartupHeld => 'Оберіть джерело';

  @override
  String get playerStartupChooseFile => 'Оберіть файл';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count файлу',
      many: '$count файлів',
      few: '$count файли',
      one: '$count файл',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Повторити';

  @override
  String get playerStartupElsewhere => 'Інший плеєр';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Відкрити в $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player не може надіслати $headers, а це джерело може їх потребувати.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player відтворить це з початку.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return 'На цьому пристрої немає $player.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player не відкриває це посилання.';
  }

  @override
  String get nuvioSearchForStreams => 'Шукати джерела';

  @override
  String get stremioSearchAddons => 'Шукати в доповненнях';

  @override
  String sourcesDebridSending(String service) {
    return 'Надсилання magnet-посилання до $service…';
  }

  @override
  String get sourcesDebridReading => 'Читання вмісту торрента…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: підготовка…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: завантаження $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'Отримання прямого посилання…';

  @override
  String get titleForgetFailed => 'Не вдалося видалити це з історії';

  @override
  String get titleStillLoading =>
      'Досі завантажується. Це триває довше, ніж зазвичай.';

  @override
  String get titleOpening => 'Відкриття…';

  @override
  String get titleBookmarked => 'У закладках';

  @override
  String get titleNameCopied => 'Скопійовано в буфер обміну';

  @override
  String titleRuntimeShort(int count) {
    return '$count хв';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours год';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours год $minutes хв';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'Серія $number сезону $season';
  }

  @override
  String get titleNextEpisode => 'Наступна серія';

  @override
  String titleAirsIn(String episode) {
    return '$episode вийде через';
  }

  @override
  String get titleAiringNow => 'Зараз в ефірі';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days дня',
      many: '$days днів',
      few: '$days дні',
      one: '$days день',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours год';
  }

  @override
  String get titleSortAscending => 'Порядок серій: за зростанням';

  @override
  String get titleSortDescending => 'Порядок серій: за спаданням';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Серії від $from до $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, змінити діапазон';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label спецвипуск $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'Спецвипуск $episode';
  }

  @override
  String get titleMarkWatched => 'Позначити як переглянуте';

  @override
  String get titleMarkUnwatched => 'Позначити як непереглянуте';

  @override
  String get titleMarkUpTo => 'Позначити цю й попередні як переглянуті';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString серії позначено як переглянуті',
      many: '$countString серій позначено як переглянуті',
      few: '$countString серії позначено як переглянуті',
      one: '$countString серію позначено як переглянуту',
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
      other: '$countString серії позначено як непереглянуті',
      many: '$countString серій позначено як непереглянуті',
      few: '$countString серії позначено як непереглянуті',
      one: '$countString серію позначено як непереглянуту',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Скасувати: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. Кнопка скасування — над серіями.';
  }

  @override
  String get titleMarksUndone => 'Скасовано';

  @override
  String get titleUndoFailed => 'Не вдалося скасувати. Спробуйте ще раз.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Не вдалося завантажити: $season. Нічого не позначено.';
  }

  @override
  String get titleMarksNotSaved => 'Не вдалося зберегти. Нічого не позначено.';

  @override
  String titleLoadingSeason(String season) {
    return 'Завантаження: $season…';
  }

  @override
  String get titleSelectEpisodes => 'Обрати серії';

  @override
  String get titleSelectThis => 'Обрати';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Обрано: $countString';
  }

  @override
  String get titleSelectAll => 'Обрати всі';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Усі $countString';
  }

  @override
  String get titleSelectSeasons => 'Усі сезони';

  @override
  String get titleStopSelecting => 'Завершити вибір';

  @override
  String get titleUnwatched => 'Не переглянуто';

  @override
  String titleSelectNoSeason(String season) {
    return 'Не вдалося завантажити: $season. Більше нічого не обрано.';
  }

  @override
  String get titleFiller => 'Філер';

  @override
  String get titleRecap => 'Рекап';

  @override
  String get titleSkipFiller => 'Пропускати філерні серії';

  @override
  String get titleSkipFillerLine => 'Філерні серії та рекапи';

  @override
  String get titleCast => 'У ролях';

  @override
  String titleCastVoice(String name) {
    return 'Озвучення: $name';
  }

  @override
  String get titleTrailers => 'Трейлери та додаткові відео';

  @override
  String get titleTrailer => 'Трейлер';

  @override
  String titleTrailerNumber(int number) {
    return 'Трейлер $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked провайдера',
      many: '$asked провайдерів',
      few: '$asked провайдерів',
      one: '$asked провайдера',
    );
    return '$having з $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    return 'Перевірено провайдерів: $count';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count провайдера не відповіли',
      many: '$count провайдерів не відповіли',
      few: '$count провайдери не відповіли',
      one: '$count провайдер не відповів',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Пошук серед ваших провайдерів';

  @override
  String get titleMoreLikeThis => 'Схоже';

  @override
  String get nuvioChooseEpisode => 'Обрати серію';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count скрейпера',
      many: '$count скрейперів',
      few: '$count скрейпери',
      one: '$count скрейпер',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'Шукати в доповненнях: С$season Е$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count доповнення',
      many: '$count доповнень',
      few: '$count доповнення',
      one: '$count доповнення',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count джерела',
      many: '$count джерел',
      few: '$count джерела',
      one: '$count джерело',
    );
    return '$_temp0, не можна зберегти: $others';
  }

  @override
  String get titleTorrentsStay =>
      'На цьому пристрої торренти відтворює вбудований плеєр.';

  @override
  String titleTorrentRefused(String player) {
    return 'Система не дозволила SkyStream працювати у фоні для $player, тому відео відкрито у вбудованому плеєрі.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'У цьому торренті кілька відео, а $player не може запитати, яке саме потрібне, тому відкрито вбудований плеєр.';
  }

  @override
  String get sourcesByHand => 'Шукати вручну';

  @override
  String get sourcesByHandHelp =>
      'Введіть назву або TMDB ID. Знову шукатимуть лише скрейпери Nuvio.';

  @override
  String get sourcesByHandField => 'Назва або TMDB ID';

  @override
  String get sourcesByHandNeedsKey =>
      'Без ключа TMDB працює лише ID, наприклад tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'Для IMDb ID потрібен ключ TMDB. TMDB ID працює без нього.';

  @override
  String get sourcesByHandIsFilm => 'Це адреса фільму, а тут серіал.';

  @override
  String get sourcesByHandIsSeries => 'Це адреса серіалу, а тут фільм.';

  @override
  String get sourcesByHandFailed =>
      'Не вдалося звернутися до TMDB. ID усе одно працює.';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB ID $id';
  }

  @override
  String get sourcesByHandReset => 'Скинути';

  @override
  String sourcesSearchingFor(String title) {
    return 'Пошук: $title';
  }

  @override
  String get titleFindStreams => 'До джерел';

  @override
  String get titleDirectLinks => 'Більше джерел';

  @override
  String get titleDirectFromScrapers =>
      'Джерела за TMDB ID, найкращі спочатку.';

  @override
  String get titleDirectFromAddons => 'З ваших доповнень, найкращі спочатку.';

  @override
  String get titleDirectFromBoth =>
      'З ваших доповнень і скрейперів, найкращі спочатку.';

  @override
  String get titleStreamsFromAddons => 'Джерела з увімкнених доповнень';

  @override
  String get titleNoAddonHasIt =>
      'Жодне з ваших доповнень не має джерел для цієї назви.';

  @override
  String get titleNoDirectNotLinked =>
      'Це аніме не пов\'язано з TMDB, тому знайти більше джерел неможливо.';

  @override
  String get titleNoDirectNeedsKey =>
      'Застосунок не має ключа TMDB, тому знайти більше джерел неможливо.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB не приймає ключ, тому знайти більше джерел неможливо.';

  @override
  String get titleNoDirectUnreachable =>
      'Немає доступу до TMDB, тому знайти більше джерел неможливо.';

  @override
  String get titleDetailRelease => 'Рік випуску';

  @override
  String get titleDetailAwards => 'Нагороди';

  @override
  String get titleDetailAddon => 'Доповнення';

  @override
  String get titleDetailImdbId => 'IMDb ID';

  @override
  String get titleStatusRumored => 'Чутки';

  @override
  String get titleStatusPlanned => 'Заплановано';

  @override
  String get titleStatusInProduction => 'У виробництві';

  @override
  String get titleStatusPostProduction => 'Постпродакшн';

  @override
  String get titleStatusReleased => 'Випущено';

  @override
  String get titleStatusReturning => 'Буде продовження';

  @override
  String get titleStatusEnded => 'Завершено';

  @override
  String get titleStatusPilot => 'Пілотна серія';

  @override
  String get titleStatusNotReleased => 'Ще не вийшло';

  @override
  String get titleStatusOnHiatus => 'Тимчасова перерва';

  @override
  String titleCreditDirector(String names) {
    return 'Режисер: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Творець: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Сценарій: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    return '$names та ще $count';
  }

  @override
  String get downloadIsQueued => 'Завантаження в черзі';

  @override
  String get downloadIsStarting => 'Завантаження починається';

  @override
  String downloadIsRunning(String percent) {
    return 'Завантаження $percent';
  }

  @override
  String get downloadIsPaused => 'Завантаження призупинено';

  @override
  String get downloadIsWaiting => 'Завантаження очікує';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString%';
  }

  @override
  String get titleDetailWriter => 'Сценарій';

  @override
  String get titleProduction => 'Виробництво';

  @override
  String titleTagline(String tagline) {
    return '«$tagline»';
  }

  @override
  String get titleSelectSource => 'Оберіть джерело';

  @override
  String get titleDownloadChecking => 'Перевірка…';

  @override
  String get titleDownloadSizeUnknown => 'Розмір невідомий';

  @override
  String get titleDownloadToUsual => 'Буде збережено в папку «Завантаження»';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Буде збережено в папку $folder';
  }

  @override
  String get titleDownloadToApp => 'Буде збережено серед файлів SkyStream';

  @override
  String get titleDownloadNone => 'Жодне з цих джерел не можна зберегти.';

  @override
  String get titleDownloadBegun => 'Завантаження почалося';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Потім ще $countString серії, кожна зі схожого джерела',
      many: 'Потім ще $countString серій, кожна зі схожого джерела',
      few: 'Потім ще $countString серії, кожна зі схожого джерела',
      one: 'Потім ще $countString серія зі схожого джерела',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Перша з $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Завантаження $countString серії',
      many: 'Завантаження $countString серій',
      few: 'Завантаження $countString серій',
      one: 'Завантаження $countString серії',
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

    return 'До завантажень вдалося додати не всі серії: $countString з $totalString.';
  }

  @override
  String get titleDownloadOpenSettings => 'Налаштування пристрою';

  @override
  String get titleNoEpisodesNotLinked =>
      'Це аніме не пов\'язано з TMDB, тому список серій недоступний.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'Застосунок не має ключа TMDB, тому список серій недоступний.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB не приймає ключ, тому список серій недоступний.';

  @override
  String get titleNoEpisodesUnreachable =>
      'Немає доступу до TMDB, тому список серій недоступний.';

  @override
  String get titleCopyOutOfReach =>
      'Завантажена копія недоступна. Чи під\'єднано карту пам\'яті або диск?';

  @override
  String get titleSelectEpisode => 'Оберіть серію';

  @override
  String get playerReasonLinkNotRenewed =>
      'термін дії посилання минув, а оновити його не вдалося';

  @override
  String get extFilesMissing => 'Бракує файлів';

  @override
  String get extFaultEmpty => 'Введіть адресу або код';

  @override
  String get extFaultEmptyAddress => 'Введіть адресу';

  @override
  String get extFaultBadAddress => 'Це ні вебадреса, ні код';

  @override
  String get extFaultNoAddress => 'Це не вебадреса';

  @override
  String get extFaultUnknownCode =>
      'Репозиторію з таким кодом немає. Перевірте, чи правильно його введено.';

  @override
  String get extFaultCodeServiceBusy =>
      'Сервіс, який знає коди, перевантажено. Спробуйте за хвилину або введіть адресу самого репозиторію.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'За цією адресою вебсторінка. Адреса самого доповнення веде до файлу, часто manifest.json.',
      'other': 'За цією адресою вебсторінка. Адреса самого репозиторію веде до файлу, назва якого часто закінчується на .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'За цією адресою є файл, але це не доповнення',
      'other': 'За цією адресою є файл, але це не репозиторій',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Файл пошкоджено, тому його неможливо прочитати. Виправити це може лише власник.';

  @override
  String get extFaultChangedKind =>
      'За цією адресою тепер щось інше. Видаліть її, а потім додайте знову.';

  @override
  String get extFollowAgain =>
      'За цією адресою тепер один репозиторій, а не список. Відпишіться від неї й додайте знову.';

  @override
  String get extFaultEmptyList => 'У списку немає чого встановлювати';

  @override
  String extFaultTooMany(String count) {
    return 'У списку більше, ніж підтримує застосунок (щонайбільше $count)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Не вдалося знайти $host. Перевірте з\'єднання та адресу.',
      'other': 'Не вдалося знайти цю адресу. Перевірте її та з\'єднання.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Не вдалося підключитися до $host. Перевірте з\'єднання або спробуйте пізніше.',
      'other': 'Не вдалося підключитися. Перевірте з\'єднання або спробуйте пізніше.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host надто довго не відповідає. Спробуйте пізніше.',
      'other': 'Надто довго немає відповіді. Спробуйте пізніше.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'З\'єднання з $host небезпечне. Перевірте дату й час на пристрої.',
      'other': 'З\'єднання небезпечне. Перевірте дату й час на пристрої.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Якщо у вас заблоковано GitHub, увімкніть «Проксі GitHub».';
  }

  @override
  String get extFaultNotFound => 'За цією адресою нічого немає';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host відмовляє цьому застосунку',
      'other': 'Сервер відмовляє цьому застосунку',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host просить зачекати. Спробуйте за кілька хвилин.',
      'other': 'Сервер просить зачекати. Спробуйте за кілька хвилин.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'На $host зараз збій (помилка $number). Спробуйте пізніше.',
      'other': 'На сервері зараз збій (помилка $number). Спробуйте пізніше.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Завеликий розмір для завантаження (щонайбільше $size)';
  }

  @override
  String get extFaultNoRoom =>
      'Ваші репозиторії разом завеликі. Спочатку видаліть якийсь із них.';

  @override
  String get extFaultBadDownload => 'Завантажений файл пошкоджено';

  @override
  String get extFaultWrongPlugin =>
      'Завантажено інше розширення, ніж у списку, тому його не встановлено';

  @override
  String get extFaultNameClash =>
      'Інше встановлене розширення має таку саму назву папки';

  @override
  String get extFaultReservedName =>
      'Цю назву зарезервовано для застосунку, тому встановити неможливо';

  @override
  String get extFaultNoSpace => 'На цьому пристрої немає вільного місця';

  @override
  String get extFaultMemory =>
      'Потрібно більше оперативної пам\'яті, ніж може дати цей пристрій';

  @override
  String get extFaultHung =>
      'Двічі не було відповіді. Наступна спроба — коли застосунок запуститься знову.';

  @override
  String get extFaultLoadFailed => 'Неможливо завантажити';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Неможливо завантажити: $words';
  }

  @override
  String get playerPipRowOn =>
      'Коли ви виходите із застосунку, відео продовжується в маленькому вікні';

  @override
  String get playerPictureInPicture => 'Картинка в картинці';

  @override
  String get playerInPictureInPicture =>
      'Відтворюється в режимі «Картинка в картинці»';

  @override
  String get playerBringPictureBack => 'Повернути зображення';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'Залишилося $time, усього $length';
  }

  @override
  String get playerShowTimeLeft => 'Показати, скільки залишилося';

  @override
  String get playerShowTimePlayed => 'Показати, скільки минуло';

  @override
  String get playerAutoplayNextTitle => 'Відтворювати наступну серію';

  @override
  String get playerAutoplayNextOn =>
      'Коли серія закінчується, наступна починається автоматично';

  @override
  String get playerAutoplayNextOff =>
      'Наступна серія пропонується, але не починається автоматично';

  @override
  String get settingsSkipFillerLine =>
      'Пропускає філерні серії та рекапи в аніме';

  @override
  String get playerBufferLength => 'Тривалість буфера';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'До $minutes хв';
  }

  @override
  String get playerBufferLengthNote =>
      'Довший буфер рятує, коли з\'єднання раз у раз зникає. Головне обмеження — оперативна пам\'ять: що краще зображення, то менше хвилин уміщується.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'До $minutes хв, для відео HLS — до 2 хв';
  }

  @override
  String get playerDecoder => 'Декодер';

  @override
  String get playerDecoderAutoLine => 'Що підходить цьому пристрою';

  @override
  String get playerDecoderDeviceFirst => 'Спочатку пристрій';

  @override
  String get playerDecoderDeviceFirstLine =>
      'Застосунок декодує те, чого не може пристрій';

  @override
  String get playerDecoderAppFirst => 'Спочатку застосунок';

  @override
  String get playerDecoderAppFirstLine =>
      'Спробуйте, якщо зображення спотворене. Потребує більше енергії';

  @override
  String get playerDecoderDeviceOnly => 'Лише пристрій';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'Те, чого пристрій не може декодувати, не відтворюється';

  @override
  String get playerDecoderAppSound =>
      'Зображення — пристрій, звук — застосунок';

  @override
  String get playerDecoderAppSoundLine =>
      'Спробуйте, якщо звуку немає або він переривається';

  @override
  String get playerDecoderDeviceSound =>
      'Зображення — пристрій, звук — спочатку пристрій';

  @override
  String get playerDecoderDeviceSoundLine =>
      'Застосунок декодує лише той звук, який не може пристрій';

  @override
  String get playerDecoderSwitchOn =>
      'Відео декодує відеокарта, це заощаджує енергію';

  @override
  String get playerDecoderSwitchOff =>
      'Відео декодує процесор. Це може допомогти, якщо зображення спотворене';

  @override
  String get playerNightMode => 'Нічний режим';

  @override
  String get playerNightModeLine =>
      'Робить тихі голоси гучнішими, а гучні сцени тихішими';

  @override
  String get playerNightModeNotHls =>
      'Робить тихі голоси гучнішими, а гучні сцени тихішими, але не у відео HLS';

  @override
  String get playerPassthrough => 'Наскрізне передавання звуку';

  @override
  String get playerPassthroughAutoLine =>
      'Телевізор або ресивер отримує оригінальний звук, наприклад Dolby, якщо може його відтворити';

  @override
  String get playerPassthroughOffLine =>
      'Звук декодує цей пристрій. Спробуйте, якщо нічого не чути';

  @override
  String get playerPassthroughNightMode =>
      'Не діє, поки ввімкнено нічний режим';

  @override
  String get playerPassthroughAppSound =>
      'Не діє, поки звук декодує застосунок';

  @override
  String get playerAdvanced => 'Додатково';

  @override
  String get playerToneMapping => 'Тональне відображення';

  @override
  String get playerToneMappingNote =>
      'Який вигляд має HDR-відео на екрані без HDR. Спробуйте інший варіант, якщо фільми затемні чи заблідні.';

  @override
  String get playerDeinterlace => 'Деінтерлейсинг';

  @override
  String get playerDeinterlaceNote =>
      'Прибирає тонкі смуги, які видно в телезаписах під час руху.';

  @override
  String get playerBackgroundAudio => 'Продовжувати у фоні';

  @override
  String get playerBackgroundAudioLine =>
      'Звук відео лунає, коли ви відкриваєте інший застосунок або вимикаєте екран';

  @override
  String get settingsCrashNotice => 'SkyStream несподівано закрився.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Зберегти звіт: $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Поділитися звітом';

  @override
  String get settingsCrashNoticeSave => 'Зберегти звіт…';

  @override
  String get settingsResetAlso =>
      'Завантаження та дані входу в сервіси обліку переглядів і debrid залишаться. Облікові записи субтитрів і ваші власні API-ключі буде видалено із застосунку.';

  @override
  String get settingsResetConfirm => 'Скинути';

  @override
  String get settingsResetClearing => 'Очищення…';

  @override
  String get settingsResetDone => 'Налаштування, закладки та історію очищено.';

  @override
  String get settingsResetRefused => 'Не вдалося скинути. Нічого не змінено.';

  @override
  String get settingsResetNeedsRoom => 'Можливо, потрібно звільнити місце.';

  @override
  String get settingsResetPartly => 'Не все вдалося очистити.';

  @override
  String get settingsResetAgain =>
      'Перезапустіть SkyStream і спробуйте ще раз. Можливо, потрібно звільнити місце.';

  @override
  String get settingsFactoryStays =>
      'Завершені завантаження залишаться на цьому пристрої, але SkyStream більше їх не показуватиме. Після скидання SkyStream закриється. Відкрийте його знову, щоб почати з нуля.';

  @override
  String get settingsFactorySure => 'Я розумію, що це не можна скасувати';

  @override
  String get settingsFactoryStopped =>
      'Скидання зупинено. Незавершених завантажень, можливо, уже немає, а решта — без змін. Звільніть місце та спробуйте ще раз.';

  @override
  String get settingsFactoryDownloads =>
      'Не вдалося видалити незавершені завантаження.';

  @override
  String get settingsFactoryDownloadsOff =>
      'Завантаження знову запрацюють після перезапуску SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'Не вдалося видалити дані входу: системне сховище паролів заблоковано або не відповідає.';

  @override
  String get settingsFactoryRest => 'Видалити решту';

  @override
  String get settingsFactoryRefused =>
      'Android не дозволив SkyStream видалити свої дані. Це можна зробити на сторінці застосунку в налаштуваннях Android: «Пам\'ять», потім «Очистити дані».';

  @override
  String get settingsFactoryOpenSettings => 'Налаштування Android';

  @override
  String get settingsFactoryDone =>
      'Готово. Відкрийте SkyStream знову, щоб почати з нуля.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream поки не вдалося видалити все. Можливо, якийсь файл досі відкрито в іншому застосунку.';

  @override
  String get settingsResetOnly => 'Скинути налаштування';

  @override
  String get settingsResetOnlyLine =>
      'Налаштування повернуться до початкових, а збережені з ними дані входу буде видалено. Усе інше залишиться.';

  @override
  String get settingsSearch => 'Пошук у налаштуваннях';

  @override
  String get settingsLogs => 'Журнал';

  @override
  String get settingsLogsNote =>
      'Останні дії застосунку, найновіші вгорі. У звіті є також недавні збої та дані про пристрій. Там можуть бути назви, сайти й імена папок; паролі та ключі вилучено.';

  @override
  String get settingsLogsEmpty => 'У журналі поки нічого немає.';

  @override
  String get settingsReportSaveAs => 'Зберегти…';

  @override
  String get settingsReportSave => 'Зберегти звіт';

  @override
  String get settingsReportSaveLine => 'Як текстовий файл у Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Збережено як $file';
  }

  @override
  String get settingsReportFailed => 'Не вдалося записати звіт.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream не має дозволу записувати тут файли. Надайте його в налаштуваннях пристрою.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ліцензії',
      many: '$count ліцензій',
      few: '$count ліцензії',
      one: '$count ліцензія',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Працює на Flutter';

  @override
  String get settingsLicencesUnread => 'Не вдалося прочитати ліцензії.';

  @override
  String get settingsStorage => 'Пам\'ять і скидання';

  @override
  String get settingsCacheNotCleared => 'Частину кешу не вдалося очистити.';

  @override
  String updateYouHave(String version) {
    return 'У вас версія $version';
  }

  @override
  String get updateWhatsNew => 'Що нового';

  @override
  String get updateHide => 'Сховати';

  @override
  String get updateHideLine =>
      '«Назад» сховає це вікно. Завантаження триватиме.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version готовий до встановлення.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Відкрийте $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream ще не має дозволу встановлювати застосунки. Надайте його та спробуйте ще раз.';

  @override
  String get updateNotOpened => 'Інсталятор не відкрився. Спробуйте ще раз.';

  @override
  String get updateGone =>
      'Завантаженого файлу вже немає. Завантажте його ще раз.';

  @override
  String get updateStopped => 'Завантаження перервалося. Спробуйте ще раз.';

  @override
  String get updateNoNetwork =>
      'Не вдалося завантажити оновлення: немає мережі.';

  @override
  String get updateDamaged =>
      'Файл пошкоджено під час завантаження. Спробуйте ще раз.';

  @override
  String updateNoRoom(String size) {
    return 'Недостатньо місця: для оновлення потрібно $size.';
  }

  @override
  String get updateNoFile => 'У цьому випуску немає файлу для вашого пристрою.';

  @override
  String get updateOpenPage => 'Сторінка випуску';

  @override
  String updateUpToDate(String when) {
    return 'Оновлень немає · перевірено: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'Доступна версія SkyStream $version';
  }

  @override
  String updateComing(String percent) {
    return 'Завантаження · $percent';
  }

  @override
  String get updateReadyLine => 'Готово до встановлення';

  @override
  String get updateChecking => 'Перевірка…';

  @override
  String get updateNeverChecked => 'Ще не перевірено';

  @override
  String get updateCheckNoNetwork => 'Не вдалося перевірити: немає мережі';

  @override
  String get updateCheckNoAnswer =>
      'Не вдалося перевірити: GitHub не відповідає';

  @override
  String get updateCheckTooMany =>
      'Не вдалося перевірити: забагато запитів. Спробуйте пізніше.';

  @override
  String get updateCheckUnread =>
      'Не вдалося перевірити: незрозуміла відповідь GitHub';

  @override
  String get providersAllOff => 'Усі ваші провайдери вимкнені';

  @override
  String get providersAllOffBody =>
      'Увімкніть потрібних у розділі «Розширення».';

  @override
  String get playerKeepRunningChannel => 'Торренти в іншому плеєрі';

  @override
  String get playerKeepRunningTitle => 'SkyStream продовжує працювати';

  @override
  String get playerKeepRunningText =>
      'Інший плеєр отримує відео звідси. «Стоп» зупинить його й там.';

  @override
  String get playerKeepRunningStop => 'Стоп';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Це доповнення $system. Додайте його на сторінці «$page».',
      'other': 'Це репозиторій $system. Додайте його на сторінці «$page».',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Перевірка…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Репозиторій $done/$total: перевірка…',
      many: 'Репозиторій $done/$total: перевірка…',
      few: 'Репозиторій $done/$total: перевірка…',
      one: 'Репозиторій $done/$total: перевірка…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Оновлення $count провайдера…',
      many: 'Оновлення $count провайдерів…',
      few: 'Оновлення $count провайдерів…',
      one: 'Оновлення $count провайдера…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Офлайн · встановлене працює';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count потребують уваги',
      many: '$count потребують уваги',
      few: '$count потребують уваги',
      one: '$count потребує уваги',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Не вдалося перевірити: $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не вдалося перевірити $count репозиторію',
      many: 'Не вдалося перевірити $count репозиторіїв',
      few: 'Не вдалося перевірити $count репозиторії',
      one: 'Не вдалося перевірити $count репозиторій',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return 'Оновлено: $count';
  }

  @override
  String get extHubUpToDate => 'Оновлень немає';

  @override
  String get extHubAutomatic => 'Автооновлення';

  @override
  String get extNotChecked => 'Ще не перевірено';

  @override
  String extChecked(String when) {
    return 'перевірено $when';
  }

  @override
  String get extAgoNow => 'щойно';

  @override
  String extAgoMinutes(int count) {
    return '$count хв тому';
  }

  @override
  String extAgoHours(int count) {
    return '$count год тому';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дня тому',
      many: '$count днів тому',
      few: '$count дні тому',
      one: '$count день тому',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Встановлення…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Оновлення до $version…';
  }

  @override
  String get extRowUpdating => 'Оновлення…';

  @override
  String get extRowRemoving => 'Видалення…';

  @override
  String get extRowLoading => 'Завантаження…';

  @override
  String get extRowInstallFailed => 'Не вдалося встановити';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Не вдалося оновити до $version';
  }

  @override
  String get extRowUpdateFailed => 'Не вдалося оновити';

  @override
  String get extRowRemoveFailed => 'Не вдалося видалити';

  @override
  String extRowUpdatedTo(String version) {
    return 'Оновлено до $version';
  }

  @override
  String get extRowUpdated => 'Оновлено';

  @override
  String get extRowRemoved => 'Видалено';

  @override
  String extRowNewer(String version) {
    return 'Доступна версія $version';
  }

  @override
  String extCheckRunning(String host) {
    return 'Перевірка на $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'Немає доступу до $host';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host блокує цей застосунок';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host веде на інший сайт';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host досі вимагає перевірки';
  }

  @override
  String get extCheckOutdated =>
      'Потрібна новіша версія Android System WebView';

  @override
  String extCheckRefused(String host) {
    return '$host досі відмовляє цьому застосунку';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host знову й знову вимагає перевірки';
  }

  @override
  String get extInstallCopy => 'Встановити цю копію';

  @override
  String extInstallNamed(String name) {
    return 'Встановити: $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Встановити цю копію розширення $name';
  }

  @override
  String get extNotInAnyRepository => 'Немає в жодному репозиторії';

  @override
  String get extBadgeDown => 'Не працює';

  @override
  String get extBadgeSlow => 'Повільно';

  @override
  String get extBadgeBeta => 'Бета';

  @override
  String get extBadgeNew => 'Нове';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString провайдера',
      many: '$countString провайдерів',
      few: '$countString провайдери',
      one: '$countString провайдер',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'встановлено: $countString';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'нових: $countString';
  }

  @override
  String get extRepoEmpty => 'Список порожній';

  @override
  String get extRepoFailed => 'Не вдалося завантажити';

  @override
  String extRepoFrom(String name) {
    return 'З колекції $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Підписка на $countString репозиторію',
      many: 'Підписка на $countString репозиторіїв',
      few: 'Підписка на $countString репозиторії',
      one: 'Підписка на $countString репозиторій',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'У репозиторіях';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Пошук серед $countString провайдера',
      many: 'Пошук серед $countString провайдерів',
      few: 'Пошук серед $countString провайдерів',
      one: 'Пошук серед $countString провайдера',
      zero: 'Пошук провайдерів',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Немає провайдерів за запитом «$query»';
  }

  @override
  String get extNothingInstalled =>
      'Ще нічого не встановлено. Відкрийте репозиторій нижче, щоб встановити провайдерів.';

  @override
  String get extFirstRunTitle =>
      'Додайте репозиторій, щоб отримати провайдерів';

  @override
  String get extFirstRunBody =>
      'У репозиторіях є провайдери, яких можна встановити. Вставте адресу або введіть код.';

  @override
  String get extAddRepository => 'Додати репозиторій';

  @override
  String get refreshRepository => 'Перевірити';

  @override
  String extensionSystemOff(String system) {
    return '$system вимкнено';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Налаштування · версія $version';
  }

  @override
  String get extFormProviders => 'Провайдери';

  @override
  String get extFormNoneOn => 'Жодного провайдера не ввімкнено';

  @override
  String get extFormAddress => 'Адреса сайту';

  @override
  String get extFormAddressOwn => 'Власна адреса розширення';

  @override
  String get extFormAddressOther => 'Інша адреса…';

  @override
  String get extFormNothing => 'Тут немає чого налаштовувати.';

  @override
  String get extFormSwitchOn =>
      'Увімкніть розширення, щоб побачити всі налаштування.';

  @override
  String get extFormNotRunning => 'Розширення зараз не запущено';

  @override
  String get extFormReading => 'Читання налаштувань…';

  @override
  String extFormMissing(String reason) {
    return 'Можливо, тут не всі налаштування: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Відхилити зміни?';

  @override
  String get extFormDiscard => 'Відхилити';

  @override
  String get extFormKeepEditing => 'Продовжити редагування';

  @override
  String get extFormNotSaved =>
      'Не вдалося зберегти. Ваші зміни досі тут. Спробуйте ще раз.';

  @override
  String get extFormNoRoom =>
      'Не вдалося зберегти: на пристрої немає місця. Ваші зміни досі тут. Звільніть місце та збережіть ще раз.';

  @override
  String get extFormSaved => 'Налаштування збережено';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: 'Вимкнено провайдерів: $off з $all',
      many: 'Вимкнено провайдерів: $off з $all',
      few: 'Вимкнено провайдерів: $off з $all',
      one: 'Вимкнено провайдерів: $off з $all',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'Замість вашої копії буде встановлено версію $version з репозиторію $repoName, і надалі оновлення надходитимуть лише з нього.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Усе, що ви налаштували в цьому розширенні, зокрема паролі, залишиться з теперішньою копією та повернеться разом із нею. Нова копія почне з нуля. Встановлюйте її, лише якщо довіряєте репозиторію $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Продовжити з $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Продовжити з $time, де ви зупинилися на іншому пристрої';
  }

  @override
  String extInstallFrom(String name) {
    return 'Встановити з репозиторію $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Оновлення з';

  @override
  String get extDetailAlsoIn => 'Також є в';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version (доступна $newer)';
  }

  @override
  String get extDetailAuthors => 'Автори';

  @override
  String get extDetailLanguages => 'Мови';

  @override
  String get extDetailTypes => 'Типи';

  @override
  String get extDetailSize => 'Розмір';

  @override
  String get extDetailPackage => 'ID пакета';

  @override
  String get extDetailUnlisted => 'Працює далі, але більше не оновлюється';

  @override
  String extDetailUndo(String name) {
    return 'Щоб повернути, встановіть знову з репозиторію $name';
  }

  @override
  String extRemoveBody(String name) {
    return 'Закладки з розширення $name залишаться. Усе, що ви в ньому налаштували, зокрема паролі, зберігатиметься на цьому пристрої, доки ви це не видалите.';
  }

  @override
  String get extForget => 'Видалити налаштування';

  @override
  String extForgetTitle(String name) {
    return 'Видалити налаштування розширення $name?';
  }

  @override
  String get extForgetBody =>
      'Усе, що це розширення зберегло на пристрої, буде видалено, зокрема паролі. Якщо встановити його знову, воно почне з нуля.';

  @override
  String extForgotten(String name) {
    return 'Видалено налаштування розширення $name';
  }

  @override
  String extToastInstalled(String name) {
    return 'Встановлено: $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'Оновлено: $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Не вдалося встановити: $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Не вдалося оновити: $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Не вдалося видалити: $name';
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
          'Буде видалено репозиторій і $countString провайдера, встановленого з нього.',
      many:
          'Буде видалено репозиторій і $countString провайдерів, встановлених із нього.',
      few:
          'Буде видалено репозиторій і $countString провайдерів, встановлених із нього.',
      one:
          'Буде видалено репозиторій і $countString провайдера, встановленого з нього.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Буде видалено репозиторій.';

  @override
  String get extRemoveRepoNothing => 'З нього нічого не встановлено.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString провайдера залишаться й отримуватимуть оновлення з репозиторію $name.',
      many:
          '$countString провайдерів залишаться й отримуватимуть оновлення з репозиторію $name.',
      few:
          '$countString провайдери залишаться й отримуватимуть оновлення з репозиторію $name.',
      one:
          '$countString провайдер залишиться й отримуватиме оновлення з репозиторію $name.',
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
          '$countString провайдера залишаться, але більше не отримуватимуть оновлень.',
      many:
          '$countString провайдерів залишаться, але більше не отримуватимуть оновлень.',
      few:
          '$countString провайдери залишаться, але більше не отримуватимуть оновлень.',
      one:
          '$countString провайдер залишиться, але більше не отримуватиме оновлень.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'Налаштування видалених розширень, зокрема паролі, залишаться на цьому пристрої.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'Підписку на колекцію $name буде скасовано.';
  }

  @override
  String get extRemoveRepoChanged => 'Тим часом дещо змінилося.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'Буде встановлено версію $version з репозиторію $repoName, і надалі оновлення надходитимуть лише з нього.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'Усе, що видалена копія залишила на цьому пристрої, зокрема паролі, належить лише їй, і нова копія не зможе це прочитати. Встановлюйте її, лише якщо довіряєте репозиторію $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Відтворює торренти через ваш debrid-сервіс за прямими посиланнями.';

  @override
  String get debridNotPremium => 'Обліковий запис без преміуму';

  @override
  String debridCodeRefused(String service) {
    return '$service більше не приймає код';
  }

  @override
  String get debridCodeUnread => 'Збережений код зараз неможливо прочитати';

  @override
  String get debridStoreUnread => 'Захищене сховище зараз неможливо прочитати';

  @override
  String get debridService => 'Сервіс';

  @override
  String get debridCode => 'Код';

  @override
  String get debridShowCode => 'Показати код';

  @override
  String debridCodeFrom(String page) {
    return 'Скопіюйте його з $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Введіть код із $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Введіть код із $service. Збережений зараз неможливо прочитати.';
  }

  @override
  String get debridCodeSaved => 'Код збережено.';

  @override
  String get debridReplace => 'Замінити';

  @override
  String debridCodeWrong(String service) {
    return '$service повідомляє, що код неправильний. Скопіюйте його ще раз зі сторінки облікового запису.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service надто довго не відповідає.';
  }

  @override
  String get debridOffline => 'Схоже, ви не в мережі.';

  @override
  String debridTrouble(String service) {
    return '$service зараз має проблеми.';
  }

  @override
  String debridTooMany(String service) {
    return '$service отримує забагато запитів. Зачекайте хвилину.';
  }

  @override
  String debridBlocked(String service) {
    return '$service відмовляє цій мережі. Причиною може бути VPN або ваш інтернет-провайдер.';
  }

  @override
  String debridLocked(String service) {
    return '$service: цей обліковий запис заблоковано.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service повідомляє: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return 'SkyStream не може прочитати відповідь $service. Спробуйте пізніше.';
  }

  @override
  String get debridNotSaved =>
      'Не вдалося зберегти код. Можливо, диск заповнено?';

  @override
  String get debridNotDeleted =>
      'Не вдалося видалити код. Можливо, диск заповнено?';

  @override
  String get debridCodeUnreadNote =>
      'Збережений код зараз неможливо прочитати. Поки це так, debrid вимкнено.';

  @override
  String get debridStoreUnreadNote =>
      'Захищене сховище зараз неможливо прочитати. Поки це так, збережений у ньому код не діє.';

  @override
  String get debridDisconnectBody =>
      'Збережений код буде видалено. Щоб підключитися знову, його доведеться ввести ще раз.';

  @override
  String get libraryReasonDebridSignIn => 'Увійдіть у свій debrid-сервіс';

  @override
  String get libraryReasonDebridAccount => 'Ліміт debrid-сервісу вичерпано';

  @override
  String get libraryReasonDebridFetch => 'Debrid-сервіс не зміг отримати файл';

  @override
  String get libraryDebridFetches => 'Debrid-сервіс отримує файл';

  @override
  String get libraryNoticeOpen => 'Відкрийте SkyStream, щоб продовжити.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString завантаження',
      many: '$countString завантажень',
      few: '$countString завантаження',
      one: '$countString завантаження',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count завантаження завершено',
      many: '$count завантажень завершено',
      few: '$count завантаження завершено',
      one: '$count завантаження завершено',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count завантаження зупинено',
      many: '$count завантажень зупинено',
      few: '$count завантаження зупинено',
      one: '$count завантаження зупинено',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'Очікування, доки звільниться оперативна пам\'ять';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Встановити всі ($countString)';
  }

  @override
  String get extAllInstalled => 'Усе встановлено';

  @override
  String get extStop => 'Стоп';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Встановлення: $atString з $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'помилок: $countString';
  }

  @override
  String get extInstallStopped => 'Зупинено';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'з іншого репозиторію: $countString',
      many: 'з іншого репозиторію: $countString',
      few: 'з іншого репозиторію: $countString',
      one: 'з іншого репозиторію: $countString',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Встановлено з репозиторію $name';
  }

  @override
  String get extStopFollowing => 'Відписатися';

  @override
  String extStopFollowingAsk(String name) {
    return 'Відписатися від колекції $name?';
  }

  @override
  String get extStopFollowingBody =>
      'Репозиторії з цієї колекції залишаться разом зі своїми розширеннями. Нові з її списку більше не додаватимуться.';

  @override
  String get extCollectionBrought => 'Репозиторії з цієї колекції';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Бракує ще $count репозиторію зі списку.',
      many: 'Бракує ще $count репозиторіїв зі списку.',
      few: 'Бракує ще $count репозиторіїв зі списку.',
      one: 'Бракує ще $count репозиторію зі списку.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone =>
      'Жодного репозиторію з цієї колекції тут немає.';

  @override
  String get extAddHelp => 'Вставте адресу або введіть код.';

  @override
  String get extAddField => 'Адреса або код репозиторію';

  @override
  String get extAddPaste => 'Вставити';

  @override
  String get extAddNothingToPaste => 'Немає тексту, щоб вставити';

  @override
  String get extAddAdd => 'Додати';

  @override
  String get extAddAdding => 'Додавання…';

  @override
  String extAddReading(int done, int total) {
    return 'Репозиторій $done/$total…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Відкрити «$page»';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'Додано: $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'Додано: $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Додано $count репозиторію з колекції $name',
      many: 'Додано $count репозиторіїв із колекції $name',
      few: 'Додано $count репозиторії з колекції $name',
      one: 'Додано $count репозиторій із колекції $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return 'Додано не всі репозиторії з колекції $name: $count з $total';
  }

  @override
  String extAddAlready(String name) {
    return 'Уже додано · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Налаштування, потрібна увага';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Оновлено: $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Оновлено: $first і $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Оновлено $count провайдера',
      many: 'Оновлено $count провайдерів',
      few: 'Оновлено $count провайдерів',
      one: 'Оновлено $count провайдера',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Новий провайдер: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Нові провайдери: $first і $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count нового провайдера',
      many: '$count нових провайдерів',
      few: '$count нові провайдери',
      one: '$count новий провайдер',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Оновлено $count розширення',
      many: 'Оновлено $count розширень',
      few: 'Оновлено $count розширення',
      one: 'Оновлено $count розширення',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Нове розширення: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Нові розширення: $first і $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count нового розширення',
      many: '$count нових розширень',
      few: '$count нові розширення',
      one: '$count нове розширення',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Невідомо, для якого репозиторію збережено налаштування цього розширення, тому нова копія може прочитати їх, зокрема паролі. Встановлюйте її, лише якщо довіряєте репозиторію $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Усе, що ви налаштували в цьому розширенні, зокрема паролі, призначалося для копії з репозиторію $repoName, тому нова копія це отримає. Встановлюйте її, лише якщо довіряєте цьому репозиторію.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Усе, що ви налаштували в цьому розширенні, зокрема паролі, зберігається для копії з репозиторію $source. Нова копія не може це прочитати. Встановлюйте її, лише якщо довіряєте репозиторію $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Усе, що ви налаштували в цьому розширенні, зокрема паролі, залишиться з теперішньою копією. Нова копія отримає те, що ви налаштували раніше для копії з репозиторію $repoName. Встановлюйте її, лише якщо довіряєте цьому репозиторію.';
  }

  @override
  String extKeptFrom(String source) {
    return 'Налаштування для репозиторію $source збережено. Ця копія не може їх прочитати.';
  }

  @override
  String get extKeptOld =>
      'Раніші налаштування збережено, але невідомо, для якого вони репозиторію. Ця копія не може їх прочитати.';

  @override
  String get extKeptUse => 'Використати їх тут';

  @override
  String extKeptUseFrom(String source) {
    return 'Використати налаштування для $source';
  }

  @override
  String get extKeptUseOld => 'Використати раніші налаштування';

  @override
  String extKeptTitle(String name) {
    return 'Використати тут ці налаштування розширення $name?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Тоді ця копія розширення $name зможе прочитати те, що ви налаштували для репозиторію $source, зокрема паролі, а налаштоване в цій копії буде видалено. Робіть це, лише якщо довіряєте репозиторію $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Невідомо, для якого репозиторію ці налаштування. Якщо їх використати, ця копія розширення $name зможе прочитати їх, зокрема паролі, а налаштоване в цій копії буде видалено. Робіть це, лише якщо довіряєте репозиторію $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name тепер використовує їх';
  }

  @override
  String get titleChannelDetails => 'Про канал';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Тепер $quality. $better заважко для цього пристрою.';
  }

  @override
  String get titleDownloadByDebrid => 'Файл отримає ваш debrid-сервіс';

  @override
  String get titleDownloadAllByDebrid => 'Ці серії отримає ваш debrid-сервіс';

  @override
  String titleDebridRefused(String service) {
    return '$service відхиляє код';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Введіть його знову: $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Тепер оновлення надає $name';
  }

  @override
  String get extAboutProvider => 'Про цього провайдера';

  @override
  String extHubPaused(String system) {
    return '$system вимкнено · оновлення чекають';
  }

  @override
  String get extNuvioSwitch => 'Скрейпери Nuvio';

  @override
  String get extNuvioOn =>
      'Шукають джерела фільмів і серіалів поряд з іншими вашими розширеннями.';

  @override
  String get extNuvioOff =>
      'Вимкнено: скрейпери не шукають джерел. Нічого не видалено.';

  @override
  String get extLeftForgetOne => 'Видалити налаштування';

  @override
  String get extLeftForget => 'Видалити налаштування';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Залишилися налаштування $countString провайдера',
      many: 'Залишилися налаштування $countString провайдерів',
      few: 'Залишилися налаштування $countString провайдерів',
      one: 'Залишилися налаштування $countString провайдера',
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
      other: 'залишилися налаштування: $countString',
      many: 'залишилися налаштування: $countString',
      few: 'залишилися налаштування: $countString',
      one: 'залишилися налаштування: $countString',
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
      other: 'Видалити налаштування $countString провайдера?',
      many: 'Видалити налаштування $countString провайдерів?',
      few: 'Видалити налаштування $countString провайдерів?',
      one: 'Видалити налаштування $countString провайдера?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody =>
      'Паролі теж буде видалено. Цю дію не можна скасувати.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Видалено налаштування $countString провайдера',
      many: 'Видалено налаштування $countString провайдерів',
      few: 'Видалено налаштування $countString провайдерів',
      one: 'Видалено налаштування $countString провайдера',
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
      other: 'Не вдалося видалити налаштування $countString провайдера',
      many: 'Не вдалося видалити налаштування $countString провайдерів',
      few: 'Не вдалося видалити налаштування $countString провайдерів',
      one: 'Не вдалося видалити налаштування $countString провайдера',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Налаштувань для видалення вже немає';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Оновлення $countString розширення…',
      many: 'Оновлення $countString розширень…',
      few: 'Оновлення $countString розширень…',
      one: 'Оновлення $countString розширення…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Офлайн · встановлене працює';

  @override
  String get extHubAutomaticExtensions => 'Автооновлення';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString розширення',
      many: '$countString розширень',
      few: '$countString розширення',
      one: '$countString розширення',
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
      other: 'Пошук серед $countString розширення',
      many: 'Пошук серед $countString розширень',
      few: 'Пошук серед $countString розширень',
      one: 'Пошук серед $countString розширення',
      zero: 'Пошук розширень',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Немає розширень за запитом «$query»';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Ще нічого не встановлено. Відкрийте репозиторій нижче, щоб встановити розширення.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Додайте репозиторій, щоб отримати розширення';

  @override
  String get extFirstRunExtensionsBody =>
      'У репозиторіях є розширення, які можна встановити. Вставте адресу або введіть код.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Буде видалено репозиторій і $countString розширення, встановлені з нього.',
      many:
          'Буде видалено репозиторій і $countString розширень, встановлених із нього.',
      few:
          'Буде видалено репозиторій і $countString розширення, встановлені з нього.',
      one:
          'Буде видалено репозиторій і $countString розширення, встановлене з нього.',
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
          '$countString розширення залишаться, але більше не отримуватимуть оновлень.',
      many:
          '$countString розширень залишаться, але більше не отримуватимуть оновлень.',
      few:
          '$countString розширення залишаться, але більше не отримуватимуть оновлень.',
      one:
          '$countString розширення залишиться, але більше не отримуватиме оновлень.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'Про це розширення';

  @override
  String get extAboutScraper => 'Про цей скрейпер';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Закладки з розширення $name залишаться.';
  }

  @override
  String get extAddHelpLink =>
      'Вставте адресу чи посилання cloudstreamrepo:// або введіть код.';

  @override
  String get extAddsRepositories => 'Додає репозиторії';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names та ще $countString';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'Версія $version готова. Її буде встановлено, коли ви ввімкнете $system.';
  }

  @override
  String extAddedBy(String name) {
    return 'Додано розширенням $name';
  }

  @override
  String extOpenSite(String host) {
    return 'Відкрити $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Підтримка ($countString)';
  }

  @override
  String get extWindowOpening => 'Відкриття налаштувань…';

  @override
  String get extWindowOpeningMessages => 'Відкриття повідомлень…';

  @override
  String get extWindowNone => 'Вікна налаштувань більше немає';

  @override
  String get extWindowNoMessages => 'Повідомлень більше немає';

  @override
  String get extWindowNotOpened => 'Не вдалося відкрити вікно';

  @override
  String get extWindowApplying => 'Застосування налаштувань…';

  @override
  String get extWindowApplied => 'Налаштування застосовано';

  @override
  String get extWindowNotApplied => 'Збережено, але тепер не завантажується';

  @override
  String get extWindowStopped => 'Вікно перестало працювати';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Цей пристрій має мало оперативної пам\'яті й використовує лише одне';

  @override
  String get extFormPassword => 'Пароль збережено';

  @override
  String get extFormPasswordShut =>
      'Пароль збережено, але зараз його неможливо прочитати';

  @override
  String get extFormPasswordLost =>
      'Збережений пароль більше неможливо прочитати';

  @override
  String get extFormPasswordReplace => 'Замінити';

  @override
  String get extFormPasswordRemove => 'Видалити';

  @override
  String get extFormPasswordGoes => 'Буде видалено після збереження';

  @override
  String get extFormPasswordEmpty =>
      'Залиште поле порожнім, щоб не змінювати збережений пароль.';

  @override
  String get extFormNoNumber => 'Це не число';

  @override
  String get extFormNotChosen => 'Не обрано';

  @override
  String get extFormDefaults => 'Повернути початкові значення';

  @override
  String get extFormShut =>
      'Збережений пароль зараз неможливо прочитати, бо захищене сховище пристрою не відповідає. Поки це так, цей скрейпер не працює.';

  @override
  String get extFormLost =>
      'Деякі збережені налаштування на цьому пристрої вже неможливо прочитати. Цей скрейпер не працюватиме, доки ви не введете їх знову та не збережете.';

  @override
  String get extFormKeyShut =>
      'Не вдалося зберегти: захищене сховище пристрою не відповідає. Ваші зміни досі тут. Спробуйте ще раз або оберіть «Усе одно зберегти»: тоді доведеться знову ввести всі інші паролі, збережені для скрейперів.';

  @override
  String get extFormUnread =>
      'Збережені налаштування зараз неможливо прочитати. Вони нікуди не зникнуть.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. Збережені налаштування залишаються.';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString скрейпера',
      many: '$countString скрейперів',
      few: '$countString скрейпери',
      one: '$countString скрейпер',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'увімкнено: $countString';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'видалено: $countString';
  }

  @override
  String get extNotCheckedNow => 'не перевірено';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Пошук серед $countString скрейпера',
      many: 'Пошук серед $countString скрейперів',
      few: 'Пошук серед $countString скрейперів',
      one: 'Пошук серед $countString скрейпера',
      zero: 'Пошук скрейперів',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Немає скрейперів за запитом «$query»';
  }

  @override
  String get extNothingOn =>
      'Жодного скрейпера не ввімкнено. Відкрийте репозиторій нижче, щоб увімкнути потрібні.';

  @override
  String get extFirstRunScrapersTitle =>
      'Додайте репозиторій, щоб отримати скрейпери';

  @override
  String get extFirstRunScrapersBody =>
      'У репозиторіях є скрейпери, які можна ввімкнути. Вставте адресу одного з них.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Оновлення $countString скрейпера…',
      many: 'Оновлення $countString скрейперів…',
      few: 'Оновлення $countString скрейперів…',
      one: 'Оновлення $countString скрейпера…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Офлайн · скрейпери без змін';

  @override
  String get extHubAutomaticScrapers => 'Автооновлення';

  @override
  String get extTest => 'Тест';

  @override
  String get extTesting => 'Триває тест…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString джерела',
      many: '$countString джерел',
      few: '$countString джерела',
      one: '$countString джерело',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'до ${height}p';
  }

  @override
  String get extTestNone => 'Немає джерел для тестової назви';

  @override
  String get extTestNoneWhy =>
      'Скрейпер невеликого або регіонального сайту може просто її не мати';

  @override
  String get extTestFailed => 'Тест не вдався';

  @override
  String extTestFailedWhy(String reason) {
    return 'Тест не вдався: $reason';
  }

  @override
  String get extPasswordMissing => 'Бракує пароля';

  @override
  String get extPasswordMissingWhy =>
      'Цей пристрій не може прочитати збережений пароль. Введіть його знову в налаштуваннях скрейпера.';

  @override
  String extLeftOut(String name) {
    return 'Не може працювати разом зі скрейпером $name';
  }

  @override
  String get extLeftOutWhy =>
      'Увімкнути можна лише один із двох. Щоб використовувати цей, вимкніть інший';

  @override
  String get extBadgeOffByDefault => 'Типово вимкнено';

  @override
  String get extBadgeLimited => 'Обмежено';

  @override
  String get extBadgeNotHere => 'Тут не працює';

  @override
  String get extMarkOffByDefault =>
      'Автор залишає скрейпер вимкненим, доки ви його не ввімкнете';

  @override
  String get extMarkLimited =>
      'За словами автора, цей скрейпер знаходить мало джерел';

  @override
  String get extMarkNotHere =>
      'Скрейпер створено для інших типів пристроїв, тому тут його не можна ввімкнути';

  @override
  String get extDetailFormats => 'Формати';

  @override
  String get extTurnAllOn => 'Увімкнути всі';

  @override
  String get extTurnAllOff => 'Вимкнути всі';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Увімкнено $countString скрейпера',
      many: 'Увімкнено $countString скрейперів',
      few: 'Увімкнено $countString скрейпери',
      one: 'Увімкнено $countString скрейпер',
      zero: 'Усі вже ввімкнено',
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
      other: 'Вимкнено $countString скрейпера',
      many: 'Вимкнено $countString скрейперів',
      few: 'Вимкнено $countString скрейпери',
      one: 'Вимкнено $countString скрейпер',
      zero: 'Усі вже вимкнено',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Скрейпери буде видалено з цього пристрою разом із налаштуваннями та паролями. Налаштування, які використовує також скрейпер з іншого репозиторію, залишаться.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'У цьому репозиторії ввімкнено $countString скрейпера.',
      many: 'У цьому репозиторії ввімкнено $countString скрейперів.',
      few: 'У цьому репозиторії ввімкнено $countString скрейпери.',
      one: 'У цьому репозиторії ввімкнено $countString скрейпер.',
      zero: 'Жодного скрейпера цього репозиторію не ввімкнено.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress => 'Вставте адресу маніфесту репозиторію Nuvio.';

  @override
  String get extAddFieldAddress => 'Адреса репозиторію';

  @override
  String get libraryFolderLost =>
      'Буде збережено серед файлів SkyStream. Застосунок більше не може використовувати вашу попередню папку завантажень.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Не вдалося перенести ваші налаштування.',
      'secrets': 'Не вдалося перенести ваші дані входу.',
      'history': 'Не вдалося перенести вашу історію переглядів.',
      'library': 'Не вдалося перенести ваші закладки.',
      'downloads': 'Не вдалося перенести ваші завантаження.',
      'extensionData': 'Не вдалося перенести дані, збережені розширеннями.',
      'extensions': 'Не вдалося перенести ваші розширення.',
      'other': 'Не вдалося перенести частину вашої бібліотеки.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Спробуйте ще раз або пропустіть цю частину. Вона залишиться на цьому пристрої.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Перенесення зупинилося на налаштуваннях.',
      'secrets': 'Перенесення зупинилося на даних входу.',
      'history': 'Перенесення зупинилося на історії переглядів.',
      'library': 'Перенесення зупинилося на закладках.',
      'downloads': 'Перенесення зупинилося на завантаженнях.',
      'extensionData':
          'Перенесення зупинилося на даних, збережених розширеннями.',
      'extensions': 'Перенесення зупинилося на розширеннях.',
      'other': 'Перенесення зупинилося на частині бібліотеки.',
    });
    return '$_temp0 Спробуйте ще раз або пропустіть цю частину. Вона залишиться на цьому пристрої.';
  }

  @override
  String get migrationStoppedAgain =>
      'Спробуйте ще раз або пропустіть решту. Вона залишиться на цьому пристрої.';

  @override
  String get migrationNoRoom => 'На цьому пристрої не залишилося місця.';

  @override
  String get migrationNoRoomHint =>
      'Звільніть місце та спробуйте ще раз. Або відкрийте SkyStream зараз: наступна спроба буде під час наступного запуску.';

  @override
  String get migrationNoRoomOnly => 'Звільніть місце та спробуйте ще раз.';

  @override
  String get migrationNotRead => 'Оновлення бібліотеки не завершено.';

  @override
  String get migrationNotReadHint =>
      'Спробуйте ще раз. Або відкрийте SkyStream зараз: наступна спроба буде під час наступного запуску.';

  @override
  String get migrationTryAgain => 'Повторити';

  @override
  String get migrationContinue => 'Пропустити це';

  @override
  String get migrationContinueRest => 'Пропустити решту';

  @override
  String get migrationNotNow => 'Не зараз';

  @override
  String get importNewsTitle => 'Не все перенесено зі старої версії';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Налаштування',
      'secrets': 'Дані входу',
      'history': 'Історія переглядів',
      'library': 'Закладки',
      'downloads': 'Завантаження',
      'extensionData': 'Дані, збережені розширеннями',
      'extensions': 'Розширення',
      'other': 'Частина вашої бібліотеки',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'Дані старої версії досі на цьому пристрої. Спробуйте ще раз зараз або пізніше: $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count розширення потрібно встановити знову',
      many: '$count розширень потрібно встановити знову',
      few: '$count розширення потрібно встановити знову',
      one: '$count розширення потрібно встановити знову',
    );
    return '$_temp0 в розділі «$settings».';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Якщо раніше ви користувалися сервісами обліку переглядів, увійдіть у них знову: $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Ваші розширення не мають сторінки для головної. Шукайте фільми й серіали в розділах «Дослідити» та «Пошук».';

  @override
  String get extAddonsTitle => 'Ваші доповнення';

  @override
  String get extAddonsOrder =>
      'Запити йдуть у цьому порядку. Деталі про фільм чи серіал надає перше доповнення, яке їх має.';

  @override
  String get extAddonsNone =>
      'Доповнень поки немає. Додайте доповнення за адресою або оберіть його нижче.';

  @override
  String get extAddonLink => 'Посилання на доповнення';

  @override
  String get extAddonHelp =>
      'Вставте адресу доповнення або його посилання stremio://. Якщо доповнення налаштовується на сайті, налаштуйте його там і скопіюйте посилання з кнопки Install.';

  @override
  String get extAddonCatalogs => 'Каталоги';

  @override
  String extAddonAnswered(String when) {
    return 'Відповідь отримано $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Немає відповіді ($when): $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Не налаштовано';

  @override
  String get extAddonOffHelps =>
      'Вимкнено. Досі надає деталі й пошук іншим доповненням.';

  @override
  String get extAddonSetUp => 'Налаштувати';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Налаштувати: $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Налаштуйте на телефоні чи комп\'ютері за адресою $host, а потім додайте отримане посилання.';
  }

  @override
  String get extAddonConfigure => 'Налаштувати в браузері';

  @override
  String get extAddonAgain => 'Додати знову';

  @override
  String extAddonAgainNamed(String name) {
    return 'Додати знову: $name';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Пріоритет $place з $count';
  }

  @override
  String get extAddonMoveUp => 'Перемістити вгору';

  @override
  String get extAddonMoveDown => 'Перемістити вниз';

  @override
  String get extAddonCheck => 'Перевірити це доповнення';

  @override
  String get extAddonHelps => 'Допомагати іншим доповненням';

  @override
  String get extAddonHelpsLine =>
      'Надає деталі й пошук, коли інші доповнення їх не мають. Без цього деякі фільми й серіали не відкриються.';

  @override
  String get extAddonRemoveBody =>
      'Каталоги та джерела цього доповнення зникнуть. Закладки з нього залишаться й відкриватимуться, якщо ці назви має інше доповнення.';

  @override
  String get extAddonRemoveHelps =>
      'Доповнення й далі надаватиме деталі та пошук іншим доповненням.';

  @override
  String extAddonReplaced(String name) {
    return 'Оновлено: $name. Нові параметри замінили старі.';
  }

  @override
  String get extAddonServer => 'Сервер';

  @override
  String get extAddonGives => 'Що надає';

  @override
  String get extAddonAbout => 'Про це доповнення';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Пошук серед $count доповнення',
      many: 'Пошук серед $count доповнень',
      few: 'Пошук серед $count доповнень',
      one: 'Пошук серед $count доповнення',
      zero: 'Пошук доповнень',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Немає доповнень за запитом «$query»';
  }

  @override
  String get extAboutCinemeta =>
      'Власні списки фільмів і серіалів Stremio з деталями';

  @override
  String get extAboutOpenSubtitles => 'Субтитри багатьма мовами';

  @override
  String get extDiscoverTitle => 'Список Stremio';

  @override
  String extDiscoverFailed(String reason) {
    return 'Не вдалося завантажити список Stremio: $reason';
  }

  @override
  String get extDiscoverEmpty => 'Список Stremio зараз порожній.';

  @override
  String get extDiscoverOffline =>
      'Ви не в мережі. Спробуйте ще раз, коли з\'явиться з\'єднання.';

  @override
  String get extDiscoverUnread =>
      'Не вдалося прочитати список Stremio. Спробуйте пізніше.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Доповнення $done/$total: перевірка…',
      many: 'Доповнення $done/$total: перевірка…',
      few: 'Доповнення $done/$total: перевірка…',
      one: 'Доповнення $done/$total: перевірка…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Офлайн · потрібне з\'єднання';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не вдалося перевірити $count доповнення',
      many: 'Не вдалося перевірити $count доповнень',
      few: 'Не вдалося перевірити $count доповнення',
      one: 'Не вдалося перевірити $count доповнення',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Автооновлення';

  @override
  String get extUpdateWebView => 'Оновити WebView';

  @override
  String get libraryAllDownloads => 'Усі завантаження';

  @override
  String extHomeShows(String name) {
    return 'На головній тепер $name';
  }

  @override
  String get extAddonOnExplore => 'Його каталоги — у розділі «Дослідити»';

  @override
  String get extensionPageAsks => 'Вебсторінка';

  @override
  String get extListInstalled => 'Усе, що встановлено';

  @override
  String get extReposInUse => 'Використовуються';

  @override
  String get extReposMore => 'Інші репозиторії';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Пошук серед $countString репозиторію',
      many: 'Пошук серед $countString репозиторіїв',
      few: 'Пошук серед $countString репозиторіїв',
      one: 'Пошук серед $countString репозиторію',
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

    return 'Встановлено: $countString з $totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Увімкнено: $countString з $totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service не приймає ваш ключ. Введіть його знову: $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service не приймає ваше ім\'я або пароль. Введіть їх знову: $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Підписки на списки';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Тепер $quality. Для $better з\'єднання надто повільне.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Тепер джерело $source. Джерело $before завантажувалося надто повільно.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Це джерело завантажується надто повільно. Інші: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Дивитися на пристрої $name';
  }

  @override
  String playOnSent(String name) {
    return 'Надіслано на пристрій $name';
  }

  @override
  String playOnNotReached(String name) {
    return 'Пристрій $name не відповідає. Відкрийте на ньому SkyStream; обидва пристрої мають бути в одній мережі Wi-Fi.';
  }

  @override
  String playOnRefused(String name) {
    return 'Не вдалося відкрити цю назву на пристрої $name.';
  }

  @override
  String get phoneRemote => 'Телефон як пульт';

  @override
  String get phoneRemoteLineHere =>
      'Керування SkyStream на цьому пристрої з телефона';

  @override
  String get phoneRemoteLinePhone =>
      'Керування SkyStream на телевізорі чи комп\'ютері';

  @override
  String get remoteAllow => 'Дозволити телефонам керувати SkyStream';

  @override
  String get remoteAllowLine => 'Через домашню мережу, без інтернету';

  @override
  String get remoteStepNetwork =>
      'Підключіть телефон до тієї самої домашньої мережі.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'На телефоні відкрийте SkyStream, потім $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Оберіть там пристрій $name і введіть цей код:';
  }

  @override
  String get remoteScan => 'Або відскануйте цей QR-код камерою телефона.';

  @override
  String get remoteQrCode => 'QR-код для підключення телефона';

  @override
  String remoteAddressHere(String address) {
    return 'Телефон не знаходить цей пристрій? Введіть на телефоні адресу: $address';
  }

  @override
  String get remoteCodeSpent => 'Неправильний код введено забагато разів.';

  @override
  String get remotePhones => 'Телефони';

  @override
  String get remotePhoneUnnamed => 'Телефон';

  @override
  String get remoteForgetPhone =>
      'Телефон не зможе керувати SkyStream на цьому пристрої, доки ви знову його не підключите.';

  @override
  String get remoteForgetDevice =>
      'З цього телефона не можна буде керувати пристроєм, доки ви знову його не підключите.';

  @override
  String get remoteNotSeen =>
      'Телефони не можуть самі знайти цей пристрій. Введіть його адресу на телефоні.';

  @override
  String get remoteNotAllowed =>
      'SkyStream не має дозволу шукати пристрої у вашій мережі. Надайте його в налаштуваннях цього пристрою, у розділі «Локальна мережа».';

  @override
  String get remoteNotOpened => 'Не вдалося ввімкнути керування з телефона.';

  @override
  String get remoteNoNetwork =>
      'Цей пристрій не підключено до домашньої мережі.';

  @override
  String get remoteWindows =>
      'Телефони не підключаються? Оберіть для цієї мережі у Windows тип «Приватна мережа». Якщо це не допоможе, адміністратор має дозволити SkyStream у брандмауері.';

  @override
  String get remoteYourDevices => 'Ваші пристрої';

  @override
  String get remoteNearby => 'У цій мережі';

  @override
  String get remoteLooking => 'Шукаємо телевізори й комп\'ютери…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'На телевізорі чи комп\'ютері відкрийте SkyStream, потім $settings › $page та ввімкніть там керування. Обидва пристрої мають бути в одній мережі Wi-Fi. Мережі, де пристрої відокремлені один від одного, наприклад у готелях, не підійдуть.';
  }

  @override
  String get remoteTypeAddress => 'Ввести адресу';

  @override
  String get remoteTypeAddressLine =>
      'Її показано на телевізорі чи комп\'ютері під кодом';

  @override
  String get remoteAddress => 'Адреса';

  @override
  String get remoteAddressWrong => 'Це не адреса в домашній мережі';

  @override
  String get remoteNobodyThere => 'SkyStream не відповідає за цією адресою';

  @override
  String remoteCodeHelp(String name) {
    return 'Введіть шість цифр з екрана пристрою $name.';
  }

  @override
  String get remoteConnect => 'Підключити';

  @override
  String remoteInvite(String name) {
    return 'Підключити цей телефон до пристрою $name?';
  }

  @override
  String get remoteInviteBody => 'Телефон зможе керувати там SkyStream.';

  @override
  String remoteInviteKnown(String name) {
    return 'Пристрій $name уже підключено. Підключайте його знову, лише якщо ви щойно відсканували код з його екрана.';
  }

  @override
  String get remoteWrongCode =>
      'Неправильний код. Подивіться на екран і введіть код ще раз.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return 'Пристрій $name зараз не показує код. Відкрийте на ньому $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return 'Пристрій $name зайнятий іншим телефоном. Спробуйте ще раз трохи пізніше.';
  }

  @override
  String remoteForgotten(String name) {
    return 'Пристрій $name більше не пам\'ятає цей телефон. Підключіть його знову.';
  }

  @override
  String remoteVersions(String name) {
    return 'Оновіть SkyStream на цьому телефоні та на пристрої $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Підключення до пристрою $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Відтворюється на пристрої $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Шукаємо «$title»…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'У ваших розширеннях немає «$title».';
  }

  @override
  String get remoteButtons => 'Кнопки';

  @override
  String get remoteKeyboard => 'Клавіатура';

  @override
  String remoteTypeOn(String name) {
    return 'Введення на пристрої $name';
  }

  @override
  String get remoteTypeHidden => 'Те, що там уже введено, тут не показано.';

  @override
  String get remoteUp => 'Вгору';

  @override
  String get remoteDown => 'Вниз';

  @override
  String get profiles => 'Профілі';

  @override
  String get profilesLine => 'У кожного своя історія та свої закладки';

  @override
  String get profilesNote =>
      'Кожен профіль має власну історію, закладки й облікові записи сервісів обліку переглядів.';

  @override
  String get profilesSwitch =>
      'Щоб змінити профіль, натисніть на картинку вгорі сторінки «Головна».';

  @override
  String get profileSwitch => 'Змінити профіль';

  @override
  String get profileWho => 'Хто дивиться?';

  @override
  String get profileAdd => 'Додати профіль';

  @override
  String get profilesEdit => 'Редагувати профілі';

  @override
  String get profileEdit => 'Редагувати профіль';

  @override
  String get profileFirst => 'Профіль 1';

  @override
  String profileLocked(String name) {
    return '$name, потрібен PIN-код';
  }

  @override
  String get profileName => 'Ім\'я';

  @override
  String get profileNameNeeded => 'Введіть ім\'я';

  @override
  String profileNameLong(int count) {
    return 'Не більше $count символів';
  }

  @override
  String profilesFull(int count) {
    return 'На цьому пристрої може бути не більше $count профілів';
  }

  @override
  String get profilePin => 'PIN-код';

  @override
  String get profilePinAsked => 'Потрібен, щоб відкрити цей профіль';

  @override
  String get profilePinChange => 'Змінити PIN-код';

  @override
  String profilePinOf(String name) {
    return 'PIN-код профілю $name';
  }

  @override
  String get profilePinChoose => 'Придумайте PIN-код';

  @override
  String get profilePinAgain => 'Введіть його ще раз';

  @override
  String get profilePinDiffers =>
      'PIN-коди не збігаються. Придумайте PIN-код заново.';

  @override
  String get profilePinNote => 'Чотири цифри';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Неправильний PIN-код. Залишилося $count спроби',
      many: 'Неправильний PIN-код. Залишилося $count спроб',
      few: 'Неправильний PIN-код. Залишилося $count спроби',
      one: 'Неправильний PIN-код. Залишилася $count спроба',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Забагато неправильних PIN-кодів. Спробуйте знову через $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return 'Введено цифр: $count з $all';
  }

  @override
  String get profilePinDelete => 'Видалити останню цифру';

  @override
  String get profilePinForgot => 'Забули PIN-код?';

  @override
  String profileForgetTitle(String name) {
    return 'Видалити профіль $name з цього пристрою?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Очистити профіль $name на цьому пристрої?';
  }

  @override
  String get profileForgetBody =>
      'Забутий PIN-код не можна показати чи обійти. На цьому пристрої буде видалено історію профілю, його закладки, позначки про перегляд та дані входу в сервіси обліку переглядів.';

  @override
  String get profileForget => 'Видалити';

  @override
  String get profileEmpty => 'Очистити';

  @override
  String get profileDelete => 'Видалити профіль';

  @override
  String profileDeleteTitle(String name) {
    return 'Видалити профіль $name?';
  }

  @override
  String get profilesResetOthers =>
      'Решту профілів на цьому пристрої буде видалено разом з усім, що в них є.';

  @override
  String get profileDeleteBody =>
      'Буде видалено історію профілю, його закладки, позначки про перегляд та дані входу в сервіси обліку переглядів, а якщо вони синхронізуються, то й на інших ваших пристроях.';

  @override
  String get profileKeptApart => 'Зберігається окремо';

  @override
  String get profileOwnHistory => 'Історія, закладки, позначки про перегляд';

  @override
  String get profileOwnHistoryNote => 'У кожного профілю свої';

  @override
  String get profileOwnTrackers => 'Облікові записи сервісів обліку переглядів';

  @override
  String get profileShared =>
      'Розширення, завантаження й налаштування застосунку спільні для всіх на цьому пристрої.';

  @override
  String get profilePinIsALock =>
      'PIN-код не дає іншим відкрити профіль. Він нічого не шифрує.';

  @override
  String get profileFaceSmile => 'Усмішка';

  @override
  String get profileFaceLaugh => 'Сміх';

  @override
  String get profileFaceShades => 'Темні окуляри';

  @override
  String get profileFaceSurprise => 'Здивування';

  @override
  String get profileFaceSquint => 'Заплющені очі';

  @override
  String get profileFaceWink => 'Підморгування';

  @override
  String get profileFaceSleep => 'Сон';

  @override
  String get profileFaceTongue => 'Висунутий язик';

  @override
  String get backupAndSync => 'Резервна копія та синхронізація';

  @override
  String get backupAndSyncLine =>
      'Зберегти дані у файл або повернути їх із нього';

  @override
  String get backupAndSyncLineBoth => 'Ваші дані на всіх пристроях або у файлі';

  @override
  String get backup => 'Резервна копія';

  @override
  String get backupSave => 'Зберегти копію';

  @override
  String get backupSaveLine =>
      'Історія, закладки, розширення й налаштування в одному файлі';

  @override
  String get backupRestoreFrom => 'Відновити з файлу';

  @override
  String get backupRestoreFromLine => 'Спочатку ви побачите, що в ньому є';

  @override
  String get backupUndo => 'Повернути стан до останнього відновлення';

  @override
  String get backupUndoLine => 'Можна, доки SkyStream не закрито';

  @override
  String get backupProtect => 'Захистити паролем';

  @override
  String get backupOpenNote =>
      'Прочитати цей файл зможе кожен, хто його має. Тому дані входу, API-ключі, адреси доповнень і все, що зберегли розширення, до нього не потраплять.';

  @override
  String get backupSealedNote =>
      'До файлу потрапить усе, зокрема дані входу. Без пароля його ніхто не відкриє. Скинути пароль неможливо.';

  @override
  String get backupPasswordAgain => 'Пароль ще раз';

  @override
  String backupPasswordShort(int count) {
    return 'Не менше $count символів';
  }

  @override
  String get backupPasswordDiffers => 'Паролі не збігаються';

  @override
  String get backupNobody => 'Позначте хоча б один профіль';

  @override
  String get backupSaveShort =>
      'Частину даних входу або ключів не вдалося прочитати, у файлі їх немає.';

  @override
  String get backupSaved => 'Резервну копію збережено';

  @override
  String get backupSaveFailed => 'Не вдалося зберегти резервну копію';

  @override
  String backupNoneFound(String folder) {
    return 'SkyStream не бачить резервних копій у папці $folder';
  }

  @override
  String get backupOtherFile => 'Обрати інший файл';

  @override
  String get backupNoWindow =>
      'На цьому пристрої немає вікна для вибору файлу.';

  @override
  String get backupNotOne => 'Цей файл — не резервна копія SkyStream.';

  @override
  String get backupNewer =>
      'Цю резервну копію створено в новішій версії SkyStream. Спочатку оновіть застосунок.';

  @override
  String get backupDamaged => 'Ця резервна копія пошкоджена або неповна.';

  @override
  String get backupTooLarge => 'Файл завеликий для резервної копії.';

  @override
  String get backupOpenHelp =>
      'Ця резервна копія захищена. Введіть пароль, з яким її зберегли.';

  @override
  String get backupOpen => 'Відкрити резервну копію';

  @override
  String get backupWrongPassword => 'До цієї копії пароль не підходить';

  @override
  String get backupRestore => 'Відновити';

  @override
  String backupFrom(String system, String date) {
    return 'Резервна копія SkyStream: $system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'Резервна копія SkyStream, $date';
  }

  @override
  String get backupTrust =>
      'Відновлюйте лише ту копію, яку зробили самі або якій довіряєте.';

  @override
  String get backupHistory => 'Історія та позначки про перегляд';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count назви',
      many: '$count назв',
      few: '$count назви',
      one: '$count назва',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count серії',
      many: '$count серій',
      few: '$count серії',
      one: '$count серія',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count репозиторію',
      many: '$count репозиторіїв',
      few: '$count репозиторії',
      one: '$count репозиторій',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Плеєр, субтитри, мережа та інше';

  @override
  String get backupAccountsHold => 'Дані входу, паролі та API-ключі';

  @override
  String get backupAccountsNone => 'Лише в резервній копії з паролем';

  @override
  String get backupNone => 'У цій копії немає';

  @override
  String get backupHere => 'Поточні дані на цьому пристрої';

  @override
  String get backupKeep => 'Залишити й додати';

  @override
  String get backupKeepNote =>
      'Усе, що тут є, залишиться. Якщо щось є і тут, і в копії, залишиться новіше.';

  @override
  String get backupReplace => 'Замінити';

  @override
  String get backupNotWhole =>
      'Частини цього файлу немає або її не вдається прочитати. Тому дані з нього можна лише додати до того, що є тут, нічого не замінюючи.';

  @override
  String get backupReplaceNote =>
      'Усе позначене стане таким, як у резервній копії. Те, чого в копії немає, буде видалено з цього пристрою.';

  @override
  String get backupReplaceTitle => 'Замінити те, що тут є?';

  @override
  String get backupCanUndo =>
      'Доки SkyStream не закрито, можна повернути все як було.';

  @override
  String get backupRestored => 'Резервну копію відновлено';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Додано $count запису',
      many: 'Додано $count записів',
      few: 'Додано $count записи',
      one: 'Додано $count запис',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Змінено $count',
      many: 'Змінено $count',
      few: 'Змінено $count',
      one: 'Змінено $count',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Видалено $count',
      many: 'Видалено $count',
      few: 'Видалено $count',
      one: 'Видалено $count',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Усе це тут уже було.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не вдалося прочитати $count запису.',
      many: 'Не вдалося прочитати $count записів.',
      few: 'Не вдалося прочитати $count записи.',
      one: 'Не вдалося прочитати $count запис.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Додайте ці репозиторії та доповнення знову самі, їхніх адрес у файлі немає: $names';
  }

  @override
  String get backupStartsAnew =>
      'Зараз SkyStream перезапуститься, щоб відновлені дані входу запрацювали.';

  @override
  String get backupRestoreFailed =>
      'Відновлено не все. Спробуйте ще раз або поверніть стан до відновлення в розділі «Резервна копія та синхронізація».';

  @override
  String get backupUndoTitle => 'Повернути стан до останнього відновлення?';

  @override
  String get backupUndoBody =>
      'Усе, що додала або змінила резервна копія, стане таким, як було до відновлення. Ваші зміни після нього залишаться. Установлені розширення теж залишаться.';

  @override
  String get backupUndoKeepsAccounts =>
      'Дані входу залишаться такими, як зараз, бо перед відновленням вдалося прочитати не всі з них.';

  @override
  String get backupUndone => 'Стан до відновлення повернуто';

  @override
  String get collections => 'Добірки';

  @override
  String get collectionsAllBookmarks => 'Усі закладки';

  @override
  String get collectionNew => 'Нова добірка';

  @override
  String get collectionAdd => 'Додати до добірки';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count назви',
      many: '$count назв',
      few: '$count назви',
      one: '$count назва',
      zero: 'Поки немає назв',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Назва';

  @override
  String collectionNameFault(int count) {
    return 'Введіть назву добірки, не більше $count символів.';
  }

  @override
  String get collectionRename => 'Перейменувати';

  @override
  String get collectionChangeOrder => 'Змінити порядок';

  @override
  String get collectionOrderByRemote =>
      'Натисніть OK на назві, перемістіть її стрілками та знову натисніть OK.';

  @override
  String get fieldPressOk => 'Натисніть OK для введення';

  @override
  String get collectionOrderByHand =>
      'Перетягніть назви, щоб розставити їх у потрібному порядку.';

  @override
  String collectionPlace(int number, int count) {
    return '$number з $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Видалити добірку «$name»?';
  }

  @override
  String get collectionDeleteKeeps => 'Усі назви з неї залишаться в закладках.';

  @override
  String get collectionTakeOut => 'Видалити з цієї добірки';

  @override
  String collectionAdded(String name) {
    return 'Додано до добірки «$name»';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Видалено з добірки «$name»';
  }

  @override
  String get collectionEmpty =>
      'Щоб додати назву, оберіть «Додати до добірки» в її меню.';

  @override
  String get sync => 'Синхронізація';

  @override
  String get syncLine =>
      'Історія, закладки, позначки про перегляд, розширення й налаштування. Усе шифрується, перш ніж залишити цей пристрій.';

  @override
  String get syncLater =>
      'Сервер зараз недоступний. Застосунок сам спробує знову.';

  @override
  String get syncWaiting =>
      'Підключено. Відкрийте SkyStream і на іншому своєму пристрої, щоб його дані з\'явилися тут.';

  @override
  String get syncGone =>
      'Синхронізацію припинено: її завершили на іншому пристрої або цим пристроєм довго не користувалися. Усе, що є тут, залишиться. Щоб продовжити, знову ввімкніть синхронізацію або введіть код.';

  @override
  String get syncTooOld =>
      'На іншому пристрої новіша версія SkyStream. Щоб продовжити синхронізацію, оновіть застосунок на цьому пристрої.';

  @override
  String get syncStuck =>
      'Синхронізація не може тривати далі: сховище паролів заблоковано або в пам\'яті цього пристрою немає місця. Застосунок сам спробує знову.';

  @override
  String get syncHeld =>
      'Синхронізацію призупинено, бо минулого разу SkyStream не запустився належним чином. Закрийте застосунок, відкрийте його та спробуйте знову.';

  @override
  String get syncNotKept =>
      'Не вдалося зберегти ключ синхронізації на цьому пристрої. Можливо, сховище паролів заблоковано: розблокуйте його або перезавантажте пристрій, а потім спробуйте знову.';

  @override
  String get syncKeyUnprotected =>
      'Захищене сховище цього пристрою не приймає ключ синхронізації SkyStream, тому він зберігається у файлі налаштувань застосунку. Той, хто прочитає цей файл (на Mac це можуть зробити інші програми), зможе бачити та змінювати те, що спільне для ваших пристроїв.';

  @override
  String get syncYourDevices => 'Ваші пристрої';

  @override
  String syncSynced(String when) {
    return 'Синхронізовано $when';
  }

  @override
  String get syncThisDevice => 'Цей пристрій';

  @override
  String get syncPhone => 'Телефон';

  @override
  String get syncTablet => 'Планшет';

  @override
  String get syncTv => 'Телевізор';

  @override
  String get syncComputer => 'Комп\'ютер';

  @override
  String get syncAdd => 'Додати пристрій';

  @override
  String get syncAddLine => 'Показати код для сканування або введення';

  @override
  String get syncPicture => 'QR-код, поруч той самий код літерами й цифрами';

  @override
  String get syncScan => 'Відскануйте цей QR-код іншим пристроєм';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Або відкрийте там $settings › $page › $enter і введіть цей код:';
  }

  @override
  String get syncOnce => 'Спрацює один раз, протягом наступних 10 хвилин';

  @override
  String get syncRanOut => 'Термін дії цього коду минув.';

  @override
  String syncCame(String name) {
    return 'Пристрій $name підключено';
  }

  @override
  String get syncEnter => 'Ввести код';

  @override
  String get syncEnterLine => 'З пристрою, де є ваші дані';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'На пристрої, де є ваші дані, відкрийте $settings › $page › $add. Потім введіть тут код з його екрана.';
  }

  @override
  String get syncConnecting => 'Підключення… Це може тривати кілька секунд.';

  @override
  String get syncCodeShort => 'У коді 12 знаків: літери й цифри';

  @override
  String get syncCodeWrong =>
      'Цей код не працює або вже не дійсний. Кожен код спрацьовує один раз і діє 10 хвилин: отримайте новий на іншому пристрої.';

  @override
  String get syncTooMany =>
      'Забагато спроб із вашої мережі. Зачекайте годину та спробуйте знову.';

  @override
  String get syncTooManyToday =>
      'Забагато спроб із вашої мережі за сьогодні. Спробуйте знову завтра.';

  @override
  String get syncFull =>
      'На сервері зараз немає місця для нових пристроїв. Спробуйте іншого дня.';

  @override
  String get syncUnreachable =>
      'Сервер недоступний. Перевірте з\'єднання або спробуйте пізніше. Нічого не змінено.';

  @override
  String get syncAskTitle =>
      'Ділитися даними з пристроями, пов\'язаними з цим кодом?';

  @override
  String get syncAskShared =>
      'Відтепер історія, закладки, позначки про перегляд, профілі, розширення й налаштування стануть спільними для цього пристрою та пристроїв, пов\'язаних із кодом.';

  @override
  String get syncAskHistories =>
      'Історія на цьому пристрої та історія на тих пристроях об\'єднаються, і розділити їх знову буде неможливо.';

  @override
  String syncAskProfile(String name) {
    return 'Профіль $name і перший профіль на тих пристроях стануть одним профілем. Їхні історії об\'єднаються, і розділити їх знову буде неможливо.';
  }

  @override
  String get syncAskStays =>
      'Дані входу, ключі, паролі та завантаження залишаться лише на цьому пристрої.';

  @override
  String get syncAskOwn =>
      'Продовжуйте, лише якщо цей код показано на вашому власному пристрої і він зараз перед вами. Якщо код вам хтось надіслав, ця людина бачитиме, що ви дивитеся, і зможе це змінити, а її розширення потраплять на цей пристрій.';

  @override
  String get syncConnect => 'Підключити';

  @override
  String get syncJoined =>
      'Підключено. Дані з інших ваших пристроїв завантажуються у фоновому режимі.';

  @override
  String get syncAlready => 'Цей пристрій уже синхронізується';

  @override
  String syncAlreadyLine(String sync) {
    return 'Щоб підключити його до інших пристроїв, спочатку вимкніть тут функцію «$sync».';
  }

  @override
  String get syncOffTitle => 'Вимкнути синхронізацію?';

  @override
  String get syncOffLine =>
      'Усе, що є на цьому пристрої, залишиться тут, а інші пристрої продовжать синхронізацію без нього. Або можна завершити її на всіх пристроях: тоді все, що зберігається на сервері, буде видалено.';

  @override
  String get syncOffHere => 'Лише тут';

  @override
  String get syncOffAll => 'На всіх пристроях';

  @override
  String get syncAddons => 'Потрібно додати вручну';

  @override
  String syncAddonsBody(String page, String names) {
    return 'Їхні адреси можуть містити особистий ключ, тому вони не синхронізуються. Додайте їх на сторінці «$page»: $names';
  }

  @override
  String get backupOthersToo =>
      'Те саме зміниться й на інших ваших пристроях, які синхронізуються з цим.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Щоб перенести дані на інший пристрій, простіше ввімкнути функцію «$sync»: файл для цього не потрібен.';
  }

  @override
  String get settingsResetEndsSync =>
      'Синхронізація припиниться на цьому пристрої. На інших ваших пристроях усі дані залишаться.';

  @override
  String get backupUndoConfirm => 'Повернути стан';

  @override
  String get discordStatus => 'Статус у Discord';

  @override
  String get discordStatusLine => 'Показує друзям у Discord, що ви дивитеся';

  @override
  String get forYou => 'Для вас';

  @override
  String get forYouLine =>
      'Добірка на головній за вашими переглядами та закладками';

  @override
  String get notInterested => 'Не цікавить';

  @override
  String accountPageHelpOpen(String service) {
    return 'Відкрийте сторінку $service і надайте там доступ SkyStream.';
  }

  @override
  String get accountPageHelpTv =>
      'Відскануйте QR-код телефоном або відкрийте адресу на будь-якому пристрої. Потім надайте там доступ SkyStream.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Браузер не відкрився. Відкрийте $address на будь-якому пристрої.';
  }

  @override
  String get accountTmdbKeeps =>
      'Ваш список для перегляду і оцінки залишаться в TMDB.';

  @override
  String get tmdbWatchlist => 'Список для перегляду TMDB';

  @override
  String get tmdbWatchlistAdd => 'Додати до списку для перегляду TMDB';

  @override
  String get tmdbWatchlistRemove => 'Видалити зі списку для перегляду TMDB';

  @override
  String get tmdbWatchlistEmpty =>
      'Щоб додати назву, оберіть «Додати до списку для перегляду TMDB» в її меню.';

  @override
  String get tmdbRate => 'Оцінити в TMDB';

  @override
  String get tmdbRatingRemove => 'Видалити оцінку';

  @override
  String get tmdbRatingRemoved => 'Оцінку видалено';

  @override
  String tmdbStars(int count) {
    return '$count з 10 зірок';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Тепер усе на місці';

  @override
  String get importNewsNotThisTime => 'Цього разу теж не вдалося';

  @override
  String get importNewsStartsAnew =>
      'Зараз SkyStream перезапуститься, щоб показати перенесене.';

  @override
  String get titleOfflineSaved => 'Офлайн · показано ваші завантаження';

  @override
  String get server => 'Сервер';

  @override
  String get serverLineOurs =>
      'Синхронізація та спільні перегляди йдуть через сервер SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'Синхронізація та спільні перегляди йдуть через $server';
  }

  @override
  String get serverLineNone =>
      'Для синхронізації та спільних переглядів: власний сервер';

  @override
  String get serverHelp =>
      'SkyStream шифрує все, перш ніж воно залишить цей пристрій. Якщо ви не хочете користуватися сервером SkyStream, можна безкоштовно запустити власний.';

  @override
  String get serverGuide => 'Як його запустити';

  @override
  String get serverUse => 'Використовувати цей сервер';

  @override
  String get serverUseOurs => 'Використовувати сервер SkyStream';

  @override
  String get serverWantsHttps =>
      'За межами домашньої мережі адреса має починатися з https://.';

  @override
  String get serverNotReached =>
      'Сервер не відповідає. Перевірте адресу та з\'єднання.';

  @override
  String get serverOther =>
      'За цією адресою щось є, але це не сервер для SkyStream.';

  @override
  String get serverUnready =>
      'Цей сервер налаштовано не повністю, або він застарий. Запустіть його встановлення на комп\'ютері ще раз.';

  @override
  String get serverMoveTitle =>
      'Вийти з теперішньої синхронізації цього пристрою?';

  @override
  String get serverMoveBody =>
      'Цей пристрій почне нову синхронізацію через інший сервер. Усе, що є на цьому пристрої, залишиться. Інші ваші пристрої продовжать синхронізацію разом без нього. Потім додайте їх до нової синхронізації.';

  @override
  String syncAskServer(String server) {
    return 'Синхронізація інших пристроїв іде через сервер $server, а не через сервер SkyStream. Цей пристрій тоді теж користуватиметься тим сервером, зокрема й для спільних переглядів.';
  }

  @override
  String get syncAskServerOurs =>
      'Синхронізація інших пристроїв іде через сервер SkyStream. Цей пристрій тоді знову користуватиметься ним, зокрема й для спільних переглядів.';

  @override
  String syncOtherServer(String server) {
    return 'Якщо ваш інший пристрій користується іншим сервером, спочатку виберіть тут той самий у пункті «$server».';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Якщо вводите код вручну, спочатку вкажіть там у пункті «$row» цей сервер: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Підключитися до $server?';
  }

  @override
  String get partyAskBody =>
      'Цей спільний перегляд не на сервері SkyStream, а на сервері, який хтось підтримує самостійно. Його власник бачить вашу інтернет-адресу та коли ви берете участь, але не бачить назв, імен і повідомлень. Продовжуйте, лише якщо знаєте, хто вас запросив.';

  @override
  String partyOn(String server) {
    return 'Цей спільний перегляд на сервері $server.';
  }

  @override
  String get partyInviteLine =>
      'Надішліть іншим запрошення або дайте їм відсканувати зображення. Самого коду недостатньо.';

  @override
  String get partyInviteCopy => 'Копіювати запрошення';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Давай подивимося «$title» разом у SkyStream. Відкрий це посилання або відкрий Налаштування в SkyStream, обери «Приєднатися за кодом» і встав його туди: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Якщо перегляд на власному сервері, вставте сюди все запрошення.';

  @override
  String get partyTryOurs => 'Шукати на сервері SkyStream';

  @override
  String get titleDownloadOnMobileData =>
      'Ви користуєтеся мобільним інтернетом.';
}
