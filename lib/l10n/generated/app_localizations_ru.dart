// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Русский';

  @override
  String get home => 'Главная';

  @override
  String get search => 'Поиск';

  @override
  String get explore => 'Обзор';

  @override
  String get exploreAnime => 'Обзор аниме';

  @override
  String get library => 'Библиотека';

  @override
  String get settings => 'Настройки';

  @override
  String get extensions => 'Расширения';

  @override
  String get retry => 'Повторить';

  @override
  String get factoryReset => 'Полный сброс';

  @override
  String get startupError => 'Ошибка запуска';

  @override
  String get general => 'Общие';

  @override
  String get recordWatchHistory => 'Записывать историю просмотров';

  @override
  String get fullScreenMode => 'На весь экран';

  @override
  String get defaultHomeScreen => 'Главный экран по умолчанию';

  @override
  String get player => 'Плеер';

  @override
  String get defaultPlayer => 'Плеер по умолчанию';

  @override
  String get leftGesture => 'Левый жест';

  @override
  String get rightGesture => 'Правый жест';

  @override
  String get doubleTapToSeek => 'Двойное касание для перемотки';

  @override
  String get swipeToSeek => 'Свайп для перемотки';

  @override
  String get seekDuration => 'Длительность перемотки';

  @override
  String get defaultResizeMode => 'Режим масштабирования по умолчанию';

  @override
  String get hardwareDecoding => 'Аппаратное декодирование';

  @override
  String get network => 'Сеть';

  @override
  String get dnsOverHttps => 'DNS через HTTPS';

  @override
  String get dohProvider => 'Провайдер DoH';

  @override
  String get githubProxy => 'Прокси GitHub';

  @override
  String get githubProxySubtitle =>
      'Направлять загрузку расширений через jsDelivr, чтобы обойти блокировки провайдера.';

  @override
  String get manageExtensions => 'Управление расширениями';

  @override
  String get resetDataKeepExtensions => 'Сброс данных (сохранить расширения)';

  @override
  String get developer => 'Разработчик';

  @override
  String get developerOptions => 'Параметры разработчика';

  @override
  String get about => 'О приложении';

  @override
  String get version => 'Версия';

  @override
  String get openSourceLicences => 'Лицензии открытого ПО';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream — свободное ПО под лицензией GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 Участники проекта SkyStream.\nSkyStream — свободное программное обеспечение: вы можете распространять и изменять его на условиях GNU General Public License версии 3. Оно поставляется БЕЗ КАКИХ-ЛИБО ГАРАНТИЙ. Исходный код: github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Включено';

  @override
  String get disabled => 'Выключено';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Присоединяйтесь к нашему серверу';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Присоединяйтесь к нашему каналу';

  @override
  String developedBy(String name) {
    return 'Разработано $name';
  }

  @override
  String get system => 'Система';

  @override
  String get dark => 'Темная';

  @override
  String get light => 'Светлая';

  @override
  String get later => 'Позже';

  @override
  String get updateNow => 'Обновить сейчас';

  @override
  String get save => 'Сохранить';

  @override
  String get cancel => 'Отмена';

  @override
  String get close => 'Закрыть';

  @override
  String get delete => 'Удалить';

  @override
  String get viewDetails => 'Подробнее';

  @override
  String get clearAll => 'Очистить все';

  @override
  String get all => 'Все';

  @override
  String get none => 'Ничего';

  @override
  String get confirmDownload => 'Подтверждение скачивания';

  @override
  String get downloadNow => 'Скачать сейчас';

  @override
  String get downloadUnavailable => 'Недоступно';

  @override
  String get selectAnotherSource => 'Выбрать другой';

  @override
  String get watchHistoryCleared => 'История просмотров очищена';

  @override
  String get downloadingUpdate => 'Загрузка обновления…';

  @override
  String updateAvailableTag(String tag) {
    return 'Доступно обновление: $tag';
  }

  @override
  String get selectProviderToStart =>
      'Выберите провайдера, чтобы начать просмотр';

  @override
  String get continueWatching => 'Продолжить просмотр';

  @override
  String get noInternetConnection => 'Нет подключения к интернету';

  @override
  String get goToDownloads => 'Перейти к загрузкам';

  @override
  String get selectProvider => 'Выберите провайдера';

  @override
  String get searchHint => 'Поиск фильмов, сериалов…';

  @override
  String get recentSearches => 'Недавние запросы';

  @override
  String removeFromSearchHistory(String query) {
    return 'Удалить «$query» из истории поиска';
  }

  @override
  String get noResultsFound => 'Ничего не найдено.';

  @override
  String get popularMovies => 'Популярные фильмы';

  @override
  String get popularTVShows => 'Популярные сериалы';

  @override
  String get newMovies => 'Новые фильмы';

  @override
  String get newTVShows => 'Новые сериалы';

  @override
  String get featuredMovies => 'Рекомендуемые фильмы';

  @override
  String get featuredTVShows => 'Рекомендуемые сериалы';

  @override
  String get downloads => 'Загрузки';

  @override
  String get bookmarks => 'Закладки';

  @override
  String get noDownloadsYet => 'Загрузок пока нет';

  @override
  String get deleteAll => 'Удалить все';

  @override
  String get completed => 'Завершено';

  @override
  String get statusFinished => 'Завершено';

  @override
  String get statusFailed => 'Ошибка';

  @override
  String get statusCanceled => 'Отменено';

  @override
  String get statusPaused => 'Приостановлено';

  @override
  String get language => 'Язык';

  @override
  String get english => 'Английский';

  @override
  String get hindi => 'Хинди';

  @override
  String get kannada => 'Каннада';

  @override
  String get unknown => 'Неизвестно';

  @override
  String get on => 'Вкл';

  @override
  String get off => 'Выкл';

  @override
  String get resetDataSubtitle =>
      'Очистить настройки, закладки и историю, сохранить расширения';

  @override
  String get factoryResetSubtitle =>
      'Удалить все данные, настройки и расширения';

  @override
  String get developerOptionsSubtitle =>
      'Инструменты отладки и локальное воспроизведение';

  @override
  String get loading => 'Загрузка…';

  @override
  String get sec => 'сек';

  @override
  String get min => 'мин';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Назад на $count секунды',
      many: 'Назад на $count секунд',
      few: 'Назад на $count секунды',
      one: 'Назад на $count секунду',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Вперёд на $count секунды',
      many: 'Вперёд на $count секунд',
      few: 'Вперёд на $count секунды',
      one: 'Вперёд на $count секунду',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Встроенный плеер';

  @override
  String get customNotSet => 'Пользовательский (не задан)';

  @override
  String get left => 'слева';

  @override
  String get right => 'справа';

  @override
  String size(int size) {
    return 'Размер: $size';
  }

  @override
  String get background => 'Фон';

  @override
  String get customDohUrlLabel => 'Свой DoH URL';

  @override
  String get enterCustomDohUrl => 'Введите свой DoH URL';

  @override
  String get resetDataDialogTitle => 'Сбросить данные?';

  @override
  String get resetDataDialogContent =>
      'Это удалит настройки, закладки и историю. Установленные расширения НЕ будут удалены.';

  @override
  String get factoryResetDialogTitle => 'Полный сброс?';

  @override
  String get factoryResetDialogContent =>
      'Это удалит ВСЁ: закладки, историю, настройки и ВСЕ расширения. Это действие нельзя отменить.';

  @override
  String get synopsis => 'Синопсис';

  @override
  String get noDescription => 'Описание отсутствует.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Это видео уже скачано. Что вы хотите сделать?';

  @override
  String get playNow => 'Смотреть сейчас';

  @override
  String get upNext => 'Далее';

  @override
  String get no => 'Нет';

  @override
  String get downloadPaused => 'Загрузка приостановлена';

  @override
  String get downloading => 'Загрузка';

  @override
  String get speed => 'Скорость';

  @override
  String get remaining => 'Осталось';

  @override
  String get resume => 'Продолжить';

  @override
  String get pause => 'Пауза';

  @override
  String get subtitles => 'Субтитры';

  @override
  String get options => 'Опции';

  @override
  String get noSubtitlesFound => 'Субтитры не найдены';

  @override
  String get playbackSpeed => 'Скорость воспроизведения';

  @override
  String get resetDelay => 'Сбросить задержку';

  @override
  String get resetToDefault => 'Сбросить по умолчанию';

  @override
  String get fontSize => 'Размер шрифта';

  @override
  String get textColor => 'Цвет текста';

  @override
  String get backgroundColor => 'Цвет фона';

  @override
  String get searchSubtitleNameHint => 'Название субтитров…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Удалить $repoName?';
  }

  @override
  String get addRepository => 'Добавить репозиторий';

  @override
  String get installed => 'Установлено';

  @override
  String get repositories => 'Репозитории';

  @override
  String get install => 'Установить';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Установить $pluginName из этого репозитория?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'Ваша копия получена из $source. Вместо нее установится версия $version из репозитория $repoName, и дальше обновления будут приходить только из него.';
  }

  @override
  String get error => 'Ошибка';

  @override
  String get ok => 'ОК';

  @override
  String get movies => 'Фильмы';

  @override
  String get series => 'Сериалы';

  @override
  String get anime => 'Аниме';

  @override
  String get liveStreams => 'ТВ-каналы';

  @override
  String get debug => 'ОТЛАДКА';

  @override
  String get startOver => 'Начать сначала';

  @override
  String get goBack => 'Назад';

  @override
  String get restartApp => 'Перезапустить приложение';

  @override
  String get resolving => 'Разрешение ссылок…';

  @override
  String get downloaded => 'Скачано';

  @override
  String get download => 'Скачать';

  @override
  String get streamUrl => 'URL потока';

  @override
  String get play => 'Смотреть';

  @override
  String pausedAt(String time) {
    return 'Пауза на $time';
  }

  @override
  String get confirmClearHistory => 'Вы уверены, что хотите очистить историю?';

  @override
  String seasonWithNumber(Object number) {
    return 'Сезон $number';
  }

  @override
  String get starting => 'Запуск…';

  @override
  String percentWatched(int percent) {
    return 'просмотрено $percent%';
  }

  @override
  String get sub => 'Суб';

  @override
  String get dub => 'Дуб';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label С$season Э$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label Э$episode';
  }

  @override
  String get debugTools => 'Инструменты отладки';

  @override
  String get playLocalVideo => 'Локальное видео';

  @override
  String get playLocalVideoSubtitle => 'Воспроизвести файл с устройства';

  @override
  String get streamUrlSubtitle => 'Воспроизвести из сети (URL)';

  @override
  String get streamTorrent => 'Торрент-поток';

  @override
  String get streamTorrentSubtitle => 'Выберите торрент-файл';

  @override
  String get enterVideoUrlHint => 'Введите URL видео (http, magnet и т. д.)';

  @override
  String get networkStream => 'Сетевой поток';

  @override
  String removedFromHistory(String title) {
    return 'Удалено из истории: $title';
  }

  @override
  String get custom => 'Свой';

  @override
  String get removeFromHistory => 'Удалить из истории';

  @override
  String get live => 'ПРЯМОЙ ЭФИР';

  @override
  String get volume => 'Громкость';

  @override
  String get decrease => 'Уменьшить';

  @override
  String get increase => 'Увеличить';

  @override
  String get brightness => 'Яркость';

  @override
  String get fit => 'Вписать';

  @override
  String get zoom => 'Зум';

  @override
  String get stretch => 'Растянуть';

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
    return 'Источник для $playerName';
  }

  @override
  String get goToExtensions => 'Перейти к расширениям';

  @override
  String get availableSources => 'Доступные источники';

  @override
  String get seasons => 'Сезоны';

  @override
  String get episodes => 'Серии';

  @override
  String get selectSourceToPlay =>
      'Выберите источник в разделе «Доступные источники».';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString серий',
      few: '$countString серии',
      one: '$countString серия',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Серии не найдены';

  @override
  String get local => 'Локальное';

  @override
  String get remote => 'Удаленное';

  @override
  String get torrent => 'Торрент';

  @override
  String get unlock => 'Разблокировать';

  @override
  String get lock => 'Блокировка';

  @override
  String get sources => 'Источники';

  @override
  String get tracks => 'Дорожки';

  @override
  String get content => 'Контент';

  @override
  String get stats => 'Статистика';

  @override
  String get resize => 'Размер';

  @override
  String get next => 'След.';

  @override
  String get previous => 'Пред.';

  @override
  String get pip => 'Картинка в картинке';

  @override
  String get rotate => 'Поворот';

  @override
  String get windowed => 'В окне';

  @override
  String get fullscreen => 'На весь экран';

  @override
  String get movieDetails => 'О фильме';

  @override
  String get showDetails => 'О сериале';

  @override
  String get tagline => 'Слоган';

  @override
  String get status => 'Статус';

  @override
  String get releaseDate => 'Дата выхода';

  @override
  String get firstAirDate => 'Первый выход';

  @override
  String get originalLanguage => 'Язык оригинала';

  @override
  String get originCountry => 'Страна';

  @override
  String get budgetLabel => 'Бюджет';

  @override
  String get revenueLabel => 'Сборы';

  @override
  String get paused => 'Пауза';

  @override
  String get watched => 'Просмотрено';

  @override
  String get watching => 'Просмотр';

  @override
  String get lastWatched => 'Последний просмотр';

  @override
  String get movie => 'Фильм';

  @override
  String get director => 'Режиссер';

  @override
  String get creator => 'Создатель';

  @override
  String get showMore => 'Читать дальше';

  @override
  String get showLess => 'Показать меньше';

  @override
  String get viewAll => 'Все';

  @override
  String get serverError => 'Ошибка сервера.';

  @override
  String get generalError => 'Произошла ошибка.';

  @override
  String get skip => 'Пропустить';

  @override
  String get skipIntro => 'Пропустить заставку';

  @override
  String get skipOutro => 'Пропустить титры';

  @override
  String get skipRecap => 'Пропустить краткий обзор';

  @override
  String get goLive => 'В эфир';

  @override
  String get dismiss => 'Закрыть';

  @override
  String get trying => 'Пробуем';

  @override
  String get failed => 'Ошибка';

  @override
  String get selected => 'Выбрано';

  @override
  String get playing => 'Играет';

  @override
  String get pending => 'Ожидание';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'Качество при Wi-Fi и проводной сети';

  @override
  String get mobileQualityPreference => 'Качество при мобильной сети';

  @override
  String get anyNoPreference => 'Любое (без предпочтений)';

  @override
  String get accounts => 'Аккаунты';

  @override
  String get connectionFailed => 'Ошибка подключения';

  @override
  String get username => 'Имя пользователя';

  @override
  String get password => 'Пароль';

  @override
  String get apiKey => 'API-ключ';

  @override
  String get email => 'Электронная почта';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Введите данные своего аккаунта для увеличения лимитов и отключения рекламы.';

  @override
  String get subDlAuthSubtitle =>
      'Введите ключ SubDL API напрямую или получите его, используя данные своего аккаунта ниже.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource работает из коробки, но вы можете добавить личный API-ключ для повышения надежности.';

  @override
  String get qualityNotGuaranteed =>
      'Качество не гарантируется. Источники сортируются по этому предпочтению, а источник с несколькими качествами воспроизводится в выбранном или в ближайшем более низком. Воспроизведение зависит от того, что на самом деле предлагает провайдер.';

  @override
  String get keepSourcesOriginalOrder =>
      'Сохранять оригинальный порядок источников';

  @override
  String get openLink => 'Открыть ссылку';

  @override
  String get diagnostics => 'Диагностика';

  @override
  String get viewLogs => 'Просмотр журналов';

  @override
  String get viewLogsSubtitle => 'Просмотр активности и ошибок приложения';

  @override
  String get clearCache => 'Очистить кэш изображений и видео';

  @override
  String get clearCacheSubtitle =>
      'Освобождает место, занятое изображениями и видео в кэше';

  @override
  String get clearCacheDialogTitle => 'Очистить кэш?';

  @override
  String get clearCacheDialogContent =>
      'Изображения и видеофайлы из кэша будут удалены. Загрузки, настройки, история и расширения останутся.';

  @override
  String get clearCacheNow => 'Очистить кэш';

  @override
  String get cacheCleared => 'Кэш очищен';

  @override
  String get calculating => 'Подсчет…';

  @override
  String get playerControls => 'Кнопки плеера';

  @override
  String get playerControlsSubtitle =>
      'Показать или скрыть кнопки управления в плеере';

  @override
  String get showPip => 'Кнопка «Картинка в картинке»';

  @override
  String get showResize => 'Кнопка размера';

  @override
  String get showRotate => 'Кнопка поворота';

  @override
  String get showPlaybackSpeed => 'Кнопка скорости';

  @override
  String get showVolume => 'Кнопка громкости';

  @override
  String get showEpisodeNavigation => 'Кнопки предыдущей и следующей серии';

  @override
  String get playerNothingToPlay => 'Нечего воспроизводить.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Не удалось загрузить источники: $error';
  }

  @override
  String get playerResolutionCancelled => 'Отменено.';

  @override
  String get playerNoStreamsFound => 'Источники не найдены.';

  @override
  String get playerDrmWidevine =>
      'Этот источник защищен Widevine DRM: нужен модуль лицензирования, которого в этом плеере нет.';

  @override
  String get playerDrmPlayReady =>
      'Этот источник защищен PlayReady DRM: нужен модуль лицензирования, которого в этом плеере нет.';

  @override
  String get playerDrmLicenceServer =>
      'Этому источнику нужен ключ расшифровки с сервера лицензий, но сервер не выдал подходящего.';

  @override
  String get playerDrmUnknown =>
      'Этот источник зашифрован, а подходящего ключа расшифровки нет.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Не удалось воспроизвести: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    return 'Ни один источник не воспроизводится (проверено: $count).';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    return 'Ни один источник не воспроизводится (проверено: $count) — $reason';
  }

  @override
  String get playerPreparingTorrent => 'Подготовка торрента…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return 'Пиры: $connected/$total · $speed · загружено $loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared => 'не удалось подготовить торрент';

  @override
  String get playerReasonNoPlayableAddress =>
      'у источника нет адреса для воспроизведения';

  @override
  String get playerReasonLiveFeedDropped =>
      'прямой эфир несколько раз обрывался';

  @override
  String get playerReasonStreamEndedEarly => 'видео закончилось слишком рано';

  @override
  String get playerReasonPlaybackError => 'ошибка воспроизведения';

  @override
  String get playerReasonSourceStoppedResponding =>
      'источник перестал отвечать';

  @override
  String get playerReasonSourceNeverStarted =>
      'воспроизведение так и не началось';

  @override
  String get playerReasonNetworkDropped => 'пропала сеть';

  @override
  String get playerSourceReachable => 'Доступен';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'видео закончилось, не начавшись';

  @override
  String playerFinished(String title) {
    return 'Просмотрено: $title';
  }

  @override
  String get playerReconnecting => 'Переподключение…';

  @override
  String get playerWaitingForNetwork => 'Ожидание сети…';

  @override
  String get torrentStats => 'Статистика торрента';

  @override
  String get original => 'Исходный';

  @override
  String playerTrackNumber(int id) {
    return 'Дорожка $id';
  }

  @override
  String get subtitleDelay => 'Задержка субтитров';

  @override
  String get playerSourceRestoredPrevious =>
      'Этот источник не воспроизводится. Включен предыдущий.';

  @override
  String get playerTorrentFileNotReady =>
      'Этот файл еще не готов к воспроизведению.';

  @override
  String get torrentFiles => 'Файлы торрента';

  @override
  String get audio => 'Аудио';

  @override
  String get noAudioTracksReported => 'Аудиодорожки не найдены';

  @override
  String get loadSubtitleFile => 'Открыть файл субтитров';

  @override
  String get searchSubtitlesOnline => 'Найти в интернете';

  @override
  String get subtitleLanguage => 'Язык субтитров';

  @override
  String subtitleSearchFailed(String error) {
    return 'Ошибка поиска: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Введите название, чтобы найти к нему субтитры.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Субтитры не найдены. Попробуйте другое название или язык либо проверьте соединение.';

  @override
  String get seedsPeers => 'Сиды / Пиры';

  @override
  String get subtitleAppearanceNote =>
      'Изменения видны сразу. Во время просмотра всё это можно менять и в плеере: вкладка «Субтитры», «Стиль субтитров».';

  @override
  String get textSize => 'Размер текста';

  @override
  String get subtitleTextColour => 'Цвет текста';

  @override
  String get resetSubtitleAppearance => 'Сбросить вид субтитров';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Вернуть белый текст размера 22';

  @override
  String get subtitlePreviewSample => 'Съешь ещё этих мягких булок';

  @override
  String get colorWhite => 'Белый';

  @override
  String get colorYellow => 'Желтый';

  @override
  String get colorCyan => 'Голубой';

  @override
  String get colorGreen => 'Зеленый';

  @override
  String get colorMagenta => 'Пурпурный';

  @override
  String get colorRed => 'Красный';

  @override
  String get colorBlack => 'Черный';

  @override
  String get colorDarkGrey => 'Темно-серый';

  @override
  String get subtitleStyle => 'Стиль субтитров';

  @override
  String get subtitleBackgroundOpacity => 'Непрозрачность фона';

  @override
  String get subtitleOutline => 'Контур';

  @override
  String get subtitleOutlineNone => 'Нет';

  @override
  String get subtitleOutlineThin => 'Тонкий';

  @override
  String get subtitleOutlineNormal => 'Обычный';

  @override
  String get subtitleOutlineThick => 'Толстый';

  @override
  String get subtitlePosition => 'Положение';

  @override
  String get subtitlePositionBottom => 'Внизу';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Жирный';

  @override
  String get subtitleFont => 'Шрифт';

  @override
  String get subtitleFontDefault => 'По умолчанию';

  @override
  String get subtitleFontSerif => 'С засечками';

  @override
  String get subtitleFontMonospace => 'Моноширинный';

  @override
  String get subtitleTextOpacity => 'Непрозрачность текста';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Кодировка';

  @override
  String get subtitleEncodingAuto => 'Авто';

  @override
  String get subtitleEncodingCentralEuropean => 'Центральноевропейская';

  @override
  String get subtitleEncodingCyrillic => 'Кириллица';

  @override
  String get subtitleEncodingWestern => 'Западная';

  @override
  String get subtitleEncodingGreek => 'Греческая';

  @override
  String get subtitleEncodingTurkish => 'Турецкая';

  @override
  String get subtitleEncodingHebrew => 'Иврит';

  @override
  String get subtitleEncodingArabic => 'Арабская';

  @override
  String get subtitleEncodingBaltic => 'Балтийская';

  @override
  String get subtitleEncodingVietnamese => 'Вьетнамская';

  @override
  String get stepperDecrease => 'Уменьшить';

  @override
  String get stepperIncrease => 'Увеличить';

  @override
  String get playerNowPlaying => 'Сейчас играет';

  @override
  String get playerQualityFilterDropped =>
      'Выбранному качеству ничего не соответствует, поэтому показаны все источники.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count сида',
      many: '$count сидов',
      few: '$count сида',
      one: '$count сид',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Файлы';

  @override
  String playerSeasonEpisode(int season, int episode) {
    return 'С$season Э$episode';
  }

  @override
  String playerEpisodeNumber(int episode) {
    return 'Э$episode';
  }

  @override
  String playerRuntimeMinutes(int count) {
    return '$count мин';
  }

  @override
  String get audioDelay => 'Задержка звука';

  @override
  String get subtitleSearchTitleFallback =>
      'По ID ничего не найдено. Показаны совпадения по названию.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Для этой серии субтитров нет. Здесь субтитры ко всему сезону, поэтому проверяйте номер серии в имени файла.';

  @override
  String get sourcesSearching => 'Поиск в скрейперах…';

  @override
  String get sourcesEmptyFiltered => 'Нет источников, подходящих под фильтры.';

  @override
  String get sourcesEmptyAllFailed =>
      'Все скрейперы не сработали. Проверьте соединение или обновите их.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Источники не найдены. Не сработало скрейперов: $failed из $total.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Ни у одного из ваших скрейперов нет этого названия.';

  @override
  String get subtitleDefault => 'Субтитры по умолчанию';

  @override
  String get subtitleDefaultAuto => 'Авто';

  @override
  String get subtitleDefaultAutoDetail =>
      'Видео начинается с субтитрами, которые выбирает источник, по возможности на вашем языке субтитров.';

  @override
  String get subtitleDefaultOffDetail =>
      'Видео начинается без субтитров. Их всегда можно включить в плеере в меню «Субтитры».';

  @override
  String get audioLanguage => 'Язык аудио';

  @override
  String get audioLanguageAuto => 'Авто';

  @override
  String get audioLanguageAutoDetail =>
      'Видео начинается с аудиодорожкой, которую выбирает источник.';

  @override
  String get networkBuffer => 'Сетевой буфер';

  @override
  String playerGettingLinks(String plugin) {
    return '$plugin: получение источников…';
  }

  @override
  String get playerSourceChecking => 'Проверка…';

  @override
  String get playerSourceOpening => 'Открытие…';

  @override
  String get playerSourceNotChecked => 'Не проверен';

  @override
  String get playerReasonNoAnswer => 'ссылка не отвечает';

  @override
  String get playerSourceUnplayable => 'Не работает';

  @override
  String get playerSourceCannotSeek => 'Без перемотки';

  @override
  String get playerSourceNotVideo => 'Не видео';

  @override
  String get nuvioPlugins => 'Плагины Nuvio';

  @override
  String get stremioAddons => 'Дополнения Stremio';

  @override
  String get addonSourcesSearchTooltip => 'Поиск источников';

  @override
  String get addonSourcesCloseSearchTooltip => 'Закрыть поиск';

  @override
  String get addonSourcesSearchHint => 'Дополнение, провайдер, качество…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'Расширения CloudStream';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Установка расширений CloudStream (.cs3) и управление ими';

  @override
  String get cloudStreamOn =>
      'Провайдеры из установленных расширений видны на главной, в поиске и в списке провайдеров.';

  @override
  String get cloudStreamOff =>
      'Выключено: расширения CloudStream не загружаются, а их провайдеры везде скрыты. Ничего не удалено.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Доступно $count обновления',
      many: 'Доступно $count обновлений',
      few: 'Доступно $count обновления',
      one: 'Доступно $count обновление',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Удалить';

  @override
  String cloudStreamProviders(String names) {
    return 'Провайдеры: $names';
  }

  @override
  String get cloudStreamUpdate => 'Обновить';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Удалено: $name';
  }

  @override
  String get clearanceVerify => 'Пройти';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Автоматически проходим проверку на $count сайта…',
      many: 'Автоматически проходим проверку на $count сайтах…',
      few: 'Автоматически проходим проверку на $count сайтах…',
      one: 'Автоматически проходим проверку на $count сайте…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count сайта ждут вас',
      many: '$count сайтов ждут вас',
      few: '$count сайта ждут вас',
      one: '$count сайт ждет вас',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return '$count пройдено';
  }

  @override
  String checksChecking(int count) {
    return '$count на проверке';
  }

  @override
  String checksFailed(int count) {
    return '$count не удалось проверить';
  }

  @override
  String checksOpening(String site) {
    return '$site: открытие проверки…';
  }

  @override
  String get checksVerifyAll => 'Пройти все';

  @override
  String get checksShow => 'Показать сайты';

  @override
  String get checksHide => 'Скрыть сайты';

  @override
  String get checkStateNeedsYou => 'Нужно пройти короткую проверку';

  @override
  String get checkStateCleared => 'Проверка пройдена';

  @override
  String get checkStateSearchingAgain => 'Проверка пройдена · повторный поиск…';

  @override
  String get checkStateUnreachable => 'Не удалось открыть сайт';

  @override
  String get checkStateBlocked =>
      'Сайт заблокировал доступ; попробуйте без VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Сайт перенаправляет на $host; возможно, расширение нужно обновить';
  }

  @override
  String get checkStateStillNotCleared => 'Проверка еще не пройдена';

  @override
  String get checkStateOutdated =>
      'Обновите Android System WebView, чтобы пройти проверку на этом сайте';

  @override
  String get checkStateTooOld =>
      'Браузер этого устройства слишком старый для проверки на этом сайте';

  @override
  String get checkStateIneffective =>
      'Проверка пройдена, но сайт по-прежнему отклоняет SkyStream. Попробуйте еще раз через несколько минут.';

  @override
  String get checkStateKeepsAsking =>
      'Этот сайт снова и снова просит пройти проверку. Попробуйте позже или без VPN.';

  @override
  String get checkUpdateWebView => 'Обновить';

  @override
  String get checkAskAgain => 'Снова спрашивать';

  @override
  String get checkQuietNote => 'Не открывается автоматически';

  @override
  String checkMovedFrom(String site) {
    return 'ранее $site';
  }

  @override
  String get checkCloudStreamExtension => 'Расширение CloudStream';

  @override
  String checkLineChecking(String site, int seconds) {
    return '$site: автоматическая проверка… $seconds сек';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site просит пройти проверку';
  }

  @override
  String get extensionSheetCantShow =>
      'Эту часть пока нельзя показать в SkyStream.';

  @override
  String get extensionSheetClose => 'Закрыть';

  @override
  String get extensionSheetForceClose => 'Всё равно закрыть';

  @override
  String get extensionSheetMore => 'Еще';

  @override
  String extensionSheetError(String error) {
    return 'Расширение не приняло это действие: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Введите текст';

  @override
  String get extensionCopied => 'Скопировано';

  @override
  String get extensionOpenLink => 'Открыть ссылку';

  @override
  String get swipeAgainToBoost =>
      'Проведите вверх еще раз, чтобы превысить 100%';

  @override
  String get showStatusOngoing => 'Выходит';

  @override
  String get showStatusCompleted => 'Завершён';

  @override
  String get comingSoon => 'Скоро';

  @override
  String episodeAirsOn(String date) {
    return 'Выйдет $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Сезон $number: $name';
  }

  @override
  String castLine(String names) {
    return 'В ролях: $names';
  }

  @override
  String get actorRoleMain => 'Главная';

  @override
  String get actorRoleSupporting => 'Второстепенная';

  @override
  String get actorRoleBackground => 'Эпизодическая';

  @override
  String get playerQuality => 'Качество';

  @override
  String get playerQualityAuto => 'Авто';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Авто · $height';
  }

  @override
  String get networkBufferAuto => 'Авто (рекомендуется)';

  @override
  String get networkBufferAutoHint =>
      'Размер подбирается для каждого видео по его битрейту и памяти этого устройства.';

  @override
  String get devQoeLog => 'Журнал QoE';

  @override
  String get devQoeLogSubtitle =>
      'Записывает время воспроизведения в журнал приложения';

  @override
  String get playerGoLive => 'К прямому эфиру';

  @override
  String playerBehindLive(String time) {
    return '$time от прямого эфира';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Экран: $width × $height dp при $ratio×';
  }

  @override
  String get windowMinimize => 'Свернуть';

  @override
  String get windowMaximize => 'Развернуть';

  @override
  String get windowRestore => 'Восстановить';

  @override
  String get windowStayOnTop => 'Поверх всех окон';

  @override
  String get menuWindow => 'Окно';

  @override
  String get menuStayOnTop => 'Поверх всех окон';

  @override
  String get menuDisableStayOnTop => 'Отключить «Поверх всех окон»';

  @override
  String get migrationTitle => 'Обновление библиотеки';

  @override
  String get migrationBody =>
      'Это нужно один раз после обновления. История, закладки, загрузки и настройки сохранятся.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Шаг $step из $steps';
  }

  @override
  String get migrationStalled =>
      'Два последних раза обновление библиотеки не завершилось.';

  @override
  String get storageNewerTitle =>
      'Эта библиотека создана более новой версией SkyStream';

  @override
  String get storageNewerBody =>
      'Чтобы открыть ее, установите последнюю версию SkyStream. На этом устройстве ничего не изменено.';

  @override
  String get safeStartNotice =>
      'Два запуска не удались, поэтому SkyStream работает без расширений.';

  @override
  String get extensionsOffThisLaunch =>
      'В этот раз расширения выключены, потому что приложение не смогло нормально запуститься. При следующем запуске они загрузятся снова.';

  @override
  String get checkForUpdates => 'Проверить обновления';

  @override
  String get addAddon => 'Добавить дополнение';

  @override
  String get switchOn => 'Включить';

  @override
  String get switchOff => 'Выключить';

  @override
  String get catalogLastCheckFailed => 'Последняя проверка не удалась';

  @override
  String get catalogErrorNotARepository => 'По этому адресу нет репозитория';

  @override
  String get catalogErrorUnreachable => 'Нет ответа';

  @override
  String get catalogErrorNeedsPerson =>
      'Сайт просит пройти проверку: откройте его и пройдите ее';

  @override
  String get catalogErrorTooLarge => 'Слишком большой размер';

  @override
  String get catalogErrorBadArchive => 'Скачанный файл не подходит как плагин';

  @override
  String get catalogErrorIncompatible =>
      'Не работает с этой версией приложения';

  @override
  String get catalogErrorAlreadyAdded => 'Уже добавлено';

  @override
  String get catalogErrorSystemOff => 'Сначала включите CloudStream';

  @override
  String get catalogErrorNotListed => 'В репозитории этого больше нет';

  @override
  String get catalogErrorNameClash => 'У двух скрейперов одинаковое имя файла';

  @override
  String get catalogErrorUnexpected => 'Произошла ошибка';

  @override
  String get repositoryGeneric => 'Репозиторий';

  @override
  String get addonGeneric => 'Дополнение';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count нового репозитория',
      many: '$count новых репозиториев',
      few: '$count новых репозитория',
      one: '$count новый репозиторий',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'Добавьте расширения, чтобы искать в них';

  @override
  String get searchSectionLoadFailed => 'Не удалось загрузить';

  @override
  String get extensionFailedTimeout => 'Слишком долго нет ответа';

  @override
  String get extensionFailedCheck => 'Сайт просит пройти проверку';

  @override
  String get extensionFailedOffline => 'Не удалось подключиться';

  @override
  String get extensionCutShort => 'Работа прервалась до ответа';

  @override
  String get titleMissing =>
      'Расширение для этого названия не установлено или выключено';

  @override
  String get titleExtensionFailed => 'Не удалось загрузить расширение';

  @override
  String get titleWaiting => 'Ожидание загрузки расширения';

  @override
  String get titleNotDescribed => 'Ни одно дополнение не знает это название';

  @override
  String get noStreamsFound => 'Источники не найдены';

  @override
  String get checkingDebrid => 'Проверка debrid…';

  @override
  String get titleNeedsTmdbKey => 'Для этого названия нужен ключ TMDB';

  @override
  String get titleTmdbKeyRefused => 'TMDB не принимает ключ';

  @override
  String get titleNoDetails => 'Нет сведений об этом названии';

  @override
  String get titleNotLinked =>
      'Это аниме не связано с TMDB, поэтому источники не найти';

  @override
  String get gridEmpty => 'Здесь ничего нет';

  @override
  String get gridLoadFailed => 'Не удалось загрузить этот список';

  @override
  String get gridMoreFailed => 'Не удалось загрузить еще';

  @override
  String get gridUnavailable => 'Этот список недоступен';

  @override
  String get chooseProvider => 'Выбрать провайдера';

  @override
  String get homeFirstRunTitle => 'Добавьте провайдера, чтобы начать просмотр';

  @override
  String get homeFirstRunBody =>
      'В SkyStream нет своего контента. Его дают провайдеры из репозиториев, которые вы добавляете.';

  @override
  String get homeStepAddRepository => 'Добавьте репозиторий';

  @override
  String get homeStepInstallProvider => 'Установите провайдера';

  @override
  String get homeSelectBody =>
      'Выберите провайдера для главной или установите его в разделе «Расширения».';

  @override
  String get homeNothingTitle => 'На главной пусто';

  @override
  String get homeNothingBody =>
      'Здесь не показан ни один провайдер. Выберите его или найдите что-нибудь в разделе «Обзор».';

  @override
  String get exploreTitles => 'Перейти в «Обзор»';

  @override
  String homeUnavailableTitle(String provider) {
    return 'Провайдер $provider недоступен';
  }

  @override
  String get homeUnavailableBody =>
      'Возможно, его удалили, выключили или не удалось загрузить. Он останется выбранным для главной.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Не удалось загрузить провайдера $provider';
  }

  @override
  String get youreOffline => 'Вы не в сети';

  @override
  String get wifiSignInTitle => 'Эта сеть Wi-Fi требует входа';

  @override
  String get wifiSignInBody => 'Пока вы не войдете, ничего не загрузится.';

  @override
  String get wifiSignInOpen => 'Войти в Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'Не удалось открыть страницу входа. Откройте настройки Wi-Fi на устройстве.';

  @override
  String homeProviderEmpty(String provider) {
    return 'У провайдера $provider ничего нет';
  }

  @override
  String get homeOfflineSaved => 'Не в сети · показано сохраненное';

  @override
  String get homeUpdateFailedSaved =>
      'Не удалось обновить · показано сохраненное';

  @override
  String get homeOneProviderAtATime =>
      'На главной показан только один провайдер';

  @override
  String get homeShowNothing => 'Ничего не показывать на главной';

  @override
  String get searchProviders => 'Поиск провайдеров';

  @override
  String get addToBookmarks => 'Добавить в закладки';

  @override
  String get removeFromBookmarks => 'Удалить из закладок';

  @override
  String get bookmarkAddFailed => 'Не удалось добавить в закладки';

  @override
  String get moreOptions => 'Другие действия';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number из $count';
  }

  @override
  String get homePauseSlideshow => 'Остановить слайд-шоу';

  @override
  String get homePlaySlideshow => 'Запустить слайд-шоу';

  @override
  String get homeMoreInfo => 'Подробнее';

  @override
  String get viewDetailsAction => 'Подробнее';

  @override
  String get clearWatchHistoryTitle => 'Очистить историю просмотров?';

  @override
  String get clearWatchHistoryBody =>
      'Всё, что вы смотрели, будет удалено из истории и из ряда «Продолжить просмотр». Закладки и загрузки останутся.';

  @override
  String homeMinutesLeft(int minutes) {
    return 'Осталось $minutes мин';
  }

  @override
  String get homeLiveChannel => 'ТВ-канал';

  @override
  String get removeFromHistoryAction => 'Удалить из истории';

  @override
  String get removeFromTraktAction => 'Удалить из Trakt';

  @override
  String get syncedFromTrakt => 'Синхронизировано с Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'Удалить «$title» из Trakt?';
  }

  @override
  String get removeFromTraktBody =>
      'Прогресс просмотра будет удален из вашего аккаунта Trakt на всех устройствах, которые с ним синхронизируются. История на этом устройстве останется.';

  @override
  String get syncedRemoveFailed => 'Не удалось удалить из Trakt';

  @override
  String searchResultsFor(String query) {
    return 'Результаты по запросу «$query»';
  }

  @override
  String get searchScopeAll => 'Все провайдеры';

  @override
  String searchOnlyProvider(String provider) {
    return 'Только $provider';
  }

  @override
  String get searchClearQuery => 'Очистить поиск';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· ничего';

  @override
  String get searchChipFailed => 'ошибка';

  @override
  String get searchChipFailedRetry => 'ошибка · Повторить';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Повторить';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count результата',
      many: '$count результатов',
      few: '$count результата',
      one: '$count результат',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, идет поиск';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, ничего не найдено';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, поиск не удался';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, поиск не удался. Повторить';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count результата',
      many: '$count результатов',
      few: '$count результата',
      one: '$count результат',
    );
    return '$provider, пока $_temp0. Повторить';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count результата',
      many: '$count результатов',
      few: '$count результата',
      one: '$count результат',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'Прямой эфир';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Поиск у ваших провайдеров';

  @override
  String searchNoResultsFor(String query) {
    return 'По запросу «$query» ничего не найдено';
  }

  @override
  String get searchAllProviders => 'Искать у всех провайдеров';

  @override
  String get searchFailedTitle => 'Поиск не удался';

  @override
  String get searchSuggestions => 'Подсказки';

  @override
  String get searchClearRecents => 'Очистить';

  @override
  String get searchClearRecentsTitle => 'Очистить недавние запросы?';

  @override
  String get searchClearRecentsBody =>
      'Они исчезнут и здесь, и в поиске раздела «Обзор».';

  @override
  String searchFillSuggestion(String title) {
    return 'Подставить «$title» в поле поиска';
  }

  @override
  String get clearRecentSearches => 'Очистить недавние запросы';

  @override
  String get searchBackClears => '«Назад» очищает поиск';

  @override
  String get letterGridSpace => 'Пробел';

  @override
  String get letterGridBackspace => 'Стереть';

  @override
  String get letterGridKeyboard => 'Системная клавиатура';

  @override
  String get exploreFilters => 'Фильтры';

  @override
  String exploreFiltersActive(int count) {
    return 'Фильтры, включено: $count';
  }

  @override
  String get exploreGenre => 'Жанр';

  @override
  String get exploreYear => 'Год';

  @override
  String get exploreRating => 'Рейтинг';

  @override
  String get exploreTitleLanguage => 'Язык названий';

  @override
  String get exploreAnyGenre => 'Любой жанр';

  @override
  String get exploreAnyYear => 'Любой год';

  @override
  String get exploreAnyRating => 'Любой рейтинг';

  @override
  String exploreRatingAtLeast(int rating) {
    return 'От $rating звезд';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Язык: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Названия: $language';
  }

  @override
  String get exploreClear => 'Сброс';

  @override
  String get exploreDone => 'Готово';

  @override
  String get exploreRemoveFilter => 'Убрать фильтр';

  @override
  String get exploreTitleRomaji => 'Ромадзи';

  @override
  String get exploreTitleNative => 'Оригинал';

  @override
  String get exploreTrendingTvShows => 'Сериалы в тренде';

  @override
  String get exploreAiringToday => 'Сегодня в эфире';

  @override
  String get exploreAnimeTrending => 'Сейчас в тренде';

  @override
  String get exploreAnimeAiredRecently => 'Недавно начались';

  @override
  String get exploreAnimeTopSeason => 'Лучшее в этом сезоне';

  @override
  String get exploreAnimeBestLastSeason => 'Лучшее в прошлом сезоне';

  @override
  String get exploreNeedsTmdbKey => 'Для раздела «Обзор» нужен ключ TMDB';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Фильмы и сериалы берутся из TMDB. Для аниме и Stremio ключ не нужен.';

  @override
  String get exploreRowFailed => 'Не удалось загрузить этот ряд';

  @override
  String get exploreLoadFailed => 'Не удалось загрузить «Обзор»';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'Нет связи с TMDB, поэтому источники не найти';

  @override
  String get sourcesCached => 'В кэше';

  @override
  String get sourcesOpensApp => 'Другое приложение';

  @override
  String get libraryHistory => 'История';

  @override
  String get libraryNoDownloadsHint =>
      'Скачанные фильмы и серии можно смотреть здесь даже без интернета.';

  @override
  String get libraryNoBookmarks => 'Закладок пока нет';

  @override
  String get libraryNoBookmarksHint =>
      'Добавьте фильм или сериал в закладки на его странице, и он появится здесь.';

  @override
  String get libraryNoHistory => 'Здесь пока ничего нет';

  @override
  String get libraryNoHistoryHint => 'Здесь появится то, что вы смотрите.';

  @override
  String get libraryDownloadsFailed => 'Не удалось открыть загрузки';

  @override
  String get libraryBookmarksFailed => 'Не удалось открыть закладки';

  @override
  String get libraryHistoryFailed => 'Не удалось открыть историю';

  @override
  String get bookmark => 'Закладка';

  @override
  String get settingsFullScreenLine =>
      'Приложение занимает весь экран, а плеер переходит на интерфейс для ТВ. Для компьютера, подключенного к телевизору.';

  @override
  String get settingsGeneralLine =>
      'Язык, стартовая страница, история просмотров';

  @override
  String get settingsSystemDefault => 'Как в системе';

  @override
  String get settingsWatchHistoryOn => 'Для ряда «Продолжить просмотр»';

  @override
  String get searchChipSiteCheck => 'проверка';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, ожидается проверка на сайте';
  }

  @override
  String get searchCheckStateChecking => 'Автоматическая проверка…';

  @override
  String get searchCheckStateOpening => 'Открытие проверки…';

  @override
  String get sourcesOpen => 'Открыть';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return 'Сайт $host заблокировал соединение; попробуйте без VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return 'Сайт $host ответил ошибкой $status';
  }

  @override
  String get extensionNotHandled => 'Контент такого типа не поддерживается';

  @override
  String sourcesOfSystem(String system) {
    return 'Источники $system';
  }

  @override
  String get sourcesAsking => 'Поиск в дополнениях…';

  @override
  String get sourcesSearchingLinks => 'Поиск источников…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links источника',
      many: '$links источников',
      few: '$links источника',
      one: '$links источник',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons дополнения',
      many: '$addons дополнений',
      few: '$addons дополнений',
      one: '$addons дополнения',
    );
    return '$_temp0 из $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Найдено $count источника',
      many: 'Найдено $count источников',
      few: 'Найдено $count источника',
      one: 'Найден $count источник',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count источника',
      many: '$count источников',
      few: '$count источника',
      one: '$count источник',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count источника',
      many: '$count источников',
      few: '$count источника',
      one: '$count источник',
    );
    return '$_temp0, недоступно: $unavailable';
  }

  @override
  String sourcesWorking(int count) {
    return 'Работает: $count';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return 'Работает: $working, недоступно: $unavailable';
  }

  @override
  String sourcesUnavailable(int count) {
    return 'Недоступно: $count';
  }

  @override
  String get sourcesTopPick => 'Лучший вариант';

  @override
  String sourcesReady(int count) {
    return 'Готовы к просмотру ($count)';
  }

  @override
  String get sourcesTested => 'Проверенные';

  @override
  String get sourcesDirect => 'Прямые';

  @override
  String get sourcesNoneForTitle => 'Нет источников для этого названия';

  @override
  String get sourcesWaiting => 'Ожидание…';

  @override
  String sourcesBlocked(int status) {
    return 'Заблокирован ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Не найден ($status)';
  }

  @override
  String get sourcesUnreachable => 'Недоступен';

  @override
  String get sourcesTimedOut => 'Время истекло';

  @override
  String get sourcesClearFilters => 'Сбросить фильтры';

  @override
  String get sourcesEmptyNoneOn =>
      'Нет включенных дополнений или скрейперов, которые ищут источники. Добавьте их в разделе «Расширения».';

  @override
  String get sourcesEmptyNoId =>
      'У этого названия нет TMDB ID или IMDb ID, поэтому источники не найти';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Ни у одного из ваших дополнений нет источников для контента такого типа.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Ни у одного из ваших скрейперов нет источников для контента такого типа.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Ни у дополнений, ни у скрейперов нет источников для контента такого типа.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Ни одно дополнение не нашло источников для этого названия.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Ни дополнения, ни скрейперы не нашли источников для этого названия.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Ни одно дополнение не сработало. Проверьте соединение или обновите дополнения.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Ни дополнения, ни скрейперы не сработали. Проверьте соединение или обновите расширения.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'Источники не найдены. Не сработало дополнений: $failed из $total.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'Источники не найдены. Не сработало дополнений и скрейперов: $failed из $total.';
  }

  @override
  String get bookmarkRemoved => 'Удалено из закладок';

  @override
  String get libraryUndo => 'Отменить';

  @override
  String get libraryCantOpen => 'Это название нельзя открыть отсюда.';

  @override
  String get libraryRemoveFailed => 'Не удалось удалить. Попробуйте еще раз.';

  @override
  String get libraryStillLoading =>
      'Расширения еще загружаются. Попробуйте чуть позже.';

  @override
  String get historyTitle => 'История просмотров';

  @override
  String get historyOff =>
      'Запись истории выключена, поэтому новое не добавляется.';

  @override
  String get libraryDownloadQueue => 'Очередь загрузок';

  @override
  String get libraryInProgress => 'В процессе';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Загружается: $countString';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'В очереди: $countString';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Ожидает: $countString';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'На паузе: $countString';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'С ошибкой: $countString';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Готово: $countString';
  }

  @override
  String get libraryStatusQueued => 'В очереди';

  @override
  String get libraryStatusStarting => 'Запуск';

  @override
  String get libraryStatusWaiting => 'Ожидание';

  @override
  String get libraryReasonNoSpace => 'Недостаточно места';

  @override
  String get libraryReasonConnection => 'Соединение прервано';

  @override
  String get libraryReasonNoAccess => 'Нет доступа к папке';

  @override
  String get libraryReasonLink => 'Ссылка больше не работает';

  @override
  String get libraryReasonNoLink => 'Источник не найден';

  @override
  String get libraryFindsLink => 'Поиск новой ссылки';

  @override
  String get libraryReasonUnsupported => 'Такое видео нельзя сохранить';

  @override
  String get libraryFileGone => 'Файл не найден. Он перемещен или удален.';

  @override
  String get libraryFileOutOfReach =>
      'Папка недоступна. Карта памяти или диск подключены?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Показать серии';

  @override
  String get libraryHideEpisodes => 'Скрыть серии';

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
  String get settingsGroupPreferences => 'Предпочтения';

  @override
  String get settingsGroupApp => 'Приложение';

  @override
  String get settingsSkystreamLine => 'Репозитории и их расширения';

  @override
  String get settingsNuvioLine => 'Скрейперы, которые ищут источники';

  @override
  String get settingsStremioLine => 'Каталоги, источники и субтитры';

  @override
  String get settingsAppLine => 'Параметры разработчика';

  @override
  String get settingsAboutLine => 'Разработчик, сообщество, версия';

  @override
  String get settingsNotSaved =>
      'Не удалось сохранить. Изменение действует, пока вы не закроете приложение.';

  @override
  String get settingsSkystream => 'Провайдеры SkyStream';

  @override
  String get settingsApp => 'Данные и разработка';

  @override
  String sourceNumber(int number) {
    return 'Источник $number';
  }

  @override
  String get librarySelect => 'Выбрать';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Выбрано: $countString';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Выбрано $selectedString из $countString';
  }

  @override
  String get librarySelectAll => 'Выбрать все';

  @override
  String get libraryDeselectAll => 'Снять выделение';

  @override
  String get libraryCancelSelection => 'Отменить выбор';

  @override
  String get librarySelectDone => 'Готово';

  @override
  String get libraryDeleteSelected => 'Удалить выбранное';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Удалить ($countString)';
  }

  @override
  String get libraryDeleteOne => 'Удалить эту загрузку?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Удалить $countString серии?',
      many: 'Удалить $countString серий?',
      few: 'Удалить $countString серии?',
      one: 'Удалить $countString серию?',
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
      other: 'Удалить $countString загрузки?',
      many: 'Удалить $countString загрузок?',
      few: 'Удалить $countString загрузки?',
      one: 'Удалить $countString загрузку?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return 'С этого устройства будет удалено: $name.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Это удалит видео с этого устройства.',
      many: 'Это удалит видео с этого устройства.',
      few: 'Это удалит видео с этого устройства.',
      one: 'Это удалит видео с этого устройства.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Освободится $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'Уже скачанная часть будет удалена: $name.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Уже скачанная часть будет удалена.',
      many: 'Уже скачанная часть будет удалена.',
      few: 'Уже скачанная часть будет удалена.',
      one: 'Уже скачанная часть будет удалена.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Удалить из списка?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Файлов больше нет на месте.',
      many: 'Файлов больше нет на месте.',
      few: 'Файлов больше нет на месте.',
      one: 'Файлов больше нет на месте.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Карта памяти или диск сейчас недоступны, поэтому там ничего не изменится.',
      many: 'Карта памяти или диск сейчас недоступны, поэтому там ничего не изменится.',
      few: 'Карта памяти или диск сейчас недоступны, поэтому там ничего не изменится.',
      one: 'Карта памяти или диск сейчас недоступны, поэтому там ничего не изменится.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Не удалось удалить: $name';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не удалось удалить $count загрузки',
      many: 'Не удалось удалить $count загрузок',
      few: 'Не удалось удалить $count загрузки',
      one: 'Не удалось удалить $count загрузку',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Всё осталось на месте. Удалить только из списка?',
      many: 'Всё осталось на месте. Удалить только из списка?',
      few: 'Всё осталось на месте. Удалить только из списка?',
      one: 'Всё осталось на месте. Удалить только из списка?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Оставить';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count загрузки остаются в списке',
      many: '$count загрузок остаются в списке',
      few: '$count загрузки остаются в списке',
      one: '$count загрузка остается в списке',
    );
    return '$_temp0. Карта памяти или диск сейчас недоступны.';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не удалось удалить $count загрузки',
      many: 'Не удалось удалить $count загрузок',
      few: 'Не удалось удалить $count загрузки',
      one: 'Не удалось удалить $count загрузку',
    );
    return '$_temp0. В списке всё осталось по-прежнему.';
  }

  @override
  String get libraryRemoveLater =>
      'Это пока нельзя удалить. Попробуйте чуть позже.';

  @override
  String get libraryDeleted => 'Удалено';

  @override
  String get libraryCancelDownload => 'Отменить загрузку';

  @override
  String get libraryCancelQuestion => 'Отменить эту загрузку?';

  @override
  String libraryCancelBody(String size) {
    return 'Уже скачанное ($size) будет удалено.';
  }

  @override
  String get libraryDownloadFailed => 'Ошибка загрузки';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не удалось начать $count загрузки',
      many: 'Не удалось начать $count загрузок',
      few: 'Не удалось начать $count загрузки',
      one: 'Не удалось начать $count загрузку',
    );
    return '$_temp0. Попробуйте еще раз.';
  }

  @override
  String get libraryQueuedHint => 'Начнется, когда закончится другая загрузка.';

  @override
  String get libraryWaits => 'Продолжится автоматически.';

  @override
  String get libraryWaitsNetwork =>
      'Нет соединения. Загрузка продолжится автоматически.';

  @override
  String get libraryWaitsBusy =>
      'Сайт перегружен. Загрузка продолжится автоматически.';

  @override
  String get libraryOnlyWhileOpen =>
      'Загрузка идет, только пока открыто приложение SkyStream.';

  @override
  String get libraryReasonTooLarge =>
      'Этот диск не принимает файлы больше 4 GB';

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
  String get libraryTimeSoon => 'меньше минуты';

  @override
  String get libraryPauseAll => 'Приостановить все';

  @override
  String get libraryResumeAll => 'Продолжить все';

  @override
  String get libraryDownloadAgain => 'Скачать снова';

  @override
  String get libraryWaitingNetwork => 'Нет соединения';

  @override
  String get libraryWaitingBusy => 'Сайт перегружен';

  @override
  String libraryTimeLeft(String time) {
    return 'Осталось $time';
  }

  @override
  String get playerReasonUnsupported =>
      'такие источники не воспроизводятся на этом устройстве';

  @override
  String get homePreviousSlide => 'Предыдущий слайд';

  @override
  String get homeNextSlide => 'Следующий слайд';

  @override
  String get bookmarkAdded => 'Добавлено в закладки';

  @override
  String syncedRemoved(String title) {
    return 'Удалено из Trakt: $title';
  }

  @override
  String get exploreSource => 'Что показывать в «Обзоре»';

  @override
  String get exploreSourceMovies => 'Фильмы и сериалы';

  @override
  String get exploreSourceMoviesFrom => 'Фильмы и сериалы из TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Аниме из AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Обзор: $source';
  }

  @override
  String get exploreFilterOn => 'фильтр включен';

  @override
  String get searchProvidersNone => 'Нет подходящих провайдеров';

  @override
  String get homeRefresh => 'Обновить';

  @override
  String get exploreHeroFailed => 'Не удалось загрузить эту подборку';

  @override
  String get exploreNothingMatches => 'Под эти фильтры ничего не подходит';

  @override
  String get exploreNothingHere => 'Сейчас здесь ничего нет';

  @override
  String get settingsGroupAccounts => 'Аккаунты и сеть';

  @override
  String get settingsLinkElsewhere =>
      'Откройте этот адрес на телефоне или компьютере';

  @override
  String get settingsLinkNotOpened => 'Не удалось открыть этот адрес';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'Серия $number';
  }

  @override
  String get titleEpisodeNoName => 'Серия';

  @override
  String titleEpisodesInRange(String range) {
    return 'Серии $range';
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
      other: '$count минуты',
      many: '$count минут',
      few: '$count минуты',
      one: '$count минута',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Осталось $count минуты',
      many: 'Осталось $count минут',
      few: 'Осталось $count минуты',
      one: 'Осталась $count минута',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return 'Плеер $player не установлен, поэтому видео открылось во встроенном.';
  }

  @override
  String titlePlayerFailed(String player) {
    return 'Плеер $player не смог открыть видео, поэтому оно открылось во встроенном.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return 'Плеер $player может это не воспроизвести.';
  }

  @override
  String get sourcesRefresh => 'Обновить';

  @override
  String get sourcesDetails => 'Подробнее';

  @override
  String get sourcesDetailsHide => 'Скрыть';

  @override
  String sourcesStatusAddons(int count) {
    return 'Состояние дополнений · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Скрейперы Nuvio · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Дополнения и скрейперы · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'Поиск шел по ID: $ids';
  }

  @override
  String get sourcesCopy => 'Копировать';

  @override
  String get sourcesCopied => 'Диагностика скопирована';

  @override
  String get sourcesWhy => 'Почему?';

  @override
  String get sourcesNoLink => 'У этого источника нет рабочей ссылки.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Не удалось открыть: $name.';
  }

  @override
  String get seasonSpecials => 'Спецвыпуски';

  @override
  String get libraryNoticeRunning => 'Загружается';

  @override
  String get libraryNoticeFinished => 'Скачано';

  @override
  String get libraryNoticeStopped =>
      'Остановлено. Откройте SkyStream, чтобы продолжить.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Совместный просмотр';

  @override
  String get partyStart => 'Начать совместный просмотр';

  @override
  String get partyAbout =>
      'Каждый смотрит через свои расширения. Место в фильме, пауза и чат у вас общие.';

  @override
  String get partyCode => 'Код приглашения';

  @override
  String get partyShare => 'Поделиться';

  @override
  String partyInvitation(String title, String code) {
    return 'Давай посмотрим «$title» вместе в SkyStream. Открой Настройки, выбери «Присоединиться по коду» и введи $code.';
  }

  @override
  String get partyHere => 'Сейчас здесь';

  @override
  String get partyInvite => 'Пригласить';

  @override
  String get partyChat => 'Чат';

  @override
  String partyYou(String name) {
    return '$name (вы)';
  }

  @override
  String get partyGuest => 'Гость';

  @override
  String get partyHost => 'Организатор';

  @override
  String get partyReady => 'Готово';

  @override
  String get partyLooking => 'Ищет источник';

  @override
  String get partyNoSource => 'Источник не найден';

  @override
  String get partyAway => 'Нет на месте';

  @override
  String get partyTogether => 'Начать вместе';

  @override
  String get partyHostStarts => 'Фильм запустит организатор.';

  @override
  String get partyComeBack => 'Вернуться к фильму';

  @override
  String get partyMissing =>
      'В ваших расширениях этого фильма нет. Выберите источник сами, и фильм пойдет с того же места, что и у остальных.';

  @override
  String get partyByHand =>
      'Выберите источник, и фильм пойдет с того же места, что и у остальных.';

  @override
  String get partyEveryone => 'Все могут ставить на паузу';

  @override
  String get partyLeave => 'Выйти из просмотра';

  @override
  String get partyName => 'Ваше имя';

  @override
  String get partyJoin => 'Присоединиться по коду';

  @override
  String get partyJoinLine =>
      'Посмотреть вместе с тем, кто начал совместный просмотр';

  @override
  String get partyJoinNow => 'Присоединиться';

  @override
  String get partyCodeWrong => 'Код состоит из восьми букв и цифр.';

  @override
  String get partyConnecting => 'Подключение…';

  @override
  String get partyAgain => 'Повторное подключение…';

  @override
  String get partyNotThere =>
      'Просмотра с таким кодом нет. Возможно, он уже закончился.';

  @override
  String get partyFull => 'В этом просмотре больше нет мест.';

  @override
  String get partyTooMany =>
      'Слишком много попыток. Попробуйте снова через час.';

  @override
  String get partyClosed =>
      'Совместный просмотр сейчас недоступен. Попробуйте позже.';

  @override
  String get partyOffline =>
      'Нет связи с совместным просмотром. Проверьте соединение.';

  @override
  String get partyOver => 'Совместный просмотр закончился.';

  @override
  String get partyMessage => 'Сообщение';

  @override
  String get partySend => 'Отправить';

  @override
  String get partyNoMessages => 'Сообщений пока нет';

  @override
  String partyPaused(String name) {
    return 'Пауза для всех: $name';
  }

  @override
  String get partyYouPaused => 'Вы поставили паузу для всех';

  @override
  String partyWaitingFor(String name) {
    return 'Ждем: $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ждем: $count человека',
      many: 'Ждем: $count человек',
      few: 'Ждем: $count человека',
      one: 'Ждем: $count человек',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Сейчас здесь $count человека',
      many: 'Сейчас здесь $count человек',
      few: 'Сейчас здесь $count человека',
      one: 'Сейчас здесь $count человек',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Ставить на паузу может только организатор';

  @override
  String get partyOnlyHostJumps => 'Перематывать может только организатор';

  @override
  String get partyOnlyHostPicks =>
      'Выбирать, что смотреть, может только организатор';

  @override
  String get partyGoesOn => 'Вы по-прежнему в совместном просмотре.';

  @override
  String partySwitch(String title) {
    return 'Включить для всех: $title';
  }

  @override
  String get partyNoSwitch => 'Сейчас нельзя выбрать другой фильм.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Опции, субтитры: $track';
  }

  @override
  String get playerSeekBar => 'Полоса перемотки';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count часа',
      many: '$count часов',
      few: '$count часа',
      one: '$count час',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count минуты',
      many: '$count минут',
      few: '$count минуты',
      one: '$count минута',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count секунды',
      many: '$count секунд',
      few: '$count секунды',
      one: '$count секунда',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time, всего $length';
  }

  @override
  String get playerShowControls => 'Показать кнопки';

  @override
  String get playerNextEpisode => 'Следующая серия';

  @override
  String playerNextEpisodeIn(int count) {
    return 'Далее через $count сек';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'Начнется автоматически через $count секунд';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Пропускается $count филлерной серии',
      many: 'Пропускается $count филлерных серий',
      few: 'Пропускаются $count филлерные серии',
      one: 'Пропускается $count филлерная серия',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Не удалось сохранить.';

  @override
  String get settingsPlayerLine => 'Жесты, воспроизведение, качество, кнопки';

  @override
  String get settingsPlayerGestures => 'Сенсорные жесты';

  @override
  String get settingsPlayerPlayback => 'Воспроизведение';

  @override
  String get settingsPlayerControls => 'Управление';

  @override
  String get settingsMaximumVolume => 'Максимальная громкость';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · громче оригинала';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · без усиления';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Выше 100% плеер делает звук громче, чем он записан. Тихие фильмы станут слышнее, но громкие могут звучать с искажениями.';

  @override
  String get settingsQualityFilter => 'Режим фильтра качества';

  @override
  String get settingsQualityFilterAll => 'Показывать все (только сортировка)';

  @override
  String get settingsQualityFilterAllLine =>
      'Источники сортируются по выбранному качеству, но ни один не скрывается.';

  @override
  String get settingsQualityFilterHideBelow =>
      'Скрывать источники ниже выбранного качества';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Показаны только источники с выбранным качеством или выше. Если таких нет, показаны все.';

  @override
  String get settingsQualityFilterHideAbove =>
      'Скрывать источники выше выбранного качества';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Показаны только источники с выбранным качеством или ниже (экономия трафика). Если таких нет, показаны все.';

  @override
  String get settingsQualityFilterNote =>
      'Порог для этого фильтра — качество, выбранное для Wi-Fi или мобильной сети.';

  @override
  String get settingsSubtitlesLine => 'По умолчанию, размер, цвет, положение';

  @override
  String get settingsSubtitlesAppearance => 'Внешний вид';

  @override
  String get settingsSubtitlesPreview => 'Предпросмотр субтитров';

  @override
  String get settingsNetworkLine => 'DNS через HTTPS, прокси GitHub';

  @override
  String get settingsDnsLine =>
      'Адреса сайтов запрашиваются по зашифрованному соединению во всем приложении и в расширениях.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · нет ответа, используется DNS устройства';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Введите адрес, который начинается с https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host не отвечает.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host отвечает, но не как сервер DNS через HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host отказывается отвечать этому приложению.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · блокирует рекламу';
  }

  @override
  String get settingsSaveAnyway => 'Всё равно сохранить';

  @override
  String get libraryFolder => 'Папка для загрузок';

  @override
  String get libraryFolderUsual => 'Папка «Загрузки» этого устройства';

  @override
  String get libraryFolderOther => 'Другая папка';

  @override
  String get libraryFolderOtherHint =>
      'На карте памяти, диске или в другом месте';

  @override
  String get libraryFolderNote =>
      'Видео сохраняются там в папку Skystream. Уже скачанное останется на прежнем месте.';

  @override
  String get libraryFolderTrying => 'Проверяем, можно ли туда сохранять…';

  @override
  String get libraryFolderFull => 'В этой папке не осталось места.';

  @override
  String get libraryFolderNotAllowed =>
      'Приложению не разрешено туда сохранять. Это можно изменить в настройках устройства.';

  @override
  String get libraryFolderUnwritable =>
      'Приложение не может сохранять в эту папку. Выберите другую.';

  @override
  String get libraryFolderGone =>
      'Эта папка недоступна. Диск или карта памяти подключены?';

  @override
  String get libraryFolderNoWindow =>
      'На этом устройстве нельзя выбрать папку.';

  @override
  String get libraryParallel => 'Одновременные загрузки';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'По $count',
      many: 'По $count',
      few: 'По $count',
      one: 'По $count',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Соединений на загрузку';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count соединения',
      many: '$count соединений',
      few: '$count соединения',
      one: '$count соединение',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Несколько соединений могут ускорить загрузку. Некоторые сайты разрешают только одно.';

  @override
  String get searchMoviesAndShows => 'Фильмы и сериалы';

  @override
  String searchIn(String what) {
    return 'Область поиска: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count провайдера',
      many: '$count провайдеров',
      few: '$count провайдера',
      one: '$count провайдер',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ответа',
      many: '$count ответов',
      few: '$count ответа',
      one: '$count ответ',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'поиск завершен',
      many: 'поиск завершен',
      few: 'поиск завершен',
      one: 'поиск завершен',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ошибки',
      many: '$count ошибок',
      few: '$count ошибки',
      one: '$count ошибка',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count проверки на сайтах',
      many: '$count проверок на сайтах',
      few: '$count проверки на сайтах',
      one: '$count проверка на сайте',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Поиск…';

  @override
  String get searchOneSiteCheck => 'Ожидание проверки на сайте';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count результата',
      many: '$count результатов',
      few: '$count результата',
      one: '$count результат',
    );
    return 'Пока $_temp0';
  }

  @override
  String get gridAddonGone => 'Это дополнение выключено или удалено';

  @override
  String get gridManageAddons => 'К дополнениям';

  @override
  String get exploreSourceStremioFrom => 'Каталоги ваших дополнений';

  @override
  String get exploreStremio => 'Обзор Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дополнения',
      many: '$count дополнений',
      few: '$count дополнения',
      one: '$count дополнение',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count каталога',
      many: '$count каталогов',
      few: '$count каталога',
      one: '$count каталог',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Ни у одного из ваших дополнений пока нет источников. Чтобы что-то смотреть, установите дополнение с источниками.';

  @override
  String get exploreNoAddons => 'Дополнений пока нет';

  @override
  String get exploreNoAddonsHint =>
      'Установите Cinemeta для каталогов, а затем дополнение с источниками.';

  @override
  String get exploreNoCatalogs => 'Каталогов пока нет';

  @override
  String get exploreNoCatalogsHint =>
      'Ни у одного из ваших дополнений их нет. Они есть у Cinemeta.';

  @override
  String get exploreCatalogsEmpty => 'Ваши каталоги сейчас пусты';

  @override
  String get exploreSearchNone => 'Ничего не найдено';

  @override
  String get exploreSearchNoneHint =>
      'Попробуйте другое название или проверьте написание.';

  @override
  String homeCheckRunning(String site) {
    return '$site: автоматическая проверка…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'В этом источнике нет перемотки. Видео идет только с начала.';

  @override
  String get playerMinuteMissing => 'В этом видео не хватает примерно минуты.';

  @override
  String get playerSubtitlesNotLoaded => 'Не удалось загрузить эти субтитры.';

  @override
  String get playerAudioNotPlayable => 'Эту аудиодорожку нельзя воспроизвести.';

  @override
  String get playerReasonUndecodable =>
      'это устройство не поддерживает такой формат видео';

  @override
  String get settingsDefaultPlayerNote =>
      'Другой плеер должен быть уже установлен. Просмотр в нем не попадает в историю.';

  @override
  String get settingsLinkQrCode => 'QR-код этого адреса';

  @override
  String get accountSubtitleServices => 'Сервисы субтитров';

  @override
  String get accountBuiltIn => 'Работает без аккаунта';

  @override
  String get accountOwnKey => 'Ваш собственный API-ключ';

  @override
  String get accountKeySaved => 'API-ключ сохранен';

  @override
  String get accountNotSet => 'Не настроено';

  @override
  String accountSignedInAs(String name) {
    return 'Вы вошли как $name';
  }

  @override
  String accountSetUp(String service) {
    return 'Сервис $service настроен.';
  }

  @override
  String get accountKeyOptional => 'API-ключ (необязательно)';

  @override
  String get accountKeyNeeded => 'Введите API-ключ.';

  @override
  String get accountBothOrNeither =>
      'Заполните имя и пароль или оставьте пустыми оба поля.';

  @override
  String get accountShowPassword => 'Показать пароль';

  @override
  String get accountCreate => 'Создать аккаунт';

  @override
  String get accountGetKey => 'Получить ключ';

  @override
  String get accountSubDlFetch =>
      'Или войдите, и ключ подставится сам. Пароль не сохраняется.';

  @override
  String accountKeyUnknown(String service) {
    return '$service не знает этот ключ. Скопируйте его еще раз из своего аккаунта.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service не принимает это имя или пароль.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'В этом аккаунте $service еще нет ключа. Создайте его на сайте сервиса.';
  }

  @override
  String accountNoAnswer(String service) {
    return 'Нет связи с $service. Проверьте соединение.';
  }

  @override
  String accountPause(String service) {
    return '$service просит подождать. Попробуйте позже.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes минуты',
      many: '$minutes минут',
      few: '$minutes минуты',
      one: '$minutes минуту',
    );
    return '$service просит подождать. Попробуйте через $_temp0.';
  }

  @override
  String accountBlocked(String service) {
    return 'Вместо данных от $service пришла веб-страница. Возможно, мешает ваша сеть или проверка на бота. Попробуйте другую сеть.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return 'Вместо данных от $service пришла веб-страница. Возможно, мешает ваша сеть или проверка на бота. Попробуйте другую сеть или включите «DNS через HTTPS» (раздел «Сеть» в настройках).';
  }

  @override
  String accountUnreadable(String service) {
    return 'SkyStream не понимает ответ от $service.';
  }

  @override
  String get accountUnprotected =>
      'Защищенное хранилище этого компьютера не принимает данные для входа SkyStream. Они хранятся в файле настроек приложения, где их могут прочитать другие программы.';

  @override
  String get settingsIntegrations => 'Интеграции и метаданные';

  @override
  String get settingsIntegrationsLine => 'Ключ TMDB, кнопки пропуска';

  @override
  String get settingsMetadata => 'Метаданные';

  @override
  String get settingsSkipping => 'Кнопки пропуска';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine => 'Находит заставку и титры в аниме · Бета';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Находит заставку в сериалах · Бета';

  @override
  String get accountTmdbKey => 'API-ключ TMDB';

  @override
  String get accountTmdbNuvio => 'Ключ из Nuvio';

  @override
  String get accountTmdbMissing =>
      'Не задан. Нужен для раздела «Обзор» и постеров.';

  @override
  String get accountTmdbHelp =>
      'Фильмы и сериалы в разделе «Обзор», постеры и описания берутся из TMDB. Свой ключ можно получить бесплатно.';

  @override
  String get accountTmdbLongToken =>
      'Это длинный токен доступа TMDB. Скопируйте вместо него более короткий API-ключ.';

  @override
  String get accountTmdbEnter => 'Ввести ключ TMDB';

  @override
  String get accountNuvioTmdbKey => 'Удалить ключ TMDB из Nuvio';

  @override
  String get accountNuvioTmdbKeyLine => 'Сохранен раньше для плагинов Nuvio';

  @override
  String get accountNuvioTmdbRemove => 'Удалить ключ TMDB из Nuvio?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Тогда плагины Nuvio будут использовать тот же ключ, что и остальное приложение.';

  @override
  String accountSignInEnded(String service) {
    return 'Вход в $service больше не действует.';
  }

  @override
  String get accountSignInAgain => 'Войдите снова: Настройки › Аккаунты.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Учет просмотров';

  @override
  String get accountSectionLine => 'Субтитры, учет просмотров, Debrid и другое';

  @override
  String get accountConnected => 'Подключено';

  @override
  String get accountNotConnected => 'Не подключено';

  @override
  String get accountEnded => 'Вход больше не действует. Войдите снова.';

  @override
  String get accountStuck =>
      'SkyStream не может прочитать данные входа. Повторите попытку или войдите снова.';

  @override
  String get accountStuckKeyring =>
      'SkyStream не может прочитать данные входа. Разблокируйте связку ключей или войдите снова.';

  @override
  String accountConnect(String service) {
    return 'Подключить $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Откройте страницу $service и разрешите доступ для SkyStream. Код подставится сам.';
  }

  @override
  String get accountCodeHelpScan => 'Или отсканируйте QR-код телефоном.';

  @override
  String get accountCodeHelpTv =>
      'Отсканируйте QR-код телефоном или откройте этот адрес на любом устройстве и введите код. Затем разрешите там доступ для SkyStream.';

  @override
  String accountCodeOpen(String site) {
    return 'Открыть $site';
  }

  @override
  String get accountCodeCopy => 'Скопировать код';

  @override
  String get accountCodeAsking => 'Запрос кода…';

  @override
  String accountCodeWaiting(String service) {
    return 'Ожидание ответа от $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return 'Нет связи с $service. Пробуем снова…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Браузер не открылся. Откройте $address на любом устройстве и введите код.';
  }

  @override
  String get accountCodeExpired => 'Срок действия кода истек.';

  @override
  String get accountCodeNew => 'Получить новый код';

  @override
  String accountDeclined(String service) {
    return 'Вы отклонили запрос в $service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service разрешает только чтение, поэтому отправить ничего не удалось. Разрешите SkyStream и запись.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service не принимает эту версию SkyStream. Может помочь обновление.';
  }

  @override
  String get accountNotKept =>
      'Не удалось сохранить данные входа на этом устройстве, поэтому сервис не подключен.';

  @override
  String get accountNoOwnBrowser =>
      'Встроенный браузер SkyStream не запускается.';

  @override
  String get accountNoOwnBrowserWindows =>
      'Встроенный браузер SkyStream не запускается. В Windows 10 для него нужен Microsoft WebView2 Runtime.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Сервис $service не подключен';
  }

  @override
  String accountIsConnected(String service) {
    return 'Сервис $service подключен.';
  }

  @override
  String get accountDisconnect => 'Отключить';

  @override
  String accountDisconnectAsk(String service) {
    return 'Отключить $service?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'Просмотренное останется в $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count просмотра еще не отправлены и будут потеряны.',
      many: '$count просмотров еще не отправлены и будут потеряны.',
      few: '$count просмотра еще не отправлены и будут потеряны.',
      one: '$count просмотр еще не отправлен и будет потерян.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Вход в $service больше не действует';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream не может прочитать данные входа в $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'Войдите снова, чтобы синхронизация просмотров продолжилась. Если отключить сервис, просмотренное останется в $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count просмотра еще не отправлены и при отключении будут потеряны.',
      many:
          '$count просмотров еще не отправлены и при отключении будут потеряны.',
      few:
          '$count просмотра еще не отправлены и при отключении будут потеряны.',
      one: '$count просмотр еще не отправлен и при отключении будет потерян.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Войти снова';

  @override
  String get playerTooHeavy =>
      'Это видео слишком тяжелое для этого устройства.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Это видео слишком тяжелое для этого устройства. Вариант полегче: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'соединение небезопасно, проверьте дату и время на устройстве';

  @override
  String get playerReasonLinkGone => 'ссылка больше не работает';

  @override
  String get playerPanelSourceSoftware => 'Программное декодирование';

  @override
  String get playerPanelSourceChecked => 'Проверка на сайте пройдена';

  @override
  String get playerPanelAudioUnread => 'Не удалось прочитать аудиодорожки';

  @override
  String get playerPanelAudioDelayKept => 'Запомнено для этого названия';

  @override
  String get playerPanelTrackForced => 'Форсированные';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'С комментариями';

  @override
  String get playerPanelSubtitleFailed => 'Не удалось загрузить · Повторить';

  @override
  String get playerPanelSubtitleUnread => 'Не удалось прочитать субтитры';

  @override
  String get playerPanelSubtitleNoEpisode => 'Этой серии нет в файле';

  @override
  String get playerPanelSubtitleNoPicker =>
      'На этом устройстве нет приложения для выбора файлов';

  @override
  String get playerPanelSubtitleSecond => 'Вторые субтитры';

  @override
  String get playerSearchAllLanguages => 'Все языки';

  @override
  String get playerStyleStyled => 'Субтитры с оформлением';

  @override
  String get playerStyleAsMade => 'Как у автора';

  @override
  String get playerStyleMine => 'Мой стиль';

  @override
  String get playerStatsEngine => 'Движок';

  @override
  String get playerStatsPicture => 'Картинка';

  @override
  String get playerStatsVideo => 'Видео';

  @override
  String get playerStatsHardware => 'аппаратно';

  @override
  String get playerStatsSoftware => 'программно';

  @override
  String get playerStatsBuffer => 'Буфер';

  @override
  String get playerStatsDropped => 'Пропущенные кадры';

  @override
  String get playerStatsRow => 'Статистика воспроизведения';

  @override
  String get playerStatsRowLine =>
      'Показывает поверх фильма декодер, битрейт, буфер и пропущенные кадры';

  @override
  String get playerSeekPicturesRow => 'Кадры на полосе перемотки';

  @override
  String get playerSubtitleLanguageAuto =>
      'Язык приложения, а если таких субтитров нет — английский';

  @override
  String playerStartupTrying(String source) {
    return 'Пробуем $source';
  }

  @override
  String get playerStartupChecking => 'Проверка источников…';

  @override
  String get playerStartupHeld => 'Выберите источник';

  @override
  String get playerStartupChooseFile => 'Выберите файл';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count файла',
      many: '$count файлов',
      few: '$count файла',
      one: '$count файл',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Повторить';

  @override
  String get playerStartupElsewhere => 'Открыть в другом плеере';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Открыть в $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player не передает $headers, а этому источнику они могут понадобиться.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player запустит видео с начала.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return 'На этом устройстве нет $player.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return 'Плеер $player не открыл ссылку.';
  }

  @override
  String get nuvioSearchForStreams => 'Найти источники';

  @override
  String get stremioSearchAddons => 'Искать в дополнениях Stremio';

  @override
  String sourcesDebridSending(String service) {
    return 'Отправка магнет-ссылки в $service…';
  }

  @override
  String get sourcesDebridReading => 'Чтение содержимого торрента…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: подготовка…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: загрузка $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'Получение прямой ссылки…';

  @override
  String get titleForgetFailed => 'Не удалось удалить это название из истории';

  @override
  String get titleStillLoading =>
      'Еще загружается. На этот раз дольше обычного.';

  @override
  String get titleOpening => 'Открытие…';

  @override
  String get titleBookmarked => 'В закладках';

  @override
  String get titleNameCopied => 'Скопировано в буфер обмена';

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
    return 'Серия $number сезона $season';
  }

  @override
  String get titleNextEpisode => 'Следующая серия';

  @override
  String titleAirsIn(String episode) {
    return '$episode выйдет через';
  }

  @override
  String get titleAiringNow => 'Уже в эфире';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days дня',
      many: '$days дней',
      few: '$days дня',
      one: '$days день',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours ч';
  }

  @override
  String get titleSortAscending => 'Порядок серий: по возрастанию';

  @override
  String get titleSortDescending => 'Порядок серий: по убыванию';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Серии с $from по $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, изменить диапазон';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label спецвыпуск $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'Спецвыпуск $episode';
  }

  @override
  String get titleMarkWatched => 'Отметить как просмотренную';

  @override
  String get titleMarkUnwatched => 'Отметить как непросмотренную';

  @override
  String get titleMarkUpTo => 'Отметить просмотренными эту и все до нее';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString серии отмечены как просмотренные',
      many: '$countString серий отмечены как просмотренные',
      few: '$countString серии отмечены как просмотренные',
      one: '$countString серия отмечена как просмотренная',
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
      other: '$countString серии отмечены как непросмотренные',
      many: '$countString серий отмечены как непросмотренные',
      few: '$countString серии отмечены как непросмотренные',
      one: '$countString серия отмечена как непросмотренная',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Отменить: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. Кнопка отмены — над сериями.';
  }

  @override
  String get titleMarksUndone => 'Отменено';

  @override
  String get titleUndoFailed => 'Не удалось отменить. Попробуйте еще раз.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Не удалось загрузить: $season. Ничего не отмечено.';
  }

  @override
  String get titleMarksNotSaved => 'Не удалось сохранить. Ничего не отмечено.';

  @override
  String titleLoadingSeason(String season) {
    return 'Загрузка: $season…';
  }

  @override
  String get titleSelectEpisodes => 'Выбрать серии';

  @override
  String get titleSelectThis => 'Выбрать';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Выбрано: $countString';
  }

  @override
  String get titleSelectAll => 'Выбрать все';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Все ($countString)';
  }

  @override
  String get titleSelectSeasons => 'Все сезоны';

  @override
  String get titleStopSelecting => 'Завершить выбор';

  @override
  String get titleUnwatched => 'Не просмотрено';

  @override
  String titleSelectNoSeason(String season) {
    return 'Не удалось загрузить: $season. Больше ничего не выбрано.';
  }

  @override
  String get titleFiller => 'Филлер';

  @override
  String get titleRecap => 'Рекап';

  @override
  String get titleSkipFiller => 'Пропускать филлерные серии';

  @override
  String get titleSkipFillerLine => 'Филлеры и рекапы';

  @override
  String get titleCast => 'В ролях';

  @override
  String titleCastVoice(String name) {
    return 'Голос: $name';
  }

  @override
  String get titleTrailers => 'Трейлеры и бонусы';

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
      many: '$asked провайдеров',
      few: '$asked провайдеров',
      one: '$asked провайдера',
    );
    return '$having из $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Опрошено $count провайдера',
      many: 'Опрошено $count провайдеров',
      few: 'Опрошено $count провайдера',
      one: 'Опрошен $count провайдер',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count провайдера не ответили',
      many: '$count провайдеров не ответили',
      few: '$count провайдера не ответили',
      one: '$count провайдер не ответил',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Поиск у ваших провайдеров';

  @override
  String get titleMoreLikeThis => 'Похожее';

  @override
  String get nuvioChooseEpisode => 'Выбрать серию';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count скрейпера',
      many: '$count скрейперов',
      few: '$count скрейпера',
      one: '$count скрейпер',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'Искать в дополнениях: С$season Э$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дополнения',
      many: '$count дополнений',
      few: '$count дополнения',
      one: '$count дополнение',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count источника',
      many: '$count источников',
      few: '$count источника',
      one: '$count источник',
    );
    return '$_temp0, нельзя сохранить: $others';
  }

  @override
  String get titleTorrentsStay =>
      'На этом устройстве торренты открываются во встроенном плеере.';

  @override
  String titleTorrentRefused(String player) {
    return 'Система не разрешила SkyStream работать в фоне за плеером $player, поэтому видео открылось во встроенном.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'В этом торренте несколько видео, а плеер $player не может спросить, какое нужно, поэтому торрент открылся во встроенном.';
  }

  @override
  String get sourcesByHand => 'Ручной поиск';

  @override
  String get sourcesByHandHelp =>
      'Введите название или TMDB ID. Заново опрашиваются только скрейперы Nuvio.';

  @override
  String get sourcesByHandField => 'Название или TMDB ID';

  @override
  String get sourcesByHandNeedsKey =>
      'Без ключа TMDB работает только ID, например tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'Для IMDb ID нужен ключ TMDB. TMDB ID работает и без него.';

  @override
  String get sourcesByHandIsFilm => 'Это адрес фильма, а здесь сериал.';

  @override
  String get sourcesByHandIsSeries => 'Это адрес сериала, а здесь фильм.';

  @override
  String get sourcesByHandFailed =>
      'TMDB не отвечает, но искать по ID всё равно можно.';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB ID $id';
  }

  @override
  String get sourcesByHandReset => 'Сброс';

  @override
  String sourcesSearchingFor(String title) {
    return 'Поиск: $title';
  }

  @override
  String get titleFindStreams => 'К источникам';

  @override
  String get titleDirectLinks => 'Еще источники';

  @override
  String get titleDirectFromScrapers => 'Источники по TMDB ID, сначала лучшие.';

  @override
  String get titleDirectFromAddons => 'Из ваших дополнений, сначала лучшие.';

  @override
  String get titleDirectFromBoth =>
      'Из ваших дополнений и скрейперов, сначала лучшие.';

  @override
  String get titleStreamsFromAddons => 'Источники из включенных дополнений';

  @override
  String get titleNoAddonHasIt =>
      'Ни у одного из ваших дополнений нет источников для этого названия.';

  @override
  String get titleNoDirectNotLinked =>
      'Это аниме не связано с TMDB, поэтому других источников не найти.';

  @override
  String get titleNoDirectNeedsKey =>
      'В приложении нет ключа TMDB, поэтому других источников не найти.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB не принимает ключ, поэтому других источников не найти.';

  @override
  String get titleNoDirectUnreachable =>
      'Нет связи с TMDB, поэтому других источников не найти.';

  @override
  String get titleDetailRelease => 'Год выхода';

  @override
  String get titleDetailAwards => 'Награды';

  @override
  String get titleDetailAddon => 'Дополнение';

  @override
  String get titleDetailImdbId => 'IMDb ID';

  @override
  String get titleStatusRumored => 'По слухам';

  @override
  String get titleStatusPlanned => 'Планируется';

  @override
  String get titleStatusInProduction => 'В производстве';

  @override
  String get titleStatusPostProduction => 'Постпродакшен';

  @override
  String get titleStatusReleased => 'Уже вышел';

  @override
  String get titleStatusReturning => 'Продолжается';

  @override
  String get titleStatusEnded => 'Закончился';

  @override
  String get titleStatusPilot => 'Пилотная серия';

  @override
  String get titleStatusNotReleased => 'Еще не вышло';

  @override
  String get titleStatusOnHiatus => 'Перерыв';

  @override
  String titleCreditDirector(String names) {
    return 'Режиссер: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Создатель: $names';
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
      other: '$count',
      many: '$count',
      few: '$count',
      one: '$count',
    );
    return '$names и еще $_temp0';
  }

  @override
  String get downloadIsQueued => 'Загрузка в очереди';

  @override
  String get downloadIsStarting => 'Загрузка начинается';

  @override
  String downloadIsRunning(String percent) {
    return 'Загрузка: $percent';
  }

  @override
  String get downloadIsPaused => 'Загрузка приостановлена';

  @override
  String get downloadIsWaiting => 'Загрузка ожидает';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString%';
  }

  @override
  String get titleDetailWriter => 'Сценарист';

  @override
  String get titleProduction => 'Производство';

  @override
  String titleTagline(String tagline) {
    return '«$tagline»';
  }

  @override
  String get titleSelectSource => 'Выберите источник';

  @override
  String get titleDownloadChecking => 'Проверка…';

  @override
  String get titleDownloadSizeUnknown => 'Размер неизвестен';

  @override
  String get titleDownloadToUsual => 'Сохранится в папку «Загрузки»';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Сохранится в папку $folder';
  }

  @override
  String get titleDownloadToApp => 'Сохранится в файлах SkyStream';

  @override
  String get titleDownloadNone =>
      'Ни один из этих источников нельзя сохранить.';

  @override
  String get titleDownloadBegun => 'Загрузка началась';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Затем еще $countString серии, каждая из похожего источника',
      many: 'Затем еще $countString серий, каждая из похожего источника',
      few: 'Затем еще $countString серии, каждая из похожего источника',
      one: 'Затем еще $countString серия из похожего источника',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Первая из $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Загружаются $countString серии',
      many: 'Загружаются $countString серий',
      few: 'Загружаются $countString серии',
      one: 'Загружается $countString серия',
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

    return 'В загрузки добавлены не все серии: $countString из $totalString.';
  }

  @override
  String get titleDownloadOpenSettings => 'Настройки устройства';

  @override
  String get titleNoEpisodesNotLinked =>
      'Это аниме не связано с TMDB, поэтому списка серий нет.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'В приложении нет ключа TMDB, поэтому списка серий нет.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB не принимает ключ, поэтому списка серий нет.';

  @override
  String get titleNoEpisodesUnreachable =>
      'Нет связи с TMDB, поэтому списка серий нет.';

  @override
  String get titleCopyOutOfReach =>
      'Скачанная копия недоступна. Карта памяти или диск подключены?';

  @override
  String get titleSelectEpisode => 'Выберите серию';

  @override
  String get playerReasonLinkNotRenewed =>
      'срок ссылки истек, и обновить ее не удалось';

  @override
  String get extFilesMissing => 'Файлы не найдены';

  @override
  String get extFaultEmpty => 'Введите адрес или код';

  @override
  String get extFaultEmptyAddress => 'Введите адрес';

  @override
  String get extFaultBadAddress => 'Это не веб-адрес и не код';

  @override
  String get extFaultNoAddress => 'Это не веб-адрес';

  @override
  String get extFaultUnknownCode =>
      'Репозитория с таким кодом нет. Проверьте, правильно ли он написан.';

  @override
  String get extFaultCodeServiceBusy =>
      'Сервис, который знает коды, перегружен. Попробуйте через минуту или введите адрес самого репозитория.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'По этому адресу открывается веб-страница. Адрес самого дополнения ведет к файлу, чаще всего manifest.json.',
      'other': 'По этому адресу открывается веб-страница. Адрес самого репозитория ведет к файлу, чаще всего с окончанием .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'По этому адресу есть файл, но это не дополнение',
      'other': 'По этому адресу есть файл, но это не репозиторий',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Файл поврежден и не читается. Исправить его может только владелец.';

  @override
  String get extFaultChangedKind =>
      'По этому адресу теперь не то, что раньше. Удалите его и добавьте снова.';

  @override
  String get extFollowAgain =>
      'По этому адресу теперь один репозиторий, а не список. Отпишитесь от коллекции и добавьте адрес снова.';

  @override
  String get extFaultEmptyList => 'Здесь нечего устанавливать';

  @override
  String extFaultTooMany(String count) {
    return 'Список длиннее, чем приложение может обработать (максимум $count)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Не удалось найти $host. Проверьте соединение и адрес.',
      'other': 'Не удалось найти этот адрес. Проверьте его и соединение.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Не удалось подключиться к $host. Проверьте соединение или попробуйте позже.',
      'other':
          'Не удалось подключиться. Проверьте соединение или попробуйте позже.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host слишком долго не отвечает. Попробуйте позже.',
      'other': 'Слишком долго нет ответа. Попробуйте позже.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Соединение с $host небезопасно. Проверьте дату и время на устройстве.',
      'other': 'Соединение небезопасно. Проверьте дату и время на устройстве.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Если GitHub у вас заблокирован, включите «Прокси GitHub».';
  }

  @override
  String get extFaultNotFound => 'По этому адресу ничего нет';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host отказывается отвечать этому приложению',
      'other': 'Сервер отказывается отвечать этому приложению',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host просит подождать. Попробуйте через несколько минут.',
      'other': 'Сервер просит подождать. Попробуйте через несколько минут.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'На $host сейчас сбой (ошибка $number). Попробуйте позже.',
      'other': 'На сервере сейчас сбой (ошибка $number). Попробуйте позже.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Слишком большой размер (максимум $size)';
  }

  @override
  String get extFaultNoRoom =>
      'Ваши репозитории вместе занимают слишком много места. Сначала удалите один из них.';

  @override
  String get extFaultBadDownload => 'Скачанный файл поврежден';

  @override
  String get extFaultWrongPlugin =>
      'Скачалось не то расширение, что указано в списке, поэтому оно не установлено';

  @override
  String get extFaultNameClash =>
      'У одного из установленных расширений такое же имя папки';

  @override
  String get extFaultReservedName =>
      'Это имя занято самим приложением, поэтому установить нельзя';

  @override
  String get extFaultNoSpace => 'На этом устройстве не осталось места';

  @override
  String get extFaultMemory =>
      'Нужно больше оперативной памяти, чем может дать это устройство';

  @override
  String get extFaultHung =>
      'Дважды не было ответа. Следующая попытка — при новом запуске приложения.';

  @override
  String get extFaultLoadFailed => 'Не удается загрузить';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Не удается загрузить: $words';
  }

  @override
  String get playerPipRowOn =>
      'Видео продолжится в маленьком окне, когда вы выйдете из приложения';

  @override
  String get playerPictureInPicture => 'Картинка в картинке';

  @override
  String get playerInPictureInPicture => 'Идет в режиме «Картинка в картинке»';

  @override
  String get playerBringPictureBack => 'Вернуть картинку';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'Осталось: $time, всего $length';
  }

  @override
  String get playerShowTimeLeft => 'Показать оставшееся время';

  @override
  String get playerShowTimePlayed => 'Показать прошедшее время';

  @override
  String get playerAutoplayNextTitle => 'Включать следующую серию';

  @override
  String get playerAutoplayNextOn =>
      'Следующая серия начинается сама, когда заканчивается текущая';

  @override
  String get playerAutoplayNextOff =>
      'Следующая серия предлагается, но сама не начинается';

  @override
  String get settingsSkipFillerLine => 'Пропускает филлеры и рекапы в аниме';

  @override
  String get playerBufferLength => 'Длина буфера';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'До $minutes мин';
  }

  @override
  String get playerBufferLengthNote =>
      'Длинный буфер выручает, когда соединение прерывается. Но важнее память: чем лучше картинка, тем меньше минут помещается.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'До $minutes мин, для видео HLS до 2 мин';
  }

  @override
  String get playerDecoder => 'Декодер';

  @override
  String get playerDecoderAutoLine => 'Подходит этому устройству';

  @override
  String get playerDecoderDeviceFirst => 'Сначала устройство';

  @override
  String get playerDecoderDeviceFirstLine =>
      'Приложение декодирует то, что не может устройство';

  @override
  String get playerDecoderAppFirst => 'Сначала приложение';

  @override
  String get playerDecoderAppFirstLine =>
      'Попробуйте, если картинка искажена. Расходует больше энергии';

  @override
  String get playerDecoderDeviceOnly => 'Только устройство';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'То, с чем не справляется устройство, не воспроизводится';

  @override
  String get playerDecoderAppSound =>
      'Картинка — устройство, звук — приложение';

  @override
  String get playerDecoderAppSoundLine =>
      'Попробуйте, если звука нет или он прерывается';

  @override
  String get playerDecoderDeviceSound =>
      'Картинка — устройство, звук — сначала устройство';

  @override
  String get playerDecoderDeviceSoundLine =>
      'Приложение декодирует только звук, с которым не справляется устройство';

  @override
  String get playerDecoderSwitchOn =>
      'Видео декодирует видеокарта, это экономит энергию';

  @override
  String get playerDecoderSwitchOff =>
      'Видео декодирует процессор. Может помочь, если картинка искажена';

  @override
  String get playerNightMode => 'Ночной режим';

  @override
  String get playerNightModeLine =>
      'Делает тихие голоса громче, а громкие сцены тише';

  @override
  String get playerNightModeNotHls =>
      'Делает тихие голоса громче, а громкие сцены тише, но не в видео HLS';

  @override
  String get playerPassthrough => 'Сквозной вывод звука';

  @override
  String get playerPassthroughAutoLine =>
      'Телевизор или ресивер получает исходный звук, например Dolby, если умеет его воспроизводить';

  @override
  String get playerPassthroughOffLine =>
      'Звук декодирует это устройство. Попробуйте, если ничего не слышно';

  @override
  String get playerPassthroughNightMode =>
      'Не используется, пока включен ночной режим';

  @override
  String get playerPassthroughAppSound =>
      'Не используется, пока звук декодирует приложение';

  @override
  String get playerAdvanced => 'Дополнительно';

  @override
  String get playerToneMapping => 'Тональное отображение';

  @override
  String get playerToneMappingNote =>
      'Как видео HDR выглядит на экране без HDR. Попробуйте другой вариант, если фильмы слишком темные или бледные.';

  @override
  String get playerDeinterlace => 'Деинтерлейсинг';

  @override
  String get playerDeinterlaceNote =>
      'Убирает тонкие полосы, которые в записях с ТВ видны при движении.';

  @override
  String get playerBackgroundAudio => 'Воспроизведение в фоне';

  @override
  String get playerBackgroundAudioLine =>
      'Звук видео продолжается, когда вы открываете другое приложение или выключаете экран';

  @override
  String get settingsCrashNotice => 'SkyStream закрылся из-за сбоя.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Сохранить отчет: $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Отправить отчет';

  @override
  String get settingsCrashNoticeSave => 'Сохранить отчет…';

  @override
  String get settingsResetAlso =>
      'Загрузки и входы в сервисы учета просмотров и debrid останутся. Аккаунты субтитров и ваши API-ключи будут удалены из приложения.';

  @override
  String get settingsResetConfirm => 'Сброс';

  @override
  String get settingsResetClearing => 'Очистка…';

  @override
  String get settingsResetDone => 'Настройки, закладки и история очищены.';

  @override
  String get settingsResetRefused =>
      'Не удалось сбросить. Ничего не изменилось.';

  @override
  String get settingsResetNeedsRoom =>
      'Возможно, нужно немного свободного места.';

  @override
  String get settingsResetPartly => 'Не всё удалось очистить.';

  @override
  String get settingsResetAgain =>
      'Перезапустите SkyStream и попробуйте еще раз. Возможно, нужно немного свободного места.';

  @override
  String get settingsFactoryStays =>
      'Готовые загрузки останутся на этом устройстве, но в SkyStream их больше не будет видно. После сброса SkyStream закроется. Откройте приложение снова, чтобы начать с чистого листа.';

  @override
  String get settingsFactorySure => 'Я понимаю, что это нельзя отменить';

  @override
  String get settingsFactoryStopped =>
      'Сброс остановлен. Незавершенные загрузки могли быть удалены, остальное не изменилось. Освободите место и попробуйте еще раз.';

  @override
  String get settingsFactoryDownloads =>
      'Не удалось удалить незавершенные загрузки.';

  @override
  String get settingsFactoryDownloadsOff =>
      'Загрузки снова заработают после перезапуска SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'Не удалось удалить данные входа: системное хранилище паролей заблокировано или не отвечает.';

  @override
  String get settingsFactoryRest => 'Удалить остальное';

  @override
  String get settingsFactoryRefused =>
      'Android не дал SkyStream удалить свои данные. Это можно сделать в настройках Android на странице приложения: «Хранилище», затем «Очистить данные».';

  @override
  String get settingsFactoryOpenSettings => 'Настройки Android';

  @override
  String get settingsFactoryDone =>
      'Готово. Откройте SkyStream снова, чтобы начать с чистого листа.';

  @override
  String get settingsFactoryUnfinished =>
      'Не всё удалось удалить. Возможно, какой-то файл еще открыт в другом приложении.';

  @override
  String get settingsResetOnly => 'Сбросить настройки';

  @override
  String get settingsResetOnlyLine =>
      'Настройки вернутся к значениям по умолчанию, а сохраненные вместе с ними данные входа будут удалены. Всё остальное останется.';

  @override
  String get settingsSearch => 'Поиск в настройках';

  @override
  String get settingsLogs => 'Журналы';

  @override
  String get settingsLogsNote =>
      'Что приложение делало в последнее время, сначала новое. Это войдет и в отчет, вместе с недавними сбоями и сведениями об устройстве. Здесь могут быть названия, сайты и имена папок; пароли и ключи убраны.';

  @override
  String get settingsLogsEmpty => 'Записей пока нет.';

  @override
  String get settingsReportSaveAs => 'Сохранить…';

  @override
  String get settingsReportSave => 'Сохранить отчет';

  @override
  String get settingsReportSaveLine => 'Текстовым файлом в Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Сохранено: $file';
  }

  @override
  String get settingsReportFailed => 'Не удалось создать отчет.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream не может записывать сюда файлы. Разрешите это в настройках устройства.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count лицензии',
      many: '$count лицензий',
      few: '$count лицензии',
      one: '$count лицензия',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Работает на Flutter';

  @override
  String get settingsLicencesUnread => 'Не удалось прочитать лицензии.';

  @override
  String get settingsStorage => 'Хранилище и сброс';

  @override
  String get settingsCacheNotCleared => 'Часть кэша не удалось очистить.';

  @override
  String updateYouHave(String version) {
    return 'У вас версия $version';
  }

  @override
  String get updateWhatsNew => 'Что нового';

  @override
  String get updateHide => 'Скрыть';

  @override
  String get updateHideLine => '«Назад» скроет это окно. Загрузка продолжится.';

  @override
  String updateReady(String version) {
    return 'Версия SkyStream $version готова к установке.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Установить можно здесь: $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'У SkyStream пока нет разрешения устанавливать приложения. Дайте его и попробуйте еще раз.';

  @override
  String get updateNotOpened => 'Установщик не открылся. Попробуйте еще раз.';

  @override
  String get updateGone => 'Скачанного файла больше нет. Скачайте его снова.';

  @override
  String get updateStopped => 'Загрузка прервалась. Попробуйте еще раз.';

  @override
  String get updateNoNetwork => 'Не удалось скачать обновление: нет сети.';

  @override
  String get updateDamaged => 'Файл поврежден. Попробуйте еще раз.';

  @override
  String updateNoRoom(String size) {
    return 'Недостаточно места: для обновления нужно $size.';
  }

  @override
  String get updateNoFile => 'В этом выпуске нет файла для вашего устройства.';

  @override
  String get updateOpenPage => 'Страница выпуска';

  @override
  String updateUpToDate(String when) {
    return 'Обновлений нет · проверено: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'Доступна версия SkyStream $version';
  }

  @override
  String updateComing(String percent) {
    return 'Загрузка · $percent';
  }

  @override
  String get updateReadyLine => 'Готово к установке';

  @override
  String get updateChecking => 'Проверка…';

  @override
  String get updateNeverChecked => 'Проверки еще не было';

  @override
  String get updateCheckNoNetwork => 'Не удалось проверить: нет сети';

  @override
  String get updateCheckNoAnswer => 'Не удалось проверить: GitHub не ответил';

  @override
  String get updateCheckTooMany =>
      'Не удалось проверить: слишком много запросов. Попробуйте позже.';

  @override
  String get updateCheckUnread =>
      'Не удалось проверить: ответ GitHub не читается';

  @override
  String get providersAllOff => 'Все ваши провайдеры выключены';

  @override
  String get providersAllOffBody => 'Включите их в разделе «Расширения».';

  @override
  String get playerKeepRunningChannel => 'Торренты в другом плеере';

  @override
  String get playerKeepRunningTitle => 'SkyStream продолжает работать';

  @override
  String get playerKeepRunningText =>
      'Другой плеер получает видео отсюда. «Стоп» прервет его и там.';

  @override
  String get playerKeepRunningStop => 'Стоп';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Это дополнение $system. Добавьте его в разделе «$page».',
      'other': 'Это репозиторий $system. Добавьте его в разделе «$page».',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Проверка…';

  @override
  String extHubCheckingOf(int done, int total) {
    return 'Проверка репозиториев: $done из $total…';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Обновляются $count провайдера…',
      many: 'Обновляются $count провайдеров…',
      few: 'Обновляются $count провайдера…',
      one: 'Обновляется $count провайдер…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Не в сети · установленные провайдеры работают';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count требуют внимания',
      many: '$count требуют внимания',
      few: '$count требуют внимания',
      one: '$count требует внимания',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Не удалось проверить: $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не удалось проверить $count репозитория',
      many: 'Не удалось проверить $count репозиториев',
      few: 'Не удалось проверить $count репозитория',
      one: 'Не удалось проверить $count репозиторий',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return '$count обновлено';
  }

  @override
  String get extHubUpToDate => 'Обновлений нет';

  @override
  String get extHubAutomatic => 'Автообновление провайдеров';

  @override
  String get extNotChecked => 'Проверки еще не было';

  @override
  String extChecked(String when) {
    return 'проверено $when';
  }

  @override
  String get extAgoNow => 'только что';

  @override
  String extAgoMinutes(int count) {
    return '$count мин назад';
  }

  @override
  String extAgoHours(int count) {
    return '$count ч назад';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дня назад',
      many: '$count дней назад',
      few: '$count дня назад',
      one: '$count день назад',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Установка…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Обновление до $version…';
  }

  @override
  String get extRowUpdating => 'Обновление…';

  @override
  String get extRowRemoving => 'Удаление…';

  @override
  String get extRowLoading => 'Загрузка…';

  @override
  String get extRowInstallFailed => 'Не удалось установить';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Не удалось обновить до $version';
  }

  @override
  String get extRowUpdateFailed => 'Не удалось обновить';

  @override
  String get extRowRemoveFailed => 'Не удалось удалить';

  @override
  String extRowUpdatedTo(String version) {
    return 'Обновлено до $version';
  }

  @override
  String get extRowUpdated => 'Обновлено';

  @override
  String get extRowRemoved => 'Удалено';

  @override
  String extRowNewer(String version) {
    return 'Доступна версия $version';
  }

  @override
  String extCheckRunning(String host) {
    return 'Проверка на $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'Не удалось открыть $host';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host блокирует это приложение';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host ведет на другой сайт';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host по-прежнему просит пройти проверку';
  }

  @override
  String get extCheckOutdated =>
      'Нужна более новая версия Android System WebView';

  @override
  String extCheckRefused(String host) {
    return '$host по-прежнему отклоняет это приложение';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host снова и снова просит пройти проверку';
  }

  @override
  String get extInstallCopy => 'Установить отсюда';

  @override
  String extInstallNamed(String name) {
    return 'Установить $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Установить отсюда: $name';
  }

  @override
  String get extNotInAnyRepository => 'Нет ни в одном репозитории';

  @override
  String get extBadgeDown => 'Сбой';

  @override
  String get extBadgeSlow => 'Медленно';

  @override
  String get extBadgeBeta => 'Бета';

  @override
  String get extBadgeNew => 'Новое';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString провайдера',
      many: '$countString провайдеров',
      few: '$countString провайдера',
      one: '$countString провайдер',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString установлено';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString нового',
      many: '$countString новых',
      few: '$countString новых',
      one: '$countString новое',
    );
    return '$_temp0';
  }

  @override
  String get extRepoEmpty => 'Список пуст';

  @override
  String get extRepoFailed => 'Не удалось загрузить';

  @override
  String extRepoFrom(String name) {
    return 'Из коллекции $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Подписка на $countString репозитория',
      many: 'Подписка на $countString репозиториев',
      few: 'Подписка на $countString репозитория',
      one: 'Подписка на $countString репозиторий',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'В репозиториях';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Поиск среди $countString провайдера',
      many: 'Поиск среди $countString провайдеров',
      few: 'Поиск среди $countString провайдеров',
      one: 'Поиск среди $countString провайдера',
      zero: 'Поиск провайдеров',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Нет провайдеров по запросу «$query»';
  }

  @override
  String get extNothingInstalled =>
      'Пока ничего не установлено. Откройте репозиторий ниже, чтобы установить провайдеров.';

  @override
  String get extFirstRunTitle =>
      'Добавьте репозиторий, чтобы получить провайдеров';

  @override
  String get extFirstRunBody =>
      'В репозиториях перечислены провайдеры, которые можно установить. Вставьте адрес или введите код.';

  @override
  String get extAddRepository => 'Добавить репозиторий';

  @override
  String get refreshRepository => 'Обновить';

  @override
  String extensionSystemOff(String system) {
    return 'Поддержка $system выключена';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Настройки · версия $version';
  }

  @override
  String get extFormProviders => 'Провайдеры';

  @override
  String get extFormNoneOn => 'Все провайдеры выключены';

  @override
  String get extFormAddress => 'Адрес сайта';

  @override
  String get extFormAddressOwn => 'Адрес из расширения';

  @override
  String get extFormAddressOther => 'Другой адрес…';

  @override
  String get extFormNothing => 'Здесь нечего настраивать.';

  @override
  String get extFormSwitchOn => 'Включите, чтобы увидеть все настройки.';

  @override
  String get extFormNotRunning => 'Расширение сейчас не запущено';

  @override
  String get extFormReading => 'Чтение настроек…';

  @override
  String extFormMissing(String reason) {
    return 'Возможно, показаны не все настройки: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Не сохранять изменения?';

  @override
  String get extFormDiscard => 'Не сохранять';

  @override
  String get extFormKeepEditing => 'Продолжить правку';

  @override
  String get extFormNotSaved =>
      'Не удалось сохранить. Ваши изменения остались здесь. Попробуйте еще раз.';

  @override
  String get extFormNoRoom =>
      'Не удалось сохранить: на устройстве нет места. Ваши изменения остались здесь. Освободите место и сохраните снова.';

  @override
  String get extFormSaved => 'Настройки сохранены';

  @override
  String extFormProvidersOff(int off, int all) {
    return 'Выключено провайдеров: $off из $all';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'Вместо вашей копии установится версия $version из репозитория $repoName, и дальше обновления будут приходить только из него.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Настройки этого расширения, включая пароли, останутся у нынешней копии и снова появятся, если вы вернетесь к ней. Новая копия начнет с чистого листа. Устанавливайте ее, только если доверяете репозиторию $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Продолжить с $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Продолжить с $time, где вы остановились на другом устройстве';
  }

  @override
  String extInstallFrom(String name) {
    return 'Установить из $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Обновления из';

  @override
  String get extDetailAlsoIn => 'Есть также в';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version (доступна $newer)';
  }

  @override
  String get extDetailAuthors => 'Авторы';

  @override
  String get extDetailLanguages => 'Языки';

  @override
  String get extDetailTypes => 'Типы';

  @override
  String get extDetailSize => 'Размер';

  @override
  String get extDetailPackage => 'ID пакета';

  @override
  String get extDetailUnlisted => 'Продолжит работать, но без обновлений';

  @override
  String extDetailUndo(String name) {
    return 'Чтобы вернуть, установите снова из репозитория $name';
  }

  @override
  String extRemoveBody(String name) {
    return 'Закладки из расширения $name останутся. Его настройки, включая пароли, будут храниться на этом устройстве, пока вы их не удалите.';
  }

  @override
  String get extForget => 'Удалить настройки';

  @override
  String extForgetTitle(String name) {
    return 'Удалить настройки расширения $name?';
  }

  @override
  String get extForgetBody =>
      'Всё, что это расширение сохранило на этом устройстве, будет удалено, включая пароли. После повторной установки оно начнет с чистого листа.';

  @override
  String extForgotten(String name) {
    return 'Настройки удалены: $name';
  }

  @override
  String extToastInstalled(String name) {
    return 'Установлено: $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'Обновлено: $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Не удалось установить: $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Не удалось обновить: $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Не удалось удалить: $name';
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
          'Репозиторий будет удален вместе с $countString установленными из него провайдерами.',
      many:
          'Репозиторий будет удален вместе с $countString установленными из него провайдерами.',
      few:
          'Репозиторий будет удален вместе с $countString установленными из него провайдерами.',
      one:
          'Репозиторий будет удален вместе с $countString установленным из него провайдером.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Репозиторий будет удален.';

  @override
  String get extRemoveRepoNothing => 'Из него ничего не установлено.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString провайдера останутся и будут получать обновления из репозитория $name.',
      many:
          '$countString провайдеров останутся и будут получать обновления из репозитория $name.',
      few:
          '$countString провайдера останутся и будут получать обновления из репозитория $name.',
      one:
          '$countString провайдер останется и будет получать обновления из репозитория $name.',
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
      other: '$countString провайдера останутся, но без обновлений.',
      many: '$countString провайдеров останутся, но без обновлений.',
      few: '$countString провайдера останутся, но без обновлений.',
      one: '$countString провайдер останется, но без обновлений.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'Настройки, включая пароли, останутся на этом устройстве.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'Подписка на коллекцию $name прекратится.';
  }

  @override
  String get extRemoveRepoChanged => 'За это время что-то изменилось.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'Установится версия $version из репозитория $repoName, и дальше обновления будут приходить только из него.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'То, что удаленная копия оставила на этом устройстве, включая пароли, доступно только ей: новая копия не сможет это прочитать. Устанавливайте ее, только если доверяете репозиторию $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Воспроизводит торренты по прямым ссылкам через ваш debrid-сервис.';

  @override
  String get debridNotPremium => 'Это не премиум-аккаунт';

  @override
  String debridCodeRefused(String service) {
    return '$service больше не принимает код';
  }

  @override
  String get debridCodeUnread => 'Сохраненный код сейчас не читается';

  @override
  String get debridStoreUnread => 'Защищенное хранилище сейчас не читается';

  @override
  String get debridService => 'Сервис';

  @override
  String get debridCode => 'Код';

  @override
  String get debridShowCode => 'Показать код';

  @override
  String debridCodeFrom(String page) {
    return 'Скопируйте его здесь: $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Введите свой код из $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Введите свой код из $service. Сохраненный сейчас не читается.';
  }

  @override
  String get debridCodeSaved => 'Код сохранен.';

  @override
  String get debridReplace => 'Заменить';

  @override
  String debridCodeWrong(String service) {
    return '$service сообщает, что код неверный. Скопируйте его еще раз со страницы аккаунта.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service слишком долго не отвечает.';
  }

  @override
  String get debridOffline => 'Похоже, вы не в сети.';

  @override
  String debridTrouble(String service) {
    return 'У $service сейчас неполадки.';
  }

  @override
  String debridTooMany(String service) {
    return 'Слишком много запросов к $service. Подождите минуту.';
  }

  @override
  String debridBlocked(String service) {
    return '$service не принимает эту сеть. Причиной может быть VPN или ваш интернет-провайдер.';
  }

  @override
  String debridLocked(String service) {
    return 'Этот аккаунт $service заблокирован.';
  }

  @override
  String debridSays(String service, String message) {
    return 'Ответ от $service: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return 'SkyStream не может прочитать ответ от $service. Попробуйте позже.';
  }

  @override
  String get debridNotSaved => 'Не удалось сохранить код. Диск переполнен?';

  @override
  String get debridNotDeleted => 'Не удалось удалить код. Диск переполнен?';

  @override
  String get debridCodeUnreadNote =>
      'Сохраненный код сейчас не читается. Пока это так, debrid не работает.';

  @override
  String get debridStoreUnreadNote =>
      'Защищенное хранилище сейчас не читается. Пока это так, сохраненный в нем код не работает.';

  @override
  String get debridDisconnectBody =>
      'Сохраненный код будет удален. Чтобы подключиться снова, его нужно будет ввести еще раз.';

  @override
  String get libraryReasonDebridSignIn => 'Войдите в свой debrid-сервис';

  @override
  String get libraryReasonDebridAccount =>
      'Ваш debrid-аккаунт сейчас больше ничего не принимает';

  @override
  String get libraryReasonDebridFetch =>
      'Ваш debrid-сервис не смог это получить';

  @override
  String get libraryDebridFetches => 'Ваш debrid-сервис это скачивает';

  @override
  String get libraryNoticeOpen => 'Откройте SkyStream, чтобы продолжить.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString загрузки',
      many: '$countString загрузок',
      few: '$countString загрузки',
      one: '$countString загрузка',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count загрузки завершены',
      many: '$count загрузок завершено',
      few: '$count загрузки завершены',
      one: '$count загрузка завершена',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count загрузки остановлены',
      many: '$count загрузок остановлено',
      few: '$count загрузки остановлены',
      one: '$count загрузка остановлена',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'Ожидание, пока освободится оперативная память';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Установить все ($countString)';
  }

  @override
  String get extAllInstalled => 'Всё установлено';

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

    return 'Установка: $atString из $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString ошибки',
      many: '$countString ошибок',
      few: '$countString ошибки',
      one: '$countString ошибка',
    );
    return '$_temp0';
  }

  @override
  String get extInstallStopped => 'Остановлено';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString из другого репозитория';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Установлено из $name';
  }

  @override
  String get extStopFollowing => 'Отписаться';

  @override
  String extStopFollowingAsk(String name) {
    return 'Отписаться от коллекции $name?';
  }

  @override
  String get extStopFollowingBody =>
      'Репозитории из этой коллекции останутся вместе с расширениями. Новые из нее больше не будут добавляться.';

  @override
  String get extCollectionBrought => 'Добавленные репозитории';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Еще $count репозитория из ее списка здесь нет.',
      many: 'Еще $count репозиториев из ее списка здесь нет.',
      few: 'Еще $count репозиториев из ее списка здесь нет.',
      one: 'Еще $count репозитория из ее списка здесь нет.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone =>
      'Здесь нет ни одного из ее репозиториев.';

  @override
  String get extAddHelp => 'Вставьте адрес или введите код.';

  @override
  String get extAddField => 'Адрес или код репозитория';

  @override
  String get extAddPaste => 'Вставить';

  @override
  String get extAddNothingToPaste => 'Нет текста для вставки';

  @override
  String get extAddAdd => 'Добавить';

  @override
  String get extAddAdding => 'Добавление…';

  @override
  String extAddReading(int done, int total) {
    return 'Репозитории: $done из $total…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Открыть «$page»';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'Добавлено: $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'Добавлено: $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Добавлено $count репозитория из коллекции $name',
      many: 'Добавлено $count репозиториев из коллекции $name',
      few: 'Добавлено $count репозитория из коллекции $name',
      one: 'Добавлен $count репозиторий из коллекции $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return 'Добавлены не все репозитории из коллекции $name: $count из $total';
  }

  @override
  String extAddAlready(String name) {
    return 'Уже добавлено · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Настройки, требуется внимание';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Обновлено: $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Обновлено: $first и $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count провайдера обновлены',
      many: '$count провайдеров обновлено',
      few: '$count провайдера обновлены',
      one: '$count провайдер обновлен',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Новый провайдер: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Новые провайдеры: $first и $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count нового провайдера',
      many: '$count новых провайдеров',
      few: '$count новых провайдера',
      one: '$count новый провайдер',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count расширения обновлены',
      many: '$count расширений обновлено',
      few: '$count расширения обновлены',
      one: '$count расширение обновлено',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Новое расширение: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Новые расширения: $first и $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count нового расширения',
      many: '$count новых расширений',
      few: '$count новых расширения',
      one: '$count новое расширение',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Неизвестно, для какого репозитория настройки этого расширения, поэтому новая копия сможет их прочитать, включая пароли. Устанавливайте ее, только если доверяете репозиторию $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Настройки этого расширения, включая пароли, предназначались для копии из репозитория $repoName, поэтому новая копия их получит. Устанавливайте ее, только если доверяете репозиторию $repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Настройки этого расширения, включая пароли, хранятся для копии из репозитория $source. Новая копия не сможет их прочитать. Устанавливайте ее, только если доверяете репозиторию $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Настройки этого расширения, включая пароли, останутся у нынешней копии. Новая копия получит те, что вы сделали раньше для копии из репозитория $repoName. Устанавливайте ее, только если доверяете репозиторию $repoName.';
  }

  @override
  String extKeptFrom(String source) {
    return 'Сохранены настройки для копии из репозитория $source. Эта копия не может их прочитать.';
  }

  @override
  String get extKeptOld =>
      'Прежние настройки сохранены, но неизвестно, для какого они репозитория. Эта копия не может их прочитать.';

  @override
  String get extKeptUse => 'Использовать здесь';

  @override
  String extKeptUseFrom(String source) {
    return 'Использовать настройки из $source';
  }

  @override
  String get extKeptUseOld => 'Использовать прежние настройки';

  @override
  String extKeptTitle(String name) {
    return 'Использовать здесь эти настройки $name?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Эта копия $name сможет прочитать то, что вы настроили для репозитория $source, включая пароли, а то, что вы настроили в ней самой, будет удалено. Соглашайтесь, только если доверяете репозиторию $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Неизвестно, для какого репозитория эти настройки. Эта копия $name сможет их прочитать, включая пароли, а то, что вы настроили в ней самой, будет удалено. Соглашайтесь, только если доверяете репозиторию $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return 'Теперь эти настройки использует $name';
  }

  @override
  String get titleChannelDetails => 'О канале';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Сейчас $quality. Качество $better слишком тяжелое для этого устройства.';
  }

  @override
  String get titleDownloadByDebrid => 'Ваш debrid-сервис скачает это';

  @override
  String get titleDownloadAllByDebrid => 'Ваш debrid-сервис скачает эти серии';

  @override
  String titleDebridRefused(String service) {
    return '$service не принимает код';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Введите его снова: $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Обновления теперь из $name';
  }

  @override
  String get extAboutProvider => 'Об этом провайдере';

  @override
  String extHubPaused(String system) {
    return 'Обновления ждут, пока вы включите $system';
  }

  @override
  String get extNuvioSwitch => 'Скрейперы Nuvio';

  @override
  String get extNuvioOn =>
      'Ищут источники фильмов и сериалов вместе с другими вашими расширениями.';

  @override
  String get extNuvioOff =>
      'Выключено: скрейперы не ищут источники. Ничего не удалено.';

  @override
  String get extLeftForgetOne => 'Удалить настройки';

  @override
  String get extLeftForget => 'Удалить настройки';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'От $countString провайдера остались настройки',
      many: 'От $countString провайдеров остались настройки',
      few: 'От $countString провайдеров остались настройки',
      one: 'От $countString провайдера остались настройки',
    );
    return '$_temp0';
  }

  @override
  String extLeftRow(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'остались настройки: $countString';
  }

  @override
  String extLeftTitle(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Удалить настройки $countString провайдера?',
      many: 'Удалить настройки $countString провайдеров?',
      few: 'Удалить настройки $countString провайдеров?',
      one: 'Удалить настройки $countString провайдера?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => 'Пароли тоже будут удалены. Это нельзя отменить.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Удалены настройки $countString провайдера',
      many: 'Удалены настройки $countString провайдеров',
      few: 'Удалены настройки $countString провайдеров',
      one: 'Удалены настройки $countString провайдера',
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
      other: 'Не удалось удалить настройки $countString провайдера',
      many: 'Не удалось удалить настройки $countString провайдеров',
      few: 'Не удалось удалить настройки $countString провайдеров',
      one: 'Не удалось удалить настройки $countString провайдера',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Удалять больше нечего: настроек не осталось';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Обновляются $countString расширения…',
      many: 'Обновляются $countString расширений…',
      few: 'Обновляются $countString расширения…',
      one: 'Обновляется $countString расширение…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions =>
      'Не в сети · установленные расширения работают';

  @override
  String get extHubAutomaticExtensions => 'Автообновление расширений';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString расширения',
      many: '$countString расширений',
      few: '$countString расширения',
      one: '$countString расширение',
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
      other: 'Поиск среди $countString расширения',
      many: 'Поиск среди $countString расширений',
      few: 'Поиск среди $countString расширений',
      one: 'Поиск среди $countString расширения',
      zero: 'Поиск расширений',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Нет расширений по запросу «$query»';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Пока ничего не установлено. Откройте репозиторий ниже, чтобы установить расширения.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Добавьте репозиторий, чтобы получить расширения';

  @override
  String get extFirstRunExtensionsBody =>
      'В репозиториях перечислены расширения, которые можно установить. Вставьте адрес или введите код.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Репозиторий будет удален вместе с $countString установленными из него расширениями.',
      many:
          'Репозиторий будет удален вместе с $countString установленными из него расширениями.',
      few:
          'Репозиторий будет удален вместе с $countString установленными из него расширениями.',
      one:
          'Репозиторий будет удален вместе с $countString установленным из него расширением.',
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
      other: '$countString расширения останутся, но без обновлений.',
      many: '$countString расширений останутся, но без обновлений.',
      few: '$countString расширения останутся, но без обновлений.',
      one: '$countString расширение останется, но без обновлений.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'Об этом расширении';

  @override
  String get extAboutScraper => 'Об этом скрейпере';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Закладки из расширения $name останутся.';
  }

  @override
  String get extAddHelpLink =>
      'Вставьте адрес или ссылку cloudstreamrepo:// либо введите код.';

  @override
  String get extAddsRepositories => 'Добавляет репозитории';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names и еще $countString';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'Готова версия $version. Она установится, когда вы включите $system.';
  }

  @override
  String extAddedBy(String name) {
    return 'Добавлено расширением $name';
  }

  @override
  String extOpenSite(String host) {
    return 'Открыть $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Поддержка ($countString)';
  }

  @override
  String get extWindowOpening => 'Открытие настроек…';

  @override
  String get extWindowOpeningMessages => 'Открытие сообщений…';

  @override
  String get extWindowNone => 'Окна настроек больше нет';

  @override
  String get extWindowNoMessages => 'Сообщений больше нет';

  @override
  String get extWindowNotOpened => 'Не удалось открыть окно';

  @override
  String get extWindowApplying => 'Применение настроек…';

  @override
  String get extWindowApplied => 'Настройки применены';

  @override
  String get extWindowNotApplied => 'Сохранено, но теперь не загружается';

  @override
  String get extWindowStopped => 'Окно закрылось из-за сбоя';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'У этого устройства мало оперативной памяти: одна загрузка и одно соединение';

  @override
  String get extFormPassword => 'Пароль сохранен';

  @override
  String get extFormPasswordShut => 'Пароль сохранен, но сейчас не читается';

  @override
  String get extFormPasswordLost => 'Сохраненный пароль больше не читается';

  @override
  String get extFormPasswordReplace => 'Заменить';

  @override
  String get extFormPasswordRemove => 'Удалить';

  @override
  String get extFormPasswordGoes => 'Удалится при сохранении';

  @override
  String get extFormPasswordEmpty =>
      'Оставьте поле пустым, чтобы пароль не изменился.';

  @override
  String get extFormNoNumber => 'Это не число';

  @override
  String get extFormNotChosen => 'Не выбрано';

  @override
  String get extFormDefaults => 'Значения по умолчанию';

  @override
  String get extFormShut =>
      'Сохраненный пароль сейчас не читается: защищенное хранилище устройства не отвечает. Пока это так, скрейпер не работает.';

  @override
  String get extFormLost =>
      'Часть сохраненных настроек больше не читается на этом устройстве. Скрейпер не будет работать, пока вы не введете их снова и не сохраните.';

  @override
  String get extFormKeyShut =>
      'Не удалось сохранить: защищенное хранилище устройства не отвечает. Ваши изменения остались здесь. Повторите попытку или выберите «Всё равно сохранить»: тогда остальные сохраненные пароли скрейперов придется ввести заново.';

  @override
  String get extFormUnread =>
      'Сохраненные настройки сейчас не читаются. Они никуда не делись.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. Сохраненные настройки никуда не делись.';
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
      many: '$countString скрейперов',
      few: '$countString скрейпера',
      one: '$countString скрейпер',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString включено';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString удалено';
  }

  @override
  String get extNotCheckedNow => 'не проверено';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Поиск среди $countString скрейпера',
      many: 'Поиск среди $countString скрейперов',
      few: 'Поиск среди $countString скрейперов',
      one: 'Поиск среди $countString скрейпера',
      zero: 'Поиск скрейперов',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Нет скрейперов по запросу «$query»';
  }

  @override
  String get extNothingOn =>
      'Ни один скрейпер не включен. Откройте репозиторий ниже и включите нужные.';

  @override
  String get extFirstRunScrapersTitle =>
      'Добавьте репозиторий, чтобы получить скрейперы';

  @override
  String get extFirstRunScrapersBody =>
      'В репозиториях перечислены скрейперы, которые можно включить. Вставьте адрес репозитория.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Обновляются $countString скрейпера…',
      many: 'Обновляются $countString скрейперов…',
      few: 'Обновляются $countString скрейпера…',
      one: 'Обновляется $countString скрейпер…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Не в сети · скрейперы остаются как есть';

  @override
  String get extHubAutomaticScrapers => 'Автообновление скрейперов';

  @override
  String get extTest => 'Тест';

  @override
  String get extTesting => 'Идет тест…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString источника',
      many: '$countString источников',
      few: '$countString источника',
      one: '$countString источник',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'до ${height}p';
  }

  @override
  String get extTestNone => 'Для тестового фильма источников нет';

  @override
  String get extTestNoneWhy =>
      'Если сайт небольшой или региональный, этого фильма там может просто не быть';

  @override
  String get extTestFailed => 'Тест не удался';

  @override
  String extTestFailedWhy(String reason) {
    return 'Тест не удался: $reason';
  }

  @override
  String get extPasswordMissing => 'Нет пароля';

  @override
  String get extPasswordMissingWhy =>
      'Сохраненный пароль не читается на этом устройстве. Введите его снова в настройках.';

  @override
  String extLeftOut(String name) {
    return 'Не работает вместе с $name';
  }

  @override
  String get extLeftOutWhy =>
      'Включен может быть только один из двух. Чтобы использовать этот, выключите другой';

  @override
  String get extBadgeOffByDefault => 'Выкл. по умолчанию';

  @override
  String get extBadgeLimited => 'Ограничен';

  @override
  String get extBadgeNotHere => 'Здесь не работает';

  @override
  String get extMarkOffByDefault =>
      'Автор оставил его выключенным, пока вы сами его не включите';

  @override
  String get extMarkLimited => 'По словам автора, находит мало источников';

  @override
  String get extMarkNotHere =>
      'Автор сделал его для других устройств, поэтому здесь его нельзя включить';

  @override
  String get extDetailFormats => 'Форматы';

  @override
  String get extTurnAllOn => 'Включить все';

  @override
  String get extTurnAllOff => 'Выключить все';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Включено $countString скрейпера',
      many: 'Включено $countString скрейперов',
      few: 'Включено $countString скрейпера',
      one: 'Включен $countString скрейпер',
      zero: 'Все уже были включены',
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
      other: 'Выключено $countString скрейпера',
      many: 'Выключено $countString скрейперов',
      few: 'Выключено $countString скрейпера',
      one: 'Выключен $countString скрейпер',
      zero: 'Все уже были выключены',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Скрейперы из этого репозитория будут удалены с устройства вместе с настройками и паролями. Настройки, которые использует и скрейпер из другого репозитория, останутся.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Из удаляемых скрейперов включено $countString.',
      many: 'Из удаляемых скрейперов включено $countString.',
      few: 'Из удаляемых скрейперов включено $countString.',
      one: 'Из удаляемых скрейперов включен $countString.',
      zero: 'Из удаляемых скрейперов ни один не включен.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress => 'Вставьте адрес манифеста репозитория Nuvio.';

  @override
  String get extAddFieldAddress => 'Адрес репозитория';

  @override
  String get libraryFolderLost =>
      'Сохранится в файлах SkyStream. Прежняя папка для загрузок больше недоступна приложению.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Не удалось перенести настройки.',
      'secrets': 'Не удалось перенести данные входа.',
      'history': 'Не удалось перенести историю просмотров.',
      'library': 'Не удалось перенести закладки.',
      'downloads': 'Не удалось перенести загрузки.',
      'extensionData': 'Не удалось перенести данные расширений.',
      'extensions': 'Не удалось перенести расширения.',
      'other': 'Не удалось перенести часть библиотеки.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Повторите попытку или пропустите эту часть. Она останется на этом устройстве.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Перенос остановился на настройках.',
      'secrets': 'Перенос остановился на данных входа.',
      'history': 'Перенос остановился на истории просмотров.',
      'library': 'Перенос остановился на закладках.',
      'downloads': 'Перенос остановился на загрузках.',
      'extensionData': 'Перенос остановился на данных расширений.',
      'extensions': 'Перенос остановился на расширениях.',
      'other': 'Перенос остановился на части библиотеки.',
    });
    return '$_temp0 Повторите попытку или пропустите эту часть. Она останется на этом устройстве.';
  }

  @override
  String get migrationStoppedAgain =>
      'Повторите попытку или пропустите всё остальное. Оно останется на этом устройстве.';

  @override
  String get migrationNoRoom => 'На этом устройстве не осталось места.';

  @override
  String get migrationNoRoomHint =>
      'Освободите место и попробуйте еще раз. Или откройте SkyStream сейчас: перенос повторится при следующем запуске.';

  @override
  String get migrationNoRoomOnly => 'Освободите место и попробуйте еще раз.';

  @override
  String get migrationNotRead => 'Обновление библиотеки не завершилось.';

  @override
  String get migrationNotReadHint =>
      'Попробуйте еще раз. Или откройте SkyStream сейчас: перенос повторится при следующем запуске.';

  @override
  String get migrationTryAgain => 'Повторить';

  @override
  String get migrationContinue => 'Пропустить часть';

  @override
  String get migrationContinueRest => 'Пропустить всё';

  @override
  String get migrationNotNow => 'Не сейчас';

  @override
  String get importNewsTitle => 'Не всё удалось перенести из старой версии';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Настройки',
      'secrets': 'Данные входа',
      'history': 'История просмотров',
      'library': 'Закладки',
      'downloads': 'Загрузки',
      'extensionData': 'Данные расширений',
      'extensions': 'Расширения',
      'other': 'Часть библиотеки',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'Данные старой версии остались на этом устройстве. Повторите попытку сейчас или позже: $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count расширения нужно установить заново',
      many: '$count расширений нужно установить заново',
      few: '$count расширения нужно установить заново',
      one: '$count расширение нужно установить заново',
    );
    return '$_temp0 в разделе «$settings».';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Если вы входили в сервисы учета просмотров, войдите в них снова: $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'У ваших расширений нет подборок для главной. Ищите фильмы и сериалы в разделах «Обзор» и «Поиск».';

  @override
  String get extAddonsTitle => 'Ваши дополнения';

  @override
  String get extAddonsOrder =>
      'Опрашиваются в этом порядке. Сведения о фильме или сериале дает первое дополнение, у которого они есть.';

  @override
  String get extAddonsNone =>
      'Дополнений пока нет. Добавьте дополнение по адресу или выберите ниже.';

  @override
  String get extAddonLink => 'Ссылка на дополнение';

  @override
  String get extAddonHelp =>
      'Вставьте адрес дополнения или его ссылку stremio://. Если дополнение настраивается на сайте, скопируйте там ссылку с кнопки Install.';

  @override
  String get extAddonCatalogs => 'Каталоги';

  @override
  String extAddonAnswered(String when) {
    return 'Ответ получен $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Нет ответа ($when): $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Не настроено';

  @override
  String get extAddonOffHelps =>
      'Выключено. Сведения и поиск для других дополнений работают.';

  @override
  String get extAddonSetUp => 'Настроить';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Настроить $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Настройте дополнение на телефоне или компьютере: $host. Затем добавьте полученную ссылку.';
  }

  @override
  String get extAddonConfigure => 'Настроить в браузере';

  @override
  String get extAddonAgain => 'Добавить снова';

  @override
  String extAddonAgainNamed(String name) {
    return 'Добавить $name снова';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Приоритет: $place из $count';
  }

  @override
  String get extAddonMoveUp => 'Поднять';

  @override
  String get extAddonMoveDown => 'Опустить';

  @override
  String get extAddonCheck => 'Проверить дополнение';

  @override
  String get extAddonHelps => 'Помогать другим дополнениям';

  @override
  String get extAddonHelpsLine =>
      'Дает сведения и поиск там, где у других дополнений их нет. Без этого некоторые фильмы и сериалы не откроются.';

  @override
  String get extAddonRemoveBody =>
      'Каталоги и источники дополнения исчезнут. Сохраненные из него фильмы и сериалы останутся и откроются, если есть в другом дополнении.';

  @override
  String get extAddonRemoveHelps =>
      'Сведения и поиск для других дополнений продолжат работать.';

  @override
  String extAddonReplaced(String name) {
    return 'Обновлено: $name. Новая настройка заменила старую.';
  }

  @override
  String get extAddonServer => 'Сервер';

  @override
  String get extAddonGives => 'Что дает';

  @override
  String get extAddonAbout => 'Об этом дополнении';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Поиск среди $count дополнения',
      many: 'Поиск среди $count дополнений',
      few: 'Поиск среди $count дополнений',
      one: 'Поиск среди $count дополнения',
      zero: 'Поиск дополнений',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Нет дополнений по запросу «$query»';
  }

  @override
  String get extAboutCinemeta =>
      'Списки фильмов и сериалов от самого Stremio со сведениями о них';

  @override
  String get extAboutOpenSubtitles => 'Субтитры на многих языках';

  @override
  String get extDiscoverTitle => 'Список Stremio';

  @override
  String extDiscoverFailed(String reason) {
    return 'Список Stremio не загрузился: $reason';
  }

  @override
  String get extDiscoverEmpty => 'Список Stremio сейчас пуст.';

  @override
  String get extDiscoverOffline =>
      'Вы не в сети. Попробуйте, когда появится соединение.';

  @override
  String get extDiscoverUnread =>
      'Не удалось прочитать список Stremio. Попробуйте позже.';

  @override
  String extHubCheckingAddons(int done, int total) {
    return 'Проверка дополнений: $done из $total…';
  }

  @override
  String get extHubOfflineAddons => 'Не в сети · дополнениям нужно соединение';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не удалось проверить $count дополнения',
      many: 'Не удалось проверить $count дополнений',
      few: 'Не удалось проверить $count дополнения',
      one: 'Не удалось проверить $count дополнение',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Автообновление дополнений';

  @override
  String get extUpdateWebView => 'Обновить WebView';

  @override
  String get libraryAllDownloads => 'Все загрузки';

  @override
  String extHomeShows(String name) {
    return 'На главной теперь $name';
  }

  @override
  String get extAddonOnExplore => 'Его каталоги — в разделе «Обзор»';

  @override
  String get extensionPageAsks => 'Веб-страница';

  @override
  String get extListInstalled => 'Все установленные';

  @override
  String get extReposInUse => 'Используются';

  @override
  String get extReposMore => 'Другие репозитории';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Поиск среди $countString репозитория',
      many: 'Поиск среди $countString репозиториев',
      few: 'Поиск среди $countString репозиториев',
      one: 'Поиск среди $countString репозитория',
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

    return 'Установлено: $countString из $totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Включено: $countString из $totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service не принимает ваш ключ. Введите его снова: $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service не принимает ваше имя или пароль. Введите их снова: $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Подписки на списки';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Сейчас $quality. Для качества $better соединение слишком медленное.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Сейчас источник $source. Источник $before загружался слишком медленно.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Этот источник загружается слишком медленно. Другие: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Смотреть на устройстве $name';
  }

  @override
  String playOnSent(String name) {
    return 'Отправлено на устройство $name';
  }

  @override
  String playOnNotReached(String name) {
    return 'Устройство $name не отвечает. Откройте на нем SkyStream; оба устройства должны быть в одной сети Wi-Fi.';
  }

  @override
  String playOnRefused(String name) {
    return 'Не удалось открыть это название на устройстве $name.';
  }

  @override
  String get phoneRemote => 'Телефон как пульт';

  @override
  String get phoneRemoteLineHere =>
      'Управление SkyStream на этом устройстве с телефона';

  @override
  String get phoneRemoteLinePhone =>
      'Управление SkyStream на телевизоре или компьютере';

  @override
  String get remoteAllow => 'Разрешить телефонам управлять SkyStream';

  @override
  String get remoteAllowLine => 'По домашней сети, без интернета';

  @override
  String get remoteStepNetwork => 'Подключите телефон к той же домашней сети.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'На телефоне откройте SkyStream, затем $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Выберите там устройство $name и введите этот код:';
  }

  @override
  String get remoteScan => 'Или отсканируйте этот QR-код камерой телефона.';

  @override
  String get remoteQrCode => 'QR-код для подключения телефона';

  @override
  String remoteAddressHere(String address) {
    return 'Телефон не находит это устройство? Введите на телефоне адрес: $address';
  }

  @override
  String get remoteCodeSpent => 'Слишком много раз введен неверный код.';

  @override
  String get remotePhones => 'Телефоны';

  @override
  String get remotePhoneUnnamed => 'Телефон';

  @override
  String get remoteForgetPhone =>
      'Телефон не сможет управлять SkyStream на этом устройстве, пока вы снова его не подключите.';

  @override
  String get remoteForgetDevice =>
      'С этого телефона нельзя будет управлять устройством, пока вы снова его не подключите.';

  @override
  String get remoteNotSeen =>
      'Телефоны не могут сами найти это устройство. Введите его адрес на телефоне.';

  @override
  String get remoteNotAllowed =>
      'У SkyStream нет разрешения искать устройства в вашей сети. Дайте его в настройках этого устройства, в разделе «Локальная сеть».';

  @override
  String get remoteNotOpened => 'Не удалось включить управление с телефона.';

  @override
  String get remoteNoNetwork => 'Это устройство не подключено к домашней сети.';

  @override
  String get remoteWindows =>
      'Телефоны не подключаются? Выберите для этой сети в Windows тип «Частная сеть». Если это не поможет, администратор должен разрешить SkyStream в брандмауэре.';

  @override
  String get remoteYourDevices => 'Ваши устройства';

  @override
  String get remoteNearby => 'В этой сети';

  @override
  String get remoteLooking => 'Ищем телевизоры и компьютеры…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'На телевизоре или компьютере откройте SkyStream, затем $settings › $page и включите там управление. Оба устройства должны быть в одной сети Wi-Fi. Сети, где устройства отделены друг от друга, например в отелях, не подойдут.';
  }

  @override
  String get remoteTypeAddress => 'Ввести адрес';

  @override
  String get remoteTypeAddressLine =>
      'Он показан на телевизоре или компьютере под кодом';

  @override
  String get remoteAddress => 'Адрес';

  @override
  String get remoteAddressWrong => 'Это не адрес в домашней сети';

  @override
  String get remoteNobodyThere => 'SkyStream не отвечает по этому адресу';

  @override
  String remoteCodeHelp(String name) {
    return 'Введите шесть цифр с экрана устройства $name.';
  }

  @override
  String get remoteConnect => 'Подключить';

  @override
  String remoteInvite(String name) {
    return 'Подключить этот телефон к устройству $name?';
  }

  @override
  String get remoteInviteBody => 'Телефон сможет управлять там SkyStream.';

  @override
  String remoteInviteKnown(String name) {
    return 'Устройство $name уже подключено. Подключайте его снова, только если вы сейчас отсканировали код с его экрана.';
  }

  @override
  String get remoteWrongCode =>
      'Неверный код. Посмотрите на экран и введите код еще раз.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return 'Устройство $name сейчас не показывает код. Откройте на нем $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return 'Устройство $name занято другим телефоном. Попробуйте еще раз чуть позже.';
  }

  @override
  String remoteForgotten(String name) {
    return 'Устройство $name больше не помнит этот телефон. Подключите его снова.';
  }

  @override
  String remoteVersions(String name) {
    return 'Обновите SkyStream на этом телефоне и на устройстве $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Подключение к устройству $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Идет на устройстве $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Ищем «$title»…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'В ваших расширениях нет «$title».';
  }

  @override
  String get remoteButtons => 'Кнопки';

  @override
  String get remoteKeyboard => 'Клавиатура';

  @override
  String remoteTypeOn(String name) {
    return 'Ввод на устройстве $name';
  }

  @override
  String get remoteTypeHidden => 'То, что там уже введено, здесь не показано.';

  @override
  String get remoteUp => 'Вверх';

  @override
  String get remoteDown => 'Вниз';

  @override
  String get profiles => 'Профили';

  @override
  String get profilesLine => 'У каждого своя история и свои закладки';

  @override
  String get profilesNote =>
      'У каждого профиля своя история, свои закладки и аккаунты сервисов учета просмотров.';

  @override
  String get profilesSwitch =>
      'Чтобы сменить профиль, нажмите на картинку вверху страницы «Главная».';

  @override
  String get profileSwitch => 'Сменить профиль';

  @override
  String get profileWho => 'Кто смотрит?';

  @override
  String get profileAdd => 'Добавить профиль';

  @override
  String get profilesEdit => 'Изменить профили';

  @override
  String get profileEdit => 'Изменить профиль';

  @override
  String get profileFirst => 'Профиль 1';

  @override
  String profileLocked(String name) {
    return '$name, нужен PIN-код';
  }

  @override
  String get profileName => 'Имя';

  @override
  String get profileNameNeeded => 'Введите имя';

  @override
  String profileNameLong(int count) {
    return 'Не больше $count символов';
  }

  @override
  String profilesFull(int count) {
    return 'На этом устройстве может быть не больше $count профилей';
  }

  @override
  String get profilePin => 'PIN-код';

  @override
  String get profilePinAsked => 'Запрашивается при открытии этого профиля';

  @override
  String get profilePinChange => 'Изменить PIN-код';

  @override
  String profilePinOf(String name) {
    return 'PIN-код профиля $name';
  }

  @override
  String get profilePinChoose => 'Придумайте PIN-код';

  @override
  String get profilePinAgain => 'Введите его еще раз';

  @override
  String get profilePinDiffers =>
      'PIN-коды не совпадают. Придумайте PIN-код заново.';

  @override
  String get profilePinNote => 'Четыре цифры';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Неверный PIN-код. Осталось $count попытки',
      many: 'Неверный PIN-код. Осталось $count попыток',
      few: 'Неверный PIN-код. Осталось $count попытки',
      one: 'Неверный PIN-код. Осталась $count попытка',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Слишком много неверных PIN-кодов. Попробуйте снова через $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return 'Введено цифр: $count из $all';
  }

  @override
  String get profilePinDelete => 'Удалить последнюю цифру';

  @override
  String get profilePinForgot => 'Забыли PIN-код?';

  @override
  String profileForgetTitle(String name) {
    return 'Удалить профиль $name с этого устройства?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Очистить профиль $name на этом устройстве?';
  }

  @override
  String get profileForgetBody =>
      'Забытый PIN-код нельзя узнать или обойти. На этом устройстве будут удалены история профиля, его закладки, отметки о просмотре и данные для входа в сервисы учета просмотров.';

  @override
  String get profileForget => 'Удалить';

  @override
  String get profileEmpty => 'Очистить';

  @override
  String get profileDelete => 'Удалить профиль';

  @override
  String profileDeleteTitle(String name) {
    return 'Удалить профиль $name?';
  }

  @override
  String get profilesResetOthers =>
      'Остальные профили на этом устройстве будут удалены вместе со всем, что в них есть.';

  @override
  String get profileDeleteBody =>
      'Будут удалены история профиля, его закладки, отметки о просмотре и данные для входа в сервисы учета просмотров, а если они синхронизируются, то и на других ваших устройствах.';

  @override
  String get profileKeptApart => 'Хранится отдельно';

  @override
  String get profileOwnHistory => 'История, закладки, отметки о просмотре';

  @override
  String get profileOwnHistoryNote => 'У каждого профиля свои';

  @override
  String get profileOwnTrackers => 'Аккаунты сервисов учета просмотров';

  @override
  String get profileShared =>
      'Расширения, загрузки и настройки приложения общие для всех на этом устройстве.';

  @override
  String get profilePinIsALock =>
      'PIN-код не дает другим открыть профиль. Он ничего не шифрует.';

  @override
  String get profileFaceSmile => 'Улыбка';

  @override
  String get profileFaceLaugh => 'Смех';

  @override
  String get profileFaceShades => 'Темные очки';

  @override
  String get profileFaceSurprise => 'Удивление';

  @override
  String get profileFaceSquint => 'Зажмуренные глаза';

  @override
  String get profileFaceWink => 'Подмигивание';

  @override
  String get profileFaceSleep => 'Сон';

  @override
  String get profileFaceTongue => 'Высунутый язык';

  @override
  String get backupAndSync => 'Резервная копия и синхронизация';

  @override
  String get backupAndSyncLine =>
      'Сохранить данные в файл или вернуть их из него';

  @override
  String get backupAndSyncLineBoth =>
      'Ваши данные на всех устройствах или в файле';

  @override
  String get backup => 'Резервная копия';

  @override
  String get backupSave => 'Сохранить копию';

  @override
  String get backupSaveLine =>
      'История, закладки, расширения и настройки в одном файле';

  @override
  String get backupRestoreFrom => 'Восстановить из файла';

  @override
  String get backupRestoreFromLine => 'Сначала вы увидите, что в нем есть';

  @override
  String get backupUndo => 'Отменить последнее восстановление';

  @override
  String get backupUndoLine => 'Можно, пока SkyStream не закрыт';

  @override
  String get backupProtect => 'Защитить паролем';

  @override
  String get backupOpenNote =>
      'Прочитать этот файл сможет любой, у кого он есть. Поэтому данные для входа, API-ключи, адреса дополнений и всё, что сохранили расширения, в него не попадут.';

  @override
  String get backupSealedNote =>
      'В файл попадет всё, включая данные для входа. Без пароля его никто не откроет. Сбросить пароль невозможно.';

  @override
  String get backupPasswordAgain => 'Пароль еще раз';

  @override
  String backupPasswordShort(int count) {
    return 'Не меньше $count символов';
  }

  @override
  String get backupPasswordDiffers => 'Пароли не совпадают';

  @override
  String get backupNobody => 'Отметьте хотя бы один профиль';

  @override
  String get backupSaveShort =>
      'Часть данных для входа или ключей не удалось прочитать, в файле их нет.';

  @override
  String get backupSaved => 'Резервная копия сохранена';

  @override
  String get backupSaveFailed => 'Не удалось сохранить резервную копию';

  @override
  String backupNoneFound(String folder) {
    return 'SkyStream не видит резервных копий в папке $folder';
  }

  @override
  String get backupOtherFile => 'Выбрать другой файл';

  @override
  String get backupNoWindow => 'На этом устройстве нет окна для выбора файла.';

  @override
  String get backupNotOne => 'Этот файл — не резервная копия SkyStream.';

  @override
  String get backupNewer =>
      'Эта резервная копия создана в более новой версии SkyStream. Сначала обновите приложение.';

  @override
  String get backupDamaged => 'Эта резервная копия повреждена или неполная.';

  @override
  String get backupTooLarge => 'Файл слишком большой для резервной копии.';

  @override
  String get backupOpenHelp =>
      'Эта резервная копия защищена. Введите пароль, с которым ее сохранили.';

  @override
  String get backupOpen => 'Открыть резервную копию';

  @override
  String get backupWrongPassword => 'К этой копии пароль не подходит';

  @override
  String get backupRestore => 'Восстановить';

  @override
  String backupFrom(String system, String date) {
    return 'Резервная копия SkyStream: $system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'Резервная копия SkyStream, $date';
  }

  @override
  String get backupTrust =>
      'Восстанавливайте только ту копию, которую сделали сами или которой доверяете.';

  @override
  String get backupHistory => 'История и отметки о просмотре';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count названия',
      many: '$count названий',
      few: '$count названия',
      one: '$count название',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count серии',
      many: '$count серий',
      few: '$count серии',
      one: '$count серия',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count репозитория',
      many: '$count репозиториев',
      few: '$count репозитория',
      one: '$count репозиторий',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Плеер, субтитры, сеть и другое';

  @override
  String get backupAccountsHold => 'Данные для входа, пароли и API-ключи';

  @override
  String get backupAccountsNone => 'Только в резервной копии с паролем';

  @override
  String get backupNone => 'В этой копии нет';

  @override
  String get backupHere => 'Текущие данные на этом устройстве';

  @override
  String get backupKeep => 'Оставить и добавить';

  @override
  String get backupKeepNote =>
      'Всё, что здесь есть, останется. Если что-то есть и здесь, и в копии, останется более новое.';

  @override
  String get backupReplace => 'Заменить';

  @override
  String get backupNotWhole =>
      'Часть этого файла отсутствует или не читается. Поэтому данные из него можно только добавить к тому, что есть здесь, ничего не заменяя.';

  @override
  String get backupReplaceNote =>
      'Всё отмеченное станет таким, как в резервной копии. То, чего в копии нет, будет удалено с этого устройства.';

  @override
  String get backupReplaceTitle => 'Заменить то, что здесь есть?';

  @override
  String get backupCanUndo => 'Это можно отменить, пока SkyStream не закрыт.';

  @override
  String get backupRestored => 'Резервная копия восстановлена';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Добавлено $count записи',
      many: 'Добавлено $count записей',
      few: 'Добавлено $count записи',
      one: 'Добавлена $count запись',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Изменено $count',
      many: 'Изменено $count',
      few: 'Изменено $count',
      one: 'Изменена $count',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Удалено $count',
      many: 'Удалено $count',
      few: 'Удалено $count',
      one: 'Удалена $count',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Всё это здесь уже было.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не удалось прочитать $count записи.',
      many: 'Не удалось прочитать $count записей.',
      few: 'Не удалось прочитать $count записи.',
      one: 'Не удалось прочитать $count запись.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Добавьте эти репозитории и дополнения снова сами, их адресов в файле нет: $names';
  }

  @override
  String get backupStartsAnew =>
      'Сейчас SkyStream перезапустится, чтобы восстановленные данные для входа заработали.';

  @override
  String get backupRestoreFailed =>
      'Восстановлено не всё. Повторите попытку или отмените восстановление в разделе «Резервная копия и синхронизация».';

  @override
  String get backupUndoTitle => 'Отменить последнее восстановление?';

  @override
  String get backupUndoBody =>
      'Всё, что добавила или изменила резервная копия, станет таким, как было до восстановления. Ваши изменения после него останутся. Установленные расширения тоже останутся.';

  @override
  String get backupUndoKeepsAccounts =>
      'Данные для входа останутся такими, как сейчас, потому что перед восстановлением удалось прочитать не все из них.';

  @override
  String get backupUndone => 'Восстановление отменено';

  @override
  String get collections => 'Подборки';

  @override
  String get collectionsAllBookmarks => 'Все закладки';

  @override
  String get collectionNew => 'Новая подборка';

  @override
  String get collectionAdd => 'Добавить в подборку';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count названия',
      many: '$count названий',
      few: '$count названия',
      one: '$count название',
      zero: 'Пока нет названий',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Название';

  @override
  String collectionNameFault(int count) {
    return 'Введите название подборки, не больше $count символов.';
  }

  @override
  String get collectionRename => 'Переименовать';

  @override
  String get collectionChangeOrder => 'Изменить порядок';

  @override
  String get collectionOrderByRemote =>
      'Нажмите OK на названии, переместите его стрелками и снова нажмите OK.';

  @override
  String get fieldPressOk => 'Нажмите OK для ввода';

  @override
  String get collectionOrderByHand =>
      'Перетащите названия, чтобы расставить их в нужном порядке.';

  @override
  String collectionPlace(int number, int count) {
    return '$number из $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Удалить подборку «$name»?';
  }

  @override
  String get collectionDeleteKeeps =>
      'Все названия из нее останутся в закладках.';

  @override
  String get collectionTakeOut => 'Удалить из этой подборки';

  @override
  String collectionAdded(String name) {
    return 'Добавлено в подборку «$name»';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Удалено из подборки «$name»';
  }

  @override
  String get collectionEmpty =>
      'Чтобы добавить название, выберите «Добавить в подборку» в его меню.';

  @override
  String get sync => 'Синхронизация';

  @override
  String get syncLine =>
      'История, закладки, отметки о просмотре, расширения и настройки. Всё шифруется до отправки с этого устройства.';

  @override
  String get syncLater =>
      'Сервер сейчас недоступен. Приложение само попробует снова.';

  @override
  String get syncWaiting =>
      'Подключено. Откройте SkyStream и на другом своем устройстве, чтобы его данные появились здесь.';

  @override
  String get syncGone =>
      'Синхронизация прекращена: ее завершили на другом устройстве или этим устройством долго не пользовались. Всё, что есть здесь, останется. Чтобы продолжить, снова включите синхронизацию или введите код.';

  @override
  String get syncTooOld =>
      'На другом устройстве более новая версия SkyStream. Чтобы продолжить синхронизацию, обновите приложение на этом устройстве.';

  @override
  String get syncStuck =>
      'Синхронизация не может продолжиться: хранилище паролей заблокировано или в памяти этого устройства нет места. Приложение само попробует снова.';

  @override
  String get syncHeld =>
      'Синхронизация приостановлена, потому что в прошлый раз SkyStream не смог нормально запуститься. Закройте приложение, откройте его и попробуйте снова.';

  @override
  String get syncNotKept =>
      'Не удалось сохранить ключ синхронизации на этом устройстве. Возможно, хранилище паролей заблокировано: разблокируйте его или перезагрузите устройство, затем попробуйте снова.';

  @override
  String get syncKeyUnprotected =>
      'Защищенное хранилище этого устройства не принимает ключ синхронизации SkyStream, поэтому он хранится в файле настроек приложения. Тот, кто прочитает этот файл (на Mac это могут сделать другие программы), сможет видеть и менять то, что общее для ваших устройств.';

  @override
  String get syncYourDevices => 'Ваши устройства';

  @override
  String syncSynced(String when) {
    return 'Синхронизировано $when';
  }

  @override
  String get syncThisDevice => 'Это устройство';

  @override
  String get syncPhone => 'Телефон';

  @override
  String get syncTablet => 'Планшет';

  @override
  String get syncTv => 'Телевизор';

  @override
  String get syncComputer => 'Компьютер';

  @override
  String get syncAdd => 'Добавить устройство';

  @override
  String get syncAddLine => 'Показать код для сканирования или ввода';

  @override
  String get syncPicture => 'QR-код, рядом тот же код буквами и цифрами';

  @override
  String get syncScan => 'Отсканируйте этот QR-код другим устройством';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Или откройте там $settings › $page › $enter и введите этот код:';
  }

  @override
  String get syncOnce => 'Сработает один раз, в ближайшие 10 минут';

  @override
  String get syncRanOut => 'Срок действия этого кода истек.';

  @override
  String syncCame(String name) {
    return 'Устройство $name подключено';
  }

  @override
  String get syncEnter => 'Ввести код';

  @override
  String get syncEnterLine => 'С устройства, где есть ваши данные';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'На устройстве, где есть ваши данные, откройте $settings › $page › $add. Затем введите здесь код с его экрана.';
  }

  @override
  String get syncConnecting =>
      'Подключение… Это может занять несколько секунд.';

  @override
  String get syncCodeShort => 'В коде 12 знаков: буквы и цифры';

  @override
  String get syncCodeWrong =>
      'Этот код не работает или уже не действует. Каждый код срабатывает один раз и действует 10 минут: получите новый на другом устройстве.';

  @override
  String get syncTooMany =>
      'Слишком много попыток из вашей сети. Подождите час и попробуйте снова.';

  @override
  String get syncTooManyToday =>
      'Слишком много попыток из вашей сети за сегодня. Попробуйте снова завтра.';

  @override
  String get syncFull =>
      'На сервере сейчас нет места для новых устройств. Попробуйте в другой день.';

  @override
  String get syncUnreachable =>
      'Сервер недоступен. Проверьте соединение или попробуйте позже. Ничего не изменено.';

  @override
  String get syncAskTitle =>
      'Делиться данными с устройствами, связанными с этим кодом?';

  @override
  String get syncAskShared =>
      'С этого момента история, закладки, отметки о просмотре, профили, расширения и настройки станут общими для этого устройства и устройств, связанных с кодом.';

  @override
  String get syncAskHistories =>
      'История на этом устройстве и история на тех устройствах объединятся, и разделить их снова будет нельзя.';

  @override
  String syncAskProfile(String name) {
    return 'Профиль $name и первый профиль на тех устройствах станут одним профилем. Их истории объединятся, и разделить их снова будет нельзя.';
  }

  @override
  String get syncAskStays =>
      'Данные для входа, ключи, пароли и загрузки останутся только на этом устройстве.';

  @override
  String get syncAskOwn =>
      'Продолжайте, только если этот код показан на вашем собственном устройстве и оно сейчас перед вами. Если код вам кто-то прислал, этот человек увидит, что вы смотрите, и сможет это изменить, а его расширения попадут на это устройство.';

  @override
  String get syncConnect => 'Подключить';

  @override
  String get syncJoined =>
      'Подключено. Данные с других ваших устройств загружаются в фоновом режиме.';

  @override
  String get syncAlready => 'Это устройство уже синхронизируется';

  @override
  String syncAlreadyLine(String sync) {
    return 'Чтобы подключить его к другим устройствам, сначала выключите здесь функцию «$sync».';
  }

  @override
  String get syncOffTitle => 'Выключить синхронизацию?';

  @override
  String get syncOffLine =>
      'Всё, что есть на этом устройстве, останется здесь, а другие устройства продолжат синхронизацию без него. Или можно завершить ее на всех устройствах: тогда всё, что хранится на сервере, будет удалено.';

  @override
  String get syncOffHere => 'Только здесь';

  @override
  String get syncOffAll => 'На всех устройствах';

  @override
  String get syncAddons => 'Нужно добавить вручную';

  @override
  String syncAddonsBody(String page, String names) {
    return 'Их адреса могут содержать личный ключ, поэтому они не синхронизируются. Добавьте их в разделе «$page»: $names';
  }

  @override
  String get backupOthersToo =>
      'То же самое изменится и на других ваших устройствах, которые синхронизируются с этим.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Чтобы перенести данные на другое устройство, проще включить функцию «$sync»: файл для этого не нужен.';
  }

  @override
  String get settingsResetEndsSync =>
      'Синхронизация прекратится на этом устройстве. На других ваших устройствах все данные останутся.';

  @override
  String get backupUndoConfirm => 'Отменить восстановление';

  @override
  String get discordStatus => 'Статус в Discord';

  @override
  String get discordStatusLine =>
      'Показывает друзьям в Discord, что вы смотрите';

  @override
  String get forYou => 'Для вас';

  @override
  String get forYouLine =>
      'Ряд на главной, подобранный по вашим просмотрам и закладкам';

  @override
  String get notInterested => 'Не интересует';

  @override
  String accountPageHelpOpen(String service) {
    return 'Откройте страницу $service и разрешите доступ для SkyStream.';
  }

  @override
  String get accountPageHelpTv =>
      'Отсканируйте QR-код телефоном или откройте этот адрес на любом устройстве. Затем разрешите там доступ для SkyStream.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Браузер не открылся. Откройте $address на любом устройстве.';
  }

  @override
  String get accountTmdbKeeps =>
      'Ваш список к просмотру и оценки останутся в TMDB.';

  @override
  String get tmdbWatchlist => 'Список к просмотру TMDB';

  @override
  String get tmdbWatchlistAdd => 'Добавить в список к просмотру TMDB';

  @override
  String get tmdbWatchlistRemove => 'Удалить из списка к просмотру TMDB';

  @override
  String get tmdbWatchlistEmpty =>
      'Чтобы добавить название, выберите «Добавить в список к просмотру TMDB» в его меню.';

  @override
  String get tmdbRate => 'Оценить в TMDB';

  @override
  String get tmdbRatingRemove => 'Удалить оценку';

  @override
  String get tmdbRatingRemoved => 'Оценка удалена';

  @override
  String tmdbStars(int count) {
    return '$count из 10 звезд';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Теперь всё на месте';

  @override
  String get importNewsNotThisTime => 'На этот раз тоже не получилось';

  @override
  String get importNewsStartsAnew =>
      'Сейчас SkyStream перезапустится, чтобы показать перенесенное.';

  @override
  String get titleOfflineSaved => 'Не в сети · показаны ваши загрузки';

  @override
  String get server => 'Сервер';

  @override
  String get serverLineOurs =>
      'Синхронизация и совместные просмотры идут через сервер SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'Синхронизация и совместные просмотры идут через $server';
  }

  @override
  String get serverLineNone =>
      'Для синхронизации и совместных просмотров: свой сервер';

  @override
  String get serverHelp =>
      'SkyStream шифрует всё до отправки с этого устройства. Если вы не хотите пользоваться сервером SkyStream, можно бесплатно запустить свой.';

  @override
  String get serverGuide => 'Как его запустить';

  @override
  String get serverUse => 'Использовать этот сервер';

  @override
  String get serverUseOurs => 'Использовать сервер SkyStream';

  @override
  String get serverWantsHttps =>
      'За пределами домашней сети адрес должен начинаться с https://.';

  @override
  String get serverNotReached =>
      'Сервер не отвечает. Проверьте адрес и соединение.';

  @override
  String get serverOther =>
      'По этому адресу что-то есть, но это не сервер для SkyStream.';

  @override
  String get serverUnready =>
      'Этот сервер настроен не полностью или слишком старый. Запустите его установку на компьютере еще раз.';

  @override
  String get serverMoveTitle =>
      'Выйти из нынешней синхронизации этого устройства?';

  @override
  String get serverMoveBody =>
      'Это устройство начнет новую синхронизацию через другой сервер. Всё, что есть на этом устройстве, останется. Другие ваши устройства продолжат синхронизацию вместе без него. Потом добавьте их в новую синхронизацию.';

  @override
  String syncAskServer(String server) {
    return 'Синхронизация других устройств идет через сервер $server, а не через сервер SkyStream. Это устройство тогда тоже будет пользоваться тем сервером, в том числе для совместных просмотров.';
  }

  @override
  String get syncAskServerOurs =>
      'Синхронизация других устройств идет через сервер SkyStream. Это устройство тогда снова будет пользоваться им, в том числе для совместных просмотров.';

  @override
  String syncOtherServer(String server) {
    return 'Если другое ваше устройство пользуется другим сервером, сначала выберите здесь тот же в пункте «$server».';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Если вводите код вручную, сначала укажите там в пункте «$row» этот сервер: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Подключиться к $server?';
  }

  @override
  String get partyAskBody =>
      'Этот совместный просмотр не на сервере SkyStream, а на сервере, который кто-то ведет сам. Его владелец видит ваш интернет-адрес и когда вы участвуете, но не видит названий, имен и сообщений. Продолжайте, только если знаете, кто вас пригласил.';

  @override
  String partyOn(String server) {
    return 'Этот совместный просмотр на сервере $server.';
  }

  @override
  String get partyInviteLine =>
      'Отправьте другим приглашение или дайте им отсканировать картинку. Одного кода недостаточно.';

  @override
  String get partyInviteCopy => 'Скопировать приглашение';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Давай посмотрим «$title» вместе в SkyStream. Открой эту ссылку или открой Настройки в SkyStream, выбери «Присоединиться по коду» и вставь ее туда: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Если просмотр на своем сервере, вставьте сюда всё приглашение.';

  @override
  String get partyTryOurs => 'Искать на сервере SkyStream';

  @override
  String get titleDownloadOnMobileData => 'Вы используете мобильный интернет.';
}
