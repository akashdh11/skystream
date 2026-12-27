// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Czech (`cs`).
class AppLocalizationsCs extends AppLocalizations {
  AppLocalizationsCs([String locale = 'cs']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Čeština';

  @override
  String get home => 'Domů';

  @override
  String get search => 'Hledat';

  @override
  String get explore => 'Prozkoumat';

  @override
  String get exploreAnime => 'Prozkoumat anime';

  @override
  String get library => 'Knihovna';

  @override
  String get settings => 'Nastavení';

  @override
  String get extensions => 'Rozšíření';

  @override
  String get retry => 'Zkusit znovu';

  @override
  String get factoryReset => 'Úplný reset';

  @override
  String get startupError => 'Chyba při spuštění';

  @override
  String get general => 'Obecné';

  @override
  String get recordWatchHistory => 'Zaznamenávat historii sledování';

  @override
  String get fullScreenMode => 'Celá obrazovka';

  @override
  String get defaultHomeScreen => 'Výchozí domovská obrazovka';

  @override
  String get player => 'Přehrávač';

  @override
  String get defaultPlayer => 'Výchozí přehrávač';

  @override
  String get leftGesture => 'Levé gesto';

  @override
  String get rightGesture => 'Pravé gesto';

  @override
  String get doubleTapToSeek => 'Poklepáním posunout';

  @override
  String get swipeToSeek => 'Přejetím posunout';

  @override
  String get seekDuration => 'Délka posunu';

  @override
  String get defaultResizeMode => 'Výchozí režim velikosti';

  @override
  String get hardwareDecoding => 'Hardwarové dekódování';

  @override
  String get network => 'Síť';

  @override
  String get dnsOverHttps => 'DNS přes HTTPS';

  @override
  String get dohProvider => 'Poskytovatel DoH';

  @override
  String get githubProxy => 'Proxy GitHubu';

  @override
  String get githubProxySubtitle =>
      'Směrovat stahování rozšíření přes jsDelivr a obejít tak blokování poskytovatelem.';

  @override
  String get manageExtensions => 'Spravovat rozšíření';

  @override
  String get resetDataKeepExtensions => 'Resetovat data (ponechat rozšíření)';

  @override
  String get developer => 'Vývojář';

  @override
  String get developerOptions => 'Možnosti pro vývojáře';

  @override
  String get about => 'O aplikaci';

  @override
  String get version => 'Verze';

  @override
  String get openSourceLicences => 'Licence open source';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream je svobodný software pod licencí GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 přispěvatelé projektu SkyStream.\nSkyStream je svobodný software: můžete ho šířit a upravovat za podmínek licence GNU General Public License, verze 3. Je poskytován ZCELA BEZ ZÁRUKY. Zdrojový kód najdete na github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Povoleno';

  @override
  String get disabled => 'Zakázáno';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Připojte se k našemu serveru';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Připojte se k našemu kanálu';

  @override
  String developedBy(String name) {
    return 'Vyvíjí $name';
  }

  @override
  String get system => 'Systém';

  @override
  String get dark => 'Tmavý';

  @override
  String get light => 'Světlý';

  @override
  String get later => 'Později';

  @override
  String get updateNow => 'Aktualizovat nyní';

  @override
  String get save => 'Uložit';

  @override
  String get cancel => 'Zrušit';

  @override
  String get close => 'Zavřít';

  @override
  String get delete => 'Smazat';

  @override
  String get viewDetails => 'Zobrazit podrobnosti';

  @override
  String get clearAll => 'Vymazat vše';

  @override
  String get all => 'Vše';

  @override
  String get none => 'Nic';

  @override
  String get confirmDownload => 'Potvrdit stahování';

  @override
  String get downloadNow => 'Stáhnout nyní';

  @override
  String get downloadUnavailable => 'Nedostupné';

  @override
  String get selectAnotherSource => 'Vybrat jiný zdroj';

  @override
  String get watchHistoryCleared => 'Historie sledování byla vymazána';

  @override
  String get downloadingUpdate => 'Stahování aktualizace…';

  @override
  String updateAvailableTag(String tag) {
    return 'Dostupná aktualizace: $tag';
  }

  @override
  String get selectProviderToStart => 'Vyberte poskytovatele a začněte';

  @override
  String get continueWatching => 'Pokračovat ve sledování';

  @override
  String get noInternetConnection => 'Žádné připojení k internetu';

  @override
  String get goToDownloads => 'Přejít ke stahování';

  @override
  String get selectProvider => 'Vybrat poskytovatele';

  @override
  String get searchHint => 'Hledat filmy, seriály…';

  @override
  String get recentSearches => 'Nedávná hledání';

  @override
  String removeFromSearchHistory(String query) {
    return 'Odstranit „$query“ z historie hledání';
  }

  @override
  String get noResultsFound => 'Nebyly nalezeny žádné výsledky.';

  @override
  String get popularMovies => 'Populární filmy';

  @override
  String get popularTVShows => 'Populární seriály';

  @override
  String get newMovies => 'Nové filmy';

  @override
  String get newTVShows => 'Nové seriály';

  @override
  String get featuredMovies => 'Doporučené filmy';

  @override
  String get featuredTVShows => 'Doporučené seriály';

  @override
  String get downloads => 'Stahování';

  @override
  String get bookmarks => 'Záložky';

  @override
  String get noDownloadsYet => 'Zatím žádná stažení';

  @override
  String get deleteAll => 'Smazat vše';

  @override
  String get completed => 'Dokončeno';

  @override
  String get statusFinished => 'Dokončeno';

  @override
  String get statusFailed => 'Selhalo';

  @override
  String get statusCanceled => 'Zrušeno';

  @override
  String get statusPaused => 'Pozastaveno';

  @override
  String get language => 'Jazyk';

  @override
  String get english => 'Angličtina';

  @override
  String get hindi => 'Hindština';

  @override
  String get kannada => 'Kannadština';

  @override
  String get unknown => 'Neznámý';

  @override
  String get on => 'Zap';

  @override
  String get off => 'Vyp';

  @override
  String get resetDataSubtitle =>
      'Vymazat nastavení, záložky a historii, ponechat rozšíření';

  @override
  String get factoryResetSubtitle =>
      'Smazat všechna data, nastavení a rozšíření';

  @override
  String get developerOptionsSubtitle =>
      'Nástroje pro ladění a lokální přehrávání';

  @override
  String get loading => 'Načítání…';

  @override
  String get sec => 's';

  @override
  String get min => 'min';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zpět o $count sekund',
      many: 'Zpět o $count sekundy',
      few: 'Zpět o $count sekundy',
      one: 'Zpět o $count sekundu',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vpřed o $count sekund',
      many: 'Vpřed o $count sekundy',
      few: 'Vpřed o $count sekundy',
      one: 'Vpřed o $count sekundu',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Vestavěný přehrávač';

  @override
  String get customNotSet => 'Vlastní (nenastaveno)';

  @override
  String get left => 'levé';

  @override
  String get right => 'pravé';

  @override
  String size(int size) {
    return 'Velikost: $size';
  }

  @override
  String get background => 'Pozadí';

  @override
  String get customDohUrlLabel => 'Vlastní DoH URL';

  @override
  String get enterCustomDohUrl => 'Zadejte vlastní DoH URL';

  @override
  String get resetDataDialogTitle => 'Resetovat data?';

  @override
  String get resetDataDialogContent =>
      'Tímto vymažete nastavení, záložky a historii. Vaše nainstalovaná rozšíření NEBUDOU smazána.';

  @override
  String get factoryResetDialogTitle => 'Úplný reset?';

  @override
  String get factoryResetDialogContent =>
      'Tímto smažete VŠECHNO: záložky, historii, nastavení a VŠECHNA rozšíření. Tuto akci nelze vrátit zpět.';

  @override
  String get synopsis => 'Synopse';

  @override
  String get noDescription => 'Popis není k dispozici.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Toto video je již staženo. Co chcete udělat?';

  @override
  String get playNow => 'Přehrát nyní';

  @override
  String get upNext => 'Následuje';

  @override
  String get no => 'Ne';

  @override
  String get downloadPaused => 'Stahování pozastaveno';

  @override
  String get downloading => 'Stahování';

  @override
  String get speed => 'Rychlost';

  @override
  String get remaining => 'Zbývá';

  @override
  String get resume => 'Obnovit';

  @override
  String get pause => 'Pozastavit';

  @override
  String get subtitles => 'Titulky';

  @override
  String get options => 'Možnosti';

  @override
  String get noSubtitlesFound => 'Nenalezeny žádné titulky';

  @override
  String get playbackSpeed => 'Rychlost přehrávání';

  @override
  String get resetDelay => 'Resetovat zpoždění';

  @override
  String get resetToDefault => 'Obnovit výchozí';

  @override
  String get fontSize => 'Velikost písma';

  @override
  String get textColor => 'Barva textu';

  @override
  String get backgroundColor => 'Barva pozadí';

  @override
  String get searchSubtitleNameHint => 'Název titulků…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Odstranit $repoName?';
  }

  @override
  String get addRepository => 'Přidat úložiště';

  @override
  String get installed => 'Nainstalováno';

  @override
  String get repositories => 'Repozitáře';

  @override
  String get install => 'Instalovat';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Instalovat plugin $pluginName z tohoto repozitáře?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'Kopie, kterou máte, pochází z adresy $source. Místo ní se nainstaluje verze $version z repozitáře $repoName a aktualizace budou od té chvíle přicházet jen z něj.';
  }

  @override
  String get error => 'Chyba';

  @override
  String get ok => 'OK';

  @override
  String get movies => 'Filmy';

  @override
  String get series => 'Seriály';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'Živá TV';

  @override
  String get debug => 'LADĚNÍ';

  @override
  String get startOver => 'Začít znovu';

  @override
  String get goBack => 'Zpět';

  @override
  String get restartApp => 'Restartovat aplikaci';

  @override
  String get resolving => 'Získávání odkazů…';

  @override
  String get downloaded => 'Staženo';

  @override
  String get download => 'Stáhnout';

  @override
  String get streamUrl => 'URL streamu';

  @override
  String get play => 'Přehrát';

  @override
  String pausedAt(String time) {
    return 'Pozastaveno v $time';
  }

  @override
  String get confirmClearHistory => 'Vymazat celou historii?';

  @override
  String seasonWithNumber(Object number) {
    return '$number. řada';
  }

  @override
  String get starting => 'Spouštění…';

  @override
  String percentWatched(int percent) {
    return '$percent% zhlédnuto';
  }

  @override
  String get sub => 'Titulky';

  @override
  String get dub => 'Dabing';

  @override
  String playEpisode(String label, Object season, Object episode) {
    return '$label S$season E$episode';
  }

  @override
  String playEpisodeOnly(String label, int episode) {
    return '$label E$episode';
  }

  @override
  String get debugTools => 'Nástroje pro ladění';

  @override
  String get playLocalVideo => 'Místní video';

  @override
  String get playLocalVideoSubtitle => 'Přehrát soubor ze zařízení';

  @override
  String get streamUrlSubtitle => 'Přehrát z URL';

  @override
  String get streamTorrent => 'Streamovat torrent';

  @override
  String get streamTorrentSubtitle => 'Vyberte soubor torrentu';

  @override
  String get enterVideoUrlHint => 'URL videa';

  @override
  String get networkStream => 'Síťový stream';

  @override
  String removedFromHistory(String title) {
    return 'Odstraněno z historie: $title';
  }

  @override
  String get custom => 'Vlastní';

  @override
  String get removeFromHistory => 'Odstranit z historie';

  @override
  String get live => 'ŽIVĚ';

  @override
  String get volume => 'Hlasitost';

  @override
  String get decrease => 'Snížit';

  @override
  String get increase => 'Zvýšit';

  @override
  String get brightness => 'Jas';

  @override
  String get fit => 'Přizpůsobit';

  @override
  String get zoom => 'Přiblížit';

  @override
  String get stretch => 'Roztáhnout';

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
    return 'Zdroj pro $playerName';
  }

  @override
  String get goToExtensions => 'Přejít na rozšíření';

  @override
  String get availableSources => 'Dostupné zdroje';

  @override
  String get seasons => 'Řady';

  @override
  String get episodes => 'Epizody';

  @override
  String get selectSourceToPlay =>
      'Pro přehrání vyberte zdroj v části „Dostupné zdroje“.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString epizod',
      few: '$countString epizody',
      one: '1 epizoda',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Nenalezeny žádné epizody';

  @override
  String get local => 'Místní';

  @override
  String get remote => 'Vzdálený';

  @override
  String get torrent => 'Torrent';

  @override
  String get unlock => 'Odemknout';

  @override
  String get lock => 'Zamknout';

  @override
  String get sources => 'Zdroje';

  @override
  String get tracks => 'Stopy';

  @override
  String get content => 'Obsah';

  @override
  String get stats => 'Statistiky';

  @override
  String get resize => 'Velikost';

  @override
  String get next => 'Další';

  @override
  String get previous => 'Předchozí';

  @override
  String get pip => 'Obraz v obraze';

  @override
  String get rotate => 'Otočit';

  @override
  String get windowed => 'V okně';

  @override
  String get fullscreen => 'Celá obrazovka';

  @override
  String get movieDetails => 'Podrobnosti';

  @override
  String get showDetails => 'Podrobnosti o seriálu';

  @override
  String get tagline => 'Slogan';

  @override
  String get status => 'Stav';

  @override
  String get releaseDate => 'Datum vydání';

  @override
  String get firstAirDate => 'První vysílání';

  @override
  String get originalLanguage => 'Původní jazyk';

  @override
  String get originCountry => 'Země původu';

  @override
  String get budgetLabel => 'Rozpočet';

  @override
  String get revenueLabel => 'Tržby';

  @override
  String get paused => 'Pozastaveno';

  @override
  String get watched => 'Zhlédnuto';

  @override
  String get watching => 'Sleduji';

  @override
  String get lastWatched => 'Naposledy';

  @override
  String get movie => 'Film';

  @override
  String get director => 'Režisér';

  @override
  String get creator => 'Tvůrce';

  @override
  String get showMore => 'Více';

  @override
  String get showLess => 'Méně';

  @override
  String get viewAll => 'Vše';

  @override
  String get serverError => 'Chyba serveru.';

  @override
  String get generalError => 'Chyba.';

  @override
  String get skip => 'Přeskočit';

  @override
  String get skipIntro => 'Přeskočit úvod';

  @override
  String get skipOutro => 'Přeskočit závěr';

  @override
  String get skipRecap => 'Přeskočit shrnutí';

  @override
  String get goLive => 'Přejít na živé vysílání';

  @override
  String get dismiss => 'Zavřít';

  @override
  String get trying => 'Zkoušení';

  @override
  String get failed => 'Selhalo';

  @override
  String get selected => 'Vybráno';

  @override
  String get playing => 'Přehrává se';

  @override
  String get pending => 'Čeká';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'Preference kvality pro Wi-Fi a kabel';

  @override
  String get mobileQualityPreference => 'Preference kvality mobilních dat';

  @override
  String get anyNoPreference => 'Žádná preference';

  @override
  String get accounts => 'Účty';

  @override
  String get connectionFailed => 'Připojení selhalo';

  @override
  String get username => 'Uživatelské jméno';

  @override
  String get password => 'Heslo';

  @override
  String get apiKey => 'API klíč';

  @override
  String get email => 'E-mail';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Zadejte přihlašovací údaje svého účtu a získejte vyšší limity a titulky bez reklam.';

  @override
  String get subDlAuthSubtitle =>
      'Zadejte svůj API klíč SubDL přímo, nebo ho nechte načíst pomocí přihlašovacích údajů níže.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource funguje hned, ale pro větší spolehlivost můžete místo výchozího klíče přidat vlastní oficiální API klíč.';

  @override
  String get qualityNotGuaranteed =>
      'Kvalita není zaručena. Zdroje se řadí podle této preference a zdroj s více kvalitami se přehraje v ní, nebo v nejbližší nižší. Přehrávání závisí na tom, co poskytovatel skutečně nabízí.';

  @override
  String get keepSourcesOriginalOrder => 'Zachovat původní pořadí zdrojů';

  @override
  String get openLink => 'Otevřít odkaz';

  @override
  String get diagnostics => 'Diagnostika';

  @override
  String get viewLogs => 'Zobrazit logy';

  @override
  String get viewLogsSubtitle => 'Zobrazit aktivitu aplikace a chyby';

  @override
  String get clearCache => 'Vymazat mezipaměť obrázků a videí';

  @override
  String get clearCacheSubtitle =>
      'Uvolní místo, které zabírají obrázky a videa v mezipaměti';

  @override
  String get clearCacheDialogTitle => 'Vymazat mezipaměť?';

  @override
  String get clearCacheDialogContent =>
      'Smažou se obrázky a videosoubory uložené v mezipaměti. Stažené soubory, nastavení, historie a rozšíření zůstanou.';

  @override
  String get clearCacheNow => 'Vymazat mezipaměť';

  @override
  String get cacheCleared => 'Mezipaměť byla vymazána';

  @override
  String get calculating => 'Výpočet…';

  @override
  String get playerControls => 'Ovládací prvky přehrávače';

  @override
  String get playerControlsSubtitle =>
      'Zobrazit nebo skrýt ovládací tlačítka přehrávače';

  @override
  String get showPip => 'Tlačítko obrazu v obraze';

  @override
  String get showResize => 'Tlačítko velikosti';

  @override
  String get showRotate => 'Tlačítko otočení';

  @override
  String get showPlaybackSpeed => 'Tlačítko rychlosti přehrávání';

  @override
  String get showVolume => 'Tlačítko hlasitosti';

  @override
  String get showEpisodeNavigation => 'Tlačítka předchozí / další epizody';

  @override
  String get playerNothingToPlay => 'Není co přehrát.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Nepodařilo se načíst zdroje: $error';
  }

  @override
  String get playerResolutionCancelled => 'Zrušeno.';

  @override
  String get playerNoStreamsFound => 'Nenalezeny žádné zdroje.';

  @override
  String get playerDrmWidevine =>
      'Tento zdroj používá ochranu Widevine DRM. Ta vyžaduje licenční modul, který tento přehrávač nemá.';

  @override
  String get playerDrmPlayReady =>
      'Tento zdroj používá ochranu PlayReady DRM. Ta vyžaduje licenční modul, který tento přehrávač nemá.';

  @override
  String get playerDrmLicenceServer =>
      'Tento zdroj potřebuje dešifrovací klíč z licenčního serveru a server žádný použitelný neposkytl.';

  @override
  String get playerDrmUnknown =>
      'Tento zdroj je šifrovaný a nebyl poskytnut žádný použitelný dešifrovací klíč.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Přehrávání selhalo: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Žádný z $count zdrojů se nepodařilo přehrát.',
      many: 'Žádný z $count zdroje se nepodařilo přehrát.',
      few: 'Žádný ze $count zdrojů se nepodařilo přehrát.',
      one: 'Jediný zdroj se nepodařilo přehrát.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Žádný z $count zdrojů se nepodařilo přehrát – $reason',
      many: 'Žádný z $count zdroje se nepodařilo přehrát – $reason',
      few: 'Žádný ze $count zdrojů se nepodařilo přehrát – $reason',
      one: 'Jediný zdroj se nepodařilo přehrát – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Příprava torrentu…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total peerů · $speed · staženo $loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared =>
      'torrent se nepodařilo připravit';

  @override
  String get playerReasonNoPlayableAddress => 'zdroj nemá přehratelnou adresu';

  @override
  String get playerReasonLiveFeedDropped =>
      'živé vysílání se opakovaně přerušilo';

  @override
  String get playerReasonStreamEndedEarly => 'video skončilo příliš brzy';

  @override
  String get playerReasonPlaybackError => 'chyba přehrávání';

  @override
  String get playerReasonSourceStoppedResponding => 'zdroj přestal odpovídat';

  @override
  String get playerReasonSourceNeverStarted => 'zdroj se vůbec nespustil';

  @override
  String get playerReasonNetworkDropped => 'vypadla síť';

  @override
  String get playerSourceReachable => 'Dostupný';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'video skončilo dřív, než se začalo přehrávat';

  @override
  String playerFinished(String title) {
    return 'Dokoukáno: $title';
  }

  @override
  String get playerReconnecting => 'Obnovování spojení…';

  @override
  String get playerWaitingForNetwork => 'Čekání na síť…';

  @override
  String get torrentStats => 'Statistiky torrentu';

  @override
  String get original => 'Původní';

  @override
  String playerTrackNumber(int id) {
    return 'Stopa $id';
  }

  @override
  String get subtitleDelay => 'Zpoždění titulků';

  @override
  String get playerSourceRestoredPrevious =>
      'Tento zdroj se nepodařilo přehrát. Pokračuje předchozí.';

  @override
  String get playerTorrentFileNotReady =>
      'Tento soubor zatím není připraven k přehrání.';

  @override
  String get torrentFiles => 'Soubory torrentu';

  @override
  String get audio => 'Zvuk';

  @override
  String get noAudioTracksReported => 'Video neuvádí žádné zvukové stopy';

  @override
  String get loadSubtitleFile => 'Otevřít soubor s titulky';

  @override
  String get searchSubtitlesOnline => 'Hledat online';

  @override
  String get subtitleLanguage => 'Jazyk titulků';

  @override
  String subtitleSearchFailed(String error) {
    return 'Hledání selhalo: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Vyhledejte titul a najděte k němu titulky.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Nenalezeny žádné titulky. Zkuste jiný název nebo jazyk, případně zkontrolujte připojení.';

  @override
  String get seedsPeers => 'Seedeři / peeři';

  @override
  String get subtitleAppearanceNote =>
      'Změny se projeví hned. Během přehrávání je můžete upravit i v přehrávači na kartě Titulky, v části Styl titulků.';

  @override
  String get textSize => 'Velikost textu';

  @override
  String get subtitleTextColour => 'Barva textu';

  @override
  String get resetSubtitleAppearance => 'Resetovat vzhled titulků';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Zpět na bílý text velikosti 22';

  @override
  String get subtitlePreviewSample => 'Příliš žluťoučký kůň úpěl ďábelské ódy';

  @override
  String get colorWhite => 'Bílá';

  @override
  String get colorYellow => 'Žlutá';

  @override
  String get colorCyan => 'Azurová';

  @override
  String get colorGreen => 'Zelená';

  @override
  String get colorMagenta => 'Purpurová';

  @override
  String get colorRed => 'Červená';

  @override
  String get colorBlack => 'Černá';

  @override
  String get colorDarkGrey => 'Tmavě šedá';

  @override
  String get subtitleStyle => 'Styl titulků';

  @override
  String get subtitleBackgroundOpacity => 'Neprůhlednost pozadí';

  @override
  String get subtitleOutline => 'Obrys';

  @override
  String get subtitleOutlineNone => 'Žádný';

  @override
  String get subtitleOutlineThin => 'Tenký';

  @override
  String get subtitleOutlineNormal => 'Normální';

  @override
  String get subtitleOutlineThick => 'Silný';

  @override
  String get subtitlePosition => 'Pozice';

  @override
  String get subtitlePositionBottom => 'Dole';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent %';
  }

  @override
  String get subtitleBold => 'Tučné písmo';

  @override
  String get subtitleFont => 'Písmo';

  @override
  String get subtitleFontDefault => 'Výchozí';

  @override
  String get subtitleFontSerif => 'Patkové';

  @override
  String get subtitleFontMonospace => 'S pevnou šířkou';

  @override
  String get subtitleTextOpacity => 'Neprůhlednost textu';

  @override
  String subtitlePercent(int percent) {
    return '$percent %';
  }

  @override
  String get subtitleEncoding => 'Kódování';

  @override
  String get subtitleEncodingAuto => 'Automaticky';

  @override
  String get subtitleEncodingCentralEuropean => 'Středoevropské';

  @override
  String get subtitleEncodingCyrillic => 'Cyrilice';

  @override
  String get subtitleEncodingWestern => 'Západoevropské';

  @override
  String get subtitleEncodingGreek => 'Řecké';

  @override
  String get subtitleEncodingTurkish => 'Turecké';

  @override
  String get subtitleEncodingHebrew => 'Hebrejské';

  @override
  String get subtitleEncodingArabic => 'Arabské';

  @override
  String get subtitleEncodingBaltic => 'Baltské';

  @override
  String get subtitleEncodingVietnamese => 'Vietnamské';

  @override
  String get stepperDecrease => 'Snížit';

  @override
  String get stepperIncrease => 'Zvýšit';

  @override
  String get playerNowPlaying => 'Právě se přehrává';

  @override
  String get playerQualityFilterDropped =>
      'Vaší preferenci kvality nic neodpovídá, proto se zobrazují všechny zdroje.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seederů',
      many: '$count seedera',
      few: '$count seedeři',
      one: '$count seeder',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Soubory';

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
    return '$count min';
  }

  @override
  String get audioDelay => 'Zpoždění zvuku';

  @override
  String get subtitleSearchTitleFallback =>
      'Podle ID tohoto titulu se nic nenašlo. Místo toho se zobrazují shody podle názvu.';

  @override
  String get subtitleSearchSeasonFallback =>
      'K této epizodě žádné titulky nejsou. Tyto jsou k celé řadě, proto zkontrolujte číslo epizody v názvu souboru.';

  @override
  String get sourcesSearching => 'Hledání ve scraperech…';

  @override
  String get sourcesEmptyFiltered =>
      'Aktuálním filtrům neodpovídají žádné zdroje.';

  @override
  String get sourcesEmptyAllFailed =>
      'Všechny scrapery selhaly. Zkontrolujte připojení nebo je aktualizujte.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Nenalezeny žádné zdroje. Scrapery, které selhaly: $failed z $total.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Žádný z vašich scraperů tento titul nemá.';

  @override
  String get subtitleDefault => 'Výchozí titulky';

  @override
  String get subtitleDefaultAuto => 'Automaticky';

  @override
  String get subtitleDefaultAutoDetail =>
      'Video začne s titulky, které vybere jeho zdroj, přednostně ve vašem jazyce titulků, pokud je zdroj nabízí.';

  @override
  String get subtitleDefaultOffDetail =>
      'Video začne bez titulků. Kdykoli je můžete zapnout v nabídce Titulky v přehrávači.';

  @override
  String get audioLanguage => 'Jazyk zvuku';

  @override
  String get audioLanguageAuto => 'Automaticky';

  @override
  String get audioLanguageAutoDetail =>
      'Video začne se zvukem, který vybere jeho zdroj.';

  @override
  String get networkBuffer => 'Síťová vyrovnávací paměť';

  @override
  String playerGettingLinks(String plugin) {
    return 'Získávání zdrojů z pluginu $plugin…';
  }

  @override
  String get playerSourceChecking => 'Kontrola…';

  @override
  String get playerSourceOpening => 'Otevírání…';

  @override
  String get playerSourceNotChecked => 'Nezkontrolováno';

  @override
  String get playerReasonNoAnswer => 'odkaz neodpovídá';

  @override
  String get playerSourceUnplayable => 'Nelze přehrát';

  @override
  String get playerSourceCannotSeek => 'Nelze posouvat';

  @override
  String get playerSourceNotVideo => 'Není to video';

  @override
  String get nuvioPlugins => 'Pluginy Nuvio';

  @override
  String get stremioAddons => 'Doplňky Stremio';

  @override
  String get addonSourcesSearchTooltip => 'Hledat ve zdrojích';

  @override
  String get addonSourcesCloseSearchTooltip => 'Zavřít hledání';

  @override
  String get addonSourcesSearchHint => 'Doplněk, poskytovatel, kvalita…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'Rozšíření CloudStream';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Instalace a správa rozšíření CloudStream (.cs3)';

  @override
  String get cloudStreamOn =>
      'Poskytovatelé z nainstalovaných rozšíření se zobrazují na domovské obrazovce, při hledání a v seznamu poskytovatelů.';

  @override
  String get cloudStreamOff =>
      'Vypnuto: rozšíření CloudStream se nenačítají a jejich poskytovatelé jsou všude skrytí. Nic se neodinstaluje.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dostupných aktualizací',
      many: '$count dostupné aktualizace',
      few: '$count dostupné aktualizace',
      one: '$count dostupná aktualizace',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Odstranit';

  @override
  String cloudStreamProviders(String names) {
    return 'Poskytovatelé: $names';
  }

  @override
  String get cloudStreamUpdate => 'Aktualizovat';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Odstraněno: $name';
  }

  @override
  String get clearanceVerify => 'Ověřit';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Automatické ověřování na $count webech…',
      many: 'Automatické ověřování na $count webu…',
      few: 'Automatické ověřování na $count webech…',
      one: 'Automatické ověřování na $count webu…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count webů čeká na vás',
      many: '$count webu čeká na vás',
      few: '$count weby čekají na vás',
      one: '$count web čeká na vás',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return 'ověřeno: $count';
  }

  @override
  String checksChecking(int count) {
    return 'ověřuje se: $count';
  }

  @override
  String checksFailed(int count) {
    return 'nelze ověřit: $count';
  }

  @override
  String checksOpening(String site) {
    return 'Otevírání ověření na webu $site…';
  }

  @override
  String get checksVerifyAll => 'Ověřit vše';

  @override
  String get checksShow => 'Zobrazit weby';

  @override
  String get checksHide => 'Skrýt weby';

  @override
  String get checkStateNeedsYou => 'Vyžaduje od vás krátké ověření';

  @override
  String get checkStateCleared => 'Ověřeno';

  @override
  String get checkStateSearchingAgain => 'Ověřeno · hledá se znovu…';

  @override
  String get checkStateUnreachable => 'S webem se nepodařilo spojit';

  @override
  String get checkStateBlocked => 'Web blokuje přístup; zkuste to bez VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Přesměrovává prohlížeč na $host; rozšíření možná potřebuje aktualizaci';
  }

  @override
  String get checkStateStillNotCleared => 'Stále neověřeno';

  @override
  String get checkStateOutdated =>
      'Pro ověření na tomto webu aktualizujte Android System WebView';

  @override
  String get checkStateTooOld =>
      'Prohlížeč tohoto zařízení je pro ověření na tomto webu příliš starý';

  @override
  String get checkStateIneffective =>
      'Ověření proběhlo, ale tento web aplikaci SkyStream stále odmítá. Zkuste to znovu za několik minut.';

  @override
  String get checkStateKeepsAsking =>
      'Tento web chce ověření stále znovu. Zkuste to později nebo bez VPN.';

  @override
  String get checkUpdateWebView => 'Aktualizovat';

  @override
  String get checkAskAgain => 'Znovu nabízet';

  @override
  String get checkQuietNote => 'Ověření se samo neotevře';

  @override
  String checkMovedFrom(String site) {
    return 'dříve $site';
  }

  @override
  String get checkCloudStreamExtension => 'Rozšíření CloudStream';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Automatické ověřování na webu $site… $seconds s';
  }

  @override
  String checkLineNeedsYou(String site) {
    return 'Web $site potřebuje krátké ověření';
  }

  @override
  String get extensionSheetCantShow =>
      'Tuto část zatím v aplikaci SkyStream nelze zobrazit.';

  @override
  String get extensionSheetClose => 'Zavřít';

  @override
  String get extensionSheetForceClose => 'Vynutit zavření';

  @override
  String get extensionSheetMore => 'Více';

  @override
  String extensionSheetError(String error) {
    return 'Chyba rozšíření: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Zadejte text';

  @override
  String get extensionCopied => 'Zkopírováno';

  @override
  String get extensionOpenLink => 'Otevřít odkaz';

  @override
  String get swipeAgainToBoost => 'Dalším přejetím nahoru překročíte 100 %';

  @override
  String get showStatusOngoing => 'Probíhá';

  @override
  String get showStatusCompleted => 'Dokončeno';

  @override
  String get comingSoon => 'Již brzy';

  @override
  String episodeAirsOn(String date) {
    return 'Vysílání $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Řada $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Hrají: $names';
  }

  @override
  String get actorRoleMain => 'Hlavní';

  @override
  String get actorRoleSupporting => 'Vedlejší';

  @override
  String get actorRoleBackground => 'Epizodní';

  @override
  String get playerQuality => 'Kvalita';

  @override
  String get playerQualityAuto => 'Automaticky';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Automaticky · $height';
  }

  @override
  String get networkBufferAuto => 'Automaticky (doporučeno)';

  @override
  String get networkBufferAutoHint =>
      'Velikost se volí pro každé video podle jeho datového toku a paměti tohoto zařízení.';

  @override
  String get devQoeLog => 'Protokol QoE';

  @override
  String get devQoeLogSubtitle =>
      'Zapisuje časy přehrávání do protokolu aplikace';

  @override
  String get playerGoLive => 'Přejít na živé vysílání';

  @override
  String playerBehindLive(String time) {
    return '$time za živým vysíláním';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Displej: $width × $height dp při $ratio×';
  }

  @override
  String get windowMinimize => 'Minimalizovat';

  @override
  String get windowMaximize => 'Maximalizovat';

  @override
  String get windowRestore => 'Obnovit';

  @override
  String get windowStayOnTop => 'Držet navrchu';

  @override
  String get menuWindow => 'Okno';

  @override
  String get menuStayOnTop => 'Držet navrchu';

  @override
  String get menuDisableStayOnTop => 'Nedržet navrchu';

  @override
  String get migrationTitle => 'Aktualizace knihovny';

  @override
  String get migrationBody =>
      'Proběhne jednou po aktualizaci. Historie, záložky, stažené soubory i nastavení vám zůstanou.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Krok $step z $steps';
  }

  @override
  String get migrationStalled =>
      'Aktualizace knihovny se posledních dvakrát nedokončila.';

  @override
  String get storageNewerTitle =>
      'Tato knihovna je z novější verze aplikace SkyStream';

  @override
  String get storageNewerBody =>
      'K jejímu otevření nainstalujte nejnovější SkyStream. Na tomto zařízení se nic nezměnilo.';

  @override
  String get safeStartNotice =>
      'Po dvou neúspěšných startech se SkyStream spustil bez rozšíření.';

  @override
  String get extensionsOffThisLaunch =>
      'Rozšíření jsou pro toto spuštění vypnutá, protože aplikace nenaběhla správně. Příště se zase načtou.';

  @override
  String get checkForUpdates => 'Zkontrolovat aktualizace';

  @override
  String get addAddon => 'Přidat doplněk';

  @override
  String get switchOn => 'Zapnout';

  @override
  String get switchOff => 'Vypnout';

  @override
  String get catalogLastCheckFailed => 'Poslední kontrola selhala';

  @override
  String get catalogErrorNotARepository => 'Na této adrese není repozitář';

  @override
  String get catalogErrorUnreachable => 'Nepodařilo se navázat spojení';

  @override
  String get catalogErrorNeedsPerson =>
      'Web vyžaduje ověření: otevřete ho a ověření dokončete';

  @override
  String get catalogErrorTooLarge => 'Příliš velké k načtení';

  @override
  String get catalogErrorBadArchive => 'Stažený soubor není použitelný plugin';

  @override
  String get catalogErrorIncompatible => 'Nefunguje s touto verzí aplikace';

  @override
  String get catalogErrorAlreadyAdded => 'Už je přidáno';

  @override
  String get catalogErrorSystemOff => 'Nejdřív zapněte CloudStream';

  @override
  String get catalogErrorNotListed => 'V repozitáři už není';

  @override
  String get catalogErrorNameClash =>
      'Dva scrapery v repozitáři mají stejný název souboru';

  @override
  String get catalogErrorUnexpected => 'Něco se pokazilo';

  @override
  String get repositoryGeneric => 'Repozitář';

  @override
  String get addonGeneric => 'Doplněk';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nových repozitářů',
      many: '$count nového repozitáře',
      few: '$count nové repozitáře',
      one: '$count nový repozitář',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions =>
      'Přidejte rozšíření, ve kterých chcete hledat';

  @override
  String get searchSectionLoadFailed => 'Nepodařilo se načíst';

  @override
  String get extensionFailedTimeout => 'Odpověď trvala příliš dlouho';

  @override
  String get extensionFailedCheck => 'Web vyžaduje ověření';

  @override
  String get extensionFailedOffline => 'Nepodařilo se připojit';

  @override
  String get extensionCutShort => 'Zastaveno před odpovědí';

  @override
  String get titleMissing =>
      'Rozšíření tohoto titulu není nainstalované, nebo je vypnuté';

  @override
  String get titleExtensionFailed =>
      'Rozšíření tohoto titulu se nepodařilo načíst';

  @override
  String get titleWaiting => 'Čeká se na načtení rozšíření';

  @override
  String get titleNotDescribed => 'Žádný doplněk nedokázal tento titul popsat';

  @override
  String get noStreamsFound => 'Nenalezeny žádné zdroje';

  @override
  String get checkingDebrid => 'Kontrola služby debrid…';

  @override
  String get titleNeedsTmdbKey => 'Tento titul potřebuje klíč TMDB';

  @override
  String get titleTmdbKeyRefused => 'Služba TMDB klíč odmítla';

  @override
  String get titleNoDetails => 'K tomuto titulu nejsou žádné podrobnosti';

  @override
  String get titleNotLinked =>
      'Toto anime není propojené s TMDB, takže nelze najít žádné zdroje';

  @override
  String get gridEmpty => 'Není tu co zobrazit';

  @override
  String get gridLoadFailed => 'Tento seznam se nepodařilo načíst';

  @override
  String get gridMoreFailed => 'Další tituly se nepodařilo načíst';

  @override
  String get gridUnavailable => 'Tento seznam není dostupný';

  @override
  String get chooseProvider => 'Vybrat poskytovatele';

  @override
  String get homeFirstRunTitle => 'Přidejte poskytovatele a začněte sledovat';

  @override
  String get homeFirstRunBody =>
      'SkyStream sám žádný obsah nenabízí. Přinášejí ho poskytovatelé z repozitářů, které přidáte.';

  @override
  String get homeStepAddRepository => 'Přidejte repozitář';

  @override
  String get homeStepInstallProvider => 'Nainstalujte poskytovatele';

  @override
  String get homeSelectBody =>
      'Vyberte poskytovatele pro domovskou obrazovku, nebo nějakého nainstalujte v části Rozšíření.';

  @override
  String get homeNothingTitle => 'Na domovské obrazovce nic není';

  @override
  String get homeNothingBody =>
      'Nezobrazuje se tu žádný poskytovatel. Vyberte některého, nebo najděte něco v části Prozkoumat.';

  @override
  String get exploreTitles => 'Prozkoumat tituly';

  @override
  String homeUnavailableTitle(String provider) {
    return 'Poskytovatel $provider není dostupný';
  }

  @override
  String get homeUnavailableBody =>
      'Možná byl odstraněn nebo vypnut, nebo se nenačetl. Pro domovskou obrazovku zůstává vybraný.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Nepodařilo se načíst poskytovatele $provider';
  }

  @override
  String get youreOffline => 'Jste offline';

  @override
  String get wifiSignInTitle => 'Tato Wi-Fi vyžaduje přihlášení';

  @override
  String get wifiSignInBody => 'Dokud se nepřihlásíte, nic se nenačte.';

  @override
  String get wifiSignInOpen => 'Přihlásit se k Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'Přihlašovací stránku se nepodařilo otevřít. Otevřete nastavení Wi-Fi v zařízení.';

  @override
  String homeProviderEmpty(String provider) {
    return 'Poskytovatel $provider nemá co zobrazit';
  }

  @override
  String get homeOfflineSaved => 'Offline · zobrazují se dřívější tituly';

  @override
  String get homeUpdateFailedSaved =>
      'Nepodařilo se načíst nové · zobrazují se dřívější tituly';

  @override
  String get homeOneProviderAtATime =>
      'Domovská obrazovka zobrazuje vždy jen jednoho poskytovatele';

  @override
  String get homeShowNothing => 'Na domovské obrazovce nic nezobrazovat';

  @override
  String get searchProviders => 'Hledat poskytovatele';

  @override
  String get addToBookmarks => 'Přidat do záložek';

  @override
  String get removeFromBookmarks => 'Odstranit ze záložek';

  @override
  String get bookmarkAddFailed => 'Nepodařilo se přidat do záložek';

  @override
  String get moreOptions => 'Další možnosti';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number z $count';
  }

  @override
  String get homePauseSlideshow => 'Pozastavit prezentaci';

  @override
  String get homePlaySlideshow => 'Spustit prezentaci';

  @override
  String get homeMoreInfo => 'Další informace';

  @override
  String get viewDetailsAction => 'Zobrazit podrobnosti';

  @override
  String get clearWatchHistoryTitle => 'Vymazat historii sledování?';

  @override
  String get clearWatchHistoryBody =>
      'Z historie i ze sekce „Pokračovat ve sledování“ se odstraní všechny sledované tituly. Záložky a stažené soubory zůstanou.';

  @override
  String homeMinutesLeft(int minutes) {
    return 'Zbývá $minutes min';
  }

  @override
  String get homeLiveChannel => 'Živý kanál';

  @override
  String get removeFromHistoryAction => 'Odstranit z historie';

  @override
  String get removeFromTraktAction => 'Odstranit ze služby Trakt';

  @override
  String get syncedFromTrakt => 'Synchronizováno ze služby Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'Odstranit „$title“ ze služby Trakt?';
  }

  @override
  String get removeFromTraktBody =>
      'Postup titulu se odstraní z vašeho účtu Trakt na všech zařízeních, která se s ním synchronizují. Historie na tomto zařízení zůstane.';

  @override
  String get syncedRemoveFailed => 'Nepodařilo se odstranit ze služby Trakt';

  @override
  String searchResultsFor(String query) {
    return 'Výsledky pro „$query“';
  }

  @override
  String get searchScopeAll => 'Všichni poskytovatelé';

  @override
  String searchOnlyProvider(String provider) {
    return 'Jen $provider';
  }

  @override
  String get searchClearQuery => 'Vymazat hledání';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· nic';

  @override
  String get searchChipFailed => 'selhalo';

  @override
  String get searchChipFailedRetry => 'selhalo · Zkusit znovu';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Zkusit znovu';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count výsledků',
      many: '$count výsledku',
      few: '$count výsledky',
      one: '$count výsledek',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, probíhá hledání';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, nic nenalezeno';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, hledání selhalo';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, hledání selhalo. Zkusit znovu';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count výsledků',
      many: '$count výsledku',
      few: '$count výsledky',
      one: '$count výsledek',
    );
    return '$provider, zatím $_temp0. Zkusit znovu';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count výsledků',
      many: '$count výsledku',
      few: '$count výsledky',
      one: '$count výsledek',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'Živě';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Hledejte u svých poskytovatelů';

  @override
  String searchNoResultsFor(String query) {
    return 'Žádné výsledky pro „$query“';
  }

  @override
  String get searchAllProviders => 'Hledat všude';

  @override
  String get searchFailedTitle => 'Hledání se nezdařilo';

  @override
  String get searchSuggestions => 'Návrhy';

  @override
  String get searchClearRecents => 'Vymazat';

  @override
  String get searchClearRecentsTitle => 'Vymazat nedávná hledání?';

  @override
  String get searchClearRecentsBody =>
      'Vymažou se z části Hledat i z hledání v části Prozkoumat.';

  @override
  String searchFillSuggestion(String title) {
    return 'Vložit „$title“ do vyhledávacího pole';
  }

  @override
  String get clearRecentSearches => 'Vymazat nedávná hledání';

  @override
  String get searchBackClears => 'Tlačítko Zpět vymaže hledání';

  @override
  String get letterGridSpace => 'Mezera';

  @override
  String get letterGridBackspace => 'Smazat znak';

  @override
  String get letterGridKeyboard => 'Systémová klávesnice';

  @override
  String get exploreFilters => 'Filtry';

  @override
  String exploreFiltersActive(int count) {
    return 'Filtry, aktivní: $count';
  }

  @override
  String get exploreGenre => 'Žánr';

  @override
  String get exploreYear => 'Rok';

  @override
  String get exploreRating => 'Hodnocení';

  @override
  String get exploreTitleLanguage => 'Jazyk názvů';

  @override
  String get exploreAnyGenre => 'Jakýkoli žánr';

  @override
  String get exploreAnyYear => 'Jakýkoli rok';

  @override
  String get exploreAnyRating => 'Jakékoli hodnocení';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ hvězd';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Jazyk: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Názvy: $language';
  }

  @override
  String get exploreClear => 'Vymazat';

  @override
  String get exploreDone => 'Hotovo';

  @override
  String get exploreRemoveFilter => 'Odstranit filtr';

  @override
  String get exploreTitleRomaji => 'Romaji';

  @override
  String get exploreTitleNative => 'Původní';

  @override
  String get exploreTrendingTvShows => 'Trendy mezi seriály';

  @override
  String get exploreAiringToday => 'Dnes se vysílá';

  @override
  String get exploreAnimeTrending => 'Aktuální trendy';

  @override
  String get exploreAnimeAiredRecently => 'Nově vysílané';

  @override
  String get exploreAnimeTopSeason => 'Nejlepší v této sezóně';

  @override
  String get exploreAnimeBestLastSeason => 'Nejlepší z minulé sezóny';

  @override
  String get exploreNeedsTmdbKey => 'Část Prozkoumat potřebuje klíč TMDB';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Filmy a seriály pocházejí z TMDB. Anime a Stremio klíč nepotřebují.';

  @override
  String get exploreRowFailed => 'Tuto sekci se nepodařilo načíst';

  @override
  String get exploreLoadFailed => 'Část Prozkoumat se nepodařilo načíst';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'S TMDB se nepodařilo spojit, takže nelze najít žádné zdroje';

  @override
  String get sourcesCached => 'V mezipaměti';

  @override
  String get sourcesOpensApp => 'Jiná aplikace';

  @override
  String get libraryHistory => 'Historie';

  @override
  String get libraryNoDownloadsHint =>
      'Stažené filmy a epizody se přehrávají tady, i offline.';

  @override
  String get libraryNoBookmarks => 'Zatím žádné záložky';

  @override
  String get libraryNoBookmarksHint =>
      'Přidejte titul do záložek na stránce s jeho podrobnostmi a objeví se tady.';

  @override
  String get libraryNoHistory => 'Zatím tu nic není';

  @override
  String get libraryNoHistoryHint => 'Co sledujete, se objeví tady.';

  @override
  String get libraryDownloadsFailed => 'Nepodařilo se načíst stažené soubory';

  @override
  String get libraryBookmarksFailed => 'Nepodařilo se načíst záložky';

  @override
  String get libraryHistoryFailed => 'Nepodařilo se načíst historii';

  @override
  String get bookmark => 'Záložka';

  @override
  String get settingsFullScreenLine =>
      'Aplikace vyplní obrazovku a přehrávač použije televizní rozložení. Pro počítače připojené k televizi.';

  @override
  String get settingsGeneralLine => 'Jazyk, úvodní karta, historie sledování';

  @override
  String get settingsSystemDefault => 'Podle systému';

  @override
  String get settingsWatchHistoryOn => 'Plní sekci „Pokračovat ve sledování“';

  @override
  String get searchChipSiteCheck => 'ověření';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, čeká se na ověření na webu';
  }

  @override
  String get searchCheckStateChecking => 'Automatické ověřování…';

  @override
  String get searchCheckStateOpening => 'Otevírání ověření…';

  @override
  String get sourcesOpen => 'Otevřít';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return 'Web $host toto připojení zablokoval; zkuste to bez VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return 'Web $host odpověděl chybou $status';
  }

  @override
  String get extensionNotHandled => 'Tento druh titulů nepodporuje';

  @override
  String sourcesOfSystem(String system) {
    return 'Zdroje $system';
  }

  @override
  String get sourcesAsking => 'Hledání v doplňcích…';

  @override
  String get sourcesSearchingLinks => 'Hledání zdrojů…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links zdrojů',
      many: '$links zdroje',
      few: '$links zdroje',
      one: '$links zdroj',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: 'z $addons doplňků',
      many: 'z $addons doplňku',
      few: 'ze $addons doplňků',
      one: 'z $addons doplňku',
    );
    return '$_temp0 $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nalezeno $count zdrojů',
      many: 'Nalezeno $count zdroje',
      few: 'Nalezeny $count zdroje',
      one: 'Nalezen $count zdroj',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count zdrojů',
      many: '$count zdroje',
      few: '$count zdroje',
      one: '$count zdroj',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count zdrojů',
      many: '$count zdroje',
      few: '$count zdroje',
      one: '$count zdroj',
    );
    return '$_temp0, nedostupné: $unavailable';
  }

  @override
  String sourcesWorking(int count) {
    return 'funkční: $count';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    return 'funkční: $working, nedostupné: $unavailable';
  }

  @override
  String sourcesUnavailable(int count) {
    return 'nedostupné: $count';
  }

  @override
  String get sourcesTopPick => 'Nejlepší volba';

  @override
  String sourcesReady(int count) {
    return 'Připraveno k přehrání ($count)';
  }

  @override
  String get sourcesTested => 'Otestované';

  @override
  String get sourcesDirect => 'Přímé';

  @override
  String get sourcesNoneForTitle => 'Pro tento titul žádné zdroje';

  @override
  String get sourcesWaiting => 'Čekání…';

  @override
  String sourcesBlocked(int status) {
    return 'Blokováno ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Nenalezeno ($status)';
  }

  @override
  String get sourcesUnreachable => 'Nedostupný';

  @override
  String get sourcesTimedOut => 'Čas vypršel';

  @override
  String get sourcesClearFilters => 'Vymazat filtry';

  @override
  String get sourcesEmptyNoneOn =>
      'Není zapnutý žádný doplněk ani scraper, který hledá zdroje. Přidejte nějaký v části Rozšíření.';

  @override
  String get sourcesEmptyNoId =>
      'Tento titul nemá ID TMDB ani IMDb, takže nelze najít žádné zdroje';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Žádný z vašich doplňků nemá zdroje pro tento druh titulu.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Žádný z vašich scraperů nemá zdroje pro tento druh titulu.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Žádný z vašich doplňků ani scraperů nemá zdroje pro tento druh titulu.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Žádný doplněk nevrátil zdroje pro tento titul.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Žádný doplněk ani scraper nevrátil zdroje pro tento titul.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Všechny doplňky selhaly. Zkontrolujte připojení nebo doplňky aktualizujte.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Všechny doplňky i scrapery selhaly. Zkontrolujte připojení nebo aktualizujte rozšíření.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'Nenalezeny žádné zdroje. Doplňky, které selhaly: $failed z $total.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'Nenalezeny žádné zdroje. Doplňky a scrapery, které selhaly: $failed z $total.';
  }

  @override
  String get bookmarkRemoved => 'Odstraněno ze záložek';

  @override
  String get libraryUndo => 'Vrátit zpět';

  @override
  String get libraryCantOpen => 'Tento titul odsud nelze otevřít.';

  @override
  String get libraryRemoveFailed => 'Nepodařilo se odstranit. Zkuste to znovu.';

  @override
  String get libraryStillLoading =>
      'Rozšíření se ještě načítají. Zkuste to za chvíli znovu.';

  @override
  String get historyTitle => 'Historie sledování';

  @override
  String get historyOff =>
      'Historie sledování je vypnutá, takže se nic nového nepřidává.';

  @override
  String get libraryDownloadQueue => 'Fronta stahování';

  @override
  String get libraryInProgress => 'Probíhá';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'stahuje se: $countString';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 've frontě: $countString';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'čeká: $countString';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'pozastaveno: $countString';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'selhalo: $countString';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'hotovo: $countString';
  }

  @override
  String get libraryStatusQueued => 'Ve frontě';

  @override
  String get libraryStatusStarting => 'Spouštění';

  @override
  String get libraryStatusWaiting => 'Čeká';

  @override
  String get libraryReasonNoSpace => 'Nedostatek místa';

  @override
  String get libraryReasonConnection => 'Spojení bylo přerušeno';

  @override
  String get libraryReasonNoAccess => 'Ke složce není přístup';

  @override
  String get libraryReasonLink => 'Odkaz už nefunguje';

  @override
  String get libraryReasonNoLink => 'Nenalezen žádný zdroj';

  @override
  String get libraryFindsLink => 'Hledání nového odkazu';

  @override
  String get libraryReasonUnsupported => 'Tento druh nelze uložit';

  @override
  String get libraryFileGone => 'Soubor nenalezen. Byl přesunut nebo smazán.';

  @override
  String get libraryFileOutOfReach =>
      'Složka není dostupná. Je karta nebo disk připojený?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Zobrazit epizody';

  @override
  String get libraryHideEpisodes => 'Skrýt epizody';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / asi $total';
  }

  @override
  String librarySizeGb(String size) {
    return '$size GB';
  }

  @override
  String librarySizeMb(String size) {
    return '$size MB';
  }

  @override
  String librarySizeAbout(String size) {
    return 'Asi $size';
  }

  @override
  String get settingsGroupPreferences => 'Předvolby';

  @override
  String get settingsGroupApp => 'Aplikace';

  @override
  String get settingsSkystreamLine => 'Repozitáře a jejich rozšíření';

  @override
  String get settingsNuvioLine => 'Scrapery, které hledají zdroje';

  @override
  String get settingsStremioLine => 'Katalogy, zdroje a titulky';

  @override
  String get settingsAppLine => 'Možnosti pro vývojáře';

  @override
  String get settingsAboutLine => 'Vývojář, komunita, verze';

  @override
  String get settingsNotSaved =>
      'Změnu se nepodařilo uložit. Platí, dokud aplikaci nezavřete.';

  @override
  String get settingsSkystream => 'Poskytovatelé SkyStream';

  @override
  String get settingsApp => 'Data a vývoj';

  @override
  String sourceNumber(int number) {
    return 'Zdroj $number';
  }

  @override
  String get librarySelect => 'Vybrat';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Vybráno: $countString';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Vybráno $selectedString z $countString';
  }

  @override
  String get librarySelectAll => 'Vybrat vše';

  @override
  String get libraryDeselectAll => 'Odznačit vše';

  @override
  String get libraryCancelSelection => 'Zrušit výběr';

  @override
  String get librarySelectDone => 'Hotovo';

  @override
  String get libraryDeleteSelected => 'Smazat vybrané';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Smazat ($countString)';
  }

  @override
  String get libraryDeleteOne => 'Smazat tento stažený soubor?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Smazat $countString epizod?',
      many: 'Smazat $countString epizody?',
      few: 'Smazat $countString epizody?',
      one: 'Smazat $countString epizodu?',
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
      other: 'Smazat $countString stažených souborů?',
      many: 'Smazat $countString staženého souboru?',
      few: 'Smazat $countString stažené soubory?',
      one: 'Smazat $countString stažený soubor?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return 'Z tohoto zařízení se smaže „$name“.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Smažou se z tohoto zařízení.',
      many: 'Smažou se z tohoto zařízení.',
      few: 'Smažou se z tohoto zařízení.',
      one: 'Smaže se z tohoto zařízení.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Uvolní se tím $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'Smaže se, co je už stažené: $name.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Smažou se už stažené části.',
      many: 'Smažou se už stažené části.',
      few: 'Smažou se už stažené části.',
      one: 'Smaže se už stažená část.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Odstranit ze seznamu?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Soubory už na svém místě nejsou.',
      many: 'Soubory už na svém místě nejsou.',
      few: 'Soubory už na svém místě nejsou.',
      one: 'Soubor už na svém místě není.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Soubory teď nejsou dostupné, takže zůstanou, kde jsou.',
      many: 'Soubory teď nejsou dostupné, takže zůstanou, kde jsou.',
      few: 'Soubory teď nejsou dostupné, takže zůstanou, kde jsou.',
      one: 'Soubor teď není dostupný, takže zůstane, kde je.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Nepodařilo se smazat: $name';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nepodařilo se smazat $count stažených souborů',
      many: 'Nepodařilo se smazat $count staženého souboru',
      few: 'Nepodařilo se smazat $count stažené soubory',
      one: 'Nepodařilo se smazat $count stažený soubor',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Soubory zůstávají, kde jsou. Odstranit je jen ze seznamu?',
      many: 'Soubory zůstávají, kde jsou. Odstranit je jen ze seznamu?',
      few: 'Soubory zůstávají, kde jsou. Odstranit je jen ze seznamu?',
      one: 'Soubor zůstává, kde je. Odstranit ho jen ze seznamu?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Ponechat';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count stažených souborů zůstává v seznamu. Jejich složky teď nejsou dostupné.',
      many:
          '$count staženého souboru zůstává v seznamu. Jejich složky teď nejsou dostupné.',
      few:
          '$count stažené soubory zůstávají v seznamu. Jejich složky teď nejsou dostupné.',
      one:
          '$count stažený soubor zůstává v seznamu. Jeho složka teď není dostupná.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count stažených souborů se nepodařilo smazat a zůstává v seznamu.',
      many:
          '$count staženého souboru se nepodařilo smazat a zůstává v seznamu.',
      few: '$count stažené soubory se nepodařilo smazat a zůstávají v seznamu.',
      one: '$count stažený soubor se nepodařilo smazat a zůstává v seznamu.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'Zatím to nelze odstranit. Zkuste to za chvíli znovu.';

  @override
  String get libraryDeleted => 'Smazáno';

  @override
  String get libraryCancelDownload => 'Zrušit stahování';

  @override
  String get libraryCancelQuestion => 'Zrušit toto stahování?';

  @override
  String libraryCancelBody(String size) {
    return 'Už stažená část ($size) se smaže.';
  }

  @override
  String get libraryDownloadFailed => 'Stahování selhalo';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nepodařilo se spustit $count stahování. Zkuste to znovu.',
      many: 'Nepodařilo se spustit $count stahování. Zkuste to znovu.',
      few: 'Nepodařilo se spustit $count stahování. Zkuste to znovu.',
      one: 'Stahování se nepodařilo spustit. Zkuste to znovu.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'Spustí se, až skončí jiné stahování.';

  @override
  String get libraryWaits => 'Bude pokračovat samo.';

  @override
  String get libraryWaitsNetwork => 'Bez připojení. Bude pokračovat samo.';

  @override
  String get libraryWaitsBusy => 'Web je vytížený. Bude pokračovat samo.';

  @override
  String get libraryOnlyWhileOpen =>
      'Stahuje se, jen když je SkyStream otevřený.';

  @override
  String get libraryReasonTooLarge =>
      'Na tento disk nelze uložit soubory nad 4 GB';

  @override
  String librarySpeedKb(String size) {
    return '$size KB/s';
  }

  @override
  String librarySpeedMb(String size) {
    return '$size MB/s';
  }

  @override
  String libraryTimeHours(String hours, String minutes) {
    return '$hours h $minutes min';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes min';
  }

  @override
  String get libraryTimeSoon => 'méně než minuta';

  @override
  String get libraryPauseAll => 'Pozastavit vše';

  @override
  String get libraryResumeAll => 'Obnovit vše';

  @override
  String get libraryDownloadAgain => 'Stáhnout znovu';

  @override
  String get libraryWaitingNetwork => 'Bez připojení';

  @override
  String get libraryWaitingBusy => 'Web je vytížený';

  @override
  String libraryTimeLeft(String time) {
    return 'Zbývá $time';
  }

  @override
  String get playerReasonUnsupported =>
      'tento druh zdroje na tomto zařízení nelze přehrát';

  @override
  String get homePreviousSlide => 'Předchozí snímek';

  @override
  String get homeNextSlide => 'Další snímek';

  @override
  String get bookmarkAdded => 'Přidáno do záložek';

  @override
  String syncedRemoved(String title) {
    return 'Odstraněno ze služby Trakt: $title';
  }

  @override
  String get exploreSource => 'Zdroj obsahu';

  @override
  String get exploreSourceMovies => 'Filmy a seriály';

  @override
  String get exploreSourceMoviesFrom => 'Filmy a seriály z TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Anime ze služby AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Zdroj obsahu: $source';
  }

  @override
  String get exploreFilterOn => 'filtr zapnutý';

  @override
  String get searchProvidersNone => 'Žádný poskytovatel nenalezen';

  @override
  String get homeRefresh => 'Načíst znovu';

  @override
  String get exploreHeroFailed => 'Tyto tituly se nepodařilo načíst';

  @override
  String get exploreNothingMatches => 'Těmto filtrům nic neodpovídá';

  @override
  String get exploreNothingHere => 'Teď tu nic není';

  @override
  String get settingsGroupAccounts => 'Účty a síť';

  @override
  String get settingsLinkElsewhere =>
      'Otevřete tuto adresu v telefonu nebo počítači';

  @override
  String get settingsLinkNotOpened => 'Tuto adresu se nepodařilo otevřít';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'Epizoda $number';
  }

  @override
  String get titleEpisodeNoName => 'Epizoda';

  @override
  String titleEpisodesInRange(String range) {
    return 'Epizody $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Hodnocení $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minut',
      many: '$count minuty',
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
      other: 'Zbývá $count minut',
      many: 'Zbývá $count minuty',
      few: 'Zbývají $count minuty',
      one: 'Zbývá $count minuta',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return 'Přehrávač $player není nainstalovaný, proto se použil vestavěný přehrávač.';
  }

  @override
  String titlePlayerFailed(String player) {
    return 'Přehrávač $player to nedokázal otevřít, proto se použil vestavěný přehrávač.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return 'Přehrávač $player tento zdroj možná nepřehraje.';
  }

  @override
  String get sourcesRefresh => 'Načíst znovu';

  @override
  String get sourcesDetails => 'Podrobnosti';

  @override
  String get sourcesDetailsHide => 'Skrýt';

  @override
  String sourcesStatusAddons(int count) {
    return 'Stav doplňků · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Scrapery Nuvio · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Doplňky a scrapery · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'Vyzkoušená ID: $ids';
  }

  @override
  String get sourcesCopy => 'Kopírovat';

  @override
  String get sourcesCopied => 'Diagnostika zkopírována';

  @override
  String get sourcesWhy => 'Proč?';

  @override
  String get sourcesNoLink => 'Tento zdroj nemá použitelný odkaz.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Nepodařilo se otevřít: $name.';
  }

  @override
  String get seasonSpecials => 'Speciály';

  @override
  String get libraryNoticeRunning => 'Stahování';

  @override
  String get libraryNoticeFinished => 'Staženo';

  @override
  String get libraryNoticeStopped =>
      'Zastaveno. Pro pokračování otevřete SkyStream.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Společné promítání';

  @override
  String get partyStart => 'Zahájit společné promítání';

  @override
  String get partyAbout =>
      'Každý přehrává film ze svých rozšíření. Společné máte místo ve filmu, pauzu i chat.';

  @override
  String get partyCode => 'Kód pozvánky';

  @override
  String get partyShare => 'Sdílet';

  @override
  String partyInvitation(String title, String code) {
    return 'Podívej se se mnou na „$title“ v aplikaci SkyStream. Otevři Nastavení, zvol „Přidat se pomocí kódu“ a zadej $code.';
  }

  @override
  String get partyHere => 'Právě tady';

  @override
  String get partyInvite => 'Pozvat';

  @override
  String get partyChat => 'Chat';

  @override
  String partyYou(String name) {
    return '$name (vy)';
  }

  @override
  String get partyGuest => 'Host';

  @override
  String get partyHost => 'Hostitel';

  @override
  String get partyReady => 'Připraveno';

  @override
  String get partyLooking => 'Hledá zdroj';

  @override
  String get partyNoSource => 'Zdroj nenalezen';

  @override
  String get partyAway => 'Na chvíli pryč';

  @override
  String get partyTogether => 'Spustit společně';

  @override
  String get partyHostStarts => 'Film spustí hostitel.';

  @override
  String get partyComeBack => 'Zpět k filmu';

  @override
  String get partyMissing =>
      'Není v žádném z vašich rozšíření. Vyberte zdroj ručně a film se spustí na stejném místě jako u ostatních.';

  @override
  String get partyByHand =>
      'Vyberte zdroj a film se spustí na stejném místě jako u ostatních.';

  @override
  String get partyEveryone => 'Pozastavit může každý';

  @override
  String get partyLeave => 'Opustit promítání';

  @override
  String get partyName => 'Vaše jméno';

  @override
  String get partyJoin => 'Přidat se pomocí kódu';

  @override
  String get partyJoinLine =>
      'Dívejte se společně s někým, kdo pořádá společné promítání';

  @override
  String get partyJoinNow => 'Přidat se';

  @override
  String get partyCodeWrong => 'Kód má osm znaků: písmena a číslice.';

  @override
  String get partyConnecting => 'Připojování…';

  @override
  String get partyAgain => 'Obnovování připojení…';

  @override
  String get partyNotThere =>
      'Promítání s tímto kódem neexistuje. Možná už skončilo.';

  @override
  String get partyFull => 'Na tomto promítání už není místo.';

  @override
  String get partyTooMany => 'Příliš mnoho pokusů. Zkuste to znovu za hodinu.';

  @override
  String get partyClosed =>
      'Společné promítání teď není k dispozici. Zkuste to později.';

  @override
  String get partyOffline =>
      'K promítání se nelze připojit. Zkontrolujte připojení.';

  @override
  String get partyOver => 'Promítání skončilo.';

  @override
  String get partyMessage => 'Zpráva';

  @override
  String get partySend => 'Odeslat';

  @override
  String get partyNoMessages => 'Zatím žádné zprávy';

  @override
  String partyPaused(String name) {
    return 'Pozastaveno pro všechny: $name';
  }

  @override
  String get partyYouPaused => 'Pozastaveno pro všechny: vy';

  @override
  String partyWaitingFor(String name) {
    return 'Čekáme na: $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Čekáme na $count lidí',
      many: 'Čekáme na $count člověka',
      few: 'Čekáme na $count lidi',
      one: 'Čekáme na jednoho člověka',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Je tady $count lidí',
      many: 'Je tady $count člověka',
      few: 'Jsou tady $count lidé',
      one: 'Je tady jeden člověk',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Pozastavit může jen hostitel';

  @override
  String get partyOnlyHostJumps => 'Posouvat přehrávání může jen hostitel';

  @override
  String get partyOnlyHostPicks => 'Vybírat, co se přehrává, může jen hostitel';

  @override
  String get partyGoesOn => 'Stále se účastníte společného promítání.';

  @override
  String partySwitch(String title) {
    return 'Přepnout na „$title“';
  }

  @override
  String get partyNoSwitch => 'Jiný film teď vybrat nelze.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Možnosti, titulky: $track';
  }

  @override
  String get playerSeekBar => 'Posuvník přehrávání';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hodin',
      many: '$count hodiny',
      few: '$count hodiny',
      one: '$count hodina',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minut',
      many: '$count minuty',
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
      many: '$count sekundy',
      few: '$count sekundy',
      one: '$count sekunda',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time, celkem: $length';
  }

  @override
  String get playerShowControls => 'Zobrazit ovládání';

  @override
  String get playerNextEpisode => 'Další epizoda';

  @override
  String playerNextEpisodeIn(int count) {
    return 'Další epizoda za $count s';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'Spustí se sama za $count sekund';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Přeskočí $count fillerových epizod',
      many: 'Přeskočí $count fillerové epizody',
      few: 'Přeskočí $count fillerové epizody',
      one: 'Přeskočí $count fillerovou epizodu',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Změnu se nepodařilo uložit.';

  @override
  String get settingsPlayerLine => 'Gesta, přehrávání, kvalita, tlačítka';

  @override
  String get settingsPlayerGestures => 'Dotyková gesta';

  @override
  String get settingsPlayerPlayback => 'Přehrávání';

  @override
  String get settingsPlayerControls => 'Ovládání';

  @override
  String get settingsMaximumVolume => 'Maximální hlasitost';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent % · hlasitější než originál';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent % · bez zesílení';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Nad 100 % přehrávač zesílí zvuk oproti nahrávce. Tiché filmy budou hlasitější, hlasité mohou být zkreslené.';

  @override
  String get settingsQualityFilter => 'Režim filtru kvality';

  @override
  String get settingsQualityFilterAll => 'Zobrazit vše (jen seřadit)';

  @override
  String get settingsQualityFilterAllLine =>
      'Zdroje se seřadí podle vaší preference kvality, ale žádné se neskryjí.';

  @override
  String get settingsQualityFilterHideBelow => 'Skrýt zdroje pod preferencí';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Zobrazí se jen zdroje ve vaší preferované kvalitě nebo vyšší. Pokud žádný nevyhovuje, zobrazí se všechny.';

  @override
  String get settingsQualityFilterHideAbove => 'Skrýt zdroje nad preferencí';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Zobrazí se jen zdroje ve vaší preferované kvalitě nebo nižší (úspora dat). Pokud žádný nevyhovuje, zobrazí se všechny.';

  @override
  String get settingsQualityFilterNote =>
      'Hranici tohoto filtru určuje preference kvality (Wi-Fi / mobilní data).';

  @override
  String get settingsSubtitlesLine =>
      'Výchozí titulky, velikost, barva, pozice';

  @override
  String get settingsSubtitlesAppearance => 'Vzhled';

  @override
  String get settingsSubtitlesPreview => 'Náhled titulků';

  @override
  String get settingsNetworkLine => 'DNS přes HTTPS, proxy GitHubu';

  @override
  String get settingsDnsLine =>
      'Vyhledává adresy webů přes šifrované připojení, v celé aplikaci i v jejích rozšířeních.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · neodpovídá, používá se DNS vašeho zařízení';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Zadejte adresu, která začíná na https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return 'Server $host neodpovídá.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return 'Server $host odpovídá, ale ne jako server DNS přes HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return 'Server $host odmítá této aplikaci odpovídat.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · blokuje reklamy';
  }

  @override
  String get settingsSaveAnyway => 'Přesto uložit';

  @override
  String get libraryFolder => 'Složka pro stahování';

  @override
  String get libraryFolderUsual => 'Složka stažených souborů v zařízení';

  @override
  String get libraryFolderOther => 'Jiná složka';

  @override
  String get libraryFolderOtherHint => 'Na kartě, disku nebo jinde';

  @override
  String get libraryFolderNote =>
      'Videa se tam ukládají do složky Skystream. Co už je stažené, zůstane, kde je.';

  @override
  String get libraryFolderTrying =>
      'Kontroluje se, zda tam aplikace může ukládat…';

  @override
  String get libraryFolderFull => 'V této složce už není místo.';

  @override
  String get libraryFolderNotAllowed =>
      'Aplikace tam nemá povoleno ukládat. Můžete to změnit v nastavení zařízení.';

  @override
  String get libraryFolderUnwritable =>
      'Do této složky aplikace nemůže ukládat. Vyberte prosím jinou.';

  @override
  String get libraryFolderGone =>
      'Tato složka není dostupná. Je její disk nebo karta stále připojená?';

  @override
  String get libraryFolderNoWindow => 'Na tomto zařízení nelze složku vybrat.';

  @override
  String get libraryParallel => 'Souběžná stahování';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count najednou',
      many: '$count najednou',
      few: '$count najednou',
      one: 'Po jednom',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Připojení na jedno stahování';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count připojení',
      many: '$count připojení',
      few: '$count připojení',
      one: 'Jedno připojení',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Více připojení může být rychlejší. Některé weby povolují jen jedno.';

  @override
  String get searchMoviesAndShows => 'Filmy a seriály';

  @override
  String searchIn(String what) {
    return 'Rozsah hledání: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count poskytovatelů',
      many: '$count poskytovatele',
      few: '$count poskytovatelé',
      one: '$count poskytovatel',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count odpovědělo',
      many: '$count odpovědělo',
      few: '$count odpověděli',
      one: '$count odpověděl',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'všichni odpověděli',
      many: 'všichni odpověděli',
      few: 'všichni odpověděli',
      one: 'odpověděl',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selhalo',
      many: '$count selhalo',
      few: '$count selhali',
      one: '$count selhal',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ověření na webech',
      many: '$count ověření na webu',
      few: '$count ověření na webech',
      one: '$count ověření na webu',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Hledání…';

  @override
  String get searchOneSiteCheck => 'Čeká se na ověření na webu';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count výsledků',
      many: '$count výsledku',
      few: '$count výsledky',
      one: '$count výsledek',
    );
    return 'Zatím $_temp0';
  }

  @override
  String get gridAddonGone =>
      'Tento doplněk je vypnutý, nebo už není nainstalovaný';

  @override
  String get gridManageAddons => 'Spravovat doplňky';

  @override
  String get exploreSourceStremioFrom => 'Katalogy z vašich doplňků';

  @override
  String get exploreStremio => 'Prozkoumat Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count doplňků',
      many: '$count doplňku',
      few: '$count doplňky',
      one: '$count doplněk',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count katalogů',
      many: '$count katalogu',
      few: '$count katalogy',
      one: '$count katalog',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Žádný z vašich doplňků zatím nemá zdroje. K přehrávání nainstalujte takový, který je má.';

  @override
  String get exploreNoAddons => 'Zatím žádné doplňky';

  @override
  String get exploreNoAddonsHint =>
      'Nainstalujte doplněk Cinemeta s katalogy a potom doplněk, který má zdroje.';

  @override
  String get exploreNoCatalogs => 'Žádné katalogy k procházení';

  @override
  String get exploreNoCatalogsHint =>
      'Žádný z vašich doplňků katalog nemá. Cinemeta ano.';

  @override
  String get exploreCatalogsEmpty => 'Vaše katalogy jsou teď prázdné';

  @override
  String get exploreSearchNone => 'Nebyly nalezeny žádné výsledky';

  @override
  String get exploreSearchNoneHint =>
      'Zkuste jiný název nebo zkontrolujte pravopis.';

  @override
  String homeCheckRunning(String site) {
    return 'Automatické ověřování na webu $site…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'V tomto zdroji nelze posouvat. Přehrává se jen od začátku.';

  @override
  String get playerMinuteMissing => 'V tomto videu chybí asi minuta záznamu.';

  @override
  String get playerSubtitlesNotLoaded => 'Tyto titulky se nepodařilo načíst.';

  @override
  String get playerAudioNotPlayable => 'Tuto zvukovou stopu nelze přehrát.';

  @override
  String get playerReasonUndecodable =>
      'toto zařízení neumí přehrát tento formát videa';

  @override
  String get settingsDefaultPlayerNote =>
      'Jiný přehrávač už musí být nainstalovaný. Co v něm sledujete, se do historie nepřidá.';

  @override
  String get settingsLinkQrCode => 'QR kód této adresy';

  @override
  String get accountSubtitleServices => 'Služby titulků';

  @override
  String get accountBuiltIn => 'Vestavěný přístup';

  @override
  String get accountOwnKey => 'Vlastní API klíč';

  @override
  String get accountKeySaved => 'API klíč je uložen';

  @override
  String get accountNotSet => 'Nenastaveno';

  @override
  String accountSignedInAs(String name) {
    return 'Přihlášený účet: $name';
  }

  @override
  String accountSetUp(String service) {
    return 'Služba $service je nastavená.';
  }

  @override
  String get accountKeyOptional => 'API klíč (volitelný)';

  @override
  String get accountKeyNeeded => 'Zadejte svůj API klíč.';

  @override
  String get accountBothOrNeither => 'Vyplňte jméno i heslo, nebo ani jedno.';

  @override
  String get accountShowPassword => 'Zobrazit heslo';

  @override
  String get accountCreate => 'Vytvořit účet';

  @override
  String get accountGetKey => 'Získat klíč';

  @override
  String get accountSubDlFetch =>
      'Nebo se přihlaste a klíč se načte sám. Vaše heslo se neuchovává.';

  @override
  String accountKeyUnknown(String service) {
    return 'Služba $service tento klíč nezná. Zkopírujte ho ze svého účtu znovu.';
  }

  @override
  String accountSignInRefused(String service) {
    return 'Služba $service toto jméno nebo heslo nepřijímá.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Tento účet $service zatím nemá klíč. Vytvořte si ho na webu služby.';
  }

  @override
  String accountNoAnswer(String service) {
    return 'Služba $service není dostupná. Zkontrolujte připojení.';
  }

  @override
  String accountPause(String service) {
    return 'Služba $service žádá o přestávku. Zkuste to znovu později.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other:
          'Služba $service žádá o přestávku. Zkuste to znovu za $minutes minut.',
      many:
          'Služba $service žádá o přestávku. Zkuste to znovu za $minutes minuty.',
      few:
          'Služba $service žádá o přestávku. Zkuste to znovu za $minutes minuty.',
      one: 'Služba $service žádá o přestávku. Zkuste to znovu za minutu.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return 'Služba $service místo dat vrátila webovou stránku. Možná ji blokuje vaše síť nebo ověření proti robotům. Zkuste jinou síť.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return 'Služba $service místo dat vrátila webovou stránku. Možná ji blokuje vaše síť nebo ověření proti robotům. Zkuste jinou síť, nebo v části Nastavení › Síť zapněte DNS přes HTTPS.';
  }

  @override
  String accountUnreadable(String service) {
    return 'SkyStream nerozumí odpovědi služby $service.';
  }

  @override
  String get accountUnprotected =>
      'Chráněné úložiště tohoto počítače nepřijímá přihlašovací údaje aplikace SkyStream. Uchovávají se v jejím souboru s nastavením, kde je mohou číst jiné programy.';

  @override
  String get settingsIntegrations => 'Integrace a metadata';

  @override
  String get settingsIntegrationsLine => 'Klíč TMDB, tlačítka přeskočení';

  @override
  String get settingsMetadata => 'Metadata';

  @override
  String get settingsSkipping => 'Tlačítka přeskočení';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine => 'Najde úvod a závěr anime · Beta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Najde úvod seriálů · Beta';

  @override
  String get accountTmdbKey => 'API klíč TMDB';

  @override
  String get accountTmdbNuvio => 'Používá se klíč pro Nuvio';

  @override
  String get accountTmdbMissing =>
      'Nenastaveno. Je potřeba pro část Prozkoumat a pro plakáty.';

  @override
  String get accountTmdbHelp =>
      'Filmy a seriály v části Prozkoumat, plakáty a popisy pocházejí z TMDB. Vlastní klíč je zdarma.';

  @override
  String get accountTmdbLongToken =>
      'Toto je dlouhý přístupový token TMDB. Zkopírujte místo něj kratší API klíč.';

  @override
  String get accountTmdbEnter => 'Zadat klíč TMDB';

  @override
  String get accountNuvioTmdbKey => 'Odstranit klíč TMDB pro Nuvio';

  @override
  String get accountNuvioTmdbKeyLine => 'Dříve uložený pro pluginy Nuvio';

  @override
  String get accountNuvioTmdbRemove => 'Odstranit klíč TMDB pro Nuvio?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Pluginy Nuvio pak budou používat stejný klíč jako zbytek aplikace.';

  @override
  String accountSignInEnded(String service) {
    return 'Přihlášení ke službě $service skončilo.';
  }

  @override
  String get accountSignInAgain =>
      'Přihlaste se znovu v části Nastavení › Účty.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Evidence zhlédnutého';

  @override
  String get accountSectionLine =>
      'Titulky, evidence zhlédnutého, Debrid a další';

  @override
  String get accountConnected => 'Propojeno';

  @override
  String get accountNotConnected => 'Nepropojeno';

  @override
  String get accountEnded => 'Přihlášení skončilo. Přihlaste se znovu.';

  @override
  String get accountStuck =>
      'SkyStream nemůže přečíst přihlašovací údaje. Zkuste to znovu, nebo se znovu přihlaste.';

  @override
  String get accountStuckKeyring =>
      'SkyStream nemůže přečíst přihlašovací údaje. Odemkněte klíčenku, nebo se znovu přihlaste.';

  @override
  String accountConnect(String service) {
    return 'Propojit službu $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Otevřete stránku služby $service a povolte tam SkyStream. Kód se vyplní sám.';
  }

  @override
  String get accountCodeHelpScan => 'Nebo naskenujte QR kód telefonem.';

  @override
  String get accountCodeHelpTv =>
      'Naskenujte QR kód telefonem, nebo na libovolném zařízení přejděte na adresu a zadejte kód. Pak tam povolte SkyStream.';

  @override
  String accountCodeOpen(String site) {
    return 'Otevřít $site';
  }

  @override
  String get accountCodeCopy => 'Kopírovat kód';

  @override
  String get accountCodeAsking => 'Získávání kódu…';

  @override
  String accountCodeWaiting(String service) {
    return 'Čeká se na službu $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return 'Služba $service není dostupná. Další pokus…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Prohlížeč se neotevřel. Na libovolném zařízení přejděte na $address a zadejte kód.';
  }

  @override
  String get accountCodeExpired => 'Platnost kódu vypršela.';

  @override
  String get accountCodeNew => 'Získat nový kód';

  @override
  String accountDeclined(String service) {
    return 'Ve službě $service byl přístup odmítnut.';
  }

  @override
  String accountReadOnly(String service) {
    return 'Služba $service povolila jen čtení, takže se nic nepodařilo odeslat. Povolte aplikaci SkyStream i zápis.';
  }

  @override
  String accountWrongApp(String service) {
    return 'Služba $service tuto verzi aplikace SkyStream nepřijímá. Může pomoct aktualizace.';
  }

  @override
  String get accountNotKept =>
      'Toto zařízení nedokázalo uložit přihlašovací údaje, takže služba není propojená.';

  @override
  String get accountNoOwnBrowser =>
      'Vlastní prohlížeč aplikace SkyStream nelze spustit.';

  @override
  String get accountNoOwnBrowserWindows =>
      'Vlastní prohlížeč aplikace SkyStream nelze spustit. Ve Windows 10 potřebuje WebView2 Runtime od Microsoftu.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Službu $service se nepodařilo propojit';
  }

  @override
  String accountIsConnected(String service) {
    return 'Služba $service je propojená.';
  }

  @override
  String get accountDisconnect => 'Odpojit';

  @override
  String accountDisconnectAsk(String service) {
    return 'Odpojit službu $service?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'Vaše zhlédnuté tituly ve službě $service zůstanou.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count zhlédnutí ještě nebylo odesláno a ztratí se.',
      many: '$count zhlédnutí ještě nebylo odesláno a ztratí se.',
      few: '$count zhlédnutí ještě nebyla odeslána a ztratí se.',
      one: 'Jedno zhlédnutí ještě nebylo odesláno a ztratí se.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Vaše přihlášení ke službě $service skončilo';
  }

  @override
  String accountStuckTitle(String service) {
    return 'Přihlašovací údaje ke službě $service nelze přečíst';
  }

  @override
  String accountRenewBody(String service) {
    return 'Přihlaste se znovu, aby se zhlédnuté tituly dál synchronizovaly. Pokud službu $service odpojíte, dosavadní v ní zůstanou.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count zhlédnutí ještě nebylo odesláno. Odpojením se ztratí.',
      many: '$count zhlédnutí ještě nebylo odesláno. Odpojením se ztratí.',
      few: '$count zhlédnutí ještě nebyla odeslána. Odpojením se ztratí.',
      one: 'Jedno zhlédnutí ještě nebylo odesláno. Odpojením se ztratí.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Přihlásit se znovu';

  @override
  String get playerTooHeavy =>
      'Toto video je pro toto zařízení příliš náročné.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Toto video je pro toto zařízení příliš náročné. Méně náročné: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'připojení není bezpečné, zkontrolujte datum a čas v zařízení';

  @override
  String get playerReasonLinkGone => 'odkaz už nefunguje';

  @override
  String get playerPanelSourceSoftware => 'Dekódováno softwarově';

  @override
  String get playerPanelSourceChecked => 'Ověření na webu proběhlo';

  @override
  String get playerPanelAudioUnread => 'Zvukové stopy se nepodařilo načíst';

  @override
  String get playerPanelAudioDelayKept => 'Zapamatováno pro tento titul';

  @override
  String get playerPanelTrackForced => 'Vynucené';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'Komentář';

  @override
  String get playerPanelSubtitleFailed => 'Nepodařilo se načíst · Zkusit znovu';

  @override
  String get playerPanelSubtitleUnread => 'Titulky se nepodařilo načíst';

  @override
  String get playerPanelSubtitleNoEpisode => 'Tato epizoda v souboru není';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Toto zařízení nemá aplikaci pro výběr souborů';

  @override
  String get playerPanelSubtitleSecond => 'Druhé titulky';

  @override
  String get playerSearchAllLanguages => 'Všechny jazyky';

  @override
  String get playerStyleStyled => 'Stylované titulky';

  @override
  String get playerStyleAsMade => 'Podle autora';

  @override
  String get playerStyleMine => 'Můj styl';

  @override
  String get playerStatsEngine => 'Jádro';

  @override
  String get playerStatsPicture => 'Obraz';

  @override
  String get playerStatsVideo => 'Video';

  @override
  String get playerStatsHardware => 'hardwarově';

  @override
  String get playerStatsSoftware => 'softwarově';

  @override
  String get playerStatsBuffer => 'Vyrovnávací paměť';

  @override
  String get playerStatsDropped => 'Zahozené snímky';

  @override
  String get playerStatsRow => 'Statistiky přehrávání';

  @override
  String get playerStatsRowLine =>
      'Zobrazí přes film dekodér, datový tok, vyrovnávací paměť a zahozené snímky';

  @override
  String get playerSeekPicturesRow => 'Náhledy na posuvníku přehrávání';

  @override
  String get playerSubtitleLanguageAuto =>
      'Jazyk aplikace, nebo angličtina, pokud v něm titulky nejsou';

  @override
  String playerStartupTrying(String source) {
    return 'Zkouší se $source';
  }

  @override
  String get playerStartupChecking => 'Kontrola zdrojů…';

  @override
  String get playerStartupHeld => 'Vyberte zdroj';

  @override
  String get playerStartupChooseFile => 'Vyberte soubor';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count souborů',
      many: '$count souboru',
      few: '$count soubory',
      one: '$count soubor',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Zkusit znovu';

  @override
  String get playerStartupElsewhere => 'Jiný přehrávač';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Otevřít v přehrávači $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return 'Přehrávač $player neumí odeslat $headers, což tento zdroj může potřebovat.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return 'Přehrávač $player začne od začátku.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return 'Přehrávač $player na tomto zařízení není.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return 'Přehrávač $player odkaz neotevřel.';
  }

  @override
  String get nuvioSearchForStreams => 'Hledat zdroje';

  @override
  String get stremioSearchAddons => 'Hledat v doplňcích';

  @override
  String sourcesDebridSending(String service) {
    return 'Odesílání odkazu magnet do služby $service…';
  }

  @override
  String get sourcesDebridReading => 'Čtení obsahu torrentu…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: příprava…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: stahování $percent %';
  }

  @override
  String get sourcesDebridUnlocking => 'Odemykání přímého odkazu…';

  @override
  String get titleForgetFailed =>
      'Tento titul se nepodařilo odstranit z historie';

  @override
  String get titleStillLoading => 'Stále se načítá. Trvá to déle než obvykle.';

  @override
  String get titleOpening => 'Otevírání…';

  @override
  String get titleBookmarked => 'V záložkách';

  @override
  String get titleNameCopied => 'Zkopírováno do schránky';

  @override
  String titleRuntimeShort(int count) {
    return '$count min';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours h';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return '$season. řada, epizoda $number';
  }

  @override
  String get titleNextEpisode => 'Další epizoda';

  @override
  String titleAirsIn(String episode) {
    return '$episode se vysílá za';
  }

  @override
  String get titleAiringNow => 'Právě se vysílá';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days dní',
      many: '$days dne',
      few: '$days dny',
      one: '$days den',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours h';
  }

  @override
  String get titleSortAscending => 'Řazení epizod: vzestupně';

  @override
  String get titleSortDescending => 'Řazení epizod: sestupně';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Epizody $from až $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, změnit rozsah';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label speciál $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'Speciál $episode';
  }

  @override
  String get titleMarkWatched => 'Označit jako zhlédnuté';

  @override
  String get titleMarkUnwatched => 'Označit jako nezhlédnuté';

  @override
  String get titleMarkUpTo => 'Označit tuto a předchozí jako zhlédnuté';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString epizod označeno jako zhlédnuté',
      many: '$countString epizody označeno jako zhlédnuté',
      few: '$countString epizody označeny jako zhlédnuté',
      one: '$countString epizoda označena jako zhlédnutá',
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
      other: '$countString epizod označeno jako nezhlédnuté',
      many: '$countString epizody označeno jako nezhlédnuté',
      few: '$countString epizody označeny jako nezhlédnuté',
      one: '$countString epizoda označena jako nezhlédnutá',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Vrátit zpět: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. Tlačítko Vrátit zpět je nad epizodami.';
  }

  @override
  String get titleMarksUndone => 'Vráceno zpět';

  @override
  String get titleUndoFailed =>
      'Nepodařilo se to vrátit zpět. Zkuste to znovu.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Nepodařilo se načíst: $season. Nic nebylo označeno.';
  }

  @override
  String get titleMarksNotSaved => 'Nepodařilo se uložit. Nic nebylo označeno.';

  @override
  String titleLoadingSeason(String season) {
    return 'Načítání: $season…';
  }

  @override
  String get titleSelectEpisodes => 'Vybrat epizody';

  @override
  String get titleSelectThis => 'Vybrat';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Vybráno: $countString';
  }

  @override
  String get titleSelectAll => 'Vybrat vše';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Všech $countString';
  }

  @override
  String get titleSelectSeasons => 'Všechny řady';

  @override
  String get titleStopSelecting => 'Ukončit výběr';

  @override
  String get titleUnwatched => 'Nezhlédnuto';

  @override
  String titleSelectNoSeason(String season) {
    return 'Nepodařilo se načíst: $season. Nic dalšího nebylo vybráno.';
  }

  @override
  String get titleFiller => 'Filler';

  @override
  String get titleRecap => 'Shrnující epizoda';

  @override
  String get titleSkipFiller => 'Přeskakovat fillerové epizody';

  @override
  String get titleSkipFillerLine => 'Fillery a shrnutí';

  @override
  String get titleCast => 'Obsazení';

  @override
  String titleCastVoice(String name) {
    return 'Hlas: $name';
  }

  @override
  String get titleTrailers => 'Upoutávky a bonusy';

  @override
  String get titleTrailer => 'Upoutávka';

  @override
  String titleTrailerNumber(int number) {
    return 'Upoutávka $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$having z $asked poskytovatelů',
      many: '$having z $asked poskytovatele',
      few: '$having ze $asked poskytovatelů',
      one: '$having z $asked poskytovatele',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Prohledáno $count poskytovatelů',
      many: 'Prohledáno $count poskytovatele',
      few: 'Prohledáni $count poskytovatelé',
      one: 'Prohledán $count poskytovatel',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count poskytovatelů neodpovědělo',
      many: '$count poskytovatele neodpovědělo',
      few: '$count poskytovatelé neodpověděli',
      one: '$count poskytovatel neodpověděl',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Hledání u vašich poskytovatelů';

  @override
  String get titleMoreLikeThis => 'Podobné tituly';

  @override
  String get nuvioChooseEpisode => 'Vybrat epizodu';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scraperů',
      many: '$count scraperu',
      few: '$count scrapery',
      one: '$count scraper',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'Hledat v doplňcích: S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count doplňků',
      many: '$count doplňku',
      few: '$count doplňky',
      one: '$count doplněk',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count zdrojů',
      many: '$count zdroje',
      few: '$count zdroje',
      one: '$count zdroj',
    );
    return '$_temp0, nelze uložit: $others';
  }

  @override
  String get titleTorrentsStay =>
      'Torrenty se na tomto zařízení přehrávají ve vestavěném přehrávači.';

  @override
  String titleTorrentRefused(String player) {
    return 'Systém nedovolil, aby SkyStream běžel na pozadí za přehrávačem $player, proto se to otevřelo ve vestavěném přehrávači.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'Tento torrent obsahuje více videí a přehrávač $player se neumí zeptat, které chcete, proto se otevřel ve vestavěném přehrávači.';
  }

  @override
  String get sourcesByHand => 'Hledat ručně';

  @override
  String get sourcesByHandHelp =>
      'Zadejte název nebo ID TMDB. Znovu se hledá jen ve scraperech Nuvio.';

  @override
  String get sourcesByHandField => 'Název nebo ID TMDB';

  @override
  String get sourcesByHandNeedsKey =>
      'Bez klíče TMDB funguje jen ID, například tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'ID IMDb potřebuje klíč TMDB. ID TMDB funguje i bez něj.';

  @override
  String get sourcesByHandIsFilm =>
      'Tato adresa patří filmu, ale toto je seriál.';

  @override
  String get sourcesByHandIsSeries =>
      'Tato adresa patří seriálu, ale toto je film.';

  @override
  String get sourcesByHandFailed =>
      'Dotaz na TMDB se nezdařil. ID funguje i tak.';

  @override
  String sourcesByHandId(String id) {
    return 'ID TMDB $id';
  }

  @override
  String get sourcesByHandReset => 'Resetovat';

  @override
  String sourcesSearchingFor(String title) {
    return 'Hledá se: $title';
  }

  @override
  String get titleFindStreams => 'Přejít na zdroje';

  @override
  String get titleDirectLinks => 'Další zdroje';

  @override
  String get titleDirectFromScrapers =>
      'Zdroje nalezené podle ID TMDB, nejlepší první.';

  @override
  String get titleDirectFromAddons => 'Z vašich doplňků, nejlepší první.';

  @override
  String get titleDirectFromBoth =>
      'Z vašich doplňků a scraperů, nejlepší první.';

  @override
  String get titleStreamsFromAddons => 'Zdroje z vašich zapnutých doplňků';

  @override
  String get titleNoAddonHasIt =>
      'Žádný z vašich doplňků nemá zdroje pro tento titul.';

  @override
  String get titleNoDirectNotLinked =>
      'Toto anime není propojené s TMDB, takže nelze najít další zdroje.';

  @override
  String get titleNoDirectNeedsKey =>
      'Aplikace nemá klíč TMDB, takže nelze najít další zdroje.';

  @override
  String get titleNoDirectKeyRefused =>
      'Služba TMDB klíč odmítla, takže nelze najít další zdroje.';

  @override
  String get titleNoDirectUnreachable =>
      'S TMDB se nepodařilo spojit, takže nelze najít další zdroje.';

  @override
  String get titleDetailRelease => 'Rok vydání';

  @override
  String get titleDetailAwards => 'Ocenění';

  @override
  String get titleDetailAddon => 'Doplněk';

  @override
  String get titleDetailImdbId => 'ID IMDb';

  @override
  String get titleStatusRumored => 'Spekuluje se';

  @override
  String get titleStatusPlanned => 'V plánu';

  @override
  String get titleStatusInProduction => 'Ve výrobě';

  @override
  String get titleStatusPostProduction => 'Postprodukce';

  @override
  String get titleStatusReleased => 'Vydáno';

  @override
  String get titleStatusReturning => 'Pokračuje';

  @override
  String get titleStatusEnded => 'Ukončeno';

  @override
  String get titleStatusPilot => 'Pilotní epizoda';

  @override
  String get titleStatusNotReleased => 'Zatím nevyšlo';

  @override
  String get titleStatusOnHiatus => 'Přerušeno';

  @override
  String titleCreditDirector(String names) {
    return 'Režie: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Tvůrci: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Scénář: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names a $count dalších',
      many: '$names a $count dalšího',
      few: '$names a $count další',
      one: '$names a $count další',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'Stahování je ve frontě';

  @override
  String get downloadIsStarting => 'Stahování se spouští';

  @override
  String downloadIsRunning(String percent) {
    return 'Stahování $percent';
  }

  @override
  String get downloadIsPaused => 'Stahování je pozastaveno';

  @override
  String get downloadIsWaiting => 'Stahování čeká';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString %';
  }

  @override
  String get titleDetailWriter => 'Scénář';

  @override
  String get titleProduction => 'Produkce';

  @override
  String titleTagline(String tagline) {
    return '„$tagline“';
  }

  @override
  String get titleSelectSource => 'Vyberte zdroj';

  @override
  String get titleDownloadChecking => 'Kontrola…';

  @override
  String get titleDownloadSizeUnknown => 'Neznámá velikost';

  @override
  String get titleDownloadToUsual => 'Uloží se do složky stažených souborů';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Uloží se do složky $folder';
  }

  @override
  String get titleDownloadToApp => 'Uloží se do souborů aplikace SkyStream';

  @override
  String get titleDownloadNone => 'Žádný z těchto zdrojů nelze uložit.';

  @override
  String get titleDownloadBegun => 'Stahování zahájeno';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pak ještě $countString epizod, každá z podobného zdroje',
      many: 'Pak ještě $countString epizody, každá z podobného zdroje',
      few: 'Pak ještě $countString epizody, každá z podobného zdroje',
      one: 'Pak ještě $countString epizoda z podobného zdroje',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'První z $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Stahuje se $countString epizod',
      many: 'Stahuje se $countString epizody',
      few: 'Stahují se $countString epizody',
      one: 'Stahuje se $countString epizoda',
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

    return 'Ke stažení se podařilo přidat jen $countString z $totalString epizod.';
  }

  @override
  String get titleDownloadOpenSettings => 'Nastavení zařízení';

  @override
  String get titleNoEpisodesNotLinked =>
      'Toto anime není propojené s TMDB, takže nelze zobrazit jeho epizody.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'Aplikace nemá klíč TMDB, takže nelze zobrazit epizody.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'Služba TMDB klíč odmítla, takže nelze zobrazit epizody.';

  @override
  String get titleNoEpisodesUnreachable =>
      'S TMDB se nepodařilo spojit, takže nelze zobrazit epizody.';

  @override
  String get titleCopyOutOfReach =>
      'Stažená kopie není dostupná. Je karta nebo disk připojený?';

  @override
  String get titleSelectEpisode => 'Vyberte epizodu';

  @override
  String get playerReasonLinkNotRenewed =>
      'platnost odkazu vypršela a nepodařilo se ho obnovit';

  @override
  String get extFilesMissing => 'Chybí soubory';

  @override
  String get extFaultEmpty => 'Zadejte adresu nebo kód';

  @override
  String get extFaultEmptyAddress => 'Zadejte adresu';

  @override
  String get extFaultBadAddress => 'To není webová adresa ani kód';

  @override
  String get extFaultNoAddress => 'To není webová adresa';

  @override
  String get extFaultUnknownCode =>
      'Tento kód nepatří žádnému repozitáři. Zkontrolujte, jak je napsaný.';

  @override
  String get extFaultCodeServiceBusy =>
      'Služba, která kódy zná, je vytížená. Zkuste to znovu za minutu, nebo zadejte přímo adresu repozitáře.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Na této adrese je webová stránka. Vlastní adresa doplňku vede k souboru, často manifest.json.',
      'other': 'Na této adrese je webová stránka. Vlastní adresa repozitáře vede k souboru, který často končí na .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Na této adrese je soubor, ale není to doplněk',
      'other': 'Na této adrese je soubor, ale není to repozitář',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Soubor je poškozený a nelze ho přečíst. Opravit ho může jen jeho vlastník.';

  @override
  String get extFaultChangedKind =>
      'Na této adrese je teď něco jiného než dřív. Odstraňte ji a pak ji přidejte znovu.';

  @override
  String get extFollowAgain =>
      'Na této adrese je teď jeden repozitář, ne jejich seznam. Zrušte odběr a přidejte ji znovu.';

  @override
  String get extFaultEmptyList => 'Nenabízí nic k instalaci';

  @override
  String extFaultTooMany(String count) {
    return 'Uvádí víc položek, než aplikace zvládne (nejvýše $count)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Web $host se nepodařilo najít. Zkontrolujte připojení a adresu.',
      'other':
          'Tuto adresu se nepodařilo najít. Zkontrolujte ji i své připojení.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'K webu $host se nepodařilo připojit. Zkontrolujte připojení, nebo to zkuste později.',
      'other': 'Nepodařilo se připojit. Zkontrolujte připojení, nebo to zkuste později.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Web $host odpovídá příliš dlouho. Zkuste to znovu později.',
      'other': 'Odpověď trvá příliš dlouho. Zkuste to znovu později.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Připojení k webu $host není bezpečné. Zkontrolujte datum a čas v zařízení.',
      'other': 'Připojení není bezpečné. Zkontrolujte datum a čas v zařízení.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Pokud je u vás GitHub blokovaný, zapněte Proxy GitHubu.';
  }

  @override
  String get extFaultNotFound => 'Na této adrese nic není';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Web $host odmítá této aplikaci odpovědět',
      'other': 'Odmítá této aplikaci odpovědět',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Web $host žádá o přestávku. Zkuste to znovu za několik minut.',
      'other': 'Žádá o přestávku. Zkuste to znovu za několik minut.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Web $host má teď potíže (chyba $number). Zkuste to později.',
      'other': 'Server má teď potíže (chyba $number). Zkuste to později.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Příliš velké k načtení (nejvýše $size)';
  }

  @override
  String get extFaultNoRoom =>
      'Vaše repozitáře jsou dohromady příliš velké. Nejdřív některý odstraňte.';

  @override
  String get extFaultBadDownload => 'Stažený soubor je poškozený';

  @override
  String get extFaultWrongPlugin =>
      'Stažený soubor je jiné rozšíření než to v seznamu, proto se nenainstaloval';

  @override
  String get extFaultNameClash =>
      'Stejný název složky používá jiné nainstalované rozšíření';

  @override
  String get extFaultReservedName =>
      'Tento název patří aplikaci, proto rozšíření nelze nainstalovat';

  @override
  String get extFaultNoSpace => 'Na tomto zařízení už není místo';

  @override
  String get extFaultMemory =>
      'Potřebuje víc operační paměti, než toto zařízení může nabídnout';

  @override
  String get extFaultHung =>
      'Dvakrát bez odpovědi. Další pokus proběhne při příštím spuštění aplikace.';

  @override
  String get extFaultLoadFailed => 'Nelze načíst';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Nelze načíst: $words';
  }

  @override
  String get playerPipRowOn =>
      'Když aplikaci opustíte, video pokračuje v malém okně';

  @override
  String get playerPictureInPicture => 'Obraz v obraze';

  @override
  String get playerInPictureInPicture => 'Přehrává se v režimu obrazu v obraze';

  @override
  String get playerBringPictureBack => 'Vrátit obraz sem';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'Zbývá: $time, celkem: $length';
  }

  @override
  String get playerShowTimeLeft => 'Zobrazit zbývající čas';

  @override
  String get playerShowTimePlayed => 'Zobrazit uplynulý čas';

  @override
  String get playerAutoplayNextTitle => 'Přehrávat další epizodu';

  @override
  String get playerAutoplayNextOn =>
      'Další epizoda se po skončení předchozí spustí sama';

  @override
  String get playerAutoplayNextOff =>
      'Další epizoda se nabídne, ale sama se nespustí';

  @override
  String get settingsSkipFillerLine => 'Přeskakuje fillery a shrnutí v anime';

  @override
  String get playerBufferLength => 'Délka vyrovnávací paměti';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'Až $minutes min';
  }

  @override
  String get playerBufferLengthNote =>
      'Delší vyrovnávací paměť překlene výpadky připojení. Rozhoduje ale operační paměť zařízení: čím lepší obraz, tím méně minut se vejde.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'Až $minutes min, u videí HLS až 2 min';
  }

  @override
  String get playerDecoder => 'Dekodér';

  @override
  String get playerDecoderAutoLine => 'Co vyhovuje tomuto zařízení';

  @override
  String get playerDecoderDeviceFirst => 'Nejdřív zařízení';

  @override
  String get playerDecoderDeviceFirstLine =>
      'Aplikace dekóduje, co zařízení neumí';

  @override
  String get playerDecoderAppFirst => 'Nejdřív aplikace';

  @override
  String get playerDecoderAppFirstLine =>
      'Vyzkoušejte, když je obraz poškozený. Spotřebuje víc energie';

  @override
  String get playerDecoderDeviceOnly => 'Jen zařízení';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'Co zařízení neumí dekódovat, se nepřehraje';

  @override
  String get playerDecoderAppSound => 'Obraz dekóduje zařízení, zvuk aplikace';

  @override
  String get playerDecoderAppSoundLine =>
      'Vyzkoušejte, když zvuk chybí nebo vypadává';

  @override
  String get playerDecoderDeviceSound =>
      'Obraz dekóduje zařízení, zvuk nejdřív zařízení';

  @override
  String get playerDecoderDeviceSoundLine =>
      'Aplikace dekóduje jen zvuk, který zařízení neumí';

  @override
  String get playerDecoderSwitchOn =>
      'Videa dekóduje grafická karta, což šetří energii';

  @override
  String get playerDecoderSwitchOff =>
      'Videa dekóduje procesor. Může to pomoct, když je obraz poškozený';

  @override
  String get playerNightMode => 'Noční režim';

  @override
  String get playerNightModeLine => 'Zesílí tiché hlasy a ztiší hlasité scény';

  @override
  String get playerNightModeNotHls =>
      'Zesílí tiché hlasy a ztiší hlasité scény, ale ne u videí HLS';

  @override
  String get playerPassthrough => 'Průchod zvuku';

  @override
  String get playerPassthroughAutoLine =>
      'Televize nebo receiver dostane původní zvuk, například Dolby, pokud ho umí přehrát';

  @override
  String get playerPassthroughOffLine =>
      'Zvuk dekóduje toto zařízení. Vyzkoušejte, když nic neslyšíte';

  @override
  String get playerPassthroughNightMode =>
      'Při zapnutém nočním režimu se nepoužívá';

  @override
  String get playerPassthroughAppSound =>
      'Nepoužívá se, když zvuk dekóduje aplikace';

  @override
  String get playerAdvanced => 'Pokročilé';

  @override
  String get playerToneMapping => 'Mapování tónů';

  @override
  String get playerToneMappingNote =>
      'Jak vypadá HDR video na obrazovce bez HDR. Vyzkoušejte jiné, když jsou filmy příliš tmavé nebo bledé.';

  @override
  String get playerDeinterlace => 'Odstranění prokládání';

  @override
  String get playerDeinterlaceNote =>
      'Odstraní jemné linky, které jsou v televizních záznamech vidět při pohybu.';

  @override
  String get playerBackgroundAudio => 'Přehrávat i na pozadí';

  @override
  String get playerBackgroundAudioLine =>
      'Video uslyšíte, i když otevřete jinou aplikaci nebo vypnete obrazovku';

  @override
  String get settingsCrashNotice => 'SkyStream se neočekávaně ukončil.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Hlášení uložíte v části $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Sdílet hlášení';

  @override
  String get settingsCrashNoticeSave => 'Uložit hlášení…';

  @override
  String get settingsResetAlso =>
      'Stažené soubory a přihlašovací údaje ke službám debrid a k evidenci zhlédnutého zůstanou. Účty titulků a vlastní API klíče se z aplikace odstraní.';

  @override
  String get settingsResetConfirm => 'Resetovat';

  @override
  String get settingsResetClearing => 'Mazání…';

  @override
  String get settingsResetDone =>
      'Nastavení, záložky a historie jsou vymazány.';

  @override
  String get settingsResetRefused =>
      'Resetování se nezdařilo. Nic se nezměnilo.';

  @override
  String get settingsResetNeedsRoom => 'Možná je potřeba trochu volného místa.';

  @override
  String get settingsResetPartly => 'Všechno se vymazat nepodařilo.';

  @override
  String get settingsResetAgain =>
      'Restartujte SkyStream a zkuste to znovu. Možná je potřeba trochu volného místa.';

  @override
  String get settingsFactoryStays =>
      'Dokončená stahování na tomto zařízení zůstanou, ale SkyStream už je nebude mít v seznamu. Až bude hotovo, SkyStream se zavře. Otevřete ho znovu a začněte od začátku.';

  @override
  String get settingsFactorySure => 'Rozumím, že to nelze vrátit zpět';

  @override
  String get settingsFactoryStopped =>
      'Resetování se zastavilo. Nedokončená stahování mohou být pryč, vše ostatní je beze změny. Uvolněte místo a zkuste to znovu.';

  @override
  String get settingsFactoryDownloads =>
      'Nedokončená stahování se nepodařilo smazat.';

  @override
  String get settingsFactoryDownloadsOff =>
      'Stahování bude zase fungovat, až SkyStream restartujete.';

  @override
  String get settingsFactorySignIns =>
      'Vaše přihlašovací údaje se nepodařilo smazat: systémová klíčenka s hesly je zamčená nebo neodpovídá.';

  @override
  String get settingsFactoryRest => 'Smazat zbytek';

  @override
  String get settingsFactoryRefused =>
      'Android nedovolil aplikaci SkyStream smazat její data. Lze to udělat na stránce aplikace v nastavení Androidu: „Úložiště“, potom „Vymazat data“.';

  @override
  String get settingsFactoryOpenSettings => 'Nastavení Androidu';

  @override
  String get settingsFactoryDone =>
      'Hotovo. Otevřete SkyStream znovu a začněte od začátku.';

  @override
  String get settingsFactoryUnfinished =>
      'Aplikaci SkyStream se zatím nepodařilo smazat všechno. Některý soubor možná ještě používá jiná aplikace.';

  @override
  String get settingsResetOnly => 'Resetovat nastavení';

  @override
  String get settingsResetOnlyLine =>
      'Nastavení se vrátí na výchozí hodnoty a přihlašovací údaje uložené s ním se odstraní. Vše ostatní zůstane.';

  @override
  String get settingsSearch => 'Hledat v nastavení';

  @override
  String get settingsLogs => 'Logy';

  @override
  String get settingsLogsNote =>
      'Co aplikace v poslední době dělala, nejnovější nahoře. V hlášení je totéž a navíc nedávné pády a údaje o zařízení. Mohou v něm být názvy titulů, webů a složek; hesla a klíče se odstraňují.';

  @override
  String get settingsLogsEmpty => 'Zatím tu nejsou žádné záznamy.';

  @override
  String get settingsReportSaveAs => 'Uložit…';

  @override
  String get settingsReportSave => 'Uložit hlášení';

  @override
  String get settingsReportSaveLine =>
      'Jako textový soubor ve složce Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Uloženo jako $file';
  }

  @override
  String get settingsReportFailed => 'Hlášení se nepodařilo zapsat.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream sem nesmí zapisovat soubory. Povolte to v nastavení zařízení.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count licencí',
      many: '$count licence',
      few: '$count licence',
      one: '$count licence',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Využívá Flutter';

  @override
  String get settingsLicencesUnread => 'Licence se nepodařilo načíst.';

  @override
  String get settingsStorage => 'Úložiště a resetování';

  @override
  String get settingsCacheNotCleared =>
      'Část mezipaměti se nepodařilo vymazat.';

  @override
  String updateYouHave(String version) {
    return 'Máte verzi $version';
  }

  @override
  String get updateWhatsNew => 'Novinky';

  @override
  String get updateHide => 'Skrýt';

  @override
  String get updateHideLine =>
      'Tlačítko Zpět toto skryje. Stahování pokračuje.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version je připraven k instalaci.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Nainstalujte ho v části $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream zatím nemá povoleno instalovat aplikace. Povolte to a zkuste to znovu.';

  @override
  String get updateNotOpened => 'Instalátor se neotevřel. Zkuste to znovu.';

  @override
  String get updateGone => 'Stažený soubor už tu není. Stáhněte ho znovu.';

  @override
  String get updateStopped => 'Stahování se zastavilo. Zkuste to znovu.';

  @override
  String get updateNoNetwork =>
      'Aktualizaci se nepodařilo stáhnout: žádná síť.';

  @override
  String get updateDamaged => 'Soubor dorazil poškozený. Zkuste to znovu.';

  @override
  String updateNoRoom(String size) {
    return 'Není dost místa: aktualizace potřebuje $size.';
  }

  @override
  String get updateNoFile => 'Toto vydání nemá soubor pro vaše zařízení.';

  @override
  String get updateOpenPage => 'Stránka vydání';

  @override
  String updateUpToDate(String when) {
    return 'Aktuální · kontrola: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'Je dostupný SkyStream $version';
  }

  @override
  String updateComing(String percent) {
    return 'Stahování · $percent';
  }

  @override
  String get updateReadyLine => 'Připraveno k instalaci';

  @override
  String get updateChecking => 'Kontrola…';

  @override
  String get updateNeverChecked => 'Zatím nezkontrolováno';

  @override
  String get updateCheckNoNetwork => 'Kontrola selhala: žádná síť';

  @override
  String get updateCheckNoAnswer => 'Kontrola selhala: GitHub neodpověděl';

  @override
  String get updateCheckTooMany =>
      'Kontrola selhala: příliš mnoho požadavků. Zkuste to znovu později.';

  @override
  String get updateCheckUnread =>
      'Kontrola selhala: odpověď GitHubu nelze přečíst';

  @override
  String get providersAllOff => 'Vaši poskytovatelé jsou vypnutí';

  @override
  String get providersAllOffBody => 'Zapněte některého v části Rozšíření.';

  @override
  String get playerKeepRunningChannel => 'Torrenty v jiném přehrávači';

  @override
  String get playerKeepRunningTitle => 'SkyStream běží dál';

  @override
  String get playerKeepRunningText =>
      'Jiný přehrávač bere video odsud. „Zastavit“ ho ukončí i tam.';

  @override
  String get playerKeepRunningStop => 'Zastavit';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Toto je doplněk pro $system. Přidejte ho v části $page.',
      'other': 'Toto je repozitář pro $system. Přidejte ho v části $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Kontrola…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Repozitář $done/$total: kontrola…',
      many: 'Repozitář $done/$total: kontrola…',
      few: 'Repozitář $done/$total: kontrola…',
      one: 'Kontrola $total repozitáře…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aktualizace $count poskytovatelů…',
      many: 'Aktualizace $count poskytovatele…',
      few: 'Aktualizace $count poskytovatelů…',
      one: 'Aktualizace $count poskytovatele…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Offline · vše nainstalované funguje';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count vyžaduje pozornost',
      many: '$count vyžaduje pozornost',
      few: '$count vyžadují pozornost',
      one: '$count vyžaduje pozornost',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Nepodařilo se zkontrolovat: $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nepodařilo se zkontrolovat $count repozitářů',
      many: 'Nepodařilo se zkontrolovat $count repozitáře',
      few: 'Nepodařilo se zkontrolovat $count repozitáře',
      one: 'Nepodařilo se zkontrolovat $count repozitář',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return 'aktualizováno: $count';
  }

  @override
  String get extHubUpToDate => 'Aktuální';

  @override
  String get extHubAutomatic => 'Automatická aktualizace';

  @override
  String get extNotChecked => 'Zatím nezkontrolováno';

  @override
  String extChecked(String when) {
    return 'kontrola: $when';
  }

  @override
  String get extAgoNow => 'právě teď';

  @override
  String extAgoMinutes(int count) {
    return 'před $count min';
  }

  @override
  String extAgoHours(int count) {
    return 'před $count h';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'před $count dny',
      many: 'před $count dne',
      few: 'před $count dny',
      one: 'před $count dnem',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Instalace…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Aktualizace na $version…';
  }

  @override
  String get extRowUpdating => 'Aktualizace…';

  @override
  String get extRowRemoving => 'Odstraňování…';

  @override
  String get extRowLoading => 'Načítání…';

  @override
  String get extRowInstallFailed => 'Instalace selhala';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Aktualizace na $version selhala';
  }

  @override
  String get extRowUpdateFailed => 'Aktualizace selhala';

  @override
  String get extRowRemoveFailed => 'Odstranění selhalo';

  @override
  String extRowUpdatedTo(String version) {
    return 'Aktualizováno na $version';
  }

  @override
  String get extRowUpdated => 'Aktualizováno';

  @override
  String get extRowRemoved => 'Odstraněno';

  @override
  String extRowNewer(String version) {
    return 'Je dostupná verze $version';
  }

  @override
  String extCheckRunning(String host) {
    return 'Ověřování na webu $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'Web $host není dostupný';
  }

  @override
  String extCheckBlocked(String host) {
    return 'Web $host tuto aplikaci blokuje';
  }

  @override
  String extCheckElsewhere(String host) {
    return 'Web $host vede na jiný web';
  }

  @override
  String extCheckNotCleared(String host) {
    return 'Web $host stále vyžaduje ověření';
  }

  @override
  String get extCheckOutdated => 'Vyžaduje novější Android System WebView';

  @override
  String extCheckRefused(String host) {
    return 'Web $host tuto aplikaci stále odmítá';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return 'Web $host chce ověření stále znovu';
  }

  @override
  String get extInstallCopy => 'Instalovat odsud';

  @override
  String extInstallNamed(String name) {
    return 'Instalovat rozšíření $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Instalovat odsud rozšíření $name';
  }

  @override
  String get extNotInAnyRepository => 'Není v žádném repozitáři';

  @override
  String get extBadgeDown => 'Nefunguje';

  @override
  String get extBadgeSlow => 'Pomalé';

  @override
  String get extBadgeBeta => 'Beta';

  @override
  String get extBadgeNew => 'Novinka';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString poskytovatelů',
      many: '$countString poskytovatele',
      few: '$countString poskytovatelé',
      one: '$countString poskytovatel',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'nainstalováno: $countString';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'novinky: $countString';
  }

  @override
  String get extRepoEmpty => 'Prázdný repozitář';

  @override
  String get extRepoFailed => 'Nepodařilo se načíst';

  @override
  String extRepoFrom(String name) {
    return 'Z kolekce $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Odebírá $countString repozitářů',
      many: 'Odebírá $countString repozitáře',
      few: 'Odebírá $countString repozitáře',
      one: 'Odebírá $countString repozitář',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'V repozitářích';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hledat poskytovatele ($countString)',
      many: 'Hledat poskytovatele ($countString)',
      few: 'Hledat poskytovatele ($countString)',
      one: 'Hledat poskytovatele ($countString)',
      zero: 'Hledat poskytovatele',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Pro „$query“ se nenašel žádný poskytovatel';
  }

  @override
  String get extNothingInstalled =>
      'Zatím není nic nainstalováno. Otevřete níže repozitář a nainstalujte poskytovatele.';

  @override
  String get extFirstRunTitle => 'Přidejte repozitář a získejte poskytovatele';

  @override
  String get extFirstRunBody =>
      'Repozitáře obsahují seznam poskytovatelů, které můžete instalovat. Vložte adresu, nebo zadejte kód.';

  @override
  String get extAddRepository => 'Přidat repozitář';

  @override
  String get refreshRepository => 'Načíst znovu';

  @override
  String extensionSystemOff(String system) {
    return 'Podpora pro $system je vypnutá';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Nastavení · verze $version';
  }

  @override
  String get extFormProviders => 'Poskytovatelé';

  @override
  String get extFormNoneOn => 'Žádný z poskytovatelů není zapnutý';

  @override
  String get extFormAddress => 'Adresa webu';

  @override
  String get extFormAddressOwn => 'Adresa z rozšíření';

  @override
  String get extFormAddressOther => 'Jiná adresa…';

  @override
  String get extFormNothing => 'Tady není co nastavovat.';

  @override
  String get extFormSwitchOn => 'Všechna nastavení uvidíte po zapnutí.';

  @override
  String get extFormNotRunning => 'Rozšíření právě neběží';

  @override
  String get extFormReading => 'Načítání nastavení…';

  @override
  String extFormMissing(String reason) {
    return 'Některá nastavení mohou chybět: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Zahodit změny?';

  @override
  String get extFormDiscard => 'Zahodit';

  @override
  String get extFormKeepEditing => 'Pokračovat v úpravách';

  @override
  String get extFormNotSaved =>
      'Nepodařilo se uložit. Vaše změny tu stále jsou. Zkuste to znovu.';

  @override
  String get extFormNoRoom =>
      'Nepodařilo se uložit: na zařízení už není místo. Vaše změny tu stále jsou. Uvolněte místo a uložte znovu.';

  @override
  String get extFormSaved => 'Nastavení uloženo';

  @override
  String extFormProvidersOff(int off, int all) {
    return 'Vypnutí poskytovatelé: $off z $all';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'Místo kopie, kterou máte, se nainstaluje verze $version z repozitáře $repoName a aktualizace budou od té chvíle přicházet jen odtud.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Co je v rozšíření nastaveno, včetně hesel, zůstane u kopie, kterou máte teď, a vrátí se, pokud se k ní vrátíte. Nová kopie začíná od nuly. Nainstalujte ji, jen pokud důvěřujete repozitáři $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Pokračovat od $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Pokračovat od $time, kde přehrávání skončilo na jiném zařízení';
  }

  @override
  String extInstallFrom(String name) {
    return 'Instalovat z repozitáře $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Zdroj aktualizací';

  @override
  String get extDetailAlsoIn => 'Také v repozitářích';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version (dostupná $newer)';
  }

  @override
  String get extDetailAuthors => 'Autoři';

  @override
  String get extDetailLanguages => 'Jazyky';

  @override
  String get extDetailTypes => 'Druhy';

  @override
  String get extDetailSize => 'Velikost';

  @override
  String get extDetailPackage => 'ID balíčku';

  @override
  String get extDetailUnlisted =>
      'Dál funguje, ale už nedostane žádné aktualizace';

  @override
  String extDetailUndo(String name) {
    return 'Vrátíte to opětovnou instalací z repozitáře $name';
  }

  @override
  String extRemoveBody(String name) {
    return 'Záložky z rozšíření $name zůstanou. Co je v něm nastaveno, včetně hesel, zůstane na tomto zařízení, dokud to nesmažete.';
  }

  @override
  String get extForget => 'Smazat jeho nastavení';

  @override
  String extForgetTitle(String name) {
    return 'Smazat uložené nastavení rozšíření $name?';
  }

  @override
  String get extForgetBody =>
      'Smaže se vše, co rozšíření na tomto zařízení uložilo, včetně hesel. Pokud ho znovu nainstalujete, začne od nuly.';

  @override
  String extForgotten(String name) {
    return 'Uložené nastavení smazáno: $name';
  }

  @override
  String extToastInstalled(String name) {
    return 'Nainstalováno: $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'Aktualizováno: $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Nepodařilo se nainstalovat: $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Nepodařilo se aktualizovat: $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Nepodařilo se odstranit: $name';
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
          'Odstraní se repozitář a $countString poskytovatelů, kteří jsou z něj nainstalovaní.',
      many: 'Odstraní se repozitář a $countString poskytovatele z něj.',
      few:
          'Odstraní se repozitář a $countString poskytovatelé, kteří jsou z něj nainstalovaní.',
      one:
          'Odstraní se repozitář a $countString poskytovatel, který je z něj nainstalovaný.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Odstraní se repozitář.';

  @override
  String get extRemoveRepoNothing => 'Nic z něj není nainstalováno.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString poskytovatelů zůstane a bude se aktualizovat z repozitáře $name.',
      many:
          '$countString poskytovatele zůstane a bude se aktualizovat z repozitáře $name.',
      few:
          '$countString poskytovatelé zůstanou a budou se aktualizovat z repozitáře $name.',
      one:
          '$countString poskytovatel zůstane a bude se aktualizovat z repozitáře $name.',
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
          '$countString poskytovatelů zůstane, ale už se nebude aktualizovat.',
      many:
          '$countString poskytovatele zůstane, ale už se nebude aktualizovat.',
      few:
          '$countString poskytovatelé zůstanou, ale už se nebudou aktualizovat.',
      one: '$countString poskytovatel zůstane, ale už se nebude aktualizovat.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'Nastavení odstraněných rozšíření, včetně hesel, zůstane na tomto zařízení.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'Zruší se odběr kolekce $name.';
  }

  @override
  String get extRemoveRepoChanged => 'Mezitím se něco změnilo.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'Nainstaluje se verze $version z repozitáře $repoName a aktualizace budou od té chvíle přicházet jen odtud.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'Co na tomto zařízení zůstalo po odstraněné kopii, včetně hesel, patří dál jen jí a nová kopie to nemůže číst. Novou nainstalujte, jen pokud důvěřujete repozitáři $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Přehrává torrenty přes vaši službu debrid jako přímé odkazy.';

  @override
  String get debridNotPremium => 'Účet není prémiový';

  @override
  String debridCodeRefused(String service) {
    return 'Služba $service už kód nepřijímá';
  }

  @override
  String get debridCodeUnread => 'Uložený kód teď nelze přečíst';

  @override
  String get debridStoreUnread => 'Chráněné úložiště teď nelze přečíst';

  @override
  String get debridService => 'Služba';

  @override
  String get debridCode => 'Kód';

  @override
  String get debridShowCode => 'Zobrazit kód';

  @override
  String debridCodeFrom(String page) {
    return 'Zkopírujte ho ze stránky $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Zadejte svůj kód ze služby $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Zadejte svůj kód ze služby $service. Případný uložený kód teď nelze přečíst.';
  }

  @override
  String get debridCodeSaved => 'Kód je uložen.';

  @override
  String get debridReplace => 'Nahradit';

  @override
  String debridCodeWrong(String service) {
    return 'Podle služby $service je tento kód chybný. Zkopírujte ho znovu ze stránky svého účtu.';
  }

  @override
  String debridNoAnswer(String service) {
    return 'Služba $service neodpověděla včas.';
  }

  @override
  String get debridOffline => 'Zdá se, že jste offline.';

  @override
  String debridTrouble(String service) {
    return 'Služba $service má teď potíže.';
  }

  @override
  String debridTooMany(String service) {
    return 'Služba $service dostala příliš mnoho požadavků. Počkejte minutu.';
  }

  @override
  String debridBlocked(String service) {
    return 'Služba $service tuto síť odmítá. Důvodem může být VPN nebo váš poskytovatel internetu.';
  }

  @override
  String debridLocked(String service) {
    return 'Služba $service tento účet zablokovala.';
  }

  @override
  String debridSays(String service, String message) {
    return 'Zpráva služby $service: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return 'SkyStream nedokáže přečíst odpověď služby $service. Zkuste to znovu později.';
  }

  @override
  String get debridNotSaved => 'Kód se nepodařilo uložit. Není plný disk?';

  @override
  String get debridNotDeleted => 'Kód se nepodařilo smazat. Není plný disk?';

  @override
  String get debridCodeUnreadNote =>
      'Uložený kód teď nelze přečíst. Dokud to tak je, debrid nefunguje.';

  @override
  String get debridStoreUnreadNote =>
      'Chráněné úložiště teď nelze přečíst. Dokud to tak je, kód uložený v něm nefunguje.';

  @override
  String get debridDisconnectBody =>
      'Uložený kód se smaže. Pro nové propojení ho budete muset zadat znovu.';

  @override
  String get libraryReasonDebridSignIn => 'Přihlaste se ke své službě debrid';

  @override
  String get libraryReasonDebridAccount => 'Váš účet debrid teď víc nepřijímá';

  @override
  String get libraryReasonDebridFetch =>
      'Vaše služba debrid to nedokázala stáhnout';

  @override
  String get libraryDebridFetches => 'Vaše služba debrid to právě stahuje';

  @override
  String get libraryNoticeOpen => 'Pro pokračování otevřete SkyStream.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString stahování',
      many: '$countString stahování',
      few: '$countString stahování',
      one: '$countString stahování',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stahování dokončeno',
      many: '$count stahování dokončeno',
      few: '$count stahování dokončena',
      one: '$count stahování dokončeno',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stahování zastaveno',
      many: '$count stahování zastaveno',
      few: '$count stahování zastavena',
      one: '$count stahování zastaveno',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory => 'Čeká se na uvolnění operační paměti';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Instalovat vše ($countString)';
  }

  @override
  String get extAllInstalled => 'Vše nainstalováno';

  @override
  String get extStop => 'Zastavit';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Instalace $atString z $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'selhalo: $countString';
  }

  @override
  String get extInstallStopped => 'Zastaveno';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'z jiného repozitáře: $countString';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Nainstalováno z repozitáře $name';
  }

  @override
  String get extStopFollowing => 'Zrušit odběr';

  @override
  String extStopFollowingAsk(String name) {
    return 'Zrušit odběr kolekce $name?';
  }

  @override
  String get extStopFollowingBody =>
      'Repozitáře, které kolekce přinesla, zůstanou i se svými rozšířeními. Nové už se přidávat nebudou.';

  @override
  String get extCollectionBrought => 'Přinesla tyto repozitáře';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dalších, které uvádí, tu není.',
      many: '$count dalšího, které uvádí, tu není.',
      few: '$count další, které uvádí, tu nejsou.',
      one: '$count další, který uvádí, tu není.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone => 'Žádný z jejích repozitářů tu není.';

  @override
  String get extAddHelp => 'Vložte adresu, nebo zadejte kód.';

  @override
  String get extAddField => 'Adresa nebo kód repozitáře';

  @override
  String get extAddPaste => 'Vložit';

  @override
  String get extAddNothingToPaste => 'Není tu žádný text k vložení';

  @override
  String get extAddAdd => 'Přidat';

  @override
  String get extAddAdding => 'Přidávání…';

  @override
  String extAddReading(int done, int total) {
    return 'Repozitář $done/$total…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Otevřít $page';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'Přidáno: $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'Přidáno: $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Přidáno $count repozitářů z kolekce $name',
      many: 'Přidáno $count repozitáře z kolekce $name',
      few: 'Přidány $count repozitáře z kolekce $name',
      one: 'Přidán $count repozitář z kolekce $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return 'Z kolekce $name se podařilo přidat jen $count z $total repozitářů';
  }

  @override
  String extAddAlready(String name) {
    return 'Už přidáno · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Nastavení, vyžaduje pozornost';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Aktualizováno: $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Aktualizováno: $first a $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aktualizováno $count poskytovatelů',
      many: 'Aktualizováno $count poskytovatele',
      few: 'Aktualizováni $count poskytovatelé',
      one: 'Aktualizován $count poskytovatel',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Nový poskytovatel: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Noví poskytovatelé: $first a $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nových poskytovatelů',
      many: '$count nového poskytovatele',
      few: '$count noví poskytovatelé',
      one: '$count nový poskytovatel',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aktualizováno $count rozšíření',
      many: 'Aktualizováno $count rozšíření',
      few: 'Aktualizována $count rozšíření',
      one: 'Aktualizováno $count rozšíření',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Nové rozšíření: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Nová rozšíření: $first a $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nových rozšíření',
      many: '$count nového rozšíření',
      few: '$count nová rozšíření',
      one: '$count nové rozšíření',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Není známo, pro který repozitář je uložené nastavení rozšíření, takže ho nová kopie možná přečte, včetně hesel. Nainstalujte ji, jen pokud důvěřujete repozitáři $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Co je v rozšíření nastaveno, včetně hesel, patřilo ke kopii z repozitáře $repoName, takže to nová kopie dostane. Nainstalujte ji, jen pokud repozitáři $repoName důvěřujete.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Co je v rozšíření nastaveno, včetně hesel, je uloženo pro kopii z repozitáře $source. Nová kopie to nemůže číst. Nainstalujte ji, jen pokud důvěřujete repozitáři $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Co je v rozšíření nastaveno, včetně hesel, zůstane u kopie, kterou máte teď. Nová kopie dostane zpět nastavení z doby, kdy byla z repozitáře $repoName. Nainstalujte ji, jen pokud repozitáři $repoName důvěřujete.';
  }

  @override
  String extKeptFrom(String source) {
    return 'Nastavení pro repozitář $source zůstalo uložené. Tato kopie ho nemůže číst.';
  }

  @override
  String get extKeptOld =>
      'Starší nastavení rozšíření zůstalo uložené, ale není známo, pro který repozitář je. Tato kopie ho nemůže číst.';

  @override
  String get extKeptUse => 'Použít zde';

  @override
  String extKeptUseFrom(String source) {
    return 'Použít nastavení pro $source';
  }

  @override
  String get extKeptUseOld => 'Použít starší nastavení';

  @override
  String extKeptTitle(String name) {
    return 'Použít zde toto nastavení rozšíření $name?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Tato kopie rozšíření $name pak může číst, co je nastaveno pro repozitář $source, včetně hesel, a co je nastaveno v této kopii, se smaže. Udělejte to, jen pokud důvěřujete repozitáři $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Není známo, pro který repozitář toto nastavení je. Tato kopie rozšíření $name ho pak může číst, včetně hesel, a co je nastaveno v této kopii, se smaže. Udělejte to, jen pokud důvěřujete repozitáři $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return 'Rozšíření $name ho teď používá';
  }

  @override
  String get titleChannelDetails => 'Podrobnosti o kanálu';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Teď v kvalitě $quality. Kvalita $better je pro toto zařízení příliš náročná.';
  }

  @override
  String get titleDownloadByDebrid => 'Stáhne to vaše služba debrid';

  @override
  String get titleDownloadAllByDebrid =>
      'Tyto epizody stáhne vaše služba debrid';

  @override
  String titleDebridRefused(String service) {
    return 'Služba $service kód odmítá';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Zadejte ho znovu v části $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Aktualizace teď z repozitáře $name';
  }

  @override
  String get extAboutProvider => 'O tomto poskytovateli';

  @override
  String extHubPaused(String system) {
    return '$system: vypnuto · aktualizace čekají';
  }

  @override
  String get extNuvioSwitch => 'Scrapery Nuvio';

  @override
  String get extNuvioOn =>
      'Hledají zdroje filmů a seriálů vedle ostatních rozšíření.';

  @override
  String get extNuvioOff =>
      'Vypnuto: ve scraperech se zdroje nehledají. Nic se neodstraňuje.';

  @override
  String get extLeftForgetOne => 'Smazat nastavení';

  @override
  String get extLeftForget => 'Smazat nastavení';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString poskytovatelů zanechalo nastavení',
      many: '$countString poskytovatele zanechalo nastavení',
      few: '$countString poskytovatelé zanechali nastavení',
      one: '$countString poskytovatel zanechal nastavení',
    );
    return '$_temp0';
  }

  @override
  String extLeftRow(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'zanechaná nastavení: $countString';
  }

  @override
  String extLeftTitle(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Smazat nastavení $countString poskytovatelů?',
      many: 'Smazat nastavení $countString poskytovatele?',
      few: 'Smazat nastavení $countString poskytovatelů?',
      one: 'Smazat nastavení $countString poskytovatele?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => 'Smažou se i hesla. Tuto akci nelze vrátit zpět.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Smazáno nastavení $countString poskytovatelů',
      many: 'Smazáno nastavení $countString poskytovatele',
      few: 'Smazáno nastavení $countString poskytovatelů',
      one: 'Smazáno nastavení $countString poskytovatele',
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
      other: 'Nepodařilo se smazat nastavení $countString poskytovatelů',
      many: 'Nepodařilo se smazat nastavení $countString poskytovatele',
      few: 'Nepodařilo se smazat nastavení $countString poskytovatelů',
      one: 'Nepodařilo se smazat nastavení $countString poskytovatele',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Žádné nastavení ke smazání už nezbylo';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aktualizace $countString rozšíření…',
      many: 'Aktualizace $countString rozšíření…',
      few: 'Aktualizace $countString rozšíření…',
      one: 'Aktualizace $countString rozšíření…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Offline · vše nainstalované funguje';

  @override
  String get extHubAutomaticExtensions => 'Automatická aktualizace';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString rozšíření',
      many: '$countString rozšíření',
      few: '$countString rozšíření',
      one: '$countString rozšíření',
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
      other: 'Hledat rozšíření ($countString)',
      many: 'Hledat rozšíření ($countString)',
      few: 'Hledat rozšíření ($countString)',
      one: 'Hledat rozšíření ($countString)',
      zero: 'Hledat rozšíření',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Pro „$query“ se nenašlo žádné rozšíření';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Zatím není nic nainstalováno. Otevřete níže repozitář a nainstalujte rozšíření.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Přidejte repozitář a získejte rozšíření';

  @override
  String get extFirstRunExtensionsBody =>
      'Repozitáře obsahují seznam rozšíření, která můžete instalovat. Vložte adresu, nebo zadejte kód.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Odstraní se repozitář a $countString rozšíření, která jsou z něj nainstalovaná.',
      many: 'Odstraní se repozitář a $countString rozšíření z něj.',
      few:
          'Odstraní se repozitář a $countString rozšíření, která jsou z něj nainstalovaná.',
      one:
          'Odstraní se repozitář a $countString rozšíření, které je z něj nainstalované.',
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
      other: '$countString rozšíření zůstane, ale už se nebude aktualizovat.',
      many: '$countString rozšíření zůstane, ale už se nebude aktualizovat.',
      few: '$countString rozšíření zůstanou, ale už se nebudou aktualizovat.',
      one: '$countString rozšíření zůstane, ale už se nebude aktualizovat.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'O tomto rozšíření';

  @override
  String get extAboutScraper => 'O tomto scraperu';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Záložky z rozšíření $name zůstanou.';
  }

  @override
  String get extAddHelpLink =>
      'Vložte adresu nebo odkaz cloudstreamrepo://, případně zadejte kód.';

  @override
  String get extAddsRepositories => 'Přidává repozitáře';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names a ještě $countString';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'Verze $version je připravena. Nainstaluje se, až se podpora pro $system zapne.';
  }

  @override
  String extAddedBy(String name) {
    return 'Přidalo rozšíření $name';
  }

  @override
  String extOpenSite(String host) {
    return 'Otevřít $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Podpora ($countString)';
  }

  @override
  String get extWindowOpening => 'Otevírání nastavení…';

  @override
  String get extWindowOpeningMessages => 'Otevírání zpráv…';

  @override
  String get extWindowNone => 'Okno s nastavením už neexistuje';

  @override
  String get extWindowNoMessages => 'Už žádné zprávy';

  @override
  String get extWindowNotOpened => 'Okno se nepodařilo otevřít';

  @override
  String get extWindowApplying => 'Uplatňování nastavení…';

  @override
  String get extWindowApplied => 'Nastavení uplatněno';

  @override
  String get extWindowNotApplied => 'Uloženo, ale rozšíření se teď nenačte';

  @override
  String get extWindowStopped => 'Okno přestalo fungovat';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Toto zařízení má málo operační paměti a používá jen jedno';

  @override
  String get extFormPassword => 'Heslo je uloženo';

  @override
  String get extFormPasswordShut =>
      'Heslo je uloženo, ale teď ho nelze přečíst';

  @override
  String get extFormPasswordLost => 'Uložené heslo už nelze přečíst';

  @override
  String get extFormPasswordReplace => 'Nahradit';

  @override
  String get extFormPasswordRemove => 'Odstranit';

  @override
  String get extFormPasswordGoes => 'Odstraní se při uložení';

  @override
  String get extFormPasswordEmpty =>
      'Pokud chcete ponechat uložené heslo, nechte pole prázdné.';

  @override
  String get extFormNoNumber => 'Toto není číslo';

  @override
  String get extFormNotChosen => 'Nevybráno';

  @override
  String get extFormDefaults => 'Použít výchozí hodnoty';

  @override
  String get extFormShut =>
      'Uložené heslo teď nelze přečíst, protože chráněné úložiště tohoto zařízení neodpovídá. Dokud to tak je, tento scraper nepoběží.';

  @override
  String get extFormLost =>
      'Některá uložená nastavení už na tomto zařízení nelze přečíst. Tento scraper nepoběží, dokud je znovu nezadáte a neuložíte.';

  @override
  String get extFormKeyShut =>
      'Nepodařilo se uložit: chráněné úložiště tohoto zařízení neodpovídá. Vaše změny tu stále jsou. Zkuste to znovu, nebo zvolte „Přesto uložit“: pak budete muset znovu zadat všechna ostatní hesla uložená pro scrapery.';

  @override
  String get extFormUnread =>
      'Uložené nastavení teď nelze přečíst. Zůstává zachované.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. Uložené nastavení zůstává zachované.';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scraperů',
      many: '$countString scraperu',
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

    return 'zapnuto: $countString';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'odstraněno: $countString';
  }

  @override
  String get extNotCheckedNow => 'nezkontrolováno';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hledat scrapery ($countString)',
      many: 'Hledat scrapery ($countString)',
      few: 'Hledat scrapery ($countString)',
      one: 'Hledat scrapery ($countString)',
      zero: 'Hledat scrapery',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Pro „$query“ se nenašel žádný scraper';
  }

  @override
  String get extNothingOn =>
      'Žádný scraper není zapnutý. Otevřete níže repozitář a některé zapněte.';

  @override
  String get extFirstRunScrapersTitle =>
      'Přidejte repozitář a získejte scrapery';

  @override
  String get extFirstRunScrapersBody =>
      'Repozitáře obsahují seznam scraperů, které můžete zapnout. Vložte adresu repozitáře.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aktualizace $countString scraperů…',
      many: 'Aktualizace $countString scraperu…',
      few: 'Aktualizace $countString scraperů…',
      one: 'Aktualizace $countString scraperu…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Offline · scrapery beze změny';

  @override
  String get extHubAutomaticScrapers => 'Automatická aktualizace';

  @override
  String get extTest => 'Otestovat';

  @override
  String get extTesting => 'Testování…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString zdrojů',
      many: '$countString zdroje',
      few: '$countString zdroje',
      one: '$countString zdroj',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'až ${height}p';
  }

  @override
  String get extTestNone => 'Pro testovací titul žádné zdroje';

  @override
  String get extTestNoneWhy =>
      'Scraper pro malý nebo místní web ho prostě nemusí mít';

  @override
  String get extTestFailed => 'Test selhal';

  @override
  String extTestFailedWhy(String reason) {
    return 'Test selhal: $reason';
  }

  @override
  String get extPasswordMissing => 'Chybí heslo';

  @override
  String get extPasswordMissingWhy =>
      'Toto zařízení nemůže uložené heslo přečíst. Zadejte ho znovu v nastavení scraperu.';

  @override
  String extLeftOut(String name) {
    return 'Nemůže běžet vedle scraperu $name';
  }

  @override
  String get extLeftOutWhy =>
      'Zapnutý může být jen jeden z nich. Chcete-li používat tento, musí být ten druhý vypnutý';

  @override
  String get extBadgeOffByDefault => 'Standardně vypnuto';

  @override
  String get extBadgeLimited => 'Omezený';

  @override
  String get extBadgeNotHere => 'Ne pro toto zařízení';

  @override
  String get extMarkOffByDefault =>
      'Autor ho nechává vypnutý, dokud ho nezapnete';

  @override
  String get extMarkLimited => 'Autor uvádí, že najde málo zdrojů';

  @override
  String get extMarkNotHere =>
      'Autor ho vytvořil pro jiné druhy zařízení, takže ho tady nelze zapnout';

  @override
  String get extDetailFormats => 'Formáty';

  @override
  String get extTurnAllOn => 'Zapnout vše';

  @override
  String get extTurnAllOff => 'Vypnout vše';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zapnuto $countString scraperů',
      many: 'Zapnuto $countString scraperu',
      few: 'Zapnuty $countString scrapery',
      one: 'Zapnut $countString scraper',
      zero: 'Vše už bylo zapnuté',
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
      other: 'Vypnuto $countString scraperů',
      many: 'Vypnuto $countString scraperu',
      few: 'Vypnuty $countString scrapery',
      one: 'Vypnut $countString scraper',
      zero: 'Vše už bylo vypnuté',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Scrapery z tohoto repozitáře se ze zařízení odstraní i se svým nastavením a hesly. Nastavení, které používá také scraper z jiného repozitáře, zůstane.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scraperů z tohoto repozitáře je zapnutých.',
      many: '$countString scraperu z tohoto repozitáře je zapnuto.',
      few: '$countString scrapery z tohoto repozitáře jsou zapnuté.',
      one: '$countString scraper z tohoto repozitáře je zapnutý.',
      zero: 'Žádný scraper z tohoto repozitáře není zapnutý.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress => 'Vložte adresu manifestu repozitáře Nuvio.';

  @override
  String get extAddFieldAddress => 'Adresa repozitáře';

  @override
  String get libraryFolderLost =>
      'Uloží se do souborů aplikace SkyStream. Dřívější složku pro stahování už aplikace nemůže používat.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Nepodařilo se převést vaše nastavení.',
      'secrets': 'Nepodařilo se převést vaše přihlašovací údaje.',
      'history': 'Nepodařilo se převést vaši historii sledování.',
      'library': 'Nepodařilo se převést vaše záložky.',
      'downloads': 'Nepodařilo se převést vaše stažené soubory.',
      'extensionData': 'Nepodařilo se převést, co si uložila vaše rozšíření.',
      'extensions': 'Nepodařilo se převést vaše rozšíření.',
      'other': 'Nepodařilo se převést část vaší knihovny.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Zkuste to znovu, nebo tuto část přeskočte. Na tomto zařízení zůstane.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Zastavilo se to u vašeho nastavení.',
      'secrets': 'Zastavilo se to u vašich přihlašovacích údajů.',
      'history': 'Zastavilo se to u vaší historie sledování.',
      'library': 'Zastavilo se to u vašich záložek.',
      'downloads': 'Zastavilo se to u vašich stažených souborů.',
      'extensionData': 'Zastavilo se to u toho, co si uložila vaše rozšíření.',
      'extensions': 'Zastavilo se to u vašich rozšíření.',
      'other': 'Zastavilo se to u části vaší knihovny.',
    });
    return '$_temp0 Zkuste to znovu, nebo tuto část přeskočte. Na tomto zařízení zůstane.';
  }

  @override
  String get migrationStoppedAgain =>
      'Zkuste to znovu, nebo zbytek přeskočte. Na tomto zařízení zůstane.';

  @override
  String get migrationNoRoom => 'Na tomto zařízení už není místo.';

  @override
  String get migrationNoRoomHint =>
      'Uvolněte místo a zkuste to znovu. Nebo teď otevřete SkyStream: při příštím spuštění to zkusí znovu.';

  @override
  String get migrationNoRoomOnly => 'Uvolněte místo a zkuste to znovu.';

  @override
  String get migrationNotRead => 'Aktualizace knihovny se nedokončila.';

  @override
  String get migrationNotReadHint =>
      'Zkuste to znovu. Nebo teď otevřete SkyStream: při příštím spuštění to zkusí znovu.';

  @override
  String get migrationTryAgain => 'Zkusit znovu';

  @override
  String get migrationContinue => 'Přeskočit část';

  @override
  String get migrationContinueRest => 'Přeskočit zbytek';

  @override
  String get migrationNotNow => 'Teď ne';

  @override
  String get importNewsTitle => 'Ze staré verze se nepřeneslo všechno';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Nastavení',
      'secrets': 'Přihlašovací údaje',
      'history': 'Historie sledování',
      'library': 'Záložky',
      'downloads': 'Stažené soubory',
      'extensionData': 'Co si uložila rozšíření',
      'extensions': 'Rozšíření',
      'other': 'Část vaší knihovny',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'Data staré verze na tomto zařízení zůstala. Zkuste to znovu teď, nebo později v části $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rozšíření je potřeba znovu nainstalovat',
      many: '$count rozšíření je potřeba znovu nainstalovat',
      few: '$count rozšíření je potřeba znovu nainstalovat',
      one: '$count rozšíření je potřeba znovu nainstalovat',
    );
    return '$_temp0 v části $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Pokud předtím fungovalo přihlášení ke službám pro evidenci zhlédnutého, přihlaste se znovu v části $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Vaše rozšíření nemají stránku pro domovskou obrazovku. Tituly najdete v části Prozkoumat nebo Hledat.';

  @override
  String get extAddonsTitle => 'Vaše doplňky';

  @override
  String get extAddonsOrder =>
      'Prohledávají se v tomto pořadí. Podrobnosti o titulu pocházejí z prvního, který je má.';

  @override
  String get extAddonsNone =>
      'Zatím žádné doplňky. Přidejte některý podle adresy, nebo si vyberte níže.';

  @override
  String get extAddonLink => 'Odkaz na doplněk';

  @override
  String get extAddonHelp =>
      'Vložte adresu doplňku nebo jeho odkaz stremio://. Po nastavení doplňku na jeho webu zkopírujte odkaz z tlačítka Install.';

  @override
  String get extAddonCatalogs => 'Katalogy';

  @override
  String extAddonAnswered(String when) {
    return 'Odpověď: $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Bez odpovědi, $when: $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Nenastaveno';

  @override
  String get extAddonOffHelps =>
      'Vypnuto. Dál poskytuje podrobnosti a hledání ostatním doplňkům.';

  @override
  String get extAddonSetUp => 'Nastavit';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Nastavit doplněk $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Nastavte ho v telefonu nebo počítači na webu $host a pak přidejte odkaz, který dostanete.';
  }

  @override
  String get extAddonConfigure => 'Nastavit v prohlížeči';

  @override
  String get extAddonAgain => 'Přidat znovu';

  @override
  String extAddonAgainNamed(String name) {
    return 'Přidat znovu doplněk $name';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Priorita $place z $count';
  }

  @override
  String get extAddonMoveUp => 'Přesunout nahoru';

  @override
  String get extAddonMoveDown => 'Přesunout dolů';

  @override
  String get extAddonCheck => 'Zkontrolovat tento doplněk';

  @override
  String get extAddonHelps => 'Pomáhat ostatním doplňkům';

  @override
  String get extAddonHelpsLine =>
      'Poskytuje podrobnosti a hledání tam, kde je ostatní doplňky nemají. Bez toho se některé tituly neotevřou.';

  @override
  String get extAddonRemoveBody =>
      'Jeho katalogy a zdroje zmizí. Vaše záložky z něj zůstanou a otevřou se, pokud jejich tituly má jiný doplněk.';

  @override
  String get extAddonRemoveHelps =>
      'Dál poskytuje podrobnosti a hledání ostatním doplňkům.';

  @override
  String extAddonReplaced(String name) {
    return 'Aktualizováno: $name. Nové nastavení nahradilo staré.';
  }

  @override
  String get extAddonServer => 'Server';

  @override
  String get extAddonGives => 'Co poskytuje';

  @override
  String get extAddonAbout => 'O tomto doplňku';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hledat doplňky ($count)',
      many: 'Hledat doplňky ($count)',
      few: 'Hledat doplňky ($count)',
      one: 'Hledat doplňky ($count)',
      zero: 'Hledat doplněk',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Pro „$query“ se nenašel žádný doplněk';
  }

  @override
  String get extAboutCinemeta =>
      'Seznamy filmů a seriálů přímo od Stremio, i s podrobnostmi';

  @override
  String get extAboutOpenSubtitles => 'Titulky v mnoha jazycích';

  @override
  String get extDiscoverTitle => 'Objevit';

  @override
  String extDiscoverFailed(String reason) {
    return 'Seznam „Objevit“ se nenačetl: $reason';
  }

  @override
  String get extDiscoverEmpty => 'Seznam Stremio je teď prázdný.';

  @override
  String get extDiscoverOffline =>
      'Jste offline. Zkuste to znovu, až budete mít připojení.';

  @override
  String get extDiscoverUnread =>
      'Seznam Stremio se nepodařilo načíst. Zkuste to znovu později.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Doplněk $done/$total: kontrola…',
      many: 'Doplněk $done/$total: kontrola…',
      few: 'Doplněk $done/$total: kontrola…',
      one: 'Kontrola $total doplňku…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Offline · je potřeba připojení';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nepodařilo se zkontrolovat $count doplňků',
      many: 'Nepodařilo se zkontrolovat $count doplňku',
      few: 'Nepodařilo se zkontrolovat $count doplňky',
      one: 'Nepodařilo se zkontrolovat $count doplněk',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Automatická aktualizace';

  @override
  String get extUpdateWebView => 'Aktualizovat WebView';

  @override
  String get libraryAllDownloads => 'Všechna stahování';

  @override
  String extHomeShows(String name) {
    return 'Na domovské obrazovce je teď $name';
  }

  @override
  String get extAddonOnExplore => 'Jeho katalogy jsou v části Prozkoumat';

  @override
  String get extensionPageAsks => 'Webová stránka';

  @override
  String get extListInstalled => 'Vše, co je nainstalováno';

  @override
  String get extReposInUse => 'Používané';

  @override
  String get extReposMore => 'Ostatní repozitáře';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Hledat repozitáře ($countString)',
      many: 'Hledat repozitáře ($countString)',
      few: 'Hledat repozitáře ($countString)',
      one: 'Hledat repozitáře ($countString)',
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

    return 'Nainstalováno: $countString z $totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Zapnuto: $countString z $totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return 'Služba $service váš klíč nepřijímá. Zadejte ho znovu v části $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return 'Služba $service vaše jméno nebo heslo nepřijímá. Zadejte je znovu v části $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Odebírané seznamy';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Teď v kvalitě $quality. Pro kvalitu $better je připojení příliš pomalé.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Teď ze zdroje $source. Zdroj $before se načítal příliš pomalu.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Tento zdroj se načítá příliš pomalu. Jiné: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Přehrát na zařízení $name';
  }

  @override
  String playOnSent(String name) {
    return 'Odesláno do zařízení $name';
  }

  @override
  String playOnNotReached(String name) {
    return 'Zařízení $name neodpovídá. Otevřete v něm SkyStream; obě zařízení musí být ve stejné síti Wi-Fi.';
  }

  @override
  String playOnRefused(String name) {
    return 'Zařízení $name nedokázalo tento titul otevřít.';
  }

  @override
  String get phoneRemote => 'Telefon jako ovladač';

  @override
  String get phoneRemoteLineHere =>
      'Ovládejte SkyStream na tomto zařízení telefonem';

  @override
  String get phoneRemoteLinePhone =>
      'Ovládejte SkyStream v televizi nebo počítači';

  @override
  String get remoteAllow => 'Povolit telefonům ovládat SkyStream';

  @override
  String get remoteAllowLine => 'Přes domácí síť, bez internetu';

  @override
  String get remoteStepNetwork => 'Připojte telefon ke stejné domácí síti.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'V telefonu otevřete SkyStream a pak $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Vyberte tam zařízení $name a zadejte tento kód:';
  }

  @override
  String get remoteScan => 'Nebo tento kód naskenujte fotoaparátem telefonu.';

  @override
  String get remoteQrCode => 'QR kód k připojení telefonu';

  @override
  String remoteAddressHere(String address) {
    return 'Telefon toto zařízení nenachází? Zadejte v telefonu tuto adresu: $address';
  }

  @override
  String get remoteCodeSpent => 'Bylo zadáno příliš mnoho nesprávných kódů.';

  @override
  String get remotePhones => 'Telefony';

  @override
  String get remotePhoneUnnamed => 'Telefon';

  @override
  String get remoteForgetPhone =>
      'Telefon nebude moct ovládat SkyStream na tomto zařízení, dokud ho znovu nepřipojíte.';

  @override
  String get remoteForgetDevice =>
      'Tento telefon nebude moct dané zařízení ovládat, dokud je znovu nepřipojíte.';

  @override
  String get remoteNotSeen =>
      'Telefony toto zařízení samy nenajdou. Zadejte jeho adresu v telefonu.';

  @override
  String get remoteNotAllowed =>
      'SkyStream nemá povoleno hledat zařízení ve vaší síti. Povolte to v nastavení tohoto zařízení v části „Místní síť“.';

  @override
  String get remoteNotOpened => 'Ovládání telefonem se nepodařilo zapnout.';

  @override
  String get remoteNoNetwork => 'Toto zařízení není v domácí síti.';

  @override
  String get remoteWindows =>
      'Nemůže se připojit žádný telefon? Nastavte tuto síť ve Windows jako privátní. Pokud to nestačí, musí správce povolit SkyStream v bráně firewall.';

  @override
  String get remoteYourDevices => 'Vaše zařízení';

  @override
  String get remoteNearby => 'V této síti';

  @override
  String get remoteLooking => 'Hledání televizí a počítačů…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'V televizi nebo počítači otevřete SkyStream, pak $settings › $page a funkci zapněte. Obě zařízení musí být ve stejné síti Wi-Fi. V sítích, které zařízení od sebe oddělují, třeba v hotelech, to nefunguje.';
  }

  @override
  String get remoteTypeAddress => 'Zadat adresu';

  @override
  String get remoteTypeAddressLine =>
      'Najdete ji v televizi nebo počítači pod kódem';

  @override
  String get remoteAddress => 'Adresa';

  @override
  String get remoteAddressWrong => 'Toto není adresa v domácí síti';

  @override
  String get remoteNobodyThere => 'Na této adrese SkyStream neodpovídá';

  @override
  String remoteCodeHelp(String name) {
    return 'Zadejte šest číslic, které zobrazuje zařízení $name.';
  }

  @override
  String get remoteConnect => 'Připojit';

  @override
  String remoteInvite(String name) {
    return 'Připojit tento telefon k zařízení $name?';
  }

  @override
  String get remoteInviteBody =>
      'Telefon v něm pak bude moct ovládat SkyStream.';

  @override
  String remoteInviteKnown(String name) {
    return 'Zařízení $name už je připojené. Připojte ho znovu, jen pokud byl kód z jeho obrazovky právě naskenován.';
  }

  @override
  String get remoteWrongCode =>
      'Kód není správný. Podívejte se na obrazovku a zadejte ho znovu.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return 'Zařízení $name teď nezobrazuje žádný kód. Otevřete v něm $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return 'Zařízení $name se právě připojuje k jinému telefonu. Zkuste to za chvíli znovu.';
  }

  @override
  String remoteForgotten(String name) {
    return 'Zařízení $name už tento telefon nezná. Připojte je znovu.';
  }

  @override
  String remoteVersions(String name) {
    return 'Aktualizujte SkyStream v tomto telefonu i v zařízení $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Připojování k zařízení $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Přehrává se na zařízení $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Hledání titulu „$title“…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'Titul „$title“ není v žádném z vašich rozšíření.';
  }

  @override
  String get remoteButtons => 'Tlačítka';

  @override
  String get remoteKeyboard => 'Klávesnice';

  @override
  String remoteTypeOn(String name) {
    return 'Psát na zařízení $name';
  }

  @override
  String get remoteTypeHidden => 'Text, který už tam je, se tady nezobrazuje.';

  @override
  String get remoteUp => 'Nahoru';

  @override
  String get remoteDown => 'Dolů';

  @override
  String get profiles => 'Profily';

  @override
  String get profilesLine => 'Každý s vlastní historií a záložkami';

  @override
  String get profilesNote =>
      'Každý profil má vlastní historii, záložky a účty pro evidenci zhlédnutého.';

  @override
  String get profilesSwitch =>
      'Profil přepnete stisknutím obrázku nahoře na stránce „Domů“.';

  @override
  String get profileSwitch => 'Přepnout profil';

  @override
  String get profileWho => 'Kdo se dívá?';

  @override
  String get profileAdd => 'Přidat profil';

  @override
  String get profilesEdit => 'Upravit profily';

  @override
  String get profileEdit => 'Upravit profil';

  @override
  String get profileFirst => 'Profil 1';

  @override
  String profileLocked(String name) {
    return '$name, vyžaduje PIN';
  }

  @override
  String get profileName => 'Jméno';

  @override
  String get profileNameNeeded => 'Zadejte jméno';

  @override
  String profileNameLong(int count) {
    return 'Nejvýše $count znaků';
  }

  @override
  String profilesFull(int count) {
    return 'Na tomto zařízení může být nejvýše $count profilů';
  }

  @override
  String get profilePin => 'PIN';

  @override
  String get profilePinAsked => 'Vyžaduje se při otevření tohoto profilu';

  @override
  String get profilePinChange => 'Změnit PIN';

  @override
  String profilePinOf(String name) {
    return 'PIN k profilu $name';
  }

  @override
  String get profilePinChoose => 'Zvolte PIN';

  @override
  String get profilePinAgain => 'Zadejte ho ještě jednou';

  @override
  String get profilePinDiffers => 'Zadané PINy se neshodují. Zvolte PIN znovu.';

  @override
  String get profilePinNote => 'Čtyři číslice';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nesprávný PIN. Zbývá $count pokusů',
      many: 'Nesprávný PIN. Zbývá $count pokusu',
      few: 'Nesprávný PIN. Zbývají $count pokusy',
      one: 'Nesprávný PIN. Zbývá $count pokus',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Příliš mnoho nesprávných PINů. Zkuste to znovu za $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$count z $all číslic';
  }

  @override
  String get profilePinDelete => 'Smazat poslední číslici';

  @override
  String get profilePinForgot => 'Zapomenutý PIN?';

  @override
  String profileForgetTitle(String name) {
    return 'Odstranit profil $name z tohoto zařízení?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Vyprázdnit profil $name na tomto zařízení?';
  }

  @override
  String get profileForgetBody =>
      'Zapomenutý PIN nelze zobrazit ani přeskočit. Historie profilu, jeho záložky, označení „Zhlédnuto“ a přihlašovací údaje ke službám pro evidenci zhlédnutého se tím z tohoto zařízení smažou.';

  @override
  String get profileForget => 'Odstranit';

  @override
  String get profileEmpty => 'Vyprázdnit';

  @override
  String get profileDelete => 'Smazat profil';

  @override
  String profileDeleteTitle(String name) {
    return 'Smazat profil $name?';
  }

  @override
  String get profilesResetOthers =>
      'Ostatní profily na tomto zařízení se smažou se vším, co v nich je.';

  @override
  String get profileDeleteBody =>
      'Historie profilu, jeho záložky, označení „Zhlédnuto“ a přihlašovací údaje ke službám pro evidenci zhlédnutého se tím smažou, a to i na vašich dalších zařízeních, pokud jsou synchronizovaná.';

  @override
  String get profileKeptApart => 'Uchovává se zvlášť';

  @override
  String get profileOwnHistory => 'Historie, záložky, označení „Zhlédnuto“';

  @override
  String get profileOwnHistoryNote => 'Každý profil má vlastní';

  @override
  String get profileOwnTrackers => 'Účty pro evidenci zhlédnutého';

  @override
  String get profileShared =>
      'Rozšíření, stažené soubory a nastavení aplikace jsou společné pro všechny na tomto zařízení.';

  @override
  String get profilePinIsALock =>
      'PIN brání ostatním v otevření profilu. Nic nešifruje.';

  @override
  String get profileFaceSmile => 'Úsměv';

  @override
  String get profileFaceLaugh => 'Smích';

  @override
  String get profileFaceShades => 'Sluneční brýle';

  @override
  String get profileFaceSurprise => 'Překvapení';

  @override
  String get profileFaceSquint => 'Pevně zavřené oči';

  @override
  String get profileFaceWink => 'Mrknutí';

  @override
  String get profileFaceSleep => 'Spánek';

  @override
  String get profileFaceTongue => 'Vyplazený jazyk';

  @override
  String get backupAndSync => 'Záloha a synchronizace';

  @override
  String get backupAndSyncLine =>
      'Uložte svá data do souboru, nebo je z něj obnovte';

  @override
  String get backupAndSyncLineBoth =>
      'Vaše data na všech zařízeních nebo v souboru';

  @override
  String get backup => 'Záloha';

  @override
  String get backupSave => 'Uložit zálohu';

  @override
  String get backupSaveLine =>
      'Historie, záložky, rozšíření a nastavení v jednom souboru';

  @override
  String get backupRestoreFrom => 'Obnovit ze souboru';

  @override
  String get backupRestoreFromLine => 'Nejdřív uvidíte, co v něm je';

  @override
  String get backupUndo => 'Vrátit zpět poslední obnovení';

  @override
  String get backupUndoLine => 'Možné do zavření aplikace SkyStream';

  @override
  String get backupProtect => 'Chránit heslem';

  @override
  String get backupOpenNote =>
      'Soubor si může přečíst každý, kdo ho má. Proto v něm nebudou vaše přihlašovací údaje, API klíče, adresy doplňků ani to, co si uložila rozšíření.';

  @override
  String get backupSealedNote =>
      'V souboru bude všechno, i vaše přihlašovací údaje. Bez hesla ho nikdo neotevře. Heslo nelze resetovat.';

  @override
  String get backupPasswordAgain => 'Heslo ještě jednou';

  @override
  String backupPasswordShort(int count) {
    return 'Alespoň $count znaků';
  }

  @override
  String get backupPasswordDiffers => 'Hesla se neshodují';

  @override
  String get backupNobody => 'Zaškrtněte profil';

  @override
  String get backupSaveShort =>
      'Některé přihlašovací údaje nebo klíče se nepodařilo přečíst a v souboru chybí.';

  @override
  String get backupSaved => 'Záloha je uložena';

  @override
  String get backupSaveFailed => 'Zálohu se nepodařilo uložit';

  @override
  String backupNoneFound(String folder) {
    return 'SkyStream nevidí ve složce $folder žádnou zálohu';
  }

  @override
  String get backupOtherFile => 'Vybrat jiný soubor';

  @override
  String get backupNoWindow => 'Toto zařízení nemá okno pro výběr souboru.';

  @override
  String get backupNotOne => 'Tento soubor není záloha aplikace SkyStream.';

  @override
  String get backupNewer =>
      'Tato záloha je z novější verze aplikace SkyStream. Nejdřív aplikaci aktualizujte.';

  @override
  String get backupDamaged => 'Tato záloha je poškozená nebo neúplná.';

  @override
  String get backupTooLarge => 'Na zálohu je to příliš velké.';

  @override
  String get backupOpenHelp =>
      'Tato záloha je chráněná. Zadejte heslo, se kterým byla uložena.';

  @override
  String get backupOpen => 'Otevřít zálohu';

  @override
  String get backupWrongPassword => 'To není heslo k této záloze';

  @override
  String get backupRestore => 'Obnovit';

  @override
  String backupFrom(String system, String date) {
    return 'Záloha aplikace SkyStream ze systému $system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'Záloha aplikace SkyStream, $date';
  }

  @override
  String get backupTrust =>
      'Obnovujte jen vlastní zálohu nebo takovou, které důvěřujete.';

  @override
  String get backupHistory => 'Historie a označení „Zhlédnuto“';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titulů',
      many: '$count titulu',
      few: '$count tituly',
      one: '$count titul',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count epizod',
      many: '$count epizody',
      few: '$count epizody',
      one: '$count epizoda',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repozitářů',
      many: '$count repozitáře',
      few: '$count repozitáře',
      one: '$count repozitář',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Přehrávač, titulky, síť a další';

  @override
  String get backupAccountsHold => 'Přihlašovací údaje, hesla a API klíče';

  @override
  String get backupAccountsNone => 'Jen v záloze s heslem';

  @override
  String get backupNone => 'V této záloze chybí';

  @override
  String get backupHere => 'Současná data na tomto zařízení';

  @override
  String get backupKeep => 'Ponechat a přidat';

  @override
  String get backupKeepNote =>
      'Vše, co tu je, zůstane. Pokud je něco na obou místech, platí novější verze.';

  @override
  String get backupReplace => 'Nahradit';

  @override
  String get backupNotWhole =>
      'Část tohoto souboru chybí nebo ji nelze přečíst. Proto ho lze jen přidat k tomu, co tu je, a nic se nenahradí.';

  @override
  String get backupReplaceNote =>
      'Co zaškrtnete, bude stejné jako v záloze. Co v záloze není, se z tohoto zařízení smaže.';

  @override
  String get backupReplaceTitle => 'Nahradit to, co tu je?';

  @override
  String get backupCanUndo =>
      'Do zavření aplikace SkyStream to můžete vrátit zpět.';

  @override
  String get backupRestored => 'Záloha je obnovena';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Přidáno $count položek',
      many: 'Přidáno $count položky',
      few: 'Přidány $count položky',
      one: 'Přidána $count položka',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Změněno $count položek',
      many: 'Změněno $count položky',
      few: 'Změněny $count položky',
      one: 'Změněna $count položka',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Smazáno $count položek',
      many: 'Smazáno $count položky',
      few: 'Smazány $count položky',
      one: 'Smazána $count položka',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Všechno už tady bylo.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count položek se nepodařilo přečíst.',
      many: '$count položky se nepodařilo přečíst.',
      few: '$count položky se nepodařilo přečíst.',
      one: '$count položku se nepodařilo přečíst.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Tyto repozitáře a doplňky přidejte znovu ručně, jejich adresy v souboru nejsou: $names';
  }

  @override
  String get backupStartsAnew =>
      'SkyStream se teď znovu spustí, aby přihlašovací údaje začaly platit.';

  @override
  String get backupRestoreFailed =>
      'Nepodařilo se obnovit všechno. Zkuste to znovu, nebo to vraťte zpět v části „Záloha a synchronizace“.';

  @override
  String get backupUndoTitle => 'Vrátit zpět poslední obnovení?';

  @override
  String get backupUndoBody =>
      'Co záloha přidala nebo změnila, vrátí se do předchozího stavu. Vaše pozdější změny zůstanou. Nainstalovaná rozšíření zůstanou také.';

  @override
  String get backupUndoKeepsAccounts =>
      'Přihlašovací údaje zůstanou takové, jaké jsou teď, protože se je před obnovením nepodařilo přečíst všechny.';

  @override
  String get backupUndone => 'Obnovení je vráceno zpět';

  @override
  String get collections => 'Kolekce';

  @override
  String get collectionsAllBookmarks => 'Všechny záložky';

  @override
  String get collectionNew => 'Nová kolekce';

  @override
  String get collectionAdd => 'Přidat do kolekce';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titulů',
      many: '$count titulu',
      few: '$count tituly',
      one: '$count titul',
      zero: 'Zatím žádné tituly',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Název';

  @override
  String collectionNameFault(int count) {
    return 'Zadejte název, nejvýše $count znaků.';
  }

  @override
  String get collectionRename => 'Přejmenovat';

  @override
  String get collectionChangeOrder => 'Změnit pořadí';

  @override
  String get collectionOrderByRemote =>
      'Stisknutím OK titul uchopte, šipkami ho přesuňte a znovu stiskněte OK.';

  @override
  String get fieldPressOk => 'Stisknutím OK začnete psát';

  @override
  String get collectionOrderByHand =>
      'Přetáhněte tituly do pořadí, jaké chcete.';

  @override
  String collectionPlace(int number, int count) {
    return '$number z $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Smazat kolekci „$name“?';
  }

  @override
  String get collectionDeleteKeeps => 'Tituly z ní zůstanou v záložkách.';

  @override
  String get collectionTakeOut => 'Odstranit z této kolekce';

  @override
  String collectionAdded(String name) {
    return 'Přidáno do kolekce „$name“';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Odstraněno z kolekce „$name“';
  }

  @override
  String get collectionEmpty =>
      'Titul přidáte volbou „Přidat do kolekce“ v jeho nabídce.';

  @override
  String get sync => 'Synchronizace';

  @override
  String get syncLine =>
      'Historie, záložky, označení „Zhlédnuto“, rozšíření a nastavení. Vše se zašifruje dřív, než opustí toto zařízení.';

  @override
  String get syncLater =>
      'Server teď není dostupný. Aplikace to sama zkusí znovu.';

  @override
  String get syncWaiting =>
      'Připojeno. Otevřete SkyStream i na svém druhém zařízení, aby se jeho data mohla přenést sem.';

  @override
  String get syncGone =>
      'Synchronizace skončila: buď byla ukončena na jiném zařízení, nebo se toto zařízení dlouho nepoužívalo. Co je zde, zůstane. Chcete-li pokračovat, synchronizaci znovu zapněte nebo zadejte kód.';

  @override
  String get syncTooOld =>
      'Jiné zařízení má novější verzi aplikace SkyStream. Chcete-li dál synchronizovat, aktualizujte ji i na tomto zařízení.';

  @override
  String get syncStuck =>
      'Synchronizace nemůže pokračovat: klíčenka s hesly na tomto zařízení je zamčená, nebo už není místo. Aplikace to sama zkusí znovu.';

  @override
  String get syncHeld =>
      'Synchronizace je pozastavená, protože SkyStream naposledy nenaběhl správně. Zavřete aplikaci, znovu ji otevřete a pak to zkuste ještě jednou.';

  @override
  String get syncNotKept =>
      'Toto zařízení nedokázalo uložit klíč k synchronizaci. Jeho klíčenka s hesly může být zamčená: odemkněte ji, nebo zařízení restartujte, a pak to zkuste znovu.';

  @override
  String get syncKeyUnprotected =>
      'Chráněné úložiště tohoto zařízení nepřijímá klíč k synchronizaci aplikace SkyStream, proto se klíč uchovává v jejím souboru s nastavením. Kdo tento soubor přečte, jak to na Macu dokážou jiné programy, může vidět a měnit to, co vaše zařízení sdílejí.';

  @override
  String get syncYourDevices => 'Vaše zařízení';

  @override
  String syncSynced(String when) {
    return 'Synchronizováno $when';
  }

  @override
  String get syncThisDevice => 'Toto zařízení';

  @override
  String get syncPhone => 'Telefon';

  @override
  String get syncTablet => 'Tablet';

  @override
  String get syncTv => 'Televize';

  @override
  String get syncComputer => 'Počítač';

  @override
  String get syncAdd => 'Přidat zařízení';

  @override
  String get syncAddLine => 'Zobrazí kód k naskenování nebo zadání';

  @override
  String get syncPicture => 'QR kód, vedle něj je stejný kód k zadání';

  @override
  String get syncScan => 'Naskenujte tento QR kód druhým zařízením';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Nebo tam otevřete $settings › $page › $enter a zadejte tento kód:';
  }

  @override
  String get syncOnce => 'Funguje jen jednou, během příštích 10 minut';

  @override
  String get syncRanOut => 'Platnost tohoto kódu vypršela.';

  @override
  String syncCame(String name) {
    return 'Zařízení $name je připojené';
  }

  @override
  String get syncEnter => 'Zadat kód';

  @override
  String get syncEnterLine => 'Ze zařízení, které má vaše data';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'Na zařízení, které má vaše data, otevřete $settings › $page › $add. Kód, který se tam zobrazí, zadejte sem.';
  }

  @override
  String get syncConnecting => 'Připojování… Může to trvat několik sekund.';

  @override
  String get syncCodeShort => 'Kód má 12 znaků: písmena a číslice';

  @override
  String get syncCodeWrong =>
      'Tento kód nefunguje, nebo už neplatí. Každý kód funguje jen jednou, po dobu 10 minut: na druhém zařízení zobrazte nový.';

  @override
  String get syncTooMany =>
      'Příliš mnoho pokusů z vaší sítě. Počkejte hodinu a zkuste to znovu.';

  @override
  String get syncTooManyToday =>
      'Pro dnešek bylo z vaší sítě příliš mnoho pokusů. Zkuste to znovu zítra.';

  @override
  String get syncFull =>
      'Na serveru teď není místo pro nová zařízení. Zkuste to znovu jiný den.';

  @override
  String get syncUnreachable =>
      'Server není dostupný. Zkontrolujte připojení, nebo to zkuste znovu později. Nic se nezměnilo.';

  @override
  String get syncAskTitle =>
      'Sdílet data se zařízeními propojenými s tímto kódem?';

  @override
  String get syncAskShared =>
      'Od této chvíle budou toto zařízení a zařízení propojená s kódem navzájem sdílet historii, záložky, označení „Zhlédnuto“, profily, rozšíření a nastavení.';

  @override
  String get syncAskHistories =>
      'Historie z tohoto zařízení a historie z ostatních se spojí a už je nepůjde oddělit.';

  @override
  String syncAskProfile(String name) {
    return 'Z profilu $name a prvního profilu na ostatních zařízeních se stane jeden profil. Jejich historie se spojí a už je nepůjde oddělit.';
  }

  @override
  String get syncAskStays =>
      'Přihlašovací údaje, klíče, hesla a stažené soubory zůstanou na tomto zařízení.';

  @override
  String get syncAskOwn =>
      'Pokračujte, jen pokud je tento kód na vašem vlastním zařízení, které máte před sebou. Pokud vám ho někdo poslal, tato osoba by viděla, co sledujete, a mohla by to měnit, a její rozšíření by se dostala na toto zařízení.';

  @override
  String get syncConnect => 'Připojit';

  @override
  String get syncJoined =>
      'Připojeno. Data z vašich ostatních zařízení se přenášejí na pozadí.';

  @override
  String get syncAlready => 'Toto zařízení už se synchronizuje s jinými';

  @override
  String syncAlreadyLine(String sync) {
    return 'Chcete-li ho připojit k jiným zařízením, nejdřív tady vypněte funkci „$sync“.';
  }

  @override
  String get syncOffTitle => 'Vypnout synchronizaci?';

  @override
  String get syncOffLine =>
      'Co je na tomto zařízení, zůstane zde a ostatní zařízení budou pokračovat bez něj. Synchronizaci můžete také ukončit na všech zařízeních: pak se smaže to, co uchovává server.';

  @override
  String get syncOffHere => 'Jen zde';

  @override
  String get syncOffAll => 'Na všech zařízeních';

  @override
  String get syncAddons => 'K ručnímu přidání';

  @override
  String syncAddonsBody(String page, String names) {
    return 'Jejich adresy mohou obsahovat osobní klíč, proto se nesynchronizují. Přidejte je v části $page: $names';
  }

  @override
  String get backupOthersToo =>
      'Změní se i vaše ostatní zařízení, která se synchronizují s tímto.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Chcete-li přenést data na jiné zařízení, jednodušší je funkce „$sync“: žádný soubor k tomu nepotřebujete.';
  }

  @override
  String get settingsResetEndsSync =>
      'Synchronizace na tomto zařízení skončí. Vaše ostatní zařízení si ponechají to, co mají.';

  @override
  String get backupUndoConfirm => 'Vrátit zpět obnovení';

  @override
  String get discordStatus => 'Stav na Discordu';

  @override
  String get discordStatusLine => 'Ukazuje přátelům na Discordu, co sledujete';

  @override
  String get forYou => 'Pro vás';

  @override
  String get forYouLine =>
      'Sekce na domovské obrazovce podle toho, co sledujete a máte v záložkách';

  @override
  String get notInterested => 'Nezajímá mě';

  @override
  String accountPageHelpOpen(String service) {
    return 'Otevřete stránku služby $service a povolte tam SkyStream.';
  }

  @override
  String get accountPageHelpTv =>
      'Naskenujte QR kód telefonem, nebo na libovolném zařízení přejděte na adresu. Pak tam povolte SkyStream.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Prohlížeč se neotevřel. Přejděte na $address na libovolném zařízení.';
  }

  @override
  String get accountTmdbKeeps =>
      'Váš seznam ke zhlédnutí a hodnocení na TMDB zůstanou.';

  @override
  String get tmdbWatchlist => 'Seznam ke zhlédnutí TMDB';

  @override
  String get tmdbWatchlistAdd => 'Přidat do seznamu ke zhlédnutí TMDB';

  @override
  String get tmdbWatchlistRemove => 'Odstranit ze seznamu ke zhlédnutí TMDB';

  @override
  String get tmdbWatchlistEmpty =>
      'Titul přidáte volbou „Přidat do seznamu ke zhlédnutí TMDB“ v jeho nabídce.';

  @override
  String get tmdbRate => 'Ohodnotit na TMDB';

  @override
  String get tmdbRatingRemove => 'Odstranit hodnocení';

  @override
  String get tmdbRatingRemoved => 'Hodnocení odstraněno';

  @override
  String tmdbStars(int count) {
    return '$count z 10 hvězd';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Teď je tu všechno';

  @override
  String get importNewsNotThisTime => 'Nepovedlo se to ani tentokrát';

  @override
  String get importNewsStartsAnew =>
      'SkyStream se teď znovu spustí, aby ukázal, co se přeneslo.';

  @override
  String get titleOfflineSaved => 'Offline · zobrazují se stažené';

  @override
  String get server => 'Server';

  @override
  String get serverLineOurs =>
      'Synchronizace a společná promítání jdou přes server SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'Synchronizace a společná promítání jdou přes $server';
  }

  @override
  String get serverLineNone =>
      'Pro synchronizaci a společná promítání: vlastní server';

  @override
  String get serverHelp =>
      'SkyStream všechno zašifruje, než to opustí toto zařízení. Pokud nechcete používat server SkyStream, můžete si zdarma spustit vlastní.';

  @override
  String get serverGuide => 'Jak ho nastavit';

  @override
  String get serverUse => 'Použít tento server';

  @override
  String get serverUseOurs => 'Použít server SkyStream';

  @override
  String get serverWantsHttps =>
      'Mimo domácí síť musí adresa začínat na https://.';

  @override
  String get serverNotReached =>
      'Server neodpovídá. Zkontrolujte adresu a připojení.';

  @override
  String get serverOther =>
      'Na této adrese něco je, ale není to server pro SkyStream.';

  @override
  String get serverUnready =>
      'Tento server není úplně nastavený, nebo je příliš starý. Spusťte na počítači znovu jeho nastavení.';

  @override
  String get serverMoveTitle =>
      'Opustit dosavadní synchronizaci tohoto zařízení?';

  @override
  String get serverMoveBody =>
      'Toto zařízení začne novou synchronizaci přes jiný server. Co je na tomto zařízení, zůstane. Vaše ostatní zařízení budou společně pokračovat bez něj. Potom je přidejte do nové synchronizace.';

  @override
  String syncAskServer(String server) {
    return 'Synchronizace ostatních zařízení jde přes server $server, ne přes server SkyStream. Toto zařízení pak bude používat stejný server, i pro společná promítání.';
  }

  @override
  String get syncAskServerOurs =>
      'Synchronizace ostatních zařízení jde přes server SkyStream. Toto zařízení ho pak bude znovu používat, i pro společná promítání.';

  @override
  String syncOtherServer(String server) {
    return 'Pokud vaše druhé zařízení používá jiný server, zvolte tady nejdřív stejný v položce „$server“.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Pokud kód opisujete, zadejte tam nejdřív v položce „$row“ tento server: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Připojit se k serveru $server?';
  }

  @override
  String get partyAskBody =>
      'Toto společné promítání není na serveru SkyStream, ale na serveru, který někdo provozuje sám. Provozovatel vidí vaši internetovou adresu a to, kdy se účastníte, ale žádné názvy, jména ani zprávy. Pokračujte jen tehdy, když víte, kdo vás pozval.';

  @override
  String partyOn(String server) {
    return 'Toto společné promítání je na serveru $server.';
  }

  @override
  String get partyInviteLine =>
      'Pošlete ostatním pozvánku, nebo je nechte naskenovat obrázek. Samotný kód nestačí.';

  @override
  String get partyInviteCopy => 'Kopírovat pozvánku';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Podívej se se mnou na „$title“ v aplikaci SkyStream. Otevři tento odkaz, nebo v aplikaci SkyStream otevři Nastavení, zvol „Přidat se pomocí kódu“ a vlož ho tam: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Pokud je promítání na vlastním serveru, vložte sem celou pozvánku.';

  @override
  String get partyTryOurs => 'Hledat na serveru SkyStream';

  @override
  String get titleDownloadOnMobileData => 'Používáte mobilní data.';
}
