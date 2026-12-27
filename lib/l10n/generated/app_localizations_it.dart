// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppLocalizationsIt extends AppLocalizations {
  AppLocalizationsIt([String locale = 'it']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Italiano';

  @override
  String get home => 'Home';

  @override
  String get search => 'Cerca';

  @override
  String get explore => 'Esplora';

  @override
  String get exploreAnime => 'Esplora anime';

  @override
  String get library => 'Libreria';

  @override
  String get settings => 'Impostazioni';

  @override
  String get extensions => 'Estensioni';

  @override
  String get retry => 'Riprova';

  @override
  String get factoryReset => 'Azzera tutto';

  @override
  String get startupError => 'Errore di avvio';

  @override
  String get general => 'Generale';

  @override
  String get recordWatchHistory => 'Registra cronologia';

  @override
  String get fullScreenMode => 'Schermo intero';

  @override
  String get defaultHomeScreen => 'Schermata home predefinita';

  @override
  String get player => 'Lettore';

  @override
  String get defaultPlayer => 'Lettore predefinito';

  @override
  String get leftGesture => 'Gesto sinistro';

  @override
  String get rightGesture => 'Gesto destro';

  @override
  String get doubleTapToSeek => 'Doppio tocco per andare avanti o indietro';

  @override
  String get swipeToSeek => 'Scorri per andare avanti o indietro';

  @override
  String get seekDuration => 'Durata salto';

  @override
  String get defaultResizeMode => 'Ridimensionamento predefinito';

  @override
  String get hardwareDecoding => 'Decodifica hardware';

  @override
  String get network => 'Rete';

  @override
  String get dnsOverHttps => 'DNS su HTTPS';

  @override
  String get dohProvider => 'Provider DoH';

  @override
  String get githubProxy => 'Proxy GitHub';

  @override
  String get githubProxySubtitle =>
      'Instrada i download delle estensioni tramite jsDelivr per aggirare i blocchi dell\'operatore.';

  @override
  String get manageExtensions => 'Gestisci estensioni';

  @override
  String get resetDataKeepExtensions => 'Ripristina dati (mantieni estensioni)';

  @override
  String get developer => 'Sviluppatore';

  @override
  String get developerOptions => 'Opzioni sviluppatore';

  @override
  String get about => 'Informazioni';

  @override
  String get version => 'Versione';

  @override
  String get openSourceLicences => 'Licenze open source';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream è software libero con licenza GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 i contributori di SkyStream.\nSkyStream è software libero: puoi ridistribuirlo e modificarlo secondo i termini della GNU General Public License, versione 3. Viene fornito SENZA ALCUNA GARANZIA. Il codice sorgente è su github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Attivato';

  @override
  String get disabled => 'Disattivato';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Unisciti al nostro server';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Unisciti al nostro canale';

  @override
  String developedBy(String name) {
    return 'Sviluppato da $name';
  }

  @override
  String get system => 'Sistema';

  @override
  String get dark => 'Scuro';

  @override
  String get light => 'Chiaro';

  @override
  String get later => 'Più tardi';

  @override
  String get updateNow => 'Aggiorna ora';

  @override
  String get save => 'Salva';

  @override
  String get cancel => 'Annulla';

  @override
  String get close => 'Chiudi';

  @override
  String get delete => 'Elimina';

  @override
  String get viewDetails => 'Visualizza dettagli';

  @override
  String get clearAll => 'Cancella tutto';

  @override
  String get all => 'Tutto';

  @override
  String get none => 'Nessuno';

  @override
  String get confirmDownload => 'Conferma download';

  @override
  String get downloadNow => 'Scarica ora';

  @override
  String get downloadUnavailable => 'Download non disponibile';

  @override
  String get selectAnotherSource => 'Seleziona un\'altra fonte';

  @override
  String get watchHistoryCleared => 'Cronologia cancellata';

  @override
  String get downloadingUpdate => 'Scaricamento aggiornamento…';

  @override
  String updateAvailableTag(String tag) {
    return 'Aggiornamento disponibile: $tag';
  }

  @override
  String get selectProviderToStart => 'Seleziona un provider per iniziare';

  @override
  String get continueWatching => 'Continua a guardare';

  @override
  String get noInternetConnection => 'Nessuna connessione Internet';

  @override
  String get goToDownloads => 'Vai ai download';

  @override
  String get selectProvider => 'Seleziona provider';

  @override
  String get searchHint => 'Cerca film, serie…';

  @override
  String get recentSearches => 'Ricerche recenti';

  @override
  String removeFromSearchHistory(String query) {
    return 'Rimuovi “$query” dalla cronologia delle ricerche';
  }

  @override
  String get noResultsFound => 'Nessun risultato trovato.';

  @override
  String get popularMovies => 'Film popolari';

  @override
  String get popularTVShows => 'Serie TV popolari';

  @override
  String get newMovies => 'Nuovi film';

  @override
  String get newTVShows => 'Nuove serie TV';

  @override
  String get featuredMovies => 'Film in evidenza';

  @override
  String get featuredTVShows => 'Serie TV in evidenza';

  @override
  String get downloads => 'Download';

  @override
  String get bookmarks => 'Segnalibri';

  @override
  String get noDownloadsYet => 'Nessun download presente';

  @override
  String get deleteAll => 'Elimina tutto';

  @override
  String get completed => 'Completato';

  @override
  String get statusFinished => 'Finito';

  @override
  String get statusFailed => 'Fallito';

  @override
  String get statusCanceled => 'Annullato';

  @override
  String get statusPaused => 'In pausa';

  @override
  String get language => 'Lingua';

  @override
  String get english => 'Inglese';

  @override
  String get hindi => 'Hindi';

  @override
  String get kannada => 'Kannada';

  @override
  String get unknown => 'Sconosciuto';

  @override
  String get on => 'ON';

  @override
  String get off => 'OFF';

  @override
  String get resetDataSubtitle =>
      'Cancella impostazioni, segnalibri e cronologia, mantieni estensioni';

  @override
  String get factoryResetSubtitle =>
      'Elimina tutti i dati, impostazioni ed estensioni';

  @override
  String get developerOptionsSubtitle =>
      'Strumenti di debug e riproduzione locale';

  @override
  String get loading => 'Caricamento…';

  @override
  String get sec => 'sec';

  @override
  String get min => 'min';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Indietro di $count secondi',
      one: 'Indietro di 1 secondo',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Avanti di $count secondi',
      one: 'Avanti di 1 secondo',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Lettore integrato';

  @override
  String get customNotSet => 'Personalizzato (non impostato)';

  @override
  String get left => 'Sinistra';

  @override
  String get right => 'Destra';

  @override
  String size(int size) {
    return 'Dimensione: $size';
  }

  @override
  String get background => 'Sfondo';

  @override
  String get customDohUrlLabel => 'URL DoH personalizzato';

  @override
  String get enterCustomDohUrl => 'Inserisci il tuo URL DoH';

  @override
  String get resetDataDialogTitle => 'Ripristina dati?';

  @override
  String get resetDataDialogContent =>
      'Questo cancellerà Impostazioni, Segnalibri e Cronologia. Le estensioni installate NON verranno eliminate.';

  @override
  String get factoryResetDialogTitle => 'Azzerare tutto?';

  @override
  String get factoryResetDialogContent =>
      'Questo eliminerà TUTTO: Segnalibri, Cronologia, Impostazioni e TUTTE le estensioni. L\'azione è irreversibile.';

  @override
  String get synopsis => 'Sinossi';

  @override
  String get noDescription => 'Nessuna descrizione disponibile.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Questo video è già stato scaricato. Cosa vuoi fare?';

  @override
  String get playNow => 'Riproduci ora';

  @override
  String get upNext => 'In arrivo';

  @override
  String get no => 'No';

  @override
  String get downloadPaused => 'Download in pausa';

  @override
  String get downloading => 'Scaricamento';

  @override
  String get speed => 'Velocità';

  @override
  String get remaining => 'Rimanente';

  @override
  String get resume => 'Riprendi';

  @override
  String get pause => 'Pausa';

  @override
  String get subtitles => 'Sottotitoli';

  @override
  String get options => 'Opzioni';

  @override
  String get noSubtitlesFound => 'Nessuna traccia sottotitoli trovata';

  @override
  String get playbackSpeed => 'Velocità di riproduzione';

  @override
  String get resetDelay => 'Ripristina ritardo';

  @override
  String get resetToDefault => 'Ripristina predefiniti';

  @override
  String get fontSize => 'Dimensione carattere';

  @override
  String get textColor => 'Colore testo';

  @override
  String get backgroundColor => 'Colore sfondo';

  @override
  String get searchSubtitleNameHint => 'Cerca nome sottotitolo…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Rimuovere $repoName?';
  }

  @override
  String get addRepository => 'Aggiungi repository';

  @override
  String get installed => 'Installato';

  @override
  String get repositories => 'Repository';

  @override
  String get install => 'Installa';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Installare $pluginName da questo repository?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'La copia che hai viene da $source. Al suo posto verrà installata la versione $version da $repoName, e da quel momento gli aggiornamenti arriveranno solo da $repoName.';
  }

  @override
  String get error => 'Errore';

  @override
  String get ok => 'OK';

  @override
  String get movies => 'Film';

  @override
  String get series => 'Serie TV';

  @override
  String get anime => 'Anime';

  @override
  String get liveStreams => 'TV in diretta';

  @override
  String get debug => 'DEBUG';

  @override
  String get startOver => 'Ricomincia';

  @override
  String get goBack => 'Torna indietro';

  @override
  String get restartApp => 'Riavvia l\'app';

  @override
  String get resolving => 'Risoluzione…';

  @override
  String get downloaded => 'Scaricato';

  @override
  String get download => 'Scarica';

  @override
  String get streamUrl => 'URL Streaming';

  @override
  String get play => 'Riproduci';

  @override
  String pausedAt(String time) {
    return 'In pausa a $time';
  }

  @override
  String get confirmClearHistory =>
      'Sei sicuro di voler rimuovere tutti gli elementi dalla cronologia?';

  @override
  String seasonWithNumber(Object number) {
    return 'Stagione $number';
  }

  @override
  String get starting => 'Avvio…';

  @override
  String percentWatched(int percent) {
    return '$percent% guardato';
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
  String get debugTools => 'Strumenti debug';

  @override
  String get playLocalVideo => 'Riproduci file video locale';

  @override
  String get playLocalVideoSubtitle =>
      'Riproduci qualsiasi video dal dispositivo';

  @override
  String get streamUrlSubtitle => 'Riproduci da URL di rete';

  @override
  String get streamTorrent => 'Streaming torrent';

  @override
  String get streamTorrentSubtitle =>
      'Seleziona un file torrent locale per la riproduzione';

  @override
  String get enterVideoUrlHint => 'Inserisci URL video (http, magnet, ecc.)';

  @override
  String get networkStream => 'Streaming di rete';

  @override
  String removedFromHistory(String title) {
    return '$title rimosso dalla cronologia';
  }

  @override
  String get custom => 'Personalizzato';

  @override
  String get removeFromHistory => 'Rimuovi dalla cronologia';

  @override
  String get live => 'LIVE';

  @override
  String get volume => 'Volume';

  @override
  String get decrease => 'Diminuisci';

  @override
  String get increase => 'Aumenta';

  @override
  String get brightness => 'Luminosità';

  @override
  String get fit => 'Adatta';

  @override
  String get zoom => 'Zoom';

  @override
  String get stretch => 'Allunga';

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
    return 'Seleziona fonte per $playerName';
  }

  @override
  String get goToExtensions => 'Vai alle estensioni';

  @override
  String get availableSources => 'Fonti disponibili';

  @override
  String get seasons => 'Stagioni';

  @override
  String get episodes => 'Episodi';

  @override
  String get selectSourceToPlay =>
      'Scegli una fonte in “Fonti disponibili” per avviare la riproduzione.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString Episodi',
      one: '1 Episodio',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Nessun episodio trovato';

  @override
  String get local => 'Locale';

  @override
  String get remote => 'Remoto';

  @override
  String get torrent => 'Torrent';

  @override
  String get unlock => 'Sblocca';

  @override
  String get lock => 'Blocca';

  @override
  String get sources => 'Fonti';

  @override
  String get tracks => 'Tracce';

  @override
  String get content => 'Contenuto';

  @override
  String get stats => 'Statistiche';

  @override
  String get resize => 'Ridimensiona';

  @override
  String get next => 'Successivo';

  @override
  String get previous => 'Precedente';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Ruota';

  @override
  String get windowed => 'Finestra';

  @override
  String get fullscreen => 'Schermo intero';

  @override
  String get movieDetails => 'Dettagli Film';

  @override
  String get showDetails => 'Dettagli Serie';

  @override
  String get tagline => 'Tagline';

  @override
  String get status => 'Stato';

  @override
  String get releaseDate => 'Data d\'uscita';

  @override
  String get firstAirDate => 'Data prima messa in onda';

  @override
  String get originalLanguage => 'Lingua originale';

  @override
  String get originCountry => 'Paese d\'origine';

  @override
  String get budgetLabel => 'Budget';

  @override
  String get revenueLabel => 'Incasso';

  @override
  String get paused => 'In pausa';

  @override
  String get watched => 'Visto';

  @override
  String get watching => 'In visione';

  @override
  String get lastWatched => 'Ultima visione';

  @override
  String get movie => 'Film';

  @override
  String get director => 'Regista';

  @override
  String get creator => 'Creatore';

  @override
  String get showMore => 'Leggi tutto';

  @override
  String get showLess => 'Mostra meno';

  @override
  String get viewAll => 'Vedi tutto';

  @override
  String get serverError => 'Errore del server. Riprova più tardi.';

  @override
  String get generalError => 'Si è verificato un errore. Per favore riprova.';

  @override
  String get skip => 'Salta';

  @override
  String get skipIntro => 'Salta introduzione';

  @override
  String get skipOutro => 'Salta finale';

  @override
  String get skipRecap => 'Salta riepilogo';

  @override
  String get goLive => 'Vai in diretta';

  @override
  String get dismiss => 'Chiudi';

  @override
  String get trying => 'Tentativo';

  @override
  String get failed => 'Fallito';

  @override
  String get selected => 'Selezionato';

  @override
  String get playing => 'In riproduzione';

  @override
  String get pending => 'In attesa';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference => 'Preferenza qualità Wi-Fi e cavo';

  @override
  String get mobileQualityPreference => 'Preferenza qualità mobile';

  @override
  String get anyNoPreference => 'Qualsiasi (nessuna preferenza)';

  @override
  String get accounts => 'Account';

  @override
  String get connectionFailed => 'Connessione fallita';

  @override
  String get username => 'Nome utente';

  @override
  String get password => 'Password';

  @override
  String get apiKey => 'Chiave API';

  @override
  String get email => 'Email';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Inserisci le tue credenziali per limiti più elevati e sottotitoli senza pubblicità.';

  @override
  String get subDlAuthSubtitle =>
      'Inserisci direttamente la tua chiave API SubDL o recuperala inserendo le tue credenziali.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource funziona normalmente, ma puoi aggiungere una chiave API ufficiale per maggiore affidabilità.';

  @override
  String get qualityNotGuaranteed =>
      'La qualità non è garantita. Le fonti sono ordinate secondo questa preferenza, e una fonte con più qualità viene riprodotta in questa o nella più vicina inferiore. Tutto dipende da ciò che il provider offre davvero.';

  @override
  String get keepSourcesOriginalOrder =>
      'Mantieni l\'ordine originale delle fonti';

  @override
  String get openLink => 'Apri link';

  @override
  String get diagnostics => 'Diagnostica';

  @override
  String get viewLogs => 'Visualizza registri';

  @override
  String get viewLogsSubtitle =>
      'Visualizza attività ed errori dell\'applicazione';

  @override
  String get clearCache => 'Svuota la cache di immagini e video';

  @override
  String get clearCacheSubtitle =>
      'Libera lo spazio occupato da immagini e video nella cache';

  @override
  String get clearCacheDialogTitle => 'Svuotare la cache?';

  @override
  String get clearCacheDialogContent =>
      'Verranno eliminati i file di immagini e video nella cache. Download, impostazioni, cronologia ed estensioni restano come sono.';

  @override
  String get clearCacheNow => 'Svuota cache';

  @override
  String get cacheCleared => 'Cache svuotata';

  @override
  String get calculating => 'Calcolo…';

  @override
  String get playerControls => 'Controlli del lettore';

  @override
  String get playerControlsSubtitle =>
      'Mostra o nascondi i pulsanti del lettore';

  @override
  String get showPip => 'Pulsante Picture in picture';

  @override
  String get showResize => 'Pulsante di ridimensionamento';

  @override
  String get showRotate => 'Pulsante di rotazione';

  @override
  String get showPlaybackSpeed => 'Pulsante velocità di riproduzione';

  @override
  String get showVolume => 'Pulsante del volume';

  @override
  String get showEpisodeNavigation =>
      'Pulsanti episodio precedente / successivo';

  @override
  String get playerNothingToPlay => 'Niente da riprodurre.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Impossibile caricare le fonti: $error';
  }

  @override
  String get playerResolutionCancelled => 'Annullato.';

  @override
  String get playerNoStreamsFound => 'Nessuna fonte trovata.';

  @override
  String get playerDrmWidevine =>
      'Questa fonte usa il DRM Widevine, che richiede un modulo di licenza assente in questo lettore.';

  @override
  String get playerDrmPlayReady =>
      'Questa fonte usa il DRM PlayReady, che richiede un modulo di licenza assente in questo lettore.';

  @override
  String get playerDrmLicenceServer =>
      'Questa fonte richiede una chiave di decrittazione da un server di licenze, ma il server non ne ha fornita una utilizzabile.';

  @override
  String get playerDrmUnknown =>
      'Questa fonte è cifrata e non è stata fornita una chiave di decrittazione utilizzabile.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Riproduzione non riuscita: $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nessuna delle $count fonti si è avviata.',
      one: 'L\'unica fonte non si è avviata.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nessuna delle $count fonti si è avviata – $reason',
      one: 'L\'unica fonte non si è avviata – $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Preparazione del torrent…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total peer · $speed · $loaded scaricati';
  }

  @override
  String get playerReasonTorrentNotPrepared =>
      'impossibile preparare il torrent';

  @override
  String get playerReasonNoPlayableAddress =>
      'la fonte non ha un indirizzo riproducibile';

  @override
  String get playerReasonLiveFeedDropped =>
      'la diretta si è interrotta più volte';

  @override
  String get playerReasonStreamEndedEarly => 'il video è finito troppo presto';

  @override
  String get playerReasonPlaybackError => 'errore di riproduzione';

  @override
  String get playerReasonSourceStoppedResponding =>
      'la fonte ha smesso di rispondere';

  @override
  String get playerReasonSourceNeverStarted => 'la fonte non è mai partita';

  @override
  String get playerReasonNetworkDropped => 'la connessione di rete è caduta';

  @override
  String get playerSourceReachable => 'Raggiungibile';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'il video è finito prima di iniziare';

  @override
  String playerFinished(String title) {
    return 'Hai finito di guardare “$title”';
  }

  @override
  String get playerReconnecting => 'Riconnessione…';

  @override
  String get playerWaitingForNetwork => 'In attesa della rete…';

  @override
  String get torrentStats => 'Statistiche torrent';

  @override
  String get original => 'Originale';

  @override
  String playerTrackNumber(int id) {
    return 'Traccia $id';
  }

  @override
  String get subtitleDelay => 'Ritardo sottotitoli';

  @override
  String get playerSourceRestoredPrevious =>
      'Questa fonte non si avvia. È stata ripristinata la precedente.';

  @override
  String get playerTorrentFileNotReady =>
      'Questo file non è ancora pronto per la riproduzione.';

  @override
  String get torrentFiles => 'File del torrent';

  @override
  String get audio => 'Audio';

  @override
  String get noAudioTracksReported => 'Nessuna traccia audio segnalata';

  @override
  String get loadSubtitleFile => 'Carica file sottotitoli';

  @override
  String get searchSubtitlesOnline => 'Cerca online';

  @override
  String get subtitleLanguage => 'Lingua dei sottotitoli';

  @override
  String subtitleSearchFailed(String error) {
    return 'Ricerca non riuscita: $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Cerca un titolo per trovare i suoi sottotitoli.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Nessun sottotitolo trovato. Prova un altro titolo o un\'altra lingua, oppure controlla la connessione.';

  @override
  String get seedsPeers => 'Seed / Peer';

  @override
  String get subtitleAppearanceNote =>
      'Le modifiche hanno effetto subito. Mentre guardi un video puoi farle anche da “Stile sottotitoli” nella scheda Sottotitoli del lettore.';

  @override
  String get textSize => 'Dimensione testo';

  @override
  String get subtitleTextColour => 'Colore testo';

  @override
  String get resetSubtitleAppearance => 'Ripristina aspetto sottotitoli';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Torna al testo bianco, dimensione 22';

  @override
  String get subtitlePreviewSample =>
      'Però! Perché la città è più bella lunedì?';

  @override
  String get colorWhite => 'Bianco';

  @override
  String get colorYellow => 'Giallo';

  @override
  String get colorCyan => 'Ciano';

  @override
  String get colorGreen => 'Verde';

  @override
  String get colorMagenta => 'Magenta';

  @override
  String get colorRed => 'Rosso';

  @override
  String get colorBlack => 'Nero';

  @override
  String get colorDarkGrey => 'Grigio scuro';

  @override
  String get subtitleStyle => 'Stile sottotitoli';

  @override
  String get subtitleBackgroundOpacity => 'Opacità sfondo';

  @override
  String get subtitleOutline => 'Contorno';

  @override
  String get subtitleOutlineNone => 'Nessuno';

  @override
  String get subtitleOutlineThin => 'Sottile';

  @override
  String get subtitleOutlineNormal => 'Normale';

  @override
  String get subtitleOutlineThick => 'Spesso';

  @override
  String get subtitlePosition => 'Posizione';

  @override
  String get subtitlePositionBottom => 'In basso';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent%';
  }

  @override
  String get subtitleBold => 'Grassetto';

  @override
  String get subtitleFont => 'Carattere';

  @override
  String get subtitleFontDefault => 'Predefinito';

  @override
  String get subtitleFontSerif => 'Con grazie';

  @override
  String get subtitleFontMonospace => 'A larghezza fissa';

  @override
  String get subtitleTextOpacity => 'Opacità testo';

  @override
  String subtitlePercent(int percent) {
    return '$percent%';
  }

  @override
  String get subtitleEncoding => 'Codifica';

  @override
  String get subtitleEncodingAuto => 'Automatica';

  @override
  String get subtitleEncodingCentralEuropean => 'Europa centrale';

  @override
  String get subtitleEncodingCyrillic => 'Cirillico';

  @override
  String get subtitleEncodingWestern => 'Occidentale';

  @override
  String get subtitleEncodingGreek => 'Greco';

  @override
  String get subtitleEncodingTurkish => 'Turco';

  @override
  String get subtitleEncodingHebrew => 'Ebraico';

  @override
  String get subtitleEncodingArabic => 'Arabo';

  @override
  String get subtitleEncodingBaltic => 'Baltico';

  @override
  String get subtitleEncodingVietnamese => 'Vietnamita';

  @override
  String get stepperDecrease => 'Diminuisci';

  @override
  String get stepperIncrease => 'Aumenta';

  @override
  String get playerNowPlaying => 'In riproduzione';

  @override
  String get playerQualityFilterDropped =>
      'Nessuna fonte corrisponde alla qualità preferita, quindi sono elencate tutte.';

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
  String get playerFiles => 'File';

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
  String get audioDelay => 'Ritardo audio';

  @override
  String get subtitleSearchTitleFallback =>
      'Nessun risultato per l\'ID di questo titolo. Ecco i risultati per nome.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Nessun sottotitolo per questo episodio. Questi sono per l\'intera stagione: controlla il numero dell\'episodio nel nome del file.';

  @override
  String get sourcesSearching => 'Ricerca negli scraper…';

  @override
  String get sourcesEmptyFiltered =>
      'Nessuna fonte corrisponde ai filtri attuali.';

  @override
  String get sourcesEmptyAllFailed =>
      'Tutti gli scraper hanno fallito. Controlla la connessione o aggiornali.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    return 'Nessuna fonte trovata. Scraper con errori: $failed su $total.';
  }

  @override
  String get sourcesEmptyNothingFound =>
      'Nessuno dei tuoi scraper ha questo titolo.';

  @override
  String get subtitleDefault => 'Sottotitoli all\'avvio';

  @override
  String get subtitleDefaultAuto => 'Automatico';

  @override
  String get subtitleDefaultAutoDetail =>
      'Il video parte con i sottotitoli scelti dalla fonte, se possibile nella tua lingua dei sottotitoli.';

  @override
  String get subtitleDefaultOffDetail =>
      'Il video parte senza sottotitoli. Puoi sempre attivarli dal menu Sottotitoli del lettore.';

  @override
  String get audioLanguage => 'Lingua dell\'audio';

  @override
  String get audioLanguageAuto => 'Automatica';

  @override
  String get audioLanguageAutoDetail =>
      'Il video parte con l\'audio scelto dalla fonte.';

  @override
  String get networkBuffer => 'Buffer di rete';

  @override
  String playerGettingLinks(String plugin) {
    return 'Recupero delle fonti da $plugin…';
  }

  @override
  String get playerSourceChecking => 'Controllo…';

  @override
  String get playerSourceOpening => 'Apertura…';

  @override
  String get playerSourceNotChecked => 'Non controllata';

  @override
  String get playerReasonNoAnswer => 'nessuna risposta dal link';

  @override
  String get playerSourceUnplayable => 'Non riproducibile';

  @override
  String get playerSourceCannotSeek => 'Salto impossibile';

  @override
  String get playerSourceNotVideo => 'Non è un video';

  @override
  String get nuvioPlugins => 'Plugin Nuvio';

  @override
  String get stremioAddons => 'Add-on Stremio';

  @override
  String get addonSourcesSearchTooltip => 'Cerca tra le fonti';

  @override
  String get addonSourcesCloseSearchTooltip => 'Chiudi ricerca';

  @override
  String get addonSourcesSearchHint => 'Add-on, provider, qualità…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'Estensioni CloudStream';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Installa e gestisci le estensioni CloudStream (.cs3)';

  @override
  String get cloudStreamOn =>
      'I provider delle estensioni installate compaiono nella Home, nella ricerca e nell\'elenco dei provider.';

  @override
  String get cloudStreamOff =>
      'Disattivato: le estensioni CloudStream non vengono caricate e i loro provider sono nascosti ovunque. Non viene disinstallato nulla.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count aggiornamenti disponibili',
      one: '$count aggiornamento disponibile',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Rimuovi';

  @override
  String cloudStreamProviders(String names) {
    return 'Provider: $names';
  }

  @override
  String get cloudStreamUpdate => 'Aggiorna';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Estensione rimossa: $name';
  }

  @override
  String get clearanceVerify => 'Verifica';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Verifica automatica su $count siti…',
      one: 'Verifica automatica su $count sito…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count siti hanno bisogno di te',
      one: '$count sito ha bisogno di te',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count verificati',
      one: '$count verificato',
    );
    return '$_temp0';
  }

  @override
  String checksChecking(int count) {
    return '$count in verifica';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count non verificabili',
      one: '$count non verificabile',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'Apertura della verifica su $site…';
  }

  @override
  String get checksVerifyAll => 'Verifica tutti';

  @override
  String get checksShow => 'Mostra i siti';

  @override
  String get checksHide => 'Nascondi i siti';

  @override
  String get checkStateNeedsYou => 'Serve una tua breve verifica';

  @override
  String get checkStateCleared => 'Verificato';

  @override
  String get checkStateSearchingAgain => 'Verificato · nuova ricerca in corso…';

  @override
  String get checkStateUnreachable => 'Impossibile raggiungere il sito';

  @override
  String get checkStateBlocked => 'Bloccato dal sito; prova senza VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Il sito porta il browser su $host; forse l\'estensione va aggiornata';
  }

  @override
  String get checkStateStillNotCleared => 'Non ancora verificato';

  @override
  String get checkStateOutdated =>
      'Aggiorna Android System WebView per superare la verifica su questo sito';

  @override
  String get checkStateTooOld =>
      'Il browser di questo dispositivo è troppo vecchio per la verifica su questo sito';

  @override
  String get checkStateIneffective =>
      'La verifica è superata, ma questo sito rifiuta ancora SkyStream. Riprova tra qualche minuto.';

  @override
  String get checkStateKeepsAsking =>
      'Questo sito continua a chiedere la verifica. Riprova più tardi o senza VPN.';

  @override
  String get checkUpdateWebView => 'Aggiorna';

  @override
  String get checkAskAgain => 'Chiedi di nuovo';

  @override
  String get checkQuietNote => 'Non si aprirà da sola';

  @override
  String checkMovedFrom(String site) {
    return 'trasferito da $site';
  }

  @override
  String get checkCloudStreamExtension => 'Un\'estensione CloudStream';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Verifica automatica su $site… $seconds s';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site richiede una breve verifica';
  }

  @override
  String get extensionSheetCantShow =>
      'Questa parte non si può ancora mostrare in SkyStream.';

  @override
  String get extensionSheetClose => 'Chiudi';

  @override
  String get extensionSheetForceClose => 'Forza chiusura';

  @override
  String get extensionSheetMore => 'Altro';

  @override
  String extensionSheetError(String error) {
    return 'Errore dell\'estensione: $error';
  }

  @override
  String get extensionSheetFieldHint => 'Scrivi qui';

  @override
  String get extensionCopied => 'Copiato';

  @override
  String get extensionOpenLink => 'Apri link';

  @override
  String get swipeAgainToBoost =>
      'Scorri di nuovo verso l\'alto per superare il 100%';

  @override
  String get showStatusOngoing => 'In corso';

  @override
  String get showStatusCompleted => 'Concluso';

  @override
  String get comingSoon => 'Prossimamente';

  @override
  String episodeAirsOn(String date) {
    return 'In onda il $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Stagione $number: $name';
  }

  @override
  String castLine(String names) {
    return 'Cast: $names';
  }

  @override
  String get actorRoleMain => 'Principale';

  @override
  String get actorRoleSupporting => 'Secondario';

  @override
  String get actorRoleBackground => 'Comparsa';

  @override
  String get playerQuality => 'Qualità';

  @override
  String get playerQualityAuto => 'Automatica';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Automatica · $height';
  }

  @override
  String get networkBufferAuto => 'Automatico (consigliato)';

  @override
  String get networkBufferAutoHint =>
      'Dimensionato per ogni video in base al suo bitrate e alla memoria di questo dispositivo.';

  @override
  String get devQoeLog => 'Registro QoE';

  @override
  String get devQoeLogSubtitle =>
      'Scrive i tempi di riproduzione nel registro dell\'app';

  @override
  String get playerGoLive => 'Vai alla diretta';

  @override
  String playerBehindLive(String time) {
    return '$time dietro la diretta';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Schermo: $width × $height dp a $ratio×';
  }

  @override
  String get windowMinimize => 'Riduci a icona';

  @override
  String get windowMaximize => 'Ingrandisci';

  @override
  String get windowRestore => 'Ripristina';

  @override
  String get windowStayOnTop => 'Sempre in primo piano';

  @override
  String get menuWindow => 'Finestra';

  @override
  String get menuStayOnTop => 'Sempre in primo piano';

  @override
  String get menuDisableStayOnTop => 'Non tenere in primo piano';

  @override
  String get migrationTitle => 'Aggiornamento della libreria';

  @override
  String get migrationBody =>
      'Succede una sola volta dopo un aggiornamento. Cronologia, segnalibri, download e impostazioni vengono trasferiti.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Passaggio $step di $steps';
  }

  @override
  String get migrationStalled =>
      'L\'aggiornamento della libreria non è stato completato le ultime due volte.';

  @override
  String get storageNewerTitle =>
      'Questa libreria è di una versione più recente di SkyStream';

  @override
  String get storageNewerBody =>
      'Per aprirla, installa l\'ultima versione di SkyStream. Su questo dispositivo non è cambiato nulla.';

  @override
  String get safeStartNotice =>
      'SkyStream si è avviato senza estensioni dopo due avvii non riusciti.';

  @override
  String get extensionsOffThisLaunch =>
      'Le estensioni sono disattivate per questo avvio, perché l\'app non è partita correttamente. Torneranno al prossimo avvio.';

  @override
  String get checkForUpdates => 'Cerca aggiornamenti';

  @override
  String get addAddon => 'Aggiungi add-on';

  @override
  String get switchOn => 'Attiva';

  @override
  String get switchOff => 'Disattiva';

  @override
  String get catalogLastCheckFailed =>
      'Ultimo controllo aggiornamenti non riuscito';

  @override
  String get catalogErrorNotARepository =>
      'Questo indirizzo non è un repository';

  @override
  String get catalogErrorUnreachable => 'Sito non raggiungibile';

  @override
  String get catalogErrorNeedsPerson =>
      'Il sito chiede una verifica: aprilo e superala';

  @override
  String get catalogErrorTooLarge => 'Troppo grande da caricare';

  @override
  String get catalogErrorBadArchive =>
      'Il file scaricato non è un plugin utilizzabile';

  @override
  String get catalogErrorIncompatible =>
      'Non compatibile con questa versione dell\'app';

  @override
  String get catalogErrorAlreadyAdded => 'Indirizzo già aggiunto';

  @override
  String get catalogErrorSystemOff => 'Prima attiva CloudStream';

  @override
  String get catalogErrorNotListed => 'Non più presente nel repository';

  @override
  String get catalogErrorNameClash =>
      'Due scraper hanno lo stesso nome di file';

  @override
  String get catalogErrorUnexpected => 'Si è verificato un errore';

  @override
  String get repositoryGeneric => 'Repository';

  @override
  String get addonGeneric => 'Add-on';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nuovi repository',
      one: '$count nuovo repository',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions => 'Aggiungi estensioni per fare ricerche';

  @override
  String get searchSectionLoadFailed => 'Caricamento non riuscito';

  @override
  String get extensionFailedTimeout => 'Tempo di risposta scaduto';

  @override
  String get extensionFailedCheck => 'Il sito chiede una verifica';

  @override
  String get extensionFailedOffline => 'Connessione non riuscita';

  @override
  String get extensionCutShort => 'Interruzione prima della risposta';

  @override
  String get titleMissing =>
      'L\'estensione di questo titolo non è installata o è disattivata';

  @override
  String get titleExtensionFailed =>
      'L\'estensione di questo titolo non si è caricata';

  @override
  String get titleWaiting => 'In attesa che si carichi l\'estensione';

  @override
  String get titleNotDescribed =>
      'Nessun add-on ha informazioni su questo titolo';

  @override
  String get noStreamsFound => 'Nessuna fonte trovata';

  @override
  String get checkingDebrid => 'Controllo debrid…';

  @override
  String get titleNeedsTmdbKey => 'Per questo titolo serve una chiave TMDB';

  @override
  String get titleTmdbKeyRefused => 'TMDB ha rifiutato la chiave';

  @override
  String get titleNoDetails => 'Non ci sono dettagli per questo titolo';

  @override
  String get titleNotLinked =>
      'Questo anime non è collegato a TMDB, quindi non si possono trovare fonti';

  @override
  String get gridEmpty => 'Niente da mostrare qui';

  @override
  String get gridLoadFailed => 'Impossibile caricare questo elenco';

  @override
  String get gridMoreFailed => 'Impossibile caricare altri titoli';

  @override
  String get gridUnavailable => 'Questo elenco non è disponibile';

  @override
  String get chooseProvider => 'Scegli provider';

  @override
  String get homeFirstRunTitle => 'Aggiungi un provider per iniziare';

  @override
  String get homeFirstRunBody =>
      'SkyStream non include contenuti: li portano i provider, dai repository che aggiungi tu.';

  @override
  String get homeStepAddRepository => 'Aggiungi un repository';

  @override
  String get homeStepInstallProvider => 'Installa un provider';

  @override
  String get homeSelectBody =>
      'Scegli un provider per riempire la Home o installane uno da Estensioni.';

  @override
  String get homeNothingTitle => 'Niente nella Home';

  @override
  String get homeNothingBody =>
      'Qui non c\'è nessun provider. Scegline uno o trova qualcosa in Esplora.';

  @override
  String get exploreTitles => 'Esplora i titoli';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider non è disponibile';
  }

  @override
  String get homeUnavailableBody =>
      'Forse il provider è stato rimosso o disattivato, oppure non si è caricato. Resta la scelta per la Home.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Impossibile caricare $provider';
  }

  @override
  String get youreOffline => 'Sei offline';

  @override
  String get wifiSignInTitle => 'Questa rete Wi-Fi richiede l\'accesso';

  @override
  String get wifiSignInBody => 'Non si carica nulla finché non fai l\'accesso.';

  @override
  String get wifiSignInOpen => 'Accedi al Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'Impossibile aprire la pagina di accesso. Apri le impostazioni Wi-Fi del dispositivo.';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider non ha niente da mostrare';
  }

  @override
  String get homeOfflineSaved => 'Offline · titoli dell\'ultima volta';

  @override
  String get homeUpdateFailedSaved =>
      'Non aggiornato · titoli dell\'ultima volta';

  @override
  String get homeOneProviderAtATime => 'La Home mostra un provider alla volta';

  @override
  String get homeShowNothing => 'Non mostrare nulla nella Home';

  @override
  String get searchProviders => 'Cerca provider';

  @override
  String get addToBookmarks => 'Aggiungi ai segnalibri';

  @override
  String get removeFromBookmarks => 'Rimuovi dai segnalibri';

  @override
  String get bookmarkAddFailed => 'Impossibile aggiungere ai segnalibri';

  @override
  String get moreOptions => 'Altre opzioni';

  @override
  String get keyHintEnter => 'Invio';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number di $count';
  }

  @override
  String get homePauseSlideshow => 'Metti in pausa la presentazione';

  @override
  String get homePlaySlideshow => 'Avvia la presentazione';

  @override
  String get homeMoreInfo => 'Altre info';

  @override
  String get viewDetailsAction => 'Visualizza dettagli';

  @override
  String get clearWatchHistoryTitle => 'Cancellare la cronologia?';

  @override
  String get clearWatchHistoryBody =>
      'Tutto ciò che hai guardato verrà rimosso dalla Cronologia e dalla riga Continua a guardare. Segnalibri e download restano.';

  @override
  String homeMinutesLeft(int minutes) {
    return 'Ancora $minutes min';
  }

  @override
  String get homeLiveChannel => 'Canale in diretta';

  @override
  String get removeFromHistoryAction => 'Rimuovi dalla cronologia';

  @override
  String get removeFromTraktAction => 'Rimuovi da Trakt';

  @override
  String get syncedFromTrakt => 'Sincronizzati da Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'Rimuovere “$title” da Trakt?';
  }

  @override
  String get removeFromTraktBody =>
      'I progressi di questo titolo verranno rimossi dal tuo account Trakt, su tutti i dispositivi che lo sincronizzano. La cronologia di questo dispositivo resta.';

  @override
  String get syncedRemoveFailed => 'Impossibile rimuovere da Trakt';

  @override
  String searchResultsFor(String query) {
    return 'Risultati per “$query”';
  }

  @override
  String get searchScopeAll => 'Tutti i provider';

  @override
  String searchOnlyProvider(String provider) {
    return 'Solo $provider';
  }

  @override
  String get searchClearQuery => 'Cancella ricerca';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· niente';

  @override
  String get searchChipFailed => 'errore';

  @override
  String get searchChipFailedRetry => 'errore · Riprova';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Riprova';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count risultati',
      one: '$count risultato',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, ricerca in corso';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, nessun risultato';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, ricerca non riuscita';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, ricerca non riuscita. Riprova';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count risultati',
      one: '$count risultato',
    );
    return '$provider, $_temp0 finora. Riprova';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count risultati',
      one: '$count risultato',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'Diretta';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Cerca tra i tuoi provider';

  @override
  String searchNoResultsFor(String query) {
    return 'Nessun risultato per “$query”';
  }

  @override
  String get searchAllProviders => 'Cerca ovunque';

  @override
  String get searchFailedTitle => 'Ricerca non riuscita';

  @override
  String get searchSuggestions => 'Suggerimenti';

  @override
  String get searchClearRecents => 'Cancella';

  @override
  String get searchClearRecentsTitle => 'Cancellare le ricerche recenti?';

  @override
  String get searchClearRecentsBody =>
      'Verranno cancellate da Cerca e anche dalla ricerca di Esplora.';

  @override
  String searchFillSuggestion(String title) {
    return 'Metti “$title” nel campo di ricerca';
  }

  @override
  String get clearRecentSearches => 'Cancella ricerche recenti';

  @override
  String get searchBackClears => 'Indietro cancella la ricerca';

  @override
  String get letterGridSpace => 'Spazio';

  @override
  String get letterGridBackspace => 'Cancella lettera';

  @override
  String get letterGridKeyboard => 'Tastiera di sistema';

  @override
  String get exploreFilters => 'Filtri';

  @override
  String exploreFiltersActive(int count) {
    return 'Filtri attivi: $count';
  }

  @override
  String get exploreGenre => 'Genere';

  @override
  String get exploreYear => 'Anno';

  @override
  String get exploreRating => 'Valutazione';

  @override
  String get exploreTitleLanguage => 'Lingua dei titoli';

  @override
  String get exploreAnyGenre => 'Tutti i generi';

  @override
  String get exploreAnyYear => 'Tutti gli anni';

  @override
  String get exploreAnyRating => 'Tutte le valutazioni';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating+ stelle';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Lingua: $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Lingua titoli: $language';
  }

  @override
  String get exploreClear => 'Cancella';

  @override
  String get exploreDone => 'Fine';

  @override
  String get exploreRemoveFilter => 'Rimuovi filtro';

  @override
  String get exploreTitleRomaji => 'Romaji';

  @override
  String get exploreTitleNative => 'Originale';

  @override
  String get exploreTrendingTvShows => 'Serie TV di tendenza';

  @override
  String get exploreAiringToday => 'In onda oggi';

  @override
  String get exploreAnimeTrending => 'Di tendenza ora';

  @override
  String get exploreAnimeAiredRecently => 'Iniziati di recente';

  @override
  String get exploreAnimeTopSeason => 'I migliori della stagione';

  @override
  String get exploreAnimeBestLastSeason => 'I migliori della scorsa stagione';

  @override
  String get exploreNeedsTmdbKey =>
      'La pagina Esplora richiede una chiave TMDB';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Film e serie vengono da TMDB. Per Anime e Stremio non serve una chiave.';

  @override
  String get exploreRowFailed => 'Impossibile caricare questa riga';

  @override
  String get exploreLoadFailed => 'Impossibile caricare Esplora';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'TMDB non è raggiungibile, quindi non si possono trovare fonti';

  @override
  String get sourcesCached => 'In cache';

  @override
  String get sourcesOpensApp => 'Altra app';

  @override
  String get libraryHistory => 'Cronologia';

  @override
  String get libraryNoDownloadsHint =>
      'I film e gli episodi che scarichi si guardano qui, anche offline.';

  @override
  String get libraryNoBookmarks => 'Nessun segnalibro';

  @override
  String get libraryNoBookmarksHint =>
      'Aggiungi un titolo ai segnalibri dalla sua pagina e lo troverai qui.';

  @override
  String get libraryNoHistory => 'Ancora niente qui';

  @override
  String get libraryNoHistoryHint => 'Qui trovi ciò che guardi.';

  @override
  String get libraryDownloadsFailed => 'Impossibile caricare i download';

  @override
  String get libraryBookmarksFailed => 'Impossibile caricare i segnalibri';

  @override
  String get libraryHistoryFailed => 'Impossibile caricare la cronologia';

  @override
  String get bookmark => 'Segnalibro';

  @override
  String get settingsFullScreenLine =>
      'L\'app riempie lo schermo e il lettore usa la sua disposizione per TV, per un computer collegato a un televisore.';

  @override
  String get settingsGeneralLine => 'Lingua, scheda iniziale, cronologia';

  @override
  String get settingsSystemDefault => 'Predefinita di sistema';

  @override
  String get settingsWatchHistoryOn => 'Serve per la riga Continua a guardare';

  @override
  String get searchChipSiteCheck => 'verifica';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, in attesa della verifica anti-bot';
  }

  @override
  String get searchCheckStateChecking => 'Verifica automatica…';

  @override
  String get searchCheckStateOpening => 'Apertura della verifica…';

  @override
  String get sourcesOpen => 'Apri';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host ha bloccato questa connessione; prova senza VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host ha risposto con l\'errore $status';
  }

  @override
  String get extensionNotHandled => 'Non gestisce questo tipo di titolo';

  @override
  String sourcesOfSystem(String system) {
    return 'Fonti $system';
  }

  @override
  String get sourcesAsking => 'Ricerca negli add-on…';

  @override
  String get sourcesSearchingLinks => 'Ricerca delle fonti…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links fonti',
      one: '$links fonte',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons add-on',
      one: '$addons add-on',
    );
    return '$_temp0 da $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fonti trovate',
      one: '$count fonte trovata',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fonti',
      one: '$count fonte',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fonti',
      one: '$count fonte',
    );
    String _temp1 = intl.Intl.pluralLogic(
      unavailable,
      locale: localeName,
      other: '$unavailable non disponibili',
      one: '$unavailable non disponibile',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String sourcesWorking(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count funzionano',
      one: '$count funziona',
    );
    return '$_temp0';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      working,
      locale: localeName,
      other: '$working funzionano',
      one: '$working funziona',
    );
    String _temp1 = intl.Intl.pluralLogic(
      unavailable,
      locale: localeName,
      other: '$unavailable non disponibili',
      one: '$unavailable non disponibile',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String sourcesUnavailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count non disponibili',
      one: '$count non disponibile',
    );
    return '$_temp0';
  }

  @override
  String get sourcesTopPick => 'Scelta migliore';

  @override
  String sourcesReady(int count) {
    return 'Pronte da guardare ($count)';
  }

  @override
  String get sourcesTested => 'Testate';

  @override
  String get sourcesDirect => 'Link diretto';

  @override
  String get sourcesNoneForTitle => 'Nessuna fonte per questo titolo';

  @override
  String get sourcesWaiting => 'In attesa…';

  @override
  String sourcesBlocked(int status) {
    return 'Bloccata ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Non trovata ($status)';
  }

  @override
  String get sourcesUnreachable => 'Irraggiungibile';

  @override
  String get sourcesTimedOut => 'Tempo scaduto';

  @override
  String get sourcesClearFilters => 'Cancella filtri';

  @override
  String get sourcesEmptyNoneOn =>
      'Nessun add-on o scraper che trova fonti è attivo. Aggiungine uno in Estensioni.';

  @override
  String get sourcesEmptyNoId =>
      'Questo titolo non ha un ID TMDB o IMDb, quindi non si possono trovare fonti';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Nessuno dei tuoi add-on ha fonti per questo tipo di titolo.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Nessuno dei tuoi scraper ha fonti per questo tipo di titolo.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Nessuno dei tuoi add-on o scraper ha fonti per questo tipo di titolo.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Nessun add-on ha trovato fonti per questo titolo.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Nessun add-on o scraper ha trovato fonti per questo titolo.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Tutti gli add-on hanno fallito. Controlla la connessione o aggiornali.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Tutti gli add-on e gli scraper hanno fallito. Controlla la connessione o aggiorna le estensioni.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    return 'Nessuna fonte trovata. Add-on con errori: $failed su $total.';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    return 'Nessuna fonte trovata. Add-on e scraper con errori: $failed su $total.';
  }

  @override
  String get bookmarkRemoved => 'Rimosso dai segnalibri';

  @override
  String get libraryUndo => 'Annulla';

  @override
  String get libraryCantOpen => 'Questo titolo non si può aprire da qui.';

  @override
  String get libraryRemoveFailed => 'Impossibile rimuovere. Riprova.';

  @override
  String get libraryStillLoading =>
      'Le estensioni si stanno ancora caricando. Riprova tra un attimo.';

  @override
  String get historyTitle => 'Cronologia';

  @override
  String get historyOff =>
      'La cronologia è disattivata, quindi non viene aggiunto nulla di nuovo.';

  @override
  String get libraryDownloadQueue => 'Coda dei download';

  @override
  String get libraryInProgress => 'In corso';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString in download';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString in coda';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString in attesa';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString in pausa';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString falliti',
      one: '$countString fallito',
    );
    return '$_temp0';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString completati',
      one: '$countString completato',
    );
    return '$_temp0';
  }

  @override
  String get libraryStatusQueued => 'In coda';

  @override
  String get libraryStatusStarting => 'Avvio';

  @override
  String get libraryStatusWaiting => 'In attesa';

  @override
  String get libraryReasonNoSpace => 'Spazio insufficiente';

  @override
  String get libraryReasonConnection => 'Connessione persa';

  @override
  String get libraryReasonNoAccess => 'Nessun accesso alla cartella';

  @override
  String get libraryReasonLink => 'Il link non funziona più';

  @override
  String get libraryReasonNoLink => 'Nessuna fonte trovata';

  @override
  String get libraryFindsLink => 'Ricerca di un nuovo link';

  @override
  String get libraryReasonUnsupported => 'Questo tipo non si può salvare';

  @override
  String get libraryFileGone =>
      'File non trovato. È stato spostato o eliminato.';

  @override
  String get libraryFileOutOfReach =>
      'Cartella non raggiungibile. La scheda o l\'unità è collegata?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number: $name';
  }

  @override
  String get libraryShowEpisodes => 'Mostra episodi';

  @override
  String get libraryHideEpisodes => 'Nascondi episodi';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / circa $total';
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
    return 'Circa $size';
  }

  @override
  String get settingsGroupPreferences => 'Preferenze';

  @override
  String get settingsGroupApp => 'App';

  @override
  String get settingsSkystreamLine => 'Repository e relative estensioni';

  @override
  String get settingsNuvioLine => 'Scraper che trovano fonti';

  @override
  String get settingsStremioLine => 'Cataloghi, fonti e sottotitoli';

  @override
  String get settingsAppLine => 'Opzioni sviluppatore';

  @override
  String get settingsAboutLine => 'Sviluppatore, community, versione';

  @override
  String get settingsNotSaved =>
      'Impossibile salvare. La modifica vale finché non chiudi l\'app.';

  @override
  String get settingsSkystream => 'Provider SkyStream';

  @override
  String get settingsApp => 'Dati e sviluppo';

  @override
  String sourceNumber(int number) {
    return 'Fonte $number';
  }

  @override
  String get librarySelect => 'Seleziona';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString selezionati',
      one: '$countString selezionato',
    );
    return '$_temp0';
  }

  @override
  String librarySelectedOf(int selected, int count) {
    final intl.NumberFormat selectedNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String selectedString = selectedNumberFormat.format(selected);
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Selezionati: $selectedString su $countString';
  }

  @override
  String get librarySelectAll => 'Seleziona tutto';

  @override
  String get libraryDeselectAll => 'Deseleziona tutto';

  @override
  String get libraryCancelSelection => 'Annulla selezione';

  @override
  String get librarySelectDone => 'Fine';

  @override
  String get libraryDeleteSelected => 'Elimina selezionati';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Elimina $countString';
  }

  @override
  String get libraryDeleteOne => 'Eliminare questo download?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Eliminare $countString episodi?',
      one: 'Eliminare $countString episodio?',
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
      other: 'Eliminare $countString download?',
      one: 'Eliminare $countString download?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return 'Il download di “$name” verrà eliminato da questo dispositivo.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Verranno eliminati da questo dispositivo.',
      one: 'Verrà eliminato da questo dispositivo.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Così liberi $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'La parte già scaricata di “$name” verrà eliminata.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Le parti già scaricate verranno eliminate.',
      one: 'La parte già scaricata verrà eliminata.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Rimuovere dall\'elenco?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'I loro file non ci sono più.',
      one: 'Il suo file non c\'è più.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'I loro file ora non sono raggiungibili, quindi restano dove sono.',
      one: 'Il suo file ora non è raggiungibile, quindi resta dov\'è.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Impossibile eliminare “$name”';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Impossibile eliminare $count download',
      one: 'Impossibile eliminare $count download',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'I loro file restano dove sono. Rimuovere i download solo dall\'elenco?',
      one: 'Il suo file resta dov\'è. Rimuovere il download solo dall\'elenco?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Mantieni';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count download restano nell\'elenco. Le loro cartelle ora non sono raggiungibili.',
      one:
          '$count download resta nell\'elenco. La sua cartella ora non è raggiungibile.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Impossibile eliminare $count download, che restano nell\'elenco.',
      one: 'Impossibile eliminare $count download, che resta nell\'elenco.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'Rimozione non ancora possibile. Riprova tra un attimo.';

  @override
  String get libraryDeleted => 'Eliminazione completata';

  @override
  String get libraryCancelDownload => 'Annulla download';

  @override
  String get libraryCancelQuestion => 'Annullare questo download?';

  @override
  String libraryCancelBody(String size) {
    return 'La parte già scaricata ($size) verrà eliminata.';
  }

  @override
  String get libraryDownloadFailed => 'Download non riuscito';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Impossibile avviare $count download. Riprova.',
      one: 'Impossibile avviare il download. Riprova.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint =>
      'Inizierà quando un altro download sarà finito.';

  @override
  String get libraryWaits => 'Riprende da solo.';

  @override
  String get libraryWaitsNetwork => 'Nessuna connessione. Riprende da solo.';

  @override
  String get libraryWaitsBusy => 'Il sito è occupato. Riprende da solo.';

  @override
  String get libraryOnlyWhileOpen =>
      'Va avanti solo mentre SkyStream è aperto.';

  @override
  String get libraryReasonTooLarge =>
      'Questa unità non può contenere file oltre 4 GB';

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
  String get libraryTimeSoon => 'meno di un minuto';

  @override
  String get libraryPauseAll => 'Metti tutto in pausa';

  @override
  String get libraryResumeAll => 'Riprendi tutto';

  @override
  String get libraryDownloadAgain => 'Scarica di nuovo';

  @override
  String get libraryWaitingNetwork => 'Nessuna connessione';

  @override
  String get libraryWaitingBusy => 'Il sito è occupato';

  @override
  String libraryTimeLeft(String time) {
    return 'Rimanente: $time';
  }

  @override
  String get playerReasonUnsupported =>
      'questo tipo di fonte non si può riprodurre su questo dispositivo';

  @override
  String get homePreviousSlide => 'Slide precedente';

  @override
  String get homeNextSlide => 'Slide successiva';

  @override
  String get bookmarkAdded => 'Aggiunto ai segnalibri';

  @override
  String syncedRemoved(String title) {
    return 'Titolo rimosso da Trakt: $title';
  }

  @override
  String get exploreSource => 'Fonte di Esplora';

  @override
  String get exploreSourceMovies => 'Film e serie';

  @override
  String get exploreSourceMoviesFrom => 'Film e serie da TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Anime da AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Fonte di Esplora: $source';
  }

  @override
  String get exploreFilterOn => 'filtro attivo';

  @override
  String get searchProvidersNone => 'Nessun provider trovato';

  @override
  String get homeRefresh => 'Ricarica';

  @override
  String get exploreHeroFailed => 'Impossibile caricare questi titoli';

  @override
  String get exploreNothingMatches => 'Niente corrisponde a questi filtri';

  @override
  String get exploreNothingHere => 'Al momento qui non c\'è niente';

  @override
  String get settingsGroupAccounts => 'Account e rete';

  @override
  String get settingsLinkElsewhere =>
      'Apri questo indirizzo sul telefono o sul computer';

  @override
  String get settingsLinkNotOpened => 'Impossibile aprire questo indirizzo';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'Episodio $number';
  }

  @override
  String get titleEpisodeNoName => 'Episodio';

  @override
  String titleEpisodesInRange(String range) {
    return 'Episodi $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Valutazione $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minuti',
      one: '$count minuto',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ancora $count minuti',
      one: 'Ancora $count minuto',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return 'Il lettore $player non è installato, quindi è stato usato quello integrato.';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player non ha potuto aprire questa fonte, quindi è stato usato il lettore integrato.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return '$player potrebbe non riprodurre questa fonte.';
  }

  @override
  String get sourcesRefresh => 'Ricarica';

  @override
  String get sourcesDetails => 'Dettagli';

  @override
  String get sourcesDetailsHide => 'Nascondi';

  @override
  String sourcesStatusAddons(int count) {
    return 'Stato degli add-on · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Scraper Nuvio · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Add-on e scraper · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'ID provati: $ids';
  }

  @override
  String get sourcesCopy => 'Copia';

  @override
  String get sourcesCopied => 'Diagnostica copiata';

  @override
  String get sourcesWhy => 'Perché?';

  @override
  String get sourcesNoLink => 'Questa fonte non ha un link utilizzabile.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Impossibile aprire $name.';
  }

  @override
  String get seasonSpecials => 'Speciali';

  @override
  String get libraryNoticeRunning => 'Download in corso';

  @override
  String get libraryNoticeFinished => 'Download completato';

  @override
  String get libraryNoticeStopped =>
      'Interrotto. Apri SkyStream per continuare.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name: $state';
  }

  @override
  String get watchParty => 'Visione di gruppo';

  @override
  String get partyStart => 'Avvia una visione di gruppo';

  @override
  String get partyAbout =>
      'Ogni persona usa le proprie estensioni. Il punto del film, le pause e la chat sono in comune.';

  @override
  String get partyCode => 'Codice per partecipare';

  @override
  String get partyShare => 'Condividi';

  @override
  String partyInvitation(String title, String code) {
    return 'Guarda $title con me su SkyStream. Apri Impostazioni, scegli “Partecipa con un codice” e scrivi $code.';
  }

  @override
  String get partyHere => 'Chi c\'è ora';

  @override
  String get partyInvite => 'Invita';

  @override
  String get partyChat => 'Chat';

  @override
  String partyYou(String name) {
    return '$name (tu)';
  }

  @override
  String get partyGuest => 'Ospite';

  @override
  String get partyHost => 'Chi organizza';

  @override
  String get partyReady => 'Tutto pronto';

  @override
  String get partyLooking => 'Ricerca di una fonte';

  @override
  String get partyNoSource => 'Nessuna fonte trovata';

  @override
  String get partyAway => 'Assente';

  @override
  String get partyTogether => 'Inizia insieme';

  @override
  String get partyHostStarts => 'Il film lo avvia chi organizza.';

  @override
  String get partyComeBack => 'Torna al film';

  @override
  String get partyMissing =>
      'Nessuna delle tue estensioni ha questo titolo. Scegli tu una fonte: andrà in sincronia con il gruppo.';

  @override
  String get partyByHand =>
      'Scegli una fonte: andrà in sincronia con il gruppo.';

  @override
  String get partyEveryone => 'Tutti possono mettere in pausa';

  @override
  String get partyLeave => 'Esci dal gruppo';

  @override
  String get partyName => 'Il tuo nome';

  @override
  String get partyJoin => 'Partecipa con un codice';

  @override
  String get partyJoinLine =>
      'Per guardare insieme a chi ha avviato una visione di gruppo';

  @override
  String get partyJoinNow => 'Partecipa';

  @override
  String get partyCodeWrong =>
      'Un codice ha otto caratteri, tra lettere e numeri.';

  @override
  String get partyConnecting => 'Connessione in corso…';

  @override
  String get partyAgain => 'Riconnessione in corso…';

  @override
  String get partyNotThere =>
      'Nessun gruppo ha questo codice. Forse la visione è già finita.';

  @override
  String get partyFull => 'Questo gruppo è al completo.';

  @override
  String get partyTooMany => 'Troppi tentativi. Riprova tra un\'ora.';

  @override
  String get partyClosed =>
      'La visione di gruppo non è disponibile al momento. Riprova più tardi.';

  @override
  String get partyOffline =>
      'Impossibile raggiungere il gruppo. Controlla la connessione.';

  @override
  String get partyOver => 'La visione di gruppo è finita.';

  @override
  String get partyMessage => 'Messaggio';

  @override
  String get partySend => 'Invia';

  @override
  String get partyNoMessages => 'Ancora nessun messaggio';

  @override
  String partyPaused(String name) {
    return 'Pausa per tutti: $name';
  }

  @override
  String get partyYouPaused => 'Hai messo in pausa per tutti';

  @override
  String partyWaitingFor(String name) {
    return 'In attesa di $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'In attesa di $count persone',
      one: 'In attesa di una persona',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count persone qui',
      one: 'Una persona qui',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses => 'Solo chi organizza può mettere in pausa';

  @override
  String get partyOnlyHostJumps =>
      'Solo chi organizza può andare indietro o avanti';

  @override
  String get partyOnlyHostPicks =>
      'Solo chi organizza può scegliere cosa guardare';

  @override
  String get partyGoesOn => 'Sei ancora nel gruppo.';

  @override
  String partySwitch(String title) {
    return 'Passa a $title';
  }

  @override
  String get partyNoSwitch => 'Al momento non si può scegliere un altro film.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Opzioni, sottotitoli: $track';
  }

  @override
  String get playerSeekBar => 'Barra di avanzamento';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ore',
      one: '$count ora',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minuti',
      one: '$count minuto',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count secondi',
      one: '$count secondo',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time su $length';
  }

  @override
  String get playerShowControls => 'Mostra controlli';

  @override
  String get playerNextEpisode => 'Prossimo episodio';

  @override
  String playerNextEpisodeIn(int count) {
    return 'In arrivo tra $count s';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'Parte da solo tra $count secondi';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Si saltano $count episodi filler',
      one: 'Si salta $count episodio filler',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Impossibile salvare.';

  @override
  String get settingsPlayerLine => 'Gesti, riproduzione, qualità, pulsanti';

  @override
  String get settingsPlayerGestures => 'Gesti sullo schermo';

  @override
  String get settingsPlayerPlayback => 'Riproduzione';

  @override
  String get settingsPlayerControls => 'Controlli';

  @override
  String get settingsMaximumVolume => 'Volume massimo';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent% · più forte dell\'originale';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent% · nessuna amplificazione';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Oltre il 100% il lettore rende l\'audio più forte di com\'è stato registrato. I film con audio basso si sentono meglio, quelli già forti possono distorcere.';

  @override
  String get settingsQualityFilter => 'Modalità filtro qualità';

  @override
  String get settingsQualityFilterAll => 'Mostra tutto (solo ordinamento)';

  @override
  String get settingsQualityFilterAllLine =>
      'Le fonti sono ordinate secondo la tua preferenza di qualità, ma nessuna viene nascosta.';

  @override
  String get settingsQualityFilterHideBelow =>
      'Nascondi fonti sotto la preferenza';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Vengono mostrate solo le fonti con la qualità preferita o superiore. Se non ce ne sono, vengono mostrate tutte.';

  @override
  String get settingsQualityFilterHideAbove =>
      'Nascondi fonti sopra la preferenza';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Vengono mostrate solo le fonti con la qualità preferita o inferiore (risparmio dati). Se non ce ne sono, vengono mostrate tutte.';

  @override
  String get settingsQualityFilterNote =>
      'La preferenza di qualità (Wi-Fi / mobile) stabilisce la soglia di questo filtro.';

  @override
  String get settingsSubtitlesLine => 'Avvio, dimensione, colore, posizione';

  @override
  String get settingsSubtitlesAppearance => 'Aspetto';

  @override
  String get settingsSubtitlesPreview => 'Anteprima dei sottotitoli';

  @override
  String get settingsNetworkLine => 'DNS su HTTPS, proxy GitHub';

  @override
  String get settingsDnsLine =>
      'Trova gli indirizzi dei siti con una connessione cifrata, in tutta l\'app e nelle estensioni.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · non risponde, quindi si usa il DNS del dispositivo';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Inserisci un indirizzo che inizia con https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host non risponde.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host risponde, ma non come server DNS su HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host rifiuta di rispondere a questa app.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · blocca la pubblicità';
  }

  @override
  String get settingsSaveAnyway => 'Salva comunque';

  @override
  String get libraryFolder => 'Posizione dei download';

  @override
  String get libraryFolderUsual => 'Cartella Download di questo dispositivo';

  @override
  String get libraryFolderOther => 'Un\'altra cartella';

  @override
  String get libraryFolderOtherHint => 'Su una scheda, un\'unità o altrove';

  @override
  String get libraryFolderNote =>
      'I video vanno lì, in una cartella chiamata Skystream. Ciò che hai già scaricato resta dov\'è.';

  @override
  String get libraryFolderTrying => 'Controllo se l\'app può salvare lì…';

  @override
  String get libraryFolderFull => 'In quella cartella non c\'è più spazio.';

  @override
  String get libraryFolderNotAllowed =>
      'L\'app non è autorizzata a salvare lì. Puoi cambiarlo nelle impostazioni del dispositivo.';

  @override
  String get libraryFolderUnwritable =>
      'L\'app non può salvare in quella cartella. Scegline un\'altra.';

  @override
  String get libraryFolderGone =>
      'Quella cartella non è raggiungibile. L\'unità o la scheda è ancora inserita?';

  @override
  String get libraryFolderNoWindow =>
      'Su questo dispositivo non è possibile scegliere una cartella.';

  @override
  String get libraryParallel => 'Download simultanei';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count alla volta',
      one: 'Uno alla volta',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Connessioni per download';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count connessioni',
      one: 'Una connessione',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Con più connessioni può essere più veloce. Alcuni siti ne permettono una sola.';

  @override
  String get searchMoviesAndShows => 'Film e serie';

  @override
  String searchIn(String what) {
    return 'Cerca in: $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count provider',
      one: '$count provider',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hanno risposto',
      one: '$count ha risposto',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'tutti hanno risposto',
      one: 'ha risposto',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count in errore',
      one: '$count in errore',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count verifiche anti-bot',
      one: '$count verifica anti-bot',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Ricerca…';

  @override
  String get searchOneSiteCheck => 'In attesa della verifica anti-bot';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count risultati',
      one: '$count risultato',
    );
    return '$_temp0 finora';
  }

  @override
  String get gridAddonGone =>
      'Questo add-on è disattivato o non è più installato';

  @override
  String get gridManageAddons => 'Gestisci add-on';

  @override
  String get exploreSourceStremioFrom => 'Cataloghi dei tuoi add-on';

  @override
  String get exploreStremio => 'Esplora Stremio';

  @override
  String exploreAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count add-on',
      one: '$count add-on',
    );
    return '$_temp0';
  }

  @override
  String exploreCatalogCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cataloghi',
      one: '$count catalogo',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Nessuno dei tuoi add-on ha ancora fonti. Installane uno che le abbia per guardare qualcosa.';

  @override
  String get exploreNoAddons => 'Nessun add-on';

  @override
  String get exploreNoAddonsHint =>
      'Installa Cinemeta per i cataloghi, poi un add-on che abbia fonti.';

  @override
  String get exploreNoCatalogs => 'Nessun catalogo da sfogliare';

  @override
  String get exploreNoCatalogsHint =>
      'Nessuno dei tuoi add-on ne ha uno. Cinemeta sì.';

  @override
  String get exploreCatalogsEmpty => 'Al momento i tuoi cataloghi sono vuoti';

  @override
  String get exploreSearchNone => 'Nessun risultato trovato';

  @override
  String get exploreSearchNoneHint =>
      'Prova un altro titolo o controlla l\'ortografia.';

  @override
  String homeCheckRunning(String site) {
    return 'Verifica automatica su $site…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'Con questa fonte non si può andare avanti o indietro. Parte solo dall\'inizio.';

  @override
  String get playerMinuteMissing =>
      'In questo video manca una parte di circa un minuto.';

  @override
  String get playerSubtitlesNotLoaded =>
      'Impossibile caricare questi sottotitoli.';

  @override
  String get playerAudioNotPlayable =>
      'Impossibile riprodurre questa traccia audio.';

  @override
  String get playerReasonUndecodable =>
      'questo dispositivo non può riprodurre questo formato video';

  @override
  String get settingsDefaultPlayerNote =>
      'Un altro lettore deve essere già installato. Ciò che guardi lì non viene aggiunto alla cronologia.';

  @override
  String get settingsLinkQrCode => 'Codice QR di questo indirizzo';

  @override
  String get accountSubtitleServices => 'Servizi per sottotitoli';

  @override
  String get accountBuiltIn => 'Funziona senza account';

  @override
  String get accountOwnKey => 'La tua chiave API';

  @override
  String get accountKeySaved => 'Chiave API salvata';

  @override
  String get accountNotSet => 'Non configurato';

  @override
  String accountSignedInAs(String name) {
    return 'Accesso effettuato come $name';
  }

  @override
  String accountSetUp(String service) {
    return 'Configurazione di $service completata.';
  }

  @override
  String get accountKeyOptional => 'Chiave API (facoltativa)';

  @override
  String get accountKeyNeeded => 'Inserisci la tua chiave API.';

  @override
  String get accountBothOrNeither =>
      'Inserisci nome e password, oppure lascia vuoti entrambi.';

  @override
  String get accountShowPassword => 'Mostra password';

  @override
  String get accountCreate => 'Crea un account';

  @override
  String get accountGetKey => 'Ottieni la chiave';

  @override
  String get accountSubDlFetch =>
      'Oppure accedi per recuperare la chiave. La password non viene salvata.';

  @override
  String accountKeyUnknown(String service) {
    return '$service non riconosce questa chiave. Copiala di nuovo dal tuo account.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service non accetta questo nome o questa password.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Questo account $service non ha ancora una chiave. Creane una sul sito.';
  }

  @override
  String accountNoAnswer(String service) {
    return 'Impossibile raggiungere $service. Controlla la connessione.';
  }

  @override
  String accountPause(String service) {
    return '$service chiede una pausa. Riprova più tardi.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service chiede una pausa. Riprova tra $minutes minuti.',
      one: '$service chiede una pausa. Riprova tra un minuto.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service ha risposto con una pagina web invece che con i dati. Forse la tua rete o una verifica anti-bot blocca la richiesta. Prova un\'altra rete.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service ha risposto con una pagina web invece che con i dati. Forse la tua rete o una verifica anti-bot blocca la richiesta. Prova un\'altra rete o attiva DNS su HTTPS in Impostazioni › Rete.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service ha dato una risposta che SkyStream non capisce.';
  }

  @override
  String get accountUnprotected =>
      'L\'archivio protetto di questo computer non accetta le credenziali di SkyStream. Vengono conservate nel file delle impostazioni dell\'app, dove altri programmi possono leggerle.';

  @override
  String get settingsIntegrations => 'Integrazioni e metadati';

  @override
  String get settingsIntegrationsLine => 'Chiave TMDB, pulsanti Salta';

  @override
  String get settingsMetadata => 'Metadati';

  @override
  String get settingsSkipping => 'Pulsanti Salta';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Trova introduzione e titoli di coda degli anime · Beta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Trova l\'introduzione delle serie · Beta';

  @override
  String get accountTmdbKey => 'Chiave API TMDB';

  @override
  String get accountTmdbNuvio => 'Si usa la chiave di Nuvio';

  @override
  String get accountTmdbMissing =>
      'Non impostata. Serve per Esplora e per le locandine.';

  @override
  String get accountTmdbHelp =>
      'Film e serie in Esplora, locandine e descrizioni vengono da TMDB. Una chiave tua è gratuita.';

  @override
  String get accountTmdbLongToken =>
      'Questo è il token di accesso lungo di TMDB. Copia invece la chiave API, più corta.';

  @override
  String get accountTmdbEnter => 'Inserisci chiave';

  @override
  String get accountNuvioTmdbKey => 'Rimuovi la chiave TMDB di Nuvio';

  @override
  String get accountNuvioTmdbKeyLine =>
      'Salvata in precedenza per i plugin Nuvio';

  @override
  String get accountNuvioTmdbRemove => 'Rimuovere la chiave TMDB di Nuvio?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'I plugin Nuvio useranno poi la stessa chiave del resto dell\'app.';

  @override
  String accountSignInEnded(String service) {
    return 'Il tuo accesso a $service è scaduto.';
  }

  @override
  String get accountSignInAgain => 'Accedi di nuovo in Impostazioni › Account.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Tracciamento visioni';

  @override
  String get accountSectionLine => 'Sottotitoli, tracciamento, Debrid e altro';

  @override
  String get accountConnected => 'Collegato';

  @override
  String get accountNotConnected => 'Non collegato';

  @override
  String get accountEnded => 'Accesso scaduto. Accedi di nuovo.';

  @override
  String get accountStuck =>
      'SkyStream non riesce a leggere le credenziali salvate. Riprova o accedi di nuovo.';

  @override
  String get accountStuckKeyring =>
      'SkyStream non riesce a leggere le credenziali salvate. Sblocca il portachiavi o accedi di nuovo.';

  @override
  String accountConnect(String service) {
    return 'Collega $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Apri la pagina di $service e autorizza SkyStream. Il codice è già inserito.';
  }

  @override
  String get accountCodeHelpScan =>
      'Oppure scansiona il codice QR con il telefono.';

  @override
  String get accountCodeHelpTv =>
      'Scansiona il codice QR con il telefono, oppure vai all\'indirizzo da un altro dispositivo e scrivi il codice. Poi autorizza SkyStream.';

  @override
  String accountCodeOpen(String site) {
    return 'Apri $site';
  }

  @override
  String get accountCodeCopy => 'Copia codice';

  @override
  String get accountCodeAsking => 'Recupero di un codice…';

  @override
  String accountCodeWaiting(String service) {
    return 'In attesa di $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return 'Impossibile raggiungere $service. Nuovo tentativo…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Non si è aperto nessun browser. Vai su $address da un altro dispositivo e scrivi il codice.';
  }

  @override
  String get accountCodeExpired => 'Il codice è scaduto.';

  @override
  String get accountCodeNew => 'Richiedi un nuovo codice';

  @override
  String accountDeclined(String service) {
    return 'Hai negato l\'accesso su $service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service ha concesso solo la lettura, quindi non è stato possibile inviare nulla. Autorizza SkyStream anche a scrivere.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service non accetta questa versione di SkyStream. Un aggiornamento potrebbe aiutare.';
  }

  @override
  String get accountNotKept =>
      'Questo dispositivo non ha potuto salvare le credenziali, quindi l\'account non è collegato.';

  @override
  String get accountNoOwnBrowser =>
      'Il browser interno di SkyStream non si avvia.';

  @override
  String get accountNoOwnBrowserWindows =>
      'Il browser interno di SkyStream non si avvia. Su Windows 10 richiede WebView2 Runtime di Microsoft.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Collegamento a $service non riuscito';
  }

  @override
  String accountIsConnected(String service) {
    return 'Collegamento a $service riuscito.';
  }

  @override
  String get accountDisconnect => 'Scollega';

  @override
  String accountDisconnectAsk(String service) {
    return 'Scollegare $service?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'Ciò che hai guardato resta su $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count visioni non sono state ancora inviate e andranno perse.',
      one: 'Una visione non è stata ancora inviata e andrà persa.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Il tuo accesso a $service è scaduto';
  }

  @override
  String accountStuckTitle(String service) {
    return 'Impossibile leggere le credenziali di $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'Accedi di nuovo per continuare a sincronizzare ciò che guardi. Se scolleghi il servizio, ciò che hai guardato resta su $service.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count visioni non sono state ancora inviate. Se scolleghi il servizio, andranno perse.',
      one: 'Una visione non è stata ancora inviata. Se scolleghi il servizio, andrà persa.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Accedi di nuovo';

  @override
  String get playerTooHeavy =>
      'Questo video è troppo pesante per questo dispositivo.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Questo video è troppo pesante per questo dispositivo. Più leggero: $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'la connessione non è sicura, controlla data e ora del dispositivo';

  @override
  String get playerReasonLinkGone => 'il link non funziona più';

  @override
  String get playerPanelSourceSoftware => 'Decodifica software';

  @override
  String get playerPanelSourceChecked => 'Verifica anti-bot superata';

  @override
  String get playerPanelAudioUnread => 'Impossibile leggere le tracce audio';

  @override
  String get playerPanelAudioDelayKept => 'Memorizzato per questo titolo';

  @override
  String get playerPanelTrackForced => 'Forzati';

  @override
  String get playerPanelTrackSdh => 'SDH';

  @override
  String get playerPanelTrackCommentary => 'Commento';

  @override
  String get playerPanelSubtitleFailed => 'Caricamento non riuscito · Riprova';

  @override
  String get playerPanelSubtitleUnread => 'Impossibile leggere i sottotitoli';

  @override
  String get playerPanelSubtitleNoEpisode => 'Questo episodio non è nel file';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Questo dispositivo non ha un\'app per scegliere i file';

  @override
  String get playerPanelSubtitleSecond => 'Secondo sottotitolo';

  @override
  String get playerSearchAllLanguages => 'Tutte le lingue';

  @override
  String get playerStyleStyled => 'Sottotitoli con stile proprio';

  @override
  String get playerStyleAsMade => 'Stile originale';

  @override
  String get playerStyleMine => 'Il mio stile';

  @override
  String get playerStatsEngine => 'Motore';

  @override
  String get playerStatsPicture => 'Immagine';

  @override
  String get playerStatsVideo => 'Video';

  @override
  String get playerStatsHardware => 'hardware';

  @override
  String get playerStatsSoftware => 'software';

  @override
  String get playerStatsBuffer => 'Buffer';

  @override
  String get playerStatsDropped => 'Fotogrammi persi';

  @override
  String get playerStatsRow => 'Statistiche di riproduzione';

  @override
  String get playerStatsRowLine =>
      'Mostra decoder, bitrate, buffer e fotogrammi persi sopra il film';

  @override
  String get playerSeekPicturesRow => 'Anteprime sulla barra di avanzamento';

  @override
  String get playerSubtitleLanguageAuto =>
      'La lingua dell\'app, o l\'inglese se non è disponibile';

  @override
  String playerStartupTrying(String source) {
    return 'Tentativo con $source';
  }

  @override
  String get playerStartupChecking => 'Controllo delle fonti…';

  @override
  String get playerStartupHeld => 'Scegli una fonte';

  @override
  String get playerStartupChooseFile => 'Scegli un file';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count file',
      one: '$count file',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Riprova';

  @override
  String get playerStartupElsewhere => 'Altro lettore';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Apri con $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player non può inviare $headers, che questa fonte potrebbe richiedere.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player parte dall\'inizio.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player non è su questo dispositivo.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player non ha aperto il link.';
  }

  @override
  String get nuvioSearchForStreams => 'Cerca fonti';

  @override
  String get stremioSearchAddons => 'Cerca negli add-on';

  @override
  String sourcesDebridSending(String service) {
    return 'Invio del magnet a $service…';
  }

  @override
  String get sourcesDebridReading => 'Lettura del contenuto del torrent…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service: preparazione…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service: download $percent%';
  }

  @override
  String get sourcesDebridUnlocking => 'Sblocco del link diretto…';

  @override
  String get titleForgetFailed =>
      'Impossibile rimuovere questo titolo dalla cronologia';

  @override
  String get titleStillLoading =>
      'Caricamento ancora in corso. Ci vuole più del solito.';

  @override
  String get titleOpening => 'Apertura…';

  @override
  String get titleBookmarked => 'Nei segnalibri';

  @override
  String get titleNameCopied => 'Copiato negli appunti';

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
    return '$hours h $minutes min';
  }

  @override
  String titleEpisodeOfSeason(int number, int season) {
    return 'Episodio $number della stagione $season';
  }

  @override
  String get titleNextEpisode => 'Prossimo episodio';

  @override
  String titleAirsIn(String episode) {
    return '$episode va in onda tra';
  }

  @override
  String get titleAiringNow => 'In onda ora';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days giorni',
      one: '$days giorno',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours h';
  }

  @override
  String get titleSortAscending => 'Ordina episodi, crescente';

  @override
  String get titleSortDescending => 'Ordina episodi, decrescente';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Episodi da $from a $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, cambia intervallo';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label speciale $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'Speciale $episode';
  }

  @override
  String get titleMarkWatched => 'Segna come visto';

  @override
  String get titleMarkUnwatched => 'Segna come non visto';

  @override
  String get titleMarkUpTo => 'Segna questo e i precedenti come visti';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString episodi segnati come visti',
      one: '$countString episodio segnato come visto',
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
      other: '$countString episodi segnati come non visti',
      one: '$countString episodio segnato come non visto',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Annulla: $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. Il pulsante Annulla è sopra gli episodi.';
  }

  @override
  String get titleMarksUndone => 'Modifica annullata';

  @override
  String get titleUndoFailed => 'Impossibile annullare. Riprova.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Impossibile caricare $season. Nessun episodio è stato segnato.';
  }

  @override
  String get titleMarksNotSaved =>
      'Impossibile salvare. Nessun episodio è stato segnato.';

  @override
  String titleLoadingSeason(String season) {
    return 'Caricamento di $season…';
  }

  @override
  String get titleSelectEpisodes => 'Seleziona episodi';

  @override
  String get titleSelectThis => 'Seleziona';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString selezionati',
      one: '$countString selezionato',
    );
    return '$_temp0';
  }

  @override
  String get titleSelectAll => 'Seleziona tutto';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Tutti ($countString)';
  }

  @override
  String get titleSelectSeasons => 'Tutte le stagioni';

  @override
  String get titleStopSelecting => 'Termina selezione';

  @override
  String get titleUnwatched => 'Non visto';

  @override
  String titleSelectNoSeason(String season) {
    return 'Impossibile caricare $season. Non è stato selezionato altro.';
  }

  @override
  String get titleFiller => 'Filler';

  @override
  String get titleRecap => 'Riepilogo';

  @override
  String get titleSkipFiller => 'Salta episodi filler';

  @override
  String get titleSkipFillerLine => 'Filler e riepiloghi';

  @override
  String get titleCast => 'Cast';

  @override
  String titleCastVoice(String name) {
    return 'Voce: $name';
  }

  @override
  String get titleTrailers => 'Trailer ed extra';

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
      other: '$asked provider',
      one: '$asked provider',
    );
    return '$having su $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ricerca fatta in $count provider',
      one: 'Ricerca fatta in $count provider',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count provider non hanno risposto',
      one: '$count provider non ha risposto',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Ricerca nei tuoi provider';

  @override
  String get titleMoreLikeThis => 'Titoli simili';

  @override
  String get nuvioChooseEpisode => 'Scegli un episodio';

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
    return 'Cerca negli add-on: S$season E$episode';
  }

  @override
  String stremioAddonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count add-on',
      one: '$count add-on',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountNotSaved(int count, int others) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fonti',
      one: '$count fonte',
    );
    String _temp1 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other: '$others non salvabili',
      one: '$others non salvabile',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String get titleTorrentsStay =>
      'Su questo dispositivo i torrent si aprono nel lettore integrato.';

  @override
  String titleTorrentRefused(String player) {
    return 'Il sistema non ha permesso a SkyStream di restare attivo dietro $player, quindi si è aperto il lettore integrato.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'Questo torrent contiene più video e $player non può chiedere quale aprire, quindi si è aperto il lettore integrato.';
  }

  @override
  String get sourcesByHand => 'Cerca manualmente';

  @override
  String get sourcesByHandHelp =>
      'Scrivi un titolo o un ID TMDB. La nuova ricerca riguarda solo gli scraper Nuvio.';

  @override
  String get sourcesByHandField => 'Titolo o ID TMDB';

  @override
  String get sourcesByHandNeedsKey =>
      'Senza una chiave TMDB funziona solo un ID, per esempio tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'Un ID IMDb richiede una chiave TMDB. Un ID TMDB funziona anche senza.';

  @override
  String get sourcesByHandIsFilm =>
      'Questo indirizzo è di un film, ma questa è una serie.';

  @override
  String get sourcesByHandIsSeries =>
      'Questo indirizzo è di una serie, ma questo è un film.';

  @override
  String get sourcesByHandFailed =>
      'TMDB non ha risposto. Un ID funziona lo stesso.';

  @override
  String sourcesByHandId(String id) {
    return 'ID TMDB $id';
  }

  @override
  String get sourcesByHandReset => 'Ripristina';

  @override
  String sourcesSearchingFor(String title) {
    return 'Ricerca: $title';
  }

  @override
  String get titleFindStreams => 'Vai alle fonti';

  @override
  String get titleDirectLinks => 'Altre fonti';

  @override
  String get titleDirectFromScrapers =>
      'Fonti trovate con l\'ID TMDB, prima le migliori.';

  @override
  String get titleDirectFromAddons => 'Dai tuoi add-on, prima le migliori.';

  @override
  String get titleDirectFromBoth =>
      'Dai tuoi add-on e scraper, prima le migliori.';

  @override
  String get titleStreamsFromAddons => 'Fonti dai tuoi add-on attivi';

  @override
  String get titleNoAddonHasIt =>
      'Nessuno dei tuoi add-on ha fonti per questo titolo.';

  @override
  String get titleNoDirectNotLinked =>
      'Questo anime non è collegato a TMDB, quindi non si possono trovare altre fonti.';

  @override
  String get titleNoDirectNeedsKey =>
      'L\'app non ha una chiave TMDB, quindi non si possono trovare altre fonti.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB ha rifiutato la chiave, quindi non si possono trovare altre fonti.';

  @override
  String get titleNoDirectUnreachable =>
      'TMDB non è raggiungibile, quindi non si possono trovare altre fonti.';

  @override
  String get titleDetailRelease => 'Anno d\'uscita';

  @override
  String get titleDetailAwards => 'Premi';

  @override
  String get titleDetailAddon => 'Add-on';

  @override
  String get titleDetailImdbId => 'ID IMDb';

  @override
  String get titleStatusRumored => 'Indiscrezioni';

  @override
  String get titleStatusPlanned => 'In programma';

  @override
  String get titleStatusInProduction => 'In produzione';

  @override
  String get titleStatusPostProduction => 'Post-produzione';

  @override
  String get titleStatusReleased => 'Uscito';

  @override
  String get titleStatusReturning => 'Serie in corso';

  @override
  String get titleStatusEnded => 'Concluso';

  @override
  String get titleStatusPilot => 'Episodio pilota';

  @override
  String get titleStatusNotReleased => 'Non ancora uscito';

  @override
  String get titleStatusOnHiatus => 'In pausa';

  @override
  String titleCreditDirector(String names) {
    return 'Regia: $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Ideazione: $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Sceneggiatura: $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names e altri $count',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'Download in coda';

  @override
  String get downloadIsStarting => 'Download in avvio';

  @override
  String downloadIsRunning(String percent) {
    return 'Download in corso: $percent';
  }

  @override
  String get downloadIsPaused => 'Download in pausa';

  @override
  String get downloadIsWaiting => 'Download in attesa';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString per cento';
  }

  @override
  String get titleDetailWriter => 'Sceneggiatura';

  @override
  String get titleProduction => 'Produzione';

  @override
  String titleTagline(String tagline) {
    return '“$tagline”';
  }

  @override
  String get titleSelectSource => 'Seleziona fonte';

  @override
  String get titleDownloadChecking => 'Controllo…';

  @override
  String get titleDownloadSizeUnknown => 'Dimensione sconosciuta';

  @override
  String get titleDownloadToUsual => 'Verrà salvato nella cartella Download';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Verrà salvato in $folder';
  }

  @override
  String get titleDownloadToApp => 'Verrà salvato tra i file di SkyStream';

  @override
  String get titleDownloadNone => 'Nessuna di queste fonti si può salvare.';

  @override
  String get titleDownloadBegun => 'Download avviato';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Poi altri $countString episodi, ognuno da una fonte come questa',
      one: 'Poi $countString altro episodio, da una fonte come questa',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Primo di $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString episodi in download',
      one: '$countString episodio in download',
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

    return 'Episodi aggiunti ai download: solo $countString su $totalString.';
  }

  @override
  String get titleDownloadOpenSettings => 'Impostazioni di sistema';

  @override
  String get titleNoEpisodesNotLinked =>
      'Questo anime non è collegato a TMDB, quindi non si possono elencare gli episodi.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'L\'app non ha una chiave TMDB, quindi non si possono elencare gli episodi.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB ha rifiutato la chiave, quindi non si possono elencare gli episodi.';

  @override
  String get titleNoEpisodesUnreachable =>
      'TMDB non è raggiungibile, quindi non si possono elencare gli episodi.';

  @override
  String get titleCopyOutOfReach =>
      'La copia scaricata non è raggiungibile. La scheda o l\'unità è collegata?';

  @override
  String get titleSelectEpisode => 'Seleziona episodio';

  @override
  String get playerReasonLinkNotRenewed =>
      'il link è scaduto e non è stato possibile rinnovarlo';

  @override
  String get extFilesMissing => 'Mancano i file';

  @override
  String get extFaultEmpty => 'Inserisci un indirizzo o un codice';

  @override
  String get extFaultEmptyAddress => 'Inserisci un indirizzo';

  @override
  String get extFaultBadAddress => 'Non è né un indirizzo web né un codice';

  @override
  String get extFaultNoAddress => 'Non è un indirizzo web';

  @override
  String get extFaultUnknownCode =>
      'Nessun repository ha questo codice. Controlla come è scritto.';

  @override
  String get extFaultCodeServiceBusy =>
      'Il servizio che gestisce i codici è occupato. Riprova tra un minuto o inserisci direttamente l\'indirizzo del repository.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Questo indirizzo apre una pagina web. L\'indirizzo di un add-on porta a un file, spesso manifest.json.',
      'other': 'Questo indirizzo apre una pagina web. L\'indirizzo di un repository porta a un file, che spesso termina in .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'A questo indirizzo c\'è un file, ma non è un add-on',
      'other': 'A questo indirizzo c\'è un file, ma non è un repository',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Il file è danneggiato e non si può leggere. Solo chi lo gestisce può ripararlo.';

  @override
  String get extFaultChangedKind =>
      'Questo indirizzo ora contiene qualcosa di diverso. Rimuovilo, poi aggiungilo di nuovo.';

  @override
  String get extFollowAgain =>
      'Questo indirizzo ora contiene un solo repository, non un elenco. Smetti di seguirlo, poi aggiungilo di nuovo.';

  @override
  String get extFaultEmptyList => 'Non elenca nulla da installare';

  @override
  String extFaultTooMany(String count) {
    return 'L\'elenco è più lungo di quanto l\'app possa leggere (massimo $count)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Impossibile trovare $host. Controlla la connessione e l\'indirizzo.',
      'other': 'Impossibile trovare questo indirizzo. Controlla l\'indirizzo e la connessione.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Impossibile connettersi a $host. Controlla la connessione o riprova più tardi.',
      'other': 'Impossibile connettersi. Controlla la connessione o riprova più tardi.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host impiega troppo tempo a rispondere. Riprova più tardi.',
      'other': 'La risposta richiede troppo tempo. Riprova più tardi.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'La connessione a $host non è sicura. Controlla data e ora del dispositivo.',
      'other':
          'La connessione non è sicura. Controlla data e ora del dispositivo.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Se GitHub è bloccato dove ti trovi, attiva Proxy GitHub.';
  }

  @override
  String get extFaultNotFound => 'A questo indirizzo non c\'è nulla';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host rifiuta di rispondere a questa app',
      'other': 'Il sito rifiuta di rispondere a questa app',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host chiede una pausa. Riprova tra qualche minuto.',
      'other': 'Il sito chiede una pausa. Riprova tra qualche minuto.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          '$host ha un problema al momento (errore $number). Riprova più tardi.',
      'other':
          'Il server ha un problema al momento (errore $number). Riprova più tardi.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'Troppo grande da caricare (massimo $size)';
  }

  @override
  String get extFaultNoRoom =>
      'Nel complesso i tuoi repository sono troppo grandi. Prima rimuovine uno.';

  @override
  String get extFaultBadDownload => 'Il file scaricato è danneggiato';

  @override
  String get extFaultWrongPlugin =>
      'Il file scaricato è un\'estensione diversa da quella elencata, quindi non è stata installata';

  @override
  String get extFaultNameClash =>
      'Un\'estensione installata usa lo stesso nome di cartella';

  @override
  String get extFaultReservedName =>
      'Il nome è riservato a questa app, quindi l\'installazione non è possibile';

  @override
  String get extFaultNoSpace => 'Spazio esaurito su questo dispositivo';

  @override
  String get extFaultMemory =>
      'Richiede più memoria RAM di quanta questo dispositivo possa dare';

  @override
  String get extFaultHung =>
      'Ha smesso di rispondere due volte. Nuovo tentativo al prossimo avvio dell\'app.';

  @override
  String get extFaultLoadFailed => 'Impossibile caricare l\'estensione';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Impossibile caricare l\'estensione: $words';
  }

  @override
  String get playerPipRowOn =>
      'Quando esci dall\'app, il video continua in una piccola finestra';

  @override
  String get playerPictureInPicture => 'Picture in picture';

  @override
  String get playerInPictureInPicture => 'Il video è in Picture in picture';

  @override
  String get playerBringPictureBack => 'Riporta qui il video';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'Ancora $time su $length';
  }

  @override
  String get playerShowTimeLeft => 'Mostra il tempo rimanente';

  @override
  String get playerShowTimePlayed => 'Mostra il tempo trascorso';

  @override
  String get playerAutoplayNextTitle => 'Riproduci il prossimo episodio';

  @override
  String get playerAutoplayNextOn =>
      'Quando un episodio finisce, il prossimo parte da solo';

  @override
  String get playerAutoplayNextOff =>
      'Il prossimo episodio viene proposto, ma non parte da solo';

  @override
  String get settingsSkipFillerLine =>
      'Filler e riepiloghi degli anime vengono saltati';

  @override
  String get playerBufferLength => 'Durata del buffer';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'Fino a $minutes min';
  }

  @override
  String get playerBufferLengthNote =>
      'Un buffer più lungo aiuta quando la connessione va e viene. Il limite è la memoria RAM: migliore è l\'immagine, meno minuti ci stanno.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'Fino a $minutes min, video HLS fino a 2 min';
  }

  @override
  String get playerDecoder => 'Decoder';

  @override
  String get playerDecoderAutoLine => 'Quello più adatto a questo dispositivo';

  @override
  String get playerDecoderDeviceFirst => 'Prima il dispositivo';

  @override
  String get playerDecoderDeviceFirstLine =>
      'L\'app decodifica ciò che il dispositivo non può';

  @override
  String get playerDecoderAppFirst => 'Prima l\'app';

  @override
  String get playerDecoderAppFirstLine =>
      'Da provare se l\'immagine è rovinata. Consuma di più';

  @override
  String get playerDecoderDeviceOnly => 'Solo il dispositivo';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'Ciò che il dispositivo non può decodificare non viene riprodotto';

  @override
  String get playerDecoderAppSound =>
      'Immagine dal dispositivo, audio dall\'app';

  @override
  String get playerDecoderAppSoundLine =>
      'Da provare se l\'audio manca o va a scatti';

  @override
  String get playerDecoderDeviceSound =>
      'Immagine dal dispositivo, audio prima dal dispositivo';

  @override
  String get playerDecoderDeviceSoundLine =>
      'L\'app decodifica solo l\'audio che il dispositivo non può';

  @override
  String get playerDecoderSwitchOn =>
      'La scheda grafica decodifica i video, così si consuma meno';

  @override
  String get playerDecoderSwitchOff =>
      'Il processore decodifica i video. Può aiutare se l\'immagine è rovinata';

  @override
  String get playerNightMode => 'Modalità notte';

  @override
  String get playerNightModeLine =>
      'Rende più forti le voci basse e attenua le scene rumorose';

  @override
  String get playerNightModeNotHls =>
      'Rende più forti le voci basse e attenua le scene rumorose, ma non nei video HLS';

  @override
  String get playerPassthrough => 'Passthrough audio';

  @override
  String get playerPassthroughAutoLine =>
      'L\'audio originale, come Dolby, passa alla TV o al ricevitore, se lo supporta';

  @override
  String get playerPassthroughOffLine =>
      'Questo dispositivo decodifica l\'audio. Da provare se non senti nulla';

  @override
  String get playerPassthroughNightMode =>
      'Non si usa con la modalità notte attiva';

  @override
  String get playerPassthroughAppSound =>
      'Non si usa quando è l\'app a decodificare l\'audio';

  @override
  String get playerAdvanced => 'Avanzate';

  @override
  String get playerToneMapping => 'Mappatura dei toni';

  @override
  String get playerToneMappingNote =>
      'Come appare un video HDR su uno schermo senza HDR. Prova un\'altra opzione se i film sono troppo scuri o troppo sbiaditi.';

  @override
  String get playerDeinterlace => 'Deinterlacciamento';

  @override
  String get playerDeinterlaceNote =>
      'Elimina le righe sottili che si vedono nelle registrazioni TV quando qualcosa si muove.';

  @override
  String get playerBackgroundAudio => 'Continua la riproduzione in background';

  @override
  String get playerBackgroundAudioLine =>
      'Senti il video anche se apri un\'altra app o spegni lo schermo';

  @override
  String get settingsCrashNotice => 'SkyStream si è chiuso da solo.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Salva rapporto: $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Condividi rapporto';

  @override
  String get settingsCrashNoticeSave => 'Salva rapporto…';

  @override
  String get settingsResetAlso =>
      'Restano i download e le credenziali per tracciamento visioni e debrid. Gli account per i sottotitoli e le tue chiavi API vengono rimossi dall\'app.';

  @override
  String get settingsResetConfirm => 'Ripristina';

  @override
  String get settingsResetClearing => 'Cancellazione…';

  @override
  String get settingsResetDone =>
      'Impostazioni, segnalibri e cronologia sono stati cancellati.';

  @override
  String get settingsResetRefused =>
      'Ripristino non riuscito. Non è cambiato nulla.';

  @override
  String get settingsResetNeedsRoom =>
      'Potrebbe servire un po\' di spazio libero.';

  @override
  String get settingsResetPartly => 'Non è stato possibile cancellare tutto.';

  @override
  String get settingsResetAgain =>
      'Riavvia SkyStream e riprova. Potrebbe servire un po\' di spazio libero.';

  @override
  String get settingsFactoryStays =>
      'I download completati restano su questo dispositivo, ma SkyStream non li elenca più. Alla fine SkyStream si chiude. Riaprilo per ricominciare da zero.';

  @override
  String get settingsFactorySure => 'Capisco che l\'azione è irreversibile';

  @override
  String get settingsFactoryStopped =>
      'L\'azzeramento si è interrotto. I download non completati potrebbero essere andati persi, tutto il resto è come prima. Libera un po\' di spazio e riprova.';

  @override
  String get settingsFactoryDownloads =>
      'Impossibile eliminare i download non completati.';

  @override
  String get settingsFactoryDownloadsOff =>
      'I download torneranno a funzionare dopo il riavvio di SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'Impossibile eliminare le tue credenziali: l\'archivio delle password del sistema è bloccato o non risponde.';

  @override
  String get settingsFactoryRest => 'Elimina il resto';

  @override
  String get settingsFactoryRefused =>
      'Android non ha permesso a SkyStream di eliminare i suoi dati. Puoi farlo nella pagina dell\'app in Android: Spazio di archiviazione, poi Cancella dati.';

  @override
  String get settingsFactoryOpenSettings => 'Impostazioni Android';

  @override
  String get settingsFactoryDone =>
      'Fatto. Riapri SkyStream per ricominciare da zero.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream non ha ancora potuto eliminare tutto. Forse un\'altra app ha un file aperto.';

  @override
  String get settingsResetOnly => 'Ripristina impostazioni';

  @override
  String get settingsResetOnlyLine =>
      'Le impostazioni tornano ai valori predefiniti e le credenziali salvate insieme a loro vengono rimosse. Tutto il resto rimane.';

  @override
  String get settingsSearch => 'Cerca nelle impostazioni';

  @override
  String get settingsLogs => 'Registri';

  @override
  String get settingsLogsNote =>
      'Ciò che l\'app ha fatto di recente, a partire dal più nuovo. Un rapporto contiene anche questo, con gli ultimi arresti anomali e il tipo di dispositivo. Può contenere titoli, siti e nomi di cartelle; password e chiavi vengono tolte.';

  @override
  String get settingsLogsEmpty => 'Il registro è ancora vuoto.';

  @override
  String get settingsReportSaveAs => 'Salva…';

  @override
  String get settingsReportSave => 'Salva rapporto';

  @override
  String get settingsReportSaveLine =>
      'Come file di testo in Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Salvato come $file';
  }

  @override
  String get settingsReportFailed => 'Impossibile scrivere il rapporto.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream non può scrivere file qui. Consentilo nelle impostazioni del dispositivo.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count licenze',
      one: '$count licenza',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Realizzato con Flutter';

  @override
  String get settingsLicencesUnread => 'Impossibile leggere le licenze.';

  @override
  String get settingsStorage => 'Archiviazione e ripristino';

  @override
  String get settingsCacheNotCleared =>
      'Non è stato possibile svuotare tutta la cache.';

  @override
  String updateYouHave(String version) {
    return 'Hai la versione $version';
  }

  @override
  String get updateWhatsNew => 'Novità';

  @override
  String get updateHide => 'Nascondi';

  @override
  String get updateHideLine =>
      'Indietro nasconde questa finestra. Il download continua.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version è pronto da installare.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Installalo da $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream non è ancora autorizzato a installare app. Consentilo, poi riprova.';

  @override
  String get updateNotOpened =>
      'Il programma di installazione non si è aperto. Riprova.';

  @override
  String get updateGone =>
      'Il file scaricato non c\'è più. Scaricalo di nuovo.';

  @override
  String get updateStopped => 'Il download si è interrotto. Riprova.';

  @override
  String get updateNoNetwork =>
      'Impossibile scaricare l\'aggiornamento: nessuna rete.';

  @override
  String get updateDamaged => 'Il file è arrivato danneggiato. Riprova.';

  @override
  String updateNoRoom(String size) {
    return 'Spazio insufficiente: l\'aggiornamento richiede $size.';
  }

  @override
  String get updateNoFile =>
      'Questa versione non ha un file per il tuo dispositivo.';

  @override
  String get updateOpenPage => 'Apri la pagina';

  @override
  String updateUpToDate(String when) {
    return 'App aggiornata · controllo: $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version è disponibile';
  }

  @override
  String updateComing(String percent) {
    return 'Download in corso · $percent';
  }

  @override
  String get updateReadyLine => 'Pronto da installare';

  @override
  String get updateChecking => 'Controllo…';

  @override
  String get updateNeverChecked => 'Nessun controllo finora';

  @override
  String get updateCheckNoNetwork => 'Controllo non riuscito: nessuna rete';

  @override
  String get updateCheckNoAnswer =>
      'Controllo non riuscito: GitHub non ha risposto';

  @override
  String get updateCheckTooMany =>
      'Controllo non riuscito: troppe richieste. Riprova più tardi.';

  @override
  String get updateCheckUnread =>
      'Controllo non riuscito: risposta di GitHub illeggibile';

  @override
  String get providersAllOff => 'I tuoi provider sono disattivati';

  @override
  String get providersAllOffBody => 'Attivane uno in Estensioni.';

  @override
  String get playerKeepRunningChannel => 'Torrent in un altro lettore';

  @override
  String get playerKeepRunningTitle => 'SkyStream resta attivo';

  @override
  String get playerKeepRunningText =>
      'L\'altro lettore riceve il video da qui. “Interrompi” lo ferma anche lì.';

  @override
  String get playerKeepRunningStop => 'Interrompi';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Questo è un add-on $system. Aggiungilo in $page.',
      'other': 'Questo è un repository $system. Aggiungilo in $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Controllo…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Repository $done di $total: controllo…',
      one: 'Controllo di $total repository…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aggiornamento di $count provider…',
      one: 'Aggiornamento di $count provider…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Offline · i provider funzionano';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count richiedono attenzione',
      one: '$count richiede attenzione',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Impossibile controllare $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Impossibile controllare $count repository',
      one: 'Impossibile controllare $count repository',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count aggiornamenti fatti',
      one: '$count aggiornamento fatto',
    );
    return '$_temp0';
  }

  @override
  String get extHubUpToDate => 'Tutto aggiornato';

  @override
  String get extHubAutomatic => 'Aggiornamento automatico';

  @override
  String get extNotChecked => 'Nessun controllo finora';

  @override
  String extChecked(String when) {
    return 'controllo: $when';
  }

  @override
  String get extAgoNow => 'un attimo fa';

  @override
  String extAgoMinutes(int count) {
    return '$count min fa';
  }

  @override
  String extAgoHours(int count) {
    return '$count h fa';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count giorni fa',
      one: '$count giorno fa',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Installazione…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Aggiornamento a $version…';
  }

  @override
  String get extRowUpdating => 'Aggiornamento…';

  @override
  String get extRowRemoving => 'Rimozione…';

  @override
  String get extRowLoading => 'Caricamento…';

  @override
  String get extRowInstallFailed => 'Installazione non riuscita';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Aggiornamento a $version non riuscito';
  }

  @override
  String get extRowUpdateFailed => 'Aggiornamento non riuscito';

  @override
  String get extRowRemoveFailed => 'Rimozione non riuscita';

  @override
  String extRowUpdatedTo(String version) {
    return 'Aggiornamento a $version completato';
  }

  @override
  String get extRowUpdated => 'Aggiornamento completato';

  @override
  String get extRowRemoved => 'Rimozione completata';

  @override
  String extRowNewer(String version) {
    return 'Versione $version disponibile';
  }

  @override
  String extCheckRunning(String host) {
    return 'Verifica su $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'Impossibile raggiungere $host';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host blocca questa app';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host porta a un altro sito';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host chiede ancora la verifica';
  }

  @override
  String get extCheckOutdated =>
      'Serve una versione più recente di Android System WebView';

  @override
  String extCheckRefused(String host) {
    return '$host rifiuta ancora questa app';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host continua a chiedere una verifica';
  }

  @override
  String get extInstallCopy => 'Installa questa copia';

  @override
  String extInstallNamed(String name) {
    return 'Installa $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Installa questa copia di $name';
  }

  @override
  String get extNotInAnyRepository => 'In nessun repository';

  @override
  String get extBadgeDown => 'Fuori uso';

  @override
  String get extBadgeSlow => 'Lento';

  @override
  String get extBadgeBeta => 'Beta';

  @override
  String get extBadgeNew => 'Novità';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString provider',
      one: '$countString provider',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString nell\'app';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString novità';
  }

  @override
  String get extRepoEmpty => 'Non elenca nulla';

  @override
  String get extRepoFailed => 'Caricamento non riuscito';

  @override
  String extRepoFrom(String name) {
    return 'Da $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Segue $countString repository',
      one: 'Segue $countString repository',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'Nei repository';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Cerca in $countString provider',
      one: 'Cerca in $countString provider',
      zero: 'Cerca provider',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Nessun provider corrisponde a “$query”';
  }

  @override
  String get extNothingInstalled =>
      'Ancora niente di installato. Apri un repository qui sotto per installare dei provider.';

  @override
  String get extFirstRunTitle =>
      'Aggiungi un repository per avere dei provider';

  @override
  String get extFirstRunBody =>
      'I repository elencano i provider che puoi installare. Incolla un indirizzo o scrivi un codice.';

  @override
  String get extAddRepository => 'Aggiungi repository';

  @override
  String get refreshRepository => 'Ricarica';

  @override
  String extensionSystemOff(String system) {
    return 'Estensioni $system disattivate';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Impostazioni · versione $version';
  }

  @override
  String get extFormProviders => 'Provider';

  @override
  String get extFormNoneOn => 'Nessuno dei suoi provider è attivo';

  @override
  String get extFormAddress => 'Indirizzo del sito';

  @override
  String get extFormAddressOwn => 'Quello dell\'estensione';

  @override
  String get extFormAddressOther => 'Altro indirizzo…';

  @override
  String get extFormNothing => 'Qui non c\'è nulla da impostare.';

  @override
  String get extFormSwitchOn =>
      'Attiva l\'estensione per vedere tutte le impostazioni.';

  @override
  String get extFormNotRunning =>
      'Al momento l\'estensione non è in esecuzione';

  @override
  String get extFormReading => 'Lettura delle impostazioni…';

  @override
  String extFormMissing(String reason) {
    return 'Alcune impostazioni potrebbero mancare: $reason';
  }

  @override
  String get extFormDiscardTitle => 'Scartare le modifiche?';

  @override
  String get extFormDiscard => 'Scarta';

  @override
  String get extFormKeepEditing => 'Continua a modificare';

  @override
  String get extFormNotSaved =>
      'Impossibile salvare. Le modifiche sono ancora qui. Riprova.';

  @override
  String get extFormNoRoom =>
      'Impossibile salvare: spazio esaurito su questo dispositivo. Le modifiche sono ancora qui. Libera un po\' di spazio, poi salva di nuovo.';

  @override
  String get extFormSaved => 'Impostazioni salvate';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$off provider su $all sono disattivati',
      one: '$off provider su $all è disattivato',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'Verrà installata la versione $version da $repoName al posto della copia che hai, e da quel momento gli aggiornamenti arriveranno solo da $repoName.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Ciò che hai impostato in questa estensione, password comprese, resta con la copia che hai ora e lo ritrovi se torni a quella. La nuova copia parte da zero. Installala solo se ti fidi di $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Continua da $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Continua da $time, dove hai interrotto su un altro dispositivo';
  }

  @override
  String extInstallFrom(String name) {
    return 'Installa da $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Aggiornamenti da';

  @override
  String get extDetailAlsoIn => 'Anche in';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version ($newer disponibile)';
  }

  @override
  String get extDetailAuthors => 'Autori';

  @override
  String get extDetailLanguages => 'Lingue';

  @override
  String get extDetailTypes => 'Tipi';

  @override
  String get extDetailSize => 'Dimensione';

  @override
  String get extDetailPackage => 'ID pacchetto';

  @override
  String get extDetailUnlisted =>
      'Continua a funzionare, ma non riceve più aggiornamenti';

  @override
  String extDetailUndo(String name) {
    return 'Per annullare, installa di nuovo da $name';
  }

  @override
  String extRemoveBody(String name) {
    return 'I segnalibri di $name restano. Ciò che hai impostato in questa estensione, password comprese, resta su questo dispositivo finché non lo elimini.';
  }

  @override
  String get extForget => 'Elimina le impostazioni';

  @override
  String extForgetTitle(String name) {
    return 'Eliminare le impostazioni di $name?';
  }

  @override
  String get extForgetBody =>
      'Tutto ciò che l\'estensione ha salvato su questo dispositivo verrà eliminato, password comprese. Se la installi di nuovo, parte da zero.';

  @override
  String extForgotten(String name) {
    return 'Impostazioni di $name eliminate';
  }

  @override
  String extToastInstalled(String name) {
    return 'Estensione installata: $name';
  }

  @override
  String extToastUpdated(String name) {
    return 'Estensione aggiornata: $name';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Impossibile installare $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Impossibile aggiornare $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Impossibile rimuovere $name';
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
          'Il repository e $countString provider installati da lì verranno rimossi.',
      one:
          'Il repository e $countString provider installato da lì verranno rimossi.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Il repository verrà rimosso.';

  @override
  String get extRemoveRepoNothing => 'Da lì non è installato nulla.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString provider restano e ricevono gli aggiornamenti da $name.',
      one: '$countString provider resta e riceve gli aggiornamenti da $name.',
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
          '$countString provider restano, ma non ricevono più aggiornamenti.',
      one: '$countString provider resta, ma non riceve più aggiornamenti.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'Le impostazioni delle estensioni rimosse, password comprese, restano su questo dispositivo.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'La raccolta $name non verrà più seguita.';
  }

  @override
  String get extRemoveRepoChanged => 'Nel frattempo qualcosa è cambiato.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'Verrà installata la versione $version da $repoName, e da quel momento gli aggiornamenti arriveranno solo da $repoName.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'Ciò che la copia rimossa ha lasciato su questo dispositivo, password comprese, resta suo e la nuova copia non può leggerlo. Installala solo se ti fidi di $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Riproduce i torrent tramite il tuo servizio debrid, come link diretti.';

  @override
  String get debridNotPremium => 'Account non premium';

  @override
  String debridCodeRefused(String service) {
    return '$service non accetta più il codice';
  }

  @override
  String get debridCodeUnread =>
      'Al momento il codice salvato non si può leggere';

  @override
  String get debridStoreUnread =>
      'Al momento l\'archivio protetto non si può leggere';

  @override
  String get debridService => 'Servizio';

  @override
  String get debridCode => 'Codice';

  @override
  String get debridShowCode => 'Mostra codice';

  @override
  String debridCodeFrom(String page) {
    return 'Copialo da $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Inserisci il tuo codice di $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Inserisci il tuo codice di $service. Al momento un codice salvato non si può leggere.';
  }

  @override
  String get debridCodeSaved => 'Un codice è salvato.';

  @override
  String get debridReplace => 'Sostituisci';

  @override
  String debridCodeWrong(String service) {
    return 'Secondo $service questo codice è sbagliato. Copialo di nuovo dalla pagina del tuo account.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service non ha risposto in tempo.';
  }

  @override
  String get debridOffline => 'Sembra che tu sia offline.';

  @override
  String debridTrouble(String service) {
    return '$service ha problemi al momento.';
  }

  @override
  String debridTooMany(String service) {
    return '$service ha ricevuto troppe richieste. Aspetta un minuto.';
  }

  @override
  String debridBlocked(String service) {
    return '$service rifiuta questa rete. Può dipendere da una VPN o dal tuo operatore.';
  }

  @override
  String debridLocked(String service) {
    return '$service ha bloccato questo account.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service dice: $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service ha dato una risposta che SkyStream non può leggere. Riprova più tardi.';
  }

  @override
  String get debridNotSaved =>
      'Impossibile salvare il codice. Il disco è pieno?';

  @override
  String get debridNotDeleted =>
      'Impossibile eliminare il codice. Il disco è pieno?';

  @override
  String get debridCodeUnreadNote =>
      'Al momento il codice salvato non si può leggere. Debrid resta disattivato finché non torna leggibile.';

  @override
  String get debridStoreUnreadNote =>
      'Al momento l\'archivio protetto non si può leggere. Un codice salvato lì non funziona finché non torna leggibile.';

  @override
  String get debridDisconnectBody =>
      'Il codice salvato verrà eliminato. Per il prossimo collegamento dovrai inserirlo di nuovo.';

  @override
  String get libraryReasonDebridSignIn => 'Accedi al servizio debrid';

  @override
  String get libraryReasonDebridAccount =>
      'Limite dell\'account debrid raggiunto';

  @override
  String get libraryReasonDebridFetch =>
      'File non recuperato dal servizio debrid';

  @override
  String get libraryDebridFetches => 'Il servizio debrid recupera il file';

  @override
  String get libraryNoticeOpen => 'Apri SkyStream per continuare.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString download',
      one: '$countString download',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count download completati',
      one: '$count download completato',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count download interrotti',
      one: '$count download interrotto',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'In attesa che il dispositivo abbia più memoria libera';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Installa tutto ($countString)';
  }

  @override
  String get extAllInstalled => 'Tutto installato';

  @override
  String get extStop => 'Interrompi';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Installazione $atString di $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString in errore';
  }

  @override
  String get extInstallStopped => 'Interrotto';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString vengono da un altro repository',
      one: '$countString viene da un altro repository',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Proviene da $name';
  }

  @override
  String get extStopFollowing => 'Smetti di seguire';

  @override
  String extStopFollowingAsk(String name) {
    return 'Smettere di seguire $name?';
  }

  @override
  String get extStopFollowingBody =>
      'I repository che ha aggiunto restano, con le loro estensioni. Quelli nuovi del suo elenco non verranno più aggiunti.';

  @override
  String get extCollectionBrought => 'Ha aggiunto questi repository';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Qui mancano altri $count repository del suo elenco.',
      one: 'Qui manca $count altro repository del suo elenco.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone => 'Nessuno dei suoi repository è qui.';

  @override
  String get extAddHelp => 'Incolla un indirizzo o scrivi un codice.';

  @override
  String get extAddField => 'Indirizzo o codice del repository';

  @override
  String get extAddPaste => 'Incolla';

  @override
  String get extAddNothingToPaste => 'Non c\'è testo da incollare';

  @override
  String get extAddAdd => 'Aggiungi';

  @override
  String get extAddAdding => 'Aggiunta…';

  @override
  String extAddReading(int done, int total) {
    return '$done di $total repository…';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Apri $page';
  }

  @override
  String extAddAdded(String name, String what) {
    return 'Repository aggiunto: $name · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'Raccolta aggiunta: $name';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repository aggiunti da $name',
      one: '$count repository aggiunto da $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    return 'Repository aggiunti da $name: $count su $total';
  }

  @override
  String extAddAlready(String name) {
    return 'Repository già presente · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Impostazioni, attenzione richiesta';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Estensione aggiornata: $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Estensioni aggiornate: $first e $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count provider aggiornati',
      one: '$count provider aggiornato',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Nuovo provider: $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Nuovi provider: $first e $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nuovi provider',
      one: '$count nuovo provider',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count estensioni aggiornate',
      one: '$count estensione aggiornata',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Nuova estensione: $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Nuove estensioni: $first e $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nuove estensioni',
      one: '$count nuova estensione',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'Non si sa per quale repository siano le impostazioni di questa estensione, quindi la nuova copia potrebbe leggerle, password comprese. Installala solo se ti fidi di $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Ciò che hai impostato in questa estensione, password comprese, era per la copia da $repoName, quindi passa alla nuova copia. Installala solo se ti fidi di $repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Ciò che hai impostato in questa estensione, password comprese, è conservato per la copia da $source. La nuova copia non può leggerlo. Installala solo se ti fidi di $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Ciò che hai impostato in questa estensione, password comprese, resta con la copia che hai ora. La nuova copia ritrova ciò che avevi impostato quando veniva da $repoName. Installala solo se ti fidi di $repoName.';
  }

  @override
  String extKeptFrom(String source) {
    return 'Le impostazioni della copia da $source sono conservate. Questa copia non può leggerle.';
  }

  @override
  String get extKeptOld =>
      'Sono conservate impostazioni precedenti, ma non si sa per quale repository siano. Questa copia non può leggerle.';

  @override
  String get extKeptUse => 'Usale qui';

  @override
  String extKeptUseFrom(String source) {
    return 'Usa le impostazioni per $source';
  }

  @override
  String get extKeptUseOld => 'Usa le impostazioni precedenti';

  @override
  String extKeptTitle(String name) {
    return 'Usare qui queste impostazioni di $name?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Se le usi, questa copia di $name potrà leggere ciò che hai impostato per $source, password comprese, e ciò che hai impostato in questa copia andrà perso. Fallo solo se ti fidi di $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'Non si sa per quale repository siano queste impostazioni. Se le usi, questa copia di $name potrà leggerle, password comprese, e ciò che hai impostato in questa copia andrà perso. Fallo solo se ti fidi di $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name ora usa queste impostazioni';
  }

  @override
  String get titleChannelDetails => 'Dettagli canale';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Ora in $quality. $better è troppo pesante per questo dispositivo.';
  }

  @override
  String get titleDownloadByDebrid =>
      'Il file viene recuperato dal tuo servizio debrid';

  @override
  String get titleDownloadAllByDebrid =>
      'Questi episodi vengono recuperati dal tuo servizio debrid';

  @override
  String titleDebridRefused(String service) {
    return '$service rifiuta il codice';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Inseriscilo di nuovo in $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Aggiornamenti ora da $name';
  }

  @override
  String get extAboutProvider => 'Informazioni su questo provider';

  @override
  String extHubPaused(String system) {
    return 'Aggiornamenti in pausa: attiva $system';
  }

  @override
  String get extNuvioSwitch => 'Scraper Nuvio';

  @override
  String get extNuvioOn =>
      'Trovano fonti per film e serie accanto alle altre estensioni.';

  @override
  String get extNuvioOff =>
      'Disattivati: nessuno scraper cerca fonti. Non viene rimosso nulla.';

  @override
  String get extLeftForgetOne => 'Elimina impostazioni';

  @override
  String get extLeftForget => 'Elimina impostazioni';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString provider hanno lasciato impostazioni',
      one: '$countString provider ha lasciato impostazioni',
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
      other: '$countString hanno lasciato impostazioni',
      one: '$countString ha lasciato impostazioni',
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
      other: 'Eliminare le impostazioni di $countString provider?',
      one: 'Eliminare le impostazioni di $countString provider?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody =>
      'Verranno eliminate anche le password. L\'azione è irreversibile.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Impostazioni di $countString provider eliminate',
      one: 'Impostazioni di $countString provider eliminate',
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
      other: 'Impossibile eliminare le impostazioni di $countString provider',
      one: 'Impossibile eliminare le impostazioni di $countString provider',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Non ci sono più impostazioni da eliminare';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aggiornamento di $countString estensioni…',
      one: 'Aggiornamento di $countString estensione…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Offline · le estensioni funzionano';

  @override
  String get extHubAutomaticExtensions => 'Aggiornamento automatico';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString estensioni',
      one: '$countString estensione',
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
      other: 'Cerca in $countString estensioni',
      one: 'Cerca in $countString estensione',
      zero: 'Cerca estensioni',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Nessuna estensione corrisponde a “$query”';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Ancora niente di installato. Apri un repository qui sotto per installare delle estensioni.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Aggiungi un repository per avere delle estensioni';

  @override
  String get extFirstRunExtensionsBody =>
      'I repository elencano le estensioni che puoi installare. Incolla un indirizzo o scrivi un codice.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Il repository e $countString estensioni installate da lì verranno rimossi.',
      one:
          'Il repository e $countString estensione installata da lì verranno rimossi.',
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
          '$countString estensioni restano, ma non ricevono più aggiornamenti.',
      one: '$countString estensione resta, ma non riceve più aggiornamenti.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'Informazioni su questa estensione';

  @override
  String get extAboutScraper => 'Informazioni su questo scraper';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'I segnalibri di $name restano.';
  }

  @override
  String get extAddHelpLink =>
      'Incolla un indirizzo o un link cloudstreamrepo://, oppure scrivi un codice.';

  @override
  String get extAddsRepositories => 'Serve ad aggiungere repository';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names e altri $countString',
      one: '$names e $countString altro',
    );
    return '$_temp0';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'La versione $version è pronta. Verrà installata quando attivi $system.';
  }

  @override
  String extAddedBy(String name) {
    return 'Aggiunto da $name';
  }

  @override
  String extOpenSite(String host) {
    return 'Apri $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Supporto ($countString)';
  }

  @override
  String get extWindowOpening => 'Apertura delle impostazioni…';

  @override
  String get extWindowOpeningMessages => 'Apertura dei messaggi…';

  @override
  String get extWindowNone => 'Non ha più una finestra delle impostazioni';

  @override
  String get extWindowNoMessages => 'Non ci sono più messaggi';

  @override
  String get extWindowNotOpened =>
      'Impossibile aprire la finestra dell\'estensione';

  @override
  String get extWindowApplying => 'Applicazione delle impostazioni…';

  @override
  String get extWindowApplied => 'Impostazioni applicate';

  @override
  String get extWindowNotApplied =>
      'Salvate, ma ora l\'estensione non si carica';

  @override
  String get extWindowStopped => 'La finestra dell\'estensione si è bloccata';

  @override
  String extWhy(String what, String why) {
    return '$what: $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Questo dispositivo ha poca memoria RAM: un solo download e una sola connessione';

  @override
  String get extFormPassword => 'C\'è una password salvata';

  @override
  String get extFormPasswordShut =>
      'C\'è una password salvata, ma al momento non si può leggere';

  @override
  String get extFormPasswordLost =>
      'La password salvata non si può più leggere';

  @override
  String get extFormPasswordReplace => 'Sostituisci';

  @override
  String get extFormPasswordRemove => 'Rimuovi';

  @override
  String get extFormPasswordGoes => 'Verrà eliminata quando salvi';

  @override
  String get extFormPasswordEmpty =>
      'Lascia vuoto il campo per mantenere la password salvata.';

  @override
  String get extFormNoNumber => 'Non è un numero';

  @override
  String get extFormNotChosen => 'Nessuna scelta';

  @override
  String get extFormDefaults => 'Usa i valori predefiniti';

  @override
  String get extFormShut =>
      'Al momento la password salvata non si può leggere, perché l\'archivio protetto del dispositivo non risponde. Nel frattempo questo scraper non funziona.';

  @override
  String get extFormLost =>
      'Alcune impostazioni salvate non si possono più leggere su questo dispositivo. Questo scraper non funziona finché non le inserisci di nuovo e salvi.';

  @override
  String get extFormKeyShut =>
      'Impossibile salvare: l\'archivio protetto del dispositivo non risponde. Le modifiche sono ancora qui. Riprova, oppure scegli “Salva comunque”: in quel caso dovrai inserire di nuovo tutte le altre password salvate per gli scraper.';

  @override
  String get extFormUnread =>
      'Al momento le impostazioni salvate non si possono leggere. Restano conservate.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. Le impostazioni salvate restano conservate.';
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

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString attivi',
      one: '$countString attivo',
    );
    return '$_temp0';
  }

  @override
  String extCountGone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString rimossi',
      one: '$countString rimosso',
    );
    return '$_temp0';
  }

  @override
  String get extNotCheckedNow => 'non controllato';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Cerca in $countString scraper',
      one: 'Cerca in $countString scraper',
      zero: 'Cerca scraper',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Nessuno scraper corrisponde a “$query”';
  }

  @override
  String get extNothingOn =>
      'Nessuno scraper è attivo. Apri un repository qui sotto per attivarne qualcuno.';

  @override
  String get extFirstRunScrapersTitle =>
      'Aggiungi un repository per avere degli scraper';

  @override
  String get extFirstRunScrapersBody =>
      'I repository elencano gli scraper che puoi attivare. Incolla l\'indirizzo di un repository.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aggiornamento di $countString scraper…',
      one: 'Aggiornamento di $countString scraper…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Offline · scraper invariati';

  @override
  String get extHubAutomaticScrapers => 'Aggiornamento automatico';

  @override
  String get extTest => 'Prova';

  @override
  String get extTesting => 'Prova in corso…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString fonti',
      one: '$countString fonte',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'fino a ${height}p';
  }

  @override
  String get extTestNone => 'Nessuna fonte per il titolo di prova';

  @override
  String get extTestNoneWhy =>
      'Uno scraper per un sito piccolo o regionale potrebbe semplicemente non averlo';

  @override
  String get extTestFailed => 'Prova non riuscita';

  @override
  String extTestFailedWhy(String reason) {
    return 'Prova non riuscita: $reason';
  }

  @override
  String get extPasswordMissing => 'Manca la password';

  @override
  String get extPasswordMissingWhy =>
      'Questo dispositivo non può leggere la password salvata. Inseriscila di nuovo nelle impostazioni dello scraper.';

  @override
  String extLeftOut(String name) {
    return 'Non funziona insieme a $name';
  }

  @override
  String get extLeftOutWhy =>
      'Solo uno dei due può essere attivo. Per usare questo, l\'altro va disattivato';

  @override
  String get extBadgeOffByDefault => 'Disattivato di default';

  @override
  String get extBadgeLimited => 'Limitato';

  @override
  String get extBadgeNotHere => 'Non funziona qui';

  @override
  String get extMarkOffByDefault =>
      'L\'autore lo lascia disattivato finché non lo attivi tu';

  @override
  String get extMarkLimited => 'L\'autore dice che trova poche fonti';

  @override
  String get extMarkNotHere =>
      'L\'autore l\'ha creato per altri tipi di dispositivi, quindi qui non si può attivare';

  @override
  String get extDetailFormats => 'Formati';

  @override
  String get extTurnAllOn => 'Attiva tutti';

  @override
  String get extTurnAllOff => 'Disattiva tutti';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scraper attivati',
      one: '$countString scraper attivato',
      zero: 'Erano già tutti attivi',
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
      other: '$countString scraper disattivati',
      one: '$countString scraper disattivato',
      zero: 'Erano già tutti disattivati',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'I suoi scraper vengono rimossi da questo dispositivo, con impostazioni e password. Restano le impostazioni usate anche da uno scraper di un altro repository.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scraper di questo repository sono attivi.',
      one: '$countString scraper di questo repository è attivo.',
      zero: 'Nessuno scraper di questo repository è attivo.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Incolla l\'indirizzo del manifest di un repository Nuvio.';

  @override
  String get extAddFieldAddress => 'Indirizzo del repository';

  @override
  String get libraryFolderLost =>
      'Verrà salvato tra i file di SkyStream. L\'app non può più usare la tua cartella di download precedente.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Impossibile trasferire le tue impostazioni.',
      'secrets': 'Impossibile trasferire le tue credenziali.',
      'history': 'Impossibile trasferire la tua cronologia.',
      'library': 'Impossibile trasferire i tuoi segnalibri.',
      'downloads': 'Impossibile trasferire i tuoi download.',
      'extensionData':
          'Impossibile trasferire i dati salvati dalle estensioni.',
      'extensions': 'Impossibile trasferire le tue estensioni.',
      'other': 'Impossibile trasferire una parte della libreria.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Riprova o salta questa parte. Resterà su questo dispositivo.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Si è fermato alle impostazioni.',
      'secrets': 'Si è fermato alle credenziali.',
      'history': 'Si è fermato alla cronologia.',
      'library': 'Si è fermato ai segnalibri.',
      'downloads': 'Si è fermato ai download.',
      'extensionData': 'Si è fermato ai dati salvati dalle estensioni.',
      'extensions': 'Si è fermato alle estensioni.',
      'other': 'Si è fermato a una parte della libreria.',
    });
    return '$_temp0 Riprova o salta questa parte. Resterà su questo dispositivo.';
  }

  @override
  String get migrationStoppedAgain =>
      'Riprova o salta il resto. Resterà su questo dispositivo.';

  @override
  String get migrationNoRoom => 'Su questo dispositivo non c\'è più spazio.';

  @override
  String get migrationNoRoomHint =>
      'Libera un po\' di spazio, poi riprova. Oppure apri subito SkyStream: ci riproverà al prossimo avvio.';

  @override
  String get migrationNoRoomOnly => 'Libera un po\' di spazio, poi riprova.';

  @override
  String get migrationNotRead =>
      'L\'aggiornamento della libreria non è stato completato.';

  @override
  String get migrationNotReadHint =>
      'Riprova. Oppure apri subito SkyStream: ci riproverà al prossimo avvio.';

  @override
  String get migrationTryAgain => 'Riprova';

  @override
  String get migrationContinue => 'Salta la parte';

  @override
  String get migrationContinueRest => 'Salta il resto';

  @override
  String get migrationNotNow => 'Non ora';

  @override
  String get importNewsTitle =>
      'Non tutto è stato trasferito dalla vecchia versione';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Impostazioni',
      'secrets': 'Credenziali',
      'history': 'Cronologia',
      'library': 'Segnalibri',
      'downloads': 'Download',
      'extensionData': 'Dati salvati dalle estensioni',
      'extensions': 'Estensioni',
      'other': 'Parte della libreria',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'I dati della vecchia versione sono ancora su questo dispositivo. Riprova ora o più tardi in $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count estensioni vanno installate di nuovo',
      one: '$count estensione va installata di nuovo',
    );
    return '$_temp0 da $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Se prima avevi fatto l\'accesso a servizi di tracciamento visioni, accedi di nuovo in $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Le tue estensioni non hanno una pagina per la Home. Trova titoli in Esplora o in Cerca.';

  @override
  String get extAddonsTitle => 'I tuoi add-on';

  @override
  String get extAddonsOrder =>
      'La ricerca segue questo ordine. I dettagli di un titolo vengono dal primo add-on che li ha.';

  @override
  String get extAddonsNone =>
      'Nessun add-on. Aggiungine uno con il suo indirizzo o scegline uno qui sotto.';

  @override
  String get extAddonLink => 'Link dell\'add-on';

  @override
  String get extAddonHelp =>
      'Incolla l\'indirizzo di un add-on o il suo link stremio://. Se lo configuri sul suo sito, copia poi il link del pulsante Install.';

  @override
  String get extAddonCatalogs => 'Cataloghi';

  @override
  String extAddonAnswered(String when) {
    return 'Ha risposto $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Non ha risposto $when: $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Non configurato';

  @override
  String get extAddonOffHelps =>
      'Disattivato. Fornisce ancora dettagli e ricerca agli altri add-on.';

  @override
  String get extAddonSetUp => 'Configura';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Configura $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Configuralo dal telefono o dal computer su $host, poi aggiungi il link che ricevi.';
  }

  @override
  String get extAddonConfigure => 'Configura nel browser';

  @override
  String get extAddonAgain => 'Aggiungi di nuovo';

  @override
  String extAddonAgainNamed(String name) {
    return 'Aggiungi di nuovo $name';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Priorità $place di $count';
  }

  @override
  String get extAddonMoveUp => 'Sposta su';

  @override
  String get extAddonMoveDown => 'Sposta giù';

  @override
  String get extAddonCheck => 'Controlla questo add-on';

  @override
  String get extAddonHelps => 'Aiuta gli altri add-on';

  @override
  String get extAddonHelpsLine =>
      'Fornisce dettagli e ricerca dove gli altri add-on non ne hanno. Senza, alcuni titoli non si aprono.';

  @override
  String get extAddonRemoveBody =>
      'I cataloghi e le fonti di questo add-on spariscono. I segnalibri che hai aggiunto da lì restano, e si aprono se un altro add-on ha quei titoli.';

  @override
  String get extAddonRemoveHelps =>
      'Fornisce ancora dettagli e ricerca agli altri add-on.';

  @override
  String extAddonReplaced(String name) {
    return 'Add-on aggiornato: $name. La nuova configurazione ha sostituito quella vecchia.';
  }

  @override
  String get extAddonServer => 'Server';

  @override
  String get extAddonGives => 'Cosa offre';

  @override
  String get extAddonAbout => 'Informazioni su questo add-on';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Cerca in $count add-on',
      one: 'Cerca in $count add-on',
      zero: 'Cerca un add-on',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Nessun add-on corrisponde a “$query”';
  }

  @override
  String get extAboutCinemeta =>
      'Gli elenchi di film e serie di Stremio, con i dettagli';

  @override
  String get extAboutOpenSubtitles => 'Sottotitoli in molte lingue';

  @override
  String get extDiscoverTitle => 'Scopri';

  @override
  String extDiscoverFailed(String reason) {
    return 'Impossibile caricare Scopri: $reason';
  }

  @override
  String get extDiscoverEmpty => 'Al momento l\'elenco di Stremio è vuoto.';

  @override
  String get extDiscoverOffline =>
      'Sei offline. Riprova quando hai una connessione.';

  @override
  String get extDiscoverUnread =>
      'Impossibile leggere l\'elenco di Stremio. Riprova più tardi.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Add-on $done di $total: controllo…',
      one: 'Controllo di $total add-on…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Offline · serve una connessione';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Impossibile controllare $count add-on',
      one: 'Impossibile controllare $count add-on',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Aggiornamento automatico';

  @override
  String get extUpdateWebView => 'Aggiorna WebView';

  @override
  String get libraryAllDownloads => 'Tutti i download';

  @override
  String extHomeShows(String name) {
    return 'La Home ora mostra $name';
  }

  @override
  String get extAddonOnExplore => 'I suoi cataloghi sono in Esplora';

  @override
  String get extensionPageAsks => 'Una pagina web';

  @override
  String get extListInstalled => 'Tutto ciò che è installato';

  @override
  String get extReposInUse => 'In uso';

  @override
  String get extReposMore => 'Altri repository';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Cerca in $countString repository',
      one: 'Cerca in $countString repository',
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

    return 'Installato: $countString su $totalString';
  }

  @override
  String extOnOfTotal(int count, int total) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString su $totalString attivi',
      one: '$countString su $totalString attivo',
    );
    return '$_temp0';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service non accetta la tua chiave. Inseriscila di nuovo in $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service non accetta il tuo nome o la tua password. Inseriscili di nuovo in $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Elenchi seguiti';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Ora in $quality. La connessione è troppo lenta per $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Ora da $source. $before si caricava troppo lentamente.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Questa fonte si carica troppo lentamente. Altre: $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Riproduci su $name';
  }

  @override
  String playOnSent(String name) {
    return 'Inviato a $name';
  }

  @override
  String playOnNotReached(String name) {
    return '$name non risponde. Apri SkyStream su quel dispositivo; entrambi devono essere sulla stessa rete Wi-Fi.';
  }

  @override
  String playOnRefused(String name) {
    return '$name non ha potuto aprire questo titolo.';
  }

  @override
  String get phoneRemote => 'Telefono come telecomando';

  @override
  String get phoneRemoteLineHere =>
      'Usa un telefono per comandare SkyStream qui';

  @override
  String get phoneRemoteLinePhone =>
      'Comanda SkyStream sulla TV o sul computer';

  @override
  String get remoteAllow => 'Consenti ai telefoni di comandare SkyStream';

  @override
  String get remoteAllowLine => 'Tramite la rete di casa, senza internet';

  @override
  String get remoteStepNetwork =>
      'Collega il telefono alla stessa rete di casa.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'Sul telefono apri SkyStream, poi $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Scegli lì $name e scrivi questo codice:';
  }

  @override
  String get remoteScan =>
      'Oppure scansiona questo codice QR con la fotocamera del telefono.';

  @override
  String get remoteQrCode => 'Codice QR per collegare un telefono';

  @override
  String remoteAddressHere(String address) {
    return 'Il telefono non lo trova? Scrivi lì questo indirizzo: $address';
  }

  @override
  String get remoteCodeSpent => 'Sono arrivati troppi codici errati.';

  @override
  String get remotePhones => 'Telefoni';

  @override
  String get remotePhoneUnnamed => 'Un telefono';

  @override
  String get remoteForgetPhone =>
      'Non potrà comandare SkyStream qui finché non lo colleghi di nuovo.';

  @override
  String get remoteForgetDevice =>
      'Questo telefono non potrà comandare quel dispositivo finché non li colleghi di nuovo.';

  @override
  String get remoteNotSeen =>
      'I telefoni non riescono a trovare questo dispositivo da soli. Scrivi il suo indirizzo sul telefono.';

  @override
  String get remoteNotAllowed =>
      'SkyStream non ha il permesso di cercare dispositivi sulla tua rete. Consentilo nelle impostazioni di questo dispositivo, in Rete locale.';

  @override
  String get remoteNotOpened => 'Impossibile attivare il telecomando.';

  @override
  String get remoteNoNetwork => 'Questo dispositivo non è su una rete di casa.';

  @override
  String get remoteWindows =>
      'Nessun telefono riesce a collegarsi? Imposta questa rete come privata in Windows. Se non basta, un amministratore deve consentire SkyStream nel firewall.';

  @override
  String get remoteYourDevices => 'I tuoi dispositivi';

  @override
  String get remoteNearby => 'Su questa rete';

  @override
  String get remoteLooking => 'Ricerca di TV e computer…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'Sulla TV o sul computer apri SkyStream, poi $settings › $page, e attiva l\'opzione. Entrambi i dispositivi devono essere sulla stessa rete Wi-Fi. Non funziona sulle reti che isolano i dispositivi, come quelle degli hotel.';
  }

  @override
  String get remoteTypeAddress => 'Scrivi un indirizzo';

  @override
  String get remoteTypeAddressLine =>
      'È sulla TV o sul computer, sotto il codice';

  @override
  String get remoteAddress => 'Indirizzo';

  @override
  String get remoteAddressWrong =>
      'Questo non è un indirizzo di una rete di casa';

  @override
  String get remoteNobodyThere => 'SkyStream non risponde a questo indirizzo';

  @override
  String remoteCodeHelp(String name) {
    return 'Scrivi le sei cifre mostrate da $name.';
  }

  @override
  String get remoteConnect => 'Collega';

  @override
  String remoteInvite(String name) {
    return 'Collegare questo telefono a $name?';
  }

  @override
  String get remoteInviteBody =>
      'Potrà poi comandare SkyStream su quel dispositivo.';

  @override
  String remoteInviteKnown(String name) {
    return 'Il collegamento con $name esiste già. Rifallo solo se hai appena scansionato il codice sul suo schermo.';
  }

  @override
  String get remoteWrongCode =>
      'Il codice è errato. Guarda lo schermo e scrivilo di nuovo.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '$name ora non mostra nessun codice. Apri lì $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return '$name si sta collegando a un altro telefono. Riprova tra un momento.';
  }

  @override
  String remoteForgotten(String name) {
    return '$name non riconosce più questo telefono. Collegalo di nuovo.';
  }

  @override
  String remoteVersions(String name) {
    return 'Aggiorna SkyStream su questo telefono e su $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Collegamento a $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'In riproduzione su $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Ricerca di $title…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'Nessuna delle tue estensioni ha $title.';
  }

  @override
  String get remoteButtons => 'Pulsanti';

  @override
  String get remoteKeyboard => 'Tastiera';

  @override
  String remoteTypeOn(String name) {
    return 'Scrivi su $name';
  }

  @override
  String get remoteTypeHidden =>
      'Ciò che c\'è già scritto lì non viene mostrato qui.';

  @override
  String get remoteUp => 'Su';

  @override
  String get remoteDown => 'Giù';

  @override
  String get profiles => 'Profili';

  @override
  String get profilesLine =>
      'Cronologia e segnalibri separati per ogni persona';

  @override
  String get profilesNote =>
      'Ogni profilo ha la propria cronologia, i propri segnalibri e i propri account di tracciamento visioni.';

  @override
  String get profilesSwitch =>
      'Per cambiare profilo, premi l\'immagine in cima alla Home.';

  @override
  String get profileSwitch => 'Cambia profilo';

  @override
  String get profileWho => 'Chi sta guardando?';

  @override
  String get profileAdd => 'Aggiungi profilo';

  @override
  String get profilesEdit => 'Modifica profili';

  @override
  String get profileEdit => 'Modifica profilo';

  @override
  String get profileFirst => 'Profilo 1';

  @override
  String profileLocked(String name) {
    return '$name, con PIN';
  }

  @override
  String get profileName => 'Nome';

  @override
  String get profileNameNeeded => 'Scrivi un nome';

  @override
  String profileNameLong(int count) {
    return 'Massimo $count caratteri';
  }

  @override
  String profilesFull(int count) {
    return 'Su questo dispositivo c\'è posto per $count profili';
  }

  @override
  String get profilePin => 'PIN';

  @override
  String get profilePinAsked => 'Richiesto all\'apertura di questo profilo';

  @override
  String get profilePinChange => 'Cambia PIN';

  @override
  String profilePinOf(String name) {
    return 'PIN di $name';
  }

  @override
  String get profilePinChoose => 'Scegli un PIN';

  @override
  String get profilePinAgain => 'Scrivilo ancora una volta';

  @override
  String get profilePinDiffers =>
      'I due PIN non coincidono. Scegline uno di nuovo.';

  @override
  String get profilePinNote => 'Quattro cifre';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'PIN errato. Restano $count tentativi',
      one: 'PIN errato. Resta $count tentativo',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Troppi PIN errati. Riprova tra $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return 'Cifre inserite: $count su $all';
  }

  @override
  String get profilePinDelete => 'Elimina l\'ultima cifra';

  @override
  String get profilePinForgot => 'PIN dimenticato?';

  @override
  String profileForgetTitle(String name) {
    return 'Rimuovere il profilo $name da questo dispositivo?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Svuotare il profilo $name su questo dispositivo?';
  }

  @override
  String get profileForgetBody =>
      'Un PIN dimenticato non può essere mostrato né saltato. Verranno eliminati da questo dispositivo la cronologia del profilo, i suoi segnalibri, i suoi segni “Visto” e le sue credenziali per i servizi di tracciamento visioni.';

  @override
  String get profileForget => 'Rimuovi';

  @override
  String get profileEmpty => 'Svuota';

  @override
  String get profileDelete => 'Elimina profilo';

  @override
  String profileDeleteTitle(String name) {
    return 'Eliminare il profilo $name?';
  }

  @override
  String get profilesResetOthers =>
      'Gli altri profili su questo dispositivo verranno eliminati, con tutto ciò che contengono.';

  @override
  String get profileDeleteBody =>
      'Verranno eliminati la cronologia del profilo, i suoi segnalibri, i suoi segni “Visto” e le sue credenziali per i servizi di tracciamento visioni, anche sugli altri tuoi dispositivi se sono sincronizzati.';

  @override
  String get profileKeptApart => 'Separati per profilo';

  @override
  String get profileOwnHistory => 'Cronologia, segnalibri, segni “Visto”';

  @override
  String get profileOwnHistoryNote => 'Ogni profilo ha i propri';

  @override
  String get profileOwnTrackers => 'Account di tracciamento visioni';

  @override
  String get profileShared =>
      'Estensioni, download e impostazioni dell\'app sono in comune per tutti su questo dispositivo.';

  @override
  String get profilePinIsALock =>
      'Un PIN impedisce ad altri di aprire un profilo. Non cifra nulla.';

  @override
  String get profileFaceSmile => 'Sorriso';

  @override
  String get profileFaceLaugh => 'Risata';

  @override
  String get profileFaceShades => 'Occhiali da sole';

  @override
  String get profileFaceSurprise => 'Sorpresa';

  @override
  String get profileFaceSquint => 'Occhi strizzati';

  @override
  String get profileFaceWink => 'Occhiolino';

  @override
  String get profileFaceSleep => 'Sonno';

  @override
  String get profileFaceTongue => 'Linguaccia';

  @override
  String get backupAndSync => 'Backup e sincronizzazione';

  @override
  String get backupAndSyncLine => 'Salva i tuoi dati in un file o recuperali';

  @override
  String get backupAndSyncLineBoth =>
      'I tuoi dati su tutti i dispositivi o in un file';

  @override
  String get backup => 'Backup';

  @override
  String get backupSave => 'Salva un backup';

  @override
  String get backupSaveLine =>
      'Cronologia, segnalibri, estensioni e impostazioni in un solo file';

  @override
  String get backupRestoreFrom => 'Ripristina da un file';

  @override
  String get backupRestoreFromLine => 'Prima vedi che cosa contiene';

  @override
  String get backupUndo => 'Annulla l\'ultimo ripristino';

  @override
  String get backupUndoLine => 'Possibile finché non chiudi SkyStream';

  @override
  String get backupProtect => 'Proteggi con una password';

  @override
  String get backupOpenNote =>
      'Chiunque abbia il file può leggerlo. Per questo le tue credenziali, le chiavi API, gli indirizzi degli add-on e ciò che le estensioni hanno salvato non ne fanno parte.';

  @override
  String get backupSealedNote =>
      'Nel file va tutto, anche le tue credenziali. Senza la password nessuno può aprirlo. Non c\'è modo di reimpostarla.';

  @override
  String get backupPasswordAgain => 'Password, ancora una volta';

  @override
  String backupPasswordShort(int count) {
    return 'Almeno $count caratteri';
  }

  @override
  String get backupPasswordDiffers => 'Le due password non coincidono';

  @override
  String get backupNobody => 'Seleziona un profilo';

  @override
  String get backupSaveShort =>
      'Una credenziale o una chiave non è leggibile e manca nel file.';

  @override
  String get backupSaved => 'Backup salvato';

  @override
  String get backupSaveFailed => 'Impossibile salvare il backup';

  @override
  String backupNoneFound(String folder) {
    return 'SkyStream non vede nessun backup in $folder';
  }

  @override
  String get backupOtherFile => 'Scegli un altro file';

  @override
  String get backupNoWindow =>
      'Questo dispositivo non ha una finestra per scegliere un file.';

  @override
  String get backupNotOne => 'Questo file non è un backup di SkyStream.';

  @override
  String get backupNewer =>
      'Questo backup viene da una versione più recente di SkyStream. Prima aggiorna l\'app.';

  @override
  String get backupDamaged => 'Questo backup è danneggiato o incompleto.';

  @override
  String get backupTooLarge => 'È troppo grande per un backup.';

  @override
  String get backupOpenHelp =>
      'Questo backup è protetto. Scrivi la password con cui è stato salvato.';

  @override
  String get backupOpen => 'Apri backup';

  @override
  String get backupWrongPassword => 'Non è la password di questo backup';

  @override
  String get backupRestore => 'Ripristina';

  @override
  String backupFrom(String system, String date) {
    return 'Backup di SkyStream da $system, $date';
  }

  @override
  String backupFromDate(String date) {
    return 'Backup di SkyStream, $date';
  }

  @override
  String get backupTrust =>
      'Ripristina solo un backup creato da te o di cui ti fidi.';

  @override
  String get backupHistory => 'Cronologia e segni “Visto”';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titoli',
      one: '$count titolo',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count episodi',
      one: '$count episodio',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count repository',
      one: '$count repository',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Lettore, sottotitoli, rete e altro';

  @override
  String get backupAccountsHold => 'Credenziali, password e chiavi API';

  @override
  String get backupAccountsNone => 'Solo in un backup con password';

  @override
  String get backupNone => 'Niente in questo backup';

  @override
  String get backupHere => 'Ciò che c\'è ora su questo dispositivo';

  @override
  String get backupKeep => 'Mantieni e aggiungi';

  @override
  String get backupKeepNote =>
      'Tutto ciò che c\'è qui resta. Se qualcosa è in entrambi, vale la versione più recente.';

  @override
  String get backupReplace => 'Sostituisci';

  @override
  String get backupNotWhole =>
      'Una parte di questo file manca o non è leggibile. Perciò si può solo aggiungere a ciò che c\'è qui, e nulla viene sostituito.';

  @override
  String get backupReplaceNote =>
      'Ciò che selezioni diventa come nel backup. Ciò che il backup non contiene viene eliminato da questo dispositivo.';

  @override
  String get backupReplaceTitle => 'Sostituire ciò che c\'è qui?';

  @override
  String get backupCanUndo =>
      'Puoi annullare questa operazione finché non chiudi SkyStream.';

  @override
  String get backupRestored => 'Backup ripristinato';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count voci aggiunte',
      one: '$count voce aggiunta',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count modificate',
      one: '$count modificata',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count eliminate',
      one: '$count eliminata',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Era già tutto qui.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Impossibile leggere $count voci.',
      one: 'Impossibile leggere $count voce.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Aggiungi di nuovo tu questi repository e add-on, i loro indirizzi non sono nel file: $names';
  }

  @override
  String get backupStartsAnew =>
      'Ora SkyStream si riavvia, così le credenziali diventano attive.';

  @override
  String get backupRestoreFailed =>
      'Non è stato ripristinato tutto. Riprova, oppure annulla il ripristino in Backup e sincronizzazione.';

  @override
  String get backupUndoTitle => 'Annullare l\'ultimo ripristino?';

  @override
  String get backupUndoBody =>
      'Ciò che il backup ha portato o cambiato torna com\'era prima. Ciò che hai cambiato da allora resta. Restano anche le estensioni installate.';

  @override
  String get backupUndoKeepsAccounts =>
      'Le tue credenziali restano come sono ora, perché prima del ripristino non è stato possibile leggerle tutte.';

  @override
  String get backupUndone => 'Ripristino annullato';

  @override
  String get collections => 'Raccolte';

  @override
  String get collectionsAllBookmarks => 'Tutti i segnalibri';

  @override
  String get collectionNew => 'Nuova raccolta';

  @override
  String get collectionAdd => 'Aggiungi a una raccolta';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titoli',
      one: '$count titolo',
      zero: 'Ancora nessun titolo',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Nome';

  @override
  String collectionNameFault(int count) {
    return 'Scegli un nome di massimo $count caratteri.';
  }

  @override
  String get collectionRename => 'Rinomina';

  @override
  String get collectionChangeOrder => 'Cambia ordine';

  @override
  String get collectionOrderByRemote =>
      'Premi OK per prendere un titolo, spostalo con le frecce, poi premi di nuovo OK.';

  @override
  String get fieldPressOk => 'Premi OK per scrivere';

  @override
  String get collectionOrderByHand =>
      'Trascina i titoli nell\'ordine che preferisci.';

  @override
  String collectionPlace(int number, int count) {
    return '$number di $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Eliminare “$name”?';
  }

  @override
  String get collectionDeleteKeeps => 'I suoi titoli restano nei segnalibri.';

  @override
  String get collectionTakeOut => 'Rimuovi da questa raccolta';

  @override
  String collectionAdded(String name) {
    return 'Aggiunto a “$name”';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Rimosso da “$name”';
  }

  @override
  String get collectionEmpty =>
      'Per aggiungere un titolo, scegli “Aggiungi a una raccolta” nel suo menu.';

  @override
  String get sync => 'Sincronizzazione';

  @override
  String get syncLine =>
      'Cronologia, segnalibri, segni “Visto”, estensioni e impostazioni. Tutto viene cifrato prima di lasciare questo dispositivo.';

  @override
  String get syncLater =>
      'Al momento non si riesce a raggiungere il server. L\'app riproverà da sola.';

  @override
  String get syncWaiting =>
      'Collegato. Apri SkyStream anche sull\'altro tuo dispositivo, così i suoi dati possono arrivare qui.';

  @override
  String get syncGone =>
      'La sincronizzazione è terminata: è stata chiusa su un altro dispositivo, oppure questo non è stato usato per molto tempo. Ciò che è qui resta. Per continuare, riattivala o inserisci un codice.';

  @override
  String get syncTooOld =>
      'Un altro dispositivo ha una versione più recente di SkyStream. Aggiorna l\'app su questo per continuare a sincronizzare.';

  @override
  String get syncStuck =>
      'La sincronizzazione non può continuare: l\'archivio delle password di questo dispositivo è bloccato o lo spazio è esaurito. L\'app riproverà da sola.';

  @override
  String get syncHeld =>
      'La sincronizzazione è in pausa, perché l\'ultima volta SkyStream non è partito correttamente. Chiudi l\'app, riaprila e poi riprova.';

  @override
  String get syncNotKept =>
      'Questo dispositivo non ha potuto salvare la chiave della sincronizzazione. Forse il suo archivio delle password è bloccato: sbloccalo o riavvia il dispositivo, poi riprova.';

  @override
  String get syncKeyUnprotected =>
      'L\'archivio protetto di questo dispositivo non accetta la chiave della sincronizzazione di SkyStream, che viene quindi conservata nel file delle impostazioni dell\'app. Chi legge quel file, come possono fare altri programmi su un Mac, può vedere e modificare ciò che i tuoi dispositivi condividono.';

  @override
  String get syncYourDevices => 'I tuoi dispositivi';

  @override
  String syncSynced(String when) {
    return 'Sincronizzato $when';
  }

  @override
  String get syncThisDevice => 'Questo dispositivo';

  @override
  String get syncPhone => 'Telefono';

  @override
  String get syncTablet => 'Tablet';

  @override
  String get syncTv => 'TV';

  @override
  String get syncComputer => 'Computer';

  @override
  String get syncAdd => 'Aggiungi dispositivo';

  @override
  String get syncAddLine => 'Mostra un codice da scansionare o scrivere';

  @override
  String get syncPicture => 'Codice QR con il codice scritto accanto';

  @override
  String get syncScan => 'Scansiona questo codice QR con l\'altro dispositivo';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Oppure apri lì $settings › $page › $enter e scrivi questo codice:';
  }

  @override
  String get syncOnce => 'Funziona una sola volta, per i prossimi 10 minuti';

  @override
  String get syncRanOut => 'Questo codice è scaduto.';

  @override
  String syncCame(String name) {
    return 'Dispositivo collegato: $name';
  }

  @override
  String get syncEnter => 'Inserisci un codice';

  @override
  String get syncEnterLine => 'Da un dispositivo che ha i tuoi dati';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'Sul dispositivo che ha i tuoi dati, apri $settings › $page › $add. Poi scrivi qui il codice che vedi lì.';
  }

  @override
  String get syncConnecting =>
      'Connessione in corso… Può richiedere qualche secondo.';

  @override
  String get syncCodeShort => 'Un codice ha 12 caratteri, tra lettere e numeri';

  @override
  String get syncCodeWrong =>
      'Questo codice non funziona, o non funziona più. Ogni codice vale una sola volta, per 10 minuti: mostrane uno nuovo sull\'altro dispositivo.';

  @override
  String get syncTooMany =>
      'Troppi tentativi dalla tua rete. Aspetta un\'ora, poi riprova.';

  @override
  String get syncTooManyToday =>
      'Troppi tentativi dalla tua rete per oggi. Riprova domani.';

  @override
  String get syncFull =>
      'Al momento il server non ha posto per nuovi dispositivi. Riprova un altro giorno.';

  @override
  String get syncUnreachable =>
      'Impossibile raggiungere il server. Controlla la connessione o riprova più tardi. Non è cambiato nulla.';

  @override
  String get syncAskTitle =>
      'Condividere i tuoi dati con i dispositivi collegati a questo codice?';

  @override
  String get syncAskShared =>
      'Da ora in poi questo dispositivo e quelli collegati al codice condivideranno tra loro cronologia, segnalibri, segni “Visto”, profili, estensioni e impostazioni.';

  @override
  String get syncAskHistories =>
      'La cronologia di questo dispositivo e quella degli altri verranno unite e non si potranno più separare.';

  @override
  String syncAskProfile(String name) {
    return 'Il profilo $name e il primo profilo degli altri dispositivi diventeranno uno solo. Le loro cronologie verranno unite e non si potranno più separare.';
  }

  @override
  String get syncAskStays =>
      'Credenziali, chiavi, password e download restano su questo dispositivo.';

  @override
  String get syncAskOwn =>
      'Continua solo se questo codice è su un dispositivo tuo che hai davanti. Se te l\'ha inviato qualcuno, quella persona vedrebbe ciò che guardi e potrebbe modificarlo, e le sue estensioni arriverebbero su questo dispositivo.';

  @override
  String get syncConnect => 'Collega';

  @override
  String get syncJoined =>
      'Collegato. Ciò che c\'è sugli altri tuoi dispositivi arriva in background.';

  @override
  String get syncAlready => 'Questo dispositivo si sincronizza già con altri';

  @override
  String syncAlreadyLine(String sync) {
    return 'Per collegarlo ad altri dispositivi, disattiva prima “$sync” qui.';
  }

  @override
  String get syncOffTitle => 'Disattivare la sincronizzazione?';

  @override
  String get syncOffLine =>
      'Ciò che è su questo dispositivo resta qui, e gli altri continuano senza di esso. Puoi anche terminare la sincronizzazione su tutti i dispositivi: in quel caso viene eliminato ciò che conserva il server.';

  @override
  String get syncOffHere => 'Solo qui';

  @override
  String get syncOffAll => 'Su tutti i dispositivi';

  @override
  String get syncAddons => 'Da aggiungere a mano';

  @override
  String syncAddonsBody(String page, String names) {
    return 'I loro indirizzi possono contenere una chiave personale, quindi non vengono sincronizzati. Aggiungili in $page: $names';
  }

  @override
  String get backupOthersToo =>
      'Cambieranno anche gli altri tuoi dispositivi che si sincronizzano con questo.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Per portare i tuoi dati su un altro dispositivo è più semplice usare “$sync”: non serve nessun file.';
  }

  @override
  String get settingsResetEndsSync =>
      'La sincronizzazione termina su questo dispositivo. Gli altri tuoi dispositivi conservano ciò che hanno.';

  @override
  String get backupUndoConfirm => 'Annulla il ripristino';

  @override
  String get discordStatus => 'Stato Discord';

  @override
  String get discordStatusLine =>
      'Per mostrare agli amici su Discord cosa guardi';

  @override
  String get forYou => 'Per te';

  @override
  String get forYouLine =>
      'Una riga nella Home, scelta in base a ciò che guardi e ai tuoi segnalibri';

  @override
  String get notInterested => 'Non mi interessa';

  @override
  String accountPageHelpOpen(String service) {
    return 'Apri la pagina di $service e autorizza SkyStream.';
  }

  @override
  String get accountPageHelpTv =>
      'Scansiona il codice QR con il telefono, oppure vai all\'indirizzo da qualsiasi dispositivo. Poi autorizza SkyStream.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Non si è aperto nessun browser. Vai su $address da qualsiasi dispositivo.';
  }

  @override
  String get accountTmdbKeeps =>
      'La tua watchlist e le tue valutazioni restano su TMDB.';

  @override
  String get tmdbWatchlist => 'Watchlist TMDB';

  @override
  String get tmdbWatchlistAdd => 'Aggiungi alla watchlist TMDB';

  @override
  String get tmdbWatchlistRemove => 'Rimuovi dalla watchlist TMDB';

  @override
  String get tmdbWatchlistEmpty =>
      'Per aggiungere un titolo, scegli “Aggiungi alla watchlist TMDB” nel suo menu.';

  @override
  String get tmdbRate => 'Valuta su TMDB';

  @override
  String get tmdbRatingRemove => 'Rimuovi valutazione';

  @override
  String get tmdbRatingRemoved => 'Valutazione rimossa';

  @override
  String tmdbStars(int count) {
    return '$count su 10 stelle';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Ora c\'è tutto';

  @override
  String get importNewsNotThisTime => 'Non ha funzionato neanche questa volta';

  @override
  String get importNewsStartsAnew =>
      'Ora SkyStream si riavvia per mostrare ciò che è stato trasferito.';

  @override
  String get titleOfflineSaved => 'Offline · i tuoi download';

  @override
  String get server => 'Server';

  @override
  String get serverLineOurs =>
      'La sincronizzazione e le visioni di gruppo passano dal server di SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'La sincronizzazione e le visioni di gruppo passano da $server';
  }

  @override
  String get serverLineNone =>
      'Per la sincronizzazione e le visioni di gruppo: un server tuo';

  @override
  String get serverHelp =>
      'SkyStream cifra tutto prima che lasci questo dispositivo. Se non vuoi usare il server di SkyStream, puoi metterne online uno tuo gratis.';

  @override
  String get serverGuide => 'Come crearne uno';

  @override
  String get serverUse => 'Usa questo server';

  @override
  String get serverUseOurs => 'Usa il server di SkyStream';

  @override
  String get serverWantsHttps =>
      'Fuori dalla rete di casa l\'indirizzo deve iniziare con https://.';

  @override
  String get serverNotReached =>
      'Il server non risponde. Controlla l\'indirizzo e la connessione.';

  @override
  String get serverOther =>
      'A questo indirizzo c\'è qualcosa, ma non un server per SkyStream.';

  @override
  String get serverUnready =>
      'Questo server non è configurato del tutto oppure è troppo vecchio. Esegui di nuovo la sua installazione sul computer.';

  @override
  String get serverMoveTitle =>
      'Lasciare la sincronizzazione attuale di questo dispositivo?';

  @override
  String get serverMoveBody =>
      'Questo dispositivo inizia una nuova sincronizzazione sull\'altro server. Ciò che contiene resta. Gli altri tuoi dispositivi continuano insieme senza di esso. Aggiungili poi alla nuova sincronizzazione.';

  @override
  String syncAskServer(String server) {
    return 'La sincronizzazione degli altri dispositivi passa dal server $server, non da quello di SkyStream. Da quel momento anche questo dispositivo userà quel server, pure per le visioni di gruppo.';
  }

  @override
  String get syncAskServerOurs =>
      'La sincronizzazione degli altri dispositivi passa dal server di SkyStream. Da quel momento questo dispositivo tornerà a usarlo, anche per le visioni di gruppo.';

  @override
  String syncOtherServer(String server) {
    return 'Se l\'altro dispositivo usa un altro server, scegli prima lo stesso qui, in “$server”.';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Se scrivi il codice, inserisci prima là, in “$row”, questo server: $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Connettersi a $server?';
  }

  @override
  String get partyAskBody =>
      'Questa visione di gruppo non è sul server di SkyStream, ma su uno che qualcuno gestisce per conto proprio. Chi lo gestisce vede il tuo indirizzo Internet e quando ci sei, ma non titoli, nomi o messaggi. Continua solo se sai chi ti ha invitato.';

  @override
  String partyOn(String server) {
    return 'Questa visione di gruppo è sul server $server.';
  }

  @override
  String get partyInviteLine =>
      'Manda l\'invito agli altri o fai scansionare loro l\'immagine. Il solo codice non basta.';

  @override
  String get partyInviteCopy => 'Copia invito';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Guarda $title con me su SkyStream. Apri questo link, oppure apri Impostazioni in SkyStream, scegli “Partecipa con un codice” e incollalo lì: $link';
  }

  @override
  String get partyPasteInvitation =>
      'Se il gruppo è su un server proprio, incolla qui l\'invito completo.';

  @override
  String get partyTryOurs => 'Cerca sul server di SkyStream';

  @override
  String get titleDownloadOnMobileData => 'Stai usando i dati mobili.';
}
