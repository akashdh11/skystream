// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Polish (`pl`).
class AppLocalizationsPl extends AppLocalizations {
  AppLocalizationsPl([String locale = 'pl']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Polski';

  @override
  String get home => 'Główna';

  @override
  String get search => 'Szukaj';

  @override
  String get explore => 'Eksploruj';

  @override
  String get exploreAnime => 'Przeglądaj anime';

  @override
  String get library => 'Biblioteka';

  @override
  String get settings => 'Ustawienia';

  @override
  String get extensions => 'Rozszerzenia';

  @override
  String get retry => 'Ponów';

  @override
  String get factoryReset => 'Pełny reset';

  @override
  String get startupError => 'Błąd uruchamiania';

  @override
  String get general => 'Ogólne';

  @override
  String get recordWatchHistory => 'Zapisuj historię oglądania';

  @override
  String get fullScreenMode => 'Pełny ekran';

  @override
  String get defaultHomeScreen => 'Domyślny ekran główny';

  @override
  String get player => 'Odtwarzacz';

  @override
  String get defaultPlayer => 'Domyślny odtwarzacz';

  @override
  String get leftGesture => 'Gest lewy';

  @override
  String get rightGesture => 'Gest prawy';

  @override
  String get doubleTapToSeek => 'Podwójne dotknięcie, aby przewinąć';

  @override
  String get swipeToSeek => 'Przesunięcie, aby przewinąć';

  @override
  String get seekDuration => 'Czas przewijania';

  @override
  String get defaultResizeMode => 'Domyślny tryb zmiany rozmiaru';

  @override
  String get hardwareDecoding => 'Dekodowanie sprzętowe';

  @override
  String get network => 'Sieć';

  @override
  String get dnsOverHttps => 'DNS przez HTTPS';

  @override
  String get dohProvider => 'Dostawca DoH';

  @override
  String get githubProxy => 'Proxy GitHuba';

  @override
  String get githubProxySubtitle =>
      'Kieruj pobieranie rozszerzeń przez jsDelivr, aby ominąć blokady dostawcy internetu.';

  @override
  String get manageExtensions => 'Zarządzaj rozszerzeniami';

  @override
  String get resetDataKeepExtensions => 'Resetuj dane (zachowaj rozszerzenia)';

  @override
  String get developer => 'Deweloper';

  @override
  String get developerOptions => 'Opcje programistyczne';

  @override
  String get about => 'O aplikacji';

  @override
  String get version => 'Wersja';

  @override
  String get openSourceLicences => 'Licencje open source';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream to wolne oprogramowanie na licencji GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 współtwórcy SkyStream.\nSkyStream to wolne oprogramowanie: możesz je rozpowszechniać i modyfikować na warunkach Powszechnej Licencji Publicznej GNU (GNU General Public License) w wersji 3. Jest udostępniane BEZ ŻADNEJ GWARANCJI. Kod źródłowy: github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Włączone';

  @override
  String get disabled => 'Wyłączone';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Dołącz do naszego serwera';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Dołącz do naszego kanału';

  @override
  String developedBy(String name) {
    return 'Autor aplikacji: $name';
  }

  @override
  String get system => 'Systemowy';

  @override
  String get dark => 'Ciemny';

  @override
  String get light => 'Jasny';

  @override
  String get later => 'Później';

  @override
  String get updateNow => 'Aktualizuj teraz';

  @override
  String get save => 'Zapisz';

  @override
  String get cancel => 'Anuluj';

  @override
  String get close => 'Zamknij';

  @override
  String get delete => 'Usuń';

  @override
  String get viewDetails => 'Pokaż szczegóły';

  @override
  String get clearAll => 'Wyczyść wszystko';

  @override
  String get all => 'Wszystkie';

  @override
  String get none => 'Brak';

  @override
  String get confirmDownload => 'Potwierdź pobieranie';

  @override
  String get downloadNow => 'Pobierz teraz';

  @override
  String get downloadUnavailable => 'Niedostępne';

  @override
  String get selectAnotherSource => 'Wybierz inne';

  @override
  String get watchHistoryCleared => 'Historia oglądania wyczyszczona';

  @override
  String get downloadingUpdate => 'Pobieranie aktualizacji…';

  @override
  String updateAvailableTag(String tag) {
    return 'Dostępna aktualizacja: $tag';
  }

  @override
  String get selectProviderToStart => 'Wybierz dostawcę, aby rozpocząć';

  @override
  String get continueWatching => 'Kontynuuj oglądanie';

  @override
  String get noInternetConnection => 'Brak połączenia z Internetem';

  @override
  String get goToDownloads => 'Idź do pobranych';

  @override
  String get selectProvider => 'Wybierz dostawcę';

  @override
  String get searchHint => 'Szukaj filmów, seriali…';

  @override
  String get recentSearches => 'Ostatnie wyszukiwania';

  @override
  String removeFromSearchHistory(String query) {
    return 'Usuń z historii wyszukiwania: $query';
  }

  @override
  String get noResultsFound => 'Nie znaleziono wyników.';

  @override
  String get popularMovies => 'Popularne filmy';

  @override
  String get popularTVShows => 'Popularne seriale';

  @override
  String get newMovies => 'Nowe filmy';

  @override
  String get newTVShows => 'Nowe seriale';

  @override
  String get featuredMovies => 'Polecane filmy';

  @override
  String get featuredTVShows => 'Polecane seriale';

  @override
  String get downloads => 'Pobrane';

  @override
  String get bookmarks => 'Zakładki';

  @override
  String get noDownloadsYet => 'Brak pobranych plików';

  @override
  String get deleteAll => 'Usuń wszystko';

  @override
  String get completed => 'Zakończono';

  @override
  String get statusFinished => 'Zakończono';

  @override
  String get statusFailed => 'Niepowodzenie';

  @override
  String get statusCanceled => 'Anulowano';

  @override
  String get statusPaused => 'Wstrzymano';

  @override
  String get language => 'Język';

  @override
  String get english => 'Angielski';

  @override
  String get hindi => 'Hindi';

  @override
  String get kannada => 'Kannada';

  @override
  String get unknown => 'Nieznany';

  @override
  String get on => 'Wł.';

  @override
  String get off => 'Wył.';

  @override
  String get resetDataSubtitle =>
      'Wyczyść ustawienia, zakładki i historię, zachowaj rozszerzenia';

  @override
  String get factoryResetSubtitle =>
      'Usuń wszystkie dane, ustawienia i rozszerzenia';

  @override
  String get developerOptionsSubtitle => 'Narzędzia programistyczne';

  @override
  String get loading => 'Ładowanie…';

  @override
  String get sec => 'sek';

  @override
  String get min => 'min';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Do tyłu o $count sekundy',
      many: 'Do tyłu o $count sekund',
      few: 'Do tyłu o $count sekundy',
      one: 'Do tyłu o $count sekundę',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Do przodu o $count sekundy',
      many: 'Do przodu o $count sekund',
      few: 'Do przodu o $count sekundy',
      one: 'Do przodu o $count sekundę',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Wbudowany odtwarzacz';

  @override
  String get customNotSet => 'Własny (nieustawiony)';

  @override
  String get left => 'lewy';

  @override
  String get right => 'prawy';

  @override
  String size(int size) {
    return 'Rozmiar: $size';
  }

  @override
  String get background => 'Tło';

  @override
  String get customDohUrlLabel => 'Własny URL DoH';

  @override
  String get enterCustomDohUrl => 'Wprowadź własny URL DoH';

  @override
  String get resetDataDialogTitle => 'Resetować dane?';

  @override
  String get resetDataDialogContent =>
      'Ustawienia, zakładki i historia zostaną wyczyszczone. Zainstalowane rozszerzenia NIE zostaną usunięte.';

  @override
  String get factoryResetDialogTitle => 'Pełny reset?';

  @override
  String get factoryResetDialogContent =>
      'Usunięte zostanie WSZYSTKO: zakładki, historia, ustawienia i WSZYSTKIE rozszerzenia. Tego nie można cofnąć.';

  @override
  String get synopsis => 'Opis';

  @override
  String get noDescription => 'Brak opisu.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'To wideo zostało już pobrane. Co chcesz zrobić?';

  @override
  String get playNow => 'Odtwórz teraz';

  @override
  String get upNext => 'Dalej';

  @override
  String get no => 'Nie';

  @override
  String get downloadPaused => 'Pobieranie wstrzymane';

  @override
  String get downloading => 'Pobieranie';

  @override
  String get speed => 'Prędkość';

  @override
  String get remaining => 'Pozostało';

  @override
  String get resume => 'Wznów';

  @override
  String get pause => 'Pauza';

  @override
  String get subtitles => 'Napisy';

  @override
  String get options => 'Opcje';

  @override
  String get noSubtitlesFound => 'Nie znaleziono napisów';

  @override
  String get playbackSpeed => 'Prędkość odtwarzania';

  @override
  String get resetDelay => 'Resetuj opóźnienie';

  @override
  String get resetToDefault => 'Domyślne';

  @override
  String get fontSize => 'Rozmiar czcionki';

  @override
  String get textColor => 'Kolor tekstu';

  @override
  String get backgroundColor => 'Kolor tła';

  @override
  String get searchSubtitleNameHint => 'Nazwa napisów…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Usunąć $repoName?';
  }

  @override
  String get addRepository => 'Dodaj repozytorium';

  @override
  String get installed => 'Zainstalowano';

  @override
  String get repositories => 'Repozytoria';

  @override
  String get install => 'Instaluj';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Zainstalować wtyczkę $pluginName z tego repozytorium?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'Obecna kopia pochodzi z adresu $source. Zastąpi ją wersja $version z repozytorium $repoName i odtąd tylko ono będzie dostarczać aktualizacje.';
  }

  @override
  String get error => 'Błąd';

  @override
  String get ok => 'OK';

  @override
  String get movies => 'Filmy';

  @override
  String get series => 'Seriale';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'TV na żywo';

  @override
  String get debug => 'DEBUG';

  @override
  String get startOver => 'Zacznij od nowa';

  @override
  String get goBack => 'Wstecz';

  @override
  String get restartApp => 'Uruchom ponownie aplikację';

  @override
  String get resolving => 'Rozwiązywanie…';

  @override
  String get downloaded => 'Pobrano';

  @override
  String get download => 'Pobierz';

  @override
  String get streamUrl => 'URL strumienia';

  @override
  String get play => 'Odtwórz';

  @override
  String pausedAt(String time) {
    return 'Wstrzymano na $time';
  }

  @override
  String get confirmClearHistory => 'Wyczyścić historię?';

  @override
  String seasonWithNumber(Object number) {
    return 'Sezon $number';
  }

  @override
  String get starting => 'Uruchamianie…';

  @override
  String percentWatched(int percent) {
    return '$percent% obejrzano';
  }

  @override
  String get sub => 'Nap';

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
  String get debugTools => 'Narzędzia debugowania';

  @override
  String get playLocalVideo => 'Lokalne wideo';

  @override
  String get playLocalVideoSubtitle => 'Odtwórz plik z urządzenia';

  @override
  String get streamUrlSubtitle => 'Odtwórz z URL';

  @override
  String get streamTorrent => 'Strumień torrent';

  @override
  String get streamTorrentSubtitle => 'Wybierz plik torrent';

  @override
  String get enterVideoUrlHint => 'URL wideo';

  @override
  String get networkStream => 'Strumień sieciowy';

  @override
  String removedFromHistory(String title) {
    return 'Usunięto: $title';
  }

  @override
  String get custom => 'Własne';

  @override
  String get removeFromHistory => 'Usuń z historii';

  @override
  String get live => 'NA ŻYWO';

  @override
  String get volume => 'Głośność';

  @override
  String get decrease => 'Zmniejsz';

  @override
  String get increase => 'Zwiększ';

  @override
  String get brightness => 'Jasność';

  @override
  String get fit => 'Dopasuj';

  @override
  String get zoom => 'Powiększ';

  @override
  String get stretch => 'Rozciągnij';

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
    return 'Źródło dla $playerName';
  }

  @override
  String get goToExtensions => 'Przejdź do rozszerzeń';

  @override
  String get availableSources => 'Dostępne źródła';

  @override
  String get seasons => 'Sezony';

  @override
  String get episodes => 'Odcinki';

  @override
  String get selectSourceToPlay =>
      'Wybierz źródło z listy „Dostępne źródła”, aby odtworzyć.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString odcinków',
      many: '$countString odcinków',
      few: '$countString odcinki',
      one: '1 odcinek',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Brak odcinków';

  @override
  String get local => 'Lokalne';

  @override
  String get remote => 'Zdalne';

  @override
  String get torrent => 'Torrent';

  @override
  String get unlock => 'Odblokuj';

  @override
  String get lock => 'Zablokuj';

  @override
  String get sources => 'Źródła';

  @override
  String get tracks => 'Ścieżki';

  @override
  String get content => 'Treść';

  @override
  String get stats => 'Statystyki';

  @override
  String get resize => 'Rozmiar';

  @override
  String get next => 'Następny';

  @override
  String get previous => 'Poprzedni';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Obróć';

  @override
  String get windowed => 'Okno';

  @override
  String get fullscreen => 'Pełny ekran';

  @override
  String get movieDetails => 'Szczegóły';

  @override
  String get showDetails => 'Szczegóły serialu';

  @override
  String get tagline => 'Hasło';

  @override
  String get status => 'Status';

  @override
  String get releaseDate => 'Data wydania';

  @override
  String get firstAirDate => 'Data pierwszej emisji';

  @override
  String get originalLanguage => 'Język oryginalny';

  @override
  String get originCountry => 'Kraj pochodzenia';

  @override
  String get budgetLabel => 'Budżet';

  @override
  String get revenueLabel => 'Przychód';

  @override
  String get paused => 'Wstrzymano';

  @override
  String get watched => 'Obejrzano';

  @override
  String get watching => 'Oglądane';

  @override
  String get lastWatched => 'Ostatnio';

  @override
  String get movie => 'Film';

  @override
  String get director => 'Reżyser';

  @override
  String get creator => 'Twórca';

  @override
  String get showMore => 'Więcej';

  @override
  String get showLess => 'Mniej';

  @override
  String get viewAll => 'Wszystkie';

  @override
  String get serverError => 'Błąd serwera.';

  @override
  String get generalError => 'Błąd.';

  @override
  String get skip => 'Pomiń';

  @override
  String get skipIntro => 'Pomiń intro';

  @override
  String get skipOutro => 'Pomiń napisy końcowe';

  @override
  String get skipRecap => 'Pomiń streszczenie';

  @override
  String get goLive => 'Na żywo';

  @override
  String get dismiss => 'Zamknij';

  @override
  String get trying => 'Próba';

  @override
  String get failed => 'Nieudane';

  @override
  String get selected => 'Wybrano';

  @override
  String get playing => 'Odtwarzanie';

  @override
  String get pending => 'Oczekiwanie';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'Preferencja jakości (Wi-Fi i kabel)';

  @override
  String get mobileQualityPreference => 'Preferencja jakości mobilnej';

  @override
  String get anyNoPreference => 'Bez preferencji';

  @override
  String get accounts => 'Konta';

  @override
  String get connectionFailed => 'Połączenie nieudane';

  @override
  String get username => 'Nazwa użytkownika';

  @override
  String get password => 'Hasło';

  @override
  String get apiKey => 'Klucz API';

  @override
  String get email => 'E-mail';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Podaj dane logowania, aby mieć wyższe limity i napisy bez reklam.';

  @override
  String get subDlAuthSubtitle =>
      'Wpisz klucz API SubDL lub pobierz go, podając poniżej dane logowania.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource działa od razu, ale możesz dodać własny oficjalny klucz API, który zastąpi domyślny i poprawi niezawodność.';

  @override
  String get qualityNotGuaranteed =>
      'Jakość nie jest gwarantowana. Źródła są sortowane według tej preferencji, a źródło oferujące kilka jakości jest odtwarzane w wybranej lub najbliższej niższej. Odtwarzanie zależy od tego, co faktycznie oferuje dostawca.';

  @override
  String get keepSourcesOriginalOrder => 'Zachowaj oryginalną kolejność źródeł';

  @override
  String get openLink => 'Otwórz link';

  @override
  String get diagnostics => 'Diagnostyka';

  @override
  String get viewLogs => 'Zobacz logi';

  @override
  String get viewLogsSubtitle => 'Zobacz aktywność aplikacji i błędy';

  @override
  String get clearCache => 'Wyczyść pamięć podręczną obrazów i wideo';

  @override
  String get clearCacheSubtitle =>
      'Zwalnia miejsce zajęte przez obrazy i wideo w pamięci podręcznej';

  @override
  String get clearCacheDialogTitle => 'Wyczyścić pamięć podręczną?';

  @override
  String get clearCacheDialogContent =>
      'Obrazy i pliki wideo z pamięci podręcznej zostaną usunięte. Pobrane pliki, ustawienia, historia i rozszerzenia pozostaną bez zmian.';

  @override
  String get clearCacheNow => 'Wyczyść pamięć podręczną';

  @override
  String get cacheCleared => 'Wyczyszczono pamięć podręczną';

  @override
  String get calculating => 'Obliczanie…';

  @override
  String get playerControls => 'Sterowanie odtwarzaczem';

  @override
  String get playerControlsSubtitle => 'Pokaż lub ukryj przyciski odtwarzacza';

  @override
  String get showPip => 'Przycisk obrazu w obrazie';

  @override
  String get showResize => 'Przycisk rozmiaru';

  @override
  String get showRotate => 'Przycisk obracania';

  @override
  String get showPlaybackSpeed => 'Przycisk prędkości odtwarzania';

  @override
  String get showVolume => 'Przycisk głośności';

  @override
  String get showEpisodeNavigation =>
      'Przyciski poprzedniego i następnego odcinka';

  @override
  String get playerNothingToPlay => 'Nie ma nic do odtworzenia.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Nie udało się wczytać źródeł: $error';
  }

  @override
  String get playerResolutionCancelled => 'Anulowano.';

  @override
  String get playerNoStreamsFound => 'Nie znaleziono źródeł.';

  @override
  String get playerDrmWidevine =>
      'To źródło korzysta z Widevine DRM, a to wymaga modułu licencyjnego, którego ten odtwarzacz nie ma.';

  @override
  String get playerDrmPlayReady =>
      'To źródło korzysta z PlayReady DRM, a to wymaga modułu licencyjnego, którego ten odtwarzacz nie ma.';

  @override
  String get playerDrmLicenceServer =>
      'To źródło wymaga klucza odszyfrowującego z serwera licencji, a serwer nie podał działającego klucza.';

  @override
  String get playerDrmUnknown =>
      'To źródło jest zaszyfrowane i nie podano działającego klucza odszyfrowującego.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Odtwarzanie nie powiodło się: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nie udało się odtworzyć żadnego z $count źródeł.',
      many: 'Nie udało się odtworzyć żadnego z $count źródeł.',
      few: 'Nie udało się odtworzyć żadnego z $count źródeł.',
      one: 'Nie udało się odtworzyć jedynego źródła.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nie udało się odtworzyć żadnego z $count źródeł – $reason',
      many: 'Nie udało się odtworzyć żadnego z $count źródeł – $reason',
      few: 'Nie udało się odtworzyć żadnego z $count źródeł – $reason',
      one: 'Nie udało się odtworzyć jedynego źródła – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Przygotowywanie torrenta…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return 'Peery: $connected/$total · $speed · wczytano $loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared =>
      'nie udało się przygotować torrenta';

  @override
  String get playerReasonNoPlayableAddress =>
      'źródło nie ma adresu do odtworzenia';

  @override
  String get playerReasonLiveFeedDropped =>
      'transmisja na żywo ciągle się przerywała';

  @override
  String get playerReasonStreamEndedEarly => 'wideo skończyło się za wcześnie';

  @override
  String get playerReasonPlaybackError => 'błąd odtwarzania';

  @override
  String get playerReasonSourceStoppedResponding =>
      'źródło przestało odpowiadać';

  @override
  String get playerReasonSourceNeverStarted =>
      'odtwarzanie źródła się nie rozpoczęło';

  @override
  String get playerReasonNetworkDropped => 'utracono połączenie z siecią';

  @override
  String get playerSourceReachable => 'Dostępne';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'wideo skończyło się, zanim się zaczęło';

  @override
  String playerFinished(String title) {
    return 'Obejrzano: $title';
  }

  @override
  String get playerReconnecting => 'Ponowne łączenie…';

  @override
  String get playerWaitingForNetwork => 'Oczekiwanie na sieć…';

  @override
  String get torrentStats => 'Statystyki torrenta';

  @override
  String get original => 'Oryginalny';

  @override
  String playerTrackNumber(int id) {
    return 'Ścieżka $id';
  }

  @override
  String get subtitleDelay => 'Opóźnienie napisów';

  @override
  String get playerSourceRestoredPrevious =>
      'Nie udało się odtworzyć tego źródła. Przywrócono poprzednie.';

  @override
  String get playerTorrentFileNotReady =>
      'Ten plik nie jest jeszcze gotowy do odtworzenia.';

  @override
  String get torrentFiles => 'Pliki torrenta';

  @override
  String get audio => 'Dźwięk';

  @override
  String get noAudioTracksReported => 'Brak informacji o ścieżkach dźwiękowych';

  @override
  String get loadSubtitleFile => 'Wczytaj plik z napisami';

  @override
  String get searchSubtitlesOnline => 'Szukaj online';

  @override
  String get subtitleLanguage => 'Język napisów';

  @override
  String subtitleSearchFailed(String error) {
    return 'Wyszukiwanie nie powiodło się: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Wyszukaj tytuł, aby znaleźć do niego napisy.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Nie znaleziono napisów. Spróbuj z innym tytułem lub językiem albo sprawdź połączenie.';

  @override
  String get seedsPeers => 'Seedy / Peery';

  @override
  String get subtitleAppearanceNote =>
      'Zmiany widać od razu. Podczas oglądania ustawisz je też w odtwarzaczu: karta Napisy, „Styl napisów”.';

  @override
  String get textSize => 'Rozmiar tekstu';

  @override
  String get subtitleTextColour => 'Kolor tekstu';

  @override
  String get resetSubtitleAppearance => 'Resetuj wygląd napisów';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Powrót do białego tekstu w rozmiarze 22';

  @override
  String get subtitlePreviewSample => 'Zażółć gęślą jaźń';

  @override
  String get colorWhite => 'Biały';

  @override
  String get colorYellow => 'Żółty';

  @override
  String get colorCyan => 'Cyjan';

  @override
  String get colorGreen => 'Zielony';

  @override
  String get colorMagenta => 'Magenta';

  @override
  String get colorRed => 'Czerwony';

  @override
  String get colorBlack => 'Czarny';

  @override
  String get colorDarkGrey => 'Ciemnoszary';

  @override
  String get subtitleStyle => 'Styl napisów';

  @override
  String get subtitleBackgroundOpacity => 'Krycie tła';

  @override
  String get subtitleOutline => 'Kontur';

  @override
  String get subtitleOutlineNone => 'Brak';

  @override
  String get subtitleOutlineThin => 'Cienki';

  @override
  String get subtitleOutlineNormal => 'Normalny';

  @override
  String get subtitleOutlineThick => 'Gruby';

  @override
  String get subtitlePosition => 'Pozycja';

  @override
  String get subtitlePositionBottom => 'Na dole';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Pogrubienie';

  @override
  String get subtitleFont => 'Czcionka';

  @override
  String get subtitleFontDefault => 'Domyślna';

  @override
  String get subtitleFontSerif => 'Szeryfowa';

  @override
  String get subtitleFontMonospace => 'O stałej szerokości';

  @override
  String get subtitleTextOpacity => 'Krycie tekstu';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Kodowanie';

  @override
  String get subtitleEncodingAuto => 'Automatycznie';

  @override
  String get subtitleEncodingCentralEuropean => 'Środkowoeuropejskie';

  @override
  String get subtitleEncodingCyrillic => 'Cyrylica';

  @override
  String get subtitleEncodingWestern => 'Zachodnioeuropejskie';

  @override
  String get subtitleEncodingGreek => 'Greckie';

  @override
  String get subtitleEncodingTurkish => 'Tureckie';

  @override
  String get subtitleEncodingHebrew => 'Hebrajskie';

  @override
  String get subtitleEncodingArabic => 'Arabskie';

  @override
  String get subtitleEncodingBaltic => 'Bałtyckie';

  @override
  String get subtitleEncodingVietnamese => 'Wietnamskie';

  @override
  String get stepperDecrease => 'Zmniejsz';

  @override
  String get stepperIncrease => 'Zwiększ';

  @override
  String get playerNowPlaying => 'Teraz odtwarzane';

  @override
  String get playerQualityFilterDropped =>
      'Nic nie pasuje do preferowanej jakości, więc widać wszystkie źródła.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seedów',
      many: '$count seedów',
      few: '$count seedy',
      one: '$count seed',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Pliki';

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
  String get audioDelay => 'Opóźnienie dźwięku';

  @override
  String get subtitleSearchTitleFallback =>
      'Brak wyników dla identyfikatora tego tytułu. Poniżej wyniki według nazwy.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Brak napisów do tego odcinka. Te są do całego sezonu, więc sprawdź numer odcinka w nazwie pliku.';

  @override
  String get sourcesSearching => 'Przeszukiwanie scraperów…';

  @override
  String get sourcesEmptyFiltered =>
      'Żadne źródło nie pasuje do wybranych filtrów.';

  @override
  String get sourcesEmptyAllFailed =>
      'Wszystkie scrapery zawiodły. Sprawdź połączenie lub je zaktualizuj.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Nie znaleziono źródeł. Scrapery z błędem: $failed z $total.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Żaden z twoich scraperów nie ma tego tytułu.';

  @override
  String get subtitleDefault => 'Domyślne napisy';

  @override
  String get subtitleDefaultAuto => 'Automatycznie';

  @override
  String get subtitleDefaultAutoDetail =>
      'Wideo zaczyna się z napisami wybranymi przez źródło, w miarę możliwości w twoim języku napisów.';

  @override
  String get subtitleDefaultOffDetail =>
      'Wideo zaczyna się bez napisów. Nadal możesz je włączyć w odtwarzaczu, w menu Napisy.';

  @override
  String get audioLanguage => 'Język dźwięku';

  @override
  String get audioLanguageAuto => 'Automatycznie';

  @override
  String get audioLanguageAutoDetail =>
      'Wideo zaczyna się z dźwiękiem wybranym przez źródło.';

  @override
  String get networkBuffer => 'Bufor sieciowy';

  @override
  String playerGettingLinks(String plugin) {
    return 'Ładowanie źródeł: $plugin…';
  }

  @override
  String get playerSourceChecking => 'Sprawdzanie…';

  @override
  String get playerSourceOpening => 'Otwieranie…';

  @override
  String get playerSourceNotChecked => 'Niesprawdzone';

  @override
  String get playerReasonNoAnswer => 'link nie odpowiada';

  @override
  String get playerSourceUnplayable => 'Nie działa';

  @override
  String get playerSourceCannotSeek => 'Bez przewijania';

  @override
  String get playerSourceNotVideo => 'To nie wideo';

  @override
  String get nuvioPlugins => 'Wtyczki Nuvio';

  @override
  String get stremioAddons => 'Dodatki Stremio';

  @override
  String get addonSourcesSearchTooltip => 'Szukaj wśród źródeł';

  @override
  String get addonSourcesCloseSearchTooltip => 'Zamknij wyszukiwanie';

  @override
  String get addonSourcesSearchHint => 'Dodatek, dostawca, jakość…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'Rozszerzenia CloudStream';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Instaluj rozszerzenia CloudStream (.cs3) i zarządzaj nimi';

  @override
  String get cloudStreamOn =>
      'Dostawcy z zainstalowanych rozszerzeń są widoczni na stronie głównej, w wyszukiwaniu i na liście dostawców.';

  @override
  String get cloudStreamOff =>
      'Wyłączone: rozszerzenia CloudStream nie są wczytywane, a ich dostawcy są wszędzie ukryci. Nic nie jest odinstalowywane.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dostępnej aktualizacji',
      many: '$count dostępnych aktualizacji',
      few: '$count dostępne aktualizacje',
      one: '$count dostępna aktualizacja',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Usuń';

  @override
  String cloudStreamProviders(String names) {
    return 'Dostawcy: $names';
  }

  @override
  String get cloudStreamUpdate => 'Aktualizuj';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Usunięto: $name';
  }

  @override
  String get clearanceVerify => 'Zweryfikuj';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Automatyczna weryfikacja w $count witrynach…',
      many: 'Automatyczna weryfikacja w $count witrynach…',
      few: 'Automatyczna weryfikacja w $count witrynach…',
      one: 'Automatyczna weryfikacja w $count witrynie…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count witryn czeka na ciebie',
      many: '$count witryn czeka na ciebie',
      few: '$count witryny czekają na ciebie',
      one: '$count witryna czeka na ciebie',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return 'zweryfikowano: $count';
  }

  @override
  String checksChecking(int count) {
    return 'w trakcie weryfikacji: $count';
  }

  @override
  String checksFailed(int count) {
    return 'nie udało się zweryfikować: $count';
  }

  @override
  String checksOpening(String site) {
    return 'Otwieranie weryfikacji w witrynie $site…';
  }

  @override
  String get checksVerifyAll => 'Zweryfikuj wszystkie';

  @override
  String get checksShow => 'Pokaż witryny';

  @override
  String get checksHide => 'Ukryj witryny';

  @override
  String get checkStateNeedsYou => 'Czeka na twoją weryfikację';

  @override
  String get checkStateCleared => 'Zweryfikowano';

  @override
  String get checkStateSearchingAgain =>
      'Zweryfikowano · ponowne wyszukiwanie…';

  @override
  String get checkStateUnreachable => 'Nie udało się otworzyć witryny';

  @override
  String get checkStateBlocked => 'Zablokowane przez witrynę; spróbuj bez VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Przekierowuje do witryny $host; rozszerzenie może wymagać aktualizacji';
  }

  @override
  String get checkStateStillNotCleared => 'Nadal bez weryfikacji';

  @override
  String get checkStateOutdated =>
      'Zaktualizuj Android System WebView, aby przejść weryfikację w tej witrynie';

  @override
  String get checkStateTooOld =>
      'Przeglądarka tego urządzenia jest za stara na weryfikację w tej witrynie';

  @override
  String get checkStateIneffective =>
      'Weryfikacja się udała, ale ta witryna nadal odrzuca SkyStream. Spróbuj ponownie za kilka minut.';

  @override
  String get checkStateKeepsAsking =>
      'Ta witryna ciągle wymaga weryfikacji. Spróbuj później lub bez VPN.';

  @override
  String get checkUpdateWebView => 'Aktualizuj';

  @override
  String get checkAskAgain => 'Pytaj ponownie';

  @override
  String get checkQuietNote => 'Nie otworzy się automatycznie';

  @override
  String checkMovedFrom(String site) {
    return 'przeniesiono z $site';
  }

  @override
  String get checkCloudStreamExtension => 'Rozszerzenie CloudStream';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Automatyczna weryfikacja w witrynie $site… $seconds sek';
  }

  @override
  String checkLineNeedsYou(String site) {
    return 'Witryna $site wymaga krótkiej weryfikacji';
  }

  @override
  String get extensionSheetCantShow =>
      'Tej części nie można jeszcze wyświetlić w SkyStream.';

  @override
  String get extensionSheetClose => 'Zamknij';

  @override
  String get extensionSheetForceClose => 'Wymuś zamknięcie';

  @override
  String get extensionSheetMore => 'Więcej';

  @override
  String extensionSheetError(String error) {
    return 'Błąd rozszerzenia: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Wpisz tutaj';

  @override
  String get extensionCopied => 'Skopiowano';

  @override
  String get extensionOpenLink => 'Otwórz link';

  @override
  String get swipeAgainToBoost =>
      'Przesuń w górę jeszcze raz, aby przekroczyć 100%';

  @override
  String get showStatusOngoing => 'W trakcie';

  @override
  String get showStatusCompleted => 'Zakończony';

  @override
  String get comingSoon => 'Wkrótce';

  @override
  String episodeAirsOn(String date) {
    return 'Emisja $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Sezon $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Obsada: $names';
  }

  @override
  String get actorRoleMain => 'Główna';

  @override
  String get actorRoleSupporting => 'Drugoplanowa';

  @override
  String get actorRoleBackground => 'Epizodyczna';

  @override
  String get playerQuality => 'Jakość';

  @override
  String get playerQualityAuto => 'Automatycznie';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Automatycznie · $height';
  }

  @override
  String get networkBufferAuto => 'Automatycznie (zalecane)';

  @override
  String get networkBufferAutoHint =>
      'Rozmiar dobierany do każdego filmu według jego przepływności i pamięci tego urządzenia.';

  @override
  String get devQoeLog => 'Dziennik QoE';

  @override
  String get devQoeLogSubtitle =>
      'Zapisuje czasy odtwarzania w dzienniku aplikacji';

  @override
  String get playerGoLive => 'Przejdź na żywo';

  @override
  String playerBehindLive(String time) {
    return '$time za transmisją na żywo';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Ekran: $width × $height dp przy $ratio×';
  }

  @override
  String get windowMinimize => 'Minimalizuj';

  @override
  String get windowMaximize => 'Maksymalizuj';

  @override
  String get windowRestore => 'Przywróć';

  @override
  String get windowStayOnTop => 'Zawsze na wierzchu';

  @override
  String get menuWindow => 'Okno';

  @override
  String get menuStayOnTop => 'Zawsze na wierzchu';

  @override
  String get menuDisableStayOnTop => 'Wyłącz „Zawsze na wierzchu”';

  @override
  String get migrationTitle => 'Aktualizowanie biblioteki';

  @override
  String get migrationBody =>
      'To jednorazowy krok po aktualizacji. Historia, zakładki, pobrane pliki i ustawienia zostaną przeniesione.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Krok $step z $steps';
  }

  @override
  String get migrationStalled =>
      'Ostatnie dwie próby aktualizacji biblioteki nie zostały ukończone.';

  @override
  String get storageNewerTitle =>
      'Ta biblioteka pochodzi z nowszej wersji SkyStream';

  @override
  String get storageNewerBody =>
      'Zainstaluj najnowszą wersję SkyStream, aby ją otworzyć. Na tym urządzeniu nic się nie zmieniło.';

  @override
  String get safeStartNotice =>
      'SkyStream działa bez rozszerzeń, bo dwa ostatnie uruchomienia się nie powiodły.';

  @override
  String get extensionsOffThisLaunch =>
      'Rozszerzenia są tym razem wyłączone, bo aplikacja nie uruchomiła się prawidłowo. Wczytają się przy następnym uruchomieniu.';

  @override
  String get checkForUpdates => 'Sprawdź aktualizacje';

  @override
  String get addAddon => 'Dodaj dodatek';

  @override
  String get switchOn => 'Włącz';

  @override
  String get switchOff => 'Wyłącz';

  @override
  String get catalogLastCheckFailed =>
      'Ostatnie sprawdzanie aktualizacji nie powiodło się';

  @override
  String get catalogErrorNotARepository => 'To nie jest adres repozytorium';

  @override
  String get catalogErrorUnreachable => 'Adres nie odpowiada';

  @override
  String get catalogErrorNeedsPerson =>
      'Witryna wymaga weryfikacji: otwórz ją i przejdź weryfikację';

  @override
  String get catalogErrorTooLarge => 'Plik jest za duży, aby go wczytać';

  @override
  String get catalogErrorBadArchive =>
      'Pobrany plik nie jest działającą wtyczką';

  @override
  String get catalogErrorIncompatible => 'Brak zgodności z tą wersją aplikacji';

  @override
  String get catalogErrorAlreadyAdded => 'Ten adres jest już dodany';

  @override
  String get catalogErrorSystemOff => 'Najpierw włącz CloudStream';

  @override
  String get catalogErrorNotListed => 'Repozytorium już tego nie zawiera';

  @override
  String get catalogErrorNameClash => 'Dwa scrapery mają tę samą nazwę pliku';

  @override
  String get catalogErrorUnexpected => 'Coś poszło nie tak';

  @override
  String get repositoryGeneric => 'Repozytorium';

  @override
  String get addonGeneric => 'Dodatek';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nowych repozytoriów',
      many: '$count nowych repozytoriów',
      few: '$count nowe repozytoria',
      one: '$count nowe repozytorium',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'Dodaj rozszerzenia, aby w nich szukać';

  @override
  String get searchSectionLoadFailed => 'Nie udało się wczytać';

  @override
  String get extensionFailedTimeout => 'Zbyt długie oczekiwanie na odpowiedź';

  @override
  String get extensionFailedCheck => 'Witryna wymaga weryfikacji';

  @override
  String get extensionFailedOffline => 'Nie udało się połączyć';

  @override
  String get extensionCutShort => 'Przerwano przed uzyskaniem odpowiedzi';

  @override
  String get titleMissing =>
      'Rozszerzenie z tym tytułem nie jest zainstalowane lub jest wyłączone';

  @override
  String get titleExtensionFailed =>
      'Nie udało się wczytać rozszerzenia z tym tytułem';

  @override
  String get titleWaiting => 'Oczekiwanie na wczytanie rozszerzenia';

  @override
  String get titleNotDescribed => 'Żaden dodatek nie ma opisu tego tytułu';

  @override
  String get noStreamsFound => 'Nie znaleziono źródeł';

  @override
  String get checkingDebrid => 'Sprawdzanie debrid…';

  @override
  String get titleNeedsTmdbKey => 'Ten tytuł wymaga klucza TMDB';

  @override
  String get titleTmdbKeyRefused => 'Klucz TMDB został odrzucony';

  @override
  String get titleNoDetails => 'Brak informacji o tym tytule';

  @override
  String get titleNotLinked =>
      'To anime nie jest powiązane z TMDB, więc nie można znaleźć źródeł';

  @override
  String get gridEmpty => 'Nie ma tu nic do pokazania';

  @override
  String get gridLoadFailed => 'Nie udało się wczytać tej listy';

  @override
  String get gridMoreFailed => 'Nie udało się wczytać więcej';

  @override
  String get gridUnavailable => 'Ta lista jest niedostępna';

  @override
  String get chooseProvider => 'Wybierz dostawcę';

  @override
  String get homeFirstRunTitle => 'Dodaj dostawcę, aby zacząć oglądać';

  @override
  String get homeFirstRunBody =>
      'SkyStream nie zawiera żadnych treści. Zapewniają je dostawcy z repozytoriów, które dodasz.';

  @override
  String get homeStepAddRepository => 'Dodaj repozytorium';

  @override
  String get homeStepInstallProvider => 'Zainstaluj dostawcę';

  @override
  String get homeSelectBody =>
      'Wybierz dostawcę, który wypełni stronę główną, lub zainstaluj go w sekcji Rozszerzenia.';

  @override
  String get homeNothingTitle => 'Strona główna jest pusta';

  @override
  String get homeNothingBody =>
      'Nie jest tu pokazywany żaden dostawca. Wybierz dostawcę lub znajdź coś w sekcji Eksploruj.';

  @override
  String get exploreTitles => 'Eksploruj tytuły';

  @override
  String homeUnavailableTitle(String provider) {
    return 'Dostawca $provider jest niedostępny';
  }

  @override
  String get homeUnavailableBody =>
      'Mógł zostać usunięty lub wyłączony albo się nie wczytał. Na stronie głównej pozostaje wybrany.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Nie udało się wczytać dostawcy $provider';
  }

  @override
  String get youreOffline => 'Jesteś offline';

  @override
  String get wifiSignInTitle => 'Ta sieć Wi-Fi wymaga zalogowania';

  @override
  String get wifiSignInBody => 'Nic się nie wczyta, dopóki się nie zalogujesz.';

  @override
  String get wifiSignInOpen => 'Zaloguj się do Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'Nie udało się otworzyć strony logowania. Otwórz ustawienia Wi-Fi urządzenia.';

  @override
  String homeProviderEmpty(String provider) {
    return 'Dostawca $provider nie ma nic do pokazania';
  }

  @override
  String get homeOfflineSaved => 'Offline · ostatnio wczytane tytuły';

  @override
  String get homeUpdateFailedSaved =>
      'Nie udało się odświeżyć · ostatnio wczytane tytuły';

  @override
  String get homeOneProviderAtATime =>
      'Strona główna pokazuje naraz jednego dostawcę';

  @override
  String get homeShowNothing => 'Nie pokazuj nic na stronie głównej';

  @override
  String get searchProviders => 'Szukaj dostawców';

  @override
  String get addToBookmarks => 'Dodaj do zakładek';

  @override
  String get removeFromBookmarks => 'Usuń z zakładek';

  @override
  String get bookmarkAddFailed => 'Nie udało się dodać do zakładek';

  @override
  String get moreOptions => 'Więcej opcji';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number z $count';
  }

  @override
  String get homePauseSlideshow => 'Wstrzymaj pokaz slajdów';

  @override
  String get homePlaySlideshow => 'Odtwórz pokaz slajdów';

  @override
  String get homeMoreInfo => 'Więcej informacji';

  @override
  String get viewDetailsAction => 'Pokaż szczegóły';

  @override
  String get clearWatchHistoryTitle => 'Wyczyścić historię oglądania?';

  @override
  String get clearWatchHistoryBody =>
      'Wszystkie oglądane tytuły znikną z historii i z sekcji „Kontynuuj oglądanie”. Zakładki i pobrane pliki pozostaną.';

  @override
  String homeMinutesLeft(int minutes) {
    return 'Zostało $minutes min';
  }

  @override
  String get homeLiveChannel => 'Kanał na żywo';

  @override
  String get removeFromHistoryAction => 'Usuń z historii';

  @override
  String get removeFromTraktAction => 'Usuń z Trakt';

  @override
  String get syncedFromTrakt => 'Zsynchronizowane z Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'Usunąć „$title” z Trakt?';
  }

  @override
  String get removeFromTraktBody =>
      'Postęp zniknie z konta Trakt i ze wszystkich synchronizowanych z nim urządzeń. Historia na tym urządzeniu pozostanie.';

  @override
  String get syncedRemoveFailed => 'Nie udało się usunąć z Trakt';

  @override
  String searchResultsFor(String query) {
    return 'Wyniki dla „$query”';
  }

  @override
  String get searchScopeAll => 'Wszyscy dostawcy';

  @override
  String searchOnlyProvider(String provider) {
    return 'Tylko $provider';
  }

  @override
  String get searchClearQuery => 'Wyczyść wyszukiwanie';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· brak';

  @override
  String get searchChipFailed => 'błąd';

  @override
  String get searchChipFailedRetry => 'błąd · Ponów';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Ponów';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count wyników',
      many: '$count wyników',
      few: '$count wyniki',
      one: '$count wynik',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, wyszukiwanie trwa';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, nic nie znaleziono';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, wyszukiwanie nie powiodło się';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, wyszukiwanie nie powiodło się. Ponów';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count wyników',
      many: '$count wyników',
      few: '$count wyniki',
      one: '$count wynik',
    );
    return '$provider, na razie $_temp0. Ponów';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count wyników',
      many: '$count wyników',
      few: '$count wyniki',
      one: '$count wynik',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'Na żywo';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Szukaj u swoich dostawców';

  @override
  String searchNoResultsFor(String query) {
    return 'Brak wyników dla „$query”';
  }

  @override
  String get searchAllProviders => 'Szukaj wszędzie';

  @override
  String get searchFailedTitle => 'Wyszukiwanie nie powiodło się';

  @override
  String get searchSuggestions => 'Sugestie';

  @override
  String get searchClearRecents => 'Wyczyść';

  @override
  String get searchClearRecentsTitle => 'Wyczyścić ostatnie wyszukiwania?';

  @override
  String get searchClearRecentsBody =>
      'Znikną z sekcji Szukaj i z wyszukiwania w sekcji Eksploruj.';

  @override
  String searchFillSuggestion(String title) {
    return 'Wstaw do pola wyszukiwania: $title';
  }

  @override
  String get clearRecentSearches => 'Wyczyść ostatnie wyszukiwania';

  @override
  String get searchBackClears => 'Przycisk Wstecz czyści wyszukiwanie';

  @override
  String get letterGridSpace => 'Spacja';

  @override
  String get letterGridBackspace => 'Usuń ostatni znak';

  @override
  String get letterGridKeyboard => 'Klawiatura systemowa';

  @override
  String get exploreFilters => 'Filtry';

  @override
  String exploreFiltersActive(int count) {
    return 'Filtry, aktywne: $count';
  }

  @override
  String get exploreGenre => 'Gatunek';

  @override
  String get exploreYear => 'Rok';

  @override
  String get exploreRating => 'Ocena';

  @override
  String get exploreTitleLanguage => 'Język tytułów';

  @override
  String get exploreAnyGenre => 'Dowolny gatunek';

  @override
  String get exploreAnyYear => 'Dowolny rok';

  @override
  String get exploreAnyRating => 'Dowolna ocena';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ gwiazdek';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Język: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Tytuły: $language';
  }

  @override
  String get exploreClear => 'Wyczyść';

  @override
  String get exploreDone => 'Gotowe';

  @override
  String get exploreRemoveFilter => 'Usuń filtr';

  @override
  String get exploreTitleRomaji => 'Romaji';

  @override
  String get exploreTitleNative => 'Oryginalny';

  @override
  String get exploreTrendingTvShows => 'Seriale na czasie';

  @override
  String get exploreAiringToday => 'Dziś w emisji';

  @override
  String get exploreAnimeTrending => 'Teraz na czasie';

  @override
  String get exploreAnimeAiredRecently => 'Ostatnio rozpoczęte';

  @override
  String get exploreAnimeTopSeason => 'Najlepsze w tym sezonie';

  @override
  String get exploreAnimeBestLastSeason => 'Najlepsze w poprzednim sezonie';

  @override
  String get exploreNeedsTmdbKey => 'Sekcja Eksploruj wymaga klucza TMDB';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Filmy i seriale pochodzą z TMDB. Anime i Stremio nie wymagają klucza.';

  @override
  String get exploreRowFailed => 'Nie udało się wczytać tej sekcji';

  @override
  String get exploreLoadFailed => 'Nie udało się wczytać sekcji Eksploruj';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'Nie udało się połączyć z TMDB, więc nie można znaleźć źródeł';

  @override
  String get sourcesCached => 'W cache';

  @override
  String get sourcesOpensApp => 'Inna aplikacja';

  @override
  String get libraryHistory => 'Historia';

  @override
  String get libraryNoDownloadsHint =>
      'Pobrane filmy i odcinki odtworzysz tutaj, także offline.';

  @override
  String get libraryNoBookmarks => 'Brak zakładek';

  @override
  String get libraryNoBookmarksHint =>
      'Dodaj tytuł do zakładek na jego stronie, a pojawi się tutaj.';

  @override
  String get libraryNoHistory => 'Nic tu jeszcze nie ma';

  @override
  String get libraryNoHistoryHint => 'Tutaj pojawi się to, co oglądasz.';

  @override
  String get libraryDownloadsFailed => 'Nie udało się wczytać pobranych plików';

  @override
  String get libraryBookmarksFailed => 'Nie udało się wczytać zakładek';

  @override
  String get libraryHistoryFailed => 'Nie udało się wczytać historii';

  @override
  String get bookmark => 'Zakładka';

  @override
  String get settingsFullScreenLine =>
      'Aplikacja wypełnia ekran, a odtwarzacz ma układ telewizyjny – dla komputera podłączonego do telewizora.';

  @override
  String get settingsGeneralLine => 'Język, karta startowa, historia oglądania';

  @override
  String get settingsSystemDefault => 'Domyślny systemowy';

  @override
  String get settingsWatchHistoryOn => 'Tworzy sekcję „Kontynuuj oglądanie”';

  @override
  String get searchChipSiteCheck => 'weryfikacja';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, oczekiwanie na weryfikację w witrynie';
  }

  @override
  String get searchCheckStateChecking => 'Automatyczna weryfikacja…';

  @override
  String get searchCheckStateOpening => 'Otwieranie weryfikacji…';

  @override
  String get sourcesOpen => 'Otwórz';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return 'Witryna $host blokuje to połączenie; spróbuj bez VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return 'Witryna $host zwraca błąd $status';
  }

  @override
  String get extensionNotHandled => 'Brak obsługi tego rodzaju tytułów';

  @override
  String sourcesOfSystem(String system) {
    return 'Źródła $system';
  }

  @override
  String get sourcesAsking => 'Szukanie w dodatkach…';

  @override
  String get sourcesSearchingLinks => 'Szukanie źródeł…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links źródeł',
      many: '$links źródeł',
      few: '$links źródła',
      one: '$links źródło',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons dodatków',
      many: '$addons dodatków',
      few: '$addons dodatków',
      one: '$addons dodatku',
    );
    return '$_temp0 z $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Znaleziono $count źródeł',
      many: 'Znaleziono $count źródeł',
      few: 'Znaleziono $count źródła',
      one: 'Znaleziono $count źródło',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count źródeł',
      many: '$count źródeł',
      few: '$count źródła',
      one: '$count źródło',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count źródeł',
      many: '$count źródeł',
      few: '$count źródła',
      one: '$count źródło',
    );
    return '$_temp0, niedostępne: $unavailable';
  }

  @override
  String sourcesWorking(int count) {
    return 'Działające: $count';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return 'Działające: $working, niedostępne: $unavailable';
  }

  @override
  String sourcesUnavailable(int count) {
    return 'Niedostępne: $count';
  }

  @override
  String get sourcesTopPick => 'Najlepszy wybór';

  @override
  String sourcesReady(int count) {
    return 'Gotowe do odtwarzania ($count)';
  }

  @override
  String get sourcesTested => 'Sprawdzone';

  @override
  String get sourcesDirect => 'Bezpośrednie';

  @override
  String get sourcesNoneForTitle => 'Brak źródeł dla tego tytułu';

  @override
  String get sourcesWaiting => 'Oczekiwanie…';

  @override
  String sourcesBlocked(int status) {
    return 'Zablokowane ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Nie znaleziono ($status)';
  }

  @override
  String get sourcesUnreachable => 'Nieosiągalne';

  @override
  String get sourcesTimedOut => 'Przekroczono czas';

  @override
  String get sourcesClearFilters => 'Wyczyść filtry';

  @override
  String get sourcesEmptyNoneOn =>
      'Nie jest włączony żaden dodatek ani scraper, który szuka źródeł. Dodaj go w sekcji Rozszerzenia.';

  @override
  String get sourcesEmptyNoId =>
      'Ten tytuł nie ma identyfikatora TMDB ani IMDb, więc nie można znaleźć źródeł';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Żaden z twoich dodatków nie ma źródeł dla tego rodzaju tytułów.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Żaden z twoich scraperów nie ma źródeł dla tego rodzaju tytułów.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Żaden z twoich dodatków ani scraperów nie ma źródeł dla tego rodzaju tytułów.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Żaden dodatek nie podał źródeł dla tego tytułu.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Żaden dodatek ani scraper nie podał źródeł dla tego tytułu.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Wszystkie dodatki zawiodły. Sprawdź połączenie lub zaktualizuj dodatki.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Wszystkie dodatki i scrapery zawiodły. Sprawdź połączenie lub zaktualizuj rozszerzenia.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'Nie znaleziono źródeł. Dodatki z błędem: $failed z $total.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'Nie znaleziono źródeł. Dodatki i scrapery z błędem: $failed z $total.';
  }

  @override
  String get bookmarkRemoved => 'Usunięto z zakładek';

  @override
  String get libraryUndo => 'Cofnij';

  @override
  String get libraryCantOpen => 'Nie można stąd otworzyć tego tytułu.';

  @override
  String get libraryRemoveFailed => 'Nie udało się usunąć. Spróbuj ponownie.';

  @override
  String get libraryStillLoading =>
      'Rozszerzenia wciąż się wczytują. Spróbuj ponownie za chwilę.';

  @override
  String get historyTitle => 'Historia oglądania';

  @override
  String get historyOff =>
      'Historia oglądania jest wyłączona, więc nic nowego tu nie trafi.';

  @override
  String get libraryDownloadQueue => 'Kolejka pobierania';

  @override
  String get libraryInProgress => 'W trakcie';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'pobieranie: $countString';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'w kolejce: $countString';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'oczekujące: $countString';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'wstrzymane: $countString';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'z błędem: $countString';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'gotowe: $countString';
  }

  @override
  String get libraryStatusQueued => 'W kolejce';

  @override
  String get libraryStatusStarting => 'Rozpoczynanie';

  @override
  String get libraryStatusWaiting => 'Oczekiwanie';

  @override
  String get libraryReasonNoSpace => 'Za mało miejsca';

  @override
  String get libraryReasonConnection => 'Utracono połączenie';

  @override
  String get libraryReasonNoAccess => 'Brak dostępu do folderu';

  @override
  String get libraryReasonLink => 'Link już nie działa';

  @override
  String get libraryReasonNoLink => 'Nie znaleziono źródła';

  @override
  String get libraryFindsLink => 'Szukanie nowego linku';

  @override
  String get libraryReasonUnsupported => 'Tego rodzaju nie można zapisać';

  @override
  String get libraryFileGone =>
      'Nie znaleziono pliku. Został przeniesiony lub usunięty.';

  @override
  String get libraryFileOutOfReach =>
      'Folder jest nieosiągalny. Czy karta lub dysk są podłączone?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Pokaż odcinki';

  @override
  String get libraryHideEpisodes => 'Ukryj odcinki';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / ok. $total';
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
    return 'Około $size';
  }

  @override
  String get settingsGroupPreferences => 'Preferencje';

  @override
  String get settingsGroupApp => 'Aplikacja';

  @override
  String get settingsSkystreamLine => 'Repozytoria i ich rozszerzenia';

  @override
  String get settingsNuvioLine => 'Scrapery, które szukają źródeł';

  @override
  String get settingsStremioLine => 'Katalogi, źródła i napisy';

  @override
  String get settingsAppLine => 'Opcje programistyczne';

  @override
  String get settingsAboutLine => 'Twórca, społeczność, wersja';

  @override
  String get settingsNotSaved =>
      'Nie udało się tego zapisać. Zmiana działa do zamknięcia aplikacji.';

  @override
  String get settingsSkystream => 'Dostawcy SkyStream';

  @override
  String get settingsApp => 'Dane i narzędzia';

  @override
  String sourceNumber(int number) {
    return 'Źródło $number';
  }

  @override
  String get librarySelect => 'Zaznacz';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Zaznaczono: $countString';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Zaznaczono $selectedString z $countString';
  }

  @override
  String get librarySelectAll => 'Zaznacz wszystko';

  @override
  String get libraryDeselectAll => 'Odznacz wszystko';

  @override
  String get libraryCancelSelection => 'Anuluj zaznaczanie';

  @override
  String get librarySelectDone => 'Gotowe';

  @override
  String get libraryDeleteSelected => 'Usuń zaznaczone';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Usuń ($countString)';
  }

  @override
  String get libraryDeleteOne => 'Usunąć pobrany plik?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Usunąć $countString odcinków?',
      many: 'Usunąć $countString odcinków?',
      few: 'Usunąć $countString odcinki?',
      one: 'Usunąć $countString odcinek?',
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
      other: 'Usunąć $countString pobranych plików?',
      many: 'Usunąć $countString pobranych plików?',
      few: 'Usunąć $countString pobrane pliki?',
      one: 'Usunąć $countString pobrany plik?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return 'Plik „$name” zostanie usunięty z tego urządzenia.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pliki zostaną usunięte z tego urządzenia.',
      many: 'Pliki zostaną usunięte z tego urządzenia.',
      few: 'Pliki zostaną usunięte z tego urządzenia.',
      one: 'Plik zostanie usunięty z tego urządzenia.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Zwolni to $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'Pobrana część pliku „$name” zostanie usunięta.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pobrane części plików zostaną usunięte.',
      many: 'Pobrane części plików zostaną usunięte.',
      few: 'Pobrane części plików zostaną usunięte.',
      one: 'Pobrana część pliku zostanie usunięta.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Usunąć z listy?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Plików już nie ma na miejscu.',
      many: 'Plików już nie ma na miejscu.',
      few: 'Plików już nie ma na miejscu.',
      one: 'Pliku już nie ma na miejscu.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pliki są teraz nieosiągalne, więc pozostaną na swoim miejscu.',
      many: 'Pliki są teraz nieosiągalne, więc pozostaną na swoim miejscu.',
      few: 'Pliki są teraz nieosiągalne, więc pozostaną na swoim miejscu.',
      one: 'Plik jest teraz nieosiągalny, więc pozostanie na swoim miejscu.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Nie udało się usunąć pliku „$name”';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nie udało się usunąć $count plików',
      many: 'Nie udało się usunąć $count plików',
      few: 'Nie udało się usunąć $count plików',
      one: 'Nie udało się usunąć $count pliku',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pliki pozostaną na swoim miejscu. Usunąć je tylko z listy?',
      many: 'Pliki pozostaną na swoim miejscu. Usunąć je tylko z listy?',
      few: 'Pliki pozostaną na swoim miejscu. Usunąć je tylko z listy?',
      one: 'Plik pozostanie na swoim miejscu. Usunąć go tylko z listy?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Zachowaj';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count plików pozostaje na liście. Ich foldery są teraz nieosiągalne.',
      many:
          '$count plików pozostaje na liście. Ich foldery są teraz nieosiągalne.',
      few:
          '$count pliki pozostają na liście. Ich foldery są teraz nieosiągalne.',
      one:
          '$count plik pozostaje na liście. Jego folder jest teraz nieosiągalny.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nie udało się usunąć $count plików. Pozostają na liście.',
      many: 'Nie udało się usunąć $count plików. Pozostają na liście.',
      few: 'Nie udało się usunąć $count plików. Pozostają na liście.',
      one: 'Nie udało się usunąć $count pliku. Pozostaje na liście.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'Nie można tego jeszcze usunąć. Spróbuj ponownie za chwilę.';

  @override
  String get libraryDeleted => 'Usunięto';

  @override
  String get libraryCancelDownload => 'Anuluj pobieranie';

  @override
  String get libraryCancelQuestion => 'Anulować to pobieranie?';

  @override
  String libraryCancelBody(String size) {
    return 'Pobrana część ($size) zostanie usunięta.';
  }

  @override
  String get libraryDownloadFailed => 'Pobieranie nie powiodło się';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nie udało się rozpocząć $count pobierań. Spróbuj ponownie.',
      many: 'Nie udało się rozpocząć $count pobierań. Spróbuj ponownie.',
      few: 'Nie udało się rozpocząć $count pobierań. Spróbuj ponownie.',
      one: 'Nie udało się rozpocząć pobierania. Spróbuj ponownie.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint =>
      'Rozpocznie się po zakończeniu innego pobierania.';

  @override
  String get libraryWaits => 'Pobieranie wznowi się automatycznie.';

  @override
  String get libraryWaitsNetwork =>
      'Brak połączenia. Pobieranie wznowi się automatycznie.';

  @override
  String get libraryWaitsBusy =>
      'Witryna jest przeciążona. Pobieranie wznowi się automatycznie.';

  @override
  String get libraryOnlyWhileOpen =>
      'Pobieranie działa tylko przy otwartej aplikacji SkyStream.';

  @override
  String get libraryReasonTooLarge =>
      'Ten dysk nie obsługuje plików większych niż 4 GB';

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
    return '$hours godz. $minutes min';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes min';
  }

  @override
  String get libraryTimeSoon => 'mniej niż minuta';

  @override
  String get libraryPauseAll => 'Wstrzymaj wszystko';

  @override
  String get libraryResumeAll => 'Wznów wszystko';

  @override
  String get libraryDownloadAgain => 'Pobierz ponownie';

  @override
  String get libraryWaitingNetwork => 'Brak połączenia';

  @override
  String get libraryWaitingBusy => 'Witryna jest przeciążona';

  @override
  String libraryTimeLeft(String time) {
    return 'Pozostało: $time';
  }

  @override
  String get playerReasonUnsupported =>
      'tego rodzaju źródła nie da się odtworzyć na tym urządzeniu';

  @override
  String get homePreviousSlide => 'Poprzedni slajd';

  @override
  String get homeNextSlide => 'Następny slajd';

  @override
  String get bookmarkAdded => 'Dodano do zakładek';

  @override
  String syncedRemoved(String title) {
    return 'Usunięto z Trakt: $title';
  }

  @override
  String get exploreSource => 'Źródło treści';

  @override
  String get exploreSourceMovies => 'Filmy i seriale';

  @override
  String get exploreSourceMoviesFrom => 'Filmy i seriale z TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Anime z AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Źródło treści: $source';
  }

  @override
  String get exploreFilterOn => 'filtr włączony';

  @override
  String get searchProvidersNone => 'Brak pasujących dostawców';

  @override
  String get homeRefresh => 'Odśwież';

  @override
  String get exploreHeroFailed => 'Nie udało się wczytać tych tytułów';

  @override
  String get exploreNothingMatches => 'Nic nie pasuje do tych filtrów';

  @override
  String get exploreNothingHere => 'Teraz nic tu nie ma';

  @override
  String get settingsGroupAccounts => 'Konta i sieć';

  @override
  String get settingsLinkElsewhere =>
      'Otwórz ten adres na telefonie lub komputerze';

  @override
  String get settingsLinkNotOpened => 'Nie udało się otworzyć tego adresu';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'Odcinek $number';
  }

  @override
  String get titleEpisodeNoName => 'Odcinek';

  @override
  String titleEpisodesInRange(String range) {
    return 'Odcinki $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Ocena $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minut',
      many: '$count minut',
      few: '$count minuty',
      one: '$count minuta',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pozostało $count minut',
      many: 'Pozostało $count minut',
      few: 'Pozostały $count minuty',
      one: 'Pozostała $count minuta',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return 'Aplikacja $player nie jest zainstalowana, więc użyto wbudowanego odtwarzacza.';
  }

  @override
  String titlePlayerFailed(String player) {
    return 'Aplikacja $player nie mogła tego otworzyć, więc użyto wbudowanego odtwarzacza.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return 'Aplikacja $player może tego nie odtworzyć.';
  }

  @override
  String get sourcesRefresh => 'Odśwież';

  @override
  String get sourcesDetails => 'Szczegóły';

  @override
  String get sourcesDetailsHide => 'Ukryj';

  @override
  String sourcesStatusAddons(int count) {
    return 'Stan dodatków · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Scrapery Nuvio · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Dodatki i scrapery · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'Sprawdzone ID: $ids';
  }

  @override
  String get sourcesCopy => 'Kopiuj';

  @override
  String get sourcesCopied => 'Skopiowano diagnostykę';

  @override
  String get sourcesWhy => 'Dlaczego?';

  @override
  String get sourcesNoLink => 'To źródło nie ma działającego linku.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Nie udało się otworzyć: $name.';
  }

  @override
  String get seasonSpecials => 'Specjalne';

  @override
  String get libraryNoticeRunning => 'Pobieranie';

  @override
  String get libraryNoticeFinished => 'Pobrano';

  @override
  String get libraryNoticeStopped =>
      'Zatrzymano. Otwórz SkyStream, aby kontynuować.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Wspólny seans';

  @override
  String get partyStart => 'Rozpocznij wspólny seans';

  @override
  String get partyAbout =>
      'Każdy odtwarza film z własnych rozszerzeń. Wspólne są: miejsce w filmie, pauza i czat.';

  @override
  String get partyCode => 'Kod zaproszenia';

  @override
  String get partyShare => 'Udostępnij';

  @override
  String partyInvitation(String title, String code) {
    return 'Obejrzyj ze mną „$title” w SkyStream. Otwórz Ustawienia, wybierz „Dołącz za pomocą kodu” i wpisz $code.';
  }

  @override
  String get partyHere => 'Teraz na seansie';

  @override
  String get partyInvite => 'Zaproś';

  @override
  String get partyChat => 'Czat';

  @override
  String partyYou(String name) {
    return '$name (ty)';
  }

  @override
  String get partyGuest => 'Gość';

  @override
  String get partyHost => 'Gospodarz';

  @override
  String get partyReady => 'Gotowe';

  @override
  String get partyLooking => 'Szuka źródła';

  @override
  String get partyNoSource => 'Nie znaleziono źródła';

  @override
  String get partyAway => 'Chwilowo poza seansem';

  @override
  String get partyTogether => 'Rozpocznij wspólnie';

  @override
  String get partyHostStarts => 'Film uruchomi gospodarz.';

  @override
  String get partyComeBack => 'Wróć do filmu';

  @override
  String get partyMissing =>
      'Nie ma go w żadnym z twoich rozszerzeń. Wybierz źródło samodzielnie, a film włączy się w tym samym miejscu co u innych.';

  @override
  String get partyByHand =>
      'Wybierz źródło, a film włączy się w tym samym miejscu co u innych.';

  @override
  String get partyEveryone => 'Każdy może wstrzymać film';

  @override
  String get partyLeave => 'Opuść seans';

  @override
  String get partyName => 'Twoje imię';

  @override
  String get partyJoin => 'Dołącz za pomocą kodu';

  @override
  String get partyJoinLine =>
      'Oglądaj razem z osobą, która prowadzi wspólny seans';

  @override
  String get partyJoinNow => 'Dołącz';

  @override
  String get partyCodeWrong => 'Kod ma osiem znaków: litery i cyfry.';

  @override
  String get partyConnecting => 'Łączenie…';

  @override
  String get partyAgain => 'Ponowne łączenie…';

  @override
  String get partyNotThere =>
      'Nie ma seansu z tym kodem. Być może już się zakończył.';

  @override
  String get partyFull => 'Na tym seansie nie ma już miejsc.';

  @override
  String get partyTooMany => 'Zbyt wiele prób. Spróbuj ponownie za godzinę.';

  @override
  String get partyClosed =>
      'Wspólne seanse są teraz niedostępne. Spróbuj ponownie później.';

  @override
  String get partyOffline =>
      'Nie można połączyć się z seansem. Sprawdź połączenie.';

  @override
  String get partyOver => 'Seans się zakończył.';

  @override
  String get partyMessage => 'Wiadomość';

  @override
  String get partySend => 'Wyślij';

  @override
  String get partyNoMessages => 'Nie ma jeszcze wiadomości';

  @override
  String partyPaused(String name) {
    return 'Pauza dla wszystkich: $name';
  }

  @override
  String get partyYouPaused => 'Pauza dla wszystkich: ty';

  @override
  String partyWaitingFor(String name) {
    return 'Czekamy na: $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Czekamy na $count osób',
      many: 'Czekamy na $count osób',
      few: 'Czekamy na $count osoby',
      one: 'Czekamy na jedną osobę',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Na seansie jest $count osób',
      many: 'Na seansie jest $count osób',
      few: 'Na seansie są $count osoby',
      one: 'Na seansie jest jedna osoba',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Tylko gospodarz może wstrzymać film';

  @override
  String get partyOnlyHostJumps => 'Tylko gospodarz może przewijać film';

  @override
  String get partyOnlyHostPicks => 'Tylko gospodarz może wybrać, co oglądacie';

  @override
  String get partyGoesOn => 'Nadal bierzesz udział we wspólnym seansie.';

  @override
  String partySwitch(String title) {
    return 'Przełącz na „$title”';
  }

  @override
  String get partyNoSwitch => 'Teraz nie można wybrać innego filmu.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Opcje, napisy: $track';
  }

  @override
  String get playerSeekBar => 'Pasek postępu';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count godzin',
      many: '$count godzin',
      few: '$count godziny',
      one: '$count godzina',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minut',
      many: '$count minut',
      few: '$count minuty',
      one: '$count minuta',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sekund',
      many: '$count sekund',
      few: '$count sekundy',
      one: '$count sekunda',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time, całość: $length';
  }

  @override
  String get playerShowControls => 'Pokaż przyciski';

  @override
  String get playerNextEpisode => 'Następny odcinek';

  @override
  String playerNextEpisodeIn(int count) {
    return 'Następny za $count s';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'Rozpocznie się automatycznie za $count sekund';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pomija $count odcinka fillerowego',
      many: 'Pomija $count odcinków fillerowych',
      few: 'Pomija $count odcinki fillerowe',
      one: 'Pomija $count odcinek fillerowy',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Nie udało się tego zapisać.';

  @override
  String get settingsPlayerLine => 'Gesty, odtwarzanie, jakość, przyciski';

  @override
  String get settingsPlayerGestures => 'Gesty dotykowe';

  @override
  String get settingsPlayerPlayback => 'Odtwarzanie';

  @override
  String get settingsPlayerControls => 'Sterowanie';

  @override
  String get settingsMaximumVolume => 'Maksymalna głośność';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · głośniej niż w oryginale';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · bez wzmocnienia';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Powyżej 100% odtwarzacz wzmacnia dźwięk ponad nagrany poziom. Ciche filmy są głośniejsze, a głośne mogą być zniekształcone.';

  @override
  String get settingsQualityFilter => 'Tryb filtra jakości';

  @override
  String get settingsQualityFilterAll => 'Pokaż wszystkie (tylko sortowanie)';

  @override
  String get settingsQualityFilterAllLine =>
      'Źródła są sortowane według preferencji jakości, ale żadne nie jest ukryte.';

  @override
  String get settingsQualityFilterHideBelow =>
      'Ukryj źródła poniżej preferencji';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Widać tylko źródła w preferowanej jakości lub wyższej. Jeśli żadne nie pasuje, widać wszystkie.';

  @override
  String get settingsQualityFilterHideAbove =>
      'Ukryj źródła powyżej preferencji';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Widać tylko źródła w preferowanej jakości lub niższej (oszczędzanie danych). Jeśli żadne nie pasuje, widać wszystkie.';

  @override
  String get settingsQualityFilterNote =>
      'Progiem dla tego filtra jest preferencja jakości (Wi-Fi / mobilna).';

  @override
  String get settingsSubtitlesLine => 'Domyślne, rozmiar, kolor, pozycja';

  @override
  String get settingsSubtitlesAppearance => 'Wygląd';

  @override
  String get settingsSubtitlesPreview => 'Podgląd napisów';

  @override
  String get settingsNetworkLine => 'DNS przez HTTPS, proxy GitHuba';

  @override
  String get settingsDnsLine =>
      'Ustala adresy witryn przez szyfrowane połączenie, w całej aplikacji i jej rozszerzeniach.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · brak odpowiedzi, używany jest DNS urządzenia';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Wpisz adres zaczynający się od https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return 'Serwer $host nie odpowiada.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return 'Serwer $host odpowiada, ale nie jako serwer DNS przez HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return 'Serwer $host odmawia odpowiedzi tej aplikacji.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · blokuje reklamy';
  }

  @override
  String get settingsSaveAnyway => 'Zapisz mimo to';

  @override
  String get libraryFolder => 'Folder pobierania';

  @override
  String get libraryFolderUsual => 'Folder Pobrane na tym urządzeniu';

  @override
  String get libraryFolderOther => 'Inny folder';

  @override
  String get libraryFolderOtherHint => 'Na karcie, dysku lub gdzie indziej';

  @override
  String get libraryFolderNote =>
      'Filmy trafią tam do folderu Skystream. To, co jest już pobrane, pozostanie na swoim miejscu.';

  @override
  String get libraryFolderTrying =>
      'Sprawdzanie, czy aplikacja może tam zapisywać…';

  @override
  String get libraryFolderFull => 'W tym folderze nie ma już miejsca.';

  @override
  String get libraryFolderNotAllowed =>
      'Aplikacja nie ma pozwolenia na zapis w tym miejscu. Możesz to zmienić w ustawieniach urządzenia.';

  @override
  String get libraryFolderUnwritable =>
      'Aplikacja nie może zapisywać w tym folderze. Wybierz inny.';

  @override
  String get libraryFolderGone =>
      'Ten folder jest nieosiągalny. Czy dysk lub karta są nadal podłączone?';

  @override
  String get libraryFolderNoWindow =>
      'Na tym urządzeniu nie można wybrać folderu.';

  @override
  String get libraryParallel => 'Równoczesne pobierania';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Po $count',
      many: 'Po $count',
      few: 'Po $count',
      one: 'Po jednym',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Połączenia na pobieranie';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count połączeń',
      many: '$count połączeń',
      few: '$count połączenia',
      one: 'Jedno połączenie',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Więcej połączeń może przyspieszyć pobieranie. Niektóre witryny pozwalają tylko na jedno.';

  @override
  String get searchMoviesAndShows => 'Filmy i seriale';

  @override
  String searchIn(String what) {
    return 'Zakres wyszukiwania: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dostawców',
      many: '$count dostawców',
      few: '$count dostawcy',
      one: '$count dostawca',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count odpowiedzi',
      many: '$count odpowiedzi',
      few: '$count odpowiedzi',
      one: '$count odpowiedź',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'wszyscy odpowiedzieli',
      many: 'wszyscy odpowiedzieli',
      few: 'wszyscy odpowiedzieli',
      one: 'odpowiedział',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count błędów',
      many: '$count błędów',
      few: '$count błędy',
      one: '$count błąd',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weryfikacji w witrynach',
      many: '$count weryfikacji w witrynach',
      few: '$count weryfikacje w witrynach',
      one: '$count weryfikacja w witrynie',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Wyszukiwanie…';

  @override
  String get searchOneSiteCheck => 'Oczekiwanie na weryfikację w witrynie';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count wyników',
      many: '$count wyników',
      few: '$count wyniki',
      one: '$count wynik',
    );
    return 'Na razie $_temp0';
  }

  @override
  String get gridAddonGone => 'Ten dodatek jest wyłączony lub odinstalowany';

  @override
  String get gridManageAddons => 'Zarządzaj dodatkami';

  @override
  String get exploreSourceStremioFrom => 'Katalogi z twoich dodatków';

  @override
  String get exploreStremio => 'Eksploruj Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dodatków',
      many: '$count dodatków',
      few: '$count dodatki',
      one: '$count dodatek',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count katalogów',
      many: '$count katalogów',
      few: '$count katalogi',
      one: '$count katalog',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Żaden z twoich dodatków nie ma jeszcze źródeł. Zainstaluj taki, który je ma, aby coś odtworzyć.';

  @override
  String get exploreNoAddons => 'Brak dodatków';

  @override
  String get exploreNoAddonsHint =>
      'Zainstaluj dodatek Cinemeta, aby mieć katalogi, a potem dodatek ze źródłami.';

  @override
  String get exploreNoCatalogs => 'Brak katalogów do przeglądania';

  @override
  String get exploreNoCatalogsHint =>
      'Żaden z twoich dodatków nie ma katalogu. Ma go dodatek Cinemeta.';

  @override
  String get exploreCatalogsEmpty => 'Twoje katalogi są teraz puste';

  @override
  String get exploreSearchNone => 'Nie znaleziono wyników';

  @override
  String get exploreSearchNoneHint =>
      'Spróbuj z innym tytułem lub sprawdź pisownię.';

  @override
  String homeCheckRunning(String site) {
    return 'Automatyczna weryfikacja w witrynie $site…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'Tego źródła nie da się przewijać. Odtwarza się tylko od początku.';

  @override
  String get playerMinuteMissing =>
      'W tym wideo brakuje około minuty nagrania.';

  @override
  String get playerSubtitlesNotLoaded => 'Nie udało się wczytać tych napisów.';

  @override
  String get playerAudioNotPlayable =>
      'Nie można odtworzyć tej ścieżki dźwiękowej.';

  @override
  String get playerReasonUndecodable =>
      'to urządzenie nie odtwarza tego formatu wideo';

  @override
  String get settingsDefaultPlayerNote =>
      'Inny odtwarzacz musi być już zainstalowany. To, co w nim oglądasz, nie trafia do historii.';

  @override
  String get settingsLinkQrCode => 'Kod QR tego adresu';

  @override
  String get accountSubtitleServices => 'Usługi napisów';

  @override
  String get accountBuiltIn => 'Wbudowany dostęp';

  @override
  String get accountOwnKey => 'Własny klucz API';

  @override
  String get accountKeySaved => 'Zapisano klucz API';

  @override
  String get accountNotSet => 'Nie skonfigurowano';

  @override
  String accountSignedInAs(String name) {
    return 'Zalogowano jako $name';
  }

  @override
  String accountSetUp(String service) {
    return 'Skonfigurowano usługę $service.';
  }

  @override
  String get accountKeyOptional => 'Klucz API (opcjonalnie)';

  @override
  String get accountKeyNeeded => 'Wpisz klucz API.';

  @override
  String get accountBothOrNeither =>
      'Podaj nazwę i hasło albo zostaw oba pola puste.';

  @override
  String get accountShowPassword => 'Pokaż hasło';

  @override
  String get accountCreate => 'Utwórz konto';

  @override
  String get accountGetKey => 'Uzyskaj klucz';

  @override
  String get accountSubDlFetch =>
      'Możesz też się zalogować, aby pobrać klucz. Hasło nie jest zapisywane.';

  @override
  String accountKeyUnknown(String service) {
    return 'Usługa $service nie zna tego klucza. Skopiuj go ponownie ze swojego konta.';
  }

  @override
  String accountSignInRefused(String service) {
    return 'Usługa $service nie przyjmuje tej nazwy lub hasła.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'To konto $service nie ma jeszcze klucza. Utwórz go na stronie usługi.';
  }

  @override
  String accountNoAnswer(String service) {
    return 'Usługa $service nie odpowiada. Sprawdź połączenie.';
  }

  @override
  String accountPause(String service) {
    return 'Usługa $service prosi o przerwę. Spróbuj ponownie później.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other:
          'Usługa $service prosi o przerwę. Spróbuj ponownie za $minutes minut.',
      many:
          'Usługa $service prosi o przerwę. Spróbuj ponownie za $minutes minut.',
      few:
          'Usługa $service prosi o przerwę. Spróbuj ponownie za $minutes minuty.',
      one: 'Usługa $service prosi o przerwę. Spróbuj ponownie za minutę.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return 'Usługa $service odpowiedziała stroną internetową zamiast danych. Może ją blokować twoja sieć lub ochrona przed botami. Spróbuj w innej sieci.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return 'Usługa $service odpowiedziała stroną internetową zamiast danych. Może ją blokować twoja sieć lub ochrona przed botami. Spróbuj w innej sieci lub włącz DNS przez HTTPS (Ustawienia › Sieć).';
  }

  @override
  String accountUnreadable(String service) {
    return 'SkyStream nie rozumie odpowiedzi usługi $service.';
  }

  @override
  String get accountUnprotected =>
      'Chroniona pamięć tego komputera nie przyjmuje danych logowania SkyStream. Są one przechowywane w pliku ustawień aplikacji, gdzie mogą je odczytać inne programy.';

  @override
  String get settingsIntegrations => 'Integracje i metadane';

  @override
  String get settingsIntegrationsLine => 'Klucz TMDB, przyciski pomijania';

  @override
  String get settingsMetadata => 'Metadane';

  @override
  String get settingsSkipping => 'Przyciski pomijania';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Znajduje intro i napisy końcowe anime · Beta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Znajduje intro seriali · Beta';

  @override
  String get accountTmdbKey => 'Klucz API TMDB';

  @override
  String get accountTmdbNuvio => 'Używany jest klucz Nuvio';

  @override
  String get accountTmdbMissing =>
      'Nie ustawiono. Wymagają go sekcja Eksploruj i plakaty.';

  @override
  String get accountTmdbHelp =>
      'Filmy i seriale w sekcji Eksploruj, plakaty i opisy pochodzą z TMDB. Własny klucz jest bezpłatny.';

  @override
  String get accountTmdbLongToken =>
      'To długi token dostępu TMDB. Skopiuj zamiast niego krótszy klucz API.';

  @override
  String get accountTmdbEnter => 'Wpisz klucz TMDB';

  @override
  String get accountNuvioTmdbKey => 'Usuń klucz TMDB dla Nuvio';

  @override
  String get accountNuvioTmdbKeyLine => 'Zapisany wcześniej dla wtyczek Nuvio';

  @override
  String get accountNuvioTmdbRemove => 'Usunąć klucz TMDB dla Nuvio?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Wtyczki Nuvio będą wtedy używać tego samego klucza co reszta aplikacji.';

  @override
  String accountSignInEnded(String service) {
    return 'Sesja w usłudze $service wygasła.';
  }

  @override
  String get accountSignInAgain => 'Zaloguj się ponownie: Ustawienia › Konta.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Śledzenie postępów';

  @override
  String get accountSectionLine => 'Napisy, śledzenie postępów, Debrid i inne';

  @override
  String get accountConnected => 'Połączono';

  @override
  String get accountNotConnected => 'Nie połączono';

  @override
  String get accountEnded => 'Sesja wygasła. Zaloguj się ponownie.';

  @override
  String get accountStuck =>
      'SkyStream nie może odczytać danych logowania. Spróbuj ponownie lub zaloguj się jeszcze raz.';

  @override
  String get accountStuckKeyring =>
      'SkyStream nie może odczytać danych logowania. Odblokuj bazę kluczy lub zaloguj się jeszcze raz.';

  @override
  String accountConnect(String service) {
    return 'Połącz usługę $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Otwórz stronę usługi $service i zezwól tam na dostęp SkyStream. Kod zostanie wpisany automatycznie.';
  }

  @override
  String get accountCodeHelpScan => 'Możesz też zeskanować kod QR telefonem.';

  @override
  String get accountCodeHelpTv =>
      'Zeskanuj kod QR telefonem lub otwórz ten adres na dowolnym urządzeniu i wpisz kod. Potem zezwól tam na dostęp SkyStream.';

  @override
  String accountCodeOpen(String site) {
    return 'Otwórz $site';
  }

  @override
  String get accountCodeCopy => 'Kopiuj kod';

  @override
  String get accountCodeAsking => 'Pobieranie kodu…';

  @override
  String accountCodeWaiting(String service) {
    return 'Oczekiwanie na usługę $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return 'Brak połączenia z usługą $service. Ponawianie…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Przeglądarka się nie otworzyła. Otwórz adres $address na dowolnym urządzeniu i wpisz kod.';
  }

  @override
  String get accountCodeExpired => 'Kod wygasł.';

  @override
  String get accountCodeNew => 'Pobierz nowy kod';

  @override
  String accountDeclined(String service) {
    return 'Odmówiono dostępu na stronie usługi $service.';
  }

  @override
  String accountReadOnly(String service) {
    return 'Usługa $service zezwoliła tylko na odczyt, więc nie można było nic wysłać. Zezwól SkyStream także na zapis.';
  }

  @override
  String accountWrongApp(String service) {
    return 'Usługa $service nie akceptuje tej wersji SkyStream. Może pomóc aktualizacja.';
  }

  @override
  String get accountNotKept =>
      'To urządzenie nie mogło zapisać danych logowania, więc konto nie zostało połączone.';

  @override
  String get accountNoOwnBrowser =>
      'Nie można uruchomić własnej przeglądarki SkyStream.';

  @override
  String get accountNoOwnBrowserWindows =>
      'Nie można uruchomić własnej przeglądarki SkyStream. W systemie Windows 10 wymaga ona Microsoft WebView2 Runtime.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Nie udało się połączyć usługi $service';
  }

  @override
  String accountIsConnected(String service) {
    return 'Połączono usługę $service.';
  }

  @override
  String get accountDisconnect => 'Odłącz';

  @override
  String accountDisconnectAsk(String service) {
    return 'Odłączyć usługę $service?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'Obejrzane tytuły pozostaną w usłudze $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Informacje o $count obejrzanych tytułach nie zostały jeszcze wysłane i przepadną.',
      many:
          'Informacje o $count obejrzanych tytułach nie zostały jeszcze wysłane i przepadną.',
      few:
          'Informacje o $count obejrzanych tytułach nie zostały jeszcze wysłane i przepadną.',
      one:
          'Informacja o $count obejrzanym tytule nie została jeszcze wysłana i przepadnie.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Sesja w usłudze $service wygasła';
  }

  @override
  String accountStuckTitle(String service) {
    return 'Nie można odczytać danych logowania: $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'Zaloguj się ponownie, aby dalej synchronizować to, co oglądasz. Po odłączeniu obejrzane tytuły pozostaną w usłudze $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Informacje o $count obejrzanych tytułach nie zostały jeszcze wysłane. Po odłączeniu przepadną.',
      many:
          'Informacje o $count obejrzanych tytułach nie zostały jeszcze wysłane. Po odłączeniu przepadną.',
      few:
          'Informacje o $count obejrzanych tytułach nie zostały jeszcze wysłane. Po odłączeniu przepadną.',
      one:
          'Informacja o $count obejrzanym tytule nie została jeszcze wysłana. Po odłączeniu przepadnie.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Zaloguj się ponownie';

  @override
  String get playerTooHeavy =>
      'To wideo jest zbyt wymagające dla tego urządzenia.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'To wideo jest zbyt wymagające dla tego urządzenia. Lżejsza wersja: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'połączenie nie jest bezpieczne, sprawdź datę i godzinę na urządzeniu';

  @override
  String get playerReasonLinkGone => 'link już nie działa';

  @override
  String get playerPanelSourceSoftware => 'Dekodowanie programowe';

  @override
  String get playerPanelSourceChecked => 'Po weryfikacji w witrynie';

  @override
  String get playerPanelAudioUnread =>
      'Nie udało się odczytać ścieżek dźwiękowych';

  @override
  String get playerPanelAudioDelayKept => 'Zapamiętano dla tego tytułu';

  @override
  String get playerPanelTrackForced => 'Wymuszone';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'Komentarz twórców';

  @override
  String get playerPanelSubtitleFailed => 'Nie wczytano · Ponów';

  @override
  String get playerPanelSubtitleUnread => 'Nie udało się odczytać napisów';

  @override
  String get playerPanelSubtitleNoEpisode => 'Tego odcinka nie ma w pliku';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Na tym urządzeniu nie ma aplikacji do wybierania plików';

  @override
  String get playerPanelSubtitleSecond => 'Drugie napisy';

  @override
  String get playerSearchAllLanguages => 'Wszystkie języki';

  @override
  String get playerStyleStyled => 'Napisy stylizowane';

  @override
  String get playerStyleAsMade => 'Jak w oryginale';

  @override
  String get playerStyleMine => 'Mój styl';

  @override
  String get playerStatsEngine => 'Silnik';

  @override
  String get playerStatsPicture => 'Obraz';

  @override
  String get playerStatsVideo => 'Wideo';

  @override
  String get playerStatsHardware => 'sprzętowo';

  @override
  String get playerStatsSoftware => 'programowo';

  @override
  String get playerStatsBuffer => 'Bufor';

  @override
  String get playerStatsDropped => 'Pominięte klatki';

  @override
  String get playerStatsRow => 'Statystyki odtwarzania';

  @override
  String get playerStatsRowLine =>
      'Pokazuje na filmie dekoder, przepływność, bufor i pominięte klatki';

  @override
  String get playerSeekPicturesRow => 'Podgląd na pasku postępu';

  @override
  String get playerSubtitleLanguageAuto =>
      'Język aplikacji, a jeśli nie ma w nim napisów – angielski';

  @override
  String playerStartupTrying(String source) {
    return 'Próba: $source';
  }

  @override
  String get playerStartupChecking => 'Sprawdzanie źródeł…';

  @override
  String get playerStartupHeld => 'Wybierz źródło';

  @override
  String get playerStartupChooseFile => 'Wybierz plik';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count plików',
      many: '$count plików',
      few: '$count pliki',
      one: '$count plik',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Ponów';

  @override
  String get playerStartupElsewhere => 'Inny odtwarzacz';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Otwórz w aplikacji $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return 'Aplikacja $player nie wyśle nagłówków $headers, a źródło może ich wymagać.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return 'Aplikacja $player odtworzy to od początku.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return 'Aplikacji $player nie ma na tym urządzeniu.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return 'Aplikacja $player nie otworzyła linku.';
  }

  @override
  String get nuvioSearchForStreams => 'Szukaj źródeł';

  @override
  String get stremioSearchAddons => 'Szukaj w dodatkach';

  @override
  String sourcesDebridSending(String service) {
    return 'Wysyłanie linku magnet do usługi $service…';
  }

  @override
  String get sourcesDebridReading => 'Odczytywanie zawartości torrenta…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: przygotowywanie…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: pobieranie $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'Uzyskiwanie bezpośredniego linku…';

  @override
  String get titleForgetFailed => 'Nie udało się usunąć tego tytułu z historii';

  @override
  String get titleStillLoading =>
      'Wciąż się wczytuje. Trwa to dłużej niż zwykle.';

  @override
  String get titleOpening => 'Otwieranie…';

  @override
  String get titleBookmarked => 'W zakładkach';

  @override
  String get titleNameCopied => 'Skopiowano do schowka';

  @override
  String titleRuntimeShort(int count) {
    return '$count min';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours godz.';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours godz. $minutes min';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'Odcinek $number sezonu $season';
  }

  @override
  String get titleNextEpisode => 'Następny odcinek';

  @override
  String titleAirsIn(String episode) {
    return '$episode już za';
  }

  @override
  String get titleAiringNow => 'Trwa emisja';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days dni',
      many: '$days dni',
      few: '$days dni',
      one: '$days dzień',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours godz.';
  }

  @override
  String get titleSortAscending => 'Kolejność odcinków: rosnąco';

  @override
  String get titleSortDescending => 'Kolejność odcinków: malejąco';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Odcinki od $from do $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, zmień zakres';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label odc. specjalny $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'Odcinek specjalny $episode';
  }

  @override
  String get titleMarkWatched => 'Oznacz jako obejrzany';

  @override
  String get titleMarkUnwatched => 'Oznacz jako nieobejrzany';

  @override
  String get titleMarkUpTo => 'Oznacz ten i poprzednie jako obejrzane';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString odcinków oznaczonych jako obejrzane',
      many: '$countString odcinków oznaczonych jako obejrzane',
      few: '$countString odcinki oznaczone jako obejrzane',
      one: '$countString odcinek oznaczony jako obejrzany',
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
      other: '$countString odcinków oznaczonych jako nieobejrzane',
      many: '$countString odcinków oznaczonych jako nieobejrzane',
      few: '$countString odcinki oznaczone jako nieobejrzane',
      one: '$countString odcinek oznaczony jako nieobejrzany',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Cofnij: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. Przycisk Cofnij jest nad odcinkami.';
  }

  @override
  String get titleMarksUndone => 'Cofnięto';

  @override
  String get titleUndoFailed => 'Nie udało się cofnąć. Spróbuj ponownie.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Nie udało się wczytać: $season. Nic nie oznaczono.';
  }

  @override
  String get titleMarksNotSaved => 'Nie udało się zapisać. Nic nie oznaczono.';

  @override
  String titleLoadingSeason(String season) {
    return 'Ładowanie: $season…';
  }

  @override
  String get titleSelectEpisodes => 'Zaznacz odcinki';

  @override
  String get titleSelectThis => 'Zaznacz';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Zaznaczono: $countString';
  }

  @override
  String get titleSelectAll => 'Zaznacz wszystko';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Wszystkie ($countString)';
  }

  @override
  String get titleSelectSeasons => 'Wszystkie sezony';

  @override
  String get titleStopSelecting => 'Zakończ zaznaczanie';

  @override
  String get titleUnwatched => 'Nie obejrzano';

  @override
  String titleSelectNoSeason(String season) {
    return 'Nie udało się wczytać: $season. Nie zaznaczono nic więcej.';
  }

  @override
  String get titleFiller => 'Filler';

  @override
  String get titleRecap => 'Rekapitulacja';

  @override
  String get titleSkipFiller => 'Pomijaj odcinki fillerowe';

  @override
  String get titleSkipFillerLine => 'Fillery i rekapitulacje';

  @override
  String get titleCast => 'Obsada';

  @override
  String titleCastVoice(String name) {
    return 'Głos: $name';
  }

  @override
  String get titleTrailers => 'Zwiastuny i materiały';

  @override
  String get titleTrailer => 'Zwiastun';

  @override
  String titleTrailerNumber(int number) {
    return 'Zwiastun $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked dostawców',
      many: '$asked dostawców',
      few: '$asked dostawców',
      one: '$asked dostawcy',
    );
    return '$having z $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Przeszukano $count dostawców',
      many: 'Przeszukano $count dostawców',
      few: 'Przeszukano $count dostawców',
      one: 'Przeszukano $count dostawcę',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dostawców nie odpowiada',
      many: '$count dostawców nie odpowiada',
      few: '$count dostawcy nie odpowiadają',
      one: '$count dostawca nie odpowiada',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Przeszukiwanie twoich dostawców';

  @override
  String get titleMoreLikeThis => 'Podobne tytuły';

  @override
  String get nuvioChooseEpisode => 'Wybierz odcinek';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scraperów',
      many: '$count scraperów',
      few: '$count scrapery',
      one: '$count scraper',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'Szukaj w dodatkach: S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dodatków',
      many: '$count dodatków',
      few: '$count dodatki',
      one: '$count dodatek',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count źródeł',
      many: '$count źródeł',
      few: '$count źródła',
      one: '$count źródło',
    );
    return '$_temp0, nie do zapisania: $others';
  }

  @override
  String get titleTorrentsStay =>
      'Na tym urządzeniu torrenty są odtwarzane we wbudowanym odtwarzaczu.';

  @override
  String titleTorrentRefused(String player) {
    return 'System nie pozwolił SkyStream działać w tle podczas używania aplikacji $player, więc użyto wbudowanego odtwarzacza.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'Ten torrent zawiera kilka plików wideo, a aplikacja $player nie może zapytać, który wybrać, więc użyto wbudowanego odtwarzacza.';
  }

  @override
  String get sourcesByHand => 'Szukaj ręcznie';

  @override
  String get sourcesByHandHelp =>
      'Wpisz tytuł lub ID TMDB. Ponownie przeszukane zostaną tylko scrapery Nuvio.';

  @override
  String get sourcesByHandField => 'Tytuł lub ID TMDB';

  @override
  String get sourcesByHandNeedsKey =>
      'Bez klucza TMDB działa tylko ID, np. tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'ID IMDb wymaga klucza TMDB. ID TMDB działa bez niego.';

  @override
  String get sourcesByHandIsFilm => 'To adres filmu, a tutaj jest serial.';

  @override
  String get sourcesByHandIsSeries => 'To adres serialu, a tutaj jest film.';

  @override
  String get sourcesByHandFailed =>
      'Wyszukiwanie w TMDB nie powiodło się. ID zadziała mimo to.';

  @override
  String sourcesByHandId(String id) {
    return 'ID TMDB $id';
  }

  @override
  String get sourcesByHandReset => 'Resetuj';

  @override
  String sourcesSearchingFor(String title) {
    return 'Szukanie: $title';
  }

  @override
  String get titleFindStreams => 'Przejdź do źródeł';

  @override
  String get titleDirectLinks => 'Więcej źródeł';

  @override
  String get titleDirectFromScrapers =>
      'Źródła znalezione według ID TMDB, od najlepszych.';

  @override
  String get titleDirectFromAddons => 'Z twoich dodatków, od najlepszych.';

  @override
  String get titleDirectFromBoth =>
      'Z twoich dodatków i scraperów, od najlepszych.';

  @override
  String get titleStreamsFromAddons => 'Źródła z włączonych dodatków';

  @override
  String get titleNoAddonHasIt =>
      'Żaden z twoich dodatków nie ma źródeł dla tego tytułu.';

  @override
  String get titleNoDirectNotLinked =>
      'To anime nie jest powiązane z TMDB, więc nie można znaleźć więcej źródeł.';

  @override
  String get titleNoDirectNeedsKey =>
      'Aplikacja nie ma klucza TMDB, więc nie można znaleźć więcej źródeł.';

  @override
  String get titleNoDirectKeyRefused =>
      'Klucz TMDB został odrzucony, więc nie można znaleźć więcej źródeł.';

  @override
  String get titleNoDirectUnreachable =>
      'Nie udało się połączyć z TMDB, więc nie można znaleźć więcej źródeł.';

  @override
  String get titleDetailRelease => 'Premiera';

  @override
  String get titleDetailAwards => 'Nagrody';

  @override
  String get titleDetailAddon => 'Dodatek';

  @override
  String get titleDetailImdbId => 'ID IMDb';

  @override
  String get titleStatusRumored => 'Pogłoski';

  @override
  String get titleStatusPlanned => 'W planach';

  @override
  String get titleStatusInProduction => 'W produkcji';

  @override
  String get titleStatusPostProduction => 'Postprodukcja';

  @override
  String get titleStatusReleased => 'Wydany';

  @override
  String get titleStatusReturning => 'Kontynuowany';

  @override
  String get titleStatusEnded => 'Zakończony';

  @override
  String get titleStatusPilot => 'Odcinek pilotażowy';

  @override
  String get titleStatusNotReleased => 'Przed premierą';

  @override
  String get titleStatusOnHiatus => 'Przerwa w emisji';

  @override
  String titleCreditDirector(String names) {
    return 'Reżyseria: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Twórcy: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Scenariusz: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names i $count innych osób',
      many: '$names i $count innych osób',
      few: '$names i $count inne osoby',
      one: '$names i $count inna osoba',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'Pobieranie w kolejce';

  @override
  String get downloadIsStarting => 'Rozpoczynanie pobierania';

  @override
  String downloadIsRunning(String percent) {
    return 'Pobieranie $percent';
  }

  @override
  String get downloadIsPaused => 'Pobieranie wstrzymane';

  @override
  String get downloadIsWaiting => 'Pobieranie oczekuje';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString procent';
  }

  @override
  String get titleDetailWriter => 'Scenariusz';

  @override
  String get titleProduction => 'Produkcja';

  @override
  String titleTagline(String tagline) {
    return '„$tagline”';
  }

  @override
  String get titleSelectSource => 'Wybierz źródło';

  @override
  String get titleDownloadChecking => 'Sprawdzanie…';

  @override
  String get titleDownloadSizeUnknown => 'Rozmiar nieznany';

  @override
  String get titleDownloadToUsual => 'Zostanie zapisane w folderze Pobrane';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Zostanie zapisane w folderze $folder';
  }

  @override
  String get titleDownloadToApp => 'Zostanie zapisane w plikach SkyStream';

  @override
  String get titleDownloadNone => 'Żadnego z tych źródeł nie można zapisać.';

  @override
  String get titleDownloadBegun => 'Rozpoczęto pobieranie';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Potem jeszcze $countString odcinków, każdy z podobnego źródła',
      many: 'Potem jeszcze $countString odcinków, każdy z podobnego źródła',
      few: 'Potem jeszcze $countString odcinki, każdy z podobnego źródła',
      one: 'Potem jeszcze $countString odcinek, z podobnego źródła',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Pierwszy z $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pobieranie $countString odcinków',
      many: 'Pobieranie $countString odcinków',
      few: 'Pobieranie $countString odcinków',
      one: 'Pobieranie $countString odcinka',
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

    return 'Do kolejki pobierania dodano tylko $countString z $totalString odcinków.';
  }

  @override
  String get titleDownloadOpenSettings => 'Ustawienia urządzenia';

  @override
  String get titleNoEpisodesNotLinked =>
      'To anime nie jest powiązane z TMDB, więc nie można wyświetlić listy odcinków.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'Aplikacja nie ma klucza TMDB, więc nie można wyświetlić listy odcinków.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'Klucz TMDB został odrzucony, więc nie można wyświetlić listy odcinków.';

  @override
  String get titleNoEpisodesUnreachable =>
      'Nie udało się połączyć z TMDB, więc nie można wyświetlić listy odcinków.';

  @override
  String get titleCopyOutOfReach =>
      'Pobrana kopia jest nieosiągalna. Czy karta lub dysk są podłączone?';

  @override
  String get titleSelectEpisode => 'Wybierz odcinek';

  @override
  String get playerReasonLinkNotRenewed =>
      'link wygasł i nie udało się go odnowić';

  @override
  String get extFilesMissing => 'Brakuje plików rozszerzenia';

  @override
  String get extFaultEmpty => 'Wpisz adres lub kod';

  @override
  String get extFaultEmptyAddress => 'Wpisz adres';

  @override
  String get extFaultBadAddress => 'To nie jest adres internetowy ani kod';

  @override
  String get extFaultNoAddress => 'To nie jest adres internetowy';

  @override
  String get extFaultUnknownCode =>
      'Żadne repozytorium nie ma tego kodu. Sprawdź pisownię.';

  @override
  String get extFaultCodeServiceBusy =>
      'Usługa obsługująca kody jest przeciążona. Spróbuj ponownie za minutę lub wpisz adres repozytorium.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Pod tym adresem jest strona internetowa. Adres dodatku prowadzi do pliku, często manifest.json.',
      'other': 'Pod tym adresem jest strona internetowa. Adres repozytorium prowadzi do pliku, często z końcówką .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Pod tym adresem jest plik, ale to nie dodatek',
      'other': 'Pod tym adresem jest plik, ale to nie repozytorium',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Plik repozytorium jest uszkodzony i nie można go odczytać. Naprawić może go tylko właściciel.';

  @override
  String get extFaultChangedKind =>
      'Pod tym adresem jest teraz coś innego niż wcześniej. Usuń go, a potem dodaj ponownie.';

  @override
  String get extFollowAgain =>
      'Pod tym adresem jest teraz jedno repozytorium, a nie ich lista. Przestań go obserwować, a potem dodaj ponownie.';

  @override
  String get extFaultEmptyList => 'Lista nie zawiera nic do zainstalowania';

  @override
  String extFaultTooMany(String count) {
    return 'Lista jest za długa dla tej aplikacji (najwyżej $count)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Nie znaleziono witryny $host. Sprawdź połączenie i adres.',
      'other': 'Nie znaleziono tego adresu. Sprawdź go i połączenie.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Nie udało się połączyć z witryną $host. Sprawdź połączenie lub spróbuj później.',
      'other':
          'Nie udało się połączyć. Sprawdź połączenie lub spróbuj później.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Witryna $host zbyt długo nie odpowiada. Spróbuj ponownie później.',
      'other':
          'Zbyt długie oczekiwanie na odpowiedź. Spróbuj ponownie później.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Połączenie z witryną $host nie jest bezpieczne. Sprawdź datę i godzinę na urządzeniu.',
      'other': 'Połączenie nie jest bezpieczne. Sprawdź datę i godzinę na urządzeniu.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Jeśli GitHub jest u ciebie zablokowany, włącz „Proxy GitHuba”.';
  }

  @override
  String get extFaultNotFound => 'Pod tym adresem nic nie ma';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Witryna $host odmawia odpowiedzi tej aplikacji',
      'other': 'Witryna odmawia odpowiedzi tej aplikacji',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Witryna $host prosi o przerwę. Spróbuj ponownie za kilka minut.',
      'other': 'Witryna prosi o przerwę. Spróbuj ponownie za kilka minut.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Witryna $host ma teraz problem (błąd $number). Spróbuj później.',
      'other': 'Serwer ma teraz problem (błąd $number). Spróbuj później.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Plik jest za duży, aby go wczytać (najwyżej $size)';
  }

  @override
  String get extFaultNoRoom =>
      'Twoje repozytoria są razem za duże. Najpierw usuń jedno z nich.';

  @override
  String get extFaultBadDownload => 'Pobrany plik jest uszkodzony';

  @override
  String get extFaultWrongPlugin =>
      'Pobrany plik to inne rozszerzenie niż na liście, więc nie został zainstalowany';

  @override
  String get extFaultNameClash =>
      'Zainstalowane rozszerzenie używa tej samej nazwy folderu';

  @override
  String get extFaultReservedName =>
      'Ta nazwa jest zastrzeżona dla aplikacji, więc instalacja nie jest możliwa';

  @override
  String get extFaultNoSpace => 'Na tym urządzeniu nie ma już miejsca';

  @override
  String get extFaultMemory =>
      'Potrzeba więcej pamięci RAM, niż to urządzenie może przydzielić';

  @override
  String get extFaultHung =>
      'Dwukrotny brak odpowiedzi. Następna próba po ponownym uruchomieniu aplikacji.';

  @override
  String get extFaultLoadFailed => 'Nie można wczytać';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Nie można wczytać: $words';
  }

  @override
  String get playerPipRowOn =>
      'Po wyjściu z aplikacji wideo jest dalej odtwarzane w małym oknie';

  @override
  String get playerPictureInPicture => 'Obraz w obrazie';

  @override
  String get playerInPictureInPicture =>
      'Odtwarzanie w trybie obrazu w obrazie';

  @override
  String get playerBringPictureBack => 'Przywróć obraz';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'Pozostało: $time, całość: $length';
  }

  @override
  String get playerShowTimeLeft => 'Pokaż pozostały czas';

  @override
  String get playerShowTimePlayed => 'Pokaż odtworzony czas';

  @override
  String get playerAutoplayNextTitle => 'Odtwarzaj następny odcinek';

  @override
  String get playerAutoplayNextOn =>
      'Po zakończeniu odcinka następny rozpoczyna się automatycznie';

  @override
  String get playerAutoplayNextOff =>
      'Następny odcinek jest proponowany, ale nie rozpoczyna się automatycznie';

  @override
  String get settingsSkipFillerLine => 'Pomija fillery i rekapitulacje w anime';

  @override
  String get playerBufferLength => 'Długość bufora';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'Do $minutes min';
  }

  @override
  String get playerBufferLengthNote =>
      'Dłuższy bufor pomaga przy niestabilnym połączeniu. Ograniczeniem jest pamięć RAM: im lepszy obraz, tym mniej minut się zmieści.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'Do $minutes min, wideo HLS do 2 min';
  }

  @override
  String get playerDecoder => 'Dekoder';

  @override
  String get playerDecoderAutoLine => 'Odpowiedni dla tego urządzenia';

  @override
  String get playerDecoderDeviceFirst => 'Najpierw urządzenie';

  @override
  String get playerDecoderDeviceFirstLine =>
      'Aplikacja dekoduje to, czego nie potrafi urządzenie';

  @override
  String get playerDecoderAppFirst => 'Najpierw aplikacja';

  @override
  String get playerDecoderAppFirstLine =>
      'Wypróbuj, gdy obraz jest zniekształcony. Zużywa więcej energii';

  @override
  String get playerDecoderDeviceOnly => 'Tylko urządzenie';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'To, czego urządzenie nie potrafi zdekodować, nie jest odtwarzane';

  @override
  String get playerDecoderAppSound => 'Obraz: urządzenie, dźwięk: aplikacja';

  @override
  String get playerDecoderAppSoundLine =>
      'Wypróbuj, gdy dźwięku nie ma lub się przerywa';

  @override
  String get playerDecoderDeviceSound =>
      'Obraz: urządzenie, dźwięk: najpierw urządzenie';

  @override
  String get playerDecoderDeviceSoundLine =>
      'Aplikacja dekoduje tylko dźwięk, którego nie potrafi urządzenie';

  @override
  String get playerDecoderSwitchOn =>
      'Wideo dekoduje karta graficzna, co oszczędza energię';

  @override
  String get playerDecoderSwitchOff =>
      'Wideo dekoduje procesor. Może to pomóc, gdy obraz jest zniekształcony';

  @override
  String get playerNightMode => 'Tryb nocny';

  @override
  String get playerNightModeLine =>
      'Podgłaśnia ciche głosy i ścisza głośne sceny';

  @override
  String get playerNightModeNotHls =>
      'Podgłaśnia ciche głosy i ścisza głośne sceny, ale nie w wideo HLS';

  @override
  String get playerPassthrough => 'Przekazywanie dźwięku';

  @override
  String get playerPassthroughAutoLine =>
      'Telewizor lub amplituner dostaje oryginalny dźwięk, np. Dolby, jeśli może go odtworzyć';

  @override
  String get playerPassthroughOffLine =>
      'Dźwięk dekoduje to urządzenie. Wypróbuj, gdy nic nie słychać';

  @override
  String get playerPassthroughNightMode =>
      'Nieużywane, gdy tryb nocny jest włączony';

  @override
  String get playerPassthroughAppSound =>
      'Nieużywane, gdy dźwięk dekoduje aplikacja';

  @override
  String get playerAdvanced => 'Zaawansowane';

  @override
  String get playerToneMapping => 'Mapowanie tonów';

  @override
  String get playerToneMappingNote =>
      'Wygląd wideo HDR na ekranie bez HDR. Wypróbuj inne, gdy filmy są za ciemne lub za blade.';

  @override
  String get playerDeinterlace => 'Usuwanie przeplotu';

  @override
  String get playerDeinterlaceNote =>
      'Usuwa cienkie linie widoczne podczas ruchu w nagraniach telewizyjnych.';

  @override
  String get playerBackgroundAudio => 'Odtwarzanie w tle';

  @override
  String get playerBackgroundAudioLine =>
      'Słychać wideo po otwarciu innej aplikacji lub wyłączeniu ekranu';

  @override
  String get settingsCrashNotice => 'Nieoczekiwane zamknięcie SkyStream.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Zapisz raport: $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Udostępnij raport';

  @override
  String get settingsCrashNoticeSave => 'Zapisz raport…';

  @override
  String get settingsResetAlso =>
      'Pobrane pliki oraz dane logowania do usług debrid i śledzenia postępów pozostaną. Konta napisów i własne klucze API zostaną usunięte z aplikacji.';

  @override
  String get settingsResetConfirm => 'Resetuj';

  @override
  String get settingsResetClearing => 'Czyszczenie…';

  @override
  String get settingsResetDone =>
      'Wyczyszczono ustawienia, zakładki i historię.';

  @override
  String get settingsResetRefused =>
      'Nie udało się zresetować. Nic się nie zmieniło.';

  @override
  String get settingsResetNeedsRoom => 'Może być potrzebne wolne miejsce.';

  @override
  String get settingsResetPartly => 'Nie wszystko udało się wyczyścić.';

  @override
  String get settingsResetAgain =>
      'Uruchom SkyStream ponownie i spróbuj jeszcze raz. Może być potrzebne wolne miejsce.';

  @override
  String get settingsFactoryStays =>
      'W pełni pobrane pliki pozostaną na tym urządzeniu, ale SkyStream nie będzie ich już pokazywać. Po zakończeniu SkyStream się zamknie. Otwórz aplikację ponownie, aby zacząć od nowa.';

  @override
  String get settingsFactorySure => 'Rozumiem, że tego nie można cofnąć';

  @override
  String get settingsFactoryStopped =>
      'Reset został przerwany. Nieukończone pobierania mogły zostać usunięte, a wszystko inne jest bez zmian. Zwolnij trochę miejsca i spróbuj ponownie.';

  @override
  String get settingsFactoryDownloads =>
      'Nie udało się usunąć nieukończonych pobierań.';

  @override
  String get settingsFactoryDownloadsOff =>
      'Pobieranie znów zadziała po ponownym uruchomieniu SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'Nie udało się usunąć danych logowania: systemowy magazyn haseł jest zablokowany lub nie odpowiada.';

  @override
  String get settingsFactoryRest => 'Usuń resztę';

  @override
  String get settingsFactoryRefused =>
      'Android nie pozwolił SkyStream usunąć danych. Możesz to zrobić na stronie aplikacji w ustawieniach Androida: „Pamięć”, a potem „Wyczyść dane”.';

  @override
  String get settingsFactoryOpenSettings => 'Ustawienia Androida';

  @override
  String get settingsFactoryDone =>
      'Gotowe. Otwórz SkyStream ponownie, aby zacząć od nowa.';

  @override
  String get settingsFactoryUnfinished =>
      'Nie udało się jeszcze usunąć wszystkiego. Inna aplikacja może wciąż używać któregoś pliku.';

  @override
  String get settingsResetOnly => 'Resetuj ustawienia';

  @override
  String get settingsResetOnlyLine =>
      'Ustawienia wrócą do domyślnych, a zapisane z nimi dane logowania zostaną usunięte. Wszystko inne pozostanie.';

  @override
  String get settingsSearch => 'Szukaj w ustawieniach';

  @override
  String get settingsLogs => 'Logi';

  @override
  String get settingsLogsNote =>
      'Ostatnie działania aplikacji, od najnowszych. Są też w raporcie, razem z ostatnimi awariami i informacją o urządzeniu. Mogą zawierać tytuły, witryny i nazwy folderów; hasła i klucze są usuwane.';

  @override
  String get settingsLogsEmpty => 'W logach nic jeszcze nie ma.';

  @override
  String get settingsReportSaveAs => 'Zapisz…';

  @override
  String get settingsReportSave => 'Zapisz raport';

  @override
  String get settingsReportSaveLine =>
      'Jako plik tekstowy w Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Zapisano jako $file';
  }

  @override
  String get settingsReportFailed => 'Nie udało się utworzyć raportu.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream nie może tu zapisywać plików. Zezwól na to w ustawieniach urządzenia.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count licencji',
      many: '$count licencji',
      few: '$count licencje',
      one: '$count licencja',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Utworzono przy użyciu Flutter';

  @override
  String get settingsLicencesUnread => 'Nie udało się odczytać licencji.';

  @override
  String get settingsStorage => 'Pamięć i reset';

  @override
  String get settingsCacheNotCleared =>
      'Części pamięci podręcznej nie udało się wyczyścić.';

  @override
  String updateYouHave(String version) {
    return 'Masz wersję $version';
  }

  @override
  String get updateWhatsNew => 'Co nowego';

  @override
  String get updateHide => 'Ukryj';

  @override
  String get updateHideLine => 'Wstecz ukrywa to okno. Pobieranie trwa dalej.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version można już zainstalować.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Zainstaluj tutaj: $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream nie ma jeszcze pozwolenia na instalowanie aplikacji. Zezwól na to i spróbuj ponownie.';

  @override
  String get updateNotOpened =>
      'Instalator się nie otworzył. Spróbuj ponownie.';

  @override
  String get updateGone => 'Pobranego pliku już nie ma. Pobierz go ponownie.';

  @override
  String get updateStopped => 'Pobieranie zostało przerwane. Spróbuj ponownie.';

  @override
  String get updateNoNetwork =>
      'Nie udało się pobrać aktualizacji: brak sieci.';

  @override
  String get updateDamaged => 'Pobrany plik jest uszkodzony. Spróbuj ponownie.';

  @override
  String updateNoRoom(String size) {
    return 'Za mało miejsca: aktualizacja wymaga $size.';
  }

  @override
  String get updateNoFile => 'To wydanie nie ma pliku dla twojego urządzenia.';

  @override
  String get updateOpenPage => 'Strona wydania';

  @override
  String updateUpToDate(String when) {
    return 'Aktualna wersja · sprawdzono: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'Dostępna wersja SkyStream $version';
  }

  @override
  String updateComing(String percent) {
    return 'Pobieranie · $percent';
  }

  @override
  String get updateReadyLine => 'Gotowe do instalacji';

  @override
  String get updateChecking => 'Sprawdzanie…';

  @override
  String get updateNeverChecked => 'Jeszcze nie sprawdzono';

  @override
  String get updateCheckNoNetwork => 'Nie udało się sprawdzić: brak sieci';

  @override
  String get updateCheckNoAnswer =>
      'Nie udało się sprawdzić: GitHub nie odpowiada';

  @override
  String get updateCheckTooMany =>
      'Nie udało się sprawdzić: zbyt wiele zapytań. Spróbuj ponownie później.';

  @override
  String get updateCheckUnread =>
      'Nie udało się sprawdzić: nieczytelna odpowiedź GitHuba';

  @override
  String get providersAllOff => 'Twoi dostawcy są wyłączeni';

  @override
  String get providersAllOffBody => 'Włącz dostawcę w sekcji Rozszerzenia.';

  @override
  String get playerKeepRunningChannel => 'Torrenty w innym odtwarzaczu';

  @override
  String get playerKeepRunningTitle => 'SkyStream działa w tle';

  @override
  String get playerKeepRunningText =>
      'Inny odtwarzacz pobiera stąd wideo. „Zatrzymaj” kończy je też tam.';

  @override
  String get playerKeepRunningStop => 'Zatrzymaj';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'To dodatek $system. Dodaj go na stronie „$page”.',
      'other': 'To repozytorium $system. Dodaj je na stronie „$page”.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Sprawdzanie…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Repozytorium $done/$total: sprawdzanie…',
      many: 'Repozytorium $done/$total: sprawdzanie…',
      few: 'Repozytorium $done/$total: sprawdzanie…',
      one: 'Sprawdzanie $total repozytorium…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aktualizowanie $count dostawców…',
      many: 'Aktualizowanie $count dostawców…',
      few: 'Aktualizowanie $count dostawców…',
      one: 'Aktualizowanie $count dostawcy…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Offline · dostawcy działają';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count wymaga uwagi',
      many: '$count wymaga uwagi',
      few: '$count wymagają uwagi',
      one: '$count wymaga uwagi',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Nie udało się sprawdzić: $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nie udało się sprawdzić $count repozytoriów',
      many: 'Nie udało się sprawdzić $count repozytoriów',
      few: 'Nie udało się sprawdzić $count repozytoriów',
      one: 'Nie udało się sprawdzić $count repozytorium',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return 'zaktualizowano: $count';
  }

  @override
  String get extHubUpToDate => 'Aktualne';

  @override
  String get extHubAutomatic => 'Automatyczna aktualizacja';

  @override
  String get extNotChecked => 'Jeszcze nie sprawdzono';

  @override
  String extChecked(String when) {
    return 'sprawdzono $when';
  }

  @override
  String get extAgoNow => 'przed chwilą';

  @override
  String extAgoMinutes(int count) {
    return '$count min temu';
  }

  @override
  String extAgoHours(int count) {
    return '$count godz. temu';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dni temu',
      many: '$count dni temu',
      few: '$count dni temu',
      one: '$count dzień temu',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Instalowanie…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Aktualizowanie do $version…';
  }

  @override
  String get extRowUpdating => 'Aktualizowanie…';

  @override
  String get extRowRemoving => 'Usuwanie…';

  @override
  String get extRowLoading => 'Ładowanie…';

  @override
  String get extRowInstallFailed => 'Nie udało się zainstalować';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Nie udało się zaktualizować do $version';
  }

  @override
  String get extRowUpdateFailed => 'Nie udało się zaktualizować';

  @override
  String get extRowRemoveFailed => 'Nie udało się usunąć';

  @override
  String extRowUpdatedTo(String version) {
    return 'Zaktualizowano do $version';
  }

  @override
  String get extRowUpdated => 'Zaktualizowano';

  @override
  String get extRowRemoved => 'Usunięto';

  @override
  String extRowNewer(String version) {
    return 'Dostępna jest wersja $version';
  }

  @override
  String extCheckRunning(String host) {
    return 'Weryfikacja w witrynie $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'Nie udało się otworzyć witryny $host';
  }

  @override
  String extCheckBlocked(String host) {
    return 'Witryna $host blokuje tę aplikację';
  }

  @override
  String extCheckElsewhere(String host) {
    return 'Witryna $host prowadzi do innej witryny';
  }

  @override
  String extCheckNotCleared(String host) {
    return 'Witryna $host nadal wymaga weryfikacji';
  }

  @override
  String get extCheckOutdated => 'Wymaga nowszej wersji Android System WebView';

  @override
  String extCheckRefused(String host) {
    return 'Witryna $host nadal odrzuca tę aplikację';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return 'Witryna $host ciągle prosi o weryfikację';
  }

  @override
  String get extInstallCopy => 'Instaluj tę kopię';

  @override
  String extInstallNamed(String name) {
    return 'Instaluj: $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Instaluj tę kopię: $name';
  }

  @override
  String get extNotInAnyRepository => 'Brak w repozytoriach';

  @override
  String get extBadgeDown => 'Awaria';

  @override
  String get extBadgeSlow => 'Działa wolno';

  @override
  String get extBadgeBeta => 'Beta';

  @override
  String get extBadgeNew => 'Nowość';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString dostawców',
      many: '$countString dostawców',
      few: '$countString dostawcy',
      one: '$countString dostawca',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'zainstalowano: $countString';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'nowości: $countString';
  }

  @override
  String get extRepoEmpty => 'Pusta lista';

  @override
  String get extRepoFailed => 'Nie udało się wczytać';

  @override
  String extRepoFrom(String name) {
    return 'Z kolekcji $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Obserwuje $countString repozytoriów',
      many: 'Obserwuje $countString repozytoriów',
      few: 'Obserwuje $countString repozytoria',
      one: 'Obserwuje $countString repozytorium',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'W repozytoriach';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Przeszukaj $countString dostawców',
      many: 'Przeszukaj $countString dostawców',
      few: 'Przeszukaj $countString dostawców',
      one: 'Przeszukaj $countString dostawcę',
      zero: 'Szukaj dostawców',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Żaden dostawca nie pasuje do „$query”';
  }

  @override
  String get extNothingInstalled =>
      'Nic jeszcze nie zainstalowano. Otwórz repozytorium poniżej, aby zainstalować dostawców.';

  @override
  String get extFirstRunTitle => 'Dodaj repozytorium, aby mieć dostawców';

  @override
  String get extFirstRunBody =>
      'Repozytoria zawierają listy dostawców, których możesz zainstalować. Wklej adres lub wpisz kod.';

  @override
  String get extAddRepository => 'Dodaj repozytorium';

  @override
  String get refreshRepository => 'Odśwież';

  @override
  String extensionSystemOff(String system) {
    return 'Obsługa $system jest wyłączona';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Ustawienia · wersja $version';
  }

  @override
  String get extFormProviders => 'Dostawcy';

  @override
  String get extFormNoneOn => 'Żaden dostawca nie jest włączony';

  @override
  String get extFormAddress => 'Adres witryny';

  @override
  String get extFormAddressOwn => 'Domyślny adres rozszerzenia';

  @override
  String get extFormAddressOther => 'Inny adres…';

  @override
  String get extFormNothing => 'Nie ma tu nic do ustawienia.';

  @override
  String get extFormSwitchOn =>
      'Włącz to rozszerzenie, aby zobaczyć wszystkie ustawienia.';

  @override
  String get extFormNotRunning => 'Rozszerzenie teraz nie działa';

  @override
  String get extFormReading => 'Odczytywanie ustawień…';

  @override
  String extFormMissing(String reason) {
    return 'Może brakować części ustawień: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Odrzucić zmiany?';

  @override
  String get extFormDiscard => 'Odrzuć';

  @override
  String get extFormKeepEditing => 'Edytuj dalej';

  @override
  String get extFormNotSaved =>
      'Nie udało się zapisać. Twoje zmiany nadal tu są. Spróbuj ponownie.';

  @override
  String get extFormNoRoom =>
      'Nie udało się zapisać: na tym urządzeniu brakuje miejsca. Twoje zmiany nadal tu są. Zwolnij trochę miejsca i zapisz ponownie.';

  @override
  String get extFormSaved => 'Zapisano ustawienia';

  @override
  String extFormProvidersOff(int off, int all) {
    return 'Wyłączeni dostawcy: $off z $all';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'Zainstalowana zostanie wersja $version z repozytorium $repoName w miejsce obecnej kopii i odtąd tylko ono będzie dostarczać aktualizacje.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Wszystko, co ustawiono w tym rozszerzeniu, także hasła, pozostanie przy obecnej kopii i wróci, jeśli ją przywrócisz. Nowa kopia zaczyna od zera. Zainstaluj ją tylko wtedy, gdy ufasz repozytorium $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Kontynuuj od $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Kontynuuj od $time – tu przerwano na innym urządzeniu';
  }

  @override
  String extInstallFrom(String name) {
    return 'Instaluj z repozytorium $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Aktualizacje z';

  @override
  String get extDetailAlsoIn => 'Także w';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version (dostępna $newer)';
  }

  @override
  String get extDetailAuthors => 'Autorzy';

  @override
  String get extDetailLanguages => 'Języki';

  @override
  String get extDetailTypes => 'Rodzaje';

  @override
  String get extDetailSize => 'Rozmiar';

  @override
  String get extDetailPackage => 'Identyfikator pakietu';

  @override
  String get extDetailUnlisted =>
      'Nadal działa, ale nie dostaje już aktualizacji';

  @override
  String extDetailUndo(String name) {
    return 'Zainstaluj ponownie z repozytorium $name, aby to cofnąć';
  }

  @override
  String extRemoveBody(String name) {
    return 'Zakładki z rozszerzenia $name pozostaną. To, co ustawiono w tym rozszerzeniu, także hasła, pozostanie na tym urządzeniu, dopóki tego nie usuniesz.';
  }

  @override
  String get extForget => 'Usuń ustawienia rozszerzenia';

  @override
  String extForgetTitle(String name) {
    return 'Usunąć ustawienia rozszerzenia $name?';
  }

  @override
  String get extForgetBody =>
      'Wszystko, co rozszerzenie zachowało na tym urządzeniu, zostanie usunięte, także hasła. Po ponownej instalacji zacznie od zera.';

  @override
  String extForgotten(String name) {
    return 'Usunięto ustawienia rozszerzenia $name';
  }

  @override
  String extToastInstalled(String name) {
    return 'Zainstalowano: $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'Zaktualizowano: $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Nie udało się zainstalować: $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Nie udało się zaktualizować: $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Nie udało się usunąć: $name';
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
          'To usunie repozytorium i $countString zainstalowanych z niego dostawców.',
      many:
          'To usunie repozytorium i $countString zainstalowanych z niego dostawców.',
      few:
          'To usunie repozytorium i $countString zainstalowanych z niego dostawców.',
      one:
          'To usunie repozytorium i $countString zainstalowanego z niego dostawcę.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'To usunie repozytorium.';

  @override
  String get extRemoveRepoNothing => 'Nic z niego nie zainstalowano.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString dostawców pozostanie i będzie dostawać aktualizacje z repozytorium $name.',
      many:
          '$countString dostawców pozostanie i będzie dostawać aktualizacje z repozytorium $name.',
      few:
          '$countString dostawcy pozostaną i będą dostawać aktualizacje z repozytorium $name.',
      one:
          '$countString dostawca pozostanie i będzie dostawać aktualizacje z repozytorium $name.',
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
          '$countString dostawców pozostanie, ale nie dostanie już aktualizacji.',
      many:
          '$countString dostawców pozostanie, ale nie dostanie już aktualizacji.',
      few: '$countString dostawcy pozostaną, ale nie dostaną już aktualizacji.',
      one:
          '$countString dostawca pozostanie, ale nie dostanie już aktualizacji.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'Ustawienia usuniętych rozszerzeń, także hasła, pozostaną na tym urządzeniu.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'Kolekcja $name nie będzie już obserwowana.';
  }

  @override
  String get extRemoveRepoChanged => 'W międzyczasie coś się zmieniło.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'Zainstalowana zostanie wersja $version z repozytorium $repoName i odtąd tylko ono będzie dostarczać aktualizacje.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'To, co usunięta kopia zostawiła na tym urządzeniu, także hasła, należy tylko do niej i nowa kopia nie może tego odczytać. Zainstaluj nową kopię tylko wtedy, gdy ufasz repozytorium $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Odtwarza torrenty przez twoją usługę debrid, jako bezpośrednie linki.';

  @override
  String get debridNotPremium => 'To nie jest konto premium';

  @override
  String debridCodeRefused(String service) {
    return 'Usługa $service nie przyjmuje już tego kodu';
  }

  @override
  String get debridCodeUnread => 'Nie można teraz odczytać zapisanego kodu';

  @override
  String get debridStoreUnread => 'Nie można teraz odczytać chronionej pamięci';

  @override
  String get debridService => 'Usługa';

  @override
  String get debridCode => 'Kod';

  @override
  String get debridShowCode => 'Pokaż kod';

  @override
  String debridCodeFrom(String page) {
    return 'Skopiuj go ze strony $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Wpisz kod z usługi $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Wpisz kod z usługi $service. Zapisanego kodu nie można teraz odczytać.';
  }

  @override
  String get debridCodeSaved => 'Kod jest zapisany.';

  @override
  String get debridReplace => 'Zmień';

  @override
  String debridCodeWrong(String service) {
    return 'Według usługi $service ten kod jest nieprawidłowy. Skopiuj go ponownie ze strony swojego konta.';
  }

  @override
  String debridNoAnswer(String service) {
    return 'Usługa $service nie odpowiedziała na czas.';
  }

  @override
  String get debridOffline => 'Wygląda na to, że jesteś offline.';

  @override
  String debridTrouble(String service) {
    return 'Usługa $service ma teraz problemy.';
  }

  @override
  String debridTooMany(String service) {
    return 'Usługa $service dostała zbyt wiele zapytań. Poczekaj minutę.';
  }

  @override
  String debridBlocked(String service) {
    return 'Usługa $service odrzuca tę sieć. Przyczyną może być VPN lub dostawca internetu.';
  }

  @override
  String debridLocked(String service) {
    return 'Usługa $service zablokowała to konto.';
  }

  @override
  String debridSays(String service, String message) {
    return 'Odpowiedź usługi $service: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return 'SkyStream nie może odczytać odpowiedzi usługi $service. Spróbuj ponownie później.';
  }

  @override
  String get debridNotSaved =>
      'Nie udało się zapisać kodu. Czy dysk jest pełny?';

  @override
  String get debridNotDeleted =>
      'Nie udało się usunąć kodu. Czy dysk jest pełny?';

  @override
  String get debridCodeUnreadNote =>
      'Nie można teraz odczytać zapisanego kodu. Dopóki nie będzie to możliwe, debrid jest wyłączony.';

  @override
  String get debridStoreUnreadNote =>
      'Nie można teraz odczytać chronionej pamięci. Dopóki nie będzie to możliwe, zapisany w niej kod nie działa.';

  @override
  String get debridDisconnectBody =>
      'Zapisany kod zostanie usunięty. Aby połączyć się ponownie, trzeba będzie wpisać go jeszcze raz.';

  @override
  String get libraryReasonDebridSignIn => 'Zaloguj się do usługi debrid';

  @override
  String get libraryReasonDebridAccount => 'Wyczerpano limit konta debrid';

  @override
  String get libraryReasonDebridFetch => 'Usługa debrid nie mogła tego pobrać';

  @override
  String get libraryDebridFetches => 'Usługa debrid właśnie to pobiera';

  @override
  String get libraryNoticeOpen => 'Otwórz SkyStream, aby kontynuować.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString pobierań',
      many: '$countString pobierań',
      few: '$countString pobierania',
      one: '$countString pobieranie',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ukończono $count pobierań',
      many: 'Ukończono $count pobierań',
      few: 'Ukończono $count pobierania',
      one: 'Ukończono $count pobieranie',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zatrzymano $count pobierań',
      many: 'Zatrzymano $count pobierań',
      few: 'Zatrzymano $count pobierania',
      one: 'Zatrzymano $count pobieranie',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'Oczekiwanie na więcej wolnej pamięci RAM';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Instaluj wszystko ($countString)';
  }

  @override
  String get extAllInstalled => 'Wszystko zainstalowane';

  @override
  String get extStop => 'Zatrzymaj';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Instalowanie $atString z $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'błędy: $countString';
  }

  @override
  String get extInstallStopped => 'Zatrzymano';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'z innego repozytorium: $countString';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Zainstalowano z repozytorium $name';
  }

  @override
  String get extStopFollowing => 'Przestań obserwować';

  @override
  String extStopFollowingAsk(String name) {
    return 'Przestać obserwować kolekcję $name?';
  }

  @override
  String get extStopFollowingBody =>
      'Repozytoria z tej kolekcji pozostaną razem z rozszerzeniami. Nowe repozytoria z jej listy nie będą już dodawane.';

  @override
  String get extCollectionBrought => 'Dodane repozytoria';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Na liście jest jeszcze $count repozytoriów, których tu nie ma.',
      many: 'Na liście jest jeszcze $count repozytoriów, których tu nie ma.',
      few: 'Na liście są jeszcze $count repozytoria, których tu nie ma.',
      one: 'Na liście jest jeszcze $count repozytorium, którego tu nie ma.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone =>
      'Nie ma tu żadnego repozytorium z tej kolekcji.';

  @override
  String get extAddHelp => 'Wklej adres lub wpisz kod.';

  @override
  String get extAddField => 'Adres lub kod repozytorium';

  @override
  String get extAddPaste => 'Wklej';

  @override
  String get extAddNothingToPaste => 'Brak tekstu do wklejenia';

  @override
  String get extAddAdd => 'Dodaj';

  @override
  String get extAddAdding => 'Dodawanie…';

  @override
  String extAddReading(int done, int total) {
    return 'Repozytorium $done/$total…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Otwórz „$page”';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'Dodano: $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'Dodano: $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Dodano $count repozytoriów z kolekcji $name',
      many: 'Dodano $count repozytoriów z kolekcji $name',
      few: 'Dodano $count repozytoria z kolekcji $name',
      one: 'Dodano $count repozytorium z kolekcji $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return 'Dodano $count z $total repozytoriów z kolekcji $name';
  }

  @override
  String extAddAlready(String name) {
    return 'Już dodano · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Ustawienia, wymagają uwagi';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Zaktualizowano: $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Zaktualizowano: $first i $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zaktualizowano $count dostawców',
      many: 'Zaktualizowano $count dostawców',
      few: 'Zaktualizowano $count dostawców',
      one: 'Zaktualizowano $count dostawcę',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Nowy dostawca: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Nowi dostawcy: $first i $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nowych dostawców',
      many: '$count nowych dostawców',
      few: '$count nowi dostawcy',
      one: '$count nowy dostawca',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zaktualizowano $count rozszerzeń',
      many: 'Zaktualizowano $count rozszerzeń',
      few: 'Zaktualizowano $count rozszerzenia',
      one: 'Zaktualizowano $count rozszerzenie',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Nowe rozszerzenie: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Nowe rozszerzenia: $first i $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nowych rozszerzeń',
      many: '$count nowych rozszerzeń',
      few: '$count nowe rozszerzenia',
      one: '$count nowe rozszerzenie',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Nie wiadomo, dla którego repozytorium są ustawienia tego rozszerzenia, więc nowa kopia może je odczytać, także hasła. Zainstaluj ją tylko wtedy, gdy ufasz repozytorium $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Wszystko, co ustawiono w tym rozszerzeniu, także hasła, było przeznaczone dla kopii z repozytorium $repoName, więc nowa kopia to otrzyma. Zainstaluj ją tylko wtedy, gdy ufasz repozytorium $repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Wszystko, co ustawiono w tym rozszerzeniu, także hasła, jest zachowane dla kopii z repozytorium $source. Nowa kopia nie może tego odczytać. Zainstaluj ją tylko wtedy, gdy ufasz repozytorium $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Wszystko, co ustawiono w tym rozszerzeniu, także hasła, pozostanie przy obecnej kopii. Nowa kopia odzyska to, co ustawiono, gdy rozszerzenie pochodziło z repozytorium $repoName. Zainstaluj ją tylko wtedy, gdy ufasz repozytorium $repoName.';
  }

  @override
  String extKeptFrom(String source) {
    return 'Zachowano ustawienia dla repozytorium $source. Ta kopia nie może ich odczytać.';
  }

  @override
  String get extKeptOld =>
      'Zachowano wcześniejsze ustawienia, ale nie wiadomo, dla którego repozytorium. Ta kopia nie może ich odczytać.';

  @override
  String get extKeptUse => 'Użyj ich tutaj';

  @override
  String extKeptUseFrom(String source) {
    return 'Użyj ustawień dla $source';
  }

  @override
  String get extKeptUseOld => 'Użyj wcześniejszych ustawień';

  @override
  String extKeptTitle(String name) {
    return 'Użyć tutaj tych ustawień rozszerzenia $name?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Jeśli ich użyjesz, ta kopia rozszerzenia $name będzie mogła odczytać to, co ustawiono dla repozytorium $source, także hasła, a to, co ustawiono w tej kopii, zostanie usunięte. Zrób to tylko wtedy, gdy ufasz repozytorium $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Nie wiadomo, dla którego repozytorium są te ustawienia. Jeśli ich użyjesz, ta kopia rozszerzenia $name będzie mogła je odczytać, także hasła, a to, co ustawiono w tej kopii, zostanie usunięte. Zrób to tylko wtedy, gdy ufasz repozytorium $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return 'Rozszerzenie $name używa ich teraz';
  }

  @override
  String get titleChannelDetails => 'Szczegóły kanału';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Teraz $quality. Jakość $better jest zbyt wymagająca dla tego urządzenia.';
  }

  @override
  String get titleDownloadByDebrid => 'Pobierze to twoja usługa debrid';

  @override
  String get titleDownloadAllByDebrid =>
      'Te odcinki pobierze twoja usługa debrid';

  @override
  String titleDebridRefused(String service) {
    return 'Usługa $service odrzuca kod';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Wpisz go ponownie: $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Aktualizacje teraz z: $name';
  }

  @override
  String get extAboutProvider => 'O tym dostawcy';

  @override
  String extHubPaused(String system) {
    return 'Wyłączono $system, aktualizacje wstrzymane';
  }

  @override
  String get extNuvioSwitch => 'Scrapery Nuvio';

  @override
  String get extNuvioOn =>
      'Szukają źródeł filmów i seriali obok innych rozszerzeń.';

  @override
  String get extNuvioOff =>
      'Wyłączone: żaden scraper nie szuka źródeł. Nic nie jest usuwane.';

  @override
  String get extLeftForgetOne => 'Usuń ustawienia';

  @override
  String get extLeftForget => 'Usuń ustawienia';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString dostawców pozostawiło ustawienia',
      many: '$countString dostawców pozostawiło ustawienia',
      few: '$countString dostawcy pozostawili ustawienia',
      one: '$countString dostawca pozostawił ustawienia',
    );
    return '$_temp0';
  }

  @override
  String extLeftRow(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'pozostały ustawienia: $countString';
  }

  @override
  String extLeftTitle(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Usunąć ustawienia $countString dostawców?',
      many: 'Usunąć ustawienia $countString dostawców?',
      few: 'Usunąć ustawienia $countString dostawców?',
      one: 'Usunąć ustawienia $countString dostawcy?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody =>
      'Hasła też zostaną usunięte. Tego nie można cofnąć.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Usunięto ustawienia $countString dostawców',
      many: 'Usunięto ustawienia $countString dostawców',
      few: 'Usunięto ustawienia $countString dostawców',
      one: 'Usunięto ustawienia $countString dostawcy',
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
      other: 'Nie udało się usunąć ustawień $countString dostawców',
      many: 'Nie udało się usunąć ustawień $countString dostawców',
      few: 'Nie udało się usunąć ustawień $countString dostawców',
      one: 'Nie udało się usunąć ustawień $countString dostawcy',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Nie ma już ustawień do usunięcia';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aktualizowanie $countString rozszerzeń…',
      many: 'Aktualizowanie $countString rozszerzeń…',
      few: 'Aktualizowanie $countString rozszerzeń…',
      one: 'Aktualizowanie $countString rozszerzenia…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Offline · rozszerzenia działają';

  @override
  String get extHubAutomaticExtensions => 'Automatyczna aktualizacja';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString rozszerzeń',
      many: '$countString rozszerzeń',
      few: '$countString rozszerzenia',
      one: '$countString rozszerzenie',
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
      other: 'Przeszukaj $countString rozszerzeń',
      many: 'Przeszukaj $countString rozszerzeń',
      few: 'Przeszukaj $countString rozszerzenia',
      one: 'Przeszukaj $countString rozszerzenie',
      zero: 'Szukaj rozszerzeń',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Żadne rozszerzenie nie pasuje do „$query”';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Nic jeszcze nie zainstalowano. Otwórz repozytorium poniżej, aby zainstalować rozszerzenia.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Dodaj repozytorium, aby mieć rozszerzenia';

  @override
  String get extFirstRunExtensionsBody =>
      'Repozytoria zawierają listy rozszerzeń, które możesz zainstalować. Wklej adres lub wpisz kod.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'To usunie repozytorium i $countString zainstalowanych z niego rozszerzeń.',
      many:
          'To usunie repozytorium i $countString zainstalowanych z niego rozszerzeń.',
      few:
          'To usunie repozytorium i $countString zainstalowane z niego rozszerzenia.',
      one:
          'To usunie repozytorium i $countString zainstalowane z niego rozszerzenie.',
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
          '$countString rozszerzeń pozostanie, ale nie dostanie już aktualizacji.',
      many:
          '$countString rozszerzeń pozostanie, ale nie dostanie już aktualizacji.',
      few:
          '$countString rozszerzenia pozostaną, ale nie dostaną już aktualizacji.',
      one:
          '$countString rozszerzenie pozostanie, ale nie dostanie już aktualizacji.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'O tym rozszerzeniu';

  @override
  String get extAboutScraper => 'O tym scraperze';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Zakładki z rozszerzenia $name pozostaną.';
  }

  @override
  String get extAddHelpLink =>
      'Wklej adres lub link cloudstreamrepo:// albo wpisz kod.';

  @override
  String get extAddsRepositories => 'Dodaje repozytoria';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names i jeszcze $countString';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'Wersja $version jest gotowa. Zainstaluje się po włączeniu obsługi $system.';
  }

  @override
  String extAddedBy(String name) {
    return 'Dodane przez rozszerzenie $name';
  }

  @override
  String extOpenSite(String host) {
    return 'Otwórz $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Wsparcie ($countString)';
  }

  @override
  String get extWindowOpening => 'Otwieranie ustawień…';

  @override
  String get extWindowOpeningMessages => 'Otwieranie wiadomości…';

  @override
  String get extWindowNone => 'Rozszerzenie nie ma już okna ustawień';

  @override
  String get extWindowNoMessages => 'Nie ma już wiadomości';

  @override
  String get extWindowNotOpened => 'Nie udało się otworzyć okna';

  @override
  String get extWindowApplying => 'Stosowanie ustawień…';

  @override
  String get extWindowApplied => 'Zastosowano ustawienia';

  @override
  String get extWindowNotApplied =>
      'Zapisano, ale rozszerzenie się teraz nie wczytuje';

  @override
  String get extWindowStopped => 'Okno przestało działać';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'To urządzenie ma mało pamięci RAM i obsługuje tylko jedno';

  @override
  String get extFormPassword => 'Hasło jest zapisane';

  @override
  String get extFormPasswordShut =>
      'Hasło jest zapisane, ale nie można go teraz odczytać';

  @override
  String get extFormPasswordLost => 'Zapisanego hasła nie można już odczytać';

  @override
  String get extFormPasswordReplace => 'Zmień';

  @override
  String get extFormPasswordRemove => 'Usuń';

  @override
  String get extFormPasswordGoes => 'Zostanie usunięte po zapisaniu';

  @override
  String get extFormPasswordEmpty =>
      'Zostaw to pole puste, aby zachować zapisane hasło.';

  @override
  String get extFormNoNumber => 'To nie jest liczba';

  @override
  String get extFormNotChosen => 'Nie wybrano';

  @override
  String get extFormDefaults => 'Użyj domyślnych';

  @override
  String get extFormShut =>
      'Nie można teraz odczytać zapisanego hasła, bo chroniona pamięć tego urządzenia nie odpowiada. Dopóki nie będzie to możliwe, ten scraper nie działa.';

  @override
  String get extFormLost =>
      'Części zapisanych ustawień nie można już odczytać na tym urządzeniu. Ten scraper nie zadziała, dopóki nie wpiszesz ich ponownie i nie zapiszesz.';

  @override
  String get extFormKeyShut =>
      'Nie udało się zapisać: chroniona pamięć tego urządzenia nie odpowiada. Twoje zmiany nadal tu są. Spróbuj ponownie lub wybierz „Zapisz mimo to”: wtedy trzeba będzie ponownie wpisać wszystkie inne hasła zapisane dla scraperów.';

  @override
  String get extFormUnread =>
      'Nie można teraz odczytać zapisanych ustawień, ale są zachowane.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. Zapisane ustawienia są zachowane.';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scraperów',
      many: '$countString scraperów',
      few: '$countString scrapery',
      one: '$countString scraper',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'włączone: $countString';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'usunięto: $countString';
  }

  @override
  String get extNotCheckedNow => 'nie sprawdzono';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Przeszukaj $countString scraperów',
      many: 'Przeszukaj $countString scraperów',
      few: 'Przeszukaj $countString scrapery',
      one: 'Przeszukaj $countString scraper',
      zero: 'Szukaj scraperów',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Żaden scraper nie pasuje do „$query”';
  }

  @override
  String get extNothingOn =>
      'Żaden scraper nie jest włączony. Otwórz repozytorium poniżej, aby włączyć scrapery.';

  @override
  String get extFirstRunScrapersTitle =>
      'Dodaj repozytorium, aby mieć scrapery';

  @override
  String get extFirstRunScrapersBody =>
      'Repozytoria zawierają listy scraperów, które możesz włączyć. Wklej adres repozytorium.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aktualizowanie $countString scraperów…',
      many: 'Aktualizowanie $countString scraperów…',
      few: 'Aktualizowanie $countString scraperów…',
      one: 'Aktualizowanie $countString scrapera…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Offline · scrapery bez zmian';

  @override
  String get extHubAutomaticScrapers => 'Automatyczna aktualizacja';

  @override
  String get extTest => 'Testuj';

  @override
  String get extTesting => 'Testowanie…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString źródeł',
      many: '$countString źródeł',
      few: '$countString źródła',
      one: '$countString źródło',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'do ${height}p';
  }

  @override
  String get extTestNone => 'Brak źródeł dla tytułu testowego';

  @override
  String get extTestNoneWhy =>
      'Scraper małej lub regionalnej witryny może po prostu nie mieć tego tytułu';

  @override
  String get extTestFailed => 'Test się nie powiódł';

  @override
  String extTestFailedWhy(String reason) {
    return 'Test się nie powiódł: $reason';
  }

  @override
  String get extPasswordMissing => 'Brakuje hasła';

  @override
  String get extPasswordMissingWhy =>
      'To urządzenie nie może odczytać zapisanego hasła. Wpisz je ponownie w ustawieniach scrapera.';

  @override
  String extLeftOut(String name) {
    return 'Nie może działać obok scrapera $name';
  }

  @override
  String get extLeftOutWhy =>
      'Tylko jeden z tych dwóch może być włączony. Aby użyć tego, drugi musi być wyłączony';

  @override
  String get extBadgeOffByDefault => 'Domyślnie wyłączony';

  @override
  String get extBadgeLimited => 'Ograniczony';

  @override
  String get extBadgeNotHere => 'Nie na to urządzenie';

  @override
  String get extMarkOffByDefault =>
      'Autor pozostawia ten scraper wyłączony, dopóki go nie włączysz';

  @override
  String get extMarkLimited => 'Według autora ten scraper znajduje mało źródeł';

  @override
  String get extMarkNotHere =>
      'Autor przeznaczył ten scraper dla innych urządzeń, więc nie można go tu włączyć';

  @override
  String get extDetailFormats => 'Formaty';

  @override
  String get extTurnAllOn => 'Włącz wszystkie';

  @override
  String get extTurnAllOff => 'Wyłącz wszystkie';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Włączono $countString scraperów',
      many: 'Włączono $countString scraperów',
      few: 'Włączono $countString scrapery',
      one: 'Włączono $countString scraper',
      zero: 'Wszystkie były już włączone',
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
      other: 'Wyłączono $countString scraperów',
      many: 'Wyłączono $countString scraperów',
      few: 'Wyłączono $countString scrapery',
      one: 'Wyłączono $countString scraper',
      zero: 'Wszystkie były już wyłączone',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Scrapery z tego repozytorium zostaną usunięte z tego urządzenia razem z ustawieniami i hasłami. Pozostaną ustawienia, których używa też scraper z innego repozytorium.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scraperów z tego repozytorium jest włączonych.',
      many: '$countString scraperów z tego repozytorium jest włączonych.',
      few: '$countString scrapery z tego repozytorium są włączone.',
      one: '$countString scraper z tego repozytorium jest włączony.',
      zero: 'Żaden scraper z tego repozytorium nie jest włączony.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress => 'Wklej adres manifestu repozytorium Nuvio.';

  @override
  String get extAddFieldAddress => 'Adres repozytorium';

  @override
  String get libraryFolderLost =>
      'Zostanie zapisane w plikach SkyStream. Aplikacja nie może już używać wcześniejszego folderu pobierania.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Nie udało się przenieść ustawień.',
      'secrets': 'Nie udało się przenieść danych logowania.',
      'history': 'Nie udało się przenieść historii oglądania.',
      'library': 'Nie udało się przenieść zakładek.',
      'downloads': 'Nie udało się przenieść pobranych plików.',
      'extensionData':
          'Nie udało się przenieść danych zapisanych przez rozszerzenia.',
      'extensions': 'Nie udało się przenieść rozszerzeń.',
      'other': 'Nie udało się przenieść części biblioteki.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Spróbuj ponownie lub pomiń tę część. Pozostanie ona na tym urządzeniu.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Zatrzymano na ustawieniach.',
      'secrets': 'Zatrzymano na danych logowania.',
      'history': 'Zatrzymano na historii oglądania.',
      'library': 'Zatrzymano na zakładkach.',
      'downloads': 'Zatrzymano na pobranych plikach.',
      'extensionData': 'Zatrzymano na danych zapisanych przez rozszerzenia.',
      'extensions': 'Zatrzymano na rozszerzeniach.',
      'other': 'Zatrzymano na części biblioteki.',
    });
    return '$_temp0 Spróbuj ponownie lub pomiń tę część. Pozostanie ona na tym urządzeniu.';
  }

  @override
  String get migrationStoppedAgain =>
      'Spróbuj ponownie lub pomiń resztę. Pozostanie ona na tym urządzeniu.';

  @override
  String get migrationNoRoom => 'Na tym urządzeniu nie ma już miejsca.';

  @override
  String get migrationNoRoomHint =>
      'Zwolnij trochę miejsca i spróbuj ponownie. Możesz też teraz otworzyć SkyStream: następna próba nastąpi przy kolejnym uruchomieniu.';

  @override
  String get migrationNoRoomOnly =>
      'Zwolnij trochę miejsca i spróbuj ponownie.';

  @override
  String get migrationNotRead =>
      'Nie udało się ukończyć aktualizacji biblioteki.';

  @override
  String get migrationNotReadHint =>
      'Spróbuj ponownie. Możesz też teraz otworzyć SkyStream: następna próba nastąpi przy kolejnym uruchomieniu.';

  @override
  String get migrationTryAgain => 'Ponów';

  @override
  String get migrationContinue => 'Pomiń tę część';

  @override
  String get migrationContinueRest => 'Pomiń resztę';

  @override
  String get migrationNotNow => 'Nie teraz';

  @override
  String get importNewsTitle =>
      'Nie wszystko udało się przenieść ze starej wersji';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Ustawienia',
      'secrets': 'Dane logowania',
      'history': 'Historia oglądania',
      'library': 'Zakładki',
      'downloads': 'Pobrane pliki',
      'extensionData': 'Dane zapisane przez rozszerzenia',
      'extensions': 'Rozszerzenia',
      'other': 'Część biblioteki',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'Dane starej wersji są nadal na tym urządzeniu. Spróbuj ponownie teraz lub później: $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rozszerzeń trzeba zainstalować ponownie',
      many: '$count rozszerzeń trzeba zainstalować ponownie',
      few: '$count rozszerzenia trzeba zainstalować ponownie',
      one: '$count rozszerzenie trzeba zainstalować ponownie',
    );
    return '$_temp0 ($settings).';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Jeśli wcześniej używano usług śledzenia postępów, zaloguj się do nich ponownie: $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Twoje rozszerzenia nie mają treści na stronę główną. Znajdź tytuły w sekcji Eksploruj lub Szukaj.';

  @override
  String get extAddonsTitle => 'Twoje dodatki';

  @override
  String get extAddonsOrder =>
      'Dodatki są przeszukiwane w tej kolejności. Szczegóły tytułu pochodzą z pierwszego, który je ma.';

  @override
  String get extAddonsNone =>
      'Brak dodatków. Dodaj dodatek, podając jego adres, lub wybierz go poniżej.';

  @override
  String get extAddonLink => 'Link do dodatku';

  @override
  String get extAddonHelp =>
      'Wklej adres dodatku lub jego link stremio://. Po skonfigurowaniu dodatku na jego stronie skopiuj link z przycisku Install.';

  @override
  String get extAddonCatalogs => 'Katalogi';

  @override
  String extAddonAnswered(String when) {
    return 'Odpowiedź $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Brak odpowiedzi $when: $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Nie skonfigurowano';

  @override
  String get extAddonOffHelps =>
      'Wyłączony. Nadal udostępnia innym dodatkom szczegóły i wyszukiwanie.';

  @override
  String get extAddonSetUp => 'Skonfiguruj';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Skonfiguruj dodatek $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Skonfiguruj dodatek na telefonie lub komputerze pod adresem $host, a potem dodaj otrzymany link.';
  }

  @override
  String get extAddonConfigure => 'Skonfiguruj w przeglądarce';

  @override
  String get extAddonAgain => 'Dodaj ponownie';

  @override
  String extAddonAgainNamed(String name) {
    return 'Dodaj ponownie: $name';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Priorytet $place z $count';
  }

  @override
  String get extAddonMoveUp => 'Przenieś w górę';

  @override
  String get extAddonMoveDown => 'Przenieś w dół';

  @override
  String get extAddonCheck => 'Sprawdź ten dodatek';

  @override
  String get extAddonHelps => 'Pomagaj innym dodatkom';

  @override
  String get extAddonHelpsLine =>
      'Udostępnia szczegóły i wyszukiwanie, gdy inne dodatki ich nie mają. Bez tego niektóre tytuły się nie otworzą.';

  @override
  String get extAddonRemoveBody =>
      'Katalogi i źródła tego dodatku znikną. Twoje zakładki z niego pozostaną i otworzą się, jeśli te tytuły ma inny dodatek.';

  @override
  String get extAddonRemoveHelps =>
      'Nadal będzie udostępniać innym dodatkom szczegóły i wyszukiwanie.';

  @override
  String extAddonReplaced(String name) {
    return 'Zaktualizowano: $name. Nowa konfiguracja zastąpiła poprzednią.';
  }

  @override
  String get extAddonServer => 'Serwer';

  @override
  String get extAddonGives => 'Co oferuje';

  @override
  String get extAddonAbout => 'O tym dodatku';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Przeszukaj $count dodatków',
      many: 'Przeszukaj $count dodatków',
      few: 'Przeszukaj $count dodatki',
      one: 'Przeszukaj $count dodatek',
      zero: 'Szukaj dodatku',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Żaden dodatek nie pasuje do „$query”';
  }

  @override
  String get extAboutCinemeta =>
      'Własne listy filmów i seriali Stremio, ze szczegółami';

  @override
  String get extAboutOpenSubtitles => 'Napisy w wielu językach';

  @override
  String get extDiscoverTitle => 'Odkrywaj';

  @override
  String extDiscoverFailed(String reason) {
    return 'Nie udało się wczytać sekcji Odkrywaj: $reason';
  }

  @override
  String get extDiscoverEmpty => 'Lista Stremio jest teraz pusta.';

  @override
  String get extDiscoverOffline =>
      'Jesteś offline. Spróbuj ponownie po nawiązaniu połączenia.';

  @override
  String get extDiscoverUnread =>
      'Nie udało się odczytać listy Stremio. Spróbuj ponownie później.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Dodatek $done/$total: sprawdzanie…',
      many: 'Dodatek $done/$total: sprawdzanie…',
      few: 'Dodatek $done/$total: sprawdzanie…',
      one: 'Sprawdzanie $total dodatku…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Offline · wymagane połączenie';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nie udało się sprawdzić $count dodatków',
      many: 'Nie udało się sprawdzić $count dodatków',
      few: 'Nie udało się sprawdzić $count dodatków',
      one: 'Nie udało się sprawdzić $count dodatku',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Automatyczna aktualizacja';

  @override
  String get extUpdateWebView => 'Aktualizuj WebView';

  @override
  String get libraryAllDownloads => 'Wszystkie pobrane';

  @override
  String extHomeShows(String name) {
    return 'Strona główna pokazuje teraz: $name';
  }

  @override
  String get extAddonOnExplore => 'Jego katalogi są w sekcji Eksploruj';

  @override
  String get extensionPageAsks => 'Strona internetowa';

  @override
  String get extListInstalled => 'Wszystko, co zainstalowano';

  @override
  String get extReposInUse => 'W użyciu';

  @override
  String get extReposMore => 'Inne repozytoria';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Przeszukaj $countString repozytoriów',
      many: 'Przeszukaj $countString repozytoriów',
      few: 'Przeszukaj $countString repozytoria',
      one: 'Przeszukaj $countString repozytorium',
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

    return 'Zainstalowano: $countString z $totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Włączone: $countString z $totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return 'Usługa $service nie przyjmuje Twojego klucza. Wpisz go ponownie: $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return 'Usługa $service nie przyjmuje Twojej nazwy lub hasła. Wpisz je ponownie: $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Obserwowane listy';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Teraz $quality. Połączenie jest zbyt wolne dla jakości $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Teraz źródło $source. Źródło $before ładowało się zbyt wolno.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'To źródło ładuje się zbyt wolno. Inne: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Odtwórz na urządzeniu $name';
  }

  @override
  String playOnSent(String name) {
    return 'Wysłano na urządzenie $name';
  }

  @override
  String playOnNotReached(String name) {
    return 'Urządzenie $name nie odpowiada. Otwórz na nim SkyStream; oba urządzenia muszą być w tej samej sieci Wi-Fi.';
  }

  @override
  String playOnRefused(String name) {
    return 'Na urządzeniu $name nie udało się otworzyć tego tytułu.';
  }

  @override
  String get phoneRemote => 'Telefon jako pilot';

  @override
  String get phoneRemoteLineHere =>
      'Steruj SkyStream na tym urządzeniu za pomocą telefonu';

  @override
  String get phoneRemoteLinePhone =>
      'Steruj SkyStream na telewizorze lub komputerze';

  @override
  String get remoteAllow => 'Zezwalaj telefonom na sterowanie SkyStream';

  @override
  String get remoteAllowLine => 'Przez sieć domową, bez internetu';

  @override
  String get remoteStepNetwork => 'Połącz telefon z tą samą siecią domową.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'Na telefonie otwórz SkyStream, a potem $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Wybierz tam urządzenie $name i wpisz ten kod:';
  }

  @override
  String get remoteScan => 'Możesz też zeskanować ten kod aparatem telefonu.';

  @override
  String get remoteQrCode => 'Kod QR do połączenia telefonu';

  @override
  String remoteAddressHere(String address) {
    return 'Telefon nie znajduje tego urządzenia? Wpisz w telefonie ten adres: $address';
  }

  @override
  String get remoteCodeSpent => 'Wpisano zbyt wiele błędnych kodów.';

  @override
  String get remotePhones => 'Telefony';

  @override
  String get remotePhoneUnnamed => 'Telefon';

  @override
  String get remoteForgetPhone =>
      'Ten telefon nie będzie mógł sterować SkyStream na tym urządzeniu, dopóki nie połączysz go ponownie.';

  @override
  String get remoteForgetDevice =>
      'Ten telefon nie będzie mógł sterować tamtym urządzeniem, dopóki nie połączysz ich ponownie.';

  @override
  String get remoteNotSeen =>
      'Telefony nie mogą same znaleźć tego urządzenia. Wpisz jego adres w telefonie.';

  @override
  String get remoteNotAllowed =>
      'SkyStream nie ma zgody na wyszukiwanie urządzeń w twojej sieci. Zezwól na to w ustawieniach tego urządzenia, w sekcji „Sieć lokalna”.';

  @override
  String get remoteNotOpened => 'Nie udało się włączyć sterowania z telefonu.';

  @override
  String get remoteNoNetwork => 'To urządzenie nie jest w sieci domowej.';

  @override
  String get remoteWindows =>
      'Żaden telefon nie może się połączyć? Ustaw tę sieć w systemie Windows jako prywatną. Jeśli to nie wystarczy, administrator musi zezwolić na SkyStream w zaporze.';

  @override
  String get remoteYourDevices => 'Twoje urządzenia';

  @override
  String get remoteNearby => 'W tej sieci';

  @override
  String get remoteLooking => 'Szukanie telewizorów i komputerów…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'Na telewizorze lub komputerze otwórz SkyStream, a potem $settings › $page, i włącz tę funkcję. Oba urządzenia muszą być w tej samej sieci Wi-Fi. W sieciach, które oddzielają urządzenia od siebie, na przykład w hotelach, to nie działa.';
  }

  @override
  String get remoteTypeAddress => 'Wpisz adres';

  @override
  String get remoteTypeAddressLine =>
      'Znajdziesz go na telewizorze lub komputerze, pod kodem';

  @override
  String get remoteAddress => 'Adres';

  @override
  String get remoteAddressWrong => 'To nie jest adres w sieci domowej';

  @override
  String get remoteNobodyThere => 'SkyStream nie odpowiada pod tym adresem';

  @override
  String remoteCodeHelp(String name) {
    return 'Wpisz sześć cyfr, które pokazuje urządzenie $name.';
  }

  @override
  String get remoteConnect => 'Połącz';

  @override
  String remoteInvite(String name) {
    return 'Połączyć ten telefon z urządzeniem $name?';
  }

  @override
  String get remoteInviteBody =>
      'Telefon będzie mógł wtedy sterować na nim SkyStream.';

  @override
  String remoteInviteKnown(String name) {
    return 'Urządzenie $name jest już połączone. Połącz je ponownie tylko wtedy, gdy kod z jego ekranu zeskanowano przed chwilą.';
  }

  @override
  String get remoteWrongCode =>
      'Ten kod jest błędny. Spójrz na ekran i wpisz go ponownie.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return 'Urządzenie $name nie pokazuje teraz kodu. Otwórz na nim $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return 'Urządzenie $name łączy się teraz z innym telefonem. Spróbuj ponownie za chwilę.';
  }

  @override
  String remoteForgotten(String name) {
    return 'Urządzenie $name nie zna już tego telefonu. Połącz je ponownie.';
  }

  @override
  String remoteVersions(String name) {
    return 'Zaktualizuj SkyStream na tym telefonie i na urządzeniu $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Łączenie z urządzeniem $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Odtwarzanie na urządzeniu $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Szukanie tytułu „$title”…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'Żadne z twoich rozszerzeń nie ma tytułu „$title”.';
  }

  @override
  String get remoteButtons => 'Przyciski';

  @override
  String get remoteKeyboard => 'Klawiatura';

  @override
  String remoteTypeOn(String name) {
    return 'Pisz na urządzeniu $name';
  }

  @override
  String get remoteTypeHidden =>
      'Tekst, który już tam jest, nie jest tu pokazywany.';

  @override
  String get remoteUp => 'W górę';

  @override
  String get remoteDown => 'W dół';

  @override
  String get profiles => 'Profile';

  @override
  String get profilesLine => 'Każdy z własną historią i zakładkami';

  @override
  String get profilesNote =>
      'Każdy profil ma własną historię, zakładki i konta śledzenia postępów.';

  @override
  String get profilesSwitch =>
      'Aby przełączyć profil, naciśnij obrazek u góry strony „Główna”.';

  @override
  String get profileSwitch => 'Przełącz profil';

  @override
  String get profileWho => 'Kto ogląda?';

  @override
  String get profileAdd => 'Dodaj profil';

  @override
  String get profilesEdit => 'Edytuj profile';

  @override
  String get profileEdit => 'Edytuj profil';

  @override
  String get profileFirst => 'Profil 1';

  @override
  String profileLocked(String name) {
    return '$name, wymaga kodu PIN';
  }

  @override
  String get profileName => 'Nazwa';

  @override
  String get profileNameNeeded => 'Wpisz nazwę';

  @override
  String profileNameLong(int count) {
    return 'Najwyżej $count znaków';
  }

  @override
  String profilesFull(int count) {
    return 'Na tym urządzeniu może być najwyżej $count profili';
  }

  @override
  String get profilePin => 'PIN';

  @override
  String get profilePinAsked => 'Wymagany przy otwieraniu tego profilu';

  @override
  String get profilePinChange => 'Zmień PIN';

  @override
  String profilePinOf(String name) {
    return 'PIN do profilu $name';
  }

  @override
  String get profilePinChoose => 'Ustaw PIN';

  @override
  String get profilePinAgain => 'Wpisz go jeszcze raz';

  @override
  String get profilePinDiffers =>
      'Wpisane kody PIN się różnią. Ustaw PIN jeszcze raz.';

  @override
  String get profilePinNote => 'Cztery cyfry';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Błędny PIN. Pozostało $count prób',
      many: 'Błędny PIN. Pozostało $count prób',
      few: 'Błędny PIN. Pozostały $count próby',
      one: 'Błędny PIN. Pozostała $count próba',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Zbyt wiele błędnych kodów PIN. Spróbuj ponownie za $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$count z $all cyfr';
  }

  @override
  String get profilePinDelete => 'Usuń ostatnią cyfrę';

  @override
  String get profilePinForgot => 'Nie pamiętasz PIN-u?';

  @override
  String profileForgetTitle(String name) {
    return 'Usunąć profil $name z tego urządzenia?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Wyczyścić profil $name na tym urządzeniu?';
  }

  @override
  String get profileForgetBody =>
      'Zapomnianego kodu PIN nie można wyświetlić ani pominąć. Ta czynność usunie z tego urządzenia historię tego profilu, jego zakładki, oznaczenia „Obejrzano” i dane logowania do usług śledzenia postępów.';

  @override
  String get profileForget => 'Usuń';

  @override
  String get profileEmpty => 'Wyczyść';

  @override
  String get profileDelete => 'Usuń profil';

  @override
  String profileDeleteTitle(String name) {
    return 'Usunąć profil $name?';
  }

  @override
  String get profilesResetOthers =>
      'Pozostałe profile na tym urządzeniu zostaną usunięte wraz z całą zawartością.';

  @override
  String get profileDeleteBody =>
      'Ta czynność usunie historię tego profilu, jego zakładki, oznaczenia „Obejrzano” i dane logowania do usług śledzenia postępów, także na twoich innych urządzeniach, jeśli są synchronizowane.';

  @override
  String get profileKeptApart => 'Przechowywane osobno';

  @override
  String get profileOwnHistory => 'Historia, zakładki, oznaczenia „Obejrzano”';

  @override
  String get profileOwnHistoryNote => 'Każdy profil ma własne';

  @override
  String get profileOwnTrackers => 'Konta śledzenia postępów';

  @override
  String get profileShared =>
      'Rozszerzenia, pobrane pliki i ustawienia aplikacji są wspólne dla wszystkich na tym urządzeniu.';

  @override
  String get profilePinIsALock =>
      'PIN nie pozwala innym otworzyć profilu. Niczego nie szyfruje.';

  @override
  String get profileFaceSmile => 'Uśmiech';

  @override
  String get profileFaceLaugh => 'Śmiech';

  @override
  String get profileFaceShades => 'Okulary przeciwsłoneczne';

  @override
  String get profileFaceSurprise => 'Zaskoczenie';

  @override
  String get profileFaceSquint => 'Zaciśnięte oczy';

  @override
  String get profileFaceWink => 'Mrugnięcie';

  @override
  String get profileFaceSleep => 'Sen';

  @override
  String get profileFaceTongue => 'Wystawiony język';

  @override
  String get backupAndSync => 'Kopia zapasowa i synchronizacja';

  @override
  String get backupAndSyncLine => 'Zapisz swoje dane w pliku lub je przywróć';

  @override
  String get backupAndSyncLineBoth =>
      'Twoje dane na twoich urządzeniach lub w pliku';

  @override
  String get backup => 'Kopia zapasowa';

  @override
  String get backupSave => 'Zapisz kopię zapasową';

  @override
  String get backupSaveLine =>
      'Historia, zakładki, rozszerzenia i ustawienia w jednym pliku';

  @override
  String get backupRestoreFrom => 'Przywróć z pliku';

  @override
  String get backupRestoreFromLine => 'Najpierw zobaczysz, co w nim jest';

  @override
  String get backupUndo => 'Cofnij ostatnie przywracanie';

  @override
  String get backupUndoLine => 'Możliwe do czasu zamknięcia SkyStream';

  @override
  String get backupProtect => 'Zabezpiecz hasłem';

  @override
  String get backupOpenNote =>
      'Każdy, kto ma ten plik, może go odczytać. Dlatego nie trafią do niego twoje dane logowania, klucze API, adresy dodatków ani dane zapisane przez rozszerzenia.';

  @override
  String get backupSealedNote =>
      'Do pliku trafi wszystko, także twoje dane logowania. Bez hasła nikt go nie otworzy. Hasła nie da się zresetować.';

  @override
  String get backupPasswordAgain => 'Powtórz hasło';

  @override
  String backupPasswordShort(int count) {
    return 'Co najmniej $count znaków';
  }

  @override
  String get backupPasswordDiffers => 'Hasła się różnią';

  @override
  String get backupNobody => 'Zaznacz profil';

  @override
  String get backupSaveShort =>
      'Niektórych danych logowania lub kluczy nie udało się odczytać i brakuje ich w pliku.';

  @override
  String get backupSaved => 'Zapisano kopię zapasową';

  @override
  String get backupSaveFailed => 'Nie udało się zapisać kopii zapasowej';

  @override
  String backupNoneFound(String folder) {
    return 'SkyStream nie widzi żadnej kopii zapasowej w folderze $folder';
  }

  @override
  String get backupOtherFile => 'Wybierz inny plik';

  @override
  String get backupNoWindow => 'To urządzenie nie ma okna do wyboru pliku.';

  @override
  String get backupNotOne => 'Ten plik nie jest kopią zapasową SkyStream.';

  @override
  String get backupNewer =>
      'Ta kopia zapasowa pochodzi z nowszej wersji SkyStream. Najpierw zaktualizuj aplikację.';

  @override
  String get backupDamaged =>
      'Ta kopia zapasowa jest uszkodzona lub niekompletna.';

  @override
  String get backupTooLarge => 'To za duży rozmiar jak na kopię zapasową.';

  @override
  String get backupOpenHelp =>
      'Ta kopia zapasowa jest chroniona. Wpisz hasło, z którym ją zapisano.';

  @override
  String get backupOpen => 'Otwórz kopię zapasową';

  @override
  String get backupWrongPassword => 'To nie jest hasło tej kopii zapasowej';

  @override
  String get backupRestore => 'Przywróć';

  @override
  String backupFrom(String system, String date) {
    return 'Kopia zapasowa SkyStream z systemu $system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'Kopia zapasowa SkyStream, $date';
  }

  @override
  String get backupTrust =>
      'Przywracaj tylko własną kopię zapasową lub taką, której ufasz.';

  @override
  String get backupHistory => 'Historia i oznaczenia „Obejrzano”';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tytułów',
      many: '$count tytułów',
      few: '$count tytuły',
      one: '$count tytuł',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count odcinków',
      many: '$count odcinków',
      few: '$count odcinki',
      one: '$count odcinek',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repozytoriów',
      many: '$count repozytoriów',
      few: '$count repozytoria',
      one: '$count repozytorium',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Odtwarzacz, napisy, sieć i inne';

  @override
  String get backupAccountsHold => 'Dane logowania, hasła i klucze API';

  @override
  String get backupAccountsNone => 'Tylko w kopii zapasowej z hasłem';

  @override
  String get backupNone => 'Brak w tej kopii zapasowej';

  @override
  String get backupHere => 'Obecne dane na tym urządzeniu';

  @override
  String get backupKeep => 'Zachowaj i dodaj';

  @override
  String get backupKeepNote =>
      'Wszystko, co tu jest, pozostanie. Jeśli coś jest w obu miejscach, liczy się nowsza wersja.';

  @override
  String get backupReplace => 'Zastąp';

  @override
  String get backupNotWhole =>
      'Części tego pliku brakuje lub nie można jej odczytać. Dlatego można go tylko dodać do tego, co tu jest, i nic nie zostanie zastąpione.';

  @override
  String get backupReplaceNote =>
      'To, co zaznaczysz, będzie takie jak w kopii zapasowej. To, czego w niej nie ma, zostanie usunięte z tego urządzenia.';

  @override
  String get backupReplaceTitle => 'Zastąpić to, co tu jest?';

  @override
  String get backupCanUndo => 'Możesz to cofnąć do czasu zamknięcia SkyStream.';

  @override
  String get backupRestored => 'Przywrócono kopię zapasową';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Dodano $count wpisów',
      many: 'Dodano $count wpisów',
      few: 'Dodano $count wpisy',
      one: 'Dodano $count wpis',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zmieniono $count wpisów',
      many: 'Zmieniono $count wpisów',
      few: 'Zmieniono $count wpisy',
      one: 'Zmieniono $count wpis',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Usunięto $count wpisów',
      many: 'Usunięto $count wpisów',
      few: 'Usunięto $count wpisy',
      one: 'Usunięto $count wpis',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Wszystko już tu było.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nie udało się odczytać $count wpisów.',
      many: 'Nie udało się odczytać $count wpisów.',
      few: 'Nie udało się odczytać $count wpisów.',
      one: 'Nie udało się odczytać $count wpisu.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Dodaj te repozytoria i dodatki ponownie samodzielnie, bo w pliku nie ma ich adresów: $names';
  }

  @override
  String get backupStartsAnew =>
      'SkyStream uruchomi się teraz ponownie, aby dane logowania zaczęły działać.';

  @override
  String get backupRestoreFailed =>
      'Nie wszystko udało się przywrócić. Spróbuj ponownie lub cofnij to w sekcji „Kopia zapasowa i synchronizacja”.';

  @override
  String get backupUndoTitle => 'Cofnąć ostatnie przywracanie?';

  @override
  String get backupUndoBody =>
      'To, co kopia zapasowa dodała lub zmieniła, wróci do poprzedniego stanu. Twoje późniejsze zmiany pozostaną. Zainstalowane rozszerzenia też pozostaną.';

  @override
  String get backupUndoKeepsAccounts =>
      'Dane logowania pozostaną takie, jakie są teraz, bo przed przywracaniem nie udało się odczytać ich wszystkich.';

  @override
  String get backupUndone => 'Cofnięto przywracanie';

  @override
  String get collections => 'Kolekcje';

  @override
  String get collectionsAllBookmarks => 'Wszystkie zakładki';

  @override
  String get collectionNew => 'Nowa kolekcja';

  @override
  String get collectionAdd => 'Dodaj do kolekcji';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tytułów',
      many: '$count tytułów',
      few: '$count tytuły',
      one: '$count tytuł',
      zero: 'Nie ma jeszcze tytułów',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Nazwa';

  @override
  String collectionNameFault(int count) {
    return 'Podaj nazwę, najwyżej $count znaków.';
  }

  @override
  String get collectionRename => 'Zmień nazwę';

  @override
  String get collectionChangeOrder => 'Zmień kolejność';

  @override
  String get collectionOrderByRemote =>
      'Naciśnij OK, aby chwycić tytuł, przesuń go strzałkami i ponownie naciśnij OK.';

  @override
  String get fieldPressOk => 'Naciśnij OK, aby pisać';

  @override
  String get collectionOrderByHand =>
      'Przeciągnij tytuły, aby ułożyć je w dowolnej kolejności.';

  @override
  String collectionPlace(int number, int count) {
    return '$number z $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Usunąć kolekcję „$name”?';
  }

  @override
  String get collectionDeleteKeeps => 'Jej tytuły pozostaną w zakładkach.';

  @override
  String get collectionTakeOut => 'Usuń z tej kolekcji';

  @override
  String collectionAdded(String name) {
    return 'Dodano do kolekcji „$name”';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Usunięto z kolekcji „$name”';
  }

  @override
  String get collectionEmpty =>
      'Aby dodać tytuł, wybierz „Dodaj do kolekcji” w jego menu.';

  @override
  String get sync => 'Synchronizacja';

  @override
  String get syncLine =>
      'Historia, zakładki, oznaczenia „Obejrzano”, rozszerzenia i ustawienia. Wszystko jest szyfrowane, zanim opuści to urządzenie.';

  @override
  String get syncLater =>
      'Serwer jest teraz niedostępny. Aplikacja sama spróbuje ponownie.';

  @override
  String get syncWaiting =>
      'Połączono. Otwórz SkyStream także na swoim drugim urządzeniu, aby jego dane mogły tu trafić.';

  @override
  String get syncGone =>
      'Synchronizacja została zakończona: na innym urządzeniu albo dlatego, że to urządzenie było długo nieużywane. To, co jest tutaj, pozostanie. Aby kontynuować, włącz synchronizację ponownie lub wpisz kod.';

  @override
  String get syncTooOld =>
      'Inne urządzenie ma nowszą wersję SkyStream. Zaktualizuj aplikację na tym urządzeniu, aby dalej synchronizować.';

  @override
  String get syncStuck =>
      'Synchronizacja nie może działać dalej: magazyn haseł tego urządzenia jest zablokowany lub brakuje miejsca. Aplikacja sama spróbuje ponownie.';

  @override
  String get syncHeld =>
      'Synchronizacja jest wstrzymana, bo SkyStream ostatnio nie uruchomił się prawidłowo. Zamknij aplikację, otwórz ją ponownie i spróbuj jeszcze raz.';

  @override
  String get syncNotKept =>
      'To urządzenie nie mogło zapisać klucza synchronizacji. Jego magazyn haseł może być zablokowany: odblokuj go lub uruchom urządzenie ponownie, a potem spróbuj jeszcze raz.';

  @override
  String get syncKeyUnprotected =>
      'Chroniona pamięć tego urządzenia nie przyjmuje klucza synchronizacji SkyStream, dlatego jest on przechowywany w pliku ustawień aplikacji. Kto odczyta ten plik, a na Macu mogą to zrobić inne programy, może zobaczyć i zmienić to, co jest wspólne dla twoich urządzeń.';

  @override
  String get syncYourDevices => 'Twoje urządzenia';

  @override
  String syncSynced(String when) {
    return 'Zsynchronizowano $when';
  }

  @override
  String get syncThisDevice => 'To urządzenie';

  @override
  String get syncPhone => 'Telefon';

  @override
  String get syncTablet => 'Tablet';

  @override
  String get syncTv => 'Telewizor';

  @override
  String get syncComputer => 'Komputer';

  @override
  String get syncAdd => 'Dodaj urządzenie';

  @override
  String get syncAddLine => 'Pokazuje kod do zeskanowania lub wpisania';

  @override
  String get syncPicture => 'Kod QR, a obok ten sam kod do wpisania';

  @override
  String get syncScan => 'Zeskanuj ten kod QR drugim urządzeniem';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Możesz też otworzyć tam $settings › $page › $enter i wpisać ten kod:';
  }

  @override
  String get syncOnce => 'Działa jeden raz, przez najbliższe 10 minut';

  @override
  String get syncRanOut => 'Ten kod wygasł.';

  @override
  String syncCame(String name) {
    return 'Połączono urządzenie $name';
  }

  @override
  String get syncEnter => 'Wpisz kod';

  @override
  String get syncEnterLine => 'Z urządzenia, które ma twoje dane';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'Na urządzeniu, które ma twoje dane, otwórz $settings › $page › $add. Tutaj wpisz kod, który się tam pojawi.';
  }

  @override
  String get syncConnecting => 'Łączenie… Może to potrwać kilka sekund.';

  @override
  String get syncCodeShort => 'Kod ma 12 znaków: litery i cyfry';

  @override
  String get syncCodeWrong =>
      'Ten kod nie działa albo już stracił ważność. Każdy kod działa jeden raz, przez 10 minut: wyświetl nowy na drugim urządzeniu.';

  @override
  String get syncTooMany =>
      'Zbyt wiele prób z twojej sieci. Odczekaj godzinę i spróbuj ponownie.';

  @override
  String get syncTooManyToday =>
      'Zbyt wiele prób z twojej sieci jak na dzisiaj. Spróbuj ponownie jutro.';

  @override
  String get syncFull =>
      'Na serwerze nie ma teraz miejsca na nowe urządzenia. Spróbuj ponownie innego dnia.';

  @override
  String get syncUnreachable =>
      'Nie można połączyć się z serwerem. Sprawdź połączenie lub spróbuj ponownie później. Nic nie zostało zmienione.';

  @override
  String get syncAskTitle =>
      'Udostępnić dane urządzeniom powiązanym z tym kodem?';

  @override
  String get syncAskShared =>
      'Od teraz to urządzenie i urządzenia powiązane z kodem będą miały wspólną historię, zakładki, oznaczenia „Obejrzano”, profile, rozszerzenia i ustawienia.';

  @override
  String get syncAskHistories =>
      'Historia z tego urządzenia i historia z pozostałych zostaną połączone i nie da się ich już rozdzielić.';

  @override
  String syncAskProfile(String name) {
    return 'Profil $name i pierwszy profil na pozostałych urządzeniach staną się jednym profilem. Ich historie zostaną połączone i nie da się ich już rozdzielić.';
  }

  @override
  String get syncAskStays =>
      'Dane logowania, klucze, hasła i pobrane pliki pozostają na tym urządzeniu.';

  @override
  String get syncAskOwn =>
      'Kontynuuj tylko wtedy, gdy ten kod widać na twoim własnym urządzeniu, które masz przed sobą. Jeśli ktoś ci go przysłał, ta osoba widziałaby, co oglądasz, i mogłaby to zmieniać, a jej rozszerzenia trafiłyby na to urządzenie.';

  @override
  String get syncConnect => 'Połącz';

  @override
  String get syncJoined =>
      'Połączono. Dane z twoich innych urządzeń pobierają się w tle.';

  @override
  String get syncAlready => 'To urządzenie już się synchronizuje z innymi';

  @override
  String syncAlreadyLine(String sync) {
    return 'Aby połączyć je z innymi urządzeniami, najpierw wyłącz tutaj opcję „$sync”.';
  }

  @override
  String get syncOffTitle => 'Wyłączyć synchronizację?';

  @override
  String get syncOffLine =>
      'To, co jest na tym urządzeniu, pozostanie tutaj, a inne urządzenia będą dalej synchronizowane bez niego. Możesz też zakończyć synchronizację na wszystkich urządzeniach: wtedy zostanie usunięte to, co przechowuje serwer.';

  @override
  String get syncOffHere => 'Tylko tutaj';

  @override
  String get syncOffAll => 'Wszystkie urządzenia';

  @override
  String get syncAddons => 'Do ręcznego dodania';

  @override
  String syncAddonsBody(String page, String names) {
    return 'Ich adresy mogą zawierać osobisty klucz, dlatego nie są synchronizowane. Dodaj je w sekcji $page: $names';
  }

  @override
  String get backupOthersToo =>
      'Zmienią się też twoje inne urządzenia synchronizowane z tym urządzeniem.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Aby przenieść dane na inne urządzenie, łatwiej użyć opcji „$sync”: plik nie jest wtedy potrzebny.';
  }

  @override
  String get settingsResetEndsSync =>
      'Synchronizacja zakończy się na tym urządzeniu. Twoje inne urządzenia zachowają to, co mają.';

  @override
  String get backupUndoConfirm => 'Cofnij przywracanie';

  @override
  String get discordStatus => 'Status Discord';

  @override
  String get discordStatusLine =>
      'Pokazuje znajomym na Discordzie, co oglądasz';

  @override
  String get forYou => 'Dla ciebie';

  @override
  String get forYouLine =>
      'Sekcja na stronie głównej, dobrana na podstawie oglądanych tytułów i zakładek';

  @override
  String get notInterested => 'Nie interesuje mnie';

  @override
  String accountPageHelpOpen(String service) {
    return 'Otwórz stronę usługi $service i zezwól tam na dostęp SkyStream.';
  }

  @override
  String get accountPageHelpTv =>
      'Zeskanuj kod QR telefonem lub otwórz ten adres na dowolnym urządzeniu. Potem zezwól tam na dostęp SkyStream.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Przeglądarka się nie otworzyła. Otwórz adres $address na dowolnym urządzeniu.';
  }

  @override
  String get accountTmdbKeeps =>
      'Twoja lista do obejrzenia i twoje oceny pozostaną w TMDB.';

  @override
  String get tmdbWatchlist => 'Lista do obejrzenia TMDB';

  @override
  String get tmdbWatchlistAdd => 'Dodaj do listy do obejrzenia TMDB';

  @override
  String get tmdbWatchlistRemove => 'Usuń z listy do obejrzenia TMDB';

  @override
  String get tmdbWatchlistEmpty =>
      'Aby dodać tytuł, wybierz „Dodaj do listy do obejrzenia TMDB” w jego menu.';

  @override
  String get tmdbRate => 'Oceń w TMDB';

  @override
  String get tmdbRatingRemove => 'Usuń ocenę';

  @override
  String get tmdbRatingRemoved => 'Ocena usunięta';

  @override
  String tmdbStars(int count) {
    return '$count z 10 gwiazdek';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Teraz jest już wszystko';

  @override
  String get importNewsNotThisTime => 'Tym razem też się nie udało';

  @override
  String get importNewsStartsAnew =>
      'SkyStream uruchomi się teraz ponownie, aby pokazać przeniesione dane.';

  @override
  String get titleOfflineSaved => 'Offline · widoczne pobrane';

  @override
  String get server => 'Serwer';

  @override
  String get serverLineOurs =>
      'Synchronizacja i wspólne seanse działają przez serwer SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'Synchronizacja i wspólne seanse działają przez $server';
  }

  @override
  String get serverLineNone =>
      'Do synchronizacji i wspólnych seansów: własny serwer';

  @override
  String get serverHelp =>
      'SkyStream szyfruje wszystkie dane, zanim opuszczą to urządzenie. Jeśli nie chcesz używać serwera SkyStream, możesz za darmo uruchomić w sieci własny.';

  @override
  String get serverGuide => 'Jak go uruchomić';

  @override
  String get serverUse => 'Użyj tego serwera';

  @override
  String get serverUseOurs => 'Użyj serwera SkyStream';

  @override
  String get serverWantsHttps =>
      'Poza siecią domową adres musi zaczynać się od https://.';

  @override
  String get serverNotReached =>
      'Serwer nie odpowiada. Sprawdź adres i połączenie.';

  @override
  String get serverOther =>
      'Pod tym adresem coś jest, ale nie jest to serwer dla SkyStream.';

  @override
  String get serverUnready =>
      'Ten serwer nie jest w pełni skonfigurowany albo jest zbyt stary. Uruchom ponownie jego instalację na komputerze.';

  @override
  String get serverMoveTitle =>
      'Opuścić obecną synchronizację tego urządzenia?';

  @override
  String get serverMoveBody =>
      'To urządzenie rozpocznie nową synchronizację przez inny serwer. To, co jest na tym urządzeniu, pozostanie. Twoje inne urządzenia będą dalej synchronizowane bez niego. Potem dodaj je do nowej synchronizacji.';

  @override
  String syncAskServer(String server) {
    return 'Synchronizacja pozostałych urządzeń działa przez serwer $server, a nie przez serwer SkyStream. To urządzenie też będzie wtedy używać tego serwera, również do wspólnych seansów.';
  }

  @override
  String get syncAskServerOurs =>
      'Synchronizacja pozostałych urządzeń działa przez serwer SkyStream. To urządzenie znów będzie go wtedy używać, również do wspólnych seansów.';

  @override
  String syncOtherServer(String server) {
    return 'Jeśli twoje drugie urządzenie używa innego serwera, najpierw wybierz tutaj ten sam w opcji „$server”.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Jeśli wpisujesz kod, najpierw podaj tam ten serwer w opcji „$row”: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Połączyć z serwerem $server?';
  }

  @override
  String get partyAskBody =>
      'Ten wspólny seans nie jest na serwerze SkyStream, tylko na serwerze, który ktoś prowadzi samodzielnie. Osoba, która go prowadzi, widzi twój adres internetowy i to, kiedy uczestniczysz, ale nie widzi tytułów, imion ani wiadomości. Kontynuuj tylko wtedy, gdy wiesz, od kogo jest zaproszenie.';

  @override
  String partyOn(String server) {
    return 'Ten wspólny seans jest na serwerze $server.';
  }

  @override
  String get partyInviteLine =>
      'Wyślij innym zaproszenie albo pozwól im zeskanować obraz. Sam kod nie wystarczy.';

  @override
  String get partyInviteCopy => 'Kopiuj zaproszenie';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Obejrzyj ze mną „$title” w SkyStream. Otwórz ten link albo otwórz Ustawienia w SkyStream, wybierz „Dołącz za pomocą kodu” i wklej go tam: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Jeśli seans jest na osobnym serwerze, wklej tutaj całe zaproszenie.';

  @override
  String get partyTryOurs => 'Szukaj na serwerze SkyStream';

  @override
  String get titleDownloadOnMobileData =>
      'Korzystasz z mobilnej transmisji danych.';
}
