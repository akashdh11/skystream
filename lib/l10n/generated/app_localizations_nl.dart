// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Dutch Flemish (`nl`).
class AppLocalizationsNl extends AppLocalizations {
  AppLocalizationsNl([String locale = 'nl']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Nederlands';

  @override
  String get home => 'Home';

  @override
  String get search => 'Zoeken';

  @override
  String get explore => 'Ontdekken';

  @override
  String get exploreAnime => 'Anime ontdekken';

  @override
  String get library => 'Bibliotheek';

  @override
  String get settings => 'Instellingen';

  @override
  String get extensions => 'Extensies';

  @override
  String get retry => 'Opnieuw proberen';

  @override
  String get factoryReset => 'Alles resetten';

  @override
  String get startupError => 'Opstartfout';

  @override
  String get general => 'Algemeen';

  @override
  String get recordWatchHistory => 'Kijkgeschiedenis bijhouden';

  @override
  String get fullScreenMode => 'Volledig scherm';

  @override
  String get defaultHomeScreen => 'Standaard startscherm';

  @override
  String get player => 'Speler';

  @override
  String get defaultPlayer => 'Standaard speler';

  @override
  String get leftGesture => 'Links gebaar';

  @override
  String get rightGesture => 'Rechts gebaar';

  @override
  String get doubleTapToSeek => 'Dubbeltikken om te spoelen';

  @override
  String get swipeToSeek => 'Vegen om te spoelen';

  @override
  String get seekDuration => 'Spoelduur';

  @override
  String get defaultResizeMode => 'Standaard weergavemodus';

  @override
  String get hardwareDecoding => 'Hardwaredecodering';

  @override
  String get network => 'Netwerk';

  @override
  String get dnsOverHttps => 'DNS via HTTPS';

  @override
  String get dohProvider => 'DoH-provider';

  @override
  String get githubProxy => 'GitHub-proxy';

  @override
  String get githubProxySubtitle =>
      'Downloads van extensies via jsDelivr leiden om blokkades van de provider te omzeilen.';

  @override
  String get manageExtensions => 'Extensies beheren';

  @override
  String get resetDataKeepExtensions =>
      'Gegevens resetten (extensies behouden)';

  @override
  String get developer => 'Ontwikkelaar';

  @override
  String get developerOptions => 'Ontwikkelaarsopties';

  @override
  String get about => 'Over';

  @override
  String get version => 'Versie';

  @override
  String get openSourceLicences => 'Opensourcelicenties';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream is vrije software onder de GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 bijdragers aan SkyStream.\nSkyStream is vrije software: je mag die verder verspreiden en aanpassen onder de voorwaarden van de GNU General Public License, versie 3. Er is ABSOLUUT GEEN GARANTIE. De broncode staat op github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Ingeschakeld';

  @override
  String get disabled => 'Uitgeschakeld';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Word lid van onze server';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Word lid van ons kanaal';

  @override
  String developedBy(String name) {
    return 'Ontwikkeld door $name';
  }

  @override
  String get system => 'Systeem';

  @override
  String get dark => 'Donker';

  @override
  String get light => 'Licht';

  @override
  String get later => 'Later';

  @override
  String get updateNow => 'Nu bijwerken';

  @override
  String get save => 'Opslaan';

  @override
  String get cancel => 'Annuleren';

  @override
  String get close => 'Sluiten';

  @override
  String get delete => 'Verwijderen';

  @override
  String get viewDetails => 'Details bekijken';

  @override
  String get clearAll => 'Alles wissen';

  @override
  String get all => 'Alles';

  @override
  String get none => 'Geen';

  @override
  String get confirmDownload => 'Download bevestigen';

  @override
  String get downloadNow => 'Nu downloaden';

  @override
  String get downloadUnavailable => 'Niet beschikbaar';

  @override
  String get selectAnotherSource => 'Selecteer andere bron';

  @override
  String get watchHistoryCleared => 'Kijkgeschiedenis gewist';

  @override
  String get downloadingUpdate => 'Update downloaden…';

  @override
  String updateAvailableTag(String tag) {
    return 'Update beschikbaar: $tag';
  }

  @override
  String get selectProviderToStart => 'Selecteer een provider om te beginnen';

  @override
  String get continueWatching => 'Verder kijken';

  @override
  String get noInternetConnection => 'Geen internetverbinding';

  @override
  String get goToDownloads => 'Ga naar downloads';

  @override
  String get selectProvider => 'Provider selecteren';

  @override
  String get searchHint => 'Zoek films, series…';

  @override
  String get recentSearches => 'Recente zoekopdrachten';

  @override
  String removeFromSearchHistory(String query) {
    return '“$query” uit zoekgeschiedenis verwijderen';
  }

  @override
  String get noResultsFound => 'Geen resultaten gevonden.';

  @override
  String get popularMovies => 'Populaire films';

  @override
  String get popularTVShows => 'Populaire tv-series';

  @override
  String get newMovies => 'Nieuwe films';

  @override
  String get newTVShows => 'Nieuwe tv-series';

  @override
  String get featuredMovies => 'Aanbevolen films';

  @override
  String get featuredTVShows => 'Aanbevolen tv-series';

  @override
  String get downloads => 'Downloads';

  @override
  String get bookmarks => 'Bladwijzers';

  @override
  String get noDownloadsYet => 'Nog geen downloads';

  @override
  String get deleteAll => 'Alles verwijderen';

  @override
  String get completed => 'Voltooid';

  @override
  String get statusFinished => 'Voltooid';

  @override
  String get statusFailed => 'Mislukt';

  @override
  String get statusCanceled => 'Geannuleerd';

  @override
  String get statusPaused => 'Gepauzeerd';

  @override
  String get language => 'Taal';

  @override
  String get english => 'Engels';

  @override
  String get hindi => 'Hindi';

  @override
  String get kannada => 'Kannada';

  @override
  String get unknown => 'Onbekend';

  @override
  String get on => 'Aan';

  @override
  String get off => 'Uit';

  @override
  String get resetDataSubtitle =>
      'Instellingen, bladwijzers en geschiedenis wissen, extensies behouden';

  @override
  String get factoryResetSubtitle =>
      'Alle gegevens, instellingen en extensies verwijderen';

  @override
  String get developerOptionsSubtitle => 'Debug-tools en lokale weergave';

  @override
  String get loading => 'Laden…';

  @override
  String get sec => 'sec';

  @override
  String get min => 'min';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seconden terugspoelen',
      one: '1 seconde terugspoelen',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seconden vooruitspoelen',
      one: '1 seconde vooruitspoelen',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Ingebouwde speler';

  @override
  String get customNotSet => 'Aangepast (niet ingesteld)';

  @override
  String get left => 'links';

  @override
  String get right => 'rechts';

  @override
  String size(int size) {
    return 'Grootte: $size';
  }

  @override
  String get background => 'Achtergrond';

  @override
  String get customDohUrlLabel => 'Aangepaste DoH URL';

  @override
  String get enterCustomDohUrl => 'Vul je eigen DoH URL in';

  @override
  String get resetDataDialogTitle => 'Gegevens resetten?';

  @override
  String get resetDataDialogContent =>
      'Hiermee wis je instellingen, bladwijzers en geschiedenis. Je geïnstalleerde extensies worden NIET verwijderd.';

  @override
  String get factoryResetDialogTitle => 'Alles resetten?';

  @override
  String get factoryResetDialogContent =>
      'Hiermee verwijder je ALLES: bladwijzers, geschiedenis, instellingen en ALLE extensies. Dit kan niet ongedaan worden gemaakt.';

  @override
  String get synopsis => 'Synopsis';

  @override
  String get noDescription => 'Geen beschrijving beschikbaar.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Deze video is al gedownload. Wat wil je doen?';

  @override
  String get playNow => 'Nu afspelen';

  @override
  String get upNext => 'Hierna';

  @override
  String get no => 'Nee';

  @override
  String get downloadPaused => 'Download gepauzeerd';

  @override
  String get downloading => 'Downloaden';

  @override
  String get speed => 'Snelheid';

  @override
  String get remaining => 'Resterend';

  @override
  String get resume => 'Hervatten';

  @override
  String get pause => 'Pauzeren';

  @override
  String get subtitles => 'Ondertitels';

  @override
  String get options => 'Opties';

  @override
  String get noSubtitlesFound => 'Geen ondertitels gevonden';

  @override
  String get playbackSpeed => 'Afspeelsnelheid';

  @override
  String get resetDelay => 'Vertraging resetten';

  @override
  String get resetToDefault => 'Standaardinstellingen herstellen';

  @override
  String get fontSize => 'Lettergrootte';

  @override
  String get textColor => 'Tekstkleur';

  @override
  String get backgroundColor => 'Achtergrondkleur';

  @override
  String get searchSubtitleNameHint => 'Ondertitelnaam…';

  @override
  String removeRepoConfirm(String repoName) {
    return '$repoName verwijderen?';
  }

  @override
  String get addRepository => 'Repository toevoegen';

  @override
  String get installed => 'Geïnstalleerd';

  @override
  String get repositories => 'Repository\'s';

  @override
  String get install => 'Installeren';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return '$pluginName uit deze repository installeren?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'Je huidige kopie komt van $source. Hiermee installeer je in plaats daarvan versie $version uit $repoName. Updates komen daarna alleen nog van $repoName.';
  }

  @override
  String get error => 'Fout';

  @override
  String get ok => 'OK';

  @override
  String get movies => 'Films';

  @override
  String get series => 'Series';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'Live-tv';

  @override
  String get debug => 'DEBUG';

  @override
  String get startOver => 'Opnieuw beginnen';

  @override
  String get goBack => 'Terug';

  @override
  String get restartApp => 'App opnieuw starten';

  @override
  String get resolving => 'Oplossen…';

  @override
  String get downloaded => 'Gedownload';

  @override
  String get download => 'Downloaden';

  @override
  String get streamUrl => 'Stream-URL';

  @override
  String get play => 'Afspelen';

  @override
  String pausedAt(String time) {
    return 'Gepauzeerd op $time';
  }

  @override
  String get confirmClearHistory => 'Kijkgeschiedenis volledig wissen?';

  @override
  String seasonWithNumber(Object number) {
    return 'Seizoen $number';
  }

  @override
  String get starting => 'Starten…';

  @override
  String percentWatched(int percent) {
    return '$percent% bekeken';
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
  String get debugTools => 'Debug-tools';

  @override
  String get playLocalVideo => 'Lokale video';

  @override
  String get playLocalVideoSubtitle => 'Speel bestand van apparaat af';

  @override
  String get streamUrlSubtitle => 'Speel af van URL';

  @override
  String get streamTorrent => 'Torrent streamen';

  @override
  String get streamTorrentSubtitle => 'Selecteer lokaal torrent-bestand';

  @override
  String get enterVideoUrlHint => 'Video URL (http, magnet etc.)';

  @override
  String get networkStream => 'Netwerkstream';

  @override
  String removedFromHistory(String title) {
    return 'Verwijderd uit geschiedenis: $title';
  }

  @override
  String get custom => 'Aangepast';

  @override
  String get removeFromHistory => 'Uit geschiedenis verwijderen';

  @override
  String get live => 'LIVE';

  @override
  String get volume => 'Volume';

  @override
  String get decrease => 'Verlagen';

  @override
  String get increase => 'Verhogen';

  @override
  String get brightness => 'Helderheid';

  @override
  String get fit => 'Passend';

  @override
  String get zoom => 'Zoom';

  @override
  String get stretch => 'Uitrekken';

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
    return 'Bron voor $playerName';
  }

  @override
  String get goToExtensions => 'Ga naar extensies';

  @override
  String get availableSources => 'Beschikbare bronnen';

  @override
  String get seasons => 'Seizoenen';

  @override
  String get episodes => 'Afleveringen';

  @override
  String get selectSourceToPlay =>
      'Kies een bron bij “Beschikbare bronnen” om af te spelen.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString afleveringen',
      one: '1 aflevering',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Geen afleveringen gevonden';

  @override
  String get local => 'Lokaal';

  @override
  String get remote => 'Remote';

  @override
  String get torrent => 'Torrent';

  @override
  String get unlock => 'Ontgrendelen';

  @override
  String get lock => 'Vergrendelen';

  @override
  String get sources => 'Bronnen';

  @override
  String get tracks => 'Sporen';

  @override
  String get content => 'Content';

  @override
  String get stats => 'Statistieken';

  @override
  String get resize => 'Formaat';

  @override
  String get next => 'Volgende';

  @override
  String get previous => 'Vorige';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Draaien';

  @override
  String get windowed => 'Venster';

  @override
  String get fullscreen => 'Volledig scherm';

  @override
  String get movieDetails => 'Filmdetails';

  @override
  String get showDetails => 'Seriedetails';

  @override
  String get tagline => 'Tagline';

  @override
  String get status => 'Status';

  @override
  String get releaseDate => 'Releasedatum';

  @override
  String get firstAirDate => 'Eerste uitzending';

  @override
  String get originalLanguage => 'Originele taal';

  @override
  String get originCountry => 'Land van herkomst';

  @override
  String get budgetLabel => 'Budget';

  @override
  String get revenueLabel => 'Opbrengst';

  @override
  String get paused => 'Gepauzeerd';

  @override
  String get watched => 'Bekeken';

  @override
  String get watching => 'Aan het kijken';

  @override
  String get lastWatched => 'Laatst bekeken';

  @override
  String get movie => 'Film';

  @override
  String get director => 'Regisseur';

  @override
  String get creator => 'Maker';

  @override
  String get showMore => 'Meer lezen';

  @override
  String get showLess => 'Minder';

  @override
  String get viewAll => 'Alles tonen';

  @override
  String get serverError => 'Serverfout.';

  @override
  String get generalError => 'Fout.';

  @override
  String get skip => 'Overslaan';

  @override
  String get skipIntro => 'Intro overslaan';

  @override
  String get skipOutro => 'Aftiteling overslaan';

  @override
  String get skipRecap => 'Samenvatting overslaan';

  @override
  String get goLive => 'Ga live';

  @override
  String get dismiss => 'Sluiten';

  @override
  String get trying => 'Proberen';

  @override
  String get failed => 'Mislukt';

  @override
  String get selected => 'Geselecteerd';

  @override
  String get playing => 'Speelt af';

  @override
  String get pending => 'Wachtend';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'Kwaliteitsvoorkeur voor wifi en kabel';

  @override
  String get mobileQualityPreference =>
      'Kwaliteitsvoorkeur voor mobiel netwerk';

  @override
  String get anyNoPreference => 'Geen voorkeur';

  @override
  String get accounts => 'Accounts';

  @override
  String get connectionFailed => 'Verbinding mislukt';

  @override
  String get username => 'Gebruikersnaam';

  @override
  String get password => 'Wachtwoord';

  @override
  String get apiKey => 'API-sleutel';

  @override
  String get email => 'E-mailadres';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Voer uw inloggegevens in voor hogere limieten en reclamevrije ondertitels.';

  @override
  String get subDlAuthSubtitle =>
      'Voer uw SubDL API-sleutel rechtstreeks in, of haal deze op met uw inloggegevens hieronder.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource werkt direct, maar u kunt een persoonlijke API-sleutel toevoegen voor betere betrouwbaarheid.';

  @override
  String get qualityNotGuaranteed =>
      'Kwaliteit is niet gegarandeerd. Bronnen worden op deze voorkeur gesorteerd. Een bron met meerdere kwaliteiten speelt af in deze kwaliteit of de eerstvolgende lagere. Het hangt af van wat de provider aanbiedt.';

  @override
  String get keepSourcesOriginalOrder => 'Bronnen in originele volgorde houden';

  @override
  String get openLink => 'Link openen';

  @override
  String get diagnostics => 'Diagnostiek';

  @override
  String get viewLogs => 'Logs bekijken';

  @override
  String get viewLogsSubtitle => 'Bekijk applicatie-activiteit en fouten';

  @override
  String get clearCache => 'Cache van afbeeldingen en video\'s wissen';

  @override
  String get clearCacheSubtitle =>
      'Maakt ruimte vrij die tijdelijke afbeeldingen en video\'s innemen';

  @override
  String get clearCacheDialogTitle => 'Cache wissen?';

  @override
  String get clearCacheDialogContent =>
      'Hiermee verwijder je tijdelijk opgeslagen afbeeldingen en videobestanden. Je downloads, instellingen, geschiedenis en extensies blijven behouden.';

  @override
  String get clearCacheNow => 'Cache wissen';

  @override
  String get cacheCleared => 'Cache gewist';

  @override
  String get calculating => 'Wordt berekend…';

  @override
  String get playerControls => 'Spelerknoppen';

  @override
  String get playerControlsSubtitle =>
      'Knoppen in de speler tonen of verbergen';

  @override
  String get showPip => 'Beeld-in-beeldknop';

  @override
  String get showResize => 'Formaatknop';

  @override
  String get showRotate => 'Draaiknop';

  @override
  String get showPlaybackSpeed => 'Snelheidsknop';

  @override
  String get showVolume => 'Volumeknop';

  @override
  String get showEpisodeNavigation => 'Knoppen voor vorige/volgende aflevering';

  @override
  String get playerNothingToPlay => 'Niets om af te spelen.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Kan de bronnen niet laden: $error';
  }

  @override
  String get playerResolutionCancelled => 'Geannuleerd.';

  @override
  String get playerNoStreamsFound => 'Geen bronnen gevonden.';

  @override
  String get playerDrmWidevine =>
      'Deze bron gebruikt Widevine-DRM. Daarvoor is een licentiemodule nodig die deze speler niet heeft.';

  @override
  String get playerDrmPlayReady =>
      'Deze bron gebruikt PlayReady-DRM. Daarvoor is een licentiemodule nodig die deze speler niet heeft.';

  @override
  String get playerDrmLicenceServer =>
      'Deze bron heeft een decoderingssleutel van een licentieserver nodig, maar de server gaf geen bruikbare sleutel.';

  @override
  String get playerDrmUnknown =>
      'Deze bron is versleuteld en er is geen bruikbare decoderingssleutel.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Afspelen mislukt: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Geen van de $count bronnen kon worden afgespeeld.',
      one: 'De enige bron kon niet worden afgespeeld.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Geen van de $count bronnen kon worden afgespeeld – $reason',
      one: 'De enige bron kon niet worden afgespeeld – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Torrent wordt voorbereid…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total peers · $speed · $loaded geladen';
  }

  @override
  String get playerReasonTorrentNotPrepared =>
      'torrent kon niet worden voorbereid';

  @override
  String get playerReasonNoPlayableAddress =>
      'bron heeft geen afspeelbaar adres';

  @override
  String get playerReasonLiveFeedDropped => 'livestream viel telkens weg';

  @override
  String get playerReasonStreamEndedEarly => 'de video stopte te vroeg';

  @override
  String get playerReasonPlaybackError => 'afspeelfout';

  @override
  String get playerReasonSourceStoppedResponding =>
      'de bron reageerde niet meer';

  @override
  String get playerReasonSourceNeverStarted => 'de bron is nooit gestart';

  @override
  String get playerReasonNetworkDropped => 'de netwerkverbinding viel weg';

  @override
  String get playerSourceReachable => 'Bereikbaar';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'de video stopte voordat er beeld was';

  @override
  String playerFinished(String title) {
    return 'Je hebt “$title” uitgekeken';
  }

  @override
  String get playerReconnecting => 'Opnieuw verbinden…';

  @override
  String get playerWaitingForNetwork => 'Wachten op netwerk…';

  @override
  String get torrentStats => 'Torrentstatistieken';

  @override
  String get original => 'Origineel';

  @override
  String playerTrackNumber(int id) {
    return 'Spoor $id';
  }

  @override
  String get subtitleDelay => 'Ondertitelvertraging';

  @override
  String get playerSourceRestoredPrevious =>
      'Die bron kon niet worden afgespeeld. De vorige is teruggezet.';

  @override
  String get playerTorrentFileNotReady =>
      'Dat bestand is nog niet klaar om af te spelen.';

  @override
  String get torrentFiles => 'Torrentbestanden';

  @override
  String get audio => 'Audio';

  @override
  String get noAudioTracksReported => 'Geen audiosporen gemeld';

  @override
  String get loadSubtitleFile => 'Ondertitelbestand laden';

  @override
  String get searchSubtitlesOnline => 'Online zoeken';

  @override
  String get subtitleLanguage => 'Ondertiteltaal';

  @override
  String subtitleSearchFailed(String error) {
    return 'Zoeken mislukt: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Zoek een titel om er ondertitels bij te vinden.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Geen ondertitels gevonden. Probeer een andere titel of taal, of controleer de verbinding.';

  @override
  String get seedsPeers => 'Seeds / peers';

  @override
  String get subtitleAppearanceNote =>
      'Wijzigingen zie je meteen. Tijdens het afspelen kun je de stijl ook aanpassen bij Ondertitelstijl, op het tabblad Ondertitels van de speler.';

  @override
  String get textSize => 'Tekstgrootte';

  @override
  String get subtitleTextColour => 'Tekstkleur';

  @override
  String get resetSubtitleAppearance => 'Ondertitelweergave resetten';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Terug naar witte tekst, grootte 22';

  @override
  String get subtitlePreviewSample => 'Pa\'s wijze lynx';

  @override
  String get colorWhite => 'Wit';

  @override
  String get colorYellow => 'Geel';

  @override
  String get colorCyan => 'Cyaan';

  @override
  String get colorGreen => 'Groen';

  @override
  String get colorMagenta => 'Magenta';

  @override
  String get colorRed => 'Rood';

  @override
  String get colorBlack => 'Zwart';

  @override
  String get colorDarkGrey => 'Donkergrijs';

  @override
  String get subtitleStyle => 'Ondertitelstijl';

  @override
  String get subtitleBackgroundOpacity => 'Dekking van achtergrond';

  @override
  String get subtitleOutline => 'Rand';

  @override
  String get subtitleOutlineNone => 'Geen';

  @override
  String get subtitleOutlineThin => 'Dun';

  @override
  String get subtitleOutlineNormal => 'Normaal';

  @override
  String get subtitleOutlineThick => 'Dik';

  @override
  String get subtitlePosition => 'Positie';

  @override
  String get subtitlePositionBottom => 'Onderaan';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Vet';

  @override
  String get subtitleFont => 'Lettertype';

  @override
  String get subtitleFontDefault => 'Standaard';

  @override
  String get subtitleFontSerif => 'Met schreef';

  @override
  String get subtitleFontMonospace => 'Vaste breedte';

  @override
  String get subtitleTextOpacity => 'Dekking van tekst';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Tekencodering';

  @override
  String get subtitleEncodingAuto => 'Automatisch';

  @override
  String get subtitleEncodingCentralEuropean => 'Centraal-Europees';

  @override
  String get subtitleEncodingCyrillic => 'Cyrillisch';

  @override
  String get subtitleEncodingWestern => 'West-Europees';

  @override
  String get subtitleEncodingGreek => 'Grieks';

  @override
  String get subtitleEncodingTurkish => 'Turks';

  @override
  String get subtitleEncodingHebrew => 'Hebreeuws';

  @override
  String get subtitleEncodingArabic => 'Arabisch';

  @override
  String get subtitleEncodingBaltic => 'Baltisch';

  @override
  String get subtitleEncodingVietnamese => 'Vietnamees';

  @override
  String get stepperDecrease => 'Verlagen';

  @override
  String get stepperIncrease => 'Verhogen';

  @override
  String get playerNowPlaying => 'Speelt nu af';

  @override
  String get playerQualityFilterDropped =>
      'Niets voldoet aan je kwaliteitsvoorkeur, dus je ziet alle bronnen.';

  @override
  String playerSeeders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seeders',
      one: '$count seeder',
    );
    return '$_temp0';
  }

  @override
  String get playerFiles => 'Bestanden';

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
  String get audioDelay => 'Audiovertraging';

  @override
  String get subtitleSearchTitleFallback =>
      'Geen resultaten voor het ID van deze titel. Dit zijn resultaten op naam.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Geen ondertitels voor deze aflevering. Deze zijn voor het hele seizoen, dus let op het afleveringsnummer in de bestandsnaam.';

  @override
  String get sourcesSearching => 'Scrapers doorzoeken…';

  @override
  String get sourcesEmptyFiltered => 'Geen bron voldoet aan de filters.';

  @override
  String get sourcesEmptyAllFailed =>
      'Alle scrapers zijn mislukt. Controleer je verbinding of werk de scrapers bij.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Geen bronnen gevonden. $failed van $total scrapers mislukt.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Geen van je scrapers heeft deze titel.';

  @override
  String get subtitleDefault => 'Standaardondertitels';

  @override
  String get subtitleDefaultAuto => 'Automatisch';

  @override
  String get subtitleDefaultAutoDetail =>
      'Een video start met de ondertitels die de bron kiest, het liefst in jouw ondertiteltaal als de bron die heeft.';

  @override
  String get subtitleDefaultOffDetail =>
      'Een video start zonder ondertitels. Je kunt ze nog altijd inschakelen in het menu Ondertitels van de speler.';

  @override
  String get audioLanguage => 'Audiotaal';

  @override
  String get audioLanguageAuto => 'Automatisch';

  @override
  String get audioLanguageAutoDetail =>
      'Een video start met de audio die de bron kiest.';

  @override
  String get networkBuffer => 'Netwerkbuffer';

  @override
  String playerGettingLinks(String plugin) {
    return 'Bronnen ophalen bij $plugin…';
  }

  @override
  String get playerSourceChecking => 'Controle loopt…';

  @override
  String get playerSourceOpening => 'Wordt geopend…';

  @override
  String get playerSourceNotChecked => 'Niet gecontroleerd';

  @override
  String get playerReasonNoAnswer => 'geen antwoord van de link';

  @override
  String get playerSourceUnplayable => 'Niet afspeelbaar';

  @override
  String get playerSourceCannotSeek => 'Kan niet spoelen';

  @override
  String get playerSourceNotVideo => 'Geen video';

  @override
  String get nuvioPlugins => 'Nuvio-plug-ins';

  @override
  String get stremioAddons => 'Stremio-add-ons';

  @override
  String get addonSourcesSearchTooltip => 'Zoeken in bronnen';

  @override
  String get addonSourcesCloseSearchTooltip => 'Zoeken sluiten';

  @override
  String get addonSourcesSearchHint => 'Add-on, provider, kwaliteit…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'CloudStream-extensies';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'CloudStream-extensies (.cs3) installeren en beheren';

  @override
  String get cloudStreamOn =>
      'Providers van geïnstalleerde extensies staan op Home, in Zoeken en in de lijst met providers.';

  @override
  String get cloudStreamOff =>
      'Uit: er worden geen CloudStream-extensies geladen en hun providers zijn overal verborgen. Alles blijft geïnstalleerd.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count updates beschikbaar',
      one: '$count update beschikbaar',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Verwijderen';

  @override
  String cloudStreamProviders(String names) {
    return 'Providers: $names';
  }

  @override
  String get cloudStreamUpdate => 'Bijwerken';

  @override
  String cloudStreamUninstalled(String name) {
    return '$name verwijderd';
  }

  @override
  String get clearanceVerify => 'Verifiëren';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Automatische verificatie bij $count sites…',
      one: 'Automatische verificatie bij $count site…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sites wachten op jou',
      one: '$count site wacht op jou',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    return '$count geverifieerd';
  }

  @override
  String checksChecking(int count) {
    return '$count bezig';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count niet gelukt',
      one: '$count niet gelukt',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'Verificatie van $site wordt geopend…';
  }

  @override
  String get checksVerifyAll => 'Alles verifiëren';

  @override
  String get checksShow => 'Sites tonen';

  @override
  String get checksHide => 'Sites verbergen';

  @override
  String get checkStateNeedsYou => 'Vraagt jou om een korte verificatie';

  @override
  String get checkStateCleared => 'Geverifieerd';

  @override
  String get checkStateSearchingAgain => 'Geverifieerd · zoekt opnieuw…';

  @override
  String get checkStateUnreachable => 'Kan de site niet bereiken';

  @override
  String get checkStateBlocked =>
      'Geblokkeerd door de site; probeer het zonder VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Stuurt de browser naar $host; misschien moet de extensie worden bijgewerkt';
  }

  @override
  String get checkStateStillNotCleared => 'Nog niet geverifieerd';

  @override
  String get checkStateOutdated =>
      'Werk Android System WebView bij om je op deze site te verifiëren';

  @override
  String get checkStateTooOld =>
      'De browser van dit apparaat is te oud voor de verificatie van deze site';

  @override
  String get checkStateIneffective =>
      'De verificatie is gelukt, maar deze site weigert SkyStream nog steeds. Probeer het over een paar minuten opnieuw.';

  @override
  String get checkStateKeepsAsking =>
      'Deze site blijft om verificatie vragen. Probeer het later of zonder VPN.';

  @override
  String get checkUpdateWebView => 'Bijwerken';

  @override
  String get checkAskAgain => 'Opnieuw vragen';

  @override
  String get checkQuietNote => 'Opent niet vanzelf';

  @override
  String checkMovedFrom(String site) {
    return 'verhuisd van $site';
  }

  @override
  String get checkCloudStreamExtension => 'Een CloudStream-extensie';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Automatische verificatie bij $site… $seconds s';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site vraagt om een korte verificatie';
  }

  @override
  String get extensionSheetCantShow => 'Dit deel kan SkyStream nog niet tonen.';

  @override
  String get extensionSheetClose => 'Sluiten';

  @override
  String get extensionSheetForceClose => 'Geforceerd sluiten';

  @override
  String get extensionSheetMore => 'Meer';

  @override
  String extensionSheetError(String error) {
    return 'De extensie kon dit niet uitvoeren: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Typ hier';

  @override
  String get extensionCopied => 'Gekopieerd';

  @override
  String get extensionOpenLink => 'Link openen';

  @override
  String get swipeAgainToBoost => 'Veeg nog eens omhoog om boven 100% te gaan';

  @override
  String get showStatusOngoing => 'Lopend';

  @override
  String get showStatusCompleted => 'Afgerond';

  @override
  String get comingSoon => 'Binnenkort';

  @override
  String episodeAirsOn(String date) {
    return 'Uitzending op $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Seizoen $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Cast: $names';
  }

  @override
  String get actorRoleMain => 'Hoofdrol';

  @override
  String get actorRoleSupporting => 'Bijrol';

  @override
  String get actorRoleBackground => 'Figurant';

  @override
  String get playerQuality => 'Kwaliteit';

  @override
  String get playerQualityAuto => 'Automatisch';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Automatisch · $height';
  }

  @override
  String get networkBufferAuto => 'Automatisch (aanbevolen)';

  @override
  String get networkBufferAutoHint =>
      'Per video afgestemd op de bitrate en het geheugen van dit apparaat.';

  @override
  String get devQoeLog => 'QoE-logboek';

  @override
  String get devQoeLogSubtitle => 'Schrijft afspeeltijden naar het app-logboek';

  @override
  String get playerGoLive => 'Naar live';

  @override
  String playerBehindLive(String time) {
    return '$time achter live';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Scherm: $width × $height dp bij $ratio×';
  }

  @override
  String get windowMinimize => 'Minimaliseren';

  @override
  String get windowMaximize => 'Maximaliseren';

  @override
  String get windowRestore => 'Vorig formaat';

  @override
  String get windowStayOnTop => 'Op voorgrond houden';

  @override
  String get menuWindow => 'Venster';

  @override
  String get menuStayOnTop => 'Op voorgrond houden';

  @override
  String get menuDisableStayOnTop => 'Niet meer op voorgrond houden';

  @override
  String get migrationTitle => 'Je bibliotheek wordt bijgewerkt';

  @override
  String get migrationBody =>
      'Dit gebeurt één keer na een update. Je geschiedenis, bladwijzers, downloads en instellingen gaan mee.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Stap $step van $steps';
  }

  @override
  String get migrationStalled =>
      'Het bijwerken van je bibliotheek is de laatste twee keer niet afgerond.';

  @override
  String get storageNewerTitle =>
      'Deze bibliotheek is van een nieuwere versie van SkyStream';

  @override
  String get storageNewerBody =>
      'Installeer de nieuwste versie van SkyStream om deze te openen. Er is niets gewijzigd op dit apparaat.';

  @override
  String get safeStartNotice =>
      'Na twee mislukte starts is SkyStream zonder extensies gestart.';

  @override
  String get extensionsOffThisLaunch =>
      'Extensies staan deze keer uit, omdat de app niet goed is gestart. De volgende keer worden ze weer geladen.';

  @override
  String get checkForUpdates => 'Controleren op updates';

  @override
  String get addAddon => 'Add-on toevoegen';

  @override
  String get switchOn => 'Inschakelen';

  @override
  String get switchOff => 'Uitschakelen';

  @override
  String get catalogLastCheckFailed => 'Laatste controle op updates mislukt';

  @override
  String get catalogErrorNotARepository => 'Dat adres is geen repository';

  @override
  String get catalogErrorUnreachable => 'Niet bereikbaar';

  @override
  String get catalogErrorNeedsPerson =>
      'Open de site en rond de verificatie af';

  @override
  String get catalogErrorTooLarge => 'Te groot om te laden';

  @override
  String get catalogErrorBadArchive => 'De download is geen bruikbare plug-in';

  @override
  String get catalogErrorIncompatible =>
      'Werkt niet met deze versie van de app';

  @override
  String get catalogErrorAlreadyAdded => 'Al toegevoegd';

  @override
  String get catalogErrorSystemOff => 'Schakel eerst CloudStream in';

  @override
  String get catalogErrorNotListed => 'Staat niet meer in de repository';

  @override
  String get catalogErrorNameClash =>
      'Twee scrapers hebben dezelfde bestandsnaam';

  @override
  String get catalogErrorUnexpected => 'Er is iets misgegaan';

  @override
  String get repositoryGeneric => 'Repository';

  @override
  String get addonGeneric => 'Add-on';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nieuwe repository\'s',
      one: '$count nieuwe repository',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'Voeg extensies toe om erin te zoeken';

  @override
  String get searchSectionLoadFailed => 'Laden mislukt';

  @override
  String get extensionFailedTimeout => 'Het antwoord duurde te lang';

  @override
  String get extensionFailedCheck => 'De site vraagt om verificatie';

  @override
  String get extensionFailedOffline => 'Kan geen verbinding maken';

  @override
  String get extensionCutShort => 'Gestopt voordat er antwoord was';

  @override
  String get titleMissing =>
      'De extensie van deze titel is niet geïnstalleerd of staat uit';

  @override
  String get titleExtensionFailed =>
      'Kan de extensie van deze titel niet laden';

  @override
  String get titleWaiting => 'Wachten tot de extensie is geladen';

  @override
  String get titleNotDescribed => 'Geen add-on heeft gegevens over deze titel';

  @override
  String get noStreamsFound => 'Geen bronnen gevonden';

  @override
  String get checkingDebrid => 'Debrid wordt gecontroleerd…';

  @override
  String get titleNeedsTmdbKey => 'Voor deze titel is een TMDB-sleutel nodig';

  @override
  String get titleTmdbKeyRefused => 'TMDB heeft de sleutel geweigerd';

  @override
  String get titleNoDetails => 'Er zijn geen details over deze titel';

  @override
  String get titleNotLinked =>
      'Deze anime is niet aan TMDB gekoppeld, dus er zijn geen bronnen te vinden';

  @override
  String get gridEmpty => 'Niets om te tonen';

  @override
  String get gridLoadFailed => 'Kan deze lijst niet laden';

  @override
  String get gridMoreFailed => 'Kan de rest niet laden';

  @override
  String get gridUnavailable => 'Deze lijst is niet beschikbaar';

  @override
  String get chooseProvider => 'Provider kiezen';

  @override
  String get homeFirstRunTitle => 'Voeg een provider toe om te beginnen';

  @override
  String get homeFirstRunBody =>
      'SkyStream bevat zelf geen content. Die komt van providers, uit repository\'s die je toevoegt.';

  @override
  String get homeStepAddRepository => 'Voeg een repository toe';

  @override
  String get homeStepInstallProvider => 'Installeer een provider';

  @override
  String get homeSelectBody =>
      'Kies een provider voor Home, of installeer er een via Extensies.';

  @override
  String get homeNothingTitle => 'Niets op Home';

  @override
  String get homeNothingBody =>
      'Er staat hier geen provider. Kies er een, of zoek iets in Ontdekken.';

  @override
  String get exploreTitles => 'Titels ontdekken';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider is niet beschikbaar';
  }

  @override
  String get homeUnavailableBody =>
      'Misschien is de provider verwijderd of uitgeschakeld, of is het laden mislukt. Home onthoudt je keuze.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Kan $provider niet laden';
  }

  @override
  String get youreOffline => 'Je bent offline';

  @override
  String get wifiSignInTitle => 'Voor deze wifi moet je inloggen';

  @override
  String get wifiSignInBody => 'Er wordt niets geladen tot je bent ingelogd.';

  @override
  String get wifiSignInOpen => 'Inloggen op wifi';

  @override
  String get wifiSignInNotOpened =>
      'Kan de inlogpagina niet openen. Open de wifi-instellingen van je apparaat.';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider heeft niets om te tonen';
  }

  @override
  String get homeOfflineSaved => 'Offline · titels van de vorige keer';

  @override
  String get homeUpdateFailedSaved =>
      'Niet vernieuwd · titels van de vorige keer';

  @override
  String get homeOneProviderAtATime => 'Home toont één provider tegelijk';

  @override
  String get homeShowNothing => 'Niets tonen op Home';

  @override
  String get searchProviders => 'Providers zoeken';

  @override
  String get addToBookmarks => 'Aan bladwijzers toevoegen';

  @override
  String get removeFromBookmarks => 'Uit bladwijzers verwijderen';

  @override
  String get bookmarkAddFailed => 'Toevoegen aan bladwijzers mislukt';

  @override
  String get moreOptions => 'Meer opties';

  @override
  String get keyHintEnter => 'Enter';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number van $count';
  }

  @override
  String get homePauseSlideshow => 'Diavoorstelling pauzeren';

  @override
  String get homePlaySlideshow => 'Diavoorstelling afspelen';

  @override
  String get homeMoreInfo => 'Meer info';

  @override
  String get viewDetailsAction => 'Details bekijken';

  @override
  String get clearWatchHistoryTitle => 'Kijkgeschiedenis wissen?';

  @override
  String get clearWatchHistoryBody =>
      'Hiermee verdwijnt alles wat je hebt bekeken uit Geschiedenis en Verder kijken. Bladwijzers en downloads blijven.';

  @override
  String homeMinutesLeft(int minutes) {
    return 'Nog $minutes min';
  }

  @override
  String get homeLiveChannel => 'Livezender';

  @override
  String get removeFromHistoryAction => 'Uit geschiedenis verwijderen';

  @override
  String get removeFromTraktAction => 'Uit Trakt verwijderen';

  @override
  String get syncedFromTrakt => 'Gesynchroniseerd via Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return '“$title” uit Trakt verwijderen?';
  }

  @override
  String get removeFromTraktBody =>
      'Hiermee verwijder je de voortgang uit je Trakt-account, op elk apparaat dat ermee synchroniseert. Je geschiedenis op dit apparaat blijft.';

  @override
  String get syncedRemoveFailed => 'Verwijderen uit Trakt mislukt';

  @override
  String searchResultsFor(String query) {
    return 'Resultaten voor “$query”';
  }

  @override
  String get searchScopeAll => 'Alle providers';

  @override
  String searchOnlyProvider(String provider) {
    return 'Alleen $provider';
  }

  @override
  String get searchClearQuery => 'Zoekopdracht wissen';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· geen';

  @override
  String get searchChipFailed => 'mislukt';

  @override
  String get searchChipFailedRetry => 'mislukt · Opnieuw';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Opnieuw';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultaten',
      one: '$count resultaat',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, bezig met zoeken';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, niets gevonden';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, zoeken mislukt';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, zoeken mislukt. Opnieuw proberen';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultaten',
      one: '$count resultaat',
    );
    return '$provider, tot nu toe $_temp0. Opnieuw proberen';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count resultaten',
      one: '$count resultaat',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'Live';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Doorzoek je providers';

  @override
  String searchNoResultsFor(String query) {
    return 'Geen resultaten voor “$query”';
  }

  @override
  String get searchAllProviders => 'Overal zoeken';

  @override
  String get searchFailedTitle => 'Zoeken mislukt';

  @override
  String get searchSuggestions => 'Suggesties';

  @override
  String get searchClearRecents => 'Wissen';

  @override
  String get searchClearRecentsTitle => 'Recente zoekopdrachten wissen?';

  @override
  String get searchClearRecentsBody =>
      'Ze worden gewist in Zoeken en ook in Ontdekken.';

  @override
  String searchFillSuggestion(String title) {
    return '“$title” in het zoekveld zetten';
  }

  @override
  String get clearRecentSearches => 'Recente zoekopdrachten wissen';

  @override
  String get searchBackClears => 'Met Terug wis je de zoekopdracht';

  @override
  String get letterGridSpace => 'Spatie';

  @override
  String get letterGridBackspace => 'Backspace';

  @override
  String get letterGridKeyboard => 'Systeemtoetsenbord';

  @override
  String get exploreFilters => 'Filters';

  @override
  String exploreFiltersActive(int count) {
    return 'Filters, $count actief';
  }

  @override
  String get exploreGenre => 'Genre';

  @override
  String get exploreYear => 'Jaar';

  @override
  String get exploreRating => 'Score';

  @override
  String get exploreTitleLanguage => 'Titeltaal';

  @override
  String get exploreAnyGenre => 'Alle genres';

  @override
  String get exploreAnyYear => 'Alle jaren';

  @override
  String get exploreAnyRating => 'Alle scores';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ sterren';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Taal: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Titeltaal: $language';
  }

  @override
  String get exploreClear => 'Wissen';

  @override
  String get exploreDone => 'Klaar';

  @override
  String get exploreRemoveFilter => 'Filter verwijderen';

  @override
  String get exploreTitleRomaji => 'Romaji';

  @override
  String get exploreTitleNative => 'Origineel';

  @override
  String get exploreTrendingTvShows => 'Trending tv-series';

  @override
  String get exploreAiringToday => 'Vandaag te zien';

  @override
  String get exploreAnimeTrending => 'Nu trending';

  @override
  String get exploreAnimeAiredRecently => 'Onlangs begonnen';

  @override
  String get exploreAnimeTopSeason => 'Beste van dit seizoen';

  @override
  String get exploreAnimeBestLastSeason => 'Beste van vorig seizoen';

  @override
  String get exploreNeedsTmdbKey => 'Voor Ontdekken is een TMDB-sleutel nodig';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Films en series komen van TMDB. Voor anime en Stremio is geen sleutel nodig.';

  @override
  String get exploreRowFailed => 'Kan deze rij niet laden';

  @override
  String get exploreLoadFailed => 'Kan Ontdekken niet laden';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'Kan TMDB niet bereiken, dus er zijn geen bronnen te vinden';

  @override
  String get sourcesCached => 'In cache';

  @override
  String get sourcesOpensApp => 'Andere app';

  @override
  String get libraryHistory => 'Geschiedenis';

  @override
  String get libraryNoDownloadsHint =>
      'Films en afleveringen die je downloadt, speel je hier af, ook offline.';

  @override
  String get libraryNoBookmarks => 'Nog geen bladwijzers';

  @override
  String get libraryNoBookmarksHint =>
      'Maak op de pagina van een titel een bladwijzer en je vindt de titel hier terug.';

  @override
  String get libraryNoHistory => 'Hier staat nog niets';

  @override
  String get libraryNoHistoryHint => 'Wat je kijkt, verschijnt hier.';

  @override
  String get libraryDownloadsFailed => 'Kan je downloads niet laden';

  @override
  String get libraryBookmarksFailed => 'Kan je bladwijzers niet laden';

  @override
  String get libraryHistoryFailed => 'Kan je geschiedenis niet laden';

  @override
  String get bookmark => 'Bladwijzer';

  @override
  String get settingsFullScreenLine =>
      'De app vult het scherm en de speler gebruikt de tv-indeling, voor een computer die op een tv is aangesloten.';

  @override
  String get settingsGeneralLine => 'Taal, starttabblad, kijkgeschiedenis';

  @override
  String get settingsSystemDefault => 'Systeemstandaard';

  @override
  String get settingsWatchHistoryOn => 'Nodig voor Verder kijken';

  @override
  String get searchChipSiteCheck => 'verificatie';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, wacht op verificatie';
  }

  @override
  String get searchCheckStateChecking => 'Automatische verificatie…';

  @override
  String get searchCheckStateOpening => 'Verificatie wordt geopend…';

  @override
  String get sourcesOpen => 'Openen';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host blokkeert deze verbinding; probeer het zonder VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host antwoordde met fout $status';
  }

  @override
  String get extensionNotHandled => 'Niet voor dit soort titels';

  @override
  String sourcesOfSystem(String system) {
    return 'Bronnen van $system';
  }

  @override
  String get sourcesAsking => 'Zoekt bij add-ons…';

  @override
  String get sourcesSearchingLinks => 'Zoekt naar bronnen…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links bronnen',
      one: '$links bron',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons add-ons',
      one: '$addons add-on',
    );
    return '$_temp0 van $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bronnen gevonden',
      one: '$count bron gevonden',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bronnen',
      one: '$count bron',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bronnen',
      one: '$count bron',
    );
    return '$_temp0, $unavailable niet beschikbaar';
  }

  @override
  String sourcesWorking(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count werken',
      one: '$count werkt',
    );
    return '$_temp0';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      working,
      locale: localeName,
      other: '$working werken',
      one: '$working werkt',
    );
    return '$_temp0, $unavailable niet beschikbaar';
  }

  @override
  String sourcesUnavailable(int count) {
    return '$count niet beschikbaar';
  }

  @override
  String get sourcesTopPick => 'Beste keuze';

  @override
  String sourcesReady(int count) {
    return 'Speelklaar ($count)';
  }

  @override
  String get sourcesTested => 'Getest';

  @override
  String get sourcesDirect => 'Direct';

  @override
  String get sourcesNoneForTitle => 'Geen bronnen voor deze titel';

  @override
  String get sourcesWaiting => 'Wacht op antwoord…';

  @override
  String sourcesBlocked(int status) {
    return 'Geblokkeerd ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Niet gevonden ($status)';
  }

  @override
  String get sourcesUnreachable => 'Onbereikbaar';

  @override
  String get sourcesTimedOut => 'Time-out';

  @override
  String get sourcesClearFilters => 'Filters wissen';

  @override
  String get sourcesEmptyNoneOn =>
      'Er staat geen add-on of scraper aan die bronnen vindt. Voeg er een toe via Extensies.';

  @override
  String get sourcesEmptyNoId =>
      'Deze titel heeft geen TMDB- of IMDb-ID, dus er zijn geen bronnen te vinden';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Geen van je add-ons heeft bronnen voor dit soort titels.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Geen van je scrapers heeft bronnen voor dit soort titels.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Geen van je add-ons of scrapers heeft bronnen voor dit soort titels.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Geen add-on heeft bronnen gevonden voor deze titel.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Geen add-on of scraper heeft bronnen gevonden voor deze titel.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Alle add-ons zijn mislukt. Controleer je verbinding of werk je add-ons bij.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Alle add-ons en scrapers zijn mislukt. Controleer je verbinding of werk je extensies bij.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'Geen bronnen gevonden. $failed van $total add-ons mislukt.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'Geen bronnen gevonden. $failed van $total add-ons en scrapers mislukt.';
  }

  @override
  String get bookmarkRemoved => 'Uit bladwijzers verwijderd';

  @override
  String get libraryUndo => 'Ongedaan maken';

  @override
  String get libraryCantOpen => 'Deze titel kan hier niet worden geopend.';

  @override
  String get libraryRemoveFailed =>
      'Verwijderen is mislukt. Probeer het opnieuw.';

  @override
  String get libraryStillLoading =>
      'Extensies worden nog geladen. Probeer het zo opnieuw.';

  @override
  String get historyTitle => 'Kijkgeschiedenis';

  @override
  String get historyOff =>
      'De kijkgeschiedenis staat uit, dus er komt niets nieuws bij.';

  @override
  String get libraryDownloadQueue => 'Downloadwachtrij';

  @override
  String get libraryInProgress => 'Nog niet klaar';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString bezig';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString in wachtrij';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString wachtend';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString gepauzeerd';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString mislukt';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString klaar';
  }

  @override
  String get libraryStatusQueued => 'In wachtrij';

  @override
  String get libraryStatusStarting => 'Wordt gestart';

  @override
  String get libraryStatusWaiting => 'Wachtend';

  @override
  String get libraryReasonNoSpace => 'Niet genoeg ruimte';

  @override
  String get libraryReasonConnection => 'De verbinding is verbroken';

  @override
  String get libraryReasonNoAccess => 'Geen toegang tot de map';

  @override
  String get libraryReasonLink => 'De link werkt niet meer';

  @override
  String get libraryReasonNoLink => 'Geen bron gevonden';

  @override
  String get libraryFindsLink => 'Zoekt een nieuwe link';

  @override
  String get libraryReasonUnsupported => 'Dit type is niet op te slaan';

  @override
  String get libraryFileGone =>
      'Bestand niet gevonden. Het is verplaatst of verwijderd.';

  @override
  String get libraryFileOutOfReach =>
      'Kan de map niet bereiken. Is de kaart of schijf aangesloten?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Afleveringen tonen';

  @override
  String get libraryHideEpisodes => 'Afleveringen verbergen';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / ca. $total';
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
    return 'Ongeveer $size';
  }

  @override
  String get settingsGroupPreferences => 'Voorkeuren';

  @override
  String get settingsGroupApp => 'App';

  @override
  String get settingsSkystreamLine => 'Repository\'s en hun extensies';

  @override
  String get settingsNuvioLine => 'Scrapers die bronnen vinden';

  @override
  String get settingsStremioLine => 'Catalogi, bronnen en ondertitels';

  @override
  String get settingsAppLine => 'Ontwikkelaarsopties';

  @override
  String get settingsAboutLine => 'Ontwikkelaar, community, versie';

  @override
  String get settingsNotSaved =>
      'Kan dit niet opslaan. Het geldt tot je de app sluit.';

  @override
  String get settingsSkystream => 'SkyStream-providers';

  @override
  String get settingsApp => 'Appdata en ontwikkelaar';

  @override
  String sourceNumber(int number) {
    return 'Bron $number';
  }

  @override
  String get librarySelect => 'Selecteren';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString geselecteerd';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$selectedString van $countString geselecteerd';
  }

  @override
  String get librarySelectAll => 'Alles selecteren';

  @override
  String get libraryDeselectAll => 'Alles deselecteren';

  @override
  String get libraryCancelSelection => 'Selectie annuleren';

  @override
  String get librarySelectDone => 'Klaar';

  @override
  String get libraryDeleteSelected => 'Geselecteerde verwijderen';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString verwijderen';
  }

  @override
  String get libraryDeleteOne => 'Deze download verwijderen?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString afleveringen verwijderen?',
      one: '$countString aflevering verwijderen?',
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
      other: '$countString downloads verwijderen?',
      one: '$countString download verwijderen?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return '“$name” wordt van dit apparaat verwijderd.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Deze downloads worden van dit apparaat verwijderd.',
      one: 'Deze download wordt van dit apparaat verwijderd.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Daarmee komt $size vrij.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'Wat al van “$name” is gedownload, wordt verwijderd.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wat daarvan al is gedownload, wordt verwijderd.',
      one: 'Wat daarvan al is gedownload, wordt verwijderd.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Uit de lijst verwijderen?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'De bestanden zijn er niet meer.',
      one: 'Het bestand is er niet meer.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'De bestanden zijn nu niet bereikbaar en blijven dus staan.',
      one: 'Het bestand is nu niet bereikbaar en blijft dus staan.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Kan “$name” niet verwijderen';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Kan $count downloads niet verwijderen',
      one: 'Kan $count download niet verwijderen',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'De bestanden blijven staan. Alleen uit de lijst verwijderen?',
      one: 'Het bestand blijft staan. Alleen uit de lijst verwijderen?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Behouden';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count downloads blijven in de lijst. De mappen zijn nu niet bereikbaar.',
      one: '$count download blijft in de lijst. De map is nu niet bereikbaar.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count downloads konden niet worden verwijderd en blijven in de lijst.',
      one: '$count download kon niet worden verwijderd en blijft in de lijst.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'Dat kan nog niet worden verwijderd. Probeer het zo opnieuw.';

  @override
  String get libraryDeleted => 'Verwijderd';

  @override
  String get libraryCancelDownload => 'Download annuleren';

  @override
  String get libraryCancelQuestion => 'Deze download annuleren?';

  @override
  String libraryCancelBody(String size) {
    return '$size is al gedownload en wordt verwijderd.';
  }

  @override
  String get libraryDownloadFailed => 'Download mislukt';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Kan $count downloads niet starten. Probeer het opnieuw.',
      one: 'Kan de download niet starten. Probeer het opnieuw.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint => 'Begint zodra een andere download klaar is.';

  @override
  String get libraryWaits => 'Gaat vanzelf verder.';

  @override
  String get libraryWaitsNetwork => 'Geen verbinding. Gaat vanzelf verder.';

  @override
  String get libraryWaitsBusy => 'De site is bezet. Gaat vanzelf verder.';

  @override
  String get libraryOnlyWhileOpen => 'Downloadt alleen als SkyStream open is.';

  @override
  String get libraryReasonTooLarge =>
      'Deze schijf kan geen bestanden van meer dan 4 GB aan';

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
    return '$hours u $minutes min';
  }

  @override
  String libraryTimeMinutes(String minutes) {
    return '$minutes min';
  }

  @override
  String get libraryTimeSoon => 'Minder dan 1 min';

  @override
  String get libraryPauseAll => 'Alles pauzeren';

  @override
  String get libraryResumeAll => 'Alles hervatten';

  @override
  String get libraryDownloadAgain => 'Opnieuw downloaden';

  @override
  String get libraryWaitingNetwork => 'Geen verbinding';

  @override
  String get libraryWaitingBusy => 'De site is bezet';

  @override
  String libraryTimeLeft(String time) {
    return '$time resterend';
  }

  @override
  String get playerReasonUnsupported =>
      'dit soort bron werkt niet op dit apparaat';

  @override
  String get homePreviousSlide => 'Vorige dia';

  @override
  String get homeNextSlide => 'Volgende dia';

  @override
  String get bookmarkAdded => 'Aan bladwijzers toegevoegd';

  @override
  String syncedRemoved(String title) {
    return '“$title” uit Trakt verwijderd';
  }

  @override
  String get exploreSource => 'Bron voor Ontdekken';

  @override
  String get exploreSourceMovies => 'Films en series';

  @override
  String get exploreSourceMoviesFrom => 'Films en series van TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Anime van AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Bron voor Ontdekken: $source';
  }

  @override
  String get exploreFilterOn => 'filter aan';

  @override
  String get searchProvidersNone => 'Geen provider gevonden';

  @override
  String get homeRefresh => 'Vernieuwen';

  @override
  String get exploreHeroFailed => 'Kan deze titels niet laden';

  @override
  String get exploreNothingMatches => 'Niets voldoet aan deze filters';

  @override
  String get exploreNothingHere => 'Hier staat nu niets';

  @override
  String get settingsGroupAccounts => 'Accounts en netwerk';

  @override
  String get settingsLinkElsewhere =>
      'Open dit adres op je telefoon of computer';

  @override
  String get settingsLinkNotOpened => 'Kan dit adres niet openen';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'Aflevering $number';
  }

  @override
  String get titleEpisodeNoName => 'Aflevering';

  @override
  String titleEpisodesInRange(String range) {
    return 'Afleveringen $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Score: $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minuten',
      one: '$count minuut',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nog $count minuten',
      one: 'Nog $count minuut',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player is niet geïnstalleerd, dus de ingebouwde speler heeft dit afgespeeld.';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player kon dit niet openen, dus de ingebouwde speler heeft het afgespeeld.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return '$player kan dit misschien niet afspelen.';
  }

  @override
  String get sourcesRefresh => 'Vernieuwen';

  @override
  String get sourcesDetails => 'Details';

  @override
  String get sourcesDetailsHide => 'Verbergen';

  @override
  String sourcesStatusAddons(int count) {
    return 'Status van add-ons · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Nuvio-scrapers · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Add-ons en scrapers · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'Geprobeerde ID\'s: $ids';
  }

  @override
  String get sourcesCopy => 'Kopiëren';

  @override
  String get sourcesCopied => 'Diagnostiek gekopieerd';

  @override
  String get sourcesWhy => 'Waarom?';

  @override
  String get sourcesNoLink => 'Deze bron heeft geen bruikbare link.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Kan $name niet openen.';
  }

  @override
  String get seasonSpecials => 'Specials';

  @override
  String get libraryNoticeRunning => 'Wordt gedownload';

  @override
  String get libraryNoticeFinished => 'Gedownload';

  @override
  String get libraryNoticeStopped => 'Gestopt. Open SkyStream om door te gaan.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Watchparty';

  @override
  String get partyStart => 'Watchparty starten';

  @override
  String get partyAbout =>
      'Iedereen kijkt via de eigen extensies. Jullie zijn steeds op hetzelfde punt en delen de pauzes en de chat.';

  @override
  String get partyCode => 'Code om mee te doen';

  @override
  String get partyShare => 'Delen';

  @override
  String partyInvitation(String title, String code) {
    return 'Kijk met me mee naar “$title” in SkyStream. Open Instellingen, kies “Meedoen met een code” en typ $code.';
  }

  @override
  String get partyHere => 'Nu aanwezig';

  @override
  String get partyInvite => 'Uitnodigen';

  @override
  String get partyChat => 'Chat';

  @override
  String partyYou(String name) {
    return '$name (jij)';
  }

  @override
  String get partyGuest => 'Gast';

  @override
  String get partyHost => 'Host';

  @override
  String get partyReady => 'Klaar om te kijken';

  @override
  String get partyLooking => 'Zoekt een bron';

  @override
  String get partyNoSource => 'Geen bron gevonden';

  @override
  String get partyAway => 'Even weg';

  @override
  String get partyTogether => 'Samen starten';

  @override
  String get partyHostStarts => 'De host start de film.';

  @override
  String get partyComeBack => 'Terug naar de film';

  @override
  String get partyMissing =>
      'Geen van je extensies heeft de film. Kies zelf een bron, dan kijk je met de anderen mee.';

  @override
  String get partyByHand => 'Kies een bron, dan kijk je met de anderen mee.';

  @override
  String get partyEveryone => 'Iedereen mag pauzeren';

  @override
  String get partyLeave => 'Watchparty verlaten';

  @override
  String get partyName => 'Je naam';

  @override
  String get partyJoin => 'Meedoen met een code';

  @override
  String get partyJoinLine =>
      'Samen kijken met iemand die een watchparty heeft gestart';

  @override
  String get partyJoinNow => 'Meedoen';

  @override
  String get partyCodeWrong => 'Een code bestaat uit acht letters en cijfers.';

  @override
  String get partyConnecting => 'Verbinden…';

  @override
  String get partyAgain => 'Opnieuw verbinden…';

  @override
  String get partyNotThere =>
      'Er is geen watchparty met deze code. Misschien is die al afgelopen.';

  @override
  String get partyFull => 'Deze watchparty zit vol.';

  @override
  String get partyTooMany =>
      'Te veel pogingen. Probeer het over een uur opnieuw.';

  @override
  String get partyClosed =>
      'Watchparty\'s zijn nu niet beschikbaar. Probeer het later opnieuw.';

  @override
  String get partyOffline =>
      'Kan de watchparty niet bereiken. Controleer je verbinding.';

  @override
  String get partyOver => 'De watchparty is afgelopen.';

  @override
  String get partyMessage => 'Bericht';

  @override
  String get partySend => 'Versturen';

  @override
  String get partyNoMessages => 'Nog geen berichten';

  @override
  String partyPaused(String name) {
    return '$name heeft voor iedereen gepauzeerd';
  }

  @override
  String get partyYouPaused => 'Je hebt voor iedereen gepauzeerd';

  @override
  String partyWaitingFor(String name) {
    return 'Wachten op $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wachten op $count personen',
      one: 'Wachten op één persoon',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personen aanwezig',
      one: 'Eén persoon aanwezig',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Alleen de host kan pauzeren';

  @override
  String get partyOnlyHostJumps =>
      'Alleen de host kan vooruit- of terugspoelen';

  @override
  String get partyOnlyHostPicks => 'Alleen de host kan kiezen wat er speelt';

  @override
  String get partyGoesOn => 'Je zit nog in de watchparty.';

  @override
  String partySwitch(String title) {
    return 'Overschakelen naar “$title”';
  }

  @override
  String get partyNoSwitch => 'Er kan nu geen andere film worden gekozen.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Opties, ondertitels: $track';
  }

  @override
  String get playerSeekBar => 'Tijdbalk';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count uur',
      one: '$count uur',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minuten',
      one: '$count minuut',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seconden',
      one: '$count seconde',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time van $length';
  }

  @override
  String get playerShowControls => 'Bediening tonen';

  @override
  String get playerNextEpisode => 'Volgende aflevering';

  @override
  String playerNextEpisodeIn(int count) {
    return 'Volgende over $count s';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'Start vanzelf na $count seconden';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Slaat $count fillerafleveringen over',
      one: 'Slaat $count filleraflevering over',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Kan dit niet opslaan.';

  @override
  String get settingsPlayerLine => 'Gebaren, afspelen, kwaliteit, knoppen';

  @override
  String get settingsPlayerGestures => 'Aanraakgebaren';

  @override
  String get settingsPlayerPlayback => 'Afspelen';

  @override
  String get settingsPlayerControls => 'Bediening';

  @override
  String get settingsMaximumVolume => 'Maximaal volume';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · luider dan het origineel';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · geen versterking';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Boven 100% maakt de speler het geluid luider dan het is opgenomen. Zachte films worden luider, harde kunnen vervormen.';

  @override
  String get settingsQualityFilter => 'Kwaliteitsfilter';

  @override
  String get settingsQualityFilterAll => 'Alles tonen (alleen sorteren)';

  @override
  String get settingsQualityFilterAllLine =>
      'Bronnen worden op je kwaliteitsvoorkeur gesorteerd, maar er wordt niets verborgen.';

  @override
  String get settingsQualityFilterHideBelow =>
      'Bronnen onder voorkeur verbergen';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Je ziet alleen bronnen met je voorkeurskwaliteit of hoger. Voldoet er geen, dan zie je alle bronnen.';

  @override
  String get settingsQualityFilterHideAbove =>
      'Bronnen boven voorkeur verbergen';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Je ziet alleen bronnen met je voorkeurskwaliteit of lager (databesparing). Voldoet er geen, dan zie je alle bronnen.';

  @override
  String get settingsQualityFilterNote =>
      'De kwaliteitsvoorkeur (wifi of mobiel) bepaalt de grens voor dit filter.';

  @override
  String get settingsSubtitlesLine => 'Standaard, grootte, kleur, positie';

  @override
  String get settingsSubtitlesAppearance => 'Weergave';

  @override
  String get settingsSubtitlesPreview => 'Voorbeeld van ondertitels';

  @override
  String get settingsNetworkLine => 'DNS via HTTPS, GitHub-proxy';

  @override
  String get settingsDnsLine =>
      'Zoekt siteadressen op via een versleutelde verbinding, in de hele app en de extensies.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · antwoordt niet, dus de DNS van je apparaat wordt gebruikt';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Vul een adres in dat begint met https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host antwoordt niet.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host antwoordt, maar niet als server voor DNS via HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host weigert deze app antwoord te geven.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · blokkeert advertenties';
  }

  @override
  String get settingsSaveAnyway => 'Toch opslaan';

  @override
  String get libraryFolder => 'Downloadlocatie';

  @override
  String get libraryFolderUsual => 'De map Downloads van dit apparaat';

  @override
  String get libraryFolderOther => 'Andere map';

  @override
  String get libraryFolderOtherHint =>
      'Op een kaart, een schijf of ergens anders';

  @override
  String get libraryFolderNote =>
      'Video\'s komen daar in een map met de naam Skystream. Wat je al hebt gedownload, blijft waar het is.';

  @override
  String get libraryFolderTrying => 'Controleren of de app daar kan opslaan…';

  @override
  String get libraryFolderFull => 'Er is geen ruimte meer in die map.';

  @override
  String get libraryFolderNotAllowed =>
      'De app mag daar niet opslaan. Je kunt dat wijzigen in de instellingen van je apparaat.';

  @override
  String get libraryFolderUnwritable =>
      'De app kan niet in die map opslaan. Kies een andere map.';

  @override
  String get libraryFolderGone =>
      'Die map is niet bereikbaar. Zit de schijf of kaart er nog in?';

  @override
  String get libraryFolderNoWindow => 'Op dit apparaat kun je geen map kiezen.';

  @override
  String get libraryParallel => 'Gelijktijdige downloads';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tegelijk',
      one: 'Eén tegelijk',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Verbindingen per download';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count verbindingen',
      one: 'Eén verbinding',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Met meer verbindingen kan het sneller gaan. Sommige sites staan er maar één toe.';

  @override
  String get searchMoviesAndShows => 'Films en series';

  @override
  String searchIn(String what) {
    return 'Zoeken in: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count providers',
      one: '$count provider',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gaven antwoord',
      one: '$count gaf antwoord',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'alle gaven antwoord',
      one: 'gaf antwoord',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mislukt',
      one: '$count mislukt',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count verificaties nodig',
      one: '$count verificatie nodig',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Bezig met zoeken…';

  @override
  String get searchOneSiteCheck => 'Wachten op verificatie bij de site';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tot nu toe $count resultaten',
      one: 'Tot nu toe $count resultaat',
    );
    return '$_temp0';
  }

  @override
  String get gridAddonGone =>
      'Deze add-on staat uit of is niet meer geïnstalleerd';

  @override
  String get gridManageAddons => 'Add-ons beheren';

  @override
  String get exploreSourceStremioFrom => 'Catalogi van je add-ons';

  @override
  String get exploreStremio => 'Stremio ontdekken';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count add-ons',
      one: '$count add-on',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count catalogi',
      one: '$count catalogus',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Nog geen van je add-ons heeft bronnen. Installeer een add-on met bronnen om iets af te spelen.';

  @override
  String get exploreNoAddons => 'Nog geen add-ons';

  @override
  String get exploreNoAddonsHint =>
      'Installeer Cinemeta voor catalogi en daarna een add-on met bronnen.';

  @override
  String get exploreNoCatalogs => 'Geen catalogi om door te bladeren';

  @override
  String get exploreNoCatalogsHint =>
      'Geen van je add-ons heeft er een. Cinemeta wel.';

  @override
  String get exploreCatalogsEmpty => 'Je catalogi zijn nu leeg';

  @override
  String get exploreSearchNone => 'Geen resultaten gevonden';

  @override
  String get exploreSearchNoneHint =>
      'Probeer een andere titel of controleer de spelling.';

  @override
  String homeCheckRunning(String site) {
    return 'Automatische verificatie bij $site…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'In deze bron kun je niet spoelen. Afspelen kan alleen vanaf het begin.';

  @override
  String get playerMinuteMissing =>
      'Er ontbreekt ongeveer een minuut van deze video.';

  @override
  String get playerSubtitlesNotLoaded => 'Kan deze ondertitels niet laden.';

  @override
  String get playerAudioNotPlayable => 'Kan dat audiospoor niet afspelen.';

  @override
  String get playerReasonUndecodable =>
      'dit apparaat kan dit videoformaat niet afspelen';

  @override
  String get settingsDefaultPlayerNote =>
      'Een andere speler moet al geïnstalleerd zijn. Wat je daar kijkt, komt niet in je geschiedenis.';

  @override
  String get settingsLinkQrCode => 'QR-code voor dit adres';

  @override
  String get accountSubtitleServices => 'Ondertiteldiensten';

  @override
  String get accountBuiltIn => 'Ingebouwde toegang';

  @override
  String get accountOwnKey => 'Je eigen API-sleutel';

  @override
  String get accountKeySaved => 'API-sleutel opgeslagen';

  @override
  String get accountNotSet => 'Niet ingesteld';

  @override
  String accountSignedInAs(String name) {
    return 'Ingelogd als $name';
  }

  @override
  String accountSetUp(String service) {
    return '$service is ingesteld.';
  }

  @override
  String get accountKeyOptional => 'API-sleutel (optioneel)';

  @override
  String get accountKeyNeeded => 'Vul je API-sleutel in.';

  @override
  String get accountBothOrNeither =>
      'Vul de naam en het wachtwoord in, of geen van beide.';

  @override
  String get accountShowPassword => 'Wachtwoord tonen';

  @override
  String get accountCreate => 'Account maken';

  @override
  String get accountGetKey => 'Sleutel ophalen';

  @override
  String get accountSubDlFetch =>
      'Of log in om de sleutel te laten ophalen. Je wachtwoord wordt niet bewaard.';

  @override
  String accountKeyUnknown(String service) {
    return '$service kent deze sleutel niet. Kopieer de sleutel opnieuw uit je account.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service accepteert deze naam of dit wachtwoord niet.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Dit $service-account heeft nog geen sleutel. Maak er een op de website.';
  }

  @override
  String accountNoAnswer(String service) {
    return 'Kan $service niet bereiken. Controleer je verbinding.';
  }

  @override
  String accountPause(String service) {
    return '$service vraagt om een pauze. Probeer het later opnieuw.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other:
          '$service vraagt om een pauze. Probeer het over $minutes minuten opnieuw.',
      one: '$service vraagt om een pauze. Probeer het over een minuut opnieuw.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service stuurde een webpagina in plaats van gegevens. Misschien houdt je netwerk of een robotverificatie het tegen. Probeer een ander netwerk.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service stuurde een webpagina in plaats van gegevens. Misschien houdt je netwerk of een robotverificatie het tegen. Probeer een ander netwerk, of schakel DNS via HTTPS in bij Instellingen › Netwerk.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service gaf een antwoord dat SkyStream niet begrijpt.';
  }

  @override
  String get accountUnprotected =>
      'De beveiligde opslag van deze computer neemt de inloggegevens van SkyStream niet aan. Ze staan nu in het instellingenbestand van de app, waar andere programma\'s ze kunnen lezen.';

  @override
  String get settingsIntegrations => 'Integraties en metadata';

  @override
  String get settingsIntegrationsLine => 'TMDB-sleutel, knoppen voor overslaan';

  @override
  String get settingsMetadata => 'Metadata';

  @override
  String get settingsSkipping => 'Knoppen voor overslaan';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Vindt de intro en aftiteling van anime · Bèta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Vindt de intro van series · Bèta';

  @override
  String get accountTmdbKey => 'API-sleutel van TMDB';

  @override
  String get accountTmdbNuvio => 'Gebruikt de sleutel van Nuvio';

  @override
  String get accountTmdbMissing =>
      'Niet ingesteld. Nodig voor Ontdekken en posters.';

  @override
  String get accountTmdbHelp =>
      'Films en series in Ontdekken, posters en beschrijvingen komen van TMDB. Een eigen sleutel is gratis.';

  @override
  String get accountTmdbLongToken =>
      'Dit is het lange toegangstoken van TMDB. Kopieer de kortere API-sleutel.';

  @override
  String get accountTmdbEnter => 'Sleutel invullen';

  @override
  String get accountNuvioTmdbKey => 'TMDB-sleutel van Nuvio verwijderen';

  @override
  String get accountNuvioTmdbKeyLine =>
      'Eerder opgeslagen voor de plug-ins van Nuvio';

  @override
  String get accountNuvioTmdbRemove => 'TMDB-sleutel van Nuvio verwijderen?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'De plug-ins van Nuvio gebruiken dan dezelfde sleutel als de rest van de app.';

  @override
  String accountSignInEnded(String service) {
    return 'Je login bij $service is verlopen.';
  }

  @override
  String get accountSignInAgain =>
      'Log opnieuw in via Instellingen › Accounts.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Trackers';

  @override
  String get accountSectionLine => 'Ondertitels, trackers, Debrid en meer';

  @override
  String get accountConnected => 'Gekoppeld';

  @override
  String get accountNotConnected => 'Niet gekoppeld';

  @override
  String get accountEnded => 'Deze login is verlopen. Log opnieuw in.';

  @override
  String get accountStuck =>
      'SkyStream kan deze inloggegevens niet lezen. Probeer het nog eens of log opnieuw in.';

  @override
  String get accountStuckKeyring =>
      'SkyStream kan deze inloggegevens niet lezen. Ontgrendel je sleutelbos of log opnieuw in.';

  @override
  String accountConnect(String service) {
    return '$service koppelen';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Open de pagina van $service en geef SkyStream daar toestemming. De code is al voor je ingevuld.';
  }

  @override
  String get accountCodeHelpScan => 'Of scan de QR-code met je telefoon.';

  @override
  String get accountCodeHelpTv =>
      'Scan de QR-code met je telefoon, of ga op een ander apparaat naar het adres en typ de code. Geef SkyStream daar dan toestemming.';

  @override
  String accountCodeOpen(String site) {
    return '$site openen';
  }

  @override
  String get accountCodeCopy => 'Code kopiëren';

  @override
  String get accountCodeAsking => 'Code wordt aangevraagd…';

  @override
  String accountCodeWaiting(String service) {
    return 'Wachten op $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return 'Kan $service niet bereiken. Nieuwe poging…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Er is geen browser geopend. Ga op een ander apparaat naar $address en typ de code.';
  }

  @override
  String get accountCodeExpired => 'De code is verlopen.';

  @override
  String get accountCodeNew => 'Nieuwe code aanvragen';

  @override
  String accountDeclined(String service) {
    return 'Je hebt bij $service geen toestemming gegeven.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service gaf alleen leesrechten, dus er kon niets worden verstuurd. Geef SkyStream ook schrijfrechten.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service accepteert deze versie van SkyStream niet. Een update kan helpen.';
  }

  @override
  String get accountNotKept =>
      'Dit apparaat kon de inloggegevens niet opslaan, dus je account is niet gekoppeld.';

  @override
  String get accountNoOwnBrowser =>
      'De eigen browser van SkyStream kan niet starten.';

  @override
  String get accountNoOwnBrowserWindows =>
      'De eigen browser van SkyStream kan niet starten. In Windows 10 is daarvoor WebView2 Runtime van Microsoft nodig.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Kan $service niet koppelen';
  }

  @override
  String accountIsConnected(String service) {
    return '$service is gekoppeld.';
  }

  @override
  String get accountDisconnect => 'Ontkoppelen';

  @override
  String accountDisconnectAsk(String service) {
    return '$service ontkoppelen?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'Wat je hebt bekeken, blijft op $service staan.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count “Bekeken”-markeringen zijn nog niet verstuurd en gaan verloren.',
      one: 'Eén “Bekeken”-markering is nog niet verstuurd en gaat verloren.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Je login bij $service is verlopen';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream kan je inloggegevens voor $service niet lezen';
  }

  @override
  String accountRenewBody(String service) {
    return 'Log opnieuw in om te blijven synchroniseren wat je kijkt. Als je ontkoppelt, blijft wat je hebt bekeken op $service staan.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count “Bekeken”-markeringen zijn nog niet verstuurd. Als je ontkoppelt, gaan die verloren.',
      one: 'Eén “Bekeken”-markering is nog niet verstuurd. Als je ontkoppelt, gaat die verloren.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Opnieuw inloggen';

  @override
  String get playerTooHeavy => 'Deze video is te zwaar voor dit apparaat.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Deze video is te zwaar voor dit apparaat. Lichter: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'de verbinding is niet veilig, controleer de datum en tijd van je apparaat';

  @override
  String get playerReasonLinkGone => 'de link werkt niet meer';

  @override
  String get playerPanelSourceSoftware => 'Softwarematig gedecodeerd';

  @override
  String get playerPanelSourceChecked => 'Geverifieerd bij de site';

  @override
  String get playerPanelAudioUnread => 'Kan de audiosporen niet lezen';

  @override
  String get playerPanelAudioDelayKept => 'Onthouden voor deze titel';

  @override
  String get playerPanelTrackForced => 'Geforceerd';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'Commentaar';

  @override
  String get playerPanelSubtitleFailed => 'Laden mislukt · Opnieuw proberen';

  @override
  String get playerPanelSubtitleUnread => 'Kan de ondertitels niet lezen';

  @override
  String get playerPanelSubtitleNoEpisode =>
      'Deze aflevering staat niet in het bestand';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Dit apparaat heeft geen app om bestanden te kiezen';

  @override
  String get playerPanelSubtitleSecond => 'Tweede ondertitels';

  @override
  String get playerSearchAllLanguages => 'Alle talen';

  @override
  String get playerStyleStyled => 'Opgemaakte ondertitels';

  @override
  String get playerStyleAsMade => 'Zoals gemaakt';

  @override
  String get playerStyleMine => 'Mijn stijl';

  @override
  String get playerStatsEngine => 'Engine';

  @override
  String get playerStatsPicture => 'Beeld';

  @override
  String get playerStatsVideo => 'Video';

  @override
  String get playerStatsHardware => 'hardware';

  @override
  String get playerStatsSoftware => 'software';

  @override
  String get playerStatsBuffer => 'Buffer';

  @override
  String get playerStatsDropped => 'Gemiste frames';

  @override
  String get playerStatsRow => 'Afspeelstatistieken';

  @override
  String get playerStatsRowLine =>
      'Toont decoder, bitrate, buffer en gemiste frames over de film';

  @override
  String get playerSeekPicturesRow => 'Beelden bij de tijdbalk';

  @override
  String get playerSubtitleLanguageAuto =>
      'De taal van de app, of Engels als die er niet is';

  @override
  String playerStartupTrying(String source) {
    return 'Poging met $source';
  }

  @override
  String get playerStartupChecking => 'Bronnen worden gecontroleerd…';

  @override
  String get playerStartupHeld => 'Kies een bron';

  @override
  String get playerStartupChooseFile => 'Kies een bestand';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bestanden',
      one: '$count bestand',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Opnieuw proberen';

  @override
  String get playerStartupElsewhere => 'Openen in andere speler';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Openen in $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player kan $headers niet meesturen, en deze bron heeft dat misschien nodig.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player start vanaf het begin.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player staat niet op dit apparaat.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player heeft de link niet geopend.';
  }

  @override
  String get nuvioSearchForStreams => 'Bronnen zoeken';

  @override
  String get stremioSearchAddons => 'Add-ons doorzoeken';

  @override
  String sourcesDebridSending(String service) {
    return 'Magnet wordt naar $service gestuurd…';
  }

  @override
  String get sourcesDebridReading => 'Inhoud van torrent lezen…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: wordt voorbereid…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: $percent% gedownload';
  }

  @override
  String get sourcesDebridUnlocking => 'Directe link wordt gemaakt…';

  @override
  String get titleForgetFailed =>
      'Kan deze titel niet uit de geschiedenis verwijderen';

  @override
  String get titleStillLoading =>
      'Nog aan het laden. Dit duurt langer dan normaal.';

  @override
  String get titleOpening => 'Wordt geopend…';

  @override
  String get titleBookmarked => 'In bladwijzers';

  @override
  String get titleNameCopied => 'Gekopieerd naar klembord';

  @override
  String titleRuntimeShort(int count) {
    return '$count min';
  }

  @override
  String titleRuntimeHours(int hours) {
    return '$hours u';
  }

  @override
  String titleRuntimeLong(int hours, int minutes) {
    return '$hours u $minutes min';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'Aflevering $number van seizoen $season';
  }

  @override
  String get titleNextEpisode => 'Volgende aflevering';

  @override
  String titleAirsIn(String episode) {
    return '$episode is te zien over';
  }

  @override
  String get titleAiringNow => 'Nu te zien';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days dagen',
      one: '$days dag',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours u';
  }

  @override
  String get titleSortAscending => 'Afleveringen sorteren, oplopend';

  @override
  String get titleSortDescending => 'Afleveringen sorteren, aflopend';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Afleveringen $from tot en met $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, andere kiezen';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label special $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'Special $episode';
  }

  @override
  String get titleMarkWatched => 'Markeren als bekeken';

  @override
  String get titleMarkUnwatched => 'Markeren als niet bekeken';

  @override
  String get titleMarkUpTo => 'Deze en eerdere markeren als bekeken';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString afleveringen gemarkeerd als bekeken',
      one: '$countString aflevering gemarkeerd als bekeken',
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
      other: '$countString afleveringen gemarkeerd als niet bekeken',
      one: '$countString aflevering gemarkeerd als niet bekeken',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Ongedaan maken: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. Ongedaan maken kan boven de afleveringen.';
  }

  @override
  String get titleMarksUndone => 'Ongedaan gemaakt';

  @override
  String get titleUndoFailed =>
      'Ongedaan maken is mislukt. Probeer het opnieuw.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Kan $season niet laden. Er is niets gemarkeerd.';
  }

  @override
  String get titleMarksNotSaved =>
      'Opslaan is mislukt. Er is niets gemarkeerd.';

  @override
  String titleLoadingSeason(String season) {
    return '$season laden…';
  }

  @override
  String get titleSelectEpisodes => 'Afleveringen selecteren';

  @override
  String get titleSelectThis => 'Selecteren';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString geselecteerd';
  }

  @override
  String get titleSelectAll => 'Alles selecteren';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Alle $countString';
  }

  @override
  String get titleSelectSeasons => 'Alle seizoenen';

  @override
  String get titleStopSelecting => 'Stoppen met selecteren';

  @override
  String get titleUnwatched => 'Niet bekeken';

  @override
  String titleSelectNoSeason(String season) {
    return 'Kan $season niet laden. Er is verder niets geselecteerd.';
  }

  @override
  String get titleFiller => 'Filler';

  @override
  String get titleRecap => 'Terugblik';

  @override
  String get titleSkipFiller => 'Fillerafleveringen overslaan';

  @override
  String get titleSkipFillerLine => 'Filler en terugblikken';

  @override
  String get titleCast => 'Cast';

  @override
  String titleCastVoice(String name) {
    return 'Stem: $name';
  }

  @override
  String get titleTrailers => 'Trailers en extra\'s';

  @override
  String get titleTrailer => 'Trailer';

  @override
  String titleTrailerNumber(int number) {
    return 'Trailer $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked providers',
      one: '$asked provider',
    );
    return '$having van $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count providers doorzocht',
      one: '$count provider doorzocht',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count providers gaven geen antwoord',
      one: '$count provider gaf geen antwoord',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Je providers worden doorzocht';

  @override
  String get titleMoreLikeThis => 'Meer zoals dit';

  @override
  String get nuvioChooseEpisode => 'Aflevering kiezen';

  @override
  String nuvioScraperCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count scrapers',
      one: '$count scraper',
    );
    return '$_temp0';
  }

  @override
  String stremioSearchAddonsForEpisode(int season, int episode) {
    return 'Add-ons doorzoeken: S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count add-ons',
      one: '$count add-on',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bronnen',
      one: '$count bron',
    );
    return '$_temp0, $others niet op te slaan';
  }

  @override
  String get titleTorrentsStay =>
      'Torrents worden op dit apparaat afgespeeld in de ingebouwde speler.';

  @override
  String titleTorrentRefused(String player) {
    return 'Het systeem liet SkyStream niet doorwerken achter $player, dus dit is in de ingebouwde speler geopend.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'Deze torrent heeft meerdere video\'s en $player kan niet vragen welke je wilt. Daarom is dit in de ingebouwde speler geopend.';
  }

  @override
  String get sourcesByHand => 'Handmatig zoeken';

  @override
  String get sourcesByHandHelp =>
      'Typ een titel of een TMDB-ID. Alleen de Nuvio-scrapers zoeken opnieuw.';

  @override
  String get sourcesByHandField => 'Titel of TMDB-ID';

  @override
  String get sourcesByHandNeedsKey =>
      'Zonder TMDB-sleutel werkt alleen een ID, zoals tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'Voor een IMDb-ID is een TMDB-sleutel nodig. Een TMDB-ID werkt zonder.';

  @override
  String get sourcesByHandIsFilm =>
      'Dat is het adres van een film, en dit is een serie.';

  @override
  String get sourcesByHandIsSeries =>
      'Dat is het adres van een serie, en dit is een film.';

  @override
  String get sourcesByHandFailed => 'Kan TMDB niet bereiken. Een ID werkt wel.';

  @override
  String sourcesByHandId(String id) {
    return 'TMDB-ID $id';
  }

  @override
  String get sourcesByHandReset => 'Resetten';

  @override
  String sourcesSearchingFor(String title) {
    return 'Zoekt naar: $title';
  }

  @override
  String get titleFindStreams => 'Naar de bronnen';

  @override
  String get titleDirectLinks => 'Meer bronnen';

  @override
  String get titleDirectFromScrapers => 'Bronnen via TMDB-ID, beste eerst.';

  @override
  String get titleDirectFromAddons => 'Van je add-ons, beste eerst.';

  @override
  String get titleDirectFromBoth => 'Van je add-ons en scrapers, beste eerst.';

  @override
  String get titleStreamsFromAddons => 'Bronnen van je ingeschakelde add-ons';

  @override
  String get titleNoAddonHasIt =>
      'Geen van je add-ons heeft bronnen voor deze titel.';

  @override
  String get titleNoDirectNotLinked =>
      'Deze anime is niet aan TMDB gekoppeld, dus meer bronnen zijn niet te vinden.';

  @override
  String get titleNoDirectNeedsKey =>
      'De app heeft geen TMDB-sleutel, dus meer bronnen zijn niet te vinden.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB heeft de sleutel geweigerd, dus meer bronnen zijn niet te vinden.';

  @override
  String get titleNoDirectUnreachable =>
      'Kan TMDB niet bereiken, dus meer bronnen zijn niet te vinden.';

  @override
  String get titleDetailRelease => 'Release';

  @override
  String get titleDetailAwards => 'Prijzen';

  @override
  String get titleDetailAddon => 'Add-on';

  @override
  String get titleDetailImdbId => 'IMDb-ID';

  @override
  String get titleStatusRumored => 'Gerucht';

  @override
  String get titleStatusPlanned => 'Gepland';

  @override
  String get titleStatusInProduction => 'In productie';

  @override
  String get titleStatusPostProduction => 'Postproductie';

  @override
  String get titleStatusReleased => 'Uitgebracht';

  @override
  String get titleStatusReturning => 'Wordt vervolgd';

  @override
  String get titleStatusEnded => 'Afgelopen';

  @override
  String get titleStatusPilot => 'Pilot';

  @override
  String get titleStatusNotReleased => 'Nog niet uit';

  @override
  String get titleStatusOnHiatus => 'Tijdelijk gestopt';

  @override
  String titleCreditDirector(String names) {
    return 'Regie: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Maker: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Scenario: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names en $count anderen',
      one: '$names en $count ander',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'Download in wachtrij';

  @override
  String get downloadIsStarting => 'Download wordt gestart';

  @override
  String downloadIsRunning(String percent) {
    return 'Wordt gedownload: $percent';
  }

  @override
  String get downloadIsPaused => 'Download gepauzeerd';

  @override
  String get downloadIsWaiting => 'Download wacht';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString procent';
  }

  @override
  String get titleDetailWriter => 'Scenario';

  @override
  String get titleProduction => 'Productie';

  @override
  String titleTagline(String tagline) {
    return '“$tagline”';
  }

  @override
  String get titleSelectSource => 'Bron selecteren';

  @override
  String get titleDownloadChecking => 'Controle loopt…';

  @override
  String get titleDownloadSizeUnknown => 'Grootte onbekend';

  @override
  String get titleDownloadToUsual => 'Wordt opgeslagen in je map Downloads';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Wordt opgeslagen in $folder';
  }

  @override
  String get titleDownloadToApp =>
      'Wordt opgeslagen in de eigen bestanden van SkyStream';

  @override
  String get titleDownloadNone =>
      'Geen van deze bronnen kan worden opgeslagen.';

  @override
  String get titleDownloadBegun => 'Download gestart';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Daarna nog $countString afleveringen, elk van een vergelijkbare bron',
      one: 'Daarna nog $countString aflevering, van een vergelijkbare bron',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Eerste van $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString afleveringen worden gedownload',
      one: '$countString aflevering wordt gedownload',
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

    return 'Alleen $countString van $totalString afleveringen toegevoegd aan je downloads.';
  }

  @override
  String get titleDownloadOpenSettings => 'Apparaatinstellingen';

  @override
  String get titleNoEpisodesNotLinked =>
      'Deze anime is niet aan TMDB gekoppeld, dus er is geen lijst met afleveringen.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'De app heeft geen TMDB-sleutel, dus er is geen lijst met afleveringen.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB heeft de sleutel geweigerd, dus er is geen lijst met afleveringen.';

  @override
  String get titleNoEpisodesUnreachable =>
      'Kan TMDB niet bereiken, dus er is geen lijst met afleveringen.';

  @override
  String get titleCopyOutOfReach =>
      'Kan de gedownloade kopie niet bereiken. Is de kaart of schijf aangesloten?';

  @override
  String get titleSelectEpisode => 'Aflevering selecteren';

  @override
  String get playerReasonLinkNotRenewed =>
      'de link is verlopen en kon niet worden vernieuwd';

  @override
  String get extFilesMissing => 'Bestanden ontbreken';

  @override
  String get extFaultEmpty => 'Vul een adres of een code in';

  @override
  String get extFaultEmptyAddress => 'Vul een adres in';

  @override
  String get extFaultBadAddress => 'Dit is geen webadres en ook geen code';

  @override
  String get extFaultNoAddress => 'Dit is geen webadres';

  @override
  String get extFaultUnknownCode =>
      'Geen repository heeft die code. Controleer of de code klopt.';

  @override
  String get extFaultCodeServiceBusy =>
      'De dienst die de codes kent, is bezet. Probeer het over een minuut opnieuw, of vul het adres van de repository zelf in.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Op dat adres staat een webpagina. Het adres van een add-on leidt naar een bestand, vaak manifest.json.',
      'other': 'Op dat adres staat een webpagina. Het adres van een repository leidt naar een bestand, vaak met .json aan het eind.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Op dat adres staat een bestand, maar het is geen add-on',
      'other': 'Op dat adres staat een bestand, maar het is geen repository',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Het bestand is beschadigd en kan niet worden gelezen. Alleen de eigenaar kan dat herstellen.';

  @override
  String get extFaultChangedKind =>
      'Op dit adres staat iets anders dan eerst. Verwijder het adres en voeg het opnieuw toe.';

  @override
  String get extFollowAgain =>
      'Op dit adres staat nu één repository, geen lijst meer. Stop met volgen en voeg het adres daarna opnieuw toe.';

  @override
  String get extFaultEmptyList => 'Er staat niets in om te installeren';

  @override
  String extFaultTooMany(String count) {
    return 'Er staat meer in dan deze app kan lezen (maximaal $count)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': 'Kan $host niet vinden. Controleer je verbinding en het adres.',
      'other':
          'Kan dat adres niet vinden. Controleer het adres en je verbinding.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Kan geen verbinding maken met $host. Controleer je verbinding of probeer het later.',
      'other': 'Kan geen verbinding maken. Controleer je verbinding of probeer het later.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host doet te lang over een antwoord. Probeer het later opnieuw.',
      'other': 'Het antwoord duurt te lang. Probeer het later opnieuw.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'De verbinding met $host is niet veilig. Controleer de datum en tijd van je apparaat.',
      'other': 'De verbinding is niet veilig. Controleer de datum en tijd van je apparaat.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Als GitHub bij jou geblokkeerd is, schakel dan GitHub-proxy in.';
  }

  @override
  String get extFaultNotFound => 'Er staat niets op dat adres';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host weigert deze app antwoord te geven',
      'other': 'De site weigert deze app antwoord te geven',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          '$host vraagt om een pauze. Probeer het over een paar minuten opnieuw.',
      'other': 'De site vraagt om een pauze. Probeer het over een paar minuten opnieuw.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host heeft nu een storing (fout $number). Probeer het later.',
      'other':
          'De server heeft nu een storing (fout $number). Probeer het later.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Te groot om te laden (maximaal $size)';
  }

  @override
  String get extFaultNoRoom =>
      'Je repository\'s zijn samen te groot. Verwijder er eerst een.';

  @override
  String get extFaultBadDownload => 'De download is beschadigd';

  @override
  String get extFaultWrongPlugin =>
      'De download is een andere extensie dan in de lijst stond en is dus niet geïnstalleerd';

  @override
  String get extFaultNameClash =>
      'Een geïnstalleerde extensie gebruikt dezelfde mapnaam';

  @override
  String get extFaultReservedName =>
      'De naam is gereserveerd voor deze app, dus installeren kan niet';

  @override
  String get extFaultNoSpace => 'Dit apparaat heeft geen ruimte meer';

  @override
  String get extFaultMemory =>
      'Heeft meer werkgeheugen nodig dan dit apparaat kan geven';

  @override
  String get extFaultHung =>
      'Reageerde twee keer niet. Nieuwe poging als de app opnieuw start.';

  @override
  String get extFaultLoadFailed => 'Kan niet worden geladen';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Kan niet worden geladen: $words';
  }

  @override
  String get playerPipRowOn =>
      'Een video gaat ook door in een klein venster als je de app verlaat';

  @override
  String get playerPictureInPicture => 'Beeld-in-beeld';

  @override
  String get playerInPictureInPicture => 'Speelt af in beeld-in-beeld';

  @override
  String get playerBringPictureBack => 'Beeld terughalen';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'Nog $time van $length';
  }

  @override
  String get playerShowTimeLeft => 'Resterende tijd tonen';

  @override
  String get playerShowTimePlayed => 'Verstreken tijd tonen';

  @override
  String get playerAutoplayNextTitle => 'Volgende aflevering afspelen';

  @override
  String get playerAutoplayNextOn =>
      'De volgende aflevering start vanzelf als er een is afgelopen';

  @override
  String get playerAutoplayNextOff =>
      'De volgende aflevering wordt voorgesteld, maar start niet vanzelf';

  @override
  String get settingsSkipFillerLine =>
      'Slaat filler en terugblikken in anime over';

  @override
  String get playerBufferLength => 'Bufferlengte';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'Tot $minutes min';
  }

  @override
  String get playerBufferLengthNote =>
      'Een langere buffer vangt een haperende verbinding op. Het werkgeheugen bepaalt de grens: hoe beter het beeld, hoe minder minuten erin passen.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'Tot $minutes min, HLS-video\'s tot 2 min';
  }

  @override
  String get playerDecoder => 'Decoder';

  @override
  String get playerDecoderAutoLine => 'Wat bij dit apparaat past';

  @override
  String get playerDecoderDeviceFirst => 'Eerst apparaat';

  @override
  String get playerDecoderDeviceFirstLine =>
      'De app decodeert wat het apparaat niet kan';

  @override
  String get playerDecoderAppFirst => 'Eerst app';

  @override
  String get playerDecoderAppFirstLine =>
      'Probeer dit bij beeldstoringen. Het kost meer stroom';

  @override
  String get playerDecoderDeviceOnly => 'Alleen apparaat';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'Wat het apparaat niet kan decoderen, speelt niet af';

  @override
  String get playerDecoderAppSound => 'Beeld via apparaat, geluid via app';

  @override
  String get playerDecoderAppSoundLine =>
      'Probeer dit als het geluid ontbreekt of hapert';

  @override
  String get playerDecoderDeviceSound =>
      'Beeld via apparaat, geluid eerst via apparaat';

  @override
  String get playerDecoderDeviceSoundLine =>
      'De app decodeert alleen geluid dat het apparaat niet kan decoderen';

  @override
  String get playerDecoderSwitchOn =>
      'De videokaart decodeert video\'s, dat spaart stroom';

  @override
  String get playerDecoderSwitchOff =>
      'De processor decodeert video\'s. Dat kan helpen bij beeldstoringen';

  @override
  String get playerNightMode => 'Nachtmodus';

  @override
  String get playerNightModeLine =>
      'Maakt zachte stemmen luider en harde geluiden zachter';

  @override
  String get playerNightModeNotHls =>
      'Maakt zachte stemmen luider en harde geluiden zachter, maar niet in HLS-video\'s';

  @override
  String get playerPassthrough => 'Audio-passthrough';

  @override
  String get playerPassthroughAutoLine =>
      'De tv of receiver krijgt het originele geluid, zoals Dolby, als die het kan afspelen';

  @override
  String get playerPassthroughOffLine =>
      'Dit apparaat decodeert het geluid. Probeer dit als je niets hoort';

  @override
  String get playerPassthroughNightMode =>
      'Niet in gebruik zolang de nachtmodus aanstaat';

  @override
  String get playerPassthroughAppSound =>
      'Niet in gebruik zolang de app het geluid decodeert';

  @override
  String get playerAdvanced => 'Geavanceerd';

  @override
  String get playerToneMapping => 'Tonemapping';

  @override
  String get playerToneMappingNote =>
      'Hoe een HDR-video eruitziet op een scherm zonder HDR. Probeer een andere als films te donker of te flets zijn.';

  @override
  String get playerDeinterlace => 'Deinterlacing';

  @override
  String get playerDeinterlaceNote =>
      'Haalt de fijne lijnen weg die je in tv-opnamen bij beweging ziet.';

  @override
  String get playerBackgroundAudio => 'Afspelen op de achtergrond';

  @override
  String get playerBackgroundAudioLine =>
      'Je hoort een video ook als je een andere app opent of het scherm uitzet';

  @override
  String get settingsCrashNotice => 'SkyStream is onverwacht gesloten.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Rapport via $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Rapport delen';

  @override
  String get settingsCrashNoticeSave => 'Rapport opslaan…';

  @override
  String get settingsResetAlso =>
      'Downloads en je inloggegevens voor trackers en debrid blijven. Ondertitelaccounts en je eigen API-sleutels worden uit de app verwijderd.';

  @override
  String get settingsResetConfirm => 'Resetten';

  @override
  String get settingsResetClearing => 'Wordt gewist…';

  @override
  String get settingsResetDone =>
      'Instellingen, bladwijzers en geschiedenis zijn gewist.';

  @override
  String get settingsResetRefused =>
      'Resetten is mislukt. Er is niets gewijzigd.';

  @override
  String get settingsResetNeedsRoom =>
      'Misschien is er wat vrije ruimte nodig.';

  @override
  String get settingsResetPartly => 'Niet alles kon worden gewist.';

  @override
  String get settingsResetAgain =>
      'Start SkyStream opnieuw en probeer het nog eens. Misschien is er wat vrije ruimte nodig.';

  @override
  String get settingsFactoryStays =>
      'Voltooide downloads blijven op dit apparaat, maar SkyStream toont ze niet meer. SkyStream sluit als het klaar is. Open de app daarna weer om opnieuw te beginnen.';

  @override
  String get settingsFactorySure =>
      'Ik begrijp dat dit niet ongedaan kan worden gemaakt';

  @override
  String get settingsFactoryStopped =>
      'De reset is gestopt. Onvoltooide downloads zijn misschien weg, al het andere is zoals het was. Maak ruimte vrij en probeer het opnieuw.';

  @override
  String get settingsFactoryDownloads =>
      'Onvoltooide downloads konden niet worden verwijderd.';

  @override
  String get settingsFactoryDownloadsOff =>
      'Downloads werken weer zodra je SkyStream opnieuw start.';

  @override
  String get settingsFactorySignIns =>
      'Je inloggegevens konden niet worden verwijderd: de wachtwoordopslag van het systeem is vergrendeld of reageert niet.';

  @override
  String get settingsFactoryRest => 'De rest verwijderen';

  @override
  String get settingsFactoryRefused =>
      'Android liet SkyStream de gegevens niet verwijderen. Het kan wel op de pagina App-info van Android: Opslag, dan Gegevens wissen.';

  @override
  String get settingsFactoryOpenSettings => 'App-info openen';

  @override
  String get settingsFactoryDone =>
      'Klaar. Open SkyStream weer om opnieuw te beginnen.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream kon nog niet alles verwijderen. Misschien heeft een andere app nog een bestand open.';

  @override
  String get settingsResetOnly => 'Instellingen resetten';

  @override
  String get settingsResetOnlyLine =>
      'Je instellingen gaan terug naar de standaardwaarden en de inloggegevens die erbij zijn opgeslagen, worden verwijderd. Al het andere blijft.';

  @override
  String get settingsSearch => 'Zoeken in instellingen';

  @override
  String get settingsLogs => 'Logs';

  @override
  String get settingsLogsNote =>
      'Wat de app onlangs deed, het nieuwste eerst. Een rapport bevat dit ook, met recente crashes en gegevens over je apparaat. Er kunnen titels, sites en mapnamen in staan; wachtwoorden en sleutels zijn eruit gehaald.';

  @override
  String get settingsLogsEmpty => 'Er is nog niets vastgelegd.';

  @override
  String get settingsReportSaveAs => 'Opslaan…';

  @override
  String get settingsReportSave => 'Rapport opslaan';

  @override
  String get settingsReportSaveLine => 'Als tekstbestand in Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Opgeslagen als $file';
  }

  @override
  String get settingsReportFailed => 'Kan het rapport niet maken.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream mag hier geen bestanden opslaan. Sta dat toe in de instellingen van het apparaat.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count licenties',
      one: '$count licentie',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Gemaakt met Flutter';

  @override
  String get settingsLicencesUnread => 'Kan de licenties niet lezen.';

  @override
  String get settingsStorage => 'Opslag en reset';

  @override
  String get settingsCacheNotCleared =>
      'Een deel van de cache kon niet worden gewist.';

  @override
  String updateYouHave(String version) {
    return 'Je hebt $version';
  }

  @override
  String get updateWhatsNew => 'Nieuw in deze versie';

  @override
  String get updateHide => 'Verbergen';

  @override
  String get updateHideLine =>
      'Met Terug verberg je dit. De download gaat door.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version is klaar om te installeren.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Installeer via $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream mag nog geen apps installeren. Sta dat toe en probeer het opnieuw.';

  @override
  String get updateNotOpened =>
      'Het installatieprogramma is niet geopend. Probeer het opnieuw.';

  @override
  String get updateGone =>
      'Het gedownloade bestand is weg. Download het opnieuw.';

  @override
  String get updateStopped => 'De download is gestopt. Probeer het opnieuw.';

  @override
  String get updateNoNetwork =>
      'De update kon niet worden gedownload: geen netwerk.';

  @override
  String get updateDamaged => 'Het bestand is beschadigd. Probeer het opnieuw.';

  @override
  String updateNoRoom(String size) {
    return 'Er is niet genoeg ruimte: de update heeft $size nodig.';
  }

  @override
  String get updateNoFile =>
      'Deze release heeft geen bestand voor je apparaat.';

  @override
  String get updateOpenPage => 'Releasepagina openen';

  @override
  String updateUpToDate(String when) {
    return 'Up-to-date · gecontroleerd: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version is beschikbaar';
  }

  @override
  String updateComing(String percent) {
    return 'Wordt gedownload · $percent';
  }

  @override
  String get updateReadyLine => 'Klaar om te installeren';

  @override
  String get updateChecking => 'Controle loopt…';

  @override
  String get updateNeverChecked => 'Nog niet gecontroleerd';

  @override
  String get updateCheckNoNetwork => 'Controle mislukt: geen netwerk';

  @override
  String get updateCheckNoAnswer => 'Controle mislukt: GitHub antwoordt niet';

  @override
  String get updateCheckTooMany =>
      'Controle mislukt: te veel verzoeken. Probeer het later opnieuw.';

  @override
  String get updateCheckUnread =>
      'Controle mislukt: antwoord van GitHub niet te lezen';

  @override
  String get providersAllOff => 'Je providers staan uit';

  @override
  String get providersAllOffBody => 'Schakel er een in via Extensies.';

  @override
  String get playerKeepRunningChannel => 'Torrents in een andere speler';

  @override
  String get playerKeepRunningTitle => 'SkyStream blijft actief';

  @override
  String get playerKeepRunningText =>
      'De andere speler krijgt de video van hier. Met Stoppen stopt die ook daar.';

  @override
  String get playerKeepRunningStop => 'Stoppen';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Dit is een $system-add-on. Voeg die toe bij $page.',
      'other': 'Dit is een $system-repository. Voeg die toe bij $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Controle loopt…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Repository $done van $total wordt gecontroleerd…',
      one: '$total repository wordt gecontroleerd…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count providers worden bijgewerkt…',
      one: '$count provider wordt bijgewerkt…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Offline · providers werken nog';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hebben aandacht nodig',
      one: '$count heeft aandacht nodig',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Kan $name niet controleren';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Kan $count repository\'s niet controleren',
      one: 'Kan $count repository niet controleren',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    return '$count bijgewerkt';
  }

  @override
  String get extHubUpToDate => 'Up-to-date';

  @override
  String get extHubAutomatic => 'Automatische updates';

  @override
  String get extNotChecked => 'Nog niet gecontroleerd';

  @override
  String extChecked(String when) {
    return '$when gecontroleerd';
  }

  @override
  String get extAgoNow => 'zojuist';

  @override
  String extAgoMinutes(int count) {
    return '$count min geleden';
  }

  @override
  String extAgoHours(int count) {
    return '$count uur geleden';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dagen geleden',
      one: '$count dag geleden',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Wordt geïnstalleerd…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Wordt bijgewerkt naar $version…';
  }

  @override
  String get extRowUpdating => 'Wordt bijgewerkt…';

  @override
  String get extRowRemoving => 'Wordt verwijderd…';

  @override
  String get extRowLoading => 'Laden…';

  @override
  String get extRowInstallFailed => 'Installeren mislukt';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Bijwerken naar $version mislukt';
  }

  @override
  String get extRowUpdateFailed => 'Bijwerken mislukt';

  @override
  String get extRowRemoveFailed => 'Verwijderen mislukt';

  @override
  String extRowUpdatedTo(String version) {
    return 'Bijgewerkt naar $version';
  }

  @override
  String get extRowUpdated => 'Bijgewerkt';

  @override
  String get extRowRemoved => 'Verwijderd';

  @override
  String extRowNewer(String version) {
    return 'Versie $version is beschikbaar';
  }

  @override
  String extCheckRunning(String host) {
    return 'Verificatie bij $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'Kan $host niet bereiken';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host blokkeert deze app';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host leidt naar een andere site';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host vraagt nog om verificatie';
  }

  @override
  String get extCheckOutdated => 'Nieuwere Android System WebView nodig';

  @override
  String extCheckRefused(String host) {
    return '$host weigert deze app nog steeds';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host blijft om verificatie vragen';
  }

  @override
  String get extInstallCopy => 'Deze kopie installeren';

  @override
  String extInstallNamed(String name) {
    return '$name installeren';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Deze kopie van $name installeren';
  }

  @override
  String get extNotInAnyRepository => 'Niet in een repository';

  @override
  String get extBadgeDown => 'Storing';

  @override
  String get extBadgeSlow => 'Traag';

  @override
  String get extBadgeBeta => 'Bèta';

  @override
  String get extBadgeNew => 'Nieuw';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString providers',
      one: '$countString provider',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString geïnstalleerd';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString nieuw';
  }

  @override
  String get extRepoEmpty => 'Bevat niets';

  @override
  String get extRepoFailed => 'Laden mislukt';

  @override
  String extRepoFrom(String name) {
    return 'Via $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Volgt $countString repository\'s',
      one: 'Volgt $countString repository',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'In repository\'s';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString providers doorzoeken',
      one: '$countString provider doorzoeken',
      zero: 'Providers zoeken',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Geen provider gevonden voor “$query”';
  }

  @override
  String get extNothingInstalled =>
      'Nog niets geïnstalleerd. Open hieronder een repository om providers te installeren.';

  @override
  String get extFirstRunTitle =>
      'Voeg een repository toe om providers te krijgen';

  @override
  String get extFirstRunBody =>
      'In repository\'s staan providers die je kunt installeren. Plak een adres of typ een code.';

  @override
  String get extAddRepository => 'Repository toevoegen';

  @override
  String get refreshRepository => 'Vernieuwen';

  @override
  String extensionSystemOff(String system) {
    return '$system staat uit';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Instellingen · versie $version';
  }

  @override
  String get extFormProviders => 'Providers';

  @override
  String get extFormNoneOn => 'Er staat geen provider aan';

  @override
  String get extFormAddress => 'Adres van website';

  @override
  String get extFormAddressOwn => 'Van de extensie zelf';

  @override
  String get extFormAddressOther => 'Ander adres…';

  @override
  String get extFormNothing => 'Hier valt niets in te stellen.';

  @override
  String get extFormSwitchOn =>
      'Schakel de extensie in om alle instellingen te zien.';

  @override
  String get extFormNotRunning => 'De extensie is nu niet actief';

  @override
  String get extFormReading => 'Instellingen lezen…';

  @override
  String extFormMissing(String reason) {
    return 'Mogelijk ontbreken er instellingen: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Wijzigingen weggooien?';

  @override
  String get extFormDiscard => 'Weggooien';

  @override
  String get extFormKeepEditing => 'Verder bewerken';

  @override
  String get extFormNotSaved =>
      'Opslaan is mislukt. Je wijzigingen staan er nog. Probeer het opnieuw.';

  @override
  String get extFormNoRoom =>
      'Opslaan is mislukt: dit apparaat heeft geen ruimte meer. Je wijzigingen staan er nog. Maak ruimte vrij en sla dan opnieuw op.';

  @override
  String get extFormSaved => 'Instellingen opgeslagen';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$off van $all providers staan uit',
      one: '$off van $all providers staat uit',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'Hiermee installeer je versie $version uit $repoName in plaats van je huidige kopie. Updates komen daarna alleen nog van $repoName.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Wat je in deze extensie hebt ingesteld, ook wachtwoorden, blijft bij je huidige kopie en komt terug als je teruggaat. De nieuwe kopie begint helemaal opnieuw. Installeer die alleen als je $repoName vertrouwt.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Verder vanaf $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Verder vanaf $time, waar je op een ander apparaat was gestopt';
  }

  @override
  String extInstallFrom(String name) {
    return 'Installeren uit $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Updates van';

  @override
  String get extDetailAlsoIn => 'Ook in';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version ($newer beschikbaar)';
  }

  @override
  String get extDetailAuthors => 'Auteurs';

  @override
  String get extDetailLanguages => 'Talen';

  @override
  String get extDetailTypes => 'Soorten';

  @override
  String get extDetailSize => 'Grootte';

  @override
  String get extDetailPackage => 'Pakket-ID';

  @override
  String get extDetailUnlisted =>
      'Blijft werken, maar krijgt geen updates meer';

  @override
  String extDetailUndo(String name) {
    return 'Installeer opnieuw uit $name om dit ongedaan te maken';
  }

  @override
  String extRemoveBody(String name) {
    return 'Bladwijzers van $name blijven. Wat je in deze extensie hebt ingesteld, ook wachtwoorden, blijft op dit apparaat tot je het verwijdert.';
  }

  @override
  String get extForget => 'Instellingen verwijderen';

  @override
  String extForgetTitle(String name) {
    return 'Instellingen van $name verwijderen?';
  }

  @override
  String get extForgetBody =>
      'Alles wat deze extensie op dit apparaat heeft bewaard, verdwijnt, ook wachtwoorden. Als je de extensie opnieuw installeert, begint die helemaal opnieuw.';

  @override
  String extForgotten(String name) {
    return 'Instellingen van $name verwijderd';
  }

  @override
  String extToastInstalled(String name) {
    return '$name geïnstalleerd';
  }

  @override
  String extToastUpdated(String name) {
    return '$name bijgewerkt';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Kan $name niet installeren';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Kan $name niet bijwerken';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Kan $name niet verwijderen';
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
          'Hiermee verwijder je de repository en de $countString providers die daaruit zijn geïnstalleerd.',
      one:
          'Hiermee verwijder je de repository en $countString provider die daaruit is geïnstalleerd.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Hiermee verwijder je de repository.';

  @override
  String get extRemoveRepoNothing => 'Er is niets uit geïnstalleerd.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString providers blijven en krijgen updates van $name.',
      one: '$countString provider blijft en krijgt updates van $name.',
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
      other: '$countString providers blijven, maar krijgen geen updates meer.',
      one: '$countString provider blijft, maar krijgt geen updates meer.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'De bijbehorende instellingen blijven op dit apparaat, ook wachtwoorden.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return '$name wordt niet meer gevolgd.';
  }

  @override
  String get extRemoveRepoChanged => 'Er is intussen iets veranderd.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'Hiermee installeer je versie $version uit $repoName. Updates komen daarna alleen nog van $repoName.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'Wat de verwijderde kopie op dit apparaat heeft achtergelaten, ook wachtwoorden, blijft van die kopie. De nieuwe kopie kan het niet lezen. Installeer die alleen als je $repoName vertrouwt.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Speelt torrents af via je debriddienst, als directe links.';

  @override
  String get debridNotPremium => 'Geen premiumaccount';

  @override
  String debridCodeRefused(String service) {
    return '$service accepteert de code niet meer';
  }

  @override
  String get debridCodeUnread => 'De opgeslagen code is nu niet te lezen';

  @override
  String get debridStoreUnread => 'De beveiligde opslag is nu niet te lezen';

  @override
  String get debridService => 'Dienst';

  @override
  String get debridCode => 'Code';

  @override
  String get debridShowCode => 'Code tonen';

  @override
  String debridCodeFrom(String page) {
    return 'Kopieer de code van $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Vul je code van $service in.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Vul je code van $service in. Een opgeslagen code is nu niet te lezen.';
  }

  @override
  String get debridCodeSaved => 'Er is een code opgeslagen.';

  @override
  String get debridReplace => 'Vervangen';

  @override
  String debridCodeWrong(String service) {
    return 'Volgens $service klopt deze code niet. Kopieer de code opnieuw van je accountpagina.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service gaf niet op tijd antwoord.';
  }

  @override
  String get debridOffline => 'Je lijkt offline te zijn.';

  @override
  String debridTrouble(String service) {
    return '$service heeft nu een storing.';
  }

  @override
  String debridTooMany(String service) {
    return '$service kreeg te veel verzoeken. Wacht een minuut.';
  }

  @override
  String debridBlocked(String service) {
    return '$service weigert dit netwerk. Dat kan aan een VPN of aan je internetprovider liggen.';
  }

  @override
  String debridLocked(String service) {
    return '$service heeft dit account geblokkeerd.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service meldt: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service gaf een antwoord dat SkyStream niet kan lezen. Probeer het later opnieuw.';
  }

  @override
  String get debridNotSaved =>
      'De code kon niet worden opgeslagen. Is de schijf vol?';

  @override
  String get debridNotDeleted =>
      'De code kon niet worden verwijderd. Is de schijf vol?';

  @override
  String get debridCodeUnreadNote =>
      'De opgeslagen code is nu niet te lezen. Debrid staat uit tot dat weer kan.';

  @override
  String get debridStoreUnreadNote =>
      'De beveiligde opslag is nu niet te lezen. Een code die daarin is opgeslagen, werkt pas als dat weer kan.';

  @override
  String get debridDisconnectBody =>
      'De opgeslagen code wordt verwijderd. Om opnieuw te koppelen, moet je die weer invullen.';

  @override
  String get libraryReasonDebridSignIn => 'Log in bij je debriddienst';

  @override
  String get libraryReasonDebridAccount => 'Debridaccount neemt nu niets aan';

  @override
  String get libraryReasonDebridFetch => 'Debriddienst kon dit niet ophalen';

  @override
  String get libraryDebridFetches => 'Debriddienst haalt dit op';

  @override
  String get libraryNoticeOpen => 'Open SkyStream om door te gaan.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString downloads',
      one: '$countString download',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count downloads voltooid',
      one: '$count download voltooid',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count downloads gestopt',
      one: '$count download gestopt',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'Wachten tot dit apparaat meer werkgeheugen vrij heeft';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Alles installeren ($countString)';
  }

  @override
  String get extAllInstalled => 'Alles geïnstalleerd';

  @override
  String get extStop => 'Stoppen';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$atString van $totalString wordt geïnstalleerd…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString mislukt';
  }

  @override
  String get extInstallStopped => 'Gestopt';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString komen uit een andere repository',
      one: '$countString komt uit een andere repository',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Geïnstalleerd uit $name';
  }

  @override
  String get extStopFollowing => 'Niet meer volgen';

  @override
  String extStopFollowingAsk(String name) {
    return '$name niet meer volgen?';
  }

  @override
  String get extStopFollowingBody =>
      'De toegevoegde repository\'s blijven, met hun extensies. Nieuwe repository\'s uit deze collectie worden niet meer toegevoegd.';

  @override
  String get extCollectionBrought => 'Heeft deze repository\'s toegevoegd';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count andere repository\'s uit de lijst staan hier niet.',
      one: '$count andere repository uit de lijst staat hier niet.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone =>
      'Geen van de repository\'s uit deze collectie staat hier.';

  @override
  String get extAddHelp => 'Plak een adres of typ een code.';

  @override
  String get extAddField => 'Adres of code van repository';

  @override
  String get extAddPaste => 'Plakken';

  @override
  String get extAddNothingToPaste => 'Er is geen tekst om te plakken';

  @override
  String get extAddAdd => 'Toevoegen';

  @override
  String get extAddAdding => 'Wordt toegevoegd…';

  @override
  String extAddReading(int done, int total) {
    return '$done van $total repository\'s…';
  }

  @override
  String extAddOpenPage(String page) {
    return '$page openen';
  }

  @override
  String extAddAdded(String name, String what) {
    return '$name toegevoegd · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return '$name toegevoegd';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repository\'s van $name toegevoegd',
      one: '$count repository van $name toegevoegd',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return '$count van $total repository\'s van $name toegevoegd';
  }

  @override
  String extAddAlready(String name) {
    return 'Al toegevoegd · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Instellingen, aandacht nodig';

  @override
  String extNewsUpdatedOne(String name) {
    return '$name bijgewerkt';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return '$first en $second bijgewerkt';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count providers bijgewerkt',
      one: '$count provider bijgewerkt',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Nieuwe provider: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Nieuwe providers: $first en $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nieuwe providers',
      one: '$count nieuwe provider',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensies bijgewerkt',
      one: '$count extensie bijgewerkt',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Nieuwe extensie: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Nieuwe extensies: $first en $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nieuwe extensies',
      one: '$count nieuwe extensie',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Het is niet bekend bij welke repository de instellingen van deze extensie horen. De nieuwe kopie kan ze dus misschien lezen, ook wachtwoorden. Installeer die alleen als je $repoName vertrouwt.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Wat je in deze extensie hebt ingesteld, ook wachtwoorden, was voor de kopie van $repoName. De nieuwe kopie krijgt dat dus. Installeer die alleen als je $repoName vertrouwt.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Wat je in deze extensie hebt ingesteld, ook wachtwoorden, blijft bewaard voor de kopie van $source. De nieuwe kopie kan het niet lezen. Installeer die alleen als je $repoName vertrouwt.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Wat je in deze extensie hebt ingesteld, ook wachtwoorden, blijft bij je huidige kopie. De nieuwe kopie krijgt terug wat je had ingesteld toen de extensie van $repoName kwam. Installeer die alleen als je $repoName vertrouwt.';
  }

  @override
  String extKeptFrom(String source) {
    return 'De instellingen van de kopie van $source zijn bewaard. Deze kopie kan ze niet lezen.';
  }

  @override
  String get extKeptOld =>
      'Eerdere instellingen zijn bewaard, maar het is niet bekend bij welke repository ze horen. Deze kopie kan ze niet lezen.';

  @override
  String get extKeptUse => 'Hier gebruiken';

  @override
  String extKeptUseFrom(String source) {
    return 'Instellingen van $source gebruiken';
  }

  @override
  String get extKeptUseOld => 'Eerdere instellingen gebruiken';

  @override
  String extKeptTitle(String name) {
    return 'Deze instellingen van $name hier gebruiken?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Deze kopie van $name kan dan lezen wat je voor $source hebt ingesteld, ook wachtwoorden. Wat je in deze kopie hebt ingesteld, verdwijnt. Doe dit alleen als je $repoName vertrouwt.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Het is niet bekend bij welke repository deze instellingen horen. Deze kopie van $name kan ze dan lezen, ook wachtwoorden. Wat je in deze kopie hebt ingesteld, verdwijnt. Doe dit alleen als je $repoName vertrouwt.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name gebruikt ze nu';
  }

  @override
  String get titleChannelDetails => 'Zenderdetails';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Nu in $quality. $better is te zwaar voor dit apparaat.';
  }

  @override
  String get titleDownloadByDebrid => 'Je debriddienst haalt dit op';

  @override
  String get titleDownloadAllByDebrid =>
      'Je debriddienst haalt deze afleveringen op';

  @override
  String titleDebridRefused(String service) {
    return '$service weigert de code';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Vul de code opnieuw in via $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Updates komen nu van $name';
  }

  @override
  String get extAboutProvider => 'Over deze provider';

  @override
  String extHubPaused(String system) {
    return 'Geen updates zolang $system uitstaat';
  }

  @override
  String get extNuvioSwitch => 'Nuvio-scrapers';

  @override
  String get extNuvioOn =>
      'Vinden bronnen voor films en series, naast je andere extensies.';

  @override
  String get extNuvioOff =>
      'Uit: geen scraper zoekt naar bronnen. Er wordt niets verwijderd.';

  @override
  String get extLeftForgetOne => 'Instellingen verwijderen';

  @override
  String get extLeftForget => 'Instellingen verwijderen';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString providers lieten instellingen achter',
      one: '$countString provider liet instellingen achter',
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
      other: '$countString lieten instellingen achter',
      one: '$countString liet instellingen achter',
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
      other: 'Instellingen van $countString providers verwijderen?',
      one: 'Instellingen van $countString provider verwijderen?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody =>
      'Ook wachtwoorden verdwijnen. Dit kan niet ongedaan worden gemaakt.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Instellingen van $countString providers verwijderd',
      one: 'Instellingen van $countString provider verwijderd',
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
      other: 'Kan de instellingen van $countString providers niet verwijderen',
      one: 'Kan de instellingen van $countString provider niet verwijderen',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Er zijn geen instellingen meer om te verwijderen';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString extensies worden bijgewerkt…',
      one: '$countString extensie wordt bijgewerkt…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Offline · extensies werken nog';

  @override
  String get extHubAutomaticExtensions => 'Automatische updates';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString extensies',
      one: '$countString extensie',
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
      other: '$countString extensies doorzoeken',
      one: '$countString extensie doorzoeken',
      zero: 'Extensies zoeken',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Geen extensie gevonden voor “$query”';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Nog niets geïnstalleerd. Open hieronder een repository om extensies te installeren.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Voeg een repository toe om extensies te krijgen';

  @override
  String get extFirstRunExtensionsBody =>
      'In repository\'s staan extensies die je kunt installeren. Plak een adres of typ een code.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Hiermee verwijder je de repository en de $countString extensies die daaruit zijn geïnstalleerd.',
      one:
          'Hiermee verwijder je de repository en $countString extensie die daaruit is geïnstalleerd.',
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
      other: '$countString extensies blijven, maar krijgen geen updates meer.',
      one: '$countString extensie blijft, maar krijgt geen updates meer.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'Over deze extensie';

  @override
  String get extAboutScraper => 'Over deze scraper';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Bladwijzers van $name blijven.';
  }

  @override
  String get extAddHelpLink =>
      'Plak een adres of een link met cloudstreamrepo://, of typ een code.';

  @override
  String get extAddsRepositories => 'Voegt repository\'s toe';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$names en nog $countString';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'Versie $version staat klaar. De installatie volgt zodra $system aanstaat.';
  }

  @override
  String extAddedBy(String name) {
    return 'Toegevoegd door $name';
  }

  @override
  String extOpenSite(String host) {
    return '$host openen';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Support ($countString)';
  }

  @override
  String get extWindowOpening => 'Instellingen worden geopend…';

  @override
  String get extWindowOpeningMessages => 'Berichten worden geopend…';

  @override
  String get extWindowNone => 'Heeft geen instellingenvenster meer';

  @override
  String get extWindowNoMessages => 'Geen berichten meer';

  @override
  String get extWindowNotOpened => 'Kan het venster niet openen';

  @override
  String get extWindowApplying => 'Instellingen worden toegepast…';

  @override
  String get extWindowApplied => 'Instellingen toegepast';

  @override
  String get extWindowNotApplied => 'Opgeslagen, maar laden lukt nu niet';

  @override
  String get extWindowStopped => 'Het venster is gestopt';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Dit apparaat heeft weinig werkgeheugen en gebruikt er maar één';

  @override
  String get extFormPassword => 'Er is een wachtwoord opgeslagen';

  @override
  String get extFormPasswordShut =>
      'Er is een wachtwoord opgeslagen, maar het is nu niet te lezen';

  @override
  String get extFormPasswordLost =>
      'Het opgeslagen wachtwoord is niet meer te lezen';

  @override
  String get extFormPasswordReplace => 'Vervangen';

  @override
  String get extFormPasswordRemove => 'Verwijderen';

  @override
  String get extFormPasswordGoes => 'Verdwijnt als je opslaat';

  @override
  String get extFormPasswordEmpty =>
      'Laat leeg om het opgeslagen wachtwoord te houden.';

  @override
  String get extFormNoNumber => 'Dit is geen getal';

  @override
  String get extFormNotChosen => 'Niet gekozen';

  @override
  String get extFormDefaults => 'Standaardwaarden gebruiken';

  @override
  String get extFormShut =>
      'Het opgeslagen wachtwoord is nu niet te lezen, omdat de beveiligde opslag van dit apparaat niet reageert. Tot dat weer kan, werkt deze scraper niet.';

  @override
  String get extFormLost =>
      'Sommige opgeslagen instellingen zijn op dit apparaat niet meer te lezen. Deze scraper werkt pas weer als je ze opnieuw invult en opslaat.';

  @override
  String get extFormKeyShut =>
      'Opslaan is mislukt: de beveiligde opslag van dit apparaat reageert niet. Je wijzigingen staan er nog. Probeer het opnieuw of kies “Toch opslaan”: dan moet je wel alle andere wachtwoorden die je voor scrapers hebt opgeslagen, opnieuw invullen.';

  @override
  String get extFormUnread =>
      'De opgeslagen instellingen zijn nu niet te lezen. Ze blijven bewaard.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. De opgeslagen instellingen blijven bewaard.';
  }

  @override
  String extCountScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers',
      one: '$countString scraper',
    );
    return '$_temp0';
  }

  @override
  String extCountOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString aan';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString verwijderd';
  }

  @override
  String get extNotCheckedNow => 'niet gecontroleerd';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers doorzoeken',
      one: '$countString scraper doorzoeken',
      zero: 'Scrapers zoeken',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Geen scraper gevonden voor “$query”';
  }

  @override
  String get extNothingOn =>
      'Er staat geen scraper aan. Open hieronder een repository om er een paar in te schakelen.';

  @override
  String get extFirstRunScrapersTitle =>
      'Voeg een repository toe om scrapers te krijgen';

  @override
  String get extFirstRunScrapersBody =>
      'In repository\'s staan scrapers die je kunt inschakelen. Plak het adres van een repository.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers worden bijgewerkt…',
      one: '$countString scraper wordt bijgewerkt…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Offline · scrapers ongewijzigd';

  @override
  String get extHubAutomaticScrapers => 'Automatische updates';

  @override
  String get extTest => 'Testen';

  @override
  String get extTesting => 'Wordt getest…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString bronnen',
      one: '$countString bron',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'tot ${height}p';
  }

  @override
  String get extTestNone => 'Geen bronnen voor de testtitel';

  @override
  String get extTestNoneWhy =>
      'Een scraper voor een kleine of regionale site heeft die titel misschien gewoon niet';

  @override
  String get extTestFailed => 'De test is mislukt';

  @override
  String extTestFailedWhy(String reason) {
    return 'De test is mislukt: $reason';
  }

  @override
  String get extPasswordMissing => 'Wachtwoord ontbreekt';

  @override
  String get extPasswordMissingWhy =>
      'Dit apparaat kan het opgeslagen wachtwoord niet lezen. Vul het opnieuw in bij de instellingen van de scraper.';

  @override
  String extLeftOut(String name) {
    return 'Werkt niet naast $name';
  }

  @override
  String get extLeftOutWhy =>
      'Er kan maar een van de twee aanstaan. Om deze te gebruiken, moet de andere uit';

  @override
  String get extBadgeOffByDefault => 'Standaard uit';

  @override
  String get extBadgeLimited => 'Beperkt';

  @override
  String get extBadgeNotHere => 'Niet voor dit apparaat';

  @override
  String get extMarkOffByDefault =>
      'De auteur laat deze scraper uit tot je die zelf inschakelt';

  @override
  String get extMarkLimited =>
      'Volgens de auteur vindt deze scraper weinig bronnen';

  @override
  String get extMarkNotHere =>
      'Gemaakt voor andere apparaten, dus inschakelen kan hier niet';

  @override
  String get extDetailFormats => 'Formaten';

  @override
  String get extTurnAllOn => 'Alles inschakelen';

  @override
  String get extTurnAllOff => 'Alles uitschakelen';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers ingeschakeld',
      one: '$countString scraper ingeschakeld',
      zero: 'Alles stond al aan',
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
      other: '$countString scrapers uitgeschakeld',
      one: '$countString scraper uitgeschakeld',
      zero: 'Alles stond al uit',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'De scrapers van deze repository worden van dit apparaat verwijderd, met hun instellingen en wachtwoorden. Instellingen die ook een scraper uit een andere repository gebruikt, blijven.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers van deze repository staan aan.',
      one: '$countString scraper van deze repository staat aan.',
      zero: 'Geen scraper van deze repository staat aan.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Plak het adres van het manifest van een Nuvio-repository.';

  @override
  String get extAddFieldAddress => 'Adres van repository';

  @override
  String get libraryFolderLost =>
      'Wordt opgeslagen in de eigen bestanden van SkyStream. De app kan je eerdere downloadmap niet meer gebruiken.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Je instellingen konden niet worden overgezet.',
      'secrets': 'Je inloggegevens konden niet worden overgezet.',
      'history': 'Je kijkgeschiedenis kon niet worden overgezet.',
      'library': 'Je bladwijzers konden niet worden overgezet.',
      'downloads': 'Je downloads konden niet worden overgezet.',
      'extensionData':
          'Wat je extensies hadden opgeslagen, kon niet worden overgezet.',
      'extensions': 'Je extensies konden niet worden overgezet.',
      'other': 'Een deel van je bibliotheek kon niet worden overgezet.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Probeer het opnieuw of sla dit deel over. Het blijft op dit apparaat.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Het stopte bij je instellingen.',
      'secrets': 'Het stopte bij je inloggegevens.',
      'history': 'Het stopte bij je kijkgeschiedenis.',
      'library': 'Het stopte bij je bladwijzers.',
      'downloads': 'Het stopte bij je downloads.',
      'extensionData': 'Het stopte bij wat je extensies hadden opgeslagen.',
      'extensions': 'Het stopte bij je extensies.',
      'other': 'Het stopte bij een deel van je bibliotheek.',
    });
    return '$_temp0 Probeer het opnieuw of sla dit deel over. Het blijft op dit apparaat.';
  }

  @override
  String get migrationStoppedAgain =>
      'Probeer het opnieuw of sla de rest over. Alles blijft op dit apparaat.';

  @override
  String get migrationNoRoom => 'Er is geen ruimte meer op dit apparaat.';

  @override
  String get migrationNoRoomHint =>
      'Maak ruimte vrij en probeer het opnieuw. Of open SkyStream nu: de app probeert het de volgende keer bij het starten opnieuw.';

  @override
  String get migrationNoRoomOnly => 'Maak ruimte vrij en probeer het opnieuw.';

  @override
  String get migrationNotRead =>
      'Het bijwerken van je bibliotheek is niet afgerond.';

  @override
  String get migrationNotReadHint =>
      'Probeer het opnieuw. Of open SkyStream nu: de app probeert het de volgende keer bij het starten opnieuw.';

  @override
  String get migrationTryAgain => 'Opnieuw proberen';

  @override
  String get migrationContinue => 'Deel overslaan';

  @override
  String get migrationContinueRest => 'Rest overslaan';

  @override
  String get migrationNotNow => 'Niet nu';

  @override
  String get importNewsTitle => 'Niet alles is overgezet uit de oude versie';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Instellingen',
      'secrets': 'Inloggegevens',
      'history': 'Kijkgeschiedenis',
      'library': 'Bladwijzers',
      'downloads': 'Downloads',
      'extensionData': 'Wat extensies hadden opgeslagen',
      'extensions': 'Extensies',
      'other': 'Een deel van je bibliotheek',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'De gegevens van de oude versie staan nog op dit apparaat. Probeer het nu opnieuw, of later via $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensies moeten opnieuw worden geïnstalleerd',
      one: '$count extensie moet opnieuw worden geïnstalleerd',
    );
    return '$_temp0, via $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Was je eerder ingelogd bij trackers? Log dan opnieuw in via $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Je extensies hebben geen pagina voor Home. Vind titels via Ontdekken of Zoeken.';

  @override
  String get extAddonsTitle => 'Je add-ons';

  @override
  String get extAddonsOrder =>
      'Ze worden in deze volgorde gebruikt. De details van een titel komen van de eerste die ze heeft.';

  @override
  String get extAddonsNone =>
      'Nog geen add-ons. Voeg er een toe met een adres, of kies er hieronder een.';

  @override
  String get extAddonLink => 'Link van add-on';

  @override
  String get extAddonHelp =>
      'Plak het adres van een add-on of een link met stremio://. Heb je een add-on op de website ingesteld? Kopieer dan de link achter de knop Install.';

  @override
  String get extAddonCatalogs => 'Catalogi';

  @override
  String extAddonAnswered(String when) {
    return 'Antwoordde $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Antwoordde $when niet: $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Niet ingesteld';

  @override
  String get extAddonOffHelps =>
      'Uit. Helpt andere add-ons nog met details en zoeken.';

  @override
  String get extAddonSetUp => 'Instellen';

  @override
  String extAddonSetUpNamed(String name) {
    return '$name instellen';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Stel de add-on op een telefoon of computer in via $host en voeg dan de link toe die je krijgt.';
  }

  @override
  String get extAddonConfigure => 'Instellen in browser';

  @override
  String get extAddonAgain => 'Opnieuw toevoegen';

  @override
  String extAddonAgainNamed(String name) {
    return '$name opnieuw toevoegen';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Prioriteit $place van $count';
  }

  @override
  String get extAddonMoveUp => 'Omhoog';

  @override
  String get extAddonMoveDown => 'Omlaag';

  @override
  String get extAddonCheck => 'Deze add-on controleren';

  @override
  String get extAddonHelps => 'Andere add-ons helpen';

  @override
  String get extAddonHelpsLine =>
      'Geeft details en zoekresultaten waar andere add-ons die niet hebben. Zonder deze hulp gaan sommige titels niet open.';

  @override
  String get extAddonRemoveBody =>
      'De catalogi en bronnen van deze add-on verdwijnen. Bladwijzers ervan blijven en gaan open als een andere add-on de titels heeft.';

  @override
  String get extAddonRemoveHelps =>
      'De add-on helpt andere add-ons nog wel met details en zoeken.';

  @override
  String extAddonReplaced(String name) {
    return '$name bijgewerkt. De nieuwe instellingen vervangen de oude.';
  }

  @override
  String get extAddonServer => 'Server';

  @override
  String get extAddonGives => 'Wat je krijgt';

  @override
  String get extAddonAbout => 'Over deze add-on';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count add-ons doorzoeken',
      one: '$count add-on doorzoeken',
      zero: 'Add-on zoeken',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Geen add-on gevonden voor “$query”';
  }

  @override
  String get extAboutCinemeta =>
      'De eigen lijsten van Stremio met films en series, met details';

  @override
  String get extAboutOpenSubtitles => 'Ondertitels in veel talen';

  @override
  String get extDiscoverTitle => 'Meer add-ons';

  @override
  String extDiscoverFailed(String reason) {
    return 'Kan “Meer add-ons” niet laden: $reason';
  }

  @override
  String get extDiscoverEmpty => 'De lijst van Stremio is nu leeg.';

  @override
  String get extDiscoverOffline =>
      'Je bent offline. Probeer het opnieuw als je verbinding hebt.';

  @override
  String get extDiscoverUnread =>
      'Kan de lijst van Stremio niet lezen. Probeer het later opnieuw.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Add-on $done van $total wordt gecontroleerd…',
      one: '$total add-on wordt gecontroleerd…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Offline · verbinding nodig';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Kan $count add-ons niet controleren',
      one: 'Kan $count add-on niet controleren',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Automatische updates';

  @override
  String get extUpdateWebView => 'WebView bijwerken';

  @override
  String get libraryAllDownloads => 'Alle downloads';

  @override
  String extHomeShows(String name) {
    return 'Home toont nu $name';
  }

  @override
  String get extAddonOnExplore => 'De catalogi ervan staan in Ontdekken';

  @override
  String get extensionPageAsks => 'Een webpagina';

  @override
  String get extListInstalled => 'Alles wat geïnstalleerd is';

  @override
  String get extReposInUse => 'In gebruik';

  @override
  String get extReposMore => 'Andere repository\'s';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString repository\'s doorzoeken',
      one: '$countString repository doorzoeken',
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

    return '$countString van $totalString geïnstalleerd';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return '$countString van $totalString aan';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service accepteert je sleutel niet. Vul hem opnieuw in via $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service accepteert je naam of wachtwoord niet. Vul ze opnieuw in via $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Gevolgde lijsten';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Nu in $quality. De verbinding is te traag voor $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Nu via $source. $before laadde te traag.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Deze bron laadt te traag. Andere: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Afspelen op $name';
  }

  @override
  String playOnSent(String name) {
    return 'Naar $name gestuurd';
  }

  @override
  String playOnNotReached(String name) {
    return '$name reageert niet. Open SkyStream daar. Beide apparaten moeten op dezelfde wifi zitten.';
  }

  @override
  String playOnRefused(String name) {
    return '$name kon deze titel niet openen.';
  }

  @override
  String get phoneRemote => 'Telefoon als afstandsbediening';

  @override
  String get phoneRemoteLineHere => 'SkyStream hier met een telefoon bedienen';

  @override
  String get phoneRemoteLinePhone => 'SkyStream op je tv of computer bedienen';

  @override
  String get remoteAllow => 'Bediening met telefoon toestaan';

  @override
  String get remoteAllowLine => 'Via je thuisnetwerk, zonder internet';

  @override
  String get remoteStepNetwork =>
      'Verbind de telefoon met hetzelfde thuisnetwerk.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'Open SkyStream op de telefoon en ga naar $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Kies daar $name en typ deze code:';
  }

  @override
  String get remoteScan =>
      'Of scan deze QR-code met de camera van de telefoon.';

  @override
  String get remoteQrCode => 'QR-code om een telefoon te koppelen';

  @override
  String remoteAddressHere(String address) {
    return 'Vindt de telefoon dit apparaat niet? Typ daar dit adres: $address';
  }

  @override
  String get remoteCodeSpent => 'Er zijn te veel verkeerde codes ingevoerd.';

  @override
  String get remotePhones => 'Telefoons';

  @override
  String get remotePhoneUnnamed => 'Een telefoon';

  @override
  String get remoteForgetPhone =>
      'Deze telefoon kan SkyStream hier niet meer bedienen tot je hem opnieuw koppelt.';

  @override
  String get remoteForgetDevice =>
      'Deze telefoon kan het apparaat niet meer bedienen tot je ze opnieuw koppelt.';

  @override
  String get remoteNotSeen =>
      'Telefoons kunnen dit apparaat niet zelf vinden. Typ het adres van dit apparaat op de telefoon.';

  @override
  String get remoteNotAllowed =>
      'SkyStream mag geen apparaten in je netwerk zoeken. Sta dit toe in de instellingen van dit apparaat, onder “Lokaal netwerk”.';

  @override
  String get remoteNotOpened =>
      'Kan de bediening met telefoon niet inschakelen.';

  @override
  String get remoteNoNetwork => 'Dit apparaat zit niet op een thuisnetwerk.';

  @override
  String get remoteWindows =>
      'Komt er geen telefoon doorheen? Stel dit netwerk in Windows in als “Privénetwerk”. Als dat niet genoeg is, moet een beheerder SkyStream toestaan in de firewall.';

  @override
  String get remoteYourDevices => 'Je apparaten';

  @override
  String get remoteNearby => 'Op dit netwerk';

  @override
  String get remoteLooking => 'Zoekt naar tv\'s en computers…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'Open SkyStream op de tv of computer, ga naar $settings › $page en schakel daar de bediening met telefoon in. Beide apparaten moeten op dezelfde wifi zitten. Op netwerken die apparaten van elkaar scheiden, zoals in hotels, werkt het niet.';
  }

  @override
  String get remoteTypeAddress => 'Adres invoeren';

  @override
  String get remoteTypeAddressLine =>
      'Het staat op de tv of computer, onder de code';

  @override
  String get remoteAddress => 'Adres';

  @override
  String get remoteAddressWrong => 'Dat is geen adres op een thuisnetwerk';

  @override
  String get remoteNobodyThere => 'SkyStream reageert niet op dit adres';

  @override
  String remoteCodeHelp(String name) {
    return 'Typ de zes cijfers die $name toont.';
  }

  @override
  String get remoteConnect => 'Koppelen';

  @override
  String remoteInvite(String name) {
    return 'Deze telefoon koppelen aan $name?';
  }

  @override
  String get remoteInviteBody => 'De telefoon kan SkyStream daar dan bedienen.';

  @override
  String remoteInviteKnown(String name) {
    return '$name is al gekoppeld. Koppel alleen opnieuw als je net de code op het scherm daar hebt gescand.';
  }

  @override
  String get remoteWrongCode =>
      'Die code klopt niet. Kijk op het scherm en typ de code opnieuw.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '$name toont nu geen code. Open daar $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return '$name is bezig met een andere telefoon. Probeer het zo opnieuw.';
  }

  @override
  String remoteForgotten(String name) {
    return '$name kent deze telefoon niet meer. Koppel ze opnieuw.';
  }

  @override
  String remoteVersions(String name) {
    return 'Werk SkyStream bij op deze telefoon en op $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Verbinden met $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Speelt nu op $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Zoekt naar “$title”…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'Geen van je extensies heeft “$title”.';
  }

  @override
  String get remoteButtons => 'Knoppen';

  @override
  String get remoteKeyboard => 'Toetsenbord';

  @override
  String remoteTypeOn(String name) {
    return 'Typen op $name';
  }

  @override
  String get remoteTypeHidden => 'Wat daar al staat, wordt hier niet getoond.';

  @override
  String get remoteUp => 'Omhoog';

  @override
  String get remoteDown => 'Omlaag';

  @override
  String get profiles => 'Profielen';

  @override
  String get profilesLine =>
      'Iedereen een eigen geschiedenis en eigen bladwijzers';

  @override
  String get profilesNote =>
      'Elk profiel heeft een eigen geschiedenis en eigen bladwijzers en trackeraccounts.';

  @override
  String get profilesSwitch =>
      'Druk op de afbeelding bovenaan Home om van profiel te wisselen.';

  @override
  String get profileSwitch => 'Van profiel wisselen';

  @override
  String get profileWho => 'Wie kijkt er?';

  @override
  String get profileAdd => 'Profiel toevoegen';

  @override
  String get profilesEdit => 'Profielen bewerken';

  @override
  String get profileEdit => 'Profiel bewerken';

  @override
  String get profileFirst => 'Profiel 1';

  @override
  String profileLocked(String name) {
    return '$name, vraagt om een PIN';
  }

  @override
  String get profileName => 'Naam';

  @override
  String get profileNameNeeded => 'Typ een naam';

  @override
  String profileNameLong(int count) {
    return 'Maximaal $count tekens';
  }

  @override
  String profilesFull(int count) {
    return 'Er is plaats voor $count profielen op dit apparaat';
  }

  @override
  String get profilePin => 'PIN';

  @override
  String get profilePinAsked => 'Wordt gevraagd als dit profiel wordt geopend';

  @override
  String get profilePinChange => 'PIN wijzigen';

  @override
  String profilePinOf(String name) {
    return 'PIN voor $name';
  }

  @override
  String get profilePinChoose => 'Kies een PIN';

  @override
  String get profilePinAgain => 'Typ de PIN nog een keer';

  @override
  String get profilePinDiffers =>
      'De twee PIN\'s zijn niet gelijk. Kies opnieuw.';

  @override
  String get profilePinNote => 'Vier cijfers';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Verkeerde PIN. Nog $count pogingen',
      one: 'Verkeerde PIN. Nog $count poging',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Te vaak een verkeerde PIN. Probeer het opnieuw over $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return '$count van $all cijfers';
  }

  @override
  String get profilePinDelete => 'Laatste cijfer verwijderen';

  @override
  String get profilePinForgot => 'PIN vergeten?';

  @override
  String profileForgetTitle(String name) {
    return 'Profiel “$name” van dit apparaat verwijderen?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Profiel “$name” op dit apparaat leegmaken?';
  }

  @override
  String get profileForgetBody =>
      'Een vergeten PIN kan niet worden getoond of overgeslagen. Hiermee verwijder je op dit apparaat de geschiedenis, bladwijzers, “Bekeken”-markeringen en inloggegevens voor trackers van dit profiel.';

  @override
  String get profileForget => 'Verwijderen';

  @override
  String get profileEmpty => 'Leegmaken';

  @override
  String get profileDelete => 'Profiel verwijderen';

  @override
  String profileDeleteTitle(String name) {
    return 'Profiel “$name” verwijderen?';
  }

  @override
  String get profilesResetOthers =>
      'De andere profielen op dit apparaat worden verwijderd, met alles wat erin staat.';

  @override
  String get profileDeleteBody =>
      'Hiermee verwijder je de geschiedenis, bladwijzers, “Bekeken”-markeringen en inloggegevens voor trackers van dit profiel, ook op je andere apparaten als die worden gesynchroniseerd.';

  @override
  String get profileKeptApart => 'Apart bewaard';

  @override
  String get profileOwnHistory =>
      'Geschiedenis, bladwijzers, “Bekeken”-markeringen';

  @override
  String get profileOwnHistoryNote => 'Voor elk profiel apart';

  @override
  String get profileOwnTrackers => 'Trackeraccounts';

  @override
  String get profileShared =>
      'Iedereen op dit apparaat deelt de extensies, downloads en app-instellingen.';

  @override
  String get profilePinIsALock =>
      'Een PIN houdt anderen uit een profiel. Er wordt niets mee versleuteld.';

  @override
  String get profileFaceSmile => 'Glimlachend';

  @override
  String get profileFaceLaugh => 'Lachend';

  @override
  String get profileFaceShades => 'Zonnebril';

  @override
  String get profileFaceSurprise => 'Verrast';

  @override
  String get profileFaceSquint => 'Dichtgeknepen ogen';

  @override
  String get profileFaceWink => 'Knipogend';

  @override
  String get profileFaceSleep => 'Slapend';

  @override
  String get profileFaceTongue => 'Uitgestoken tong';

  @override
  String get backupAndSync => 'Back-up & synchronisatie';

  @override
  String get backupAndSyncLine =>
      'Je gegevens in een bestand opslaan of terughalen';

  @override
  String get backupAndSyncLineBoth =>
      'Je gegevens op al je apparaten of in een bestand';

  @override
  String get backup => 'Back-up';

  @override
  String get backupSave => 'Back-up opslaan';

  @override
  String get backupSaveLine =>
      'Geschiedenis, bladwijzers, extensies en instellingen in één bestand';

  @override
  String get backupRestoreFrom => 'Terugzetten uit een bestand';

  @override
  String get backupRestoreFromLine => 'Je ziet eerst wat erin staat';

  @override
  String get backupUndo => 'Laatste keer terugzetten ongedaan maken';

  @override
  String get backupUndoLine => 'Kan tot SkyStream wordt gesloten';

  @override
  String get backupProtect => 'Beveiligen met een wachtwoord';

  @override
  String get backupOpenNote =>
      'Iedereen die het bestand heeft, kan het lezen. Daarom komen je inloggegevens, API-sleutels, add-on-adressen en wat extensies hebben opgeslagen er niet in.';

  @override
  String get backupSealedNote =>
      'Alles komt in het bestand, ook je inloggegevens. Zonder het wachtwoord kan niemand het bestand openen. Het wachtwoord kan niet worden gereset.';

  @override
  String get backupPasswordAgain => 'Wachtwoord, nog een keer';

  @override
  String backupPasswordShort(int count) {
    return 'Minimaal $count tekens';
  }

  @override
  String get backupPasswordDiffers => 'De twee wachtwoorden zijn niet gelijk';

  @override
  String get backupNobody => 'Vink een profiel aan';

  @override
  String get backupSaveShort =>
      'Bepaalde inloggegevens of sleutels konden niet worden gelezen en ontbreken in het bestand.';

  @override
  String get backupSaved => 'Back-up opgeslagen';

  @override
  String get backupSaveFailed => 'Kan de back-up niet opslaan';

  @override
  String backupNoneFound(String folder) {
    return 'Geen back-up in $folder die SkyStream kan zien';
  }

  @override
  String get backupOtherFile => 'Ander bestand kiezen';

  @override
  String get backupNoWindow =>
      'Dit apparaat heeft geen venster om een bestand te kiezen.';

  @override
  String get backupNotOne => 'Dit bestand is geen back-up van SkyStream.';

  @override
  String get backupNewer =>
      'Deze back-up is van een nieuwere versie van SkyStream. Werk eerst de app bij.';

  @override
  String get backupDamaged => 'Deze back-up is beschadigd of niet volledig.';

  @override
  String get backupTooLarge => 'Dit is te groot voor een back-up.';

  @override
  String get backupOpenHelp =>
      'Deze back-up is beveiligd. Typ het wachtwoord waarmee die is opgeslagen.';

  @override
  String get backupOpen => 'Back-up openen';

  @override
  String get backupWrongPassword =>
      'Dat is niet het wachtwoord van deze back-up';

  @override
  String get backupRestore => 'Terugzetten';

  @override
  String backupFrom(String system, String date) {
    return 'SkyStream-back-up van $system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'SkyStream-back-up, $date';
  }

  @override
  String get backupTrust =>
      'Zet alleen een back-up terug die je zelf hebt gemaakt of die je vertrouwt.';

  @override
  String get backupHistory => 'Geschiedenis en “Bekeken”-markeringen';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titels',
      one: '$count titel',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count afleveringen',
      one: '$count aflevering',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repository\'s',
      one: '$count repository',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Speler, ondertitels, netwerk en meer';

  @override
  String get backupAccountsHold =>
      'Inloggegevens, wachtwoorden en API-sleutels';

  @override
  String get backupAccountsNone => 'Alleen in een back-up met wachtwoord';

  @override
  String get backupNone => 'Niet in deze back-up';

  @override
  String get backupHere => 'Wat nu op dit apparaat staat';

  @override
  String get backupKeep => 'Behouden & aanvullen';

  @override
  String get backupKeepNote =>
      'Alles hier blijft. Staat iets op beide plekken, dan telt het nieuwste.';

  @override
  String get backupReplace => 'Vervangen';

  @override
  String get backupNotWhole =>
      'Een deel van dit bestand ontbreekt of is niet te lezen. Daarom kan het alleen aanvullen wat hier staat en wordt er niets vervangen.';

  @override
  String get backupReplaceNote =>
      'Wat je aanvinkt, wordt zoals het in de back-up is. Wat niet in de back-up staat, wordt van dit apparaat verwijderd.';

  @override
  String get backupReplaceTitle => 'Vervangen wat hier staat?';

  @override
  String get backupCanUndo =>
      'Je kunt dit ongedaan maken tot SkyStream wordt gesloten.';

  @override
  String get backupRestored => 'Back-up teruggezet';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items toegevoegd',
      one: '$count item toegevoegd',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gewijzigd',
      one: '$count gewijzigd',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count verwijderd',
      one: '$count verwijderd',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Alles stond hier al.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items konden niet worden gelezen.',
      one: '$count item kon niet worden gelezen.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Voeg deze repository\'s en add-ons zelf opnieuw toe, hun adressen staan niet in het bestand: $names';
  }

  @override
  String get backupStartsAnew =>
      'SkyStream start nu opnieuw, zodat de inloggegevens gaan werken.';

  @override
  String get backupRestoreFailed =>
      'Niet alles is teruggezet. Probeer het opnieuw of maak het ongedaan via Back-up & synchronisatie.';

  @override
  String get backupUndoTitle => 'Laatste keer terugzetten ongedaan maken?';

  @override
  String get backupUndoBody =>
      'Wat de back-up heeft toegevoegd of gewijzigd, wordt weer zoals het daarvoor was. Wat je sindsdien hebt gewijzigd, blijft. Extensies die met de back-up zijn geïnstalleerd, blijven ook.';

  @override
  String get backupUndoKeepsAccounts =>
      'Je inloggegevens blijven zoals ze nu zijn, omdat ze voor het terugzetten niet allemaal konden worden gelezen.';

  @override
  String get backupUndone => 'Terugzetten ongedaan gemaakt';

  @override
  String get collections => 'Collecties';

  @override
  String get collectionsAllBookmarks => 'Alle bladwijzers';

  @override
  String get collectionNew => 'Nieuwe collectie';

  @override
  String get collectionAdd => 'Toevoegen aan een collectie';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titels',
      one: '$count titel',
      zero: 'Nog geen titels',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Naam';

  @override
  String collectionNameFault(int count) {
    return 'Geef de collectie een naam van maximaal $count tekens.';
  }

  @override
  String get collectionRename => 'Naam wijzigen';

  @override
  String get collectionChangeOrder => 'Volgorde wijzigen';

  @override
  String get collectionOrderByRemote =>
      'Druk op OK om een titel op te pakken, verplaats die met de pijlen en druk dan weer op OK.';

  @override
  String get fieldPressOk => 'Druk op OK om te typen';

  @override
  String get collectionOrderByHand =>
      'Sleep de titels in de volgorde die je wilt.';

  @override
  String collectionPlace(int number, int count) {
    return '$number van $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return '“$name” verwijderen?';
  }

  @override
  String get collectionDeleteKeeps =>
      'De titels erin blijven in je bladwijzers.';

  @override
  String get collectionTakeOut => 'Verwijderen uit deze collectie';

  @override
  String collectionAdded(String name) {
    return 'Toegevoegd aan “$name”';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Verwijderd uit “$name”';
  }

  @override
  String get collectionEmpty =>
      'Kies “Toevoegen aan een collectie” in het menu van een titel om die toe te voegen.';

  @override
  String get sync => 'Synchronisatie';

  @override
  String get syncLine =>
      'Geschiedenis, bladwijzers, “Bekeken”-markeringen, extensies en instellingen. Alles wordt versleuteld voordat het dit apparaat verlaat.';

  @override
  String get syncLater =>
      'De server is nu niet bereikbaar. De app probeert het vanzelf opnieuw.';

  @override
  String get syncWaiting =>
      'Gekoppeld. Open SkyStream ook op je andere apparaat, zodat de gegevens daarvan hierheen kunnen komen.';

  @override
  String get syncGone =>
      'De synchronisatie is beëindigd: op een ander apparaat, of omdat dit apparaat lang niet is gebruikt. Wat hier staat, blijft. Schakel de synchronisatie weer in of typ een code om verder te gaan.';

  @override
  String get syncTooOld =>
      'Een ander apparaat heeft een nieuwere versie van SkyStream. Werk de app ook op dit apparaat bij om te blijven synchroniseren.';

  @override
  String get syncStuck =>
      'De synchronisatie kan niet verder: de wachtwoordopslag van dit apparaat is vergrendeld of de opslagruimte is vol. De app probeert het vanzelf opnieuw.';

  @override
  String get syncHeld =>
      'De synchronisatie is gepauzeerd, omdat SkyStream de vorige keer niet goed is gestart. Sluit de app, open die weer en probeer het dan nog eens.';

  @override
  String get syncNotKept =>
      'Dit apparaat kon de sleutel voor de synchronisatie niet opslaan. Misschien is de wachtwoordopslag vergrendeld: ontgrendel die of start het apparaat opnieuw en probeer het dan nog eens.';

  @override
  String get syncKeyUnprotected =>
      'De beveiligde opslag van dit apparaat neemt de synchronisatiesleutel van SkyStream niet aan, dus staat die in het instellingenbestand van de app. Wie dat bestand leest, zoals andere programma\'s op een Mac kunnen, kan zien en wijzigen wat je apparaten delen.';

  @override
  String get syncYourDevices => 'Je apparaten';

  @override
  String syncSynced(String when) {
    return 'Sync: $when';
  }

  @override
  String get syncThisDevice => 'Dit apparaat';

  @override
  String get syncPhone => 'Telefoon';

  @override
  String get syncTablet => 'Tablet';

  @override
  String get syncTv => 'Tv';

  @override
  String get syncComputer => 'Computer';

  @override
  String get syncAdd => 'Apparaat toevoegen';

  @override
  String get syncAddLine => 'Toont een code om te scannen of te typen';

  @override
  String get syncPicture => 'QR-code met de code ernaast';

  @override
  String get syncScan => 'Scan deze QR-code met het andere apparaat';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Of open daar $settings › $page › $enter en typ deze code:';
  }

  @override
  String get syncOnce => 'Werkt één keer, de komende 10 minuten';

  @override
  String get syncRanOut => 'Deze code is verlopen.';

  @override
  String syncCame(String name) {
    return '$name is gekoppeld';
  }

  @override
  String get syncEnter => 'Code invoeren';

  @override
  String get syncEnterLine => 'Van een apparaat met je gegevens';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'Open op het apparaat met je gegevens $settings › $page › $add. Typ hier de code die je daar ziet.';
  }

  @override
  String get syncConnecting => 'Verbinden… Dit kan een paar seconden duren.';

  @override
  String get syncCodeShort => 'Een code bestaat uit 12 letters en cijfers';

  @override
  String get syncCodeWrong =>
      'Deze code werkt niet of niet meer. Elke code werkt één keer, 10 minuten lang. Vraag op het andere apparaat een nieuwe aan.';

  @override
  String get syncTooMany =>
      'Te veel pogingen vanaf je netwerk. Wacht een uur en probeer het dan opnieuw.';

  @override
  String get syncTooManyToday =>
      'Te veel pogingen vanaf je netwerk voor vandaag. Probeer het morgen opnieuw.';

  @override
  String get syncFull =>
      'De server heeft nu geen plaats voor nieuwe apparaten. Probeer het op een andere dag opnieuw.';

  @override
  String get syncUnreachable =>
      'Kan de server niet bereiken. Controleer je verbinding of probeer het later opnieuw. Er is niets gewijzigd.';

  @override
  String get syncAskTitle =>
      'Gegevens delen met de apparaten achter deze code?';

  @override
  String get syncAskShared =>
      'Vanaf nu delen dit apparaat en de apparaten achter de code hun geschiedenis, bladwijzers, “Bekeken”-markeringen, profielen, extensies en instellingen met elkaar.';

  @override
  String get syncAskHistories =>
      'De geschiedenis van hier en die van daar worden samengevoegd en kunnen niet meer uit elkaar worden gehaald.';

  @override
  String syncAskProfile(String name) {
    return 'Het profiel “$name” en het eerste profiel daar worden één profiel. Hun geschiedenis wordt samengevoegd en kan niet meer uit elkaar worden gehaald.';
  }

  @override
  String get syncAskStays =>
      'Inloggegevens, sleutels, wachtwoorden en downloads blijven op dit apparaat.';

  @override
  String get syncAskOwn =>
      'Ga alleen verder als deze code op een apparaat van jezelf staat dat je voor je hebt. Heeft iemand je de code gestuurd, dan kan die persoon zien wat je kijkt en dat wijzigen, en komen de extensies van die persoon op dit apparaat.';

  @override
  String get syncConnect => 'Koppelen';

  @override
  String get syncJoined =>
      'Gekoppeld. Wat je andere apparaten hebben, komt op de achtergrond binnen.';

  @override
  String get syncAlready => 'Dit apparaat synchroniseert al';

  @override
  String syncAlreadyLine(String sync) {
    return 'Wil je het met andere apparaten koppelen, schakel dan hier eerst “$sync” uit.';
  }

  @override
  String get syncOffTitle => 'Synchronisatie uitschakelen?';

  @override
  String get syncOffLine =>
      'Wat op dit apparaat staat, blijft hier, en de andere gaan zonder dit apparaat verder. Of beëindig de synchronisatie op alle apparaten: dan wordt verwijderd wat op de server staat.';

  @override
  String get syncOffHere => 'Alleen hier';

  @override
  String get syncOffAll => 'Op alle apparaten';

  @override
  String get syncAddons => 'Zelf toe te voegen';

  @override
  String syncAddonsBody(String page, String names) {
    return 'De adressen ervan kunnen een persoonlijke sleutel bevatten, dus ze worden niet gesynchroniseerd. Voeg ze toe via $page: $names';
  }

  @override
  String get backupOthersToo =>
      'Dit verandert ook je andere apparaten die met dit apparaat synchroniseren.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Wil je je gegevens naar een ander apparaat brengen? Met “$sync” gaat dat makkelijker: daar is geen bestand voor nodig.';
  }

  @override
  String get settingsResetEndsSync =>
      'De synchronisatie stopt op dit apparaat. Je andere apparaten houden wat ze hebben.';

  @override
  String get backupUndoConfirm => 'Herstel ongedaan maken';

  @override
  String get discordStatus => 'Discord-status';

  @override
  String get discordStatusLine => 'Toont vrienden op Discord wat je kijkt';

  @override
  String get forYou => 'Voor jou';

  @override
  String get forYouLine =>
      'Een rij op Home, op basis van wat je kijkt en je bladwijzers';

  @override
  String get notInterested => 'Geen interesse';

  @override
  String accountPageHelpOpen(String service) {
    return 'Open de pagina van $service en geef SkyStream daar toestemming.';
  }

  @override
  String get accountPageHelpTv =>
      'Scan de QR-code met je telefoon, of ga op een willekeurig apparaat naar het adres. Geef SkyStream daar dan toestemming.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Er is geen browser geopend. Ga naar $address op een willekeurig apparaat.';
  }

  @override
  String get accountTmdbKeeps =>
      'Je kijklijst en beoordelingen blijven op TMDB staan.';

  @override
  String get tmdbWatchlist => 'TMDB-kijklijst';

  @override
  String get tmdbWatchlistAdd => 'Toevoegen aan TMDB-kijklijst';

  @override
  String get tmdbWatchlistRemove => 'Verwijderen uit TMDB-kijklijst';

  @override
  String get tmdbWatchlistEmpty =>
      'Kies “Toevoegen aan TMDB-kijklijst” in het menu van een titel om die toe te voegen.';

  @override
  String get tmdbRate => 'Beoordelen op TMDB';

  @override
  String get tmdbRatingRemove => 'Beoordeling wissen';

  @override
  String get tmdbRatingRemoved => 'Beoordeling gewist';

  @override
  String tmdbStars(int count) {
    return '$count van 10 sterren';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Alles staat er nu';

  @override
  String get importNewsNotThisTime => 'Ook deze keer is het niet gelukt';

  @override
  String get importNewsStartsAnew =>
      'SkyStream start nu opnieuw om te laten zien wat is overgezet.';

  @override
  String get titleOfflineSaved => 'Offline · je downloads';

  @override
  String get server => 'Server';

  @override
  String get serverLineOurs =>
      'Synchronisatie en watchparty\'s gaan via de server van SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'Synchronisatie en watchparty\'s gaan via $server';
  }

  @override
  String get serverLineNone =>
      'Voor synchronisatie en watchparty\'s: een eigen server';

  @override
  String get serverHelp =>
      'SkyStream versleutelt alles voordat het dit apparaat verlaat. Wil je de server van SkyStream niet gebruiken, dan kun je gratis een eigen server online zetten.';

  @override
  String get serverGuide => 'Zo stel je er een in';

  @override
  String get serverUse => 'Deze server gebruiken';

  @override
  String get serverUseOurs => 'Server van SkyStream gebruiken';

  @override
  String get serverWantsHttps =>
      'Buiten je thuisnetwerk moet het adres met https:// beginnen.';

  @override
  String get serverNotReached =>
      'De server antwoordt niet. Controleer het adres en je verbinding.';

  @override
  String get serverOther =>
      'Er is iets op dit adres, maar geen server voor SkyStream.';

  @override
  String get serverUnready =>
      'Deze server is niet volledig ingesteld of te oud. Voer de installatie op je computer opnieuw uit.';

  @override
  String get serverMoveTitle =>
      'De huidige synchronisatie van dit apparaat verlaten?';

  @override
  String get serverMoveBody =>
      'Dit apparaat begint een nieuwe synchronisatie via de andere server. Wat op dit apparaat staat, blijft. Je andere apparaten gaan samen verder zonder dit apparaat. Voeg ze daarna toe aan de nieuwe synchronisatie.';

  @override
  String syncAskServer(String server) {
    return 'De synchronisatie van de andere apparaten gaat via de server $server, niet via die van SkyStream. Dit apparaat gebruikt dan ook die server, ook voor watchparty\'s.';
  }

  @override
  String get syncAskServerOurs =>
      'De synchronisatie van de andere apparaten gaat via de server van SkyStream. Dit apparaat gebruikt die dan weer, ook voor watchparty\'s.';

  @override
  String syncOtherServer(String server) {
    return 'Gebruikt je andere apparaat een andere server, kies dan hier eerst dezelfde bij “$server”.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Als je de code typt, voer dan daar eerst bij “$row” deze server in: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Verbinden met $server?';
  }

  @override
  String get partyAskBody =>
      'Deze watchparty loopt niet via de server van SkyStream, maar via een server die iemand zelf beheert. Wie hem beheert, ziet je internetadres en wanneer je erbij bent, maar geen titels, namen of berichten. Ga alleen verder als je weet wie je heeft uitgenodigd.';

  @override
  String partyOn(String server) {
    return 'Deze watchparty loopt via de server $server.';
  }

  @override
  String get partyInviteLine =>
      'Stuur de anderen de uitnodiging of laat ze de afbeelding scannen. De code alleen is niet genoeg.';

  @override
  String get partyInviteCopy => 'Uitnodiging kopiëren';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Kijk met me mee naar “$title” in SkyStream. Open deze link, of open Instellingen in SkyStream, kies “Meedoen met een code” en plak hem daar: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Loopt de watchparty via een eigen server, plak hier dan de hele uitnodiging.';

  @override
  String get partyTryOurs => 'Zoeken op de server van SkyStream';

  @override
  String get titleDownloadOnMobileData => 'Je gebruikt mobiele data.';
}
