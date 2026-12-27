// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Hungarian (`hu`).
class AppLocalizationsHu extends AppLocalizations {
  AppLocalizationsHu([String locale = 'hu']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Magyar';

  @override
  String get home => 'Kezdőlap';

  @override
  String get search => 'Keresés';

  @override
  String get explore => 'Felfedezés';

  @override
  String get exploreAnime => 'Anime felfedezése';

  @override
  String get library => 'Könyvtár';

  @override
  String get settings => 'Beállítások';

  @override
  String get extensions => 'Bővítmények';

  @override
  String get retry => 'Újra';

  @override
  String get factoryReset => 'Teljes alaphelyzetbe állítás';

  @override
  String get startupError => 'Indítási hiba';

  @override
  String get general => 'Általános';

  @override
  String get recordWatchHistory => 'Megtekintési előzmények rögzítése';

  @override
  String get fullScreenMode => 'Teljes képernyő';

  @override
  String get defaultHomeScreen => 'Alapértelmezett kezdőképernyő';

  @override
  String get player => 'Lejátszó';

  @override
  String get defaultPlayer => 'Alapértelmezett lejátszó';

  @override
  String get leftGesture => 'Bal oldali gesztus';

  @override
  String get rightGesture => 'Jobb oldali gesztus';

  @override
  String get doubleTapToSeek => 'Dupla koppintás a tekeréshez';

  @override
  String get swipeToSeek => 'Csúsztatás a tekeréshez';

  @override
  String get seekDuration => 'Tekerés hossza';

  @override
  String get defaultResizeMode => 'Alapértelmezett méretezési mód';

  @override
  String get hardwareDecoding => 'Hardveres dekódolás';

  @override
  String get network => 'Hálózat';

  @override
  String get dnsOverHttps => 'DNS HTTPS felett';

  @override
  String get dohProvider => 'DoH szolgáltató';

  @override
  String get githubProxy => 'GitHub proxy';

  @override
  String get githubProxySubtitle =>
      'A bővítmények letöltése a jsDelivren keresztül, a szolgáltatói tiltások megkerüléséhez.';

  @override
  String get manageExtensions => 'Bővítmények kezelése';

  @override
  String get resetDataKeepExtensions =>
      'Adatok törlése (bővítmények megtartása)';

  @override
  String get developer => 'Fejlesztő';

  @override
  String get developerOptions => 'Fejlesztői beállítások';

  @override
  String get about => 'Névjegy';

  @override
  String get version => 'Verzió';

  @override
  String get openSourceLicences => 'Nyílt forráskódú licencek';

  @override
  String get openSourceLicencesSubtitle =>
      'A SkyStream GNU GPL v3 licencű szabad szoftver';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 SkyStream-közreműködők.\nA SkyStream szabad szoftver: továbbadhatja és módosíthatja a GNU General Public License 3. verziójának feltételei szerint. SEMMILYEN GARANCIA NEM JÁR HOZZÁ. Forráskódja itt érhető el: github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Engedélyezve';

  @override
  String get disabled => 'Letiltva';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Csatlakozz a szerverünkhöz';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Csatlakozz a csatornánkhoz';

  @override
  String developedBy(String name) {
    return 'Fejlesztő: $name';
  }

  @override
  String get system => 'Rendszer';

  @override
  String get dark => 'Sötét';

  @override
  String get light => 'Világos';

  @override
  String get later => 'Később';

  @override
  String get updateNow => 'Frissítés most';

  @override
  String get save => 'Mentés';

  @override
  String get cancel => 'Mégse';

  @override
  String get close => 'Bezárás';

  @override
  String get delete => 'Törlés';

  @override
  String get viewDetails => 'Részletek megtekintése';

  @override
  String get clearAll => 'Összes törlése';

  @override
  String get all => 'Mind';

  @override
  String get none => 'Nincs';

  @override
  String get confirmDownload => 'Letöltés megerősítése';

  @override
  String get downloadNow => 'Letöltés most';

  @override
  String get downloadUnavailable => 'Nem elérhető';

  @override
  String get selectAnotherSource => 'Válasszon másikat';

  @override
  String get watchHistoryCleared => 'Megtekintési előzmények törölve';

  @override
  String get downloadingUpdate => 'Frissítés letöltése…';

  @override
  String updateAvailableTag(String tag) {
    return 'Frissítés elérhető: $tag';
  }

  @override
  String get selectProviderToStart => 'Válasszon szolgáltatót az indításhoz';

  @override
  String get continueWatching => 'Folytatás';

  @override
  String get noInternetConnection => 'Nincs internetkapcsolat';

  @override
  String get goToDownloads => 'Ugrás a letöltésekhez';

  @override
  String get selectProvider => 'Szolgáltató kiválasztása';

  @override
  String get searchHint => 'Filmek, sorozatok keresése…';

  @override
  String get recentSearches => 'Legutóbbi keresések';

  @override
  String removeFromSearchHistory(String query) {
    return 'Törlés a keresési előzményekből: $query';
  }

  @override
  String get noResultsFound => 'Nincs találat.';

  @override
  String get popularMovies => 'Népszerű filmek';

  @override
  String get popularTVShows => 'Népszerű sorozatok';

  @override
  String get newMovies => 'Új filmek';

  @override
  String get newTVShows => 'Új sorozatok';

  @override
  String get featuredMovies => 'Kiemelt filmek';

  @override
  String get featuredTVShows => 'Kiemelt sorozatok';

  @override
  String get downloads => 'Letöltések';

  @override
  String get bookmarks => 'Könyvjelzők';

  @override
  String get noDownloadsYet => 'Még nincsenek letöltések';

  @override
  String get deleteAll => 'Összes törlése';

  @override
  String get completed => 'Befejezve';

  @override
  String get statusFinished => 'Kész';

  @override
  String get statusFailed => 'Sikertelen';

  @override
  String get statusCanceled => 'Megszakítva';

  @override
  String get statusPaused => 'Szüneteltetve';

  @override
  String get language => 'Nyelv';

  @override
  String get english => 'Angol';

  @override
  String get hindi => 'Hindi';

  @override
  String get kannada => 'Kannada';

  @override
  String get unknown => 'Ismeretlen';

  @override
  String get on => 'Be';

  @override
  String get off => 'Ki';

  @override
  String get resetDataSubtitle =>
      'Beállítások, könyvjelzők és előzmények törlése, bővítmények megtartása';

  @override
  String get factoryResetSubtitle =>
      'Összes adat, beállítás és bővítmény törlése';

  @override
  String get developerOptionsSubtitle =>
      'Hibakereső eszközök és helyi lejátszás';

  @override
  String get loading => 'Betöltés…';

  @override
  String get sec => 'mp';

  @override
  String get min => 'perc';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vissza $count másodpercet',
      one: 'Vissza 1 másodpercet',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Előre $count másodpercet',
      one: 'Előre 1 másodpercet',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Beépített lejátszó';

  @override
  String get customNotSet => 'Egyéni (nincs beállítva)';

  @override
  String get left => 'bal oldali';

  @override
  String get right => 'jobb oldali';

  @override
  String size(int size) {
    return 'Méret: $size';
  }

  @override
  String get background => 'Háttér';

  @override
  String get customDohUrlLabel => 'Egyéni DoH URL';

  @override
  String get enterCustomDohUrl => 'Adja meg saját DoH URL-címét';

  @override
  String get resetDataDialogTitle => 'Adatok törlése?';

  @override
  String get resetDataDialogContent =>
      'Ez törli a beállításokat, a könyvjelzőket és az előzményeket. A telepített bővítmények NEM törlődnek.';

  @override
  String get factoryResetDialogTitle => 'Teljes alaphelyzetbe állítás?';

  @override
  String get factoryResetDialogContent =>
      'Ez MINDENT töröl: a könyvjelzőket, az előzményeket, a beállításokat és az ÖSSZES bővítményt. Nem vonható vissza.';

  @override
  String get synopsis => 'Szinopszis';

  @override
  String get noDescription => 'Nincs leírás.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Ezt a videót már letöltötte. Mit szeretne tenni?';

  @override
  String get playNow => 'Lejátszás most';

  @override
  String get upNext => 'Következik';

  @override
  String get no => 'Nem';

  @override
  String get downloadPaused => 'Letöltés szüneteltetve';

  @override
  String get downloading => 'Letöltés';

  @override
  String get speed => 'Sebesség';

  @override
  String get remaining => 'Hátralévő';

  @override
  String get resume => 'Folytatás';

  @override
  String get pause => 'Szünet';

  @override
  String get subtitles => 'Feliratok';

  @override
  String get options => 'Lehetőségek';

  @override
  String get noSubtitlesFound => 'Nem találhatók feliratok';

  @override
  String get playbackSpeed => 'Lejátszási sebesség';

  @override
  String get resetDelay => 'Késleltetés alaphelyzetbe állítása';

  @override
  String get resetToDefault => 'Alaphelyzet';

  @override
  String get fontSize => 'Betűméret';

  @override
  String get textColor => 'Szövegszín';

  @override
  String get backgroundColor => 'Háttérszín';

  @override
  String get searchSubtitleNameHint => 'Felirat neve…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Eltávolítja a(z) $repoName tárolót?';
  }

  @override
  String get addRepository => 'Tároló hozzáadása';

  @override
  String get installed => 'Telepítve';

  @override
  String get repositories => 'Tárolók';

  @override
  String get install => 'Telepítés';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Telepíti ebből a tárolóból: $pluginName?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'A meglévő példány innen származik: $source. Ez egy másikat telepít a helyére (verzió: $version) ebből a tárolóból: $repoName. A frissítések ezután csak az új tárolóból érkeznek.';
  }

  @override
  String get error => 'Hiba';

  @override
  String get ok => 'OK';

  @override
  String get movies => 'Filmek';

  @override
  String get series => 'Sorozatok';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'Élő TV';

  @override
  String get debug => 'DEBUG';

  @override
  String get startOver => 'Újrakezdés';

  @override
  String get goBack => 'Vissza';

  @override
  String get restartApp => 'Alkalmazás újraindítása';

  @override
  String get resolving => 'Feloldás…';

  @override
  String get downloaded => 'Letöltve';

  @override
  String get download => 'Letöltés';

  @override
  String get streamUrl => 'Stream URL-címe';

  @override
  String get play => 'Lejátszás';

  @override
  String pausedAt(String time) {
    return 'Szüneteltetve: $time';
  }

  @override
  String get confirmClearHistory => 'Minden előzményt töröl?';

  @override
  String seasonWithNumber(Object number) {
    return '$number. évad';
  }

  @override
  String get starting => 'Indítás…';

  @override
  String percentWatched(int percent) {
    return '$percent% megnézve';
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
  String get debugTools => 'Hibakereső eszközök';

  @override
  String get playLocalVideo => 'Helyi videó';

  @override
  String get playLocalVideoSubtitle => 'Fájl lejátszása az eszközről';

  @override
  String get streamUrlSubtitle => 'Lejátszás URL-ről';

  @override
  String get streamTorrent => 'Torrent lejátszása';

  @override
  String get streamTorrentSubtitle => 'Válasszon torrent fájlt';

  @override
  String get enterVideoUrlHint => 'Videó URL címe';

  @override
  String get networkStream => 'Hálózati stream';

  @override
  String removedFromHistory(String title) {
    return 'Törölve az előzményekből: $title';
  }

  @override
  String get custom => 'Egyéni';

  @override
  String get removeFromHistory => 'Törlés az előzményekből';

  @override
  String get live => 'ÉLŐ';

  @override
  String get volume => 'Hangerő';

  @override
  String get decrease => 'Csökkentés';

  @override
  String get increase => 'Növelés';

  @override
  String get brightness => 'Fényerő';

  @override
  String get fit => 'Illeszkedés';

  @override
  String get zoom => 'Nagyítás';

  @override
  String get stretch => 'Nyújtás';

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
    return 'Forrás kiválasztása ehhez: $playerName';
  }

  @override
  String get goToExtensions => 'Ugrás a bővítményekhez';

  @override
  String get availableSources => 'Elérhető források';

  @override
  String get seasons => 'Évadok';

  @override
  String get episodes => 'Epizódok';

  @override
  String get selectSourceToPlay =>
      'A lejátszáshoz válasszon egyet az „Elérhető források” közül.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString epizód',
      one: '1 epizód',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Nem találhatók epizódok';

  @override
  String get local => 'Helyi';

  @override
  String get remote => 'Távoli';

  @override
  String get torrent => 'Torrent';

  @override
  String get unlock => 'Feloldás';

  @override
  String get lock => 'Zárolás';

  @override
  String get sources => 'Források';

  @override
  String get tracks => 'Sávok';

  @override
  String get content => 'Tartalom';

  @override
  String get stats => 'Statisztika';

  @override
  String get resize => 'Méretezés';

  @override
  String get next => 'Következő';

  @override
  String get previous => 'Előző';

  @override
  String get pip => 'Kép a képben';

  @override
  String get rotate => 'Forgatás';

  @override
  String get windowed => 'Ablakos';

  @override
  String get fullscreen => 'Teljes képernyő';

  @override
  String get movieDetails => 'Részletek';

  @override
  String get showDetails => 'Sorozat részletei';

  @override
  String get tagline => 'Szlogen';

  @override
  String get status => 'Állapot';

  @override
  String get releaseDate => 'Megjelenés';

  @override
  String get firstAirDate => 'Első adás';

  @override
  String get originalLanguage => 'Eredeti nyelv';

  @override
  String get originCountry => 'Származási ország';

  @override
  String get budgetLabel => 'Költségvetés';

  @override
  String get revenueLabel => 'Bevétel';

  @override
  String get paused => 'Szüneteltetve';

  @override
  String get watched => 'Megnézve';

  @override
  String get watching => 'Nézés';

  @override
  String get lastWatched => 'Utoljára';

  @override
  String get movie => 'Film';

  @override
  String get director => 'Rendező';

  @override
  String get creator => 'Alkotó';

  @override
  String get showMore => 'Több';

  @override
  String get showLess => 'Kevesebb';

  @override
  String get viewAll => 'Összes mutatása';

  @override
  String get serverError => 'Szerverhiba.';

  @override
  String get generalError => 'Hiba történt.';

  @override
  String get skip => 'Kihagyás';

  @override
  String get skipIntro => 'Főcím átugrása';

  @override
  String get skipOutro => 'Stáblista átugrása';

  @override
  String get skipRecap => 'Összefoglaló átugrása';

  @override
  String get goLive => 'Ugrás az élő adáshoz';

  @override
  String get dismiss => 'Bezárás';

  @override
  String get trying => 'Próbálkozás';

  @override
  String get failed => 'Sikertelen';

  @override
  String get selected => 'Kiválasztva';

  @override
  String get playing => 'Lejátszás';

  @override
  String get pending => 'Várakozás';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'Wi-Fi és vezetékes minőségi preferencia';

  @override
  String get mobileQualityPreference => 'Mobilhálózati minőségi preferencia';

  @override
  String get anyNoPreference => 'Nincs preferencia';

  @override
  String get accounts => 'Fiókok';

  @override
  String get connectionFailed => 'Sikertelen csatlakozás';

  @override
  String get username => 'Felhasználónév';

  @override
  String get password => 'Jelszó';

  @override
  String get apiKey => 'API kulcs';

  @override
  String get email => 'E-mail-cím';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Adja meg fiókja bejelentkezési adatait a magasabb korlátokért és a reklámmentes feliratokért.';

  @override
  String get subDlAuthSubtitle =>
      'Adja meg közvetlenül a SubDL API-kulcsát, vagy kérje le lent a fiókja bejelentkezési adataival.';

  @override
  String get subSourceAuthSubtitle =>
      'A SubSource beállítás nélkül is működik, de a nagyobb megbízhatóságért megadhat egy saját hivatalos API-kulcsot az alapértelmezett helyett.';

  @override
  String get qualityNotGuaranteed =>
      'A minőség nem garantált. A források e preferencia szerint vannak rendezve, és a több minőséget kínáló forrás ebben vagy a legközelebbi alacsonyabb minőségben indul el. A lejátszás attól függ, mit kínál valójában a szolgáltató.';

  @override
  String get keepSourcesOriginalOrder =>
      'Források eredeti sorrendjének megtartása';

  @override
  String get openLink => 'Link megnyitása';

  @override
  String get diagnostics => 'Diagnosztika';

  @override
  String get viewLogs => 'Naplók megtekintése';

  @override
  String get viewLogsSubtitle => 'Alkalmazásaktivitás és hibák megtekintése';

  @override
  String get clearCache => 'Képek és videók gyorsítótárának törlése';

  @override
  String get clearCacheSubtitle =>
      'A gyorsítótárban lévő képek és videók helyének felszabadítása';

  @override
  String get clearCacheDialogTitle => 'Törli a gyorsítótárat?';

  @override
  String get clearCacheDialogContent =>
      'Ez törli a gyorsítótárban lévő képeket és videófájlokat. A letöltések, a beállítások, az előzmények és a bővítmények megmaradnak.';

  @override
  String get clearCacheNow => 'Gyorsítótár törlése';

  @override
  String get cacheCleared => 'Gyorsítótár törölve';

  @override
  String get calculating => 'Kiszámítás…';

  @override
  String get playerControls => 'Lejátszó vezérlői';

  @override
  String get playerControlsSubtitle =>
      'A lejátszó gombjainak megjelenítése vagy elrejtése';

  @override
  String get showPip => 'Kép a képben gomb';

  @override
  String get showResize => 'Méretezés gomb';

  @override
  String get showRotate => 'Forgatás gomb';

  @override
  String get showPlaybackSpeed => 'Lejátszási sebesség gomb';

  @override
  String get showVolume => 'Hangerő gomb';

  @override
  String get showEpisodeNavigation => 'Előző / következő epizód gombok';

  @override
  String get playerNothingToPlay => 'Nincs mit lejátszani.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Nem sikerült betölteni a forrásokat: $error';
  }

  @override
  String get playerResolutionCancelled => 'Megszakítva.';

  @override
  String get playerNoStreamsFound => 'Nem található forrás.';

  @override
  String get playerDrmWidevine =>
      'Ez a forrás Widevine DRM-et használ, amelyhez licencmodul kell, és az ebben a lejátszóban nincs meg.';

  @override
  String get playerDrmPlayReady =>
      'Ez a forrás PlayReady DRM-et használ, amelyhez licencmodul kell, és az ebben a lejátszóban nincs meg.';

  @override
  String get playerDrmLicenceServer =>
      'Ehhez a forráshoz egy licencszerver visszafejtési kulcsa kell, de a szerver nem adott használhatót.';

  @override
  String get playerDrmUnknown =>
      'Ez a forrás titkosított, és nem érkezett hozzá használható visszafejtési kulcs.';

  @override
  String playerPlaybackFailed(String error) {
    return 'A lejátszás nem sikerült: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count forrás közül egyiket sem sikerült lejátszani.',
      one: 'Az egyetlen forrást nem sikerült lejátszani.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count forrás közül egyiket sem sikerült lejátszani – $reason',
      one: 'Az egyetlen forrást nem sikerült lejátszani – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Torrent előkészítése…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total peer · $speed · $loaded letöltve';
  }

  @override
  String get playerReasonTorrentNotPrepared =>
      'a torrentet nem sikerült előkészíteni';

  @override
  String get playerReasonNoPlayableAddress =>
      'a forrásnak nincs lejátszható webcíme';

  @override
  String get playerReasonLiveFeedDropped => 'az élő adás többször megszakadt';

  @override
  String get playerReasonStreamEndedEarly => 'a videó túl korán véget ért';

  @override
  String get playerReasonPlaybackError => 'lejátszási hiba';

  @override
  String get playerReasonSourceStoppedResponding => 'a forrás már nem válaszol';

  @override
  String get playerReasonSourceNeverStarted => 'a forrás el sem indult';

  @override
  String get playerReasonNetworkDropped => 'megszakadt a hálózati kapcsolat';

  @override
  String get playerSourceReachable => 'Elérhető';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'a videó véget ért, mielőtt elindult volna';

  @override
  String playerFinished(String title) {
    return 'Végignézte: $title';
  }

  @override
  String get playerReconnecting => 'Újracsatlakozás…';

  @override
  String get playerWaitingForNetwork => 'Várakozás a hálózatra…';

  @override
  String get torrentStats => 'Torrentstatisztika';

  @override
  String get original => 'Eredeti';

  @override
  String playerTrackNumber(int id) {
    return '$id. sáv';
  }

  @override
  String get subtitleDelay => 'Felirat késleltetése';

  @override
  String get playerSourceRestoredPrevious =>
      'Ezt a forrást nem sikerült lejátszani. Az előző folytatódik.';

  @override
  String get playerTorrentFileNotReady => 'Ez a fájl még nem játszható le.';

  @override
  String get torrentFiles => 'Torrent fájljai';

  @override
  String get audio => 'Hang';

  @override
  String get noAudioTracksReported => 'Nincs hangsáv';

  @override
  String get loadSubtitleFile => 'Feliratfájl betöltése';

  @override
  String get searchSubtitlesOnline => 'Keresés online';

  @override
  String get subtitleLanguage => 'Felirat nyelve';

  @override
  String subtitleSearchFailed(String error) {
    return 'A keresés nem sikerült: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Keressen rá egy címre, hogy feliratot találjon hozzá.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Nem található felirat. Próbáljon másik címet vagy nyelvet, vagy ellenőrizze a kapcsolatot.';

  @override
  String get seedsPeers => 'Seedek / Peerek';

  @override
  String get subtitleAppearanceNote =>
      'A módosítások azonnal látszanak. Videó lejátszása közben a lejátszó Feliratok lapján, a Feliratstílus alatt is elvégezheti őket.';

  @override
  String get textSize => 'Szövegméret';

  @override
  String get subtitleTextColour => 'Szövegszín';

  @override
  String get resetSubtitleAppearance => 'Felirat megjelenésének visszaállítása';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Vissza a fehér, 22-es méretű szöveghez';

  @override
  String get subtitlePreviewSample => 'Árvíztűrő tükörfúrógép';

  @override
  String get colorWhite => 'Fehér';

  @override
  String get colorYellow => 'Sárga';

  @override
  String get colorCyan => 'Cián';

  @override
  String get colorGreen => 'Zöld';

  @override
  String get colorMagenta => 'Bíbor';

  @override
  String get colorRed => 'Piros';

  @override
  String get colorBlack => 'Fekete';

  @override
  String get colorDarkGrey => 'Sötétszürke';

  @override
  String get subtitleStyle => 'Feliratstílus';

  @override
  String get subtitleBackgroundOpacity => 'Háttér átlátszatlansága';

  @override
  String get subtitleOutline => 'Körvonal';

  @override
  String get subtitleOutlineNone => 'Nincs';

  @override
  String get subtitleOutlineThin => 'Vékony';

  @override
  String get subtitleOutlineNormal => 'Normál';

  @override
  String get subtitleOutlineThick => 'Vastag';

  @override
  String get subtitlePosition => 'Pozíció';

  @override
  String get subtitlePositionBottom => 'Alul';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Félkövér';

  @override
  String get subtitleFont => 'Betűtípus';

  @override
  String get subtitleFontDefault => 'Alapértelmezett';

  @override
  String get subtitleFontSerif => 'Talpas';

  @override
  String get subtitleFontMonospace => 'Rögzített szélességű';

  @override
  String get subtitleTextOpacity => 'Szöveg átlátszatlansága';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Kódolás';

  @override
  String get subtitleEncodingAuto => 'Automatikus';

  @override
  String get subtitleEncodingCentralEuropean => 'Közép-európai';

  @override
  String get subtitleEncodingCyrillic => 'Cirill';

  @override
  String get subtitleEncodingWestern => 'Nyugati';

  @override
  String get subtitleEncodingGreek => 'Görög';

  @override
  String get subtitleEncodingTurkish => 'Török';

  @override
  String get subtitleEncodingHebrew => 'Héber';

  @override
  String get subtitleEncodingArabic => 'Arab';

  @override
  String get subtitleEncodingBaltic => 'Balti';

  @override
  String get subtitleEncodingVietnamese => 'Vietnámi';

  @override
  String get stepperDecrease => 'Csökkentés';

  @override
  String get stepperIncrease => 'Növelés';

  @override
  String get playerNowPlaying => 'Lejátszás alatt';

  @override
  String get playerQualityFilterDropped =>
      'Egyik forrás sem felel meg a minőségi preferenciájának, ezért mind látható.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seeder',
      one: '$count seeder',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Fájlok';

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
    return '$count perc';
  }

  @override
  String get audioDelay => 'Hang késleltetése';

  @override
  String get subtitleSearchTitleFallback =>
      'Az azonosító alapján nincs találat. Helyette a név szerinti találatok láthatók.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Ehhez az epizódhoz nincs felirat. Ezek a teljes évadhoz valók, ezért ellenőrizze az epizód számát a fájlnévben.';

  @override
  String get sourcesSearching => 'Keresés a scraperekben…';

  @override
  String get sourcesEmptyFiltered =>
      'Egyik forrás sem felel meg a jelenlegi szűrőknek.';

  @override
  String get sourcesEmptyAllFailed =>
      'Minden scraper hibázott. Ellenőrizze a kapcsolatot, vagy frissítse őket.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Nem található forrás. $total scraperből $failed hibázott.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Egyik scraperében sincs meg ez a cím.';

  @override
  String get subtitleDefault => 'Feliratok alapértelmezetten';

  @override
  String get subtitleDefaultAuto => 'Automatikus';

  @override
  String get subtitleDefaultAutoDetail =>
      'A videó a forrás által kiválasztott felirattal indul, lehetőleg az Ön feliratnyelvén, ha a forrásban van ilyen.';

  @override
  String get subtitleDefaultOffDetail =>
      'A videó felirat nélkül indul. A lejátszó Feliratok menüjében ettől még bekapcsolhat egyet.';

  @override
  String get audioLanguage => 'Hang nyelve';

  @override
  String get audioLanguageAuto => 'Automatikus';

  @override
  String get audioLanguageAutoDetail =>
      'A videó a forrás által kiválasztott hanggal indul.';

  @override
  String get networkBuffer => 'Hálózati puffer';

  @override
  String playerGettingLinks(String plugin) {
    return 'Források lekérése innen: $plugin…';
  }

  @override
  String get playerSourceChecking => 'Ellenőrzés…';

  @override
  String get playerSourceOpening => 'Megnyitás…';

  @override
  String get playerSourceNotChecked => 'Nincs ellenőrizve';

  @override
  String get playerReasonNoAnswer => 'a link nem válaszolt';

  @override
  String get playerSourceUnplayable => 'Nem játszható le';

  @override
  String get playerSourceCannotSeek => 'Nem tekerhető';

  @override
  String get playerSourceNotVideo => 'Nem videó';

  @override
  String get nuvioPlugins => 'Nuvio-bővítmények';

  @override
  String get stremioAddons => 'Stremio-kiegészítők';

  @override
  String get addonSourcesSearchTooltip => 'Keresés a források között';

  @override
  String get addonSourcesCloseSearchTooltip => 'Keresés bezárása';

  @override
  String get addonSourcesSearchHint => 'Kiegészítő, szolgáltató, minőség…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'CloudStream-bővítmények';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'CloudStream-bővítmények (.cs3) telepítése és kezelése';

  @override
  String get cloudStreamOn =>
      'A telepített bővítmények szolgáltatói megjelennek a Kezdőlapon, a keresésben és a szolgáltatók listájában.';

  @override
  String get cloudStreamOff =>
      'Kikapcsolva: a CloudStream-bővítmények nem töltődnek be, és a szolgáltatóik mindenhol rejtve vannak. Semmi sem lett eltávolítva.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count elérhető frissítés',
      one: '$count elérhető frissítés',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Eltávolítás';

  @override
  String cloudStreamProviders(String names) {
    return 'Szolgáltatók: $names';
  }

  @override
  String get cloudStreamUpdate => 'Frissítés';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Eltávolítva: $name';
  }

  @override
  String get clearanceVerify => 'Ellenőrzés';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Automatikus robotellenőrzés $count webhelyen…',
      one: 'Automatikus robotellenőrzés $count webhelyen…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count webhely Önre vár',
      one: '$count webhely Önre vár',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return '$count sikeres';
  }

  @override
  String checksChecking(int count) {
    return '$count ellenőrzés alatt';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nem ellenőrizhető',
      one: '$count nem ellenőrizhető',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return '$site robotellenőrzésének megnyitása…';
  }

  @override
  String get checksVerifyAll => 'Összes ellenőrzése';

  @override
  String get checksShow => 'Webhelyek megjelenítése';

  @override
  String get checksHide => 'Webhelyek elrejtése';

  @override
  String get checkStateNeedsYou => 'Gyors ellenőrzés vár Önre';

  @override
  String get checkStateCleared => 'Sikeres';

  @override
  String get checkStateSearchingAgain => 'Sikeres · újabb keresés…';

  @override
  String get checkStateUnreachable => 'A webhely nem érhető el';

  @override
  String get checkStateBlocked =>
      'A webhely letiltotta a kapcsolatot; próbálja VPN nélkül';

  @override
  String checkStateSentElsewhere(String host) {
    return 'A webhely átirányít ide: $host; lehet, hogy frissíteni kell a bővítményt';
  }

  @override
  String get checkStateStillNotCleared => 'Az ellenőrzés még nem sikerült';

  @override
  String get checkStateOutdated =>
      'A webhely robotellenőrzéséhez frissítse az Android System WebView-t';

  @override
  String get checkStateTooOld =>
      'Az eszköz böngészője túl régi ennek a webhelynek a robotellenőrzéséhez';

  @override
  String get checkStateIneffective =>
      'Az ellenőrzés sikerült, de ez a webhely továbbra is elutasítja a SkyStreamet. Próbálja újra néhány perc múlva.';

  @override
  String get checkStateKeepsAsking =>
      'Ez a webhely újra és újra ellenőrzést kér. Próbálja később vagy VPN nélkül.';

  @override
  String get checkUpdateWebView => 'Frissítés';

  @override
  String get checkAskAgain => 'Rákérdezés újra';

  @override
  String get checkQuietNote => 'Nem nyílik meg magától';

  @override
  String checkMovedFrom(String site) {
    return 'korábban: $site';
  }

  @override
  String get checkCloudStreamExtension => 'Egy CloudStream-bővítmény';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Automatikus robotellenőrzés: $site… $seconds mp';
  }

  @override
  String checkLineNeedsYou(String site) {
    return 'Gyors ellenőrzés szükséges: $site';
  }

  @override
  String get extensionSheetCantShow =>
      'Ez a rész még nem jeleníthető meg a SkyStreamben.';

  @override
  String get extensionSheetClose => 'Bezárás';

  @override
  String get extensionSheetForceClose => 'Bezárás kényszerítése';

  @override
  String get extensionSheetMore => 'Továbbiak';

  @override
  String extensionSheetError(String error) {
    return 'Hiba a bővítményben: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Írjon ide';

  @override
  String get extensionCopied => 'Másolva';

  @override
  String get extensionOpenLink => 'Link megnyitása';

  @override
  String get swipeAgainToBoost => 'A 100% túllépéséhez csúsztasson fel újra';

  @override
  String get showStatusOngoing => 'Folyamatban';

  @override
  String get showStatusCompleted => 'Befejezett';

  @override
  String get comingSoon => 'Hamarosan';

  @override
  String episodeAirsOn(String date) {
    return 'Adás: $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return '$number. évad: $name';
  }

  @override
  String castLine(String names) {
    return 'Szereplők: $names';
  }

  @override
  String get actorRoleMain => 'Főszerep';

  @override
  String get actorRoleSupporting => 'Mellékszerep';

  @override
  String get actorRoleBackground => 'Statiszta';

  @override
  String get playerQuality => 'Minőség';

  @override
  String get playerQualityAuto => 'Automatikus';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Automatikus · $height';
  }

  @override
  String get networkBufferAuto => 'Automatikus (ajánlott)';

  @override
  String get networkBufferAutoHint =>
      'Minden videóhoz a bitrátája és a készülék memóriája alapján méretezve.';

  @override
  String get devQoeLog => 'QoE-napló';

  @override
  String get devQoeLogSubtitle =>
      'A lejátszási időket az alkalmazás naplójába írja';

  @override
  String get playerGoLive => 'Ugrás az élő adáshoz';

  @override
  String playerBehindLive(String time) {
    return '$time lemaradás az élő adáshoz képest';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Kijelző: $width × $height dp, $ratio×';
  }

  @override
  String get windowMinimize => 'Kis méret';

  @override
  String get windowMaximize => 'Teljes méret';

  @override
  String get windowRestore => 'Előző méret';

  @override
  String get windowStayOnTop => 'Mindig legfelül';

  @override
  String get menuWindow => 'Ablak';

  @override
  String get menuStayOnTop => 'Mindig legfelül';

  @override
  String get menuDisableStayOnTop => 'Mindig legfelül kikapcsolása';

  @override
  String get migrationTitle => 'A könyvtár frissítése';

  @override
  String get migrationBody =>
      'Erre egyszer, frissítés után van szükség. Az előzmények, a könyvjelzők, a letöltések és a beállítások megmaradnak.';

  @override
  String migrationProgress(int step, int steps) {
    return '$step. lépés / $steps';
  }

  @override
  String get migrationStalled =>
      'A könyvtár frissítése az utóbbi két alkalommal nem fejeződött be.';

  @override
  String get storageNewerTitle =>
      'Ez a könyvtár a SkyStream egy újabb verziójából származik';

  @override
  String get storageNewerBody =>
      'A megnyitásához telepítse a legújabb SkyStreamet. Ezen az eszközön semmi sem változott.';

  @override
  String get safeStartNotice =>
      'A SkyStream két sikertelen indítás után bővítmények nélkül indult el.';

  @override
  String get extensionsOffThisLaunch =>
      'A bővítmények most ki vannak kapcsolva, mert az alkalmazás nem indult el rendesen. Legközelebb újra betöltődnek.';

  @override
  String get checkForUpdates => 'Frissítések keresése';

  @override
  String get addAddon => 'Kiegészítő hozzáadása';

  @override
  String get switchOn => 'Bekapcsolás';

  @override
  String get switchOff => 'Kikapcsolás';

  @override
  String get catalogLastCheckFailed => 'Az utolsó ellenőrzés nem sikerült';

  @override
  String get catalogErrorNotARepository => 'Ezen a webcímen nincs tároló';

  @override
  String get catalogErrorUnreachable => 'Nem érhető el';

  @override
  String get catalogErrorNeedsPerson =>
      'A webhely robotellenőrzést kér: nyissa meg, és végezze el';

  @override
  String get catalogErrorTooLarge => 'Túl nagy a betöltéshez';

  @override
  String get catalogErrorBadArchive =>
      'A letöltött fájl nem használható bővítmény';

  @override
  String get catalogErrorIncompatible =>
      'Nem működik az alkalmazás ezen verziójával';

  @override
  String get catalogErrorAlreadyAdded => 'Már hozzá van adva';

  @override
  String get catalogErrorSystemOff => 'Előbb kapcsolja be a CloudStreamet';

  @override
  String get catalogErrorNotListed => 'Már nem szerepel a tárolójában';

  @override
  String get catalogErrorNameClash => 'Két scraperének azonos a fájlneve';

  @override
  String get catalogErrorUnexpected => 'Hiba történt';

  @override
  String get repositoryGeneric => 'Tároló';

  @override
  String get addonGeneric => 'Kiegészítő';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count új tároló',
      one: '$count új tároló',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'A kereséshez adjon hozzá bővítményeket';

  @override
  String get searchSectionLoadFailed => 'Nem sikerült betölteni';

  @override
  String get extensionFailedTimeout => 'Túl sokáig tartott a válasz';

  @override
  String get extensionFailedCheck => 'A webhely robotellenőrzést kér';

  @override
  String get extensionFailedOffline => 'Nem sikerült csatlakozni';

  @override
  String get extensionCutShort => 'Leállt, mielőtt válaszolt volna';

  @override
  String get titleMissing =>
      'Ennek a címnek a bővítménye nincs telepítve, vagy ki van kapcsolva';

  @override
  String get titleExtensionFailed => 'A bővítményét nem sikerült betölteni';

  @override
  String get titleWaiting => 'Várakozás a bővítmény betöltésére';

  @override
  String get titleNotDescribed =>
      'Egyik kiegészítő sem tudott adatot adni erről a címről';

  @override
  String get noStreamsFound => 'Nem található forrás';

  @override
  String get checkingDebrid => 'Debrid ellenőrzése…';

  @override
  String get titleNeedsTmdbKey => 'Ehhez a címhez TMDB-kulcs kell';

  @override
  String get titleTmdbKeyRefused => 'A TMDB elutasította a kulcsot';

  @override
  String get titleNoDetails => 'Ehhez a címhez nincsenek részletek';

  @override
  String get titleNotLinked =>
      'Ez az anime nincs társítva a TMDB-vel, ezért nem kereshető hozzá forrás';

  @override
  String get gridEmpty => 'Itt nincs mit megjeleníteni';

  @override
  String get gridLoadFailed => 'Nem sikerült betölteni ezt a listát';

  @override
  String get gridMoreFailed => 'A többit nem sikerült betölteni';

  @override
  String get gridUnavailable => 'Ez a lista nem érhető el';

  @override
  String get chooseProvider => 'Szolgáltató kiválasztása';

  @override
  String get homeFirstRunTitle => 'Adjon hozzá szolgáltatót az indításhoz';

  @override
  String get homeFirstRunBody =>
      'A SkyStreamben nincs saját tartalom. Azt a szolgáltatók adják, az Ön által hozzáadott tárolókból.';

  @override
  String get homeStepAddRepository => 'Tároló hozzáadása';

  @override
  String get homeStepInstallProvider => 'Szolgáltató telepítése';

  @override
  String get homeSelectBody =>
      'Válasszon szolgáltatót a Kezdőlaphoz, vagy telepítsen egyet a Bővítmények oldalon.';

  @override
  String get homeNothingTitle => 'A Kezdőlap üres';

  @override
  String get homeNothingBody =>
      'Itt most egyetlen szolgáltató sem látható. Válasszon egyet, vagy nézzen szét a Felfedezés oldalon.';

  @override
  String get exploreTitles => 'Címek felfedezése';

  @override
  String homeUnavailableTitle(String provider) {
    return 'Nem érhető el: $provider';
  }

  @override
  String get homeUnavailableBody =>
      'Lehet, hogy eltávolították, kikapcsolták, vagy nem sikerült betölteni. A Kezdőlapon továbbra is ez marad kiválasztva.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Nem sikerült betölteni: $provider';
  }

  @override
  String get youreOffline => 'Nincs internetkapcsolat';

  @override
  String get wifiSignInTitle => 'Ez a Wi-Fi bejelentkezést kér';

  @override
  String get wifiSignInBody =>
      'Amíg nem jelentkezik be, semmi sem töltődik be.';

  @override
  String get wifiSignInOpen => 'Wi-Fi-bejelentkezés';

  @override
  String get wifiSignInNotOpened =>
      'Nem sikerült megnyitni a bejelentkezési oldalt. Nyissa meg az eszköz Wi-Fi-beállításait.';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider: nincs mit megjeleníteni';
  }

  @override
  String get homeOfflineSaved => 'Offline · korábban betöltött címek';

  @override
  String get homeUpdateFailedSaved =>
      'Nem sikerült frissíteni · korábban betöltött címek';

  @override
  String get homeOneProviderAtATime =>
      'A Kezdőlapon egyszerre egy szolgáltató jelenik meg';

  @override
  String get homeShowNothing => 'Ne jelenjen meg semmi a Kezdőlapon';

  @override
  String get searchProviders => 'Szolgáltatók keresése';

  @override
  String get addToBookmarks => 'Hozzáadás a könyvjelzőkhöz';

  @override
  String get removeFromBookmarks => 'Eltávolítás a könyvjelzőkből';

  @override
  String get bookmarkAddFailed => 'Nem sikerült hozzáadni a könyvjelzőkhöz';

  @override
  String get moreOptions => 'További lehetőségek';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number / $count';
  }

  @override
  String get homePauseSlideshow => 'Diavetítés szüneteltetése';

  @override
  String get homePlaySlideshow => 'Diavetítés indítása';

  @override
  String get homeMoreInfo => 'További információ';

  @override
  String get viewDetailsAction => 'Részletek megtekintése';

  @override
  String get clearWatchHistoryTitle => 'Törli a megtekintési előzményeket?';

  @override
  String get clearWatchHistoryBody =>
      'Ez mindent eltávolít az Előzményekből és a Folytatás sorból, amit eddig megnézett. A könyvjelzők és a letöltések megmaradnak.';

  @override
  String homeMinutesLeft(int minutes) {
    return 'Még $minutes perc';
  }

  @override
  String get homeLiveChannel => 'Élő csatorna';

  @override
  String get removeFromHistoryAction => 'Törlés az előzményekből';

  @override
  String get removeFromTraktAction => 'Eltávolítás a Traktból';

  @override
  String get syncedFromTrakt => 'Szinkronizálva a Traktból';

  @override
  String removeFromTraktTitle(String title) {
    return 'Eltávolítja a Traktból: $title?';
  }

  @override
  String get removeFromTraktBody =>
      'Ez törli a Trakt-fiókjából, hogy hol tart ennél a címnél, minden vele szinkronizált eszközön. Az ezen az eszközön lévő előzmények megmaradnak.';

  @override
  String get syncedRemoveFailed => 'Nem sikerült eltávolítani a Traktból';

  @override
  String searchResultsFor(String query) {
    return 'Találatok erre: „$query”';
  }

  @override
  String get searchScopeAll => 'Minden szolgáltató';

  @override
  String searchOnlyProvider(String provider) {
    return 'Csak $provider';
  }

  @override
  String get searchClearQuery => 'Keresés törlése';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· nincs';

  @override
  String get searchChipFailed => 'sikertelen';

  @override
  String get searchChipFailedRetry => 'sikertelen · Újra';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Újra';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count találat',
      one: '$count találat',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, keresés folyamatban';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, nincs találat';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, nem sikerült a keresés';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, nem sikerült a keresés. Újra';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count találat',
      one: '$count találat',
    );
    return '$provider, eddig $_temp0. Újra';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count találat',
      one: '$count találat',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'Élő';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Keressen a szolgáltatóinál';

  @override
  String searchNoResultsFor(String query) {
    return 'Nincs találat erre: „$query”';
  }

  @override
  String get searchAllProviders => 'Keresés mindenhol';

  @override
  String get searchFailedTitle => 'A keresés nem sikerült';

  @override
  String get searchSuggestions => 'Javaslatok';

  @override
  String get searchClearRecents => 'Törlés';

  @override
  String get searchClearRecentsTitle => 'Törli a legutóbbi kereséseket?';

  @override
  String get searchClearRecentsBody =>
      'A Keresés és a Felfedezés keresőjéből is törlődnek.';

  @override
  String searchFillSuggestion(String title) {
    return 'Beírás a keresőmezőbe: $title';
  }

  @override
  String get clearRecentSearches => 'Legutóbbi keresések törlése';

  @override
  String get searchBackClears => 'A Vissza gomb törli a keresést';

  @override
  String get letterGridSpace => 'Szóköz';

  @override
  String get letterGridBackspace => 'Visszatörlés';

  @override
  String get letterGridKeyboard => 'Rendszerbillentyűzet';

  @override
  String get exploreFilters => 'Szűrők';

  @override
  String exploreFiltersActive(int count) {
    return 'Szűrők, $count aktív';
  }

  @override
  String get exploreGenre => 'Műfaj';

  @override
  String get exploreYear => 'Év';

  @override
  String get exploreRating => 'Értékelés';

  @override
  String get exploreTitleLanguage => 'Címek nyelve';

  @override
  String get exploreAnyGenre => 'Bármilyen műfaj';

  @override
  String get exploreAnyYear => 'Bármelyik év';

  @override
  String get exploreAnyRating => 'Bármilyen értékelés';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ csillag';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Nyelv: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Címek nyelve: $language';
  }

  @override
  String get exploreClear => 'Törlés';

  @override
  String get exploreDone => 'Kész';

  @override
  String get exploreRemoveFilter => 'Szűrő eltávolítása';

  @override
  String get exploreTitleRomaji => 'Romaji';

  @override
  String get exploreTitleNative => 'Eredeti';

  @override
  String get exploreTrendingTvShows => 'Felkapott sorozatok';

  @override
  String get exploreAiringToday => 'Ma adásban';

  @override
  String get exploreAnimeTrending => 'Most felkapott';

  @override
  String get exploreAnimeAiredRecently => 'Nemrég indult';

  @override
  String get exploreAnimeTopSeason => 'A szezon legjobbjai';

  @override
  String get exploreAnimeBestLastSeason => 'Az előző szezon legjobbjai';

  @override
  String get exploreNeedsTmdbKey => 'A Felfedezéshez TMDB-kulcs kell';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'A filmek és a sorozatok a TMDB-ről származnak. Az animékhez és a Stremióhoz nem kell kulcs.';

  @override
  String get exploreRowFailed => 'Nem sikerült betölteni ezt a sort';

  @override
  String get exploreLoadFailed => 'Nem sikerült betölteni a Felfedezés oldalt';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'A TMDB nem érhető el, ezért nem kereshető forrás';

  @override
  String get sourcesCached => 'Azonnali';

  @override
  String get sourcesOpensApp => 'Másik appban';

  @override
  String get libraryHistory => 'Előzmények';

  @override
  String get libraryNoDownloadsHint =>
      'A letöltött filmek és epizódok itt játszhatók le, akár offline is.';

  @override
  String get libraryNoBookmarks => 'Még nincsenek könyvjelzők';

  @override
  String get libraryNoBookmarksHint =>
      'Adjon egy címet a könyvjelzőkhöz a részletek oldalán, és itt megjelenik.';

  @override
  String get libraryNoHistory => 'Itt még nincs semmi';

  @override
  String get libraryNoHistoryHint => 'Itt jelenik meg, amit megnéz.';

  @override
  String get libraryDownloadsFailed => 'Nem sikerült betölteni a letöltéseket';

  @override
  String get libraryBookmarksFailed => 'Nem sikerült betölteni a könyvjelzőket';

  @override
  String get libraryHistoryFailed => 'Nem sikerült betölteni az előzményeket';

  @override
  String get bookmark => 'Könyvjelző';

  @override
  String get settingsFullScreenLine =>
      'Az alkalmazás kitölti a képernyőt, a lejátszó pedig a tévés elrendezést használja, tévéhez csatlakoztatott számítógéphez.';

  @override
  String get settingsGeneralLine =>
      'Nyelv, kezdőképernyő, megtekintési előzmények';

  @override
  String get settingsSystemDefault => 'Rendszer alapértelmezése';

  @override
  String get settingsWatchHistoryOn => 'Ebből áll össze a Folytatás sor';

  @override
  String get searchChipSiteCheck => 'robotellenőrzés';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, várakozás robotellenőrzésre';
  }

  @override
  String get searchCheckStateChecking => 'Automatikus ellenőrzés…';

  @override
  String get searchCheckStateOpening => 'Ellenőrzés megnyitása…';

  @override
  String get sourcesOpen => 'Megnyitás';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host letiltotta ezt a kapcsolatot; próbálja VPN nélkül';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host hibával válaszolt: $status';
  }

  @override
  String get extensionNotHandled => 'Nem ilyen típusú címekhez való';

  @override
  String sourcesOfSystem(String system) {
    return '$system-források';
  }

  @override
  String get sourcesAsking => 'Kiegészítők lekérdezése…';

  @override
  String get sourcesSearchingLinks => 'Források keresése…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links forrás',
      one: '$links forrás',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons kiegészítőből',
      one: '$addons kiegészítőből',
    );
    return '$_temp0 $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count forrás található',
      one: '$count forrás található',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count forrás',
      one: '$count forrás',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count forrás',
      one: '$count forrás',
    );
    return '$_temp0, $unavailable nem elérhető';
  }

  @override
  String sourcesWorking(int count) {
    return '$count működik';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return '$working működik, $unavailable nem elérhető';
  }

  @override
  String sourcesUnavailable(int count) {
    return '$count nem elérhető';
  }

  @override
  String get sourcesTopPick => 'Legjobb választás';

  @override
  String sourcesReady(int count) {
    return 'Lejátszásra kész ($count)';
  }

  @override
  String get sourcesTested => 'Tesztelt';

  @override
  String get sourcesDirect => 'Közvetlen';

  @override
  String get sourcesNoneForTitle => 'Nincs forrás ehhez a címhez';

  @override
  String get sourcesWaiting => 'Várakozás…';

  @override
  String sourcesBlocked(int status) {
    return 'Elutasítva ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Nem található ($status)';
  }

  @override
  String get sourcesUnreachable => 'Nem elérhető';

  @override
  String get sourcesTimedOut => 'Időtúllépés';

  @override
  String get sourcesClearFilters => 'Szűrők törlése';

  @override
  String get sourcesEmptyNoneOn =>
      'Nincs bekapcsolva forrást kereső kiegészítő vagy scraper. Adjon hozzá egyet a Bővítmények oldalon.';

  @override
  String get sourcesEmptyNoId =>
      'Ennek a címnek nincs TMDB- vagy IMDb-azonosítója, ezért nem kereshető hozzá forrás';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Egyik kiegészítője sem kínál forrást ilyen típusú címhez.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Egyik scrapere sem kínál forrást ilyen típusú címhez.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Egyik kiegészítője és scrapere sem kínál forrást ilyen típusú címhez.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Egyik kiegészítő sem adott forrást ehhez a címhez.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Egyik kiegészítő és scraper sem adott forrást ehhez a címhez.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Minden kiegészítő hibázott. Ellenőrizze a kapcsolatot, vagy frissítse a kiegészítőket.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Minden kiegészítő és scraper hibázott. Ellenőrizze a kapcsolatot, vagy frissítse a bővítményeket.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'Nem található forrás. $total kiegészítőből $failed hibázott.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'Nem található forrás. $total kiegészítőből és scraperből $failed hibázott.';
  }

  @override
  String get bookmarkRemoved => 'Eltávolítva a könyvjelzőkből';

  @override
  String get libraryUndo => 'Visszavonás';

  @override
  String get libraryCantOpen => 'Ez a cím innen nem nyitható meg.';

  @override
  String get libraryRemoveFailed => 'Nem sikerült eltávolítani. Próbálja újra.';

  @override
  String get libraryStillLoading =>
      'A bővítmények még töltődnek. Próbálja újra egy pillanat múlva.';

  @override
  String get historyTitle => 'Megtekintési előzmények';

  @override
  String get historyOff =>
      'Az előzmények rögzítése ki van kapcsolva, ezért semmi új nem kerül ide.';

  @override
  String get libraryDownloadQueue => 'Letöltési sor';

  @override
  String get libraryInProgress => 'Folyamatban';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString letöltés alatt';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString sorban áll';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString várakozik';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString szüneteltetve';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString sikertelen';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString kész';
  }

  @override
  String get libraryStatusQueued => 'Sorban áll';

  @override
  String get libraryStatusStarting => 'Indul';

  @override
  String get libraryStatusWaiting => 'Várakozik';

  @override
  String get libraryReasonNoSpace => 'Nincs elég hely';

  @override
  String get libraryReasonConnection => 'Megszakadt a kapcsolat';

  @override
  String get libraryReasonNoAccess => 'Nincs hozzáférés a mappához';

  @override
  String get libraryReasonLink => 'A link már nem működik';

  @override
  String get libraryReasonNoLink => 'Nem található forrás';

  @override
  String get libraryFindsLink => 'Új link keresése';

  @override
  String get libraryReasonUnsupported => 'Ez a típus nem menthető';

  @override
  String get libraryFileGone =>
      'A fájl nem található. Áthelyezték vagy törölték.';

  @override
  String get libraryFileOutOfReach =>
      'A mappája nem érhető el. Csatlakoztatva van a kártya vagy a meghajtó?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Epizódok megjelenítése';

  @override
  String get libraryHideEpisodes => 'Epizódok elrejtése';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / kb. $total';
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
    return 'Kb. $size';
  }

  @override
  String get settingsGroupPreferences => 'Testreszabás';

  @override
  String get settingsGroupApp => 'Alkalmazás';

  @override
  String get settingsSkystreamLine => 'Tárolók és bővítményeik';

  @override
  String get settingsNuvioLine => 'Forrásokat kereső scraperek';

  @override
  String get settingsStremioLine => 'Katalógusok, források és feliratok';

  @override
  String get settingsAppLine => 'Fejlesztői beállítások';

  @override
  String get settingsAboutLine => 'Fejlesztő, közösség, verzió';

  @override
  String get settingsNotSaved =>
      'Nem sikerült menteni. Az alkalmazás bezárásáig így marad.';

  @override
  String get settingsSkystream => 'SkyStream-szolgáltatók';

  @override
  String get settingsApp => 'Adatok és fejlesztés';

  @override
  String sourceNumber(int number) {
    return '$number. forrás';
  }

  @override
  String get librarySelect => 'Kijelölés';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString kijelölve';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString közül $selectedString kijelölve';
  }

  @override
  String get librarySelectAll => 'Összes kijelölése';

  @override
  String get libraryDeselectAll => 'Kijelölés megszüntetése';

  @override
  String get libraryCancelSelection => 'Kilépés a kijelölésből';

  @override
  String get librarySelectDone => 'Kész';

  @override
  String get libraryDeleteSelected => 'Kijelöltek törlése';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString törlése';
  }

  @override
  String get libraryDeleteOne => 'Törli ezt a letöltést?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Töröl $countString epizódot?',
      one: 'Töröl $countString epizódot?',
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
      other: 'Töröl $countString letöltést?',
      one: 'Töröl $countString letöltést?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return 'Ez törlődik erről az eszközről: $name.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Törlődnek erről az eszközről.',
      one: 'Törlődik erről az eszközről.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Ezzel $size szabadul fel.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'Törlődik, ami eddig letöltődött ebből: $name.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Törlődik, ami eddig letöltődött belőlük.',
      one: 'Törlődik, ami eddig letöltődött belőle.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Eltávolítja a listáról?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'A fájljaik már nincsenek meg.',
      one: 'A fájlja már nincs meg.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'A fájljaik most nem érhetők el, ezért a helyükön maradnak.',
      one: 'A fájlja most nem érhető el, ezért a helyén marad.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Nem sikerült törölni: $name';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nem sikerült törölni $count letöltést',
      one: 'Nem sikerült törölni $count letöltést',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'A fájljaik a helyükön maradnak. Csak a listáról távolítja el őket?',
      one: 'A fájlja a helyén marad. Csak a listáról távolítja el?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Megtartás';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count letöltés a listán marad. A mappáik most nem érhetők el.',
      one: '$count letöltés a listán marad. A mappája most nem érhető el.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count letöltést nem sikerült törölni, ezért a listán maradnak.',
      one: '$count letöltést nem sikerült törölni, ezért a listán marad.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'Ez még nem távolítható el. Próbálja újra egy pillanat múlva.';

  @override
  String get libraryDeleted => 'Törölve';

  @override
  String get libraryCancelDownload => 'Letöltés megszakítása';

  @override
  String get libraryCancelQuestion => 'Megszakítja ezt a letöltést?';

  @override
  String libraryCancelBody(String size) {
    return 'Az eddig letöltött $size törlődik.';
  }

  @override
  String get libraryDownloadFailed => 'A letöltés nem sikerült';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nem sikerült elindítani $count letöltést. Próbálja újra.',
      one: 'Nem sikerült elindítani a letöltést. Próbálja újra.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint =>
      'Akkor indul, amikor egy másik letöltés befejeződik.';

  @override
  String get libraryWaits => 'Magától folytatódik.';

  @override
  String get libraryWaitsNetwork => 'Nincs kapcsolat. Magától folytatódik.';

  @override
  String get libraryWaitsBusy => 'A webhely leterhelt. Magától folytatódik.';

  @override
  String get libraryOnlyWhileOpen =>
      'Csak addig töltődik le, amíg a SkyStream nyitva van.';

  @override
  String get libraryReasonTooLarge =>
      'Ezen a meghajtón nem fér el 4 GB-nál nagyobb fájl';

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
    return '$hours óra $minutes perc';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes perc';
  }

  @override
  String get libraryTimeSoon => 'kevesebb mint 1 perc';

  @override
  String get libraryPauseAll => 'Összes szüneteltetése';

  @override
  String get libraryResumeAll => 'Összes folytatása';

  @override
  String get libraryDownloadAgain => 'Letöltés újra';

  @override
  String get libraryWaitingNetwork => 'Nincs kapcsolat';

  @override
  String get libraryWaitingBusy => 'A webhely leterhelt';

  @override
  String libraryTimeLeft(String time) {
    return 'Hátravan: $time';
  }

  @override
  String get playerReasonUnsupported =>
      'az ilyen forrás ezen az eszközön nem játszható le';

  @override
  String get homePreviousSlide => 'Előző dia';

  @override
  String get homeNextSlide => 'Következő dia';

  @override
  String get bookmarkAdded => 'Hozzáadva a könyvjelzőkhöz';

  @override
  String syncedRemoved(String title) {
    return 'Eltávolítva a Traktból: $title';
  }

  @override
  String get exploreSource => 'Felfedezés forrása';

  @override
  String get exploreSourceMovies => 'Filmek és sorozatok';

  @override
  String get exploreSourceMoviesFrom => 'Filmek és sorozatok a TMDB-ről';

  @override
  String get exploreSourceAnimeFrom => 'Animék az AniListről';

  @override
  String exploreSourceNamed(String source) {
    return 'Felfedezés forrása: $source';
  }

  @override
  String get exploreFilterOn => 'szűrő bekapcsolva';

  @override
  String get searchProvidersNone => 'Nincs ilyen szolgáltató';

  @override
  String get homeRefresh => 'Újratöltés';

  @override
  String get exploreHeroFailed => 'Nem sikerült betölteni ezeket a címeket';

  @override
  String get exploreNothingMatches => 'Semmi sem felel meg ezeknek a szűrőknek';

  @override
  String get exploreNothingHere => 'Itt most nincs semmi';

  @override
  String get settingsGroupAccounts => 'Fiókok és hálózat';

  @override
  String get settingsLinkElsewhere =>
      'Nyissa meg ezt a webcímet telefonon vagy számítógépen';

  @override
  String get settingsLinkNotOpened => 'Nem sikerült megnyitni ezt a webcímet';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return '$number. epizód';
  }

  @override
  String get titleEpisodeNoName => 'Epizód';

  @override
  String titleEpisodesInRange(String range) {
    return '$range. epizód';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Értékelés: $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count perc',
      one: '$count perc',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Még $count perc',
      one: 'Még $count perc',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return 'Nincs telepítve: $player. A beépített lejátszó játszotta le.';
  }

  @override
  String titlePlayerFailed(String player) {
    return 'Nem sikerült megnyitni itt: $player. A beépített lejátszó játszotta le.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return 'Lehet, hogy ezt nem tudja lejátszani: $player.';
  }

  @override
  String get sourcesRefresh => 'Újratöltés';

  @override
  String get sourcesDetails => 'Részletek';

  @override
  String get sourcesDetailsHide => 'Elrejtés';

  @override
  String sourcesStatusAddons(int count) {
    return 'Kiegészítők állapota · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Nuvio-scraperek · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Kiegészítők és scraperek · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'Kipróbált azonosítók: $ids';
  }

  @override
  String get sourcesCopy => 'Másolás';

  @override
  String get sourcesCopied => 'Diagnosztika másolva';

  @override
  String get sourcesWhy => 'Miért?';

  @override
  String get sourcesNoLink => 'Ennek a forrásnak nincs használható linkje.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Nem sikerült megnyitni: $name.';
  }

  @override
  String get seasonSpecials => 'Különkiadások';

  @override
  String get libraryNoticeRunning => 'Letöltés alatt';

  @override
  String get libraryNoticeFinished => 'Letöltve';

  @override
  String get libraryNoticeStopped =>
      'Leállt. Nyissa meg a SkyStreamet a folytatáshoz.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Közös vetítés';

  @override
  String get partyStart => 'Közös vetítés indítása';

  @override
  String get partyAbout =>
      'Mindenki a saját bővítményeiből játssza le a filmet, mégis ugyanott tartanak benne. A szünet és a csevegés is közös.';

  @override
  String get partyCode => 'Csatlakozási kód';

  @override
  String get partyShare => 'Megosztás';

  @override
  String partyInvitation(String title, String code) {
    return 'Nézd velem a SkyStreamben: „$title”. Nyisd meg a Beállításokat, válaszd a „Csatlakozás kóddal” lehetőséget, és írd be ezt: $code.';
  }

  @override
  String get partyHere => 'Jelenlévők';

  @override
  String get partyInvite => 'Meghívás';

  @override
  String get partyChat => 'Csevegés';

  @override
  String partyYou(String name) {
    return '$name (Ön)';
  }

  @override
  String get partyGuest => 'Vendég';

  @override
  String get partyHost => 'Házigazda';

  @override
  String get partyReady => 'Kész';

  @override
  String get partyLooking => 'Forrást keres';

  @override
  String get partyNoSource => 'Nem található forrás';

  @override
  String get partyAway => 'Rövid időre távol';

  @override
  String get partyTogether => 'Közös indítás';

  @override
  String get partyHostStarts => 'A filmet a házigazda indítja el.';

  @override
  String get partyComeBack => 'Vissza a filmhez';

  @override
  String get partyMissing =>
      'Egyik bővítményében sincs meg. Válasszon forrást kézzel, és a film onnan megy tovább, ahol a többieknél tart.';

  @override
  String get partyByHand =>
      'Válasszon forrást, és a film onnan megy tovább, ahol a többieknél tart.';

  @override
  String get partyEveryone => 'Mindenki szüneteltethet';

  @override
  String get partyLeave => 'Kilépés a vetítésből';

  @override
  String get partyName => 'Az Ön neve';

  @override
  String get partyJoin => 'Csatlakozás kóddal';

  @override
  String get partyJoinLine =>
      'Nézze együtt valakivel, aki közös vetítést indított';

  @override
  String get partyJoinNow => 'Csatlakozás';

  @override
  String get partyCodeWrong =>
      'A kód nyolc karakterből áll: betűkből és számokból.';

  @override
  String get partyConnecting => 'Csatlakozás…';

  @override
  String get partyAgain => 'Újracsatlakozás…';

  @override
  String get partyNotThere =>
      'Nincs ilyen kódú vetítés. Lehet, hogy már véget ért.';

  @override
  String get partyFull => 'Ez a vetítés megtelt.';

  @override
  String get partyTooMany =>
      'Túl sok próbálkozás. Próbálja újra egy óra múlva.';

  @override
  String get partyClosed =>
      'A közös vetítés most nem érhető el. Próbálja újra később.';

  @override
  String get partyOffline =>
      'Nem sikerült elérni a vetítést. Ellenőrizze a kapcsolatot.';

  @override
  String get partyOver => 'A vetítés véget ért.';

  @override
  String get partyMessage => 'Üzenet';

  @override
  String get partySend => 'Küldés';

  @override
  String get partyNoMessages => 'Még nincs üzenet';

  @override
  String partyPaused(String name) {
    return '$name mindenkinél szüneteltette a filmet';
  }

  @override
  String get partyYouPaused => 'Ön mindenkinél szüneteltette a filmet';

  @override
  String partyWaitingFor(String name) {
    return 'Várunk rá: $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count emberre várunk',
      one: 'Egy emberre várunk',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ember van itt',
      one: 'Egy ember van itt',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Csak a házigazda szüneteltethet';

  @override
  String get partyOnlyHostJumps =>
      'Csak a házigazda tekerhet előre vagy vissza';

  @override
  String get partyOnlyHostPicks =>
      'Csak a házigazda választhatja ki, mi menjen';

  @override
  String get partyGoesOn => 'Továbbra is részt vesz a közös vetítésben.';

  @override
  String partySwitch(String title) {
    return 'Váltás erre: $title';
  }

  @override
  String get partyNoSwitch => 'Most nem lehet másik filmet választani.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Lehetőségek, felirat: $track';
  }

  @override
  String get playerSeekBar => 'Lejátszási sáv';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count óra',
      one: '$count óra',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count perc',
      one: '$count perc',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count másodperc',
      one: '$count másodperc',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time, összesen $length';
  }

  @override
  String get playerShowControls => 'Vezérlők megjelenítése';

  @override
  String get playerNextEpisode => 'Következő epizód';

  @override
  String playerNextEpisodeIn(int count) {
    return 'Következik $count mp múlva';
  }

  @override
  String playerNextStartsAfter(int count) {
    return '$count másodperc múlva magától elindul';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count filler epizód kimarad',
      one: '$count filler epizód kimarad',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Nem sikerült menteni.';

  @override
  String get settingsPlayerLine => 'Gesztusok, lejátszás, minőség, gombok';

  @override
  String get settingsPlayerGestures => 'Érintési gesztusok';

  @override
  String get settingsPlayerPlayback => 'Lejátszás';

  @override
  String get settingsPlayerControls => 'Vezérlők';

  @override
  String get settingsMaximumVolume => 'Maximális hangerő';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · hangosabb az eredetinél';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · nincs erősítés';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      '100% fölött a lejátszó hangosabban szól az eredeti felvételnél. A halk filmek hangosabbak lesznek, a hangosak torzíthatnak.';

  @override
  String get settingsQualityFilter => 'Minőségszűrő módja';

  @override
  String get settingsQualityFilterAll => 'Összes megjelenítése (csak rendezés)';

  @override
  String get settingsQualityFilterAllLine =>
      'A források a minőségi preferencia szerint vannak rendezve, de egyik sincs elrejtve.';

  @override
  String get settingsQualityFilterHideBelow =>
      'A preferenciánál gyengébb források elrejtése';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Csak a preferált vagy annál jobb minőségű források láthatók. Ha nincs ilyen, az összes forrás megjelenik.';

  @override
  String get settingsQualityFilterHideAbove =>
      'A preferenciánál jobb források elrejtése';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Csak a preferált vagy annál gyengébb minőségű források láthatók (adattakarékos mód). Ha nincs ilyen, az összes forrás megjelenik.';

  @override
  String get settingsQualityFilterNote =>
      'A szűrő határát a minőségi preferencia (Wi-Fi / mobil) adja meg.';

  @override
  String get settingsSubtitlesLine => 'Alapértelmezés, méret, szín, pozíció';

  @override
  String get settingsSubtitlesAppearance => 'Megjelenés';

  @override
  String get settingsSubtitlesPreview => 'Felirat előnézete';

  @override
  String get settingsNetworkLine => 'DNS HTTPS felett, GitHub proxy';

  @override
  String get settingsDnsLine =>
      'A webhelyek címének lekérdezése titkosított kapcsolaton, az egész alkalmazásban és a bővítményeiben.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · nem válaszol, ezért az eszköz saját DNS-e van használatban';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Adjon meg egy https:// kezdetű webcímet';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host nem válaszol.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host válaszol, de nem DNS-szerverként (DNS HTTPS felett).';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host elutasítja ezt az alkalmazást.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · blokkolja a reklámokat';
  }

  @override
  String get settingsSaveAnyway => 'Mentés mindenképp';

  @override
  String get libraryFolder => 'Letöltések helye';

  @override
  String get libraryFolderUsual => 'Az eszköz Letöltések mappája';

  @override
  String get libraryFolderOther => 'Másik mappa';

  @override
  String get libraryFolderOtherHint => 'Kártyán, meghajtón vagy máshol';

  @override
  String get libraryFolderNote =>
      'A videók ott egy Skystream nevű mappába kerülnek. Amit már letöltött, a helyén marad.';

  @override
  String get libraryFolderTrying => 'A mappa kipróbálása…';

  @override
  String get libraryFolderFull => 'Ebben a mappában nincs több hely.';

  @override
  String get libraryFolderNotAllowed =>
      'Az alkalmazás nem menthet oda. Ezt az eszköz beállításaiban módosíthatja.';

  @override
  String get libraryFolderUnwritable =>
      'Az alkalmazás nem tud ebbe a mappába menteni. Válasszon másikat.';

  @override
  String get libraryFolderGone =>
      'Ez a mappa nem érhető el. A helyén van még a meghajtó vagy a kártya?';

  @override
  String get libraryFolderNoWindow =>
      'Ezen az eszközön nem lehet mappát választani.';

  @override
  String get libraryParallel => 'Párhuzamos letöltések';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Egyszerre $count',
      one: 'Egyszerre egy',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Kapcsolatok letöltésenként';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kapcsolat',
      one: 'Egy kapcsolat',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Több kapcsolat gyorsabb lehet. Egyes webhelyek csak egyet engednek.';

  @override
  String get searchMoviesAndShows => 'Filmek és sorozatok';

  @override
  String searchIn(String what) {
    return 'Keresés itt: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count szolgáltató',
      one: '$count szolgáltató',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count válaszolt',
      one: '$count válaszolt',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'mind válaszolt',
      one: 'válaszolt',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sikertelen',
      one: '$count sikertelen',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count robotellenőrzés',
      one: '$count robotellenőrzés',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Keresés…';

  @override
  String get searchOneSiteCheck => 'Várakozás robotellenőrzésre';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count találat',
      one: '$count találat',
    );
    return 'Eddig $_temp0';
  }

  @override
  String get gridAddonGone =>
      'Ez a kiegészítő ki van kapcsolva, vagy már nincs telepítve';

  @override
  String get gridManageAddons => 'Kiegészítők kezelése';

  @override
  String get exploreSourceStremioFrom => 'Katalógusok a kiegészítőiből';

  @override
  String get exploreStremio => 'Stremio felfedezése';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kiegészítő',
      one: '$count kiegészítő',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count katalógus',
      one: '$count katalógus',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Még egyik kiegészítője sem kínál forrást. A lejátszáshoz telepítsen olyat, amelyik kínál.';

  @override
  String get exploreNoAddons => 'Még nincsenek kiegészítők';

  @override
  String get exploreNoAddonsHint =>
      'A katalógusokhoz telepítse a Cinemetát, utána pedig egy forrásokat kínáló kiegészítőt.';

  @override
  String get exploreNoCatalogs => 'Nincs böngészhető katalógus';

  @override
  String get exploreNoCatalogsHint =>
      'Egyik kiegészítőjében sincs. A Cinemetában van.';

  @override
  String get exploreCatalogsEmpty => 'A katalógusai most üresek';

  @override
  String get exploreSearchNone => 'Nincs találat';

  @override
  String get exploreSearchNoneHint =>
      'Próbáljon másik címet, vagy ellenőrizze a helyesírást.';

  @override
  String homeCheckRunning(String site) {
    return 'Automatikus robotellenőrzés: $site…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'Ebben a forrásban nem lehet tekerni. Csak az elejétől játszható le.';

  @override
  String get playerMinuteMissing =>
      'Ebből a videóból hiányzik körülbelül egy perc.';

  @override
  String get playerSubtitlesNotLoaded =>
      'Ezeket a feliratokat nem sikerült betölteni.';

  @override
  String get playerAudioNotPlayable => 'Ez a hangsáv nem játszható le.';

  @override
  String get playerReasonUndecodable =>
      'ez az eszköz nem tudja lejátszani ezt a videóformátumot';

  @override
  String get settingsDefaultPlayerNote =>
      'A másik lejátszónak már telepítve kell lennie. Amit ott néz meg, nem kerül be az előzményekbe.';

  @override
  String get settingsLinkQrCode => 'QR-kód ehhez a webcímhez';

  @override
  String get accountSubtitleServices => 'Feliratszolgáltatások';

  @override
  String get accountBuiltIn => 'Beépített hozzáférés';

  @override
  String get accountOwnKey => 'Saját API-kulcs';

  @override
  String get accountKeySaved => 'API-kulcs mentve';

  @override
  String get accountNotSet => 'Nincs beállítva';

  @override
  String accountSignedInAs(String name) {
    return 'Bejelentkezve: $name';
  }

  @override
  String accountSetUp(String service) {
    return '$service beállítva.';
  }

  @override
  String get accountKeyOptional => 'API-kulcs (nem kötelező)';

  @override
  String get accountKeyNeeded => 'Adja meg az API-kulcsát.';

  @override
  String get accountBothOrNeither =>
      'Töltse ki a nevet és a jelszót is, vagy egyiket se.';

  @override
  String get accountShowPassword => 'Jelszó megjelenítése';

  @override
  String get accountCreate => 'Fiók létrehozása';

  @override
  String get accountGetKey => 'Kulcs beszerzése';

  @override
  String get accountSubDlFetch =>
      'Vagy jelentkezzen be a kulcs lekéréséhez. A jelszavát az alkalmazás nem őrzi meg.';

  @override
  String accountKeyUnknown(String service) {
    return '$service nem ismeri ezt a kulcsot. Másolja ki újra a fiókjából.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service nem fogadja el ezt a nevet vagy jelszót.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Ehhez a fiókhoz ($service) még nincs kulcs. Hozzon létre egyet a webhelyén.';
  }

  @override
  String accountNoAnswer(String service) {
    return '$service nem érhető el. Ellenőrizze a kapcsolatot.';
  }

  @override
  String accountPause(String service) {
    return '$service szünetet kér. Próbálja újra később.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service szünetet kér. Próbálja újra $minutes perc múlva.',
      one: '$service szünetet kér. Próbálja újra egy perc múlva.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service adatok helyett weboldallal válaszolt. Lehet, hogy a hálózat vagy egy robotellenőrzés akadályozza. Próbálja másik hálózaton.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service adatok helyett weboldallal válaszolt. Lehet, hogy a hálózat vagy egy robotellenőrzés akadályozza. Próbálja másik hálózaton, vagy kapcsolja be ezt: Beállítások › Hálózat › DNS HTTPS felett.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service olyan választ adott, amelyet a SkyStream nem ért.';
  }

  @override
  String get accountUnprotected =>
      'A számítógép védett tárhelye nem fogadja a SkyStream bejelentkezési adatait. Ezek az alkalmazás saját beállításfájljában vannak, ahol más programok is elolvashatják őket.';

  @override
  String get settingsIntegrations => 'Integrációk és metaadatok';

  @override
  String get settingsIntegrationsLine => 'TMDB-kulcs, átugrás gombok';

  @override
  String get settingsMetadata => 'Metaadatok';

  @override
  String get settingsSkipping => 'Átugrás gombok';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Animék főcímének és stáblistájának felismerése · Béta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Sorozatok főcímének felismerése · Béta';

  @override
  String get accountTmdbKey => 'TMDB API-kulcs';

  @override
  String get accountTmdbNuvio => 'A Nuvio kulcsa van használatban';

  @override
  String get accountTmdbMissing =>
      'Nincs beállítva. A Felfedezéshez és a poszterekhez kell.';

  @override
  String get accountTmdbHelp =>
      'A Felfedezés filmjei és sorozatai, a poszterek és a leírások a TMDB-ről származnak. Saját kulcsot ingyen kaphat.';

  @override
  String get accountTmdbLongToken =>
      'Ez a TMDB hosszú hozzáférési tokenje. Másolja ki helyette a rövidebb API-kulcsot.';

  @override
  String get accountTmdbEnter => 'TMDB-kulcs megadása';

  @override
  String get accountNuvioTmdbKey => 'A Nuvio TMDB-kulcsának eltávolítása';

  @override
  String get accountNuvioTmdbKeyLine =>
      'Korábban mentve a Nuvio bővítményeihez';

  @override
  String get accountNuvioTmdbRemove => 'Eltávolítja a Nuvio TMDB-kulcsát?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'A Nuvio bővítményei ezután ugyanazt a kulcsot használják, mint az alkalmazás többi része.';

  @override
  String accountSignInEnded(String service) {
    return 'Lejárt a bejelentkezése itt: $service.';
  }

  @override
  String get accountSignInAgain =>
      'Jelentkezzen be újra itt: Beállítások › Fiókok.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Megtekintések követése';

  @override
  String get accountSectionLine =>
      'Feliratok, megtekintések követése, Debrid és más';

  @override
  String get accountConnected => 'Összekapcsolva';

  @override
  String get accountNotConnected => 'Nincs összekapcsolva';

  @override
  String get accountEnded => 'Ez a bejelentkezés lejárt. Jelentkezzen be újra.';

  @override
  String get accountStuck =>
      'A SkyStream nem tudja beolvasni a bejelentkezési adatokat. Próbálja újra, vagy jelentkezzen be ismét.';

  @override
  String get accountStuckKeyring =>
      'A SkyStream nem tudja beolvasni a bejelentkezési adatokat. Oldja fel a kulcstartót, vagy jelentkezzen be ismét.';

  @override
  String accountConnect(String service) {
    return '$service összekapcsolása';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Nyissa meg a szolgáltatás oldalát ($service), és engedélyezze ott a SkyStreamet. A kód már ki van töltve.';
  }

  @override
  String get accountCodeHelpScan =>
      'Vagy olvassa be a QR-kódot a telefonjával.';

  @override
  String get accountCodeHelpTv =>
      'Olvassa be a QR-kódot a telefonjával, vagy nyissa meg a webcímet bármelyik eszközön, és írja be a kódot. Ezután engedélyezze ott a SkyStreamet.';

  @override
  String accountCodeOpen(String site) {
    return '$site megnyitása';
  }

  @override
  String get accountCodeCopy => 'Kód másolása';

  @override
  String get accountCodeAsking => 'Kód lekérése…';

  @override
  String accountCodeWaiting(String service) {
    return 'Várakozás erre: $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return '$service nem érhető el. Újrapróbálkozás…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Nem nyílt meg böngésző. Nyissa meg ezt bármelyik eszközön: $address, és írja be a kódot.';
  }

  @override
  String get accountCodeExpired => 'A kód lejárt.';

  @override
  String get accountCodeNew => 'Új kód kérése';

  @override
  String accountDeclined(String service) {
    return 'Ön elutasította a kérést itt: $service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service csak olvasási jogot adott, ezért semmit sem lehetett elküldeni. Engedélyezze a SkyStreamnek az írást is.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service nem fogadja el a SkyStream ezen verzióját. Egy frissítés segíthet.';
  }

  @override
  String get accountNotKept =>
      'Az eszköz nem tudta tárolni a bejelentkezési adatokat, ezért az összekapcsolás nem jött létre.';

  @override
  String get accountNoOwnBrowser =>
      'A SkyStream saját böngészője nem indul el.';

  @override
  String get accountNoOwnBrowserWindows =>
      'A SkyStream saját böngészője nem indul el. Windows 10 rendszeren a Microsoft WebView2 Runtime kell hozzá.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Nem sikerült összekapcsolni: $service';
  }

  @override
  String accountIsConnected(String service) {
    return '$service összekapcsolva.';
  }

  @override
  String get accountDisconnect => 'Leválasztás';

  @override
  String accountDisconnectAsk(String service) {
    return '$service leválasztása?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'A megtekintései itt megmaradnak: $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count megtekintés még nincs elküldve, és el fog veszni.',
      one: 'Egy megtekintés még nincs elküldve, és el fog veszni.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Lejárt a bejelentkezése itt: $service';
  }

  @override
  String accountStuckTitle(String service) {
    return 'Nem olvashatók a bejelentkezési adatok: $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'Jelentkezzen be újra, hogy a megtekintései tovább szinkronizálódjanak. Ha leválasztja, a megtekintései itt megmaradnak: $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count megtekintés még nincs elküldve. Leválasztáskor elvesznek.',
      one: 'Egy megtekintés még nincs elküldve. Leválasztáskor elvész.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Bejelentkezés újra';

  @override
  String get playerTooHeavy =>
      'Ez a videó túl nagy terhelés ennek az eszköznek.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Ez a videó túl nagy terhelés ennek az eszköznek. Könnyebb: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'a kapcsolat nem biztonságos, ellenőrizze az eszköz dátumát és idejét';

  @override
  String get playerReasonLinkGone => 'a link már nem működik';

  @override
  String get playerPanelSourceSoftware => 'Szoftveres dekódolás';

  @override
  String get playerPanelSourceChecked => 'Sikeres robotellenőrzés';

  @override
  String get playerPanelAudioUnread => 'Nem sikerült beolvasni a hangsávokat';

  @override
  String get playerPanelAudioDelayKept => 'Megjegyezve ehhez a címhez';

  @override
  String get playerPanelTrackForced => 'Kényszerített';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'Audiokommentár';

  @override
  String get playerPanelSubtitleFailed => 'Nem sikerült betölteni · Újra';

  @override
  String get playerPanelSubtitleUnread =>
      'Nem sikerült beolvasni a feliratokat';

  @override
  String get playerPanelSubtitleNoEpisode => 'Ez az epizód nincs a fájlban';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Ezen az eszközön nincs fájlválasztó alkalmazás';

  @override
  String get playerPanelSubtitleSecond => 'Második felirat';

  @override
  String get playerSearchAllLanguages => 'Minden nyelv';

  @override
  String get playerStyleStyled => 'Formázott feliratok';

  @override
  String get playerStyleAsMade => 'Eredeti stílus';

  @override
  String get playerStyleMine => 'Saját stílus';

  @override
  String get playerStatsEngine => 'Motor';

  @override
  String get playerStatsPicture => 'Kép';

  @override
  String get playerStatsVideo => 'Videó';

  @override
  String get playerStatsHardware => 'hardveres';

  @override
  String get playerStatsSoftware => 'szoftveres';

  @override
  String get playerStatsBuffer => 'Puffer';

  @override
  String get playerStatsDropped => 'Eldobott képkockák';

  @override
  String get playerStatsRow => 'Lejátszási statisztika';

  @override
  String get playerStatsRowLine =>
      'Dekóder, bitráta, puffer és eldobott képkockák a film fölött';

  @override
  String get playerSeekPicturesRow => 'Képek a lejátszási sávon';

  @override
  String get playerSubtitleLanguageAuto =>
      'Az alkalmazás nyelve, vagy angol, ha azon nincs felirat';

  @override
  String playerStartupTrying(String source) {
    return 'Próbálkozás: $source';
  }

  @override
  String get playerStartupChecking => 'Források ellenőrzése…';

  @override
  String get playerStartupHeld => 'Válasszon forrást';

  @override
  String get playerStartupChooseFile => 'Válasszon fájlt';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fájl',
      one: '$count fájl',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Újra';

  @override
  String get playerStartupElsewhere => 'Megnyitás másik lejátszóban';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Megnyitás itt: $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player nem tudja elküldeni ezt, pedig a forrásnak szüksége lehet rá: $headers.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player az elejétől indítja.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player nincs ezen az eszközön.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player nem nyitotta meg a linket.';
  }

  @override
  String get nuvioSearchForStreams => 'Források keresése';

  @override
  String get stremioSearchAddons => 'Keresés a kiegészítőkben';

  @override
  String sourcesDebridSending(String service) {
    return 'Magnet küldése ide: $service…';
  }

  @override
  String get sourcesDebridReading => 'Torrent tartalmának beolvasása…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: előkészítés…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: letöltés, $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'Közvetlen link létrehozása…';

  @override
  String get titleForgetFailed =>
      'Nem sikerült törölni ezt a címet az előzményekből';

  @override
  String get titleStillLoading => 'Még töltődik. Ez a szokásosnál tovább tart.';

  @override
  String get titleOpening => 'Megnyitás…';

  @override
  String get titleBookmarked => 'Könyvjelzőzve';

  @override
  String get titleNameCopied => 'Vágólapra másolva';

  @override
  String titleRuntimeShort(int count) {
    return '$count perc';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours óra';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours óra $minutes perc';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return '$season. évad $number. epizód';
  }

  @override
  String get titleNextEpisode => 'Következő epizód';

  @override
  String titleAirsIn(String episode) {
    return '$episode · adásig még';
  }

  @override
  String get titleAiringNow => 'Most adásban';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days nap',
      one: '$days nap',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours óra';
  }

  @override
  String get titleSortAscending => 'Epizódok rendezése, növekvő';

  @override
  String get titleSortDescending => 'Epizódok rendezése, csökkenő';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Epizódok $from és $to között';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, tartomány módosítása';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label: $episode. különkiadás';
  }

  @override
  String titleSpecialNumber(int episode) {
    return '$episode. különkiadás';
  }

  @override
  String get titleMarkWatched => 'Megjelölés megnézettként';

  @override
  String get titleMarkUnwatched => 'Megjelölés nem megnézettként';

  @override
  String get titleMarkUpTo => 'Megjelölés megnézettként a korábbiakkal együtt';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString epizód megnézettként megjelölve',
      one: '$countString epizód megnézettként megjelölve',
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
      other: '$countString epizód nem megnézettként megjelölve',
      one: '$countString epizód nem megnézettként megjelölve',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Visszavonás: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. A Visszavonás gomb az epizódok fölött van.';
  }

  @override
  String get titleMarksUndone => 'Visszavonva';

  @override
  String get titleUndoFailed => 'Nem sikerült visszavonni. Próbálja újra.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Nem sikerült betölteni: $season. Semmi sem lett megjelölve.';
  }

  @override
  String get titleMarksNotSaved =>
      'Nem sikerült menteni. Semmi sem lett megjelölve.';

  @override
  String titleLoadingSeason(String season) {
    return '$season betöltése…';
  }

  @override
  String get titleSelectEpisodes => 'Epizódok kijelölése';

  @override
  String get titleSelectThis => 'Kijelölés';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString kijelölve';
  }

  @override
  String get titleSelectAll => 'Összes kijelölése';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Mind ($countString)';
  }

  @override
  String get titleSelectSeasons => 'Minden évad';

  @override
  String get titleStopSelecting => 'Kilépés a kijelölésből';

  @override
  String get titleUnwatched => 'Nincs megnézve';

  @override
  String titleSelectNoSeason(String season) {
    return 'Nem sikerült betölteni: $season. Több nem lett kijelölve.';
  }

  @override
  String get titleFiller => 'Filler';

  @override
  String get titleRecap => 'Összefoglaló epizód';

  @override
  String get titleSkipFiller => 'Filler epizódok átugrása';

  @override
  String get titleSkipFillerLine => 'Fillerek és összefoglalók';

  @override
  String get titleCast => 'Szereplők';

  @override
  String titleCastVoice(String name) {
    return 'Hang: $name';
  }

  @override
  String get titleTrailers => 'Előzetesek és extrák';

  @override
  String get titleTrailer => 'Előzetes';

  @override
  String titleTrailerNumber(int number) {
    return '$number. előzetes';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked szolgáltatóból',
      one: '$asked szolgáltatóból',
    );
    return '$_temp0 $having';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Átnézve: $count szolgáltató',
      one: 'Átnézve: $count szolgáltató',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count szolgáltató nem válaszolt',
      one: '$count szolgáltató nem válaszolt',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Keresés a szolgáltatóinál';

  @override
  String get titleMoreLikeThis => 'Hasonló címek';

  @override
  String get nuvioChooseEpisode => 'Epizód kiválasztása';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scraper',
      one: '$count scraper',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'Keresés a kiegészítőkben: S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kiegészítő',
      one: '$count kiegészítő',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count forrás',
      one: '$count forrás',
    );
    return '$_temp0, $others nem menthető';
  }

  @override
  String get titleTorrentsStay =>
      'A torrenteket ezen az eszközön a beépített lejátszó játssza le.';

  @override
  String titleTorrentRefused(String player) {
    return 'A rendszer nem engedte, hogy a SkyStream a másik lejátszó ($player) mögött fusson, ezért ez a beépített lejátszóban nyílt meg.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'Ebben a torrentben több videó van, és $player nem tudja megkérdezni, melyik kell, ezért a beépített lejátszóban nyílt meg.';
  }

  @override
  String get sourcesByHand => 'Kézi keresés';

  @override
  String get sourcesByHandHelp =>
      'Írjon be egy címet vagy TMDB-azonosítót. Csak a Nuvio-scraperek keresnek újra.';

  @override
  String get sourcesByHandField => 'Cím vagy TMDB-azonosító';

  @override
  String get sourcesByHandNeedsKey =>
      'TMDB-kulcs nélkül csak azonosító használható, például tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'Az IMDb-azonosítóhoz TMDB-kulcs kell. A TMDB-azonosító anélkül is működik.';

  @override
  String get sourcesByHandIsFilm =>
      'Ez a webcím egy filmé, ez itt viszont sorozat.';

  @override
  String get sourcesByHandIsSeries =>
      'Ez a webcím egy sorozaté, ez itt viszont film.';

  @override
  String get sourcesByHandFailed =>
      'A TMDB-t nem sikerült lekérdezni. Az azonosító így is működik.';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB-azonosító: $id';
  }

  @override
  String get sourcesByHandReset => 'Alaphelyzet';

  @override
  String sourcesSearchingFor(String title) {
    return 'Keresés: $title';
  }

  @override
  String get titleFindStreams => 'Ugrás a forrásokhoz';

  @override
  String get titleDirectLinks => 'További források';

  @override
  String get titleDirectFromScrapers =>
      'TMDB-azonosító alapján talált források, elöl a legjobb.';

  @override
  String get titleDirectFromAddons => 'A kiegészítőiből, elöl a legjobb.';

  @override
  String get titleDirectFromBoth =>
      'A kiegészítőiből és a scrapereiből, elöl a legjobb.';

  @override
  String get titleStreamsFromAddons => 'Források a bekapcsolt kiegészítőiből';

  @override
  String get titleNoAddonHasIt =>
      'Egyik kiegészítőjében sincs forrás ehhez a címhez.';

  @override
  String get titleNoDirectNotLinked =>
      'Ez az anime nincs társítva a TMDB-vel, ezért nem kereshető több forrás.';

  @override
  String get titleNoDirectNeedsKey =>
      'Az alkalmazásnak nincs TMDB-kulcsa, ezért nem kereshető több forrás.';

  @override
  String get titleNoDirectKeyRefused =>
      'A TMDB elutasította a kulcsot, ezért nem kereshető több forrás.';

  @override
  String get titleNoDirectUnreachable =>
      'A TMDB nem érhető el, ezért nem kereshető több forrás.';

  @override
  String get titleDetailRelease => 'Bemutató';

  @override
  String get titleDetailAwards => 'Díjak';

  @override
  String get titleDetailAddon => 'Kiegészítő';

  @override
  String get titleDetailImdbId => 'IMDb-azonosító';

  @override
  String get titleStatusRumored => 'Híresztelés';

  @override
  String get titleStatusPlanned => 'Tervezett';

  @override
  String get titleStatusInProduction => 'Gyártás alatt';

  @override
  String get titleStatusPostProduction => 'Utómunka';

  @override
  String get titleStatusReleased => 'Megjelent';

  @override
  String get titleStatusReturning => 'Folytatódó sorozat';

  @override
  String get titleStatusEnded => 'Véget ért';

  @override
  String get titleStatusPilot => 'Próbaepizód';

  @override
  String get titleStatusNotReleased => 'Még nem jelent meg';

  @override
  String get titleStatusOnHiatus => 'Szünetel';

  @override
  String titleCreditDirector(String names) {
    return 'Rendező: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Alkotó: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Író: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names és még $count fő',
      one: '$names és még $count fő',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'A letöltés sorban áll';

  @override
  String get downloadIsStarting => 'A letöltés indul';

  @override
  String downloadIsRunning(String percent) {
    return 'Letöltés: $percent';
  }

  @override
  String get downloadIsPaused => 'A letöltés szünetel';

  @override
  String get downloadIsWaiting => 'A letöltés várakozik';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString százalék';
  }

  @override
  String get titleDetailWriter => 'Író';

  @override
  String get titleProduction => 'Gyártók';

  @override
  String titleTagline(String tagline) {
    return '„$tagline”';
  }

  @override
  String get titleSelectSource => 'Forrás kiválasztása';

  @override
  String get titleDownloadChecking => 'Ellenőrzés…';

  @override
  String get titleDownloadSizeUnknown => 'Ismeretlen méret';

  @override
  String get titleDownloadToUsual => 'A Letöltések mappába lesz mentve';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Ide lesz mentve: $folder';
  }

  @override
  String get titleDownloadToApp => 'A SkyStream saját fájljai közé lesz mentve';

  @override
  String get titleDownloadNone => 'Ezek közül egyik forrás sem menthető.';

  @override
  String get titleDownloadBegun => 'A letöltés elindult';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Ezután még $countString epizód, mindegyik egy ehhez hasonló forrásból',
      one: 'Ezután még $countString epizód, egy ehhez hasonló forrásból',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString közül az első';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString epizód letöltése elindult',
      one: '$countString epizód letöltése elindult',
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

    return '$totalString epizódból csak $countString került a letöltések közé.';
  }

  @override
  String get titleDownloadOpenSettings => 'Rendszerbeállítások';

  @override
  String get titleNoEpisodesNotLinked =>
      'Ez az anime nincs társítva a TMDB-vel, ezért az epizódjai nem listázhatók.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'Az alkalmazásnak nincs TMDB-kulcsa, ezért az epizódok nem listázhatók.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'A TMDB elutasította a kulcsot, ezért az epizódok nem listázhatók.';

  @override
  String get titleNoEpisodesUnreachable =>
      'A TMDB nem érhető el, ezért az epizódok nem listázhatók.';

  @override
  String get titleCopyOutOfReach =>
      'A letöltött példány nem érhető el. Csatlakoztatva van a kártya vagy a meghajtó?';

  @override
  String get titleSelectEpisode => 'Epizód kiválasztása';

  @override
  String get playerReasonLinkNotRenewed =>
      'a link lejárt, és nem sikerült megújítani';

  @override
  String get extFilesMissing => 'Hiányoznak a fájljai';

  @override
  String get extFaultEmpty => 'Adjon meg egy webcímet vagy kódot';

  @override
  String get extFaultEmptyAddress => 'Adjon meg egy webcímet';

  @override
  String get extFaultBadAddress => 'Ez nem webcím, és nem is kód';

  @override
  String get extFaultNoAddress => 'Ez nem webcím';

  @override
  String get extFaultUnknownCode =>
      'Nincs ilyen kódú tároló. Ellenőrizze, jól írta-e be.';

  @override
  String get extFaultCodeServiceBusy =>
      'A kódokat ismerő szolgáltatás leterhelt. Próbálja újra egy perc múlva, vagy adja meg a tároló saját webcímét.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Ezen a webcímen egy weboldal van. A kiegészítő saját webcíme egy fájlra mutat, amely gyakran a manifest.json.',
      'other': 'Ezen a webcímen egy weboldal van. A tároló saját webcíme egy fájlra mutat, amelynek a vége gyakran .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Ezen a webcímen van egy fájl, de az nem kiegészítő',
      'other': 'Ezen a webcímen van egy fájl, de az nem tároló',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'A fájlja sérült, és nem olvasható. Csak a tulajdonosa tudja megjavítani.';

  @override
  String get extFaultChangedKind =>
      'Ezen a webcímen már más van, mint korábban. Távolítsa el, majd adja hozzá újra.';

  @override
  String get extFollowAgain =>
      'Ezen a webcímen már csak egy tároló van, nem tárolók listája. Állítsa le a követését, majd adja hozzá újra.';

  @override
  String get extFaultEmptyList => 'Nincs benne semmi telepíthető';

  @override
  String extFaultTooMany(String count) {
    return 'Több minden van benne, mint amennyit ez az alkalmazás be tud olvasni (legfeljebb $count)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host nem található. Ellenőrizze a kapcsolatot és a webcímet.',
      'other':
          'Ez a webcím nem található. Ellenőrizze a webcímet és a kapcsolatot.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Nem sikerült csatlakozni ide: $host. Ellenőrizze a kapcsolatot, vagy próbálja később.',
      'other': 'Nem sikerült csatlakozni. Ellenőrizze a kapcsolatot, vagy próbálja később.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host túl lassan válaszol. Próbálja újra később.',
      'other': 'Túl sokáig tart a válasz. Próbálja újra később.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'A kapcsolat nem biztonságos ezzel: $host. Ellenőrizze az eszköz dátumát és idejét.',
      'other': 'A kapcsolat nem biztonságos. Ellenőrizze az eszköz dátumát és idejét.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Ha Önnél le van tiltva a GitHub, kapcsolja be a GitHub proxy beállítást.';
  }

  @override
  String get extFaultNotFound => 'Ezen a webcímen nincs semmi';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host elutasítja ezt az alkalmazást',
      'other': 'A webhely elutasítja ezt az alkalmazást',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host szünetet kér. Próbálja újra néhány perc múlva.',
      'other': 'A webhely szünetet kér. Próbálja újra néhány perc múlva.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host most hibával küzd (hibakód: $number). Próbálja később.',
      'other':
          'A szervere most hibával küzd (hibakód: $number). Próbálja később.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Túl nagy a betöltéshez (legfeljebb $size)';
  }

  @override
  String get extFaultNoRoom =>
      'A tárolói együtt túl nagyok. Előbb távolítson el egyet.';

  @override
  String get extFaultBadDownload => 'A letöltött fájl sérült';

  @override
  String get extFaultWrongPlugin =>
      'A letöltött bővítmény nem az, amelyik a listán szerepel, ezért nem lett telepítve';

  @override
  String get extFaultNameClash =>
      'Egy telepített bővítmény ugyanezt a mappanevet használja';

  @override
  String get extFaultReservedName =>
      'A neve ehhez az alkalmazáshoz tartozik, ezért nem telepíthető';

  @override
  String get extFaultNoSpace => 'Ezen az eszközön nincs több hely';

  @override
  String get extFaultMemory =>
      'Több memória (RAM) kell hozzá, mint amennyit ez az eszköz adni tud';

  @override
  String get extFaultHung =>
      'Kétszer is lefagyott. Az alkalmazás következő indításakor kap még egy esélyt.';

  @override
  String get extFaultLoadFailed => 'Nem tölthető be';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Nem tölthető be: $words';
  }

  @override
  String get playerPipRowOn =>
      'Az alkalmazásból kilépve is folytatódik a videó egy kis ablakban';

  @override
  String get playerPictureInPicture => 'Kép a képben';

  @override
  String get playerInPictureInPicture => 'Lejátszás kép a képben módban';

  @override
  String get playerBringPictureBack => 'Kép visszahozása';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'Hátravan: $time, összesen $length';
  }

  @override
  String get playerShowTimeLeft => 'Hátralévő idő mutatása';

  @override
  String get playerShowTimePlayed => 'Eltelt idő mutatása';

  @override
  String get playerAutoplayNextTitle => 'Következő epizód lejátszása';

  @override
  String get playerAutoplayNextOn =>
      'Az epizód végén a következő magától elindul';

  @override
  String get playerAutoplayNextOff =>
      'A következő epizód csak felajánlva jelenik meg, nem indul el magától';

  @override
  String get settingsSkipFillerLine =>
      'Átugorja az animék fillereit és összefoglalóit';

  @override
  String get playerBufferLength => 'Puffer hossza';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'Legfeljebb $minutes perc';
  }

  @override
  String get playerBufferLengthNote =>
      'A hosszabb puffer áthidalja az ingadozó kapcsolatot. A memória (RAM) szab határt: minél jobb a kép, annál kevesebb perc fér bele.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'Legfeljebb $minutes perc, HLS-videóknál legfeljebb 2 perc';
  }

  @override
  String get playerDecoder => 'Dekóder';

  @override
  String get playerDecoderAutoLine => 'Ami ehhez az eszközhöz illik';

  @override
  String get playerDecoderDeviceFirst => 'Először az eszköz';

  @override
  String get playerDecoderDeviceFirstLine =>
      'Az alkalmazás dekódolja, amit az eszköz nem tud';

  @override
  String get playerDecoderAppFirst => 'Először az alkalmazás';

  @override
  String get playerDecoderAppFirstLine =>
      'Próbálja ki, ha hibás a kép. Több energiát fogyaszt';

  @override
  String get playerDecoderDeviceOnly => 'Csak az eszköz';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'Amit az eszköz nem tud dekódolni, az nem játszható le';

  @override
  String get playerDecoderAppSound => 'Kép: eszköz, hang: alkalmazás';

  @override
  String get playerDecoderAppSoundLine =>
      'Próbálja ki, ha nincs hang, vagy akadozik';

  @override
  String get playerDecoderDeviceSound => 'Kép: eszköz, hang: először az eszköz';

  @override
  String get playerDecoderDeviceSoundLine =>
      'Az alkalmazás csak azt a hangot dekódolja, amelyet az eszköz nem tud';

  @override
  String get playerDecoderSwitchOn =>
      'A videókat a videokártya dekódolja, és ez energiát takarít meg';

  @override
  String get playerDecoderSwitchOff =>
      'A videókat a processzor dekódolja. Ez segíthet, ha hibás a kép';

  @override
  String get playerNightMode => 'Éjszakai mód';

  @override
  String get playerNightModeLine =>
      'A halk beszéd hangosabb, a hangos jelenetek halkabbak';

  @override
  String get playerNightModeNotHls =>
      'A halk beszéd hangosabb, a hangos jelenetek halkabbak, de a HLS-videókban nem';

  @override
  String get playerPassthrough => 'Hangtovábbítás (passthrough)';

  @override
  String get playerPassthroughAutoLine =>
      'A tévé vagy az erősítő az eredeti hangot kapja (például Dolby), ha le tudja játszani';

  @override
  String get playerPassthroughOffLine =>
      'Ez az eszköz dekódolja a hangot. Próbálja ki, ha nem hall semmit';

  @override
  String get playerPassthroughNightMode => 'Éjszakai módban nincs használatban';

  @override
  String get playerPassthroughAppSound =>
      'Nincs használatban, amíg az alkalmazás dekódolja a hangot';

  @override
  String get playerAdvanced => 'Speciális';

  @override
  String get playerToneMapping => 'Tónusleképezés';

  @override
  String get playerToneMappingNote =>
      'Így jelenik meg a HDR-videó HDR nélküli képernyőn. Próbáljon ki másikat, ha a filmek túl sötétek vagy túl fakók.';

  @override
  String get playerDeinterlace => 'Váltottsoros kép simítása';

  @override
  String get playerDeinterlaceNote =>
      'A tévéfelvételeken mozgáskor látszó finom vonalak eltüntetése.';

  @override
  String get playerBackgroundAudio => 'Lejátszás folytatása a háttérben';

  @override
  String get playerBackgroundAudioLine =>
      'A videó akkor is hallható, ha másik alkalmazást nyit meg, vagy kikapcsolja a képernyőt';

  @override
  String get settingsCrashNotice => 'A SkyStream váratlanul bezárult.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Jelentés: $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Jelentés megosztása';

  @override
  String get settingsCrashNoticeSave => 'Jelentés mentése…';

  @override
  String get settingsResetAlso =>
      'A letöltések, valamint a megtekintéskövetők és a debrid bejelentkezési adatai megmaradnak. A feliratfiókok és a saját API-kulcsok törlődnek az alkalmazásból.';

  @override
  String get settingsResetConfirm => 'Törlés';

  @override
  String get settingsResetClearing => 'Törlés folyamatban…';

  @override
  String get settingsResetDone =>
      'A beállítások, a könyvjelzők és az előzmények törölve.';

  @override
  String get settingsResetRefused =>
      'Nem sikerült a törlés. Semmi sem változott.';

  @override
  String get settingsResetNeedsRoom => 'Lehet, hogy szabad hely kell hozzá.';

  @override
  String get settingsResetPartly => 'Nem sikerült mindent törölni.';

  @override
  String get settingsResetAgain =>
      'Indítsa újra a SkyStreamet, és próbálja újra. Lehet, hogy szabad hely kell hozzá.';

  @override
  String get settingsFactoryStays =>
      'A kész letöltések ezen az eszközön maradnak, de a SkyStream többé nem listázza őket. Amikor kész, a SkyStream bezárul. Nyissa meg újra, és tiszta lappal indulhat.';

  @override
  String get settingsFactorySure => 'Megértettem, hogy ez nem vonható vissza';

  @override
  String get settingsFactoryStopped =>
      'Az alaphelyzetbe állítás leállt. A befejezetlen letöltések elveszhettek, minden más a régi. Szabadítson fel helyet, és próbálja újra.';

  @override
  String get settingsFactoryDownloads =>
      'A befejezetlen letöltéseket nem sikerült törölni.';

  @override
  String get settingsFactoryDownloadsOff =>
      'A letöltések a SkyStream újraindítása után ismét működnek.';

  @override
  String get settingsFactorySignIns =>
      'A bejelentkezési adatait nem sikerült törölni: a rendszer jelszókezelője zárolva van, vagy nem válaszol.';

  @override
  String get settingsFactoryRest => 'A többi törlése';

  @override
  String get settingsFactoryRefused =>
      'Az Android nem engedte, hogy a SkyStream törölje az adatait. Az Android beállításaiban, az alkalmazás oldalán megteheti: Tárhely, majd Adatok törlése.';

  @override
  String get settingsFactoryOpenSettings => 'Android-beállítások';

  @override
  String get settingsFactoryDone =>
      'Kész. Nyissa meg újra a SkyStreamet, és tiszta lappal indulhat.';

  @override
  String get settingsFactoryUnfinished =>
      'A SkyStream még nem tudott mindent törölni. Lehet, hogy egy másik alkalmazás még használ egy fájlt.';

  @override
  String get settingsResetOnly => 'Beállítások visszaállítása';

  @override
  String get settingsResetOnlyLine =>
      'A beállítások visszaállnak az alapértelmezettre, és a velük mentett bejelentkezési adatok törlődnek. Minden más megmarad.';

  @override
  String get settingsSearch => 'Keresés a beállításokban';

  @override
  String get settingsLogs => 'Naplók';

  @override
  String get settingsLogsNote =>
      'Amit az alkalmazás mostanában csinált, elöl a legújabb. A jelentésben is ez van, a legutóbbi összeomlásokkal és az eszköz típusával együtt. Filmcímek, webhelyek és mappanevek lehetnek benne; a jelszavakat és a kulcsokat az alkalmazás kiveszi belőle.';

  @override
  String get settingsLogsEmpty => 'Még nincs naplóbejegyzés.';

  @override
  String get settingsReportSaveAs => 'Mentés…';

  @override
  String get settingsReportSave => 'Jelentés mentése';

  @override
  String get settingsReportSaveLine => 'Szövegfájlként ide: Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Mentve: $file';
  }

  @override
  String get settingsReportFailed => 'Nem sikerült elkészíteni a jelentést.';

  @override
  String get settingsReportNotAllowed =>
      'A SkyStream itt nem írhat fájlokat. Engedélyezze az eszköz beállításaiban.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count licenc',
      one: '$count licenc',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Flutterrel készült';

  @override
  String get settingsLicencesUnread => 'Nem sikerült beolvasni a licenceket.';

  @override
  String get settingsStorage => 'Tárhely és visszaállítás';

  @override
  String get settingsCacheNotCleared =>
      'A gyorsítótár egy részét nem sikerült törölni.';

  @override
  String updateYouHave(String version) {
    return 'Jelenlegi verzió: $version';
  }

  @override
  String get updateWhatsNew => 'Újdonságok';

  @override
  String get updateHide => 'Elrejtés';

  @override
  String get updateHideLine =>
      'A Vissza gomb elrejti ezt. A letöltés folytatódik.';

  @override
  String updateReady(String version) {
    return 'A SkyStream $version telepítésre kész.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Itt telepítheti: $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'A SkyStream még nem telepíthet alkalmazásokat. Engedélyezze, majd próbálja újra.';

  @override
  String get updateNotOpened => 'Nem nyílt meg a telepítő. Próbálja újra.';

  @override
  String get updateGone => 'A letöltött fájl már nincs meg. Töltse le újra.';

  @override
  String get updateStopped => 'A letöltés leállt. Próbálja újra.';

  @override
  String get updateNoNetwork =>
      'A frissítést nem sikerült letölteni: nincs hálózat.';

  @override
  String get updateDamaged => 'A fájl sérülten érkezett. Próbálja újra.';

  @override
  String updateNoRoom(String size) {
    return 'Nincs elég hely: a frissítéshez $size kell.';
  }

  @override
  String get updateNoFile => 'Ebben a kiadásban nincs fájl az Ön eszközéhez.';

  @override
  String get updateOpenPage => 'Oldal megnyitása';

  @override
  String updateUpToDate(String when) {
    return 'Naprakész · ellenőrizve: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'Elérhető a SkyStream $version';
  }

  @override
  String updateComing(String percent) {
    return 'Letöltés alatt · $percent';
  }

  @override
  String get updateReadyLine => 'Telepítésre kész';

  @override
  String get updateChecking => 'Ellenőrzés…';

  @override
  String get updateNeverChecked => 'Még nincs ellenőrizve';

  @override
  String get updateCheckNoNetwork => 'Nem ellenőrizhető: nincs hálózat';

  @override
  String get updateCheckNoAnswer => 'Nem ellenőrizhető: a GitHub nem válaszolt';

  @override
  String get updateCheckTooMany =>
      'Nem ellenőrizhető: túl sok kérés. Próbálja újra később.';

  @override
  String get updateCheckUnread =>
      'Nem ellenőrizhető: a GitHub válasza nem olvasható';

  @override
  String get providersAllOff => 'A szolgáltatói ki vannak kapcsolva';

  @override
  String get providersAllOffBody =>
      'Kapcsoljon be egyet a Bővítmények oldalon.';

  @override
  String get playerKeepRunningChannel => 'Torrentek másik lejátszóban';

  @override
  String get playerKeepRunningTitle => 'A SkyStream tovább fut';

  @override
  String get playerKeepRunningText =>
      'A másik lejátszó innen kapja a videót. A Leállítás ott is megállítja.';

  @override
  String get playerKeepRunningStop => 'Leállítás';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Ez egy $system-kiegészítő. Itt adhatja hozzá: $page.',
      'other': 'Ez egy $system-tároló. Itt adhatja hozzá: $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Ellenőrzés…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$done / $total tároló ellenőrzése…',
      one: '$total tároló ellenőrzése…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count szolgáltató frissítése…',
      one: '$count szolgáltató frissítése…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Offline · a szolgáltatók működnek';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count figyelmet igényel',
      one: '$count figyelmet igényel',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Nem sikerült ellenőrizni: $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tárolót nem sikerült ellenőrizni',
      one: '$count tárolót nem sikerült ellenőrizni',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return '$count frissítve';
  }

  @override
  String get extHubUpToDate => 'Naprakész';

  @override
  String get extHubAutomatic => 'Automatikus frissítés';

  @override
  String get extNotChecked => 'Még nincs ellenőrizve';

  @override
  String extChecked(String when) {
    return 'ellenőrizve: $when';
  }

  @override
  String get extAgoNow => 'az imént';

  @override
  String extAgoMinutes(int count) {
    return '$count perce';
  }

  @override
  String extAgoHours(int count) {
    return '$count órája';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count napja',
      one: '$count napja',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Telepítés…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Frissül erre: $version…';
  }

  @override
  String get extRowUpdating => 'Frissül…';

  @override
  String get extRowRemoving => 'Eltávolítás…';

  @override
  String get extRowLoading => 'Betöltés…';

  @override
  String get extRowInstallFailed => 'Nem sikerült telepíteni';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Nem sikerült a frissítés erre: $version';
  }

  @override
  String get extRowUpdateFailed => 'Nem sikerült frissíteni';

  @override
  String get extRowRemoveFailed => 'Nem sikerült eltávolítani';

  @override
  String extRowUpdatedTo(String version) {
    return 'Frissítve erre: $version';
  }

  @override
  String get extRowUpdated => 'Frissítve';

  @override
  String get extRowRemoved => 'Eltávolítva';

  @override
  String extRowNewer(String version) {
    return 'Új verzió érhető el: $version';
  }

  @override
  String extCheckRunning(String host) {
    return 'Robotellenőrzés: $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return '$host nem érhető el';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host letiltja ezt az alkalmazást';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host másik webhelyre vezet';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host még mindig ellenőrzést kér';
  }

  @override
  String get extCheckOutdated => 'Újabb Android System WebView kell hozzá';

  @override
  String extCheckRefused(String host) {
    return '$host továbbra is elutasítja ezt az alkalmazást';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host újra és újra ellenőrzést kér';
  }

  @override
  String get extInstallCopy => 'Telepítés innen';

  @override
  String extInstallNamed(String name) {
    return '$name telepítése';
  }

  @override
  String extInstallCopyNamed(String name) {
    return '$name telepítése innen';
  }

  @override
  String get extNotInAnyRepository => 'Egyik tárolóban sincs benne';

  @override
  String get extBadgeDown => 'Leállt';

  @override
  String get extBadgeSlow => 'Lassú';

  @override
  String get extBadgeBeta => 'Béta';

  @override
  String get extBadgeNew => 'Új';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString szolgáltató',
      one: '$countString szolgáltató',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString telepítve';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString új';
  }

  @override
  String get extRepoEmpty => 'Nincs benne semmi';

  @override
  String get extRepoFailed => 'Nem sikerült betölteni';

  @override
  String extRepoFrom(String name) {
    return 'Innen: $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString követett tároló',
      one: '$countString követett tároló',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'A tárolókban';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Keresés $countString szolgáltató között',
      one: 'Keresés $countString szolgáltató között',
      zero: 'Szolgáltatók keresése',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Nincs ilyen szolgáltató: „$query”';
  }

  @override
  String get extNothingInstalled =>
      'Még nincs telepítve semmi. Nyisson meg lent egy tárolót a szolgáltatók telepítéséhez.';

  @override
  String get extFirstRunTitle => 'Adjon hozzá egy tárolót a szolgáltatókhoz';

  @override
  String get extFirstRunBody =>
      'A tárolók a telepíthető szolgáltatókat sorolják fel. Illesszen be egy webcímet, vagy írjon be egy kódot.';

  @override
  String get extAddRepository => 'Tároló hozzáadása';

  @override
  String get refreshRepository => 'Újratöltés';

  @override
  String extensionSystemOff(String system) {
    return '$system ki van kapcsolva';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Beállítások · verzió: $version';
  }

  @override
  String get extFormProviders => 'Szolgáltatók';

  @override
  String get extFormNoneOn => 'Egyik szolgáltatója sincs bekapcsolva';

  @override
  String get extFormAddress => 'Webhely címe';

  @override
  String get extFormAddressOwn => 'A bővítmény sajátja';

  @override
  String get extFormAddressOther => 'Másik webcím…';

  @override
  String get extFormNothing => 'Itt nincs mit beállítani.';

  @override
  String get extFormSwitchOn =>
      'Kapcsolja be, hogy az összes beállítását lássa.';

  @override
  String get extFormNotRunning => 'A bővítmény most nem fut';

  @override
  String get extFormReading => 'Beállítások beolvasása…';

  @override
  String extFormMissing(String reason) {
    return 'Néhány beállítása hiányozhat: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Elveti a módosításokat?';

  @override
  String get extFormDiscard => 'Elvetés';

  @override
  String get extFormKeepEditing => 'Szerkesztés folytatása';

  @override
  String get extFormNotSaved =>
      'Nem sikerült menteni. A módosításai megvannak. Próbálja újra.';

  @override
  String get extFormNoRoom =>
      'Nem sikerült menteni: nincs több hely az eszközön. A módosításai megvannak. Szabadítson fel helyet, majd mentse újra.';

  @override
  String get extFormSaved => 'Beállítások mentve';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$all szolgáltatóból $off kikapcsolva',
      one: '$all szolgáltatóból $off kikapcsolva',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'Ez egy másik példányt telepít (verzió: $version) a meglévő helyére ebből a tárolóból: $repoName. A frissítések ezután csak onnan érkeznek.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Amit ebben a bővítményben beállított, a jelszavakkal együtt a meglévő példánynál marad, és visszakapja, ha visszatér hozzá. Az új példány tiszta lappal indul. Csak akkor telepítse, ha megbízik ebben a tárolóban: $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Folytatás innen: $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Folytatás innen: $time, ahol egy másik eszközön abbahagyta';
  }

  @override
  String extInstallFrom(String name) {
    return 'Telepítés innen: $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Frissítések forrása';

  @override
  String get extDetailAlsoIn => 'Itt is megvan';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version ($newer elérhető)';
  }

  @override
  String get extDetailAuthors => 'Készítők';

  @override
  String get extDetailLanguages => 'Nyelvek';

  @override
  String get extDetailTypes => 'Típusok';

  @override
  String get extDetailSize => 'Méret';

  @override
  String get extDetailPackage => 'Csomagazonosító';

  @override
  String get extDetailUnlisted =>
      'Továbbra is működik, de nem kap több frissítést';

  @override
  String extDetailUndo(String name) {
    return 'A visszavonáshoz telepítse újra innen: $name';
  }

  @override
  String extRemoveBody(String name) {
    return 'A bővítmény ($name) könyvjelzői megmaradnak. Amit ebben a bővítményben beállított, a jelszavakkal együtt ezen az eszközön marad, amíg nem törli.';
  }

  @override
  String get extForget => 'Beállításainak törlése';

  @override
  String extForgetTitle(String name) {
    return '$name beállításainak törlése?';
  }

  @override
  String get extForgetBody =>
      'Minden törlődik, amit a bővítmény ezen az eszközön tárolt, a jelszavak is. Ha újra telepíti, tiszta lappal indul.';

  @override
  String extForgotten(String name) {
    return '$name beállításai törölve';
  }

  @override
  String extToastInstalled(String name) {
    return 'Telepítve: $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'Frissítve: $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Nem sikerült telepíteni: $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Nem sikerült frissíteni: $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Nem sikerült eltávolítani: $name';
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
          'Ez eltávolítja a tárolót és a belőle telepített $countString szolgáltatót.',
      one:
          'Ez eltávolítja a tárolót és a belőle telepített $countString szolgáltatót.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Ez eltávolítja a tárolót.';

  @override
  String get extRemoveRepoNothing => 'Semmi sincs telepítve belőle.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString szolgáltató megmarad, és innen kapja a frissítéseit: $name.',
      one:
          '$countString szolgáltató megmarad, és innen kapja a frissítéseit: $name.',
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
      other: '$countString szolgáltató megmarad, de nem kap több frissítést.',
      one: '$countString szolgáltató megmarad, de nem kap több frissítést.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'Az eltávolított bővítmények beállításai a jelszavakkal együtt ezen az eszközön maradnak.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'A gyűjtemény követése is megszűnik: $name.';
  }

  @override
  String get extRemoveRepoChanged => 'Időközben valami megváltozott.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'Ez egy példányt telepít (verzió: $version) ebből a tárolóból: $repoName. A frissítések ezután csak onnan érkeznek.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'Amit az eltávolított példány ezen az eszközön hagyott, a jelszavakkal együtt az övé marad, és az új példány nem tudja elolvasni. Csak akkor telepítse, ha megbízik ebben a tárolóban: $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'A torrenteket a debrid szolgáltatása közvetlen linkké alakítja, és így játszhatók le.';

  @override
  String get debridNotPremium => 'Nem prémium fiók';

  @override
  String debridCodeRefused(String service) {
    return '$service már nem fogadja el a kódot';
  }

  @override
  String get debridCodeUnread => 'A mentett kód most nem olvasható';

  @override
  String get debridStoreUnread => 'A védett tárhely most nem olvasható';

  @override
  String get debridService => 'Szolgáltatás';

  @override
  String get debridCode => 'Kód';

  @override
  String get debridShowCode => 'Kód megjelenítése';

  @override
  String debridCodeFrom(String page) {
    return 'Innen másolhatja ki: $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Adja meg a kódját innen: $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Adja meg a kódját innen: $service. Ha van mentett kód, az most nem olvasható.';
  }

  @override
  String get debridCodeSaved => 'Van mentett kód.';

  @override
  String get debridReplace => 'Csere';

  @override
  String debridCodeWrong(String service) {
    return '$service szerint ez a kód hibás. Másolja ki újra a fiókja oldaláról.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service nem válaszolt időben.';
  }

  @override
  String get debridOffline => 'Úgy tűnik, nincs internetkapcsolat.';

  @override
  String debridTrouble(String service) {
    return '$service most hibával küzd.';
  }

  @override
  String debridTooMany(String service) {
    return '$service túl sok kérést kapott. Várjon egy percet.';
  }

  @override
  String debridBlocked(String service) {
    return '$service elutasítja ezt a hálózatot. Egy VPN vagy az internetszolgáltatója lehet az oka.';
  }

  @override
  String debridLocked(String service) {
    return '$service zárolta ezt a fiókot.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service üzenete: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service olyan választ adott, amelyet a SkyStream nem tud olvasni. Próbálja újra később.';
  }

  @override
  String get debridNotSaved =>
      'A kódot nem sikerült menteni. Megtelt a tárhely?';

  @override
  String get debridNotDeleted =>
      'A kódot nem sikerült törölni. Megtelt a tárhely?';

  @override
  String get debridCodeUnreadNote =>
      'A mentett kód most nem olvasható. Amíg ez így van, a debrid nem működik.';

  @override
  String get debridStoreUnreadNote =>
      'A védett tárhely most nem olvasható. Amíg ez így van, az abban mentett kód nem működik.';

  @override
  String get debridDisconnectBody =>
      'Ez törli a mentett kódot. Az újbóli összekapcsoláshoz ismét meg kell adnia.';

  @override
  String get libraryReasonDebridSignIn => 'Jelentkezzen be a debrid fiókba';

  @override
  String get libraryReasonDebridAccount => 'A debrid most nem fogad többet';

  @override
  String get libraryReasonDebridFetch => 'A debrid nem tudta letölteni';

  @override
  String get libraryDebridFetches => 'A debrid most tölti le';

  @override
  String get libraryNoticeOpen => 'Nyissa meg a SkyStreamet a folytatáshoz.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString letöltés',
      one: '$countString letöltés',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count letöltés kész',
      one: '$count letöltés kész',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count letöltés leállt',
      one: '$count letöltés leállt',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'Várakozás, amíg több memória (RAM) szabadul fel az eszközön';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Összes telepítése ($countString)';
  }

  @override
  String get extAllInstalled => 'Minden telepítve';

  @override
  String get extStop => 'Leállítás';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Telepítés: $atString / $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString sikertelen';
  }

  @override
  String get extInstallStopped => 'Leállítva';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString másik tárolóból származik',
      one: '$countString másik tárolóból származik',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Telepítve innen: $name';
  }

  @override
  String get extStopFollowing => 'Követés leállítása';

  @override
  String extStopFollowingAsk(String name) {
    return '$name követésének leállítása?';
  }

  @override
  String get extStopFollowingBody =>
      'Az általa hozott tárolók a bővítményeikkel együtt megmaradnak. Az újonnan felsoroltakat az alkalmazás már nem adja hozzá.';

  @override
  String get extCollectionBrought => 'Innen származó tárolók';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'További $count felsorolt tároló nincs itt.',
      one: 'További $count felsorolt tároló nincs itt.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone => 'Egyik tárolója sincs itt.';

  @override
  String get extAddHelp =>
      'Illesszen be egy webcímet, vagy írjon be egy kódot.';

  @override
  String get extAddField => 'Tároló webcíme vagy kódja';

  @override
  String get extAddPaste => 'Beillesztés';

  @override
  String get extAddNothingToPaste => 'Nincs beilleszthető szöveg';

  @override
  String get extAddAdd => 'Hozzáadás';

  @override
  String get extAddAdding => 'Hozzáadás…';

  @override
  String extAddReading(int done, int total) {
    return 'Tárolók: $done / $total…';
  }

  @override
  String extAddOpenPage(String page) {
    return '$page megnyitása';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'Hozzáadva: $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'Hozzáadva: $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tároló hozzáadva innen: $name',
      one: '$count tároló hozzáadva innen: $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return '$total tárolóból $count hozzáadva innen: $name';
  }

  @override
  String extAddAlready(String name) {
    return 'Már hozzá van adva · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Beállítások, figyelmet igényel';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Frissítve: $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Frissítve: $first és $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count szolgáltató frissítve',
      one: '$count szolgáltató frissítve',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Új szolgáltató: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Új szolgáltatók: $first és $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count új szolgáltató',
      one: '$count új szolgáltató',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bővítmény frissítve',
      one: '$count bővítmény frissítve',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Új bővítmény: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Új bővítmények: $first és $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count új bővítmény',
      one: '$count új bővítmény',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Nem tudni, melyik tárolóhoz valók a bővítmény beállításai, ezért az új példány elolvashatja őket, a jelszavakat is. Csak akkor telepítse, ha megbízik ebben a tárolóban: $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Amit ebben a bővítményben beállított, a jelszavakkal együtt az innen származó példányhoz tartozott: $repoName. Ezért az új példány megkapja. Csak akkor telepítse, ha megbízik ebben a tárolóban.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Amit ebben a bővítményben beállított, a jelszavakkal együtt az innen származó példány számára van megőrizve: $source. Az új példány nem tudja elolvasni. Csak akkor telepítse, ha megbízik ebben a tárolóban: $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Amit ebben a bővítményben beállított, a jelszavakkal együtt a meglévő példánynál marad. Az új példány visszakapja, amit akkor állított be, amikor még innen származott: $repoName. Csak akkor telepítse, ha megbízik ebben a tárolóban.';
  }

  @override
  String extKeptFrom(String source) {
    return 'A bővítmény ehhez a tárolóhoz való beállításai megvannak: $source. Ez a példány nem tudja elolvasni őket.';
  }

  @override
  String get extKeptOld =>
      'A bővítmény korábbi beállításai megvannak, de nem tudni, melyik tárolóhoz valók. Ez a példány nem tudja elolvasni őket.';

  @override
  String get extKeptUse => 'Használat itt';

  @override
  String extKeptUseFrom(String source) {
    return 'Beállítások használata innen: $source';
  }

  @override
  String get extKeptUseOld => 'Korábbi beállítások használata';

  @override
  String extKeptTitle(String name) {
    return 'Használja itt ezeket a beállításokat ($name)?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return '$name itt lévő példánya ezután elolvashatja, amit ehhez a tárolóhoz állított be, a jelszavakat is: $source. Amit ebben a példányban állított be, törlődik. Csak akkor tegye meg, ha megbízik ebben a tárolóban: $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Nem tudni, melyik tárolóhoz valók ezek a beállítások. $name itt lévő példánya ezután elolvashatja őket, a jelszavakat is, és amit ebben a példányban állított be, törlődik. Csak akkor tegye meg, ha megbízik ebben a tárolóban: $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name már ezeket használja';
  }

  @override
  String get titleChannelDetails => 'Csatorna részletei';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Minőség most: $quality. Túl nagy terhelés ennek az eszköznek: $better.';
  }

  @override
  String get titleDownloadByDebrid => 'A debrid szolgáltatása tölti le';

  @override
  String get titleDownloadAllByDebrid =>
      'Ezeket az epizódokat a debrid szolgáltatása tölti le';

  @override
  String titleDebridRefused(String service) {
    return '$service elutasítja a kódot';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Adja meg újra itt: $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Frissítések mostantól innen: $name';
  }

  @override
  String get extAboutProvider => 'Erről a szolgáltatóról';

  @override
  String extHubPaused(String system) {
    return '$system kikapcsolva · nincs frissítés';
  }

  @override
  String get extNuvioSwitch => 'Nuvio-scraperek';

  @override
  String get extNuvioOn =>
      'Filmekhez és sorozatokhoz keresnek forrásokat a többi bővítménye mellett.';

  @override
  String get extNuvioOff =>
      'Kikapcsolva: egyik scraper sem keres forrást. Semmi sem lett eltávolítva.';

  @override
  String get extLeftForgetOne => 'Beállításainak törlése';

  @override
  String get extLeftForget => 'Beállításaik törlése';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString szolgáltató beállításai megmaradtak',
      one: '$countString szolgáltató beállításai megmaradtak',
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
      other: 'beállítások maradtak ($countString)',
      one: 'beállítások maradtak ($countString)',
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
      other: 'Törli $countString szolgáltató beállításait?',
      one: 'Törli $countString szolgáltató beállításait?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => 'A jelszavak is törlődnek. Ez nem vonható vissza.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString szolgáltató beállításai törölve',
      one: '$countString szolgáltató beállításai törölve',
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
      other: 'Nem sikerült törölni $countString szolgáltató beállításait',
      one: 'Nem sikerült törölni $countString szolgáltató beállításait',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Nincs több törölhető beállítás';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString bővítmény frissítése…',
      one: '$countString bővítmény frissítése…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Offline · a bővítmények működnek';

  @override
  String get extHubAutomaticExtensions => 'Automatikus frissítés';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString bővítmény',
      one: '$countString bővítmény',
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
      other: 'Keresés $countString bővítmény között',
      one: 'Keresés $countString bővítmény között',
      zero: 'Bővítmények keresése',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Nincs ilyen bővítmény: „$query”';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Még nincs telepítve semmi. Nyisson meg lent egy tárolót a bővítmények telepítéséhez.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Adjon hozzá egy tárolót a bővítményekhez';

  @override
  String get extFirstRunExtensionsBody =>
      'A tárolók a telepíthető bővítményeket sorolják fel. Illesszen be egy webcímet, vagy írjon be egy kódot.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Ez eltávolítja a tárolót és a belőle telepített $countString bővítményt.',
      one:
          'Ez eltávolítja a tárolót és a belőle telepített $countString bővítményt.',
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
      other: '$countString bővítmény megmarad, de nem kap több frissítést.',
      one: '$countString bővítmény megmarad, de nem kap több frissítést.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'Erről a bővítményről';

  @override
  String get extAboutScraper => 'Erről a scraperről';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'A bővítmény ($name) könyvjelzői megmaradnak.';
  }

  @override
  String get extAddHelpLink =>
      'Illesszen be egy webcímet vagy egy cloudstreamrepo:// linket, vagy írjon be egy kódot.';

  @override
  String get extAddsRepositories => 'Ez további tárolókat hoz';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names és még $countString';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'Kész az új verzió: $version. Akkor települ, ha $system be van kapcsolva.';
  }

  @override
  String extAddedBy(String name) {
    return 'Hozzáadta: $name';
  }

  @override
  String extOpenSite(String host) {
    return '$host megnyitása';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Támogatás ($countString)';
  }

  @override
  String get extWindowOpening => 'Beállítások megnyitása…';

  @override
  String get extWindowOpeningMessages => 'Üzenetek megnyitása…';

  @override
  String get extWindowNone => 'Már nincs beállítási ablaka';

  @override
  String get extWindowNoMessages => 'Már nincsenek üzenetek';

  @override
  String get extWindowNotOpened => 'Az ablakát nem sikerült megnyitni';

  @override
  String get extWindowApplying => 'Beállítások alkalmazása…';

  @override
  String get extWindowApplied => 'Beállítások alkalmazva';

  @override
  String get extWindowNotApplied => 'Mentve, de most nem töltődik be';

  @override
  String get extWindowStopped => 'Az ablaka leállt';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Ennek az eszköznek kevés a memóriája (RAM), ezért csak egyet használ';

  @override
  String get extFormPassword => 'Van mentett jelszó';

  @override
  String get extFormPasswordShut => 'Van mentett jelszó, de most nem olvasható';

  @override
  String get extFormPasswordLost => 'A mentett jelszó már nem olvasható';

  @override
  String get extFormPasswordReplace => 'Csere';

  @override
  String get extFormPasswordRemove => 'Eltávolítás';

  @override
  String get extFormPasswordGoes => 'Mentéskor törlődik';

  @override
  String get extFormPasswordEmpty =>
      'A mentett jelszó megtartásához hagyja üresen.';

  @override
  String get extFormNoNumber => 'Ez nem szám';

  @override
  String get extFormNotChosen => 'Nincs kiválasztva';

  @override
  String get extFormDefaults => 'Alapértékek használata';

  @override
  String get extFormShut =>
      'A mentett jelszó most nem olvasható, mert az eszköz védett tárhelye nem válaszol. Amíg ez így van, ez a scraper nem fut.';

  @override
  String get extFormLost =>
      'Néhány mentett beállítása már nem olvasható ezen az eszközön. Ez a scraper nem fut, amíg újra meg nem adja és el nem menti őket.';

  @override
  String get extFormKeyShut =>
      'Nem sikerült menteni: az eszköz védett tárhelye nem válaszol. A módosításai megvannak. Próbálja újra, vagy válassza a „Mentés mindenképp” gombot: ekkor a scraperekhez mentett összes többi jelszót újra meg kell adnia.';

  @override
  String get extFormUnread =>
      'A mentett beállításai most nem olvashatók. Megmaradnak.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. A mentett beállításai megmaradnak.';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scraper',
      one: '$countString scraper',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString bekapcsolva';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString eltávolítva';
  }

  @override
  String get extNotCheckedNow => 'nincs ellenőrizve';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Keresés $countString scraper között',
      one: 'Keresés $countString scraper között',
      zero: 'Scraperek keresése',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Nincs ilyen scraper: „$query”';
  }

  @override
  String get extNothingOn =>
      'Egy scraper sincs bekapcsolva. Nyisson meg lent egy tárolót, és kapcsoljon be néhányat.';

  @override
  String get extFirstRunScrapersTitle =>
      'Adjon hozzá egy tárolót a scraperekhez';

  @override
  String get extFirstRunScrapersBody =>
      'A tárolók a bekapcsolható scrapereket sorolják fel. Illessze be egy tároló webcímét.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scraper frissítése…',
      one: '$countString scraper frissítése…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Offline · a scraperek maradnak';

  @override
  String get extHubAutomaticScrapers => 'Automatikus frissítés';

  @override
  String get extTest => 'Tesztelés';

  @override
  String get extTesting => 'Tesztelés…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString forrás',
      one: '$countString forrás',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'legfeljebb ${height}p';
  }

  @override
  String get extTestNone => 'Nincs forrás a tesztcímhez';

  @override
  String get extTestNoneWhy =>
      'Egy kis vagy helyi webhely scraperénél lehet, hogy egyszerűen nincs meg';

  @override
  String get extTestFailed => 'A teszt nem sikerült';

  @override
  String extTestFailedWhy(String reason) {
    return 'A teszt nem sikerült: $reason';
  }

  @override
  String get extPasswordMissing => 'Hiányzik a jelszava';

  @override
  String get extPasswordMissingWhy =>
      'Ez az eszköz nem tudja elolvasni a mentett jelszót. Adja meg újra a scraper beállításaiban.';

  @override
  String extLeftOut(String name) {
    return 'Nem futhat együtt ezzel: $name';
  }

  @override
  String get extLeftOutWhy =>
      'A kettő közül csak az egyik lehet bekapcsolva. Ha ezt használná, a másikat ki kell kapcsolni';

  @override
  String get extBadgeOffByDefault => 'Alapból kikapcsolva';

  @override
  String get extBadgeLimited => 'Korlátozott';

  @override
  String get extBadgeNotHere => 'Nem erre az eszközre';

  @override
  String get extMarkOffByDefault =>
      'A készítője kikapcsolva hagyja, amíg Ön be nem kapcsolja';

  @override
  String get extMarkLimited => 'A készítője szerint ez kevés forrást talál';

  @override
  String get extMarkNotHere =>
      'A készítője másfajta eszközökhöz szánta, ezért itt nem kapcsolható be';

  @override
  String get extDetailFormats => 'Formátumok';

  @override
  String get extTurnAllOn => 'Összes bekapcsolása';

  @override
  String get extTurnAllOff => 'Összes kikapcsolása';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scraper bekapcsolva',
      one: '$countString scraper bekapcsolva',
      zero: 'Már mind be volt kapcsolva',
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
      other: '$countString scraper kikapcsolva',
      one: '$countString scraper kikapcsolva',
      zero: 'Már mind ki volt kapcsolva',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'A tároló scraperei törlődnek erről az eszközről, a beállításaikkal és a jelszavaikkal együtt. Azok a beállítások megmaradnak, amelyeket egy másik tároló scrapere is használ.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ennek a tárolónak $countString scrapere van bekapcsolva.',
      one: 'Ennek a tárolónak $countString scrapere van bekapcsolva.',
      zero: 'Ennek a tárolónak egyik scrapere sincs bekapcsolva.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Illessze be egy Nuvio-tároló manifestjének webcímét.';

  @override
  String get extAddFieldAddress => 'Tároló webcíme';

  @override
  String get libraryFolderLost =>
      'A SkyStream saját fájljai közé lesz mentve. Az alkalmazás már nem tudja használni a korábbi letöltési mappáját.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Nem sikerült áthozni a beállításokat.',
      'secrets': 'Nem sikerült áthozni a bejelentkezési adatokat.',
      'history': 'Nem sikerült áthozni a megtekintési előzményeket.',
      'library': 'Nem sikerült áthozni a könyvjelzőket.',
      'downloads': 'Nem sikerült áthozni a letöltéseket.',
      'extensionData': 'Nem sikerült áthozni a bővítmények mentett adatait.',
      'extensions': 'Nem sikerült áthozni a bővítményeket.',
      'other': 'Nem sikerült áthozni a könyvtár egy részét.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Próbálja újra, vagy hagyja ki ezt a részt. Ezen az eszközön megmarad.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'A beállításoknál állt le.',
      'secrets': 'A bejelentkezési adatoknál állt le.',
      'history': 'A megtekintési előzményeknél állt le.',
      'library': 'A könyvjelzőknél állt le.',
      'downloads': 'A letöltéseknél állt le.',
      'extensionData': 'A bővítmények mentett adatainál állt le.',
      'extensions': 'A bővítményeknél állt le.',
      'other': 'A könyvtár egy részénél állt le.',
    });
    return '$_temp0 Próbálja újra, vagy hagyja ki ezt a részt. Ezen az eszközön megmarad.';
  }

  @override
  String get migrationStoppedAgain =>
      'Próbálja újra, vagy hagyja ki a többit. Ezen az eszközön megmarad.';

  @override
  String get migrationNoRoom => 'Ezen az eszközön nincs több hely.';

  @override
  String get migrationNoRoomHint =>
      'Szabadítson fel helyet, majd próbálja újra. Vagy nyissa meg most a SkyStreamet: a következő indításkor újra próbálkozik.';

  @override
  String get migrationNoRoomOnly =>
      'Szabadítson fel helyet, majd próbálja újra.';

  @override
  String get migrationNotRead => 'A könyvtár frissítése nem fejeződött be.';

  @override
  String get migrationNotReadHint =>
      'Próbálja újra. Vagy nyissa meg most a SkyStreamet: a következő indításkor újra próbálkozik.';

  @override
  String get migrationTryAgain => 'Újra';

  @override
  String get migrationContinue => 'Rész kihagyása';

  @override
  String get migrationContinueRest => 'Többi kihagyása';

  @override
  String get migrationNotNow => 'Most nem';

  @override
  String get importNewsTitle => 'Nem minden jött át a régi verzióból';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Beállítások',
      'secrets': 'Bejelentkezési adatok',
      'history': 'Megtekintési előzmények',
      'library': 'Könyvjelzők',
      'downloads': 'Letöltések',
      'extensionData': 'A bővítmények mentett adatai',
      'extensions': 'Bővítmények',
      'other': 'A könyvtár egy része',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'A régi verzió adatai még ezen az eszközön vannak. Próbálja újra most, vagy később itt: $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bővítményt újra kell telepíteni',
      one: '$count bővítményt újra kell telepíteni',
    );
    return '$_temp0 itt: $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Ha korábban be volt jelentkezve egy megtekintéskövetőbe, jelentkezzen be újra itt: $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'A bővítményeinek nincs Kezdőlapra való oldala. Keressen címeket a Felfedezés vagy a Keresés oldalon.';

  @override
  String get extAddonsTitle => 'Saját kiegészítők';

  @override
  String get extAddonsOrder =>
      'Az alkalmazás ebben a sorrendben kérdezi le őket. Egy cím részletei az elsőtől származnak, amelyiknél megvannak.';

  @override
  String get extAddonsNone =>
      'Még nincsenek kiegészítők. Adjon hozzá egyet a webcímével, vagy válasszon lent.';

  @override
  String get extAddonLink => 'Kiegészítő linkje';

  @override
  String get extAddonHelp =>
      'Illessze be egy kiegészítő webcímét vagy stremio:// linkjét. Ha a webhelyén állította be, másolja ki az Install gomb mögötti linket.';

  @override
  String get extAddonCatalogs => 'Katalógusok';

  @override
  String extAddonAnswered(String when) {
    return 'Válaszolt: $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Nem válaszolt ($when): $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Nincs beállítva';

  @override
  String get extAddonOffHelps =>
      'Kikapcsolva. Más kiegészítőknek továbbra is ad részleteket és keresést.';

  @override
  String get extAddonSetUp => 'Beállítás';

  @override
  String extAddonSetUpNamed(String name) {
    return '$name beállítása';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Állítsa be telefonon vagy számítógépen itt: $host, majd adja hozzá a kapott linket.';
  }

  @override
  String get extAddonConfigure => 'Beállítás böngészőben';

  @override
  String get extAddonAgain => 'Hozzáadás újra';

  @override
  String extAddonAgainNamed(String name) {
    return '$name hozzáadása újra';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Prioritás: $place / $count';
  }

  @override
  String get extAddonMoveUp => 'Feljebb';

  @override
  String get extAddonMoveDown => 'Lejjebb';

  @override
  String get extAddonCheck => 'Kiegészítő ellenőrzése';

  @override
  String get extAddonHelps => 'Más kiegészítők segítése';

  @override
  String get extAddonHelpsLine =>
      'Részleteket és keresést ad, ahol más kiegészítők nem. Nélküle néhány cím nem nyílik meg.';

  @override
  String get extAddonRemoveBody =>
      'A kiegészítő katalógusai és forrásai eltűnnek. Az innen származó könyvjelzők megmaradnak, és megnyílnak, ha a címek egy másik kiegészítőben is megvannak.';

  @override
  String get extAddonRemoveHelps =>
      'Más kiegészítőknek továbbra is ad részleteket és keresést.';

  @override
  String extAddonReplaced(String name) {
    return 'Frissítve: $name. Az új beállítás felváltotta a régit.';
  }

  @override
  String get extAddonServer => 'Szerver';

  @override
  String get extAddonGives => 'Amit nyújt';

  @override
  String get extAddonAbout => 'Erről a kiegészítőről';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Keresés $count kiegészítő között',
      one: 'Keresés $count kiegészítő között',
      zero: 'Kiegészítő keresése',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Nincs ilyen kiegészítő: „$query”';
  }

  @override
  String get extAboutCinemeta =>
      'A Stremio saját film- és sorozatlistái, részletekkel';

  @override
  String get extAboutOpenSubtitles => 'Feliratok sok nyelven';

  @override
  String get extDiscoverTitle => 'Kínálat';

  @override
  String extDiscoverFailed(String reason) {
    return 'A kínálat nem töltődött be: $reason';
  }

  @override
  String get extDiscoverEmpty => 'A Stremio listája most üres.';

  @override
  String get extDiscoverOffline =>
      'Nincs internetkapcsolat. Próbálja újra, amikor már van.';

  @override
  String get extDiscoverUnread =>
      'Nem sikerült beolvasni a Stremio listáját. Próbálja újra később.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$done / $total kiegészítő ellenőrzése…',
      one: '$total kiegészítő ellenőrzése…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Offline · kapcsolat szükséges';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kiegészítőt nem sikerült ellenőrizni',
      one: '$count kiegészítőt nem sikerült ellenőrizni',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Automatikus frissítés';

  @override
  String get extUpdateWebView => 'WebView frissítése';

  @override
  String get libraryAllDownloads => 'Összes letöltés';

  @override
  String extHomeShows(String name) {
    return 'A Kezdőlapon most $name látható';
  }

  @override
  String get extAddonOnExplore =>
      'A kiegészítő katalógusai a Felfedezés oldalon vannak';

  @override
  String get extensionPageAsks => 'Egy weboldal';

  @override
  String get extListInstalled => 'Minden, ami telepítve van';

  @override
  String get extReposInUse => 'Használatban';

  @override
  String get extReposMore => 'A többi tároló';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Keresés $countString tároló között',
      one: 'Keresés $countString tároló között',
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

    return '$totalString közül $countString telepítve';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$totalString közül $countString bekapcsolva';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service nem fogadja el a kulcsát. Adja meg újra itt: $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service nem fogadja el a nevét vagy a jelszavát. Adja meg újra itt: $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Követett listák';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Minőség most: $quality. A kapcsolat túl lassú ehhez: $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Forrás most: $source. Túl lassan töltődött: $before.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Ez a forrás túl lassan töltődik. Másik: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Lejátszás itt: $name';
  }

  @override
  String playOnSent(String name) {
    return 'Elküldve ide: $name';
  }

  @override
  String playOnNotReached(String name) {
    return 'Az eszköz ($name) nem válaszol. Nyissa meg rajta a SkyStreamet; a két eszköznek ugyanazon a Wi-Fi-n kell lennie.';
  }

  @override
  String playOnRefused(String name) {
    return 'Az eszköz ($name) nem tudta megnyitni ezt a címet.';
  }

  @override
  String get phoneRemote => 'Telefon távirányítóként';

  @override
  String get phoneRemoteLineHere =>
      'A SkyStream irányítása ezen az eszközön telefonnal';

  @override
  String get phoneRemoteLinePhone =>
      'A SkyStream irányítása a tévén vagy a számítógépen';

  @override
  String get remoteAllow => 'A telefonok irányíthatják a SkyStreamet';

  @override
  String get remoteAllowLine => 'Az otthoni hálózaton, internet nélkül';

  @override
  String get remoteStepNetwork =>
      'Csatlakoztassa a telefont ugyanahhoz az otthoni hálózathoz.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'A telefonon nyissa meg a SkyStreamet, majd ezt: $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Válassza ki ott ezt az eszközt: $name, és írja be ezt a kódot:';
  }

  @override
  String get remoteScan => 'Vagy olvassa be ezt a kódot a telefon kamerájával.';

  @override
  String get remoteQrCode => 'QR-kód a telefon összekapcsolásához';

  @override
  String remoteAddressHere(String address) {
    return 'A telefon nem találja ezt az eszközt? Írja be a telefonon ezt a hálózati címet: $address';
  }

  @override
  String get remoteCodeSpent => 'Túl sok hibás kód érkezett.';

  @override
  String get remotePhones => 'Telefonok';

  @override
  String get remotePhoneUnnamed => 'Telefon';

  @override
  String get remoteForgetPhone =>
      'A telefon nem irányíthatja a SkyStreamet ezen az eszközön, amíg újra össze nem kapcsolja őket.';

  @override
  String get remoteForgetDevice =>
      'Ez a telefon nem irányíthatja a másik eszközt, amíg újra össze nem kapcsolja őket.';

  @override
  String get remoteNotSeen =>
      'A telefonok maguktól nem találják meg ezt az eszközt. Írja be a hálózati címét a telefonon.';

  @override
  String get remoteNotAllowed =>
      'A SkyStream nem kereshet eszközöket a hálózatán. Engedélyezze ezt az eszköz beállításaiban, a „Helyi hálózat” résznél.';

  @override
  String get remoteNotOpened =>
      'Nem sikerült bekapcsolni a telefonnal való irányítást.';

  @override
  String get remoteNoNetwork => 'Ez az eszköz nincs otthoni hálózaton.';

  @override
  String get remoteWindows =>
      'Egy telefon sem tud kapcsolódni? Állítsa ezt a hálózatot magánhálózatra a Windowsban. Ha ez nem elég, egy rendszergazdának engedélyeznie kell a SkyStreamet a tűzfalban.';

  @override
  String get remoteYourDevices => 'Az Ön eszközei';

  @override
  String get remoteNearby => 'Ezen a hálózaton';

  @override
  String get remoteLooking => 'Tévék és számítógépek keresése…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'A tévén vagy a számítógépen nyissa meg a SkyStreamet, majd ezt: $settings › $page, és kapcsolja be. A két eszköznek ugyanazon a Wi-Fi-n kell lennie. Az eszközöket elkülönítő hálózatokon, például szállodákban, nem működik.';
  }

  @override
  String get remoteTypeAddress => 'Hálózati cím beírása';

  @override
  String get remoteTypeAddressLine =>
      'A tévén vagy a számítógépen látható, a kód alatt';

  @override
  String get remoteAddress => 'Hálózati cím';

  @override
  String get remoteAddressWrong => 'Ez nem otthoni hálózati cím';

  @override
  String get remoteNobodyThere =>
      'A SkyStream nem válaszol ezen a hálózati címen';

  @override
  String remoteCodeHelp(String name) {
    return 'Írja be az eszközön ($name) látható hat számjegyet.';
  }

  @override
  String get remoteConnect => 'Összekapcsolás';

  @override
  String remoteInvite(String name) {
    return 'Összekapcsolja ezt a telefont ezzel az eszközzel: $name?';
  }

  @override
  String get remoteInviteBody =>
      'Ezután a telefon irányíthatja ott a SkyStreamet.';

  @override
  String remoteInviteKnown(String name) {
    return 'Már össze van kapcsolva: $name. Csak akkor kapcsolja össze újra, ha épp most olvasta be a képernyőjén látható kódot.';
  }

  @override
  String get remoteWrongCode =>
      'Ez a kód hibás. Nézze meg a képernyőn, és írja be újra.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return 'Az eszköz ($name) most nem mutat kódot. Nyissa meg rajta ezt: $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return 'Az eszköz ($name) épp egy másik telefonnal kapcsolódik össze. Próbálja újra kicsit később.';
  }

  @override
  String remoteForgotten(String name) {
    return 'Az eszköz ($name) már nem ismeri ezt a telefont. Kapcsolja össze őket újra.';
  }

  @override
  String remoteVersions(String name) {
    return 'Frissítse a SkyStreamet ezen a telefonon és a másik eszközön ($name).';
  }

  @override
  String remoteConnecting(String name) {
    return 'Kapcsolódás ehhez: $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Lejátszás alatt itt: $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Keresés: $title…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'Egyik bővítményében sincs meg: $title.';
  }

  @override
  String get remoteButtons => 'Gombok';

  @override
  String get remoteKeyboard => 'Billentyűzet';

  @override
  String remoteTypeOn(String name) {
    return 'Írás ide: $name';
  }

  @override
  String get remoteTypeHidden => 'Az ott már beírt szöveg itt nem látható.';

  @override
  String get remoteUp => 'Fel';

  @override
  String get remoteDown => 'Le';

  @override
  String get profiles => 'Profilok';

  @override
  String get profilesLine => 'Mindenkinek saját előzmények és könyvjelzők';

  @override
  String get profilesNote =>
      'Minden profilnak saját előzményei, könyvjelzői és megtekintéskövető-fiókjai vannak.';

  @override
  String get profilesSwitch =>
      'A váltáshoz nyomja meg a Kezdőlap tetején lévő képet.';

  @override
  String get profileSwitch => 'Profilváltás';

  @override
  String get profileWho => 'Ki nézi?';

  @override
  String get profileAdd => 'Profil hozzáadása';

  @override
  String get profilesEdit => 'Profilok módosítása';

  @override
  String get profileEdit => 'Profil módosítása';

  @override
  String get profileFirst => '1. profil';

  @override
  String profileLocked(String name) {
    return '$name, PIN-kódot kér';
  }

  @override
  String get profileName => 'Név';

  @override
  String get profileNameNeeded => 'Írjon be egy nevet';

  @override
  String profileNameLong(int count) {
    return 'Legfeljebb $count karakter';
  }

  @override
  String profilesFull(int count) {
    return 'Ezen az eszközön legfeljebb $count profil lehet';
  }

  @override
  String get profilePin => 'PIN-kód';

  @override
  String get profilePinAsked => 'A profil megnyitásakor kell beírni';

  @override
  String get profilePinChange => 'PIN-kód módosítása';

  @override
  String profilePinOf(String name) {
    return 'PIN-kód ehhez a profilhoz: $name';
  }

  @override
  String get profilePinChoose => 'Válasszon PIN-kódot';

  @override
  String get profilePinAgain => 'Írja be még egyszer';

  @override
  String get profilePinDiffers => 'A két PIN-kód nem egyezik. Válasszon újra.';

  @override
  String get profilePinNote => 'Négy számjegy';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hibás PIN-kód. Még $count próbálkozás maradt',
      one: 'Hibás PIN-kód. Még $count próbálkozás maradt',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Túl sok hibás PIN-kód. Ennyi idő múlva próbálhatja újra: $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$all számjegyből $count';
  }

  @override
  String get profilePinDelete => 'Utolsó számjegy törlése';

  @override
  String get profilePinForgot => 'Elfelejtett PIN-kód?';

  @override
  String profileForgetTitle(String name) {
    return 'Eltávolítja erről az eszközről ezt a profilt: $name?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Kiüríti ezen az eszközön ezt a profilt: $name?';
  }

  @override
  String get profileForgetBody =>
      'Az elfelejtett PIN-kódot nem lehet megjeleníteni vagy kihagyni. Ez a művelet törli erről az eszközről a profil előzményeit, könyvjelzőit, „Megnézve” jelöléseit és megtekintéskövetőinek bejelentkezési adatait.';

  @override
  String get profileForget => 'Eltávolítás';

  @override
  String get profileEmpty => 'Kiürítés';

  @override
  String get profileDelete => 'Profil törlése';

  @override
  String profileDeleteTitle(String name) {
    return 'Törli ezt a profilt: $name?';
  }

  @override
  String get profilesResetOthers =>
      'Az eszközön lévő többi profil törlődik, mindennel együtt, ami bennük van.';

  @override
  String get profileDeleteBody =>
      'Ez a művelet törli a profil előzményeit, könyvjelzőit, „Megnézve” jelöléseit és megtekintéskövetőinek bejelentkezési adatait, a többi eszközén is, ha szinkronizálva vannak.';

  @override
  String get profileKeptApart => 'Külön tárolva';

  @override
  String get profileOwnHistory =>
      'Előzmények, könyvjelzők, „Megnézve” jelölések';

  @override
  String get profileOwnHistoryNote => 'Minden profilnak sajátja van';

  @override
  String get profileOwnTrackers => 'Megtekintéskövető-fiókok';

  @override
  String get profileShared =>
      'A bővítményeken, a letöltéseken és az alkalmazás beállításain mindenki osztozik ezen az eszközön.';

  @override
  String get profilePinIsALock =>
      'A PIN-kód megakadályozza, hogy mások megnyissák a profilt. Semmit sem titkosít.';

  @override
  String get profileFaceSmile => 'Mosoly';

  @override
  String get profileFaceLaugh => 'Nevetés';

  @override
  String get profileFaceShades => 'Napszemüveg';

  @override
  String get profileFaceSurprise => 'Meglepődés';

  @override
  String get profileFaceSquint => 'Összeszorított szem';

  @override
  String get profileFaceWink => 'Kacsintás';

  @override
  String get profileFaceSleep => 'Alvás';

  @override
  String get profileFaceTongue => 'Kinyújtott nyelv';

  @override
  String get backupAndSync => 'Biztonsági mentés és szinkronizálás';

  @override
  String get backupAndSyncLine =>
      'Mentse fájlba az adatait, vagy állítsa vissza őket';

  @override
  String get backupAndSyncLineBoth =>
      'Az adatai az összes eszközén vagy egy fájlban';

  @override
  String get backup => 'Biztonsági mentés';

  @override
  String get backupSave => 'Új biztonsági mentés';

  @override
  String get backupSaveLine =>
      'Előzmények, könyvjelzők, bővítmények és beállítások egy fájlban';

  @override
  String get backupRestoreFrom => 'Visszaállítás fájlból';

  @override
  String get backupRestoreFromLine => 'Előbb megmutatja, mi van benne';

  @override
  String get backupUndo => 'Az utolsó visszaállítás visszavonása';

  @override
  String get backupUndoLine => 'A SkyStream bezárásáig lehetséges';

  @override
  String get backupProtect => 'Védelem jelszóval';

  @override
  String get backupOpenNote =>
      'A fájlt bárki elolvashatja, akinél megvan. Ezért a bejelentkezési adatai, az API-kulcsai, a kiegészítők webcímei és a bővítmények tárolt adatai kimaradnak belőle.';

  @override
  String get backupSealedNote =>
      'Minden belekerül a fájlba, a bejelentkezési adatai is. Jelszó nélkül senki sem tudja megnyitni. Az elfelejtett jelszót nem lehet pótolni.';

  @override
  String get backupPasswordAgain => 'Jelszó még egyszer';

  @override
  String backupPasswordShort(int count) {
    return 'Legalább $count karakter';
  }

  @override
  String get backupPasswordDiffers => 'A két jelszó nem egyezik';

  @override
  String get backupNobody => 'Jelöljön ki egy profilt';

  @override
  String get backupSaveShort =>
      'Egy bejelentkezési adatot vagy kulcsot nem sikerült beolvasni, ezért hiányzik a fájlból.';

  @override
  String get backupSaved => 'A biztonsági mentés elkészült';

  @override
  String get backupSaveFailed => 'A biztonsági mentés nem sikerült';

  @override
  String backupNoneFound(String folder) {
    return 'A SkyStream nem lát biztonsági mentést ebben a mappában: $folder';
  }

  @override
  String get backupOtherFile => 'Másik fájl kiválasztása';

  @override
  String get backupNoWindow => 'Ezen az eszközön nincs fájlválasztó ablak.';

  @override
  String get backupNotOne => 'Ez a fájl nem a SkyStream biztonsági mentése.';

  @override
  String get backupNewer =>
      'Ez a biztonsági mentés egy újabb SkyStreamből származik. Előbb frissítse az alkalmazást.';

  @override
  String get backupDamaged => 'Ez a biztonsági mentés sérült vagy hiányos.';

  @override
  String get backupTooLarge => 'Ez túl nagy egy biztonsági mentéshez.';

  @override
  String get backupOpenHelp =>
      'Ez a biztonsági mentés védett. Írja be a mentéskor megadott jelszót.';

  @override
  String get backupOpen => 'Biztonsági mentés megnyitása';

  @override
  String get backupWrongPassword => 'Nem ez a biztonsági mentés jelszava';

  @override
  String get backupRestore => 'Visszaállítás';

  @override
  String backupFrom(String system, String date) {
    return 'A SkyStream biztonsági mentése ($system, $date)';
  }

  @override
  String backupFromDate(String date) {
    return 'A SkyStream biztonsági mentése ($date)';
  }

  @override
  String get backupTrust =>
      'Csak saját vagy megbízható biztonsági mentést állítson vissza.';

  @override
  String get backupHistory => 'Előzmények és „Megnézve” jelölések';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cím',
      one: '$count cím',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count epizód',
      one: '$count epizód',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tároló',
      one: '$count tároló',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Lejátszó, feliratok, hálózat és egyebek';

  @override
  String get backupAccountsHold =>
      'Bejelentkezési adatok, jelszavak és API-kulcsok';

  @override
  String get backupAccountsNone => 'Csak jelszavas biztonsági mentésben';

  @override
  String get backupNone => 'Ebben a biztonsági mentésben nincs';

  @override
  String get backupHere => 'Az eszköz jelenlegi adatai';

  @override
  String get backupKeep => 'Megtartás és bővítés';

  @override
  String get backupKeepNote =>
      'Minden megmarad, ami itt van. Ha valami mindkét helyen megvan, az újabb számít.';

  @override
  String get backupReplace => 'Csere';

  @override
  String get backupNotWhole =>
      'A fájl egy része hiányzik vagy nem olvasható. Ezért csak hozzáadni lehet az itteni adatokhoz, és semmi sem cserélődik le.';

  @override
  String get backupReplaceNote =>
      'Amit kijelöl, olyan lesz, mint a biztonsági mentésben. Ami a biztonsági mentésben nincs meg, az törlődik erről az eszközről.';

  @override
  String get backupReplaceTitle => 'Lecseréli az itteni adatokat?';

  @override
  String get backupCanUndo => 'Ezt a SkyStream bezárásáig visszavonhatja.';

  @override
  String get backupRestored => 'Biztonsági mentés visszaállítva';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bejegyzés hozzáadva',
      one: '$count bejegyzés hozzáadva',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bejegyzés módosítva',
      one: '$count bejegyzés módosítva',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bejegyzés törölve',
      one: '$count bejegyzés törölve',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Már minden megvolt itt.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bejegyzést nem sikerült beolvasni.',
      one: '$count bejegyzést nem sikerült beolvasni.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Ezeket a tárolókat és kiegészítőket Önnek kell újra hozzáadnia, mert a webcímük nincs a fájlban: $names';
  }

  @override
  String get backupStartsAnew =>
      'A SkyStream most újraindul, hogy a bejelentkezési adatok érvénybe lépjenek.';

  @override
  String get backupRestoreFailed =>
      'Nem sikerült mindent visszaállítani. Próbálja újra, vagy vonja vissza itt: „Biztonsági mentés és szinkronizálás”.';

  @override
  String get backupUndoTitle => 'Visszavonja az utolsó visszaállítást?';

  @override
  String get backupUndoBody =>
      'Amit a biztonsági mentés hozzáadott vagy módosított, visszaáll a korábbi állapotába. Amit Ön azóta módosított, megmarad. A telepített bővítmények is megmaradnak.';

  @override
  String get backupUndoKeepsAccounts =>
      'A bejelentkezési adatai úgy maradnak, ahogy most vannak, mert a visszaállítás előtt nem sikerült mindet beolvasni.';

  @override
  String get backupUndone => 'Visszaállítás visszavonva';

  @override
  String get collections => 'Gyűjtemények';

  @override
  String get collectionsAllBookmarks => 'Összes könyvjelző';

  @override
  String get collectionNew => 'Új gyűjtemény';

  @override
  String get collectionAdd => 'Hozzáadás gyűjteményhez';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cím',
      one: '$count cím',
      zero: 'Még nincs cím',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Név';

  @override
  String collectionNameFault(int count) {
    return 'Adjon meg egy legfeljebb $count karakteres nevet.';
  }

  @override
  String get collectionRename => 'Átnevezés';

  @override
  String get collectionChangeOrder => 'Sorrend módosítása';

  @override
  String get collectionOrderByRemote =>
      'Az OK gombbal fogjon meg egy címet, a nyilakkal mozgassa, majd nyomja meg újra az OK gombot.';

  @override
  String get fieldPressOk => 'Íráshoz nyomja meg az OK gombot';

  @override
  String get collectionOrderByHand => 'Húzza a címeket a kívánt sorrendbe.';

  @override
  String collectionPlace(int number, int count) {
    return '$number / $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Törli ezt a gyűjteményt: „$name”?';
  }

  @override
  String get collectionDeleteKeeps =>
      'A benne lévő címek a könyvjelzők között maradnak.';

  @override
  String get collectionTakeOut => 'Eltávolítás ebből a gyűjteményből';

  @override
  String collectionAdded(String name) {
    return 'Hozzáadva ehhez: „$name”';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Eltávolítva innen: „$name”';
  }

  @override
  String get collectionEmpty =>
      'Cím hozzáadásához válassza a menüjében a „Hozzáadás gyűjteményhez” lehetőséget.';

  @override
  String get sync => 'Szinkronizálás';

  @override
  String get syncLine =>
      'Előzmények, könyvjelzők, „Megnézve” jelölések, bővítmények és beállítások. Minden titkosítva hagyja el ezt az eszközt.';

  @override
  String get syncLater =>
      'A kiszolgáló most nem érhető el. Az alkalmazás magától újra próbálkozik.';

  @override
  String get syncWaiting =>
      'Összekapcsolva. Nyissa meg a SkyStreamet a másik eszközén is, hogy az ott lévő adatok ide kerülhessenek.';

  @override
  String get syncGone =>
      'A szinkronizálás véget ért: egy másik eszközön leállították, vagy ezt az eszközt sokáig nem használták. Ami itt van, megmarad. A folytatáshoz kapcsolja be újra a szinkronizálást, vagy írjon be egy kódot.';

  @override
  String get syncTooOld =>
      'Egy másik eszközön újabb SkyStream van. A szinkronizálás folytatásához frissítse az alkalmazást ezen az eszközön is.';

  @override
  String get syncStuck =>
      'A szinkronizálás nem folytatható: az eszköz jelszókezelője zárolva van, vagy nincs több hely. Az alkalmazás magától újra próbálkozik.';

  @override
  String get syncHeld =>
      'A szinkronizálás szünetel, mert a SkyStream legutóbb nem indult el rendesen. Zárja be az alkalmazást, nyissa meg újra, majd próbálja meg ismét.';

  @override
  String get syncNotKept =>
      'Az eszköz nem tudta tárolni a szinkronizálás kulcsát. Lehet, hogy az eszköz jelszókezelője zárolva van: oldja fel, vagy indítsa újra az eszközt, majd próbálja újra.';

  @override
  String get syncKeyUnprotected =>
      'Az eszköz védett tárhelye nem fogadja a SkyStream szinkronizálási kulcsát, ezért a kulcs az alkalmazás saját beállításfájljában van. Aki ezt a fájlt elolvassa – Macen erre más programok is képesek –, megnézheti és módosíthatja, amit az Ön eszközei megosztanak egymással.';

  @override
  String get syncYourDevices => 'Az Ön eszközei';

  @override
  String syncSynced(String when) {
    return 'Szinkronizálva $when';
  }

  @override
  String get syncThisDevice => 'Ez az eszköz';

  @override
  String get syncPhone => 'Telefon';

  @override
  String get syncTablet => 'Táblagép';

  @override
  String get syncTv => 'Tévé';

  @override
  String get syncComputer => 'Számítógép';

  @override
  String get syncAdd => 'Eszköz hozzáadása';

  @override
  String get syncAddLine => 'Kód megjelenítése beolvasáshoz vagy beíráshoz';

  @override
  String get syncPicture => 'QR-kód, mellette a beírható kód';

  @override
  String get syncScan => 'Olvassa be ezt a QR-kódot a másik eszközzel';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Vagy nyissa meg ott ezt: $settings › $page › $enter, és írja be ezt a kódot:';
  }

  @override
  String get syncOnce => 'Egyszer használható, a következő 10 percben';

  @override
  String get syncRanOut => 'Ez a kód lejárt.';

  @override
  String syncCame(String name) {
    return 'Eszköz összekapcsolva: $name';
  }

  @override
  String get syncEnter => 'Kód beírása';

  @override
  String get syncEnterLine => 'Olyan eszközről, amelyen megvannak az adatai';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'Azon az eszközön, amelyen megvannak az adatai, nyissa meg ezt: $settings › $page › $add. Az ott látható kódot írja be ide.';
  }

  @override
  String get syncConnecting => 'Csatlakozás… Ez eltarthat néhány másodpercig.';

  @override
  String get syncCodeShort => 'A kód 12 karakterből áll: betűkből és számokból';

  @override
  String get syncCodeWrong =>
      'Ez a kód nem működik, vagy már nem érvényes. Minden kód csak egyszer, 10 percig használható: jelenítsen meg egy újat a másik eszközön.';

  @override
  String get syncTooMany =>
      'Túl sok próbálkozás az Ön hálózatáról. Várjon egy órát, majd próbálja újra.';

  @override
  String get syncTooManyToday =>
      'Mára túl sok próbálkozás érkezett az Ön hálózatáról. Próbálja újra holnap.';

  @override
  String get syncFull =>
      'A kiszolgálón most nincs hely új eszközöknek. Próbálja újra egy másik napon.';

  @override
  String get syncUnreachable =>
      'A kiszolgáló nem érhető el. Ellenőrizze a kapcsolatot, vagy próbálja újra később. Semmi sem változott.';

  @override
  String get syncAskTitle =>
      'Megosztja az adatait a kódhoz tartozó eszközökkel?';

  @override
  String get syncAskShared =>
      'Mostantól ez az eszköz és a kódhoz tartozó eszközök megosztják egymással az előzményeket, a könyvjelzőket, a „Megnézve” jelöléseket, a profilokat, a bővítményeket és a beállításokat.';

  @override
  String get syncAskHistories =>
      'Az ezen az eszközön és a többi eszközön lévő előzmények egyesülnek, és többé nem választhatók szét.';

  @override
  String syncAskProfile(String name) {
    return 'Ennek az eszköznek az első profilja ($name) eggyé válik a többi eszköz első profiljával. A két profil előzményei egyesülnek, és többé nem választhatók szét.';
  }

  @override
  String get syncAskStays =>
      'A bejelentkezési adatok, a kulcsok, a jelszavak és a letöltések ezen az eszközön maradnak.';

  @override
  String get syncAskOwn =>
      'Csak akkor folytassa, ha ez a kód az Ön egyik saját eszközén látható, és az az eszköz Ön előtt van. Ha valaki elküldte Önnek a kódot, az illető látná, hogy Ön mit néz, és módosíthatná is, az illető bővítményei pedig erre az eszközre kerülnének.';

  @override
  String get syncConnect => 'Összekapcsolás';

  @override
  String get syncJoined =>
      'Összekapcsolva. A többi eszközén lévő adatok a háttérben érkeznek.';

  @override
  String get syncAlready => 'Ez az eszköz már szinkronizál más eszközökkel';

  @override
  String syncAlreadyLine(String sync) {
    return 'Ha más eszközökkel szeretné összekapcsolni, előbb kapcsolja ki itt ezt: „$sync”.';
  }

  @override
  String get syncOffTitle => 'Kikapcsolja a szinkronizálást?';

  @override
  String get syncOffLine =>
      'Ami ezen az eszközön van, itt marad. A többi eszköz tovább szinkronizál, csak ez az eszköz marad ki. Az összes eszközön is leállíthatja a szinkronizálást: ekkor törlődik az, amit a kiszolgáló tárol.';

  @override
  String get syncOffHere => 'Csak itt';

  @override
  String get syncOffAll => 'Az összes eszközön';

  @override
  String get syncAddons => 'Kézzel hozzáadandó';

  @override
  String syncAddonsBody(String page, String names) {
    return 'A webcímük személyes kulcsot tartalmazhat, ezért nem szinkronizálódnak. Adja hozzá őket ezen az oldalon ($page): $names';
  }

  @override
  String get backupOthersToo =>
      'Az ezzel az eszközzel szinkronizált többi eszköze is megváltozik.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Az adatait ezzel egyszerűbb másik eszközre vinni: „$sync”. Ehhez nem kell fájl.';
  }

  @override
  String get settingsResetEndsSync =>
      'A szinkronizálás véget ér ezen az eszközön. A többi eszközén minden megmarad, ami ott van.';

  @override
  String get backupUndoConfirm => 'Visszavonás';

  @override
  String get discordStatus => 'Discord-állapot';

  @override
  String get discordStatusLine =>
      'A barátai láthatják a Discordon, hogy mit néz';

  @override
  String get forYou => 'Önnek ajánlott';

  @override
  String get forYouLine =>
      'Sor a Kezdőlapon a megtekintései és a könyvjelzői alapján';

  @override
  String get notInterested => 'Nem érdekel';

  @override
  String accountPageHelpOpen(String service) {
    return 'Nyissa meg a szolgáltatás oldalát ($service), és engedélyezze ott a SkyStreamet.';
  }

  @override
  String get accountPageHelpTv =>
      'Olvassa be a QR-kódot a telefonjával, vagy nyissa meg a webcímet bármelyik eszközön. Ezután engedélyezze ott a SkyStreamet.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Nem nyílt meg böngésző. Nyissa meg a webcímet ($address) bármelyik eszközön.';
  }

  @override
  String get accountTmdbKeeps =>
      'A megnézendők listája és az értékelései megmaradnak a TMDB-n.';

  @override
  String get tmdbWatchlist => 'Megnézendők (TMDB)';

  @override
  String get tmdbWatchlistAdd => 'Hozzáadás a megnézendőkhöz (TMDB)';

  @override
  String get tmdbWatchlistRemove => 'Eltávolítás a megnézendők közül (TMDB)';

  @override
  String get tmdbWatchlistEmpty =>
      'Cím hozzáadásához válassza a menüjében a „Hozzáadás a megnézendőkhöz (TMDB)” lehetőséget.';

  @override
  String get tmdbRate => 'Értékelés a TMDB-n';

  @override
  String get tmdbRatingRemove => 'Értékelés törlése';

  @override
  String get tmdbRatingRemoved => 'Értékelés törölve';

  @override
  String tmdbStars(int count) {
    return '10-ből $count csillag';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Most már minden itt van';

  @override
  String get importNewsNotThisTime => 'Ezúttal sem sikerült';

  @override
  String get importNewsStartsAnew =>
      'A SkyStream most újraindul, hogy megjelenjen, ami átjött.';

  @override
  String get titleOfflineSaved => 'Offline · a letöltései láthatók';

  @override
  String get server => 'Kiszolgáló';

  @override
  String get serverLineOurs =>
      'A szinkronizálás és a közös vetítések a SkyStream kiszolgálóján mennek';

  @override
  String serverLineOwn(String server) {
    return 'A szinkronizálás és a közös vetítések itt mennek: $server';
  }

  @override
  String get serverLineNone =>
      'Szinkronizáláshoz és közös vetítésekhez: saját kiszolgáló';

  @override
  String get serverHelp =>
      'A SkyStream mindent titkosít, mielőtt az elhagyja ezt az eszközt. Ha nem szeretné a SkyStream kiszolgálóját használni, ingyen elérhetővé tehet egy sajátot az interneten.';

  @override
  String get serverGuide => 'Így hozhat létre egyet';

  @override
  String get serverUse => 'Ennek a kiszolgálónak a használata';

  @override
  String get serverUseOurs => 'A SkyStream kiszolgálójának használata';

  @override
  String get serverWantsHttps =>
      'Az otthoni hálózaton kívül a címnek ezzel kell kezdődnie: https://.';

  @override
  String get serverNotReached =>
      'A kiszolgáló nem válaszol. Ellenőrizze a címet és a kapcsolatot.';

  @override
  String get serverOther =>
      'Ezen a címen van valami, de nem SkyStream-kiszolgáló.';

  @override
  String get serverUnready =>
      'Ez a kiszolgáló nincs teljesen beállítva, vagy túl régi. Futtassa újra a telepítését a számítógépén.';

  @override
  String get serverMoveTitle => 'Kilép az eszköz a mostani szinkronizálásból?';

  @override
  String get serverMoveBody =>
      'Ez az eszköz új szinkronizálást kezd a másik kiszolgálón. Ami ezen az eszközön van, megmarad. A többi eszköze nélküle folytatja együtt. Utána adja hozzá őket az új szinkronizáláshoz.';

  @override
  String syncAskServer(String server) {
    return 'A többi eszköz szinkronizálása nem a SkyStream kiszolgálóján megy, hanem ezen: $server. Ezután ez az eszköz is azt a kiszolgálót használja, a közös vetítésekhez is.';
  }

  @override
  String get syncAskServerOurs =>
      'A többi eszköz szinkronizálása a SkyStream kiszolgálóján megy. Ezután ez az eszköz is újra azt használja, a közös vetítésekhez is.';

  @override
  String syncOtherServer(String server) {
    return 'Ha a másik eszköze másik kiszolgálót használ, előbb válassza ki ugyanazt itt, a „$server” pontban.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Ha beírja a kódot, előbb ott, a „$row” pontban adja meg ezt a kiszolgálót: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Csatlakozik ide: $server?';
  }

  @override
  String get partyAskBody =>
      'Ez a közös vetítés nem a SkyStream kiszolgálóján van, hanem egy olyanon, amelyet valaki saját maga üzemeltet. Az üzemeltető látja az internetcímét és azt, hogy mikor van jelen, de a filmek és sorozatok címét, a neveket és az üzeneteket nem. Csak akkor folytassa, ha tudja, ki hívta meg.';

  @override
  String partyOn(String server) {
    return 'Ez a közös vetítés ezen a kiszolgálón van: $server.';
  }

  @override
  String get partyInviteLine =>
      'Küldje el a többieknek a meghívót, vagy olvastassa be velük a képet. A kód önmagában nem elég.';

  @override
  String get partyInviteCopy => 'Meghívó másolása';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Nézd velem a SkyStreamben: „$title”. Nyisd meg ezt a linket, vagy nyisd meg a SkyStreamben a Beállításokat, válaszd a „Csatlakozás kóddal” lehetőséget, és illeszd be oda: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Ha a vetítés saját kiszolgálón van, illessze be ide a teljes meghívót.';

  @override
  String get partyTryOurs => 'Keresés a SkyStream kiszolgálóján';

  @override
  String get titleDownloadOnMobileData => 'Mobiladatot használ.';
}
