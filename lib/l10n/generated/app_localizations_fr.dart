// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => 'SkyStream';

  @override
  String get languageName => 'Français';

  @override
  String get home => 'Accueil';

  @override
  String get search => 'Recherche';

  @override
  String get explore => 'Explorer';

  @override
  String get exploreAnime => 'Explorer les animes';

  @override
  String get library => 'Bibliothèque';

  @override
  String get settings => 'Paramètres';

  @override
  String get extensions => 'Extensions';

  @override
  String get retry => 'Réessayer';

  @override
  String get factoryReset => 'Tout réinitialiser';

  @override
  String get startupError => 'Erreur de démarrage';

  @override
  String get general => 'Général';

  @override
  String get recordWatchHistory => 'Historique de lecture';

  @override
  String get fullScreenMode => 'Plein écran';

  @override
  String get defaultHomeScreen => 'Écran d\'accueil par défaut';

  @override
  String get player => 'Lecteur';

  @override
  String get defaultPlayer => 'Lecteur par défaut';

  @override
  String get leftGesture => 'Geste gauche';

  @override
  String get rightGesture => 'Geste droit';

  @override
  String get doubleTapToSeek => 'Double tape pour avancer/reculer';

  @override
  String get swipeToSeek => 'Glisser pour avancer/reculer';

  @override
  String get seekDuration => 'Durée de saut';

  @override
  String get defaultResizeMode => 'Mode de redimensionnement par défaut';

  @override
  String get hardwareDecoding => 'Décodage matériel';

  @override
  String get network => 'Réseau';

  @override
  String get dnsOverHttps => 'DNS via HTTPS';

  @override
  String get dohProvider => 'Fournisseur DoH';

  @override
  String get githubProxy => 'Proxy GitHub';

  @override
  String get githubProxySubtitle =>
      'Faire transiter les téléchargements d\'extensions par jsDelivr pour contourner les blocages du FAI.';

  @override
  String get manageExtensions => 'Gérer les extensions';

  @override
  String get resetDataKeepExtensions =>
      'Réinitialiser les données (conserver les extensions)';

  @override
  String get developer => 'Développeur';

  @override
  String get developerOptions => 'Options développeur';

  @override
  String get about => 'À propos';

  @override
  String get version => 'Version';

  @override
  String get openSourceLicences => 'Licences open source';

  @override
  String get openSourceLicencesSubtitle =>
      'SkyStream est un logiciel libre sous licence GNU GPL v3';

  @override
  String get appLegalese =>
      'Copyright © 2025–2026 les contributeurs de SkyStream.\nSkyStream est un logiciel libre : vous pouvez le redistribuer et le modifier selon les termes de la Licence publique générale GNU, version 3. Il est fourni SANS AUCUNE GARANTIE. Son code source se trouve sur github.com/akashdh11/skystream.';

  @override
  String get enabled => 'Activé';

  @override
  String get disabled => 'Désactivé';

  @override
  String get discord => 'Discord';

  @override
  String get discordSubtitle => 'Rejoignez notre serveur';

  @override
  String get telegram => 'Telegram';

  @override
  String get telegramSubtitle => 'Rejoignez notre chaîne';

  @override
  String developedBy(String name) {
    return 'Développé par $name';
  }

  @override
  String get system => 'Système';

  @override
  String get dark => 'Sombre';

  @override
  String get light => 'Clair';

  @override
  String get later => 'Plus tard';

  @override
  String get updateNow => 'Mettre à jour maintenant';

  @override
  String get save => 'Enregistrer';

  @override
  String get cancel => 'Annuler';

  @override
  String get close => 'Fermer';

  @override
  String get delete => 'Supprimer';

  @override
  String get viewDetails => 'Voir les détails';

  @override
  String get clearAll => 'Tout effacer';

  @override
  String get all => 'Tout';

  @override
  String get none => 'Aucun';

  @override
  String get confirmDownload => 'Confirmer le téléchargement';

  @override
  String get downloadNow => 'Télécharger maintenant';

  @override
  String get downloadUnavailable => 'Téléchargement indisponible';

  @override
  String get selectAnotherSource => 'Sélectionner une autre source';

  @override
  String get watchHistoryCleared => 'Historique de lecture effacé';

  @override
  String get downloadingUpdate => 'Téléchargement de la mise à jour…';

  @override
  String updateAvailableTag(String tag) {
    return 'Mise à jour disponible : $tag';
  }

  @override
  String get selectProviderToStart =>
      'Sélectionnez un fournisseur pour commencer à regarder';

  @override
  String get continueWatching => 'Continuer à regarder';

  @override
  String get noInternetConnection => 'Pas de connexion Internet';

  @override
  String get goToDownloads => 'Aller aux téléchargements';

  @override
  String get selectProvider => 'Sélectionner le fournisseur';

  @override
  String get searchHint => 'Rechercher des films, séries…';

  @override
  String get recentSearches => 'Recherches récentes';

  @override
  String removeFromSearchHistory(String query) {
    return 'Supprimer « $query » de l\'historique de recherche';
  }

  @override
  String get noResultsFound => 'Aucun résultat trouvé.';

  @override
  String get popularMovies => 'Films populaires';

  @override
  String get popularTVShows => 'Séries populaires';

  @override
  String get newMovies => 'Nouveaux films';

  @override
  String get newTVShows => 'Nouvelles séries';

  @override
  String get featuredMovies => 'Films en vedette';

  @override
  String get featuredTVShows => 'Séries en vedette';

  @override
  String get downloads => 'Téléchargements';

  @override
  String get bookmarks => 'Favoris';

  @override
  String get noDownloadsYet => 'Aucun téléchargement pour le moment';

  @override
  String get deleteAll => 'Tout supprimer';

  @override
  String get completed => 'Terminé';

  @override
  String get statusFinished => 'Terminé';

  @override
  String get statusFailed => 'Échoué';

  @override
  String get statusCanceled => 'Annulé';

  @override
  String get statusPaused => 'En pause';

  @override
  String get language => 'Langue';

  @override
  String get english => 'Anglais';

  @override
  String get hindi => 'Hindi';

  @override
  String get kannada => 'Kannada';

  @override
  String get unknown => 'Inconnu';

  @override
  String get on => 'Allumé';

  @override
  String get off => 'Éteint';

  @override
  String get resetDataSubtitle =>
      'Effacer les paramètres, les favoris et l\'historique, garder les extensions';

  @override
  String get factoryResetSubtitle =>
      'Supprimer toutes les données, paramètres et extensions';

  @override
  String get developerOptionsSubtitle => 'Outils de débogage et lecture locale';

  @override
  String get loading => 'Chargement…';

  @override
  String get sec => 'sec';

  @override
  String get min => 'min';

  @override
  String playerRewindSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Reculer de $count secondes',
      one: 'Reculer de $count seconde',
    );
    return '$_temp0';
  }

  @override
  String playerForwardSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Avancer de $count secondes',
      one: 'Avancer de $count seconde',
    );
    return '$_temp0';
  }

  @override
  String get builtInPlayer => 'Lecteur intégré';

  @override
  String get customNotSet => 'Personnalisé (non défini)';

  @override
  String get left => 'Gauche';

  @override
  String get right => 'Droit';

  @override
  String size(int size) {
    return 'Taille : $size';
  }

  @override
  String get background => 'Arrière-plan';

  @override
  String get customDohUrlLabel => 'URL DoH personnalisée';

  @override
  String get enterCustomDohUrl => 'Entrez votre URL DoH';

  @override
  String get resetDataDialogTitle => 'Réinitialiser les données ?';

  @override
  String get resetDataDialogContent =>
      'Les paramètres, les favoris et l\'historique seront effacés. Vos extensions installées ne seront PAS supprimées.';

  @override
  String get factoryResetDialogTitle => 'Tout réinitialiser ?';

  @override
  String get factoryResetDialogContent =>
      'TOUT sera supprimé : favoris, historique, paramètres et TOUTES les extensions. Cette action est irréversible.';

  @override
  String get synopsis => 'Synopsis';

  @override
  String get noDescription => 'Aucune description disponible.';

  @override
  String get videoAlreadyDownloadedPrompt =>
      'Cette vidéo est déjà téléchargée. Que souhaitez-vous faire ?';

  @override
  String get playNow => 'Lire maintenant';

  @override
  String get upNext => 'À suivre';

  @override
  String get no => 'Non';

  @override
  String get downloadPaused => 'Téléchargement en pause';

  @override
  String get downloading => 'Téléchargement';

  @override
  String get speed => 'Vitesse';

  @override
  String get remaining => 'Restant';

  @override
  String get resume => 'Reprendre';

  @override
  String get pause => 'Pause';

  @override
  String get subtitles => 'Sous-titres';

  @override
  String get options => 'Options';

  @override
  String get noSubtitlesFound => 'Aucune piste de sous-titres trouvée';

  @override
  String get playbackSpeed => 'Vitesse de lecture';

  @override
  String get resetDelay => 'Réinitialiser le délai';

  @override
  String get resetToDefault => 'Réinitialiser';

  @override
  String get fontSize => 'Taille de police';

  @override
  String get textColor => 'Couleur du texte';

  @override
  String get backgroundColor => 'Couleur d\'arrière-plan';

  @override
  String get searchSubtitleNameHint => 'Rechercher un nom de sous-titre…';

  @override
  String removeRepoConfirm(String repoName) {
    return 'Supprimer $repoName ?';
  }

  @override
  String get addRepository => 'Ajouter un dépôt';

  @override
  String get installed => 'Installé';

  @override
  String get repositories => 'Dépôts';

  @override
  String get install => 'Installer';

  @override
  String installFromThisRepositoryTitle(String pluginName) {
    return 'Installer $pluginName depuis ce dépôt ?';
  }

  @override
  String installFromThisRepositoryMessage(
    String source,
    String version,
    String repoName,
  ) {
    return 'Votre copie vient de $source. La version $version de $repoName va la remplacer, et ses mises à jour viendront ensuite uniquement de $repoName.';
  }

  @override
  String get error => 'Erreur';

  @override
  String get ok => 'OK';

  @override
  String get movies => 'Films';

  @override
  String get series => 'Séries';

  @override
  String get anime => 'Animes';

  @override
  String get liveStreams => 'TV en direct';

  @override
  String get debug => 'DÉBOGAGE';

  @override
  String get startOver => 'Recommencer';

  @override
  String get goBack => 'Retour';

  @override
  String get restartApp => 'Redémarrer l\'application';

  @override
  String get resolving => 'Résolution…';

  @override
  String get downloaded => 'Téléchargé';

  @override
  String get download => 'Télécharger';

  @override
  String get streamUrl => 'URL du flux';

  @override
  String get play => 'Lire';

  @override
  String pausedAt(String time) {
    return 'En pause à $time';
  }

  @override
  String get confirmClearHistory =>
      'Êtes-vous sûr de vouloir supprimer tous les éléments de votre historique ?';

  @override
  String seasonWithNumber(Object number) {
    return 'Saison $number';
  }

  @override
  String get starting => 'Démarrage…';

  @override
  String percentWatched(int percent) {
    return '$percent% visionné';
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
  String get debugTools => 'Outils de débogage';

  @override
  String get playLocalVideo => 'Lire un fichier vidéo local';

  @override
  String get playLocalVideoSubtitle => 'Lire une vidéo depuis l\'appareil';

  @override
  String get streamUrlSubtitle => 'Lire depuis une URL réseau';

  @override
  String get streamTorrent => 'Lire un torrent';

  @override
  String get streamTorrentSubtitle => 'Sélectionner un fichier torrent local';

  @override
  String get enterVideoUrlHint =>
      'Entrez l\'URL de la vidéo (http, magnet, etc.)';

  @override
  String get networkStream => 'Flux Réseau';

  @override
  String removedFromHistory(String title) {
    return '$title supprimé de l\'historique';
  }

  @override
  String get custom => 'Personnalisé';

  @override
  String get removeFromHistory => 'Supprimer de l\'historique';

  @override
  String get live => 'DIRECT';

  @override
  String get volume => 'Volume';

  @override
  String get decrease => 'Diminuer';

  @override
  String get increase => 'Augmenter';

  @override
  String get brightness => 'Luminosité';

  @override
  String get fit => 'Adapter';

  @override
  String get zoom => 'Zoom';

  @override
  String get stretch => 'Étirer';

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
    return 'Sélectionner une source pour $playerName';
  }

  @override
  String get goToExtensions => 'Aller aux extensions';

  @override
  String get availableSources => 'Sources disponibles';

  @override
  String get seasons => 'Saisons';

  @override
  String get episodes => 'Épisodes';

  @override
  String get selectSourceToPlay =>
      'Choisissez une source dans « Sources disponibles » pour lancer la lecture.';

  @override
  String episodeCountOnly(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString Épisodes',
      one: '$countString Épisode',
    );
    return '$_temp0';
  }

  @override
  String get noEpisodesFound => 'Aucun épisode trouvé';

  @override
  String get local => 'Local';

  @override
  String get remote => 'Distant';

  @override
  String get torrent => 'Torrent';

  @override
  String get unlock => 'Déverrouiller';

  @override
  String get lock => 'Verrouiller';

  @override
  String get sources => 'Sources';

  @override
  String get tracks => 'Pistes';

  @override
  String get content => 'Contenu';

  @override
  String get stats => 'Stats';

  @override
  String get resize => 'Redimensionner';

  @override
  String get next => 'Suivant';

  @override
  String get previous => 'Précédent';

  @override
  String get pip => 'PiP';

  @override
  String get rotate => 'Pivoter';

  @override
  String get windowed => 'Fenêtré';

  @override
  String get fullscreen => 'Plein écran';

  @override
  String get movieDetails => 'Détails du Film';

  @override
  String get showDetails => 'Détails de la série';

  @override
  String get tagline => 'Slogan';

  @override
  String get status => 'Statut';

  @override
  String get releaseDate => 'Date de Sortie';

  @override
  String get firstAirDate => 'Première Diffusion';

  @override
  String get originalLanguage => 'Langue Originale';

  @override
  String get originCountry => 'Pays d\'Origine';

  @override
  String get budgetLabel => 'Budget';

  @override
  String get revenueLabel => 'Revenu';

  @override
  String get paused => 'En pause';

  @override
  String get watched => 'Vu';

  @override
  String get watching => 'En cours';

  @override
  String get lastWatched => 'Dernière lecture';

  @override
  String get movie => 'Film';

  @override
  String get director => 'Réalisateur';

  @override
  String get creator => 'Créateur';

  @override
  String get showMore => 'Voir plus';

  @override
  String get showLess => 'Voir moins';

  @override
  String get viewAll => 'Tout voir';

  @override
  String get serverError => 'Erreur serveur. Veuillez réessayer plus tard.';

  @override
  String get generalError =>
      'Quelque chose s\'est mal passé. Veuillez réessayer.';

  @override
  String get skip => 'Passer';

  @override
  String get skipIntro => 'Passer l\'intro';

  @override
  String get skipOutro => 'Passer le générique';

  @override
  String get skipRecap => 'Passer le résumé';

  @override
  String get goLive => 'Revenir au direct';

  @override
  String get dismiss => 'Fermer';

  @override
  String get trying => 'Essai';

  @override
  String get failed => 'Échoué';

  @override
  String get selected => 'Sélectionné';

  @override
  String get playing => 'Lecture';

  @override
  String get pending => 'En attente';

  @override
  String get openSubtitles => 'OpenSubtitles';

  @override
  String get subDl => 'SubDL';

  @override
  String get subSource => 'SubSource';

  @override
  String get unmeteredQualityPreference =>
      'Préférence de qualité Wi-Fi et filaire';

  @override
  String get mobileQualityPreference => 'Préférence de qualité mobile';

  @override
  String get anyNoPreference => 'Toutes (pas de préférence)';

  @override
  String get accounts => 'Comptes';

  @override
  String get connectionFailed => 'La connexion a échoué';

  @override
  String get username => 'Nom d\'utilisateur';

  @override
  String get password => 'Mot de passe';

  @override
  String get apiKey => 'Clé API';

  @override
  String get email => 'E-mail';

  @override
  String get openSubtitlesAuthSubtitle =>
      'Entrez vos identifiants pour des limites plus élevées et des sous-titres sans publicité.';

  @override
  String get subDlAuthSubtitle =>
      'Entrez votre clé API SubDL directement ou récupérez-la via vos identifiants.';

  @override
  String get subSourceAuthSubtitle =>
      'SubSource fonctionne par défaut, mais vous pouvez ajouter une clé API officielle pour plus de fiabilité.';

  @override
  String get qualityNotGuaranteed =>
      'La qualité n\'est pas garantie. Les sources sont triées selon cette préférence, et une source qui propose plusieurs qualités est lue dans celle-ci ou dans la plus proche en dessous. La lecture dépend de ce que le fournisseur propose réellement.';

  @override
  String get keepSourcesOriginalOrder => 'Garder l\'ordre original des sources';

  @override
  String get openLink => 'Ouvrir le lien';

  @override
  String get diagnostics => 'Diagnostics';

  @override
  String get viewLogs => 'Voir les journaux';

  @override
  String get viewLogsSubtitle =>
      'Afficher l\'activité et les erreurs de l\'application';

  @override
  String get clearCache => 'Vider le cache des images et des vidéos';

  @override
  String get clearCacheSubtitle =>
      'Libère l\'espace occupé par les images et les vidéos en cache';

  @override
  String get clearCacheDialogTitle => 'Vider le cache ?';

  @override
  String get clearCacheDialogContent =>
      'Les images et les fichiers vidéo en cache seront supprimés. Vos téléchargements, vos paramètres, votre historique et vos extensions restent.';

  @override
  String get clearCacheNow => 'Vider le cache';

  @override
  String get cacheCleared => 'Cache vidé';

  @override
  String get calculating => 'Calcul…';

  @override
  String get playerControls => 'Commandes du lecteur';

  @override
  String get playerControlsSubtitle =>
      'Afficher ou masquer les boutons du lecteur';

  @override
  String get showPip => 'Bouton Image dans l\'image';

  @override
  String get showResize => 'Bouton de redimensionnement';

  @override
  String get showRotate => 'Bouton de rotation';

  @override
  String get showPlaybackSpeed => 'Bouton de vitesse de lecture';

  @override
  String get showVolume => 'Bouton de volume';

  @override
  String get showEpisodeNavigation => 'Boutons épisode précédent / suivant';

  @override
  String get playerNothingToPlay => 'Rien à lire.';

  @override
  String playerCouldNotLoadSources(String error) {
    return 'Impossible de charger les sources : $error';
  }

  @override
  String get playerResolutionCancelled => 'Annulé.';

  @override
  String get playerNoStreamsFound => 'Aucune source trouvée.';

  @override
  String get playerDrmWidevine =>
      'Cette source utilise le DRM Widevine, qui exige un module de licence que ce lecteur n\'a pas.';

  @override
  String get playerDrmPlayReady =>
      'Cette source utilise le DRM PlayReady, qui exige un module de licence que ce lecteur n\'a pas.';

  @override
  String get playerDrmLicenceServer =>
      'Cette source a besoin d\'une clé de déchiffrement, et le serveur de licences n\'en a fourni aucune utilisable.';

  @override
  String get playerDrmUnknown =>
      'Cette source est chiffrée et aucune clé de déchiffrement utilisable n\'a été fournie.';

  @override
  String playerPlaybackFailed(String error) {
    return 'Échec de la lecture : $error';
  }

  @override
  String playerNoSourcesPlayable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aucune des $count sources n\'a pu être lue.',
      one: 'La seule source n\'a pas pu être lue.',
    );
    return '$_temp0';
  }

  @override
  String playerNoSourcesPlayableWithReason(int count, String reason) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aucune des $count sources n\'a pu être lue : $reason',
      one: 'La seule source n\'a pas pu être lue : $reason',
    );
    return '$_temp0';
  }

  @override
  String get playerPreparingTorrent => 'Préparation du torrent…';

  @override
  String playerTorrentPeers(
    int connected,
    int total,
    String speed,
    String loaded,
  ) {
    return '$connected/$total pairs · $speed · $loaded téléchargés';
  }

  @override
  String get playerReasonTorrentNotPrepared =>
      'le torrent n\'a pas pu être préparé';

  @override
  String get playerReasonNoPlayableAddress =>
      'la source n\'a aucune adresse lisible';

  @override
  String get playerReasonLiveFeedDropped =>
      'le direct s\'est interrompu plusieurs fois';

  @override
  String get playerReasonStreamEndedEarly =>
      'la vidéo s\'est terminée trop tôt';

  @override
  String get playerReasonPlaybackError => 'erreur de lecture';

  @override
  String get playerReasonSourceStoppedResponding =>
      'la source a cessé de répondre';

  @override
  String get playerReasonSourceNeverStarted => 'la source n\'a jamais démarré';

  @override
  String get playerReasonNetworkDropped => 'le réseau a été coupé';

  @override
  String get playerSourceReachable => 'Accessible';

  @override
  String get playerReasonStreamEndedBeforePlaying =>
      'la vidéo s\'est terminée avant de commencer';

  @override
  String playerFinished(String title) {
    return 'Vous avez terminé « $title »';
  }

  @override
  String get playerReconnecting => 'Reconnexion…';

  @override
  String get playerWaitingForNetwork => 'En attente du réseau…';

  @override
  String get torrentStats => 'Stats du torrent';

  @override
  String get original => 'Original';

  @override
  String playerTrackNumber(int id) {
    return 'Piste $id';
  }

  @override
  String get subtitleDelay => 'Délai des sous-titres';

  @override
  String get playerSourceRestoredPrevious =>
      'Cette source n\'a pas pu être lue. Retour à la précédente.';

  @override
  String get playerTorrentFileNotReady =>
      'Ce fichier n\'est pas encore prêt à être lu.';

  @override
  String get torrentFiles => 'Fichiers du torrent';

  @override
  String get audio => 'Audio';

  @override
  String get noAudioTracksReported => 'Aucune piste audio signalée';

  @override
  String get loadSubtitleFile => 'Charger un fichier de sous-titres';

  @override
  String get searchSubtitlesOnline => 'Rechercher en ligne';

  @override
  String get subtitleLanguage => 'Langue des sous-titres';

  @override
  String subtitleSearchFailed(String error) {
    return 'Échec de la recherche : $error';
  }

  @override
  String get subtitleSearchPrompt =>
      'Recherchez un titre pour trouver ses sous-titres.';

  @override
  String get noSubtitlesFoundTryAnother =>
      'Aucun sous-titre trouvé. Essayez un autre titre ou une autre langue, ou vérifiez la connexion.';

  @override
  String get seedsPeers => 'Seeders / Pairs';

  @override
  String get subtitleAppearanceNote =>
      'Les changements s\'appliquent aussitôt. Pendant la lecture, vous pouvez aussi les faire depuis Style des sous-titres, dans l\'onglet Sous-titres du lecteur.';

  @override
  String get textSize => 'Taille du texte';

  @override
  String get subtitleTextColour => 'Couleur du texte';

  @override
  String get resetSubtitleAppearance =>
      'Réinitialiser l\'apparence des sous-titres';

  @override
  String get resetSubtitleAppearanceSubtitle =>
      'Retour au texte blanc en taille 22';

  @override
  String get subtitlePreviewSample =>
      'Dès août, Zoé fête ça à l\'hôtel de sa sœur';

  @override
  String get colorWhite => 'Blanc';

  @override
  String get colorYellow => 'Jaune';

  @override
  String get colorCyan => 'Cyan';

  @override
  String get colorGreen => 'Vert';

  @override
  String get colorMagenta => 'Magenta';

  @override
  String get colorRed => 'Rouge';

  @override
  String get colorBlack => 'Noir';

  @override
  String get colorDarkGrey => 'Gris foncé';

  @override
  String get subtitleStyle => 'Style des sous-titres';

  @override
  String get subtitleBackgroundOpacity => 'Opacité de l\'arrière-plan';

  @override
  String get subtitleOutline => 'Contour';

  @override
  String get subtitleOutlineNone => 'Aucun';

  @override
  String get subtitleOutlineThin => 'Fin';

  @override
  String get subtitleOutlineNormal => 'Normal';

  @override
  String get subtitleOutlineThick => 'Épais';

  @override
  String get subtitlePosition => 'Position';

  @override
  String get subtitlePositionBottom => 'En bas';

  @override
  String subtitlePositionRaised(int percent) {
    return '+$percent %';
  }

  @override
  String get subtitleBold => 'Gras';

  @override
  String get subtitleFont => 'Police';

  @override
  String get subtitleFontDefault => 'Par défaut';

  @override
  String get subtitleFontSerif => 'Avec empattements';

  @override
  String get subtitleFontMonospace => 'À chasse fixe';

  @override
  String get subtitleTextOpacity => 'Opacité du texte';

  @override
  String subtitlePercent(int percent) {
    return '$percent %';
  }

  @override
  String get subtitleEncoding => 'Encodage';

  @override
  String get subtitleEncodingAuto => 'Auto';

  @override
  String get subtitleEncodingCentralEuropean => 'Europe centrale';

  @override
  String get subtitleEncodingCyrillic => 'Cyrillique';

  @override
  String get subtitleEncodingWestern => 'Occidental';

  @override
  String get subtitleEncodingGreek => 'Grec';

  @override
  String get subtitleEncodingTurkish => 'Turc';

  @override
  String get subtitleEncodingHebrew => 'Hébreu';

  @override
  String get subtitleEncodingArabic => 'Arabe';

  @override
  String get subtitleEncodingBaltic => 'Balte';

  @override
  String get subtitleEncodingVietnamese => 'Vietnamien';

  @override
  String get stepperDecrease => 'Diminuer';

  @override
  String get stepperIncrease => 'Augmenter';

  @override
  String get playerNowPlaying => 'En cours de lecture';

  @override
  String get playerQualityFilterDropped =>
      'Aucune source ne correspond à votre préférence de qualité : toutes sont affichées.';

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
  String get playerFiles => 'Fichiers';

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
  String get audioDelay => 'Délai audio';

  @override
  String get subtitleSearchTitleFallback =>
      'Aucun résultat pour l\'ID de ce titre. Voici ceux qui correspondent à son nom.';

  @override
  String get subtitleSearchSeasonFallback =>
      'Aucun sous-titre pour cet épisode. Ceux-ci couvrent toute la saison : vérifiez le numéro de l\'épisode dans le nom du fichier.';

  @override
  String get sourcesSearching => 'Recherche dans les scrapers…';

  @override
  String get sourcesEmptyFiltered =>
      'Aucune source ne correspond aux filtres actuels.';

  @override
  String get sourcesEmptyAllFailed =>
      'Tous les scrapers ont échoué. Vérifiez votre connexion ou mettez-les à jour.';

  @override
  String sourcesEmptySomeFailed(int failed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      failed,
      locale: localeName,
      other: '$failed scrapers sur $total ont échoué.',
      one: '$failed scraper sur $total a échoué.',
    );
    return 'Aucune source trouvée. $_temp0';
  }

  @override
  String get sourcesEmptyNothingFound => 'Aucun de vos scrapers n\'a ce titre.';

  @override
  String get subtitleDefault => 'Sous-titres par défaut';

  @override
  String get subtitleDefaultAuto => 'Auto';

  @override
  String get subtitleDefaultAutoDetail =>
      'Une vidéo démarre avec les sous-titres que sa source choisit, de préférence dans votre langue de sous-titres quand la source la propose.';

  @override
  String get subtitleDefaultOffDetail =>
      'Une vidéo démarre sans sous-titres. Vous pouvez toujours en activer dans le menu Sous-titres du lecteur.';

  @override
  String get audioLanguage => 'Langue audio';

  @override
  String get audioLanguageAuto => 'Auto';

  @override
  String get audioLanguageAutoDetail =>
      'Une vidéo démarre avec l\'audio que sa source choisit.';

  @override
  String get networkBuffer => 'Tampon réseau';

  @override
  String playerGettingLinks(String plugin) {
    return 'Recherche de sources dans $plugin…';
  }

  @override
  String get playerSourceChecking => 'Vérification…';

  @override
  String get playerSourceOpening => 'Ouverture…';

  @override
  String get playerSourceNotChecked => 'Non vérifiée';

  @override
  String get playerReasonNoAnswer => 'aucune réponse du lien';

  @override
  String get playerSourceUnplayable => 'Illisible';

  @override
  String get playerSourceCannotSeek => 'Saut impossible';

  @override
  String get playerSourceNotVideo => 'Pas une vidéo';

  @override
  String get nuvioPlugins => 'Plugins Nuvio';

  @override
  String get stremioAddons => 'Add-ons Stremio';

  @override
  String get addonSourcesSearchTooltip => 'Rechercher dans les sources';

  @override
  String get addonSourcesCloseSearchTooltip => 'Fermer la recherche';

  @override
  String get addonSourcesSearchHint => 'Add-on, fournisseur, qualité…';

  @override
  String get cloudStream => 'CloudStream';

  @override
  String get searchTagSkyStream => 'SkyStream';

  @override
  String get searchTagStremio => 'Stremio';

  @override
  String get searchTagNuvio => 'Nuvio';

  @override
  String get cloudStreamExtensions => 'Extensions CloudStream';

  @override
  String get cloudStreamExtensionsSubtitle =>
      'Installer et gérer les extensions CloudStream (.cs3)';

  @override
  String get cloudStreamOn =>
      'Les fournisseurs des extensions installées apparaissent sur l\'accueil, dans la recherche et dans la liste des fournisseurs.';

  @override
  String get cloudStreamOff =>
      'Désactivé : aucune extension CloudStream n\'est chargée, et leurs fournisseurs sont masqués partout. Rien n\'est désinstallé.';

  @override
  String cloudStreamUpdatesAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mises à jour disponibles',
      one: '$count mise à jour disponible',
    );
    return '$_temp0';
  }

  @override
  String get cloudStreamRemove => 'Supprimer';

  @override
  String cloudStreamProviders(String names) {
    return 'Fournisseurs : $names';
  }

  @override
  String get cloudStreamUpdate => 'Mettre à jour';

  @override
  String cloudStreamUninstalled(String name) {
    return 'Extension $name supprimée';
  }

  @override
  String get clearanceVerify => 'Vérifier';

  @override
  String checksCheckingAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vérification automatique de $count sites…',
      one: 'Vérification automatique de $count site…',
    );
    return '$_temp0';
  }

  @override
  String checksNeedYou(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sites ont besoin de vous',
      one: '$count site a besoin de vous',
    );
    return '$_temp0';
  }

  @override
  String checksCleared(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count vérifiés',
      one: '$count vérifié',
    );
    return '$_temp0';
  }

  @override
  String checksChecking(int count) {
    return '$count en cours';
  }

  @override
  String checksFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count non vérifiables',
      one: '$count non vérifiable',
    );
    return '$_temp0';
  }

  @override
  String checksOpening(String site) {
    return 'Ouverture de la vérification de $site…';
  }

  @override
  String get checksVerifyAll => 'Tout vérifier';

  @override
  String get checksShow => 'Afficher les sites';

  @override
  String get checksHide => 'Masquer les sites';

  @override
  String get checkStateNeedsYou =>
      'Demande une vérification rapide de votre part';

  @override
  String get checkStateCleared => 'Vérifié';

  @override
  String get checkStateSearchingAgain => 'Vérifié · nouvelle recherche…';

  @override
  String get checkStateUnreachable => 'Impossible de joindre le site';

  @override
  String get checkStateBlocked => 'Bloqué par le site ; essayez sans VPN';

  @override
  String checkStateSentElsewhere(String host) {
    return 'Renvoie le navigateur vers $host ; l\'extension a peut-être besoin d\'une mise à jour';
  }

  @override
  String get checkStateStillNotCleared => 'Toujours pas vérifié';

  @override
  String get checkStateOutdated =>
      'Mettez à jour Android System WebView pour passer la vérification de ce site';

  @override
  String get checkStateTooOld =>
      'Le navigateur de cet appareil est trop ancien pour la vérification de ce site';

  @override
  String get checkStateIneffective =>
      'La vérification a réussi, mais ce site refuse encore SkyStream. Réessayez dans quelques minutes.';

  @override
  String get checkStateKeepsAsking =>
      'Ce site redemande sans cesse une vérification. Réessayez plus tard, ou sans VPN.';

  @override
  String get checkUpdateWebView => 'Mettre à jour';

  @override
  String get checkAskAgain => 'Redemander';

  @override
  String get checkQuietNote => 'Pas d\'ouverture automatique';

  @override
  String checkMovedFrom(String site) {
    return 'anciennement $site';
  }

  @override
  String get checkCloudStreamExtension => 'Une extension CloudStream';

  @override
  String checkLineChecking(String site, int seconds) {
    return 'Vérification automatique de $site… $seconds s';
  }

  @override
  String checkLineNeedsYou(String site) {
    return '$site demande une vérification rapide';
  }

  @override
  String get extensionSheetCantShow =>
      'Cette partie ne peut pas encore s\'afficher dans SkyStream.';

  @override
  String get extensionSheetClose => 'Fermer';

  @override
  String get extensionSheetForceClose => 'Forcer la fermeture';

  @override
  String get extensionSheetMore => 'Plus';

  @override
  String extensionSheetError(String error) {
    return 'L\'extension n\'a pas pu faire cela : $error';
  }

  @override
  String get extensionSheetFieldHint => 'Écrivez ici';

  @override
  String get extensionCopied => 'Copié';

  @override
  String get extensionOpenLink => 'Ouvrir le lien';

  @override
  String get swipeAgainToBoost =>
      'Glissez encore vers le haut pour dépasser 100 %';

  @override
  String get showStatusOngoing => 'En cours';

  @override
  String get showStatusCompleted => 'Terminé';

  @override
  String get comingSoon => 'Bientôt disponible';

  @override
  String episodeAirsOn(String date) {
    return 'Diffusion le $date';
  }

  @override
  String seasonNumberAndName(Object number, String name) {
    return 'Saison $number : $name';
  }

  @override
  String castLine(String names) {
    return 'Distribution : $names';
  }

  @override
  String get actorRoleMain => 'Principal';

  @override
  String get actorRoleSupporting => 'Secondaire';

  @override
  String get actorRoleBackground => 'Figurant';

  @override
  String get playerQuality => 'Qualité';

  @override
  String get playerQualityAuto => 'Auto';

  @override
  String playerQualityAutoPlaying(String height) {
    return 'Auto · $height';
  }

  @override
  String get networkBufferAuto => 'Auto (recommandé)';

  @override
  String get networkBufferAutoHint =>
      'Dimensionné pour chaque vidéo selon son débit et la mémoire de cet appareil.';

  @override
  String get devQoeLog => 'Journal QoE';

  @override
  String get devQoeLogSubtitle =>
      'Écrit les temps de lecture dans le journal de l\'application';

  @override
  String get playerGoLive => 'Revenir au direct';

  @override
  String playerBehindLive(String time) {
    return '$time de retard sur le direct';
  }

  @override
  String devDisplayReadout(int width, int height, String ratio) {
    return 'Affichage : $width × $height dp à $ratio×';
  }

  @override
  String get windowMinimize => 'Réduire';

  @override
  String get windowMaximize => 'Agrandir';

  @override
  String get windowRestore => 'Restaurer';

  @override
  String get windowStayOnTop => 'Garder au premier plan';

  @override
  String get menuWindow => 'Fenêtre';

  @override
  String get menuStayOnTop => 'Garder au premier plan';

  @override
  String get menuDisableStayOnTop => 'Ne plus garder au premier plan';

  @override
  String get migrationTitle => 'Mise à jour de votre bibliothèque';

  @override
  String get migrationBody =>
      'Cela n\'arrive qu\'une fois après une mise à jour. Votre historique, vos favoris, vos téléchargements et vos paramètres vous suivent.';

  @override
  String migrationProgress(int step, int steps) {
    return 'Étape $step sur $steps';
  }

  @override
  String get migrationStalled =>
      'La mise à jour de votre bibliothèque n\'a pas abouti les deux dernières fois.';

  @override
  String get storageNewerTitle =>
      'Cette bibliothèque vient d\'une version plus récente de SkyStream';

  @override
  String get storageNewerBody =>
      'Installez la dernière version de SkyStream pour l\'ouvrir. Rien n\'a été modifié sur cet appareil.';

  @override
  String get safeStartNotice =>
      'SkyStream a démarré sans extensions après deux échecs au démarrage.';

  @override
  String get extensionsOffThisLaunch =>
      'Les extensions sont désactivées cette fois-ci, car l\'application n\'a pas démarré correctement. Elles reviendront au prochain démarrage.';

  @override
  String get checkForUpdates => 'Rechercher des mises à jour';

  @override
  String get addAddon => 'Ajouter un add-on';

  @override
  String get switchOn => 'Activer';

  @override
  String get switchOff => 'Désactiver';

  @override
  String get catalogLastCheckFailed =>
      'Échec de la dernière recherche de mises à jour';

  @override
  String get catalogErrorNotARepository =>
      'Cette adresse ne mène pas à un dépôt';

  @override
  String get catalogErrorUnreachable => 'Serveur injoignable';

  @override
  String get catalogErrorNeedsPerson =>
      'Son site demande une vérification : ouvrez-le et validez-la';

  @override
  String get catalogErrorTooLarge => 'C\'est trop volumineux pour être chargé';

  @override
  String get catalogErrorBadArchive =>
      'Le fichier téléchargé n\'est pas un plugin utilisable';

  @override
  String get catalogErrorIncompatible =>
      'Incompatible avec cette version de l\'application';

  @override
  String get catalogErrorAlreadyAdded => 'Déjà ajouté';

  @override
  String get catalogErrorSystemOff => 'Activez d\'abord CloudStream';

  @override
  String get catalogErrorNotListed => 'N\'est plus dans son dépôt';

  @override
  String get catalogErrorNameClash =>
      'Deux de ses scrapers ont le même nom de fichier';

  @override
  String get catalogErrorUnexpected => 'Quelque chose s\'est mal passé';

  @override
  String get repositoryGeneric => 'Dépôt';

  @override
  String get addonGeneric => 'Add-on';

  @override
  String extensionsNewRepositoriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nouveaux dépôts',
      one: '$count nouveau dépôt',
    );
    return '$_temp0';
  }

  @override
  String get searchNoExtensions =>
      'Ajoutez des extensions pour y faire des recherches';

  @override
  String get searchSectionLoadFailed => 'Échec du chargement';

  @override
  String get extensionFailedTimeout => 'Délai de réponse dépassé';

  @override
  String get extensionFailedCheck => 'Son site demande une vérification';

  @override
  String get extensionFailedOffline => 'Connexion impossible';

  @override
  String get extensionCutShort => 'Arrêt avant la réponse';

  @override
  String get titleMissing =>
      'L\'extension de ce titre n\'est pas installée, ou elle est désactivée';

  @override
  String get titleExtensionFailed => 'Son extension n\'a pas pu être chargée';

  @override
  String get titleWaiting => 'En attente du chargement de son extension';

  @override
  String get titleNotDescribed => 'Aucun add-on n\'a pu décrire ce titre';

  @override
  String get noStreamsFound => 'Aucune source trouvée';

  @override
  String get checkingDebrid => 'Vérification debrid…';

  @override
  String get titleNeedsTmdbKey => 'Ce titre nécessite une clé TMDB';

  @override
  String get titleTmdbKeyRefused => 'TMDB a refusé la clé';

  @override
  String get titleNoDetails => 'Aucun détail pour ce titre';

  @override
  String get titleNotLinked =>
      'Cet anime n\'est pas lié à TMDB : impossible de trouver des sources';

  @override
  String get gridEmpty => 'Rien à afficher ici';

  @override
  String get gridLoadFailed => 'Impossible de charger cette liste';

  @override
  String get gridMoreFailed => 'Impossible de charger la suite';

  @override
  String get gridUnavailable => 'Cette liste n\'est pas disponible';

  @override
  String get chooseProvider => 'Choisir un fournisseur';

  @override
  String get homeFirstRunTitle =>
      'Ajoutez un fournisseur pour commencer à regarder';

  @override
  String get homeFirstRunBody =>
      'SkyStream n\'inclut aucun contenu. Ce sont les fournisseurs qui l\'apportent, depuis les dépôts que vous ajoutez.';

  @override
  String get homeStepAddRepository => 'Ajouter un dépôt';

  @override
  String get homeStepInstallProvider => 'Installer un fournisseur';

  @override
  String get homeSelectBody =>
      'Choisissez un fournisseur pour remplir l\'accueil, ou installez-en un depuis Extensions.';

  @override
  String get homeNothingTitle => 'Rien sur l\'accueil';

  @override
  String get homeNothingBody =>
      'Aucun fournisseur n\'est affiché ici. Choisissez-en un, ou trouvez un titre dans Explorer.';

  @override
  String get exploreTitles => 'Explorer les titres';

  @override
  String homeUnavailableTitle(String provider) {
    return '$provider n\'est pas disponible';
  }

  @override
  String get homeUnavailableBody =>
      'Il a peut-être été supprimé ou désactivé, ou n\'a pas pu être chargé. L\'accueil garde ce choix.';

  @override
  String homeLoadFailedTitle(String provider) {
    return 'Impossible de charger $provider';
  }

  @override
  String get youreOffline => 'Vous êtes hors ligne';

  @override
  String get wifiSignInTitle => 'Ce réseau Wi-Fi demande de s\'identifier';

  @override
  String get wifiSignInBody => 'Rien ne se chargera avant l\'identification.';

  @override
  String get wifiSignInOpen => 'Accéder au Wi-Fi';

  @override
  String get wifiSignInNotOpened =>
      'Impossible d\'ouvrir la page d\'identification. Ouvrez les paramètres Wi-Fi de votre appareil.';

  @override
  String homeProviderEmpty(String provider) {
    return '$provider n\'a rien à afficher';
  }

  @override
  String get homeOfflineSaved => 'Hors ligne · titres de la dernière fois';

  @override
  String get homeUpdateFailedSaved =>
      'Non actualisé · titres de la dernière fois';

  @override
  String get homeOneProviderAtATime =>
      'L\'accueil affiche un fournisseur à la fois';

  @override
  String get homeShowNothing => 'Ne rien afficher sur l\'accueil';

  @override
  String get searchProviders => 'Rechercher un fournisseur';

  @override
  String get addToBookmarks => 'Ajouter aux favoris';

  @override
  String get removeFromBookmarks => 'Supprimer des favoris';

  @override
  String get bookmarkAddFailed => 'Impossible d\'ajouter aux favoris';

  @override
  String get moreOptions => 'Plus d\'options';

  @override
  String get keyHintEnter => 'Entrée';

  @override
  String get keyHintDelete => 'Del';

  @override
  String homeSlidePosition(int number, int count) {
    return '$number sur $count';
  }

  @override
  String get homePauseSlideshow => 'Suspendre le diaporama';

  @override
  String get homePlaySlideshow => 'Reprendre le diaporama';

  @override
  String get homeMoreInfo => 'Plus d\'infos';

  @override
  String get viewDetailsAction => 'Voir les détails';

  @override
  String get clearWatchHistoryTitle => 'Effacer l\'historique de lecture ?';

  @override
  String get clearWatchHistoryBody =>
      'Tout ce que vous avez regardé sera supprimé de l\'historique et de Continuer à regarder. Les favoris et les téléchargements restent.';

  @override
  String homeMinutesLeft(int minutes) {
    return 'Reste $minutes min';
  }

  @override
  String get homeLiveChannel => 'Chaîne en direct';

  @override
  String get removeFromHistoryAction => 'Supprimer de l\'historique';

  @override
  String get removeFromTraktAction => 'Supprimer de Trakt';

  @override
  String get syncedFromTrakt => 'Synchronisé depuis Trakt';

  @override
  String removeFromTraktTitle(String title) {
    return 'Supprimer « $title » de Trakt ?';
  }

  @override
  String get removeFromTraktBody =>
      'Sa progression sera supprimée de votre compte Trakt, sur tous les appareils synchronisés avec lui. Votre historique sur cet appareil reste.';

  @override
  String get syncedRemoveFailed => 'Impossible de supprimer de Trakt';

  @override
  String searchResultsFor(String query) {
    return 'Résultats pour « $query »';
  }

  @override
  String get searchScopeAll => 'Tous les fournisseurs';

  @override
  String searchOnlyProvider(String provider) {
    return '$provider uniquement';
  }

  @override
  String get searchClearQuery => 'Effacer la recherche';

  @override
  String get searchChipPending => '…';

  @override
  String get searchChipNone => '· rien';

  @override
  String get searchChipFailed => 'échec';

  @override
  String get searchChipFailedRetry => 'échec · Réessayer';

  @override
  String searchChipCutShortRetry(int count) {
    return '$count · Réessayer';
  }

  @override
  String searchChipLabelResults(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count résultats',
      one: '$count résultat',
    );
    return '$provider, $_temp0';
  }

  @override
  String searchChipLabelSearching(String provider) {
    return '$provider, recherche en cours';
  }

  @override
  String searchChipLabelNone(String provider) {
    return '$provider, rien trouvé';
  }

  @override
  String searchChipLabelFailed(String provider) {
    return '$provider, recherche impossible';
  }

  @override
  String searchChipLabelFailedRetry(String provider) {
    return '$provider, recherche impossible. Réessayer';
  }

  @override
  String searchChipLabelCutShortRetry(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count résultats',
      one: '$count résultat',
    );
    return '$provider, $_temp0 pour le moment. Réessayer';
  }

  @override
  String searchSectionResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count résultats',
      one: '$count résultat',
    );
    return '$_temp0';
  }

  @override
  String get searchTypeLive => 'Direct';

  @override
  String searchHitCaption(String type, String year) {
    return '$type · $year';
  }

  @override
  String get searchIdleTitle => 'Recherchez chez vos fournisseurs';

  @override
  String searchNoResultsFor(String query) {
    return 'Aucun résultat pour « $query »';
  }

  @override
  String get searchAllProviders => 'Rechercher partout';

  @override
  String get searchFailedTitle => 'La recherche n\'a pas fonctionné';

  @override
  String get searchSuggestions => 'Suggestions';

  @override
  String get searchClearRecents => 'Effacer';

  @override
  String get searchClearRecentsTitle => 'Effacer les recherches récentes ?';

  @override
  String get searchClearRecentsBody =>
      'Elles seront aussi effacées de la recherche d\'Explorer.';

  @override
  String searchFillSuggestion(String title) {
    return 'Mettre « $title » dans le champ de recherche';
  }

  @override
  String get clearRecentSearches => 'Effacer les recherches récentes';

  @override
  String get searchBackClears => 'Retour efface la recherche';

  @override
  String get letterGridSpace => 'Espace';

  @override
  String get letterGridBackspace => 'Retour arrière';

  @override
  String get letterGridKeyboard => 'Clavier du système';

  @override
  String get exploreFilters => 'Filtres';

  @override
  String exploreFiltersActive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count actifs',
      one: '$count actif',
    );
    return 'Filtres, $_temp0';
  }

  @override
  String get exploreGenre => 'Genre';

  @override
  String get exploreYear => 'Année';

  @override
  String get exploreRating => 'Note';

  @override
  String get exploreTitleLanguage => 'Langue des titres';

  @override
  String get exploreAnyGenre => 'Tous les genres';

  @override
  String get exploreAnyYear => 'Toutes les années';

  @override
  String get exploreAnyRating => 'Toutes les notes';

  @override
  String exploreRatingAtLeast(int rating) {
    return '$rating étoiles ou plus';
  }

  @override
  String exploreLanguageChip(String language) {
    return 'Langue : $language';
  }

  @override
  String exploreTitleLanguageChip(String language) {
    return 'Titres : $language';
  }

  @override
  String get exploreClear => 'Effacer';

  @override
  String get exploreDone => 'Terminer';

  @override
  String get exploreRemoveFilter => 'Supprimer le filtre';

  @override
  String get exploreTitleRomaji => 'Romaji';

  @override
  String get exploreTitleNative => 'Original';

  @override
  String get exploreTrendingTvShows => 'Séries tendance';

  @override
  String get exploreAiringToday => 'Diffusées aujourd\'hui';

  @override
  String get exploreAnimeTrending => 'Tendances du moment';

  @override
  String get exploreAnimeAiredRecently => 'Débuts récents';

  @override
  String get exploreAnimeTopSeason => 'Le top de la saison';

  @override
  String get exploreAnimeBestLastSeason => 'Le meilleur de la saison dernière';

  @override
  String get exploreNeedsTmdbKey => 'La page Explorer nécessite une clé TMDB';

  @override
  String get exploreNeedsTmdbKeyHint =>
      'Les films et les séries viennent de TMDB. Les animes et Stremio n\'ont pas besoin de clé.';

  @override
  String get exploreRowFailed => 'Impossible de charger cette rangée';

  @override
  String get exploreLoadFailed => 'Impossible de charger Explorer';

  @override
  String exploreRated(String score) {
    return '★ $score';
  }

  @override
  String get titleTmdbUnreachable =>
      'TMDB est injoignable : impossible de trouver des sources';

  @override
  String get sourcesCached => 'En cache';

  @override
  String get sourcesOpensApp => 'Autre appli';

  @override
  String get libraryHistory => 'Historique';

  @override
  String get libraryNoDownloadsHint =>
      'Les films et les épisodes que vous téléchargez se regardent ici, même hors ligne.';

  @override
  String get libraryNoBookmarks => 'Aucun favori pour le moment';

  @override
  String get libraryNoBookmarksHint =>
      'Ajoutez un titre aux favoris depuis sa page et il apparaîtra ici.';

  @override
  String get libraryNoHistory => 'Rien ici pour le moment';

  @override
  String get libraryNoHistoryHint => 'Ce que vous regardez apparaît ici.';

  @override
  String get libraryDownloadsFailed =>
      'Impossible de charger vos téléchargements';

  @override
  String get libraryBookmarksFailed => 'Impossible de charger vos favoris';

  @override
  String get libraryHistoryFailed => 'Impossible de charger votre historique';

  @override
  String get bookmark => 'Favori';

  @override
  String get settingsFullScreenLine =>
      'L\'application remplit l\'écran et le lecteur prend sa présentation TV, pour un ordinateur branché à un téléviseur.';

  @override
  String get settingsGeneralLine =>
      'Langue, écran d\'accueil, historique de lecture';

  @override
  String get settingsSystemDefault => 'Langue du système';

  @override
  String get settingsWatchHistoryOn => 'Remplit « Continuer à regarder »';

  @override
  String get searchChipSiteCheck => 'vérification';

  @override
  String searchChipLabelSiteCheck(String provider) {
    return '$provider, en attente d\'une vérification du site';
  }

  @override
  String get searchCheckStateChecking => 'Vérification automatique…';

  @override
  String get searchCheckStateOpening => 'Ouverture de la vérification…';

  @override
  String get sourcesOpen => 'Ouvrir';

  @override
  String get sourcesPeerToPeer => 'P2P';

  @override
  String extensionFailedBlocked(String host) {
    return '$host a bloqué cette connexion ; essayez sans VPN';
  }

  @override
  String extensionFailedHttp(String host, String status) {
    return '$host a répondu par l\'erreur $status';
  }

  @override
  String get extensionNotHandled => 'Ne gère pas ce type de titre';

  @override
  String sourcesOfSystem(String system) {
    return 'Sources $system';
  }

  @override
  String get sourcesAsking => 'Recherche dans les add-ons…';

  @override
  String get sourcesSearchingLinks => 'Recherche de sources…';

  @override
  String sourcesFromAddons(int links, int addons) {
    String _temp0 = intl.Intl.pluralLogic(
      links,
      locale: localeName,
      other: '$links sources',
      one: '$links source',
    );
    String _temp1 = intl.Intl.pluralLogic(
      addons,
      locale: localeName,
      other: '$addons add-ons',
      one: '$addons add-on',
    );
    return '$_temp0 de $_temp1';
  }

  @override
  String sourcesFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sources trouvées',
      one: '$count source trouvée',
    );
    return '$_temp0';
  }

  @override
  String sourcesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sources',
      one: '$count source',
    );
    return '$_temp0';
  }

  @override
  String sourcesCountUnavailable(int count, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sources',
      one: '$count source',
    );
    String _temp1 = intl.Intl.pluralLogic(
      unavailable,
      locale: localeName,
      other: '$unavailable indisponibles',
      one: '$unavailable indisponible',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String sourcesWorking(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fonctionnent',
      one: '$count fonctionne',
    );
    return '$_temp0';
  }

  @override
  String sourcesWorkingUnavailable(int working, int unavailable) {
    String _temp0 = intl.Intl.pluralLogic(
      working,
      locale: localeName,
      other: '$working fonctionnent',
      one: '$working fonctionne',
    );
    String _temp1 = intl.Intl.pluralLogic(
      unavailable,
      locale: localeName,
      other: '$unavailable indisponibles',
      one: '$unavailable indisponible',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String sourcesUnavailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count indisponibles',
      one: '$count indisponible',
    );
    return '$_temp0';
  }

  @override
  String get sourcesTopPick => 'Meilleur choix';

  @override
  String sourcesReady(int count) {
    return 'Prêtes à lire ($count)';
  }

  @override
  String get sourcesTested => 'Testées';

  @override
  String get sourcesDirect => 'Lien direct';

  @override
  String get sourcesNoneForTitle => 'Aucune source pour ce titre';

  @override
  String get sourcesWaiting => 'En attente…';

  @override
  String sourcesBlocked(int status) {
    return 'Bloquée ($status)';
  }

  @override
  String sourcesNotFound(int status) {
    return 'Introuvable ($status)';
  }

  @override
  String get sourcesUnreachable => 'Injoignable';

  @override
  String get sourcesTimedOut => 'Délai dépassé';

  @override
  String get sourcesClearFilters => 'Effacer les filtres';

  @override
  String get sourcesEmptyNoneOn =>
      'Aucun add-on ni scraper qui trouve des sources n\'est activé. Ajoutez-en un dans Extensions.';

  @override
  String get sourcesEmptyNoId =>
      'Ce titre n\'a pas d\'ID TMDB ni IMDb : impossible de trouver des sources';

  @override
  String get sourcesEmptyNotHandledAddons =>
      'Aucun de vos add-ons n\'a de sources pour ce type de titre.';

  @override
  String get sourcesEmptyNotHandledScrapers =>
      'Aucun de vos scrapers n\'a de sources pour ce type de titre.';

  @override
  String get sourcesEmptyNotHandledBoth =>
      'Aucun de vos add-ons ou scrapers n\'a de sources pour ce type de titre.';

  @override
  String get sourcesEmptyNothingFoundAddons =>
      'Aucun add-on n\'a renvoyé de sources pour ce titre.';

  @override
  String get sourcesEmptyNothingFoundBoth =>
      'Aucun add-on ni scraper n\'a renvoyé de sources pour ce titre.';

  @override
  String get sourcesEmptyAllFailedAddons =>
      'Tous les add-ons ont échoué. Vérifiez votre connexion ou mettez-les à jour.';

  @override
  String get sourcesEmptyAllFailedBoth =>
      'Tous les add-ons et scrapers ont échoué. Vérifiez votre connexion ou mettez vos extensions à jour.';

  @override
  String sourcesEmptySomeFailedAddons(int failed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      failed,
      locale: localeName,
      other: '$failed add-ons sur $total ont échoué.',
      one: '$failed add-on sur $total a échoué.',
    );
    return 'Aucune source trouvée. $_temp0';
  }

  @override
  String sourcesEmptySomeFailedBoth(int failed, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      failed,
      locale: localeName,
      other: '$failed add-ons et scrapers sur $total ont échoué.',
      one: '$failed add-on ou scraper sur $total a échoué.',
    );
    return 'Aucune source trouvée. $_temp0';
  }

  @override
  String get bookmarkRemoved => 'Supprimé des favoris';

  @override
  String get libraryUndo => 'Annuler';

  @override
  String get libraryCantOpen => 'Impossible d\'ouvrir ce titre d\'ici.';

  @override
  String get libraryRemoveFailed => 'Suppression impossible. Réessayez.';

  @override
  String get libraryStillLoading =>
      'Les extensions se chargent encore. Réessayez dans un instant.';

  @override
  String get historyTitle => 'Historique de lecture';

  @override
  String get historyOff =>
      'L\'historique de lecture est désactivé : rien de nouveau n\'est ajouté.';

  @override
  String get libraryDownloadQueue => 'File de téléchargement';

  @override
  String get libraryInProgress => 'En cours';

  @override
  String libraryCountDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString en téléchargement';
  }

  @override
  String libraryCountQueued(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString en file';
  }

  @override
  String libraryCountWaiting(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString en attente';
  }

  @override
  String libraryCountPaused(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString en pause';
  }

  @override
  String libraryCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString en échec';
  }

  @override
  String libraryCountDone(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString terminés',
      one: '$countString terminé',
    );
    return '$_temp0';
  }

  @override
  String get libraryStatusQueued => 'En file d\'attente';

  @override
  String get libraryStatusStarting => 'Démarrage';

  @override
  String get libraryStatusWaiting => 'En attente';

  @override
  String get libraryReasonNoSpace => 'Espace insuffisant';

  @override
  String get libraryReasonConnection => 'Connexion perdue';

  @override
  String get libraryReasonNoAccess => 'Pas d\'accès au dossier';

  @override
  String get libraryReasonLink => 'Le lien ne fonctionne plus';

  @override
  String get libraryReasonNoLink => 'Aucune source trouvée';

  @override
  String get libraryFindsLink => 'Recherche d\'un nouveau lien';

  @override
  String get libraryReasonUnsupported => 'Ce type ne peut pas être enregistré';

  @override
  String get libraryFileGone =>
      'Fichier introuvable. Il a été déplacé ou supprimé.';

  @override
  String get libraryFileOutOfReach =>
      'Dossier inaccessible. La carte ou le disque est-il connecté ?';

  @override
  String libraryEpisodeNamed(String number, String name) {
    return '$number : $name';
  }

  @override
  String get libraryShowEpisodes => 'Afficher les épisodes';

  @override
  String get libraryHideEpisodes => 'Masquer les épisodes';

  @override
  String libraryArrived(String received, String total) {
    return '$received / $total';
  }

  @override
  String libraryArrivedAbout(String received, String total) {
    return '$received / env. $total';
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
    return 'Environ $size';
  }

  @override
  String get settingsGroupPreferences => 'Préférences';

  @override
  String get settingsGroupApp => 'Application';

  @override
  String get settingsSkystreamLine => 'Dépôts et leurs extensions';

  @override
  String get settingsNuvioLine => 'Scrapers qui trouvent des sources';

  @override
  String get settingsStremioLine => 'Catalogues, sources et sous-titres';

  @override
  String get settingsAppLine => 'Options développeur';

  @override
  String get settingsAboutLine => 'Développeur, communauté, version';

  @override
  String get settingsNotSaved =>
      'Choix non enregistré. Il reste actif jusqu\'à la fermeture de l\'application.';

  @override
  String get settingsSkystream => 'Fournisseurs SkyStream';

  @override
  String get settingsApp => 'Données et développement';

  @override
  String sourceNumber(int number) {
    return 'Source $number';
  }

  @override
  String get librarySelect => 'Sélectionner';

  @override
  String librarySelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString sélectionnés',
      one: '$countString sélectionné',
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

    String _temp0 = intl.Intl.pluralLogic(
      selected,
      locale: localeName,
      other: '$selectedString sur $countString sélectionnés',
      one: '$selectedString sur $countString sélectionné',
    );
    return '$_temp0';
  }

  @override
  String get librarySelectAll => 'Tout sélectionner';

  @override
  String get libraryDeselectAll => 'Tout désélectionner';

  @override
  String get libraryCancelSelection => 'Annuler la sélection';

  @override
  String get librarySelectDone => 'Terminer';

  @override
  String get libraryDeleteSelected => 'Supprimer la sélection';

  @override
  String libraryDeleteCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Supprimer ($countString)';
  }

  @override
  String get libraryDeleteOne => 'Supprimer ce téléchargement ?';

  @override
  String libraryDeleteEpisodes(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Supprimer $countString épisodes ?',
      one: 'Supprimer $countString épisode ?',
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
      other: 'Supprimer $countString téléchargements ?',
      one: 'Supprimer $countString téléchargement ?',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteOneBody(String name) {
    return 'Le fichier de « $name » sera supprimé de cet appareil.';
  }

  @override
  String libraryDeleteManyBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ils seront supprimés de cet appareil.',
      one: 'Il sera supprimé de cet appareil.',
    );
    return '$_temp0';
  }

  @override
  String libraryDeleteFrees(String size) {
    return 'Cela libère $size.';
  }

  @override
  String libraryDeletePartBody(String name) {
    return 'La partie déjà téléchargée de « $name » sera supprimée.';
  }

  @override
  String libraryDeletePartsBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Les parties déjà téléchargées seront supprimées.',
      one: 'La partie déjà téléchargée sera supprimée.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveQuestion => 'Supprimer de la liste ?';

  @override
  String libraryRemoveGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Leurs fichiers n\'existent plus.',
      one: 'Son fichier n\'existe plus.',
    );
    return '$_temp0';
  }

  @override
  String libraryRemoveOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Leurs fichiers sont inaccessibles pour le moment : ils restent où ils sont.',
      one: 'Son fichier est inaccessible pour le moment : il reste où il est.',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedOne(String name) {
    return 'Impossible de supprimer « $name »';
  }

  @override
  String libraryRefusedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Impossible de supprimer $count téléchargements',
      one: 'Impossible de supprimer $count téléchargement',
    );
    return '$_temp0';
  }

  @override
  String libraryRefusedBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Leurs fichiers restent où ils sont. Supprimer seulement de la liste ?',
      one: 'Son fichier reste où il est. Supprimer seulement de la liste ?',
    );
    return '$_temp0';
  }

  @override
  String get libraryKeep => 'Conserver';

  @override
  String libraryStayOutOfReach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count téléchargements restent dans la liste. Leurs dossiers sont inaccessibles pour le moment.',
      one:
          '$count téléchargement reste dans la liste. Son dossier est inaccessible pour le moment.',
    );
    return '$_temp0';
  }

  @override
  String libraryStayRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count téléchargements n\'ont pas pu être supprimés et restent dans la liste.',
      one:
          '$count téléchargement n\'a pas pu être supprimé et reste dans la liste.',
    );
    return '$_temp0';
  }

  @override
  String get libraryRemoveLater =>
      'Suppression impossible pour le moment. Réessayez dans un instant.';

  @override
  String get libraryDeleted => 'Suppression effectuée';

  @override
  String get libraryCancelDownload => 'Annuler le téléchargement';

  @override
  String get libraryCancelQuestion => 'Annuler ce téléchargement ?';

  @override
  String libraryCancelBody(String size) {
    return 'La partie déjà téléchargée ($size) sera supprimée.';
  }

  @override
  String get libraryDownloadFailed => 'Échec du téléchargement';

  @override
  String libraryStartFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Impossible de lancer $count téléchargements. Réessayez.',
      one: 'Impossible de lancer le téléchargement. Réessayez.',
    );
    return '$_temp0';
  }

  @override
  String get libraryQueuedHint =>
      'Il démarrera quand un autre téléchargement sera terminé.';

  @override
  String get libraryWaits => 'Il reprendra automatiquement.';

  @override
  String get libraryWaitsNetwork =>
      'Pas de connexion. Il reprendra automatiquement.';

  @override
  String get libraryWaitsBusy =>
      'Le site est occupé. Le téléchargement reprendra automatiquement.';

  @override
  String get libraryOnlyWhileOpen =>
      'Le téléchargement n\'avance que quand SkyStream est ouvert.';

  @override
  String get libraryReasonTooLarge =>
      'Ce disque n\'accepte pas les fichiers de plus de 4 GB';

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
  String get libraryTimeSoon => 'moins d\'une minute';

  @override
  String get libraryPauseAll => 'Tout mettre en pause';

  @override
  String get libraryResumeAll => 'Tout reprendre';

  @override
  String get libraryDownloadAgain => 'Télécharger à nouveau';

  @override
  String get libraryWaitingNetwork => 'Pas de connexion';

  @override
  String get libraryWaitingBusy => 'Site occupé';

  @override
  String libraryTimeLeft(String time) {
    return 'Reste $time';
  }

  @override
  String get playerReasonUnsupported =>
      'ce type de source ne peut pas être lu sur cet appareil';

  @override
  String get homePreviousSlide => 'Titre précédent';

  @override
  String get homeNextSlide => 'Titre suivant';

  @override
  String get bookmarkAdded => 'Ajouté aux favoris';

  @override
  String syncedRemoved(String title) {
    return '« $title » supprimé de Trakt';
  }

  @override
  String get exploreSource => 'Source d\'Explorer';

  @override
  String get exploreSourceMovies => 'Films et séries';

  @override
  String get exploreSourceMoviesFrom => 'Films et séries de TMDB';

  @override
  String get exploreSourceAnimeFrom => 'Animes d\'AniList';

  @override
  String exploreSourceNamed(String source) {
    return 'Source d\'Explorer : $source';
  }

  @override
  String get exploreFilterOn => 'filtre actif';

  @override
  String get searchProvidersNone => 'Aucun fournisseur trouvé';

  @override
  String get homeRefresh => 'Actualiser';

  @override
  String get exploreHeroFailed => 'Impossible de charger ces titres';

  @override
  String get exploreNothingMatches => 'Rien ne correspond à ces filtres';

  @override
  String get exploreNothingHere => 'Rien ici pour le moment';

  @override
  String get settingsGroupAccounts => 'Comptes et réseau';

  @override
  String get settingsLinkElsewhere =>
      'Ouvrez cette adresse sur votre téléphone ou votre ordinateur';

  @override
  String get settingsLinkNotOpened => 'Impossible d\'ouvrir cette adresse';

  @override
  String libraryEpisodeVoice(String episode, String voice) {
    return '$episode ($voice)';
  }

  @override
  String titleEpisodeNumber(int number) {
    return 'Épisode $number';
  }

  @override
  String get titleEpisodeNoName => 'Épisode';

  @override
  String titleEpisodesInRange(String range) {
    return 'Épisodes $range';
  }

  @override
  String titleSpokenRating(String score) {
    return 'Note : $score';
  }

  @override
  String titleSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '$count minute',
    );
    return '$_temp0';
  }

  @override
  String titleSpokenMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Reste $count minutes',
      one: 'Reste $count minute',
    );
    return '$_temp0';
  }

  @override
  String titlePlayerNotInstalled(String player) {
    return '$player n\'est pas installé : la lecture s\'est faite dans le lecteur intégré.';
  }

  @override
  String titlePlayerFailed(String player) {
    return '$player n\'a pas pu ouvrir cette source : la lecture s\'est faite dans le lecteur intégré.';
  }

  @override
  String titlePlayerMayFail(String player) {
    return '$player risque de ne pas lire cette source.';
  }

  @override
  String get sourcesRefresh => 'Actualiser';

  @override
  String get sourcesDetails => 'Détails';

  @override
  String get sourcesDetailsHide => 'Masquer';

  @override
  String sourcesStatusAddons(int count) {
    return 'État des add-ons · $count';
  }

  @override
  String sourcesStatusScrapers(int count) {
    return 'Scrapers Nuvio · $count';
  }

  @override
  String sourcesStatusBoth(int count) {
    return 'Add-ons et scrapers · $count';
  }

  @override
  String sourcesTriedIds(String ids) {
    return 'ID essayés : $ids';
  }

  @override
  String get sourcesCopy => 'Copier';

  @override
  String get sourcesCopied => 'Diagnostics copiés';

  @override
  String get sourcesWhy => 'Pourquoi ?';

  @override
  String get sourcesNoLink => 'Cette source n\'a aucun lien utilisable.';

  @override
  String sourcesOpenFailed(String name) {
    return 'Impossible d\'ouvrir $name.';
  }

  @override
  String get seasonSpecials => 'Spéciaux';

  @override
  String get libraryNoticeRunning => 'Téléchargement';

  @override
  String get libraryNoticeFinished => 'Téléchargé';

  @override
  String get libraryNoticeStopped => 'Arrêté. Ouvrez SkyStream pour continuer.';

  @override
  String playerNameAndState(String name, String state) {
    return '$name : $state';
  }

  @override
  String get watchParty => 'Visionnage en groupe';

  @override
  String get partyStart => 'Lancer un visionnage en groupe';

  @override
  String get partyAbout =>
      'Chaque personne utilise ses propres extensions. Vous partagez la position dans le film, les pauses et la discussion.';

  @override
  String get partyCode => 'Code pour rejoindre le groupe';

  @override
  String get partyShare => 'Partager';

  @override
  String partyInvitation(String title, String code) {
    return 'Regarde $title avec moi sur SkyStream. Ouvre Paramètres, choisis « Rejoindre avec un code » et entre $code.';
  }

  @override
  String get partyHere => 'Qui est là';

  @override
  String get partyInvite => 'Inviter';

  @override
  String get partyChat => 'Discussion';

  @override
  String partyYou(String name) {
    return '$name (vous)';
  }

  @override
  String get partyGuest => 'Anonyme';

  @override
  String get partyHost => 'À l\'organisation';

  @override
  String get partyReady => 'C\'est prêt';

  @override
  String get partyLooking => 'Recherche d\'une source';

  @override
  String get partyNoSource => 'Aucune source trouvée';

  @override
  String get partyAway => 'Pas là pour l\'instant';

  @override
  String get partyTogether => 'Lancer ensemble';

  @override
  String get partyHostStarts => 'La personne qui organise lance le film.';

  @override
  String get partyComeBack => 'Revenir au film';

  @override
  String get partyMissing =>
      'Aucune de vos extensions n\'a ce titre. Choisissez une source vous-même, et sa lecture suivra celle du groupe.';

  @override
  String get partyByHand =>
      'Choisissez une source, et sa lecture suivra celle du groupe.';

  @override
  String get partyEveryone => 'Tout le monde peut mettre en pause';

  @override
  String get partyLeave => 'Quitter le groupe';

  @override
  String get partyName => 'Votre nom';

  @override
  String get partyJoin => 'Rejoindre avec un code';

  @override
  String get partyJoinLine =>
      'Pour regarder avec quelqu\'un qui a lancé un visionnage en groupe';

  @override
  String get partyJoinNow => 'Rejoindre';

  @override
  String get partyCodeWrong =>
      'Un code comporte huit caractères : des lettres et des chiffres.';

  @override
  String get partyConnecting => 'Connexion…';

  @override
  String get partyAgain => 'Reconnexion…';

  @override
  String get partyNotThere =>
      'Aucun groupe n\'a ce code. Le visionnage est peut-être terminé.';

  @override
  String get partyFull => 'Ce groupe est complet.';

  @override
  String get partyTooMany => 'Trop d\'essais. Réessayez dans une heure.';

  @override
  String get partyClosed =>
      'Le visionnage en groupe n\'est pas disponible pour le moment. Réessayez plus tard.';

  @override
  String get partyOffline =>
      'Impossible de joindre le groupe. Vérifiez votre connexion.';

  @override
  String get partyOver => 'Le visionnage en groupe est terminé.';

  @override
  String get partyMessage => 'Message';

  @override
  String get partySend => 'Envoyer';

  @override
  String get partyNoMessages => 'Aucun message pour l\'instant';

  @override
  String partyPaused(String name) {
    return 'Pause pour tout le monde : $name';
  }

  @override
  String get partyYouPaused => 'Vous avez mis en pause pour tout le monde';

  @override
  String partyWaitingFor(String name) {
    return 'On attend $name';
  }

  @override
  String partyWaitingForMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'On attend $count personnes',
      one: 'On attend $count personne',
    );
    return '$_temp0';
  }

  @override
  String partyPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personnes ici',
      one: '$count personne ici',
    );
    return '$_temp0';
  }

  @override
  String get partyOnlyHostPauses =>
      'Seule la personne qui organise peut mettre en pause';

  @override
  String get partyOnlyHostJumps =>
      'Seule la personne qui organise peut reculer ou avancer';

  @override
  String get partyOnlyHostPicks =>
      'Seule la personne qui organise peut choisir ce qu\'on regarde';

  @override
  String get partyGoesOn => 'Vous êtes toujours dans le groupe.';

  @override
  String partySwitch(String title) {
    return 'Passer à $title';
  }

  @override
  String get partyNoSwitch =>
      'Impossible de choisir un autre film pour le moment.';

  @override
  String playerOptionsSubtitles(String track) {
    return 'Options, sous-titres : $track';
  }

  @override
  String get playerSeekBar => 'Barre de progression';

  @override
  String playerSpokenHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count heures',
      one: '$count heure',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '$count minute',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenSeconds(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count secondes',
      one: '$count seconde',
    );
    return '$_temp0';
  }

  @override
  String playerSpokenPlace(String time, String length) {
    return '$time sur $length';
  }

  @override
  String get playerShowControls => 'Afficher les commandes';

  @override
  String get playerNextEpisode => 'Épisode suivant';

  @override
  String playerNextEpisodeIn(int count) {
    return 'À suivre dans $count s';
  }

  @override
  String playerNextStartsAfter(int count) {
    return 'Démarre automatiquement dans $count secondes';
  }

  @override
  String playerNextSkips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Passe $count épisodes fillers',
      one: 'Passe $count épisode filler',
    );
    return '$_temp0';
  }

  @override
  String get settingsNotSavedUndone => 'Choix non enregistré.';

  @override
  String get settingsPlayerLine => 'Gestes, lecture, qualité, boutons';

  @override
  String get settingsPlayerGestures => 'Gestes tactiles';

  @override
  String get settingsPlayerPlayback => 'Lecture';

  @override
  String get settingsPlayerControls => 'Commandes';

  @override
  String get settingsMaximumVolume => 'Volume maximal';

  @override
  String settingsVolumeLouder(int percent) {
    return '$percent % · plus fort que l\'original';
  }

  @override
  String settingsVolumeNoBoost(int percent) {
    return '$percent % · sans amplification';
  }

  @override
  String get settingsMaximumVolumeHelp =>
      'Au-delà de 100 %, le lecteur rend le son plus fort qu\'à l\'enregistrement. Les films au son faible s\'entendent mieux, ceux au son fort peuvent saturer.';

  @override
  String get settingsQualityFilter => 'Mode du filtre de qualité';

  @override
  String get settingsQualityFilterAll => 'Tout afficher (tri seulement)';

  @override
  String get settingsQualityFilterAllLine =>
      'Les sources sont triées selon votre préférence de qualité, mais aucune n\'est masquée.';

  @override
  String get settingsQualityFilterHideBelow =>
      'Masquer les sources sous la préférence';

  @override
  String get settingsQualityFilterHideBelowLine =>
      'Seules les sources de votre qualité préférée ou au-dessus sont affichées. Si aucune ne convient, toutes le sont.';

  @override
  String get settingsQualityFilterHideAbove =>
      'Masquer les sources au-dessus de la préférence';

  @override
  String get settingsQualityFilterHideAboveLine =>
      'Seules les sources de votre qualité préférée ou en dessous sont affichées (économie de données). Si aucune ne convient, toutes le sont.';

  @override
  String get settingsQualityFilterNote =>
      'La préférence de qualité (Wi-Fi / mobile) fixe le seuil de ce filtre.';

  @override
  String get settingsSubtitlesLine => 'Par défaut, taille, couleur, position';

  @override
  String get settingsSubtitlesAppearance => 'Apparence';

  @override
  String get settingsSubtitlesPreview => 'Aperçu des sous-titres';

  @override
  String get settingsNetworkLine => 'DNS via HTTPS, proxy GitHub';

  @override
  String get settingsDnsLine =>
      'Demande les adresses des sites par une connexion chiffrée, dans toute l\'application et ses extensions.';

  @override
  String settingsDnsSilent(String service) {
    return '$service · ne répond pas, le DNS de votre appareil est utilisé';
  }

  @override
  String get settingsDnsAddressNeeded =>
      'Entrez une adresse qui commence par https://';

  @override
  String settingsDnsNoAnswer(String host) {
    return '$host ne répond pas.';
  }

  @override
  String settingsDnsNotDns(String host) {
    return '$host répond, mais pas comme un serveur DNS via HTTPS.';
  }

  @override
  String settingsDnsRefused(String host) {
    return '$host refuse de répondre à cette application.';
  }

  @override
  String settingsDnsBlocksAds(String host) {
    return '$host · bloque les publicités';
  }

  @override
  String get settingsSaveAnyway => 'Enregistrer quand même';

  @override
  String get libraryFolder => 'Dossier de téléchargement';

  @override
  String get libraryFolderUsual => 'Dossier Téléchargements de cet appareil';

  @override
  String get libraryFolderOther => 'Autre dossier';

  @override
  String get libraryFolderOtherHint => 'Sur une carte, un disque ou ailleurs';

  @override
  String get libraryFolderNote =>
      'Les vidéos y vont dans un dossier nommé Skystream. Ce que vous avez déjà téléchargé reste à sa place.';

  @override
  String get libraryFolderTrying => 'Vérification de l\'accès à ce dossier…';

  @override
  String get libraryFolderFull => 'Il n\'y a plus de place dans ce dossier.';

  @override
  String get libraryFolderNotAllowed =>
      'L\'application n\'a pas le droit d\'enregistrer dans ce dossier. Vous pouvez changer cela dans les paramètres de votre appareil.';

  @override
  String get libraryFolderUnwritable =>
      'L\'application ne peut pas enregistrer dans ce dossier. Choisissez-en un autre.';

  @override
  String get libraryFolderGone =>
      'Ce dossier est inaccessible. Sa carte ou son disque est-il toujours connecté ?';

  @override
  String get libraryFolderNoWindow =>
      'Cet appareil ne permet pas de choisir un dossier.';

  @override
  String get libraryParallel => 'Téléchargements simultanés';

  @override
  String libraryParallelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count à la fois',
      one: 'Un à la fois',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnections => 'Connexions par téléchargement';

  @override
  String libraryConnectionsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count connexions',
      one: 'Une connexion',
    );
    return '$_temp0';
  }

  @override
  String get libraryConnectionsNote =>
      'Avec plus de connexions, c\'est parfois plus rapide. Certains sites n\'en permettent qu\'une.';

  @override
  String get searchMoviesAndShows => 'Films et séries';

  @override
  String searchIn(String what) {
    return 'Rechercher dans : $what';
  }

  @override
  String searchStatusProviders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fournisseurs',
      one: '$count fournisseur',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ont répondu',
      one: '$count a répondu',
    );
    return '$_temp0';
  }

  @override
  String searchStatusAllAnswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'tous ont répondu',
      one: 'a répondu',
    );
    return '$_temp0';
  }

  @override
  String searchStatusFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count échecs',
      one: '$count échec',
    );
    return '$_temp0';
  }

  @override
  String searchStatusSiteChecks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count vérifications de site',
      one: '$count vérification de site',
    );
    return '$_temp0';
  }

  @override
  String get searchOneSearching => 'Recherche…';

  @override
  String get searchOneSiteCheck => 'En attente d\'une vérification du site';

  @override
  String searchOneSoFar(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count résultats',
      one: '$count résultat',
    );
    return '$_temp0 pour le moment';
  }

  @override
  String get gridAddonGone =>
      'Cet add-on est désactivé ou n\'est plus installé';

  @override
  String get gridManageAddons => 'Gérer les add-ons';

  @override
  String get exploreSourceStremioFrom => 'Catalogues de vos add-ons';

  @override
  String get exploreStremio => 'Explorer Stremio';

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
      other: '$count catalogues',
      one: '$count catalogue',
    );
    return '$_temp0';
  }

  @override
  String get exploreNoStreams =>
      'Aucun de vos add-ons n\'a encore de sources. Installez-en un qui en a pour regarder quelque chose.';

  @override
  String get exploreNoAddons => 'Aucun add-on pour le moment';

  @override
  String get exploreNoAddonsHint =>
      'Installez Cinemeta pour les catalogues, puis un add-on qui a des sources.';

  @override
  String get exploreNoCatalogs => 'Aucun catalogue à parcourir';

  @override
  String get exploreNoCatalogsHint =>
      'Aucun de vos add-ons n\'en a. Cinemeta en propose.';

  @override
  String get exploreCatalogsEmpty => 'Vos catalogues sont vides pour le moment';

  @override
  String get exploreSearchNone => 'Aucun résultat trouvé';

  @override
  String get exploreSearchNoneHint =>
      'Essayez un autre titre ou vérifiez l\'orthographe.';

  @override
  String homeCheckRunning(String site) {
    return 'Vérification automatique de $site…';
  }

  @override
  String get playerPlaysFromStartOnly =>
      'Cette source se lit seulement depuis le début, sans avancer ni reculer.';

  @override
  String get playerMinuteMissing =>
      'Il manque un passage d\'environ une minute dans cette vidéo.';

  @override
  String get playerSubtitlesNotLoaded =>
      'Ces sous-titres n\'ont pas pu être chargés.';

  @override
  String get playerAudioNotPlayable =>
      'Cette piste audio ne peut pas être lue.';

  @override
  String get playerReasonUndecodable =>
      'cet appareil ne peut pas lire ce format vidéo';

  @override
  String get settingsDefaultPlayerNote =>
      'Un autre lecteur doit déjà être installé. Ce que vous y regardez ne s\'ajoute pas à votre historique.';

  @override
  String get settingsLinkQrCode => 'QR code de cette adresse';

  @override
  String get accountSubtitleServices => 'Services de sous-titres';

  @override
  String get accountBuiltIn => 'Accès inclus';

  @override
  String get accountOwnKey => 'Votre propre clé API';

  @override
  String get accountKeySaved => 'Clé API enregistrée';

  @override
  String get accountNotSet => 'Non configuré';

  @override
  String accountSignedInAs(String name) {
    return 'Connecté en tant que $name';
  }

  @override
  String accountSetUp(String service) {
    return '$service est configuré.';
  }

  @override
  String get accountKeyOptional => 'Clé API (facultative)';

  @override
  String get accountKeyNeeded => 'Entrez votre clé API.';

  @override
  String get accountBothOrNeither =>
      'Remplissez le nom et le mot de passe, ou aucun des deux.';

  @override
  String get accountShowPassword => 'Afficher le mot de passe';

  @override
  String get accountCreate => 'Créer un compte';

  @override
  String get accountGetKey => 'Obtenir la clé';

  @override
  String get accountSubDlFetch =>
      'Ou connectez-vous pour récupérer la clé. Votre mot de passe n\'est pas conservé.';

  @override
  String accountKeyUnknown(String service) {
    return '$service ne connaît pas cette clé. Copiez-la à nouveau depuis votre compte.';
  }

  @override
  String accountSignInRefused(String service) {
    return '$service n\'accepte pas ce nom ou ce mot de passe.';
  }

  @override
  String accountWithoutKey(String service) {
    return 'Ce compte $service n\'a pas encore de clé. Créez-en une sur son site.';
  }

  @override
  String accountNoAnswer(String service) {
    return 'Impossible de joindre $service. Vérifiez votre connexion.';
  }

  @override
  String accountPause(String service) {
    return '$service demande une pause. Réessayez plus tard.';
  }

  @override
  String accountPauseMinutes(String service, int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$service demande une pause. Réessayez dans $minutes minutes.',
      one: '$service demande une pause. Réessayez dans une minute.',
    );
    return '$_temp0';
  }

  @override
  String accountBlocked(String service) {
    return '$service a répondu par une page web au lieu de données. Votre réseau ou une vérification anti-robot bloque peut-être l\'accès. Essayez un autre réseau.';
  }

  @override
  String accountBlockedTryDns(String service) {
    return '$service a répondu par une page web au lieu de données. Votre réseau ou une vérification anti-robot bloque peut-être l\'accès. Essayez un autre réseau, ou activez DNS via HTTPS dans Paramètres › Réseau.';
  }

  @override
  String accountUnreadable(String service) {
    return '$service a donné une réponse que SkyStream ne comprend pas.';
  }

  @override
  String get accountUnprotected =>
      'Le stockage protégé de cet ordinateur n\'accepte pas les identifiants de SkyStream. Ils sont conservés dans le fichier de paramètres de l\'application, que d\'autres programmes peuvent lire.';

  @override
  String get settingsIntegrations => 'Intégrations et métadonnées';

  @override
  String get settingsIntegrationsLine => 'Clé TMDB, boutons Passer';

  @override
  String get settingsMetadata => 'Métadonnées';

  @override
  String get settingsSkipping => 'Boutons Passer';

  @override
  String get settingsAnimeSkip => 'AnimeSkip';

  @override
  String get settingsAnimeSkipLine =>
      'Repère l\'intro et le générique des animes · Bêta';

  @override
  String get settingsIntroDb => 'IntroDB';

  @override
  String get settingsIntroDbLine => 'Repère l\'intro des séries · Bêta';

  @override
  String get accountTmdbKey => 'Clé API TMDB';

  @override
  String get accountTmdbNuvio => 'Utilise la clé de Nuvio';

  @override
  String get accountTmdbMissing =>
      'Non définie. La page Explorer et les affiches en ont besoin.';

  @override
  String get accountTmdbHelp =>
      'Les films et les séries d\'Explorer, les affiches et les descriptions viennent de TMDB. Une clé personnelle est gratuite.';

  @override
  String get accountTmdbLongToken =>
      'C\'est le long jeton d\'accès de TMDB. Copiez plutôt la clé API, plus courte.';

  @override
  String get accountTmdbEnter => 'Entrer une clé TMDB';

  @override
  String get accountNuvioTmdbKey => 'Supprimer la clé TMDB de Nuvio';

  @override
  String get accountNuvioTmdbKeyLine =>
      'Enregistrée auparavant pour les plugins Nuvio';

  @override
  String get accountNuvioTmdbRemove => 'Supprimer la clé TMDB de Nuvio ?';

  @override
  String get accountNuvioTmdbRemoveBody =>
      'Les plugins Nuvio utiliseront alors la même clé que le reste de l\'application.';

  @override
  String accountSignInEnded(String service) {
    return 'Votre session $service a expiré.';
  }

  @override
  String get accountSignInAgain =>
      'Reconnectez-vous dans Paramètres › Comptes.';

  @override
  String get accountTrakt => 'Trakt';

  @override
  String get accountSimkl => 'Simkl';

  @override
  String get accountMyAnimeList => 'MyAnimeList';

  @override
  String get accountAniList => 'AniList';

  @override
  String get accountTracking => 'Suivi';

  @override
  String get accountSectionLine => 'Sous-titres, suivi, Debrid et plus';

  @override
  String get accountConnected => 'Connecté';

  @override
  String get accountNotConnected => 'Non connecté';

  @override
  String get accountEnded => 'Cette session a expiré. Reconnectez-vous.';

  @override
  String get accountStuck =>
      'SkyStream ne peut pas lire vos identifiants enregistrés. Réessayez, ou reconnectez-vous.';

  @override
  String get accountStuckKeyring =>
      'SkyStream ne peut pas lire vos identifiants enregistrés. Déverrouillez votre trousseau, ou reconnectez-vous.';

  @override
  String accountConnect(String service) {
    return 'Connecter $service';
  }

  @override
  String accountCodeHelpOpen(String service) {
    return 'Ouvrez la page $service et autorisez-y SkyStream. Le code est déjà rempli.';
  }

  @override
  String get accountCodeHelpScan =>
      'Ou scannez le QR code avec votre téléphone.';

  @override
  String get accountCodeHelpTv =>
      'Scannez le QR code avec votre téléphone, ou allez à l\'adresse sur n\'importe quel appareil et entrez le code. Autorisez-y ensuite SkyStream.';

  @override
  String accountCodeOpen(String site) {
    return 'Ouvrir $site';
  }

  @override
  String get accountCodeCopy => 'Copier le code';

  @override
  String get accountCodeAsking => 'Obtention d\'un code…';

  @override
  String accountCodeWaiting(String service) {
    return 'En attente de votre accord sur $service…';
  }

  @override
  String accountCodeTrying(String service) {
    return 'Impossible de joindre $service. Nouvel essai…';
  }

  @override
  String accountCodeNoBrowser(String address) {
    return 'Aucun navigateur ne s\'est ouvert. Allez à $address sur n\'importe quel appareil et entrez le code.';
  }

  @override
  String get accountCodeExpired => 'Le code a expiré.';

  @override
  String get accountCodeNew => 'Obtenir un nouveau code';

  @override
  String accountDeclined(String service) {
    return 'Vous avez refusé l\'accès sur $service.';
  }

  @override
  String accountReadOnly(String service) {
    return '$service n\'a accordé que le droit de lire : rien n\'a pu être envoyé. Autorisez aussi SkyStream à écrire.';
  }

  @override
  String accountWrongApp(String service) {
    return '$service n\'accepte pas cette version de SkyStream. Une mise à jour peut aider.';
  }

  @override
  String get accountNotKept =>
      'Cet appareil n\'a pas pu enregistrer vos identifiants : le compte n\'est donc pas connecté.';

  @override
  String get accountNoOwnBrowser =>
      'Le navigateur intégré de SkyStream ne peut pas démarrer.';

  @override
  String get accountNoOwnBrowserWindows =>
      'Le navigateur intégré de SkyStream ne peut pas démarrer. Sous Windows 10, il a besoin de WebView2 Runtime de Microsoft.';

  @override
  String accountNotConnectedTitle(String service) {
    return 'Impossible de connecter $service';
  }

  @override
  String accountIsConnected(String service) {
    return '$service est connecté.';
  }

  @override
  String get accountDisconnect => 'Déconnecter';

  @override
  String accountDisconnectAsk(String service) {
    return 'Déconnecter $service ?';
  }

  @override
  String accountDisconnectBody(String service) {
    return 'Ce que vous avez regardé reste sur $service.';
  }

  @override
  String accountDisconnectWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count visionnages n\'ont pas encore été envoyés et seront perdus.',
      one: 'Un visionnage n\'a pas encore été envoyé et sera perdu.',
    );
    return '$_temp0';
  }

  @override
  String accountEndedTitle(String service) {
    return 'Votre session $service a expiré';
  }

  @override
  String accountStuckTitle(String service) {
    return 'SkyStream ne peut pas lire vos identifiants $service';
  }

  @override
  String accountRenewBody(String service) {
    return 'Reconnectez-vous pour continuer à synchroniser ce que vous regardez. Si vous déconnectez $service, ce que vous avez regardé y reste.';
  }

  @override
  String accountRenewWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count visionnages n\'ont pas encore été envoyés. La déconnexion les fera perdre.',
      one: 'Un visionnage n\'a pas encore été envoyé. La déconnexion le fera perdre.',
    );
    return '$_temp0';
  }

  @override
  String get accountRenew => 'Se reconnecter';

  @override
  String get playerTooHeavy => 'Cette vidéo est trop lourde pour cet appareil.';

  @override
  String playerTooHeavyLighter(String options, String tab) {
    return 'Cette vidéo est trop lourde pour cet appareil. Plus léger : $options › $tab';
  }

  @override
  String get playerReasonNotSafe =>
      'la connexion n\'est pas sûre, vérifiez la date et l\'heure de votre appareil';

  @override
  String get playerReasonLinkGone => 'le lien ne fonctionne plus';

  @override
  String get playerPanelSourceSoftware => 'Décodage logiciel';

  @override
  String get playerPanelSourceChecked => 'Vérification du site réussie';

  @override
  String get playerPanelAudioUnread =>
      'Impossible de récupérer les pistes audio';

  @override
  String get playerPanelAudioDelayKept => 'Mémorisé pour ce titre';

  @override
  String get playerPanelTrackForced => 'Forcés';

  @override
  String get playerPanelTrackSdh => 'SME';

  @override
  String get playerPanelTrackCommentary => 'Commentaire';

  @override
  String get playerPanelSubtitleFailed => 'Échec du chargement · Réessayer';

  @override
  String get playerPanelSubtitleUnread =>
      'Impossible de récupérer les sous-titres';

  @override
  String get playerPanelSubtitleNoEpisode =>
      'Cet épisode n\'est pas dans le fichier';

  @override
  String get playerPanelSubtitleNoPicker =>
      'Cet appareil n\'a aucune application pour choisir des fichiers';

  @override
  String get playerPanelSubtitleSecond => 'Seconds sous-titres';

  @override
  String get playerSearchAllLanguages => 'Toutes les langues';

  @override
  String get playerStyleStyled => 'Sous-titres stylisés';

  @override
  String get playerStyleAsMade => 'D\'origine';

  @override
  String get playerStyleMine => 'Mon style';

  @override
  String get playerStatsEngine => 'Moteur';

  @override
  String get playerStatsPicture => 'Image';

  @override
  String get playerStatsVideo => 'Vidéo';

  @override
  String get playerStatsHardware => 'matériel';

  @override
  String get playerStatsSoftware => 'logiciel';

  @override
  String get playerStatsBuffer => 'Tampon';

  @override
  String get playerStatsDropped => 'Images perdues';

  @override
  String get playerStatsRow => 'Stats de lecture';

  @override
  String get playerStatsRowLine =>
      'Affiche le décodeur, le débit, le tampon et les images perdues sur le film';

  @override
  String get playerSeekPicturesRow => 'Aperçus sur la barre de progression';

  @override
  String get playerSubtitleLanguageAuto =>
      'La langue de l\'application, ou l\'anglais si elle n\'y est pas';

  @override
  String playerStartupTrying(String source) {
    return 'Essai de $source';
  }

  @override
  String get playerStartupChecking => 'Vérification des sources…';

  @override
  String get playerStartupHeld => 'Choisissez une source';

  @override
  String get playerStartupChooseFile => 'Choisissez un fichier';

  @override
  String playerStartupFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fichiers',
      one: '$count fichier',
    );
    return '$_temp0';
  }

  @override
  String get playerStartupTryAgain => 'Réessayer';

  @override
  String get playerStartupElsewhere => 'Ouvrir dans un autre lecteur';

  @override
  String playerStartupElsewhereIn(String player) {
    return 'Ouvrir dans $player';
  }

  @override
  String playerStartupElsewhereLost(String player, String headers) {
    return '$player ne peut pas envoyer $headers, dont cette source peut avoir besoin.';
  }

  @override
  String playerStartupElsewhereOver(String player) {
    return '$player commence depuis le début.';
  }

  @override
  String playerStartupElsewhereMissing(String player) {
    return '$player n\'est pas sur cet appareil.';
  }

  @override
  String playerStartupElsewhereFailed(String player) {
    return '$player n\'a pas ouvert le lien.';
  }

  @override
  String get nuvioSearchForStreams => 'Rechercher des sources';

  @override
  String get stremioSearchAddons => 'Rechercher dans les add-ons';

  @override
  String sourcesDebridSending(String service) {
    return 'Envoi du magnet à $service…';
  }

  @override
  String get sourcesDebridReading => 'Analyse du contenu du torrent…';

  @override
  String sourcesDebridPreparing(String service) {
    return '$service : préparation…';
  }

  @override
  String sourcesDebridFetching(String service, int percent) {
    return '$service : téléchargement $percent %';
  }

  @override
  String get sourcesDebridUnlocking => 'Déblocage du lien direct…';

  @override
  String get titleForgetFailed =>
      'Impossible de supprimer ce titre de l\'historique';

  @override
  String get titleStillLoading =>
      'Toujours en chargement. C\'est plus long que d\'habitude.';

  @override
  String get titleOpening => 'Ouverture…';

  @override
  String get titleBookmarked => 'En favoris';

  @override
  String get titleNameCopied => 'Copié dans le presse-papiers';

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
    return 'Épisode $number de la saison $season';
  }

  @override
  String get titleNextEpisode => 'Prochain épisode';

  @override
  String titleAirsIn(String episode) {
    return '$episode diffusé dans';
  }

  @override
  String get titleAiringNow => 'Diffusion en cours';

  @override
  String titleDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days jours',
      one: '$days jour',
    );
    return '$_temp0';
  }

  @override
  String titleHours(int hours) {
    return '$hours h';
  }

  @override
  String get titleSortAscending => 'Tri des épisodes, croissant';

  @override
  String get titleSortDescending => 'Tri des épisodes, décroissant';

  @override
  String titleSpokenRange(int from, int to) {
    return 'Épisodes $from à $to';
  }

  @override
  String titleChangeRange(String episodes) {
    return '$episodes, changer la plage';
  }

  @override
  String titlePlaySpecial(String label, int episode) {
    return '$label Spécial $episode';
  }

  @override
  String titleSpecialNumber(int episode) {
    return 'Spécial $episode';
  }

  @override
  String get titleMarkWatched => 'Marquer comme vu';

  @override
  String get titleMarkUnwatched => 'Marquer comme non vu';

  @override
  String get titleMarkUpTo => 'Marquer celui-ci et les précédents comme vus';

  @override
  String titleMarkedWatched(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString épisodes marqués comme vus',
      one: '$countString épisode marqué comme vu',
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
      other: '$countString épisodes marqués comme non vus',
      one: '$countString épisode marqué comme non vu',
    );
    return '$_temp0';
  }

  @override
  String titleUndoMarks(String what) {
    return 'Annuler : $what';
  }

  @override
  String titleUndoIsAbove(String what) {
    return '$what. Le bouton Annuler est au-dessus des épisodes.';
  }

  @override
  String get titleMarksUndone => 'Modification annulée';

  @override
  String get titleUndoFailed => 'Impossible d\'annuler. Réessayez.';

  @override
  String titleMarkNoSeason(String season) {
    return 'Échec du chargement : $season. Rien n\'a été marqué.';
  }

  @override
  String get titleMarksNotSaved =>
      'Impossible d\'enregistrer. Rien n\'a été marqué.';

  @override
  String titleLoadingSeason(String season) {
    return 'Chargement : $season…';
  }

  @override
  String get titleSelectEpisodes => 'Sélectionner des épisodes';

  @override
  String get titleSelectThis => 'Sélectionner';

  @override
  String titleSelectedCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString sélectionnés',
      one: '$countString sélectionné',
    );
    return '$_temp0';
  }

  @override
  String get titleSelectAll => 'Tout sélectionner';

  @override
  String titleSelectWhole(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Tous ($countString)';
  }

  @override
  String get titleSelectSeasons => 'Toutes les saisons';

  @override
  String get titleStopSelecting => 'Arrêter la sélection';

  @override
  String get titleUnwatched => 'Non vu';

  @override
  String titleSelectNoSeason(String season) {
    return 'Échec du chargement : $season. Rien d\'autre n\'a été sélectionné.';
  }

  @override
  String get titleFiller => 'Filler';

  @override
  String get titleRecap => 'Récapitulatif';

  @override
  String get titleSkipFiller => 'Passer les épisodes fillers';

  @override
  String get titleSkipFillerLine => 'Fillers et récapitulatifs';

  @override
  String get titleCast => 'Distribution';

  @override
  String titleCastVoice(String name) {
    return 'Voix : $name';
  }

  @override
  String get titleTrailers => 'Bandes-annonces et extras';

  @override
  String get titleTrailer => 'Bande-annonce';

  @override
  String titleTrailerNumber(int number) {
    return 'Bande-annonce $number';
  }

  @override
  String titleSourcesHaving(int having, int asked) {
    String _temp0 = intl.Intl.pluralLogic(
      asked,
      locale: localeName,
      other: '$asked fournisseurs',
      one: '$asked fournisseur',
    );
    return '$having sur $_temp0';
  }

  @override
  String titleSourcesSearched(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fournisseurs consultés',
      one: '$count fournisseur consulté',
    );
    return '$_temp0';
  }

  @override
  String titleSourcesUnanswered(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fournisseurs n\'ont pas répondu',
      one: '$count fournisseur n\'a pas répondu',
    );
    return '$_temp0';
  }

  @override
  String get titleSourcesSearching => 'Recherche chez vos fournisseurs';

  @override
  String get titleMoreLikeThis => 'Titres similaires';

  @override
  String get nuvioChooseEpisode => 'Choisir un épisode';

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
    return 'Rechercher dans les add-ons : S$season E$episode';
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
      other: '$count sources',
      one: '$count source',
    );
    String _temp1 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other: '$others non enregistrables',
      one: '$others non enregistrable',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String get titleTorrentsStay =>
      'Sur cet appareil, les torrents se lisent dans le lecteur intégré.';

  @override
  String titleTorrentRefused(String player) {
    return 'Le système n\'a pas laissé SkyStream tourner derrière $player : la lecture s\'est faite dans le lecteur intégré.';
  }

  @override
  String titleTorrentUnclear(String player) {
    return 'Ce torrent contient plusieurs vidéos et $player ne peut pas demander laquelle lire : la lecture s\'est faite dans le lecteur intégré.';
  }

  @override
  String get sourcesByHand => 'Recherche manuelle';

  @override
  String get sourcesByHandHelp =>
      'Entrez un titre ou un ID TMDB. Seuls les scrapers Nuvio refont la recherche.';

  @override
  String get sourcesByHandField => 'Titre ou ID TMDB';

  @override
  String get sourcesByHandNeedsKey =>
      'Sans clé TMDB, seul un ID fonctionne, par exemple tmdb:603.';

  @override
  String get sourcesByHandImdbNeedsKey =>
      'Un ID IMDb nécessite une clé TMDB. Un ID TMDB fonctionne sans clé.';

  @override
  String get sourcesByHandIsFilm =>
      'C\'est l\'adresse d\'un film, mais ce titre est une série.';

  @override
  String get sourcesByHandIsSeries =>
      'C\'est l\'adresse d\'une série, mais ce titre est un film.';

  @override
  String get sourcesByHandFailed =>
      'La recherche sur TMDB a échoué. Un ID fonctionne quand même.';

  @override
  String sourcesByHandId(String id) {
    return 'ID TMDB $id';
  }

  @override
  String get sourcesByHandReset => 'Réinitialiser';

  @override
  String sourcesSearchingFor(String title) {
    return 'Recherche : $title';
  }

  @override
  String get titleFindStreams => 'Voir les sources';

  @override
  String get titleDirectLinks => 'Autres sources';

  @override
  String get titleDirectFromScrapers =>
      'Sources trouvées par ID TMDB, la meilleure d\'abord.';

  @override
  String get titleDirectFromAddons => 'De vos add-ons, la meilleure d\'abord.';

  @override
  String get titleDirectFromBoth =>
      'De vos add-ons et scrapers, la meilleure d\'abord.';

  @override
  String get titleStreamsFromAddons => 'Sources de vos add-ons activés';

  @override
  String get titleNoAddonHasIt =>
      'Aucun de vos add-ons n\'a de sources pour ce titre.';

  @override
  String get titleNoDirectNotLinked =>
      'Cet anime n\'est pas lié à TMDB : impossible de trouver d\'autres sources.';

  @override
  String get titleNoDirectNeedsKey =>
      'L\'application n\'a pas de clé TMDB : impossible de trouver d\'autres sources.';

  @override
  String get titleNoDirectKeyRefused =>
      'TMDB a refusé la clé : impossible de trouver d\'autres sources.';

  @override
  String get titleNoDirectUnreachable =>
      'TMDB est injoignable : impossible de trouver d\'autres sources.';

  @override
  String get titleDetailRelease => 'Année de sortie';

  @override
  String get titleDetailAwards => 'Récompenses';

  @override
  String get titleDetailAddon => 'Add-on';

  @override
  String get titleDetailImdbId => 'ID IMDb';

  @override
  String get titleStatusRumored => 'Rumeur';

  @override
  String get titleStatusPlanned => 'Prévu';

  @override
  String get titleStatusInProduction => 'En production';

  @override
  String get titleStatusPostProduction => 'Postproduction';

  @override
  String get titleStatusReleased => 'Sorti';

  @override
  String get titleStatusReturning => 'Série en cours';

  @override
  String get titleStatusEnded => 'Terminé';

  @override
  String get titleStatusPilot => 'Pilote';

  @override
  String get titleStatusNotReleased => 'Pas encore sorti';

  @override
  String get titleStatusOnHiatus => 'En pause';

  @override
  String titleCreditDirector(String names) {
    return 'Réalisation : $names';
  }

  @override
  String titleCreditCreator(String names) {
    return 'Création : $names';
  }

  @override
  String titleCreditWriter(String names) {
    return 'Scénario : $names';
  }

  @override
  String titleNamesAndOthers(String names, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names et $count autres',
      one: '$names et $count autre',
    );
    return '$_temp0';
  }

  @override
  String get downloadIsQueued => 'Téléchargement en file d\'attente';

  @override
  String get downloadIsStarting => 'Démarrage du téléchargement';

  @override
  String downloadIsRunning(String percent) {
    return 'Téléchargement $percent';
  }

  @override
  String get downloadIsPaused => 'Téléchargement en pause';

  @override
  String get downloadIsWaiting => 'Téléchargement en attente';

  @override
  String downloadPercentSpoken(int percent) {
    final intl.NumberFormat percentNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String percentString = percentNumberFormat.format(percent);

    return '$percentString pour cent';
  }

  @override
  String get titleDetailWriter => 'Scénariste';

  @override
  String get titleProduction => 'Production';

  @override
  String titleTagline(String tagline) {
    return '« $tagline »';
  }

  @override
  String get titleSelectSource => 'Sélectionner une source';

  @override
  String get titleDownloadChecking => 'Vérification…';

  @override
  String get titleDownloadSizeUnknown => 'Taille inconnue';

  @override
  String get titleDownloadToUsual =>
      'Sera enregistré dans votre dossier Téléchargements';

  @override
  String titleDownloadToFolder(String folder) {
    return 'Sera enregistré dans $folder';
  }

  @override
  String get titleDownloadToApp =>
      'Sera enregistré dans les fichiers de SkyStream';

  @override
  String get titleDownloadNone =>
      'Aucune de ces sources ne peut être enregistrée.';

  @override
  String get titleDownloadBegun => 'Téléchargement lancé';

  @override
  String titleDownloadMore(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Puis $countString autres épisodes, chacun depuis une source comme celle-ci',
      one: 'Puis $countString autre épisode, depuis une source comme celle-ci',
    );
    return '$_temp0';
  }

  @override
  String titleDownloadFirstOf(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Premier sur $countString';
  }

  @override
  String titleDownloadsBegun(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Téléchargement de $countString épisodes',
      one: 'Téléchargement de $countString épisode',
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

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Seuls $countString épisodes sur $totalString ont pu être ajoutés à vos téléchargements.',
      one:
          'Seul $countString épisode sur $totalString a pu être ajouté à vos téléchargements.',
    );
    return '$_temp0';
  }

  @override
  String get titleDownloadOpenSettings => 'Paramètres système';

  @override
  String get titleNoEpisodesNotLinked =>
      'Cet anime n\'est pas lié à TMDB : impossible d\'afficher ses épisodes.';

  @override
  String get titleNoEpisodesNeedsKey =>
      'L\'application n\'a pas de clé TMDB : impossible d\'afficher les épisodes.';

  @override
  String get titleNoEpisodesKeyRefused =>
      'TMDB a refusé la clé : impossible d\'afficher les épisodes.';

  @override
  String get titleNoEpisodesUnreachable =>
      'TMDB est injoignable : impossible d\'afficher les épisodes.';

  @override
  String get titleCopyOutOfReach =>
      'Copie téléchargée inaccessible. La carte ou le disque est-il connecté ?';

  @override
  String get titleSelectEpisode => 'Sélectionner un épisode';

  @override
  String get playerReasonLinkNotRenewed =>
      'le lien a expiré et n\'a pas pu être renouvelé';

  @override
  String get extFilesMissing => 'Fichiers manquants';

  @override
  String get extFaultEmpty => 'Entrez une adresse ou un code';

  @override
  String get extFaultEmptyAddress => 'Entrez une adresse';

  @override
  String get extFaultBadAddress => 'Ce n\'est ni une adresse web ni un code';

  @override
  String get extFaultNoAddress => 'Ce n\'est pas une adresse web';

  @override
  String get extFaultUnknownCode =>
      'Aucun dépôt n\'a ce code. Vérifiez son orthographe.';

  @override
  String get extFaultCodeServiceBusy =>
      'Le service qui connaît les codes est occupé. Réessayez dans une minute, ou entrez l\'adresse du dépôt.';

  @override
  String extFaultWebPage(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'Cette adresse affiche une page web. L\'adresse d\'un add-on mène à un fichier, souvent manifest.json.',
      'other': 'Cette adresse affiche une page web. L\'adresse d\'un dépôt mène à un fichier, souvent en .json.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNotARepository(String what) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon':
          'Il y a un fichier à cette adresse, mais ce n\'est pas un add-on',
      'other': 'Il y a un fichier à cette adresse, mais ce n\'est pas un dépôt',
    });
    return '$_temp0';
  }

  @override
  String get extFaultBroken =>
      'Son fichier est endommagé et illisible. Seul son propriétaire peut le réparer.';

  @override
  String get extFaultChangedKind =>
      'Cette adresse contient autre chose qu\'avant. Supprimez-la, puis ajoutez-la à nouveau.';

  @override
  String get extFollowAgain =>
      'Cette adresse contient désormais un seul dépôt, et non une liste. Arrêtez de la suivre, puis ajoutez-la de nouveau.';

  @override
  String get extFaultEmptyList => 'Ne propose rien à installer';

  @override
  String extFaultTooMany(String count) {
    return 'Trop d\'éléments pour cette application ($count au maximum)';
  }

  @override
  String extFaultNoHost(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Impossible de trouver $host. Vérifiez votre connexion et l\'adresse.',
      'other': 'Impossible de trouver cette adresse. Vérifiez-la, ainsi que votre connexion.',
    });
    return '$_temp0';
  }

  @override
  String extFaultNoConnection(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'Impossible de se connecter à $host. Vérifiez votre connexion, ou réessayez plus tard.',
      'other': 'Connexion impossible. Vérifiez votre connexion, ou réessayez plus tard.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTimeout(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host met trop de temps à répondre. Réessayez plus tard.',
      'other': 'La réponse met trop de temps à venir. Réessayez plus tard.',
    });
    return '$_temp0';
  }

  @override
  String extFaultInsecure(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          'La connexion à $host n\'est pas sûre. Vérifiez la date et l\'heure de votre appareil.',
      'other': 'La connexion n\'est pas sûre. Vérifiez la date et l\'heure de votre appareil.',
    });
    return '$_temp0';
  }

  @override
  String extFaultGithubProxy(String reason) {
    return '$reason Si GitHub est bloqué chez vous, activez Proxy GitHub.';
  }

  @override
  String get extFaultNotFound => 'Il n\'y a rien à cette adresse';

  @override
  String extFaultRefused(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host refuse de répondre à cette application',
      'other': 'Le serveur refuse de répondre à cette application',
    });
    return '$_temp0';
  }

  @override
  String extFaultRateLimited(String known, String host) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes': '$host demande une pause. Réessayez dans quelques minutes.',
      'other': 'Le serveur demande une pause. Réessayez dans quelques minutes.',
    });
    return '$_temp0';
  }

  @override
  String extFaultServerError(String known, String host, String number) {
    String _temp0 = intl.Intl.selectLogic(known, {
      'yes':
          '$host a un problème en ce moment (erreur $number). Réessayez plus tard.',
      'other':
          'Le serveur a un problème en ce moment (erreur $number). Réessayez plus tard.',
    });
    return '$_temp0';
  }

  @override
  String extFaultTooLarge(String size) {
    return 'C\'est trop volumineux pour être chargé ($size au maximum)';
  }

  @override
  String get extFaultNoRoom =>
      'Vos dépôts sont trop volumineux ensemble. Supprimez-en un d\'abord.';

  @override
  String get extFaultBadDownload => 'Le fichier téléchargé est endommagé';

  @override
  String get extFaultWrongPlugin =>
      'Le fichier téléchargé est une autre extension que celle annoncée : rien n\'a été installé';

  @override
  String get extFaultNameClash =>
      'Une extension installée utilise le même nom de dossier';

  @override
  String get extFaultReservedName =>
      'Son nom est réservé à cette application : installation impossible';

  @override
  String get extFaultNoSpace => 'Il n\'y a plus d\'espace sur cet appareil';

  @override
  String get extFaultMemory =>
      'Demande plus de mémoire vive que cet appareil ne peut en donner';

  @override
  String get extFaultHung =>
      'Deux blocages. Nouvel essai au prochain démarrage de l\'application.';

  @override
  String get extFaultLoadFailed => 'Chargement impossible';

  @override
  String extFaultLoadFailedWhy(String words) {
    return 'Chargement impossible : $words';
  }

  @override
  String get playerPipRowOn =>
      'La vidéo continue aussi dans une petite fenêtre quand vous quittez l\'application';

  @override
  String get playerPictureInPicture => 'Image dans l\'image';

  @override
  String get playerInPictureInPicture => 'Lecture en mode Image dans l\'image';

  @override
  String get playerBringPictureBack => 'Ramener l\'image ici';

  @override
  String playerSpokenLeft(String time, String length) {
    return 'Reste $time sur $length';
  }

  @override
  String get playerShowTimeLeft => 'Afficher le temps restant';

  @override
  String get playerShowTimePlayed => 'Afficher le temps écoulé';

  @override
  String get playerAutoplayNextTitle => 'Lire l\'épisode suivant';

  @override
  String get playerAutoplayNextOn =>
      'L\'épisode suivant démarre automatiquement à la fin d\'un épisode';

  @override
  String get playerAutoplayNextOff =>
      'L\'épisode suivant est proposé, sans démarrer automatiquement';

  @override
  String get settingsSkipFillerLine =>
      'Passe les fillers et les récapitulatifs des animes';

  @override
  String get playerBufferLength => 'Durée du tampon';

  @override
  String playerBufferLengthUpTo(int minutes) {
    return 'Jusqu\'à $minutes min';
  }

  @override
  String get playerBufferLengthNote =>
      'Un tampon plus long compense une connexion instable. La mémoire vive fixe la limite : plus l\'image est bonne, moins il y tient de minutes.';

  @override
  String playerBufferLengthUpToHls(int minutes) {
    return 'Jusqu\'à $minutes min, vidéos HLS jusqu\'à 2 min';
  }

  @override
  String get playerDecoder => 'Décodeur';

  @override
  String get playerDecoderAutoLine => 'Ce qui convient à cet appareil';

  @override
  String get playerDecoderDeviceFirst => 'Appareil d\'abord';

  @override
  String get playerDecoderDeviceFirstLine =>
      'L\'application décode ce que l\'appareil ne peut pas décoder';

  @override
  String get playerDecoderAppFirst => 'Application d\'abord';

  @override
  String get playerDecoderAppFirstLine =>
      'À essayer quand l\'image est abîmée. Consomme plus d\'énergie';

  @override
  String get playerDecoderDeviceOnly => 'Appareil seulement';

  @override
  String get playerDecoderDeviceOnlyLine =>
      'Ce que l\'appareil ne peut pas décoder n\'est pas lu';

  @override
  String get playerDecoderAppSound =>
      'Image par l\'appareil, son par l\'application';

  @override
  String get playerDecoderAppSoundLine =>
      'À essayer quand le son manque ou se coupe';

  @override
  String get playerDecoderDeviceSound =>
      'Image par l\'appareil, son par l\'appareil d\'abord';

  @override
  String get playerDecoderDeviceSoundLine =>
      'L\'application décode seulement le son que l\'appareil ne peut pas décoder';

  @override
  String get playerDecoderSwitchOn =>
      'La carte graphique décode les vidéos, ce qui économise de l\'énergie';

  @override
  String get playerDecoderSwitchOff =>
      'Le processeur décode les vidéos. Cela peut aider quand l\'image est abîmée';

  @override
  String get playerNightMode => 'Mode nuit';

  @override
  String get playerNightModeLine =>
      'Rend les voix faibles plus fortes et baisse le son des scènes bruyantes';

  @override
  String get playerNightModeNotHls =>
      'Rend les voix faibles plus fortes et baisse le son des scènes bruyantes, sauf dans les vidéos HLS';

  @override
  String get playerPassthrough => 'Passthrough audio';

  @override
  String get playerPassthroughAutoLine =>
      'Le téléviseur ou l\'ampli reçoit le son d\'origine, comme le Dolby, quand il peut le lire';

  @override
  String get playerPassthroughOffLine =>
      'Cet appareil décode le son. À essayer quand vous n\'entendez rien';

  @override
  String get playerPassthroughNightMode =>
      'Inactif quand le mode nuit est activé';

  @override
  String get playerPassthroughAppSound =>
      'Inactif quand l\'application décode le son';

  @override
  String get playerAdvanced => 'Avancé';

  @override
  String get playerToneMapping => 'Mappage des tons';

  @override
  String get playerToneMappingNote =>
      'L\'aspect d\'une vidéo HDR sur un écran sans HDR. Essayez un autre mode quand les films sont trop sombres ou trop pâles.';

  @override
  String get playerDeinterlace => 'Désentrelacement';

  @override
  String get playerDeinterlaceNote =>
      'Supprime les fines lignes visibles dans les enregistrements TV quand quelque chose bouge.';

  @override
  String get playerBackgroundAudio => 'Continuer la lecture en arrière-plan';

  @override
  String get playerBackgroundAudioLine =>
      'Vous entendez la vidéo quand vous ouvrez une autre application ou éteignez l\'écran';

  @override
  String get settingsCrashNotice => 'SkyStream s\'est fermé tout seul.';

  @override
  String settingsCrashNoticeWay(String settings, String section, String page) {
    return 'Rapport : $settings › $section › $page.';
  }

  @override
  String get settingsCrashNoticeShare => 'Partager le rapport';

  @override
  String get settingsCrashNoticeSave => 'Enregistrer le rapport…';

  @override
  String get settingsResetAlso =>
      'Les téléchargements et vos identifiants (suivi et debrid) restent. Les comptes de sous-titres et vos propres clés API sont retirés de l\'application.';

  @override
  String get settingsResetConfirm => 'Réinitialiser';

  @override
  String get settingsResetClearing => 'Effacement…';

  @override
  String get settingsResetDone =>
      'Les paramètres, les favoris et l\'historique sont effacés.';

  @override
  String get settingsResetRefused =>
      'Réinitialisation impossible. Rien n\'a été modifié.';

  @override
  String get settingsResetNeedsRoom =>
      'Il faut peut-être un peu d\'espace libre.';

  @override
  String get settingsResetPartly => 'Tout n\'a pas pu être effacé.';

  @override
  String get settingsResetAgain =>
      'Redémarrez SkyStream et réessayez. Il faut peut-être un peu d\'espace libre.';

  @override
  String get settingsFactoryStays =>
      'Les téléchargements terminés restent sur cet appareil, mais SkyStream ne les affiche plus. SkyStream se ferme à la fin. Rouvrez-le pour repartir de zéro.';

  @override
  String get settingsFactorySure => 'Je comprends que c\'est irréversible';

  @override
  String get settingsFactoryStopped =>
      'La réinitialisation s\'est arrêtée. Les téléchargements inachevés ont peut-être disparu, tout le reste est inchangé. Libérez de l\'espace et réessayez.';

  @override
  String get settingsFactoryDownloads =>
      'Les téléchargements inachevés n\'ont pas pu être supprimés.';

  @override
  String get settingsFactoryDownloadsOff =>
      'Les téléchargements fonctionneront à nouveau après un redémarrage de SkyStream.';

  @override
  String get settingsFactorySignIns =>
      'Vos identifiants n\'ont pas pu être supprimés : le trousseau du système est verrouillé ou ne répond pas.';

  @override
  String get settingsFactoryRest => 'Supprimer le reste';

  @override
  String get settingsFactoryRefused =>
      'Android n\'a pas laissé SkyStream supprimer ses données. Faites-le sur sa page dans les paramètres d\'Android : Stockage, puis Effacer les données.';

  @override
  String get settingsFactoryOpenSettings => 'Paramètres d\'Android';

  @override
  String get settingsFactoryDone =>
      'C\'est fait. Rouvrez SkyStream pour repartir de zéro.';

  @override
  String get settingsFactoryUnfinished =>
      'SkyStream n\'a pas encore pu tout supprimer. Une autre application utilise peut-être encore un fichier.';

  @override
  String get settingsResetOnly => 'Réinitialiser les paramètres';

  @override
  String get settingsResetOnlyLine =>
      'Vos paramètres reviennent à leurs valeurs par défaut, et les identifiants enregistrés avec eux sont supprimés. Tout le reste est conservé.';

  @override
  String get settingsSearch => 'Rechercher dans les paramètres';

  @override
  String get settingsLogs => 'Journaux';

  @override
  String get settingsLogsNote =>
      'Ce que l\'application a fait récemment, le plus récent d\'abord. Un rapport contient aussi cela, avec les plantages récents et le modèle de l\'appareil. Des titres, des sites et des noms de dossiers peuvent y figurer ; les mots de passe et les clés en sont retirés.';

  @override
  String get settingsLogsEmpty => 'Rien dans le journal pour le moment.';

  @override
  String get settingsReportSaveAs => 'Enregistrer…';

  @override
  String get settingsReportSave => 'Enregistrer le rapport';

  @override
  String get settingsReportSaveLine =>
      'En fichier texte dans Download/Skystream';

  @override
  String settingsReportSaved(String file) {
    return 'Enregistré sous $file';
  }

  @override
  String get settingsReportFailed => 'Impossible d\'écrire le rapport.';

  @override
  String get settingsReportNotAllowed =>
      'SkyStream n\'a pas le droit d\'écrire des fichiers ici. Autorisez-le dans les paramètres de l\'appareil.';

  @override
  String settingsLicenceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count licences',
      one: '$count licence',
    );
    return '$_temp0';
  }

  @override
  String get settingsPoweredByFlutter => 'Propulsé par Flutter';

  @override
  String get settingsLicencesUnread => 'Impossible de lire les licences.';

  @override
  String get settingsStorage => 'Stockage et réinitialisation';

  @override
  String get settingsCacheNotCleared =>
      'Une partie du cache n\'a pas pu être vidée.';

  @override
  String updateYouHave(String version) {
    return 'Vous avez la version $version';
  }

  @override
  String get updateWhatsNew => 'Nouveautés';

  @override
  String get updateHide => 'Masquer';

  @override
  String get updateHideLine =>
      'Retour masque ceci. Le téléchargement continue.';

  @override
  String updateReady(String version) {
    return 'SkyStream $version est prêt à être installé.';
  }

  @override
  String updateReadyWay(String settings, String about) {
    return 'Installez-le depuis $settings › $about.';
  }

  @override
  String get updateNotAllowed =>
      'SkyStream n\'a pas encore le droit d\'installer des applications. Autorisez-le, puis réessayez.';

  @override
  String get updateNotOpened =>
      'Le programme d\'installation ne s\'est pas ouvert. Réessayez.';

  @override
  String get updateGone =>
      'Le fichier téléchargé a disparu. Téléchargez-le à nouveau.';

  @override
  String get updateStopped => 'Le téléchargement s\'est arrêté. Réessayez.';

  @override
  String get updateNoNetwork =>
      'Impossible de télécharger la mise à jour : pas de réseau.';

  @override
  String get updateDamaged => 'Le fichier reçu est endommagé. Réessayez.';

  @override
  String updateNoRoom(String size) {
    return 'Espace insuffisant : la mise à jour a besoin de $size.';
  }

  @override
  String get updateNoFile =>
      'Cette version n\'a pas de fichier pour votre appareil.';

  @override
  String get updateOpenPage => 'Ouvrir la page';

  @override
  String updateUpToDate(String when) {
    return 'À jour · vérifié : $when';
  }

  @override
  String updateIsAvailable(String version) {
    return 'SkyStream $version est disponible';
  }

  @override
  String updateComing(String percent) {
    return 'Téléchargement · $percent';
  }

  @override
  String get updateReadyLine => 'Prête à être installée';

  @override
  String get updateChecking => 'Vérification…';

  @override
  String get updateNeverChecked => 'Pas encore vérifié';

  @override
  String get updateCheckNoNetwork => 'Vérification impossible : pas de réseau';

  @override
  String get updateCheckNoAnswer =>
      'Vérification impossible : GitHub n\'a pas répondu';

  @override
  String get updateCheckTooMany =>
      'Vérification impossible : trop de requêtes. Réessayez plus tard.';

  @override
  String get updateCheckUnread =>
      'Vérification impossible : réponse de GitHub illisible';

  @override
  String get providersAllOff => 'Vos fournisseurs sont désactivés';

  @override
  String get providersAllOffBody => 'Activez-en un dans Extensions.';

  @override
  String get playerKeepRunningChannel => 'Torrents dans un autre lecteur';

  @override
  String get playerKeepRunningTitle => 'SkyStream reste actif';

  @override
  String get playerKeepRunningText =>
      'L\'autre lecteur reçoit sa vidéo d\'ici. « Arrêter » la coupe aussi là-bas.';

  @override
  String get playerKeepRunningStop => 'Arrêter';

  @override
  String extFaultOtherSystem(String what, String system, String page) {
    String _temp0 = intl.Intl.selectLogic(what, {
      'addon': 'C\'est un add-on $system. Ajoutez-le dans $page.',
      'other': 'C\'est un dépôt $system. Ajoutez-le dans $page.',
    });
    return '$_temp0';
  }

  @override
  String get extHubChecking => 'Vérification…';

  @override
  String extHubCheckingOf(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Dépôt $done sur $total : vérification…',
      one: 'Vérification de $total dépôt…',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdating(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mise à jour de $count fournisseurs…',
      one: 'Mise à jour de $count fournisseur…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOffline => 'Hors ligne · fournisseurs utilisables';

  @override
  String extHubAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count demandent votre attention',
      one: '$count demande votre attention',
    );
    return '$_temp0';
  }

  @override
  String extHubNotCheckedOne(String name) {
    return 'Impossible de vérifier $name';
  }

  @override
  String extHubNotCheckedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Impossible de vérifier $count dépôts',
      one: 'Impossible de vérifier $count dépôt',
    );
    return '$_temp0';
  }

  @override
  String extHubUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mises à jour faites',
      one: '$count mise à jour faite',
    );
    return '$_temp0';
  }

  @override
  String get extHubUpToDate => 'À jour';

  @override
  String get extHubAutomatic => 'Mise à jour automatique';

  @override
  String get extNotChecked => 'Pas encore vérifié';

  @override
  String extChecked(String when) {
    return 'vérifié $when';
  }

  @override
  String get extAgoNow => 'à l\'instant';

  @override
  String extAgoMinutes(int count) {
    return 'il y a $count min';
  }

  @override
  String extAgoHours(int count) {
    return 'il y a $count h';
  }

  @override
  String extAgoDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'il y a $count jours',
      one: 'il y a $count jour',
    );
    return '$_temp0';
  }

  @override
  String get extRowInstalling => 'Installation…';

  @override
  String extRowUpdatingTo(String version) {
    return 'Mise à jour vers $version…';
  }

  @override
  String get extRowUpdating => 'Mise à jour…';

  @override
  String get extRowRemoving => 'Suppression…';

  @override
  String get extRowLoading => 'Chargement…';

  @override
  String get extRowInstallFailed => 'Échec de l\'installation';

  @override
  String extRowUpdateFailedTo(String version) {
    return 'Échec de la mise à jour vers $version';
  }

  @override
  String get extRowUpdateFailed => 'Échec de la mise à jour';

  @override
  String get extRowRemoveFailed => 'Échec de la suppression';

  @override
  String extRowUpdatedTo(String version) {
    return 'Version $version installée';
  }

  @override
  String get extRowUpdated => 'Mise à jour effectuée';

  @override
  String get extRowRemoved => 'Supprimé';

  @override
  String extRowNewer(String version) {
    return 'Version $version disponible';
  }

  @override
  String extCheckRunning(String host) {
    return 'Vérification de $host…';
  }

  @override
  String extCheckUnreachable(String host) {
    return 'Impossible de joindre $host';
  }

  @override
  String extCheckBlocked(String host) {
    return '$host bloque cette application';
  }

  @override
  String extCheckElsewhere(String host) {
    return '$host mène à un autre site';
  }

  @override
  String extCheckNotCleared(String host) {
    return '$host attend toujours sa vérification';
  }

  @override
  String get extCheckOutdated =>
      'Nécessite un Android System WebView plus récent';

  @override
  String extCheckRefused(String host) {
    return '$host refuse encore cette application';
  }

  @override
  String extCheckKeepsAsking(String host) {
    return '$host redemande sans cesse une vérification';
  }

  @override
  String get extInstallCopy => 'Installer cette copie';

  @override
  String extInstallNamed(String name) {
    return 'Installer $name';
  }

  @override
  String extInstallCopyNamed(String name) {
    return 'Installer cette copie de $name';
  }

  @override
  String get extNotInAnyRepository => 'Dans aucun dépôt';

  @override
  String get extBadgeDown => 'En panne';

  @override
  String get extBadgeSlow => 'Lent';

  @override
  String get extBadgeBeta => 'Bêta';

  @override
  String get extBadgeNew => 'Nouveau';

  @override
  String extCountProviders(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString fournisseurs',
      one: '$countString fournisseur',
    );
    return '$_temp0';
  }

  @override
  String extCountInstalled(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString dans l\'appli';
  }

  @override
  String extCountNew(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString nouveautés',
      one: '$countString nouveauté',
    );
    return '$_temp0';
  }

  @override
  String get extRepoEmpty => 'Dépôt vide';

  @override
  String get extRepoFailed => 'Échec du chargement';

  @override
  String extRepoFrom(String name) {
    return 'Vient de $name';
  }

  @override
  String extCollectionFollows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Suit $countString dépôts',
      one: 'Suit $countString dépôt',
    );
    return '$_temp0';
  }

  @override
  String get extSectionListed => 'Dans les dépôts';

  @override
  String extSearchHint(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Rechercher dans $countString fournisseurs',
      one: 'Rechercher dans $countString fournisseur',
      zero: 'Rechercher un fournisseur',
    );
    return '$_temp0';
  }

  @override
  String extNoMatch(String query) {
    return 'Aucun fournisseur ne correspond à « $query »';
  }

  @override
  String get extNothingInstalled =>
      'Rien d\'installé pour le moment. Ouvrez un dépôt ci-dessous pour installer des fournisseurs.';

  @override
  String get extFirstRunTitle => 'Ajoutez un dépôt pour avoir des fournisseurs';

  @override
  String get extFirstRunBody =>
      'Les dépôts listent les fournisseurs que vous pouvez installer. Collez une adresse ou entrez un code.';

  @override
  String get extAddRepository => 'Ajouter un dépôt';

  @override
  String get refreshRepository => 'Actualiser';

  @override
  String extensionSystemOff(String system) {
    return '$system est désactivé';
  }

  @override
  String extFormSubtitle(String version) {
    return 'Paramètres · version $version';
  }

  @override
  String get extFormProviders => 'Fournisseurs';

  @override
  String get extFormNoneOn => 'Aucun fournisseur activé';

  @override
  String get extFormAddress => 'Adresse du site web';

  @override
  String get extFormAddressOwn => 'Celle de l\'extension';

  @override
  String get extFormAddressOther => 'Autre adresse…';

  @override
  String get extFormNothing => 'Il n\'y a rien à régler ici.';

  @override
  String get extFormSwitchOn =>
      'Tous les paramètres s\'affichent après activation.';

  @override
  String get extFormNotRunning => 'L\'extension ne fonctionne pas en ce moment';

  @override
  String get extFormReading => 'Chargement de ses paramètres…';

  @override
  String extFormMissing(String reason) {
    return 'Certains de ses paramètres manquent peut-être : $reason';
  }

  @override
  String get extFormDiscardTitle => 'Abandonner vos modifications ?';

  @override
  String get extFormDiscard => 'Abandonner';

  @override
  String get extFormKeepEditing => 'Continuer à modifier';

  @override
  String get extFormNotSaved =>
      'Impossible d\'enregistrer. Vos modifications sont toujours là. Réessayez.';

  @override
  String get extFormNoRoom =>
      'Impossible d\'enregistrer : cet appareil n\'a plus d\'espace. Vos modifications sont toujours là. Libérez de l\'espace, puis enregistrez à nouveau.';

  @override
  String get extFormSaved => 'Paramètres enregistrés';

  @override
  String extFormProvidersOff(int off, int all) {
    String _temp0 = intl.Intl.pluralLogic(
      off,
      locale: localeName,
      other: '$off fournisseurs sur $all désactivés',
      one: '$off fournisseur sur $all désactivé',
    );
    return '$_temp0';
  }

  @override
  String extSwapUnknown(String version, String repoName) {
    return 'La version $version de $repoName va remplacer votre copie, et ses mises à jour viendront ensuite uniquement de $repoName.';
  }

  @override
  String extSwapKeeps(String repoName) {
    return 'Les paramètres de cette extension, mots de passe compris, restent avec votre copie actuelle et reviennent si vous la reprenez. La nouvelle copie part de zéro. Installez-la seulement si vous faites confiance à $repoName.';
  }

  @override
  String playerGoOnFrom(String time) {
    return 'Reprendre à $time';
  }

  @override
  String playerGoOnFromOtherDevice(String time) {
    return 'Reprendre à $time, là où la lecture s\'est arrêtée sur un autre appareil';
  }

  @override
  String extInstallFrom(String name) {
    return 'Installer depuis $name';
  }

  @override
  String get extDetailUpdatesFrom => 'Mises à jour depuis';

  @override
  String get extDetailAlsoIn => 'Aussi dans';

  @override
  String extDetailVersionNewer(String version, String newer) {
    return '$version ($newer disponible)';
  }

  @override
  String get extDetailAuthors => 'Auteurs';

  @override
  String get extDetailLanguages => 'Langues';

  @override
  String get extDetailTypes => 'Types';

  @override
  String get extDetailSize => 'Taille';

  @override
  String get extDetailPackage => 'ID du paquet';

  @override
  String get extDetailUnlisted =>
      'Fonctionne toujours, mais sans nouvelles mises à jour';

  @override
  String extDetailUndo(String name) {
    return 'Réinstallez depuis $name pour annuler';
  }

  @override
  String extRemoveBody(String name) {
    return 'Les favoris de $name restent. Les paramètres de cette extension, mots de passe compris, restent sur cet appareil jusqu\'à ce que vous les supprimiez.';
  }

  @override
  String get extForget => 'Supprimer ses paramètres';

  @override
  String extForgetTitle(String name) {
    return 'Supprimer les paramètres de $name ?';
  }

  @override
  String get extForgetBody =>
      'Toutes ses données sur cet appareil seront supprimées, mots de passe compris. Une nouvelle installation partira de zéro.';

  @override
  String extForgotten(String name) {
    return 'Paramètres de $name supprimés';
  }

  @override
  String extToastInstalled(String name) {
    return 'Installation de $name terminée';
  }

  @override
  String extToastUpdated(String name) {
    return 'Mise à jour de $name terminée';
  }

  @override
  String extToastInstallFailed(String name) {
    return 'Impossible d\'installer $name';
  }

  @override
  String extToastUpdateFailed(String name) {
    return 'Impossible de mettre à jour $name';
  }

  @override
  String extToastRemoveFailed(String name) {
    return 'Impossible de supprimer $name';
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
          'Le dépôt et les $countString fournisseurs qui en viennent seront supprimés.',
      one:
          'Le dépôt et $countString fournisseur qui en vient seront supprimés.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoOnly => 'Le dépôt sera supprimé.';

  @override
  String get extRemoveRepoNothing => 'Rien n\'est installé depuis ce dépôt.';

  @override
  String extRemoveRepoMoves(int count, String name) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$countString fournisseurs restent et reçoivent leurs mises à jour de $name.',
      one:
          '$countString fournisseur reste et reçoit ses mises à jour de $name.',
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
          '$countString fournisseurs restent, mais ne reçoivent plus de mises à jour.',
      one:
          '$countString fournisseur reste, mais ne reçoit plus de mises à jour.',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveRepoSettings =>
      'Les paramètres de ce qui est supprimé, mots de passe compris, restent sur cet appareil.';

  @override
  String extRemoveRepoUnfollows(String name) {
    return 'La collection $name ne sera plus suivie.';
  }

  @override
  String get extRemoveRepoChanged => 'Quelque chose a changé entre-temps.';

  @override
  String extSwapRemoved(String version, String repoName) {
    return 'La version $version de $repoName sera installée, et ses mises à jour viendront ensuite uniquement de $repoName.';
  }

  @override
  String extSwapLeft(String repoName) {
    return 'Ce que la copie supprimée a laissé sur cet appareil, mots de passe compris, reste à elle : la nouvelle copie ne peut pas le lire. Installez-la seulement si vous faites confiance à $repoName.';
  }

  @override
  String get debrid => 'Debrid';

  @override
  String get debridAbout =>
      'Lit les torrents via votre service debrid, en liens directs.';

  @override
  String get debridNotPremium => 'Compte non premium';

  @override
  String debridCodeRefused(String service) {
    return '$service n\'accepte plus le code';
  }

  @override
  String get debridCodeUnread =>
      'Le code enregistré est illisible pour le moment';

  @override
  String get debridStoreUnread =>
      'Le stockage protégé est illisible pour le moment';

  @override
  String get debridService => 'Service';

  @override
  String get debridCode => 'Code';

  @override
  String get debridShowCode => 'Afficher le code';

  @override
  String debridCodeFrom(String page) {
    return 'Copiez-le depuis $page.';
  }

  @override
  String debridCodeNeeded(String service) {
    return 'Entrez votre code $service.';
  }

  @override
  String debridCodeNeededUnread(String service) {
    return 'Entrez votre code $service. Si un code est déjà enregistré, il est illisible pour le moment.';
  }

  @override
  String get debridCodeSaved => 'Un code est enregistré.';

  @override
  String get debridReplace => 'Remplacer';

  @override
  String debridCodeWrong(String service) {
    return '$service indique que ce code est incorrect. Copiez-le à nouveau depuis la page de votre compte.';
  }

  @override
  String debridNoAnswer(String service) {
    return '$service n\'a pas répondu à temps.';
  }

  @override
  String get debridOffline => 'Vous semblez être hors ligne.';

  @override
  String debridTrouble(String service) {
    return '$service a des difficultés en ce moment.';
  }

  @override
  String debridTooMany(String service) {
    return '$service a reçu trop de requêtes. Attendez une minute.';
  }

  @override
  String debridBlocked(String service) {
    return '$service refuse ce réseau. Un VPN ou votre fournisseur d\'accès peut en être la cause.';
  }

  @override
  String debridLocked(String service) {
    return '$service a bloqué ce compte.';
  }

  @override
  String debridSays(String service, String message) {
    return '$service indique : $message';
  }

  @override
  String debridAnswerUnread(String service) {
    return '$service a donné une réponse que SkyStream ne peut pas lire. Réessayez plus tard.';
  }

  @override
  String get debridNotSaved =>
      'Le code n\'a pas pu être enregistré. Le disque est-il plein ?';

  @override
  String get debridNotDeleted =>
      'Le code n\'a pas pu être supprimé. Le disque est-il plein ?';

  @override
  String get debridCodeUnreadNote =>
      'Le code enregistré est illisible pour le moment. Debrid reste désactivé en attendant.';

  @override
  String get debridStoreUnreadNote =>
      'Le stockage protégé est illisible pour le moment. Un code qui y est enregistré ne fonctionne pas en attendant.';

  @override
  String get debridDisconnectBody =>
      'Le code enregistré sera supprimé. Pour vous reconnecter, vous devrez l\'entrer à nouveau.';

  @override
  String get libraryReasonDebridSignIn =>
      'Connectez-vous à votre service debrid';

  @override
  String get libraryReasonDebridAccount =>
      'Le compte debrid n\'accepte plus rien';

  @override
  String get libraryReasonDebridFetch =>
      'Le service debrid n\'a pas pu le récupérer';

  @override
  String get libraryDebridFetches => 'Votre service debrid récupère ce fichier';

  @override
  String get libraryNoticeOpen => 'Ouvrez SkyStream pour continuer.';

  @override
  String libraryNoticeCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString téléchargements',
      one: '$countString téléchargement',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeFinishedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count téléchargements terminés',
      one: '$count téléchargement terminé',
    );
    return '$_temp0';
  }

  @override
  String libraryNoticeStoppedMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count téléchargements arrêtés',
      one: '$count téléchargement arrêté',
    );
    return '$_temp0';
  }

  @override
  String get libraryNoticeNoMemory =>
      'En attente de mémoire vive libre sur cet appareil';

  @override
  String extInstallAll(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Tout installer ($countString)';
  }

  @override
  String get extAllInstalled => 'Tout est installé';

  @override
  String get extStop => 'Arrêter';

  @override
  String extInstallingOf(int at, int total) {
    final intl.NumberFormat atNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String atString = atNumberFormat.format(at);
    final intl.NumberFormat totalNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String totalString = totalNumberFormat.format(total);

    return 'Installation $atString sur $totalString…';
  }

  @override
  String extCountFailed(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString échecs',
      one: '$countString échec',
    );
    return '$_temp0';
  }

  @override
  String get extInstallStopped => 'Arrêté';

  @override
  String extCountElsewhere(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString viennent d\'un autre dépôt',
      one: '$countString vient d\'un autre dépôt',
    );
    return '$_temp0';
  }

  @override
  String extInstalledFrom(String name) {
    return 'Copie venant de $name';
  }

  @override
  String get extStopFollowing => 'Ne plus suivre';

  @override
  String extStopFollowingAsk(String name) {
    return 'Ne plus suivre $name ?';
  }

  @override
  String get extStopFollowingBody =>
      'Les dépôts déjà ajoutés restent, avec leurs extensions. Les nouveaux ne seront plus ajoutés.';

  @override
  String get extCollectionBrought => 'Dépôts ajoutés';

  @override
  String extCollectionMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count autres de sa liste ne sont pas ici.',
      one: '$count autre de sa liste n\'est pas ici.',
    );
    return '$_temp0';
  }

  @override
  String get extCollectionBroughtNone => 'Aucun de ses dépôts n\'est ici.';

  @override
  String get extAddHelp => 'Collez une adresse ou entrez un code.';

  @override
  String get extAddField => 'Adresse ou code du dépôt';

  @override
  String get extAddPaste => 'Coller';

  @override
  String get extAddNothingToPaste => 'Aucun texte à coller';

  @override
  String get extAddAdd => 'Ajouter';

  @override
  String get extAddAdding => 'Ajout…';

  @override
  String extAddReading(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      done,
      locale: localeName,
      other: '$done dépôts sur $total…',
      one: '$done dépôt sur $total…',
    );
    return '$_temp0';
  }

  @override
  String extAddOpenPage(String page) {
    return 'Ouvrir $page';
  }

  @override
  String extAddAdded(String name, String what) {
    return '$name ajouté · $what';
  }

  @override
  String extAddAddedNamed(String name) {
    return 'Collection $name ajoutée';
  }

  @override
  String extAddFollowed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dépôts ajoutés depuis $name',
      one: '$count dépôt ajouté depuis $name',
    );
    return '$_temp0';
  }

  @override
  String extAddFollowedSome(int count, int total, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dépôts sur $total ajoutés depuis $name',
      one: '$count dépôt sur $total ajouté depuis $name',
    );
    return '$_temp0';
  }

  @override
  String extAddAlready(String name) {
    return 'Déjà ajouté · $name';
  }

  @override
  String get extSettingsNeedsAttention => 'Paramètres, attention requise';

  @override
  String extNewsUpdatedOne(String name) {
    return 'Mise à jour faite : $name';
  }

  @override
  String extNewsUpdatedTwo(String first, String second) {
    return 'Mises à jour faites : $first et $second';
  }

  @override
  String extNewsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fournisseurs mis à jour',
      one: '$count fournisseur mis à jour',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOne(String name) {
    return 'Nouveau fournisseur : $name';
  }

  @override
  String extNewsFreshTwo(String first, String second) {
    return 'Nouveaux fournisseurs : $first et $second';
  }

  @override
  String extNewsFresh(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nouveaux fournisseurs',
      one: '$count nouveau fournisseur',
    );
    return '$_temp0';
  }

  @override
  String extNewsUpdatedExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions mises à jour',
      one: '$count extension mise à jour',
    );
    return '$_temp0';
  }

  @override
  String extNewsFreshOneExtension(String name) {
    return 'Nouvelle extension : $name';
  }

  @override
  String extNewsFreshTwoExtensions(String first, String second) {
    return 'Nouvelles extensions : $first et $second';
  }

  @override
  String extNewsFreshExtensions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nouvelles extensions',
      one: '$count nouvelle extension',
    );
    return '$_temp0';
  }

  @override
  String extSwapMayKeep(String repoName) {
    return 'On ignore à quel dépôt correspondent les paramètres de cette extension : la nouvelle copie pourra peut-être les lire, mots de passe compris. Installez-la seulement si vous faites confiance à $repoName.';
  }

  @override
  String extSwapGets(String repoName) {
    return 'Les paramètres de cette extension, mots de passe compris, étaient pour la copie de $repoName : la nouvelle copie les reçoit. Installez-la seulement si vous faites confiance à $repoName.';
  }

  @override
  String extSwapKeepsFor(String source, String repoName) {
    return 'Les paramètres de cette extension, mots de passe compris, sont conservés pour la copie de $source. La nouvelle copie ne peut pas les lire. Installez-la seulement si vous faites confiance à $repoName.';
  }

  @override
  String extSwapGoesBack(String repoName) {
    return 'Les paramètres de cette extension, mots de passe compris, restent avec votre copie actuelle. La nouvelle copie retrouve ceux de votre ancienne copie de $repoName. Installez-la seulement si vous faites confiance à $repoName.';
  }

  @override
  String extKeptFrom(String source) {
    return 'Les paramètres de $source sont conservés. Cette copie ne peut pas les lire.';
  }

  @override
  String get extKeptOld =>
      'D\'anciens paramètres sont conservés, mais on ignore pour quel dépôt. Cette copie ne peut pas les lire.';

  @override
  String get extKeptUse => 'Les utiliser ici';

  @override
  String extKeptUseFrom(String source) {
    return 'Utiliser les paramètres de $source';
  }

  @override
  String get extKeptUseOld => 'Utiliser les anciens paramètres';

  @override
  String extKeptTitle(String name) {
    return 'Utiliser ici ces paramètres de $name ?';
  }

  @override
  String extKeptBody(String name, String source, String repoName) {
    return 'Cette copie de $name pourra alors lire vos paramètres pour $source, mots de passe compris, et ceux de cette copie seront perdus. Faites-le seulement si vous faites confiance à $repoName.';
  }

  @override
  String extKeptBodyOld(String name, String repoName) {
    return 'On ignore à quel dépôt correspondent ces paramètres. Cette copie de $name pourra alors les lire, mots de passe compris, et ceux de cette copie seront perdus. Faites-le seulement si vous faites confiance à $repoName.';
  }

  @override
  String extKeptUsed(String name) {
    return '$name les utilise maintenant';
  }

  @override
  String get titleChannelDetails => 'Détails de la chaîne';

  @override
  String playerQualityLowered(String quality, String better) {
    return 'Maintenant en $quality. $better est trop lourd pour cet appareil.';
  }

  @override
  String get titleDownloadByDebrid =>
      'Votre service debrid récupère ce fichier';

  @override
  String get titleDownloadAllByDebrid =>
      'Votre service debrid récupère ces épisodes';

  @override
  String titleDebridRefused(String service) {
    return '$service refuse le code';
  }

  @override
  String titleDebridRefusedWay(
    String settings,
    String accounts,
    String debrid,
  ) {
    return 'Entrez-le à nouveau dans $settings › $accounts › $debrid.';
  }

  @override
  String extRowMoved(String name) {
    return 'Mises à jour désormais depuis $name';
  }

  @override
  String get extAboutProvider => 'À propos de ce fournisseur';

  @override
  String extHubPaused(String system) {
    return '$system désactivé · mises à jour en pause';
  }

  @override
  String get extNuvioSwitch => 'Scrapers Nuvio';

  @override
  String get extNuvioOn =>
      'Trouvent des sources de films et de séries, en plus de vos autres extensions.';

  @override
  String get extNuvioOff =>
      'Désactivé : aucun scraper ne cherche de sources. Rien n\'est supprimé.';

  @override
  String get extLeftForgetOne => 'Supprimer ses paramètres';

  @override
  String get extLeftForget => 'Supprimer leurs paramètres';

  @override
  String extLeftBehind(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString fournisseurs ont laissé des paramètres',
      one: '$countString fournisseur a laissé des paramètres',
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
      other: '$countString ont laissé des paramètres',
      one: '$countString a laissé des paramètres',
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
      other: 'Supprimer les paramètres de $countString fournisseurs ?',
      one: 'Supprimer les paramètres de $countString fournisseur ?',
    );
    return '$_temp0';
  }

  @override
  String get extLeftBody =>
      'Les mots de passe aussi. Cette action est irréversible.';

  @override
  String extLeftForgotten(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Paramètres de $countString fournisseurs supprimés',
      one: 'Paramètres de $countString fournisseur supprimés',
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
      other:
          'Impossible de supprimer les paramètres de $countString fournisseurs',
      one: 'Impossible de supprimer les paramètres de $countString fournisseur',
    );
    return '$_temp0';
  }

  @override
  String get extLeftNone => 'Il n\'y a plus de paramètres à supprimer';

  @override
  String extHubUpdatingExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mise à jour de $countString extensions…',
      one: 'Mise à jour de $countString extension…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineExtensions => 'Hors ligne · extensions utilisables';

  @override
  String get extHubAutomaticExtensions => 'Mise à jour automatique';

  @override
  String extCountExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString extensions',
      one: '$countString extension',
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
      other: 'Rechercher dans $countString extensions',
      one: 'Rechercher dans $countString extension',
      zero: 'Rechercher une extension',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchExtensions(String query) {
    return 'Aucune extension ne correspond à « $query »';
  }

  @override
  String get extNothingInstalledExtensions =>
      'Rien d\'installé pour le moment. Ouvrez un dépôt ci-dessous pour installer des extensions.';

  @override
  String get extFirstRunExtensionsTitle =>
      'Ajoutez un dépôt pour avoir des extensions';

  @override
  String get extFirstRunExtensionsBody =>
      'Les dépôts listent les extensions que vous pouvez installer. Collez une adresse ou entrez un code.';

  @override
  String extRemoveRepoGoesExtensions(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Le dépôt et les $countString extensions qui en viennent seront supprimés.',
      one: 'Le dépôt et $countString extension qui en vient seront supprimés.',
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
          '$countString extensions restent, mais ne reçoivent plus de mises à jour.',
      one: '$countString extension reste, mais ne reçoit plus de mises à jour.',
    );
    return '$_temp0';
  }

  @override
  String get extAboutExtension => 'À propos de cette extension';

  @override
  String get extAboutScraper => 'À propos de ce scraper';

  @override
  String extRemoveBodyBookmarks(String name) {
    return 'Les favoris de $name restent.';
  }

  @override
  String get extAddHelpLink =>
      'Collez une adresse ou un lien cloudstreamrepo://, ou entrez un code.';

  @override
  String get extAddsRepositories => 'Sert à ajouter des dépôts';

  @override
  String extNamesAndMore(String names, int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names et $countString autres',
      one: '$names et $countString autre',
    );
    return '$_temp0';
  }

  @override
  String extRowNewerPaused(String version, String system) {
    return 'La version $version est prête. Elle s\'installera quand $system sera activé.';
  }

  @override
  String extAddedBy(String name) {
    return 'Ajouté par $name';
  }

  @override
  String extOpenSite(String host) {
    return 'Ouvrir $host';
  }

  @override
  String extSupportCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Assistance ($countString)';
  }

  @override
  String get extWindowOpening => 'Ouverture des paramètres…';

  @override
  String get extWindowOpeningMessages => 'Ouverture des messages…';

  @override
  String get extWindowNone => 'N\'a plus de fenêtre de paramètres';

  @override
  String get extWindowNoMessages => 'Plus aucun message';

  @override
  String get extWindowNotOpened => 'Sa fenêtre n\'a pas pu s\'ouvrir';

  @override
  String get extWindowApplying => 'Application des paramètres…';

  @override
  String get extWindowApplied => 'Paramètres appliqués';

  @override
  String get extWindowNotApplied =>
      'Paramètres enregistrés, mais le chargement échoue';

  @override
  String get extWindowStopped => 'Sa fenêtre s\'est arrêtée';

  @override
  String extWhy(String what, String why) {
    return '$what : $why';
  }

  @override
  String get libraryOnlyOneHere =>
      'Cet appareil a peu de mémoire vive et se limite à 1';

  @override
  String get extFormPassword => 'Un mot de passe est enregistré';

  @override
  String get extFormPasswordShut =>
      'Un mot de passe est enregistré, mais illisible pour le moment';

  @override
  String get extFormPasswordLost =>
      'Le mot de passe enregistré n\'est plus lisible';

  @override
  String get extFormPasswordReplace => 'Remplacer';

  @override
  String get extFormPasswordRemove => 'Supprimer';

  @override
  String get extFormPasswordGoes => 'Sera supprimé à l\'enregistrement';

  @override
  String get extFormPasswordEmpty =>
      'Laissez ce champ vide pour garder le mot de passe enregistré.';

  @override
  String get extFormNoNumber => 'Ce n\'est pas un nombre';

  @override
  String get extFormNotChosen => 'Aucun choix';

  @override
  String get extFormDefaults => 'Valeurs par défaut';

  @override
  String get extFormShut =>
      'Le mot de passe enregistré est illisible pour le moment, car le stockage protégé de cet appareil ne répond pas. En attendant, ce scraper ne fonctionne pas.';

  @override
  String get extFormLost =>
      'Certains de ses paramètres enregistrés ne sont plus lisibles sur cet appareil. Entrez-les à nouveau et enregistrez pour que ce scraper fonctionne.';

  @override
  String get extFormKeyShut =>
      'Impossible d\'enregistrer : le stockage protégé de cet appareil ne répond pas. Vos modifications sont toujours là. Réessayez, ou choisissez « Enregistrer quand même » : vous devrez alors entrer à nouveau tous les autres mots de passe enregistrés pour des scrapers.';

  @override
  String get extFormUnread =>
      'Ses paramètres enregistrés sont illisibles pour le moment. Ils sont conservés.';

  @override
  String extFormNoFields(String reason) {
    return '$reason. Ses paramètres enregistrés sont conservés.';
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

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString activés',
      one: '$countString activé',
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
      other: '$countString supprimés',
      one: '$countString supprimé',
    );
    return '$_temp0';
  }

  @override
  String get extNotCheckedNow => 'non vérifié';

  @override
  String extSearchHintScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Rechercher dans $countString scrapers',
      one: 'Rechercher dans $countString scraper',
      zero: 'Rechercher un scraper',
    );
    return '$_temp0';
  }

  @override
  String extNoMatchScrapers(String query) {
    return 'Aucun scraper ne correspond à « $query »';
  }

  @override
  String get extNothingOn =>
      'Aucun scraper n\'est activé. Ouvrez un dépôt ci-dessous pour en activer.';

  @override
  String get extFirstRunScrapersTitle =>
      'Ajoutez un dépôt pour avoir des scrapers';

  @override
  String get extFirstRunScrapersBody =>
      'Les dépôts listent les scrapers que vous pouvez activer. Collez l\'adresse d\'un dépôt.';

  @override
  String extHubUpdatingScrapers(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mise à jour de $countString scrapers…',
      one: 'Mise à jour de $countString scraper…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineScrapers => 'Hors ligne · scrapers inchangés';

  @override
  String get extHubAutomaticScrapers => 'Mise à jour automatique';

  @override
  String get extTest => 'Tester';

  @override
  String get extTesting => 'Test en cours…';

  @override
  String extTestSources(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString sources',
      one: '$countString source',
    );
    return '$_temp0';
  }

  @override
  String extTestHeight(String height) {
    return 'jusqu\'à ${height}p';
  }

  @override
  String get extTestNone => 'Aucune source pour le titre de test';

  @override
  String get extTestNoneWhy =>
      'Un scraper pour un petit site ou un site régional peut simplement ne pas l\'avoir';

  @override
  String get extTestFailed => 'Échec du test';

  @override
  String extTestFailedWhy(String reason) {
    return 'Échec du test : $reason';
  }

  @override
  String get extPasswordMissing => 'Mot de passe manquant';

  @override
  String get extPasswordMissingWhy =>
      'Cet appareil ne peut pas lire celui qui était enregistré. Entrez-le à nouveau dans les paramètres du scraper.';

  @override
  String extLeftOut(String name) {
    return 'Ne fonctionne pas avec $name';
  }

  @override
  String get extLeftOutWhy =>
      'Un seul des deux peut être activé. Pour utiliser celui-ci, désactivez l\'autre';

  @override
  String get extBadgeOffByDefault => 'Désactivé par défaut';

  @override
  String get extBadgeLimited => 'Limité';

  @override
  String get extBadgeNotHere => 'Pas pour cet appareil';

  @override
  String get extMarkOffByDefault =>
      'Son auteur le laisse désactivé jusqu\'à ce que vous l\'activiez';

  @override
  String get extMarkLimited =>
      'Son auteur indique qu\'il trouve peu de sources';

  @override
  String get extMarkNotHere =>
      'Son auteur l\'a conçu pour d\'autres types d\'appareils : impossible de l\'activer ici';

  @override
  String get extDetailFormats => 'Formats';

  @override
  String get extTurnAllOn => 'Tout activer';

  @override
  String get extTurnAllOff => 'Tout désactiver';

  @override
  String extTurnedOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers activés',
      one: '$countString scraper activé',
      zero: 'Tous étaient déjà activés',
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
      other: '$countString scrapers désactivés',
      one: '$countString scraper désactivé',
      zero: 'Tous étaient déjà désactivés',
    );
    return '$_temp0';
  }

  @override
  String get extRemoveScrapers =>
      'Ses scrapers seront supprimés de cet appareil, avec leurs paramètres et leurs mots de passe. Les paramètres utilisés aussi par un scraper d\'un autre dépôt restent.';

  @override
  String extRemoveScrapersOn(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString scrapers de ce dépôt sont activés.',
      one: '$countString scraper de ce dépôt est activé.',
      zero: 'Aucun scraper de ce dépôt n\'est activé.',
    );
    return '$_temp0';
  }

  @override
  String get extAddHelpAddress =>
      'Collez l\'adresse du manifeste d\'un dépôt Nuvio.';

  @override
  String get extAddFieldAddress => 'Adresse du dépôt';

  @override
  String get libraryFolderLost =>
      'Sera enregistré dans les fichiers de SkyStream. L\'application ne peut plus utiliser votre ancien dossier de téléchargement.';

  @override
  String migrationPartFailed(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Impossible de récupérer vos paramètres.',
      'secrets': 'Impossible de récupérer vos identifiants.',
      'history': 'Impossible de récupérer votre historique de lecture.',
      'library': 'Impossible de récupérer vos favoris.',
      'downloads': 'Impossible de récupérer vos téléchargements.',
      'extensionData': 'Impossible de récupérer les données de vos extensions.',
      'extensions': 'Impossible de récupérer vos extensions.',
      'other': 'Impossible de récupérer une partie de votre bibliothèque.',
    });
    return '$_temp0';
  }

  @override
  String get migrationPartHint =>
      'Réessayez, ou passez cette partie. Elle reste sur cet appareil.';

  @override
  String migrationStoppedAt(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Elle s\'est arrêtée à vos paramètres.',
      'secrets': 'Elle s\'est arrêtée à vos identifiants.',
      'history': 'Elle s\'est arrêtée à votre historique de lecture.',
      'library': 'Elle s\'est arrêtée à vos favoris.',
      'downloads': 'Elle s\'est arrêtée à vos téléchargements.',
      'extensionData': 'Elle s\'est arrêtée aux données de vos extensions.',
      'extensions': 'Elle s\'est arrêtée à vos extensions.',
      'other': 'Elle s\'est arrêtée à une partie de votre bibliothèque.',
    });
    return '$_temp0 Réessayez, ou passez cette partie. Elle reste sur cet appareil.';
  }

  @override
  String get migrationStoppedAgain =>
      'Réessayez, ou passez la suite. Elle reste sur cet appareil.';

  @override
  String get migrationNoRoom => 'Il n\'y a plus d\'espace sur cet appareil.';

  @override
  String get migrationNoRoomHint =>
      'Libérez de l\'espace, puis réessayez. Ou ouvrez SkyStream maintenant : un nouvel essai aura lieu au prochain démarrage.';

  @override
  String get migrationNoRoomOnly => 'Libérez de l\'espace, puis réessayez.';

  @override
  String get migrationNotRead =>
      'La mise à jour de votre bibliothèque n\'a pas abouti.';

  @override
  String get migrationNotReadHint =>
      'Réessayez. Ou ouvrez SkyStream maintenant : un nouvel essai aura lieu au prochain démarrage.';

  @override
  String get migrationTryAgain => 'Réessayer';

  @override
  String get migrationContinue => 'Passer la partie';

  @override
  String get migrationContinueRest => 'Passer la suite';

  @override
  String get migrationNotNow => 'Pas maintenant';

  @override
  String get importNewsTitle =>
      'Tout n\'a pas été récupéré de l\'ancienne version';

  @override
  String importNewsPart(String part) {
    String _temp0 = intl.Intl.selectLogic(part, {
      'settings': 'Paramètres',
      'secrets': 'Identifiants',
      'history': 'Historique de lecture',
      'library': 'Favoris',
      'downloads': 'Téléchargements',
      'extensionData': 'Données des extensions',
      'extensions': 'Extensions',
      'other': 'Une partie de votre bibliothèque',
    });
    return '$_temp0';
  }

  @override
  String importNewsStays(String settings, String app) {
    return 'Les données de l\'ancienne version sont toujours sur cet appareil. Réessayez maintenant, ou plus tard dans $settings › $app.';
  }

  @override
  String importNewsExtensions(int count, String settings) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count extensions sont à réinstaller',
      one: '$count extension est à réinstaller',
    );
    return '$_temp0 depuis $settings.';
  }

  @override
  String importNewsSignIns(String settings, String accounts) {
    return 'Si vous utilisiez des services de suivi, reconnectez-vous dans $settings › $accounts.';
  }

  @override
  String get homeNoPageBody =>
      'Vos extensions n\'ont pas de page pour l\'accueil. Trouvez des titres dans Explorer ou dans Recherche.';

  @override
  String get extAddonsTitle => 'Vos add-ons';

  @override
  String get extAddonsOrder =>
      'Consultés dans cet ordre. Les détails d\'un titre viennent du premier qui les a.';

  @override
  String get extAddonsNone =>
      'Aucun add-on pour le moment. Ajoutez-en un par son adresse, ou choisissez-en un ci-dessous.';

  @override
  String get extAddonLink => 'Lien de l\'add-on';

  @override
  String get extAddonHelp =>
      'Collez l\'adresse d\'un add-on ou son lien stremio://. Si vous le configurez sur son site, copiez ensuite le lien de son bouton Install.';

  @override
  String get extAddonCatalogs => 'Catalogues';

  @override
  String extAddonAnswered(String when) {
    return 'A répondu $when';
  }

  @override
  String extAddonNoAnswer(String when, String reason) {
    return 'Pas de réponse ($when) : $reason';
  }

  @override
  String get extAddonNeedsSetup => 'Non configuré';

  @override
  String get extAddonOffHelps =>
      'Désactivé. Fournit toujours les détails et la recherche aux autres add-ons.';

  @override
  String get extAddonSetUp => 'Configurer';

  @override
  String extAddonSetUpNamed(String name) {
    return 'Configurer $name';
  }

  @override
  String extAddonSetUpElsewhere(String host) {
    return 'Configurez-le à l\'adresse $host depuis un téléphone ou un ordinateur, puis ajoutez le lien obtenu.';
  }

  @override
  String get extAddonConfigure => 'Configurer dans le navigateur';

  @override
  String get extAddonAgain => 'Ajouter à nouveau';

  @override
  String extAddonAgainNamed(String name) {
    return 'Ajouter $name à nouveau';
  }

  @override
  String extAddonPriority(int place, int count) {
    return 'Priorité $place sur $count';
  }

  @override
  String get extAddonMoveUp => 'Monter';

  @override
  String get extAddonMoveDown => 'Descendre';

  @override
  String get extAddonCheck => 'Vérifier cet add-on';

  @override
  String get extAddonHelps => 'Aider les autres add-ons';

  @override
  String get extAddonHelpsLine =>
      'Fournit les détails et la recherche quand d\'autres add-ons n\'en ont pas. Sans cela, certains titres ne s\'ouvrent pas.';

  @override
  String get extAddonRemoveBody =>
      'Ses catalogues et ses sources disparaissent. Vos favoris venant de cet add-on restent, et s\'ouvrent si un autre add-on les a.';

  @override
  String get extAddonRemoveHelps =>
      'Il fournit toujours les détails et la recherche aux autres add-ons.';

  @override
  String extAddonReplaced(String name) {
    return '$name mis à jour. La nouvelle configuration a remplacé l\'ancienne.';
  }

  @override
  String get extAddonServer => 'Serveur';

  @override
  String get extAddonGives => 'Ce qu\'il fournit';

  @override
  String get extAddonAbout => 'À propos de cet add-on';

  @override
  String extAddonSearchHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Rechercher dans $count add-ons',
      one: 'Rechercher dans $count add-on',
      zero: 'Rechercher un add-on',
    );
    return '$_temp0';
  }

  @override
  String extAddonNoMatch(String query) {
    return 'Aucun add-on ne correspond à « $query »';
  }

  @override
  String get extAboutCinemeta =>
      'Les listes de films et de séries de Stremio, avec leurs détails';

  @override
  String get extAboutOpenSubtitles => 'Sous-titres dans de nombreuses langues';

  @override
  String get extDiscoverTitle => 'Découvrir';

  @override
  String extDiscoverFailed(String reason) {
    return 'La liste Découvrir n\'a pas pu se charger : $reason';
  }

  @override
  String get extDiscoverEmpty => 'La liste de Stremio est vide pour le moment.';

  @override
  String get extDiscoverOffline =>
      'Vous êtes hors ligne. Réessayez une fois la connexion revenue.';

  @override
  String get extDiscoverUnread =>
      'La liste de Stremio n\'a pas pu être lue. Réessayez plus tard.';

  @override
  String extHubCheckingAddons(int done, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Add-on $done sur $total : vérification…',
      one: 'Vérification de $total add-on…',
    );
    return '$_temp0';
  }

  @override
  String get extHubOfflineAddons => 'Hors ligne · connexion nécessaire';

  @override
  String extHubNotCheckedAddons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Impossible de vérifier $count add-ons',
      one: 'Impossible de vérifier $count add-on',
    );
    return '$_temp0';
  }

  @override
  String get extHubAutomaticAddons => 'Mise à jour automatique';

  @override
  String get extUpdateWebView => 'Mettre à jour WebView';

  @override
  String get libraryAllDownloads => 'Tous les téléchargements';

  @override
  String extHomeShows(String name) {
    return 'L\'accueil affiche maintenant $name';
  }

  @override
  String get extAddonOnExplore => 'Ses catalogues sont dans Explorer';

  @override
  String get extensionPageAsks => 'Une page web';

  @override
  String get extListInstalled => 'Tout ce qui est installé';

  @override
  String get extReposInUse => 'Dépôts utilisés';

  @override
  String get extReposMore => 'Autres dépôts';

  @override
  String extSearchRepositories(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Rechercher dans $countString dépôts',
      one: 'Rechercher dans $countString dépôt',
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

    return 'Installé : $countString sur $totalString';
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
      other: '$countString sur $totalString activés',
      one: '$countString sur $totalString activé',
    );
    return '$_temp0';
  }

  @override
  String playerSubtitleKeyRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service n\'accepte pas votre clé. Entrez-la à nouveau dans $settings › $accounts.';
  }

  @override
  String playerSubtitleSignInRefused(
    String service,
    String settings,
    String accounts,
  ) {
    return '$service n\'accepte pas votre nom ou votre mot de passe. Entrez-les à nouveau dans $settings › $accounts.';
  }

  @override
  String get extReposFollowed => 'Listes suivies';

  @override
  String playerQualityLoweredSlow(String quality, String better) {
    return 'Maintenant en $quality. La connexion est trop lente pour $better.';
  }

  @override
  String playerSourceChangedSlow(String source, String before) {
    return 'Maintenant avec $source. $before chargeait trop lentement.';
  }

  @override
  String playerTooSlowOffer(String options, String tab) {
    return 'Cette source charge trop lentement. Autres : $options › $tab';
  }

  @override
  String playOnDevice(String name) {
    return 'Lire sur $name';
  }

  @override
  String playOnSent(String name) {
    return 'Envoyé vers $name';
  }

  @override
  String playOnNotReached(String name) {
    return '$name ne répond pas. Ouvrez SkyStream sur cet appareil ; les deux doivent être sur le même Wi-Fi.';
  }

  @override
  String playOnRefused(String name) {
    return '$name n\'a pas pu ouvrir ce titre.';
  }

  @override
  String get phoneRemote => 'Télécommande sur téléphone';

  @override
  String get phoneRemoteLineHere =>
      'Utilisez un téléphone pour contrôler SkyStream ici';

  @override
  String get phoneRemoteLinePhone =>
      'Contrôlez SkyStream sur votre TV ou votre ordinateur';

  @override
  String get remoteAllow => 'Autoriser les téléphones à contrôler SkyStream';

  @override
  String get remoteAllowLine => 'Par votre réseau domestique, sans Internet';

  @override
  String get remoteStepNetwork =>
      'Connectez le téléphone au même réseau domestique.';

  @override
  String remoteStepOpen(String settings, String page) {
    return 'Sur le téléphone, ouvrez SkyStream, puis $settings › $page.';
  }

  @override
  String remoteStepChoose(String name) {
    return 'Choisissez-y $name et entrez ce code :';
  }

  @override
  String get remoteScan =>
      'Ou scannez ce QR code avec l\'appareil photo du téléphone.';

  @override
  String get remoteQrCode => 'QR code pour connecter un téléphone';

  @override
  String remoteAddressHere(String address) {
    return 'Le téléphone ne le trouve pas ? Entrez-y cette adresse : $address';
  }

  @override
  String get remoteCodeSpent => 'Trop de codes incorrects ont été reçus.';

  @override
  String get remotePhones => 'Téléphones';

  @override
  String get remotePhoneUnnamed => 'Un téléphone';

  @override
  String get remoteForgetPhone =>
      'Il ne pourra plus contrôler SkyStream ici tant que vous ne l\'aurez pas reconnecté.';

  @override
  String get remoteForgetDevice =>
      'Ce téléphone ne pourra plus contrôler cet appareil tant que vous ne les aurez pas reconnectés.';

  @override
  String get remoteNotSeen =>
      'Les téléphones ne peuvent pas trouver cet appareil tout seuls. Entrez son adresse sur le téléphone.';

  @override
  String get remoteNotAllowed =>
      'SkyStream n\'est pas autorisé à rechercher des appareils sur votre réseau. Autorisez-le dans les réglages de cet appareil, sous Réseau local.';

  @override
  String get remoteNotOpened => 'Impossible d\'activer la télécommande.';

  @override
  String get remoteNoNetwork =>
      'Cet appareil n\'est pas sur un réseau domestique.';

  @override
  String get remoteWindows =>
      'Aucun téléphone n\'arrive à se connecter ? Définissez ce réseau comme privé dans Windows. Si cela ne suffit pas, un administrateur doit autoriser SkyStream dans le pare-feu.';

  @override
  String get remoteYourDevices => 'Vos appareils';

  @override
  String get remoteNearby => 'Sur ce réseau';

  @override
  String get remoteLooking => 'Recherche de TV et d\'ordinateurs…';

  @override
  String remoteHowTo(String settings, String page) {
    return 'Sur la TV ou l\'ordinateur, ouvrez SkyStream, puis $settings › $page, et activez l\'option. Les deux appareils doivent être sur le même Wi-Fi. Cela ne marche pas sur les réseaux qui isolent les appareils, comme dans les hôtels.';
  }

  @override
  String get remoteTypeAddress => 'Entrer une adresse';

  @override
  String get remoteTypeAddressLine =>
      'Elle s\'affiche sur la TV ou l\'ordinateur, sous le code';

  @override
  String get remoteAddress => 'Adresse';

  @override
  String get remoteAddressWrong =>
      'Ce n\'est pas une adresse de réseau domestique';

  @override
  String get remoteNobodyThere => 'SkyStream ne répond pas à cette adresse';

  @override
  String remoteCodeHelp(String name) {
    return 'Entrez les six chiffres affichés par $name.';
  }

  @override
  String get remoteConnect => 'Connecter';

  @override
  String remoteInvite(String name) {
    return 'Connecter ce téléphone à $name ?';
  }

  @override
  String get remoteInviteBody => 'Il pourra alors y contrôler SkyStream.';

  @override
  String remoteInviteKnown(String name) {
    return 'La connexion avec $name existe déjà. Refaites-la seulement si vous venez de scanner le code sur son écran.';
  }

  @override
  String get remoteWrongCode =>
      'Ce code est incorrect. Regardez l\'écran et entrez-le de nouveau.';

  @override
  String remoteShowsNone(String name, String settings, String page) {
    return '$name n\'affiche aucun code pour le moment. Ouvrez-y $settings › $page.';
  }

  @override
  String remoteBusy(String name) {
    return '$name est en train de connecter un autre téléphone. Réessayez dans un instant.';
  }

  @override
  String remoteForgotten(String name) {
    return '$name ne reconnaît plus ce téléphone. Connectez-le de nouveau.';
  }

  @override
  String remoteVersions(String name) {
    return 'Mettez à jour SkyStream sur ce téléphone et sur $name.';
  }

  @override
  String remoteConnecting(String name) {
    return 'Connexion à $name…';
  }

  @override
  String remotePlayingOn(String name) {
    return 'Lecture sur $name';
  }

  @override
  String remoteTitleLooking(String title) {
    return 'Recherche du titre $title…';
  }

  @override
  String remoteTitleMissing(String title) {
    return 'Aucune de vos extensions n\'a $title.';
  }

  @override
  String get remoteButtons => 'Boutons';

  @override
  String get remoteKeyboard => 'Clavier';

  @override
  String remoteTypeOn(String name) {
    return 'Écrire sur $name';
  }

  @override
  String get remoteTypeHidden =>
      'Ce qui y est déjà écrit ne s\'affiche pas ici.';

  @override
  String get remoteUp => 'Haut';

  @override
  String get remoteDown => 'Bas';

  @override
  String get profiles => 'Profils';

  @override
  String get profilesLine => 'À chaque personne son historique et ses favoris';

  @override
  String get profilesNote =>
      'Chaque profil a son propre historique, ses favoris et ses comptes de suivi.';

  @override
  String get profilesSwitch =>
      'Pour changer de profil, appuyez sur l\'image en haut de la page Accueil.';

  @override
  String get profileSwitch => 'Changer de profil';

  @override
  String get profileWho => 'Qui regarde ?';

  @override
  String get profileAdd => 'Ajouter un profil';

  @override
  String get profilesEdit => 'Modifier les profils';

  @override
  String get profileEdit => 'Modifier le profil';

  @override
  String get profileFirst => 'Profil 1';

  @override
  String profileLocked(String name) {
    return '$name, avec code PIN';
  }

  @override
  String get profileName => 'Nom';

  @override
  String get profileNameNeeded => 'Entrez un nom';

  @override
  String profileNameLong(int count) {
    return '$count caractères maximum';
  }

  @override
  String profilesFull(int count) {
    return 'Cet appareil peut contenir $count profils';
  }

  @override
  String get profilePin => 'Code PIN';

  @override
  String get profilePinAsked => 'Demandé à l\'ouverture de ce profil';

  @override
  String get profilePinChange => 'Changer le code PIN';

  @override
  String profilePinOf(String name) {
    return 'Code PIN du profil $name';
  }

  @override
  String get profilePinChoose => 'Choisissez un code PIN';

  @override
  String get profilePinAgain => 'Entrez-le encore une fois';

  @override
  String get profilePinDiffers =>
      'Les deux codes PIN ne sont pas identiques. Recommencez.';

  @override
  String get profilePinNote => 'Quatre chiffres';

  @override
  String profilePinWrong(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Code PIN incorrect. Il reste $count essais',
      one: 'Code PIN incorrect. Il reste $count essai',
    );
    return '$_temp0';
  }

  @override
  String profilePinWait(String time) {
    return 'Trop de codes PIN incorrects. Réessayez dans $time';
  }

  @override
  String profilePinDigits(int count, int all) {
    return 'Chiffres entrés : $count sur $all';
  }

  @override
  String get profilePinDelete => 'Effacer le dernier chiffre';

  @override
  String get profilePinForgot => 'Code PIN oublié ?';

  @override
  String profileForgetTitle(String name) {
    return 'Supprimer le profil $name de cet appareil ?';
  }

  @override
  String profileEmptyTitle(String name) {
    return 'Vider le profil $name sur cet appareil ?';
  }

  @override
  String get profileForgetBody =>
      'Un code PIN oublié ne peut être ni affiché ni contourné. L\'historique du profil, ses favoris, ses marques « Vu » et ses identifiants pour les services de suivi seront supprimés de cet appareil.';

  @override
  String get profileForget => 'Supprimer';

  @override
  String get profileEmpty => 'Vider';

  @override
  String get profileDelete => 'Supprimer le profil';

  @override
  String profileDeleteTitle(String name) {
    return 'Supprimer le profil $name ?';
  }

  @override
  String get profilesResetOthers =>
      'Les autres profils de cet appareil seront supprimés, avec tout leur contenu.';

  @override
  String get profileDeleteBody =>
      'L\'historique du profil, ses favoris, ses marques « Vu » et ses identifiants pour les services de suivi seront supprimés, aussi sur vos autres appareils s\'ils sont synchronisés.';

  @override
  String get profileKeptApart => 'Propre à chaque profil';

  @override
  String get profileOwnHistory => 'Historique, favoris, marques « Vu »';

  @override
  String get profileOwnHistoryNote => 'Chaque profil a les siens';

  @override
  String get profileOwnTrackers => 'Comptes de suivi';

  @override
  String get profileShared =>
      'Les extensions, les téléchargements et les paramètres de l\'application sont communs à tout le monde sur cet appareil.';

  @override
  String get profilePinIsALock =>
      'Un code PIN empêche les autres d\'ouvrir un profil. Il ne chiffre rien.';

  @override
  String get profileFaceSmile => 'Sourire';

  @override
  String get profileFaceLaugh => 'Rire';

  @override
  String get profileFaceShades => 'Lunettes de soleil';

  @override
  String get profileFaceSurprise => 'Surprise';

  @override
  String get profileFaceSquint => 'Yeux plissés';

  @override
  String get profileFaceWink => 'Clin d\'œil';

  @override
  String get profileFaceSleep => 'Sommeil';

  @override
  String get profileFaceTongue => 'Langue tirée';

  @override
  String get backupAndSync => 'Sauvegarde et synchronisation';

  @override
  String get backupAndSyncLine =>
      'Enregistrez vos données dans un fichier ou récupérez-les';

  @override
  String get backupAndSyncLineBoth =>
      'Vos données sur tous vos appareils, ou dans un fichier';

  @override
  String get backup => 'Sauvegarde';

  @override
  String get backupSave => 'Créer une sauvegarde';

  @override
  String get backupSaveLine =>
      'Historique, favoris, extensions et paramètres dans un seul fichier';

  @override
  String get backupRestoreFrom => 'Restaurer depuis un fichier';

  @override
  String get backupRestoreFromLine => 'Vous voyez d\'abord ce qu\'il contient';

  @override
  String get backupUndo => 'Annuler la dernière restauration';

  @override
  String get backupUndoLine => 'Possible jusqu\'à la fermeture de SkyStream';

  @override
  String get backupProtect => 'Protéger par un mot de passe';

  @override
  String get backupOpenNote =>
      'Toute personne qui a le fichier peut le lire. C\'est pourquoi vos identifiants, vos clés API, les adresses des add-ons et ce que les extensions ont enregistré n\'y sont pas.';

  @override
  String get backupSealedNote =>
      'Tout est mis dans le fichier, vos identifiants aussi. Sans le mot de passe, personne ne peut l\'ouvrir. Ce mot de passe ne peut pas être réinitialisé.';

  @override
  String get backupPasswordAgain => 'Mot de passe, encore une fois';

  @override
  String backupPasswordShort(int count) {
    return '$count caractères minimum';
  }

  @override
  String get backupPasswordDiffers =>
      'Les deux mots de passe ne sont pas identiques';

  @override
  String get backupNobody => 'Cochez un profil';

  @override
  String get backupSaveShort =>
      'Un identifiant ou une clé n\'a pas pu être lu et manque dans le fichier.';

  @override
  String get backupSaved => 'Sauvegarde enregistrée';

  @override
  String get backupSaveFailed => 'Impossible d\'enregistrer la sauvegarde';

  @override
  String backupNoneFound(String folder) {
    return 'SkyStream ne voit aucune sauvegarde dans $folder';
  }

  @override
  String get backupOtherFile => 'Choisir un autre fichier';

  @override
  String get backupNoWindow =>
      'Cet appareil n\'a pas de fenêtre pour choisir un fichier.';

  @override
  String get backupNotOne => 'Ce fichier n\'est pas une sauvegarde SkyStream.';

  @override
  String get backupNewer =>
      'Cette sauvegarde vient d\'une version plus récente de SkyStream. Mettez d\'abord l\'application à jour.';

  @override
  String get backupDamaged => 'Cette sauvegarde est endommagée ou incomplète.';

  @override
  String get backupTooLarge => 'C\'est trop volumineux pour une sauvegarde.';

  @override
  String get backupOpenHelp =>
      'Cette sauvegarde est protégée. Entrez le mot de passe choisi lors de son enregistrement.';

  @override
  String get backupOpen => 'Ouvrir la sauvegarde';

  @override
  String get backupWrongPassword =>
      'Ce n\'est pas le mot de passe de cette sauvegarde';

  @override
  String get backupRestore => 'Restaurer';

  @override
  String backupFrom(String system, String date) {
    return 'Sauvegarde SkyStream ($system), $date';
  }

  @override
  String backupFromDate(String date) {
    return 'Sauvegarde SkyStream, $date';
  }

  @override
  String get backupTrust =>
      'Restaurez uniquement une sauvegarde que vous avez faite ou à laquelle vous faites confiance.';

  @override
  String get backupHistory => 'Historique et marques « Vu »';

  @override
  String backupTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titres',
      one: '$count titre',
    );
    return '$_temp0';
  }

  @override
  String backupEpisodes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count épisodes',
      one: '$count épisode',
    );
    return '$_temp0';
  }

  @override
  String backupRepositories(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dépôts',
      one: '$count dépôt',
    );
    return '$_temp0';
  }

  @override
  String get backupSettingsHold => 'Lecteur, sous-titres, réseau et plus';

  @override
  String get backupAccountsHold => 'Identifiants, mots de passe et clés API';

  @override
  String get backupAccountsNone =>
      'Seulement dans une sauvegarde avec mot de passe';

  @override
  String get backupNone => 'Rien dans cette sauvegarde';

  @override
  String get backupHere => 'Ce qui est sur cet appareil maintenant';

  @override
  String get backupKeep => 'Garder et ajouter';

  @override
  String get backupKeepNote =>
      'Tout ce qui est ici reste. Si un élément existe des deux côtés, c\'est le plus récent qui compte.';

  @override
  String get backupReplace => 'Remplacer';

  @override
  String get backupNotWhole =>
      'Une partie de ce fichier manque ou est illisible. Son contenu peut donc seulement être ajouté à ce qui est ici, et rien n\'est remplacé.';

  @override
  String get backupReplaceNote =>
      'Ce que vous cochez sera identique à la sauvegarde. Ce qui n\'est pas dans la sauvegarde sera supprimé de cet appareil.';

  @override
  String get backupReplaceTitle => 'Remplacer ce qui est ici ?';

  @override
  String get backupCanUndo =>
      'Vous pouvez annuler cela jusqu\'à la fermeture de SkyStream.';

  @override
  String get backupRestored => 'Sauvegarde restaurée';

  @override
  String backupAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count éléments ajoutés',
      one: '$count élément ajouté',
    );
    return '$_temp0';
  }

  @override
  String backupChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count modifiés',
      one: '$count modifié',
    );
    return '$_temp0';
  }

  @override
  String backupRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count supprimés',
      one: '$count supprimé',
    );
    return '$_temp0';
  }

  @override
  String get backupNothingNew => 'Tout était déjà là.';

  @override
  String backupUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count éléments n\'ont pas pu être lus.',
      one: '$count élément n\'a pas pu être lu.',
    );
    return '$_temp0';
  }

  @override
  String backupAddonsByHand(String names) {
    return 'Ajoutez de nouveau vous-même ces dépôts et add-ons, leurs adresses ne sont pas dans le fichier : $names';
  }

  @override
  String get backupStartsAnew =>
      'SkyStream va redémarrer pour que les identifiants soient pris en compte.';

  @override
  String get backupRestoreFailed =>
      'Tout n\'a pas été restauré. Réessayez, ou annulez la restauration dans Sauvegarde et synchronisation.';

  @override
  String get backupUndoTitle => 'Annuler la dernière restauration ?';

  @override
  String get backupUndoBody =>
      'Ce que la sauvegarde a apporté ou modifié redevient comme avant. Ce que vous avez modifié depuis reste. Les extensions installées restent aussi.';

  @override
  String get backupUndoKeepsAccounts =>
      'Vos identifiants restent comme ils sont maintenant, car ils n\'ont pas tous pu être lus avant la restauration.';

  @override
  String get backupUndone => 'Restauration annulée';

  @override
  String get collections => 'Collections';

  @override
  String get collectionsAllBookmarks => 'Tous les favoris';

  @override
  String get collectionNew => 'Nouvelle collection';

  @override
  String get collectionAdd => 'Ajouter à une collection';

  @override
  String collectionTitles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count titres',
      one: '$count titre',
      zero: 'Aucun titre pour l\'instant',
    );
    return '$_temp0';
  }

  @override
  String get collectionName => 'Nom';

  @override
  String collectionNameFault(int count) {
    return 'Donnez-lui un nom de $count caractères maximum.';
  }

  @override
  String get collectionRename => 'Renommer';

  @override
  String get collectionChangeOrder => 'Changer l\'ordre';

  @override
  String get collectionOrderByRemote =>
      'Appuyez sur OK pour prendre un titre, déplacez-le avec les flèches, puis appuyez de nouveau sur OK.';

  @override
  String get fieldPressOk => 'Appuyez sur OK pour écrire';

  @override
  String get collectionOrderByHand =>
      'Faites glisser les titres dans l\'ordre de votre choix.';

  @override
  String collectionPlace(int number, int count) {
    return '$number sur $count';
  }

  @override
  String collectionDeleteAsk(String name) {
    return 'Supprimer « $name » ?';
  }

  @override
  String get collectionDeleteKeeps => 'Ses titres restent dans vos favoris.';

  @override
  String get collectionTakeOut => 'Retirer de cette collection';

  @override
  String collectionAdded(String name) {
    return 'Ajouté à « $name »';
  }

  @override
  String collectionTakenOut(String name) {
    return 'Retiré de « $name »';
  }

  @override
  String get collectionEmpty =>
      'Pour ajouter un titre, choisissez « Ajouter à une collection » dans son menu.';

  @override
  String get sync => 'Synchronisation';

  @override
  String get syncLine =>
      'Historique, favoris, marques « Vu », extensions et paramètres. Tout est chiffré avant de quitter cet appareil.';

  @override
  String get syncLater =>
      'Impossible de joindre le serveur pour le moment. L\'application réessaiera d\'elle-même.';

  @override
  String get syncWaiting =>
      'Connecté. Ouvrez aussi SkyStream sur votre autre appareil, pour que ses données puissent arriver ici.';

  @override
  String get syncGone =>
      'La synchronisation a pris fin : elle a été arrêtée sur un autre appareil, ou celui-ci n\'a pas servi pendant longtemps. Ce qui est ici reste. Pour continuer, réactivez-la ou entrez un code.';

  @override
  String get syncTooOld =>
      'Un autre appareil a une version plus récente de SkyStream. Mettez l\'application à jour sur celui-ci pour continuer la synchronisation.';

  @override
  String get syncStuck =>
      'La synchronisation ne peut pas continuer : le trousseau de cet appareil est verrouillé, ou son stockage est plein. L\'application réessaiera d\'elle-même.';

  @override
  String get syncHeld =>
      'La synchronisation est en pause, car SkyStream n\'a pas démarré correctement la dernière fois. Fermez l\'application, rouvrez-la, puis réessayez.';

  @override
  String get syncNotKept =>
      'Cet appareil n\'a pas pu enregistrer la clé de la synchronisation. Son trousseau est peut-être verrouillé : déverrouillez-le ou redémarrez l\'appareil, puis réessayez.';

  @override
  String get syncKeyUnprotected =>
      'Le stockage protégé de cet appareil n\'accepte pas la clé de la synchronisation de SkyStream. Elle est donc conservée dans le fichier de paramètres de l\'application. Quiconque lit ce fichier (sur un Mac, d\'autres programmes le peuvent) peut voir et modifier ce que vos appareils partagent.';

  @override
  String get syncYourDevices => 'Vos appareils';

  @override
  String syncSynced(String when) {
    return 'Synchronisé $when';
  }

  @override
  String get syncThisDevice => 'Cet appareil';

  @override
  String get syncPhone => 'Téléphone';

  @override
  String get syncTablet => 'Tablette';

  @override
  String get syncTv => 'TV';

  @override
  String get syncComputer => 'Ordinateur';

  @override
  String get syncAdd => 'Ajouter un appareil';

  @override
  String get syncAddLine => 'Affiche un code à scanner ou à entrer';

  @override
  String get syncPicture => 'QR code, avec le code écrit à côté';

  @override
  String get syncScan => 'Scannez ce QR code avec l\'autre appareil';

  @override
  String syncOrType(String settings, String page, String enter) {
    return 'Ou ouvrez-y $settings › $page › $enter et entrez ce code :';
  }

  @override
  String get syncOnce =>
      'Valable une seule fois, pendant les 10 prochaines minutes';

  @override
  String get syncRanOut => 'Ce code a expiré.';

  @override
  String syncCame(String name) {
    return 'Appareil connecté : $name';
  }

  @override
  String get syncEnter => 'Entrer un code';

  @override
  String get syncEnterLine => 'Affiché sur un appareil qui a vos données';

  @override
  String syncEnterHelp(String settings, String page, String add) {
    return 'Sur l\'appareil qui a vos données, ouvrez $settings › $page › $add. Entrez ensuite ici le code affiché.';
  }

  @override
  String get syncConnecting =>
      'Connexion… Cela peut prendre quelques secondes.';

  @override
  String get syncCodeShort =>
      'Un code comporte 12 caractères : des lettres et des chiffres';

  @override
  String get syncCodeWrong =>
      'Ce code ne fonctionne pas, ou plus. Chaque code sert une seule fois, pendant 10 minutes : affichez-en un nouveau sur l\'autre appareil.';

  @override
  String get syncTooMany =>
      'Trop d\'essais depuis votre réseau. Attendez une heure, puis réessayez.';

  @override
  String get syncTooManyToday =>
      'Trop d\'essais depuis votre réseau pour aujourd\'hui. Réessayez demain.';

  @override
  String get syncFull =>
      'Le serveur n\'a pas de place pour de nouveaux appareils en ce moment. Réessayez un autre jour.';

  @override
  String get syncUnreachable =>
      'Impossible de joindre le serveur. Vérifiez votre connexion ou réessayez plus tard. Rien n\'a été modifié.';

  @override
  String get syncAskTitle =>
      'Partager vos données avec les appareils liés à ce code ?';

  @override
  String get syncAskShared =>
      'À partir de maintenant, cet appareil et ceux liés au code partageront entre eux l\'historique, les favoris, les marques « Vu », les profils, les extensions et les paramètres.';

  @override
  String get syncAskHistories =>
      'L\'historique de cet appareil et celui des autres seront réunis, et ne pourront plus être séparés.';

  @override
  String syncAskProfile(String name) {
    return 'Le profil $name et le premier profil des autres appareils ne feront plus qu\'un. Leurs historiques seront réunis, et ne pourront plus être séparés.';
  }

  @override
  String get syncAskStays =>
      'Les identifiants, les clés, les mots de passe et les téléchargements restent sur cet appareil.';

  @override
  String get syncAskOwn =>
      'Continuez seulement si ce code est affiché sur un appareil à vous, que vous avez devant vous. Si quelqu\'un vous l\'a envoyé, cette personne verrait ce que vous regardez et pourrait le modifier, et ses extensions arriveraient sur cet appareil.';

  @override
  String get syncConnect => 'Connecter';

  @override
  String get syncJoined =>
      'Connecté. Ce qui est sur vos autres appareils arrive en arrière-plan.';

  @override
  String get syncAlready => 'Cet appareil est déjà synchronisé avec d\'autres';

  @override
  String syncAlreadyLine(String sync) {
    return 'Pour le connecter à d\'autres appareils, désactivez d\'abord « $sync » ici.';
  }

  @override
  String get syncOffTitle => 'Désactiver la synchronisation ?';

  @override
  String get syncOffLine =>
      'Ce qui est sur cet appareil y reste, et les autres continuent sans lui. Vous pouvez aussi arrêter la synchronisation sur tous les appareils : ce que conserve le serveur est alors supprimé.';

  @override
  String get syncOffHere => 'Seulement ici';

  @override
  String get syncOffAll => 'Sur tous les appareils';

  @override
  String get syncAddons => 'À ajouter vous-même';

  @override
  String syncAddonsBody(String page, String names) {
    return 'Leurs adresses peuvent contenir une clé personnelle, ils ne sont donc pas synchronisés. Ajoutez-les dans $page : $names';
  }

  @override
  String get backupOthersToo =>
      'Vos autres appareils synchronisés avec celui-ci changeront aussi.';

  @override
  String backupSyncIsEasier(String sync) {
    return 'Pour transférer vos données vers un autre appareil, « $sync » est plus simple : aucun fichier n\'est nécessaire.';
  }

  @override
  String get settingsResetEndsSync =>
      'La synchronisation prend fin sur cet appareil. Vos autres appareils gardent ce qu\'ils ont.';

  @override
  String get backupUndoConfirm => 'Annuler la restauration';

  @override
  String get discordStatus => 'Statut Discord';

  @override
  String get discordStatusLine =>
      'Montre à vos amis sur Discord ce que vous regardez';

  @override
  String get forYou => 'Pour vous';

  @override
  String get forYouLine =>
      'Une rangée sur l\'accueil, choisie selon ce que vous regardez et vos favoris';

  @override
  String get notInterested => 'Ne m\'intéresse pas';

  @override
  String accountPageHelpOpen(String service) {
    return 'Ouvrez la page $service et autorisez-y SkyStream.';
  }

  @override
  String get accountPageHelpTv =>
      'Scannez le QR code avec votre téléphone, ou allez à l\'adresse sur n\'importe quel appareil. Autorisez-y ensuite SkyStream.';

  @override
  String accountPageNoBrowser(String address) {
    return 'Aucun navigateur ne s\'est ouvert. Allez à $address sur n\'importe quel appareil.';
  }

  @override
  String get accountTmdbKeeps =>
      'Votre liste à voir et vos notes restent sur TMDB.';

  @override
  String get tmdbWatchlist => 'Liste à voir TMDB';

  @override
  String get tmdbWatchlistAdd => 'Ajouter à ma liste à voir TMDB';

  @override
  String get tmdbWatchlistRemove => 'Retirer de ma liste à voir TMDB';

  @override
  String get tmdbWatchlistEmpty =>
      'Pour ajouter un titre, choisissez « Ajouter à ma liste à voir TMDB » dans son menu.';

  @override
  String get tmdbRate => 'Noter sur TMDB';

  @override
  String get tmdbRatingRemove => 'Supprimer la note';

  @override
  String get tmdbRatingRemoved => 'Note supprimée';

  @override
  String tmdbStars(int count) {
    return '$count sur 10 étoiles';
  }

  @override
  String get debridServiceNames => 'Real-Debrid, AllDebrid, TorBox';

  @override
  String get importNewsDone => 'Tout est là maintenant';

  @override
  String get importNewsNotThisTime =>
      'Cela n\'a pas marché cette fois non plus';

  @override
  String get importNewsStartsAnew =>
      'SkyStream va redémarrer pour afficher ce qui a été récupéré.';

  @override
  String get titleOfflineSaved => 'Hors ligne · vos téléchargements';

  @override
  String get server => 'Serveur';

  @override
  String get serverLineOurs =>
      'La synchronisation et les visionnages en groupe passent par le serveur de SkyStream';

  @override
  String serverLineOwn(String server) {
    return 'La synchronisation et les visionnages en groupe passent par $server';
  }

  @override
  String get serverLineNone =>
      'Pour la synchronisation et les visionnages en groupe : votre propre serveur';

  @override
  String get serverHelp =>
      'SkyStream chiffre tout avant l\'envoi depuis cet appareil. Si vous ne voulez pas utiliser le serveur de SkyStream, vous pouvez mettre le vôtre en ligne gratuitement.';

  @override
  String get serverGuide => 'Comment en installer un';

  @override
  String get serverUse => 'Utiliser ce serveur';

  @override
  String get serverUseOurs => 'Utiliser le serveur de SkyStream';

  @override
  String get serverWantsHttps =>
      'En dehors de votre réseau domestique, l\'adresse doit commencer par https://.';

  @override
  String get serverNotReached =>
      'Le serveur ne répond pas. Vérifiez l\'adresse et votre connexion.';

  @override
  String get serverOther =>
      'Il y a quelque chose à cette adresse, mais pas un serveur pour SkyStream.';

  @override
  String get serverUnready =>
      'Ce serveur n\'est pas entièrement installé, ou il est trop ancien. Relancez son installation sur votre ordinateur.';

  @override
  String get serverMoveTitle =>
      'Quitter la synchronisation actuelle de cet appareil ?';

  @override
  String get serverMoveBody =>
      'Cet appareil commence une nouvelle synchronisation par l\'autre serveur. Ce qu\'il contient y reste. Vos autres appareils continuent ensemble sans lui. Ajoutez-les ensuite à la nouvelle synchronisation.';

  @override
  String syncAskServer(String server) {
    return 'La synchronisation des autres appareils passe par le serveur $server, et non par celui de SkyStream. Cet appareil utilisera alors aussi ce serveur, y compris pour les visionnages en groupe.';
  }

  @override
  String get syncAskServerOurs =>
      'La synchronisation des autres appareils passe par le serveur de SkyStream. Cet appareil l\'utilisera alors de nouveau, y compris pour les visionnages en groupe.';

  @override
  String syncOtherServer(String server) {
    return 'Si votre autre appareil utilise un autre serveur, choisissez d\'abord le même ici, sous « $server ».';
  }

  @override
  String syncAddServer(String row, String server) {
    return 'Si vous tapez le code, entrez d\'abord ce serveur là-bas, sous « $row » : $server';
  }

  @override
  String partyAskTitle(String server) {
    return 'Se connecter à $server ?';
  }

  @override
  String get partyAskBody =>
      'Ce visionnage en groupe n\'est pas sur le serveur de SkyStream, mais sur un serveur que quelqu\'un gère lui-même. La personne qui le gère voit votre adresse Internet et quand vous êtes là, mais ni titres, ni noms, ni messages. Ne continuez que si vous savez qui vous a invité.';

  @override
  String partyOn(String server) {
    return 'Ce visionnage en groupe est sur le serveur $server.';
  }

  @override
  String get partyInviteLine =>
      'Envoyez l\'invitation aux autres, ou laissez-les scanner l\'image. Le code seul ne suffit pas.';

  @override
  String get partyInviteCopy => 'Copier l\'invitation';

  @override
  String partyInvitationLink(String title, String link) {
    return 'Regarde $title avec moi sur SkyStream. Ouvre ce lien, ou ouvre Paramètres dans SkyStream, choisis « Rejoindre avec un code » et colle-le là : $link';
  }

  @override
  String get partyPasteInvitation =>
      'Si le groupe a son propre serveur, collez ici toute l\'invitation.';

  @override
  String get partyTryOurs => 'Chercher sur le serveur de SkyStream';

  @override
  String get titleDownloadOnMobileData => 'Vous utilisez les données mobiles.';
}
