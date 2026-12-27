// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Croatian (`hr`).
class AppLocalizationsHr extends AppLocalizations {
  AppLocalizationsHr([String locale = 'hr']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Hrvatski';

  @override
  String get home => 'Početna';

  @override
  String get search => 'Pretraživanje';

  @override
  String get explore => 'Istraži';

  @override
  String get exploreAnime => 'Istraži anime';

  @override
  String get library => 'Knjižnica';

  @override
  String get settings => 'Postavke';

  @override
  String get extensions => 'Proširenja';

  @override
  String get retry => 'Pokušaj ponovno';

  @override
  String get factoryReset => 'Potpuno resetiranje';

  @override
  String get startupError => 'Pogreška pri pokretanju';

  @override
  String get general => 'Opće';

  @override
  String get recordWatchHistory => 'Snimaj povijest gledanja';

  @override
  String get fullScreenMode => 'Cijeli zaslon';

  @override
  String get defaultHomeScreen => 'Zadani početni zaslon';

  @override
  String get player => 'Reproduktor';

  @override
  String get defaultPlayer => 'Zadani reproduktor';

  @override
  String get leftGesture => 'Lijeva gesta';

  @override
  String get rightGesture => 'Desna gesta';

  @override
  String get doubleTapToSeek => 'Dvaput dodirnite za premotavanje';

  @override
  String get swipeToSeek => 'Povucite za premotavanje';

  @override
  String get seekDuration => 'Duljina premotavanja';

  @override
  String get defaultResizeMode => 'Zadani način promjene veličine';

  @override
  String get hardwareDecoding => 'Hardversko dekodiranje';

  @override
  String get network => 'Mreža';

  @override
  String get dnsOverHttps => 'DNS preko HTTPS-a';

  @override
  String get dohProvider => 'DoH pružatelj';

  @override
  String get githubProxy => 'GitHub proxy';

  @override
  String get githubProxySubtitle =>
      'Preusmjeri preuzimanja proširenja preko jsDelivra radi zaobilaženja blokada pružatelja.';

  @override
  String get manageExtensions => 'Upravljanje proširenjima';

  @override
  String get resetDataKeepExtensions => 'Resetiraj podatke (zadrži proširenja)';

  @override
  String get developer => 'Razvijatelj';

  @override
  String get developerOptions => 'Opcije za razvijatelje';

  @override
  String get about => 'O aplikaciji';

  @override
  String get version => 'Verzija';

  @override
  String get openSourceLicences => 'Licence otvorenog koda';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream je slobodan softver pod licencom GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025. – 2026. suradnici projekta SkyStream.\nSkyStream je slobodan softver: smijete ga dalje distribuirati i mijenjati pod uvjetima licence GNU General Public License, verzija 3. Dolazi BEZ IKAKVOG JAMSTVA. Izvorni kod nalazi se na github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Omogućeno';

  @override
  String get disabled => 'Onemogućeno';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Pridružite se našem poslužitelju';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Pridružite se našem kanalu';

  @override
  String developedBy(String name) {
    return 'Razvoj: $name';
  }

  @override
  String get system => 'Sustav';

  @override
  String get dark => 'Tamno';

  @override
  String get light => 'Svijetlo';

  @override
  String get later => 'Kasnije';

  @override
  String get updateNow => 'Ažuriraj sada';

  @override
  String get save => 'Spremi';

  @override
  String get cancel => 'Odustani';

  @override
  String get close => 'Zatvori';

  @override
  String get delete => 'Izbriši';

  @override
  String get viewDetails => 'Vidi detalje';

  @override
  String get clearAll => 'Očisti sve';

  @override
  String get all => 'Sve';

  @override
  String get none => 'Nijedan';

  @override
  String get confirmDownload => 'Potvrdi preuzimanje';

  @override
  String get downloadNow => 'Preuzmi sada';

  @override
  String get downloadUnavailable => 'Nedostupno';

  @override
  String get selectAnotherSource => 'Odaberi drugi';

  @override
  String get watchHistoryCleared => 'Povijest gledanja očišćena';

  @override
  String get downloadingUpdate => 'Preuzimanje ažuriranja…';

  @override
  String updateAvailableTag(String tag) {
    return 'Dostupno ažuriranje: $tag';
  }

  @override
  String get selectProviderToStart => 'Odaberite pružatelja za početak';

  @override
  String get continueWatching => 'Nastavi gledati';

  @override
  String get noInternetConnection => 'Nema internetske veze';

  @override
  String get goToDownloads => 'Idi na preuzimanja';

  @override
  String get selectProvider => 'Odaberi pružatelja';

  @override
  String get searchHint => 'Traži filmove, serije…';

  @override
  String get recentSearches => 'Nedavna pretraživanja';

  @override
  String removeFromSearchHistory(String query) {
    return 'Ukloni „$query” iz povijesti pretraživanja';
  }

  @override
  String get noResultsFound => 'Nema rezultata.';

  @override
  String get popularMovies => 'Popularni filmovi';

  @override
  String get popularTVShows => 'Popularne serije';

  @override
  String get newMovies => 'Novi filmovi';

  @override
  String get newTVShows => 'Nove serije';

  @override
  String get featuredMovies => 'Izdvojeni filmovi';

  @override
  String get featuredTVShows => 'Izdvojene serije';

  @override
  String get downloads => 'Preuzimanja';

  @override
  String get bookmarks => 'Oznake';

  @override
  String get noDownloadsYet => 'Još nema preuzimanja';

  @override
  String get deleteAll => 'Izbriši sve';

  @override
  String get completed => 'Dovršeno';

  @override
  String get statusFinished => 'Završeno';

  @override
  String get statusFailed => 'Neuspjelo';

  @override
  String get statusCanceled => 'Otkazano';

  @override
  String get statusPaused => 'Pauzirano';

  @override
  String get language => 'Jezik';

  @override
  String get english => 'Engleski';

  @override
  String get hindi => 'Hindski';

  @override
  String get kannada => 'Kannada';

  @override
  String get unknown => 'Nepoznato';

  @override
  String get on => 'Uključeno';

  @override
  String get off => 'Isključeno';

  @override
  String get resetDataSubtitle =>
      'Očisti postavke, oznake i povijest, zadrži proširenja';

  @override
  String get factoryResetSubtitle =>
      'Izbriši sve podatke, postavke i proširenja';

  @override
  String get developerOptionsSubtitle => 'Alati za otklanjanje pogrešaka';

  @override
  String get loading => 'Učitavanje…';

  @override
  String get sec => 'sek';

  @override
  String get min => 'min';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Natrag $count sekundi',
      few: 'Natrag $count sekunde',
      one: 'Natrag $count sekundu',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Naprijed $count sekundi',
      few: 'Naprijed $count sekunde',
      one: 'Naprijed $count sekundu',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Ugrađeni reproduktor';

  @override
  String get customNotSet => 'Prilagođeno (nije postavljeno)';

  @override
  String get left => 'Lijevo';

  @override
  String get right => 'Desno';

  @override
  String size(int size) {
    return 'Veličina: $size';
  }

  @override
  String get background => 'Pozadina';

  @override
  String get customDohUrlLabel => 'Prilagođeni DoH URL';

  @override
  String get enterCustomDohUrl => 'Unesite svoj DoH URL';

  @override
  String get resetDataDialogTitle => 'Resetiraj podatke?';

  @override
  String get resetDataDialogContent =>
      'Ovo će očistiti postavke, oznake i povijest. Instalirana proširenja NEĆE se izbrisati.';

  @override
  String get factoryResetDialogTitle => 'Potpuno resetiranje?';

  @override
  String get factoryResetDialogContent =>
      'Ovo će izbrisati SVE: oznake, povijest, postavke i SVA proširenja. To se ne može poništiti.';

  @override
  String get synopsis => 'Sinopsis';

  @override
  String get noDescription => 'Opis nije dostupan.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Ovaj video je već preuzet. Što želite učiniti?';

  @override
  String get playNow => 'Gledaj sada';

  @override
  String get upNext => 'Slijedi';

  @override
  String get no => 'Ne';

  @override
  String get downloadPaused => 'Preuzimanje pauzirano';

  @override
  String get downloading => 'Preuzimanje';

  @override
  String get speed => 'Brzina';

  @override
  String get remaining => 'Preostalo';

  @override
  String get resume => 'Nastavi';

  @override
  String get pause => 'Pauziraj';

  @override
  String get subtitles => 'Titlovi';

  @override
  String get options => 'Opcije';

  @override
  String get noSubtitlesFound => 'Nisu pronađeni titlovi';

  @override
  String get playbackSpeed => 'Brzina reprodukcije';

  @override
  String get resetDelay => 'Resetiraj odgodu';

  @override
  String get resetToDefault => 'Vrati na zadano';

  @override
  String get fontSize => 'Veličina fonta';

  @override
  String get textColor => 'Boja teksta';

  @override
  String get backgroundColor => 'Boja pozadine';

  @override
  String get searchSubtitleNameHint => 'Naziv titlova…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Ukloni $repoName?';
  }

  @override
  String get addRepository => 'Dodaj skladište';

  @override
  String get installed => 'Instalirano';

  @override
  String get repositories => 'Repozitoriji';

  @override
  String get install => 'Instaliraj';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Instalirati $pluginName iz ovog repozitorija?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'Kopija koju imate dolazi iz repozitorija $source. Umjesto nje instalira se verzija $version iz repozitorija $repoName, a ažuriranja odsad stižu samo iz repozitorija $repoName.';
  }

  @override
  String get error => 'Pogreška';

  @override
  String get ok => 'U redu';

  @override
  String get movies => 'Filmovi';

  @override
  String get series => 'Serije';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'TV uživo';

  @override
  String get debug => 'DEBUG';

  @override
  String get startOver => 'Počni ponovno';

  @override
  String get goBack => 'Natrag';

  @override
  String get restartApp => 'Ponovno pokreni aplikaciju';

  @override
  String get resolving => 'Rješavanje…';

  @override
  String get downloaded => 'Preuzeto';

  @override
  String get download => 'Preuzmi';

  @override
  String get streamUrl => 'URL streama';

  @override
  String get play => 'Reproduciraj';

  @override
  String pausedAt(String time) {
    return 'Pauzirano na $time';
  }

  @override
  String get confirmClearHistory => 'Očistiti cijelu povijest?';

  @override
  String seasonWithNumber(Object number) {
    return 'Sezona $number';
  }

  @override
  String get starting => 'Pokretanje…';

  @override
  String percentWatched(int percent) {
    return '$percent% pogledano';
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
  String get debugTools => 'Alati za otklanjanje pogrešaka';

  @override
  String get playLocalVideo => 'Lokalni video';

  @override
  String get playLocalVideoSubtitle => 'Pokreni s uređaja';

  @override
  String get streamUrlSubtitle => 'Pokreni s URL-a';

  @override
  String get streamTorrent => 'Streamaj torrent';

  @override
  String get streamTorrentSubtitle => 'Odaberite torrent datoteku';

  @override
  String get enterVideoUrlHint => 'URL videozapisa';

  @override
  String get networkStream => 'Mrežni stream';

  @override
  String removedFromHistory(String title) {
    return 'Uklonjeno: $title';
  }

  @override
  String get custom => 'Prilagođeno';

  @override
  String get removeFromHistory => 'Ukloni iz povijesti';

  @override
  String get live => 'UŽIVO';

  @override
  String get volume => 'Glasnoća';

  @override
  String get decrease => 'Smanji';

  @override
  String get increase => 'Povećaj';

  @override
  String get brightness => 'Svjetlina';

  @override
  String get fit => 'Prilagodi';

  @override
  String get zoom => 'Uvećaj';

  @override
  String get stretch => 'Rastegni';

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
    return 'Izvor za $playerName';
  }

  @override
  String get goToExtensions => 'Idi na proširenja';

  @override
  String get availableSources => 'Dostupni izvori';

  @override
  String get seasons => 'Sezone';

  @override
  String get episodes => 'Epizode';

  @override
  String get selectSourceToPlay =>
      'Odaberite izvor u odjeljku „Dostupni izvori”.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString epizoda',
      few: '$countString epizode',
      one: '$countString epizoda',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Epizode nisu pronađene';

  @override
  String get local => 'Lokalno';

  @override
  String get remote => 'Udaljeno';

  @override
  String get torrent => 'Torrent';

  @override
  String get unlock => 'Otključaj';

  @override
  String get lock => 'Zaključaj';

  @override
  String get sources => 'Izvori';

  @override
  String get tracks => 'Zapisi';

  @override
  String get content => 'Sadržaj';

  @override
  String get stats => 'Statistika';

  @override
  String get resize => 'Veličina';

  @override
  String get next => 'Sljedeće';

  @override
  String get previous => 'Prethodno';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Rotiraj';

  @override
  String get windowed => 'Prozor';

  @override
  String get fullscreen => 'Cijeli zaslon';

  @override
  String get movieDetails => 'Detalji';

  @override
  String get showDetails => 'Detalji o seriji';

  @override
  String get tagline => 'Slogan';

  @override
  String get status => 'Status';

  @override
  String get releaseDate => 'Datum izlaska';

  @override
  String get firstAirDate => 'Prvo emitiranje';

  @override
  String get originalLanguage => 'Izvorni jezik';

  @override
  String get originCountry => 'Zemlja podrijetla';

  @override
  String get budgetLabel => 'Proračun';

  @override
  String get revenueLabel => 'Prihod';

  @override
  String get paused => 'Pauzirano';

  @override
  String get watched => 'Pogledano';

  @override
  String get watching => 'Gledam';

  @override
  String get lastWatched => 'Zadnje';

  @override
  String get movie => 'Film';

  @override
  String get director => 'Redatelj';

  @override
  String get creator => 'Autor';

  @override
  String get showMore => 'Više';

  @override
  String get showLess => 'Manje';

  @override
  String get viewAll => 'Vidi sve';

  @override
  String get serverError => 'Pogreška poslužitelja.';

  @override
  String get generalError => 'Greška.';

  @override
  String get skip => 'Preskoči';

  @override
  String get skipIntro => 'Preskoči uvod';

  @override
  String get skipOutro => 'Preskoči odjavnu špicu';

  @override
  String get skipRecap => 'Preskoči sažetak';

  @override
  String get goLive => 'Idi na uživo';

  @override
  String get dismiss => 'Zatvori';

  @override
  String get trying => 'Pokušaj';

  @override
  String get failed => 'Neuspjelo';

  @override
  String get selected => 'Odabrano';

  @override
  String get playing => 'Reprodukcija';

  @override
  String get pending => 'Na čekanju';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference => 'Kvaliteta na Wi-Fi i žičnoj mreži';

  @override
  String get mobileQualityPreference => 'Kvaliteta na mobilnoj mreži';

  @override
  String get anyNoPreference => 'Bez preferencije';

  @override
  String get accounts => 'Računi';

  @override
  String get connectionFailed => 'Povezivanje neuspješno';

  @override
  String get username => 'Korisničko ime';

  @override
  String get password => 'Lozinka';

  @override
  String get apiKey => 'API ključ';

  @override
  String get email => 'E-pošta';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Prijavite se svojim računom za veće limite i titlove bez oglasa.';

  @override
  String get subDlAuthSubtitle =>
      'Unesite svoj SubDL API ključ ili ga dohvatite prijavom na račun u nastavku.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource radi odmah, ali za veću pouzdanost možete umjesto zadanog dodati vlastiti službeni API ključ.';

  @override
  String get qualityNotGuaranteed =>
      'Kvaliteta nije zajamčena. Izvori se slažu prema ovoj postavci, a izvor s više kvaliteta reproducira se u njoj ili u najbližoj nižoj. Reprodukcija ovisi o tome što pružatelj stvarno nudi.';

  @override
  String get keepSourcesOriginalOrder => 'Zadrži prvotni redoslijed izvora';

  @override
  String get openLink => 'Otvori poveznicu';

  @override
  String get diagnostics => 'Dijagnostika';

  @override
  String get viewLogs => 'Vidi zapisnike';

  @override
  String get viewLogsSubtitle => 'Vidi aktivnost aplikacije i pogreške';

  @override
  String get clearCache => 'Očisti predmemoriju slika i videozapisa';

  @override
  String get clearCacheSubtitle =>
      'Oslobađa prostor koji zauzimaju slike i videozapisi u predmemoriji';

  @override
  String get clearCacheDialogTitle => 'Očistiti predmemoriju?';

  @override
  String get clearCacheDialogContent =>
      'Izbrisat će se slike i videozapisi iz predmemorije. Preuzimanja, postavke, povijest i proširenja ostaju.';

  @override
  String get clearCacheNow => 'Očisti predmemoriju';

  @override
  String get cacheCleared => 'Predmemorija očišćena';

  @override
  String get calculating => 'Izračunavanje…';

  @override
  String get playerControls => 'Kontrole reproduktora';

  @override
  String get playerControlsSubtitle => 'Prikaži ili sakrij gumbe reproduktora';

  @override
  String get showPip => 'Gumb za sliku u slici';

  @override
  String get showResize => 'Gumb za veličinu slike';

  @override
  String get showRotate => 'Gumb za rotiranje';

  @override
  String get showPlaybackSpeed => 'Gumb za brzinu reprodukcije';

  @override
  String get showVolume => 'Gumb za glasnoću';

  @override
  String get showEpisodeNavigation => 'Gumbi za prethodnu i sljedeću epizodu';

  @override
  String get playerNothingToPlay => 'Nema ničega za reprodukciju.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Učitavanje izvora nije uspjelo: $error';
  }

  @override
  String get playerResolutionCancelled => 'Otkazano.';

  @override
  String get playerNoStreamsFound => 'Nema pronađenih izvora.';

  @override
  String get playerDrmWidevine =>
      'Ovaj izvor ima zaštitu Widevine DRM, a ona traži licencni modul koji ovaj reproduktor nema.';

  @override
  String get playerDrmPlayReady =>
      'Ovaj izvor ima zaštitu PlayReady DRM, a ona traži licencni modul koji ovaj reproduktor nema.';

  @override
  String get playerDrmLicenceServer =>
      'Ovaj izvor treba ključ za dešifriranje s licencnog poslužitelja, a poslužitelj nije dao upotrebljiv ključ.';

  @override
  String get playerDrmUnknown =>
      'Ovaj je izvor šifriran, a nije dobiven upotrebljiv ključ za dešifriranje.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Reprodukcija nije uspjela: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nijedan od $count izvora nije se mogao reproducirati.',
      few: 'Nijedan od $count izvora nije se mogao reproducirati.',
      one: 'Nijedan se izvor nije mogao reproducirati (isprobano: $count).',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nijedan od $count izvora nije se mogao reproducirati – $reason',
      few: 'Nijedan od $count izvora nije se mogao reproducirati – $reason',
      one:
          'Nijedan se izvor nije mogao reproducirati (isprobano: $count) – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Priprema torrenta…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total peerova · $speed · preuzeto $loaded';
  }

  @override
  String get playerReasonTorrentNotPrepared =>
      'torrent se nije mogao pripremiti';

  @override
  String get playerReasonNoPlayableAddress =>
      'izvor nema adresu za reprodukciju';

  @override
  String get playerReasonLiveFeedDropped =>
      'prijenos uživo više se puta prekinuo';

  @override
  String get playerReasonStreamEndedEarly => 'videozapis je završio prerano';

  @override
  String get playerReasonPlaybackError => 'pogreška pri reprodukciji';

  @override
  String get playerReasonSourceStoppedResponding =>
      'izvor je prestao odgovarati';

  @override
  String get playerReasonSourceNeverStarted => 'izvor se nije pokrenuo';

  @override
  String get playerReasonNetworkDropped => 'prekinuta je mrežna veza';

  @override
  String get playerSourceReachable => 'Dostupno';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'videozapis je završio prije početka reprodukcije';

  @override
  String playerFinished(String title) {
    return 'Odgledano: $title';
  }

  @override
  String get playerReconnecting => 'Ponovno povezivanje…';

  @override
  String get playerWaitingForNetwork => 'Čeka se mreža…';

  @override
  String get torrentStats => 'Statistika torrenta';

  @override
  String get original => 'Izvorno';

  @override
  String playerTrackNumber(int id) {
    return 'Zapis $id';
  }

  @override
  String get subtitleDelay => 'Odgoda titlova';

  @override
  String get playerSourceRestoredPrevious =>
      'Taj se izvor nije mogao reproducirati. Vraćen je prethodni.';

  @override
  String get playerTorrentFileNotReady =>
      'Ta datoteka još nije spremna za reprodukciju.';

  @override
  String get torrentFiles => 'Datoteke torrenta';

  @override
  String get audio => 'Zvuk';

  @override
  String get noAudioTracksReported => 'Nema podataka o audio zapisima';

  @override
  String get loadSubtitleFile => 'Otvori datoteku s titlovima';

  @override
  String get searchSubtitlesOnline => 'Traži na internetu';

  @override
  String get subtitleLanguage => 'Jezik titlova';

  @override
  String subtitleSearchFailed(String error) {
    return 'Pretraživanje nije uspjelo: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Potražite naslov da biste pronašli titlove za njega.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Titlovi nisu pronađeni. Pokušajte s drugim naslovom ili jezikom ili provjerite vezu.';

  @override
  String get seedsPeers => 'Seedovi / peerovi';

  @override
  String get subtitleAppearanceNote =>
      'Promjene se odmah vide. Tijekom reprodukcije možete ih napraviti i u reproduktoru: kartica „Titlovi”, zatim „Stil titlova”.';

  @override
  String get textSize => 'Veličina teksta';

  @override
  String get subtitleTextColour => 'Boja teksta';

  @override
  String get resetSubtitleAppearance => 'Resetiraj izgled titlova';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Natrag na bijeli tekst veličine 22';

  @override
  String get subtitlePreviewSample => 'Đačić šeće za žabom';

  @override
  String get colorWhite => 'Bijela';

  @override
  String get colorYellow => 'Žuta';

  @override
  String get colorCyan => 'Cijan';

  @override
  String get colorGreen => 'Zelena';

  @override
  String get colorMagenta => 'Magenta';

  @override
  String get colorRed => 'Crvena';

  @override
  String get colorBlack => 'Crna';

  @override
  String get colorDarkGrey => 'Tamnosiva';

  @override
  String get subtitleStyle => 'Stil titlova';

  @override
  String get subtitleBackgroundOpacity => 'Neprozirnost pozadine';

  @override
  String get subtitleOutline => 'Obrub';

  @override
  String get subtitleOutlineNone => 'Bez obruba';

  @override
  String get subtitleOutlineThin => 'Tanak';

  @override
  String get subtitleOutlineNormal => 'Srednji';

  @override
  String get subtitleOutlineThick => 'Debeo';

  @override
  String get subtitlePosition => 'Položaj';

  @override
  String get subtitlePositionBottom => 'Na dnu';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Podebljano';

  @override
  String get subtitleFont => 'Font';

  @override
  String get subtitleFontDefault => 'Zadano';

  @override
  String get subtitleFontSerif => 'Serifni';

  @override
  String get subtitleFontMonospace => 'Fiksne širine';

  @override
  String get subtitleTextOpacity => 'Neprozirnost teksta';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Kodiranje';

  @override
  String get subtitleEncodingAuto => 'Automatski';

  @override
  String get subtitleEncodingCentralEuropean => 'Srednjoeuropsko';

  @override
  String get subtitleEncodingCyrillic => 'Ćirilično';

  @override
  String get subtitleEncodingWestern => 'Zapadnoeuropsko';

  @override
  String get subtitleEncodingGreek => 'Grčko';

  @override
  String get subtitleEncodingTurkish => 'Tursko';

  @override
  String get subtitleEncodingHebrew => 'Hebrejsko';

  @override
  String get subtitleEncodingArabic => 'Arapsko';

  @override
  String get subtitleEncodingBaltic => 'Baltičko';

  @override
  String get subtitleEncodingVietnamese => 'Vijetnamsko';

  @override
  String get stepperDecrease => 'Smanji';

  @override
  String get stepperIncrease => 'Povećaj';

  @override
  String get playerNowPlaying => 'Sada se reproducira';

  @override
  String get playerQualityFilterDropped =>
      'Nema izvora u željenoj kvaliteti, pa su navedeni svi.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seedera',
      few: '$count seedera',
      one: '$count seeder',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Datoteke';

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
  String get audioDelay => 'Odgoda zvuka';

  @override
  String get subtitleSearchTitleFallback =>
      'Ništa nije pronađeno po ID-ju ovog naslova. Prikazuju se rezultati po nazivu.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Nema titlova za ovu epizodu. Ovi su za cijelu sezonu, pa provjerite broj epizode u nazivu datoteke.';

  @override
  String get sourcesSearching => 'Pretraživanje scrapera…';

  @override
  String get sourcesEmptyFiltered => 'Nema izvora uz trenutačne filtre.';

  @override
  String get sourcesEmptyAllFailed =>
      'Svi scraperi nisu uspjeli. Provjerite vezu ili ih ažurirajte.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Nema pronađenih izvora. Scraperi s pogreškom: $failed od $total.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Nijedan vaš scraper nema ovaj naslov.';

  @override
  String get subtitleDefault => 'Zadani titlovi';

  @override
  String get subtitleDefaultAuto => 'Automatski';

  @override
  String get subtitleDefaultAutoDetail =>
      'Videozapis počinje s titlovima koje odabere izvor, po mogućnosti na vašem jeziku titlova ako ga izvor nudi.';

  @override
  String get subtitleDefaultOffDetail =>
      'Videozapis počinje bez titlova. I dalje ih možete uključiti u izborniku „Titlovi” u reproduktoru.';

  @override
  String get audioLanguage => 'Jezik zvuka';

  @override
  String get audioLanguageAuto => 'Automatski';

  @override
  String get audioLanguageAutoDetail =>
      'Videozapis počinje s audio zapisom koji odabere izvor.';

  @override
  String get networkBuffer => 'Mrežni međuspremnik';

  @override
  String playerGettingLinks(String plugin) {
    return 'Dohvaćanje izvora iz plagina $plugin…';
  }

  @override
  String get playerSourceChecking => 'Provjera…';

  @override
  String get playerSourceOpening => 'Otvaranje…';

  @override
  String get playerSourceNotChecked => 'Nije provjereno';

  @override
  String get playerReasonNoAnswer => 'nema odgovora s poveznice';

  @override
  String get playerSourceUnplayable => 'Ne radi';

  @override
  String get playerSourceCannotSeek => 'Bez premotavanja';

  @override
  String get playerSourceNotVideo => 'Nije videozapis';

  @override
  String get nuvioPlugins => 'Nuvio plagini';

  @override
  String get stremioAddons => 'Stremio dodaci';

  @override
  String get addonSourcesSearchTooltip => 'Pretraži izvore';

  @override
  String get addonSourcesCloseSearchTooltip => 'Zatvori pretraživanje';

  @override
  String get addonSourcesSearchHint => 'Dodatak, pružatelj, kvaliteta…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'CloudStream proširenja';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Instaliraj CloudStream (.cs3) proširenja i upravljaj njima';

  @override
  String get cloudStreamOn =>
      'Pružatelji iz instaliranih proširenja prikazuju se na početnoj stranici, u pretraživanju i na popisu pružatelja.';

  @override
  String get cloudStreamOff =>
      'Isključeno: CloudStream proširenja se ne učitavaju, a njihovi su pružatelji svugdje skriveni. Ništa se ne deinstalira.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dostupnih ažuriranja',
      few: '$count dostupna ažuriranja',
      one: '$count dostupno ažuriranje',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Ukloni';

  @override
  String cloudStreamProviders(String names) {
    return 'Pružatelji: $names';
  }

  @override
  String get cloudStreamUpdate => 'Ažuriraj';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Uklonjeno: $name';
  }

  @override
  String get clearanceVerify => 'Potvrdi';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Automatska provjera na $count web-mjesta…',
      few: 'Automatska provjera na $count web-mjesta…',
      one: 'Automatska provjera na $count web-mjestu…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count web-mjesta čeka vas',
      few: '$count web-mjesta čekaju vas',
      one: '$count web-mjesto čeka vas',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return 'potvrđeno: $count';
  }

  @override
  String checksChecking(int count) {
    return 'provjerava se: $count';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nije moguće provjeriti',
      few: '$count nije moguće provjeriti',
      one: '$count nije moguće provjeriti',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'Otvaranje provjere: $site…';
  }

  @override
  String get checksVerifyAll => 'Potvrdi sve';

  @override
  String get checksShow => 'Prikaži web-mjesta';

  @override
  String get checksHide => 'Sakrij web-mjesta';

  @override
  String get checkStateNeedsYou => 'Potrebna je kratka provjera';

  @override
  String get checkStateCleared => 'Potvrđeno';

  @override
  String get checkStateSearchingAgain => 'Potvrđeno · ponovno pretraživanje…';

  @override
  String get checkStateUnreachable => 'Web-mjesto nije dostupno';

  @override
  String get checkStateBlocked =>
      'Web-mjesto blokira pristup; pokušajte bez VPN-a';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Preusmjerava preglednik na $host; proširenje možda treba ažurirati';
  }

  @override
  String get checkStateStillNotCleared => 'Još nije potvrđeno';

  @override
  String get checkStateOutdated =>
      'Ažurirajte Android System WebView za provjeru na ovom web-mjestu';

  @override
  String get checkStateTooOld =>
      'Preglednik ovog uređaja prestar je za provjeru na ovom web-mjestu';

  @override
  String get checkStateIneffective =>
      'Provjera je prošla, ali ovo web-mjesto i dalje odbija aplikaciju SkyStream. Pokušajte ponovno za nekoliko minuta.';

  @override
  String get checkStateKeepsAsking =>
      'Ovo web-mjesto stalno traži provjeru. Pokušajte kasnije ili bez VPN-a.';

  @override
  String get checkUpdateWebView => 'Ažuriraj';

  @override
  String get checkAskAgain => 'Pitaj ponovno';

  @override
  String get checkQuietNote => 'Ne otvara se automatski';

  @override
  String checkMovedFrom(String site) {
    return 'ranije: $site';
  }

  @override
  String get checkCloudStreamExtension => 'CloudStream proširenje';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Automatska provjera na web-mjestu $site… $seconds s';
  }

  @override
  String checkLineNeedsYou(String site) {
    return 'Web-mjesto $site traži kratku provjeru';
  }

  @override
  String get extensionSheetCantShow =>
      'Ovaj se dio još ne može prikazati u aplikaciji SkyStream.';

  @override
  String get extensionSheetClose => 'Zatvori';

  @override
  String get extensionSheetForceClose => 'Prisilno zatvori';

  @override
  String get extensionSheetMore => 'Više';

  @override
  String extensionSheetError(String error) {
    return 'Pogreška proširenja: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Upišite ovdje';

  @override
  String get extensionCopied => 'Kopirano';

  @override
  String get extensionOpenLink => 'Otvori poveznicu';

  @override
  String get swipeAgainToBoost => 'Ponovno povucite prema gore za više od 100%';

  @override
  String get showStatusOngoing => 'U tijeku';

  @override
  String get showStatusCompleted => 'Završeno';

  @override
  String get comingSoon => 'Uskoro';

  @override
  String episodeAirsOn(String date) {
    return 'Emitira se $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Sezona $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Glumačka postava: $names';
  }

  @override
  String get actorRoleMain => 'Glavna';

  @override
  String get actorRoleSupporting => 'Sporedna';

  @override
  String get actorRoleBackground => 'Epizodna';

  @override
  String get playerQuality => 'Kvaliteta';

  @override
  String get playerQualityAuto => 'Automatski';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Automatski · $height';
  }

  @override
  String get networkBufferAuto => 'Automatski (preporučeno)';

  @override
  String get networkBufferAutoHint =>
      'Veličina se određuje za svaki videozapis prema njegovoj brzini prijenosa i memoriji ovog uređaja.';

  @override
  String get devQoeLog => 'QoE zapisnik';

  @override
  String get devQoeLogSubtitle =>
      'Zapisuje vremena reprodukcije u zapisnik aplikacije';

  @override
  String get playerGoLive => 'Idi na uživo';

  @override
  String playerBehindLive(String time) {
    return '$time iza prijenosa uživo';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Zaslon: $width × $height dp pri $ratio×';
  }

  @override
  String get windowMinimize => 'Minimiziraj';

  @override
  String get windowMaximize => 'Maksimiziraj';

  @override
  String get windowRestore => 'Vrati veličinu';

  @override
  String get windowStayOnTop => 'Uvijek na vrhu';

  @override
  String get menuWindow => 'Prozor';

  @override
  String get menuStayOnTop => 'Uvijek na vrhu';

  @override
  String get menuDisableStayOnTop => 'Isključi „Uvijek na vrhu”';

  @override
  String get migrationTitle => 'Ažuriranje knjižnice';

  @override
  String get migrationBody =>
      'Ovo se radi samo jednom nakon ažuriranja. Povijest, oznake, preuzimanja i postavke prenose se u novu verziju.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Korak $step od $steps';
  }

  @override
  String get migrationStalled =>
      'Ažuriranje knjižnice nije dovršeno posljednja dva puta.';

  @override
  String get storageNewerTitle =>
      'Ova je knjižnica iz novije verzije aplikacije SkyStream';

  @override
  String get storageNewerBody =>
      'Instalirajte najnoviji SkyStream da biste je otvorili. Na ovom uređaju ništa nije promijenjeno.';

  @override
  String get safeStartNotice =>
      'SkyStream je pokrenut bez proširenja nakon dva neuspjela pokretanja.';

  @override
  String get extensionsOffThisLaunch =>
      'Proširenja su ovaj put isključena jer se aplikacija nije ispravno pokrenula. Pri sljedećem pokretanju opet će se učitati.';

  @override
  String get checkForUpdates => 'Provjeri ažuriranja';

  @override
  String get addAddon => 'Dodaj dodatak';

  @override
  String get switchOn => 'Uključi';

  @override
  String get switchOff => 'Isključi';

  @override
  String get catalogLastCheckFailed =>
      'Posljednja provjera ažuriranja nije uspjela';

  @override
  String get catalogErrorNotARepository => 'Na toj adresi nema repozitorija';

  @override
  String get catalogErrorUnreachable => 'Nema odgovora';

  @override
  String get catalogErrorNeedsPerson =>
      'Web-mjesto traži provjeru: otvorite ga i potvrdite da niste robot';

  @override
  String get catalogErrorTooLarge => 'Preveliko za učitavanje';

  @override
  String get catalogErrorBadArchive =>
      'Preuzeta datoteka nije upotrebljiv plagin';

  @override
  String get catalogErrorIncompatible => 'Ne radi s ovom verzijom aplikacije';

  @override
  String get catalogErrorAlreadyAdded => 'Već je dodano';

  @override
  String get catalogErrorSystemOff => 'Najprije uključite CloudStream';

  @override
  String get catalogErrorNotListed => 'Repozitorij ga više ne navodi';

  @override
  String get catalogErrorNameClash => 'Dva scrapera imaju isti naziv datoteke';

  @override
  String get catalogErrorUnexpected => 'Nešto je pošlo po zlu';

  @override
  String get repositoryGeneric => 'Repozitorij';

  @override
  String get addonGeneric => 'Dodatak';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count novih repozitorija',
      few: '$count nova repozitorija',
      one: '$count novi repozitorij',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions =>
      'Dodajte proširenja da biste ih pretraživali';

  @override
  String get searchSectionLoadFailed => 'Učitavanje nije uspjelo';

  @override
  String get extensionFailedTimeout => 'Odgovor nije stigao na vrijeme';

  @override
  String get extensionFailedCheck => 'Web-mjesto traži provjeru';

  @override
  String get extensionFailedOffline => 'Veza nije uspostavljena';

  @override
  String get extensionCutShort => 'Zaustavljeno prije odgovora';

  @override
  String get titleMissing =>
      'Proširenje za ovaj naslov nije instalirano ili je isključeno';

  @override
  String get titleExtensionFailed =>
      'Proširenje za ovaj naslov nije se učitalo';

  @override
  String get titleWaiting => 'Čeka se učitavanje proširenja';

  @override
  String get titleNotDescribed => 'Nijedan dodatak nema podatke o ovom naslovu';

  @override
  String get noStreamsFound => 'Nema pronađenih izvora';

  @override
  String get checkingDebrid => 'Provjera debrida…';

  @override
  String get titleNeedsTmdbKey => 'Za ovaj je naslov potreban TMDB ključ';

  @override
  String get titleTmdbKeyRefused => 'TMDB je odbio ključ';

  @override
  String get titleNoDetails => 'Nema podataka o ovom naslovu';

  @override
  String get titleNotLinked =>
      'Ovaj anime nije povezan s TMDB-om, pa nije moguće pronaći izvore';

  @override
  String get gridEmpty => 'Ovdje nema ničega za prikaz';

  @override
  String get gridLoadFailed => 'Učitavanje ovog popisa nije uspjelo';

  @override
  String get gridMoreFailed => 'Ostatak nije učitan';

  @override
  String get gridUnavailable => 'Ovaj popis nije dostupan';

  @override
  String get chooseProvider => 'Odaberi pružatelja';

  @override
  String get homeFirstRunTitle => 'Dodajte pružatelja za početak gledanja';

  @override
  String get homeFirstRunBody =>
      'SkyStream dolazi bez sadržaja. Donose ga pružatelji iz repozitorija koje dodate.';

  @override
  String get homeStepAddRepository => 'Dodajte repozitorij';

  @override
  String get homeStepInstallProvider => 'Instalirajte pružatelja';

  @override
  String get homeSelectBody =>
      'Odaberite pružatelja za početnu stranicu ili ga instalirajte u odjeljku „Proširenja”.';

  @override
  String get homeNothingTitle => 'Početna je prazna';

  @override
  String get homeNothingBody =>
      'Ovdje se ne prikazuje nijedan pružatelj. Odaberite ga ili pronađite nešto na kartici „Istraži”.';

  @override
  String get exploreTitles => 'Istraži naslove';

  @override
  String homeUnavailableTitle(String provider) {
    return 'Pružatelj $provider nije dostupan';
  }

  @override
  String get homeUnavailableBody =>
      'Možda je uklonjen ili isključen ili se nije učitao. Na početnoj stranici ostaje odabran.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Učitavanje nije uspjelo: $provider';
  }

  @override
  String get youreOffline => 'Niste na mreži';

  @override
  String get wifiSignInTitle => 'Ova Wi-Fi mreža traži prijavu';

  @override
  String get wifiSignInBody => 'Ništa se neće učitati dok se ne prijavite.';

  @override
  String get wifiSignInOpen => 'Prijavi se na Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'Stranica za prijavu nije se otvorila. Otvorite postavke Wi-Fi mreže na uređaju.';

  @override
  String homeProviderEmpty(String provider) {
    return 'Pružatelj $provider nema ništa za prikaz';
  }

  @override
  String get homeOfflineSaved => 'Izvan mreže · prikazuju se prijašnji naslovi';

  @override
  String get homeUpdateFailedSaved =>
      'Ažuriranje nije uspjelo · prijašnji naslovi';

  @override
  String get homeOneProviderAtATime =>
      'Početna istodobno prikazuje samo jednog pružatelja';

  @override
  String get homeShowNothing => 'Ne prikazuj ništa na početnoj';

  @override
  String get searchProviders => 'Pretraži pružatelje';

  @override
  String get addToBookmarks => 'Dodaj u oznake';

  @override
  String get removeFromBookmarks => 'Ukloni iz oznaka';

  @override
  String get bookmarkAddFailed => 'Dodavanje u oznake nije uspjelo';

  @override
  String get moreOptions => 'Više opcija';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number od $count';
  }

  @override
  String get homePauseSlideshow => 'Pauziraj izmjenu naslova';

  @override
  String get homePlaySlideshow => 'Pokreni izmjenu naslova';

  @override
  String get homeMoreInfo => 'Više informacija';

  @override
  String get viewDetailsAction => 'Vidi detalje';

  @override
  String get clearWatchHistoryTitle => 'Očistiti povijest gledanja?';

  @override
  String get clearWatchHistoryBody =>
      'Time se iz povijesti i odjeljka „Nastavi gledati” uklanja sve što ste gledali. Oznake i preuzimanja ostaju.';

  @override
  String homeMinutesLeft(int minutes) {
    return 'još $minutes min';
  }

  @override
  String get homeLiveChannel => 'Kanal uživo';

  @override
  String get removeFromHistoryAction => 'Ukloni iz povijesti';

  @override
  String get removeFromTraktAction => 'Ukloni s Trakta';

  @override
  String get syncedFromTrakt => 'Sinkronizirano s Traktom';

  @override
  String removeFromTraktTitle(String title) {
    return 'Ukloniti „$title” s Trakta?';
  }

  @override
  String get removeFromTraktBody =>
      'Time se napredak ovog naslova uklanja s vašeg računa na Traktu, na svim uređajima koji se s njim sinkroniziraju. Povijest na ovom uređaju ostaje.';

  @override
  String get syncedRemoveFailed => 'Uklanjanje s Trakta nije uspjelo';

  @override
  String searchResultsFor(String query) {
    return 'Rezultati za „$query”';
  }

  @override
  String get searchScopeAll => 'Svi pružatelji';

  @override
  String searchOnlyProvider(String provider) {
    return 'Samo $provider';
  }

  @override
  String get searchClearQuery => 'Očisti pretraživanje';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· ništa';

  @override
  String get searchChipFailed => 'neuspjelo';

  @override
  String get searchChipFailedRetry => 'neuspjelo · Pokušaj ponovno';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Pokušaj ponovno';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rezultata',
      few: '$count rezultata',
      one: '$count rezultat',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, pretraživanje u tijeku';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, ništa nije pronađeno';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, pretraživanje nije uspjelo';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, pretraživanje nije uspjelo. Pokušaj ponovno';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rezultata',
      few: '$count rezultata',
      one: '$count rezultat',
    );
    return '$provider, zasad $_temp0. Pokušaj ponovno';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rezultata',
      few: '$count rezultata',
      one: '$count rezultat',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'Uživo';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Pretražite svoje pružatelje';

  @override
  String searchNoResultsFor(String query) {
    return 'Nema rezultata za „$query”';
  }

  @override
  String get searchAllProviders => 'Pretraži sve pružatelje';

  @override
  String get searchFailedTitle => 'Pretraživanje nije uspjelo';

  @override
  String get searchSuggestions => 'Prijedlozi';

  @override
  String get searchClearRecents => 'Očisti';

  @override
  String get searchClearRecentsTitle => 'Očistiti nedavna pretraživanja?';

  @override
  String get searchClearRecentsBody =>
      'Očistit će se ovdje i u pretraživanju na kartici „Istraži”.';

  @override
  String searchFillSuggestion(String title) {
    return 'Stavi „$title” u polje za pretraživanje';
  }

  @override
  String get clearRecentSearches => 'Očisti nedavna pretraživanja';

  @override
  String get searchBackClears => 'Tipka Natrag čisti pretraživanje';

  @override
  String get letterGridSpace => 'Razmak';

  @override
  String get letterGridBackspace => 'Izbriši znak';

  @override
  String get letterGridKeyboard => 'Tipkovnica sustava';

  @override
  String get exploreFilters => 'Filtri';

  @override
  String exploreFiltersActive(int count) {
    return 'Filtri, aktivno: $count';
  }

  @override
  String get exploreGenre => 'Žanr';

  @override
  String get exploreYear => 'Godina';

  @override
  String get exploreRating => 'Ocjena';

  @override
  String get exploreTitleLanguage => 'Jezik naslova';

  @override
  String get exploreAnyGenre => 'Bilo koji žanr';

  @override
  String get exploreAnyYear => 'Bilo koja godina';

  @override
  String get exploreAnyRating => 'Bilo koja ocjena';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ zvjezdica';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Jezik: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Jezik naslova: $language';
  }

  @override
  String get exploreClear => 'Očisti';

  @override
  String get exploreDone => 'Gotovo';

  @override
  String get exploreRemoveFilter => 'Ukloni filtar';

  @override
  String get exploreTitleRomaji => 'Romaji';

  @override
  String get exploreTitleNative => 'Izvorno';

  @override
  String get exploreTrendingTvShows => 'Serije u trendu';

  @override
  String get exploreAiringToday => 'Danas se emitira';

  @override
  String get exploreAnimeTrending => 'Trenutačno u trendu';

  @override
  String get exploreAnimeAiredRecently => 'Novo u emitiranju';

  @override
  String get exploreAnimeTopSeason => 'Najbolje ove sezone';

  @override
  String get exploreAnimeBestLastSeason => 'Najbolje prošle sezone';

  @override
  String get exploreNeedsTmdbKey => 'Za „Istraži” je potreban TMDB ključ';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Filmovi i serije dolaze s TMDB-a. Anime i Stremio ne trebaju ključ.';

  @override
  String get exploreRowFailed => 'Učitavanje ovog odjeljka nije uspjelo';

  @override
  String get exploreLoadFailed => 'Učitavanje kartice „Istraži” nije uspjelo';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'TMDB ne odgovara, pa nije moguće pronaći izvore';

  @override
  String get sourcesCached => 'U predmemoriji';

  @override
  String get sourcesOpensApp => 'Druga aplikacija';

  @override
  String get libraryHistory => 'Povijest';

  @override
  String get libraryNoDownloadsHint =>
      'Filmovi i epizode koje preuzmete reproduciraju se ovdje, čak i izvan mreže.';

  @override
  String get libraryNoBookmarks => 'Još nema oznaka';

  @override
  String get libraryNoBookmarksHint =>
      'Dodajte naslov u oznake na njegovoj stranici i pojavit će se ovdje.';

  @override
  String get libraryNoHistory => 'Ovdje još nema ničega';

  @override
  String get libraryNoHistoryHint => 'Ovdje se pojavljuje ono što gledate.';

  @override
  String get libraryDownloadsFailed => 'Učitavanje preuzimanja nije uspjelo';

  @override
  String get libraryBookmarksFailed => 'Učitavanje oznaka nije uspjelo';

  @override
  String get libraryHistoryFailed => 'Učitavanje povijesti nije uspjelo';

  @override
  String get bookmark => 'Oznaka';

  @override
  String get settingsFullScreenLine =>
      'Aplikacija ispunjava zaslon, a reproduktor koristi izgled za TV, za računalo priključeno na televizor.';

  @override
  String get settingsGeneralLine => 'Jezik, početna kartica, povijest gledanja';

  @override
  String get settingsSystemDefault => 'Zadano u sustavu';

  @override
  String get settingsWatchHistoryOn => 'Omogućuje „Nastavi gledati”';

  @override
  String get searchChipSiteCheck => 'čeka provjeru';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, čeka se provjera na web-mjestu';
  }

  @override
  String get searchCheckStateChecking => 'Automatska provjera…';

  @override
  String get searchCheckStateOpening => 'Otvaranje provjere…';

  @override
  String get sourcesOpen => 'Otvori';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host blokira ovu vezu; pokušajte bez VPN-a';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host javlja pogrešku $status';
  }

  @override
  String get extensionNotHandled => 'Ne podržava ovu vrstu naslova';

  @override
  String sourcesOfSystem(String system) {
    return 'Izvori: $system';
  }

  @override
  String get sourcesAsking => 'Traženje izvora u dodacima…';

  @override
  String get sourcesSearchingLinks => 'Traženje izvora…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links izvora',
      few: '$links izvora',
      one: '$links izvor',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons dodataka',
      few: '$addons dodatka',
      one: '$addons dodatka',
    );
    return '$_temp0 iz $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count izvora pronađeno',
      few: '$count izvora pronađena',
      one: '$count izvor pronađen',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count izvora',
      few: '$count izvora',
      one: '$count izvor',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count izvora',
      few: '$count izvora',
      one: '$count izvor',
    );
    return '$_temp0, nedostupno: $unavailable';
  }

  @override
  String sourcesWorking(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count radi',
      few: '$count rade',
      one: '$count radi',
    );
    return '$_temp0';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      working,
      locale: localeName,
      other: '$working radi',
      few: '$working rade',
      one: '$working radi',
    );
    return '$_temp0, nedostupno: $unavailable';
  }

  @override
  String sourcesUnavailable(int count) {
    return 'Nedostupno: $count';
  }

  @override
  String get sourcesTopPick => 'Najbolji izbor';

  @override
  String sourcesReady(int count) {
    return 'Spremno za reprodukciju ($count)';
  }

  @override
  String get sourcesTested => 'Testirano';

  @override
  String get sourcesDirect => 'Izravno';

  @override
  String get sourcesNoneForTitle => 'Nema izvora za ovaj naslov';

  @override
  String get sourcesWaiting => 'Čekanje…';

  @override
  String sourcesBlocked(int status) {
    return 'Blokirano ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Nije pronađeno ($status)';
  }

  @override
  String get sourcesUnreachable => 'Nedostupno';

  @override
  String get sourcesTimedOut => 'Isteklo vrijeme';

  @override
  String get sourcesClearFilters => 'Očisti filtre';

  @override
  String get sourcesEmptyNoneOn =>
      'Nije uključen nijedan dodatak ni scraper koji pronalazi izvore. Dodajte ga u odjeljku „Proširenja”.';

  @override
  String get sourcesEmptyNoId =>
      'Ovaj naslov nema TMDB ni IMDb ID, pa nije moguće pronaći izvore';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Nijedan vaš dodatak nema izvore za ovu vrstu naslova.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Nijedan vaš scraper nema izvore za ovu vrstu naslova.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Nijedan vaš dodatak ni scraper nema izvore za ovu vrstu naslova.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Nijedan dodatak nije pronašao izvore za ovaj naslov.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Nijedan dodatak ni scraper nije pronašao izvore za ovaj naslov.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Nijedan dodatak nije uspio. Provjerite vezu ili ažurirajte dodatke.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Nijedan dodatak ni scraper nije uspio. Provjerite vezu ili ažurirajte proširenja.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'Nema pronađenih izvora. Dodaci s pogreškom: $failed od $total.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'Nema pronađenih izvora. Dodaci i scraperi s pogreškom: $failed od $total.';
  }

  @override
  String get bookmarkRemoved => 'Uklonjeno iz oznaka';

  @override
  String get libraryUndo => 'Poništi';

  @override
  String get libraryCantOpen => 'Ovaj se naslov ne može otvoriti odavde.';

  @override
  String get libraryRemoveFailed =>
      'Uklanjanje nije uspjelo. Pokušajte ponovno.';

  @override
  String get libraryStillLoading =>
      'Proširenja se još učitavaju. Pokušajte ponovno za koji trenutak.';

  @override
  String get historyTitle => 'Povijest gledanja';

  @override
  String get historyOff =>
      'Povijest gledanja je isključena, pa se ne dodaje ništa novo.';

  @override
  String get libraryDownloadQueue => 'Red preuzimanja';

  @override
  String get libraryInProgress => 'U tijeku';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'preuzima se: $countString';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'na čekanju: $countString';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'čeka nastavak: $countString';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'pauzirano: $countString';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'neuspjelo: $countString';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'dovršeno: $countString';
  }

  @override
  String get libraryStatusQueued => 'Na čekanju';

  @override
  String get libraryStatusStarting => 'Pokreće se';

  @override
  String get libraryStatusWaiting => 'Čeka nastavak';

  @override
  String get libraryReasonNoSpace => 'Nema dovoljno prostora';

  @override
  String get libraryReasonConnection => 'Veza je prekinuta';

  @override
  String get libraryReasonNoAccess => 'Nema pristupa mapi';

  @override
  String get libraryReasonLink => 'Poveznica više ne radi';

  @override
  String get libraryReasonNoLink => 'Izvor nije pronađen';

  @override
  String get libraryFindsLink => 'Traži se nova poveznica';

  @override
  String get libraryReasonUnsupported => 'Ova se vrsta ne može spremiti';

  @override
  String get libraryFileGone =>
      'Datoteka nije pronađena. Premještena je ili izbrisana.';

  @override
  String get libraryFileOutOfReach =>
      'Mapa nije dostupna. Je li priključena kartica ili disk?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Prikaži epizode';

  @override
  String get libraryHideEpisodes => 'Sakrij epizode';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / oko $total';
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
    return 'Oko $size';
  }

  @override
  String get settingsGroupPreferences => 'Preferencije';

  @override
  String get settingsGroupApp => 'Aplikacija';

  @override
  String get settingsSkystreamLine => 'Repozitoriji i njihova proširenja';

  @override
  String get settingsNuvioLine => 'Scraperi koji pronalaze izvore';

  @override
  String get settingsStremioLine => 'Katalozi, izvori i titlovi';

  @override
  String get settingsAppLine => 'Opcije za razvijatelje';

  @override
  String get settingsAboutLine => 'Razvijatelj, zajednica, verzija';

  @override
  String get settingsNotSaved =>
      'Spremanje nije uspjelo. Vrijedi dok ne zatvorite aplikaciju.';

  @override
  String get settingsSkystream => 'SkyStream pružatelji';

  @override
  String get settingsApp => 'Podaci i razvoj';

  @override
  String sourceNumber(int number) {
    return 'Izvor $number';
  }

  @override
  String get librarySelect => 'Odaberi';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Odabrano: $countString';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Odabrano: $selectedString od $countString';
  }

  @override
  String get librarySelectAll => 'Odaberi sve';

  @override
  String get libraryDeselectAll => 'Poništi odabir svih';

  @override
  String get libraryCancelSelection => 'Odustani od odabira';

  @override
  String get librarySelectDone => 'Gotovo';

  @override
  String get libraryDeleteSelected => 'Izbriši odabrano';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Izbriši $countString';
  }

  @override
  String get libraryDeleteOne => 'Izbrisati ovo preuzimanje?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Izbrisati $countString epizoda?',
      few: 'Izbrisati $countString epizode?',
      one: 'Izbrisati $countString epizodu?',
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
      other: 'Izbrisati $countString preuzimanja?',
      few: 'Izbrisati $countString preuzimanja?',
      one: 'Izbrisati $countString preuzimanje?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return 'S ovog će se uređaja izbrisati: $name.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Izbrisat će se s ovog uređaja.',
      few: 'Izbrisat će se s ovog uređaja.',
      one: 'Izbrisat će se s ovog uređaja.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Time se oslobađa $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'Izbrisat će se već preuzeti dio: $name.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Izbrisat će se već preuzeti dijelovi.',
      few: 'Izbrisat će se već preuzeti dijelovi.',
      one: 'Izbrisat će se već preuzeti dio.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Ukloniti s popisa?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count datoteka više ne postoji.',
      few: '$count datoteke više ne postoje.',
      one: '$count datoteka više ne postoji.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count datoteka sada nije dostupno, pa ostaje gdje jest.',
      few: '$count datoteke sada nisu dostupne, pa ostaju gdje jesu.',
      one: '$count datoteka sada nije dostupna, pa ostaje gdje jest.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Brisanje nije uspjelo: $name';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Brisanje nije uspjelo za $count preuzimanja',
      few: 'Brisanje nije uspjelo za $count preuzimanja',
      one: 'Brisanje nije uspjelo za $count preuzimanje',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count datoteka ostaje gdje jest. Ukloniti samo s popisa?',
      few: '$count datoteke ostaju gdje jesu. Ukloniti samo s popisa?',
      one: '$count datoteka ostaje gdje jest. Ukloniti samo s popisa?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Zadrži';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count preuzimanja ostaje na popisu. Mape sada nisu dostupne.',
      few: '$count preuzimanja ostaju na popisu. Mape sada nisu dostupne.',
      one: '$count preuzimanje ostaje na popisu. Mapa sada nije dostupna.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count preuzimanja nije izbrisano i ostaje na popisu.',
      few: '$count preuzimanja nisu izbrisana i ostaju na popisu.',
      one: '$count preuzimanje nije izbrisano i ostaje na popisu.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'To se još ne može ukloniti. Pokušajte ponovno za koji trenutak.';

  @override
  String get libraryDeleted => 'Izbrisano';

  @override
  String get libraryCancelDownload => 'Prekini preuzimanje';

  @override
  String get libraryCancelQuestion => 'Prekinuti ovo preuzimanje?';

  @override
  String libraryCancelBody(String size) {
    return 'Izbrisat će se već preuzeti dio ($size).';
  }

  @override
  String get libraryDownloadFailed => 'Preuzimanje nije uspjelo';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nije moguće pokrenuti $count preuzimanja. Pokušajte ponovno.',
      few: 'Nije moguće pokrenuti $count preuzimanja. Pokušajte ponovno.',
      one: 'Nije moguće pokrenuti $count preuzimanje. Pokušajte ponovno.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'Počinje kad drugo preuzimanje završi.';

  @override
  String get libraryWaits => 'Nastavlja se automatski.';

  @override
  String get libraryWaitsNetwork => 'Nema veze. Nastavlja se automatski.';

  @override
  String get libraryWaitsBusy =>
      'Web-mjesto je zauzeto. Nastavlja se automatski.';

  @override
  String get libraryOnlyWhileOpen =>
      'Preuzima se samo dok je SkyStream otvoren.';

  @override
  String get libraryReasonTooLarge =>
      'Ovaj disk ne prima datoteke veće od 4 GB';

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
    return '$hours h $minutes min';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes min';
  }

  @override
  String get libraryTimeSoon => 'manje od minute';

  @override
  String get libraryPauseAll => 'Pauziraj sve';

  @override
  String get libraryResumeAll => 'Nastavi sve';

  @override
  String get libraryDownloadAgain => 'Preuzmi ponovno';

  @override
  String get libraryWaitingNetwork => 'Nema veze';

  @override
  String get libraryWaitingBusy => 'Web-mjesto je zauzeto';

  @override
  String libraryTimeLeft(String time) {
    return 'Preostalo: $time';
  }

  @override
  String get playerReasonUnsupported =>
      'ova se vrsta izvora ne reproducira na ovom uređaju';

  @override
  String get homePreviousSlide => 'Prethodni naslov';

  @override
  String get homeNextSlide => 'Sljedeći naslov';

  @override
  String get bookmarkAdded => 'Dodano u oznake';

  @override
  String syncedRemoved(String title) {
    return 'Uklonjeno s Trakta: $title';
  }

  @override
  String get exploreSource => 'Izvor sadržaja';

  @override
  String get exploreSourceMovies => 'Filmovi i serije';

  @override
  String get exploreSourceMoviesFrom => 'Filmovi i serije s TMDB-a';

  @override
  String get exploreSourceAnimeFrom => 'Anime s AniLista';

  @override
  String exploreSourceNamed(String source) {
    return 'Izvor sadržaja: $source';
  }

  @override
  String get exploreFilterOn => 'filtar uključen';

  @override
  String get searchProvidersNone => 'Nema takvog pružatelja';

  @override
  String get homeRefresh => 'Osvježi';

  @override
  String get exploreHeroFailed => 'Učitavanje ovih naslova nije uspjelo';

  @override
  String get exploreNothingMatches => 'Nema naslova uz ove filtre';

  @override
  String get exploreNothingHere => 'Ovdje trenutačno nema ničega';

  @override
  String get settingsGroupAccounts => 'Računi i mreža';

  @override
  String get settingsLinkElsewhere =>
      'Otvorite ovu adresu na telefonu ili računalu';

  @override
  String get settingsLinkNotOpened => 'Otvaranje ove adrese nije uspjelo';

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
    return 'Epizode $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Ocjena: $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minuta',
      few: '$count minute',
      one: '$count minuta',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'još $count minuta',
      few: 'još $count minute',
      one: 'još $count minuta',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return 'Reproduktor $player nije instaliran, pa je korišten ugrađeni reproduktor.';
  }

  @override
  String titlePlayerFailed(String player) {
    return 'Reproduktor $player ovo nije mogao otvoriti, pa je korišten ugrađeni reproduktor.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return 'Reproduktor $player ovo možda neće moći reproducirati.';
  }

  @override
  String get sourcesRefresh => 'Osvježi';

  @override
  String get sourcesDetails => 'Detalji';

  @override
  String get sourcesDetailsHide => 'Sakrij';

  @override
  String sourcesStatusAddons(int count) {
    return 'Stanje dodataka · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Nuvio scraperi · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Dodaci i scraperi · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'Isprobani ID-jevi: $ids';
  }

  @override
  String get sourcesCopy => 'Kopiraj';

  @override
  String get sourcesCopied => 'Dijagnostika kopirana';

  @override
  String get sourcesWhy => 'Zašto?';

  @override
  String get sourcesNoLink => 'Ovaj izvor nema upotrebljivu poveznicu.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Otvaranje nije uspjelo: $name.';
  }

  @override
  String get seasonSpecials => 'Specijali';

  @override
  String get libraryNoticeRunning => 'Preuzimanje';

  @override
  String get libraryNoticeFinished => 'Preuzeto';

  @override
  String get libraryNoticeStopped =>
      'Zaustavljeno. Otvorite SkyStream za nastavak.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Zajednička projekcija';

  @override
  String get partyStart => 'Pokreni zajedničku projekciju';

  @override
  String get partyAbout =>
      'Svatko reproducira film iz svojih proširenja. Zajednički su vam mjesto u filmu, pauza i chat.';

  @override
  String get partyCode => 'Kod za pridruživanje';

  @override
  String get partyShare => 'Podijeli';

  @override
  String partyInvitation(String title, String code) {
    return 'Gledaj „$title” sa mnom u aplikaciji SkyStream. Otvori Postavke, odaberi „Pridruži se pomoću koda” i upiši $code.';
  }

  @override
  String get partyHere => 'Sada ovdje';

  @override
  String get partyInvite => 'Pozovi';

  @override
  String get partyChat => 'Chat';

  @override
  String partyYou(String name) {
    return '$name (vi)';
  }

  @override
  String get partyGuest => 'Gost';

  @override
  String get partyHost => 'Domaćin';

  @override
  String get partyReady => 'Spremno';

  @override
  String get partyLooking => 'Traženje izvora';

  @override
  String get partyNoSource => 'Izvor nije pronađen';

  @override
  String get partyAway => 'Nakratko nije ovdje';

  @override
  String get partyTogether => 'Pokreni zajedno';

  @override
  String get partyHostStarts => 'Film pokreće domaćin.';

  @override
  String get partyComeBack => 'Natrag na film';

  @override
  String get partyMissing =>
      'Nema ga ni u jednom vašem proširenju. Odaberite izvor ručno i film će se pokrenuti na istom mjestu kao kod ostalih.';

  @override
  String get partyByHand =>
      'Odaberite izvor i film će se pokrenuti na istom mjestu kao kod ostalih.';

  @override
  String get partyEveryone => 'Svatko može pauzirati';

  @override
  String get partyLeave => 'Napusti projekciju';

  @override
  String get partyName => 'Vaše ime';

  @override
  String get partyJoin => 'Pridruži se pomoću koda';

  @override
  String get partyJoinLine =>
      'Gledajte zajedno s nekim tko vodi zajedničku projekciju';

  @override
  String get partyJoinNow => 'Pridruži se';

  @override
  String get partyCodeWrong => 'Kod ima osam znakova: slova i brojke.';

  @override
  String get partyConnecting => 'Povezivanje…';

  @override
  String get partyAgain => 'Ponovno povezivanje…';

  @override
  String get partyNotThere =>
      'Nema projekcije s tim kodom. Možda je već završila.';

  @override
  String get partyFull => 'Na ovoj projekciji više nema mjesta.';

  @override
  String get partyTooMany =>
      'Previše pokušaja. Pokušajte ponovno za sat vremena.';

  @override
  String get partyClosed =>
      'Zajedničke projekcije trenutačno nisu dostupne. Pokušajte ponovno kasnije.';

  @override
  String get partyOffline =>
      'Povezivanje s projekcijom nije moguće. Provjerite vezu.';

  @override
  String get partyOver => 'Projekcija je završila.';

  @override
  String get partyMessage => 'Poruka';

  @override
  String get partySend => 'Pošalji';

  @override
  String get partyNoMessages => 'Još nema poruka';

  @override
  String partyPaused(String name) {
    return 'Pauzirano za sve: $name';
  }

  @override
  String get partyYouPaused => 'Pauzirano za sve: vi';

  @override
  String partyWaitingFor(String name) {
    return 'Čekamo: $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Čekamo $count osoba',
      few: 'Čekamo $count osobe',
      one: 'Čekamo $count osobu',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ovdje je $count osoba',
      few: 'Ovdje su $count osobe',
      one: 'Ovdje je $count osoba',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Samo domaćin može pauzirati';

  @override
  String get partyOnlyHostJumps => 'Samo domaćin može premotavati film';

  @override
  String get partyOnlyHostPicks => 'Samo domaćin može birati što se gleda';

  @override
  String get partyGoesOn => 'I dalje sudjelujete u zajedničkoj projekciji.';

  @override
  String partySwitch(String title) {
    return 'Prebaci na „$title”';
  }

  @override
  String get partyNoSwitch => 'Trenutačno nije moguće odabrati drugi film.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Opcije, titlovi: $track';
  }

  @override
  String get playerSeekBar => 'Traka za premotavanje';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sati',
      few: '$count sata',
      one: '$count sat',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minuta',
      few: '$count minute',
      one: '$count minuta',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sekundi',
      few: '$count sekunde',
      one: '$count sekunda',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time, ukupno: $length';
  }

  @override
  String get playerShowControls => 'Prikaži kontrole';

  @override
  String get playerNextEpisode => 'Sljedeća epizoda';

  @override
  String playerNextEpisodeIn(int count) {
    return 'Slijedi za $count s';
  }

  @override
  String playerNextStartsAfter(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Počinje automatski za $count sekundi',
      few: 'Počinje automatski za $count sekunde',
      one: 'Počinje automatski za $count sekundu',
    );
    return '$_temp0';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Preskače $count filler epizoda',
      few: 'Preskače $count filler epizode',
      one: 'Preskače $count filler epizodu',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Spremanje nije uspjelo.';

  @override
  String get settingsPlayerLine => 'Geste, reprodukcija, kvaliteta, gumbi';

  @override
  String get settingsPlayerGestures => 'Geste dodirom';

  @override
  String get settingsPlayerPlayback => 'Reprodukcija';

  @override
  String get settingsPlayerControls => 'Kontrole';

  @override
  String get settingsMaximumVolume => 'Najveća glasnoća';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · glasnije od izvornika';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · bez pojačanja';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Iznad 100% reproduktor čini zvuk glasnijim nego što je snimljen. Tihi filmovi postaju glasniji, a glasni mogu zvučati izobličeno.';

  @override
  String get settingsQualityFilter => 'Filtriranje po kvaliteti';

  @override
  String get settingsQualityFilterAll => 'Prikaži sve (samo poredaj)';

  @override
  String get settingsQualityFilterAllLine =>
      'Izvori se slažu prema željenoj kvaliteti, ali nijedan se ne skriva.';

  @override
  String get settingsQualityFilterHideBelow =>
      'Sakrij izvore ispod željene kvalitete';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Prikazuju se samo izvori željene ili više kvalitete. Ako takvih nema, prikazuju se svi.';

  @override
  String get settingsQualityFilterHideAbove =>
      'Sakrij izvore iznad željene kvalitete';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Prikazuju se samo izvori željene ili niže kvalitete (štednja podataka). Ako takvih nema, prikazuju se svi.';

  @override
  String get settingsQualityFilterNote =>
      'Granicu za ovaj filtar određuje željena kvaliteta (Wi-Fi ili mobilna mreža).';

  @override
  String get settingsSubtitlesLine => 'Zadani titlovi, veličina, boja, položaj';

  @override
  String get settingsSubtitlesAppearance => 'Izgled';

  @override
  String get settingsSubtitlesPreview => 'Pregled titlova';

  @override
  String get settingsNetworkLine => 'DNS preko HTTPS-a, GitHub proxy';

  @override
  String get settingsDnsLine =>
      'Adrese web-mjesta dohvaćaju se šifriranom vezom, u cijeloj aplikaciji i njezinim proširenjima.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · ne odgovara, pa se koristi DNS uređaja';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Unesite adresu koja počinje s https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host ne odgovara.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host odgovara, ali ne kao poslužitelj za DNS preko HTTPS-a.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host odbija odgovoriti ovoj aplikaciji.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · blokira oglase';
  }

  @override
  String get settingsSaveAnyway => 'Ipak spremi';

  @override
  String get libraryFolder => 'Mjesto za preuzimanja';

  @override
  String get libraryFolderUsual => 'Mapa Preuzimanja na ovom uređaju';

  @override
  String get libraryFolderOther => 'Druga mapa';

  @override
  String get libraryFolderOtherHint => 'Na kartici, disku ili drugdje';

  @override
  String get libraryFolderNote =>
      'Videozapisi se ondje spremaju u mapu Skystream. Ono što je već preuzeto ostaje gdje jest.';

  @override
  String get libraryFolderTrying =>
      'Provjera može li aplikacija ondje spremati…';

  @override
  String get libraryFolderFull => 'U toj mapi više nema mjesta.';

  @override
  String get libraryFolderNotAllowed =>
      'Aplikacija ondje ne smije spremati. To možete promijeniti u postavkama uređaja.';

  @override
  String get libraryFolderUnwritable =>
      'Aplikacija ne može spremati u tu mapu. Odaberite drugu.';

  @override
  String get libraryFolderGone =>
      'Ta mapa nije dostupna. Je li disk ili kartica još u uređaju?';

  @override
  String get libraryFolderNoWindow =>
      'Na ovom uređaju nije moguće odabrati mapu.';

  @override
  String get libraryParallel => 'Istodobna preuzimanja';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count odjednom',
      few: '$count odjednom',
      one: '$count odjednom',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Veze po preuzimanju';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count veza',
      few: '$count veze',
      one: '$count veza',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Više veza može ubrzati preuzimanje. Neka web-mjesta dopuštaju samo jednu.';

  @override
  String get searchMoviesAndShows => 'Filmovi i serije';

  @override
  String searchIn(String what) {
    return 'Pretraživanje: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pružatelja',
      few: '$count pružatelja',
      one: '$count pružatelj',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count odgovorilo',
      few: '$count odgovorila',
      one: '$count odgovorio',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'pretraživanje dovršeno',
      few: 'pretraživanje dovršeno',
      one: 'pretraživanje dovršeno',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nije uspjelo',
      few: '$count nisu uspjela',
      one: '$count nije uspio',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count čeka provjeru',
      few: '$count čekaju provjeru',
      one: '$count čeka provjeru',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Pretraživanje…';

  @override
  String get searchOneSiteCheck => 'Čeka se provjera na web-mjestu';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zasad $count rezultata',
      few: 'Zasad $count rezultata',
      one: 'Zasad $count rezultat',
    );
    return '$_temp0';
  }

  @override
  String get gridAddonGone =>
      'Ovaj je dodatak isključen ili više nije instaliran';

  @override
  String get gridManageAddons => 'Upravljaj dodacima';

  @override
  String get exploreSourceStremioFrom => 'Katalozi iz vaših dodataka';

  @override
  String get exploreStremio => 'Istraži Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dodataka',
      few: '$count dodatka',
      one: '$count dodatak',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count kataloga',
      few: '$count kataloga',
      one: '$count katalog',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Nijedan vaš dodatak još nema izvore. Za reprodukciju instalirajte neki koji ih ima.';

  @override
  String get exploreNoAddons => 'Još nema dodataka';

  @override
  String get exploreNoAddonsHint =>
      'Instalirajte dodatak Cinemeta za kataloge, a zatim neki koji ima izvore.';

  @override
  String get exploreNoCatalogs => 'Nema kataloga za pregledavanje';

  @override
  String get exploreNoCatalogsHint =>
      'Nijedan ga vaš dodatak nema. Cinemeta ga ima.';

  @override
  String get exploreCatalogsEmpty => 'Vaši su katalozi trenutačno prazni';

  @override
  String get exploreSearchNone => 'Nema rezultata';

  @override
  String get exploreSearchNoneHint =>
      'Pokušajte s drugim naslovom ili provjerite pravopis.';

  @override
  String homeCheckRunning(String site) {
    return 'Automatska provjera na web-mjestu $site…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'Ovaj izvor ne podržava premotavanje. Reproducira se samo od početka.';

  @override
  String get playerMinuteMissing =>
      'U ovom videozapisu nedostaje dio od otprilike jedne minute.';

  @override
  String get playerSubtitlesNotLoaded =>
      'Učitavanje ovih titlova nije uspjelo.';

  @override
  String get playerAudioNotPlayable =>
      'Taj se audio zapis ne može reproducirati.';

  @override
  String get playerReasonUndecodable =>
      'ovaj uređaj ne može reproducirati ovaj format videozapisa';

  @override
  String get settingsDefaultPlayerNote =>
      'Drugi reproduktor mora već biti instaliran. Ono što u njemu gledate ne dodaje se u povijest.';

  @override
  String get settingsLinkQrCode => 'QR kod za ovu adresu';

  @override
  String get accountSubtitleServices => 'Usluge za titlove';

  @override
  String get accountBuiltIn => 'Ugrađeni pristup';

  @override
  String get accountOwnKey => 'Vlastiti API ključ';

  @override
  String get accountKeySaved => 'API ključ spremljen';

  @override
  String get accountNotSet => 'Nije postavljeno';

  @override
  String accountSignedInAs(String name) {
    return 'Prijavljeni ste kao $name';
  }

  @override
  String accountSetUp(String service) {
    return 'Usluga $service je postavljena.';
  }

  @override
  String get accountKeyOptional => 'API ključ (neobavezno)';

  @override
  String get accountKeyNeeded => 'Unesite svoj API ključ.';

  @override
  String get accountBothOrNeither =>
      'Unesite i ime i lozinku ili oboje ostavite prazno.';

  @override
  String get accountShowPassword => 'Prikaži lozinku';

  @override
  String get accountCreate => 'Izradi račun';

  @override
  String get accountGetKey => 'Nabavi ključ';

  @override
  String get accountSubDlFetch =>
      'Ili se prijavite, pa će se ključ dohvatiti sam. Lozinka se ne sprema.';

  @override
  String accountKeyUnknown(String service) {
    return '$service ne prepoznaje ovaj ključ. Ponovno ga kopirajte sa svojeg računa.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service ne prihvaća ovo ime ili lozinku.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Ovaj $service račun još nema ključ. Izradite ga na web-mjestu usluge.';
  }

  @override
  String accountNoAnswer(String service) {
    return '$service ne odgovara. Provjerite vezu.';
  }

  @override
  String accountPause(String service) {
    return '$service traži stanku. Pokušajte ponovno kasnije.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service traži stanku. Pokušajte ponovno za $minutes minuta.',
      few: '$service traži stanku. Pokušajte ponovno za $minutes minute.',
      one: '$service traži stanku. Pokušajte ponovno za $minutes minutu.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return 'Umjesto podataka usluga $service vratila je web-stranicu. Možda je blokira vaša mreža ili provjera da niste robot. Pokušajte s drugom mrežom.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return 'Umjesto podataka usluga $service vratila je web-stranicu. Možda je blokira vaša mreža ili provjera da niste robot. Pokušajte s drugom mrežom ili uključite DNS preko HTTPS-a: Postavke › Mreža.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service šalje odgovor koji SkyStream ne razumije.';
  }

  @override
  String get accountUnprotected =>
      'Zaštićena pohrana ovog računala ne prima podatke za prijavu iz aplikacije SkyStream. Čuvaju se u datoteci s postavkama aplikacije, gdje ih mogu pročitati i drugi programi.';

  @override
  String get settingsIntegrations => 'Integracije i metapodaci';

  @override
  String get settingsIntegrationsLine => 'TMDB ključ, gumbi za preskakanje';

  @override
  String get settingsMetadata => 'Metapodaci';

  @override
  String get settingsSkipping => 'Gumbi za preskakanje';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Pronalazi uvod i odjavnu špicu animea · Beta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Pronalazi uvod serija · Beta';

  @override
  String get accountTmdbKey => 'TMDB API ključ';

  @override
  String get accountTmdbNuvio => 'Koristi se ključ za Nuvio';

  @override
  String get accountTmdbMissing =>
      'Nije postavljen. Potreban je za „Istraži” i postere.';

  @override
  String get accountTmdbHelp =>
      'Filmovi i serije na kartici „Istraži”, posteri i opisi dolaze s TMDB-a. Vlastiti je ključ besplatan.';

  @override
  String get accountTmdbLongToken =>
      'Ovo je dugi pristupni token s TMDB-a. Umjesto njega kopirajte kraći API ključ.';

  @override
  String get accountTmdbEnter => 'Unesi TMDB ključ';

  @override
  String get accountNuvioTmdbKey => 'Ukloni TMDB ključ za Nuvio';

  @override
  String get accountNuvioTmdbKeyLine => 'Ranije spremljen za Nuvio plagine';

  @override
  String get accountNuvioTmdbRemove => 'Ukloniti TMDB ključ za Nuvio?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Nuvio plagini tada koriste isti ključ kao i ostatak aplikacije.';

  @override
  String accountSignInEnded(String service) {
    return 'Istekla je prijava na uslugu $service.';
  }

  @override
  String get accountSignInAgain => 'Prijavite se ponovno: Postavke › Računi.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Praćenje gledanja';

  @override
  String get accountSectionLine => 'Titlovi, praćenje gledanja, Debrid i drugo';

  @override
  String get accountConnected => 'Povezano';

  @override
  String get accountNotConnected => 'Nije povezano';

  @override
  String get accountEnded => 'Prijava je istekla. Prijavite se ponovno.';

  @override
  String get accountStuck =>
      'SkyStream ne može pročitati podatke za prijavu. Pokušajte ponovno ili se opet prijavite.';

  @override
  String get accountStuckKeyring =>
      'SkyStream ne može pročitati podatke za prijavu. Otključajte spremište lozinki ili se opet prijavite.';

  @override
  String accountConnect(String service) {
    return 'Poveži $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Otvorite stranicu usluge $service i ondje dopustite pristup aplikaciji SkyStream. Kod se upisuje umjesto vas.';
  }

  @override
  String get accountCodeHelpScan => 'Ili skenirajte QR kod telefonom.';

  @override
  String get accountCodeHelpTv =>
      'Skenirajte QR kod telefonom ili na bilo kojem uređaju otvorite adresu i upišite kod. Zatim ondje dopustite pristup aplikaciji SkyStream.';

  @override
  String accountCodeOpen(String site) {
    return 'Otvori $site';
  }

  @override
  String get accountCodeCopy => 'Kopiraj kod';

  @override
  String get accountCodeAsking => 'Dohvaćanje koda…';

  @override
  String accountCodeWaiting(String service) {
    return 'Čeka se $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return '$service ne odgovara. Novi pokušaj…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Preglednik se nije otvorio. Na bilo kojem uređaju otvorite $address i upišite kod.';
  }

  @override
  String get accountCodeExpired => 'Kod je istekao.';

  @override
  String get accountCodeNew => 'Dohvati novi kod';

  @override
  String accountDeclined(String service) {
    return 'Odbili ste pristup na usluzi $service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service dopušta samo čitanje, pa se ništa nije moglo poslati. Dopustite aplikaciji SkyStream i pisanje.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service ne prihvaća ovu verziju aplikacije SkyStream. Možda pomogne ažuriranje.';
  }

  @override
  String get accountNotKept =>
      'Ovaj uređaj nije mogao spremiti podatke za prijavu, pa povezivanje nije uspjelo.';

  @override
  String get accountNoOwnBrowser =>
      'Preglednik aplikacije SkyStream ne može se pokrenuti.';

  @override
  String get accountNoOwnBrowserWindows =>
      'Preglednik aplikacije SkyStream ne može se pokrenuti. U sustavu Windows 10 potreban mu je Microsoftov WebView2 Runtime.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Povezivanje nije uspjelo: $service';
  }

  @override
  String accountIsConnected(String service) {
    return 'Usluga $service je povezana.';
  }

  @override
  String get accountDisconnect => 'Odspoji';

  @override
  String accountDisconnectAsk(String service) {
    return 'Odspojiti uslugu $service?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'Ono što ste gledali ostaje na usluzi $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count zapisa o gledanju još nije poslano i izgubit će se.',
      few: '$count zapisa o gledanju još nisu poslana i izgubit će se.',
      one: '$count zapis o gledanju još nije poslan i izgubit će se.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Istekla je prijava na uslugu $service';
  }

  @override
  String accountStuckTitle(String service) {
    return 'Podaci za prijavu ne mogu se pročitati: $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'Prijavite se ponovno kako bi se gledanje i dalje sinkroniziralo. Ako odspojite uslugu, ono što ste gledali ostaje na usluzi $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count zapisa o gledanju još nije poslano. Ako odspojite uslugu, izgubit će se.',
      few:
          '$count zapisa o gledanju još nisu poslana. Ako odspojite uslugu, izgubit će se.',
      one:
          '$count zapis o gledanju još nije poslan. Ako odspojite uslugu, izgubit će se.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Prijavi se ponovno';

  @override
  String get playerTooHeavy =>
      'Ovaj je videozapis prezahtjevan za ovaj uređaj.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Ovaj je videozapis prezahtjevan za ovaj uređaj. Manje zahtjevno: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'veza nije sigurna, provjerite datum i vrijeme na uređaju';

  @override
  String get playerReasonLinkGone => 'poveznica više ne radi';

  @override
  String get playerPanelSourceSoftware => 'Softversko dekodiranje';

  @override
  String get playerPanelSourceChecked => 'Provjera na web-mjestu obavljena';

  @override
  String get playerPanelAudioUnread => 'Čitanje audio zapisa nije uspjelo';

  @override
  String get playerPanelAudioDelayKept => 'Zapamćeno za ovaj naslov';

  @override
  String get playerPanelTrackForced => 'Prisilno';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'Komentar uz film';

  @override
  String get playerPanelSubtitleFailed =>
      'Učitavanje nije uspjelo · Pokušaj ponovno';

  @override
  String get playerPanelSubtitleUnread => 'Čitanje titlova nije uspjelo';

  @override
  String get playerPanelSubtitleNoEpisode => 'Ove epizode nema u datoteci';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Ovaj uređaj nema aplikaciju za odabir datoteka';

  @override
  String get playerPanelSubtitleSecond => 'Usporedni titlovi';

  @override
  String get playerSearchAllLanguages => 'Svi jezici';

  @override
  String get playerStyleStyled => 'Stilizirani titlovi';

  @override
  String get playerStyleAsMade => 'Izvorni stil';

  @override
  String get playerStyleMine => 'Moj stil';

  @override
  String get playerStatsEngine => 'Mehanizam';

  @override
  String get playerStatsPicture => 'Slika';

  @override
  String get playerStatsVideo => 'Video';

  @override
  String get playerStatsHardware => 'hardverski';

  @override
  String get playerStatsSoftware => 'softverski';

  @override
  String get playerStatsBuffer => 'Međuspremnik';

  @override
  String get playerStatsDropped => 'Ispušteni kadrovi';

  @override
  String get playerStatsRow => 'Statistika reprodukcije';

  @override
  String get playerStatsRowLine =>
      'Preko filma prikazuje dekoder, brzinu prijenosa, međuspremnik i ispuštene kadrove';

  @override
  String get playerSeekPicturesRow => 'Slike na traci za premotavanje';

  @override
  String get playerSubtitleLanguageAuto =>
      'Jezik aplikacije, a ako takvih titlova nema, engleski';

  @override
  String playerStartupTrying(String source) {
    return 'Isprobava se: $source';
  }

  @override
  String get playerStartupChecking => 'Provjera izvora…';

  @override
  String get playerStartupHeld => 'Odaberite izvor';

  @override
  String get playerStartupChooseFile => 'Odaberite datoteku';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count datoteka',
      few: '$count datoteke',
      one: '$count datoteka',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Pokušaj ponovno';

  @override
  String get playerStartupElsewhere => 'Drugi reproduktor';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Otvori u reproduktoru $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return 'Reproduktor $player ne može poslati $headers, a ovom izvoru to možda treba.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return 'Reproduktor $player počinje od početka.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return 'Reproduktora $player nema na ovom uređaju.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return 'Reproduktor $player nije otvorio poveznicu.';
  }

  @override
  String get nuvioSearchForStreams => 'Traži izvore';

  @override
  String get stremioSearchAddons => 'Pretraži dodatke';

  @override
  String sourcesDebridSending(String service) {
    return 'Slanje magnet poveznice: $service…';
  }

  @override
  String get sourcesDebridReading => 'Čitanje sadržaja torrenta…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: priprema…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: preuzimanje $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'Otključavanje izravne poveznice…';

  @override
  String get titleForgetFailed =>
      'Uklanjanje ovog naslova iz povijesti nije uspjelo';

  @override
  String get titleStillLoading =>
      'Još se učitava. Ovo traje dulje nego obično.';

  @override
  String get titleOpening => 'Otvaranje…';

  @override
  String get titleBookmarked => 'U oznakama';

  @override
  String get titleNameCopied => 'Kopirano';

  @override
  String titleRuntimeShort(int count) {
    return '$count min';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours h';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'Epizoda $number sezone $season';
  }

  @override
  String get titleNextEpisode => 'Sljedeća epizoda';

  @override
  String titleAirsIn(String episode) {
    return '$episode emitira se za';
  }

  @override
  String get titleAiringNow => 'Upravo se emitira';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days dana',
      few: '$days dana',
      one: '$days dan',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours h';
  }

  @override
  String get titleSortAscending => 'Redoslijed epizoda: uzlazno';

  @override
  String get titleSortDescending => 'Redoslijed epizoda: silazno';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Epizode od $from do $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, promijeni raspon';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label specijal $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'Specijal $episode';
  }

  @override
  String get titleMarkWatched => 'Označi kao pogledano';

  @override
  String get titleMarkUnwatched => 'Označi kao nepogledano';

  @override
  String get titleMarkUpTo => 'Označi ovu i sve ranije kao pogledane';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString epizoda označeno kao pogledano',
      few: '$countString epizode označene kao pogledane',
      one: '$countString epizoda označena kao pogledana',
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
      other: '$countString epizoda označeno kao nepogledano',
      few: '$countString epizode označene kao nepogledane',
      one: '$countString epizoda označena kao nepogledana',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Poništi: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. Gumb „Poništi” je iznad epizoda.';
  }

  @override
  String get titleMarksUndone => 'Poništeno';

  @override
  String get titleUndoFailed => 'Poništavanje nije uspjelo. Pokušajte ponovno.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Učitavanje nije uspjelo: $season. Ništa nije označeno.';
  }

  @override
  String get titleMarksNotSaved =>
      'Spremanje nije uspjelo. Ništa nije označeno.';

  @override
  String titleLoadingSeason(String season) {
    return 'Učitavanje: $season…';
  }

  @override
  String get titleSelectEpisodes => 'Odaberi epizode';

  @override
  String get titleSelectThis => 'Odaberi';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Odabrano: $countString';
  }

  @override
  String get titleSelectAll => 'Odaberi sve';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Sve ($countString)';
  }

  @override
  String get titleSelectSeasons => 'Sve sezone';

  @override
  String get titleStopSelecting => 'Završi odabir';

  @override
  String get titleUnwatched => 'Nepogledano';

  @override
  String titleSelectNoSeason(String season) {
    return 'Učitavanje nije uspjelo: $season. Odabir je ostao isti.';
  }

  @override
  String get titleFiller => 'Filler';

  @override
  String get titleRecap => 'Rekapitulacija';

  @override
  String get titleSkipFiller => 'Preskači filler epizode';

  @override
  String get titleSkipFillerLine => 'Filleri i rekapitulacije';

  @override
  String get titleCast => 'Glumačka postava';

  @override
  String titleCastVoice(String name) {
    return 'Glas: $name';
  }

  @override
  String get titleTrailers => 'Najave i bonusi';

  @override
  String get titleTrailer => 'Najava';

  @override
  String titleTrailerNumber(int number) {
    return 'Najava $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$having od $asked pružatelja',
      few: '$having od $asked pružatelja',
      one: '$having od $asked pružatelja',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pretraženo $count pružatelja',
      few: 'Pretražena $count pružatelja',
      one: 'Pretražen $count pružatelj',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pružatelja nije odgovorilo',
      few: '$count pružatelja nisu odgovorila',
      one: '$count pružatelj nije odgovorio',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Pretraživanje vaših pružatelja';

  @override
  String get titleMoreLikeThis => 'Slični naslovi';

  @override
  String get nuvioChooseEpisode => 'Odaberi epizodu';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scrapera',
      few: '$count scrapera',
      one: '$count scraper',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'Pretraži dodatke: S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dodataka',
      few: '$count dodatka',
      one: '$count dodatak',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count izvora',
      few: '$count izvora',
      one: '$count izvor',
    );
    return '$_temp0, ne može se spremiti: $others';
  }

  @override
  String get titleTorrentsStay =>
      'Torrenti se na ovom uređaju reproduciraju u ugrađenom reproduktoru.';

  @override
  String titleTorrentRefused(String player) {
    return 'Sustav nije dopustio aplikaciji SkyStream rad u pozadini uz reproduktor $player, pa je otvoren ugrađeni reproduktor.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'Ovaj torrent ima više videozapisa, a reproduktor $player ne može pitati koji, pa je otvoren ugrađeni reproduktor.';
  }

  @override
  String get sourcesByHand => 'Ručno pretraživanje';

  @override
  String get sourcesByHandHelp =>
      'Upišite naslov ili TMDB ID. Ponovno se pretražuju samo Nuvio scraperi.';

  @override
  String get sourcesByHandField => 'Naslov ili TMDB ID';

  @override
  String get sourcesByHandNeedsKey =>
      'Bez TMDB ključa radi samo ID, na primjer tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'Za IMDb ID potreban je TMDB ključ. TMDB ID radi i bez njega.';

  @override
  String get sourcesByHandIsFilm => 'To je adresa filma, a ovo je serija.';

  @override
  String get sourcesByHandIsSeries => 'To je adresa serije, a ovo je film.';

  @override
  String get sourcesByHandFailed => 'TMDB ne odgovara. ID ipak radi.';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB ID $id';
  }

  @override
  String get sourcesByHandReset => 'Resetiraj';

  @override
  String sourcesSearchingFor(String title) {
    return 'Pretraživanje: $title';
  }

  @override
  String get titleFindStreams => 'Idi na izvore';

  @override
  String get titleDirectLinks => 'Više izvora';

  @override
  String get titleDirectFromScrapers =>
      'Izvori pronađeni po TMDB ID-ju, najbolji prvi.';

  @override
  String get titleDirectFromAddons => 'Iz vaših dodataka, najbolji prvi.';

  @override
  String get titleDirectFromBoth =>
      'Iz vaših dodataka i scrapera, najbolji prvi.';

  @override
  String get titleStreamsFromAddons => 'Izvori iz vaših uključenih dodataka';

  @override
  String get titleNoAddonHasIt =>
      'Nijedan vaš dodatak nema izvore za ovaj naslov.';

  @override
  String get titleNoDirectNotLinked =>
      'Ovaj anime nije povezan s TMDB-om, pa nije moguće pronaći više izvora.';

  @override
  String get titleNoDirectNeedsKey =>
      'Aplikacija nema TMDB ključ, pa nije moguće pronaći više izvora.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB je odbio ključ, pa nije moguće pronaći više izvora.';

  @override
  String get titleNoDirectUnreachable =>
      'TMDB ne odgovara, pa nije moguće pronaći više izvora.';

  @override
  String get titleDetailRelease => 'Godina izlaska';

  @override
  String get titleDetailAwards => 'Nagrade';

  @override
  String get titleDetailAddon => 'Dodatak';

  @override
  String get titleDetailImdbId => 'IMDb ID';

  @override
  String get titleStatusRumored => 'Prema glasinama';

  @override
  String get titleStatusPlanned => 'Planirano';

  @override
  String get titleStatusInProduction => 'U produkciji';

  @override
  String get titleStatusPostProduction => 'Postprodukcija';

  @override
  String get titleStatusReleased => 'Objavljeno';

  @override
  String get titleStatusReturning => 'Nastavlja se';

  @override
  String get titleStatusEnded => 'Završeno';

  @override
  String get titleStatusPilot => 'Pilot-epizoda';

  @override
  String get titleStatusNotReleased => 'Još nije izašlo';

  @override
  String get titleStatusOnHiatus => 'Privremeno prekinuto';

  @override
  String titleCreditDirector(String names) {
    return 'Redatelj: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Autor: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Scenarist: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names i još $count',
      few: '$names i još $count',
      one: '$names i još $count',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'Preuzimanje na čekanju';

  @override
  String get downloadIsStarting => 'Preuzimanje se pokreće';

  @override
  String downloadIsRunning(String percent) {
    return 'Preuzimanje $percent';
  }

  @override
  String get downloadIsPaused => 'Preuzimanje pauzirano';

  @override
  String get downloadIsWaiting => 'Preuzimanje čeka nastavak';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString posto';
  }

  @override
  String get titleDetailWriter => 'Scenarist';

  @override
  String get titleProduction => 'Produkcija';

  @override
  String titleTagline(String tagline) {
    return '„$tagline”';
  }

  @override
  String get titleSelectSource => 'Odaberi izvor';

  @override
  String get titleDownloadChecking => 'Provjera…';

  @override
  String get titleDownloadSizeUnknown => 'Nepoznata veličina';

  @override
  String get titleDownloadToUsual => 'Spremit će se u mapu Preuzimanja';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Spremit će se u mapu $folder';
  }

  @override
  String get titleDownloadToApp =>
      'Spremit će se među datoteke aplikacije SkyStream';

  @override
  String get titleDownloadNone => 'Nijedan od ovih izvora ne može se spremiti.';

  @override
  String get titleDownloadBegun => 'Preuzimanje pokrenuto';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zatim još $countString epizoda, svaka iz sličnog izvora',
      few: 'Zatim još $countString epizode, svaka iz sličnog izvora',
      one: 'Zatim još $countString epizoda, iz sličnog izvora',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Prva od $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Preuzimanje $countString epizoda',
      few: 'Preuzimanje $countString epizode',
      one: 'Preuzimanje $countString epizode',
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

    return 'U preuzimanja nisu dodane sve epizode: $countString od $totalString.';
  }

  @override
  String get titleDownloadOpenSettings => 'Postavke uređaja';

  @override
  String get titleNoEpisodesNotLinked =>
      'Ovaj anime nije povezan s TMDB-om, pa nije moguće prikazati epizode.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'Aplikacija nema TMDB ključ, pa nije moguće prikazati epizode.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB je odbio ključ, pa nije moguće prikazati epizode.';

  @override
  String get titleNoEpisodesUnreachable =>
      'TMDB ne odgovara, pa nije moguće prikazati epizode.';

  @override
  String get titleCopyOutOfReach =>
      'Preuzeta kopija nije dostupna. Je li priključena kartica ili disk?';

  @override
  String get titleSelectEpisode => 'Odaberi epizodu';

  @override
  String get playerReasonLinkNotRenewed =>
      'poveznica je istekla i nije ju bilo moguće obnoviti';

  @override
  String get extFilesMissing => 'Datoteke nedostaju';

  @override
  String get extFaultEmpty => 'Unesite adresu ili kod';

  @override
  String get extFaultEmptyAddress => 'Unesite adresu';

  @override
  String get extFaultBadAddress => 'To nije ni web-adresa ni kod';

  @override
  String get extFaultNoAddress => 'To nije web-adresa';

  @override
  String get extFaultUnknownCode =>
      'Nijedan repozitorij nema taj kod. Provjerite kako je napisan.';

  @override
  String get extFaultCodeServiceBusy =>
      'Usluga koja prepoznaje kodove je zauzeta. Pokušajte ponovno za minutu ili unesite adresu samog repozitorija.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Na toj je adresi web-stranica. Adresa dodatka vodi do datoteke, često manifest.json.',
      'other': 'Na toj je adresi web-stranica. Adresa repozitorija vodi do datoteke koja često završava na .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Na toj adresi postoji datoteka, ali to nije dodatak',
      'other': 'Na toj adresi postoji datoteka, ali to nije repozitorij',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Datoteka je oštećena i ne može se pročitati. Popraviti je može samo vlasnik repozitorija.';

  @override
  String get extFaultChangedKind =>
      'Na ovoj je adresi sada nešto drugo. Uklonite je pa je ponovno dodajte.';

  @override
  String get extFollowAgain =>
      'Na ovoj je adresi sada jedan repozitorij, a ne popis. Prestanite je pratiti, a zatim je ponovno dodajte.';

  @override
  String get extFaultEmptyList => 'Ne navodi ništa za instaliranje';

  @override
  String extFaultTooMany(String count) {
    return 'Navodi više nego što ova aplikacija može učitati (najviše $count)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Web-mjesto $host nije pronađeno. Provjerite vezu i adresu.',
      'other': 'Ta adresa nije pronađena. Provjerite adresu i vezu.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Povezivanje s web-mjestom $host nije uspjelo. Provjerite vezu ili pokušajte kasnije.',
      'other':
          'Povezivanje nije uspjelo. Provjerite vezu ili pokušajte kasnije.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host predugo ne odgovara. Pokušajte ponovno kasnije.',
      'other': 'Odgovor se predugo čeka. Pokušajte ponovno kasnije.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Veza s web-mjestom $host nije sigurna. Provjerite datum i vrijeme na uređaju.',
      'other': 'Veza nije sigurna. Provjerite datum i vrijeme na uređaju.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Ako je GitHub kod vas blokiran, uključite „GitHub proxy”.';
  }

  @override
  String get extFaultNotFound => 'Na toj adresi nema ničega';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host odbija odgovoriti ovoj aplikaciji',
      'other': 'Web-mjesto odbija odgovoriti ovoj aplikaciji',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host traži stanku. Pokušajte ponovno za nekoliko minuta.',
      'other': 'Web-mjesto traži stanku. Pokušajte ponovno za nekoliko minuta.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          '$host trenutačno ima problem (pogreška $number). Pokušajte kasnije.',
      'other':
          'Poslužitelj trenutačno ima problem (pogreška $number). Pokušajte kasnije.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Preveliko za učitavanje (najviše $size)';
  }

  @override
  String get extFaultNoRoom =>
      'Vaši su repozitoriji zajedno preveliki. Najprije uklonite jedan.';

  @override
  String get extFaultBadDownload => 'Preuzeta datoteka je oštećena';

  @override
  String get extFaultWrongPlugin =>
      'Preuzeto je drugo proširenje, a ne ono s popisa, pa nije instalirano';

  @override
  String get extFaultNameClash =>
      'Jedno instalirano proširenje koristi isti naziv mape';

  @override
  String get extFaultReservedName =>
      'Taj naziv pripada ovoj aplikaciji, pa instaliranje nije moguće';

  @override
  String get extFaultNoSpace => 'Na ovom uređaju više nema prostora';

  @override
  String get extFaultMemory =>
      'Treba više radne memorije nego što je ovaj uređaj može dati';

  @override
  String get extFaultHung =>
      'Dvaput je prestalo odgovarati. Novi pokušaj slijedi kad se aplikacija ponovno pokrene.';

  @override
  String get extFaultLoadFailed => 'Učitavanje nije moguće';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Učitavanje nije moguće: $words';
  }

  @override
  String get playerPipRowOn =>
      'Videozapis se nastavlja u malom prozoru i kad napustite aplikaciju';

  @override
  String get playerPictureInPicture => 'Slika u slici';

  @override
  String get playerInPictureInPicture => 'Reproducira se kao slika u slici';

  @override
  String get playerBringPictureBack => 'Vrati sliku';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'Preostalo: $time, ukupno: $length';
  }

  @override
  String get playerShowTimeLeft => 'Prikaži preostalo vrijeme';

  @override
  String get playerShowTimePlayed => 'Prikaži proteklo vrijeme';

  @override
  String get playerAutoplayNextTitle => 'Reproduciraj sljedeću epizodu';

  @override
  String get playerAutoplayNextOn =>
      'Sljedeća epizoda počinje automatski kad jedna završi';

  @override
  String get playerAutoplayNextOff =>
      'Sljedeća se epizoda ponudi, ali ne počinje automatski';

  @override
  String get settingsSkipFillerLine =>
      'Preskače fillere i rekapitulacije u animeu';

  @override
  String get playerBufferLength => 'Duljina međuspremnika';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'Do $minutes min';
  }

  @override
  String get playerBufferLengthNote =>
      'Dulji međuspremnik premošćuje vezu koja se prekida. Granicu postavlja radna memorija: što je slika bolja, to manje minuta stane.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'Do $minutes min, HLS videozapisi do 2 min';
  }

  @override
  String get playerDecoder => 'Dekoder';

  @override
  String get playerDecoderAutoLine => 'Ono što odgovara ovom uređaju';

  @override
  String get playerDecoderDeviceFirst => 'Najprije uređaj';

  @override
  String get playerDecoderDeviceFirstLine =>
      'Aplikacija dekodira ono što uređaj ne može';

  @override
  String get playerDecoderAppFirst => 'Najprije aplikacija';

  @override
  String get playerDecoderAppFirstLine =>
      'Isprobajte ako slika nije ispravna. Troši više energije';

  @override
  String get playerDecoderDeviceOnly => 'Samo uređaj';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'Što uređaj ne može dekodirati, ne reproducira se';

  @override
  String get playerDecoderAppSound => 'Slika na uređaju, zvuk u aplikaciji';

  @override
  String get playerDecoderAppSoundLine =>
      'Isprobajte ako zvuka nema ili se prekida';

  @override
  String get playerDecoderDeviceSound =>
      'Slika na uređaju, zvuk najprije na uređaju';

  @override
  String get playerDecoderDeviceSoundLine =>
      'Aplikacija dekodira samo zvuk koji uređaj ne može';

  @override
  String get playerDecoderSwitchOn =>
      'Videozapise dekodira grafička kartica, što štedi energiju';

  @override
  String get playerDecoderSwitchOff =>
      'Videozapise dekodira procesor. To može pomoći kad slika nije ispravna';

  @override
  String get playerNightMode => 'Noćni način';

  @override
  String get playerNightModeLine =>
      'Pojačava tihe glasove i stišava glasne scene';

  @override
  String get playerNightModeNotHls =>
      'Pojačava tihe glasove i stišava glasne scene, ali ne u HLS videozapisima';

  @override
  String get playerPassthrough => 'Prosljeđivanje zvuka';

  @override
  String get playerPassthroughAutoLine =>
      'TV ili prijamnik dobiva izvorni zvuk, kao što je Dolby, ako ga može reproducirati';

  @override
  String get playerPassthroughOffLine =>
      'Zvuk dekodira ovaj uređaj. Isprobajte ako ništa ne čujete';

  @override
  String get playerPassthroughNightMode =>
      'Ne koristi se dok je uključen noćni način';

  @override
  String get playerPassthroughAppSound =>
      'Ne koristi se dok zvuk dekodira aplikacija';

  @override
  String get playerAdvanced => 'Napredno';

  @override
  String get playerToneMapping => 'Mapiranje tonova';

  @override
  String get playerToneMappingNote =>
      'Kako HDR videozapis izgleda na zaslonu bez HDR-a. Isprobajte drugi način ako su filmovi pretamni ili preblijedi.';

  @override
  String get playerDeinterlace => 'Uklanjanje preplitanja';

  @override
  String get playerDeinterlaceNote =>
      'Uklanja tanke crte koje se na TV snimkama vide kad se nešto kreće.';

  @override
  String get playerBackgroundAudio => 'Nastavi reprodukciju u pozadini';

  @override
  String get playerBackgroundAudioLine =>
      'Videozapis se čuje i kad otvorite drugu aplikaciju ili isključite zaslon';

  @override
  String get settingsCrashNotice => 'SkyStream se neočekivano zatvorio.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Spremite izvješće: $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Podijeli izvješće';

  @override
  String get settingsCrashNoticeSave => 'Spremi izvješće…';

  @override
  String get settingsResetAlso =>
      'Preuzimanja te podaci za prijavu na debrid i usluge za praćenje gledanja ostaju. Računi za titlove i vaši API ključevi uklanjaju se iz aplikacije.';

  @override
  String get settingsResetConfirm => 'Resetiraj';

  @override
  String get settingsResetClearing => 'Čišćenje…';

  @override
  String get settingsResetDone => 'Postavke, oznake i povijest su očišćene.';

  @override
  String get settingsResetRefused =>
      'Resetiranje nije uspjelo. Ništa nije promijenjeno.';

  @override
  String get settingsResetNeedsRoom => 'Možda treba osloboditi malo prostora.';

  @override
  String get settingsResetPartly => 'Neki podaci nisu očišćeni.';

  @override
  String get settingsResetAgain =>
      'Ponovno pokrenite SkyStream i pokušajte opet. Možda treba osloboditi malo prostora.';

  @override
  String get settingsFactoryStays =>
      'Dovršena preuzimanja ostaju na ovom uređaju, ali ih SkyStream više ne navodi. Kad završi, SkyStream se zatvara. Ponovno ga otvorite da biste počeli ispočetka.';

  @override
  String get settingsFactorySure => 'Razumijem da se ovo ne može poništiti';

  @override
  String get settingsFactoryStopped =>
      'Vraćanje je prekinuto. Nedovršena su preuzimanja možda izbrisana, a sve ostalo je kao prije. Oslobodite malo prostora i pokušajte ponovno.';

  @override
  String get settingsFactoryDownloads =>
      'Brisanje nedovršenih preuzimanja nije uspjelo.';

  @override
  String get settingsFactoryDownloadsOff =>
      'Preuzimanja će opet raditi kad ponovno pokrenete SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'Brisanje podataka za prijavu nije uspjelo: spremište lozinki u sustavu je zaključano ili ne odgovara.';

  @override
  String get settingsFactoryRest => 'Izbriši ostalo';

  @override
  String get settingsFactoryRefused =>
      'Android nije dopustio aplikaciji SkyStream da izbriše svoje podatke. To se može na Androidovoj stranici ove aplikacije: „Pohrana”, zatim „Izbriši podatke”.';

  @override
  String get settingsFactoryOpenSettings => 'Postavke Androida';

  @override
  String get settingsFactoryDone =>
      'Gotovo. Ponovno otvorite SkyStream da biste počeli ispočetka.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream još nije mogao izbrisati sve. Možda neku datoteku još koristi druga aplikacija.';

  @override
  String get settingsResetOnly => 'Resetiraj postavke';

  @override
  String get settingsResetOnlyLine =>
      'Postavke se vraćaju na zadane vrijednosti, a podaci za prijavu spremljeni s njima uklanjaju se. Sve ostalo ostaje.';

  @override
  String get settingsSearch => 'Pretraži postavke';

  @override
  String get settingsLogs => 'Zapisnici';

  @override
  String get settingsLogsNote =>
      'Što je aplikacija nedavno radila, najnovije prvo. Izvješće sadrži i to, uz nedavna rušenja i podatke o uređaju. U njemu mogu biti naslovi, web-mjesta i nazivi mapa; lozinke i ključevi se uklanjaju.';

  @override
  String get settingsLogsEmpty => 'Još ništa nije zabilježeno.';

  @override
  String get settingsReportSaveAs => 'Spremi…';

  @override
  String get settingsReportSave => 'Spremi izvješće';

  @override
  String get settingsReportSaveLine =>
      'Kao tekstna datoteka u mapi Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Spremljeno kao $file';
  }

  @override
  String get settingsReportFailed => 'Zapisivanje izvješća nije uspjelo.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream ovdje ne smije zapisivati datoteke. Dopustite to u postavkama uređaja.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count licenci',
      few: '$count licence',
      one: '$count licenca',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Izrađeno u Flutteru';

  @override
  String get settingsLicencesUnread => 'Čitanje licenci nije uspjelo.';

  @override
  String get settingsStorage => 'Pohrana i resetiranje';

  @override
  String get settingsCacheNotCleared => 'Dio predmemorije nije očišćen.';

  @override
  String updateYouHave(String version) {
    return 'Imate verziju $version';
  }

  @override
  String get updateWhatsNew => 'Što je novo';

  @override
  String get updateHide => 'Sakrij';

  @override
  String get updateHideLine =>
      'Tipka Natrag ovo skriva. Preuzimanje se nastavlja.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version je spreman za instaliranje.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Otvorite $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream još ne smije instalirati aplikacije. Dopustite to pa pokušajte ponovno.';

  @override
  String get updateNotOpened =>
      'Instalacijski program nije se otvorio. Pokušajte ponovno.';

  @override
  String get updateGone => 'Preuzete datoteke više nema. Preuzmite je ponovno.';

  @override
  String get updateStopped => 'Preuzimanje se prekinulo. Pokušajte ponovno.';

  @override
  String get updateNoNetwork =>
      'Preuzimanje ažuriranja nije uspjelo: nema mreže.';

  @override
  String get updateDamaged => 'Datoteka je stigla oštećena. Pokušajte ponovno.';

  @override
  String updateNoRoom(String size) {
    return 'Nema dovoljno prostora: ažuriranje treba $size.';
  }

  @override
  String get updateNoFile => 'Ovo izdanje nema datoteku za vaš uređaj.';

  @override
  String get updateOpenPage => 'Stranica izdanja';

  @override
  String updateUpToDate(String when) {
    return 'Ažurno · provjereno: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'Dostupan je SkyStream $version';
  }

  @override
  String updateComing(String percent) {
    return 'Preuzimanje · $percent';
  }

  @override
  String get updateReadyLine => 'Spremno za instaliranje';

  @override
  String get updateChecking => 'Provjera…';

  @override
  String get updateNeverChecked => 'Još nije provjereno';

  @override
  String get updateCheckNoNetwork => 'Provjera nije uspjela: nema mreže';

  @override
  String get updateCheckNoAnswer => 'Provjera nije uspjela: GitHub ne odgovara';

  @override
  String get updateCheckTooMany =>
      'Provjera nije uspjela: previše zahtjeva. Pokušajte ponovno kasnije.';

  @override
  String get updateCheckUnread =>
      'Provjera nije uspjela: odgovor GitHuba nije čitljiv';

  @override
  String get providersAllOff => 'Vaši su pružatelji isključeni';

  @override
  String get providersAllOffBody => 'Uključite nekog u odjeljku „Proširenja”.';

  @override
  String get playerKeepRunningChannel => 'Torrenti u drugom reproduktoru';

  @override
  String get playerKeepRunningTitle => 'SkyStream i dalje radi';

  @override
  String get playerKeepRunningText =>
      'Drugi reproduktor odavde dobiva videozapis. „Zaustavi” ga prekida i ondje.';

  @override
  String get playerKeepRunningStop => 'Zaustavi';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Ovo je dodatak za $system. Dodajte ga ovdje: $page.',
      'other': 'Ovo je repozitorij za $system. Dodajte ga ovdje: $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Provjera…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Repozitorij $done/$total: provjera…',
      few: 'Repozitorij $done/$total: provjera…',
      one: 'Repozitorij $done/$total: provjera…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ažuriranje $count pružatelja…',
      few: 'Ažuriranje $count pružatelja…',
      one: 'Ažuriranje $count pružatelja…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Izvan mreže · sve instalirano radi';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count zahtijeva pozornost',
      few: '$count zahtijevaju pozornost',
      one: '$count zahtijeva pozornost',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Provjera nije uspjela: $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nije provjereno $count repozitorija',
      few: 'Nisu provjerena $count repozitorija',
      one: 'Nije provjeren $count repozitorij',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return 'ažurirano: $count';
  }

  @override
  String get extHubUpToDate => 'Ažurno';

  @override
  String get extHubAutomatic => 'Automatsko ažuriranje';

  @override
  String get extNotChecked => 'Još nije provjereno';

  @override
  String extChecked(String when) {
    return 'provjereno $when';
  }

  @override
  String get extAgoNow => 'upravo sada';

  @override
  String extAgoMinutes(int count) {
    return 'prije $count min';
  }

  @override
  String extAgoHours(int count) {
    return 'prije $count h';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'prije $count dana',
      few: 'prije $count dana',
      one: 'prije $count dan',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Instaliranje…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Ažuriranje na $version…';
  }

  @override
  String get extRowUpdating => 'Ažuriranje…';

  @override
  String get extRowRemoving => 'Uklanjanje…';

  @override
  String get extRowLoading => 'Učitavanje…';

  @override
  String get extRowInstallFailed => 'Instaliranje nije uspjelo';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Ažuriranje na $version nije uspjelo';
  }

  @override
  String get extRowUpdateFailed => 'Ažuriranje nije uspjelo';

  @override
  String get extRowRemoveFailed => 'Uklanjanje nije uspjelo';

  @override
  String extRowUpdatedTo(String version) {
    return 'Ažurirano na $version';
  }

  @override
  String get extRowUpdated => 'Ažurirano';

  @override
  String get extRowRemoved => 'Uklonjeno';

  @override
  String extRowNewer(String version) {
    return 'Dostupna je verzija $version';
  }

  @override
  String extCheckRunning(String host) {
    return 'Provjera na web-mjestu $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'Web-mjesto $host nije dostupno';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host blokira ovu aplikaciju';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host vodi na drugo web-mjesto';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host i dalje traži provjeru';
  }

  @override
  String get extCheckOutdated => 'Potreban je noviji Android System WebView';

  @override
  String extCheckRefused(String host) {
    return '$host i dalje odbija ovu aplikaciju';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host stalno traži provjeru';
  }

  @override
  String get extInstallCopy => 'Instaliraj ovu kopiju';

  @override
  String extInstallNamed(String name) {
    return 'Instaliraj $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Instaliraj ovu kopiju: $name';
  }

  @override
  String get extNotInAnyRepository => 'Nema ga ni u jednom repozitoriju';

  @override
  String get extBadgeDown => 'Ne radi';

  @override
  String get extBadgeSlow => 'Sporo';

  @override
  String get extBadgeBeta => 'Beta';

  @override
  String get extBadgeNew => 'Novo';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString pružatelja',
      few: '$countString pružatelja',
      one: '$countString pružatelj',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'instalirano: $countString';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'novo: $countString';
  }

  @override
  String get extRepoEmpty => 'Popis je prazan';

  @override
  String get extRepoFailed => 'Učitavanje nije uspjelo';

  @override
  String extRepoFrom(String name) {
    return 'Iz zbirke $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString praćenih repozitorija',
      few: '$countString praćena repozitorija',
      one: '$countString praćeni repozitorij',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'U repozitorijima';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pretraži $countString pružatelja',
      few: 'Pretraži $countString pružatelja',
      one: 'Pretraži $countString pružatelja',
      zero: 'Pretraži pružatelje',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Nema pružatelja za „$query”';
  }

  @override
  String get extNothingInstalled =>
      'Još ništa nije instalirano. Otvorite repozitorij u nastavku i instalirajte pružatelje.';

  @override
  String get extFirstRunTitle =>
      'Dodajte repozitorij da biste dobili pružatelje';

  @override
  String get extFirstRunBody =>
      'Repozitoriji navode pružatelje koje možete instalirati. Zalijepite adresu ili upišite kod.';

  @override
  String get extAddRepository => 'Dodaj repozitorij';

  @override
  String get refreshRepository => 'Osvježi';

  @override
  String extensionSystemOff(String system) {
    return 'Podrška za $system je isključena';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Postavke · verzija $version';
  }

  @override
  String get extFormProviders => 'Pružatelji';

  @override
  String get extFormNoneOn => 'Nijedan pružatelj ovog proširenja nije uključen';

  @override
  String get extFormAddress => 'Adresa web-mjesta';

  @override
  String get extFormAddressOwn => 'Adresa iz proširenja';

  @override
  String get extFormAddressOther => 'Druga adresa…';

  @override
  String get extFormNothing => 'Ovdje nema ničega za postavljanje.';

  @override
  String get extFormSwitchOn =>
      'Uključite proširenje da biste vidjeli sve njegove postavke.';

  @override
  String get extFormNotRunning => 'Proširenje trenutačno nije pokrenuto';

  @override
  String get extFormReading => 'Čitanje postavki…';

  @override
  String extFormMissing(String reason) {
    return 'Neke postavke možda nedostaju: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Odbaciti promjene?';

  @override
  String get extFormDiscard => 'Odbaci';

  @override
  String get extFormKeepEditing => 'Nastavi uređivati';

  @override
  String get extFormNotSaved =>
      'Spremanje nije uspjelo. Vaše su promjene još ovdje. Pokušajte ponovno.';

  @override
  String get extFormNoRoom =>
      'Spremanje nije uspjelo: na ovom uređaju nema prostora. Vaše su promjene još ovdje. Oslobodite malo prostora pa ponovno spremite.';

  @override
  String get extFormSaved => 'Postavke spremljene';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: 'Isključeno $off od $all pružatelja',
      few: 'Isključena $off od $all pružatelja',
      one: 'Isključen $off od $all pružatelja',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'Umjesto kopije koju imate instalira se verzija $version iz repozitorija $repoName, a ažuriranja odsad stižu samo iz repozitorija $repoName.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Ono što ste postavili u ovom proširenju, zajedno s lozinkama, ostaje uz kopiju koju sada imate i vraća se ako se vratite na nju. Nova kopija počinje ispočetka. Instalirajte je samo ako vjerujete repozitoriju $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Nastavi od $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Nastavi od $time, gdje ste stali na drugom uređaju';
  }

  @override
  String extInstallFrom(String name) {
    return 'Instaliraj iz repozitorija $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Ažuriranja iz';

  @override
  String get extDetailAlsoIn => 'Također u';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version (dostupno: $newer)';
  }

  @override
  String get extDetailAuthors => 'Autori';

  @override
  String get extDetailLanguages => 'Jezici';

  @override
  String get extDetailTypes => 'Vrste';

  @override
  String get extDetailSize => 'Veličina';

  @override
  String get extDetailPackage => 'ID paketa';

  @override
  String get extDetailUnlisted => 'I dalje radi, ali više ne dobiva ažuriranja';

  @override
  String extDetailUndo(String name) {
    return 'Da biste to poništili, ponovno instalirajte iz repozitorija $name';
  }

  @override
  String extRemoveBody(String name) {
    return 'Oznake iz proširenja $name ostaju. Ono što ste postavili u ovom proširenju, zajedno s lozinkama, ostaje na ovom uređaju dok to ne izbrišete.';
  }

  @override
  String get extForget => 'Izbriši postavke proširenja';

  @override
  String extForgetTitle(String name) {
    return 'Izbrisati postavke proširenja $name?';
  }

  @override
  String get extForgetBody =>
      'Briše se sve što je proširenje spremilo na ovom uređaju, zajedno s lozinkama. Ako ga ponovno instalirate, počinje ispočetka.';

  @override
  String extForgotten(String name) {
    return 'Izbrisane su postavke proširenja $name';
  }

  @override
  String extToastInstalled(String name) {
    return 'Instalirano: $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'Ažurirano: $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Instaliranje nije uspjelo: $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Ažuriranje nije uspjelo: $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Uklanjanje nije uspjelo: $name';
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
          'Uklonit će se repozitorij i $countString pružatelja instaliranih iz njega.',
      few:
          'Uklonit će se repozitorij i $countString pružatelja instalirana iz njega.',
      one:
          'Uklonit će se repozitorij i $countString pružatelj instaliran iz njega.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Uklonit će se repozitorij.';

  @override
  String get extRemoveRepoNothing => 'Iz njega ništa nije instalirano.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString pružatelja ostaje i dobiva ažuriranja iz repozitorija $name.',
      few:
          '$countString pružatelja ostaju i dobivaju ažuriranja iz repozitorija $name.',
      one:
          '$countString pružatelj ostaje i dobiva ažuriranja iz repozitorija $name.',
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
      other: '$countString pružatelja ostaje, ali više ne dobiva ažuriranja.',
      few: '$countString pružatelja ostaju, ali više ne dobivaju ažuriranja.',
      one: '$countString pružatelj ostaje, ali više ne dobiva ažuriranja.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'Postavke uklonjenih proširenja, zajedno s lozinkama, ostaju na ovom uređaju.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'Prestat će praćenje zbirke $name.';
  }

  @override
  String get extRemoveRepoChanged => 'U međuvremenu se nešto promijenilo.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'Instalira se verzija $version iz repozitorija $repoName, a ažuriranja odsad stižu samo iz njega.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'Ono što je uklonjena kopija ostavila na ovom uređaju, zajedno s lozinkama, ostaje njezino i nova kopija to ne može pročitati. Instalirajte je samo ako vjerujete repozitoriju $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Reproducira torrente putem vaše usluge debrid, kao izravne poveznice.';

  @override
  String get debridNotPremium => 'Račun nije premium';

  @override
  String debridCodeRefused(String service) {
    return '$service više ne prihvaća kod';
  }

  @override
  String get debridCodeUnread =>
      'Spremljeni se kod trenutačno ne može pročitati';

  @override
  String get debridStoreUnread =>
      'Zaštićena se pohrana trenutačno ne može pročitati';

  @override
  String get debridService => 'Usluga';

  @override
  String get debridCode => 'Kod';

  @override
  String get debridShowCode => 'Prikaži kod';

  @override
  String debridCodeFrom(String page) {
    return 'Kopirajte ga s adrese $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Unesite svoj kod za uslugu $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Unesite svoj kod za uslugu $service. Spremljeni se trenutačno ne može pročitati.';
  }

  @override
  String get debridCodeSaved => 'Kod je spremljen.';

  @override
  String get debridReplace => 'Zamijeni';

  @override
  String debridCodeWrong(String service) {
    return '$service javlja da je ovaj kod pogrešan. Ponovno ga kopirajte sa stranice svojeg računa.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service ne odgovara na vrijeme.';
  }

  @override
  String get debridOffline => 'Čini se da niste na mreži.';

  @override
  String debridTrouble(String service) {
    return '$service trenutačno ima poteškoća.';
  }

  @override
  String debridTooMany(String service) {
    return '$service prima previše zahtjeva. Pričekajte minutu.';
  }

  @override
  String debridBlocked(String service) {
    return '$service odbija ovu mrežu. Razlog može biti VPN ili vaš internetski operater.';
  }

  @override
  String debridLocked(String service) {
    return 'Usluga $service zaključala je ovaj račun.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service javlja: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service šalje odgovor koji SkyStream ne može pročitati. Pokušajte ponovno kasnije.';
  }

  @override
  String get debridNotSaved => 'Spremanje koda nije uspjelo. Je li disk pun?';

  @override
  String get debridNotDeleted => 'Brisanje koda nije uspjelo. Je li disk pun?';

  @override
  String get debridCodeUnreadNote =>
      'Spremljeni se kod trenutačno ne može pročitati. Dok je tako, debrid je isključen.';

  @override
  String get debridStoreUnreadNote =>
      'Zaštićena se pohrana trenutačno ne može pročitati. Dok je tako, kod spremljen u njoj ne radi.';

  @override
  String get debridDisconnectBody =>
      'Spremljeni se kod briše. Za ponovno povezivanje morat ćete ga opet unijeti.';

  @override
  String get libraryReasonDebridSignIn => 'Prijavite se na svoju uslugu debrid';

  @override
  String get libraryReasonDebridAccount =>
      'Debrid račun sada ne prima nova preuzimanja';

  @override
  String get libraryReasonDebridFetch =>
      'Vaša usluga debrid ovo nije mogla dohvatiti';

  @override
  String get libraryDebridFetches => 'Vaša usluga debrid upravo ovo dohvaća';

  @override
  String get libraryNoticeOpen => 'Otvorite SkyStream za nastavak.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString preuzimanja',
      few: '$countString preuzimanja',
      one: '$countString preuzimanje',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count preuzimanja dovršeno',
      few: '$count preuzimanja dovršena',
      one: '$count preuzimanje dovršeno',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count preuzimanja zaustavljeno',
      few: '$count preuzimanja zaustavljena',
      one: '$count preuzimanje zaustavljeno',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory => 'Čeka se oslobađanje radne memorije';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Instaliraj sve ($countString)';
  }

  @override
  String get extAllInstalled => 'Sve je instalirano';

  @override
  String get extStop => 'Zaustavi';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Instaliranje: $atString od $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'neuspjelo: $countString';
  }

  @override
  String get extInstallStopped => 'Zaustavljeno';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString iz drugog repozitorija',
      few: '$countString iz drugog repozitorija',
      one: '$countString iz drugog repozitorija',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Instalirano iz repozitorija $name';
  }

  @override
  String get extStopFollowing => 'Prestani pratiti';

  @override
  String extStopFollowingAsk(String name) {
    return 'Prestati pratiti zbirku $name?';
  }

  @override
  String get extStopFollowingBody =>
      'Repozitoriji iz te zbirke ostaju, zajedno sa svojim proširenjima. Novi s njezina popisa više se ne dodaju.';

  @override
  String get extCollectionBrought => 'Repozitoriji iz ove zbirke';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nedostaje još $count s njezina popisa.',
      few: 'Nedostaju još $count s njezina popisa.',
      one: 'Nedostaje još $count s njezina popisa.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone =>
      'Nijedan repozitorij iz ove zbirke nije ovdje.';

  @override
  String get extAddHelp => 'Zalijepite adresu ili upišite kod.';

  @override
  String get extAddField => 'Adresa ili kod repozitorija';

  @override
  String get extAddPaste => 'Zalijepi';

  @override
  String get extAddNothingToPaste => 'Nema teksta za lijepljenje';

  @override
  String get extAddAdd => 'Dodaj';

  @override
  String get extAddAdding => 'Dodavanje…';

  @override
  String extAddReading(int done, int total) {
    return 'Repozitorij $done/$total…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Otvori: $page';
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
      other: 'Dodano $count repozitorija iz zbirke $name',
      few: 'Dodana $count repozitorija iz zbirke $name',
      one: 'Dodan $count repozitorij iz zbirke $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return 'Iz zbirke $name uspjelo je dodati samo $count od $total repozitorija';
  }

  @override
  String extAddAlready(String name) {
    return 'Već dodano · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Postavke, nešto zahtijeva pozornost';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Ažurirano: $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Ažurirano: $first i $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pružatelja ažurirano',
      few: '$count pružatelja ažurirana',
      one: '$count pružatelj ažuriran',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Novi pružatelj: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Novi pružatelji: $first i $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count novih pružatelja',
      few: '$count nova pružatelja',
      one: '$count novi pružatelj',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count proširenja ažurirano',
      few: '$count proširenja ažurirana',
      one: '$count proširenje ažurirano',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Novo proširenje: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Nova proširenja: $first i $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count novih proširenja',
      few: '$count nova proširenja',
      one: '$count novo proširenje',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Ne zna se za koji su repozitorij postavke ovog proširenja, pa ih nova kopija možda može pročitati, zajedno s lozinkama. Instalirajte je samo ako vjerujete repozitoriju $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Ono što ste postavili u ovom proširenju, zajedno s lozinkama, bilo je za kopiju iz repozitorija $repoName, pa to dobiva nova kopija. Instalirajte je samo ako vjerujete repozitoriju $repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Ono što ste postavili u ovom proširenju, zajedno s lozinkama, čuva se za kopiju iz repozitorija $source. Nova kopija to ne može pročitati. Instalirajte je samo ako vjerujete repozitoriju $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Ono što ste postavili u ovom proširenju, zajedno s lozinkama, ostaje uz kopiju koju sada imate. Nova kopija dobiva natrag ono što ste postavili dok je bila iz repozitorija $repoName. Instalirajte je samo ako vjerujete repozitoriju $repoName.';
  }

  @override
  String extKeptFrom(String source) {
    return 'Čuvaju se postavke za repozitorij $source. Ova ih kopija ne može pročitati.';
  }

  @override
  String get extKeptOld =>
      'Čuvaju se ranije postavke ovog proširenja, ali ne zna se za koji su repozitorij. Ova ih kopija ne može pročitati.';

  @override
  String get extKeptUse => 'Upotrijebi ih ovdje';

  @override
  String extKeptUseFrom(String source) {
    return 'Upotrijebi postavke za $source';
  }

  @override
  String get extKeptUseOld => 'Upotrijebi ranije postavke';

  @override
  String extKeptTitle(String name) {
    return 'Upotrijebiti ovdje te postavke proširenja $name?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Ova kopija proširenja $name tada može pročitati ono što ste postavili za repozitorij $source, zajedno s lozinkama, a ono što ste postavili u ovoj kopiji briše se. Učinite to samo ako vjerujete repozitoriju $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Ne zna se za koji su repozitorij te postavke. Ova ih kopija proširenja $name tada može pročitati, zajedno s lozinkama, a ono što ste postavili u ovoj kopiji briše se. Učinite to samo ako vjerujete repozitoriju $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return 'Proširenje $name sada ih koristi';
  }

  @override
  String get titleChannelDetails => 'Detalji o kanalu';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Sada u kvaliteti $quality. $better je prezahtjevno za ovaj uređaj.';
  }

  @override
  String get titleDownloadByDebrid => 'Ovo dohvaća vaša usluga debrid';

  @override
  String get titleDownloadAllByDebrid =>
      'Ove epizode dohvaća vaša usluga debrid';

  @override
  String titleDebridRefused(String service) {
    return '$service odbija kod';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Ponovno ga unesite: $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Ažuriranja sada stižu iz: $name';
  }

  @override
  String get extAboutProvider => 'O ovom pružatelju';

  @override
  String extHubPaused(String system) {
    return '$system: isključeno · ažuriranja čekaju';
  }

  @override
  String get extNuvioSwitch => 'Nuvio scraperi';

  @override
  String get extNuvioOn =>
      'Uz ostala proširenja pronalaze izvore za filmove i serije.';

  @override
  String get extNuvioOff =>
      'Isključeno: izvori se ne traže ni u jednom scraperu. Ništa se ne uklanja.';

  @override
  String get extLeftForgetOne => 'Izbriši te postavke';

  @override
  String get extLeftForget => 'Izbriši te postavke';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString pružatelja ostavilo je postavke',
      few: '$countString pružatelja ostavila su postavke',
      one: '$countString pružatelj ostavio je postavke',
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
      other: 's preostalim postavkama: $countString',
      few: 's preostalim postavkama: $countString',
      one: 's preostalim postavkama: $countString',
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
      other: 'Izbrisati postavke $countString pružatelja?',
      few: 'Izbrisati postavke $countString pružatelja?',
      one: 'Izbrisati postavke $countString pružatelja?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody => 'Brišu se i lozinke. To se ne može poništiti.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Izbrisane su postavke $countString pružatelja',
      few: 'Izbrisane su postavke $countString pružatelja',
      one: 'Izbrisane su postavke $countString pružatelja',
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
      other: 'Brisanje postavki $countString pružatelja nije uspjelo',
      few: 'Brisanje postavki $countString pružatelja nije uspjelo',
      one: 'Brisanje postavki $countString pružatelja nije uspjelo',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Nema više postavki za brisanje';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ažuriranje $countString proširenja…',
      few: 'Ažuriranje $countString proširenja…',
      one: 'Ažuriranje $countString proširenja…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Izvan mreže · sve instalirano radi';

  @override
  String get extHubAutomaticExtensions => 'Automatsko ažuriranje';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString proširenja',
      few: '$countString proširenja',
      one: '$countString proširenje',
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
      other: 'Pretraži $countString proširenja',
      few: 'Pretraži $countString proširenja',
      one: 'Pretraži $countString proširenje',
      zero: 'Pretraži proširenja',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Nema proširenja za „$query”';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Još ništa nije instalirano. Otvorite repozitorij u nastavku i instalirajte proširenja.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Dodajte repozitorij da biste dobili proširenja';

  @override
  String get extFirstRunExtensionsBody =>
      'Repozitoriji navode proširenja koja možete instalirati. Zalijepite adresu ili upišite kod.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Uklonit će se repozitorij i $countString proširenja instaliranih iz njega.',
      few:
          'Uklonit će se repozitorij i $countString proširenja instalirana iz njega.',
      one:
          'Uklonit će se repozitorij i $countString proširenje instalirano iz njega.',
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
      other: '$countString proširenja ostaje, ali više ne dobiva ažuriranja.',
      few: '$countString proširenja ostaju, ali više ne dobivaju ažuriranja.',
      one: '$countString proširenje ostaje, ali više ne dobiva ažuriranja.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'O ovom proširenju';

  @override
  String get extAboutScraper => 'O ovom scraperu';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Oznake iz proširenja $name ostaju.';
  }

  @override
  String get extAddHelpLink =>
      'Zalijepite adresu ili poveznicu cloudstreamrepo:// ili upišite kod.';

  @override
  String get extAddsRepositories => 'Dodaje repozitorije';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names i još $countString';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'Spremna je verzija $version. Instalirat će se kad se uključi podrška za $system.';
  }

  @override
  String extAddedBy(String name) {
    return 'Dodano iz proširenja $name';
  }

  @override
  String extOpenSite(String host) {
    return 'Otvori $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Podrška ($countString)';
  }

  @override
  String get extWindowOpening => 'Otvaranje postavki…';

  @override
  String get extWindowOpeningMessages => 'Otvaranje poruka…';

  @override
  String get extWindowNone => 'Proširenje više nema prozor s postavkama';

  @override
  String get extWindowNoMessages => 'Više nema poruka';

  @override
  String get extWindowNotOpened => 'Prozor proširenja nije se otvorio';

  @override
  String get extWindowApplying => 'Primjena postavki…';

  @override
  String get extWindowApplied => 'Postavke primijenjene';

  @override
  String get extWindowNotApplied =>
      'Spremljeno, ali se proširenje sada ne učitava';

  @override
  String get extWindowStopped => 'Prozor proširenja prestao je raditi';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Ovaj uređaj ima malo radne memorije i koristi samo 1';

  @override
  String get extFormPassword => 'Lozinka je spremljena';

  @override
  String get extFormPasswordShut =>
      'Lozinka je spremljena, ali se trenutačno ne može pročitati';

  @override
  String get extFormPasswordLost =>
      'Spremljena se lozinka više ne može pročitati';

  @override
  String get extFormPasswordReplace => 'Zamijeni';

  @override
  String get extFormPasswordRemove => 'Ukloni';

  @override
  String get extFormPasswordGoes => 'Uklanja se kad spremite';

  @override
  String get extFormPasswordEmpty =>
      'Ostavite polje prazno da biste zadržali spremljenu lozinku.';

  @override
  String get extFormNoNumber => 'Ovo nije broj';

  @override
  String get extFormNotChosen => 'Nije odabrano';

  @override
  String get extFormDefaults => 'Upotrijebi zadane vrijednosti';

  @override
  String get extFormShut =>
      'Spremljena se lozinka trenutačno ne može pročitati jer zaštićena pohrana ovog uređaja ne odgovara. Dok je tako, ovaj scraper ne radi.';

  @override
  String get extFormLost =>
      'Neke spremljene postavke ovog scrapera više se ne mogu pročitati na ovom uređaju. Scraper ne radi dok ih ponovno ne unesete i spremite.';

  @override
  String get extFormKeyShut =>
      'Spremanje nije uspjelo: zaštićena pohrana ovog uređaja ne odgovara. Vaše su promjene još ovdje. Pokušajte ponovno ili odaberite „Ipak spremi”: tada ćete morati ponovno unijeti sve ostale lozinke koje ste spremili za scrapere.';

  @override
  String get extFormUnread =>
      'Spremljene postavke ovog scrapera trenutačno se ne mogu pročitati. Ne brišu se.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. Spremljene postavke ostaju.';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapera',
      few: '$countString scrapera',
      one: '$countString scraper',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'uključeno: $countString';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'uklonjeno: $countString';
  }

  @override
  String get extNotCheckedNow => 'nije provjereno';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pretraži $countString scrapera',
      few: 'Pretraži $countString scrapera',
      one: 'Pretraži $countString scraper',
      zero: 'Pretraži scrapere',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Nema scrapera za „$query”';
  }

  @override
  String get extNothingOn =>
      'Nijedan scraper nije uključen. Otvorite repozitorij u nastavku i uključite neke.';

  @override
  String get extFirstRunScrapersTitle =>
      'Dodajte repozitorij da biste dobili scrapere';

  @override
  String get extFirstRunScrapersBody =>
      'Repozitoriji navode scrapere koje možete uključiti. Zalijepite adresu repozitorija.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ažuriranje $countString scrapera…',
      few: 'Ažuriranje $countString scrapera…',
      one: 'Ažuriranje $countString scrapera…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Izvan mreže · scraperi ostaju isti';

  @override
  String get extHubAutomaticScrapers => 'Automatsko ažuriranje';

  @override
  String get extTest => 'Testiraj';

  @override
  String get extTesting => 'Testiranje…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString izvora',
      few: '$countString izvora',
      one: '$countString izvor',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'do ${height}p';
  }

  @override
  String get extTestNone => 'Nema izvora za testni naslov';

  @override
  String get extTestNoneWhy =>
      'Scraper za malo ili regionalno web-mjesto možda ga jednostavno nema';

  @override
  String get extTestFailed => 'Test nije uspio';

  @override
  String extTestFailedWhy(String reason) {
    return 'Test nije uspio: $reason';
  }

  @override
  String get extPasswordMissing => 'Nedostaje lozinka';

  @override
  String get extPasswordMissingWhy =>
      'Ovaj uređaj ne može pročitati spremljenu lozinku. Ponovno je unesite u postavkama scrapera.';

  @override
  String extLeftOut(String name) {
    return 'Ne može raditi uz scraper $name';
  }

  @override
  String get extLeftOutWhy =>
      'Uključen može biti samo jedan od njih. Da biste koristili ovaj, drugi mora biti isključen';

  @override
  String get extBadgeOffByDefault => 'Zadano isključeno';

  @override
  String get extBadgeLimited => 'Ograničeno';

  @override
  String get extBadgeNotHere => 'Nije za ovaj uređaj';

  @override
  String get extMarkOffByDefault =>
      'Autor ga ostavlja isključenim dok ga ne uključite';

  @override
  String get extMarkLimited => 'Autor navodi da pronalazi malo izvora';

  @override
  String get extMarkNotHere =>
      'Autor ga je izradio za druge vrste uređaja, pa se ovdje ne može uključiti';

  @override
  String get extDetailFormats => 'Formati';

  @override
  String get extTurnAllOn => 'Uključi sve';

  @override
  String get extTurnAllOff => 'Isključi sve';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapera uključeno',
      few: '$countString scrapera uključena',
      one: '$countString scraper uključen',
      zero: 'Svi su već bili uključeni',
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
      other: '$countString scrapera isključeno',
      few: '$countString scrapera isključena',
      one: '$countString scraper isključen',
      zero: 'Svi su već bili isključeni',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Scraperi ovog repozitorija uklanjaju se s uređaja, zajedno s postavkama i lozinkama. Postavke koje koristi i scraper iz nekog drugog repozitorija ostaju.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Uključeno je $countString scrapera ovog repozitorija.',
      few: 'Uključena su $countString scrapera ovog repozitorija.',
      one: 'Uključen je $countString scraper ovog repozitorija.',
      zero: 'Nijedan scraper ovog repozitorija nije uključen.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Zalijepite adresu manifesta Nuvio repozitorija.';

  @override
  String get extAddFieldAddress => 'Adresa repozitorija';

  @override
  String get libraryFolderLost =>
      'Spremit će se među datoteke aplikacije SkyStream. Aplikacija više ne može koristiti vašu raniju mapu za preuzimanja.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Prijenos postavki nije uspio.',
      'secrets': 'Prijenos podataka za prijavu nije uspio.',
      'history': 'Prijenos povijesti gledanja nije uspio.',
      'library': 'Prijenos oznaka nije uspio.',
      'downloads': 'Prijenos preuzimanja nije uspio.',
      'extensionData':
          'Prijenos podataka koje su spremila proširenja nije uspio.',
      'extensions': 'Prijenos proširenja nije uspio.',
      'other': 'Prijenos dijela knjižnice nije uspio.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Pokušajte ponovno ili preskočite ovaj dio. Ostaje na ovom uređaju.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Zaustavilo se na postavkama.',
      'secrets': 'Zaustavilo se na podacima za prijavu.',
      'history': 'Zaustavilo se na povijesti gledanja.',
      'library': 'Zaustavilo se na oznakama.',
      'downloads': 'Zaustavilo se na preuzimanjima.',
      'extensionData': 'Zaustavilo se na podacima koje su spremila proširenja.',
      'extensions': 'Zaustavilo se na proširenjima.',
      'other': 'Zaustavilo se na dijelu knjižnice.',
    });
    return '$_temp0 Pokušajte ponovno ili preskočite ovaj dio. Ostaje na ovom uređaju.';
  }

  @override
  String get migrationStoppedAgain =>
      'Pokušajte ponovno ili preskočite ostatak. Ostaje na ovom uređaju.';

  @override
  String get migrationNoRoom => 'Na ovom uređaju više nema prostora.';

  @override
  String get migrationNoRoomHint =>
      'Oslobodite malo prostora pa pokušajte ponovno. Ili odmah otvorite SkyStream: novi pokušaj slijedi pri sljedećem pokretanju.';

  @override
  String get migrationNoRoomOnly =>
      'Oslobodite malo prostora pa pokušajte ponovno.';

  @override
  String get migrationNotRead => 'Ažuriranje knjižnice nije dovršeno.';

  @override
  String get migrationNotReadHint =>
      'Pokušajte ponovno. Ili odmah otvorite SkyStream: novi pokušaj slijedi pri sljedećem pokretanju.';

  @override
  String get migrationTryAgain => 'Pokušaj ponovno';

  @override
  String get migrationContinue => 'Preskoči dio';

  @override
  String get migrationContinueRest => 'Preskoči ostatak';

  @override
  String get migrationNotNow => 'Ne sada';

  @override
  String get importNewsTitle => 'Neki podaci iz stare verzije nisu preneseni';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Postavke',
      'secrets': 'Podaci za prijavu',
      'history': 'Povijest gledanja',
      'library': 'Oznake',
      'downloads': 'Preuzimanja',
      'extensionData': 'Podaci koje su spremila proširenja',
      'extensions': 'Proširenja',
      'other': 'Dio knjižnice',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'Podaci stare verzije još su na ovom uređaju. Pokušajte ponovno sada ili kasnije: $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count proširenja treba ponovno instalirati',
      few: '$count proširenja treba ponovno instalirati',
      one: '$count proširenje treba ponovno instalirati',
    );
    return '$_temp0: otvorite $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Ako ste prije bili prijavljeni na usluge za praćenje gledanja, prijavite se ponovno: $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Vaša proširenja nemaju stranicu za karticu „Početna”. Pronađite naslove na karticama „Istraži” ili „Pretraživanje”.';

  @override
  String get extAddonsTitle => 'Vaši dodaci';

  @override
  String get extAddonsOrder =>
      'Pretražuju se ovim redom. Podaci o naslovu dolaze iz prvog koji ih ima.';

  @override
  String get extAddonsNone =>
      'Još nema dodataka. Dodajte ga pomoću adrese ili odaberite neki u nastavku.';

  @override
  String get extAddonLink => 'Poveznica dodatka';

  @override
  String get extAddonHelp =>
      'Zalijepite adresu dodatka ili njegovu poveznicu stremio://. Ako ste dodatak postavili na njegovu web-mjestu, kopirajte poveznicu s gumba „Install”.';

  @override
  String get extAddonCatalogs => 'Katalozi';

  @override
  String extAddonAnswered(String when) {
    return 'Zadnji odgovor: $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Nema odgovora ($when): $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Nije postavljeno';

  @override
  String get extAddonOffHelps =>
      'Isključeno. I dalje daje detalje i pretraživanje drugim dodacima.';

  @override
  String get extAddonSetUp => 'Postavi';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Postavi $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Postavite ga na telefonu ili računalu na adresi $host, a zatim dodajte poveznicu koju dobijete.';
  }

  @override
  String get extAddonConfigure => 'Postavi u pregledniku';

  @override
  String get extAddonAgain => 'Dodaj ponovno';

  @override
  String extAddonAgainNamed(String name) {
    return 'Ponovno dodaj $name';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Prioritet $place od $count';
  }

  @override
  String get extAddonMoveUp => 'Pomakni gore';

  @override
  String get extAddonMoveDown => 'Pomakni dolje';

  @override
  String get extAddonCheck => 'Provjeri ovaj dodatak';

  @override
  String get extAddonHelps => 'Pomoć drugim dodacima';

  @override
  String get extAddonHelpsLine =>
      'Daje detalje i pretraživanje ondje gdje ih drugi dodaci nemaju. Bez toga se neki naslovi neće otvoriti.';

  @override
  String get extAddonRemoveBody =>
      'Katalozi i izvori ovog dodatka nestaju. Vaše oznake iz njega ostaju i otvaraju se ako te naslove ima neki drugi dodatak.';

  @override
  String get extAddonRemoveHelps =>
      'I dalje daje detalje i pretraživanje drugim dodacima.';

  @override
  String extAddonReplaced(String name) {
    return 'Ažurirano: $name. Nova konfiguracija zamijenila je staru.';
  }

  @override
  String get extAddonServer => 'Poslužitelj';

  @override
  String get extAddonGives => 'Što nudi';

  @override
  String get extAddonAbout => 'O ovom dodatku';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pretraži $count dodataka',
      few: 'Pretraži $count dodatka',
      one: 'Pretraži $count dodatak',
      zero: 'Potraži dodatak',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Nema dodatka za „$query”';
  }

  @override
  String get extAboutCinemeta =>
      'Popisi filmova i serija usluge Stremio, s detaljima';

  @override
  String get extAboutOpenSubtitles => 'Titlovi na mnogim jezicima';

  @override
  String get extDiscoverTitle => 'Otkrij';

  @override
  String extDiscoverFailed(String reason) {
    return 'Popis „Otkrij” nije se učitao: $reason';
  }

  @override
  String get extDiscoverEmpty => 'Popis usluge Stremio trenutačno je prazan.';

  @override
  String get extDiscoverOffline =>
      'Niste na mreži. Pokušajte ponovno kad se povežete.';

  @override
  String get extDiscoverUnread =>
      'Popis usluge Stremio ne može se pročitati. Pokušajte ponovno kasnije.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Dodatak $done/$total: provjera…',
      few: 'Dodatak $done/$total: provjera…',
      one: 'Dodatak $done/$total: provjera…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Izvan mreže · dodaci trebaju vezu';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nije provjereno $count dodataka',
      few: 'Nisu provjerena $count dodatka',
      one: 'Nije provjeren $count dodatak',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Automatsko ažuriranje';

  @override
  String get extUpdateWebView => 'Ažuriraj WebView';

  @override
  String get libraryAllDownloads => 'Sva preuzimanja';

  @override
  String extHomeShows(String name) {
    return 'Početna sada prikazuje pružatelja $name';
  }

  @override
  String get extAddonOnExplore => 'Njegovi su katalozi na kartici „Istraži”';

  @override
  String get extensionPageAsks => 'Web-stranica';

  @override
  String get extListInstalled => 'Sve što je instalirano';

  @override
  String get extReposInUse => 'U upotrebi';

  @override
  String get extReposMore => 'Ostali repozitoriji';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pretraži $countString repozitorija',
      few: 'Pretraži $countString repozitorija',
      one: 'Pretraži $countString repozitorij',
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

    return 'Instalirano: $countString od $totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Uključeno: $countString od $totalString';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service ne prihvaća vaš ključ. Ponovno ga unesite: $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service ne prihvaća vaše ime ili lozinku. Ponovno ih unesite: $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Praćeni popisi';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Sada u kvaliteti $quality. Veza je prespora za kvalitetu $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Sada iz izvora $source. Izvor $before učitavao se presporo.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Ovaj se izvor učitava presporo. Drugi: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Reproduciraj na uređaju $name';
  }

  @override
  String playOnSent(String name) {
    return 'Poslano na uređaj $name';
  }

  @override
  String playOnNotReached(String name) {
    return 'Uređaj $name ne odgovara. Otvorite SkyStream na njemu; oba uređaja moraju biti na istoj Wi-Fi mreži.';
  }

  @override
  String playOnRefused(String name) {
    return 'Na uređaju $name nije bilo moguće otvoriti ovaj naslov.';
  }

  @override
  String get phoneRemote => 'Telefon kao daljinski upravljač';

  @override
  String get phoneRemoteLineHere =>
      'Upravljajte aplikacijom SkyStream na ovom uređaju pomoću telefona';

  @override
  String get phoneRemoteLinePhone =>
      'Upravljajte aplikacijom SkyStream na TV-u ili računalu';

  @override
  String get remoteAllow =>
      'Dopusti telefonima upravljanje aplikacijom SkyStream';

  @override
  String get remoteAllowLine => 'Putem kućne mreže, bez interneta';

  @override
  String get remoteStepNetwork => 'Povežite telefon s istom kućnom mrežom.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'Na telefonu otvorite SkyStream, a zatim $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Ondje odaberite uređaj $name i upišite ovaj kod:';
  }

  @override
  String get remoteScan => 'Ili ovaj kod skenirajte kamerom telefona.';

  @override
  String get remoteQrCode => 'QR kod za povezivanje telefona';

  @override
  String remoteAddressHere(String address) {
    return 'Telefon ne pronalazi ovaj uređaj? Na telefonu upišite ovu adresu: $address';
  }

  @override
  String get remoteCodeSpent => 'Upisano je previše pogrešnih kodova.';

  @override
  String get remotePhones => 'Telefoni';

  @override
  String get remotePhoneUnnamed => 'Telefon';

  @override
  String get remoteForgetPhone =>
      'Telefon neće moći upravljati aplikacijom SkyStream na ovom uređaju dok ga ponovno ne povežete.';

  @override
  String get remoteForgetDevice =>
      'Ovaj telefon neće moći upravljati tim uređajem dok ih ponovno ne povežete.';

  @override
  String get remoteNotSeen =>
      'Telefoni ne mogu sami pronaći ovaj uređaj. Upišite njegovu adresu na telefonu.';

  @override
  String get remoteNotAllowed =>
      'SkyStream nema dopuštenje za traženje uređaja na vašoj mreži. Dopustite to u postavkama ovog uređaja, u odjeljku „Lokalna mreža”.';

  @override
  String get remoteNotOpened =>
      'Uključivanje daljinskog upravljanja nije uspjelo.';

  @override
  String get remoteNoNetwork => 'Ovaj uređaj nije na kućnoj mreži.';

  @override
  String get remoteWindows =>
      'Nijedan se telefon ne može povezati? Postavite ovu mrežu u sustavu Windows kao privatnu. Ako to nije dovoljno, administrator mora dopustiti SkyStream u vatrozidu.';

  @override
  String get remoteYourDevices => 'Vaši uređaji';

  @override
  String get remoteNearby => 'Na ovoj mreži';

  @override
  String get remoteLooking => 'Traženje TV uređaja i računala…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'Na TV-u ili računalu otvorite SkyStream, a zatim $settings › $page i uključite tu mogućnost. Oba uređaja moraju biti na istoj Wi-Fi mreži. Na mrežama koje uređaje drže odvojenima, primjerice u hotelima, to ne radi.';
  }

  @override
  String get remoteTypeAddress => 'Upiši adresu';

  @override
  String get remoteTypeAddressLine =>
      'Nalazi se na TV-u ili računalu, ispod koda';

  @override
  String get remoteAddress => 'Adresa';

  @override
  String get remoteAddressWrong => 'To nije adresa na kućnoj mreži';

  @override
  String get remoteNobodyThere => 'SkyStream ne odgovara na ovoj adresi';

  @override
  String remoteCodeHelp(String name) {
    return 'Upišite šest znamenki koje prikazuje uređaj $name.';
  }

  @override
  String get remoteConnect => 'Poveži';

  @override
  String remoteInvite(String name) {
    return 'Povezati ovaj telefon s uređajem $name?';
  }

  @override
  String get remoteInviteBody =>
      'Telefon će ondje moći upravljati aplikacijom SkyStream.';

  @override
  String remoteInviteKnown(String name) {
    return 'Uređaj $name već je povezan. Povežite ga ponovno samo ako je kod s njegova zaslona upravo skeniran.';
  }

  @override
  String get remoteWrongCode =>
      'Kod nije točan. Pogledajte zaslon i upišite ga ponovno.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return 'Uređaj $name sada ne prikazuje kod. Ondje otvorite $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return 'Uređaj $name upravo se povezuje s drugim telefonom. Pokušajte ponovno za trenutak.';
  }

  @override
  String remoteForgotten(String name) {
    return 'Uređaj $name više ne poznaje ovaj telefon. Ponovno ih povežite.';
  }

  @override
  String remoteVersions(String name) {
    return 'Ažurirajte SkyStream na ovom telefonu i na uređaju $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Povezivanje s uređajem $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Reproducira se na uređaju $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Traženje naslova „$title”…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'Naslova „$title” nema ni u jednom vašem proširenju.';
  }

  @override
  String get remoteButtons => 'Tipke';

  @override
  String get remoteKeyboard => 'Tipkovnica';

  @override
  String remoteTypeOn(String name) {
    return 'Tekst za uređaj $name';
  }

  @override
  String get remoteTypeHidden =>
      'Tekst koji je ondje već upisan ovdje se ne prikazuje.';

  @override
  String get remoteUp => 'Gore';

  @override
  String get remoteDown => 'Dolje';

  @override
  String get profiles => 'Profili';

  @override
  String get profilesLine => 'Svatko sa svojom poviješću i oznakama';

  @override
  String get profilesNote =>
      'Svaki profil ima svoju povijest, oznake i račune za praćenje gledanja.';

  @override
  String get profilesSwitch =>
      'Za promjenu profila pritisnite sliku na vrhu stranice „Početna”.';

  @override
  String get profileSwitch => 'Promijeni profil';

  @override
  String get profileWho => 'Tko gleda?';

  @override
  String get profileAdd => 'Dodaj profil';

  @override
  String get profilesEdit => 'Uredi profile';

  @override
  String get profileEdit => 'Uredi profil';

  @override
  String get profileFirst => 'Profil 1';

  @override
  String profileLocked(String name) {
    return '$name, potreban je PIN';
  }

  @override
  String get profileName => 'Ime';

  @override
  String get profileNameNeeded => 'Upišite ime';

  @override
  String profileNameLong(int count) {
    return 'Najviše $count znakova';
  }

  @override
  String profilesFull(int count) {
    return 'Na ovom uređaju može biti najviše $count profila';
  }

  @override
  String get profilePin => 'PIN';

  @override
  String get profilePinAsked => 'Potreban pri otvaranju ovog profila';

  @override
  String get profilePinChange => 'Promijeni PIN';

  @override
  String profilePinOf(String name) {
    return 'PIN za profil $name';
  }

  @override
  String get profilePinChoose => 'Odaberite PIN';

  @override
  String get profilePinAgain => 'Upišite ga još jednom';

  @override
  String get profilePinDiffers =>
      'PIN-ovi se ne podudaraju. Odaberite ponovno.';

  @override
  String get profilePinNote => 'Četiri znamenke';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pogrešan PIN. Preostalo je $count pokušaja',
      few: 'Pogrešan PIN. Preostala su $count pokušaja',
      one: 'Pogrešan PIN. Preostao je $count pokušaj',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Previše pogrešnih PIN-ova. Pokušajte ponovno za $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$count od $all znamenki';
  }

  @override
  String get profilePinDelete => 'Izbriši posljednju znamenku';

  @override
  String get profilePinForgot => 'Zaboravljen PIN?';

  @override
  String profileForgetTitle(String name) {
    return 'Ukloniti profil $name s ovog uređaja?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Isprazniti profil $name na ovom uređaju?';
  }

  @override
  String get profileForgetBody =>
      'Zaboravljeni PIN nije moguće prikazati ni preskočiti. Time se s ovog uređaja brišu povijest profila, njegove oznake, statusi „Pogledano” i podaci za prijavu na usluge za praćenje gledanja.';

  @override
  String get profileForget => 'Ukloni';

  @override
  String get profileEmpty => 'Isprazni';

  @override
  String get profileDelete => 'Izbriši profil';

  @override
  String profileDeleteTitle(String name) {
    return 'Izbrisati profil $name?';
  }

  @override
  String get profilesResetOthers =>
      'Ostali profili na ovom uređaju brišu se sa svime što je u njima.';

  @override
  String get profileDeleteBody =>
      'Time se brišu povijest profila, njegove oznake, statusi „Pogledano” i podaci za prijavu na usluge za praćenje gledanja, također i na vašim drugim uređajima ako su sinkronizirani.';

  @override
  String get profileKeptApart => 'Čuva se zasebno';

  @override
  String get profileOwnHistory => 'Povijest, oznake, statusi „Pogledano”';

  @override
  String get profileOwnHistoryNote => 'Svaki profil ima svoje';

  @override
  String get profileOwnTrackers => 'Računi za praćenje gledanja';

  @override
  String get profileShared =>
      'Proširenja, preuzimanja i postavke aplikacije zajednički su svima na ovom uređaju.';

  @override
  String get profilePinIsALock =>
      'PIN ne dopušta drugima da otvore profil. Ništa ne šifrira.';

  @override
  String get profileFaceSmile => 'Osmijeh';

  @override
  String get profileFaceLaugh => 'Smijeh';

  @override
  String get profileFaceShades => 'Sunčane naočale';

  @override
  String get profileFaceSurprise => 'Iznenađenje';

  @override
  String get profileFaceSquint => 'Čvrsto zatvorene oči';

  @override
  String get profileFaceWink => 'Namigivanje';

  @override
  String get profileFaceSleep => 'Spavanje';

  @override
  String get profileFaceTongue => 'Isplažen jezik';

  @override
  String get backupAndSync => 'Sigurnosna kopija i sinkronizacija';

  @override
  String get backupAndSyncLine =>
      'Spremite svoje podatke u datoteku ili ih vratite iz nje';

  @override
  String get backupAndSyncLineBoth =>
      'Vaši podaci na svim vašim uređajima ili u datoteci';

  @override
  String get backup => 'Sigurnosna kopija';

  @override
  String get backupSave => 'Nova sigurnosna kopija';

  @override
  String get backupSaveLine =>
      'Povijest, oznake, proširenja i postavke u jednoj datoteci';

  @override
  String get backupRestoreFrom => 'Vrati iz datoteke';

  @override
  String get backupRestoreFromLine => 'Najprije ćete vidjeti što je u njoj';

  @override
  String get backupUndo => 'Poništi posljednje vraćanje';

  @override
  String get backupUndoLine => 'Moguće do zatvaranja aplikacije SkyStream';

  @override
  String get backupProtect => 'Zaštiti lozinkom';

  @override
  String get backupOpenNote =>
      'Datoteku može pročitati svatko tko je ima. Zato u njoj neće biti vaših podataka za prijavu, API ključeva, adresa dodataka ni onoga što su proširenja spremila.';

  @override
  String get backupSealedNote =>
      'U datoteku ide sve, i vaši podaci za prijavu. Bez lozinke je nitko ne može otvoriti. Lozinku nije moguće resetirati.';

  @override
  String get backupPasswordAgain => 'Ponovite lozinku';

  @override
  String backupPasswordShort(int count) {
    return 'Najmanje $count znakova';
  }

  @override
  String get backupPasswordDiffers => 'Lozinke se ne podudaraju';

  @override
  String get backupNobody => 'Odaberite barem jedan profil';

  @override
  String get backupSaveShort =>
      'Neke podatke za prijavu ili ključeve nije bilo moguće pročitati i nema ih u datoteci.';

  @override
  String get backupSaved => 'Sigurnosna kopija spremljena';

  @override
  String get backupSaveFailed => 'Spremanje sigurnosne kopije nije uspjelo';

  @override
  String backupNoneFound(String folder) {
    return 'SkyStream ne vidi nijednu sigurnosnu kopiju u mapi $folder';
  }

  @override
  String get backupOtherFile => 'Odaberi drugu datoteku';

  @override
  String get backupNoWindow => 'Ovaj uređaj nema prozor za odabir datoteke.';

  @override
  String get backupNotOne =>
      'Ova datoteka nije sigurnosna kopija aplikacije SkyStream.';

  @override
  String get backupNewer =>
      'Ova je sigurnosna kopija iz novije verzije aplikacije SkyStream. Najprije ažurirajte aplikaciju.';

  @override
  String get backupDamaged =>
      'Ova je sigurnosna kopija oštećena ili nepotpuna.';

  @override
  String get backupTooLarge => 'Ovo je preveliko za sigurnosnu kopiju.';

  @override
  String get backupOpenHelp =>
      'Ova je sigurnosna kopija zaštićena. Upišite lozinku s kojom je spremljena.';

  @override
  String get backupOpen => 'Otvori sigurnosnu kopiju';

  @override
  String get backupWrongPassword => 'To nije lozinka ove sigurnosne kopije';

  @override
  String get backupRestore => 'Vrati';

  @override
  String backupFrom(String system, String date) {
    return 'Sigurnosna kopija aplikacije SkyStream iz sustava $system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'Sigurnosna kopija aplikacije SkyStream, $date';
  }

  @override
  String get backupTrust =>
      'Vraćajte samo vlastitu sigurnosnu kopiju ili onu kojoj vjerujete.';

  @override
  String get backupHistory => 'Povijest i statusi „Pogledano”';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count naslova',
      few: '$count naslova',
      one: '$count naslov',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count epizoda',
      few: '$count epizode',
      one: '$count epizoda',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repozitorija',
      few: '$count repozitorija',
      one: '$count repozitorij',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Reproduktor, titlovi, mreža i drugo';

  @override
  String get backupAccountsHold => 'Podaci za prijavu, lozinke i API ključevi';

  @override
  String get backupAccountsNone => 'Samo u sigurnosnoj kopiji s lozinkom';

  @override
  String get backupNone => 'Nema u ovoj sigurnosnoj kopiji';

  @override
  String get backupHere => 'Trenutačni podaci na ovom uređaju';

  @override
  String get backupKeep => 'Zadrži i dodaj';

  @override
  String get backupKeepNote =>
      'Sve što je ovdje ostaje. Ako nešto postoji na oba mjesta, vrijedi novije.';

  @override
  String get backupReplace => 'Zamijeni';

  @override
  String get backupNotWhole =>
      'Dio ove datoteke nedostaje ili se ne može pročitati. Zato se može samo dodati onome što je ovdje i ništa se ne zamjenjuje.';

  @override
  String get backupReplaceNote =>
      'Ono što odaberete postaje onakvo kakvo je u sigurnosnoj kopiji. Ono čega u njoj nema briše se s ovog uređaja.';

  @override
  String get backupReplaceTitle => 'Zamijeniti ono što je ovdje?';

  @override
  String get backupCanUndo =>
      'To možete poništiti do zatvaranja aplikacije SkyStream.';

  @override
  String get backupRestored => 'Sigurnosna kopija vraćena';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Dodano je $count stavki',
      few: 'Dodane su $count stavke',
      one: 'Dodana je $count stavka',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Promijenjeno je $count stavki',
      few: 'Promijenjene su $count stavke',
      one: 'Promijenjena je $count stavka',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Izbrisano je $count stavki',
      few: 'Izbrisane su $count stavke',
      one: 'Izbrisana je $count stavka',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Sve je već bilo ovdje.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stavki nije bilo moguće pročitati.',
      few: '$count stavke nije bilo moguće pročitati.',
      one: '$count stavku nije bilo moguće pročitati.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Ponovno ručno dodajte ove repozitorije i dodatke jer njihovih adresa nema u datoteci: $names';
  }

  @override
  String get backupStartsAnew =>
      'SkyStream će se sada ponovno pokrenuti kako bi podaci za prijavu počeli vrijediti.';

  @override
  String get backupRestoreFailed =>
      'Nije vraćeno sve. Pokušajte ponovno ili to poništite u odjeljku „Sigurnosna kopija i sinkronizacija”.';

  @override
  String get backupUndoTitle => 'Poništiti posljednje vraćanje?';

  @override
  String get backupUndoBody =>
      'Ono što je sigurnosna kopija dodala ili promijenila vraća se u prijašnje stanje. Vaše kasnije promjene ostaju. Instalirana proširenja također ostaju.';

  @override
  String get backupUndoKeepsAccounts =>
      'Podaci za prijavu ostaju kakvi su sada jer ih prije vraćanja nije bilo moguće sve pročitati.';

  @override
  String get backupUndone => 'Vraćanje poništeno';

  @override
  String get collections => 'Zbirke';

  @override
  String get collectionsAllBookmarks => 'Sve oznake';

  @override
  String get collectionNew => 'Nova zbirka';

  @override
  String get collectionAdd => 'Dodaj u zbirku';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count naslova',
      few: '$count naslova',
      one: '$count naslov',
      zero: 'Još nema naslova',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Naziv';

  @override
  String collectionNameFault(int count) {
    return 'Upišite naziv od najviše $count znakova.';
  }

  @override
  String get collectionRename => 'Preimenuj';

  @override
  String get collectionChangeOrder => 'Promijeni redoslijed';

  @override
  String get collectionOrderByRemote =>
      'Pritisnite OK da biste uhvatili naslov, pomaknite ga strelicama pa ponovno pritisnite OK.';

  @override
  String get fieldPressOk => 'Pritisnite OK za upis';

  @override
  String get collectionOrderByHand =>
      'Povucite naslove u redoslijed koji želite.';

  @override
  String collectionPlace(int number, int count) {
    return '$number od $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Izbrisati zbirku „$name”?';
  }

  @override
  String get collectionDeleteKeeps => 'Naslovi iz nje ostaju u oznakama.';

  @override
  String get collectionTakeOut => 'Ukloni iz ove zbirke';

  @override
  String collectionAdded(String name) {
    return 'Dodano u zbirku „$name”';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Uklonjeno iz zbirke „$name”';
  }

  @override
  String get collectionEmpty =>
      'Za dodavanje naslova odaberite „Dodaj u zbirku” u njegovu izborniku.';

  @override
  String get sync => 'Sinkronizacija';

  @override
  String get syncLine =>
      'Povijest, oznake, statusi „Pogledano”, proširenja i postavke. Sve se šifrira prije nego što napusti ovaj uređaj.';

  @override
  String get syncLater =>
      'Poslužitelj trenutačno nije dostupan. Aplikacija će sama pokušati ponovno.';

  @override
  String get syncWaiting =>
      'Povezano. Otvorite SkyStream i na svojem drugom uređaju kako bi njegovi podaci mogli stići ovamo.';

  @override
  String get syncGone =>
      'Sinkronizacija je završila: prekinuta je na drugom uređaju ili se ovaj uređaj dugo nije koristio. Ono što je ovdje ostaje. Za nastavak ponovno uključite sinkronizaciju ili upišite kod.';

  @override
  String get syncTooOld =>
      'Na drugom je uređaju novija verzija aplikacije SkyStream. Ažurirajte aplikaciju i na ovom uređaju kako bi se sinkronizacija nastavila.';

  @override
  String get syncStuck =>
      'Sinkronizacija se ne može nastaviti: spremište lozinki na ovom uređaju je zaključano ili više nema prostora. Aplikacija će sama pokušati ponovno.';

  @override
  String get syncHeld =>
      'Sinkronizacija je pauzirana jer se SkyStream prošli put nije ispravno pokrenuo. Zatvorite aplikaciju, ponovno je otvorite pa pokušajte još jednom.';

  @override
  String get syncNotKept =>
      'Ovaj uređaj nije mogao spremiti ključ za sinkronizaciju. Njegovo spremište lozinki možda je zaključano: otključajte ga ili ponovno pokrenite uređaj, a zatim pokušajte opet.';

  @override
  String get syncKeyUnprotected =>
      'Zaštićena pohrana ovog uređaja ne prima ključ za sinkronizaciju iz aplikacije SkyStream, pa se čuva u datoteci s postavkama aplikacije. Tko pročita tu datoteku, a na Macu to mogu i drugi programi, može vidjeti i mijenjati ono što vaši uređaji dijele.';

  @override
  String get syncYourDevices => 'Vaši uređaji';

  @override
  String syncSynced(String when) {
    return 'Sinkronizirano $when';
  }

  @override
  String get syncThisDevice => 'Ovaj uređaj';

  @override
  String get syncPhone => 'Telefon';

  @override
  String get syncTablet => 'Tablet';

  @override
  String get syncTv => 'TV';

  @override
  String get syncComputer => 'Računalo';

  @override
  String get syncAdd => 'Dodaj uređaj';

  @override
  String get syncAddLine => 'Prikazuje kod za skeniranje ili upisivanje';

  @override
  String get syncPicture => 'QR kod, a pokraj njega isti kod za upisivanje';

  @override
  String get syncScan => 'Skenirajte ovaj QR kod drugim uređajem';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Ili ondje otvorite $settings › $page › $enter i upišite ovaj kod:';
  }

  @override
  String get syncOnce => 'Vrijedi samo jednom, sljedećih 10 minuta';

  @override
  String get syncRanOut => 'Ovaj je kod istekao.';

  @override
  String syncCame(String name) {
    return 'Uređaj $name je povezan';
  }

  @override
  String get syncEnter => 'Upiši kod';

  @override
  String get syncEnterLine => 'S uređaja na kojem su vaši podaci';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'Na uređaju na kojem su vaši podaci otvorite $settings › $page › $add. Ovdje upišite kod koji se ondje prikaže.';
  }

  @override
  String get syncConnecting => 'Povezivanje… Može potrajati nekoliko sekundi.';

  @override
  String get syncCodeShort => 'Kod ima 12 znakova: slova i brojke';

  @override
  String get syncCodeWrong =>
      'Ovaj kod ne radi ili više ne vrijedi. Svaki kod vrijedi samo jednom, 10 minuta: prikažite novi na drugom uređaju.';

  @override
  String get syncTooMany =>
      'Previše pokušaja s vaše mreže. Pričekajte sat vremena pa pokušajte ponovno.';

  @override
  String get syncTooManyToday =>
      'Previše pokušaja s vaše mreže za danas. Pokušajte ponovno sutra.';

  @override
  String get syncFull =>
      'Na poslužitelju trenutačno nema mjesta za nove uređaje. Pokušajte ponovno neki drugi dan.';

  @override
  String get syncUnreachable =>
      'Poslužitelj nije dostupan. Provjerite vezu ili pokušajte ponovno kasnije. Ništa nije promijenjeno.';

  @override
  String get syncAskTitle =>
      'Dijeliti podatke s uređajima povezanima s ovim kodom?';

  @override
  String get syncAskShared =>
      'Od sada će ovaj uređaj i uređaji povezani s kodom međusobno dijeliti povijest, oznake, statuse „Pogledano”, profile, proširenja i postavke.';

  @override
  String get syncAskHistories =>
      'Povijest s ovog uređaja i povijest s ostalih spajaju se i više ih nije moguće razdvojiti.';

  @override
  String syncAskProfile(String name) {
    return 'Profil $name i prvi profil na ostalim uređajima postaju jedan profil. Njihove se povijesti spajaju i više ih nije moguće razdvojiti.';
  }

  @override
  String get syncAskStays =>
      'Podaci za prijavu, ključevi, lozinke i preuzimanja ostaju na ovom uređaju.';

  @override
  String get syncAskOwn =>
      'Nastavite samo ako je ovaj kod na vašem vlastitom uređaju koji je pred vama. Ako vam ga je netko poslao, ta bi osoba vidjela što gledate i mogla bi to mijenjati, a njezina bi proširenja stigla na ovaj uređaj.';

  @override
  String get syncConnect => 'Poveži';

  @override
  String get syncJoined =>
      'Povezano. Podaci s vaših drugih uređaja stižu u pozadini.';

  @override
  String get syncAlready => 'Ovaj se uređaj već sinkronizira s drugima';

  @override
  String syncAlreadyLine(String sync) {
    return 'Da biste ga povezali s drugim uređajima, ovdje najprije isključite mogućnost „$sync”.';
  }

  @override
  String get syncOffTitle => 'Isključiti sinkronizaciju?';

  @override
  String get syncOffLine =>
      'Ono što je na ovom uređaju ostaje ovdje, a ostali uređaji nastavljaju bez njega. Sinkronizaciju možete i prekinuti na svim uređajima: tada se briše ono što čuva poslužitelj.';

  @override
  String get syncOffHere => 'Samo ovdje';

  @override
  String get syncOffAll => 'Na svim uređajima';

  @override
  String get syncAddons => 'Za ručno dodavanje';

  @override
  String syncAddonsBody(String page, String names) {
    return 'Njihove adrese mogu sadržavati osobni ključ pa se ne sinkroniziraju. Dodajte ih u odjeljku $page: $names';
  }

  @override
  String get backupOthersToo =>
      'Promijenit će se i vaši drugi uređaji koji se sinkroniziraju s ovim.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Za prijenos podataka na drugi uređaj jednostavnija je mogućnost „$sync”: za to ne treba datoteka.';
  }

  @override
  String get settingsResetEndsSync =>
      'Sinkronizacija završava na ovom uređaju. Vaši drugi uređaji zadržavaju ono što imaju.';

  @override
  String get backupUndoConfirm => 'Poništi vraćanje';

  @override
  String get discordStatus => 'Status na Discordu';

  @override
  String get discordStatusLine =>
      'Pokazuje prijateljima na Discordu što gledate';

  @override
  String get forYou => 'Za vas';

  @override
  String get forYouLine =>
      'Odjeljak na početnoj, odabran prema onome što gledate i vašim oznakama';

  @override
  String get notInterested => 'Ne zanima me';

  @override
  String accountPageHelpOpen(String service) {
    return 'Otvorite stranicu usluge $service i ondje dopustite pristup aplikaciji SkyStream.';
  }

  @override
  String get accountPageHelpTv =>
      'Skenirajte QR kod telefonom ili na bilo kojem uređaju otvorite adresu. Zatim ondje dopustite pristup aplikaciji SkyStream.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Preglednik se nije otvorio. Otvorite $address na bilo kojem uređaju.';
  }

  @override
  String get accountTmdbKeeps =>
      'Vaš popis za gledanje i vaše ocjene ostaju na usluzi TMDB.';

  @override
  String get tmdbWatchlist => 'TMDB popis za gledanje';

  @override
  String get tmdbWatchlistAdd => 'Dodaj na TMDB popis za gledanje';

  @override
  String get tmdbWatchlistRemove => 'Ukloni s TMDB popisa za gledanje';

  @override
  String get tmdbWatchlistEmpty =>
      'Za dodavanje naslova odaberite „Dodaj na TMDB popis za gledanje” u njegovu izborniku.';

  @override
  String get tmdbRate => 'Ocijeni na TMDB-u';

  @override
  String get tmdbRatingRemove => 'Ukloni ocjenu';

  @override
  String get tmdbRatingRemoved => 'Ocjena uklonjena';

  @override
  String tmdbStars(int count) {
    return '$count od 10 zvjezdica';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Sada je sve ovdje';

  @override
  String get importNewsNotThisTime => 'Ni ovaj put nije uspjelo';

  @override
  String get importNewsStartsAnew =>
      'SkyStream će se sada ponovno pokrenuti kako bi prikazao ono što je preneseno.';

  @override
  String get titleOfflineSaved => 'Izvan mreže · prikazuju se vaša preuzimanja';

  @override
  String get server => 'Poslužitelj';

  @override
  String get serverLineOurs =>
      'Sinkronizacija i zajedničke projekcije idu preko poslužitelja aplikacije SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'Sinkronizacija i zajedničke projekcije idu preko poslužitelja $server';
  }

  @override
  String get serverLineNone =>
      'Za sinkronizaciju i zajedničke projekcije: vlastiti poslužitelj';

  @override
  String get serverHelp =>
      'SkyStream šifrira sve podatke prije nego što napuste ovaj uređaj. Ako ne želite upotrebljavati poslužitelj aplikacije SkyStream, možete besplatno postaviti vlastiti na internet.';

  @override
  String get serverGuide => 'Kako postaviti vlastiti';

  @override
  String get serverUse => 'Upotrijebi ovaj poslužitelj';

  @override
  String get serverUseOurs => 'Upotrijebi poslužitelj aplikacije SkyStream';

  @override
  String get serverWantsHttps =>
      'Izvan kućne mreže adresa mora počinjati s https://.';

  @override
  String get serverNotReached =>
      'Poslužitelj ne odgovara. Provjerite adresu i vezu.';

  @override
  String get serverOther =>
      'Na toj adresi postoji nešto, ali nije poslužitelj za SkyStream.';

  @override
  String get serverUnready =>
      'Ovaj poslužitelj nije potpuno postavljen ili je prestar. Ponovno pokrenite njegovo postavljanje na računalu.';

  @override
  String get serverMoveTitle =>
      'Napustiti sadašnju sinkronizaciju ovog uređaja?';

  @override
  String get serverMoveBody =>
      'Ovaj uređaj započinje novu sinkronizaciju preko drugog poslužitelja. Ono što je na ovom uređaju ostaje. Vaši ostali uređaji nastavljaju zajedno bez njega. Nakon toga ih dodajte u novu sinkronizaciju.';

  @override
  String syncAskServer(String server) {
    return 'Sinkronizacija ostalih uređaja ide preko poslužitelja $server, a ne preko poslužitelja aplikacije SkyStream. Ovaj će uređaj tada također upotrebljavati taj poslužitelj, i za zajedničke projekcije.';
  }

  @override
  String get syncAskServerOurs =>
      'Sinkronizacija ostalih uređaja ide preko poslužitelja aplikacije SkyStream. Ovaj će ga uređaj tada ponovno upotrebljavati, i za zajedničke projekcije.';

  @override
  String syncOtherServer(String server) {
    return 'Ako vaš drugi uređaj upotrebljava drugi poslužitelj, ovdje najprije odaberite isti pod „$server”.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Ako upisujete kod, ondje najprije pod „$row” unesite ovaj poslužitelj: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Povezati se s poslužiteljem $server?';
  }

  @override
  String get partyAskBody =>
      'Ova zajednička projekcija nije na poslužitelju aplikacije SkyStream, nego na onome koji netko sam održava. Tko ga održava, vidi vašu internetsku adresu i kada sudjelujete, ali ne vidi naslove, imena ni poruke. Nastavite samo ako znate tko vas je pozvao.';

  @override
  String partyOn(String server) {
    return 'Ova zajednička projekcija je na poslužitelju $server.';
  }

  @override
  String get partyInviteLine =>
      'Pošaljite drugima pozivnicu ili im dajte da skeniraju sliku. Sam kod nije dovoljan.';

  @override
  String get partyInviteCopy => 'Kopiraj pozivnicu';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Gledaj „$title” sa mnom u aplikaciji SkyStream. Otvori ovu poveznicu ili u aplikaciji SkyStream otvori Postavke, odaberi „Pridruži se pomoću koda” i ondje je zalijepi: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Ako je projekcija na vlastitom poslužitelju, ovdje zalijepite cijelu pozivnicu.';

  @override
  String get partyTryOurs => 'Potraži na poslužitelju aplikacije SkyStream';

  @override
  String get titleDownloadOnMobileData => 'Koristite mobilne podatke.';
}
